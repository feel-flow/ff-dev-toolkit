# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する

# git が無い回は、ケースの実行を飛ばしてファイルの構成だけ照合する。
if [ "$_c55_recovery_ready" -eq 0 ]; then
  return 0
fi
# 55-L: 待機明け（GATE_DID_WAIT=1）の clean 再確認と新 HEAD の記録更新（ALLOW_DIRTY なし）
_c55_sync_ok="$_c55_fx/l1-synced"
rm -f "$_c55_sync_ok"
: > "$_c55_fake_ps"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    printf '# dirty during wait\n' >> "$_c55_fx/repo/tests/ok-probe/verify.sh"
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
_dg_git -C "$_c55_fx/repo" checkout -- tests/ok-probe/verify.sh >/dev/null 2>&1 || true
expect_rc 1 "55-L: 待機中に作業ツリーが汚れると終了せず rc=1 で止まる"
expect_has '待機中に作業ツリーが変更された' "55-L: 待機中の作業ツリー変更を検出して診断する"
expect_lacks 'FIXTURE-C55-OK' "55-L: 汚れた場合は suite を実行しない"
[ -e "$_c55_sync_ok" ] && ok "55-L(dirty): 待機ログ出力後に dirty 注入・解除が同期実行された" || bad "55-L(dirty): 同期が成立しなかった"
rm -f "$_c55_sync_ok"

# 55-L2: 待機中に未追跡の計画書（.claude/plans/<名>.md）だけが追加された場合は計画書 2 択を出す
_c55_sync_ok="$_c55_fx/l2p-synced"
rm -f "$_c55_sync_ok" "$_c55_rec"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    mkdir -p "$_c55_fx/repo/.claude/plans"
    printf '# plan added during wait\n' > "$_c55_fx/repo/.claude/plans/wait plan.md"
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
rm -rf "$_c55_fx/repo/.claude"
expect_rc 1 "55-L2: 待機中に未追跡の計画書だけが追加されると rc=1 で止まる"
expect_has '\.claude/plans/wait plan\.md' "55-L2: 待機中に追加された空白入り計画書ファイル名を名指しする"
expect_has '別の作業の計画書なら触れずに.*--gate-record' "55-L2: 待機明け dirty 再評価でも計画書 2 択を出す"
expect_lacks '変更をコミットしてから再実行してください' "55-L2: 計画書のみ時は従来の単文案内へ落とさない"
expect_lacks 'FIXTURE-C55-OK' "55-L2: 待機中計画書追加時は suite を実行しない"
[ -e "$_c55_sync_ok" ] && ok "55-L2(plans): 待機ログ出力後に計画書注入・解除が同期実行された" || bad "55-L2(plans): 同期が成立しなかった"
rm -f "$_c55_sync_ok"

# 55-L3: 待機中に計画書と外ファイルが混在追加された場合は従来案内のみ（2 択を出さない）
_c55_sync_ok="$_c55_fx/l3m-synced"
rm -f "$_c55_sync_ok" "$_c55_rec"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    mkdir -p "$_c55_fx/repo/.claude/plans"
    printf '# plan added during wait\n' > "$_c55_fx/repo/.claude/plans/wait-plan.md"
    printf 'outside\n' > "$_c55_fx/repo/wait-outside.txt"
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
rm -rf "$_c55_fx/repo/.claude" "$_c55_fx/repo/wait-outside.txt"
expect_rc 1 "55-L3: 待機中に計画書と外ファイルが混在追加されると rc=1 で止まる"
expect_has '変更をコミットしてから再実行してください' "55-L3: 混在時は従来どおりの単文案内を出す"
expect_lacks '別の作業の計画書なら触れずに' "55-L3: 混在時は計画書 2 択を出さない"
[ -e "$_c55_sync_ok" ] && ok "55-L3(mixed): 待機ログ出力後に混在注入・解除が同期実行された" || bad "55-L3(mixed): 同期が成立しなかった"
rm -f "$_c55_sync_ok"

# 55-L4: 起動時から置いてある除外対象（FF_GATE_RECORD_IGNORE_UNTRACKED。Issue `#3211`）だけの木は、
# 待機明けの再確認でも止めない（起動ガードと同じく記録器の述語で外す）
_c55_sync_ok="$_c55_fx/l4i-synced"
rm -f "$_c55_sync_ok" "$_c55_rec"
mkdir -p "$_c55_fx/repo/marks"
: > "$_c55_fx/repo/marks/logo.png"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**' \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
expect_rc 0 "55-L4: 除外対象だけの木は待機明けも止めずに rc=0"
expect_lacks '待機中に作業ツリーが変更された' "55-L4: 起動時からある除外対象を待機中の変更と言わない"
expect_has 'FIXTURE-C55-OK' "55-L4: 待機明けに suite を実行する"
[ -e "$_c55_sync_ok" ] && ok "55-L4(ignore): 待機ログ出力後に解除が同期実行された" || bad "55-L4(ignore): 同期が成立しなかった"
rm -f "$_c55_sync_ok"

# 55-L5: 除外指定があっても、待機中に増えた一致しない未追跡ファイルでは止め、残りだけを名指す
_c55_sync_ok="$_c55_fx/l5i-synced"
rm -f "$_c55_sync_ok" "$_c55_rec"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    printf 'outside\n' > "$_c55_fx/repo/wait-outside.txt"
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**' \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
rm -rf "$_c55_fx/repo/marks" "$_c55_fx/repo/wait-outside.txt"
expect_rc 1 "55-L5: 除外指定があっても待機中に増えた一致しない未追跡ファイルでは rc=1 で止まる"
expect_has '待機中に作業ツリーが変更された' "55-L5: 待機中の変更として診断する"
expect_has '^    ?? wait-outside\.txt$' "55-L5: 待機中に増えた一致しない未追跡ファイルを名指しする"
expect_lacks '?? marks/' "55-L5: 除外対象を汚れの一覧へ戻さない"
expect_lacks 'FIXTURE-C55-OK' "55-L5: suite を実行しない"
[ -e "$_c55_sync_ok" ] && ok "55-L5(ignore): 待機ログ出力後に注入・解除が同期実行された" || bad "55-L5(ignore): 同期が成立しなかった"
rm -f "$_c55_sync_ok"

