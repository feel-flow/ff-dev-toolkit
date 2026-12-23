#!/usr/bin/env bash
# Issue `#2832`: 背景実行（run_in_background）の判定が、意味を変えない行を足しても変わらないことを
# 確かめる。verify.sh の末尾から呼ばれ、単独でも回せる。
#
# bg-prefix.sh は導入先で止められた本文を fixture として 1 形ずつ固定する。こちらは期待値表を
# 持たず、「行を足す前と後で判定が同じ」という関係だけを、行の集合 × 本文の集合の組み合わせに当てる。
# 同じ穴の隣接形（Issue `#2672` の後に Issue `#2813` で直した `set -u` / `umask` / `wc -l` /
# `test -d … || exit 2` など）を、報告を待たずに赤にするための検査である。
#
#   PB. 基準: 本文の集合（ゲートの起動 2 種 × 終了コードの扱い 8 種）の判定を期待値と照合する。
#       関係の検査は「全部が止めない」検出器でも成り立つので、基準の止める・止めないをここで固定する
#   PP. 準備の行（代入・cd・mkdir・export など）を本文の前へ 1 つ足しても、検出の一覧（タグと
#       名指す行。行番号は比べない）が変わらない
#   PQ. 準備の行を 2 つ並べて足しても変わらない（2 行目以降の準備の行の引き継ぎ）
#   PD. 終了コードを変数へ受けた後に、表示だけの行（tail / wc / echo など）を足しても変わらない
#   PS. 区切りを改行から `;` へ替えた 1 行の形でも、止める・止めないが変わらない（タグは dropped /
#       swallowed で分かれるので比べない）。区切りを持つ本文 4 種（quoted-exit を含む。Issue `#2837`）が対象
#   PI. 各行を字下げしても変わらない
#   PU. 検出器の語彙に無い行（node -v / git rev-parse / 架空のコマンド zorblax など）をゲートの前後に足しても、
#       ゲートの終了コードを末尾の `exit $rc` で返している本文は止めない（Issue `#3322`）
#   PN. 同じ行を足した本文から `exit $rc` を落とす・`exit 0` に替える・rc を上書きする・ゲートと `rc=$?` の
#       間へ足すと、従来どおり止める（Issue `#3322`）
#   PX. 現行の検出器で判定が変わる形の名簿（下の PINNED_PREP）は、変わる側として固定する。
#       出力をファイルへ向けた行の終了コードは、返している本文でも落とせない（`date > <file>` も字面では同じ形）。
#       なお、rc を変数へ捕獲した後（g_state == 2）の中間行は名簿外を起動に数えない規則（Issue `#2907` /
#       `#2839`）により、grep / sed / ls / ファイル書き出し tail / 多段パイプ要約はいずれも SHOW_LINES 側へ移した。
#   PM. 変異検出: 検出器の規則を 1 つ外したコピーで、判定が変わる行の集合を期待と照合する
#
# 空振り検出: 行の集合・本文の集合・検査した件数が下の下限を割る、検出器が無い・読めない、検出器が
# awk の失敗で判定を返さない、行を差し込めず基準と同じ本文を比べている、変異の置換が検出器に
# 当たらない、のいずれも赤。
# 実測（2026-11-17 macOS /bin/bash 3.2）: 検出器の無いツリーへ置くと冒頭の 1 件で rc=1。
# FF_EXIT_CODE_AWK=/usr/bin/false では 46 件失敗（rc=1）。
# 変異検出（同日実測）: このスクリプトを過去の版のツリーへ置いて回すと、Issue `#2672` の修正前
# （84db5538）は 9 件失敗（PP 336 件中 272 件・PQ 336 件中 320 件・PD 42 件中 18 件で検出が変わる）、
# Issue `#2813` の修正前（607494bc）も 9 件失敗（PP 96 件・PQ 138 件・PD 18 件）。どちらも rc=1。
# Issue `#2813` の修正後（5e3f221d）の検出器では 0 件（当時の 50 件すべて成功）。
# PU / PN（2026-12-22 実測）: 検出器を Issue `#3322` の修正前（436b051b0）へ戻すと、PU は 144 件中 142 件、PN は
# 宣言と紛らわしい別名の対照 1 件で赤（rc=1）。変異（mutant）は先読みを切ったコピーを土台にする。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
DETECTOR="$PLUGIN_ROOT/tests/lib/exit-code-guard.sh"
if [ ! -f "$DETECTOR" ] || [ ! -r "$DETECTOR" ]; then
  echo "✗ prefix-invariance: 検出器が無いか読めません: ${DETECTOR}" >&2
  exit 1
