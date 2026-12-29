#!/usr/bin/env bash
# 空振り検出: headless-security の計画時代替名簿を空にする・error-handler-hunt を外す各変異は名簿照合が1件赤。grok-cli:* 全部へ広げる変異は非名簿観点の残存検査が1件赤。対照163検査は緑（2026-10-27 Linux、実測）。
# 空振り検出: headless-security の代替案内でGrok/securityの除外を外す・advice入力集合を空にする・元resumeを処理前rc=2にする・除外を他観点まで広げる4変異が各1件赤。対照137検査は緑（2026-10-23 macOS、実測）。
# 空振り検出: headless-security の必須ソース不在・読めない・空・名前だけ、planner/recovery入力集合の空、最終割当の無効化、元出力先の再利用が各1件赤。子の空出力・検査0件だけの出力・成功マーカー改名も親suiteが各1件赤。対照118検査/親155検査は緑、既存候補への衝突は未使用先へ移って緑（2026-10-23 macOS、実測）。固定検査総数ガードは使わない。
# 空振り検出: archive-onlyの早期分岐を無効にした単一変異でfull/fastのCLI-free検査が2件赤、衝突optionのcase集合を空にすると下限照合が1件赤（2026-10-22）。対象0件の正常退避と、検査集合0件の失敗を分ける。
# git-path-isolation: 固定 PATH は実 CLI / yq / 更新 CLI の混入と不在検査の偽緑を防ぐ。
# git の親ディレクトリ全体は追加しない（同居する CLI も露出するため）。Xcode 障害時は
# DEVELOPER_DIR=/Library/Developer/CommandLineTools bash plugins/ff-dev-toolkit/tests/multi-agent-plan/verify.sh
# を使う。正本: docs/04-quality/TESTING.md「ホスト git 障害時の切り分け」。
#
# multi-agent の perspective フィルタ解決・縮退表示の回帰テスト（Issue #183）。
# 実 CLI は起動せず、stub の存在だけを command -v で検出させた dry-run を使う。
#
# 空振り検出: sandbox probe の増分を数えられない入力（イベントログの置き場がディレクトリ・親ディレクトリを検索できない・probe 中にログが縮む・GROK_HOME も HOME も無い・probe の mktemp が失敗する）を黙る側へ倒すと「undetermined」系が赤になる。2026-09-25 実測（123 件中）: 不活性判定を目印 grep だけの旧形へ戻す（rc=0・目印なしで即 return 0）と 9 件（inert 4 件 + undetermined 5 件）、増分ではなく「ログに ProfileApplied があるか」で判定すると 1 件、未作成の判定から親ディレクトリの検索可否の確認を外すと 1 件、ProfileApplied 以外の行も数えると 1 件、縮みを合計でしか見ないと 1 件（旧置き場だけが縮むケース）、mktemp 失敗で黙ると 1 件が赤になる。親ディレクトリ検索不可のケースは root 等 chmod 000 を越えて検索できる実行者では部分 skip になる。
# 空振り検出（Issue `#2113`）: --route の拒否は exit 2 だけでなく注記を要求する — 拒否メッセージから「nothing was run」の行か部分再検証の形の行を消した変異、部分再検証の形を委譲の拒否にも出す変異は、どれも注記照合が赤（実測）。注記が 1 形でも欠ければ、その形の名前を赤の理由に並べる。
# 空振り検出（Issue `#2490`）: 正の整数の位置引数を Unknown option に戻す変異で、PR 番号を受理する検査が 13 件赤。空文字・非数字・未知オプション・0 と先頭 0 の 4 件は緑のまま。対照 159 件は緑（2026-11-02 Linux、実測）。
# 空振り検出（Issue `#3012`）: `should_inherit_continued_review_plan` の無効化変異は 19 件失敗、`exhausted)` 理由設定の削除変異は 2 件失敗、`run_continue_review_cases` の改名変異は関数不在で途中中断（rc=1）。`mutation-harness.sh` の無変異対照は全 205 件 pass（2026-11-26 macOS、実測）。
# 空振り検出: owners 出力の行末正規化が無いと、CRLF の引き継ぎが rc=2 で 1 件赤（macOS、実測）。
# 空振り検出: --probe-sandbox の read-only スロットから eval_readonly_prelaunch を外し run_sandbox_probe へ戻す変異で write-granted 2 件と grants-unknown 2 件の計 4 件が赤（218/4、rc=1）、probe_cli_sandbox の cd REPO_ROOT を外す変異でサブディレクトリ起動 1 件が赤（222/1、rc=1、2026-11-30 macOS 隔離コピー実測。無変異対照 223/0）。
# 空振り検出（Issue `#3427`）: 主担当の食い違いの案内を常に黙らせる変異は 8 件、`--route full` の限定を外す変異は 4 件、従量課金の CLI を候補から外す条件を消す変異は 3 件、ホスト自身が除外されていても委譲を案内する変異は 2 件が赤。主がホストと一致する回・印が 2 つの回・明示委譲の回の除外を外す各変異、副を実計画でなく設定から書く変異、計画を組めない 3 か所（主が無い・CLI が 1 本も無い・全部除外）の呼び出しを消す各変異、ホストの印で計画を変える変異は各 1 件が赤。出さない経路の集合と計画を組めない環境の集合は、空にすると件数照合が各 1 件赤。無変異対照は該当節 23 件とも緑（2026-12-28 Linux、該当節だけの写しで実測）。
#
# run-all-required: no — 一時領域が無い環境の skip を許容する（一時領域依存 suite の必須判断で名簿へ載せなかった側。必須へ昇格するなら REQUIRED_SUITES へ移す）
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/multi-agent.sh scripts/multi-review.sh scripts/lib/multi-agent-*.sh scripts/review-evidence.py
# run-all-depends: scripts/adapters/ scripts/lib/adapter-common-*.sh scripts/lib/knowledge-read-acl.ps1
# run-all-depends: scripts/agent-config.yaml scripts/perspectives/
# run-all-depends: tests/lib/git-fixture.sh tests/lib/adapter-env-isolation.sh tests/lib/multi-agent-sources.sh
# run-all-not-depends: /docs/04-quality/TESTING.md ヘッダの案内（git 障害時の切り分け手順の参照先）。中身は読まない
# run-all-not-depends: scripts/templates/codex-review.sh 検査名の文言でエラー文の出所として名前を出すだけ。読まない
# run-all-not-depends: scripts/review-route.sh 接続の説明コメント。suite は multi-review.sh へ --route を直接渡し起動しない
# run-all-not-depends: scripts/mutation-harness.sh 説明の言及（変異の実測に使った道具で、suite は実行しない）

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
# fixture リポジトリの identity を呼び出し元へ漏らさない（Issue #1348 / #1368）
# fixture リポジトリの identity を呼び出し元へ漏らさない（Issue #1348 / #1368）
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"

MULTI_AGENT="$PLUGIN_ROOT/scripts/multi-agent.sh"

[ -f "$MULTI_AGENT" ] || { echo "✗ multi-agent.sh が見つかりません" >&2; exit 1; }

# 実行環境の MULTI_AGENT_* からの分離（Issue #374 / #378 / #383）。
# orchestrator は --config 未指定時に $MULTI_AGENT_CONFIG を最優先で読むため、
# ホストが export していると suite が意図した config（プロジェクト直下 or 同梱既定）が
# 実行環境の指定にすり替わる（実測: MULTI_AGENT_CONFIG=/no/such/config.yaml で rc=1）。
# **存在検査より後に置くこと。** 先に置くと multi-agent.sh が無い環境で grep が rc=2 を
# 返し、「抽出が失敗しました」という分離機構側の診断が先に出て、真因である
# 「multi-agent.sh が見つかりません」が隠れる（既存の存在検査が事実上デッドコードになる）。
# shellcheck source=../lib/adapter-env-isolation.sh
source "$PLUGIN_ROOT/tests/lib/adapter-env-isolation.sh"
# shellcheck source=../lib/multi-agent-sources.sh
source "$PLUGIN_ROOT/tests/lib/multi-agent-sources.sh"
# 抽出源には**アダプタ実装も渡す**。この suite の dry-run は sandbox probe 経由で
# grok アダプタを実際に起動する（アダプタは adapter-common.sh を source する）ので、
# orchestrator だけを渡すと MULTI_AGENT_MODEL_GROK_CLI / FF_TIMEOUT_* がホストから
# 素通りし、probe の起動条件が実行環境次第で変わる（lib ヘッダーの「保護されるのは
# 渡した FILE... の中に現れる名前だけ」）。センチネルは抽出源ごとに 1 本ずつ:
#   MULTI_AGENT_CONFIG          → multi-agent.sh
#   MULTI_AGENT_MODEL_GROK_CLI  → grok-cli-adapter.sh
#   FF_TIMEOUT_KILL_GRACE       → adapter-common.sh（入口を渡すと構成ファイルも抽出する）
ADAPTERS_DIR="$PLUGIN_ROOT/scripts/adapters"
# 抽出源は入口と構成ファイル（scripts/lib/multi-agent-*.sh）の全部。MULTI_AGENT_CROSS_REVIEW は
# 構成ファイルにだけ現れるので、構成ファイルを渡し忘れると fail-closed で止まる
ma_sources_load "${MULTI_AGENT%/*}"
build_isolate_env "MULTI_AGENT_CONFIG MULTI_AGENT_MODEL_GROK_CLI FF_TIMEOUT_KILL_GRACE MULTI_AGENT_CROSS_REVIEW" \
  "${MA_SOURCES[@]}" \
  "$ADAPTERS_DIR/grok-cli-adapter.sh" \
  "$ADAPTERS_DIR/adapter-common.sh"

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

