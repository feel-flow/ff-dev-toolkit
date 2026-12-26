#!/usr/bin/env bash
# 同じ Issue のブランチ作成と PR 作成を実行前に止める。git と gh は stub（実 git 検査もローカル bare remote のみ）で、ネットワークへ出ない。
# 空振り検出: hook 不在は赤。判定関数を allow 固定にした写しでは陽性の拒否が消えて赤。書き換え案の生成を外した写しでは抽出検査が赤。作成者・worktree 照会を外した写しでは実 git メタ検査が赤。reopen 照会（ff_ic_query_reopen）を空にした写しでは reopen 通知が消えて赤。
# 変異検出: 本文ファイル（body-file-cases.sh。Issue `#3316`）は、通常ファイルかの検査を外す（BF-M1）と FIFO を開いて判定が止まり、同じ呼び出しでの
#   書き出しの検査を外す（BF-M2）と古い中身を確かめたことにして黙って通し、読む量の上限を外す（BF-M3）と通知が消え、未確定のパスの検査を外す
#   （BF-M4）と理由が食い違い、tee の 2 番目以降の出力先を見ない（BF-M7）と黙って通し、上書きする古い中身を 400 行より後ろまで読む（BF-M8）と
#   送らない番号で止め、--repo の無い作成を数えない（BF-M9）と案内から今のリポジトリが消えて、それぞれ赤になる（suite の中で毎回写しへ当てる。2026-12-24 macOS 実測）。
# 変異検出: 止まった判定（BF-M1）の子孫を残さない検査は、見張りの停止をグループごとから先頭の bash だけに替えると赤になる。直す前は、
#   1 回の実行ごとに bash 2 個と head 1 個が残っていた。終了まで回した回と、BF-M1 の最中に TERM / INT / KILL を先頭だけ・グループへ
#   送った回は、どれも 3 秒以内に 0 個になる（2026-12-24 macOS 実測）。
# 空振り検出: 語の全体が $'…' の本文ファイルを読まない形へ戻すと、重複の拒否（bf-ansi-c）が「未確認」の通知に変わって赤（2026-12-24 macOS 実測）。
# 空振り検出: 本文ファイルが無い・切れたリンク・ディレクトリ・FIFO・権限なし・上限超え・未確定のパスは、どれも黙って通さず理由つきの「未確認」に
#   することを要求する。直す前の判定では、401 行目より後ろの重複・FIFO・ディレクトリ・上限超え・同じ呼び出しで書き換えるファイルを黙って通していた（2026-12-24 実測）。
# 空振り検出: 早抜けの条件を直す前の形（worktrees でも抜けない）へ戻した写しでは、読み取りだけのコマンドが判定と字句解析へ進んで赤（Issue `#3421`。毎回写しで確かめる）。直す前のコードへこの検査を当てた回も、読み取りだけのコマンドが判定へ進んで赤（2026-12-26 macOS 実測）。
# 応答しない gh / git の回は tests/guard-merge-wrapper/collision-stall-cases.sh が見る（この suite の時間予算に余裕が無いため）。
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$ROOT/hooks/guard-issue-collision.sh"
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
. "$SCRIPT_DIR/../lib/git-fixture.sh"
. "$SCRIPT_DIR/../lib/stall-command.sh"
isolate_hook_env "FF_DEV_TOOLKIT_SKIP FF_ISSUE_COLLISION_ACK" "$TARGET"
unset FF_ISSUE_COLLISION_ACK
ORIG_PATH="$PATH"
command -v jq >/dev/null || { echo 'jq required' >&2; exit 1; }
command -v git >/dev/null || { echo 'git required' >&2; exit 1; }
[ -s "$TARGET" ] || { echo 'hook missing' >&2; exit 1; }
[ -s "$ROOT/tests/lib/issue-collision-scan.sh" ] || { echo 'scan missing' >&2; exit 1; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ic-guard.XXXXXX")"
# TMPDIR が / で終わると mktemp の結果に // が入り、gh 側の作業ディレクトリ（正規化済み）との比較が食い違う
tmp="$(cd "$tmp" && pwd)"
repo="$tmp/repo"
mkdir -p "$repo" "$tmp/bin"
REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$tmp"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then rc=1; fi
  exit "$rc"
}
trap cleanup EXIT
PASS=0
# 空白や括弧の直後の番号は公開同期の追加行検査に掛かる。実行時の文字列だけを組む。
h='#'
export STUB_LS=$'abc\trefs/heads/feature/#9-other\ndef\trefs/heads/feature/#9-mine\n'
export STUB_HEAD='feature/#9-mine'
export STUB_GH_RC=0
export STUB_GH_BODY='[]'
export STUB_PWD_FILE="$tmp/pwd"
export STUB_PROMPT_FILE="$tmp/prompt"
cat > "$tmp/bin/git" <<'EOF'
#!/bin/sh
dir=""
while [ $# -gt 0 ]; do
  case "$1" in
    -C) dir="$2"; shift 2; continue ;;
    *) break ;;
  esac
done
case "$*" in
  *ls-remote*)
    printf '%s\n' "${GIT_TERMINAL_PROMPT-unset}" > "$STUB_PROMPT_FILE"
    [ "${STUB_LS_RC:-0}" = 0 ] || exit "$STUB_LS_RC"
    # 作業ディレクトリごとのリモート一覧（<dir>/.stub-ls）があればそれを返す
    if [ -n "$dir" ] && [ -f "$dir/.stub-ls" ]; then cat "$dir/.stub-ls"; exit 0; fi
    printf '%s' "$STUB_LS"; exit 0 ;;
  *symbolic-ref*)
    # 作業ディレクトリごとの HEAD（<dir>/.stub-head）があればそれを返す
    if [ -n "$dir" ] && [ -f "$dir/.stub-head" ]; then cat "$dir/.stub-head"; else printf '%s\n' "$STUB_HEAD"; fi
    exit 0 ;;
  *log*)
    [ "${STUB_LOG_RC:-0}" = 0 ] || exit "$STUB_LOG_RC"
    if [ -n "$dir" ] && [ -f "$dir/.stub-log" ]; then cat "$dir/.stub-log"; exit 0; fi
    if [ -n "${STUB_LOG:-}" ]; then printf '%s\n' "$STUB_LOG"; fi
    exit 0 ;;
  *'worktree list'*)
    [ "${STUB_WT_RC:-0}" = 0 ] || exit "$STUB_WT_RC"
    if [ -n "$dir" ] && [ -f "$dir/.stub-wt" ]; then cat "$dir/.stub-wt"; exit 0; fi
    if [ -n "${STUB_WT:-}" ]; then printf '%s' "$STUB_WT"; fi
    exit 0 ;;
  *'remote get-url origin'*|*'remote.origin.url'*)
    if [ -n "$dir" ] && [ -f "$dir/.stub-origin-url" ]; then cat "$dir/.stub-origin-url"; exit 0; fi
    if [ -n "${STUB_ORIGIN_URL:-}" ]; then printf '%s\n' "$STUB_ORIGIN_URL"; fi
    exit 0 ;;
esac
exit 0
EOF
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
if [ "${1:-}" = api ]; then
  if [ -n "${STUB_GH_API_ARGS_FILE:-}" ]; then
    printf 'GH_REPO=%s\tGH_HOST=%s\tARGS=%s\n' "${GH_REPO-unset}" "${GH_HOST-unset}" "$*" > "$STUB_GH_API_ARGS_FILE"
  fi
  if [ -f "$PWD/.stub-gh-api-rc" ]; then
    rc="$(cat "$PWD/.stub-gh-api-rc")"
    [ "$rc" = 0 ] || exit "$rc"
  elif [ "${STUB_GH_API_RC:-0}" != 0 ]; then
    exit "$STUB_GH_API_RC"
  fi
  if [ -f "$PWD/.stub-gh-api-body" ]; then
    cat "$PWD/.stub-gh-api-body"
    exit 0
  fi
  printf '%s\n' "${STUB_GH_API_BODY:-[]}"
  exit 0
fi
if [ "${1:-}" = pr ] && [ "${2:-}" = view ]; then
  if [ -n "${STUB_GH_VIEW_ARGS_FILE:-}" ]; then
    printf 'PWD=%s\tARGS=%s\n' "$PWD" "$*" > "$STUB_GH_VIEW_ARGS_FILE"
  fi
  if [ -f "$PWD/.stub-gh-view-rc" ]; then
    rc="$(cat "$PWD/.stub-gh-view-rc")"
    [ "$rc" = 0 ] || exit "$rc"
  elif [ "${STUB_GH_VIEW_RC:-0}" != 0 ]; then
    exit "$STUB_GH_VIEW_RC"
  fi
  if [ -f "$PWD/.stub-gh-view-body" ]; then
    cat "$PWD/.stub-gh-view-body"
    exit 0
  fi
  if [ -n "${STUB_GH_VIEW_BODY:-}" ]; then
    printf '%s\n' "$STUB_GH_VIEW_BODY"
  else
    printf '{}\n'
  fi
  exit 0
fi
if [ -n "${STUB_GH_LIST_ARGS_FILE:-}" ]; then
  printf 'PWD=%s\tARGS=%s\n' "$PWD" "$*" > "$STUB_GH_LIST_ARGS_FILE"
