#!/usr/bin/env bash
# 空振り検出: 隔離コピーで既定 APPLY=0 を APPLY=1 にした変異は Case 1（dry-run 不変検証）で赤になり、GUARDS_OK 判定を素通しにした変異は Case 5（gh 認証切れ・不在での fail-closed）で赤になり、dirty worktree 除外を無効化した変異は Case 4（dirty worktree 保護）で赤になる（2026-12-02 macOS / Bash 3.2 実測）。
# 空振り検出: 保護パターンの検証（6.15〜6.20）は、修正前の版で 9 件赤。空白の判定を [[:space:]] へ広げる変異は 6.18a / 6.18b の 2 件、リモートのブランチを見ない変異は 6.18d、未設定でも名指しする変異は 6.20b、--apply でも名指しする変異は 6.19 の各 1 件が赤（2026-12-23 macOS、/bin/bash 3.2 で実測）
# 空振り検出: Case 8 は、fetch の前の ff_git_network_limits を外した変異が 15 秒の期限で打ち切られる（rc 124）ことを常時実測する（2026-12-24 macOS、/bin/bash 3.2 で実測）
# run-all-required: yes — PR 番号なしブランチ・worktree 棚卸しの破壊的経路を守るため改名・skip 化を許さない
#
# sweep-merged-branches.sh と finish.sh cleanup --sweep の回帰テスト。
# 隔離リポジトリ（bare remote + clone + linked worktree）と mock gh で以下を検証する:
#   Case 1 (AC 1): 既定 dry-run で削除せず、削除候補と SKIP（理由本文つき）一覧を出力し rc 0（staging 保護・revert-squash 保護含む）
#   Case 2 (AC 2): --apply で安全条件を満たす [gone] ブランチのみ削除、保護・未マージ・OPEN PR・fork PR は保持、復帰ログ記録と復元確認
#   Case 3 (AC 3): [gone] かつ MERGED でも別 linked worktree が保持中のブランチは --apply で破壊せず SKIP（worktree 保持中）
#   Case 4 (AC 4): prunable / clean / dirty / locked detached / locked prunable / 空白パス / 呼び出し元 worktree の棚卸しと保護境界
#   Case 5 (AC 5): gh 認証切れ（--prune-worktrees --remove-worktrees 併用含む）・gh 不在・OPEN PR 1000 件打ち切り・不正 JSON の fail-closed、stderr 警告分離
#   Case 6: -始まりブランチ名 OPEN PR 保護・--recovery-log 副作用前拒否（ツリー内・symlink・既存ファイル）・--help 依存レス・finish.sh cleanup --sweep 連携（git 外 --help 含む）
#            保護パターンの途中の空白の拒否（rc 1・削除なし）と、どのブランチにも一致しないパターンの dry-run での名指し（6.15〜6.20）
#   Case 7: 変異注入による空振り検出（上記 3 変異がすべて赤になることを常時実測）
#   Case 8: --apply --fetch は、応答しないリモートで止まり続けず rc 1 で終わる（上限を付けない変異も常時実測）

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SUT="$PLUGIN_ROOT/scripts/sweep-merged-branches.sh"
FINISH_SUT="$PLUGIN_ROOT/scripts/finish.sh"

# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"

[ -f "$SUT" ] || { echo "✗ script not found: $SUT" >&2; exit 1; }
[ -f "$FINISH_SUT" ] || { echo "✗ script not found: $FINISH_SUT" >&2; exit 1; }

# 呼び出し元の環境変数がテスト判定を汚染しないよう隔離する
unset FF_MERGE_CLEANUP_PROTECT_BRANCHES FF_MERGE_CLEANUP_MERGED_PR_LIMIT \
  FF_DEV_TOOLKIT_ROOT CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT \
  GH_REPO GH_HOST

WORK="$(mktemp -d "${TMPDIR:-/tmp}/sweep-merged-branches-test.XXXXXX")" || {
  echo "✗ sweep-merged-branches: 一時ディレクトリを作成できません" >&2
  exit 1
}

FF_REACHED_END=0
_ff_exit_guard() {
  _ff_rc=$?
  rm -rf "$WORK"
  if [ "$_ff_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ sweep-merged-branches: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_ff_rc"
}
trap _ff_exit_guard EXIT

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  echo "  ✓ $1"
}
bad() {
  FAIL=$((FAIL + 1))
  echo "  ✗ $1" >&2
}

branch_exists() { # <repo> <branch>
  git -C "$1" show-ref --verify --quiet "refs/heads/$2"
}

assert_contains() { # <text> <needle> <label>
  case "$1" in
    *"$2"*) ok "$3" ;;
    *) bad "$3 (期待句が見つからない: $2)" ;;
  esac
}

# mock gh ディレクトリを生成する。モード:
#   ok         : MOCK_MERGED_JSON / MOCK_OPEN_JSON を返す
#   stderrwarn : stderr に警告を出しつつ rc 0 で正常 JSON を返す
#   autherr    : 認証切れエラーで exit 1
make_mock_gh() { # <bin_dir>
  local bin_dir="$1"
  mkdir -p "$bin_dir"
  cat >"$bin_dir/gh" <<'MOCKGH'
#!/usr/bin/env bash
set -euo pipefail
mode="${MOCK_GH_MODE:-ok}"
if [ "$mode" = "autherr" ]; then
  echo "You are not logged into any GitHub hosts. To log in, run: gh auth login" >&2
  exit 1
fi
if [ "$mode" = "stderrwarn" ]; then
  echo "WARNING: A new release of gh is available" >&2
fi
if [ "${1:-}" = "pr" ] && [ "${2:-}" = "list" ]; then
  state=""
  shift 2
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --state) state="${2:-}"; shift 2 ;;
      *) shift ;;
    esac
  done
  if [ "$state" = "merged" ]; then
    cat "${MOCK_MERGED_JSON}"
    exit 0
  elif [ "$state" = "open" ]; then
    cat "${MOCK_OPEN_JSON}"
    exit 0
  fi
fi
echo "unexpected mock gh invocation: $*" >&2
exit 1
MOCKGH
  chmod +x "$bin_dir/gh"
}

