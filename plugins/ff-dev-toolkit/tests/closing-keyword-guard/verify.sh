#!/usr/bin/env bash
# 空振り検出: 末尾 LF を保持する前は 32 KiB の説明に LF を加えた 32,769 バイトの入力でも出力 0 バイト。保持後は上限超過を通知する。
# 空振り検出: 長文ケース追加時、8 KiB で打ち切る旧 hook では引用・コメント・heredoc、後続マージの判定と照会、本文末尾の抵触、件名と本文の合計とコマンドの境界で 9 件失敗（502 件成功、rc=1）。
# 空振り検出: MSYS/Cygwin 遅延照会ケース（Issue `#3196`、delay_win=1.1s / delay_linux=1.5s、対照 500/0）。hook 本体の msys/cygwin MC_GH_ALARM を 1 秒へ戻す変異は 497/3（MSYS・Cygwin 1.1 秒ケースと時間枠通知が赤、rc=1）、他 OS の MC_GH_ALARM を 3 秒へ緩める変異は 499/1（linux-gnu 1.5 秒打ち切りのみ赤、rc=1）、delay_win へ +1.5 秒の負荷遅延を足した 2.6 秒入力は 500/0（rc=0）で通過（2026-12-07 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: R2 wrapper subsetは79/0、修正前hookは37/42。cwdの外部実行条件を単独反転すると47/32、lookup非実行判定を除くと69/10、option引数を消費しないと76/3、実行位置indexを失うと75/4で赤。wrapper対象集合空は46/1、hook同名空は1/1（2026-10-22 macOS実測、全変異構文rc0。2repo極性・非実行/外部wrapperの後続を明示repoで救済しない陰性を含む）。
# 空振り検出: prefix保全追加後のcontext/供給源subsetは78/0。先頭prefixの未確定保全条件を単独反転すると66/12、実行語未確定の保全だけを除くと75/3、追加前hookは66/12で赤。遷移集合空は29/1、同名case関数空は0/1（2026-10-22 macOS実測、全変異構文rc0。確定prefix・無関係export・echoと明示repoの隣接陰性も含む）。
# 空振り検出: round1のcontext/供給源subsetは54/0。遷移集合を空にすると17/1、case helper不在/空/同名空関数は各0/1。旧hookは18/36、cwd先行保全除去41/13、環境walk除去33/21、環境gate無効35/19、明示repo条件反転34/20、供給源filter除去52/2、表示失敗でdenyを落とすと53/1で赤（2026-10-22 macOS実測、全変異構文rc0）。
# 空振り検出: merge hook追加層は57/0。case helperの不在/不可読/空と関数不在/空集合は各0/1、hook/shared helper/lexer各3形は各1/1で赤。keyword集合空は33/24、INSPECTED=0は35/22、共有関数不在/同名空は27/30・37/20（2026-10-22 macOS実測、全変異構文rc0・依存故障なし）。
# 変異検出: 同追加層の独立変異18件は全rc1。判定無効・差集合無効・明示body無視・空subject・全体ACK・通知除去・復旧body交換・最初のみ・照会上限除去は赤18/1/6/1/1/21/1/2/1件。wrapper通知除去は2件、別pathgh/command/body-file/message/応答/Refs/復旧反復/gh時間の各境界を戻すと各1件赤（2026-10-22実測）。
# 時間境界: stdin+stub ghの実hookで通常0.44s、1MiB metadata0.49s、64KiB command通知0.03s、累積timeout4.23s、1MiB+6KiB literal+2PR+0.8sの4照会で2個目deny4.34s。旧上限なしの64KiBは18.14sで不採用、最終版は各照会1秒/計4回と固定入力・復旧上限で通知へ戻す（Issue `#2377` 以降、MSYS / Cygwin だけ各照会3秒・最初の照会から8秒、他の OS は各照会1秒で、最初の照会から5秒の枠は4回の照会を切らない）。実gh merge/native発火の測定ではない。
# 変異検出: gh 照会の上限（Issue `#2377`。2026-10-27 WSL 実測、基準 377 件緑）。MSYS / Cygwin の上限を他の OS と同じ各 1 秒へ戻すと MSYS と Cygwin の 2 秒の照会の 2 件が赤、時間枠の判定を外すと時間枠の通知の名指しと戻り時間の 2 件が赤。引用も展開も含まない語の速い経路（mc_literal_var）の結果を変えると 91 件が赤。
# 空振り検出: 抽出先 scripts/lib/finish-precheck.sh を空にすると必須ファイル非空の確認で rc1 になる（2026-10-22 実測。入口に名前だけが残っても参照抽出を検査したことにしない）。
# 空振り検出: 終端フェンス 0..3 space 制限を旧 `sub(/^[ \t]*/, ...)` へ戻す変異と段落先読みを旧 `!in_comment` へ戻す変異は各 rc 1（基準 500 件緑、M1/M2 KILLED。2026-11-21 macOS 実測）。
# 空振り検出: mc_stop の本体を return 0 だけにすると（関数名は残し、MC_STOP_REASON も同じセグメントの ACK 通知も出さない）、未解決変数・env/command option・path gh・先行 cwd・代入と先行 cd・global flag・別セグメントの ACK・timeout wrapper・cwd/環境の遷移・wrapper 後続・GH_HOST・引用した pr の未解決変数・builtin と grouping の先行 cd・bash -c・bash -lc・bash -c の複文・bash -o の後続・squash の未知 flag の停止検査 61 件が赤になる（363 件成功、suite rc=1。2026-10-31 macOS 実測。説明文字列・別サブコマンドの引数・引用した pr の照会・bash -lc の echo・複文 echo・bash -o の説明文字列は緑のまま）。
# 空振り検出: Issue `#2599` の例外の文言更新を 2 回目に送る検査 15 件（基準 439 件緑）。ac-judgement.md の新しい節をアンカーごと消すと 11 件、節の見出しだけを変えると 10 件、SKILL.md 手順 5 の「（例外は 5b）」と 5b の順序・リンクを元へ戻すと 2 件、順序の文を 5b から 5a へ移すと 1 件、弱める書き換えの禁止から経路の限定を外す・2 回目の範囲からスコープ変更の削除と追加を外す・送らずに止めた回の扱いを消す・report.md の「AC 文言の更新」の行を消すとそれぞれ 1 件が赤になり、report.md を空にすると必須ファイルの確認で中断する（2026-11-06 WSL 実測）。
# 空振り検出: Refs 運用の判定（基準 467 件緑）。判定の節の見出しを変えてフェンスを抜き出せなくすると赤、印の正規表現をチェック済みも数える形・文中の語にも当たる形・字下げを拒む形へ変えるとそれぞれ赤、本文をパイプで grep -q へ渡す形は pipefail と大きな本文の検査で赤、gh の失敗を飲む形・別の Issue を読む形・Refs と Closes を取り違える形もそれぞれ赤、`fix(#N):` を抵触へ倒す検査器と全角括弧が続く `Refs #N（…）` を読めない抽出器も赤になる。bundle の子の扱い・複数 Refs の書き方・gh の無いホストの経路を消す変更も赤。等価な printf への置換と文言の言い換えは緑のまま（2026-11-08 macOS 実測。mutation-harness 29 件で期待 red 27 件を検出、SURVIVED 0）。
# 空振り検出: MERGE_COMMAND 単独実行と PR なし検証完了 close の節スコープ針（基準 491 件緑）。SKILL / merge-gate の単独呼び出し・読み戻し分離、prless-close 参照・ISSUE_NUMBER 正規化・open PR 照会・既 CLOSED 停止・sub_issues 確認・0 件時スキップ・diff 判定器・sed 禁止・rc 分岐・FRESH_UPDATED_AT・marker・1 件上書き / 2 件以上重複停止・--reason completed・stateReason・404 と API 失敗区別の 20 変異が各 1 件 red（490/1・rc=1）で detected、無害コメント 1 件は green-ok（2026-11-14 macOS 実測、mutation-harness 19 red + 1 green 緑、および FRESH_UPDATED_AT replace-all 単独 1 件 detected、SURVIVED 0 / FALSE-POSITIVE 0）。
# 変異検出: 引用・散文中の Closes 分離（基準 495 件緑）。merge-message.sh の CLOSES_RAW から P / Q を除外する条件を外して D || P || Q へ戻す単独変異で、judge_refs_sets 3 件と merge hook 引用内 Closes の計 4 件が赤（491/4、rc=1）になる（2026-11-21 macOS 実測）。
# 変異検出: マージでないことが明らかな操作の判定（Issue `#3316`）は、判定を外す（MC-CLEAR-M1）と PR の状態照会へ通知が戻り、コマンド置換の中を見ない（MC-CLEAR-M2）と
#   置換に隠れた gh pr merge の通知が消え、単語分割する値を許す（MC-CLEAR-M3）と曖昧な global flag の通知が消え、ブレース展開を 1 語とみなす（MC-CLEAR-M6）と展開後の gh pr merge の通知が消える。どれも suite の中で毎回写しへ当てる（2026-12-24 macOS 実測）。
# 空振り検出: 同判定の集合は「明らか」28 件（無出力）と「曖昧」41 件（通知が残る）の両側を件数つきで固定する。直す前の hook では計 62 件が赤になった（2026-12-24 macOS 実測）。
# 空振り検出: 同判定が起動する字句解析の上限（32 回）を外す（MC-CLEAR-M8）と、区間が多い入力を最後まで調べて通知が消える。語と区間の上限（512 個）を外す（MC-CLEAR-M11）と、空行が多い入力で同じになる。起動するプログラムの指定（MC-CLEAR-M9）と zsh の展開フラグ（MC-CLEAR-M10）を見ない形も通知が消える。上限と 2 つの判定を足す前の hook では、変異 3 件の当て損ねを含む 13 件が赤になった（基準 644 件緑、2026-12-24 macOS 実測）。
#
# closing keyword 抵触検査の回帰テスト。
#
# 守っている事故: post-merge 検証が AC に残る Issue を `Refs #N` で open 維持したまま
# マージしたのに、squash メッセージ（PR タイトル / コミットの件名・本文）の `fix: #N` が
# closing keyword として解釈されて Issue が閉じる。`gh pr view --json
# closingIssuesReferences` は PR 本文しか見ない（コミットメッセージは見ない）ので、
# この経路は「閉じません」と報告しながら閉じる。
#
# 検査は 2 層:
#   1. scripts/check-closing-keywords.sh の振る舞い（抵触あり / なし / Closes 運用の
#      3 系統 + 境界条件 + fail-closed の分水嶺）。ここが検出力の本体。
#   2. SKILL.md / git-workflow.md の契約（検査面・keyword 列挙・終了コード分岐・
#      read-back 手順・AC 照合の判定規約）がスクリプトから drift していないこと。
#      DoD が文章側にも要求している。
#
# テストデータに実在の private リポジトリ識別子を書かないこと。本ディレクトリは
# plugins/ff-dev-toolkit ごと公開リポジトリへ同期される（PUBLIC_TARGETS）。
# 完全修飾参照の検出力はリポジトリ名が何であっても等価に固定できる。
#
# 変異検出: close-issue SKILL.md 手順 3 から「根拠は AC の指す対象を測っているか」の行を消すと、手順 3 の節を見る 4 針（上位視点・対象一致の 1 行・測れない = 未達・原因未確定の報告）が赤（2026-09-27 実測）。
# 変異検出: guard-merge-closing-keyword.sh の --body-file の判定を `/` 始まりだけへ戻すと、merge hook の「MSYSではC:/のbody-fileを絶対パスとして読む」が赤（368/1。2026-10-26 WSL 実測。Issue `#2367`）。
# 変異検出: gh の時間の上限を、perl の alarm の後に exec する形へ戻すと、merge hook の slow照会の 2 件と MSYS の slow照会の 2 件が赤（2026-12-25 macOS 実測。Issue `#3408`）。代役の gh は
#   SIGALRM で終わらない形にしてある（本物の gh と同じ。SIGALRM で終わる代役では、この変異が緑のまま通る）。代役が起動していない回も赤。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/check-closing-keywords.sh hooks/guard-merge-closing-keyword.sh hooks/asdd-hook-gate.sh scripts/lib/l4-declarations.tsv
# run-all-depends: scripts/lib/merge-message.sh scripts/lib/bounded-run.* tests/lib/stall-command.sh scripts/lib/finish-precheck.* tests/lib/section-scope.sh tests/lib/review-shell-lex.*
# run-all-depends: skills/close-issue/SKILL.md skills/close-issue/references/merge-gate.md skills/close-issue/references/ac-judgement.md
# run-all-depends: skills/close-issue/references/report.md skills/close-issue/references/prless-close.md
# run-all-depends: docs-template/05-operations/deployment/git-workflow.md docs-template/05-operations/deployment/workflow-principles.md
# run-all-depends: docs-template/05-operations/deployment/review-response-policy.md
# run-all-not-depends: scripts/finish.sh precheck の実行主体の説明（検査は finish-precheck.sh の本文を読む）
# run-all-not-depends: scripts/check-issue-body-diff.sh prless-close.md の節で探す文字列（ファイルは読まない）
# run-all-not-depends: tests/out-of-scope-routing/verify.sh 重複検査の説明の言及

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