# 55-L6: 除外指定がある回の待機明けの計画書だけの案内は、記録器が返した残りで判定する（状態を
# 読み直すと、外した計画書が停止理由の一覧へ戻る。codex-cli の 2 巡目レビューの再現）
_c55_sync_ok="$_c55_fx/l6i-synced"
rm -f "$_c55_sync_ok" "$_c55_rec"
mkdir -p "$_c55_fx/repo/.claude/plans"
printf '# keep\n' > "$_c55_fx/repo/.claude/plans/keep.md"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    printf '# plan added during wait\n' > "$_c55_fx/repo/.claude/plans/wait-plan.md"
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_GATE_RECORD_IGNORE_UNTRACKED='.claude/plans/keep.md' \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
rm -rf "$_c55_fx/repo/.claude"
expect_rc 1 "55-L6: 外した計画書のほかに待機中に計画書が増えれば rc=1 で止まる"
expect_has '^    ?? \.claude/plans/wait-plan\.md$' "55-L6: 待機中に増えた計画書を名指しする"
expect_lacks '^    ?? \.claude/plans/keep\.md$' "55-L6: 外した計画書を停止理由の一覧へ戻さない"
expect_has '別の作業の計画書なら触れずに' "55-L6: 残りが計画書だけなら計画書の 2 択を出す"
expect_lacks 'FIXTURE-C55-OK' "55-L6: suite を実行しない"
[ -e "$_c55_sync_ok" ] && ok "55-L6(ignore): 待機ログ出力後に注入・解除が同期実行された" || bad "55-L6(ignore): 同期が成立しなかった"
rm -f "$_c55_sync_ok"

rm -f "$_c55_rec"
_c55_sync_ok="$_c55_fx/l2-synced"
rm -f "$_c55_sync_ok"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_newhead_f="$_c55_fx/newhead.txt"
rm -f "$_c55_newhead_f"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    printf 'added\n' > "$_c55_fx/repo/wait-head-advance.txt"
    git -C "$_c55_fx/repo" add wait-head-advance.txt
    _dg_git -C "$_c55_fx/repo" commit -qm "advance head during wait"
    git -C "$_c55_fx/repo" rev-parse HEAD > "$_c55_newhead_f"
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
expect_rc 0 "55-L: 待機中にコミットが進んだクリーンな再開で rc=0"
[ -e "$_c55_sync_ok" ] && ok "55-L(advance): 待機ログ出力後に HEAD 前進・解除が同期実行された" || bad "55-L(advance): 同期が成立しなかった"
rm -f "$_c55_sync_ok"
if [ -s "$_c55_newhead_f" ] && [ -s "$_c55_rec" ] && grep -qF "COMMIT=$(cat "$_c55_newhead_f")" "$_c55_rec"; then
  ok "55-L: gate-record に待機明けの最新 HEAD を記録した"
else
  bad "55-L: gate-record が待機前 HEAD のまま、または記録なし（$(cat "$_c55_rec" 2>/dev/null || true) / new=$(cat "$_c55_newhead_f" 2>/dev/null || true)）"
fi

# 55-N: 非待機モードでも public-layout / release 並走を検出して rc=2 で止まる
printf '4194301|1|bash /x/public-layout/verify.sh\n' > "$_c55_fake_ps"
_c55_run bash "$_c55_runner"
: > "$_c55_fake_ps"
expect_rc 2 "55-N: 非待機モードで別ツリー public-layout 検出時は rc=2"
expect_has '4194301:/x/public-layout/verify\.sh' "55-N: 非待機で public-layout を名指し"

sleep 15 &
_c55_rel_nw=$!
_c55_bg_pids="$_c55_rel_nw"
mkdir -p "$_c55_gdir/ff-release-in-flight"
{
  printf 'token=nw\npid=%s\nhost=%s\nstarted=%s\nversion=1.2.3\n' \
    "$_c55_rel_nw" "$(hostname 2>/dev/null || echo unknown)" "$(date +%s)"
  printf 'lstart=%s\n' "$(ff_gate_ps_lstart "$_c55_rel_nw")"
} > "$_c55_gdir/ff-release-in-flight/info"
_c55_run bash "$_c55_runner"
_c55_kill_bg
rm -rf "$_c55_gdir/ff-release-in-flight"
expect_rc 2 "55-N: 非待機モードで生存中リリース検出時は rc=2"
expect_has 'release:' "55-N: 非待機で release を名指し"
expect_has '--take-over' "55-N: 非待機の release 停止文に復帰手段を含む"

# 55-I: 単体 tests/run-all/verify.sh は別のゲートを待たない（観測を自分の系譜へ閉じるので、待つ
# 相手が居ない。ADR-095）。別の run-all.sh が終わらずに見え続けていても、待機の指定と上限 1 秒を
# 持ち込まれても、時間切れにならず隔離を通過する。
: > "$_c55_fake_ps"
rm -f "$_c55_wdir/waiting/${_c55_wsl:-none}"
_c55_kill_bg
printf '4194302|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_i_before="$(find "$_c55_wdir" -type f 2>/dev/null | sort)"
_c55_run env -u FF_RUN_ALL_NESTED FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=1 FF_RUN_ALL_VERIFY_STOP_AFTER_GUARD=1 \
  bash "$_c55_fx/vtree/tests/run-all/verify.sh"
_c55_i_after="$(find "$_c55_wdir" -type f 2>/dev/null | sort)"
expect_rc 0 "55-I: 単体 run-all/verify.sh は別のゲートが動き続けていても rc=0 で隔離を通過する"
expect_has 'GUARD_PASSED' "55-I: GUARD_PASSED に到達"
expect_has '^ISOLATED_OTHER_GATES=none$' "55-I: 隔離した後の観測に別のゲートが現れない"
expect_lacks '4194302' "55-I: 単体 verify は別のゲートを待機対象として名指ししない"
expect_lacks '待機上限' "55-I: 単体 verify は待機の上限で止まらない（待機の指定を持ち込まない）"
expect_has '^ISOLATED_ENV=wait:unset nested:1 wait-dir:private$' "55-I: 内側の実行は、待機の指定なし・入れ子・私有の待機領域の環境を受け継ぐ"
if [ "$_c55_i_before" = "$_c55_i_after" ]; then
  ok "55-I: 単体 verify の起動の前後で、渡された待機領域の中身が変わらない（印を置かない）"
