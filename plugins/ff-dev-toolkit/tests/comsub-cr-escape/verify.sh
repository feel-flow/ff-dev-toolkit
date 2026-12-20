#!/usr/bin/env bash
#
# コマンド置換・プロセス置換・配列の複合代入の本文に、CR を作る ANSI-C 引用（`$'\r'` など）を直接
# 書いた形を、tracked な shell ソース全体で静的に止める（Issue `#3300`）。
#
# 背景: Git for Windows の bash 5.2 は、コマンド置換の本文を一度文字列へ戻してから解析し直す。
# そのとき CR を落とすので、本文に直接書いた CR の ANSI-C 引用が空文字になる（本文の中の代入
# `r=$'\r'` も同じ）。`[[ "$p" != *$'\r'* ]]` はどのパスにも一致し、`${x%$'\r'}` / `${x//$'\r'/}` は
# CR を外さず、`sed $'s/\r$//'` は何もしない。finish.sh precheck の ff_security_diff がこれで
# 変更ファイルを 1 件も読めず、専用セキュリティゲートの要否を判定できなかった。プロセス置換
# `<( … )` / `>( … )` も同じ（2026-12-20 Git Bash 5.2.37 で実測）。WSL / Linux / macOS の bash では
# 起きないので、Linux の CI の振る舞いテストでは原理的に当たらない。形そのものを縛る。配列の複合
# 代入 `a=( … )` も並びを文字列へ戻して解析し直すので同じく落ちる（`declare -a` / `local -a` /
# `+=( … )` / `[k]=…` を含む。同日に実測）。
#
# 直し方: CR は置換の外で作る（関数の先頭の `local cr=$'\r'`、置換の中では `"$cr"`）。外で定義した
# 関数とバッククォートの置換の中では CR は落ちない（どちらも本文を文字列へ戻さずに保つ）。
#
# ── 検出する形 ─────────────────────────────────────────────────────────────
#   ANSI-C 引用 `$'…'` の中で CR を作るエスケープ（\r / \x0d・\xd / \015・\15 / \cM・\cm / \u000d /
#   \U0000000d / \c-。大文字小文字を問わない。8 進は 8 ビットへ切り詰めた値で見る — \415 も CR）で、包む文脈のうち最も内側が `$( … )` / `<( … )` /
#   `>( … )` / 配列の複合代入 `=( … )` のもの。行をまたぐ置換・入れ子・二重引用符の中の `${…}` の中（extquote）も辿る。走査器は
#   scan.awk（文脈のスタックを行をまたいで持つ字句走査。追う文脈は同ファイルのヘッダ）。
#
# ── 当たらない理由の規則 ───────────────────────────────────────────────────
#   R1 置換の外: 最上位・関数の本文・`( … )` のサブシェル・case の中の CR の ANSI-C 引用は落ちない
#   R2 バッククォート: 最も内側がバッククォートなら数えない（本文は実行時まで文字列のまま）
#   R3 引用符の中の文字列: `'…\r…'` と、二重引用符の中の `$'…'`（`${…}` の外では ANSI-C 引用でない）
#   R4 コメント: 語の始まりの `#` から行末まで（バッククォートの中では閉じのバッククォートまで）。語の
#      始まりは bash の定義どおり引用されていない空白・メタ文字の直後で、エスケープした文字・語の途中で
#      閉じた置換・語の途中の行継続の直後は同じ語の途中（`x=a\ #$( … )` の `#` はコメントでない）
#   R5 CR 以外: `$'\n'` / `$'\t'` / `$'\\r'`（エスケープしたバックスラッシュと r）は数えない
#
# ── 検査不成立（赤）の既定 ──────────────────────────────────────────────────
#   字句の追跡が破綻した回（対応しない `)` / 対応する case の無い esac / ファイル末で閉じない
#   置換・引用符・ヒアドキュメント / 区切り語を読めないヒアドキュメント）は違反なしへ倒さず、
#   検査不成立（rc=2）にする。追跡がずれたまま「置換の外」と読む偽の緑を作らないため。
#
# ── 既知の限界 ─────────────────────────────────────────────────────────────
#   - 非検出側: ヒアドキュメントの本文は読まない（データとして書くことが多く、引用符の対応を
#     追えないため）。本文の `$( … )` の中の CR の ANSI-C 引用は見逃す
#   - 非検出側: `eval` / `bash -c` へ CR そのものを含む文字列を渡す形（文字列を解析し直す経路で
#     同じく落ちうるが、文字列の中身は追わない）、`export -f` / `declare -f` で子の bash へ渡す関数の
#     本文（子が文字列から解析し直すので落ちる。R1 の「関数の本文」の例外）と、Markdown の bash フェンス
#   - 誤検出側: 引数としての素の `case`（`echo case …`）は case 文の始まりと読むので、ファイル末で
#     閉じない case として検査不成立になる。パターンの先頭の素の `esac`（`esac|x)`）は case の終わりと読む
#   - 誤検出側: `[[ … =~ … ]]` の正規表現の途中で `|` の直後に置いた `((`（`=~ a|((b)-c)`）は
#     算術コマンドと読むので、閉じ括弧が対応せず検査不成立になる
#   - 非検出側: 二重引用符の中の `${…}` の単一引用符は、bash モードと同じく引用符の対として読む。
#     bash モードのパーサも対で読み、対にならないもの（`"${x:-it's}"`）は閉じない置換の構文エラーに
#     なる。一方 POSIX モード（`sh` で起動・`set -o posix`）の bash は語（`:-` などの後）の単一引用符を
#     文字として読むので、対にならない単一引用符が 2 つあると、その間の `$( … )` を見逃しうる
#     （2026-12-20 実測: bash モードは Git Bash 5.2.37 と WSL Ubuntu の bash 5.2.21、POSIX モードは
#     Git Bash の `sh` / `bash --posix` と WSL の `bash --posix`。母集団に先頭行が sh の shebang の
#     ファイルと `set -o posix` は無い）
#
# ── 変異検出（2026-12-20 Git Bash 5.2.37。走査器・本 suite を 1 箇所ずつ壊して赤を確認）──────
#   プロセス置換を数えない→P5 / 行をまたぐ文脈を捨てる→P1 ほか / `${…}` の中の `$'` を見ない→P3 P4 /
#   バッククォートを置換と同じに数える→N18 / `\r` だけを数える→P7 / ヒアドキュメントを読む→P10 N8 Y3 /
#   case を追わない→P9 P15 N1 / コメントを読む→P14 N7 / ファイル末の未閉じを許す→Y1 Y4 /
#   バッククォートの中のコメントを行末まで→N14 / `|` の後の esac を語と読む→N15 / `((` を算術と読まない
#   →N13 / SCANNED 件数を照合しない→E6 / 追跡の破綻を違反なしへ倒す→E7 / shebang のファイルを
#   母集団から外す→G1 G2 T4 / 二重引用符の中の `$(` を置換と読まない→P1 ほか 19 件。16 件すべて赤
#   追加（同日 WSL Ubuntu の gawk。レビュー対応の検査）: 語の途中で閉じた置換の直後を語の始まりと読む
#   （閉じの位置を見ない→P16 N19 / $(( … )) の閉じを記録しない→P16 N19 / バッククォートの閉じを記録
#   しない→P16）/ 配列の複合代入を数えない→P17 / 配列の複合代入を積まない→P17 / \c- を数えない→P7 /
#   置換の中のサブシェルで判定を止める→P18 / `#` を語の始まりに関係なくコメントと読む→P16 P18 N19 /
#   `<<-` のタブを剥がさない→P19 / 行末の CR を外さない→G3（Git Bash の awk は読むときに CR を落とす
#   ので Linux でだけ赤）/ 消えた拡張子なしの shell を index で判定しない→E8 / E1 の探索の天井を外す
#   （TMPDIR をリポジトリの中へ）→E1。12 件すべて赤
#   追加（同日 WSL Ubuntu の gawk。2 回目のレビュー対応の検査）: エスケープした文字の直後を語の始まりと
#   読む→P20 / 行継続でつないだ次の行頭を常に語の始まりと読む→P20 / `((` を位置に関係なく算術と読む
#   →N21 / `((` を語の始まりでだけ算術と読む（`for((` を落とす）→N21 / 8 進を 8 ビットへ切り詰めない
#   →P7 / ディレクトリに置き換わった tracked shell を黙って外す→E10 / submodule を外さない→E11 /
#   配列の複合代入の診断を種類名で出さない→G4。8 件すべて赤
#   追加（同日 WSL Ubuntu の gawk。3 回目のレビュー対応の検査）: `((` をコマンドの位置でなく語の始まりで
#   算術と読む→N21 / `((` を常に括弧と読む→N13 N21 P21 / case のパターンの閉じをコマンドの位置から外す
#   →P21 / 予約語の直後をコマンドの位置から外す→N21 P21 / 行頭をコマンドの位置から外す→N13 P21。
#   5 件すべて赤。実ツリーの tracked な *.sh / *.bash 684 件では、新旧の規則で算術と読む位置は食い違わない
#
# 空振り検出: git リポジトリでない走査根（E1）・tracked 一覧が空（E2）・shell ソース 0 件（E3）・走査器が非 0（E4）・作業ツリーから消えた tracked shell（拡張子つき E5・index の先頭行が shebang の拡張子なし E8）・ディレクトリに置き換わった tracked shell（E10）・走査器が SCANNED を 1 行も出さない（E6）・字句の追跡が破綻するファイル（E7）を与えると「違反なし」ではなく検査不成立（rc=2）の赤になり、母集団の件数が下限 POPULATION_FLOOR を割るか母集団のアンカーが消えると T2・T3・T4 が赤になる（実測 2026-12-20。Git Bash 5.2.37 と WSL Ubuntu の bash）。
# run-all-depends: /**.sh /**.bash /**/fixtures/bin/
# run-all-depends: tests/github-labels-setup/fixtures/gh-stub/gh tests/plugin-version-check/gh tests/precommit-exec-bit/fragment-recheck-git.fixture
# run-all-not-depends: /README.md fixture のリポジトリに置く非 shell のファイル名（リポジトリの README は読まない）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCAN_AWK="$SCRIPT_DIR/scan.awk"
# 走査されるべき shell ソースの下限（2026-12-20 実測 709 件）。導出が壊れて母集団の大半が
# 落ちてもアンカーが残る回を赤にするための床で、実数より十分低く置く。
POPULATION_FLOOR=500
CR=$'\r'
TAB=$'\t'
NL=$'\n'
# fixture の git init / add が export 済みの GIT_DIR 経由で呼び出し元リポジトリへ届かないようにする
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