GUARD="$PLUGIN_ROOT/scripts/check-closing-keywords.sh"
SKILL="$PLUGIN_ROOT/skills/close-issue/SKILL.md"
# 手順 1〜2 の機械部分（参照の抽出・和集合・差集合・抵触検査の呼び出し・merge コマンド生成）は
# scripts/finish.sh precheck が実行し、2a / 2b の根拠散文と手動クローズの警告文は
# references/merge-gate.md、AC 陳腐化の判定規則は references/ac-judgement.md へ置いてある。
# 針は規定が実際に置かれたファイルへ張る。
# precheck 本体の実際の配置を検査する（入口に残る名前だけでは緑にしない）。
FINISH="$PLUGIN_ROOT/scripts/lib/finish-precheck.sh"
COLLECTION="$PLUGIN_ROOT/scripts/lib/merge-message.sh"
GATE_REF="$PLUGIN_ROOT/skills/close-issue/references/merge-gate.md"
AC_REF="$PLUGIN_ROOT/skills/close-issue/references/ac-judgement.md"
REPORT_REF="$PLUGIN_ROOT/skills/close-issue/references/report.md"
PRLESS_REF="$PLUGIN_ROOT/skills/close-issue/references/prless-close.md"
WORKFLOW="$PLUGIN_ROOT/docs-template/05-operations/deployment/git-workflow.md"

# 2a（供給源のスキャン）と 2b（マージへ渡す文字列の検査）は役割が違い、片方の規定を
# もう片方へ書き写しても穴は塞がらない。どちらの節に在るかが要件そのものなので、
# 文書全体 grep ではなく節スコープで照合する。判断基準は tests/lib/section-scope.sh。
# 対象節はいずれも `#` で始まるコメント行を含む bash フェンスを持つため、フェンス
# 追跡を持つ共通ヘルパでなければ節が途中で切れる。
# shellcheck source=../lib/section-scope.sh
. "$SCRIPT_DIR/../lib/section-scope.sh"

STEP2_HEADING='### 2. closing keyword 抵触検査（Refs 運用の Issue がある場合）'
STEP2A_HEADING='#### 2a. 供給源のスキャン'
STEP2B_HEADING='#### 2b. 実際に渡す squash メッセージの検査（マージの条件）'

PASS=0
FAIL=0

ok() {
  echo "  ✓ $1"
  PASS=$((PASS + 1))
}

bad() {
  echo "  ✗ $1" >&2
  FAIL=$((FAIL + 1))
}

contains() {
  local file="$1" needle="$2" label="$3"
  if grep -qF -- "$needle" "$file"; then
    ok "$label"
  else
    bad "${label}（不足: ${needle}）"
  fi
}

section_contains() {
  local file="$1" heading="$2" needle="$3" label="$4" reason
  if reason="$(section_scope_contains "$file" "$heading" "$needle")"; then
    ok "$label"
  else
    bad "${label}（不足: ${reason}）"
  fi
}

RUN_OUT=""
RUN_STATUS=0

# stdin は printf で組み立てた TAB 区切りテキスト。stdout だけを捕らえる
# （stderr は人間向けの説明で、契約は stdout の機械可読行と終了コードにある）。
run_guard() {
  local input="$1"
  shift
  RUN_OUT="$(printf '%s\n' "$input" | bash "$GUARD" "$@" 2>/dev/null)" && RUN_STATUS=0 || RUN_STATUS=$?
}

assert_status() {
  local label="$1" expected="$2"
  if [[ "$RUN_STATUS" -eq "$expected" ]]; then
    ok "$label"
  else
    bad "${label}（終了コード ${RUN_STATUS}、期待 ${expected}）"
  fi
}

# stdout の照合はパイプ入力の grep -q* を避けて case で行う
# （パイプ先 grep -q は一致した瞬間に上流を SIGPIPE で落とし、pipefail 下で
#   「一致したのに失敗」へ結果が反転する。run-all.sh の case 10 が張っている禁止）。
assert_stdout_contains() {
  local label="$1" needle="$2"
  case "$RUN_OUT" in
    *"$needle"*) ok "$label" ;;
    *) bad "${label}（stdout に不足: ${needle}）" ;;
  esac
}

assert_stdout_lacks() {
  local label="$1" needle="$2"
  case "$RUN_OUT" in
    *"$needle"*) bad "${label}（stdout に現れてはいけない: ${needle}）" ;;
    *) ok "$label" ;;
  esac
}

assert_stdout_empty() {
  local label="$1"
  if [[ -z "$RUN_OUT" ]]; then
    ok "$label"
  else
    bad "${label}（stdout が非空: ${RUN_OUT}）"
  fi
}

echo "== closing keyword 抵触検査 =="

# ファイルが 1 つ欠けただけで後続の contains が全部個別に落ちると、1 つの事実が
# 数十行のノイズになる。存在検査は即座に打ち切る。
for file in "$GUARD" "$SKILL" "$FINISH" "$COLLECTION" "$GATE_REF" "$AC_REF" "$REPORT_REF" "$PRLESS_REF" "$WORKFLOW"; do
  if [[ ! -s "$file" ]]; then
    echo "  ✗ 必須ファイルが存在し非空: $file" >&2
    echo "✗ closing-keyword-guard verify: 必須ファイル欠落のため中断" >&2
    exit 1
  fi
done
ok "必須ファイルが 9 件とも存在し非空"

# ---- 系統1: 抵触あり ---------------------------------------------------------
echo
echo "-- 系統1: 抵触あり（Refs 運用なのに squash メッセージが Issue を閉じる） --"

# GWT 1: PR タイトルが `fix: #N …`
run_guard "$(printf 'title\tfix: #373 Refs 運用の誤クローズを防ぐ')" \
  --refs-issue 373 --repo owner/repo
assert_status "PR タイトルの抵触を検出（exit 1）" 1
assert_stdout_contains "抵触箇所を origin 付きで報告" "CONFLICT	title	#373"
assert_stdout_contains "改題案を提示（Issue 参照を除去）" "SUGGEST	title	#373	fix: Refs 運用の誤クローズを防ぐ"

# GWT 2: タイトルは無害でも、単一コミット PR では件名が squash 件名になる
run_guard "$(printf 'title\tRefs 運用の誤クローズを防ぐ\ncommit:abc1234\tfix: #373 検査を追加する')" \
  --refs-issue 373 --repo owner/repo
assert_status "コミット件名だけの抵触を検出（exit 1）" 1
assert_stdout_contains "抵触したコミットを識別できる" "CONFLICT	commit:abc1234	#373"

# 完全修飾参照（実際の再発事例と同じ形。リポジトリ名は中立値）
run_guard "$(printf 'title\tfix: owner/other-repo#2217 席数の丸めを直す')" \
  --refs-issue owner/other-repo#2217 --repo owner/other-repo
assert_status "owner/repo#N 形式の完全修飾参照も検出" 1
assert_stdout_contains "完全修飾参照を参照形のまま報告" "CONFLICT	title	owner/other-repo#2217"

