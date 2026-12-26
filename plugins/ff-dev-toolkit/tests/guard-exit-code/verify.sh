#!/usr/bin/env bash
# 空振り検出: tail の後続付き書き換えの呼び出しを除くと候補採用、再検査未完了を拒否する分岐を除くと子の非 0 による停止を測る検査が赤（各 rewrite.sh rc=1）。対照は58件成功（macOS / Bash 3.2）。
# Runtime contract for the exit-code misread guard hook (observation ledger OBS-003, Count 7).
#
# 配布物 hooks/guard-exit-code.sh を stdin JSON で直接駆動し、受け入れ条件の各分岐を
# 固定する:
#   1. ゲート起動が診断で終端する形（実測された事故形）は実行前に deny し、
#      `rc=$?` → `exit $rc` の伝播形を**実値で**案内する
#   2. 診断で終端しない呼び出し（単体起動・`&&` 連結・推奨形）は無音で素通し（偽陽性なし）
#   3. 検出器が既に持つ除外形（入力供給パイプ・単一引用符の中の同型・引数として触るだけ）
#      は止めない
#   4. 判定できないときは素通しさせず、判定不能である旨を出して deny（fail-closed）。
#      ただし fail-closed の面は**候補コマンドに限る**（検出器が壊れても無関係な
#      Bash 呼び出しは止まらない ＝ 復旧作業が可能なままである）
#
# あわせて、この hook が**判定を複製していない**ことを構造的に固定する。判定を差し替え
# 可能な検出器スタブへ向けたコピーで、hook の verdict がスタブの出力にそのまま追随する
# ことを実測する。**ただしゲート名簿の綴りだけは hook 側にも写しがある**（候補の前置
# フィルタは検出器を source する前に走るため）。その綴りが検出器と一致していることは
# 静的照合で固定する — 一致が崩れると、足したゲート名は前置フィルタで無音 exit 0 に
# なり、走査面だけが静かに欠ける（セルフレビューで 3 者が独立に指摘した形）。
#
# 変異検出（2026-09-16 実測。赤転しなかった変異は無し）:
#   - fail-closed 分岐を `exit 0` へ倒したコピーは AC4 の deny 検査を赤にする
#   - （退役 2026-09-21）heredoc 本文の読み飛ばしを無効化した共有ヘルパのコピー — 検出器が
#     heredoc を自前で読み飛ばすようになり赤転しなくなった（本文中の変異 2 の注記を参照）
#   - ACK 抜け道の分岐を消したコピーは抜け道検査を赤にする
#   - 候補の前置フィルタを常に真にしたコピーは「検出器が壊れても非候補は素通し」を赤にする
#   - 未終端 heredoc の検出（共有ヘルパの awk END）を消したコピーは「引用符の中の << で
#     以降の行を捨てない」検査を赤にする
#   - ASDD ゲートの rc 読みを `|| exit 0` へ戻したコピーは「検証不能 × 候補は deny」を赤にする
#   （共有ヘルパを置かない / 中身を空にしたコピーの deny は変異ではなく AC4 の直接検査）
#   - 実値案の安全条件（区切りがちょうど 1 個）を外したコピーは「曖昧なら一般形」を赤にする
#   - 検出器の論理行をまたぐ持ち越し追跡（track_gate の呼び出し）を消したコピーは AC1
#     「改行区切りで exit $rc を落とした形を deny」を赤にする（Issue `#1748`、2026-09-20 実測）
#   - ゲート起動行での消費判定（制御構文が $? を読む分岐）を消したコピーは「fast が緑なら
#     全件を続ける形は素通し」を赤にする（3 回転目の設計変更、2026-09-21 実測）
#   - ブロック境界の判定を「行全体の完全一致の名簿」へ戻したコピーは「elif を挟む分岐は
#     素通し」を赤にする（名簿方式が付属物のある形を取りこぼす、2026-09-21 実測）
#   - 消費と上書きの判定順を「消費優先」へ戻したコピー（var_event が無条件の上書きの区間で
#     即座に返さない）は「同じ行の上書き → 参照（rc=0; exit ${rc}）を deny」を赤にする
#     （Issue `#1805`、2026-09-28 実測）
#   - 単位終端（flush）での引用符結合の再投入を消したコピーは「閉じない引用符の後 19 行以下
#     でも deny」を赤にする（Issue `#1805`、2026-09-28 実測）
#   - 変異 7 の対象は 2026-09-21 に `*) [ "$sep_n" -eq 1 ] || launch_ok=0 ;;` の行へ移した
#     （dropped は区切り 0 個のときだけ実値案を出す分岐を case で分けたため）
#
# 空振り検出: hook の `GATE_NAME='…'` 行の書式を変える（名前だけ残って中身が変わる）と静的照合「hook が名簿の綴りを 1 箇所（GATE_NAME）に持つ」「検出器の名簿と一致する」「名簿リテラルは 1 箇所だけ」の 3 検査が赤になる（2026-09-20 実測: `GATE_NAME="run-all.sh"` へ変えた hook で 3 件失敗・suite rc=1）。
#
# run-all-required: no — jq 不在での skip を許容する（jq が無いと hook 自身が fail-open で
# 何もしないため、検査対象の振る舞いが存在しない）
# 変異検出: Issue `#2182` の実行rc伝播削除・集約再検査削除は rewrite.sh の実行/deny検査が赤。修正前hookを同ハーネスへ与えても赤（2026-10-17実測）。
# 空振り検出: consumer ケース関数の中身だけを空にすると「consumer gate のケース集合が空」1件で赤（rc=1）。空白だけの宣言は仕様上の既定互換であり、ケース集合0とは区別する（2026-10-22実測）。
# 変異検出（consumer gate、2026-10-22）: ASDD config依存も含めた未変異コピー179/0を対照に、
#   宣言読込除去・同一行/改行の入口復旧・語境界除去・prefixのregex化・未宣言gate追加・
#   hook前置filterのraw/code側除去を各単独で当て、順に8/7/1/1/1/1/5/5件のconsumer検査が赤。
#   全8変異ともbash -n rc=0、suite rc=1。初回のASDD import先欠落が混じったコピーは不採用。
# 変異検出（consumer resource、2026-10-22）: focused未変異5/0に対し、候補分割だけを旧heredocへ
#   戻すとtempfile禁止・/dev/null data-write許可のBash3.2実hook検査1件が赤。通常tmpは両版deny。
#   制御下の最終版は後段の既存heredocが判定不能denyへ倒す範囲であり、タグ判定完了は主張しない。
#   実文書例を exit "$rc" へ戻す単独変異は共有検出器・実hookのallow検査2件が赤。各bash -n rc=0。
# 空振り検出: consumer resource helper不在・読めない・同名0byte・ケース集合0、実文書不在・読めない・空・節改名・例0件は
#   各1件赤（focused対照5/0、各rc=1、2026-10-22）。上記8変異はconsumer追加時点の旧版証拠。
# 空振り検出: consumer candidate helper の不在・不可読・同名0byte・名前だけ残す集合0は、実source境界を抜いたfocusedで各1件赤・rc=1（2026-10-22）。正常は25/0。
# 変異検出 (1421e65b時点): decoded full-prefixを旧先頭語へ戻すと8件赤、cmd門削除3件/ASDD後へ遅延2件、code_only旧門1件、rawをfull-prefixへ過剰限定4件（tab/escaped slash/Unicode ASCII escape）が赤。全変異は構文0・focused rc=1（2026-10-22）。
# 変異検出: Unicode command名をJSON ASCII escapeした実hookもdenyする。候補対照27/0、raw Unicode候補を外す単独変異は該当1件だけ赤・rc=1、構文0（2026-10-22）。
# 空振り検出: 検索パスの無い rg（Issue `#2136`）は rg-stdin.sh が持つ。判定ヘルパの不在・awk 失敗・完了印なし・関数不在は rg の起動語を含む呼び出しを判定不能の deny にすることを要求し、常に 0 件を返すヘルパでは RF 系がすべて素通しになって赤になる（2026-11-02 実測）。rg-stdin.sh の失敗はこの suite の失敗として数える。
# 空振り検出: 背景の名簿外分岐を if (0) にする、または待ちタグの print を別名にする（名前だけ残して中身が変わる）と、該当の deny は素通しになり赤（2026-10-30 実測: 変異 13/14/15 は各 1 件が pass へ落ち、変異検出がそれを赤として数える。正常は 259/0）。
# 空振り検出: pipe-and-chain（Issue `#2593`）は、検出器の print を外す・pipefail の宣言を無視する・`||` まで対象にする・head で終わる左辺まで止める・前置フィルタ 3 箇所から `|` の後ろの `&&` を外す・書き換え案を一般形へ戻す・head の段がある行へ pipefail を勧める 7 変異が各 rc=1。無変異対照は rc=0（2026-11-04 WSL 実測）
# 空振り検出: 背景実行のゲート起動の前置き行（代入・cd・heredoc でスクリプトを書く行。Issue `#2672`）は bg-prefix.sh が持つ。fixture のディレクトリが無い・pass が 11 件未満・expect.tsv と fire-*.txt の数が合わない・OBS 4 件と Count 4 の 2 本が欠けると赤。検出器を Issue `#2672` の修正前の版へ戻したツリーでは 62 件、代入を並べた 1 文の退行（Issue `#2683`）の修正前の版では 9 件失敗する（2026-11-07 Windows Git Bash 実測）。2 行目以降の fail-fast の準備の行と表示だけの行を持つ本文（Issue `#2813`。pass-prep-or-exit-build-e2e.txt）が欠けても赤で、Issue `#2813` の修正前の版（origin/develop 607494bc）へ戻したツリーでは 40 件失敗する（2026-11-16 macOS 実測。PR のレビュー対応と再点検の fixture・変異を含む）。bg-prefix.sh の失敗はこの suite の失敗として数える。
# 空振り検出: 単語分割の書き換えが先頭へ付ける文を終了コードガードの判定入力から外す検査は zsh-prefix.sh が持つ。fixture のディレクトリが無い・pass が 3 件未満・expect.tsv と fire-*.txt の数が合わない・pass と fire-dropped の本文が字面を持たない・fire-near-shwordsplit がその字面を含む・本文が共有定義の変数名を含むと赤。共有定義を別の文へ変えた実ファイルでこの suite を回すと 1 件失敗（成功 268。正常は 269/0。2026-11-09 実測）。子の zsh-prefix.sh は 6 件失敗（成功 21。正常は 29/0）で、`|| exit 1` で終わる pass-failfast が deny、伝播を欠く fire-dropped の 3 検査が素通し、変異前コピーの対照 1 件が deny、コピーへの再変異は元の字面が残っていないので sed が当たらない（2026-12-22 実測。`exit $rc` で返す 2 件は Issue `#3322` から変異でも止まらない）。zsh-prefix.sh の失敗はこの suite の失敗として数える。
# 空振り検出: 背景実行の判定が、準備の行・表示だけの行を足しても変わらないことの検査は prefix-invariance.sh が持つ（Issue `#2832`）。行の集合・本文の集合・検査した件数が下限を割る、検出器が無い・読めない・awk の失敗で判定を返さない、行を差し込めず基準と同じ本文を比べている、変異の置換が当たらない、のいずれも赤。このスクリプトを Issue `#2672` の修正前（84db5538）・Issue `#2813` の修正前（607494bc）の版のツリーへ置いて回すと、どちらも 9 件失敗（rc=1。2026-11-17 macOS 実測）。
# 空振り検出: Issue `#2907`（`#2837` 1 行引用符付き exit / `#2816` `|| { echo/printf ...; exit N; }` / `#2839` 前処理・ログ要約 / 閉じたトップレベル if・heredoc 準備行）は bg-prefix.sh（BM29〜BM33）・prefix-invariance.sh（PS の quoted-exit 復帰・PM2）・静的走査の self-test probe が持つ。各規則を単独で外す変異 BM29〜BM33・PM2 が該当 pass/fire 集合を反転させて赤になる（2026-11-29 macOS 実測）。
# 空振り検出: 終了コードを返している背景実行の本文を、知らない語が前後にあっても止めない規則（Issue `#3322`。検出器の bg_propagates）は prefix-invariance.sh（PU / PN）と bg-prefix.sh（pass-3322-* / fire-3322-*・BM34〜BM58、宣言したゲートの BG）が持つ。検出器を修正前の版（origin/develop 436b051b0）へ戻したツリーでは、prefix-invariance.sh が 2 件失敗（PU は 144 件中 142 件で止める）、bg-prefix.sh が 47 件失敗する（2026-12-22 macOS 実測。正常は 33/0 と 494/0）。
# 空振り検出: 上限つきで待つ繰り返しとゲートを 1 行に書いた背景実行の本文を止めない規則（Issue `#3340`。検出器の bg_cut_waits）は bg-prefix.sh（pass-3340-* / fire-3340-*・宣言したゲートの curl・上限の無い待ちの BU・BM59〜BM80）が持つ。pass-3340 の until / while / for の 3 本が集合に無い、expect.tsv と fire-*.txt の数が合わない、変異の置換が当たらない、のいずれも赤。検出器を修正前の版（origin/develop 9a16edf86）へ戻したツリーでは bg-prefix.sh が 63 件失敗し、本文の判定で外れるのは pass-3340-* の 8 本だけで、fire-3340-* の 35 本は同じタグ・同じ行で止まる（2026-12-24 macOS 実測。正常は 679/0）。
# 空振り検出: 見つからない timeout の代わりに勧める 1 行（Issue `#3412`）は、理由文から取り出せない回と、代役が起動していない回も赤。`alarm` を掛けて `exec` する前の文面へ戻すと「上限で止める」の 1 件が赤（代役が自分で終わる 9 秒まで戻らない。2026-12-25 macOS 実測）。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: hooks/*.sh hooks/asdd-feature.mjs hooks/hooks.json scripts/asdd/config.mjs
# run-all-depends: tests/lib/exit-code-*.sh tests/lib/heredoc-strip*.sh tests/lib/wait-bounds*.sh
# run-all-depends: tests/lib/git-write-chain-scan*.sh tests/lib/rg-stdin-scan*.sh tests/lib/zsh-word-split-prefix*.sh
# run-all-depends: tests/lib/adapter-env-isolation.sh tests/lib/asdd-gate-drain.sh tests/lib/crlf-jq-shim.sh tests/lib/git-fixture.sh tests/lib/stall-command.sh
# run-all-depends: scripts/lib/stop-block*.sh scripts/lib/l4-declarations.tsv
# run-all-depends: docs-template/04-quality/TESTING.md
# run-all-not-depends: /docs/08-knowledge/OBSERVATIONS.md 説明の言及（fixture の出典の観測）
# run-all-not-depends: scripts/multi-review.sh 説明の言及（名簿外のゲートの例）
# run-all-not-depends: tests/run-all.sh hook に判定させるコマンド文字列の中の名前（ランナーは実行しない）
# run-all-not-depends: scripts/check-closing-keywords.sh hook に判定させるコマンド文字列の中の名前
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$PLUGIN_ROOT/hooks/guard-exit-code.sh"
# ホスト環境の解除変数・テストシーム（hook 実装とその参照先が読む FF_* / CLAUDE_*）を
# 先頭で 1 回落とす。ケース固有の `NAME=v bash "$TARGET"` はこの後に代入として届く（Issue `#1808`）。
# shellcheck source=../lib/adapter-env-isolation.sh
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
isolate_hook_env "FF_DEV_TOOLKIT_SKIP" "$TARGET"
DETECTOR="$PLUGIN_ROOT/tests/lib/exit-code-guard.sh"
HELPER="$PLUGIN_ROOT/tests/lib/heredoc-strip.sh"
HOOKS_JSON="$PLUGIN_ROOT/hooks/hooks.json"
# shellcheck source=../lib/asdd-gate-drain.sh
. "$SCRIPT_DIR/../lib/asdd-gate-drain.sh"
# shellcheck source=../lib/crlf-jq-shim.sh
. "$SCRIPT_DIR/../lib/crlf-jq-shim.sh"
# shellcheck source=../lib/stall-command.sh
. "$SCRIPT_DIR/../lib/stall-command.sh"