fi
unset FF_EXIT_CODE_ACK FF_EXIT_CODE_GUARD_GATES ff_exit_code_any_launch

if _ff_mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-prefix-invariance.XXXXXX" 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TEST_TMP="$_ff_mktemp_out"
else
  echo "✗ 一時ディレクトリを作成できません: ${_ff_mktemp_out}" >&2
  exit 1
fi
REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$TEST_TMP"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ prefix-invariance: 最後まで到達しませんでした" >&2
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

NL='
'
GATES=(
  'bash plugins/ff-dev-toolkit/tests/run-all.sh > /tmp/sp/run.log 2>&1'
  'npm test > /tmp/sp/run.log 2>&1'
)
# 本文の種類。名前 / 期待する基準の判定（名簿のゲート / 名簿外のゲートの順。allow か deny:<タグ>）
BODY_NAMES=(propagate bare or-exit1 echo-status dropped-exit pipe-tail quoted-exit and-echo)
BODY_EXPECT_NAMED=(allow allow allow deny:gate-exit-dropped deny:gate-exit-dropped deny:gate-exit-swallowed allow allow)
BODY_EXPECT_OTHER=(allow allow allow deny:gate-exit-dropped deny:gate-exit-dropped deny:gate-exit-swallowed allow allow)

# 本文を組み立てる。$1 = ゲートの起動、$2 = 種類、$3 = 区切り（nl = 文ごとに改行、semi = 全部を `; ` で
# 繋いだ 1 行）
body_text() {
  local g="$1" kind="$2" s="$NL"
  if [ "$3" = semi ]; then s='; '; fi
  case "$kind" in
    propagate) printf '%s%s%s%s%s%s%s' "$g" "$s" 'rc=$?' "$s" 'echo "EXIT=$rc"' "$s" 'exit $rc' ;;
    bare) printf '%s' "$g" ;;
    or-exit1) printf '%s || exit 1' "$g" ;;
    echo-status) printf '%s%s%s' "$g" "$s" 'echo "EXIT=$?"' ;;
    dropped-exit) printf '%s%s%s%s%s' "$g" "$s" 'rc=$?' "$s" 'echo "EXIT=$rc"' ;;
    pipe-tail) printf '%s | tail -5' "$g" ;;
    quoted-exit) printf '%s%s%s%s%s' "$g" "$s" 'rc=$?' "$s" 'exit "$rc"' ;;
    and-echo) printf '%s && echo ok' "$g" ;;
    *) return 1 ;;
  esac
}
# `rc=$?` を独立した行で受ける本文か（表示の行を足せる位置がある）
body_has_rc_line() {
  case "$1" in propagate | dropped-exit | quoted-exit) return 0 ;; *) return 1 ;; esac
}
# 文の区切りを持つ本文か（`;` の 1 行形が改行の形と別の文字列になる）
body_has_separator() {
  case "$1" in propagate | echo-status | dropped-exit | quoted-exit) return 0 ;; *) return 1 ;; esac
}

