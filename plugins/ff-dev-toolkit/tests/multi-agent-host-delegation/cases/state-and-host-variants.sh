# shellcheck shell=bash
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# shellcheck disable=SC2034,SC2154

echo "-- (26) codex-cli / grok-cli / antigravity-cli ホストの委譲（Issue \`#2118\` / \`#2785\`） --"
for LANE in codex-cli grok-cli antigravity-cli; do
  LOD="$TMP/od-${LANE}"
  run_ma "host-${LANE}" --task review --cli "$LANE" --perspective code-review --base develop \
    --delegate-to-host="$LANE" --output-dir "$LOD"
  if [ "$RUN_RC" -eq 3 ] && grep -qF "cli=${LANE}" "$RUN_OUT" \
     && [ -s "$(handoff_field "$RUN_OUT" prompt-file code-review "$LANE")" ]; then
    ok "--delegate-to-host=${LANE} は ${LANE} レーンを handoff する（rc=3）"
  else
    bad "--delegate-to-host=${LANE} が handoff しない: rc=${RUN_RC} / $(tail -3 "$RUN_ERR" | tr '\n' ' ')"
  fi
  # ID からの解決は Claude Code の transcript 配置にしか無い。他ホストの案内は transcript のパスのまま（Issue `#3293`）
  if grep -qF -- '--extract-subagent-response <transcript.jsonl> --output-file <output-file>' "$RUN_ERR" \
     && ! grep -qF -- '--agent-id' "$RUN_ERR"; then
    ok "--delegate-to-host=${LANE} の取り出し案内は transcript のパスを示し、--agent-id を示さない"
  else
    bad "--delegate-to-host=${LANE} の取り出し案内が transcript のパスでない: $(grep -F -- '--extract-subagent-response' "$RUN_ERR" | tr '\n' ' ')"
  fi
  if [ "$LANE" = "antigravity-cli" ]; then
    run_ma "guard-${LANE}" --task review --cli "$LANE" --perspective code-review --base develop \
      --output-dir "$LOD" --resume
    if [ "$RUN_RC" -eq 1 ] && grep -qF -- '--delegate-to-host=antigravity-cli' "$RUN_ERR"; then
      ok "未回収の antigravity-cli handoff が残るとき --delegate-to-host=antigravity-cli を案内して中断する"
    else
      bad "未回収の antigravity-cli handoff 保護・復旧案内が不足: rc=${RUN_RC}"
    fi
  fi
done
# 自ホスト専用レーン（Issue `#2810`）の拒否は CLI を起動する経路だけに掛かる。委譲（--delegate-dir）は
# agy を起動しないので、他ホストの印（CLAUDECODE=1）が立っていても従来どおり handoff する
RUN_MA_ENV=(CLAUDECODE=1)
run_ma host-agy-foreign --task review --cli antigravity-cli --perspective code-review --base develop \
  --delegate-to-host=antigravity-cli --output-dir "$TMP/od-agy-foreign"
RUN_MA_ENV=()
if [ "$RUN_RC" -eq 3 ] && grep -qF "cli=antigravity-cli" "$RUN_OUT" && ! grep -qF '自ホスト専用のレーンです' "$RUN_ERR"; then
  ok "他ホストの印（CLAUDECODE=1）があっても --delegate-to-host=antigravity-cli は handoff する（rc=3。拒否しない）"
else
  bad "CLAUDECODE=1 の下で antigravity-cli の委譲が handoff しない: rc=${RUN_RC} / $(tail -3 "$RUN_ERR" | tr '\n' ' ')"
fi
run_ma host-bad --task review --cli codex-cli --perspective code-review --base develop \
  --delegate-to-host=copilot-cli
if [ "$RUN_RC" -eq 1 ] && [ ! -s "$RUN_OUT" ]; then
  ok "ホストのレーンでない値（copilot-cli）は exit 1 で拒否する"
else
  bad "--delegate-to-host=copilot-cli を拒否しない: rc=${RUN_RC}"
fi

XOD="$TMP/od-xlane"
# shellcheck disable=SC2086 # BASE_ARGS は語分割して渡す固定の引数列
run_ma xlane1 $BASE_ARGS --delegate-to-host --output-dir "$XOD"
XRC1=$RUN_RC
# shellcheck disable=SC2086 # 同上
run_ma xlane2 $BASE_ARGS --delegate-to-host=codex-cli --output-dir "$XOD" --resume
if [ "$XRC1" -eq 3 ] && [ "$RUN_RC" -eq 1 ] && grep -qF 'unfinished host delegation exists for: claude-code/' "$RUN_ERR"; then
  ok "別レーンの委譲で再実行しても、未回収の claude-code handoff を消さずに中断する"
else
  bad "別レーンの委譲が未回収の handoff を守らない: rc1=${XRC1} rc2=${RUN_RC}"
fi