fi
printf '%s\n' "$PWD" > "$STUB_PWD_FILE"
if [ -f "$PWD/.stub-gh-rc" ]; then
  rc="$(cat "$PWD/.stub-gh-rc")"
  [ "$rc" = 0 ] || exit "$rc"
elif [ "$STUB_GH_RC" != 0 ]; then
  exit "$STUB_GH_RC"
fi
if [ -n "${STUB_GH_SLEEP:-}" ]; then
  sleep "$STUB_GH_SLEEP"
fi
if [ -f "$PWD/.stub-gh-body" ]; then
  cat "$PWD/.stub-gh-body"
  exit 0
fi
printf '%s\n' "$STUB_GH_BODY"
exit 0
EOF
chmod +x "$tmp/bin/git" "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"

run() { # <command> [<hook>]
  local hook="${2:-$TARGET}"
  OUT="$(jq -nc --arg c "$1" --arg d "$repo" \
    '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' | bash "$hook")"
}
deny_expected() {
  run "$2" "${3:-$TARGET}"
  printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null
  PASS=$((PASS + 1))
  printf 'ok deny %s\n' "$1"
}
allow_expected() {
  run "$2" "${3:-$TARGET}"
  [ -z "$OUT" ]
  PASS=$((PASS + 1))
  printf 'ok allow %s\n' "$1"
}
note_expected() {
  run "$2"
  printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null && {
    echo "note case denied: $1" >&2
    exit 1
  }
  printf '%s' "$OUT" | jq -e '(.systemMessage | type == "string") and (.hookSpecificOutput.additionalContext | type == "string") and (.hookSpecificOutput | has("permissionDecision") | not)' >/dev/null
  PASS=$((PASS + 1))
  printf 'ok note %s\n' "$1"
}

# 判定ロジックの単体検証ヘルパ（hook 入口の起動コストを毎回払わず、代表ケースは上の hook e2e で検証する）
. "$ROOT/scripts/lib/bounded-run.sh"
. "$ROOT/tests/lib/review-shell-lex.sh"
. "$ROOT/tests/lib/shell-cwd-track.sh"
. "$ROOT/tests/lib/issue-collision-scan.sh"

judge_deny() {
  JOUT="$(ff_issue_collision_judge "$2" "$repo")"
  [ "${JOUT%%$'\n'*}" = deny ] || { echo "judge deny failed for $1: $JOUT" >&2; exit 1; }
  PASS=$((PASS + 1))
  printf 'ok deny %s\n' "$1"
}
judge_allow() {
  JOUT="$(ff_issue_collision_judge "$2" "$repo")"
  [ "$JOUT" = allow ] || { echo "judge allow failed for $1: $JOUT" >&2; exit 1; }
  PASS=$((PASS + 1))
  printf 'ok allow %s\n' "$1"
}
judge_note() {
  JOUT="$(ff_issue_collision_judge "$2" "$repo")"
  [ "${JOUT%%$'\n'*}" = note ] || { echo "judge note failed for $1: $JOUT" >&2; exit 1; }
  PASS=$((PASS + 1))
  printf 'ok note %s\n' "$1"
}

deny_expected switch "git switch -c 'feature/#9-new'"
reason="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')"
case "$reason" in
  *'この Bash 呼び出しは未実行です'*"Issue ${h}9"*'feature/#9-other'*'FF_ISSUE_COLLISION_ACK=1'*'FF_DEV_TOOLKIT_SKIP=issue-collision'*'止めた層: ガード'*'止めた規則: issue-collision'*'tests/lib/issue-collision-scan.sh'*'次の一手:'*) ;;
  *) echo "reason missing required lines: $reason" >&2; exit 1 ;;
esac
case "$reason" in
  *'feature/#9-mine'*) ;;
  *) echo 'branch create should still name every matching remote branch' >&2; exit 1 ;;
esac
# リモート照会は認証の対話入力を待たない
[ "$(cat "$STUB_PROMPT_FILE")" = 0 ] || { echo 'ls-remote ran without GIT_TERMINAL_PROMPT=0' >&2; exit 1; }
PASS=$((PASS + 1))

judge_deny checkout "git checkout -b 'feature/#9-new'"
judge_deny attached "git switch -cfeature/#9-new"
judge_deny sudo "sudo git checkout -b 'feature/#9-new'"
judge_deny timeoutw "timeout 5 git switch -c 'feature/#9-new'"
judge_deny create "git switch --create 'feature/#9-new'"
judge_deny worktree "git -C '$repo' worktree add -b 'feature/#9-new' '$tmp/wt' origin/develop"
judge_deny worktreeB "git worktree add '$tmp/wt' -B 'feature/#9-new'"
judge_deny worktreespath "git -C '$repo' worktree add -b 'feature/#9-new' '$tmp/.claude/worktrees/next' origin/develop"
judge_deny subshell "(git switch -c 'feature/#9-new')"

printf 'Closes %s9\n' "$h" > "$tmp/body"
judge_deny bodyfile "gh pr create --body-file '$tmp/body'"
judge_deny title "gh pr create --title 'Closes ${h}9'"
deny_expected body "gh pr create --body 'Closes ${h}9 and ${h}10'"
# 自分の現在ブランチは PR 作成の一致から外し、別のリモートブランチは残す。
reason="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')"
case "$reason" in
  *'feature/#9-other'*) ;;
  *) echo 'pr create dropped the other remote branch' >&2; exit 1 ;;
esac
case "$reason" in
  *'feature/#9-mine'*) echo 'pr create treated the current branch as a collision' >&2; exit 1 ;;
esac
# 停止文に並べるのは衝突した番号だけ（10 は衝突していない）
case "$reason" in
  *"Issue ${h}10"*) echo 'reason listed a number without a collision' >&2; exit 1 ;;
esac
PASS=$((PASS + 1))

# Claude Code が標準で使う heredoc の本文、-b<本文> の束、別名 gh pr new
judge_deny heredocbody "gh pr create --title 'feat: x' --body \"\$(cat <<'EOF'
Closes ${h}9
EOF
)\""
judge_deny attachedbody "gh pr create -b'Closes ${h}9'"
judge_deny prnew "gh pr new --body 'Closes ${h}9'"
judge_deny checkoutlate "git checkout origin/develop -b 'feature/#9-new'"
judge_note fill "gh pr create --fill"

# 自分のブランチ: --head の値、または同じ呼び出しの cd 先の現在ブランチ（HEAD はディレクトリごとの stub）
wt="$tmp/wt"
mkdir -p "$wt"
printf 'feature/#9-mine\n' > "$wt/.stub-head"
export STUB_HEAD='develop'
export STUB_LS=$'abc\trefs/heads/feature/#9-mine\n'
judge_allow headarg "gh pr create --head 'feature/#9-mine' --body 'Closes ${h}9'"
judge_allow cdself "cd '$wt' && gh pr create --body 'Closes ${h}9'"
judge_allow subshellself "(cd '$wt' && gh pr create --body 'Closes ${h}9')"
judge_deny ownbranchfromdevelop "gh pr create --body 'Closes ${h}9'"
judge_note cdunknown "cd \"\$1\" && gh pr create --body 'Closes ${h}9'"
judge_note otherrepo "gh pr create --repo someone/other --body 'Closes ${h}9'"
export STUB_HEAD='feature/#9-mine'
export STUB_LS=$'abc\trefs/heads/feature/#9-other\ndef\trefs/heads/feature/#9-mine\n'
[ "$(cat "$STUB_PWD_FILE")" = "$repo" ]
PASS=$((PASS + 1))
printf 'ok gh ran inside the target repo\n'

# 別のリポジトリで作るブランチの番号は、そのリポジトリへ照会する（最初のリポジトリだけに照会しない）
ra="$tmp/ra"
rb="$tmp/rb"
mkdir -p "$ra" "$rb"
: > "$ra/.stub-ls"
printf 'abc\trefs/heads/feature/#10-existing\n' > "$rb/.stub-ls"
judge_deny tworepos "git -C '$ra' switch -c 'feature/#9-new'; git -C '$rb' switch -c 'feature/#10-new'"
case "$JOUT" in
  *'branch feature/#10-existing'*) ;;
  *) echo 'second repository was not queried' >&2; exit 1 ;;
esac
PASS=$((PASS + 1))

STUB_GH_BODY="$(printf '[{"number":41,"title":"work","body":"Closes %s9"}]' "$h")"
export STUB_LS=$'abc\trefs/heads/feature/#9-mine\n'
judge_deny prhit "gh pr create --body 'Closes ${h}9'"
case "$JOUT" in
  *'pr 41'*) ;;
  *) echo 'open PR number missing' >&2; exit 1 ;;
esac
case "$JOUT" in
  *'branch feature/#9-mine'*) echo 'own branch denied pr create' >&2; exit 1 ;;
esac
PASS=$((PASS + 1))

export STUB_LS=''
export STUB_GH_BODY='[]'
judge_allow clear "git switch -c 'feature/#9-new'"
judge_allow ownpr "gh pr create --body 'Closes ${h}9'"
export STUB_LS=$'abc\trefs/heads/feature/#9-mine\n'
judge_allow ownonly "gh pr create --body 'Closes ${h}9'"
judge_allow noswitch "git switch develop"
judge_allow worktreeexisting "git worktree add '$tmp/wt' 'feature/#9-other'"
judge_allow worktreelist "git worktree list"
judge_allow notkw "gh pr create --title 'feat(${h}9): no close'"
export STUB_LS=$'abc\trefs/heads/feature/#9-other\n'
judge_allow ack "FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/#9-new'"

