# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する

echo ""
echo "== case 42: base の鮮度が原因の赤は failed の内訳として別行で名指しする（赤のまま） =="

# 並行して default branch が進む環境では、ブランチが古くなった瞬間に「base が HEAD の祖先」を
# 要求する検査が落ちる。その赤は変更の是非を語らないのに、従来は変更起因の赤と同じ形で出ていた。
# 分類だけを変え、**赤であることは変えない**（古い base で判定を諦めて skip へ倒すのは fail-open）。
run_runner "$FIXTURES/stale/verify.sh" "$FIXTURES/pass/verify.sh"
expect_rc nz "鮮度由来の赤でも従来どおり非 0 で終わる（skip へ倒さない）"
expect_has '^✗ failed: .*stale' "鮮度の suite は failed 一覧からも外さない（赤は赤のまま・名指しまで固定する）"
expect_has '^✗ stale (base が先行しているための赤を含む): ' "鮮度由来を別行で名指しする"
# サマリー行の指定インデント（2 スペース）まで固定する。fixture 側は復旧手段を出さないので、
# ここが一致するのはランナーが出した行だけである（fixture が同じ文言を出すと変異を吸収する）。
expect_has '^  取り込んでから回し直してください: git merge ' "取り込む側の復旧手段（merge）を出す"
expect_has '^  取り込んでから回し直してください: .*git rebase ' "履歴を畳む側の復旧手段（rebase）も同じ行に出す"
expect_has '取り込んでも同じ suite が赤いままなら、それは変更起因の赤です' "取り込んでも赤なら変更起因だと言い切る（鮮度で片付けさせない）"
expect_has '^FIXTURE-PASS-EXECUTED$' "鮮度の赤は後続 suite の実行を止めない"

# 変更起因の赤しか無い回に鮮度の行を出さない（正常系で毎回警告し続けない）。
run_runner "$FIXTURES/fail/verify.sh"
expect_rc nz "変更起因の赤は従来どおり非 0"
expect_lacks '^✗ stale ' "鮮度マーカーの無い赤では stale 行を出さない"
expect_lacks '取り込んでから回し直してください' "鮮度の案内も出さない"

# 緑の回にも出さない。
run_runner "$FIXTURES/pass/verify.sh"
expect_rc 0 "緑の回は従来どおり rc=0"
expect_lacks '^✗ stale ' "緑の回に stale 行を出さない"

# 行頭マーカーだけを拾う（部分 skip と同じ境界）。**非 0 で終わり、かつインデント付きで**
# 鮮度マーカーを引用しただけの suite は分類しない — この repo の標準ダンプ書式（`sed 's/^/    | /'`）
# は他 suite の出力をそのまま引用するので、部分一致へ緩むと変更起因の赤が鮮度として報告される。
run_runner "$FIXTURES/stale-indented/verify.sh"
expect_rc nz "インデント付き引用の suite も従来どおり赤"
expect_lacks '^✗ stale ' "インデント付きの鮮度マーカーは分類に使わない（行頭アンカー）"

# 鮮度マーカーを出しながら緑で終わる = 判定を諦めた fail-open。passed に数えつつ 1 行 fail-loud する。
run_runner "$FIXTURES/stale-green/verify.sh"
expect_rc 0 "緑で終わった suite の終了コードは変えない"
expect_lacks '^✗ stale ' "緑の suite は stale バケットへ入れない（STALE は FAILED の部分集合）"
expect_has '鮮度マーカーを出しながら緑で終わりました' "鮮度マーカー付きの緑は fail-loud する（分類は skip 経路ではない）"

# 既定は並列実行。分類が逐次経路にしか無いと、実運用では一度も出ない。
RUN_JOBS=2 run_runner "$FIXTURES/stale/verify.sh" "$FIXTURES/pass/verify.sh"
expect_rc nz "並列経路でも鮮度由来の赤は非 0"
expect_has '^✗ stale (base が先行しているための赤を含む): ' "並列経路でも鮮度バケットへ分類する"

run_runner "$FIXTURES/partial-skip/verify.sh"
expect_lacks '^✗ stale ' "鮮度と無関係な suite を巻き込まない"

echo ""
echo "== case 54: 実行集合に tests/run-all/verify.sh を含む場合の並走早期停止と残骸マーカー回収 =="

if ! command -v git >/dev/null 2>&1; then
  bad "case 54: git が無いため隔離 repo 検証を実行できない"
