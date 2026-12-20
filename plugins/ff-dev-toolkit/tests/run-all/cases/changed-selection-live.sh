# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する

# case 47 の fixture が組めない回は、ファイルの構成だけ照合する。
if [ "$_chg_live_ready" -eq 0 ]; then
  return 0
fi
# 47-P: 実物の名簿の整合。束の全要素が既定一覧に 1 回だけ登録されていて実体があること、ADR-095
# 決定 2 が名指す束の核（9 suite）が束から外れていないこと、2 種類の契約面の名簿が重ならず、
# 所属が名前で固定されていることを、run-all.sh の配列から読んで確かめる（読めた要素が 0 件なら
# 空振りとして赤）。
_chg_default_names="$(awk '
  /^  SCRIPTS=\($/ { on = 1; next }
  on && /^  \)$/ { exit }
  on && match($0, /"\$SCRIPT_DIR\/[^\/"]+\/verify\.sh"/) {
    s = substr($0, RSTART, RLENGTH)
    sub(/^"\$SCRIPT_DIR\//, "", s)
    sub(/\/verify\.sh"$/, "", s)
    print s
  }
' "$RUNNER")"
_chg_p_n=0
_chg_p_bad=""
while IFS= read -r _chg_b; do
  [ -n "$_chg_b" ] || continue
  _chg_p_n=$((_chg_p_n + 1))
  if [ ! -f "$TESTS_DIR/$_chg_b/verify.sh" ] \
    || [ "$(printf '%s\n' "$_chg_default_names" | grep -cxF -- "$_chg_b")" -ne 1 ]; then
    _chg_p_bad="${_chg_p_bad:+${_chg_p_bad} }${_chg_b}"
  fi
done <<CHG_BUNDLE
$_chg_doc_suites
CHG_BUNDLE
if [ "$_chg_p_n" -ge 1 ] && [ -z "$_chg_p_bad" ]; then
  ok "47-P: 実物の束の ${_chg_p_n} 要素はすべて既定一覧に 1 回だけ登録され、verify.sh の実体がある"
else
  bad "47-P: 実物の束が既定一覧と対応しない（読めた要素 ${_chg_p_n} 件 / 対応しない: ${_chg_p_bad:-なし}。0 件なら配列の書式変更で空振り）"
fi
if [ "$(printf '%s\n' "$_chg_doc_suites" | grep -c .)" -eq "$(printf '%s\n' "$_chg_doc_suites" | grep . | sort -u | grep -c .)" ]; then
  ok "47-P: 実物の束に同じ名前の重複が無い"
else
  bad "47-P: 実物の束に同じ名前が重複している（重複は実行時に全件フォールバックになる）"
fi
_chg_p_missing=""
for _chg_core in docs-gates section-ref-existence host-route-parity markdownlint \
  sync-forbidden-patterns skill-count-consistency shared-version-convergence changelog-fragments; do
  if [ "$(printf '%s\n' "$_chg_doc_suites" | grep -cxF -- "$_chg_core")" -ne 1 ]; then
    _chg_p_missing="${_chg_p_missing:+${_chg_p_missing} }${_chg_core}"
  fi
done
if [ -z "$_chg_p_missing" ]; then
  ok "47-P: 束の核（ADR-095 決定 2 / ADR-099 が名指す 8 suite）が束に残っている"
else
  bad "47-P: 束の核が束から外れている: ${_chg_p_missing}（外すなら ADR-095 決定 2 を改める）"
fi
_chg_p_overlap=""
while IFS= read -r _chg_b; do
  [ -n "$_chg_b" ] || continue
  if [ "$(printf '%s\n%s\n' "$_chg_plugin_list" "$_chg_repo_list" | grep -cxF -- "$_chg_b")" -ne 0 ]; then
    _chg_p_overlap="${_chg_p_overlap:+${_chg_p_overlap} }${_chg_b}"
  fi
done <<CHG_DOC_PATHS
$_chg_doc_plugin_list
$_chg_doc_repo_list
CHG_DOC_PATHS
if [ -z "$_chg_p_overlap" ] && [ "$_chg_m_n" -ge 2 ]; then
  ok "47-P: 文書契約面の名簿と実行基盤の契約面の名簿は重ならない"
else
  bad "47-P: 2 種類の契約面の名簿が重なっているか、文書契約面の名簿を読めない（重なり: ${_chg_p_overlap:-なし} / 読めた要素 ${_chg_m_n} 件）"
fi

# 2 種類の名簿の所属を名前で固定する（件数だけの照合では、実行基盤の要素を文書側へ移す・文書側の
# 要素を別名へ置き換える変更が、件数を保ったまま通る）。文書側は名簿の全体を固定し、足すときは
# この検査も変える。実行基盤側は、文書側へ移ると少なく回す側へ倒れる要素が残っていることを見る。
_chg_p_doc_set="$(printf '%s\n%s\n' "$_chg_doc_plugin_list" "$_chg_doc_repo_list" | grep . | sort | tr '\n' ' ')"
if [ "$_chg_p_doc_set" = "AGENTS.md docs-template/ " ]; then
  ok "47-P: 文書契約面の名簿は docs-template/ と root の単一入口 AGENTS.md だけ（足すときは ADR-095 / ADR-099 とこの検査を改める）"
else
  bad "47-P: 文書契約面の名簿が想定と違う: [${_chg_p_doc_set}]"
fi
_chg_p_suffixes="$(_chg_list CHANGED_DOC_FILE_SUFFIXES | tr '\n' ' ')"
if [ "$_chg_p_suffixes" = ".md " ]; then
  ok "47-P: 文書として扱う拡張子は .md だけ（配布テンプレート配下の実行コード・設定は全件へ倒れる）"
else
  bad "47-P: 文書として扱う拡張子の名簿が想定と違う: [${_chg_p_suffixes}]"
fi
_chg_p_full_missing=""
for _chg_core in "tests/changed-select/" "hooks/guard-credential-output.sh" "hooks/guard-checkout-restore.sh" "hooks/hooks.json" "mcp/package.json" "mcp/package-lock.json"; do
  if [ "$(printf '%s\n' "$_chg_plugin_list" | grep -cxF -- "$_chg_core")" -ne 1 ]; then
    _chg_p_full_missing="${_chg_p_full_missing:+${_chg_p_full_missing} }${_chg_core}"
  fi
done
# ランナーと共有 lib は名簿に載せない（Issue `#3006`。ADR-096）: ランナーはブラックボックスとして
# 自身の suite と参照する suite を、共有 lib は利用側の逆引きで利用側を選ぶ。名簿へ戻すと、run-all.sh や
# tests/lib に触れる PR がまた全件へ倒れる（評価集合の 60 本中 28 本が全件で、うち 19 本はランナーか
# tests/lib だけが理由だった）。tests/lib のシェル以外は CHANGED_FULL_PLUGIN_NONSHELL_DIRS で全件へ倒す。
_chg_p_full_extra=""
for _chg_core in "tests/run-all.sh" "tests/lib/"; do
  if [ "$(printf '%s\n' "$_chg_plugin_list" | grep -cxF -- "$_chg_core")" -ne 0 ]; then
    _chg_p_full_extra="${_chg_p_full_extra:+${_chg_p_full_extra} }${_chg_core}"
  fi
done
if [ "$(_chg_list CHANGED_FULL_PLUGIN_NONSHELL_DIRS | tr '\n' ' ')" = "tests/lib/ " ]; then
  ok "47-P: tests/lib のシェル以外を全件へ倒す名簿は tests/lib/ だけ"
else
  bad "47-P: シェル以外を全件へ倒す名簿が想定と違う: [$(_chg_list CHANGED_FULL_PLUGIN_NONSHELL_DIRS | tr '\n' ' ')]（0 件なら配列の書式変更で空振り）"
fi
if [ -z "$_chg_p_full_extra" ]; then
  ok "47-P: ランナーと共有 lib は実行基盤の契約面の名簿に載っていない（ブラックボックス・利用側の逆引きで選ぶ）"
else
  bad "47-P: ランナー・共有 lib が実行基盤の契約面の名簿に戻っている: ${_chg_p_full_extra}（ブラックボックス化を戻すなら ADR とこの検査を改める）"
fi
for _chg_core in ".github/workflows/" ".github/actions/" "scripts/release-dev-toolkit.sh" "scripts/sync-dev-toolkit-to-public.sh"; do
  if [ "$(printf '%s\n' "$_chg_repo_list" | grep -cxF -- "$_chg_core")" -ne 1 ]; then
    _chg_p_full_missing="${_chg_p_full_missing:+${_chg_p_full_missing} }${_chg_core}"
  fi
done
if [ -z "$_chg_p_full_missing" ]; then
  ok "47-P: 実行基盤の契約面の名簿に、選択の仕組み・hook 登録・共有依存・CI 定義が残っている"
else
  bad "47-P: 実行基盤の契約面の名簿から外れている要素がある: ${_chg_p_full_missing}"
fi

# 選択に入れない suite の名簿（47-S）の整合。名簿は公開検査だけで、既定一覧に 1 回だけ登録されて
# いること、束と重ならないこと、ランナーの「常に skip する」条件が suite 側の先頭の分岐と同じ字面で、
# その分岐が無条件に suite ごと skip して終わることを、実物から読んで確かめる。suite 側が run-all
# から回るようになったら（分岐の削除・条件の変更）、名簿から外さないと検査を黙って落とすので赤にする。
_chg_never_list="$(_chg_list CHANGED_NEVER_RUN_SUITES | tr '\n' ' ')"
if [ "$_chg_never_list" = "public-layout " ]; then
  ok "47-P: 選択に入れない suite の名簿は public-layout だけ（足すときは ADR-095 とこの検査を改める）"
else
  bad "47-P: 選択に入れない suite の名簿が想定と違う: [${_chg_never_list}]（0 件なら配列の書式変更で空振り）"
fi
if [ -f "$TESTS_DIR/public-layout/verify.sh" ] \
  && [ "$(printf '%s\n' "$_chg_default_names" | grep -cxF -- "public-layout")" -eq 1 ]; then
  ok "47-P: 選択に入れない suite は既定一覧に 1 回だけ登録され、verify.sh の実体がある"
else
  bad "47-P: 選択に入れない suite が既定一覧と対応しない（public-layout の登録か実体が無い）"
fi
if [ "$(printf '%s\n' "$_chg_doc_suites" | grep -cxF -- "public-layout")" -eq 0 ]; then
  ok "47-P: 選択に入れない suite は文書横断 suite の束に入っていない"
else
  bad "47-P: 選択に入れない suite が文書横断 suite の束に入っている（文書契約面の変更が毎回全件へ倒れる）"
fi
# shellcheck disable=SC2016
_chg_never_cond='if [[ "${FF_RUN_PUBLIC_LAYOUT:-}" != "1" && -z "${FF_PUBLIC_LAYOUT_SUITES:-}" ]]; then'
_chg_never_suite_n="$(grep -cxF -- "$_chg_never_cond" "$TESTS_DIR/public-layout/verify.sh")"
_chg_never_runner_n="$(grep -cF -- "$_chg_never_cond" "$RUNNER")"
if [ "$_chg_never_suite_n" -eq 1 ] && [ "$_chg_never_runner_n" -eq 1 ]; then
  ok "47-P: ランナーの「常に skip する」条件は、公開検査の先頭の分岐と同じ字面（どちらも 1 箇所）"
else
  bad "47-P: 「常に skip する」条件の字面が食い違う（公開検査 ${_chg_never_suite_n} 箇所 / ランナー ${_chg_never_runner_n} 箇所。条件を変えたら両方とこの検査を合わせる）"
fi
# 分岐の中身: 次の行が suite ごとの skip 理由行で、その次の行が exit 0（検査を 1 件も実行せずに終わる）。
if awk -v cond="$_chg_never_cond" '
    $0 == cond { on = NR; next }
    on && NR == on + 1 { if ($0 ~ /^  echo "○ skip: /) skip_line = 1; next }
    on && NR == on + 2 { if ($0 == "  exit 0") exit_line = 1; exit }
    END { exit (skip_line && exit_line) ? 0 : 1 }
  ' "$TESTS_DIR/public-layout/verify.sh"; then
  ok "47-P: 公開検査は、明示起動の指定が無い回に検査を 1 件も実行せず suite ごと skip して終わる"
else
  bad "47-P: 公開検査の先頭の分岐が「skip 理由行 → exit 0」ではない（run-all から回るようになったなら CHANGED_NEVER_RUN_SUITES から外す）"
fi
# その分岐が、行頭の if としては suite の最初であること。手前へ if の分岐を足すと、明示起動の指定が
# 無い回にも走る検査ができ、変更ベースの選択からはそれが黙って落ちる（1 行の検査や case など、行頭の
# if 以外の形で手前へ足された検査までは、この照合は拾わない）。
if [ "$(grep -m 1 '^if ' "$TESTS_DIR/public-layout/verify.sh")" = "$_chg_never_cond" ]; then
  ok "47-P: 公開検査の「常に skip する」分岐は、行頭の if として suite の最初"
else
  bad "47-P: 公開検査の最初の if が「常に skip する」分岐ではない（手前に if の分岐があるなら、その検査は変更ベースの選択から落ちる）"
fi
# suite-cases-end: changed-selection-live.sh