GROKFAIL="$TMP/grokfail-bin"
mkdir -p "$GROKFAIL"
printf '#!/usr/bin/env bash\ncat >/dev/null 2>&1\necho "preamble only"\nexit 1\n' > "$GROKFAIL/grok"
chmod +x "$GROKFAIL/grok"
for GA in 1 ""; do
  GRC=0
  run_isolated PATH="$GROKFAIL:$STUB_PATH" HOME="$TMP/home" GROK_AGENT="$GA" \
    bash "$MULTI_AGENT" --task review --cli grok-cli --perspective code-review --base develop \
    --output-dir "$TMP/od-grokfail-${GA:-none}" > "$TMP/out.grokfail" 2> "$TMP/err.grokfail" || GRC=$?
  if [ -n "$GA" ]; then
    if [ "$GRC" -ne 0 ] && grep -qF -- '--cli grok-cli --perspective code-review --delegate-to-host=grok-cli --resume' "$TMP/err.grokfail"; then
      ok "grok ホスト（GROK_AGENT あり）で grok-cli が落ちると --delegate-to-host=grok-cli の手順を案内する"
    else
      bad "grok ホストで grok-cli が落ちても委譲の案内が出ない: rc=${GRC}"
    fi
  elif grep -qF -- '--delegate-to-host=grok-cli' "$TMP/err.grokfail"; then
    bad "grok ホストでない実行に grok-cli 委譲を案内した（委譲先のセッションが無い）"
  else
    ok "GROK_AGENT が無い実行では grok-cli 委譲を案内しない"
  fi
done

AGYFAIL="$TMP/agyfail-bin"
mkdir -p "$AGYFAIL"
printf '#!/usr/bin/env bash\ncat >/dev/null 2>&1\necho "preamble only"\nexit 1\n' > "$AGYFAIL/agy"
chmod +x "$AGYFAIL/agy"
for AA in 1 ""; do
  ARC=0
  run_isolated -u ANTIGRAVITY_AGENT PATH="$AGYFAIL:$STUB_PATH" HOME="$TMP/home" ${AA:+ANTIGRAVITY_AGENT="$AA"} \
    bash "$MULTI_AGENT" --task review --cli antigravity-cli --perspective code-review --base develop \
    --output-dir "$TMP/od-agyfail-${AA:-none}" > "$TMP/out.agyfail" 2> "$TMP/err.agyfail" || ARC=$?
  if [ -n "$AA" ]; then
    if [ "$ARC" -ne 0 ] && grep -qF -- '--cli antigravity-cli --perspective code-review --delegate-to-host=antigravity-cli --resume' "$TMP/err.agyfail"; then
      ok "Antigravity ホスト（ANTIGRAVITY_AGENT=1）で antigravity-cli が落ちると --delegate-to-host=antigravity-cli の手順を案内する"
    else
      bad "Antigravity ホストで antigravity-cli が落ちても委譲の案内が出ない: rc=${ARC}"
    fi
  elif grep -qF -- '--delegate-to-host=antigravity-cli' "$TMP/err.agyfail"; then
    bad "Antigravity ホストでない実行に antigravity-cli 委譲を案内した（委譲先のセッションが無い）"
  else
    ok "ANTIGRAVITY_AGENT が無い実行では antigravity-cli 委譲を案内しない"
  fi
done

echo "-- (27) description / wrapper route の付け忘れは書換え前に止まり、元 argv 1 回で回復 --"
RECOVERY_DESC="日本語の受入条件
\"引用\" と 'single' と \$literal を保持"
RECOVERY_OUT="$TMP/recovery-results"
RECOVERY_ARGS=(--route full --base develop --delegate-to-host --description "$RECOVERY_DESC"
  --output-dir "$RECOVERY_OUT" --sequential)
MA_ENTRY="$PLUGIN_ROOT/scripts/multi-review.sh"
run_ma recovery-initial "${RECOVERY_ARGS[@]}"
RECOVERY_HANDOFF="$RUN_OUT"
if [ "$RUN_RC" -eq 3 ] && [ "$(grep -c '^--- task ---$' "$RUN_OUT")" -eq 4 ]; then
  ok "前提: 実体 multi-review.sh --route full が主4観点を委譲する"
else bad "wrapper full の初回委譲に到達しない（rc=${RUN_RC}）"; fi
for recovery_persp in $(sed -n 's/^perspective=//p' "$RECOVERY_HANDOFF"); do
  printf -- '- Critical: 0\n- verdict: none\n- RECOVERY_ORIGINAL\n' \
    > "$(handoff_field "$RECOVERY_HANDOFF" output-file "$recovery_persp")"
done
RECOVERY_SUB="$RECOVERY_OUT/codex-cli/comprehensive-review.md"
RECOVERY_SUB_HASH="$(git hash-object "$RECOVERY_SUB")"
tree_hashes "$RECOVERY_OUT" > "$TMP/recovery-before.hashes"
RECOVERY_CODEX="$(codex_launch_count)"; RECOVERY_CLAUDE="$(claude_launch_count)"
run_ma recovery-description-omitted --route full --base develop --delegate-to-host \
  --output-dir "$RECOVERY_OUT" --sequential --resume
tree_hashes "$RECOVERY_OUT" > "$TMP/recovery-after-description.hashes"
if [ "$RUN_RC" -ne 0 ] && grep -qF -- '--resume input differs from the initial host delegation at the same HEAD.' "$RUN_ERR" \
   && cmp -s "$TMP/recovery-before.hashes" "$TMP/recovery-after-description.hashes" \
   && [ "$(codex_launch_count)" = "$RECOVERY_CODEX" ] && [ "$(claude_launch_count)" = "$RECOVERY_CLAUDE" ]; then
  ok "description 落ちは応答/request/prompt/report/cacheを不変のまま拒否し、CLI追加起動0"