else
_c54_fx="$RUN_WORK/ff-run-all-concurrent-stop"
rm -rf "$_c54_fx"
mkdir -p "$_c54_fx/repo/tests/run-all" "$_c54_fx/repo/tests/other-probe" "$_c54_fx/repo/tests/lib" "$_c54_fx/repo/scripts" "$_c54_fx/bin"
_c54_rec="$_c54_fx/gate-record"
cat > "$_c54_fx/repo/tests/run-all/verify.sh" <<'PROBE'
#!/usr/bin/env bash
echo "FIXTURE-C54-RUN-ALL-EXECUTED"
exit 0
PROBE
cat > "$_c54_fx/repo/tests/other-probe/verify.sh" <<'PROBE'
#!/usr/bin/env bash
if false; then
  echo "○ skip: material"
  exit 0
fi
echo "FIXTURE-C54-OTHER-EXECUTED"
exit 0
PROBE
chmod +x "$_c54_fx/repo/tests/run-all/verify.sh" "$_c54_fx/repo/tests/other-probe/verify.sh"
awk '
  /^  SCRIPTS=\($/ {
    print
    print "    \"$SCRIPT_DIR/run-all/verify.sh\""
    print "    \"$SCRIPT_DIR/other-probe/verify.sh\""
    in_scripts = 1
    next
  }
  in_scripts && /^  \)$/ { in_scripts = 0; print; next }
  in_scripts { next }
  /^REQUIRED_SUITES=\($/ {
    print
    print "  other-probe"
    in_required = 1
    next
  }
  in_required && /^\)$/ { in_required = 0; print; next }
  in_required { next }
  /^MISS_PROBE_BASELINE=\($/ {
    print
    print "  run-all"
    print "  other-probe"
    in_baseline = 1
    next
  }
  in_baseline && /^\)$/ { in_baseline = 0; print; next }
  in_baseline { next }
  { print }
' "$RUNNER" > "$_c54_fx/repo/tests/run-all.sh"
cp "$TESTS_DIR/lib/gate-in-flight.sh" "$_c54_fx/repo/tests/lib/gate-in-flight.sh"
if [ -f "$TESTS_DIR/lib/utf8-locale.sh" ]; then
  cp "$TESTS_DIR/lib/utf8-locale.sh" "$_c54_fx/repo/tests/lib/utf8-locale.sh"
fi
cp "$TESTS_DIR/../scripts/record-gate-head.sh" "$_c54_fx/repo/scripts/record-gate-head.sh"

_dg_git -C "$_c54_fx/repo" init -q . >/dev/null 2>&1 || true
_dg_git -C "$_c54_fx/repo" add -A >/dev/null 2>&1 || true
_dg_git -C "$_c54_fx/repo" commit -qm "c54-init" >/dev/null 2>&1 || true

_c54_real_ps="$(command -v ps)"
cat > "$_c54_fx/bin/ps" <<'STUB'
#!/usr/bin/env bash
real_ps="${C54_REAL_PS:?}"
if [ "${1:-}" = "-o" ]; then
  exec "$real_ps" "$@"
fi
if [ "${1:-}" = "-ww" ] && [ "${2:-}" = "-eo" ]; then
  case "${C54_GRAPH:-clean}" in
    fail) exit 1 ;;
  esac
  pid="$PPID"
  i=0
  while [ "$i" -lt 6 ] && [ -n "$pid" ] && [ "$pid" != 0 ] && [ "$pid" != 1 ]; do
    printf "%s 1 bash verify.sh\n" "$pid"
    pid="$("$real_ps" -o ppid= -p "$pid" 2>/dev/null | tr -d "[:space:]")" || exit 1
    i=$((i + 1))
  done
  if [ "${C54_GRAPH:-clean}" = "independent" ]; then
    printf "%s 1 bash /x/run-all.sh\n" "${C54_SLEEPER_PID:?}"
  fi
  exit 0
fi
if [ "${1:-}" = "-ww" ] && [ "${2:-}" = "-o" ] && [ "${3:-}" = "args=" ] && [ "${4:-}" = "-p" ]; then
  if [ "${5:-}" = "${C54_SLEEPER_PID:-}" ] && [ "${C54_GRAPH:-clean}" = "independent" ]; then
    printf "%s\n" "bash /x/run-all.sh"
    exit 0
  fi
  exit 1
fi
exec "$real_ps" "$@"
STUB
chmod +x "$_c54_fx/bin/ps"

