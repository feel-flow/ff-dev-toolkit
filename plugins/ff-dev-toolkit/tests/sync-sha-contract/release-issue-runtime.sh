# shellcheck shell=bash
# Sourced by release-runtime.sh after the stage fixtures finish.
# $1=Issue index: the announcement heading appears exactly once (CR at the line end is the same line)
release_notice_once() {
  jq -e --argjson i "$1" --arg h '## リリース後の X 告知（最後に実施）' \
    '.[$i].body | split("\n") | map(select(rtrimstr("\r") == $h)) | length == 1' "$STATE/release-issues.json" >/dev/null
}
# $1=Issue index: the lines after the end marker, verbatim
release_issue_tail() {
  jq -r --argjson i "$1" '.[$i].body | split("\n") | .[((index("<!-- ff-release-state:end -->") // -1) + 1):] | join("\n")' \
    "$STATE/release-issues.json"
}
# A not-needed close cannot be reached here once a version is published, so the
# real lib and the real finish() are read and only the Issue I/O is replaced: the
# close comment and the RELEASE_NOTICE line must tell a released run from a
# not-needed one, also when recording the end on the Issue fails.
release_notice_finish_probe() {
  local released not_needed repo
  repo="$(printf '%s%s' 'feel-flow/feelflow-' 'plugins')"
  cat >"$STATE/notice-probe.sh" <<'PROBE'
set -u
. "$1/scripts/lib/release-issue-functions.sh" || exit 3
RELEASE_ISSUE_NUMBER=7
MARKER_TOKEN=probe-token
VER=9.9.9
PUBLIC_URL=https://github.com/feel-flow/ff-dev-toolkit
ISSUE_RUNNING='{"number":7,"data":{"owner":{"token":"probe-token"}}}'
issue_lock() { :; }
issue_load() { :; }
issue_unlock() { RELEASE_ISSUE_UNLOCK_COMMIT=""; }
issue_comment() { printf 'COMMENT=%s\n' "$2"; }
issue_api() { printf '%s\n' '{"state":"closed"}'; }
case "${3:-}" in
  close-fail) issue_api() { case "$*" in *PATCH*) return 1 ;; *) printf '%s\n' '{"state":"closed"}' ;; esac; } ;;
  unlock-fail) issue_unlock() { return 1; } ;;
esac
CURRENT_STAGE=release
# The real finish() of release-dev-toolkit.sh, not a copy of its order
eval "$(sed -n '/^finish() {/,/^}/p' "$1/scripts/release-dev-toolkit.sh")"
declare -F finish >/dev/null || { echo "finish() を読めない"; exit 3; }
finish "$2" 0 "未同期の変更が無い"
PROBE
  released="$("$ENV_BIN" bash "$STATE/notice-probe.sh" "$REPO_ROOT" released 2>&1)" || released="rc=$?: $released"
  not_needed="$("$ENV_BIN" bash "$STATE/notice-probe.sh" "$REPO_ROOT" not-needed 2>&1)" || not_needed="rc=$?: $not_needed"
  if [[ "$not_needed" == "COMMENT=not-needed: 未同期の変更が無い。この実行では新しい版を公開していないので、この実行の X 告知は不要（前に公開した版の告知はその版の release Issue で確かめる）"$'\n'"RELEASE_NOTICE=not-needed"$'\n'"RELEASE_RESULT=not-needed"$'\n'"RELEASE_VERSION=9.9.9" &&
    "$released" == "COMMENT=released: v9.9.9 https://github.com/feel-flow/ff-dev-toolkit/releases/tag/v9.9.9。公開処理は完了。X 告知（@feelflow_ai）は未投稿で、本文末尾「リリース後の X 告知（最後に実施）」のチェック項目を最後の作業として行い、投稿 URL をこの Issue に記録する"$'\n'"RELEASE_NOTICE=pending https://github.com/$repo/issues/7"$'\n'"RELEASE_RESULT=released"$'\n'"RELEASE_VERSION=9.9.9" ]]; then
    ok "not-needed の close は告知不要と記録して投稿を求めず、released の close だけが告知を未投稿の作業として残す"
  else
    bad "release Issue の close が released と not-needed の告知の扱いを区別しない"
    printf '    | released → %s\n    | not-needed → %s\n' "$released" "$not_needed" >&2
  fi
  # A version is public once release finished; losing the Issue record (close
  # or lock release) must still leave exactly one pending notice, never one
  # beside a failure from inside issue_finish, and none for not-needed.
  local mode out pending unrecorded ok_all=1
  pending="RELEASE_NOTICE=pending https://github.com/$repo/issues/7"
  unrecorded="NG: [release] release Issue $(printf '#%s' 7) に終了を記録できない"
  for mode in close-fail unlock-fail; do
    out="$("$ENV_BIN" bash "$STATE/notice-probe.sh" "$REPO_ROOT" released "$mode" 2>&1)" || out="rc=$?: $out"
    if [[ "$out" != "rc=2: "*$'\n'"$unrecorded"$'\n'"NG: Release v9.9.9 は公開済みで、X 告知（@feelflow_ai）は未投稿"*$'\n'"$pending"$'\n'"RELEASE_RESULT=unavailable"$'\n'"RELEASE_VERSION=9.9.9" ]] ||
      [[ "$(grep -c '^RELEASE_NOTICE=' <<<"$out")" != 1 ]]; then
      ok_all=0; printf '    | released %s → %s\n' "$mode" "$out" >&2
    fi
    out="$("$ENV_BIN" bash "$STATE/notice-probe.sh" "$REPO_ROOT" not-needed "$mode" 2>&1)" || out="rc=$?: $out"
    if [[ "$out" != "rc=2: "*$'\n'"RELEASE_RESULT=unavailable"$'\n'"RELEASE_VERSION=9.9.9" || "$out" == *RELEASE_NOTICE=* ]]; then
      ok_all=0; printf '    | not-needed %s → %s\n' "$mode" "$out" >&2
    fi
  done
  if [[ "$ok_all" -eq 1 ]]; then
    ok "公開後に close や解放だけが失敗しても RELEASE_NOTICE=pending を 1 行だけ出し、not-needed の失敗では出さない"
  else bad "Issue への終了の記録に失敗した回の告知の扱いが違う"; fi
}
# CRLF in a release Issue body, at the two places the fixture cannot reach:
# the owner check that reads a running Issue, and a host whose jq prints CRLF
# (Windows jq.exe) while issue_write renders, sends and reads back the body.
release_crlf_probe() {
  local guard write
  cat >"$STATE/crlf-probe.sh" <<'PROBE'
set -u
. "$1/scripts/lib/release-issue-functions.sh" || exit 3
RELEASE_ISSUE_NUMBER=7
MARKER_TOKEN=probe-token
RELEASE_PIN=""
stop() { echo "STOP: $1"; exit 1; }
unavailable() { echo "UNAVAILABLE: $1"; exit 2; }
case "$2" in
  guard)
    now="$(date +%s)"
    body="$(printf '%s\r\n\r\n%s' "${RELEASE_ISSUE_PREFIX}{\"owner\":{\"token\":\"probe-token\",\"started\":${now}}} -->" '<!-- ff-release-state:end -->')"
    issue_api() { jq -n --arg body "$body" '{state:"open",body:$body}'; }
    issue_guard
    echo "GUARD=ok" ;;
  write)
    store="$3"
    jq() {
      local out rc=0
      out="$(command jq "$@")" || rc=$?
      [ -z "$out" ] || printf '%s\n' "$out" | awk '{ printf "%s\r\n", $0 }'
      return "$rc"
    }
    issue_api() {
      case "$*" in
        *$'\r'*) echo "CR in the API arguments" >&2; return 9 ;;
        *"-X POST"*) command jq -c '{body:.body}' >"$store"; printf '%s\n' '{"number":7}' ;;
        *"-X PATCH"*) command jq -c '{body:.body}' >"$store"; printf '%s\n' '{"number":7}' ;;
        *) command jq -n --slurpfile s "$store" '{number:7,state:"open",labels:[{name:"release"}],body:$s[0].body}' ;;
      esac
    }
    data='{"schema":1,"status":"queued","head":"0123456789abcdef0123456789abcdef01234567","due":"no","reason":"probe","drift":1,"fragments":0,"fixed_head":null,"owner":null}'
    if issue_write "$data" ""; then echo "WRITE=ok"; else echo "WRITE=failed"; fi
    # The update path: an existing Issue whose stored body is CRLF.
    row="$(command jq -c '{number:7, body:(.body | split("\n") | map(. + "\r") | join("\n"))}' "$store")"
    data="$(command jq -c '.drift = 2' <<<"$data")"
    if issue_write "$data" "$row"; then echo "PATCH=ok"; else echo "PATCH=failed"; fi ;;
