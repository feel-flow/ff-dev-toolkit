#!/usr/bin/env bash
#
# hooks/check-agents-md.sh（共通入口 AGENTS.md 検査・CLAUDE.md 隠蔽検出、ADR-099）の回帰検証。
#
# 実 ~/.claude や実作業ツリーには触れない。FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT と
# FF_DEV_TOOLKIT_AGENTS_MD_HOME で fixture を注入する。
#
# 空振り検出: AGENTS.md 不在・CLAUDE.md/.claude/CLAUDE.md/CLAUDE.local.md・祖先 CLAUDE.md の各隠蔽、
#   入れ子の worktree では親の独立行 import を除外しない旧実装で 7b が赤。親の写し・参照先不在・途中の階層は警告を要求。
#   グローバル ~/.claude/CLAUDE.md 除外、独立行 @AGENTS.md 互換ブリッジ除外（本文中言及は除外しない）、
#   FF_DEV_TOOLKIT_SKIP=agents-md、ASDD hooks=false、git リポジトリ外無出力、hooks.json / hooks.codex.json 配線と
#   変異対照（AGENTS.md 不在通知と CLAUDE.local.md 検出を潰す変異で赤）を固定する。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: hooks/check-agents-md.sh hooks/asdd-hook-gate.sh hooks/asdd-feature.mjs hooks/hooks.json hooks/hooks.codex.json /plugins/ff-dev-hooks/hooks/hooks.codex.json
# run-all-depends: scripts/lib/l4-declarations.*
# run-all-depends: tests/lib/git-fixture.sh tests/lib/git-isolated.gitconfig
# run-all-not-depends: /AGENTS.md fixture の一時ディレクトリに書くファイル名だけで実物は読まない
# run-all-not-depends: tests/init-agents-md/fixtures/expected/AGENTS.md fixture の一時ディレクトリに書くファイル名だけで別 suite の fixture は読まない
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$PLUGIN_ROOT/hooks/check-agents-md.sh"
HOOKS_JSON="$PLUGIN_ROOT/hooks/hooks.json"
HOOKS_CODEX_JSON="$PLUGIN_ROOT/../ff-dev-hooks/hooks/hooks.codex.json"
[ -f "$HOOKS_CODEX_JSON" ] || HOOKS_CODEX_JSON="$PLUGIN_ROOT/hooks/hooks.codex.json"
L4_TSV="$PLUGIN_ROOT/scripts/lib/l4-declarations.tsv"

[ -f "$TARGET" ] || { echo "✗ hooks/check-agents-md.sh が見つかりません: $TARGET" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "✗ jq が必要です（通知 JSON の構文検証に使用）" >&2; exit 1; }

if _mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-check-agents-md.XXXXXX" 2>&1)" && [ -d "$_mktemp_out" ]; then
  TMP="$_mktemp_out"
else
  echo "✗ 一時ディレクトリを作成できません: $_mktemp_out" >&2
  exit 1
fi

REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$TMP"
  if [ "$rc" -eq 0 ] && [ "$REACHED_END" -ne 1 ]; then
    echo "✗ check-agents-md: 最後まで到達しませんでした" >&2
    exit 1
  fi
  exit "$rc"
}
trap cleanup EXIT

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

run_hook() {
  # $1: hook script  $2: repo_root  $3: fake_home  $4: skip_val (optional)
  local script="$1" repo="$2" fhome="$3" skip_val="${4:-}"
  local out_file="$TMP/out.txt" err_file="$TMP/err.txt"
  : > "$out_file"; : > "$err_file"
  local rc=0
  env -u FF_DEV_TOOLKIT_SKIP -u CLAUDE_CONFIG_DIR -u FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT -u FF_DEV_TOOLKIT_AGENTS_MD_HOME \
    FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT="$repo" \
    FF_DEV_TOOLKIT_AGENTS_MD_HOME="$fhome" \
    ${skip_val:+FF_DEV_TOOLKIT_SKIP="$skip_val"} \
    bash "$script" </dev/null >"$out_file" 2>"$err_file" || rc=$?
  RUN_RC="$rc"
  RUN_OUT="$(cat "$out_file")"
  RUN_ERR="$(cat "$err_file")"
}

