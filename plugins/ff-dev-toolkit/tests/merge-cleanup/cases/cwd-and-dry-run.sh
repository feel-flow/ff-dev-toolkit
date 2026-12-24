# shellcheck shell=bash
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# 項目 45・46: linked worktree からの起動と dry-run / --help
#
# verify.sh から source される（ok / bad / TMP / TARGET / MOCK / PLUGIN_ROOT / SCRIPT_DIR を共有）。
# 読む順序は verify.sh の一覧が正本で、前の cases の fixture と関数を後ろの cases が使う（Issue `#2697`）。

# ---- 45. (Issue `#3054`: linked worktree cwd) 対象 PR 自身の worktree からの起動 -
#
# gh pr merge を PR の linked worktree で実行した直後、同じ worktree で cleanup を呼ぶ動線。
# PR が MERGED・clean・git fetch origin <base> 成功の 3 条件を満たせば、origin/<base> の
# detached HEAD へ切り替えて switch なし掃除モードで完走する（他 worktree の base には触れない）。
# 未コミット変更や fetch 失敗時は破壊的処理の前に中断し、main tree への cd ではなく
# この worktree で detach して再実行するコマンドを示す。

echo ""
echo "== (linked worktree cwd) 対象 PR 自身の worktree からの起動 =="

# 前段の状態に依存しないよう、呼び出し元 worktree を detach して develop を空ける
git -C "$CALLER" switch -q --detach
git -C "$BASE_OWNER" switch -q develop
git -C "$BASE_OWNER" fetch -q --prune origin
git -C "$BASE_OWNER" pull -q --ff-only origin develop

# 独立した origin + main + linked worktree を用意し、PR head の固有コミットと
# origin/develop の先行コミットを分離して「fetch + detach で最新 origin/develop へ動く」
# ことと、strict rc=0 完走を確実に検証する。
AC1_ORIGIN="$TMP/ac1-origin.git"
AC1_MAIN="$TMP/ac1-main"
AC1_ADV="$TMP/ac1-advancer"
AC1_WT="$TMP/wt-60"
OWN_BRANCH='feature/#60-own-worktree'

git init -q --bare "$AC1_ORIGIN"
git -C "$AC1_ORIGIN" symbolic-ref HEAD refs/heads/develop
ff_git_fixture_init "$AC1_MAIN"
git -C "$AC1_MAIN" config commit.gpgsign false
git -C "$AC1_MAIN" checkout -q -b develop
printf 'base-v1\n' > "$AC1_MAIN/base.txt"
git -C "$AC1_MAIN" add base.txt
git -C "$AC1_MAIN" commit -qm 'base v1'
git -C "$AC1_MAIN" remote add origin "$AC1_ORIGIN"
git -C "$AC1_MAIN" push -q -u origin develop
OID_AC1_BASE_OLD="$(git -C "$AC1_MAIN" rev-parse develop)"

git -C "$AC1_MAIN" checkout -q -b "$OWN_BRANCH" develop
printf 'pr-change\n' > "$AC1_MAIN/pr60.txt"
git -C "$AC1_MAIN" add pr60.txt
git -C "$AC1_MAIN" commit -qm 'pr 60 commit'
OID_OWN60="$(git -C "$AC1_MAIN" rev-parse "$OWN_BRANCH")"
git -C "$AC1_MAIN" push -q -u origin "$OWN_BRANCH"
git -C "$AC1_MAIN" checkout -q develop
git -C "$AC1_MAIN" worktree add -q "$AC1_WT" "$OWN_BRANCH"

# 別 clone から origin/develop を 1 コミット先行させる（AC1_MAIN の refs/remotes/origin/develop は古いまま）
git clone -q "$AC1_ORIGIN" "$AC1_ADV"
ff_git_fixture_init "$AC1_ADV"
git -C "$AC1_ADV" config commit.gpgsign false
git -C "$AC1_ADV" checkout -q develop
printf 'base-v2\n' > "$AC1_ADV/base.txt"
git -C "$AC1_ADV" add base.txt
git -C "$AC1_ADV" commit -qm 'base v2'
OID_AC1_BASE_NEW="$(git -C "$AC1_ADV" rev-parse develop)"
git -C "$AC1_ADV" push -q origin develop

cat > "$MOCK/pr_view_60.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$OWN_BRANCH",
  "headRefOid": "$OID_OWN60",
  "baseRefName": "develop",
  "title": "started from the PR own worktree",
  "isCrossRepository": false
}
JSON

jq --arg oid "$OID_OWN60" --arg name "$OWN_BRANCH" \
  '. + [{"headRefName": $name, "headRefOid": $oid, "isCrossRepository": false}]' \
  "$MOCK/pr_list_merged.json" > "$TMP/pr_list_merged.60.json"
mv "$TMP/pr_list_merged.60.json" "$MOCK/pr_list_merged.json"

# 45.1a dry-run: clean な linked worktree からの dry-run は fetch も detach も削除も行わず、detach 予定と元のブランチ名・未取得警告を出す
set +e
( cd "$AC1_WT" && PATH="$MOCK:$PATH" bash "$TARGET" --dry-run 60 ) > "$TMP/run-own-wt-dry.log" 2>&1
EXIT_OWN_WT_DRY=$?
set -e
if [ "$EXIT_OWN_WT_DRY" -eq 0 ] \
  && grep -q "マージ後 Cleanup 結果" "$TMP/run-own-wt-dry.log" \
  && grep -qF "呼び出し元 worktree の detach: （dry-run。実行時は元のブランチ ${OWN_BRANCH} から origin/develop の detached HEAD へ切り替えて続行）" "$TMP/run-own-wt-dry.log" \
  && grep -qF "削除対象の[gone] ローカルブランチ: 1 本 (${OWN_BRANCH})" "$TMP/run-own-wt-dry.log" \
  && grep -qF "削除対象のworktree: 0 個" "$TMP/run-own-wt-dry.log" \
  && grep -qF "リモート origin/develop (${OID_AC1_BASE_NEW}) はローカルに未取得のため" "$TMP/run-own-wt-dry.log" \
  && grep -q "switch なし掃除モード" "$TMP/run-own-wt-dry.log" \
  && [ "$(git -C "$AC1_WT" rev-parse refs/remotes/origin/develop)" = "$OID_AC1_BASE_OLD" ] \
  && [ "$(git -C "$AC1_WT" rev-parse HEAD)" = "$OID_OWN60" ] \
  && [ "$(git -C "$AC1_WT" branch --show-current)" = "$OWN_BRANCH" ] \
  && [ "$(git -C "$AC1_MAIN" branch --show-current)" = "develop" ] \
  && [ "$(git -C "$AC1_MAIN" rev-parse HEAD)" = "$OID_AC1_BASE_OLD" ] \
  && git -C "$AC1_ORIGIN" show-ref -q "refs/heads/$OWN_BRANCH" \
  && git -C "$AC1_MAIN" show-ref -q "refs/heads/$OWN_BRANCH"; then
  ok "対象 PR の clean な linked worktree からの --dry-run は fetch・detach・削除を行わず、detach 予定・元のブランチ名・未取得 base 警告を出す"
else
  bad "対象 PR の clean な linked worktree からの --dry-run が期待どおりでない (exit=${EXIT_OWN_WT_DRY})"
  tail -30 "$TMP/run-own-wt-dry.log" >&2
fi

# 45.1 AC1: clean な linked worktree からの通常実行は先行する origin/<base> を fetch して detach し、switch なし掃除モードで strict rc=0 完走する
set +e
( cd "$AC1_WT" && PATH="$MOCK:$PATH" bash "$TARGET" 60 ) > "$TMP/run-own-wt.log" 2>&1
EXIT_OWN_WT=$?
set -e
OWN_WT_HEAD_AFTER="$(git -C "$AC1_WT" rev-parse HEAD 2>/dev/null || true)"
if [ "$EXIT_OWN_WT" -eq 0 ] \
  && [ -z "$(git -C "$AC1_WT" branch --show-current)" ] \
  && [ "$OWN_WT_HEAD_AFTER" = "$OID_AC1_BASE_NEW" ] \
  && [ "$OWN_WT_HEAD_AFTER" != "$OID_OWN60" ] \
  && [ "$OWN_WT_HEAD_AFTER" != "$OID_AC1_BASE_OLD" ] \
  && [ "$(git -C "$AC1_MAIN" branch --show-current)" = "develop" ] \
  && [ "$(git -C "$AC1_MAIN" rev-parse HEAD)" = "$OID_AC1_BASE_OLD" ] \
  && grep -q "マージ後 Cleanup 結果" "$TMP/run-own-wt.log" \
  && grep -q "呼び出し元 worktree の detach:" "$TMP/run-own-wt.log" \
  && grep -qF "origin/develop の detached HEAD" "$TMP/run-own-wt.log" \
  && grep -qF "元のブランチ: ${OWN_BRANCH}" "$TMP/run-own-wt.log" \
  && grep -q "switch なし掃除モード" "$TMP/run-own-wt.log" \
  && ! git -C "$AC1_ORIGIN" show-ref -q "refs/heads/$OWN_BRANCH" \
  && ! git -C "$AC1_MAIN" show-ref -q "refs/heads/$OWN_BRANCH" \
  && [ -d "$AC1_WT" ]; then
  ok "AC1: clean な linked worktree からの起動は先行した origin/develop を fetch して detach し、switch なし掃除モードで strict rc=0 完走する"
else
  bad "AC1: clean な linked worktree からの起動が期待どおりでない (exit=${EXIT_OWN_WT}, head=${OWN_WT_HEAD_AFTER}, want=${OID_AC1_BASE_NEW})"
  tail -30 "$TMP/run-own-wt.log" >&2
fi
git -C "$AC1_MAIN" worktree remove "$AC1_WT"

# 45.1b --no-overwrite-ignore 保護: origin/<base> が追跡するファイルを PR head 側で gitignore + untracked に置いている場合、上書きせず中断する
IGN_BRANCH='feature/#60c-ignore-protect'
IGN_WT="$TMP/wt-60c"
git -C "$AC1_ADV" checkout -q develop
printf 'tracked-in-base\n' > "$AC1_ADV/local-secret.env"
git -C "$AC1_ADV" add local-secret.env
git -C "$AC1_ADV" commit -qm 'base tracks local-secret.env'
git -C "$AC1_ADV" push -q origin develop

git -C "$AC1_MAIN" checkout -q -b "$IGN_BRANCH" "$OID_AC1_BASE_OLD"
printf 'local-secret.env\n' > "$AC1_MAIN/.gitignore"
git -C "$AC1_MAIN" add .gitignore
git -C "$AC1_MAIN" commit -qm 'ignore local-secret.env'
OID_IGN60C="$(git -C "$AC1_MAIN" rev-parse "$IGN_BRANCH")"
git -C "$AC1_MAIN" push -q -u origin "$IGN_BRANCH"
git -C "$AC1_MAIN" checkout -q develop
git -C "$AC1_MAIN" worktree add -q "$IGN_WT" "$IGN_BRANCH"
printf 'LOCAL_SECRET_KEEP=1\n' > "$IGN_WT/local-secret.env"

cat > "$MOCK/pr_view_60.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$IGN_BRANCH",
  "headRefOid": "$OID_IGN60C",
  "baseRefName": "develop",
  "title": "protect ignored file on auto detach",
  "isCrossRepository": false
}
JSON