# 一時領域は Grok の既知の書き込み許可ルート（/tmp・${TMPDIR}・/private/var/folders）の
# 外へ置く。mktemp の stderr は捨てず、失敗理由を残す。
_ff_probe_parent="$(CDPATH='' cd "$PLUGIN_ROOT/../.." && pwd -P)"
_ff_tmpdir_prefix="${TMPDIR:-/nonexistent-tmpdir}"
_ff_tmpdir_prefix="${_ff_tmpdir_prefix%/}/"
case "${_ff_probe_parent}/" in
  /tmp/*|/private/tmp/*|/var/tmp/*|/private/var/tmp/*|/private/var/folders/*|"${_ff_tmpdir_prefix}"*)
    _ff_probe_parent="${XDG_CACHE_HOME:-${HOME:-}/.cache}/ff-dev-toolkit"
    mkdir -p "$_ff_probe_parent" 2>/dev/null || true ;;
esac
if _ff_mktemp_out="$(mktemp -d "$_ff_probe_parent/.ff-sandbox-probe.XXXXXX" 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TMP="$(CDPATH='' cd "$_ff_mktemp_out" && pwd -P)" || exit 1
else
  echo "○ skip: 一時ディレクトリを作成できない環境のためスキップ"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  exit 0
fi
# set -e 下で途中死すると、trap の中では $? が 0 になりうる。それだけを頼りにすると
# 「最後まで走った」と「途中で落ちた」が同じ結果になり、検査が fail-open する
# （実測: 追加した検査が非 0 を返してスイートが無言で打ち切られ、run-all では
#  出力ゼロのまま失敗した）。最終行のセンチネルを見る。
FF_REACHED_END=0
_cleanup() {
  # sandbox の「親ディレクトリを検索できない」ケースが途中で落ちても消せるよう権限を戻す
  chmod -R u+rwx "$TMP" 2>/dev/null || true
  rm -rf "$TMP"
  if [[ "$FF_REACHED_END" -ne 1 ]]; then
    echo "✗ multi-agent-plan verify: スイートが最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
}
trap _cleanup EXIT
trap 'exit 130' HUP INT TERM

REPO="$TMP/repo"
STUB="$TMP/stub-bin"
mkdir -p "$REPO" "$STUB"

ff_git_fixture_init "$REPO" "multi-agent-plan-test" "test@example.com"
git -C "$REPO" config commit.gpgsign false
git -C "$REPO" switch -q -c develop
printf '%s\n' base > "$REPO/app.txt"
git -C "$REPO" add app.txt
git -C "$REPO" commit -qm "init"
git -C "$REPO" switch -q -c feature/x

# 全 CLI を「導入済み」にする。dry-run なので stub 自体は起動されない。
for name in agy claude codex copilot grok; do
  printf '%s\n' '#!/usr/bin/env bash' 'exit 99' > "$STUB/$name"
  chmod +x "$STUB/$name"
done

run_plan() { # $1: output file, $2..: multi-agent args
  local output="$1"
  shift
  (
    cd "$REPO"
    run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
      --task review --mode distributed --strategy balanced --base develop \
      --dry-run "$@"
  ) >"$output" 2>&1
}

# pair モード用。主・副は env で名指しする（--set-reviewers は設定ファイルを書き換える）。
# run_plan と別関数にするのは、あちらが --mode distributed 固定で、pair の縮退経路
# （主不在 / 副の脱落）が一切通っていなかったため（PR #1410 レビュー項目 4）。
run_plan_pair() { # $1: output file, $2: main, $3: sub, $4..: multi-agent args
  local output="$1" main="$2" sub="$3"
  shift 3
  (
    cd "$REPO"
    run_isolated PATH="$STUB:$PATH" \
      MULTI_AGENT_REVIEW_MAIN="$main" MULTI_AGENT_REVIEW_SUB="$sub" \
      bash "$MULTI_AGENT" \
      --task review --mode pair --strategy balanced --base develop \
      --dry-run "$@"
  ) >"$output" 2>&1
}

echo "== perspective フィルタの縮退可視化 =="
FILTER_LOG="$TMP/filter.log"
if run_plan "$FILTER_LOG" --perspective code-review; then
  ok "perspective-only の dry-run が成功"
else
  bad "perspective-only の dry-run が失敗"
fi

if grep -q "claude-code skipped — owns no 'code-review' perspective" "$FILTER_LOG" \
  && grep -q '(has: type-design-analysis code-simplification comment-analysis)' "$FILTER_LOG"; then
  ok "除外された導入済み CLI と所有 perspective を表示"
else
  bad "除外された導入済み CLI の理由が不足"
fi

# 4 CLI が導入済みなのに --perspective で 1 本へ絞られた回は、クロスモデルにできたのに
# 単一になった経路なので警告（⚠️）のまま（単一 CLI 基準線の対照。分散モードで情報行へ落とすのは
# 下の「1 本しか入っていない」回だけ。pair の副未導入は reviewer-pair suite が固定する）。
if grep -q '⚠️  Plan resolved to a single CLI (codex-cli)' "$FILTER_LOG" \
  && grep -q -- '--mode cross-model --perspective code-review' "$FILTER_LOG" \
  && grep -q 'means zero review coverage' "$FILTER_LOG"; then
  ok "暗黙の単一 CLI 縮退がリスクと cross-model 代替を警告"
else
  bad "単一 CLI 縮退警告または代替コマンドが不足"
fi

echo ""
echo "== 単一 CLI 環境の既定プラン（単一 CLI 基準線への整合） =="
# claude だけを PATH に置く。主担当 1 モデルが基準線（ADR-053）なので、入っている CLI が
# 1 本だけ・除外も無しの回は正常で、「ゼロカバレッジ」の警告も --mode cross-model の案内も
# 出さない（比べる相手が入っていないので打てる手が無い）。情報行で単一を名乗るだけ。
SOLO="$TMP/solo-bin"
mkdir -p "$SOLO"
printf '%s\n' '#!/usr/bin/env bash' 'exit 99' > "$SOLO/claude"
chmod +x "$SOLO/claude"
SOLO_LOG="$TMP/solo.log"
if (
  cd "$REPO"
  run_isolated PATH="$SOLO:/usr/bin:/bin" bash "$MULTI_AGENT" \
    --task review --mode distributed --strategy balanced --base develop --dry-run
) >"$SOLO_LOG" 2>&1; then
  ok "1 本しか入っていない環境の分散 dry-run が成功"
else
  bad "1 本しか入っていない環境の分散 dry-run が失敗"
  sed 's/^/    | /' "$SOLO_LOG" >&2
fi
if grep -q 'ℹ️  Plan runs on a single CLI (claude-code)' "$SOLO_LOG" \
  && grep -q 'no other AI CLI is available' "$SOLO_LOG" \
  && ! grep -q 'Plan resolved to a single CLI' "$SOLO_LOG" \
  && ! grep -q 'zero review coverage' "$SOLO_LOG" \
  && ! grep -q -- '--mode cross-model' "$SOLO_LOG"; then
  ok "1 本しか入っていない単一は情報行で、ゼロカバレッジ警告と cross-model 案内を出さない"
else
  bad "1 本しか入っていない単一がゼロカバレッジ警告のまま（基準線は主担当 1 モデル）"
  sed 's/^/    | /' "$SOLO_LOG" >&2
fi
# 未導入 CLI を除外しただけの回は何も落としていないので情報行のまま（除外指定の有無で
# 判定する変異はここで赤になる — 単一 CLI 環境の project config が exclude_clis を持つ形）。
SOLO_EXCL_ABSENT_LOG="$TMP/solo-excl-absent.log"
if (
  cd "$REPO"
  run_isolated PATH="$SOLO:/usr/bin:/bin" bash "$MULTI_AGENT" \
    --task review --mode distributed --strategy balanced --base develop --dry-run \
    --exclude-cli codex-cli
) >"$SOLO_EXCL_ABSENT_LOG" 2>&1 \
  && grep -q 'ℹ️  Plan runs on a single CLI (claude-code)' "$SOLO_EXCL_ABSENT_LOG" \
  && ! grep -q 'zero review coverage' "$SOLO_EXCL_ABSENT_LOG"; then
  ok "未導入 CLI を除外しただけの単一は情報行のまま（除外は何も落としていない）"
else
  bad "未導入 CLI の除外で単一 CLI 縮退警告が復活している（打てる手が無い回に警告）"
  sed 's/^/    | /' "$SOLO_EXCL_ABSENT_LOG" >&2
fi
# 導入済み CLI を除外して 1 本になった回は「クロスモデルにできたのに単一になった」経路なので警告のまま。
# 上の情報行の条件（除外なし）を外す変異はここで赤になる。
SOLO_EXCL_LOG="$TMP/solo-excl.log"
if run_plan "$SOLO_EXCL_LOG" --exclude-cli codex-cli --exclude-cli copilot-cli --exclude-cli grok-cli \
  && grep -q '⚠️  Plan resolved to a single CLI (claude-code)' "$SOLO_EXCL_LOG" \
  && grep -q 'means zero review coverage' "$SOLO_EXCL_LOG" \
  && ! grep -q 'Plan runs on a single CLI' "$SOLO_EXCL_LOG"; then
  ok "除外で 1 本になった単一は警告のまま（情報行へ落とさない）"
else
  bad "除外で 1 本になった単一が情報行へ落ちている（除外を外せばクロスモデルにできる回）"
  sed 's/^/    | /' "$SOLO_EXCL_LOG" >&2
fi

if grep -q 'codex-cli \[standard\]:' "$FILTER_LOG" \
  && grep -q '^     - code-review$' "$FILTER_LOG" \
  && ! grep -q 'claude-code \[premium\]:' "$FILTER_LOG"; then
  ok "filtered plan は codex-cli の code-review だけを計画"
else
  bad "filtered plan の実体が期待と不一致"
fi

echo ""
echo "== 明示 CLI + perspective の優先 =="
PAIR_LOG="$TMP/pair.log"
if run_plan "$PAIR_LOG" --cli codex-cli --perspective security-analysis; then
  ok "レジストリ外の明示ペアでも dry-run が成功"
else
  bad "レジストリ外の明示ペアで dry-run が失敗"
fi

if grep -q 'codex-cli \[standard\]:' "$PAIR_LOG" \
  && grep -q '^     - security-analysis$' "$PAIR_LOG" \
  && ! grep -q 'No CLIs/perspectives to execute' "$PAIR_LOG"; then
  ok "代替 CLI + 元 perspective が空プランにならない"
else
  bad "明示ペアが所有レジストリで空プランに縮退"
fi

if ! grep -q 'Plan resolved to a single CLI' "$PAIR_LOG"; then
  ok "意図的な --cli 単一指定には縮退警告を出さない"
else
  bad "意図的な --cli 単一指定へ縮退警告を出している"
fi

echo ""
echo "== repeatable filter の既存所有権 =="
MULTI_LOG="$TMP/multi.log"
if run_plan "$MULTI_LOG" \
  --cli codex-cli --cli copilot-cli \
  --perspective code-review --perspective test-analysis; then
  ok "複数 CLI / perspective の dry-run が成功"
else
  bad "複数 CLI / perspective の dry-run が失敗"
fi

if grep -q 'codex-cli \[standard\]:' "$MULTI_LOG" \
  && grep -q 'copilot-cli \[metered\]:' "$MULTI_LOG" \
  && grep -q '^     - code-review$' "$MULTI_LOG" \
  && grep -q '^     - test-analysis$' "$MULTI_LOG" \
  && [[ "$(grep -c '^     - ' "$MULTI_LOG")" -eq 3 ]]; then
  ok "複数 filter は所有レジストリの 3 タスクだけを計画"
else
  bad "複数 filter の所有レジストリ絞り込みが不一致"
fi

CODE_REVIEW_COUNT="$(grep -c '^     - code-review$' "$MULTI_LOG" || true)"
if [[ "$CODE_REVIEW_COUNT" -eq 1 ]]; then
  ok "metered な copilot-cli へ未所有 code-review を直積追加しない"
else
  bad "code-review が ${CODE_REVIEW_COUNT} 件あり、複数 filter の直積が発生"
fi

echo ""
echo "== 複数 perspective の縮退警告 =="
MULTI_PERSP_LOG="$TMP/multi-perspective.log"
# 縮退を起こすには「両方とも同じ 1 つの CLI が所有する」観点の組が要る。
# code-review + error-handler-hunt は codex-cli が両方持っていたが、grok-cli の
# 追加（issue #252）で error-handler-hunt が grok へ移り、2 CLI に分かれて縮退
# しなくなった。codex-cli が今も両方持つ組（code-review + test-analysis）を使う。
# test-analysis は copilot-cli も所有するが metered で review 既定から外れるため、
# 実際に計画へ載るのは codex-cli だけ。
if run_plan "$MULTI_PERSP_LOG" \
  --perspective code-review --perspective test-analysis; then
  ok "複数 perspective の単一 CLI 縮退 dry-run が成功"
else
  bad "複数 perspective の単一 CLI 縮退 dry-run が失敗"
fi

if grep -q '^         --mode cross-model --perspective code-review$' "$MULTI_PERSP_LOG" \
  && grep -q '^         --mode cross-model --perspective test-analysis$' "$MULTI_PERSP_LOG" \
  && ! grep -q -- '--perspective code-review test-analysis' "$MULTI_PERSP_LOG"; then
  ok "複数 perspective は貼り付け可能な cross-model コマンドを個別表示"
else
  bad "複数 perspective の代替コマンドが argv として不正"
fi

echo ""
echo "== 明示 CLI と cost strategy =="
EXPLORE_LOG="$TMP/explore.log"
if (
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
    --task explore --mode distributed --description "stub explore" \
    --cli claude-code --perspective dependency-mapping --dry-run
) >"$EXPLORE_LOG" 2>&1; then
  ok "Explore 既定 minimize_cost の明示ペア dry-run が成功"
else
  bad "Explore 既定 minimize_cost の明示ペア dry-run が失敗"
fi

if grep -q 'claude-code \[premium\]:' "$EXPLORE_LOG" \
  && grep -q '^     - dependency-mapping$' "$EXPLORE_LOG" \
  && ! grep -q 'grok-cli \[flat-rate\]:' "$EXPLORE_LOG" \
  && ! grep -q 'minimize_cost:.*claude-code.*grok-cli' "$EXPLORE_LOG"; then
  ok "明示 --cli は minimize_cost でも別 CLI へ置換しない"
else
  bad "明示 --cli が cost strategy で別 CLI へ置換された"
fi

# 上は「置換されないこと」の否定主張なので、置換そのものが壊れても緑のまま通る。
# 置換先は cursor-cli → gemini-cli（issue #240）→ grok-cli [flat-rate]（issue #783）と
# 移ったので、
# 実際に置換が起きる経路（--cli 無し）を正の主張で押さえておく。
EXPLORE_AUTO_LOG="$TMP/explore-auto.log"
if (
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
    --task explore --mode distributed --description "stub explore" --dry-run
) >"$EXPLORE_AUTO_LOG" 2>&1; then
  ok "Explore 既定 minimize_cost の dry-run が成功"
else
  bad "Explore 既定 minimize_cost の dry-run が失敗"
fi

if grep -q 'minimize_cost: architecture-analysis: claude-code → grok-cli' "$EXPLORE_AUTO_LOG" \
  && ! grep -q 'claude-code \[premium\]:' "$EXPLORE_AUTO_LOG"; then
  ok "--cli 無しの minimize_cost は premium を flat-rate へ置換する"
else
  bad "minimize_cost の premium → flat-rate 置換が働いていない"
fi

echo ""
echo "== perspective 入力検証 =="
UNKNOWN_LOG="$TMP/unknown.log"
if run_plan "$UNKNOWN_LOG" --cli codex-cli --perspective code-reveiw; then
  bad "未知 perspective の dry-run が成功している"
else
  ok "未知 perspective を dry-run 前に非 0 で拒否"
fi
if grep -q "perspective 'code-reveiw' does not exist for task 'review'" "$UNKNOWN_LOG"; then
  ok "未知 perspective のエラーが task と入力名を明示"
else
  bad "未知 perspective の診断情報が不足"
fi

WRONG_TASK_LOG="$TMP/wrong-task.log"
if run_plan "$WRONG_TASK_LOG" --cli codex-cli --perspective dependency-mapping; then
  bad "別 task 用 perspective の review dry-run が成功している"
else
  ok "別 task 用 perspective を dry-run 前に非 0 で拒否"
fi

echo ""
echo "== fallback チェーンの解決 =="
# 代替先も未インストールのとき、一段で打ち切ると担当観点がプランから黙って消える。
# さらに、チェーンを辿るだけでも足りない: 対応表は claude-code ⇄ codex-cli が終端
# サイクルで、gemini-cli（当時）/ grok-cli はそこへ流れ込むだけの片方向だった。
# 実測では gemini のみ 3/7、grok のみ 1/7 しか計画されなかった（gemini は issue
# #783 で削除）。
#
# **1 構成だけ試して「単一 CLI 構成でも大丈夫」と一般化しない。** 初版は claude-only
# だけを見て名前にその一般化を書き、gemini/grok の欠落を見逃した。全 CLI を単独で
# 回す。
CHAIN_STUB="$TMP/chain-stub"
# distributed の所有レジストリ合計（comprehensive-review は pair 専用で含まない）。
# acceptance-criteria 追加（issue #1054）で 7 → 8。
REVIEW_PERSPECTIVE_TOTAL=8

for solo_cmd in claude codex grok; do
  rm -rf "$CHAIN_STUB"
  mkdir -p "$CHAIN_STUB"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 99' > "$CHAIN_STUB/$solo_cmd"
  chmod +x "$CHAIN_STUB/$solo_cmd"
  SOLO_LOG="$TMP/solo-$solo_cmd.log"
  solo_delegation=""
  # The fallback graph still preserves all eight perspectives. Grok-only needs
  # its usable native path; the headless rejection is checked separately below.
  if [[ "$solo_cmd" == grok ]]; then solo_delegation=--delegate-to-host=grok-cli; fi
  (
    cd "$REPO"
    run_isolated PATH="$CHAIN_STUB:/usr/bin:/bin" bash "$MULTI_AGENT" \
      --task review --mode distributed --strategy balanced --base develop --dry-run ${solo_delegation:+"$solo_delegation"}
  ) >"$SOLO_LOG" 2>&1 || true

  solo_count="$(grep -c '^     - ' "$SOLO_LOG" || true)"
  if [ "$solo_count" -eq "$REVIEW_PERSPECTIVE_TOTAL" ] \
    && { [[ "$solo_cmd" != grok ]] || grep -F 'delegated to the host' "$SOLO_LOG" >/dev/null; }; then
    ok "${solo_cmd} のみ導入でも review ${REVIEW_PERSPECTIVE_TOTAL} 観点すべてが計画される"
  else
    bad "${solo_cmd} のみ導入で観点が欠落（${solo_count} / ${REVIEW_PERSPECTIVE_TOTAL}）"
    grep -E '↪|⚠️' "$SOLO_LOG" | sed 's/^/    /' >&2
  fi
done

# 従量課金 CLI しか無い場合は、最後の砦としても選ばない（求めていない課金を避ける）。
# ここは観点ゼロが正しい姿で、空プラン検査が fail-loud で拾う。
rm -rf "$CHAIN_STUB"
mkdir -p "$CHAIN_STUB"
printf '%s\n' '#!/usr/bin/env bash' 'exit 99' > "$CHAIN_STUB/copilot"
chmod +x "$CHAIN_STUB/copilot"
METERED_LOG="$TMP/solo-metered.log"
(
  cd "$REPO"
  run_isolated PATH="$CHAIN_STUB:/usr/bin:/bin" bash "$MULTI_AGENT" \
    --task review --mode distributed --strategy balanced --base develop --dry-run
) >"$METERED_LOG" 2>&1 || true
if grep -q 'Execution plan is empty' "$METERED_LOG" \
  && ! grep -q '^     - ' "$METERED_LOG"; then
  ok "従量課金 CLI しか無ければ最後の砦にも選ばず、空プランとして fail-loud"
else
  bad "従量課金 CLI へ黙ってフォールバックしている（求めていない課金が発生する）"
  grep -E '↪|⚠️|ERROR' "$METERED_LOG" | sed 's/^/    /' >&2
fi

echo ""
echo "== metered CLI は全 task で明示 opt-in（Issue #250） =="
for metered_task in explore implement; do
  case "$metered_task" in
    explore) metered_perspective="api-surface-analysis" ;;
    implement) metered_perspective="test-writing" ;;
  esac

  DEFAULT_METERED_LOG="$TMP/${metered_task}-default-metered.log"
  if (
    cd "$REPO"
    run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
      --task "$metered_task" --mode distributed --base develop \
      --description "metered default exclusion" --dry-run
  ) >"$DEFAULT_METERED_LOG" 2>&1; then
    ok "${metered_task} の既定 dry-run が成功"
  else
    bad "${metered_task} の既定 dry-run が失敗"
  fi

  if grep -q 'copilot-cli skipped (metered). Opt in with --cli copilot-cli.' "$DEFAULT_METERED_LOG" \
    && grep -q 'antigravity-cli skipped (metered). Opt in with --cli antigravity-cli.' "$DEFAULT_METERED_LOG" \
    && ! grep -q 'copilot-cli \[metered\]:' "$DEFAULT_METERED_LOG" \
    && ! grep -q 'antigravity-cli \[metered\]:' "$DEFAULT_METERED_LOG" \
    && ! grep -q "^     - ${metered_perspective}$" "$DEFAULT_METERED_LOG"; then
    ok "${metered_task} の既定プランから metered CLI を理由付きで除外"
  else
    bad "${metered_task} の既定プランに metered CLI が混入、または opt-in 案内が不足"
    sed 's/^/    | /' "$DEFAULT_METERED_LOG" >&2
  fi

  EXPLICIT_METERED_LOG="$TMP/${metered_task}-explicit-metered.log"
  if (
    cd "$REPO"
    run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
      --task "$metered_task" --mode distributed --base develop \
      --description "metered explicit opt-in" --cli copilot-cli \
      --perspective "$metered_perspective" --dry-run
  ) >"$EXPLICIT_METERED_LOG" 2>&1; then
    ok "${metered_task} は明示 --cli copilot-cli で opt-in できる"
  else
    bad "${metered_task} の明示 metered opt-in が失敗"
  fi

  if grep -q 'copilot-cli \[metered\]:' "$EXPLICIT_METERED_LOG" \
    && grep -q "^     - ${metered_perspective}$" "$EXPLICIT_METERED_LOG"; then
    ok "${metered_task} の明示 opt-in が所有観点を計画"
  else
    bad "${metered_task} の明示 opt-in が計画へ反映されない"
    sed 's/^/    | /' "$EXPLICIT_METERED_LOG" >&2
  fi

  EXPLICIT_AGY_LOG="$TMP/${metered_task}-explicit-agy.log"
  if (
    cd "$REPO"
    run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
      --task "$metered_task" --mode distributed --base develop \
      --description "antigravity explicit opt-in" --cli antigravity-cli \
      --perspective "$metered_perspective" --dry-run
  ) >"$EXPLICIT_AGY_LOG" 2>&1; then
    ok "${metered_task} は明示 --cli antigravity-cli で opt-in できる"
  else
    bad "${metered_task} の明示 antigravity-cli opt-in が失敗"
  fi

  if grep -q 'antigravity-cli \[metered\]:' "$EXPLICIT_AGY_LOG" \
    && grep -q "^     - ${metered_perspective}$" "$EXPLICIT_AGY_LOG"; then
    ok "${metered_task} の antigravity-cli 明示 opt-in が指定観点を計画"
  else
    bad "${metered_task} の antigravity-cli 明示 opt-in が計画へ反映されない"
    sed 's/^/    | /' "$EXPLICIT_AGY_LOG" >&2
  fi
done

CROSS_METERED_LOG="$TMP/review-cross-model-metered.log"
if (
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
    --task review --mode cross-model --base develop --dry-run
) >"$CROSS_METERED_LOG" 2>&1; then
  ok "cross-model の既定 dry-run が成功"
else
  bad "cross-model の既定 dry-run が失敗"
fi
if grep -q 'copilot-cli skipped (metered). Opt in with --cli copilot-cli.' "$CROSS_METERED_LOG" \
  && grep -q 'antigravity-cli skipped (metered). Opt in with --cli antigravity-cli.' "$CROSS_METERED_LOG" \
  && ! grep -q 'copilot-cli \[metered\]:' "$CROSS_METERED_LOG" \
  && ! grep -q 'antigravity-cli \[metered\]:' "$CROSS_METERED_LOG"; then
  ok "cross-model 既定プランでも metered CLI（copilot-cli / antigravity-cli）を除外する"
else
  bad "cross-model 既定プランに metered CLI が混入、または opt-in 案内が不足"
  sed 's/^/    | /' "$CROSS_METERED_LOG" >&2
fi

echo "== CLI 入力検証 =="
# 退役した名前（cursor-cli, issue #240）は綴りとして正しく見えるので、汎用の
# 「フィルタが何にもマッチしなかった」エラーからは原因に辿り着けない。存在しない
# CLI であることを名指しし、既知の一覧を添えて落ちること。
RETIRED_LOG="$TMP/retired-cli.log"
if run_plan "$RETIRED_LOG" --cli cursor-cli; then
  bad "退役した CLI 名の dry-run が成功している"
else
  ok "退役した CLI 名を dry-run 前に非 0 で拒否"
fi
if grep -q "unknown CLI: 'cursor-cli'" "$RETIRED_LOG"; then
  ok "未知 CLI のエラーが入力名を明示"
else
  bad "未知 CLI のエラーに入力名が出ていない"
fi
if grep -q 'Known CLIs: .*codex-cli' "$RETIRED_LOG"; then
  ok "未知 CLI のエラーが既知 CLI 一覧を提示"
else
  bad "未知 CLI のエラーに既知 CLI 一覧が出ていない"
fi

# 単一 CLI + 複数観点は「この CLI にこれらをやらせる」という曖昧さのない指定なので、
# 所有権レジストリを迂回して全部プランに入る。以前は観点が 2 つ以上だと所有権
# フィルタへ落ち、**一部だけ所有している場合に残りが黙って消えていた**（所有ゼロの
# ときしか警告が出ないため）。実測で codex-cli へ 3 観点を渡すと 1 観点しか計画
# されなかった。回帰させないよう全件が並ぶことを固定する。
MULTI_PERSP_LOG="$TMP/multi-perspective.log"
if run_plan "$MULTI_PERSP_LOG" --cli codex-cli \
     --perspective code-review --perspective error-handler-hunt --perspective type-design-analysis; then
  planned=0
  for p in code-review error-handler-hunt type-design-analysis; do
    grep -qE "^ *- ${p}$" "$MULTI_PERSP_LOG" && planned=$((planned + 1))
  done
  if [ "$planned" -eq 3 ]; then
    ok "単一 CLI + 複数観点は所有権に関わらず全件プランに入る"
  else
    bad "単一 CLI + 複数観点のうち ${planned}/3 しかプランに入っていない（残りが黙って落ちている）"
  fi
else
  bad "単一 CLI + 複数観点の dry-run が非 0 で終了した"
fi

# cross-model は 2 つ目以降をプラン行より前に拒否する。distributed は
# 登録表のどの CLI も持たない観点を名指しして拒否する。単一 --cli はその観点も載せる。
CROSS_DROP_LOG="$TMP/cross-drop.log"
CROSS_DROP_RC=0
if (
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
    --task review --mode cross-model --perspective code-review,test-analysis \
    --base develop --dry-run
) >"$CROSS_DROP_LOG" 2>&1; then
  bad "cross-model の複数観点が成功している"
else
  CROSS_DROP_RC=$?
  if [[ "$CROSS_DROP_RC" -eq 2 ]] \
    && grep -qF "would drop: test-analysis" "$CROSS_DROP_LOG" \
    && ! grep -qF "all CLIs run" "$CROSS_DROP_LOG"; then
    ok "cross-model は捨てる観点をプラン行より前に名指しして exit 2"
  else
    bad "cross-model の複数観点の拒否が足りない (rc=$CROSS_DROP_RC)"
  fi
fi

UNOWNED_LOG="$TMP/unowned-perspective.log"
UNOWNED_RC=0
if (
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
    --task review --mode distributed --perspective comprehensive-review \
    --base develop --dry-run
) >"$UNOWNED_LOG" 2>&1; then
  bad "登録表に無い観点の distributed が成功している"
else
  UNOWNED_RC=$?
  if [[ "$UNOWNED_RC" -eq 2 ]] \
    && grep -qF "comprehensive-review" "$UNOWNED_LOG" \
    && grep -qF -- "--mode cross-model --cli <CLI> --perspective comprehensive-review" "$UNOWNED_LOG"; then
    ok "distributed は登録表に無い観点を名指しして exit 2"
  else
    bad "登録表に無い観点の拒否が足りない (rc=$UNOWNED_RC)"
  fi
fi

EXPLICIT_UNOWNED_LOG="$TMP/explicit-unowned.log"
if run_plan "$EXPLICIT_UNOWNED_LOG" --cli codex-cli --perspective comprehensive-review \
  && grep -qE '^ *- comprehensive-review$' "$EXPLICIT_UNOWNED_LOG"; then
  ok "単一 CLI は登録表に無い観点もプランに載せる"
else
  bad "単一 CLI が登録表に無い観点を拒否した"
fi

# 空プランの判定は dry-run と実行で一致していること。従来は実行が非 0、dry-run が
# 0 で食い違い、事前検証としての dry-run が空のレビューを通していた。
#
# 空プランは**複数 CLI**で作る。単一 CLI + 観点の組は上のとおり明示ペアとして
# 通るようになったため、単一 CLI では空プランを構成できない。
EMPTY_LOG="$TMP/empty-plan.log"
if run_plan "$EMPTY_LOG" --cli claude-code --cli grok-cli --perspective code-review; then
  bad "空プランの dry-run が成功している（実行時は非 0 なので判定が食い違う）"
else
  ok "空プランを dry-run でも非 0 で拒否（実行時と判定が一致）"
fi

echo ""
echo "== help 契約 =="
HELP_LOG="$TMP/help.log"
run_isolated bash "$MULTI_AGENT" --help >"$HELP_LOG" 2>&1
if grep -q 'Perspective resolution:' "$HELP_LOG" \
  && grep -q -- 'single --perspective <name> is an explicit pairing' "$HELP_LOG" \
  && grep -q 'Explicit CLIs are not replaced by a cost strategy' "$HELP_LOG" \
  && grep -q 'multi-value filters retain registry ownership' "$HELP_LOG" \
  && grep -q 'invalid names are rejected before dry-run' "$HELP_LOG" \
  && grep -q -- '--mode cross-model for model comparison' "$HELP_LOG"; then
  ok "--help が縮退・明示ペア・cross-model の意味を説明"
else
  bad "--help の perspective 解決説明が不足"
fi

echo "== 観点の一覧と除外 =="

# --list-perspectives: 消費側ラッパーの --list-reviewers が委譲する先。観点の実体は
# perspectives/review/*.md なので、そこから導出しないと「レジストリと結ばれない
# もう 1 つのコピー」になる。
LIST_LOG="$TMP/list.log"
if run_plan "$LIST_LOG" --list-perspectives; then
  ok "--list-perspectives が成功する"
else
  bad "--list-perspectives が失敗した"
  sed 's/^/    | /' "$LIST_LOG" >&2
fi
_missing=""
for _p in acceptance-criteria code-review code-simplification comment-analysis \
          comprehensive-review error-handler-hunt security-analysis test-analysis \
          type-design-analysis; do
  grep -qx -- "$_p" "$LIST_LOG" || _missing="${_missing} ${_p}"
done
if [ -z "$_missing" ]; then
  ok "--list-perspectives が review 観点 9 件すべてを 1 行 1 件で出す"
else
  bad "--list-perspectives の出力に欠けがある:${_missing}"
  sed 's/^/    | /' "$LIST_LOG" >&2
fi
# 一覧は「実行しない」入口。プラン表示や実行が混ざると、一覧のつもりで課金が走る。
if grep -q "Execution Plan\|Dry run complete" "$LIST_LOG"; then
  bad "--list-perspectives がプラン構築まで進んでいる（一覧だけを出す入口ではない）"
else
  ok "--list-perspectives はプランを構築せず一覧だけ出す"
fi

# --exclude-perspective: 指定した観点だけがプランから消え、他は残ること。
EXC_LOG="$TMP/exclude.log"
if run_plan "$EXC_LOG" --exclude-perspective code-review; then
  ok "--exclude-perspective の dry-run が成功する"
else
  bad "--exclude-perspective の dry-run が失敗した"
  sed 's/^/    | /' "$EXC_LOG" >&2
fi
if grep -qE '^ *- code-review$' "$EXC_LOG"; then
  bad "除外したはずの code-review がプランに残っている"
  sed 's/^/    | /' "$EXC_LOG" >&2
else
  ok "除外した観点がプランから消える"
fi
if grep -qE '^ *- test-analysis$' "$EXC_LOG"; then
  ok "除外していない観点はプランに残る（除外が広がりすぎていない）"
else
  bad "除外していない観点まで消えた"
  sed 's/^/    | /' "$EXC_LOG" >&2
fi

# 存在しない観点名を黙って受けると、typo が「除外したつもり」で素通りする。
BAD_LOG="$TMP/exclude-bad.log"
if run_plan "$BAD_LOG" --exclude-perspective no-such-perspective; then
  bad "存在しない観点の除外が成功した（typo が黙って無視される）"
else
  ok "存在しない観点の除外を非 0 で拒否する"
fi
if grep -q "no-such-perspective" "$BAD_LOG"; then
  ok "拒否メッセージが該当の観点名を名指しする"
else
  bad "拒否メッセージが観点名を名指ししていない"
fi

# 除外は**すべてのプラン構築経路**に効くこと。add_to_plan の呼び出しは 7 箇所あり、
# 初版は 5 箇所にしかガードが無かった（pair モードの総合観点と cross-model が素通り）。
# 経路ごとに 1 本ずつ確かめる。
PAIR_LOG="$TMP/pair-exclude.log"
(
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" --task review --mode pair --base develop \
    --dry-run --exclude-perspective comprehensive-review
) >"$PAIR_LOG" 2>&1 || true
if grep -qE '^ *- comprehensive-review$' "$PAIR_LOG"; then
  bad "pair モードで除外した comprehensive-review がプランに残っている"
  sed 's/^/    | /' "$PAIR_LOG" >&2
else
  ok "pair モードでも除外が効く"
fi

# cross-model は stub 環境では別の理由（導入済みが従量課金 CLI だけ）で空プランに
# なるため、振る舞いで測れない。ここは**要求そのものを構造で固定**する —
# 「除外はすべてのプラン構築経路に効く」。add_to_plan の呼び出しは複数あり、初版は
# 5/7 にしかガードが無く、pair の総合観点と cross-model が素通りしていた（実測）。
# 各呼び出しの直前 6 行以内に perspective_excluded があることを求める。走査は入口と構成ファイル
# （scripts/lib/multi-agent-*.sh。開始時に source される本体。ADR-075）の全部で、件数も全体で数える。
_unguarded="$(awk '
  FNR == 1 { for (i = 1; i <= 6; i++) p[i] = ""; prev = "" }
  { for (i = 6; i > 1; i--) p[i] = p[i-1]; p[1] = prev; prev = $0 }
  /add_to_plan / {
    guarded = 0
    for (i = 1; i <= 6; i++) if (p[i] ~ /perspective_excluded/) guarded = 1
    if (!guarded) print FILENAME ":" FNR ": " $0
  }' "${MA_SOURCES[@]}")"
_sites="$(ma_sources_cat | grep -c "add_to_plan " || true)"
if [ "${_sites:-0}" -lt 6 ]; then
  bad "add_to_plan の呼び出しを ${_sites} 箇所しか見つけられなかった（この検査が成立していない）"
elif [ -z "$_unguarded" ]; then
  ok "除外ガードが add_to_plan の全経路（${_sites} 箇所）に掛かっている"
else
  bad "除外ガードの無い add_to_plan がある:"
  printf '%s\n' "$_unguarded" | sed 's/^/    | /' >&2
fi

# 全部除外したら空プランとして非 0 で止まること。黙って 0 件レビューを成功扱いにすると、
# 「レビューした」という記録だけが残る。
EMPTY_LOG="$TMP/exclude-all.log"
_empty_rc=0
(
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" --task review --base develop --dry-run \
    --perspective code-review --exclude-perspective code-review
) >"$EMPTY_LOG" 2>&1 || _empty_rc=$?
if [ "$_empty_rc" -ne 0 ] && grep -q "Execution plan is empty" "$EMPTY_LOG"; then
  ok "除外で空になったプランを非 0 で止める"
else
  bad "空プランが成功扱いになった (rc=${_empty_rc})"
  sed 's/^/    | /' "$EMPTY_LOG" >&2
fi

# 一覧は review 以外でも出せること。description 必須検査より後ろに置くと、explore /
# implement では「一覧を見たいだけ」なのに落ちる（実測）。
for _t in explore implement; do
  L="$TMP/list-${_t}.log"
  ( cd "$REPO"; run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" --task "$_t" --list-perspectives ) >"$L" 2>&1 || true
  if [ -s "$L" ] && ! grep -q "ERROR" "$L"; then
    ok "--list-perspectives が task=${_t} でも一覧を出す"
  else
    bad "--list-perspectives が task=${_t} で失敗した"
    sed 's/^/    | /' "$L" >&2
  fi
done

echo "== ローカル base の鮮度警告（Issue #759） =="

# origin を持つ fixture。**真陽性の形**を作る: origin/develop を 2 コミット進め、
# feature ブランチは **origin/develop の先端から**切り、ローカル develop は古いまま。
# このとき merge-base(develop, HEAD) ≠ merge-base(origin/develop, HEAD) となり、
# --base develop の三点 diff に他ブランチの 2 コミットが実際に混入する（Issue #759
# の実測事故と同じ形）。behind の数を述語にすると、逆の「古いローカルから切った」
# 形（混入ゼロ）で誤警告する — その反証ケースは下で別に固定する。
STALE_ORIGIN="$TMP/stale-origin.git"
STALE_REPO="$TMP/stale-repo"
git init -q --bare "$STALE_ORIGIN"
ff_git_fixture_init "$STALE_REPO" "multi-agent-plan-test" "test@example.com"
git -C "$STALE_REPO" config commit.gpgsign false
git -C "$STALE_REPO" switch -q -c develop
echo base > "$STALE_REPO/app.txt"
git -C "$STALE_REPO" add app.txt
git -C "$STALE_REPO" commit -qm "init"
git -C "$STALE_REPO" remote add origin "$STALE_ORIGIN"
git -C "$STALE_REPO" push -q origin develop
# origin/develop を 2 コミット進める
echo merged1 > "$STALE_REPO/other.txt"
git -C "$STALE_REPO" add other.txt
git -C "$STALE_REPO" commit -qm "other work 1"
echo merged2 >> "$STALE_REPO/other.txt"
git -C "$STALE_REPO" add other.txt
git -C "$STALE_REPO" commit -qm "other work 2"
git -C "$STALE_REPO" push -q origin develop
# feature は origin の先端から切る（実務: git switch -c feature origin/develop）
git -C "$STALE_REPO" switch -q -c feature/stale
echo change >> "$STALE_REPO/app.txt"
git -C "$STALE_REPO" add app.txt
git -C "$STALE_REPO" commit -qm "feature change"
# ローカル develop だけを後退させる（pull していない状態の再現）
git -C "$STALE_REPO" switch -q develop
git -C "$STALE_REPO" reset -q --hard HEAD~2
git -C "$STALE_REPO" switch -q feature/stale

run_stale_plan() { # $1: output file, $2..: multi-agent args
  local output="$1"
  shift
  (
    cd "$STALE_REPO"
    run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
      --task review --mode distributed --strategy balanced \
      --dry-run "$@"
  ) >"$output" 2>&1
}

STALE_LOG="$TMP/stale-base.log"
if run_stale_plan "$STALE_LOG" --base develop; then
  ok "behind なローカル base でも dry-run は従来どおり成功する（中断しない）"
else
  bad "鮮度対処が実行を中断した（中断しない契約に違反）"
  tail -5 "$STALE_LOG" | sed 's/^/    | /' >&2
fi
# ローカルが origin の真の祖先（= この真陽性の形）は base 解決の側で origin/<base> へ
# 倒れる。警告して混入したまま走るのではなく、混入そのものが起きない状態にする。
# 判定の詳細と他 3 分岐（一致・先行・分岐）は tests/adapter-base-ref-freshness が持つ。
if grep -q "base ref: origin/develop を採用" "$STALE_LOG"; then
  ok "stale なローカル base は origin/develop へ解決され、その選択を 1 行名乗る"
else
  bad "stale なローカル base の解決行が出ていない"
  grep -n "base ref:\|ローカル ref\|⚠️" "$STALE_LOG" | head -3 | sed 's/^/    | /' >&2
fi
if grep -q "Base branch: origin/develop" "$STALE_LOG"; then
  ok "実行計画が origin/develop を base として名乗る（他ブランチのコミットが混入しない）"
else
  bad "実行計画の base が origin/develop になっていない"
  grep -n "Base branch:" "$STALE_LOG" | head -2 | sed 's/^/    | /' >&2
fi
if grep -q "他ブランチのマージ済みコミット" "$STALE_LOG"; then
  bad "混入しない状態になったのに混入警告を出している（虚偽の警告）"
else
  ok "解決済みなので混入警告は出さない"
fi
# 解決行がプラン表示（Base branch: 行）より前にあること
RESOLVE_LINE="$(grep -n "base ref: origin/develop を採用" "$STALE_LOG" | head -1 | cut -d: -f1)"
PLAN_LINE="$(grep -n "Base branch:" "$STALE_LOG" | head -1 | cut -d: -f1)"
if [[ -n "$RESOLVE_LINE" && -n "$PLAN_LINE" && "$RESOLVE_LINE" -lt "$PLAN_LINE" ]]; then
  ok "解決行はプラン表示より前に出る（行 ${RESOLVE_LINE} < ${PLAN_LINE}）"
else
  bad "解決行の位置がプラン表示より前でない（resolve=${RESOLVE_LINE:-なし} plan=${PLAN_LINE:-なし}）"
fi

# 偽陽性の反証: 混入ゼロなのに behind 件数を述語にすると誤警告する形を固定する。
#
# ローカルが origin の**真の祖先**（純粋な behind）だと、base 解決が origin/<base> へ
# 倒し warn_if_stale_local_base は origin/* で即 return するため、この述語には
# 一切触れずに通ってしまう（＝検出力ゼロの空振り）。警告経路が生きたまま
# behind 件数 vs merge-base 比較を識別できるのは**分岐**の形なので、そちらで作る:
#   - ローカル develop に未 push の固有コミットを積む → 解決はローカルを維持する
#   - feature は分岐点（= 現在のローカル develop = origin との共通祖先）から切る
#     → merge-base(local, HEAD) == merge-base(origin, HEAD) で混入は 0 件
#   - それでも origin は 2 件先行している → behind 件数を見る実装なら「2 件混入」と誤警告
STALE_MERGE_BASE="$(git -C "$STALE_REPO" rev-parse refs/heads/develop)"
git -C "$STALE_REPO" switch -q -c feature/from-stale "$STALE_MERGE_BASE"
echo from-stale-change > "$STALE_REPO/from-stale.txt"
git -C "$STALE_REPO" add from-stale.txt
git -C "$STALE_REPO" commit -qm "cut from the common ancestor of local/origin develop"
git -C "$STALE_REPO" switch -q develop
echo local-only > "$STALE_REPO/local-only.txt"
git -C "$STALE_REPO" add local-only.txt
git -C "$STALE_REPO" commit -qm "unpushed local base commit (diverges from origin)"
git -C "$STALE_REPO" switch -q feature/from-stale
FROMSTALE_LOG="$TMP/from-stale-base.log"
if run_stale_plan "$FROMSTALE_LOG" --base develop \
   && grep -q "Base branch: develop" "$FROMSTALE_LOG" \
   && ! grep -q "はローカル ref で" "$FROMSTALE_LOG"; then
  ok "分岐したローカル base（警告経路が生きる形）で混入ゼロなら警告を出さない（behind 数でなく merge-base 比較）"
else
  bad "混入が起きない形なのに警告が出た/base がローカルに留まらなかった（behind 数を述語にする退行）"
  grep -n "はローカル ref で\|Base branch:" "$FROMSTALE_LOG" | head -3 | sed 's/^/    | /' >&2
fi
# fixture を元の「純粋に behind なローカル develop」へ戻す — 後続ケースは
# `git merge --ff-only origin/develop` が通ることを前提にしている（分岐のままだと落ちる）
git -C "$STALE_REPO" switch -q feature/stale
git -C "$STALE_REPO" branch -qf develop "$STALE_MERGE_BASE"
git -C "$STALE_REPO" branch -q -D feature/from-stale

# origin/<branch> の明示指定は対象外 — **behind のまま**確認する（同期後に確認すると
# 「stale でも誤警告しない」の検出力が無い。Codex レビュー指摘）
EXPLICIT_LOG="$TMP/explicit-origin-base.log"
if run_stale_plan "$EXPLICIT_LOG" --base origin/develop \
   && ! grep -q "はローカル ref で" "$EXPLICIT_LOG"; then
  ok "--base origin/develop の明示指定では（behind でも）警告を出さず rc=0"
else
  bad "origin/ 明示指定の挙動が期待と違う（警告混入または非 0 終了）"
  tail -5 "$EXPLICIT_LOG" | sed 's/^/    | /' >&2
fi

# --staged も behind のまま対象外を確認する（base を使わない）
git -C "$STALE_REPO" switch -q feature/stale
echo staged-change >> "$STALE_REPO/app.txt"
git -C "$STALE_REPO" add app.txt
STAGED_LOG="$TMP/staged-base.log"
STAGED_RC=0
(
  cd "$STALE_REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
    --task review --mode distributed --strategy balanced --staged --dry-run
) >"$STAGED_LOG" 2>&1 || STAGED_RC=$?
git -C "$STALE_REPO" reset -q app.txt
git -C "$STALE_REPO" checkout -q app.txt
if [[ "$STAGED_RC" -eq 0 ]] && ! grep -q "はローカル ref で" "$STAGED_LOG"; then
  ok "--staged では（behind でも）鮮度警告を出さず rc=0"
else
  bad "--staged の挙動が期待と違う (rc=${STAGED_RC})"
  tail -5 "$STAGED_LOG" | sed 's/^/    | /' >&2
fi

# 一致していれば警告なし
git -C "$STALE_REPO" fetch -q origin
git -C "$STALE_REPO" switch -q develop
git -C "$STALE_REPO" merge -q --ff-only origin/develop
git -C "$STALE_REPO" switch -q feature/stale
SYNC_LOG="$TMP/sync-base.log"
run_stale_plan "$SYNC_LOG" --base develop || true
if ! grep -q "はローカル ref で" "$SYNC_LOG"; then
  ok "ローカルと origin が一致していれば警告は出ない"
else
  bad "一致しているのに鮮度警告が出た"
fi

# base の diff を使わないタスク（explore、--include-diff 無し）では警告しない
EXPLORE_WARN_LOG="$TMP/explore-warn.log"
(
  cd "$STALE_REPO"
  run_isolated PATH="$STUB:$PATH" bash "$MULTI_AGENT" \
    --task explore --mode distributed --description "stub explore" --base develop --dry-run
) >"$EXPLORE_WARN_LOG" 2>&1 || true
if ! grep -q "はローカル ref で" "$EXPLORE_WARN_LOG"; then
  ok "explore（diff 不使用）では鮮度警告を出さない"
else
  bad "diff を使わない explore に鮮度警告が出た"
fi

# ローカルが**進んでいる**だけ（ahead-only）は対象外 — behind の向きだけを見る
git -C "$STALE_REPO" switch -q develop
echo local-ahead > "$STALE_REPO/local-ahead.txt"
git -C "$STALE_REPO" add local-ahead.txt
git -C "$STALE_REPO" commit -qm "local ahead"
git -C "$STALE_REPO" switch -q feature/stale
AHEAD_LOG="$TMP/ahead-base.log"
if run_stale_plan "$AHEAD_LOG" --base develop \
   && ! grep -q "はローカル ref で" "$AHEAD_LOG"; then
  ok "ローカルが進んでいるだけなら警告を出さず rc=0（behind の向きだけを見る）"
else
  bad "ahead-only で挙動が期待と違う（警告混入または非 0 終了）"
  tail -5 "$AHEAD_LOG" | sed 's/^/    | /' >&2
fi
git -C "$STALE_REPO" switch -q develop
git -C "$STALE_REPO" reset -q --hard origin/develop
git -C "$STALE_REPO" switch -q feature/stale

# origin remote の無い repo（既存 REPO fixture）では fail-open で警告なし
NOORIGIN_LOG="$TMP/no-origin-base.log"
run_plan "$NOORIGIN_LOG"
if ! grep -q "はローカル ref で" "$NOORIGIN_LOG"; then
  ok "origin/<branch> が存在しない場合は警告を出さない（fail-open）"
else
  bad "origin 不在なのに鮮度警告が出た"
fi

echo "== sandbox 適用不可のプラン時表示 =="
# 潰す事故: **プランには載るのに一度も走らない CLI**。grok はサンドボックスを適用
# できない環境でモデルを呼ぶ前に起動を拒否するため、dry-run が毎回 ✅ で載せていると
# 「3 本のクロスモデル」のつもりが常に 2 本で走る。
#
# 拒否側は fixture で固定する。SSOT 環境では再現しない（この Mac の grok は同じ
# コマンドで正常に起動する）ので、実 CLI に依存させると検査が環境次第で消える。
# stderr 文言は観測台帳が記録した実環境のものをそのまま使う。
SANDBOX_STUB="$TMP/sandbox-stub"
SANDBOX_ARGV_LOG="$TMP/sandbox-argv.log"
SANDBOX_STDIN_LOG="$TMP/sandbox-stdin.log"
mkdir -p "$SANDBOX_STUB"
for name in claude codex copilot; do
  printf '%s\n' '#!/usr/bin/env bash' 'exit 99' > "$SANDBOX_STUB/$name"
  chmod +x "$SANDBOX_STUB/$name"
done

# probe が CLI に渡すものを固定する。probe は「起動できるか」だけを見る入口なので、
# 観点もプロンプトも diff も渡ってはいけない — 渡っていれば dry-run が黙って
# レビュー本文を外部プロセスへ流していることになる（課金も起こしうる）。
# stub は argv と stdin を記録し、下でその 3 点を固定する。
# `cat` は stdin が EOF でなければ返らないので、EOF の保証も同時に測っている
# （返らなければ probe の timeout まで刺さり、この suite は赤くなる）。
write_sandbox_stub() { # $1: stub 本体（記録の後に実行される部分）
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf 'printf "%%s\\n" "$*" >> "%s"\n' "$SANDBOX_ARGV_LOG"
    printf 'cat >> "%s"\n' "$SANDBOX_STDIN_LOG"
    printf '%s\n' "$1"
  } > "$SANDBOX_STUB/grok"
  chmod +x "$SANDBOX_STUB/grok"
}

REFUSE_STUB='echo "warning: sandbox could not be applied: runtime-socket deny resolution failed: could not resolve runtime-socket deny path /var/run/docker.sock: endpoint is a symlink" >&2
echo "error: could not apply the '"'"'read-only'"'"' sandbox profile; see the warning above for the cause. Refusing to start with its protections missing." >&2
exit 1'
write_sandbox_stub "$REFUSE_STUB"

# diff に見分けのつく文字列を置く。probe の argv / stdin にこれが現れたら、
# probe が「起動できるか」ではなくレビュー本体を渡していることになる。
SANDBOX_SENTINEL="FFSANDBOXPROBESENTINEL"
printf '%s\n' "$SANDBOX_SENTINEL" > "$REPO/probe-sentinel.txt"
git -C "$REPO" add probe-sentinel.txt
git -C "$REPO" commit -qm "probe sentinel"

# GROK_HOME は毎回スクラッチへ向ける。probe は <GROK_HOME>/sessions/sandbox-events.jsonl
# （と旧置き場）の ProfileApplied の増分で不活性を判定するので、ホストの
# ~/.grok を読ませると判定がこの機械の実ログ次第になる。既定は呼び出しごとの新しい
# 空ディレクトリ。置き場を仕込むケースだけ SANDBOX_GROK_HOME で名指しする。
SANDBOX_HOME_SEQ=0
run_sandbox_plan() { # $1: 出力先
  local output="$1" grok_home=""
  shift
  : > "$SANDBOX_ARGV_LOG"
  : > "$SANDBOX_STDIN_LOG"
  SANDBOX_HOME_SEQ=$((SANDBOX_HOME_SEQ + 1))
  grok_home="${SANDBOX_GROK_HOME:-$TMP/sandbox-grok-home.$SANDBOX_HOME_SEQ}"
  mkdir -p "$grok_home"
  (
    cd "$REPO"
    run_isolated PATH="$SANDBOX_STUB:$PATH" GROK_HOME="$grok_home" bash "$MULTI_AGENT" \
      --task review --mode cross-model --base develop --dry-run "$@"
  ) >"$output" 2>&1
}

SANDBOX_LOG="$TMP/sandbox-refused.log"
if run_sandbox_plan "$SANDBOX_LOG"; then
  ok "sandbox 適用不可でも dry-run 自体は成功する"
else
  bad "sandbox 適用不可の dry-run が非 0 で終了した"
  tail -5 "$SANDBOX_LOG" | sed 's/^/    | /' >&2
fi

if grep -q 'grok-cli: この環境では sandbox を適用できません' "$SANDBOX_LOG" \
  && grep -q 'sandbox could not be applied: runtime-socket deny resolution failed' "$SANDBOX_LOG" \
  && grep -q '未実行になり' "$SANDBOX_LOG"; then
  ok "grok-cli の適用不可を CLI 名・CLI 自身の理由・「未実行になる」帰結つきで表示"
else
  bad "sandbox 適用不可の表示が不足（CLI 名／理由／未実行の帰結のいずれか）"
  tail -20 "$SANDBOX_LOG" | sed 's/^/    | /' >&2
fi

# 固定するのは「今回だけ（--cli / --exclude-cli）」と「恒久（config の exclude_clis）」の
# 両導線、CLI 名を埋めた設定行、既存キーへの追記案内（キーを増やさない）の 4 点。
if grep -q -- '今回だけ: 走らせたい CLI を --cli で明示するか、外す方を --exclude-cli grok-cli で名指しする' "$SANDBOX_LOG" \
  && grep -q '\.claude/agent-config\.yaml' "$SANDBOX_LOG" \
  && grep -q 'exclude_clis: "grok-cli"' "$SANDBOX_LOG" \
  && grep -q 'キーを増やさず、同じ 1 文字列へ空白区切りで足す' "$SANDBOX_LOG"; then
  ok "警告が今回だけ（--cli / --exclude-cli）/ 恒久（exclude_clis の設定行 + 既存キーへの追記案内）の両導線を出す"
else
  bad "警告の導線が不足（--exclude-cli grok-cli / exclude_clis: \"grok-cli\" / .claude/agent-config.yaml / 追記案内のいずれか）"
  tail -20 "$SANDBOX_LOG" | sed 's/^/    | /' >&2
fi

# 外す 2 択より前に「外さずに動かす」道（docker.sock symlink 対応: カスタムプロファイル + 環境変数）を
# 示す。理由が runtime-socket のときだけで、別理由の拒否には出さない（無関係な処方を
# 出すと読み手を sandbox.toml へ送ってしまう）。
HINT_LINE="$(grep -n '外さずに動かす（推奨）' "$SANDBOX_LOG" | head -1 | cut -d: -f1)" || HINT_LINE=""
EXCLUDE_LINE="$(grep -n 'この実行から外すなら 2 択です' "$SANDBOX_LOG" | head -1 | cut -d: -f1)" || EXCLUDE_LINE=""
if [ -n "$HINT_LINE" ] && [ -n "$EXCLUDE_LINE" ] && [ "$HINT_LINE" -lt "$EXCLUDE_LINE" ] \
  && grep -q 'MULTI_AGENT_GROK_READONLY_PROFILE=ff-review-ro' "$SANDBOX_LOG" \
  && grep -q 'restrict_network = false' "$SANDBOX_LOG"; then
  ok "runtime-socket の拒否には、外す 2 択より前に「外さずに動かす」手順（sandbox.toml + 環境変数）を出す"
else
  bad "「外さずに動かす」手順が無い / 外す 2 択より後ろにある（hint=${HINT_LINE:-なし} exclude=${EXCLUDE_LINE:-なし}）"
  tail -30 "$SANDBOX_LOG" | sed 's/^/    | /' >&2
fi
OTHER_REFUSE_STUB='echo "warning: sandbox could not be applied: Custom sandbox profile '"'"'nope'"'"' not found. Define it in ~/.grok/sandbox.toml" >&2
echo "error: could not apply the '"'"'nope'"'"' sandbox profile; see the warning above for the cause. Refusing to start with its protections missing." >&2
exit 1'
write_sandbox_stub "$OTHER_REFUSE_STUB"
OTHER_SANDBOX_LOG="$TMP/sandbox-refused-other.log"
run_sandbox_plan "$OTHER_SANDBOX_LOG" || true
if grep -q 'grok-cli: この環境では sandbox を適用できません' "$OTHER_SANDBOX_LOG" \
  && ! grep -q '外さずに動かす（推奨）' "$OTHER_SANDBOX_LOG"; then
  ok "runtime-socket 以外の拒否理由には「外さずに動かす」手順を出さない"
else
  bad "別理由の拒否に runtime-socket 用の処方が出ている（または警告自体が出ていない）"
  tail -20 "$OTHER_SANDBOX_LOG" | sed 's/^/    | /' >&2
fi
write_sandbox_stub "$REFUSE_STUB"

# 表示位置は「CLI 一覧の後ろのブロック」ではなく**その CLI の行の直下**。
# grok-cli の項目より前に警告が出ていたり、別 CLI の項目を挟んだ後ろに出ていたら
# 「どの行の話か」が読み手に伝わらない。行番号で固定する。
SANDBOX_CLI_LINE="$(grep -n 'grok-cli \[flat-rate\]:' "$SANDBOX_LOG" | head -1 | cut -d: -f1)" || SANDBOX_CLI_LINE=""
SANDBOX_WARN_LINE="$(grep -n 'grok-cli: この環境では sandbox を適用できません' "$SANDBOX_LOG" | head -1 | cut -d: -f1)" || SANDBOX_WARN_LINE=""
SANDBOX_NEXT_CLI_LINE="$(awk -v start="${SANDBOX_CLI_LINE:-0}" '
  NR > start && /^   [a-z0-9-]+ \[[a-z-]+\]:/ { print NR; exit }
' "$SANDBOX_LOG")" || SANDBOX_NEXT_CLI_LINE=""
if [ -n "$SANDBOX_CLI_LINE" ] && [ -n "$SANDBOX_WARN_LINE" ] \
  && [ "$SANDBOX_WARN_LINE" -gt "$SANDBOX_CLI_LINE" ] \
  && { [ -z "$SANDBOX_NEXT_CLI_LINE" ] || [ "$SANDBOX_WARN_LINE" -lt "$SANDBOX_NEXT_CLI_LINE" ]; }; then
  ok "警告は grok-cli の項目内（次の CLI 行より前）に出る"
else
  bad "警告が grok-cli の項目内に無い（cli=${SANDBOX_CLI_LINE:-なし} / warn=${SANDBOX_WARN_LINE:-なし} / next=${SANDBOX_NEXT_CLI_LINE:-なし}）"
  sed 's/^/    | /' "$SANDBOX_LOG" >&2
fi

# プランからは外さない（実行時の失敗を別モデルへ振り替えない方針の維持）
if grep -q 'grok-cli \[flat-rate\]:' "$SANDBOX_LOG"; then
  ok "適用不可でも grok-cli は実行プランに残る（黙って間引かない）"
else
  bad "適用不可の grok-cli がプランから消えた"
fi

# probe が CLI に渡す argv は「--sandbox <profile> inspect」の 3 引数だけ
if [ "$(cat "$SANDBOX_ARGV_LOG")" = "--sandbox read-only inspect" ]; then
  ok "probe の argv は --sandbox read-only inspect の 3 引数だけ"
else
  bad "probe の argv が想定外: $(cat "$SANDBOX_ARGV_LOG")"
fi

# stdin は EOF（プロンプトを流し込まない）。cat が即終了して空ログになる。
if [ ! -s "$SANDBOX_STDIN_LOG" ]; then
  ok "probe の stdin は EOF（プロンプトを流さない）"
else
  bad "probe の stdin に入力が渡っている: $(head -c 200 "$SANDBOX_STDIN_LOG")"
fi

# 観点・diff の中身は argv にも stdin にも現れない
if ! grep -q "$SANDBOX_SENTINEL" "$SANDBOX_ARGV_LOG" \
  && ! grep -q "$SANDBOX_SENTINEL" "$SANDBOX_STDIN_LOG"; then
  ok "diff / プロンプトの内容は probe の argv・stdin に現れない"
else
  bad "probe が diff / プロンプトの内容を CLI へ渡している"
fi

# 「sandbox 無しで続行する」側は rc=0 でも拒否として扱い、帰結の文言を分ける。
# 起動拒否と違って CLI は正常終了したように見えるので、同じ文を出すと読み手を
# 「CLI が落ちた」原因探しへ送ってしまう。
write_sandbox_stub 'echo "Sandbox could not be applied, continuing without sandbox" >&2
exit 0'
SANDBOX_UNSANDBOXED_LOG="$TMP/sandbox-unsandboxed.log"
if run_sandbox_plan "$SANDBOX_UNSANDBOXED_LOG" \
  && grep -q 'grok-cli: この環境では sandbox を適用できません' "$SANDBOX_UNSANDBOXED_LOG" \
  && grep -q 'Sandbox could not be applied, continuing without sandbox' "$SANDBOX_UNSANDBOXED_LOG" \
  && grep -q 'sandbox 無しで起動するため' "$SANDBOX_UNSANDBOXED_LOG"; then
  ok "rc=0 の「sandbox 無しで続行」も警告し、理由を起動拒否と分けて出す"
else
  bad "「sandbox 無しで続行」の扱いが期待と違う"
  tail -20 "$SANDBOX_UNSANDBOXED_LOG" | sed 's/^/    | /' >&2
fi

# 適用できる環境では表示も挙動も変わらない。「適用できる」の実体は、probe の起動で
# イベントログへ ProfileApplied が 1 行増えること（実測: grok 1.0.41 / macOS seatbelt、
# 2026-09-25、ff-review-ro の inspect で <home>/sessions/sandbox-events.jsonl が 119→120 行）。
# 増やさない stub は下の inert ケースになる。置き場は版で 2 つあるので両方で黙ることを見る。
SANDBOX_APPLIED_LINE="{\"timestamp\":\"2026-09-25T00:00:00Z\",\"event_type\":\"ProfileApplied\",\"profile\":\"read-only\",\"enforced\":true,\"workspace\":\"${REPO}\",\"read_write_paths\":[\"/tmp\"]}"
SANDBOX_APPLIED_FILE="$TMP/sandbox-applied-line.jsonl"
printf '%s\n' "$SANDBOX_APPLIED_LINE" > "$SANDBOX_APPLIED_FILE"
write_sandbox_stub "mkdir -p \"\$GROK_HOME/sessions\"
cat \"$SANDBOX_APPLIED_FILE\" >> \"\$GROK_HOME/sessions/sandbox-events.jsonl\"
exit 0"
SANDBOX_OK_LOG="$TMP/sandbox-ok.log"
if run_sandbox_plan "$SANDBOX_OK_LOG" \
  && ! grep -q 'sandbox を適用できません' "$SANDBOX_OK_LOG" \
  && ! grep -q 'sandbox が効くかを起動前に判定できませんでした' "$SANDBOX_OK_LOG" \
  && grep -q 'grok-cli \[flat-rate\]:' "$SANDBOX_OK_LOG"; then
  ok "適用できる環境（probe で ProfileApplied が増える）では警告を出さずプランも変わらない"
else
  bad "適用できる環境で表示または終了ステータスが変わった"
  tail -20 "$SANDBOX_OK_LOG" | sed 's/^/    | /' >&2
fi
write_sandbox_stub "mkdir -p \"\$GROK_HOME\"
cat \"$SANDBOX_APPLIED_FILE\" >> \"\$GROK_HOME/sandbox-events.jsonl\"
exit 0"
SANDBOX_OK_LEGACY_LOG="$TMP/sandbox-ok-legacy.log"
if run_sandbox_plan "$SANDBOX_OK_LEGACY_LOG" \
  && ! grep -q 'sandbox を適用できません' "$SANDBOX_OK_LEGACY_LOG" \
  && ! grep -q 'sandbox が効くかを起動前に判定できませんでした' "$SANDBOX_OK_LEGACY_LOG" \
  && grep -q 'grok-cli \[flat-rate\]:' "$SANDBOX_OK_LEGACY_LOG"; then
  ok "旧置き場（0.2.118 の <home>/sandbox-events.jsonl）へ増えた場合も黙る"
else
  bad "旧置き場への ProfileApplied を不活性と誤判定した"
  tail -20 "$SANDBOX_OK_LEGACY_LOG" | sed 's/^/    | /' >&2
fi

# 不活性（inert）: rc=0・stderr 空・イベント増分 0（https://github.com/feel-flow/ff-dev-toolkit/issues/111 の
# Windows 実測の形）。旧実装は目印 grep だけで判定していたので、何も言わずに素通りする
# この形では黙ってプランに載せ、実行は毎回 INCOMPLETE になっていた。
sandbox_inert_case() { # $1: ケース名, $2: ログ名
  local label="$1" log="$TMP/$2"
  if run_sandbox_plan "$log" \
    && grep -q 'grok-cli: この環境では sandbox を適用できません' "$log" \
    && grep -q 'appended no ProfileApplied event' "$log" \
    && grep -q '毎回 INCOMPLETE として報告されます' "$log" \
    && grep -q 'exclude_clis: "grok-cli"' "$log" \
    && ! grep -q '外さずに動かす（推奨）' "$log" \
    && ! grep -q 'sandbox 無しで起動するため' "$log" \
    && grep -q 'grok-cli \[flat-rate\]:' "$log"; then
    ok "inert（${label}）: 不活性として警告し、プランには残し、恒久の外し方を出す"
  else
    bad "inert（${label}）: 不活性の警告が出ない（または帰結・導線が違う）"
    tail -30 "$log" | sed 's/^/    | /' >&2
  fi
}
write_sandbox_stub 'exit 0'
sandbox_inert_case "rc=0・stderr 空・イベント増分 0" "sandbox-inert.log"
# 過去の ProfileApplied が既にログに残っていても、今回の起動が書かなければ不活性。
# 「ファイルに ProfileApplied があるか」で見る実装はここで黙る（増分で見る理由）。
SANDBOX_GROK_HOME="$TMP/sandbox-grok-home-preexisting"
mkdir -p "$SANDBOX_GROK_HOME/sessions"
printf '%s\n' "$SANDBOX_APPLIED_LINE" > "$SANDBOX_GROK_HOME/sessions/sandbox-events.jsonl"
printf '%s\n' "$SANDBOX_APPLIED_LINE" > "$SANDBOX_GROK_HOME/sandbox-events.jsonl"
sandbox_inert_case "過去の ProfileApplied が残るログで今回 0 行増" "sandbox-inert-preexisting.log"
unset SANDBOX_GROK_HOME
# 目印ではない stderr 行が出ていても、増分 0 なら不活性（stderr 空を条件にすると
# 無関係な 1 行で黙る側へ戻る）。
write_sandbox_stub 'echo "note: using default configuration" >&2
exit 0'
sandbox_inert_case "目印ではない stderr 行 + イベント増分 0" "sandbox-inert-stray.log"
# 増えたのが ProfileApplied 以外の行（ApplyFailed）だけなら不活性。行数そのものを
# 数える実装はここで黙る（数えるのは ProfileApplied の行だけ）。
SANDBOX_OTHER_EVENT_FILE="$TMP/sandbox-other-event-line.jsonl"
printf '%s\n' '{"timestamp":"2026-09-25T00:00:00Z","event_type":"ApplyFailed","profile":"read-only"}' > "$SANDBOX_OTHER_EVENT_FILE"
write_sandbox_stub "mkdir -p \"\$GROK_HOME/sessions\"
cat \"$SANDBOX_OTHER_EVENT_FILE\" >> \"\$GROK_HOME/sessions/sandbox-events.jsonl\"
exit 0"
sandbox_inert_case "ProfileApplied 以外の行（ApplyFailed）だけが増える" "sandbox-inert-other-event.log"

# 判定不能（undetermined）: イベントログの置き場が通常ファイルでない（ここではディレクトリ）。
# 数えられない入力を 0 と読むと不活性・正常のどちらにも化けるので、判定不能として明示する。
# root でも再現できるよう、権限（chmod 000）ではなく置き場の種類で作る。
write_sandbox_stub 'exit 0'
SANDBOX_GROK_HOME="$TMP/sandbox-grok-home-dir"
mkdir -p "$SANDBOX_GROK_HOME/sessions/sandbox-events.jsonl"
SANDBOX_UNDETERMINED_LOG="$TMP/sandbox-undetermined.log"
if run_sandbox_plan "$SANDBOX_UNDETERMINED_LOG" \
  && grep -q 'grok-cli: この環境で sandbox が効くかを起動前に判定できませんでした' "$SANDBOX_UNDETERMINED_LOG" \
  && grep -q 'is not a readable regular file' "$SANDBOX_UNDETERMINED_LOG" \
  && ! grep -q 'sandbox を適用できません' "$SANDBOX_UNDETERMINED_LOG" \
  && grep -q -- '--exclude-cli grok-cli' "$SANDBOX_UNDETERMINED_LOG" \
  && ! grep -q 'exclude_clis: "grok-cli"' "$SANDBOX_UNDETERMINED_LOG" \
  && grep -q 'grok-cli \[flat-rate\]:' "$SANDBOX_UNDETERMINED_LOG"; then
  ok "undetermined: イベントログが数えられない環境は「判定できない」と明示する（黙らない・適用不可と断定しない・恒久除外は案内しない）"
else
  bad "undetermined: 数えられないイベントログで判定不能の表示にならない"
  tail -30 "$SANDBOX_UNDETERMINED_LOG" | sed 's/^/    | /' >&2
fi
unset SANDBOX_GROK_HOME

# 実行時の起動前ガード（verify_readonly_prelaunch）だけが拒否していた read-only 境界違反も
# dry-run の段階で同じ判定関数から検出する（write-granted / grants-unknown）。
# 1) GROK_HOME が作業ツリーと重なる → write-granted（inspect 起動前に拒否）
write_sandbox_stub "mkdir -p \"\$GROK_HOME/sessions\"
cat \"$SANDBOX_APPLIED_FILE\" >> \"\$GROK_HOME/sessions/sandbox-events.jsonl\"
exit 0"
SANDBOX_GROK_HOME="$REPO/.grok-overlap"
SANDBOX_WG_HOME_LOG="$TMP/sandbox-write-granted-home.log"
if run_sandbox_plan "$SANDBOX_WG_HOME_LOG" \
  && grep -q 'grok-cli: この環境では sandbox を適用できません' "$SANDBOX_WG_HOME_LOG" \
  && grep -q 'working tree overlaps a known Grok writable root' "$SANDBOX_WG_HOME_LOG" \
  && grep -q 'read-only 境界を保証できません' "$SANDBOX_WG_HOME_LOG" \
  && grep -q 'exclude_clis: "grok-cli"' "$SANDBOX_WG_HOME_LOG" \
  && [ ! -s "$SANDBOX_ARGV_LOG" ] \
  && grep -q 'grok-cli \[flat-rate\]:' "$SANDBOX_WG_HOME_LOG"; then
  ok "write-granted（GROK_HOME が作業ツリーと重なる）: inspect を起動せずに起動前拒否を警告する"
else
  bad "write-granted（GROK_HOME 重複）: 警告または非起動が期待と違う（argv=$(cat "$SANDBOX_ARGV_LOG")）"
  tail -30 "$SANDBOX_WG_HOME_LOG" | sed 's/^/    | /' >&2
fi
rm -rf "$REPO/.grok-overlap"
unset SANDBOX_GROK_HOME

# 2) ProfileApplied の read_write_paths が作業ツリーを含む → write-granted
SANDBOX_WG_EVENT_FILE="$TMP/sandbox-wg-event.jsonl"
printf '{"timestamp":"2026-09-25T00:00:00Z","event_type":"ProfileApplied","profile":"read-only","enforced":true,"workspace":"%s","read_write_paths":["%s"]}\n' "$REPO" "$REPO" > "$SANDBOX_WG_EVENT_FILE"
write_sandbox_stub "mkdir -p \"\$GROK_HOME/sessions\"
cat \"$SANDBOX_WG_EVENT_FILE\" >> \"\$GROK_HOME/sessions/sandbox-events.jsonl\"
exit 0"
SANDBOX_WG_GRANT_LOG="$TMP/sandbox-write-granted-grant.log"
if run_sandbox_plan "$SANDBOX_WG_GRANT_LOG" \
  && grep -q 'grok-cli: この環境では sandbox を適用できません' "$SANDBOX_WG_GRANT_LOG" \
  && grep -q 'recorded read_write_paths overlapping the working tree' "$SANDBOX_WG_GRANT_LOG" \
  && grep -q 'read-only 境界を保証できません' "$SANDBOX_WG_GRANT_LOG" \
  && grep -q 'exclude_clis: "grok-cli"' "$SANDBOX_WG_GRANT_LOG"; then
  ok "write-granted（read_write_paths が作業ツリーを含む）: 起動前拒否を警告する"
else
  bad "write-granted（read_write_paths 重複）: 警告が期待と違う"
  tail -30 "$SANDBOX_WG_GRANT_LOG" | sed 's/^/    | /' >&2
fi

# 3) ProfileApplied に read_write_paths が無い（grants-unknown）→ undetermined（恒久除外は案内しない）
SANDBOX_GU_EVENT_FILE="$TMP/sandbox-gu-event.jsonl"
printf '{"timestamp":"2026-09-25T00:00:00Z","event_type":"ProfileApplied","profile":"read-only","enforced":true,"workspace":"%s"}\n' "$REPO" > "$SANDBOX_GU_EVENT_FILE"
write_sandbox_stub "mkdir -p \"\$GROK_HOME/sessions\"
cat \"$SANDBOX_GU_EVENT_FILE\" >> \"\$GROK_HOME/sessions/sandbox-events.jsonl\"
exit 0"
SANDBOX_GU_LOG="$TMP/sandbox-grants-unknown.log"
if run_sandbox_plan "$SANDBOX_GU_LOG" \
  && grep -q 'grok-cli: この環境で sandbox が効くかを起動前に判定できませんでした' "$SANDBOX_GU_LOG" \
  && grep -q 'grants-unknown' "$SANDBOX_GU_LOG" \
  && ! grep -q 'sandbox を適用できません' "$SANDBOX_GU_LOG" \
  && ! grep -q 'exclude_clis: "grok-cli"' "$SANDBOX_GU_LOG"; then
  ok "undetermined（read_write_paths 欠落で grants-unknown）: 判定不能として明示し恒久除外は案内しない"
else
  bad "undetermined（read_write_paths 欠落）: 判定不能の表示にならない"
  tail -30 "$SANDBOX_GU_LOG" | sed 's/^/    | /' >&2
fi

# 4) 相対パスの GROK_HOME で既知ルートの物理パスを解決できない（grants-unknown）→ undetermined
# 直前ケースの grants-unknown stub を引き継ぐと ff_grok_known_roots_safe 破損時に偽緑になるため、
# 正常な ProfileApplied stub へ戻し inspect 非起動と理由文の両方を確認する。
write_sandbox_stub "mkdir -p \"\$GROK_HOME/sessions\"
cat \"$SANDBOX_APPLIED_FILE\" >> \"\$GROK_HOME/sessions/sandbox-events.jsonl\"
exit 0"
: > "$SANDBOX_ARGV_LOG"
SANDBOX_RELHOME_RC=0
SANDBOX_RELHOME_OUT="$(cd "$REPO" && run_isolated GROK_HOME="relative-grok-home" PATH="$SANDBOX_STUB:$PATH" \
  bash "$ADAPTERS_DIR/grok-cli-adapter.sh" --probe-sandbox review 2>/dev/null)" || SANDBOX_RELHOME_RC=$?
if [ "$SANDBOX_RELHOME_RC" -eq 3 ] \
  && [ "$(printf '%s\n' "$SANDBOX_RELHOME_OUT" | sed -n '1p')" = "undetermined" ] \
  && [[ "$SANDBOX_RELHOME_OUT" == *'could not resolve physical paths'* ]] \
  && [ ! -s "$SANDBOX_ARGV_LOG" ]; then
  ok "undetermined（相対 GROK_HOME で既知ルートが grants-unknown）: inspect 非起動で rc=3 / undetermined を返す"
else
  bad "undetermined（相対 GROK_HOME）: rc=${SANDBOX_RELHOME_RC} argv='$(cat "$SANDBOX_ARGV_LOG")' out='$(printf '%s' "$SANDBOX_RELHOME_OUT" | head -2)'"
fi

# 5) サブディレクトリから dry-run を起動しても REPO_ROOT 基準で GROK_HOME 重複（write-granted）を検出する
mkdir -p "$REPO/sub-cwd" "$REPO/.grok-overlap-sub"
: > "$SANDBOX_ARGV_LOG"
SANDBOX_SUB_LOG="$TMP/sandbox-write-granted-sub.log"
if (
    cd "$REPO/sub-cwd"
    run_isolated PATH="$SANDBOX_STUB:$PATH" GROK_HOME="$REPO/.grok-overlap-sub" bash "$MULTI_AGENT" \
      --task review --mode cross-model --base develop --dry-run
  ) >"$SANDBOX_SUB_LOG" 2>&1 \
  && grep -q 'grok-cli: この環境では sandbox を適用できません' "$SANDBOX_SUB_LOG" \
  && grep -q 'working tree overlaps a known Grok writable root' "$SANDBOX_SUB_LOG" \
  && [ ! -s "$SANDBOX_ARGV_LOG" ]; then
  ok "write-granted（サブディレクトリ起動）: REPO_ROOT 基準で GROK_HOME 重複を検出し inspect を起動しない"
else
  bad "write-granted（サブディレクトリ起動）: 警告または非起動が期待と違う（argv=$(cat "$SANDBOX_ARGV_LOG")）"
  tail -30 "$SANDBOX_SUB_LOG" | sed 's/^/    | /' >&2
fi
rm -rf "$REPO/sub-cwd" "$REPO/.grok-overlap-sub"

# 判定不能: GROK_HOME も HOME も無い（イベントログの置き場を決められない）。
# orchestrator 経由では HOME を外せない（他の経路が HOME を要る）ので、アダプタの
# probe 入口を直接叩いて出力契約（rc=3 / 1 行目 undetermined）を見る。
SANDBOX_NOHOME_RC=0
SANDBOX_NOHOME_OUT="$(cd "$REPO" && run_isolated -u HOME -u GROK_HOME PATH="$SANDBOX_STUB:$PATH" \
  bash "$ADAPTERS_DIR/grok-cli-adapter.sh" --probe-sandbox review 2>/dev/null)" || SANDBOX_NOHOME_RC=$?
if [ "$SANDBOX_NOHOME_RC" -eq 3 ] \
  && [ "$(printf '%s\n' "$SANDBOX_NOHOME_OUT" | sed -n '1p')" = "undetermined" ] \
  && [[ "$SANDBOX_NOHOME_OUT" == *'GROK_HOME and HOME are both unset'* ]]; then
  ok "undetermined: GROK_HOME も HOME も無い環境は probe が rc=3 / undetermined を返す"
else
  bad "undetermined: HOME 不在の probe が判定不能を返さない（rc=${SANDBOX_NOHOME_RC}: $(printf '%s' "$SANDBOX_NOHOME_OUT" | head -1)）"
fi

sandbox_undetermined_case() { # $1: ケース名, $2: ログ名, $3: 理由文の部分文字列
  local label="$1" log="$TMP/$2" needle="$3"
  if run_sandbox_plan "$log" \
    && grep -q 'grok-cli: この環境で sandbox が効くかを起動前に判定できませんでした' "$log" \
    && grep -qF -- "$needle" "$log" \
    && ! grep -q 'sandbox を適用できません' "$log" \
    && grep -q 'grok-cli \[flat-rate\]:' "$log"; then
    ok "undetermined（${label}）: 判定不能として明示する"
  else
    bad "undetermined（${label}）: 判定不能の表示にならない"
    tail -30 "$log" | sed 's/^/    | /' >&2
  fi
}

# 判定不能: イベントログの親ディレクトリを検索できない（<home>/sessions が chmod 000）。
# `-e` はこのとき偽になるので、不在と読むと「増分 0 = inert」と誤診して恒久除外を案内する。
# root は権限を越えて検索できるため再現しない — その環境ではこのケースだけを部分 skip にする。
write_sandbox_stub 'exit 0'
SANDBOX_GROK_HOME="$TMP/sandbox-grok-home-nosearch"
mkdir -p "$SANDBOX_GROK_HOME/sessions"
chmod 000 "$SANDBOX_GROK_HOME/sessions"
if [ -x "$SANDBOX_GROK_HOME/sessions" ]; then
  chmod 755 "$SANDBOX_GROK_HOME/sessions"
  echo "  ○ skip: chmod 000 のディレクトリを検索できてしまう実行者（root 等）のため、親ディレクトリ検索不可のケースを実施しない"
else
  sandbox_undetermined_case "イベントログの親ディレクトリを検索できない" "sandbox-undetermined-nosearch.log" \
    'a directory above it is not searchable'
  chmod 755 "$SANDBOX_GROK_HOME/sessions"
fi
unset SANDBOX_GROK_HOME

# 判定不能: probe の間にログが縮んだ（切り詰め・ローテート）。起点との差が負になるので、
# 今回の起動が書いた行を切り分けられない。
SANDBOX_GROK_HOME="$TMP/sandbox-grok-home-shrink"
mkdir -p "$SANDBOX_GROK_HOME/sessions"
printf '%s\n' "$SANDBOX_APPLIED_LINE" > "$SANDBOX_GROK_HOME/sessions/sandbox-events.jsonl"
write_sandbox_stub ': > "$GROK_HOME/sessions/sandbox-events.jsonl"
exit 0'
sandbox_undetermined_case "新置き場が probe 中に縮む" "sandbox-undetermined-shrink.log" 'shrank during the probe'
unset SANDBOX_GROK_HOME
# 旧置き場だけが縮み、新置き場は 2 行増える（合計は増える）。合計の増減だけで見る実装は
# ここで黙る — 縮んだ側の窓にこの起動の ApplyFailed が消えていても見えない。
SANDBOX_GROK_HOME="$TMP/sandbox-grok-home-shrink-legacy"
mkdir -p "$SANDBOX_GROK_HOME"
printf '%s\n' "$SANDBOX_APPLIED_LINE" > "$SANDBOX_GROK_HOME/sandbox-events.jsonl"
write_sandbox_stub "mkdir -p \"\$GROK_HOME/sessions\"
cat \"$SANDBOX_APPLIED_FILE\" \"$SANDBOX_APPLIED_FILE\" >> \"\$GROK_HOME/sessions/sandbox-events.jsonl\"
: > \"\$GROK_HOME/sandbox-events.jsonl\"
exit 0"
sandbox_undetermined_case "旧置き場だけが縮む（合計は増える）" "sandbox-undetermined-shrink-legacy.log" 'shrank during the probe'
unset SANDBOX_GROK_HOME

# 判定不能: probe の一時ファイルを作れない（probe を起動できない）。PATH の先頭に
# 失敗する mktemp を置き、アダプタの probe 入口を直接叩く（orchestrator 側も mktemp を
# 使うので dry-run 全体を通すと別の所で落ちる）。macOS の mktemp は TMPDIR を無視して
# 成功しうるので、TMPDIR の差し替えは差し込み点にならない。
SANDBOX_MKTEMP_STUB="$TMP/sandbox-mktemp-fail"
mkdir -p "$SANDBOX_MKTEMP_STUB"
printf '%s\n' '#!/usr/bin/env bash' 'echo "mktemp: forced failure" >&2' 'exit 1' > "$SANDBOX_MKTEMP_STUB/mktemp"
chmod +x "$SANDBOX_MKTEMP_STUB/mktemp"
mkdir -p "$TMP/sandbox-grok-home-mktemp"
SANDBOX_MKTEMP_RC=0
SANDBOX_MKTEMP_OUT="$(cd "$REPO" && run_isolated PATH="$SANDBOX_MKTEMP_STUB:$SANDBOX_STUB:$PATH" \
  GROK_HOME="$TMP/sandbox-grok-home-mktemp" \
  bash "$ADAPTERS_DIR/grok-cli-adapter.sh" --probe-sandbox review 2>/dev/null)" || SANDBOX_MKTEMP_RC=$?
if [ "$SANDBOX_MKTEMP_RC" -eq 3 ] \
  && [ "$(printf '%s\n' "$SANDBOX_MKTEMP_OUT" | sed -n '1p')" = "undetermined" ] \
  && [[ "$SANDBOX_MKTEMP_OUT" == *'check TMPDIR'* ]]; then
  ok "undetermined: probe の一時ファイルを作れないと rc=3 / undetermined（理由に check TMPDIR）を返す"
else
  bad "undetermined: mktemp 失敗の probe が判定不能を返さない（rc=${SANDBOX_MKTEMP_RC}: $(printf '%s' "$SANDBOX_MKTEMP_OUT" | head -1)）"
fi

# fail-open の 4 形。probe が拒否を確定できない失敗で毎回警告すると、存在しない
# 環境問題を恒常表示することになる（そして本物の警告が読み飛ばされる）。
#   1) 拒否と無関係な非 0（未ログイン）
#   2) 目印を**本文中に引用しただけ**の非 0 — 行頭アンカーの意味
#   3) 想定外の rc（サブコマンド消失などの雑多な失敗）
#   4) grok が PATH に無い（アダプタが preflight で rc=1 になる）
sandbox_fail_open_case() { # $1: ケース名, $2: ログ名
  local label="$1" log="$TMP/$2"
  shift 2
  if run_sandbox_plan "$log" "$@" && ! grep -q 'sandbox を適用できません' "$log" \
    && ! grep -q 'sandbox が効くかを起動前に判定できませんでした' "$log" \
    && ! grep -q '結果が INCOMPLETE になる可能性があります' "$log"; then
    ok "fail-open: ${label}では警告を出さない"
  else
    bad "fail-open 破れ: ${label}で警告が出た（誤警告）"
    tail -20 "$log" | sed 's/^/    | /' >&2
  fi
}

write_sandbox_stub 'echo "error: not logged in" >&2
exit 1'
sandbox_fail_open_case "拒否と無関係な probe 失敗（未ログイン）" "sandbox-unknown.log"

write_sandbox_stub 'echo "error: config parse failed (hint: a sandbox could not be applied message may follow)" >&2
exit 1'
sandbox_fail_open_case "目印を行中に引用しただけの失敗" "sandbox-quoted.log"

write_sandbox_stub 'echo "error: unknown subcommand '"'"'inspect'"'"'" >&2
exit 42'
sandbox_fail_open_case "想定外の rc=42" "sandbox-rc42.log"

# grok 不在: PATH から除いてアダプタの preflight を踏ませる
rm -f "$SANDBOX_STUB/grok"
# #1341: stubの削除だけではホストの実grokへfallbackするためPATHを隔離する。
if SANDBOX_YQ="$(command -v yq)" && [ -x "$SANDBOX_YQ" ]; then
  ln -s "$SANDBOX_YQ" "$SANDBOX_STUB/yq"
  SANDBOX_MISSING_RC=0
  run_isolated PATH="$SANDBOX_STUB:/usr/bin:/bin" bash "$ADAPTERS_DIR/grok-cli-adapter.sh" \
    --probe-sandbox review > "$TMP/sandbox-missing-preflight.log" 2>&1 || SANDBOX_MISSING_RC=$?
  if [ "$SANDBOX_MISSING_RC" -eq 1 ] && grep -Fq 'is not installed.' "$TMP/sandbox-missing-preflight.log"; then
    ok "隔離 PATH の grok 不在を adapter preflight の rc=1 と診断で確認"
  else
    bad "grok 不在の preflight を確認できない"
  fi
  sed 's/timeout: 900/timeout: 913/' "$PLUGIN_ROOT/scripts/agent-config.yaml" > "$TMP/sandbox-missing-config.yaml"
  PATH="$SANDBOX_STUB:/usr/bin:/bin" sandbox_fail_open_case "grok が PATH に無い" "sandbox-missing.log" --config "$TMP/sandbox-missing-config.yaml"
  if grep -Fq 'grok-cli (grok) — not installed' "$TMP/sandbox-missing.log" && grep -Fq "Config: $TMP/sandbox-missing-config.yaml" "$TMP/sandbox-missing.log" && grep -Fq "Timeout: 913s per CLI" "$TMP/sandbox-missing.log"; then
    ok "grok 不在をCLI一覧に表示し plugin config を読んだプランを検査している"
  else
    bad "grok 不在ケースが config 未読で空振りした"
    cat "$TMP/sandbox-missing.log"
  fi
else
  bad "grok 不在ケースに必要な実行可能 yq が無い"
fi

# timeout の seam は無い（見送り）。probe の上限 SANDBOX_PROBE_TIMEOUT は公開つまみに
# しない方針で固定値なので、30 秒の実待ちなしに timeout 経路へ入れる入口が現状無い。
# fail-open の実装（TIMEOUT_EXIT_CODE を拒否と読まない）はコード側のガードとして
# 残し、検査は上の 4 形に留める。

echo ""
echo "== CLI の除外（--exclude-cli / config exclude_clis） =="

# 引数由来の除外: 実行対象から外れ、プランに 1 行出る（metered skip と同じ扱い）。
# 除外した CLI は「未インストール」と同じ経路を通るので、観点は fallback へ回る。
EXCL_FLAG_LOG="$TMP/exclude-cli-flag.log"
if run_plan "$EXCL_FLAG_LOG" --exclude-cli grok-cli; then
  ok "--exclude-cli の dry-run が成功"
else
  bad "--exclude-cli の dry-run が失敗"
fi
if grep -Fq 'grok-cli excluded (--exclude-cli)' "$EXCL_FLAG_LOG" \
  && grep -Fq 'Excluded CLIs: grok-cli (--exclude-cli)' "$EXCL_FLAG_LOG"; then
  ok "除外した CLI と出所（引数由来）がプランに 1 行ずつ出る"
else
  bad "--exclude-cli の除外表示が不足"
fi
# 除外の実効: grok-cli 名義のタスクがプランに 1 件も無い（表示だけで実体が残る退行を捕まえる）
if ! grep -qE '^   grok-cli \[' "$EXCL_FLAG_LOG"; then
  ok "除外した CLI がプランの実行対象から消えている"
else
  bad "除外したはずの grok-cli がプランに残っている"
fi

# --cli と --exclude-cli が同じ CLI を名指ししたら非 0。片方を優先すると
# 「選んだのに走らない」か「外したのに走る」が黙って起きる。
EXCL_CONFLICT_LOG="$TMP/exclude-cli-conflict.log"
if run_plan "$EXCL_CONFLICT_LOG" --cli grok-cli --exclude-cli grok-cli; then
  bad "--cli と --exclude-cli の同時指定が成功している"
else
  ok "--cli と --exclude-cli の矛盾を非 0 で拒否"
fi
if grep -Fq -e "--cli and --exclude-cli both name 'grok-cli'" "$EXCL_CONFLICT_LOG"; then
  ok "矛盾のエラーが該当 CLI 名を明示"
else
  bad "矛盾のエラーに CLI 名が出ていない"
fi

# 存在しない CLI 名の除外は「外したつもり」で素通りさせない（--cli と同じ扱い）
EXCL_UNKNOWN_LOG="$TMP/exclude-cli-unknown.log"
if run_plan "$EXCL_UNKNOWN_LOG" --exclude-cli cursor-cli; then
  bad "存在しない CLI の除外が成功している"
else
  ok "存在しない CLI の除外を非 0 で拒否"
fi
if grep -Fq "unknown CLI in --exclude-cli: 'cursor-cli'" "$EXCL_UNKNOWN_LOG"; then
  ok "未知 CLI 除外のエラーが入力名を明示"
else
  bad "未知 CLI 除外のエラーに入力名が出ていない"
fi

# 空文字の値は「渡したつもりで渡せていない」形。黙って no-op にすると、外したはずの
# CLI が毎回プランに載り続ける（この機能が消そうとしている状態そのもの）。
EXCL_EMPTY_LOG="$TMP/exclude-cli-empty.log"
EXCL_EMPTY_RC=0
run_plan "$EXCL_EMPTY_LOG" --exclude-cli "" || EXCL_EMPTY_RC=$?
if [[ "$EXCL_EMPTY_RC" -eq 2 ]]; then
  ok "--exclude-cli の空文字を rc=2 で拒否"
else
  bad "--exclude-cli の空文字が rc=${EXCL_EMPTY_RC} で通っている（無言の no-op）"
fi
if grep -Fq -e "ERROR: --exclude-cli には CLI 名が必要です（例: --exclude-cli grok-cli）。" "$EXCL_EMPTY_LOG"; then
  ok "空文字のエラー文がシム（codex-review.sh）と揃っている"
else
  bad "空文字のエラー文がシムと揃っていない"
fi

# 除外の結果 cross-model が 1 本へ縮退したら、クロスモデルが成立していないと分かる形で警告する
EXCL_CROSS_LOG="$TMP/exclude-cli-cross.log"
if run_plan "$EXCL_CROSS_LOG" --mode cross-model --exclude-cli grok-cli --exclude-cli claude-code; then
  ok "cross-model + 除外の dry-run が成功"
else
  bad "cross-model + 除外の dry-run が失敗"
fi
if grep -Fq 'Cross-model plan resolved to a single CLI (codex-cli) after exclusion' "$EXCL_CROSS_LOG" \
  && grep -Fq 'this run is NOT cross-model' "$EXCL_CROSS_LOG" \
  && grep -Fq 'Excluded by --exclude-cli: claude-code grok-cli' "$EXCL_CROSS_LOG"; then
  ok "cross-model の単一 CLI 縮退を除外の名指しつきで警告"
else
  bad "cross-model の単一 CLI 縮退警告が不足"
fi

echo ""
echo "== pair モードの除外（主 / 副） =="

# 副が除外された回: 未インストールと同じ文言に落とすと、install 済みの機械へ偽の
# 理由がレポートまで残り、しかも単一 CLI 縮退の警告が消える（PR #1410 レビュー項目 1）。
PAIR_SUB_EXCL_LOG="$TMP/pair-sub-excluded.log"
if run_plan_pair "$PAIR_SUB_EXCL_LOG" claude-code codex-cli --exclude-cli codex-cli; then
  ok "pair + 副の除外の dry-run が成功（主のみで続行）"
else
  bad "pair + 副の除外の dry-run が失敗"
  cat "$PAIR_SUB_EXCL_LOG"
fi
if grep -Fq "sub reviewer 'codex-cli' excluded by --exclude-cli — running single-reviewer" "$PAIR_SUB_EXCL_LOG" \
  && ! grep -Fq "sub reviewer 'codex-cli' is not installed" "$PAIR_SUB_EXCL_LOG"; then
  ok "副の脱落理由が「除外」で記録される（not installed の偽診断ではない）"
else
  bad "副の除外が not installed として扱われている"
  cat "$PAIR_SUB_EXCL_LOG"
fi
if grep -Fq 'Plan resolved to a single CLI (claude-code)' "$PAIR_SUB_EXCL_LOG"; then
  ok "副が除外で落ちた回に単一 CLI 縮退の警告が出る"
else
  bad "副の除外で単一 CLI 縮退の警告が出ていない"
  cat "$PAIR_SUB_EXCL_LOG"
fi

# 主が除外された回: 非 0 で止まり、理由（除外・出所）と解除方法を名指しする。
# 「Install it」は install 済みの機械で偽の診断になる（レビュー項目 2）。
PAIR_MAIN_EXCL_LOG="$TMP/pair-main-excluded.log"
if run_plan_pair "$PAIR_MAIN_EXCL_LOG" claude-code codex-cli --exclude-cli claude-code; then
  bad "pair + 主の除外が成功している（止まるべき）"
else
  ok "pair + 主の除外を非 0 で拒否"
fi
if grep -Fq "main reviewer 'claude-code' was excluded by --exclude-cli." "$PAIR_MAIN_EXCL_LOG" \
  && grep -Fq "Drop 'claude-code' from --exclude-cli" "$PAIR_MAIN_EXCL_LOG" \
  && ! grep -Fq "main reviewer 'claude-code' is not installed" "$PAIR_MAIN_EXCL_LOG"; then
  ok "主の除外エラーが除外を名指しし、解除方法を案内する"
else
  bad "主の除外エラーが not installed の偽診断のまま"
  cat "$PAIR_MAIN_EXCL_LOG"
fi

echo ""
echo "== 設定由来の除外 =="

# yq は run-all の前提なので、無い環境は skip ではなく fail にする（同 suite の
# grok 不在ケースと同じ扱い）。skip にすると、設定経路の検査が黙って消える。
if ! command -v yq >/dev/null 2>&1; then
  bad "設定由来の除外の検査に必要な yq が無い"
else
  EXCL_CFG="$TMP/exclude-cli-config.yaml"
  sed 's/^#exclude_clis: .*/exclude_clis: "grok-cli, claude-code"/' \
    "$PLUGIN_ROOT/scripts/agent-config.yaml" > "$EXCL_CFG"
  EXCL_CFG_LOG="$TMP/exclude-cli-config.log"
  if run_plan "$EXCL_CFG_LOG" --mode cross-model --config "$EXCL_CFG"; then
    ok "設定由来の除外の dry-run が成功"
  else
    bad "設定由来の除外の dry-run が失敗"
  fi
  if grep -Fq "grok-cli excluded (config exclude_clis" "$EXCL_CFG_LOG" \
    && grep -Fq "Excluded CLIs: claude-code grok-cli (config exclude_clis — --config flag)" "$EXCL_CFG_LOG"; then
    ok "引数なしでも設定の除外が効き、出所（設定由来）がプランに出る"
  else
    bad "設定由来の除外の表示または適用が不足"
  fi
  if ! grep -qE '^   grok-cli \[' "$EXCL_CFG_LOG" && ! grep -qE '^   claude-code \[' "$EXCL_CFG_LOG"; then
    ok "設定由来の除外がプランの実行対象から消えている"
  else
    bad "設定で除外したはずの CLI がプランに残っている"
  fi
  # --cli はその 1 回だけ設定の除外を上回る。ヘッダーは「実際に効いた除外」だけを出す
  EXCL_OVERRIDE_LOG="$TMP/exclude-cli-override.log"
  # Exercise exclusion override with a non-roster headless perspective; the
  # command-requiring Grok rejection has its own headless-security case below.
  if run_plan "$EXCL_OVERRIDE_LOG" --config "$EXCL_CFG" --cli grok-cli --perspective comment-analysis \
    && grep -Fq 'but --cli named it — running it this time' "$EXCL_OVERRIDE_LOG" \
    && grep -Fq 'Excluded CLIs: claude-code (config exclude_clis' "$EXCL_OVERRIDE_LOG" \
    && grep -qE '^   grok-cli \[' "$EXCL_OVERRIDE_LOG"; then
    ok "--cli が設定の除外をその実行だけ上書きし、ヘッダーは実効除外のみを出す"
  else
    bad "設定除外の --cli 上書きが期待どおりでない"
  fi

  # 消費側サイドカー `<repo>/.claude/agent-config.yaml` の自動選択経路（--config なし）。
  # ここまでの設定ケースは全部 --config 明示で、実際に利用者が踏む経路が一度も
  # 通っていなかった（PR #1410 レビュー項目 6）。
  mkdir -p "$REPO/.claude"
  sed 's/^#exclude_clis: .*/exclude_clis: "grok-cli"/' \
    "$PLUGIN_ROOT/scripts/agent-config.yaml" > "$REPO/.claude/agent-config.yaml"
  EXCL_SIDECAR_LOG="$TMP/exclude-cli-sidecar.log"
  if run_plan "$EXCL_SIDECAR_LOG"; then
    ok "サイドカー設定（引数なし）の dry-run が成功"
  else
    bad "サイドカー設定（引数なし）の dry-run が失敗"
    cat "$EXCL_SIDECAR_LOG"
  fi
  if grep -Fq 'Excluded CLIs: grok-cli (config exclude_clis — project override)' "$EXCL_SIDECAR_LOG" \
    && grep -Fq 'grok-cli excluded (config exclude_clis — project override)' "$EXCL_SIDECAR_LOG" \
    && ! grep -qE '^   grok-cli \[' "$EXCL_SIDECAR_LOG"; then
    ok "引数なしでサイドカーの除外が効き、出所が「project override」と出る"
  else
    bad "サイドカー設定の自動選択経路で除外が効いていない"
    cat "$EXCL_SIDECAR_LOG"
  fi

  # retire 済み CLI 名が設定に残っていても実行は止めない（引数由来は従来どおり非 0）。
  # 設定は複数の機械・リポジトリで共有され、hard-fail だと「レビューが 1 本も走らない」
  # という重い故障を、設定を書いた人でない誰かが踏む（PR #1410 レビュー項目 12）。
  sed 's/^#exclude_clis: .*/exclude_clis: "cursor-cli grok-cli"/' \
    "$PLUGIN_ROOT/scripts/agent-config.yaml" > "$REPO/.claude/agent-config.yaml"
  EXCL_STALE_LOG="$TMP/exclude-cli-stale.log"
  if run_plan "$EXCL_STALE_LOG"; then
    ok "設定の未知 CLI 名で実行を止めない"
  else
    bad "設定の未知 CLI 名で実行が止まった"
    cat "$EXCL_STALE_LOG"
  fi
  if grep -Fq "unknown CLI in config exclude_clis (project override): 'cursor-cli' — ignoring it." "$EXCL_STALE_LOG" \
    && grep -Fq 'Excluded CLIs: grok-cli (config exclude_clis' "$EXCL_STALE_LOG"; then
    ok "未知名を警告で名指ししたうえで、妥当な除外はそのまま効く"
  else
    bad "設定の未知 CLI 名の警告または残りの除外が期待どおりでない"
    cat "$EXCL_STALE_LOG"
  fi
  rm -rf "$REPO/.claude"
