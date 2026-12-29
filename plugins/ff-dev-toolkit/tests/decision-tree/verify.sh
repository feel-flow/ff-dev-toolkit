#!/usr/bin/env bash
# 空振り検出: kv() の入力読み切りと先頭 1 件抽出（Issue `#3203`、対照 177/0）。kv() の awk を一致で exit する形へ戻す変異および !done ガードを外す変異の双方で 1MiB 超（70,000 行 + 重複キー、約 1.20MiB）針が赤（いずれも 176/1、rc=1）、exit 変異でパディングを 10 行（<64KiB）へ縮めた対照は緑のまま（177/0、rc=0）でパイプ容量超が針の成立条件（2026-12-07 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
#
# 決定木 v0（scripts/decision-tree/tree.tsv + route.sh、hooks/decision-tree.sh、
# scripts/effort-report.sh --unreached-leaves）の到達性と契約検査。
#
# 固定するもの:
#   A. 静的検査（実 tree）: route.sh --check が緑（各ノードに問い + 閉じた答え + none、葉は実在する
#      skills/<名>/SKILL.md / hooks/<名>.sh / doc、深さ ≤ 4、葉 ≤ 65、木に載っていないスキル・hook
#      無し）。葉の内訳がスキル実体・hooks.json の登録と一致する。hooks.json の UserPromptSubmit /
#      Stop へ配線され、既存の retrospective hook が外れていない
#   B. 検出力（合成 plugin root への変異注入）: 実在しない葉 / 到達不能ノード / 木に載っていない
#      スキル・hook / 未登録の hook（command 欄の無い登録を含む）/ 深さ 5 / none の欠落 / 葉 66 / doc の見出しの降格・不在 / criteria fixture
#      の option 不一致 / 循環 / 書式違反 / security-glob の欠落・空、のそれぞれで --check が赤になる
#   C. 空振り: 木データの不在・空・コメントだけ・区切りの書式変更・母集団（skills / hooks.json）が
#      空、のいずれも緑へ倒さない
#   D. ルータの規則（FF_JEV_MODE=off / 未設定）: docs のみ → fast、10 行以下 → fast、契約 path →
#      full、実装 → full、0 件 → none。未設定と off の出力がバイト同一で、どちらも jev-decide.sh
#      を呼ばない。判定不能（--lines 非整数・読めない一覧・木の不在・未知の FF_JEV_MODE）は
#      DT_ROUTE=none を出して exit 2。契約 path（docs-template / CLAUDE.md / AGENTS.md / skills 配下の
#      references / tree.tsv / Jev fixture / HOST-PARITY）は 1 行でも full。差分モードは git fixture で
#      fast / full に加え、untracked の行数加算・バイナリ差分の行数 `-`・共通祖先なしの exit 2 を実測
#      セキュリティ分類は媒体の拡張子、RBAC の語境界、認証コードと明示 glob の検出を確かめる。
#      --route-only は経路と理由を変えずに untracked を数え終え（合計が上限を超えたとき・バイナリがあったとき）、
#      既定と Jev の回の行数は変えない。--scratch は index の写しを読み、本物とサブモジュールの index を書き直さず、
#      日時だけの違い・同時刻の編集・index の無い作業ツリーでも既定と同じ答えになる。写せない回は判定不能
#   E. FF_JEV_MODE=on: 偽 jev-decide.sh で exit 0（採用）/ 10（閾値未満 → none）/ 11（失敗 → none）/
#      12（名簿外 → 規則）/ 2（入力不正 → exit 2）と、state に変更ファイル一覧と Issue 本文が載り
#      criteria が root.json であることを固定。実物の jev-decide.sh は FF_JEV_ENABLED 無しで
#      通信せず none（jev-fallback:disabled）へ落ち、名簿に無ければ規則へ落ちる
#   F. hook: UserPromptSubmit は stdout 無出力で根の答えをセッション記録へ置き、Stop は到達した葉
#      （根の答え・transcript の Skill 起動のうち葉に当たるもの・自身）を Issue 番号と repo
#      （git-common-dir）付きで leaves.tsv（8 列）へ追記し、同じ葉は 1 セッション 1 行。Skill 起動は
#      Skill ツールの tool_use とスラッシュコマンドの 2 形だけを採り、本文の文字列では採らない。
#      痕跡の無い transcript・記録先が書けない・repo を引けない・session_id が不正・無効化 env・
#      対象外イベントは止めずに無出力（fail-soft は stderr の (unmeasured) で区別）。
#      ASDD ゲートの早期終了経路でも stdin を読み切る。ルータが終わらない回は hooks.json の timeout より
#      短い上限で子の git ごと止めて (unmeasured) を残し、hook が先に止められた回も後に何も残さない。同じセッションの
#      hook が重なった回と、記録の置き場がリポジトリの中にある回も、正しい経路を記録する
#   G. 読み手（effort-report.sh --unreached-leaves）: 記録が無い・読めない・repo を引けないは
#      (unmeasured)、供給源が未配線の葉（decision-tree 以外の hook と doc）は (unavailable)、repo 列が
#      --repo-dir と一致する行だけを採り、期間内に到達した葉は列挙から外れ、期間外の記録は数えず、
#      読めない行は件数で出す。--metrics-dir は env と同じ置き場を指し、--issue-metrics とは排他
#   H. 根の答えを読む側（scripts/review-route.sh = multi-review のレーン構成）: fast → 親の直読 +
#      Codex 1 レーン / full → 5 レーン / none → ホスト判定、完了報告の 1 行は DT_REASON の写像
#      （例「経路: fast（根拠: docs のみ / 12 行）」）。根の DT_* 行をバイト同一で通し（判定を
#      再実装しない）、根が判定不能（exit 2）の回・根（ルータ）が無い配置でも none を出して exit 2 を返す
#   J. here-document の一時ファイルを作れない環境でも、変更ファイル一覧を読み切って経路と
#      セキュリティ分類を決める。非コメント行の `<<` 禁止は常に検査する。bwrap で読み取り専用の
#      一時領域を作れた環境では、修正前は経路が判定不能で `--check` は行を受け取らないまま成功し、
#      修正後は通常環境と同じ答えになる
#
# 変異検出: 実測は本 suite の B 節がそのまま持つ（合成 root への注入で毎回測る。B1〜B14 の 14 変異）。
# 空振り検出: 木データを空ファイルにすると (C2) が赤になる（--check は exit 2 を返し、suite は「rc 2 でない」を赤にする。2026-09-23 実測）。
# 空振り検出: 木データの区切りをタブから `,` へ変えると (C4) が赤になる（正規化が BAD 行を出し --check が exit 1。2026-09-23 実測）。
# 空振り検出: 合成 root の skills/ を空にすると (C5) が「母集団が空」で赤になる（2026-09-23 実測）。
# 空振り検出: 記録 leaves.tsv が無い置き場を読み手に渡すと (G1 / G2) が (unmeasured) を要求して赤になる（0 件の到達へ倒さない。2026-09-23 実測）。
# 空振り検出: route.sh の dt_begin_lines から set -f を外すと (D28) が赤になる（glob が展開されて件数照合が rc 2 の none。2026-10-28 実測）。
# 空振り検出: route.sh の非コメント行へ here-string を 1 行足すと (J0) が赤になる（2026-10-28 実測）。sandbox を起動できたのに
#   here-document が成功する環境は (J-probe) が赤になる。
# 空振り検出: tree.tsv の contract-path から hook の .sh を外すと D5h / D5i が赤になる（2026-11-05 実測）。root.json の criteria から同じ語を外すと D5p が赤になる。
# 空振り検出: 修正前の分類に回帰すると D31〜D34・D36 が赤になる。媒体に加え、拡張子が .ts の paperback と混在差分の根拠も照合する（2026-11-28 実測）。
# 空振り検出: Git の表示用引用符を付けたまま判定すると D37 / D38 が赤になる（2026-11-29 実測）。
# 空振り検出: Git の内側のエスケープを復号せず、直接指定で改行を分割すると D39 / D40 / D42 が赤になる（2026-11-29 実測）。
# 空振り検出: 改行を含む実パスを表示用の引用付きで経路判定へ渡すと、契約パスと docs-only の判定が外れる（D45〜D47、2026-11-29 実測）。
#
# 空振り検出: 時間の上限（Issue `#3344`。2026-12-23 に Linux で実測、対照 206/0、29 変異すべて赤）。上限なしでルータを
#   呼ぶ / ルータだけを止めると F17・F18、監督役を hook と同じグループに置くと F18、見張りを止めない / その sleep を
#   残すと F19、上限を hooks.json の timeout と同じにすると F20、残り時間が無くても起動すると F21、経過時間を
#   差し引かない / 単位を取り違えると F17a が赤になる。作業用の置き場を消さないと F17〜F19、セッションで共有すると
#   F22、権限を絞らないと F22a、記録の置き場の中に作ると F23 が赤になる。
#   --route-only で数え終えない / 途中の行数を出すと D51、バイナリを 0 行と数えると D53、追跡済みを数えないと D54、
#   Jev の回も数え終えると D52、既定の回も数え終えると D50 が赤になる。
#   写しを git に渡さないと D55、写しの代わりに diff.autoRefreshIndex=false を使うと D56、写しの日時を保たないと D57、
#   GIT_OPTIONAL_LOCKS を外すと D58、写せない回も本物の index で続けると D59、index の無い作業ツリーを判定不能に
#   すると D60 が赤になる。
# 空振り検出: F22 のやり直し（Issue `#3371`。2026-12-24 に macOS / bash 3.2.57 で F22 の塊だけを回して実測、対照 6/0、9 変異すべて赤）。hook の時間切れの文言を変えると F22b（上限で止めた側）/ F22c（残り時間が足りない側）、空の記録を記録なしと数えると F22e が赤になる。
#   やり直しを外すと F22b・F22c、時間切れ以外もやり直すと F22d、時間切れを合格に数えると F22b・F22c、4 回まで増やすと F22c、
#   記録の破損を見ずに時間切れと数えると F22e が赤になる。写しの置き場をセッションで共有した hook は、やり直しを入れた後も F22 が赤のまま。
#   待たせた側を決まった 1.5 秒で起こす形へ戻すと、先に走る側を 2 秒遅らせた回（HOOK_INPUT_DELAY=2）に F22 が赤になる。
#   やり直しの回も実物の hook で回す形へ戻すと、実物の上限を 250〜450 ミリ秒に縮めた回に F22 が 3 回とも時間切れで赤になる。
# 空振り検出: F22d の判定（Issue `#3446`。2026-12-29 に Linux / bash 5.2.37 で F22 の塊だけを回して実測、対照 9/0、12 変異すべて赤）。壊れた回もやり直すと F22d・F22f、並びの判定を「1 回目から壊れる」だけに戻すと F22f が赤になる。
#   3 回とも時間切れの並びや、bad で終わる並びをすべて受けると F22g、4 回まで増やすと F22c・F22g、時間切れの回をやり直さないと
#   F22b・F22c・F22f・F22g、記録が壊れたかを見ない・待たせた側の記録だけを見ると F22h が赤になる。針が外れる入力では、写しの置き場の
#   名前が変わって共有の複製が元のままだと F22d・F22f、上限の変数名が変わって縮めた複製が元のままだと F22c・F22f・F22g、
#   共有の複製の上限だけを縮めないと F22f・F22g、残り時間なしの文言が変わると F22c・F22f・F22g が赤になる。
#
# J の sandbox 再現（2026-10-28、bash 5.2.37 で実測）:
#   書き込み不可の TMPDIR だけでは here-document は落ちない。bash は TMPDIR が書けないと
#   /tmp、/var/tmp、/usr/tmp、cwd の順へ落ち、bash 5.1 以降は小さい文書をパイプで渡す。
#   BASH_COMPAT=50 にすると小さい文書でも一時ファイル（sh-thd.*）を作る。/tmp と /var/tmp と
#   cwd を読み取り専用にした bwrap の中で、失敗文言は
#   `cannot create temp file for here-document` になる。unshare の user namespace は
#   tmpfs の uid が合わず使わない。この検査は手元の route.sh を bwrap の読み取り専用
#   マウントで走らせるだけで、本番の Codex sandbox や本番プロセスには触れない。
#   J4 の git fixture は bwrap の tmpfs が /tmp を覆うので、リポジトリの親に実行ごとの一意名
#   （ff-dt-2417-fixture.XXXXXX）で作り、終了時にその実体だけを消す。作れない環境も sandbox 検査だけ ○ skip。
#   bwrap が無い、または起動に失敗して上記の失敗文言が出ない環境は sandbox 検査だけ ○ skip。
#   sandbox は起動できたのに here-document が成功する環境は空振りなので赤にする。
#
# 依存: bash 3.2+、jq、git、awk、mktemp。jq / git / 一時領域が無ければ suite 全体を `○ skip`。
# run-all-required: no — jq / git / 一時領域の無い環境の skip を許容する（静的検査は route.sh --check
# が単体でも回せ、hook の契約は同型の hook suite と同じ判断で名簿へ載せない）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
ROUTER="$PLUGIN_ROOT/scripts/decision-tree/route.sh"
TREE="$PLUGIN_ROOT/scripts/decision-tree/tree.tsv"
HOOK="$PLUGIN_ROOT/hooks/decision-tree.sh"
HOOKS_JSON="$PLUGIN_ROOT/hooks/hooks.json"
REPORT="$PLUGIN_ROOT/scripts/effort-report.sh"
QFILE="$PLUGIN_ROOT/scripts/jev/questions/root.json"
PRINCIPLES="$PLUGIN_ROOT/docs-template/05-operations/deployment/workflow-principles.md"
# L4 宣言（ADR-087）をホストから引き継がない: 素の FF_DEV_TOOLKIT_SKIP と、FF_DEV_TOOLKIT_SKIP_ で始まる
# 撤去した旧名（残っていると記録は止まる。`#2735`）を全部落とす（旧名のケースは tests/l4-declarations が持つ）
unset FF_DEV_TOOLKIT_SKIP
for _l4_v in "${!FF_DEV_TOOLKIT_SKIP_@}"; do unset "$_l4_v"; done
# shellcheck source=../lib/asdd-gate-drain.sh
. "$SCRIPT_DIR/../lib/asdd-gate-drain.sh"
# shellcheck source=../lib/crlf-jq-shim.sh
. "$SCRIPT_DIR/../lib/crlf-jq-shim.sh"
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"

for f in "$ROUTER" "$TREE" "$HOOK" "$HOOKS_JSON" "$REPORT" "$QFILE" "$PRINCIPLES"; do
  [ -f "$f" ] || { echo "✗ 実体がありません: $f" >&2; exit 1; }
done
if ! command -v jq >/dev/null 2>&1; then
  echo "○ skip: jq が見つからないためスキップ（decision-tree は未検査のままです）"
  exit 0
fi
if ! command -v git >/dev/null 2>&1; then
  echo "○ skip: git が見つからないためスキップ（decision-tree は未検査のままです）"
  exit 0
fi
if _ff_mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-decision-tree.XXXXXX" 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TEST_TMP="$_ff_mktemp_out"
else
  echo "○ skip: 一時ディレクトリを作成できないため decision-tree を実行できません（検査は 1 件も実行されていません）"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  exit 0