# コミット本文も squash 本文へ畳み込まれる
run_guard "$(printf 'commit-body:abc1234\tResolves #373')" --refs-issue 373
assert_status "コミット本文に置かれた closing keyword も検出" 1

# 実際に渡す squash メッセージの検査（手順 2b）
run_guard "$(printf 'merge-subject\tfix: #373 検査を追加する (#375)\nmerge-body\tRefs #373')" \
  --refs-issue 373 --repo owner/repo
assert_status "マージへ渡す --subject の抵触を検出（手順 2b）" 1
assert_stdout_contains "抵触したのが merge-subject 側だと分かる" "CONFLICT	merge-subject	#373"

# 大文字・コロン・空白なしの揺れ
run_guard "$(printf 'title\tFixes: #373 something')" --refs-issue 373
assert_status "大文字始まり + コロンを検出" 1
run_guard "$(printf 'title\tfixes#373')" --refs-issue 373
assert_status "空白なし（fixes#N）を検出" 1
run_guard "$(printf 'title\tCLOSED #373 の件')" --refs-issue 373
assert_status "全大文字の過去形（CLOSED）を検出" 1

# 複数 Issue を守る PR。SUGGEST は自分の参照しか外さない
run_guard "$(printf 'title\tfix: #100 と fixes #200 を直す')" --refs-issue 100 --refs-issue 200
assert_status "複数の --refs-issue を同時に検査できる" 1
assert_stdout_contains "1 件目の抵触を報告" "CONFLICT	title	#100"
assert_stdout_contains "2 件目の抵触を報告" "CONFLICT	title	#200"
assert_stdout_contains "改題案は自分の参照だけを外す" "SUGGEST	title	#100	fix: と fixes #200 を直す"

# ---- 系統2: 抵触なし ---------------------------------------------------------
echo
echo "-- 系統2: 抵触なし（正常な Refs 運用 PR を止めない） --"

# GWT 3: 抵触を解消した Refs 運用 PR。末尾の (#PR番号) は keyword と隣接しない
run_guard "$(printf 'title\tfix: Refs 運用の誤クローズを防ぐ (#374)\ncommit:abc1234\tchore: #360 型検査を配線する (#368)')" \
  --refs-issue 373 --repo owner/repo
assert_status "改題済みタイトル + 別 Issue 番号のコミットを通す（exit 0）" 0
assert_stdout_contains "抵触なしでも検査行数を返す" "INSPECTED	2"
assert_stdout_lacks "抵触なしのとき CONFLICT 行を出さない" "CONFLICT"

# Refs 運用の既定の件名。keyword の直後が `(` なので番号と隣接しない（git-workflow の規約が案内する形）
run_guard "$(printf 'title\tfix(#%s): Refs 運用の誤クローズを防ぐ\ncommit:abc1234\tfeat(#%s): 検査を追加する' 373 373)" \
  --refs-issue 373 --repo owner/repo
assert_status "<type>(#N): の形の件名を通す（exit 0）" 0
assert_stdout_contains "<type>(#N): の形も検査行数に数える" "INSPECTED	2"
assert_stdout_lacks "<type>(#N): の形に CONFLICT 行を出さない" "CONFLICT"

# 語中一致（hotfix / prefix）を抵触にしない。ここが緩いと常時発火して無視される
run_guard "$(printf 'title\thotfix: #373 の暫定対処')" --refs-issue 373
assert_status "語中の fix（hotfix:）は抵触にしない" 0

# 右境界。対象が #37 のとき #373 を巻き込まない
run_guard "$(printf 'title\tfix: #373 something')" --refs-issue 37
assert_status "番号の前方一致（#37 と #373）を区別する" 0

# 別リポジトリの同番号 Issue は閉じない
run_guard "$(printf 'title\tfix: other-org/other-repo#2217 の追随')" \
  --refs-issue 2217 --repo owner/repo
assert_status "別リポジトリを修飾した同番号参照は抵触にしない" 0

# 完全修飾で守っている Issue に対し、自リポジトリの裸 #N は別 Issue
run_guard "$(printf 'title\tfix: #2217 自リポジトリの別 Issue を閉じる')" \
  --refs-issue owner/other-repo#2217 --repo owner/repo
assert_status "完全修飾指定のとき裸の #N は抵触にしない（修飾必須）" 0

# ただし完全修飾先が **その PR 自身のリポジトリ**なら、裸の #N も同じ Issue を閉じる。
# ここを「修飾必須」で通すと、同一リポジトリを完全修飾した Refs 参照が fail-open する。
run_guard "$(printf 'title\tfix: #2217 x')" --refs-issue owner/repo#2217 --repo owner/repo
assert_status "同一リポジトリの完全修飾指定では裸の #N も抵触" 1
assert_stdout_contains "改題案は裸の参照も外す" "SUGGEST	title	owner/repo#2217	fix: x"
run_guard "$(printf 'title\tfix: owner/repo#2217 x')" --refs-issue owner/repo#2217 --repo owner/repo
assert_status "同一リポジトリの完全修飾指定では修飾形も抵触" 1

# keyword と番号が同じ行に居るだけ（隣接していない）
run_guard "$(printf 'title\tchore: 検査を追加する。fixes は 9 語ある（#373 参照）')" --refs-issue 373
assert_status "keyword と番号が隣接しない場合は抵触にしない" 0

# ---- 系統3: Closes 運用（既存経路の回帰） -------------------------------------
echo
echo "-- 系統3: Closes 運用（既存経路に回帰がない） --"

# GWT 4: 同じテキストでも、閉じてよい Issue なら抵触ではない
run_guard "$(printf 'title\tfix: #373 Refs 運用の誤クローズを防ぐ')" --closes-issue 373
assert_status "Closes 運用の PR は検査対象なしで通る（exit 0）" 0
assert_stdout_empty "Closes 運用では機械可読行を出さない（検査していないので INSPECTED も出ない）"

run_guard "$(printf 'title\tfix: #373 something')"
assert_status "対象 Issue 指定なしでも exit 0（従来どおりの経路）" 0
assert_stdout_empty "対象 Issue 指定なしでも機械可読行を出さない"

# 同じ PR が両運用の Issue を持つ場合、Refs 側だけを見る
run_guard "$(printf 'title\tfix: #100 実装する\ncommit:abc1234\tfix: #373 追随する')" \
  --closes-issue 100 --refs-issue 373
assert_status "Closes 対象の抵触は無視し、Refs 対象だけを検出" 1
assert_stdout_contains "検出は Refs 対象の Issue のみ" "CONFLICT	commit:abc1234	#373"
assert_stdout_lacks "Closes 運用の Issue を抵触として報告しない" "	#100	"

# ---- fail-closed の分水嶺 ----------------------------------------------------
echo
echo "-- fail-closed（検査が成立しない入力を緑にしない） --"

run_guard "" --refs-issue 373
assert_status "検査対象テキストが空なら使い方の誤り（exit 2）" 2

# 空白だけ・payload が空だけの入力は「検査対象 0 行」であって抵触なしではない。
# 上流が切り詰められた場合にここへ落ちる。
run_guard "$(printf '   ')" --refs-issue 373
assert_status "空白のみの入力は検査不成立（exit 2）" 2
run_guard "$(printf 'title\t\ncommit:abc1234\t')" --refs-issue 373
assert_status "全行の payload が空なら検査不成立（exit 2）" 2

# --repo の空文字を通すと owner/repo#N 形式の検査が無言で消える
run_guard "$(printf 'title\tfix: owner/other-repo#2217 x')" --refs-issue 2217 --repo ''
assert_status "--repo が空文字なら停止（exit 2。無言で検査面を狭めない）" 2
run_guard "$(printf 'title\tx')" --refs-issue 373 --repo 'not-a-repo'
assert_status "--repo が owner/repo 形式でなければ停止（exit 2）" 2

run_guard "$(printf 'title\tx')" --refs-issue 373 --closes-issue 373
assert_status "同一 Issue の refs/closes 二重指定は矛盾として停止（exit 2）" 2

run_guard "$(printf 'title\tx')" --refs-issue abc
assert_status "数値でない Issue 番号は停止（exit 2）" 2
run_guard "$(printf 'title\tx')" --refs-issue 'not-a-repo#373'
assert_status "修飾部分が owner/repo 形式でなければ停止（exit 2）" 2

run_guard "$(printf 'title\tx')" --refs-issue
assert_status "値の無いオプションは停止（exit 2）" 2

run_guard "$(printf 'title\tx')" --unknown-flag
assert_status "不明な引数は停止（exit 2）" 2

# `#373` 表記でも受け取れる（エージェントが Issue 参照をそのまま貼るため）
run_guard "$(printf 'title\tfix: #373 something')" --refs-issue '#373'
assert_status "#N 表記の Issue 指定を受け付ける" 1

# ---- keyword 列挙の doc ↔ code 連動 -------------------------------------------
echo
echo "-- keyword 列挙が文書とスクリプトで一致 --"

HELP_OUT="$(bash "$GUARD" --help 2>&1)"
case "$HELP_OUT" in
  *"既知の限界"*) ok "--help がヘッダ全体を出力する（行域を固定値で切っていない）" ;;
  *) bad "--help の出力が途中で切れている（ヘッダの終端導出が壊れている）" ;;
esac

KEYWORDS="$(bash "$GUARD" --list-keywords)"
KEYWORD_COUNT="$(printf '%s\n' "$KEYWORDS" | awk 'NF { count++ } END { print count + 0 }')"
EXPECTED_KEYWORD_COUNT=9

if [[ "$KEYWORD_COUNT" -eq "$EXPECTED_KEYWORD_COUNT" ]]; then
  ok "スクリプトが検出語を ${EXPECTED_KEYWORD_COUNT} 語で固定している"
else
  bad "検出語が ${KEYWORD_COUNT} 語（期待 ${EXPECTED_KEYWORD_COUNT} 語）— 増減時は文書側の列挙も更新すること"
fi

