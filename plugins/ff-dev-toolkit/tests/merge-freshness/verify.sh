#!/usr/bin/env bash
# 空振り検出: 赤の検査だけを回し直した記録（RERUN_SUITES / SUITE_RESULTS。Issue `#3394`）は、足した範囲だけを切り出した対照が 36/0。照合器の MODE の条件を外すと 4 件、名前が空でないことの条件を外すと 1 件、読み替えを消すと 2 件（別 checkout の記録の節でも 1 件）、--print-record の許可キーから外すと 1 件、記録器の据え置きを消すと 2 件、変更ベースまで据え置くと 1 件、HEAD が動いた赤でも結果を残すと 1 件、fail 以外・partial 以外でも受けると 2 件・1 件が赤（2026-12-25 macOS / bash 3.2 実測、変異の bash 構文 rc 0）。
# 空振り検出: 「明示引数なら記録しない」の縮退（Issue `#892`）は ff_record_gate_head の中だけを見る（Issue `#3388`）。縮退の行を関数の中へ戻す・関数の名前を変える、の 2 変異はどちらも赤（2026-12-25 macOS 実測、/bin/bash 3.2）。
# 空振り検出: 未追跡ファイルの除外（Issue `#3211`、FF_GATE_RECORD_IGNORE_UNTRACKED）は対照 396/0。記録器で除外中に追跡ファイルの変更を捨てる変異は 2 件（AC3）、残った側の status を `--untracked-files=normal` へ戻す変異は 1 件（残りを 1 ファイルずつ名指す針。汚れの有無は normal でも同じで、この針を足す前は 395/0 で素通りした）、除外した側を normal へ戻す変異は 4 件（件数 3 と TAB 区切りの一覧）が赤（2026-12-08 macOS / git 2.49 実測、各変異の bash 構文 rc 0）。
# 空振り検出: 同じ除外のレビュー 1 巡目の追加（pathspec の解釈を変える環境変数・core.ignorecase・サブモジュール・一覧の 50 件打ち切り・記録の前の削除）は対照 414/0。記録器の問い合わせから環境変数の unset を外す変異は 5 件、追跡側を `--untracked-files=no` で取り直す変異は 2 件（サブモジュール）、外した一覧を一致の pathspec で別に問い合わせる変異は 3 件、一覧の上限を 51 にする変異は 2 件が赤（2026-12-09 macOS / git 2.49 実測、各変異の bash 構文 rc 0）。
# 空振り検出: 同じ除外のレビュー 2 巡目の追加（問い合わせの順。全件の問い合わせの直前に一致しないファイルを作る git の差し替えで、2 回の問い合わせの間に増えた状態を再現する）は対照 418/0。問い合わせを除外後 → 全件の順へ戻す変異で 3 件が赤（間に増えたファイルを「外した」と記録して DIRTY=no へ倒れる。2026-12-09 macOS / git 2.49 実測、変異の bash 構文 rc 0）。
# 空振り検出: 記録なし・別ブランチ記録の ACTION 案内（別 checkout の --gate-record / --record-from-other-checkout 経路）。check-merge-freshness.sh の単独変異 2 種（drop-missing-record-hint で記録なし案内 2 件赤、drop-other-branch-hint で別ブランチ案内 2 件赤。SURVIVED 0、2026-12-06 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0、無変異 361 件緑）。
# 空振り検出: 鮮度赤の --checks 分岐（--checks none / passed / 不正値）。check-merge-freshness.sh の単独変異 2 種（drop-checks-none で --checks none 案内が赤、drop-checks-allowlist で --checks invalid 拒否が赤。SURVIVED 0、2026-11-30 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: verify-gate の fixture で不一致のホスト実体・symlink の scripts を渡すと pnpm 起動前に exit 2。fixture を空にしても完了マーカー不在で赤。
# 空振り検出: record-gate-head.sh のsource不在は検査対象不在を名指ししてrc1（2026-10-23 macOS実測）。
# 空振り検出: 未追跡表示の明示を本判定だけ外す変異は4件赤、失敗診断だけ外す変異は1件赤。常時dirtyは48件赤、記録器を同名の空ファイルへ替えると119件赤。各bash-n rc0、無変異288件緑（2026-10-23 macOS実測）。
# 空振り検出: 共有生成器の実呼出しを抽出したfocused針は旧針0/1→新針1/0。第三引数REMOTE_HEADだけをLOCAL_HEADへ変える単独変異・呼出し不在（:へ置換）・同名空対象は各0/1で赤、対象コピーは全bash-n rc0（2026-10-22 macOS実測）。
# 空振り検出: 抽出先 scripts/lib/finish-precheck.sh を空にすると 277/0 から267/10となり、鮮度分岐の切り出し0行・停止と報告・生成先端の針が赤になる（2026-10-22 実測）。
#
# merge-freshness: マージ直前の鮮度ゲート（「リモート先端 == ゲート実測対象」）の回帰検査。
#
# 守っている事故（Issue #880）: ローカルで回した検証スイートの結果は**その時点の特定
# コミットに対する実測**である。実測とマージのあいだにリモートが進んでいると、
# squash merge は未実測のコミットまで畳み込み、ゲートを回した意味が消える。実測では、
# cloud セッションが作成した PR をローカルで引き取って作業しているあいだに、同じ
# セッションが同じブランチへ別方向の修正を push していた。
#
# `gh pr merge --match-head-commit` はこの窓を守らない。あれが守るのは **AC 照合の後**の
# 追加 push で、照合より前に進んでいた分は `headRefOid` を読む時点で既に「照合済み」に
# なっている。だから別の検査が要る。
#
# 検査は 4 層:
#   A. scripts/check-merge-freshness.sh の振る舞い。一致（無出力・exit 0）/ 不一致
#      （exit 1 + 関係の分類）/ 判定不能（exit 2）/ 検査不成立（exit 3）の分水嶺。
#      **一致時に何も出力しない**ことは受け入れ条件そのものなので、stdout / stderr の
#      空を直接測る（「余計な出力を出さない」は否定の主張で、目視では腐る）
#   B. scripts/record-gate-head.sh の振る舞い。実測対象の記録が自己申告ではなく機械の
#      書き込みであること、汚れた木を汚れとして記録すること
#   C. tests/run-all.sh の配線。既定一覧の緑が**全件緑**（STATUS=pass）として、明示引数の
#      緑が**部分実行**（STATUS=partial + 通った suite 一覧）として記録されること、
#      赤い実行が前回の緑を無効化すること、記録の失敗が検証結果の失敗に化けないこと
#      （いずれも文字列照合ではなく終了コードと記録の中身で実測）
#   D. SKILL.md / git-workflow.md / 本リポジトリ側 DEPLOYMENT.md の契約文言が
#      スクリプトの振る舞いから drift していないこと。DoD が文章側にも要求している
#
# 空振り検出: 別 checkout の記録（--record-from-other-checkout）について、ブランチ照合の除外を
# 宣言に関係なく常に効かせると「宣言なしの --record / FF_GATE_RECORD_FILE / 既定パスの写しは
# 別ブランチで判定不能」が、常に効かせないと「別 checkout の記録の一致（exit 0）/ 不一致（exit 1）」が、
# 宣言時の不一致を判定不能へ緩めると「COMMIT が先端と食い違えば exit 1」が赤になる（2026-10-16 実測）。
# リポジトリ外で宣言時の判定不能（elif）を消すと「リポジトリ外では別 checkout の記録を一致にしない」が、
# --print-record との併用の拒否を消すと「宣言を黙って捨てない」が赤になる（2026-10-16 実測）。
#
# 配置差: 公開リポジトリもモノレポと同じ `plugins/ff-dev-toolkit/` 構造を保つが、
# **リポジトリ側の `docs/` を持たない**。配布物とスキルは常に検査し、`docs/` は存在する
# ときだけ検査する（workflow-tier と同じ流儀）。
#
# 依存は POSIX ユーティリティ + `git` + `mktemp`。どちらかが無い環境では suite 全体を
# 行頭 `○ skip` + exit 0 で飛ばす（部分 skip はランナーの契約に抵触する）。本 suite は
# run-all.sh の REQUIRED_SUITES に載っているので、その skip は明示許可が要る。
# 品質ゲートスキルの fixture はプラグインの必須依存 Perl を追加で使う。
#
# 使い方: bash plugins/ff-dev-toolkit/tests/merge-freshness/verify.sh
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/check-merge-freshness.sh scripts/record-gate-head.sh tests/run-all.sh
# run-all-depends: scripts/lib/finish-precheck.* scripts/lib/abs-path.* .claude-plugin/plugin.json
# run-all-depends: skills/close-issue/SKILL.md skills/close-issue/references/merge-gate.md
# run-all-depends: skills/verify-gate/SKILL.md skills/verify-gate/scripts/run.sh scripts/secret-scan.sh
# run-all-depends: docs-template/05-operations/deployment/git-workflow.md /docs/05-operations/DEPLOYMENT.md
# run-all-not-depends: scripts/finish.sh 説明の言及（鮮度分岐の実体は scripts/lib/finish-precheck.sh を読む）。実行しない
# run-all-not-depends: tests/run-all/verify.sh 説明の言及（mktemp の扱いの出典）
# run-all-not-depends: /docs/04-quality/TESTING.md DEPLOYMENT.md が無いときだけ存在を見る（中身は読まない。DEPLOYMENT.md の変更は宣言で選ばれる）

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
TESTS_DIR="$(cd "$SCRIPT_DIR/.." && pwd -P)"
PLUGIN_ROOT="$(cd "$TESTS_DIR/.." && pwd -P)"
DEFAULT_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd -P)"
ROOT="${FF_DOCS_REPO_ROOT:-$DEFAULT_ROOT}"

CHECK="$PLUGIN_ROOT/scripts/check-merge-freshness.sh"
RECORD="$PLUGIN_ROOT/scripts/record-gate-head.sh"
RUNNER="$TESTS_DIR/run-all.sh"
SKILL="$PLUGIN_ROOT/skills/close-issue/SKILL.md"
# 鮮度照合の分岐（終了コードごとの停止 / 報告文字列）と merge コマンドの生成は scripts/finish.sh
# precheck が実行し、根拠の散文は references/merge-gate.md に置く。針は規定が置かれた先へ張る。
# precheck 本体の実際の配置を検査する（入口に残る名前だけでは緑にしない）。
FINISH="$PLUGIN_ROOT/scripts/lib/finish-precheck.sh"
GATE_REF="$PLUGIN_ROOT/skills/close-issue/references/merge-gate.md"
WORKFLOW="$PLUGIN_ROOT/docs-template/05-operations/deployment/git-workflow.md"
DEPLOYMENT="$ROOT/docs/05-operations/DEPLOYMENT.md"

PASS=0
FAIL=0

ok() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

contains() { # <file> <needle> <label>
  if grep -qF -- "$2" "$1"; then ok "$3"; else bad "$3（不足: $2）"; fi
}

# 出力の照合はパイプを介さないシェル内マッチで行う（パイプ下流の grep -q* は
# SIGPIPE で結果が反転しうる。TESTING.md / run-all.sh case 10）。
out_has() { # <haystack> <needle> <label>
  case "$1" in
    *"$2"*) ok "$3" ;;
    *) bad "$3（不足: $2）" ;;
  esac
}

# ACTION= 行だけを抽出して別 checkout 経路の非混入を確認する（$OUT 全体を見ると
# 記録パスを含む REASON= の文字列［例: TMPDIR に --gate-record を含む場合］に誤反応する）。
action_lacks_other_checkout() { # <output> <label>
  local action_line
  action_line="$(printf '%s\n' "$1" | sed -n 's/^ACTION=//p')"
  if [[ -z "$action_line" ]]; then
    bad "$2（ACTION= 行がありません）"
    return
  fi
  case "$action_line" in
    *--gate-record*|*--record-from-other-checkout*) bad "$2（混入: ${action_line}）" ;;
    *) ok "$2" ;;
  esac
}

for _dep in git mktemp; do
  command -v "$_dep" >/dev/null 2>&1 || {
    echo "○ skip: ${_dep} が無いため鮮度ゲートの実測ができません"
    exit 0
  }
done

[[ -f "$CHECK" ]] || { echo "✗ 検査対象が見つかりません: $CHECK" >&2; exit 1; }
[[ -f "$RECORD" ]] || { echo "✗ 検査対象が見つかりません: $RECORD" >&2; exit 1; }

# mktemp の stderr は捨てない。read-only 以外の失敗（不正な TMPDIR・quota 超過）まで
# 「書き込み可能な環境で再実行」に誤帰属すると、壊れた環境が suite を exit 0 で
# 無効化し続ける（run-all/verify.sh case 15）。
if _mk_out="$(mktemp -d "${TMPDIR:-/tmp}/merge-freshness.XXXXXX" 2>&1)" && [ -d "$_mk_out" ]; then
  WORK="$_mk_out"
else
  echo "○ skip: 一時ディレクトリを作成できない環境のためスキップ"
  printf '  mktemp: %s\n' "$_mk_out"
  exit 0
fi
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

# git の呼び出しは利用者のグローバル設定（署名・テンプレート）から独立させる。
git_q() { git -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T "$@"; }

new_repo() { # <名前> → パスを stdout
  local dir="$WORK/$1"
  mkdir -p "$dir"
  git_q -C "$dir" init -q . >/dev/null 2>&1
  echo one > "$dir/a.txt"
  git_q -C "$dir" add a.txt >/dev/null 2>&1
  git_q -C "$dir" commit -qm "c1" >/dev/null 2>&1
  printf '%s\n' "$dir"
}

RC=0
OUT=""
ERR=""
# 注意: このファイルは `set -e` を使わない（冒頭は `set -uo pipefail`）。ヘルパーの中で
# `set -e` して戻すと、そこから先はスクリプト全体が errexit になり、grep の不一致
# ひとつで診断行に到達しないまま黙って落ちる。rc は `|| RC=$?` で受ける。
run_check() { # 引数はそのまま check へ渡す
  local errfile="$WORK/.stderr"
  RC=0
  OUT="$(bash "$CHECK" "$@" 2>"$errfile")" || RC=$?
  ERR="$(cat "$errfile")"
  rm -f "$errfile"
}

run_record() { # 引数はそのまま record へ渡す
  local errfile="$WORK/.stderr"
  RC=0
  OUT="$(bash "$RECORD" "$@" 2>"$errfile")" || RC=$?
  ERR="$(cat "$errfile")"
  rm -f "$errfile"
}

# =============================================================================
echo "== A. check-merge-freshness.sh の振る舞い =="
# =============================================================================

REPO="$(new_repo repo-a)"
cd "$REPO"
C1="$(git_q rev-parse HEAD)"
BRANCH_A="$(git_q symbolic-ref --short HEAD)"
bash "$RECORD" --gate "tests/run-all.sh" --mode full --result "passed=93" >/dev/null 2>&1

# --- 同一ブランチで一致（受け入れ条件: 何も報告せずマージへ進める） ---
run_check --remote-head "$C1"
[[ "$RC" -eq 0 ]] && ok "一致は exit 0" || bad "一致で exit ${RC}（期待 0）"
[[ -z "$OUT" ]] && ok "一致時の stdout が空（常時ノイズにしない）" || bad "一致時に stdout へ出力があります: ${OUT}"
[[ -z "$ERR" ]] && ok "一致時の stderr が空" || bad "一致時に stderr へ出力があります: ${ERR}"

# --- 不一致: 実測後に自分が push した（祖先関係） ---
echo two > b.txt
git_q add b.txt >/dev/null 2>&1
git_q commit -qm "c2" >/dev/null 2>&1
C2="$(git_q rev-parse HEAD)"
run_check --remote-head "$C2"
[[ "$RC" -eq 1 ]] && ok "不一致は exit 1（マージを止める）" || bad "不一致で exit ${RC}（期待 1）"
out_has "$OUT" "FRESHNESS=MISMATCH" "不一致の判定行を出す"
out_has "$OUT" "RELATION=ancestor" "実測対象が祖先なら ancestor と分類する"
out_has "$OUT" "MEASURED=${C1}" "実測対象の SHA を報告する"
out_has "$OUT" "REMOTE=${C2}" "リモート先端の SHA を報告する"
out_has "$OUT" "ACTION=" "次の一手を報告する"

# --- 不一致: 実測対象が未 push ---
bash "$RECORD" --gate g >/dev/null 2>&1
run_check --remote-head "$C1"
[[ "$RC" -eq 1 ]] && ok "未 push の実測も exit 1" || bad "未 push の実測で exit ${RC}（期待 1）"
out_has "$OUT" "RELATION=unpushed" "実測対象がリモートより先行なら unpushed と分類する"

# --- 不一致: 同一ブランチの実測対象とリモート先端が分岐した ---
# 別セッションの push を模擬するために other 上でリモート先端を作り、照合時には
# 記録時のブランチへ戻す。--measured で記録の読み取りを迂回しない。
git_q checkout -q -b other "$C1" >/dev/null 2>&1
echo three > c.txt
git_q add c.txt >/dev/null 2>&1
git_q commit -qm "c3" >/dev/null 2>&1
C3="$(git_q rev-parse HEAD)"
git_q checkout -q - >/dev/null 2>&1
run_check --remote-head "$C3"
[[ "$RC" -eq 1 ]] && ok "分岐した先端も exit 1" || bad "分岐した先端で exit ${RC}（期待 1）"
out_has "$OUT" "FRESHNESS=MISMATCH" "同一ブランチの分岐は MISMATCH のまま"
out_has "$OUT" "RELATION=divergent" "分岐は divergent と分類する（原因は 1 つに断定しない）"
out_has "$OUT" "force-push" "分岐時の指示が force-push を禁じている"

# --- 別ブランチの記録: コミット関係を競合 push と誤認しない ---
git_q checkout -q other >/dev/null 2>&1
run_check --remote-head "$C3" --fetch
[[ "$RC" -eq 2 ]] && ok "別ブランチの古い記録は exit 2（マージを止めない）" || bad "別ブランチの記録で exit ${RC}（期待 2）"
out_has "$OUT" "FRESHNESS=UNDETERMINED" "別ブランチの記録は UNDETERMINED"
CROSS_REASON="$(printf '%s\n' "$OUT" | sed -n 's/^REASON=//p')"
out_has "$CROSS_REASON" "別ブランチ" "REASON が別ブランチの記録であることを述べる"
out_has "$CROSS_REASON" "$BRANCH_A" "REASON が記録側のブランチ名を述べる"
CROSS_ACTION="$(printf '%s\n' "$OUT" | sed -n 's/^ACTION=//p')"
out_has "$OUT" "ACTION=別の checkout で既にゲートを回している場合は、再実行せずに先に finish.sh precheck <PR番号> --gate-record <記録のパス>" \
  "別ブランチの記録の案内が再実行より先に --gate-record で別 checkout の記録を渡す経路を名指しする"
