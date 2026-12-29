# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する

echo
echo "== case 55: FF_RUN_ALL_WAIT=1 の自動待機・リリース待機・相互待ち回避・上限停止 =="

_c55_recovery_ready=0
if ! command -v git >/dev/null 2>&1; then
  bad "case 55: git が無いため待機機能検証を実行できない"
else
_c55_recovery_ready=1
_c55_fx="$RUN_WORK/ff-run-all-wait"
rm -rf "$_c55_fx"
mkdir -p "$_c55_fx/repo/tests/run-all" "$_c55_fx/repo/tests/ok-probe" "$_c55_fx/repo/tests/lib" \
  "$_c55_fx/repo/scripts" "$_c55_fx/bin" "$_c55_fx/wait" \
  "$_c55_fx/vtree/tests/run-all" "$_c55_fx/vtree/tests/lib"
_c55_rec="$_c55_fx/gate-record"
_c55_wdir="$_c55_fx/wait"
_c55_fake_ps="$_c55_fx/fake-ps.txt"
: > "$_c55_fake_ps"
_c55_events="$_c55_fx/events.log"
_c55_bg_pids=""

_c55_kill_bg() {
  local p=""
  for p in $_c55_bg_pids; do
    kill "$p" 2>/dev/null || true
    wait "$p" 2>/dev/null || true
  done
  _c55_bg_pids=""
}

cat > "$_c55_fx/repo/tests/run-all/verify.sh" <<'PROBE'
#!/usr/bin/env bash
echo "FIXTURE-C55-RUN-ALL"
exit 0
PROBE

cat > "$_c55_fx/repo/tests/ok-probe/verify.sh" <<'PROBE'
#!/usr/bin/env bash
if false; then
  echo "○ skip: material"
  exit 0
fi
if [ -n "${C55_EVENT_LOG:-}" ]; then
  printf 'OK_RAN\n' >> "$C55_EVENT_LOG"
fi
echo "FIXTURE-C55-OK"
exit 0
PROBE

cat > "$_c55_fx/repo/tests/slow-probe.sh" <<'PROBE'
#!/usr/bin/env bash
tag="${C55_PAR_TAG:-x}"
if [ -e "${C55_INSIDE_LOCK:?}" ]; then
  printf 'OVERLAP:%s\n' "$tag" >> "${C55_OVERLAP_LOG:?}"
fi
: > "${C55_INSIDE_LOCK:?}"
printf 'ENTER:%s:%s\n' "$tag" "$$" >> "${C55_OVERLAP_LOG:?}"
if [ -n "${C55_WAIT_PEER_LOG:-}" ]; then
  # 先行側は後続が待機ログを出すまで（最大 10 秒）保持して起動遅延によるすれ違いを防ぐ。
  # 後続側（すでに 2 回目の ENTER）は待たずに抜ける。
  _w=0
  while [ "$_w" -lt 200 ]; do
    if [ "$(grep -c '^ENTER:' "${C55_OVERLAP_LOG:?}" 2>/dev/null || true)" -ge 2 ]; then
      break
    fi
    if [ -f "${C55_WAIT_PEER_LOG}" ] && grep -qF '完了を待っています' "${C55_WAIT_PEER_LOG}" 2>/dev/null; then
      break
    fi
    sleep 0.05
    _w=$((_w + 1))
  done
  sleep 0.1
else
  sleep 0.5
fi
rm -f "${C55_INSIDE_LOCK:?}"
printf 'LEAVE:%s:%s\n' "$tag" "$$" >> "${C55_OVERLAP_LOG:?}"
exit 0
PROBE

chmod +x "$_c55_fx/repo/tests/run-all/verify.sh" "$_c55_fx/repo/tests/ok-probe/verify.sh" "$_c55_fx/repo/tests/slow-probe.sh"

awk '
  /^  SCRIPTS=\($/ {
    print
    print "    \"$SCRIPT_DIR/run-all/verify.sh\""
    print "    \"$SCRIPT_DIR/ok-probe/verify.sh\""
    in_scripts = 1
    next
  }
  in_scripts && /^  \)$/ { in_scripts = 0; print; next }
  in_scripts { next }
  /^REQUIRED_SUITES=\($/ {
    print
    print "  ok-probe"
    in_required = 1
    next
  }
  in_required && /^\)$/ { in_required = 0; print; next }
  in_required { next }
  /^MISS_PROBE_BASELINE=\($/ {
    print
    print "  run-all"
    print "  ok-probe"
    in_baseline = 1
    next
  }
  in_baseline && /^\)$/ { in_baseline = 0; print; next }
  in_baseline { next }
  { print }
' "$RUNNER" > "$_c55_fx/repo/tests/run-all.sh"

cp "$TESTS_DIR/lib/gate-in-flight.sh" "$_c55_fx/repo/tests/lib/gate-in-flight.sh"
if [ -f "$TESTS_DIR/lib/utf8-locale.sh" ]; then
  cp "$TESTS_DIR/lib/utf8-locale.sh" "$_c55_fx/repo/tests/lib/utf8-locale.sh"
fi
cp "$TESTS_DIR/../scripts/record-gate-head.sh" "$_c55_fx/repo/scripts/record-gate-head.sh"