# 準備の行: 足しても判定が変わらない集合。最後の 2 形は heredoc でスクリプトを書く行で、
# 終端まである形と、hook が本文と終端を落とした後に検出器へ届く開始行だけの形
PREP=(
  'cd /path/to/repo'
  'cd /path/to/repo || exit 2'
  'SP=/tmp/sp'
  'LOG="$SP/run.log"'
  'A=1 B=2'
  'export FOO=bar'
  'export A=1 B=2'
  'mkdir -p /tmp/sp'
  'mkdir -p /tmp/sp || exit 2'
  'set -u'
  'echo "start"'
  "printf 'start\\n'"
  '# comment'
  ''
  'git status --short'
  'rm -f /tmp/sp/run.log'
  'test -d /tmp/sp || exit 2'
  '[ -d /tmp/sp ] || exit 2'
  'umask 022'
  'python3 -c "import PIL" || exit 3'
  '[ "$(git rev-parse --show-toplevel)" = "/path/to/repo" ] || exit 2'
  'if [ -z "$ROOT" ]; then echo "missing" >&2; exit 2; fi'
  '[ "$(git rev-parse --show-toplevel)" = "/path/to/repo" ] || { echo "root mismatch" >&2; exit 2; }'
  "cat > /tmp/sp/x.sh <<'EOF'${NL}echo hi${NL}EOF"
  "cat > /tmp/sp/x.sh <<'EOF'"
  "python3 - <<'EOF' > /tmp/sp/prompt.txt${NL}print('hi')${NL}EOF"
  "python3 - <<'EOF' > /tmp/sp/prompt.txt"
)
# 表示・ログ要約の行: rc を受けた後へ足しても判定が変わらない集合
SHOW_LINES=(
  'tail -n 15 /tmp/sp/run.log'
  'echo "done at $(date)"'
  'wc -l /tmp/sp/run.log'
  '# comment'
  ''
  "printf 'rc=%s\\n' \"\$rc\""
  'cat /tmp/sp/run.log | tail -3'
  'grep -nE "FAIL|ERROR" /tmp/sp/run.log | grep -v "ignore" | tail -8'
  'grep -c FAIL /tmp/sp/run.log'
  "sed -n '1,5p' /tmp/sp/run.log"
  'ls -la /tmp/sp'
  'tail -n 15 /tmp/sp/run.log > /tmp/sp/tail.txt'
)
# 現行の検出器で判定が変わる形（PX）。足すと、伝播している本文でもその行を名指して止める
# （出力をファイルへ残す起動なので、終了コードを落とした検査と字面で区別できない）
PINNED_PREP=(
  'date > /tmp/sp/started-at.txt'
)
# 検出器の語彙に無い行（PU / PN）。返している本文は止めず、返していない本文は止める。準備の行（PREP）と違い、
# 返していない本文ではこの行も名指すので、止める・止めないだけを比べる
UNKNOWN_LINES=(
  'date'
  'uptime'
  'pwd'
  'ls'
  'node -v'
  'git rev-parse HEAD'
  'git log -1'
  'zorblax --stat'
  'zorblax --stat | quuxify -c1-300'
  'node scripts/check-prerequisites.mjs'
  'TS=$(date +%s)'
  'TS=`date +%s`'
  'A=1 B=$(pwd)'
  ': > /tmp/sp/run.log'
)
# ゲートの前にだけ置く行。読み込むファイルは rc を書き換えられるので、rc を受けた後では止める
SOURCE_LINES=('. ./env.sh' 'source ./env.sh')
# 準備の行を 2 つ並べるときの相手（PQ）
CARRIERS=(
  'cd /path/to/repo || exit 2'
  'mkdir -p /tmp/sp'
  'SP=/tmp/sp'
  'echo "start"'
)

