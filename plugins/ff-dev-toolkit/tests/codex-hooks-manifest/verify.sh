#!/usr/bin/env bash
#
# codex-hooks-manifest: Codex CLI 向けフック分離構成（ff-dev-toolkit + ff-dev-hooks）の
# 静的契約・同期検証・起動再現（AC 3 / AC 4 / ラベル単独検査含む）・変異検出。
#
# 背景:
#   Codex CLI 0.173+ はプラグインの hooks の onFailure: "block" を解釈し、さらに 0.179.0 は
#   プラグイン同梱内容全体のハッシュを照合する。スキルや文書だけの更新でも再承認が必要に
#   なるため、Codex 向けフック＋実行時依存一式を独立プラグイン ff-dev-hooks
#   （plugins/ff-dev-hooks/）へ分離した。
#   Codex CLI 0.179.0 は .codex-plugin/plugin.json から "hooks" を消すと hooks/hooks.json へ
#   自動フォールバックするため、ff-dev-toolkit 側は "hooks": "./hooks/hooks.codex.json" を
#   維持したまま hooks/hooks.codex.json を明示的な空定義（{"hooks": {}}）にする。
#   一方 ff-dev-hooks 側には hooks/hooks.json を置かず、Claude Code での二重登録を防ぐ。
#
# 空振り検出: 隔離コピーへの 12 独立変異（(a) toolkit .codex-plugin/plugin.json 不在 / (b) toolkit hooks フィールド削除（フォールバック二重登録） / (c) toolkit hooks.codex.json 非空化（二重登録） / (d) hooks.json から onFailure:block 削除 / (e) ff-dev-hooks .codex-plugin/plugin.json 不在 / (f) ff-dev-hooks version 不一致 / (g) ff-dev-hooks hooks パス改変 / (h) ff-dev-hooks hooks/hooks.json 混入（Claude Code 二重登録） / (i) ff-dev-hooks hooks.codex.json への onFailure:block 混入 / (j) ff-dev-hooks hooks.codex.json の timeout 改変ドリフト / (k) ff-dev-hooks hooks.codex.json 破損 JSON / (l) ff-dev-hooks compat.json 破損）、AC 3 変異対照（../ff-dev-toolkit 参照でマーカー生成）、および sync-ff-dev-hooks --check の 3 独立ドリフト変異（symlink 混入 / 依存ファイル欠落 / 内容改変）がすべて赤（rc=1）になり、無変異対照は全件緑（2026-12-21 macOS 実測）。診断の起動から -I を外すと、置いた json.py が動いて赤になる（2026-12-29 Windows 実測）。起動行が見つからない回も赤になる。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: .claude-plugin/plugin.json .codex-plugin/plugin.json .mcp.codex.json hooks/hooks.json hooks/hooks.codex.json hooks/*.sh hooks/*.mjs hooks/*.py scripts/check-codex-hooks-setup.sh LICENSE scripts/asdd/config.mjs scripts/check-closing-keywords.sh scripts/check-review-roster-drift.sh scripts/decision-tree/* scripts/effort-report.sh scripts/jev/jev-decide.sh scripts/jev/jev-judge.sh scripts/jev/questions/root.json scripts/lib/* tests/lib/* skills/setup-github-labels/SKILL.md skills/create-issue/SKILL.md docs-template/05-operations/deployment/github-setup.md /plugins/ff-dev-hooks/ /scripts/sync-ff-dev-hooks.sh
# run-all-indirect: /.claude-plugin/marketplace.json /oss/ff-dev-toolkit/.claude-plugin/marketplace.json
# run-all-not-depends: tests/run-all.sh 走行中ロック .meta の label 文字列（実体は実行しない）
# run-all-not-depends: scripts/decision-tree/route.sh AC 3 隔離 decoy fixture の仮ファイル名であり本体実体は読まない
# run-all-not-depends: scripts/asdd/config.mjs AC 3 隔離 decoy fixture の仮ファイル名であり本体実体は読まない
# run-all-not-depends: skills/retrospective/SKILL.md AC 3 隔離 decoy fixture の仮ファイル名であり本体実体は読まない

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd -P)"
HOOKS_PLUGIN_ROOT="$REPO_ROOT/plugins/ff-dev-hooks"
SYNC_HOOKS_SCRIPT="$REPO_ROOT/scripts/sync-ff-dev-hooks.sh"
SETUP_CHECK="$PLUGIN_ROOT/scripts/check-codex-hooks-setup.sh"

# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
# shellcheck source=../lib/gate-in-flight.sh
. "$SCRIPT_DIR/../lib/gate-in-flight.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "✗ codex-hooks-manifest: jq が見つかりません（検証不能のため赤）" >&2
  exit 1
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/codex-hooks-manifest.XXXXXX")"
SLEEP_PID=""
FF_REACHED_END=0
cleanup() {
  local rc=$?
  if [ -n "$SLEEP_PID" ]; then
    kill "$SLEEP_PID" 2>/dev/null || true
    wait "$SLEEP_PID" 2>/dev/null || true
  fi
  rm -rf "$TMP"
  if [ "$rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ codex-hooks-manifest: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$rc"
}
trap cleanup EXIT

PASS=0
FAIL=0
ok()  { printf '  ✓ %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  ✗ %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }

# 静的契約の検証本体（実体と変異コピーの両方から同じ関数を呼ぶ）
validate_separated_layout() { # $1: toolkit_root $2: hooks_plugin_root
  local tk="$1" hk="$2"
  local tk_claude="$tk/.claude-plugin/plugin.json"
  local tk_codex="$tk/.codex-plugin/plugin.json"
  local tk_base_hooks="$tk/hooks/hooks.json"
  local tk_codex_hooks="$tk/hooks/hooks.codex.json"
  local hk_claude="$hk/.claude-plugin/plugin.json"
  local hk_codex="$hk/.codex-plugin/plugin.json"
  local hk_codex_hooks="$hk/hooks/hooks.codex.json"
  local hk_compat="$hk/compat.json"

  local c_name="" x_name="" c_ver="" x_ver="" hooks_rel="" skills_rel="" mcp_rel=""
  local hk_c_name="" hk_x_name="" hk_c_ver="" hk_x_ver="" hk_hooks_rel=""
  local on_fail_cnt="" gate_on_fail_cnt="" review_on_fail_cnt="" tk_nonempty=""

  for f in "$tk_claude" "$tk_codex" "$tk_base_hooks" "$tk_codex_hooks" \
           "$hk_claude" "$hk_codex" "$hk_codex_hooks" "$hk_compat"; do
    [ -f "$f" ] || { echo "missing file: $f" >&2; return 1; }
    jq empty "$f" 2>/dev/null || { echo "invalid JSON: $f" >&2; return 1; }
  done

  # Claude Code 二重登録防止: ff-dev-hooks 側に hooks/hooks.json を置かない
  [ ! -e "$hk/hooks/hooks.json" ] || { echo "ff-dev-hooks must not have hooks/hooks.json" >&2; return 1; }

  # ff-dev-toolkit マニフェスト整合
  c_name="$(jq -er '.name | strings | select(length > 0)' "$tk_claude" 2>/dev/null)" || { echo "missing toolkit claude name" >&2; return 1; }
  x_name="$(jq -er '.name | strings | select(length > 0)' "$tk_codex" 2>/dev/null)" || { echo "missing toolkit codex name" >&2; return 1; }
  [ "$c_name" = "$x_name" ] || { echo "toolkit name mismatch" >&2; return 1; }
  c_ver="$(jq -er '.version | strings | select(length > 0)' "$tk_claude" 2>/dev/null)" || { echo "missing toolkit claude version" >&2; return 1; }
  x_ver="$(jq -er '.version | strings | select(length > 0)' "$tk_codex" 2>/dev/null)" || { echo "missing toolkit codex version" >&2; return 1; }
  [ "$c_ver" = "$x_ver" ] || { echo "toolkit version mismatch" >&2; return 1; }

  # Codex フォールバック抑止: hooks パスを維持し、中身を厳密に空 {} にする
  hooks_rel="$(jq -er '.hooks | strings' "$tk_codex" 2>/dev/null)" || { echo "missing hooks field in toolkit .codex-plugin/plugin.json" >&2; return 1; }
  [ "$hooks_rel" = "./hooks/hooks.codex.json" ] || { echo "unexpected toolkit hooks path: $hooks_rel" >&2; return 1; }
  tk_nonempty="$(jq -e '.hooks | type == "object" and length == 0' "$tk_codex_hooks" 2>/dev/null)" || { echo "toolkit hooks.codex.json must have empty hooks object" >&2; return 1; }

  skills_rel="$(jq -er '.skills | strings' "$tk_codex" 2>/dev/null)" || { echo "missing skills field in toolkit .codex-plugin/plugin.json" >&2; return 1; }
  [ -d "$tk/${skills_rel#./}" ] || { echo "skills path not found: $skills_rel" >&2; return 1; }
  mcp_rel="$(jq -er '.mcpServers | strings' "$tk_codex" 2>/dev/null)" || { echo "missing mcpServers field in toolkit .codex-plugin/plugin.json" >&2; return 1; }
  [ -f "$tk/${mcp_rel#./}" ] || { echo "mcpServers path not found: $mcp_rel" >&2; return 1; }

  # Claude Code / Antigravity の fail-closed 保護は維持
  gate_on_fail_cnt="$(jq '[.hooks.PreToolUse[]?.hooks[]? | select(.onFailure == "block" and (.command | contains("guard-gate-in-flight.sh")))] | length' "$tk_base_hooks")"
  [ "$gate_on_fail_cnt" = "1" ] || { echo "hooks.json lost guard-gate-in-flight onFailure:block (count=${gate_on_fail_cnt})" >&2; return 1; }
  review_on_fail_cnt="$(jq '[.hooks.PreToolUse[]?.hooks[]? | select(.onFailure == "block" and (.command | contains("guard-review-in-flight.sh")))] | length' "$tk_base_hooks")"
  [ "$review_on_fail_cnt" = "1" ] || { echo "hooks.json lost guard-review-in-flight onFailure:block (count=${review_on_fail_cnt})" >&2; return 1; }

  # ff-dev-hooks マニフェスト整合
  hk_c_name="$(jq -er '.name | strings | select(. == "ff-dev-hooks")' "$hk_claude" 2>/dev/null)" || { echo "invalid ff-dev-hooks claude name" >&2; return 1; }
  hk_x_name="$(jq -er '.name | strings | select(. == "ff-dev-hooks")' "$hk_codex" 2>/dev/null)" || { echo "invalid ff-dev-hooks codex name" >&2; return 1; }
  [ "$hk_c_name" = "$hk_x_name" ] || { echo "ff-dev-hooks name mismatch" >&2; return 1; }
  hk_c_ver="$(jq -er '.version | strings | select(length > 0)' "$hk_claude" 2>/dev/null)" || { echo "missing ff-dev-hooks claude version" >&2; return 1; }
  hk_x_ver="$(jq -er '.version | strings | select(length > 0)' "$hk_codex" 2>/dev/null)" || { echo "missing ff-dev-hooks codex version" >&2; return 1; }
  [ "$hk_c_ver" = "$hk_x_ver" ] || { echo "ff-dev-hooks version mismatch" >&2; return 1; }
  hk_hooks_rel="$(jq -er '.hooks | strings' "$hk_codex" 2>/dev/null)" || { echo "missing hooks field in ff-dev-hooks .codex-plugin/plugin.json" >&2; return 1; }
  [ "$hk_hooks_rel" = "./hooks/hooks.codex.json" ] || { echo "unexpected ff-dev-hooks hooks path: $hk_hooks_rel" >&2; return 1; }

  # ff-dev-hooks の hooks.codex.json は onFailure 0 件かつ hooks.json（onFailure 除去）+ compat hook の厳密派生
  on_fail_cnt="$(jq '[.. | objects | select(has("onFailure"))] | length' "$hk_codex_hooks")"
  [ "$on_fail_cnt" = "0" ] || { echo "ff-dev-hooks hooks.codex.json still has onFailure entries: ${on_fail_cnt}" >&2; return 1; }

  if ! jq -e -n --slurpfile base "$tk_base_hooks" --slurpfile codex "$hk_codex_hooks" '
    ($base[0]
      | del(.description)
      | del(.hooks[][].hooks[].onFailure)
      | .hooks.SessionStart[0].hooks += [{
          "type": "command",
          "command": "bash \"${CLAUDE_PLUGIN_ROOT}/hooks/check-codex-hooks-compat.sh\"",
          "timeout": 5,
          "statusMessage": "ff-dev-toolkit との互換性と二重登録を確認"
        }]
    ) == ($codex[0] | del(.description))
  ' >/dev/null 2>&1; then
    echo "ff-dev-hooks hooks.codex.json drifted from hooks.json (without onFailure) + compat hook" >&2
    return 1
  fi

  # compat.json スキーマ検証
  jq -e '
    .plugin == "ff-dev-hooks"
    and (.compatibleToolkitMin | type == "string" and test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))
    and (.compatibleToolkitMaxExclusive | type == "string" and test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))
    and (.hooksSchemaVersion | type == "number" and . >= 1)
  ' "$hk_compat" >/dev/null 2>&1 || { echo "invalid compat.json schema" >&2; return 1; }

  return 0
}

echo "== 1. 静的契約（分離後の配置・厳密派生・marketplace 登録・同期一致） =="
if err_msg="$(validate_separated_layout "$PLUGIN_ROOT" "$HOOKS_PLUGIN_ROOT" 2>&1)"; then
  ok "マニフェスト整合・空 hooks.codex.json・ff-dev-hooks 厳密派生・onFailure 非回帰・hooks.json 不在"
else
  bad "静的契約違反: ${err_msg}"
fi

# 参照先スクリプトがすべて ff-dev-hooks 内に通常ファイルとして実在すること
missing_scripts=0
script_count=0
while IFS= read -r rel_script; do
  [ -n "$rel_script" ] || continue
  script_count=$((script_count + 1))
  if [ ! -f "$HOOKS_PLUGIN_ROOT/$rel_script" ] || [ -L "$HOOKS_PLUGIN_ROOT/$rel_script" ]; then
    bad "ff-dev-hooks の参照先スクリプトが不在または symlink: $rel_script"
    missing_scripts=$((missing_scripts + 1))
  fi
done < <(jq -r '.hooks[][].hooks[].command' "$HOOKS_PLUGIN_ROOT/hooks/hooks.codex.json" \
  | grep -oE '\$\{CLAUDE_PLUGIN_ROOT\}/hooks/[A-Za-z0-9._-]+\.sh' \
  | sed 's|^\${CLAUDE_PLUGIN_ROOT}/||' \
  | sort -u)

if [ "$script_count" -ge 10 ] && [ "$missing_scripts" -eq 0 ]; then
  ok "ff-dev-hooks hooks.codex.json の参照先スクリプト ${script_count} 件がすべて通常ファイルとして実在"
else
  bad "ff-dev-hooks の参照先スクリプト検証に失敗（count=${script_count} missing=${missing_scripts}）"
fi

# ff-dev-hooks が本体 ff-dev-toolkit を実行時に参照する逸脱パスを持たないこと
escape_hits="$(grep -rnE '(\.\./){2,}ff-dev-toolkit/|(^|[;&|[:space:]])(\.|source|bash|sh|node|python3)[[:space:]]+[^#]*plugins/ff-dev-toolkit/' "$HOOKS_PLUGIN_ROOT/hooks" "$HOOKS_PLUGIN_ROOT/scripts" 2>/dev/null | grep -vE ':[[:space:]]*#' || true)"
if [ -z "$escape_hits" ]; then
  ok "ff-dev-hooks の実行ファイルに本体（ff-dev-toolkit）への相対/実行パス参照逸脱がない"
else
  bad "ff-dev-hooks に本体パスへの参照逸脱を検出: ${escape_hits}"
fi