_c54_runner="$_c54_fx/repo/tests/run-all.sh"
_c54_run() {
  local graph="$1"; shift
  if RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
    -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_WAIT_MAX_SECONDS -u FF_RUN_ALL_WAIT_POLL_INTERVAL \
    FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c54_rec" FF_RUN_ALL_WAIT_DIR="$_c54_fx/wait" \
    C54_GRAPH="$graph" C54_SLEEPER_PID=4194303 C54_REAL_PS="$_c54_real_ps" \
    PATH="$_c54_fx/bin:$PATH" \
    bash "$_c54_runner" "$@" 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
}

rm -f "$_c54_rec"
_c54_run independent
expect_rc 2 "54-A: 既定一覧（run-all/verify.sh を含む）で他ゲート並走時は rc=2 で停止"
expect_has '判定不能: 別の全件ゲートが動いています' "54-A: 判定不能メッセージを出力"
expect_has '4194303:/x/run-all\.sh' "54-A: 並走プロセス PID とスクリプト名を名指し"
expect_has 'pgrep -f' "54-A: 復帰手順に誤判定注意の案内を含む"
expect_lacks 'FIXTURE-C54-RUN-ALL-EXECUTED' "54-A: run-all/verify.sh を 1 件も実行しない"
expect_lacks 'FIXTURE-C54-OTHER-EXECUTED' "54-A: 他 suite も 1 件も実行しない"
expect_lacks '^suites: total=' "54-A: サマリーを出さない"
[ ! -e "$_c54_rec" ] && ok "54-A: 停止回は gate-record を作成しない" || bad "54-A: 停止回が gate-record を作成した"

rm -f "$_c54_rec"
_c54_run independent "$_c54_fx/repo/tests/other-probe/verify.sh"
expect_rc 0 "54-B: run-all/verify.sh を含まない部分実行は並走時でも警告のみで続行する"
expect_has 'FIXTURE-C54-OTHER-EXECUTED' "54-B: 部分実行では対象 suite が実行される"
expect_has '起動時の負荷:' "54-B: 並走負荷の警告を出す"

rm -f "$_c54_rec"
_c54_run independent "$_c54_fx/repo/tests/run-all/verify.sh"
expect_rc 2 "54-C: 明示指定に run-all/verify.sh を含むときは並走時に rc=2 で停止"
expect_lacks 'FIXTURE-C54-RUN-ALL-EXECUTED' "54-C: 明示指定でも 1 件も実行しない"

rm -f "$_c54_rec"
_c54_run fail
expect_rc 2 "54-D: run-all/verify.sh を含む実行でプロセス一覧取得失敗時は rc=2 で停止"
expect_has '判定不能: プロセス一覧を取得できない' "54-D: プロセス取得不能の理由を出す"
expect_lacks 'FIXTURE-C54-RUN-ALL-EXECUTED' "54-D: 1 件も実行しない"
[ ! -e "$_c54_rec" ] && ok "54-D: プロセス取得不能時は gate-record を作成しない" || bad "54-D: gate-record が作られた"

_c54_mdir="$_c54_fx/repo/.git/ff-dev-toolkit/run-all-in-flight"
mkdir -p "$_c54_mdir"
printf 'Thu Jan  1 00:00:00 1970\n' > "$_c54_mdir/999999"
printf 'label=dead\ntree=%s\n' "$_c54_fx/repo" > "$_c54_mdir/999999.meta"
printf 'Thu Jan  1 00:00:00 1970\n' > "$_c54_mdir/$$"
printf 'label=reused\ntree=%s\n' "$_c54_fx/repo" > "$_c54_mdir/$$.meta"
rm -f "$_c54_rec"
_c54_run clean
expect_rc 0 "54-E: 死んだ PID と再利用 PID の残骸マーカーを自動回収して実行を完了する"
expect_has 'FIXTURE-C54-RUN-ALL-EXECUTED' "54-E: 残骸掃除後に全 suite が走る"
[ ! -e "$_c54_mdir/999999" ] && [ ! -e "$_c54_mdir/$$" ] \
  && ok "54-E: 非生存・PID 再利用の残骸マーカーを自動削除した" \
  || bad "54-E: 残骸マーカーが削除されていない"