_dg_git -C "$_c55_fx/repo" init -q . >/dev/null 2>&1 || true
_dg_git -C "$_c55_fx/repo" add -A >/dev/null 2>&1 || true
_dg_git -C "$_c55_fx/repo" commit -qm "c55-init" >/dev/null 2>&1 || true
_c55_gdir="$(_dg_git -C "$_c55_fx/repo" rev-parse --absolute-git-dir)"
_c55_mdir="${_c55_gdir}/ff-dev-toolkit/run-all-in-flight"
mkdir -p "$_c55_mdir"

{
  printf '#!/usr/bin/env bash\n'
  printf '# fixture run-all.sh for verify wait test\n'
  printf '# %s / %s\n' "$KEPT_SELFTEST_HEAD" "$KEPT_SELFTEST_TAIL"
  printf '# %s\n' "$STALE_MARKER_LITERAL"
  awk '
    /^# >>> ff-startup-other-gates$/ { g = 1 }
    g { print }
    /^# <<< ff-startup-other-gates$/ { exit }
  ' "$RUNNER"
} > "$_c55_fx/vtree/tests/run-all.sh"
printf '# %s\n' "$STALE_MARKER_LITERAL" > "$_c55_fx/vtree/tests/lib/stale-base.sh"
cp "$TESTS_DIR/lib/gate-in-flight.sh" "$_c55_fx/vtree/tests/lib/gate-in-flight.sh"
cp "$SCRIPT_DIR/verify.sh" "$_c55_fx/vtree/tests/run-all/verify.sh"
_dg_git -C "$_c55_fx/vtree" init -q . >/dev/null 2>&1 || true
_dg_git -C "$_c55_fx/vtree" add -A >/dev/null 2>&1 || true
_dg_git -C "$_c55_fx/vtree" commit -qm "c55-vtree" >/dev/null 2>&1 || true

_c55_real_ps="$(command -v ps)"
cat > "$_c55_fx/bin/ps" <<'STUB'
#!/usr/bin/env bash
real_ps="${C55_REAL_PS:?}"
fake_ps="${C55_FAKE_PS_FILE:-}"
if [ "${1:-}" = "-o" ]; then
  exec "$real_ps" "$@"
fi
if [ "${1:-}" = "-ww" ] && [ "${2:-}" = "-eo" ]; then
  case "${C55_GRAPH:-clean}" in
    fail) exit 1 ;;
  esac
  pid="$PPID"
  i=0
  if [ -n "${C55_FAKE_ROOT_PID:-}" ]; then
    while [ "$i" -lt 4 ] && [ -n "$pid" ] && [ "$pid" != 0 ] && [ "$pid" != 1 ]; do
      ppid="$("$real_ps" -o ppid= -p "$pid" 2>/dev/null | tr -d "[:space:]")" || exit 1
      if [ "$i" -eq 3 ] || [ -z "$ppid" ] || [ "$ppid" = 0 ] || [ "$ppid" = 1 ]; then
        printf "%s %s bash verify.sh\n" "$pid" "${C55_FAKE_ROOT_PID}"
        break
      fi
      printf "%s %s bash verify.sh\n" "$pid" "$ppid"
      pid="$ppid"
      i=$((i + 1))
    done
    printf "%s 1 %s\n" "${C55_FAKE_ROOT_PID}" "${C55_FAKE_ROOT_CMD:?}"
  else
    while [ "$i" -lt 10 ] && [ -n "$pid" ] && [ "$pid" != 0 ] && [ "$pid" != 1 ]; do
      ppid="$("$real_ps" -o ppid= -p "$pid" 2>/dev/null | tr -d "[:space:]")" || exit 1
      printf "%s %s bash verify.sh\n" "$pid" "${ppid:-1}"
      pid="$ppid"
      i=$((i + 1))
    done
  fi
  if [ "${C55_SHOW_SIBLING_RUNNERS:-0}" = "1" ] && [ -n "${C55_RUNNER_MATCH:-}" ]; then
    "$real_ps" -ww -eo pid=,ppid=,args= 2>/dev/null | awk -v me="$PPID" -v pat="$C55_RUNNER_MATCH" '
      NF >= 3 {
        p = $1; pp[p] = $2; raw[p] = $0; sub(/^[[:space:]]+/, "", raw[p])
      }
      END {
        for (p in raw) {
          if (p == me) continue
          if (index(raw[p], pat) > 0 || (pp[p] in raw && index(raw[pp[p]], pat) > 0)) {
            print raw[p]
          }
        }
      }
    ' || true
  fi
  if [ -n "$fake_ps" ] && [ -f "$fake_ps" ]; then
    while IFS='|' read -r fp fpp fa || [ -n "${fp:-}" ]; do
      [ -n "${fp:-}" ] || continue
      printf "%s %s %s\n" "$fp" "${fpp:-1}" "$fa"
    done < "$fake_ps"
  fi
  exit 0