fi
REACHED_END=0
cleanup() {
  local rc=$?
  chmod -R u+rwx "$TEST_TMP" 2>/dev/null || true
  rm -rf "$TEST_TMP"
  if [ -n "${DT2417_FIX_MOUNT:-}" ]; then
    chmod -R u+rwx "$DT2417_FIX_MOUNT" 2>/dev/null || true
    rm -rf "$DT2417_FIX_MOUNT"
  fi
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ decision-tree: 最後まで到達しませんでした" >&2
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

OUT=""
ERR=""
RC=0
# ルータ起動。Jev 系の env をすべて外し（実網へ出さない）、引数の NAME=VALUE を足す。
run_router() { # [NAME=VALUE ...] -- <route.sh の引数...>
  local envs=()
  while [ $# -gt 0 ]; do
    case "$1" in --) shift; break ;; esac
    envs+=("$1"); shift
  done
  RC=0
  if [ ${#envs[@]} -gt 0 ]; then
    OUT="$(env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED -u TYPESAFE_API_KEY -u TYPESAFE_API_KEY_FILE -u WORKFLOW_TIER_BASE "${envs[@]}" bash "$ROUTER" "$@" 2>"$TEST_TMP/router.err")" || RC=$?
  else
    OUT="$(env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED -u TYPESAFE_API_KEY -u TYPESAFE_API_KEY_FILE -u WORKFLOW_TIER_BASE bash "$ROUTER" "$@" 2>"$TEST_TMP/router.err")" || RC=$?
  fi
  ERR="$(cat "$TEST_TMP/router.err" 2>/dev/null || true)"
}
# 一致の後も入力を読み切る。bash の printf は行ごとに write するため、一致で exit すると
# 書き手が SIGPIPE (141) になり、pipefail + set -e 下で suite ごと途中終了する（Issue `#3203`）
kv() { printf '%s\n' "$OUT" | awk -F= -v k="$1" '!done && $1 == k { sub(/^[^=]*=/, ""); print; done = 1 }'; }
# 一致の後に重複キーとパイプの既定容量（通常 64KiB、ARM64 64KiB ページ Linux で 1MiB）を超える行を続け、早期 exit での SIGPIPE と !done 欠落での 2 件目混入の両方を確かめる
OUT="$(printf '%s\n' 'KV_PROBE=first' 'KV_PROBE=second'; awk 'BEGIN { for (i = 0; i < 70000; i++) print "KV_PAD=0123456789" }')"
if _dt_kv_probe="$(kv KV_PROBE)" && [ "$_dt_kv_probe" = "first" ]; then
  ok "kv: 一致の後も入力を読み切り先頭 1 件のみ抽出し、書き手を SIGPIPE で止めない（1MiB 超）"
else
  bad "kv: SIGPIPE で止まるか先頭 1 件抽出に失敗（値=${_dt_kv_probe:-空}）"
fi
OUT=""
assert_route() { # <label> <route> <reason-prefix> <source>
  local label="$1" route="$2" reason="$3" source="$4" got_reason
  got_reason="$(kv DT_REASON)"
  if [ "$RC" -eq 0 ] && [ "$(kv DT_ROUTE)" = "$route" ] && [ "$(kv DT_SOURCE)" = "$source" ] \
    && case "$got_reason" in "$reason"*) true ;; *) false ;; esac; then
    ok "$label"
  else
    bad "$label: rc=$RC route=[$(kv DT_ROUTE)] reason=[$got_reason] source=[$(kv DT_SOURCE)]"
  fi
}
run_check() { # <tree> <plugin-root>
  RC=0
  OUT="$(bash "$ROUTER" --check --tree "$1" --plugin-root "$2" 2>"$TEST_TMP/check.err")" || RC=$?
  ERR="$(cat "$TEST_TMP/check.err" 2>/dev/null || true)"
}
assert_check_red() { # <label> <診断の部分文字列>
  if [ "$RC" -eq 1 ] && [ "${ERR#*"$2"}" != "$ERR" ]; then ok "$1"; else bad "$1: rc=$RC err=[$ERR]"; fi
}

# ============================================================================
echo "decision-tree A: 実 tree の静的検査"
run_check "$TREE" "$PLUGIN_ROOT"
if [ "$RC" -eq 0 ] && [ "${OUT#*"route --check:"}" != "$OUT" ]; then
  ok "A1 route.sh --check が緑（${OUT#✓ route --check: }）"
else
  bad "A1 route.sh --check が緑でない: rc=$RC out=[$OUT] err=[$ERR]"
fi
# A1b: awk の実装差で葉の件数が変わらない。mawk は `a[k] = (k in a) ? … : …` の左辺を右辺より
# 先に作るため、答えの列の先頭に空の答えが入り、空の行き先を葉に数えていた（Issue `#2120`）。
# 手元にある awk 実装（mawk / gawk / original-awk）ごとに awk を差し替えて同じ要約を求める。
_awk_impls=""
for _impl in mawk gawk original-awk; do
  command -v "$_impl" >/dev/null 2>&1 && _awk_impls="$_awk_impls $_impl"
done
if [ -n "$_awk_impls" ]; then
  _awk_ref="${OUT#✓ route --check: }"
  _awk_bad=""
  for _impl in $_awk_impls; do
    mkdir -p "$TEST_TMP/awk-$_impl"
    ln -sf "$(command -v "$_impl")" "$TEST_TMP/awk-$_impl/awk"
    _awk_out="$(PATH="$TEST_TMP/awk-$_impl:$PATH" bash "$ROUTER" --check 2>&1)" || _awk_bad="$_awk_bad $_impl(rc≠0: $_awk_out)"
    [ "${_awk_out#✓ route --check: }" = "$_awk_ref" ] || _awk_bad="$_awk_bad $_impl([${_awk_out}])"
  done
  if [ -z "$_awk_bad" ]; then
    ok "A1b awk の実装を差し替えても同じ要約（${_awk_impls# }）"
  else
    bad "A1b awk の実装で --check の結果が変わる:${_awk_bad}"
  fi
else
  echo "  ○ skip: mawk / gawk / original-awk のいずれも無いため A1b（awk 実装差）は未検査"
fi

LEAVES="$(bash "$ROUTER" --leaves 2>/dev/null)" || LEAVES=""
n_leaves="$(printf '%s\n' "$LEAVES" | awk 'NF { n++ } END { print n + 0 }')"
n_skill_leaves="$(printf '%s\n' "$LEAVES" | awk -F'\t' '$1 == "skill" { n++ } END { print n + 0 }')"
n_hook_leaves="$(printf '%s\n' "$LEAVES" | awk -F'\t' '$1 == "hook" { n++ } END { print n + 0 }')"
n_doc_leaves="$(printf '%s\n' "$LEAVES" | awk -F'\t' '$1 == "doc" { n++ } END { print n + 0 }')"
n_skills_actual="$(find "$PLUGIN_ROOT/skills" -mindepth 2 -maxdepth 2 -name SKILL.md -type f | wc -l | tr -d ' ')"
n_hooks_actual="$(grep -oE 'hooks/[A-Za-z0-9_.-]+\.sh' "$HOOKS_JSON" | LC_ALL=C sort -u | wc -l | tr -d ' ')"
if [ "$n_leaves" -gt 0 ] && [ "$n_leaves" -le 65 ]; then ok "A2 葉 ${n_leaves} 件（上限 65）"; else bad "A2 葉の件数が範囲外: ${n_leaves}"; fi
if [ "$n_skill_leaves" -eq "$n_skills_actual" ] && [ "$n_skill_leaves" -gt 0 ]; then ok "A3 skill の葉 ${n_skill_leaves} 件 = skills/*/SKILL.md の実体数"; else bad "A3 skill の葉 ${n_skill_leaves} 件 ≠ 実体 ${n_skills_actual} 件"; fi
if [ "$n_hook_leaves" -eq "$n_hooks_actual" ] && [ "$n_hook_leaves" -gt 0 ]; then ok "A4 hook の葉 ${n_hook_leaves} 件 = hooks.json の登録実体数"; else bad "A4 hook の葉 ${n_hook_leaves} 件 ≠ 登録 ${n_hooks_actual} 件"; fi
if [ "$n_doc_leaves" -eq 1 ]; then ok "A5 「熟慮へ」の doc の葉が 1 件"; else bad "A5 doc の葉が 1 件ではない: ${n_doc_leaves}"; fi
if grep -F '熟慮を起こすトリガ（索引）' "$PRINCIPLES" >/dev/null && grep -F 'decision-tree' "$PRINCIPLES" >/dev/null; then
  ok "A6 原則 4 のトリガ索引が実在し、決定木の「熟慮へ」葉からの参照が原則 4 側にある"
else
  bad "A6 原則 4 のトリガ索引か決定木への言及が workflow-principles.md にありません"
fi
if [ "$(jq -r '.hooks.UserPromptSubmit[]?.hooks[]? | select(.command | test("hooks/decision-tree\\.sh")) | .timeout' "$HOOKS_JSON")" = "5" ] \
  && [ "$(jq -r '.hooks.Stop[]?.hooks[]? | select(.command | test("hooks/decision-tree\\.sh")) | .timeout' "$HOOKS_JSON")" = "5" ]; then
  ok "A7 hooks.json の UserPromptSubmit / Stop に decision-tree.sh が timeout 5 で配線されている"
else
  bad "A7 hooks.json の配線が期待と違います"
fi
if jq -e '.hooks.UserPromptSubmit[]?.hooks[]? | select(.command | test("retrospective-context\\.sh"))' "$HOOKS_JSON" >/dev/null \
  && jq -e '.hooks.Stop[]?.hooks[]? | select(.command | test("retrospective-stop\\.sh"))' "$HOOKS_JSON" >/dev/null; then
  ok "A8 既存の retrospective-context / retrospective-stop の配線が残っている（既存 hook を外していない）"
else
  bad "A8 既存の retrospective hook の配線が消えています"
fi
[ -x "$HOOK" ] && ok "A9 hooks/decision-tree.sh に実行権限がある" || bad "A9 hooks/decision-tree.sh に実行権限が無い"
[ -x "$ROUTER" ] && ok "A10 route.sh に実行権限がある" || bad "A10 route.sh に実行権限が無い"
if [ "$(jq -r '.root.criteria | keys | join(" ")' "$QFILE")" = "fast full" ] && [ "$(jq -r '.root.type' "$QFILE")" = "choice" ]; then
  ok "A11 root の criteria fixture は choice 型で option が fast / full"
else
  bad "A11 root の criteria fixture が期待と違います"
fi

# ============================================================================
echo "decision-tree B: 検出力（合成 plugin root への変異注入）"
FIX="$TEST_TMP/fixroot"
make_fixture_root() { # <dir>
  local d="$1"
  rm -rf "$d"
  mkdir -p "$d/skills/alpha" "$d/skills/beta" "$d/hooks" "$d/docs-template" "$d/scripts/jev/questions"
  printf '%s\n' '---' 'name: alpha' 'description: fixture' '---' > "$d/skills/alpha/SKILL.md"
  printf '%s\n' '---' 'name: beta' 'description: fixture' '---' > "$d/skills/beta/SKILL.md"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$d/hooks/h1.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$d/hooks/h2.sh"
  printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/h1.sh\""},{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/h2.sh\""}]}]}}' > "$d/hooks/hooks.json"
  printf '%s\n' '# doc' '' '## 見出し' 'body' > "$d/docs-template/x.md"
  printf '%s\n' '{"root":{"type":"choice","instructions":{"question":"q"},"criteria":{"fast":"f","full":"g"}}}' > "$d/scripts/jev/questions/root.json"
}
write_tree() { # <file>
  printf 'node\troot\tchoice\tQ\n'
  printf 'rule\troot\tdocs-glob\t*.md\n'
  printf 'rule\troot\tcontract-path\t*/hooks/hooks.json\n'
  printf 'rule\troot\tfast-max-lines\t10\n'
  printf 'rule\troot\tsecurity-glob\t*auth*\n'
  printf 'answer\troot\tfast\tnode:fast\n'
  printf 'answer\troot\tfull\tnode:full\n'
  printf 'answer\troot\tnone\tnone\n'
  printf 'node\tfast\tselect\tQ\n'
  printf 'answer\tfast\ta\tskill:alpha\n'
  printf 'answer\tfast\thook\tnode:hk\n'
  printf 'answer\tfast\tnone\tnone\n'
  printf 'node\tfull\tselect\tQ\n'
  printf 'answer\tfull\tb\tskill:beta\n'
  printf 'answer\tfull\td\tdoc:docs-template/x.md#見出し\n'
  printf 'answer\tfull\thook\tnode:hk\n'
  printf 'answer\tfull\tnone\tnone\n'
  printf 'node\thk\tselect\tQ\n'
  printf 'answer\thk\tone\thook:h1\n'
  printf 'answer\thk\ttwo\thook:h2\n'
  printf 'answer\thk\tnone\tnone\n'
}
make_fixture_root "$FIX"
BASE_TREE="$TEST_TMP/base.tsv"
write_tree > "$BASE_TREE"
run_check "$BASE_TREE" "$FIX"
[ "$RC" -eq 0 ] && ok "B0 合成 root + 基準 tree は緑" || bad "B0 基準 tree が緑でない: rc=$RC err=[$ERR]"

mut() { # <name> → $TEST_TMP/<name>.tsv に基準をコピーしてパスを返す
  cp "$BASE_TREE" "$TEST_TMP/$1.tsv"; printf '%s\n' "$TEST_TMP/$1.tsv"
}
T="$(mut b1)"; printf 'answer\tfast\tz\tskill:gamma\n' >> "$T"; run_check "$T" "$FIX"; assert_check_red "B1 実在しないスキルの葉" "実在しない葉（skill）"
T="$(mut b2)"; printf 'node\tlost\tselect\tQ\nanswer\tlost\tx\tskill:alpha\nanswer\tlost\tnone\tnone\n' >> "$T"; run_check "$T" "$FIX"; assert_check_red "B2 到達不能なノード" "root から到達できません"
make_fixture_root "$FIX"; mkdir -p "$FIX/skills/gamma"; printf '%s\n' '---' 'name: gamma' '---' > "$FIX/skills/gamma/SKILL.md"
run_check "$BASE_TREE" "$FIX"; assert_check_red "B3 木に載っていないスキル" "木に載っていないスキル: gamma"
make_fixture_root "$FIX"; printf '%s\n' '#!/usr/bin/env bash' > "$FIX/hooks/h3.sh"
printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/h1.sh\""},{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/h2.sh\""},{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/h3.sh\""}]}]}}' > "$FIX/hooks/hooks.json"
run_check "$BASE_TREE" "$FIX"; assert_check_red "B4 木に載っていない hook（hooks.json に登録あり）" "木に載っていない hook: hooks/h3.sh"
make_fixture_root "$FIX"; printf '%s\n' '#!/usr/bin/env bash' > "$FIX/hooks/h3.sh"
T="$(mut b5)"; printf 'answer\thk\tthree\thook:h3\n' >> "$T"; run_check "$T" "$FIX"; assert_check_red "B5 hooks.json に登録されていない hook の葉" "登録されていない葉（hook）"
make_fixture_root "$FIX"
T="$(mut b6)"; sed -i.bak 's/^answer\thk\tone\thook:h1$/answer\thk\tone\tnode:deep1/' "$T"; printf 'node\tdeep1\tselect\tQ\nanswer\tdeep1\tgo\tnode:deep2\nanswer\tdeep1\tnone\tnone\nnode\tdeep2\tselect\tQ\nanswer\tdeep2\tgo\thook:h1\nanswer\tdeep2\tnone\tnone\n' >> "$T"
run_check "$T" "$FIX"; assert_check_red "B6 深さ 5 の葉（root/f/hk/deep1/deep2/h1）" "深さ 5"
T="$(mut b7)"; sed -i.bak '/^answer\tfull\tnone\tnone$/d' "$T"; run_check "$T" "$FIX"; assert_check_red "B7 none の無いノード" "none がちょうど 1 本ではありません"
T="$(mut b8)"; i=1; while [ "$i" -le 65 ]; do mkdir -p "$FIX/skills/s$i"; printf '%s\n' '---' "name: s$i" '---' > "$FIX/skills/s$i/SKILL.md"; printf 'answer\tfull\ts%s\tskill:s%s\n' "$i" "$i" >> "$T"; i=$((i + 1)); done
run_check "$T" "$FIX"; assert_check_red "B8 葉が 66 件以上" "上限 65 を超えています"
make_fixture_root "$FIX"
printf '%s\n' '# doc' 'no heading' > "$FIX/docs-template/x.md"; run_check "$BASE_TREE" "$FIX"; assert_check_red "B9 doc の葉の見出しが本文に無い" "本文にありません"
make_fixture_root "$FIX"
printf '%s\n' '{"root":{"type":"choice","instructions":{"question":"q"},"criteria":{"fast":"f","full":"g","slow":"s"}}}' > "$FIX/scripts/jev/questions/root.json"
run_check "$BASE_TREE" "$FIX"; assert_check_red "B10 criteria fixture の option が root の答えと不一致" "fixture の option が一致しません"
make_fixture_root "$FIX"
T="$(mut b11)"; sed -i.bak 's/^answer\thk\tone\thook:h1$/answer\thk\tone\tnode:fast/' "$T"; run_check "$T" "$FIX"; assert_check_red "B11 循環（hk → fast → hk）" "循環があります"
T="$(mut b12)"; sed -i.bak 's/^node\troot\tchoice\tQ$/node\troot\tselect\tQ/' "$T"; run_check "$T" "$FIX"; assert_check_red "B12 root が choice でない" "root の kind は choice"
T="$(mut b13)"; sed -i.bak '/^rule\troot\tfast-max-lines\t10$/d' "$T"; run_check "$T" "$FIX"; assert_check_red "B13 choice node の rule（fast-max-lines）欠落" "rule fast-max-lines がありません"
T="$(mut b14)"; printf 'answer\tfast\tbad\tnone\n' >> "$T"; run_check "$T" "$FIX"; assert_check_red "B14 none 以外の答えが none へ落ちている" "none へ落ちています"
T="$(mut b15)"; printf 'rule\troot\tfast-max-lines\t100000\n' >> "$T"; run_check "$T" "$FIX"; assert_check_red "B15 同じ (node, key) の rule の重複（前置きで判定を緩める形）" "重複しています"
T="$(mut b16)"; printf 'rule\troot\tbogus\t1\n' >> "$T"; run_check "$T" "$FIX"; assert_check_red "B16 未知の rule キー" "未知のキー"
T="$(mut b16a)"; sed -i.bak '/^rule\troot\tsecurity-glob\t/d' "$T"; run_check "$T" "$FIX"; assert_check_red "B16a choice node の rule（security-glob）欠落" "rule security-glob がありません"
T="$(mut b16b)"; sed -i.bak 's/^rule\troot\tsecurity-glob\t.*$/rule	root	security-glob	 /' "$T"; run_check "$T" "$FIX"; assert_check_red "B16b 空白だけの security-glob（常に該当なしを返す針）" "security-glob が空です"
T="$(mut b17)"; sed -i.bak 's/^answer\troot\tfast\tnode:fast$/answer\troot\tfast\tnode:full/' "$T"; run_check "$T" "$FIX"; assert_check_red "B17 root の fast が node:fast 以外を指す" "node:fast を指さなければ"
T="$(mut b18)"; sed -i.bak 's/^answer\troot\tfull\tnode:full$/answer\troot\tfull\tnode:fast/' "$T"; run_check "$T" "$FIX"; assert_check_red "B18 root の full が node:full 以外を指す" "node:full を指さなければ"
T="$(mut b19)"; printf 'answer\troot\tslow\tskill:alpha\n' >> "$T"; run_check "$T" "$FIX"; assert_check_red "B19 root の答えが fast / full / none 以外を含む" "3 つに限ります"
make_fixture_root "$FIX"
# hooks.json の description にだけ h2 のパスを残し command から消す（全文 grep なら緑になる形）
printf '%s\n' '{"description":"hooks/h2.sh is mentioned here only","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/h1.sh\""}]}]}}' > "$FIX/hooks/hooks.json"
run_check "$BASE_TREE" "$FIX"; assert_check_red "B20 description にだけ残った hook パスは登録と見なさない（command 欄から抽出）" "command に登録されていない葉（hook）"
make_fixture_root "$FIX"
printf '%s\n' '# doc' '' '見出し' 'body' > "$FIX/docs-template/x.md"; run_check "$BASE_TREE" "$FIX"; assert_check_red "B21 doc の葉の見出しが本文へ降格（同語は残る）すると赤" "Markdown 見出し行として"
make_fixture_root "$FIX"