# 文書側の列挙が欠けると「9 語を明記する」という DoD が空文になる。
# ループが黙って縮まないよう、走査した語数も突き合わせる。
# here-string（<<<）は bash 3.2 が一時ファイルを作るため read-only 環境で成立しない。
# 語分割で回す（KEYWORDS は空白区切りの語のみ）。
KEYWORDS_SEEN=0
for keyword in ${KEYWORDS}; do
  KEYWORDS_SEEN=$((KEYWORDS_SEEN + 1))
  contains "$SKILL" "\`${keyword}\`" "SKILL.md が検出語を列挙: ${keyword}"
  contains "$WORKFLOW" "\`${keyword}\`" "git-workflow.md が検出語を列挙: ${keyword}"
done

if [[ "$KEYWORDS_SEEN" -eq "$EXPECTED_KEYWORD_COUNT" ]]; then
  ok "文書側の照合が ${EXPECTED_KEYWORD_COUNT} 語すべてを走査した"
else
  bad "文書側の照合が ${KEYWORDS_SEEN} 語しか走査していない（期待 ${EXPECTED_KEYWORD_COUNT} 語）"
fi

# ---- SKILL.md の契約 ---------------------------------------------------------
echo
echo "-- SKILL.md の契約 --"

contains "$SKILL" "closing keyword 抵触検査" "検査手順が独立した手順として存在する"
section_contains "$SKILL" "$STEP2_HEADING" "PR タイトル + 全コミットの件名と本文" "2a の検査面を明記している"
section_contains "$SKILL" "$STEP2_HEADING" '実際に `gh pr merge` へ渡す `--subject` と `--body`' "2b の検査面を明記している"
section_contains "$SKILL" "$STEP2_HEADING" "コロンが挟まる形も一致します" "コロン混入形も一致することを明記"
contains "$SKILL" "scripts/check-closing-keywords.sh" "検査ロジックを共有スクリプトへ委譲している"
contains "$SKILL" "PR 本文だけ" "closingIssuesReferences の実際の走査範囲を正しく述べている"
contains "$SKILL" "空を理由に打ち切ると" "closingIssuesReferences が空でも Refs 運用を検査対象にする"
contains "$SKILL" '拾う綴りは `Ref` / `Refs` のみ' "Refs 参照として拾う綴りを固定している"
contains "$COLLECTION" "RSTART, RLENGTH" "Refs 参照の抽出を機械化している（目視に委ねない）"
contains "$COLLECTION" 'EXTRACT_RC}" -eq 0' "抽出の失敗を rc の意味論に依存せず判定する"

# ---- 手順 1 の awk を実体として実行する機能検査（Issue #776 / #994 AC） ------
# contains のテキスト照合では「awk が原文どおり存在する」ことしか言えず、引数展開
# による意味破壊（line = $0 が line = <PR番号> へ化ける類）や正規表現の退行は検出
# できない。SKILL.md のフェンスから awk プログラムを抽出し、本文へ実際に適用して
# 抽出結果を固定する。マーカー（"| awk" 開始行〜"sort -u" 終了行または awk の閉じ行）が変わって抽出
# できなくなった場合は fail-closed でこの検査を赤にする。
# 終端行（`}' | sort -u ...`）はクォート以降を切り落として残りを出力する。固定文字列
# "    }" を合成すると、終端行に実文が同居する形へ変わったときに黙って欠落する。
extract_skill_awk_after() {
  local needle="$1"
  awk -v q="'" -v needle="$needle" '
    found == 0 && index($0, needle) > 0 { armed = 1 }
    # 終端は sort -u へ渡す行か、関数へ切り出した awk の閉じ行（閉じ波括弧と引用符だけの行）。
    extracting == 1 && (index($0, "sort -u") > 0 || $0 ~ ("^[ \t]*}" q "[ \t]*$")) {
      tail_pos = index($0, q)
      if (tail_pos > 1) print substr($0, 1, tail_pos - 1)
      found = 1; extracting = 0; next
    }
    extracting == 1 { print }
    found == 0 && extracting == 0 && armed && index($0, "| awk") > 0 { extracting = 1 }
    END { exit found == 1 ? 0 : 1 }
  ' "$COLLECTION"
}

# Refs の awk は ff_merge_refs_tokens へ切り出してある（件名の Issue 解決と共有。REFS_RAW はそれを呼ぶ）。
SKILL_AWK_SRC="$(extract_skill_awk_after 'ff_merge_refs_tokens() {')" || SKILL_AWK_SRC=""
if [[ -n "$SKILL_AWK_SRC" ]]; then
  ok "手順 1 の awk プログラムを finish.sh から抽出できる"
else
  bad "手順 1 の awk プログラムを finish.sh から抽出できない（マーカー行の変更時はこの検査を追随させる）"
fi

REFS_EXTRACTED="$(printf '%s\n' 'Closes #100' 'Refs #620' 'refs owner/repo#42 と Ref: #7 を参照' \
  | awk "$SKILL_AWK_SRC" | LC_ALL=C sort -u)" || REFS_EXTRACTED="(awk 実行に失敗)"
REFS_EXPECTED="$(printf '%s\n' '#620' '#7' 'owner/repo#42')"
if [[ "$REFS_EXTRACTED" == "$REFS_EXPECTED" ]]; then
  ok "抽出した awk が Refs 参照を実際に取り出す（#620 / #7 / owner/repo#42。Closes は拾わない）"
else
  bad "抽出した awk の出力が期待と不一致（expected: $(printf '%s' "$REFS_EXPECTED" | tr '\n' ' ') / actual: $(printf '%s' "$REFS_EXTRACTED" | tr '\n' ' ')）"
fi

SHARED_KEYWORDS_PATTERN="$(bash "$GUARD" --list-keywords | awk 'NF{s=s (n++ ? "|" : "") $0} END{print s}')"
CLOSES_AWK_SRC="$(extract_skill_awk_after 'ff_merge_classify_closes() {')" || CLOSES_AWK_SRC=""
if [[ -n "$CLOSES_AWK_SRC" ]]; then
  ok "closing keyword の awk プログラムを finish.sh から抽出できる"
else
  bad "closing keyword の awk プログラムを finish.sh から抽出できない（マーカー行の変更時はこの検査を追随させる）"
fi