# 標準フィクスチャを作成:
#   <case_dir>/origin.git  (bare remote)
#   <case_dir>/repo        (clone, checkout develop)
#   <case_dir>/state       (FF_DEV_TOOLKIT_STATE_DIR)
#   <case_dir>/merged-prs.json / open-prs.json
setup_fixture() { # <case_dir>
  local cdir="$1"
  local bare="$cdir/origin.git"
  local seed="$cdir/seed"
  local repo="$cdir/repo"
  mkdir -p "$cdir/state"

  git init -q --bare "$bare"
  ff_git_fixture_init "$seed"
  git -C "$seed" checkout -q -b develop
  printf 'init\n' > "$seed/seed.txt"
  git -C "$seed" add seed.txt
  git -C "$seed" commit -q -m "chore: init"
  git -C "$seed" remote add origin "$bare"
  git -C "$seed" push -q -u origin develop
  git -C "$bare" symbolic-ref HEAD refs/heads/develop

  git clone -q "$bare" "$repo"
  ff_git_fixture_init "$repo"

  # 1. feat/merged-oid: squash merge 相当（origin/develop の祖先ではないが MERGED PR headRefOid と一致 + [gone]）
  git -C "$repo" checkout -q -b feat/merged-oid develop
  printf 'squash feature\n' > "$repo/squash.txt"
  git -C "$repo" add squash.txt
  git -C "$repo" commit -q -m "feat: squash feature"
  git -C "$repo" push -q -u origin feat/merged-oid
  OID_MERGED_OID="$(git -C "$repo" rev-parse HEAD)"

  # 2. feat/merged-ancestor: 通常マージ相当（origin/develop の祖先 + [gone]）
  git -C "$repo" checkout -q -b feat/merged-ancestor develop
  printf 'ff feature\n' > "$repo/ff.txt"
  git -C "$repo" add ff.txt
  git -C "$repo" commit -q -m "feat: ff feature"
  git -C "$repo" push -q -u origin feat/merged-ancestor
  OID_MERGED_ANCESTOR="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" checkout -q develop
  git -C "$repo" merge -q --ff-only feat/merged-ancestor
  git -C "$repo" push -q origin develop

  # 3. feat/unmerged-gone: リモートは消したが未マージの固有コミットを持つ（[gone] のみ）
  git -C "$repo" checkout -q -b feat/unmerged-gone develop
  printf 'unmerged\n' > "$repo/unmerged.txt"
  git -C "$repo" add unmerged.txt
  git -C "$repo" commit -q -m "wip: unmerged"
  git -C "$repo" push -q -u origin feat/unmerged-gone

  # 3b. feat/revert-squash: ローカル A は PR head B の祖先だが OID 不一致（B で変更を取り消して squash merge したケース）
  git -C "$repo" checkout -q -b feat/revert-squash develop
  printf 'dropped commit\n' > "$repo/dropped.txt"
  git -C "$repo" add dropped.txt
  git -C "$repo" commit -q -m "feat: commit A"
  OID_REVERT_A="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" rm -q dropped.txt
  git -C "$repo" commit -q -m "revert: commit B"
  OID_REVERT_B="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" reset -q --hard "$OID_REVERT_A"
  git -C "$repo" push -q -u origin feat/revert-squash

  # 4. feat/open-pr: [gone] かつ MERGED 相当でも OPEN PR が存在
  git -C "$repo" checkout -q -b feat/open-pr develop
  printf 'open pr\n' > "$repo/open.txt"
  git -C "$repo" add open.txt
  git -C "$repo" commit -q -m "feat: open pr"
  git -C "$repo" push -q -u origin feat/open-pr
  OID_OPEN_PR="$(git -C "$repo" rev-parse HEAD)"

  # 5. release/1.0 と staging: 保護ブランチ（[gone] かつ MERGED 相当でも削除禁止）
  git -C "$repo" checkout -q -b release/1.0 develop
  printf 'release\n' > "$repo/rel.txt"
  git -C "$repo" add rel.txt
  git -C "$repo" commit -q -m "release: 1.0"
  git -C "$repo" push -q -u origin release/1.0
  OID_RELEASE="$(git -C "$repo" rev-parse HEAD)"

  git -C "$repo" checkout -q -b staging develop
  git -C "$repo" push -q -u origin staging

  # 5b. feat/fork-pr: isCrossRepository=true（fork PR）は same-repo ではないため保護
  git -C "$repo" checkout -q -b feat/fork-pr develop
  printf 'fork\n' > "$repo/fork.txt"
  git -C "$repo" add fork.txt
  git -C "$repo" commit -q -m "feat: fork"
  git -C "$repo" push -q -u origin feat/fork-pr
  OID_FORK_PR="$(git -C "$repo" rev-parse HEAD)"

  # 6. feat/active-remote: リモートが存在（[gone] でない）
  git -C "$repo" checkout -q -b feat/active-remote develop
  printf 'active\n' > "$repo/active.txt"
  git -C "$repo" add active.txt
  git -C "$repo" commit -q -m "feat: active"
  git -C "$repo" push -q -u origin feat/active-remote

  # 7. feat/no-upstream: upstream 未設定
  git -C "$repo" checkout -q -b feat/no-upstream develop
  printf 'local only\n' > "$repo/local.txt"
  git -C "$repo" add local.txt
  git -C "$repo" commit -q -m "chore: local only"

  git -C "$repo" checkout -q develop

  # origin から gone 対象ブランチを削除し fetch --prune で [gone] を付与する
  git -C "$bare" branch -D feat/merged-oid feat/merged-ancestor feat/unmerged-gone feat/revert-squash feat/open-pr release/1.0 staging feat/fork-pr >/dev/null
  git -C "$repo" fetch -q --prune origin

  cat >"$cdir/merged-prs.json" <<JSON
[
  {"headRefName":"feat/merged-oid","headRefOid":"${OID_MERGED_OID}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/revert-squash","headRefOid":"${OID_REVERT_B}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/open-pr","headRefOid":"${OID_OPEN_PR}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"release/1.0","headRefOid":"${OID_RELEASE}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/fork-pr","headRefOid":"${OID_FORK_PR}","isCrossRepository":true,"baseRefName":"develop"}
]
JSON
  cat >"$cdir/open-prs.json" <<JSON
[
  {"headRefName":"feat/open-pr"}
]
JSON
}

MOCK_BIN="$WORK/mock-bin"
make_mock_gh "$MOCK_BIN"

run_sut() { # <script> <repo_dir> <state_dir> <merged_json> <open_json> <gh_mode> [args...]
  local script="$1" repo_dir="$2" state_dir="$3" mjson="$4" ojson="$5" gmode="$6"
  shift 6
  RUN_OUT=""
  RUN_RC=0
  RUN_OUT="$(
    cd "$repo_dir" && \
    PATH="$MOCK_BIN:$PATH" \
    FF_DEV_TOOLKIT_STATE_DIR="$state_dir" \
    MOCK_GH_MODE="$gmode" \
    MOCK_MERGED_JSON="$mjson" \
    MOCK_OPEN_JSON="$ojson" \
    bash "$script" "$@" 2>&1
  )" || RUN_RC=$?
}

echo "== Case 1 (AC 1): 既定 dry-run で削除せず候補と SKIP 理由本文を表示して rc 0 =="
C1="$WORK/case1"
setup_fixture "$C1"
run_sut "$SUT" "$C1/repo" "$C1/state" "$C1/merged-prs.json" "$C1/open-prs.json" ok

[ "$RUN_RC" -eq 0 ] && ok "1.1: dry-run が rc 0 で終了" || bad "1.1: dry-run の rc が 0 でない (rc=$RUN_RC)"
branch_exists "$C1/repo" feat/merged-oid && branch_exists "$C1/repo" feat/merged-ancestor \
  && branch_exists "$C1/repo" feat/unmerged-gone && branch_exists "$C1/repo" feat/revert-squash \
  && branch_exists "$C1/repo" feat/open-pr && branch_exists "$C1/repo" release/1.0 \
  && branch_exists "$C1/repo" staging && branch_exists "$C1/repo" feat/fork-pr \
  && branch_exists "$C1/repo" feat/active-remote && branch_exists "$C1/repo" feat/no-upstream \
  && ok "1.2: dry-run でどのローカルブランチも削除されない" \
  || bad "1.2: dry-run でブランチが削除された"
