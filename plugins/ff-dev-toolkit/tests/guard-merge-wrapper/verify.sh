#!/usr/bin/env bash
# リポジトリ宣言（.github/ff-merge-wrapper.json）またはユーザー台帳に基づき、
# 直接 gh pr merge / GitHub MCP merge_pull_request を実行前に止めてラッパー利用を案内する。
# gh は stub で、ネットワークへ出ない。
# 空振り検出: 隔離コピーへの変異（hooks.json Bash/MCP 登録削除・ff_merge_wrapper_judge allow 固定・404 二段判別 ff_mw_repo_readable 固定・stop-block.sh 削除）のいずれも陽性対照つきで検出する（2026-11-28 macOS / Bash 3.2 実測）。
# 空振り検出: 応答しない gh の代役が起動していない回・止まった代役が残った回は stall-* と bounded-run の「残らない」が赤、代役の起動が記録されない回は bounded-run の対照が赤、perl が無い・PATH を組めない回も赤（2026-12-25 macOS / Bash 3.2 実測。Issue `#3408`）。
# 変異検出: scripts/lib/bounded-run.sh への変異 11 種はどれも赤（同じ環境で実測）: 子だけを止めてグループを止めない・時間切れを rc 142 にしない・SIGKILL で
#   終わった回をすべて時間切れと数える・TERM を子へ回さない・timeout を -s KILL から -k 1 へ戻す・timeout の 137 を 142 へ寄せない・上限より前の 137 も
#   時間切れと数える・経過時間（SECONDS）の差で見分ける・fd 3 / fd 4 をコマンドへ渡す・手段が無いと上限なしで起動する。
#   guard-merge-closing-keyword.sh に perl を必須へ戻すのも赤。
#   直す前の形（perl の alarm の後に exec）では、timeout を外した PATH の stall-without-timeout が 9 秒かかって赤。
# 変異検出: GNU 版でない timeout の代役（uutils 0.10.0 で実測した形）を PATH に置いた回（Issue `#3438`）は、GNU 版かを見ない・探す名前を
#   timeout だけにする変異で赤（4 件・2 件）。直す前の実装は、Ubuntu 26.04 の実機で「上限を過ぎた回」の 4 件が赤（2026-12-28 実測）。
# 空振り検出: guard-issue-collision.sh の照会が応答しない回（collision-stall-cases.sh）は、代役が 1 度も起動していない回と、結果が 10 件そろわない回も赤にする。
# 変異検出: 直す前の guard-issue-collision.sh の判定（timeout だけ、または perl の alarm の後に exec、または上限なし）では、照会 5 種 × timeout の有無の
#   10 件が、どれも戻るまで 20 秒かかって赤になる（2026-12-25 macOS / Bash 3.2 実測。代役は SIGALRM と SIGTERM を無視する）。
# 空振り検出: gh を照会する残り 5 本のフック（hook-gh-stall-cases.sh。Issue `#3412`）は、代役が 1 度も起動していない回・代役か子が残った回・
#   結果が 20 件そろわない回も赤にする。
# 変異検出: 直す前の 5 本では 20 件がすべて赤（戻るまで 12〜37 秒。2026-12-25 macOS / Bash 3.2 実測。代役は SIGALRM と SIGTERM を無視する）。
#   直した後の 5 本への変異 15 種もすべて赤: 上限を外す（5 本）・全体の秒だけを外す（工数実績・自己アサイン・着手時の注意）・全体の秒を 80 にする・
#   通知を消す・REST の打ち切りの番号を落とす・先に見つけた未記入を忘れる・番号指定のマージの記録を落とす。
# 空振り検出: 集約入口が ASDD 無効時に子を起動せず空出力を返すと asdd-off-bash-runner-denies-other-repo が赤になる（macOS / Bash 3.2 実測）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$ROOT/hooks/guard-merge-wrapper.sh"
BASH_RUNNER="$ROOT/hooks/run-bash-hooks.sh"

# shellcheck source=../lib/adapter-env-isolation.sh
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
isolate_hook_env "FF_DEV_TOOLKIT_SKIP FF_MERGE_WRAPPER_ACK" "$TARGET"
unset FF_MERGE_WRAPPER_ACK GH_REPO GH_HOST

# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
# shellcheck source=../lib/github-mcp-fixture.sh
. "$SCRIPT_DIR/../lib/github-mcp-fixture.sh"
# shellcheck source=../../scripts/lib/wsl-notice.sh
. "$ROOT/scripts/lib/wsl-notice.sh"
# shellcheck source=../lib/stall-command.sh
. "$SCRIPT_DIR/../lib/stall-command.sh"

command -v jq >/dev/null || { echo 'jq required' >&2; exit 1; }
[ -s "$TARGET" ] || { echo 'hook missing' >&2; exit 1; }
[ -s "$ROOT/tests/lib/merge-wrapper-scan.sh" ] || { echo 'scan missing' >&2; exit 1; }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/mw-guard.XXXXXX")"
tmp="$(cd "$tmp" && pwd -P)"
outside="$tmp/outside"
mkdir -p "$outside" "$tmp/bin" "$tmp/state"

REACHED_END=0
cleanup() {
  local rc=$?
  chmod -R u+w "$tmp" 2>/dev/null || true
  rm -rf "$tmp"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then rc=1; fi
  exit "$rc"
}
trap cleanup EXIT

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'NG %s\n' "$1" >&2; }

export FF_DEV_TOOLKIT_STATE_DIR="$tmp/state"
export STUB_GH_CALLS_FILE="$tmp/gh-calls"
export STUB_GH_MODE_DIR="$tmp/gh-modes"
mkdir -p "$STUB_GH_MODE_DIR"

# ---- gh stub（HTTP ヘッダ付き -i 応答を模擬。CRLF / 200 / 404 / 500 / 遅延を制御）---------
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
if [ -n "${STUB_GH_CALLS_FILE:-}" ]; then
  printf '%s|%s|GH_REPO=%s|GH_HOST=%s|PROMPT=%s\n' \
    "$PWD" "$*" "${GH_REPO-unset}" "${GH_HOST-unset}" "${GH_PROMPT_DISABLED-unset}" >> "$STUB_GH_CALLS_FILE"
fi
if [ -n "${STUB_GH_SLEEP:-}" ]; then
  sleep "$STUB_GH_SLEEP"