fi
if [ "${1:-}" = "-ww" ] && [ "${2:-}" = "-o" ] && [ "${3:-}" = "args=" ] && [ "${4:-}" = "-p" ]; then
  target="${5:-}"
  if [ -n "${C55_FAKE_ROOT_PID:-}" ] && [ "$target" = "${C55_FAKE_ROOT_PID}" ]; then
    printf "%s\n" "${C55_FAKE_ROOT_CMD:?}"
    exit 0
  fi
  if [ -n "$fake_ps" ] && [ -f "$fake_ps" ]; then
    while IFS='|' read -r fp _fpp fa || [ -n "${fp:-}" ]; do
      if [ "$fp" = "$target" ]; then
        printf "%s\n" "$fa"
        exit 0
      fi
    done < "$fake_ps"
  fi
  exec "$real_ps" "$@"
fi
exec "$real_ps" "$@"
STUB
chmod +x "$_c55_fx/bin/ps"

_c55_runner="$_c55_fx/repo/tests/run-all.sh"
_c55_run_seq=0
_c55_run_log="$_c55_fx/run-0.log"
_c55_run_log_prepared=0
# 解除サブシェルを fork する前に呼び、今回の run 専用ログパスを確定・空作成する
# （前回 run のログ誤読と fork 後のパス食い違いを防ぐ）。_c55_run を通さない 55-L / 55-L2 は
# 呼び出し側で _c55_run_log_prepared=0 を明示リセットして同ログへ直接リダイレクトする。
_c55_prepare_log() {
  _c55_run_seq=$((_c55_run_seq + 1))
  _c55_run_log="$_c55_fx/run-${_c55_run_seq}.log"
  : > "$_c55_run_log"
  _c55_run_log_prepared=1
}
_c55_wait_for_log() { # <fixed-needle> [max-ticks] [log-file]
  local needle="$1" max_ticks="${2:-160}" logf="${3:-$_c55_run_log}" i=0
  while [ "$i" -lt "$max_ticks" ]; do
    if [ -f "$logf" ] && grep -qF -- "$needle" "$logf" 2>/dev/null; then
      return 0
    fi
    sleep 0.05
    i=$((i + 1))
  done
  return 1
}
_c55_run() {
  if [ "$_c55_run_log_prepared" -eq 1 ]; then
    _c55_run_log_prepared=0
  else
    _c55_prepare_log
    _c55_run_log_prepared=0
  fi
  if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
    -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_WAIT_MAX_SECONDS \
    FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" \
    FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
    C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" \
    PATH="$_c55_fx/bin:$PATH" \
    "$@" > "$_c55_run_log" 2>&1; then RUN_RC=0; else RUN_RC=$?; fi
  RUN_OUT="$(cat "$_c55_run_log" 2>/dev/null || true)"
}

# 55-A: 別の全件ゲート終了後に自動で開始する
: > "$_c55_events"
: > "$_c55_fake_ps"
rm -f "$_c55_rec"
sleep 15 &
_c55_sl=$!
_c55_bg_pids="$_c55_sl"
_c55_lstart="$(ff_gate_ps_lstart "$_c55_sl")"
printf '%s\n' "$_c55_lstart" > "$_c55_mdir/${_c55_sl}"
printf 'label=tests/run-all.sh\ntree=%s\n' "$_c55_fx/repo" > "$_c55_mdir/${_c55_sl}.meta"
_c55_prepare_log
(
  if _c55_wait_for_log "${_c55_sl}:tests/run-all.sh" 160 "$_c55_run_log"; then
    printf 'BLOCKER_CLEARED\n' >> "$_c55_events"
    rm -f "$_c55_mdir/${_c55_sl}" "$_c55_mdir/${_c55_sl}.meta"
    kill "$_c55_sl" 2>/dev/null || true
  else
    printf 'SYNC_TIMEOUT\n' >> "$_c55_events"
  fi
) &
_c55_bg_pids="$_c55_bg_pids $!"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_kill_bg
expect_rc 0 "55-A: 先行ゲート終了後に自動開始して rc=0"
expect_has '完了を待っています' "55-A: 待機メッセージを出力"
expect_has '先行処理の終了を確認しました' "55-A: 再開メッセージを出力"
expect_has 'FIXTURE-C55-OK' "55-A: 待機後に suite を実行"
if [ "$(tr '\n' ',' < "$_c55_events")" = "BLOCKER_CLEARED,OK_RAN," ]; then
  ok "55-A: 先行ゲート解除の後から suite が始まった"
else
  bad "55-A: 実行順が不正（$(cat "$_c55_events")）"
fi
if [ -z "$(find "$_c55_wdir/waiting" "$_c55_wdir/active" -mindepth 1 2>/dev/null)" ]; then
  ok "55-A: 完了後に waiting / active マーカーを片付ける"
else
  bad "55-A: 完了後にマーカーが残存している"
fi

# 55-B: public-layout/verify.sh 終了後に自動開始する
: > "$_c55_events"
printf '4194301|1|bash /x/public-layout/verify.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "4194301:/x/public-layout/verify.sh" 160 "$_c55_run_log"; then
    printf 'PUBLIC_LAYOUT_CLEARED\n' >> "$_c55_events"
    : > "$_c55_fake_ps"
  else
    printf 'SYNC_TIMEOUT\n' >> "$_c55_events"
  fi
) &
_c55_bg_pids="$!"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_kill_bg
: > "$_c55_fake_ps"
expect_rc 0 "55-B: public-layout 終了後に自動開始して rc=0"
expect_has '4194301:/x/public-layout/verify\.sh' "55-B: 待機対象に public-layout を名指し"
expect_has 'FIXTURE-C55-OK' "55-B: public-layout 解除後に suite を実行"