assert_contains "$RUN_OUT" "feat/merged-oid" "1.3: MERGED PR OID 一致ブランチが候補に表示される"
assert_contains "$RUN_OUT" "feat/merged-ancestor" "1.4: origin/<base> 祖先ブランチが候補に表示される"
assert_contains "$RUN_OUT" "SKIP: feat/unmerged-gone: 未マージまたは MERGED PR と OID 不一致" "1.5: 未マージ [gone] ブランチが SKIP（理由つき）で表示される"
assert_contains "$RUN_OUT" "SKIP: feat/revert-squash: 未マージまたは MERGED PR と OID 不一致" "1.5b: OID 不一致の PR head 祖先ブランチは削除候補にせず SKIP"
assert_contains "$RUN_OUT" "SKIP: feat/open-pr: OPEN PR" "1.6: OPEN PR 紐づきブランチが SKIP で表示される"
assert_contains "$RUN_OUT" "SKIP: release/1.0: 保護ブランチ" "1.7: 保護ブランチ release/1.0 が SKIP で表示される"
assert_contains "$RUN_OUT" "SKIP: staging: 保護ブランチ" "1.7b: 保護ブランチ staging 単独が SKIP で表示される"
assert_contains "$RUN_OUT" "SKIP: feat/fork-pr: 未マージまたは MERGED PR と OID 不一致" "1.7c: fork PR (isCrossRepository=true) は same-repo 一致扱いせず SKIP"
assert_contains "$RUN_OUT" "SKIP: feat/active-remote: upstream が [gone] でない（refs/remotes/origin/feat/active-remote）" "1.8: リモート存在中ブランチが正確な理由付きで SKIP 表示される"
assert_contains "$RUN_OUT" "SKIP: feat/no-upstream: upstream 未設定（[gone] でない）" "1.9: upstream 未設定ブランチが正確な理由付きで SKIP 表示される"
[ ! -d "$C1/state/logs" ] && ok "1.10: dry-run では復帰ログを作成しない" || bad "1.10: dry-run なのに logs ディレクトリが作成された"

echo "== Case 2 (AC 2): --apply で安全条件を満たす [gone] のみ削除し復帰ログを残す =="
run_sut "$SUT" "$C1/repo" "$C1/state" "$C1/merged-prs.json" "$C1/open-prs.json" ok --apply

[ "$RUN_RC" -eq 0 ] && ok "2.1: --apply が rc 0 で終了" || bad "2.1: --apply の rc が 0 でない (rc=$RUN_RC): $RUN_OUT"
! branch_exists "$C1/repo" feat/merged-oid && ! branch_exists "$C1/repo" feat/merged-ancestor \
  && ok "2.2: 安全条件をすべて満たす 2 ブランチのみ削除された" \
  || bad "2.2: 削除対象ブランチが残っている"
branch_exists "$C1/repo" develop && branch_exists "$C1/repo" feat/unmerged-gone \
  && branch_exists "$C1/repo" feat/revert-squash && branch_exists "$C1/repo" feat/open-pr \
  && branch_exists "$C1/repo" release/1.0 && branch_exists "$C1/repo" staging \
  && branch_exists "$C1/repo" feat/fork-pr && branch_exists "$C1/repo" feat/active-remote \
  && branch_exists "$C1/repo" feat/no-upstream \
  && ok "2.3: 保護（staging/release/*）・未マージ・revert-squash・OPEN PR・fork PR・非 [gone] ブランチはすべて保持された" \
  || bad "2.3: 保持すべきブランチが削除された"
REC_LOG="$(printf '%s\n' "$RUN_OUT" | awk -F= '!done && /^RECOVERY_LOG=/ { print $2; done = 1 }')"
if [ -n "$REC_LOG" ] && [ -f "$REC_LOG" ]; then
  ok "2.4: RECOVERY_LOG が作業ツリー外に作成された ($REC_LOG)"
  REC_CONTENT="$(cat "$REC_LOG")"
  assert_contains "$REC_CONTENT" "feat/merged-oid	${OID_MERGED_OID}" "2.5: 復帰ログに feat/merged-oid と OID が記録された"
  assert_contains "$REC_CONTENT" "feat/merged-ancestor	${OID_MERGED_ANCESTOR}" "2.6: 復帰ログに feat/merged-ancestor と OID が記録された"
  git -C "$C1/repo" branch feat/restored-check "$OID_MERGED_OID"
  [ "$(git -C "$C1/repo" rev-parse refs/heads/feat/restored-check)" = "$OID_MERGED_OID" ] \
    && ok "2.7: 復帰ログの OID から削除前ブランチを復元できる" \
    || bad "2.7: 復帰ログの OID での復元が一致しない"
else
  bad "2.4: RECOVERY_LOG が出力されないかファイル不在 ($REC_LOG)"
fi

echo "== Case 3 (AC 3): 別 linked worktree がチェックアウト中の [gone] ブランチは破壊せず SKIP =="
C3="$WORK/case3"
setup_fixture "$C3"
WT3="$C3/wt-held"
git -C "$C3/repo" worktree add -q "$WT3" feat/merged-oid

run_sut "$SUT" "$C3/repo" "$C3/state" "$C3/merged-prs.json" "$C3/open-prs.json" ok --apply

[ "$RUN_RC" -eq 0 ] && ok "3.1: worktree 保持中の --apply が rc 0 で終了" || bad "3.1: rc=$RUN_RC"
[ -d "$WT3" ] && branch_exists "$C3/repo" feat/merged-oid \
  && ok "3.2: linked worktree と紐づくブランチが破壊されず保持された" \
  || bad "3.2: linked worktree または保持中ブランチが消された"
! branch_exists "$C3/repo" feat/merged-ancestor \
  && ok "3.3: worktree 未使用の別候補ブランチは正常に削除された" \
  || bad "3.3: 未使用候補ブランチが削除されなかった"
assert_contains "$RUN_OUT" "SKIP: feat/merged-oid: worktree 保持中" "3.4: SKIP (worktree 保持中) として報告された"

echo "== Case 4 (AC 4): prunable / clean / dirty / locked / detached / 空白パス / 呼び出し元 worktree の棚卸しと保護 =="
C4="$WORK/case4"
setup_fixture "$C4"
for wb in feat/wt-prunable feat/wt-clean feat/wt-dirty feat/wt-locked-prunable feat/wt-caller; do
  git -C "$C4/repo" checkout -q -b "$wb" develop
  printf '%s\n' "$wb" > "$C4/repo/${wb#feat/}.txt"
  git -C "$C4/repo" add "${wb#feat/}.txt"
  git -C "$C4/repo" commit -q -m "feat: $wb"
  git -C "$C4/repo" push -q -u origin "$wb"
done
OID_WT_PRUNABLE="$(git -C "$C4/repo" rev-parse refs/heads/feat/wt-prunable)"
OID_WT_CLEAN="$(git -C "$C4/repo" rev-parse refs/heads/feat/wt-clean)"
OID_WT_DIRTY="$(git -C "$C4/repo" rev-parse refs/heads/feat/wt-dirty)"
OID_WT_LOCKED_PRUNABLE="$(git -C "$C4/repo" rev-parse refs/heads/feat/wt-locked-prunable)"
OID_WT_CALLER="$(git -C "$C4/repo" rev-parse refs/heads/feat/wt-caller)"
git -C "$C4/repo" checkout -q develop
git -C "$C4/origin.git" branch -D feat/wt-prunable feat/wt-clean feat/wt-dirty feat/wt-locked-prunable feat/wt-caller >/dev/null
git -C "$C4/repo" fetch -q --prune origin