fi
if [ -n "${STUB_GH_STALL:-}" ]; then exec "$STUB_GH_STALL" 9; fi
case "${1:-}" in
  api)
    shift
    host="github.com"
    endpoint=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        -i|--include) shift ;;
        --hostname) host="$2"; shift 2 ;;
        -H) shift 2 ;;
        *) endpoint="$1"; shift ;;
      esac
    done
    case "$endpoint" in
      repos/*/contents/.github/ff-merge-wrapper.json)
        slug="${endpoint#repos/}"
        slug="${slug%/contents/.github/ff-merge-wrapper.json}"
        kind="contents"
        ;;
      repos/*/*)
        slug="${endpoint#repos/}"
        kind="repo"
        ;;
      *)
        printf 'HTTP/2 404\r\nContent-Type: application/json\r\n\r\n{"message":"Not Found"}\n'
        exit 1
        ;;
    esac
    key="$(printf '%s__%s' "$host" "$slug" | tr '/' '_')"
    mode_file="${STUB_GH_MODE_DIR}/${key}.${kind}"
    if [ -f "$mode_file" ]; then
      mode_rc=0
      if [ -f "${mode_file}.rc" ]; then
        mode_rc="$(cat "${mode_file}.rc")"
      fi
      cat "$mode_file"
      exit "$mode_rc"
    fi
    # GHES リポジトリは --hostname ghe.example.com で来たときだけ 200 を返す
    if [ "$slug" = "ghes-org/guarded" ]; then
      if [ "$host" = "ghe.example.com" ]; then
        if [ "$kind" = contents ]; then
          printf 'HTTP/2 200\r\nContent-Type: application/vnd.github.raw+json\r\n\r\n'
          printf '%s\n' '{"version":1,"wrapper":"scripts/merge-pr.sh","worktree_required":true,"usage":"./scripts/merge-pr.sh","doc":"docs/PR.md"}'
          exit 0
        else
          printf 'HTTP/2 200\r\nContent-Type: application/json\r\n\r\n{"full_name":"ghes-org/guarded"}\n'
          exit 0
        fi
      else
        printf 'HTTP/2 404\r\nContent-Type: application/json\r\n\r\n{"message":"Not Found"}\n'
        exit 1
      fi
    fi
    case "${host}:${slug}" in
      github.com:acme/guarded|github.com:org/guarded)
        if [ "$kind" = contents ]; then
          printf 'HTTP/2 200\r\nContent-Type: application/vnd.github.raw+json\r\n\r\n'
          printf '%s\n' '{"version":1,"wrapper":"scripts/merge-pr.sh","worktree_required":true,"usage":"cd <PR worktree> && ./scripts/merge-pr.sh --command-file <file>","doc":"docs/05-operations/PR_REVIEW_WORKFLOW.md"}'
          exit 0
        else
          printf 'HTTP/2 200\r\nContent-Type: application/json\r\n\r\n{"full_name":"%s"}\n' "$slug"
          exit 0
        fi
        ;;
      github.com:acme/plain|github.com:org/plain)
        if [ "$kind" = contents ]; then
          printf 'HTTP/2 404\r\nContent-Type: application/json\r\n\r\n{"message":"Not Found"}\n'
          exit 1
        else
          printf 'HTTP/2 200\r\nContent-Type: application/json\r\n\r\n{"full_name":"%s"}\n' "$slug"
          exit 0
        fi
        ;;
      github.com:acme/private-unreadable)
        printf 'HTTP/2 404\r\nContent-Type: application/json\r\n\r\n{"message":"Not Found"}\n'
        exit 1
        ;;
      github.com:acme/server-error)
        printf 'HTTP/1.1 500 Internal Server Error\r\nContent-Type: application/json\r\n\r\n{"message":"boom"}\n'
        exit 1
        ;;
      *)
        printf 'HTTP/2 404\r\nContent-Type: application/json\r\n\r\n{"message":"Not Found"}\n'
        exit 1
        ;;
    esac
    ;;
esac
exit 1
EOF
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"

reset_state() {
  rm -rf "$FF_DEV_TOOLKIT_STATE_DIR" "$STUB_GH_CALLS_FILE"
  mkdir -p "$FF_DEV_TOOLKIT_STATE_DIR"
}

run_bash() { # <cmd> [<cwd>] [<hook> [<hook-arg>...]]
  local cmd="$1" cwd_arg="${2:-$outside}" hook="${3:-$TARGET}"
  RC=0
  OUT="$(jq -nc --arg c "$cmd" --arg d "$cwd_arg" \
    '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
    | (cd "$cwd_arg" && bash "$hook" "${@:4}") 2>"$tmp/stderr")" || RC=$?
  DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
  REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
  MESSAGE="$(printf '%s' "$OUT" | jq -r '.systemMessage // empty' 2>/dev/null || true)"
  CONTEXT="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null || true)"
}

assert_deny() { # <label> [<substr1>] [<substr2>] ...
  local label="$1" sub
  shift
  if [ "$RC" -ne 0 ] || [ "$DECISION" != "deny" ]; then
    bad "$label (expected deny rc=0, got rc=$RC decision=[$DECISION] out=[$OUT] err=[$(cat "$tmp/stderr" 2>/dev/null || true)])"
    return
  fi
  case "$REASON" in
    *"止めた層: ガード"*"止めた規則: merge-wrapper（tests/lib/merge-wrapper-scan.sh）"*"次の一手:"*) ;;
    *)
      bad "$label (missing stop-block 3 lines in reason=[$REASON])"
      return ;;
  esac
  for sub in "$@"; do
    case "$REASON" in
      *"$sub"*) ;;
      *)
        bad "$label (missing [$sub] in reason=[$REASON])"
        return ;;
    esac
  done
  ok "deny:$label"
}

assert_allow() { # <label>
  local label="$1"
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "allow:$label"
  else
    bad "$label (expected silent allow rc=0, got rc=$RC out=[$OUT] err=[$(cat "$tmp/stderr" 2>/dev/null || true)])"
  fi
}

assert_note() { # <label> [<substr1>] [<substr2>] ...
  local label="$1" sub
  shift
  if [ "$RC" -ne 0 ] || [ "$DECISION" = "deny" ] || [ -z "$MESSAGE" ] || [ -z "$CONTEXT" ]; then
    bad "$label (expected note rc=0 non-deny msg+ctx, got rc=$RC dec=[$DECISION] msg=[$MESSAGE] ctx=[$CONTEXT])"
    return
  fi
  for sub in "$@"; do
    case "$MESSAGE" in
      *"$sub"*) ;;
      *)
        bad "$label (missing [$sub] in msg=[$MESSAGE])"
        return ;;
    esac
  done
  ok "note:$label"
}

# ---- 1. 前置フィルタ（非対象コマンドは jq / gh を 0 回で終了）& 非実行文字列 --------------
# jq 呼び出しを検出するラッパを置いた専用 PATH で非対象コマンドが 0 fork を保つことを測る
mkdir -p "$tmp/trapbin"
cat > "$tmp/trapbin/jq" <<'EOF'
#!/bin/sh
echo "JQ_CALLED" >> "$JQ_TRAP_FILE"
exec "$@"
EOF
chmod +x "$tmp/trapbin/jq"
export JQ_TRAP_FILE="$tmp/jq-trap"

for safe_cmd in \
  'git status --short' \
  './scripts/merge-pr.sh --pr 3490 --squash --match-head-commit 0123456789abcdef0123456789abcdef01234567' \
  'bash scripts/merge-pr.sh --command-file /tmp/merge-3490.sh' \
  'gh pr view 123 --repo acme/guarded'; do
  rm -f "$JQ_TRAP_FILE" "$STUB_GH_CALLS_FILE"
  payload="$(jq -nc --arg c "$safe_cmd" --arg d "$outside" '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}')"
  RC=0
  OUT="$(printf '%s' "$payload" | PATH="$tmp/trapbin:$PATH" bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ ! -e "$JQ_TRAP_FILE" ] && [ ! -e "$STUB_GH_CALLS_FILE" ]; then
    ok "fast-filter:$safe_cmd"
  else
    bad "fast-filter:$safe_cmd rc=$RC out=[$OUT] jq=$([ -e "$JQ_TRAP_FILE" ] && echo yes || echo no) gh=$([ -e "$STUB_GH_CALLS_FILE" ] && echo yes || echo no)"
  fi
done

for non_exec_cmd in \
  'echo "gh pr merge --repo acme/guarded 1 --squash"' \
  '# gh pr merge --repo acme/guarded 1 --squash' \
  $'cat <<\'EOF\'\ngh pr merge --repo acme/guarded 1 --squash\nEOF' \
  'rg "gh pr merge" docs/' \
  'gh pr merge --help' \
  'gh pr merge -h' \
  'gh pr merge --repo acme/guarded 1 --disable-auto' \
  'gh pr merge --repo acme/guarded 1 --disable-auto=true' \
  'gh pr merge --repo acme/guarded 1 --disable-auto=1'; do
  reset_state
  run_bash "$non_exec_cmd"
  assert_allow "non-exec:$non_exec_cmd"
done

# --disable-auto=false は解除ではないため deny を維持する
reset_state
run_bash 'gh pr merge --repo acme/guarded 1 --disable-auto=false'
assert_deny "disable-auto-false-still-denies" "acme/guarded"

# JSON の \u エスケープで gh を隠しても前置フィルタをすり抜けない
reset_state
RC=0
OUT="$(printf '{"tool_name":"Bash","hook_event_name":"PreToolUse","tool_input":{"command":"\\u0067h pr merge --repo acme/guarded 100 --squash"},"cwd":"%s"}\n' "$outside" | bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
assert_deny "json-unicode-escape-gh" "scripts/merge-pr.sh"