if _ff_mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-comsub-cr.XXXXXX" 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TMP="$_ff_mktemp_out"
else
  echo "✗ 一時ディレクトリを作成できません: ${_ff_mktemp_out}" >&2
  exit 1
fi
REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$TMP"
  if [ "$rc" -eq 0 ] && [ "$REACHED_END" -ne 1 ]; then
    echo "✗ comsub-cr-escape: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$rc"
}
trap cleanup EXIT

if [ ! -f "$SCAN_AWK" ]; then
  echo "✗ 走査器 scan.awk がありません: $SCAN_AWK" >&2
  exit 1
fi

# ── 横断走査 ──────────────────────────────────────────────────────────────
# comsub_cr_check_tracked <走査根> — 先頭行に COMSUB_CR_RESULT=<結果> SCANNED=<件数>、続けて
# SCANNED_FILE=<リポジトリ相対パス> を stdout へ出す。違反・検査不成立の詳細は stderr。
# rc: 0 違反なし / 1 違反あり / 2 検査不成立。
# 母集団は dialect-fallback と同じ導出（tracked の *.sh / *.bash と sh 系 shebang を持つファイル、
# symlink は実体側へ任せる）。走査器は 1 回だけ起動し、一覧はファイルで渡す。
COMSUB_CR_AWK=awk  # E4 / E6 だけが呼び出し単位の前置代入で差し替える（環境からは読まない）
# comsub_cr_is_shell_shebang <先頭行> — sh 系の shebang なら 0。集合は dialect-fallback /
# tests/lib/pipefail-grep-q.sh と同じ形
comsub_cr_is_shell_shebang() {
  case "${1%"$CR"}" in
    '#!'*[/\ ]sh|'#!'*[/\ ]sh' '*|'#!'*[/\ ]bash|'#!'*[/\ ]bash' '*|'#!'*[/\ ]dash|'#!'*[/\ ]dash' '*|'#!'*[/\ ]ksh|'#!'*[/\ ]ksh' '*) return 0 ;;
  esac
  return 1
}
comsub_cr_check_tracked() {
  local root="$1" top ls_file list_file err_file out_file blob_file file first stage_line rc=0 entries=0 scanned errors=""
  ls_file="$TMP/ls-files.$$.$RANDOM"
  blob_file="$TMP/blob.$$.$RANDOM"
  list_file="$TMP/list.$$.$RANDOM"
  err_file="$TMP/scan-err.$$.$RANDOM"
  out_file="$TMP/scan-out.$$.$RANDOM"
  if ! top="$(git -C "$root" rev-parse --show-toplevel 2>"$err_file")"; then
    printf 'COMSUB_CR_RESULT=error_repo SCANNED=0\n'
    sed 's/^/  | /' "$err_file" >&2
    return 2
  fi
  if ! git -C "$top" ls-files -z > "$ls_file" 2>"$err_file"; then
    printf 'COMSUB_CR_RESULT=error_list SCANNED=0\n'
    sed 's/^/  | /' "$err_file" >&2
    return 2
  fi
  if [ ! -s "$ls_file" ]; then
    printf 'COMSUB_CR_RESULT=error_list SCANNED=0\n'
    echo "  | tracked 一覧が空 — 0 件の主張はできない" >&2
    return 2
  fi
  : > "$list_file"
  while IFS= read -r -d '' file; do
    [ -n "$file" ] || continue
    [ ! -L "$top/$file" ] || continue
    if [ ! -f "$top/$file" ]; then
      # 消えた・通常ファイルでなくなった（ディレクトリへの置き換えなど）tracked ファイル。submodule
      # （gitlink, mode 160000）は shell ソースでないので外す
      stage_line=""
      IFS= read -r -d '' stage_line < <(git -C "$top" ls-files -s -z -- ":(literal)$file" 2>/dev/null) || true
      [ "${stage_line%% *}" != 160000 ] || continue
      case "$file" in
        *.sh|*.bash) errors="${errors}${file} (tracked だが作業ツリーに通常ファイルとして無い)${NL}" ;;
        *)
          # 拡張子の無いファイルは index の先頭行で shell かを決める（消えた shell を母集団から黙って
          # 外さない）。index からも読めないものは決められないので検査不成立へ倒す
          if ! git -C "$top" cat-file blob ":0:$file" > "$blob_file" 2>/dev/null; then
            errors="${errors}${file} (tracked だが作業ツリーに無く、index からも読めない)${NL}"
          else
            first=""
            IFS= read -r first < "$blob_file" || true
            if comsub_cr_is_shell_shebang "$first"; then
              errors="${errors}${file} (tracked だが作業ツリーに無い — index の先頭行は shell の shebang)${NL}"
            fi
          fi ;;
      esac
      continue
    fi
    if [ ! -r "$top/$file" ]; then
      errors="${errors}${file} (unreadable)${NL}"
      continue
    fi
    case "$file" in
      *.sh|*.bash) ;;
      *)
        first=""
        IFS= read -r first < "$top/$file" || true
        comsub_cr_is_shell_shebang "$first" || continue ;;
    esac
    case "$file" in
      *"$TAB"*|*"$NL"*) errors="${errors}${file} (名前に TAB か改行を含み、走査器へ渡せない)${NL}"; continue ;;
    esac
    printf '%s\t%s/%s\n' "$file" "$top" "$file" >> "$list_file"
    entries=$((entries + 1))
  done < "$ls_file"

  if [ -n "$errors" ]; then
    printf 'COMSUB_CR_RESULT=error_scan SCANNED=0\n'
    printf '%s' "$errors" | sed 's/^/  | /' >&2
    return 2
  fi
  if [ "$entries" -eq 0 ]; then
    printf 'COMSUB_CR_RESULT=error_empty SCANNED=0\n'
    echo "  | shell ソースが 1 件も無い — 0 件の主張はできない" >&2
    return 2
  fi
  LC_ALL=C "$COMSUB_CR_AWK" -v list="$list_file" -f "$SCAN_AWK" > "$out_file" 2>"$err_file" || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf 'COMSUB_CR_RESULT=error_scan SCANNED=0\n'
    echo "  | 走査器が rc=${rc} で終わった: $(head -n 1 "$err_file")" >&2
    return 2
  fi
  scanned="$(grep -c '^SCANNED' "$out_file" || true)"
  if grep -qE '^(ERROR|DESYNC)' "$out_file"; then
    printf 'COMSUB_CR_RESULT=error_scan SCANNED=%s\n' "$scanned"
    grep -E '^(ERROR|DESYNC)' "$out_file" | awk -F'\t' '
      $1 == "DESYNC" { printf "  | %s:%s: 字句の追跡が破綻した（%s）— 違反なしとは言えない\n", $2, $3, $4; next }
      { printf "  | %s: %s\n", $2, $3 }' >&2
    return 2
  fi
  if [ "$scanned" -ne "$entries" ]; then
    printf 'COMSUB_CR_RESULT=error_scan SCANNED=%s\n' "$scanned"
    echo "  | 走査器が読み終えたファイル ${scanned} 件が、渡した一覧の ${entries} 件と合わない" >&2
    return 2
  fi
  if grep -q '^VIOLATION' "$out_file"; then
    printf 'COMSUB_CR_RESULT=hits SCANNED=%s\n' "$scanned"
    awk -F'\t' '$1 == "SCANNED" { print "SCANNED_FILE=" $2 }' "$out_file"
    awk -F'\t' '$1 == "VIOLATION" {
      kind = ($5 == "process-substitution") ? "プロセス置換" : ($5 == "array-assignment") ? "配列の複合代入" : "コマンド置換"
      printf "  | %s:%s: CR の ANSI-C 引用（%s）が%s（%s 行目で開始）の本文にある\n", $2, $3, $6, kind, $4
    }' "$out_file" >&2
    return 1
  fi
  printf 'COMSUB_CR_RESULT=ok SCANNED=%s\n' "$scanned"
  awk -F'\t' '$1 == "SCANNED" { print "SCANNED_FILE=" $2 }' "$out_file"
  return 0
}