set +e
( cd "$IGN_WT" && PATH="$MOCK:$PATH" bash "$TARGET" 60 ) > "$TMP/run-ign-protect.log" 2>&1
EXIT_IGN_PROT=$?
set -e
if [ "$EXIT_IGN_PROT" -eq 1 ] \
  && [ -f "$IGN_WT/local-secret.env" ] \
  && [ "$(cat "$IGN_WT/local-secret.env")" = "LOCAL_SECRET_KEEP=1" ] \
  && [ "$(git -C "$IGN_WT" branch --show-current)" = "$IGN_BRANCH" ] \
  && git -C "$AC1_ORIGIN" show-ref -q "refs/heads/$IGN_BRANCH" \
  && git -C "$AC1_MAIN" show-ref -q "refs/heads/$IGN_BRANCH" \
  && ! grep -q "マージ後 Cleanup 結果" "$TMP/run-ign-protect.log"; then
  ok "自動 detach の git switch --no-overwrite-ignore が untracked な gitignore 済みファイルの上書きを防いで中断する"
else
  bad "gitignore 済みファイルの保護が期待どおりでない (exit=${EXIT_IGN_PROT})"
  tail -30 "$TMP/run-ign-protect.log" >&2
fi
rm -f "$IGN_WT/local-secret.env"
git -C "$AC1_MAIN" worktree remove "$IGN_WT"

# 45.2 AC4: main tree からの起動は完走し、対象 worktree ごと掃除する。base を保持する別 worktree は
# 動かさず、main tree 側を origin/<base> へ detach する（Issue `#3244`）
OWN_MAIN_BRANCH='feature/#60b-own-main'
OWN_MAIN_WT="$TMP/wt-60b"
git -C "$BASE_OWNER" branch -q "$OWN_MAIN_BRANCH" develop
OID_OWN60B="$(git -C "$BASE_OWNER" rev-parse "$OWN_MAIN_BRANCH")"
git -C "$BASE_OWNER" push -q --no-verify -u origin "$OWN_MAIN_BRANCH"
git -C "$BASE_OWNER" worktree add -q "$OWN_MAIN_WT" "$OWN_MAIN_BRANCH"

cat > "$MOCK/pr_view_60.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$OWN_MAIN_BRANCH",
  "headRefOid": "$OID_OWN60B",
  "baseRefName": "develop",
  "title": "started from main tree",
  "isCrossRepository": false
}
JSON

jq --arg oid "$OID_OWN60B" --arg name "$OWN_MAIN_BRANCH" \
  '. + [{"headRefName": $name, "headRefOid": $oid, "isCrossRepository": false}]' \
  "$MOCK/pr_list_merged.json" > "$TMP/pr_list_merged.60b.json"
mv "$TMP/pr_list_merged.60b.json" "$MOCK/pr_list_merged.json"

set +e
( cd "$CALLER" && PATH="$MOCK:$PATH" bash "$TARGET" 60 ) > "$TMP/run-own-main.log" 2>&1
EXIT_OWN_MAIN=$?
set -e
if exit_is_complete "$EXIT_OWN_MAIN" \
  && grep -q "マージ後 Cleanup 結果" "$TMP/run-own-main.log" \
  && grep -q "呼び出し元 worktree の detach: origin/develop の detached HEAD へ切り替え済み" "$TMP/run-own-main.log" \
  && [ "$(git -C "$BASE_OWNER" branch --show-current)" = "develop" ] \
  && ! remote_has "$OWN_MAIN_BRANCH" \
  && ! git -C "$BASE_OWNER" show-ref -q "refs/heads/$OWN_MAIN_BRANCH" \
  && [ ! -d "$OWN_MAIN_WT" ]; then
  ok "AC4: main tree からの起動は base 保持 worktree を動かさずに完走し、対象 worktree とブランチを削除する"
else
  bad "AC4: main tree からの起動が期待どおりでない (exit=${EXIT_OWN_MAIN})"
  tail -25 "$TMP/run-own-main.log" >&2
fi

# 45.3 AC2: 同じ linked worktree に未コミット変更がある場合は detach せず中断し、この worktree で detach するコマンドを案内する（main tree への cd を出さない）
git -C "$CALLER" switch -q --detach
git -C "$BASE_OWNER" switch -q develop
DIRTY_OWN_BRANCH='feature/#61-dirty-own-wt'
DIRTY_OWN_WT="$TMP/wt-61-dirty"
git -C "$BASE_OWNER" branch -q "$DIRTY_OWN_BRANCH" develop
OID_DIRTY61="$(git -C "$BASE_OWNER" rev-parse "$DIRTY_OWN_BRANCH")"
git -C "$BASE_OWNER" push -q --no-verify -u origin "$DIRTY_OWN_BRANCH"
git -C "$BASE_OWNER" worktree add -q "$DIRTY_OWN_WT" "$DIRTY_OWN_BRANCH"
echo dirty-wip > "$DIRTY_OWN_WT/wip.txt"

cat > "$MOCK/pr_view_61.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$DIRTY_OWN_BRANCH",
  "headRefOid": "$OID_DIRTY61",
  "baseRefName": "develop",
  "title": "started from dirty linked worktree",
  "isCrossRepository": false
}
JSON

set +e
( cd "$DIRTY_OWN_WT" && PATH="$MOCK:$PATH" bash "$TARGET" 61 ) > "$TMP/run-dirty-own-wt.log" 2>&1
EXIT_DIRTY_OWN=$?
set -e
if [ "$EXIT_DIRTY_OWN" -eq 1 ] \
  && grep -qF "git fetch origin +refs/heads/develop:refs/remotes/origin/develop && git switch --no-overwrite-ignore --detach refs/remotes/origin/develop && bash " "$TMP/run-dirty-own-wt.log" \
  && ! grep -qF "cd $CALLER" "$TMP/run-dirty-own-wt.log" \
  && ! grep -q "main tree で実行し直してください" "$TMP/run-dirty-own-wt.log" \
  && ! grep -q "マージ後 Cleanup 結果" "$TMP/run-dirty-own-wt.log" \
  && remote_has "$DIRTY_OWN_BRANCH" \
  && [ -d "$DIRTY_OWN_WT" ] \
  && [ "$(git -C "$DIRTY_OWN_WT" branch --show-current)" = "$DIRTY_OWN_BRANCH" ] \
  && [ "$(git -C "$BASE_OWNER" branch --show-current)" = "develop" ]; then
  ok "AC2: 未コミット変更がある linked worktree は detach せず破壊処理前に中断し、この worktree で detach 再実行する案内を出す（main tree への cd なし）"
else
  bad "AC2: dirty な linked worktree からの起動が期待どおりでない (exit=${EXIT_DIRTY_OWN})"
  tail -30 "$TMP/run-dirty-own-wt.log" >&2
fi

# 45.3b --dry-run + --worktree-branch 付きで中断した案内は全 CLI オプションを保持し、--dry-run なしの本番コマンドを出さない
set +e
( cd "$DIRTY_OWN_WT" && PATH="$MOCK:$PATH" bash "$TARGET" --dry-run --detach-base-worktree --worktree-branch extra/wt-keep 61 ) > "$TMP/run-dirty-dry-flags.log" 2>&1
EXIT_DIRTY_DRY=$?
set -e
if [ "$EXIT_DIRTY_DRY" -eq 1 ] \
  && grep -qE '^  bash .+ --dry-run --detach-base-worktree --worktree-branch extra/wt-keep 61$' "$TMP/run-dirty-dry-flags.log" \
  && grep -qF "git fetch origin +refs/heads/develop:refs/remotes/origin/develop && git switch --no-overwrite-ignore --detach refs/remotes/origin/develop && bash " "$TMP/run-dirty-dry-flags.log" \
  && grep -qE '&& bash .+ --dry-run --detach-base-worktree --worktree-branch extra/wt-keep 61$' "$TMP/run-dirty-dry-flags.log" \
  && ! grep -qE 'bash [^[:space:]]+ 61$' "$TMP/run-dirty-dry-flags.log"; then
  ok "dirty 中断時の再実行案内が --dry-run / --worktree-branch 等の元の CLI オプションを保持する"
else
  bad "dirty 中断時の再実行案内が元の CLI オプションを保持していない (exit=${EXIT_DIRTY_DRY})"
  tail -25 "$TMP/run-dirty-dry-flags.log" >&2
fi

# 45.4b 空白入りスクリプトパス + メタ文字入り baseRefName の案内行が eval で 1 語ずつリテラル復元される
SPACE_SCRIPT_DIR="$TMP/script dir with space"
stage_cleanup_mutant "$SPACE_SCRIPT_DIR"
META_BASE="release/q'base\$x"
cat > "$MOCK/pr_view_61.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$DIRTY_OWN_BRANCH",
  "headRefOid": "$OID_DIRTY61",
  "baseRefName": "release/q'base\$x",
  "title": "shell quoting in detach guidance",
  "isCrossRepository": false
}
JSON

set +e
( cd "$DIRTY_OWN_WT" && PATH="$MOCK:$PATH" bash "$SPACE_SCRIPT_DIR/merge-cleanup.sh" --worktree-branch "extra/wt'1" 61 ) > "$TMP/run-quote-guide.log" 2>&1
EXIT_QUOTE_GUIDE=$?
set -e
GUIDE_CMD="$(grep -E '^  git fetch origin ' "$TMP/run-quote-guide.log" | head -n 1 | sed 's/^  //')"
rm -f "$TMP/quote-git.args" "$TMP/quote-bash.args"
QUOTE_EVAL_OK=0
if [ "$EXIT_QUOTE_GUIDE" -eq 1 ] && [ -n "$GUIDE_CMD" ]; then
  if (
    x='SHOULD_NOT_EXPAND'
    export x
    git() { printf '%s\n' "$@" >> "$TMP/quote-git.args"; printf '%s\n' '---' >> "$TMP/quote-git.args"; }
    bash() { printf '%s\n' "$@" >> "$TMP/quote-bash.args"; }
    eval "$GUIDE_CMD"
  ); then
    EXPECTED_GIT="$(printf '%s\n' \
      fetch origin "+refs/heads/${META_BASE}:refs/remotes/origin/${META_BASE}" '---' \
      switch --no-overwrite-ignore --detach "refs/remotes/origin/${META_BASE}" '---')"
    EXPECTED_BASH="$(printf '%s\n' \
      "${SPACE_SCRIPT_DIR}/merge-cleanup.sh" --worktree-branch "extra/wt'1" 61)"
    if [ "$(cat "$TMP/quote-git.args")" = "$EXPECTED_GIT" ] \
      && [ "$(cat "$TMP/quote-bash.args")" = "$EXPECTED_BASH" ]; then
      QUOTE_EVAL_OK=1
    fi
  fi
fi
if [ "$QUOTE_EVAL_OK" -eq 1 ]; then
  ok "空白入りスクリプトパスとメタ文字入り baseRefName / --worktree-branch の再実行案内が eval でリテラル復元される"
else
  bad "再実行案内のシェル引用が eval でリテラル復元されない (exit=${EXIT_QUOTE_GUIDE}, cmd=${GUIDE_CMD})"
  tail -20 "$TMP/run-quote-guide.log" >&2
fi

rm -f "$DIRTY_OWN_WT/wip.txt"
git -C "$BASE_OWNER" worktree remove "$DIRTY_OWN_WT"
git -C "$BASE_OWNER" branch -q -D "$DIRTY_OWN_BRANCH"
git -C "$BASE_OWNER" push -q --no-verify origin --delete "$DIRTY_OWN_BRANCH"

