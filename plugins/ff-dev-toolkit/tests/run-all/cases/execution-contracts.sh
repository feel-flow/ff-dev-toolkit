# shellcheck shell=bash
# RUN_OUT / RUN_RC は source 元の verify.sh の expect_* が読む（このファイル単体では未使用に見える）
# shellcheck disable=SC2034
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# case 48〜51・53: 境界の継承・起動順・再実行コマンド
#
# verify.sh から source される（ok / bad / expect_* / run_runner / RUN_OUT / RUN_RC / RUNNER / TESTS_DIR を共有）。
# 読む順序は verify.sh の一覧が正本で、前の cases の fixture と関数を後ろの cases が使う（Issue `#2696`）。

echo ""
echo "== case 48: asdd-hook-gate はルートまで遡っても '//' で始まるパスを検査しない =="
# Windows の Git Bash は先頭の '//' を UNC（\\.asdd）と読み、git 管理外の cwd から hook を起動するたびに
# ネットワーク上の共有を照会して遅くなり、ときどき設定ありと判定していた（Issue `#2020`）。
# git 管理外の一時ディレクトリを cwd にして xtrace を取り、遡りがルートの '/.asdd' まで届いたこと（針）と、
# '//' で始まるパスを作っていないことを見る。
# $1 = asdd-hook-gate.sh。ASDD_WALK_TRACE に xtrace を入れる
asdd_walk_trace() {
  ASDD_WALK_TRACE="$(cd "$ASDD_WALK_DIR" && bash -xc '. "$1"; asdd_hook_enabled hooks' _ "$1" 2>&1 >/dev/null)" || :
}
ASDD_WALK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ff-asdd-walk.XXXXXX" 2>&1)" || ASDD_WALK_DIR=""
if [ -z "$ASDD_WALK_DIR" ] || [ ! -d "$ASDD_WALK_DIR" ]; then
  bad "case 48: 一時領域を作成できず、遡りを実測できません: $ASDD_WALK_DIR"
else
  asdd_walk_trace "$TESTS_DIR/../hooks/asdd-hook-gate.sh"
  case "$ASDD_WALK_TRACE" in
    *' -e /.asdd/config.json '*) asdd_walk_reached=1 ;;
    *) asdd_walk_reached=0 ;;
  esac
  case "$ASDD_WALK_TRACE" in
    *'//.asdd'* | *'//.git'*) asdd_walk_unc=1 ;;
    *) asdd_walk_unc=0 ;;
  esac
  if [ "$asdd_walk_unc" -eq 1 ]; then
    bad "asdd-hook-gate が '//' で始まるパスを検査している（Windows では UNC になる）"
  elif [ "$asdd_walk_reached" -eq 0 ]; then
    bad "case 48: 遡りがルートの '/.asdd' まで届いていない（一時領域が git 管理下、または xtrace が取れていない）"
  else
    ok "asdd-hook-gate はルートの '/.asdd' まで遡り、'//' で始まるパスを作らない"
  fi
  # 変異: ルートで '//' を作る元の形へ戻すと赤になる（検査の検出力）
  cp "$TESTS_DIR/../hooks/asdd-hook-gate.sh" "$ASDD_WALK_DIR/gate-mut.sh"
  sed 's/^    base="\${root%\/}"$/    base="$root"/' "$ASDD_WALK_DIR/gate-mut.sh" > "$ASDD_WALK_DIR/gate-mut.sh.new"
  mv -f "$ASDD_WALK_DIR/gate-mut.sh.new" "$ASDD_WALK_DIR/gate-mut.sh"
  if grep -qx '    base="$root"' "$ASDD_WALK_DIR/gate-mut.sh"; then
    asdd_walk_trace "$ASDD_WALK_DIR/gate-mut.sh"
    case "$ASDD_WALK_TRACE" in
      *'//.asdd'*) ok "case 48 の変異: ルートで '//' を作る形へ戻すと検出できる" ;;
      *) bad "case 48 の変異: ルートで '//' を作る形へ戻しても '//' が xtrace に現れない（検出力なし）" ;;
    esac
  else
    bad "case 48 の変異が当たっていない（base の代入行が見つからない）"
  fi
  rm -rf "$ASDD_WALK_DIR"
fi

# case 49: resource の root handoff を suite 全体へ渡した回は起動前に止める。
echo "== case 49: root handoff の継承を起動境界で検出する =="
HANDOFF_DIR="$(mktemp -d "${TMPDIR:-/tmp}/root-handoff.XXXXXX" 2>&1)" || HANDOFF_DIR=""
if [ -z "$HANDOFF_DIR" ] || [ ! -d "$HANDOFF_DIR" ]; then
  bad "case 49: 一時領域を作れず root handoff の起動境界を実測できません"
else
cp "$RUNNER" "$HANDOFF_DIR/run-all.sh"
cat > "$HANDOFF_DIR/sentinel.sh" <<'SH'
#!/usr/bin/env bash
printf 'launched\n' >> "$ROOT_PROBE_SENTINEL"
SH
chmod +x "$HANDOFF_DIR/sentinel.sh"

handoff_probe() {
  local runner="$1" mode="$2" rc=0 output
  rm -f "$HANDOFF_DIR/sentinel"
  if [ "$mode" = default ]; then
    output="$(env -u FF_RUN_ALL_NESTED FF_DEV_TOOLKIT_ROOT=handoff-sensitive-value ROOT_PROBE_SENTINEL="$HANDOFF_DIR/sentinel" FF_GATE_RECORD=0 bash "$runner" 2>&1)" || rc=$?
  else
    output="$(FF_DEV_TOOLKIT_ROOT=handoff-sensitive-value ROOT_PROBE_SENTINEL="$HANDOFF_DIR/sentinel" FF_GATE_RECORD=0 bash "$runner" "$HANDOFF_DIR/sentinel.sh" 2>&1)" || rc=$?
  fi
  [[ "$rc" -eq 3 && ! -e "$HANDOFF_DIR/sentinel" \
    && "$output" == *FF_DEV_TOOLKIT_ROOT* && "$output" == *'env -u FF_DEV_TOOLKIT_ROOT'* \
    && "$output" != *handoff-sensitive-value* ]]
}
for _handoff_mode in default explicit; do
  if handoff_probe "$HANDOFF_DIR/run-all.sh" "$_handoff_mode"; then
    ok "root handoff / ${_handoff_mode}: rc3・suite未起動・変数名と解除方法・値を非表示"
  else
    bad "root handoff / ${_handoff_mode}: 起動前停止の契約が崩れた"
  fi
done