sleep 30 &
_c54_sl_pid=$!
_c54_sl_start="$(LC_ALL=C TZ=UTC0 "$_c54_real_ps" -o lstart= -p "$_c54_sl_pid" 2>/dev/null || true)"
if [ -n "$_c54_sl_start" ]; then
  printf '%s\n' "$_c54_sl_start" > "$_c54_mdir/$_c54_sl_pid"
  printf 'label=live-marker-probe\ntree=%s\n' "$_c54_fx/repo" > "$_c54_mdir/${_c54_sl_pid}.meta"
  _c54_run clean
  expect_rc 2 "54-F: 独立した生存マーカー（lstart 一致）があれば ps に未検出でも rc=2 で停止"
  expect_has 'live-marker-probe' "54-F: 生存マーカーのラベルを名指しする"
  expect_lacks 'FIXTURE-C54-RUN-ALL-EXECUTED' "54-F: suite を実行しない"
else
  bad "54-F: テスト用スリーププロセスの lstart を取得できない"
fi
kill "$_c54_sl_pid" 2>/dev/null || true
wait "$_c54_sl_pid" 2>/dev/null || true
rm -f "$_c54_mdir/${_c54_sl_pid}" "$_c54_mdir/${_c54_sl_pid}.meta"

# 54-G: tests/run-all 配下を cwd にして ../run-all.sh ./verify.sh で呼んでも早期停止する
_c54_g_rc=0
_c54_g_out="$(cd "$_c54_fx/repo/tests/run-all" && env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_DIRTY \
  FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c54_rec" \
  C54_GRAPH="independent" C54_SLEEPER_PID=4194303 C54_REAL_PS="$_c54_real_ps" \
  PATH="$_c54_fx/bin:$PATH" bash ../run-all.sh ./verify.sh 2>&1)" || _c54_g_rc=$?
[ "$_c54_g_rc" -eq 2 ] && ok "54-G: tests/run-all から ./verify.sh 指定時も rc=2 で早期停止する" || bad "54-G: rc=$_c54_g_rc out=$_c54_g_out"

# 54-H: run-all-in-flight が symlink のときは安全側（rc=2）で止める
_c54_real_mdir="$_c54_mdir"
rm -rf "$_c54_mdir"
ln -s /nonexistent "$_c54_mdir"
_c54_run clean
expect_rc 2 "54-H: symlink 化した run-all-in-flight ディレクトリでは判定不能 rc=2 で停止する"
rm -f "$_c54_mdir"
mkdir -p "$_c54_real_mdir"

# 54-I: SIGTERM 中断時に走行中マーカーと .meta を即時回収する（EXIT trap 無し維持）
# TERM はマーカーの出現に加えて suite（sleep-probe）の起動の印を待ってから送る。run-all.sh は
# マーカーを作った後に INT / TERM の trap を置き、suite はその後に起動するので、印が在れば trap は
# 設置済み。マーカーの出現だけで送ると、作成から trap 設置までの隙間に届いた回は既定動作で死んで
# マーカーが残り、偽の赤になる（Issue `#2878`。出現直後に送る診断では 20/20 回が suite 未起動のまま残存）。
cat > "$_c54_fx/repo/tests/sleep-probe.sh" <<'SLPROBE'
#!/usr/bin/env bash
: > "${0%.sh}.started"
printf 'SLEEP_STARTED\n'
sleep 30
SLPROBE
chmod +x "$_c54_fx/repo/tests/sleep-probe.sh"
_c54_started="$_c54_fx/repo/tests/sleep-probe.started"
rm -f "$_c54_fx/term.log" "$_c54_started"
env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED \
  -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_WAIT_MAX_SECONDS -u FF_RUN_ALL_WAIT_POLL_INTERVAL \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_JOBS=1 FF_GATE_RECORD_FILE="$_c54_rec" FF_RUN_ALL_WAIT_DIR="$_c54_fx/wait" \
  C54_GRAPH="clean" C54_REAL_PS="$_c54_real_ps" PATH="$_c54_fx/bin:$PATH" \
  bash "$_c54_runner" "$_c54_fx/repo/tests/sleep-probe.sh" > "$_c54_fx/term.log" 2>&1 &
_c54_term_pid=$!
_c54_w=0
while [ "$_c54_w" -lt 100 ] && { [ ! -e "$_c54_mdir/${_c54_term_pid}" ] || [ ! -e "$_c54_started" ]; }; do
  sleep 0.1
  _c54_w=$((_c54_w + 1))
