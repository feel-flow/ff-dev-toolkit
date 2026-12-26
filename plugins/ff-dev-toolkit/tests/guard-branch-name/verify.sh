#!/usr/bin/env bash
#
# PreToolUse（Bash）ブランチ命名規約ガード（hooks/guard-branch-name.sh、Issue `#3166`）の単体・回帰テスト。
#
# 検証内容:
#   1. 違反系（既定規約）: switch -c/-C/--create/--force-create/--orphan・checkout -b/-B/--orphan・
#      worktree add -b/-B・branch -m/-M/--move/-c/-C/--copy、# 欠落、Issue 番号欠落、ラッパー、
#      git -C、bash -c、同一呼び出し内変数展開の deny と案内文（許可形式・git branch -m・
#      PR 作成後の新ブランチ出し直し・修正候補・ACK/SKIP・stop-block 3 行）
#   2. 正当系（既定規約）: 標準ブランチ・release/*・知見ブランチ（chore/ace-from-* 等・knowledge/*）・
#      ホスト自動生成（codex/claude/grok）・保護/origin HEAD ブランチ・作成フラグなし切替・削除・
#      --help/-h・文字列/コメント/heredoc・未解決変数・非 Bash ツール
#   3. git push 検査: 規約外ブランチからの push ブロック、refspec 先ブランチ判定（push-refspec 案内）、
#      削除 push・タグ push（--tags 単独 / tag <name> / refs/tags/* / ローカルタグ）・dry-run の非誤検知、
#      --all/--branches/--mirror・--set-upstream/--force-with-lease・--git-dir/--work-tree・未解決 -C、
#      同一呼び出し内の改名後 push 許可、サブシェル・&&/||/! 制御フローでの仮想ブランチ追跡
#   4. リポジトリ宣言ファイル（.github/ff-branch-name.json）: allow_patterns 上書き（hint 省略時フォールバック）・
#      deny_patterns 優先・protected_branches 上書き・include_default_exemptions=false・
#      origin/HEAD 優先（worktree 改ざん耐性・origin/HEAD 不正時の worktree 非フォールバック）・
#      worktree フォールバック・不正 JSON / 不正スキーマ / 未知キー / 連結 JSON / 不正正規表現 /
#      .github symlink / 4096 B 超過の fail-open note
#   5. ACK / SKIP / ASDD / stdin drain: 区間先頭 ACK・env ACK・bash -c 引き継ぎ ACK・プロセス環境 ACK 無効・
#      別区間 ACK 無効・FF_DEV_TOOLKIT_SKIP=branch-name・ASDD features.hooks=false（gate rc=3 裏取り）・
#      破損 .asdd/config.json の fail-open note・早期終了 3 経路の 64 KiB 超 stdin drain
#   6. ホスト登録・同期疎通: hooks.json / hooks.codex.json 実実行・Antigravity sync-hooks 実実行・Grok sync-hooks 実実行
#   7. 隔離変異テスト＋陽性対照
#
# 空振り検出: 隔離コピーへの 4 独立変異（(1) hooks.json から guard-branch-name.sh を除去 /
#   (2) ff_branch_name_judge を allow 固定に改変（陽性対照 deny → 変異後 silent allow）/
#   (3) stop-block.sh 不在で stop-block-unavailable 3 行 deny（素通ししない）/
#   (4) 宣言ファイル不正時の fail-open note が無音 allow に壊れないこと）を毎回実測する（2026-12-05 macOS 実測）。
# 空振り検出: 早抜けの条件を直す前の形（worktrees でも抜けない）へ戻した写しでは、読み取りだけのコマンドが判定へ進んで赤（Issue `#3421`。毎回写しで確かめる）。直す前のコードへこの検査を当てた回も、読み取りだけのコマンドが判定へ進んで赤（2026-12-26 macOS 実測）。

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$ROOT/hooks/guard-branch-name.sh"
BASH_RUNNER="$ROOT/hooks/run-bash-hooks.sh"

# shellcheck source=../lib/adapter-env-isolation.sh
. "$ROOT/tests/lib/adapter-env-isolation.sh"
isolate_hook_env "FF_BRANCH_NAME_ACK" "$TARGET"

# shellcheck source=../lib/git-fixture.sh
. "$ROOT/tests/lib/git-fixture.sh"

# shellcheck source=../lib/asdd-gate-drain.sh
. "$ROOT/tests/lib/asdd-gate-drain.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "✗ guard-branch-name: jq が見つかりません（検証不能のため赤）" >&2
  exit 1
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/guard-branch-name.XXXXXX")"
tmp="$(cd "$tmp" && pwd -P)"
FF_REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$tmp"
  if [ "$rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ guard-branch-name: 最後まで到達しませんでした" >&2
    exit 1
  fi
  exit "$rc"
}
trap cleanup EXIT

PASS=0
FAIL=0
ok()  { printf '  ✓ %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  ✗ %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }

OUT=""
ERR=""
RC=0
DECISION=""
REASON=""
SYSMSG=""
ADDCTX=""

run_bash() { # <cmd> <cwd> [<hook_path> ...]
  local cmd="$1" cwd="$2" hook="${3:-$TARGET}" payload
  shift 2
  [ "$#" -eq 0 ] && set -- "$hook"
  payload="$(jq -nc --arg c "$cmd" --arg d "$cwd" \
    '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:$c}}')"
  RC=0
  OUT="$(cd "$cwd" && printf '%s' "$payload" | bash "$@" 2>"$tmp/stderr")" || RC=$?
  ERR="$(cat "$tmp/stderr" 2>/dev/null || true)"
  DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
  REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
  SYSMSG="$(printf '%s' "$OUT" | jq -r '.systemMessage // empty' 2>/dev/null || true)"
  ADDCTX="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null || true)"
}

assert_allow() { # <label>
  if [ "$RC" -eq 0 ] && [ -z "$DECISION" ] && [ -z "$SYSMSG" ]; then
    ok "$1"
  else
    bad "$1 (rc=$RC decision=[$DECISION] sysmsg=[$SYSMSG] err=[$ERR])"
  fi
}

assert_deny() { # <label> [<substr1> [<substr2> ...]]
  local label="$1" sub miss=""
  shift
  if [ "$RC" -ne 0 ] || [ "$DECISION" != "deny" ] || [ -z "$REASON" ]; then
    bad "$label (expected deny, got rc=$RC decision=[$DECISION] out=[$OUT] err=[$ERR])"
    return 0
  fi
  for sub in "$@"; do
    case "$REASON" in
      *"$sub"*) ;;
      *) miss="${miss} [${sub}]" ;;
    esac
  done
  if [ -z "$miss" ]; then
    ok "$label"
  else
    bad "$label (missing:${miss} in reason=[$REASON])"
  fi
}