out_has "$CROSS_ACTION" "--record <パス> --record-from-other-checkout" \
  "別ブランチの記録の案内が直接呼出しの別 checkout 経路を名指しする"
out_has "$CROSS_ACTION" "現在のブランチでゲートを再実行して記録を更新すること" \
  "復旧は相手の取り込みでなく現在のブランチでの再実測"
case "$OUT" in
  *RELATION=*) bad "別ブランチの記録にコミット関係の分類を付けています: ${OUT}" ;;
  *) ok "別ブランチの記録を divergent などへ分類しない" ;;
esac

# 明示した実測 SHA は記録を読まない既存契約を維持する。
run_check --remote-head "$C3" --measured "$C2"
[[ "$RC" -eq 1 ]] && ok "--measured 明示時は別ブランチの記録に影響されない" || bad "明示実測で exit ${RC}（期待 1）"
out_has "$OUT" "RELATION=divergent" "明示実測の分岐保護は維持される"
git_q checkout -q -b same-sha "$C2" >/dev/null 2>&1
run_check --remote-head "$C2"
[[ "$RC" -eq 2 ]] && ok "SHA が同じでも別ブランチの記録を一致へ昇格しない" || bad "別ブランチ・同一 SHA で exit ${RC}（期待 2）"

# detached checkout は名前付きブランチの不一致とは断定できない。
git_q checkout -q --detach "$C2" >/dev/null 2>&1
run_check --remote-head "$C3"
[[ "$RC" -eq 1 ]] && ok "detached checkout でも既存の分岐保護を維持する" || bad "detached checkout で exit ${RC}（期待 1）"
out_has "$OUT" "RELATION=divergent" "detached checkout を別ブランチ扱いしない"
git_q checkout -q "$BRANCH_A" >/dev/null 2>&1

# 古い/不明なブランチ情報も、別ブランチだと断定して不一致を格下げしない。
BRANCH_REC="$WORK/branch-record"
for _branch_value in '' HEAD '(unknown)'; do
  printf 'RECORD_VERSION=1\nSTATUS=pass\nCOMMIT=%s\nDIRTY=no\nBRANCH=%s\n' "$C2" "$_branch_value" > "$BRANCH_REC"
  run_check --remote-head "$C3" --record "$BRANCH_REC"
  [[ "$RC" -eq 1 ]] && ok "BRANCH=${_branch_value:-空} でも分岐保護を維持する" || bad "BRANCH=${_branch_value:-空} で exit ${RC}（期待 1）"
  out_has "$OUT" "RELATION=divergent" "BRANCH=${_branch_value:-空} を別ブランチと断定しない"
done
printf 'RECORD_VERSION=1\nSTATUS=pass\nCOMMIT=%s\nDIRTY=no\n' "$C2" > "$BRANCH_REC"
run_check --remote-head "$C3" --record "$BRANCH_REC"
[[ "$RC" -eq 1 ]] && ok "BRANCH 欠落でも分岐保護を維持する" || bad "BRANCH 欠落で exit ${RC}（期待 1）"
out_has "$OUT" "RELATION=divergent" "BRANCH 欠落を別ブランチと断定しない"

# --- 不一致: リモートのコミットが手元に無い ---
ABSENT="0123456789abcdef0123456789abcdef01234567"
run_check --remote-head "$ABSENT" --measured "$C2"
[[ "$RC" -eq 1 ]] && ok "手元に無い先端でも不一致は exit 1" || bad "未知の先端で exit ${RC}（期待 1）"
out_has "$OUT" "RELATION=unknown" "関係を判定できない場合は unknown と分類する"

# --- 一致していても汚れた木で測っていれば判定不能 ---
git_q checkout -q -- . >/dev/null 2>&1
echo dirty >> a.txt
bash "$RECORD" --gate g >/dev/null 2>&1
C_NOW="$(git_q rev-parse HEAD)"
run_check --remote-head "$C_NOW"
[[ "$RC" -eq 2 ]] && ok "汚れた木での実測は（SHA が一致しても）判定不能" || bad "汚れた実測で exit ${RC}（期待 2）"
out_has "$OUT" "FRESHNESS=UNDETERMINED" "判定不能の判定行を出す"
out_has "$OUT" "作業ツリーが汚れて" "判定不能の理由が汚れた木であることを述べる"
git_q checkout -q -- a.txt >/dev/null 2>&1

# --- 記録が無い / 壊れている ---
RECORD_FILE="$(bash "$RECORD" --print-path)"
rm -f "$RECORD_FILE"
run_check --remote-head "$C1"
[[ "$RC" -eq 2 ]] && ok "記録が無ければ判定不能（fail-open にしない）" || bad "記録なしで exit ${RC}（期待 2）"
NO_REC_ACTION="$(printf '%s\n' "$OUT" | sed -n 's/^ACTION=//p')"
out_has "$OUT" "ACTION=別の checkout で既にゲートを回している場合は、再実行せずに先に finish.sh precheck <PR番号> --gate-record <記録のパス>" \
  "記録が無い場合の案内が再実行より先に --gate-record で別 checkout の記録を渡す経路を名指しする"
out_has "$NO_REC_ACTION" "--record <パス> --record-from-other-checkout" \
  "記録が無い場合の案内が直接呼出しの別 checkout 経路を名指しする"
out_has "$NO_REC_ACTION" "実測対象を特定できないため、マージ前にゲートを再実行すること" \
  "記録が無い場合の指示に「実測対象を特定できないためマージ前の再実行」が含まれる"

BROKEN="$WORK/broken-record"
printf 'RECORD_VERSION=1\nCOMMIT=\nDIRTY=no\n' > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "記録のコミットが読めなければ判定不能" || bad "壊れた記録で exit ${RC}（期待 2）"
out_has "$OUT" "ACTION=実測対象を特定できないため、マージ前にゲートを再実行すること" "コミット欠落の案内は従来のまま"
action_lacks_other_checkout "$OUT" "コミット欠落の案内に別 checkout 経路を混ぜない"

printf 'RECORD_VERSION=9\nCOMMIT=%s\nDIRTY=no\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "未知の記録形式は判定不能（解釈できる形だけを信じる）" || bad "未知形式で exit ${RC}（期待 2）"
out_has "$OUT" "ACTION=実測対象を特定できないため、マージ前にゲートを再実行すること" "未知の記録形式の案内は従来のまま"
action_lacks_other_checkout "$OUT" "未知の記録形式の案内に別 checkout 経路を混ぜない"

printf 'RECORD_VERSION=1\nCOMMIT=zzzz\nDIRTY=no\n' > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "記録のコミットが SHA でなければ判定不能" || bad "非 SHA の記録で exit ${RC}（期待 2）"
action_lacks_other_checkout "$OUT" "非 SHA の記録の案内に別 checkout 経路を混ぜない"

# 汚れの判定は allowlist（`no` のみ通す）。「yes でなければ clean」だと、欠落・空・
# 未知の値を持つ壊れた記録が一致として通り、未実測のコミットが緑になる。
#
# fixture には **`STATUS=pass` を入れる**。照合は STATUS の allowlist を DIRTY より
# **前**に通すので、`STATUS=` を欠いた記録は DIRTY の値に関係なく STATUS の `*)` で
# exit 2 になり、3 件ともラベルとは別の理由で緑になる（`DIRTY` の `*)` を削除しても
# 検出しない空振り）。ラベルどおりの経路を測るために、手前の関門は通しておく。
printf 'RECORD_VERSION=1\nSTATUS=pass\nCOMMIT=%s\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "DIRTY 欠落の記録は判定不能（clean として通さない）" || bad "DIRTY 欠落で exit ${RC}（期待 2）"
out_has "$OUT" "作業ツリー状態を解釈できません" "DIRTY 欠落は DIRTY の allowlist で落ちる（STATUS の *) ではない）"
action_lacks_other_checkout "$OUT" "DIRTY 欠落の案内に別 checkout 経路を混ぜない"
printf 'RECORD_VERSION=1\nSTATUS=pass\nCOMMIT=%s\nDIRTY=\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "DIRTY 空値の記録は判定不能" || bad "DIRTY 空値で exit ${RC}（期待 2）"
out_has "$OUT" "作業ツリー状態を解釈できません" "DIRTY 空値は DIRTY の allowlist で落ちる"
printf 'RECORD_VERSION=1\nSTATUS=pass\nCOMMIT=%s\nDIRTY=unknown\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "DIRTY 未知値の記録は判定不能" || bad "DIRTY 未知値で exit ${RC}（期待 2）"
out_has "$OUT" "作業ツリー状態を解釈できません" "DIRTY 未知値は DIRTY の allowlist で落ちる"

# 実測対象が手元に無い SHA なら、リモート先端と同値でも通さない（自己申告だけで
# ゲートを抜けられないようにする）。
run_check --remote-head "$ABSENT" --measured "$ABSENT"
[[ "$RC" -eq 2 ]] && ok "手元に無いコミットの自己申告は判定不能（同値でも通さない）" || bad "不在 SHA の自己申告で exit ${RC}（期待 2）"
# 実在確認は**一致経路の内側**にある。比較より前に置くと、不一致（= 止めるべき状態）
# まで「手元に無いから判定不能」へ格下げされ、証拠がより弱いケースがより弱い判定を
# 返す逆転が起きる。
run_check --remote-head "$C1" --measured "$ABSENT"
[[ "$RC" -eq 1 ]] && ok "不一致は実測対象が手元に無くても止める（判定不能へ格下げしない）" || bad "不一致 + 不在実測で exit ${RC}（期待 1）"

# 高速モードの記録でも一致は exit 0。全件実行が要るのは定期実行点（公開同期の gate 段は毎回全件）で
# あって、マージのたびではない（ADR-039 / ADR-086）。**意図的な非ブロック**なので契約として固定する。
bash "$RECORD" --gate "tests/run-all.sh" --mode fast --result "passed=71" --record "$WORK/fast-record" >/dev/null 2>&1
FAST_COMMIT="$(sed -n 's/^COMMIT=//p' "$WORK/fast-record" | head -n 1)"
run_check --remote-head "$FAST_COMMIT" --record "$WORK/fast-record"
[[ "$RC" -eq 0 ]] && ok "高速モードの記録でも一致は exit 0（モードは合否に混ぜない）" || bad "高速モードの記録で exit ${RC}（期待 0）"

# 一致時の無出力を崩さずに、報告へ実測の素性（ゲート名・モード）を回す入口。
run_check --print-record --record "$WORK/fast-record"
[[ "$RC" -eq 0 ]] && ok "--print-record は記録を読み出せる" || bad "--print-record で exit ${RC}（期待 0）"
out_has "$OUT" "MODE=fast" "--print-record が実測モードを出す（報告が全件実行を騙らないための材料）"
out_has "$OUT" "GATE=tests/run-all.sh" "--print-record が何を実測したかを出す"
run_check --print-record --record "$WORK/ff-review--gate-record/does-not-exist"
[[ "$RC" -eq 2 ]] && ok "記録が無ければ --print-record も判定不能" || bad "記録なしの --print-record で exit ${RC}（期待 2）"
out_has "$OUT" "ACTION=実測対象を特定できないため、マージ前にゲートを再実行すること" "--print-record 記録なしの案内は従来のまま"
action_lacks_other_checkout "$OUT" "--print-record 記録なしの案内に別 checkout 経路を混ぜない（パス名に --gate-record を含んでも誤検出しない）"

# --- 部分実行の記録（STATUS=partial）: 一致しても全件緑へ昇格しない ---
# 名指しした suite だけを回した記録は「pass 相当だが部分的」として受け、リモート先端と
# 一致していても判定不能（exit 2）へ倒す。マージは止めない（Issue #892）。
PART_REC="$WORK/partial-record"
bash "$RECORD" --gate "tests/run-all.sh" --status partial --mode explicit \
  --suites "changelog-public-tags changelog-contract" \
  --result "passed=2 failed=0 skipped=0 not-run=0" --record "$PART_REC" >/dev/null 2>&1
PART_COMMIT="$(sed -n 's/^COMMIT=//p' "$PART_REC" | head -n 1)"
PART_AT="$(sed -n 's/^RECORDED_AT=//p' "$PART_REC" | head -n 1)"
run_check --remote-head "$PART_COMMIT" --record "$PART_REC"
[[ "$RC" -eq 2 ]] && ok "部分実行の記録は一致していても判定不能（全件緑へ昇格しない）" \
  || bad "部分記録 × 一致で exit ${RC}（期待 2）"
out_has "$OUT" "FRESHNESS=UNDETERMINED" "部分実行も判定行は UNDETERMINED"
# REASON は「何を検証したのか」を名指しする。赤で止まるゲートを毎回同じ黄色い警告へ
# 替えただけでは、そのうち常時黄色いゲートとして読まれなくなる（#163 の劣化経路）。
out_has "$OUT" "changelog-public-tags changelog-contract" "REASON が何を検証したのか（SUITES の中身）を名指しする"
out_has "$OUT" "tests/run-all.sh" "REASON がどのゲートの記録かを述べる"
out_has "$OUT" "explicit" "REASON が記録のモードを報告材料として載せる（判定には使わない）"
out_has "$OUT" "$PART_AT" "REASON が実測時刻を載せる"
out_has "$OUT" "このままマージしてよい" "ACTION が「その範囲で足りるならマージしてよい」と述べる"
out_has "$OUT" "ゲートの既定一覧を回して記録を更新すること" "ACTION が足りない場合の次の一手を述べる"

# 部分性の判定は**コミット比較の後**にある。前へ移すと「部分記録 × 分岐した先端」
# （= 止めるべき状態）まで判定不能へ格下げされ、証拠がより強いケースがより弱い判定を
# 返す逆転が起きる（実在確認を一致経路の内側に置いているのと同じ理由）。
run_check --remote-head "$C3" --record "$PART_REC"
[[ "$RC" -eq 1 ]] && ok "部分記録でも先端がずれていれば exit 1 で止まる（部分性の判定は比較の後）" \
  || bad "部分記録 × 不一致で exit ${RC}（期待 1）"
out_has "$OUT" "FRESHNESS=MISMATCH" "部分記録 × 不一致は MISMATCH のまま（判定不能へ格下げしない）"
out_has "$OUT" "RELATION=divergent" "部分記録でも関係の分類は行われる"

run_check --print-record --record "$PART_REC"
out_has "$OUT" "STATUS=partial" "--print-record が部分実行であることを出す"
out_has "$OUT" "SUITES=changelog-public-tags changelog-contract" "--print-record が通った suite 一覧を出す"

# 部分性の判定は **STATUS だけ**で行う（赤の回し直しの印だけは別。下の専用の節）。MODE は
# allowlist を持たない自由文字列なので、判定に混ぜると「未知の MODE は全件扱い」という
# fail-open が入口として残る。加えて
# 記録器（checkout）と照合器（インストール済みプラグイン）の版が食い違うのが常態で、
# `STATUS=pass` のまま新キーで部分性を表すと旧照合器がその行を読み飛ばして昇格させる。
# 「MODE で判定すれば単純」と後から畳まれないよう、両方向を実測で固定する。
printf 'RECORD_VERSION=1\nSTATUS=partial\nCOMMIT=%s\nDIRTY=no\nGATE=g\nMODE=full\nSUITES=alpha\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "MODE=full でも STATUS=partial なら判定不能（判定は STATUS だけを見る）" \
  || bad "STATUS=partial + MODE=full で exit ${RC}（期待 2）"
out_has "$OUT" "記録は部分実行です" "STATUS=partial の理由が部分実行であることを述べる（MODE で分岐していない）"
case "$OUT" in
  *導入先の判定で差分を覆っている*) bad "印の無い部分記録を被覆と読んだ" ;;
  *) ok "印の無い部分記録は被覆と読まない" ;;
esac
printf 'RECORD_VERSION=1\nSTATUS=pass\nCOMMIT=%s\nDIRTY=no\nGATE=g\nMODE=explicit\nSUITES=alpha\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 0 ]] && ok "MODE=explicit でも STATUS=pass なら一致（MODE を合否に混ぜない既存契約の維持）" \
  || bad "STATUS=pass + MODE=explicit で exit ${RC}（期待 0）"

# STATUS の allowlist は緩めない。partial を足したことで未知値まで通るようになると、
# 「知らない版の記録は判定不能」という構造的な昇格不能性が崩れる。
printf 'RECORD_VERSION=1\nSTATUS=bogus\nCOMMIT=%s\nDIRTY=no\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "未知の STATUS は判定不能（allowlist を緩めない）" || bad "未知 STATUS で exit ${RC}（期待 2）"
out_has "$OUT" "記録のゲート結果を解釈できません" "未知の STATUS はその旨を理由に述べる"
action_lacks_other_checkout "$OUT" "未知の STATUS の案内に別 checkout 経路を混ぜない"

# --- 赤の検査だけを回し直して、全部の合格がそろった記録（RERUN_SUITES。Issue `#3394`） ---
# 一致にするのは MODE が fast / full の回だけ。それ以外の条件は pass の記録と同じものを通す。
rerun_rec() { # <MODE> <DIRTY> <COMMIT> <RERUN_SUITES>
  printf 'RECORD_VERSION=1\nSTATUS=partial\nCOMMIT=%s\nDIRTY=%s\nGATE=g\nMODE=%s\nSUITES=alpha beta\nRERUN_SUITES=%s\n' \
    "$3" "$2" "$1" "$4" > "$BROKEN"
}
for _mode in fast full; do
  rerun_rec "$_mode" no "$C1" beta
  run_check --remote-head "$C1" --record "$BROKEN"
  [[ "$RC" -eq 0 && -z "${OUT}${ERR}" ]] && ok "赤の回し直しで合格がそろった記録（MODE=${_mode}）は、無出力の一致" \
    || bad "回し直しの印 × MODE=${_mode} で exit ${RC}（期待 0・無出力）: ${OUT}${ERR}"
done
run_check --print-record --record "$BROKEN"
out_has "$OUT" "RERUN_SUITES=beta" "--print-record が回し直した suite 名を出す"
# <期待する終了コード> <先端> <MODE> <DIRTY> <COMMIT> <RERUN_SUITES> <検査名>
while IFS='|' read -r _want _head _mode _dirty _commit _suites _label; do
  rerun_rec "$_mode" "$_dirty" "$_commit" "$_suites"
  run_check --remote-head "$_head" --record "$BROKEN"
  [[ "$RC" -eq "$_want" ]] && ok "回し直しの印があっても、${_label}は一致にしない（exit ${_want}）" \
    || bad "回し直しの印 × ${_label}で exit ${RC}（期待 ${_want}）"