if [[ -n "$CLOSES_AWK_SRC" ]]; then
  H='#'
  TAB=$'\t'
  CLOSES_SAMPLE="$(printf '%s\n' \
    "Closes ${H}100" \
    "Fixes ${H}2" \
    "RESOLVES owner/repo${H}42" \
    "close ${H}21" \
    "Fixed ${H}22" \
    "Resolve ${H}23" \
    "resolved owner/other${H}24" \
    "Closes ${H}1, fixes owner/repo${H}3" \
    "- Closed: ${H}11" \
    "Refs ${H}620" \
    "related ${H}3" \
    "See ${H}9" \
    "hotfix ${H}8" \
    "enclose ${H}7" \
    "auto_fix ${H}88" \
    "v2fix ${H}89" \
    "fix owner/other${H}15")"
  CLOSES_EXTRACTED="$(printf '%s\n' "$CLOSES_SAMPLE" \
    | LC_ALL=C awk -v keywords="$SHARED_KEYWORDS_PATTERN" "$CLOSES_AWK_SRC" | LC_ALL=C sort -u)" || CLOSES_EXTRACTED="(awk 実行に失敗)"
  CLOSES_EXPECTED="$(printf "D${TAB}%s\n" \
    "${H}1" "${H}100" "${H}11" "${H}2" "${H}21" "${H}22" "${H}23" \
    "owner/other${H}15" "owner/other${H}24" "owner/repo${H}3" "owner/repo${H}42")"
  if [[ "$CLOSES_EXTRACTED" == "$CLOSES_EXPECTED" ]]; then
    ok "抽出した awk が closing keyword 9 語と 1 行複数参照を D 分類で取り出し、Refs・裸番号・語中一致は拾わない"
  else
    bad "closing keyword awk の出力が期待と不一致（expected: $(printf '%s' "$CLOSES_EXPECTED" | tr '\n' ' ') / actual: $(printf '%s' "$CLOSES_EXTRACTED" | tr '\n' ' ')）"
  fi

  CLOSES_QUOTED_PROSE_SAMPLE="$(printf '%s\n' \
    "本文で \`Closes ${H}50\` を引用" \
    '```' \
    "Closes ${H}51" \
    '```' \
    "<!-- Closes ${H}52 -->" \
    "理由により Closes ${H}53 を参照" \
    "> Fixes ${H}54" \
    "" \
    "    Closes ${H}55" \
    "" \
    "例 \`see" \
    "Closes ${H}56" \
    "end\` 終了")"
  CLOSES_QP_EXTRACTED="$(printf '%s\n' "$CLOSES_QUOTED_PROSE_SAMPLE" \
    | LC_ALL=C awk -v keywords="$SHARED_KEYWORDS_PATTERN" "$CLOSES_AWK_SRC" | LC_ALL=C sort -u)" || CLOSES_QP_EXTRACTED="(awk 実行に失敗)"
  CLOSES_QP_EXPECTED="$(printf "%s${TAB}${H}%s\n" P 53 P 54 Q 50 Q 51 Q 52 Q 55 Q 56)"
  if [[ "$CLOSES_QP_EXTRACTED" == "$CLOSES_QP_EXPECTED" ]]; then
    ok "抽出した awk がコード span（単/複数行）・字下げコード・フェンス・コメント内を Q、散文・blockquote 内を P に分け、D へ混ぜない"
  else
    bad "closing keyword の Q/P 分類が期待と不一致（expected: $(printf '%s' "$CLOSES_QP_EXPECTED" | tr '\n' ' ') / actual: $(printf '%s' "$CLOSES_QP_EXTRACTED" | tr '\n' ' ')）"
  fi

  CLOSES_EMPTY="$(printf '%s\n' 'Refs #620' 'related #3' 'See #9' 'hotfix #8' 'auto_fix #88' 'v2fix #89' \
    | LC_ALL=C awk -v keywords="$SHARED_KEYWORDS_PATTERN" "$CLOSES_AWK_SRC" | LC_ALL=C sort -u)" || CLOSES_EMPTY="(awk 実行に失敗)"
  if [[ -z "$CLOSES_EMPTY" ]]; then
    ok "closing keyword が無い本文では抽出 0 件（誤検出しない）"
  else
    bad "closing keyword が無い本文を誤検出した（actual: $(printf '%s' "$CLOSES_EMPTY" | tr '\n' ' ')）"
  fi
else
  bad "closing keyword awk が空のため検出・誤検出の実測をスキップした（抽出失敗を緑にしない）"
fi

UNION_AWK_SRC="$(extract_skill_awk_after 'CLOSES_UNION=')" || UNION_AWK_SRC=""
if [[ -n "$UNION_AWK_SRC" ]]; then
  ok "Closes 和集合の awk プログラムを finish.sh から抽出できる"
else
  bad "Closes 和集合の awk プログラムを finish.sh から抽出できない（マーカー行の変更時はこの検査を追随させる）"
fi

if [[ -n "$UNION_AWK_SRC" ]]; then
  UNION_EXTRACTED="$(printf '%s\n' '#8' 'owner/repo#8' 'owner/other#9' \
    | LC_ALL=C awk -v repo="owner/repo" "$UNION_AWK_SRC" | LC_ALL=C sort -u)" || UNION_EXTRACTED="(awk 実行に失敗)"
  UNION_EXPECTED="$(printf '%s\n' 'owner/other#9' 'owner/repo#8')"
  if [[ "$UNION_EXTRACTED" == "$UNION_EXPECTED" ]]; then
    ok "和集合 awk が裸 #N と owner/repo#N を 1 件に畳む"
  else
    bad "和集合 awk の出力が期待と不一致（expected: $(printf '%s' "$UNION_EXPECTED" | tr '\n' ' ') / actual: $(printf '%s' "$UNION_EXTRACTED" | tr '\n' ' ')）"
  fi

  BARE_ONLY="$(printf '%s\n' '#8' \
    | LC_ALL=C awk -v repo="owner/repo" "$UNION_AWK_SRC" | LC_ALL=C sort -u)" || BARE_ONLY="(awk 実行に失敗)"
  if [[ "$BARE_ONLY" == "owner/repo#8" ]]; then
    ok "API 空・本文の裸 #N だけでも和集合が owner/repo#N になる"
  else
    bad "裸 #N だけの和集合が期待と不一致（expected: owner/repo#8 / actual: $(printf '%s' "$BARE_ONLY" | tr '\n' ' ')）"
  fi

  CASE_FOLD="$(printf '%s\n' 'Owner/Hello-World#10' '#10' \
    | LC_ALL=C awk -v repo="owner/hello-world" "$UNION_AWK_SRC" | LC_ALL=C sort -u)" || CASE_FOLD="(awk 実行に失敗)"
  if [[ "$CASE_FOLD" == "owner/hello-world#10" ]]; then
    ok "和集合キーが owner/repo の大小文字差を畳む"
  else
    bad "大小文字の和集合が期待と不一致（expected: owner/hello-world#10 / actual: $(printf '%s' "$CASE_FOLD" | tr '\n' ' ')）"
  fi
else
  bad "和集合 awk が空のため畳み込みの実測をスキップした（抽出失敗を緑にしない）"
fi

JOIN_AWK_SRC="$(awk -v q="'" -v needle='$1 == "C"' '
  found == 0 && index($0, needle) > 0 { extracting = 1 }
  extracting == 1 && index($0, "sort -u") > 0 {
    tail_pos = index($0, q)
    if (tail_pos > 1) print substr($0, 1, tail_pos - 1)
    found = 1; extracting = 0; next
  }
  extracting == 1 { print }
  END { exit found == 1 ? 0 : 1 }
' "$COLLECTION")" || JOIN_AWK_SRC=""
if [[ -n "$JOIN_AWK_SRC" ]]; then
  ok "Refs 差集合の join awk を finish.sh から抽出できる"
else
  bad "Refs 差集合の join awk を finish.sh から抽出できない（マーカー行の変更時はこの検査を追随させる）"
fi

if [[ -n "$JOIN_AWK_SRC" && -n "$UNION_AWK_SRC" ]]; then
  REFS_DIFF="$(
    {
      printf '%s\n' 'owner/repo#8' | awk 'NF{print "C\t" $(0)}'
      printf '%s\n' '#8' '#10' 'Owner/Repo#8' \
        | LC_ALL=C awk -v repo="owner/repo" "$UNION_AWK_SRC" \
        | awk 'NF{print "R\t" $(0)}'
    } | awk -F'\t' "$JOIN_AWK_SRC" | LC_ALL=C sort -u
  )" || REFS_DIFF="(awk 実行に失敗)"
  if [[ "$REFS_DIFF" == "owner/repo#10" ]]; then
    ok "同じ Issue の Closes∩Refs は Refs 側から除外され、別番号だけ残る"
  else
    bad "REFS_ONLY 差集合が期待と不一致（expected: owner/repo#10 / actual: $(printf '%s' "$REFS_DIFF" | tr '\n' ' ')）"
  fi

  REFS_KEPT="$(
    {
      printf '%s\n' 'other/repo#8' | awk 'NF{print "C\t" $(0)}'
      printf '%s\n' '#8' \
        | LC_ALL=C awk -v repo="owner/repo" "$UNION_AWK_SRC" \
        | awk 'NF{print "R\t" $(0)}'
    } | awk -F'\t' "$JOIN_AWK_SRC" | LC_ALL=C sort -u
  )" || REFS_KEPT="(awk 実行に失敗)"
  if [[ "$REFS_KEPT" == "owner/repo#8" ]]; then
    ok "番号が同じ別リポジトリの Issue は Refs 側に残る"
  else
    bad "別リポジトリ Refs の保持が期待と不一致（expected: owner/repo#8 / actual: $(printf '%s' "$REFS_KEPT" | tr '\n' ' ')）"
  fi
else
  bad "差集合 awk が空のため REFS_ONLY の実測をスキップした（抽出失敗を緑にしない）"
fi

count_tokens() { printf '%s\n' "$1" | awk 'NF{c++} END{print c+0}'; }
flag_unreliable() {
  local api_count="$1" body_count="$2"
  if [[ "$api_count" -eq 0 && "$body_count" -gt 0 ]]; then printf '1\n'; else printf '0\n'; fi
}
API0="$(count_tokens "")"
BODY1="$(count_tokens "#8")"
BODY0="$(count_tokens "")"
API1="$(count_tokens "owner/repo#8")"
if [[ "$(flag_unreliable "$API0" "$BODY1")" == "1" \
   && "$(flag_unreliable "$API1" "$BODY1")" == "0" \
   && "$(flag_unreliable "$API0" "$BODY0")" == "0" ]]; then
  ok "AUTO_CLOSE_UNRELIABLE は API 空かつ本文 1 件以上のときだけ 1"
else
  bad "AUTO_CLOSE_UNRELIABLE の状態表が崩れている"
fi

contains "$SKILL" '`closingIssuesReferences` ∪ 本文の closing keyword' "Closes 群を API ∪ 本文由来の和集合で定義している"
contains "$FINISH" '"$api_close_count" -eq 0 && "$body_close_count" -gt 0' "警告フラグの条件が API 空 × 本文に keyword"
contains "$GATE_REF" "この PR のマージでは Issue が自動クローズされない可能性が高い" "完了報告に自動クローズされない可能性の警告がある"
contains "$GATE_REF" "確認済みの事実" "警告が確認済みの事実を書き分けている"
contains "$GATE_REF" "推測（原因の断定ではない）" "警告が推測を事実と書き分けている"
contains "$GATE_REF" "gh issue close <ISSUE_URL>" "警告に手動クローズ手順がある"
contains "$COLLECTION" '"${API_CLOSES_TOKENS}" "${CLOSES_RAW}"' "空 API ガードが Closes 本文も救う（API 由来と本文由来を 1 つの和集合へ畳み、空 API で打ち切らない）"
contains "$COLLECTION" "同じ Issue を二重に照合しない" "Refs 群を Closes 和集合の差として機械的に取る"
contains "$COLLECTION" 'tolower($(0))' "closing keyword 抽出が大文字小文字を問わない"
contains "$COLLECTION" '-v repo="${TARGET_REPO}"' "和集合 awk が TARGET_REPO を -v repo で渡す"
contains "$SKILL" "空 API を「閉じない」と読まない" "空 API をコミット経路の非クローズと誤読させない"
contains "$FINISH" 'ff_merge_issue_sets "$TARGET_REPO" "$PR_BODY"' "和集合を共有helperで計算し失敗を呼出元へ返す"
contains "$COLLECTION" '[[ "${EXTRACT_RC}" -eq 0 ]] || return 2' "差集合パイプの失敗を共有helperが伝播する"
contains "$SKILL" "参照から検出できる対象 Issue はありません" "keyword も Refs も無い PR は従来どおり正常終了する"
section_contains "$GATE_REF" "$STEP2A_HEADING" "既定のマージ経路" "抵触時は既定のマージ経路が安全でないと宣言する"
section_contains "$GATE_REF" "$STEP2A_HEADING" "2b の結果をマージの条件にする" "コミット由来の抵触は 2b へ委ねる"
section_contains "$GATE_REF" "$STEP2A_HEADING" "2a の抵触で無条件に停止しない" "改題で消せない抵触で永久に赤にならない"
section_contains "$GATE_REF" "$STEP2A_HEADING" "NON_TITLE_CONFLICTS" "origin 別の分岐を script が持つ"
contains "$FINISH" "NON_TITLE_CONFLICTS" "origin 別の分岐を script が実行する"
contains "$COLLECTION" "set -o pipefail" "参照抽出パイプの上流失敗を握り潰さない"
contains "$SKILL" "SUGGEST" "改題案を報告に含める"
contains "$FINISH" "抵触なしとして扱わない" "検査不成立を fail-closed で扱う"
contains "$FINISH" 'case "$gate_status" in' "終了コードを実行可能な分岐として書いている"
contains "$SKILL" "INSPECTED" "検査行数を呼び出し側へ返す契約がある"
contains "$FINISH" "expected_commits" "コミット取得の切り詰めを検出する"
contains "$SKILL" 'FF_DEV_TOOLKIT_ROOT` を**一度だけ**解決し' "同梱スクリプトのパス解決手順がある"
contains "$SKILL" "post-merge 検証待ち" "post-merge 検証待ちの判定を定義している"
contains "$SKILL" '--body "Refs #${REFS_ISSUE}' "Refs 運用の merge 本文が Refs 参照から組み立てられる"
# 2b が検査した文字列とマージで渡す文字列の間に「人が書き写す」継ぎ目を作らない。
# ここが literal の例示に戻ると、実際の再発経路（--subject のコピペ）が復活する。
# 引用は %q ではなく単引用エスケープ関数 q（ロケール非依存）。%q は非 UTF-8 ロケールで
# 日本語を壊すため置換した（回帰は tests/close-issue-shell-quote が見る）。ここが見るのは
# 「literal ではなく変数展開で組み立てる」という契約なので、引用方式が変わっても変わらない。
contains "$COLLECTION" '--subject %s' "merge コマンドを検査済み変数から組み立てる"
contains "$FINISH" 'ff_merge_emit "$PR_NUMBER" "$TARGET_REPO_URL" "$REMOTE_HEAD" "$have_subject" "$MERGE_SUBJECT" "$MERGE_BODY"' "2bで検査した変数を共有emitterへそのまま渡す"
contains "$COLLECTION" '"$quoted_merge_subject" "$quoted_merge_body"' "生成に 2b の検査後に引用した変数をそのまま展開する"
# merge コマンドの生成は手順 7（鮮度照合の後）へ移した。`--match-head-commit` へ渡して
# よい先端は照合を通った値だけで、2b の時点では確定しないため（Issue #880）。ここが
# 見ているのは「報告へ貼るのは生成物であって書き写しではない」という契約で、
# 生成の位置が変わってもその契約は変わらない。
contains "$SKILL" "finish.sh precheck が出力した MERGE_COMMAND をそのまま貼る" "報告テンプレートが生成物を貼る形になっている"
section_contains "$GATE_REF" "$STEP2B_HEADING" '文字列を打ち直さずそのまま手順 7 へ持ち越す' "2b が検査した文字列が打ち直されずに生成側へ渡る"
contains "$SKILL" "書き写さない" "報告の merge コマンドを書き写させない"
section_contains "$SKILL" '### 7. ゲート実測鮮度の照合（マージ直前）' "単独の Bash 呼び出しで実行" "手順 7 が MERGE_COMMAND の単独 Bash 呼び出しを指示している"
section_contains "$SKILL" '### 7. ゲート実測鮮度の照合（マージ直前）' "読み戻しは別呼び出しで行う" "手順 7 が読み戻しを別呼び出しに分けるよう指示している"
section_contains "$GATE_REF" '#### merge コマンドの生成' "単独の Bash 呼び出しでそのまま実行する" "merge-gate.md も MERGE_COMMAND の単独 Bash 呼び出しを指示している"
section_contains "$GATE_REF" '#### merge コマンドの生成' "読み戻しは次の呼び出しで行う" "merge-gate.md も読み戻しを次の呼び出しへ分けるよう指示している"
contains "$SKILL" "references/prless-close.md" "SKILL.md が PR なし検証完了 close 手順を参照している"
contains "$PRLESS_REF" "Issue 番号のみ" "prless-close が PR 番号なし Issue 番号のみ起動を説明している"
section_contains "$PRLESS_REF" '## 前提と対象判定' "ISSUE_NUMBER" "prless-close 前提節が ISSUE_NUMBER 正規化を要求している"
section_contains "$PRLESS_REF" '## 前提と対象判定' "gh pr list" "prless-close 前提節が open 作業 PR 不在照合を持つ"
section_contains "$PRLESS_REF" '### 1. 残 AC / 完了条件の実環境 read-back' '既に `CLOSED` の場合は重複更新・重複クローズを行わず' "prless-close 手順 1 が既に CLOSED の Issue で停止する"
section_contains "$PRLESS_REF" '### 1. 残 AC / 完了条件の実環境 read-back' "sub_issues" "prless-close 手順 1 が親 Issue の sub_issues 全件確認を持つ"
section_contains "$PRLESS_REF" '### 2. `check-issue-body-diff.sh` と楽観ロックによるチェックボックス更新' "変更対象が 0 件のときはスキップする" "prless-close 手順 2 が未チェック 0 件時の check-issue-body-diff スキップを明記している"
section_contains "$PRLESS_REF" '### 2. `check-issue-body-diff.sh` と楽観ロックによるチェックボックス更新' "scripts/check-issue-body-diff.sh" "prless-close 手順 2 が check-issue-body-diff.sh で検証している"
section_contains "$PRLESS_REF" '### 2. `check-issue-body-diff.sh` と楽観ロックによるチェックボックス更新' '`sed` での直接差し替えは禁止' "prless-close 手順 2 が手書きの sed 置換を禁じている"
section_contains "$PRLESS_REF" '### 2. `check-issue-body-diff.sh` と楽観ロックによるチェックボックス更新' 'case $? in' "prless-close 手順 2 が判定器の終了コード分岐を持つ"
section_contains "$PRLESS_REF" '### 2. `check-issue-body-diff.sh` と楽観ロックによるチェックボックス更新' "FRESH_UPDATED_AT" "prless-close 手順 2 が送信直前 updatedAt 楽観ロックを持つ"
section_contains "$PRLESS_REF" '### 3. marker 付き完了報告コメントの投稿・更新（再実行でも重複させない）' "close-issue-report:" "prless-close 手順 3 が marker 付き完了報告を持つ"
section_contains "$PRLESS_REF" '### 3. marker 付き完了報告コメントの投稿・更新（再実行でも重複させない）' "marker がちょうど 1 件存在する場合はそのコメント ID を" "prless-close 手順 3 が既存 1 件時の PATCH 上書きで重複を防いでいる"
section_contains "$PRLESS_REF" '### 3. marker 付き完了報告コメントの投稿・更新（再実行でも重複させない）' "同一 marker を持つコメントが 2 件以上" "prless-close 手順 3 が重複 marker 2 件以上で停止する"
section_contains "$PRLESS_REF" '### 4. Issue クローズ（`completed`）' "gh issue close" "prless-close 手順 4 が gh issue close によるクローズ手順を持つ"
section_contains "$PRLESS_REF" '### 4. Issue クローズ（`completed`）' "--reason completed" "prless-close 手順 4 が completed でクローズするよう固定している"
section_contains "$PRLESS_REF" '### 5. クローズ後 `state` の read-back（省略禁止）' "stateReason" "prless-close 手順 5 が close 後の state / stateReason read-back を持つ"
section_contains "$PRLESS_REF" '### 6. 親 Issue がある場合のチェック更新' '*"404"*' "prless-close 手順 6 が HTTP 404 のみを親不在として扱い API エラーと区別する"
contains "$SKILL" "gh issue view 46 --json state" "マージ直後の read-back を手順として残す"
contains "$SKILL" "read-back は検査を追加しても省略しない" "検査追加を理由に実測を省かせない"
contains "$SKILL" "2b は何も保証しなくなる" "検査とマージの間に人手の継ぎ目を作らせない"
# 既存経路の非回帰（out-of-scope-routing/verify.sh と重複するが、本 suite 単独でも
# 「Closes 運用の手順が消えていない」ことを言えるようにしておく）
contains "$SKILL" "現 Issue の AC はスコープ外発見ではない" "未達 AC を後続 Issue へ送らない規約が残存"
contains "$SKILL" 'gh issue edit "$ISSUE_URL" --body-file' "チェックボックス更新の手順が残存"
# Issue #629: fix commit で実装が AC の前提を超えたのに Issue 側が旧値のままだと、
# AC 文言基準の照合が「達成しているのに未達」と誤検知する。判定の分岐・解消手順・
# 方向の限定（AC を弱めて緑にする迂回の禁止）・手順 5 例外の列挙を固定する。
contains "$SKILL" '「未達」と「AC が実装より古い」を区別する' "AC 照合が未達と AC 陳腐化を区別する"
contains "$AC_REF" 'Issue 本文の該当 AC を実装に合わせて更新（変わった理由を 1 行添える）してから再照合' "AC 陳腐化は本文更新 + 再照合で解消する"
contains "$AC_REF" 'AC を弱める方向の書き換えには使わない' "AC 更新経路の方向限定（弱化への迂回を禁止）"
contains "$AC_REF" '更新は手順 5 と同じ競合確認手順' "AC 更新が手順 5 の競合確認手順に接続されている"
contains "$SKILL" '例外は手順 3 の「AC が実装より古い」と手順 4 のスコープ変更' "本文不変規則の例外が 2 経路に限定列挙されている"
# Issue `#2599`: 例外の文言更新は判定器（check-issue-body-diff.sh）の許可範囲外なので、チェックと工数の
# 送信へ混ぜると rc 1 で止まる。1 回目（判定器を通す）と 2 回目（例外）に分ける順序・2 回目を送ってよい
# 条件・完了報告の 1 行を固定し、本線の「1 回にまとめる」と例外の送り方が食い違わないことを見る。
SECOND_SEND_HEADING='## 例外の文言更新は 2 回目に送る'
section_contains "$SKILL" '### 5. Issue 本文の更新（チェックボックス + 工数実績）' '本文は**この 1 回にまとめる**（例外は 5b）' "手順 5 の本文を 1 回にまとめる規則が例外を除く形になっている"
section_contains "$SKILL" '#### 5b. 本文の書き換えと送信' 'チェックと工数の後の[2 回目で送る](references/ac-judgement.md#second-send)' "手順 5b に送る順序があり、例外の文言更新の送り方へたどれる"
contains "$AC_REF" '<a id="second-send"></a>' "例外の送り方の節に手順 5b のリンク先アンカーがある"
section_contains "$AC_REF" '## 「未達」と「AC が実装より古い」を区別する' '送るのはチェックと工数を送った後の 2 回目にする（[例外の文言更新は 2 回目に送る](#second-send)）' "AC が実装より古い節から送り方へたどれる"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '**1 回目（判定器を通す）**: 手順 5b のとおり、達成 AC のチェックと `ff-effort` の書き戻しだけを送る' "1 回目はチェックと工数だけを判定器に通して送る"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '古い文言のままここでチェックを付ける' "文言を更新する AC のチェックも 1 回目に付ける"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '**2 回目（判定器の許可範囲外の例外）**: 1 回目の後に本文と `updatedAt` を取り直し' "文言の更新は 1 回目の後の 2 回目に送る"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" 'スコープ変更ではユーザーが決めた範囲の AC 行の置き換え・削除・追加に限る' "スコープ変更の AC 行の削除・追加も 2 回目の範囲に入る"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '判定器には掛けない（文言の変更は必ず rc 1 になる）' "2 回目は判定器に掛けない"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '変わった行が書き換えた AC 行だけで、残る行のチェックボックスの状態が変わっていないことを確かめる。1 行でも外れていれば送らない' "2 回目は差分で範囲を確かめてから送る"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '判定器を通さずに送ってよいのは、この 2 回目の条件（例外の AC 行に限る・残る行のチェックボックスの状態を変えない）を満たす回だけ' "判定器を通さずに送ってよい条件が限定されている"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '「AC が実装より古い」の経路では、AC の意図を弱める書き換えに使わない（上節）' "弱める書き換えの禁止は AC が実装より古い経路に限る"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '更新した AC ごとに `AC 文言の更新: <更新した AC の要約> — <理由>` を 1 行で書いておく' "文言を更新した AC と理由を完了報告へ 1 行残す"
section_contains "$AC_REF" "$SECOND_SEND_HEADING" '下書きの `AC 文言の更新` の行を消す' "2 回目を送らずに止めた回は報告の行を消す"
contains "$REPORT_REF" 'AC 文言の更新: <更新した AC の要約> — <理由>' "完了報告テンプレートに AC 文言の更新の行がある"
# 公開 ff-dev-toolkit で報告された 2 件のミラー: 取得した根拠が AC の指す対象を測っているか（測る口が
# 無い AC が他 AC の達成数に隠れる）と、bug 種別で原因を記録から名指しできるか（推測の修正で閉じる）の
# 2 問を手順 3 の上位視点 1 条件として固定する。手順 3 の節の中にあることを見る（別の節へ流れたら赤）。
STEP3_HEADING='### 3. AC 照合（判断）'
section_contains "$SKILL" "$STEP3_HEADING" '根拠は AC の指す対象を測っているか' "手順 3 に「根拠が AC の指す対象を測っているか」の上位視点がある"
section_contains "$SKILL" "$STEP3_HEADING" '「根拠が測った対象 = AC が指す対象」を 1 行で' "AC ごとに対象の一致を 1 行で書かせる"
section_contains "$SKILL" "$STEP3_HEADING" '「測れない」= 未達（他 AC の達成数で埋めない）' "測る口が無い AC は測れない = 未達に倒れ、他 AC の達成数に隠れない"
section_contains "$SKILL" "$STEP3_HEADING" '原因未確定。次回読めるようにする計測を入れた / 入れていない' "bug 種別で原因を名指しできなければ達成にせず計測の有無を報告する"
contains "$SKILL" '測った対象: [AC が指す対象]' "完了報告テンプレートの根拠列が測った対象を書かせる"
contains "$AC_REF" '## 根拠は AC の指す対象を測っているか' "ac-judgement.md に 2 問の詳細節がある"