assert_note() { # <label> [<substr>]
  local label="$1" sub="${2-}"
  if [ "$RC" -ne 0 ] || [ -n "$DECISION" ] || [ -z "$SYSMSG" ] || [ -z "$ADDCTX" ]; then
    bad "$label (expected note, got rc=$RC decision=[$DECISION] sys=[$SYSMSG] ctx=[$ADDCTX])"
    return 0
  fi
  if [ -n "$sub" ]; then
    case "$SYSMSG" in
      *"$sub"*) ok "$label" ;;
      *) bad "$label (missing [$sub] in sys=[$SYSMSG])" ;;
    esac
  else
    ok "$label"
  fi
}

# 基準リポジトリ（bare origin + develop 既定ブランチ）を準備
make_repo() { # <dir> [<default_branch>]
  local dir="$1" def="${2:-develop}" bare="${1}.bare"
  mkdir -p "$bare"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git init --bare -q "$bare"
  ff_git_fixture_init "$dir"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$dir" checkout -q -b "$def"
  printf 'init\n' > "$dir/README.md"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$dir" add README.md
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$dir" -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -q --no-verify -m "init"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$dir" remote add origin "$bare"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$dir" push -q -u origin "$def"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$bare" symbolic-ref HEAD "refs/heads/${def}"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$dir" symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/${def}"
}

BASE_REPO="$tmp/base-repo"
make_repo "$BASE_REPO" "develop"

echo "== 1. 違反系（既定ブランチ命名規約） =="

run_bash "git switch -c feat/#123-add-login" "$BASE_REPO"
assert_deny "switch-c-feat-prefix" \
  "feat/#123-add-login" \
  "feature/#123-add-login" \
  "git branch -m" \
  "PR 作成後にブランチを改名すると PR が自動で閉じる" \
  "FF_BRANCH_NAME_ACK=1" \
  "FF_DEV_TOOLKIT_SKIP=branch-name" \
  "止めた層: ガード" \
  "止めた規則: branch-name（tests/lib/branch-name-scan.sh）" \
  "次の一手: "

run_bash "git switch -C refactor/#123-cleanup" "$BASE_REPO"
assert_deny "switch-C-refactor-prefix" "refactor/#123-cleanup"

run_bash "git switch --create feat/#123-x" "$BASE_REPO"
assert_deny "switch-create-long" "feat/#123-x"

run_bash "git switch --create=feat/#123-eq" "$BASE_REPO"
assert_deny "switch-create-eq" "feat/#123-eq"

run_bash "git switch --force-create=wip/#99-test" "$BASE_REPO"
assert_deny "switch-force-create-eq" "wip/#99-test"

run_bash "git switch --orphan feat/#5-orphan" "$BASE_REPO"
assert_deny "switch-orphan" "feat/#5-orphan"

run_bash "git switch -cfeat/#7-attached" "$BASE_REPO"
assert_deny "switch-short-attached" "feat/#7-attached"

run_bash "git switch -dc feat/#8-combined" "$BASE_REPO"
assert_deny "switch-short-combined" "feat/#8-combined"

run_bash "git checkout -b feat/#123-co" "$BASE_REPO"
assert_deny "checkout-b-feat" "feat/#123-co"

run_bash "git checkout -B refactor/#123-co" "$BASE_REPO"
assert_deny "checkout-B-refactor" "refactor/#123-co"

run_bash "git checkout --orphan feat/#123-orphan" "$BASE_REPO"
assert_deny "checkout-orphan" "feat/#123-orphan"

run_bash "git checkout -fb feat/#123-comb" "$BASE_REPO"
assert_deny "checkout-short-combined" "feat/#123-comb"

run_bash "git worktree add -b feat/#123-wt ../wt-1" "$BASE_REPO"
assert_deny "worktree-add-b" "feat/#123-wt"

run_bash "git worktree add -B refactor/#123-wt ../wt-2" "$BASE_REPO"
assert_deny "worktree-add-B" "refactor/#123-wt"

run_bash "git worktree add -bfeat/#123-wt ../wt-3" "$BASE_REPO"
assert_deny "worktree-add-b-attached" "feat/#123-wt"

run_bash "git branch -m feat/#123-ren" "$BASE_REPO"
assert_deny "branch-m-single" "feat/#123-ren"

run_bash "git branch -M feature/#123-old refactor/#123-ren" "$BASE_REPO"
assert_deny "branch-M-two-args" "refactor/#123-ren"

run_bash "git branch --move feat/#123-mv" "$BASE_REPO"
assert_deny "branch-move-long" "feat/#123-mv"

run_bash "git branch -c feat/#123-cp" "$BASE_REPO"
assert_deny "branch-copy" "feat/#123-cp"

run_bash "git branch -C feat/#123-cp2" "$BASE_REPO"
assert_deny "branch-copy-force" "feat/#123-cp2"

run_bash "git branch --copy feature/#123-old feat/#123-cp3" "$BASE_REPO"
assert_deny "branch-copy-long-two-args" "feat/#123-cp3"

run_bash "git branch --force --move develop feat/#123-bad" "$BASE_REPO"
assert_deny "branch-force-move-long-opts" "feat/#123-bad"

run_bash "git switch --recurse-submodules -c feat/#123-rsub" "$BASE_REPO"
assert_deny "switch-valueless-recurse-submodules" "feat/#123-rsub"

run_bash "git checkout --recurse-submodules -b feat/#123-rsub-co" "$BASE_REPO"
assert_deny "checkout-valueless-recurse-submodules" "feat/#123-rsub-co"

run_bash "git branch --abbrev -m feat/#123-abbr" "$BASE_REPO"
assert_deny "branch-valueless-abbrev" "feat/#123-abbr"

run_bash "sudo -n git switch -c 'feat/#1-sudo'" "$BASE_REPO"
assert_deny "sudo-n-valueless-wrapper" "feat/#1-sudo"

run_bash "command -p git switch -c 'feat/#1-cmdp'" "$BASE_REPO"
assert_deny "command-p-wrapper" "feat/#1-cmdp"

run_bash "git push -o -h origin 'feat/#1-opt-h'" "$BASE_REPO"
assert_deny "push-option-value-minus-h-not-help" "feat/#1-opt-h"

run_bash "git switch -c feature/123-missing-hash" "$BASE_REPO"
assert_deny "missing-hash-suggests-fixed" "feature/123-missing-hash" "feature/#123-missing-hash"

run_bash "git switch -c feat/123-x" "$BASE_REPO"
assert_deny "feat-missing-hash-suggests-feature-hash" "feat/123-x" "feature/#123-x"

run_bash "git switch -c bugfix/#55-fix" "$BASE_REPO"
assert_deny "bugfix-suggests-fix" "bugfix/#55-fix" "fix/#55-fix"

run_bash "git switch -c feature/no-issue-num" "$BASE_REPO"
assert_deny "missing-issue-number" "feature/no-issue-num"

run_bash "env FOO=1 command git -C '$BASE_REPO' switch -c feat/#12-wrap" "$tmp"
assert_deny "wrapper-and-git-C" "feat/#12-wrap"

run_bash "bash -c 'git switch -c feat/#13-nested'" "$BASE_REPO"
assert_deny "nested-bash-c" "feat/#13-nested"