done <<CASES
2|$C1|changed|no|$C1|beta|変更ベースの回
2|$C1|explicit|no|$C1|beta|名指しの回
2|$C1||no|$C1|beta|MODE が空の回
2|$C1|bogus|no|$C1|beta|MODE が未知の回
2|$C1|full|yes|$C1|beta|変更の残った作業ツリーの回
2|$C1|full|no|$C1||回し直した名前が空の回
1|$C3|full|no|$C1|beta|先端が違う回
CASES
# 旧版の照合器は、この印を知らないので部分実行のまま扱う。マーカーの範囲を抜いた複製で確かめる
# （導入前の版の実物でも、合格・赤のどちらの記録も exit 2 になることを 1 回確かめてある）。
OLD_CHECK_DIR="$WORK/old-checker"
mkdir -p "$OLD_CHECK_DIR/lib"
LC_ALL=C awk '
  /^  # >>> ff-rerun-red-complete/ { skip = 1; cut++ }
  !skip { print }
  /^  # <<< ff-rerun-red-complete/ { skip = 0 }
  END { exit (cut == 1 && !skip) ? 0 : 1 }
' "$CHECK" > "$OLD_CHECK_DIR/check.sh" || bad "照合器から回し直しの判定の範囲を抜けない（マーカーの変更時はこの検査を追随させる）"
rerun_rec full no "$C1" beta
_old_rc=0
_old_out="$(bash "$OLD_CHECK_DIR/check.sh" --remote-head "$C1" --record "$BROKEN" 2>/dev/null)" || _old_rc=$?
[[ "$_old_rc" -eq 2 ]] && ok "印を知らない照合器は、分けて回した合格を全件の合格と判定しない" \
  || bad "印を知らない照合器が exit ${_old_rc}（期待 2）"
out_has "$_old_out" "記録は部分実行です" "印を知らない照合器の理由は部分実行"

# --- 差分を覆う印と、環境起因の未確認。どちらも全件緑（exit 0）へ昇格しない ---
if [[ "$C1" == "$C3" ]]; then
  bad "fixture: base の不一致に使う SHA が同じ（以降の印の検査は何も測っていない）"
fi
COVER_REC="$WORK/cover-record"
run_record --gate "tests/run-all.sh" --status partial --suites alpha --covers-diff "$C1" --record "$COVER_REC"
[[ "$RC" -eq 0 ]] && ok "--covers-diff 付きの partial は記録できる" || bad "--covers-diff 付き partial で exit ${RC}（期待 0）"
contains "$COVER_REC" "COVERS_DIFF=${C1}" "COVERS_DIFF に渡した base を残す"
COVER_COMMIT="$(sed -n 's/^COMMIT=//p' "$COVER_REC" | head -n 1)"
run_check --remote-head "$COVER_COMMIT" --base "$C1" --record "$COVER_REC"
[[ "$RC" -eq 2 ]] && ok "印が base と一致しても exit 2（全件緑へ昇格しない）" || bad "被覆の印で exit ${RC}（期待 2）"
out_has "$OUT" "DIFF_COVERED=yes" "印が base と一致すると DIFF_COVERED=yes を出す"
out_has "$OUT" "記録は部分実行です" "被覆の印があっても理由は部分実行のまま"
out_has "$OUT" "導入先の判定で差分を覆っている" "一致した印は理由に導入先の判定を名指しする"
run_check --remote-head "$COVER_COMMIT" --record "$COVER_REC"
[[ "$RC" -eq 2 ]] && ok "--base を渡さない回は従来どおり exit 2" || bad "--base なしの印付き部分記録で exit ${RC}（期待 2）"
case "$OUT" in
  *導入先の判定で差分を覆っている*|*DIFF_COVERED=yes*) bad "--base を渡さないのに被覆と読んだ: ${OUT}" ;;
  *) ok "--base を渡さない回は印を被覆と扱わない" ;;
esac
out_has "$OUT" "記録は部分実行です" "--base が無い部分記録の理由は従来の文言"
run_check --remote-head "$COVER_COMMIT" --base "$C3" --record "$COVER_REC"
[[ "$RC" -eq 2 ]] && ok "base が違う部分記録は exit 2" || bad "base 不一致の部分記録で exit ${RC}（期待 2）"
case "$OUT" in
  *導入先の判定で差分を覆っている*|*DIFF_COVERED=yes*) bad "base が違うのに被覆と読んだ: ${OUT}" ;;
  *) ok "base が違う部分記録は被覆と読まない" ;;
esac
if [[ "$COVER_COMMIT" == "$C3" ]]; then
  bad "fixture: head の不一致に使う SHA が記録の COMMIT と同じ"
else
  run_check --remote-head "$C3" --base "$C1" --record "$COVER_REC"
  [[ "$RC" -eq 1 ]] && ok "印が一致しても head が違えば exit 1 で止まる" || bad "被覆の印 × head 不一致で exit ${RC}（期待 1）"
  out_has "$OUT" "FRESHNESS=MISMATCH" "被覆の印は不一致を判定不能へ格下げしない"
fi
# 印の一致は汚れ・別ブランチより後にある。前へ移すと、実測していない木が被覆になる。
printf '%s\n' "$(sed 's/^DIRTY=no$/DIRTY=yes/' "$COVER_REC")" > "$WORK/cover-dirty"
run_check --remote-head "$COVER_COMMIT" --base "$C1" --record "$WORK/cover-dirty"
[[ "$RC" -eq 2 ]] && ok "汚れた木の印付き部分記録は exit 2" || bad "汚れた木 × 印で exit ${RC}（期待 2）"
out_has "$OUT" "作業ツリーが汚れて" "汚れた木の印付き部分記録は汚れを理由にする"
case "$OUT" in
  *DIFF_COVERED=yes*|*導入先の判定で差分を覆っている*) bad "汚れた木の印付き部分記録を被覆と読んだ: ${OUT}" ;;
  *) ok "汚れた木の印付き部分記録は被覆と読まない" ;;
esac
_cover_branch="$(git_q symbolic-ref --quiet --short HEAD)"
printf '%s\n' "$(sed 's/^BRANCH=.*/BRANCH=wt-elsewhere/' "$COVER_REC")" > "$WORK/cover-other"
if [[ "${_cover_branch}" == "wt-elsewhere" ]]; then
  bad "fixture: 現在のブランチが wt-elsewhere では別ブランチの印を測れていない"
else
  run_check --remote-head "$COVER_COMMIT" --base "$C1" --record "$WORK/cover-other"
  [[ "$RC" -eq 2 ]] && ok "別ブランチの印付き部分記録は exit 2" || bad "別ブランチ × 印で exit ${RC}（期待 2）"
  out_has "$OUT" "記録は別ブランチのものです" "別ブランチの印付き部分記録は別ブランチを理由にする"
  case "$OUT" in
    *DIFF_COVERED=yes*|*導入先の判定で差分を覆っている*) bad "別ブランチの印付き部分記録を被覆と読んだ: ${OUT}" ;;
    *) ok "別ブランチの印付き部分記録は被覆と読まない" ;;
  esac
fi
run_check --remote-head "$C1" --base "deadbeef"
[[ "$RC" -eq 3 ]] && ok "短縮の --base は検査不成立" || bad "短縮 --base で exit ${RC}（期待 3）"

UNV_REC="$WORK/unverified-record"
run_record --gate g --status unverified --unverified-steps "test:review-cli-config" --record "$UNV_REC"
[[ "$RC" -eq 0 ]] && ok "--status unverified はステップ名があれば記録できる" || bad "unverified で exit ${RC}（期待 0）"
contains "$UNV_REC" "STATUS=unverified" "未確認は STATUS=unverified として記録される"
contains "$UNV_REC" "UNVERIFIED_STEPS=test:review-cli-config" "ステップ名のコロンを残す"
UNV_COMMIT="$(sed -n 's/^COMMIT=//p' "$UNV_REC" | head -n 1)"
run_check --remote-head "$UNV_COMMIT" --record "$UNV_REC"
[[ "$RC" -eq 2 ]] && ok "未確認の記録は head が一致しても exit 2（全件緑へ昇格しない）" || bad "未確認 × 一致で exit ${RC}（期待 2）"
out_has "$OUT" "環境起因で未確認: test:review-cli-config" "一致した未確認はステップ名を名指しする"
out_has "$OUT" "環境を直す（例: toolkit の更新）か、未確認のステップを PR 本文に記録して判断する" "未確認の次の一手は環境を直すか本文に記録して判断する"
case "${OUT}${ERR}" in
  *再実行*|*部分実行*|*汚れていました*|*記録がありません*) bad "未確認の案内に再実行・部分実行・汚れ・記録なしが混ざった: ${OUT}${ERR}" ;;
  *) ok "未確認の案内は再実行を述べない" ;;
esac
if [[ "$UNV_COMMIT" == "$C3" ]]; then
  bad "fixture: 未確認の不一致に使う SHA が記録の COMMIT と同じ"
else
  run_check --remote-head "$C3" --record "$UNV_REC"
  [[ "$RC" -eq 1 ]] && ok "未確認の記録でも head が違えば exit 1（判定不能へ格下げしない）" || bad "未確認 × 不一致で exit ${RC}（期待 1）"
  out_has "$OUT" "FRESHNESS=MISMATCH" "未確認 × 不一致は MISMATCH"
fi
printf 'RECORD_VERSION=1\nSTATUS=unverified\nCOMMIT=%s\nDIRTY=no\nGATE=g\n' "$C1" > "$BROKEN"
run_check --remote-head "$C1" --record "$BROKEN"
[[ "$RC" -eq 2 ]] && ok "ステップ名の行が無い未確認記録も exit 2（pass へ昇格しない）" || bad "ステップ名なしの unverified で exit ${RC}（期待 2）"
out_has "$OUT" "環境起因で未確認: （ステップ名の記録なし）" "ステップ名が無い未確認はその旨を名指しする"
printf '%s\n' "$(sed 's/^DIRTY=no$/DIRTY=yes/' "$UNV_REC")" > "$WORK/unv-dirty"
run_check --remote-head "$UNV_COMMIT" --record "$WORK/unv-dirty"
[[ "$RC" -eq 2 ]] && ok "汚れた木の未確認記録は exit 2" || bad "汚れた木 × 未確認で exit ${RC}（期待 2）"
out_has "$OUT" "作業ツリーが汚れて" "汚れた木の未確認記録は汚れを理由にする"
case "$OUT" in
  *環境起因で未確認*) bad "汚れた木の未確認を環境起因と読んだ: ${OUT}" ;;
  *) ok "汚れた木の未確認は環境起因の案内に進まない" ;;
esac
printf '%s\n' "$(sed 's/^BRANCH=.*/BRANCH=wt-elsewhere/' "$UNV_REC")" > "$WORK/unv-other"
if [[ "$(git_q symbolic-ref --quiet --short HEAD)" == "wt-elsewhere" ]]; then
  bad "fixture: 現在のブランチが wt-elsewhere では別ブランチの未確認を測れていない"
else
  run_check --remote-head "$UNV_COMMIT" --record "$WORK/unv-other"
  [[ "$RC" -eq 2 ]] && ok "別ブランチの未確認記録は exit 2" || bad "別ブランチ × 未確認で exit ${RC}（期待 2）"
  out_has "$OUT" "記録は別ブランチのものです" "別ブランチの未確認記録は別ブランチを理由にする"
  case "$OUT" in
    *環境起因で未確認*) bad "別ブランチの未確認を環境起因と読んだ: ${OUT}" ;;
    *) ok "別ブランチの未確認は環境起因の案内に進まない" ;;
  esac
fi

# --- --measured は記録より優先される（記録が無くても照合できる） ---
run_check --remote-head "$C1" --measured "$C1" --record "$WORK/does-not-exist"
[[ "$RC" -eq 0 ]] && ok "--measured を明示すれば記録が無くても照合できる" || bad "--measured 明示で exit ${RC}（期待 0）"

# --- 本番の呼び出し形（--fetch / --remote）を実際に通す ---
# SKILL もワークフロー文書も実運用は `--remote-head <SHA> --fetch` である。この形が
# 引数解析で落ちれば実運用の全呼び出しが exit 3 になるのに、通さなければ suite は緑。
run_check --remote-head "$ABSENT" --measured "$C2" --fetch --remote no-such-remote
[[ "$RC" -eq 1 ]] && ok "--fetch / --remote を付けても不一致は exit 1 のまま" || bad "--fetch 付きで exit ${RC}（期待 1）"
out_has "$OUT" "RELATION=unknown" "fetch できなくても分類は unknown へ倒れる"
[[ -z "$ERR" ]] && ok "fetch の失敗を stderr へ漏らさない" || bad "fetch の失敗が stderr へ漏れています: ${ERR}"
out_has "$OUT" "fetch が通る状態にしてから" "fetch が失敗した回に同じ fetch を勧め直さない"

# --- 検査不成立（使い方の誤り） ---
run_check
[[ "$RC" -eq 3 ]] && ok "--remote-head 不在は検査不成立（exit 3）" || bad "引数なしで exit ${RC}（期待 3）"
out_has "$OUT" "FRESHNESS=ERROR" "検査不成立の判定行を出す"
run_check --remote-head "deadbeef"
[[ "$RC" -eq 3 ]] && ok "短縮 SHA は受け取らない（曖昧な比較をしない）" || bad "短縮 SHA で exit ${RC}（期待 3）"
run_check --remote-head "$C1" --measured "not-a-sha"
[[ "$RC" -eq 3 ]] && ok "--measured の形式不正も検査不成立" || bad "不正 --measured で exit ${RC}（期待 3）"
run_check --bogus-flag
[[ "$RC" -eq 3 ]] && ok "不明な引数は検査不成立" || bad "不明引数で exit ${RC}（期待 3）"
run_check --remote-head
[[ "$RC" -eq 3 ]] && ok "値の無いオプションは検査不成立" || bad "値なしオプションで exit ${RC}（期待 3）"

# --- 別 checkout の記録（--record-from-other-checkout）---
# Windows の作業機では全件ゲートを WSL の clone で回すので、記録はその clone の git dir に
# 書かれる。clone 側は別名のブランチ / worktree のことがあり、ブランチ名は実測対象の同一性と
# 無関係になる。明示した記録に限って **ブランチ照合だけ**を外し、照合の鍵を
# 「COMMIT == リモート先端・STATUS=pass・DIRTY=no・手元に実在」へ寄せる。
# 既定パス / FF_GATE_RECORD_FILE / 宣言なしの --record は従来どおりブランチ照合を掛ける。
REPO_X="$(new_repo repo-x)"
OTHER_CO="$WORK/repo-x-other"
git_q clone -q "$REPO_X" "$OTHER_CO" >/dev/null 2>&1
git_q -C "$OTHER_CO" checkout -q -b wt-other >/dev/null 2>&1
( cd "$OTHER_CO" && bash "$RECORD" --gate "tests/run-all.sh" --mode full --result "passed=9" >/dev/null 2>&1 )
OTHER_REC="$(git_q -C "$OTHER_CO" rev-parse --absolute-git-dir)/ff-dev-toolkit/gate-record"
cd "$REPO_X"
CX="$(git_q rev-parse HEAD)"
BRANCH_X="$(git_q symbolic-ref --short HEAD)"
if [[ -f "$OTHER_REC" ]] && grep -qxF "BRANCH=wt-other" "$OTHER_REC" && grep -qxF "COMMIT=${CX}" "$OTHER_REC" \
  && [[ "$BRANCH_X" != "wt-other" ]]; then
  ok "fixture: 別 checkout（別名のブランチ）で clean な pass の記録を書けた"
else
  bad "fixture: 別 checkout の記録を作れていない（以下の検査は何も測っていない）: ${OTHER_REC}"
fi

run_check --remote-head "$CX" --record "$OTHER_REC" --record-from-other-checkout
[[ "$RC" -eq 0 ]] && ok "別 checkout の記録: 別名のブランチでも COMMIT==先端・pass・clean なら一致（exit 0）" \
  || bad "別 checkout の一致で exit ${RC}（期待 0）: ${OUT}"
[[ -z "$OUT" && -z "$ERR" ]] && ok "別 checkout の記録の一致も無出力（exit 0 の契約を崩さない）" \
  || bad "別 checkout の一致で出力があります: ${OUT}${ERR}"

# 宣言なしでは従来どおり（ブランチ照合を外すのは明示した記録だけ）
run_check --remote-head "$CX" --record "$OTHER_REC"
[[ "$RC" -eq 2 ]] && ok "宣言なしの --record は従来どおり別ブランチで判定不能" || bad "宣言なしの --record で exit ${RC}（期待 2）"
out_has "$OUT" "記録は別ブランチのものです（記録: wt-other" "宣言なしの --record の理由が別ブランチの記録"
RC=0; OUT="$(FF_GATE_RECORD_FILE="$OTHER_REC" bash "$CHECK" --remote-head "$CX" 2>/dev/null)" || RC=$?
[[ "$RC" -eq 2 ]] && ok "FF_GATE_RECORD_FILE 経由の同じ記録は従来どおり別ブランチで判定不能" \
  || bad "FF_GATE_RECORD_FILE 経由で exit ${RC}（期待 2）"
out_has "$OUT" "記録は別ブランチのものです" "FF_GATE_RECORD_FILE 経由の理由が別ブランチの記録"
X_DEFAULT_REC="$(bash "$RECORD" --print-path)"
mkdir -p "$(dirname "$X_DEFAULT_REC")"
cp "$OTHER_REC" "$X_DEFAULT_REC"
run_check --remote-head "$CX"
[[ "$RC" -eq 2 ]] && ok "既定パスへ写した同じ記録は従来どおり別ブランチで判定不能" || bad "既定パスの写しで exit ${RC}（期待 2）"
out_has "$OUT" "記録は別ブランチのものです" "既定パスの写しの理由が別ブランチの記録"
RC=0; OUT="$(FF_GATE_RECORD_FILE="$OTHER_REC" bash "$CHECK" --remote-head "$CX" --record-from-other-checkout 2>/dev/null)" || RC=$?
[[ "$RC" -eq 3 ]] && ok "--record を伴わない宣言は検査不成立（環境変数・既定パスの記録をブランチ照合から外さない）" \
  || bad "--record なしの宣言で exit ${RC}（期待 3）"
rm -f "$X_DEFAULT_REC"