# ---- 1. 配線・実行権限 ---------------------------------------------------------
if [ -x "$TARGET" ]; then ok "hooks/check-agents-md.sh に実行権限がある"; else bad "hooks/check-agents-md.sh に実行権限が無い"; fi
if jq -e '.hooks.SessionStart[].hooks[] | select(.command | contains("check-agents-md.sh")) | .timeout > 0' "$HOOKS_JSON" >/dev/null 2>&1; then
  ok "hooks/hooks.json の SessionStart に check-agents-md.sh が timeout 付きで配線されている"
else
  bad "hooks/hooks.json に check-agents-md.sh の配線が無い"
fi
if jq -e '.hooks.SessionStart[].hooks[] | select(.command | contains("check-agents-md.sh")) | .timeout > 0' "$HOOKS_CODEX_JSON" >/dev/null 2>&1; then
  ok "hooks/hooks.codex.json の SessionStart に check-agents-md.sh が timeout 付きで配線されている"
else
  bad "hooks/hooks.codex.json に check-agents-md.sh の配線が無い"
fi
if grep -qE '^agents-md[[:space:]]' "$L4_TSV"; then
  ok "scripts/lib/l4-declarations.tsv に agents-md が登録されている"
else
  bad "scripts/lib/l4-declarations.tsv に agents-md が無い"
fi

# ---- 2. 正常ケース（AGENTS.md のみ、隠蔽なし） → 無出力 / rc=0 ----------------
FAKE_HOME="$TMP/home"
mkdir -p "$FAKE_HOME/.claude"
REPO_CLEAN="$FAKE_HOME/work/clean"
mkdir -p "$REPO_CLEAN"
printf '# AGENTS.md\n' > "$REPO_CLEAN/AGENTS.md"
run_hook "$TARGET" "$REPO_CLEAN" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_OUT" ] && [ -z "$RUN_ERR" ]; then
  ok "正常（AGENTS.md 単一・隠蔽なし）→ 無出力・rc=0・stderr 空"
else
  bad "正常ケースで予期しない出力または終了コード（rc=${RUN_RC}, out=${RUN_OUT}, err=${RUN_ERR}）"
fi

# ---- 3. グローバル ~/.claude/CLAUDE.md は祖先にあっても除外 --------------------
printf '# user global\n' > "$FAKE_HOME/.claude/CLAUDE.md"
run_hook "$TARGET" "$REPO_CLEAN" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_OUT" ] && [ -z "$RUN_ERR" ]; then
  ok "ユーザー共通 ~/.claude/CLAUDE.md は隠蔽候補から除外 → 無出力"
else
  bad "ユーザー共通 ~/.claude/CLAUDE.md を誤って隠蔽検出した（out=${RUN_OUT}）"
fi

# ---- 4. AGENTS.md 不在 → SessionStart JSON 通知（/init-agents-md を案内） ------
REPO_MISSING="$FAKE_HOME/work/missing"
mkdir -p "$REPO_MISSING"
run_hook "$TARGET" "$REPO_MISSING" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' <<<"$RUN_OUT" >/dev/null 2>&1 \
   && grep -qF '/init-agents-md' <<<"$RUN_OUT" && grep -qF 'FF_DEV_TOOLKIT_SKIP=agents-md' <<<"$RUN_OUT"; then
  ok "AGENTS.md 不在 → SessionStart JSON で /init-agents-md とスキップ鍵を案内"
else
  bad "AGENTS.md 不在の通知が不正（rc=${RUN_RC}, out=${RUN_OUT}, err=${RUN_ERR}）"
fi

# ---- 5. 隠蔽ファイル（CLAUDE.md / .claude/CLAUDE.md / CLAUDE.local.md） --------
for rel in "CLAUDE.md" ".claude/CLAUDE.md" "CLAUDE.local.md"; do
  repo_s="$FAKE_HOME/work/shadow-${rel//\//_}"
  mkdir -p "$repo_s/.claude"
  printf '# AGENTS.md\n' > "$repo_s/AGENTS.md"
  printf '# shadowing\n' > "$repo_s/$rel"
  run_hook "$TARGET" "$repo_s" "$FAKE_HOME"
  if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' <<<"$RUN_OUT" >/dev/null 2>&1 \
     && grep -qF "$rel" <<<"$RUN_OUT" && grep -qF '@AGENTS.md' <<<"$RUN_OUT"; then
    ok "隠蔽ファイル ${rel} 検出 → SessionStart JSON でパスと @AGENTS.md 互換案を案内"
  else
    bad "隠蔽ファイル ${rel} を検出できない（rc=${RUN_RC}, out=${RUN_OUT}）"
  fi