fi

echo ""
echo "== multi-review.sh --route（変更クラス別のレーン数）の実計画 =="
# review-route.sh の REVIEW_ROUTE を multi-review.sh へ渡す機械的な接続。fast は Codex 1 レーン
# だけで Claude の観点を起動しない実計画になること（宣言だけでなく dispatch に反映されること）を
# dry-run の出力で固定する。巡回の上限は dry-run を数えないが、ホストの記録から隔離するため無効化する。
MULTI_REVIEW="$PLUGIN_ROOT/scripts/multi-review.sh"
run_route() { # $1: output file, $2..: multi-review args
  local output="$1"
  shift
  (
    cd "$REPO"
    run_isolated PATH="$STUB:$PATH" FF_REVIEW_ROUND_LIMIT=0 bash "$MULTI_REVIEW" --base develop --dry-run "$@"
  ) >"$output" 2>&1
}
plan_lanes() { # $1: log → 実計画に載った CLI レーンの名前（1 行 1 件）
  awk '/Execution Plan:/ { p = 1 } p && /^   [a-z][a-z-]* \[[a-z-]*\]:$/ { sub(/^   /, ""); sub(/ \[.*$/, ""); print }' "$1"
}
plan_perspectives() { # $1: log → 実計画の観点（1 行 1 件）
  awk '/Execution Plan:/ { p = 1 } p && /^     - / { sub(/^     - /, ""); print }' "$1"
}
ROUTE_FAST_LOG="$TMP/route-fast.log"
if run_route "$ROUTE_FAST_LOG" --route fast \
  && [ "$(plan_lanes "$ROUTE_FAST_LOG")" = "codex-cli" ] \
  && [ "$(plan_perspectives "$ROUTE_FAST_LOG")" = "comprehensive-review" ]; then
  ok "--route fast の実計画は Codex 1 レーン（comprehensive-review）だけで、Claude のレーンは 0 件"