# ---- git-workflow.md の契約 --------------------------------------------------
echo
echo "-- git-workflow.md の契約 --"

contains "$WORKFLOW" 'PR タイトルにもコミット件名・本文にも closing keyword と `#N` を隣接させない' "ステップ5 にタイトル規約がある"
contains "$WORKFLOW" '件名は `fix(#N):` の形にするか `#N` を書かない' "Refs 運用の件名の形を名指している"
if grep -qF 'コミット件名・本文にも `#N` を書かない' "$WORKFLOW"; then
  bad "旧規定（#N を一切書かない）が残っている"
else
  ok "旧規定（#N を一切書かない）が残っていない"
fi
section_contains "$WORKFLOW" '### ステップ5: Pull Request作成' '**`Closes` と `Refs` は最初の `gh pr create` で選ぶ**' "ステップ5 が PR 作成前の判定へ誘導する"
section_contains "$WORKFLOW" '### ステップ5: Pull Request作成' 'この例の Closes 行を書かない' "ステップ5 の例が Refs 運用の差を示す"
contains "$WORKFLOW" 'Issue番号を含める（`Closes #123`。マージ後の項目が残る Issue は' "コミットの原則が Refs 運用の判定へ誘導する"
contains "$WORKFLOW" '`- [ ] post-merge: <項目>` の形で書く' "印の書式を定義している"
contains "$WORKFLOW" 'PR 本文の 1 行目を `Refs #N（open を維持する理由）` にし' "Refs の本文の書き出しを定義している"
contains "$WORKFLOW" '`Refs` が複数なら 1 件ずつ行を分けて本文の先頭に並べる' "複数 Refs の書き方を定義している"
contains "$WORKFLOW" 'その子と bundle 自身を `Refs` にする' "bundle の子に印があるときの扱いを定義している"
contains "$WORKFLOW" 'その子と bundle を `Refs` にする。ステップ5' "bundle 節が Refs の例外を案内する"
contains "$SKILL" '子と bundle が本文の `Closes` か `Refs`（印）に全部並ぶかを見る' "close-issue の bundle 検査が Refs の子を欠けと読まない"
contains "$WORKFLOW" '印は起票時の見立てで、実測の代わりにならない' "印を実測の代わりにしない"
contains "$WORKFLOW" '`gh` が無いホストでは、MCP で Issue の本文を読んで同じ行の形を探す' "gh の無いホストの経路がある"
contains "$WORKFLOW" '本文を読めなければ判定は成立していないので、`Closes` で作らない' "読めない本文を Closes へ倒さない"
contains "$WORKFLOW" "squash_merge_commit_title" "squash メッセージの供給源を明記している"
contains "$WORKFLOW" "PR 本文しか見ない" "closingIssuesReferences の実際の走査範囲を正しく述べている"
contains "$WORKFLOW" '--subject "fix: 誤クローズを防ぐ検査を追加する' "ステップ8 に Refs 版 merge テンプレートがある"
contains "$WORKFLOW" '--body "Refs #${ISSUE_NUM}' "Refs 版テンプレートが Refs 本文を渡す"
contains "$WORKFLOW" 'gh issue view "${ISSUE_NUM}" --json state' "マージ直後の read-back を手順として残す"
contains "$WORKFLOW" "gh issue reopen" "誤クローズ時の復旧手順を示している"
contains "$WORKFLOW" "check-closing-keywords.sh" "手作業でも同じ検査を呼べる導線がある"
# Issue #629: AC 陳腐化はレビュー対応の時点で防ぐのが正。原則側の 1 行が消えると、
# /close-issue 側の区別だけが残って「照合時に直せばよい」へ退化する。同じ規約は
# workflow-principles（セルフレビューの 1 fix commit 経路）と review-response-policy
# （対応手順）にも展開しており、どのサイトが消えても片翼喪失として検出する。
contains "$WORKFLOW" 'その場で Issue 本文の該当 AC を実装に合わせて更新する（変わった理由を 1 行添える）' "レビュー対応の原則に AC 同時更新がある"
contains "$WORKFLOW" '後回しにすると達成しているのに未達と誤検知される' "AC 同時更新の理由（AC 文言基準の照合の誤検知）が残存"
PRINCIPLES="$PLUGIN_ROOT/docs-template/05-operations/deployment/workflow-principles.md"
REVIEW_POLICY="$PLUGIN_ROOT/docs-template/05-operations/deployment/review-response-policy.md"
contains "$PRINCIPLES" 'その場で Issue 本文の該当 AC も更新する（変わった理由を 1 行添える。スコープ外発見を別 Issue の AC へ追記する場合は原則2 に従う）' "workflow-principles の 1 fix commit 経路に AC 同時更新がある"
contains "$REVIEW_POLICY" 'その場で Issue 本文の該当 AC も更新する（変わった理由を 1 行添える）' "review-response-policy の対応手順に AC 同時更新がある"