# 45.4 AC3: git fetch origin <base> が失敗する場合は detach せず中断し、原因を出す
FETCH_FAIL_BRANCH='feature/#62-fetch-fail'
FETCH_FAIL_MAIN="$TMP/fetch-fail-main"
FETCH_FAIL_WT="$TMP/wt-62-fetch-fail"
git -C "$BASE_OWNER" branch -q "$FETCH_FAIL_BRANCH" develop
OID_FF62="$(git -C "$BASE_OWNER" rev-parse "$FETCH_FAIL_BRANCH")"
git -C "$BASE_OWNER" push -q --no-verify -u origin "$FETCH_FAIL_BRANCH"
git clone -q "$TMP/origin.git" "$FETCH_FAIL_MAIN"
git -C "$FETCH_FAIL_MAIN" branch -q "$FETCH_FAIL_BRANCH" "origin/$FETCH_FAIL_BRANCH"
git -C "$FETCH_FAIL_MAIN" worktree add -q "$FETCH_FAIL_WT" "$FETCH_FAIL_BRANCH"
git -C "$FETCH_FAIL_MAIN" remote set-url origin "$TMP/nonexistent-origin.git"

cat > "$MOCK/pr_view_62.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$FETCH_FAIL_BRANCH",
  "headRefOid": "$OID_FF62",
  "baseRefName": "develop",
  "title": "git fetch fails before detach",
  "isCrossRepository": false
}
JSON

set +e
( cd "$FETCH_FAIL_WT" && PATH="$MOCK:$PATH" bash "$TARGET" 62 ) > "$TMP/run-fetch-fail.log" 2>&1
EXIT_FETCH_FAIL=$?
set -e
if [ "$EXIT_FETCH_FAIL" -eq 1 ] \
  && grep -q "git fetch origin develop に失敗しました" "$TMP/run-fetch-fail.log" \
  && grep -q "原因:" "$TMP/run-fetch-fail.log" \
  && grep -qF "git fetch origin +refs/heads/develop:refs/remotes/origin/develop && git switch --no-overwrite-ignore --detach refs/remotes/origin/develop && bash " "$TMP/run-fetch-fail.log" \
  && ! grep -q "main tree で実行し直してください" "$TMP/run-fetch-fail.log" \
  && ! grep -q "マージ後 Cleanup 結果" "$TMP/run-fetch-fail.log" \
  && remote_has "$FETCH_FAIL_BRANCH" \
  && [ -d "$FETCH_FAIL_WT" ] \
  && [ "$(git -C "$FETCH_FAIL_WT" branch --show-current)" = "$FETCH_FAIL_BRANCH" ]; then
  ok "AC3: git fetch origin <base> 失敗時は detach せず破壊処理前に中断し、原因と再実行コマンドを出す"
else
  bad "AC3: git fetch 失敗時の挙動が期待どおりでない (exit=${EXIT_FETCH_FAIL})"
  tail -30 "$TMP/run-fetch-fail.log" >&2
fi
git -C "$BASE_OWNER" branch -q -D "$FETCH_FAIL_BRANCH"
git -C "$BASE_OWNER" push -q --no-verify origin --delete "$FETCH_FAIL_BRANCH"

# 45.5 remote.origin.fetch 設定済み bare main + clean linked worktree でも detach してローカル [gone] まで掃除完走する
BARE_BRANCH='feature/#62b-bare-main'
BARE_MAIN="$TMP/bare-main.git"
BARE_WT="$TMP/wt-62b"
git -C "$BASE_OWNER" branch -q "$BARE_BRANCH" develop
OID_BARE62B="$(git -C "$BASE_OWNER" rev-parse "$BARE_BRANCH")"
git -C "$BASE_OWNER" push -q --no-verify -u origin "$BARE_BRANCH"
git clone -q --bare "$TMP/origin.git" "$BARE_MAIN"
git -C "$BARE_MAIN" remote remove origin
git -C "$BARE_MAIN" remote add origin "$TMP/origin.git"
git -C "$BARE_MAIN" fetch -q origin
git -C "$BARE_MAIN" branch --set-upstream-to="origin/$BARE_BRANCH" "$BARE_BRANCH" >/dev/null
git -C "$BARE_MAIN" worktree add -q "$BARE_WT" "$BARE_BRANCH"

cat > "$MOCK/pr_view_62.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$BARE_BRANCH",
  "headRefOid": "$OID_BARE62B",
  "baseRefName": "develop",
  "title": "clean linked worktree of bare main repo",
  "isCrossRepository": false
}
JSON

jq --arg oid "$OID_BARE62B" --arg name "$BARE_BRANCH" \
  '. + [{"headRefName": $name, "headRefOid": $oid, "isCrossRepository": false}]' \
  "$MOCK/pr_list_merged.json" > "$TMP/pr_list_merged.62b.json"
mv "$TMP/pr_list_merged.62b.json" "$MOCK/pr_list_merged.json"

set +e
( cd "$BARE_WT" && PATH="$MOCK:$PATH" bash "$TARGET" 62 ) > "$TMP/run-bare-main.log" 2>&1
EXIT_BARE_MAIN=$?
set -e
if exit_is_complete "$EXIT_BARE_MAIN" \
  && [ -z "$(git -C "$BARE_WT" branch --show-current)" ] \
  && grep -q "呼び出し元 worktree の detach:" "$TMP/run-bare-main.log" \
  && grep -qF "元のブランチ: ${BARE_BRANCH}" "$TMP/run-bare-main.log" \
  && ! remote_has "$BARE_BRANCH" \
  && ! git -C "$BARE_MAIN" show-ref -q "refs/heads/$BARE_BRANCH" \
  && [ -d "$BARE_WT" ]; then
  ok "remote.origin.fetch 設定済み bare main + clean linked worktree で detach してローカル [gone] まで掃除完走する"
else
  bad "bare main + clean linked worktree からの起動が期待どおりでない (exit=${EXIT_BARE_MAIN})"
  tail -30 "$TMP/run-bare-main.log" >&2
fi
git -C "$BASE_OWNER" branch -q -D "$BARE_BRANCH" 2>/dev/null || true

# 45.5b remote.origin.fetch 未設定・refs/remotes/origin/develop 不在の素の bare clone で、
# (1) 明示 refspec による自動 detach が refs/remotes/origin/develop を生成して最新 base へ移る
# (2) dirty 中断で出力された案内コマンドをそのまま実行しても bare clone で完走する
BARE_NF_ORIGIN="$TMP/bare-nofetch-origin.git"
BARE_NF_SEED="$TMP/bare-nofetch-seed"
BARE_NF_MAIN="$TMP/bare-nofetch-main.git"
BARE_NF_WT="$TMP/wt-62c-nofetch"
BARE_NF_MAIN2="$TMP/bare-nofetch-main2.git"
BARE_NF_WT2="$TMP/wt-62d-nofetch-guide"
BARE_NF_BRANCH='feature/#62c-bare-nofetch'
BARE_NF_BRANCH2='feature/#62d-bare-nofetch-guide'

git init -q --bare "$BARE_NF_ORIGIN"
git -C "$BARE_NF_ORIGIN" symbolic-ref HEAD refs/heads/develop
ff_git_fixture_init "$BARE_NF_SEED"
git -C "$BARE_NF_SEED" config commit.gpgsign false
git -C "$BARE_NF_SEED" checkout -q -b develop
printf 'nf-v1\n' > "$BARE_NF_SEED/nf.txt"
git -C "$BARE_NF_SEED" add nf.txt
git -C "$BARE_NF_SEED" commit -qm 'nf v1'
git -C "$BARE_NF_SEED" remote add origin "$BARE_NF_ORIGIN"
git -C "$BARE_NF_SEED" push -q -u origin develop
git -C "$BARE_NF_SEED" branch -q "$BARE_NF_BRANCH" develop
git -C "$BARE_NF_SEED" branch -q "$BARE_NF_BRANCH2" develop
OID_BNF1="$(git -C "$BARE_NF_SEED" rev-parse "$BARE_NF_BRANCH")"
OID_BNF2="$(git -C "$BARE_NF_SEED" rev-parse "$BARE_NF_BRANCH2")"
git -C "$BARE_NF_SEED" push -q origin "$BARE_NF_BRANCH" "$BARE_NF_BRANCH2"

git clone -q --bare "$BARE_NF_ORIGIN" "$BARE_NF_MAIN"
git clone -q --bare "$BARE_NF_ORIGIN" "$BARE_NF_MAIN2"
# origin/develop を 1 コミット先行させる（bare clone 側には refs/remotes/origin/* 自体が存在しない）
printf 'nf-v2\n' > "$BARE_NF_SEED/nf.txt"
git -C "$BARE_NF_SEED" add nf.txt
git -C "$BARE_NF_SEED" commit -qm 'nf v2'
OID_BNF_NEW="$(git -C "$BARE_NF_SEED" rev-parse develop)"
git -C "$BARE_NF_SEED" push -q origin develop

git -C "$BARE_NF_MAIN" worktree add -q "$BARE_NF_WT" "$BARE_NF_BRANCH"
git -C "$BARE_NF_MAIN2" worktree add -q "$BARE_NF_WT2" "$BARE_NF_BRANCH2"

cat > "$MOCK/pr_view_62.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$BARE_NF_BRANCH",
  "headRefOid": "$OID_BNF1",
  "baseRefName": "develop",
  "title": "bare clone without remote.origin.fetch auto detach",
  "isCrossRepository": false
}
JSON

set +e
( cd "$BARE_NF_WT" && PATH="$MOCK:$PATH" bash "$TARGET" 62 ) > "$TMP/run-bare-nofetch.log" 2>&1
EXIT_BNF=$?
set -e
if [ "$EXIT_BNF" -eq 0 ] \
  && [ -z "$(git -C "$BARE_NF_WT" branch --show-current)" ] \
  && [ "$(git -C "$BARE_NF_WT" rev-parse HEAD)" = "$OID_BNF_NEW" ] \
  && [ "$(git -C "$BARE_NF_MAIN" rev-parse refs/remotes/origin/develop 2>/dev/null || true)" = "$OID_BNF_NEW" ] \
  && ! git -C "$BARE_NF_ORIGIN" show-ref -q "refs/heads/$BARE_NF_BRANCH"; then
  ok "remote.origin.fetch 未設定・refs/remotes/origin/develop 不在の素の bare clone でも明示 refspec で detach して strict rc=0 完走する"
else
  bad "remote.origin.fetch 未設定の bare clone 自動 detach が期待どおりでない (exit=${EXIT_BNF})"
  tail -30 "$TMP/run-bare-nofetch.log" >&2
fi

cat > "$MOCK/pr_view_62.json" <<JSON
{
  "state": "MERGED",
  "headRefName": "$BARE_NF_BRANCH2",
  "headRefOid": "$OID_BNF2",
  "baseRefName": "develop",
  "title": "bare clone without remote.origin.fetch rerun guidance",
  "isCrossRepository": false
}
JSON
echo dirty-bare > "$BARE_NF_WT2/dirty.txt"
set +e
( cd "$BARE_NF_WT2" && PATH="$MOCK:$PATH" bash "$TARGET" 62 ) > "$TMP/run-bare-nofetch-dirty.log" 2>&1
EXIT_BNF_DIRTY=$?
set -e
BARE_GUIDE_CMD="$(grep -E '^  git fetch origin ' "$TMP/run-bare-nofetch-dirty.log" | head -n 1 | sed 's/^  //')"
rm -f "$BARE_NF_WT2/dirty.txt"
EXIT_BNF_RERUN=99
if [ "$EXIT_BNF_DIRTY" -eq 1 ] && [ -n "$BARE_GUIDE_CMD" ]; then
  set +e
  ( cd "$BARE_NF_WT2" && PATH="$MOCK:$PATH" eval "$BARE_GUIDE_CMD" ) > "$TMP/run-bare-nofetch-rerun.log" 2>&1
  EXIT_BNF_RERUN=$?
  set -e
