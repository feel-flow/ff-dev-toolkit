#!/usr/bin/env bash
# 空振り検出: 保存状態の重複キー拒否を外すと、同一 HEAD と別 HEAD の判定関数の検査が各 1 件赤になる。保存直後の状態を受理する正対照を含む無変異 40 件は全件緑（2026-11-29 macOS）。
# 空振り検出: 明示退避のfocused対照（3hostの通常往復を除く）は最終51/0。同branch照合・全世代request・marker整合・partial lock・report-last・在庫再照合・series照合・復旧command・分類互換を個別に反転すると各4/7/1/18/7/5/2/1/2件赤（2026-10-22）。moduleとcasesの不在/不可読/空、casesの名前だけ/関数名変更は全てrc1で停止し、空集合を緑にしない。syntaxは保存SHA一致の変異sourceで個別rc0を確認。
# 空振り検出: R1復帰回帰は無変異18/0、元HEAD 69c3eb7dの不変runtimeでは5/9へ赤転（env config/base・Critical案内・detached・空fresh通知）。追加関数の不在と空のassertion集合はそれぞれrc1で停止（2026-10-22 実測）。
# 空振り検出: R2復帰回帰は22/0、修正前5a90c9a0では19/3へ赤転（非委譲full/fastのfresh案内）。full委譲のtemplate往復とfast拒否templateは保持し、非委譲2routeは案内されたfreshでrequest無しに完了する。追加関数不在・空集合は各rc1（2026-10-22 実測）。
# 空振り検出: 実hook完了レーンの退避回帰は24/0。制御directoryの退避除外を外すと22/2、活動中・不正な完了記録の検査を外すと6/18へ赤転。別copyでcase呼出だけを空化すると24件の下限照合がrc1で停止する（2026-10-28実測、Issue `#2429`）。
# 空振り検出: 委譲応答の実体参照ガードと transcript 抽出回帰は44/0（全体318/0）。実体参照検出無効化/allowバイパス/退避移動化/truncated検査外し/symlink検査外し/SIGPIPE早期exit化/本文破損/handoff案内削除/fast時allow拒否削除の9変異で各11/11/11/7/5/1/6/1/1件赤転、無害コメント変更の1対照は緑維持（SURVIVED 0、2026-11-15実測、Issue `#2781`）。entity-guard-cases不在・空・関数欠落・44件未満は下限照合でrc1停止。
# 空振り検出: 抽出書き込みの Windows 互換と例外時一時ファイル回収の追加 4 件は、無変異で 4/0（entity-guard-cases 全 62 件）。fchmod ガード外し（無条件 os.fchmod）/ fchmod 呼び出し削除 / finally による非 OSError 時の一時ファイル削除の OSError 限定戻しの 3 単一変異で、それぞれ no-fchmod / fchmod-0600-enforced / non-oserror-cleanup の各 1 件が赤転（2026-12-02 実測、Issue `#3132`）。当時の entity-guard-cases 下限は POSIX 62 件 / 非 POSIX 60 件（現行の下限は Issue `#3414` の行）。
# 空振り検出: エージェント ID による取り出し（Issue `#3293`）の追加 26 件（entity-guard-cases 23 件 + 他 lane の取り出し案内 3 件）は無変異 26/0（全体 366/0、2026-12-20 WSL 実測）。ID の文字種検査外し / 別セッションまで検索 / 複数一致の拒否外し / realpath 照合外し / セッション ID 未設定の案内外し / claude-code の案内を transcript 形へ戻す / 他 lane の案内を ID 形にする / 先行走査で --agent-id を衝突扱いにする、の 8 単一変異で、それぞれ 5/1/1/1/1/1/3/14 件が赤転（SURVIVED 0）。当時の entity-guard-cases 下限は POSIX 85 件 / 非 POSIX 83 件（現行の下限は Issue `#3414` の行）。
# 空振り検出: レビュー 1〜2 巡目の追加 12 件（Issue `#3293`。entity-guard-cases の agent-id 系は計 35 件）は無変異で全体 378/0（2026-12-21 WSL 実測）。調べられない置き場を不在扱い / root を綴りで比較 / root の重複除去外し / セッション ID の前方一致化 / empty transcript の案内外し / パス形への逃げ道の案内外し / 重複 --agent-id を位置違い扱い / dir_fd の無い経路の読み取りを壊す、の 8 単一変異で、それぞれ 2/1/1/1/1/3/1/1 件が赤転。上の行の 8 変異は同じ日の再測で 5/3/1/2/2/3/3/23 件が赤転（SURVIVED 0）。当時の entity-guard-cases 下限は POSIX 97 件 / 非 POSIX 95 件（現行の下限は Issue `#3414` の行）。
# git-path-isolation: 固定 PATH は実 CLI / yq / 更新 CLI の混入と不在検査の偽緑を防ぐ。
# git の親ディレクトリ全体は追加しない（同居する CLI も露出するため）。Xcode 障害時は
# DEVELOPER_DIR=/Library/Developer/CommandLineTools bash plugins/ff-dev-toolkit/tests/multi-agent-host-delegation/verify.sh
# を使う。正本: docs/04-quality/TESTING.md「ホスト git 障害時の切り分け」。
#
# multi-agent-host-delegation: claude-code レーンを CLI spawn ではなくホストのセッション内
# エージェントで走らせる選択肢。
#
# 背景: claude-code レーンは `claude` CLI を別プロセスとして起動するため、その CLI が
# ログインしているアカウントの利用枠が尽きると、ホスト側のセッションが別アカウントで
# 動き続けていてもこのレーンだけ実行できない。`claude auth` には呼び出し単位のアカウント
# 選択が無い（実測 / claude 2.1.263）ので CLI 側では解決できず、実行主体をホストへ移す
# 選択肢を足すのが本機能。
#
# 固定する契約:
#   (1) --delegate-to-host では claude-code の CLI を 1 回も起動しない（起動回数 0）
#   (2) 委譲したタスクの handoff が **stdout** に出て、prompt-file と output-file を名指しする
#   (3) 委譲待ちの終了コードは 3（失敗の 1 とは別の値。「ホストを待てばよい」と
#       「レビューが失敗した」を混同させない）
#   (4) 統合レポートが当該観点を DELEGATED として載せ、かつ INCOMPLETE を名乗る
#       （消費側ゲートはこの語で未完了を判定する）
#   (5) ホストが所定パスへ書いた結果を再実行が受理し、CLI 起動経路と同じヘッダーで保存する
#   (6) 別 HEAD の応答は新世代へ採らず、旧世代の証跡を元のパスに保つ
#   (7) レビュー本文として成立しない応答（重大度行なし）は受理しない
#   (8) `claude` が未導入でも委譲経路は成立する（観点が fallback CLI へ再配分されない）
#   (9) 既定（フラグ無し）は従来どおり CLI を起動する — 委譲は既定の挙動を変えない
#  (10) 委譲に対応しないアダプタは --delegate-dir を拒否する（効かないつまみにしない）
#  (11) review 以外の task と、対象レーンがプランに無い実行は拒否する
#  (12) --sequential 経路でも同じ（並列経路とは別実装なので、片方だけ直すと退行が隠れる）
#  (13) 失敗したレーンがあるときは終了コード 1 が 3 より優先され、handoff は出続ける
#  (14) 前回の未解消 Critical は、委譲待ちの観点について保持される（pre-push ゲートの fail-open 防止）
#  (15) 自分で incomplete / discarded を名乗る応答は受理しない（本文全体を走査する）
#  (16) 正規ヘッダー付きの応答はヘッダーを二重にせず受理する
#  (17) 採用結果を書けない実行は fail-loud で止まり、世代別のホスト応答を残す
#  (18) 応答パスの symlink は受理しない（指し先を本文として受理しない）
#  (19) 委譲を残したままフラグを落とした実行は、結果を消す前に中断する
#  (20) --fresh との併用は拒否する（回収より前に退避され収束しないため）
#  (21) 複数観点の部分受理が --resume で収束する（受理済みが再委譲されない）
#  (22) 委譲待ちのあいだに結果パスへ現れたファイルを、本文にも Critical 判定にも採らない
#  (23) 新 HEAD の応答は最初の resume で採用し、遅い旧世代の応答を混ぜない
#  (23b) 単独 adapter の legacy digest / superseded 保護も維持する
#  (27) 同 HEAD の description / wrapper route 違いは全成果物・起動数を変えず拒否する
#  (28) metadata の欠落・破損等は同 HEAD / 新 HEAD の両方で証跡を守って停止する
#  (29) state 不在の plan 外 CLI symlink は辿らず、対象レーンの実行を続ける
#  (30) 保存 manifest の委譲レーンは今回の plan 外でも unsafe symlink を拒否する
#  (31) state 保存後・dispatch 前の中断は同じ世代で再開し、次1回の応答を採用する
#  (24) 部分書き込み（ヘッダーだけ無事）を受理成功と判定しない
#  (26) codex-cli / grok-cli ホストの委譲と、ホストのレーンでない値の拒否・別レーンの未回収 handoff の保護・
#       grok ホストでの委譲案内（Issue `#2118`）
#  (25) 型付き判定行（ADR-065）の契約が委譲プロンプトに載り、型付き行だけの応答を CLI 起動
#       経路と同じ共有関数で受理する。散文だけの応答は受理せず（ADR-066）、正規形の理由で
#       退避して `<レーン>/<観点>` を名指しした拒否の診断を出す（(5a)）
#
# 変異検出: task_is_delegated を常に偽へ倒すと (1)(2)(3)(4)(8)(12) が赤。
#           review_body_present の呼び出しを外すと (7) が赤。
#           delegation_response_declares_incomplete の走査を先頭 1 段落へ戻すと (15) が赤。
#           task_left_perspective_unproven から委譲待ちを外すと (14) が赤。
#           Critical 判定ループの委譲待ちガードを外すと (22) が赤。
#           回収の「未応答の handoff があるときだけ」条件を外すと (21) が赤。
#           delegation_output_written の本文一致検査を外すと (24) が赤。
#           build_prompt の Typed Verdict Lines 見出しを外すと (25) のプロンプト検査が赤。
#           C4（ADR-066）の変異（2026-09-25 実測）: 受理モードを散文でも受理する形へ戻すと (5a) の拒否・退避と (5) が赤（4 件）。
#           拒否の診断を外すと (5a) の診断検査が赤。委譲の退避理由を正規形の定数から旧文面へ戻すと (5a) の理由検査が赤。
#           レビュー 1 巡目の fix（同日実測）: review_body_present の awk 異常終了を rc1（型付き行なし）へ畳む、または
#           委譲の退避理由を review_body_refusal_clause から正規形の固定文へ戻すと (5b) が赤。
# 空振り検出: metadata整合性拡張前の(23)(23b)(27)(28)(29)(30)は無変異34/0。同HEADの早期照合を無効化すると30/4（description/routeの無変更拒否・初回command表示・1回回復）、generationを固定すると31/3（世代分離・B初回採用・旧証跡保全）へ赤転（2026-10-22 実測）。各変異は独立fixtureへ1回だけ適用し、前後SHA256とrc・赤assertionを記録。
# 空振り検出: (29)(30)は現行2/0。全CLIを検査した修正前snapshotでは(29)だけ赤1/1、保存manifestの委譲laneを拾う条件を外す単一変異では(30)だけ赤1/1（2026-10-22 実測）。無関係なsymlinkのskipと、保存委譲laneの拒否を相互の対照として固定。
# 空振り検出: metadata整合性拡張後の(23)(28)(31)は無変異44/0。headとmanifestの照合だけを外すとvalid-headの4件が赤40/4、generationとgeneration-hashの照合だけを外すとvalid-generation/有効hash差替の8件が赤36/8（2026-10-22 実測）。同/新HEAD・元argv/description落ちを測り、新HEAD正常退役・state-only再開と次1回採用は両変異でも緑。各変異の1回適用・前後SHA256・rcを記録。
# 空振り検出: JSONL の行の分け方（Issue `#3414`。entity-guard-cases に足した U+2028 / U+2029 / U+0085・CRLF・途中の空行の検査）は無変異で全体 385/0（2026-12-26 macOS 実測）。行の分け方を splitlines() へ戻す変異で、ツールの結果に入る回と応答の本文に入る回の 2 件だけが赤転（383/2）。あとから足した末尾に余る空行の 2 件は entity-guard-cases だけの実行で 106/0、末尾の改行を全部落とす変異で 7 件が赤転（この 2 件と、同じ出力先が無いことを見る後続の 5 件）。entity-guard-cases 下限（POSIX 106 件 / 非 POSIX 104 件）未満は rc1 停止。
# 空振り検出: 既定の出力先の切り替え（Issue `#3416`。cases/redirected-output.sh の 11 件）は無変異 11/0（2026-12-26 macOS 実測）。切り替えをしない / 置き場を固定の名前へ戻す / --resume でも切り替える / --archive-only でも切り替える / 表示するコマンドから切り替え先を落とす / 途中のレポートの案内を消す / 拒否の理由をパスを含む文の全体から探す、の 7 単一変異で、それぞれ 7/7/1/1/2/1/7 件が赤転（SURVIVED 0）。sticky で書ける /tmp が無い環境では測れず、その旨の 1 件だけになる。
#
# 実 CLI は 1 つも起動しない（claude / codex を stub で覆う）。書き込み不可の環境では skip。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/multi-agent.sh scripts/multi-review.sh scripts/lib/multi-agent-*.sh
# run-all-depends: scripts/adapters/ scripts/lib/adapter-common-*.sh scripts/lib/knowledge-read-acl.ps1
# run-all-depends: scripts/agent-config.yaml scripts/perspectives/review/ scripts/perspectives/explore/ scripts/review-evidence.py
# run-all-depends: hooks/guard-review-in-flight.sh hooks/asdd-hook-gate.sh
# run-all-depends: tests/lib/git-fixture.sh tests/lib/adapter-env-isolation.sh tests/lib/multi-agent-sources.sh
# run-all-not-depends: /docs/04-quality/TESTING.md ヘッダの案内（git 障害時の切り分け手順の参照先）。中身は読まない
# run-all-depends: tests/lib/suite-cases.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
# fixture リポジトリの identity を呼び出し元へ漏らさない（経緯は tests/lib/git-fixture.sh のヘッダ）
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"