cat >"$C4/merged-prs.json" <<JSON
[
  {"headRefName":"feat/merged-oid","headRefOid":"${OID_MERGED_OID}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/wt-prunable","headRefOid":"${OID_WT_PRUNABLE}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/wt-clean","headRefOid":"${OID_WT_CLEAN}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/wt-dirty","headRefOid":"${OID_WT_DIRTY}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/wt-locked-prunable","headRefOid":"${OID_WT_LOCKED_PRUNABLE}","isCrossRepository":false,"baseRefName":"develop"},
  {"headRefName":"feat/wt-caller","headRefOid":"${OID_WT_CALLER}","isCrossRepository":false,"baseRefName":"develop"}
]
JSON

WT4_PRUNABLE="$C4/wt-prunable"
WT4_CLEAN="$C4/wt clean dir"
WT4_DIRTY="$C4/wt-dirty"
WT4_LOCKED_DETACHED="$C4/wt-locked-detached"
WT4_LOCKED_PRUNABLE="$C4/wt-locked-prunable"
WT4_CALLER="$C4/wt-caller"
git -C "$C4/repo" worktree add -q "$WT4_PRUNABLE" feat/wt-prunable
git -C "$C4/repo" worktree add -q "$WT4_CLEAN" feat/wt-clean
git -C "$C4/repo" worktree add -q "$WT4_DIRTY" feat/wt-dirty
git -C "$C4/repo" worktree add -q --detach "$WT4_LOCKED_DETACHED" develop
git -C "$C4/repo" worktree lock "$WT4_LOCKED_DETACHED"
git -C "$C4/repo" worktree add -q "$WT4_LOCKED_PRUNABLE" feat/wt-locked-prunable
git -C "$C4/repo" worktree lock --reason "external disk" "$WT4_LOCKED_PRUNABLE"
git -C "$C4/repo" worktree add -q "$WT4_CALLER" feat/wt-caller
rm -rf "$WT4_PRUNABLE" "$WT4_LOCKED_PRUNABLE"
printf 'unsaved work\n' > "$WT4_DIRTY/wip.txt"

# 4a: dry-run での棚卸し表示
run_sut "$SUT" "$C4/repo" "$C4/state" "$C4/merged-prs.json" "$C4/open-prs.json" ok
[ "$RUN_RC" -eq 0 ] && ok "4.1: worktree 混在時の dry-run が rc 0" || bad "4.1: rc=$RUN_RC"
assert_contains "$RUN_OUT" "状態: prunable | ブランチ: feat/wt-prunable" "4.2: prunable worktree がパス・状態・ブランチ付きで表示される"
assert_contains "$RUN_OUT" "wt clean dir | 状態: clean | ブランチ: feat/wt-clean" "4.3: 空白パスを含む clean 残存 worktree がパス・状態・ブランチ付きで表示される"
assert_contains "$RUN_OUT" "状態: dirty | ブランチ: feat/wt-dirty | 判定: SKIP (dirty" "4.4: dirty worktree が削除候補から除外される"
assert_contains "$RUN_OUT" "状態: clean | ブランチ: (detached HEAD) | 判定: SKIP (locked:" "4.4b: detached+locked worktree が列ずれせず locked 保護として表示される"
assert_contains "$RUN_OUT" "状態: prunable | ブランチ: feat/wt-locked-prunable | 判定: SKIP (locked: external disk)" "4.4c: locked+prunable worktree が SKIP (locked) で保護される"

# 4b: 呼び出し元 linked worktree 自身からの --apply --prune-worktrees --remove-worktrees 実行
run_sut "$SUT" "$WT4_CALLER" "$C4/state" "$C4/merged-prs.json" "$C4/open-prs.json" ok --apply --prune-worktrees --remove-worktrees
[ "$RUN_RC" -eq 0 ] && ok "4.5: --apply --prune-worktrees --remove-worktrees が rc 0" || bad "4.5: rc=$RUN_RC: $RUN_OUT"
WT4_AFTER_LIST="$(git -C "$C4/repo" worktree list --porcelain)"
! branch_exists "$C4/repo" feat/wt-prunable && ! grep -qF -- "wt-prunable" <<<"$WT4_AFTER_LIST" \
  && ok "4.6: 未ロック prunable worktree 参照と紐づくマージ済みブランチが整理された" \
  || bad "4.6: prunable worktree またはブランチが残っている"
[ ! -d "$WT4_CLEAN" ] && ! branch_exists "$C4/repo" feat/wt-clean \
  && ok "4.7: 空白パスを含む clean マージ済み残存 worktree とブランチが削除された" \
  || bad "4.7: clean worktree またはブランチが残っている"
[ -d "$WT4_DIRTY" ] && [ -f "$WT4_DIRTY/wip.txt" ] && branch_exists "$C4/repo" feat/wt-dirty \
  && ok "4.8: dirty worktree と未コミットファイル・ブランチは絶対に削除されない" \
  || bad "4.8: dirty worktree または未コミット変更が破壊された"
[ -d "$WT4_LOCKED_DETACHED" ] && grep -qF -- "wt-locked-prunable" <<<"$WT4_AFTER_LIST" \
  && branch_exists "$C4/repo" feat/wt-locked-prunable \
  && ok "4.9: locked worktree（detached / prunable）は削除・prune されず保持された" \
  || bad "4.9: locked worktree が破壊された"
[ -d "$WT4_CALLER" ] && branch_exists "$C4/repo" feat/wt-caller \
  && ok "4.10: 呼び出し元 linked worktree 自身とチェックアウト中ブランチは自己保護された" \
  || bad "4.10: 呼び出し元 worktree またはブランチが破壊された"

echo "== Case 5 (AC 5): gh 認証切れ・gh 不在・OPEN 上限打ち切り・不正 JSON の fail-closed と stderr 分離 =="
C5="$WORK/case5"
setup_fixture "$C5"
WT5_PRUNABLE="$C5/wt-prunable"
WT5_CLEAN="$C5/wt-clean"
git -C "$C5/repo" worktree add -q "$WT5_PRUNABLE" feat/merged-oid
git -C "$C5/repo" worktree add -q "$WT5_CLEAN" feat/merged-ancestor
rm -rf "$WT5_PRUNABLE"

# 5a: gh 認証切れ時に --apply --prune-worktrees --remove-worktrees でも 1 件も削除・prune されない
run_sut "$SUT" "$C5/repo" "$C5/state" "$C5/merged-prs.json" "$C5/open-prs.json" autherr --apply --prune-worktrees --remove-worktrees
WT5_LIST="$(git -C "$C5/repo" worktree list --porcelain)"
[ "$RUN_RC" -eq 2 ] && branch_exists "$C5/repo" feat/merged-oid && branch_exists "$C5/repo" feat/merged-ancestor \
  && grep -qF -- "wt-prunable" <<<"$WT5_LIST" && [ -d "$WT5_CLEAN" ] \
  && ok "5.1: gh 認証切れ時は --prune-worktrees / --remove-worktrees 併用でも 1 件も削除せず rc 2" \
  || bad "5.1: gh 認証切れ時に破壊操作が走った (rc=$RUN_RC)"
assert_contains "$RUN_OUT" "GitHub PR 照合不能" "5.2: 照合不能の理由が表示される"