fi
if [ "$EXIT_BNF_RERUN" -eq 0 ] \
  && [ -z "$(git -C "$BARE_NF_WT2" branch --show-current)" ] \
  && [ "$(git -C "$BARE_NF_WT2" rev-parse HEAD)" = "$OID_BNF_NEW" ] \
  && [ "$(git -C "$BARE_NF_MAIN2" rev-parse refs/remotes/origin/develop 2>/dev/null || true)" = "$OID_BNF_NEW" ] \
  && ! git -C "$BARE_NF_ORIGIN" show-ref -q "refs/heads/$BARE_NF_BRANCH2"; then
  ok "remote.origin.fetch 未設定の bare clone で dirty 中断時に出力された再実行案内コマンドをそのまま実行して strict rc=0 完走する"
else
  bad "remote.origin.fetch 未設定の bare clone の再実行案内コマンド実行が失敗 (dirty_exit=${EXIT_BNF_DIRTY}, rerun_exit=${EXIT_BNF_RERUN}, cmd=${BARE_GUIDE_CMD})"
  tail -25 "$TMP/run-bare-nofetch-rerun.log" >&2 2>/dev/null || tail -25 "$TMP/run-bare-nofetch-dirty.log" >&2
fi

# ---- 46. (dry-run / --help) 破壊的処理を伴わない確認手段 -----------------------
#
# 破壊的ツールに無害な確認手段が無いと、「ガードが発火するところだけを見たい」検証者が
# ツールの全副作用を引き受けることになる（本件の発見元は、その結果として開発中の
# worktree が実際に削除された実測）。--dry-run の契約は「判定は実行時と同じ、副作用だけ
# が無い」で、--help は PR 番号として解釈されない。
#
# ここでは呼び出し元を detached、base (develop) を別 worktree が保持、という構成にする。
# 通常実行はこの構成で呼び出し元を origin/develop へ detach する（HEAD が進む）ので、
# dry-run がそれを見送ったことを状態の差として観測できる。
#
# fixture は「dry-run の予告が実行時の削除より少なくなる」壊れ方を観測できる形にする:
#   - 対象 PR の head をローカルブランチ + worktree として残す
#     （実行時は 削除 → prune → [gone] → worktree ごと削除、と連鎖する）
#   - origin から既に消えているが追跡 ref だけ残っているブランチ + worktree
#     （実行時は Step 3 の fetch --prune で [gone] になり worktree ごと消える）
#   - 呼び出し元の HEAD を base の先端より前に置く
#     （実行時の `git branch -d` は switch / pull 後の HEAD で判定するため、
#       現在の HEAD を基準にすると dry-run だけ判定が食い違う）
#   - マージ後に同名ブランチが再利用された head / origin 側が既に消えている head
#     （どちらも実行時には削除されないので、予告に出してはいけない）

echo ""
echo "== (dry-run / --help) 破壊的処理を伴わない確認手段 =="

cd "$CALLER"
git switch -q --detach develop
git -C "$BASE_OWNER" switch -q develop

OID_DEVELOP_BEFORE="$(git rev-parse develop)"

# (a) 対象 PR の head。ローカルブランチと worktree を残す
DRY_TARGET='feature/dry-run-target'
git switch -q -c "$DRY_TARGET" develop
echo dry-run-target > dry-run-target.txt
git add dry-run-target.txt
git commit -qm "commit on the dry-run target"
OID_DRY_TARGET="$(git rev-parse HEAD)"
git push -q --no-verify -u origin "$DRY_TARGET"

# (b) マージ後に同名ブランチが再利用された head（origin の OID が PR head と違う）
DRY_REUSED='feature/dry-reused-head'
git switch -q -c "$DRY_REUSED" develop
echo reused > dry-reused.txt
git add dry-reused.txt
git commit -qm "head of the reused PR"
OID_DRY_REUSED="$(git rev-parse HEAD)"
git push -q --no-verify -u origin "$DRY_REUSED"
echo reused-again >> dry-reused.txt
git add dry-reused.txt
git commit -qm "pushed after the merge (branch reused)"
git push -q --no-verify origin "$DRY_REUSED"

# (c) origin 側が既に消えている head
DRY_ALREADY='feature/dry-already-removed'
git switch -q -c "$DRY_ALREADY" develop
echo already > dry-already.txt
git add dry-already.txt
git commit -qm "head of the already-removed PR"
OID_DRY_ALREADY="$(git rev-parse HEAD)"
git push -q --no-verify -u origin "$DRY_ALREADY"
git push -q --no-verify origin --delete "$DRY_ALREADY"

git switch -q --detach "$OID_DEVELOP_BEFORE"
git branch -q -D "$DRY_REUSED" "$DRY_ALREADY"
git worktree add -q "$TMP/wt-dry-chain" "$DRY_TARGET"

# base を 1 コミット進める。呼び出し元は進める前の位置で detached のままにするので、
# 「現在の HEAD」と「実行時に switch / pull した後の HEAD」が別物になる。
echo base-advance > "$BASE_OWNER/base-advance.txt"
git -C "$BASE_OWNER" add base-advance.txt
git -C "$BASE_OWNER" commit -qm "advance develop after the caller detached"
git -C "$BASE_OWNER" push -q --no-verify origin develop

if [ "$(git rev-parse refs/remotes/origin/develop)" = "$(git rev-parse develop)" ] \
  && [ "$(git rev-parse HEAD)" != "$(git rev-parse develop)" ]; then
  ok "fixture: 呼び出し元 HEAD が base の先端より前にある（-d 相当の判定基準の差を観測できる。self-test）"
else
  bad "fixture: 呼び出し元 HEAD と base 先端の差が作れていない — 判定基準の検証が空振りになる"
fi

# (d) [gone] + clean worktree（MERGED 一覧に一致しない。ignored ファイルごと保護されること）
add_clean_gone_worktree 'feature/dry-gone-clean' "$TMP/wt-dry-gone"
printf '%s\n' 'dry-ignored.env' 'stale-ignored.env' >> "$(git -C "$CALLER" rev-parse --git-path info/exclude)"
printf 'DRY_SECRET=1\n' > "$TMP/wt-dry-gone/dry-ignored.env"
# (d2) [gone] のワークツリーなしブランチ（通常実行・dry-run ともに削除対象）
DRY_GONE_BRANCH='feature/dry-gone-branch-only'
git branch -q "$DRY_GONE_BRANCH" "$OID_DEVELOP_BEFORE"
git push -q --no-verify -u origin "$DRY_GONE_BRANCH"
git push -q --no-verify origin --delete "$DRY_GONE_BRANCH"
# (e) [gone] + dirty worktree（保護。dry-run でも同じ判定になること）
add_clean_gone_worktree 'feature/dry-gone-dirty' "$TMP/wt-dry-dirty"
echo work-in-progress > "$TMP/wt-dry-dirty/wip.txt"
# (f) origin からは消えているが、ローカルの追跡 ref だけが残っている（prune 前の状態）。
#     add_clean_gone_worktree の push --delete は追跡 ref も消すので、書き戻して再現する。
#     MERGED 一覧に一致しないため、prune 後も clean worktree ごと保護されること。
DRY_STALE='feature/dry-stale-upstream'
add_clean_gone_worktree "$DRY_STALE" "$TMP/wt-dry-stale"
printf 'STALE_SECRET=1\n' > "$TMP/wt-dry-stale/stale-ignored.env"
git update-ref "refs/remotes/origin/${DRY_STALE}" "$(git rev-parse "refs/heads/${DRY_STALE}")"
# (f2) 同じく stale 追跡 ref のワークツリーなしブランチ（base 先端で作るため HEAD からは未到達）
DRY_STALE_BRANCH='feature/dry-stale-branch-only'
git branch -q "$DRY_STALE_BRANCH" develop
git push -q --no-verify -u origin "$DRY_STALE_BRANCH"
git push -q --no-verify origin --delete "$DRY_STALE_BRANCH"
git update-ref "refs/remotes/origin/${DRY_STALE_BRANCH}" "$(git rev-parse "refs/heads/${DRY_STALE_BRANCH}")"

if [ -z "$(git -C "$TMP/wt-dry-gone" status --porcelain)" ] \
  && [ -z "$(git -C "$TMP/wt-dry-stale" status --porcelain)" ]; then
  ok "fixture: 未一致 [gone] / stale worktree は ignored ファイルを抱えた clean 状態（保護対象。self-test）"
else
  bad "fixture: wt-dry-gone または wt-dry-stale が clean でない"
fi

if [ "$(git for-each-ref --format='%(upstream:track)' "refs/heads/${DRY_STALE_BRANCH}")" != '[gone]' ] \
  && [ "$(git for-each-ref --format='%(upstream:track)' "refs/heads/${DRY_TARGET}")" != '[gone]' ]; then
  ok "fixture: 連鎖対象の 2 本は今は [gone] ではない（予告が連鎖を予測できているかを観測できる。self-test）"
else
  bad "fixture: 連鎖対象が既に [gone] — 連鎖予告の検証が空振りになる"
fi

# git worktree list が返すのは symlink 解決後のパス（macOS の $TMPDIR は
# /var -> /private/var）。ログとの照合は解決後の綴りで持つ。
WT_GONE_REAL="$(cd "$TMP/wt-dry-gone" && pwd -P)"
WT_DIRTY_REAL="$(cd "$TMP/wt-dry-dirty" && pwd -P)"
WT_CHAIN_REAL="$(cd "$TMP/wt-dry-chain" && pwd -P)"
WT_STALE_REAL="$(cd "$TMP/wt-dry-stale" && pwd -P)"
DRY_WT_ARGS=(--worktree-branch feature/dry-gone-clean --worktree-branch feature/dry-gone-dirty --worktree-branch "$DRY_STALE")

write_pr_view_json() {
  # $1: 出力先 / $2: head 名 / $3: head OID / $4: タイトル
  cat > "$1" <<JSON
{
  "state": "MERGED",
  "headRefName": "$2",
  "headRefOid": "$3",
  "baseRefName": "develop",
  "title": "$4",
  "isCrossRepository": false
}
JSON
}

write_pr_view_json "$MOCK/pr_view_63.json" "$DRY_TARGET"  "$OID_DRY_TARGET"  "dry-run target PR"
write_pr_view_json "$MOCK/pr_view_64.json" "$DRY_REUSED"  "$OID_DRY_REUSED"  "PR whose head branch was reused after the merge"
write_pr_view_json "$MOCK/pr_view_65.json" "$DRY_ALREADY" "$OID_DRY_ALREADY" "PR whose head branch is already gone from origin"

jq --arg t "$DRY_TARGET"  --arg to "$OID_DRY_TARGET" \
   --arg r "$DRY_REUSED"  --arg ro "$OID_DRY_REUSED" \
   --arg a "$DRY_ALREADY" --arg ao "$OID_DRY_ALREADY" \
  '. + [{"headRefName": $t, "headRefOid": $to, "isCrossRepository": false},
        {"headRefName": $r, "headRefOid": $ro, "isCrossRepository": false},
        {"headRefName": $a, "headRefOid": $ao, "isCrossRepository": false}]' \
  "$MOCK/pr_list_merged.json" > "$TMP/pr_list_merged.dry.json"