# ============================================================================
echo "decision-tree C: 空振り（針が当たらない入力）"
run_check "$TEST_TMP/nope.tsv" "$FIX"
[ "$RC" -eq 2 ] && ok "C1 木データ不在は exit 2（緑にしない）" || bad "C1 木データ不在: rc=$RC err=[$ERR]"
: > "$TEST_TMP/empty.tsv"; run_check "$TEST_TMP/empty.tsv" "$FIX"
[ "$RC" -eq 2 ] && ok "C2 空の木データは exit 2" || bad "C2 空の木データ: rc=$RC err=[$ERR]"
printf '# only comments\n\n' > "$TEST_TMP/comments.tsv"; run_check "$TEST_TMP/comments.tsv" "$FIX"
[ "$RC" -eq 2 ] && ok "C3 コメントだけの木データは exit 2" || bad "C3 コメントだけ: rc=$RC err=[$ERR]"
tr '\t' ',' < "$BASE_TREE" > "$TEST_TMP/comma.tsv"; run_check "$TEST_TMP/comma.tsv" "$FIX"; assert_check_red "C4 区切りの書式変更（タブ → カンマ）は赤" "フィールド数が 4 ではありません"
make_fixture_root "$FIX"; rm -rf "$FIX/skills"; mkdir -p "$FIX/skills"
run_check "$BASE_TREE" "$FIX"; assert_check_red "C5 skills/ が空（母集団が空）は赤" "母集団が空"
make_fixture_root "$FIX"; printf '%s\n' '{"hooks":{}}' > "$FIX/hooks/hooks.json"
run_check "$BASE_TREE" "$FIX"; assert_check_red "C6 hooks.json に登録が無い（母集団が空）は赤" "母集団が空"
make_fixture_root "$FIX"
RC=0; OUT="$(bash "$ROUTER" --leaves --tree "$TEST_TMP/nope.tsv" 2>/dev/null)" || RC=$?
[ "$RC" -eq 2 ] && [ -z "$OUT" ] && ok "C7 --leaves も木データ不在は exit 2 で空を返さない" || bad "C7 --leaves 木データ不在: rc=$RC out=[$OUT]"

# ============================================================================
echo "decision-tree D: ルータの規則（FF_JEV_MODE=off / 未設定）"
run_router -- --files docs/a.md README.md; assert_route "D1 docs のみは fast（docs-only）" fast docs-only rules
run_router -- --files plugins/x.sh --lines 10; assert_route "D2 10 行以下は fast（small-diff）" fast small-diff rules
run_router -- --files plugins/x.sh --lines 11; assert_route "D3 11 行は full（implementation）" full implementation rules
run_router -- --files docs/a.md plugins/ff-dev-toolkit/hooks/hooks.json --lines 1; assert_route "D4 契約 path（hooks.json）は 1 行でも full" full contract-change rules
run_router -- --files plugins/ff-dev-toolkit/skills/ace-curate/SKILL.md; assert_route "D5 SKILL.md は契約扱いで full" full contract-change rules
# 契約 path の網羅（1 行変更でも full）。fast に倒れてはいけない path をレビューで実測した順に固定する
run_router -- --files plugins/ff-dev-toolkit/docs-template/05-operations/deployment/git-workflow.md --lines 1; assert_route "D5a docs-template の 1 行変更は full（配布物）" full contract-change rules
run_router -- --files CLAUDE.md --lines 1; assert_route "D5b CLAUDE.md の 1 行変更は full（入口）" full contract-change rules
run_router -- --files AGENTS.md --lines 1; assert_route "D5c AGENTS.md の 1 行変更は full（入口）" full contract-change rules
run_router -- --files plugins/ff-dev-toolkit/skills/close-issue/references/x.md --lines 1; assert_route "D5d skills/<名>/references の 1 行変更は full（SKILL.md 以外も）" full contract-change rules
run_router -- --files plugins/ff-dev-toolkit/scripts/decision-tree/tree.tsv --lines 3; assert_route "D5e tree.tsv の 3 行変更は full（木データ自身）" full contract-change rules
run_router -- --files plugins/ff-dev-toolkit/scripts/jev/questions/root.json --lines 1; assert_route "D5f Jev criteria fixture の 1 行変更は full" full contract-change rules
run_router -- --files docs/06-reference/HOST-PARITY.md --lines 1; assert_route "D5g HOST-PARITY.md の 1 行変更は full" full contract-change rules
run_router -- --files plugins/ff-dev-toolkit/hooks/guard-foo.sh --lines 3; assert_route "D5h hook の .sh の 3 行変更は full（実行制御）" full contract-change rules
run_router -- --files hooks/guard-foo.sh --lines 1; assert_route "D5i リポジトリ直下の hooks の .sh も full" full contract-change rules
run_router -- --files .github/workflows/ci.yml --lines 2; assert_route "D5j CI 定義の 2 行変更は full" full contract-change rules
run_router -- --files .github/actions/run-all-setup/action.yml --lines 2; assert_route "D5k 共有 action の 2 行変更は full" full contract-change rules
run_router -- --files package.json --lines 1; assert_route "D5l package.json の 1 行変更は full（依存の宣言）" full contract-change rules
run_router -- --files plugins/ff-dev-toolkit/mcp/package-lock.json --lines 2; assert_route "D5m package-lock.json の 2 行変更は full" full contract-change rules
run_router -- --files src/hooks/useFoo.ts --lines 3; assert_route "D5n hooks という名のアプリのディレクトリは .sh でなければ fast のまま" fast small-diff rules
run_router -- --files skills/close-issue/SKILL.md --lines 1; assert_route "D5o リポジトリ直下の skills も full" full contract-change rules
run_router -- --files docs-template/MASTER.md --lines 1; assert_route "D5o リポジトリ直下の docs-template も full" full contract-change rules
# Jev の criteria は木の一覧を自然文で写している。FF_JEV_MODE=on では規則へ到達しないので、新しい語の欠落を固定する
for _jev_term in 'hooks/*.sh' '.github/workflows/*' '.github/actions/*' 'package.json' 'package-lock.json'; do
  if jq -e --arg t "$_jev_term" '.root.criteria.fast | contains($t)' "$QFILE" >/dev/null 2>&1; then
    ok "D5p Jev の criteria に契約 path の語がある: ${_jev_term}"
  else
    bad "D5p Jev の criteria に契約 path の語がない: ${_jev_term}"
  fi
done
run_router -- --files docs/a.md plugins/x.sh; assert_route "D6 行数不明で docs 以外を含めば full" full implementation rules
run_router -- --files-from /dev/null; assert_route "D7 0 件は none（no-files）" none no-files none
[ "$(kv DT_TARGET)" = "none" ] && ok "D8 none の行き先は none" || bad "D8 none の行き先: $(kv DT_TARGET)"
run_router -- --files docs/a.md; [ "$(kv DT_TARGET)" = "node:fast" ] && ok "D9 fast の行き先は node:fast" || bad "D9 fast の行き先: $(kv DT_TARGET)"
run_router -- --files plugins/x.sh --lines abc
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && case "$(kv DT_REASON)" in error:*) true ;; *) false ;; esac && ok "D10 --lines 非整数は none + exit 2（error: 理由付き）" || bad "D10 --lines 非整数: rc=$RC out=[$OUT]"
run_router -- --files-from "$TEST_TMP/nope.txt"
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "D11 読めない一覧は none + exit 2" || bad "D11 読めない一覧: rc=$RC out=[$OUT]"
run_router -- --files docs/a.md --tree "$TEST_TMP/nope.tsv"
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "D12 木データ不在は none + exit 2（DT_ROUTE 行は出す）" || bad "D12 木データ不在: rc=$RC out=[$OUT]"
run_router FF_JEV_MODE=maybe -- --files docs/a.md
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "D13 未知の FF_JEV_MODE は none + exit 2（off へ倒さない）" || bad "D13 未知の FF_JEV_MODE: rc=$RC out=[$OUT]"
run_router -- --files docs/a.md --lines 5 --frobnicate
[ "$RC" -eq 64 ] && ok "D14 未知の引数は exit 64" || bad "D14 未知の引数: rc=$RC"

# off / 未設定は jev-decide を呼ばない（偽 jev-decide がマーカーを書く）
STUB="$TEST_TMP/jev-stub.sh"
MARK="$TEST_TMP/jev-called"
write_stub() { # <rc> [answer]
  {
    printf '#!/usr/bin/env bash\n'
    printf 'printf "%%s\\n" "$@" > "%s"\n' "$MARK"
    printf 'for a in "$@"; do if [ -n "${prev:-}" ]; then cp "$a" "%s"; prev=""; fi; [ "$a" = "--state-file" ] && prev=1; done\n' "$TEST_TMP/jev-state"
    case "$1" in
      0) printf 'echo JEV_DECISION=adopt; echo JEV_REASON=confident; echo "ANSWER=root|choice|%s|1.0"; exit 0\n' "${2:-fast}" ;;
      10) printf 'echo JEV_DECISION=fallback; echo JEV_REASON=low-confidence; echo "ANSWER=root|choice|fast|0.5"; exit 10\n' ;;
      11) printf 'echo JEV_DECISION=fallback; echo JEV_REASON=disabled; exit 11\n' ;;
      12) printf 'echo JEV_DECISION=off; echo JEV_REASON=point-not-listed; exit 12\n' ;;
      *) printf 'echo JEV_DECISION=error; exit %s\n' "$1" ;;
    esac
  } > "$STUB"
  chmod +x "$STUB"
}
write_stub 0
rm -f "$MARK"
run_router -- --files plugins/x.sh --lines 50 --jev-decide "$STUB"; UNSET_OUT="$OUT"; UNSET_RC=$RC
[ ! -e "$MARK" ] && ok "D15 FF_JEV_MODE 未設定は jev-decide を呼ばない" || bad "D15 未設定なのに jev-decide が呼ばれた"
run_router FF_JEV_MODE=off -- --files plugins/x.sh --lines 50 --jev-decide "$STUB"
[ ! -e "$MARK" ] && ok "D16 FF_JEV_MODE=off も jev-decide を呼ばない" || bad "D16 off なのに jev-decide が呼ばれた"
[ "$OUT" = "$UNSET_OUT" ] && [ "$RC" -eq "$UNSET_RC" ] && ok "D17 未設定と off の出力がバイト同一（規則だけで決まる）" || bad "D17 未設定と off の出力が違う: [$UNSET_OUT] vs [$OUT]"

# 差分モード（git fixture）
GITFIX="$TEST_TMP/repo"
ff_git_fixture_init "$GITFIX" >/dev/null
( cd "$GITFIX" && git checkout -q -b main && mkdir -p docs && printf 'a\n' > docs/a.md && printf 'x\n' > x.sh && git add . && git commit -q -m init \
  && git checkout -q -b 'feature/#4321-probe' && printf 'a\nb\n' > docs/a.md && git commit -q -am docs ) || bad "git fixture の構築に失敗"
RC=0; OUT="$(cd "$GITFIX" && env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED -u TYPESAFE_API_KEY -u TYPESAFE_API_KEY_FILE WORKFLOW_TIER_BASE=main bash "$ROUTER" 2>/dev/null)" || RC=$?
assert_route "D18 差分モード: docs だけの commit は fast（docs-only）" fast docs-only rules
[ "$(kv DT_FILES)" = "1" ] && [ "$(kv DT_LINES)" = "1" ] && ok "D19 差分モードの件数・行数（1 ファイル / 1 行）" || bad "D19 差分モードの件数・行数: files=$(kv DT_FILES) lines=$(kv DT_LINES)"
printf 'y\n' >> "$GITFIX/x.sh"
RC=0; OUT="$(cd "$GITFIX" && env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED -u TYPESAFE_API_KEY -u TYPESAFE_API_KEY_FILE WORKFLOW_TIER_BASE=main bash "$ROUTER" 2>/dev/null)" || RC=$?
assert_route "D20 差分モード: 未コミットの .sh 変更（2 行）を含めば small-diff で fast" fast small-diff rules
( cd "$GITFIX" && git checkout -q -- x.sh )
RC=0; OUT="$(cd "$GITFIX" && env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED -u TYPESAFE_API_KEY -u TYPESAFE_API_KEY_FILE bash "$ROUTER" --base nonexistent-ref 2>/dev/null)" || RC=$?
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "D21 差分モード: base ref を解決できなければ none + exit 2" || bad "D21 base 不明: rc=$RC out=[$OUT]"
RC=0; OUT="$(cd "$TEST_TMP" && env -u FF_JEV_MODE bash "$ROUTER" 2>/dev/null)" || RC=$?
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "D22 差分モード: git リポジトリの外は none + exit 2" || bad "D22 git 外: rc=$RC out=[$OUT]"
# レビューで再現した fail-open 3 形（untracked / バイナリ / 共通祖先なし）
awk 'BEGIN { for (i = 1; i <= 500; i++) print "line " i }' > "$GITFIX/new.sh"
RC=0; OUT="$(cd "$GITFIX" && env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED WORKFLOW_TIER_BASE=main bash "$ROUTER" 2>/dev/null)" || RC=$?
assert_route "D23 差分モード: untracked の 500 行 .sh は行数に加算されて full（小差分へ倒れない）" full implementation rules
[ "$(kv DT_LINES)" -ge 500 ] 2>/dev/null && ok "D24 untracked の行数が DT_LINES に載る（$(kv DT_LINES) 行）" || bad "D24 DT_LINES=$(kv DT_LINES)"
rm -f "$GITFIX/new.sh"
printf '\000\001\002binary\000' > "$GITFIX/blob.bin"
( cd "$GITFIX" && git add blob.bin && git commit -q -m bin )
RC=0; OUT="$(cd "$GITFIX" && env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED WORKFLOW_TIER_BASE=main bash "$ROUTER" 2>/dev/null)" || RC=$?
assert_route "D25 差分モード: バイナリの変更を含むと行数は - になり small-diff に当たらず full" full implementation rules
[ "$(kv DT_LINES)" = "-" ] && ok "D26 バイナリ差分で DT_LINES=-（0 に丸めない）" || bad "D26 DT_LINES=$(kv DT_LINES)"
( cd "$GITFIX" && git reset -q --hard HEAD~1 )
ORPHAN="$TEST_TMP/orphan"
ff_git_fixture_init "$ORPHAN" >/dev/null
( cd "$ORPHAN" && git checkout -q -b main && printf 'a\n' > docs/a.md 2>/dev/null || { mkdir -p docs && printf 'a\n' > docs/a.md; } && git add . && git commit -q -m init \
  && git checkout -q --orphan 'feature/#9-orphan' && git rm -rq --cached . && printf 'x\n' > docs/a.md && awk 'BEGIN { for (i = 1; i <= 300; i++) print i }' > big.py && git add . && git commit -q -m orphan ) || bad "orphan fixture の構築に失敗"