V_DEC=""
V_TAG=""
V_LINE=""
V_ALL=""
# 背景実行の判定（hook が使う方）を取る。$1 = 検出器、$2 = 本文。
# V_DEC = allow / deny / error、V_TAG / V_LINE = 最初の 1 件、V_ALL = 全件の「タグ:論理行」
# （行番号と字下げは落とす）。検出器が失敗したら V_DEC=error（判定を返さないことを緑へ倒さない）
verdict() {
  local det="$1" text="$2" out one rest tag line
  V_DEC=""
  V_TAG=""
  V_LINE=""
  V_ALL=""
  if ! out="$(
    # shellcheck source=../lib/exit-code-guard.sh
    . "$det" || exit 97
    export ff_exit_code_any_launch=1
    exit_code_scan <<<"$text"
  )"; then
    V_DEC=error
    return 0
  fi
  if [ -z "$out" ]; then
    V_DEC=allow
    return 0
  fi
  V_DEC=deny
  while IFS= read -r one || [ -n "$one" ]; do
    rest="${one#*:}"
    tag="${rest%%:*}"
    line="${rest#*:}"
    line="${line#"${line%%[![:space:]]*}"}"
    if [ -z "$V_ALL" ]; then
      V_TAG="$tag"
      V_LINE="$line"
    fi
    V_ALL="${V_ALL}${tag}:${line}${NL}"
  done <<<"$out"
}

REL_DETAIL=""
B_DEC=""
B_ALL=""
# 基準の判定を B_* へ取る（同じ基準へ行を足した本文を続けて比べるので、基準は 1 回だけ判定する）
set_base() { # <検出器> <基準の本文>
  verdict "$1" "$2"
  B_DEC="$V_DEC"
  B_ALL="$V_ALL"
}
# 関係を 1 件検査する。比べる範囲は full = 検出の一覧（タグと名指す行）、dec = 止める・止めないだけ。
# 戻り値 0 = 一致
relation_holds() { # <検出器> <行を足した本文> <範囲> — 直前の set_base の基準と比べる
  verdict "$1" "$2"
  REL_DETAIL="基準=[${B_DEC}] 結果=[${V_DEC}:${V_TAG}] 名指し=[${V_LINE}]"
  if [ "$B_DEC" = error ] || [ "$V_DEC" = error ]; then return 1; fi
  if [ "$B_DEC" != "$V_DEC" ]; then return 1; fi
  if [ "$3" = dec ]; then return 0; fi
  if [ "$B_ALL" != "$V_ALL" ]; then return 1; fi
  return 0
}

# 各行を 2 文字下げた本文を返す
indent_text() {
  local line out=""
  while IFS= read -r line || [ -n "$line" ]; do
    out="${out}  ${line}${NL}"
  done <<<"$1"
  printf '%s' "${out%"$NL"}"
}

# 行を rc の行の直後へ差し込んだ本文を返す。$1 = 本文（改行区切り）、$2 = 足す行。
# rc の行が無ければ元の本文をそのまま返す（呼び出し側が差し込めたことを確かめる）
insert_after_rc() {
  local line out="" done_ins=0
  while IFS= read -r line || [ -n "$line" ]; do
    out="${out}${line}${NL}"
    if [ "$done_ins" -eq 0 ] && [ "$line" = 'rc=$?' ]; then
      out="${out}${2}${NL}"
      done_ins=1
    fi
  done <<<"$1"
  printf '%s' "${out%"$NL"}"
}

echo "prefix-invariance: 集合（空振り検出）"
if [ "${#PREP[@]}" -ge 27 ]; then ok "準備の行が ${#PREP[@]} 形ある"; else bad "準備の行が少ない（${#PREP[@]} 形）"; fi
if [ "${#SHOW_LINES[@]}" -ge 12 ]; then ok "表示・ログ要約の行が ${#SHOW_LINES[@]} 形ある"; else bad "表示・ログ要約の行が少ない（${#SHOW_LINES[@]} 形）"; fi
if [ "${#PINNED_PREP[@]}" -eq 1 ]; then
  ok "判定が変わる形の名簿が 1 形ある"
else
  bad "判定が変わる形の名簿の件数が違う（準備 ${#PINNED_PREP[@]}）"
fi
if [ "${#GATES[@]}" -eq 2 ] && [ "${#BODY_NAMES[@]}" -eq 8 ] && [ "${#BODY_EXPECT_NAMED[@]}" -eq 8 ] && [ "${#BODY_EXPECT_OTHER[@]}" -eq 8 ]; then
  ok "本文の集合が 16 形ある"