mv "$TMP/pr_list_merged.dry.json" "$MOCK/pr_list_merged.json"

repo_state_snapshot() {
  # $1: 出力先。「dry-run の後にリポジトリ状態が不変であること」を実行ログの文言では
  # なく実測で固定するための材料。ブランチ・リモート追跡 ref・origin 上の ref・
  # worktree・両 worktree の HEAD・トランスクリプトとアーカイブをまとめて落とす。
  {
    echo "== local branches =="
    git for-each-ref --format='%(refname) %(objectname) %(upstream:track)' refs/heads/
    echo "== remote-tracking refs =="
    git for-each-ref --format='%(refname) %(objectname)' refs/remotes/
    echo "== origin refs =="
    git ls-remote --heads origin
    echo "== worktrees =="
    git worktree list --porcelain
    echo "== caller HEAD =="
    git rev-parse HEAD
    printf 'branch=%s\n' "$(git branch --show-current)"
    echo "== base owner HEAD =="
    git -C "$BASE_OWNER" rev-parse HEAD
    printf 'branch=%s\n' "$(git -C "$BASE_OWNER" branch --show-current)"
    echo "== transcripts =="
    ls -1 "$FF_MERGE_CLEANUP_PROJECTS_DIR" 2>/dev/null || true
    echo "== archives =="
    ls -1 "$FF_MERGE_CLEANUP_TRANSCRIPT_ARCHIVE_DIR" 2>/dev/null || true
    echo "== dry-run worktree files =="
    ls -1 "$TMP/wt-dry-gone" "$TMP/wt-dry-dirty" "$TMP/wt-dry-chain" "$TMP/wt-dry-stale" 2>/dev/null || true
  } > "$1"
}

guard_verdict_lines() {
  # $1: 実行ログ。ガードの判定行だけを取り出す（削除 push の成否は含めない）。
  # dry-run と通常実行でここが 1 行でも違えば、dry-run だけ判定が緩んでいる。
  grep -E 'skip \(保護ブランチ\)|skip \(設定保護パターン|worktree に未コミット変更があります|worktree が残っていますが、.*削除をスキップします|worktree の削除をスキップします' "$1" || true
}

predicted_branches() { sed -nE 's/^  ✓ \(dry-run\) 削除対象のブランチ: //p' "$1" | LC_ALL=C sort -u; }
predicted_worktrees() { sed -nE 's/^  ✓ \(dry-run\) 削除対象の worktree: //p' "$1" | LC_ALL=C sort -u; }
deleted_branches()   { sed -nE 's/^  ✓ branch deleted( \([^)]*\))?: //p' "$1" | LC_ALL=C sort -u; }
deleted_worktrees()  { sed -nE 's/^  ✓ worktree removed: //p' "$1" | LC_ALL=C sort -u; }

# 46.1 --help は使い方・破壊的処理の一覧・--dry-run の存在を出し、PR 番号として
#      解釈されない（= gh を一度も呼ばない）
: > "$TMP/gh-calls.log"
set +e
PATH="$MOCK:$PATH" bash "$TARGET" --help > "$TMP/run-help.log" 2>"$TMP/run-help.err"
EXIT_HELP=$?
set -e
if [ "$EXIT_HELP" -eq 0 ] \
  && grep -q '使い方:' "$TMP/run-help.log" \
  && grep -q -- '--dry-run' "$TMP/run-help.log" \
  && grep -q 'このスクリプトが削除するもの' "$TMP/run-help.log" \
  && grep -q 'リモートブランチ' "$TMP/run-help.log" \
  && grep -q 'worktree' "$TMP/run-help.log" \
  && [ ! -s "$TMP/gh-calls.log" ] \
  && ! grep -q 'マージ後 Cleanup 結果' "$TMP/run-help.log"; then
  ok "--help は使い方と破壊的処理の一覧を表示し、PR 番号として解釈しない（gh を呼ばない）"
else
  bad "--help の挙動が期待どおりでない (exit=${EXIT_HELP})"
fi

# 46.1b --help は mktemp と gh / jq の存在確認より前に効く。使い方をいちばん知りたい
#       環境（依存未導入・TMPDIR 書き込み不可）で usage が出ないのが元の壊れ方。
NODEPS_BIN="$TMP/nodeps-bin"
mkdir -p "$NODEPS_BIN"
NODEPS_OK=1
for _c in bash cat mktemp rm; do
  _p="$(command -v "$_c" 2>/dev/null || true)"
  if [ -n "$_p" ]; then ln -sf "$_p" "$NODEPS_BIN/$_c"; else NODEPS_OK=0; fi
done
# 在否の確認は必ず新しいシェルで行う。本 suite は jq を直接呼んでいるため、
# 現在のシェルの command hash に残った実体が PATH の差し替えより優先され、
# 「不在の PATH」を用意できたのに見つかったことになる（実測）。
if [ "$NODEPS_OK" = "1" ] && ! PATH="$NODEPS_BIN" bash -c 'command -v gh' >/dev/null 2>&1 \
  && ! PATH="$NODEPS_BIN" bash -c 'command -v jq' >/dev/null 2>&1; then
  ok "gh / jq を含まない PATH を用意できた（self-test）"
else
  bad "gh / jq 不在の PATH を用意できない — 依存より前かどうかの検証が空振りになる"
fi
set +e
PATH="$NODEPS_BIN" bash "$TARGET" --help > "$TMP/run-help-nodeps.log" 2>&1
EXIT_HELP_NODEPS=$?
TMPDIR="$TMP/no-such-tmpdir" PATH="$MOCK:$PATH" bash "$TARGET" --help > "$TMP/run-help-notmp.log" 2>&1
EXIT_HELP_NOTMP=$?
set -e
if [ "$EXIT_HELP_NODEPS" -eq 0 ] && grep -q '使い方:' "$TMP/run-help-nodeps.log" \
  && [ "$EXIT_HELP_NOTMP" -eq 0 ] && grep -q '使い方:' "$TMP/run-help-notmp.log"; then
  ok "gh / jq 未導入・TMPDIR 書き込み不可でも --help は usage を出して 0 で終わる（解析が依存確認より前）"
else
  bad "依存不在環境で --help が usage を出さない (nodeps=${EXIT_HELP_NODEPS}, notmpdir=${EXIT_HELP_NOTMP})"
  { tail -5 "$TMP/run-help-nodeps.log" | sed 's/^/     /' >&2 || true; }
fi

# 46.2 引数なし（--dry-run だけの場合も含む）は使い方を表示して非 0 で終わる
: > "$TMP/gh-calls.log"
set +e
PATH="$MOCK:$PATH" bash "$TARGET" > "$TMP/run-noargs.log" 2>&1
EXIT_NOARGS=$?
PATH="$MOCK:$PATH" bash "$TARGET" --dry-run > "$TMP/run-dryonly.log" 2>&1
EXIT_DRYONLY=$?
set -e
if [ "$EXIT_NOARGS" -eq 1 ] && [ "$EXIT_DRYONLY" -eq 1 ] \
  && grep -q 'PR 番号を指定してください' "$TMP/run-noargs.log" \
  && grep -q '使い方:' "$TMP/run-noargs.log" \
  && grep -q '使い方:' "$TMP/run-dryonly.log" \
  && [ ! -s "$TMP/gh-calls.log" ]; then
  ok "引数なしは使い方を表示して exit 1 で終わる（--dry-run だけの指定も同じ）"
else
  bad "引数なしの扱いが期待どおりでない (noargs=${EXIT_NOARGS}, dryonly=${EXIT_DRYONLY})"
fi

# 46.3 --dry-run は削除対象を一覧表示し、リポジトリ状態を 1 つも変えない
repo_state_snapshot "$TMP/state-before-dry.txt"
set +e
PATH="$MOCK:$PATH" bash "$TARGET" --dry-run "${DRY_WT_ARGS[@]}" 63 > "$TMP/run-dry-63.log" 2>&1
EXIT_DRY=$?
set -e
repo_state_snapshot "$TMP/state-after-dry.txt"

if exit_is_complete "$EXIT_DRY" \
  && grep -q 'マージ後 Cleanup 結果' "$TMP/run-dry-63.log" \
  && grep -qF "リモートブランチ削除（対象）: ${DRY_TARGET}" "$TMP/run-dry-63.log" \
  && grep -qF "削除対象のブランチ: ${DRY_GONE_BRANCH}" "$TMP/run-dry-63.log" \
  && grep -qF "削除対象の worktree: ${WT_CHAIN_REAL}" "$TMP/run-dry-63.log" \
  && ! grep -qF '削除対象のブランチ: feature/dry-gone-clean' "$TMP/run-dry-63.log" \
  && ! grep -qF "削除対象の worktree: ${WT_GONE_REAL}" "$TMP/run-dry-63.log" \
  && grep -qF "worktree が残っていますが、(名前, OID) が MERGED PR の head と一致しないため削除をスキップします: ${WT_GONE_REAL}" "$TMP/run-dry-63.log" \
  && grep -qF '✓ (dry-run) 削除対象の取り残し:' "$TMP/run-dry-63.log" \
  && grep -qF 'は Step 4 の削除対象です' "$TMP/run-dry-63.log"; then
  ok "--dry-run は削除対象（一致 worktree / ワークツリーなしブランチ / 取り残し）を一覧表示し、未一致 [gone] worktree を保護する"
else
  bad "--dry-run の一覧表示が期待どおりでない (exit=${EXIT_DRY})"
  { tail -30 "$TMP/run-dry-63.log" | sed 's/^/     /' >&2 || true; }
fi

# 46.3b 見送った prune / リモート削除の**連鎖**も予告に入る。ここが落ちると、
#       dry-run に出ていないブランチ・worktree が実行すると消える（最も危険な壊れ方）。
#       一方、未一致 worktree を持つ stale ブランチは prune 連鎖後でも保護される。
if grep -qF "削除対象のブランチ: ${DRY_TARGET}" "$TMP/run-dry-63.log" \
  && grep -qF "削除対象の worktree: ${WT_CHAIN_REAL}" "$TMP/run-dry-63.log" \
  && grep -qF "削除対象のブランチ: ${DRY_STALE_BRANCH}" "$TMP/run-dry-63.log" \
  && ! grep -qF "削除対象のブランチ: ${DRY_STALE}" "$TMP/run-dry-63.log" \
  && ! grep -qF "削除対象の worktree: ${WT_STALE_REAL}" "$TMP/run-dry-63.log" \
  && grep -qF "worktree が残っていますが、(名前, OID) が MERGED PR の head と一致しないため削除をスキップします: ${WT_STALE_REAL}" "$TMP/run-dry-63.log" \
  && grep -q '新たに \[gone\] になるブランチを予告へ含めます' "$TMP/run-dry-63.log"; then
  ok "--dry-run は「リモート削除 / prune → 新たに [gone]」の連鎖を予告しつつ未一致 stale worktree を保護する"
else
  bad "--dry-run が prune 連鎖で消えるブランチ / worktree を予告していないか未一致を誤予告した"
  { grep -nE '削除対象|削除をスキップ|gone' "$TMP/run-dry-63.log" | head -20 | sed 's/^/     /' >&2 || true; }
fi

if cmp -s "$TMP/state-before-dry.txt" "$TMP/state-after-dry.txt"; then
  ok "--dry-run の後もブランチ・worktree・リモート参照が 1 つも変化していない"
else
  bad "--dry-run がリポジトリ状態を変更した"
  { diff "$TMP/state-before-dry.txt" "$TMP/state-after-dry.txt" | head -20 | sed 's/^/     /' >&2 || true; }