# 2 文書の検査面が同じであること。git-workflow.md が「同じ検査を直接呼べる」と
# 書いている以上、片方だけ commit-body を落とすと同じ PR で結果が割れる。
echo
echo "-- 2 文書の検査面パリティ --"
SURFACE_MARKER='"commit-body:" + .oid[0:7]'
contains "$FINISH" "$SURFACE_MARKER" "finish.sh の検査面がコミット本文を含む"
contains "$WORKFLOW" "$SURFACE_MARKER" "git-workflow.md の検査面がコミット本文を含む"
HEADLINE_MARKER='"commit:" + .oid[0:7]'
contains "$FINISH" "$HEADLINE_MARKER" "finish.sh の検査面がコミット件名を含む"
contains "$WORKFLOW" "$HEADLINE_MARKER" "git-workflow.md の検査面がコミット件名を含む"

# ---- Refs 運用の判定（post-merge: の印） -------------------------------------
# 手順書のフェンスを抜き出して stub gh で実行する。文面の針だけでは、コマンドが壊れても
# 文字が残る限り緑になる。読めない本文は「印なし」ではなく判定不成立へ倒れることも見る。
echo
echo "-- Refs 運用の判定（git-workflow.md のフェンスを実行） --"

JUDGE_HEADING='**Refs 運用の判定（`post-merge:` の印）**'
JUDGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/closing-keyword-guard.XXXXXX")" \
  || { echo "✗ closing-keyword-guard verify: 一時ディレクトリを作れません" >&2; exit 1; }
JUDGE_SCRIPT="$JUDGE_DIR/judge.sh"
awk -v heading="$JUDGE_HEADING" '
  !seen && index($0, heading) == 1 { seen = 1; next }
  seen && !inside && /^```bash$/ { inside = 1; next }
  inside && /^```$/ { found = 1; exit }
  inside { print }
  END { exit found ? 0 : 1 }
' "$WORKFLOW" > "$JUDGE_SCRIPT" && [[ -s "$JUDGE_SCRIPT" ]] \
  && ok "判定のフェンスを抜き出せる" || bad "判定のフェンスが見つからない（見出し: ${JUDGE_HEADING}）"