done

# ---- 6. 祖先ディレクトリの CLAUDE.md による隠蔽 --------------------------------
ANC_DIR="$FAKE_HOME/work/ancestor-root"
REPO_SUB="$ANC_DIR/child-repo"
mkdir -p "$REPO_SUB"
printf '# ancestor claude\n' > "$ANC_DIR/CLAUDE.md"
printf '# AGENTS.md\n' > "$REPO_SUB/AGENTS.md"
run_hook "$TARGET" "$REPO_SUB" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' <<<"$RUN_OUT" >/dev/null 2>&1 \
   && grep -qF 'ancestor-root/CLAUDE.md' <<<"$RUN_OUT"; then
  ok "祖先ディレクトリの CLAUDE.md を隠蔽として検出"
else
  bad "祖先ディレクトリの CLAUDE.md を検出できない（rc=${RUN_RC}, out=${RUN_OUT}）"
fi

# ---- 7. ルート CLAUDE.md の独立行 @AGENTS.md import は互換ブリッジとして除外 ---
REPO_BRIDGE="$FAKE_HOME/work/bridge"
mkdir -p "$REPO_BRIDGE"
printf '# AGENTS.md\n' > "$REPO_BRIDGE/AGENTS.md"
printf '@AGENTS.md\n' > "$REPO_BRIDGE/CLAUDE.md"
run_hook "$TARGET" "$REPO_BRIDGE" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_OUT" ] && [ -z "$RUN_ERR" ]; then
  ok "ルート CLAUDE.md の独立行 @AGENTS.md import → 互換ブリッジとして無出力"
else
  bad "互換ブリッジを誤検出した（out=${RUN_OUT}）"
fi

# ---- 7b. 入れ子の linked worktree から親の互換ブリッジを判定 ----
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
# 単体起動でも利用者の署名設定やグローバル hook を引き継がない。
export GIT_CONFIG_GLOBAL="$SCRIPT_DIR/../lib/git-isolated.gitconfig" GIT_CONFIG_NOSYSTEM=1
ff_git_fixture_init "$REPO_BRIDGE"
git -C "$REPO_BRIDGE" add AGENTS.md CLAUDE.md
git -C "$REPO_BRIDGE" commit -qm bridge
NESTED="$REPO_BRIDGE/.claude/worktrees/x"
git -C "$REPO_BRIDGE" worktree add -q --detach "$NESTED" HEAD
pushd "$NESTED" >/dev/null
# ルートの上書きを空にし、実際の cwd から Git に解決させる。
run_hook "$TARGET" "" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && [ -z "$RUN_OUT" ]; then
  ok "入れ子の worktree と親がともに @AGENTS.md を読み込む場合は無出力"
else
  bad "親の互換ブリッジを誤検出した（rc=${RUN_RC}, out=${RUN_OUT}）"
fi

expect_nested_warning() {
  local expected="$1" label="$2" unexpected="$3"
  run_hook "$TARGET" "" "$FAKE_HOME"
  if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && jq -e --arg path "$expected" --arg other "$unexpected" '
    .hookSpecificOutput.hookEventName == "SessionStart" and
    (.systemMessage | contains($path)) and
    (.systemMessage | contains($other) | not) and
    (.systemMessage | contains("worktrees/x/CLAUDE.md") | not)
  ' <<<"$RUN_OUT" >/dev/null; then
    ok "$label"
  else
    bad "$label の警告が不正（rc=${RUN_RC}, out=${RUN_OUT}）"
  fi
}
cp "$REPO_BRIDGE/AGENTS.md" "$REPO_BRIDGE/CLAUDE.md"
expect_nested_warning "bridge/CLAUDE.md" "親の本文の写しは警告" "worktrees/CLAUDE.md"
cp "$NESTED/CLAUDE.md" "$REPO_BRIDGE/CLAUDE.md"
mv "$REPO_BRIDGE/AGENTS.md" "$REPO_BRIDGE/.claude/worktrees/"
expect_nested_warning "bridge/CLAUDE.md" "親の AGENTS.md がなければ警告" "worktrees/CLAUDE.md"
cp "$NESTED/AGENTS.md" "$REPO_BRIDGE/AGENTS.md"
cp "$NESTED/CLAUDE.md" "$REPO_BRIDGE/.claude/worktrees/"
expect_nested_warning "worktrees/CLAUDE.md" "作業ツリーのルート以外では import があっても警告" "bridge/CLAUDE.md"
popd >/dev/null