OUT="$(jq -nc --arg c "git switch -c 'feature/#9-new'" --arg d "$repo" \
  '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}' | FF_ISSUE_COLLISION_ACK=1 bash "$TARGET")"
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null
PASS=$((PASS + 1))
printf 'ok process-env ack still denies\n'

OUT="$(jq -nc --arg c "git switch -c 'feature/#9-new'" --arg d "$repo" \
  '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}' | FF_DEV_TOOLKIT_SKIP=issue-collision bash "$TARGET")"
[ -z "$OUT" ]
PASS=$((PASS + 1))
printf 'ok skip\n'

export STUB_GH_RC=1
deny_expected ghdown "git switch -c 'feature/#9-new'"
case "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')" in
  *'feature/#9-other'*'PR の照会は失敗'*) ;;
  *) echo "confirmed branch did not deny when gh failed: $(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')" >&2; exit 1 ;;
esac
PASS=$((PASS + 1))
export STUB_LS=''
note_expected ghonly "gh pr create --body 'Closes ${h}9'"
case "$(printf '%s' "$OUT" | jq -r '.systemMessage')" in
  *照会*) ;;
  *) echo 'query failure note missing 照会' >&2; exit 1 ;;
esac
PASS=$((PASS + 1))

export STUB_GH_RC=0
export STUB_GH_BODY='not-json'
judge_note badjson "gh pr create --title 'Closes ${h}9'"
export STUB_GH_BODY='[]'
export STUB_GH_SLEEP=5
judge_note slow "gh pr create --body 'Closes ${h}12'"
unset STUB_GH_SLEEP

# open PR の取得が 50 件で打ち切られ、一致が無いときは止めずに知らせる
export STUB_LS=''
STUB_GH_BODY="$(jq -nc '[range(1;51) | {number: ., title: "x", body: "y", headRefName: "b"}]')"
export STUB_GH_BODY
note_expected truncated "gh pr create --body 'Closes ${h}9'"
case "$(printf '%s' "$OUT" | jq -r '.systemMessage')" in
  *'50 件で打ち切られ'*) ;;
  *) echo 'truncation note missing' >&2; exit 1 ;;
esac
PASS=$((PASS + 1))

# ブランチの照会が失敗しても、PR の実在を確認できれば止める
export STUB_LS_RC=1
STUB_GH_BODY="$(printf '[{"number":41,"title":"work","body":"Closes %s9","headRefName":"feature/x"}]' "$h")"
export STUB_GH_BODY
deny_expected lsdown "gh pr create --body 'Closes ${h}9'"
case "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')" in
  *"open PR ${h}41"*'ブランチの照会は失敗'*) ;;
  *) echo 'branch query failure side note missing' >&2; exit 1 ;;
esac
PASS=$((PASS + 1))

# 自分のブランチを head に持つ open PR は衝突に数えない
export STUB_LS_RC=0
export STUB_LS=$'abc\trefs/heads/feature/#9-mine\n'
STUB_GH_BODY="$(printf '[{"number":42,"title":"mine","body":"Closes %s9","headRefName":"feature/#9-mine"}]' "$h")"
export STUB_GH_BODY
judge_allow ownpr-head "gh pr create --body 'Closes ${h}9'"
export STUB_GH_BODY='[]'

judge_note unreadable "gh pr create --body-file '$tmp/no-such-body'"
judge_note unclosed "gh pr create --body 'Closes ${h}9"

# 本文ファイルの読み方と、読めない回の通知（Issue `#3316`）
# shellcheck source=body-file-cases.sh
. "$SCRIPT_DIR/body-file-cases.sh"

OUT="$(printf 'not json' | bash "$TARGET")"
[ -z "$OUT" ]
OUT="$(jq -nc '{tool_name:"Read",tool_input:{command:"git switch -c feature/#9-new"}}' | bash "$TARGET")"
[ -z "$OUT" ]
PASS=$((PASS + 2))
printf 'ok non-json and non-bash\n'

. "$SCRIPT_DIR/../lib/asdd-gate-drain.sh"
big="$(ff_asdd_big_payload "$(jq -nc --arg c "git status" --arg d "$repo" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}')")"
ff_asdd_drain_probe "$TARGET" "$big" "$tmp" FF_DEV_TOOLKIT_SKIP=issue-collision
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]
mkdir -p "$tmp/no-jq"
ff_asdd_drain_probe "$TARGET" "$big" "$tmp" PATH="$tmp/no-jq:$tmp/bin"
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]
ff_asdd_fixture "$tmp/off" false
ff_asdd_gate_rc "$ROOT" "$tmp/off" hooks
[ "$FF_ASDD_GATE_RC" -eq 3 ]
ff_asdd_drain_probe "$TARGET" "$big" "$tmp/off"
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]
PASS=$((PASS + 3))
printf 'ok drain\n'

registered() { jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-issue-collision.sh"))' "$1" >/dev/null; }
registered "$ROOT/hooks/hooks.json"
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[].command) |= gsub("[^ ]*guard-issue-collision.sh[^ ]*"; "")' "$ROOT/hooks/hooks.json" > "$tmp/hooks.json"
if registered "$tmp/hooks.json"; then echo 'registration mutation survived' >&2; exit 1; fi
PASS=$((PASS + 2))

mkdir -p "$tmp/plugin/hooks" "$tmp/plugin/tests/lib"
cp "$TARGET" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/plugin/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/issue-collision-scan.sh" "$tmp/plugin/tests/lib/"
mkdir -p "$tmp/plugin/scripts/lib"
cp "$ROOT/scripts/lib/bounded-run.sh" "$tmp/plugin/scripts/lib/"
printf '\nff_issue_collision_judge() { printf "allow\\n"; return 0; }\n' >> "$tmp/plugin/tests/lib/issue-collision-scan.sh"
export STUB_LS=$'abc\trefs/heads/feature/#9-other\n'
export STUB_GH_RC=0
export STUB_GH_BODY='[]'
deny_expected real-still "git switch -c 'feature/#9-new'"
run "git switch -c 'feature/#9-new'" "$tmp/plugin/hooks/guard-issue-collision.sh"
if printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null; then
  echo 'allow mutation did not reach detector' >&2
  exit 1
fi
[ -z "$OUT" ]
PASS=$((PASS + 1))
printf 'ok mutation\n'

# 作業ツリーのパスに含まれる worktrees だけでは解析しない（Issue `#3421`）。時間では比べず、判定と
# 字句解析の関数が呼ばれたかで見る。hook と判定側の冒頭は同じ条件を持つので、1 つずつ確かめる。
# パスは固定の文字列にする（一時ディレクトリの名前に branch などが入ると、条件に関係なく判定へ進む）。
worktree_readonly_cmd() { # <作業ツリーのパス>。700 文字を超える、読み取りだけのコマンド
  local cmd="cd '$1'; " i
  for i in 1 2 3 4 5 6 7 8 9; do
    cmd="${cmd}grep -n 'pattern-${i}-some-longer-text' docs/some/longer/path/file-${i}.md | head -5; "
  done
  printf '%s' "$cmd"
}
judged_by() { # <hook> <コマンド>。判定の関数まで進んだら rc 0
  rm -f "$tmp/judged"
  run "$2" "$1"
  [ -e "$tmp/judged" ]
}
lexed_by() { # <判定の lib> <コマンド>。字句解析まで進んだら rc 0
  rm -f "$tmp/lexed"
  (
    . "$1"
    ff_lex_code() { : > "$tmp/lexed"; return 1; }
    ff_issue_collision_judge "$2" "$repo" >/dev/null
  )
  [ -e "$tmp/lexed" ]
}
printf '\nff_issue_collision_judge() { : > "%s"; printf "allow\\n"; }\n' "$tmp/judged" >> "$tmp/plugin/tests/lib/issue-collision-scan.sh"
wt_hook="$tmp/plugin/hooks/guard-issue-collision.sh"
wt_scan="$ROOT/tests/lib/issue-collision-scan.sh"
sed 's/\*worktree\[!s\]\*|\*worktree|/*worktree*|/' "$wt_hook" > "$tmp/plugin/hooks/old-condition.sh"
sed 's/\*worktree\[!s\]\*|\*worktree|/*worktree*|/' "$wt_scan" > "$tmp/old-condition-scan.sh"
wt_cmd="$(worktree_readonly_cmd /work/proj/.claude/worktrees/name-abcdef)"
[ "${#wt_cmd}" -ge 700 ]
if judged_by "$wt_hook" "$wt_cmd" || [ -n "$OUT" ]; then echo 'hook parsed a read-only command' >&2; exit 1; fi
if lexed_by "$wt_scan" "$wt_cmd"; then echo 'judge parsed a read-only command' >&2; exit 1; fi
# 直す前の条件へ戻すと、どちらも解析へ進む（この検査が効いている証拠）
if cmp -s "$wt_hook" "$tmp/plugin/hooks/old-condition.sh" || cmp -s "$wt_scan" "$tmp/old-condition-scan.sh"; then
  echo 'worktrees condition mutation did not apply' >&2
  exit 1