# 55-B2: 同一 run-all.sh 祖先の兄弟 public-layout/verify.sh は誤検知しない（負の対照）
printf '4194301|4194399|bash /x/public-layout/verify.sh\n' > "$_c55_fake_ps"
_c55_run env C55_FAKE_ROOT_PID=4194399 C55_FAKE_ROOT_CMD="bash /shared/run-all.sh" \
  FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=2 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
: > "$_c55_fake_ps"
expect_rc 0 "55-B2: 同じ run-all.sh 祖先下の兄弟 public-layout では待たず rc=0"
expect_lacks '完了を待っています' "55-B2: 兄弟 public-layout で待たない"

# 55-C: リリース中マーカーおよび別 clone リリースプロセス終了後に自動開始する
: > "$_c55_events"
rm -rf "$_c55_gdir/ff-release-in-flight"
sleep 15 &
_c55_rel_sl=$!
_c55_bg_pids="$_c55_rel_sl"
mkdir -p "$_c55_gdir/ff-release-in-flight"
{
  printf 'token=c55tok\npid=%s\nhost=%s\nstarted=%s\nversion=1.2.3\n' \
    "$_c55_rel_sl" "$(hostname 2>/dev/null || echo unknown)" "$(date +%s)"
  printf 'lstart=%s\n' "$(ff_gate_ps_lstart "$_c55_rel_sl")"
} > "$_c55_gdir/ff-release-in-flight/info"
_c55_prepare_log
(
  if _c55_wait_for_log "release:${_c55_rel_sl}:scripts/release-dev-toolkit.sh" 160 "$_c55_run_log"; then
    printf 'RELEASE_CLEARED\n' >> "$_c55_events"
    rm -rf "$_c55_gdir/ff-release-in-flight"
    kill "$_c55_rel_sl" 2>/dev/null || true
  else
    printf 'SYNC_TIMEOUT\n' >> "$_c55_events"
  fi
) &
_c55_bg_pids="$_c55_bg_pids $!"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_kill_bg
rm -rf "$_c55_gdir/ff-release-in-flight"
expect_rc 0 "55-C: リリース終了後に自動開始して rc=0"
expect_has "release:${_c55_rel_sl}:scripts/release-dev-toolkit\\.sh" "55-C: 待機対象に release を名指し"
if [ "$(tr '\n' ',' < "$_c55_events")" = "RELEASE_CLEARED,OK_RAN," ]; then
  ok "55-C: リリース解除の後から suite が始まった"
else
  bad "55-C: リリース待機の順序が不正（$(cat "$_c55_events")）"
fi

# 55-C2: 別 clone の release-dev-toolkit.sh プロセスも追従 push 中を含め待機対象にする
: > "$_c55_events"
printf '4194305|1|bash /other-clone/scripts/release-dev-toolkit.sh\n' > "$_c55_fake_ps"
_c55_prepare_log
(
  if _c55_wait_for_log "release:4194305:/other-clone/scripts/release-dev-toolkit.sh" 160 "$_c55_run_log"; then
    printf 'CROSS_REL_CLEARED\n' >> "$_c55_events"
    : > "$_c55_fake_ps"
  else
    printf 'SYNC_TIMEOUT\n' >> "$_c55_events"
  fi
) &
_c55_bg_pids="$!"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=10 C55_EVENT_LOG="$_c55_events" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_kill_bg
: > "$_c55_fake_ps"
expect_rc 0 "55-C2: 別 clone の release-dev-toolkit.sh 終了後に自動開始して rc=0"
expect_has 'release:4194305:/other-clone/scripts/release-dev-toolkit\.sh' "55-C2: 別 clone の release プロセスを名指し"
if [ "$(tr '\n' ',' < "$_c55_events")" = "CROSS_REL_CLEARED,OK_RAN," ]; then
  ok "55-C2: 別 clone の release 解除後に suite が始まった"
else
  bad "55-C2: 別 clone release 待機の順序が不正（$(cat "$_c55_events")）"
fi

# 55-C3: 祖先の release-dev-toolkit.sh プロセスでは自己待機しない（負の対照）
_c55_run env C55_FAKE_ROOT_PID=4194398 C55_FAKE_ROOT_CMD="bash /anc/scripts/release-dev-toolkit.sh" \
  FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=2 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 0 "55-C3: 祖先の release プロセスでは待たず rc=0"
expect_lacks '完了を待っています' "55-C3: 祖先 release プロセスで待たない"