esac
PROBE
  guard="$("$ENV_BIN" bash "$STATE/crlf-probe.sh" "$REPO_ROOT" guard 2>&1)" || guard="rc=$?: $guard"
  rm -f "$STATE/crlf-store.json"
  write="$("$ENV_BIN" bash "$STATE/crlf-probe.sh" "$REPO_ROOT" write "$STATE/crlf-store.json" 2>&1)" || write="rc=$?: $write"
  if [[ "$guard" == "GUARD=ok" && "$write" == "WRITE=ok"$'\n'"PATCH=ok" ]] &&
    jq -e '.body | (contains("\r") | not) and contains("- DRIFT_COUNT: 2") and (split("\n") | length > 10)' "$STATE/crlf-store.json" >/dev/null 2>&1; then
    ok "担当の照合は CRLF の本文を LF と同じに読み、jq が CRLF を出すホストでも issue_write の作成・更新は本文と API の引数（更新・読み戻しの URL の番号）に CR を入れない"
  else
    bad "CRLF の本文で担当の照合が止まる、または CR の入った本文を送った"
    printf '    | guard → %s\n    | write → %s\n' "$guard" "$write" >&2
  fi
}
# PATH 先頭の jq が jq -nr の各行末にだけ CR を付ける（Windows jq の生出力）。
# issue_body は CR を除いた LF を返し、告知欄は 1 回のまま。担当照合は CRLF の本文でも止まらない。
release_issue_jq_cr_probe() {
  local out started sha state
  started="$(date +%s)"
  sha="0123456789abcdef0123456789abcdef01234567"
  state="$(jq -nc --arg head "$sha" --argjson started "$started" \
    '{schema:1,status:"running",head:$head,due:"yes",reason:"probe",drift:0,fragments:0,fixed_head:null,owner:{executor:"probe",host:"probe",token:"probe-token",started:$started,expect_version:"1.2.3",approved_head:$head}}')"
  cat >"$STATE/jq-cr-probe.sh" <<'PROBE'
set -u
repo="$1"
state_dir="$2"
state_json="$3"
# Both shims below take their directory from $0 as PATH spelled it. Resolving it
# with cd/pwd turns "T//x" (the macOS TMPDIR ends in "/") into "T/x", the PATH
# prefix then fails to strip, and the shim runs itself until fork fails. A shim
# that cannot strip its own directory stops with 97 instead.
mkdir -p "$state_dir/crlf-jq"
cat >"$state_dir/crlf-jq/jq" <<'JQ'
#!/usr/bin/env bash
set -o pipefail
self="${0%/*}"
rest="${PATH#"$self:"}"
if [[ "$rest" == "$PATH" ]]; then
  echo "jq shim: own directory is not the PATH head, so the real jq is unreachable: $self" >&2
  exit 97
fi
PATH="$rest"
if [[ "${1:-}" == "-nr" ]]; then
  jq "$@" | sed $'s/$/\r/'
  exit $?
fi
exec jq "$@"
JQ
chmod +x "$state_dir/crlf-jq/jq"
export PATH="$state_dir/crlf-jq:$PATH"
# shellcheck source=/dev/null
. "$repo/scripts/lib/release-issue-functions.sh" || exit 3
GITHUB_INPUT=""
RELEASE_PIN=""
MARKER_TOKEN=probe-token
RELEASE_ISSUE_NUMBER=7
prefix='<!-- ff-release-state '
endmark='<!-- ff-release-state:end -->'
heading='## リリース後の X 告知（最後に実施）'
url='公開ポスト https://x.com/feelflow_ai/status/1'
# Keep the trailing LF. A bare command substitution would drop it, and that is
# the byte the sentinel in issue_body exists to preserve.
old_lf="$(printf '%s\n\n## 走行中\n\n%s\n%s\n%s\n' "${prefix}${state_json} -->" "$endmark" "$heading" "$url"; printf x)"
old_lf="${old_lf%x}"
old_crlf="${old_lf//$'\n'/$'\r\n'}"
plain_path="${PATH#"$state_dir/crlf-jq:"}"
# Keep trailing LFs. $(issue_body) alone drops them, so a CR that only protects
# a trailing LF would compare equal and the sentinel would not be tested.
body="$(issue_body "$state_json" "$old_crlf"; rc=$?; printf x; exit "$rc")" || { echo "BODY_RC=$?"; exit 1; }
body="${body%x}"
body_plain="$(PATH="$plain_path" issue_body "$state_json" "$old_crlf"; rc=$?; printf x; exit "$rc")" || { echo "PLAIN_RC=$?"; exit 1; }
body_plain="${body_plain%x}"
trail_lfs() {
  local s="$1" n=0
  while [[ "$s" == *$'\n' ]]; do s="${s%$'\n'}"; n=$((n + 1)); done
  printf '%s' "$n"
}
caller_body() {
  local s="$1"
  while [[ "$s" == *$'\n' ]]; do s="${s%$'\n'}"; done
  printf '%s' "$s"
}
line_trail="$(trail_lfs "$body")"
plain_trail="$(trail_lfs "$body_plain")"
if [[ "$(caller_body "$body")" == "$(caller_body "$body_plain")" && "$line_trail" -eq $((plain_trail + 1)) ]]; then
  echo LINE_CR_MATCH=yes
else
  echo "LINE_CR_MATCH=no line=$line_trail plain=$plain_trail"
fi
if [[ "$body" == *$'\r'* ]]; then echo BODY_HAS_CR=yes; else echo BODY_HAS_CR=no; fi
heading_count="$(printf '%s\n' "$body" | grep -c -F "$heading" || true)"
echo "HEADING_COUNT=$heading_count"
if [[ "$body" == *"$url"* ]]; then echo TAIL_URL=yes; else echo TAIL_URL=no; fi
# A second jq appends one CR after the whole -nr output, so the raw bytes end
# in LF CR. The rendered body must still match the real jq.
mkdir -p "$state_dir/end-cr-jq"
cat >"$state_dir/end-cr-jq/jq" <<'JQ'
#!/usr/bin/env bash
set -o pipefail
self="${0%/*}"
rest="${PATH#"$self:"}"
if [[ "$rest" == "$PATH" ]]; then
  echo "jq shim: own directory is not the PATH head, so the real jq is unreachable: $self" >&2
  exit 97
fi
PATH="$rest"
if [[ "${1:-}" == "-nr" ]]; then
  jq "$@"
  rc=$?
  printf '\r'
  exit "$rc"
fi
exec jq "$@"
JQ
chmod +x "$state_dir/end-cr-jq/jq"
body_end="$(PATH="$state_dir/end-cr-jq:$plain_path" issue_body "$state_json" "$old_lf"; rc=$?; printf x; exit "$rc")" || { echo "END_RC=$?"; exit 1; }
body_end="${body_end%x}"
body_end_plain="$(PATH="$plain_path" issue_body "$state_json" "$old_lf"; rc=$?; printf x; exit "$rc")" || { echo "END_PLAIN_RC=$?"; exit 1; }
body_end_plain="${body_end_plain%x}"
end_trail="$(trail_lfs "$body_end")"
end_plain_trail="$(trail_lfs "$body_end_plain")"
# LF then CR keeps two trailing LFs that $(jq) would have dropped, then printf
# adds one. The no-CR render has only that one added LF (measured 3 vs 1).
if [[ "$(caller_body "$body_end")" == "$(caller_body "$body_end_plain")" && "$end_trail" -eq $((end_plain_trail + 2)) ]]; then
  echo END_CR_MATCH=yes
else
  echo "END_CR_MATCH=no end=$end_trail plain=$end_plain_trail"
fi
issue_api() { jq -nc --arg body "$old_crlf" '{number:7,state:"open",body:$body,labels:[{name:"release"}]}'; }
stop() { echo "STOP:$*"; return 1; }
unavailable() { echo "UNAVAILABLE:$*"; return 2; }
guard_rc=0
issue_guard || guard_rc=$?
echo "GUARD_RC=$guard_rc"
PROBE
  out="$("$ENV_BIN" bash "$STATE/jq-cr-probe.sh" "$REPO_ROOT" "$STATE" "$state" 2>&1)" || out="rc=$?: $out"
  if [[ "$out" == *"BODY_HAS_CR=no"* && "$out" == *"HEADING_COUNT=1"* && "$out" == *"TAIL_URL=yes"* && "$out" == *"GUARD_RC=0"* && "$out" == *"LINE_CR_MATCH=yes"* && "$out" == *"END_CR_MATCH=yes"* ]]; then
    ok "jq の生出力に CR が付いても組み立てた本文は LF で告知欄を 1 回だけ残し、CRLF の本文でも担当を照合できる"
  else
    bad "jq の生出力に付けた CR の組み立てか、CRLF の本文での担当の照合が違う"
    printf '    | %s\n' "$out" >&2
  fi
}
wait_release_hook_result() {
  local attempt
  for ((attempt = 0; attempt < 100; attempt++)); do
    [[ ! -f "$SSOT/.git/ff-release-hook-result" ]] || return 0
    sleep 0.1
  done
  return 1
}

release_issue_cases() {
  echo "-- release: private Issue handoff and fixed HEAD --"
  local issue_db="$STATE/release-issues.json" approved version before pub_before saved first second private_repo dry_plan forged pinned other tail_before notice_order crlf_dry_rc lock_ref lock_before lock_after push_before push_after mode c resolved
  lock_ref="refs/heads/ff-release/issue-transaction"
  lock_push_count() {
    if [[ -f "$STATE/lock-push.log" ]]; then
      awk 'END { print NR + 0 }' "$STATE/lock-push.log"
    else
      echo 0
    fi
  }
  cp "$REPO_ROOT/scripts/lib/release-issue-functions.sh" "$SSOT/scripts/lib/"
  mv "$STUB_BIN/gh" "$STUB_BIN/gh-legacy"
  cp "$SCRIPT_DIR/fixtures/release-issue-gh.py" "$STUB_BIN/gh.py"
  write_stub "$STUB_BIN/gh" <<'STUB'
#!/usr/bin/env bash
exec "$RELEASE_RT_REAL_PYTHON" "$0.py" "$@"
STUB
  # The actual clone transports remain local; only URL identification is stubbed.
  export RELEASE_RT_GIT RELEASE_RT_REAL_PYTHON
  RELEASE_RT_GIT="$(command -v git)"
  write_stub "$STUB_BIN/git" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  "config --local --get-all remote.origin.url"|"remote get-url --push --all origin")
    printf '%s/%s/%s%s\n' 'https://github.com' 'feel-flow' 'feelflow-' 'plugins.git' ;;
  *)
    case " $* " in
      *" push "*":refs/heads/ff-release/issue-transaction "*)
        printf '%s\n' "$*" >>"$RELEASE_RT_STATE/lock-push.log"
        if [[ -f "$RELEASE_RT_STATE/lock-takeover-barrier" ]]; then
          expected_parent="$(cat "$RELEASE_RT_STATE/lock-takeover-barrier")"
          push_src=""
          for arg in "$@"; do
            case "$arg" in
              *:refs/heads/ff-release/issue-transaction) push_src="${arg%%:*}" ;;
            esac
          done
          if [[ -n "$push_src" && "$("$RELEASE_RT_GIT" rev-parse --verify --quiet "${push_src}^" 2>/dev/null || true)" == "$expected_parent" ]]; then
            if mkdir "$RELEASE_RT_STATE/lock-barrier-a" 2>/dev/null; then
              :
            else
              mkdir "$RELEASE_RT_STATE/lock-barrier-b" 2>/dev/null || true
            fi
            for ((barrier_i = 0; barrier_i < 100; barrier_i++)); do
              [[ -d "$RELEASE_RT_STATE/lock-barrier-a" && -d "$RELEASE_RT_STATE/lock-barrier-b" ]] && break
              sleep 0.1
            done
          fi
        fi ;;
    esac
    exec "$RELEASE_RT_GIT" "$@" ;;