MULTI_AGENT="$PLUGIN_ROOT/scripts/multi-agent.sh"
CLAUDE_ADAPTER="$PLUGIN_ROOT/scripts/adapters/claude-code-adapter.sh"
CODEX_ADAPTER="$PLUGIN_ROOT/scripts/adapters/codex-cli-adapter.sh"

for f in "$MULTI_AGENT" "$CLAUDE_ADAPTER" "$CODEX_ADAPTER"; do
  [ -f "$f" ] || {
    echo "✗ 対象ファイルが見つかりません: $f" >&2
    exit 1
  }
done

# shellcheck source=../lib/adapter-env-isolation.sh
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
# shellcheck source=../lib/multi-agent-sources.sh
. "$SCRIPT_DIR/../lib/multi-agent-sources.sh"
# 抽出源は入口と構成ファイル（scripts/lib/multi-agent-*.sh）の全部。MULTI_AGENT_CROSS_REVIEW は
# 構成ファイルにだけ現れるので、構成ファイルを渡し忘れると fail-closed で止まる
ma_sources_load "${MULTI_AGENT%/*}"
build_isolate_env "MULTI_AGENT_CONFIG MULTI_AGENT_MODEL_CLAUDE_CODE MULTI_AGENT_CROSS_REVIEW" \
  "${MA_SOURCES[@]}" "$PLUGIN_ROOT"/scripts/adapters/*.sh
unset_isolated_vars

# rc=0 でも -d を検査する — 2>&1 の合流は「成功 + stderr 警告」の環境で変数へ
# 警告文が混入し、以後の処理が原因不明の失敗に化けるため。
if _ff_mktemp_out="$(mktemp -d 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TMP="$_ff_mktemp_out"
else
  echo "○ skip: 一時ディレクトリを作成できない環境のためスキップ（検査は1件も実行されていません）"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  exit 0
fi

FF_REACHED_END=0
_ff_exit_guard() {
  _ff_rc=$?
  rm -rf "$TMP"
  if [ "$_ff_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ multi-agent-host-delegation: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_ff_rc"
}
trap _ff_exit_guard EXIT
trap 'exit 130' HUP INT TERM

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

# --- レビュー対象の差分を持つ一時リポジトリ ---
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# レビュー巡回の上限（multi-agent.sh の review 本体が同じブランチの異なる HEAD を数える）は
# この suite の関心外。同じ feature/x で HEAD を進めながら review を何度も起動するので、
# 上限を 0（無効）に固定して直交させる（multi-agent-plan / guard-review-in-flight (a)〜(m) と同じ）
export FF_REVIEW_ROUND_LIMIT=0
unset FF_REVIEW_ROUND_ACK
REPO="$TMP/repo"
ff_git_fixture_init "$REPO" "host-delegation-test" "test@example.com"
cd "$REPO"
git config commit.gpgsign false
git switch -q -c develop
echo base > app.txt
git add app.txt
git commit -qm "init"
git switch -q -c feature/x
printf 'base\nchange\n' > app.txt
git add app.txt
git commit -qm "change"

# --- stub CLI 群 ---
# claude は**起動回数だけ**を数える。委譲経路で 1 度でも起動したら (1) が赤になる。
# codex は常に受理される最小のレビュー本文を返す（他レーンが従来どおり走ることの対照）。
STUB="$TMP/bin"
mkdir -p "$STUB"
CLAUDE_COUNT="$TMP/claude-count"
CODEX_COUNT="$TMP/codex-count"
export FF_TEST_CODEX_COUNT="$CODEX_COUNT"
: > "$CLAUDE_COUNT"
: > "$CODEX_COUNT"
cat > "$STUB/claude" <<SH
#!/usr/bin/env bash
n=\$( (cat "$CLAUDE_COUNT" 2>/dev/null || echo 0) )
echo "\$((n + 1))" > "$CLAUDE_COUNT"
cat >/dev/null
echo "- Critical: 0"
echo "- Important: 0"
echo "- verdict: none"
SH
cat > "$STUB/codex" <<'SH'
#!/usr/bin/env bash
cat >/dev/null
printf 'codex\n' >> "${FF_TEST_CODEX_COUNT:?}"
echo "- Critical: 0"
echo "- Important: 0"
echo "- verdict: none"
SH
cp "$STUB/codex" "$STUB/copilot"
cp "$STUB/codex" "$STUB/agy"
chmod +x "$STUB/claude" "$STUB/codex" "$STUB/copilot" "$STUB/agy"

# 空ファイル（起動 0 回）でも必ず数値を返す。`cat` の素の結果を使うと空文字になり、
# 比較が「0 と等しくない」へ倒れて、起動していないのに起動したと報告する。
claude_launch_count() {
  local n
  n="$(cat "$CLAUDE_COUNT" 2>/dev/null || true)"
  case "$n" in
    '' | *[!0-9]*) echo 0 ;;
    *) echo "$n" ;;
  esac
}
codex_launch_count() { wc -l < "$CODEX_COUNT" | tr -d ' '; }

# 世代の識別子は実装から作り直さず、ホストへ返したレコードから読む。
handoff_field() { # <stdout> <key> [perspective] [cli]
  awk -v key="$2" -v perspective="${3:-code-review}" -v cli="${4:-claude-code}" '
    function emit() { if (f["cli"] == cli && f["perspective"] == perspective && f[key] != "") print f[key] }
    /^--- task ---$/ { emit(); for (k in f) delete f[k]; next }
    /^<<<END-FF-DELEGATED-TASKS>>>$/ { emit(); for (k in f) delete f[k]; next }
    /^[A-Za-z-]+=/ { k=$0; sub(/=.*/, "", k); v=$0; sub(/^[^=]*=/, "", v); f[k]=v }
  ' "$1"
}
tree_hashes() { # <output-dir>。一覧と全バイトの両方を比較する（空集合も記録）。
  ( cd "$1" && find . \( -type f -o -type l \) -print | LC_ALL=C sort | while IFS= read -r file; do
      printf '%s ' "$file"
      if [ -L "$file" ]; then printf 'symlink='; readlink "$file"; else git hash-object "$file"; fi
    done )
}

