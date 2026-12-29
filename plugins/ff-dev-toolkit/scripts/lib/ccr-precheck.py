"""Read GitHub precheck data through the Claude Code cloud proxy."""

import hashlib
import json
import os
import re
import subprocess
import sys

# Windows looks in the working folder before PATH: a program planted in the target repository would run instead.
os.environ.setdefault("NoDefaultCurrentDirectoryInExePath", "1")


SHA = re.compile(r"[0-9a-f]{40}")
REPOSITORY = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")


class EvidenceError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise EvidenceError(message)


def api(endpoint, *, paginate=False):
    args = ["gh", "api", "--hostname", "github.com"]
    if paginate:
        args.extend(("--paginate", "--slurp"))
    try:
        result = subprocess.run(
            [*args, endpoint], capture_output=True, check=True, timeout=60
        )
        return json.loads(result.stdout)
    except (OSError, subprocess.SubprocessError, ValueError) as error:
        raise EvidenceError(f"GitHub REST の応答を取得できません: {endpoint}") from error


def pages(endpoint):
    separator = "&" if "?" in endpoint else "?"
    result = api(f"{endpoint}{separator}per_page=100", paginate=True)
    require(isinstance(result, list) and bool(result), "REST のページ構造が不正です")
    return result


def records(endpoint):
    result = pages(endpoint)
    require(all(isinstance(page, list) for page in result), "REST の一覧が配列ではありません")
    return [item for page in result for item in page]


def counted_records(endpoint, key, *, head=None):
    result = pages(endpoint)
    items = []
    totals = set()
    for page in result:
        require(
            isinstance(page, dict) and isinstance(page.get(key), list)
            and type(page.get("total_count")) is int
            and (head is None or page.get("sha") == head),
            f"REST の {key} の応答形式または SHA が不正です",
        )
        totals.add(page["total_count"])
        items.extend(page[key])
    require(totals == {len(items)}, f"REST の {key} を全件取得できません")
    return items


def identity(repo_object, repo):
    require(repo_object["full_name"].lower() == repo.lower(), "REST の repository が一致しません")
    require(
        repo_object["html_url"].lower() == f"https://github.com/{repo}".lower(),
        "REST の repository URL が一致しません",
    )


def repo_view(repo):
    raw = api(f"repos/{repo}")
    identity(raw, repo)
    return {"nameWithOwner": raw["full_name"], "url": raw["html_url"]}


def pr_view(repo, number):
    raw = api(f"repos/{repo}/pulls/{number}")
    identity(raw["base"]["repo"], repo)
    require(type(raw["number"]) is int and raw["number"] == number, "REST の PR 番号が一致しません")
    require(type(raw["draft"]) is bool and type(raw["merged"]) is bool, "REST の PR 状態が不正です")
    require(raw["state"] in ("open", "closed"), "REST の PR state が不正です")
    require(raw["mergeable"] is None or type(raw["mergeable"]) is bool, "REST の mergeable が不正です")
    require(isinstance(raw["mergeable_state"], str), "REST の mergeable_state が不正です")
    for ref in (raw["head"], raw["base"]):
        require(SHA.fullmatch(ref["sha"]), "REST の PR SHA が不正です")
        require(isinstance(ref["ref"], str) and ref["ref"], "REST の PR ブランチが不正です")
    return raw


def pr_fields(repo, raw):
    require(isinstance(raw["title"], str) and raw["title"], "PR のタイトルが不正です")
    require(raw["body"] is None or isinstance(raw["body"], str), "PR の本文が不正です")
    metadata = json.dumps([raw["title"], raw["body"] or ""], ensure_ascii=True).encode("ascii")
    return {
        "number": raw["number"],
        "state": "MERGED" if raw["merged"] else raw["state"].upper(),
        "isDraft": raw["draft"],
        "headRefName": raw["head"]["ref"],
        "headRefOid": raw["head"]["sha"],
        "baseRefName": raw["base"]["ref"],
        "baseRefOid": raw["base"]["sha"],
        "isCrossRepository": raw["head"]["repo"]["full_name"].lower() != repo.lower(),
        "author": {"login": raw["user"]["login"]},
        "prMetadataSha256": hashlib.sha256(metadata).hexdigest(),
        "mergeable": {True: "MERGEABLE", False: "CONFLICTING", None: "UNKNOWN"}[raw["mergeable"]],
        "mergeStateStatus": raw["mergeable_state"].upper(),
    }


def status_rollup(repo, head):
    require(SHA.fullmatch(head), "チェック対象の SHA が不正です")
    path = f"repos/{repo}/commits/{head}"
    # GitHub limits the ref's check-runs response to the latest 1,000 suites.
    suites = api(f"{path}/check-suites?per_page=1")["total_count"]
    require(type(suites) is int and 0 <= suites <= 1000, "対象 SHA の全 check suites を確認できません")
    runs = counted_records(f"{path}/check-runs", "check_runs")
    statuses = counted_records(f"{path}/status", "statuses", head=head)
    run_ids = [run["id"] for run in runs]
    require(all(type(i) is int and i > 0 for i in run_ids)
            and len(set(run_ids)) == len(runs), "Check Run の ID が不正または重複しています")
    require(len({s["context"].lower() for s in statuses}) == len(statuses),
            "Commit Status の context が重複しています")
    rollup = []
    for run in runs:
        require(run["head_sha"] == head, "Check Run の SHA が一致しません")
        require(isinstance(run["name"], str) and run["name"], "Check Run の名前が不正です")
        if run["status"] == "completed":
            require(isinstance(run["conclusion"], str) and run["conclusion"], "Check Run の結論が不明です")
            rollup.append({"name": run["name"], "conclusion": run["conclusion"]})
        else:
            require(
                run["status"] in ("queued", "in_progress", "requested", "waiting", "pending"),
                "Check Run の状態が不明です",
            )
            rollup.append({"name": run["name"], "state": "pending"})
    for status in statuses:
        require(status["state"] in ("error", "failure", "pending", "success"), "Commit Status が不明です")
        require(isinstance(status["context"], str) and status["context"], "Commit Status の context が不正です")
        rollup.append({"context": status["context"], "state": status["state"]})
    return rollup


