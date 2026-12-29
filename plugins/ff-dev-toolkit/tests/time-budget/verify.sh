#!/usr/bin/env bash
#
# 空振り検出: 超過時の案内がない旧版では shellcheck と shellcheck-part2 の両方で F1sc が赤になる。
# time-budget — suite ごとの時間予算（Issue `#3005`・`#3026`。親 `#2989`）の基線・判定 CLI・ランナーへの配線を検査する。
# 空振り検出: 基線が空（suite の行が 0 件）・形式違反・計測値の無い suite・空の入力を与えると F5 が赤になり、測り直し無効化変異（REMEASURE_REPS=0）で F14g が赤、run-all.sh の --tests-dir 配線除去変異で W11 が赤になる。待ち秒数の差し替え口（FF_TIME_BUDGET_REMEASURE_WAIT_SEC）が 0〜9999 の整数でないと F14n が rc=2 を求め、2 回目の前の待ちを除く変異（budget.sh の sleep 呼び出しの削除）では F14k / F14m / F14o / F14p / F14q / F14r / F14t が赤、待った後の較正の測り直しを外す変異では F14o / F14p / F14q が赤、較正の差し替えが当たらない写しでは F14p / F14q が赤になる（`#3214` で実測。判定不能・空振りを緑にしない）。
#
# 判定の正本は tests/time-budget/budget.sh の先頭コメント、運用は docs/04-quality/TESTING.md「suite の時間予算」。
#
#   L1. 実体の基線が形式どおりで、suite 名がすべて tests/<名>/verify.sh として実在する
#   L2. 実体の基線を、merge-base(origin/HEAD, HEAD) 時点の版から緩めていない
#       （比較 base を決められない checkout では L2 だけを部分 skip）
#   F1〜F14. budget.sh の振る舞い（較正は FF_TIME_BUDGET_CALIBRATION_MS で固定して決定的にする。
#       F14 は超過 suite の単独測り直しの両分岐・最小値・失敗/skip/不正名の fail-closed・変異検出、
#       F14k〜F14t は 2 回目の前の待ち［記録用の sleep で確かめる］・待った後の較正の測り直し［差し替えた
#       較正で決定的に確かめる］・sleep の失敗と、観測行の wait= / recal= / cpu=）
#   W1〜W9. tests/run-all.sh を写した木（git 管理外の一時領域）で既定一覧を回し、
#       予算超過・判定不能（計測値の無い通過 suite・基線なし）がゲートを赤にすること、明示引数の
#       実行は判定しないこと、較正値の差し込み口がゲートの判定では効かないこと、落ちた suite を
#       判定に数えないこと、FF_RUN_ALL_TIME_BUDGET=off だけが判定を外すことを、逐次・並列の経路で実測する
#   W10〜W11. 並列実行で 1 周目に跳ねた suite が単独測り直しで上限内へ収まれば緑（元の値と
#       測り直しの値の両方を観測行へ出力）になり、--tests-dir 配線除去変異で赤になることを実測する
#
# 実装上の制約: macOS 標準の bash 3.2 で動くこと。ネットワークは使わない。

set -uo pipefail

# 呼び出し元から継いだ git の場所の指定を外す（git の hook の中などで GIT_DIR / GIT_WORK_TREE が立って
# いると、`git -C <一時ディレクトリ>` でも元のリポジトリを操作する）。外す名前は tests/lib/git-fixture.sh の
# ff_git_fixture_unset_env と同じ。L2 の照合も `git -C <基線の置き場>` でリポジトリを決めるので影響しない
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
  GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
for _v in $(compgen -v GIT_CONFIG_ 2>/dev/null || true); do
  case "$_v" in GIT_CONFIG_KEY_*|GIT_CONFIG_VALUE_*) unset "$_v" ;; esac
done

SUITE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
TESTS_DIR="$(cd "$SUITE_DIR/.." && pwd -P)"
CLI="$SUITE_DIR/budget.sh"
RUNNER="$TESTS_DIR/run-all.sh"
FAIL=0
PASS=0
ok() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }
# 2 回目の測り直しへ進む既存のケース（F14b・F14b2・F14c など）に、測り直しの前の待ち（既定 120 秒）を
# 払わせない。待ちそのものは F14k〜F14t が記録用の sleep で確かめる
export FF_TIME_BUDGET_REMEASURE_WAIT_SEC=0

WORK="$(mktemp -d "${TMPDIR:-/tmp}/ff-time-budget-verify.XXXXXX")" || {
  echo "✗ time-budget: 一時領域を作れません" >&2
  exit 1
}
# 途中で死んだ回（set -u の未定義参照など）を rc=0 の pass にしない。最後まで到達した印が無ければ赤にする
FF_REACHED_END=0
_ff_exit_guard() {
  _ff_rc=$?
  rm -rf "$WORK"
  if [ "$_ff_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ time-budget: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_ff_rc"
}
trap _ff_exit_guard EXIT

# CLI を 1 回呼び、stdout / stderr / rc を OUT / ERR / RC に受ける。
run_cli() { # [env 代入...] -- <budget.sh の引数...>  標準入力は呼び出し側が与える
  local -a envs=()
  while [[ $# -gt 0 && "$1" != "--" ]]; do
    envs+=("$1")
    shift
  done
  [[ $# -gt 0 ]] && shift
  if env -u FF_TIME_BUDGET_CALIBRATION_MS ${envs[@]+"${envs[@]}"} bash "$CLI" "$@" >"$WORK/out" 2>"$WORK/err"; then
    RC=0
  else
    RC=$?
  fi
  OUT="$(cat "$WORK/out")"
  ERR="$(cat "$WORK/err")"
}

has() { # <haystack> <固定文字列>
  case "$1" in *"$2"*) return 0 ;; esac
  return 1
}

has_line() { # <haystack> <1 行ちょうどの固定文字列>（数値の部分一致で別の行に当たらないように行で照合する）
  case $'\n'"$1"$'\n' in *$'\n'"$2"$'\n'*) return 0 ;; esac
  return 1
}

write_baseline() { # <path> <行...>（各引数が 1 行。<名前>:<値> を TAB 区切りへ直す）
  local path="$1" line
  shift
  : >"$path"
  for line in "$@"; do
    printf '%s\t%s\n' "${line%%:*}" "${line#*:}" >>"$path"
  done
}

echo "== L1: 実体の基線の形式と suite 名の実在 =="
run_cli -- validate --baseline "$SUITE_DIR/baseline.tsv" --tests-dir "$TESTS_DIR"
if [[ "$RC" -eq 0 ]]; then
  ok "L1: 基線は形式どおりで、suite 名はすべて実在する"
else
  bad "L1: 基線が読めない・形式違反・実在しない suite 名がある（rc=${RC}）: ${ERR}"
fi

echo "== L2: 実体の基線を merge-base 時点から緩めていない =="
run_cli -- check-raise --baseline "$SUITE_DIR/baseline.tsv" --tests-dir "$TESTS_DIR"
case "$RC" in
  0) ok "L2: ${OUT}" ;;
  3) echo "  ○ skip: L2 の照合を飛ばしました（${ERR}）" ;;
  1) bad "L2: 基線を緩めています: ${OUT}" ;;
  *) bad "L2: 基線を照合できません（rc=${RC}）: ${OUT} ${ERR}" ;;
esac

# ── F: budget.sh の振る舞い ──────────────────────────────────────────────────
B="$WORK/base.tsv"
write_baseline "$B" "@calibration-ms:150" "@default-limit:180" "heavy:500" "light:20"

mkdir -p "$WORK/sc-bin"
echo '#!/bin/sh
echo "version: 0.9.0"' > "$WORK/sc-bin/shellcheck"
chmod +x "$WORK/sc-bin/shellcheck"
for sc_suite in shellcheck shellcheck-part2; do
  run_cli PATH="$WORK/sc-bin:$PATH" FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf '%s\t3m1.000s 0m0.000s\n' "$sc_suite")
  if [[ "$RC" -eq 1 ]] && has "$ERR" "$sc_suite で使用した shellcheck の版は 0.9.0" && has "$ERR" "docs/04-quality/TESTING.md「Linux の aarch64 での時間予算」"; then
    ok "F1sc: $sc_suite の超過時に版と手順を示す"
  else
    bad "F1sc: $sc_suite の超過時に版または手順が不明 (rc=$RC): $ERR"
  fi
done

echo "== F1: 上限を超えた既存 suite は赤で、suite 名・上限・実測値を出す（AC1）=="
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'heavy\t8m20.000s 0m1.000s\n')
if [[ "$RC" -eq 1 ]] && has "$ERR" "heavy が上限 500 秒" && has "$ERR" "実測 501.0 秒"; then
  ok "F1: 上限 500 秒に対し 501 秒で rc=1、suite 名・上限・実測値を名指す"
else
  bad "F1: 超過を赤にしない・名指さない（rc=${RC}）: ${ERR}"
fi

echo "== F2: 上限内の既存 suite は緑 =="
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'heavy\t8m19.000s 0m1.000s\nlight\t0m10.000s 0m9.000s\n')
if [[ "$RC" -eq 0 ]] && has "$OUT" "time-budget: judged=2 over=0 unmeasured=0"; then
  ok "F2: 上限ちょうど（500 秒）と上限内は rc=0"
else
  bad "F2: 上限内を緑にしない（rc=${RC}）: ${OUT} ${ERR}"
fi

echo "== F3: 基線に無い新設 suite は @default-limit（180 秒）で判定する（AC2）=="
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'brand-new\t3m1.000s 0m0.000s\n')
if [[ "$RC" -eq 1 ]] && has "$ERR" "brand-new が上限 180 秒（新設 suite の既定）"; then
  ok "F3a: 新設 suite の 181 秒は rc=1"
else
  bad "F3a: 新設 suite の 180 秒超えを赤にしない（rc=${RC}）: ${ERR}"
fi
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'brand-new\t2m59.000s 0m0.000s\n')
if [[ "$RC" -eq 0 ]]; then
  ok "F3b: 新設 suite の 179 秒は rc=0"
else
  bad "F3b: 新設 suite の 180 秒以内を赤にする（rc=${RC}）: ${ERR}"
fi

echo "== F4: 較正で機械の速さを揃える（正規化 = 生の CPU 秒 × ref ÷ now）=="
# 生 600 秒。ref 150 / now 300（2 倍遅い機械）→ 300 秒 ≤ 500 で緑。now 100（速い機械）→ 900 秒で赤
run_cli FF_TIME_BUDGET_CALIBRATION_MS=300 -- judge --baseline "$B" < <(printf 'heavy\t10m0.000s 0m0.000s\n')
if [[ "$RC" -eq 0 ]] && has "$OUT" "calibration=300ms ref=150ms"; then
  ok "F4a: 較正が基線の 2 倍の機械では、生 600 秒を 300 秒と読み上限内"