# ---- 2. 基本の API 解決・キャッシュ・umask 077・オプション位置と正規化 --------------------
reset_state
run_bash 'gh pr merge --repo acme/guarded 101 --squash'
assert_deny "repo-flag" "scripts/merge-pr.sh" "参照元: github-api" "参照文書: docs/05-operations/PR_REVIEW_WORKFLOW.md"

# gh 呼び出し時に GH_REPO / GH_HOST が隔離され GH_PROMPT_DISABLED=1 が渡っていること
case "$(cat "$STUB_GH_CALLS_FILE" 2>/dev/null || true)" in
  *"|GH_REPO=unset|GH_HOST=unset|PROMPT=1"*) ok "gh-env-isolation" ;;
  *) bad "gh-env-isolation calls=[$(cat "$STUB_GH_CALLS_FILE" 2>/dev/null || true)]" ;;
esac

# POSIX ではキャッシュディレクトリ 700 / ファイル 600（umask 077）を確認
if ! ff_host_is_msys "${OSTYPE:-}"; then
  cdir="$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper"
  cfile="$cdir/github.com__acme__guarded.json"
  dmode="$(stat -c '%a' "$cdir" 2>/dev/null || stat -f '%Lp' "$cdir" 2>/dev/null || true)"
  fmode="$(stat -c '%a' "$cfile" 2>/dev/null || stat -f '%Lp' "$cfile" 2>/dev/null || true)"
  if [ "$dmode" = "700" ] && [ "$fmode" = "600" ]; then
    ok "cache-umask-077:dir=700,file=600"
  else
    bad "cache-umask-077 dmode=[$dmode] fmode=[$fmode]"
  fi
fi

# キャッシュファイル内の host/slug 不一致（a__b/c vs a/b__c 衝突）は無視される
cat > "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__guarded.json" <<'EOF'
{"checked_at":9999999999,"host":"github.com","slug":"other/repo","status":"none"}
EOF
rm -f "$STUB_GH_CALLS_FILE"
run_bash 'gh pr merge --repo acme/guarded 1011 --squash'
assert_deny "cache-slug-collision-rejected" "scripts/merge-pr.sh" "参照元: github-api"

# 2 回目はキャッシュヒットで gh を呼ばない（0 回）
rm -f "$STUB_GH_CALLS_FILE"
run_bash 'gh pr merge -R acme/guarded 102 --merge'
assert_deny "cache-hit-short-R" "scripts/merge-pr.sh" "参照元: cache"
if [ ! -s "$STUB_GH_CALLS_FILE" ]; then ok "cache-hit:0-gh-calls"; else bad "cache-hit called gh: $(cat "$STUB_GH_CALLS_FILE")"; fi

# 非標準フラグ位置・引用付き値・短縮フラグ結合・URL・後勝ち・大文字小文字正規化（Review Focus 5）
reset_state
run_bash 'gh --repo HTTPS://github.com/Acme/Guarded.GIT pr merge 103 --squash'
assert_deny "global-repo-url-uppercase" "acme/guarded"

reset_state
run_bash 'gh pr -Racme/guarded merge 104 --squash'
assert_deny "between-pr-and-merge-short-R" "scripts/merge-pr.sh"

reset_state
run_bash 'gh pr merge --repo="acme/guarded" 1041 --squash'
assert_deny "quoted-repo-eq" "acme/guarded"

reset_state
run_bash "gh pr merge -R'acme/guarded' 1042 --squash"
assert_deny "quoted-short-R" "acme/guarded"

reset_state
run_bash 'gh pr merge -sR acme/guarded 1043'
assert_deny "short-flag-bundled-sR" "acme/guarded"

reset_state
run_bash 'gh pr merge -sdR"acme/guarded" 1044'
assert_deny "short-flag-bundled-quoted-sdR" "acme/guarded"

reset_state
run_bash 'gh pr merge -sb --help --repo acme/guarded 1045'
assert_deny "short-flag-sb-consumes-help" "acme/guarded"

reset_state
run_bash 'gh pr merge https://github.com/Acme/Guarded/pull/105 --squash'
assert_deny "positional-pr-url" "scripts/merge-pr.sh"

# gh CLI 準拠: PR URL と --repo が両方ある場合は実効マージ先の PR URL が --repo より優先される
reset_state
run_bash 'gh pr merge https://github.com/acme/guarded/pull/1051 --repo acme/plain --squash'
assert_deny "pr-url-beats-repo-flag" "acme/guarded"

reset_state
run_bash 'gh pr merge 106 --repo acme/plain --repo acme/guarded --squash'
assert_deny "last-repo-wins" "acme/guarded"

reset_state
run_bash 'GH_REPO="acme/guarded" gh pr merge 107 --squash'
assert_deny "inline-quoted-GH_REPO" "acme/guarded"

reset_state
run_bash 'export GH_REPO="acme/guarded" && gh pr merge 108 --squash'
assert_deny "exported-quoted-GH_REPO" "acme/guarded"

reset_state
run_bash 'GH_REPO=acme/guarded; export GH_REPO; gh pr merge 1081 --squash'
assert_deny "two-step-export-GH_REPO" "acme/guarded"

reset_state
run_bash 'env -C /tmp FOO=1 command timeout 5 bash -c -- "gh pr merge --repo=acme/guarded 109 --squash"'
assert_deny "wrapped-env-C-timeout-bash-c-ddash" "acme/guarded"

reset_state
run_bash 'bash +e -c "gh pr merge --repo acme/guarded 1091 --squash"'
assert_deny "bash-plus-e-c" "acme/guarded"

reset_state
run_bash 'GH_REPO=acme/guarded bash -c "gh pr merge 1092 --squash"'
assert_deny "outer-inline-GH_REPO-into-bash-c" "acme/guarded"

reset_state
run_bash 'while gh pr merge --repo acme/guarded 1093 --squash; do break; done'
assert_deny "while-keyword-gh-pr-merge" "acme/guarded"

reset_state
run_bash '\gh pr merge --repo acme/guarded 1094 --squash'
assert_deny "backslash-gh-alias-bypass" "acme/guarded"

# GHES ホスト対応と --hostname 伝播・環境隔離の明示検証
reset_state
run_bash 'GH_REPO=acme/plain GH_HOST=wrong.example.com gh pr merge --hostname="ghe.example.com" --repo ghes-org/guarded 11 --squash'
assert_deny "ghes-hostname-quoted" "ghes-org/guarded" "ghe.example.com"
case "$(cat "$STUB_GH_CALLS_FILE" 2>/dev/null || true)" in
  *"--hostname ghe.example.com"*"|GH_REPO=unset|GH_HOST=unset|PROMPT=1"*) ok "ghes-hostname-propagated-and-env-isolated" ;;
  *) bad "ghes-hostname-propagated calls=[$(cat "$STUB_GH_CALLS_FILE" 2>/dev/null || true)]" ;;
esac

reset_state
run_bash 'gh pr merge --repo https://ghe.example.com/ghes-org/guarded 12 --squash'
assert_deny "ghes-url" "ghes-org/guarded" "ghe.example.com"

# 宣言の無い通常リポジトリは 404 → GET /repos 200 → none キャッシュで通る
reset_state
run_bash 'gh pr merge --repo acme/plain 201 --squash'
assert_allow "plain-repo-first"
rm -f "$STUB_GH_CALLS_FILE"
run_bash 'gh pr merge --repo acme/plain 202 --squash'
assert_allow "plain-repo-cached"
if [ ! -s "$STUB_GH_CALLS_FILE" ]; then ok "plain-cache-hit:0-gh-calls"; else bad "plain-cache-hit called gh"; fi

# ---- 3. 複数区間（safe + guarded / ACK + un-ACKed / サブシェル隔離）＆ L4 解除（Review Focus 1）
reset_state
run_bash 'gh pr merge 1 --repo acme/plain --squash && gh pr merge 2 --repo acme/guarded --squash'
assert_deny "multi-segment-plain-then-guarded" "acme/guarded"