else
  bad "55-I: 単体 verify が渡された待機領域を変えた: 前=[${_c55_i_before}] 後=[${_c55_i_after}]"
fi
# 同じ並走を、ゲート（実行集合に run-all/verify.sh を含む）は従来どおり判定不能で止める
# （単体 verify を外しただけで、ゲート間の排他は残っていることの対照）。
_c55_run bash "$_c55_runner"
: > "$_c55_fake_ps"
expect_rc 2 "55-I: 同じ並走をゲートは従来どおり rc=2 で止める（ゲート間の排他は残る）"
expect_has '4194302:/x/run-all\.sh' "55-I: ゲートは並走を名指しする"

# 55-J: 待機中の SIGTERM で waiting マーカーとロックを消して rc=143 で終わる
printf '4194302|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
rm -f "$_c55_fx/wait-term.log"
env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" \
  FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=30 FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh" > "$_c55_fx/wait-term.log" 2>&1 &
_c55_tpid=$!
_c55_w=0
while [ "$_c55_w" -lt 80 ]; do
  if [ -e "$_c55_wdir/waiting/${_c55_tpid}" ] && grep -qF '完了を待っています' "$_c55_fx/wait-term.log" 2>/dev/null; then
    break
  fi
  sleep 0.1
  _c55_w=$((_c55_w + 1))
done
if [ -e "$_c55_wdir/waiting/${_c55_tpid}" ]; then
  kill -TERM "$_c55_tpid" 2>/dev/null || true
  if wait "$_c55_tpid" 2>/dev/null; then _c55_trc=0; else _c55_trc=$?; fi
  if [ "$_c55_trc" -eq 143 ]; then
    ok "55-J: 待機中の SIGTERM は rc=143 で終了する"
  else
    bad "55-J: 待機中 SIGTERM の rc が 143 でない（rc=${_c55_trc}）"
  fi
  if [ ! -e "$_c55_wdir/waiting/${_c55_tpid}" ] && [ ! -e "$_c55_wdir/start.lock" ]; then
    ok "55-J: 待機中 SIGTERM 後に waiting マーカーと start.lock が残らない"
  else
    bad "55-J: 待機中 SIGTERM 後に状態ファイルが残存している"
  fi
else
  kill "$_c55_tpid" 2>/dev/null || true
  wait "$_c55_tpid" 2>/dev/null || true
  bad "55-J: 待機マーカーの出現を確認できなかった"
fi
: > "$_c55_fake_ps"
rm -f "$_c55_fx/wait-term.log"

# 55-L2: 待機中に別コミットで未登録 suite が増えたら、最新 HEAD 再評価（exec）で検出して rc=1 停止
_c55_l2_prev="$(git -C "$_c55_fx/repo" rev-parse HEAD)"
rm -f "$_c55_rec"
_c55_sync_ok="$_c55_fx/l2u-synced"
rm -f "$_c55_sync_ok"
printf '4194307|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194307:/x/run-all.sh" 160 "$_c55_run_log"; then
    mkdir -p "$_c55_fx/repo/tests/unreg-after-wait"
    printf '#!/usr/bin/env bash\necho "UNREG_SHOULD_NOT_RUN"\nexit 0\n' > "$_c55_fx/repo/tests/unreg-after-wait/verify.sh"
    chmod +x "$_c55_fx/repo/tests/unreg-after-wait/verify.sh"
    git -C "$_c55_fx/repo" add tests/unreg-after-wait/verify.sh
    _dg_git -C "$_c55_fx/repo" commit -qm "add unregistered suite during wait"
    : > "$_c55_sync_ok"
    : > "$_c55_fake_ps"
  fi
) &
_c55_bg_pids="$!"
_c55_run_log_prepared=0
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
_c55_kill_bg
: > "$_c55_fake_ps"
git -C "$_c55_fx/repo" reset -q --hard "$_c55_l2_prev" >/dev/null 2>&1 || true
rm -rf "$_c55_fx/repo/tests/unreg-after-wait"
expect_rc 1 "55-L2: 待機中に未登録 suite がコミットされたら新 HEAD 再評価で rc=1 停止"
expect_lacks 'UNREG_SHOULD_NOT_RUN' "55-L2: 待機前の一覧のまま suite を実行しない"
[ ! -e "$_c55_rec" ] && ok "55-L2: 新 HEAD 再評価の失敗時は gate-record を作らない" || bad "55-L2: 古い基準の gate-record が作られた"
[ -e "$_c55_sync_ok" ] && ok "55-L2: 待機ログ出力後に未登録 suite 追加・解除が同期実行された" || bad "55-L2: 同期が成立しなかった"
rm -f "$_c55_sync_ok"

# 55-O: 未検証のラッパー親候補が真の実行中子 run-all.sh を祖先畳み込みで隠さない
printf '4194310|1|bash /no/such/wrapper /x/other/tests/run-all.sh\n4194311|4194310|bash /x/other/tests/run-all.sh\n' > "$_c55_fake_ps"
_c55_run bash "$_c55_runner"
: > "$_c55_fake_ps"
expect_rc 2 "55-O: 未検証ラッパー親が真の子 run-all.sh を隠さず rc=2"
expect_has '4194311:/x/other/tests/run-all\.sh' "55-O: 真の子ゲートを名指し"