else bad "description 落ちが成果物を変えた、CLIを起動した、または照合へ到達しない"; fi
if grep -qF 'Repeat the initial command (including --route and --description)' "$RUN_ERR" \
   && grep -qF -- '--route' "$RUN_ERR" && grep -qF full "$RUN_ERR" \
   && grep -qF '日本語の受入条件' "$RUN_ERR" && grep -qF '"引用"' "$RUN_ERR" \
   && grep -qF 'single' "$RUN_ERR" && grep -qF '$literal を保持' "$RUN_ERR"; then
  ok "拒否は初回 route と改行・引用・日本語を含む description をコマンドで示す"
else bad "拒否の初回コマンド表示から route または description が落ちた"; fi
run_ma recovery-route-omitted --base develop --delegate-to-host --description "$RECOVERY_DESC" \
  --output-dir "$RECOVERY_OUT" --sequential --resume
tree_hashes "$RECOVERY_OUT" > "$TMP/recovery-after-route.hashes"
if [ "$RUN_RC" -ne 0 ] && grep -qF -- '--resume input differs from the initial host delegation at the same HEAD.' "$RUN_ERR" \
   && cmp -s "$TMP/recovery-before.hashes" "$TMP/recovery-after-route.hashes" \
   && [ "$(codex_launch_count)" = "$RECOVERY_CODEX" ] && [ "$(claude_launch_count)" = "$RECOVERY_CLAUDE" ]; then
  ok "wrapper route 落ちも全成果物不変・CLI追加起動0で拒否する"
else bad "wrapper route 落ちが成果物を変えた、CLIを起動した、または照合へ到達しない"; fi
run_ma recovery-original-once "${RECOVERY_ARGS[@]}" --resume
if [ "$RUN_RC" -eq 0 ] && [ "$(grep -c 'RECOVERY_ORIGINAL' "$RECOVERY_OUT/integrated-report.md")" -eq 4 ] \
   && [ "$(codex_launch_count)" = "$RECOVERY_CODEX" ] \
   && [ "$(git hash-object "$RECOVERY_SUB")" = "$RECOVERY_SUB_HASH" ]; then
  ok "元 argv の次1回で4観点を採用し、副CLIの結果・起動数を保つ"
else bad "元 argv 1回で回復しない、または完了済み副CLIを壊す（rc=${RUN_RC}）"; fi
unset MA_ENTRY

echo "-- (28) metadata の legacy / 欠落 / 壊れ / 重複 / symlink は証跡を守る --"

load_state_test_functions() {
  # The output module supplies delegation_request_field. Keep its adapter
  # EXIT trap from replacing this suite's fixture cleanup.
  local _FF_TIMEOUT_REASON_EXIT_TRAP=1
  # shellcheck source=../../scripts/lib/adapter-common-output.sh
  . "$PLUGIN_ROOT/scripts/lib/adapter-common-output.sh"
  # shellcheck source=../../scripts/lib/multi-agent-prepare.sh
  . "$PLUGIN_ROOT/scripts/lib/multi-agent-prepare.sh"
  # shellcheck source=../../scripts/lib/multi-agent-delegation-state.sh
  . "$PLUGIN_ROOT/scripts/lib/multi-agent-delegation-state.sh"
  declare -F load_delegation_state delegation_request_field is_safe_token >/dev/null
}

read_test_delegation_state() {
  local OUTPUT_DIR ALL_CLIS='claude-code codex-cli'
  local EXECUTION_PLAN=$'claude-code:code-review\ncodex-cli:code-review'
  local FULL_EXECUTION_PLAN="$EXECUTION_PLAN"
  OUTPUT_DIR="$(cd "$1" && pwd -P)" || return 2
  load_delegation_state
}

load_state_test_functions
for state_mode in same-head new-head; do
STATE_SOURCE="$TMP/state-${state_mode}-source-results"
STATE_DESC="state integrity original description"
run_ma state-source --task review --mode cross-model --perspective code-review --base develop \
  --cli claude-code --cli codex-cli --delegate-to-host --description "$STATE_DESC" --output-dir "$STATE_SOURCE"
if [ "$RUN_RC" -ne 3 ]; then bad "${state_mode}: metadata比較の初回handoffに到達しない"; continue; fi
STATE_RESPONSE_REL="${RESPONSE_FILE#"$(cd "$STATE_SOURCE" && pwd -P)"/}"
printf -- '- Critical: 0\n- verdict: none\n- STATE_EVIDENCE\n' > "$RESPONSE_FILE"
if read_test_delegation_state "$STATE_SOURCE" > /dev/null 2>"$TMP/state-positive.err"; then
  ok "${state_mode}: 保存直後の委譲状態を判定関数が受理する"
else
  cat "$TMP/state-positive.err" >&2
  bad "${state_mode}: 正対照の委譲状態を判定関数が拒否した"