RC=0; OUT="$(cd "$ORPHAN" && env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED WORKFLOW_TIER_BASE=main bash "$ROUTER" 2>/dev/null)" || RC=$?
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "D27 差分モード: base と共通祖先が無ければ none + exit 2（docs-only へ倒れない）" || bad "D27 orphan: rc=$RC out=[$OUT]"

# glob 文字・空白・最初の契約 path。行の列挙を変えても通常環境の答えは変わらない。
# D28 は glob が実際に一致する cwd で走らせる（一致しない cwd では set -f が無くても 1 件のままで空振りする）
mkdir -p "$TEST_TMP/glob-cwd/changelog.d"
printf 'a\n' > "$TEST_TMP/glob-cwd/changelog.d/a.md"
printf 'b\n' > "$TEST_TMP/glob-cwd/changelog.d/b.md"
_d28_prev_pwd="$PWD"
cd "$TEST_TMP/glob-cwd"
run_router -- --files 'changelog.d/*' --lines 3
cd "$_d28_prev_pwd"
assert_route "D28 glob 文字を含む path は展開せず docs-only の fast" fast docs-only rules
[ "$(kv DT_FILES)" = "1" ] && ok "D28b changelog.d/* は 1 件（glob 展開しない）" || bad "D28b DT_FILES=$(kv DT_FILES)"
run_router -- --files plugins/ff-dev-toolkit/skills/ace-curate/SKILL.md plugins/ff-dev-toolkit/hooks/hooks.json --lines 1
assert_route "D29 最初に当たった契約 path を理由に残す" full "contract-change:plugins/ff-dev-toolkit/skills/ace-curate/SKILL.md" rules
run_router -- --files 'src/my login.ts' --lines 20
assert_route "D30 空白を含む path は 1 件のまま full（implementation）" full implementation rules
[ "$(kv DT_FILES)" = "1" ] && [ "$(kv DT_SECURITY)" = "yes" ] && [ "$(kv DT_SECURITY_EVIDENCE)" = "src/my login.ts" ] \
  && ok "D30b 空白 path の件数と security 根拠" || bad "D30b files=$(kv DT_FILES) sec=$(kv DT_SECURITY) ev=[$(kv DT_SECURITY_EVIDENCE)]"

assert_security() { # <label> <state> <reason> [<evidence path> ...]
  local label="$1" state="$2" reason="$3" evidence
  shift 3
  evidence="$(printf '%s\n' "$OUT" | sed -n 's/^DT_SECURITY_EVIDENCE=//p')"
  if [ "$RC" -eq 0 ] && [ "$(kv DT_SECURITY)" = "$state" ] \
    && [ "$(kv DT_SECURITY_REASON)" = "$reason" ] && [ "$evidence" = "$(printf '%s\n' "$@")" ]; then
    ok "$label"
  else
    bad "$label: rc=$RC sec=$(kv DT_SECURITY) reason=$(kv DT_SECURITY_REASON) ev=[$evidence]"
  fi
}

run_router -- --files images/cover_paperback.jpg
assert_security "D31 紙版の表紙は対象外" no no-match
run_router -- --files images/cover_paperback.pdf images/session.png images/auth.jpeg \
  images/login.gif images/permission.webp images/session.svg images/session.PDF
assert_security "D32 既定の対象外拡張子は大文字表記も含めて除外する" no no-match
run_router -- --files src/paperback.ts
assert_security "D33 paperback の一部を rbac として扱わない" no no-match
run_router -- --files images/auth.png src/paperback.ts src/auth.ts src/rbac.ts src/user_rbac.go \
  RBAC/rules.go src/roles-rbac.yaml rbac src/rbac
assert_security "D34 混在差分では認証と区切りのある RBAC だけを根拠にする" yes match \
  src/auth.ts src/rbac.ts src/user_rbac.go RBAC/rules.go src/roles-rbac.yaml rbac src/rbac
run_router -- --files images/session.svg --security-glob 'images/*.svg'
assert_security "D35 置き換え glob は媒体にも適用する" yes match images/session.svg
run_router -- --files images/session.svg images/session.jpg --security-glob-extra 'images/*.svg'
assert_security "D36 追加 glob で指定した媒体だけを検出する" yes match images/session.svg

# 引用符入りの名前を worktree に置かず、Git が引用する差分を index から作る。
QUOTED_FIX="$TEST_TMP/quoted-paths"
ff_git_fixture_init "$QUOTED_FIX"
d37_prev_pwd="$PWD"
cd "$QUOTED_FIX"
git commit --allow-empty -qm base
quoted_blob="$(printf x | git hash-object -w --stdin)"
quoted_media=(
  $'images/auth\0022code.jpg'
  $'images/auth\tproof.jpg'
  $'images/auth\nfold.jpg'
  'images/auth"cover.jpg'
  'images/auth\"adjacent.jpg'
  'images/auth\backup.jpg'
)
for quoted_image in "${quoted_media[@]}"; do
  git -c core.protectNTFS=false update-index --add --cacheinfo "100644,$quoted_blob,$quoted_image"
done
quoted_doc='docs/auth"example.jpg'
git -c core.protectNTFS=false update-index --add --cacheinfo "100644,$quoted_blob,$quoted_doc"
git commit -qm media
run_router -- --git --base HEAD~1 --lines 1
assert_security "D37 Git が引用する JPG も分類対象外" no no-match

quoted_globs='images/auth?2code.jpg images/auth?proof.jpg images/auth?fold.jpg images/auth?cover.jpg images/auth??adjacent.jpg images/auth?backup.jpg *auth?example.jpg'
for glob_option in --security-glob --security-glob-extra; do
  run_router -- --git --base HEAD~1 --lines 1 "$glob_option" "$quoted_globs"
  assert_security "D39 Git の引用付きパスを実ファイル名として照合する $glob_option" yes match \
    '"images/auth\0022code.jpg"' '"images/auth\tproof.jpg"' '"images/auth\nfold.jpg"' \
    '"images/auth\"cover.jpg"' '"images/auth\\\"adjacent.jpg"' '"images/auth\\backup.jpg"'
  run_router -- --files "${quoted_media[@]}" "$quoted_doc" "$glob_option" "$quoted_globs"
  assert_security "D40 直接指定でも同じファイルを照合する $glob_option" yes match \
    "${quoted_media[0]}" "${quoted_media[1]}" '"images/auth\nfold.jpg"' \
    "${quoted_media[3]}" "${quoted_media[4]}" "${quoted_media[5]}"
  run_router -- --git --base HEAD~1 --lines 1 "$glob_option" 'images/auth?adjacent.jpg'
  assert_security "D41 Git 差分で特殊文字 2 文字は ? 1 個に当たらない $glob_option" no no-match
  run_router -- --files "${quoted_media[@]}" "$glob_option" 'images/auth?adjacent.jpg'
  assert_security "D42 直接指定で特殊文字 2 文字は ? 1 個に当たらない $glob_option" no no-match
done

literal_quotes='"images/auth.jpg"'
run_router -- --files "$literal_quotes" --security-glob "$literal_quotes"
assert_security "D43 直接指定の実名の両端にある引用符も照合する" yes match "$literal_quotes"
printf '%s\n' "$literal_quotes" > "$TEST_TMP/raw-security-paths"
run_router -- --files-from "$TEST_TMP/raw-security-paths" --security-glob "$literal_quotes"
assert_security "D44 --files-from は入力行を実パスとして照合する" yes match "$literal_quotes"

git -c core.protectNTFS=false update-index --add --cacheinfo "100644,$quoted_blob,src/my\"notes/rbac"
git commit -qm rbac
run_router -- --git --base HEAD~2 --lines 2
assert_security "D38 Git が引用するパスの末尾でも RBAC を検出する" yes match '"src/my\"notes/rbac"'

workflow_path=$'.github/workflows/ci\nnext.yml'
workflow_record='".github/workflows/ci\nnext.yml"'
run_router -- --files "$workflow_path" --lines 1
assert_route "D45 改行を含む契約パスの直接指定は full" full "contract-change:$workflow_record" rules
run_router -- --files $'docs/manual\nnext.md' --lines 25
assert_route "D46 改行を含む docs パスの直接指定は docs-only" fast docs-only rules
git -c core.protectNTFS=false update-index --add --cacheinfo "100644,$quoted_blob,$workflow_path"
git commit -qm workflow
run_router -- --git --base HEAD~1 --lines 1
assert_route "D47 改行を含む契約パスの Git 差分は full" full "contract-change:$workflow_record" rules
cd "$d37_prev_pwd"

# --route-only（Issue `#3344`）: 経路だけを読む呼び出し元（hook）は、untracked の行数が fast-max-lines を
# 超えた時点で数え終える。git の起動回数は、引数を書き残して本物へ渡す git で数える
ROUTEFIX="$TEST_TMP/route-only"
ff_git_fixture_init "$ROUTEFIX" >/dev/null
( cd "$ROUTEFIX" && git checkout -q -b main && printf 'x\n' > x.sh && git add . && git commit -q -m init ) || bad "route-only fixture の構築に失敗"
REAL_GIT="$(command -v git)"
COUNT_BIN="$TEST_TMP/count-bin"; GIT_CALLS="$TEST_TMP/git.calls"
mkdir -p "$COUNT_BIN"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s"\nexec "%s" "$@"\n' "$GIT_CALLS" "$REAL_GIT" > "$COUNT_BIN/git"
chmod +x "$COUNT_BIN/git"
no_index_calls() { awk '/--no-index/ { n++ } END { print n + 0 }' "$GIT_CALLS"; }
d48_prev_pwd="$PWD"
cd "$ROUTEFIX"
printf 'a\nb\n' > small.sh
run_router -- --git --base main; D48_PLAIN="$OUT"
run_router -- --git --base main --route-only
assert_route "D48 --route-only: 上限以下の untracked は行数を数え切って small-diff" fast small-diff rules
[ "$OUT" = "$D48_PLAIN" ] && ok "D49 --route-only: 上限を超えない差分では出力がバイト同一" || bad "D49 出力が違う: [$D48_PLAIN] vs [$OUT]"
rm -f small.sh
for ((i = 0; i < 40; i++)); do printf 'a\nb\n' > "u$i.sh"; done
: > "$GIT_CALLS"
run_router "PATH=$COUNT_BIN:$PATH" -- --git --base main
D50_ROUTE="$(kv DT_ROUTE)/$(kv DT_REASON)"; D50_LINES="$(kv DT_LINES)"; D50_CALLS="$(no_index_calls)"
[ "$D50_LINES" = "80" ] && [ "$D50_CALLS" -eq 40 ] && ok "D50 --route-only なしは 40 件すべてを数える（80 行 / 起動 40 回）" || bad "D50 既定の行数: lines=$D50_LINES calls=$D50_CALLS"
: > "$GIT_CALLS"
run_router "PATH=$COUNT_BIN:$PATH" -- --git --base main --route-only
D51_CALLS="$(no_index_calls)"
if [ "$RC" -eq 0 ] && [ "$(kv DT_ROUTE)/$(kv DT_REASON)" = "$D50_ROUTE" ] && [ "$(kv DT_LINES)" = "-" ] && [ "$D51_CALLS" -eq 6 ]; then
  ok "D51 --route-only は上限を超えた 6 件目（12 行）で止まり、経路と理由は変わらない（${D50_ROUTE}）"
else
  bad "D51 --route-only: rc=$RC route=[$(kv DT_ROUTE)/$(kv DT_REASON)] 期待=[$D50_ROUTE] lines=[$(kv DT_LINES)] calls=$D51_CALLS"
fi
write_stub 0 fast; rm -f "$MARK"
mkdir -p "$TEST_TMP/scratch"
run_router FF_JEV_MODE=on -- --git --base main --route-only --scratch "$TEST_TMP/scratch" --jev-decide "$STUB"
if [ "$(kv DT_LINES)" = "80" ] && grep -F "Changed lines (added + deleted): 80" "$TEST_TMP/jev-state" >/dev/null \
  && grep -F "$TEST_TMP/scratch/" "$MARK" >/dev/null; then
  ok "D52 FF_JEV_MODE=on では --route-only でも Jev へ渡す行数を打ち切らず、--scratch の回は一時ファイルもそこへ置く"
else
  bad "D52 on の行数: lines=[$(kv DT_LINES)] state=[$(tr '\n' ' ' < "$TEST_TMP/jev-state" 2>/dev/null)]"
fi
rm -f u*.sh
# 行数を数えなくても答えが決まる形では、上限の行数を超えるのを待たない
for ((i = 0; i < 12; i++)); do printf '\000%s' "$i" > "b$i.bin"; done
: > "$GIT_CALLS"
run_router "PATH=$COUNT_BIN:$PATH" -- --git --base main --route-only
[ "$(kv DT_ROUTE)/$(kv DT_REASON)/$(kv DT_LINES)" = "full/implementation/-" ] && [ "$(no_index_calls)" -eq 1 ] \
  && ok "D53 --route-only はバイナリを 1 件見つけた時点で数え終える" || bad "D53 バイナリ: route=[$(kv DT_ROUTE)/$(kv DT_REASON)/$(kv DT_LINES)] calls=$(no_index_calls)"
awk 'BEGIN { for (i = 0; i < 11; i++) print "y" }' >> x.sh
: > "$GIT_CALLS"
run_router "PATH=$COUNT_BIN:$PATH" -- --git --base main --route-only
[ "$(kv DT_ROUTE)/$(kv DT_REASON)" = "full/implementation" ] && [ "$(no_index_calls)" -eq 0 ] \
  && ok "D54 --route-only は追跡済みの差分だけで上限を超えていれば untracked を数えない" || bad "D54 追跡済み 11 行: route=[$(kv DT_ROUTE)/$(kv DT_REASON)] calls=$(no_index_calls)"
rm -f b*.bin; git checkout -q -- x.sh

# --scratch: 途中で強制終了されうる呼び出し元（hook）用。index を写しで読み、本物の index（と index.lock）に触らない。
# 素の git diff が index を書き直す形（内容は同じで日時だけが違う契約 path とバイナリ）で、答えが既定と同じことも見る。
# 既定の実行は index を直してしまうので、--scratch を先に走らせる
mkdir -p hooks "$TEST_TMP/scratch"; echo '{}' > hooks/hooks.json; printf '\000\001' > data.bin
git add hooks data.bin; git commit -q -m contract
git checkout -q -b probe; echo y >> x.sh
stale_index() { touch -t 202001010000 hooks/hooks.json data.bin; git update-index --refresh >/dev/null 2>&1 || true; touch -t 202101010000 hooks/hooks.json data.bin; }
stale_index; d55_before="$(cksum < .git/index)"
run_router -- --git --base main --scratch "$TEST_TMP/scratch"
D55_OUT="$OUT"; d55_scratch="$(cksum < .git/index)"
run_router -- --git --base main
d55_plain="$(cksum < .git/index)"
if [ "$d55_before" != "$d55_plain" ] && [ "$d55_before" = "$d55_scratch" ]; then
  ok "D55 --scratch は本物の index を書き直さない（既定は同じ形で書き直す）"
else
  bad "D55 index: 前=[$d55_before] --scratch の後=[$d55_scratch] 既定の後=[$d55_plain]"
fi
[ "$D55_OUT" = "$OUT" ] && assert_route "D56 --scratch の出力は既定とバイト同一で、日時だけの違いを変更に数えない" fast small-diff rules \
  || bad "D56 出力が違う: [$D55_OUT] vs [$OUT]"
# 写しの日時が新しいと、index と同じ時刻に編集されたファイルを git が確かめ直さず、変更を見落とす
git checkout -q -- x.sh; printf 'x\n' > x.sh; touch -t 202201010000 x.sh; git update-index --refresh >/dev/null 2>&1 || true
printf 'z\n' > x.sh; touch -t 202201010000 x.sh .git/index
run_router -- --git --base main --scratch "$TEST_TMP/scratch"
[ "$(kv DT_FILES)" = "1" ] && ok "D57 --scratch の写しは日時を保ち、index と同じ時刻の編集を見落とさない" || bad "D57 同時刻の編集: files=[$(kv DT_FILES)] route=[$(kv DT_ROUTE)/$(kv DT_REASON)]"
git checkout -q -f -- .
# サブモジュールの中で git が起動する git status も、index を書き直さない
SUBSRC="$TEST_TMP/subsrc"
ff_git_fixture_init "$SUBSRC" >/dev/null
( cd "$SUBSRC" && git checkout -q -b main && echo s > s.txt && git add . && git commit -q -m sub ) || bad "submodule の元の構築に失敗"
if git -c protocol.file.allow=always submodule add -q "$SUBSRC" sm >/dev/null 2>&1 && git commit -q -m sm; then
  d58_index="$(git -C sm rev-parse --path-format=absolute --git-path index)"
  touch -t 202001010000 sm/s.txt; git -C sm update-index --refresh >/dev/null 2>&1 || true; touch -t 202101010000 sm/s.txt
  d58_before="$(cksum < "$d58_index")"
  run_router -- --git --base main --scratch "$TEST_TMP/scratch"; d58_rc=$RC; d58_scratch="$(cksum < "$d58_index")"
  run_router -- --git --base main; d58_plain="$(cksum < "$d58_index")"
  if [ "$d58_rc" -eq 0 ] && [ "$d58_before" != "$d58_plain" ] && [ "$d58_before" = "$d58_scratch" ]; then
    ok "D58 --scratch はサブモジュールの index も書き直さない（既定は同じ形で書き直す）"
  else
    bad "D58 サブモジュールの index: rc=$d58_rc 前=[$d58_before] --scratch の後=[$d58_scratch] 既定の後=[$d58_plain]"
  fi