else
  bad "本文の集合の件数が違う（ゲート ${#GATES[@]} / 種類 ${#BODY_NAMES[@]}）"
fi

echo "prefix-invariance: PB — 基準の判定"
gi=0
for g in "${GATES[@]}"; do
  bi=0
  for kind in "${BODY_NAMES[@]}"; do
    if [ "$gi" -eq 0 ]; then want="${BODY_EXPECT_NAMED[$bi]}"; else want="${BODY_EXPECT_OTHER[$bi]}"; fi
    verdict "$DETECTOR" "$(body_text "$g" "$kind" nl)"
    got="$V_DEC"
    if [ "$V_DEC" = deny ]; then got="deny:${V_TAG}"; fi
    if [ "$got" = "$want" ]; then ok "ゲート ${gi} の ${kind}: ${got}"; else bad "ゲート ${gi} の ${kind}: 期待 ${want} / 実際 ${got}"; fi
    bi=$((bi + 1))
  done
  gi=$((gi + 1))
done

# 関係の検査を回し、食い違った件数を数える。1 件ずつは出さず、食い違いだけを名指す
GROUP_N=0
GROUP_BAD=0
check() { # <基準の本文> <行を足した本文> <範囲> <ラベル> — 直前の set_base の基準と比べる
  GROUP_N=$((GROUP_N + 1))
  if [ "$1" = "$2" ]; then
    GROUP_BAD=$((GROUP_BAD + 1))
    echo "    ✗ ${4}: 行を足した本文が基準と同じ（比べていない）" >&2
  elif ! relation_holds "$DETECTOR" "$2" "$3"; then
    GROUP_BAD=$((GROUP_BAD + 1))
    echo "    ✗ ${4}: ${REL_DETAIL}" >&2
  fi
}
close_group() { # <見出し> <件数の下限>
  if [ "$GROUP_N" -lt "$2" ]; then
    bad "${1}: 検査した件数が下限（${2}）を割った（${GROUP_N} 件）"
  elif [ "$GROUP_BAD" -eq 0 ]; then
    ok "${1}: ${GROUP_N} 件すべて、期待どおりの判定になる"
  else
    bad "${1}: ${GROUP_N} 件中 ${GROUP_BAD} 件で判定が変わった（上の ✗ 行）"
  fi
  GROUP_N=0
  GROUP_BAD=0
}

echo "prefix-invariance: PP — 準備の行を 1 つ足す"
gi=0
for g in "${GATES[@]}"; do
  for kind in "${BODY_NAMES[@]}"; do
    base="$(body_text "$g" "$kind" nl)"
    set_base "$DETECTOR" "$base"
    for p in "${PREP[@]}"; do
      check "$base" "${p}${NL}${base}" full "ゲート ${gi} の ${kind} の前に [${p%%"$NL"*}]"
    done
  done
  gi=$((gi + 1))
done
close_group "PP" 432

echo "prefix-invariance: PQ — 準備の行を 2 つ並べて足す"
for pair_body in "1 propagate" "0 dropped-exit"; do
  gi="${pair_body%% *}"
  kind="${pair_body#* }"
  base="$(body_text "${GATES[$gi]}" "$kind" nl)"
  set_base "$DETECTOR" "$base"
  for p in "${PREP[@]}"; do
    for c in "${CARRIERS[@]}"; do
      check "$base" "${p}${NL}${c}${NL}${base}" full "ゲート ${gi} の ${kind} の前に [${p%%"$NL"*}] ⏎ [${c}]"
      check "$base" "${c}${NL}${p}${NL}${base}" full "ゲート ${gi} の ${kind} の前に [${c}] ⏎ [${p%%"$NL"*}]"
    done
  done
done
close_group "PQ" 432

echo "prefix-invariance: PD — rc を受けた後に表示・ログ要約の行を足す"
gi=0
for g in "${GATES[@]}"; do
  for kind in "${BODY_NAMES[@]}"; do
    if body_has_rc_line "$kind"; then
      base="$(body_text "$g" "$kind" nl)"
      set_base "$DETECTOR" "$base"
      for d in "${SHOW_LINES[@]}"; do
        check "$base" "$(insert_after_rc "$base" "$d")" full "ゲート ${gi} の ${kind} の rc の後に [${d}]"
      done
    fi
  done
  gi=$((gi + 1))