# 55-P: 単体 run-all/verify.sh は active マーカーを置かず、待機起動のゲートもそれを待たない
# （単体 verify はゲート間の排他へ参加しない。ADR-095）。隔離を済ませた単体 verify を走らせた
# まま待機起動のゲートを始め、印が無いこと・待たずに suite が走ることを確かめる。
: > "$_c55_events"
_c55_v_nonwait="$_c55_fx/vtree/tests/run-all/verify-nonwait.sh"
_c55_v_ready="$_c55_fx/vnonwait.ready"
rm -f "$_c55_v_nonwait" "$_c55_v_ready"
awk '/^ff_verify_isolate_observation$/ { exit } { print }' "$_c55_fx/vtree/tests/run-all/verify.sh" > "$_c55_v_nonwait"
if [ "$(grep -c '^ff_verify_isolate_observation() {$' "$_c55_v_nonwait")" -eq 1 ] \
  && [ "$(grep -cx 'ff_verify_isolate_observation' "$_c55_fx/vtree/tests/run-all/verify.sh")" -eq 1 ]; then
  ok "55-P: 単体 verify.sh の写しを隔離の呼び出しの直前で切り出せた"
else
  bad "55-P: 単体 verify.sh の隔離の呼び出し行を特定できない（切り出しが空振りしている）"
fi
printf '%s\n' \
  'ff_verify_isolate_observation' \
  '[ -n "${C55_P_READY:-}" ] && : > "$C55_P_READY"' \
  '_c55_p_i=0' \
  'while [ ! -e "${C55_P_RELEASE:?}" ] && [ "$_c55_p_i" -lt 1200 ]; do sleep 0.05; _c55_p_i=$((_c55_p_i + 1)); done' \
  'if [ -n "${C55_EVENT_LOG:-}" ]; then printf '\''NONWAIT_VERIFY_DONE\n'\'' >> "$C55_EVENT_LOG"; fi' \
  'FF_REACHED_END=1' \
  'exit 0' >> "$_c55_v_nonwait"
chmod +x "$_c55_v_nonwait"
# 単体 verify は、ゲートが走り終えてこの印を置くまで終わらない（時間ではなく順序で前後を決める）。
_c55_v_release="$_c55_fx/vnonwait.release"
rm -f "$_c55_v_release"
_c55_p_before="$(find "$_c55_wdir" -type f -path '*/active/*' 2>/dev/null | sort)"
env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_WAIT_MAX_SECONDS \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" C55_P_READY="$_c55_v_ready" C55_P_RELEASE="$_c55_v_release" C55_EVENT_LOG="$_c55_events" \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_v_nonwait" > "$_c55_fx/vnonwait.log" 2>&1 &
_c55_vnw=$!
_c55_bg_pids="$_c55_vnw"
_c55_pw=0
while [ "$_c55_pw" -lt 400 ]; do
  if [ -e "$_c55_v_ready" ] || ! kill -0 "$_c55_vnw" 2>/dev/null; then
    break
  fi
  sleep 0.05
  _c55_pw=$((_c55_pw + 1))
done
if [ -e "$_c55_v_ready" ] && kill -0 "$_c55_vnw" 2>/dev/null; then
  ok "55-P: 単体 verify.sh が隔離を済ませて走行中になった"
else
  bad "55-P: 単体 verify.sh が走行中にならない（以降の検査は成立していません）: $(cat "$_c55_fx/vnonwait.log" 2>/dev/null)"
fi
_c55_p_after="$(find "$_c55_wdir" -type f -path '*/active/*' 2>/dev/null | sort)"
if [ ! -e "$_c55_wdir/active/${_c55_vnw}" ] && [ "$_c55_p_before" = "$_c55_p_after" ]; then
  ok "55-P: 走行中の単体 verify.sh は active マーカーを置かない（起動の前後で active の中身が変わらない）"
else
  bad "55-P: 走行中の単体 verify.sh が active マーカーを置いた: 前=[${_c55_p_before}] 後=[${_c55_p_after}]"
fi
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_p_alive=0
if kill -0 "$_c55_vnw" 2>/dev/null; then _c55_p_alive=1; fi
expect_rc 0 "55-P: 単体 verify.sh の走行中に始めた待機起動のゲートが rc=0"
expect_lacks 'tests/run-all/verify\.sh' "55-P: 待機起動のゲートは単体 verify.sh を待機対象として名指ししない"
expect_lacks '先行処理の終了を確認' "55-P: 待機起動のゲートは単体 verify.sh の終了を待たない"
if [ "$_c55_p_alive" = 1 ] && [ "$(tr '\n' ',' < "$_c55_events")" = "OK_RAN," ]; then
  ok "55-P: 単体 verify.sh がまだ走っている間に suite が走り終えた（待っていない）"
else
  bad "55-P: 単体 verify.sh との前後が不正（alive=${_c55_p_alive} events=$(tr '\n' ',' < "$_c55_events")）"
fi
: > "$_c55_v_release"
_c55_pw=0
while [ "$_c55_pw" -lt 400 ] && kill -0 "$_c55_vnw" 2>/dev/null; do
  sleep 0.05
  _c55_pw=$((_c55_pw + 1))
done
_c55_kill_bg
rm -f "$_c55_v_nonwait" "$_c55_v_ready" "$_c55_v_release" "$_c55_fx/vnonwait.log"

# 55-P2: ps に現れず、待機領域の active マーカーだけで見える先行者（待機起動で走行中のゲート）を、
# 待機起動のゲートは名指しして終了まで待つ。単体 verify を排他から外した後も、印だけで見える
# ゲートどうしの検知が残っていることを固定する（印の走査の配線を落とすと、待たずに始まって赤）。
: > "$_c55_events"
_c55_holder="$_c55_fx/active-holder.sh"
_c55_h_ready="$_c55_fx/holder.ready"
_c55_h_release="$_c55_fx/holder.release"
rm -f "$_c55_h_ready" "$_c55_h_release"
cat > "$_c55_holder" <<'HOLDER'
#!/usr/bin/env bash
# 待機領域へ active マーカーを置き、合図が来るまで居座る（ps の stub には現れない）。
# shellcheck disable=SC1090
. "${C55_LIB:?}" || exit 3
marker="$(ff_gate_active_marker_write "c55-active-holder")" || exit 3
[ -n "$marker" ] || exit 3
: > "${C55_H_READY:?}"
i=0
while [ ! -e "${C55_H_RELEASE:?}" ] && [ "$i" -lt 1200 ]; do
  sleep 0.05
  i=$((i + 1))