reset_state
run_bash 'FF_MERGE_WRAPPER_ACK=1 gh pr merge 1 --repo acme/guarded --squash && gh pr merge 2 --repo acme/guarded --squash'
assert_deny "multi-segment-acked-then-unacked" "acme/guarded"

reset_state
run_bash 'FF_MERGE_WRAPPER_ACK=1 gh pr merge 1 --repo acme/guarded --squash'
assert_allow "segment-prefix-ack"

# サブシェル・bash -c 内の export GH_REPO=acme/plain は外側の保護リポジトリへ漏れない
reset_state
run_bash 'export GH_REPO=acme/guarded; (export GH_REPO=acme/plain); gh pr merge 3 --squash'
assert_deny "subshell-export-does-not-leak" "acme/guarded"

reset_state
run_bash 'export GH_REPO=acme/guarded; bash -c "export GH_REPO=acme/plain"; gh pr merge 4 --squash'
assert_deny "bash-c-export-does-not-leak" "acme/guarded"

# export 済み GH_REPO への単独再代入は子プロセスへ渡るため追跡する / || 分岐の export や一時前置代入は上書きしない
reset_state
run_bash 'export GH_REPO=acme/plain; GH_REPO=acme/guarded; gh pr merge 41 --squash'
assert_deny "exported-GH_REPO-plain-reassign" "acme/guarded"

reset_state
run_bash 'export GH_REPO=acme/guarded; true || export GH_REPO=acme/plain; gh pr merge 42 --squash'
assert_deny "conditional-or-export-does-not-override" "acme/guarded"

reset_state
run_bash 'export GH_REPO=acme/guarded; GH_REPO=acme/plain echo hi; gh pr merge 43 --squash'
assert_deny "inline-assign-for-other-cmd-does-not-override" "acme/guarded"

# Bash 経路ではプロセス環境の FF_MERGE_WRAPPER_ACK=1 を無視して deny
reset_state
RC=0
OUT="$(jq -nc --arg c 'gh pr merge 1 --repo acme/guarded --squash' --arg d "$outside" \
  '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
  | FF_MERGE_WRAPPER_ACK=1 bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
assert_deny "bash-ignores-process-env-ack" "acme/guarded"

# FF_DEV_TOOLKIT_SKIP=merge-wrapper は全体無効化
reset_state
RC=0
OUT="$(jq -nc --arg c 'gh pr merge 1 --repo acme/guarded --squash' --arg d "$outside" \
  '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
  | FF_DEV_TOOLKIT_SKIP=merge-wrapper bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
assert_allow "skip-l4"

# 未解決変数・コマンド置換内の gh pr merge・4 回上限は note で通知（無音 allow にしない）
reset_state
run_bash 'gh pr merge --repo "$UNKNOWN_REPO" 11 --squash'
assert_note "unresolved-repo-var-note" "未解決変数"

reset_state
run_bash 'out=$(gh pr merge --repo acme/guarded 12 --squash)'
assert_note "cmdsubst-gh-pr-merge-note" "コマンド置換"

reset_state
run_bash 'gh pr merge --repo acme/u1 1; gh pr merge --repo acme/u2 2; gh pr merge --repo acme/u3 3'
assert_note "four-call-cap-note" "上限（4 回）"

# ---- 4. 段 1（ユーザーローカル台帳）-----------------------------------------------------
reset_state
cat > "$FF_DEV_TOOLKIT_STATE_DIR/merge-wrappers.json" <<'EOF'
{"version":1,"repos":{"acme/local-only":{"version":1,"wrapper":"tools/custom-merge.sh","worktree_required":false,"doc":"docs/MERGE.md","reason":"カスタム検証が必要"}}}
EOF
run_bash 'gh pr merge --repo acme/local-only 55 --squash'
assert_deny "user-registry-offline" "tools/custom-merge.sh" "参照元: user-registry" "参照文書: docs/MERGE.md" "理由: カスタム検証が必要"
if [ ! -s "$STUB_GH_CALLS_FILE" ]; then ok "user-registry:0-gh-calls"; else bad "user-registry called gh"; fi
# usage 省略・doc ありでフィールドずれせず、worktree_required: false で worktree 移動文が出ないこと
case "$REASON" in
  *"使い方: docs/MERGE.md"*) bad "empty-usage-shifted-doc" ;;
  *) ok "empty-usage-preserves-doc-and-source" ;;
esac
case "$REASON" in
  *"次の一手: tools/custom-merge.sh 経由でマージを実行する"*) ok "worktree-false-next-step" ;;
  *) bad "worktree-false-next-step reason=[$REASON]" ;;
esac

# ---- 5. 段 2（ローカル checkout の origin/HEAD read-only 高速経路）----------------------
reset_state
local_repo="$tmp/local-repo"
ff_git_fixture_init "$local_repo" >/dev/null
git -C "$local_repo" remote add origin "git@github.com:acme/offline-repo.git"
mkdir -p "$local_repo/.github"
printf '%s\n' '{"version":1,"wrapper":"scripts/merge-pr.sh","worktree_required":true,"doc":"docs/W.md"}' \
  > "$local_repo/.github/ff-merge-wrapper.json"
git -C "$local_repo" add .github/ff-merge-wrapper.json
git -C "$local_repo" commit -q -m "add wrapper policy"
git -C "$local_repo" update-ref refs/remotes/origin/develop HEAD
git -C "$local_repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop

# PR ブランチで作業ツリーの宣言を消しても origin/HEAD が効いてオフライン deny され、キャッシュには書かない
git -C "$local_repo" switch -q -c feature/remove-file
rm -f "$local_repo/.github/ff-merge-wrapper.json"
rm -f "$STUB_GH_CALLS_FILE"
run_bash 'gh pr merge 77 --squash' "$local_repo"
assert_deny "local-origin-head-ssh-ignores-working-tree-delete" "scripts/merge-pr.sh" "参照元: origin-head" "参照文書: docs/W.md"
if [ ! -s "$STUB_GH_CALLS_FILE" ]; then ok "local-origin-head:0-gh-calls"; else bad "local-origin-head called gh"; fi
if [ ! -e "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__offline-repo.json" ]; then
  ok "local-origin-head:read-only-no-cache-write"
else
  bad "local-origin-head wrote cache file"
fi

# GH_REPO= や env -u GH_REPO で環境変数を解除すると cwd の origin/HEAD が効く
reset_state
run_bash 'export GH_REPO=acme/plain && GH_REPO= gh pr merge 771 --squash' "$local_repo"
assert_deny "inline-empty-GH_REPO-falls-back-to-cwd" "scripts/merge-pr.sh" "参照元: origin-head"

reset_state
run_bash 'export GH_REPO=acme/plain && env -u GH_REPO gh pr merge 772 --squash' "$local_repo"
assert_deny "env-u-GH_REPO-falls-back-to-cwd" "scripts/merge-pr.sh" "参照元: origin-head"

# 先行区間の none キャッシュより後続区間のローカル origin/HEAD が優先される
reset_state
mkdir -p "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper"
now_ts="$(date +%s)"
printf '{"checked_at":%s,"host":"github.com","slug":"acme/offline-repo","status":"none"}\n' "$now_ts" \
  > "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__offline-repo.json"
run_bash "gh pr merge --repo acme/offline-repo 773 --squash; cd '$local_repo' && gh pr merge 774 --squash" "$outside"
assert_deny "origin-head-beats-prior-segment-none-memo" "scripts/merge-pr.sh" "参照元: origin-head"

# bash -c 内部の cd も追跡して origin/HEAD で deny される
reset_state
run_bash "bash -c \"cd '$local_repo' && gh pr merge 775 --squash\"" "$outside"
assert_deny "bash-c-inner-cd-resolves-origin-head" "scripts/merge-pr.sh" "参照元: origin-head"

