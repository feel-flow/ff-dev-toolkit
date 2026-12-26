#!/usr/bin/env bash
# /pre-commit-check 手順 8 の一括判定（tests/lib/precommit-suites.sh の precommit_suites_scan）を隔離 git fixture で叩く。
# 実行ビット・断片・SKILL 容量・skip 理由行の lib は別 suite の precommit-exec-bit が測る（Issue `#3411` で分けた。
# 一括判定のケースだけで CPU 時間の半分を超え、足すと時間予算を超えるため）。
#
# 固定表の一括判定（tests/lib/precommit-suites.sh の precommit_suites_scan。Issue `#3027`）は precommit-suites-cases.sh で、
# 判定器（種別 F・H・SKILL 容量）と固定表の suite を制御ファイルで振る舞いを変える stub に差し替えて測る:
#  PS1. hooks/*.sh と既存 tests/<名>/verify.sh → B・C・J の 6 suite（AC1）/ M だけでは G を足さない / 種別 I へ suite 名を渡す
#  PS2. staged が空 → 対象なし、SKILL 容量・fixture consumer・skip 理由行の判定器は呼ぶ（AC2）/ 判定器 F・H の run を拾う /
#       容量超過は rc=1 / 判定器の rc=2・判定行の欠落・lib 不在は rc=2（「対象なし」と要約しない）
#  PS3. --run: 1 本の非 0 は rc=1 で名指し残りも回す / suite 全体の skip は rc=2 で名指す（AC3）/ 字下げの部分 skip は PASS
#       （MSYS では実行できなかった）/ run-all の rc=2 は実行できなかった・他の rc=2 は赤 / 赤と skip の混在は rc=1 /
#       実行中（一覧の収集後の判定器の実行中を含む）に index が変わったら rc=2 / suite 不在は実行できなかった
#  PS4. 手順 6 の一致確認: 食い違うパスを名指して rc=2、--run は suite を回さない
#  PS5. 種別 A（skills/**/*.md）・D（docs/ の削除・.version-claims）・E（断片。README は除く）・G（新規 verify.sh）
#  PS6. 種別 I: コメントだけ・コメントだけの helper の削除・除外名簿・tests/lib・削除した suite は渡さない / shell 以外
#       （# 行だけ・削除も）と #! と heredoc 本文（数字の区切り語も）の # 行の変更は渡す / 除外名簿の不在・未閉・0 件は rc=2 /
#       除外名簿は index から読む / 公開 checkout は適用外 / 壊れた配置は rc=2 / 配置は index で判定する（sparse checkout）
#  PS7. --run の種別 I: staged を固めた一時 commit の worktree（node_modules はコピー）で suite 名を渡して回し、回した後に
#       worktree を外して ref を動かさない / stage していない内容は入らない / public-layout 自身の検査不成立・rc=2・合成配置の
#       suite 全体の skip・完了行の欠落は実行できなかった / public-layout の赤は対象 suite が「検査不成立」を出していても FAIL /
#       2 suite を空白区切りで渡す / commit.gpgSign が有効でも一時 commit を作る / node_modules が無ければ実行できなかった
#  PS8. 不明な引数・リポジトリ外は rc=2 / tests を持たないリポジトリは対象なし / 判定の無い種別は rc=2 / 未解決の衝突は rc=2
#  PS9. 対の selftest 統合（実物 precommit-selftest-pairs.sh 使用）: consumer のみ stage で一覧へ含める / 期待件数ずれは FAIL(rc=1) /
#       対なしは不変 / G との重複は G,selftest で 1 回実行 / 部分 SKIP・実行前後の consumer・対改変・awk ログ判定異常・
#       メタ文字クォート・未 stage 編集/未追跡/未 stage 削除・lib 不在・契約外行/..・--raw 取得異常（fail/malformed/conflict）は rc=2
# 空振り検出: 一括判定は、判定器の rc=2（staged が空の回を含む）・判定行の欠落・lib 不在・除外名簿の不在/未閉/0 件・一致確認の不一致・判定の無い種別・実行中の index の変化の入力で「対象なし」へも緑へも倒さず rc=2 を返す（staged が空で判定器がすべて none の回は rc=0 の「対象なし」）。判定器を変異させた 26 種がすべて赤（種別 I の常時 none 化で 1c/1d/7 系、shell 以外もコメント判定へ回すと 6c2、#! をコメント扱いすると 6f、heredoc を追跡しないと 6m、除外名簿を作業ツリーから読むと 6j、除外を通さないと 6b、0 件の名簿を許すと 6i、public-layout を作業ツリーで回すと 7b/7g、一時 worktree を外さないと 7c、public-layout 自身の検査不成立を赤にすると 7d、ログ全体から「（検査不成立）」を探すと 7h、合成配置の suite 全体の skip を見ないと 7i、完了行が無くても PASS にすると 7j、index の tree を照合しないと 3j、MSYS の判定を常に偽にすると 3d2、suite 全体の skip を PASS にすると 3c/3d2/3g、字下げの skip を全体の skip にすると 3d、run-all の rc=2 を赤にすると 3e、判定器の rc=2 を対象なしへ倒すと 2g/2i/2j、未検査を「対象なし」と要約すると 2g、一致確認を外すと 4/4b、staged が空で判定器を呼ばないと 2b〜2j、D を ACMR で判定すると 5b、E で README を除かないと 5e、G を ACMR で判定すると 1b/1d）。追加の 4 種のうち 3 種も赤（数字の heredoc 区切り語を認識しないと 6m2、配置を作業ツリーで判定すると 6o、index の tree を一覧の収集後に固めると 3k）。一時 commit の --no-gpg-sign を外す変異は 7m が緑のまま — git 2.49.0 の commit-tree は commit.gpgSign を見ないので等価（明示は害が無いので残す）。無変異の対照は 71 件 pass（2026-11-26 実測）。
# 依存の宣言と時間予算（Issue `#3411`）は depends-budget-cases.sh で測る。D1〜D3 と B1・B2 は判定 CLI の実物、ほかは stub:
#  D1〜D3. 宣言に無い参照・余りの宣言・コメントに足したファイル名・消したファイルへの宣言を、suite 名とパスを名指して rc=1
#       / 照合の相手は index の写し: add し忘れた参照先は赤にし、stage していない別の suite の書きかけでは赤にしない
#  D4. tests/ の外の修正だけなら呼ばない / どこかでファイルを足した回と tests/lib/ の修正では呼ぶ / sparse checkout でも照合する
#  D5〜D8. 要約の行が無い・宣言 0 件・rc と件数の食い違い・異常終了・CLI の不在・手順 6 の不一致・照合中の index の変化は rc=2 /
#       違反は --run と --light でも rc=1
#  D9. 公開 checkout では照合しない（適用外と出す）
#  B1・B2. 上限を超えた suite は単独の測り直しの後に、名前・上限・実測を出して rc=1 / 上限内は rc=0
#  B3・B4. 一覧だけなら測らず「未測定」と出す / --light は測るだけで固定表を回さない / --run は両方 / 時間予算だけの超過も rc=1
#  B5. 失敗・丸ごと skip・時間を読めない・判定した本数の不一致・judge の rc=2・測定中の index の変化・測る suite の中の
#       stage していない変更・budget.sh の stage していない変更は rc=2 / 一部だけ skip した suite は Git Bash でも測れたものとする / 一部だけ測れた回は ok と出さない
#  B6・B7. 上限が 60 秒を超える suite と行の無い suite は測らずに名前を出す / コメントだけ・削除・hook・tests/lib/ の変更では 1 本も測らない
#  B8・B9. 軽量手順で扱えない種別がある --light は rc=2 / 上限は index の基線から引き、基線の不在と @default-limit の欠落は rc=2
# 空振り検出: 依存の宣言と時間予算は、無変異 157 件 pass に対し、実装を入れる前の版で D・B の全ケースが赤（50 件）。照合を呼ばない・契機を片方だけにする・要約の行/宣言 0 件/rc と件数の一致/CLI の不在を見ない・作業ツリーで照合する・公開 checkout でも照合する・対象なしで抜ける前に index を見ない・食い違いや超過や測れない回を緑へ倒す・測る上限を 59/61 にする・行の無い/コメントだけの/削除した suite を測る・基線を作業ツリーから読む・失敗や skip や空の時間を測れたことにする・較正の差し替えや MallocSpaceEfficient を渡す・測り直しを外す/待たせる・判定した本数や judge の rc=2 を見ない・--light か --run で測らない・--light で固定表を回す/種別を見ない・sparse checkout の展開対象外を写しに入れない・suite や budget.sh に stage していない変更があっても測る・部分 skip を全体の skip と読む など 46 の変異もすべて赤（各 rc=1、bash 構文 rc 0）。無害なコメントの追記は緑（2026-12-26 macOS / bash 3.2 実測）。
# 次の 3 行と、上の一括判定の行の件数は、precommit-exec-bit から分ける前の実測（Issue `#3411`。ケースはそのまま移した）。
# 空振り検出: 対の selftest 統合（Issue `#3194`、対照 261/0）。precommit-suites.sh の selftest_pairs_list 呼び出しを外す変異は PS 9a〜9d7b・9d5 の 21 件以上が赤（rc=1）、判定エラー（rc=2）を none（rc=1）へ倒す変異は PS 9d1〜9d6・9d5 が赤（rc=1）、precommit-selftest-pairs.sh の接尾辞を -invalid へ変える変異は PS 9a〜9d6 が赤（rc=1）。対が導出されない異常入力（diff --cached --raw の失敗・書式不正・短縮 OID・未解決衝突・lib 不在・件数不一致・契約外行/..・未 stage 編集/未追跡/未 stage 削除・実行前後の consumer/対改変・skip 判定 awk 失敗・CRLF/stderr 連結 SKIP）はいずれも rc=2（2026-12-07 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: 固定表の種別 C から repository-test-contracts を外す変異で、プラグイン外の shell のみを stage した PS 1e を含む 6 件が赤（無変異 235 件 pass、2026-11-29 macOS）。
# 空振り検出: 種別 J（Issue `#3228`。run-all を、種別 C に当たり staged（ACDMRT）にプラグイン ff-dev-toolkit の中のパスがある回だけに当てる）は無変異 270/0。J を常に偽にする変異で PS 1・1d・1g×3・1h・1h3・1h4・3 系など 19 件、C に当たる条件を外す変異で 1h2・5 の 2 件、C に当たれば当てる（位置を問わない）変異で 1e2・1f の 2 件、中の *.sh だけに限る変異で 1h・1h3・1h4 の 3 件、削除と種別変更を数えない（ACMR）変異で 1h3・1h4 の 2 件、種別変更だけを数えない（ACDMR）変異で 1h4 の 1 件、接頭辞の末尾 / を外す変異と先頭固定を外す変異でそれぞれ 1f の 1 件が赤（各 rc=1。2026-12-10 macOS / bash 3.2 実測、各変異の bash 構文 rc 0）。外だけの回は run-all の不在に加えて C の 2 行と件数（run 2 / ran 2 本）を同じ回に要求し、出力が空の回を緑にしない。
#
# 一時領域と git が無い環境では skip せず赤で止める（本 suite の検出力は fixture にしか無い）。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: tests/lib/git-fixture.sh tests/lib/precommit-suites.sh tests/lib/precommit-selftest-pairs.sh
# run-all-depends: scripts/lib/wsl-notice.* tests/changed-select/select.sh tests/time-budget/budget.sh
# run-all-not-depends: /oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml fixture に作る同名ファイル（実物は読まない）
# run-all-not-depends: /README.md fixture のリポジトリに作るファイルの名前
# run-all-not-depends: /changelog.d/README.md fixture のリポジトリに作るファイルの名前
# run-all-not-depends: /oss/ff-dev-toolkit/README.md fixture のリポジトリで stage するパスの名前
# run-all-not-depends: /scripts/sync-dev-toolkit-to-public.sh fixture に作る同名ファイル（実物は読まない）
# run-all-not-depends: tests/time-budget/baseline.tsv 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/lib/precommit-skip-line.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/lib/skill-byte-guard.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/run-all/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/public-layout/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/lib/precommit-git-fixture.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/sync-forbidden-patterns/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/adapter-env-isolation-selftest/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/shellcheck/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/repository-test-contracts/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: mcp/package.json 一括判定の fixture のリポジトリに作るファイルの名前
# run-all-not-depends: mcp/.gitignore 一括判定の fixture のリポジトリに作るファイルの名前

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=../lib/git-fixture.sh
. "$TESTS_DIR/lib/git-fixture.sh"

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }
has_line() { grep -Fqx -- "$2" <<<"$1"; }
has_text() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }

if ! command -v git >/dev/null 2>&1; then
  echo "✗ precommit-suites: git が見つかりません（fixture を作れないので判定できません）" >&2
  exit 1
fi
if _mktemp_out="$(mktemp -d 2>&1)" && [ -d "$_mktemp_out" ]; then
  TMP="$_mktemp_out"
else
  echo "✗ precommit-suites: 一時ディレクトリを作成できません: ${_mktemp_out}" >&2
  exit 1
fi
# 途中死を沈黙させない（rc=0 なのに最後まで到達していない回を赤にする）
FF_REACHED_END=0
_exit_guard() {
  _rc=$?
  rm -rf "$TMP"
  if [ "$_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ precommit-suites: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_rc"
}
trap _exit_guard EXIT

# 同じ初期状態は suite の私有 TMP に 1 回だけ作り、ケースごとに .git も含めて独立に複製する
copy_fixture() {
  local src="$TMP/$1" dst="$TMP/$2"
  [ ! -e "$dst" ] && [ ! -L "$dst" ] && cp -R "$src" "$dst" && [ -d "$dst/.git" ] || return 1
  printf '%s' "$dst"
}
ff_git_fixture_init "$TMP/seed-init" >/dev/null || { echo "✗ precommit-suites: fixture を初期化できません" >&2; exit 1; }
: >"$TMP/seed-init/README.md"
git -C "$TMP/seed-init" add README.md
git -C "$TMP/seed-init" commit -q -m init
new_repo() { copy_fixture seed-init "$1"; }

echo "== /pre-commit-check 固定表の一括判定（precommit_suites_scan） =="
PRECOMMIT_SUITES_CASES_REACHED=0
# shellcheck source=precommit-suites-cases.sh
. "$SCRIPT_DIR/precommit-suites-cases.sh"
run_precommit_suites_cases
if [ "$PRECOMMIT_SUITES_CASES_REACHED" -ne 1 ]; then bad "固定表の一括判定caseが末尾へ到達していません"; fi

echo
echo "== 依存の宣言と時間予算（Issue \`#3411\`） =="
DEPENDS_BUDGET_CASES_REACHED=0
# shellcheck source=depends-budget-cases.sh
. "$SCRIPT_DIR/depends-budget-cases.sh"
run_depends_budget_cases
if [ "$DEPENDS_BUDGET_CASES_REACHED" -ne 1 ]; then bad "依存の宣言と時間予算のcaseが末尾へ到達していません"; fi

echo "precommit-suites: passed=${PASS} failed=${FAIL}"
FF_REACHED_END=1
[ "$FAIL" -eq 0 ]