# ---- 8. 本文中言及・フェンス内例示・行頭自然文・AGENTS.md不在時ブリッジは除外しない ---
REPO_PROSE="$FAKE_HOME/work/prose"
mkdir -p "$REPO_PROSE"
printf '# AGENTS.md\n' > "$REPO_PROSE/AGENTS.md"
printf '# Legacy\n旧環境互換では @AGENTS.md を書く。\n' > "$REPO_PROSE/CLAUDE.md"
run_hook "$TARGET" "$REPO_PROSE" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && [ -n "$RUN_OUT" ] && grep -qF 'CLAUDE.md' <<<"$RUN_OUT"; then
  ok "本文中言及だけの CLAUDE.md は互換除外せず隠蔽として検出"
else
  bad "本文中言及だけの CLAUDE.md を互換ブリッジと誤認した（rc=${RUN_RC}, out=${RUN_OUT}）"
fi

printf '# Legacy\n```markdown\n@AGENTS.md\n```\n' > "$REPO_PROSE/CLAUDE.md"
run_hook "$TARGET" "$REPO_PROSE" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && [ -n "$RUN_OUT" ] && grep -qF 'CLAUDE.md' <<<"$RUN_OUT"; then
  ok "コードフェンス内の @AGENTS.md は互換除外せず隠蔽として検出"
else
  bad "コードフェンス内の @AGENTS.md を互換ブリッジと誤認した（rc=${RUN_RC}, out=${RUN_OUT}）"
fi

printf '@AGENTS.md へ移行予定のため当面こちらを保守\n' > "$REPO_PROSE/CLAUDE.md"
run_hook "$TARGET" "$REPO_PROSE" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && [ -n "$RUN_OUT" ] && grep -qF 'CLAUDE.md' <<<"$RUN_OUT"; then
  ok "行頭自然文の @AGENTS.md は互換除外せず隠蔽として検出"
else
  bad "行頭自然文の @AGENTS.md を互換ブリッジと誤認した（rc=${RUN_RC}, out=${RUN_OUT}）"
fi

REPO_NO_AGENTS_BRIDGE="$FAKE_HOME/work/no-agents-bridge"
mkdir -p "$REPO_NO_AGENTS_BRIDGE"
printf '@AGENTS.md\n' > "$REPO_NO_AGENTS_BRIDGE/CLAUDE.md"
run_hook "$TARGET" "$REPO_NO_AGENTS_BRIDGE" "$FAKE_HOME"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' <<<"$RUN_OUT" >/dev/null 2>&1 \
   && grep -qF '/init-agents-md' <<<"$RUN_OUT" && grep -qF 'CLAUDE.md' <<<"$RUN_OUT"; then
  ok "AGENTS.md 不在＋CLAUDE.md の @AGENTS.md → 不在と隠蔽の両方を妥当 JSON で通知"
else
  bad "AGENTS.md 不在＋@AGENTS.md の通知が不正（rc=${RUN_RC}, out=${RUN_OUT}）"
fi

# ---- 8b. サブディレクトリ起点（cwd が repo 配下）の隠蔽ファイル検出 ------------
REPO_MONO="$FAKE_HOME/work/monorepo"
mkdir -p "$REPO_MONO/packages/app"
printf '# root AGENTS.md\n' > "$REPO_MONO/AGENTS.md"
printf '# subdir CLAUDE.md\n' > "$REPO_MONO/packages/app/CLAUDE.md"
mono_rc=0
mono_err="$TMP/mono.err"
mono_out="$(cd "$REPO_MONO/packages/app" && env -u FF_DEV_TOOLKIT_SKIP -u CLAUDE_CONFIG_DIR \
  FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT="$REPO_MONO" \
  FF_DEV_TOOLKIT_AGENTS_MD_HOME="$FAKE_HOME" \
  bash "$TARGET" </dev/null 2>"$mono_err")" || mono_rc=$?
if [ "$mono_rc" -eq 0 ] && [ ! -s "$mono_err" ] && jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' <<<"$mono_out" >/dev/null 2>&1 \
   && grep -qF 'packages/app/CLAUDE.md' <<<"$mono_out"; then
  ok "サブディレクトリ起点の CLAUDE.md 隠蔽を検出"