else
  bad "F4a: 遅い機械の正規化が効いていない（rc=${RC}）: ${OUT} ${ERR}"
fi
run_cli FF_TIME_BUDGET_CALIBRATION_MS=100 -- judge --baseline "$B" < <(printf 'heavy\t10m0.000s 0m0.000s\n')
if [[ "$RC" -eq 1 ]] && has "$ERR" "実測 900.0 秒"; then
  ok "F4b: 較正が基線より小さい（速い）機械では、生 600 秒を 900 秒と読み超過"
else
  bad "F4b: 速い機械の正規化が効いていない（rc=${RC}）: ${ERR}"
fi

echo "== F5: 判定できない入力は赤（緑へ倒さない）（AC5）=="
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'heavy\t\n')
if [[ "$RC" -eq 2 ]] && has "$ERR" "heavy の CPU 時間を計測できませんでした"; then
  ok "F5a: 計測値の無い suite は rc=2"
else
  bad "F5a: 計測値の無い suite を判定不能にしない（rc=${RC}）: ${ERR}"
fi
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$WORK/absent.tsv" < <(printf 'heavy\t0m1.000s 0m0.000s\n')
[[ "$RC" -eq 2 ]] && ok "F5b: 基線が無いと rc=2" || bad "F5b: 基線が無いのに rc=${RC}"
write_baseline "$WORK/empty-suites.tsv" "@calibration-ms:150" "@default-limit:180"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$WORK/empty-suites.tsv" < <(printf 'heavy\t0m1.000s 0m0.000s\n')
if [[ "$RC" -eq 2 ]] && has "$ERR" "suite の行が 1 つもありません"; then
  ok "F5c: suite の行が 0 件の基線は rc=2"
else
  bad "F5c: 空の基線を判定に使っている（rc=${RC}）: ${ERR}"
fi
: >"$WORK/zero.tsv"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$WORK/zero.tsv" < <(printf 'heavy\t0m1.000s 0m0.000s\n')
[[ "$RC" -eq 2 ]] && ok "F5d: 0 バイトの基線は rc=2" || bad "F5d: 0 バイトの基線で rc=${RC}"
printf '@calibration-ms\t150\n@default-limit\t180\nheavy 500\n' >"$WORK/malformed.tsv"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$WORK/malformed.tsv" < <(printf 'heavy\t0m1.000s 0m0.000s\n')
if [[ "$RC" -eq 2 ]] && has "$ERR" "形式（<名前><TAB><整数>）に合いません"; then
  ok "F5e: TAB 区切りでない行を持つ基線は rc=2"
else
  bad "F5e: 形式違反の基線を判定に使っている（rc=${RC}）: ${ERR}"
fi
write_baseline "$WORK/dup.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:500" "heavy:600"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$WORK/dup.tsv" < <(printf 'heavy\t0m1.000s 0m0.000s\n')
[[ "$RC" -eq 2 ]] && ok "F5f: 同じ suite が 2 行ある基線は rc=2" || bad "F5f: 重複行の基線で rc=${RC}"
write_baseline "$WORK/nocal.tsv" "@default-limit:180" "heavy:500"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$WORK/nocal.tsv" < <(printf 'heavy\t0m1.000s 0m0.000s\n')
[[ "$RC" -eq 2 ]] && ok "F5g: @calibration-ms の無い基線は rc=2" || bad "F5g: @calibration-ms 欠落で rc=${RC}"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < /dev/null
if [[ "$RC" -eq 2 ]] && has "$ERR" "1 件もありません"; then
  ok "F5h: 空の入力は rc=2"
else
  bad "F5h: 空の入力を緑にしている（rc=${RC}）: ${ERR}"
fi
run_cli FF_TIME_BUDGET_CALIBRATION_MS=abc -- judge --baseline "$B" < <(printf 'heavy\t0m1.000s 0m0.000s\n')
[[ "$RC" -eq 2 ]] && ok "F5i: 整数でない較正値は rc=2" || bad "F5i: 整数でない較正値で rc=${RC}"
# run-all が送る 3 列の形。計測値の無い通過 suite は `-`、空欄の列も畳まずに読む
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'heavy\t-\tpass\n')
if [[ "$RC" -eq 2 ]] && has "$ERR" "heavy の CPU 時間を計測できませんでした"; then
  ok "F5j: 3 列の形で計測値が - の通過 suite は rc=2"
else
  bad "F5j: 計測値 - の通過 suite を判定不能にしない（rc=${RC}）: ${ERR}"
fi
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'heavy\t8m0.000s 0m0.000s\tpass\nlight\t\tother\n')
if [[ "$RC" -eq 0 ]] && has "$OUT" "time-budget: judged=1 over=0 unmeasured=0"; then
  ok "F5k: 空欄の計測値でも 3 列目（other）がずれず、判定に数えない"
else
  bad "F5k: 空欄の列で 3 列目がずれた（rc=${RC}）: ${OUT} ${ERR}"
fi

echo "== F6: 基線を緩める変更は赤、縮める変更は緑（AC3。compare）=="
cmp_case() { # <id> <期待 rc> <説明> <head の行...>
  local id="$1" want="$2" what="$3"
  shift 3
  write_baseline "$WORK/head.tsv" "$@"
  run_cli -- compare --base "$B" --head "$WORK/head.tsv"
  if [[ "$RC" -eq "$want" ]]; then
    ok "${id}: ${what} → rc=${RC}"
  else
    bad "${id}: ${what} で rc=${RC}（期待 ${want}）: ${OUT} ${ERR}"
  fi
}
cmp_case F6a 1 "既存 suite の上限を引き上げる" "@calibration-ms:150" "@default-limit:180" "heavy:501" "light:20"
cmp_case F6b 0 "既存 suite の上限を引き下げる" "@calibration-ms:150" "@default-limit:180" "heavy:400" "light:20"
cmp_case F6c 1 "@default-limit を引き上げる" "@calibration-ms:150" "@default-limit:181" "heavy:500" "light:20"
cmp_case F6d 1 "@calibration-ms を引き下げる（正規化した値が小さく出る側）" "@calibration-ms:149" "@default-limit:180" "heavy:500" "light:20"
cmp_case F6e 0 "@calibration-ms を引き上げる（厳しくする側）" "@calibration-ms:151" "@default-limit:180" "heavy:500" "light:20"
cmp_case F6f 1 "@default-limit を超える新しい行を足す" "@calibration-ms:150" "@default-limit:180" "heavy:500" "light:20" "newbie:181"
cmp_case F6g 0 "@default-limit 以内の新しい行を足す" "@calibration-ms:150" "@default-limit:180" "heavy:500" "light:20" "newbie:180"
cmp_case F6h 0 "消した suite の行を外す" "@calibration-ms:150" "@default-limit:180" "heavy:500"
mkdir -p "$WORK/alive-tests/light" "$WORK/alive-tests/heavy"
: >"$WORK/alive-tests/light/verify.sh"
: >"$WORK/alive-tests/heavy/verify.sh"
write_baseline "$WORK/head.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:500"
run_cli -- compare --base "$B" --head "$WORK/head.tsv" --tests-dir "$WORK/alive-tests"
if [[ "$RC" -eq 1 ]] && has "$OUT" "実在する light の行を外しています（上限が 20 秒から @default-limit の 180 秒へ緩む）"; then
  ok "F6j: 実在する suite の行を外して既定の上限へ緩める変更は rc=1"
else
  bad "F6j: 実在する suite の行の削除による緩和を見逃す（rc=${RC}）: ${OUT} ${ERR}"
fi
rm -f "$WORK/alive-tests/light/verify.sh"
run_cli -- compare --base "$B" --head "$WORK/head.tsv" --tests-dir "$WORK/alive-tests"
[[ "$RC" -eq 0 ]] && ok "F6k: 消した suite の行を外すのは --tests-dir 付きでも rc=0" \
  || bad "F6k: 消した suite の行の削除を赤にする（rc=${RC}）: ${OUT}"
write_baseline "$WORK/head.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:900"
run_cli -- compare --base "$B" --head "$WORK/head.tsv"
if has "$OUT" "heavy の上限を引き上げています（500 → 900 秒）"; then
  ok "F6i: 引き上げた suite と前後の値を名指す"
else
  bad "F6i: 引き上げの名指しが無い: ${OUT}"
fi

echo "== F7: check-raise は merge-base(origin/HEAD, HEAD) の版と比べる =="
G="$WORK/repo"
# fixture の git は利用者の global / system の設定（hook のパス・署名・テンプレート）からも切り離す
_git() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$G" -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T -c init.defaultBranch=main "$@"; }
mkdir -p "$G/tests/time-budget"
if _git init -q . >/dev/null 2>&1; then
  write_baseline "$G/tests/time-budget/baseline.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:500"
  _git add -A >/dev/null 2>&1 && _git commit -qm base >/dev/null 2>&1
  run_cli -- check-raise --baseline "$G/tests/time-budget/baseline.tsv"
  [[ "$RC" -eq 3 ]] && ok "F7a: origin/HEAD が無い checkout は rc=3（呼び出し側が部分 skip にする）" \
    || bad "F7a: origin/HEAD が無いのに rc=${RC}: ${OUT} ${ERR}"
  _git update-ref refs/remotes/origin/main HEAD >/dev/null 2>&1
  _git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main >/dev/null 2>&1
  # base より後に既定ブランチ側で縮めた（origin/main を先へ進めた）状態を作る。merge-base と比べるので、
  # 枝が base の値のままでも「引き上げ」とは読まない
  _git checkout -q -b topic >/dev/null 2>&1
  _git checkout -q main >/dev/null 2>&1
  write_baseline "$G/tests/time-budget/baseline.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:300"
  _git commit -qam shrink-on-default >/dev/null 2>&1
  _git update-ref refs/remotes/origin/main HEAD >/dev/null 2>&1
  _git checkout -q topic >/dev/null 2>&1
  run_cli -- check-raise --baseline "$G/tests/time-budget/baseline.tsv"
  [[ "$RC" -eq 0 ]] && ok "F7b: 既定ブランチの先端ではなく merge-base と比べる（後から縮めた先端を引き上げと読まない）" \
    || bad "F7b: 既定ブランチの先端と比べている（rc=${RC}）: ${OUT} ${ERR}"
  write_baseline "$G/tests/time-budget/baseline.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:600"
  run_cli -- check-raise --baseline "$G/tests/time-budget/baseline.tsv"
  if [[ "$RC" -eq 1 ]] && has "$OUT" "heavy の上限を引き上げています（500 → 600 秒）"; then
    ok "F7c: 作業ツリーで引き上げた基線は rc=1"
  else
    bad "F7c: 引き上げを検出しない（rc=${RC}）: ${OUT} ${ERR}"
  fi
  write_baseline "$G/tests/time-budget/baseline.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:450"
  run_cli -- check-raise --baseline "$G/tests/time-budget/baseline.tsv"
  [[ "$RC" -eq 0 ]] && ok "F7d: 引き下げは rc=0" || bad "F7d: 引き下げで rc=${RC}: ${OUT} ${ERR}"
  mkdir -p "$G/tests/other"
  write_baseline "$G/tests/other/baseline.tsv" "@calibration-ms:150" "@default-limit:180" "heavy:999"
  run_cli -- check-raise --baseline "$G/tests/other/baseline.tsv"
  [[ "$RC" -eq 0 ]] && has "$OUT" "初版" && ok "F7e: base に無い基線（初版）は rc=0" \
    || bad "F7e: 初版の基線で rc=${RC}: ${OUT} ${ERR}"
