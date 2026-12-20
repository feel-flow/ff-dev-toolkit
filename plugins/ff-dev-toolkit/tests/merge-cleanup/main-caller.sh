#!/usr/bin/env bash
# メインのチェックアウトから起動し、base を別の clean な worktree が保持する回（Issue `#3244`）を、
# 独立した git fixture で照合する。既定では別の worktree の HEAD を動かさず、自分を detach する。
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-$SCRIPT_DIR/../../scripts/merge-cleanup.sh}"
[ -f "$TARGET" ] || { echo '✗ main caller: script missing' >&2; exit 1; }
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
MC_TMP="$(mktemp -d)"
trap 'rm -rf "$MC_TMP"' EXIT
MC_TMP="$(cd "$MC_TMP" && pwd -P)"
MC_MAIN="$MC_TMP/main checkout"
MC_OWNER="$MC_TMP/owner"
mkdir -p "$MC_TMP/bin"
git init -q --bare "$MC_TMP/origin.git"
git clone -q "$MC_TMP/origin.git" "$MC_MAIN" 2>/dev/null
ff_git_fixture_init "$MC_MAIN"
git -C "$MC_MAIN" switch -qc develop
printf 'base\n' > "$MC_MAIN/base.txt"
git -C "$MC_MAIN" add base.txt
git -C "$MC_MAIN" commit -qm base
git -C "$MC_MAIN" push -qu origin develop
MC_OWNER_OID="$(git -C "$MC_MAIN" rev-parse HEAD)"

cat > "$MC_TMP/bin/gh" <<'GH'
#!/usr/bin/env bash
if [ "$1 $2" = 'pr view' ]; then
  printf '{"headRefName":"feature/done","headRefOid":"%s","state":"MERGED","baseRefName":"develop","title":"fixture","isCrossRepository":false}\n' "$MC_HEAD_OID"
elif [[ " $* " = *' --state merged '* ]]; then
  printf '[{"headRefName":"feature/done","headRefOid":"%s","isCrossRepository":false,"baseRefName":"develop"}]\n' "$MC_HEAD_OID"
else
  printf '[]\n'
fi
GH
# MC_GIT_FAIL と引数全体が一致する git だけを失敗させる（それ以外は本物へ渡す）
MC_REAL_GIT="$(command -v git)"
export MC_REAL_GIT
cat > "$MC_TMP/bin/git" <<'GIT'
#!/usr/bin/env bash
if [ -n "${MC_GIT_FAIL:-}" ] && [ "$*" = "$MC_GIT_FAIL" ]; then
  echo "fixture: refused git $*" >&2
  exit 1
fi
exec "$MC_REAL_GIT" "$@"
GIT
chmod +x "$MC_TMP/bin/gh" "$MC_TMP/bin/git"

# 対象 PR の head を squash マージ済みの形で用意し、メインのチェックアウトをその上に置く。
# origin/develop だけを進めるので、base を保持する worktree は 1 コミット遅れたまま残る。
git -C "$MC_MAIN" worktree add -q --detach "$MC_TMP/writer" develop
git -C "$MC_MAIN" switch -qc feature/done develop
printf 'done\n' > "$MC_MAIN/done.txt"
git -C "$MC_MAIN" add done.txt
git -C "$MC_MAIN" commit -qm done
MC_HEAD_OID="$(git -C "$MC_MAIN" rev-parse HEAD)"
export MC_HEAD_OID
git -C "$MC_MAIN" push -qu origin feature/done
git -C "$MC_TMP/writer" merge -q --squash feature/done >/dev/null
printf 'squash\n' > "$MC_TMP/writer/squash.txt"
git -C "$MC_TMP/writer" add squash.txt
git -C "$MC_TMP/writer" commit -qm 'done squashed'
MC_BASE_OID="$(git -C "$MC_TMP/writer" rev-parse HEAD)"
git -C "$MC_TMP/writer" push -q origin HEAD:develop
git -C "$MC_MAIN" worktree remove --force "$MC_TMP/writer"
git -C "$MC_MAIN" worktree add -q "$MC_OWNER" develop