else
  bad "サブディレクトリ起点の CLAUDE.md 隠蔽を検出できない（rc=${mono_rc}, out=${mono_out}）"
fi

# ---- 8c. CLAUDE_CONFIG_DIR 指定時のユーザーグローバル除外 ----------------------
CFG_DIR="$TMP/custom-claude-cfg"
mkdir -p "$CFG_DIR/subrepo"
printf '# global via CLAUDE_CONFIG_DIR\n' > "$CFG_DIR/CLAUDE.md"
printf '# AGENTS.md\n' > "$CFG_DIR/subrepo/AGENTS.md"
cfg_rc=0
cfg_err="$TMP/cfg.err"
cfg_out="$(env -u FF_DEV_TOOLKIT_SKIP -u FF_DEV_TOOLKIT_AGENTS_MD_HOME \
  CLAUDE_CONFIG_DIR="$CFG_DIR" \
  FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT="$CFG_DIR/subrepo" \
  bash "$TARGET" </dev/null 2>"$cfg_err")" || cfg_rc=$?
if [ "$cfg_rc" -eq 0 ] && [ ! -s "$cfg_err" ] && [ -z "$cfg_out" ]; then
  ok "CLAUDE_CONFIG_DIR/CLAUDE.md はユーザーグローバルとして除外 → 無出力"
else
  bad "CLAUDE_CONFIG_DIR/CLAUDE.md を誤って隠蔽検出（rc=${cfg_rc}, out=${cfg_out}）"
fi

# ---- 9. FF_DEV_TOOLKIT_SKIP=agents-md → 無出力 ---------------------------------
run_hook "$TARGET" "$REPO_MISSING" "$FAKE_HOME" "agents-md"
if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_OUT" ] && [ -z "$RUN_ERR" ]; then
  ok "FF_DEV_TOOLKIT_SKIP=agents-md で通知をスキップ → 無出力"
else
  bad "FF_DEV_TOOLKIT_SKIP=agents-md が効かない（rc=${RUN_RC}, out=${RUN_OUT}）"
fi

# ---- 10. ASDD 2.0 features.hooks=false → 無出力（true の対照では通知が出る） ---
REPO_ASDD="$FAKE_HOME/work/asdd-off"
mkdir -p "$REPO_ASDD/.asdd"
cat > "$REPO_ASDD/.asdd/config.json" <<'JSON'
{
  "schemaVersion": 1,
  "project": { "name": "demo", "purpose": "test", "owner": "dev" },
  "style": "developer",
  "stage": "poc",
  "tools": ["claude"],
  "documents": ["MASTER"],
  "features": { "ace": false, "retrospective": false, "multiReview": false, "hooks": false, "ci": false },
  "workflow": "simple",
  "decisions": [],
  "github": null
}
JSON
asdd_rc=0; asdd_err="$TMP/asdd.err"
out_asdd="$(cd "$REPO_ASDD" && env -u FF_DEV_TOOLKIT_SKIP -u CLAUDE_CONFIG_DIR \
  FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT="$REPO_ASDD" \
  FF_DEV_TOOLKIT_AGENTS_MD_HOME="$FAKE_HOME" \
  bash "$TARGET" </dev/null 2>"$asdd_err")" || asdd_rc=$?
if [ "$asdd_rc" -eq 0 ] && [ ! -s "$asdd_err" ] && [ -z "$out_asdd" ]; then
  ok "ASDD 2.0 features.hooks=false → 無出力・rc=0"
else
  bad "ASDD 2.0 features.hooks=false で異常（rc=${asdd_rc}, out=${out_asdd}）"
fi
sed 's/"hooks": false/"hooks": true/' "$REPO_ASDD/.asdd/config.json" > "$REPO_ASDD/.asdd/config.json.tmp"
mv "$REPO_ASDD/.asdd/config.json.tmp" "$REPO_ASDD/.asdd/config.json"
asdd_on_rc=0; asdd_on_err="$TMP/asdd-on.err"
out_asdd_on="$(cd "$REPO_ASDD" && env -u FF_DEV_TOOLKIT_SKIP -u CLAUDE_CONFIG_DIR \
  FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT="$REPO_ASDD" \
  FF_DEV_TOOLKIT_AGENTS_MD_HOME="$FAKE_HOME" \
  bash "$TARGET" </dev/null 2>"$asdd_on_err")" || asdd_on_rc=$?