done
close_group "PD" 72

echo "prefix-invariance: PS / PI — 区切りと字下げ"
gi=0
for g in "${GATES[@]}"; do
  for kind in "${BODY_NAMES[@]}"; do
    base="$(body_text "$g" "$kind" nl)"
    set_base "$DETECTOR" "$base"
    if body_has_separator "$kind"; then
      check "$base" "$(body_text "$g" "$kind" semi)" dec "ゲート ${gi} の ${kind} の ; 区切りの 1 行形"
    fi
    check "$base" "$(indent_text "$base")" full "ゲート ${gi} の ${kind} の字下げ"
  done
  gi=$((gi + 1))
done
close_group "PS / PI" 24

# 知らない語の行 x を足した本文を組み立てる。$1 = 形、$2 = ゲートの起動、$3 = 足す行
unknown_body() {
  local g="$2" x="$3"
  case "$1" in
    # 返している（PU）
    before) printf '%s\n%s\n%s' "$x" "$g" 'rc=$?; echo "EXIT=$rc"; exit $rc' ;;
    before-semi) printf '%s; %s; %s' "$x" "$g" 'rc=$?; echo "EXIT=$rc"; exit $rc' ;;
    after) printf '%s\n%s\n%s\n%s' "$g" 'rc=$?' "$x" 'exit "$rc"' ;;
    after-same) printf '%s\n%s; %s; %s' "$g" 'rc=$?' "$x" 'exit $rc' ;;
    around-semi) printf '%s; %s; %s; %s; %s' "$x" "$g" 'rc=$?' "$x" 'exit $rc' ;;
    # 返していない（PN）
    before-no-exit) printf '%s\n%s\n%s' "$x" "$g" 'rc=$?; echo "EXIT=$rc"' ;;
    before-exit0) printf '%s\n%s\n%s' "$x" "$g" 'rc=$?; echo "EXIT=$rc"; exit 0' ;;
    before-overwrite) printf '%s\n%s\n%s' "$x" "$g" 'rc=$?; rc=0; exit $rc' ;;
    between) printf '%s\n%s\n%s' "$g" "$x" 'rc=$?; echo "EXIT=$rc"; exit $rc' ;;
    after-no-exit) printf '%s\n%s\n%s' "$g" 'rc=$?' "$x" ;;
    after-same-exit0) printf '%s\n%s; %s; %s' "$g" 'rc=$?' "$x" 'exit 0' ;;
    after-same-overwrite) printf '%s\n%s; %s; %s' "$g" 'rc=$?; rc=0' "$x" 'exit $rc' ;;
    *) return 1 ;;
  esac
}
expect_verdict() { # <期待 allow|deny> <本文> <ラベル>
  GROUP_N=$((GROUP_N + 1))
  verdict "$DETECTOR" "$2"
  if [ "$V_DEC" != "$1" ]; then
    GROUP_BAD=$((GROUP_BAD + 1))
    echo "    ✗ ${3}: 期待=[${1}] 結果=[${V_DEC}:${V_TAG}] 名指し=[${V_LINE}]" >&2
  fi
}

echo "prefix-invariance: PU — 知らない語の行を足しても、返している本文は止めない"
for g in "${GATES[@]}"; do
  for x in "${UNKNOWN_LINES[@]}"; do
    for form in before before-semi after after-same around-semi; do
      expect_verdict allow "$(unknown_body "$form" "$g" "$x")" "${form} [${x}] ゲート [${g%% >*}]"
    done
  done
  for x in "${SOURCE_LINES[@]}"; do
    expect_verdict allow "$(unknown_body before "$g" "$x")" "before [${x}] ゲート [${g%% >*}]"
  done
done
close_group "PU" 134