done
printf 'HOLDER_DONE\n' >> "${C55_EVENT_LOG:?}"
ff_gate_active_marker_remove "$marker"
HOLDER
env -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_WAIT_MAX_SECONDS \
  FF_RUN_ALL_WAIT_DIR="$_c55_wdir" C55_LIB="$_c55_fx/repo/tests/lib/gate-in-flight.sh" \
  C55_H_READY="$_c55_h_ready" C55_H_RELEASE="$_c55_h_release" C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_holder" > "$_c55_fx/holder.log" 2>&1 &
_c55_hpid=$!
_c55_bg_pids="$_c55_hpid"
_c55_pw=0
while [ "$_c55_pw" -lt 400 ]; do
  if [ -e "$_c55_h_ready" ] || ! kill -0 "$_c55_hpid" 2>/dev/null; then
    break
  fi
  sleep 0.05
  _c55_pw=$((_c55_pw + 1))
done
if [ -e "$_c55_h_ready" ] && [ -e "$_c55_wdir/active/${_c55_hpid}" ]; then
  ok "55-P2: 先行者が待機領域へ active マーカーを置いて走行中になった"
else
  bad "55-P2: 先行者の active マーカーを用意できない（以降の検査は成立していません）: $(cat "$_c55_fx/holder.log" 2>/dev/null)"
fi
# 待機側が先行者を見つけて「待っています」と出力してから、先行者を解放する（時間ではなく順序で決める）。
# waiting マーカーの出現では早すぎる — 待機側はそれを最初の走査より前に置くので、走査の時点で先行者の
# 印がもう消えている回ができる。解放役は、この回のログ（_c55_run_log）にその出力が現れるのを待つ。
# 現れないまま上限に達した回は、先行者を解放したうえで SYNC_TIMEOUT を残して実行順の検査を赤にする。
_c55_prepare_log
(
  if ! _c55_wait_for_log "完了を待っています" 600 "$_c55_run_log"; then
    printf 'SYNC_TIMEOUT\n' >> "$_c55_events"
  fi
  : > "$_c55_h_release"
) &
_c55_rel_pid=$!
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=60 C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
wait "$_c55_rel_pid" 2>/dev/null || true
expect_rc 0 "55-P2: active マーカーだけで見える先行者の終了後に自動開始して rc=0"
expect_has 'c55-active-holder' "55-P2: 待機対象に active マーカーの先行者を名指しする"
expect_has '先行処理の終了を確認' "55-P2: 先行者の終了を待ってから始めたことを出す"
if [ "$(tr '\n' ',' < "$_c55_events")" = "HOLDER_DONE,OK_RAN," ]; then
  ok "55-P2: 先行者が終わってから suite が始まった"
else
  bad "55-P2: 実行順が不正（$(tr '\n' ',' < "$_c55_events")）"
fi
_c55_kill_bg
rm -f "$_c55_holder" "$_c55_h_ready" "$_c55_h_release" "$_c55_fx/holder.log"

# 55-Q: マーカー走査・生存判定の TOCTOU 耐性と fail-closed 陰性ケース
_c55_q_lib="$_c55_fx/repo/tests/lib/gate-in-flight.sh"
_c55_q_dir="$_c55_fx/q-markers"
rm -rf "$_c55_q_dir"
mkdir -p "$_c55_q_dir"

# 55-Q1: [ -f "$f" ] 通過〜[ -r "$f" ] 直前に通常ファイルが消える TOCTOU で rc=2（unknown）に倒れない
_c55_q1_lib="$_c55_fx/q1-gif.sh"
awk '
  /^  case "\$base" in$/ { in_case = 1 }
  { print }
  in_case && /^  esac$/ {
    print "  if [ \"${C55_Q1_UNLINK:-0}\" = \"1\" ]; then rm -f -- \"$f\"; fi"
    in_case = 0
  }
' "$_c55_q_lib" > "$_c55_q1_lib"
if ! grep -qF 'C55_Q1_UNLINK' "$_c55_q1_lib"; then
  bad "55-Q1: awk による消失注入がアンカーに一致しなかった"
else
  printf 'Thu Jan  1 00:00:00 1970\n' > "$_c55_q_dir/999991"
  _c55_q1_res="$(
    bash -c '
      . "$1"
      C55_Q1_UNLINK=1 ff_gate_marker_sweep_dir "$2" 0 ""
      printf "rc=%s unk=[%s] live=[%s] rec=%s\n" "$?" "$GATE_UNKNOWN_LINES" "$GATE_LIVE_LINES" "$GATE_RECLAIMED_COUNT"
    ' _ "$_c55_q1_lib" "$_c55_q_dir"
  )"
  if [ "$_c55_q1_res" = "rc=0 unk=[] live=[] rec=0" ] && [ ! -e "$_c55_q_dir/999991" ]; then
    ok "55-Q1: 走査〜読み取り間の通常ファイル消失（TOCTOU）で判定不能にならず走査を継続（rec=0）"
  else
    bad "55-Q1: 消失 TOCTOU の結果が不正: $_c55_q1_res"
  fi
fi

# 55-Q2: kill -0 〜 ps -o lstart= 間に待機対象プロセスが終了・回収される TOCTOU で rc=2（unknown）に倒れない
# 親マネージャーが子を kill + wait で確実に回収してから done 印を出し、孤児回収タイミングへ依存しない
_c55_q2_ctl="$_c55_fx/q2-ctl"
rm -rf "$_c55_q2_ctl"
mkdir -p "$_c55_q2_ctl"
bash -c '
  sleep 300 >/dev/null 2>&1 &
  spid=$!
  printf "%s\n" "$spid" > "$1/pid"
  while [ ! -e "$1/stop" ]; do
    sleep 0.02
  done
  kill -9 "$spid" 2>/dev/null || true
  wait "$spid" 2>/dev/null || true
  : > "$1/reaped"