# ── 検出器の自己検査 ──────────────────────────────────────────────────────
# fixture は引用した区切り語のヒアドキュメントで書く（走査器はヒアドキュメントの本文を読まないので、
# 本ファイル自身の走査には当たらない）。
FX="$TMP/fx"
mkdir -p "$FX"

scan_one() { # $1=fixture 名 → 走査器の出力
  local list="$TMP/one.$$.$RANDOM"
  printf '%s\t%s\n' "$1" "$FX/$1" > "$list"
  LC_ALL=C "$COMSUB_CR_AWK" -v list="$list" -f "$SCAN_AWK"
}

# 期待は「行:開始行:種類:綴り」を違反の数だけ改行で並べたもの
expect_hits() { # $1=検査 ID $2=fixture 名 $3=期待 $4=説明
  local out rc=0 got
  out="$(scan_one "$2")" || rc=$?
  got="$(printf '%s\n' "$out" | awk -F'\t' '$1 == "VIOLATION" { print $3 ":" $4 ":" $5 ":" $6 }')"
  if [ "$rc" -eq 0 ] && [ "$got" = "$3" ] && [[ "$out" == *"SCANNED${TAB}$2"* ]] \
    && [[ "$out" != *"DESYNC${TAB}"* && "$out" != *"ERROR${TAB}"* ]]; then
    ok "$1: $4"
  else
    bad "$1: $4 — 期待 [${3//$NL/ | }] / 実際 [${got//$NL/ | }]（rc=${rc} / ${out//$NL/ | }）"
  fi
}