# COMMIT が先端と食い違えば従来の不一致経路（このモードを理由に判定不能へ緩めない）
git_q commit -q --allow-empty -m cx2 >/dev/null 2>&1
CX2="$(git_q rev-parse HEAD)"
run_check --remote-head "$CX2" --record "$OTHER_REC" --record-from-other-checkout
[[ "$RC" -eq 1 ]] && ok "別 checkout の記録でも COMMIT が先端と食い違えば exit 1 で止める" \
  || bad "別 checkout の不一致で exit ${RC}（期待 1）: ${OUT}"
out_has "$OUT" "FRESHNESS=MISMATCH" "別 checkout の不一致は MISMATCH"
out_has "$OUT" "RELATION=ancestor" "別 checkout の不一致にも関係の分類を付ける"
out_has "$OUT" "別 checkout の記録: ${OTHER_REC}" "不一致の REASON が別 checkout の記録とそのパスを名指しする"
run_check --remote-head "$ABSENT" --record "$OTHER_REC" --record-from-other-checkout
[[ "$RC" -eq 1 ]] && ok "手元に無い先端との食い違いも exit 1（判定不能へ格下げしない）" \
  || bad "別 checkout × 未知の先端で exit ${RC}（期待 1）"

# 汚れた木・部分実行・失敗・解釈不能は従来どおり判定不能
OTHER_HAND="$WORK/other-checkout-hand/gate-record"
mkdir -p "$(dirname "$OTHER_HAND")"
other_rec() { # <STATUS> <DIRTY> [COMMIT]
  printf 'RECORD_VERSION=1\nSTATUS=%s\nCOMMIT=%s\nBRANCH=wt-other\nDIRTY=%s\nGATE=tests/run-all.sh\nMODE=full\nSUITES=alpha\n' \
    "$1" "${3:-$CX}" "$2" > "$OTHER_HAND"
}
other_rec pass no
run_check --remote-head "$CX" --record "$OTHER_HAND" --record-from-other-checkout
[[ "$RC" -eq 0 ]] && ok "別 checkout の手書き記録（pass / clean / 実在）は一致" || bad "手書きの一致で exit ${RC}（期待 0）: ${OUT}"
other_rec pass yes
run_check --remote-head "$CX" --record "$OTHER_HAND" --record-from-other-checkout
[[ "$RC" -eq 2 ]] && ok "別 checkout の記録でも DIRTY=yes は判定不能" || bad "別 checkout × DIRTY=yes で exit ${RC}（期待 2）"
out_has "$OUT" "作業ツリーが汚れて" "DIRTY=yes の理由が汚れた木"
out_has "$OUT" "別 checkout の記録: ${OTHER_HAND}" "判定不能の REASON が別 checkout の記録とそのパスを名指しする"
other_rec partial no
run_check --remote-head "$CX" --record "$OTHER_HAND" --record-from-other-checkout
[[ "$RC" -eq 2 ]] && ok "別 checkout の記録でも STATUS=partial は判定不能" || bad "別 checkout × partial で exit ${RC}（期待 2）"
out_has "$OUT" "記録は部分実行です" "partial の理由が部分実行"
# finish.sh clean-gate で赤になり、残した worktree で回し直した回はこの経路で照合する（Issue `#3394`）
printf 'RERUN_SUITES=alpha\n' >> "$OTHER_HAND"
run_check --remote-head "$CX" --record "$OTHER_HAND" --record-from-other-checkout
[[ "$RC" -eq 0 && -z "${OUT}${ERR}" ]] && ok "別 checkout の記録でも、赤の回し直しで合格がそろった記録は一致" \
  || bad "別 checkout × 回し直しの印で exit ${RC}（期待 0・無出力）: ${OUT}${ERR}"
other_rec fail no
run_check --remote-head "$CX" --record "$OTHER_HAND" --record-from-other-checkout
[[ "$RC" -eq 2 ]] && ok "別 checkout の記録でも STATUS=fail は判定不能" || bad "別 checkout × fail で exit ${RC}（期待 2）"
out_has "$OUT" "直近のゲートが失敗しています" "fail の理由がゲートの失敗"
other_rec bogus no
run_check --remote-head "$CX" --record "$OTHER_HAND" --record-from-other-checkout
[[ "$RC" -eq 2 ]] && ok "別 checkout の記録でも未知の STATUS は判定不能" || bad "別 checkout × 未知 STATUS で exit ${RC}（期待 2）"
other_rec pass no "$ABSENT"
run_check --remote-head "$ABSENT" --record "$OTHER_HAND" --record-from-other-checkout
[[ "$RC" -eq 2 ]] && ok "別 checkout の記録でも手元に無いコミットは一致へ昇格しない" || bad "別 checkout × 不在コミットで exit ${RC}（期待 2）"
out_has "$OUT" "実測対象のコミットが手元にありません" "不在コミットの理由が手元に無いこと"

# 存在しない・ファイルでないパスは名指しで検査不成立（既定の記録へ黙って戻さない）。
# 既定パスには先端と一致する clean な記録を置いておく — 黙って戻れば exit 0 になる針。
bash "$RECORD" --gate g >/dev/null 2>&1
run_check --remote-head "$CX2"
[[ "$RC" -eq 0 ]] && ok "fixture: 既定パスに先端と一致する記録がある（戻れば緑になる状態）" || bad "fixture: 既定パスの記録が一致しない（exit ${RC}）"
run_check --remote-head "$CX2" --record "$WORK/no-such-dir/gate-record" --record-from-other-checkout
[[ "$RC" -eq 3 ]] && ok "別 checkout の記録が存在しなければ検査不成立（exit 3。既定の記録へ戻さない）" || bad "存在しない別 checkout の記録で exit ${RC}（期待 3）"
out_has "$OUT" "$WORK/no-such-dir/gate-record" "存在しない記録のパスを名指しする"
run_check --remote-head "$CX2" --record "$WORK" --record-from-other-checkout
[[ "$RC" -eq 3 ]] && ok "別 checkout の記録がディレクトリなら検査不成立（exit 3）" || bad "ディレクトリを渡して exit ${RC}（期待 3）"
rm -f "$X_DEFAULT_REC"
run_check --remote-head "$CX" --measured "$CX" --record "$OTHER_REC" --record-from-other-checkout
[[ "$RC" -eq 3 ]] && ok "--measured と別 checkout の宣言の併用は検査不成立（自己申告は記録を読まない）" \
  || bad "--measured と宣言の併用で exit ${RC}（期待 3）"
# --print-record は照合しないので宣言が効かない。黙って捨てて rc 0 で読み出すと、宣言が
# 効いたと読み違えた呼び出し側がそのまま進む。
run_check --print-record --record "$OTHER_REC" --record-from-other-checkout
[[ "$RC" -eq 3 ]] && ok "--print-record と別 checkout の宣言の併用は検査不成立（宣言を黙って捨てない）" \
  || bad "--print-record と宣言の併用で exit ${RC}（期待 3）: ${OUT}"
out_has "$OUT" "--print-record と --record-from-other-checkout は併用できません" "併用の拒否理由を述べる"

# リポジトリの外では、記録のコミットが手元に実在するかを確かめられない。ブランチ照合を
# 外した代わりの鍵なので、確かめられないまま一致にしない（宣言なしの経路はリポジトリ外で
# 実在確認を省くが、宣言ありでは省かない）。親の git を拾わないよう探索の天井を張る。
OUTSIDE_DIR="$WORK/not-a-repo"
mkdir -p "$OUTSIDE_DIR"
other_rec pass no
if ( cd "$OUTSIDE_DIR" && GIT_CEILING_DIRECTORIES="$WORK" git rev-parse --git-dir >/dev/null 2>&1 ); then
  bad "fixture: リポジトリ外のつもりのディレクトリが git の中です（この検査は何も測っていない）: ${OUTSIDE_DIR}"
else
  ok "fixture: リポジトリ外のディレクトリを用意できた"
fi
RC=0
OUT="$(cd "$OUTSIDE_DIR" && GIT_CEILING_DIRECTORIES="$WORK" bash "$CHECK" --remote-head "$CX" --record "$OTHER_HAND" --record-from-other-checkout 2>/dev/null)" || RC=$?
[[ "$RC" -eq 2 ]] && ok "リポジトリ外では別 checkout の記録を一致にしない（実在を確かめられないので判定不能）" \
  || bad "リポジトリ外 × 別 checkout の記録で exit ${RC}（期待 2）: ${OUT}"
out_has "$OUT" "git リポジトリの外では、別 checkout の記録のコミットが手元に実在するかを確かめられません" \
  "リポジトリ外の判定不能の理由を述べる"

cd "$TESTS_DIR"

# =============================================================================
echo "== B. record-gate-head.sh の振る舞い =="
# =============================================================================

REPO_B="$(new_repo repo-b)"
cd "$REPO_B"
HEAD_B="$(git_q rev-parse HEAD)"

run_record --gate "tests/run-all.sh" --mode fast --result "passed=71"
[[ "$RC" -eq 0 ]] && ok "記録は exit 0 で完了する" || bad "記録で exit ${RC}（期待 0）"
[[ -z "$OUT" && -z "$ERR" ]] && ok "記録の成功は無出力（ゲートの出力へノイズを足さない）" \
  || bad "記録の成功で出力があります: ${OUT}${ERR}"

REC="$(bash "$RECORD" --print-path)"
case "$REC" in
  *".git/ff-dev-toolkit/gate-record") ok "既定の記録先が git dir 配下（コミット対象にならない）" ;;
  *) bad "既定の記録先が git dir 配下ではありません: ${REC}" ;;
esac
[[ -f "$REC" ]] && ok "記録ファイルが作られる" || bad "記録ファイルがありません: ${REC}"
contains "$REC" "COMMIT=${HEAD_B}" "記録の COMMIT が HEAD と一致する"
contains "$REC" "DIRTY=no" "clean な木は DIRTY=no"
contains "$REC" "GATE=tests/run-all.sh" "何を実測したかのラベルを残す"
contains "$REC" "MODE=fast" "実行モードを記録に残す（合否には使わない。報告で全件実行を騙らないための材料）"
contains "$REC" "RESULT=passed=71" "実行結果の要約を残す"
contains "$REC" "RECORDED_AT=" "実測時刻を残す"

echo change >> a.txt
bash "$RECORD" --gate g >/dev/null 2>&1
contains "$REC" "DIRTY=yes" "追跡ファイルの変更は DIRTY=yes"
git_q checkout -q -- a.txt >/dev/null 2>&1
: > untracked.txt
bash "$RECORD" --gate g >/dev/null 2>&1
contains "$REC" "DIRTY=yes" "未追跡ファイルも汚れとして数える（新規 suite は追跡されていなくても走る）"
rm -f untracked.txt

# 利用者が未追跡表示を無効にしていても、実測対象の木の汚れは隠さない。
# record → freshness の実経路で測り、設定自体は書き換えないことも確認する。
git_q config status.showUntrackedFiles no
run_record --gate g
[[ "$RC" -eq 0 ]] && ok "未追跡非表示設定でも clean の記録は成功する" || bad "clean 記録で exit ${RC}"
contains "$REC" "DIRTY=no" "未追跡非表示設定だけでは汚れにしない"
run_check --remote-head "$HEAD_B"
[[ "$RC" -eq 0 && -z "$OUT" && -z "$ERR" ]] && ok "未追跡非表示設定の clean 記録は鮮度一致" || bad "clean 記録の鮮度照合が不正 (rc=$RC)"
printf 'ignored-only.txt\n' >> .git/info/exclude
: > ignored-only.txt
run_record --gate g
contains "$REC" "DIRTY=no" "ignored ファイルだけなら DIRTY=no（未追跡の強制表示へ含めない）"
run_check --remote-head "$HEAD_B"
[[ "$RC" -eq 0 && -z "$OUT" && -z "$ERR" ]] && ok "ignored のみの記録は鮮度一致" || bad "ignored 記録の鮮度照合が不正 (rc=$RC)"
: > untracked.txt
run_record --gate g
[[ "$RC" -eq 0 ]] && ok "未追跡非表示設定でも汚れた木を記録できる" || bad "untracked 記録で exit ${RC}"
contains "$REC" "DIRTY=yes" "未追跡非表示設定でも未追跡ファイルは DIRTY=yes"
run_check --remote-head "$HEAD_B"
[[ "$RC" -eq 2 ]] && ok "未追跡非表示設定の汚れた記録は鮮度一致へ進めない" || bad "untracked 記録の鮮度照合で exit ${RC}（期待 2）"
out_has "$OUT" "FRESHNESS=UNDETERMINED" "未追跡を含む実測は同じ HEAD でも判定不能"
[[ "$(git_q config status.showUntrackedFiles)" = no ]] && ok "利用者の未追跡表示設定を書き換えない" || bad "未追跡表示設定が変わりました"
rm -f untracked.txt ignored-only.txt
git_q config --unset status.showUntrackedFiles

# FF_GATE_RECORD_IGNORE_UNTRACKED（Issue `#3211`）: 本人が意図して置いている未追跡ファイルだけを
# 汚れの判定から外し、外したパスを記録に残す。追跡ファイルの変更は外さない。
run_record_ign() { # <パターン> <記録器の引数...>
  local errfile="$WORK/.stderr" pat="$1"
  shift
  RC=0
  OUT="$(FF_GATE_RECORD_IGNORE_UNTRACKED="$pat" bash "$RECORD" "$@" 2>"$errfile")" || RC=$?
  ERR="$(cat "$errfile")"
  rm -f "$errfile"
}
IGN_REC="$WORK/record-ignore"
IGN_PAT='.claude/launch.json:marks/**'
mkdir -p .claude marks/sub
: > .claude/launch.json
: > marks/a.png
: > marks/sub/b.png
# AC1: 除外パターンに一致する未追跡ファイルだけなら DIRTY=no、除外したパスが記録に残る。
# .claude/ と marks/ は丸ごと未追跡のディレクトリ。汚れの有無は `--untracked-files=normal` でも
# 同じだが、normal は `?? marks/` のように畳むので、外した件数とパスがディレクトリ単位に縮む
# （除外した側を normal へ戻す変異は下の件数 3 と TAB 区切りの一覧が赤になる）。
run_record_ign "$IGN_PAT" --gate g --record "$IGN_REC"
[[ "$RC" -eq 0 && -z "$ERR" ]] && ok "除外指定つきの記録は exit 0・無出力" || bad "除外指定つきの記録で exit ${RC}: ${ERR}"
contains "$IGN_REC" "DIRTY=no" "除外パターンに一致する未追跡ファイルだけなら DIRTY=no（AC1）"
contains "$IGN_REC" "IGNORE_UNTRACKED_PATTERNS=${IGN_PAT}" "除外したパターンを記録に残す（AC1）"
contains "$IGN_REC" "IGNORED_UNTRACKED_COUNT=3" "除外した未追跡ファイルの件数を記録に残す（AC1）"
contains "$IGN_REC" "IGNORED_UNTRACKED=.claude/launch.json	marks/a.png	marks/sub/b.png" \
  "除外したパスを 1 ファイルずつ TAB 区切りで記録に残す（AC1）"
run_check --remote-head "$HEAD_B" --record "$IGN_REC"
[[ "$RC" -eq 0 && -z "$OUT" ]] && ok "除外だけが残る木の記録は鮮度一致（exit 0）" || bad "除外だけの記録の鮮度照合で exit ${RC}: ${OUT}"
run_check --print-record --record "$IGN_REC"
out_has "$OUT" "IGNORED_UNTRACKED=.claude/launch.json" "--print-record が除外したパスを写す（報告の材料）"
out_has "$OUT" "IGNORE_UNTRACKED_PATTERNS=${IGN_PAT}" "--print-record が除外したパターンを写す"
out_has "$OUT" "IGNORED_UNTRACKED_COUNT=3" "--print-record が除外した件数を写す"
# AC2: 同じ未追跡ディレクトリの兄弟でも、パターンに一致しないファイルがあれば DIRTY=yes。
# 以降の各回は記録を消してから書かせる（書けなかった回が前の記録の内容で通らないように）。
: > .claude/other.txt
rm -f "$IGN_REC"
run_record_ign "$IGN_PAT" --gate g --record "$IGN_REC"
contains "$IGN_REC" "DIRTY=yes" "除外パターンに一致しない未追跡ファイルが残れば DIRTY=yes（AC2。同じディレクトリの兄弟）"
contains "$IGN_REC" "IGNORED_UNTRACKED_COUNT=3" "汚れのままの回も、除外した分は記録に残す"
# 残った汚れは 1 ファイルずつ名指す。normal の `?? .claude/` は外した launch.json まで含むように
# 読めるので、起動ガードの停止一覧が誤導する（残った側を normal へ戻す変異はここが赤になる）。
run_record_ign "$IGN_PAT" --print-dirty
out_has "$OUT" "DIRTY_ENTRY=?? .claude/other.txt" "残った未追跡ファイルを畳まずに 1 ファイルずつ返す（外したファイルと同じディレクトリでも）"
rm -f .claude/other.txt
: > top-level.txt
rm -f "$IGN_REC"
run_record_ign "$IGN_PAT" --gate g --record "$IGN_REC"
contains "$IGN_REC" "DIRTY=yes" "別の場所の未追跡ファイルは DIRTY=yes（AC2）"
rm -f top-level.txt
# AC3: 追跡ファイルの変更は、そのパスが除外パターンに含まれていても汚れとして数える。
echo change >> a.txt
rm -f "$IGN_REC"
run_record_ign "a.txt:${IGN_PAT}" --gate g --record "$IGN_REC"
contains "$IGN_REC" "DIRTY=yes" "追跡ファイルの変更は除外パターンに一致しても DIRTY=yes（AC3）"
git_q checkout -q -- a.txt >/dev/null 2>&1
echo staged > staged-new.txt
git_q add staged-new.txt >/dev/null 2>&1
rm -f "$IGN_REC"
run_record_ign "staged-new.txt:${IGN_PAT}" --gate g --record "$IGN_REC"
contains "$IGN_REC" "DIRTY=yes" "stage 済みの新規ファイルは未追跡ではないので除外しない（AC3）"
git_q rm -q --cached staged-new.txt >/dev/null 2>&1
rm -f staged-new.txt
# 指定なしの回は従来どおり（未追跡ファイルで DIRTY=yes。除外のキーは常に書き、パターンと一覧は
# 空、件数は 0）
rm -f "$IGN_REC"
run_record --gate g --record "$IGN_REC"
contains "$IGN_REC" "DIRTY=yes" "除外を指定しない回は従来どおり未追跡ファイルで DIRTY=yes"
contains "$IGN_REC" "IGNORED_UNTRACKED_COUNT=0" "除外を指定しない回も IGNORED_UNTRACKED_COUNT= 行を書く"
contains "$IGN_REC" "IGNORE_UNTRACKED_PATTERNS=" "除外を指定しない回も IGNORE_UNTRACKED_PATTERNS= 行を書く"
# --print-dirty: 記録せずに同じ述語で判定する（起動ガード・verify-gate の開始判定が使う）
rm -f "$IGN_REC"
run_record_ign "$IGN_PAT" --print-dirty
[[ "$RC" -eq 0 ]] && ok "--print-dirty は exit 0" || bad "--print-dirty で exit ${RC}: ${ERR}"
out_has "$OUT" "DIRTY=no" "--print-dirty が除外後の判定を返す"
out_has "$OUT" "IGNORED_UNTRACKED_ENTRY=.claude/launch.json" "--print-dirty が除外したパスを 1 件ずつ返す"
[[ ! -e "$IGN_REC" ]] && ok "--print-dirty は記録を書かない" || bad "--print-dirty が記録を書いた"
run_record --print-dirty
out_has "$OUT" "DIRTY=yes" "--print-dirty は指定なしなら従来の述語（未追跡で yes）"
out_has "$OUT" "DIRTY_ENTRY=?? .claude/" "--print-dirty が汚れとして残った porcelain 行を返す"
# 設定と実挙動が黙って食い違うパターンは、記録せずに止める（fail-closed）
for IGN_BAD in ':marks/**' 'marks/**:' 'a::b' ' marks/**' 'marks/** ' 'logs/[0-9]*' '.' '/' '/marks/**'; do
  rm -f "$IGN_REC"
  run_record_ign "$IGN_BAD" --gate g --record "$IGN_REC"
  if [[ "$RC" -eq 2 && ! -e "$IGN_REC" && "$ERR" == *FF_GATE_RECORD_IGNORE_UNTRACKED* ]]; then
    ok "不正な除外パターン '${IGN_BAD}' は記録せずに exit 2（変数名を名指しする）"
  else
    bad "不正な除外パターン '${IGN_BAD}' の扱いが違う（rc=${RC} / 記録=$([[ -e "$IGN_REC" ]] && echo あり || echo なし)）: ${ERR}"
  fi