[ -f "$TARGET" ] || { echo "✗ guard-exit-code.sh が見つかりません: $TARGET" >&2; exit 1; }
[ -f "$DETECTOR" ] || { echo "✗ 検出器が見つかりません: $DETECTOR" >&2; exit 1; }
[ -f "$HELPER" ] || { echo "✗ heredoc 除去ヘルパが見つかりません: $HELPER" >&2; exit 1; }
[ -f "$HOOKS_JSON" ] || { echo "✗ hooks.json が見つかりません: $HOOKS_JSON" >&2; exit 1; }
if ! command -v jq >/dev/null 2>&1; then
  echo "○ skip: jq が見つからないためスキップ（guard-exit-code は未検査のままです）"
  exit 0
fi
JQ_BIN="$(command -v jq)"

if _ff_mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-guard-exit-code.XXXXXX" 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TEST_TMP="$_ff_mktemp_out"
else
  echo "✗ 一時ディレクトリを作成できません: $_ff_mktemp_out" >&2
  exit 1
fi
REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$TEST_TMP"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ guard-exit-code: 最後まで到達しませんでした" >&2
    rc=1
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

PASS=0
FAIL=0
ok() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

# 検査で使うゲート綴り。検出器の名簿は basename が `run-all.sh` であることだけを見る。
GATE='bash /repo/plugins/ff-dev-toolkit/tests/run-all.sh'
# 一般形（実値案を出せないときのプレースホルダ）。hook 側の文言と一致させる。
GENERIC='<測りたいコマンド> > <ログ> 2>&1'

OUT=""
ERR=""
RC=0
DECISION=""
EVENT=""
REASON=""

run_hook_on() { # <hook-file> <command> [env NAME=VALUE]...
  local hook="$1" cmd="$2"
  shift 2
  local json
  json="$(jq -n --arg c "$cmd" --arg d "$TEST_TMP" \
    '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d, hook_event_name: "PreToolUse"}')"
  RC=0
  local errfile="$TEST_TMP/.stderr"
  if [ "$#" -gt 0 ]; then
    OUT="$(printf '%s' "$json" | env "$@" bash "$hook" 2>"$errfile")" || RC=$?
  else
    OUT="$(printf '%s' "$json" | bash "$hook" 2>"$errfile")" || RC=$?
  fi
  ERR="$(cat "$errfile" 2>/dev/null || true)"
  DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
  EVENT="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.hookEventName // empty' 2>/dev/null || true)"
  REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
}

run_hook() { # <command> [env NAME=VALUE]...
  local cmd="$1"
  shift
  run_hook_on "$TARGET" "$cmd" "$@"
}

run_hook_bg_on() { # <hook-file> <command> [env NAME=VALUE]...
  local hook="$1" cmd="$2"
  shift 2
  local json errfile
  json="$(jq -n --arg c "$cmd" --arg d "$TEST_TMP" \
    '{tool_name: "Bash", tool_input: {command: $c, run_in_background: true}, cwd: $d, hook_event_name: "PreToolUse"}')"
  RC=0
  errfile="$TEST_TMP/.stderr"
  if [ "$#" -gt 0 ]; then
    OUT="$(printf '%s' "$json" | env "$@" bash "$hook" 2>"$errfile")" || RC=$?
  else
    OUT="$(printf '%s' "$json" | bash "$hook" 2>"$errfile")" || RC=$?
  fi
  ERR="$(cat "$errfile" 2>/dev/null || true)"
  DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
  EVENT="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.hookEventName // empty' 2>/dev/null || true)"
  REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
}

run_hook_bg() { # <command> [env NAME=VALUE]...
  local cmd="$1"
  shift
  run_hook_bg_on "$TARGET" "$cmd" "$@"
}

# deny は「実行前に止まる」ことが要件なので、hookEventName まで見る。別イベント名だと
# ホストは permissionDecision を解釈せず、コマンドはそのまま実行される。
assert_fire() { # <label>
  if [ "$RC" -eq 0 ] && [ "$DECISION" = "deny" ] && [ "$EVENT" = "PreToolUse" ]; then
    ok "$1"
  else
    bad "$1: exit=$RC decision=[$DECISION] event=[$EVENT] out=[$OUT]"
  fi
}

assert_pass() { # <label>
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "$1"
  else
    bad "$1: exit=$RC out=[$OUT]"
  fi
}

# 理由文の「終了コードを伝播させる形へ書き換えてください:」直後 2 行（書き換え形ブロック）。
fix_block() {
  printf '%s\n' "$REASON" | awk '
    /^終了コードを伝播させる形へ書き換えてください:$/ { grab = 2; next }
    grab > 0 { print; grab-- }
  '
}

assert_fix_concrete() { # <label> <期待する起動行>
  local got
  got="$(fix_block)"
  case "$got" in
    "  $2"*"rc=\$?; echo \"EXIT=\$rc\"; exit \$rc") ok "$1" ;;
    *) bad "$1: 書き換え形が期待と違う: [$got]" ;;
  esac
}

assert_fix_generic() { # <label>
  local got
  got="$(fix_block)"
  case "$got" in
    *"$GENERIC"*) ok "$1" ;;
    *) bad "$1: 一般形へ落ちていない（曖昧な切り出しを実値として案内している）: [$got]" ;;
  esac
}

# hook のコピーを「hooks/ と tests/lib/ が隣り合う」相対配置で作る。検出器の差し替え・
# 撤去を行う検査はすべてこのコピーの上で行い、配布物の実体には触れない。
make_copy() { # <dir> [detector-body-file|"" で検出器を置かない]
  local dir="$1" det="${2:-}"
  mkdir -p "$dir/hooks" "$dir/tests/lib"
  cp "$TARGET" "$dir/hooks/guard-exit-code.sh"
  cp "$PLUGIN_ROOT/hooks/asdd-hook-gate.sh" "$dir/hooks/"
  cp "$PLUGIN_ROOT/hooks/asdd-feature.mjs" "$dir/hooks/"
  # heredoc 除去ヘルパは hook が `hooks/../tests/lib/` から source する（共有ヘルパ）。
  # 置かないコピーは「ヘルパ不在 = fail-closed」の検査そのものになる。
  cp "$HELPER" "$dir/tests/lib/heredoc-strip.sh"
  cp "$PLUGIN_ROOT/tests/lib/git-write-chain-scan.sh" "$dir/tests/lib/git-write-chain-scan.sh"
  if [ -n "$det" ]; then cp "$det" "$dir/tests/lib/exit-code-guard.sh"; fi
  printf '%s' "$dir/hooks/guard-exit-code.sh"
}

echo "guard-exit-code: AC1 — 実測された事故形（ゲート起動が診断で終端する）を deny"
run_hook "FF_RUN_ALL_FULL=1 $GATE > /tmp/runall2.txt 2>&1; echo \"run-all rc=\$?\""
assert_fire "2026-09-15 に実測された形（; echo \"run-all rc=\$?\"）を deny"
run_hook "$GATE 2>&1 | tail -20"
assert_fire "末尾 | tail で終端する形を deny"
run_hook "$GATE > log 2>&1 || true"
assert_fire "|| true で握り潰す形を deny"
run_hook "$GATE > log 2>&1; exit 0"
assert_fire "; exit 0 で握り潰す形を deny"
run_hook "$GATE > log 2>&1; tail -25 log"
assert_fire "裸の tail で終端する形を deny"
run_hook 'npm test 2>&1 | tail -20; echo "EXIT=$?"'
assert_fire "フィルタ終端の直後で \$? を読む形（pipe-exit-read）を deny"
run_hook 'npm test | tee log; echo "${PIPESTATUS[0]}"'
assert_fire "PIPESTATUS 参照（zsh で空へ展開）を deny"

echo "guard-exit-code: AC1 — 案内は実値（検出した形と、伝播させる書き換え形）"
run_hook "FF_RUN_ALL_FULL=1 $GATE > /tmp/runall2.txt 2>&1; echo \"run-all rc=\$?\""
case "$REASON" in
  *"FF_RUN_ALL_FULL=1 $GATE > /tmp/runall2.txt 2>&1"*) ok "理由文が検出した実コマンドを引用する" ;;
  *) bad "理由文に実コマンドが無い: [$REASON]" ;;
esac
assert_fix_concrete "書き換え形が実値（起動部分 + rc 伝播）で出る" "FF_RUN_ALL_FULL=1 $GATE > /tmp/runall2.txt 2>&1"
case "$REASON" in
  *"$GENERIC"*) bad "実値を出せる形なのに一般形のプレースホルダへ退化している: [$REASON]" ;;
  *) ok "実値を出せる形では一般形のプレースホルダを出さない" ;;
esac
case "$REASON" in
  *gate-exit-swallowed*) ok "理由文が検出タグを名指しする" ;;
  *) bad "理由文に検出タグが無い: [$REASON]" ;;
esac
case "$REASON" in
  *FF_EXIT_CODE_ACK=1*) ok "理由文が ACK 抜け道を案内する" ;;
  *) bad "理由文に ACK 抜け道の案内が無い: [$REASON]" ;;
esac
case "$REASON" in
  *FF_DEV_TOOLKIT_SKIP=exit-code*) ok "理由文がガード無効化 env を案内する" ;;
  *) bad "理由文に skip env の案内が無い: [$REASON]" ;;