def linked_issues(repo, number):
    timeline = records(f"repos/{repo}/issues/{number}/timeline")
    links = set()
    event_ids = set()
    for event in timeline:
        require(isinstance(event["event"], str), "PR タイムラインのイベント種別が不正です")
        if event["event"] not in ("connected", "disconnected"):
            continue
        event_id = event["id"]
        require(type(event_id) is int and event_id > 0 and event_id not in event_ids,
                "手動リンクのイベント ID が不正または重複しています")
        event_ids.add(event_id)
        # The public timeline does not guarantee a subject. Never infer one from the PR or actor.
        subject = event["subject"]
        owner_repo = subject["repository"]["full_name"]
        issue = subject["number"]
        require(REPOSITORY.fullmatch(owner_repo) and not {".", ".."}.intersection(owner_repo.split("/"))
                and type(issue) is int and issue > 0, "手動リンクの対象を確認できません")
        if subject.get("type") == "pull_request":
            continue
        target = (owner_repo.upper(), issue)
        if event["event"] == "connected":
            links.add(target)
        else:
            links.discard(target)
    result = []
    for owner_repo, issue in sorted(links):
        raw = api(f"repos/{owner_repo}/issues/{issue}")
        is_pr = "pull_request" in raw
        url = f"https://github.com/{owner_repo}/{'pull' if is_pr else 'issues'}/{issue}"
        require(type(raw["number"]) is int and raw["number"] == issue
                and raw["html_url"].lower() == url.lower(), "手動リンクの対象 URL が一致しません")
        if not is_pr:
            result.append({"url": url})
    return result


def precheck(repo, number):
    raw = pr_view(repo, number)
    result = pr_fields(repo, raw)
    path = f"repos/{repo}/pulls/{number}"
    commits = records(f"{path}/commits")
    files = records(f"{path}/files")
    require(type(raw["commits"]) is int and 0 < len(commits) == raw["commits"]
            and len({c["sha"] for c in commits}) == len(commits), "PR の全コミットを取得できません")
    require(type(raw["changed_files"]) is int and len(files) == raw["changed_files"]
            and len({f["filename"] for f in files}) == len(files), "PR の全変更ファイルを取得できません")
    require(all(type(raw[field]) is int and raw[field] >= 0 for field in ("additions", "deletions")), "PR の行数が不正です")
    normalized_commits = []
    for commit in commits:
        require(SHA.fullmatch(commit["sha"]), "PR コミットの SHA が不正です")
        headline, _, body = commit["commit"]["message"].partition("\n")
        normalized_commits.append({"oid": commit["sha"], "messageHeadline": headline, "messageBody": body})
    require(commits[-1]["sha"] == result["headRefOid"], "PR のコミット一覧が head と一致しません")
    require(all(isinstance(file["filename"], str) and file["filename"] for file in files), "PR の変更パスが不正です")
    result.update(
        title=raw["title"],
        body=raw["body"] or "",
        closingIssuesReferences=linked_issues(repo, number),
        commits=normalized_commits,
        files=[{"path": file["filename"]} for file in files],
        additions=raw["additions"],
        deletions=raw["deletions"],
        statusCheckRollup=status_rollup(repo, result["headRefOid"]),
        ffCcrRest=True,
    )
    return result


def thread_summary(repo, number):
    path = f"repos/{repo}/pulls/{number}"
    expected_comments = pr_view(repo, number)["review_comments"]
    threads = records(f"{path}/ccr/review_threads")
    comments = records(f"{path}/comments")
    ids = []
    for thread in threads:
        require(type(thread["resolved"]) is bool, "CCR の resolved が不正です")
        require(isinstance(thread["comment_ids"], list) and thread["comment_ids"], "CCR の comment_ids が不正です")
        ids.extend(thread["comment_ids"])
    comment_ids = [comment["id"] for comment in comments]
    require(all(type(i) is int and i > 0 for i in [*ids, *comment_ids]), "レビューコメントの ID が不正です")
    require(
        type(expected_comments) is int and len(comments) == expected_comments
        and len(ids) == len(comments) == len(set(ids)) == len(set(comment_ids))
        and set(ids) == set(comment_ids),
        "CCR と REST のレビューコメントが一致しません",
    )
    return {"total": len(threads), "unresolved": sum(not thread["resolved"] for thread in threads)}


def main(operation, repo, target=""):
    require(REPOSITORY.fullmatch(repo), "GitHub repository の形式が不正です")
    if operation == "repo":
        return repo_view(repo)
    if operation == "checks":
        return {"statusCheckRollup": status_rollup(repo, target)}
    require(re.fullmatch(r"[1-9][0-9]*", target), "PR 番号の形式が不正です")
    number = int(target)
    if operation == "threads":
        return thread_summary(repo, number)
    if operation == "precheck":
        return precheck(repo, number)
    raise EvidenceError("CCR REST の操作名が不正です")


if __name__ == "__main__":
    try:
        print(json.dumps(main(*sys.argv[1:])))
    except (ValueError, KeyError, TypeError, AttributeError, IndexError) as error:
        detail = str(error) if isinstance(error, EvidenceError) else "必須フィールドが欠けているか形式が不正です"
        print(f"CCR REST: {detail}", file=sys.stderr)
        sys.exit(2)