done
run_record_ign '**' --gate g --record "$IGN_REC"
[[ "$RC" -eq 0 ]] && ok "全一致パターン '**' は明示の選択として記録する" || bad "'**' で exit ${RC}"
out_has "$ERR" "事実上無効化" "全一致パターン '**' は警告する"
run_record_ign '**/*' --gate g --record "$IGN_REC"
[[ "$RC" -eq 0 ]] && ok "全一致パターン '**/*' は明示の選択として記録する" || bad "'**/*' で exit ${RC}"
out_has "$ERR" "事実上無効化" "全一致パターン '**/*' も警告する"
rm -rf .claude marks

# 利用者の環境の pathspec 解釈の切り替え・大文字小文字・サブモジュールに、判定と一覧を左右させない。
# 一覧の上限（50 件）も縛る。REPO_B の後続の検査を汚さないよう別のリポジトリで実測する。
ps_dirty() { # <env の代入...> — PS_REPO で記録器の --print-dirty を回す
  RC=0
  OUT="$(cd "$PS_REPO" && env "$@" bash "$RECORD" --print-dirty 2>/dev/null)" || RC=$?
}
PS_REPO="$(new_repo pathspec-env)"
mkdir -p "$PS_REPO/marks"
: > "$PS_REPO/marks/a.png"
: > "$PS_REPO/top-level.txt"
# GIT_LITERAL_PATHSPECS=1 は ':(exclude,glob,top)' の magic ごと文字どおりのパスにし、一致しない
# top-level.txt まで消して DIRTY=no へ倒していた（git 2.49 実測）
ps_dirty FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**' GIT_LITERAL_PATHSPECS=1
out_has "$OUT" "DIRTY=yes" "GIT_LITERAL_PATHSPECS=1 でも一致しない未追跡ファイルを汚れとして残す"
out_has "$OUT" "DIRTY_ENTRY=?? top-level.txt" "GIT_LITERAL_PATHSPECS=1 でも残った未追跡ファイルを名指す"
out_has "$OUT" "IGNORED_UNTRACKED_COUNT=1" "GIT_LITERAL_PATHSPECS=1 でも除外は glob として効く"
# 大文字小文字を区別しないファイルシステム（macOS の既定）では、一致の pathspec 'Marks/**' が
# marks/ の中身を返す一方で除外側は外さない。外した一覧を別の問い合わせで作ると、汚れとして残った
# ファイルを「外した」と記録していた（git 2.49 / APFS 実測）。設定を明示して、区別するファイル
# システムの CI でも同じ非対称を作る
git_q -C "$PS_REPO" config core.ignorecase true
ps_dirty FF_GATE_RECORD_IGNORE_UNTRACKED='Marks/**'
out_has "$OUT" "IGNORED_UNTRACKED_COUNT=0" "外していないファイルを外したと記録しない（一覧は除外が実際に外したものだけ）"
out_has "$OUT" "DIRTY_ENTRY=?? marks/a.png" "大文字小文字の違うパターンでは外さず汚れとして残す"
ps_dirty FF_GATE_RECORD_IGNORE_UNTRACKED='Marks/**' GIT_ICASE_PATHSPECS=1
out_has "$OUT" "IGNORED_UNTRACKED_COUNT=0" "GIT_ICASE_PATHSPECS=1 でも大文字小文字を区別する"
out_has "$OUT" "DIRTY_ENTRY=?? marks/a.png" "GIT_ICASE_PATHSPECS=1 でも 'Marks/**' は marks/ を外さない"
# サブモジュール内の未追跡ファイルは、除外指定があっても汚れとして残す（追跡側を
# --untracked-files=no で取り直すと ` M vendor/lib` ごと消えていた。git 2.49 実測）
rm -f "$PS_REPO/top-level.txt"
git_q init -q "$PS_REPO/vendor/lib" >/dev/null 2>&1
git_q -C "$PS_REPO/vendor/lib" commit -q --allow-empty -m inner >/dev/null 2>&1
git_q -C "$PS_REPO" add vendor/lib >/dev/null 2>&1
git_q -C "$PS_REPO" commit -qm "add submodule" >/dev/null 2>&1
: > "$PS_REPO/vendor/lib/new.txt"
ps_dirty FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**'
out_has "$OUT" "DIRTY=yes" "サブモジュール内の未追跡ファイルは除外指定があっても汚れとして残す"
out_has "$OUT" "DIRTY_ENTRY= M vendor/lib" "サブモジュールの汚れを名指す"
out_has "$OUT" "IGNORED_UNTRACKED_COUNT=1" "サブモジュールがあっても除外した分は数える"
# 一覧は先頭 50 件で打ち切り、件数は全件を数える
rm -f "$PS_REPO/vendor/lib/new.txt"
rm -rf "$PS_REPO/marks"
mkdir -p "$PS_REPO/bulk"
PS_I=1
while [[ "$PS_I" -le 51 ]]; do
  : > "$PS_REPO/bulk/f$(printf '%02d' "$PS_I").txt"
  PS_I=$((PS_I + 1))
done
PS_REC="$WORK/record-pathspec-env"
RC=0
(cd "$PS_REPO" && FF_GATE_RECORD_IGNORE_UNTRACKED='bulk/**' bash "$RECORD" --gate g --record "$PS_REC" >/dev/null 2>&1) || RC=$?
[[ "$RC" -eq 0 ]] && ok "51 件の除外でも記録は exit 0" || bad "51 件の除外の記録で exit ${RC}"
contains "$PS_REC" "DIRTY=no" "除外に一致する 51 件だけなら DIRTY=no"
contains "$PS_REC" "IGNORED_UNTRACKED_COUNT=51" "件数は一覧の上限を超えても全件を数える"
PS_LISTED="$(awk -F '\t' '/^IGNORED_UNTRACKED=/ { print NF }' "$PS_REC" 2>/dev/null)"
[[ "$PS_LISTED" == 50 ]] && ok "一覧は先頭 50 件で打ち切る" || bad "一覧の件数が 50 ではない: ${PS_LISTED:-なし}"
contains "$PS_REC" "bulk/f50.txt" "50 件目までは一覧に残す"
if grep -qF 'bulk/f51.txt' "$PS_REC"; then bad "51 件目が一覧に残っている（打ち切りが効いていない）"; else ok "51 件目は一覧に載せない"; fi
# 問い合わせの順（全件 → 除外後）: 間に増えた指定外のファイルは汚れに残し、外した側に載せない。git の
# 包みで、全件の問い合わせ（pathspec なしの --untracked-files=all）の直前にファイルを作る。逆順の実装では
# 除外後の問い合わせの後に増えたファイルが全件の側にだけ現れ、差で「外した」ことになって DIRTY=no へ
# 倒れた（codex-cli の 2 巡目レビューの再現）
PS_SHIM="$WORK/git-race-shim"
mkdir -p "$PS_SHIM"
PS_REAL_GIT="$(command -v git)"
cat > "$PS_SHIM/git" <<SHIM
#!/usr/bin/env bash
race=0
case " \$* " in *" status "*" --untracked-files=all"*) race=1 ;; esac
for a in "\$@"; do [ "\$a" = "--" ] && race=0; done
if [ "\$race" -eq 1 ]; then : > "$PS_REPO/outside-race.txt"; fi
exec "$PS_REAL_GIT" "\$@"
SHIM
chmod +x "$PS_SHIM/git"
RC=0
OUT="$(cd "$PS_REPO" && PATH="$PS_SHIM:$PATH" FF_GATE_RECORD_IGNORE_UNTRACKED='bulk/**' bash "$RECORD" --print-dirty 2>/dev/null)" || RC=$?
[[ "$RC" -eq 0 && -e "$PS_REPO/outside-race.txt" ]] && ok "git の包みが全件の問い合わせの直前にファイルを作った" \
  || bad "git の包みが動かず、競合を作れていない（rc=${RC}）"
out_has "$OUT" "DIRTY=yes" "問い合わせの間に増えた指定外のファイルは汚れに残す（全件を先に問い合わせる）"
out_has "$OUT" "DIRTY_ENTRY=?? outside-race.txt" "問い合わせの間に増えた指定外のファイルを名指す"
out_has "$OUT" "IGNORED_UNTRACKED_COUNT=51" "問い合わせの間に増えたファイルを外した側に数えない"
rm -f "$PS_REPO/outside-race.txt"

git_q -C "$REPO_B" commit -q --allow-empty -m c2 >/dev/null 2>&1
HEAD_B2="$(git_q rev-parse HEAD)"
bash "$RECORD" --gate g >/dev/null 2>&1
contains "$REC" "COMMIT=${HEAD_B2}" "記録は 1 スロットで上書きされる（古い実測が残らない）"

ALT="$WORK/alt-record"
bash "$RECORD" --gate g --record "$ALT" >/dev/null 2>&1
[[ -f "$ALT" ]] && ok "--record で記録先を差し替えられる" || bad "--record が効いていません"
rm -f "$ALT"
FF_GATE_RECORD_FILE="$ALT" bash "$RECORD" --gate g >/dev/null 2>&1
[[ -f "$ALT" ]] && ok "FF_GATE_RECORD_FILE で記録先を差し替えられる" || bad "FF_GATE_RECORD_FILE が効いていません"

run_record --mode fast
[[ "$RC" -eq 2 ]] && ok "--gate 無しは記録しない（何を実測したか不明な記録を作らない）" || bad "--gate 無しで exit ${RC}（期待 2）"

# --- 部分実行の記録（--status partial / --suites）---
contains "$REC" "SUITES=" "--suites を渡さない実行でも SUITES= 行を書く（キーの有無で欠落と空を分けない）"
contains "$REC" "COVERS_DIFF=" "印を渡さない実行でも COVERS_DIFF= 行を書く"
contains "$REC" "UNVERIFIED_STEPS=" "未確認でなくても UNVERIFIED_STEPS= 行を書く"

PART_B="$WORK/record-partial"
run_record --gate "tests/run-all.sh" --status partial --mode explicit --suites "alpha beta" --record "$PART_B"
[[ "$RC" -eq 0 ]] && ok "--status partial は記録できる" || bad "--status partial で exit ${RC}（期待 0）"
contains "$PART_B" "STATUS=partial" "部分実行は STATUS=partial として記録される"
contains "$PART_B" "SUITES=alpha beta" "--suites の値が記録に残る"

# 記録は 1 行 1 キーで、消費側は `head -n 1` で読む。値に混じった CR/LF を素通しすると
# 2 行目以降が別のキーとして読まれる（あるいは黙って捨てられる）。
CRLF_REC="$WORK/record-crlf"
bash "$RECORD" --gate g --status partial --suites "$(printf 'aa\rbb\ncc')" --record "$CRLF_REC" >/dev/null 2>&1
CRLF_LINES="$(LC_ALL=C awk 'END { print NR + 0 }' "$CRLF_REC")"
PART_B_LINES="$(LC_ALL=C awk 'END { print NR + 0 }' "$PART_B")"
if [[ "$CRLF_LINES" -eq "$PART_B_LINES" && "$PART_B_LINES" -gt 0 ]]; then
  ok "--suites の CR/LF は畳まれる（記録の 1 行 1 キーが崩れない）"
else
  bad "--suites の改行が記録の行数を変えました（${CRLF_LINES} 行 / 期待 ${PART_B_LINES} 行）"
fi
contains "$CRLF_REC" "SUITES=aa bb cc" "CR/LF は削除ではなく空白へ置換する（suite 名が連結して別名に化けない）"

run_record --gate g --status bogus --record "$WORK/record-bogus"
[[ "$RC" -eq 2 ]] && ok "未知の --status は記録しない（allowlist を緩めない）" || bad "未知 --status で exit ${RC}（期待 2）"

# HEAD ドリフトのガードは pass だけでなく partial にも掛かる。partial を素通しにすると
# 「一度も読んでいないツリーに部分緑が付く」入口が部分記録の側へそっくり移る。
DRIFT_PART="$WORK/record-drift-partial"
bash "$RECORD" --gate g --status partial --suites alpha --expect-head "$ABSENT" --record "$DRIFT_PART" >/dev/null 2>&1
[[ ! -f "$DRIFT_PART" ]] && ok "HEAD が動いた回は partial でも記録しない" || bad "HEAD ドリフト時に partial の記録が書かれました"

# --- 同じコミットの上書き規則: `pass` は `partial` で潰さないが、`fail` では潰される ---
# `pass@X` は `partial@X` の上位互換の証拠なので、名指し実行を 1 本足しただけで照合が
# exit 0 → exit 2 へ変わるのは安全側への寄与ゼロの情報の純減になる（全件ゲートの後に
# レビュー対応で 1 本回す、はごく普通の並び）。一方 `fail` が前回の緑を無効化する規定は
# load-bearing なので、**両方向を同時に固定する**（片側だけだと、緩めた側が反対向きへ
# 滑っても緑のまま）。
DOWN_REC="$WORK/record-downgrade"
DOWN_COPY="$WORK/record-downgrade.before"

bash "$RECORD" --gate "tests/run-all.sh" --status pass --mode full \
  --result "passed=96 failed=0" --record "$DOWN_REC" >/dev/null 2>&1
cp "$DOWN_REC" "$DOWN_COPY"
# 記録の RECORDED_AT は秒精度なので、同じ秒に書き換わると差分が出ない。1 秒ずらす。
sleep 1
run_record --gate "tests/run-all.sh" --status partial --mode explicit \
  --suites "changelog-public-tags" --record "$DOWN_REC"
[[ "$RC" -eq 0 ]] && ok "同じコミットの pass へ partial を書いても exit 0（呼び出し側は警告を出さない）" \
  || bad "pass@X への partial 記録で exit ${RC}（期待 0）"
# STATUS だけを見る針では、RECORDED_AT / MODE / SUITES の書き換えを見逃す。
# 記録が**丸ごと**据え置かれることを byte 比較で測る。
if cmp -s "$DOWN_REC" "$DOWN_COPY"; then
  ok "同じコミットの pass は partial で上書きされない（記録が byte 一致で据え置かれる）"
else
  bad "pass@X が partial@X で書き換わりました: $(diff "$DOWN_COPY" "$DOWN_REC" | head -4 | tr '\n' ' ')"
fi

# 反対向き: 赤い実行は同じコミットでも前回の緑を無効化する（この向きを緩めると
# 「一度通ったコミット」が「いま通るコミット」に化ける）。
bash "$RECORD" --gate "tests/run-all.sh" --status fail --mode full --record "$DOWN_REC" >/dev/null 2>&1
contains "$DOWN_REC" "STATUS=fail" "同じコミットの pass は fail で無効化される（据え置きを fail へ広げていない）"

# 据え置きは「既存が pass かつ同じコミット」に限る。partial 同士では新しい実行の
# suite 一覧へ更新されないと、報告が前回の名指し範囲を述べ続ける。
bash "$RECORD" --gate g --status partial --suites "alpha" --record "$DOWN_REC" >/dev/null 2>&1
bash "$RECORD" --gate g --status partial --suites "beta" --record "$DOWN_REC" >/dev/null 2>&1
contains "$DOWN_REC" "SUITES=beta" "partial 同士は上書きされる（据え置きは pass の記録だけ）"

# 別コミットの pass も据え置かない（記録は「いまの HEAD の実測」を指さねばならない）。
printf 'RECORD_VERSION=1\nSTATUS=pass\nCOMMIT=%s\nDIRTY=no\nGATE=g\nMODE=full\nSUITES=\n' "$ABSENT" > "$DOWN_REC"
bash "$RECORD" --gate g --status partial --suites "gamma" --record "$DOWN_REC" >/dev/null 2>&1
contains "$DOWN_REC" "STATUS=partial" "別コミットの pass は据え置かない（COMMIT が同じときだけ守る）"

# 解釈できない版の記録を温存する理由は無い（読めない記録を守っても照合は判定不能のまま）。
printf 'RECORD_VERSION=9\nSTATUS=pass\nCOMMIT=%s\nDIRTY=no\n' "$HEAD_B2" > "$DOWN_REC"
bash "$RECORD" --gate g --status partial --suites "delta" --record "$DOWN_REC" >/dev/null 2>&1
contains "$DOWN_REC" "SUITES=delta" "解釈できない版の pass は据え置かない（v1 として読めるものだけを守る）"