# shellcheck disable=SC2016
run_bash 'BR="feat/#14-var"; git switch -c "$BR"' "$BASE_REPO"
assert_deny "same-call-var-expansion" "feat/#14-var"

echo "== 2. 正当系（既定規約・誤検知ゼロ） =="

for good_br in \
  "feature/#123-add-login" \
  "fix/#42-bug" \
  "hotfix/#9-urgent" \
  "chore/#10-deps" \
  "docs/#5-readme" \
  "test/#7-unit" \
  "feature/#123" \
  "release/1.2.0" \
  "chore/ace-from-pr-3000" \
  "chore/retro-from-20261205" \
  "chore/ace-refine-20261205" \
  "chore/ace-domain-ace-100-1" \
  "knowledge/staging" \
  "knowledge/flush-20261205" \
  "codex/274-x" \
  "claude/issue-245-x" \
  "grok/123-task" \
  "main" \
  "master" \
  "develop"; do
  run_bash "git switch -c '${good_br}'" "$BASE_REPO"
  assert_allow "allow-default:${good_br}"
done

# 固有既定ブランチ（trunk）の許可
TRUNK_REPO="$tmp/trunk-repo"
make_repo "$TRUNK_REPO" "trunk"
run_bash "git push origin trunk" "$TRUNK_REPO"
assert_allow "allow-custom-origin-head:trunk"

# 非対象 git 操作・削除・--help / -h・文字列/コメント/heredoc・未解決変数
# shellcheck disable=SC2016
for benign_cmd in \
  "git switch develop" \
  "git switch feat/#123-existing" \
  "git checkout feat/#123-existing" \
  "git checkout -- README.md" \
  "git worktree add --detach ../wt-det" \
  "git branch -d feat/#123-bad" \
  "git branch -D feat/#123-bad" \
  "git branch -a" \
  "git branch --show-current" \
  "git switch -c feat/#1-x --help" \
  "git checkout -b feat/#1-x -h" \
  "git worktree add -b feat/#1-x --help" \
  "git branch -m feat/#1-x --help" \
  "git push --help" \
  "git --help" \
  "echo 'git switch -c feat/#1-x'" \
  "# git switch -c feat/#1-x" \
  $'cat <<EOF\ngit switch -c feat/#1-x\nEOF' \
  'git switch -c "$UNKNOWN_DYNAMIC_BRANCH"' \
  "git status" \
  "true"; do
  run_bash "$benign_cmd" "$BASE_REPO"
  assert_allow "benign:${benign_cmd%%$'\n'*}"
done

# 非 Bash ツールは無視
non_bash_rc=0
non_bash_out="$(printf '%s' '{"hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"git switch -c feat/#1-x"}}' | bash "$TARGET" 2>/dev/null)" || non_bash_rc=$?
if [ "$non_bash_rc" -eq 0 ] && [ -z "$non_bash_out" ]; then ok "non-bash-tool-ignored"; else bad "non-bash-tool-ignored rc=$non_bash_rc out=[$non_bash_out]"; fi

echo "== 3. git push の検査とエッジケース =="

BAD_BR_REPO="$tmp/bad-branch-repo"
make_repo "$BAD_BR_REPO" "develop"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$BAD_BR_REPO" checkout -q -b "feat/#999-bad"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$BAD_BR_REPO" tag "v1.0.0"

run_bash "git push" "$BAD_BR_REPO"
assert_deny "push-on-bad-branch-bare" "feat/#999-bad" "git branch -m" "PR 作成後にブランチを改名すると PR が自動で閉じる"

run_bash "git push -u origin" "$BAD_BR_REPO"
assert_deny "push-on-bad-branch-with-remote" "feat/#999-bad"

run_bash "git push origin HEAD" "$BAD_BR_REPO"
assert_deny "push-on-bad-branch-HEAD" "feat/#999-bad"

run_bash "git -C '$BAD_BR_REPO' push" "$BASE_REPO"
assert_deny "push-bad-branch-via-git-C" "feat/#999-bad"

# 規約外ブランチ上でも、リモート先 refspec が規約内なら許可
run_bash "git push origin HEAD:feature/#999-good" "$BAD_BR_REPO"
assert_allow "push-bad-local-to-good-remote-refspec"

# 規約内ブランチ上でも、リモート先 refspec が規約外ならブロック
GOOD_BR_REPO="$tmp/good-branch-repo"
make_repo "$GOOD_BR_REPO" "develop"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$GOOD_BR_REPO" checkout -q -b "feature/#999-good"

run_bash "git push origin HEAD:feat/#999-bad" "$GOOD_BR_REPO"
assert_deny "push-good-local-to-bad-remote-refspec" "feat/#999-bad" "refspec"
case "$REASON" in
  *"git branch -m 'feature/#999-bad'"*) bad "push-refspec-should-not-suggest-local-rename" ;;
  *) ok "push-refspec-guidance-no-local-rename" ;;
esac

run_bash "git push -u origin feature/#999-good" "$GOOD_BR_REPO"
assert_allow "push-good-branch"

run_bash "git push --set-upstream origin feature/#999-good" "$GOOD_BR_REPO"
assert_allow "push-set-upstream-long-good"

run_bash "git push --force-with-lease origin" "$GOOD_BR_REPO"
assert_allow "push-force-with-lease-good"

run_bash "git push --force-with-lease origin" "$BAD_BR_REPO"
assert_deny "push-force-with-lease-bad" "feat/#999-bad"

run_bash "git push --repo=origin origin" "$GOOD_BR_REPO"
assert_allow "push-repo-eq-good"

# 削除 push・タグ push・dry-run は必ず許可（ただし --tags + 明示ブランチ refspec は検査する）
run_bash "git push origin --delete feat/#999-bad" "$BAD_BR_REPO"
assert_allow "push-delete-long"

run_bash "git push -d origin feat/#999-bad" "$BAD_BR_REPO"
assert_allow "push-delete-short"

run_bash "git push origin :feat/#999-bad" "$BAD_BR_REPO"
assert_allow "push-delete-colon-refspec"

run_bash "git push --tags" "$BAD_BR_REPO"
assert_allow "push-tags-flag"

run_bash "git push --tags origin HEAD:refs/heads/feat/#456-bad" "$BAD_BR_REPO"
assert_deny "push-tags-with-explicit-bad-refspec" "feat/#456-bad"

run_bash "git push origin tag v1.0.0" "$BAD_BR_REPO"
assert_allow "push-tag-keyword"

run_bash "git push origin v1.0.0:v1.0.0" "$BAD_BR_REPO"
assert_allow "push-local-tag-colon-refspec"

run_bash "git push origin refs/tags/v1.0.0" "$BAD_BR_REPO"
assert_allow "push-refs-tags"

run_bash "git push origin v1.0.0" "$BAD_BR_REPO"
assert_allow "push-local-tag-only"

run_bash "git push -n" "$BAD_BR_REPO"
assert_allow "push-dry-run-short"

