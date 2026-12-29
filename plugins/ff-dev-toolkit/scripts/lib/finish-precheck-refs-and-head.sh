#!/usr/bin/env bash
# finish.sh の precheck 構成ファイル（Refs 継続報告・push 直後の head 同期待機・Issue コメント取得）。
# finish-precheck.sh と同じく入口が bundled / shebang を検査して source する。
# 関数の定義だけを置き、読み込み完了は末尾の sentinel で確認する。bash 3.2 互換。
# pipefail-inherited: finish.sh が set -uo pipefail の下で source する

if [[ "${_finish_precheck_loading:-}" != "1" ]]; then
  echo "finish-precheck-refs-and-head.sh は finish.sh precheck から読み込んでください" >&2
  exit 2
fi

# Refs 対象の本文と状態（{body, state}）。CLOSED の除外と ff-effort 未記入判定に使う。
# state が省略・null の fixture（既存の file 入力や stub）は ""（非 CLOSED 扱い）として通す。
ff_precheck_fetch_refs_issue_json() {
  local tok="$1" owner num err text json
  owner="${tok%%#*}"
  num="${tok##*#}"
  [[ "$owner" != "$tok" && "$num" =~ ^[0-9]+$ ]] || die_env "Issue トークンが owner/repo#N ではありません: ${tok}" "REFS= の値を確かめて再実行する"
  local norm_filter='if (type == "object") and has("body") and (.body == null or (.body | type == "string")) and ((has("state") | not) or .state == null or (.state | type == "string"))
    then {body: (.body // ""), state: (.state // "")} else error("issue") end'
  if [[ -n "$github_input" ]]; then
    jq -n --arg repository "$github_repository" --arg issue "$tok" '{repository:$repository, issue:$issue}' >"$github_tmp/issue-scope.json" || exit 2
    github_file_read "$github_input" finish.precheck.issue-body "$github_tmp/issue-scope.json" initial "$github_tmp/position.json" >"$github_tmp/issue-body.json" || exit 2
    jq -ec "$norm_filter" "$github_tmp/issue-body.json" \
      || die_env "Issue ${tok} の本文・状態を解釈できません" "file 入力の body を文字列か null にして再実行する"
    return 0
  fi
  err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
  if ! json="$(gh issue view "$num" --repo "$owner" --json body,state 2>"$err")"; then
    text="$(cat "$err")"
    rm -f "$err"
    if ff_gh_is_graphql_unavailable "$text"; then
      local rest_err rest_text
      rest_err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
      if ! json="$(ff_gh_rest_issue_view "$num" "$owner" "$PWD" "$rest_err")"; then
        rest_text="$(cat "$rest_err" 2>/dev/null || true)"
        rm -f "$rest_err"
        die_env "Issue ${tok} の本文取得で GraphQL が利用できず、REST API フォールバックも失敗しました（REST: ${rest_text:-不明} / GraphQL: ${text}）。取得失敗を継続報告ありとは読まない" "$(ff_gh_github_input_hint precheck)"
      fi
      rm -f "$rest_err"
    else
      die_env "Issue ${tok} の本文を取得できません（gh: ${text}）。取得失敗を継続報告ありとは読まない" "gh issue view ${num} --repo ${owner} --json body,state が通る状態で finish.sh precheck を再実行する"
    fi
  else
    rm -f "$err"
  fi
  printf '%s' "$json" | jq -ec "$norm_filter" \
    || die_env "Issue ${tok} の本文・状態を解釈できません" "gh issue view の JSON を確かめて再実行する"
}

# Issue コメント一覧を {comments:[{body:...},...]} JSON で返す（post-merge 検査と Refs 継続報告検査の共用）。
# file 入力は page / last / http_status で全件を検証し gh を呼ばない。取得失敗・解釈不能は rc 2。
ff_precheck_fetch_issue_comments_json() {
  local tok="$1" owner num err text json page count
  owner="${tok%%#*}"
  num="${tok##*#}"
  [[ "$owner" != "$tok" && "$num" =~ ^[0-9]+$ ]] || die_env "Issue トークンが owner/repo#N ではありません: ${tok}" "対象 Issue の値を確かめて再実行する"
  local valid_filter='if (type == "object") and (.comments | type == "array") and all(.comments[]; (type == "object") and (.body == null or (.body | type == "string")))
    then {comments: .comments} else error("comments") end'
  if [[ -n "$github_input" ]]; then
    jq -n --arg repository "$github_repository" --arg issue "$tok" '{repository:$repository, issue:$issue}' >"$github_tmp/issue-scope.json" || exit 2
    printf '[]\n' >"$github_tmp/issue-comments-all.json" || exit 2
    page=0
    while :; do
      page=$((page + 1))
      [[ "$page" -le 50 ]] || die_env "Issue ${tok} のコメントのページ送りが 50 ページを超えました。一致なしとは読まない" "index の last を確かめて再実行する"
      jq -n --argjson page "$page" '{page:$page}' >"$github_tmp/comments-position.json" || exit 2
      github_file_read "$github_input" finish.precheck.issue-comments "$github_tmp/issue-scope.json" initial "$github_tmp/comments-position.json" >"$github_tmp/issue-comments.json" || exit 2
      [[ -z "$GITHUB_INPUT_HTTP_STATUS" || "$GITHUB_INPUT_HTTP_STATUS" == 200 ]] \
        || die_env "Issue ${tok} のコメントの応答が 200 ではありません（http_status=${GITHUB_INPUT_HTTP_STATUS} / page=${page}）。一致なしとは読まない" "取得し直した raw を渡して再実行する"
      count="$(jq -ej 'if type == "array" then length else error("comments") end' "$github_tmp/issue-comments.json")" \
        || die_env "Issue ${tok} のコメントが配列ではありません（page=${page}）。一致なしとは読まない" "file 入力の raw を確かめて再実行する"
      case "$GITHUB_INPUT_LAST" in
        true) [[ "$count" -eq 0 ]] || die_env "Issue ${tok} のコメントの最後のページが空ではありません（page=${page}）" "終端は last:true の空ページにして再実行する"; break ;;
        false) [[ "$count" -gt 0 ]] || die_env "Issue ${tok} のコメントに last:true の無い空ページがあります（page=${page}）" "終端を last:true にして再実行する" ;;
        *) die_env "Issue ${tok} のコメントのページに last がありません（page=${page}）。全件を読めた保証が無く、一致なしとは読まない" "各 page に last を付けて再実行する" ;;
      esac
      jq -s '.[0] + .[1]' "$github_tmp/issue-comments-all.json" "$github_tmp/issue-comments.json" >"$github_tmp/issue-comments-next.json" || exit 2
      mv "$github_tmp/issue-comments-next.json" "$github_tmp/issue-comments-all.json" || exit 2
    done
    jq -ec "{comments:.} | ${valid_filter}" "$github_tmp/issue-comments-all.json" \
      || die_env "Issue ${tok} のコメントを解釈できません。取得失敗を一致なしとは読まない" "file 入力の body を文字列か null にして再実行する"
    return 0
  fi
  err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
  if ! json="$(gh issue view "$num" --repo "$owner" --json comments 2>"$err")"; then
    text="$(cat "$err")"
    rm -f "$err"
    if ff_gh_is_graphql_unavailable "$text"; then
      local rest_err rest_text
      rest_err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
      if ! json="$(ff_gh_rest_issue_comments "$num" "$owner" "$PWD" "$rest_err")"; then
        rest_text="$(cat "$rest_err" 2>/dev/null || true)"
        rm -f "$rest_err"
        die_env "Issue ${tok} のコメント取得で GraphQL が利用できず、REST API フォールバックも失敗しました（REST: ${rest_text:-不明} / GraphQL: ${text}）。取得失敗を一致なしとは読まない" "$(ff_gh_github_input_hint precheck)"
      fi
      rm -f "$rest_err"
    else
      die_env "Issue ${tok} のコメントを取得できません（gh: ${text}）。取得失敗を一致なしとは読まない" "gh issue view ${num} --repo ${owner} --json comments が通る状態で finish.sh precheck を再実行する"
    fi
  else
    rm -f "$err"
  fi
  printf '%s' "$json" | jq -ec "$valid_filter" \
    || die_env "Issue ${tok} のコメントを解釈できません。取得失敗を一致なしとは読まない" "gh issue view の JSON を確かめて再実行する"
}