# 55-D: 自系譜（祖先）のリリースマーカーでは自己待機しない
rm -rf "$_c55_gdir/ff-release-in-flight"
mkdir -p "$_c55_gdir/ff-release-in-flight"
{
  printf 'token=self\npid=%s\nhost=%s\nstarted=%s\nversion=1.2.3\n' \
    "$$" "$(hostname 2>/dev/null || echo unknown)" "$(date +%s)"
  printf 'lstart=%s\n' "$(ff_gate_ps_lstart "$$")"
} > "$_c55_gdir/ff-release-in-flight/info"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=2 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
rm -rf "$_c55_gdir/ff-release-in-flight"
expect_rc 0 "55-D: 祖先の release マーカーでは自己待機せず rc=0"
expect_lacks '完了を待っています' "55-D: 祖先リリースで待たない"
expect_has 'FIXTURE-C55-OK' "55-D: 即座に suite を実行"

# 55-E: 待機上限超過時は相手を名指しして rc=2（suite・記録は走らない）
rm -f "$_c55_rec"
sleep 15 &
_c55_sl=$!
_c55_bg_pids="$_c55_sl"
printf '%s\n' "$(ff_gate_ps_lstart "$_c55_sl")" > "$_c55_mdir/${_c55_sl}"
printf 'label=tests/run-all.sh\ntree=%s\n' "$_c55_fx/repo" > "$_c55_mdir/${_c55_sl}.meta"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=1 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
rm -f "$_c55_mdir/${_c55_sl}" "$_c55_mdir/${_c55_sl}.meta"
_c55_kill_bg
expect_rc 2 "55-E: 上限超過時は rc=2 で停止"
expect_has '待機上限（1 秒）に達したため停止しました' "55-E: 上限超過メッセージを出力"
expect_has "${_c55_sl}:tests/run-all\\.sh" "55-E: 待っていた相手を名指しする"
# 名指しは上限超過の停止文より後ろでも確かめる。待機開始の ⏳ 行も相手を名指しするので、出力全体への
# 照合だけでは、停止文から名指しを落とす変異が ⏳ 行の出た回に通る（⏳ 行が出るかどうかは、上限 1 秒に
# 対する開始時刻の秒の位相で決まる）。
_c55_e_tail="${RUN_OUT#*待機上限（1 秒）に達したため停止しました}"
if [ "$_c55_e_tail" != "$RUN_OUT" ]; then
  case "$_c55_e_tail" in
    *"${_c55_sl}:tests/run-all.sh"*) ok "55-E: 上限超過の停止文の後ろで、待っていた相手を名指しする" ;;
    *) bad "55-E: 上限超過の停止文の後ろに、待っていた相手の名指しが無い" ;;
  esac
else
  bad "55-E: 上限超過の停止文が出力に無い（名指しの位置を確かめられない）"
fi
expect_lacks 'FIXTURE-C55-OK' "55-E: 上限超過時に suite を実行しない"
[ ! -e "$_c55_rec" ] && ok "55-E: 上限超過回は gate-record を作成しない" || bad "55-E: gate-record が作られた"
if [ -z "$(find "$_c55_wdir/waiting" "$_c55_wdir/active" -mindepth 1 2>/dev/null)" ]; then
  ok "55-E: 上限超過時に waiting / active マーカーを残さない"
else
  bad "55-E: 上限超過後にマーカーが残存"
fi

# 55-E2: 待機の sleep に入った時点でブロッカーを外し、次の走査までに時計を期限へ進める。
# 実時計の秒境界や、解除を担う別プロセスのスケジュールに依存させない。
_c55_e2_bin="$_c55_fx/e2-bin"
_c55_e2_slept="$_c55_fx/e2-slept"
mkdir -p "$_c55_e2_bin"
cat > "$_c55_e2_bin/date" <<'STUB'
#!/usr/bin/env bash
if [ "$#" -eq 1 ] && [ "$1" = '+%s' ]; then
  if [ -e "$C55_E2_SLEPT" ]; then
    printf '%s\n' "$((C55_E2_START + 1))"
  else
    # sleep へ到達しない退行でも、止めた時計で待ち続けない。
    real_now="$("$C55_REAL_DATE" +%s)" || exit 1
    [ "$real_now" -lt "$((C55_E2_START + 30))" ] || exit 1
    printf '%s\n' "$C55_E2_START"
  fi
  exit 0
fi
exec "$C55_REAL_DATE" "$@"
STUB
cat > "$_c55_e2_bin/sleep" <<'STUB'
#!/usr/bin/env bash
if [ "$#" -eq 1 ] && [ "$1" = 1 ] && [ -s "$C55_FAKE_PS_FILE" ]; then
  : > "$C55_FAKE_PS_FILE" && : > "$C55_E2_SLEPT"
  exit $?
fi
exec "$C55_REAL_SLEEP" "$@"
STUB
chmod +x "$_c55_e2_bin/date" "$_c55_e2_bin/sleep"
printf '4194306|1|bash /x/run-all.sh\n' > "$_c55_fake_ps"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=1 FF_RUN_ALL_WAIT_POLL_INTERVAL=5 \
  C55_E2_START="$(date +%s)" C55_E2_SLEPT="$_c55_e2_slept" \
  C55_REAL_DATE="$(command -v date)" C55_REAL_SLEEP="$(command -v sleep)" \
  PATH="$_c55_e2_bin:$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_has '完了を待っています' "55-E2: ブロッカーを検出して待機に入った"
if [ -f "$_c55_e2_slept" ] && [ ! -s "$_c55_fake_ps" ]; then
  ok "55-E2: 待機中にブロッカーを解除して時計を進めた"