else
  bad "--route fast の実計画が Codex 1 レーンではない: lanes=[$(plan_lanes "$ROUTE_FAST_LOG" | tr '\n' ' ')] perspectives=[$(plan_perspectives "$ROUTE_FAST_LOG" | tr '\n' ' ')]"
  cat "$ROUTE_FAST_LOG"
fi
ROUTE_FULL_LOG="$TMP/route-full.log"
ROUTE_FULL_USER_LOG="$TMP/route-full-user.log"
ROUTE_FULL_WANT="claude-code:code-review claude-code:comment-analysis claude-code:error-handler-hunt claude-code:test-analysis codex-cli:comprehensive-review"
plan_lane_pairs() { # $1: log → 「CLI:観点」を整列して空白区切り 1 行
  awk '/Execution Plan:/ { p = 1 } p && /^   [a-z][a-z-]* \[[a-z-]*\]:$/ { c = $1 } p && /^     - / { print c ":" $2 }' "$1" | sort | tr '\n' ' ' | sed 's/ $//'
}
if run_route "$ROUTE_FULL_LOG" --route full && [ "$(plan_lane_pairs "$ROUTE_FULL_LOG")" = "$ROUTE_FULL_WANT" ]; then
  ok "--route full の実計画は 5 レーン（claude-code の 4 観点 + codex-cli の comprehensive-review）"