else
  bad "F7: 一時 git リポジトリを作れない（check-raise の実測ができていない）"
fi

echo "== F8: times の行の読み方 =="
run_cli -- report < <(printf 'comma\t0m1,500s 0m0,500s\ngarbage\tnot-a-times-line\nmins\t2m0.000s 1m30.250s\n')
if [[ "$RC" -eq 0 ]] && has "$OUT" "cpu-sec: comma=2.0 mins=210.2"; then
  ok "F8a: 小数点が , の行と分の桁を読み、読めない行は観測行に載せない"
else
  bad "F8a: times の行を読めていない（rc=${RC}）: ${OUT}"
fi
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'heavy\tnot-a-times-line\n')
[[ "$RC" -eq 2 ]] && ok "F8b: 判定では読めない行を計測不能（rc=2）にする" || bad "F8b: 読めない行で rc=${RC}"

echo "== F9: 基線の取り直しは縮小のみ（--allow-growth を付けた回だけ増やす）=="
run_cli -- print-baseline --calibration-ms 150 < <(printf 'heavy\t200000\nlight\t1000\n')
if [[ "$RC" -eq 0 ]] && has_line "$OUT" "$(printf 'heavy\t300')" && has_line "$OUT" "$(printf 'light\t10')" && has_line "$OUT" "$(printf '@calibration-ms\t150')"; then
  ok "F9a: 新規の基線は max(切り上げ(正規化 × 1.5), 10) で、較正値を @calibration-ms に置く"
else
  bad "F9a: 新規の基線の上限が規則どおりでない（rc=${RC}）: ${OUT} ${ERR}"
fi
run_cli -- print-baseline --calibration-ms 150 --current "$B" < <(printf 'heavy\t400000\nlight\t1000\n')
if [[ "$RC" -eq 1 ]] && [[ -z "$OUT" ]] && has "$ERR" "heavy: 500 → 600 秒"; then
  ok "F9b: 上限が増える取り直しは何も出さず rc=1 で、増える suite を名指す"
else
  bad "F9b: 増える取り直しを止めない（rc=${RC}）: ${OUT} ${ERR}"
fi
run_cli -- print-baseline --calibration-ms 150 --current "$B" --allow-growth < <(printf 'heavy\t400000\nlight\t1000\n')
[[ "$RC" -eq 0 ]] && has_line "$OUT" "$(printf 'heavy\t600')" && ok "F9c: --allow-growth を付けた回だけ増やした基線を出す" \
  || bad "F9c: --allow-growth でも出さない（rc=${RC}）: ${OUT} ${ERR}"
run_cli -- print-baseline --calibration-ms 150 --current "$B" < <(printf 'heavy\t100000\nlight\t1000\n')
if [[ "$RC" -eq 0 ]] && has_line "$OUT" "$(printf 'heavy\t150')" && has_line "$OUT" "$(printf 'light\t10')"; then
  ok "F9d: 縮む suite は新しい値へ下げる（現行より大きくならない suite はそのまま縮める）"
else
  bad "F9d: 縮める取り直しが効かない（rc=${RC}）: ${OUT} ${ERR}"
fi

printf 'noise\ncpu-sec: heavy=1.0\ncpu-sec: heavy=200.0 light=0.5\ntime-budget: judged=2 over=0 unmeasured=0 calibration=300ms ref=150ms\n' >"$WORK/gate.log"
run_cli -- print-baseline --from-log "$WORK/gate.log" --current "$B"
if [[ "$RC" -eq 0 ]] && has_line "$OUT" "$(printf 'heavy\t150')" && has_line "$OUT" "$(printf 'light\t10')"; then
  ok "F9e: --from-log はログ末尾の cpu-sec 行と time-budget 行の較正値を使う（生 200 秒 × 150/300 × 1.5 = 150）"
else
  bad "F9e: --from-log の読み取りが規則どおりでない（rc=${RC}）: ${OUT} ${ERR}"
fi
run_cli -- print-baseline --calibration-ms 150 --current "$B" < <(printf 'heavy\t100000\n')
if [[ "$RC" -eq 0 ]] && has_line "$OUT" "$(printf 'light\t20')"; then
  ok "F9g: 今回の計測に出てこない suite（高速モードで除外された selftest など）の現行の行は残す"
else
  bad "F9g: 計測に出てこない suite の行を落とした（上限が既定へ緩む）（rc=${RC}）: ${OUT} ${ERR}"
fi
printf 'cpu-sec: heavy=100.0\ntime-budget: judged=1 over=0 unmeasured=0 calibration=600ms ref=150ms\ncpu-sec: heavy=320.0\n' >"$WORK/gate-appended.log"
run_cli -- print-baseline --from-log "$WORK/gate-appended.log" --current "$B"
if [[ "$RC" -eq 2 && -z "$OUT" ]]; then
  ok "F9j: 最後の cpu-sec の回に較正値が無いログは、前の回の較正値と組み合わせずに rc=2"
else
  bad "F9j: 別の回の較正値で正規化した基線を出した（rc=${RC}）: ${OUT}"
fi
printf 'cpu-sec: heavy=200.0\n' >"$WORK/gate-nocal.log"
run_cli -- print-baseline --from-log "$WORK/gate-nocal.log"
[[ "$RC" -eq 2 ]] && ok "F9f: 較正値の行が無いログで --calibration-ms も無いと rc=2" || bad "F9f: 較正値なしで rc=${RC}"
run_cli -- print-baseline --calibration-ms 150 < <(printf 'heavy\t200000\nlight\tbroken\n')
if [[ "$RC" -eq 2 ]] && [[ -z "$OUT" ]]; then
  ok "F9h: 形式の違う行が 1 行でもあれば基線を出さず rc=2（正しい行が前にあっても通さない）"
else
  bad "F9h: 不正な行を含む入力から基線を出した（rc=${RC}）: ${OUT}"
fi
printf 'cpu-sec: heavy=200.0\ncpu-sec-other: light=0.5\ntime-budget: judged=1 over=0 unmeasured=0 calibration=150ms ref=150ms\n' >"$WORK/gate-other.log"
run_cli -- print-baseline --from-log "$WORK/gate-other.log" --current "$B"
if [[ "$RC" -eq 0 ]] && has_line "$OUT" "$(printf 'light\t20')"; then
  ok "F9i: --from-log は cpu-sec-other（落ちた・skip した suite）の値で上限を縮めない"
else
  bad "F9i: 判定していない suite の安い値で上限を縮めた（rc=${RC}）: ${OUT} ${ERR}"
fi

echo "== F10: validate は実在しない suite 名を赤にする =="
mkdir -p "$WORK/tests/alive"
: >"$WORK/tests/alive/verify.sh"
write_baseline "$WORK/v.tsv" "@calibration-ms:150" "@default-limit:180" "alive:10" "ghost:10"
run_cli -- validate --baseline "$WORK/v.tsv" --tests-dir "$WORK/tests"
if [[ "$RC" -eq 1 ]] && has "$ERR" "実在しません" && has "$ERR" "ghost"; then
  ok "F10: 実在しない suite 名（ghost）は rc=1 で名指す"
else
  bad "F10: 実在しない suite 名を見逃す（rc=${RC}）: ${ERR}"
fi

echo "== F11: 較正は正の整数のミリ秒を返す =="
CAL_MS=150
run_cli -- calibrate
case "$RC:$OUT" in
  0:[1-9]*) case "$OUT" in *[!0-9]*) bad "F11: 較正の出力が整数でない: ${OUT}" ;; *) CAL_MS="$OUT"; ok "F11: 較正 ${OUT} ms" ;; esac ;;
  *) bad "F11: 較正を測れない（rc=${RC}）: ${OUT} ${ERR}" ;;
esac
# 較正の仕事だけが失敗する（grep が常に失敗する。bash / sed / awk は本物）回は、失敗した仕事の短い
# CPU 時間を較正値として採らず rc=2。PATH ごと空にすると sed / awk まで見つからず、仕事の失敗とは
# 別の理由で赤になって、失敗を伝える経路を測れない
FAKEBIN="$WORK/fakebin"
mkdir -p "$FAKEBIN"
# symlink ではなく exec する小さなスクリプトで置く（Git Bash の ln -s は複製になり、最小の PATH では
# 写した bash が起動できないことがある）。前提が成り立たない回は、仕事の失敗以外の理由で rc=2 に
# なって F11b が空振りするので、先に確かめて赤にする
for tool in bash sed awk; do
  printf '#!/bin/sh\nexec %s "$@"\n' "$(command -v "$tool")" >"$FAKEBIN/$tool"
  chmod +x "$FAKEBIN/$tool"
done
printf '#!/bin/sh\nexit 1\n' >"$FAKEBIN/grep"
chmod +x "$FAKEBIN/grep"
if ! PATH="$FAKEBIN" "$FAKEBIN/bash" -c 'printf "a b\n" | awk "{print \$2}" | sed -n 1p' >/dev/null 2>&1; then
  bad "F11b: 前提（最小の PATH で bash / awk / sed が動く）が成り立たない（F11b は空振りする）"
fi
if env -u FF_TIME_BUDGET_CALIBRATION_MS PATH="$FAKEBIN" /bin/bash "$CLI" calibrate >"$WORK/out" 2>"$WORK/err"; then
  RC=0
else
  RC=$?
fi
if [[ "$RC" -eq 2 && ! -s "$WORK/out" ]]; then
  ok "F11b: 較正の仕事が失敗した回は値を出さず rc=2"
else
  bad "F11b: 失敗した較正の値を採った（rc=${RC}）: $(cat "$WORK/out")"
fi

echo "== F13: 通過していない suite（3 列目 other）は観測行に載せるが判定しない =="
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'light\t0m5.000s 0m0.000s\tpass\nheavy\t20m0.000s 0m0.000s\tother\n')
if [[ "$RC" -eq 0 ]] && has_line "$OUT" "cpu-sec: light=5.0" && has_line "$OUT" "cpu-sec-other: heavy=1200.0" \
  && has "$OUT" "time-budget: judged=1 over=0"; then
  ok "F13a: 落ちた suite の CPU は cpu-sec-other に分けて出し、上限超過でも判定に数えない"
else
  bad "F13a: other の行を判定に使っている、または観測行に出さない（rc=${RC}）: ${OUT} ${ERR}"