else
  bad "D58 submodule fixture の構築に失敗"
fi
run_router -- --git --base main --scratch "$TEST_TMP/no-such-dir"
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "D59 --scratch へ写せなければ本物の index で続けず、判定不能（none + exit 2）" || bad "D59 写せない回: rc=$RC route=[$(kv DT_ROUTE)]"
# HEAD はあるが index がまだ無い作業ツリーは、既定と同じく空の index として読む
if git worktree add -q --no-checkout --detach "$TEST_TMP/no-index" main >/dev/null 2>&1; then
  cd "$TEST_TMP/no-index"
  run_router -- --git --base main; D60_PLAIN="$RC:$OUT"
  mkdir "$TEST_TMP/scratch60"; run_router -- --git --base main --scratch "$TEST_TMP/scratch60"
  [ "$RC:$OUT" = "$D60_PLAIN" ] && [ "$RC" -eq 0 ] && [ ! -e "$(git rev-parse --git-path index)" ] \
    && ok "D60 --scratch は index がまだ無い作業ツリーでも既定とバイト同一" || bad "D60 index なし: 既定=[$D60_PLAIN] --scratch=[$RC:$OUT]"
  cd "$ROUTEFIX"
else
  bad "D60 worktree fixture の構築に失敗"
fi
cd "$d48_prev_pwd"

# ============================================================================
echo "decision-tree E: FF_JEV_MODE=on（二段構え）"
printf 'Issue body probe text\n' > "$TEST_TMP/issue.md"
write_stub 0 fast; rm -f "$MARK"
run_router FF_JEV_MODE=on -- --files plugins/x.sh plugins/y.sh --lines 50 --issue-body "$TEST_TMP/issue.md" --jev-decide "$STUB"
assert_route "E1 exit 0（confidence ≥ 閾値）は Jev の答えを採用（fast / jev-adopt / source=jev）" fast jev-adopt jev
if [ -f "$MARK" ] && [ "$(awk 'NR == 1' "$MARK")" = "route" ] && grep -F "questions/root.json" "$MARK" >/dev/null; then
  ok "E2 判定点 route で criteria fixture root.json を渡している"
else
  bad "E2 jev-decide の引数が期待と違う: $(tr '\n' ' ' < "$MARK" 2>/dev/null)"
fi
if [ -f "$TEST_TMP/jev-state" ] && grep -F "plugins/y.sh" "$TEST_TMP/jev-state" >/dev/null && grep -F "Issue body probe text" "$TEST_TMP/jev-state" >/dev/null && grep -F "Changed lines (added + deleted): 50" "$TEST_TMP/jev-state" >/dev/null; then
  ok "E3 state に変更ファイル一覧・行数・Issue 本文が載る"
else
  bad "E3 state の内容が期待と違う: $(cat "$TEST_TMP/jev-state" 2>/dev/null | tr '\n' ' ')"
fi
write_stub 10
run_router FF_JEV_MODE=on -- --files plugins/x.sh --lines 50 --jev-decide "$STUB"
assert_route "E4 exit 10（閾値未満）は none（jev-low-confidence）— 規則へ落とさずホスト判定へ" none jev-low-confidence jev
write_stub 11
run_router FF_JEV_MODE=on -- --files plugins/x.sh --lines 50 --jev-decide "$STUB"
assert_route "E5 exit 11（Jev の失敗）は none（jev-fallback:disabled。種別を保持）" none "jev-fallback:disabled" jev
write_stub 12
run_router FF_JEV_MODE=on -- --files plugins/x.sh --lines 50 --jev-decide "$STUB"
assert_route "E6 exit 12（判定点が名簿に無い）は off と同じ規則判定（full / implementation / rules）" full implementation rules
write_stub 2
run_router FF_JEV_MODE=on -- --files plugins/x.sh --lines 50 --jev-decide "$STUB"
[ "$RC" -eq 2 ] && [ "$(kv DT_ROUTE)" = "none" ] && ok "E7 exit 2（入力不正）は none + exit 2 で止める（従来経路へ黙って落とさない）" || bad "E7 入力不正: rc=$RC out=[$OUT]"
write_stub 0 slow
run_router FF_JEV_MODE=on -- --files plugins/x.sh --lines 50 --jev-decide "$STUB"
assert_route "E8 採用でも答えが root の集合に無ければ none（jev-unknown-answer）" none "jev-unknown-answer:slow" jev
run_router FF_JEV_MODE=on -- --files-from /dev/null --jev-decide "$STUB"; rm -f "$MARK"
assert_route "E9 on でも 0 件は Jev を呼ばず none（no-files）" none no-files none
# 実物の jev-decide.sh（FF_JEV_ENABLED を外すので通信しない）
run_router FF_JEV_MODE=on FF_JEV_POINTS=route FF_JEV_DECISION_LOG="$TEST_TMP/jev-log.jsonl" -- --files plugins/x.sh --lines 50
assert_route "E10 実物 jev-decide: on + 名簿に route + FF_JEV_ENABLED 無しは none（jev-fallback:disabled）" none "jev-fallback:disabled" jev
[ -f "$TEST_TMP/jev-log.jsonl" ] && grep -F '"point":"route"' "$TEST_TMP/jev-log.jsonl" >/dev/null && ok "E11 実物 jev-decide の記録に判定点 route の fallback 行が残る" || bad "E11 jev-decide の記録が無い"
run_router FF_JEV_MODE=on FF_JEV_DECISION_LOG="$TEST_TMP/jev-log2.jsonl" -- --files plugins/x.sh --lines 50
assert_route "E12 実物 jev-decide: on でも既定の名簿（novelty retro）に route が無ければ規則へ" full implementation rules
[ ! -e "$TEST_TMP/jev-log2.jsonl" ] && ok "E13 名簿外の判定点は記録も書かない" || bad "E13 名簿外なのに記録が書かれた"

# ============================================================================
echo "decision-tree F: hook（UserPromptSubmit / Stop）"
STATE="$TEST_TMP/state"
run_hook() { # <json> [NAME=VALUE ...]
  local json="$1"; shift
  RC=0
  OUT="$({ [ -z "${HOOK_INPUT_DELAY:-}" ] || sleep "$HOOK_INPUT_DELAY"; printf '%s' "$json"; } | env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED -u FF_DEV_TOOLKIT_SKIP FF_DEV_TOOLKIT_STATE_DIR="$STATE" WORKFLOW_TIER_BASE=main "$@" bash "$HOOK" 2>"$TEST_TMP/hook.err")" || RC=$?
  ERR="$(cat "$TEST_TMP/hook.err" 2>/dev/null || true)"
}
json_ups() { jq -nc --arg sid "$1" --arg cwd "$2" '{hook_event_name: "UserPromptSubmit", session_id: $sid, cwd: $cwd, prompt: "x"}'; }
json_stop() { jq -nc --arg sid "$1" --arg cwd "$2" --arg t "$3" '{hook_event_name: "Stop", session_id: $sid, cwd: $cwd, transcript_path: $t, stop_hook_active: false}'; }
TRANSCRIPT="$TEST_TMP/transcript.jsonl"
printf '%s\n' \
  '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Skill","input":{"skill":"ff-dev-toolkit:pre-commit-check","args":""}}]}}' \
  '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t2","name":"Skill","input":{"skill":"pr-review-toolkit:review-pr"}}]}}' \
  '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t3","name":"Skill","input":{"skill":"close-issue","args":"4321"}}]}}' \
  '{"type":"user","message":{"content":"<command-name>/ff-dev-toolkit:ace-refine</command-name>"}}' \
  '{"type":"assistant","message":{"content":[{"type":"text","text":"the reviewed file contains the literal string \"skill\":\"merge-cleanup\" and \"skill\":\"ff-dev-toolkit:retrospective\" in prose"}]}}' \
  > "$TRANSCRIPT"
GITFIX_REPO="$(git -C "$GITFIX" rev-parse --path-format=absolute --git-common-dir)"
rm -rf "$STATE"
run_hook "$(json_ups s1 "$GITFIX")"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "$(awk -F'\t' 'NR == 1 { print $3 }' "$STATE/metrics/sessions/s1.route" 2>/dev/null)" = "fast" ]; then
  ok "F1 UserPromptSubmit は stdout 無出力で根の答え（fast）をセッション記録へ置く"
else
  bad "F1 UserPromptSubmit: rc=$RC out=[$OUT] err=[$ERR] route=[$(cat "$STATE/metrics/sessions/s1.route" 2>/dev/null)]"
fi
run_hook "$(json_stop s1 "$GITFIX" "$TRANSCRIPT")"
LEAVES_TSV="$STATE/metrics/leaves.tsv"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ -f "$LEAVES_TSV" ] \
  && awk -F'\t' '$3 == "4321" && $4 == "s1" && $5 == "route" && $6 == "fast" && $7 == "root" { f = 1 } END { exit !f }' "$LEAVES_TSV" \
  && awk -F'\t' '$3 == "4321" && $5 == "skill" && $6 == "pre-commit-check" && $7 == "transcript" { f = 1 } END { exit !f }' "$LEAVES_TSV" \
  && awk -F'\t' '$3 == "4321" && $5 == "skill" && $6 == "close-issue" { f = 1 } END { exit !f }' "$LEAVES_TSV" \
  && awk -F'\t' '$5 == "hook" && $6 == "decision-tree" && $7 == "self" { f = 1 } END { exit !f }' "$LEAVES_TSV"; then
  ok "F2 Stop は根の答え・transcript の Skill 起動・自身を Issue 番号 4321 付きで leaves.tsv へ追記する"
else
  bad "F2 Stop の記録: rc=$RC out=[$OUT] err=[$ERR] leaves=[$(cat "$LEAVES_TSV" 2>/dev/null | tr '\n' '|')]"
fi
if ! grep -F 'review-pr' "$LEAVES_TSV" >/dev/null; then ok "F3 葉でないスキル（別プラグインの review-pr）は記録しない"; else bad "F3 葉でないスキルが記録された"; fi
awk -F'\t' 'NF != 8 { bad = 1 } $2 !~ /^[0-9]+$/ { bad = 1 } END { exit bad }' "$LEAVES_TSV" && ok "F4 leaves.tsv は 8 フィールド・epoch 整数の 1 行 1 レコード" || bad "F4 leaves.tsv の書式が崩れている"
awk -F'\t' -v r="$GITFIX_REPO" '$8 != r { bad = 1 } END { exit bad }' "$LEAVES_TSV" && ok "F4a 8 列目の repo が cwd の git-common-dir（wall-clock 記録と同じ列）" || bad "F4a repo 列: $(cut -f8 "$LEAVES_TSV" | sort -u | tr '\n' ' ')"
awk -F'\t' '$5 == "skill" && $6 == "ace-refine" && $7 == "transcript" { f = 1 } END { exit !f }' "$LEAVES_TSV" && ok "F4b スラッシュコマンド形（<command-name>/ff-dev-toolkit:ace-refine</command-name>）の起動も記録する" || bad "F4b スラッシュコマンド形が記録されていない"
if ! grep -F 'merge-cleanup' "$LEAVES_TSV" >/dev/null && ! grep -F 'retrospective' "$LEAVES_TSV" >/dev/null; then
  ok "F4c 本文に \"skill\":\"…\" の文字列があるだけ（tool_use でもコマンドでもない）では記録しない"
else
  bad "F4c 本文の文字列から偽の到達が記録された: $(grep -F -e merge-cleanup -e retrospective "$LEAVES_TSV" | tr '\n' '|')"
fi
n_before="$(wc -l < "$LEAVES_TSV" | tr -d ' ')"
run_hook "$(json_stop s1 "$GITFIX" "$TRANSCRIPT")"
n_after="$(wc -l < "$LEAVES_TSV" | tr -d ' ')"
[ "$RC" -eq 0 ] && [ "$n_before" = "$n_after" ] && ok "F5 同じセッションの 2 回目の Stop は同じ葉を追記しない（${n_before} 行のまま）" || bad "F5 2 回目の Stop: rc=$RC before=$n_before after=$n_after"
run_hook "$(json_stop s2 "$GITFIX" "$TRANSCRIPT")"
n_s2="$(awk -F'\t' '$4 == "s2" { n++ } END { print n + 0 }' "$LEAVES_TSV")"
[ "$RC" -eq 0 ] && [ "$n_s2" -ge 3 ] && ok "F6 別セッションは別に記録される（s2: ${n_s2} 行。根の答えは UserPromptSubmit が無いので無し）" || bad "F6 別セッション: rc=$RC n=$n_s2"
awk -F'\t' '$4 == "s2" && $5 == "route" { f = 1 } END { exit f }' "$LEAVES_TSV" && ok "F7 根の答えの記録が無いセッションは route 行を作らない" || bad "F7 根の答え無しで route 行が出た"
# Issue 番号が取れないブランチ
( cd "$GITFIX" && git checkout -q -b nonumber )
run_hook "$(json_stop s3 "$GITFIX" "$TRANSCRIPT")"
awk -F'\t' '$4 == "s3" && $3 == "-" { f = 1 } END { exit !f }' "$LEAVES_TSV" && ok "F8 ブランチに Issue 番号が無ければ Issue 列は -" || bad "F8 Issue 番号無し: $(awk -F'\t' '$4 == "s3"' "$LEAVES_TSV" | head -1)"
( cd "$GITFIX" && git checkout -q 'feature/#4321-probe' )
# fail-soft
STATE_SAVE="$STATE"; STATE="$TEST_TMP/state-file"; : > "$STATE"
run_hook "$(json_stop s4 "$GITFIX" "$TRANSCRIPT")"
[ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "${ERR#*"(unmeasured)"}" != "$ERR" ] && ok "F9 記録先が作れない（通常ファイル）ときは止めず無出力、stderr に (unmeasured)" || bad "F9 fail-soft: rc=$RC out=[$OUT] err=[$ERR]"
STATE="$STATE_SAVE"
run_hook "$(json_stop s5 "$GITFIX" "$TEST_TMP/no-transcript.jsonl")"
[ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "${ERR#*"(unmeasured)"}" != "$ERR" ] && awk -F'\t' '$4 == "s5" && $6 == "decision-tree" { f = 1 } END { exit !f }' "$LEAVES_TSV" \
  && ok "F10 transcript が読めなければ Skill の葉だけ (unmeasured) にして自身は記録する" || bad "F10 transcript 不在: rc=$RC err=[$ERR]"
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"no skills were used; the word \"skill\":\"close-issue\" appears only here"}]}}' > "$TEST_TMP/no-evidence.jsonl"
run_hook "$(json_stop s5b "$GITFIX" "$TEST_TMP/no-evidence.jsonl")"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "${ERR#*"(unmeasured)"}" != "$ERR" ] && ! awk -F'\t' '$4 == "s5b" && $5 == "skill" { f = 1 } END { exit !f }' "$LEAVES_TSV"; then
  ok "F10a Skill 起動の痕跡（tool_use / コマンド）が無い transcript は skill の葉を 0 件として記録せず (unmeasured)"
else
  bad "F10a 痕跡なし: rc=$RC err=[$ERR] rows=$(awk -F'\t' '$4 == "s5b"' "$LEAVES_TSV" | tr '\n' '|')"
fi
run_hook "$(json_stop s5c "$TEST_TMP" "$TRANSCRIPT")"
[ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "${ERR#*"(unmeasured)"}" != "$ERR" ] && ! awk -F'\t' '$4 == "s5c" { f = 1 } END { exit !f }' "$LEAVES_TSV" \
  && ok "F10b cwd が git リポジトリでなく repo を引けなければ何も記録せず (unmeasured)" || bad "F10b repo 不明: rc=$RC err=[$ERR]"