# 赤の回し直しで全部の合格がそろった記録（RERUN_SUITES・fast / full）も、名指しの partial で潰さない。
# 変更ベースの回し直しは残さない（新しい base で回した COVERS_DIFF を書けなくなる）。
for _mode in fast full changed; do
  bash "$RECORD" --gate g --status fail --record "$DOWN_REC" >/dev/null 2>&1
  bash "$RECORD" --gate g --status partial --mode "$_mode" --suites "alpha beta" --rerun-suites beta --record "$DOWN_REC" >/dev/null 2>&1
  contains "$DOWN_REC" "RERUN_SUITES=beta" "回し直した suite 名を残す（MODE=${_mode}）"
  bash "$RECORD" --gate g --status partial --mode explicit --suites "epsilon" --record "$DOWN_REC" >/dev/null 2>&1
  if [[ "$_mode" == "changed" ]]; then
    contains "$DOWN_REC" "SUITES=epsilon" "変更ベースの回し直しの記録は、後の partial で上書きする"
  else
    contains "$DOWN_REC" "SUITES=alpha beta" "回し直しで合格がそろった記録（MODE=${_mode}）は、名指しの partial で上書きしない"
  fi
done
bash "$RECORD" --gate g --status partial --mode full --suites "alpha beta" --rerun-suites beta --record "$DOWN_REC" >/dev/null 2>&1
bash "$RECORD" --gate g --status fail --mode explicit --record "$DOWN_REC" >/dev/null 2>&1
contains "$DOWN_REC" "STATUS=fail" "回し直しで合格がそろった記録も、赤い回で無効化する"

# 検査ごとの結果は赤の記録だけに、回し直した名前は partial だけに書く。どちらも実測対象が定まらない回では空にする。
run_record --gate g --status fail --suite-results "alpha:pass beta:red" --run-prefix "FF_RUN_ALL_FULL=1" --record "$DOWN_REC"
[[ "$RC" -eq 0 ]] && ok "--suite-results 付きの fail は記録できる" || bad "--suite-results 付きの fail で exit ${RC}"
contains "$DOWN_REC" "SUITE_RESULTS=alpha:pass beta:red" "検査ごとの結果を残す"
contains "$DOWN_REC" "RUN_PREFIX=FF_RUN_ALL_FULL=1" "実行モードの前置を残す"
run_record --gate g --status fail --suite-results "alpha:red" --run-prefix "x" --expect-head "$ABSENT" --record "$DOWN_REC"
if grep -qE '^(SUITE_RESULTS|RUN_PREFIX)=' "$DOWN_REC" || ! grep -qx 'STATUS=fail' "$DOWN_REC"; then
  bad "走行中に HEAD が動いた赤に、検査ごとの結果が残っている"
else
  ok "走行中に HEAD が動いた赤は、検査ごとの結果を残さない"
fi
rm -f "$WORK/rerun-misuse"
run_record --gate g --status pass --suite-results "alpha:pass" --record "$WORK/rerun-misuse"
[[ "$RC" -eq 2 && ! -f "$WORK/rerun-misuse" ]] && ok "--suite-results は fail 以外では記録しない" || bad "pass への --suite-results で exit ${RC}"
run_record --gate g --status pass --rerun-suites "alpha" --record "$WORK/rerun-misuse"
[[ "$RC" -eq 2 && ! -f "$WORK/rerun-misuse" ]] && ok "--rerun-suites は partial 以外では記録しない" || bad "pass への --rerun-suites で exit ${RC}"

# unverified は pass を上書きする（未確認を緑のまま残さない）。partial の据え置きは広げない。
bash "$RECORD" --gate g --status pass --record "$DOWN_REC" >/dev/null 2>&1
cp "$DOWN_REC" "$DOWN_COPY"
sleep 1
run_record --gate g --status partial --suites alpha --covers-diff "$C1" --record "$DOWN_REC"
[[ "$RC" -eq 0 ]] && ok "covers-diff 付きの partial でも同じコミットの pass は exit 0 で据え置く" \
  || bad "covers-diff 付き partial の据え置きで exit ${RC}（期待 0）"
if cmp -s "$DOWN_REC" "$DOWN_COPY"; then
  ok "covers-diff 付きの partial は同じコミットの pass を byte 一致で据え置く"
else
  bad "covers-diff 付き partial が pass を書き換えた"
fi
run_record --gate g --status unverified --unverified-steps "test:review-cli-config" --record "$DOWN_REC"
[[ "$RC" -eq 0 ]] && ok "unverified は同じコミットの pass を上書きできる" || bad "unverified の上書きで exit ${RC}（期待 0）"
contains "$DOWN_REC" "STATUS=unverified" "同じコミットの pass は unverified で上書きされる"
contains "$DOWN_REC" "UNVERIFIED_STEPS=test:review-cli-config" "上書きした未確認にステップ名が残る"
run_record --gate g --status unverified --record "$WORK/unv-empty"
[[ "$RC" -eq 2 && ! -f "$WORK/unv-empty" ]] && ok "ステップ名の無い unverified は記録しない" \
  || bad "ステップ名の無い unverified で exit ${RC}（ファイル: $( [[ -f "$WORK/unv-empty" ]] && echo あり || echo なし )）"
run_record --gate g --status pass --covers-diff "$C1" --record "$WORK/cover-on-pass"
[[ "$RC" -eq 2 && ! -f "$WORK/cover-on-pass" ]] && ok "--covers-diff は partial 以外では記録しない" \
  || bad "pass への --covers-diff で exit ${RC}"
run_record --gate g --status partial --covers-diff "not-a-sha" --record "$WORK/cover-bad-sha"
[[ "$RC" -eq 2 && ! -f "$WORK/cover-bad-sha" ]] && ok "SHA でない --covers-diff は記録しない" \
  || bad "不正な --covers-diff で exit ${RC}"
run_record --gate g --status partial --unverified-steps "test:review-cli-config" --record "$WORK/steps-on-partial"
[[ "$RC" -eq 2 && ! -f "$WORK/steps-on-partial" ]] && ok "--unverified-steps は unverified 以外では記録しない" \
  || bad "partial への --unverified-steps で exit ${RC}"
UNV_CRLF="$WORK/unv-crlf"
bash "$RECORD" --gate g --status unverified --unverified-steps "$(printf 'test:review-cli-config\rother\nmore')" --record "$UNV_CRLF" >/dev/null 2>&1
contains "$UNV_CRLF" "UNVERIFIED_STEPS=test:review-cli-config other more" "未確認ステップの CR/LF は空白へ畳み、コロンは残す"
DRIFT_UNV="$WORK/record-drift-unverified"
bash "$RECORD" --gate g --status unverified --unverified-steps alpha --expect-head "$ABSENT" --record "$DRIFT_UNV" >/dev/null 2>&1
[[ ! -f "$DRIFT_UNV" ]] && ok "HEAD が動いた回は unverified でも記録しない" || bad "HEAD ドリフト時に unverified の記録が書かれました"

# git status が失敗した回を「clean」と書かない。`$(git status ... 2>/dev/null)` の空文字は
# 「clean」と「status が失敗した」の両方を意味するので、区別しないと偽の clean 記録ができる。
REAL_GIT="$(command -v git)"
STUB_BIN="$WORK/stub-bin"
mkdir -p "$STUB_BIN"
{
  printf '#!/usr/bin/env bash\n'
  printf 'for _a in "$@"; do\n'
  printf '  if [ "$_a" = "status" ]; then printf "%%s\\n" "$*" >> %q; echo "stubbed git status failure" >&2; exit 128; fi\n' "$STUB_BIN/status-args"
  printf 'done\n'
  printf 'exec %s "$@"\n' "$REAL_GIT"
} > "$STUB_BIN/git"
chmod +x "$STUB_BIN/git"
STATUS_REC="$WORK/status-fail-record"
RC=0
PATH="$STUB_BIN:$PATH" bash "$RECORD" --gate g --record "$STATUS_REC" >/dev/null 2>&1 || RC=$?
[[ "$RC" -eq 2 ]] && ok "作業ツリーの状態を確認できない回は記録せずに止める" || bad "status 失敗時に exit ${RC}（期待 2）"
[[ ! -f "$STATUS_REC" ]] && ok "status 失敗時に DIRTY=no の記録を残さない" || bad "status 失敗時に記録が書かれました: $(cat "$STATUS_REC")"
if [[ "$(wc -l < "$STUB_BIN/status-args" | tr -d ' ')" -eq 2 ]] \
   && [[ "$(grep -cxF 'status --porcelain --untracked-files=normal' "$STUB_BIN/status-args")" -eq 2 ]]; then
  ok "status 本判定と失敗診断の両方で未追跡の表示を明示する"
else
  bad "status の2呼出しに未追跡表示の明示がありません"
fi

# `git status` が exit 0 のまま stderr へ警告を出す環境（submodule の rmdir 警告など）で
# DIRTY=yes に化けないこと。化けると、コミットするものが無い木に対して「コミットを
# 確定させてから再実行しろ」というもっともらしい誤診断でゲートが恒久的に止まる。
WARN_BIN="$WORK/warn-bin"
mkdir -p "$WARN_BIN"
{
  printf '#!/usr/bin/env bash\n'
  printf 'for _a in "$@"; do\n'
  printf '  if [ "$_a" = "status" ]; then echo "warning: unable to rmdir stub" >&2; fi\n'
  printf 'done\n'
  printf 'exec %s "$@"\n' "$REAL_GIT"
} > "$WARN_BIN/git"
chmod +x "$WARN_BIN/git"
WARN_REC="$WORK/warn-record"
PATH="$WARN_BIN:$PATH" bash "$RECORD" --gate g --record "$WARN_REC" >/dev/null 2>&1
if [[ -f "$WARN_REC" ]]; then
  contains "$WARN_REC" "DIRTY=no" "clean な木の git 警告を汚れと誤認しない"
else
  bad "git が警告を出す環境で記録が書かれません"
fi

# 記録先が作れない環境では、書きかけを残さずに理由を述べて止める。
if [[ "$(id -u)" -ne 0 ]]; then
  RO_DIR="$WORK/readonly"
  mkdir -p "$RO_DIR"
  chmod 500 "$RO_DIR"
  RC=0
  ERRTXT="$(bash "$RECORD" --gate g --record "$RO_DIR/sub/rec" 2>&1)" || RC=$?
  chmod 700 "$RO_DIR"
  [[ "$RC" -eq 2 ]] && ok "記録先を作れない場合は exit 2" || bad "書き込み不可の記録先で exit ${RC}（期待 2）"
  out_has "$ERRTXT" "record-gate-head" "書き込み失敗の理由を述べる"
  if [[ -z "$(ls -A "$RO_DIR" 2>/dev/null)" ]]; then
    ok "書き込み失敗時に一時ファイルを残さない"
  else
    bad "書き込み失敗時に残骸があります: $(ls -A "$RO_DIR")"
  fi
else
  ok "書き込み不可の記録先の検査は root 実行のため対象外（chmod が効かない）"
  ok "書き込み失敗の理由表示は root 実行のため対象外"
  ok "書き込み失敗時の残骸検査は root 実行のため対象外"
fi

# linked worktree は HEAD が別なので、記録も共有してはいけない。
if git_q -C "$REPO_B" worktree add -q -b wt-b "$WORK/wt-b" >/dev/null 2>&1; then
  MAIN_PATH="$(cd "$REPO_B" && bash "$RECORD" --print-path)"
  WT_PATH="$(cd "$WORK/wt-b" && bash "$RECORD" --print-path)"
  if [[ -n "$MAIN_PATH" && -n "$WT_PATH" && "$MAIN_PATH" != "$WT_PATH" ]]; then
    ok "linked worktree は独立した記録先を持つ（並行セッションが互いの実測を上書きしない）"
  else
    bad "worktree の記録先が分離されていません（main=${MAIN_PATH} / wt=${WT_PATH}）"
  fi
else
  bad "worktree を作成できず、記録先の分離を実測できません"
fi

OUTSIDE="$WORK/not-a-repo"
mkdir -p "$OUTSIDE"
cd "$OUTSIDE"
RC=0
bash "$RECORD" --gate g >/dev/null 2>&1 || RC=$?
[[ "$RC" -eq 2 ]] && ok "git work tree の外では記録できない旨を返す" || bad "リポジトリ外で exit ${RC}（期待 2）"
cd "$TESTS_DIR"

# =============================================================================
echo "== C. tests/run-all.sh の配線 =="
# =============================================================================

contains "$RUNNER" "record-gate-head.sh" "ランナーが実測対象を記録する"
contains "$RUNNER" '⚠️  ゲート実測対象を記録できませんでした' "記録の失敗は警告のみ（検証結果の失敗に化けない）"
contains "$RUNNER" '⚠️  記録器が見つかりません' "記録器の不在を無言で素通りさせない"
contains "$RUNNER" '"${FF_GATE_RECORD:-1}" == "0"' "記録を止める逃げ道がある"
contains "$RUNNER" '○ FF_GATE_RECORD=0 のためゲート実測対象を記録しません' "記録の抑止も無言にしない"
contains "$RUNNER" '( cd "$SCRIPT_DIR" && bash "$recorder" \' "記録はランナーの位置を基準に走る（呼び出し元の cwd に依存しない）"
contains "$RUNNER" 'ff_record_gate_head fail' "赤い実行も記録を更新する（前回の緑を残さない）"
contains "$RUNNER" 'ff_record_gate_head pass' "通った実行が記録を更新する"
contains "$RUNNER" '--expect-head "${FF_GATE_START_HEAD:-}"' "ゲート開始時の HEAD を記録側へ渡す"
contains "$RUNNER" '--suites "$suites"' "ランナーが通った suite 一覧を記録側へ渡す"
contains "$RUNNER" 'status="partial"' "明示引数の緑を partial へ写像している"

# 「明示引数なら記録ごと飛ばす」縮退が復活していないこと。この 1 行が戻ると、
# 名指し実行しか走らない収束経路を通った PR には「最後の全件記録 = 別コミット」
# だけが残り、鮮度照合が必ず赤くなる（Issue #892 の再発）。
# 見るのは ff_record_gate_head の中だけ（記録と関係のない関数は、名指しの回に何もしなくてよい）。
# 関数が見つからない回は、名前が変わって針が外れたものとして赤にする。
if LC_ALL=C awk '
  /^ff_record_gate_head\(\) [{]/ { inside = 1; seen = 1; next }
  inside && /^[}]/ { inside = 0 }
  inside && /^  \[\[ "\$USING_DEFAULT_SCRIPTS" == "1" \]\] \|\| return 0$/ { found = 1 }
  END { exit (seen && !found) ? 0 : 1 }
' "$RUNNER"; then
  ok "明示引数の実行を記録ごと飛ばす縮退が残っていない"
else
  bad "ff_record_gate_head が無いか、その中に「明示引数なら記録しない」の縮退が復活しています"
fi

# 失敗した実行が記録へ到達しないことを**行順**で固定する（条件式だけでは、
# 記録の呼び出しが失敗判定より前へ移動しても緑のままになる）。
# 行番号は awk で取る。`grep -n | head | cut` は不一致（rc=1）や SIGPIPE で
# パイプライン全体が非 0 になり、下の bad へ到達しないまま落ちうる。
FAIL_EXIT_LINE="$(LC_ALL=C awk '/^if \[\[ \$\{#FAILED\[@\]\} -gt 0/ { print NR; exit }' "$RUNNER")"
RECORD_CALL_LINE="$(LC_ALL=C awk '/^  ff_record_gate_head fail$/ { print NR; exit }' "$RUNNER")"
if [[ -n "$FAIL_EXIT_LINE" && -n "$RECORD_CALL_LINE" && "$RECORD_CALL_LINE" -gt "$FAIL_EXIT_LINE" ]]; then
  ok "記録の呼び出しが失敗判定より後にある（赤い実行は記録に到達しない）"
else
  bad "記録の呼び出し位置を確認できません（失敗判定=${FAIL_EXIT_LINE:-不明} / 記録=${RECORD_CALL_LINE:-不明}）"
fi

contains "$RUNNER" '"$SCRIPT_DIR/merge-freshness/verify.sh"' "本 suite が既定一覧に登録されている"
if LC_ALL=C awk '/^  merge-freshness$/ { found = 1 } END { exit found ? 0 : 1 }' "$RUNNER"; then
  ok "本 suite が REQUIRED_SUITES に登録されている（行頭完全一致）"
else
  bad "本 suite が REQUIRED_SUITES に登録されていません"
fi

# 記録の**正常経路**を実測する。静的な文字列照合だけだと、条件式や呼び出し行が
# 残ったまま引数・cwd・環境変数・制御フローが壊れて「記録されない」退行を拾えない。
# ランナー全体を回すのは高価なので、記録ブロックだけをマーカーで抽出して隔離環境で
# 実行する（抽出できなければ 0 行 → 検査は赤。マーカーの消失も検出する）。
BLOCK="$WORK/gate-record-block.sh"
LC_ALL=C awk '
  /^# >>> ff-gate-record-block/ { grab = 1; next }
  /^# <<< ff-gate-record-block/ { grab = 0 }
  grab { print }
' "$RUNNER" > "$BLOCK"
BLOCK_LINES="$(LC_ALL=C awk 'END { print NR + 0 }' "$BLOCK")"
if [[ "$BLOCK_LINES" -ge 5 ]]; then
  ok "記録ブロックをマーカーで抽出できる（${BLOCK_LINES} 行）"
else
  bad "記録ブロックを抽出できません（${BLOCK_LINES} 行）— マーカーの変更時はこの検査を追随させること"
fi

# ランナーの配置（<repo>/tests から ../scripts を引く）を写した隔離リポジトリを組む。
SIM_REPO="$(new_repo simrepo)"
mkdir -p "$SIM_REPO/tests" "$SIM_REPO/scripts"
cp "$RECORD" "$SIM_REPO/scripts/record-gate-head.sh"
# fixture の配置自体を commit しておく（未追跡のままだと記録が DIRTY=yes になり、
# 見たいのは記録の正常経路なのに判定不能の経路を測ることになる）。
git_q -C "$SIM_REPO" add -A >/dev/null 2>&1
git_q -C "$SIM_REPO" commit -qm "sim layout" >/dev/null 2>&1
SIM="$WORK/sim-runner.sh"
{
  printf 'set -uo pipefail\n'
  printf 'SCRIPT_DIR="$1"\n'
  printf 'USING_DEFAULT_SCRIPTS="$2"\n'
  printf 'FAST_MODE="$3"\n'
  printf '_n="$4"\n'
  printf '_status="$5"\n'
  printf '_nfail="$6"\n'
  printf 'PASSED=()\n'
  printf '_i=0; while [ "$_i" -lt "$_n" ]; do PASSED+=("s${_i}"); _i=$((_i + 1)); done\n'
  printf 'FAILED=()\n'
  printf '_i=0; while [ "$_i" -lt "$_nfail" ]; do FAILED+=("f${_i}"); _i=$((_i + 1)); done\n'
  printf 'SKIPPED=()\n'
  printf 'NOT_RUN=(${SIM_NOT_RUN:-})\n'
  # 鮮度分類・必須 skip は環境変数で渡す（未設定なら空配列。語分割は意図どおり）
  printf 'STALE=(${SIM_STALE:-})\n'
  printf 'REQUIRED_SKIPPED=(${SIM_REQ_SKIP:-})\n'
  printf 'FAST_EXCLUDED=()\n'
  cat "$BLOCK"
  printf 'ff_record_gate_head "$_status"\n'
} > "$SIM"