# 5b: gh コマンド自体が PATH に無い環境
NO_GH_BIN="$WORK/no-gh-bin"
mkdir -p "$NO_GH_BIN"
for tool in bash git jq awk grep sed sort tr date mktemp mkdir rm cat dirname basename pwd; do
  tpath="$(command -v "$tool" 2>/dev/null || true)"
  [ -n "$tpath" ] && ln -sf "$tpath" "$NO_GH_BIN/$tool"
done
RUN_OUT=""
RUN_RC=0
RUN_OUT="$(
  cd "$C5/repo" && \
  PATH="$NO_GH_BIN" \
  FF_DEV_TOOLKIT_STATE_DIR="$C5/state" \
  bash "$SUT" --apply 2>&1
)" || RUN_RC=$?
[ "$RUN_RC" -eq 2 ] && branch_exists "$C5/repo" feat/merged-oid && branch_exists "$C5/repo" feat/merged-ancestor \
  && ok "5.3: gh 不在時も 1 本も削除せず rc 2 で安全側終了" \
  || bad "5.3: gh 不在時の挙動が不正 (rc=$RUN_RC)"

# 5c: OPEN PR が 1000 件上限に到達した場合は一覧欠落の可能性として fail-closed (rc 2)
C5C="$WORK/case5c"
setup_fixture "$C5C"
awk 'BEGIN { printf "["; for (i = 1; i <= 1000; i++) { printf "%s{\"headRefName\":\"other/pr-%d\"}", (i > 1 ? "," : ""), i } printf "]\n" }' > "$C5C/open-1000.json"
run_sut "$SUT" "$C5C/repo" "$C5C/state" "$C5C/merged-prs.json" "$C5C/open-1000.json" ok --apply
[ "$RUN_RC" -eq 2 ] && branch_exists "$C5C/repo" feat/merged-oid && branch_exists "$C5C/repo" feat/merged-ancestor \
  && ok "5.4: OPEN PR 1000 件上限到達時は fail-closed で 1 本も削除せず rc 2" \
  || bad "5.4: OPEN PR 上限打ち切りが素通りした (rc=$RUN_RC)"

# 5d: 不正 JSON（非オブジェクト要素・isCrossRepository=null）で未捕捉クラッシュせず rc 2 保護
printf '[123]\n' > "$C5C/bad-merged.json"
run_sut "$SUT" "$C5C/repo" "$C5C/state" "$C5C/bad-merged.json" "$C5C/open-prs.json" ok --apply
[ "$RUN_RC" -eq 2 ] && branch_exists "$C5C/repo" feat/merged-oid \
  && ok "5.5: 不正 JSON 応答時は未捕捉終了せず fail-closed (rc 2) で保護" \
  || bad "5.5: 不正 JSON 時の挙動が不正 (rc=$RUN_RC)"

# 5e: gh が rc 0 で stderr 警告を併出しても JSON 解釈を壊さない
run_sut "$SUT" "$C5C/repo" "$C5C/state" "$C5C/merged-prs.json" "$C5C/open-prs.json" stderrwarn
[ "$RUN_RC" -eq 0 ] && assert_contains "$RUN_OUT" "feat/merged-oid" "5.6: gh の stderr 警告が JSON パースを阻害せず正常完了する" \
  || bad "5.6: stderr 警告混入で失敗 (rc=$RUN_RC)"

echo "== Case 6: 境界チェック（-始まりブランチ・recovery-log 事前検証・symlink/既存拒否・finish.sh 連携） =="
C6="$WORK/case6"
setup_fixture "$C6"

# 6a: -始まりブランチ名（-e）に OPEN PR が紐づく場合、grep オプション誤解釈で保護をすり抜けない
DASH_OID="$(git -C "$C6/repo" rev-parse develop)"
git -C "$C6/repo" update-ref refs/heads/-e "$DASH_OID"
git -C "$C6/repo" push -q origin refs/heads/-e:refs/heads/-e
git -C "$C6/repo" fetch -q origin
git -C "$C6/repo" config --local branch.-e.remote origin
git -C "$C6/repo" config --local branch.-e.merge refs/heads/-e
git -C "$C6/origin.git" update-ref -d refs/heads/-e
git -C "$C6/repo" fetch -q --prune origin
cat >"$C6/open-dash.json" <<'JSON'
[
  {"headRefName":"feat/open-pr"},
  {"headRefName":"-e"}
]
JSON
run_sut "$SUT" "$C6/repo" "$C6/state" "$C6/merged-prs.json" "$C6/open-dash.json" ok
[ "$RUN_RC" -eq 0 ] && assert_contains "$RUN_OUT" "SKIP: -e: OPEN PR が存在" "6.1: -始まりブランチ名でも OPEN PR 保護が fail-open しない" \
  || bad "6.1: -始まりブランチ保護失敗 (rc=$RUN_RC)"

# 6b: --dry-run と --apply の同時指定は rc 1 で拒否
run_sut "$SUT" "$C6/repo" "$C6/state" "$C6/merged-prs.json" "$C6/open-dash.json" ok --dry-run --apply
[ "$RUN_RC" -eq 1 ] && branch_exists "$C6/repo" feat/merged-oid \
  && ok "6.2: --dry-run と --apply の同時指定は rc 1 で拒否し削除しない" \
  || bad "6.2: 同時指定が通った (rc=$RUN_RC)"

# 6c: 作業ツリー内および linked worktree 内の --recovery-log 指定は worktree 削除より前に rc 1 で拒否する
WT6_CLEAN="$C6/wt-clean-guard"
git -C "$C6/repo" worktree add -q "$WT6_CLEAN" feat/merged-oid
run_sut "$SUT" "$C6/repo" "$C6/state" "$C6/merged-prs.json" "$C6/open-dash.json" ok --apply --remove-worktrees --recovery-log "$C6/repo/recovery.tsv"
[ "$RUN_RC" -eq 1 ] && [ -d "$WT6_CLEAN" ] && branch_exists "$C6/repo" feat/merged-oid && [ ! -e "$C6/repo/recovery.tsv" ] \
  && ok "6.3: 作業ツリー内の --recovery-log は worktree 削除より前に rc 1 で拒否" \
  || bad "6.3: ツリー内 recovery-log で先に破壊が起きた (rc=$RUN_RC)"

run_sut "$SUT" "$C6/repo" "$C6/state" "$C6/merged-prs.json" "$C6/open-dash.json" ok --apply --remove-worktrees --recovery-log "$WT6_CLEAN/recovery.tsv"
[ "$RUN_RC" -eq 1 ] && [ -d "$WT6_CLEAN" ] && branch_exists "$C6/repo" feat/merged-oid && [ ! -e "$WT6_CLEAN/recovery.tsv" ] \
  && ok "6.3b: linked worktree 内の --recovery-log も worktree 削除より前に rc 1 で拒否" \
  || bad "6.3b: linked worktree 内 recovery-log が事前拒否されなかった (rc=$RUN_RC)"