' _ "$_c55_q2_ctl" >/dev/null 2>&1 &
_c55_q2_mgr=$!
_c55_bg_pids="$_c55_q2_mgr"
_c55_pw=0
while [ "$_c55_pw" -lt 250 ] && [ ! -s "$_c55_q2_ctl/pid" ]; do
  sleep 0.02
  _c55_pw=$((_c55_pw + 1))
done
_c55_q2_pid="$(cat "$_c55_q2_ctl/pid" 2>/dev/null || true)"
_c55_bg_pids="$_c55_q2_mgr $_c55_q2_pid"
_c55_q2_start="$(ff_gate_ps_lstart "$_c55_q2_pid" || true)"
printf '%s\n' "$_c55_q2_start" > "$_c55_q_dir/${_c55_q2_pid}"
_c55_q2_bin="$_c55_fx/q2-bin"
mkdir -p "$_c55_q2_bin"
cat > "$_c55_q2_bin/ps" <<'Q2PS'
#!/usr/bin/env bash
if [ -n "${C55_Q2_CTL:-}" ]; then
  : > "${C55_Q2_CTL}/ps_called"
  : > "${C55_Q2_CTL}/stop"
  _w=0
  while [ "$_w" -lt 1000 ] && [ ! -e "${C55_Q2_CTL}/reaped" ]; do
    sleep 0.02
    _w=$((_w + 1))
  done
fi
exit 1
Q2PS
chmod +x "$_c55_q2_bin/ps"
_c55_q2_res="$(
  PATH="$_c55_q2_bin:$PATH" C55_Q2_CTL="$_c55_q2_ctl" bash -c '
    . "$1"
    ff_gate_marker_sweep_dir "$2" 0 ""
    printf "rc=%s unk=[%s] live=[%s] rec=%s\n" "$?" "$GATE_UNKNOWN_LINES" "$GATE_LIVE_LINES" "$GATE_RECLAIMED_COUNT"
  ' _ "$_c55_q_lib" "$_c55_q_dir"
)"
_c55_kill_bg
if [ "$_c55_q2_res" = "rc=0 unk=[] live=[] rec=1" ] && [ -e "$_c55_q2_ctl/ps_called" ] && [ ! -e "$_c55_q_dir/${_c55_q2_pid}" ]; then
  ok "55-Q2: kill -0 〜 ps 間のプロセス終了（TOCTOU）で判定不能にならず残骸回収して継続（rec=1）"
else
  bad "55-Q2: kill -0 〜 ps 間の TOCTOU 結果が不正: $_c55_q2_res (ps_called=$([ -e "$_c55_q2_ctl/ps_called" ] && echo yes || echo no))"
fi

# 55-Q3a: 陰性ケース — 実在するが読み取り不可の通常ファイルは fail-closed（rc=2 / 削除しない）
printf 'Thu Jan  1 00:00:00 1970\n' > "$_c55_q_dir/999992"
chmod 000 "$_c55_q_dir/999992" 2>/dev/null || true
if [ ! -r "$_c55_q_dir/999992" ]; then
  _c55_q3a_res="$(
    bash -c '
      . "$1"
      st=0; ff_gate_marker_status "$2/999992" || st=$?
      ff_gate_marker_sweep_dir "$2" 0 ""
      printf "st=%s unk=[%s]\n" "$st" "$GATE_UNKNOWN_LINES"
    ' _ "$_c55_q_lib" "$_c55_q_dir"
  )"
  if case "$_c55_q3a_res" in *"st=2 unk=[999992:"*) true ;; *) false ;; esac && [ -e "$_c55_q_dir/999992" ]; then
    ok "55-Q3a: 実在する読み取り不可マーカーは fail-closed（rc=2）で残置"
  else
    bad "55-Q3a: 読み取り不可マーカーの fail-closed が崩れた: $_c55_q3a_res"
  fi
else
  # root / MSYS 等で chmod 000 が読み取りを拒否しない環境でも黙って通過せず、! -r 分岐の fail-closed を代替検証する
  _c55_q3a_lib="$_c55_fx/q3a-gif.sh"
  awk '
    /^  if \[ ! -r "\$f" \]; then$/ {
      print "  if [ \"${C55_Q3A_UNREADABLE:-0}\" = \"1\" ] || [ ! -r \"$f\" ]; then"
      next
    }
    { print }
  ' "$_c55_q_lib" > "$_c55_q3a_lib"
  if ! grep -qF 'C55_Q3A_UNREADABLE' "$_c55_q3a_lib"; then
    bad "55-Q3a: 代替読み取り不可分岐の注入に失敗"
  else
    _c55_q3a_res="$(
      bash -c '
        . "$1"
        st=0; C55_Q3A_UNREADABLE=1 ff_gate_marker_status "$2/999992" || st=$?
        C55_Q3A_UNREADABLE=1 ff_gate_marker_sweep_dir "$2" 0 ""
        printf "st=%s unk=[%s]\n" "$st" "$GATE_UNKNOWN_LINES"
      ' _ "$_c55_q3a_lib" "$_c55_q_dir"
    )"
    if case "$_c55_q3a_res" in *"st=2 unk=[999992:"*) true ;; *) false ;; esac && [ -e "$_c55_q_dir/999992" ]; then
      ok "55-Q3a: 実在する読み取り不可マーカーは fail-closed（rc=2）で残置（chmod 非適用環境向け代替経路）"
    else
      bad "55-Q3a: 代替読み取り不可マーカーの fail-closed が崩れた: $_c55_q3a_res"
    fi
  fi
  rm -f "$_c55_q3a_lib"
fi
chmod 600 "$_c55_q_dir/999992" 2>/dev/null || true
rm -f "$_c55_q_dir/999992"