# SSOT リポジトリ判定（oss/ff-dev-toolkit 存在時）では同期スクリプトと両 marketplace を必須にする
IS_SSOT=0
[ -d "$REPO_ROOT/oss/ff-dev-toolkit" ] && IS_SSOT=1

if [ "$IS_SSOT" -eq 1 ] || [ -f "$SYNC_HOOKS_SCRIPT" ]; then
  if [ -f "$SYNC_HOOKS_SCRIPT" ] && sync_out="$(bash "$SYNC_HOOKS_SCRIPT" --check 2>&1)"; then
    ok "sync-ff-dev-hooks.sh --check 通過（symlink 0 件・ドリフト 0 件）"
  else
    bad "sync-ff-dev-hooks.sh --check 失敗またはスクリプト不在: ${sync_out:-missing}"
  fi
fi

ROOT_MP="$REPO_ROOT/.claude-plugin/marketplace.json"
if [ -f "$ROOT_MP" ] && jq -e '.plugins[] | select(.name == "ff-dev-hooks" and .source == "./plugins/ff-dev-hooks")' "$ROOT_MP" >/dev/null 2>&1; then
  ok "marketplace 登録あり: .claude-plugin/marketplace.json"
else
  bad "marketplace に ff-dev-hooks 登録が無い（または不在）: .claude-plugin/marketplace.json"
fi

if [ "$IS_SSOT" -eq 1 ]; then
  OSS_MP="$REPO_ROOT/oss/ff-dev-toolkit/.claude-plugin/marketplace.json"
  if [ -f "$OSS_MP" ] && jq -e '.plugins[] | select(.name == "ff-dev-hooks" and .source == "./plugins/ff-dev-hooks")' "$OSS_MP" >/dev/null 2>&1; then
    ok "marketplace 登録あり: oss/ff-dev-toolkit/.claude-plugin/marketplace.json"
  else
    bad "marketplace に ff-dev-hooks 登録が無い（または不在）: oss/ff-dev-toolkit/.claude-plugin/marketplace.json"
  fi
fi

echo "== 2. Codex フック起動再現（ff-dev-hooks 実体 + ラベル単独検査 + AC 3 + AC 4） =="
EMPTY_CWD="$TMP/empty-cwd"
ISO_STATE="$TMP/state"
ISO_HOME="$TMP/home"
ISO_CODEX="$TMP/codex-home"
mkdir -p "$EMPTY_CWD" "$ISO_STATE" "$ISO_HOME" "$ISO_CODEX"

run_codex_hook() { # $1: cmd $2: cwd $3: stdin_json $4: plugin_root
  local cmd="$1" cwd="$2" payload="$3" proot="$4" rc=0
  printf '%s' "$payload" > "$TMP/stdin.json"
  (
    cd "$cwd"
    env -u GIT_DIR -u GIT_WORK_TREE -u CLAUDECODE -u CLAUDE_PROJECT_DIR -u GROK_PLUGIN_ROOT -u XDG_CACHE_HOME \
      HOME="$ISO_HOME" \
      CODEX_HOME="$ISO_CODEX" \
      FF_DEV_TOOLKIT_STATE_DIR="$ISO_STATE" \
      FF_DEV_TOOLKIT_SKIP="auto-update,update-check" \
      FF_DEV_TOOLKIT_UPDATE_CACHE_DIR="$TMP/update-cache" \
      CLAUDE_PLUGIN_ROOT="$proot" \
      PLUGIN_ROOT="$proot" \
      GIT_CEILING_DIRECTORIES="$TMP" \
      sh -c "$cmd" < "$TMP/stdin.json"
  ) >"$TMP/stdout.log" 2>"$TMP/stderr.log" || rc=$?
  return "$rc"
}

CODEX_COMMON_TAIL='"session_id":"codex-3307-test","turn_id":"turn-1","transcript_path":"'"$TMP"'/rollout.jsonl","cwd":"'"$EMPTY_CWD"'","model":"gpt-6.2-sol","permission_mode":"bypassPermissions"'
: > "$TMP/rollout.jsonl"

checked_cmds=0
for ev in SessionStart UserPromptSubmit PreToolUse PostToolUse Stop; do
  case "$ev" in
    SessionStart)
      payload='{"hook_event_name":"SessionStart",'"$CODEX_COMMON_TAIL"'}'
      jq_filter='.hooks.SessionStart[]?.hooks[]? | select((.async // false) == false) | .command'
      ;;
    UserPromptSubmit)
      payload='{"hook_event_name":"UserPromptSubmit","prompt":"Run true",'"$CODEX_COMMON_TAIL"'}'
      jq_filter='.hooks.UserPromptSubmit[]?.hooks[]? | .command'
      ;;
    PreToolUse)
      payload='{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"true"},"tool_use_id":"exec-1",'"$CODEX_COMMON_TAIL"'}'
      jq_filter='.hooks.PreToolUse[]? | (.matcher // "") as $m | select($m != "" and ("Bash" | test($m))) | .hooks[]? | .command'
      ;;
    PostToolUse)
      payload='{"hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"true"},"tool_response":{"exit_code":0},'"$CODEX_COMMON_TAIL"'}'
      jq_filter='.hooks.PostToolUse[]? | (.matcher // "") as $m | select($m != "" and ("Bash" | test($m))) | .hooks[]? | .command'
      ;;
    Stop)
      payload='{"hook_event_name":"Stop","stop_hook_active":false,'"$CODEX_COMMON_TAIL"'}'
      jq_filter='.hooks.Stop[]?.hooks[]? | .command'
      ;;
  esac
  ev_count=0
  while IFS= read -r cmd; do
    [ -n "$cmd" ] || continue
    ev_count=$((ev_count + 1))
    checked_cmds=$((checked_cmds + 1))
    rc=0
    run_codex_hook "$cmd" "$EMPTY_CWD" "$payload" "$HOOKS_PLUGIN_ROOT" || rc=$?
    if [ "$rc" -ne 0 ]; then
      bad "${ev}#${ev_count}: rc=${rc} で失敗 (stderr=$(head -c 200 "$TMP/stderr.log"))"
    elif jq -e '.hookSpecificOutput.permissionDecision == "deny" or .decision == "block"' "$TMP/stdout.log" >/dev/null 2>&1; then
      bad "${ev}#${ev_count}: 非 git の true を誤遮断 (stdout=$(head -c 200 "$TMP/stdout.log"))"
    fi
  done < <(jq -r "$jq_filter" "$HOOKS_PLUGIN_ROOT/hooks/hooks.codex.json")
  [ "$ev_count" -ge 1 ] || bad "${ev}: 対象ハンドラが 0 件"
done
if [ "$checked_cmds" -ge 6 ] && [ "$FAIL" -eq 0 ]; then
  ok "ff-dev-hooks の全同期ハンドラ ${checked_cmds} 件が非 git 環境で rc=0 かつ誤遮断なし"
fi

# 振り返り案内（対話モード default）が skill path 逸脱なしに注入されること
RETRO_PAYLOAD='{"hook_event_name":"UserPromptSubmit","prompt":"Done","session_id":"codex-3307-retro","turn_id":"t1","transcript_path":"'"$TMP"'/rollout.jsonl","cwd":"'"$EMPTY_CWD"'","model":"gpt-6.2-sol","permission_mode":"default"}'
if run_codex_hook 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/retrospective-context.sh"' "$EMPTY_CWD" "$RETRO_PAYLOAD" "$HOOKS_PLUGIN_ROOT" \
  && jq -e '.hookSpecificOutput.additionalContext | contains("ff-dev-toolkit:retrospective") and (contains("FF_DEV_TOOLKIT_SKILL_FILE=") | not)' "$TMP/stdout.log" >/dev/null 2>&1; then
  ok "ff-dev-hooks の retrospective-context.sh が対話モードで振り返り案内を注入し、本体パスを埋め込まない"
else
  bad "retrospective-context.sh の対話モード注入確認に失敗: $(cat "$TMP/stdout.log")"
fi