else
  bad "55-E2: 待機中のブロッカー解除と時計の更新が成立しなかった"
fi
: > "$_c55_fake_ps"
expect_rc 2 "55-E2: 期限到達後にブロッカーが消えても開始せず rc=2 で停止"
expect_has '待機上限（1 秒）に達したため停止しました' "55-E2: 停止理由が待機上限の到達"
expect_lacks 'FIXTURE-C55-OK' "55-E2: 期限到達後の空きでは suite を実行しない"

# 55-F: 同時に 2 本の FF_RUN_ALL_WAIT=1 を起動しても ps 経由の相手・子孫を相互除外して直列完走する
_c55_ov="$_c55_fx/overlap.log"
_c55_lockf="$_c55_fx/inside.lock"
rm -f "$_c55_ov" "$_c55_lockf" "$_c55_fx/p1.log" "$_c55_fx/p2.log"
env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" \
  FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=60 FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_PAR_TAG="P1" C55_INSIDE_LOCK="$_c55_lockf" C55_OVERLAP_LOG="$_c55_ov" C55_WAIT_PEER_LOG="$_c55_fx/p2.log" \
  C55_SHOW_SIBLING_RUNNERS=1 C55_RUNNER_MATCH="$_c55_runner" \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/slow-probe.sh" > "$_c55_fx/p1.log" 2>&1 &
_c55_p1=$!
env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c55_rec" \
  FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=60 FF_RUN_ALL_WAIT_DIR="$_c55_wdir" FF_RUN_ALL_WAIT_POLL_INTERVAL=0.1 \
  C55_PAR_TAG="P2" C55_INSIDE_LOCK="$_c55_lockf" C55_OVERLAP_LOG="$_c55_ov" C55_WAIT_PEER_LOG="$_c55_fx/p1.log" \
  C55_SHOW_SIBLING_RUNNERS=1 C55_RUNNER_MATCH="$_c55_runner" \
  C55_FAKE_PS_FILE="$_c55_fake_ps" C55_REAL_PS="$_c55_real_ps" PATH="$_c55_fx/bin:$PATH" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/slow-probe.sh" > "$_c55_fx/p2.log" 2>&1 &
_c55_p2=$!
if wait "$_c55_p1" 2>/dev/null; then _c55_rc1=0; else _c55_rc1=$?; fi
if wait "$_c55_p2" 2>/dev/null; then _c55_rc2=0; else _c55_rc2=$?; fi
if [ "$_c55_rc1" -eq 0 ] && [ "$_c55_rc2" -eq 0 ]; then
  ok "55-F: 同時起動した 2 本の FF_RUN_ALL_WAIT=1 が相互待ちせず両方 rc=0 で完走"
else
  bad "55-F: 同時待機のいずれかが失敗（rc1=${_c55_rc1} rc2=${_c55_rc2}）"
  if [ "$_c55_rc1" -ne 0 ]; then
    printf '  55-F p1.log tail (rc=%s):\n' "$_c55_rc1" >&2
    tail -n 20 "$_c55_fx/p1.log" 2>/dev/null | sed 's/^/    /' >&2 || true
  fi
  if [ "$_c55_rc2" -ne 0 ]; then
    printf '  55-F p2.log tail (rc=%s):\n' "$_c55_rc2" >&2
    tail -n 20 "$_c55_fx/p2.log" 2>/dev/null | sed 's/^/    /' >&2 || true
  fi
fi
if grep -qF '完了を待っています' "$_c55_fx/p1.log" "$_c55_fx/p2.log" 2>/dev/null; then
  ok "55-F: 後続が実際に待機して順番待ちした"
else
  bad "55-F: 後続に待機ログが出ていない"
fi
if [ -f "$_c55_ov" ] && [ "$(grep -c '^ENTER:' "$_c55_ov" || true)" -eq 2 ] \
    && [ "$(grep -c '^LEAVE:' "$_c55_ov" || true)" -eq 2 ] \
    && [ "$(grep -c '^OVERLAP:' "$_c55_ov" || true)" -eq 0 ]; then
  ok "55-F: 2 本の実行区間が重ならず直列に並んだ"
else
  bad "55-F: 実行区間に重なりまたは欠落がある（$(cat "$_c55_ov" 2>/dev/null || true)）"
fi

# 55-G: 待機中（waiting）プロセスとその子孫サブシェルは非待機の並走停止・負荷警告に含めない
_c55_wchild_f="$_c55_fx/wchild.pid"
rm -f "$_c55_wchild_f"
bash -c 'sleep 20 & echo "$!" > "'"$_c55_wchild_f"'"; wait' &
_c55_wsl=$!
_c55_bg_pids="$_c55_wsl"
_c55_ww=0
while [ "$_c55_ww" -lt 30 ] && [ ! -s "$_c55_wchild_f" ]; do
  sleep 0.05
  _c55_ww=$((_c55_ww + 1))