else
  bad "--route full の実計画が 5 レーンではない: [$(plan_lane_pairs "$ROUTE_FULL_LOG")]"
  cat "$ROUTE_FULL_LOG"
fi
# --route full に --delegate-to-host=grok-cli を添えると主がホストのレーン（grok-cli）、副が codex-cli になる（Issue `#2118`）
ROUTE_FULL_GROK_LOG="$TMP/route-full-grok.log"
ROUTE_FULL_GROK_WANT="codex-cli:comprehensive-review grok-cli:code-review grok-cli:comment-analysis grok-cli:error-handler-hunt grok-cli:test-analysis"
if run_route "$ROUTE_FULL_GROK_LOG" --route full --delegate-to-host=grok-cli \
  && [ "$(plan_lane_pairs "$ROUTE_FULL_GROK_LOG")" = "$ROUTE_FULL_GROK_WANT" ]; then
  ok "--route full --delegate-to-host=grok-cli は主 grok-cli の 4 観点 + 副 codex-cli の comprehensive-review"
else
  bad "--route full --delegate-to-host=grok-cli の実計画が違う: [$(plan_lane_pairs "$ROUTE_FULL_GROK_LOG")]"
  cat "$ROUTE_FULL_GROK_LOG"
fi
# 利用者設定（主・副・単一固定）が別でも、--route full は同じ 5 レーンになる
if (
  cd "$REPO"
  run_isolated PATH="$STUB:$PATH" FF_REVIEW_ROUND_LIMIT=0 MULTI_AGENT_REVIEW_MAIN=grok-cli MULTI_AGENT_REVIEW_SUB= \
    MULTI_AGENT_CROSS_REVIEW=off bash "$MULTI_REVIEW" --base develop --dry-run --route full
) >"$ROUTE_FULL_USER_LOG" 2>&1 && [ "$(plan_lane_pairs "$ROUTE_FULL_USER_LOG")" = "$ROUTE_FULL_WANT" ]; then
  ok "--route full は利用者設定の主・副・cross_review=off に依らず同じ 5 レーン"
