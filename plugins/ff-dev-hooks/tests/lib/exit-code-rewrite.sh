#!/usr/bin/env bash
# 値を評価せず、一意な producer | tail/head + echo rc と producer | tail && next を書き換える。
# 単一は 1 区間。; で区切った同じ形の並びは、最初の非 0 で終わる 1 本にまとめる。
# producer | tail && next に限り、先頭の `cd <絶対パス> &&` 1 段を前置として残す。
# 一意でない区間・関数・サブシェル・背景起動は非 0（書き換えない）。bash 3.2 互換。
# 出力は一時ファイルではなくシェル変数へ受ける。bash -c の本文で rm を呼ぶと、Claude Code
# 組み込みの削除コマンドの安全確認が本文を検査できず拒否するため（実測）。
ff_exit_code_simple_segment() {
  local segment="$1"
  case "$segment" in
    *'|'*|*';'*|*'&'*|*'<'*|*'>'*|*'$'*|*'`'*|*'('*|*')'*|*'{'*|*'}'*|*'['*|*']'*|*'\'*|*'*'*|*'?'*|*'#'*|*$'\n'*) return 1 ;;
    *[[:blank:]]cd\ *) return 1 ;;
  esac
  case "${segment%%[[:blank:]]*}" in
    bash|sh|node|python|python3|npm|pnpm|npx|timeout|git|printf|test|true|false|cat|ls|rg|grep|tsc|tsx|vitest|/*|./*|../*) return 0 ;;
    gh) [ "${2:-}" = after ]; return ;;
  esac
  return 1
}

# producer の標準出力（stderr_redirect が ' 2>&1' なら標準エラーも）を EOF まで変数へ受け、
# 終了コードを ff_rc に残す本文の 2 行。末尾の改行を落とさないよう、cat が EOF まで
# 読み切った後（背景の子が後から書く分も含む）に番兵 x を足し、使う側で外す。
ff_exit_code_capture_lines() {
  printf '%s\n' "ff_out=\"\$(set -o pipefail; ( $1 )$2 | { cat; printf x; })\"" 'ff_rc=$?'
}

# 1 文 1 行の本文を `; ` で 1 行に繋ぎ、単一引用符で囲んだ bash -c の引数にする。
# %q の $'…'（ANSI-C 引用）は、Claude Code が「エスケープを含むテキストは実行前に検査できない」
# として承認待ちにするため使わない（実測）。本文中の ' は '\'' で継ぐ。
ff_exit_code_bash_c() {
  local s="${1//$'\n'/; }" out="'" q="'"
  while [[ "$s" == *"$q"* ]]; do
    out="${out}${s%%"$q"*}${q}\\${q}${q}"
    s="${s#*"$q"}"
  done
  out="bash -c ${out}${s}${q}"
  # 1 行に繋いだ後の引数も構文検査を通らなければ書き換えない。
  printf '%s\n' "$out" | bash -n 2>/dev/null || return 1
  printf '%s' "$out"
}

# 先頭の `cd <絶対パス> && ` を切り出す。成功時は ff_cd_prefix に `cd … && ` を、
# ff_cd_rest に残りを入れる。絶対パスは / または X:/ で始まり、展開・引用の入れ子・
# 区切りを含まない素の語、二重引用（$ ` \ ! " を含まない）、単一引用のいずれか。
ff_exit_code_cd_prefix() {
  local original="$1" re_plain re_double re_single
  re_plain='^([[:blank:]]*cd[[:blank:]]+(/|[A-Za-z]:/)[^][[:space:]"'\''$`\;&|<>(){}*?#~!=]*[[:blank:]]+&&[[:blank:]]+)(.*)$'
  re_double='^([[:blank:]]*cd[[:blank:]]+"(/|[A-Za-z]:/)[^"$`\!]*"[[:blank:]]+&&[[:blank:]]+)(.*)$'
  re_single='^([[:blank:]]*cd[[:blank:]]+'\''(/|[A-Za-z]:/)[^'\'']*'\''[[:blank:]]+&&[[:blank:]]+)(.*)$'
  [[ "$original" != *$'\n'* ]] || return 1
  if [[ "$original" =~ $re_plain ]] || [[ "$original" =~ $re_double ]] || [[ "$original" =~ $re_single ]]; then
    ff_cd_prefix="${BASH_REMATCH[1]}"
    ff_cd_rest="${BASH_REMATCH[3]}"
    return 0
  fi
  return 1
}

ff_exit_code_rewrite_chain() {
  local original="$1" pattern producer count after stderr_redirect="" body prefix=""
  [[ "$original" != *$'\r'* ]] || return 1
  printf '%s\n' "$original" | bash -n 2>/dev/null || return 1
  if ff_exit_code_cd_prefix "$original"; then
    prefix="$ff_cd_prefix"
    original="$ff_cd_rest"
  fi
  pattern='^[[:blank:]]*([^|;]+)[[:blank:]]+[|][[:blank:]]+tail[[:blank:]]+(-[0-9]+|-n[[:blank:]]+[0-9]+)[[:blank:]]+&&[[:blank:]]+([^|;]+)[[:blank:]]*$'
  [[ "$original" =~ $pattern ]] || return 1
  producer="${BASH_REMATCH[1]}"; count="${BASH_REMATCH[2]}"; after="${BASH_REMATCH[3]}"
  while [[ "$producer" = *[[:blank:]] ]]; do producer="${producer%?}"; done
  while [[ "$producer" = [[:blank:]]* ]]; do producer="${producer#?}"; done
  case "$producer" in
    *' 2>&1') producer="${producer% 2>&1}"; stderr_redirect=' 2>&1' ;;
  esac
  ff_exit_code_simple_segment "$producer" && ff_exit_code_simple_segment "$after" after || return 1
  # 元のパイプと同様、書き手が閉じるまで標準出力を読み切る（コマンド置換は EOF まで待つ）。
  # tail はパイプでなくプロセス置換で受け、その終了コードを ff_tail_rc に直接残す。
  body="$(ff_exit_code_capture_lines "$producer" "$stderr_redirect"
    printf '%s\n' 'ff_tail_rc=0' \
      "tail $count < <(printf %s \"\${ff_out%x}\") || ff_tail_rc=\$?" \
      'if [ "$ff_rc" -ne 0 ]; then exit "$ff_rc"; fi' \
      'exit "$ff_tail_rc"')"
  printf '%s\n' "$body" | bash -n 2>/dev/null || return 1
  # 前置の cd と後続をシェル本文に入れず、ホストの権限判定に元のコマンドを見せる。
  body="$(ff_exit_code_bash_c "$body")" || return 1
  printf '%s%s && %s\n' "$prefix" "$body" "$after"
}

# 区間 1 つ分の本文を ff_u_piece へ入れる（終了コードの表示まで。exit は呼び出し側）。
ff_exit_code_take_unit() {
  local original="$1" pattern producer filter count label
  pattern='^[[:blank:]]*([^|;]+)[[:blank:]]+[|][[:blank:]]+(tail|head)[[:blank:]]+(-[0-9]+|-n[[:blank:]]+[0-9]+)[[:blank:]]*;[[:blank:]]*echo[[:blank:]]+"?([A-Za-z_][A-Za-z0-9_]*=)?(\$\?|\$\{PIPESTATUS\[0\]\})"?[[:blank:]]*$'
  [[ "$original" =~ $pattern ]] || return 1
  producer="${BASH_REMATCH[1]}"; filter="${BASH_REMATCH[2]}"
  count="${BASH_REMATCH[3]}"; label="${BASH_REMATCH[4]:-EXIT=}"
  # 末尾の stderr 結合だけを認め、他の構文/展開/前置コマンドには触れない。
  while [[ "$producer" = *' ' ]]; do producer="${producer% }"; done
  producer="${producer% 2>&1}"
  while [[ "$producer" = ' '* || "$producer" = $'\t'* ]]; do producer="${producer#?}"; done
  ff_exit_code_simple_segment "$producer" || return 1
  # producer は元の標準入力を継承する（本文は引数で渡すため）。
  ff_u_piece="$(ff_exit_code_capture_lines "$producer" ' 2>&1'
    printf '%s\n' "printf %s \"\${ff_out%x}\" | $filter $count" \
      "echo \"$label\$ff_rc\"")"
}

ff_exit_code_rewrite_one() {
  local original="$1" body
  ff_exit_code_take_unit "$original" || return 1
  printf '%s\n' "$original" | bash -n 2>/dev/null || return 1
  body="${ff_u_piece}"$'\n''exit "$ff_rc"'
  printf '%s\n' "$body" | bash -n 2>/dev/null || return 1
  body="$(ff_exit_code_bash_c "$body")" || return 1
  printf '%s\n' "$body"
}

ff_exit_code_rewrite_many() {
  local original="$1" rest matched sep n=0 body piece
  local -a pieces
  local unit_re='^[[:blank:]]*([^|;]+)[[:blank:]]+[|][[:blank:]]+(tail|head)[[:blank:]]+(-[0-9]+|-n[[:blank:]]+[0-9]+)[[:blank:]]*;[[:blank:]]*echo[[:blank:]]+"?([A-Za-z_][A-Za-z0-9_]*=)?(\$\?|\$\{PIPESTATUS\[0\]\})"?[[:blank:]]*'
  printf '%s\n' "$original" | bash -n 2>/dev/null || return 1
  rest="$original"
  while [[ "$rest" =~ $unit_re ]]; do
    matched="${BASH_REMATCH[0]}"
    ff_exit_code_take_unit "$matched" || return 1
    pieces[n]="$ff_u_piece"
    n=$((n + 1))
    rest="${rest#"$matched"}"
    [ -n "$rest" ] || break
    [[ "$rest" =~ ^[[:blank:]]*\;[[:blank:]]* ]] || return 1
    sep="${BASH_REMATCH[0]}"
    rest="${rest#"$sep"}"
    [ -n "$rest" ] || break
  done
  [ "$n" -ge 2 ] || return 1
  [ -z "$rest" ] || return 1
  body=""
  for piece in "${pieces[@]}"; do
    body="${body}${piece}"$'\n''if [ "$ff_rc" -ne 0 ]; then exit "$ff_rc"; fi'$'\n'
  done
  body="${body}exit 0"
  printf '%s\n' "$body" | bash -n 2>/dev/null || return 1
  body="$(ff_exit_code_bash_c "$body")" || return 1
  printf '%s\n' "$body"
}

ff_exit_code_rewrite() {
  local original="$1" out
  if out="$(ff_exit_code_rewrite_chain "$original")"; then
    printf '%s\n' "$out"
    return 0
  fi
  if out="$(ff_exit_code_rewrite_one "$original")"; then
    printf '%s\n' "$out"
    return 0
  fi
  ff_exit_code_rewrite_many "$original"
}