# 6d: ツリー外 symlink（ツリー内ファイルを指す）と既存通常ファイルの --recovery-log を拒否
ln -s "$C6/repo/seed.txt" "$C6/state/link-to-repo.tsv"
run_sut "$SUT" "$C6/repo" "$C6/state" "$C6/merged-prs.json" "$C6/open-dash.json" ok --apply --recovery-log "$C6/state/link-to-repo.tsv"
[ "$RUN_RC" -eq 1 ] && [ "$(cat "$C6/repo/seed.txt")" = "init" ] \
  && ok "6.4: symlink の --recovery-log を拒否しリンク先ファイルを保護" \
  || bad "6.4: symlink recovery-log が拒否されなかった (rc=$RUN_RC)"

printf 'existing\n' > "$C6/state/existing.tsv"
run_sut "$SUT" "$C6/repo" "$C6/state" "$C6/merged-prs.json" "$C6/open-dash.json" ok --apply --recovery-log "$C6/state/existing.tsv"
[ "$RUN_RC" -eq 1 ] && [ "$(cat "$C6/state/existing.tsv")" = "existing" ] \
  && ok "6.5: 既存ファイルの --recovery-log を上書きせず rc 1 で拒否" \
  || bad "6.5: 既存 recovery-log が上書きされた (rc=$RUN_RC)"

# worktree を片付けて finish.sh テストへ
git -C "$C6/repo" worktree remove -- "$WT6_CLEAN"

# 6e: --help は最小環境で rc 0、finish.sh cleanup --sweep --help は git 外でも rc 0 かつログ未生成
HELP_OUT=""
HELP_RC=0
HELP_OUT="$(PATH="$NO_GH_BIN" bash "$SUT" --help 2>&1)" || HELP_RC=$?
[ "$HELP_RC" -eq 0 ] && case "$HELP_OUT" in *"--apply"*) true ;; *) false ;; esac \
  && ok "6.6: --help が最小環境で rc 0 を返し使い方を表示" \
  || bad "6.6: --help の挙動が不正 (rc=$HELP_RC)"

FIN_HELP_STATE="$WORK/fin-help-state"
mkdir -p "$WORK/not-a-git-dir" "$FIN_HELP_STATE"
FIN_HELP_OUT=""
FIN_HELP_RC=0
FIN_HELP_OUT="$(
  cd "$WORK/not-a-git-dir" && \
  FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" \
  FF_DEV_TOOLKIT_STATE_DIR="$FIN_HELP_STATE" \
  bash "$FINISH_SUT" cleanup --sweep --help 2>&1
)" || FIN_HELP_RC=$?
[ "$FIN_HELP_RC" -eq 0 ] && [ ! -d "$FIN_HELP_STATE/logs" ] \
  && assert_contains "$FIN_HELP_OUT" "--apply" "6.7: finish.sh cleanup --sweep --help は git リポジトリ外でも rc 0 でログを作らない" \
  || bad "6.7: finish.sh cleanup --sweep --help が不正 (rc=$FIN_HELP_RC)"

# 6f: finish.sh cleanup --sweep 統合（dry-run → --apply）
FIN_OUT=""
FIN_RC=0
FIN_OUT="$(
  cd "$C6/repo" && \
  PATH="$MOCK_BIN:$PATH" \
  FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" \
  FF_DEV_TOOLKIT_STATE_DIR="$C6/state" \
  MOCK_GH_MODE=ok \
  MOCK_MERGED_JSON="$C6/merged-prs.json" \
  MOCK_OPEN_JSON="$C6/open-dash.json" \
  bash "$FINISH_SUT" cleanup --sweep 2>&1
)" || FIN_RC=$?
[ "$FIN_RC" -eq 0 ] && branch_exists "$C6/repo" feat/merged-oid \
  && assert_contains "$FIN_OUT" "CLEANUP_RC=0" "6.8: finish.sh cleanup --sweep (dry-run) が rc 0 で削除せず CLEANUP_RC=0 を返す" \
  || bad "6.8: finish.sh cleanup --sweep (dry-run) 失敗 (rc=$FIN_RC): $FIN_OUT"

FIN_OUT=""
FIN_RC=0
FIN_OUT="$(
  cd "$C6/repo" && \
  PATH="$MOCK_BIN:$PATH" \
  FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" \
  FF_DEV_TOOLKIT_STATE_DIR="$C6/state" \
  MOCK_GH_MODE=ok \
  MOCK_MERGED_JSON="$C6/merged-prs.json" \
  MOCK_OPEN_JSON="$C6/open-dash.json" \
  bash "$FINISH_SUT" cleanup --sweep --apply 2>&1
)" || FIN_RC=$?
[ "$FIN_RC" -eq 0 ] && ! branch_exists "$C6/repo" feat/merged-oid && branch_exists "$C6/repo" feat/unmerged-gone \
  && branch_exists "$C6/repo" "-e" \
  && assert_contains "$FIN_OUT" "RECOVERY_LOG=" "6.9: finish.sh cleanup --sweep --apply が安全条件ブランチのみ削除し RECOVERY_LOG を返す" \
  || bad "6.9: finish.sh cleanup --sweep --apply 失敗 (rc=$FIN_RC): $FIN_OUT"

# 6g: 2 巡目レビュー回帰（シンボリック ref・rebase 進行中・assume-unchanged・ディレクトリ残存 prunable・GH_REPO 不一致）
C6G="$WORK/case6g"
setup_fixture "$C6G"
# シンボリック ref が develop を指す場合
git -C "$C6G/repo" symbolic-ref refs/heads/sym-alias refs/heads/develop
git -C "$C6G/repo" config --local branch.sym-alias.remote origin
git -C "$C6G/repo" config --local branch.sym-alias.merge refs/heads/sym-alias-gone
# linked worktree で rebase 進行中を模擬（detached HEAD + rebase-merge/head-name）
WT6_REBASE="$C6G/wt-rebase"
git -C "$C6G/repo" worktree add -q --detach "$WT6_REBASE" feat/merged-oid
WT6_REBASE_GD="$(git -C "$WT6_REBASE" rev-parse --git-dir)"
mkdir -p "$WT6_REBASE_GD/rebase-merge"
printf 'refs/heads/feat/merged-oid\n' > "$WT6_REBASE_GD/rebase-merge/head-name"
# assume-unchanged 付き編集のある linked worktree
WT6_ASSUME="$C6G/wt-assume"
git -C "$C6G/repo" worktree add -q "$WT6_ASSUME" feat/merged-ancestor
git -C "$WT6_ASSUME" update-index --assume-unchanged ff.txt
printf 'hidden local edit\n' >> "$WT6_ASSUME/ff.txt"
# ディレクトリ残存だが .git ファイル欠損の prunable worktree
WT6_BROKEN="$C6G/wt-broken-dir"
git -C "$C6G/repo" worktree add -q --detach "$WT6_BROKEN" develop
rm -f "$WT6_BROKEN/.git"

run_sut "$SUT" "$C6G/repo" "$C6G/state" "$C6G/merged-prs.json" "$C6G/open-prs.json" ok --apply --prune-worktrees --remove-worktrees
branch_exists "$C6G/repo" develop && [ "$(git -C "$C6G/repo" symbolic-ref --quiet refs/heads/sym-alias 2>/dev/null || true)" = "refs/heads/develop" ] \
  && ok "6.10: シンボリック ref と参照先保護ブランチ develop が削除されず保持された" \
  || bad "6.10: シンボリック ref または参照先が破壊された"
branch_exists "$C6G/repo" feat/merged-oid && assert_contains "$RUN_OUT" "rebase / bisect 進行中" "6.11: rebase 進行中ブランチが detached HEAD 経由で削除されず保護された" \
  || bad "6.11: rebase 進行中ブランチが削除された"