fi

if remote_has "$DRY_TARGET" \
  && git show-ref -q "refs/heads/feature/dry-gone-clean" \
  && [ -d "$TMP/wt-dry-gone" ] \
  && [ -d "$TMP/wt-dry-chain" ] \
  && [ -z "$(git branch --show-current)" ] \
  && [ "$(git rev-parse HEAD)" = "$OID_DEVELOP_BEFORE" ] \
  && [ "$(git -C "$BASE_OWNER" branch --show-current)" = "develop" ]; then
  ok "--dry-run は削除対象に挙げたものを実際には消さず、呼び出し元の detach も base を保持する worktree の切り替えも行わない"
else
  bad "--dry-run が削除・切り替えを実行している"
fi

# 46.4 ガード（保護ブランチ・dirty worktree）の判定が通常実行と同じ
if grep -qF "worktree に未コミット変更があります。削除をスキップします: ${WT_DIRTY_REAL}" "$TMP/run-dry-63.log" \
  && grep -qF 'skip (保護ブランチ): staging/keep' "$TMP/run-dry-63.log"; then
  ok "--dry-run でも dirty worktree と保護ブランチのガードが発火する"
else
  bad "--dry-run のガード発火が期待どおりでない"
fi

# 46.4b (Issue 3362) 保護パターンの案内。スキルの入口は「## マージ後 Cleanup 結果」より前を
#       表示しないので、案内はサマリーの中だけで数える（途中のログに出しても利用者には見えない）。
summary_of() { awk 'index($0, "## マージ後 Cleanup 結果") == 1 { f = 1 } f' "$1"; }
planned_leftovers() { sed -nE 's/^  ✓ \(dry-run\) 削除対象の取り残し: //p' "$1" | LC_ALL=C sort -u; }
summary_of "$TMP/run-dry-63.log" > "$TMP/summary-dry-63.txt"
planned_leftovers "$TMP/run-dry-63.log" > "$TMP/leftovers-unset.txt"
DRY_LEFTOVER="$(head -n 1 "$TMP/leftovers-unset.txt")"
# 2 本以上なら、1 本を保護した回にも候補が残り、そのときの案内まで確かめられる
if [ "$(wc -l < "$TMP/leftovers-unset.txt")" -ge 2 ] \
  && ! grep -qE 'refs/(heads|remotes/origin)/release/' "$TMP/state-before-dry.txt"; then
  ok "fixture: 削除候補の取り残しが 2 本以上あり、release/* に一致するブランチは無い（self-test）"
else
  bad "fixture: 案内の検証の前提が崩れている (leftover=${DRY_LEFTOVER})"
fi
if [ "$(grep -cF "FF_MERGE_CLEANUP_PROTECT_BRANCHES='release/*:<ブランチ>'" "$TMP/summary-dry-63.txt")" -eq 1 ] \
  && ! grep -qF '一致するブランチはありません' "$TMP/run-dry-63.log"; then
  ok "削除候補があるとき、候補から外す書き方をサマリーに 1 行出し、未設定の既定パターンは名指ししない"
else
  bad "候補から外す書き方の案内が期待どおりでない"
  { sed 's/^/     /' "$TMP/summary-dry-63.txt" >&2 || true; }
fi

# カンマはブランチ名に使えるので拒まない。一致しないことを名指しし、候補と終了コードは変えない
git branch 'keep/a,b'
set +e
FF_MERGE_CLEANUP_PROTECT_BRANCHES="release/*,${DRY_LEFTOVER}" \
  PATH="$MOCK:$PATH" bash "$TARGET" --dry-run "${DRY_WT_ARGS[@]}" 63 > "$TMP/run-dry-comma.log" 2>&1
EXIT_DRY_COMMA=$?
FF_MERGE_CLEANUP_PROTECT_BRANCHES="release/*:${DRY_LEFTOVER}:keep/a,b" \
  PATH="$MOCK:$PATH" bash "$TARGET" --dry-run "${DRY_WT_ARGS[@]}" 63 > "$TMP/run-dry-colon.log" 2>&1
EXIT_DRY_COLON=$?
FF_MERGE_CLEANUP_PROTECT_BRANCHES="${DRY_LEFTOVER}:release/*,keep/a,b" \
  PATH="$MOCK:$PATH" bash "$TARGET" --dry-run "${DRY_WT_ARGS[@]}" 63 > "$TMP/run-dry-mixed.log" 2>&1
EXIT_DRY_MIXED=$?
FF_MERGE_CLEANUP_PROTECT_BRANCHES=none \
  PATH="$MOCK:$PATH" bash "$TARGET" --dry-run "${DRY_WT_ARGS[@]}" 63 > "$TMP/run-dry-none.log" 2>&1
EXIT_DRY_NONE=$?
set -e
git branch -q -D 'keep/a,b'
summary_of "$TMP/run-dry-comma.log" > "$TMP/summary-dry-comma.txt"
summary_of "$TMP/run-dry-colon.log" > "$TMP/summary-dry-colon.txt"
summary_of "$TMP/run-dry-mixed.log" > "$TMP/summary-dry-mixed.txt"
summary_of "$TMP/run-dry-none.log" > "$TMP/summary-dry-none.txt"
planned_leftovers "$TMP/run-dry-comma.log" > "$TMP/leftovers-comma.txt"
planned_leftovers "$TMP/run-dry-colon.log" > "$TMP/leftovers-colon.txt"
if [ "$EXIT_DRY_COMMA" -eq "$EXIT_DRY" ] \
  && cmp -s "$TMP/leftovers-unset.txt" "$TMP/leftovers-comma.txt" \
  && [ "$(grep -cF "保護パターン 'release/*,${DRY_LEFTOVER}' に一致するブランチはありません（区切りは ':'" "$TMP/summary-dry-comma.txt")" -eq 1 ] \
  && [ "$(grep -cF "FF_MERGE_CLEANUP_PROTECT_BRANCHES='release/*:<ブランチ>'" "$TMP/summary-dry-comma.txt")" -eq 1 ]; then
  ok "どのブランチにも一致しない保護パターンをサマリーで名指しし、案内には引き継がない。削除候補と終了コードは変えない"
else
  bad "一致しない保護パターンの名指しが期待どおりでない (comma=${EXIT_DRY_COMMA}, 未設定=${EXIT_DRY})"
  { sed 's/^/     /' "$TMP/summary-dry-comma.txt" >&2 || true; }
fi
# 案内どおりに ':' でつなぐと、その 1 本だけが候補から外れる。一致したパターンは名指ししない。
# 次の案内は、一致したパターンに足す形になる（既定へ戻すと、指定済みの保護を落とす）。カンマ入りでも
# 実在するブランチに一致したパターンはそのまま残す
if [ "$EXIT_DRY_COLON" -eq "$EXIT_DRY" ] \
  && ! grep -qxF "$DRY_LEFTOVER" "$TMP/leftovers-colon.txt" \
  && [ "$(grep -vxF "$DRY_LEFTOVER" "$TMP/leftovers-unset.txt")" = "$(cat "$TMP/leftovers-colon.txt")" ] \
  && ! grep -qE "保護パターン '(${DRY_LEFTOVER}|keep/a,b)' に一致するブランチはありません" "$TMP/summary-dry-colon.txt" \
  && [ "$(grep -cF "FF_MERGE_CLEANUP_PROTECT_BRANCHES='release/*:${DRY_LEFTOVER}:keep/a,b:<ブランチ>'" "$TMP/summary-dry-colon.txt")" -eq 1 ]; then
  ok "案内どおり ':' でつないだ指定は、その取り残しだけを候補から外す"
else
  bad "':' でつないだ指定が期待どおりに効いていない (exit=${EXIT_DRY_COLON})"
  { diff "$TMP/leftovers-unset.txt" "$TMP/leftovers-colon.txt" | sed 's/^/     /' >&2 || true; }
fi
# 一致したパターンと間違えた指定が混ざる回。keep/a,b のカンマはブランチ名の一部なので、案内が
# どこで切るかを推測すると外れる。一致した分だけを残し、release/* を足して書き直してもらう
if [ "$EXIT_DRY_MIXED" -eq "$EXIT_DRY" ] \
  && [ "$(grep -cF "保護パターン 'release/*,keep/a,b' に一致するブランチはありません" "$TMP/summary-dry-mixed.txt")" -eq 1 ] \
  && [ "$(grep -cF "FF_MERGE_CLEANUP_PROTECT_BRANCHES='release/*:${DRY_LEFTOVER}:<ブランチ>'" "$TMP/summary-dry-mixed.txt")" -eq 1 ]; then
  ok "間違えた指定が混ざる回の案内は、一致したパターンと release/* だけで組み立てる"
else
  bad "間違えた指定が混ざる回の案内が期待どおりでない (exit=${EXIT_DRY_MIXED})"
  { sed 's/^/     /' "$TMP/summary-dry-mixed.txt" >&2 || true; }
fi
if [ "$EXIT_DRY_NONE" -eq "$EXIT_DRY" ] \
  && grep -qF "FF_MERGE_CLEANUP_PROTECT_BRANCHES='<ブランチ>'" "$TMP/summary-dry-none.txt" \
  && ! grep -qF '一致するブランチはありません' "$TMP/run-dry-none.log"; then
  ok "'none' では release/* を足さない書き方を案内し、何も名指ししない"
else
  bad "'none' のときの案内が期待どおりでない (exit=${EXIT_DRY_NONE})"
fi

# 46.5 fail-closed な縮退（ガード情報の取得失敗）も実行時と同じ判定になる
: > "$TMP/ghfail-merged.enabled"
repo_state_snapshot "$TMP/state-before-failclosed.txt"
set +e
PATH="$MOCK:$PATH" bash "$TARGET" --dry-run 63 > "$TMP/run-dry-failclosed.log" 2>&1
EXIT_DRY_FAILCLOSED=$?
set -e
repo_state_snapshot "$TMP/state-after-failclosed.txt"
rm -f "$TMP/ghfail-merged.enabled"

if [ "$EXIT_DRY_FAILCLOSED" -eq 2 ] \
  && grep -q 'マージ済み PR 一覧の取得に失敗しました（fail-closed で縮退）' "$TMP/run-dry-failclosed.log" \
  && grep -q 'リモートブランチ削除をスキップします（fail-closed）' "$TMP/run-dry-failclosed.log" \
  && grep -q '取り残し検証をスキップします（fail-closed）' "$TMP/run-dry-failclosed.log" \
  && ! grep -qF 'リモートブランチ削除（対象）' "$TMP/run-dry-failclosed.log" \
  && ! grep -qF '削除対象の取り残し' "$TMP/run-dry-failclosed.log" \
  && cmp -s "$TMP/state-before-failclosed.txt" "$TMP/state-after-failclosed.txt"; then
  ok "--dry-run でも fail-closed な縮退は同じで、削除対象として挙げない（判定が緩まない）"
else
  bad "--dry-run の fail-closed 縮退が期待どおりでない (exit=${EXIT_DRY_FAILCLOSED})"
  { tail -20 "$TMP/run-dry-failclosed.log" | sed 's/^/     /' >&2 || true; }
fi

# 46.6 origin 上の ref を確認せずに「実行時は削除する」と書かない。
#      実行時の削除は --force-with-lease で OID を照合するので、再利用された同名
#      ブランチ（OID 不一致）と既に消えた ref は実行しても削除されない。
repo_state_snapshot "$TMP/state-before-verdict.txt"
set +e
PATH="$MOCK:$PATH" bash "$TARGET" --dry-run 64 > "$TMP/run-dry-64.log" 2>&1
EXIT_DRY_REUSED=$?
PATH="$MOCK:$PATH" bash "$TARGET" --dry-run 65 > "$TMP/run-dry-65.log" 2>&1
EXIT_DRY_ALREADY=$?
set -e
repo_state_snapshot "$TMP/state-after-verdict.txt"