done
if [ -e "$_c54_mdir/${_c54_term_pid}" ] && [ -e "$_c54_started" ]; then
  kill -TERM "$_c54_term_pid" 2>/dev/null || true
  if wait "$_c54_term_pid" 2>/dev/null; then _c54_term_rc=0; else _c54_term_rc=$?; fi
  if [ ! -e "$_c54_mdir/${_c54_term_pid}" ] && [ ! -e "$_c54_mdir/${_c54_term_pid}.meta" ]; then
    ok "54-I: SIGTERM 中断時に走行中マーカーと .meta を即時削除する"
  else
    bad "54-I: SIGTERM 中断後もマーカーが残存している"
  fi
  # マーカーは正常終了の後片付けでも消える。TERM を無視して suite を完走させた回（trap '' TERM など）を
  # 上の検査は区別できないので、trap が TERM を再送出して終了した（128 + 15）ことも確かめる。
  if [ "$_c54_term_rc" -eq 143 ]; then
    ok "54-I: run-all は TERM で終了した（rc=143。suite を完走させた正常終了ではない）"
  else
    bad "54-I: run-all が TERM で終了していない（rc=${_c54_term_rc}。期待は 143）"
  fi
else
  kill "$_c54_term_pid" 2>/dev/null || true
  wait "$_c54_term_pid" 2>/dev/null || true
  bad "54-I: TERM 検証用 run-all のマーカー設置と suite の起動を確認できなかった"
fi
rm -f "$_c54_fx/repo/tests/sleep-probe.sh" "$_c54_started" "$_c54_fx/term.log"

# 54-J: 並列モード（FF_RUN_ALL_JOBS=2）でも SIGTERM 時に実行中の子 suite を止め、完了後にマーカーを回収する
cat > "$_c54_fx/repo/tests/sleep-par.sh" <<SLPAR
#!/usr/bin/env bash
printf '%s\n' "\$\$" > "${_c54_fx}/par-child.pid"
sleep 30
SLPAR
chmod +x "$_c54_fx/repo/tests/sleep-par.sh"
rm -f "$_c54_fx/par-child.pid" "$_c54_fx/par.log"
env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED \
  -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_WAIT_MAX_SECONDS -u FF_RUN_ALL_WAIT_POLL_INTERVAL \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_JOBS=2 FF_GATE_RECORD_FILE="$_c54_rec" FF_RUN_ALL_WAIT_DIR="$_c54_fx/wait" \
  C54_GRAPH="clean" C54_REAL_PS="$_c54_real_ps" PATH="$_c54_fx/bin:$PATH" \
  bash "$_c54_runner" "$_c54_fx/repo/tests/sleep-par.sh" "$_c54_fx/repo/tests/other-probe/verify.sh" > "$_c54_fx/par.log" 2>&1 &
_c54_par_pid=$!
_c54_w=0
while [ "$_c54_w" -lt 60 ] && { [ ! -e "$_c54_mdir/${_c54_par_pid}" ] || [ ! -s "$_c54_fx/par-child.pid" ]; }; do
  sleep 0.1
  _c54_w=$((_c54_w + 1))
done
if [ -e "$_c54_mdir/${_c54_par_pid}" ] && [ -s "$_c54_fx/par-child.pid" ]; then
  _c54_cpid="$(cat "$_c54_fx/par-child.pid" 2>/dev/null || true)"
  kill -TERM "$_c54_par_pid" 2>/dev/null || true
  if wait "$_c54_par_pid" 2>/dev/null; then _c54_par_rc=0; else _c54_par_rc=$?; fi
  sleep 0.1
  if [ ! -e "$_c54_mdir/${_c54_par_pid}" ] && [ ! -e "$_c54_mdir/${_c54_par_pid}.meta" ]; then
    ok "54-J: 並列モードの SIGTERM 後も走行中マーカーと .meta を即時回収する"
  else
    bad "54-J: 並列モード SIGTERM 後もマーカーが残存している"
  fi
  # 54-I と同じ理由で、TERM を無視して子 suite の完了まで走った回（マーカーも子も正常終了で消える）を区別する。
  if [ "$_c54_par_rc" -eq 143 ]; then
    ok "54-J: 並列モードの run-all は TERM で終了した（rc=143）"
  else
    bad "54-J: 並列モードの run-all が TERM で終了していない（rc=${_c54_par_rc}。期待は 143）"
  fi
  if [ -n "$_c54_cpid" ] && ! kill -0 "$_c54_cpid" 2>/dev/null; then
    ok "54-J: 並列実行中の子 suite（PID ${_c54_cpid}）も TERM で停止した"
  else
    [ -n "$_c54_cpid" ] && kill -KILL "$_c54_cpid" 2>/dev/null || true
    bad "54-J: 親だけ終了し、バックグラウンドの子 suite（PID ${_c54_cpid}）が生き残った"
  fi
