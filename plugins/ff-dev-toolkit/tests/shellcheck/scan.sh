# shellcheck shell=bash
#
# scan.sh — shell スクリプトの静的検査の本体。tests/shellcheck/verify.sh（区画 1）と
# tests/shellcheck-part2/verify.sh（区画 2）が SC_PART を決めて source する（単体では実行しない）。
# 設計の説明は tests/shellcheck/verify.sh のヘッダ。
#
# ## 区画の割り当て
#
#   対象をバイト数の大きい順（同じなら git ls-files の順）に並べ、バイト数の累計が SC_SHARE1 対
#   SC_SHARE2 に近づく側の区画へ 1 件ずつ入れる。4 対 3 は時間予算の上限の比（区画 1 は基線の 241 秒、
#   区画 2 は新設 suite の 180 秒）に合わせてある。並び順の位置で割ると、走査の重い大きなファイルが
#   片方へ偏る。割り当ての名簿は持たない。どちらの suite も対象集合の全体を毎回割り当て、全対象がちょうど 1 区画に入ること・
#   各区画が空でないこと・両区画の suite が実在して同じ依存を宣言していることを確かめる。割り当てられない回は赤。
#
# ## `-x`（source の追跡）を付ける理由
#
#   `-x` 無しの shellcheck は、同じ呼び出しに渡したファイルだけを source 先として追跡する。分割すると
#   相手の区画に入った source 先が追えなくなり、source 先の定義に依存する指摘（error では SC2218）が
#   割り当て次第で消える。`-x` なら渡した一覧に依存しない。fixtures/follow-caller.bash で固定する。
#   0.9.0 と 0.10.0 は `-x` を付けても source 先の定義との前後関係を見ない（1 ファイルに書けば SC2218 を出す。
#   Issue `#3365`）。そこで `-x` が効いているかは SC1091（source 先を追えない。info）の有無で見て、
#   SC2218 が出ないことは、この 2 つの版に限って版の違いとして受ける。

set -euo pipefail

case "${SC_PART:-}" in
  1 | 2) ;;
  *) echo "✗ SC_PART（区画番号 1 / 2）が不正です: [${SC_PART:-}]" >&2; exit 1 ;;
esac
SC_SHARE1=4
SC_SHARE2=3

SCAN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
TESTS_DIR="${SCAN_DIR%/*}"
FIXTURES="$SCAN_DIR/fixtures"
BAD_FIXTURE="$FIXTURES/bad-directive.bash"
GOOD_FIXTURE="$FIXTURES/good-directive.bash"
FOLLOW_FIXTURE="$FIXTURES/follow-caller.bash"
FOLLOW_DEFS="$FIXTURES/follow-defs.bash"

# ゲートが赤にする重大度。ヘッダ「重大度の線引き」と対で運用する。
GATE_SEVERITY=error

REPO_ROOT="$(git -C "$SCAN_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "$REPO_ROOT" ]]; then
  echo "✗ リポジトリルートを解決できません（git rev-parse 失敗）— 横断検査を実行できません" >&2
  exit 1
fi

for f in "$BAD_FIXTURE" "$GOOD_FIXTURE" "$FOLLOW_FIXTURE" "$FOLLOW_DEFS"; do
  [[ -s "$f" ]] || { echo "✗ 検出力 fixture が見つからないか空です: $f" >&2; exit 1; }
done

cd "$REPO_ROOT"

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

SC_OUT=""
SC_RC=0

# 利用者の設定（環境変数 SHELLCHECK_OPTS と、`--norc` で止める .shellcheckrc）を読まない。追跡の有無や
# 無視する指摘の番号が検査の外から変わると、この suite の合否がマシンごとに変わる。
unset SHELLCHECK_OPTS

# 判定に使う shellcheck の起動口。fixture 走査も横断走査もここを通す（ACE-717-1）。例外は、`-x` を外した
# 対照を取る 1 回だけ。
# $1: 重大度 / 残り: 検査対象ファイル
sc_scan() {
  local severity="$1"
  shift
  set +e
  SC_OUT="$(shellcheck --norc -x --severity="$severity" --format=gcc "$@" 2>&1)"
  SC_RC=$?
  set -e
}

# 終了コードの規約は 0=指摘なし / 1=指摘あり。2（ファイルを開けない）や
# 4（オプション不正）は「検査が成立していない」ので、緑にも赤（指摘あり）にも
# 寄せずに専用の失敗として名指しする。
sc_rc_is_valid() {
  [[ "$SC_RC" -eq 0 || "$SC_RC" -eq 1 ]]
}