fi
if [ "$state_mode" = new-head ]; then git commit --allow-empty -qm "metadata new HEAD"; fi
for state_case in legacy orphan-state missing-metadata missing-manifest missing-invocation broken duplicate nul symlink request-duplicate request-nul valid-head valid-generation generation-hash missing-generation-hash; do
  STATE_ARGV_MODES="original"
  case "$state_case" in valid-head|valid-generation|generation-hash|missing-generation-hash) STATE_ARGV_MODES="original omitted-description" ;; esac
  for state_argv in $STATE_ARGV_MODES; do
  STATE_OUT="$TMP/state-${state_case}-results"
  # request内の絶対pathを保つため、コピーを同じ場所へ戻してから壊す。
  cp -R "$STATE_SOURCE" "$STATE_OUT"
  STATE_BACKUP="$TMP/state-backup-${state_case}"
  mv "$STATE_SOURCE" "$STATE_BACKUP"
  mv "$STATE_OUT" "$STATE_SOURCE"
  case "$state_case" in
    legacy)
      mkdir -p "$STATE_SOURCE/claude-code/.delegated"
      printf 'prompt-digest=legacy\n' > "$STATE_SOURCE/claude-code/.delegated/code-review.request"
      rm -rf "$STATE_SOURCE/.delegation-state" ;;
    orphan-state) rm -rf "$STATE_SOURCE/.delegation-state" ;;
    missing-generation-hash)
      sed '/^generation-hash=/d' "$STATE_SOURCE/.delegation-state/metadata" > "$TMP/state-metadata-new"
      mv "$TMP/state-metadata-new" "$STATE_SOURCE/.delegation-state/metadata" ;;
    missing-*) rm -f "$STATE_SOURCE/.delegation-state/${state_case#missing-}" ;;
    valid-head)
      STATE_OTHER_HEAD="$(git rev-parse develop)"
      sed "s/^head=.*/head=${STATE_OTHER_HEAD}/" "$STATE_SOURCE/.delegation-state/metadata" > "$TMP/state-metadata-new"
      mv "$TMP/state-metadata-new" "$STATE_SOURCE/.delegation-state/metadata" ;;
    valid-generation)
      sed 's/^generation=.*/generation=g-1-2-3/' "$STATE_SOURCE/.delegation-state/metadata" > "$TMP/state-metadata-new"
      mv "$TMP/state-metadata-new" "$STATE_SOURCE/.delegation-state/metadata" ;;
    generation-hash)
      STATE_OTHER_HASH="$(printf 'different generation\n' | git hash-object --stdin)"
      sed "s/^generation-hash=.*/generation-hash=${STATE_OTHER_HASH}/" "$STATE_SOURCE/.delegation-state/metadata" > "$TMP/state-metadata-new"
      mv "$TMP/state-metadata-new" "$STATE_SOURCE/.delegation-state/metadata" ;;
    broken) printf 'this is not metadata\n' > "$STATE_SOURCE/.delegation-state/metadata" ;;
    duplicate) cat "$STATE_SOURCE/.delegation-state/metadata" > "$TMP/metadata-copy"
      cat "$TMP/metadata-copy" >> "$STATE_SOURCE/.delegation-state/metadata" ;;
    nul) printf '\000' >> "$STATE_SOURCE/.delegation-state/metadata" ;;
    request-duplicate) printf 'cli=claude-code\n' >> "$STATE_SOURCE/${STATE_RESPONSE_REL%.response.md}.request" ;;
    request-nul) printf '\000' >> "$STATE_SOURCE/${STATE_RESPONSE_REL%.response.md}.request" ;;
    symlink) mv "$STATE_SOURCE/.delegation-state/metadata" "$TMP/metadata-link-target"
      ln -s "$TMP/metadata-link-target" "$STATE_SOURCE/.delegation-state/metadata" ;;
  esac
  tree_hashes "$STATE_SOURCE" > "$TMP/state-${state_case}-before.hashes"
  STATE_CODEX="$(codex_launch_count)"; STATE_CLAUDE="$(claude_launch_count)"
  STATE_REPLAY_ARGS=(--task review --mode cross-model --perspective code-review --base develop
    --cli claude-code --cli codex-cli --delegate-to-host --output-dir "$STATE_SOURCE" --resume)
  [ "$state_argv" != original ] || STATE_REPLAY_ARGS+=(--description "$STATE_DESC")
  case "$state_case/$state_argv" in
    broken/original|valid-generation/omitted-description)
      # Exercise the CLI wiring, early return and no extra CLI dispatch with
      # and without the original description on both HEAD shapes.
      run_ma "state-${state_case}-${state_argv}" "${STATE_REPLAY_ARGS[@]}"
      ;;
    *)
      RUN_ERR="$TMP/state-function.err"
      RUN_RC=0
      read_test_delegation_state "$STATE_SOURCE" > /dev/null 2>"$RUN_ERR" || RUN_RC=$?
      ;;
  esac
  tree_hashes "$STATE_SOURCE" > "$TMP/state-${state_case}-after.hashes"
  if [ "$RUN_RC" -ne 0 ] && grep -qF 'cannot safely resume the saved host delegation:' "$RUN_ERR" \
     && cmp -s "$TMP/state-${state_case}-before.hashes" "$TMP/state-${state_case}-after.hashes" \
     && [ "$(codex_launch_count)" = "$STATE_CODEX" ] && [ "$(claude_launch_count)" = "$STATE_CLAUDE" ] \
     && grep -qF STATE_EVIDENCE "$STATE_SOURCE/$STATE_RESPONSE_REL"; then
    ok "${state_mode}/${state_case}/${state_argv}: metadata拒否・全証跡不変・CLI追加起動0"
  else bad "${state_mode}/${state_case}/${state_argv}: metadataがfail closedでない、または証跡を変えた（rc=${RUN_RC}）"; fi
  rm -rf "$STATE_SOURCE"
  mv "$STATE_BACKUP" "$STATE_SOURCE"
  done