else
  bad "--route full が利用者設定で 5 レーンから外れた: [$(plan_lane_pairs "$ROUTE_FULL_USER_LOG")]"
fi

# 主担当ホストと --route full の主レーンの食い違い（Issue `#3427`）。full は変更規模の経路だが、委譲なしの
# 主は claude-code に固定なので、ほかのホストでは主担当が入れ替わる。案内は出すが、実計画と終了コードは
# 変えない。出す回（主がホストと違う full）と出さない回を同じ針で対にする — 片側だけだと、常に出す・
# 常に黙る実装のどちらかが緑で通る。run_isolated はホストの印を落とすので、印は引数で明示する
HOST_GAP_NEEDLE='主担当の食い違い: このホストは '
run_host_route() { # $1: output, $2: PATH, $3: ホストの印（NAME=値 を空白区切り。無しは空）, $4..: multi-review args
  local output="$1" path="$2" marks="$3"
  shift 3
  (
    cd "$REPO"
    # shellcheck disable=SC2086 # 印は空白区切りの NAME=値 の並びとして渡す
    run_isolated PATH="$path" FF_REVIEW_ROUND_LIMIT=0 $marks bash "$MULTI_REVIEW" --base develop --dry-run "$@"
  ) >"$output" 2>&1
}
host_gap_missing() { # $1: log, $2..: 必要な文 → 無い文を並べる（すべて在れば空）
  local log="$1" needle out=""
  shift
  for needle in "$@"; do
    grep -qF -- "$needle" "$log" || out="${out} [${needle}]"
  done
  printf '%s' "$out"
}
HOST_GAP_LOG="$TMP/host-gap.log"
HOST_GAP_CASES=0
# 出す回: 主が claude-code の full を、ほかの 3 ホストから委譲なしで起動する
for host_case in 'codex-cli|CODEX_THREAD_ID=t-1|claude-code grok-cli' 'grok-cli|GROK_AGENT=1|claude-code codex-cli' \
  'antigravity-cli|ANTIGRAVITY_AGENT=1|claude-code codex-cli grok-cli'; do
  IFS='|' read -r gap_host gap_mark gap_extra <<< "$host_case"
  HOST_GAP_CASES=$((HOST_GAP_CASES + 1))
  gap_rc=0
  run_host_route "$HOST_GAP_LOG" "$STUB:$PATH" "$gap_mark" --route full || gap_rc=$?
  gap_missing="$(host_gap_missing "$HOST_GAP_LOG" \
    "${HOST_GAP_NEEDLE}${gap_host} ですが、計画の主は claude-code、副は codex-cli です。" \
    'ネイティブレビュー: 未実施。' "完走しても ${gap_host} のネイティブレビュー完了とは扱わない" \
    '主担当を claude-code へ切り替える指示ではない' "（候補: ${gap_extra}）" \
    '--mode cross-model --cli <候補の 1 つ> --perspective comprehensive-review --output-dir' \
    '--print-reviewers で lane_precheck が unavailable の CLI は除く（unknown は起動するまで分からない）' \
    "--route full --delegate-to-host=${gap_host}")"
  if [ "$gap_rc" -eq 0 ] && [ -z "$gap_missing" ] && [ "$(plan_lane_pairs "$HOST_GAP_LOG")" = "$ROUTE_FULL_WANT" ]; then
    ok "${gap_host} ホストの委譲なし full は、実計画を変えずに主副・ネイティブ未実施・推奨手順を出す"
  else
    bad "${gap_host} ホストの full の案内が足りない: rc=${gap_rc} plan=[$(plan_lane_pairs "$HOST_GAP_LOG")] 不足:${gap_missing}"
  fi