# 直近の shellcheck 出力に固定文字列 $1 が現れるか。`grep -q` は使わない: マッチ時点で
# 終了して上流の printf を SIGPIPE で殺し、pipefail のもとでマッチが「不一致」へ
# 反転する。`grep -c` は入力を最後まで読むのでその反転が起きない（run-all の
# case 10 が再混入を見張っている）。
sc_out_has() {
  [[ "$(printf '%s\n' "$SC_OUT" | grep -cF -- "$1")" -gt 0 ]]
}

echo "== 検出力: 不正な抑制ディレクティブ（fixture） =="

# 期待行番号は fixture から導出する（直書きすると fixture 編集で静かに腐る）。
BAD_LINE="$(grep -n -F -- 'disable=SC2254 --' "$BAD_FIXTURE" | cut -d: -f1 | tail -n 1 || true)"
sc_scan "$GATE_SEVERITY" "$BAD_FIXTURE"

if ! sc_rc_is_valid; then
  bad "不正ディレクティブ fixture の検査が成立していない（shellcheck rc=${SC_RC}）"
  bad "出力がファイル名と行番号を名指しする（rc 異常のため判定不能）"
  bad "出力にディレクティブのパース不能（SC1073）が含まれる（rc 異常のため判定不能）"
  { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
else
  if [[ "$SC_RC" -eq 1 ]]; then
    ok "不正な抑制ディレクティブ（\`-- 理由\` 形式）で赤くなる"
  else
    bad "不正な抑制ディレクティブを検出できない（rc=0 で緑になった）— ゲートが空振りしている"
  fi

  if [[ -n "$BAD_LINE" ]] && sc_out_has "bad-directive.bash:${BAD_LINE}:"; then
    ok "出力がファイルと行を名指しする（bad-directive.bash:${BAD_LINE}）"
  else
    bad "出力がファイルと行を名指ししない（期待行: ${BAD_LINE:-抽出失敗}）"
    { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
  fi

  if sc_out_has '[SC1073]'; then
    ok "ディレクティブのパース不能（SC1073）として報告される"
  else
    bad "SC1073 が報告されない — 検出理由が Issue \`#530\` の欠陥クラスと違う"
    { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
  fi
fi

echo
echo "== 重大度の線引き: 正しいディレクティブ + error 未満の指摘（fixture） =="

sc_scan "$GATE_SEVERITY" "$GOOD_FIXTURE"
if sc_rc_is_valid && [[ "$SC_RC" -eq 0 && -z "$SC_OUT" ]]; then
  ok "正しい形のディレクティブ（\`# 理由\` 形式）は error 重大度で緑"
else
  bad "正しい形のディレクティブが error 重大度で赤くなる（rc=${SC_RC}）— 過剰検出"
  { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
fi

sc_scan warning "$GOOD_FIXTURE"
if sc_rc_is_valid && [[ "$SC_RC" -eq 1 && -n "$SC_OUT" ]]; then
  ok "同じ fixture は warning 重大度では指摘がある（緑は線引きの結果であって空ではない）"
else
  bad "green pin の fixture が warning 重大度でも無指摘（rc=${SC_RC}）— 緑の実証にならない"
  { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
fi

echo
echo "== source の追跡: 渡した一覧に無い source 先も読む（fixture） =="

SC_VERSION="$(shellcheck --version 2>/dev/null | sed -n 's/^version: //p' || true)"

# 「SC1091 が出ない」だけを見ると、番号や表示が変わって針が当たらない回も緑になる。`-x` を外した
# 対照で出ることを先に確かめる（この 1 回だけは sc_scan を通さない）。
set +e
FOLLOW_CONTROL="$(shellcheck --norc --severity=info --format=gcc "$FOLLOW_FIXTURE" 2>&1)"
set -e
FOLLOW_TRACKED=0
sc_scan info "$FOLLOW_FIXTURE"
if [[ "$(printf '%s\n' "$FOLLOW_CONTROL" | grep -cF -- '[SC1091]')" -eq 0 ]]; then
  bad "追跡の有無を見分けられない（\`-x\` を外した対照に SC1091 が出ない。shellcheck ${SC_VERSION:-版不明}）"
  { printf '%s\n' "$FOLLOW_CONTROL" | tail -n 20 || true; } >&2
elif sc_rc_is_valid && ! sc_out_has '[SC1091]'; then
  ok "一覧に無い source 先を追跡する（\`-x\` を外した対照では SC1091 が出る）"
  FOLLOW_TRACKED=1
else
  bad "source 先を追跡していない（rc=${SC_RC}）— 分割した相手の区画にある source 先の指摘が消える"
  { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
fi

sc_scan "$GATE_SEVERITY" "$FOLLOW_FIXTURE"
if sc_rc_is_valid && [[ "$SC_RC" -eq 1 ]] && sc_out_has '[SC2218]'; then
  ok "一覧に無い source 先の定義に依存する指摘（SC2218）が出る（区画の割り当てに依存しない）"
elif [[ "$FOLLOW_TRACKED" -eq 1 && "$SC_RC" -eq 0 && ( "$SC_VERSION" == 0.9.0 || "$SC_VERSION" == 0.10.0 ) ]]; then
  ok "shellcheck ${SC_VERSION} は source 先の定義との前後関係を見ない版（区画の割り当てで消える指摘は無い）"
  echo "  ℹ️ 後で source する関数を先に呼ぶ誤り（ファイルをまたぐ SC2218）は、この版では見つかりません。0.11.0 で見つかります: https://github.com/koalaman/shellcheck/releases"
elif [[ "$FOLLOW_TRACKED" -eq 1 && "$SC_RC" -eq 0 ]]; then
  bad "shellcheck ${SC_VERSION:-版不明} は source 先の定義に依存する指摘（SC2218）を出さない — 分割の欠陥ではなく、確認していない版です。動作を確認した版は 0.11.0（0.9.0 と 0.10.0 も可）。入れ方: brew install shellcheck、または https://github.com/koalaman/shellcheck/releases のバイナリを PATH の先頭に置く"
else
  bad "source 先の定義に依存する指摘（SC2218）が出ない（rc=${SC_RC}）— 分割した相手の区画にある source 先の指摘が消える"
  { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
fi

echo
echo "== 横断走査: tracked shell スクリプト（区画 ${SC_PART} / 2） =="

# 対象集合: tracked *.sh ∪ tracked かつ実行ビット付きで sh 系 shebang を持つファイル。
# symlink（mode 120000）は実体を別途走査するので除外する。
TAB="$(printf '\t')"
SHEBANG_RE='^#!.*[/ ](sh|bash|dash|ksh)( |$)'
TARGETS=()
# git の失敗は先に単独で判定する。`… || LIST_OK=0` をプロセス置換の中に書くと
# 代入がサブシェルへ閉じ込められ、失敗が呼び出し側へ伝わらない。
LIST_OK=1
if ! git -C "$REPO_ROOT" ls-files -s -z >/dev/null 2>&1; then LIST_OK=0; fi
while IFS= read -r -d '' entry; do
  mode="${entry%% *}"
  path="${entry#*"$TAB"}"
  if [[ "$mode" == "120000" ]]; then continue; fi
  case "$path" in
    *.sh) TARGETS+=("$path"); continue ;;
  esac
  if [[ "$mode" != "100755" ]]; then continue; fi
  if [[ ! -f "$path" ]]; then continue; fi
  first=""
  IFS= read -r first < "$path" || true
  if [[ "$first" =~ $SHEBANG_RE ]]; then TARGETS+=("$path"); fi
done < <(git -C "$REPO_ROOT" ls-files -s -z 2>/dev/null || true)

if [[ "$LIST_OK" -eq 1 && "${#TARGETS[@]}" -gt 0 ]]; then
  ok "検査対象の tracked shell スクリプトが ${#TARGETS[@]} 件（0 件なら「指摘なし」は主張できない）"
else
  bad "検査対象の一覧を取得できない（git ls-files 失敗 or 0 件）— 0 件の主張はできない"
fi

# 検出力 fixture が横断走査へ紛れ込むと、この suite 自身が恒常的に赤くなる。
# fixtures を実行ビット無しに保つ設計が効いていることを固定する。
FIXTURE_REL="${FIXTURES#"$REPO_ROOT"/}"
fixture_in_targets=0
if [[ "${#TARGETS[@]}" -gt 0 ]]; then
  for path in "${TARGETS[@]}"; do
    case "$path" in
      "$FIXTURE_REL"/*) fixture_in_targets=1 ;;
    esac
  done
fi
if [[ "$FIXTURE_REL" == /* ]]; then
  bad "検出力 fixture がリポジトリ外にある（${FIXTURES}）— 対象外であることを確かめられない"
elif [[ "$fixture_in_targets" -eq 0 ]]; then
  ok "検出力 fixture は横断走査の対象外（拡張子 .sh を使わず、実行ビットも立てないこと）"
else
  bad "検出力 fixture が横断走査の対象に入っている（${FIXTURE_REL}/ 配下は拡張子 .sh を使わず、実行ビットも立てないこと。\`*.sh\` は実行ビット判定より先に対象へ入る）"
fi

# 対象ごとの区画番号を TARGETS と同じ順で 1 行ずつ出す。wc は引数の順に「<バイト数> <パス>」を出し、
# 2 件以上なら最後に合計を足す。行数が合わない（読めない対象があるなど）回は非 0。
sc_assign_parts() {
  wc -c -- "${TARGETS[@]}" | awk -v n="${#TARGETS[@]}" '
    NR <= n { print $1 "\t" NR }
    END { if (NR != (n > 1 ? n + 1 : n)) exit 1 }
  ' | sort -k1,1nr -k2,2n | awk -F '\t' -v s1="$SC_SHARE1" -v s2="$SC_SHARE2" '
    { if (l1 * s2 <= l2 * s1) { l1 += $1; print $2 "\t1" } else { l2 += $1; print $2 "\t2" } }
  ' | sort -k1,1n | cut -f 2
}
PART_TARGETS=()
PART1_COUNT=0
PART2_COUNT=0
i=0
if [[ "${#TARGETS[@]}" -gt 0 ]] && ASSIGNED="$(sc_assign_parts)"; then
  while IFS= read -r part; do
    case "$part" in
      1) PART1_COUNT=$((PART1_COUNT + 1)) ;;
      2) PART2_COUNT=$((PART2_COUNT + 1)) ;;
    esac
    if [[ "$part" == "$SC_PART" ]]; then PART_TARGETS+=("${TARGETS[$i]}"); fi
    i=$((i + 1))
  done < <(printf '%s\n' "$ASSIGNED")
fi
if [[ "$PART1_COUNT" -gt 0 && "$PART2_COUNT" -gt 0 && $((PART1_COUNT + PART2_COUNT)) -eq "${#TARGETS[@]}" && "$i" -eq "${#TARGETS[@]}" ]]; then
  ok "全対象がどちらか 1 つの区画に入る（${PART1_COUNT} + ${PART2_COUNT} = ${#TARGETS[@]} 件）"
else
  bad "区画の割り当てが対象集合を覆っていない（${PART1_COUNT} + ${PART2_COUNT} 件 / 対象 ${#TARGETS[@]} 件）"
fi

# 相手の区画の suite が消える・番号を取り違えると、その区画を誰も走査しない。
part_suites_ok=1
for pair in 1:shellcheck 2:shellcheck-part2; do
  suite="$TESTS_DIR/${pair#*:}/verify.sh"
  if [[ ! -x "$suite" || "$(grep -cxF -- "SC_PART=${pair%%:*}" "$suite" || true)" != 1 ]]; then
    bad "区画 ${pair%%:*} を走査する suite がない・実行できない・区画番号が違う: ${suite}"
    part_suites_ok=0
  fi
done
if [[ "$part_suites_ok" -eq 1 ]]; then ok "両区画の suite が実在し、区画番号が食い違わない"; fi

# 部分ゲートの選択は suite ごとなので、依存の宣言が食い違うと片方の区画だけが走査される。
part1_depends="$(grep -E '^[[:space:]]*#[[:space:]]*run-all-depends:' "$TESTS_DIR/shellcheck/verify.sh" || true)"
part2_depends="$(grep -E '^[[:space:]]*#[[:space:]]*run-all-depends:' "$TESTS_DIR/shellcheck-part2/verify.sh" || true)"
if [[ -n "$part1_depends" && "$part1_depends" == "$part2_depends" ]]; then
  ok "両区画の suite が同じ依存を宣言している（部分ゲートで片方だけが選ばれない）"
else
  bad "両区画の suite の run-all-depends が無いか食い違う — 部分ゲートで片方の区画だけが走査される"
fi

if [[ "${#PART_TARGETS[@]}" -gt 0 ]]; then
  sc_scan "$GATE_SEVERITY" "${PART_TARGETS[@]}"
  if ! sc_rc_is_valid; then
    bad "横断走査が成立していない（shellcheck rc=${SC_RC}）— 対象ファイルを開けない等"
    { printf '%s\n' "$SC_OUT" | tail -n 20 || true; } >&2
  elif [[ "$SC_RC" -eq 0 && -z "$SC_OUT" ]]; then
    ok "区画 ${SC_PART} の tracked shell スクリプト ${#PART_TARGETS[@]} 件に ${GATE_SEVERITY} 重大度の指摘なし"
  else
    bad "${GATE_SEVERITY} 重大度の指摘がある（下に全件。抑制で潰さず原因を直すこと）"
    { printf '%s\n' "$SC_OUT" || true; } >&2
  fi
else
  bad "区画 ${SC_PART} の対象が 0 件のため横断走査を実行できない"
fi

echo
echo "結果: PASS=${PASS} FAIL=${FAIL} / $(shellcheck --version | grep '^version:' || true)"
if [[ "$FAIL" -gt 0 ]]; then
  exit 1
fi
echo "✅ shellcheck（区画 ${SC_PART} / 2）: 全 ${PASS} 件 pass"