mc_reset() {
  # 対象 PR の head（ローカル・リモート）と両方のチェックアウトを、実行前の形へ戻す
  git -C "$MC_MAIN" switch -q --detach "$MC_HEAD_OID"
  git -C "$MC_OWNER" switch -q develop
  git -C "$MC_OWNER" reset -q --hard "$MC_OWNER_OID"
  git -C "$MC_MAIN" branch -qf feature/done "$MC_HEAD_OID"
  git -C "$MC_MAIN" push -qu origin feature/done
  # 保持側の develop より新しい origin/develop の先端にある、worktree 未使用のエージェントブランチ
  git -C "$MC_MAIN" branch -qf worktree-agent-x "$MC_BASE_OID"
  git -C "$MC_MAIN" switch -q feature/done
}
mc_run() {
  local log="$1"
  shift
  (cd "$MC_MAIN"
    unset FF_DEV_TOOLKIT_ROOT CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT
    FF_MERGE_CLEANUP_TRANSCRIPTS=off PATH="$MC_TMP/bin:$PATH" bash "$TARGET" "$@" 1) > "$log" 2>&1
}
mc_fail() {
  echo "✗ main caller: $1" >&2
  cat "$2" >&2
  exit 1
}
mc_absent() { # <文字列> <log>
  ! grep -qF -- "$1" "$2"
}
mc_owner_kept() {
  [ "$(git -C "$MC_OWNER" branch --show-current)" = develop ] \
    && [ "$(git -C "$MC_OWNER" rev-parse HEAD)" = "$MC_OWNER_OID" ]
}
mc_main_at() { # <branch（detached は空）> <oid>
  [ "$(git -C "$MC_MAIN" branch --show-current)" = "$1" ] && [ "$(git -C "$MC_MAIN" rev-parse HEAD)" = "$2" ]
}
mc_head_remains() {
  git -C "$MC_MAIN" show-ref --verify --quiet refs/heads/feature/done \
    && git -C "$MC_MAIN" ls-remote --exit-code origin refs/heads/feature/done >/dev/null
}
mc_head_cleaned() {
  ! git -C "$MC_MAIN" show-ref --verify --quiet refs/heads/feature/done \
    && [ -z "$(git -C "$MC_MAIN" ls-remote origin refs/heads/feature/done)" ]
}

mc_reset

# AC2: dry-run は自分を detach する予定を出し、別の worktree への switch --detach を出さない
mc_run "$MC_TMP/dry.log" --dry-run || mc_fail 'dry-run failed' "$MC_TMP/dry.log"
if ! mc_owner_kept || ! mc_main_at feature/done "$MC_HEAD_OID" || ! mc_head_remains \
  || ! grep -qF "実行時はメインのチェックアウトを元のブランチ 'feature/done' から origin/develop へ detach" "$MC_TMP/dry.log" \
  || ! grep -qF '[dry-run] 実行しません: git fetch origin +refs/heads/develop:refs/remotes/origin/develop && git switch --no-overwrite-ignore --detach refs/remotes/origin/develop' "$MC_TMP/dry.log" \
  || ! mc_absent "git -C ${MC_OWNER} switch --detach" "$MC_TMP/dry.log" \
  || ! mc_absent 'detached へ退避' "$MC_TMP/dry.log" \
  || ! grep -qF '削除候補のエージェントブランチ: worktree-agent-x' "$MC_TMP/dry.log" \
  || ! grep -qF '削除対象のブランチ: feature/done' "$MC_TMP/dry.log"; then
  mc_fail 'dry-run plan does not detach only the caller' "$MC_TMP/dry.log"
fi

# AC1: 通常実行は別の worktree の HEAD を変えず、自分を origin/develop へ detach して掃除を終える
mc_run "$MC_TMP/real.log" || mc_fail 'default run failed' "$MC_TMP/real.log"
mc_owner_kept || mc_fail 'default run moved the HEAD of the worktree holding base' "$MC_TMP/real.log"
mc_main_at '' "$MC_BASE_OID" || mc_fail 'default run did not detach the caller to origin/develop' "$MC_TMP/real.log"
mc_head_cleaned || mc_fail 'default run did not delete the merged branch' "$MC_TMP/real.log"
! git -C "$MC_MAIN" show-ref --verify --quiet refs/heads/worktree-agent-x \
  || mc_fail 'default run kept the agent branch that dry-run announced' "$MC_TMP/real.log"