run_hook "$(json_stop '../s6' "$GITFIX" "$TRANSCRIPT")"
[ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "${ERR#*"(unmeasured)"}" != "$ERR" ] && [ ! -e "$STATE/metrics/sessions/../s6.seen" ] && ok "F11 session_id にパス区切りがあれば記録せず (unmeasured)" || bad "F11 不正 session_id: rc=$RC err=[$ERR]"
n_before="$(wc -l < "$LEAVES_TSV" | tr -d ' ')"
run_hook "$(json_stop s7 "$GITFIX" "$TRANSCRIPT")" FF_DEV_TOOLKIT_SKIP=update-check,decision-tree
n_after="$(wc -l < "$LEAVES_TSV" | tr -d ' ')"
[ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "$n_before" = "$n_after" ] && ok "F12 FF_DEV_TOOLKIT_SKIP=update-check,decision-tree（鍵 decision-tree）は何も記録しない" || bad "F12 skip env: rc=$RC before=$n_before after=$n_after"
run_hook "$(jq -nc '{hook_event_name: "PreToolUse", session_id: "s8", tool_name: "Bash", tool_input: {command: "echo"}}')"
[ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ ! -e "$STATE/metrics/sessions/s8.seen" ] && ok "F13 対象外のイベントは無出力で何もしない" || bad "F13 対象外イベント: rc=$RC out=[$OUT]"
run_hook '{"hook_event_name":"Stop","session_id":"s9"'
[ "$RC" -eq 0 ] && [ -z "$OUT" ] && ok "F14 壊れた JSON 入力は止めず無出力（fail-open）" || bad "F14 壊れた JSON: rc=$RC out=[$OUT]"
# ASDD ゲートの早期終了経路でも stdin を読み切る
ASDD_ON="$TEST_TMP/asdd-on"; ASDD_OFF="$TEST_TMP/asdd-off"; mkdir -p "$ASDD_ON" "$ASDD_OFF"
ff_asdd_fixture "$ASDD_ON" true; ff_asdd_fixture "$ASDD_OFF" false
ASDD_PAYLOAD="$(ff_asdd_big_payload '{"hook_event_name":"Stop","session_id":"drain","cwd":"/tmp"}')"
ff_asdd_drain_probe "$HOOK" "$ASDD_PAYLOAD" "$ASDD_ON" PATH=/nonexistent
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ] && ok "F15 .asdd 設定あり + node 不在（ゲート停止）でも stdin を読み切って無出力 exit 0" || bad "F15 drain（node 不在）: rc=$FF_ASDD_DRAIN_RC out=[$FF_ASDD_DRAIN_OUT]"
if command -v node >/dev/null 2>&1; then
  ff_asdd_drain_probe "$HOOK" "$ASDD_PAYLOAD" "$ASDD_OFF"
  [ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ] && ok "F16 features.hooks=false でも stdin を読み切って無出力 exit 0" || bad "F16 drain（feature 無効）: rc=$FF_ASDD_DRAIN_RC out=[$FF_ASDD_DRAIN_OUT]"
else
  echo "  ○ skip: node が無いため features.hooks=false 経路は未検査"
fi

# 時間の上限（Issue `#3344`）。ls-files だけ 60 秒眠る git を PATH の先頭に置き、ルータが終わらない形を作る。
# 眠る前に自分・親（route.sh）・sleep の pid を残すので、hook の後にどれも生きていないことを直接見る
SLOW_BIN="$TEST_TMP/slow-bin"; SLOW_PIDS="$TEST_TMP/slow.pids"; HOOK_TMP="$TEST_TMP/hook-tmp"
mkdir -p "$SLOW_BIN" "$HOOK_TMP"
printf '#!/usr/bin/env bash\ncase " $* " in\n  *" ls-files "*) sleep 60 & echo "$$ $PPID $!" >> "%s"; wait ;;\nesac\nexec "%s" "$@"\n' "$SLOW_PIDS" "$REAL_GIT" > "$SLOW_BIN/git"
chmod +x "$SLOW_BIN/git"
slow_alive() { # 残した pid のうち 1 つでも生きていれば 0
  local pid
  for pid in $(cat "$SLOW_PIDS" 2>/dev/null); do kill -0 "$pid" 2>/dev/null && return 0; done
  return 1
}
slow_gone_within() { # $1=秒
  local tries=$(($1 * 10))
  while slow_alive; do
    [ "$tries" -gt 0 ] || return 1
    tries=$((tries - 1)); sleep 0.1
  done
}
: > "$SLOW_PIDS"
f17_started=$SECONDS
HOOK_INPUT_DELAY=1.2
run_hook "$(json_ups s17 "$GITFIX")" "PATH=$SLOW_BIN:$PATH" "TMPDIR=$HOOK_TMP"
HOOK_INPUT_DELAY=""
f17_took=$((SECONDS - f17_started))
f17_limit="$(printf '%s\n' "$ERR" | awk '!done && match($0, /[0-9]+\.[0-9]+ 秒/) { print substr($0, RSTART, RLENGTH) + 0; done = 1 }')"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "${ERR#*"(unmeasured)"}" != "$ERR" ] && [ ! -e "$STATE/metrics/sessions/s17.route" ] \
  && [ -z "$(ls -A "$HOOK_TMP")" ] && [ -s "$SLOW_PIDS" ] && [ "$f17_took" -lt 30 ] && slow_gone_within 5; then
  ok "F17 ルータが終わらない回は自分で打ち切り、(unmeasured) を残して route.sh・git・作業用の写しを残さない（${f17_took} 秒）"
else
  bad "F17 時間の上限: rc=$RC out=[$OUT] err=[$ERR] took=${f17_took} pids=[$(tr '\n' ' ' < "$SLOW_PIDS")] 残り=$(slow_alive && echo あり || echo なし) 写し=[$(ls -A "$HOOK_TMP" | tr '\n' ' ')]"
fi
awk -v v="${f17_limit:-0}" 'BEGIN { exit !(v > 0.5 && v <= 3.5) }' \
  && ok "F17a ルータの持ち時間は、入力待ちの 1.2 秒を差し引いた値になる（${f17_limit} 秒）" || bad "F17a 持ち時間: [${f17_limit:-なし}] 秒（期待は 0.5 より大きく 3.5 以下）err=[$ERR]"
for pid in $(cat "$SLOW_PIDS"); do kill -KILL "$pid" 2>/dev/null || true; done

# ホストが先に hook をプロセスグループごと止めた回。見張りは別のグループなので、残ったルータを片付ける。
# 止めた直後にルータが生きていた回だけを採る（先に上限が来た回は前提が崩れているので撮り直す）
# 監督役（route.sh の親）が hook と別のグループにいることも見る。同じグループだと、ルータを起動してから見張りを
# 起動するまでの間に止められた回に、ルータだけが残る（一瞬なので、結果からは見分けられない）
json_ups s18 "$GITFIX" > "$TEST_TMP/s18.json"
supervisor_pgid() { # $1=偽の git の pid → 祖先のうち一番上の route.sh の親が属するグループ
  local pid="$1" parent sup=""
  while [ "${pid:-1}" -gt 1 ]; do
    parent="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')"
    case "$(ps -o args= -p "$pid" 2>/dev/null)" in *"/route.sh --git"*) sup="$parent" ;; esac
    pid="$parent"
  done
  [ -z "$sup" ] || ps -o pgid= -p "$sup" 2>/dev/null | tr -d ' '
}
hook_tmp_empty_within() { # $1=秒
  local tries=$(($1 * 10))
  while [ -n "$(ls -A "$HOOK_TMP")" ]; do [ "$tries" -gt 0 ] || return 1; tries=$((tries - 1)); sleep 0.1; done
}
f18_premise=0
f18_pgid=""
for ((f18_try = 0; f18_try < 3 && f18_premise == 0; f18_try++)); do
  : > "$SLOW_PIDS"
  set -m
  env -u FF_JEV_MODE -u FF_DEV_TOOLKIT_SKIP FF_DEV_TOOLKIT_STATE_DIR="$STATE" WORKFLOW_TIER_BASE=main "PATH=$SLOW_BIN:$PATH" "TMPDIR=$HOOK_TMP" \
    bash "$HOOK" < "$TEST_TMP/s18.json" >/dev/null 2>&1 &
  f18_pid=$!
  set +m
  for ((i = 0; i < 200; i++)); do [ ! -s "$SLOW_PIDS" ] || break; sleep 0.1; done
  f18_pgid="$(supervisor_pgid "$(awk 'NR == 1 { print $1 }' "$SLOW_PIDS")" || true)"
  kill -KILL -- "-$f18_pid" 2>/dev/null || true
  { wait "$f18_pid"; } 2>/dev/null || true
  if [ -s "$SLOW_PIDS" ] && slow_alive; then f18_premise=1; fi
done
if [ "$f18_premise" -eq 1 ] && [ -n "$f18_pgid" ] && [ "$f18_pgid" != "$f18_pid" ] && slow_gone_within 15 && hook_tmp_empty_within 5; then
  ok "F18 hook がグループごと先に止められても、別グループの監督役が残り、route.sh・git・作業用の写しは上限の後に消える"
else
  bad "F18 先に止められた回: 前提=$f18_premise 監督役のグループ=[$f18_pgid]（hook は ${f18_pid}） pids=[$(tr '\n' ' ' < "$SLOW_PIDS")] 残り=$(slow_alive && echo あり || echo なし) 写し=[$(ls -A "$HOOK_TMP" | tr '\n' ' ')]"
fi
for pid in $(cat "$SLOW_PIDS"); do kill -KILL "$pid" 2>/dev/null || true; done

# 時間内に終わった回は、見張りの sleep を残さない
SLEEP_BIN="$TEST_TMP/sleep-bin"; REAL_SLEEP="$(command -v sleep)"
mkdir -p "$SLEEP_BIN"
printf '#!/usr/bin/env bash\necho "$$" >> "%s"\nexec "%s" "$@"\n' "$SLOW_PIDS" "$REAL_SLEEP" > "$SLEEP_BIN/sleep"
printf '#!/usr/bin/env bash\ncase " $* " in *" ls-files "*) "%s" 0.5 ;; esac\nexec "%s" "$@"\n' "$REAL_SLEEP" "$REAL_GIT" > "$SLEEP_BIN/git"
chmod +x "$SLEEP_BIN/sleep" "$SLEEP_BIN/git"
: > "$SLOW_PIDS"
run_hook "$(json_ups s19 "$GITFIX")" "PATH=$SLEEP_BIN:$PATH" "TMPDIR=$HOOK_TMP"
sleep 1
if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ -z "$ERR" ] && [ -s "$STATE/metrics/sessions/s19.route" ] && [ -z "$(ls -A "$HOOK_TMP")" ] \
  && [ -s "$SLOW_PIDS" ] && ! slow_alive; then
  ok "F19 時間内に終わった回は根の答えを記録し、見張りの sleep も作業用の写しも残さない"
else
  bad "F19 時間内の回: rc=$RC out=[$OUT] err=[$ERR] pids=[$(tr '\n' ' ' < "$SLOW_PIDS")] 残り=$(slow_alive && echo あり || echo なし)"
fi
f20_deadline="$(awk -F'[= ]' '!done && /^ROUTE_DEADLINE_MS=[0-9]+/ { print $2; done = 1 }' "$HOOK" | tr -d '\r')"
f20_timeout="$(jq -r '[.hooks[][].hooks[] | select(.command | test("decision-tree\\.sh")) | .timeout] | min // empty' "$HOOKS_JSON" | tr -d '\r')"
if [ -n "$f20_deadline" ] && [ -n "$f20_timeout" ] && [ "$f20_deadline" -lt "$((f20_timeout * 1000))" ]; then
  ok "F20 ルータの上限（起動から ${f20_deadline} ミリ秒）は hooks.json の timeout（${f20_timeout} 秒）より短い"
else
  bad "F20 上限の大小: ROUTE_DEADLINE_MS=[$f20_deadline] timeout=[$f20_timeout]"
fi

# 残り時間が足りない回は、ルータを起動せずに抜ける（起動すると hooks.json の timeout を越える）。上限だけを縮めた複製で測る
SHORT_ROOT="$TEST_TMP/short-root"; mkdir -p "$SHORT_ROOT/hooks" "$SHORT_ROOT/scripts"
cp "$PLUGIN_ROOT/hooks/asdd-hook-gate.sh" "$SHORT_ROOT/hooks/"; cp -R "$PLUGIN_ROOT/scripts/decision-tree" "$PLUGIN_ROOT/scripts/lib" "$SHORT_ROOT/scripts/"
sed 's/^ROUTE_DEADLINE_MS=.*/ROUTE_DEADLINE_MS=50/' "$HOOK" > "$SHORT_ROOT/hooks/decision-tree.sh"
: > "$SLOW_PIDS"
f21_hook="$HOOK"; HOOK="$SHORT_ROOT/hooks/decision-tree.sh"
run_hook "$(json_ups s21 "$GITFIX")" "PATH=$SLOW_BIN:$PATH" "TMPDIR=$HOOK_TMP"
HOOK="$f21_hook"
if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "${ERR#*"(unmeasured) 残り時間が足りない"}" != "$ERR" ] && [ ! -s "$SLOW_PIDS" ] \
  && [ ! -e "$STATE/metrics/sessions/s21.route" ] && [ -z "$(ls -A "$HOOK_TMP")" ]; then
  ok "F21 残り時間が足りない回はルータを起動せず (unmeasured)"
else
  bad "F21 残り時間なし: rc=$RC out=[$OUT] err=[$ERR] pids=[$(tr '\n' ' ' < "$SLOW_PIDS")]"
fi

# 同じセッションの hook が重なっても、互いの写しを消し合わない。後から読む側を git diff HEAD の直前で待たせ、もう 1 本の
# 記録を読み終えてから起こす（写しを共有していると、index が空になって全ファイルが削除扱いになる）。決まった秒数だけ
# 待たせると、混んだ回に順番が入れ替わり、時間切れでもないのに片方の記録を取りこぼす
LAG_BIN="$TEST_TMP/lag-bin"; LAG_MARK="$TEST_TMP/lag.mark"; LAG_GO="$TEST_TMP/lag.go"; mkdir -p "$LAG_BIN"
printf '#!/usr/bin/env bash\ncase " $* " in *" --name-only HEAD "*) ls -ld "$TMPDIR" >> "%s"; n=0; while [ ! -e "%s" ] && [ "$n" -lt 300 ]; do "%s" 0.1; n=$((n + 1)); done ;; esac\nexec "%s" "$@"\n' "$LAG_MARK" "$LAG_GO" "$REAL_SLEEP" "$REAL_GIT" > "$LAG_BIN/git"
chmod +x "$LAG_BIN/git"
json_ups s22 "$GITFIX" > "$TEST_TMP/s22.json"
# やり直しの判定を測るための複製。上限を縮めたもの・延ばしたもの（混雑に左右されない）・写しの置き場をセッションで共有するもの
F22_CUT="$SHORT_ROOT/hooks/f22-cut.sh"; F22_LONG="$SHORT_ROOT/hooks/f22-long.sh"; F22_SHARED="$SHORT_ROOT/hooks/f22-shared.sh"
sed 's/^ROUTE_DEADLINE_MS=.*/ROUTE_DEADLINE_MS=1000/' "$HOOK" > "$F22_CUT"
sed 's/^ROUTE_DEADLINE_MS=.*/ROUTE_DEADLINE_MS=30000/' "$HOOK" > "$F22_LONG"
sed -e 's/ff-decision-tree\.\$\$\.\$RANDOM/ff-decision-tree.${session_id}/' -e 's/umask 077 && mkdir "/umask 077 \&\& mkdir -p "/' "$F22_LONG" > "$F22_SHARED"
F22_SHARED_CUT="$SHORT_ROOT/hooks/f22-shared-cut.sh"; sed 's/^ROUTE_DEADLINE_MS=.*/ROUTE_DEADLINE_MS=50/' "$F22_SHARED" > "$F22_SHARED_CUT"
f22_want="fast	docs-only"
f22_read() { # 記録の経路と理由を出して、記録を消す。記録が無い回は -、中身の無い記録は ?（壊れた記録として扱う）
  local file="$STATE/metrics/sessions/s22.route" value
  [ -e "$file" ] || { echo "-"; return; }
  value="$(cut -f3,4 "$file" 2>/dev/null)"; rm -f "$file"
  printf '%s\n' "${value:-?}"
}
f22_judge() { # late = 時間切れの文言があり、書けた記録はどれも正しい回。記録が壊れた回は、時間切れと重なっても bad にする
  f22_result=bad
  case "$f22_first/$f22_second" in
    "$f22_want/$f22_want") if [ -s "$LAG_MARK" ] && [ -z "$(ls -A "$HOOK_TMP")" ]; then f22_result=ok; fi ;;
    "$f22_want/-" | "-/$f22_want" | "-/-")
      case "$f22_err" in *"秒で終わらないため止めました"* | *"残り時間が足りないためルータを起動しません"*) f22_result=late ;; esac ;;
  esac
}
f22_round() { # $1=hook。1 回分を走らせ、f22_first（先に終わる側）・f22_second（待たせた側）・f22_err・f22_result を置く
  local HOOK="$1" pid i
  rm -f "$LAG_MARK" "$LAG_GO" "$STATE/metrics/sessions/s22.route"
  env -u FF_JEV_MODE -u FF_DEV_TOOLKIT_SKIP FF_DEV_TOOLKIT_STATE_DIR="$STATE" WORKFLOW_TIER_BASE=main "PATH=$LAG_BIN:$PATH" "TMPDIR=$HOOK_TMP" \
    bash "$HOOK" < "$TEST_TMP/s22.json" >/dev/null 2>"$TEST_TMP/s22.err" &
  pid=$!
  # 待たせた側が git diff まで進まずに時間切れで終わった回は、印を待たない。待つ上限は、延ばした複製の 30 秒より長くする
  for ((i = 0; i < 400; i++)); do
    if [ -s "$LAG_MARK" ] || ! kill -0 "$pid" 2>/dev/null; then break; fi
    sleep 0.1
  done
  run_hook "$(json_ups s22 "$GITFIX")" "TMPDIR=$HOOK_TMP"
  f22_first="$(f22_read)"
  # 上限を縮めた複製の回は、起こさずに時間切れまで待たせる
  [ "$HOOK" = "$F22_CUT" ] || : > "$LAG_GO"
  wait "$pid" || true
  f22_second="$(f22_read)"
  f22_err="${ERR}$(cat "$TEST_TMP/s22.err")"
  f22_judge
}
f22_measure() { # $1..=各回の hook（足りない回は最後のものを使う）。late の回だけ、合わせて 3 回まで回す。f22_seq に各回の結果を並べる
  local n
  f22_seq=""
  for n in 1 2 3; do
    f22_round "$1"; f22_seq="${f22_seq:+$f22_seq }$f22_result"
    [ "$f22_result" = late ] || break
    [ $# -le 1 ] || shift
  done
}
# 待たせた側の時間には、もう 1 本の hook の所要も入る。混んだ環境では実物の上限に続けて届かないので、やり直しの回は
# 上限だけを延ばした複製で回す（ここで見るのは写しの消し合いで、上限そのものは F17〜F21 が測る）
f22_measure "$HOOK" "$F22_LONG"
if [ "$f22_result" = ok ]; then
  ok "F22 同じセッションの hook が重なっても、どちらも正しい経路を記録する（各回: ${f22_seq}）"
else
  bad "F22 重なった回（各回: ${f22_seq}。late は時間切れ）: 先=[$f22_first] 後=[$f22_second] err=[$f22_err] 写し=[$(ls -A "$HOOK_TMP" | tr '\n' ' ')]"
fi
case "$(awk 'NR == 1 { print $1 }' "$LAG_MARK" 2>/dev/null)" in
  drwx------*) ok "F22a 作業用の置き場（index の写しが入る）は、ほかの利用者から読めない" ;;
  *) bad "F22a 置き場の権限: [$(head -1 "$LAG_MARK" 2>/dev/null)]" ;;