run_bash "git push --dry-run" "$BAD_BR_REPO"
assert_allow "push-dry-run-long"

# --all / --branches / --mirror は現在ブランチが develop でも規約外ローカルブランチがあれば deny
ALL_PUSH_REPO="$tmp/all-push-repo"
make_repo "$ALL_PUSH_REPO" "develop"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$ALL_PUSH_REPO" branch "feat/#888-bad"
run_bash "git push --all origin" "$ALL_PUSH_REPO"
assert_deny "push-all-detects-bad-local-branch" "feat/#888-bad"

# --all へ同一呼び出し内の改名・ACK 付き作成が反映される
run_bash "git branch -m 'feature/#999-fixed' && git push --all origin" "$BAD_BR_REPO"
assert_allow "push-all-reflects-same-call-rename"

run_bash "FF_BRANCH_NAME_ACK=1 git switch -c 'feat/#123-all' && git push --all origin" "$BASE_REPO"
assert_deny "push-all-reflects-same-call-acked-create" "feat/#123-all"

# タグを送信元にしても宛先が refs/heads/* ならブランチ作成 push として検査する
run_bash "git push origin refs/tags/v1.0.0:refs/heads/feat/#123-tag-to-branch" "$BAD_BR_REPO"
assert_deny "push-tag-src-to-heads-dst-denied" "feat/#123-tag-to-branch"

# matching push（`:` 単独）・glob refspec・remote.origin.push の検査
run_bash "git push origin :" "$ALL_PUSH_REPO"
assert_deny "push-matching-colon-detects-bad-branch" "feat/#888-bad"

run_bash "git push origin 'refs/heads/*:refs/heads/*'" "$GOOD_BR_REPO"
assert_allow "push-glob-refspec-allows-when-all-valid"

run_bash "git push origin 'refs/heads/*:refs/heads/*'" "$ALL_PUSH_REPO"
assert_deny "push-glob-refspec-denies-bad-branch" "feat/#888-bad"

GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$ALL_PUSH_REPO" config remote.origin.push "refs/heads/feat/#888-bad:refs/heads/feat/#888-bad"
run_bash "git push" "$ALL_PUSH_REPO"
assert_deny "push-remote-config-refspec-denies-bad-branch" "feat/#888-bad"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$ALL_PUSH_REPO" config --unset-all remote.origin.push

# ブランチと同名タグが存在しても heads/ 曖昧化で誤拒否しない
AMBIG_REPO="$tmp/ambig-tag-repo"
make_repo "$AMBIG_REPO" "develop"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$AMBIG_REPO" checkout -q -b "feature/#999-ambig"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$AMBIG_REPO" tag "feature/#999-ambig"
run_bash "git push" "$AMBIG_REPO"
assert_allow "push-same-name-tag-does-not-false-positive"
run_bash "git push --all origin" "$AMBIG_REPO"
assert_allow "push-all-same-name-tag-does-not-false-positive"

# ファイル復元 checkout / detach は仮想ブランチを誤って上書きしない
run_bash "git checkout README.md && git push" "$GOOD_BR_REPO"
assert_allow "checkout-file-restore-keeps-good-branch"

run_bash "git checkout develop README.md && git push" "$BAD_BR_REPO"
assert_deny "checkout-treeish-file-keeps-bad-branch" "feat/#999-bad"

run_bash "git switch -d develop && git push" "$BAD_BR_REPO"
assert_deny "switch-detach-does-not-masquerade-as-develop" "feat/#999-bad"

# 同一呼び出し内で規約内へ改名してから push は許可
run_bash "git branch -m 'feature/#999-fixed' && git push -u origin" "$BAD_BR_REPO"
assert_allow "rename-to-good-then-push"

# サブシェル内の git HEAD 変更はディスク上へ永続するため後続 push に反映される
SUBSHELL_REPO="$tmp/subshell-repo"
make_repo "$SUBSHELL_REPO" "develop"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$SUBSHELL_REPO" branch "feat/#999-sub"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$SUBSHELL_REPO" checkout -q -b "feature/#999-good"
run_bash "(git switch 'feat/#999-sub') && git push" "$SUBSHELL_REPO"
assert_deny "subshell-git-switch-persists-to-push" "feat/#999-sub"

# || / 条件付き && 連鎖は後続の無条件区間や || 分岐へ仮想ブランチ変更を漏らさない
run_bash "git switch develop || git push" "$BAD_BR_REPO"
assert_deny "or-branch-push-still-sees-bad-branch" "feat/#999-bad"

run_bash "false && git switch develop && echo ok; git push" "$BAD_BR_REPO"
assert_deny "conditional-and-chain-does-not-leak-past-semicolon" "feat/#999-bad"

run_bash "git switch -c 'feature/#999-ok' && echo ok || git push" "$BAD_BR_REPO"
assert_deny "and-chain-does-not-leak-into-or-branch" "feat/#999-bad"

run_bash "git switch 'feat/#999-sub' && false || git push -u origin HEAD" "$SUBSHELL_REPO"
assert_deny "or-branch-after-succeeded-switch-sees-bad-branch" "feat/#999-sub"

run_bash "git switch -c develop; git push" "$BAD_BR_REPO"
assert_deny "failed-nonforce-create-existing-branch-keeps-bad-branch" "feat/#999-bad"

# 未解決 -C パスは既定規約へ黙ってフォールバックせず fail-open note
# shellcheck disable=SC2016
run_bash 'git -C "$UNKNOWN_DIR" switch -c "feat/#1-x"' "$BASE_REPO"
assert_note "unresolved-git-C-fails-open-with-note" "確定できない"

echo "== 4. リポジトリ宣言ファイル（.github/ff-branch-name.json） =="

DECL_REPO="$tmp/decl-repo"
make_repo "$DECL_REPO" "develop"
mkdir -p "$DECL_REPO/.github"
cat > "$DECL_REPO/.github/ff-branch-name.json" <<'JSON'
{
  "version": 1,
  "allow_patterns": [
    "^(feature|fix|chore|docs|test)/#[0-9]+-[a-z0-9._-]+$"
  ],
  "deny_patterns": [
    "^release/"
  ],
  "hint": "feature|fix|chore|docs|test/#<番号>-<slug>（release/* は禁止）",
  "doc": "docs/BRANCHING.md"
}
JSON
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$DECL_REPO" add .github/ff-branch-name.json
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$DECL_REPO" -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -q --no-verify -m "add branch policy"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$DECL_REPO" push -q origin develop

run_bash "git switch -c 'feature/#456-custom-ok'" "$DECL_REPO"
assert_allow "decl-allow-matching-create"

run_bash "git switch -c 'release/1.2.0'" "$DECL_REPO"
assert_deny "decl-deny-release-create" "release/1.2.0" "docs/BRANCHING.md" "release/* は禁止"

run_bash "git switch -c 'hotfix/#456-not-in-allow'" "$DECL_REPO"
assert_deny "decl-deny-outside-allow-patterns" "hotfix/#456-not-in-allow"

