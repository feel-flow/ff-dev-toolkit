# shellcheck shell=bash
# RUN_RC は source 元の expect_rc が参照する
# shellcheck disable=SC2034
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# case 61: 監視を外した変異でも検査自体は終わるよう、止まる役にも有限の sleep を使う。

echo "== case 61: suite の経過時間の上限と子孫の回収 =="
_limit_dir="$RUN_WORK/suite-timeout"
mkdir -p "$_limit_dir/stuck" "$_limit_dir/neighbor"
printf '%s\n' \
  'echo STUCK-START' \
  'echo "$$" >"$0.pid"' \
  'bash "${0%/*}/child" & wait' >"$_limit_dir/stuck/verify.sh"
printf '%s\n' \
  'trap "" TERM' \
  'echo "$$" >"$0.pid"' \
  'sleep 15 & echo "$!" >"$0.grandchild"' \
  'wait' >"$_limit_dir/stuck/child"
printf '%s\n' 'sleep 3' 'echo NEIGHBOR-DONE' >"$_limit_dir/neighbor/verify.sh"
chmod +x "$_limit_dir/"*/verify.sh

_limit_gone() {
  local pid tries=0
  read -r pid <"$1" || return 1
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
  while kill -0 "$pid" 2>/dev/null; do
    # コンテナの PID 1 が回収しない zombie はすでに終了している。
    case "$(ps -o stat= -p "$pid" 2>/dev/null)" in Z*) return 0 ;; esac
    (( ++tries < 40 )) || return 1
    sleep 0.05
  done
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
    expect_has '^suite timeout: stuck (2s)$' "61-B: 記録の無い検査だけが既定の上限に達した"
    expect_has '^✗ failed: stuck$' "61-C: 超過を名指しで失敗に数える"
    expect_has '^suites: total=3 run=3 passed=2 failed=1 skipped=0 not-run=0$' "61-D: 後続も集計"
    case "$RUN_OUT" in
      *STUCK-START*NEIGHBOR-DONE*FIXTURE-PASS-EXECUTED*) ok "61-E: 途中出力と他の検査の完了を登録順に保持" ;;
      *) bad "61-E: 検査の出力順または完了印が不正"; dump_out ;;
    esac
    for _limit_file in verify.sh.pid child.pid child.grandchild; do
      if _limit_gone "$_limit_dir/stuck/$_limit_file"; then
        ok "61-F: $_limit_file の終了を確認"
      else
        bad "61-F: $_limit_file が未記録または生存"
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
  done
  rm -f "$_limit_dir/history"
  _limit_run 2 "$_limit_dir/probe"
  expect_rc 0 "61-H: 記録ファイルが無くても成功"
  expect_has '^limit stuck 1800$' "61-H: 記録ファイル不在時の既定値"

  # 内側は入れ子の既定 1800 秒。外側の期限だけで別グループの内側まで停止すること。
  mkdir -p "$_limit_dir/outer"
  rm -f "$_limit_dir/stuck/"*.pid "$_limit_dir/stuck/child.grandchild"
  printf 'exec bash %q %q\n' "$RUNNER" "$_limit_dir/stuck/verify.sh" >"$_limit_dir/outer/verify.sh"
  chmod +x "$_limit_dir/outer/verify.sh"
  RUN_RC=0
  RUN_OUT="$(FF_RUN_ALL_NESTED=1 FF_GATE_RECORD=0 FF_RUN_ALL_JOBS=1 bash "$_limit_dir/runner" \
    "$_limit_dir/outer/verify.sh" "$FIXTURES/pass/verify.sh" 2>&1)" || RUN_RC=$?
  expect_rc 1 "61-I: 外側だけが期限を迎える"
  expect_has '^suite timeout: outer (2s)$' "61-I: 外側を名指し"
  expect_has '^FIXTURE-PASS-EXECUTED$' "61-I: 後続は完走"
  for _limit_file in verify.sh.pid child.pid child.grandchild; do
    if _limit_gone "$_limit_dir/stuck/$_limit_file"; then
      ok "61-I: 内側の $_limit_file が終了"
    else
      bad "61-I: 内側の $_limit_file が未記録または生存"
    fi
  done
fi
# suite-cases-end: suite-timeout.sh