# PR_JSON から基本メタ情報を抽出し、Windows jq.exe の行末 CR を取り除く。
# 呼び出し元の PR_JSON / PR_NUMBER を読み、pr_state / is_draft / head_ref / base_ref / head_oid / pr_title / is_cross へ設定する。
ff_precheck_parse_pr_meta() {
  pr_state="$(printf '%s' "$PR_JSON" | jq -r '.state // ""' | LC_ALL=C tr -d '\r')"
  is_draft="$(printf '%s' "$PR_JSON" | jq -r '.isDraft // false' | LC_ALL=C tr -d '\r')"
  head_ref="$(printf '%s' "$PR_JSON" | jq -r '.headRefName // ""' | LC_ALL=C tr -d '\r')"
  base_ref="$(printf '%s' "$PR_JSON" | jq -r '.baseRefName // ""' | LC_ALL=C tr -d '\r')"
  head_oid="$(printf '%s' "$PR_JSON" | jq -r '.headRefOid // ""' | LC_ALL=C tr -d '\r')"
  pr_title="$(printf '%s' "$PR_JSON" | jq -r '.title // ""' | LC_ALL=C tr -d '\r')"
  # `//` は false を欠損扱いにするので、null 判定で分ける（同一リポジトリの PR を unknown に落とさない）
  is_cross="$(printf '%s' "$PR_JSON" | jq -r 'if .isCrossRepository == null then "unknown" else (.isCrossRepository | tostring) end' | LC_ALL=C tr -d '\r')"
  [[ -n "$head_ref" && -n "$base_ref" ]] || die_env "PR #${PR_NUMBER} の head / base ブランチ名を読めません" "gh pr view ${PR_NUMBER} --json headRefName,baseRefName の出力を確かめる"
}