expect_clean() { # $1=検査 ID $2=fixture 名 $3=説明
  expect_hits "$1" "$2" "" "$3"
}

expect_desync() { # $1=検査 ID $2=fixture 名 $3=説明
  local out rc=0
  out="$(scan_one "$2")" || rc=$?
  if [ "$rc" -eq 0 ] && [[ "$out" == *"DESYNC${TAB}$2${TAB}"* ]]; then
    ok "$1: $3 は字句の追跡の破綻（DESYNC）として出る"
  else
    bad "$1: $3 が DESYNC にならない（rc=${rc} / ${out//$NL/ | }）"
  fi
}

echo "== 検出する形（陽性） =="
# 修正前の ff_security_diff（develop e84557c の 13〜26 行目）をそのまま置く
cat > "$FX/p1.sh" <<'FX'
ff_security_diff() { # <base OID> <head OID> → 呼び出し元の merge_base / files
  local oid path
  for oid in "$1" "$2"; do
    [[ "$oid" =~ ^[0-9a-f]{40}$ ]] || return 1
  done
  merge_base="$(git -C "$repo_root" merge-base --all "$1" "$2" 2>/dev/null)" || return 1
  [[ "$merge_base" =~ ^[0-9a-f]{40}$ ]] || return 1
  # 行単位のルータへ渡せないパスは判定不能。diff 失敗と空の成功を区別する。
  files="$(git -C "$repo_root" -c diff.relative=false diff -z --name-only --no-renames --ignore-submodules=none "$merge_base" "$2" -- 2>/dev/null |
    while IFS= read -r -d '' path; do
      [[ "$path" != *$'\n'* && "$path" != *$'\r'* ]] || exit 1
      printf '%s\n' "$path"
    done)" || return 1
}
FX
expect_hits P1 p1.sh '11:9:command-substitution:\r' '修正前の ff_security_diff（行をまたぐコマンド置換の中の CR）を検出する'

cat > "$FX/p2.sh" <<'FX'
x="$(printf '%s' $'\r')"
FX
expect_hits P2 p2.sh '1:1:command-substitution:\r' '1 行のコマンド置換の中の CR'

cat > "$FX/p3.sh" <<'FX'
h="$(printf '%s' "${GH_HOST%$'\r'}" | tr A-Z a-z)"
FX
expect_hits P3 p3.sh '1:1:command-substitution:\r' '二重引用符の中の ${…%…} の CR（extquote）'

cat > "$FX/p4.sh" <<'FX'
u="$(lower "${u//$'\r'/}")"
FX
expect_hits P4 p4.sh '1:1:command-substitution:\r' '置換の中の ${…//…/} の CR'

cat > "$FX/p5.sh" <<'FX'
while IFS= read -r l; do :; done < <(printf '%s\n' $'a\rb')
tee >(sed $'s/\r$//' > out.txt) < in.txt
FX
expect_hits P5 p5.sh "1:1:process-substitution:\\r${NL}2:2:process-substitution:\\r" 'プロセス置換 <( … ) / >( … ) の中の CR'

cat > "$FX/p6.sh" <<'FX'
a="$(x "$(y $'\r')")"
FX
expect_hits P6 p6.sh '1:1:command-substitution:\r' '入れ子のコマンド置換の中の CR'

cat > "$FX/p7.sh" <<'FX'
a="$(printf '%s' $'\x0d')"
a="$(printf '%s' $'\x0D')"
a="$(printf '%s' $'\015')"
a="$(printf '%s' $'\15')"
a="$(printf '%s' $'\cM')"
a="$(printf '%s' $'\cm')"
a="$(printf '%s' $'\u000d')"
a="$(printf '%s' $'\U0000000D')"
a="$(printf '%s' $'x\ry')"
a="$(sed $'s/\r$//' f)"
a="$(printf '%s' $'\xd')"
a="$(printf '%s' $'\c-')"
a="$(printf '%s' $'\415')"
FX
expect_hits P7 p7.sh "1:1:command-substitution:\\x0d${NL}2:2:command-substitution:\\x0D${NL}3:3:command-substitution:\\015${NL}4:4:command-substitution:\\15${NL}5:5:command-substitution:\\cM${NL}6:6:command-substitution:\\cm${NL}7:7:command-substitution:\\u000d${NL}8:8:command-substitution:\\U0000000D${NL}9:9:command-substitution:\\r${NL}10:10:command-substitution:\\r${NL}11:11:command-substitution:\\xd${NL}12:12:command-substitution:\\c-${NL}13:13:command-substitution:\\415" 'CR の別の綴り（\x0d / \015 / \415 / \cM / \c- / \u000d / \U0000000D / 文字列の途中）'

cat > "$FX/p8.sh" <<'FX'
v="$(r=$'\r'; printf '%s' "$r")"
FX
expect_hits P8 p8.sh '1:1:command-substitution:\r' '置換の中の代入（r=…）も数える'

cat > "$FX/p9.sh" <<'FX'
v="$(case "$x" in
  a) y=1 ;;
  (b|c) y=2 ;;