done
_c55_wchild="$(cat "$_c55_wchild_f" 2>/dev/null || true)"
[ -n "$_c55_wchild" ] && _c55_bg_pids="$_c55_bg_pids $_c55_wchild"
mkdir -p "$_c55_wdir/waiting"
printf '%s\n' "$(ff_gate_ps_lstart "$_c55_wsl")" > "$_c55_wdir/waiting/${_c55_wsl}"
printf '%s|%s|bash /x/run-all.sh\n' "$_c55_wchild" "$_c55_wsl" > "$_c55_fake_ps"
_c55_run bash "$_c55_runner"
expect_rc 0 "55-G: waiting 祖先のサブシェル子プロセスも並走停止に数えず rc=0"
expect_has 'FIXTURE-C55-RUN-ALL' "55-G: run-all/verify.sh が実行される"
expect_has 'FIXTURE-C55-OK' "55-G: ok-probe が実行される"
expect_lacks '他ゲート .*run-all\.sh' "55-G: 起動時の負荷警告に待機側を混ぜない"

# 55-G2: waiting マーカーのない非待機兄弟プロセスは除外しない（負の対照）
sleep 20 &
_c55_nw=$!
_c55_bg_pids="$_c55_bg_pids $_c55_nw"
printf '%s|1|bash /x/run-all.sh\n' "$_c55_nw" > "$_c55_fake_ps"
_c55_run bash "$_c55_runner"
expect_rc 2 "55-G2: waiting マーカーのないプロセスは除外せず rc=2 で止まる"

# 55-H: 不正設定・symlink 待機領域は fail-closed rc=2
_c55_run env FF_RUN_ALL_WAIT=true \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 2 "55-H: FF_RUN_ALL_WAIT=true（明示スイート）は rc=2（fail-closed）"
expect_lacks 'FIXTURE-C55-OK' "55-H: 不正 FF_RUN_ALL_WAIT=true で suite を実行しない"
_c55_run env FF_RUN_ALL_WAIT=yes \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 2 "55-H: FF_RUN_ALL_WAIT=yes は rc=2（fail-closed）"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=0 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 2 "55-H: FF_RUN_ALL_WAIT_MAX_SECONDS=0 は rc=2（fail-closed）"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=abc \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 2 "55-H: FF_RUN_ALL_WAIT_MAX_SECONDS=abc は rc=2（fail-closed）"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=86401 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 2 "55-H: FF_RUN_ALL_WAIT_MAX_SECONDS=86401 は rc=2（fail-closed）"
ln -s "$_c55_wdir" "$_c55_fx/wait-link"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=3 FF_RUN_ALL_WAIT_DIR="$_c55_fx/wait-link" \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
rm -f "$_c55_fx/wait-link"
expect_rc 2 "55-H: symlink の FF_RUN_ALL_WAIT_DIR は rc=2（fail-closed）"
expect_lacks 'FIXTURE-C55-OK' "55-H: 不正待機領域で suite を実行しない"

# 55-K: 死んだ PID の残骸 start.lock は自動回収し、生存中 start.lock は過剰回収しない
rm -rf "$_c55_wdir/waiting" "$_c55_wdir/active" "$_c55_wdir/start.lock"
: > "$_c55_fake_ps"
_c55_kill_bg
sleep 0 &
_c55_dead=$!
wait "$_c55_dead" 2>/dev/null || true
mkdir -p "$_c55_wdir/start.lock"
printf 'token=deadtok\npid=%s\nlstart=Thu Jan  1 00:00:00 1970\nstarted=1\n' "$_c55_dead" > "$_c55_wdir/start.lock/info"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=5 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 0 "55-K: 死んだ PID の start.lock を回収して rc=0"
[ ! -e "$_c55_wdir/start.lock" ] && [ ! -e "$_c55_wdir/start-reclaim.lock" ] && ok "55-K: 回収後の start.lock と start-reclaim.lock が解放されている" || bad "55-K: ロックが残存している"

mkdir -p "$_c55_wdir/start.lock" "$_c55_wdir/start-reclaim.lock"
printf 'token=deadtok\npid=%s\nlstart=Thu Jan  1 00:00:00 1970\nstarted=1\n' "$_c55_dead" > "$_c55_wdir/start.lock/info"
printf 'token=deadrel\npid=%s\nlstart=Thu Jan  1 00:00:00 1970\nstarted=1\n' "$_c55_dead" > "$_c55_wdir/start-reclaim.lock/info"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=5 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
expect_rc 0 "55-K: 死んだ PID の start-reclaim.lock 残骸も回収して rc=0"
[ ! -e "$_c55_wdir/start.lock" ] && [ ! -e "$_c55_wdir/start-reclaim.lock" ] && ok "55-K: start-reclaim.lock 回収後に残存ロックがない" || bad "55-K: start-reclaim.lock が残存している"

sleep 15 &
_c55_alive_lk=$!
_c55_bg_pids="$_c55_alive_lk"
mkdir -p "$_c55_wdir/start.lock"
printf 'token=livetok\npid=%s\nlstart=%s\nstarted=1\n' \
  "$_c55_alive_lk" "$(ff_gate_ps_lstart "$_c55_alive_lk")" > "$_c55_wdir/start.lock/info"
_c55_run env FF_RUN_ALL_WAIT=1 FF_RUN_ALL_WAIT_MAX_SECONDS=1 \
  bash "$_c55_runner" "$_c55_fx/repo/tests/ok-probe/verify.sh"