done
done

echo "-- (29) state の無い plan 外 CLI の symlink は辿らず、対象レーンを続行する --"
UNPLANNED_OUT="$TMP/unplanned-symlink-results"
UNPLANNED_TARGET="$TMP/unplanned-external"
mkdir -p "$UNPLANNED_OUT" "$UNPLANNED_TARGET"
# Plant the unplanned link only after genuine empty-root initialization; old
# nonempty unmarked output is intentionally no longer adopted (Issue `#2429`).
( . "$PLUGIN_ROOT/scripts/lib/multi-agent-boundary.sh"; ff_review_output_prepare "$REPO" "$UNPLANNED_OUT" true review ) >/dev/null
printf 'UNPLANNED_EXTERNAL_EVIDENCE\n' > "$UNPLANNED_TARGET/code-review.md"
ln -s "$UNPLANNED_TARGET" "$UNPLANNED_OUT/claude-code"
UNPLANNED_HASH="$(git hash-object "$UNPLANNED_TARGET/code-review.md")"
UNPLANNED_CODEX="$(codex_launch_count)"; UNPLANNED_CLAUDE="$(claude_launch_count)"
run_ma unplanned-symlink --task review --mode cross-model --perspective code-review --base develop \
  --cli codex-cli --output-dir "$UNPLANNED_OUT"
if [ "$RUN_RC" -eq 0 ] && [ -f "$UNPLANNED_OUT/codex-cli/code-review.md" ] \
   && grep -qF '<!-- Status: complete -->' "$UNPLANNED_OUT/codex-cli/code-review.md" \
   && [ "$(codex_launch_count)" -eq $((UNPLANNED_CODEX + 1)) ] \
   && [ "$(claude_launch_count)" = "$UNPLANNED_CLAUDE" ] \
   && [ -L "$UNPLANNED_OUT/claude-code" ] \
   && [ "$(readlink "$UNPLANNED_OUT/claude-code")" = "$UNPLANNED_TARGET" ] \
   && [ "$(git hash-object "$UNPLANNED_TARGET/code-review.md")" = "$UNPLANNED_HASH" ]; then
  ok "無関係な unplanned symlink と外部証跡を保ち、codex-only plan が完走する"
else bad "無関係な unplanned symlink を拒否・追随した、または対象レーンが完走しない（rc=${RUN_RC}）"; fi

echo "-- (30) plan から外れた保存済み委譲レーンの symlink を見落とさない --"
SAVED_OUT="$TMP/saved-lane-results"
run_ma saved-lane-initial --task review --mode cross-model --perspective code-review --base develop \
  --cli claude-code --delegate-to-host --output-dir "$SAVED_OUT"
SAVED_RESPONSE="$RESPONSE_FILE"
printf -- '- verdict: none\n- SAVED_LANE_EVIDENCE\n' > "$SAVED_RESPONSE"
SAVED_EXTERNAL="$TMP/saved-lane-external"
mv "$SAVED_OUT/claude-code" "$SAVED_EXTERNAL"
ln -s "$SAVED_EXTERNAL" "$SAVED_OUT/claude-code"
tree_hashes "$SAVED_OUT" > "$TMP/saved-lane-before.hashes"
tree_hashes "$SAVED_EXTERNAL" > "$TMP/saved-external-before.hashes"
SAVED_CODEX="$(codex_launch_count)"; SAVED_CLAUDE="$(claude_launch_count)"
run_ma saved-lane-removed --task review --mode cross-model --perspective code-review --base develop \
  --cli codex-cli --output-dir "$SAVED_OUT" --resume
tree_hashes "$SAVED_OUT" > "$TMP/saved-lane-after.hashes"
tree_hashes "$SAVED_EXTERNAL" > "$TMP/saved-external-after.hashes"
if [ "$RUN_RC" -ne 0 ] && grep -qF 'cannot safely resume the saved host delegation:' "$RUN_ERR" \
   && grep -qF '/claude-code' "$RUN_ERR" \
   && cmp -s "$TMP/saved-lane-before.hashes" "$TMP/saved-lane-after.hashes" \
   && cmp -s "$TMP/saved-external-before.hashes" "$TMP/saved-external-after.hashes" \
   && [ "$(codex_launch_count)" = "$SAVED_CODEX" ] && [ "$(claude_launch_count)" = "$SAVED_CLAUDE" ] \
   && grep -qF SAVED_LANE_EVIDENCE "$SAVED_RESPONSE"; then
  ok "保存 manifest の委譲laneは現plan外でも拒否し、未回収handoff・応答・cacheを保つ"
else bad "保存 manifest の委譲laneをplan外として見落とし、証跡を変えた（rc=${RUN_RC}）"; fi

echo "-- (31) state 保存後・dispatch 前の中断は同じ世代で再開できる --"
STATE_ONLY_OUT="$TMP/state-only-results"
STATE_ONLY_ARGS=(--task review --mode cross-model --perspective code-review --base develop
  --cli claude-code --cli codex-cli --delegate-to-host --description "state-only original"
  --output-dir "$STATE_ONLY_OUT" --sequential)