esac
# F22 のやり直しは、時間切れの回だけに効く
f22_measure "$F22_CUT" "$F22_LONG"
[ "$f22_seq" = "late ok" ] && ok "F22b 1 回目だけ時間切れなら、やり直した回の記録で判定する" || bad "F22b 1 回目だけ時間切れ: 各回=[$f22_seq] 先=[$f22_first] 後=[$f22_second] err=[$f22_err]"
f22_measure "$SHORT_ROOT/hooks/decision-tree.sh"
[ "$f22_seq" = "late late late" ] && ok "F22c 3 回とも時間切れなら、合格にしない" || bad "F22c 3 回とも時間切れ: 各回=[$f22_seq] err=[$f22_err]"
f22_broke() { # 時間切れの回は数えず、最初に壊れた回で止まり、その回の記録が壊れているときだけ 0
  case "$f22_seq" in bad | "late bad" | "late late bad") ;; *) return 1 ;; esac
  # 壊れるのは、ふつうは待たせた側。先に走る側が動いている間に待たせた側の上限が来ると、先に走る側が壊れて、待たせた側は記録なしになる
  case "$f22_first/$f22_second" in "$f22_want/$f22_want" | "$f22_want/-" | "-/$f22_want" | "-/-") return 1 ;; esac
}
f22_measure "$F22_SHARED"
f22_broke && ok "F22d 互いの写しを消して記録が壊れた回は、やり直さずに赤にする（各回: ${f22_seq} 先=[${f22_first}] 後=[${f22_second}]）" \
  || bad "F22d 写しを共有した回: 各回=[$f22_seq] 先=[$f22_first] 後=[$f22_second] err=[$f22_err]"
# 1 回目だけを必ず時間切れにする。上限を 50 ミリ秒にした複製は、ルータを起動せずに抜けるので、混み具合に左右されない
f22_measure "$F22_SHARED_CUT" "$F22_SHARED"
[ "${f22_seq#late }" != "$f22_seq" ] && f22_broke && ok "F22f 写しを共有した回の 1 回目だけ時間切れなら、その後に壊れた回で判定する（各回: ${f22_seq}）" \
  || bad "F22f 写しを共有した回の 1 回目だけ時間切れ: 各回=[$f22_seq] 先=[$f22_first] 後=[$f22_second] err=[$f22_err]"
f22_measure "$F22_SHARED_CUT"; f22_loose=""
if [ "$f22_seq" != "late late late" ] || f22_broke; then f22_loose=" 3 回とも時間切れ=[$f22_seq]"; fi
f22_first="$f22_want"; f22_second="fast	small-diff"
for f22_seq in "" ok "late ok" "bad bad" "bad bad bad" "bad late bad" "late bad bad" "late late late" "late late late bad"; do
  ! f22_broke || f22_loose="$f22_loose [$f22_seq]"
done
[ -z "$f22_loose" ] && ok "F22g 写しを共有した回が 3 回とも時間切れの並びと、壊れた回の後に続きがある並びは、合格にしない" || bad "F22g 合格にした並び:$f22_loose"
f22_seq=bad; f22_loose=""
for f22_pair in "$f22_want/$f22_want" "$f22_want/-" "-/$f22_want" "-/-"; do
  f22_first="${f22_pair%/*}"; f22_second="${f22_pair##*/}"; ! f22_broke || f22_loose="$f22_loose [$f22_pair]"
done
f22_first="fast	small-diff"; f22_second="-"; f22_broke || f22_loose="$f22_loose 先だけが壊れた回を数えない"
[ -z "$f22_loose" ] && ok "F22h 先に走る側だけが壊れた回も壊れた回に数え、どちらの記録も壊れていない回は数えない" || bad "F22h 記録の見分け:$f22_loose"
f22_err="ルータが 4.300 秒で終わらないため止めました"; f22_seq=""
for f22_broken in "full	implementation" ""; do
  f22_first="$f22_want"; [ -z "$f22_broken" ] || f22_broken="t	1	$f22_broken"
  printf '%s' "$f22_broken" > "$STATE/metrics/sessions/s22.route"; f22_second="$(f22_read)"
  f22_judge; f22_seq="${f22_seq:+$f22_seq }$f22_result"
done
[ "$f22_seq" = "bad bad" ] && ok "F22e 違う経路の記録と空の記録は、時間切れと重なっても、やり直しに回さない" || bad "F22e 時間切れと重なった破損: [$f22_seq]"
# 記録の置き場がリポジトリの中にあっても、作業用の写しを変更に数えない
run_hook "$(json_ups s23 "$GITFIX")" "FF_DEV_TOOLKIT_STATE_DIR=$GITFIX/.state"
f23="$(cut -f3,4 "$GITFIX/.state/metrics/sessions/s23.route" 2>/dev/null || true)"; rm -rf "$GITFIX/.state"
[ "$f23" = "fast	docs-only" ] && ok "F23 記録の置き場がリポジトリの中でも、作業用の写しは判定に入らない" || bad "F23 リポジトリの中の置き場: [$f23] err=[$ERR]"