mkdir -p "$JUDGE_DIR/bin"
cat > "$JUDGE_DIR/bin/gh" <<'STUB'
#!/usr/bin/env bash
[[ "${STUB_GH_FAIL:-0}" == 1 ]] && { echo "stub gh: failed" >&2; exit 1; }
# 別の Issue を読むと、緑のまま別物を判定する
[[ "$*" == "issue view ${ISSUE_NUM} --json body --jq .body" ]] || { echo "stub gh: unexpected: $*" >&2; exit 9; }
cat "$STUB_GH_BODY"
STUB
chmod +x "$JUDGE_DIR/bin/gh"

JUDGE_OUT=""
JUDGE_STATUS=0
run_judge() { # <Issue 本文> [gh を失敗させるなら 1] [bash の -o へ渡す option]
  printf '%s\n' "$1" > "$JUDGE_DIR/body.md"
  JUDGE_OUT="$(PATH="$JUDGE_DIR/bin:$PATH" ISSUE_NUM=373 STUB_GH_BODY="$JUDGE_DIR/body.md" \
    STUB_GH_FAIL="${2:-0}" bash ${3:+-o "$3"} "$JUDGE_SCRIPT" 2>/dev/null)" && JUDGE_STATUS=0 || JUDGE_STATUS=$?
}
assert_judge() { # <ラベル> <期待 rc> <期待 stdout>
  if [[ "$JUDGE_STATUS" == "$2" && "$JUDGE_OUT" == "$3" ]]; then
    ok "$1"
  else
    bad "$1（rc=${JUDGE_STATUS} / 期待 $2、stdout=${JUDGE_OUT} / 期待 $3）"
  fi
}

run_judge $'## 受け入れ条件\n\n- [ ] 実装する\n- [ ] post-merge: 公開リリース後に確かめる'
assert_judge "未チェックの印があれば Refs" 0 "Refs"
run_judge $'- [x] 実装する\n  - [ ] post-merge: 字下げされた項目'
assert_judge "字下げされた印も読む" 0 "Refs"
run_judge $'- [ ] 実装する\n- [x] テストする'
assert_judge "印の無い Issue は Closes" 0 "Closes"
run_judge $'- [x] post-merge: 測り終えた項目'
assert_judge "チェック済みの印は数えない" 0 "Closes"
run_judge $'- [ ] **Given** `post-merge:` の印が付いた項目を持つ Issue'
assert_judge "項目の文中で印に触れるだけの行は数えない" 0 "Closes"
run_judge ''
assert_judge "空の本文は Closes" 0 "Closes"
run_judge $'- [ ] post-merge: 読めない回' 1
assert_judge "本文を読めない回は判定不成立で止まる（Closes と出さない）" 2 ""
# 呼び出し元が pipefail のとき、パイプ容量を超える本文で一致が不一致へ反転しないこと。
# パイプで grep -q へ渡す形はここで Closes を返し、未完了の Issue を閉じる側へ倒れる。
JUDGE_LARGE_FILLER="$(printf '%262144s' '' | tr ' ' 'x')"
run_judge "- [ ] post-merge: 大きな本文の先頭の項目
${JUDGE_LARGE_FILLER}" 0 pipefail
assert_judge "pipefail と大きな本文でも印を読む" 0 "Refs"

# 規約どおりの本文の 1 行目を、/close-issue の抽出器が Refs として読むこと。
# 散文やコード span の closing keyword は CLOSES= に混ぜず、PROSE / QUOTED に分ける。
judge_refs_sets() { # <PR 本文>
  (
    # shellcheck source=../../scripts/lib/merge-message.sh
    . "$PLUGIN_ROOT/scripts/lib/merge-message.sh"
    ff_merge_issue_sets owner/repo "$1" "" "$(bash "$GUARD" --list-keywords 2>/dev/null)" || exit 1
    printf 'REFS=%s CLOSES=%s TEXT_PROSE=%s TEXT_QUOTED=%s\n' "$REFS_ONLY" "$CLOSES_UNION" "$CLOSES_TEXT_ONLY_PROSE" "$CLOSES_TEXT_ONLY_QUOTED"
  ) 2>/dev/null
}
# 番号は変数で持つ（公開ミラーへ同期される test の追加行に裸の番号参照を書かない）
JUDGE_NUM=373
JUDGE_OTHER_NUM=99
JUDGE_SETS="$(judge_refs_sets "Refs #${JUDGE_NUM}（公開リリース後の確認が残るため open を維持する）")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS=owner/repo#${JUDGE_NUM} CLOSES= TEXT_PROSE= TEXT_QUOTED=" ]]; then
  ok "規約どおりの 1 行目は Refs だけに分類される"
else
  bad "規約どおりの 1 行目が Refs だけに分類されない（${JUDGE_SETS}）"
fi
JUDGE_SETS="$(judge_refs_sets "Refs #${JUDGE_NUM}（Closes #${JUDGE_OTHER_NUM} は別件）")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS=owner/repo#${JUDGE_NUM} CLOSES= TEXT_PROSE=owner/repo#${JUDGE_OTHER_NUM} TEXT_QUOTED=" ]]; then
  ok "理由の文の散文 closing keyword は CLOSES に入れず TEXT_PROSE へ分類する"
else
  bad "理由の文の散文 closing keyword の扱いが期待と違う（${JUDGE_SETS}）"
fi
JUDGE_SETS="$(judge_refs_sets "Refs #${JUDGE_NUM}（\`Closes #${JUDGE_OTHER_NUM}\` を引用）")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS=owner/repo#${JUDGE_NUM} CLOSES= TEXT_PROSE= TEXT_QUOTED=owner/repo#${JUDGE_OTHER_NUM}" ]]; then
  ok "コード span 内の closing keyword 引用は CLOSES にも TEXT_PROSE にも入れず TEXT_QUOTED へ分類する"
else
  bad "コード span 内 closing keyword 引用の扱いが期待と違う（${JUDGE_SETS}）"
fi
JUDGE_SETS="$(judge_refs_sets "$(printf 'Closes #%s\n\n本文 `Fixes #%s` の例' "$JUDGE_NUM" "$JUDGE_OTHER_NUM")")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS= CLOSES=owner/repo#${JUDGE_NUM} TEXT_PROSE= TEXT_QUOTED=owner/repo#${JUDGE_OTHER_NUM}" ]]; then
  ok "独立行 Closes とコード span 引用が混在すると独立行のみ CLOSES、引用のみ TEXT_QUOTED になる"
else
  bad "独立行 Closes とコード span 引用の混在分類が期待と違う（${JUDGE_SETS}）"
fi
JUDGE_SETS="$(judge_refs_sets "$(printf 'Refs #%s\n\n    Closes #%s' "$JUDGE_NUM" "$JUDGE_NUM")")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS=owner/repo#${JUDGE_NUM} CLOSES= TEXT_PROSE= TEXT_QUOTED=owner/repo#${JUDGE_NUM}" ]]; then
  ok "4スペース字下げコード内の Closes は Refs 運用を打ち消さず TEXT_QUOTED になる"
else
  bad "4スペース字下げコード内 Closes の分類が期待と違う（${JUDGE_SETS}）"
fi
JUDGE_SETS="$(judge_refs_sets "$(printf 'Refs #%s\n\n例 `see\nCloses #%s\nend`' "$JUDGE_NUM" "$JUDGE_OTHER_NUM")")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS=owner/repo#${JUDGE_NUM} CLOSES= TEXT_PROSE= TEXT_QUOTED=owner/repo#${JUDGE_OTHER_NUM}" ]]; then
  ok "複数行インラインコード span 内の Closes は CLOSES に混ぜず TEXT_QUOTED になる"
else
  bad "複数行インラインコード span 内 Closes の分類が期待と違う（${JUDGE_SETS}）"
fi
JUDGE_SETS="$(judge_refs_sets "$(printf 'Refs #%s\n\n```md\n    ```\nCloses #%s\n```' "$JUDGE_NUM" "$JUDGE_NUM")")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS=owner/repo#${JUDGE_NUM} CLOSES= TEXT_PROSE= TEXT_QUOTED=owner/repo#${JUDGE_NUM}" ]]; then
  ok "フェンス内の4スペース字下げ三連バッククォートは終端にならず次行の Closes も TEXT_QUOTED のまま Refs を守る"
else
  bad "フェンス内の4スペース字下げ三連バッククォートの扱いが期待と違う（${JUDGE_SETS}）"
fi
JUDGE_SETS="$(judge_refs_sets "$(printf 'Refs #%s\n\n<!-- comment para 1\n\ncomment close -->\n~~~bash\nCloses #%s\n~~~' "$JUDGE_NUM" "$JUDGE_OTHER_NUM")")" || JUDGE_SETS="抽出失敗"
if [[ "$JUDGE_SETS" == "REFS=owner/repo#${JUDGE_NUM} CLOSES= TEXT_PROSE= TEXT_QUOTED=owner/repo#${JUDGE_OTHER_NUM}" ]]; then
  ok "複数段落 HTML コメント閉鎖の直後にあるコードフェンスが開き中の Closes が TEXT_QUOTED になる"
else
  bad "複数段落 HTML コメント直後のコードフェンス判定が期待と違う（${JUDGE_SETS}）"
fi

rm -rf "$JUDGE_DIR"

echo
MERGE_HOOK_CASES="$SCRIPT_DIR/merge-hook-cases.sh"
if [ ! -r "$MERGE_HOOK_CASES" ] || [ ! -s "$MERGE_HOOK_CASES" ]; then
  bad "merge hook case helperが無い/読めない/空"
elif ! . "$MERGE_HOOK_CASES" || [ "$(type -t closing_merge_hook_cases)" != function ]; then
  bad "merge hook case関数が無い"
else
  MERGE_CASES_BEFORE=$((PASS+FAIL))
  closing_merge_hook_cases
  if [ $((PASS+FAIL)) -le "$MERGE_CASES_BEFORE" ]; then bad "merge hook case集合が空"; else ok "merge hook追加層がassertionへ到達"; fi
fi

if [[ "$FAIL" -gt 0 ]]; then
  echo "✗ closing-keyword-guard verify: $FAIL 件失敗 / $PASS 件成功" >&2
  exit 1
fi

echo "✓ closing-keyword-guard verify: 全 $PASS 件 pass"