grep -qF '呼び出し元 worktree の detach: origin/develop の detached HEAD へ切り替え済み（元のブランチ: feature/done）' "$MC_TMP/real.log" \
  || mc_fail 'summary does not report the detach' "$MC_TMP/real.log"
MC_RETURN="$(sed -n 's/^- develop へ戻すコマンド: \(.*\)（.* が develop を手放してから実行する）$/\1/p' "$MC_TMP/real.log")"
[ -n "$MC_RETURN" ] || mc_fail 'summary does not show the return command' "$MC_TMP/real.log"
# 出したコマンドは、base が空いたあとに別の cwd からそのまま動く
git -C "$MC_OWNER" switch -q --detach
(cd "$MC_TMP" && bash -c "$MC_RETURN") >/dev/null 2>&1 || mc_fail 'the return command does not run' "$MC_TMP/real.log"
mc_main_at develop "$MC_BASE_OID" || mc_fail 'the return command did not restore develop' "$MC_TMP/real.log"

# 既に detached のメインのチェックアウトからでも同じ（元の位置は短い OID で示す）
git -C "$MC_MAIN" switch -q --detach
git -C "$MC_MAIN" branch -qf develop "$MC_OWNER_OID"
mc_reset
git -C "$MC_MAIN" switch -q --detach
mc_run "$MC_TMP/detached.log" || mc_fail 'detached main run failed' "$MC_TMP/detached.log"
if ! mc_owner_kept || ! mc_main_at '' "$MC_BASE_OID" || ! mc_head_cleaned \
  || ! mc_absent '元の HEAD だけにあるコミット' "$MC_TMP/detached.log" \
  || ! grep -qF "元のブランチ: detached HEAD $(git -C "$MC_MAIN" rev-parse --short "$MC_HEAD_OID")" "$MC_TMP/detached.log"; then
  mc_fail 'detached main did not stay off the worktree holding base' "$MC_TMP/detached.log"
fi

# どのブランチにも無いコミットから離れる回は、件数と残し方をサマリーに出す
mc_reset
git -C "$MC_MAIN" switch -q --detach
git -C "$MC_MAIN" commit -q --allow-empty -m 'only on detached HEAD'
MC_LOST="$(git -C "$MC_MAIN" rev-parse --short HEAD)"
MC_LOST_OID="$(git -C "$MC_MAIN" rev-parse HEAD)"
MC_LOST_NOTE="元の HEAD だけにあるコミット: 1 件（どのブランチ・タグにも無い。残すには git branch <名前> ${MC_LOST}）"
mc_run "$MC_TMP/lost-dry.log" --dry-run || mc_fail 'dry-run from an unreferenced commit failed' "$MC_TMP/lost-dry.log"
if ! mc_main_at '' "$MC_LOST_OID" || ! grep -qF "$MC_LOST_NOTE" "$MC_TMP/lost-dry.log"; then
  mc_fail 'dry-run does not announce the commit left behind' "$MC_TMP/lost-dry.log"
fi
mc_run "$MC_TMP/lost.log" || mc_fail 'run from an unreferenced commit failed' "$MC_TMP/lost.log"
grep -qF "$MC_LOST_NOTE" "$MC_TMP/lost.log" \
  || mc_fail 'summary does not report the commit left behind' "$MC_TMP/lost.log"

# origin/develop が追跡するファイルと同名の ignored ファイルは上書きせず、掃除の前に止まる
mc_reset
printf 'squash.txt\n' >> "$(git -C "$MC_MAIN" rev-parse --path-format=absolute --git-path info/exclude)"
printf 'local only\n' > "$MC_MAIN/squash.txt"
ignored_rc=0
mc_run "$MC_TMP/ignored.log" || ignored_rc=$?
if [ "$ignored_rc" -ne 1 ] || ! mc_owner_kept || ! mc_main_at feature/done "$MC_HEAD_OID" || ! mc_head_remains \
  || [ "$(cat "$MC_MAIN/squash.txt")" != 'local only' ]; then
  mc_fail 'ignored file was not protected before cleanup' "$MC_TMP/ignored.log"
fi
rm -- "$MC_MAIN/squash.txt"