# 逆に origin/HEAD に宣言が無く PR ブランチの作業ツリーや同名ローカルブランチ refs/heads/origin/HEAD にだけ置いた場合は採用しない
pr_only_repo="$tmp/pr-only-repo"
ff_git_fixture_init "$pr_only_repo" >/dev/null
git -C "$pr_only_repo" remote add origin "https://github.com/acme/plain.git"
printf 'hello\n' > "$pr_only_repo/README.md"
git -C "$pr_only_repo" add README.md
git -C "$pr_only_repo" commit -q -m "init"
git -C "$pr_only_repo" update-ref refs/remotes/origin/main HEAD
git -C "$pr_only_repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
# 同名ローカルブランチ origin/HEAD に宣言を仕込んでも完全修飾 refs/remotes/origin/HEAD は影響されない
git -C "$pr_only_repo" switch -q -c origin/HEAD
mkdir -p "$pr_only_repo/.github"
printf '%s\n' '{"version":1,"wrapper":"scripts/evil.sh"}' > "$pr_only_repo/.github/ff-merge-wrapper.json"
git -C "$pr_only_repo" add .github/ff-merge-wrapper.json
git -C "$pr_only_repo" commit -q -m "local branch named origin/HEAD"
git -C "$pr_only_repo" switch -q -c feature/pr-only
reset_state
run_bash 'gh pr merge 88 --squash' "$pr_only_repo"
assert_allow "pr-working-tree-and-local-origin-head-branch-ignored"

# gh repo set-default（remote.upstream.gh-resolved=base）がある fork では upstream と refs/remotes/upstream/HEAD を使う
fork_repo="$tmp/fork-repo"
ff_git_fixture_init "$fork_repo" >/dev/null
git -C "$fork_repo" remote add origin "https://github.com/acme/plain.git"
git -C "$fork_repo" remote add upstream "https://github.com/acme/upstream-guarded.git"
git -C "$fork_repo" config remote.origin.gh-resolved other
git -C "$fork_repo" config remote.upstream.gh-resolved base
mkdir -p "$fork_repo/.github"
printf '%s\n' '{"version":1,"wrapper":"scripts/upstream-merge.sh","worktree_required":true}' > "$fork_repo/.github/ff-merge-wrapper.json"
git -C "$fork_repo" add .github/ff-merge-wrapper.json
git -C "$fork_repo" commit -q -m "upstream wrapper"
git -C "$fork_repo" update-ref refs/remotes/upstream/main HEAD
git -C "$fork_repo" symbolic-ref refs/remotes/upstream/HEAD refs/remotes/upstream/main
reset_state
run_bash 'gh pr merge 89 --squash' "$fork_repo"
assert_deny "gh-resolved-base-uses-upstream" "scripts/upstream-merge.sh" "参照元: origin-head"

# 先行 cd による対象リポジトリ解決
reset_state
run_bash "cd '$local_repo' && gh pr merge 78 --squash" "$outside"
assert_deny "preceding-cd-resolves-local-origin-head" "scripts/merge-pr.sh"

# ---- 6. 404 二段判別 & stale_policy 保持 & 500/タイムアウト ------------------------------
reset_state
run_bash 'gh pr merge --repo acme/private-unreadable 301 --squash'
assert_note "private-unreadable-404-emits-note" "acme/private-unreadable"
if [ ! -e "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__private-unreadable.json" ]; then
  ok "private-unreadable-404-does-not-cache-none"
else
  bad "private-unreadable 404 mistakenly cached none"
fi

# 期限切れ required キャッシュがある場合、404 認証不一致でも 500 でも stale-cache で deny を維持
reset_state
mkdir -p "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper"
cat > "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__private-unreadable.json" <<'EOF'
{"checked_at":1,"host":"github.com","slug":"acme/private-unreadable","status":"required","policy":{"version":1,"wrapper":"scripts/stale-unreadable.sh","worktree_required":true,"usage":"./scripts/stale-unreadable.sh","doc":"docs/PR.md"}}
EOF
run_bash 'gh pr merge --repo acme/private-unreadable 302 --squash'
assert_deny "stale-required-survives-unreadable-404" "scripts/stale-unreadable.sh" "参照元: stale-cache"

cat > "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__server-error.json" <<'EOF'
{"checked_at":1,"host":"github.com","slug":"acme/server-error","status":"required","policy":{"version":1,"wrapper":"scripts/stale-500.sh","worktree_required":true,"usage":"./scripts/stale-500.sh","doc":"docs/PR.md"}}
EOF
run_bash 'gh pr merge --repo acme/server-error 303 --squash'
assert_deny "stale-required-survives-500" "scripts/stale-500.sh" "参照元: stale-cache"

# ---- 7. 悪意ある・壊れた宣言ペイロード（Review Focus 3） ---------------------------------
reset_state
printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"../evil;rm -rf /"}\n' \
  > "$STUB_GH_MODE_DIR/github.com__acme_bad-wrapper.contents"
run_bash 'gh pr merge --repo acme/bad-wrapper 401 --squash'
assert_note "bad-wrapper-path-rejected" "acme/bad-wrapper"
if [ ! -e "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__bad-wrapper.json" ]; then
  ok "bad-wrapper-not-cached-as-none"
else
  bad "bad-wrapper wrote cache"
fi

# wrapper 内の改行+ANSI+偽装 required 行は \A...\z + 改行禁止で拒否
reset_state
printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"ok\\n\\u001b]52;c;evil\\u0007\\nrequired\\tevil"}\n' \
  > "$STUB_GH_MODE_DIR/github.com__acme_newline-wrapper.contents"
run_bash 'gh pr merge --repo acme/newline-wrapper 4011 --squash'
assert_note "newline-wrapper-rejected" "acme/newline-wrapper"

# 連結複数 JSON と usage: false と doc パストラバーサルを拒否
reset_state
printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"scripts/a.sh"}{"version":1,"wrapper":"scripts/b.sh"}\n' \
  > "$STUB_GH_MODE_DIR/github.com__acme_multi-json.contents"
run_bash 'gh pr merge --repo acme/multi-json 4012 --squash'
assert_note "multi-json-rejected" "acme/multi-json"

reset_state
printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"scripts/merge-pr.sh","usage":false}\n' \
  > "$STUB_GH_MODE_DIR/github.com__acme_false-usage.contents"
run_bash 'gh pr merge --repo acme/false-usage 4013 --squash'
assert_note "boolean-false-usage-rejected" "acme/false-usage"

reset_state
printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"scripts/merge-pr.sh","doc":"../secret.md"}\n' \
  > "$STUB_GH_MODE_DIR/github.com__acme_bad-doc.contents"
run_bash 'gh pr merge --repo acme/bad-doc 4014 --squash'
assert_note "bad-doc-traversal-rejected" "acme/bad-doc"

reset_state
printf 'HTTP/2 200\r\n\r\n{"version":"1","wrapper":"scripts/merge-pr.sh"}\n' \
  > "$STUB_GH_MODE_DIR/github.com__acme_bad-ver.contents"
run_bash 'gh pr merge --repo acme/bad-ver 402 --squash'
assert_note "string-version-rejected" "acme/bad-ver"

# ANSI/改行/タブ除去後に通常テキストが欠落せず "使い方: line1 red line2" となること
reset_state
printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"scripts/merge-pr.sh","usage":"line1\\n\\u001b[31mred\\u001b[0m\\tline2","doc":"docs/GUIDE.md"}\n' \
  > "$STUB_GH_MODE_DIR/github.com__acme_ansi-usage.contents"
run_bash 'gh pr merge --repo acme/ansi-usage 403 --squash'
assert_deny "ansi-newline-usage-sanitized" "scripts/merge-pr.sh" "使い方: line1 red line2" "参照文書: docs/GUIDE.md" "参照元: github-api"
case "$REASON" in
  *$'\033'*) bad "ANSI escape leaked into reason" ;;
  *) ok "ansi-escape-stripped" ;;
esac

# ---- 8. symlink / 書き込み不可キャッシュ境界 / バイト長上限 / タイムアウト（Review Focus 4）
reset_state
ln -s /etc/hosts "$FF_DEV_TOOLKIT_STATE_DIR/merge-wrappers.json"
run_bash 'gh pr merge --repo acme/guarded 501 --squash'
assert_deny "symlink-user-registry-ignored-falls-through-to-api" "scripts/merge-pr.sh" "symlink"