done
# cross_review=off でも明示起動は従来の計画のまま。追加 1 本は「有効なら」の条件付きで示す
gap_rc=0
run_host_route "$HOST_GAP_LOG" "$STUB:$PATH" 'CODEX_THREAD_ID=t-1 MULTI_AGENT_CROSS_REVIEW=off' --route full || gap_rc=$?
gap_missing="$(host_gap_missing "$HOST_GAP_LOG" "${HOST_GAP_NEEDLE}codex-cli" '追加レビューが有効なら、別 CLI を 1 本だけ足す')"
if [ "$gap_rc" -eq 0 ] && [ -z "$gap_missing" ] && [ "$(plan_lane_pairs "$HOST_GAP_LOG")" = "$ROUTE_FULL_WANT" ]; then
  ok "cross_review=off の full も計画は従来どおりで、追加 1 本は有効な回だけの手順として示す"
else
  bad "cross_review=off の full: rc=${gap_rc} plan=[$(plan_lane_pairs "$HOST_GAP_LOG")] 不足:${gap_missing}"
fi
# 副が落ちた回は、指定した組ではなく実計画の副を書く
mkdir -p "$REPO/.claude"
sed 's/^#exclude_clis: .*/exclude_clis: "codex-cli"/' "$PLUGIN_ROOT/scripts/agent-config.yaml" > "$REPO/.claude/agent-config.yaml"
gap_rc=0
run_host_route "$HOST_GAP_LOG" "$STUB:$PATH" 'CODEX_THREAD_ID=t-1' --route full || gap_rc=$?
rm -rf "$REPO/.claude"
gap_missing="$(host_gap_missing "$HOST_GAP_LOG" "${HOST_GAP_NEEDLE}codex-cli ですが、計画の主は claude-code、副は なし です。")"
if [ "$gap_rc" -eq 0 ] && [ -z "$gap_missing" ] && [ "$(plan_lanes "$HOST_GAP_LOG")" = "claude-code" ] \
  && ! grep -qF -- '--delegate-to-host=codex-cli' "$HOST_GAP_LOG"; then
  ok "副（ホスト自身）が除外で落ちた回は、案内の副も「なし」になり、除外で止まる委譲を案内しない"
else
  bad "副が落ちた回の案内が実計画と違う: rc=${gap_rc} lanes=[$(plan_lanes "$HOST_GAP_LOG")] 不足:${gap_missing}"
fi
# 計画を組めない環境: 従来どおり exit 1 だが、CLI の導入や除外の見直しだけを次の一手にしない。
# ホスト自身を除外している回は、委譲しても除外で止まるので、委譲のコマンドは案内しない
#   名前|PATH の先頭|exclude_clis|止まった理由の文|委譲の案内（yes / no）
# 除外は設定で渡す（--route full と --exclude-cli は併用できない）。絞った PATH には設定を読む yq だけを足す。
# yq が無い環境は除外が効かず、止まった理由の照合が赤になる
CODEX_ONLY="$TMP/codex-only-bin"
NO_CLI="$TMP/no-cli-bin"
mkdir -p "$CODEX_ONLY" "$NO_CLI"
printf '%s\n' '#!/usr/bin/env bash' 'exit 99' > "$CODEX_ONLY/codex"
chmod +x "$CODEX_ONLY/codex"
if GAP_YQ="$(command -v yq)" && [ -x "$GAP_YQ" ]; then
  ln -s "$GAP_YQ" "$CODEX_ONLY/yq"
fi
NO_PLAN_CASES=0
while IFS='|' read -r gap_name gap_bin gap_exclude gap_reason gap_delegate; do
  [ -n "$gap_name" ] || continue
  NO_PLAN_CASES=$((NO_PLAN_CASES + 1))
  if [ -n "$gap_exclude" ]; then
    mkdir -p "$REPO/.claude"
    sed "s/^#exclude_clis: .*/exclude_clis: \"${gap_exclude}\"/" "$PLUGIN_ROOT/scripts/agent-config.yaml" > "$REPO/.claude/agent-config.yaml"
  fi
  gap_rc=0
  run_host_route "$HOST_GAP_LOG" "$gap_bin:/usr/bin:/bin" 'CODEX_THREAD_ID=t-1' --route full || gap_rc=$?
  rm -rf "$REPO/.claude"
  gap_missing="$(host_gap_missing "$HOST_GAP_LOG" "$gap_reason" \
    "${HOST_GAP_NEEDLE}codex-cli ですが、--route full の主は claude-code で、計画を組めませんでした。" \
    'ネイティブレビュー: 未実施。' '別 CLI の追加は省く')"
  gap_got=no
  ! grep -qF -- '--delegate-to-host=codex-cli' "$HOST_GAP_LOG" || gap_got=yes
  if [ "$gap_rc" -eq 1 ] && [ -z "$gap_missing" ] && [ "$gap_got" = "$gap_delegate" ] && ! grep -qF -- '--mode cross-model' "$HOST_GAP_LOG"; then
    ok "計画を組めない Codex ホストの full（${gap_name}）は exit 1 のまま、ネイティブで進める手順を示す"
  else
    bad "計画を組めない Codex ホストの full（${gap_name}）: rc=${gap_rc} 委譲の案内=${gap_got} 不足:${gap_missing}"
  fi
done <<NO_PLAN
別 CLI が無い|${CODEX_ONLY}||main reviewer 'claude-code' is not installed|yes
AI CLI が 1 本も無い|${NO_CLI}||No AI CLIs are installed|yes
導入済みの CLI を全部除外|${CODEX_ONLY}|codex-cli|every installed CLI was excluded|no
NO_PLAN
if [ "$NO_PLAN_CASES" -eq 3 ]; then
  ok "計画を組めない環境 3 件をすべて回した"
else
  bad "計画を組めない環境が 3 件ではない（空の集合を緑にしない）: ${NO_PLAN_CASES}"
fi
# 出さない回: 主担当が入れ替わらない・レーンを利用者が選んだ・ホストを判定できない
#   名前|ホストの印|実計画（CLI:観点を整列。- はホストの印だけを外した回と同じ計画）|引数
while IFS='|' read -r gap_name gap_mark gap_want gap_args; do
  [ -n "$gap_name" ] || continue
  HOST_GAP_CASES=$((HOST_GAP_CASES + 1))
  gap_rc=0
  if [ "$gap_want" = - ]; then
    # shellcheck disable=SC2086 # 引数は空白区切りの並びとして渡す
    run_host_route "$HOST_GAP_LOG" "$STUB:$PATH" "${gap_mark#CODEX_THREAD_ID=t-1}" $gap_args || gap_rc=$?
    gap_want="$(plan_lane_pairs "$HOST_GAP_LOG")"
  fi
  # shellcheck disable=SC2086 # 同上
  run_host_route "$HOST_GAP_LOG" "$STUB:$PATH" "$gap_mark" $gap_args || gap_rc=$?
  gap_plan="$(plan_lane_pairs "$HOST_GAP_LOG")"
  if [ "$gap_rc" -eq 0 ] && [ -n "$gap_plan" ] && [ "$gap_plan" = "$gap_want" ] \
    && ! grep -qF -- "$HOST_GAP_NEEDLE" "$HOST_GAP_LOG" && ! grep -qF 'ネイティブレビュー: 未実施' "$HOST_GAP_LOG"; then
    ok "食い違いの案内を出さない: ${gap_name}"
  else
    bad "食い違いの案内が出る回・計画が違う: ${gap_name}: rc=${gap_rc} plan=[${gap_plan}]"
  fi
done <<GAP_CASES
Claude Code ホストの full（主がホストと一致）|CLAUDECODE=1|${ROUTE_FULL_WANT}|--route full
ホストの印が無い full||${ROUTE_FULL_WANT}|--route full
ホストの印が 2 つの full（入れ子の向きが分からない）|CLAUDECODE=1 CODEX_THREAD_ID=t-1|${ROUTE_FULL_WANT}|--route full
Codex ホストの明示委譲（主 codex-cli・副 claude-code）|CODEX_THREAD_ID=t-1|claude-code:comprehensive-review codex-cli:code-review codex-cli:comment-analysis codex-cli:error-handler-hunt codex-cli:test-analysis|--route full --delegate-to-host=codex-cli
Codex ホストの委譲フラグだけ（レーン名は claude-code のまま、実行はホスト）|CODEX_THREAD_ID=t-1|${ROUTE_FULL_WANT}|--route full --delegate-to-host
Codex ホストで主を利用者が選んだ pair（--route なし）|CODEX_THREAD_ID=t-1 MULTI_AGENT_REVIEW_MAIN=claude-code MULTI_AGENT_REVIEW_SUB=codex-cli|-|--mode pair
Codex 主担当の追加 1 本（Claude Code の総合レビュー）|CODEX_THREAD_ID=t-1|claude-code:comprehensive-review|--mode cross-model --cli claude-code --perspective comprehensive-review
Codex ホストの外部 CLI 明示（--route none）|CODEX_THREAD_ID=t-1|-|--route none --cli claude-code --cli codex-cli
Codex ホストの fast（親の直読を含む経路）|CODEX_THREAD_ID=t-1|codex-cli:comprehensive-review|--route fast
GAP_CASES
if [ "$HOST_GAP_CASES" -eq 12 ]; then
  ok "食い違いの案内のケースは 12 件（出す 3 ホスト + 出さない 9 経路）すべてを回した"
else
  bad "食い違いの案内のケースが 12 件ではない（空の集合を緑にしない）: ${HOST_GAP_CASES}"
fi
ROUTE_CONFLICT_RC=0
run_route "$TMP/route-conflict.log" --route fast --cli claude-code || ROUTE_CONFLICT_RC=$?
ROUTE_FULL_CONFLICT_RC=0
run_route "$TMP/route-full-conflict.log" --route full --perspective security-analysis || ROUTE_FULL_CONFLICT_RC=$?
ROUTE_BAD_RC=0
run_route "$TMP/route-bad.log" --route fastest || ROUTE_BAD_RC=$?
if [ "$ROUTE_CONFLICT_RC" -eq 2 ] && grep -q -- '--route fast decides the lanes itself' "$TMP/route-conflict.log" \
  && [ "$ROUTE_FULL_CONFLICT_RC" -eq 2 ] && grep -q -- '--route full decides the lanes itself' "$TMP/route-full-conflict.log" \
  && [ "$ROUTE_BAD_RC" -eq 2 ] && grep -q -- '--route must be fast|full|none' "$TMP/route-bad.log"; then
  ok "--route fast とレーン構成の明示（--cli 等）の併用・未知の経路名は exit 2（黙って片方へ倒さない）"
else
  bad "--route の誤用が exit 2 にならない: conflict=${ROUTE_CONFLICT_RC} bad=${ROUTE_BAD_RC}"
fi
# 拒否は 1 タスクも起動しないので、.review-results/ には前の実行の結果が残る。拒否メッセージがそれと
# 部分再検証の形を告げないと、残った結果を今回の結果として読む（OBS-350 で実測: --route full --cli で rc 2 の直後、
# 前の巡の Warning を読んだ）。観測した形（--route full --cli）と既存の拒否 3 形で、注記が出ることを固定する
#     拒否が前の実行の結果に触れないこと（注記が事実であること）も、目印のファイルが内容ごと残ることで固定する
mkdir -p "$REPO/.review-results/codex-cli"
printf 'previous-run-marker\n' > "$REPO/.review-results/codex-cli/comprehensive-review.md"
ROUTE_FULL_CLI_RC=0
run_route "$TMP/route-full-cli.log" --route full --cli codex-cli --perspective comprehensive-review || ROUTE_FULL_CLI_RC=$?
ROUTE_FAST_DELEGATE_RC=0
run_route "$TMP/route-fast-delegate.log" --route fast --delegate-to-host=grok-cli || ROUTE_FAST_DELEGATE_RC=$?
route_marker="(消えた)"
[ -f "$REPO/.review-results/codex-cli/comprehensive-review.md" ] && route_marker="$(cat "$REPO/.review-results/codex-cli/comprehensive-review.md")"
rm -rf "$REPO/.review-results"
route_note_missing=""
for log in route-full-cli route-conflict route-full-conflict route-fast-delegate; do
  if ! grep -qF 'nothing was run — any files under .review-results/ are from a previous run' "$TMP/$log.log"; then
    route_note_missing="${route_note_missing} ${log}"
  fi
done
# 部分再検証の形はレーン指定を拒否した回だけに出す（委譲の併用を拒否した回はレーンを絞る場面ではない）
for log in route-full-cli route-conflict route-full-conflict; do
  grep -qF -- '--route none --cli <CLI> --perspective <name>' "$TMP/$log.log" || route_note_missing="${route_note_missing} ${log}(部分再検証の形)"
done
if grep -qF -- '--route none --cli <CLI>' "$TMP/route-fast-delegate.log"; then route_note_missing="${route_note_missing} route-fast-delegate(余計な部分再検証の形)"; fi
if [ "$ROUTE_FULL_CLI_RC" -eq 2 ] && [ "$ROUTE_FAST_DELEGATE_RC" -eq 2 ] && [ -z "$route_note_missing" ] \
  && grep -qF -- '--route fast cannot be combined with --delegate-to-host' "$TMP/route-fast-delegate.log" \
  && [ "$route_marker" = "previous-run-marker" ]; then
  ok "--route の拒否は exit 2 のまま「何も実行していない・.review-results/ は前の実行」を告げ、レーン指定の拒否にだけ部分再検証の形を示し、前の結果に触れない"
else
  bad "--route の拒否の注記・前回結果の保持が崩れた: full-cli=${ROUTE_FULL_CLI_RC} fast-delegate=${ROUTE_FAST_DELEGATE_RC} marker=[${route_marker}] 不足:${route_note_missing}"
fi