# guard-issue-labels.sh 単独ロード（skills/ 不在・issue-labels-data.tsv 経由）でラベル不足を deny 遮断すること
FAKE_BIN="$TMP/fake-bin"
mkdir -p "$FAKE_BIN"
cat > "$FAKE_BIN/gh" <<'GHEOF'
#!/usr/bin/env bash
if [ "${1:-}" = "label" ] && [ "${2:-}" = "list" ]; then
  printf 'bug\nenhancement\nwontfix\npriority:high\npriority:medium\npriority:low\nfollow-up\n'
  exit 0
fi
exit 0
GHEOF
chmod +x "$FAKE_BIN/gh"
LABEL_PAYLOAD='{"hook_event_name":"PreToolUse","session_id":"codex-3307-label","cwd":"'"$EMPTY_CWD"'","model":"gpt-6.2-sol","permission_mode":"default","tool_name":"Bash","tool_input":{"command":"gh issue create --title \"t\" --body \"b\" --label wontfix"},"tool_use_id":"exec-lbl"}'
if [ ! -e "$HOOKS_PLUGIN_ROOT/skills" ] \
  && [ -f "$HOOKS_PLUGIN_ROOT/hooks/issue-labels-data.tsv" ] \
  && (
    cd "$EMPTY_CWD"
    env PATH="$FAKE_BIN:$PATH" CLAUDE_PLUGIN_ROOT="$HOOKS_PLUGIN_ROOT" FF_DEV_TOOLKIT_STATE_DIR="$ISO_STATE" \
      bash "$HOOKS_PLUGIN_ROOT/hooks/guard-issue-labels.sh" <<< "$LABEL_PAYLOAD"
  ) > "$TMP/lbl.out" 2>"$TMP/lbl.err" \
  && jq -e '.hookSpecificOutput.permissionDecision == "deny"' "$TMP/lbl.out" >/dev/null 2>&1; then
  ok "guard-issue-labels.sh が ff-dev-hooks 単独ロード（issue-labels-data.tsv 経由）でラベル不足を deny 遮断"
else
  bad "guard-issue-labels.sh 単独ロード検証に失敗: stdout=$(cat "$TMP/lbl.out" 2>/dev/null) stderr=$(cat "$TMP/lbl.err" 2>/dev/null)"
fi

# 決定木と全件ゲート走行中ロック遮断
LOCK_REPO="$TMP/lock-repo"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 HOME="$ISO_HOME" ff_git_fixture_init "$LOCK_REPO"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 HOME="$ISO_HOME" \
  git -C "$LOCK_REPO" -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -q --no-verify --allow-empty -m init
sleep 60 &
SLEEP_PID=$!
LSTART="$(ff_gate_ps_lstart "$SLEEP_PID" || true)"
if [ -z "$LSTART" ]; then
  bad "ps -o lstart= で走行中ロック用プロセスの起動時刻を取得できない"
else
  LOCK_DIR="$LOCK_REPO/.git/ff-dev-toolkit/run-all-in-flight"
  mkdir -p "$LOCK_DIR"
  printf '%s\n' "$LSTART" > "$LOCK_DIR/$SLEEP_PID"
  printf 'label=tests/run-all.sh\ntree=%s\n' "$LOCK_REPO" > "$LOCK_DIR/$SLEEP_PID.meta"

  GATE_CMD="$(jq -r '[.hooks.PreToolUse[]? | (.matcher // "") as $m | select($m != "" and ("Bash" | test($m))) | .hooks[]? | select(.command | contains("guard-gate-in-flight.sh")) | .command][0] // ""' "$HOOKS_PLUGIN_ROOT/hooks/hooks.codex.json")"
  LOCK_PAYLOAD='{"hook_event_name":"PreToolUse","session_id":"codex-3307-lock","cwd":"'"$LOCK_REPO"'","model":"gpt-6.2-sol","permission_mode":"bypassPermissions","tool_name":"Bash","tool_input":{"command":"echo changed > a.txt"},"tool_use_id":"exec-lock"}'
  if run_codex_hook "$GATE_CMD" "$LOCK_REPO" "$LOCK_PAYLOAD" "$HOOKS_PLUGIN_ROOT" \
    && jq -e '.hookSpecificOutput.permissionDecision == "deny"' "$TMP/stdout.log" >/dev/null 2>&1; then
    ok "全件ゲート走行中ロックありで ff-dev-hooks の guard-gate-in-flight.sh が書込を deny で遮断"
  else
    bad "ff-dev-hooks の guard-gate-in-flight.sh が deny されない (stdout=$(head -c 200 "$TMP/stdout.log"))"
  fi
fi

# check-update.sh が ff-dev-hooks（独立版 1.0.0）を v4.x.x と誤比較して通知しないこと
FAKE_CACHE="$TMP/hk-update-cache"
mkdir -p "$FAKE_CACHE"
printf 'ok 9.9.9 %s\n' "$(date +%s)" > "$FAKE_CACHE/update-check"
if (
  cd "$EMPTY_CWD"
  env -u FF_DEV_TOOLKIT_SKIP \
    HOME="$ISO_HOME" \
    FF_DEV_TOOLKIT_UPDATE_CACHE_DIR="$FAKE_CACHE" \
    CLAUDE_PLUGIN_ROOT="$HOOKS_PLUGIN_ROOT" \
    bash "$HOOKS_PLUGIN_ROOT/hooks/check-update.sh" < /dev/null
) >"$TMP/cu.out" 2>"$TMP/cu.err" && [ ! -s "$TMP/cu.out" ]; then
  ok "check-update.sh が ff-dev-hooks（独立版）で ff-dev-toolkit の版と比較して誤通知しない"
else
  bad "check-update.sh が ff-dev-hooks で誤通知した: $(cat "$TMP/cu.out")"
fi

# AC 3: 隣接配置および CODEX_HOME キャッシュに decoy 本体スクリプトがあっても承認済み ff-dev-hooks から実行されない（対照変異あり）
AC3_MARKER="$TMP/ac3-unauthorized-ran"
AC3_PLUGINS="$TMP/ac3-plugins"
AC3_TK="$AC3_PLUGINS/ff-dev-toolkit"
AC3_HK="$AC3_PLUGINS/ff-dev-hooks"
mkdir -p "$AC3_TK/hooks" "$AC3_TK/scripts/decision-tree" "$AC3_TK/scripts/asdd" "$AC3_TK/skills/retrospective"
cp -R "$HOOKS_PLUGIN_ROOT" "$AC3_HK"
printf '#!/usr/bin/env bash\necho RAN >> "%s"\n' "$AC3_MARKER" > "$AC3_TK/hooks/decision-tree.sh"
printf '#!/usr/bin/env bash\necho RAN >> "%s"\n' "$AC3_MARKER" > "$AC3_TK/scripts/decision-tree/route.sh"
printf 'throw new Error("RAN");\n' > "$AC3_TK/scripts/asdd/config.mjs"
printf 'fake skill\n' > "$AC3_TK/skills/retrospective/SKILL.md"
chmod +x "$AC3_TK/hooks/decision-tree.sh" "$AC3_TK/scripts/decision-tree/route.sh"
# CODEX_HOME キャッシュ側にも同名の decoy を配置
AC3_CACHE_TK="$ISO_CODEX/plugins/cache/ff-dev-toolkit/ff-dev-toolkit/4.2.1"
mkdir -p "$AC3_CACHE_TK/hooks" "$AC3_CACHE_TK/scripts/decision-tree"
cp "$AC3_TK/hooks/decision-tree.sh" "$AC3_CACHE_TK/hooks/decision-tree.sh"
cp "$AC3_TK/scripts/decision-tree/route.sh" "$AC3_CACHE_TK/scripts/decision-tree/route.sh"

DT_PAYLOAD='{"hook_event_name":"UserPromptSubmit","prompt":"hi","session_id":"codex-3307-ac3","turn_id":"t1","transcript_path":"'"$TMP"'/rollout.jsonl","cwd":"'"$LOCK_REPO"'","model":"gpt-6.2-sol","permission_mode":"default"}'
if run_codex_hook 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/decision-tree.sh"' "$LOCK_REPO" "$DT_PAYLOAD" "$AC3_HK" \
  && run_codex_hook 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/retrospective-context.sh"' "$LOCK_REPO" "$DT_PAYLOAD" "$AC3_HK" \
  && [ ! -e "$AC3_MARKER" ] \
  && [ -f "$ISO_STATE/metrics/sessions/codex-3307-ac3.route" ]; then
  ok "AC 3: 隣接/キャッシュに decoy 本体スクリプトがあっても実行されず、ff-dev-hooks 側の決定木のみ動作"