if exit_is_complete "$EXIT_DRY_REUSED" \
  && grep -qF "${DRY_REUSED} はマージ後に更新されています" "$TMP/run-dry-64.log" \
  && ! grep -qF "リモートブランチ削除（対象）: ${DRY_REUSED}" "$TMP/run-dry-64.log" \
  && exit_is_complete "$EXIT_DRY_ALREADY" \
  && grep -qF "origin に ${DRY_ALREADY} は既にありません" "$TMP/run-dry-65.log" \
  && ! grep -qF "リモートブランチ削除（対象）: ${DRY_ALREADY}" "$TMP/run-dry-65.log" \
  && cmp -s "$TMP/state-before-verdict.txt" "$TMP/state-after-verdict.txt"; then
  ok "--dry-run は origin の ref を read-only で照合し、OID 不一致 / 既に無い head を削除対象にしない"
else
  bad "--dry-run のリモート ref 照合が期待どおりでない (reused=${EXIT_DRY_REUSED}, already=${EXIT_DRY_ALREADY})"
  { grep -nE 'リモートブランチ|既にありません|更新されています' "$TMP/run-dry-64.log" "$TMP/run-dry-65.log" | head -10 | sed 's/^/     /' >&2 || true; }
fi

# 46.7 変異テスト（すべて dry-run のみ。通常実行の前に走らせて、比較材料を揃える）
stage_cleanup_mutant "$TMP/mutant-chain"
stage_cleanup_mutant "$TMP/mutant-verdict"
stage_cleanup_mutant "$TMP/mutant-baseref"
sed 's|^dry_virtual_prune_gone_branches() {$|dry_virtual_prune_gone_branches() { return 0|' \
  "$TMP/mutant-chain/merge-cleanup.sh" > "$TMP/mutant-chain/merge-cleanup.new"
mv "$TMP/mutant-chain/merge-cleanup.new" "$TMP/mutant-chain/merge-cleanup.sh"
sed 's|^remote_delete_verdict() {$|remote_delete_verdict() { printf "match\\t%s\\n" "$2"; return 0|' \
  "$TMP/mutant-verdict/merge-cleanup.sh" > "$TMP/mutant-verdict/merge-cleanup.new"
mv "$TMP/mutant-verdict/merge-cleanup.new" "$TMP/mutant-verdict/merge-cleanup.sh"
sed 's|"\$DRY_MERGED_BASE_REF"|HEAD|g' \
  "$TMP/mutant-baseref/lib/merge-cleanup-local.sh" > "$TMP/mutant-baseref/lib/merge-cleanup-local.new"
mv "$TMP/mutant-baseref/lib/merge-cleanup-local.new" "$TMP/mutant-baseref/lib/merge-cleanup-local.sh"
MUTANT_CHAIN="$TMP/mutant-chain/merge-cleanup.sh"
MUTANT_VERDICT="$TMP/mutant-verdict/merge-cleanup.sh"
MUTANT_BASEREF="$TMP/mutant-baseref/merge-cleanup.sh"
if ! cmp -s "$TARGET" "$MUTANT_CHAIN" && ! cmp -s "$TARGET" "$MUTANT_VERDICT" \
  && ! cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh" "$TMP/mutant-baseref/lib/merge-cleanup-local.sh"; then
  ok "mutant 3 種を生成できた（連鎖予告なし / OID 照合なし / -d の基準を現在 HEAD へ。self-test）"
else
  bad "mutant が原本と同一 — 変異テストは何も検証していない"
fi

set +e
PATH="$MOCK:$PATH" bash "$MUTANT_CHAIN"   --dry-run 63 > "$TMP/run-dry-63-mut-chain.log" 2>&1
PATH="$MOCK:$PATH" bash "$MUTANT_BASEREF" --dry-run 63 > "$TMP/run-dry-63-mut-baseref.log" 2>&1
PATH="$MOCK:$PATH" bash "$MUTANT_VERDICT" --dry-run 64 > "$TMP/run-dry-64-mut-verdict.log" 2>&1
PATH="$MOCK:$PATH" bash "$MUTANT_VERDICT" --dry-run 65 > "$TMP/run-dry-65-mut-verdict.log" 2>&1
set -e

if grep -qF "リモートブランチ削除（対象）: ${DRY_REUSED}" "$TMP/run-dry-64-mut-verdict.log" \
  && grep -qF "リモートブランチ削除（対象）: ${DRY_ALREADY}" "$TMP/run-dry-65-mut-verdict.log"; then
  ok "mutant（OID 照合なし）は再利用 / 削除済みの head を過剰予告する = 46.6 が mutant を赤にできる"
else
  bad "mutant（OID 照合なし）の過剰予告が観測できない — 46.6 の検出力は主張できない"
fi

if grep -qF "${DRY_STALE_BRANCH} はマージ済み PR の head と OID 一致しません" "$TMP/run-dry-63-mut-baseref.log" \
  && ! grep -qF "削除対象のブランチ: ${DRY_STALE_BRANCH}" "$TMP/run-dry-63-mut-baseref.log"; then
  ok "mutant（-d の基準を現在 HEAD へ）は base 先端でマージ済みのブランチを予告から落とす = 判定基準の検証が mutant を赤にできる"
else
  bad "mutant（-d の基準を現在 HEAD へ）の退行が観測できない"
  { grep -nE "${DRY_STALE_BRANCH}" "$TMP/run-dry-63-mut-baseref.log" | head -10 | sed 's/^/     /' >&2 || true; }
fi

# 46.8 --dry-run を外した通常実行は従来どおり削除し、終了コード契約も変わらない。
#      あわせて 46.3 の snapshot が「変化を検出できる」ことの self-test にする
#      （検出できない snapshot なら、不変の主張は空振りになる）。
set +e
PATH="$MOCK:$PATH" bash "$TARGET" "${DRY_WT_ARGS[@]}" 63 > "$TMP/run-real-63.log" 2>&1
EXIT_REAL=$?
set -e
repo_state_snapshot "$TMP/state-after-real.txt"

WT_LIST_AFTER_REAL="$(git worktree list --porcelain)"
WT_LIST_OK=0
case $'\n'"$WT_LIST_AFTER_REAL"$'\n' in
  *$'\n'"worktree ${WT_GONE_REAL}"$'\n'*)
    case $'\n'"$WT_LIST_AFTER_REAL"$'\n' in
      *$'\n'"worktree ${WT_STALE_REAL}"$'\n'*) WT_LIST_OK=1 ;;
    esac
    ;;
esac
if exit_is_complete "$EXIT_REAL" \
  && ! remote_has "$DRY_TARGET" \
  && ! git show-ref -q "refs/heads/${DRY_TARGET}" \
  && ! git show-ref -q "refs/heads/${DRY_GONE_BRANCH}" \
  && ! git show-ref -q "refs/heads/${DRY_STALE_BRANCH}" \
  && [ ! -d "$TMP/wt-dry-chain" ] \
  && [ -d "$TMP/wt-dry-gone" ] \
  && [ -f "$TMP/wt-dry-gone/dry-ignored.env" ] \
  && git show-ref -q 'refs/heads/feature/dry-gone-clean' \
  && [ -d "$TMP/wt-dry-stale" ] \
  && [ -f "$TMP/wt-dry-stale/stale-ignored.env" ] \
  && git show-ref -q "refs/heads/${DRY_STALE}" \
  && [ "$WT_LIST_OK" -eq 1 ] \
  && [ -d "$TMP/wt-dry-dirty" ] \
  && git show-ref -q 'refs/heads/feature/dry-gone-dirty' \
  && ! cmp -s "$TMP/state-before-dry.txt" "$TMP/state-after-real.txt"; then
  ok "通常実行は一致 worktree・ワークツリーなしブランチを削除しつつ未一致 [gone] worktree と ignored ファイルを保護する（snapshot の self-test）"
else
  bad "--dry-run なしの通常実行が期待どおりでない (exit=${EXIT_REAL})"
  { tail -30 "$TMP/run-real-63.log" | sed 's/^/     /' >&2 || true; }
fi

# 46.9 予告は実行時の削除を **1 つも取りこぼしていない**（実測の包含関係）。
#      --dry-run の唯一の価値は「何が壊れるかを先に見せる」ことなので、
#      予告が実際より少ないことが本質的な壊れ方。mutant では包含が破れる。
predicted_branches  "$TMP/run-dry-63.log"  > "$TMP/dry-branches.txt"
predicted_worktrees "$TMP/run-dry-63.log"  > "$TMP/dry-worktrees.txt"
deleted_branches    "$TMP/run-real-63.log" > "$TMP/real-branches.txt"
deleted_worktrees   "$TMP/run-real-63.log" > "$TMP/real-worktrees.txt"
MISSED_BRANCHES="$(LC_ALL=C comm -13 "$TMP/dry-branches.txt" "$TMP/real-branches.txt")"
MISSED_WORKTREES="$(LC_ALL=C comm -13 "$TMP/dry-worktrees.txt" "$TMP/real-worktrees.txt")"
if [ ! -s "$TMP/real-branches.txt" ] || [ ! -s "$TMP/real-worktrees.txt" ]; then
  bad "通常実行のログから削除済みブランチ / worktree を取り出せない — 包含比較が空振りになる"
elif [ -z "$MISSED_BRANCHES" ] && [ -z "$MISSED_WORKTREES" ]; then
  ok "通常実行が削除したブランチ / worktree は 1 つ残らず --dry-run の予告に載っていた"
else
  bad "--dry-run の予告に載っていないものが通常実行で削除された"
  { printf '%s\n' "$MISSED_BRANCHES" "$MISSED_WORKTREES" | sed 's/^/     /' >&2 || true; }
fi

predicted_branches  "$TMP/run-dry-63-mut-chain.log" > "$TMP/mut-chain-branches.txt"
predicted_worktrees "$TMP/run-dry-63-mut-chain.log" > "$TMP/mut-chain-worktrees.txt"
if [ -n "$(LC_ALL=C comm -13 "$TMP/mut-chain-branches.txt" "$TMP/real-branches.txt")" ] \
  && [ -n "$(LC_ALL=C comm -13 "$TMP/mut-chain-worktrees.txt" "$TMP/real-worktrees.txt")" ]; then
  ok "mutant（連鎖予告なし）では予告が通常実行の削除より少なくなる = 46.9 が mutant を赤にできる"
else
  bad "mutant（連鎖予告なし）の取りこぼしが観測できない — 46.9 の検出力は主張できない"
fi

# 46.10 変異テスト: --help の解析を依存確認の後ろへ戻した mutant は、gh / jq 不在で
#       usage を出さずに落ちる（46.1b の判定が mutant を赤にできる）。
MUTANT_DEPORDER="$TMP/merge-cleanup-mutant-deporder.sh"
awk '
  !moved && /^# ---- Step 0: 引数/ {
    print "WORK_TMP_MUTANT=\"$(mktemp -d)\" || die \"mktemp -d に失敗しました\""
    print "command -v gh >/dev/null 2>&1 || die \"gh CLI が必要です\""
    print "command -v jq >/dev/null 2>&1 || die \"jq が必要です\""
    moved = 1
  }
  { print }