# --git-dir / --work-tree 明示でも対象リポジトリの宣言ファイルを読む
run_bash "git --git-dir '$DECL_REPO/.git' --work-tree '$DECL_REPO' switch -c 'feature/#456-gd-ok'" "$tmp"
assert_allow "decl-git-dir-work-tree-allow"

run_bash "git --git-dir '$DECL_REPO/.git' --work-tree '$DECL_REPO' switch -c 'release/1.2.0'" "$tmp"
assert_deny "decl-git-dir-work-tree-deny" "release/1.2.0" "docs/BRANCHING.md"

run_bash "git -C '$DECL_REPO' --git-dir=.git --work-tree=. switch -c 'release/1.2.0'" "$BASE_REPO"
assert_deny "decl-git-C-with-relative-git-dir-uses-target-policy" "release/1.2.0" "docs/BRANCHING.md"

# 宣言ファイル下での push も同じルールが効く
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$DECL_REPO" checkout -q -b "release/2.0.0"
run_bash "git push" "$DECL_REPO"
assert_deny "decl-deny-release-push" "release/2.0.0"

GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$DECL_REPO" checkout -q -b "feature/#456-push-ok"
run_bash "git push" "$DECL_REPO"
assert_allow "decl-allow-matching-push"

# origin/HEAD 優先（作業ツリー側で緩い宣言へ改ざんしても origin/HEAD が優先して deny）
cat > "$DECL_REPO/.github/ff-branch-name.json" <<'JSON'
{
  "version": 1,
  "allow_patterns": ["^.*$"]
}
JSON
run_bash "git switch -c 'release/3.0.0'" "$DECL_REPO"
assert_deny "decl-origin-head-wins-over-worktree" "release/3.0.0" "origin/HEAD"

# include_default_exemptions=false の厳格モード
STRICT_REPO="$tmp/strict-repo"
ff_git_fixture_init "$STRICT_REPO"
mkdir -p "$STRICT_REPO/.github"
cat > "$STRICT_REPO/.github/ff-branch-name.json" <<'JSON'
{
  "version": 1,
  "allow_patterns": ["^feature/#[0-9]+-[a-z0-9-]+$"],
  "include_default_exemptions": false
}
JSON
run_bash "git switch -c 'codex/123-auto'" "$STRICT_REPO"
assert_deny "decl-worktree-fallback-and-no-exemptions" "codex/123-auto" "作業ツリー"

run_bash "git switch -c 'feature/#123-ok'" "$STRICT_REPO"
assert_allow "decl-worktree-fallback-allow"

# deny_patterns のみ指定（allow_patterns 省略時は既定許可 + deny_patterns 禁止）
DENY_ONLY_REPO="$tmp/deny-only-repo"
ff_git_fixture_init "$DENY_ONLY_REPO"
mkdir -p "$DENY_ONLY_REPO/.github"
cat > "$DENY_ONLY_REPO/.github/ff-branch-name.json" <<'JSON'
{
  "version": 1,
  "deny_patterns": ["^release/"]
}
JSON
run_bash "git switch -c 'release/1.0.0'" "$DENY_ONLY_REPO"
assert_deny "decl-deny-only-blocks-release" "release/1.0.0"
run_bash "git switch -c 'hotfix/#10-ok'" "$DENY_ONLY_REPO"
assert_allow "decl-deny-only-keeps-default-allow"

# カスタム allow_patterns で hint 省略時は既定例を出さず allow_patterns 自体を案内する
NOHINT_REPO="$tmp/nohint-repo"
ff_git_fixture_init "$NOHINT_REPO"
mkdir -p "$NOHINT_REPO/.github"
printf '%s\n' '{"version":1,"allow_patterns":["^topic/"]}' > "$NOHINT_REPO/.github/ff-branch-name.json"
run_bash "git switch -c 'feature/#123-bad'" "$NOHINT_REPO"
assert_deny "decl-custom-allow-without-hint-shows-pattern" "^topic/"
case "$REASON" in
  *'feature/#<番号>-<slug>'*) bad "decl-custom-allow-without-hint-leaked-default-hint" ;;
  *) ok "decl-custom-allow-without-hint-omits-default-hint" ;;
esac

# protected_branches 上書き（指定ブランチは許可、一覧外の develop は既定保護から外れて deny）
PROT_REPO="$tmp/prot-repo"
ff_git_fixture_init "$PROT_REPO"
mkdir -p "$PROT_REPO/.github"
printf '%s\n' '{"version":1,"protected_branches":["trunk"]}' > "$PROT_REPO/.github/ff-branch-name.json"
run_bash "git switch -c 'trunk'" "$PROT_REPO"
assert_allow "decl-custom-protected-allows-trunk"
run_bash "git switch -c 'develop'" "$PROT_REPO"
assert_deny "decl-custom-protected-denies-unlisted-develop" "develop"

# 不正宣言の fail-open note（構文エラー・スキーマ違反・未知キー・連結 JSON・不正正規表現・symlink・4096 B 超過・origin/HEAD 不正）
BAD_JSON_REPO="$tmp/bad-json-repo"
ff_git_fixture_init "$BAD_JSON_REPO"
mkdir -p "$BAD_JSON_REPO/.github"
printf '{ broken json\n' > "$BAD_JSON_REPO/.github/ff-branch-name.json"
run_bash "git switch -c 'feat/#1-x'" "$BAD_JSON_REPO"
assert_note "invalid-json-fails-open-with-note" "不正"

SCHEMA_REPO="$tmp/schema-repo"
ff_git_fixture_init "$SCHEMA_REPO"
mkdir -p "$SCHEMA_REPO/.github"
for sc_case in \
  'version2|{"version":2}' \
  'empty-allow|{"version":1,"allow_patterns":[]}' \
  'bad-exempt-type|{"version":1,"include_default_exemptions":"yes"}' \
  'doc-traversal|{"version":1,"doc":"../secret"}' \
  'concat-json|{"version":1}{"version":1}' \
  'unknown-key|{"version":1,"allow_pattern":["^x"]}' \
  'invalid-deny-regex|{"version":1,"deny_patterns":["[unclosed"]}'; do
  sc_name="${sc_case%%|*}"
  sc_json="${sc_case#*|}"
  printf '%s\n' "$sc_json" > "$SCHEMA_REPO/.github/ff-branch-name.json"
  run_bash "git switch -c 'feat/#1-x'" "$SCHEMA_REPO"
  assert_note "invalid-schema-${sc_name}" "不正"
done

BAD_REGEX_REPO="$tmp/bad-regex-repo"
ff_git_fixture_init "$BAD_REGEX_REPO"
mkdir -p "$BAD_REGEX_REPO/.github"
printf '%s\n' '{"version":1,"allow_patterns":["[unclosed"]}' > "$BAD_REGEX_REPO/.github/ff-branch-name.json"
run_bash "git switch -c 'feat/#1-x'" "$BAD_REGEX_REPO"
assert_note "invalid-regex-fails-open-with-note" "不正"