echo "prefix-invariance: PN — 知らない語の行を足した本文でも、返していなければ止める"
for g in "${GATES[@]}"; do
  for x in "${UNKNOWN_LINES[@]}"; do
    for form in before-no-exit before-exit0 before-overwrite between after-no-exit after-same-exit0 after-same-overwrite; do
      expect_verdict deny "$(unknown_body "$form" "$g" "$x")" "${form} [${x}] ゲート [${g%% >*}]"
    done
  done
  for x in "${SOURCE_LINES[@]}"; do
    expect_verdict deny "$(unknown_body after-same "$g" "$x")" "after-same [${x}] ゲート [${g%% >*}]"
  done
done
# 宣言した検査は、出力をファイルへ向けていなくても終了コードを落とせない（引用符の中と、宣言と紛らわしい別名の対照つき）
export FF_EXIT_CODE_GUARD_GATES='npm run lint'
expect_verdict deny "$(unknown_body before "${GATES[1]}" 'npm run lint')" "宣言した検査を前に置く"
expect_verdict deny "$(unknown_body before "${GATES[1]}" 'bash -c "npm run lint"')" "宣言した検査を引用符の中に置く"
expect_verdict allow "$(unknown_body before "${GATES[1]}" 'npm run lint:list')" "宣言していない別名を前に置く"
unset FF_EXIT_CODE_GUARD_GATES
close_group "PN" 189

echo "prefix-invariance: PX — 現行の検出器で判定が変わる形"
gi=0
for g in "${GATES[@]}"; do
  base="$(body_text "$g" propagate nl)"
  for p in "${PINNED_PREP[@]}"; do
    verdict "$DETECTOR" "${p}${NL}${base}"
    if [ "$V_DEC" = deny ] && [ "$V_TAG" = gate-exit-dropped ] && [ "$V_LINE" = "$p" ]; then
      ok "ゲート ${gi}: 準備の位置の [${p}] はその行を名指して止める"
    else
      bad "ゲート ${gi}: 準備の位置の [${p}] の判定が名簿と違う: [${V_DEC}:${V_TAG}] 名指し=[${V_LINE}]（通す側へ変えたなら名簿から PREP か UNKNOWN_LINES へ移す）"
    fi
  done
  gi=$((gi + 1))
done

echo "prefix-invariance: PM — 変異検出"
# 返している本文は先読み（bg_propagates。Issue `#3322`）が通すので、行ごとの規則を外しても判定が変わらない。
# 変異は行ごとの規則を単独で測るものなので、先読みを切ったコピーを土台にする
NO_PEEK="$TEST_TMP/no-peek.sh"
awk '$0 == "  bg_body_ok = bg_propagates()" { print "  bg_body_ok = 0"; next } { print }' "$DETECTOR" >"$NO_PEEK"
verdict "$NO_PEEK" "$(unknown_body before "${GATES[1]}" 'zorblax --stat')"
if [ "$V_DEC" = deny ]; then ok "先読みを切ると、知らない語の行を前に置いた本文が止まる（変異の土台）"; else bad "先読みを切っても判定が変わらない: [${V_DEC}:${V_TAG}]"; fi
# 検出器の規則を 1 つ外したコピーを作る。置換が当たらなければ失敗を返す（呼び出し側が赤にする）
mutant() { # <名前> <awk プログラム>
  local out="$TEST_TMP/$1.sh"
  awk "$2" "$NO_PEEK" >"$out" 2>/dev/null || return 1
  if cmp -s "$NO_PEEK" "$out"; then return 1; fi
  printf '%s' "$out"
}
# 変異した検出器で、判定が変わる行（1 つ足す形。名簿外のゲートの propagate に当てる）の集合を返す
flipped_lines() { # <検出器> <prep|show>
  local det="$1" base text x out=""
  base="$(body_text "${GATES[1]}" propagate nl)"
  set_base "$det" "$base"
  if [ "$2" = prep ]; then
    for x in "${PREP[@]}"; do
      text="${x}${NL}${base}"
      if ! relation_holds "$det" "$text" full; then out="${out}[${x%%"$NL"*}]"; fi
    done
  else
    for x in "${SHOW_LINES[@]}"; do
      text="$(insert_after_rc "$base" "$x")"
      if ! relation_holds "$det" "$text" full; then out="${out}[${x}]"; fi
    done
  fi
  printf '%s' "$out"
}
pm_expect() { # <名前> <awk プログラム> <prep|show> <期待する集合> <説明>
  local m got
  if ! m="$(mutant "$1" "$2")" || [ -z "$m" ]; then
    bad "${1}: 変異の置換が検出器に当たらない（検出器の該当行が変わった）"
    return 0
  fi
  got="$(flipped_lines "$m" "$3")"
  if [ "$got" = "$4" ]; then ok "${1}: ${5}"; else bad "${1}: 判定が変わる行の集合が違う: [${got}]（期待: [${4}]）"; fi
}
# PM1: シェルの状態を変えるだけの組み込みを起動に数える
pm_expect pm1 'index($0, "if (w ~ /^(set|shopt|unset|umask|trap)$/) return 0") { next } { print }' prep \
  '[set -u][umask 022]' \
  "set / umask を起動に数えると、その 2 形だけが判定を変える"