esac
printf '%s' $'\r')"
FX
expect_hits P9 p9.sh '5:1:command-substitution:\r' 'case のアームの ) で置換を閉じたと読まない'

cat > "$FX/p10.sh" <<'FX'
v="$(cat <<'EOF'
body ) with ( paren and ' quote
EOF
printf '%s' $'\r')"
FX
expect_hits P10 p10.sh '4:1:command-substitution:\r' 'ヒアドキュメントの本文の括弧・引用符で追跡がずれない'

cat > "$FX/p11.sh" <<'FX'
v="$(awk '
  /x/ { print ")" }
  { s = "$(" }
' f | tr -d $'\r')"
FX
expect_hits P11 p11.sh '4:1:command-substitution:\r' '行をまたぐ単一引用符（awk の本文）の中の ) と $( で追跡がずれない'

cat > "$FX/p12.sh" <<'FX'
v="$(( 1 )) $(printf '%d' $(( (1+2) * 3 )); printf '%s' $'\r')"
FX
expect_hits P12 p12.sh '1:1:command-substitution:\r' '算術展開 $(( … )) の括弧で追跡がずれない'

cat > "$FX/p13.sh" <<'FX'
v=`x "$(printf '%s' $'\r')"`
FX
expect_hits P13 p13.sh '1:1:command-substitution:\r' 'バッククォートの中でも、最も内側がコマンド置換なら数える'

cat > "$FX/p14.sh" <<'FX'
v="$(foo # note )
printf '%s' $'\r')"
FX
expect_hits P14 p14.sh '2:1:command-substitution:\r' '置換の中のコメントの ) で置換を閉じたと読まない'

cat > "$FX/p15.sh" <<'FX'
v="$(case $x in @(a|b)) printf '%s' $'\r' ;; esac)"
FX
expect_hits P15 p15.sh '1:1:command-substitution:\r' 'extglob の @( … ) と 1 行の case の中'

cat > "$FX/p16.sh" <<'FX'
x=${ref}#$(printf '%s' $'\r')
y=$(printf x)#$(printf '%s' $'\r')
z=`printf x`#$(printf '%s' $'\r')
w=$((1))#$(printf '%s' $'\r')
FX
expect_hits P16 p16.sh "1:1:command-substitution:\\r${NL}2:2:command-substitution:\\r${NL}3:3:command-substitution:\\r${NL}4:4:command-substitution:\\r" '語の途中で閉じた ${…} / $( … ) / バッククォート / $(( … )) の直後の # をコメントと読まない'

cat > "$FX/p17.sh" <<'FX'
a=($'\r')
declare -a b=($'x\ry')
local -a c=($'\r')
d+=($'\r')
e=([0]=$'\r')
declare -A m=([k]=$'\r')
f=(
  $'\r'
)
FX
expect_hits P17 p17.sh "1:1:array-assignment:\\r${NL}2:2:array-assignment:\\r${NL}3:3:array-assignment:\\r${NL}4:4:array-assignment:\\r${NL}5:5:array-assignment:\\r${NL}6:6:array-assignment:\\r${NL}8:7:array-assignment:\\r" '配列の複合代入（=( … ) / declare -a / local -a / += / [k]= / 行をまたぐ並び）の中の CR'

cat > "$FX/p18.sh" <<'FX'
v="$( (printf "%s" $'\r') )"
w="$( [ $# -ge 0 ] && printf '%s' $'\r')"
FX
expect_hits P18 p18.sh "1:1:command-substitution:\\r${NL}2:2:command-substitution:\\r" '置換の中のサブシェルで判定を止めず、$# の # をコメントと読まない'

printf '%s\n' 'f() {' "${TAB}cat <<-EOF" "${TAB}text ) with paren" "${TAB}EOF" \
  "${TAB}v=\"\$(printf '%s' \$'\\r')\"" '}' > "$FX/p19.sh"
expect_hits P19 p19.sh '5:5:command-substitution:\r' '<<- のヒアドキュメントはタブで字下げした区切り語で閉じる'

cat > "$FX/p20.sh" <<'FX'
x=foo\ #$(printf '%s' $'\r')
y=foo\
#$(printf '%s' $'\r')
FX
expect_hits P20 p20.sh "1:1:command-substitution:\\r${NL}3:3:command-substitution:\\r" 'エスケープした空白の直後と、語の途中の行継続の次の行頭の # をコメントと読まない'

cat > "$FX/p21.sh" <<'FX'
((j=1<<2))
case z in z) ((n=1<<2));; esac
true && ((m=1<<2))
if ((1<<2)); then :; fi
while ((0<<1)); do :; done
{ ((k=1<<2)); }
x=$(printf '%s' $'\r')
FX
expect_hits P21 p21.sh '7:7:command-substitution:\r' 'コマンドの位置（行頭・case のパターンの後・&&・予約語・{ の後）の (( は算術コマンドと読み、中の << をヒアドキュメントと読まない'

echo "== 当たらない形（陰性） =="
cat > "$FX/n1.sh" <<'FX'
x=$'\r'
[[ $p == *$'\r'* ]] && echo cr
y="${x%$'\r'}"
case $p in *$'\r'*) : ;; esac
FX
expect_clean N1 n1.sh '最上位の CR の ANSI-C 引用（R1）'

cat > "$FX/n2.sh" <<'FX'
f() {
  local cr=$'\r'
  v="$(printf '%s' "$cr")"
  w="$(printf '%s' "${v%"$cr"}")"
}
FX
expect_clean N2 n2.sh '置換の外で作った CR を置換の中で使う形（直し方の形）'

cat > "$FX/n3.sh" <<'FX'
v=`printf '%s' $'\r'`
FX
expect_clean N3 n3.sh 'バッククォートの置換（R2）'

cat > "$FX/n4.sh" <<'FX'
v="$(printf '%s' $'\n' $'\t' $'\e' $'\x0a' $'\016' $'\cJ' $'\u000a')"
FX
expect_clean N4 n4.sh 'CR 以外の ANSI-C 引用（R5）'