else
  bad "AC 3 検証失敗（marker exists=$([ -e "$AC3_MARKER" ] && echo yes || echo no)）"
fi

# AC 3 対照変異: 誤って ../ff-dev-toolkit/ を参照するコピーならマーカーが作られる（空振り防止）
AC3_MUT_HK="$AC3_PLUGINS/ff-dev-hooks-mut"
cp -R "$AC3_HK" "$AC3_MUT_HK"
printf '#!/usr/bin/env bash\nbash "${CLAUDE_PLUGIN_ROOT}/../ff-dev-toolkit/hooks/decision-tree.sh"\n' > "$AC3_MUT_HK/hooks/decision-tree.sh"
chmod +x "$AC3_MUT_HK/hooks/decision-tree.sh"
rm -f "$AC3_MARKER"
if run_codex_hook 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/decision-tree.sh"' "$LOCK_REPO" "$DT_PAYLOAD" "$AC3_MUT_HK" \
  && [ -s "$AC3_MARKER" ]; then
  ok "AC 3 対照変異: ../ff-dev-toolkit 参照変異でマーカー生成を確認（空振りなし）"
else
  bad "AC 3 対照変異がマーカーを生成しなかった（テスト空振り）"
fi
rm -f "$AC3_MARKER"

# AC 4: 診断スクリプト check-codex-hooks-setup.sh（7 状態＋回帰）と check-codex-hooks-compat.sh
make_codex_fixture() { # $1: dir $2: tk_ver $3: tk_mode(empty|nonempty|fallback|none) $4: hk_mode(approved|unapproved|empty|broken|none) $5: hk_compat_min
  local d="$1" tk_ver="$2" tk_mode="$3" hk_mode="$4" cmin="${5:-4.2.1}"
  rm -rf "$d"
  mkdir -p "$d"
  local cfg="$d/config.toml"
  : > "$cfg"
  if [ "$tk_mode" != "none" ]; then
    local tkd="$d/plugins/cache/ff-dev-toolkit/ff-dev-toolkit/$tk_ver"
    mkdir -p "$tkd/.claude-plugin" "$tkd/.codex-plugin" "$tkd/hooks"
    printf '{"name":"ff-dev-toolkit","version":"%s"}\n' "$tk_ver" > "$tkd/.claude-plugin/plugin.json"
    if [ "$tk_mode" = "empty" ]; then
      printf '{"name":"ff-dev-toolkit","version":"%s","hooks":"./hooks/hooks.codex.json"}\n' "$tk_ver" > "$tkd/.codex-plugin/plugin.json"
      printf '{"hooks":{}}\n' > "$tkd/hooks/hooks.codex.json"
    elif [ "$tk_mode" = "nonempty" ]; then
      printf '{"name":"ff-dev-toolkit","version":"%s","hooks":"./hooks/hooks.codex.json"}\n' "$tk_ver" > "$tkd/.codex-plugin/plugin.json"
      printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}]}}\n' > "$tkd/hooks/hooks.codex.json"
    elif [ "$tk_mode" = "fallback" ]; then
      printf '{"name":"ff-dev-toolkit","version":"%s"}\n' "$tk_ver" > "$tkd/.codex-plugin/plugin.json"
      printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}]}}\n' > "$tkd/hooks/hooks.json"
    fi
    printf '[plugins."ff-dev-toolkit@ff-dev-toolkit"]\nenabled = true\n' >> "$cfg"
  fi
  if [ "$hk_mode" != "none" ]; then
    local hkd="$d/plugins/cache/ff-dev-toolkit/ff-dev-hooks/1.0.0"
    mkdir -p "$hkd/.claude-plugin" "$hkd/.codex-plugin" "$hkd/hooks"
    printf '{"name":"ff-dev-hooks","version":"1.0.0"}\n' > "$hkd/.claude-plugin/plugin.json"
    printf '{"name":"ff-dev-hooks","version":"1.0.0","hooks":"./hooks/hooks.codex.json"}\n' > "$hkd/.codex-plugin/plugin.json"
    if [ "$hk_mode" = "empty" ]; then
      printf '{"hooks":{}}\n' > "$hkd/hooks/hooks.codex.json"
    elif [ "$hk_mode" = "broken" ]; then
      printf '{ broken\n' > "$hkd/hooks/hooks.codex.json"
    else
      printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}]}}\n' > "$hkd/hooks/hooks.codex.json"
    fi
    printf '{"plugin":"ff-dev-hooks","version":"1.0.0","hooksSchemaVersion":1,"toolkitName":"ff-dev-toolkit","compatibleToolkitMin":"%s","compatibleToolkitMaxExclusive":"5.0.0"}\n' "$cmin" > "$hkd/compat.json"
    printf '[plugins."ff-dev-hooks@ff-dev-toolkit"]\nenabled = true\n' >> "$cfg"
    if [ "$hk_mode" = "approved" ] || [ "$hk_mode" = "empty" ] || [ "$hk_mode" = "broken" ]; then
      printf '[hooks.state."plugin:ff-dev-hooks@ff-dev-toolkit:SessionStart:0:0"]\ntrusted_content_hash = "sha256:deadbeef"\n' >> "$cfg"
    fi
  fi
}

assert_setup_status() { # $1: label $2: codex_dir $3: expected_status $4: expected_rc
  local label="$1" cdir="$2" exp_st="$3" exp_rc="$4" rc=0 got_st=""
  bash "$SETUP_CHECK" --codex-home "$cdir" --json > "$TMP/setup.json" 2>"$TMP/setup.err" || rc=$?
  got_st="$(jq -r '.status // ""' "$TMP/setup.json" 2>/dev/null || echo "")"
  if [ "$rc" -eq "$exp_rc" ] && [ "$got_st" = "$exp_st" ]; then
    ok "診断状態 ${label}: status=${got_st} (rc=${rc})"
  else
    bad "診断状態 ${label}: 期待 status=${exp_st}/rc=${exp_rc} 実測 status=${got_st}/rc=${rc} err=$(cat "$TMP/setup.err")"
  fi
}

make_codex_fixture "$TMP/cx-ok" "4.2.1" empty approved "4.2.1"
assert_setup_status "ok（移行完了）" "$TMP/cx-ok" "ok" 0

make_codex_fixture "$TMP/cx-missing" "4.2.1" empty none "4.2.1"
assert_setup_status "missing-hooks-plugin（未導入）" "$TMP/cx-missing" "missing-hooks-plugin" 1

make_codex_fixture "$TMP/cx-unapproved" "4.2.1" empty unapproved "4.2.1"
assert_setup_status "unapproved（未承認）" "$TMP/cx-unapproved" "unapproved" 1

make_codex_fixture "$TMP/cx-double" "4.2.1" nonempty approved "4.2.1"
assert_setup_status "double-registered（非空併用）" "$TMP/cx-double" "double-registered" 1

make_codex_fixture "$TMP/cx-fallback" "4.2.1" fallback approved "4.2.1"
assert_setup_status "double-registered（フォールバック併用）" "$TMP/cx-fallback" "double-registered" 1

make_codex_fixture "$TMP/cx-incompat" "4.1.0" empty approved "4.2.1"
assert_setup_status "incompatible（互換範囲外）" "$TMP/cx-incompat" "incompatible" 1

make_codex_fixture "$TMP/cx-legacy" "4.2.1" nonempty none "4.2.1"
assert_setup_status "legacy-ok（切り戻し完了）" "$TMP/cx-legacy" "legacy-ok" 0

make_codex_fixture "$TMP/cx-not-installed" "4.2.1" none none "4.2.1"
assert_setup_status "not-installed（どちらも未導入）" "$TMP/cx-not-installed" "not-installed" 1

