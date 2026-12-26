# shellcheck shell=bash
# RUN_RC は source 元の expect_rc が参照する
# shellcheck disable=SC2034
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# case 61: 監視を外した変異でも検査自体は終わるよう、止まる役にも有限の sleep を使う。
# 上限で止めた suite は最後に 1 回だけ回し直されるので（Issue `#3386`）、PID は追記して両方の回を見る。

echo "== case 61: suite の経過時間の上限と子孫の回収・回し直し =="
_limit_dir="$RUN_WORK/suite-timeout"
mkdir -p "$_limit_dir/stuck" "$_limit_dir/neighbor"
printf '%s\n' \
  'echo STUCK-START' \
  'echo "$$" >>"$0.pid"' \
  'bash "${0%/*}/child" & wait' >"$_limit_dir/stuck/verify.sh"
printf '%s\n' \
  'trap "" TERM' \
  'echo "$$" >>"$0.pid"' \
  'sleep 15 & echo "$!" >>"$0.grandchild"' \
  'wait' >"$_limit_dir/stuck/child"
printf '%s\n' 'sleep 3' 'echo NEIGHBOR-DONE' >"$_limit_dir/neighbor/verify.sh"
chmod +x "$_limit_dir/"*/verify.sh

# 1 回目と回し直しの 2 件の PID が記録され、どちらも残っていないこと。
_limit_gone() {
  local pid tries n=0
  [[ -r "$1" ]] || return 1
  while read -r pid; do
    n=$((n + 1))
    tries=0
    [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
    while kill -0 "$pid" 2>/dev/null; do
      # コンテナの PID 1 が回収しない zombie はすでに終了している。
      case "$(ps -o stat= -p "$pid" 2>/dev/null)" in Z*) break ;; esac
      (( ++tries < 40 )) || return 1
      sleep 0.05
    done
  done <"$1"
  [[ "$n" == 2 ]]
}

# 出力に、パターンと一致する行がちょうど N 行あること。
_limit_lines() { # <N> <grep BRE> <検査名>
  local n
  n="$(printf '%s\n' "$RUN_OUT" | grep -c -- "$2")" || :
  if [[ "$n" == "$1" ]]; then
    ok "$3"
  else
    bad "$3 — /$2/ が ${n} 行（期待 $1 行）"
    dump_out
  fi
}

_limit_run() {
  local jobs="$1" runner="$2"
  RUN_RC=0
  RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FULL -u FF_RUN_ALL_FAST \
    FF_GATE_RECORD=0 FF_RUN_ALL_JOBS="$jobs" FF_RUN_ALL_ELAPSED_RECORD="$_limit_dir/history" \
    bash "$runner" "$_limit_dir/stuck/verify.sh" "$_limit_dir/neighbor/verify.sh" \
    "$FIXTURES/pass/verify.sh" 2>&1)" || RUN_RC=$?
}

# 既定秒だけを短縮する。記録のある neighbor はこの秒数を超えても完走しなければならない。
if [[ "$(grep -cx 'SUITE_DEFAULT_SECONDS=1800' "$RUNNER")" != 1 ]]; then
  bad "61: 既定値の差し替え箇所が不在または重複"
else
  sed 's/^SUITE_DEFAULT_SECONDS=1800$/SUITE_DEFAULT_SECONDS=2/' "$RUNNER" >"$_limit_dir/runner"
  for _limit_jobs in 1 2; do
    rm -f "$_limit_dir/stuck/"*.pid "$_limit_dir/stuck/child.grandchild"
    printf 'neighbor\t1\npass\t0\n' >"$_limit_dir/history"
    _limit_run "$_limit_jobs" "$_limit_dir/runner"
    expect_rc 1 "61-A jobs=$_limit_jobs: 超過は赤"
    _limit_lines 2 '^suite timeout: stuck (2s)$' "61-B: 1 回目と回し直しの 2 回だけ、既定の上限で止めた"
    _limit_lines 2 '^suite timeout: ' "61-B: 記録のある検査は止めていない"
    _limit_lines 0 '^early-fail: ' "61-B: 上限で止めた回は、1 回目も回し直しも赤を知らせる行を出さない"
    expect_has '^✗ failed: stuck$' "61-C: 回し直しも超過したら、名指しで 1 回だけ失敗に数える"
    expect_has '^timeout-rerun: stuck=timeout（' "61-C: 回し直しも上限を超えたことがサマリーに残る"
    expect_has '^suites: total=3 run=3 passed=2 failed=1 skipped=0 not-run=0$' "61-D: 後続も集計"
    case "$RUN_OUT" in
      *STUCK-START*NEIGHBOR-DONE*FIXTURE-PASS-EXECUTED*) ok "61-E: 途中出力と他の検査の完了を登録順に保持" ;;
      *) bad "61-E: 検査の出力順または完了印が不正"; dump_out ;;
    esac
    for _limit_file in verify.sh.pid child.pid child.grandchild; do
      if _limit_gone "$_limit_dir/stuck/$_limit_file"; then
        ok "61-F: 両方の回の $_limit_file の終了を確認"
      else
        bad "61-F: $_limit_file が 2 回分そろわないか生存"
      fi
    done
  done

  # 実際に監視親へ渡る秒数を、実時間を待たずに照合する。起動順と登録順は異なる。
  sed '/^    my (.* = @ARGV;$/a\
    print "limit $name $limit\\n"; exit 0;
