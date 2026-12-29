#!/usr/bin/env bash
# 空振り検出: 時間予算だけが赤のときの変更範囲の案内を消すと F0、赤だけの回し直しで出すと F2 が赤になる。
# 空振り検出: 対照は全 90 件が緑。run-all.sh・check-merge-freshness.sh・public-layout の写しへ、判定・記録・名簿の条件を 1 つずつ外す変異 50 種を当て、すべて赤（例: 回し始める前に 1 回を使い切る記録を戻すと B10・C12、通しの始めに前の回の結果を使えなくしないと C8・C11、使用済みの検査の照合を外すと C2 など 7 件、その skip を合格の回に混ぜると E7、上限で止まった後の skip を引き継がせると G4、ブランチの照合を外すと H16、起動できない検査を赤に数えないと D7・D8、名前の照合を外すと H10、前置の照合を外すと H12・H13、必ず一緒に回す検査を足さないと B6 など 9 件、自己再起動への引き継ぎを消すと K1、名簿から 1 本を外すか名前を変えると A1）。一覧を疑似 suite へ差し替えられない回と、記録を変えられていない回（H）も赤（2026-12-25 macOS / bash 3.2 実測）。
#
# verify.sh — 赤の検査だけの回し直し（tests/run-all.sh の FF_RUN_ALL_RERUN_RED=1。ADR-106 規則 A・C。
# Issue `#3394`）の回帰検証
#
# 目的: 「同じコミットで 1 本だけ赤だったとき、その検査だけを 1 回回し直して合格にできる」を固定し、同じ
# 仕組みが偽の合格を作る経路（回数・コミット・作業ツリー・検査の一覧・外の状態で結果が変わる検査・必須の
# 検査の skip・時間の予算）を 1 つずつ赤にする。
#
# 既定一覧の回でしか使えない仕組みなので、SCRIPTS などを疑似 suite 5 本へ差し替えた複製ランナーを隔離した
# 一時 git リポジトリへ置いて回す。時間の予算は、筋書きどおりに答える budget.sh へ差し替える。回し直しは、
# 赤の回が出力したコマンドをそのまま実行する（案内と実装のずれも同じ検査で赤にする）。記録器と照合スクリプト
# だけの振る舞いは tests/merge-freshness が受け持つ。
#
# tests/run-all の case にしない理由: あちらは時間の予算の余裕が小さく、直列の 1 本なので所要も延びる。
#
# 一時領域を作れない環境では skip せず赤で終わる。
#
# run-all-depends: tests/run-all.sh tests/lib/git-fixture.sh tests/changed-select/select.sh
# run-all-depends: scripts/record-gate-head.sh scripts/check-merge-freshness.sh tests/public-layout/verify.sh
# run-all-not-depends: tests/time-budget/budget.sh 筋書きどおりに答える偽物へ差し替える（実物は読まない）
# run-all-not-depends: tests/run-all/verify.sh 並走検出が除く相手を説明するコメント
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
RUNNER="$TESTS_DIR/run-all.sh"
CHECKER="$TESTS_DIR/../scripts/check-merge-freshness.sh"

# GIT_DIR などが export された環境では外側のリポジトリへ書くので、読み込みと同時に消す
# shellcheck source=../lib/git-fixture.sh
. "$TESTS_DIR/lib/git-fixture.sh"

PASS=0
FAIL=0
RUN_OUT=""
RUN_RC=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }
dump_out() { printf '%s\n' "$RUN_OUT" | sed 's/^/    | /' >&2; }
# 下流は grep -q にしない（最初の一致で抜けると printf が SIGPIPE で落ち、pipefail で不一致に化ける）
out_matches() { [ "$(printf '%s\n' "$RUN_OUT" | grep -c -e "$1")" -gt 0 ]; }
expect_has() { if out_matches "$1"; then ok "$2"; else bad "$2 — 出力に /$1/ が無い"; dump_out; fi; }
expect_lacks() { if out_matches "$1"; then bad "$2 — 出力に /$1/ がある"; dump_out; else ok "$2"; fi; }
same() { # <期待> <実際> <検査名>
  if [ "$1" = "$2" ]; then ok "$3"; else bad "$3 — 期待 '$1' / 実際 '$2'"; dump_out; fi
}
expect_rc() { same "$1" "$RUN_RC" "$2"; }

FX="$(mktemp -d "${TMPDIR:-/tmp}/run-all-rerun-red.XXXXXX")"
REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$FX"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then rc=1; fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
# 所要の記録などは、開発者本人の置き場へ書かない
export FF_DEV_TOOLKIT_STATE_DIR="$FX/toolkit-state"

