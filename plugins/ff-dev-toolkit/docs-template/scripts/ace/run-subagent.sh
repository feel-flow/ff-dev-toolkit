#!/usr/bin/env bash
# ACE autonomous キャプチャ — worktree 上で subagent を起動するテンプレート（Issue #367）
# 使用法: リポジトリルートから scripts/ace/run-subagent.sh（コピー先に合わせて調整）
# 前提: ACE_GARDEN_WALL_PATHS が設定されていること（未設定なら即終了）
#
# ロックの腐敗: 異常終了で instance.lock が残った場合は手動で
#   rmdir .ace-capture/instance.lock
# を実行してから再試行する（中にファイルが無い空ディレクトリであること）。

set -euo pipefail

readonly ACE_SUBAGENT_LOCK_DIR_RELATIVE='.ace-capture'
readonly ACE_LOCK_INSTANCE_DIR_NAME='instance.lock'
readonly ACE_WORKTREE_PARENT_RELATIVE='.ace-capture/worktrees'
readonly ACE_WORKTREE_DIR_PREFIX='ace-capture-'

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo 'ace-capture: git リポジトリ内で実行してください。' >&2
  exit 2
fi

# SC2155 回避: declare と assign を分け、$(...) の戻り値をマスクしない。
REPO_ROOT=$(git rev-parse --show-toplevel)
readonly REPO_ROOT
cd "$REPO_ROOT"

if [[ -z "${ACE_GARDEN_WALL_PATHS:-}" ]]; then
  echo 'ace-capture: ACE_GARDEN_WALL_PATHS が未設定です。ホワイトリストを設定してから再実行してください。' >&2
  exit 2
fi

readonly LOCK_DIR="${REPO_ROOT}/${ACE_SUBAGENT_LOCK_DIR_RELATIVE}"
readonly LOCK_INSTANCE="${LOCK_DIR}/${ACE_LOCK_INSTANCE_DIR_NAME}"
mkdir -p "$LOCK_DIR"

# 排他のフォルダを作る。自分が作れた回だけ rc 0。外部の mkdir の rc は排他に使えない: uutils coreutils（Ubuntu 26.04 の
# 既定）の mkdir は、別のプロセスが先に作った競合でも rc 0 で終わることがある（0.10.0 で実測。Issue `#3438`）。
# perl が無い・起動できない環境では mkdir を使う（GNU / BSD の mkdir は排他になる。uutils が既定の Ubuntu には perl が
# 必ず入る）。17 は「perl は動いたが作れなかった」の印で、perl 自身の失敗（126・127・1・2 など）と分ける
lock_mkdir() { # <フォルダ>
  local rc=0
  perl -e 'mkdir $ARGV[0] or exit 17' -- "$1" || rc=$?
  case "$rc" in 0 | 17) return "$rc" ;; esac
  mkdir -- "$1"
}

if ! lock_mkdir "$LOCK_INSTANCE" 2>/dev/null; then
  echo 'ace-capture: 別プロセスが実行中のためスキップします。' >&2
  exit 0
fi

release_lock() {
  rmdir "$LOCK_INSTANCE" 2>/dev/null || true
}
trap release_lock EXIT

readonly WT_PARENT="${REPO_ROOT}/${ACE_WORKTREE_PARENT_RELATIVE}"
mkdir -p "$WT_PARENT"
# SC2155 回避: declare と assign を分け、$(date ...) の戻り値をマスクしない。
WT_NAME="${ACE_WORKTREE_DIR_PREFIX}$(date +%s)"
readonly WT_NAME
readonly WT_PATH="${WT_PARENT}/${WT_NAME}"
readonly BRANCH_BASE="${ACE_CAPTURE_BASE_BRANCH:-develop}"

git worktree add -b "$WT_NAME" "$WT_PATH" "$BRANCH_BASE"

remove_worktree() {
  git worktree remove --force "$WT_PATH" >/dev/null 2>&1 || true
}

if [[ "${ACE_KEEP_WORKTREE:-0}" == "1" ]]; then
  trap release_lock EXIT
else
  trap 'remove_worktree; release_lock' EXIT
fi

echo "ace-capture: worktree を作成しました: $WT_PATH"

if [[ -n "${ACE_CLAUDE_CMD:-}" ]]; then
  echo 'ace-capture: ACE_CLAUDE_CMD を実行します（同期）。実運用では nohup … disown への置換を推奨します。'
  (
    cd "$WT_PATH"
    export ACE_CAPTURE_WORKTREE="$WT_PATH"
    export ACE_GARDEN_WALL_PATHS
    bash -c "$ACE_CLAUDE_CMD"
  )
else
  echo 'ace-capture: ACE_CLAUDE_CMD が未設定のため、コマンドはスキップされました。'
  echo '  例: export ACE_CLAUDE_CMD='\''RETROSPECTIVE_MODE=off claude -p --agent ace-capture --permission-mode bypassPermissions "..."'\'''
  echo '  （bypassPermissions は確認をすべて省く全権限のモード。認証情報を置いていない使い捨てのコンテナ・VM の中だけで使い、普段の端末では外して、必要な操作だけを permissions.allow に入れる）'
  echo '  （入れ子の非対話 claude -p は hook 側で判別できないため、起動側で RETROSPECTIVE_MODE=off を前置する）'
fi

if [[ "${ACE_KEEP_WORKTREE:-0}" == "1" ]]; then
  echo "ace-capture: ACE_KEEP_WORKTREE=1 のため worktree を残します: $WT_PATH"
fi