cat > "$FX/n5.sh" <<'FX'
v="$(printf '%s' $'\\r' $'\\\\r')"
FX
expect_clean N5 n5.sh 'エスケープしたバックスラッシュと r（R5）'

cat > "$FX/n6.sh" <<'FX'
v="$(tr -d '\r' < f)"
v="$(printf "\r")"
v="$(echo "$'\r'")"
v="$(echo \$'\r')"
FX
expect_clean N6 n6.sh '単一引用符・二重引用符の中の文字列とエスケープした $（R3）'

cat > "$FX/n7.sh" <<'FX'
# v="$(printf '%s' $'\r')"
x=1 # $(printf %s $'\r')
FX
expect_clean N7 n7.sh 'コメントの中（R4）'

cat > "$FX/n8.sh" <<'FX'
cat <<EOF
$(printf '%s' $'\r')
EOF
y=1
FX
expect_clean N8 n8.sh 'ヒアドキュメントの本文（既知の限界: 読まない）'

cat > "$FX/n9.sh" <<'FX'
v="$(printf x)"$'\r'
v=$(printf x)$'\r'
FX
expect_clean N9 n9.sh '閉じた置換の直後の CR'

cat > "$FX/n10.sh" <<'FX'
f() { printf '%s' $'\r'; }; v="$(f)"
FX
expect_clean N10 n10.sh '置換の外で定義した関数の本文'

cat > "$FX/n11.sh" <<'FX'
v="$(case "$x" in a) echo 1 ;; esac)"
w=$'\r'
FX
expect_clean N11 n11.sh '1 行の case を含む置換を閉じた後の CR'

cat > "$FX/n12.sh" <<'FX'
v="$(eval 'printf "%s" $'"'"'\r'"'"'')"
FX
expect_clean N12 n12.sh 'eval へ渡す単一引用符の中の文字列'

cat > "$FX/n13.sh" <<'FX'
(( x = 1 << 2 ))
y=$'\r'
for ((i = 0; i < 3; i++)); do :; done
FX
expect_clean N13 n13.sh '算術コマンドの << をヒアドキュメントと読まない'

cat > "$FX/n14.sh" <<'FX'
echo "Issue `#12` x"
v=$'\r'
FX
expect_clean N14 n14.sh '二重引用符の中のバッククォートのコメントは閉じのバッククォートで終わる'

cat > "$FX/n15.sh" <<'FX'
case "$k" in
  if|while|case|select) n=1 ;;
  fi|done|esac) n=2 ;;
esac
z=$'\r'
FX
expect_clean N15 n15.sh 'パターンの並びの中の case / esac を予約語と読まない'

cat > "$FX/n16.sh" <<'FX'
v="$(tr a b <<<"$x")"
w=$'\r'
FX
expect_clean N16 n16.sh 'ヒアストリング <<< をヒアドキュメントと読まない'

cat > "$FX/n17.sh" <<'FX'
( printf '%s' $'\r' )
FX
expect_clean N17 n17.sh '( … ) のサブシェル（R1）'

# Git Bash 5.2.37 の実測: コマンド置換の中のバッククォートでは CR が残り、
# バッククォートの中のコマンド置換（P13）では落ちる
cat > "$FX/n18.sh" <<'FX'
a="$(x=`printf '%s' $'\r'`; printf '%s' "$x")"
b="$(printf '%s' "`printf '%s' $'\r'`")"
FX
expect_clean N18 n18.sh 'コマンド置換の中でも、最も内側がバッククォートなら数えない（R2）'