# handoff は物理パス（orchestrator が OUTPUT_DIR を pwd -P で解決する）で名乗る。
# fixture の TMPDIR は macOS では /var -> /private/var の symlink 越しなので、
# $REPO の綴りのまま照合すると本文が正しくても一致しない。
REPO_PHYS="$(cd "$REPO" && pwd -P)"

# PATH は stub と最小限のシステムパスだけにする（ホストの本物の CLI を引かない）。
STUB_PATH="$STUB:/usr/bin:/bin:/usr/sbin:/sbin"

OUT_N=0
# ケース固有の env 代入（NAME=VALUE）。分離の後に足す（主担当ホストの印を立てるケース用。Issue `#2810`）
RUN_MA_ENV=()
# run_ma <label> <args...> → rc を RUN_RC、stdout/stderr を RUN_OUT / RUN_ERR へ
run_ma() {
  local label="$1"; shift
  OUT_N=$((OUT_N + 1))
  RUN_OUT="$TMP/out.${OUT_N}.${label}"
  RUN_ERR="$TMP/err.${OUT_N}.${label}"
  RUN_RC=0
  run_isolated PATH="$STUB_PATH" HOME="$TMP/home" ${RUN_MA_ENV[@]+"${RUN_MA_ENV[@]}"} \
    FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" bash "${MA_ENTRY:-$MULTI_AGENT}" "$@" > "$RUN_OUT" 2> "$RUN_ERR" || RUN_RC=$?
  local prompt response
  prompt="$(handoff_field "$RUN_OUT" prompt-file)"
  response="$(handoff_field "$RUN_OUT" output-file)"
  if [ -n "$prompt" ]; then PROMPT_FILE="$prompt"; fi
  if [ -n "$response" ]; then RESPONSE_FILE="$response"; fi
}