run_ma state-only-initial "${STATE_ONLY_ARGS[@]}"
STATE_ONLY_GENERATION="$(sed -n 's/^generation=//p' "$STATE_ONLY_OUT/.delegation-state/metadata")"
STATE_ONLY_IDENTITY="$(sed -n 's/^identity=//p' "$STATE_ONLY_OUT/.delegation-state/metadata")"
# state publish は dispatch より先。捕捉済み fixed diff は残し、dispatch の生成物だけを除く。
rm -rf "$STATE_ONLY_OUT/claude-code" "$STATE_ONLY_OUT/codex-cli" "$STATE_ONLY_OUT/.resume-cache"
rm -f "$STATE_ONLY_OUT/integrated-report.md"
STATE_ONLY_CODEX="$(codex_launch_count)"; STATE_ONLY_CLAUDE="$(claude_launch_count)"
run_ma state-only-resume "${STATE_ONLY_ARGS[@]}" --resume
if [ "$RUN_RC" -eq 3 ] && [ -n "$STATE_ONLY_GENERATION" ] \
   && [ "$(sed -n 's/^generation=//p' "$STATE_ONLY_OUT/.delegation-state/metadata")" = "$STATE_ONLY_GENERATION" ] \
   && [ "$(sed -n 's/^identity=//p' "$STATE_ONLY_OUT/.delegation-state/metadata")" = "$STATE_ONLY_IDENTITY" ] \
   && [ "$RESPONSE_FILE" = "${PROMPT_FILE%.prompt.md}.response.md" ] && [ -s "$PROMPT_FILE" ] \
   && [ "$(codex_launch_count)" -eq $((STATE_ONLY_CODEX + 1)) ] \
   && [ "$(claude_launch_count)" = "$STATE_ONLY_CLAUDE" ] \
   && ! grep -qF 'cannot safely resume the saved host delegation:' "$RUN_ERR"; then
  ok "正常なstate-onlyは同じgeneration/identityでhandoffを再作成する"
else bad "正常なstate-onlyを破損扱いした、または別世代へ移した（rc=${RUN_RC}）"; fi
printf -- '- verdict: none\n- STATE_ONLY_ADOPTED\n' > "$RESPONSE_FILE"
STATE_ONLY_SUB_HASH="$(git hash-object "$STATE_ONLY_OUT/codex-cli/code-review.md")"
STATE_ONLY_CODEX="$(codex_launch_count)"
run_ma state-only-adopt "${STATE_ONLY_ARGS[@]}" --resume
if [ "$RUN_RC" -eq 0 ] && grep -qF STATE_ONLY_ADOPTED "$STATE_ONLY_OUT/claude-code/code-review.md" \
   && [ "$(codex_launch_count)" = "$STATE_ONLY_CODEX" ] \
   && [ "$(git hash-object "$STATE_ONLY_OUT/codex-cli/code-review.md")" = "$STATE_ONLY_SUB_HASH" ]; then
  ok "state-only再開後の応答は次1回で採用し、副CLIの結果を保つ"
else bad "state-only再開後の応答が次1回で採用されない（rc=${RUN_RC}）"; fi

echo "-- base advance adopts the same delegation when the diff hash is unchanged --"
BASE_ADV_OLD="$(git -C "$REPO" rev-parse develop)"
BASE_ADV_HEAD="$(git -C "$REPO" rev-parse HEAD)"
BASE_ADV_BRANCH="$(git -C "$REPO" branch --show-current)"
BASE_ADV_REMOTE="$(git -C "$REPO" rev-parse refs/remotes/origin/develop 2>/dev/null || true)"
BASE_ADV_OUT="$TMP/base-advance-results"
BASE_ADV_ARGS=(--task review --mode cross-model --perspective code-review --base develop
  --cli claude-code --cli codex-cli --delegate-to-host --description "base-advance original"
  --output-dir "$BASE_ADV_OUT" --sequential)
run_ma base-adv-initial "${BASE_ADV_ARGS[@]}"
if [ "$RUN_RC" -eq 3 ] && [ -n "${RESPONSE_FILE:-}" ]; then
  ok "base 前進の初期委譲は応答待ちで止まる"
  printf '%s\n' '- Critical: 0' '- Important: 0' '- verdict: none' '- BASE_ADV_ADOPTED' > "$RESPONSE_FILE"
else
  bad "base 前進の初期委譲が応答待ちにならない（rc=${RUN_RC}）"
fi
BASE_ADV_CODEX="$(codex_launch_count)"
run_ma base-adv-adopt "${BASE_ADV_ARGS[@]}" --resume
if [ "$RUN_RC" -eq 0 ] && [ "$(codex_launch_count)" = "$BASE_ADV_CODEX" ] \
   && ! grep -qF 'ERROR: --resume input differs' "$RUN_ERR" \
   && grep -qF BASE_ADV_ADOPTED "$BASE_ADV_OUT/claude-code/code-review.md"; then
  ok "未回収の resume は委譲応答を採用し、完了済みの副 CLI を再起動しない"
else
  bad "未回収の resume が委譲応答を採用しない（rc=${RUN_RC} codex=$(codex_launch_count)/${BASE_ADV_CODEX}）"