[ -d "$WT6_ASSUME" ] && branch_exists "$C6G/repo" feat/merged-ancestor && assert_contains "$RUN_OUT" "assume-unchanged" "6.12: assume-unchanged 編集のある worktree が dirty 扱いとして保護された" \
  || bad "6.12: assume-unchanged worktree が削除された"
WT6G_LIST="$(git -C "$C6G/repo" worktree list --porcelain)"
grep -qF -- "wt-broken-dir" <<<"$WT6G_LIST" && assert_contains "$RUN_OUT" "ディレクトリ残存だが prunable" "6.13: ディレクトリ残存の prunable worktree が index 保護で prune されなかった" \
  || bad "6.13: ディレクトリ残存 prunable worktree が prune された"

# GH_REPO が origin と別リポジトリを指す場合は fail-closed (rc 2)
C6H="$WORK/case6h"
setup_fixture "$C6H"
git -C "$C6H/repo" remote set-url origin "https://github.com/example-org/repo-a.git"
RUN_OUT=""
RUN_RC=0
RUN_OUT="$(
  cd "$C6H/repo" && \
  PATH="$MOCK_BIN:$PATH" \
  FF_DEV_TOOLKIT_STATE_DIR="$C6H/state" \
  GH_REPO="example-org/repo-b" \
  MOCK_GH_MODE=ok \
  MOCK_MERGED_JSON="$C6H/merged-prs.json" \
  MOCK_OPEN_JSON="$C6H/open-prs.json" \
  bash "$SUT" --apply 2>&1
)" || RUN_RC=$?
[ "$RUN_RC" -eq 2 ] && branch_exists "$C6H/repo" feat/merged-oid && branch_exists "$C6H/repo" feat/merged-ancestor \
  && assert_contains "$RUN_OUT" "GH_REPO" "6.14: GH_REPO が origin と別リポジトリなら fail-closed (rc 2) で 1 本も削除しない" \
  || bad "6.14: GH_REPO 不一致が素通りした (rc=$RUN_RC)"

# 保護パターンの区切りは ':'。途中の空白は拒み、カンマなどで一致しないパターンは dry-run で名指しする
C6P="$WORK/case6p"
setup_fixture "$C6P"
run_protect() { # <FF_MERGE_CLEANUP_PROTECT_BRANCHES の値> [args...]
  local FF_MERGE_CLEANUP_PROTECT_BRANCHES="$1"
  export FF_MERGE_CLEANUP_PROTECT_BRANCHES
  shift
  run_sut "$SUT" "$C6P/repo" "$C6P/state" "$C6P/merged-prs.json" "$C6P/open-prs.json" ok "$@"
}
candidate_section() { awk '/^### 削除候補のローカルブランチ/ { f = 1 } /^### SKIP/ { f = 0 } f' <<<"$1"; }

for _p_mode in --dry-run --apply; do
  run_protect 'release/* feat/merged-oid' "$_p_mode"
  if [ "$RUN_RC" -eq 1 ] && branch_exists "$C6P/repo" release/1.0 && branch_exists "$C6P/repo" feat/merged-oid \
    && branch_exists "$C6P/repo" feat/merged-ancestor; then
    ok "6.15: 途中に空白がある保護パターンは rc 1 で止まり、1 本も削除しない（${_p_mode}）"
  else
    bad "6.15: 途中に空白がある保護パターンが素通りした（${_p_mode} rc=${RUN_RC}）"
  fi
  assert_contains "$RUN_OUT" "途中に空白があります: 'release/* feat/merged-oid'" "6.15b: 該当のパターンを名指しする（${_p_mode}）"
  assert_contains "$RUN_OUT" "区切りは ':'" "6.15c: 区切りが ':' だと知らせる（${_p_mode}）"
done
unset _p_mode

# 上の --apply が素通りした回でも、以降の判定が fixture の欠けで崩れないよう作り直す
C6P="$WORK/case6p-notice"
setup_fixture "$C6P"
# 比較の基準は「追加の保護なし」。カンマ区切りは release/* の保護も失うので、候補はこれと一致する
run_protect none
P_NONE_RC="$RUN_RC"
P_NONE_CANDIDATES="$(candidate_section "$RUN_OUT")"
assert_contains "$P_NONE_CANDIDATES" "release/1.0" "6.16: fixture: 追加の保護なしでは release/1.0 が候補になる（self-test）"
run_protect 'release/*,feat/merged-oid'
[ "$RUN_RC" -eq "$P_NONE_RC" ] && [ "$(candidate_section "$RUN_OUT")" = "$P_NONE_CANDIDATES" ] \
  && ok "6.17a: 一致しない保護パターンの名指しは、削除候補と終了コードを変えない" \
  || bad "6.17a: 名指しで削除候補か終了コードが変わった（rc=${RUN_RC}）"
assert_contains "$RUN_OUT" "保護パターン 'release/*,feat/merged-oid' に一致するブランチはありません（区切りは ':'" "6.17b: 一致しない保護パターンを dry-run で名指しする"
# 全角の空白が [[:space:]] に一致するのは UTF-8 ロケールだけなので、あればそれで回す（C では差が出ない）
P_UTF8="$(locale -a 2>/dev/null | awk '!d && /^(ja_JP|en_US|C)\.(UTF-8|utf8)$/ { print; d = 1 }')"
if LC_ALL="${P_UTF8:-C}" bash -c 'case "$1" in *[[:space:]]*) exit 0 ;; esac; exit 1' _ 'feat/全　角'; then
  ok "6.18: fixture: 選んだロケールでは [[:space:]] が全角の空白に一致する（self-test）"
else
  bad "6.18: fixture: [[:space:]] が全角の空白に一致するロケールが無く、6.18b が何も確かめていない（${P_UTF8:-UTF-8 ロケールなし}）"
fi
# 手元には無く、リモートにだけあるブランチ。これに一致するパターンも名指ししない
git -C "$C6P/repo" push -q origin develop:refs/heads/keep/remote-only
LC_ALL="${P_UTF8:-C}" run_protect 'release/*:feat/merged-oid:keep/*:feat/全　角'
assert_contains "$RUN_OUT" "SKIP: feat/merged-oid: 保護ブランチ" "6.18a: ':' で区切った指定は従来どおり保護する"
assert_contains "$RUN_OUT" "保護パターン 'feat/全　角' に一致するブランチはありません" "6.18b: ブランチ名に使える全角の空白は拒まない"
case "$RUN_OUT" in
  *"保護パターン 'release/*'"*|*"保護パターン 'feat/merged-oid'"*) bad "6.18c: 一致した保護パターンまで名指しした" ;;
  *) ok "6.18c: 一致した保護パターンは名指ししない" ;;
esac
case "$RUN_OUT" in
  *"保護パターン 'keep/*'"*) bad "6.18d: リモートにだけあるブランチに一致するパターンを名指しした" ;;
  *) ok "6.18d: リモートにだけあるブランチに一致するパターンは名指ししない" ;;
esac
run_protect 'release/*,feat/merged-oid' --apply
case "$RUN_OUT" in
  *"一致するブランチはありません"*) bad "6.19: --apply でも試し実行の案内を出した" ;;
  *) ok "6.19: 一致しない保護パターンの名指しは dry-run だけに出す" ;;