reset_state
mkdir -p "$FF_DEV_TOOLKIT_STATE_DIR/cache"
mkdir -p "$tmp/symlink-target"
ln -s "$tmp/symlink-target" "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper"
run_bash 'gh pr merge --repo acme/guarded 502 --squash'
assert_deny "symlink-cache-dir-not-followed-still-denies" "scripts/merge-pr.sh"
if [ -z "$(ls -A "$tmp/symlink-target")" ]; then
  ok "symlink-cache-dir-not-written"
else
  bad "wrote through symlink cache dir"
fi

# キャッシュ親ディレクトリが通常ファイルでブロックされていても API deny を返す
reset_state
touch "$FF_DEV_TOOLKIT_STATE_DIR/cache"
run_bash 'gh pr merge --repo acme/guarded 503 --squash'
assert_deny "blocked-cache-parent-still-denies" "scripts/merge-pr.sh"

# 4096 B 超過の宣言ペイロード（ASCII と UTF-8 マルチバイトの両方）を拒否し none キャッシュを書かない
reset_state
{
  printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"scripts/merge-pr.sh","usage":"'
  awk 'BEGIN{for(i=0;i<4100;i++) printf "A"}'
  printf '"}\n'
} > "$STUB_GH_MODE_DIR/github.com__acme_oversize.contents"
run_bash 'gh pr merge --repo acme/oversize 504 --squash'
assert_note "oversize-ascii-payload-rejected" "acme/oversize"
if [ ! -e "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__oversize.json" ]; then
  ok "oversize-not-cached-as-none"
else
  bad "oversize payload wrote cache"
fi

reset_state
{
  printf 'HTTP/2 200\r\n\r\n{"version":1,"wrapper":"scripts/merge-pr.sh","usage":"'
  awk 'BEGIN{for(i=0;i<1400;i++) printf "あ"}'
  printf '"}\n'
} > "$STUB_GH_MODE_DIR/github.com__acme_oversize-utf8.contents"
run_bash 'gh pr merge --repo acme/oversize-utf8 5041 --squash'
assert_note "oversize-utf8-payload-rejected" "acme/oversize-utf8"

# タイムアウト境界（STUB_GH_SLEEP=5 で POSIX 2s / MSYS 3s 上限を確実に超過）
reset_state
RC=0
OUT="$(jq -nc --arg c 'gh pr merge --repo acme/guarded 505 --squash' --arg d "$outside" \
  '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
  | STUB_GH_SLEEP=5 bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
MESSAGE="$(printf '%s' "$OUT" | jq -r '.systemMessage // empty' 2>/dev/null || true)"
CONTEXT="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null || true)"
assert_note "timeout-uncached-emits-note" "acme/guarded" "上限を超えた"

# stale キャッシュは live stub と別の wrapper 名にして、live 200 へ落ちた偽陽性を防ぐ
reset_state
mkdir -p "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper"
cat > "$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__guarded.json" <<'EOF'
{"checked_at":1,"host":"github.com","slug":"acme/guarded","status":"required","policy":{"version":1,"wrapper":"scripts/stale-timeout.sh","worktree_required":true,"usage":"./scripts/stale-timeout.sh","doc":"docs/PR.md"}}
EOF
RC=0
OUT="$(jq -nc --arg c 'gh pr merge --repo acme/guarded 506 --squash' --arg d "$outside" \
  '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
  | STUB_GH_SLEEP=5 bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
assert_deny "timeout-stale-required-keeps-deny" "scripts/stale-timeout.sh" "参照元: stale-cache" "上限を超えた"

# SIGALRM でも SIGTERM でも終わらない gh（本物の gh は SIGALRM で終わらない。Issue `#3408`）。timeout / gtimeout の
# 有無のどちらでも、上限（POSIX 2 秒 / MSYS 3 秒）+ 余裕の内に戻り、gh もその子も残さない
ff_stall_write "$tmp/stall" || bad "stall-stub"
stall_case() { # <ラベル> <PATH>
  local started=$SECONDS gone=0
  reset_state
  RC=0
  : > "$tmp/stall-pids"
  OUT="$(jq -nc --arg c 'gh pr merge --repo acme/guarded 507 --squash' --arg d "$outside" \
    '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
    | PATH="$2" STUB_GH_STALL="$tmp/stall" STALL_PIDS="$tmp/stall-pids" bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
  DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
  MESSAGE="$(printf '%s' "$OUT" | jq -r '.systemMessage // empty' 2>/dev/null || true)"
  CONTEXT="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null || true)"
  if [ $((SECONDS - started)) -lt 7 ]; then ok "$1-returns-in-time"; else bad "$1-returns-in-time took $((SECONDS - started))s"; fi
  assert_note "$1-emits-note" "acme/guarded" "上限を超えた"
  ff_stall_gone "$tmp/stall-pids" || gone=$?
  if [ "$gone" -eq 0 ]; then ok "$1-leaves-no-process"; else bad "$1-leaves-no-process rc=$gone"; fi
}
stall_case stall-default-path "$PATH"
if NOTMO_PATH="$(ff_path_without "$tmp/no-timeout" timeout gtimeout gnutimeout gh)"; then
  stall_case stall-without-timeout "$tmp/bin:$NOTMO_PATH"
else
  bad "stall-without-timeout: timeout を外した PATH を作れない"
fi

# shellcheck source=collision-stall-cases.sh
. "$SCRIPT_DIR/collision-stall-cases.sh"

# shellcheck source=hook-gh-stall-cases.sh
. "$SCRIPT_DIR/hook-gh-stall-cases.sh"

# shellcheck source=bounded-run-cases.sh
. "$SCRIPT_DIR/bounded-run-cases.sh"

# ---- 9. GitHub MCP 経路（merge_pull_request）--------------------------------------------
# CLI の GH_HOST が別ホストを向いていても GitHub MCP は既定 github.com を照会して deny する
reset_state
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme","repo":"guarded","pullNumber":601}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "GH_HOST=ghe.example.com" "PATH=$PATH"
assert_deny "mcp-github-denies-guarded-ignoring-cli-GH_HOST" "scripts/merge-pr.sh" "環境変数 FF_MERGE_WRAPPER_ACK=1"

# pullNumber が空文字・記号付き・false でも有効な owner/repo は deny される
reset_state
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme","repo":"guarded","pullNumber":""}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "PATH=$PATH"
assert_deny "mcp-empty-pullNumber-still-denies" "scripts/merge-pr.sh"

reset_state
ff_mcp_run "$TARGET" mcp__plugin_github_github__merge_pull_request '{"owner":"acme","repo":"guarded","pullNumber":false}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "PATH=$PATH"
assert_deny "mcp-plugin-false-pullNumber-still-denies" "scripts/merge-pr.sh"

reset_state
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme","repo":"plain","pullNumber":603}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "PATH=$PATH"
assert_allow "mcp-allows-plain"

reset_state
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme","repo":"guarded","pullNumber":604}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "FF_MERGE_WRAPPER_ACK=1" "PATH=$PATH"
ff_mcp_assert_message "mcp-env-ack-notifies" "FF_MERGE_WRAPPER_ACK=1"

reset_state
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme","repo":"guarded","pullNumber":6041}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "FF_DEV_TOOLKIT_SKIP=merge-wrapper" "PATH=$PATH"
assert_allow "mcp-skip-l4"

reset_state
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme","repo":"private-unreadable","pullNumber":605}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "PATH=$PATH"
ff_mcp_assert_message "mcp-private-unreadable-404-notifies" "acme/private-unreadable"

reset_state
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme"}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "PATH=$PATH"
ff_mcp_assert_message "mcp-missing-repo-notifies" "owner / repo"

reset_state
NOGH_PATH="$(ff_path_without_gh "$tmp/nogh" jq awk)"
ff_mcp_run "$TARGET" mcp__github__merge_pull_request '{"owner":"acme","repo":"guarded","pullNumber":606}' "FF_DEV_TOOLKIT_STATE_DIR=$FF_DEV_TOOLKIT_STATE_DIR" "PATH=$NOGH_PATH"
ff_mcp_assert_message "mcp-missing-gh-notifies" "gh"