BASE_ARGS="--task review --mode cross-model --perspective code-review --base develop"

# shellcheck source=../lib/suite-cases.sh
. "$SCRIPT_DIR/../lib/suite-cases.sh"
suite_cases_source "$SCRIPT_DIR/cases" handoff-and-acceptance.sh
suite_cases_source "$SCRIPT_DIR/cases" state-and-host-variants.sh
suite_cases_source "$SCRIPT_DIR/cases" lineage-advice.sh
suite_cases_source "$SCRIPT_DIR/cases" redirected-output.sh
suite_cases_assert_all_sourced "$SCRIPT_DIR/cases"
# archive-only-cases:start
ARCHIVE_CASES_FILE="$SCRIPT_DIR/archive-only-cases.sh"
[[ -f "$ARCHIVE_CASES_FILE" && -r "$ARCHIVE_CASES_FILE" && -s "$ARCHIVE_CASES_FILE" ]] || { echo '✗ archive-only cases missing/unreadable/empty' >&2; exit 1; }
# shellcheck source=archive-only-cases.sh
. "$ARCHIVE_CASES_FILE"
[[ "$(type -t run_archive_only_cases)" == function ]] || { echo '✗ archive-only case function missing' >&2; exit 1; }
ARCHIVE_BEFORE=$((PASS + FAIL))
run_archive_only_cases
[[ $((PASS + FAIL - ARCHIVE_BEFORE)) -ge 34 ]] || { echo '✗ archive-only assertion collection empty/incomplete' >&2; exit 1; }
[[ "$(type -t run_archive_recovery_cases)" == function ]] || { echo '✗ archive recovery case function missing' >&2; exit 1; }
ARCHIVE_RECOVERY_BEFORE=$((PASS + FAIL))
run_archive_recovery_cases
[[ $((PASS + FAIL - ARCHIVE_RECOVERY_BEFORE)) -ge 22 ]] || { echo '✗ archive recovery assertion collection empty/incomplete' >&2; exit 1; }
# archive-only-cases:end