# archive-options:start
# Standalone archive must exit before even the first CLI/probe/update/round/plan step.
ARCHIVE_COPY="$TMP/archive-plugin"
mkdir -p "$ARCHIVE_COPY"
cp -R "$PLUGIN_ROOT/scripts" "$ARCHIVE_COPY/scripts"
ARCHIVE_EARLY_LOG="$TMP/archive-early-call"
for archive_part in "$ARCHIVE_COPY/scripts/multi-agent.sh" "$ARCHIVE_COPY/scripts/lib/"*.sh; do
  # 変数名を log にしない（gawk では組み込み関数名で、-v の代入が fatal になりスイートが中断する）
  awk -v early_log="$ARCHIVE_EARLY_LOG" '
    { print }
    /^(detect_available_clis|resolve_reviewer_pair|pin_review_evidence_producer|ensure_codex_cli_current|execute_tasks|build_execution_plan)\(\) \{/ { print "  echo forbidden >> \"" early_log "\"; return 99" }
  ' "$archive_part" > "$TMP/archive-part.tmp"
  cp "$TMP/archive-part.tmp" "$archive_part"
done
for archive_route in full fast; do
  archive_out="$REPO/.archive-${archive_route}"
  archive_rc=0
  (
    cd "$REPO"
    run_isolated PATH='/usr/bin:/bin:/usr/sbin:/sbin' bash "$ARCHIVE_COPY/scripts/multi-review.sh" \
      --route "$archive_route" --archive-only --base develop --output-dir "$archive_out"
  ) > "$TMP/archive-$archive_route.log" 2>&1 || archive_rc=$?
  if [[ "$archive_rc" == 0 && ! -f "$ARCHIVE_EARLY_LOG" && -d "$archive_out" && ! -f "$archive_out/integrated-report.md" \
    && ! -d "$archive_out/.multi-agent-run.lock" && -f "$archive_out/.multi-agent-output-owner" ]] \
    && ! find "$archive_out" -mindepth 1 ! -name .multi-agent-output-owner -print | grep . >/dev/null; then
    ok "archive-only $archive_route is CLI-free and produces no review/plan/cache/round artifacts on empty output"
  else bad "archive-only $archive_route entered review or failed: rc=$archive_rc"; fi
done
archive_conflicts=0
for archive_option in --fresh --resume --dry-run --staged --evidence --list-perspectives --print-reviewers --parallel --sequential; do
  archive_rc=0
  ( cd "$REPO"; run_isolated bash "$MULTI_AGENT" --task review --base develop --archive-only "$archive_option" --output-dir "$REPO/.archive-conflict" ) > "$TMP/archive-conflict.log" 2>&1 || archive_rc=$?
  [[ "$archive_rc" == 2 && ! -e "$REPO/.archive-conflict" ]] && ok "archive-only rejects $archive_option before mutation" || bad "archive-only conflict passed: $archive_option rc=$archive_rc"
  archive_conflicts=$((archive_conflicts + 1))
done
for archive_option in --mode --cli --perspective --exclude-cli --exclude-perspective --description --strategy --timeout --require-prior-review --continue-review --set-reviewers; do
  archive_rc=0
  ( cd "$REPO"; run_isolated bash "$MULTI_AGENT" --task review --base develop --archive-only "$archive_option" unused --output-dir "$REPO/.archive-conflict" ) > "$TMP/archive-conflict.log" 2>&1 || archive_rc=$?
  [[ "$archive_rc" == 2 && ! -e "$REPO/.archive-conflict" ]] && ok "archive-only rejects lane/evidence operation $archive_option" || bad "archive-only conflict passed: $archive_option rc=$archive_rc"
  archive_conflicts=$((archive_conflicts + 1))
done
archive_rc=0
( cd "$REPO"; run_isolated bash "$MULTI_AGENT" --task review --base develop --archive-only --set-reviewers '' --output-dir "$REPO/.archive-conflict" ) > "$TMP/archive-empty-set.log" 2>&1 || archive_rc=$?
[[ "$archive_rc" == 2 && ! -e "$REPO/.archive-conflict" ]] && ok 'archive-only rejects an empty set-reviewers operation too' || bad 'archive-only ignored the empty set-reviewers flag'
[[ "$archive_conflicts" == 20 ]] && ok 'archive-only conflict collection is nonempty and complete' || bad 'archive-only conflict collection changed/empty'
for archive_value in '' refs/remotes/origin/old 'bad branch' 'feature/../old' detached:abc; do
  archive_rc=0
  ( cd "$REPO"; run_isolated bash "$MULTI_AGENT" --task review --base develop "--archive-only=$archive_value" --output-dir "$REPO/.archive-conflict" ) > "$TMP/archive-value.log" 2>&1 || archive_rc=$?
  [[ "$archive_rc" == 2 && ! -e "$REPO/.archive-conflict" ]] && ok "archive-only rejects invalid branch [$archive_value]" || bad "archive-only branch accepted: [$archive_value] rc=$archive_rc"
done
# archive-options:end

echo ""
echo "== headless security plan and recovery preservation (headless-security) =="
if python3 "$SCRIPT_DIR/headless-security.py" "$PLUGIN_ROOT" >"$TMP/headless-security.log" 2>&1 \
  && awk '$0 == "headless-security contract verified" { n++ } END { exit !(n == 1) }' "$TMP/headless-security.log"; then
  ok 'headless security and displayed recovery commands satisfy the contract'
else
  bad 'headless security or recovery preservation failed'
  tail -40 "$TMP/headless-security.log" >&2
fi

echo ""
echo "== positional PR number =="
# スキルが渡す PR 番号の位置引数を、Unknown option ではなく base 解決として受ける。
# gh はスタブ。非数字の余り引数は従来どおり Unknown option。
GH_BIN="$TMP/gh-bin"
mkdir -p "$GH_BIN"
cat > "$GH_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${GH_PR_STUB_LOG:?}"
if [ "${GH_PR_STUB_RC:-0}" -ne 0 ]; then
  printf '%s\n' "${GH_PR_STUB_ERR:-stub gh failed}" >&2
  exit "${GH_PR_STUB_RC}"
fi
printf '%s\n' "${GH_PR_STUB_BASE:-develop}"
EOF
chmod +x "$GH_BIN/gh"
# gh の実体があるディレクトリだけを PATH から外す（同じディレクトリの他コマンドは残すため、
# 不在検査は PATH のコピーに gh という名前の実行ファイルが無い状態を作る）。
NO_GH_PATH=""
gh_path_rest="${PATH}"
while [ -n "$gh_path_rest" ]; do
  case "$gh_path_rest" in
    *:*) gh_dir="${gh_path_rest%%:*}"; gh_path_rest="${gh_path_rest#*:}" ;;
    *) gh_dir="$gh_path_rest"; gh_path_rest="" ;;
  esac
  if [ -n "$gh_dir" ] && [ ! -x "$gh_dir/gh" ]; then
    NO_GH_PATH="${NO_GH_PATH:+$NO_GH_PATH:}$gh_dir"
  elif [ -n "$gh_dir" ] && [ -x "$gh_dir/gh" ]; then
    mkdir -p "$TMP/no-gh-bin"
    # ディレクトリごと落とすと隣の yq 等も消える。gh 以外をリンクして残す。
    for gh_tool in "$gh_dir"/*; do
      [ -e "$gh_tool" ] || continue
      [ "$(basename "$gh_tool")" = gh ] && continue
      ln -s "$gh_tool" "$TMP/no-gh-bin/$(basename "$gh_tool")" 2>/dev/null || true
    done
    NO_GH_PATH="${NO_GH_PATH:+$NO_GH_PATH:}$TMP/no-gh-bin"
  fi
done
unset gh_path_rest gh_dir gh_tool
run_pr() { # $1 log, $2 gh log, $3 stub base, $4 stub rc, $5.. multi-review args
  local output="$1" ghlog="$2" ghbase="$3" ghrc="$4"
  shift 4
  : >"$ghlog"
  (
    cd "$REPO"
    run_isolated \
      -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
      -u FF_DEV_TOOLKIT_SKILL_FILE -u FF_DEV_TOOLKIT_PROJECT_ROOT \
      -u MULTI_AGENT_BASE_BRANCH \
      PATH="$GH_BIN:$STUB:$PATH" \
      FF_REVIEW_ROUND_LIMIT=0 \
      GH_PR_STUB_LOG="$ghlog" \
      GH_PR_STUB_BASE="$ghbase" \
      GH_PR_STUB_RC="$ghrc" \
      GH_PR_STUB_ERR="stub gh failed" \
      bash "$MULTI_REVIEW" "$@"
  ) >"$output" 2>&1
}
PR_LOG="$TMP/pr-number.log"
PR_GH="$TMP/pr-number-gh.log"
# 期待文字列の番号は変数で組む。追加行に bare な番号短縮形を書かない（公開同期の参照検査）。
pr_full=7127
pr_cross=7098
pr_fast=7088
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run --route full --delegate-to-host "$pr_full" || pr_rc=$?
if [ "$pr_rc" -eq 0 ] && grep -Fq "Base branch: origin/develop (PR #${pr_full})" "$PR_LOG" \
  && grep -Fq "pr view ${pr_full}" "$PR_GH" && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "route full --delegate-to-host の PR 番号は Unknown option で止まらず origin/develop の PR base になる"
else
  bad "route full --delegate-to-host の PR 番号が base にならない rc=${pr_rc}"
  cat "$PR_LOG" >&2
  echo "--- gh log ---" >&2
  cat "$PR_GH" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run --mode cross-model --cli codex-cli --perspective comprehensive-review "$pr_cross" || pr_rc=$?
if [ "$pr_rc" -eq 0 ] && grep -Fq "Base branch: origin/develop (PR #${pr_cross})" "$PR_LOG" \
  && grep -Fq "pr view ${pr_cross}" "$PR_GH" && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "cross-model の PR 番号は Unknown option で止まらず origin/develop の PR base になる"
else
  bad "cross-model の PR 番号が base にならない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run --route fast --base origin/develop "$pr_fast" || pr_rc=$?
if [ "$pr_rc" -eq 0 ] && grep -Fq 'Base branch: origin/develop (--base flag)' "$PR_LOG" \
  && grep -Fq "pr view ${pr_fast}" "$PR_GH" && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "--base と一致する PR 番号は Unknown option で止まらず、base の出所は --base flag のまま"
else
  bad "--base と PR 番号の併用が期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run "" || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq 'Unknown option:' "$PR_LOG" && ! grep -q 'pr view' "$PR_GH"; then
  ok "空の位置引数は Unknown option のまま（gh は呼ばない）"
else
  bad "空の位置引数が Unknown option にならない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run --route full --delegate-to-host not-a-pr || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq 'Unknown option: not-a-pr' "$PR_LOG" && ! grep -q 'pr view' "$PR_GH"; then
  ok "非数字の余り引数は Unknown option のまま（gh は呼ばない）"
else
  bad "非数字の余り引数が Unknown option にならない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run --bogus || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq 'Unknown option: --bogus' "$PR_LOG"; then
  ok "未知のオプションは Unknown option のまま"
else
  bad "未知のオプションが Unknown option にならない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run "$pr_full" "$pr_fast" || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq 'multiple PR numbers are not supported' "$PR_LOG" \
  && ! grep -q 'Unknown option' "$PR_LOG" && ! grep -q 'pr view' "$PR_GH"; then
  ok "PR 番号が 2 つあるときは名前付きエラー（Unknown option でも gh 呼び出しでもない）"
else
  bad "PR 番号 2 つの扱いが期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 1 --dry-run "$pr_full" || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq "gh pr view failed for PR #${pr_full}" "$PR_LOG" \
  && grep -Fq 'stub gh failed' "$PR_LOG" && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "gh の失敗は名前付きエラーで、stderr を出し、Unknown option ではない"
else
  bad "gh 失敗の扱いが期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run 0 || pr_rc=$?
pr0_ok=0
if [ "$pr_rc" -eq 1 ] && grep -Fq 'invalid PR number: 0' "$PR_LOG" \
  && ! grep -q 'Unknown option' "$PR_LOG" && ! grep -q 'pr view' "$PR_GH"; then
  pr0_ok=1
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run 0123 || pr_rc=$?
if [ "$pr0_ok" -eq 1 ] && [ "$pr_rc" -eq 1 ] && grep -Fq 'invalid PR number: 0123' "$PR_LOG" \
  && ! grep -q 'Unknown option' "$PR_LOG" && ! grep -q 'pr view' "$PR_GH"; then
  ok "0 と先頭 0 の番号は名前付きエラーで、gh を呼ばない"
else
  bad "0 と先頭 0 の扱いが期待どおりでない rc=${pr_rc} zero_ok=${pr0_ok}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run --base origin/main "$pr_full" || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq "does not match PR #${pr_full} base origin/develop" "$PR_LOG" \
  && grep -Fq "pr view ${pr_full}" "$PR_GH" && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "--base と PR の base が違うときは両方の名前を出して止まる"
else
  bad "--base と PR の base 不一致が期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" "   " 0 --dry-run "$pr_full" || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq "empty baseRefName for PR #${pr_full}" "$PR_LOG" \
  && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "空白だけの baseRefName は名前付きエラー"
else
  bad "空の baseRefName の扱いが期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" 'bad..name' 0 --dry-run "$pr_full" || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq "invalid baseRefName for PR #${pr_full}" "$PR_LOG" \
  && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "不正な baseRefName は名前付きエラー"
else
  bad "不正な baseRefName の扱いが期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_branch=release
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" "origin/${pr_branch}" 0 --dry-run "$pr_full" || pr_rc=$?
if [ "$pr_rc" -eq 0 ] && grep -Fq "Base branch: origin/origin/${pr_branch} (PR #${pr_full})" "$PR_LOG" \
  && ! grep -q 'origin/origin/origin/' "$PR_LOG"; then
  ok "origin/ で始まるブランチ名にも origin/ を 1 つだけ足す"
else
  bad "origin/ で始まる baseRefName の正規化が期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
: >"$PR_GH"
(
  cd "$REPO"
  run_isolated \
    -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
    -u FF_DEV_TOOLKIT_SKILL_FILE -u FF_DEV_TOOLKIT_PROJECT_ROOT \
    PATH="$GH_BIN:$STUB:$PATH" \
    FF_REVIEW_ROUND_LIMIT=0 \
    GH_PR_STUB_LOG="$PR_GH" \
    GH_PR_STUB_BASE=develop \
    GH_PR_STUB_RC=0 \
    GH_PR_STUB_ERR="stub gh failed" \
    MULTI_AGENT_BASE_BRANCH=origin/develop \
    bash "$MULTI_REVIEW" --dry-run "$pr_full"
) >"$PR_LOG" 2>&1 || pr_rc=$?
if [ "$pr_rc" -eq 0 ] && grep -Fq 'Base branch: origin/develop (MULTI_AGENT_BASE_BRANCH env)' "$PR_LOG" \
  && grep -Fq "pr view ${pr_full}" "$PR_GH"; then
  ok "環境変数の base と PR の base が一致するときは出所を env のままにする"
else
  bad "環境変数 base の一致が期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
: >"$PR_GH"
(
  cd "$REPO"
  run_isolated \
    -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
    -u FF_DEV_TOOLKIT_SKILL_FILE -u FF_DEV_TOOLKIT_PROJECT_ROOT \
    PATH="$GH_BIN:$STUB:$PATH" \
    FF_REVIEW_ROUND_LIMIT=0 \
    GH_PR_STUB_LOG="$PR_GH" \
    GH_PR_STUB_BASE=develop \
    GH_PR_STUB_RC=0 \
    GH_PR_STUB_ERR="stub gh failed" \
    MULTI_AGENT_BASE_BRANCH=origin/main \
    bash "$MULTI_REVIEW" --dry-run "$pr_full"
) >"$PR_LOG" 2>&1 || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq "base origin/main (MULTI_AGENT_BASE_BRANCH env) does not match PR #${pr_full} base origin/develop" "$PR_LOG"; then
  ok "環境変数の base と PR の base が違うときは出所を名指しして止まる"
else
  bad "環境変数 base の不一致が期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
run_pr "$PR_LOG" "$PR_GH" develop 0 --dry-run --staged "$pr_full" || pr_rc=$?
if [ "$pr_rc" -eq 2 ] && grep -Fq 'mutually exclusive' "$PR_LOG" \
  && grep -Fq "pr view ${pr_full}" "$PR_GH" && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "--staged と PR 番号は、番号を明示 base にしたあと既存の排他エラーになる"
else
  bad "--staged と PR 番号の扱いが期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi
pr_rc=0
(
  cd "$REPO"
  run_isolated \
    -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
    -u FF_DEV_TOOLKIT_SKILL_FILE -u FF_DEV_TOOLKIT_PROJECT_ROOT \
    -u MULTI_AGENT_BASE_BRANCH \
    PATH="$STUB:$NO_GH_PATH" \
    FF_REVIEW_ROUND_LIMIT=0 \
    bash "$MULTI_REVIEW" --dry-run "$pr_full"
) >"$PR_LOG" 2>&1 || pr_rc=$?
if [ "$pr_rc" -eq 1 ] && grep -Fq 'gh is not on PATH' "$PR_LOG" && ! grep -q 'Unknown option' "$PR_LOG"; then
  ok "gh が無いときは --base の案内付きの名前付きエラー（Unknown option ではない）"
else
  bad "gh 不在の扱いが期待どおりでない rc=${pr_rc}"
  cat "$PR_LOG" >&2
fi

# continue-review-cases:start
CR_CLEAN_REPO="$TMP/continue-review-clean-repo"
mkdir -p "$CR_CLEAN_REPO"
ff_git_fixture_init "$CR_CLEAN_REPO" "multi-agent-plan-test" "test@example.com"
git -C "$CR_CLEAN_REPO" config commit.gpgsign false
git -C "$CR_CLEAN_REPO" switch -q -c develop
printf '%s\n' base > "$CR_CLEAN_REPO/app.txt"
git -C "$CR_CLEAN_REPO" add app.txt
git -C "$CR_CLEAN_REPO" commit -qm "init"
git -C "$CR_CLEAN_REPO" switch -q -c feature/cr-test
printf '%s\n' changed > "$CR_CLEAN_REPO/app.txt"
git -C "$CR_CLEAN_REPO" add app.txt
git -C "$CR_CLEAN_REPO" commit -qm "change"

CONTINUE_REVIEW_CASES_FILE="$SCRIPT_DIR/continue-review-cases.sh"
[[ ! -L "$CONTINUE_REVIEW_CASES_FILE" && -f "$CONTINUE_REVIEW_CASES_FILE" && -r "$CONTINUE_REVIEW_CASES_FILE" && -s "$CONTINUE_REVIEW_CASES_FILE" ]] \
  || { echo '✗ continue-review cases missing/unreadable/empty' >&2; exit 1; }
# shellcheck source=continue-review-cases.sh
. "$CONTINUE_REVIEW_CASES_FILE"
[[ "$(type -t run_continue_review_cases)" == function ]] \
  || { echo '✗ continue-review case function missing' >&2; exit 1; }
CONTINUE_REVIEW_BEFORE=$((PASS + FAIL))
run_continue_review_cases
[[ $((PASS + FAIL - CONTINUE_REVIEW_BEFORE)) -ge 30 ]] \
  || { echo '✗ continue-review assertion collection empty/incomplete' >&2; exit 1; }
# continue-review-cases:end

echo ""
if [[ "$FAIL" -gt 0 ]]; then
  echo "✗ multi-agent-plan verify: $FAIL 件失敗（$PASS 件成功）" >&2
  FF_REACHED_END=1
  exit 1
fi
FF_REACHED_END=1
echo "✓ multi-agent-plan verify: 全 $PASS 件 pass"