' "$RUNNER" >"$_limit_dir/probe"
  for _limit_jobs in 1 2; do
    printf 'stuck\t100\nneighbor\t0\npass\t9999999999\n' >"$_limit_dir/history"
    _limit_run "$_limit_jobs" "$_limit_dir/probe"
    expect_rc 0 "61-G: 上限内の成功"
    expect_has '^limit stuck 500$' "61-G: 前回の 5 倍"
    expect_has '^limit neighbor 300$' "61-G: 短い検査の下限"
    expect_has '^limit pass 3600$' "61-G: 巨大な記録でも上限あり"
    expect_has '^suites: total=3 run=3 passed=3 failed=0 skipped=0 not-run=0$' "61-G: 1 回ずつ通過に数える"
    _limit_got="$(printf '%s\n' "$RUN_OUT" | awk '/^== / { printf "%s ", $2 }')"
    if [[ "$_limit_got" == "stuck neighbor pass summary " ]]; then
      ok "61-G: 出力は登録順"
    else
      bad "61-G: 出力の並びが不正: ${_limit_got}"
    fi
    expect_lacks '上限で止め' "61-G: 上限を超えた検査が無い回は、回し直しの行を出さない"
    expect_lacks '^timeout-rerun:' "61-G: 同じ回はサマリーにも出さない"
  done
  rm -f "$_limit_dir/history"
  _limit_run 2 "$_limit_dir/probe"
  expect_rc 0 "61-H: 記録ファイルが無くても成功"
  expect_has '^limit stuck 1800$' "61-H: 記録ファイル不在時の既定値"

  # 内側は入れ子の既定 1800 秒。外側の期限だけで別グループの内側まで停止すること。
  # 期限までに内側のゲートが起動して stuck の孫まで動き出す必要があるので、ほかより長くする。
  mkdir -p "$_limit_dir/outer"
  rm -f "$_limit_dir/stuck/"*.pid "$_limit_dir/stuck/child.grandchild"
  printf 'exec bash %q %q\n' "$RUNNER" "$_limit_dir/stuck/verify.sh" >"$_limit_dir/outer/verify.sh"
  chmod +x "$_limit_dir/outer/verify.sh"
  RUN_RC=0
  sed 's/^SUITE_DEFAULT_SECONDS=1800$/SUITE_DEFAULT_SECONDS=4/' "$RUNNER" >"$_limit_dir/runner"
  RUN_OUT="$(FF_RUN_ALL_NESTED=1 FF_GATE_RECORD=0 FF_RUN_ALL_JOBS=1 bash "$_limit_dir/runner" \
    "$_limit_dir/outer/verify.sh" "$FIXTURES/pass/verify.sh" 2>&1)" || RUN_RC=$?
  expect_rc 1 "61-I: 外側だけが期限を迎える"
  expect_has '^suite timeout: outer (4s)$' "61-I: 外側を名指し"
  expect_has '^FIXTURE-PASS-EXECUTED$' "61-I: 後続は完走"
  for _limit_file in verify.sh.pid child.pid child.grandchild; do
    if _limit_gone "$_limit_dir/stuck/$_limit_file"; then
      ok "61-I: 両方の回で内側の $_limit_file が終了"
    else
      bad "61-I: 内側の $_limit_file が 2 回分そろわないか生存"
    fi
  done

  # 回し直し（Issue `#3386`）。混んだ回の代わりに、1 回目だけ止まる役（once-*）を使う。
  # 時間予算の CLI は、受け取った計測値をそのまま写す stub にする。
  _limit_rr="$_limit_dir/rerun"
  mkdir -p "$_limit_rr/once-a" "$_limit_rr/once-b" "$_limit_rr/once-fail" "$_limit_rr/self124" \
    "$_limit_rr/long" "$_limit_rr/time-budget"
  printf '%s\n' \
    'd="${0%/*}"; s="${d##*/}"' \
    'echo "start $s" >>"$d/../events"' \
    'if [ ! -e "$d/seen" ]; then' \
    '  : >"$d/seen"' \
    '  echo "○ skip: 1 回目の途中"; echo "✗ 鮮度: 1 回目の途中"; echo "  ○ skip: 疑似検査A（外部CLI不在を模す）"' \
    '  sleep 15' \
    'fi' \
    'cat; case "$s" in once-b) sleep 1.1 ;; *) sleep 0.3 ;; esac' \
    'echo "end $s" >>"$d/../events"' \
    'case "$s" in *-fail) exit 1 ;; esac' >"$_limit_rr/once-a/verify.sh"
  cp "$_limit_rr/once-a/verify.sh" "$_limit_rr/once-b/verify.sh"
  cp "$_limit_rr/once-a/verify.sh" "$_limit_rr/once-fail/verify.sh"
  # 上限で止めた回と同じ文言・同じ終了コードを自分で出す役。回し直しの対象ではない。
  printf '%s\n' 'echo "start self124" >>"${0%/*}/../events"' \
    'echo "suite timeout: self124 (3s)"' 'exit 124' >"$_limit_rr/self124/verify.sh"
  printf '%s\n' 'echo "start long" >>"${0%/*}/../events"' 'sleep 6' \
    'echo "end long" >>"${0%/*}/../events"' >"$_limit_rr/long/verify.sh"
  printf '%s\n' 'sed "s/^/budget-input: /"' >"$_limit_rr/time-budget/budget.sh"
  printf 'STDIN-LEAK\n' >"$_limit_rr/stdin"
  chmod +x "$_limit_rr/"*/verify.sh
  # 記録のある once-* も止まるように、既定・下限・上限の秒を縮める（long・pass・self124 は 500 秒になる）。
  sed -e 's/^SUITE_DEFAULT_SECONDS=1800$/SUITE_DEFAULT_SECONDS=4/' \
    -e 's/limit < 300) limit = 300$/limit < 300) limit = 4/' \
    -e 's/limit > 3600) limit = 3600$/limit > 3600) limit = 4/' "$RUNNER" >"$_limit_rr/run-all.sh"

  _limit_rerun() { # <同時実行数> <suite 名>...
    local jobs="$1" name
    local -a scripts=()
    shift
    for name in "$@"; do scripts+=("$_limit_rr/$name/verify.sh"); done
    rm -f "$_limit_rr/"*/seen "$_limit_rr/events"
    printf 'long\t100\npass\t100\nself124\t100\nonce-a\t1000\nonce-b\t0\n' >"$_limit_rr/history"
    RUN_RC=0
    RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FULL -u FF_RUN_ALL_FAST \
      FF_GATE_RECORD=0 FF_RUN_ALL_JOBS="$jobs" FF_RUN_ALL_ELAPSED_RECORD="$_limit_rr/history" \
      bash "$_limit_rr/run-all.sh" "${scripts[@]}" "$FIXTURES/pass/verify.sh" \
      <"$_limit_rr/stdin" 2>&1)" || RUN_RC=$?
    _limit_events="$(cat "$_limit_rr/events" 2>/dev/null)" || _limit_events=""
  }

  for _limit_jobs in 1 3; do
    _limit_rerun "$_limit_jobs" once-a once-b long
    expect_rc 0 "61-J jobs=$_limit_jobs: 回し直しが上限内に通れば緑"
    expect_has '^suites: total=4 run=4 passed=4 failed=0 skipped=0 not-run=0$' "61-J: 1 回ずつ通過に数え、1 回目の途中の skip は数えない"
    expect_has '^checks-skipped: total=0 suites=0$' "61-J: 1 回目の途中の部分 skip も数えない"
    expect_lacks '鮮度マーカーを出しながら' "61-J: 1 回目の途中の鮮度マーカーも読まない"
    _limit_lines 1 '^suite timeout: once-a (4s)$' "61-J: 上限を超えたことが出力に残る"
    _limit_lines 1 '^timeout-rerun: once-a=ok once-b=ok（' "61-J: 回し直したことがサマリーに残る"
    expect_lacks 'STDIN-LEAK' "61-J: 回し直しはゲートの標準入力を読まない"
    expect_lacks '^early-fail: ' "61-J: 1 回目の時間切れはまだ赤と決まっていないので、赤を知らせる行を出さない"
    # 1 回目の 3 本が終わった（最後は long の終了）後に、a → b の順で重ならずに回し直す。
    case "$_limit_events" in
      *"end long"$'\n'"start once-a"$'\n'"end once-a"$'\n'"start once-b"$'\n'"end once-b")
        ok "61-J: ほかの検査の終了後に、1 本ずつ 1 回だけ起動した" ;;
      *) bad "61-J: 回し直しの順序または回数が不正: ${_limit_events}" ;;
    esac
    _limit_got="$(printf '%s\n' "$_limit_events" | grep -c '^start ')" || :
    if [[ "$_limit_got" == 5 ]]; then ok "61-J: 起動は 1 回目 3 本 + 回し直し 2 本"; else bad "61-J: 起動が ${_limit_got} 回（期待 5）"; fi
    # 1 回目の秒も載せると同名が並び、1 回目だけを載せると先頭に来る。
    _limit_got="$(printf '%s\n' "$RUN_OUT" | awk '/^elapsed-sec: / { gsub(/=[0-9]+/, ""); print }')"
    if [[ "$_limit_got" == "elapsed-sec: long pass once-a once-b" ]]; then
      ok "61-J: 経過秒は回し直しの 1 件だけを載せる"
    else
      bad "61-J: 経過秒の並びが不正: ${_limit_got}"
    fi
    if [[ "$_limit_jobs" != 1 ]]; then
      # 1 本だけで走らせた秒は短い。前の記録（once-a=1000）は下げず、より長い秒（once-b）だけを採る。
      _limit_got="$(awk -F '\t' '/^once-/ { printf "%s=%s ", $1, $2 }' "$_limit_rr/history")"
      _limit_sec="$(printf '%s\n' "$RUN_OUT" | sed -n 's/^elapsed-sec: .* once-b=\([1-9][0-9]*\)$/\1/p')"
      if [[ -n "$_limit_sec" && "$_limit_got" == "once-a=1000 once-b=$_limit_sec " ]]; then
        ok "61-J: 次の回の上限に使う記録は、回し直しの秒で下げない"
      else
        bad "61-J: 回し直した suite の記録が不正: ${_limit_got}（once-b の実測 ${_limit_sec:-なし}）"
      fi
    fi

    _limit_rerun "$_limit_jobs" once-fail self124
    expect_rc 1 "61-K jobs=$_limit_jobs: 回し直しが別の理由で落ちても赤"
    expect_has '^suites: total=3 run=3 passed=1 failed=2 skipped=0 not-run=0$' "61-K: 失敗も 1 回ずつ数える"
    expect_has '^✗ failed: self124 once-fail$' "61-K: 両方を名指しする"
    _limit_lines 1 '^timeout-rerun: once-fail=fail（' "61-K: 上限以外の赤は回し直しの一覧に載らない"
    _limit_got="$(printf '%s\n' "$_limit_events" | grep -c '^start self124$')" || :
    if [[ "$_limit_got" == 1 ]]; then ok "61-K: 自分で 124 を返した検査は回し直さない"; else bad "61-K: self124 の起動が ${_limit_got} 回"; fi
    _limit_got="$(printf '%s\n' "$_limit_events" | grep -c '^start once-fail$')" || :
    if [[ "$_limit_got" == 2 ]]; then ok "61-K: 回し直しは 1 回だけ"; else bad "61-K: once-fail の起動が ${_limit_got} 回"; fi
    _limit_lines 1 '^budget-input: once-fail' "61-K: CPU 時間は回し直しの 1 件だけを渡す"
    # 赤を知らせる行（Issue `#3389`）は並列の回だけで、1 回目の時間切れでは出さず、決まった赤で 1 行ずつ出す。
    if [[ "$_limit_jobs" == 1 ]]; then _limit_got=0; else _limit_got=1; fi
    _limit_lines "$_limit_got" '^early-fail: suite=self124 rc=1 ' "61-K: 上限以外の赤を知らせる行は ${_limit_got} 行"
    _limit_lines "$_limit_got" '^early-fail: suite=once-fail rc=1 ' "61-K: 回し直しで決まった赤を知らせる行は ${_limit_got} 行"
  done
fi
# suite-cases-end: suite-timeout.sh