fi
judged_by "$tmp/plugin/hooks/old-condition.sh" "$wt_cmd"
lexed_by "$tmp/old-condition-scan.sh" "$wt_cmd"
PASS=$((PASS + 4))
# 対照: ブランチを作るコマンドは、同じ写しで解析へ進む
judged_by "$wt_hook" "git worktree add -b 'feature/${h}9-new' '$tmp/wt'"
lexed_by "$wt_scan" "git worktree add -b 'feature/${h}9-new' '$tmp/wt'"
PASS=$((PASS + 2))
printf 'ok worktrees path skip\n'

echo "issue-collision: rewrite, author/worktree metadata, and real-git checks"

# 書き換え案セクション（目印行の直後から「ガード全体の無効化:」の直前まで）だけを切り出す
extract_rewrite() { # <reason>
  printf '%s\n' "$1" | LC_ALL=C awk '
    /書き換え案（止めたコマンドの直前へ FF_ISSUE_COLLISION_ACK=1 を付けた形）で再実行してください:$/ { on = 1; saw = 1; next }
    on && /^ガード全体の無効化: / { on = 0; closed = 1; exit }
    on { if (out_n > 0) out = out "\n" $0; else out = $0; out_n++ }
    END {
      if (!saw || !closed || out_n == 0) exit 1
      printf "%s", out
    }
  '
}

# 指定ブランチの行だけを抜き出して作成者・worktree を照合する（他行の語との誤一致を防ぐ）
branch_meta_line() { # <reason> <branch>
  local reason="$1" br="$2" line
  while IFS= read -r line; do
    case "$line" in
      "リモートブランチ ${br}（"*) printf '%s' "$line"; return 0 ;;
    esac
  done <<EOF
$reason
EOF
  return 1
}

assert_rewrite() { # <label> <orig_cmd> <expected_rewrite>
  local label="$1" orig="$2" expected="$3" got_reason got_rw
  deny_expected "rw-${label}" "$orig"
  got_reason="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')"
  got_rw="$(extract_rewrite "$got_reason")" || { echo "rewrite section missing for ${label}: $got_reason" >&2; exit 1; }
  if [ "$got_rw" != "$expected" ]; then
    printf 'rewrite mismatch for %s:\n  expected: [%s]\n  actual:   [%s]\n' "$label" "$expected" "$got_rw" >&2
    exit 1
  fi
  bash -n <<EOF
$got_rw
EOF
  allow_expected "rw-${label}-reexec" "$got_rw"
}

export STUB_LS=$'abc\trefs/heads/feature/#9-other\n'
export STUB_HEAD='develop'
export STUB_GH_RC=0
export STUB_GH_BODY='[]'

# 代表形（単文・複数行 heredoc PR）は hook 経由の end-to-end で書き換え案抽出 + 再投入通過を検証する
assert_rewrite simple "git switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new'"
assert_rewrite heredoc-pr "gh pr create --title 'feat: x' --body \"\$(cat <<'EOF'
Line 1

Closes ${h}9
EOF
)\"" "FF_ISSUE_COLLISION_ACK=1 gh pr create --title 'feat: x' --body \"\$(cat <<'EOF'
Line 1

Closes ${h}9
EOF
)\""

# 残りの多様な構文形は scan lib を同一プロセスで検証する（time-budget 内で全構文を覆う）
(
  rw_batch="$tmp/rw-syntax-batch.sh"
  : > "$rw_batch"

  # 構文行列（単一リポジトリ）: ff_lex_code / ff_lex_segments / ff_ic_command_index で全非空区間の並びと p1_tok を導出し、
  # ff_ic_rewrite_cmd の挿入位置と、再投入時の IC_ACKED=1 通過（allow）を検証する
  assert_syntax_rewrite() { # <label> <orig> <expected> <seg_ord>
    local label="$1" orig="$2" expected="$3" target_ord="$4" code segs rest piece ord=0 p1="" rw re_out specf
    code="$(ff_lex_code "$orig")" || { echo "syntax-rw lex failed for ${label}" >&2; exit 1; }
    segs="$(ff_lex_segments "$code")" || { echo "syntax-rw segs failed for ${label}" >&2; exit 1; }
    mkdir -p "$tmp/a=b"
    specf="$tmp/a=b/rw-unit.spec"
    : > "$specf"
    rest="${segs}"$'\001'
    while [ -n "$rest" ]; do
      piece="${rest%%$'\001'*}"
      rest="${rest#*$'\001'}"
      [ -n "$piece" ] || continue
      piece="${piece:1}"
      case "$piece" in *[![:space:]]*) ord=$((ord + 1)) ;; *) continue ;; esac
      ff_ic_norm_ws "$piece"
      if [ "$ord" -eq "$target_ord" ]; then
        ff_ic_load_tokens "$piece" || { echo "syntax-rw tokens failed for ${label}" >&2; exit 1; }
        ff_ic_command_index
        p1="$IC_P1_TOK"
        printf '%s\t1\t%s\t%s\n' "$ord" "$p1" "$_IC_NORM" >> "$specf"
      else
        printf '%s\t0\t\t%s\n' "$ord" "$_IC_NORM" >> "$specf"
      fi
    done
    [ -n "$p1" ] || { echo "syntax-rw p1_tok empty for ${label}" >&2; exit 1; }
    rw="$(ff_ic_rewrite_cmd "$orig" "$specf")" || { echo "syntax-rw failed for ${label}" >&2; exit 1; }
    [ "$rw" = "$expected" ] || {
      printf 'syntax-rw mismatch for %s:\n  expected: [%s]\n  actual:   [%s]\n' "$label" "$expected" "$rw" >&2
      exit 1
    }
    printf '{\n%s\n}\n' "$rw" >> "$rw_batch"
    re_out="$(ff_issue_collision_judge "$rw" "$repo")"
    [ "$re_out" = allow ] || { echo "syntax-rw reexec not allow for ${label}: $re_out" >&2; exit 1; }
    printf 'ok syntax-rw %s\n' "$label"
  }

  # 複数リポジトリ・部分衝突: ff_issue_collision_judge 全体で対象区間だけの書き換えと再投入通過を検証
  assert_judge_rewrite() { # <label> <orig> <expected>
    local label="$1" orig="$2" expected="$3" out line rest rw="" has_rw=0 row re_out
    out="$(ff_issue_collision_judge "$orig" "$repo")"
    line="${out%%$'\n'*}"
    rest="${out#*$'\n'}"
    [ "$line" = deny ] || { echo "judge-rw not deny for ${label}: $out" >&2; exit 1; }
    while IFS= read -r row; do
      case "$row" in
        'rewrite '*)
          if [ "$has_rw" -eq 1 ]; then rw="${rw}"$'\n'"${row#rewrite }"; else rw="${row#rewrite }"; has_rw=1; fi ;;
      esac
    done <<EOF