for _handoff_env in unset empty; do
  rm -f "$HANDOFF_DIR/sentinel"
  _handoff_rc=0
  if [ "$_handoff_env" = unset ]; then
    env -u FF_DEV_TOOLKIT_ROOT ROOT_PROBE_SENTINEL="$HANDOFF_DIR/sentinel" FF_GATE_RECORD=0 bash "$HANDOFF_DIR/run-all.sh" "$HANDOFF_DIR/sentinel.sh" > "$HANDOFF_DIR/clean.out" 2>&1 || _handoff_rc=$?
  else
    FF_DEV_TOOLKIT_ROOT='' ROOT_PROBE_SENTINEL="$HANDOFF_DIR/sentinel" FF_GATE_RECORD=0 bash "$HANDOFF_DIR/run-all.sh" "$HANDOFF_DIR/sentinel.sh" > "$HANDOFF_DIR/clean.out" 2>&1 || _handoff_rc=$?
  fi
  if [[ "$_handoff_rc" -eq 0 && -s "$HANDOFF_DIR/sentinel" ]]; then
    ok "root handoff / ${_handoff_env}: 明示suiteは従来どおり実行される"
  else
    bad "root handoff / ${_handoff_env}: 正常実行を誤拒否した"
  fi
done

# 既定・検査専用モードはトップレベル起動を測るため、外側の入れ子防止フラグだけ解除する。
# suite を実行しない宣言ダンプ・登録照合は、実体のツリーで従来の早期終了を測る。
for _handoff_meta in FF_RUN_ALL_DUMP_DECLARATIONS FF_RUN_ALL_CHECK_REGISTRATION; do
  if env -u FF_RUN_ALL_NESTED FF_DEV_TOOLKIT_ROOT=handoff-sensitive-value "${_handoff_meta}=1" bash "$TESTS_DIR/run-all.sh" > "$HANDOFF_DIR/meta.out" 2>&1 && [ -s "$HANDOFF_DIR/meta.out" ]; then
    ok "root handoff: ${_handoff_meta} の検査専用モードを誤拒否しない"
  else
    bad "root handoff: ${_handoff_meta} の早期終了が失敗・空振り"
  fi
done

# 診断と同じ root 固定を、同梱 resource 単体で使う正規経路は止めない。
_handoff_plugin="$(cd "$TESTS_DIR/.." && pwd -P)"
if FF_DEV_TOOLKIT_ROOT="$_handoff_plugin" bash "$_handoff_plugin/scripts/finish.sh" knowledge-commit status > "$HANDOFF_DIR/resource.out" 2>&1; then
  ok "root handoff: resource 単体の正規な固定契約を維持"
else
  bad "root handoff: resource 単体の正規経路が失敗"
fi

# 針の不在・改名・書式変更は成功と読まない。診断を外した写しは検査が落ちることも実測する。
# 変異の対象となるシェル変数式を展開せず照合する。
# shellcheck disable=SC2016
_handoff_predicate='if [[ -n "${FF_DEV_TOOLKIT_ROOT:-}" ]]; then'
if [ "$(grep -cFx -- "$_handoff_predicate" "$RUNNER")" -eq 1 ]; then
  # 本文中の変数式を変異対象のリテラルとして扱う。
  # shellcheck disable=SC2016
  sed 's/^if \[\[ -n "${FF_DEV_TOOLKIT_ROOT:-}" \]\]; then$/if false; then/' "$RUNNER" > "$HANDOFF_DIR/mutant.sh"
  if cmp -s "$RUNNER" "$HANDOFF_DIR/mutant.sh"; then
    bad "root handoff: 診断除去の変異が適用されていない"
  elif handoff_probe "$HANDOFF_DIR/mutant.sh" explicit; then
    bad "root handoff: 診断を除去しても検査が緑（検出力なし）"
  else
    ok "root handoff: 診断除去の変異は起動前停止の検査を赤にする"
  fi
else
  bad "root handoff: 対象の条件が不在・重複・改名（空振り）"
fi
rm -rf "$HANDOFF_DIR"
fi

echo "== case 50: 並列実行は前回の経過秒の長い順に起動し、出力は登録順のまま（Issue \`#2535\`） =="
# 起動順は slow-a〜d の probe ログ（開始の `S <名前>` 行）から読む。同時実行数 2 で 4 本を渡すと、
# 最初の 2 本が同時に起動し、残りの 2 本はどちらかが終わる 2 秒後まで起動しない。そこで「最初の
# 2 本の集合」だけを比べる（同時に起動した 2 本の間の前後は競合で揺れるので比べない）。並列の回は
# FF_RUN_ALL_PROBE_RENDEZVOUS=1 で、先に起動した 1 本がもう 1 本の開始を待ってから眠るようにする
# （負荷で 2 本目の起動が 2 秒を超えて遅れても、3 本目が先に「最初の 2 本」へ紛れ込まない）。
# 入れ子判定に当たらないよう FF_RUN_ALL_NESTED を落とし、外側から記録の上書きが漏れないよう
# FF_RUN_ALL_ELAPSED_RECORD も落としてから、必要な回だけ与える。
_lo_dir=""
if _lo_dir="$(mktemp -d "${TMPDIR:-/tmp}/ff-run-all-launch.XXXXXX")" && [ -d "$_lo_dir" ]; then
  _lo_run() { # <記録のパス（空なら与えない）> <同時実行数> [追加の env 代入...]
    local rec="$1" jobs="$2" rv=0
    shift 2
    [ "$jobs" -gt 1 ] && rv=1
    : > "$_lo_dir/probe.log"
    if [ -n "$rec" ]; then
      if RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ELAPSED_RECORD \
        "$@" FF_RUN_ALL_JOBS="$jobs" FF_RUN_ALL_PROBE_LOG="$_lo_dir/probe.log" FF_RUN_ALL_PROBE_RENDEZVOUS="$rv" \
        FF_RUN_ALL_ELAPSED_RECORD="$rec" FF_GATE_RECORD_FILE="$RUN_GATE_RECORD" bash "$RUNNER" \
        "$FIXTURES/slow-a/verify.sh" "$FIXTURES/slow-b/verify.sh" \
        "$FIXTURES/slow-c/verify.sh" "$FIXTURES/slow-d/verify.sh" 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
    else
      if RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ELAPSED_RECORD \
        "$@" FF_RUN_ALL_JOBS="$jobs" FF_RUN_ALL_PROBE_LOG="$_lo_dir/probe.log" FF_RUN_ALL_PROBE_RENDEZVOUS="$rv" \
        FF_GATE_RECORD_FILE="$RUN_GATE_RECORD" bash "$RUNNER" \
        "$FIXTURES/slow-a/verify.sh" "$FIXTURES/slow-b/verify.sh" \
        "$FIXTURES/slow-c/verify.sh" "$FIXTURES/slow-d/verify.sh" 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
    fi
  }
  # 最初に起動した 2 本を名前順に空白区切りで返す。probe ログが 4 本分そろっていなければ空を返す
  # （空のログ・欠けたログを「どちらの順でもない」まま緑にしない）。
  _lo_first2() {
    awk '$1 == "S" { n++; if (n <= 2) f[n] = $2 } END { if (n != 4) exit; if (f[1] > f[2]) { t = f[1]; f[1] = f[2]; f[2] = t } print f[1] " " f[2] }' \
      "$_lo_dir/probe.log" 2>/dev/null || true
  }
  _lo_expect_first2() { # <期待（名前順・空白区切り）> <検査名>
    local got
    got="$(_lo_first2)"
    if [ "$got" = "$1" ]; then
      ok "$2"
    else
      bad "$2 — 最初に起動した 2 本: '${got:-（probe ログが欠けている）}'"
      sed 's/^/    | /' "$_lo_dir/probe.log" >&2 || true
    fi
  }
  _lo_rows() { awk 'END { print NR }' "$1" 2>/dev/null || echo 0; }
  _lo_headers="== slow-a ==