_c55_kill_bg
rm -rf "$_c55_wdir/start.lock"
expect_rc 2 "55-K: 生存中 PID の start.lock は 60 秒経過扱いでも過剰回収せず rc=2"
expect_has 'start-lock:' "55-K: start-lock 待機中の理由を名指し"

# 55-K2: 競合した mkdir が、作れていないのに rc 0 で終わる環境（uutils。Issue `#3438`）でも、先に取られたロックを取った
# ことにしない。ロックを作る 4 か所を 1 つずつ通す
# shellcheck source=../../lib/blind-mkdir.sh
. "$TESTS_DIR/lib/blind-mkdir.sh"
_c55_bl="$_c55_fx/blind-mkdir"
ff_blind_mkdir_write "$_c55_bl" || bad "55-K2: mkdir の代役を作れない"
# 残骸を片付けた直後に、別のプロセスが先に取る / 回収用ロックを取る間に、元の持ち主が start.lock を放す
printf '%s\n' '#!/bin/sh' '/bin/rm "$@"; rc=$?' \
  'case "$*" in *start.lock.reclaim.*) /bin/mv "$C55_LK_DIR/next.lock" "$C55_LK_DIR/start.lock" 2>/dev/null ;; esac' 'exit "$rc"' > "$_c55_bl/rm"
printf '%s\n' '#!/bin/sh' '[ ! -e "$C55_LK_DIR/drop" ] || /bin/rm -rf "$C55_LK_DIR/start.lock" "$C55_LK_DIR/drop"' 'exec /bin/date "$@"' > "$_c55_bl/date"
chmod +x "$_c55_bl/rm" "$_c55_bl/date"
_c55_lk_put() { # <ロックの名前> <live|dead>
  local pid="$$" ls="Thu Jan  1 00:00:00 1970"
  if [ "$2" = live ]; then ls="$(ff_gate_ps_lstart "$pid")" || bad "55-K2: ps で開始時刻を読めない"; else pid="$_c55_dead"; fi
  mkdir -p "$_c55_wdir/$1" && printf 'token=%s\npid=%s\nlstart=%s\nstarted=1\n' "$2" "$pid" "$ls" > "$_c55_wdir/$1/info"
}
_c55_lk_try() { # 取得を 1 回試し、「rc・start.lock の持ち主・回収用ロックの持ち主」を _c55_lk へ入れる
  local rc=0
  ( export C55_LK_DIR="$_c55_wdir"; PATH="$_c55_bl:$PATH" FF_RUN_ALL_WAIT_DIR="$_c55_wdir"; ff_gate_wait_lock_acquire ) || rc=$?
  _c55_lk="$rc:$(_ff_gate_lock_read_tok "$_c55_wdir/start.lock/info"):$(_ff_gate_lock_read_tok "$_c55_wdir/start-reclaim.lock/info")"
  rm -rf "$_c55_wdir"/start.lock* "$_c55_wdir"/start-reclaim.lock* "$_c55_wdir/next.lock"
}
_c55_lk_check() { # <ラベル> <期待>
  if [ "$_c55_lk" = "$2" ]; then ok "55-K2: $1"; else bad "55-K2: $1（期待 [$2]・実際 [$_c55_lk]）"; fi
}
rm -rf "$_c55_wdir"/start.lock* "$_c55_wdir"/start-reclaim.lock*
_c55_lk_put start.lock live
_c55_lk_try
_c55_lk_check "生存中の start.lock を取ったことにしない" 1:live:
_c55_lk_put start.lock dead; _c55_lk_put start-reclaim.lock live
_c55_lk_try
_c55_lk_check "生存中の回収用ロックを取ったことにしない" 1:dead:live
_c55_lk_put start.lock dead; _c55_lk_put next.lock live
_c55_lk_try
_c55_lk_check "残骸の回収の直後に先に取られた start.lock を取ったことにしない" 1:live:
# 確かめてから作るまでに外部のコマンドが挟まらないので、競合を代役で起こせない。外部の mkdir を使わないことを見る
printf '%s\n' '#!/bin/sh' 'echo "$*" >> "$C55_LK_DIR/mkdir.log"' 'exec /bin/mkdir "$@"' > "$_c55_bl/mkdir"
_c55_lk_put start.lock dead; : > "$_c55_wdir/drop"
_c55_lk_try
case "$_c55_lk" in
  0:?*:) _c55_lk="取れた:$(grep -c 'start[a-z-]*\.lock' "$_c55_wdir/mkdir.log" || true):$(grep -c '^-p' "$_c55_wdir/mkdir.log" || true)" ;;
esac
_c55_lk_check "回収用ロックを取る間に放された start.lock を、外部の mkdir を使わずに取る" 取れた:0:1
rm -f "$_c55_wdir/mkdir.log"

suite_cases_source "$SCRIPT_DIR/cases" startup-wait-recovery.sh
rm -rf "$_c55_fx"
fi
if [ "$_c55_recovery_ready" -eq 0 ]; then
  suite_cases_source_setup "$SCRIPT_DIR/cases" startup-wait-recovery.sh
fi

# suite-cases-end: startup-wait.sh