else
  kill "$_c54_par_pid" 2>/dev/null || true
  wait "$_c54_par_pid" 2>/dev/null || true
  bad "54-J: 並列 TERM 検証用 suite の起動・マーカー設置を確認できなかった"
fi
rm -f "$_c54_fx/repo/tests/sleep-par.sh" "$_c54_fx/par-child.pid" "$_c54_fx/par.log"

# 54-K: 上限で止めた suite の回し直し中も、54-J と同じく TERM で suite ごとすぐに止まる（Issue `#3386`）。
# trap が suite の終了まで遅れる実装でも rc は 143 なので、回し直した suite が完走した印（end）でも見る。
cat > "$_c54_fx/repo/tests/sleep-rerun.sh" <<'SLRERUN'
#!/usr/bin/env bash
log="${0%.sh}.log"
echo "$$" >> "$log"
if [ "$(grep -c . "$log")" = 1 ]; then sleep 15; else sleep 4; fi
echo end >> "$log"
SLRERUN
chmod +x "$_c54_fx/repo/tests/sleep-rerun.sh"
_c54_log="$_c54_fx/repo/tests/sleep-rerun.log"
rm -f "$_c54_log"
sed 's/^SUITE_DEFAULT_SECONDS=1800$/SUITE_DEFAULT_SECONDS=6/' "$_c54_runner" > "$_c54_fx/repo/tests/run-all-short.sh"
env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_CHANGED \
  -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_WAIT_MAX_SECONDS -u FF_RUN_ALL_WAIT_POLL_INTERVAL \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_JOBS=2 FF_GATE_RECORD_FILE="$_c54_rec" FF_RUN_ALL_WAIT_DIR="$_c54_fx/wait" \
  FF_RUN_ALL_ELAPSED_RECORD="$_c54_fx/elapsed" \
  C54_GRAPH="clean" C54_REAL_PS="$_c54_real_ps" PATH="$_c54_fx/bin:$PATH" \
  bash "$_c54_fx/repo/tests/run-all-short.sh" "$_c54_fx/repo/tests/sleep-rerun.sh" \
  "$_c54_fx/repo/tests/other-probe/verify.sh" > /dev/null 2>&1 &
_c54_par_pid=$!
_c54_w=0
_c54_cpid=""
while [ "$_c54_w" -lt 150 ] && [ -z "$_c54_cpid" ]; do
  sleep 0.1
  _c54_cpid="$(sed -n 2p "$_c54_log" 2>/dev/null || true)"
  _c54_w=$((_c54_w + 1))
done
kill -TERM "$_c54_par_pid" 2>/dev/null || true
if wait "$_c54_par_pid" 2>/dev/null; then _c54_par_rc=0; else _c54_par_rc=$?; fi
if [ -n "$_c54_cpid" ] && [ "$_c54_par_rc" -eq 143 ] && ! kill -0 "$_c54_cpid" 2>/dev/null \
  && ! grep -q '^end$' "$_c54_log"; then
  ok "54-K: 回し直し中の TERM でも、suite（PID ${_c54_cpid}）の終了を待たずに止まる"
else
  bad "54-K: 回し直し中の TERM ですぐに止まらない（rc=${_c54_par_rc}、記録: $(tr '\n' ' ' < "$_c54_log" 2>/dev/null)）"
  if [ -n "$_c54_cpid" ]; then kill -KILL "$_c54_cpid" 2>/dev/null || true; fi
fi
rm -f "$_c54_fx/repo/tests/sleep-rerun.sh" "$_c54_log" "$_c54_fx/repo/tests/run-all-short.sh"

awk '
  /^  ff_startup_stop_if_concurrent$/ { print "  :"; next }
  { print }
' "$_c54_runner" > "$_c54_fx/run-all.mut.sh"
mv "$_c54_fx/run-all.mut.sh" "$_c54_runner"
_dg_git -C "$_c54_fx/repo" add -A >/dev/null 2>&1 || true
_dg_git -C "$_c54_fx/repo" commit -qm "c54-mut" >/dev/null 2>&1 || true
_c54_run independent
expect_rc 0 "54-M: 早期停止を無効化した変異は並走下でも rc=0 で通過する（54-A の検出力対照）"
expect_has 'FIXTURE-C54-RUN-ALL-EXECUTED' "54-M: 変異では suite が実際に走る"

rm -rf "$_c54_fx"
fi

# suite-cases-end: startup-staleness-and-concurrency.sh