list_of() { # <ランナーの配列名>
  awk -v head="$1=(" '
    $0 == head { on = 1; next }
    on && /^\)$/ { exit }
    on { gsub(/^[[:space:]]*"/, ""); gsub(/"[[:space:]]*$/, ""); if ($0 != "") print }
  ' "$RUNNER"
}

echo "== A: 必ず一緒に回す検査の名簿 =="
# 改名で黙って効かなくなることと、減ることを防ぐ。base の先行で赤になる鮮度検査は、定義からこの名簿にも入る
ext="$(list_of EXTERNAL_STATE_SUITES)"
ext_n=0
ext_bad=""
for name in $ext; do
  ext_n=$((ext_n + 1))
  [ "$(grep -cxF "    \"\$SCRIPT_DIR/${name}/verify.sh\"" "$RUNNER")" -eq 1 ] || ext_bad="${ext_bad} 未登録:${name}"
  [ "$(printf '%s\n' "$ext" | grep -cxF -- "$name")" -eq 1 ] || ext_bad="${ext_bad} 重複:${name}"
done
for name in $(list_of FRESHNESS_SUITES); do
  [ "$(printf '%s\n' "$ext" | grep -cxF -- "$name")" -eq 1 ] || ext_bad="${ext_bad} 鮮度検査の漏れ:${name}"
done
if [ "$ext_n" -ge 6 ] && [ -z "$ext_bad" ]; then
  ok "A1: 名簿の ${ext_n} 件はすべて登録一覧にあり、鮮度検査を含む"
else
  bad "A1: 名簿が減ったか、効かない名前がある（${ext_n} 件。${ext_bad:-不一致なし}）"
fi

ST="$FX/state"
REPO="$FX/repo"
PLUG="$REPO/plugins/ff"
REC="$FX/gate-record"
mkdir -p "$ST" "$PLUG/docs" "$PLUG/scripts" "$PLUG/tests/changed-select" "$PLUG/tests/time-budget"
NAMES="changelog-fragments rr-a rr-red rr-skip rr-required"

# 役は state/plan の行（<suite 名> <役>）で切り替える。走った検査の名前と、その時点の記録・環境を残す
cat > "$ST/probe.sh" <<'PROBE'
#!/usr/bin/env bash
set -euo pipefail
st="${0%/*}"
field() { sed -n "s/^$1=//p" "$st/../gate-record" 2>/dev/null; }
printf '%s\n' "$1" >>"$st/ran"
printf 'env=%s status=%s results=%s\n' "${FF_RUN_ALL_RERUN_RED-unset}" "$(field STATUS)" "$(field SUITE_RESULTS)" >>"$st/seen"
# この時点で止められた回に残る記録
cp "$st/../gate-record" "$st/midway.$1" 2>/dev/null || true
case "$(awk -v n="$1" '$1 == n { print $2 }' "$st/plan")" in
  red) echo "RED $1"; exit 1 ;;
  stale) echo "✗ 鮮度: base が先行している"; exit 1 ;;
  skip) printf '○ %s\n' "skip: 環境が無い" ;;
  hang) sleep 20 ;;
  hang-skip) if [ "$(grep -cx "$1" "$st/ran")" = 1 ]; then sleep 20; else printf '○ %s\n' "skip: 環境が無い"; fi ;;
esac
PROBE
cat > "$ST/budget.sh" <<'BUDGET'
#!/usr/bin/env bash
st="${0%/*}"
cat >/dev/null
printf '%s\n' "$*" >>"$st/budget-args"
cat "$st/budget-out"
exit "$(cat "$st/budget-rc")"
BUDGET

for name in $NAMES; do
  mkdir -p "$PLUG/tests/$name"
  # 変更範囲の選択（J）は、参照が 1 つも無い suite を常に選ぶ。rr-skip だけを選ばせない
  ref=alpha
  [ "$name" != rr-skip ] || ref=beta
  {
    printf '%s\n' '#!/usr/bin/env bash' 'ROOT="$(cd "$(dirname "$0")/../.." && pwd)"'
    printf 'REF="$ROOT/docs/%s.md"\n' "$ref"
    # 必須名簿は、本体に skip 分岐を持つ suite しか載せられない
    if [ "$name" = rr-required ]; then
      printf 'if false; then echo "○ %s"; fi\n' "skip: 名簿掲載の材料（この分岐は実行されない）"
    fi
    printf 'exec bash %q %q\n' "$ST/probe.sh" "$name"
  } > "$PLUG/tests/$name/verify.sh"
  chmod +x "$PLUG/tests/$name/verify.sh"