fi
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$B" < <(printf 'heavy\t0m5.000s 0m0.000s\tother\n')
[[ "$RC" -eq 2 ]] && ok "F13b: 判定する（pass の）行が 0 件なら rc=2" || bad "F13b: pass の行が 0 件で rc=${RC}"

echo "== F12: 使い方の誤りは rc=2 =="
run_cli -- frobnicate
[[ "$RC" -eq 2 ]] && ok "F12a: 未知のサブコマンドは rc=2" || bad "F12a: 未知のサブコマンドで rc=${RC}"
run_cli -- judge
[[ "$RC" -eq 2 ]] && ok "F12b: --baseline の無い judge は rc=2" || bad "F12b: --baseline 無しで rc=${RC}"

echo "== F14: 超過 suite の単独測り直し（両分岐・最小値・fail-closed・変異検出）=="
RM="$WORK/rm-tests"
mkdir -p "$RM/fast-suite" "$RM/untouched-suite" "$RM/slow-suite" "$RM/min-first-suite" \
  "$RM/recover-suite" "$RM/flaky-suite" "$RM/fail-suite" "$RM/skip-suite" \
  "$RM/stdin-eater" "$RM/rel-git-suite" "$RM/lib" "$WORK/escape"
cat >"$RM/lib/git-isolated.gitconfig" <<'GITCFG'
[user]
	useConfigOnly = true
GITCFG
cat >"$RM/fast-suite/verify.sh" <<'PROBE'
#!/usr/bin/env bash
for i in 1 2; do /bin/echo "fast $i" >/dev/null; done
exit 0
PROBE
chmod +x "$RM/fast-suite/verify.sh"

cat >"$RM/untouched-suite/verify.sh" <<PROBE
#!/usr/bin/env bash
: >"$WORK/untouched.ran"
exit 0
PROBE
chmod +x "$RM/untouched-suite/verify.sh"

cat >"$RM/slow-suite/verify.sh" <<PROBE
#!/usr/bin/env bash
bash "$CLI" __calibration-workload >/dev/null 2>&1
exit 0
PROBE
chmod +x "$RM/slow-suite/verify.sh"

cat >"$RM/min-first-suite/verify.sh" <<PROBE
#!/usr/bin/env bash
if [[ ! -f "$WORK/minfirst.try1" ]]; then
  : >"$WORK/minfirst.try1"
  bash "$CLI" __calibration-workload >/dev/null 2>&1
  exit 0
fi
bash "$CLI" __calibration-workload >/dev/null 2>&1
bash "$CLI" __calibration-workload >/dev/null 2>&1
bash "$CLI" __calibration-workload >/dev/null 2>&1
exit 0
PROBE
chmod +x "$RM/min-first-suite/verify.sh"

cat >"$RM/recover-suite/verify.sh" <<PROBE
#!/usr/bin/env bash
if [[ ! -f "$WORK/recover.try1" ]]; then
  : >"$WORK/recover.try1"
  bash "$CLI" __calibration-workload >/dev/null 2>&1
  bash "$CLI" __calibration-workload >/dev/null 2>&1
  exit 0
fi
/bin/echo "recover fast" >/dev/null
exit 0
PROBE
chmod +x "$RM/recover-suite/verify.sh"

cat >"$RM/flaky-suite/verify.sh" <<PROBE
#!/usr/bin/env bash
if [[ ! -f "$WORK/flaky.try1" ]]; then
  : >"$WORK/flaky.try1"
  exit 1
fi
/bin/echo "flaky ok" >/dev/null
exit 0
PROBE
chmod +x "$RM/flaky-suite/verify.sh"

cat >"$RM/fail-suite/verify.sh" <<'PROBE'
#!/usr/bin/env bash
exit 1
PROBE
chmod +x "$RM/fail-suite/verify.sh"

printf '#!/usr/bin/env bash\necho "%s skip: env"\nexit 0\n' "○" >"$RM/skip-suite/verify.sh"
chmod +x "$RM/skip-suite/verify.sh"

cat >"$RM/stdin-eater/verify.sh" <<'PROBE'
#!/usr/bin/env bash
cat >/dev/null
/bin/echo "ate stdin" >/dev/null
exit 0
PROBE
chmod +x "$RM/stdin-eater/verify.sh"

cat >"$RM/rel-git-suite/verify.sh" <<PROBE
#!/usr/bin/env bash
printf '%s\n' "\${GIT_CONFIG_GLOBAL:-}" >"$WORK/rel-git-global.txt"
exit 0
PROBE
chmod +x "$RM/rel-git-suite/verify.sh"

cat >"$WORK/escape/verify.sh" <<PROBE
#!/usr/bin/env bash
: >"$WORK/escape.ran"
exit 0
PROBE
chmod +x "$WORK/escape/verify.sh"

RM_B="$WORK/rm-base.tsv"
write_baseline "$RM_B" "@calibration-ms:150" "@default-limit:180" \
  "fast-suite:10" "untouched-suite:10" "flaky-suite:10" "fail-suite:10" "skip-suite:10" \
  "stdin-eater:10" "rel-git-suite:10"
RM_B_SLOW="$WORK/rm-base-slow.tsv"
write_baseline "$RM_B_SLOW" "@calibration-ms:100000000" "@default-limit:180" "slow-suite:180"
RM_B_MIN="$WORK/rm-base-min.tsv"
write_baseline "$RM_B_MIN" "@calibration-ms:15000" "@default-limit:180" "recover-suite:10" "min-first-suite:10"