$rest
EOF
    [ "$has_rw" -eq 1 ] && [ "$rw" = "$expected" ] || {
      printf 'judge-rw mismatch for %s:\n  expected: [%s]\n  actual:   [%s]\n' "$label" "$expected" "$rw" >&2
      exit 1
    }
    printf '{\n%s\n}\n' "$rw" >> "$rw_batch"
    re_out="$(ff_issue_collision_judge "$rw" "$repo")"
    [ "$re_out" = allow ] || { echo "judge-rw reexec not allow for ${label}: $re_out" >&2; exit 1; }
    printf 'ok judge-rw %s\n' "$label"
  }

  assert_judge_rewrite compound-cd "cd '$repo' && git switch -c 'feature/${h}9-new'" "cd '$repo' && FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new'"
  assert_judge_rewrite broken-leading-ack "FF_ISSUE_COLLISION_ACK=1; git switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1; FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new'"
  assert_syntax_rewrite checkout "git checkout -b 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 git checkout -b 'feature/${h}9-new'" 1
  assert_syntax_rewrite worktree "git -C '$repo' worktree add -b 'feature/${h}9-new' '$tmp/wt' origin/develop" "FF_ISSUE_COLLISION_ACK=1 git -C '$repo' worktree add -b 'feature/${h}9-new' '$tmp/wt' origin/develop" 1
  assert_syntax_rewrite sudo "sudo git checkout -b 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 sudo git checkout -b 'feature/${h}9-new'" 1
  assert_syntax_rewrite timeout "timeout 5 git switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 timeout 5 git switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite subshell "(git switch -c 'feature/${h}9-new')" "(FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new')" 1
  assert_syntax_rewrite brace "{ git switch -c 'feature/${h}9-new'; }" "{ FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new'; }" 1
  assert_syntax_rewrite ifthen "if true; then git switch -c 'feature/${h}9-new'; fi" "if true; then FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new'; fi" 2
  assert_syntax_rewrite timep "time -p git switch -c 'feature/${h}9-new'" "time -p FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite envprefix "FOO=1 git switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 FOO=1 git switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite cmdsub-env "FOO=\$(echo x) git switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 FOO=\$(echo x) git switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite cmdsub-dq-env "FOO=\"\$(echo x)\" git switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 FOO=\"\$(echo x)\" git switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite escaped-git "\\git switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 \\git switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite comment-cmd "# note
git switch -c 'feature/${h}9-new'" "# note
FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite line-cont "git \\
  switch -c 'feature/${h}9-new'" "FF_ISSUE_COLLISION_ACK=1 git \\
  switch -c 'feature/${h}9-new'" 1
  assert_syntax_rewrite stdin-heredoc-pr "gh pr create --body-file - <<'EOF'
Closes ${h}9
EOF" "FF_ISSUE_COLLISION_ACK=1 gh pr create --body-file - <<'EOF'
Closes ${h}9
EOF" 1

  # パラメータ展開内の `;` で区間番号がずれる場合、衝突していない後続コマンド（同一テキストを含む）へ誤って ACK を付けない
  misalign_out="$(ff_issue_collision_judge "printf '%s' \${VALUE:-a;b}; git switch -c 'feature/${h}9-new'; git switch -c 'feature/${h}10-new'" "$repo")"
  [ "${misalign_out%%$'\n'*}" = deny ] || { echo "misalign case did not deny: $misalign_out" >&2; exit 1; }
  case "$misalign_out" in
    *'rewrite '*) echo "misalign case emitted wrong rewrite: $misalign_out" >&2; exit 1 ;;
  esac
  printf 'ok judge-rw param-semicolon-no-misattach\n'

  # 同一テキストの git switch -c が 2 箇所にあり、先頭の ${VALUE:-a;b;c} で区間番号が 2 つずれる場合も誤付与しない
  printf 'abc\trefs/heads/feature/%s9-existing\n' "$h" > "$ra/.stub-ls"
  : > "$rb/.stub-ls"
  dup_mis_out="$(ff_issue_collision_judge "printf '%s' \${VALUE:-a;b;c}; git switch -c 'feature/${h}9-new'; cd '$rb'; git switch -c 'feature/${h}9-new'" "$ra")"
  [ "${dup_mis_out%%$'\n'*}" = deny ] || { echo "dup misalign case did not deny: $dup_mis_out" >&2; exit 1; }
  case "$dup_mis_out" in
    *'rewrite '*) echo "dup misalign case attached ACK to wrong duplicate command: $dup_mis_out" >&2; exit 1 ;;
  esac
  printf 'ok judge-rw param-semicolon-duplicate-cmd\n'

  # 残り時間予算が 0 のときは外部照会を起こさず即座に不明で返し、確定 deny を 10 秒枠内に戻す
  budget_out="$(
    IC_QTMP="$tmp/budget-qtmp"
    mkdir -p "$IC_QTMP"
    IC_START_SEC=0
    SECONDS=10
    IC_BR_HITS="$(printf 'release/%s9-deploy\t0123456789abcdef0123456789abcdef01234567\t%s\t1\n' "$h" "$repo")"
    ff_ic_emit_branches
  )"
  [ "$budget_out" = "$(printf 'branch release/%s9-deploy\t不明\t不明' "$h")" ] || {
    echo "time budget guard failed: [$budget_out]" >&2; exit 1
  }
  printf 'ok meta-time-budget-cutoff\n'

  # PATH の写しは 1 つだけ作り、perl を残した回の後に perl も外して使い回す（写しを作る時間を抑える）
  limited_path="$(ff_path_without "$tmp/limited" timeout gtimeout)" || { echo 'cannot build PATH without timeout' >&2; exit 1; }

  # timeout / gtimeout が無くても perl があれば期限付き補足照会できる
  if command -v perl >/dev/null 2>&1; then
    perltmo_out="$(
      IC_QTMP="$tmp/perltmo-qtmp"
      mkdir -p "$IC_QTMP"
      PATH="$limited_path"
      IC_START_SEC="$SECONDS"
      export STUB_LOG=$'Perl User\nperl@example.invalid'
      STUB_WT="$(printf 'worktree %s\nHEAD 0123456789abcdef0123456789abcdef01234567\nbranch refs/heads/release/%s9-deploy\n' "$repo" "$h")"$'\n\n'
      export STUB_WT
      IC_BR_HITS="$(printf 'release/%s9-deploy\t0123456789abcdef0123456789abcdef01234567\t%s\t1\n' "$h" "$repo")"
      ff_ic_emit_branches
    )"
    [ "$perltmo_out" = "$(printf 'branch release/%s9-deploy\tPerl User <perl@example.invalid>\tあり（%s）' "$h" "$repo")" ] || {
      echo "perl-only lookup failed: [$perltmo_out]" >&2; exit 1
    }
  fi
  printf 'ok meta-perl-timeout\n'
  rm -f "$tmp/limited/perl"

  # 時間の上限を掛ける手段（perl / timeout / gtimeout）が無い環境では補足照会を起こさず不明で即返却する
  notmo_out="$(
    IC_QTMP="$tmp/notmo-qtmp"
    mkdir -p "$IC_QTMP"
    PATH="$limited_path"
    IC_START_SEC="$SECONDS"
    export STUB_LOG=$'Unbounded User\nunbounded@example.invalid'
    IC_BR_HITS="$(printf 'release/%s9-deploy\t0123456789abcdef0123456789abcdef01234567\t%s\t1\n' "$h" "$repo")"
    ff_ic_emit_branches
  )"
  [ "$notmo_out" = "$(printf 'branch release/%s9-deploy\t不明\t不明' "$h")" ] || {
    echo "no-timeout-tool guard failed: [$notmo_out]" >&2; exit 1
  }
  printf 'ok meta-no-timeout-tool\n'

  : > "$ra/.stub-ls"
  printf 'abc\trefs/heads/feature/%s10-existing\n' "$h" > "$rb/.stub-ls"
  assert_judge_rewrite tworepos-second "git -C '$ra' switch -c 'feature/${h}9-new'; git -C '$rb' switch -c 'feature/${h}10-new'" \
    "git -C '$ra' switch -c 'feature/${h}9-new'; FF_ISSUE_COLLISION_ACK=1 git -C '$rb' switch -c 'feature/${h}10-new'"
  printf 'abc\trefs/heads/feature/%s9-existing\n' "$h" > "$ra/.stub-ls"
  assert_judge_rewrite tworepos-both "git -C '$ra' switch -c 'feature/${h}9-new'; git -C '$rb' switch -c 'feature/${h}10-new'" \
    "FF_ISSUE_COLLISION_ACK=1 git -C '$ra' switch -c 'feature/${h}9-new'; FF_ISSUE_COLLISION_ACK=1 git -C '$rb' switch -c 'feature/${h}10-new'"
  assert_judge_rewrite tworepos-first-acked "FF_ISSUE_COLLISION_ACK=1 git -C '$ra' switch -c 'feature/${h}9-new' && git -C '$rb' switch -c 'feature/${h}10-new'" \
    "FF_ISSUE_COLLISION_ACK=1 git -C '$ra' switch -c 'feature/${h}9-new' && FF_ISSUE_COLLISION_ACK=1 git -C '$rb' switch -c 'feature/${h}10-new'"
  bash -n "$rw_batch"
)
PASS=$((PASS + 25))

# 部分劣化: 代表 1 件（stub-meta-both）は hook e2e で整形まで確認し、失敗・サニタイズ・origin 解決・prunable の各分岐は単体で高速検証する
sha40='0123456789abcdef0123456789abcdef01234567'
STUB_LS="$(printf '%s\trefs/heads/release/%s9-deploy\n' "$sha40" "$h")"$'\n'
export STUB_LS
export STUB_LOG=$'Futoshi Deploy\ndeploy@example.invalid'
STUB_WT="$(printf 'worktree %s\nHEAD %s\nbranch refs/heads/release/%s9-deploy\n' "$repo" "$sha40" "$h")"$'\n\n'
export STUB_WT
deny_expected stub-meta-both "git switch -c 'feature/${h}9-record'"
bline="$(branch_meta_line "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')" "release/${h}9-deploy")"
[ "$bline" = "リモートブランチ release/${h}9-deploy（最後のコミット作成者: Futoshi Deploy <deploy@example.invalid> / worktree: あり（${repo}））" ] || {
  echo "unexpected branch meta line (both): $bline" >&2; exit 1
}
PASS=$((PASS + 1))

emit_meta_case() { # <label> <expected_line>
  local label="$1" expected="$2" got
  got="$(
    IC_QTMP="$tmp/meta-qtmp"
    rm -rf "$IC_QTMP" && mkdir -p "$IC_QTMP"
    IC_START_SEC="$SECONDS"
    IC_BR_HITS="$(printf 'release/%s9-deploy\t%s\t%s\t1\n' "$h" "$sha40" "$repo")"
    ff_ic_emit_branches
  )"
  [ "$got" = "$expected" ] || {
    printf 'unexpected branch meta (%s):\n  expected: [%s]\n  actual:   [%s]\n' "$label" "$expected" "$got" >&2
    exit 1
  }
  PASS=$((PASS + 1))
  printf 'ok meta %s\n' "$label"
}

# worktree list 失敗時: worktree だけ不明、作成者は維持
export STUB_WT_RC=1
emit_meta_case stub-meta-wt-fail "$(printf 'branch release/%s9-deploy\tFutoshi Deploy <deploy@example.invalid>\t不明' "$h")"
unset STUB_WT_RC