# PM2: rc 保持中（g_state == 2）のログ要約スキップを外すと、ログ要約 5 形が判定を変える
pm_expect pm2 'index($0, "if (skip_other_launch && is_log_summary_seg(s)) return is_named_gate(s)") { next } { print }' show \
  '[grep -nE "FAIL|ERROR" /tmp/sp/run.log | grep -v "ignore" | tail -8][grep -c FAIL /tmp/sp/run.log][sed -n '\''1,5p'\'' /tmp/sp/run.log][ls -la /tmp/sp][tail -n 15 /tmp/sp/run.log > /tmp/sp/tail.txt]' \
  "rc 保持中のログ要約スキップを外すと、grep / sed / ls / ファイル書き出し tail の 5 形が判定を変える"
# PM3: cd / export を起動に数える
pm_expect pm3 'index($0, "if (w ~ /^(cd|pushd|popd|export|exit|return)$/) return 0") { next } { print }' prep \
  '[cd /path/to/repo][export FOO=bar][export A=1 B=2]' \
  "cd / export を起動に数えると、その 3 形だけが判定を変える（cd … || exit 2 は fail-fast の形として通ったまま）"
# PM4: 表示の語がファイルへ書く形を、表示のまま数える（g_state == 0 の単体ファイル書き込みで変異前後の反転を確認）
if m4="$(mutant pm4 'index($0, "if (index(t, \">\") || index(t, \"<<\")) return 0") { next } { print }')" && [ -n "$m4" ]; then
  pm4_input="tail -n 15 /tmp/sp/run.log > /tmp/sp/tail.txt${NL}echo \"EXIT=\$?\""
  verdict "$DETECTOR" "$pm4_input"
  if [ "$V_DEC" != deny ] || [ "$V_TAG" != gate-exit-dropped ]; then
    bad "pm4: 変異前の検出器が単体のファイル書き出し tail を gate-exit-dropped で止めていない: [${V_DEC}:${V_TAG}]"
  else
    verdict "$m4" "$pm4_input"
    if [ "$V_DEC" = allow ]; then
      ok "pm4: ファイルへ書く形の除外を外すと、単体のファイル書き出し tail + echo EXIT=\$? が gate-exit-dropped から素通しへ反転する"
    else
      bad "pm4: ファイルへ書く形の除外を外しても判定が変わらない: [${V_DEC}:${V_TAG}]"
    fi
  fi
else
  bad "pm4: 変異の置換が検出器に当たらない（検出器の該当行が変わった）"
fi

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✗ prefix-invariance: ${FAIL} 件失敗（成功 ${PASS} 件）" >&2
  REACHED_END=1
  exit 1
fi
echo "✅ prefix-invariance: all ${PASS} checks passed"
REACHED_END=1
exit 0