# fetch できない回は、何も変えずに止まる（dry-run も予定を出さずに止まる）
mc_reset
git -C "$MC_MAIN" remote set-url origin "$MC_TMP/missing.git"
fetch_rc=0
mc_run "$MC_TMP/fetch-dry.log" --dry-run || fetch_rc=$?
if [ "$fetch_rc" -ne 1 ] || ! mc_owner_kept || ! mc_main_at feature/done "$MC_HEAD_OID" \
  || ! grep -qF 'origin/develop 確認に失敗しました' "$MC_TMP/fetch-dry.log"; then
  mc_fail 'dry-run accepted an unreachable origin' "$MC_TMP/fetch-dry.log"
fi
fetch_rc=0
mc_run "$MC_TMP/fetch.log" || fetch_rc=$?
git -C "$MC_MAIN" remote set-url origin "$MC_TMP/origin.git"
if [ "$fetch_rc" -ne 1 ] || ! mc_owner_kept || ! mc_main_at feature/done "$MC_HEAD_OID" || ! mc_head_remains \
  || ! grep -qF 'メインのチェックアウト を detach する前の git fetch origin develop に失敗しました' "$MC_TMP/fetch.log"; then
  mc_fail 'fetch failure was not handled before changing anything' "$MC_TMP/fetch.log"
fi

# 自分を detach した後の fetch --prune だけが失敗した回は、今の位置を案内して止まり、再実行で完了する
mc_reset
prune_rc=0
MC_GIT_FAIL='fetch --prune origin' mc_run "$MC_TMP/prune.log" || prune_rc=$?
if [ "$prune_rc" -ne 1 ] || ! mc_owner_kept || ! mc_main_at '' "$MC_BASE_OID" || ! mc_head_remains \
  || ! grep -qF '呼び出し元は origin/develop の detached HEAD のままです（元: feature/done）。同じコマンドを再実行できます。' "$MC_TMP/prune.log"; then
  mc_fail 'prune failure after the detach was not reported' "$MC_TMP/prune.log"
fi
mc_run "$MC_TMP/prune-retry.log" || mc_fail 'rerun after the prune failure failed' "$MC_TMP/prune-retry.log"
if ! mc_owner_kept || ! mc_main_at '' "$MC_BASE_OID" || ! mc_head_cleaned; then
  mc_fail 'rerun after the prune failure did not finish the cleanup' "$MC_TMP/prune-retry.log"
fi
mc_reset

# AC3: 明示のオプトインを付けた回だけ、別の worktree を退避して自分が base へ戻る
mc_run "$MC_TMP/optin-dry.log" --dry-run --detach-base-worktree || mc_fail 'opt-in dry-run failed' "$MC_TMP/optin-dry.log"
if ! mc_owner_kept || ! mc_main_at feature/done "$MC_HEAD_OID" \
  || ! grep -qF "git -C ${MC_OWNER} switch --detach ${MC_OWNER_OID}" "$MC_TMP/optin-dry.log"; then
  mc_fail 'opt-in dry-run does not name the worktree it will detach' "$MC_TMP/optin-dry.log"
fi
# 退避したあと自分の switch に失敗した回は、退避した worktree を base へ戻して止まる
optin_rc=0
MC_GIT_FAIL='switch develop' mc_run "$MC_TMP/optin-fail.log" --detach-base-worktree || optin_rc=$?
if [ "$optin_rc" -ne 1 ] || ! mc_owner_kept || ! mc_main_at feature/done "$MC_HEAD_OID" || ! mc_head_remains \
  || ! grep -qF '退避した worktree を develop へ復旧しました' "$MC_TMP/optin-fail.log"; then
  mc_fail 'opt-in switch failure did not restore the holder' "$MC_TMP/optin-fail.log"
fi
mc_run "$MC_TMP/optin.log" --detach-base-worktree || mc_fail 'opt-in run failed' "$MC_TMP/optin.log"
if [ -n "$(git -C "$MC_OWNER" branch --show-current)" ] \
  || [ "$(git -C "$MC_OWNER" rev-parse HEAD)" != "$MC_OWNER_OID" ] \
  || ! mc_main_at develop "$MC_BASE_OID" || ! mc_head_cleaned \
  || ! mc_absent '呼び出し元 worktree の detach:' "$MC_TMP/optin.log"; then
  mc_fail 'opt-in run did not detach the holder and return the caller to develop' "$MC_TMP/optin.log"
fi
printf '✓ main caller: leaves the worktree holding base untouched unless --detach-base-worktree is given\n'