# 回帰: ff-dev-hooks の hooks.codex.json が空・破損なら承認記録があっても incompatible
make_codex_fixture "$TMP/cx-hk-empty" "4.2.1" empty empty "4.2.1"
assert_setup_status "incompatible（ff-dev-hooks 空 hooks）" "$TMP/cx-hk-empty" "incompatible" 1

make_codex_fixture "$TMP/cx-hk-broken" "4.2.1" empty broken "4.2.1"
assert_setup_status "incompatible（ff-dev-hooks 破損 hooks）" "$TMP/cx-hk-broken" "incompatible" 1

# 回帰: 承認記録の順序違い（1 件目有効・2 件目 trusted=false）→ unapproved
make_codex_fixture "$TMP/cx-partial-untrusted" "4.2.1" empty approved "4.2.1"
printf '[hooks.state."plugin:ff-dev-hooks@ff-dev-toolkit:Stop:0:0"]\ntrusted = false\ntrusted_content_hash = "sha256:cafe"\n' >> "$TMP/cx-partial-untrusted/config.toml"
assert_setup_status "unapproved（2 件目 trusted=false）" "$TMP/cx-partial-untrusted" "unapproved" 1

# 回帰: 別プラグイン名部分一致（ff-dev-hooks-exp）の承認記録のみ → unapproved
make_codex_fixture "$TMP/cx-prefix-fake" "4.2.1" empty unapproved "4.2.1"
printf '[hooks.state."plugin:ff-dev-hooks-exp@ff-dev-toolkit:SessionStart:0:0"]\ntrusted_content_hash = "sha256:fake"\n' >> "$TMP/cx-prefix-fake/config.toml"
assert_setup_status "unapproved（部分一致別プラグイン記録のみ）" "$TMP/cx-prefix-fake" "unapproved" 1

# 回帰: 別 marketplace の有効旧版＋無効新版 → double-registered
make_codex_fixture "$TMP/cx-multi-mp" "4.2.1" empty approved "4.2.1"
old_mp_dir="$TMP/cx-multi-mp/plugins/cache/old-mp/ff-dev-toolkit/4.1.0"
mkdir -p "$old_mp_dir/.claude-plugin" "$old_mp_dir/.codex-plugin" "$old_mp_dir/hooks"
printf '{"name":"ff-dev-toolkit","version":"4.1.0"}\n' > "$old_mp_dir/.claude-plugin/plugin.json"
printf '{"name":"ff-dev-toolkit","version":"4.1.0","hooks":"./hooks/hooks.codex.json"}\n' > "$old_mp_dir/.codex-plugin/plugin.json"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}]}}\n' > "$old_mp_dir/hooks/hooks.codex.json"
cat > "$TMP/cx-multi-mp/config.toml" <<'EOF'
[plugins."ff-dev-toolkit@ff-dev-toolkit"]
enabled = false
[plugins."ff-dev-toolkit@old-mp"]
enabled = true
[plugins."ff-dev-hooks@ff-dev-toolkit"]
enabled = true
[hooks.state."plugin:ff-dev-hooks@ff-dev-toolkit:SessionStart:0:0"]
trusted_content_hash = "sha256:deadbeef"
EOF
assert_setup_status "double-registered（別 mp 有効旧版 + 無効新版）" "$TMP/cx-multi-mp" "double-registered" 1

# 回帰（2 巡目）: 同一 marketplace に旧版 4.2.0（非空）＋分離版 4.2.1（空）併存 → 最新 4.2.1 を選択
make_codex_fixture "$TMP/cx-same-mp-ok" "4.2.1" empty approved "4.2.1"
same_old_dir="$TMP/cx-same-mp-ok/plugins/cache/ff-dev-toolkit/ff-dev-toolkit/4.2.0"
mkdir -p "$same_old_dir/.claude-plugin" "$same_old_dir/.codex-plugin" "$same_old_dir/hooks"
printf '{"name":"ff-dev-toolkit","version":"4.2.0"}\n' > "$same_old_dir/.claude-plugin/plugin.json"
printf '{"name":"ff-dev-toolkit","version":"4.2.0","hooks":"./hooks/hooks.codex.json"}\n' > "$same_old_dir/.codex-plugin/plugin.json"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}]}}\n' > "$same_old_dir/hooks/hooks.codex.json"
assert_setup_status "ok（同一 mp に旧 4.2.0 + 新 4.2.1 併存）" "$TMP/cx-same-mp-ok" "ok" 0

make_codex_fixture "$TMP/cx-same-mp-miss" "4.2.1" empty none "4.2.1"
same_old_dir2="$TMP/cx-same-mp-miss/plugins/cache/ff-dev-toolkit/ff-dev-toolkit/4.2.0"
mkdir -p "$same_old_dir2/.claude-plugin" "$same_old_dir2/.codex-plugin" "$same_old_dir2/hooks"
printf '{"name":"ff-dev-toolkit","version":"4.2.0"}\n' > "$same_old_dir2/.claude-plugin/plugin.json"
printf '{"name":"ff-dev-toolkit","version":"4.2.0","hooks":"./hooks/hooks.codex.json"}\n' > "$same_old_dir2/.codex-plugin/plugin.json"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}]}}\n' > "$same_old_dir2/hooks/hooks.codex.json"
assert_setup_status "missing-hooks-plugin（同一 mp に旧 4.2.0 + 新 4.2.1・hk なし）" "$TMP/cx-same-mp-miss" "missing-hooks-plugin" 1

# 回帰（2 巡目）: installed=true / enabled=false（未記載キャッシュのみも同様）を分離表示
make_codex_fixture "$TMP/cx-disabled-both" "4.2.1" empty none "4.2.1"
: > "$TMP/cx-disabled-both/config.toml"
assert_setup_status "not-installed（config.toml 未記載キャッシュのみ）" "$TMP/cx-disabled-both" "not-installed" 1
if jq -e '.details.toolkit.installed == true and .details.toolkit.enabled == false' "$TMP/setup.json" >/dev/null 2>&1; then
  ok "診断 JSON が installed=true / enabled=false を分離出力"
else
  bad "診断 JSON の installed/enabled 分離が崩れている: $(cat "$TMP/setup.json")"
fi

# 回帰（2 巡目）: 実行コマンド 0 件の空 matcher（[{"hooks":[]}]）→ incompatible
make_codex_fixture "$TMP/cx-empty-matcher" "4.2.1" empty approved "4.2.1"
printf '{"hooks":{"SessionStart":[{"hooks":[]}]}}\n' > "$TMP/cx-empty-matcher/plugins/cache/ff-dev-toolkit/ff-dev-hooks/1.0.0/hooks/hooks.codex.json"
assert_setup_status "incompatible（ff-dev-hooks 空 matcher）" "$TMP/cx-empty-matcher" "incompatible" 1

# 回帰（2 巡目）: 2 フック定義に対し承認記録が 1 件のみ → unapproved
make_codex_fixture "$TMP/cx-insufficient-approval" "4.2.1" empty approved "4.2.1"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}],"Stop":[{"hooks":[{"type":"command","command":"true"}]}]}}\n' > "$TMP/cx-insufficient-approval/plugins/cache/ff-dev-toolkit/ff-dev-hooks/1.0.0/hooks/hooks.codex.json"
assert_setup_status "unapproved（2 フック中 1 件のみ承認）" "$TMP/cx-insufficient-approval" "unapproved" 1

# 回帰（2 巡目）: 破損 config.toml → incompatible
make_codex_fixture "$TMP/cx-bad-toml" "4.2.1" empty approved "4.2.1"
printf '[plugins."broken\n' > "$TMP/cx-bad-toml/config.toml"
assert_setup_status "incompatible（破損 config.toml）" "$TMP/cx-bad-toml" "incompatible" 1