fi

echo "-- recorded OID spelling adopts a still-pending delegation --"
BASE_SPELL_OUT="$TMP/base-spelling-results"
BASE_SPELL_ARGS=(--task review --mode cross-model --perspective code-review --base develop
  --cli claude-code --cli codex-cli --delegate-to-host --description "base-spelling original"
  --output-dir "$BASE_SPELL_OUT" --sequential)
run_ma base-spell-initial "${BASE_SPELL_ARGS[@]}"
if [ "$RUN_RC" -eq 3 ] && [ -n "${RESPONSE_FILE:-}" ]; then
  printf '%s\n' '- Critical: 0' '- Important: 0' '- verdict: none' '- BASE_SPELL_ADOPTED' > "$RESPONSE_FILE"
fi
BASE_SPELL_CODEX="$(codex_launch_count)"
run_ma base-spell-resume --task review --mode cross-model --perspective code-review --base "$BASE_ADV_OLD" \
  --cli claude-code --cli codex-cli --delegate-to-host --description "base-spelling original" \
  --output-dir "$BASE_SPELL_OUT" --sequential --resume
if [ "$RUN_RC" -eq 0 ] && [ "$(codex_launch_count)" = "$BASE_SPELL_CODEX" ] \
   && ! grep -qF 'ERROR: --resume input differs' "$RUN_ERR" \
   && grep -qF BASE_SPELL_ADOPTED "$BASE_SPELL_OUT/claude-code/code-review.md"; then
  ok "記録した OID を --base に渡しても未回収の委譲結果を採用する"
else
  bad "記録した OID の --base が base-ref の二重拒否になった（rc=${RUN_RC}）"
fi

echo "-- ancestor base adopts a still-pending delegation when the diff hash is unchanged --"
BASE_ANC_OUT="$TMP/base-ancestor-results"
BASE_ANC_ARGS=(--task review --mode cross-model --perspective code-review --base develop
  --cli claude-code --cli codex-cli --delegate-to-host --description "base-ancestor original"
  --output-dir "$BASE_ANC_OUT" --sequential)
run_ma base-anc-initial "${BASE_ANC_ARGS[@]}"
if [ "$RUN_RC" -eq 3 ] && [ -n "${RESPONSE_FILE:-}" ]; then
  printf '%s\n' '- Critical: 0' '- Important: 0' '- verdict: none' '- BASE_ANC_ADOPTED' > "$RESPONSE_FILE"
fi
BASE_ANC_CODEX="$(codex_launch_count)"
git -C "$REPO" switch -q develop
printf 'side\n' > "$REPO/side-base.txt"
git -C "$REPO" add side-base.txt
git -C "$REPO" commit -qm "side base"
git -C "$REPO" switch -q "$BASE_ADV_BRANCH"
run_ma base-anc-resume "${BASE_ANC_ARGS[@]}" --resume
if [ "$RUN_RC" -eq 0 ] && [ "$(git -C "$REPO" rev-parse HEAD)" = "$BASE_ADV_HEAD" ] \
   && [ "$(codex_launch_count)" = "$BASE_ANC_CODEX" ] \
   && ! grep -qF 'ERROR: --resume input differs' "$RUN_ERR" \
   && grep -qF BASE_ANC_ADOPTED "$BASE_ANC_OUT/claude-code/code-review.md"; then
  ok "祖先 base で diff hash が同じ resume は同じ世代を採用し、副 CLI を再起動しない"
else
  bad "祖先 base の resume が同じ世代を採用しない（rc=${RUN_RC} codex=$(codex_launch_count)/${BASE_ANC_CODEX}）"
fi
git -C "$REPO" branch -f develop "$BASE_ADV_OLD"

echo "-- non-ancestor base with the same fixed diff names the recorded OID --"
BASE_REJ_OUT="$TMP/base-reject-results"
BASE_REJ_ARGS=(--task review --mode cross-model --perspective code-review --base develop
  --cli claude-code --cli codex-cli --delegate-to-host --description "base-reject original"
  --output-dir "$BASE_REJ_OUT" --sequential)
run_ma base-rej-initial "${BASE_REJ_ARGS[@]}"
BASE_REJ_TREE="$(git -C "$REPO" rev-parse "${BASE_ADV_OLD}^{tree}")"
BASE_REJ_ROOT="$(git -C "$REPO" commit-tree "$BASE_REJ_TREE" -m 'not an ancestor')"
BASE_REJ_MANIFEST="$BASE_REJ_OUT/.delegation-state/manifest"
BASE_REJ_META="$BASE_REJ_OUT/.delegation-state/metadata"
awk -v new="$BASE_REJ_ROOT" '
  index($0, "base-oid=") == 1 { print "base-oid=" new; next }
  { print }
' "$BASE_REJ_MANIFEST" > "$BASE_REJ_MANIFEST.new"
mv "$BASE_REJ_MANIFEST.new" "$BASE_REJ_MANIFEST"
BASE_REJ_ID="$(git hash-object --no-filters "$BASE_REJ_MANIFEST")"
awk -v id="$BASE_REJ_ID" 'index($0, "identity=") == 1 { print "identity=" id; next } { print }' \
  "$BASE_REJ_META" > "$BASE_REJ_META.new"