# completed-lane-cases:start
COMPLETED_LANE_CASES_FILE="$SCRIPT_DIR/completed-lane-cases.sh"
[[ ! -L "$COMPLETED_LANE_CASES_FILE" && -f "$COMPLETED_LANE_CASES_FILE" && -r "$COMPLETED_LANE_CASES_FILE" && -s "$COMPLETED_LANE_CASES_FILE" ]] || { echo '✗ completed lane cases missing/unreadable/empty' >&2; exit 1; }
# shellcheck source=completed-lane-cases.sh
. "$COMPLETED_LANE_CASES_FILE"
[[ "$(type -t run_completed_lane_cases)" == function ]] || { echo '✗ completed lane case function missing' >&2; exit 1; }
COMPLETED_LANE_BEFORE=$((PASS + FAIL))
run_completed_lane_cases
[[ $((PASS + FAIL - COMPLETED_LANE_BEFORE)) -ge 24 ]] || { echo '✗ completed lane assertion collection empty/incomplete' >&2; exit 1; }
# completed-lane-cases:end

# entity-guard-cases:start
ENTITY_GUARD_CASES_FILE="$SCRIPT_DIR/entity-guard-cases.sh"
[[ ! -L "$ENTITY_GUARD_CASES_FILE" && -f "$ENTITY_GUARD_CASES_FILE" && -r "$ENTITY_GUARD_CASES_FILE" && -s "$ENTITY_GUARD_CASES_FILE" ]] || { echo '✗ entity guard cases missing/unreadable/empty' >&2; exit 1; }
# shellcheck source=entity-guard-cases.sh
. "$ENTITY_GUARD_CASES_FILE"
[[ "$(type -t run_entity_guard_cases)" == function ]] || { echo '✗ entity guard case function missing' >&2; exit 1; }
ENTITY_GUARD_BEFORE=$((PASS + FAIL))
run_entity_guard_cases
ENTITY_GUARD_MIN=106
_eg_py="$(PATH="$STUB_PATH" command -v python3 || command -v python3 || true)"
if [[ -n "$_eg_py" ]] && ! "$_eg_py" -I -B -c 'import os, sys; sys.exit(0 if os.name == "posix" and hasattr(os, "fchmod") else 1)'; then
  ENTITY_GUARD_MIN=104
fi
[[ $((PASS + FAIL - ENTITY_GUARD_BEFORE)) -ge "$ENTITY_GUARD_MIN" ]] || { echo '✗ entity guard assertion collection empty/incomplete' >&2; exit 1; }
# entity-guard-cases:end

echo ""
echo "  PASS=${PASS} FAIL=${FAIL}"
if [ "$FAIL" -gt 0 ]; then
  echo "✗ multi-agent-host-delegation verify: ${FAIL} 件失敗" >&2
  FF_REACHED_END=1
  exit 1
fi
echo "✓ multi-agent-host-delegation verify: すべて通過"
FF_REACHED_END=1