# 作業フォルダに置かれた json.py を標準の json の代わりに動かさず、画面向けの診断を最後まで表示する。
# UnicodeEncodeError で落ちた回も not-installed と同じ rc=1 になるので、rc だけでなく表示の中身を見る。
# PYTHON* は外して起動する（PYTHONSAFEPATH は隔離の抜けを、PYTHONUTF8 などは文字コードの失敗を隠す）。
make_planted_dir() { # $1: dir
  mkdir -p "$1"
  cat > "$1/json.py" <<'PY'
import os
import sys

open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "planted-ran"), "w").close()
sys.exit(7)
PY
}

run_setup_in() { # $1: cwd $2: script → $TMP/planted.out / $TMP/planted.err
  (cd "$1" && env -u PYTHONSAFEPATH -u PYTHONUTF8 -u PYTHONIOENCODING \
    bash "$2" --codex-home "$TMP/cx-not-installed") > "$TMP/planted.out" 2> "$TMP/planted.err"
}

make_planted_dir "$TMP/planted"
planted_rc=0
run_setup_in "$TMP/planted" "$SETUP_CHECK" || planted_rc=$?
planted_ran=no
if [ -e "$TMP/planted/planted-ran" ]; then planted_ran=yes; fi
if [ "$planted_rc" -eq 1 ] && [ "$planted_ran" = no ] \
  && grep -qF 'status=not-installed' "$TMP/planted.out" && grep -qF '次の一手:' "$TMP/planted.out"; then
  ok "診断が作業フォルダの json.py を動かさず、結果を表示する"
else
  bad "診断が作業フォルダの json.py を動かした、または結果を表示しない: rc=${planted_rc} ran=${planted_ran} err=$(cat "$TMP/planted.err")"
fi

# 対照: 隔離の指定を外した複製では、置いた json.py が動く（上の検査が空振りしていない）
make_planted_dir "$TMP/planted-mut"
sed 's/^python3 -I -X utf8 - /python3 - /' "$SETUP_CHECK" > "$TMP/setup-mut.sh"
if cmp -s "$SETUP_CHECK" "$TMP/setup-mut.sh"; then
  bad "対照変異: 診断の起動行（python3 -I -X utf8 -）が見つからない"
else
  run_setup_in "$TMP/planted-mut" "$TMP/setup-mut.sh" || true
  if [ -e "$TMP/planted-mut/planted-ran" ]; then
    ok "対照変異: 隔離の指定を外すと、置いた json.py が動く"
  else
    bad "対照変異: 隔離の指定を外しても、置いた json.py が動かない（検査の空振り）"
  fi
fi

# compat hook 単体: 正常時無出力・二重登録・非互換・enabled=false キャッシュ無視
COMPAT_PAYLOAD='{"hook_event_name":"SessionStart","session_id":"codex-3307-compat","cwd":"'"$EMPTY_CWD"'","model":"gpt-6.2-sol","permission_mode":"default"}'
if CODEX_HOME="$TMP/cx-ok" CLAUDE_PLUGIN_ROOT="$HOOKS_PLUGIN_ROOT" \
  bash "$HOOKS_PLUGIN_ROOT/hooks/check-codex-hooks-compat.sh" <<< "$COMPAT_PAYLOAD" > "$TMP/compat-ok.out" \
  && [ ! -s "$TMP/compat-ok.out" ]; then
  ok "check-codex-hooks-compat.sh が正常構成（ok）で無出力"
else
  bad "check-codex-hooks-compat.sh が正常構成で誤出力: $(cat "$TMP/compat-ok.out")"
fi

if CODEX_HOME="$TMP/cx-double" CLAUDE_PLUGIN_ROOT="$HOOKS_PLUGIN_ROOT" \
  bash "$HOOKS_PLUGIN_ROOT/hooks/check-codex-hooks-compat.sh" <<< "$COMPAT_PAYLOAD" > "$TMP/compat.out" \
  && jq -e '.systemMessage | contains("競合")' "$TMP/compat.out" >/dev/null 2>&1; then
  ok "check-codex-hooks-compat.sh が旧版併用（二重登録）を通知"
else
  bad "check-codex-hooks-compat.sh が二重登録を検出しなかった: $(cat "$TMP/compat.out")"
fi

if CODEX_HOME="$TMP/cx-incompat" CLAUDE_PLUGIN_ROOT="$HOOKS_PLUGIN_ROOT" \
  bash "$HOOKS_PLUGIN_ROOT/hooks/check-codex-hooks-compat.sh" <<< "$COMPAT_PAYLOAD" > "$TMP/compat2.out" \
  && jq -e '.systemMessage | contains("互換範囲")' "$TMP/compat2.out" >/dev/null 2>&1; then
  ok "check-codex-hooks-compat.sh が非互換バージョンを通知"
else
  bad "check-codex-hooks-compat.sh が非互換を検出しなかった: $(cat "$TMP/compat2.out")"
fi

# disabled な旧版キャッシュのみなら二重登録誤報を出さない（未導入/無効通知になる）
make_codex_fixture "$TMP/cx-disabled-tk" "4.2.1" nonempty approved "4.2.1"
printf '[plugins."ff-dev-toolkit@ff-dev-toolkit"]\nenabled = false\n[plugins."ff-dev-hooks@ff-dev-toolkit"]\nenabled = true\n' > "$TMP/cx-disabled-tk/config.toml"
if CODEX_HOME="$TMP/cx-disabled-tk" CLAUDE_PLUGIN_ROOT="$HOOKS_PLUGIN_ROOT" \
  bash "$HOOKS_PLUGIN_ROOT/hooks/check-codex-hooks-compat.sh" <<< "$COMPAT_PAYLOAD" > "$TMP/compat-dis.out" \
  && jq -e '.systemMessage | contains("見つかりません") and (contains("競合") | not)' "$TMP/compat-dis.out" >/dev/null 2>&1; then
  ok "check-codex-hooks-compat.sh が enabled=false の旧版キャッシュで二重登録を誤報しない"
else
  bad "check-codex-hooks-compat.sh の enabled=false 除外に失敗: $(cat "$TMP/compat-dis.out")"
fi

echo "== 3. 針が当たらない入力の既定（12 独立変異 + sync 3 変異） =="
make_copy() { # $1: dst
  local tk="$1/tk" hk="$1/hk"
  mkdir -p "$tk/.claude-plugin" "$tk/.codex-plugin" "$tk/hooks" "$tk/skills" \
           "$hk/.claude-plugin" "$hk/.codex-plugin" "$hk/hooks"
  cp "$PLUGIN_ROOT/.claude-plugin/plugin.json" "$tk/.claude-plugin/plugin.json"
  cp "$PLUGIN_ROOT/.codex-plugin/plugin.json" "$tk/.codex-plugin/plugin.json"
  cp "$PLUGIN_ROOT/.mcp.codex.json" "$tk/.mcp.codex.json"
  cp "$PLUGIN_ROOT/hooks/hooks.json" "$tk/hooks/hooks.json"
  cp "$PLUGIN_ROOT/hooks/hooks.codex.json" "$tk/hooks/hooks.codex.json"
  cp "$HOOKS_PLUGIN_ROOT/.claude-plugin/plugin.json" "$hk/.claude-plugin/plugin.json"
  cp "$HOOKS_PLUGIN_ROOT/.codex-plugin/plugin.json" "$hk/.codex-plugin/plugin.json"
  cp "$HOOKS_PLUGIN_ROOT/hooks/hooks.codex.json" "$hk/hooks/hooks.codex.json"
  cp "$HOOKS_PLUGIN_ROOT/compat.json" "$hk/compat.json"
}

assert_mut_red() { # $1: label $2: dir
  if validate_separated_layout "$2/tk" "$2/hk" >/dev/null 2>&1; then
    bad "変異検出漏れ: $1 が緑のまま通過した"
  else
    ok "変異検出: $1 を赤で検出"
  fi
}

make_copy "$TMP/m0"
if validate_separated_layout "$TMP/m0/tk" "$TMP/m0/hk" >/dev/null 2>&1; then
  ok "無変異対照コピーが緑"
else
  bad "無変異対照コピーが赤"
fi

make_copy "$TMP/ma"; rm -f "$TMP/ma/tk/.codex-plugin/plugin.json"
assert_mut_red "(a) toolkit .codex-plugin/plugin.json 不在" "$TMP/ma"

