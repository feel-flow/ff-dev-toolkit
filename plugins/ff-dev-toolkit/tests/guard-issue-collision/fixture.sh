# shellcheck shell=bash
# Issue の重複確認で使う git・gh の代役と、判定を呼ぶ共通の準備。
command -v jq >/dev/null || { echo 'jq required' >&2; exit 1; }
command -v git >/dev/null || { echo 'git required' >&2; exit 1; }
[ -s "$TARGET" ] || { echo 'hook missing' >&2; exit 1; }
[ -s "$ROOT/tests/lib/issue-collision-scan.sh" ] || { echo 'scan missing' >&2; exit 1; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ic-guard.XXXXXX")"
# TMPDIR が / で終わると mktemp の結果に // が入り、gh 側の作業ディレクトリ（正規化済み）との比較が食い違う
tmp="$(cd "$tmp" && pwd)"
repo="$tmp/repo"
wt="$tmp/wt"
mkdir -p "$wt"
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