if [ "$asdd_on_rc" -eq 0 ] && [ ! -s "$asdd_on_err" ] && grep -qF '/init-agents-md' <<<"$out_asdd_on"; then
  ok "ASDD 2.0 features.hooks=true（対照）→ 通知が出る・rc=0"
else
  bad "ASDD 2.0 features.hooks=true で異常（rc=${asdd_on_rc}, out=${out_asdd_on}）"
fi

# ---- 11. git リポジトリ外 → 無出力・rc=0 ---------------------------------------
NON_GIT="$TMP/non-git"
mkdir -p "$NON_GIT"
nongit_rc=0; nongit_err="$TMP/nongit.err"
out_nongit="$(cd "$NON_GIT" && env -u FF_DEV_TOOLKIT_SKIP -u CLAUDE_CONFIG_DIR -u FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT \
  FF_DEV_TOOLKIT_AGENTS_MD_HOME="$FAKE_HOME" \
  bash "$TARGET" </dev/null 2>"$nongit_err")" || nongit_rc=$?
if [ "$nongit_rc" -eq 0 ] && [ ! -s "$nongit_err" ] && [ -z "$out_nongit" ]; then
  ok "git リポジトリ外（repo root 未解決）→ 無出力・rc=0"
else
  bad "git リポジトリ外で異常（rc=${nongit_rc}, out=${out_nongit}）"
fi

# ---- 12. 変異テスト（空振り検出の証明） ----------------------------------------
MUT_DIR="$TMP/mut"
mkdir -p "$MUT_DIR/hooks" "$MUT_DIR/scripts/lib"
cp "$PLUGIN_ROOT/hooks/asdd-hook-gate.sh" "$MUT_DIR/hooks/"
cp "$PLUGIN_ROOT/hooks/asdd-feature.mjs" "$MUT_DIR/hooks/"
cp "$PLUGIN_ROOT/scripts/lib/l4-declarations.sh" "$MUT_DIR/scripts/lib/"
cp "$PLUGIN_ROOT/scripts/lib/l4-declarations.tsv" "$MUT_DIR/scripts/lib/"

# 変異 A: has_agents_md を常に 1 に固定 → AGENTS.md 不在が検出不能になる
sed 's/has_agents_md=0/has_agents_md=1/' "$TARGET" > "$MUT_DIR/hooks/mut-missing.sh"
if cmp -s "$TARGET" "$MUT_DIR/hooks/mut-missing.sh"; then
  bad "変異テスト A: sed が変異を適用できていない"
else
  run_hook "$MUT_DIR/hooks/mut-missing.sh" "$REPO_MISSING" "$FAKE_HOME"
  if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && [ -z "$RUN_OUT" ]; then
    ok "変異テスト A: AGENTS.md 不在判定を潰すと通知が消える（空振りしない）"
  else
    bad "変異テスト A: 変異後の結果が想定外（rc=${RUN_RC}, out=${RUN_OUT}, err=${RUN_ERR}）"
  fi
fi

# 変異 B: CLAUDE.local.md を候補から除外 → CLAUDE.local.md 隠蔽が検出不能になる
sed 's/"CLAUDE.local.md"//' "$TARGET" > "$MUT_DIR/hooks/mut-local.sh"
if cmp -s "$TARGET" "$MUT_DIR/hooks/mut-local.sh"; then
  bad "変異テスト B: sed が変異を適用できていない"
else
  REPO_MUT_LOCAL="$FAKE_HOME/work/shadow-CLAUDE.local.md"
  run_hook "$MUT_DIR/hooks/mut-local.sh" "$REPO_MUT_LOCAL" "$FAKE_HOME"
  if [ "$RUN_RC" -eq 0 ] && [ -z "$RUN_ERR" ] && [ -z "$RUN_OUT" ]; then
    ok "変異テスト B: CLAUDE.local.md 候補を削ると隠蔽通知が消える（空振りしない）"
  else
    bad "変異テスト B: 変異後の結果が想定外（rc=${RUN_RC}, out=${RUN_OUT}, err=${RUN_ERR}）"
  fi
fi

echo ""
echo "check-agents-md: ${PASS} 件成功 / ${FAIL} 件失敗"
REACHED_END=1
[ "$FAIL" -eq 0 ]