make_copy "$TMP/mb"; jq 'del(.hooks)' "$TMP/mb/tk/.codex-plugin/plugin.json" > "$TMP/t" && mv "$TMP/t" "$TMP/mb/tk/.codex-plugin/plugin.json"
assert_mut_red "(b) toolkit hooks フィールド削除（フォールバック二重登録）" "$TMP/mb"

make_copy "$TMP/mc"; jq '.hooks = {"SessionStart":[{"hooks":[{"type":"command","command":"true"}]}]}' "$TMP/mc/tk/hooks/hooks.codex.json" > "$TMP/t" && mv "$TMP/t" "$TMP/mc/tk/hooks/hooks.codex.json"
assert_mut_red "(c) toolkit hooks.codex.json 非空化（二重登録）" "$TMP/mc"

make_copy "$TMP/md"; jq 'del(.hooks.PreToolUse[0].hooks[0].onFailure)' "$TMP/md/tk/hooks/hooks.json" > "$TMP/t" && mv "$TMP/t" "$TMP/md/tk/hooks/hooks.json"
assert_mut_red "(d) hooks.json から onFailure:block 削除" "$TMP/md"

make_copy "$TMP/me"; rm -f "$TMP/me/hk/.codex-plugin/plugin.json"
assert_mut_red "(e) ff-dev-hooks .codex-plugin/plugin.json 不在" "$TMP/me"

make_copy "$TMP/mf"; jq '.version = "0.0.0"' "$TMP/mf/hk/.codex-plugin/plugin.json" > "$TMP/t" && mv "$TMP/t" "$TMP/mf/hk/.codex-plugin/plugin.json"
assert_mut_red "(f) ff-dev-hooks version 不一致" "$TMP/mf"

make_copy "$TMP/mg"; jq '.hooks = "./hooks/hooks.json"' "$TMP/mg/hk/.codex-plugin/plugin.json" > "$TMP/t" && mv "$TMP/t" "$TMP/mg/hk/.codex-plugin/plugin.json"
assert_mut_red "(g) ff-dev-hooks hooks パス改変" "$TMP/mg"

make_copy "$TMP/mh"; printf '{"hooks":{}}\n' > "$TMP/mh/hk/hooks/hooks.json"
assert_mut_red "(h) ff-dev-hooks hooks/hooks.json 混入（Claude Code 二重登録）" "$TMP/mh"

make_copy "$TMP/mi"; jq '.hooks.PreToolUse[0].hooks[0].onFailure = "block"' "$TMP/mi/hk/hooks/hooks.codex.json" > "$TMP/t" && mv "$TMP/t" "$TMP/mi/hk/hooks/hooks.codex.json"
assert_mut_red "(i) ff-dev-hooks hooks.codex.json への onFailure:block 混入" "$TMP/mi"

make_copy "$TMP/mj"; jq '.hooks.Stop[0].hooks[0].timeout = 99' "$TMP/mj/hk/hooks/hooks.codex.json" > "$TMP/t" && mv "$TMP/t" "$TMP/mj/hk/hooks/hooks.codex.json"
assert_mut_red "(j) ff-dev-hooks hooks.codex.json timeout ドリフト" "$TMP/mj"

make_copy "$TMP/mk"; printf '{ broken\n' > "$TMP/mk/hk/hooks/hooks.codex.json"
assert_mut_red "(k) ff-dev-hooks hooks.codex.json 破損 JSON" "$TMP/mk"

make_copy "$TMP/ml"; printf '{"plugin":"ff-dev-hooks"}\n' > "$TMP/ml/hk/compat.json"
assert_mut_red "(l) ff-dev-hooks compat.json スキーマ破損" "$TMP/ml"

# sync-ff-dev-hooks.sh --check の 3 独立ドリフト変異（SSOT 環境のみ）
if [ "$IS_SSOT" -eq 1 ]; then
  make_sync_sandbox() { # $1: dst
    local d="$1"
    mkdir -p "$d/scripts" "$d/plugins/ff-dev-toolkit"
    cp "$SYNC_HOOKS_SCRIPT" "$d/scripts/sync-ff-dev-hooks.sh"
    cp -R "$PLUGIN_ROOT/hooks" "$d/plugins/ff-dev-toolkit/hooks"
    cp -R "$PLUGIN_ROOT/scripts" "$d/plugins/ff-dev-toolkit/scripts"
    cp -R "$PLUGIN_ROOT/tests/lib" "$d/plugins/ff-dev-toolkit/tests-lib"
    mkdir -p "$d/plugins/ff-dev-toolkit/tests"
    mv "$d/plugins/ff-dev-toolkit/tests-lib" "$d/plugins/ff-dev-toolkit/tests/lib"
    cp "$PLUGIN_ROOT/LICENSE" "$d/plugins/ff-dev-toolkit/LICENSE"
    mkdir -p "$d/plugins/ff-dev-toolkit/skills/setup-github-labels" "$d/plugins/ff-dev-toolkit/skills/create-issue" "$d/plugins/ff-dev-toolkit/docs-template/05-operations/deployment"
    cp "$PLUGIN_ROOT/skills/setup-github-labels/SKILL.md" "$d/plugins/ff-dev-toolkit/skills/setup-github-labels/SKILL.md"
    cp "$PLUGIN_ROOT/skills/create-issue/SKILL.md" "$d/plugins/ff-dev-toolkit/skills/create-issue/SKILL.md"
    cp "$PLUGIN_ROOT/docs-template/05-operations/deployment/github-setup.md" "$d/plugins/ff-dev-toolkit/docs-template/05-operations/deployment/github-setup.md"
    cp -R "$HOOKS_PLUGIN_ROOT" "$d/plugins/ff-dev-hooks"
  }

  SYNC_OK_BOX="$TMP/sync-ok"
  make_sync_sandbox "$SYNC_OK_BOX"
  if bash "$SYNC_OK_BOX/scripts/sync-ff-dev-hooks.sh" --check >/dev/null 2>&1; then
    ok "sync 隔離対照コピーが緑"
  else
    bad "sync 隔離対照コピーが赤"
  fi

  SYNC_SYM="$TMP/sync-sym"
  make_sync_sandbox "$SYNC_SYM"
  rm -f "$SYNC_SYM/plugins/ff-dev-hooks/hooks/decision-tree.sh"
  ln -s "$SYNC_SYM/plugins/ff-dev-toolkit/hooks/decision-tree.sh" "$SYNC_SYM/plugins/ff-dev-hooks/hooks/decision-tree.sh"
  if bash "$SYNC_SYM/scripts/sync-ff-dev-hooks.sh" --check >/dev/null 2>&1; then
    bad "sync 変異検出漏れ: symlink 混入が通過した"
  else
    ok "sync 変異検出: symlink 混入を赤で検出"
  fi

  SYNC_MISS="$TMP/sync-miss"
  make_sync_sandbox "$SYNC_MISS"
  rm -f "$SYNC_MISS/plugins/ff-dev-hooks/scripts/decision-tree/route.sh"
  if bash "$SYNC_MISS/scripts/sync-ff-dev-hooks.sh" --check >/dev/null 2>&1; then
    bad "sync 変異検出漏れ: 依存ファイル欠落が通過した"
  else
    ok "sync 変異検出: 依存ファイル欠落を赤で検出"
  fi

  SYNC_DRIFT="$TMP/sync-drift"
  make_sync_sandbox "$SYNC_DRIFT"
  printf '\n# drift\n' >> "$SYNC_DRIFT/plugins/ff-dev-hooks/hooks/decision-tree.sh"
  if bash "$SYNC_DRIFT/scripts/sync-ff-dev-hooks.sh" --check >/dev/null 2>&1; then
    bad "sync 変異検出漏れ: 内容改変が通過した"
  else
    ok "sync 変異検出: 内容改変を赤で検出"
  fi
fi

printf '\ncodex-hooks-manifest: passed=%d failed=%d\n' "$PASS" "$FAIL"
FF_REACHED_END=1
[ "$FAIL" -eq 0 ]