esac
# release/* に一致するブランチが無い状態で、明示した release/* は名指しし、未設定の既定は名指ししない
git -C "$C6P/repo" for-each-ref --format='%(refname:lstrip=2)' refs/heads/release/ | while IFS= read -r _rel; do
  git -C "$C6P/repo" branch -q -D "$_rel"
done
run_protect 'release/*'
assert_contains "$RUN_OUT" "保護パターン 'release/*' に一致するブランチはありません" "6.20a: 一致しなければ、明示した release/* も名指しする"
run_protect ''
case "$RUN_OUT" in
  *"一致するブランチはありません"*) bad "6.20b: 未設定（空）の既定パターンを名指しした" ;;
  *) ok "6.20b: 未設定（空）では既定の release/* を名指ししない" ;;
esac

echo "== Case 7: 空振り検出（mutation probe） =="
MUT_DIR="$WORK/mutants"
mkdir -p "$MUT_DIR/scripts"
cp -R "$PLUGIN_ROOT/scripts/lib" "$MUT_DIR/scripts/lib"
cp -R "$PLUGIN_ROOT/.claude-plugin" "$MUT_DIR/.claude-plugin"

# 変異 A: 既定 APPLY=0 を APPLY=1 に改変 → dry-run 実行でブランチが消えて赤になるはず
sed 's/^APPLY=0$/APPLY=1/' "$SUT" > "$MUT_DIR/scripts/mut-default-apply.sh"
! cmp -s "$SUT" "$MUT_DIR/scripts/mut-default-apply.sh" || bad "7.0a: 変異 A の生成に失敗"
CM1="$WORK/mut-case1"
setup_fixture "$CM1"
run_sut "$MUT_DIR/scripts/mut-default-apply.sh" "$CM1/repo" "$CM1/state" "$CM1/merged-prs.json" "$CM1/open-prs.json" ok
if ! branch_exists "$CM1/repo" feat/merged-oid; then
  ok "7.1: 変異 A（既定 APPLY=1）が dry-run 不変検査で検出される（ブランチ消失）"
else
  bad "7.1: 変異 A を検出できなかった"
fi

# 変異 B: GUARDS_OK チェックを無効化 → gh 認証切れ時に origin/<base> 祖先ブランチが消えて赤になるはず
sed 's/if \[ "\$GUARDS_OK" != "1" \]; then/if false; then/' "$SUT" > "$MUT_DIR/scripts/mut-no-guard.sh"
! cmp -s "$SUT" "$MUT_DIR/scripts/mut-no-guard.sh" || bad "7.0b: 変異 B の生成に失敗"
CM2="$WORK/mut-case2"
setup_fixture "$CM2"
run_sut "$MUT_DIR/scripts/mut-no-guard.sh" "$CM2/repo" "$CM2/state" "$CM2/merged-prs.json" "$CM2/open-prs.json" autherr --apply
if ! branch_exists "$CM2/repo" feat/merged-ancestor; then
  ok "7.2: 変異 B（GUARDS_OK 無効化）が gh 認証切れ fail-closed 検査で検出される"
else
  bad "7.2: 変異 B を検出できなかった"
fi

# 変異 C: dirty 判定を無効化 → rc 0 のまま dirty worktree の除外表示が消えて赤になるはず
sed 's/elif \[ -n "\$wt_status_out" \]; then/elif false; then/' "$SUT" > "$MUT_DIR/scripts/mut-no-dirty.sh"
! cmp -s "$SUT" "$MUT_DIR/scripts/mut-no-dirty.sh" || bad "7.0c: 変異 C の生成に失敗"
CM3="$WORK/mut-case3"
setup_fixture "$CM3"
WTM3="$CM3/wt-dirty"
git -C "$CM3/repo" worktree add -q "$WTM3" feat/merged-oid
printf 'dirty\n' > "$WTM3/dirty.txt"
run_sut "$MUT_DIR/scripts/mut-no-dirty.sh" "$CM3/repo" "$CM3/state" "$CM3/merged-prs.json" "$CM3/open-prs.json" ok
if [ "$RUN_RC" -eq 0 ]; then
  case "$RUN_OUT" in
    *"状態: dirty | ブランチ: feat/merged-oid | 判定: SKIP (dirty"*)
      bad "7.3: 変異 C を検出できなかった"
      ;;
    *)
      ok "7.3: 変異 C（dirty 除外無効化）が rc 0 のまま worktree 棚卸し検査で検出される"
      ;;
  esac
else
  bad "7.3: 変異 C が構文エラー等で異常終了した (rc=$RUN_RC)"
fi

echo "== Case 8: 応答しないリモートでの --fetch =="
STALL_PY="$SCRIPT_DIR/../lib/stalling-git-server.py"
C8="$WORK/case8"
setup_fixture "$C8"
mkdir -p "$C8/srv/repos"
echo all > "$C8/srv/mode"
python3 "$STALL_PY" serve "$C8/srv" &
STALL_PID=$!
until [ -s "$C8/srv/port" ]; do
  kill -0 "$STALL_PID" 2>/dev/null || { bad "8.0: 応答しないサーバーを起動できない"; exit 1; }
  sleep 0.1
done
git -C "$C8/repo" remote set-url origin "http://127.0.0.1:$(cat "$C8/srv/port")/origin.git"
stall_wrapper() { # <対象のスクリプト>
  printf '%s\n' '#!/usr/bin/env bash' \
    "no_proxy=127.0.0.1 GIT_HTTP_LOW_SPEED_TIME=4 exec python3 '$STALL_PY' run 15 bash '$1' \"\$@\"" > "$C8/wrapper.sh"
}
stall_wrapper "$SUT"
run_sut "$C8/wrapper.sh" "$C8/repo" "$C8/state" "$C8/merged-prs.json" "$C8/open-prs.json" ok --apply --fetch
if [ "$RUN_RC" -eq 1 ] && branch_exists "$C8/repo" feat/merged-oid; then
  assert_contains "$RUN_OUT" "git fetch --prune origin に失敗しました" "8.1: 応答が無ければ、何も消さずに rc 1 で終わる"
else
  bad "8.1: 応答しないリモートの --fetch が期待どおりに終わらない (rc=$RUN_RC)"
fi
sed 's/^    ff_git_network_limits$/    :/' "$SUT" > "$MUT_DIR/scripts/mut-no-net-limit.sh"
! cmp -s "$SUT" "$MUT_DIR/scripts/mut-no-net-limit.sh" || bad "8.2a: 上限を付けない変異の生成に失敗"
stall_wrapper "$MUT_DIR/scripts/mut-no-net-limit.sh"
run_sut "$C8/wrapper.sh" "$C8/repo" "$C8/state" "$C8/merged-prs.json" "$C8/open-prs.json" ok --apply --fetch
if [ "$RUN_RC" -eq 124 ]; then
  ok "8.2: 上限を付けない変異は、止まり続けて期限で打ち切られる"
else
  bad "8.2: 上限を付けない変異を検出できなかった (rc=$RUN_RC)"
fi
kill "$STALL_PID" 2>/dev/null || true
wait "$STALL_PID" 2>/dev/null || true

echo ""
echo "=== sweep-merged-branches: ${PASS} passed, ${FAIL} failed ==="
FF_REACHED_END=1
[ "$FAIL" -eq 0 ]