esac
STUB
  # An older gh rejects --slurp when the actual issue_begin reads the release Issue list. The
  # capability check must stop first and name gh, not the list read (Issue `#3177`).
  : >"$STATE/gh.no-slurp"
  run_orch --dry-run
  rm -f "$STATE/gh.no-slurp"
  if [[ "$RC" -eq 1 ]] && has 'NG: [preflight] gh が gh api --slurp に対応していない' && has 'gh を新しくしてから再実行する' \
    && ! has 'release Issue 一覧を読み取れない' && ! has 'unknown flag: --slurp' && [[ ! -e "$issue_db" ]]; then
    ok "古い gh は release Issue の読み取りより前に、gh の更新を名指しして止まる"
  else bad "古い gh の停止理由が gh の能力不足を名指ししない (rc=$RC)"; dump; fi
  printf '%s\n' '- 受付中のリリース' >"$SSOT/changelog.d/2649.fixed.release-issue.md"
  commit_push "fix: release handoff fixture"
  iso_ago 3600 >"$STATE/published_at"
  run_orch --update-release-issue --dry-run
  if [[ "$RC" -eq 0 && ! -e "$issue_db" ]] && has "PLAN: release Issue を作成"; then
    ok "受付 dry-run は作成予定だけを出す"
  else bad "受付 dry-run が書き込んだ、または作成予定が無い (rc=$RC)"; dump; fi
  dry_plan="$OUT"
  private_repo="$(printf '%s%s' 'feel-flow/feelflow-' 'plugins')"
  jq -n --arg repo "$private_repo" '{full_name:$repo,private:true,visibility:"private"}' >"$STATE/issue-repo.json"
  printf '[]\n' >"$STATE/issue-list.json"
  jq -n --arg published "$(cat "$STATE/published_at")" '{published_at:$published}' >"$STATE/issue-due.json"
  jq -n --arg path "$STATE" --arg repo "https://github.com/$private_repo" '
    {version:1,responses:[
      {operation:"release.issue-repo",scope:{repository:$repo},phase:"queue",body:($path+"/issue-repo.json")},
      {operation:"release.issue-list",scope:{repository:$repo},phase:"queue",body:($path+"/issue-list.json"),last:true},
      {operation:"release.latest-due",scope:{repository:"https://github.com/feel-flow/ff-dev-toolkit"},phase:"due",body:($path+"/issue-due.json")}
    ]}' >"$STATE/issue-index.json"
  rm -f "$STATE/gh-leaks.log"
  : >"$STATE/issue-denied"
  : >"$STATE/gh.reject"
  : >"$STATE/gh.no-slurp"
  run_orch --update-release-issue --dry-run --github-input "$STATE/issue-index.json"
  rm -f "$STATE/issue-denied" "$STATE/gh.reject" "$STATE/gh.no-slurp"
  if [[ "$RC" -eq 0 && "$OUT" == "$dry_plan" && ! -e "$issue_db" && ! -e "$STATE/gh-leaks.log" ]]; then
    ok "raw-file と gh は受付 dry-run の判定・出力が同じ（--github-input の受付 dry-run は gh を 1 回も呼ばない）"
  else bad "raw-file と gh の受付 dry-run の判定が違う、または gh が呼ばれた (rc=$RC)"; dump; fi
  # --update-release-issue skips preflight, so live/dry-run gh and live --github-input runs must
  # check gh presence/capability before touching the lock ref or Issue list (Issue `#3184`).
  : >"$STATE/gh.no-slurp"
  for mode in queue-live queue-dry-run queue-file-live; do
    lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
    push_before="$(lock_push_count)"
    case "$mode" in
      queue-live) run_orch --update-release-issue ;;
      queue-dry-run) run_orch --update-release-issue --dry-run ;;
      queue-file-live) run_orch --update-release-issue --github-input "$STATE/issue-index.json" ;;
    esac
    if [[ "$RC" -eq 1 ]] && has 'NG: [init] gh が gh api --slurp に対応していない' && has "path=$STUB_BIN/gh" \
      && has 'gh version 2.45.0' && has 'gh を新しくしてから再実行する' \
      && ! has 'release Issue 一覧を読み取れない' && ! has 'unknown flag: --slurp' \
      && [[ "$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)" == "$lock_before" \
      && "$(lock_push_count)" == "$push_before" && ! -e "$issue_db" ]]; then
      ok "古い gh の受付更新（${mode}）は lock ref を push せず、NG 行で gh の能力不足を名指しして止まる"
    else bad "古い gh の受付更新（${mode}）が gh を名指しして止まらない (rc=$RC)"; dump; fi
  done
  rm -f "$STATE/gh.no-slurp"
  lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
  push_before="$(lock_push_count)"
  : >"$STATE/gh.help-fail"
  run_orch --update-release-issue
  rm -f "$STATE/gh.help-fail"
  if [[ "$RC" -eq 1 ]] && has 'NG: [init] gh api --slurp の対応を判定不能' && has 'rc=1・先頭行: gh: help is unavailable' \
    && has 'gh を新しくしてから再実行する' \
    && [[ "$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)" == "$lock_before" \
    && "$(lock_push_count)" == "$push_before" && ! -e "$issue_db" ]]; then
    ok "gh api --help が失敗する受付更新も lock ref を push せず判定不能を名指しして止まる"
  else bad "判定不能な gh の受付更新の診断が違う (rc=$RC)"; dump; fi
  git clone -q -b develop "$SSOT_ORIGIN" "$TMP/other-releaser"
  release_case_init_clone "$TMP/other-releaser"
  : >"$STATE/issue-race"
  bash "$SSOT/scripts/release-dev-toolkit.sh" --update-release-issue >"$STATE/first-issue.log" 2>&1 &
  first=$!
  bash "$TMP/other-releaser/scripts/release-dev-toolkit.sh" --update-release-issue >"$STATE/second-issue.log" 2>&1 &
  second=$!
  wait "$first" || true
  wait "$second" || true
  rm "$STATE/issue-race"
  OUT="$(cat "$STATE/first-issue.log" "$STATE/second-issue.log")"
  if has "RELEASE_ISSUE_URL=" && jq -e 'length == 1 and .[0].comments == []' "$issue_db" >/dev/null; then
    ok "別 clone から同時に更新しても受付中 Issue は 1 件"
  else bad "同時更新で受付中 Issue が 1 件にならない"; dump; return; fi
  if release_notice_once 0 && jq -e '.[0].body | split("\n") | (.[-4:] | all(startswith("- [ ] "))) and (.[-2] | contains("@feelflow_ai"))' "$issue_db" >/dev/null; then
    ok "新規の受付 Issue は本文末尾に @feelflow_ai の告知チェック項目を 1 回だけ持つ"
  else bad "新規の受付 Issue の末尾に告知チェック項目が無い、または重複"; dump; fi

  # The announcement is done by a person on the Issue page: a checked box and
  # the post URL must survive every later rewrite of the machine-owned part.
  jq '.[0].body |= (sub("- \\[ \\] "; "- [x] ") + "\n\n公開ポスト https://x.com/feelflow_ai/status/1")' "$issue_db" >"$STATE/notice-edit.json"
  cp "$STATE/notice-edit.json" "$issue_db"
  tail_before="$(release_issue_tail 0)"
  git -C "$SSOT" commit -qm "docs: latest neutral commit" --allow-empty
  git -C "$SSOT" push -q origin develop
  run_orch --update-release-issue
  approved="$(git -C "$SSOT" rev-parse HEAD)"
  if [[ "$RC" -eq 0 ]] && jq -e --arg sha "$approved" 'length == 1 and .[0].comments == [] and (.[0].body | contains($sha))' "$issue_db" >/dev/null; then
    ok "既存の受付中 Issue を同じ番号・コメントなしで更新"
  else bad "既存の受付中 Issue を更新できない"; dump; fi
  if [[ -n "$tail_before" && "$(release_issue_tail 0)" == "$tail_before" ]] && release_notice_once 0; then
    ok "受付の更新は末尾のチェック状態・投稿 URL をそのまま保ち、告知欄を重複追加しない"
  else bad "受付の更新が末尾の告知欄を変えた、または重複追加した"; dump; fi

  # An Issue created before this section existed gets it once, then stays put.
  saved="$(cat "$issue_db")"
  jq '.[0].body |= (split("\n") | .[0:(index("<!-- ff-release-state:end -->") + 1)] | join("\n"))' <<<"$saved" >"$issue_db"
  run_orch --update-release-issue
  first="$(jq -r '.[0].body' "$issue_db")"
  run_orch --update-release-issue
  if [[ "$RC" -eq 0 ]] && release_notice_once 0 && [[ "$(jq -r '.[0].body' "$issue_db")" == "$first" ]] &&
    jq -e '.[0].comments == []' "$issue_db" >/dev/null; then
    ok "告知欄の無い旧 Issue には受付の更新で 1 回だけ足し、次の更新では本文を変えない"
  else bad "旧 Issue への告知欄の追加が 1 回にならない"; dump; fi
  # The shape that stopped a release: CRLF on every line but the last one,
  # which has no line break. It is read as the same state and rewritten once
  # without CR; the dry-run only plans that rewrite.
  jq '.[0].body |= (split("\n") | (.[0:-1] | map(. + "\r")) + .[-1:] | join("\n"))' <<<"$saved" >"$issue_db"
  run_orch --update-release-issue --dry-run
  crlf_dry_rc="$RC"
  if [[ "$RC" -eq 0 ]] && has "を更新（HEAD=" && jq -e '.[0].body | contains("\r")' "$issue_db" >/dev/null; then
    crlf_dry_rc=0
  else crlf_dry_rc="${RC}-wrote-or-no-plan"; fi
  run_orch --update-release-issue
  if [[ "$crlf_dry_rc" == 0 && "$RC" -eq 0 ]] && jq -e '(.[0].body | contains("\r") | not) and .[0].comments == []' "$issue_db" >/dev/null &&
    [[ "$(jq -r '.[0].body' "$issue_db")" == "$(jq -r '.[0].body' <<<"$saved")" ]] && release_notice_once 0; then
    ok "CRLF の受付本文（最終行だけ改行なし）も LF と同じ状態として読み、更新で CR の無い本文へ書き直して末尾を保つ"
  else bad "CRLF の受付本文を読めない、または書き直しで CR・末尾が残らない (dry-run rc=$crlf_dry_rc)"; dump; fi
  printf '%s\n' "$saved" >"$issue_db"

  # HEAD が変わる更新。本文全体が CRLF でも終端行を見つけ、告知欄を残した LF へ書く。
  # 読み戻しはその書き込みを CRLF で返す（既に CR がある本文は重ねて変換しない）。
  jq '.[0].body |= gsub("\n"; "\r\n")' "$issue_db" >"$STATE/crlf-body.json"
  cp "$STATE/crlf-body.json" "$issue_db"
  : >"$STATE/issue-readback-crlf"
  commit_push "docs: crlf body rewrite"
  run_orch --update-release-issue
  rm -f "$STATE/issue-readback-crlf"
  approved="$(git -C "$SSOT" rev-parse HEAD)"
  if [[ "$RC" -eq 0 ]] && jq -e --arg sha "$approved" 'length == 1 and (.[0].body | contains($sha) and (contains("\r") | not))' "$issue_db" >/dev/null &&
    [[ "$(release_issue_tail 0)" == *"公開ポスト https://x.com/feelflow_ai/status/1"* ]] && release_notice_once 0; then
    ok "CRLF の本文でも終端行を見つけ、告知欄を残した LF の本文へ更新する"
  else bad "CRLF の本文の更新が止まる、または告知欄か CR の扱いが違う"; dump; fi

  saved="$(cat "$issue_db")"
  jq '. + [.[0] | .number = 2]' <<<"$saved" >"$issue_db"
  run_orch --update-release-issue
  if [[ "$RC" -eq 1 ]] && has "$(printf '#%s, #%s' 1 2)"; then ok "受付中の重複は全番号を示して停止"; else bad "重複した受付を更新した"; dump; fi
  printf '%s\n' "$saved" >"$issue_db"

  version="$(jq -r .version "$SSOT/plugins/ff-dev-toolkit/.claude-plugin/plugin.json" | awk -F. '{ print $1 "." $2 "." ($3 + 1) }')"
  before="$(count_runall)"
  pub_before="$(git -C "$PUB_ORIGIN" rev-parse main)"
  other="$TMP/other-releaser"
  git -C "$other" pull -q --ff-only origin develop
  printf '%s\n' 'outside approval' >"$other/plugins/ff-dev-toolkit/scripts/unapproved.txt"
  jq --arg version "$version" '.version = $version' "$other/plugins/ff-dev-toolkit/.claude-plugin/plugin.json" >"$STATE/forged-version.json"
  cp "$STATE/forged-version.json" "$other/plugins/ff-dev-toolkit/.claude-plugin/plugin.json"
  jq --arg version "$version" '.version = $version' "$other/plugins/ff-dev-toolkit/.codex-plugin/plugin.json" >"$STATE/forged-codex-version.json"
  cp "$STATE/forged-codex-version.json" "$other/plugins/ff-dev-toolkit/.codex-plugin/plugin.json"
  awk -v v="$version" '/^## \[Unreleased\]$/ {print; print ""; print "## [" v "] - 2026-11-06"; print ""; print "### 修正"; print ""; print "- Unapproved payload."; next} {print}' \
    "$other/oss/ff-dev-toolkit/CHANGELOG.md" >"$STATE/forged-changelog.md"
  cp "$STATE/forged-changelog.md" "$other/oss/ff-dev-toolkit/CHANGELOG.md"
  git -C "$other" add -A
  git -C "$other" commit -qm "release: ff-dev-toolkit v$version" -m "Release-Issue: $(printf '#%s' 1)"
  forged="$(git -C "$other" rev-parse HEAD)"
  git -C "$other" push -q origin develop
  run_orch --executor first --expect-version "$version" --approved-head "$approved"
  if [[ "$RC" -eq 1 && "$(git -C "$SSOT" rev-parse HEAD)" == "$approved" ]] && has "ADVANCE=public" && ! has "RELEASE_STAGE=gate"; then
    ok "件名と Issue 番号を似せた未承認コミットは checkout と検査より前に停止"
  else bad "件名と Issue 番号だけで未承認コミットを受け入れた"; dump; fi
  git -C "$SSOT_ORIGIN" update-ref refs/heads/develop "$approved" "$forged"
  # Live --github-input release runs read the private Issue via live gh, so an older gh must stop
  # in preflight before acquiring the in-flight marker or pushing the lock ref (Issue `#3184`).
  saved="$(cat "$issue_db")"
  : >"$STATE/gh.no-slurp"
  for mode in file-live-full file-live-only-release; do
    lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
    push_before="$(lock_push_count)"
    case "$mode" in
      file-live-full) run_orch --github-input "$STATE/issue-index.json" --executor first --expect-version "$version" --approved-head "$approved" ;;
      file-live-only-release) run_orch --only release --github-input "$STATE/issue-index.json" --executor first --expect-version "$version" --approved-head "$approved" ;;
    esac
    if [[ "$RC" -eq 1 ]] && has 'NG: [preflight] gh が gh api --slurp に対応していない' && has "path=$STUB_BIN/gh" \
      && has 'gh version 2.45.0' && has 'gh を新しくしてから再実行する' \
      && ! has 'release Issue 一覧を読み取れない' && ! has 'unknown flag: --slurp' && ! has 'RELEASE_STAGE=prepare' \
      && [[ ! -d "$SSOT/.git/ff-release-in-flight" && "$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)" == "$lock_before" \
      && "$(lock_push_count)" == "$push_before" && "$(cat "$issue_db")" == "$saved" ]]; then
      ok "古い gh の --github-input 本実行（${mode}）は lock ref を push する前に gh の path・版・復旧方法を名指しして止まる"
    else bad "古い gh の --github-input 本実行（${mode}）が lock 前に gh を名指しして止まらない (rc=$RC)"; dump; fi
  done
  rm -f "$STATE/gh.no-slurp"
  # Missing gh keeps unavailable (rc=2) before lock/marker on both live --github-input and --update-release-issue.
  mkdir -p "$TMP/no-gh-bin"
  for c in bash jq awk cat sed rm rmdir mkdir mktemp dirname basename date hostname tr grep sort head tail wc cp mv; do
    resolved="$(command -v "$c")" || resolved=""
    [[ -n "$resolved" ]] || { bad "no-gh fixture: missing $c"; continue; }
    ln -sf "$resolved" "$TMP/no-gh-bin/$c"
  done
  for c in git python3 npm node; do ln -sf "$STUB_BIN/$c" "$TMP/no-gh-bin/$c"; done
  lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
  push_before="$(lock_push_count)"
  PATH="$TMP/no-gh-bin" run_orch --github-input "$STATE/issue-index.json" --executor first --expect-version "$version" --approved-head "$approved"
  if [[ "$RC" -eq 2 ]] && has 'PLAN: private release Issue の live 更新と fresh GET を同じ実行で行う' \
    && has 'release Issue の更新には排他区間内で live read/write できる gh が必要' \
    && [[ ! -d "$SSOT/.git/ff-release-in-flight" && "$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)" == "$lock_before" \
    && "$(lock_push_count)" == "$push_before" && "$(cat "$issue_db")" == "$saved" ]]; then
    ok "gh 不在の --github-input 本実行は lock ref を push する前に PLAN と unavailable で止まる"
  else bad "gh 不在の --github-input 本実行の止まり方が違う (rc=$RC)"; dump; fi
  lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
  push_before="$(lock_push_count)"
  PATH="$TMP/no-gh-bin" run_orch --update-release-issue
  if [[ "$RC" -eq 2 ]] && has 'RELEASE_RESULT=unavailable' && has 'gh が PATH に無い' \
    && [[ "$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)" == "$lock_before" \
    && "$(lock_push_count)" == "$push_before" && "$(cat "$issue_db")" == "$saved" ]]; then
    ok "gh 不在の受付更新（--update-release-issue）は他モードと同じ unavailable（rc=2）で lock ref を push せず止まる"
  else bad "gh 不在の受付更新の終了コードまたは診断が違う (rc=$RC)"; dump; fi
  lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
  push_before="$(lock_push_count)"
  PATH="$TMP/no-gh-bin" run_orch --update-release-issue --github-input "$STATE/issue-index.json"
  if [[ "$RC" -eq 2 ]] && has 'PLAN: private release Issue の live 更新と fresh GET を同じ実行で行う' \
    && has 'release Issue の更新には排他区間内で live read/write できる gh が必要' \
    && [[ "$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)" == "$lock_before" \
    && "$(lock_push_count)" == "$push_before" && "$(cat "$issue_db")" == "$saved" ]]; then
    ok "gh 不在の受付更新（--github-input 本実行）は lock ref を push する前に PLAN と unavailable で止まる"
  else bad "gh 不在の受付更新（--github-input 本実行）の止まり方が違う (rc=$RC)"; dump; fi
  # Full --dry-run --github-input passes preflight and real issue_begin without ever calling gh.
  rm -f "$STATE/gh-leaks.log"
  : >"$STATE/gh.reject"
  run_orch --dry-run --github-input "$STATE/issue-index.json"
  rm -f "$STATE/gh.reject"
  if [[ "$RC" -eq 2 ]] && has 'PLAN: release Issue の担当を取得し' && has 'RELEASE_STAGE=preflight STATUS=plan' && ! has 'NG: [preflight]' && [[ ! -e "$STATE/gh-leaks.log" ]]; then
    ok "全段 --dry-run --github-input は本物の issue_begin を通っても gh を 1 回も呼ばない"
  else bad "全段 --dry-run --github-input が preflight で止まった、または gh を呼んだ (rc=$RC)"; dump; fi
  : >"$STATE/issue-denied"
  run_orch --executor first --expect-version "$version" --approved-head "$approved"
  rm "$STATE/issue-denied"
  if [[ "$RC" -eq 2 ]] && has "RELEASE_RESULT=unavailable" && ! has "RELEASE_STAGE=prepare"; then
    ok "private リポジトリを確認できない実行は prepare 前に停止"
  else bad "private リポジトリを確認せずに進んだ"; dump; fi

  : >"$STATE/issue-readback-mismatch"
  run_orch --executor first --expect-version "$version" --approved-head "$approved"
  rm "$STATE/issue-readback-mismatch"
  if [[ "$RC" -eq 1 ]] && has "読み戻し" && ! has "RELEASE_STAGE=prepare"; then
    ok "担当 token の読み戻し不一致は prepare 前に停止"
  else bad "担当 token の読み戻し不一致で停止しない"; dump; fi
  run_orch --executor second --expect-version "$version" --approved-head "$approved"
  if [[ "$RC" -eq 1 ]] && has "first が走行中" && ! has "RELEASE_STAGE=prepare"; then
    ok "別 token の担当が走行中なら prepare 前に停止"
  else bad "走行中の担当を上書きした"; dump; fi
  [[ "$(count_runall)" == "$before" && "$(git -C "$PUB_ORIGIN" rev-parse main)" == "$pub_before" ]] || bad "担当を取得できない回が公開へ進んだ"
  # Expire the simulated abandoned owner without wall-clock sleeps.
  saved="$(jq -c '.[0].body |= sub("\"started\":[0-9]+"; "\"started\":1")' "$issue_db")"
  printf '%s\n' "$saved" >"$issue_db"
  : >"$STATE/public-layout.red"
  run_orch --executor second --take-over --expect-version "$version" --approved-head "$approved"
  rm "$STATE/public-layout.red"
  if [[ "$RC" -eq 1 ]] && has "RELEASE_FIXED_HEAD=" && has "RELEASE_RESULT=stopped" &&
    jq -e '.[0] | (.state == "open") and (.body | contains("\"owner\":null")) and (.comments | any(contains("stopped (gate)")))' "$issue_db" >/dev/null; then
    ok "固定後の停止は担当欄を空にし、走行中 Issue に停止段と再開方法を記録"
  else bad "固定後の停止を再開できる形で記録できない"; dump; fi
  # The public-layout red of the fixed tree is a tree red too (Issue `#3195`).
  if jq -e '.fixed_head != null and .gate_red == .fixed_head' <<<"$(release_issue_state 0)" >/dev/null &&
    [[ "$(stop_tail 3)" == "次の一手: "*"同じ引数で再実行する。"*"--withdraw-pinned $(release_issue_state 0 | jq -r .fixed_head)"* ]] &&
    [[ "$(jq -r '.[0].comments[-1]' "$issue_db")" == "stopped (gate): "*"再開: scripts/release-dev-toolkit.sh --executor <担当名> --expect-version ${version} --approved-head ${approved}。"*"--withdraw-pinned $(release_issue_state 0 | jq -r .fixed_head)"* ]]; then
    ok "固定した木の公開配置の赤も gate の赤を記録し、停止文と「再開:」行が同じ引数の再実行に続けて取り下げを案内する"
  else bad "固定した木の公開配置の赤を gate の赤として記録・案内しない"; dump; fi
  if [[ "$(release_issue_tail 0)" == "$tail_before" ]] && release_notice_once 0; then
    ok "担当の取得・固定・停止の書き込みも末尾の告知欄をそのまま保つ"
  else bad "担当情報の更新が末尾の告知欄を変えた"; dump; fi
  if ! has "RELEASE_NOTICE=" && [[ "$dry_plan" != *"RELEASE_NOTICE="* ]]; then
    ok "停止した本実行と dry-run は RELEASE_NOTICE= を出さない"
  else bad "停止または dry-run が RELEASE_NOTICE= を出した"; dump; fi
  pinned="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
  git -C "$other" fetch -q origin develop
  git -C "$other" checkout -q --detach "$pinned"
  cp -R "$SSOT/plugins/ff-media-toolkit/node_modules" "$other/plugins/ff-media-toolkit/"
  saved="$(cat "$issue_db")"
  RC=0
  OUT="$(RELEASE_RT_MEDIA="$(cd "$other/plugins/ff-media-toolkit" && pwd -P)" \
    bash "$other/scripts/release-dev-toolkit.sh" --public "$PUB" --dry-run 2>&1)" || RC=$?
  if [[ "$RC" -eq 0 && "$(release_head)" == "$pinned" && "$(cat "$issue_db")" == "$saved" ]] && has "RELEASE_RESULT=dry-run" &&
    has "⚠ 走行中の release Issue の固定した木（${pinned}）は gate の最後の判定で赤だった — " && has "--withdraw-pinned $pinned --dry-run"; then
    ok "別 clone で固定 SHA の dry-run ができ、その木が gate の最後の判定で赤だったことと取り下げの経路を警告する"
  else bad "別 clone で固定 SHA の承認を取り直せない、または固定した木の gate の赤を警告しない"; dump; fi
  printf '%s\n' pinned >"$STATE/runall.advance"
  run_orch --public ../public --executor second --expect-version "$version" --approved-head "$approved"
  if [[ "$RC" -eq 0 ]] && has "RELEASE_RESULT=released" &&
    [[ "$(count_runall)" -eq "$((before + 2))" ]] &&
    git -C "$SSOT_ORIGIN" cat-file -e develop:plugins/ff-dev-toolkit/scripts/next-release.txt &&
    ! git -C "$PUB_ORIGIN" cat-file -e main:plugins/ff-dev-toolkit/scripts/next-release.txt 2>/dev/null &&
    jq -e 'length == 2 and .[0].state == "closed" and .[1].state == "open" and (.[0].comments | any(contains("から引き継ぎ"))) and (.[0].comments | any(contains("released:")))' "$issue_db" >/dev/null; then
    ok "別 clone の前進は次の Issue へ回し、固定した版だけ公開して走行中 Issue を閉じる"
  else bad "固定リリースの公開・比較リンク・次の受付の分離に失敗 (rc=$RC)"; dump; fi
  if jq -e 'has("gate_red") | not' <<<"$(release_issue_state 0)" >/dev/null &&
    jq -e '.[0].body | contains("固定した木の gate") | not' "$issue_db" >/dev/null; then
    ok "gate が赤でないと判定して公開まで進んだ回は、前回の gate の赤の記録を残さず閉じる"
  else bad "公開まで進んだ release Issue に前回の gate の赤の記録が残った"; dump; fi
  # Closing means publication is done; the X announcement is still open work.
  notice_order="$(printf '%s\n' "$OUT" | awk '/^RELEASE_NOTICE=/ { n = NR } /^RELEASE_RESULT=/ { r = NR } END { print (n && r && n < r) ? "before" : "other" }')"
  if [[ "$notice_order" == before ]] && has "RELEASE_NOTICE=pending https://github.com/$private_repo/issues/1" &&
    jq -e '.[0].comments | any(startswith("released:") and contains("公開処理は完了") and contains("X 告知（@feelflow_ai）は未投稿"))' "$issue_db" >/dev/null &&
    [[ "$(release_issue_tail 0)" == "$tail_before" ]] && release_notice_once 1; then
    ok "公開完了の close は X 告知を未投稿の別作業としてコメントと RELEASE_NOTICE=pending で残し、次の受付にも告知欄を付ける"
  else bad "公開完了の close が X 告知の残りを示さない (order=$notice_order)"; dump; fi
  release_notice_finish_probe
  release_crlf_probe
  release_issue_jq_cr_probe

  if [[ -n "$HOOK" && -f "$HOOK" ]]; then
    mkdir -p "$SSOT/.claude/hooks"
    cp "$HOOK" "$SSOT/.claude/hooks/post-merge-dev-toolkit-sync.sh"
    cp "$REPO_ROOT/.claude/hooks/session-start-sync-drift.sh" "$SSOT/.claude/hooks/"
    printf '%s\n' plugins/ff-dev-toolkit/skills/demo/SKILL.md changelog.d/2649.fixed.release-issue.md >"$STATE/pr-files"
    local merge_event='{"tool_input":{"command":"gh pr merge 77 --squash"}}'
    OUT="$(bash "$SSOT/.claude/hooks/post-merge-dev-toolkit-sync.sh" <<<"$merge_event" 2>&1)"
    if ! wait_release_hook_result; then bad "PostToolUse の受付更新が完了しない"; dump; return; fi
    : >"$STATE/drift.stale"
    OUT="$(bash "$SSOT/.claude/hooks/session-start-sync-drift.sh" </dev/null 2>&1)"
    if has "issues/2 RELEASE_DUE=" && ! has "しますか"; then ok "SessionStart は前回の受付 URL と時期だけ通知"; else bad "前回の受付通知"; dump; fi
    if ! wait_release_hook_result; then bad "SessionStart の受付失敗が記録されない"; dump; return; fi
    rm "$STATE/drift.stale"
    OUT="$(bash "$SSOT/.claude/hooks/post-merge-dev-toolkit-sync.sh" <<<"$merge_event" 2>&1)"
    if has "最新の未同期件数を確かめられない" && ! has "しますか"; then ok "PostToolUse は前回の受付失敗の理由だけ通知"; else bad "前回の受付失敗の通知"; dump; fi
    wait_release_hook_result || bad "PostToolUse の再更新が完了しない"
    # An older gh during hook-triggered queue update must surface gh capability shortage in the hook message.
    lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
    push_before="$(lock_push_count)"
    : >"$STATE/gh.no-slurp"
    OUT="$(bash "$SSOT/.claude/hooks/session-start-sync-drift.sh" </dev/null 2>&1)"
    if ! wait_release_hook_result; then
      rm -f "$STATE/gh.no-slurp"
      bad "SessionStart の古い gh による受付失敗が記録されない"; dump; return
    fi
    lock_after="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
    push_after="$(lock_push_count)"
    rm -f "$STATE/gh.no-slurp"
    OUT="$(bash "$SSOT/.claude/hooks/post-merge-dev-toolkit-sync.sh" <<<"$merge_event" 2>&1)"
    if has "ff-dev-toolkit の受付を更新できません（NG: [init] gh が gh api --slurp に対応していない" \
      && has "path=$STUB_BIN/gh" && has "gh version 2.45.0" \
      && ! has "release Issue 一覧を読み取れない" && ! has "しますか" \
      && [[ "$lock_after" == "$lock_before" && "$push_after" == "$push_before" ]]; then
      ok "古い gh の受付更新失敗は lock ref を push せず、hook の通知文に gh の能力不足が載る"
    else bad "古い gh の受付更新失敗が hook の通知文に載らない、または lock ref が動いた"; dump; fi
    wait_release_hook_result || bad "PostToolUse の古い gh 確認後の再更新が完了しない"
  fi
  release_withdraw_cases
  release_lock_takeover_cases
}
# $1=Issue index: the state JSON on the first line of the body
release_issue_state() {
  jq -c --argjson i "$1" '.[$i].body | split("\n")[0] | rtrimstr("\r") | ltrimstr("<!-- ff-release-state ") | rtrimstr(" -->") | fromjson' \
    "$STATE/release-issues.json"
}
release_out_value() { printf '%s\n' "$OUT" | awk -F= -v k="$1" '$1 == k { v = $2 } END { print v }'; }
# The fixed tree itself is red at the gate (Issue `#3195`): unless the red comes from
# the environment, a rerun with the same arguments stops at the same red, so the stop
# and the 再開: line follow the rerun with the withdrawal, which closes the running
# Issue with a record. The record follows the gate's last verdict: a stop before the
# gate keeps it, a stale-only red clears it and is not withdrawable, and stops that
# reach no verdict on the tree (run-all's policy stop, suites that only failed to
# start) do not record it. After the withdrawal, the dry-run prepares the late fix as
# a new version and leaves the prepared untagged version as an intermediate one.
release_withdraw_cases() {
  echo "-- release: withdraw a running Issue whose fixed tree is red at the gate --"
  local issue_db="$STATE/release-issues.json" v2 h2 fixed saved queued tip state last two
  two="$(printf '#%s' 2)"
  # The hook cases copy hooks into the checkout; record them with the change so the tree is clean.
  git -C "$SSOT" fetch -q origin
  git -C "$SSOT" checkout -q -B develop refs/remotes/origin/develop
  printf '%s\n' '- 固定した木の gate が赤のリリース' >"$SSOT/changelog.d/3195.fixed.pinned-red.md"
  commit_push "fix: pinned red fixture"
  run_orch --update-release-issue
  run_orch --dry-run
  v2="$(release_out_value RELEASE_VERSION)"
  h2="$(release_head)"
  if [[ "$RC" -ne 0 || -z "$v2" || -z "$h2" ]] || ! jq -e '.[1].state == "open"' "$issue_db" >/dev/null; then
    bad "取り下げの前提（受付中の Issue と承認値）を作れない (rc=$RC)"; dump; return
  fi

  # The fixed tree's own suite is red: the stop and the 再開: line keep the rerun and add the withdrawal.
  printf '%s\n' tree >"$STATE/runall.red"
  run_orch --executor third --expect-version "$v2" --approved-head "$h2"
  rm -f "$STATE/runall.red"
  state="$(release_issue_state 1)"
  fixed="$(jq -r '.fixed_head // ""' <<<"$state")"
  last="$(jq -r '.[1].comments[-1]' "$issue_db")"
  if [[ "$RC" -eq 1 && "$fixed" =~ ^[0-9a-f]{40}$ ]] && has "NG: [gate] run-all が失敗した" &&
    [[ "$(stop_tail 3)" == "次の一手: 赤が環境由来で同じ木で再現しないなら同じ引数で再実行する。"*"--withdraw-pinned $fixed --dry-run"* ]] &&
    jq -e --arg sha "$fixed" '.owner == null and .gate_red == $sha' <<<"$state" >/dev/null &&
    jq -e '.[1].body | contains("固定した木の gate: 赤")' "$issue_db" >/dev/null &&
    [[ "$last" == "stopped (gate): run-all が失敗した — 同期しない。再開: scripts/release-dev-toolkit.sh --executor <担当名> --expect-version ${v2} --approved-head ${h2}。"*"--withdraw-pinned $fixed --dry-run"* ]]; then
    ok "固定した木の suite の赤は gate の赤を記録し、停止文と「再開:」行が同じ引数の再実行に続けて取り下げを案内する"
  else bad "固定した木の赤の停止・記録・「再開:」行が再実行と取り下げを案内しない (rc=$RC)"; dump; printf '    | %s\n' "$state" "$last" >&2; return; fi

  # A rerun that stops before the gate (an untracked file in the checkout) reaches no verdict on
  # the tree: the record stays, the 再開: line still adds the withdrawal, and it still plans.
  : >"$SSOT/untracked-before-gate"
  run_orch --executor third --expect-version "$v2" --approved-head "$h2"
  rm -f "$SSOT/untracked-before-gate"
  state="$(release_issue_state 1)"
  last="$(jq -r '.[1].comments[-1]' "$issue_db")"
  if [[ "$RC" -eq 1 ]] && has "NG: [preflight] SSOT の作業ツリーに未コミット・未追跡の変更がある" &&
    jq -e --arg sha "$fixed" '.owner == null and .gate_red == $sha' <<<"$state" >/dev/null &&
    [[ "$last" == "stopped (preflight): "*"再開: scripts/release-dev-toolkit.sh --executor <担当名> --expect-version ${v2} --approved-head ${h2}。"*"--withdraw-pinned $fixed --dry-run"* ]]; then
    ok "gate へ届く前に止まった再実行は gate の赤の記録を保ち、「再開:」行も同じ引数の再実行に続けて取り下げを案内する"
  else bad "gate へ届く前の停止が gate の赤の記録を消した、または「再開:」行が再実行と取り下げを案内しない (rc=$RC)"; dump; printf '    | %s\n' "$state" "$last" >&2; return; fi
  saved="$(cat "$issue_db")"
  run_orch --withdraw-pinned "$fixed" --dry-run
  if [[ "$RC" -eq 0 ]] && has "PLAN: release Issue ${two} に取り下げの理由と固定した HEAD ${fixed}（v${v2}）を記録し、not planned で閉じる" &&
    [[ "$(cat "$issue_db")" == "$saved" ]]; then
    ok "gate へ届く前の停止の後も、取り下げの dry-run は PLAN: を出す"
  else bad "gate へ届く前の停止の後に取り下げの dry-run が PLAN: を出さない (rc=$RC)"; dump; fi

  # A rerun that reaches the gate's verdict clears the earlier red: a stale-only red keeps the
  # usual rerun and is not withdrawable.
  printf '%s\n' stale >"$STATE/runall.red"
  run_orch --executor third --expect-version "$v2" --approved-head "$h2"
  rm -f "$STATE/runall.red"
  state="$(release_issue_state 1)"
  last="$(jq -r '.[1].comments[-1]' "$issue_db")"
  if [[ "$RC" -eq 1 ]] && has "NG: [gate] 固定した HEAD で走らせたゲートが鮮度赤になった" &&
    jq -e --arg sha "$fixed" '.owner == null and .fixed_head == $sha and (has("gate_red") | not)' <<<"$state" >/dev/null &&
    [[ "$last" == "stopped (gate): "*"再開: scripts/release-dev-toolkit.sh --executor <担当名> --expect-version $v2 --approved-head $h2" && "$last" != *--withdraw-pinned* ]]; then
    ok "gate が木を赤でないと判定した再実行（鮮度だけの赤）は前回の gate の赤の記録を外し、従来どおり同じ引数の再実行を案内する"
  else bad "gate の判定で前回の gate の赤の記録を外さない、または鮮度の赤の停止と記録が違う (rc=$RC)"; dump; printf '    | %s\n' "$state" "$last" >&2; return; fi
  saved="$(cat "$issue_db")"
  run_orch --executor third --withdraw-pinned "$fixed"
  if [[ "$RC" -eq 1 ]] && has "固定した木を gate が最後に赤と判定した記録が無い" && ! has "RELEASE_WITHDRAWN=" && [[ "$(cat "$issue_db")" == "$saved" ]]; then
    ok "鮮度の赤だけで止まった走行中 Issue は取り下げない"
  else bad "鮮度の赤だけで止まった走行中 Issue を取り下げた (rc=$RC)"; dump; fi
  # Stops that reach no verdict on the tree do not record a red even with the fixed HEAD:
  # run-all's policy stop (a required suite skipped; run-all ends with its 3 lines even when
  # another suite failed too) and a red where a suite only failed to start.
  printf '%s\n' failed >"$STATE/runall.required-skip"
  run_orch --executor third --expect-version "$v2" --approved-head "$h2"
  rm -f "$STATE/runall.required-skip"
  state="$(release_issue_state 1)"
  last="$(jq -r '.[1].comments[-1]' "$issue_db")"
  if [[ "$RC" -eq 1 ]] && has "NG: [gate] run-all が失敗した — 同期しない" && [[ "$(stop_tail 1)" == '止めた層: 方針' ]] &&
    jq -e '.owner == null and (has("gate_red") | not)' <<<"$state" >/dev/null &&
    [[ "$last" == "stopped (gate): "*"再開: scripts/release-dev-toolkit.sh --executor <担当名> --expect-version $v2 --approved-head $h2" ]]; then
    ok "固定した HEAD でも run-all の方針の停止（必須 suite の skip。別の suite の赤が混じる回も）は木の赤として記録せず、停止文の 3 行と同じ引数の再開を残す"
  else bad "run-all の方針の停止を固定した木の赤として記録した、または停止文・再開が違う (rc=$RC)"; dump; printf '    | %s\n' "$state" "$last" >&2; fi
  printf '%s\n' notrun >"$STATE/runall.red"
  run_orch --executor third --expect-version "$v2" --approved-head "$h2"
  rm -f "$STATE/runall.red"
  state="$(release_issue_state 1)"
  last="$(jq -r '.[1].comments[-1]' "$issue_db")"
  if [[ "$RC" -eq 1 ]] && has "NG: [gate] run-all が失敗した — 同期しない" && [[ "$(stop_tail 3)" != *--withdraw-pinned* ]] &&
    jq -e '.owner == null and (has("gate_red") | not)' <<<"$state" >/dev/null &&
    [[ "$last" == "stopped (gate): "*"再開: scripts/release-dev-toolkit.sh --executor <担当名> --expect-version $v2 --approved-head $h2" ]]; then
    ok "起動できなかった suite だけの赤（failed=0）は固定した木の赤として記録せず、取り下げを案内しない"
  else bad "起動できなかった suite だけの赤を固定した木の赤として記録した、または取り下げを案内した (rc=$RC)"; dump; printf '    | %s\n' "$state" "$last" >&2; fi
  # A public-layout that could not decide (rc 2, e.g. a concurrent full gate) is no verdict on the tree either.
  printf '%s\n' undetermined >"$STATE/public-layout.red"
  run_orch --executor third --expect-version "$v2" --approved-head "$h2"
  rm -f "$STATE/public-layout.red"
  state="$(release_issue_state 1)"
  last="$(jq -r '.[1].comments[-1]' "$issue_db")"
  if [[ "$RC" -eq 1 ]] && has "NG: [gate] 公開 checkout の配置で公開 suite セットが赤" && [[ "$(stop_tail 3)" != *--withdraw-pinned* ]] &&
    jq -e '.owner == null and (has("gate_red") | not)' <<<"$state" >/dev/null &&
    [[ "$last" == "stopped (gate): "*"再開: scripts/release-dev-toolkit.sh --executor <担当名> --expect-version $v2 --approved-head $h2" ]]; then
    ok "公開配置が判定できなかった回（rc 2）は固定した木の赤として記録せず、取り下げを案内しない"
  else bad "公開配置の判定不能を固定した木の赤として記録した、または取り下げを案内した (rc=$RC)"; dump; printf '    | %s\n' "$state" "$last" >&2; fi
  printf '%s\n' tree >"$STATE/runall.red"
  run_orch --executor third --expect-version "$v2" --approved-head "$h2"
  rm -f "$STATE/runall.red"
  if [[ "$RC" -eq 1 ]] && jq -e --arg sha "$fixed" '.owner == null and .gate_red == $sha' <<<"$(release_issue_state 1)" >/dev/null; then
    ok "同じ固定で木の赤が再現すると gate の赤を記録し直す"
  else bad "木の赤の再現で gate の赤を記録し直さない (rc=$RC)"; dump; return; fi

  # A run that holds the Issue (its owner is set) is still running: the withdrawal does not close it.
  saved="$(cat "$issue_db")"
  jq -c --arg v "$v2" --arg h "$h2" \
    '.[1].body |= sub("\"owner\":null"; "\"owner\":{\"executor\":\"busy\",\"host\":\"elsewhere\",\"token\":\"busy-token\",\"started\":1,\"expect_version\":\"\($v)\",\"approved_head\":\"\($h)\"}")' \
    <<<"$saved" >"$STATE/release-issues.owned"
  cp "$STATE/release-issues.owned" "$issue_db"
  run_orch --executor third --withdraw-pinned "$fixed"
  if [[ "$RC" -eq 1 ]] && has "は busy が走行中 — 取り下げない" && ! has "RELEASE_WITHDRAWN=" &&
    [[ "$(cat "$issue_db")" == "$(cat "$STATE/release-issues.owned")" ]]; then
    ok "担当が走行中の release Issue は取り下げない"
  else bad "担当が走行中の release Issue を取り下げた、または止まり方が違う (rc=$RC)"; dump; fi
  printf '%s\n' "$saved" >"$issue_db"

  saved="$(cat "$issue_db")"
  run_orch --executor third --withdraw-pinned "$h2"
  if [[ "$RC" -eq 1 ]] && has "が --withdraw-pinned の $h2 と違う" && [[ "$(cat "$issue_db")" == "$saved" ]]; then
    ok "承認した SHA が固定した HEAD と違う取り下げは閉じずに止まる"
  else bad "固定した HEAD と違う SHA で取り下げた (rc=$RC)"; dump; fi
  # A clone whose origin is not the public repository cannot tell whether the version is public:
  # here the public repository has the tag, and the decoy's origin has none.
  local decoy="$STATE/decoy-public.git"
  git init -q --bare "$STATE/decoy-origin.git"
  git init -q --bare "$decoy"
  git -C "$decoy" remote add origin "$STATE/decoy-origin.git"
  git -C "$PUB_ORIGIN" tag "v$v2" main
  run_orch --executor third --withdraw-pinned "$fixed" --public "$decoy"
  git -C "$PUB_ORIGIN" tag -d "v$v2" >/dev/null
  if [[ "$RC" -eq 1 ]] && has "の origin が feel-flow/ff-dev-toolkit ではない" && ! has "RELEASE_WITHDRAWN=" &&
    [[ "$(cat "$issue_db")" == "$saved" ]]; then
    ok "origin が公開リポジトリでない clone では、公開側のタグを確かめられないので取り下げない"
  else bad "origin が公開リポジトリでない clone のタグの照会で取り下げた、または止まり方が違う (rc=$RC)"; dump; fi
  printf '%s\n' "$saved" >"$issue_db"
  # A version whose tag is already public has started publishing: finish it with the same pin instead.
  git -C "$PUB_ORIGIN" tag "v$v2" main
  run_orch --executor third --withdraw-pinned "$fixed"
  git -C "$PUB_ORIGIN" tag -d "v$v2" >/dev/null
  if [[ "$RC" -eq 1 ]] && has "固定した版 v$v2 のタグが公開側にある" && [[ "$(cat "$issue_db")" == "$saved" ]]; then
    ok "固定した版のタグが公開側にある走行中 Issue は取り下げない"
  else bad "公開を始めた版の走行中 Issue を取り下げた (rc=$RC)"; dump; fi
  # A jq that ends the version with CR must not hide the tag: the lookup would ask for
  # "v<version><CR>" and find nothing. Only the version read of the withdrawal gets the CR.
  mkdir -p "$STATE/crlf-version-jq"
  cat >"$STATE/crlf-version-jq/jq" <<'JQ'
#!/usr/bin/env bash
self="${0%/*}"
rest="${PATH#"$self:"}"
if [[ "$rest" == "$PATH" ]]; then
  echo "jq shim: own directory is not the PATH head, so the real jq is unreachable: $self" >&2
  exit 97
fi
PATH="$rest"
for a in "$@"; do
  if [[ "$a" == '.version | strings | select(length > 0)' ]]; then
    out="$(jq "$@")" || exit
    printf '%s\r\n' "$out"
    exit 0
  fi
done
exec jq "$@"
JQ
  chmod +x "$STATE/crlf-version-jq/jq"
  git -C "$PUB_ORIGIN" tag "v$v2" main
  PATH="$STATE/crlf-version-jq:$PATH" run_orch --executor third --withdraw-pinned "$fixed"
  git -C "$PUB_ORIGIN" tag -d "v$v2" >/dev/null
  if [[ "$RC" -eq 1 ]] && has "固定した版 v$v2 のタグが公開側にある" && [[ "$(cat "$issue_db")" == "$saved" ]]; then
    ok "jq が版の値の行末に CR を付けるホストでも、公開側のタグを見落として取り下げない"
  else bad "版の値の行末の CR で公開側のタグを見落とした (rc=$RC)"; dump; fi
  run_orch --withdraw-pinned "$fixed" --expect-version "$v2"
  local mixed_rc="$RC"
  run_orch --withdraw-pinned "$fixed"
  if [[ "$mixed_rc" -eq 64 && "$RC" -eq 64 && "$(cat "$issue_db")" == "$saved" ]]; then
    ok "取り下げは準備・公開の引数と組み合わせず、本実行は --executor が要る"
  else bad "取り下げの引数の検査が違う (mixed rc=$mixed_rc / no executor rc=$RC)"; dump; fi

  # A later fix lands on develop and the queue takes it.
  git -C "$SSOT" fetch -q origin
  git -C "$SSOT" checkout -q -B develop refs/remotes/origin/develop
  printf '%s\n' '- 固定した木の赤を直す後着の修正' >"$SSOT/changelog.d/3195.fixed.late-fix.md"
  commit_push "fix: late fix after pinned red"
  run_orch --update-release-issue
  tip="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
  if [[ "$RC" -ne 0 ]] || ! jq -e 'length == 3 and .[2].state == "open"' "$issue_db" >/dev/null; then
    bad "後着の修正を受付中の Issue へ載せられない (rc=$RC)"; dump; return
  fi
  queued="$(jq -c '.[2]' "$issue_db")"
  run_orch --dry-run
  if [[ "$RC" -eq 1 ]] && has "その木は gate の最後の判定で赤だった" &&
    [[ "$(stop_tail 3)" == "次の一手: "*"detach して dry-run をやり直す。"*"--withdraw-pinned $fixed --dry-run"* ]]; then
    ok "最新の develop の dry-run は、固定した木が赤の走行中 Issue の取り下げを案内する"
  else bad "最新の develop の dry-run が取り下げを案内しない (rc=$RC)"; dump; fi
  saved="$(cat "$issue_db")"
  run_orch --withdraw-pinned "$fixed" --dry-run
  if [[ "$RC" -eq 0 ]] && has "PLAN: release Issue ${two} に取り下げの理由と固定した HEAD ${fixed}（v${v2}）を記録し、not planned で閉じる" &&
    has "RELEASE_RESULT=dry-run" && [[ "$(cat "$issue_db")" == "$saved" ]]; then
    ok "取り下げの dry-run は PLAN: だけを出し、Issue を書き換えない"
  else bad "取り下げの dry-run が PLAN: を出さない、または書き込んだ (rc=$RC)"; dump; fi
  run_orch --executor third --withdraw-pinned "$fixed"
  if [[ "$RC" -eq 0 ]] && has "RELEASE_RESULT=withdrawn" && has "RELEASE_WITHDRAWN=$fixed" &&
    jq -e --arg sha "$fixed" '.[1].state == "closed" and .[1].state_reason == "not_planned"
      and (.[1].comments[-1] | startswith("withdrawn: ") and contains($sha) and contains("gate で赤") and contains("X 告知は不要"))' "$issue_db" >/dev/null &&
    [[ "$(jq -c '.[2]' "$issue_db")" == "$queued" ]]; then
    ok "取り下げは理由と固定 SHA を記録して走行中 Issue を not planned で閉じ、受付中の Issue には触れない"
  else bad "取り下げの記録・close・受付中の Issue の扱いが違う (rc=$RC)"; dump; return; fi
  run_orch --dry-run
  if [[ "$RC" -eq 0 ]] && has "RELEASE_RESULT=dry-run" && has "LATE_FRAGMENTS=new-version" && ! has "RELEASE_VERSION=$v2" &&
    [[ "$(release_head)" == "$tip" ]]; then
    ok "取り下げの後の dry-run は最新の develop から後着の修正を新しい版として準備する"
  else bad "取り下げの後の dry-run が後着の修正を新しい版として準備しない (rc=$RC)"; dump; fi
}