rm -f "$WORK/untouched.ran"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "$RM" \
  < <(printf 'fast-suite\t0m20.000s 0m0.000s\tpass\nuntouched-suite\t0m5.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 0 ]] && [[ ! -e "$WORK/untouched.ran" ]] \
  && has "$OUT" "time-budget-remeasure: fast-suite orig=20.0s(norm=20.0s) remeasure=" \
  && has "$OUT" "limit=10s tries=1 result=ok" \
  && has "$OUT" "time-budget: judged=2 over=0 unmeasured=0 calibration=150ms ref=150ms remeasured=1" \
  && ! has "$ERR" "✗ 時間予算:"; then
  ok "F14a: 1 周目で超過した suite だけを単独測り直しし、上限内なら緑で元の値・測り直しの値の両方を観測行へ出す"
else
  bad "F14a: 単独測り直しで上限内に収まった suite が緑または観測行不足/超過外を再実行（rc=${RC}）: ${OUT} ${ERR}"
fi

run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B_SLOW" --tests-dir "$RM" \
  < <(printf 'slow-suite\t0m5.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 1 ]] \
  && has "$OUT" "time-budget-remeasure: slow-suite orig=5.0s(" \
  && has "$OUT" "limit=180s tries=2 result=over" \
  && has "$OUT" "time-budget: judged=1 over=1 unmeasured=0 calibration=150ms ref=100000000ms remeasured=1" \
  && has "$ERR" "✗ 時間予算: slow-suite が上限 180 秒（基線）を超えました:" \
  && has "$ERR" "単独測り直し 2 回の最小値、元の実測"; then
  ok "F14b: 単独測り直し 2 回とも超過する suite は赤で、suite 名と測り直し最小値・元の値を名指す"
else
  bad "F14b: 測り直し後も超過する suite を赤にしない、または名指し不足（rc=${RC}）: ${OUT} ${ERR}"
fi

# F14b2: 2 回とも超過し、1 回目（~15s）が 2 回目（~45s）より小さいとき、最後の値ではなく 1 回目の最小値を採用する
rm -f "$WORK/minfirst.try1"
run_cli FF_TIME_BUDGET_CALIBRATION_MS="$CAL_MS" -- judge --baseline "$RM_B_MIN" --tests-dir "$RM" \
  < <(printf 'min-first-suite\t0m5.000s 0m0.000s\tpass\n')
_min_norm="$(printf '%s\n' "$OUT" | LC_ALL=C awk '/^time-budget-remeasure: min-first-suite / { for (i = 1; i <= NF; i++) if ($i ~ /^remeasure=/) { s = $i; sub(/^.*\(norm=/, "", s); sub(/s\)$/, "", s); print s } }')"
if [[ "$RC" -eq 1 ]] && has "$OUT" "limit=10s tries=2 result=over" \
  && [[ -n "$_min_norm" ]] && LC_ALL=C awk -v v="$_min_norm" 'BEGIN { exit !(v > 10.0 && v < 30.0) }' \
  && has "$ERR" "実測 ${_min_norm} 秒"; then
  ok "F14b2: 2 回とも超過で 1 回目 < 2 回目のとき、最後の値でなく 1 回目の最小値（${_min_norm}s）を観測行とエラーへ出す"
else
  bad "F14b2: 2 回超過時に 1 回目の最小値を選べていない（rc=${RC} norm=${_min_norm}）: ${OUT} ${ERR}"
fi

rm -f "$WORK/recover.try1"
run_cli FF_TIME_BUDGET_CALIBRATION_MS="$CAL_MS" -- judge --baseline "$RM_B_MIN" --tests-dir "$RM" \
  < <(printf 'recover-suite\t0m5.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 0 ]] \
  && has "$OUT" "time-budget-remeasure: recover-suite orig=5.0s(" \
  && has "$OUT" "limit=10s tries=2 result=ok" \
  && has "$OUT" "time-budget: judged=1 over=0 unmeasured=0 calibration=${CAL_MS}ms ref=15000ms remeasured=1"; then
  ok "F14c: 1 回目の測り直しが超過でも 2 回目が上限内なら最小値で緑（tries=2）"
else
  bad "F14c: 2 回目の測り直し最小値で緑にならない（rc=${RC}）: ${OUT} ${ERR}"
fi

rm -f "$WORK/flaky.try1"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "$RM" \
  < <(printf 'flaky-suite\t0m20.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 0 ]] && has "$OUT" "time-budget-remeasure: flaky-suite orig=20.0s(norm=20.0s) remeasure=" \
  && has "$OUT" "tries=2 result=ok"; then
  ok "F14d1: 1 回目の測り直しが失敗しても 2 回目の通過実測が上限内なら緑（tries=2）"
else
  bad "F14d1: 1 回目失敗後の 2 回目再測で緑にならない（rc=${RC}）: ${OUT} ${ERR}"
fi

run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "$RM" \
  < <(printf 'fail-suite\t0m20.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 1 ]] && has "$OUT" "time-budget-remeasure: fail-suite orig=20.0s(norm=20.0s) remeasure=failed limit=10s tries=2 result=over" \
  && has "$ERR" "失敗/skip/計測不能のため元の実測で判定"; then
  ok "F14d2: 測り直しが非 0 終了の安い値で終わっても緑にせず元の超過で赤（fail-closed）"
else
  bad "F14d2: 測り直し失敗を緑へ倒した（rc=${RC}）: ${OUT} ${ERR}"
fi

run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "$RM" \
  < <(printf 'skip-suite\t0m20.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 1 ]] && has "$OUT" "time-budget-remeasure: skip-suite orig=20.0s(norm=20.0s) remeasure=failed limit=10s tries=2 result=over"; then
  ok "F14d3: 測り直しが丸ごと skip した安い値を緑にせず元の超過で赤（fail-closed）"
else
  bad "F14d3: 測り直しの丸ごと skip を緑へ倒した（rc=${RC}）: ${OUT} ${ERR}"
fi

run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "$WORK/no-such-tests-dir" \
  < <(printf 'fast-suite\t0m5.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 2 ]] && has "$ERR" "--tests-dir のディレクトリを読めません"; then
  ok "F14e: 実在しない --tests-dir は rc=2（黙って測り直しを飛ばさない）"
else
  bad "F14e: 不正な --tests-dir を通した（rc=${RC}）: ${OUT} ${ERR}"
fi

run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "" \
  < <(printf 'fast-suite\t0m5.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 2 ]] && has "$ERR" "--tests-dir に値がありません"; then
  ok "F14e2: 空の --tests-dir は rc=2（黙って測り直しを無効化しない）"
else
  bad "F14e2: 空の --tests-dir を通した（rc=${RC}）: ${OUT} ${ERR}"
fi

rm -f "$WORK/escape.ran"
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "$RM" \
  < <(printf '../escape\t4m0.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 1 ]] && [[ ! -e "$WORK/escape.ran" ]] \
  && has "$OUT" "time-budget-remeasure: ../escape orig=240.0s(norm=240.0s) remeasure=unavailable limit=180s tries=0 result=over"; then
  ok "F14f: パストラバーサル名（../escape）は実行せず unavailable 扱いで元の超過のまま赤"
else
  bad "F14f: 不正な suite 名を実行したか赤にしなかった（rc=${RC}）: ${OUT} ${ERR}"
fi

# F14h: stdin を読み切る超過 suite の後ろに、別の超過/未計測 suite が並んでも消費されず判定される
run_cli FF_TIME_BUDGET_CALIBRATION_MS=150 -- judge --baseline "$RM_B" --tests-dir "$RM" \
  < <(printf 'stdin-eater\t0m20.000s 0m0.000s\tpass\nfail-suite\t0m20.000s 0m0.000s\tpass\n')
if [[ "$RC" -eq 1 ]] && has "$OUT" "time-budget-remeasure: stdin-eater orig=20.0s(norm=20.0s) remeasure=" \
  && has "$OUT" "time-budget-remeasure: fail-suite orig=20.0s(norm=20.0s) remeasure=failed limit=10s tries=2 result=over" \
  && has "$OUT" "time-budget: judged=2 over=1 unmeasured=0 calibration=150ms ref=150ms remeasured=2"; then
  ok "F14h: stdin を EOF まで読む suite を測り直しても後続 suite の判定行が消費されない（judged=2 over=1）"
else
  bad "F14h: 測り直しが判定ループの stdin を消費した（rc=${RC}）: ${OUT} ${ERR}"
fi

# F14i: budget_eval_ms（awk）の失敗時に空文字の比較で緑へ倒れず元の超過のまま赤になる
EVAL_FAIL_BIN="$WORK/eval-fail-bin"
mkdir -p "$EVAL_FAIL_BIN"
cat >"$EVAL_FAIL_BIN/awk" <<WRAP
#!/bin/sh
if [ "\${2:-}" = "ms=\${2#ms=}" ] && [ "\${1:-}" = "-v" ]; then
  case "\${2:-}" in ms=*) exit 2 ;; esac
fi
exec "$(command -v awk)" "\$@"
WRAP
chmod +x "$EVAL_FAIL_BIN/awk"
if env -u FF_TIME_BUDGET_CALIBRATION_MS FF_TIME_BUDGET_CALIBRATION_MS=150 PATH="$EVAL_FAIL_BIN:$PATH" \
  bash "$CLI" judge --baseline "$RM_B" --tests-dir "$RM" \
  < <(printf 'fast-suite\t0m20.000s 0m0.000s\tpass\n') >"$WORK/eout" 2>"$WORK/eerr"; then
  ERC=0
else
  ERC=$?
fi
EOUT="$(cat "$WORK/eout")"
EERR="$(cat "$WORK/eerr")"
if [[ "$ERC" -eq 1 ]] && has "$EOUT" "time-budget-remeasure: fast-suite orig=20.0s(norm=20.0s) remeasure=failed limit=10s tries=2 result=over" \
  && has "$EOUT" "time-budget: judged=1 over=1 unmeasured=0"; then
  ok "F14i: 正規化評価（budget_eval_ms）が失敗しても空文字比較で緑にせず fail-closed で赤"
else
  bad "F14i: budget_eval_ms 失敗時に緑へ倒れた（rc=${ERC}）: ${EOUT} ${EERR}"
fi

# F14j: 相対パスの --tests-dir でも GIT_CONFIG_GLOBAL は絶対パスへ正規化される
rm -f "$WORK/rel-git-global.txt"
if ( cd "$WORK" && env -u FF_TIME_BUDGET_CALIBRATION_MS FF_TIME_BUDGET_CALIBRATION_MS=150 \
  bash "$CLI" judge --baseline "$RM_B" --tests-dir "rm-tests" \
  < <(printf 'rel-git-suite\t0m20.000s 0m0.000s\tpass\n') ) >"$WORK/rout_rel" 2>"$WORK/rerr_rel"; then
  RRC=0
else
  RRC=$?
fi
REL_GCFG="$(cat "$WORK/rel-git-global.txt" 2>/dev/null || true)"
if [[ "$RRC" -eq 0 ]] && [[ "$REL_GCFG" == /*/rm-tests/lib/git-isolated.gitconfig ]]; then
  ok "F14j: 相対パスの --tests-dir でも GIT_CONFIG_GLOBAL が物理絶対パスへ正規化される"
else
  bad "F14j: 相対パスの --tests-dir で GIT_CONFIG_GLOBAL が絶対化されていない（rc=${RRC} cfg=${REL_GCFG}）"
fi

# F14k〜F14o: 2 回目の測り直しの前の待ち（Issue `#3214`）。sleep は外部コマンドなので、PATH の先頭へ
# 引数を記録して即座に戻る sleep を置き、実時間を待たず・計らずに「何秒待とうとしたか」を確かめる
SLEEP_BIN="$WORK/sleep-bin"
mkdir -p "$SLEEP_BIN"
cat >"$SLEEP_BIN/sleep" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >>"$WORK/sleep.log"
exit 0
STUB
chmod +x "$SLEEP_BIN/sleep"
sleep_log() { cat "$WORK/sleep.log" 2>/dev/null || true; }
remeasure_line() { printf '%s\n' "$OUT" | LC_ALL=C awk -v n="$1" '$1 == "time-budget-remeasure:" && $2 == n'; }
CPU2_RE=' cpu=[0-9.]+u[+][0-9.]+s,[0-9.]+u[+][0-9.]+s$'

rm -f "$WORK/recover.try1" "$WORK/sleep.log"
run_cli -u FF_TIME_BUDGET_REMEASURE_WAIT_SEC FF_TIME_BUDGET_CALIBRATION_MS="$CAL_MS" PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B_MIN" --tests-dir "$RM" < <(printf 'recover-suite\t0m5.000s 0m0.000s\tpass\n')
_line="$(remeasure_line recover-suite)"
if [[ "$RC" -eq 0 ]] && [[ "$(sleep_log)" == "120" ]] \
  && [[ "$_line" == *" tries=2 result=ok wait=120s cpu="* ]] && [[ "$_line" =~ $CPU2_RE ]]; then
  ok "F14k: 1 回目の測り直しが有効な測定で超えたら、2 回目の前に既定 120 秒待ち、観測行に wait=120s と測り直しごとの user / sys を出す"
else
  bad "F14k: 2 回目の前の既定の待ちが無い、または観測行の wait= / cpu= が無い（rc=${RC} sleep=$(sleep_log)）: ${_line} ${ERR}"
fi

rm -f "$WORK/flaky.try1" "$WORK/sleep.log"
run_cli FF_TIME_BUDGET_REMEASURE_WAIT_SEC=7 FF_TIME_BUDGET_CALIBRATION_MS=150 PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B" --tests-dir "$RM" < <(printf 'flaky-suite\t0m20.000s 0m0.000s\tpass\n')
_line="$(remeasure_line flaky-suite)"
if [[ "$RC" -eq 0 ]] && [[ -z "$(sleep_log)" ]] && [[ "$_line" == *" tries=2 result=ok wait=0s cpu="* ]]; then
  ok "F14l: 1 回目の測り直しが失敗した suite は待たずに 2 回目を測る（wait=0s）"
else
  bad "F14l: 失敗した 1 回目の後に待った、または wait=0s が無い（rc=${RC} sleep=$(sleep_log)）: ${_line} ${ERR}"
fi

rm -f "$WORK/recover.try1" "$WORK/minfirst.try1" "$WORK/sleep.log"
run_cli FF_TIME_BUDGET_REMEASURE_WAIT_SEC=5 FF_TIME_BUDGET_CALIBRATION_MS="$CAL_MS" PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B_MIN" --tests-dir "$RM" \
  < <(printf 'recover-suite\t0m5.000s 0m0.000s\tpass\nmin-first-suite\t0m5.000s 0m0.000s\tpass\n')
_line="$(remeasure_line recover-suite)"
_line2="$(remeasure_line min-first-suite)"
if [[ "$RC" -eq 1 ]] && [[ "$(sleep_log)" == "5" ]] \
  && [[ "$_line" == *" tries=2 result=ok wait=5s cpu="* ]] \
  && [[ "$_line2" == *" tries=2 result=over wait=0s cpu="* ]] \
  && has "$ERR" "✗ 時間予算: min-first-suite が上限 10 秒（基線）を超えました:"; then
  ok "F14m: 2 つの suite が 2 回目へ進んでも待つのは judge 全体で 1 度だけ（2 つ目は wait=0s）"
else
  bad "F14m: 待ちを suite ごとに重ねた、または観測行の wait= が違う（rc=${RC} sleep=$(sleep_log)）: ${_line} / ${_line2} ${ERR}"
fi

rm -f "$WORK/sleep.log"
run_cli FF_TIME_BUDGET_REMEASURE_WAIT_SEC=abc FF_TIME_BUDGET_CALIBRATION_MS=150 PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B" --tests-dir "$RM" < <(printf 'fast-suite\t0m20.000s 0m0.000s\tpass\n')
_rc_abc="$RC"
_err_abc="$ERR"
run_cli FF_TIME_BUDGET_REMEASURE_WAIT_SEC=10000 FF_TIME_BUDGET_CALIBRATION_MS=150 PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B" --tests-dir "$RM" < <(printf 'fast-suite\t0m20.000s 0m0.000s\tpass\n')
if [[ "$_rc_abc" -eq 2 ]] && [[ "$RC" -eq 2 ]] && [[ -z "$(sleep_log)" ]] \
  && has "$_err_abc" "FF_TIME_BUDGET_REMEASURE_WAIT_SEC は 0〜9999 の整数で渡してください: abc" \
  && has "$ERR" "FF_TIME_BUDGET_REMEASURE_WAIT_SEC は 0〜9999 の整数で渡してください: 10000"; then
  ok "F14n: 待ち秒数の差し替え口が 0〜9999 の整数でなければ rc=2 で名指しする（黙って既定へ倒さない）"
else
  bad "F14n: 範囲外・整数でない待ち秒数を通した（rc=${_rc_abc}/${RC}）: ${_err_abc} / ${ERR}"
fi

# F14o: 較正を固定しない回は、待った後に較正も測り直す（1 周の直後の伸びた較正値で割って予算を緩めない）
rm -f "$WORK/recover.try1" "$WORK/sleep.log"
run_cli -u FF_TIME_BUDGET_REMEASURE_WAIT_SEC PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B_MIN" --tests-dir "$RM" < <(printf 'recover-suite\t0m5.000s 0m0.000s\tpass\n')
_line="$(remeasure_line recover-suite)"
RECAL_RE=' tries=2 result=ok wait=120s recal=[1-9][0-9]*ms cpu='
SUMMARY_RE='^time-budget: judged=1 over=0 unmeasured=0 calibration=[1-9][0-9]*ms ref=15000ms remeasured=1 recalibration=[1-9][0-9]*ms$'
_summary="$(printf '%s\n' "$OUT" | LC_ALL=C awk '$1 == "time-budget:"')"
if [[ "$RC" -eq 0 ]] && [[ "$(sleep_log)" == "120" ]] && [[ "$_line" =~ $RECAL_RE ]] && [[ "$_summary" =~ $SUMMARY_RE ]]; then
  ok "F14o: 較正を固定しない回は待った後に較正を測り直し、観測行に recal=・要約行に recalibration= を出す"
else
  bad "F14o: 待った後に較正を測り直していない、または recal= / recalibration= が無い（rc=${RC} sleep=$(sleep_log)）: ${_line} / ${_summary} ${ERR}"
fi

# F14p〜F14t の材料: 測り直すたびに較正の仕事を 2 回回す（毎回上限を超える）suite と、その基線
mkdir -p "$RM/steady-over-suite"
cat >"$RM/steady-over-suite/verify.sh" <<PROBE
#!/usr/bin/env bash
bash "$CLI" __calibration-workload >/dev/null 2>&1
bash "$CLI" __calibration-workload >/dev/null 2>&1
exit 0
PROBE
chmod +x "$RM/steady-over-suite/verify.sh"
RM_B_STEADY="$WORK/rm-base-steady.tsv"
write_baseline "$RM_B_STEADY" "@calibration-ms:15000" "@default-limit:180" "steady-over-suite:10"

# F14p / F14q: 待った後に測り直した較正値が正規化に使われること・測り直せない回の rc=2 を決定的に確かめる。
# cmd_calibrate を「1 回目は FAKECAL_FIRST、2 回目以降は FAKECAL_SECOND（fail なら失敗）」を返す関数へ
# 差し替えた写しで回す（本物は cmd_calibrate_real として残す。差し替えが当たらなければ赤）
FAKECAL_CLI="$WORK/budget-fakecal.sh"
FAKECAL_DEF="$WORK/fakecal-def.sh"
cat >"$FAKECAL_DEF" <<'FAKE'
cmd_calibrate() { # fake: time-budget verify F14p / F14q
  local n=0
  if [[ -f "$FAKECAL_COUNT" ]]; then n="$(cat "$FAKECAL_COUNT")"; fi
  n=$((n + 1))
  printf '%s\n' "$n" >"$FAKECAL_COUNT"
  if [[ "$n" -eq 1 ]]; then printf '%s\n' "$FAKECAL_FIRST"; return 0; fi
  [[ "$FAKECAL_SECOND" != fail ]] || return 1
  printf '%s\n' "$FAKECAL_SECOND"
}
FAKE
LC_ALL=C awk -v def="$FAKECAL_DEF" '
  $0 == "cmd_calibrate() {" {
    while ((getline l < def) > 0) print l
    close(def)
    $0 = "cmd_calibrate_real() {"
  }
  { print }
' "$CLI" >"$FAKECAL_CLI"
run_fakecal() { local CLI="$FAKECAL_CLI"; run_cli "$@"; }
if [[ "$(grep -c '^cmd_calibrate_real() {$' "$FAKECAL_CLI")" -ne 1 ]] \
  || [[ "$(grep -c '^cmd_calibrate() { # fake: time-budget verify F14p / F14q$' "$FAKECAL_CLI")" -ne 1 ]]; then
  bad "F14p / F14q: 較正の差し替え（cmd_calibrate → fake）が当たっていない（F14p / F14q は空振りする）"
else
  # 1 周の較正を本物の値、待った後の較正を 100 倍にする。2 回目の測り直しは 1 回目と同じ仕事なので、
  # 測り直した較正で割れば上限内（正規化 30 秒前後 → 0.3 秒前後）、1 周の較正のままなら超えたまま
  _recal_ms=$((CAL_MS * 100))
  rm -f "$WORK/sleep.log" "$WORK/fakecal.count"
  run_fakecal -u FF_TIME_BUDGET_REMEASURE_WAIT_SEC FAKECAL_COUNT="$WORK/fakecal.count" \
    FAKECAL_FIRST="$CAL_MS" FAKECAL_SECOND="$_recal_ms" PATH="$SLEEP_BIN:$PATH" -- \
    judge --baseline "$RM_B_STEADY" --tests-dir "$RM" < <(printf 'steady-over-suite\t0m5.000s 0m0.000s\tpass\n')
  _line="$(remeasure_line steady-over-suite)"
  _summary="$(printf '%s\n' "$OUT" | LC_ALL=C awk '$1 == "time-budget:"')"
  if [[ "$RC" -eq 0 ]] && [[ "$(sleep_log)" == "120" ]] && [[ "$(cat "$WORK/fakecal.count" 2>/dev/null)" == "2" ]] \
    && [[ "$_line" == *" tries=2 result=ok wait=120s recal=${_recal_ms}ms cpu="* ]] \
    && [[ "$_summary" == *" calibration=${CAL_MS}ms "*" recalibration=${_recal_ms}ms" ]]; then
    ok "F14p: 待った後の測り直しは測り直した較正値（recal=）で正規化し、要約行は 1 周の較正と測り直しの較正を分けて出す"
  else
    bad "F14p: 待った後の測り直しが測り直した較正値で正規化されていない（rc=${RC} sleep=$(sleep_log) calls=$(cat "$WORK/fakecal.count" 2>/dev/null)）: ${_line} / ${_summary} ${ERR}"
  fi

  rm -f "$WORK/sleep.log" "$WORK/fakecal.count"
  run_fakecal -u FF_TIME_BUDGET_REMEASURE_WAIT_SEC FAKECAL_COUNT="$WORK/fakecal.count" \
    FAKECAL_FIRST="$CAL_MS" FAKECAL_SECOND=fail PATH="$SLEEP_BIN:$PATH" -- \
    judge --baseline "$RM_B_STEADY" --tests-dir "$RM" < <(printf 'steady-over-suite\t0m5.000s 0m0.000s\tpass\n')
  if [[ "$RC" -eq 2 ]] && [[ "$(sleep_log)" == "120" ]] \
    && has "$ERR" "✗ 時間予算: 測り直しの前の待ちの後に較正を測れませんでした。正規化できないので判定しません"; then
    ok "F14q: 待った後に較正を測り直せなければ rc=2（1 周の較正値で割って判定を続けない）"
  else
    bad "F14q: 待った後の較正の失敗を rc=2 にしていない（rc=${RC} sleep=$(sleep_log)）: ${OUT} ${ERR}"
  fi
fi

# F14r: 待っても超えたままなら赤のまま（観測行は wait=120s、✗ には待ったことを添える）
rm -f "$WORK/sleep.log"
run_cli -u FF_TIME_BUDGET_REMEASURE_WAIT_SEC FF_TIME_BUDGET_CALIBRATION_MS="$CAL_MS" PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B_STEADY" --tests-dir "$RM" < <(printf 'steady-over-suite\t0m5.000s 0m0.000s\tpass\n')
_line="$(remeasure_line steady-over-suite)"
if [[ "$RC" -eq 1 ]] && [[ "$(sleep_log)" == "120" ]] \
  && [[ "$_line" == *" tries=2 result=over wait=120s cpu="* ]] && [[ "$_line" =~ $CPU2_RE ]] \
  && has "$ERR" "時間予算: steady-over-suite の 1 回目の測り直しが上限を超えたので、120 秒待ってから 2 回目を測ります" \
  && has "$ERR" "✗ 時間予算: steady-over-suite が上限 10 秒（基線）を超えました:" \
  && has "$ERR" "、2 回目の前に 120 秒待機）"; then
  ok "F14r: 待つ前に予告し、待っても超えたままの suite は赤のまま（wait=120s、✗ に待ったことを添える）"
else
  bad "F14r: 待った後も超えた suite の報告が違う（rc=${RC} sleep=$(sleep_log)）: ${_line} ${ERR}"
fi

# F14s: 待ち 0 秒の回は、較正を固定しなくても待たず・較正も測り直さない（導入前と同じ挙動）
rm -f "$WORK/recover.try1" "$WORK/sleep.log"
run_cli FF_TIME_BUDGET_REMEASURE_WAIT_SEC=0 PATH="$SLEEP_BIN:$PATH" -- \
  judge --baseline "$RM_B_MIN" --tests-dir "$RM" < <(printf 'recover-suite\t0m5.000s 0m0.000s\tpass\n')
_line="$(remeasure_line recover-suite)"
_summary="$(printf '%s\n' "$OUT" | LC_ALL=C awk '$1 == "time-budget:"')"
if [[ "$RC" -eq 0 ]] && [[ -z "$(sleep_log)" ]] && [[ "$_line" == *" tries=2 result=ok wait=0s cpu="* ]] \
  && [[ -n "$_summary" ]] && ! has "$_summary" "recalibration="; then
  ok "F14s: 待ち 0 秒の回は待たず、較正も測り直さない（wait=0s、recalibration= なし）"
else
  bad "F14s: 待ち 0 秒の回に待った、または較正を測り直した（rc=${RC} sleep=$(sleep_log)）: ${_line} / ${_summary} ${ERR}"
fi

# F14t: sleep が失敗した回は待ったと名乗らない（⚠ を出し、wait=0s のまま 2 回目を測る）
SLEEP_FAIL_BIN="$WORK/sleep-fail-bin"
mkdir -p "$SLEEP_FAIL_BIN"
cat >"$SLEEP_FAIL_BIN/sleep" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >>"$WORK/sleep.log"
exit 1
STUB
chmod +x "$SLEEP_FAIL_BIN/sleep"
rm -f "$WORK/recover.try1" "$WORK/sleep.log"
run_cli -u FF_TIME_BUDGET_REMEASURE_WAIT_SEC FF_TIME_BUDGET_CALIBRATION_MS="$CAL_MS" PATH="$SLEEP_FAIL_BIN:$PATH" -- \
  judge --baseline "$RM_B_MIN" --tests-dir "$RM" < <(printf 'recover-suite\t0m5.000s 0m0.000s\tpass\n')
_line="$(remeasure_line recover-suite)"
if [[ "$RC" -eq 0 ]] && [[ "$(sleep_log)" == "120" ]] && [[ "$_line" == *" tries=2 result=ok wait=0s cpu="* ]] \
  && has "$ERR" "⚠ 時間予算: 待ち（sleep 120）が失敗しました。待たずに 2 回目を測ります"; then
  ok "F14t: sleep が失敗した回は ⚠ を出し、観測行は wait=0s のまま（待ったと名乗らない）"
else
  bad "F14t: sleep の失敗を待ったことにした、または ⚠ が無い（rc=${RC} sleep=$(sleep_log)）: ${_line} ${ERR}"
fi

# F14g: 変異検出（測り直しを外した budget.sh で F14a が赤になることを実測する）
MUT_CLI="$WORK/budget-no-remeasure.sh"
sed 's/^REMEASURE_REPS=2$/REMEASURE_REPS=0/' "$CLI" >"$MUT_CLI"
if [[ "$(grep -c '^REMEASURE_REPS=0$' "$MUT_CLI")" -ne 1 ]]; then
  bad "F14g: 変異の差し替え（REMEASURE_REPS=2 -> 0）が当たっていない（F14g は空振りする）"
else
  if env -u FF_TIME_BUDGET_CALIBRATION_MS FF_TIME_BUDGET_CALIBRATION_MS=150 \
    bash "$MUT_CLI" judge --baseline "$RM_B" --tests-dir "$RM" \
    < <(printf 'fast-suite\t0m20.000s 0m0.000s\tpass\n') >"$WORK/mout" 2>"$WORK/merr"; then
    MRC=0
  else
    MRC=$?
  fi
  MOUT="$(cat "$WORK/mout")"
  MERR="$(cat "$WORK/merr")"
  if [[ "$MRC" -eq 1 ]] && has "$MOUT" "time-budget: judged=1 over=1" && ! has "$MOUT" "time-budget-remeasure:" && has "$MERR" "✗ 時間予算: fast-suite"; then
    ok "F14g: 変異検出 — 測り直しを外した変異（REMEASURE_REPS=0）では F14a の入力が rc=1 / over=1 で赤になる"
  else
    bad "F14g: 測り直しを外した変異が赤にならない（rc=${MRC}）: ${MOUT} ${MERR}"
  fi
fi

# ── W: tests/run-all.sh への配線 ─────────────────────────────────────────────
# 既定一覧（SCRIPTS）・必須名簿・空振り検出の免除名簿を fixture の 2 本へ差し替えた複製ランナーを、
# git 管理外の一時領域へ置く（run-all/cases/startup-guards.sh の case 39 と同じ差し替え）。
# git 管理外なので dirty 判定はできず、FF_RUN_ALL_ALLOW_DIRTY=1 で起動ガードを外す。
RX="$WORK/replica/tests"
mkdir -p "$RX/budget-probe-a" "$RX/budget-probe-b" "$RX/time-budget"
for p in a b; do
  cat >"$RX/budget-probe-$p/verify.sh" <<'PROBE'
#!/usr/bin/env bash
# 子プロセスを数本起こして、CPU 時間が 0 にならないようにする
for i in 1 2 3 4 5; do /bin/echo "probe $i" >/dev/null; done
echo "PROBE-RAN"
exit 0
PROBE
  chmod +x "$RX/budget-probe-$p/verify.sh"
done
cp "$CLI" "$RX/time-budget/budget.sh"
awk '
  /^  SCRIPTS=\($/ {
    print
    print "    \"$SCRIPT_DIR/budget-probe-a/verify.sh\""
    print "    \"$SCRIPT_DIR/budget-probe-b/verify.sh\""
    in_scripts = 1
    next
  }
  in_scripts && /^  \)$/ { in_scripts = 0; print; next }
  in_scripts { next }
  /^REQUIRED_SUITES=\($/ { print; print "  budget-probe-a"; in_required = 1; next }
  in_required && /^\)$/ { in_required = 0; print; next }
  in_required { next }
  /^MISS_PROBE_BASELINE=\($/ { print; print "  budget-probe-a"; print "  budget-probe-b"; in_baseline = 1; next }
  in_baseline && /^\)$/ { in_baseline = 0; print; next }
  in_baseline { next }
  { print }
' "$RUNNER" >"$RX/run-all.sh"
if [[ "$(grep -c '^    "\$SCRIPT_DIR/budget-probe-a/verify.sh"$' "$RX/run-all.sh")" -ne 1 \
  || "$(grep -c '^  budget-probe-b$' "$RX/run-all.sh")" -ne 1 ]]; then
  bad "W: 複製ランナーの差し替えが当たっていない（SCRIPTS / 免除名簿の見出し行が変わった。以下の W は空振りする）"
fi
# 必須名簿の掲載には「suite 全体の skip 経路」が要るので、実行されない分岐として材料だけ置く。
# 行は印の文字を引数で組み立てて書く（この verify.sh 自身の本文に skip の出力文を持たせると、
# 本ランナーの登録照合がこの suite を「丸ごと skip しうる suite」と読んで必須へ引き上げる）
printf 'if false; then\n  echo "%s skip: 名簿掲載の材料（この分岐は実行されない）"\nfi\n' "○" >>"$RX/budget-probe-a/verify.sh"

run_replica() { # [env 代入...] -- [ランナーの引数...]
  local -a envs=()
  while [[ $# -gt 0 && "$1" != "--" ]]; do
    envs+=("$1")
    shift
  done
  [[ $# -gt 0 ]] && shift
  if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_SKIP \
    -u FF_RUN_ALL_ELAPSED_RECORD -u FF_TIME_BUDGET_CALIBRATION_MS -u FF_RUN_ALL_TIME_BUDGET \
    FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_GATE_RECORD=0 FF_DEV_TOOLKIT_STATE_DIR="$WORK/state" ${envs[@]+"${envs[@]}"} \
    bash "$RX/run-all.sh" "$@" >"$WORK/rout" 2>&1; then
    RC=0
  else
    RC=$?
  fi
  OUT="$(cat "$WORK/rout")"
}

# 較正の基準を極端に大きくした基線 = どの suite も正規化後に上限を超える
write_baseline "$RX/time-budget/baseline.tsv" "@calibration-ms:100000000" "@default-limit:180" "budget-probe-a:180"

echo "== W1: 既定一覧で上限を超えると、逐次実行のゲートが赤になる（AC1 の配線）=="
run_replica FF_RUN_ALL_JOBS=1 --
if [[ "$RC" -ne 0 ]] && has "$OUT" "PROBE-RAN" && has "$OUT" "✗ 時間予算: budget-probe-a が上限 180 秒（基線）" \
  && has "$OUT" "✗ 時間予算: budget-probe-b が上限 180 秒（新設 suite の既定）" && has "$OUT" "time-budget: judged=2 over=2"; then
  ok "W1: 逐次実行（区切り行で times を受ける経路）で予算超過がゲートを赤にする"
else
  bad "W1: 逐次実行で予算超過がゲートを赤にしない（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W2: 並列実行の経路でも同じく赤になる =="
run_replica FF_RUN_ALL_JOBS=2 --
# spool を確保できないと逐次へ黙って退避するので、並列の経路を通ったことも照合する
if [[ "$RC" -ne 0 ]] && has "$OUT" "🧵 並列実行" && has "$OUT" "time-budget: judged=2 over=2"; then
  ok "W2: 並列実行（spool の times を読む経路）で予算超過がゲートを赤にする"
else
  bad "W2: 並列実行で予算超過がゲートを赤にしない（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W3: 較正値の差し込み口はゲートの判定では効かない =="
run_replica FF_RUN_ALL_JOBS=1 FF_TIME_BUDGET_CALIBRATION_MS=999999999999 --
if [[ "$RC" -ne 0 ]] && has "$OUT" "time-budget: judged=2 over=2"; then
  ok "W3: FF_TIME_BUDGET_CALIBRATION_MS を export していても、ゲートは測った較正値で判定する"
else
  bad "W3: 差し込み口で予算を素通りできる（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W4: 明示引数の実行は判定せず、CPU 秒の観測行だけを出す =="
run_replica FF_RUN_ALL_JOBS=1 -- "$RX/budget-probe-a/verify.sh"
if [[ "$RC" -eq 0 ]] && has "$OUT" "cpu-sec: budget-probe-a=" && ! has "$OUT" "time-budget:"; then
  ok "W4: 名指しの実行は対象外（rc=0・cpu-sec 行あり・判定行なし）"
else
  bad "W4: 名指しの実行を判定している、または観測行が無い（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W5: 上限内ならゲートは緑 =="
write_baseline "$RX/time-budget/baseline.tsv" "@calibration-ms:1" "@default-limit:180" "budget-probe-a:180"
run_replica FF_RUN_ALL_JOBS=1 --
if [[ "$RC" -eq 0 ]] && has "$OUT" "time-budget: judged=2 over=0 unmeasured=0"; then
  ok "W5: 上限内の既定一覧は rc=0 で判定行を出す"
else
  bad "W5: 上限内なのにゲートが赤（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W6: 基線が読めないとゲートは赤（AC5 の配線）=="
rm -f "$RX/time-budget/baseline.tsv"
run_replica FF_RUN_ALL_JOBS=1 --
if [[ "$RC" -ne 0 ]] && has "$OUT" "基線を読めません"; then
  ok "W6: tests/time-budget/ が在るのに基線が無い既定一覧は赤"
else
  bad "W6: 基線が無いのにゲートが緑（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W7: 落ちた suite は判定に数えず、CPU 秒の観測行にだけ出す =="
# 通過する probe と落ちる probe の 2 本を既定一覧にした 2 つ目の写し。基線はどの suite も超える値にする
RX2="$WORK/replica2/tests"
mkdir -p "$RX2/budget-probe-a" "$RX2/budget-probe-fail" "$RX2/time-budget"
cp "$RX/budget-probe-a/verify.sh" "$RX2/budget-probe-a/verify.sh"
cat >"$RX2/budget-probe-fail/verify.sh" <<'PROBE'
#!/usr/bin/env bash
for i in 1 2 3 4 5; do /bin/echo "probe $i" >/dev/null; done
echo "PROBE-FAILED"
exit 1
PROBE
chmod +x "$RX2/budget-probe-fail/verify.sh"
cp "$CLI" "$RX2/time-budget/budget.sh"
write_baseline "$RX2/time-budget/baseline.tsv" "@calibration-ms:100000000" "@default-limit:180" "budget-probe-a:180"
sed -e 's|"$SCRIPT_DIR/budget-probe-b/verify.sh"|"$SCRIPT_DIR/budget-probe-fail/verify.sh"|' \
  -e 's|^  budget-probe-b$|  budget-probe-fail|' "$RX/run-all.sh" >"$RX2/run-all.sh"
if [[ "$(grep -c 'budget-probe-fail' "$RX2/run-all.sh")" -ne 2 ]]; then
  bad "W7: 2 つ目の写しの差し替えが当たっていない（W7 は空振りする）"
fi
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_SKIP \
  -u FF_RUN_ALL_ELAPSED_RECORD -u FF_TIME_BUDGET_CALIBRATION_MS -u FF_RUN_ALL_TIME_BUDGET \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_GATE_RECORD=0 FF_DEV_TOOLKIT_STATE_DIR="$WORK/state" FF_RUN_ALL_JOBS=1 \
  bash "$RX2/run-all.sh" >"$WORK/rout" 2>&1; then
  RC=0
else
  RC=$?
fi
OUT="$(cat "$WORK/rout")"
if [[ "$RC" -ne 0 ]] && has "$OUT" "PROBE-FAILED" && has "$OUT" "time-budget: judged=1 over=1" \
  && has "$OUT" "budget-probe-fail=" && ! has "$OUT" "✗ 時間予算: budget-probe-fail"; then
  ok "W7: 落ちた suite は cpu-sec に出し、上限との判定には数えない（judged=1）"
else
  bad "W7: 落ちた suite を判定に数えている、または観測行に出さない（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W8: 計測値の取れない通過 suite があるとゲートは赤（AC5 の配線）=="
# 並列経路の times の書き出しを外した 3 つ目の写し。上限は十分に大きくし、計測値の欠落だけで赤になることを見る
RX3="$WORK/replica3/tests"
mkdir -p "$RX3/budget-probe-a" "$RX3/budget-probe-b" "$RX3/time-budget"
cp "$RX/budget-probe-a/verify.sh" "$RX3/budget-probe-a/verify.sh"
cp "$RX/budget-probe-b/verify.sh" "$RX3/budget-probe-b/verify.sh"
cp "$CLI" "$RX3/time-budget/budget.sh"
write_baseline "$RX3/time-budget/baseline.tsv" "@calibration-ms:1" "@default-limit:180" "budget-probe-a:180"
sed -e 's#^        times >"\$SPOOL/\$i.times" 2>/dev/null || :$#        :#' "$RX/run-all.sh" >"$RX3/run-all.sh"
if [[ "$(grep -c 'times >"$SPOOL/$i.times"' "$RX/run-all.sh")" -ne 1 \
  || "$(grep -c 'times >"$SPOOL/$i.times"' "$RX3/run-all.sh")" -ne 0 ]]; then
  bad "W8: 3 つ目の写しで times の書き出しを外せていない（W8 は空振りする）"
fi
if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_SKIP \
  -u FF_RUN_ALL_ELAPSED_RECORD -u FF_TIME_BUDGET_CALIBRATION_MS -u FF_RUN_ALL_TIME_BUDGET \
  FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_GATE_RECORD=0 FF_DEV_TOOLKIT_STATE_DIR="$WORK/state" FF_RUN_ALL_JOBS=2 \
  bash "$RX3/run-all.sh" >"$WORK/rout" 2>&1; then
  RC=0
else
  RC=$?
fi
OUT="$(cat "$WORK/rout")"
if [[ "$RC" -ne 0 ]] && has "$OUT" "🧵 並列実行" && has "$OUT" "budget-probe-a の CPU 時間を計測できませんでした" \
  && has "$OUT" "time-budget: judged=2 over=0 unmeasured=2"; then
  ok "W8: 通過したのに計測値が無い suite を、上限内と見なさず判定不能の赤にする"
else
  bad "W8: 計測値の無い通過 suite でゲートが赤にならない（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W9: FF_RUN_ALL_TIME_BUDGET=off は判定を外して警告し、off 以外の値では外さない =="
write_baseline "$RX/time-budget/baseline.tsv" "@calibration-ms:100000000" "@default-limit:180" "budget-probe-a:180"
run_replica FF_RUN_ALL_JOBS=1 FF_RUN_ALL_TIME_BUDGET=off --
if [[ "$RC" -eq 0 ]] && has "$OUT" "FF_RUN_ALL_TIME_BUDGET=off — 時間予算の判定を外しています" \
  && has "$OUT" "cpu-sec: budget-probe-a=" && ! has "$OUT" "time-budget:"; then
  ok "W9a: off は判定を外し、警告と観測行だけを出す（上限超過の基線でも rc=0）"
else
  bad "W9a: off で判定を外していない、または警告が無い（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi
run_replica FF_RUN_ALL_JOBS=1 FF_RUN_ALL_TIME_BUDGET=yes --
if [[ "$RC" -ne 0 ]] && has "$OUT" "FF_RUN_ALL_TIME_BUDGET の値を解釈できません" && has "$OUT" "time-budget: judged=2 over=2"; then
  ok "W9b: off 以外の値は警告して判定する（不正な値で予算を外さない）"
else
  bad "W9b: off 以外の値で判定を外した（rc=${RC}）"
  printf '%s\n' "$OUT" | tail -20 | sed 's/^/    | /' >&2
fi

echo "== W10: 1 周目で跳ねた suite が単独測り直しで上限内ならゲートは緑（run-all.sh の配線）=="
RX4="$WORK/replica4/tests"
mkdir -p "$RX4/budget-probe-a" "$RX4/budget-probe-spike" "$RX4/time-budget"
cp "$RX/budget-probe-a/verify.sh" "$RX4/budget-probe-a/verify.sh"
cat >"$RX4/budget-probe-spike/verify.sh" <<PROBE
#!/usr/bin/env bash
if [[ ! -f "$WORK/spike.seen" ]]; then
  : >"$WORK/spike.seen"
  bash "$CLI" __calibration-workload >/dev/null 2>&1
  bash "$CLI" __calibration-workload >/dev/null 2>&1
  bash "$CLI" __calibration-workload >/dev/null 2>&1
  echo "SPIKE-RUN-1"
  exit 0
fi
/bin/echo "spike remeasure fast" >/dev/null
echo "SPIKE-REMEASURE"
exit 0
PROBE
chmod +x "$RX4/budget-probe-spike/verify.sh"
cp "$CLI" "$RX4/time-budget/budget.sh"
write_baseline "$RX4/time-budget/baseline.tsv" "@calibration-ms:15000" "@default-limit:180" \
  "budget-probe-a:180" "budget-probe-spike:10"
sed -e 's|"$SCRIPT_DIR/budget-probe-b/verify.sh"|"$SCRIPT_DIR/budget-probe-spike/verify.sh"|' \
  -e 's|^  budget-probe-b$|  budget-probe-spike|' "$RX/run-all.sh" >"$RX4/run-all.sh"
if [[ "$(grep -c 'budget-probe-spike' "$RX4/run-all.sh")" -ne 2 ]]; then
  bad "W10: 4 つ目の写しの差し替えが当たっていない（W10/W11 は空振りする）"
else
  rm -f "$WORK/spike.seen"
  if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_SKIP \
    -u FF_RUN_ALL_ELAPSED_RECORD -u FF_TIME_BUDGET_CALIBRATION_MS -u FF_RUN_ALL_TIME_BUDGET \
    FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_GATE_RECORD=0 FF_DEV_TOOLKIT_STATE_DIR="$WORK/state" FF_RUN_ALL_JOBS=2 \
    bash "$RX4/run-all.sh" >"$WORK/rout" 2>&1; then
    RC=0
  else
    RC=$?
  fi
  OUT="$(cat "$WORK/rout")"
  if [[ "$RC" -eq 0 ]] && has "$OUT" "🧵 並列実行" && has "$OUT" "SPIKE-RUN-1" \
    && has "$OUT" "time-budget-remeasure: budget-probe-spike orig=" \
    && has "$OUT" "remeasure=" && has "$OUT" "limit=10s tries=1 result=ok" \
    && has "$OUT" "time-budget: judged=2 over=0 unmeasured=0" && has "$OUT" "remeasured=1"; then
    ok "W10: 並列実行で 1 周目に跳ねた suite が単独測り直しで上限内へ収まり、元の値・測り直しの値の両方を観測行へ出して緑"
  else
    bad "W10: 1 周目の跳ねが単独測り直しで緑にならない、または観測行が不足（rc=${RC}）"
    printf '%s\n' "$OUT" | tail -25 | sed 's/^/    | /' >&2
  fi

  echo "== W11: 変異検出 — run-all.sh の --tests-dir 配線を外すと W10 の跳ねが赤になる =="
  sed 's/--tests-dir "\$SCRIPT_DIR"//' "$RX4/run-all.sh" >"$RX4/run-all-mut.sh"
  if [[ "$(grep -c -- '--tests-dir "\$SCRIPT_DIR"' "$RX4/run-all.sh")" -ne 1 \
    || "$(grep -c -- '--tests-dir "\$SCRIPT_DIR"' "$RX4/run-all-mut.sh")" -ne 0 ]]; then
    bad "W11: 配線除去変異の差し替えが当たっていない（W11 は空振りする）"
  else
    rm -f "$WORK/spike.seen"
    if env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_SKIP \
      -u FF_RUN_ALL_ELAPSED_RECORD -u FF_TIME_BUDGET_CALIBRATION_MS -u FF_RUN_ALL_TIME_BUDGET \
      FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_GATE_RECORD=0 FF_DEV_TOOLKIT_STATE_DIR="$WORK/state" FF_RUN_ALL_JOBS=2 \
      bash "$RX4/run-all-mut.sh" >"$WORK/rout" 2>&1; then
      RC=0
    else
      RC=$?
    fi
    OUT="$(cat "$WORK/rout")"
    if [[ "$RC" -ne 0 ]] && has "$OUT" "time-budget: judged=2 over=1" && ! has "$OUT" "time-budget-remeasure:"; then
      ok "W11: 変異検出 — --tests-dir 配線を外した変異では W10 の跳ねが rc=${RC} / over=1 で赤になる"
    else
      bad "W11: 配線除去変異が赤にならない（rc=${RC}）"
      printf '%s\n' "$OUT" | tail -25 | sed 's/^/    | /' >&2
    fi
  fi
fi

echo
FF_REACHED_END=1
if [[ "$FAIL" -gt 0 ]]; then
  echo "✗ time-budget: ${FAIL} 件失敗（通過 ${PASS} 件）" >&2
  exit 1
fi
echo "✓ time-budget: ${PASS} 件すべて通過"