# 55-Q3b: 陰性ケース — symlink マーカーは fail-closed（rc=2 / 削除しない）
ln -s /nonexistent "$_c55_q_dir/999993"
_c55_q3b_res="$(
  bash -c '
    . "$1"
    st=0; ff_gate_marker_status "$2/999993" || st=$?
    ff_gate_marker_sweep_dir "$2" 0 ""
    printf "st=%s unk=[%s]\n" "$st" "$GATE_UNKNOWN_LINES"
  ' _ "$_c55_q_lib" "$_c55_q_dir"
)"
if case "$_c55_q3b_res" in *"st=2 unk=[999993:"*) true ;; *) false ;; esac && [ -L "$_c55_q_dir/999993" ]; then
  ok "55-Q3b: symlink マーカーは fail-closed（rc=2）で残置"
else
  bad "55-Q3b: symlink マーカーの fail-closed が崩れた: $_c55_q3b_res"
fi
rm -f "$_c55_q_dir/999993"

# 55-Q3c: 陰性ケース — 生存中の PID に対して ps が空出力を返す場合は fail-closed（rc=2 / 削除しない）
sleep 300 >/dev/null 2>&1 &
_c55_q3c_pid=$!
_c55_bg_pids="$_c55_q3c_pid"
_c55_q3c_start="$(ff_gate_ps_lstart "$_c55_q3c_pid" || true)"
printf '%s\n' "$_c55_q3c_start" > "$_c55_q_dir/${_c55_q3c_pid}"
_c55_q3c_res="$(
  PATH="$_c55_q2_bin:$PATH" C55_Q2_CTL="" bash -c '
    . "$1"
    st=0; ff_gate_marker_status "$2/$3" || st=$?
    ff_gate_marker_sweep_dir "$2" 0 ""
    printf "st=%s unk=[%s]\n" "$st" "$GATE_UNKNOWN_LINES"
  ' _ "$_c55_q_lib" "$_c55_q_dir" "$_c55_q3c_pid"
)"
_c55_kill_bg
if case "$_c55_q3c_res" in *"st=2 unk=[${_c55_q3c_pid}:"*) true ;; *) false ;; esac && [ -e "$_c55_q_dir/${_c55_q3c_pid}" ]; then
  ok "55-Q3c: 生存 PID に対する ps 異常時は fail-closed（rc=2）で残置"
else
  bad "55-Q3c: 生存 PID + ps 異常の fail-closed が崩れた: $_c55_q3c_res"
fi
rm -f "$_c55_q_dir/${_c55_q3c_pid}"

# 55-Q4: 変異対照 — 消失分岐・kill_ok 分岐の kill -0 再確認を除去すると 55-Q1/55-Q2 相当が unknown（rc=2）で検出される
_c55_q4a_lib="$_c55_fx/q4a-gif.sh"
awk '
  /^  if \[ ! -r "\$f" \]; then$/ {
    print "  [ -r \"$f\" ] || return 2"
    skip = 1
    next
  }
  skip && /^  fi$/ { skip = 0; next }
  skip { next }
  { print }
' "$_c55_q1_lib" > "$_c55_q4a_lib"
if cmp -s "$_c55_q1_lib" "$_c55_q4a_lib"; then
  bad "55-Q4a: 消失分岐除去の変異がアンカーに一致しなかった"
else
  printf 'Thu Jan  1 00:00:00 1970\n' > "$_c55_q_dir/999994"
  _c55_q4a_res="$(
    bash -c '
      . "$1"
      C55_Q1_UNLINK=1 ff_gate_marker_sweep_dir "$2" 0 ""
      printf "unk=[%s]\n" "$GATE_UNKNOWN_LINES"
    ' _ "$_c55_q4a_lib" "$_c55_q_dir"
  )"
  if case "$_c55_q4a_res" in *"unk=[999994:"*) true ;; *) false ;; esac; then
    ok "55-Q4a: 消失分岐を除いた変異で 55-Q1 の TOCTOU 誤停止（unknown）を再現・検出"
  else
    bad "55-Q4a: 消失分岐除去の変異を検出できない: $_c55_q4a_res"
  fi
fi

_c55_q4b_lib="$_c55_fx/q4b-gif.sh"
awk '
  /^    if \[ -z "\$have" \]; then$/ {
    print "    [ -n \"$have\" ] || return 2"
    skip = 1
    next
  }
  skip && /^    fi$/ { skip = 0; next }
  skip { next }
  { print }
' "$_c55_q_lib" > "$_c55_q4b_lib"
if cmp -s "$_c55_q_lib" "$_c55_q4b_lib"; then
  bad "55-Q4b: kill_ok 分岐の kill -0 再確認除去変異がアンカーに一致しなかった"
else
  rm -rf "$_c55_q2_ctl"
  mkdir -p "$_c55_q2_ctl"
  bash -c '
    sleep 300 >/dev/null 2>&1 &
    spid=$!
    printf "%s\n" "$spid" > "$1/pid"
    while [ ! -e "$1/stop" ]; do
      sleep 0.02
    done
    kill -9 "$spid" 2>/dev/null || true
    wait "$spid" 2>/dev/null || true
    : > "$1/reaped"
  ' _ "$_c55_q2_ctl" >/dev/null 2>&1 &
  _c55_q4b_mgr=$!
  _c55_bg_pids="$_c55_q4b_mgr"
  _c55_pw=0
  while [ "$_c55_pw" -lt 250 ] && [ ! -s "$_c55_q2_ctl/pid" ]; do
    sleep 0.02
    _c55_pw=$((_c55_pw + 1))
  done
  _c55_q4b_pid="$(cat "$_c55_q2_ctl/pid" 2>/dev/null || true)"
  _c55_bg_pids="$_c55_q4b_mgr $_c55_q4b_pid"
  printf '%s\n' "$(ff_gate_ps_lstart "$_c55_q4b_pid" || true)" > "$_c55_q_dir/${_c55_q4b_pid}"
  _c55_q4b_res="$(
    PATH="$_c55_q2_bin:$PATH" C55_Q2_CTL="$_c55_q2_ctl" bash -c '
      . "$1"
      ff_gate_marker_sweep_dir "$2" 0 ""
      printf "unk=[%s]\n" "$GATE_UNKNOWN_LINES"
    ' _ "$_c55_q4b_lib" "$_c55_q_dir"
  )"
  _c55_kill_bg
  if case "$_c55_q4b_res" in *"unk=[${_c55_q4b_pid}:"*) true ;; *) false ;; esac; then
    ok "55-Q4b: kill_ok 分岐の kill -0 再確認を除いた変異で 55-Q2 の TOCTOU 誤停止（unknown）を再現・検出"
  else
    bad "55-Q4b: kill_ok 分岐の kill -0 再確認除去の変異を検出できない: $_c55_q4b_res"
  fi