# ============================================================================
echo "decision-tree G: 読み手（effort-report.sh --unreached-leaves）"
run_report() { # [NAME=VALUE ...] -- <args>
  local envs=()
  while [ $# -gt 0 ]; do case "$1" in --) shift; break ;; esac; envs+=("$1"); shift; done
  RC=0
  if [ ${#envs[@]} -gt 0 ]; then OUT="$(env "${envs[@]}" bash "$REPORT" "$@" 2>"$TEST_TMP/report.err")" || RC=$?
  else OUT="$(bash "$REPORT" "$@" 2>"$TEST_TMP/report.err")" || RC=$?; fi
  ERR="$(cat "$TEST_TMP/report.err" 2>/dev/null || true)"
}
run_report FF_DEV_TOOLKIT_STATE_DIR="$TEST_TMP/no-such-state" -- --unreached-leaves
[ "$RC" -eq 0 ] && [ "${OUT#*"(unmeasured)"}" != "$OUT" ] && ok "G1 記録の不在は (unmeasured)（到達 0 件とは言わない）" || bad "G1 記録不在: rc=$RC out=[$OUT] err=[$ERR]"
run_report FF_DEV_TOOLKIT_STATE_DIR="$TEST_TMP/no-such-state" -- --unreached-leaves --format kv
[ "$RC" -eq 0 ] && [ "$(kv leaves_unreached)" = "(unmeasured)" ] && ok "G2 kv でも leaves_unreached=(unmeasured)" || bad "G2 kv 記録不在: rc=$RC out=[$OUT]"
REC="$TEST_TMP/rec"; mkdir -p "$REC/metrics"
now="$(date -u +%s)"; old=$((now - 30 * 86400))
# 8 列目は repo（git-common-dir）。対象 repo は GITFIX で、別 repo の行（/elsewhere/.git）は混ぜない
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  "2026-09-23T00:00:00Z" "$now" 1838 sA skill pre-commit-check transcript "$GITFIX_REPO" \
  "2026-08-24T00:00:00Z" "$old" 1700 sB skill close-issue transcript "$GITFIX_REPO" \
  "2026-09-23T00:00:00Z" "$now" 1838 sA route fast root "$GITFIX_REPO" \
  "2026-09-23T00:00:00Z" "$now" 1838 sZ skill merge-cleanup transcript "/elsewhere/.git" \
  > "$REC/metrics/leaves.tsv"
printf 'broken line\n' >> "$REC/metrics/leaves.tsv"
# 読み手の既定 repo はカレントディレクトリなので、run_report は --repo-dir で対象 repo を固定する
run_report_repo() { run_report "$@" --repo-dir "$GITFIX"; }
run_report_repo FF_DEV_TOOLKIT_STATE_DIR="$REC" -- --unreached-leaves --days 7 --format kv
if [ "$RC" -eq 0 ] && [ "$(kv leaves_records)" = "3" ] && [ "$(kv leaves_in_window)" = "2" ] && [ "$(kv leaves_malformed)" = "1" ]; then
  ok "G3 記録 3 行 / 期間内 2 行 / 読めない行 1 行を件数で出す"
else
  bad "G3 件数: rc=$RC out=[$OUT] err=[$ERR]"
fi
LIST="$(kv leaves_unreached_list)"
if [ "${LIST#*"skill:pre-commit-check"}" = "$LIST" ] && [ "${LIST#*"skill:close-issue"}" != "$LIST" ] && [ "${LIST#*"skill:ace-curate"}" != "$LIST" ]; then
  ok "G4 期間内に到達した葉は列挙から外れ、期間外（30 日前）の到達は数えない"
else
  bad "G4 列挙: [$LIST]"
fi
[ "$(kv leaves_unavailable)" -gt 0 ] && [ "${LIST#*"hook:guard-"}" = "$LIST" ] && [ "${LIST#*"doc:"}" = "$LIST" ] && ok "G5 供給源が未配線の hook / doc の葉は到達 0 に数えず (unavailable) 件数で出す" || bad "G5 hook の葉の扱い: unavailable=$(kv leaves_unavailable) list=[$LIST]"
[ "${LIST#*"skill:merge-cleanup"}" != "$LIST" ] && [ "$(kv repo)" = "$GITFIX_REPO" ] && ok "G5a 別 repo の到達行は採らない（merge-cleanup は対象 repo では到達 0 のまま）" || bad "G5a repo で絞れていない: repo=$(kv repo) list=[$LIST]"
run_report_repo FF_DEV_TOOLKIT_STATE_DIR="$REC" -- --unreached-leaves --days 7
[ "$RC" -eq 0 ] && [ "${OUT#*"読めない行が 1 行"}" != "$OUT" ] && [ "${OUT#*"- skill:close-issue"}" != "$OUT" ] && [ "${OUT#*"既知の残差"}" != "$OUT" ] && ok "G6 text 形式でも読めない行の警告・到達 0 の葉の列挙・既知の残差のヘッダが出る" || bad "G6 text: rc=$RC out=[$OUT]"
run_report_repo FF_DEV_TOOLKIT_STATE_DIR="$REC" -- --unreached-leaves --days 0
[ "$RC" -eq 2 ] && ok "G7 --days 0 は exit 2" || bad "G7 --days 0: rc=$RC"
if [ "$(id -u)" != "0" ]; then
  chmod 000 "$REC/metrics/leaves.tsv"
  run_report_repo FF_DEV_TOOLKIT_STATE_DIR="$REC" -- --unreached-leaves --format kv
  chmod 644 "$REC/metrics/leaves.tsv"
  [ "$RC" -eq 0 ] && [ "$(kv leaves_source)" = "(unmeasured)" ] && [ "$(kv leaves_unreached)" = "(unmeasured)" ] && ok "G8 記録があるのに読めなくても (unmeasured)（0 件の到達にしない）" || bad "G8 読めない記録: rc=$RC out=[$OUT]"
else
  echo "  ○ skip: root 実行のため読み取り不可の記録は作れず G8 は未検査"
fi
run_report_repo -- --unreached-leaves --metrics-dir "$REC/metrics" --days 7 --format kv
[ "$RC" -eq 0 ] && [ "$(kv leaves_records)" = "3" ] && [ "$(kv metrics_dir)" = "$REC/metrics" ] && ok "G9 --metrics-dir で記録の置き場を指定できる（env と同じ読み方）" || bad "G9 --metrics-dir: rc=$RC out=[$OUT]"
run_report FF_DEV_TOOLKIT_STATE_DIR="$REC" -- --unreached-leaves --repo-dir "$TEST_TMP" --format kv
[ "$RC" -eq 0 ] && [ "$(kv repo)" = "(unresolved)" ] && [ "$(kv leaves_unreached)" = "(unmeasured)" ] && ok "G10 --repo-dir が git リポジトリでなければ repo=(unresolved) で (unmeasured)" || bad "G10 repo 不明: rc=$RC out=[$OUT]"
run_report FF_DEV_TOOLKIT_STATE_DIR="$REC" -- --unreached-leaves --issue-metrics 1 --repo-dir "$GITFIX"
[ "$RC" -eq 2 ] && ok "G11 --issue-metrics と --unreached-leaves の同時指定は exit 2" || bad "G11 同時指定: rc=$RC"

# --- H. レビュー経路（scripts/review-route.sh）: 根の答えをレーン構成と完了報告の 1 行へ写す ---
REVIEW_ROUTE_SH="$PLUGIN_ROOT/scripts/review-route.sh"
run_review_route() { # <review-route.sh の引数...>
  RC=0
  OUT="$(env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED -u TYPESAFE_API_KEY -u TYPESAFE_API_KEY_FILE \
    -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
    -u CLAUDECODE -u GROK_AGENT -u CODEX_THREAD_ID -u ANTIGRAVITY_AGENT \
    bash "$REVIEW_ROUTE_SH" "$@" 2>"$TEST_TMP/review-route.err")" || RC=$?
}
assert_review_route() { # <label> <rc> <route> <lanes> <report line>
  if [ "$RC" -eq "$2" ] && [ "$(kv REVIEW_ROUTE)" = "$3" ] && [ "$(kv REVIEW_LANES)" = "$4" ] \
    && [ "$(kv REVIEW_REPORT_LINE)" = "$5" ]; then
    ok "$1"
  else
    bad "$1: rc=$RC route=[$(kv REVIEW_ROUTE)] lanes=[$(kv REVIEW_LANES)] line=[$(kv REVIEW_REPORT_LINE)]"
  fi
}
run_review_route --files docs/a.md docs/b.md --lines 12
assert_review_route "H1 docs のみ → fast（親の直読 + Codex 1 レーン）で、報告行に根拠と行数が出る" \
  0 fast "parent-read+codex:1" "経路: fast（根拠: docs のみ / 12 行）"
run_review_route --files plugins/ff-dev-toolkit/scripts/x.sh --lines 4
assert_review_route "H2 10 行以下の実装 → fast（小さい差分）" \
  0 fast "parent-read+codex:1" "経路: fast（根拠: 小さい差分 / 4 行）"
run_review_route --files plugins/ff-dev-toolkit/scripts/x.sh --lines 40
assert_review_route "H3 実装変更 → full（Codex 1 + Claude 4 観点の 5 レーン）" \
  0 full "codex:1+claude:4" "経路: full（根拠: 実装変更 / 40 行）"
run_review_route --files plugins/ff-dev-toolkit/hooks/hooks.json
assert_review_route "H4 契約 path → full。行数が無い回は「行数不明」" \
  0 full "codex:1+claude:4" "経路: full（根拠: 契約 path plugins/ff-dev-toolkit/hooks/hooks.json / 行数不明）"
: > "$TEST_TMP/empty-files.txt"
run_review_route --files-from "$TEST_TMP/empty-files.txt"
assert_review_route "H5 変更 0 件 → none（ホスト判定）" \
  0 none "host" "経路: none（根拠: 変更 0 件 / 行数不明）"
run_review_route --files x.sh --lines abc
assert_review_route "H6 根が判定不能（exit 2）でも none を出して exit 2（fast / full へ黙って倒さない）" \
  2 none "host" "経路: none（根拠: 判定不能（--lines が整数ではありません: abc） / 行数不明）"
run_review_route --files docs/a.md --lines 3
H_WRAPPED="$(printf '%s\n' "$OUT" | grep '^DT_' || true)"
run_router -- --files docs/a.md --lines 3
if [ -n "$H_WRAPPED" ] && [ "$H_WRAPPED" = "$OUT" ]; then
  ok "H7 根の DT_* 行をバイト同一で通す（経路の判定を再実装しない）"
else
  bad "H7 根の出力と食い違う: wrapped=[$H_WRAPPED] root=[$OUT]"
fi
run_review_route --no-such-flag
[ "$RC" -eq 64 ] && [ -z "$(kv REVIEW_ROUTE)" ] && ok "H8 使い方の誤りは exit 64 で経路を出さない" || bad "H8 使い方の誤り: rc=$RC out=[$OUT]"
# ルータ（決定木の根）が無い配置: 判定不能として none を出して exit 2（ヘッダの契約。黙って止まらない）
H_NOROUTER="$TEST_TMP/h-norouter"
mkdir -p "$H_NOROUTER/scripts" "$H_NOROUTER/.claude-plugin"
cp "$REVIEW_ROUTE_SH" "$H_NOROUTER/scripts/"
cp "$PLUGIN_ROOT/.claude-plugin/plugin.json" "$H_NOROUTER/.claude-plugin/"
RC=0
OUT="$(env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u ANTIGRAVITY_AGENT bash "$H_NOROUTER/scripts/review-route.sh" --files docs/a.md 2>/dev/null)" || RC=$?
assert_review_route "H9 決定木のルータが無い配置でも none / host と判定不能の報告行を出して exit 2" \
  2 none "host" "経路: none（根拠: 判定不能（決定木のルータがありません） / 行数不明）"

# ============================================================================
# Windows の jq.exe（改行を \r\n で出す）でも同じ判定になる（Issue `#2017`）。
# hook は event / session_id / cwd / transcript_path を改行で連結して 1 回の jq で取り出し、
# --check は criteria の keys[] を複数行で受け取る。修正前は event が `UserPromptSubmit\r`
# になって無記録で終わり、--check は option の集合が一致せず赤になっていた。
echo "decision-tree I: CRLF を出す jq でも同じ判定"
CRLF_BIN="$TEST_TMP/crlf-jq-bin"
crlf_rc=0
ff_crlf_jq_shim "$CRLF_BIN" "$(command -v jq)" || crlf_rc=$?
if [ "$crlf_rc" -eq 2 ]; then
  echo "  ○ skip: perl が無いため CRLF の jq を再現できません（この 2 検査は未実行）"
elif [ "$crlf_rc" -ne 0 ]; then
  bad "CRLF の jq シムを作れませんでした（rc=${crlf_rc}）"
else
  SAVED_PATH="$PATH"
  PATH="$CRLF_BIN:$PATH"
  run_check "$TREE" "$PLUGIN_ROOT"
  PATH="$SAVED_PATH"
  if [ "$RC" -eq 0 ]; then
    ok "I1 CRLF の jq でも、実 tree の静的検査（criteria fixture との照合を含む）が通る"
  else
    bad "I1 CRLF の jq で実 tree の静的検査が赤: rc=$RC err=[$ERR]"
  fi
  STATE="$TEST_TMP/state-crlf"
  rm -rf "$STATE"
  run_hook "$(json_ups crlf1 "$GITFIX")" "PATH=$CRLF_BIN:$PATH"
  crlf_route="$(awk -F'\t' 'NR == 1 { print $3 }' "$STATE/metrics/sessions/crlf1.route" 2>/dev/null || true)"
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "$crlf_route" = "fast" ]; then
    ok "I2 CRLF の jq でも、UserPromptSubmit は根の答え（fast）をセッション記録へ置く"
  else
    bad "I2 CRLF の jq で UserPromptSubmit が記録しない: rc=$RC out=[$OUT] err=[$ERR] route=[$crlf_route]"
  fi
fi

# ============================================================================
# here-document を作れない環境。静的固定は常に走る。sandbox は bwrap が再現できたときだけ。
echo "decision-tree J: here-document を作れない環境でも経路とセキュリティ分類を決める"
# `<<` は here-document と here-string の両方を含む（算術の左シフトも巻き込むが、route.sh では使わない）。
# J2 が通す review-route.sh も同じ sandbox で走るので一緒に見る
for _dt2417_f in "$ROUTER" "$PLUGIN_ROOT/scripts/review-route.sh"; do
  if [ ! -r "$_dt2417_f" ]; then
    bad "J0 検査対象を読めません: ${_dt2417_f}"
    continue
  fi
  _dt2417_ops="$(awk '
    {
      s = $0
      sub(/^[[:space:]]+/, "", s)
      if (s ~ /^#/) next
      if (index($0, "<<") > 0) print NR ": " $0
    }
  ' "$_dt2417_f")"
  if [ -z "$_dt2417_ops" ]; then
    ok "J0 ${_dt2417_f##*/} の非コメント行に \`<<\`（here-document / here-string）が無い"
  else
    bad "J0 ${_dt2417_f##*/} が一時ファイルを作る演算子に頼っている: ${_dt2417_ops}"
  fi
done

DT2417_FIX_MOUNT=""
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd -P)"
if ! command -v bwrap >/dev/null 2>&1; then
  echo "  ○ skip: bwrap が無いため sandbox 上の経路判定は未検査（J0 の静的固定は実施済み）"
# bwrap の tmpfs が /tmp を覆うので、J4 の git fixture は /tmp の外（リポジトリの親）に置く。
# 親は兄弟 worktree と共有されるので、実行ごとに一意の名前で作り、cleanup はその実体だけを消す
elif ! DT2417_FIX_MOUNT="$(mktemp -d "$(dirname "$REPO_ROOT")/ff-dt-2417-fixture.XXXXXX")"; then
  DT2417_FIX_MOUNT=""
  echo "  ○ skip: sandbox 用 fixture をリポジトリの親に作れない（$(dirname "$REPO_ROOT")）ため sandbox 上の経路判定は未検査"
else
  DT2417_BWRAP=(bwrap --dev-bind / / --tmpfs /tmp --remount-ro /tmp --tmpfs /var/tmp --remount-ro /var/tmp)
  if [ -d /usr/tmp ]; then
    DT2417_BWRAP+=(--tmpfs /usr/tmp --remount-ro /usr/tmp)
  fi
  DT2417_BWRAP+=(
    --ro-bind "$REPO_ROOT" "$REPO_ROOT"
    --bind "$DT2417_FIX_MOUNT" "$DT2417_FIX_MOUNT" --remount-ro "$DT2417_FIX_MOUNT"
    --setenv TMPDIR /tmp --setenv BASH_COMPAT 50 --die-with-parent
  )
  for _v in FF_JEV_MODE FF_JEV_POINTS FF_JEV_ENABLED FF_DEV_TOOLKIT_ROOT CLAUDE_PLUGIN_ROOT \
    GROK_PLUGIN_ROOT CLAUDECODE GROK_AGENT CODEX_THREAD_ID CODEX_HOME ANTIGRAVITY_AGENT MULTI_AGENT_CONFIG \
    MULTI_AGENT_SECURITY_GLOB MULTI_AGENT_SECURITY_GLOB_EXTRA MULTI_AGENT_SECURITY_REVIEW \
    WORKFLOW_TIER_BASE TYPESAFE_API_KEY TYPESAFE_API_KEY_FILE SHELLOPTS BASHOPTS; do
    DT2417_BWRAP+=(--unsetenv "$_v")
  done
  dt2417_run() { # <chdir> <cmd> [args...]
    local chdir="$1"
    shift
    SANDBOX_RC=0
    SANDBOX_OUT="$("${DT2417_BWRAP[@]}" --chdir "$chdir" -- "$@" 2>"$TEST_TMP/dt2417.err")" || SANDBOX_RC=$?
    SANDBOX_ERR="$(cat "$TEST_TMP/dt2417.err" 2>/dev/null || true)"
  }
  dt2417_kv() { printf '%s\n' "$SANDBOX_OUT" | awk -F= -v k="$1" '!done && $1 == k { sub(/^[^=]*=/, ""); print; done = 1 }'; }
  probe_rc=0
  probe_err="$("${DT2417_BWRAP[@]}" --chdir "$REPO_ROOT" -- bash -c 'cat <<EOF
probe
EOF
' 2>&1)" || probe_rc=$?
  if [ "${probe_err#*"bwrap:"}" != "$probe_err" ] \
    && [ "${probe_err#*"cannot create temp file for here-document"}" = "$probe_err" ]; then
    _probe_head="$(printf '%s\n' "$probe_err" | awk '!done && NF { print; done = 1 }')"
    echo "  ○ skip: bwrap を起動できない（${_probe_head}）。sandbox 上の経路判定は未検査"
  elif [ "${probe_err#*"cannot create temp file for here-document"}" = "$probe_err" ]; then
    bad "J-probe here-document の一時ファイル失敗を再現できない（検査が空振りする）: [${probe_err}]"
  else
    ok "J-probe sandbox で here-document の一時ファイルを作れない"
    dt2417_run "$REPO_ROOT" bash "$ROUTER" --files docs/a.md src/auth/login.ts --lines 20
    if [ "$SANDBOX_RC" -eq 0 ] && [ "$(dt2417_kv DT_ROUTE)" = "full" ] \
      && [ "$(dt2417_kv DT_REASON)" = "implementation" ] && [ "$(dt2417_kv DT_FILES)" = "2" ] \
      && [ "$(dt2417_kv DT_LINES)" = "20" ] && [ "$(dt2417_kv DT_SECURITY)" = "yes" ] \
      && [ "$(dt2417_kv DT_SECURITY_EVIDENCE)" = "src/auth/login.ts" ]; then
      ok "J1 sandbox でも変更ファイルを読み切り full / security yes（根拠 src/auth/login.ts）"
    else
      bad "J1 sandbox の --files: rc=${SANDBOX_RC} route=[$(dt2417_kv DT_ROUTE)] reason=[$(dt2417_kv DT_REASON)] files=[$(dt2417_kv DT_FILES)] lines=[$(dt2417_kv DT_LINES)] sec=[$(dt2417_kv DT_SECURITY)] ev=[$(dt2417_kv DT_SECURITY_EVIDENCE)] err=[${SANDBOX_ERR}]"
    fi
    if [ "${SANDBOX_ERR#*"cannot create temp file for here-document"}" = "$SANDBOX_ERR" ]; then
      ok "J1b --files の stderr に一時ファイル失敗が無い"
    else
      bad "J1b --files が一時ファイルを要求した: [${SANDBOX_ERR}]"
    fi
    dt2417_run "$REPO_ROOT" env CLAUDECODE=1 bash "$PLUGIN_ROOT/scripts/review-route.sh" --files docs/a.md src/auth/login.ts --lines 20
    _sec_line="$(dt2417_kv REVIEW_SECURITY_REPORT_LINE)"
    if [ "$SANDBOX_RC" -eq 0 ] && [ "$(dt2417_kv REVIEW_ROUTE)" = "full" ] \
      && [ "$(dt2417_kv REVIEW_LANES)" = "codex:1+claude:4" ] \
      && [ "$(dt2417_kv REVIEW_REPORT_LINE)" = "経路: full（根拠: 実装変更 / 20 行）" ] \
      && [ "$(dt2417_kv REVIEW_SECURITY_SENSITIVE)" = "yes" ] \
      && [ "$(dt2417_kv REVIEW_SECURITY_EVIDENCE)" = "src/auth/login.ts" ] \
      && [ "$(dt2417_kv REVIEW_SECURITY_GATE)" = "security-review" ] \
      && [ "$(dt2417_kv REVIEW_SECURITY_BASE_CHECK)" = "unchecked" ] \
      && [ "${_sec_line#*"src/auth/login.ts"}" != "$_sec_line" ]; then
      ok "J2 review-route は sandbox でも full と security-review（根拠 path 付き）"
    else
      bad "J2 review-route: rc=${SANDBOX_RC} route=[$(dt2417_kv REVIEW_ROUTE)] lanes=[$(dt2417_kv REVIEW_LANES)] line=[$(dt2417_kv REVIEW_REPORT_LINE)] sec=[$(dt2417_kv REVIEW_SECURITY_SENSITIVE)] gate=[$(dt2417_kv REVIEW_SECURITY_GATE)] base=[$(dt2417_kv REVIEW_SECURITY_BASE_CHECK)] report=[${_sec_line}] err=[${SANDBOX_ERR}]"
    fi
    _host_check="$(bash "$ROUTER" --check 2>/dev/null || true)"
    dt2417_run "$REPO_ROOT" bash "$ROUTER" --check
    if [ "$SANDBOX_RC" -eq 0 ] && [ "$SANDBOX_OUT" = "$_host_check" ] \
      && [ "${SANDBOX_ERR#*"cannot create temp file for here-document"}" = "$SANDBOX_ERR" ]; then
      ok "J3 sandbox の --check は通常環境と同じ成功要約で、一時ファイル失敗を出さない"
    else
      bad "J3 sandbox の --check: rc=${SANDBOX_RC} out=[${SANDBOX_OUT}] err=[${SANDBOX_ERR}]"
    fi
    SB_REPO="$DT2417_FIX_MOUNT/repo"
    j4_ready=0
    if ff_git_fixture_init "$SB_REPO" >/dev/null \
      && git -C "$SB_REPO" checkout -q -b base \
      && mkdir -p "$SB_REPO/docs" \
      && printf 'a\n' > "$SB_REPO/docs/a.md" \
      && git -C "$SB_REPO" add . \
      && git -C "$SB_REPO" commit -q -m init \
      && git -C "$SB_REPO" checkout -q -b 'feature/#2417-sandbox'; then
      awk 'BEGIN { for (i = 1; i <= 30; i++) print "line " i }' > "$SB_REPO/new.py"
      j4_ready=1
    else
      bad "J4 sandbox 用の git fixture を作れません"
    fi
    if [ "$j4_ready" -eq 1 ]; then
      dt2417_run "$SB_REPO" bash "$ROUTER" --base base
      if [ "$SANDBOX_RC" -eq 0 ] && [ "$(dt2417_kv DT_ROUTE)" = "full" ] \
        && [ "$(dt2417_kv DT_REASON)" = "implementation" ] && [ "$(dt2417_kv DT_FILES)" = "1" ] \
        && [ "$(dt2417_kv DT_LINES)" = "30" ] && [ "$(dt2417_kv DT_SECURITY)" = "no" ] \
        && [ "${SANDBOX_ERR#*"cannot create temp file for here-document"}" = "$SANDBOX_ERR" ]; then
        ok "J4 sandbox の untracked 30 行は行数に入り full（小差分・判定不能へ倒れない）"
      else
        bad "J4 sandbox の git: rc=${SANDBOX_RC} route=[$(dt2417_kv DT_ROUTE)] reason=[$(dt2417_kv DT_REASON)] files=[$(dt2417_kv DT_FILES)] lines=[$(dt2417_kv DT_LINES)] sec=[$(dt2417_kv DT_SECURITY)] err=[${SANDBOX_ERR}]"
      fi
    fi
    dt2417_run "$REPO_ROOT" bash "$ROUTER" --files docs/a.md --lines 3
    if [ "$SANDBOX_RC" -eq 0 ] && [ "$(dt2417_kv DT_ROUTE)" = "fast" ] \
      && [ "$(dt2417_kv DT_REASON)" = "docs-only" ] && [ "$(dt2417_kv DT_SECURITY)" = "no" ]; then
      ok "J5 sandbox の docs のみは fast / security no"
    else
      bad "J5 sandbox の docs: rc=${SANDBOX_RC} route=[$(dt2417_kv DT_ROUTE)] reason=[$(dt2417_kv DT_REASON)] sec=[$(dt2417_kv DT_SECURITY)] err=[${SANDBOX_ERR}]"
    fi
  fi
fi

echo ""
if [ "$FAIL" -gt 0 ]; then
  echo "✗ decision-tree verify: $FAIL 件失敗（$PASS 件 pass）" >&2
  REACHED_END=1
  exit 1
fi
REACHED_END=1
echo "✓ decision-tree verify: 全 $PASS 件 pass"