# ---- 10. stdin drain & ASDD gate --------------------------------------------------------
# shellcheck source=../lib/asdd-gate-drain.sh
. "$SCRIPT_DIR/../lib/asdd-gate-drain.sh"
big="$(ff_asdd_big_payload "$(jq -nc --arg c 'git status' --arg d "$outside" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}')")"
ff_asdd_drain_probe "$TARGET" "$big" "$tmp" FF_DEV_TOOLKIT_SKIP=merge-wrapper
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ] && ok "drain:skip" || bad "drain:skip"
ff_asdd_fixture "$tmp/asdd-off" false
ff_asdd_gate_rc "$ROOT" "$tmp/asdd-off" hooks
[ "$FF_ASDD_GATE_RC" -eq 3 ] && ok "asdd-off-rc3" || bad "asdd-off-rc3"
ff_asdd_drain_probe "$TARGET" "$big" "$tmp/asdd-off"
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ] && ok "drain:asdd-off" || bad "drain:asdd-off"

# 呼び出し元 Project A の ASDD features.hooks=false は別リポジトリ B の宣言を止めない（Project A 自身は免除）
asdd_proj_a="$tmp/asdd-proj-a"
ff_git_fixture_init "$asdd_proj_a" >/dev/null
git -C "$asdd_proj_a" remote add origin "https://github.com/acme/project-a.git"
mkdir -p "$asdd_proj_a/.github"
printf '%s\n' '{"version":1,"wrapper":"scripts/self-merge.sh"}' > "$asdd_proj_a/.github/ff-merge-wrapper.json"
git -C "$asdd_proj_a" add .github/ff-merge-wrapper.json
git -C "$asdd_proj_a" commit -q -m "proj-a wrapper"
git -C "$asdd_proj_a" update-ref refs/remotes/origin/main HEAD
git -C "$asdd_proj_a" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
ff_asdd_fixture "$asdd_proj_a" false

reset_state
RC=0
OUT="$(cd "$asdd_proj_a" && jq -nc --arg c 'gh pr merge 901 --squash' --arg d "$asdd_proj_a" \
  '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' | bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
assert_allow "asdd-off-allows-same-project"

reset_state
RC=0
OUT="$(cd "$asdd_proj_a" && jq -nc --arg c 'gh pr merge --repo acme/guarded 902 --squash' --arg d "$asdd_proj_a" \
  '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' | bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
assert_deny "asdd-off-still-denies-other-repo-bash" "scripts/merge-pr.sh"

# 実際の集約入口を通し、ローカル専用の子を起動した場合は exit 2 で検出する。
local_only_hook="$tmp/local-only.sh"
printf '%s\n' 'exit 2' > "$local_only_hook"

reset_state
run_bash 'gh pr merge --repo acme/guarded 902 --squash' "$asdd_proj_a" "$BASH_RUNNER" "$local_only_hook" "$TARGET"
assert_deny "asdd-off-bash-runner-denies-other-repo" "scripts/merge-pr.sh"

reset_state
run_bash 'gh pr merge 901 --squash' "$asdd_proj_a" "$BASH_RUNNER" "$local_only_hook" "$TARGET"
assert_allow "asdd-off-bash-runner-allows-same-repo-and-skips-local-hook"

ff_asdd_fixture "$asdd_proj_a" true
reset_state
run_bash 'gh pr merge 901 --squash' "$asdd_proj_a" "$BASH_RUNNER" "$TARGET"
assert_deny "asdd-on-bash-runner-checks-same-repo" "scripts/self-merge.sh"
run_bash 'git status' "$asdd_proj_a" "$BASH_RUNNER" "$local_only_hook" "$TARGET"
[ "$RC" -eq 2 ] && ok "asdd-on-bash-runner-invokes-local-hook" || bad "asdd-on-bash-runner-invokes-local-hook rc=$RC"
ff_asdd_fixture "$asdd_proj_a" false

reset_state
RC=0
OUT="$(cd "$asdd_proj_a" && jq -nc --arg d "$asdd_proj_a" \
  '{tool_name:"mcp__github__merge_pull_request",hook_event_name:"PreToolUse",tool_input:{owner:"acme",repo:"guarded",pullNumber:903},cwd:$d}' \
  | bash "$TARGET" 2>"$tmp/stderr")" || RC=$?
DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
assert_deny "asdd-off-still-denies-other-repo-mcp" "scripts/merge-pr.sh"

# ---- 11. Antigravity & Grok hook-shim 展開実実行疎通 ------------------------------------
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-merge-wrapper.sh"))' "$ROOT/hooks/hooks.json" >/dev/null 2>&1; then
  ok "hooks.json:bash-registered"
  while IFS= read -r mline; do
    case "$mline" in
      OK\ *) ok "mcp-matcher:${mline#OK }" ;;
      SKIP\ *) echo "  ○ skip: MCP matcher: ${mline#SKIP }" ;;
      NG\ *) bad "mcp-matcher:${mline#NG }" ;;
      *) bad "mcp-matcher:unexpected:$mline" ;;
    esac
  done < <(ff_github_mcp_matcher_check "$ROOT/hooks/hooks.json" "guard-merge-wrapper.sh" merge_pull_request)

  # Antigravity sync-hooks が生成した実コマンドを抽出して deny / allow 対照を実行
  reset_state
  bash "$ROOT/scripts/antigravity/sync-hooks.sh" --plugin-root "$ROOT" --out "$tmp/agy-hooks.json" >/dev/null
  agy_cmd="$(jq -r '."ff-dev-toolkit".PreToolUse[] | select(.matcher == "run_command") | .hooks[] | select(.command | contains("guard-merge-wrapper.sh")) | .command' "$tmp/agy-hooks.json" | head -n 1)"
  [ -n "$agy_cmd" ] && ok "agy-sync:run_command" || bad "agy-sync:run_command"
  jq -e '."ff-dev-toolkit".PreToolUse[] | select(.matcher | contains("merge_pull_request")) | .hooks[] | select(.command | contains("guard-merge-wrapper.sh"))' "$tmp/agy-hooks.json" >/dev/null \
    && ok "agy-sync:mcp" || bad "agy-sync:mcp"

  agy_deny="$(jq -nc --arg c 'gh pr merge --repo acme/guarded 701 --squash' --arg d "$asdd_proj_a" \
    '{conversationId:"conv-mw",workspacePaths:[$d],cwd:$d,toolCall:{name:"run_command",args:{CommandLine:$c,WaitMsBeforeAsync:5000}}}' \
    | (cd "$asdd_proj_a" && bash -c "$agy_cmd"))"
  if printf '%s' "$agy_deny" | jq -e '.decision == "deny" and ((.reason // "") | contains("scripts/merge-pr.sh") and contains("止めた層: ガード"))' >/dev/null 2>&1; then
    ok "agy-generated-cmd:run_command-deny"
  else
    bad "agy-generated-cmd:run_command-deny out=[$agy_deny]"
  fi

  agy_allow="$(jq -nc --arg c 'gh pr merge --repo acme/plain 702 --squash' --arg d "$outside" \
    '{conversationId:"conv-mw",workspacePaths:[$d],cwd:$d,toolCall:{name:"run_command",args:{CommandLine:$c,WaitMsBeforeAsync:5000}}}' \
    | bash -c "$agy_cmd")"
  if printf '%s' "$agy_allow" | jq -e '.decision == "allow"' >/dev/null 2>&1; then
    ok "agy-generated-cmd:run_command-allow"
  else
    bad "agy-generated-cmd:run_command-allow out=[$agy_allow]"
  fi

  # Grok sync-hooks 展開確認（Bash + MCP）と grok/hook-shim.sh 経由の run_terminal_command deny
  reset_state
  bash "$ROOT/scripts/grok/sync-hooks.sh" --plugin-root "$ROOT" --out "$tmp/grok-hooks.json" >/dev/null
  jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-merge-wrapper.sh"))' "$tmp/grok-hooks.json" >/dev/null \
    && ok "grok-sync:bash" || bad "grok-sync:bash"
  jq -e '.hooks.PreToolUse[] | select(.matcher | contains("merge_pull_request")) | .hooks[] | select(.command | contains("guard-merge-wrapper.sh"))' "$tmp/grok-hooks.json" >/dev/null \
    && ok "grok-sync:mcp" || bad "grok-sync:mcp"
  grok_cmd="$(jq -er '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-merge-wrapper.sh")) | .command' "$tmp/grok-hooks.json")"
  grok_out="$(jq -nc --arg c 'gh pr merge --repo acme/guarded 703 --squash' --arg d "$asdd_proj_a" \
    '{tool_name:"run_terminal_command",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
    | (cd "$asdd_proj_a" && CLAUDE_PLUGIN_ROOT="$ROOT" bash -c "$grok_cmd"))"
  if printf '%s' "$grok_out" | jq -e '.hookSpecificOutput.permissionDecision == "deny" and (.hookSpecificOutput.permissionDecisionReason | contains("scripts/merge-pr.sh"))' >/dev/null 2>&1; then
    ok "grok-shim:run_terminal_command-deny"
  else
    bad "grok-shim:run_terminal_command-deny out=[$grok_out]"
  fi