fi
rm -rf "$_c55_q_dir" "$_c55_q2_bin" "$_c55_q2_ctl" "$_c55_q1_lib" "$_c55_q4a_lib" "$_c55_q4b_lib"

# 55-R: 高負荷起動遅延でも同期待機が成立することの回帰検証と空振り対照
_c55_slow_start="$_c55_fx/slow-start-runner.sh"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'if [ -n "${C55_R_GO:-}" ]; then' \
  '  _r_i=0' \
  '  while [ "$_r_i" -lt 160 ] && [ ! -e "$C55_R_GO" ]; do sleep 0.05; _r_i=$((_r_i + 1)); done' \
  'else' \
  '  sleep 0.8' \
  'fi' \
  'exec bash "'"$_c55_runner"'" "$@"' > "$_c55_slow_start"
chmod +x "$_c55_slow_start"

# 55-R1: 起動が 0.8 秒遅れても（旧固定 sleep 0.6 を超過）同期待機で待機ログ・順序・rc=0 を満たす
: > "$_c55_events"
printf '4194308|1|bash /x/public-layout/verify.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194308:/x/public-layout/verify.sh" 160 "$_c55_run_log"; then
    printf 'SLOW_START_CLEARED\n' >> "$_c55_events"
    : > "$_c55_fake_ps"
  else
    printf 'SYNC_TIMEOUT\n' >> "$_c55_events"
  fi
) &
_c55_bg_pids="$!"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_slow_start" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_kill_bg
: > "$_c55_fake_ps"
expect_rc 0 "55-R1: 0.8 秒起動遅延下でも同期待機が成立して rc=0"
expect_has '完了を待っています' "55-R1: 0.8 秒起動遅延下でも待機メッセージを出力"
expect_has '4194308:/x/public-layout/verify\.sh' "55-R1: 0.8 秒起動遅延下でも待機対象を名指し"
if [ "$(tr '\n' ',' < "$_c55_events")" = "SLOW_START_CLEARED,OK_RAN," ]; then
  ok "55-R1: 0.8 秒起動遅延下でも解除後から suite が始まった"
else
  bad "55-R1: 実行順が不正（$(cat "$_c55_events")）"
fi

# 55-R2: 同期待機ヘルパは一致しないログで無限待機せず有界タイムアウト（非 0）を返す
: > "$_c55_fx/empty-r2.log"
if _c55_wait_for_log "NEVER-MATCH-NEEDLE-C55-R2" 2 "$_c55_fx/empty-r2.log"; then
  bad "55-R2: 不一致ログで _c55_wait_for_log が 0 を返した"
else
  ok "55-R2: 不一致ログで _c55_wait_for_log が有界タイムアウト（非 0）を返した"
fi
rm -f "$_c55_fx/empty-r2.log"

# 55-R3: 変異対照 — 待機ログを待たずにブロッカーがランナー起動完了前に解除される変異では待機ログが欠落する（決定論的順序制御）
_c55_r3_go="$_c55_fx/r3.go"
rm -f "$_c55_r3_go"
printf '4194309|1|bash /x/public-layout/verify.sh\n' > "$_c55_fake_ps"
(
  : > "$_c55_fake_ps"
  : > "$_c55_r3_go"
) &
_c55_bg_pids="$!"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 C55_R_GO="$_c55_r3_go" \
  bash "$_c55_slow_start" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_kill_bg
: > "$_c55_fake_ps"
rm -f "$_c55_r3_go"
expect_rc 0 "55-R3: 未同期の先行解除変異でもランナー自体は正常終了する（早期異常終了ではない）"
expect_has 'FIXTURE-C55-OK' "55-R3: 未同期の先行解除変異でも suite が実際に実行される"
expect_lacks '完了を待っています' "55-R3: 未同期の先行解除変異では待機に入らずログが欠落する（55-R1 の対照）"
expect_lacks '4194309:/x/public-layout/verify\.sh' "55-R3: 未同期の先行解除変異では待機対象ログが欠落する"
rm -f "$_c55_slow_start"

# 55-M: 待機除外判定を無効化した変異は 55-G 条件を rc=2 にする（55-G の検出力対照）
sleep 20 &
_c55_wsl=$!
_c55_bg_pids="$_c55_wsl"
mkdir -p "$_c55_wdir/waiting"
printf '%s\n' "$(ff_gate_ps_lstart "$_c55_wsl")" > "$_c55_wdir/waiting/${_c55_wsl}"
printf '%s|1|bash /x/run-all.sh\n' "$_c55_wsl" > "$_c55_fake_ps"
awk '
  /^ff_gate_pid_is_waiting\(\)/ { print; print "  return 1"; next }
  { print }
' "$_c55_fx/repo/tests/lib/gate-in-flight.sh" > "$_c55_fx/gate-in-flight.mut.sh"
mv "$_c55_fx/gate-in-flight.mut.sh" "$_c55_fx/repo/tests/lib/gate-in-flight.sh"
_dg_git -C "$_c55_fx/repo" add -A >/dev/null 2>&1 || true
_dg_git -C "$_c55_fx/repo" commit -qm "c55-mut" >/dev/null 2>&1 || true
_c55_run bash "$_c55_runner"
_c55_kill_bg
rm -f "$_c55_wdir/waiting/${_c55_wsl}"
: > "$_c55_fake_ps"
expect_rc 2 "55-M: 待機除外を無効化した変異では waiting PID を並走扱いして rc=2（55-G の対照）"
expect_lacks 'FIXTURE-C55-RUN-ALL' "55-M: 変異では suite が走らない"
# suite-cases-end: startup-wait-recovery.sh