SYMLINK_REPO="$tmp/symlink-repo"
ff_git_fixture_init "$SYMLINK_REPO"
mkdir -p "$SYMLINK_REPO/.github"
printf '%s\n' '{"version":1}' > "$tmp/external-policy.json"
ln -s "$tmp/external-policy.json" "$SYMLINK_REPO/.github/ff-branch-name.json"
run_bash "git switch -c 'feat/#1-x'" "$SYMLINK_REPO"
assert_note "symlink-policy-fails-open-with-note" "symlink"

GHDIR_SYM_REPO="$tmp/ghdir-symlink-repo"
ff_git_fixture_init "$GHDIR_SYM_REPO"
mkdir -p "$tmp/ext-gh"
printf '%s\n' '{"version":1}' > "$tmp/ext-gh/ff-branch-name.json"
ln -s "$tmp/ext-gh" "$GHDIR_SYM_REPO/.github"
run_bash "git switch -c 'feat/#1-x'" "$GHDIR_SYM_REPO"
assert_note "symlink-github-dir-fails-open-with-note" "symlink"

BIG_REPO="$tmp/big-policy-repo"
ff_git_fixture_init "$BIG_REPO"
mkdir -p "$BIG_REPO/.github"
printf '{"version":1,"hint":"%04200d"}\n' 0 > "$BIG_REPO/.github/ff-branch-name.json"
run_bash "git switch -c 'feat/#1-x'" "$BIG_REPO"
assert_note "oversized-policy-fails-open-with-note" "4096"

# origin/HEAD の宣言が不正でも作業ツリーへフォールバックせず fail-open note
ORIG_BAD_REPO="$tmp/orig-bad-repo"
make_repo "$ORIG_BAD_REPO" "develop"
mkdir -p "$ORIG_BAD_REPO/.github"
printf '{ broken origin json\n' > "$ORIG_BAD_REPO/.github/ff-branch-name.json"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$ORIG_BAD_REPO" add .github/ff-branch-name.json
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$ORIG_BAD_REPO" -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -q --no-verify -m "add broken origin policy"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$ORIG_BAD_REPO" push -q origin develop
printf '%s\n' '{"version":1,"allow_patterns":["^feature/#[0-9]+$"]}' > "$ORIG_BAD_REPO/.github/ff-branch-name.json"
run_bash "git switch -c 'feat/#1-x'" "$ORIG_BAD_REPO"
assert_note "origin-head-invalid-does-not-fallback-to-worktree" "origin/HEAD"

echo "== 5. ACK / SKIP / ASDD 無効化 =="

run_bash "FF_BRANCH_NAME_ACK=1 git switch -c 'feat/#123-ack'" "$BASE_REPO"
assert_allow "segment-prefix-ack-allows"

run_bash "env FF_BRANCH_NAME_ACK=1 git switch -c 'feat/#123-env-ack'" "$BASE_REPO"
assert_allow "env-wrapper-ack-allows"

run_bash "FF_BRANCH_NAME_ACK=1 bash -c \"git switch -c 'feat/#123-sub-ack'\"" "$BASE_REPO"
assert_allow "ack-propagates-into-bash-c"

run_bash "FF_BRANCH_NAME_ACK=1 bash -c \"git switch -c 'feat/#123-sub-push'\" && git push -u origin HEAD" "$BASE_REPO"
assert_deny "ack-on-bash-c-does-not-hide-branch-change-from-outer-push" "feat/#123-sub-push"

# プロセス環境の ACK は無効（必ず deny）
FF_BRANCH_NAME_ACK=1 run_bash "git switch -c 'feat/#123-proc-ack'" "$BASE_REPO"
assert_deny "process-env-ack-ignored" "feat/#123-proc-ack"

# 別区間の ACK では解除されない
run_bash "echo FF_BRANCH_NAME_ACK=1 && git switch -c 'feat/#123-other-seg'" "$BASE_REPO"
assert_deny "other-segment-ack-does-not-bypass" "feat/#123-other-seg"

# FF_DEV_TOOLKIT_SKIP=branch-name で無効化
FF_DEV_TOOLKIT_SKIP=branch-name run_bash "git switch -c 'feat/#123-skip'" "$BASE_REPO"
assert_allow "skip-key-allows"

# ASDD features.hooks=false で無効化（gate rc=3 を裏取り）
ASDD_REPO="$tmp/asdd-off-repo"
make_repo "$ASDD_REPO" "develop"
ff_asdd_fixture "$ASDD_REPO" false
ff_asdd_gate_rc "$ROOT" "$ASDD_REPO" hooks
if [ "$FF_ASDD_GATE_RC" -eq 3 ]; then ok "asdd-gate-rc-is-3"; else bad "asdd-gate-rc-is-3 (got $FF_ASDD_GATE_RC)"; fi
run_bash "git switch -c 'feat/#123-asdd-off'" "$ASDD_REPO"
assert_allow "asdd-hooks-false-allows"

# 破損した .asdd/config.json は fail-open note
ASDD_BROKEN_REPO="$tmp/asdd-broken-repo"
make_repo "$ASDD_BROKEN_REPO" "develop"
mkdir -p "$ASDD_BROKEN_REPO/.asdd"
printf '{ broken asdd json\n' > "$ASDD_BROKEN_REPO/.asdd/config.json"
run_bash "git switch -c 'feat/#123-asdd-broken'" "$ASDD_BROKEN_REPO"
assert_note "asdd-broken-config-fails-open-with-note" "ASDD"

# 早期終了 3 経路の 64 KiB 超 stdin drain 検証
big_payload="$(ff_asdd_big_payload "$(jq -nc --arg c "git switch -c 'feat/#123-drain'" --arg d "$ASDD_REPO" \
  '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:$c}}')")"
ff_asdd_drain_probe "$TARGET" "$big_payload" "$BASE_REPO" "FF_DEV_TOOLKIT_SKIP=branch-name"
if [ "$FF_ASDD_DRAIN_RC" -eq 0 ]; then ok "drain-on-skip-key"; else bad "drain-on-skip-key rc=$FF_ASDD_DRAIN_RC"; fi

ff_asdd_drain_probe "$TARGET" "$big_payload" "$ASDD_REPO"
if [ "$FF_ASDD_DRAIN_RC" -eq 0 ]; then ok "drain-on-asdd-hooks-false"; else bad "drain-on-asdd-hooks-false rc=$FF_ASDD_DRAIN_RC"; fi

ff_asdd_drain_probe "$TARGET" "$big_payload" "$ASDD_REPO" "PATH=/nonexistent"
if [ "$FF_ASDD_DRAIN_RC" -eq 0 ]; then ok "drain-on-missing-path-tools"; else bad "drain-on-missing-path-tools rc=$FF_ASDD_DRAIN_RC"; fi

echo "== 6. ホスト登録・同期疎通（Claude Code / Codex / Antigravity / Grok） =="

if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-branch-name.sh"))' "$ROOT/hooks/hooks.json" >/dev/null 2>&1; then
  ok "hooks.json:registered"