== slow-b ==
== slow-c ==
== slow-d ==
== summary =="

  # 50-A: 記録のある 4 本は秒の降順（数値として比べる。100 秒 > 9 秒）に起動し、見出しと
  # elapsed-sec は登録順のまま
  printf 'slow-d\t9\nslow-c\t100\nslow-b\t5\nslow-a\t7\nother-suite\t99\n' > "$_lo_dir/rec.tsv"
  _lo_run "$_lo_dir/rec.tsv" 2
  expect_rc 0 "50-A: 並べ替えた並列実行で 4 本すべてが pass なら rc=0"
  expect_has '^🧵 起動順: 前回の経過秒の長い順（記録なし 0 件を先に、記録あり 4 件を秒の降順で起動）$' \
    "50-A: 並べ替えた回は起動順を 1 行で名乗る"
  _lo_expect_first2 "slow-c slow-d" "50-A: 前回の経過秒が長い 2 本（slow-c 100 秒 / slow-d 9 秒）を先に起動する（文字列ではなく数値で比べる）"
  if [ "$(printf '%s\n' "$RUN_OUT" | grep '^== ' || true)" = "$_lo_headers" ]; then
    ok "50-A: 起動順を変えても見出しは登録順に並ぶ"
  else
    bad "50-A: 起動順を変えた回の見出しが登録順でない"
  fi
  expect_has '^elapsed-sec: slow-a=[0-9]* slow-b=[0-9]* slow-c=[0-9]* slow-d=[0-9]*$' \
    "50-A: elapsed-sec の並びは登録順のまま"

  # 50-B: 実行後の記録は今回の 4 本を書き換え、今回走らなかった suite の行を残す
  if [ "$(awk -F '\t' '$1 ~ /^slow-[abcd]$/ && $2 ~ /^[0-9]+$/ && $2 + 0 >= 1 { n++ } END { print n + 0 }' "$_lo_dir/rec.tsv")" -eq 4 ] \
    && [ "$(awk -F '\t' '$1 == "slow-c" { print $2 }' "$_lo_dir/rec.tsv")" != "100" ] \
    && [ "$(awk -F '\t' '$1 == "other-suite" && $2 == "99" { n++ } END { print n + 0 }' "$_lo_dir/rec.tsv")" -eq 1 ] \
    && [ "$(_lo_rows "$_lo_dir/rec.tsv")" -eq 5 ]; then
    ok "50-B: 実行後の記録は今回の経過秒で上書きし、走らなかった suite の行を残す"
  else
    bad "50-B: 実行後の記録が期待と違う"
    sed 's/^/    | /' "$_lo_dir/rec.tsv" >&2 || true
  fi

  # 50-C: 記録に無い suite は記録のある suite より先に起動する
  printf 'slow-a\t10\nslow-b\t20\n' > "$_lo_dir/rec.tsv"
  _lo_run "$_lo_dir/rec.tsv" 2
  expect_has '^🧵 起動順: 前回の経過秒の長い順（記録なし 2 件を先に、記録あり 2 件を秒の降順で起動）$' \
    "50-C: 記録なしの件数を名乗る"
  _lo_expect_first2 "slow-c slow-d" "50-C: 記録に無い 2 本（slow-c / slow-d）を記録のある 2 本より先に起動する"

  # 50-I: 同じ秒数どうしは登録順を保つ（安定な並べ替え）
  printf 'slow-a\t10\nslow-b\t10\nslow-c\t10\nslow-d\t50\n' > "$_lo_dir/rec.tsv"
  _lo_run "$_lo_dir/rec.tsv" 2
  _lo_expect_first2 "slow-a slow-d" "50-I: 同じ秒数どうしは登録順（slow-d の次は同順位の先頭 slow-a）"

  # 50-D: 記録が無い回は登録順で起動して理由を出し、実行後に記録を作る
  rm -f "$_lo_dir/rec.tsv"
  _lo_run "$_lo_dir/rec.tsv" 2
  expect_rc 0 "50-D: 記録が無い回も rc=0"
  expect_has '^🧵 起動順: 登録順（前回の経過秒の記録がありません: ' "50-D: 記録が無い回は登録順と理由を出す"
  _lo_expect_first2 "slow-a slow-b" "50-D: 記録が無い回は登録順（slow-a / slow-b が先）"
  if [ -f "$_lo_dir/rec.tsv" ] && [ "$(_lo_rows "$_lo_dir/rec.tsv")" -eq 4 ]; then
    ok "50-D: 記録が無い回の実行後に 4 本分の記録を作る"
  else
    bad "50-D: 記録が無い回の実行後に記録が作られていない"
  fi

  # 50-E: 1 行でも形式が崩れた記録は使わず登録順で起動し、実行後は正しい行だけで書き直す。
  # 崩れた行だけを読み飛ばして残りを使う実装なら slow-c / slow-d が先になるので、起動順で区別できる。
  # 走らなかった suite の崩れた行（other-suite）も持ち越さない。
  printf 'slow-c\t40\nslow-d\t30\nslow-b\t5\nslow-a\tten\nother-suite\tbad\n' > "$_lo_dir/rec.tsv"
  _lo_run "$_lo_dir/rec.tsv" 2
  expect_rc 0 "50-E: 形式の崩れた記録でも rc=0"
  expect_has '^🧵 起動順: 登録順（前回の経過秒の記録を読めないか、形式が崩れています: ' \
    "50-E: 形式の崩れた記録は登録順と理由を出す"
  _lo_expect_first2 "slow-a slow-b" "50-E: 形式の崩れた記録は部分的に使わず登録順で起動する"
  if [ "$(awk -F '\t' 'NF == 2 && $1 ~ /^slow-[abcd]$/ && $2 ~ /^[0-9]+$/ { n++ } END { print n + 0 }' "$_lo_dir/rec.tsv")" -eq 4 ] \
    && [ "$(_lo_rows "$_lo_dir/rec.tsv")" -eq 4 ]; then
    ok "50-E: 崩れた記録は捨て、今回の 4 本だけで書き直す（走らなかった suite の崩れた行も持ち越さない）"
  else
    bad "50-E: 崩れた記録の書き直しが期待と違う"
    sed 's/^/    | /' "$_lo_dir/rec.tsv" >&2 || true
  fi

  # 50-E2: 空の記録も形式の崩れとして扱う（記録なしの suite として全件を並べ替えた形にしない）
  : > "$_lo_dir/rec.tsv"
  _lo_run "$_lo_dir/rec.tsv" 2
  expect_has '^🧵 起動順: 登録順（前回の経過秒の記録を読めないか、形式が崩れています: ' \
    "50-E2: 空の記録は登録順と理由を出す"
  _lo_expect_first2 "slow-a slow-b" "50-E2: 空の記録は登録順で起動する"

  # 50-F: 記録を与えない明示引数の実行は従来どおり（起動順の行を出さず、登録順）
  _lo_run "" 2
  expect_lacks '^🧵 起動順' "50-F: 記録を与えない明示引数の実行は起動順の行を出さない"
  _lo_expect_first2 "slow-a slow-b" "50-F: 記録を与えない明示引数の実行は登録順で起動する"

  # 50-G: 逐次実行と入れ子の実行は記録を読まず、書き換えもしない
  printf 'slow-d\t40\nslow-c\t30\nslow-b\t20\nslow-a\t10\n' > "$_lo_dir/rec.tsv"
  cp "$_lo_dir/rec.tsv" "$_lo_dir/rec.orig"
  _lo_run "$_lo_dir/rec.tsv" 1
  expect_lacks '^🧵 起動順' "50-G: 逐次実行（FF_RUN_ALL_JOBS=1）は起動順の行を出さない"
  if cmp -s "$_lo_dir/rec.tsv" "$_lo_dir/rec.orig"; then
    ok "50-G: 逐次実行は記録を書き換えない"
  else
    bad "50-G: 逐次実行が記録を書き換えた"
  fi
  _lo_run "$_lo_dir/rec.tsv" 2 FF_RUN_ALL_NESTED=1
  expect_lacks '^🧵 起動順' "50-G: 入れ子の実行は起動順の行を出さない"
  _lo_expect_first2 "slow-a slow-b" "50-G: 入れ子の実行は記録があっても登録順で起動する"
  if cmp -s "$_lo_dir/rec.tsv" "$_lo_dir/rec.orig"; then
    ok "50-G: 入れ子の実行は記録を書き換えない"
  else
    bad "50-G: 入れ子の実行が記録を書き換えた"
  fi

  # 50-H: 記録を書けない回（置き場がファイルで塞がれている）も終了コードを変えない
  : > "$_lo_dir/blocked"
  _lo_run "$_lo_dir/blocked/rec.tsv" 2
  expect_rc 0 "50-H: 記録を書けない回も rc=0（記録は検証結果ではない）"
  expect_has '^suites: total=4 run=4 passed=4 failed=0 skipped=0 not-run=0$' "50-H: 記録を書けない回も 4 本すべてを実行する"

  # 50-H2: 記録の場所がディレクトリ（読めない記録）なら登録順で理由を出し、その中へ書き込まない
  mkdir -p "$_lo_dir/recdir"
  _lo_run "$_lo_dir/recdir" 2
  expect_rc 0 "50-H2: 記録の場所がディレクトリでも rc=0"
  expect_has '^🧵 起動順: 登録順（前回の経過秒の記録を読めないか、形式が崩れています: ' \
    "50-H2: 記録の場所がディレクトリなら読めない記録として登録順と理由を出す"
  if [ -z "$(ls -A "$_lo_dir/recdir" 2>/dev/null)" ]; then
    ok "50-H2: 記録の場所がディレクトリなら、その中へ一時ファイルを残さない"
  else
    bad "50-H2: 記録の場所のディレクトリの中にファイルが作られた: $(ls -A "$_lo_dir/recdir")"
  fi

  # 50-H3: 書けない既存ディレクトリ（read-only の環境）でも、シェルのエラー文を出さない
  mkdir -p "$_lo_dir/rodir"
  chmod 555 "$_lo_dir/rodir"
  if [ -w "$_lo_dir/rodir" ]; then
    echo "  ○ skip: 書き込み権限を外せない実行者（root など）のため 50-H3 を実測できません"
  else
    _lo_run "$_lo_dir/rodir/rec.tsv" 2
    expect_rc 0 "50-H3: 書けない既存ディレクトリでも rc=0"
    expect_lacks 'rec\.tsv\.tmp\.' "50-H3: 一時ファイルを作れないシェルのエラー文を出さない（黙って何もしない）"
  fi
  chmod 755 "$_lo_dir/rodir"

  # 50-L: develop の前進を見る鮮度検査（FRESHNESS_SUITES。Issue `#3342`）は、記録の有無・形式に関係なく
  # 最初に起動し、残りは従来の並びのまま。逐次・入れ子・記録を渡さない明示引数の並びは変えない。
  # 同じ名前の疑似 suite を 6 本、登録順の途中と末尾に鮮度検査が来る並びで渡す。1 本（hold に書いた名前）が
  # 残り 5 本の終了まで 1 スロットを塞ぐので、もう 1 スロットの起動は 1 本ずつになり、開始の並びが揺れない。
  # hold 以外は hold の開始を待ってから終わる（起動が負荷で遅れても、hold は開始の 1・2 番目に入る）。
  _lf_names="lf-a lf-b shared-version-convergence lf-c changelog-fragments lf-d"
  _lf_args=()
  for _lf_n in $_lf_names; do
    mkdir -p "$_lo_dir/lf/$_lf_n"
    cat > "$_lo_dir/lf/$_lf_n/verify.sh" <<'PROBE'