done
printf 'exec bash %q "$@"\n' "$ST/budget.sh" > "$PLUG/tests/time-budget/budget.sh"
printf 'alpha\n' > "$PLUG/docs/alpha.md"
printf 'beta\n' > "$PLUG/docs/beta.md"
cp "$TESTS_DIR/../scripts/record-gate-head.sh" "$PLUG/scripts/record-gate-head.sh"
cp "$TESTS_DIR/changed-select/select.sh" "$PLUG/tests/changed-select/select.sh"
# 名前を run-all.sh にしない。並走検出は、その名前のプロセスを別の全件ゲートと数える（除くのは
# tests/run-all/verify.sh の子孫だけ）ので、この suite の実行中、ほかの worktree のゲートが待ち続ける
COPY="$PLUG/tests/run-all-copy.sh"
# 上限の既定は、記録の無い suite（下の scene では rr-red だけ）に効く
awk -v names="$NAMES" '
  function fill(pre, post,   i, n, a) { n = split(names, a, " "); for (i = 1; i <= n; i++) print pre a[i] post }
  /^  SCRIPTS=\($/ { print; fill("    \"$SCRIPT_DIR/", "/verify.sh\""); skip = "  )"; next }
  /^MISS_PROBE_BASELINE=\($/ { print; fill("  ", ""); skip = ")"; next }
  /^REQUIRED_SUITES=\($/ { print; print "  rr-required"; skip = ")"; next }
  /^CHANGED_DOC_SUITES=\($/ { print; print "  \"rr-required\""; skip = ")"; next }
  /^SUITE_DEFAULT_SECONDS=1800$/ { print "SUITE_DEFAULT_SECONDS=3"; next }
  skip != "" && $0 == skip { skip = ""; print; next }
  skip != "" { next }
  { print }
' "$RUNNER" > "$COPY"
if [ "$(grep -c 'rr-required' "$COPY")" -ne 4 ] \
  || [ "$(grep -cx 'SUITE_DEFAULT_SECONDS=3' "$COPY")" -ne 1 ]; then
  echo "✗ run-all-rerun-red verify: ランナーの一覧を疑似 suite へ差し替えられない（検査が成立していません）" >&2
  exit 1
fi
ff_git_fixture_init "$REPO"
fx_commit() { git -C "$REPO" -c commit.gpgsign=false commit -qam "$1"; }
git -C "$REPO" add -A
fx_commit base
BASE="$(git -C "$REPO" rev-parse HEAD)"

CMD=""
scene() { # <plan の行（"suite 役" をカンマ区切り）>
  printf '%s\n' "$1" | tr ',' '\n' > "$ST/plan"
  : > "$ST/ran"
  : > "$ST/seen"
  : > "$ST/budget-args"
  printf '%s\t%s\n' changelog-fragments 5 rr-a 5 rr-skip 5 rr-required 5 > "$ST/rec.tsv"
}
budget() { # <終了コード> <出力>
  printf '%s\n' "$1" > "$ST/budget-rc"
  printf '%s\n' "$2" > "$ST/budget-out"
}
launch() { # [環境変数の代入...] <コマンド...>
  RUN_RC=0
  RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_SKIP \
    -u FF_RUN_ALL_ALLOW_DIRTY -u FF_RUN_ALL_WAIT -u FF_RUN_ALL_TIME_BUDGET -u FF_RELEASE_GATE_HEAD -u FF_GATE_RECORD \
    -u FF_GATE_RECORD_FILE -u FF_GATE_RECORD_IGNORE_UNTRACKED -u FF_RUN_ALL_RERUN_RED \
    FF_RUN_ALL_JOBS=3 FF_RUN_ALL_ELAPSED_RECORD="$ST/rec.tsv" "$@" 2>&1)" || RUN_RC=$?
}
first_run() { # <plan> [環境変数の代入...]: 通しの回。赤の回が案内したコマンドを CMD へ取り出す
  scene "$1"
  shift
  launch FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_GATE_RECORD_FILE="$REC" "$@" bash "$COPY"
  CMD="$(printf '%s\n' "$RUN_OUT" | awk 'on { sub(/^ */, ""); print; exit } /^↻ 同じコミットのまま/ { on = 1 }')"
}
rerun() { # <plan> [環境変数の代入...]: 案内されたコマンドをそのまま実行する
  scene "$1"
  shift
  if [ -z "$CMD" ]; then
    RUN_RC=255
    RUN_OUT="（案内されたコマンドが無い）"
    return 0
  fi
  launch "$@" bash -c "$CMD"
}
rerun_from() { # <記録の写し> <plan> [環境変数の代入...]
  cp "$FX/$1" "$REC"
  shift
  rerun "$@"
}
field() { sed -n "s/^$1=//p" "$REC" 2>/dev/null; }
result_of() { field SUITE_RESULTS | tr ' ' '\n' | grep "^$1:" || true; }
ran() { paste -sd ' ' - < "$ST/ran"; }
sorted() { tr ' ' '\n' | LC_ALL=C sort | paste -sd ' ' -; }
# マージ前の照合の答え: `rc=<終了コード> <1 行目>`
check() { # [照合スクリプトの引数...]
  local out rc=0
  out="$(cd "$REPO" && bash "$CHECKER" --remote-head "$(git rev-parse HEAD)" --record "$REC" "$@" 2>/dev/null)" || rc=$?
  printf 'rc=%s %s' "$rc" "${out%%$'\n'*}"
}
# 断った回: 検査を 1 つも回さず、記録を変えず、理由を名乗って 1 で終わる。$FX/before は直前の記録の写し
refused() { # <理由の一部> <検査名>
  if [ "$RUN_RC" -eq 1 ] && [ ! -s "$ST/ran" ] && out_matches "^✗ 赤の検査だけの回し直しはできない: .*$1" \
    && cmp -s "$REC" "$FX/before"; then
    ok "$2"
  else
    bad "$2 — rc=${RUN_RC} 走った検査='$(ran)'"
    dump_out
  fi
}

budget 0 "time-budget: judged=3 over=0"

echo "== B: 1 本だけ赤 → 赤だけ回し直して合格 =="
first_run "rr-red red,rr-skip skip"
expect_rc 1 "B1: 1 本だけ赤の通しは赤"
same "changelog-fragments:pass rr-a:pass rr-red:red rr-skip:skip rr-required:pass" "$(field SUITE_RESULTS)" \
  "B2: 赤の回が検査ごとの結果を記録に残す"
same 1 "$(grep -c -- '--tests-dir' "$ST/budget-args" || true)" "B3: 通しの回の予算は測り直しつきで判定する"
same "rc=2 FRESHNESS=UNDETERMINED" "$(check)" "B4: 赤の記録は照合で合格にならない"
cp "$REC" "$FX/good"
GOOD_CMD="$CMD"

rerun "rr-skip skip"
expect_rc 0 "B5: 案内のコマンドで赤の検査だけを回し直して合格"
same "changelog-fragments rr-red rr-skip" "$(ran)" "B6: 回すのは赤と skip の検査、外の状態で結果が変わる検査だけ"
expect_has '^suites: selected=3 registered=5$' "B7: 部分実行の件数を出す"
expect_has '^1 回だけ回し直して合格: rr-red（' "B8: 回し直した検査の名前を結果に出す"
expect_lacks '^🧵 並列実行' "B9: 同時実行数の指定があっても 1 本ずつ回す"
same "env=unset status=fail results=" "$(LC_ALL=C sort -u "$ST/seen")" \
  "B10: 検査が走る前に 1 回を使い切った記録になり、指定は検査へ漏れない"
same "1 0" "$(grep -c '^judge ' "$ST/budget-args" || true) $(grep -c -- '--tests-dir' "$ST/budget-args" || true)" \
  "B11: 回し直しの回も予算を判定し、測り直しはしない"
same "partial fast rr-red" "$(field STATUS) $(field MODE) $(field RERUN_SUITES)" \
  "B12: 部分実行のまま、回し直した検査の名前を付けて記録する"
same "changelog-fragments rr-a rr-red rr-required" "$(field SUITES | sorted)" "B13: 前の回の合格も検証済みの一覧に載せる"
same "rc=0 " "$(check)" "B14: マージ前の照合が、無出力で合格と判定する"
cp "$REC" "$FX/before"
rerun ""
refused "直前の記録が赤の回ではない" "B15: 合格した後の回し直しは断る"

echo "== C: 回し直してもう一度赤 =="
rerun_from good "rr-red red,rr-skip skip"
expect_rc 1 "C1: 回し直しでもう一度赤なら赤"
same "fail " "$(field STATUS) $(field SUITE_RESULTS)" "C2: 引き継ぐ結果を記録に残さない"
expect_has '^↻ この回の赤は、赤の検査だけの回し直しでは合格にできません' "C3: 回し直しを案内しない"
same "rc=2 FRESHNESS=UNDETERMINED" "$(check)" "C4: 照合で合格にならない"
cp "$REC" "$FX/before"
rerun ""
refused "引き継げる検査ごとの結果が無い" "C5: 3 回目は断る"
first_run "rr-red red"
same "1 rr-red:red" "$RUN_RC $(result_of rr-red)" "C6: 最初から通しで回した回は、同じ検査の赤でも新しい 1 回目になる"
rerun ""
same "0 rc=0 " "$RUN_RC $(check)" "C7: その後の回し直しは合格にできる"
# 赤を見せた通しを途中で止めても、その前の回の結果で合格にさせない。止めた回に残る記録は、検査から見た写しで作る
cp "$FX/good" "$REC"
first_run "rr-a red,rr-skip skip"
cp "$ST/midway.rr-a" "$FX/before"
rerun_from before "rr-skip skip"
refused "引き継げる検査ごとの結果が無い" "C8: 途中で止めた通しの後は、その前の赤の結果では回し直せない"
first_run ""
cp "$REC" "$FX/before"
first_run "rr-a red"
same "STATUS=pass" "$(grep '^STATUS=' "$ST/midway.rr-a")" "C9: 合格の記録は、通しの始めでは変えない"
cp "$FX/good" "$REC"
first_run "rr-a red" FF_GATE_RECORD=0
same "1 同じ" "$RUN_RC $(cmp -s "$REC" "$FX/good" && echo 同じ)" "C10: 記録を止めた通しは、前の回の記録に触れない"
# 記録器の一時ファイル名だけが長さの上限を超え、読めるが書けない記録になる（権限で作ると root で効かない）
LONG="$FX/$(printf 'g%.0s' {1..250})"
cp "$FX/good" "$LONG"
first_run "rr-a red" FF_GATE_RECORD_FILE="$LONG"
same "1  1" "$RUN_RC $(ran) $(printf '%s\n' "$RUN_OUT" | grep -c '^✗ 前の赤の回の記録を無効にできない')" \
  "C11: 通しの始めに前の回の結果を使えなくできなければ、検査を回さずに止まる"
CMD="$GOOD_CMD"
scene ""
launch bash -c "${GOOD_CMD/"$REC"/$LONG}"
same "1  同じ" "$RUN_RC $(ran) $(cmp -s "$LONG" "$FX/good" && echo 同じ)" \
  "C12: 回し直しを始めた記録を書けなければ、検査を回さずに断る"

echo "== D: 必須の検査の skip、赤だった検査の skip（全件モード）、起動できない検査 =="
first_run "rr-required skip" FF_RUN_ALL_FULL=1
expect_rc 1 "D1: 必須の検査が skip した通しは赤"
same "FF_RUN_ALL_FULL=1 rr-required:red" "$(field RUN_PREFIX) $(result_of rr-required)" \
  "D2: 必須の検査の skip を赤として記録し、前置を残す"
cp "$REC" "$FX/full"
rerun "rr-required skip" FF_RUN_ALL_ALLOW_SKIP=all
expect_rc 1 "D3: 赤だった検査は、skip を許す指定があっても合格だけを受ける"
same "fail " "$(field STATUS) $(field SUITE_RESULTS)" "D4: 1 回を使い切っている"
rerun_from full ""
expect_rc 0 "D5: 必須の検査が合格すれば合格"
same "partial full rr-required rc=0 " "$(field STATUS) $(field MODE) $(field RERUN_SUITES) $(check)" \
  "D6: 全件モードの記録も、照合が合格と判定する"
# 実行権限の違いで作業ツリーを変更ありにしない（見たいのは起動できない検査の扱い）
git -C "$REPO" config core.fileMode false
chmod -x "$PLUG/tests/rr-red/verify.sh"
first_run ""
same "1 rr-red:red" "$RUN_RC $(result_of rr-red)" "D7: 起動できない検査は赤として記録する"
rerun ""
same "1 fail " "$RUN_RC $(field STATUS) $(field SUITE_RESULTS)" "D8: 回し直しでも起動できなければ赤で、1 回を使い切っている"
chmod +x "$PLUG/tests/rr-red/verify.sh"
git -C "$REPO" config core.fileMode true
first_run "rr-red red" FF_RUN_ALL_FULL=1 FF_RELEASE_GATE_HEAD="$BASE"
same "1 rr-red:red " "$RUN_RC $(result_of rr-red) $CMD" "D9: 公開の検査の段の赤では、回し直しのコマンドを案内しない"
for plan in "changelog-fragments stale" "rr-red red,changelog-fragments stale"; do
  first_run "$plan"
  same "1  0" "$RUN_RC $CMD $(printf '%s\n' "$RUN_OUT" | grep -c '^↻')" \
    "D10: base の先行による赤を含む回（${plan}）では、回し直しを案内しない"
done

echo "== E: 一緒に回した検査が初めて赤 =="
CMD="$GOOD_CMD"
rerun_from good "changelog-fragments red"
expect_rc 1 "E1: 一緒に回した検査が初めて赤なら赤"
same "changelog-fragments:red rr-red:pass-used" "$(result_of changelog-fragments) $(result_of rr-red)" \
  "E2: まだ 1 回を使っていない検査の赤だけなので、結果を残す"
rerun ""
expect_rc 0 "E3: その検査も 1 回だけ回し直して合格にできる"
same "changelog-fragments" "$(ran)" "E4: 赤だった検査だけを回す"
same "changelog-fragments rr-red" "$(field RERUN_SUITES | sorted)" "E5: 先に回し直した検査の名前も残す"
# 赤 → 回し直しで合格 → 次の回し直しで skip。ほかに赤が無い回なので、合否そのものを赤にしないと合格になる
first_run "changelog-fragments red,rr-skip skip"
rerun "rr-skip red"
same "1 changelog-fragments:pass-used rr-skip:red" "$RUN_RC $(result_of changelog-fragments) $(result_of rr-skip)" \
  "E6: skip だった検査が初めて赤になった回も、その検査はまだ 1 回だけ回し直せる"
rerun "changelog-fragments skip"
same "1 fail  rc=2" "$RUN_RC $(field STATUS) $(field SUITE_RESULTS) $(check | cut -d' ' -f1)" \
  "E7: 前の回し直しで合格した検査が、次の回し直しで skip なら赤"

echo "== F: 時間の予算（測り直しは 1 回の回し直しに数える） =="
budget 1 "✗ 時間予算: rr-a が上限を超えた"
first_run ""
same "1" "$RUN_RC" "F0: 予算だけが赤でも失敗"
expect_has '^↻ .*回し直しでは合格にできません.*通常 PR のマージ前は FF_RUN_ALL_CHANGED=1 bash .*run-all-copy[.]sh' "F0: 予算超過なら通常 PR の変更範囲のコマンドも示す"
first_run "rr-red red"
same "fail " "$(field STATUS) $(field SUITE_RESULTS)" "F1: 予算を超えた回は結果を引き継がせない"
CMD="$GOOD_CMD"
rerun_from good ""
expect_lacks '通常 PR のマージ前は FF_RUN_ALL_CHANGED' "F2: 赤だけの回し直しでは起動時も失敗時も変更範囲を案内しない"
same "1 fail " "$RUN_RC $(field STATUS) $(field SUITE_RESULTS)" "F2: 回し直しで予算を超えたら赤で、1 回を使い切っている"
budget 0 "time-budget-remeasure: changelog-fragments orig=9s(norm=9s) remeasure=1s(norm=1s) limit=5s tries=1 result=ok wait=0s cpu=1"
first_run "rr-red red"
same "changelog-fragments:pass-used" "$(result_of changelog-fragments)" "F3: 予算を測り直した検査は、1 回を使ったと記録する"
budget 0 "time-budget: judged=1 over=0"
rerun "changelog-fragments red"
same "1 fail " "$RUN_RC $(field STATUS) $(field SUITE_RESULTS)" "F4: 測り直した検査が回し直しで赤なら、もう回し直せない"
budget 0 "time-budget-remeasure: changelog-fragments orig=9s(norm=9s) remeasure=1s(norm=1s) limit=5s tries=1 result=ok wait=0s cpu=1"
first_run "rr-red red,rr-skip skip"
budget 0 "time-budget: judged=1 over=0"
rerun "changelog-fragments skip,rr-skip red"
same "1 fail " "$RUN_RC $(field STATUS) $(field SUITE_RESULTS)" \
  "F6: 測り直した検査が回し直しで skip なら、もう回し直せない"
first_run "rr-red red" FF_RUN_ALL_TIME_BUDGET=off
same "fail " "$(field STATUS) $(field SUITE_RESULTS)" "F5: 予算を判定していない回は結果を引き継がせない"

echo "== G: 上限で止めた検査の自動の回し直しも 1 回に数える =="
first_run "rr-red hang"
expect_has '^timeout-rerun: rr-red=timeout（' "G1: 通しの回は上限で止めた検査を 1 回だけ回し直す"
same "fail " "$(field STATUS) $(field SUITE_RESULTS)" "G2: 2 回目も止まった検査は、もう回し直せない"
first_run "rr-red hang-skip,rr-a red"
same "1 2 fail " "$RUN_RC $(grep -cx rr-red "$ST/ran") $(field STATUS) $(field SUITE_RESULTS)" \
  "G4: 自動の回し直しで skip した検査があれば、ほかの検査の赤でも結果を引き継がせない"
CMD="$GOOD_CMD"
rerun_from good "rr-red hang"
same "1 1" "$RUN_RC $(grep -cx rr-red "$ST/ran" || true)" "G3: 回し直しの回で止まった検査は、その場で赤にする"

echo "== H: 使えない記録と、併用できない指定 =="
rm -f "$REC"
rerun ""
same "1  記録なし" "$RUN_RC $(ran) $([ -e "$REC" ] || echo 記録なし)" "H1: 記録が無ければ、検査を回さず記録も作らない"
n=1
while IFS='|' read -r edit why name; do
  n=$((n + 1))
  sed "$edit" "$FX/good" > "$FX/before"
  if cmp -s "$FX/before" "$FX/good"; then
    bad "H${n}: ${name} — 記録を変えられていない（空振り）"
    continue
  fi
  rerun_from before ""
  refused "$why" "H${n}: ${name}なら断る"
done <<'CASES'
s/^RECORD_VERSION=.*/RECORD_VERSION=9/|記録の版を解釈できない|記録の版が違う
s/^COMMIT=.*/COMMIT=0000000000000000000000000000000000000000/|コミットが違う|記録のコミットが違う
s/^DIRTY=.*/DIRTY=yes/|変更が残っていた|変更が残った作業ツリーの記録
s/^SUITE_RESULTS=.*/SUITE_RESULTS=broken/|結果の形が違う|形の違う結果
s/rr-a:pass/rr-a:red-ish/|結果の形が違う|知らない状態の結果
s/rr-a:pass/rr-red:red/|同じ名前が 2 つ|同じ検査が 2 つある結果
s/ rr-required:pass//|選ばれた検査が違う|検査が 1 つ足りない結果
s/rr-required:pass/& rr-gone:pass/|選ばれた検査が違う|検査が 1 つ多い結果
s/rr-required:pass/rr-gone:pass/|選ばれた検査が違う（rr-required）|名前の違う検査が混ざる結果
s/rr-red:red/rr-red:pass/|赤の検査が無い|赤の検査が無い結果
s/^GATE=.*/RUN_PREFIX=FF_RUN_ALL_FULL=1/|前置が違う|前の回の実行モードが違う
CASES
cp "$FX/good" "$FX/before"
rerun_from good "" FF_RUN_ALL_FULL=1
refused "前置が違う" "H13: 回し直しの実行モードが違うなら断る"
for name in FF_RUN_ALL_SELECT_ONLY=1 FF_GATE_RECORD=0 FF_RUN_ALL_ALLOW_DIRTY=1 FF_RUN_ALL_TIME_BUDGET=off; do
  rerun_from good "" "$name"
  same "2 " "$RUN_RC $(ran)" "H14: ${name} とは併用できない"
done
CMD="${GOOD_CMD} $(printf '%q' "$PLUG/tests/rr-red/verify.sh")"
rerun_from good ""
same "2 " "$RUN_RC $(ran)" "H15: 検査の名指しとは併用できない"
CMD="$GOOD_CMD"
branch="$(git -C "$REPO" symbolic-ref --short HEAD)"
git -C "$REPO" checkout -q -b other
cp "$FX/good" "$FX/before"
rerun_from before ""
refused "ブランチが違う" "H16: 同じコミットでも、別のブランチの赤の記録なら断る"
git -C "$REPO" checkout -q --detach
first_run "rr-red red"
rerun ""
same "0 HEAD" "$RUN_RC $(field BRANCH)" "H17: ブランチに居ない worktree の中では回し直せる"
git -C "$REPO" checkout -q "$branch"

echo "== I: 変更の残った作業ツリー =="
CMD="$GOOD_CMD"
printf 'x\n' > "$PLUG/docs/untracked.md"
rerun_from good ""
same "止まった " "$([ "$RUN_RC" -eq 0 ] || echo 止まった) $(ran)" "I1: 変更が残った作業ツリーでは回し直さない"
first_run "rr-red red" FF_GATE_RECORD_IGNORE_UNTRACKED='plugins/ff/docs/untracked.*'
rerun ""
same "0 plugins/ff/docs/untracked.*" "$RUN_RC $(field IGNORE_UNTRACKED_PATTERNS)" \
  "I4: 未追跡ファイルを変更に数えない指定も、案内のコマンドに写す"
first_run "rr-red red" FF_RUN_ALL_ALLOW_DIRTY=1
same "fail " "$(field STATUS) $(field SUITE_RESULTS)" "I2: 変更が残ったまま回した赤は、結果を引き継がせない"
rm -f "$PLUG/docs/untracked.md"
# 記録は終わりの作業ツリーしか見ない。始めに残っていた変更が途中で消えた回は、この指定だけが手がかりになる
first_run "rr-red red" FF_RUN_ALL_ALLOW_DIRTY=1
same "no fail " "$(field DIRTY) $(field STATUS) $(field SUITE_RESULTS)" \
  "I3: 変更が残っていても回す指定の赤は、終わりの作業ツリーがきれいでも結果を引き継がせない"

echo "== J: 新しいコミットと、変更ベースの回 =="
printf 'alpha2\n' > "$PLUG/docs/alpha.md"
fx_commit change
CMD="$GOOD_CMD"
cp "$FX/good" "$FX/before"
rerun_from good ""
refused "コミットが違う" "J1: コミットが変わったら断る"
first_run "rr-red red" FF_RUN_ALL_CHANGED="$BASE"
same "changelog-fragments:pass rr-a:pass rr-red:red rr-required:pass" "$(field SUITE_RESULTS)" \
  "J2: 変更ベースの赤の回は、選んだ検査の結果だけを残す"
rerun ""
expect_rc 0 "J3: 変更ベースの回も、赤の検査だけを回し直して合格"
same "changelog-fragments rr-red" "$(ran)" "J4: 選んだ検査のうち、赤と必ず回す検査だけを回す"
same "partial changed ${BASE} rr-red" "$(field STATUS) $(field MODE) $(field COVERS_DIFF) $(field RERUN_SUITES)" \
  "J5: 差分を覆った印と、回し直した検査の名前を記録する"
same "rc=2 DIFF_COVERED=yes" "$(check --base "$BASE")" "J6: 照合は、1 回で通った変更ベースの回と同じ答えを返す"

echo "== K: 指定の受け渡し =="
# 引き継ぎを落とすと、頼まれていない通しの実行が始まる
line="$(grep -n 'export FF_RUN_ALL_RERUN_RED=1$' "$RUNNER" | cut -d: -f1)" || line=""
if [ -n "$line" ] && [ "$(sed -n "$((line + 1))p" "$RUNNER" | grep -c '^ *exec bash "\$SELF_PATH"')" -eq 1 ]; then
  ok "K1: 自己再起動の直前で、赤の回し直しの指定を戻している"
else
  bad "K1: 自己再起動へ、赤の回し直しの指定を引き継いでいない"
fi
# 待機明けに出すコマンドは、ここでは出させられない。組み立てる関数だけを取り出して回す
{
  printf '%s\n' 'set -euo pipefail' 'CHANGED_REQUESTED=0 FULL_EXPLICIT=1 USING_DEFAULT_SCRIPTS=1 SELF_PATH=run-all.sh' '_ff_orig_args=()'
  for name in ff_run_guard_prefix ff_run_mode_prefix ff_post_wait_build_rerun_cmd; do
    awk -v head="${name}() {" '$0 == head { on = 1 } on { print } on && /^}$/ { exit }' "$RUNNER"
  done
  printf '%s\n' ff_post_wait_build_rerun_cmd
} > "$FX/post-wait.sh"
launch FF_GATE_RECORD_FILE=/r FF_GATE_RECORD_IGNORE_UNTRACKED='a/*:b c' FF_RUN_ALL_ALLOW_SKIP=x bash "$FX/post-wait.sh"
same "FF_GATE_RECORD_FILE=/r FF_GATE_RECORD_IGNORE_UNTRACKED=a/\\*:b\\ c FF_RUN_ALL_ALLOW_SKIP=x FF_RUN_ALL_WAIT=1 FF_RUN_ALL_FULL=1 bash run-all.sh" \
  "$RUN_OUT" "K2: 待機明けに出すコマンドは、記録と必須 skip の指定を写す"
launch bash "$FX/post-wait.sh"
same "FF_RUN_ALL_WAIT=1 FF_RUN_ALL_FULL=1 bash run-all.sh" "$RUN_OUT" "K3: 指定が無ければ前置を足さない"
same "2 2" "$(grep -c '^ *env -u FF_RUN_ALL_FULL ' "$TESTS_DIR/public-layout/verify.sh") $(grep '^ *env -u FF_RUN_ALL_FULL ' "$TESTS_DIR/public-layout/verify.sh" | grep -c -- ' -u FF_RUN_ALL_RERUN_RED ')" \
  "K4: 公開配置の検査は、起動する 2 か所のどちらでも赤の回し直しの指定を外す"

echo ""
if [ "$FAIL" -gt 0 ]; then
  echo "✗ run-all-rerun-red verify: $FAIL 件失敗（$PASS 件は通過）" >&2
  REACHED_END=1
  exit 1
fi
echo "✓ run-all-rerun-red verify: 全 $PASS 件 pass"
REACHED_END=1