SIM_REC="$WORK/sim-record"
rm -f "$SIM_REC"
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 1 3 pass 0 >/dev/null 2>&1
if [[ -f "$SIM_REC" ]]; then
  ok "既定一覧が通った実行は実際に記録を書く"
  contains "$SIM_REC" "COMMIT=$(git_q -C "$SIM_REPO" rev-parse HEAD)" "記録するのはランナーが在るリポジトリの HEAD"
  contains "$SIM_REC" "GATE=tests/run-all.sh" "記録に何を実測したかのラベルが入る"
  contains "$SIM_REC" "MODE=fast" "高速モードの実行は fast として記録される"
  contains "$SIM_REC" "RESULT=passed=3 failed=0 skipped=0 not-run=0 excluded=0" "記録に実行結果の要約が入る"
  contains "$SIM_REC" "STATUS=pass" "通った実行は STATUS=pass として記録される"
  # 記録がそのまま照合に使えること（記録側と照合側の形式が噛み合っていること）。
  # 照合は**記録を書いたリポジトリの中**で走らせる（実測対象の実在確認がそこを見る）。
  SIM_RC=0
  SIM_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" 2>&1)" || SIM_RC=$?
  [[ "$SIM_RC" -eq 0 && -z "$SIM_OUT" ]] && ok "書かれた記録は照合を無出力で通る（記録側と照合側が噛み合っている）" \
    || bad "書かれた記録の照合が exit ${SIM_RC} / 出力 ${SIM_OUT}（期待 0 / 無出力）"
else
  bad "既定一覧が通った実行で記録が書かれません"
  bad "（従属検査）記録の COMMIT を確認できません"
  bad "（従属検査）記録の GATE を確認できません"
  bad "（従属検査）記録の MODE を確認できません"
  bad "（従属検査）記録の RESULT を確認できません"
  bad "（従属検査）記録の STATUS を確認できません"
  bad "（従属検査）記録と照合の噛み合いを確認できません"
fi

# 記録の失敗が検証結果の失敗に化けないこと（警告文言の存在ではなく終了コードで測る）。
SIM_FAIL_RC=0
# 書けない先は、一時領域の通常ファイルを親に見立てたパスで作る（`/dev/null/…` は Windows の Git Bash では
# C:\dev\null\… として実在のディレクトリが作られ、作業機に副作用を残す。Issue `#2022`）
: > "$WORK/not-a-dir"
FF_GATE_RECORD_FILE="$WORK/not-a-dir/rec" bash "$SIM" "$SIM_REPO/tests" 1 1 3 pass 0 >/dev/null 2>&1 || SIM_FAIL_RC=$?
[[ "$SIM_FAIL_RC" -eq 0 ]] && ok "記録できなくても実行の終了コードは変わらない" || bad "記録失敗で rc=${SIM_FAIL_RC}（期待 0）"
# 書けたのに rc 0 の回（修正前の Windows）を緑にしない: 親が通常ファイルのまま残り、記録が無いことを見る
[[ -f "$WORK/not-a-dir" && ! -e "$WORK/not-a-dir/rec" ]] && ok "書けない先には何も作られない" || bad "書けない先の親が通常ファイルでなくなった、または記録が作られた"

rm -f "$SIM_REC"
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 0 0 pass 0 >/dev/null 2>&1
[[ ! -f "$SIM_REC" ]] && ok "pass が 0 件の実行は記録しない" || bad "pass 0 件で記録が書かれました"
FF_GATE_RECORD=0 FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 1 3 pass 0 >/dev/null 2>&1
[[ ! -f "$SIM_REC" ]] && ok "FF_GATE_RECORD=0 で記録を止められる" || bad "FF_GATE_RECORD=0 でも記録が書かれました"
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 0 2 pass 0 >/dev/null 2>&1
contains "$SIM_REC" "MODE=full" "全件実行は full として記録される"

# 同じコミットで後から赤くなった実行が、前回の緑の記録を**無効化**すること。
# 書かずに済ませると「一度通ったコミット」が「いま通るコミット」に化ける。
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 1 3 pass 0 >/dev/null 2>&1
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 1 0 fail 2 >/dev/null 2>&1
contains "$SIM_REC" "STATUS=fail" "赤い実行は STATUS=fail で記録を無効化する"
SIM_RC2=0
SIM_OUT2="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" 2>&1)" || SIM_RC2=$?
[[ "$SIM_RC2" -eq 2 ]] && ok "無効化された記録は一致として通らない（判定不能）" \
  || bad "STATUS=fail の記録で exit ${SIM_RC2}（期待 2）"
out_has "$SIM_OUT2" "直近のゲートが失敗しています" "無効化の理由を述べる"

# ゲート実行中に HEAD が動いた回は記録しない（終了時の HEAD は「一度も読んでいない
# ツリー」でありうる）。緑の記録だけが対象で、赤い無効化は HEAD が動いても行う。
rm -f "$SIM_REC"
FF_GATE_RECORD_FILE="$SIM_REC" FF_GATE_START_HEAD="$ABSENT" \
  bash "$SIM" "$SIM_REPO/tests" 1 1 3 pass 0 >/dev/null 2>&1
[[ ! -f "$SIM_REC" ]] && ok "ゲート実行中に HEAD が動いた回は記録しない" || bad "HEAD が動いた回に記録が書かれました: $(cat "$SIM_REC")"
FF_GATE_RECORD_FILE="$SIM_REC" FF_GATE_START_HEAD="$ABSENT" \
  bash "$SIM" "$SIM_REPO/tests" 1 1 0 fail 2 >/dev/null 2>&1
contains "$SIM_REC" "STATUS=fail" "HEAD が動いていても赤い実行は記録を無効化する"

# --- 明示引数の経路: 記録は残すが、全件緑へ**昇格しない形**で残す（Issue #892）---
# 記録ごと飛ばしていた頃は、名指し実行しか走らない収束経路（CHANGELOG footer 追従など）を
# 通った PR に「最後の全件記録 = 別コミット」だけが残り、鮮度照合が必ず赤くなった。
# 毎回無視するゲートは、そのうち本当の赤も無視される。
rm -f "$SIM_REC"
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 0 1 3 pass 0 >/dev/null 2>&1
if [[ -f "$SIM_REC" ]]; then
  ok "明示引数の実行も記録する（名指し実行しか走らない収束経路が必ず赤くなるのを防ぐ）"
  contains "$SIM_REC" "STATUS=partial" "明示引数の緑は partial として記録される（全件緑へ昇格しない）"
  contains "$SIM_REC" "MODE=explicit" "明示引数の実行はモード explicit として記録される（報告材料。判定には使わない）"
  contains "$SIM_REC" "SUITES=s0 s1 s2" "記録に実際に通った suite の一覧が入る"
  SIM_RC3=0
  SIM_OUT3="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" 2>&1)" || SIM_RC3=$?
  [[ "$SIM_RC3" -eq 2 ]] && ok "明示引数の記録は一致していても判定不能（マージは止めない）" \
    || bad "明示引数の記録の照合が exit ${SIM_RC3}（期待 2）"
  out_has "$SIM_OUT3" "s0 s1 s2" "照合の報告が何を検証したのかを名指しする"
else
  bad "明示引数の実行が記録しません"
  bad "（従属検査）明示引数の記録の STATUS を確認できません"
  bad "（従属検査）明示引数の記録の MODE を確認できません"
  bad "（従属検査）明示引数の記録の SUITES を確認できません"
  bad "（従属検査）明示引数の記録の照合結果を確認できません"
  bad "（従属検査）照合の報告内容を確認できません"
fi

# 明示引数の**赤い**実行は `fail` のまま記録する。`partial` へ落とすと、赤い実行が
# 前回の緑を無効化しそこねる（「一度通ったコミット」が「いま通るコミット」に化ける）。
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 0 1 0 fail 2 >/dev/null 2>&1
contains "$SIM_REC" "STATUS=fail" "明示引数の赤い実行は STATUS=fail で記録を無効化する（partial へ落とさない）"

# --- 赤がすべて鮮度分類で説明できる回の案内（Issue `#1893` / OBS-083）---
# 並行マージが続く間、全件ゲートを回し直すたびに同じ鮮度赤を踏む。赤が鮮度分類の suite だけで
# 説明できる回は「取り込んでその suite だけを名指しで回し直す」を案内する。ただし分類は suite 粒度の
# 「含む」判定なので、記録は案内の材料に留め、一致の根拠にはしない（照合は判定不能のまま）。
# 空振り検出（このブロックについての実測）: 鮮度分類が一部だけ・空（SIM は STALE を空配列で
# 定義する。未定義の経路は `:-` の既定で同じく空として読む）・旧記録・読めない値・別コミット・
# 汚れた木の回は、STALE_ONLY_FAILED が空または無視されて従来の案内へ倒れることを赤側の既定として
# 測っている。stale 判定を常に真にする変異はそれらが、常に偽にする変異は先頭ケースが赤にする。
stale_case() { # <label> <env...> -- SIM を fail 2 件で走らせ、照合出力を STALE_OUT / STALE_RC に残す
  local label="$1"; shift
  rm -f "$SIM_REC"
  env "$@" FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 1 0 fail 2 >/dev/null 2>&1
  STALE_RC=0
  STALE_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" 2>&1)" || STALE_RC=$?
}
stale_case all SIM_STALE="f0 f1"
contains "$SIM_REC" "STALE_ONLY_FAILED=f0 f1" "赤がすべて鮮度分類の回は、その suite 名を記録する"
[[ "$STALE_RC" -eq 2 ]] && ok "鮮度赤だけの記録も一致としては通らない（判定不能のまま）" \
  || bad "鮮度赤だけの記録で exit ${STALE_RC}（期待 2）"
out_has "$STALE_OUT" "鮮度赤だけです（f0 f1" "鮮度赤だけの回は理由でその suite を名指しする"
out_has "$STALE_OUT" "赤だった suite だけを" "取り込み後の名指し再実行を案内する"
out_has "$STALE_OUT" "verify.sh のパスで名指し" "名指しの渡し方（suite 名ではなく verify.sh のパス）を案内する"
case "$STALE_OUT" in
  *"ゲートを通してから記録を更新すること"*) bad "鮮度赤だけの回に全件ゲートの再実行を案内している" ;;
  *) ok "鮮度赤だけの回は全件ゲートの再実行を求めない" ;;
esac
# finish.sh は REASON の「部分実行」で RERUN_FULL_GATE=no を出す。鮮度赤だけの REASON がその語を
# 含むと、回し直す前の赤い記録がマージ可へ化ける。
STALE_REASON="$(printf '%s\n' "$STALE_OUT" | sed -n 's/^REASON=//p')"
case "$STALE_REASON" in
  *"部分実行"*) bad "鮮度赤だけの REASON が「部分実行」を含む（finish.sh が RERUN_FULL_GATE=no へ読み替える）" ;;
  "") bad "鮮度赤だけの回の REASON を読めません" ;;
  *) ok "鮮度赤だけの REASON は finish.sh の部分実行判定に当たらない" ;;
esac

# --checks none / passed / 不正値の分岐（Issue `#3010`）
STALE_NONE_RC=0
STALE_NONE_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" --checks none 2>&1)" || STALE_NONE_RC=$?
STALE_NONE_ACTION="$(printf '%s\n' "$STALE_NONE_OUT" | sed -n 's/^ACTION=//p')"
if [[ "$STALE_NONE_RC" -eq 2 ]] \
  && [[ "$STALE_NONE_ACTION" == *"通常 PR と同じモード"* ]] \
  && [[ "$STALE_NONE_ACTION" == *"通しで 1 回回し直す"* ]] \
  && [[ "$STALE_NONE_ACTION" != *"部分実行の記録になり"* ]] \
  && [[ "$STALE_NONE_ACTION" != *"ゲート全体を回し直さずに進める"* ]]; then
  ok "--checks none の鮮度赤は通常 PR と同じモードでの通し回し直しを案内し、部分再実行で進めると書かない"
else
  bad "--checks none の鮮度赤案内が不正（rc=${STALE_NONE_RC} action=${STALE_NONE_ACTION}）"
fi
STALE_PASSED_RC=0
STALE_PASSED_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" --checks passed 2>&1)" || STALE_PASSED_RC=$?
STALE_PASSED_ACTION="$(printf '%s\n' "$STALE_PASSED_OUT" | sed -n 's/^ACTION=//p')"
if [[ "$STALE_PASSED_RC" -eq 2 ]] \
  && [[ "$STALE_PASSED_ACTION" == *"赤だった suite だけを"* ]] \
  && [[ "$STALE_PASSED_ACTION" == *"PR の checks が全件成功していればゲート全体を回し直さずに進める"* ]]; then
  ok "--checks passed の鮮度赤は従来どおり部分再実行を案内する"
else
  bad "--checks passed の鮮度赤案内が変わった（rc=${STALE_PASSED_RC} action=${STALE_PASSED_ACTION}）"
fi
STALE_BAD_CHK_RC=0
STALE_BAD_CHK_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" --checks invalid 2>&1)" || STALE_BAD_CHK_RC=$?
if [[ "$STALE_BAD_CHK_RC" -eq 3 && "$STALE_BAD_CHK_OUT" == *"FRESHNESS=ERROR"* ]]; then
  ok "--checks に未知の値を渡すと exit 3（FRESHNESS=ERROR）で拒否する"
else
  bad "--checks の不正値を拒否できていない（rc=${STALE_BAD_CHK_RC} out=${STALE_BAD_CHK_OUT}）"
fi
STALE_EMPTY_CHK_RC=0
STALE_EMPTY_CHK_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" --checks "" 2>&1)" || STALE_EMPTY_CHK_RC=$?
if [[ "$STALE_EMPTY_CHK_RC" -eq 3 && "$STALE_EMPTY_CHK_OUT" == *"FRESHNESS=ERROR"* ]]; then
  ok "--checks に空文字列を渡すと exit 3（FRESHNESS=ERROR）で拒否する（passed 相当へ倒さない）"
else
  bad "--checks の空文字列を拒否できていない（rc=${STALE_EMPTY_CHK_RC} out=${STALE_EMPTY_CHK_OUT}）"
fi
STALE_DUP_CHK_RC=0
STALE_DUP_CHK_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" --checks none --checks passed 2>&1)" || STALE_DUP_CHK_RC=$?
if [[ "$STALE_DUP_CHK_RC" -eq 3 && "$STALE_DUP_CHK_OUT" == *"FRESHNESS=ERROR"* ]]; then
  ok "--checks の重複指定は exit 3（FRESHNESS=ERROR）で拒否する"
else
  bad "--checks の重複指定を拒否できていない（rc=${STALE_DUP_CHK_RC} out=${STALE_DUP_CHK_OUT}）"
fi
STALE_PR_CHK_RC=0
STALE_PR_CHK_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --print-record --record "$SIM_REC" --checks none 2>&1)" || STALE_PR_CHK_RC=$?
if [[ "$STALE_PR_CHK_RC" -eq 3 && "$STALE_PR_CHK_OUT" == *"FRESHNESS=ERROR"* ]]; then
  ok "--print-record と --checks の併用は exit 3（FRESHNESS=ERROR）で拒否する"
else
  bad "--print-record と --checks の併用を拒否できていない（rc=${STALE_PR_CHK_RC} out=${STALE_PR_CHK_OUT}）"
fi

stale_case partial SIM_STALE="f0"
contains "$SIM_REC" "STALE_ONLY_FAILED=" "STALE_ONLY_FAILED 行は値が無くても書かれる"
if grep -qE '^STALE_ONLY_FAILED=.+' "$SIM_REC"; then
  bad "鮮度で説明できない赤を含む回に suite 名を記録している: $(grep '^STALE_ONLY_FAILED=' "$SIM_REC")"
else
  ok "鮮度で説明できない赤が 1 件でもあれば記録しない"
fi
out_has "$STALE_OUT" "直近のゲートが失敗しています" "鮮度で説明できない赤を含む回は従来の案内のまま"

stale_case notrun SIM_STALE="f0 f1" SIM_NOT_RUN="x0"
if grep -qE '^STALE_ONLY_FAILED=.+' "$SIM_REC"; then bad "起動できなかった suite がある回に鮮度赤だけと記録している"; else ok "起動できなかった suite がある回は鮮度赤だけと記録しない"; fi
stale_case reqskip SIM_STALE="f0 f1" SIM_REQ_SKIP="y0"
if grep -qE '^STALE_ONLY_FAILED=.+' "$SIM_REC"; then bad "必須 skip がある回に鮮度赤だけと記録している"; else ok "必須 skip がある回は鮮度赤だけと記録しない"; fi
# 時間予算の赤（Issue `#3005`）が重なった回: 名指しの再実行は予算を判定しないので、鮮度赤だけと記録しない
stale_case budget SIM_STALE="f0 f1" TIME_BUDGET_FAILED=1
if grep -qE '^STALE_ONLY_FAILED=.+' "$SIM_REC"; then bad "時間予算の赤がある回に鮮度赤だけと記録している"; else ok "時間予算の赤がある回は鮮度赤だけと記録しない"; fi
# 時間予算の判定を FF_RUN_ALL_TIME_BUDGET=off で外した既定一覧の緑は、検証が欠けているので partial
rm -f "$SIM_REC"
env TIME_BUDGET_OPTED_OUT=1 FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 1 1 3 pass 0 >/dev/null 2>&1
contains "$SIM_REC" "STATUS=partial" "時間予算の判定を外した既定一覧の緑は STATUS=partial で記録する（照合の証拠にしない）"