' "$TARGET" > "$MUTANT_DEPORDER"
set +e
PATH="$NODEPS_BIN" bash "$MUTANT_DEPORDER" --help > "$TMP/run-help-nodeps-mutant.log" 2>&1
EXIT_HELP_NODEPS_MUT=$?
set -e
if ! cmp -s "$TARGET" "$MUTANT_DEPORDER" \
  && [ "$EXIT_HELP_NODEPS_MUT" -ne 0 ] \
  && ! grep -q '使い方:' "$TMP/run-help-nodeps-mutant.log"; then
  ok "mutant（依存確認を --help より前へ）は gh 不在で usage を出さず落ちる = 46.1b が mutant を赤にできる"
else
  bad "mutant（依存確認の順序）の退行が観測できない (exit=${EXIT_HELP_NODEPS_MUT})"
fi

guard_verdict_lines "$TMP/run-dry-63.log" > "$TMP/dry-guards.txt"
guard_verdict_lines "$TMP/run-real-63.log" > "$TMP/real-guards.txt"
if [ ! -s "$TMP/dry-guards.txt" ]; then
  bad "dry-run のログからガード判定行を取り出せない — 一致比較が空振りになる"
elif cmp -s "$TMP/dry-guards.txt" "$TMP/real-guards.txt"; then
  ok "--dry-run のガード判定は通常実行と 1 行も違わない（dry-run だけ緩まない）"
else
  bad "--dry-run のガード判定が通常実行と食い違う"
  { diff "$TMP/dry-guards.txt" "$TMP/real-guards.txt" | head -20 | sed 's/^/     /' >&2 || true; }
fi

# 46.9 (公開 ff-dev-toolkit#137) 通常実行の削除前の照合が、dry-run と同じ判定関数
#      （remote_delete_verdict）を通ることの検出力。46.7 の mutant（判定を常に match に
#      する）を --dry-run を外して、head が既に無い PR 65 に走らせる。原本は push せず、
#      mutant は削除 push を実行する — 通常実行が別の判定を持っていれば mutant は通常
#      実行を変えられず、この差は出ない。他の run の前提を崩さないよう suite の最後に置く。
PUSH_LINES_BEFORE_65="$(push_calls_lines)"
set +e
PATH="$MOCK:$PATH" bash "$TARGET" 65 > "$TMP/run-real-65.log" 2>&1
set -e
# 原本の件数は mutant を走らせる前に確定させる（後から数えると mutant の push まで含む）
PUSH_CALLS_65="$(push_calls_for "$DRY_ALREADY" "$PUSH_LINES_BEFORE_65")"
PUSH_LINES_BEFORE_65M="$(push_calls_lines)"
set +e
PATH="$MOCK:$PATH" bash "$MUTANT_VERDICT" 65 > "$TMP/run-real-65-mut-verdict.log" 2>&1
set -e
PUSH_CALLS_65M="$(push_calls_for "$DRY_ALREADY" "$PUSH_LINES_BEFORE_65M")"
if [ "$PUSH_CALLS_65" -eq 0 ] \
  && grep -qF "削除前の照合（git ls-remote）: origin に ${DRY_ALREADY} が無いため" "$TMP/run-real-65.log" \
  && [ "$PUSH_CALLS_65M" -ge 1 ]; then
  ok "通常実行の削除前の照合は dry-run と同じ判定関数を通る（常時 match の mutant だけが消えた ref へ push する）"
else
  bad "通常実行と dry-run の実在判定が同じ関数を通っていない、または mutant の差が観測できない (original=${PUSH_CALLS_65} mutant=${PUSH_CALLS_65M})"
fi

# 46.11 clean かつ unlocked な [gone] worktree の保護契約（先祖 OID 不一致 / GUARDS_OK=0 fail-closed / 変異テスト）
#       未一致クリーン [gone] worktree の基本保護（AC 1）は 46.3 / 46.8 で検証済み。
#       ここでは名前一致・headRefOid 先祖でもローカル先行コミットがあれば保護する（AC 2）、
#       一覧取得失敗時は条件一致 worktree でも fail-closed で残す（AC 4）、および変異テストを追加検証する。
DRY_ADV='feature/dry-gone-advanced'
git worktree add -q -b "$DRY_ADV" "$TMP/wt-dry-advanced" develop
echo adv-merged > "$TMP/wt-dry-advanced/adv.txt"
git -C "$TMP/wt-dry-advanced" add adv.txt
git -C "$TMP/wt-dry-advanced" commit -qm "merged commit on advanced gone branch"
git -C "$TMP/wt-dry-advanced" push -q --no-verify -u origin "$DRY_ADV"
register_merged_branch "$DRY_ADV"
git -C "$TMP/wt-dry-advanced" push -q --no-verify origin --delete "$DRY_ADV"
echo adv-unmerged > "$TMP/wt-dry-advanced/adv-unmerged.txt"
git -C "$TMP/wt-dry-advanced" add adv-unmerged.txt
git -C "$TMP/wt-dry-advanced" commit -qm "unmerged local commit ahead of merged PR"
printf '%s\n' 'adv-ignored.env' 'fc-ignored.env' >> "$(git -C "$CALLER" rev-parse --git-path info/exclude)"
printf 'ADV_SECRET=1\n' > "$TMP/wt-dry-advanced/adv-ignored.env"
WT_ADV_REAL="$(cd "$TMP/wt-dry-advanced" && pwd -P)"

DRY_FC='feature/dry-gone-matched-fc'
add_merged_clean_gone_worktree "$DRY_FC" "$TMP/wt-dry-fc"
printf 'FC_SECRET=1\n' > "$TMP/wt-dry-fc/fc-ignored.env"
WT_FC_REAL="$(cd "$TMP/wt-dry-fc" && pwd -P)"

if [ -z "$(git -C "$TMP/wt-dry-advanced" status --porcelain)" ] \
  && [ -z "$(git -C "$TMP/wt-dry-fc" status --porcelain)" ]; then
  ok "46.11 fixture: 先行コミット付き・一覧失敗テスト用 worktree ともに clean かつ unlocked（self-test）"
else
  bad "46.11 fixture が clean でない"
fi

# 46.11a GUARDS_OK=0 の通常実行: 一致するはずの worktree も fail-closed で残す（AC 4）
: > "$TMP/ghfail-merged.enabled"
set +e
PATH="$MOCK:$PATH" bash "$TARGET" --worktree-branch "$DRY_FC" 63 > "$TMP/run-real-63-failclosed.log" 2>&1
EXIT_REAL_FC=$?
set -e
rm -f "$TMP/ghfail-merged.enabled"

if [ "$EXIT_REAL_FC" -eq 2 ] \
  && grep -qF 'マージ済み PR 一覧の取得に失敗しました（fail-closed で縮退）' "$TMP/run-real-63-failclosed.log" \
  && grep -qF "マージ済み PR 一覧と照合できないため（fail-closed）、worktree の削除をスキップします: ${WT_FC_REAL}" "$TMP/run-real-63-failclosed.log" \
  && [ -d "$TMP/wt-dry-fc" ] \
  && [ -f "$TMP/wt-dry-fc/fc-ignored.env" ] \
  && git show-ref -q "refs/heads/${DRY_FC}" \
  && [ -d "$TMP/wt-dry-advanced" ] \
  && [ -f "$TMP/wt-dry-advanced/adv-ignored.env" ] \
  && git show-ref -q "refs/heads/${DRY_ADV}" \
  && [ -d "$TMP/wt-dry-gone" ] \
  && [ -f "$TMP/wt-dry-gone/dry-ignored.env" ] \
  && git show-ref -q 'refs/heads/feature/dry-gone-clean'; then
  ok "GUARDS_OK=0 の通常実行は一致候補を含めて clean [gone] worktree を fail-closed で保護する（exit=2）"
else
  bad "GUARDS_OK=0 の通常実行が期待どおりに worktree を保護していない (exit=${EXIT_REAL_FC})"
  { tail -30 "$TMP/run-real-63-failclosed.log" | sed 's/^/     /' >&2 || true; }
fi

# 46.11b GUARDS_OK=1 の通常実行: (名前, OID) 一致は削除し、先祖 OID 不一致は保護する（AC 2 + 陽性対照）
set +e
PATH="$MOCK:$PATH" bash "$TARGET" --worktree-branch "$DRY_FC" --worktree-branch "$DRY_ADV" 63 > "$TMP/run-real-63-ac2.log" 2>&1
EXIT_REAL_AC2=$?
set -e

if exit_is_complete "$EXIT_REAL_AC2" \
  && [ ! -d "$TMP/wt-dry-fc" ] \
  && ! git show-ref -q "refs/heads/${DRY_FC}" \
  && [ -d "$TMP/wt-dry-advanced" ] \
  && [ -f "$TMP/wt-dry-advanced/adv-ignored.env" ] \
  && git show-ref -q "refs/heads/${DRY_ADV}" \
  && grep -qF "worktree が残っていますが、(名前, OID) が MERGED PR の head と一致しないため削除をスキップします: ${WT_ADV_REAL}" "$TMP/run-real-63-ac2.log" \
  && [ -d "$TMP/wt-dry-gone" ] \
  && [ -f "$TMP/wt-dry-gone/dry-ignored.env" ] \
  && git show-ref -q 'refs/heads/feature/dry-gone-clean'; then
  ok "GUARDS_OK=1 は (名前, OID) 一致を削除しつつ、先祖 OID・未一致 [gone] worktree とブランチを保護する"
else
  bad "先祖 OID 不一致保護または一致対照の削除が期待どおりでない (exit=${EXIT_REAL_AC2})"
  { tail -30 "$TMP/run-real-63-ac2.log" | sed 's/^/     /' >&2 || true; }
fi

# 46.11c 変異テスト: WT_MERGED_MATCH ガードを無効化した mutant は未一致・先祖不一致を削除対象に出す
stage_cleanup_mutant "$TMP/mutant-wtmatch"
sed 's|if \[ "\$WT_MERGED_MATCH" != "1" \]; then|if false; then|' \
  "$TMP/mutant-wtmatch/lib/merge-cleanup-local.sh" > "$TMP/mutant-wtmatch/lib/merge-cleanup-local.new"
mv "$TMP/mutant-wtmatch/lib/merge-cleanup-local.new" "$TMP/mutant-wtmatch/lib/merge-cleanup-local.sh"
MUTANT_WTMATCH="$TMP/mutant-wtmatch/merge-cleanup.sh"
set +e
PATH="$MOCK:$PATH" bash "$MUTANT_WTMATCH" --dry-run --worktree-branch "$DRY_ADV" \
  --worktree-branch feature/dry-gone-clean 63 > "$TMP/run-dry-63-mut-wtmatch.log" 2>&1
set -e
if ! cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh" "$TMP/mutant-wtmatch/lib/merge-cleanup-local.sh" \
  && grep -qF "削除対象の worktree: ${WT_GONE_REAL}" "$TMP/run-dry-63-mut-wtmatch.log" \
  && grep -qF "削除対象の worktree: ${WT_ADV_REAL}" "$TMP/run-dry-63-mut-wtmatch.log"; then
  ok "mutant（WT_MERGED_MATCH ガード無効化）は未一致・先祖一致 [gone] worktree を削除対象に出す = 46.11 が mutant を赤にできる"
else
  bad "mutant（WT_MERGED_MATCH ガード無効化）の退行が観測できない"
  { tail -30 "$TMP/run-dry-63-mut-wtmatch.log" | sed 's/^/     /' >&2 || true; }
fi

# suite-cases-end: cwd-and-dry-run.sh