# ローカル git log 失敗 + gh api 成功時: 改行・タブ・ANSI ESC・C1 制御文字を除去し、偽メール合成を起こさない
export STUB_LOG_RC=1
export STUB_GH_API_RC=0
export STUB_GH_API_BODY='{"commit":{"author":{"name":"Remote\n\t\u001b[31mUser\u001b[0m\u0085","email":"remote@example.invalid"}},"author":{"login":"remoteuser"}}'
emit_meta_case stub-meta-gh-fallback "$(printf 'branch release/%s9-deploy\tRemote User <remote@example.invalid>\tあり（%s）' "$h" "$repo")"

# gh api が login のみ返したときは @login へフォールバックし、404 オブジェクトでは不明になる
export STUB_GH_API_BODY='{"commit":{"author":{}},"author":{"login":"onlylogin"}}'
emit_meta_case stub-meta-gh-login "$(printf 'branch release/%s9-deploy\t@onlylogin\tあり（%s）' "$h" "$repo")"
export STUB_GH_API_BODY='{"message":"Not Found"}'
emit_meta_case stub-meta-gh-404 "$(printf 'branch release/%s9-deploy\t不明\tあり（%s）' "$h" "$repo")"

# 複数リポジトリでリポジトリ A の gh pr list が失敗しても、リポジトリ B の gh api 補完は実行される
: > "$ra/.stub-ls"
printf '1\n' > "$ra/.stub-gh-rc"
printf '%s\trefs/heads/feature/%s10-remote\n' "$sha40" "$h" > "$rb/.stub-ls"
printf '0\n' > "$rb/.stub-gh-rc"
printf '[]\n' > "$rb/.stub-gh-body"
printf '{"commit":{"author":{"name":"RepoB Dev","email":"repob@example.invalid"}}}\n' > "$rb/.stub-gh-api-body"
judge_deny stub-meta-per-group-gh "git -C '$ra' switch -c 'feature/${h}9-new'; git -C '$rb' switch -c 'feature/${h}10-new'"
case "$JOUT" in
  *"$(printf 'branch feature/%s10-remote\tRepoB Dev <repob@example.invalid>\tなし' "$h")"*) ;;
  *) echo "unexpected branch meta (per-group gh): $JOUT" >&2; exit 1 ;;
esac
rm -f "$ra/.stub-gh-rc" "$rb/.stub-gh-rc" "$rb/.stub-gh-body" "$rb/.stub-gh-api-body"
PASS=$((PASS + 1))

# ローカル git log の ANSI / C1 制御文字サニタイズと prunable な残存 worktree 登録を checkout 中に数えないこと
unset STUB_LOG_RC
STUB_LOG="$(printf '\033[31mLocal\033[0m\302\205Dev\nlocal@example.invalid')"
export STUB_LOG
STUB_WT="$(printf 'worktree %s\nHEAD %s\nbranch refs/heads/develop\n\nworktree %s/deleted-wt\nHEAD %s\nbranch refs/heads/release/%s9-deploy\nprunable gitdir file points to non-existent location\n' "$repo" "$sha40" "$tmp" "$sha40" "$h")"$'\n\n'
export STUB_WT
emit_meta_case stub-meta-prunable-and-local-san "$(printf 'branch release/%s9-deploy\tLocal Dev <local@example.invalid>\tなし' "$h")"

# 環境変数 GH_REPO / GH_HOST が別リポジトリを指していても、gh api は origin のホスト・owner/repo へ照会する
export STUB_LOG_RC=1
export STUB_GH_API_RC=0
export STUB_GH_API_BODY='{"commit":{"author":{"name":"Origin Dev","email":"origin@example.invalid"}}}'
export STUB_ORIGIN_URL='https://ghe.example.invalid/example/actual.git'
export STUB_GH_API_ARGS_FILE="$tmp/gh-api-origin.args"
GH_REPO='example/other' GH_HOST='other.example.invalid' emit_meta_case stub-meta-origin-host "$(printf 'branch release/%s9-deploy\tOrigin Dev <origin@example.invalid>\tなし' "$h")"
got_api_args="$(cat "$STUB_GH_API_ARGS_FILE")"
[ "$got_api_args" = "$(printf 'GH_REPO=unset\tGH_HOST=unset\tARGS=api --hostname ghe.example.invalid repos/example/actual/commits/%s' "$sha40")" ] || {
  echo "unexpected gh api target/env: [$got_api_args]" >&2; exit 1
}
# ローカルパスのみの origin では別リモートへ誤照会せず不明にする
export STUB_ORIGIN_URL='/tmp/local-only-origin.git'
rm -f "$STUB_GH_API_ARGS_FILE"
emit_meta_case stub-meta-local-origin-skip "$(printf 'branch release/%s9-deploy\t不明\tなし' "$h")"
[ ! -e "$STUB_GH_API_ARGS_FILE" ] || { echo "gh api was called for local-only origin: $(cat "$STUB_GH_API_ARGS_FILE")" >&2; exit 1; }
unset STUB_ORIGIN_URL STUB_GH_API_ARGS_FILE
STUB_WT="$(printf 'worktree %s\nHEAD %s\nbranch refs/heads/release/%s9-deploy\n' "$repo" "$sha40" "$h")"$'\n\n'
export STUB_WT

# ローカル git log 失敗 + gh api 失敗時: 作成者は不明、worktree は維持（deny も維持）
export STUB_GH_API_RC=1
judge_deny stub-meta-author-fail "git switch -c 'feature/${h}9-record'"
case "$JOUT" in
  *"$(printf 'branch release/%s9-deploy\t不明\tあり（%s）' "$h" "$repo")"*) ;;
  *) echo "unexpected branch meta (author fail): $JOUT" >&2; exit 1 ;;
esac
PASS=$((PASS + 1))

# 両方失敗でも deny 維持
export STUB_WT_RC=1
judge_deny stub-meta-both-fail "git switch -c 'feature/${h}9-record'"
case "$JOUT" in
  *"$(printf 'branch release/%s9-deploy\t不明\t不明' "$h")"*) ;;
  *) echo "unexpected branch meta (both fail): $JOUT" >&2; exit 1 ;;
esac
PASS=$((PASS + 1))
unset STUB_LOG STUB_LOG_RC STUB_WT STUB_WT_RC STUB_GH_API_RC STUB_GH_API_BODY

# 実 git + bare origin + linked worktree（空白入りパス）+ detached worktree + 未取得リモートコミットでの end-to-end 検証
gh_only_bin="$tmp/gh-only-bin"
mkdir -p "$gh_only_bin"
cp "$tmp/bin/gh" "$gh_only_bin/gh"
real_bare="$tmp/real-origin.git"
real_work="$tmp/real repo"
real_wt_deploy="$tmp/wt space/deploy"
real_wt_detach="$tmp/wt space/detach"
real_wt_pruned="$tmp/wt space/pruned"
real_peer="$tmp/real-peer"
mkdir -p "$tmp/wt space"
(
  export PATH="$ORIG_PATH"
  export GIT_CONFIG_GLOBAL=/dev/null
  export GIT_CONFIG_SYSTEM=/dev/null
  git init --bare "$real_bare" >/dev/null 2>&1
  ff_git_fixture_init "$real_work" "Futoshi Deploy" "deploy@example.invalid" >/dev/null 2>&1
  git -C "$real_work" checkout -b develop >/dev/null 2>&1
  printf 'init\n' > "$real_work/README.md"
  git -C "$real_work" add README.md
  git -C "$real_work" commit -m "init" >/dev/null 2>&1
  git -C "$real_work" config --local "url.${real_bare}.insteadOf" "https://github.com/example/real-repo.git"
  git -C "$real_work" remote add origin "https://github.com/example/real-repo.git"
  git -C "$real_work" push -u origin develop >/dev/null 2>&1
  # 自分で push し、linked worktree で checkout しているブランチ
  git -C "$real_work" worktree add -b "release/${h}9-deploy" "$real_wt_deploy" develop >/dev/null 2>&1
  printf 'deploy\n' > "$real_wt_deploy/deploy.txt"
  git -C "$real_wt_deploy" add deploy.txt
  git -C "$real_wt_deploy" -c user.name="Futoshi Deploy" -c user.email="deploy@example.invalid" commit -m "deploy" >/dev/null 2>&1
  git -C "$real_wt_deploy" push origin "release/${h}9-deploy" >/dev/null 2>&1
  # linked worktree を作った後に実体ディレクトリだけ削除し、Git に prunable 登録だけ残したブランチ
  git -C "$real_work" worktree add -b "feature/${h}9-pruned" "$real_wt_pruned" develop >/dev/null 2>&1
  printf 'pruned\n' > "$real_wt_pruned/pruned.txt"
  git -C "$real_wt_pruned" add pruned.txt
  git -C "$real_wt_pruned" -c user.name="Pruned Dev" -c user.email="pruned@example.invalid" commit -m "pruned" >/dev/null 2>&1
  git -C "$real_wt_pruned" push origin "feature/${h}9-pruned" >/dev/null 2>&1
  rm -rf "$real_wt_pruned"
  # 別コミット作成者で push され、どの worktree も checkout していないブランチ（同じ SHA を指す detached worktree のみ存在）
  git -C "$real_work" checkout -b "feature/${h}9-pushed" develop >/dev/null 2>&1
  printf 'pushed\n' > "$real_work/pushed.txt"
  git -C "$real_work" add pushed.txt
  git -C "$real_work" -c user.name="Alice Dev" -c user.email="alice@example.invalid" commit -m "pushed" >/dev/null 2>&1
  git -C "$real_work" push origin "feature/${h}9-pushed" >/dev/null 2>&1
  pushed_sha="$(git -C "$real_work" rev-parse HEAD)"
  git -C "$real_work" checkout develop >/dev/null 2>&1
  git -C "$real_work" worktree add --detach "$real_wt_detach" "$pushed_sha" >/dev/null 2>&1
  # 別 clone から push され、real_work の手元オブジェクトに無いリモートブランチ
  git clone "$real_bare" "$real_peer" >/dev/null 2>&1
  git -C "$real_peer" checkout -b "feature/${h}9-unfetched" origin/develop >/dev/null 2>&1
  printf 'remote\n' > "$real_peer/remote.txt"
  git -C "$real_peer" add remote.txt
  git -C "$real_peer" -c user.name="Peer Dev" -c user.email="peer@example.invalid" commit -m "peer" >/dev/null 2>&1
  git -C "$real_peer" push origin "feature/${h}9-unfetched" >/dev/null 2>&1
)
real_wt_deploy_canon="$(cd "$real_wt_deploy" && pwd -P)"
real_work_canon="$(cd "$real_work" && pwd -P)"