# 旧記録（行が無い）と読めない値は従来の案内へ倒す（鮮度扱いへ倒さない）。
for STALE_MUT in drop 'f0;rm -rf x' 'f0  f1'; do
  stale_case legacy SIM_STALE="f0 f1"
  if [[ "$STALE_MUT" == drop ]]; then
    grep -v '^STALE_ONLY_FAILED=' "$SIM_REC" > "$SIM_REC.tmp" && mv "$SIM_REC.tmp" "$SIM_REC"
  else
    sed "s/^STALE_ONLY_FAILED=.*/STALE_ONLY_FAILED=${STALE_MUT}/" "$SIM_REC" > "$SIM_REC.tmp" && mv "$SIM_REC.tmp" "$SIM_REC"
  fi
  STALE_RC=0
  STALE_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" 2>&1)" || STALE_RC=$?
  if [[ "$STALE_RC" -eq 2 && "$STALE_OUT" == *"直近のゲートが失敗しています"* && "$STALE_OUT" != *"鮮度赤だけ"* ]]; then
    ok "STALE_ONLY_FAILED が「${STALE_MUT}」の記録は従来の案内へ倒れる"
  else
    bad "STALE_ONLY_FAILED が「${STALE_MUT}」の記録で鮮度扱いへ倒れた / exit ${STALE_RC}"
  fi
done

# 記録が別コミット（先端が進んだ）・汚れた木の回は、鮮度赤だけの案内を出さない。
stale_case othercommit SIM_STALE="f0 f1"
STALE_RC=0
STALE_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$ABSENT" --record "$SIM_REC" 2>&1)" || STALE_RC=$?
[[ "$STALE_OUT" != *"鮮度赤だけ"* && "$STALE_OUT" == *"直近のゲートが失敗しています"* ]] \
  && ok "記録のコミットがリモート先端と違う回は鮮度赤だけの案内を出さない" \
  || bad "別コミットの赤い記録から鮮度赤だけの案内を出した / exit ${STALE_RC}"
stale_case dirtyrec SIM_STALE="f0 f1"
sed 's/^DIRTY=.*/DIRTY=yes/' "$SIM_REC" > "$SIM_REC.tmp" && mv "$SIM_REC.tmp" "$SIM_REC"
STALE_RC=0
STALE_OUT="$(cd "$SIM_REPO" && bash "$CHECK" --remote-head "$(git_q -C "$SIM_REPO" rev-parse HEAD)" --record "$SIM_REC" 2>&1)" || STALE_RC=$?
[[ "$STALE_OUT" != *"鮮度赤だけ"* ]] && ok "DIRTY=yes の赤い記録は鮮度赤だけの案内を出さない（照合側の二重ガード）" \
  || bad "DIRTY=yes の赤い記録から鮮度赤だけの案内を出した"
# 記録器側: 汚れた木・走行中に HEAD が動いた回は分類そのものを空で書く。
DIRTY_REPO="$(new_repo stale-dirty)"
echo dirty > "$DIRTY_REPO/a.txt"
( cd "$DIRTY_REPO" && bash "$RECORD" --gate "tests/run-all.sh" --status fail --stale-only "f0" --record "$WORK/stale-dirty-rec" ) >/dev/null 2>&1
contains "$WORK/stale-dirty-rec" "DIRTY=yes" "（前提）汚れた木の記録は DIRTY=yes"
if grep -qE '^STALE_ONLY_FAILED=.+' "$WORK/stale-dirty-rec" 2>/dev/null; then bad "汚れた木の赤い記録に鮮度赤だけの分類を残した"; else ok "汚れた木の赤い記録は鮮度赤だけの分類を空で書く"; fi
( cd "$SIM_REPO" && bash "$RECORD" --gate "tests/run-all.sh" --status fail --stale-only "f0" --expect-head "$ABSENT" --record "$WORK/stale-moved-rec" ) >/dev/null 2>&1
contains "$WORK/stale-moved-rec" "STATUS=fail" "（前提）HEAD が動いた回も赤は無効化として書く"
if grep -qE '^STALE_ONLY_FAILED=.+' "$WORK/stale-moved-rec" 2>/dev/null; then bad "走行中に HEAD が動いた赤い記録に鮮度赤だけの分類を残した"; else ok "走行中に HEAD が動いた赤い記録は鮮度赤だけの分類を空で書く"; fi

# 記録器: 鮮度だけの赤という分類は赤い実行にしか載せない。
STALE_REC_RC=0
bash "$RECORD" --gate "tests/run-all.sh" --status pass --stale-only "f0" --record "$WORK/stale-pass-rec" >/dev/null 2>&1 || STALE_REC_RC=$?
[[ "$STALE_REC_RC" -ne 0 && ! -f "$WORK/stale-pass-rec" ]] && ok "記録器は緑の記録に --stale-only を受けない" \
  || bad "記録器が status=pass と --stale-only の組を受けた（rc=${STALE_REC_RC}）"

# 明示引数でも pass 0 件なら記録しない（SUITES= が空の部分記録を作らない）。
rm -f "$SIM_REC"
FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 0 1 0 pass 0 >/dev/null 2>&1
[[ ! -f "$SIM_REC" ]] && ok "明示引数でも pass 0 件の実行は記録しない" || bad "明示引数 + pass 0 件で記録が書かれました"

# 記録を止める逃げ道は経路で差別化しない。
FF_GATE_RECORD=0 FF_GATE_RECORD_FILE="$SIM_REC" bash "$SIM" "$SIM_REPO/tests" 0 1 3 pass 0 >/dev/null 2>&1
[[ ! -f "$SIM_REC" ]] && ok "FF_GATE_RECORD=0 は明示引数の経路にも掛かる" || bad "FF_GATE_RECORD=0 でも明示引数の実行が記録しました"

# ランナー本体を起動して配線ごと実測する（疑似 suite を 1 本だけ渡す）。SIM は記録
# ブロックだけを抜き出した隔離実行なので、引数・cwd・FF_GATE_START_HEAD の受け渡しは
# ここでしか測れない。この主張に検出力があるのは、ランナー自身が git 管理下に在るため
# （記録は `cd "$SCRIPT_DIR"` してから走るので、呼び出し元の cwd は関係しない）。
PSEUDO_DIR="$WORK/pseudo/pass"
mkdir -p "$PSEUDO_DIR"
printf '#!/usr/bin/env bash\necho PSEUDO-OK\nexit 0\n' > "$PSEUDO_DIR/verify.sh"
chmod +x "$PSEUDO_DIR/verify.sh"
PSEUDO_RECORD="$WORK/pseudo-record"
rm -f "$PSEUDO_RECORD"
RC=0
FF_DEV_TOOLKIT_STATE_DIR="$WORK/state" FF_GATE_RECORD_FILE="$PSEUDO_RECORD" bash "$RUNNER" "$PSEUDO_DIR/verify.sh" >/dev/null 2>&1 || RC=$?
if [[ "$RC" -eq 0 && -f "$PSEUDO_RECORD" ]]; then
  ok "明示引数の実行はランナー本体からも記録される"
  contains "$PSEUDO_RECORD" "STATUS=partial" "ランナー本体でも明示引数の緑は partial（名指しした suite だけの結果をマージの根拠にしない）"
  contains "$PSEUDO_RECORD" "MODE=explicit" "ランナー本体が明示引数をモード explicit として記録する"
  contains "$PSEUDO_RECORD" "SUITES=pass" "ランナー本体が実際に通った suite 名を記録する"
else
  bad "明示引数の実行がランナー本体から記録されません（rc=${RC} / 記録=$([[ -f "$PSEUDO_RECORD" ]] && echo あり || echo なし)）"
  bad "（従属検査）ランナー本体の記録の STATUS を確認できません"
  bad "（従属検査）ランナー本体の記録の MODE を確認できません"
  bad "（従属検査）ランナー本体の記録の SUITES を確認できません"
fi

# =============================================================================
echo "== D. 文書契約（SKILL / ワークフロー文書）=="
# =============================================================================

contains "$SKILL" "### 7. ゲート実測鮮度の照合（マージ直前）" "close-issue に鮮度照合の手順がある"
contains "$GATE_REF" "scripts/check-merge-freshness.sh" "手順が検査スクリプトを名指ししている"
contains "$FINISH" "check-merge-freshness.sh" "finish.sh precheck が検査スクリプトを呼ぶ"
contains "$FINISH" "照合直前に読み直す" "照合する先端をその場で読み直す（手順 1 からの経過中のドリフトを拾う）"
contains "$GATE_REF" "**ゲート実測の後**にリモートが先行していたこと" "--match-head-commit との窓の違いを述べている"
contains "$GATE_REF" "remote-tracking ref は前回 fetch 時点のスナップショット" \
  "比較の材料に remote-tracking ref を使わない理由が書かれている"
contains "$GATE_REF" "0 = 一致（無出力）" "終了コードの意味が手順に書かれている"
contains "$SKILL" "**2 で止めないのは意図的**" "判定不能でマージを止めない判断が明示されている"
contains "$GATE_REF" "判定不能は手順 8 の完了報告に必ず載せる" "判定不能を報告へ載せる義務がある"
contains "$SKILL" "ゲート実測鮮度: <手順 7 の FRESH_REPORT をそのまま貼る>" "完了報告テンプレートに鮮度の欄がある"
contains "$GATE_REF" "record-gate-head.sh" "実測対象が自己申告ではなく記録であることを述べている"
contains "$FINISH" "--print-record" "報告に実測の素性（ゲート名・モード）を載せる"
# 部分記録の導入で虚偽になった旧記述（「明示引数の実行は…記録しません」）が復活して
# いないこと。記録の説明が実体（明示引数 = 部分記録）を述べていることを直接見る。
contains "$GATE_REF" '`STATUS=partial`（部分実行）として記録されます' \
  "close-issue の記録説明が「明示引数は部分記録になる」旨を述べている"
# 上の一文だけだと、同じコミットに全件緑がある場合の実挙動（据え置き → exit 0）を
# 読み手が予測できない。操作者は「全件ゲート → 名指し 1 本」で exit 2 を予期して
# しまう（実際は exit 0）。例外は本文と配布文書の両方に要る。
contains "$GATE_REF" '同じコミットに全件緑（`STATUS=pass`）の記録が既にあるときは、部分実行で上書きしません' \
  "close-issue が同一コミットの pass 据え置きを例外として述べている"
contains "$WORKFLOW" "同じコミットに全件緑の記録が既にあれば、部分実行で上書きされない" \
  "配布 git-workflow が同一コミットの pass 据え置きを述べている"
# 判定不能の原因列挙。散文の側を名指しで見る（コード内コメントにも同じ語があるため、
# 前後を含めた形で拾わないと片方だけ古くなっても緑のままになる）。
contains "$GATE_REF" "直近のゲートが赤い / 記録が部分実行である" \
  "close-issue の判定不能 原因列挙に部分実行が入っている"
contains "$GATE_REF" "記録が無い / 別ブランチの記録 / 汚れた木で測った" \
  "close-issue の判定不能 原因列挙に別ブランチの記録が入っている"
contains "$GATE_REF" '記録の `BRANCH` が現在の名前付きブランチと異なる場合は、コミット照合より前に **`UNDETERMINED`（exit 2）**' \
  "close-issue が別ブランチの記録をコミット比較前に分離することを述べている"
# 実際に「マージを止める」のは finish.sh precheck の case 節である（check-merge-freshness.sh の
# exit 1 ではない）。散文の針だけだと `1)` から exit 1 を落としても全部緑のままなので、節を
# 切り出して分岐の実体を見る（tests/finish D2 が同じ分岐を実走でも見る）。
CASE_BLOCK="$WORK/skill-case.txt"
LC_ALL=C awk '
  /^[[:space:]]*case "\$\{FRESH_STATUS\}" in$/ { grab = 1 }
  grab { print }
  grab && /^[[:space:]]*esac$/ { exit }
' "$FINISH" > "$CASE_BLOCK"
CASE_LINES="$(LC_ALL=C awk 'END { print NR + 0 }' "$CASE_BLOCK")"
if [[ "$CASE_LINES" -ge 10 ]]; then
  ok "手順 7 の分岐を切り出せる（${CASE_LINES} 行）"
else
  bad "手順 7 の分岐を切り出せません（${CASE_LINES} 行）"
fi
contains "$CASE_BLOCK" "exit 1" "不一致の分岐がマージを止める（exit 1）"
contains "$CASE_BLOCK" "exit 2" "検査不成立の分岐が停止する（exit 2）"
contains "$CASE_BLOCK" "FRESH_REPORT=" "各分岐が報告用の文字列を残す"
# 判定不能の報告は ACTION だけでは閉じない。部分実行の ACTION は「上に名指しした
# suite で…」と REASON を指すため、REASON を落とすと報告の中で指す先が消える。
# 「FRESH_REPORT= がある」だけの針は REASON の脱落を素通しするので、報告文字列が
# REASON を実際に載せていることを見る。
contains "$CASE_BLOCK" 'FRESH_REPORT="⚠️ 判定不能 — ${FRESH_REASON}' \
  "判定不能の報告が ACTION だけでなく REASON も載せる"
contains "$FINISH" '「全件実行で通した」と読ませないため' "高速モードの記録を全件実行と読ませない意図が書かれている"
# 共有生成器 ff_merge_emit の第三引数へ、鮮度照合した先端 REMOTE_HEAD を渡す。
# 引用方式の回帰は tests/close-issue-shell-quote が見る。この針は実際の生成器呼出しと
# 第三引数の契約を見る。
contains "$FINISH" 'ff_merge_emit "$PR_NUMBER" "$TARGET_REPO_URL" "$REMOTE_HEAD"' "merge コマンドの生成が照合した先端を使う"

contains "$WORKFLOW" "ff-dev-toolkit-merge-freshness-contract:start" "git-workflow に鮮度ゲートの契約ブロックがある"
contains "$WORKFLOW" "check-merge-freshness.sh" "git-workflow が検査スクリプトを名指ししている"
contains "$WORKFLOW" "未実測のコミットまで畳み込む" "squash merge が未実測を畳み込むことを述べている"
contains "$WORKFLOW" "3 = 検査不成立（停止する）" "終了コードの意味が配布文書にも書かれている"
# 終了コードの意味は 3 箇所（check-merge-freshness.sh ヘッダ / close-issue SKILL /
# 配布 git-workflow）に複製されている。部分記録の扱いを片方だけ直すと drift する。
contains "$WORKFLOW" "部分記録は一致していても exit 2" \
  "git-workflow の鮮度契約ブロックに部分記録 → exit 2 が入っている"
contains "$WORKFLOW" "ff-dev-toolkit-merge-freshness-contract:end" "鮮度ゲートの契約ブロックが閉じている"
contains "$WORKFLOW" 'case "${FRESH_STATUS}" in' "配布スニペットが終了コードを分岐する（出力の有無で判断させない）"

# ステップ2 の引き取り規定（配布物側）。ここが消えると、cloud セッション由来の
# ブランチを引き取った回に並行 push の存在自体が読み手へ伝わらない。
INHERIT_NEEDLES=(
  "ff-dev-toolkit-inherited-branch-contract:start"
  "ff-dev-toolkit-inherited-branch-contract:end"
  "そのセッションはまだ動いている可能性がある"
  "Claude-Session:"
  "--force-with-lease"
  "force-push で押し切らない"
  "non-fast-forward"
)
for _n in "${INHERIT_NEEDLES[@]}"; do
  contains "$WORKFLOW" "$_n" "配布 git-workflow の引き取り規定: ${_n}"
done

if [[ -f "$DEPLOYMENT" ]]; then
  for _n in "${INHERIT_NEEDLES[@]}"; do
    contains "$DEPLOYMENT" "$_n" "リポジトリ側 DEPLOYMENT の引き取り規定: ${_n}"
  done
  contains "$DEPLOYMENT" "check-merge-freshness.sh" "リポジトリ側 DEPLOYMENT が照合の実体を名指ししている"

  # 針の列挙だけだと、6 本に掛からない文が片側で書き換わっても緑のままになる。
  # マーカー間を切り出して **byte 一致**まで見る（この repo で `…-contract:start`
  # マーカーが意味するのはブロック単位の同期。plugin-root-contract と同じ流儀）。
  # サイト固有の案内（どちらの文書から照合の実体へ導くか）はブロックの外に置く。
  GW_BLOCK="$WORK/inherit-workflow.txt"
  DP_BLOCK="$WORK/inherit-deployment.txt"
  sed -n '/ff-dev-toolkit-inherited-branch-contract:start/,/ff-dev-toolkit-inherited-branch-contract:end/p' "$WORKFLOW" > "$GW_BLOCK"
  sed -n '/ff-dev-toolkit-inherited-branch-contract:start/,/ff-dev-toolkit-inherited-branch-contract:end/p' "$DEPLOYMENT" > "$DP_BLOCK"
  GW_LINES="$(LC_ALL=C awk 'END { print NR + 0 }' "$GW_BLOCK")"
  if [[ "$GW_LINES" -lt 5 ]]; then
    bad "引き取り規定のブロックを切り出せません（${GW_LINES} 行）— マーカーの変更時はこの検査を追随させること"
  else
    ok "引き取り規定のブロックをマーカーで切り出せる（${GW_LINES} 行）"
  fi
  if cmp -s "$GW_BLOCK" "$DP_BLOCK"; then
    ok "配布物と本リポジトリの引き取り規定ブロックが byte 一致（文言ドリフトの機械照合）"
  else
    bad "引き取り規定ブロックが両文書で食い違っています: $(diff "$GW_BLOCK" "$DP_BLOCK" | head -5 | tr '\n' ' ')"
  fi
elif [[ -f "$ROOT/docs/04-quality/TESTING.md" ]]; then
  # docs/ を持つ配置なのに DEPLOYMENT.md だけ無いのは、配置差ではなく消失。
  # ここを一律 skip にすると、正本を消す・改名する・FF_DOCS_REPO_ROOT が環境に
  # 残っている、のいずれでも検査が黙って減って緑になる。
  bad "リポジトリ側 docs/ はあるのに ${DEPLOYMENT} がありません（引き取り規定の正本が消えています）"
else
  echo "  · リポジトリ側 docs/ が無い配置のため D のリポジトリ側検査は対象外"
fi

# =============================================================================
if gate_skill_result="$(bash "$SCRIPT_DIR/project-verify-gate.sh" 2>&1)" &&
   [[ "$gate_skill_result" == *'Project quality gate handoff checks passed.'* ]]; then
  ok "品質ゲートスキルの実体の受け渡しと失効時停止"
else
  printf '%s\n' "$gate_skill_result" >&2
  bad "品質ゲートスキルの実体の受け渡しと失効時停止"
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "✗ merge-freshness: ${FAIL} 件失敗（pass ${PASS} 件）" >&2
  exit 1
fi
echo "✓ merge-freshness: 全 ${PASS} 件 pass"
exit 0