# push 直後の PR headRefOid と origin の refs/heads/<head_ref> の同期確認。
# git ls-remote が失敗・空・非 40 桁 SHA のときはスキップして従来どおり進む（判定不能にしない）。
ff_precheck_remote_branch_oid() { # <head_ref>
  local ref="refs/heads/$1" ls_out="" oid=""
  ls_out="$(GIT_TERMINAL_PROMPT=0 git -C "$repo_root" ls-remote --heads origin "$ref" </dev/null 2>/dev/null)" || return 1
  oid="$(printf '%s\n' "$ls_out" | ref_target="$ref" LC_ALL=C awk -F'\t' '
    { sub(/\r$/, "") }
    NF >= 2 && $2 == ENVIRON["ref_target"] { n++; o = tolower($1) }
    END { if (n == 1 && length(o) == 40 && o ~ /^[0-9a-f]+$/) print o; else exit 1 }
  ')" || return 1
  printf '%s\n' "$oid"
}

# 初回判定の前に PR の headRefOid と push 済みの origin refs/heads/<head_ref> を照合する（Issue `#3068`）。
# 対象は OPEN かつ同一リポジトリ（is_cross=false）で、ローカルに refs/heads/<head_ref> を持つ checkout に限る。
# ls-remote 失敗・不在・ローカル head ブランチ不在時はスキップして従来どおり進む。
# 待機中にさらに push が進んだ場合は再読込ごとに最新の origin SHA と照合し直す。
ff_precheck_sync_pr_head() {
  [[ "$pr_state" == "OPEN" && "$is_cross" == "false" ]] || return 0
  git -C "$repo_root" show-ref --verify --quiet "refs/heads/${head_ref}" 2>/dev/null || return 0
  local head_oid_lc="" remote_ref_oid=""
  head_oid_lc="$(printf '%s' "$head_oid" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
  case "$head_oid_lc" in
    *[!0-9a-f]*) return 0 ;;
    ????????????????????????????????????????) ;;
    *) return 0 ;;
  esac
  remote_ref_oid="$(ff_precheck_remote_branch_oid "$head_ref")" || return 0
  [[ "$head_oid_lc" != "$remote_ref_oid" ]] || return 0

  local wait_attempts=0 wait_interval=0 wait_i=0 next_remote_oid=""
  if [[ -z "$github_input" ]]; then
    wait_attempts="${FF_PRECHECK_HEAD_WAIT_ATTEMPTS-5}"
    wait_interval="${FF_PRECHECK_HEAD_WAIT_INTERVAL-2}"
    case "$wait_attempts" in ''|*[!0-9]*) wait_attempts=5 ;; esac
    wait_attempts=$((10#$wait_attempts))
    (( wait_attempts > 30 )) && wait_attempts=30
    case "$wait_interval" in ''|*[!0-9]*) wait_interval=2 ;; esac
    wait_interval=$((10#$wait_interval))
    (( wait_interval > 30 )) && wait_interval=30
    while (( wait_i < wait_attempts )); do
      wait_i=$((wait_i + 1))
      (( wait_interval > 0 )) && sleep "$wait_interval"
      PR_JSON="$(gh_pr_view_or_die "$PR_NUMBER" "$PR_FIELDS" initial)" || exit $?
      ff_precheck_parse_pr_meta
      [[ "$pr_state" == "OPEN" && "$is_cross" == "false" ]] || return 0
      head_oid_lc="$(printf '%s' "$head_oid" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
      if [[ "$head_oid_lc" == "$remote_ref_oid" ]]; then
        echo "ℹ️  PR #${PR_NUMBER} の head（headRefOid）が push 済みの先端（${remote_ref_oid}）へ一致しました（再読込 ${wait_i} 回）" >&2
        return 0
      fi
      # 待機中にさらに push が進んだ・head ブランチが変わった回は、最新の origin SHA と照合し直す
      next_remote_oid="$(ff_precheck_remote_branch_oid "$head_ref")" || return 0
      remote_ref_oid="$next_remote_oid"
      if [[ "$head_oid_lc" == "$remote_ref_oid" ]]; then
        echo "ℹ️  PR #${PR_NUMBER} の head（headRefOid）が push 済みの先端（${remote_ref_oid}）へ一致しました（再読込 ${wait_i} 回）" >&2
        return 0
      fi
    done
  fi

  printf 'PR_NUMBER=%s\nPR_STATE=%s\nPR_IS_DRAFT=%s\nPR_HEAD_REF=%s\nPR_HEAD_OID=%s\nPR_BASE_REF=%s\nPR_TITLE=%s\n' \
    "$PR_NUMBER" "$pr_state" "$is_draft" "$head_ref" "$head_oid" "$base_ref" "$pr_title"
  printf 'PR_HEAD_SYNC=mismatch\nREMOTE_REF_OID=%s\nPRECHECK=blocked\n' "$remote_ref_oid"
  if [[ -n "$github_input" ]]; then
    die_stop "PR #${PR_NUMBER} の head が push 済みの head と違います（PR headRefOid=${head_oid} / origin refs/heads/${head_ref}=${remote_ref_oid}）" \
      "PR の head が push 済みの先端（${remote_ref_oid}）へ追いついた最新の PR JSON で --github-input を取り直してから finish.sh precheck ${PR_NUMBER} を再実行する"
  fi
  die_stop "PR #${PR_NUMBER} の head が push 済みの head と違います（PR headRefOid=${head_oid} / origin refs/heads/${head_ref}=${remote_ref_oid}、再読込 ${wait_attempts} 回で一致せず）" \
    "GitHub 側の PR head 更新を数秒待ってから finish.sh precheck ${PR_NUMBER} を再実行する（一致しない状態が続く場合は git push の完了とブランチ先を確かめる）"
}

# Refs 対象の継続報告照合（Issue `#2972`）。
# hooks/guard-effort-actual.sh と対象条件を揃える: closingIssuesReferences（API_CLOSES_TOKENS）が
# 空のときだけ REFS_ONLY を検査する（closingIssuesReferences がある PR では tracking / Epic への
# Refs を巻き込まない）。OPEN かつ ff-effort 未記入で、当該 PR の報告マーカーが無い Issue を全件列挙する。
ff_precheck_refs_effort_report() {
  [[ -z "$API_CLOSES_TOKENS" && -n "$REFS_ONLY" ]] || return 0
  local tok refs_issue_json refs_state refs_body refs_comments_json refs_report_st effort_rc=0
  local effort_report_missing_toks="" effort_report_missing_count=0 refs_report_marker="<!-- close-issue-report:PR-${PR_NUMBER} -->"
  while IFS= read -r tok; do
    [[ -n "$tok" ]] || continue
    refs_issue_json="$(ff_precheck_fetch_refs_issue_json "$tok")" || exit $?
    refs_state="$(printf '%s' "$refs_issue_json" | jq -r '.state // "" | ascii_upcase' | LC_ALL=C tr -d '\r')" \
      || die_env "Issue ${tok} の状態を解釈できません" "gh issue view の JSON を確かめて再実行する"
    [[ "$refs_state" == "CLOSED" ]] && continue
    refs_body="$(printf '%s' "$refs_issue_json" | jq -r '.body // ""')" \
      || die_env "Issue ${tok} の本文を解釈できません" "gh issue view の JSON を確かめて再実行する"
    effort_rc=0
    printf '%s\n' "$refs_body" | ff_precheck_effort_actual_missing || effort_rc=$?
    case "$effort_rc" in
      0)
        refs_comments_json="$(ff_precheck_fetch_issue_comments_json "$tok")" || exit $?
        refs_report_st="$(ff_effort_refs_report_state "$refs_comments_json" "$refs_report_marker")"
        case "$refs_report_st" in
          hit) ;;
          miss) effort_report_missing_toks="${effort_report_missing_toks}${tok}"$'\n' ;;
          *) die_env "Issue ${tok} のコメントを解釈できません（report_state=${refs_report_st}）。取得失敗を継続報告ありとは読まない" "gh issue view のコメント JSON を確かめて finish.sh precheck を再実行する" ;;
        esac
        ;;
      1) ;;
      *) die_env "Issue ${tok} の effort_ai_actual 判定に失敗しました（rc=${effort_rc}）" "awk が通る状態で finish.sh precheck を再実行する" ;;
    esac
  done <<<"$REFS_ONLY"
  while IFS= read -r tok; do
    [[ -n "$tok" ]] || continue
    printf 'EFFORT_REPORT_MISSING=%s\n' "$tok"
    effort_report_missing_count=$((effort_report_missing_count + 1))
  done <<<"${effort_report_missing_toks}"
  echo "EFFORT_REPORT_MISSING_COUNT=${effort_report_missing_count}"
  if [[ "$effort_report_missing_count" -gt 0 ]]; then
    local refs_effort_reason refs_effort_next
    refs_effort_reason="Refs 対象の Issue に effort_ai_actual が空で、この PR（#${PR_NUMBER}）の継続報告（${refs_report_marker}）が無いものがあります（EFFORT_REPORT_MISSING=）"
    refs_effort_next="列挙した全 Issue に /close-issue の継続報告を投稿してから finish.sh precheck を再実行する"
    if [[ -z "$blocked_reason" ]]; then
      blocked_reason="$refs_effort_reason"
      blocked_next="$refs_effort_next"
    else
      blocked_reason="${blocked_reason}／さらに${refs_effort_reason}"
      blocked_next="${blocked_next}。あわせて${refs_effort_next}"
    fi
  fi
}