mv "$BASE_REJ_META.new" "$BASE_REJ_META"
run_ma base-rej-resume "${BASE_REJ_ARGS[@]}" --resume
if [ "$RUN_RC" -ne 0 ] && grep -qF 'ERROR: --resume input differs' "$RUN_ERR" \
   && grep -qF "Recorded base OID: ${BASE_REJ_ROOT}" "$RUN_ERR" \
   && grep -qF 'Keep the original --base spelling.' "$RUN_ERR" \
   && grep -qF 'Do not rewrite refs/remotes/origin/develop.' "$RUN_ERR" \
   && grep -qF 'Passing --base <recorded OID> is not a second base-ref rejection when the diff hash is unchanged.' "$RUN_ERR" \
   && grep -qF 'If the diff hash changed, or the recorded OID is not an ancestor' "$RUN_ERR"; then
  ok "祖先でない base は記録 OID と二重拒否しない手順を出して拒否する"
else
  bad "祖先でない base の拒否案内が足りない（rc=${RUN_RC}）"
fi
BASE_REJ_NOW="$(git -C "$REPO" rev-parse develop)"
BASE_REJ_REMOTE="$(git -C "$REPO" rev-parse refs/remotes/origin/develop 2>/dev/null || true)"
if [ "$BASE_REJ_NOW" = "$BASE_ADV_OLD" ] && [ "$BASE_REJ_REMOTE" = "$BASE_ADV_REMOTE" ]; then
  ok "resume の拒否は develop と refs/remotes/origin/develop を書き換えない"
else
  bad "resume の拒否が develop または remote-tracking ref を変えた"
fi

echo "-- changed diff still rejects a base move --"
BASE_DIFF_OUT="$TMP/base-diff-results"
BASE_DIFF_ARGS=(--task review --mode cross-model --perspective code-review --base develop
  --cli claude-code --cli codex-cli --delegate-to-host --description "base-diff original"
  --output-dir "$BASE_DIFF_OUT" --sequential)
run_ma base-diff-initial "${BASE_DIFF_ARGS[@]}"
if [ "$RUN_RC" -eq 3 ] && [ -n "${RESPONSE_FILE:-}" ]; then
  printf '%s\n' '- Critical: 0' '- Important: 0' '- verdict: none' > "$RESPONSE_FILE"
fi
BASE_DIFF_ROOT="$(git -C "$REPO" commit-tree "$BASE_REJ_TREE" -m 'different history')"
git -C "$REPO" branch -f develop "$BASE_DIFF_ROOT"
run_ma base-diff-reject "${BASE_DIFF_ARGS[@]}" --resume
if [ "$RUN_RC" -ne 0 ] && grep -qF 'ERROR: --resume input differs' "$RUN_ERR" \
   && grep -qF "Recorded base OID: ${BASE_ADV_OLD}" "$RUN_ERR" \
   && grep -qF 'Do not rewrite refs/remotes/origin/develop.' "$RUN_ERR" \
   && ! grep -qF 'Keep the original --base spelling.' "$RUN_ERR"; then
  ok "diff が変わる base 移動は resume を拒否する"
else
  bad "diff が変わる base 移動を resume が採用した（rc=${RUN_RC}）"
fi
git -C "$REPO" branch -f develop "$BASE_ADV_OLD"
git -C "$REPO" switch -q "$BASE_ADV_BRANCH"

echo "-- ancestor base whose diff hash changed rejects resume --"
printf 'extra\n' > "$REPO/shrink-extra.txt"
git -C "$REPO" add shrink-extra.txt
git -C "$REPO" commit -qm "shrink the remaining diff"
BASE_SHRINK_OUT="$TMP/base-shrink-results"
BASE_SHRINK_ARGS=(--task review --mode cross-model --perspective code-review --base develop
  --cli claude-code --cli codex-cli --delegate-to-host --description "base-shrink original"
  --output-dir "$BASE_SHRINK_OUT" --sequential)
run_ma base-shrink-initial "${BASE_SHRINK_ARGS[@]}"
if [ "$RUN_RC" -eq 3 ] && [ -n "${RESPONSE_FILE:-}" ]; then
  printf '%s\n' '- Critical: 0' '- Important: 0' '- verdict: none' '- BASE_SHRINK_PENDING' > "$RESPONSE_FILE"
fi
git -C "$REPO" branch -f develop "$BASE_ADV_HEAD"
run_ma base-shrink-resume "${BASE_SHRINK_ARGS[@]}" --resume
if [ "$RUN_RC" -ne 0 ] && grep -qF 'ERROR: --resume input differs' "$RUN_ERR" \
   && grep -qF "Recorded base OID: ${BASE_ADV_OLD}" "$RUN_ERR" \
   && grep -qF 'Do not rewrite refs/remotes/origin/develop.' "$RUN_ERR" \
   && ! grep -qF 'Keep the original --base spelling.' "$RUN_ERR"; then
  ok "祖先で diff hash が変わる base 前進は resume を採用しない"
else
  bad "祖先で diff hash が変わる resume を採用した（rc=${RUN_RC}）"
fi
git -C "$REPO" reset -q --hard "$BASE_ADV_HEAD"
git -C "$REPO" branch -f develop "$BASE_ADV_OLD"
git -C "$REPO" switch -q "$BASE_ADV_BRANCH"

# suite-cases-end: state-and-host-variants.sh