run_real() { # <command> [<cwd>] [<hook>]
  local cmd_in="$1" cwd_in="${2:-$real_work_canon}" hook="${3:-$TARGET}"
  OUT="$(PATH="$gh_only_bin:$ORIG_PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    jq -nc --arg c "$cmd_in" --arg d "$cwd_in" \
    '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' | \
    PATH="$gh_only_bin:$ORIG_PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null bash "$hook")"
}

export STUB_GH_RC=0
export STUB_GH_BODY='[]'
export STUB_GH_API_RC=0
export STUB_GH_API_BODY='{"commit":{"author":{"name":"Peer Dev","email":"peer@example.invalid"}},"author":{"login":"peerdev"}}'

run_real "git switch -c 'feature/${h}9-record'"
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null
real_reason="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')"
bline_deploy="$(branch_meta_line "$real_reason" "release/${h}9-deploy")"
[ "$bline_deploy" = "リモートブランチ release/${h}9-deploy（最後のコミット作成者: Futoshi Deploy <deploy@example.invalid> / worktree: あり（${real_wt_deploy_canon}））" ] || {
  echo "real git deploy branch meta mismatch: $bline_deploy" >&2; exit 1
}
bline_pushed="$(branch_meta_line "$real_reason" "feature/${h}9-pushed")"
[ "$bline_pushed" = "リモートブランチ feature/${h}9-pushed（最後のコミット作成者: Alice Dev <alice@example.invalid> / worktree: なし）" ] || {
  echo "real git pushed branch meta mismatch: $bline_pushed" >&2; exit 1
}
bline_unfetched="$(branch_meta_line "$real_reason" "feature/${h}9-unfetched")"
[ "$bline_unfetched" = "リモートブランチ feature/${h}9-unfetched（最後のコミット作成者: Peer Dev <peer@example.invalid> / worktree: なし）" ] || {
  echo "real git unfetched branch meta mismatch: $bline_unfetched" >&2; exit 1
}
bline_pruned="$(branch_meta_line "$real_reason" "feature/${h}9-pruned")"
[ "$bline_pruned" = "リモートブランチ feature/${h}9-pruned（最後のコミット作成者: Pruned Dev <pruned@example.invalid> / worktree: なし）" ] || {
  echo "real git prunable worktree branch meta mismatch: $bline_pruned" >&2; exit 1
}
real_rw="$(extract_rewrite "$real_reason")"
[ "$real_rw" = "FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-record'" ] || {
  echo "real git rewrite mismatch: $real_rw" >&2; exit 1
}
# 書き換え案をそのままガードへ再投入して通過すること、および実際に bash で実行してブランチが切れることを確かめる
run_real "$real_rw"
[ -z "$OUT" ] || { echo "real git rewritten command was not allowed: $OUT" >&2; exit 1; }
(
  cd "$real_work_canon"
  PATH="$ORIG_PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null bash -c "$real_rw" >/dev/null 2>&1
)
[ "$(PATH="$ORIG_PATH" git -C "$real_work_canon" symbolic-ref --short HEAD)" = "feature/${h}9-record" ] || {
  echo "real git rewritten command did not create/checkout branch" >&2; exit 1
}
PASS=$((PASS + 5))
printf 'ok real-git metadata and executed rewrite\n'

# 空白を含むパスへの cd && git switch -c の書き換え案をそのまま実行してブランチが切れること
run_real "cd '${real_work_canon}' && git switch -c 'feature/${h}9-record2'" "$tmp"
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null
real_rw2="$(extract_rewrite "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')")"
[ "$real_rw2" = "cd '${real_work_canon}' && FF_ISSUE_COLLISION_ACK=1 git switch -c 'feature/${h}9-record2'" ] || {
  echo "real git compound rewrite mismatch: $real_rw2" >&2; exit 1
}
run_real "$real_rw2" "$tmp"
[ -z "$OUT" ] || { echo "real git compound rewritten command was not allowed: $OUT" >&2; exit 1; }
(
  cd "$tmp"
  PATH="$ORIG_PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null bash -c "$real_rw2" >/dev/null 2>&1
)
[ "$(PATH="$ORIG_PATH" git -C "$real_work_canon" symbolic-ref --short HEAD)" = "feature/${h}9-record2" ] || {
  echo "real git compound rewritten command did not create/checkout branch" >&2; exit 1
}
PASS=$((PASS + 2))
printf 'ok real-git compound cd rewrite executed\n'

# 変異検出: 書き換え案生成を無効化した写しでは抽出が失敗し、作成者・worktree 照会を無効化した写しでは実 git メタ検査が失敗する
mkdir -p "$tmp/mut-rw/hooks" "$tmp/mut-rw/tests/lib" "$tmp/mut-meta/hooks" "$tmp/mut-meta/tests/lib"
cp "$TARGET" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-rw/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/issue-collision-scan.sh" "$tmp/mut-rw/tests/lib/"
mkdir -p "$tmp/mut-rw/scripts/lib"
cp "$ROOT/scripts/lib/bounded-run.sh" "$tmp/mut-rw/scripts/lib/"
printf '\nff_ic_rewrite_cmd() { return 1; }\n' >> "$tmp/mut-rw/tests/lib/issue-collision-scan.sh"
run_real "git switch -c 'feature/${h}9-mut'" "$real_work_canon" "$tmp/mut-rw/hooks/guard-issue-collision.sh"
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null
if extract_rewrite "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')" >/dev/null 2>&1; then
  echo 'rewrite-drop mutation survived' >&2; exit 1
fi
cp "$TARGET" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-meta/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/issue-collision-scan.sh" "$tmp/mut-meta/tests/lib/"
mkdir -p "$tmp/mut-meta/scripts/lib"
cp "$ROOT/scripts/lib/bounded-run.sh" "$tmp/mut-meta/scripts/lib/"
printf '\nff_ic_branch_author_local() { return 1; }\nff_ic_worktree_status() { printf "不明"; }\n' >> "$tmp/mut-meta/tests/lib/issue-collision-scan.sh"
export STUB_GH_API_RC=1
run_real "git switch -c 'feature/${h}9-mut'" "$real_work_canon" "$tmp/mut-meta/hooks/guard-issue-collision.sh"
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null
mut_bline="$(branch_meta_line "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason')" "release/${h}9-deploy")"
[ "$mut_bline" = "リモートブランチ release/${h}9-deploy（最後のコミット作成者: 不明 / worktree: 不明）" ] || {
  echo "meta-drop mutation did not degrade to 不明: $mut_bline" >&2; exit 1
}
unset STUB_GH_API_RC STUB_GH_API_BODY
PASS=$((PASS + 2))
printf 'ok rewrite and metadata mutations detected\n'

# ── gh pr reopen <N> 前の確認（止めない・ACK で黙らせられる・照会失敗は「未確認」） ──
printf 'issue-collision: gh pr reopen checks\n'
export STUB_GH_VIEW_ARGS_FILE="$tmp/gh-view.args"
export STUB_GH_LIST_ARGS_FILE="$tmp/gh-list.args"