cat > "$FX/n19.sh" <<'FX'
x=$(printf '%s' ${ref}#part)
y=$(printf '%s' $((1))#part)
(true)# $(printf '%s' $'\r'
((1))# $(printf '%s' $'\r'
{ true; } # $(printf '%s' $'\r'
FX
expect_clean N19 n19.sh '語の途中の # で置換を閉じ損ねず、サブシェル・算術コマンド・グループの直後の # はコメント（R4）'

cat > "$FX/n20.sh" <<'FX'
x=foo \
# $(printf '%s' $'\r'
z=1
FX
expect_clean N20 n20.sh '空白の後の行継続でつないだ次の行頭の # はコメント（R4）'

cat > "$FX/n21.sh" <<'FX'
[[ $v =~ ^((foo|bar)-[0-9]+)$ ]]
[[ $v =~ ((foo|bar)-[0-9]+)$ ]]
for((i=0;i<<2;i++)); do :; done
w=$'\r'
FX
expect_clean N21 n21.sh '[[ =~ ]] の正規表現の (( を（先頭でも途中でも）算術コマンドと読まず、for(( は算術コマンドと読む'

echo "== 字句の追跡の破綻 =="
printf '%s\n' 'v="$(printf x' > "$FX/y1.sh"
expect_desync Y1 y1.sh 'ファイル末で閉じないコマンド置換'
printf '%s\n' 'echo )' > "$FX/y2.sh"
expect_desync Y2 y2.sh '対応する開き括弧の無い )'
printf '%s\n' 'cat <<EOF' 'body' > "$FX/y3.sh"
expect_desync Y3 y3.sh 'ファイル末で閉じないヒアドキュメント'
printf '%s\n' "x='abc" > "$FX/y4.sh"
expect_desync Y4 y4.sh 'ファイル末で閉じない単一引用符'
printf '%s\n' 'esac' > "$FX/y5.sh"
expect_desync Y5 y5.sh '対応する case の無い esac'

echo "== 横断走査の経路（fixture リポジトリ） =="
# G: 違反・CRLF・母集団の導出
git init -q "$TMP/hit-repo"
mkdir -p "$TMP/hit-repo/bin"
cat > "$TMP/hit-repo/bin/tool" <<'FX'
#!/usr/bin/env bash
x="$(printf '%s' $'\r')"
FX
cat > "$TMP/hit-repo/ok.sh" <<'FX'
#!/usr/bin/env bash
cr=$'\r'
x="$(printf '%s' "$cr")"
FX
cat > "$TMP/hit-repo/README.md" <<'FX'
x="$(printf '%s' $'\r')"
FX
git -C "$TMP/hit-repo" -c core.autocrlf=false add -A
g_rc=0
g_out="$(comsub_cr_check_tracked "$TMP/hit-repo" 2>"$TMP/g1.err")" || g_rc=$?
if [ "$g_rc" -eq 1 ] && [[ "$g_out" == "COMSUB_CR_RESULT=hits SCANNED=2"* ]] \
  && grep -qF 'bin/tool:2: CR の ANSI-C 引用（\r）がコマンド置換（2 行目で開始）の本文にある' "$TMP/g1.err" \
  && [[ "$g_out" == *"SCANNED_FILE=bin/tool"* && "$g_out" == *"SCANNED_FILE=ok.sh"* && "$g_out" != *"README.md"* ]]; then
  ok "G1: 拡張子なしの shell（shebang）の違反を場所つきで返し（rc 1）、shell でないファイルは走査しない"
else
  bad "G1: 違反の報告か母集団の導出が違う（rc=${g_rc} / [${g_out//$NL/ | }] / $(tr '\n' ' ' < "$TMP/g1.err")）"
fi
cat > "$TMP/hit-repo/bin/tool" <<'FX'
#!/usr/bin/env bash
cr=$'\r'
x="$(printf '%s' "$cr")"
FX
g_rc=0
g_out="$(comsub_cr_check_tracked "$TMP/hit-repo" 2>/dev/null)" || g_rc=$?
if [ "$g_rc" -eq 0 ] && [[ "$g_out" == "COMSUB_CR_RESULT=ok SCANNED=2"* ]]; then
  ok "G2: 直した形だけのリポジトリは違反なし（rc 0）"
else
  bad "G2: 直した形を違反なしと読まない（rc=${g_rc} / [${g_out//$NL/ | }]）"
fi
printf '%s\n' '#!/usr/bin/env bash' 'f() {' '  v="$(printf x' "  printf '%s' \$'\\r')\"" '}' 'case x in' '  a) true ;;' 'esac' \
  | awk '{ printf "%s\r\n", $0 }' > "$TMP/hit-repo/crlf.sh"
git -C "$TMP/hit-repo" -c core.autocrlf=false add crlf.sh
g_rc=0
g_out="$(comsub_cr_check_tracked "$TMP/hit-repo" 2>"$TMP/g3.err")" || g_rc=$?
if [ "$g_rc" -eq 1 ] && grep -qF 'crlf.sh:4: CR の ANSI-C 引用（\r）がコマンド置換（3 行目で開始）の本文にある' "$TMP/g3.err" \
  && [ "$(grep -c '' "$TMP/g3.err")" -eq 1 ]; then
  ok "G3: CRLF 行末のファイルも行末の CR を外して同じ行番号で検出する"
else
  bad "G3: CRLF 行末のファイルの扱いが違う（rc=${g_rc} / $(tr '\n' ' ' < "$TMP/g3.err")）"
fi
git init -q "$TMP/arr-repo"
cat > "$TMP/arr-repo/arr.sh" <<'FX'
#!/usr/bin/env bash
a=($'\r')
FX
git -C "$TMP/arr-repo" -c core.autocrlf=false add arr.sh
g_rc=0
g_out="$(comsub_cr_check_tracked "$TMP/arr-repo" 2>"$TMP/g4.err")" || g_rc=$?
if [ "$g_rc" -eq 1 ] && grep -qF 'arr.sh:2: CR の ANSI-C 引用（\r）が配列の複合代入（2 行目で開始）の本文にある' "$TMP/g4.err"; then
  ok "G4: 配列の複合代入の違反は種類を「配列の複合代入」と名指す"
else
  bad "G4: 配列の複合代入の違反の診断が違う（rc=${g_rc} / $(tr '\n' ' ' < "$TMP/g4.err")）"
fi

expect_unfit() { # $1=検査 ID $2=走査根 $3=期待 RESULT $4=説明
  local out rc=0
  out="$(comsub_cr_check_tracked "$2" 2>/dev/null)" || rc=$?
  if [ "$rc" -eq 2 ] && [[ "$out" == "COMSUB_CR_RESULT=$3 "* ]]; then
    ok "$1: $4 は検査不成立（$3）として赤"
  else
    bad "$1: $4 が検査不成立にならない（rc=${rc} / [${out%%"$NL"*}]）"
  fi
}
mkdir -p "$TMP/not-a-repo"
# TMPDIR がリポジトリの中を指す回でも親のリポジトリを見つけないよう、探索の天井を $TMP に置く
GIT_CEILING_DIRECTORIES="$TMP" expect_unfit E1 "$TMP/not-a-repo" error_repo 'git リポジトリでない走査根'
git init -q "$TMP/empty-repo"
expect_unfit E2 "$TMP/empty-repo" error_list 'tracked 一覧が空の repo'
git init -q "$TMP/noshell-repo"
printf 'x\n' > "$TMP/noshell-repo/README.md"
git -C "$TMP/noshell-repo" -c core.autocrlf=false add README.md
expect_unfit E3 "$TMP/noshell-repo" error_empty 'shell ソースを 1 件も持たない repo'
git init -q "$TMP/awk-repo"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/awk-repo/a.sh"
git -C "$TMP/awk-repo" -c core.autocrlf=false add a.sh
e_rc=0
e_out="$(COMSUB_CR_AWK=false comsub_cr_check_tracked "$TMP/awk-repo" 2>/dev/null)" || e_rc=$?
if [ "$e_rc" -eq 2 ] && [[ "$e_out" == "COMSUB_CR_RESULT=error_scan "* ]]; then
  ok "E4: 走査器（awk）の非 0 は検査不成立（error_scan）として赤"
else
  bad "E4: 走査器の失敗が検査不成立にならない（rc=${e_rc} / [${e_out%%"$NL"*}]）"
fi
git init -q "$TMP/gone-repo"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/gone-repo/a.sh"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/gone-repo/b.sh"
git -C "$TMP/gone-repo" -c core.autocrlf=false add a.sh b.sh
rm -f "$TMP/gone-repo/b.sh"
expect_unfit E5 "$TMP/gone-repo" error_scan '作業ツリーから消えた tracked shell'
git init -q "$TMP/gone-noext-repo"
mkdir -p "$TMP/gone-noext-repo/bin"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/gone-noext-repo/ok.sh"
printf '#!/usr/bin/env bash\nx="$(printf %%s x)"\n' > "$TMP/gone-noext-repo/bin/tool"
git -C "$TMP/gone-noext-repo" -c core.autocrlf=false add ok.sh bin/tool
rm -f "$TMP/gone-noext-repo/bin/tool"
expect_unfit E8 "$TMP/gone-noext-repo" error_scan '作業ツリーから消えた拡張子なしの tracked shell（index の先頭行が shebang）'
git init -q "$TMP/gone-notes-repo"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/gone-notes-repo/ok.sh"
printf 'plain notes\n' > "$TMP/gone-notes-repo/NOTES"
git -C "$TMP/gone-notes-repo" -c core.autocrlf=false add ok.sh NOTES
rm -f "$TMP/gone-notes-repo/NOTES"
e_rc=0
e_out="$(comsub_cr_check_tracked "$TMP/gone-notes-repo" 2>/dev/null)" || e_rc=$?
if [ "$e_rc" -eq 0 ] && [[ "$e_out" == "COMSUB_CR_RESULT=ok SCANNED=1"* ]]; then
  ok "E9: 作業ツリーから消えた非 shell（index の先頭行が shebang でない）は母集団に入れない（rc 0）"
else
  bad "E9: 消えた非 shell を母集団か検査不成立へ入れている（rc=${e_rc} / [${e_out%%"$NL"*}]）"
fi
git init -q "$TMP/dir-repo"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/dir-repo/a.sh"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/dir-repo/b.sh"
git -C "$TMP/dir-repo" -c core.autocrlf=false add a.sh b.sh
rm -f "$TMP/dir-repo/b.sh"
mkdir "$TMP/dir-repo/b.sh"
expect_unfit E10 "$TMP/dir-repo" error_scan '作業ツリーでディレクトリに置き換わった tracked shell'
git init -q "$TMP/gitlink-repo"
printf '#!/usr/bin/env bash\ntrue\n' > "$TMP/gitlink-repo/a.sh"
git -C "$TMP/gitlink-repo" -c core.autocrlf=false add a.sh
git -C "$TMP/gitlink-repo" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,vendor/sub
mkdir -p "$TMP/gitlink-repo/vendor/sub"
e_rc=0
e_out="$(comsub_cr_check_tracked "$TMP/gitlink-repo" 2>/dev/null)" || e_rc=$?
if [ "$e_rc" -eq 0 ] && [[ "$e_out" == "COMSUB_CR_RESULT=ok SCANNED=1"* ]]; then
  ok "E11: submodule（gitlink）は作業ツリーで通常ファイルでなくても母集団にも検査不成立にも入れない（rc 0）"
else
  bad "E11: submodule を母集団か検査不成立へ入れている（rc=${e_rc} / [${e_out%%"$NL"*}]）"
fi
e_rc=0
e_out="$(COMSUB_CR_AWK=true comsub_cr_check_tracked "$TMP/awk-repo" 2>/dev/null)" || e_rc=$?
if [ "$e_rc" -eq 2 ] && [[ "$e_out" == "COMSUB_CR_RESULT=error_scan SCANNED=0"* ]]; then
  ok "E6: 走査器が SCANNED を 1 行も出さない（rc 0・出力なし）回は検査不成立（error_scan）として赤"
else
  bad "E6: 何も読んでいない走査器を違反なしへ倒している（rc=${e_rc} / [${e_out%%"$NL"*}]）"
fi
git init -q "$TMP/desync-repo"
printf '#!/usr/bin/env bash\necho )\n' > "$TMP/desync-repo/a.sh"
git -C "$TMP/desync-repo" -c core.autocrlf=false add a.sh
expect_unfit E7 "$TMP/desync-repo" error_scan '字句の追跡が破綻するファイル'

echo "== 横断走査（tracked shell ソース全体） =="
t_rc=0
t_out="$(comsub_cr_check_tracked "$PLUGIN_ROOT")" || t_rc=$?
t_summary="${t_out%%"$NL"*}"
if [ "$t_rc" -eq 0 ]; then
  ok "T1: tracked shell ソースのコマンド置換・プロセス置換・配列の複合代入の本文に CR の ANSI-C 引用は無い（${t_summary}）"
elif [ "$t_rc" -eq 1 ]; then
  bad "T1: コマンド置換・プロセス置換・配列の複合代入の本文に CR の ANSI-C 引用がある（${t_summary}。詳細は上の | 行）"
  echo "    直し方: CR は置換の外で作る（関数の先頭で local cr=\$'\\r' と書き、置換の中では \"\$cr\" を使う）。Git for Windows の bash は置換の本文に直接書いた CR を空へ展開する" >&2
else
  bad "T1: 横断走査が成立しない（${t_summary}。詳細は上の | 行）"
fi
scan_n="$(printf '%s\n' "$t_out" | grep -c '^SCANNED_FILE=' || true)"
if [ "${scan_n:-0}" -ge "$POPULATION_FLOOR" ]; then
  ok "T2: 走査件数 ${scan_n} は下限 ${POPULATION_FLOOR} 以上"
else
  bad "T2: 走査件数 ${scan_n:-0} が下限 ${POPULATION_FLOOR} を割った（母集団の導出が壊れている）"
fi
REL_PREFIX=""
if ! REL_PREFIX="$(git -C "$PLUGIN_ROOT" rev-parse --show-prefix 2>/dev/null)"; then
  bad "T3: plugin 配下の相対位置（rev-parse --show-prefix）を解決できない"
  REL_PREFIX=""
fi
anchor() { # $1=検査 ID $2=plugin 相対パス $3=説明
  local want="SCANNED_FILE=${REL_PREFIX}$2"
  if [[ "${NL}${t_out}${NL}" == *"${NL}${want}${NL}"* ]]; then
    ok "$1: 母集団に $3 が入っている（$2）"
  else
    bad "$1: 母集団に $3 が無い（$2 — 走査対象の導出が壊れている）"
  fi
}
anchor T3 scripts/lib/finish-precheck-security-record.sh '再発元の finish-precheck-security-record.sh'
anchor T4 tests/changelog-fragments/fixtures/bin/git '拡張子なしの shell（shebang 判定）'

REACHED_END=1
echo ""
echo "comsub-cr-escape: pass=${PASS} fail=${FAIL}"
[ "$FAIL" -eq 0 ]