else
  bad "hooks.json:not-registered"
fi

CODEX_HOOKS_ROOT="$ROOT/../ff-dev-hooks"
if [ ! -f "$CODEX_HOOKS_ROOT/hooks/hooks.codex.json" ]; then
  CODEX_HOOKS_ROOT="$ROOT"
fi
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-branch-name.sh"))' "$CODEX_HOOKS_ROOT/hooks/hooks.codex.json" >/dev/null 2>&1; then
  ok "hooks.codex.json:registered"
else
  bad "hooks.codex.json:not-registered"
fi

# Codex hooks.codex.json 経由の実実行（deny / allow）
codex_cmd="$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-branch-name.sh")) | .command' "$CODEX_HOOKS_ROOT/hooks/hooks.codex.json" | head -n 1)"
codex_deny_rc=0
codex_deny="$(jq -nc --arg c "git switch -c 'feat/#703-codex'" --arg d "$BASE_REPO" \
  '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,model:"gpt-5.4",permission_mode:"default",tool_input:{command:$c}}' \
  | (cd "$BASE_REPO" && CLAUDE_PLUGIN_ROOT="$CODEX_HOOKS_ROOT" FF_DEV_TOOLKIT_SKIP=issue-collision,issue-assign bash -c "$codex_cmd"))" || codex_deny_rc=$?
if [ "$codex_deny_rc" -eq 0 ] && printf '%s' "$codex_deny" | jq -e '.hookSpecificOutput.permissionDecision == "deny" and (.hookSpecificOutput.permissionDecisionReason | contains("feat/#703-codex") and contains("止めた規則: branch-name"))' >/dev/null 2>&1; then
  ok "codex-hooks:deny"
else
  bad "codex-hooks:deny rc=$codex_deny_rc out=[$codex_deny]"
fi

codex_allow_rc=0
codex_allow="$(jq -nc --arg c "git switch -c 'feature/#703-codex'" --arg d "$BASE_REPO" \
  '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,model:"gpt-5.4",permission_mode:"default",tool_input:{command:$c}}' \
  | (cd "$BASE_REPO" && CLAUDE_PLUGIN_ROOT="$CODEX_HOOKS_ROOT" FF_DEV_TOOLKIT_SKIP=issue-collision,issue-assign bash -c "$codex_cmd"))" || codex_allow_rc=$?
if [ "$codex_allow_rc" -eq 0 ] && [ -z "$codex_allow" ]; then
  ok "codex-hooks:allow"
else
  bad "codex-hooks:allow rc=$codex_allow_rc out=[$codex_allow]"
fi

# run-bash-hooks.sh 集約入口経由での deny / allow
run_bash "git switch -c 'feat/#777-batch'" "$BASE_REPO" "$BASH_RUNNER" "$TARGET"
assert_deny "run-bash-hooks-batch-deny" "feat/#777-batch"

run_bash "git switch -c 'feature/#777-batch'" "$BASE_REPO" "$BASH_RUNNER" "$TARGET"
assert_allow "run-bash-hooks-batch-allow"

# Antigravity sync-hooks 展開と実実行（deny / allow）
bash "$ROOT/scripts/antigravity/sync-hooks.sh" --plugin-root "$ROOT" --out "$tmp/agy-hooks.json" >/dev/null
agy_cmd="$(jq -r '."ff-dev-toolkit".PreToolUse[] | select(.matcher == "run_command") | .hooks[] | select(.command | contains("guard-branch-name.sh")) | .command' "$tmp/agy-hooks.json" | head -n 1)"
if [ -n "$agy_cmd" ]; then ok "agy-sync:run_command-registered"; else bad "agy-sync:run_command-registered"; fi

agy_deny="$(jq -nc --arg c "git switch -c 'feat/#701-agy'" --arg d "$BASE_REPO" \
  '{conversationId:"conv-bn",workspacePaths:[$d],cwd:$d,toolCall:{name:"run_command",args:{CommandLine:$c,WaitMsBeforeAsync:5000}}}' \
  | (cd "$BASE_REPO" && FF_DEV_TOOLKIT_SKIP=issue-collision,issue-assign bash -c "$agy_cmd"))"
if printf '%s' "$agy_deny" | jq -e '.decision == "deny" and ((.reason // "") | contains("feat/#701-agy") and contains("止めた層: ガード"))' >/dev/null 2>&1; then
  ok "agy-generated-cmd:deny"
else
  bad "agy-generated-cmd:deny out=[$agy_deny]"
fi

agy_allow="$(jq -nc --arg c "git switch -c 'feature/#701-agy'" --arg d "$BASE_REPO" \
  '{conversationId:"conv-bn",workspacePaths:[$d],cwd:$d,toolCall:{name:"run_command",args:{CommandLine:$c,WaitMsBeforeAsync:5000}}}' \
  | (cd "$BASE_REPO" && FF_DEV_TOOLKIT_SKIP=issue-collision,issue-assign bash -c "$agy_cmd"))"
if printf '%s' "$agy_allow" | jq -e '.decision == "allow"' >/dev/null 2>&1; then
  ok "agy-generated-cmd:allow"
else
  bad "agy-generated-cmd:allow out=[$agy_allow]"
fi

# Grok sync-hooks 展開と実実行（deny / allow）
bash "$ROOT/scripts/grok/sync-hooks.sh" --plugin-root "$ROOT" --out "$tmp/grok-hooks.json" >/dev/null
grok_cmd="$(jq -er '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-branch-name.sh")) | .command' "$tmp/grok-hooks.json")"
if [ -n "$grok_cmd" ]; then ok "grok-sync:bash-registered"; else bad "grok-sync:bash-registered"; fi

grok_deny_rc=0
grok_deny="$(jq -nc --arg c "git switch -c 'feat/#702-grok'" --arg d "$BASE_REPO" \
  '{tool_name:"run_terminal_command",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
  | (cd "$BASE_REPO" && CLAUDE_PLUGIN_ROOT="$ROOT" FF_DEV_TOOLKIT_SKIP=issue-collision,issue-assign bash -c "$grok_cmd"))" || grok_deny_rc=$?
if [ "$grok_deny_rc" -eq 0 ] && printf '%s' "$grok_deny" | jq -e '.hookSpecificOutput.permissionDecision == "deny" and (.hookSpecificOutput.permissionDecisionReason | contains("feat/#702-grok") and contains("止めた規則: branch-name"))' >/dev/null 2>&1; then
  ok "grok-shim:deny"
else
  bad "grok-shim:deny rc=$grok_deny_rc out=[$grok_deny]"
fi

grok_allow_rc=0
grok_allow="$(jq -nc --arg c "git switch -c 'feature/#702-grok'" --arg d "$BASE_REPO" \
  '{tool_name:"run_terminal_command",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
  | (cd "$BASE_REPO" && CLAUDE_PLUGIN_ROOT="$ROOT" FF_DEV_TOOLKIT_SKIP=issue-collision,issue-assign bash -c "$grok_cmd"))" || grok_allow_rc=$?