# 1. close コメント（closedAt より後の非 minimized コメントには上書きされない / バックスラッシュを二重化しない）と
#    同じ Issue を参照する別の open PR（Refs / headRefName / 直接 URL / 複数バッククォート後）を note で名指し（止めない・--search を使わない）
export STUB_GH_VIEW_RC=0
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{
  number: 10,
  state: "CLOSED",
  closedAt: "2026-11-28T10:00:00Z",
  title: "old attempt",
  body: ("Closes " + $h + "9"),
  headRefName: ("feat/" + $h + "9-old"),
  url: "https://github.com/owner/repo/pull/10",
  closingIssuesReferences: [],
  comments: [
    {author: {login: "bot"}, createdAt: "2026-11-27T01:00:00Z", body: "古いコメント", isMinimized: false},
    {author: {login: "alice"}, createdAt: "2026-11-28T09:59:58Z", body: "同じ Issue を別の PR に一本化する\nパス C:\\work\\a.sh", isMinimized: false},
    {author: {login: "bob"}, createdAt: "2026-11-28T10:05:00Z", body: "close 5 分後の通常コメント", isMinimized: false},
    {author: {login: "noise"}, createdAt: "2026-11-28T10:06:00Z", body: "折りたたまれた雑音", isMinimized: true}
  ]
}')"
export STUB_GH_RC=0
export STUB_GH_BODY="$(jq -nc --arg h "$h" '[
  {number: 10, title: "self closed", body: ("Closes " + $h + "9"), headRefName: ("feat/" + $h + "9-old"), closingIssuesReferences: []},
  {number: 12, title: "一本化先の PR", body: ("Refs:" + $h + "9"), headRefName: "feat/unified", closingIssuesReferences: []},
  {number: 13, title: "別案ブランチ", body: "本文なし", headRefName: ("feat/" + $h + "9-alt"), closingIssuesReferences: []},
  {number: 15, title: "直接 URL", body: "Tracking: https://github.com/owner/repo/issues/9", headRefName: "chore/url", closingIssuesReferences: []},
  {number: 16, title: "二重バッククォート後", body: ("記法 ``<!--`` の後ろ\nCloses " + $h + "1, and " + $h + "9"), headRefName: "chore/bt", closingIssuesReferences: []},
  {number: 17, title: ("docs: explain `Closes " + $h + "9`"), body: "本文なし", headRefName: "chore/title-code", closingIssuesReferences: []},
  {number: 14, title: "フェンス内のみ", body: ("```\nCloses " + $h + "9\n```"), headRefName: "chore/doc", closingIssuesReferences: []}
]')"
note_expected reopen-e2e "gh pr reopen 10"
reopen_msg="$(printf '%s' "$OUT" | jq -r '.systemMessage')"
case "$reopen_msg" in
  *"PR ${h}10"*'最後の close コメント（@alice / 2026-11-28T09:59:58Z）: 同じ Issue を別の PR に一本化する パス C:\work\a.sh'*"${h}12"*"一本化先の PR"*"${h}13"*"別案ブランチ"*"${h}15"*"直接 URL"*"${h}16"*"二重バッククォート後"*'FF_ISSUE_COLLISION_ACK=1'*) ;;
  *) echo "reopen note missing expected fields: $reopen_msg" >&2; exit 1 ;;
esac
case "$reopen_msg" in
  *'close 5 分後の通常コメント'*|*'折りたたまれた雑音'*|*'C:\\work'*|*"${h}14"*|*"${h}17"*) echo "reopen note included post-close/minimized/escaped/quoted noise: $reopen_msg" >&2; exit 1 ;;
esac
case "$reopen_msg" in
  *"別の open PR:"*"${h}10"*) echo "reopen note listed self PR as other open PR: $reopen_msg" >&2; exit 1 ;;
esac
case "$(cat "$STUB_GH_LIST_ARGS_FILE")" in
  *'--search'*) echo "reopen gh pr list must not use --search (drops headRefName-only PRs): $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
  *'--limit 100'*) ;;
  *) echo "reopen gh pr list missing --limit 100: $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
esac
PASS=$((PASS + 2))

# 2. ACK（区間先頭）で黙る。プロセス環境の ACK は効かない。SKIP=issue-collision で黙る。--help は黙る。
allow_expected reopen-ack "FF_ISSUE_COLLISION_ACK=1 gh pr reopen 10"
FF_ISSUE_COLLISION_ACK=1 note_expected reopen-env-ack-ignored "gh pr reopen 10"
FF_DEV_TOOLKIT_SKIP=issue-collision allow_expected reopen-skip "gh pr reopen 10"
judge_allow reopen-help "gh pr reopen --help"

# 3. PR URL・#付き番号・-c コメント・-R repo・cd 先の作業ディレクトリ・前置リダイレクト・-- 経由ターゲット
judge_note reopen-url "gh pr reopen https://github.com/other/proj/pull/10 -c 'retry'"
case "$(cat "$STUB_GH_LIST_ARGS_FILE")" in
  *'--repo other/proj'*) ;;
  *) echo "reopen URL did not pass --repo to gh pr list: $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-hash-num "gh -R org/custom pr reopen '${h}10'"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  *'--repo org/custom -- 10'*) ;;
  *) echo "reopen -R / hash-num normalization failed: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-cd-wt "cd '$wt' && gh pr reopen 10"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  "PWD=${wt}"$'\t'*) ;;
  *) echo "reopen cd wt did not track view PWD: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
case "$(cat "$STUB_GH_LIST_ARGS_FILE")" in
  "PWD=${wt}"$'\t'*) ;;
  *) echo "reopen cd wt did not track list PWD: $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-redir "gh pr reopen 2>/dev/null 10"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  *' -- 10'*) ;;
  *) echo "reopen leading redirect misparsed target: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-dash-branch "gh pr reopen -- -dash-branch"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  *' -- -dash-branch'*) ;;
  *) echo "reopen -- target failed: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
PASS=$((PASS + 5))

# 4. コメントなし & 別 open PR なし / close 後コメントのみのケース
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:15,state:"CLOSED",closedAt:"2026-11-28T10:00:00Z",title:"clean",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[],comments:[]}')"
export STUB_GH_BODY='[]'
judge_note reopen-clean "gh pr reopen 15"
case "$JOUT" in
  *'最後の close コメント: なし'*'別の open PR: なし'*) ;;
  *) echo "reopen clean case mismatch: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:15,state:"CLOSED",closedAt:"2026-11-28T10:00:00Z",title:"after only",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[],comments:[{author:{login:"bob"},createdAt:"2026-11-28T10:05:00Z",body:"後追いコメント",isMinimized:false}]}')"
judge_note reopen-post-close-only "gh pr reopen 15"
case "$JOUT" in
  *'最後の close コメント: なし（close 後にコメントあり: @bob / 2026-11-28T10:05:00Z: 後追いコメント）'*) ;;
  *) echo "reopen post-close-only mismatch: $JOUT" >&2; exit 1 ;;
esac
PASS=$((PASS + 2))

# 5. 照会失敗・解析不能・打ち切りは「未確認」と出して黙って通さない
export STUB_GH_VIEW_RC=1
note_expected reopen-view-fail "gh pr reopen 10"
case "$(printf '%s' "$OUT" | jq -r '.systemMessage')" in
  *'未確認'*) ;;
  *) echo "reopen view fail missing 未確認: $OUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_RC=0
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:10,state:"CLOSED",title:"no comments key",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[]}')"
export STUB_GH_RC=1
judge_note reopen-list-fail-and-no-comments "gh pr reopen 10"
case "$JOUT" in
  *'最後の close コメント: 未確認'*'別の open PR: 未確認'*) ;;
  *) echo "reopen list fail / missing comments did not emit 未確認: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_BODY='{"number":10,"state":"CLOSED","title":"bad body","body":{},"headRefName":"feat/x","comments":[]}'
export STUB_GH_RC=0
export STUB_GH_BODY='[]'
judge_note reopen-bad-body-type "gh pr reopen 10"
case "$JOUT" in
  *'別の open PR: 未確認'*) ;;
  *) echo "reopen body:{} fell back instead of 未確認: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:10,state:"CLOSED",title:"ok",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[],comments:[{author:{login:"bob"},body:"別 PR に統合"}]}')"
export STUB_GH_BODY='[{}]'
judge_note reopen-bad-list-elem "gh pr reopen 10"
case "$JOUT" in
  *'別の open PR: 未確認'*) ;;
  *) echo "reopen [{}] list element fell back instead of 未確認: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_BODY="$(jq -nc '[range(100;200) | {number:.,title:"filler",body:"",headRefName:"chore/x",closingIssuesReferences:[]}]')"
judge_note reopen-list-truncated "gh pr reopen 10"
case "$JOUT" in
  *'別 PR に統合'*'未確認'*) ;;
  *) echo "reopen truncated list missing 未確認: $JOUT" >&2; exit 1 ;;
esac
judge_note reopen-unknown-cd 'cd "$1" && gh pr reopen 10'
case "$JOUT" in
  *'未確認'*) ;;
  *) echo "reopen unknown cd missing 未確認: $JOUT" >&2; exit 1 ;;
esac
PASS=$((PASS + 6))

# 6. reopen 変異検出: ff_ic_query_reopen を空にした写しでは reopen note が消えて検出できる
mkdir -p "$tmp/mut-reopen/hooks" "$tmp/mut-reopen/tests/lib"
cp "$TARGET" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-reopen/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/issue-collision-scan.sh" "$tmp/mut-reopen/tests/lib/"
mkdir -p "$tmp/mut-reopen/scripts/lib"
cp "$ROOT/scripts/lib/bounded-run.sh" "$tmp/mut-reopen/scripts/lib/"
printf '\nff_ic_query_reopen() { return 0; }\n' >> "$tmp/mut-reopen/tests/lib/issue-collision-scan.sh"
run "gh pr reopen 10" "$tmp/mut-reopen/hooks/guard-issue-collision.sh"
[ -z "$OUT" ] || { echo "reopen-drop mutation unexpectedly emitted output: $OUT" >&2; exit 1; }
unset STUB_GH_VIEW_RC STUB_GH_VIEW_BODY STUB_GH_VIEW_ARGS_FILE STUB_GH_LIST_ARGS_FILE
PASS=$((PASS + 1))
printf 'ok reopen checks and mutation detected\n'

echo "issue-collision: all $PASS checks passed"
REACHED_END=1