# stdin の Issue 本文に ff-effort ブロックがあるか（rc 0 = ある / 1 = 無い / 2 以上 = awk の失敗）。
# マーカーの読み方は lib/effort-actual-check.sh と同じ（行全体の一致・CR をすべて落とす）。記入済み・書式不正の
# ブロックも「ある」に数える（未記入だけを拾う ff_effort_actual_is_unfilled では 2 本目以降の PR が漏れる）。
ff_precheck_has_effort_block() {
  LC_ALL=C awk '
    { gsub(/\r/, "") }
    $0 == "<!-- ff-effort:begin -->" { found = 1 }
    END { exit found ? 0 : 1 }
  '
}

# 工数の実測の行を出す Refs 対象を、呼び出し元の refs_effort_toks（1 行 1 トークン）へ集める（Issue `#3424`）。
# 対象は同じリポジトリの OPEN で ff-effort ブロックを持つ Issue。別リポジトリの Issue は読まずにそのまま渡し、
# 出力側が EFFORT_SKIPPED= にする。
# ここは報告だけで判定を変えない。上の継続報告の照合は読めなければ rc 2 で止めるが、こちらは Closes 併用の PR でも
# 走るので、読めない Issue は EFFORT_SKIPPED= に理由を出して続ける（照合の読み取りを使い回さず別に読む）。
# file 入力で state が省略・null の Issue は、継続報告の照合と同じく CLOSED でないものとして扱う（片方だけ変えると、
# 継続報告が無いと止めた Issue に実測の行が出ない）。
ff_precheck_refs_effort_collect() { # <小文字の owner/repo>
  local tok json state body block_rc
  while IFS= read -r tok; do
    [[ -n "$tok" ]] || continue
    case "$tok" in
      "${1}#"*) ;;
      *) refs_effort_toks="${refs_effort_toks}${tok}"$'\n'; continue ;;
    esac
    block_rc=2
    if json="$(ff_precheck_fetch_refs_issue_json "$tok" 2>/dev/null)" \
      && state="$(printf '%s' "$json" | jq -r '.state | ascii_upcase' | LC_ALL=C tr -d '\r')" \
      && body="$(printf '%s' "$json" | jq -r '.body')"; then
      [[ "$state" != "CLOSED" ]] || continue
      block_rc=0
      printf '%s\n' "$body" | ff_precheck_has_effort_block || block_rc=$?
    fi
    case "$block_rc" in
      0) refs_effort_toks="${refs_effort_toks}${tok}"$'\n' ;;
      1) ;;
      *) echo "EFFORT_SKIPPED=${tok}（Issue の本文と状態を読めない。判定は変えない。gh issue view ${tok##*#} --json body,state が通る状態で、file 入力なら index に finish.precheck.issue-body を足して precheck を再実行すると実測の行が出る）" ;;
    esac
  done <<<"$REFS_ONLY"
}

_finish_precheck_refs_and_head_loaded=1