if [ "$grok_allow_rc" -eq 0 ] && [ -z "$grok_allow" ]; then
  ok "grok-shim:allow"
else
  bad "grok-shim:allow rc=$grok_allow_rc out=[$grok_allow]"
fi

echo "== 7. 空振り検出（隔離変異テスト＋陽性対照） =="

# 変異 1: hooks.json から guard-branch-name.sh を除去
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[].command) |= gsub("[^ ]*guard-branch-name.sh[^ ]*"; "")' \
  "$ROOT/hooks/hooks.json" > "$tmp/mut-hooks.json"
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-branch-name.sh"))' \
  "$tmp/mut-hooks.json" >/dev/null 2>&1; then
  bad "mut1:hooks-json-removal survived"
else
  ok "mut1:hooks-json-removal detected"
fi

# 変異 2: ff_branch_name_judge を allow 固定に改変（陽性対照 → 変異後 silent allow）
mkdir -p "$tmp/mut-allow/hooks" "$tmp/mut-allow/tests/lib" "$tmp/mut-allow/scripts/lib"
cp "$ROOT/hooks/guard-branch-name.sh" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-allow/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/branch-name-scan.sh" "$tmp/mut-allow/tests/lib/"
cp "$ROOT/scripts/lib/l4-declarations.sh" "$ROOT/scripts/lib/l4-declarations.tsv" \
   "$ROOT/scripts/lib/stop-block.sh" "$ROOT/scripts/lib/branch-issue.sh" "$tmp/mut-allow/scripts/lib/"
run_bash "git switch -c 'feat/#800-mut'" "$BASE_REPO" "$tmp/mut-allow/hooks/guard-branch-name.sh"
assert_deny "mut2:positive-control" "feat/#800-mut"
printf '\nff_branch_name_judge() { printf "allow\\n"; }\n' >> "$tmp/mut-allow/tests/lib/branch-name-scan.sh"
run_bash "git switch -c 'feat/#800-mut'" "$BASE_REPO" "$tmp/mut-allow/hooks/guard-branch-name.sh"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "mut2:judge-allow-fixed detected"
else
  bad "mut2:judge-allow-fixed unexpected rc=$RC out=[$OUT]"
fi

# 作業ツリーのパスに含まれる worktrees だけでは判定へ進まない（Issue `#3421`）。直す前の条件へ戻した写しでは進む。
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
  run_bash "$2" "$BASE_REPO" "$1"
  [ -e "$tmp/judged" ]
}
printf '\nff_branch_name_judge() { : > "%s"; printf "allow\\n"; }\n' "$tmp/judged" >> "$tmp/mut-allow/tests/lib/branch-name-scan.sh"
wt_hook="$tmp/mut-allow/hooks/guard-branch-name.sh"
wt_old="$tmp/mut-allow/hooks/old-condition.sh"
sed 's/ \*worktree\[!s\]\* | \*worktree | / *worktree* | /' "$wt_hook" > "$wt_old"
wt_cmd="$(worktree_readonly_cmd /work/proj/.claude/worktrees/name-abcdef)git log -1"
if judged_by "$wt_hook" "$wt_cmd"; then
  bad "worktrees-path: 読み取りだけのコマンドが判定へ進んだ"
elif cmp -s "$wt_hook" "$wt_old"; then
  bad "worktrees-path: 直す前の条件へ戻す変異を適用できなかった"
elif ! judged_by "$wt_old" "$wt_cmd"; then
  bad "worktrees-path: 直す前の条件へ戻しても判定へ進まない（検査が空振りしている）"
elif ! judged_by "$wt_hook" "git worktree add -b 'feature/#800-x' '$tmp/.claude/worktrees/next'"; then
  bad "worktrees-path: ブランチを作るコマンドが判定へ進まない"
else
  ok "worktrees-path: パスの worktrees だけでは判定へ進まず、git worktree は進む"
fi

# 変異 3: stop-block.sh 不在時は stop-block-unavailable の厳密 3 行で deny（素通ししない）
mkdir -p "$tmp/mut-nostop/hooks" "$tmp/mut-nostop/tests/lib" "$tmp/mut-nostop/scripts/lib"
cp "$ROOT/hooks/guard-branch-name.sh" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-nostop/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/branch-name-scan.sh" "$tmp/mut-nostop/tests/lib/"
cp "$ROOT/scripts/lib/l4-declarations.sh" "$ROOT/scripts/lib/l4-declarations.tsv" \
   "$ROOT/scripts/lib/branch-issue.sh" "$tmp/mut-nostop/scripts/lib/"
run_bash "git switch -c 'feat/#801-nostop'" "$BASE_REPO" "$tmp/mut-nostop/hooks/guard-branch-name.sh"
assert_deny "mut3:missing-stop-block-still-denies" \
  "止めた層: ガード" \
  "止めた規則: stop-block-unavailable（scripts/lib/stop-block.sh）" \
  "stop-block.sh を復旧する"

# 変異 4: 不正宣言検出を常に通す改変（陽性対照 note → 変異後 silent allow への崩壊を検出）
mkdir -p "$tmp/mut-policy/hooks" "$tmp/mut-policy/tests/lib" "$tmp/mut-policy/scripts/lib"
cp "$ROOT/hooks/guard-branch-name.sh" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-policy/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/branch-name-scan.sh" "$tmp/mut-policy/tests/lib/"
cp "$ROOT/scripts/lib/l4-declarations.sh" "$ROOT/scripts/lib/l4-declarations.tsv" \
   "$ROOT/scripts/lib/stop-block.sh" "$ROOT/scripts/lib/branch-issue.sh" "$tmp/mut-policy/scripts/lib/"
run_bash "git switch -c 'feature/#802-ok'" "$BAD_JSON_REPO" "$tmp/mut-policy/hooks/guard-branch-name.sh"
assert_note "mut4:positive-control-invalid-policy-note" "不正"
printf '\nff_bn_validate_policy_json() { printf "USE_CUSTOM_ALLOW\\t0\\nINCLUDE_EXEMPT\\t1\\nUSE_CUSTOM_PROTECTED\\t0\\nHINT\\t\\nDOC\\t\\n"; return 0; }\n' >> "$tmp/mut-policy/tests/lib/branch-name-scan.sh"
run_bash "git switch -c 'feature/#802-ok'" "$BAD_JSON_REPO" "$tmp/mut-policy/hooks/guard-branch-name.sh"
if [ "$RC" -eq 0 ] && [ -z "$DECISION" ] && [ -z "$SYSMSG" ]; then
  ok "mut4:broken-policy-validator collapses note to silent allow (detected)"
else
  bad "mut4:broken-policy-validator unexpected rc=$RC decision=[$DECISION] sys=[$SYSMSG]"
fi

printf '\nguard-branch-name: passed=%d failed=%d\n' "$PASS" "$FAIL"
FF_REACHED_END=1
[ "$FAIL" -eq 0 ]