#!/usr/bin/env bash
set -euo pipefail
name="${0%/*}"; name="${name##*/}"
hold="$(cat "${0%/*}/../hold")"
printf 'S %s\n' "$name" >>"$FF_RUN_ALL_PROBE_LOG"
n=0
if [ "$name" = "$hold" ]; then
  until [ "$(awk '$1 == "E" { n++ } END { print n + 0 }' "$FF_RUN_ALL_PROBE_LOG")" -ge 5 ]; do
    n=$((n + 1)); [ "$n" -le 600 ] || break; sleep 0.1
  done
elif [ -n "$hold" ]; then
  until awk -v h="$hold" '$1 == "S" && $2 == h { f = 1 } END { exit !f }' "$FF_RUN_ALL_PROBE_LOG"; do
    n=$((n + 1)); [ "$n" -le 200 ] || break; sleep 0.1
  done
fi
printf 'E %s\n' "$name" >>"$FF_RUN_ALL_PROBE_LOG"
PROBE
    chmod +x "$_lo_dir/lf/$_lf_n/verify.sh"
    _lf_args+=("$_lo_dir/lf/$_lf_n/verify.sh")
  done
  _lf_run() { # <hold の suite（空なら塞がない）> <記録のパス（空なら与えない）> <同時実行数> [追加の env 代入...]
    local hold="$1" rec="$2" jobs="$3"
    shift 3
    printf '%s' "$hold" > "$_lo_dir/lf/hold"
    : > "$_lo_dir/probe.log"
    [ -z "$rec" ] || set -- "$@" FF_RUN_ALL_ELAPSED_RECORD="$rec"
    if RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ELAPSED_RECORD \
      "$@" FF_RUN_ALL_JOBS="$jobs" FF_RUN_ALL_PROBE_LOG="$_lo_dir/probe.log" \
      FF_GATE_RECORD_FILE="$RUN_GATE_RECORD" bash "$RUNNER" "${_lf_args[@]}" 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
  }
  # 開始の並び。hold の 1 本は並びから外し、開始が 2 番目までに入っていれば先頭に「hold+」を付ける。
  # 6 本分そろわないログは空（どの期待とも一致しない）。
  _lf_order() {
    awk -v h="$(cat "$_lo_dir/lf/hold")" '
      $1 == "S" { n++; if ($2 == h) { p = n; next } o = o (o == "" ? "" : " ") $2 }
      END { if (n != 6) exit; print (h == "" ? "" : (p >= 1 && p <= 2 ? "hold+" : "late:")) o }' "$_lo_dir/probe.log"
  }
  _lf_expect() { # <期待> <検査名>
    local got
    got="$(_lf_order)"
    if [ "$got" = "$1" ]; then
      ok "$2"
    else
      bad "$2 — 開始の並び: '${got:-（probe ログが欠けている）}'"
      dump_out
    fi
  }
  _lf_note='鮮度検査 2 件（shared-version-convergence changelog-fragments）を先頭で起動'
  printf 'changelog-fragments\t1\nshared-version-convergence\t2\nlf-a\t5\nlf-b\t100\nlf-d\t9\n' > "$_lo_dir/rec.tsv"
  _lf_run changelog-fragments "$_lo_dir/rec.tsv" 2
  expect_rc 0 "50-L: 鮮度検査を先頭へ動かした並列実行も rc=0"
  _lf_expect "hold+shared-version-convergence lf-c lf-b lf-d lf-a" \
    "50-L: 記録がある回は鮮度検査の 2 本を最初に起動し、残りは記録なし・秒の降順のまま"
  expect_has "^🧵 起動順: 前回の経過秒の長い順（記録なし 1 件を先に、記録あり 5 件を秒の降順で起動）。${_lf_note}\$" \
    "50-L: 先頭へ動かした鮮度検査を起動順の行で名乗る"
  if [ "$(printf '%s\n' "$RUN_OUT" | awk '/^== / && $2 != "summary" { o = o (o == "" ? "" : " ") $2 } END { print o }')" = "$_lf_names" ]; then
    ok "50-L: 見出しは登録順のまま"
  else
    bad "50-L: 鮮度検査を先頭へ動かした回の見出しが登録順でない"
  fi
  rm -f "$_lo_dir/rec.tsv"
  _lf_run changelog-fragments "$_lo_dir/rec.tsv" 2
  _lf_expect "hold+shared-version-convergence lf-a lf-b lf-c lf-d" \
    "50-L: 記録が無い回も鮮度検査の 2 本を最初に起動し、残りは登録順"
  expect_has "^🧵 起動順: 登録順（前回の経過秒の記録がありません: .*）。${_lf_note}\$" \
    "50-L: 記録が無い回も理由と鮮度検査を名乗る"
  printf 'lf-d\t40\nlf-c\tbad\n' > "$_lo_dir/rec.tsv"
  _lf_run changelog-fragments "$_lo_dir/rec.tsv" 2
  _lf_expect "hold+shared-version-convergence lf-a lf-b lf-c lf-d" \
    "50-L: 記録の形式が崩れた回も鮮度検査の 2 本を最初に起動し、残りは登録順"
  _lf_run lf-a "" 2
  _lf_expect "hold+lf-b shared-version-convergence lf-c changelog-fragments lf-d" \
    "50-L: 記録を与えない明示引数の実行は鮮度検査も登録順のまま"
  printf 'lf-d\t40\n' > "$_lo_dir/rec.tsv"
  _lf_run "" "$_lo_dir/rec.tsv" 1
  _lf_expect "$_lf_names" "50-L: 逐次実行は鮮度検査も登録順のまま"
  _lf_run lf-a "$_lo_dir/rec.tsv" 2 FF_RUN_ALL_NESTED=1
  _lf_expect "hold+lf-b shared-version-convergence lf-c changelog-fragments lf-d" \
    "50-L: 入れ子の実行は鮮度検査も登録順のまま"

  # 50-K: 記録へ載せるのは pass した suite だけ（赤の短い秒数で、直った次の回に後ろへ回さない）
  rm -f "$_lo_dir/rec.tsv"
  if RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_PROBE_LOG \
    FF_RUN_ALL_JOBS=2 FF_RUN_ALL_ELAPSED_RECORD="$_lo_dir/rec.tsv" FF_GATE_RECORD_FILE="$RUN_GATE_RECORD" \
    bash "$RUNNER" "$FIXTURES/slow-a/verify.sh" "$FIXTURES/fail/verify.sh" 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
  expect_rc 1 "50-K: 赤を含む並べ替え実行は非 0"
  if [ "$(awk -F '\t' '$1 == "slow-a" { n++ } END { print n + 0 }' "$_lo_dir/rec.tsv" 2>/dev/null)" -eq 1 ] \
    && [ "$(awk -F '\t' '$1 == "fail" { n++ } END { print n + 0 }' "$_lo_dir/rec.tsv" 2>/dev/null)" -eq 0 ]; then
    ok "50-K: 記録には pass した suite だけを載せ、赤の suite は載せない"
  else
    bad "50-K: 赤の suite の秒数が記録に載った、または pass の行が無い"
    sed 's/^/    | /' "$_lo_dir/rec.tsv" >&2 || true
  fi

  rm -rf "$_lo_dir"
else
  bad "case 50: 一時領域を作成できず、起動順を実測できません"
fi

# 50-J: 既定一覧の実行は <git common dir>/ff-dev-toolkit/run-all-elapsed.tsv を読み書きし、同じ
# リポジトリの別 worktree からもその記録を使う。既定一覧の形は case 39 と同じ awk で SCRIPTS などを
# 差し替えた複製ランナーを、隔離した一時 git リポジトリへ置いて作る（本リポジトリの記録に触れない）。
if ! command -v git >/dev/null 2>&1; then
  echo "  ○ skip: git が無いため既定一覧の記録の置き場を実測できません（50-J の検査は 1 件も実行していません）"
else
  _lj_fx="$RUN_WORK/ff-run-all-launch-default"
  rm -rf "$_lj_fx"
  mkdir -p "$_lj_fx/repo/tests/slow-a" "$_lj_fx/repo/tests/slow-b" "$_lj_fx/repo/tests/lj-required-probe" \
    "$_lj_fx/repo/tests/changelog-fragments" "$_lj_fx/repo/scripts"
  cp "$FIXTURES/slow-a/verify.sh" "$_lj_fx/repo/tests/slow-a/verify.sh"
  cp "$FIXTURES/slow-b/verify.sh" "$_lj_fx/repo/tests/slow-b/verify.sh"
  # 既定一覧の経路でも鮮度検査が先頭で起動することを見る材料（名前だけを借りる。Issue `#3342`）
  cp "$FIXTURES/pass/verify.sh" "$_lj_fx/repo/tests/changelog-fragments/verify.sh"
  # REQUIRED_SUITES は空にできない（case 39 と同じ理由）ので、実行されない skip 分岐を持つ材料を 1 本置く。
  cat > "$_lj_fx/repo/tests/lj-required-probe/verify.sh" <<'PROBE'
#!/usr/bin/env bash
if false; then
  echo "○ skip: 名簿掲載の材料（この分岐は実行されない）"
  exit 0
fi
exit 0
PROBE
  chmod +x "$_lj_fx/repo/tests/slow-a/verify.sh" "$_lj_fx/repo/tests/slow-b/verify.sh" \
    "$_lj_fx/repo/tests/lj-required-probe/verify.sh" "$_lj_fx/repo/tests/changelog-fragments/verify.sh"
  awk '
    /^  SCRIPTS=\($/ {
      print
      print "    \"$SCRIPT_DIR/slow-a/verify.sh\""
      print "    \"$SCRIPT_DIR/slow-b/verify.sh\""
      print "    \"$SCRIPT_DIR/lj-required-probe/verify.sh\""
      print "    \"$SCRIPT_DIR/changelog-fragments/verify.sh\""
      in_scripts = 1
      next
    }
    in_scripts && /^  \)$/ { in_scripts = 0; print; next }
    in_scripts { next }
    /^REQUIRED_SUITES=\($/ { print; print "  lj-required-probe"; in_required = 1; next }
    in_required && /^\)$/ { in_required = 0; print; next }
    in_required { next }
    /^MISS_PROBE_BASELINE=\($/ { print; print "  slow-a"; print "  slow-b"; print "  lj-required-probe"; print "  changelog-fragments"; in_baseline = 1; next }
    in_baseline && /^\)$/ { in_baseline = 0; print; next }
    in_baseline { next }
    { print }
  ' "$RUNNER" > "$_lj_fx/repo/tests/run-all.sh"
  cp "$TESTS_DIR/../scripts/record-gate-head.sh" "$_lj_fx/repo/scripts/record-gate-head.sh"
  _lj_git() { git -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T -c init.defaultBranch=main "$@"; }
  _lj_setup_rc=0
  [ "$(grep -c '^  lj-required-probe$' "$_lj_fx/repo/tests/run-all.sh")" -eq 2 ] || _lj_setup_rc=1
  _lj_git -C "$_lj_fx/repo" init -q . >/dev/null 2>&1 || _lj_setup_rc=1
  _lj_git -C "$_lj_fx/repo" add -A >/dev/null 2>&1 || _lj_setup_rc=1
  _lj_git -C "$_lj_fx/repo" commit -qm "fixture" >/dev/null 2>&1 || _lj_setup_rc=1
  _lj_git -C "$_lj_fx/repo" worktree add -q -b wt "$_lj_fx/wt" >/dev/null 2>&1 || _lj_setup_rc=1
  _lj_common="$(cd "$_lj_fx/repo/.git" 2>/dev/null && pwd -P)" || _lj_setup_rc=1
  if [ "$_lj_setup_rc" -ne 0 ] || [ -z "${_lj_common:-}" ]; then
    bad "50-J: 既定一覧の複製リポジトリを用意できず実測できません（空振り）"
  else
    _lj_run() { # <ランナー>
      if RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP \
        -u FF_RUN_ALL_ELAPSED_RECORD -u FF_RUN_ALL_PROBE_LOG FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS=2 FF_GATE_RECORD_FILE="$_lj_fx/gate-record" \
        bash "$1" 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
    }
    _lj_rec="$_lj_common/ff-dev-toolkit/run-all-elapsed.tsv"
    _lj_run "$_lj_fx/repo/tests/run-all.sh"
    expect_rc 0 "50-J: 既定一覧（複製リポジトリ）の並列実行が rc=0"
    if out_matches "^🧵 起動順: 登録順（前回の経過秒の記録がありません: ${_lj_rec}）。鮮度検査 1 件（changelog-fragments）を先頭で起動\$"; then
      ok "50-J: 既定一覧は <git common dir>/ff-dev-toolkit/run-all-elapsed.tsv を絶対パスで名指しする"
    else
      bad "50-J: 既定一覧の記録の場所が期待（${_lj_rec}）と違う"
      dump_out
    fi
    if [ "$(awk -F '\t' '$1 ~ /^(slow-a|slow-b|lj-required-probe|changelog-fragments)$/ && $2 ~ /^[0-9]+$/ { n++ } END { print n + 0 }' "$_lj_rec" 2>/dev/null)" -eq 4 ]; then
      ok "50-J: 既定一覧の実行後、common dir の記録に 4 本分を書く"
    else
      bad "50-J: 既定一覧の実行後に common dir の記録が書かれていない"
    fi
    _lj_run "$_lj_fx/wt/tests/run-all.sh"
    expect_rc 0 "50-J: 同じリポジトリの別 worktree の既定一覧も rc=0"
    expect_has '^🧵 起動順: 前回の経過秒の長い順（記録なし 0 件を先に、記録あり 4 件を秒の降順で起動）。鮮度検査 1 件（changelog-fragments）を先頭で起動$' \
      "50-J: 別 worktree の既定一覧は common dir の記録を使って並べ替える"
  fi
fi

echo "== case 51: 赤の回は落ちた suite だけを回し直すコマンドを出し、そのまま実行できる（Issue \`#2533\`） =="
# 名指し実行は suite 名・ディレクトリを受けず verify.sh のパスしか受けない（OBS-282）。出したコマンドを
# 別の cwd から実際に実行し、1 本だけが走ること（not-run が 0）で「パスとして通る」ことを測る。
_rr_extract() { # 直前の RUN_OUT から再実行コマンド（案内行の次の行）を取り出す
  printf '%s\n' "$RUN_OUT" | awk '!done && f { sub(/^    /, ""); print; done = 1; f = 0 } !done && /^  落ちた suite だけを回し直す（/ { f = 1 }'
}
# 51-A: 赤と緑の混在では、赤の suite だけを絶対パスで並べる
RUN_JOBS=1 run_runner "$FIXTURES/pass/verify.sh" "$FIXTURES/fail/verify.sh"
expect_rc 1 "51-A: 赤を含む実行は非 0"
expect_has '^  落ちた suite だけを回し直す（部分実行。合格の証拠には通しの 1 回が別に要る）:$' "51-A: 赤の回は再実行の案内を出す"
_rr_cmd="$(_rr_extract)"
_rr_shape_ok=0
case "$_rr_cmd" in
  "bash /"*"/fixtures/fail/verify.sh")
    case "$_rr_cmd" in
      *"/fixtures/pass/verify.sh"*) bad "51-A: 再実行コマンドに緑の suite が混ざった: ${_rr_cmd}" ;;
      *) ok "51-A: 再実行コマンドは赤の suite だけを絶対パスで並べる"; _rr_shape_ok=1 ;;
    esac
    ;;
  *) bad "51-A: 再実行コマンドの形が違う: '${_rr_cmd:-（空）}'" ;;
esac
# 51-B: 出したコマンドを別の cwd から実行すると、赤の suite 1 本だけが走る。形が 51-A の期待どおりの
# ときだけ実行し、入れ子の印も付ける（引数の欠けたコマンドが既定一覧＝本 suite を再帰的に起動しないように。
# 入れ子の引数なし実行はランナーが拒否する）。
if [ "$_rr_shape_ok" -eq 1 ]; then
  if _rr_out="$(cd / && env -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL FF_RUN_ALL_NESTED=1 FF_RUN_ALL_JOBS=1 \
    FF_GATE_RECORD_FILE="$RUN_GATE_RECORD" bash -c "$_rr_cmd" 2>&1)"; then _rr_rc=0; else _rr_rc=$?; fi
  if [ "$_rr_rc" -eq 1 ] && [ "$(printf '%s\n' "$_rr_out" | grep -c '^suites: total=1 run=1 passed=0 failed=1 skipped=0 not-run=0$')" -eq 1 ]; then
    ok "51-B: 再実行コマンドは別の cwd からでも赤の suite 1 本だけを走らせる"
  else
    bad "51-B: 再実行コマンドがそのまま実行できない（rc=${_rr_rc}）"
    printf '%s\n' "$_rr_out" | sed 's/^/    | /' >&2
  fi
else
  bad "51-B: 再実行コマンドの形が期待と違うため実行を試せない（空振り）"
fi
# 51-C: 相対パスで渡した suite も絶対パスへ直して出す
if RUN_OUT="$(cd "$FIXTURES" && env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL FF_RUN_ALL_JOBS=1 \
  FF_GATE_RECORD_FILE="$RUN_GATE_RECORD" bash "$RUNNER" fail/verify.sh 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
case "$(_rr_extract)" in
  "bash /"*" /"*"/fail/verify.sh") ok "51-C: 相対パスで渡した suite も絶対パスで出す" ;;
  *) bad "51-C: 相対パスの suite が絶対パスになっていない: '$(_rr_extract)'" ;;
esac
# 51-D: 緑の回は案内を出さない
RUN_JOBS=1 run_runner "$FIXTURES/pass/verify.sh"
expect_lacks '^  落ちた suite だけを回し直す' "51-D: 緑の回は再実行の案内を出さない"
# 51-E: 並列実行で赤が 2 本あれば、`✗ failed:` と同じ集合・同じ並びで両方を出す
RUN_JOBS=2 run_runner "$FIXTURES/fail/verify.sh" "$FIXTURES/pass/verify.sh" "$FIXTURES/stale/verify.sh"
_rr_failed="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^✗ failed: / { sub(/^✗ failed: /, ""); print; done = 1 }')"
_rr_names="$(_rr_extract | awk '{ for (i = 3; i <= NF; i++) { n = $i; sub(/\/verify\.sh$/, "", n); sub(/^.*\//, "", n); printf "%s%s", (i == 3 ? "" : " "), n } }')"
if [ -n "$_rr_failed" ] && [ "$_rr_failed" = "fail stale" ] && [ "$_rr_names" = "$_rr_failed" ]; then
  ok "51-E: 並列実行の赤 2 本を、✗ failed: と同じ集合・同じ並びで再実行コマンドへ並べる"
else
  bad "51-E: 再実行コマンドの suite（${_rr_names:-空}）が ✗ failed:（${_rr_failed:-空}）と一致しない"
fi
# 51-F: 全件モードの回は前置 FF_RUN_ALL_FULL=1 を保つ（貼り直した再実行が別モードで緑に化けない）
RUN_FULL=1 RUN_JOBS=1 run_runner "$FIXTURES/fail/verify.sh"
case "$(_rr_extract)" in
  "FF_RUN_ALL_FULL=1 bash /"*"/fixtures/fail/verify.sh") ok "51-F: 全件モードの回は再実行コマンドに FF_RUN_ALL_FULL=1 を前置する" ;;
  *) bad "51-F: 全件モードの再実行コマンドに前置が無い: '$(_rr_extract)'" ;;
esac
# 51-G: 失敗 suite がすべて STALE に含まれるときは、部分再実行より先に通しの案内を出し、
#       部分再実行の行に確認用・マージの根拠にならないことを明示する（OBS-101）
RUN_JOBS=1 run_runner "$FIXTURES/stale/verify.sh" "$FIXTURES/pass/verify.sh"
_so_full_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^  base を取り込んで通しで 1 回回し直す（マージの根拠になる）:$/ { print NR; done = 1 }')"
_so_part_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^  落ちた suite だけを回し直す（確認用・部分実行。マージの根拠にならない）:$/ { print NR; done = 1 }')"
_so_full_cmd="$(printf '%s\n' "$RUN_OUT" | awk '!done && f { sub(/^    /, ""); print; done = 1; f = 0 } !done && /^  base を取り込んで通しで 1 回回し直す（マージの根拠になる）:$/ { f = 1 }')"
if [ -n "$_so_full_line" ] && [ -n "$_so_part_line" ] && [ "$_so_full_line" -lt "$_so_part_line" ]; then
  ok "51-G: 鮮度だけの赤では部分再実行より先に通しの案内を出し、部分側は同じ行で確認用・根拠外を明示する"
else
  bad "51-G: 鮮度だけの赤の案内順・文言が仕様と一致しない（full=${_so_full_line:-なし}, part=${_so_part_line:-なし}）"
fi
case "$_so_full_cmd" in
  "bash /"*"/tests/run-all.sh") ok "51-G2: 鮮度だけの赤で案内する通しコマンドが run-all.sh 本体である" ;;
  *) bad "51-G2: 通しコマンドの形が期待と違う: '${_so_full_cmd:-空}'" ;;
esac
case "$(_rr_extract)" in
  "bash /"*"/fixtures/stale/verify.sh") ok "51-G3: 鮮度だけの赤でも後置の部分再実行コマンドは引き続き抽出できる" ;;
  *) bad "51-G3: 後置の部分再実行コマンドが期待と違う: '$(_rr_extract)'" ;;
esac
_so_stale_cnt="$(printf '%s\n' "$RUN_OUT" | grep -c '^✗ stale (' || true)"
if [ "$_so_stale_cnt" -eq 1 ]; then
  ok "51-G4: 鮮度だけの赤で ✗ stale ( 行が 1 回だけ出る（重複出力を抑止）"
else
  bad "51-G4: 鮮度だけの赤で ✗ stale ( 行の出現回数が 1 ではない: ${_so_stale_cnt}"
fi
# 51-H: 鮮度以外の赤が 1 つでも混ざるときは、従来どおり部分再実行を先に出し通しの案内を出さない
RUN_JOBS=1 run_runner "$FIXTURES/stale/verify.sh" "$FIXTURES/fail/verify.sh"
_mix_part_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^  落ちた suite だけを回し直す（部分実行。合格の証拠には通しの 1 回が別に要る）:$/ { print NR; done = 1 }')"
_mix_stale_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^✗ stale \(/ { print NR; done = 1 }')"
if [ -n "$_mix_part_line" ] && [ -n "$_mix_stale_line" ] && [ "$_mix_part_line" -lt "$_mix_stale_line" ]; then
  ok "51-H: 鮮度以外の赤が混ざる回は従来どおり部分再実行を先に案内する"
else
  bad "51-H: 混在の赤で案内順が変わっている（part=${_mix_part_line:-なし}, stale=${_mix_stale_line:-なし}）"
fi
expect_lacks 'base を取り込んで通しで 1 回回し直す（マージの根拠になる）' "51-H2: 混在の赤では鮮度専用の通し案内を出さない"
# 51-I: 全件モードの鮮度だけの赤は、通しのコマンドにも FF_RUN_ALL_FULL=1 を前置する
RUN_FULL=1 RUN_JOBS=1 run_runner "$FIXTURES/stale/verify.sh"
_so_full_mode_cmd="$(printf '%s\n' "$RUN_OUT" | awk '!done && f { sub(/^    /, ""); print; done = 1; f = 0 } !done && /^  base を取り込んで通しで 1 回回し直す（マージの根拠になる）:$/ { f = 1 }')"
case "$_so_full_mode_cmd" in
  "FF_RUN_ALL_FULL=1 bash /"*"/tests/run-all.sh") ok "51-I: 全件モードの鮮度だけの赤は通しコマンドに FF_RUN_ALL_FULL=1 を前置する" ;;
  *) bad "51-I: 全件モードの鮮度専用通しコマンドに前置が無い: '${_so_full_mode_cmd:-空}'" ;;
esac
# 51-J: NOT_RUN が混ざる回は failed が STALE のみでも従来どおり部分再実行を先に出し通し案内を出さない
RUN_JOBS=1 run_runner "$FIXTURES/stale/verify.sh" "$FIXTURES/not-executable/verify.sh"
_nr_part_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^  落ちた suite だけを回し直す（部分実行。合格の証拠には通しの 1 回が別に要る）:$/ { print NR; done = 1 }')"
_nr_stale_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^✗ stale \(/ { print NR; done = 1 }')"
if [ -n "$_nr_part_line" ] && [ -n "$_nr_stale_line" ] && [ "$_nr_part_line" -lt "$_nr_stale_line" ]; then
  ok "51-J: NOT_RUN を伴う stale では従来どおり部分再実行を先に案内する"
else
  bad "51-J: NOT_RUN を伴う stale で案内順が変わっている（part=${_nr_part_line:-なし}, stale=${_nr_stale_line:-なし}）"
fi
expect_lacks 'base を取り込んで通しで 1 回回し直す（マージの根拠になる）' "51-J2: NOT_RUN を伴う stale では鮮度専用の通し案内を出さない"
# 51-K: REQUIRED_SKIPPED が混ざる回も failed が STALE のみでも従来どおり部分再実行を先に出し通し案内を出さない
if ! command -v git >/dev/null 2>&1; then
  bad "51-K: git が無いため必須 skip + stale の回帰を実測できない"
else
  _sr_fx="$RUN_WORK/ff-run-all-stale-required-skip"
  rm -rf "$_sr_fx"
  mkdir -p "$_sr_fx/repo/tests/stale" "$_sr_fx/repo/tests/so-required-probe" "$_sr_fx/repo/scripts"
  cp "$FIXTURES/stale/verify.sh" "$_sr_fx/repo/tests/stale/verify.sh"
  cat > "$_sr_fx/repo/tests/so-required-probe/verify.sh" <<'PROBE'
#!/usr/bin/env bash
echo "○ skip: 必須 skip と stale の混在を測る疑似 suite"
exit 0
PROBE
  chmod +x "$_sr_fx/repo/tests/stale/verify.sh" "$_sr_fx/repo/tests/so-required-probe/verify.sh"
  awk '
    /^  SCRIPTS=\($/ {
      print
      print "    \"$SCRIPT_DIR/stale/verify.sh\""
      print "    \"$SCRIPT_DIR/so-required-probe/verify.sh\""
      in_scripts = 1
      next
    }
    in_scripts && /^  \)$/ { in_scripts = 0; print; next }
    in_scripts { next }
    /^REQUIRED_SUITES=\($/ { print; print "  so-required-probe"; in_required = 1; next }
    in_required && /^\)$/ { in_required = 0; print; next }
    in_required { next }
    /^MISS_PROBE_BASELINE=\($/ { print; print "  stale"; print "  so-required-probe"; in_baseline = 1; next }
    in_baseline && /^\)$/ { in_baseline = 0; print; next }
    in_baseline { next }
    { print }
  ' "$RUNNER" > "$_sr_fx/repo/tests/run-all.sh"
  cp "$TESTS_DIR/../scripts/record-gate-head.sh" "$_sr_fx/repo/scripts/record-gate-head.sh"
  _sr_setup_rc=0
  git -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T -c init.defaultBranch=main -C "$_sr_fx/repo" init -q . >/dev/null 2>&1 || _sr_setup_rc=1
  git -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T -C "$_sr_fx/repo" add -A >/dev/null 2>&1 || _sr_setup_rc=1
  git -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T -C "$_sr_fx/repo" commit -qm "fixture" >/dev/null 2>&1 || _sr_setup_rc=1
  if [ "$_sr_setup_rc" -ne 0 ]; then
    bad "51-K: 必須 skip + stale の複製リポジトリを用意できず実測できない（空振り）"
  else
    if RUN_OUT="$(env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_ALLOW_SKIP \
      -u FF_RUN_ALL_ELAPSED_RECORD -u FF_RUN_ALL_PROBE_LOG FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_FULL=1 FF_RUN_ALL_JOBS=1 \
      FF_GATE_RECORD_FILE="$_sr_fx/gate-record" bash "$_sr_fx/repo/tests/run-all.sh" 2>&1)"; then RUN_RC=0; else RUN_RC=$?; fi
    expect_rc nz "51-K: 必須 skip + stale の既定実行が非 0"
    expect_has '^✗ 環境都合で消してはいけない suite が skip しました: so-required-probe$' "51-K: 必須 skip が記録される"
    _rq_part_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^  落ちた suite だけを回し直す（部分実行。合格の証拠には通しの 1 回が別に要る）:$/ { print NR; done = 1 }')"
    _rq_stale_line="$(printf '%s\n' "$RUN_OUT" | awk '!done && /^✗ stale \(/ { print NR; done = 1 }')"
    if [ -n "$_rq_part_line" ] && [ -n "$_rq_stale_line" ] && [ "$_rq_part_line" -lt "$_rq_stale_line" ]; then
      ok "51-K: 必須 skip を伴う stale では従来どおり部分再実行を先に案内する"
    else
      bad "51-K: 必須 skip を伴う stale で案内順が変わっている（part=${_rq_part_line:-なし}, stale=${_rq_stale_line:-なし}）"
    fi
    expect_lacks 'base を取り込んで通しで 1 回回し直す（マージの根拠になる）' "51-K2: 必須 skip を伴う stale では鮮度専用の通し案内を出さない"
  fi
fi

# case 53: ゲートの記録の制御（FF_GATE_RECORD_FILE / FF_GATE_RECORD）を suite へ継承しない（OBS-414）。
suite_cases_source "$SCRIPT_DIR/cases" gate-record-scope.sh

# case 56: suite の起動環境を開発者のグローバル／システム git 設定と作者環境変数から隔離する（ACE-2667-1）。
suite_cases_source "$SCRIPT_DIR/cases" git-env-isolation.sh

# suite-cases-end: execution-contracts.sh