esac
case "$REASON" in
  *tests/lib/exit-code-guard.sh*) ok "理由文が判定の正本（検出器）の所在を示す" ;;
  *) bad "理由文に検出器の所在が無い: [$REASON]" ;;
esac
case "$REASON" in
  */hooks/../*) bad "理由文のパスが hooks/../ を畳めていない: [$REASON]" ;;
  *) ok "理由文のパスは hooks/../ を畳んである" ;;
esac

echo "guard-exit-code: AC1 — タグごとに直し方が変わる（汎用文へ退化しない）"
run_hook 'npm test 2>&1 | tail -20; echo "EXIT=$?"'
case "$REASON" in
  *ACE-259-3*) ok "pipe-exit-read はフィルタの rc を読んでいる旨を名指しする" ;;
  *) bad "pipe-exit-read の案内が汎用文へ退化している: [$REASON]" ;;
esac
run_hook 'npm test | tee log; echo "${PIPESTATUS[0]}"'
case "$REASON" in
  *zsh*) ok "pipestatus は zsh で機能しない旨を名指しする" ;;
  *) bad "pipestatus の案内が汎用文へ退化している: [$REASON]" ;;
esac

echo "guard-exit-code: && の左辺がフィルタで終わるパイプ（pipe-and-chain。Issue \`#2593\`）"
# 導入先の実測形。検査（--strict）が失敗しても `| tail -4` の 0 で && が短絡せず push まで進んだ。
# 前置フィルタ（$? / PIPESTATUS / ゲート名）に当たらない入力なので、フィルタを広げないと検出器へ届かない。
run_hook 'bash scripts/check-closing-keywords.sh --strict 2>&1 | tail -4 && npm run pr:stage -- push 2>&1 | tail -3'
assert_fire "\`検査 | tail -4 && push\` を実行前に deny（AC1）"
case "$REASON" in
  *pipe-and-chain*) ok "理由文が pipe-and-chain を名指しする" ;;
  *) bad "理由文に pipe-and-chain が無い: [$REASON]" ;;
esac
case "$(fix_block)" in
  "  set -o pipefail; bash scripts/check-closing-keywords.sh --strict 2>&1 | tail -4 && npm run pr:stage -- push 2>&1 | tail -3"*) ok "書き換え案は検出した実コマンドへ set -o pipefail を前置した形" ;;
  *) bad "pipe-and-chain の書き換え案が実値になっていない: [$(fix_block)]" ;;
esac
run_hook 'bash scripts/check-closing-keywords.sh --strict && npm run pr:stage -- push'
assert_pass "パイプの無い \`検査 && push\` は従来どおり通す（AC2）"
run_hook 'set -o pipefail; bash scripts/check-closing-keywords.sh --strict 2>&1 | tail -4 && npm run pr:stage -- push'
assert_pass "先に set -o pipefail を宣言した形は通す（AC3）"
run_hook 'git log --oneline | tail -3 || echo none && git status'
assert_pass "\`| tail -3 || echo none && 次\` は止めない（|| の左辺は対象外。&& の左辺はパイプではない）"
run_hook 'git status -sb | head -2 && git diff --stat'
assert_pass "\`| head -2 && 次\`（読むだけの確認）は止めない"
run_hook 'git log --oneline | head -3 && bash scripts/check.sh --strict 2>&1 | tail -4 && git push'
assert_fire "同じ行に head の段があっても、tail で終わる左辺の && は deny"
case "$(fix_block)" in
  *"set -o pipefail;"*) bad "head の段がある行へ set -o pipefail を勧めている（head の手前が SIGPIPE で落ちる）: [$(fix_block)]" ;;
  *'rc=$?; tail -4'*) ok "head の段がある行ではファイルへ受けて rc を保つ形を案内する" ;;
  *) bad "head の段がある行の書き換え案が想定と違う: [$(fix_block)]" ;;
esac

echo "guard-exit-code: AC1 — 曖昧な切り出しでは実値案を出さない（誤った案内を出さない）"
run_hook "cd /repo && $GATE > log 2>&1; echo done"
assert_fire "cd 前置 + && のゲート起動が診断で終端する形を deny"
assert_fix_concrete "前置の cd と && を保ったまま案内する（ゲートが案内から消えない）" "cd /repo && $GATE > log 2>&1"
run_hook "$GATE > log 2>&1; echo \"done;now \$?\""
assert_fire "引用符の中に区切り子がある形も deny"
assert_fix_generic "引用符の中の ; で切り出しが割れる形は一般形へ落とす"
run_hook "x=1; $GATE > log 2>&1; echo done"
assert_fire "区切りが複数ある形も deny"
assert_fix_generic "区切りが複数ある形は一般形へ落とす（先頭区間を起動と誤認しない）"
run_hook "$GATE 2>&1 | tail -20"
assert_fix_generic "パイプを含む形は一般形へ落とす（ゲートがどの段か決められない）"

echo "guard-exit-code: AC2 — 診断で終端しない呼び出しは素通し（偽陽性なし）"
run_hook "$GATE > /tmp/runall.log 2>&1"
assert_pass "単体起動（rc がそのまま残る）は素通し"
run_hook "$GATE > log 2>&1 && echo OK"
assert_pass "&& 連結は短絡するので素通し"
run_hook "$GATE > log 2>&1; rc=\$?; echo \"EXIT=\$rc\"; exit \$rc"
assert_pass "推奨形（診断を出してから伝播）は素通し"
run_hook "$GATE > log 2>&1; exit \$?"
assert_pass "ゲート直後の exit \$? は伝播するので素通し"
run_hook 'git log --oneline -20 | head -5'
assert_pass "\$? を読まない探索コマンドは素通し"
run_hook 'git ls-files | wc -l'
assert_pass "フィルタ終端でも \$? を読まなければ素通し"
run_hook 'npm test > log 2>&1; echo "rc=$?"'
assert_pass "ゲート名簿外のコマンドはパイプ無しなら素通し（対象をあらゆるコマンドへ広げない）"

CONSUMER_BEFORE=$((PASS + FAIL))
consumer_gate_cases() {
echo "guard-exit-code: consumer gate 宣言"
CONSUMER_GATES=$'\n npm run ci:local \npnpm validate:app\n'
run_hook 'npm run ci:local > log 2>&1; echo "exit=$?"; tail log' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_fire "consumer gate 宣言ありの echo/tail 終端を deny（AC1）"
case "$(fix_block)" in
  *'rc=$?'*'exit $rc'*) ok "consumer gate の deny は rc 保存と exit による伝播を案内する" ;;
  *) bad "consumer gate の rc 伝播の案内が無い: [$REASON]" ;;
esac
run_hook 'npm run ci:local > log 2>&1; rc=$?; tail log; exit $rc' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_pass "consumer gate 宣言ありの rc 伝播は素通し（AC2）"
run_hook 'npm run ci:local > log 2>&1; echo "exit=$?"; tail log'
assert_pass "consumer gate 宣言なしは既定互換（AC3）"
run_hook 'npm run ci:local>log; tail log' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_fire "consumer gate は dollar-question 無しでも両前置フィルタに届く"
run_hook 'npm run ci:local -- --frontend > log; tail log' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_fire "consumer gate の宣言 prefix に続く引数を許容する"
run_hook 'npm run ci:local&>log; tail log' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_fire "consumer gate に空白無しの ampersand redirect が続いても検出する"
run_hook 'npm run ci.local > log; tail log' 'FF_EXIT_CODE_GUARD_GATES=npm run ci.local'
assert_fire "consumer gate prefix の dot は literal として一致する"
run_hook $'FULL_UNIT=1 timeout 600 pnpm\tvalidate:app > log; tail log' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_fire "consumer gate の2件目・tab・環境代入・wrapper を deny"
run_hook $'npm run ci:local > log\nrc=$?\ntail log' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_fire "consumer gate の改行後の rc 脱落を deny"
run_hook 'npm run ci:locality > log; tail log' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_pass "consumer gate の名前 lookalike は素通し"
run_hook 'npm run ciXlocal > log; tail log' 'FF_EXIT_CODE_GUARD_GATES=npm run ci.local'
assert_pass "consumer gate prefix は正規表現にしない"
run_hook 'git status; tail log' $'FF_EXIT_CODE_GUARD_GATES=\n \t\n'
assert_pass "空行と空白だけの宣言は全コマンドへ広がらない"
run_hook "printf '%s' 'npm run ci:local > log; tail log'" "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_pass "consumer gate の単一引用データは素通し"
run_hook 'git commit -m "npm run ci:local > log; tail log"' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_pass "consumer gate の二重引用の散文は素通し"
run_hook $'cat <<\'EOF\'\nnpm run ci:local > log; tail log\nEOF' "FF_EXIT_CODE_GUARD_GATES=$CONSUMER_GATES"
assert_pass "consumer gate の heredoc データは素通し"

}
consumer_gate_cases
if [ "$((PASS + FAIL - CONSUMER_BEFORE))" -gt 0 ]; then
  ok "consumer gate のケース集合は空でない"
else
  bad "consumer gate のケース集合が空"
fi

echo "guard-exit-code: 背景実行の名簿外と、上限の無い待ちと、見つからない timeout"
WAIT_BEFORE=$((PASS + FAIL))
# 見つからない timeout の代わりに勧める 1 行を理由文から取り出し、実際に動かす。SIGALRM と SIGTERM で終わらない
# コマンドとその子も上限で止まること、上限内に終わる回は引数・標準入力・終了コードがそのままなこと、勧めた 1 行を
# この hook 自身が止めないことを見る（Issue `#3412`。`alarm` を掛けて `exec` する形は最初の 1 つを満たさない）。
wait_advice_cases() {
  local advice cut kept rc=0 gone=0 started=$SECONDS
  advice="$(printf '%s\n' "$REASON" | grep -E '^  perl -e .*SECONDS.*cmd args$')" || advice=""
  if [ -z "$advice" ]; then bad "見つからない timeout の案内が無い: [$REASON]"; return 0; fi
  ok "見つからない timeout は perl の 1 行を案内する"
  ff_stall_write "$TEST_TMP/stall" || bad "案内の 1 行: 止まりにくい代役を作れない"
  cut="${advice/SECONDS/2}"; cut="${cut/cmd args/$TEST_TMP/stall 9}"
  STALL_PIDS="$TEST_TMP/stall-pids" bash -c "$cut" </dev/null >/dev/null 2>&1 || rc=$?
  if [ "$rc" -eq 142 ] && [ $((SECONDS - started)) -le 6 ]; then ok "案内の 1 行は SIGALRM で終わらないコマンドも上限で止める"
  else bad "案内の 1 行が上限で止まらない（rc=${rc}・$((SECONDS - started)) 秒）"; fi
  ff_stall_gone "$TEST_TMP/stall-pids" || gone=$?
  if [ "$gone" -eq 0 ]; then ok "案内の 1 行はコマンドもその子も残さない"; else bad "案内の 1 行がプロセスを残した（rc=${gone}）"; fi
  printf '%s\n' 'cat; printf "|%s" "$1"; exit 3' > "$TEST_TMP/kept.sh"
  kept="${advice/SECONDS/5}"; kept="${kept/cmd args/bash $TEST_TMP/kept.sh a\\ b}"
  rc=0
  kept="$(printf in | bash -c "$kept" 2>&1)" || rc=$?
  if [ "$kept:$rc" = 'in|a b:3' ]; then ok "案内の 1 行は上限内に終わる回の入出力と終了コードを変えない"; else bad "案内の 1 行の結果が違う: [$kept] rc=${rc}"; fi
  run_hook "${cut}" "PATH=$WITHOUT_BIN"
  assert_pass "案内の 1 行をこの hook は止めない"
}
wait_cases() {
run_hook_bg 'E2E_PORT=4399 npm run ci:local > log 2>&1; echo "ci exit $?"'
assert_fire "背景実行の名簿外コマンドが診断で終端する形を deny"
case "$REASON" in
  *'rc=$?'*'exit $rc'*) ok "背景の名簿外 deny は rc 保存と exit を案内する" ;;
  *) bad "背景の名簿外 deny に rc 伝播の案内が無い: [$REASON]" ;;
esac
run_hook 'E2E_PORT=4399 npm run ci:local > log 2>&1; echo "ci exit $?"'
assert_pass "前景の同じ名簿外形は素通し"
run_hook_bg 'npm test > log 2>&1; rc=$?; echo "EXIT=$rc"; exit $rc'
assert_pass "背景でも推奨形（診断の後に exit）は素通し"
# Issue `#2837`: 1 行形の引用符付き `exit "$rc"` / `exit "${rc}"` を通し、欠落・別変数・上書きは止める
run_hook "$GATE > log 2>&1; rc=\$?; exit \"\$rc\""
assert_pass '名簿ゲート 1 行の引用符付き exit "$rc" は素通し（`#2837`）'
run_hook "$GATE > log 2>&1; rc=\$?; exit \"\${rc}\""
assert_pass '名簿ゲート 1 行の引用符付き exit "${rc}" は素通し（`#2837`）'
run_hook_bg 'npm test > log 2>&1; rc=$?; exit "$rc"'
assert_pass '背景の名簿外ゲート 1 行の引用符付き exit "$rc" は素通し（`#2837`）'
run_hook_bg 'npm test > log 2>&1; rc=$?; exit "${rc}"'
assert_pass '背景の名簿外ゲート 1 行の引用符付き exit "${rc}" は素通し（`#2837`）'
run_hook "$GATE > log 2>&1; rc=\$?; echo \"EXIT=\$rc\""
assert_fire '名簿ゲート 1 行の exit 欠落（rc=$?; echo）は deny（`#2837`）'
run_hook "$GATE > log 2>&1; rc=\$?; exit \"\$other\""
assert_fire '名簿ゲート 1 行の別変数 exit "$other" は deny（`#2837`）'
run_hook "$GATE > log 2>&1; rc=\$?; rc=0; exit \"\$rc\""
assert_fire '名簿ゲート 1 行の上書き rc=0; exit "$rc" は deny（`#2837`）'
run_hook_bg 'npm test > log 2>&1; rc=$?; exit "$other"'
assert_fire '背景の名簿外ゲート 1 行の別変数 exit "$other" は deny（`#2837`）'
run_hook_bg 'npm test > log 2>&1; rc=$?; rc=0; exit "$rc"'
assert_fire '背景の名簿外ゲート 1 行の上書き rc=0; exit "$rc" は deny（`#2837`）'
run_hook 'sleep 1'
assert_pass "sleep 単体は素通し"
run_hook_bg 'sleep 1'
assert_pass "背景の sleep 単体は素通し"
run_hook 'until ready; do sleep 1; done'
assert_pass "前景の until sleep は素通し"
run_hook_bg 'until ready; do sleep 1; done'
assert_fire "背景の until sleep を deny"
case "$REASON" in
  *'for i in $(seq 1 LIMIT); do COND && break; sleep N; done'*) ok "上限の無い待ちは回数で抜ける形を案内する" ;;
  *) bad "上限の無い待ちの案内が無い: [$REASON]" ;;
esac
case "$REASON" in
  *'FF_UNBOUNDED_WAIT_ACK=1;'*) ok "上限の無い待ちの承認は独立した文で案内する" ;;
  *) bad "上限の無い待ちの承認案内が独立した文ではない: [$REASON]" ;;
esac
run_hook_bg 'while true; do sleep 2; done'
assert_fire "背景の while true sleep を deny"
run_hook_bg 'while ! ready; do sleep 2; done'
assert_fire "背景の while ! sleep を deny"
run_hook_bg 'until [ "$n" -lt 3 ]; do sleep 1; done'
assert_pass "回数比較のある until は素通し"
run_hook_bg 'until [ $n -lt 3 ]; do sleep 1; done'
assert_pass "引用しない回数比較のある until は素通し"
run_hook_bg 'until test $n -lt 3; do sleep 1; done'
assert_pass "test の回数比較のある until は素通し"
run_hook_bg 'while true; do [ "$n" -ge 3 ] && break; sleep 1; done'
assert_pass "break のある while true は素通し"
run_hook_bg 'while true; do FOO=1 break; sleep 1; done'
assert_pass "代入を前置した break は待ちの上限"
run_hook_bg 'until false; do seq 1 3; sleep 1; done'
assert_fire "本体の seq は待ちの上限ではない"
run_hook_bg 'while true; do for i in 1; do break; done; sleep 1; done'
assert_fire "内側の break は外側の待ちの上限ではない"
run_hook_bg 'until false x -lt; do sleep 1; done'
assert_fire "test の外の -lt は回数比較ではない"
run_hook_bg 'until ls -a -lt /tmp/missing; do sleep 1; done'
assert_fire "ls の途中の -lt は回数比較ではない"
run_hook_bg 'until test -f done; do sleep 1; done'
assert_fire "条件の引数 done は待ちの終端に数えない"
run_hook_bg 'until grep -q done status; do sleep 1; done'
assert_fire "条件の語 done は待ちの終端に数えない"
run_hook_bg 'while true; do echo seq; sleep 1; done'
assert_fire "引数の seq は待ちの上限ではない"
run_hook_bg 'until ls -lt /tmp/missing; do sleep 1; done'
assert_fire "ls の -lt は回数比較ではない"
ACK_WAIT='FF_UNBOUNDED_WAIT_ACK=1; until ready; do sleep 1; done'
if bash -n -c "$ACK_WAIT"; then
  ok "上限の無い待ちの承認は bash の構文として通る"
else
  bad "上限の無い待ちの承認が bash の構文として通らない"
fi
if bash -n -c 'FF_UNBOUNDED_WAIT_ACK=1 until ready; do sleep 1; done' 2>/dev/null; then
  bad "空白だけで until に付けた承認が構文として通ってしまった"
else
  ok "空白だけで until に付けた承認は構文エラー"
fi
run_hook_bg "$ACK_WAIT"
assert_pass "文としての FF_UNBOUNDED_WAIT_ACK=1; で上限の無い待ちを通す"
run_hook_bg "$(printf '%s\n%s' 'FF_UNBOUNDED_WAIT_ACK=1' 'until ready; do sleep 1; done')"
assert_pass "改行で分けた FF_UNBOUNDED_WAIT_ACK=1 で上限の無い待ちを通す"
run_hook_bg 'FF_EXIT_CODE_ACK=1 until ready; do sleep 1; done'
assert_fire "終了コードの ACK は上限の無い待ちを通さない"
run_hook_bg 'echo "until ready; do sleep 1; done"'
assert_pass "引用符の中の until sleep は素通し"
WITH_BIN="$TEST_TMP/bin-with-timeout"
WITHOUT_BIN="$TEST_TMP/bin-without-timeout"
mkdir -p "$WITH_BIN" "$WITHOUT_BIN"
ln -s "$(command -v bash)" "$WITH_BIN/bash"
ln -s "$(command -v jq)" "$WITH_BIN/jq"
ln -s "$(command -v awk)" "$WITH_BIN/awk"
ln -s "$(command -v bash)" "$WITHOUT_BIN/bash"
ln -s "$(command -v jq)" "$WITHOUT_BIN/jq"
ln -s "$(command -v awk)" "$WITHOUT_BIN/awk"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$WITH_BIN/timeout"
chmod +x "$WITH_BIN/timeout"
run_hook 'echo timeout 5 true' "PATH=$WITHOUT_BIN"
assert_pass "echo の引数に timeout があってもコマンド位置でなければ素通し"
run_hook 'timeout 30 true' "PATH=$WITHOUT_BIN"
assert_fire "command -v で見つからない timeout を deny"
wait_advice_cases
run_hook 'gtimeout 5 true' "PATH=$WITH_BIN"
assert_fire "timeout があっても gtimeout が無ければ deny"
run_hook 'FF_TIMEOUT_ACK=1 timeout 30 true' "PATH=$WITHOUT_BIN"
assert_pass "先頭の FF_TIMEOUT_ACK=1 で見つからない timeout を通す"
run_hook 'sudo timeout 30 true' "PATH=$WITHOUT_BIN"
assert_fire "wrapper の後の timeout もコマンド位置として deny"
run_hook_bg 'timeout 30 until ready; do sleep 1; done' "PATH=$WITH_BIN"
assert_pass "実在する timeout で包んだ until は上限あり"
run_hook_bg 'timeout $SECS until ready; do sleep 1; done' "PATH=$WITH_BIN"
assert_pass "実在する timeout の期間が変数でも上限"
run_hook_bg 'timeout -s TERM $SECS until ready; do sleep 1; done' "PATH=$WITH_BIN"
assert_pass "実在する timeout の -s の後のシグナル名も上限"
run_hook_bg 'timeout 30; until ready; do sleep 1; done' "PATH=$WITH_BIN"
assert_fire "前のコマンドの timeout は待ちの上限ではない"
run_hook 'command -v gtimeout >/dev/null || printf fallback' "PATH=$WITHOUT_BIN"
assert_pass "command -v は見つからない gtimeout の実行ではない"
run_hook_bg 'command -v timeout; until false; do sleep 1; done' "PATH=$WITH_BIN"
assert_fire "別コマンドの command -v timeout は待ちの上限ではない"
run_hook_bg 'FF_TIMEOUT_ACK=1 timeout 30 until ready; do sleep 1; done' "PATH=$WITHOUT_BIN"
assert_fire "実在しない timeout は待ちの上限に数えない"
}
wait_cases
if [ "$((PASS + FAIL - WAIT_BEFORE))" -gt 0 ]; then
  ok "待ちと背景名簿のケース集合は空でない"
else
  bad "待ちと背景名簿のケース集合が空"
fi

CONSUMER_RESOURCE_CASES=0
CONSUMER_RESOURCE_FILE="$SCRIPT_DIR/consumer-resource-cases.sh"
if [ ! -f "$CONSUMER_RESOURCE_FILE" ] || [ ! -r "$CONSUMER_RESOURCE_FILE" ] || [ ! -s "$CONSUMER_RESOURCE_FILE" ]; then
  bad "consumer resource casesが無い/読めない/空"
else
  . "$CONSUMER_RESOURCE_FILE"
  if [ "$CONSUMER_RESOURCE_CASES" -gt 0 ]; then ok "consumer resourceのケース集合は空でない"; else bad "consumer resourceのケース集合が空"; fi
fi

CONSUMER_CANDIDATE_CASES=0
CONSUMER_CANDIDATE_FILE="$SCRIPT_DIR/consumer-candidate-cases.sh"
if [ ! -f "$CONSUMER_CANDIDATE_FILE" ] || [ ! -r "$CONSUMER_CANDIDATE_FILE" ] || [ ! -s "$CONSUMER_CANDIDATE_FILE" ]; then
  bad "consumer candidate casesが無い/読めない/空"
else
  . "$CONSUMER_CANDIDATE_FILE"
  if [ "$CONSUMER_CANDIDATE_CASES" -gt 0 ]; then ok "consumer candidateのケース集合は空でない"; else bad "consumer candidateのケース集合が空"; fi
fi

echo "guard-exit-code: AC3 — 検出器が既に持つ除外形は止めない"
run_hook 'printf %s x | bash "$0" >/dev/null 2>&1 || rc=$?'
assert_pass "入力供給パイプ（終端が測定対象）は素通し"
run_hook "git commit -m \"docs: $GATE > log; echo rc=\$? を直す\""
assert_pass "二重引用符の中の区切り子・コマンド名（コミットメッセージ）は素通し"
run_hook "gh pr comment 1 --body \"検証: $GATE 2>&1 | tail -20 は誤り\""
assert_pass "二重引用符の中の同型（PR コメント本文）は素通し"
run_hook "git commit -m 'fix: \${PIPESTATUS[0]} の参照をやめる'"
assert_pass "単一引用符の中は散文として伏せられる（PIPESTATUS の言及も素通し）"
run_hook 'git add /repo/plugins/ff-dev-toolkit/tests/run-all.sh && git commit -m x'
assert_pass "ゲートを引数として触るだけ（git add）は素通し"
run_hook 'git diff -- /repo/plugins/ff-dev-toolkit/tests/run-all.sh | head -40'
assert_pass "ゲートを引数として触るだけ（git diff | head）は素通し"
run_hook 'RUNNER=/repo/plugins/ff-dev-toolkit/tests/run-all.sh; echo "$RUNNER"'
assert_pass "代入は起動ではないので素通し"
run_hook 'grep -q x < <(npm test | tail -1); echo "EXIT=$?"'
assert_pass "置換の内側のパイプは終端ではないので素通し"

echo "guard-exit-code: 複数行コマンド（エージェントが実際に投げる形）"
run_hook "cd /repo
$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "2 行目の事故形も deny（1 行目に紛れて見逃さない）"
run_hook "$GATE > log 2>&1
rc=\$?
echo \"EXIT=\$rc\"
exit \$rc"
assert_pass "推奨形の複数行（rc を取って伝播）は素通し"
run_hook 'npm test 2>&1 | tail -20
echo "EXIT=$?"'
assert_fire "pipe-exit-read は行をまたいでも deny（検出器が prev_pipe を保持する）"

echo "guard-exit-code: heredoc 本文はデータなので走査対象から落とす"
HEREDOC_BODY="gh pr create --base develop --body \"\$(cat <<'EOF'
## Test Plan
$GATE > log 2>&1; echo \"EXIT=\\\$?\"
EOF
)\""
run_hook "$HEREDOC_BODY"
assert_pass "PR 本文（heredoc）へ同型を書く操作は素通し"
run_hook "cat <<'EOF' > /tmp/note.md
$GATE > log 2>&1; echo done
EOF"
assert_pass "ファイルへ同型を書き出す heredoc は素通し"
# 未終端 heredoc（引用符・算術式の中の `<<WORD`）は `<<` の誤検出なので、以降の行を
# 捨てずに heredoc 除去前の生コマンドを走査する。捨てると事故形が無音で通る。
run_hook "git commit -m \"refactor: a << B ordering\"
$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "引用符の中の << で以降の行を捨てない（2 行目の事故形を deny）"
run_hook "echo \$((1 << n))
$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "算術式の << でも以降の行を捨てない"

echo "guard-exit-code: 抜け道"
run_hook "FF_EXIT_CODE_ACK=1 $GATE > log 2>&1; echo \"rc=\$?\""
assert_pass "コマンド先頭の FF_EXIT_CODE_ACK=1 で通る"
run_hook "  FF_EXIT_CODE_ACK=1 $GATE > log 2>&1; echo \"rc=\$?\""
assert_pass "先頭の空白があっても ACK は効く"
run_hook "echo FF_EXIT_CODE_ACK=1; $GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "ACK が文字列として現れるだけでは無効（先頭の環境代入に限る）"
run_hook "FF_RUN_ALL_FULL=1 $GATE > log 2>&1; echo \"rc=\$?\"" 'FF_DEV_TOOLKIT_SKIP=exit-code'
assert_pass "FF_DEV_TOOLKIT_SKIP=exit-code で無効化できる"
run_hook "$GATE 2>&1 | tail -20" 'FF_DEV_TOOLKIT_SKIP=exit-code-guard'
assert_fire "FF_DEV_TOOLKIT_SKIP の鍵の打ち間違い（exit-code-guard）では止まったまま"

echo "guard-exit-code: AC4 — 判定できないときは fail-closed（候補コマンドに限る）"
FC_NONE="$(make_copy "$TEST_TMP/fc-none")"
run_hook_on "$FC_NONE" "$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "検出器が無いとき、候補コマンドは deny（素通ししない）"
case "$REASON" in
  *判定不能*) ok "fail-closed の理由文が判定不能である旨を出す" ;;
  *) bad "fail-closed の理由文に判定不能の記述が無い: [$REASON]" ;;
esac
case "$REASON" in
  *FF_EXIT_CODE_ACK=1*) ok "fail-closed の理由文も抜け道を案内する（案内の無い deny は詰まりになる）" ;;
  *) bad "fail-closed の理由文に抜け道の案内が無い: [$REASON]" ;;
esac
run_hook_on "$FC_NONE" 'git log --oneline -20'
assert_pass "検出器が無くても非候補コマンドは素通し（fail-closed の面は候補に限る）"
run_hook_on "$FC_NONE" 'npm run build'
assert_pass "検出器が無くても \$? / PIPESTATUS / ゲート綴りを含まない実行は素通し"

FC_BROKEN="$(make_copy "$TEST_TMP/fc-broken")"
printf 'if [ 1\n' > "$TEST_TMP/fc-broken/tests/lib/exit-code-guard.sh"
run_hook_on "$FC_BROKEN" "$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "検出器が壊れて source に失敗するとき deny"

FC_EMPTY="$(make_copy "$TEST_TMP/fc-empty")"
printf 'true\n' > "$TEST_TMP/fc-empty/tests/lib/exit-code-guard.sh"
run_hook_on "$FC_EMPTY" "$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "検出器に exit_code_scan が無いとき deny"

FC_AWK="$(make_copy "$TEST_TMP/fc-awk" "$DETECTOR")"
run_hook_on "$FC_AWK" "$GATE > log 2>&1; echo \"rc=\$?\"" 'FF_EXIT_CODE_AWK=/nonexistent/awk'
assert_fire "検出器の走査（awk）が失敗するとき deny"

# 共有 heredoc 除去ヘルパ（tests/lib/heredoc-strip.sh）が無い・壊れている・awk が失敗する回。
# 前処理はヘルパに移ったので、ヘルパ側の不成立も候補コマンドに限り fail-closed。
FC_NOHELPER="$(make_copy "$TEST_TMP/fc-nohelper" "$DETECTOR")"
rm -f "$TEST_TMP/fc-nohelper/tests/lib/heredoc-strip.sh"
run_hook_on "$FC_NOHELPER" "$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "heredoc 除去ヘルパが無いとき、候補コマンドは deny（素通ししない）"
case "$REASON" in
  *判定不能*) ok "ヘルパ不在の理由文が判定不能である旨を出す" ;;
  *) bad "ヘルパ不在の理由文に判定不能の記述が無い: [$REASON]" ;;
esac
run_hook_on "$FC_NOHELPER" 'git log --oneline -20'
assert_pass "ヘルパが無くても非候補コマンドは素通し"
FC_BADHELPER="$(make_copy "$TEST_TMP/fc-badhelper" "$DETECTOR")"
printf 'true\n' > "$TEST_TMP/fc-badhelper/tests/lib/heredoc-strip.sh"
run_hook_on "$FC_BADHELPER" "$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "ヘルパに ff_heredoc_strip が無いとき deny"
run_hook "$GATE > log 2>&1; echo \"rc=\$?\"" 'FF_HEREDOC_AWK=/nonexistent/awk'
assert_fire "heredoc 除去の awk（ヘルパの seam）が失敗するとき deny"
run_hook 'git log --oneline -20' 'FF_HEREDOC_AWK=/nonexistent/awk'
assert_pass "heredoc 除去の awk が失敗しても非候補コマンドは素通し"

# **PATH から awk を落とす**（seam ではなく実環境の awk 不在）。heredoc 除去の awk が
# 先に落ちるので、そこを fail-open にすると検出器側の fail-closed へ到達できない。
NOAWK_BIN="$TEST_TMP/noawk-bin"
mkdir -p "$NOAWK_BIN"
ln -s "$JQ_BIN" "$NOAWK_BIN/jq"
# `env PATH=… bash` は bash 自身も PATH で解決する。落とすのは awk だけなので、
# bash（と hook が読む sh）は明示的に置く。
ln -s /bin/bash "$NOAWK_BIN/bash"
ln -s /bin/sh "$NOAWK_BIN/sh"
run_hook "$GATE > log 2>&1; echo \"rc=\$?\"" "PATH=$NOAWK_BIN"
assert_fire "PATH に awk が無いとき deny（heredoc 除去の失敗を素通しにしない）"
run_hook 'git log --oneline -20' "PATH=$NOAWK_BIN"
assert_pass "PATH に awk が無くても非候補コマンドは素通し"

# 検出器が違反を報告したのに、その出力を `開始行:タグ:論理行` として解釈できない回。
STUB_GARBAGE="$TEST_TMP/stub-garbage.sh"
cat > "$STUB_GARBAGE" <<'STUB'
exit_code_scan() { cat >/dev/null; printf '\n'; printf '   \n'; }
exit_code_scan_bash_blocks() { cat >/dev/null; }
STUB
SD_GARBAGE="$(make_copy "$TEST_TMP/stub-garbage-dir" "$STUB_GARBAGE")"
run_hook_on "$SD_GARBAGE" "$GATE > log 2>&1; echo \"rc=\$?\""
assert_fire "違反ありなのに出力形式を解釈できないとき deny（判定が出ている地点で素通ししない）"

echo "guard-exit-code: deny の JSON を作れないときも黙って許可に落ちない"
JQFAIL_BIN="$TEST_TMP/jqfail-bin"
mkdir -p "$JQFAIL_BIN"
cat > "$JQFAIL_BIN/jq" <<JQSH
#!/bin/sh
# -n（deny の JSON 生成）だけ失敗させ、入力の取り出し（-r）は本物へ委ねる
for a in "\$@"; do
  if [ "\$a" = "-n" ]; then exit 5; fi
done
exec "$JQ_BIN" "\$@"
JQSH
chmod +x "$JQFAIL_BIN/jq"
run_hook "$GATE > log 2>&1; echo \"rc=\$?\"" "PATH=$JQFAIL_BIN:$PATH"
if [ "$RC" -eq 2 ] && [ -z "$OUT" ] && [ -n "$ERR" ]; then
  ok "deny の JSON 生成が失敗したら exit 2 + stderr でブロックする（無出力 exit 0 にしない）"
else
  bad "jq -n 失敗時に許可へ落ちている: exit=$RC out=[$OUT] err=[$ERR]"
fi
case "$ERR" in
  *gate-exit-swallowed*) ok "exit 2 の stderr にも検出タグが載る（エージェントへ届く）" ;;
  *) bad "exit 2 の stderr に検出内容が無い: [$ERR]" ;;
esac

echo "guard-exit-code: 判定を複製していない（verdict は検出器スタブに追随する）"
STUB_HIT="$TEST_TMP/stub-hit.sh"
cat > "$STUB_HIT" <<'STUB'
exit_code_scan() { cat >/dev/null; printf '1:gate-exit-swallowed:<stub>\n'; }
exit_code_scan_bash_blocks() { cat >/dev/null; }
STUB
STUB_MISS="$TEST_TMP/stub-miss.sh"
cat > "$STUB_MISS" <<'STUB'
exit_code_scan() { cat >/dev/null; }
exit_code_scan_bash_blocks() { cat >/dev/null; }
STUB
SD_HIT="$(make_copy "$TEST_TMP/stub-hit-dir" "$STUB_HIT")"
SD_MISS="$(make_copy "$TEST_TMP/stub-miss-dir" "$STUB_MISS")"
# 本番の検出器なら素通しする形（推奨形）でも、スタブが当てれば deny になる。
run_hook_on "$SD_HIT" "$GATE > log 2>&1; rc=\$?; echo \"EXIT=\$rc\"; exit \$rc"
assert_fire "スタブが当てれば推奨形でも deny（hook 側に独自の許可判定が無い）"
# 本番の検出器なら deny する形でも、スタブが 0 件なら素通しになる。
run_hook_on "$SD_MISS" "FF_RUN_ALL_FULL=1 $GATE > log 2>&1; echo \"rc=\$?\""
assert_pass "スタブが 0 件なら事故形でも素通し（hook 側に独自の検出判定が無い）"
# **ただし名簿の綴りだけは前置フィルタに写しがある。** スタブが必ず当てても、綴りを
# 含まないコマンドは検出器へ到達しない。これは既知の設計上の限界なので、挙動として
# 明示的に固定する（下の静的照合が、綴りの不一致を赤にする側を担う）。
run_hook_on "$SD_HIT" 'make verify > log 2>&1; echo done'
assert_pass "前置フィルタの綴りを含まないコマンドは、スタブが当てても検出器へ到達しない（既知の限界）"

echo "guard-exit-code: ゲート名簿の綴りが検出器と hook で一致する"
HOOK_GATE="$(sed -n "s/^GATE_NAME='\(.*\)'\$/\1/p" "$TARGET")"
DET_GATES="$(awk '/^function is_named_gate/,/^}/' "$DETECTOR" | sed 's/#.*$//' | grep -oE '[A-Za-z0-9_-]+\.sh' | sort -u | tr '\n' ' ')"
if [ -n "$HOOK_GATE" ]; then
  ok "hook が名簿の綴りを 1 箇所（GATE_NAME）に持つ: $HOOK_GATE"
else
  bad "hook から GATE_NAME を読み取れません（前置フィルタの綴りが散っている可能性）"
fi
if [ "$DET_GATES" = "$HOOK_GATE " ]; then
  ok "検出器 is_named_gate の名簿と hook の GATE_NAME が一致する（検出器へゲートを足したらここが赤くなる）"
else
  bad "名簿が食い違う: 検出器=[$DET_GATES] hook=[$HOOK_GATE]。検出器へゲートを足したら hook の GATE_NAME も直すこと"
fi
if [ "$(grep -c "'$HOOK_GATE'" "$TARGET")" -eq 1 ]; then
  ok "hook 内の名簿リテラルは 1 箇所だけ（前置フィルタは変数を参照する）"
else
  bad "hook 内に名簿リテラルが複数ある（GATE_NAME へ寄せること）"
fi

echo "guard-exit-code: 検出器側で塞いだ形（hook は判定を持たないので検出器に追随する）"
run_hook "$GATE > log 2>&1 & echo started"
assert_fire "& による background 起動（本ガードの主題そのものの形）を deny"
run_hook "{ $GATE > log 2>&1; }; echo done"
assert_fire "{ } グループ実行を deny"
run_hook "( $GATE > log 2>&1 ); echo done"
assert_fire "( ) サブシェル実行を deny"
run_hook "$GATE > log 2>&1; FOO=1 echo done"
assert_fire "末尾区間が環境代入で始まる形を deny"
run_hook "$GATE >&2 2>&1"
assert_pass "リダイレクトの & は区切り子ではない（単体起動は素通し）"
run_hook "( $GATE > log 2>&1 ) && echo OK"
assert_pass "サブシェル実行 + && は短絡するので素通し"

echo "guard-exit-code: 既知の限界（検出器側の判定規則なので、ここでは素通しを固定する）"
run_hook "$GATE > log 2>&1 &"
assert_pass "末尾が裸の & で終わり後続の区間が無い形は素通し（空の末尾区間は診断終端ではない）"
run_hook "$GATE > log 2>&1 &
pid=\$!
wait \$pid"
assert_pass "末尾 & の background 起動の後は追わない（rc は wait が運ぶ）"

echo "guard-exit-code: Issue \`#1748\` — 改行区切りで exit \$rc を落とした形（gate-exit-dropped）"
run_hook "nohup $GATE > log 2>&1
rc=\$?
echo \"EXIT=\$rc\""
assert_fire "AC1: nohup 起動 ⏎ rc=\$? ⏎ echo で終わり exit \$rc を持たない形を deny"
case "$REASON" in
  *'検出タグ `gate-exit-dropped`'*) ok "AC1: 検出タグが gate-exit-dropped（swallowed とは別の壊れ方として案内する）" ;;
  *) bad "AC1: 検出タグが gate-exit-dropped ではない: [$REASON]" ;;
esac
assert_fix_concrete "AC1: 書き換え案が起動行 + rc 伝播の実値で出る（exit \$rc を足す案）" "nohup $GATE > log 2>&1"
run_hook "nohup $GATE > log 2>&1; rc=\$?; echo \"EXIT=\$rc\""
assert_fire "AC2: 同じ形を ; で連結した変種も deny（区切り子が改行か ; かで判定が変わらない）"
run_hook "nohup $GATE > log 2>&1; rc=\$?; echo \"EXIT=\$rc\"; exit \$rc"
assert_pass "AC3: 末尾に exit \$rc を持つ正しい形（; 連結）は素通し"
run_hook "nohup $GATE > log 2>&1
rc=\$?
echo \"EXIT=\$rc\"
exit \$rc"
assert_pass "AC3: 末尾に exit \$rc を持つ正しい形（改行区切り）は素通し"
run_hook "$GATE > log 2>&1
echo done"
assert_fire "改行で区切った 2 行目が診断だけの形（\$? を読まない）を deny（旧・既知の限界）"
run_hook "$GATE > log 2>&1
echo \"EXIT=\$?\""
assert_fire "改行で区切った 2 行目が echo で \$? を読むだけの形を deny（; echo と同じ壊れ方）"
run_hook "$GATE > log 2>&1
rc=\$?
tail -25 log
exit \"\$rc\""
assert_pass "rc を取ってログを読んでから exit \"\$rc\" で伝播する形は素通し（引用した参照も消費）"
run_hook "$GATE > log 2>&1
rc=\$?
if [ \"\$rc\" -ne 0 ]; then echo red; fi
echo done"
assert_pass "rc を制御構文が消費する形は素通し（診断以外の参照は消費）"
run_hook "$GATE > log 2>&1
if [ \$? -ne 0 ]; then exit 1; fi
echo done"
assert_pass "次の行の制御構文が \$? を直接読む形は素通し"
run_hook "$GATE > log 2>&1 && ok=1 || ok=0
[ \"\$ok\" = 1 ] || exit 1"
assert_pass "&& … || で変数へ受けて後段が消費する形は素通し"
run_hook "run_hook \"\$(payload 'git commit -m \"x; $GATE が要る\"' general-purpose false \"\")\"
assert_silent \"(4L-1)\""
assert_pass "二重引用符の中の \$(…) に入れ子で現れるゲート綴りは起動と見ない（mask が不透明に伏せる）"
run_hook "jq -n --arg c 'cat > note.md <<EOF
  $GATE
EOF
git status --short' '{a: 1}'
echo next"
assert_pass "複数行にまたがる引用文字列の中間行のゲート綴りは起動と見ない（引用符が閉じるまで 1 論理行）"
run_hook "run_gate() {
  $GATE > log 2>&1
}
run_gate; rc=\$?; exit \$rc"
assert_pass "関数本体の最終コマンドがゲート（} で閉じる暗黙 return）は素通し（閉じ行は rc を透過する）"
run_hook "if [ -n \"\$FULL\" ]; then
  FF_RUN_ALL_FULL=1 $GATE > log 2>&1
fi"
assert_pass "if ブロックの最終コマンドがゲート（fi で閉じる）は素通し"
run_hook "if [ x = y ]; then
  $GATE > log 2>&1
elif [ a = b ]; then
  FF_RUN_ALL_FULL=1 $GATE > log 2>&1
fi
rc=\$?
exit \$rc"
assert_pass "elif を挟む分岐の最終コマンドがゲートは素通し（境界判定は先頭語。条件が付いても境界）"
run_hook "while read -r x; do
  $GATE > log 2>&1
done < list
rc=\$?
exit \$rc"
assert_pass "リダイレクト付きの done で閉じるループは素通し（付属物で境界判定が変わらない）"
run_hook "case \"\$M\" in
  fast)
    $GATE > log 2>&1
    ;;
esac
rc=\$?
exit \$rc"
assert_pass "case 分岐の終端（;;）と esac で閉じる形は素通し"
run_hook "{
  $GATE > log 2>&1
} > out
rc=\$?
exit \$rc"
assert_pass "リダイレクト付きのグループ閉じ（} > out）は素通し"
run_hook "$GATE > log 2>&1
done_flag=1
echo x"
assert_fire "予約語を前置きに持つ識別子（done_flag=1）は境界ではないので deny（負の対照）"
run_hook "$GATE > log 2>&1
( echo x )
echo y"
assert_fire "中身を実行するサブシェル（( echo x )）は境界ではないので deny（開き括弧を含めない）"
run_hook "$GATE > log 2>&1
$GATE > log 2>&1"
assert_fire "連続するゲート起動（1 本目の rc を 2 本目が読まずに上書き）は deny"
run_hook "$GATE > log 2>&1
rc=\$?
$GATE > log 2>&1
exit \$?"
assert_fire "変数へ受けた 1 本目の rc を消費しないまま 2 本目を起動する形も deny"
run_hook "$GATE > log 2>&1 || RC=\$?
$GATE > log 2>&1 || RC=\$?
exit \${RC:-0}"
assert_pass "2 本のゲートを同じ変数へ受けて後段が消費する形は素通し"
run_hook "cd /repo; $GATE > log 2>&1
echo done"
assert_fire "前置コマンド付きの起動行が改行で落ちる形も deny"
assert_fix_generic "dropped の起動行に区切りがあれば一般形へ落とす（前置だけを起動として案内しない）"
run_hook "true || $GATE > log 2>&1
echo done"
assert_fix_generic "|| 前置でも一般形へ落とす"
run_hook "cat <<'EOF' > /tmp/note.md
Don't panic
EOF
$GATE > log 2>&1; echo done"
assert_fire "heredoc 本文の対にならない引用符が後続の事故形を隠さない（本文は読み飛ばす）"
run_hook "$GATE > log 2>&1
[ \$? -eq 0 ] && FF_RUN_ALL_FULL=1 $GATE > log2 2>&1"
assert_pass "fast が緑なら全件を続ける形（\$? を読んでから 2 本目を起動）は素通し（ゲート行でも消費判定が先）"
run_hook "$GATE > log 2>&1
rc=\$?
[ \"\$rc\" -eq 0 ] && FF_RUN_ALL_FULL=1 $GATE > log2 2>&1
exit \$?"
assert_pass "変数で受けた rc をゲート行の前置区間が消費する形は素通し"
run_hook "$GATE > log 2>&1 || RC=\$?
$GATE > log 2>&1 || RC=\$?
$GATE > log 2>&1 || RC=\$?
exit \${RC:-0}"
assert_pass "3 本のゲートを同じ変数へ条件付き集約して後段が消費する形は素通し"
run_hook "$GATE > log 2>&1
a=\$?
$GATE > log 2>&1
b=\$?
$GATE > log 2>&1
exit \$?"
assert_fire "別名の変数へ受けた rc を消費しないまま起動を重ねる形は deny"
run_hook "$GATE > log 2>&1
exit"
assert_fire "ゲート直後の引数なし exit は deny（文書化した偽陽性。伝播扱いにすると 5 形が無音になる）"
run_hook "$GATE 2>&1 | tail -20; exit"
assert_fire "パイプ段のゲート + 裸の exit を deny（裸の exit が運ぶのはパイプライン全体の rc）"
run_hook "nohup $GATE > log 2>&1 & exit"
assert_fire "background 起動 + 裸の exit を deny（運ぶのは & 起動の rc）"
run_hook "$GATE > log 2>&1
rc=\$?
rc=0
exit \$rc"
assert_fire "受けた rc を \$? 由来でない値で上書きしてから exit する形は deny（元の rc は失われている）"
run_hook "$GATE > log 2>&1
rc=\$?
rc=\$((rc|0))
exit \$rc"
assert_pass "自己参照する再代入（算術式）は上書きではないので素通し"
run_hook "$GATE > log 2>&1
rc=\$?
echo \"\$rc\"; rc=0
exit \$rc"
assert_fire "同じ行に診断の参照と無条件上書きが同居しても上書きを見逃さない（判定は区間単位）"
run_hook "$GATE > log 2>&1
rc=\$?
rc=0; exit \$rc"
assert_fire "同じ行の上書き → 参照（rc=0; exit \${rc}）を deny（区間の実行順に判定する。Issue \`#1805\`）"
run_hook "$GATE > log 2>&1
rc=\$?; rc=0; exit \$rc"
assert_fire "捕獲と同じ行の上書き → 参照（rc=\$?; rc=0; exit \${rc}）も deny"
run_hook "$GATE > log 2>&1
rc=\$?
rc=\${rc:-0}; exit \$rc"
assert_pass "自己参照する再代入（rc=\${rc:-0}）を同じ行に含む形は上書きではないので素通し"
run_hook "$GATE > log 2>&1
rc=\$?
rc=\$((rc|0)); exit \$rc"
assert_pass "自己参照する再代入（算術式）を同じ行に含む形も素通し"
run_hook "$GATE > log 2>&1
rc=\$?
false && rc=0; exit \$rc"
assert_pass "短絡で実行されないことがある代入（false && rc=0）の後の参照は消費として素通し"
run_hook "$GATE > log 2>&1 && ok=1"
assert_pass "&& の末尾代入（短絡でゲートの rc が残る）が単位の最終行でも素通し"
run_hook "$GATE > log 2>&1 && ok=1
echo done"
assert_fire "&& の末尾代入の次の行が診断だけなら deny（\$? の持ち越しとして追う）"
run_hook "cat <<\\EOF > /tmp/note.md
Don't panic
EOF
$GATE > log 2>&1; echo done"
assert_fire "バックスラッシュ引用の区切り語（<<\\EOF）でも heredoc 本文を読み飛ばす"
run_hook "echo 'open
prose line
$GATE > log 2>&1; echo done"
assert_fire "閉じない引用符の後 19 行以下で終わる入力でも範囲内の事故形を deny（単位終端でも再投入する。Issue \`#1805\`）"
run_hook "echo 'open
cat <<EOF
$GATE 2>&1 | tail -3"
assert_fire "閉じない引用符の再投入で開いた未終端 heredoc の後続行も deny（再投入を繰り返す）"

echo "guard-exit-code: fail-open（jq 以前・非 Bash・壊れた入力）"
run_hook_on "$TARGET" 'echo ok'
assert_pass "対象外のコマンドは無出力 exit 0"
RC=0
OUT="$(printf 'not-json' | bash "$TARGET" 2>/dev/null)" || RC=$?
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "壊れた stdin JSON は無出力 exit 0"
else
  bad "壊れた stdin JSON: exit=$RC out=[$OUT]"
fi
RC=0
OUT="$(jq -n --arg c 'bash /repo/x/run-all.sh > log 2>&1; echo "rc=$?"' \
  '{tool_name: "Read", tool_input: {command: $c}, cwd: "/tmp"}' | bash "$TARGET" 2>/dev/null)" || RC=$?
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "tool_name が Bash でなければ素通し"
else
  bad "非 Bash が素通ししない: exit=$RC out=[$OUT]"
fi

echo "guard-exit-code: stdin の drain（fail-open でも書き手に EPIPE を返さない）"
BIG_PAYLOAD="$(jq -n '{tool_name: "Bash", tool_input: {command: "echo ok"}, cwd: "/tmp"}')$(printf '%*s' 200000 '')"
RC=0
OUT="$(printf '%s' "$BIG_PAYLOAD" | PATH="/nonexistent" /bin/bash "$TARGET" 2>/dev/null)" || RC=$?
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "PATH 空の環境でも stdin を読み切ってから無出力 exit 0"
else
  bad "PATH 空の drain: exit=$RC out=[$OUT]（rc=141 なら hook が stdin を drain せずに exit している）"
fi
RC=0
OUT="$(printf '%s' "$BIG_PAYLOAD" | FF_DEV_TOOLKIT_SKIP=exit-code PATH="/nonexistent" /bin/bash "$TARGET" 2>/dev/null)" || RC=$?
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "opt-out でも stdin を読み切ってから無出力 exit 0"
else
  bad "opt-out の drain: exit=$RC out=[$OUT]"
fi

echo "guard-exit-code: ASDD ゲートの早期終了経路でも stdin を読み切る"
ASDD_ON="$TEST_TMP/asdd-hooks-on"
ASDD_OFF="$TEST_TMP/asdd-hooks-off"
mkdir -p "$ASDD_ON" "$ASDD_OFF"
ff_asdd_fixture "$ASDD_ON" true
ff_asdd_fixture "$ASDD_OFF" false
ASDD_PAYLOAD="$(ff_asdd_big_payload '{"tool_name":"Bash","tool_input":{"command":"echo ok"},"cwd":"/tmp","hook_event_name":"PreToolUse"}')"
ff_asdd_drain_probe "$TARGET" "$ASDD_PAYLOAD" "$ASDD_ON" PATH=/nonexistent
if [ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]; then
  ok ".asdd 設定あり + node 不在（ゲートが停止）でも stdin を読み切ってから無出力 exit 0"
else
  bad "ASDD ゲート（node 不在）の drain: exit=$FF_ASDD_DRAIN_RC out=[$FF_ASDD_DRAIN_OUT]"
fi
if command -v node >/dev/null 2>&1; then
  ff_asdd_drain_probe "$TARGET" "$ASDD_PAYLOAD" "$ASDD_OFF"
  if [ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]; then
    ok "features.hooks=false（ゲートが無効と判定）でも stdin を読み切ってから無出力 exit 0"
  else
    bad "ASDD ゲート（feature 無効）の drain: exit=$FF_ASDD_DRAIN_RC out=[$FF_ASDD_DRAIN_OUT]"
  fi
else
  echo "  ○ skip: node が無いため features.hooks=false 経路は未検査（guard-exit-code の ASDD ゲート無効判定）"
fi

echo "guard-exit-code: ASDD ゲートの検証不能は候補コマンドに限り deny（無効は素通し）"
# node だけを PATH から落とす（jq / awk / bash など hook と検出器が使うものは残す）。
NONODE_BIN="$TEST_TMP/nonode-bin"
mkdir -p "$NONODE_BIN"
for _tool in jq awk sed head cat grep tr date; do
  _p="$(command -v "$_tool" 2>/dev/null || true)"
  [ -n "$_p" ] && ln -s "$_p" "$NONODE_BIN/$_tool"
done
ln -s /bin/bash "$NONODE_BIN/bash"
ln -s /bin/sh "$NONODE_BIN/sh"
asdd_probe() { # <cwd> <command> [NAME=VALUE ...]
  local cwd="$1" cmd="$2" json
  shift 2
  json="$(jq -n --arg c "$cmd" --arg d "$cwd" \
    '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d, hook_event_name: "PreToolUse"}')"
  ff_asdd_drain_probe "$TARGET" "$json" "$cwd" "$@"
  RC="$FF_ASDD_DRAIN_RC"
  OUT="$FF_ASDD_DRAIN_OUT"
  DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
  EVENT="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.hookEventName // empty' 2>/dev/null || true)"
  REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
}
asdd_probe "$ASDD_ON" "$GATE > log 2>&1; echo \"rc=\$?\"" "PATH=$NONODE_BIN"
assert_fire ".asdd 設定あり + node 不在（検証不能）× 候補コマンドは deny"
case "$REASON" in
  *ASDD*) ok "検証不能の理由文が ASDD ゲートを名指しする" ;;
  *) bad "検証不能の理由文に ASDD の記述が無い: [$REASON]" ;;
esac
asdd_probe "$ASDD_ON" 'git log --oneline -20' "PATH=$NONODE_BIN"
assert_pass ".asdd 設定あり + node 不在でも非候補コマンドは素通し（fail-closed の面は候補に限る）"
# node は在るが設定を読めない（asdd-feature.mjs の例外経路 = rc 2）を node シムで模擬する。
NODE2_BIN="$TEST_TMP/node2-bin"
mkdir -p "$NODE2_BIN"
printf '#!/bin/sh\necho "ff-dev-toolkit: ASDD 設定を検証できないため任意Hookを停止しました" >&2\nexit 2\n' > "$NODE2_BIN/node"
chmod +x "$NODE2_BIN/node"
asdd_probe "$ASDD_ON" "$GATE > log 2>&1; echo \"rc=\$?\"" "PATH=$NODE2_BIN:$PATH"
assert_fire ".asdd 設定あり + 設定を読めない（ゲート rc 2）× 候補コマンドは deny"
if command -v node >/dev/null 2>&1; then
  asdd_probe "$ASDD_OFF" "$GATE > log 2>&1; echo \"rc=\$?\""
  assert_pass "features.hooks=false（無効）× 候補コマンドは従来どおり無音で素通し"
  asdd_probe "$ASDD_ON" "$GATE > log 2>&1; echo \"rc=\$?\""
  assert_fire "features.hooks=true（有効）× 事故形は deny（ゲートを読む形にしても判定は変わらない）"
else
  echo "  ○ skip: node が無いため features.hooks=false / true の経路は未検査"
fi

echo "guard-exit-code: hooks.json 登録の静的照合"
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[]
    | select(.command | contains("guard-exit-code.sh"))' "$HOOKS_JSON" >/dev/null 2>&1; then
  ok "hooks.json の PreToolUse（Bash matcher）に登録されている"
else
  bad "hooks.json の PreToolUse（Bash matcher）に guard-exit-code.sh が無い"
fi
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[]
    | select(.command | contains("guard-exit-code.sh")) | select(.timeout == 30)' "$HOOKS_JSON" >/dev/null 2>&1; then
  ok "hooks.json の timeout は子の枠（10秒、MSYS / Cygwin は25秒）に集約余裕を加えた30秒"
else
  bad "hooks.json の guard-exit-code.sh に timeout: 30 が無い"
fi
if grep -q '^#.*終了コード' "$TARGET"; then
  ok "guard-exit-code.sh のヘッダが終了コードガードに言及する"
else
  bad "guard-exit-code.sh のヘッダに終了コードガードの記述が無い"
fi

echo "guard-exit-code: 変異検出（コピーへ当て、本番検査と同形の針が赤になること）"
MUT_DIR="$TEST_TMP/mut"
MUT="$(make_copy "$MUT_DIR" "$DETECTOR")"
# 変異 1: fail-closed を fail-open へ倒す
sed 's/|| deny_unavailable "検出器のファイルが無いか読めません"/|| exit 0/' "$TARGET" > "$MUT"
rm -f "$MUT_DIR/tests/lib/exit-code-guard.sh"
run_hook_on "$MUT" "$GATE > log 2>&1; echo \"rc=\$?\""
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "変異検出: 検出器不在を exit 0 へ倒すと AC4 の deny 検査は赤になる"
else
  bad "fail-closed 除去の変異が deny のまま: decision=[$DECISION]"
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# 変異 2（退役 2026-09-21）: 共有ヘルパの heredoc 読み飛ばしを無効化しても、検出器自身が
# heredoc の opener / terminator を認識して本文を読み飛ばすようになった（Issue `#1748`）ため、
# 本文の同型は素通しのままで赤転しない。ヘルパの読み飛ばし自体の検出力はヘルパの suite が持つ。
# hook 側に残るヘルパ契約（不在・破損・awk 失敗の fail-closed）は上の AC4 検査がそのまま担う。

# 変異 3: ACK 抜け道を消す
sed "s/^  'FF_EXIT_CODE_ACK=1 '\*|'FF_EXIT_CODE_ACK=1\t'\*) exit 0 ;;/  __never_match__) exit 0 ;;/" "$TARGET" > "$MUT"
run_hook_on "$MUT" "FF_EXIT_CODE_ACK=1 $GATE > log 2>&1; echo \"rc=\$?\""
if [ "$RC" -eq 0 ] && [ "$DECISION" = "deny" ]; then
  ok "変異検出: ACK 分岐を消すと抜け道検査は赤になる"
else
  bad "ACK 分岐を消しても素通しのまま: decision=[$DECISION] out=[$OUT]"
fi

# 変異 4: 候補の前置フィルタを常に真にする（fail-closed の面が全 Bash 呼び出しへ広がる）
# 候補の綴りには `|` の後ろの `&&`（pipe-and-chain）も並ぶ（Issue `#2593`）
sed 's/^  \*.\$?.\*|\*PIPESTATUS\*|\*"\$GATE_NAME"\*[^)]*) : ;;/  *) : ;;/' "$TARGET" > "$MUT"
cmp -s "$TARGET" "$MUT" && bad "変異 4 の sed が前置フィルタの行に当たっていない（変異が入っていない）"
rm -f "$MUT_DIR/tests/lib/exit-code-guard.sh"
run_hook_on "$MUT" 'git log --oneline -20'
if [ "$RC" -eq 0 ] && [ "$DECISION" = "deny" ]; then
  ok "変異検出: 候補フィルタを常に真にすると「非候補は素通し」検査は赤になる"
else
  bad "候補フィルタを外しても非候補が素通しのまま: decision=[$DECISION] out=[$OUT]"
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# 変異 5: 未終端 heredoc の検出（共有ヘルパの awk END）を消す
cp "$TARGET" "$MUT"
sed 's/^    if (nd > 0) exit 3$//' "$HELPER" > "$MUT_DIR/tests/lib/heredoc-strip.sh"
if cmp -s "$HELPER" "$MUT_DIR/tests/lib/heredoc-strip.sh"; then
  bad "変異 5 の注入が空振り（ヘルパの未終端検査行が見つからない）"
fi
run_hook_on "$MUT" "git commit -m \"refactor: a << B ordering\"
$GATE > log 2>&1; echo \"rc=\$?\""
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "変異検出: 未終端 heredoc の検出を消すと 2 行目の事故形が素通しになり、その検査は赤になる"
else
  bad "未終端検出を消しても deny のまま: decision=[$DECISION] out=[$OUT]"
fi
cp "$HELPER" "$MUT_DIR/tests/lib/heredoc-strip.sh"

# 変異 6: ASDD ゲートの rc 読みを `|| exit 0` へ戻す（検証不能を無効と同じに畳む）
MUT_ASDD_DIR="$TEST_TMP/mut-asdd"
MUT_ASDD="$(make_copy "$MUT_ASDD_DIR" "$DETECTOR")"
sed 's/^asdd_hook_enabled hooks$/asdd_hook_enabled hooks || exit 0/' "$TARGET" > "$MUT_ASDD"
if cmp -s "$TARGET" "$MUT_ASDD"; then
  bad "変異 7 の注入が空振り（asdd_hook_enabled hooks の行が見つからない）"
fi
ff_asdd_drain_probe "$MUT_ASDD" "$(jq -n --arg c "$GATE > log 2>&1; echo \"rc=\$?\"" --arg d "$ASDD_ON" \
  '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d, hook_event_name: "PreToolUse"}')" "$ASDD_ON" "PATH=$NONODE_BIN"
if [ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]; then
  ok "変異検出: rc 読みを || exit 0 へ戻すと「検証不能 × 候補は deny」検査は赤になる"
else
  bad "rc 読みを || exit 0 へ戻しても deny のまま: out=[$FF_ASDD_DRAIN_OUT]"
fi

# 変異 7: 実値案の安全条件（区切りがちょうど 1 個）を外す
sed 's/^  \*) \[ "\$sep_n" -eq 1 \] || launch_ok=0 ;;$/  *) : ;;/' "$TARGET" > "$MUT"
run_hook_on "$MUT" "x=1; $GATE > log 2>&1; echo done"
MUT_FIX="$(fix_block)"
case "$MUT_FIX" in
  *"$GENERIC"*) bad "安全条件を外しても一般形のまま: [$MUT_FIX]" ;;
  *) ok "変異検出: 安全条件を外すと先頭区間（x=1）を起動として案内し、一般形の検査は赤になる" ;;
esac

# 変異 8: 検出器の論理行をまたぐ持ち越し追跡（track_gate の呼び出し）を消す（Issue `#1748`）
cp "$TARGET" "$MUT"
sed 's/^  track_gate(line, start, m, swallowed)$/  swallowed = swallowed/' "$DETECTOR" > "$MUT_DIR/tests/lib/exit-code-guard.sh"
if grep -q 'track_gate(line, start, m, swallowed)' "$MUT_DIR/tests/lib/exit-code-guard.sh"; then
  bad "変異 8 が当たっていない（track_gate の呼び出し行が sed に一致しない）"
else
  run_hook_on "$MUT" "nohup $GATE > log 2>&1
rc=\$?
echo \"EXIT=\$rc\""
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "変異検出: 持ち越し追跡を消すと AC1（改行区切りで exit \$rc を落とした形）の deny 検査は赤になる"
  else
    bad "持ち越し追跡を消しても deny のまま: decision=[$DECISION]"
  fi
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# 変異 9: ゲート起動行での消費判定（制御構文が \$? を読む分岐）を消す（3 回転目の設計変更）
cp "$TARGET" "$MUT"
sed 's/^    } else if (is_status(segs\[1\]) \&\& t !~ \/^(echo|printf)(\[\[:space:\]\]|\$)\/) {$/    } else if (0) {/' "$DETECTOR" > "$MUT_DIR/tests/lib/exit-code-guard.sh"
if grep -q 'is_status(segs\[1\]) && t !~' "$MUT_DIR/tests/lib/exit-code-guard.sh"; then
  bad "変異 9 が当たっていない（消費判定の分岐行が sed に一致しない）"
else
  run_hook_on "$MUT" "$GATE > log 2>&1
[ \$? -eq 0 ] && FF_RUN_ALL_FULL=1 $GATE > log2 2>&1"
  if [ "$RC" -eq 0 ] && [ "$DECISION" = "deny" ]; then
    ok "変異検出: ゲート行の消費判定を消すと「fast が緑なら全件を続ける形は素通し」は赤になる"
  else
    bad "消費判定を消しても素通しのまま: decision=[$DECISION]"
  fi
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# （`is_status_exit` を旧正規表現へ戻す変異は 2026-09-21 に撤去した。追加回転で拡張そのものを
# revert したため変異後の状態が出荷状態と一致して赤転しえない。拡張が偽陰性 5 形を開くことは
# 上の assert_fire 3 本（裸 exit / パイプ + 裸 exit / background + 裸 exit）が直接張っている。）

# 変異 10: ブロック境界の判定を「行全体の完全一致の名簿」へ戻す（名簿方式の取りこぼしを張る）
cp "$TARGET" "$MUT"
awk '
  /^  if \(w ~ \/\^\(fi\|done\|esac\|else\|elif\|then\|do\)\$\/\) return 1$/ {
    print "  if (s ~ /^(fi|done|esac|else|then|do)$/) return 1"
    print "  if (w != \"\") return 0"
    mutated = 1
    next
  }
  { print }
  END { if (!mutated) exit 9 }
' "$DETECTOR" > "$MUT_DIR/tests/lib/exit-code-guard.sh"
if [ "$?" -ne 0 ]; then
  bad "変異 10 が当たっていない（is_block_boundary の予約語判定行が見つからない）"
else
  run_hook_on "$MUT" "if [ x = y ]; then
  $GATE > log 2>&1
elif [ a = b ]; then
  FF_RUN_ALL_FULL=1 $GATE > log 2>&1
fi
rc=\$?
exit \$rc"
  if [ "$RC" -eq 0 ] && [ "$DECISION" = "deny" ]; then
    ok "変異検出: 境界判定を完全一致の名簿へ戻すと「elif を挟む分岐は素通し」は赤になる"
  else
    bad "名簿へ戻しても素通しのまま: decision=[$DECISION]"
  fi
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# 変異 11: 消費と上書きを実行順ではなく「消費を優先」へ戻す（Issue `#1805` の修正前の判定順）。
# 無条件の上書きの区間でも即座に 2 を返さず印だけ付け、後続の参照があれば消費（1）を返すようにする
# （短絡の直後の代入と同じ扱いを全区間へ広げる）。
cp "$TARGET" "$MUT"
awk '
  /^function var_event\(/ { inf = 1 }
  inf && /^        if \(!cond\) return 2$/ { print "        ow = 1"; hit++; next }
  /^}$/ { inf = 0 }
  { print }
  END { if (hit != 1) exit 9 }
' "$DETECTOR" > "$MUT_DIR/tests/lib/exit-code-guard.sh"
if [ "$?" -ne 0 ]; then
  bad "変異 11 が当たっていない（var_event の無条件上書きの return 2 行が見つからない）"
else
  run_hook_on "$MUT" "$GATE > log 2>&1
rc=\$?
rc=0; exit \$rc"
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "変異検出: 消費を優先する判定順へ戻すと「同じ行の上書き → 参照を deny」は赤になる"
  else
    bad "消費優先へ戻しても deny のまま: decision=[$DECISION]"
  fi
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# 変異 12: 単位終端（flush）での引用符結合の再投入を消す（Issue `#1805` の修正前の終端経路）
cp "$TARGET" "$MUT"
sed 's/^  if (open_q != "" \&\& buf != "") {$/  if (0) {/' "$DETECTOR" > "$MUT_DIR/tests/lib/exit-code-guard.sh"
if cmp -s "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"; then
  bad "変異 12 が当たっていない（flush の再投入分岐の行が sed に一致しない）"
else
  run_hook_on "$MUT" "echo 'open
prose line
$GATE > log 2>&1; echo done"
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "変異検出: 単位終端の再投入を消すと「閉じない引用符の後 19 行以下でも deny」は赤になる"
  else
    bad "単位終端の再投入を消しても deny のまま: decision=[$DECISION]"
  fi
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# 変異 13: 背景実行で名簿外を主体にする分岐を消す
cp "$TARGET" "$MUT"
sed 's/if (ENVIRON\["ff_exit_code_any_launch"\] == "1") {/if (0) {/' "$DETECTOR" > "$MUT_DIR/tests/lib/exit-code-guard.sh"
# 照合は分岐の if 行そのものに限る（持ち越しの引き継ぎ条件にも同じ比較式があるため。Issue `#2672`）
if grep -q 'if (ENVIRON\["ff_exit_code_any_launch"\] == "1") {' "$MUT_DIR/tests/lib/exit-code-guard.sh"; then
  bad "変異 13 が当たっていない（背景の名簿外分岐が sed に一致しない）"
else
  run_hook_bg_on "$MUT" 'npm test > log 2>&1; echo "rc=$?"'
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "変異検出: 背景の名簿外分岐を消すと npm の echo 終端は素通しになり、その検査は赤になる"
  else
    bad "背景の名簿外分岐を消しても deny のまま: decision=[$DECISION]"
  fi
fi
cp "$DETECTOR" "$MUT_DIR/tests/lib/exit-code-guard.sh"

# 変異 14: 上限の無い待ちのタグを出さない
cp "$PLUGIN_ROOT/tests/lib/wait-bounds.sh" "$MUT_DIR/tests/lib/wait-bounds.sh"
sed 's/print "unbounded /print "muted /' "$PLUGIN_ROOT/tests/lib/wait-bounds.sh" > "$MUT_DIR/tests/lib/wait-bounds.sh"
if grep -q 'print "unbounded ' "$MUT_DIR/tests/lib/wait-bounds.sh"; then
  bad "変異 14 が当たっていない（unbounded の print が sed に一致しない）"
else
  run_hook_bg_on "$MUT" 'until ready; do sleep 1; done'
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "変異検出: 上限の無い待ちのタグを消すと until sleep は素通しになり、その検査は赤になる"
  else
    bad "上限の無い待ちのタグを消しても deny のまま: decision=[$DECISION]"
  fi
fi
cp "$PLUGIN_ROOT/tests/lib/wait-bounds.sh" "$MUT_DIR/tests/lib/wait-bounds.sh"

# 変異 15: 見つからない timeout のタグを出さない
sed 's/print "missing-timeout /print "muted /' "$PLUGIN_ROOT/tests/lib/wait-bounds.sh" > "$MUT_DIR/tests/lib/wait-bounds.sh"
if grep -q 'print "missing-timeout ' "$MUT_DIR/tests/lib/wait-bounds.sh"; then
  bad "変異 15 が当たっていない（missing-timeout の print が sed に一致しない）"
else
  run_hook_on "$MUT" 'timeout 30 true' "PATH=$WITHOUT_BIN"
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "変異検出: missing-timeout のタグを消すと見つからない timeout は素通しになり、その検査は赤になる"
  else
    bad "missing-timeout のタグを消しても deny のまま: decision=[$DECISION]"
  fi
fi
cp "$PLUGIN_ROOT/tests/lib/wait-bounds.sh" "$MUT_DIR/tests/lib/wait-bounds.sh"

# ---- Windows の jq.exe（改行を \r\n で出す）でも同じ判定になる（Issue `#2017`）----
# hook は tool_name と command を改行で連結して 1 回の jq で取り出す。修正前は先頭が `Bash\r` に
# なって case に当たらず、黙って素通りしていた（2026-10-03 に Windows 実機で deny が出ないことを
# 実測）。シムは Linux / macOS でも同じ値を再現するので、ここは修正前の hook で赤になる。
echo "guard-exit-code: CRLF を出す jq でも同じ判定"
CRLF_BIN="$TEST_TMP/crlf-jq-bin"
crlf_rc=0
ff_crlf_jq_shim "$CRLF_BIN" "$JQ_BIN" || crlf_rc=$?
if [ "$crlf_rc" -eq 2 ]; then
  echo "  ○ skip: perl が無いため CRLF の jq を再現できません（この 3 検査は未実行）"
elif [ "$crlf_rc" -ne 0 ]; then
  bad "CRLF の jq シムを作れませんでした（rc=${crlf_rc}）"
else
  SAVED_PATH="$PATH"
  PATH="$CRLF_BIN:$PATH"
  run_hook "$GATE 2>&1 | tail -20"
  assert_fire "CRLF の jq でも、末尾 | tail で終端する形を deny"
  run_hook 'npm test 2>&1 | tail -20; echo "EXIT=$?"'
  assert_fire "CRLF の jq でも、フィルタ終端の直後で \$? を読む形を deny"
  run_hook "$GATE > log 2>&1; rc=\$?; echo \"EXIT=\$rc\"; exit \$rc"
  assert_pass "CRLF の jq でも、推奨形（診断を出してから伝播）は素通し"
  PATH="$SAVED_PATH"
fi

echo "guard-exit-code: rg の標準入力待ち（行列・判定不能・変異は rg-stdin.sh）"
if bash "$SCRIPT_DIR/rg-stdin.sh"; then
  ok "rg-stdin.sh（検索パスの無い rg の deny / allow 行列・判定不能・変異検出）が緑"
else
  bad "rg-stdin.sh が失敗しました（上の ✗ 行）"
fi

echo "guard-exit-code: 背景実行のゲート起動の前置き行（fixture・一致・変異は bg-prefix.sh）"
if bash "$SCRIPT_DIR/bg-prefix.sh"; then
  ok "bg-prefix.sh（代入・cd で始まる背景起動の OBS fixture・hook と exit_code_scan の一致・変異検出）が緑"
else
  bad "bg-prefix.sh が失敗しました（上の ✗ 行）"
fi

echo "guard-exit-code: 単語分割の前置きを判定入力から外す（fixture・一致・変異は zsh-prefix.sh）"
if bash "$SCRIPT_DIR/zsh-prefix.sh"; then
  ok "zsh-prefix.sh（前置き付きの伝播は通過・伝播を欠くとゲート起動行で停止・定義の変異で赤）が緑"
else
  bad "zsh-prefix.sh が失敗しました（上の ✗ 行）"
fi

echo "guard-exit-code: fail-fast でない git 書き込み連鎖（行列・書換実測・判定不能・変異は git-write-chain.sh）"
if bash "$SCRIPT_DIR/git-write-chain.sh"; then
  ok "git-write-chain.sh（OBS-104 の 3 形・4 軸・書換実行・判定不能・変異）が緑"
else
  bad "git-write-chain.sh が失敗しました（上の ✗ 行）"
fi

echo "guard-exit-code: 背景実行の判定は行を足しても変わらない（組み合わせ・名簿・変異は prefix-invariance.sh）"
if bash "$SCRIPT_DIR/prefix-invariance.sh"; then
  ok "prefix-invariance.sh（準備の行・表示だけの行を足す前後の一致・判定が変わる形の名簿・既知の食い違い・変異検出）が緑"
else
  bad "prefix-invariance.sh が失敗しました（上の ✗ 行）"
fi

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✗ guard-exit-code: ${FAIL} 件失敗（成功 ${PASS} 件）" >&2
  REACHED_END=1
  exit 1
fi
bash "$SCRIPT_DIR/rewrite.sh"
echo "✅ guard-exit-code: all ${PASS} checks passed"
REACHED_END=1
exit 0