# Stale lock auto-takeover on queue updates (--update-release-issue; Issue `#3269`):
# - Queue updates automatically take over locks older than 600s without --take-over,
#   logging the takeover and the original lock timestamp.
# - Locks within the 600s lease are respected without modifying the lock or Issue.
# - Concurrent queue updates racing on the same expired lock let exactly one succeed.
# - Queue lock takeover never alters a recorded release owner, and release runs still
#   require --take-over for both expired locks and expired owners.
# - Malformed lock timestamps fail closed (unavailable / rc=2) without taking over.
release_lock_takeover_cases() {
  echo "-- release: queue lock auto-takeover, concurrency, and owner preservation --"
  local issue_db="$STATE/release-issues.json" lock_ref="refs/heads/ff-release/issue-transaction"
  local other="$TMP/other-releaser" stale_ts stale_iso live_ts race_ts race_iso owner_ts owner_iso
  local old_ts lock_before saved tip stale_sha p1 p2 rc1 rc2 win_log lose_log running_before fixed_sha
  put_lock_ref() { # $1=commit subject
    local subject="$1" parent tree commit
    parent="$(git -C "$SSOT_ORIGIN" rev-parse --verify --quiet "$lock_ref" || true)"
    tree="$(git -C "$SSOT_ORIGIN" mktree </dev/null)" || return 1
    if [[ -n "$parent" ]]; then
      commit="$(git -C "$SSOT_ORIGIN" -c user.name="$ID_NAME" -c user.email="$ID_MAIL" commit-tree "$tree" -p "$parent" -m "$subject")" || return 1
    else
      commit="$(git -C "$SSOT_ORIGIN" -c user.name="$ID_NAME" -c user.email="$ID_MAIL" commit-tree "$tree" -m "$subject")" || return 1
    fi
    git -C "$SSOT_ORIGIN" update-ref "$lock_ref" "$commit"
  }
  iso_of_epoch() {
    local out
    out="$(jq -nr --argjson s "$1" '$s | todateiso8601')" || return 1
    printf '%s' "${out%$'\r'}"
  }
  git -C "$SSOT" fetch -q origin develop
  git -C "$SSOT" checkout -q -B develop refs/remotes/origin/develop

  # AC 1: An expired lock (>600s, well under 6h) is taken over automatically by queue update
  # without --take-over, reporting the takeover and original lock timestamp.
  stale_ts=$(( $(date +%s) - 601 ))
  stale_iso="$(iso_of_epoch "$stale_ts")"
  put_lock_ref "release-issue: held stale.auto $stale_ts"
  commit_push "docs: auto takeover stale lock"
  tip="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
  run_orch --update-release-issue
  if [[ "$RC" -eq 0 ]] && has "ℹ 期限切れの release Issue 更新用ロック（開始 ${stale_iso}）を引き継ぎました" &&
    has "RELEASE_ISSUE_URL=" &&
    jq -e --arg sha "$tip" '.[2].state == "open" and (.[2].body | contains($sha))' "$issue_db" >/dev/null &&
    [[ "$(git -C "$SSOT_ORIGIN" log -1 --format=%s "$lock_ref")" == 'release-issue: free' ]]; then
    ok "期限（10 分）を過ぎたロックは人の指定（--take-over）なしで受付更新が引き継ぎ、引き継ぎと元のロック時刻を出力して更新する"
  else
    bad "期限切れロックの自動引き継ぎに失敗、または元のロック時刻が出ない (rc=$RC)"; dump
  fi

  # AC 1 (post-merge hook path): detached queue update via post-merge hook also succeeds and preserves takeover + original timestamp.
  if [[ -n "$HOOK" && -f "$HOOK" ]]; then
    stale_ts=$(( $(date +%s) - 700 ))
    stale_iso="$(iso_of_epoch "$stale_ts")"
    put_lock_ref "release-issue: held hook.stale $stale_ts"
    commit_push "docs: post-merge auto takeover stale lock"
    tip="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
    rm -f "$SSOT/.git/ff-release-hook-result"
    local merge_event='{"tool_input":{"command":"gh pr merge 77 --squash"}}'
    OUT="$(bash "$SSOT/.claude/hooks/post-merge-dev-toolkit-sync.sh" <<<"$merge_event" 2>&1)"
    if wait_release_hook_result &&
      grep -q 'issues/3 RELEASE_DUE=' "$SSOT/.git/ff-release-hook-result" &&
      grep -qF "期限切れの release Issue 更新用ロック（開始 ${stale_iso}）を引き継ぎました" "$SSOT/.git/ff-release-hook-result" &&
      ! grep -q '更新できません' "$SSOT/.git/ff-release-hook-result" &&
      jq -e --arg sha "$tip" '.[2].state == "open" and (.[2].body | contains($sha))' "$issue_db" >/dev/null &&
      [[ "$(git -C "$SSOT_ORIGIN" log -1 --format=%s "$lock_ref")" == 'release-issue: free' ]]; then
      OUT="$(bash "$SSOT/.claude/hooks/session-start-sync-drift.sh" </dev/null 2>&1)"
      if has "前回の受付更新結果:" && has "issues/3 RELEASE_DUE=" &&
        has "期限切れの release Issue 更新用ロック（開始 ${stale_iso}）を引き継ぎました" &&
        wait_release_hook_result; then
        ok "マージ後フック経由の受付更新も期限切れロックを自動で引き継ぎ、引き継ぎと元のロック時刻を次回通知まで残してロックを解放する"
      else
        bad "マージ後フック経由の引き継ぎ結果が次回フック通知に届かない"; dump
      fi
    else
      bad "マージ後フック経由の期限切れロック自動引き継ぎに失敗、または結果に引き継ぎと元のロック時刻が無い"; dump
      [[ ! -f "$SSOT/.git/ff-release-hook-result" ]] || printf '    | hook-result: %s\n' "$(cat "$SSOT/.git/ff-release-hook-result")" >&2
    fi
  fi

  # AC 2: A lock within the 600s lease (540s old, taken after commit_push for a 60s margin) is respected.
  commit_push "docs: respect live lock"
  live_ts=$(( $(date +%s) - 540 ))
  put_lock_ref "release-issue: held live.lock $live_ts"
  lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify "$lock_ref")"
  saved="$(cat "$issue_db")"
  run_orch --update-release-issue
  if [[ "$RC" -eq 1 ]] && has "別のプロセスが release Issue を更新中（10 分以上残る場合は次回の受付更新で自動引き継ぎ）" && ! has "引き継ぎました" &&
    [[ "$(git -C "$SSOT_ORIGIN" rev-parse --verify "$lock_ref")" == "$lock_before" && "$(cat "$issue_db")" == "$saved" ]]; then
    ok "期限内（10 分未満）のロックは尊重して更新せずに止まり、ロック ref と Issue は変わらない"
  else
    bad "期限内のロックを上書きした、または停止の挙動が違う (rc=$RC)"; dump
  fi

  # AC 3: Two concurrent queue updates racing to take over the same expired lock:
  # deterministic barrier ensures both push from the exact same stale parent SHA; exactly one succeeds.
  git -C "$other" fetch -q origin develop
  git -C "$other" checkout -q -B develop refs/remotes/origin/develop
  race_ts=$(( $(date +%s) - 3600 ))
  race_iso="$(iso_of_epoch "$race_ts")"
  put_lock_ref "release-issue: held race.stale $race_ts"
  stale_sha="$(git -C "$SSOT_ORIGIN" rev-parse --verify "$lock_ref")"
  tip="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
  rm -rf "$STATE/lock-barrier-a" "$STATE/lock-barrier-b" "$STATE/race1.log" "$STATE/race2.log"
  printf '%s\n' "$stale_sha" >"$STATE/lock-takeover-barrier"
  bash "$SSOT/scripts/release-dev-toolkit.sh" --update-release-issue >"$STATE/race1.log" 2>&1 &
  p1=$!
  bash "$other/scripts/release-dev-toolkit.sh" --update-release-issue >"$STATE/race2.log" 2>&1 &
  p2=$!
  rc1=0; wait "$p1" || rc1=$?
  rc2=0; wait "$p2" || rc2=$?
  rm -f "$STATE/lock-takeover-barrier"
  win_log=""; lose_log=""
  if [[ "$rc1" -eq 0 && "$rc2" -eq 1 ]]; then
    win_log="$(cat "$STATE/race1.log")"; lose_log="$(cat "$STATE/race2.log")"
  elif [[ "$rc1" -eq 1 && "$rc2" -eq 0 ]]; then
    win_log="$(cat "$STATE/race2.log")"; lose_log="$(cat "$STATE/race1.log")"
  fi
  if [[ -d "$STATE/lock-barrier-a" && -d "$STATE/lock-barrier-b" && -n "$win_log" ]] &&
    [[ "$win_log" == *"ℹ 期限切れの release Issue 更新用ロック（開始 ${race_iso}）を引き継ぎました"* && "$win_log" == *"RELEASE_ISSUE_URL="* ]] &&
    [[ "$lose_log" == *"別のプロセスが期限切れの release Issue 更新用ロックを先に引き継いだ"* && "$lose_log" != *"引き継ぎました"* && "$lose_log" != *"RELEASE_ISSUE_URL="* ]] &&
    [[ "$(git -C "$SSOT_ORIGIN" log -1 --format=%s "$lock_ref")" == 'release-issue: free' ]] &&
    jq -e --arg sha "$tip" '[.[] | select(.state == "open")] | length == 1 and (.[0].body | contains($sha))' "$issue_db" >/dev/null; then
    ok "2 つの受付更新が同じ期限切れロックを同時に引き継ごうとすると片方だけが成功し、成功側だけが引き継ぎを出力してロックを解放する"
  else
    bad "同時引き継ぎで片方だけ成功する排他が成立しない (rc1=$rc1 rc2=$rc2 barrier_a=$(test -d "$STATE/lock-barrier-a" && echo yes || echo no) barrier_b=$(test -d "$STATE/lock-barrier-b" && echo yes || echo no))"
    printf '    | race1:\n%s\n    | race2:\n%s\n' "$(cat "$STATE/race1.log")" "$(cat "$STATE/race2.log")" >&2
  fi
  rm -rf "$STATE/lock-barrier-a" "$STATE/lock-barrier-b"

  # AC 4 & guard: When a release owner is recorded (even with an expired owner timestamp),
  # (a) a release run without --take-over still refuses to take over an expired lock (>6h) or owner, and
  # (b) a queue update takes over the expired lock, creates/updates the queued Issue, and leaves the owner untouched.
  fixed_sha="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
  jq -c --arg sha "$fixed_sha" '
    .[2].body |= (
      split("\n")
      | (.[0] | ltrimstr("<!-- ff-release-state ") | rtrimstr(" -->") | fromjson
         | .status = "running" | .fixed_head = $sha
         | .owner = {executor:"active-releaser",host:"other-host",token:"keep-owner-token",started:1,expect_version:"9.9.9",approved_head:$sha}) as $st
      | .[0] = ("<!-- ff-release-state " + ($st | tojson) + " -->")
      | join("\n")
    )
  ' "$issue_db" >"$STATE/owner-preserve.json"
  cp "$STATE/owner-preserve.json" "$issue_db"
  running_before="$(jq -c '.[2]' "$issue_db")"
  old_ts=$(( $(date +%s) - 25000 ))
  put_lock_ref "release-issue: held old.run $old_ts"
  lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify "$lock_ref")"
  run_orch --executor intruder --expect-version 9.9.9 --approved-head "$fixed_sha"
  if [[ "$RC" -eq 1 ]] && has "別のプロセスが release Issue を更新中" && ! has "引き継ぎました" &&
    [[ "$(git -C "$SSOT_ORIGIN" rev-parse --verify "$lock_ref")" == "$lock_before" && "$(jq -c '.[2]' "$issue_db")" == "$running_before" ]]; then
    ok "公開リリースの本実行は 6 時間を過ぎたロックでも --take-over なしでは引き継がない"
  else
    bad "公開リリースの本実行が --take-over なしでロックを引き継いだ、または挙動が違う (rc=$RC)"; dump
  fi
  # Even with a free lock, taking over an expired release owner still requires --take-over.
  put_lock_ref 'release-issue: free'
  run_orch --executor intruder --expect-version 9.9.9 --approved-head "$fixed_sha"
  if [[ "$RC" -eq 1 ]] && has "active-releaser が走行中" && [[ "$(jq -c '.[2]' "$issue_db")" == "$running_before" ]]; then
    ok "公開リリースの担当が期限切れでも、本実行は --take-over なしでは担当を奪わない"
  else
    bad "公開リリースの担当が --take-over なしで変わった (rc=$RC)"; dump
  fi
  commit_push "docs: next queue while release running"
  tip="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
  owner_ts=$(( $(date +%s) - 700 ))
  owner_iso="$(iso_of_epoch "$owner_ts")"
  put_lock_ref "release-issue: held owner.stale $owner_ts"
  run_orch --update-release-issue
  if [[ "$RC" -eq 0 ]] && has "ℹ 期限切れの release Issue 更新用ロック（開始 ${owner_iso}）を引き継ぎました" &&
    has "RELEASE_ISSUE_URL=" &&
    [[ "$(jq -c '.[2]' "$issue_db")" == "$running_before" ]] &&
    jq -e --arg sha "$tip" 'length == 4 and .[3].state == "open" and (.[3].body | contains("\"status\":\"queued\"")) and (.[3].body | contains($sha))' "$issue_db" >/dev/null &&
    [[ "$(git -C "$SSOT_ORIGIN" log -1 --format=%s "$lock_ref")" == 'release-issue: free' ]]; then
    ok "公開リリースの担当が記録されていても、受付更新が期限切れロックを引き継ぐときにリリースの担当は変わらず、次の受付 Issue だけを更新する"
  else
    bad "受付更新のロック引き継ぎで公開リリースの担当が変わった、または次の受付を更新できない (rc=$RC)"; dump
  fi

  # Fail-closed on malformed lock timestamp (miss-probe / corrupted lock ref).
  put_lock_ref "release-issue: held broken.token not-a-timestamp"
  lock_before="$(git -C "$SSOT_ORIGIN" rev-parse --verify "$lock_ref")"
  saved="$(cat "$issue_db")"
  run_orch --update-release-issue
  if [[ "$RC" -eq 2 ]] && has "Issue 更新用 ref の内容が不正" && ! has "引き継ぎました" &&
    [[ "$(git -C "$SSOT_ORIGIN" rev-parse --verify "$lock_ref")" == "$lock_before" && "$(cat "$issue_db")" == "$saved" ]]; then
    ok "時刻が壊れたロックは期限切れと誤認せず fail-closed（unavailable / rc=2）で止まり、ロックを変えない"
  else
    bad "時刻が壊れたロックを引き継いだ、または fail-closed で止まらない (rc=$RC)"; dump
  fi
  put_lock_ref 'release-issue: free'
}