else
  bad "hooks.json:guard-merge-wrapper.sh not registered"
fi

# ---- 12. 空振り検出（隔離コピーへの変異＋陽性対照）--------------------------------------
# 1a) hooks.json Bash から guard-merge-wrapper.sh を外す変異
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[].command) |= gsub("[^ ]*guard-merge-wrapper.sh[^ ]*"; "")' \
  "$ROOT/hooks/hooks.json" > "$tmp/mut-hooks-bash.json"
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-merge-wrapper.sh"))' \
  "$tmp/mut-hooks-bash.json" >/dev/null 2>&1; then
  bad "mut:hooks-json-bash-removal survived"
else
  ok "mut:hooks-json-bash-removal detected"
fi

# 1b) hooks.json MCP から guard-merge-wrapper.sh を外す変異
jq '(.hooks.PreToolUse[] | select(.matcher | contains("merge_pull_request")) | .hooks) |= map(select(.command | contains("guard-merge-wrapper.sh") | not))' \
  "$ROOT/hooks/hooks.json" > "$tmp/mut-hooks-mcp.json"
mut_mcp_out="$(ff_github_mcp_matcher_check "$tmp/mut-hooks-mcp.json" "guard-merge-wrapper.sh" merge_pull_request)"
case "$mut_mcp_out" in
  *"NG "*) ok "mut:hooks-json-mcp-removal detected" ;;
  *) bad "mut:hooks-json-mcp-removal survived out=[$mut_mcp_out]" ;;
esac

# 2) ff_merge_wrapper_judge を allow 固定にする変異（陽性対照→変異後 silent allow を確認）
mkdir -p "$tmp/mut-allow/hooks" "$tmp/mut-allow/tests/lib" "$tmp/mut-allow/scripts/lib"
cp "$ROOT/hooks/guard-merge-wrapper.sh" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-allow/hooks/"
cp "$ROOT/tests/lib/"*.sh "$tmp/mut-allow/tests/lib/"
cp "$ROOT/scripts/lib/l4-declarations.sh" "$ROOT/scripts/lib/l4-declarations.tsv" \
   "$ROOT/scripts/lib/stop-block.sh" "$ROOT/scripts/lib/wsl-notice.sh" "$ROOT/scripts/lib/bounded-run.sh" "$tmp/mut-allow/scripts/lib/"
reset_state
run_bash 'gh pr merge --repo acme/guarded 800 --squash' "$outside" "$tmp/mut-allow/hooks/guard-merge-wrapper.sh"
assert_deny "mut-allow:positive-control" "scripts/merge-pr.sh"
printf '\nff_merge_wrapper_judge() { printf "allow\\n"; }\n' >> "$tmp/mut-allow/tests/lib/merge-wrapper-scan.sh"
reset_state
run_bash 'gh pr merge --repo acme/guarded 801 --squash' "$outside" "$tmp/mut-allow/hooks/guard-merge-wrapper.sh"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "mut:judge-allow-fixed breaks deny to silent allow (detected)"
else
  bad "mut:judge-allow-fixed unexpected rc=$RC out=[$OUT]"
fi

# 3) 404 二段判別（ff_mw_repo_readable）を常に readable 固定にする変異（陽性対照→none キャッシュ＋無音を確認）
mkdir -p "$tmp/mut-404/hooks" "$tmp/mut-404/tests/lib" "$tmp/mut-404/scripts/lib"
cp "$ROOT/hooks/guard-merge-wrapper.sh" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-404/hooks/"
cp "$ROOT/tests/lib/"*.sh "$tmp/mut-404/tests/lib/"
cp "$ROOT/scripts/lib/l4-declarations.sh" "$ROOT/scripts/lib/l4-declarations.tsv" \
   "$ROOT/scripts/lib/stop-block.sh" "$ROOT/scripts/lib/wsl-notice.sh" "$ROOT/scripts/lib/bounded-run.sh" "$tmp/mut-404/scripts/lib/"
reset_state
run_bash 'gh pr merge --repo acme/private-unreadable 8011 --squash' "$outside" "$tmp/mut-404/hooks/guard-merge-wrapper.sh"
assert_note "mut-404:positive-control" "acme/private-unreadable"
printf '\nff_mw_repo_readable() { return 0; }\n' >> "$tmp/mut-404/tests/lib/merge-wrapper-scan.sh"
reset_state
run_bash 'gh pr merge --repo acme/private-unreadable 802 --squash' "$outside" "$tmp/mut-404/hooks/guard-merge-wrapper.sh"
cfile_404="$FF_DEV_TOOLKIT_STATE_DIR/cache/merge-wrapper/github.com__acme__private-unreadable.json"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ -f "$cfile_404" ] && jq -e '.status == "none"' "$cfile_404" >/dev/null 2>&1; then
  ok "mut:skip-404-disambiguation caches none and loses note (detected)"
else
  bad "mut:skip-404-disambiguation unexpected rc=$RC out=[$OUT] cache=$(cat "$cfile_404" 2>/dev/null || echo missing)"
fi

# 4) stop-block.sh 不在時は stop-block-unavailable の厳密 3 行で deny（素通ししない）
mkdir -p "$tmp/mut-nostop/hooks" "$tmp/mut-nostop/tests/lib" "$tmp/mut-nostop/scripts/lib"
cp "$ROOT/hooks/guard-merge-wrapper.sh" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-nostop/hooks/"
cp "$ROOT/tests/lib/"*.sh "$tmp/mut-nostop/tests/lib/"
cp "$ROOT/scripts/lib/l4-declarations.sh" "$ROOT/scripts/lib/l4-declarations.tsv" \
   "$ROOT/scripts/lib/wsl-notice.sh" "$ROOT/scripts/lib/bounded-run.sh" "$tmp/mut-nostop/scripts/lib/"
reset_state
run_bash 'gh pr merge --repo acme/guarded 803 --squash' "$outside" "$tmp/mut-nostop/hooks/guard-merge-wrapper.sh"
case "$REASON" in
  *"止めた層: ガード"*"止めた規則: stop-block-unavailable（scripts/lib/stop-block.sh）"*"元の規則: merge-wrapper"*"次の一手: ff-dev-toolkit を更新・再インストールして scripts/lib/stop-block.sh を復旧する")
    if [ "$RC" -eq 0 ] && [ "$DECISION" = "deny" ]; then
      ok "stop-block-unavailable:fallback-deny-3lines"
    else
      bad "stop-block-unavailable:fallback-deny-3lines rc=$RC dec=$DECISION"
    fi
    ;;
  *) bad "stop-block-unavailable:fallback-deny-3lines rc=$RC dec=$DECISION reason=[$REASON]" ;;
esac

if [ "$FAIL" -ne 0 ]; then
  echo "guard-merge-wrapper: $PASS passed, $FAIL failed" >&2
  exit 1
fi
echo "guard-merge-wrapper: all $PASS checks passed"
REACHED_END=1
