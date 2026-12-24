#!/usr/bin/env bash
#
# 同じ Issue のブランチ作成と PR 作成を静的に見つける共有ヘルパ。
# PreToolUse の hooks/guard-issue-collision.sh が停止文だけを持ち、判定はここ。
# 字句解析は tests/lib/review-shell-lex.sh、同じ呼び出しの作業ディレクトリの追跡は tests/lib/shell-cwd-track.sh。
#
# ff_issue_collision_judge <コマンド> <cwd>
#   stdout の 1 行目:
#     allow
#     deny
#     note
#   deny の続きは:
#     `issue <番号>`（衝突した番号だけ）
#     `pr <番号>`
#     `branch <名前>\t<作成者>\t<worktree>`（見つかったリモートブランチの最後のコミット作成者と worktree checkout 有無。取得不能時は `不明`）
#     `rewrite <行>`（衝突した各区間のコマンド直前へ `FF_ISSUE_COLLISION_ACK=1 ` を付けた書き換え案。複数行コマンドは行ごとに前置）
#     `side <理由>`
#   note の 2 行目以降は、照会できなかった理由・操作を止めていないこと・手で確かめる方法（入力の値は含めない）。
#   rc は常に 0。呼び出し側は 1 行目で分岐する。
#
# ブランチ作成（git switch -c/-C/--create、git checkout -b/-B、git worktree add -b/-B）は、
# 作る名前が <type>/#N-<slug> のときだけ照会する。
# open PR の件名か本文が N を閉じる、またはリモートの refs/heads/*/#N-* があれば止める。
# gh pr create（別名 gh pr new）は、件名か本文から閉じる N を読み、同じ条件で止める。本文は
# --body / -b（-b<本文> を含む）・--body-file / -F・$(cat <<'EOF' … EOF) の heredoc から読む。
# 本文ファイルは、パスが字面で決まり（同じ呼び出しの字面の代入を含む）、通常のファイルで、読める場合だけ
# 先頭 256 KiB を読む。変数・置換が残るパスや FIFO などは開かず、理由を付けて未確認と知らせる。
# 自分のブランチ（--head の値、無ければ PR を作る場所の現在ブランチ）のリモートと、自分のブランチを head に
# 持つ open PR は衝突に数えない（push した自分のブランチから PR を作る通常の手順）。
# --repo で別のリポジトリを指すときは、gh の照会をそのリポジトリへ向け、リモートブランチは照会しない。
# 照会が失敗した・50 件で打ち切られて一致が無い・本文を読めない・自分のブランチを確定できないときは note（止めない）。
# 片方でも実在を確認できたら、もう片方が失敗しても止める。
# 区間先頭の FF_ISSUE_COLLISION_ACK=1 はその区間だけ通す。プロセス環境は見ない。
#
# 作業ディレクトリは、ホストの cwd に同じ呼び出しの cd / pushd / popd・括弧のサブシェル・代入だけの文を当てて決める。
# 照会は照会する場所（ブランチ作成の git が動く場所、PR を作る場所と --head / --repo の組）ごとに、
# git ls-remote と gh pr list を並行に 1 回ずつ行い、結果の解釈は jq と awk を 1 回ずつ通す
# （別のリポジトリの番号を最初のリポジトリへ照会しない。集約入口の子の時間枠を、PR の件数・番号の数に
# 比例して使い切らない）。
#
# 限界: $(…) の中の git / gh、引用符の中の文字列、--fill で本文を作る形（本文を読めないので note）は見ない。

ff_ic_is_assignment() {
  case "$1" in
    [A-Za-z_]*=*) return 0 ;;
  esac
  return 1
}

ff_ic_is_ack() {
  local t="$1" val
  case "$t" in
    FF_ISSUE_COLLISION_ACK=*) val="${t#FF_ISSUE_COLLISION_ACK=}" ;;
    *) return 1 ;;
  esac
  val="$(ff_cwd_unquote "$val")"
  [ "$val" = 1 ]
}

# ブランチ名から /#N- の N を stdout へ。該当しなければ空。
ff_ic_issue_from_branch() {
  local name="$1" rest digits
  case "$name" in
    *'/#'[0-9]*) ;;
    *) return 0 ;;
  esac
  rest="${name#*#}"
  digits=""
  while [ -n "$rest" ]; do
    case "$rest" in
      [0-9]*) digits="${digits}${rest%"${rest#?}"}"; rest="${rest#?}" ;;
      -*)
        [ -n "$digits" ] && printf '%s' "$digits"
        return 0 ;;
      *) return 0 ;;
    esac
  done
}

# 1 行 1 件の「<鍵>\t<テキスト>」を読み、テキスト中の closing keyword に隣接する Issue 番号を
# 「<鍵>\t<番号>」で出す（大文字小文字は区別しない）。
_FF_IC_CLOSING_AWK='
  function isw(c) { return (c ~ /[a-z0-9_]/) }
  function emit_num(key, s, j,    n, num) {
    n = length(s)
    if (j > n || substr(s, j, 1) != "#") return 0
    j++
    num = ""
    while (j <= n && substr(s, j, 1) ~ /[0-9]/) { num = num substr(s, j, 1); j++ }
    if (num == "") return 0
    print key "\t" num
    return j
  }
  function kw_at(key, s, i,    kws, k, n, L, j, numpos) {
    kws[1] = "resolved"; kws[2] = "resolves"; kws[3] = "resolve"
    kws[4] = "closes"; kws[5] = "closed"; kws[6] = "close"
    kws[7] = "fixes"; kws[8] = "fixed"; kws[9] = "fix"
    n = length(s)
    for (k = 1; k <= 9; k++) {
      L = length(kws[k])
      if (i + L - 1 > n) continue
      if (substr(s, i, L) != kws[k]) continue
      if (i + L <= n && isw(substr(s, i + L, 1))) continue
      j = i + L
      if (j <= n && substr(s, j, 1) == ":") j++
      if (j > n || substr(s, j, 1) !~ /[ \t]/) continue
      while (j <= n && substr(s, j, 1) ~ /[ \t]/) j++
      numpos = emit_num(key, s, j)
      if (numpos == 0) continue
      j = numpos
      while (1) {
        k = j
        while (k <= n && substr(s, k, 1) ~ /[ \t]/) k++
        if (k <= n && substr(s, k, 1) == ",") {
          k++
          while (k <= n && substr(s, k, 1) ~ /[ \t]/) k++
        } else if (k + 2 <= n && substr(s, k, 3) == "and" && (k + 3 > n || !isw(substr(s, k + 3, 1)))) {
          k += 3
          while (k <= n && substr(s, k, 1) ~ /[ \t]/) k++
        } else break
        numpos = emit_num(key, s, k)
        if (numpos == 0) break
        j = numpos
      }
      return j
    }
    return 0
  }
  {
    t = index($0, "\t")
    if (t == 0) next
    key = substr($0, 1, t - 1)
    s = tolower(substr($0, t + 1))
    n = length(s)
    i = 1
    while (i <= n) {
      prev = (i == 1) ? "" : substr(s, i - 1, 1)
      c = substr(s, i, 1)
      if ((i == 1 || !isw(prev)) && isw(c)) {
        j = kw_at(key, s, i)
        if (j > 0) { i = j; continue }
      }
      i++
    }
  }
'

# テキスト中の closing keyword に隣接する Issue 番号を 1 行 1 件で出す（行ごとに読む）。
ff_ic_closing_numbers() {
  printf '%s\n' "$1" | LC_ALL=C awk '{ print "-\t" $0 }' | LC_ALL=C awk "$_FF_IC_CLOSING_AWK" | cut -f2
}

ff_ic_has_number() { # <n> <newline list>
  local n="$1" line
  [ -n "$n" ] || return 1
  while IFS= read -r line; do
    [ "$line" = "$n" ] && return 0
  done <<EOF
$2
EOF
  return 1
}

ff_ic_load_tokens() {
  local raw="$1" rest tok
  IC_TOK=()
  raw="$(ff_lex_tokens "$raw")" || return 1
  rest="$raw"
  while [ -n "$rest" ]; do
    case "$rest" in
      *$'\001'*) tok="${rest%%$'\001'*}"; rest="${rest#*$'\001'}" ;;
      *) tok="$rest"; rest="" ;;
    esac
    IC_TOK[${#IC_TOK[@]}]="$tok"
  done
  return 0
}

ff_ic_tok() {
  local i="$1"
  [ "$i" -ge 0 ] && [ "$i" -lt "${#IC_TOK[@]}" ] || return 1
  ff_cwd_unquote "${IC_TOK[$i]}"
}

# 生の語を値にする（字面で決まる変数は展開し、決まらなければ引用符だけを外す）
ff_ic_value() { # <raw>
  ff_cwd_expand "$1" 2>/dev/null || ff_cwd_unquote "$1"
}

ff_ic_command_index() {
  local i=0 t p1=-1 saw_cmd_prefix=0
  IC_ACKED=0
  IC_P1_TOK=""
  while [ "$i" -lt "${#IC_TOK[@]}" ]; do
    t="$(ff_ic_tok "$i" 2>/dev/null)" || break
    [ -n "$t" ] || { i=$((i + 1)); continue; }
    if ff_ic_is_ack "$t"; then
      [ "$p1" -ge 0 ] || p1="$i"
      IC_ACKED=1
      i=$((i + 1))
      continue
    fi
    if ff_ic_is_assignment "$t"; then
      [ "$p1" -ge 0 ] || p1="$i"
      saw_cmd_prefix=1
      i=$((i + 1))
      continue
    fi
    case "$t" in
      then|do|else|elif|if|while|until|for|'!'|'{'|'}'|'(')
        if [ "$saw_cmd_prefix" -eq 0 ] && [ "${IC_TOK[$i]}" = "$t" ]; then
          i=$((i + 1)); continue
        fi
        [ "$p1" -ge 0 ] || p1="$i"
        i=$((i + 1)); continue ;;
      time)
        if [ "$saw_cmd_prefix" -eq 0 ] && [ "${IC_TOK[$i]}" = "$t" ]; then
          i=$((i + 1))
          [ "$(ff_ic_tok "$i" 2>/dev/null)" = -p ] && [ "${IC_TOK[$i]}" = -p ] && i=$((i + 1))
          continue
        fi
        [ "$p1" -ge 0 ] || p1="$i"
        i=$((i + 1))
        [ "$(ff_ic_tok "$i" 2>/dev/null)" = -p ] && i=$((i + 1))
        continue ;;
      command|builtin|exec)
        [ "$p1" -ge 0 ] || p1="$i"
        saw_cmd_prefix=1
        i=$((i + 1)); continue ;;
      env|sudo|nice|nohup|timeout|gtimeout)
        [ "$p1" -ge 0 ] || p1="$i"
        saw_cmd_prefix=1
        i=$((i + 1))
        while [ "$i" -lt "${#IC_TOK[@]}" ]; do
          t="$(ff_ic_tok "$i" 2>/dev/null)" || break
          case "$t" in
            -u|--user|--unset|-g|--group|-n|--signal|--kill-after|-s|-k) i=$((i + 2)); continue ;;
            --*=*) i=$((i + 1)); continue ;;
            -*) i=$((i + 1)); continue ;;
            *=*) i=$((i + 1)); continue ;;
            [0-9]*) i=$((i + 1)); break ;;
            *) break ;;
          esac
        done
        continue ;;
      *)
        [ "$p1" -ge 0 ] || p1="$i"
        break ;;
    esac
  done
  IC_INDEX="$i"
  if [ "$p1" -ge 0 ] && [ "$p1" -lt "${#IC_TOK[@]}" ]; then
    IC_P1_TOK="${IC_TOK[$p1]}"
  fi
}

# 空白・タブ・改行を単一空白へ畳んで前後を削る（_IC_NORM へ格納、subshell なし）
ff_ic_norm_ws() { # <値>
  local s="${1-}"
  s="${s//$'\r'/ }"
  s="${s//$'\n'/ }"
  s="${s//$'\t'/ }"
  while :; do
    case "$s" in
      *'  '*) s="${s//  / }" ;;
      *) break ;;
    esac
  done
  s="${s# }"
  s="${s% }"
  _IC_NORM="$s"
}

# 番号を IC_NUMS（全体の一覧）と IC_PAIRS（照会の組と番号の対 <組>\t<番号>）へ足す。
# 同時に、この番号を発生させた非空区間番号を IC_SEG_REFS（<区間番号>\t<組>\t<番号>）へ、
# 単純コマンド先頭の生トークンを IC_SEG_TOKS（<区間番号>\t<生トークン>）へ記録する。
# 組は照会する場所ごとに分ける: ブランチ作成は b<US><dir>、PR 作成は p<US><dir><US><head><US><repo>（US は \037）。
ff_ic_add_num() { # <番号> <組>
  local n="$1" grp="$2"
  [ -n "$n" ] || return 0
  ff_ic_has_number "$n" "$IC_NUMS" || IC_NUMS="${IC_NUMS}${n}"$'\n'
  case "
${IC_PAIRS}" in
    *"
${grp}	${n}
"*) ;;
    *) IC_PAIRS="${IC_PAIRS}${grp}	${n}"$'\n' ;;
  esac
  if [ "${IC_SEG_ORD:-0}" -gt 0 ]; then
    case "
${IC_SEG_REFS}" in
      *"
${IC_SEG_ORD}	${grp}	${n}
"*) ;;
      *) IC_SEG_REFS="${IC_SEG_REFS}${IC_SEG_ORD}	${grp}	${n}"$'\n' ;;
    esac
    case "${IC_P1_TOK:-}" in
      ''|*$'\n'*|*$'\t'*) ;;
      *)
        case "
${IC_SEG_TOKS}" in
          *"
${IC_SEG_ORD}	"*) ;;
          *) IC_SEG_TOKS="${IC_SEG_TOKS}${IC_SEG_ORD}	${IC_P1_TOK}"$'\n' ;;
        esac ;;
    esac
    IC_SEG_PIECE[IC_SEG_ORD]="${IC_CUR_PIECE-}"
  fi
}

# この区間の git / gh が動くディレクトリ（-C を当てたもの）を stdout へ。確定できなければ何も出さない。
ff_ic_segment_dir() { # <-C の値 | 空>
  local c="$1"
  case "$c" in
    /*) printf '%s' "$c"; return 0 ;;
  esac
  [ "${SCW_UNKNOWN:-0}" -eq 0 ] && [ -n "${SCW_CWD:-}" ] || return 0
  if [ -n "$c" ]; then printf '%s' "${SCW_CWD%/}/$c"; else printf '%s' "$SCW_CWD"; fi
}

# ブランチ作成の名前から番号を足す（照会する場所はその区間の git が動く場所）
ff_ic_add_branch_name() { # <name>
  local name="$1" n
  [ -n "$name" ] || return 0
  n="$(ff_ic_issue_from_branch "$name")"
  [ -n "$n" ] || return 0
  IC_NOTE_HERE=1
  ff_ic_add_num "$n" "b"$'\037'"${IC_SEG_DIR:-${IC_CWD:-.}}"
}

# 本文・件名の値を IC_TEXT へ足す。置換の値は、その置換が heredoc を含むときだけ heredoc の本文で読む。
ff_ic_add_text() { # <値>
  local val="$1"
  case "$val" in
    *'$('*|*'`'*)
      case "$val" in
        *'<<<'*) ff_ic_body_fail subst; return 0 ;;
        *'<<'*) val="${IC_BODIES:-}" ;;
        *) ff_ic_body_fail subst; return 0 ;;
      esac ;;
  esac
  IC_TEXT="${IC_TEXT}
${val}"
}

# 本文を読めなかった理由を 1 種類につき 1 回だけ記録する（文面は ff_ic_body_why が持つ。値やパスは記録しない）
ff_ic_body_fail() { # <理由の符号>
  IC_BODY_FAIL=1
  case " ${IC_BODY_WHY:-} " in
    *" $1 "*) ;;
    *) IC_BODY_WHY="${IC_BODY_WHY:+$IC_BODY_WHY }$1" ;;
  esac
}

# 記録した理由の説明。利用者の入力（パス・変数名・本文）は含めない。
ff_ic_body_why() {
  local code text out=""
  for code in ${IC_BODY_WHY:-}; do
    case "$code" in
      path) text='本文ファイルのパスに、値を確定できない変数かコマンド置換があります' ;;
      incall) text='本文ファイルは同じ Bash 呼び出しの中で書き出しているため、送る中身を先に確かめられません（書き出しと gh pr create を別の呼び出しに分けると確かめられます）' ;;
      missing) text='本文ファイルが判定の時点で見つかりません（同じ呼び出しの中で作る場合は、作成と gh pr create を別の呼び出しに分けると確かめられます）' ;;
      kind) text='本文ファイルの指定先が通常のファイルではありません（ディレクトリ・FIFO・デバイスなど）' ;;
      perm) text='本文ファイルを読む権限がありません' ;;
      large) text='本文ファイルが 256 KiB を超えるため、先頭だけを読みました' ;;
      cwd) text='本文ファイルが相対パスで、作業ディレクトリを確定できません' ;;
      stdin) text='本文を標準入力から受け取る指定で、中身を確かめられません' ;;
      subst) text='件名か本文の値にコマンド置換があります' ;;
      fill) text='件名と本文をコミットから作る指定（--fill）です' ;;
      *) text='オプションの値を読み取れません' ;;
    esac
    out="${out:+$out / }${text}"
  done
  printf '%s' "$out"
}

# 照会を省いた・終えられなかった回の締め。操作の成否と、手で確かめる方法を伝える（Issue `#3316`）。
# --repo（-R）の指定がある回は、今の checkout と origin ではなく、指定したリポジトリを調べるよう案内する。
# 1 回の呼び出しに、指定のある作成と無い作成（ブランチの作成を含む）が両方ある回は、両方を案内する。
ff_ic_note_tail() {
  local list="gh pr list --state open --search '<Issue番号>'" heads='git ls-remote --heads origin' both=""
  if [ "${IC_NOTE_REPO:-0}" -eq 1 ]; then
    [ "${IC_NOTE_HERE:-0}" -eq 0 ] || both="、--repo を付けていない分は ${list} と ${heads} '*/#<Issue番号>-*'"
    list="gh pr list --repo <--repo で指定したリポジトリ> --state open --search '<Issue番号>'"
    heads='git ls-remote --heads <そのリポジトリの URL>'
  fi
  printf '%s\n%s' \
    'ブランチや PR の作成は、このガードでは止めていません。成否は git / gh の出力で確かめてください。' \
    "手動での確認: 閉じる Issue があるときは、${list} と ${heads} '*/#<Issue番号>-*'${both} で、同じ Issue の PR とブランチが無いことを確かめてください。Issue を閉じない PR なら不要です。"
}

ff_ic_emit_skip() { # <確認できなかったこと>
  printf 'note\n同じ Issue の照会を省略しました（未確認。重複が無いことを確かめたわけではありません）。\n確認できなかったこと: %s\n%s\n' "$1" "$(ff_ic_note_tail)"
}

# 値を確定できない変数・置換がパスに残っているか（ff_cwd_expand が決められず、`$` かバッククォートがある）
ff_ic_path_unresolved() { # <生の語>
  case "$1" in
    *'$'*|*'`'*) ;;
    *) return 1 ;;
  esac
  # 語の全体が $'…' でバックスラッシュが無ければ、中身がそのままパスになる（$ もただの文字）
  case "$1" in
    \$\'*\')
      local inner="${1#\$\'}"
      inner="${inner%\'}"
      case "$inner" in *\'*|*\\*) ;; *) return 1 ;; esac ;;
  esac
  ! ff_cwd_expand "$1" >/dev/null 2>&1
}

# 引用符とバックスラッシュを外し、空白の並びを 1 つの空白へそろえる。書き方の違い（"body.md" と body.md）を
# 吸収して綴りを比べるためだけに使う。区切り文字での分割と結合なので、所要は長さに比例する。
_ff_ic_plain() { # <文字列> → _IC_PLAIN
  local IFS had_f=0
  case "$-" in *f*) had_f=1 ;; esac
  set -f
  IFS="\"'\\"
  # shellcheck disable=SC2086 # 分割が目的。glob は set -f で止めてある
  set -- $1
  IFS=''
  set -- "$*"
  IFS=$' \t\n'
  # shellcheck disable=SC2086
  set -- $1
  IFS=' '
  _IC_PLAIN="$*"
  [ "$had_f" -eq 1 ] || set +f
}

# tee の出力先のどれかが、そのファイルか。出力先は並べて書けるので、オプションを飛ばして語を順に見る。
_ff_ic_tee_writes() { # <引用を外した区間> <綴り 1> <綴り 2>
  local IFS=$' \t\n' had_f=0 on=0 hit=1 word raw="$2" val="$3"
  case "$-" in *f*) had_f=1 ;; esac
  set -f
  # shellcheck disable=SC2086 # 分割が目的。glob は set -f で止めてある
  set -- $1
  [ "$had_f" -eq 1 ] || set +f
  for word in "$@"; do
    case "$word" in tee|*/tee|*[\(\{]tee) on=1; continue ;; esac
    [ "$on" -eq 1 ] || continue
    case "$word" in
      -*) continue ;;
      *[\;\|\&\)]*) on=0; word="${word%%[;|&)]*}" ;;
    esac
    word="${word#./}"
    [ -n "$word" ] || continue
    if [ "$word" = "$raw" ] || [ "$word" = "$val" ]; then hit=0; break; fi
  done
  return "$hit"
}

# 本文ファイルが同じ呼び出しの前の区間で書き出されているか（リダイレクトと tee の、引用と先頭の ./ を除いて綴りが
# 同じ語だけを見る。cp / mv や、別の変数を通した書き出しは追わない）。
ff_ic_written_in_call() { # <生の語> <値>
  local i=1 piece w form raw val _IC_PLAIN=""
  _ff_ic_plain "$1"; raw="${_IC_PLAIN#./}"
  _ff_ic_plain "$2"; val="${_IC_PLAIN#./}"
  while [ "$i" -lt "${IC_SEG_ORD:-0}" ]; do
    piece="${IC_SEG_PIECE[i]-}"
    i=$((i + 1))
    case "$piece" in
      *'>'*|*tee*) ;;
      *) continue ;;
    esac
    _ff_ic_plain "$piece"; piece="$_IC_PLAIN"
    case " $piece " in *'tee '*) _ff_ic_tee_writes "$piece" "$raw" "$val" && return 0 ;; esac
    for w in "$raw" "./$raw" "$val" "./$val"; do
      case "$w" in ''|./) continue ;; esac
      for form in ">$w" "> $w" ">|$w" ">| $w" "tee $w" "tee -a $w"; do
        case "$piece" in
          *"$form"|*"$form"[[:space:]\;\|\&\)\<\>]*) return 0 ;;
        esac
      done
    done
  done
  return 1
}

# 本文ファイルの中身を IC_TEXT へ足す。読めなければ理由を記録する（止めない）。
# 開くのは通常のファイルだけ（FIFO は書き手が来るまで開けず、判定ごと止まる）。シンボリックリンクは gh も同じ
# 実体を読むので、指す先が通常のファイルなら読む。読む量は先頭の IC_BODY_MAX バイトまでとし、超えた分は
# 「読めなかった」と知らせる。GitHub の PR 本文の上限は 65,536 文字（UTF-8 で最大 262,144 バイト）なので、
# 作成できる本文はすべて収まる。
IC_BODY_MAX=262144
# ファイルの先頭を stdout へ。1 文字目は結果（k=全部読めた / l=上限を超えた / f=読み取りに失敗）。
# 長さはバイトで数える。ロケールを変えるので、必ず $( ) の中（別プロセス）で呼ぶ。
_ff_ic_read_prefix() { # <file>
  local b
  LC_ALL=C
  b="$(head -c "$((IC_BODY_MAX + 1))" "$1" && printf x)" || b=""
  case "$b" in
    *x) b="${b%x}" ;;
    *) printf f; return 0 ;;
  esac
  if [ "${#b}" -gt "$IC_BODY_MAX" ]; then printf 'l%s' "${b:0:$IC_BODY_MAX}"; else printf 'k%s' "$b"; fi
}
ff_ic_read_body() { # <値> <生の語>
  local f="$1" raw="${2-}" out incall=0
  if ff_ic_path_unresolved "$raw"; then
    ff_ic_body_fail path
    return 0
  fi
  case "$f" in
    -|/dev/stdin)
      # --body-file - は heredoc の本文で読む（無ければ読めない）
      if [ -n "${IC_BODIES:-}" ]; then
        IC_TEXT="${IC_TEXT}
${IC_BODIES}"
      else
        ff_ic_body_fail stdin
      fi
      return 0 ;;
    /dev/null) return 0 ;;
  esac
  # 前の区間が書き出すファイルは、今ある中身が送る中身とは限らない。古い中身で分かる重複は従来どおり止める。
  # 読むのは従来と同じ先頭の 400 行までにして、送らない中身を根拠に止める範囲を広げない
  if ff_ic_written_in_call "$raw" "$f"; then incall=1; ff_ic_body_fail incall; fi
  case "$f" in
    /*) ;;
    *)
      [ -n "${IC_SEG_DIR:-}" ] || { ff_ic_body_fail cwd; return 0; }
      f="${IC_SEG_DIR%/}/$f" ;;
  esac
  if [ ! -e "$f" ]; then
    case " ${IC_BODY_WHY:-} " in *' incall '*) ;; *) ff_ic_body_fail missing ;; esac
    return 0
  fi
  if [ ! -f "$f" ]; then
    ff_ic_body_fail kind
    return 0
  fi
  if [ ! -r "$f" ]; then
    ff_ic_body_fail perm
    return 0
  fi
  { out="$(_ff_ic_read_prefix "$f")"; } 2>/dev/null
  case "$out" in
    k*) ;;
    l*) ff_ic_body_fail large ;;
    *) ff_ic_body_fail perm; return 0 ;;
  esac
  [ "$incall" -eq 0 ] || out="k$(printf '%s\n' "${out#?}" | sed -n '1,400p')"
  IC_TEXT="${IC_TEXT}
${out#?}"
  return 0
}

# gh pr create の値を取る短いオプションの束（-t<件名> / -b<本文> / -F<path> / -H<head> / -R<repo>）
ff_ic_gh_value_opt() { # <opt> <値> <生の語>
  case "$1" in
    -t|--title|-b|--body) ff_ic_add_text "$2" ;;
    -F|--body-file) ff_ic_read_body "$2" "$3" ;;
    -H|--head) IC_HEAD_ARG="$2" ;;
    -R|--repo) IC_REPO_ARG="$2" ;;
  esac
}

# 区間から Issue 番号を IC_NUMS へ足す。字句失敗は rc 2。ACK 済みは何もしない。
ff_ic_segment() {
  local i t name c="" sub opt val raw
  ff_ic_load_tokens "$1" || return 2
  ff_ic_command_index
  [ "$IC_ACKED" -eq 1 ] && return 0
  i="$IC_INDEX"
  t="$(ff_ic_tok "$i" 2>/dev/null)" || return 0
  case "$t" in
    git|*/git|'\git')
      i=$((i + 1))
      while [ "$i" -lt "${#IC_TOK[@]}" ]; do
        t="$(ff_ic_tok "$i" 2>/dev/null)" || break
        case "$t" in
          -C)
            i=$((i + 1))
            val="$(ff_cwd_expand "${IC_TOK[$i]:-}")" || val=""
            case "$val" in
              /*|'') c="$val" ;;
              *) if [ -n "$c" ]; then c="${c%/}/$val"; else c="$val"; fi ;;
            esac
            i=$((i + 1)); continue ;;
          -C*)
            c="$(ff_cwd_expand "${IC_TOK[$i]#-C}")" || c=""
            i=$((i + 1)); continue ;;
          -c|--git-dir|--work-tree|--namespace|--exec-path|--super-prefix|--config-env)
            i=$((i + 2)); continue ;;
          --*=*) i=$((i + 1)); continue ;;
          -*) i=$((i + 1)); continue ;;
          *) break ;;
        esac
      done
      IC_SEG_DIR="$(ff_ic_segment_dir "$c")"
      sub="$(ff_ic_tok "$i" 2>/dev/null)" || return 0
      case "$sub" in
        switch|checkout)
          i=$((i + 1))
          while [ "$i" -lt "${#IC_TOK[@]}" ]; do
            t="$(ff_ic_tok "$i" 2>/dev/null)" || break
            case "$t" in
              --) break ;;
              -c|-C|--create|--force-create|-b|-B|--orphan)
                if [ "$sub" = switch ]; then
                  case "$t" in -b|-B) i=$((i + 1)); continue ;; esac
                else
                  case "$t" in -c|-C|--create|--force-create) i=$((i + 1)); continue ;; esac
                fi
                i=$((i + 1))
                name="$(ff_ic_tok "$i" 2>/dev/null)" || break
                ff_ic_add_branch_name "$name"
                i=$((i + 1)); continue ;;
              --create=*|--force-create=*|--orphan=*)
                ff_ic_add_branch_name "$(ff_cwd_unquote "${t#*=}")"
                i=$((i + 1)); continue ;;
              -c?*|-C?*)
                [ "$sub" = switch ] && ff_ic_add_branch_name "${t#-?}"
                i=$((i + 1)); continue ;;
              -b?*|-B?*)
                [ "$sub" = checkout ] && ff_ic_add_branch_name "${t#-?}"
                i=$((i + 1)); continue ;;
              --conflict|--pathspec-from-file) i=$((i + 2)); continue ;;
              *) i=$((i + 1)); continue ;;
            esac
          done
          return 0 ;;
        worktree)
          # git worktree add [-b|-B <新しいブランチ>] <path> [<commit-ish>]。オプションはパスの後にも書ける
          i=$((i + 1))
          t="$(ff_ic_tok "$i" 2>/dev/null)" || return 0
          [ "$t" = add ] || return 0
          i=$((i + 1))
          while [ "$i" -lt "${#IC_TOK[@]}" ]; do
            t="$(ff_ic_tok "$i" 2>/dev/null)" || break
            case "$t" in
              --) break ;;
              -b|-B)
                i=$((i + 1))
                name="$(ff_ic_tok "$i" 2>/dev/null)" || break
                ff_ic_add_branch_name "$name"
                i=$((i + 1)); continue ;;
              -b?*|-B?*)
                ff_ic_add_branch_name "${t#-?}"
                i=$((i + 1)); continue ;;
              --reason) i=$((i + 2)); continue ;;
              *) i=$((i + 1)); continue ;;
            esac
          done
          return 0 ;;
      esac
      return 0 ;;
    gh|*/gh) ;;
    *) return 0 ;;
  esac
  i=$((i + 1))
  local pre_repo="" reopen_target="" reopen_repo="" after_dd=0
  while [ "$i" -lt "${#IC_TOK[@]}" ]; do
    t="$(ff_ic_tok "$i" 2>/dev/null)" || break
    raw="${IC_TOK[$i]}"
    case "$t" in
      -R|--repo)
        i=$((i + 1))
        [ "$i" -lt "${#IC_TOK[@]}" ] || break
        pre_repo="$(ff_ic_value "${IC_TOK[$i]}")"
        i=$((i + 1)); continue ;;
      --repo=*)
        case "$raw" in -*) val="${raw#*=}" ;; *) val="${t#*=}" ;; esac
        pre_repo="$(ff_ic_value "$val")"
        i=$((i + 1)); continue ;;
      -R?*)
        case "$raw" in -*) val="${raw#-R}" ;; *) val="${t#-R}" ;; esac
        pre_repo="$(ff_ic_value "$val")"
        i=$((i + 1)); continue ;;
      -*) i=$((i + 1)); continue ;;
      *) break ;;
    esac
  done
  [ "$t" = pr ] || return 0
  i=$((i + 1))
  while [ "$i" -lt "${#IC_TOK[@]}" ]; do
    t="$(ff_ic_tok "$i" 2>/dev/null)" || return 0
    raw="${IC_TOK[$i]}"
    case "$t" in
      -R|--repo)
        i=$((i + 1))
        [ "$i" -lt "${#IC_TOK[@]}" ] || return 0
        pre_repo="$(ff_ic_value "${IC_TOK[$i]}")"
        i=$((i + 1)); continue ;;
      --repo=*)
        case "$raw" in -*) val="${raw#*=}" ;; *) val="${t#*=}" ;; esac
        pre_repo="$(ff_ic_value "$val")"
        i=$((i + 1)); continue ;;
      -R?*)
        case "$raw" in -*) val="${raw#-R}" ;; *) val="${t#-R}" ;; esac
        pre_repo="$(ff_ic_value "$val")"
        i=$((i + 1)); continue ;;
      *) break ;;
    esac
  done
  case "$t" in
    create|new) ;;
    reopen)
      i=$((i + 1))
      reopen_repo="$pre_repo"
      while [ "$i" -lt "${#IC_TOK[@]}" ]; do
        t="$(ff_ic_tok "$i" 2>/dev/null)" || break
        raw="${IC_TOK[$i]}"
        # リダイレクト演算子はターゲット引数と取り違えないよう読み飛ばす
        case "$raw" in
          '>'|'>>'|'>|'|'<>'|'&>'|'&>>'|'<'|'<<'|'<<-'|'<<<'|[0-9]'>'|[0-9]'>>'|[0-9]'>|'|[0-9]'<>'|[0-9]'<'|[0-9]'<<'|[0-9]'<<-'|[0-9]'<<<')
            i=$((i + 2)); continue ;;
          '>&'*|'<&'*|[0-9]'>&'*|[0-9]'<&'*|'>'*|'<'*|'&>'*|[0-9]'>'*|[0-9]'<'*)
            i=$((i + 1)); continue ;;
        esac
        if [ "$after_dd" -eq 0 ]; then
          case "$t" in
            --) after_dd=1; i=$((i + 1)); continue ;;
            -h|--help) return 0 ;;
            -c|--comment) i=$((i + 2)); continue ;;
            --comment=*|-c?*) i=$((i + 1)); continue ;;
            -R|--repo)
              i=$((i + 1))
              [ "$i" -lt "${#IC_TOK[@]}" ] || break
              reopen_repo="$(ff_ic_value "${IC_TOK[$i]}")"
              i=$((i + 1)); continue ;;
            --repo=*)
              case "$raw" in -*) val="${raw#*=}" ;; *) val="${t#*=}" ;; esac
              reopen_repo="$(ff_ic_value "$val")"
              i=$((i + 1)); continue ;;
            -R?*)
              case "$raw" in -*) val="${raw#-R}" ;; *) val="${t#-R}" ;; esac
              reopen_repo="$(ff_ic_value "$val")"
              i=$((i + 1)); continue ;;
            -*) i=$((i + 1)); continue ;;
          esac
        fi
        if [ -z "$reopen_target" ]; then
          reopen_target="$(ff_ic_value "$raw")"
        fi
        i=$((i + 1))
      done
      case "$reopen_target" in
        '' ) return 0 ;;
        '#'[0-9]*)
          case "${reopen_target#\#}" in
            *[!0-9]*) ;;
            *) reopen_target="${reopen_target#\#}" ;;
          esac ;;
      esac
      IC_SEG_DIR="$(ff_ic_segment_dir "")"
      local rentry="${IC_SEG_DIR}"$'\037'"${reopen_target}"$'\037'"${reopen_repo}"
      case "
${IC_REOPENS}" in
        *"
${rentry}
"*) ;;
        *) IC_REOPENS="${IC_REOPENS}${rentry}"$'\n' ;;
      esac
      return 0 ;;
    *) return 0 ;;
  esac
  i=$((i + 1))
  IC_SAW_PR=1
  IC_SEG_DIR="$(ff_ic_segment_dir "")"
  IC_TEXT=""
  IC_HEAD_ARG=""
  IC_REPO_ARG="$pre_repo"
  local fill=0 texts=0
  while [ "$i" -lt "${#IC_TOK[@]}" ]; do
    t="$(ff_ic_tok "$i" 2>/dev/null)" || break
    raw="${IC_TOK[$i]}"
    case "$t" in
      --) break ;;
      --title|--body|--body-file|--head|--repo|-t|-b|-F|-H|-R)
        i=$((i + 1))
        [ "$i" -lt "${#IC_TOK[@]}" ] || { ff_ic_body_fail value; break; }
        ff_ic_gh_value_opt "$t" "$(ff_ic_value "${IC_TOK[$i]}")" "${IC_TOK[$i]}"
        case "$t" in --title|--body|--body-file|-t|-b|-F) texts=1 ;; esac
        i=$((i + 1)); continue ;;
      --title=*|--body=*|--body-file=*|--head=*|--repo=*)
        opt="${t%%=*}"
        case "$raw" in -*) val="${raw#*=}" ;; *) val="${t#*=}" ;; esac
        ff_ic_gh_value_opt "$opt" "$(ff_ic_value "$val")" "$val"
        case "$opt" in --title|--body|--body-file) texts=1 ;; esac
        i=$((i + 1)); continue ;;
      -t?*|-b?*|-F?*|-H?*|-R?*)
        opt="${t%"${t#-?}"}"
        case "$raw" in -*) val="${raw#-?}" ;; *) val="${t#-?}" ;; esac
        ff_ic_gh_value_opt "$opt" "$(ff_ic_value "$val")" "$val"
        case "$opt" in -t|-b|-F) texts=1 ;; esac
        i=$((i + 1)); continue ;;
      --fill|--fill-first|--fill-verbose|-f)
        fill=1
        i=$((i + 1)); continue ;;
      --assignee|--base|--label|--milestone|--project|--reviewer|--template|-a|-B|-l|-m|-p|-r|-T)
        i=$((i + 2)); continue ;;
      *) i=$((i + 1)); continue ;;
    esac
  done
  if [ "$fill" -eq 1 ] && [ "$texts" -eq 0 ]; then
    ff_ic_body_fail fill
  fi
  if [ -n "$IC_REPO_ARG" ]; then IC_NOTE_REPO=1; else IC_NOTE_HERE=1; fi
  if [ -n "$IC_TEXT" ]; then
    # PR を作る場所・自分のブランチ（--head）・別リポジトリ（--repo）を組に持たせる
    while IFS= read -r val; do
      ff_ic_add_num "$val" "p"$'\037'"${IC_SEG_DIR}"$'\037'"${IC_HEAD_ARG}"$'\037'"${IC_REPO_ARG}"
    done <<EOF
$(ff_ic_closing_numbers "$IC_TEXT")
EOF
  fi
  return 0
}

ff_ic_sanitize_field() { # <値> → _IC_SAN へ格納（通常 ASCII/日本語は subshell なし。ANSI/C0/C1 制御文字を除去）
  _IC_SAN="${1-}"
  _IC_SAN="${_IC_SAN//$'\r'/}"
  _IC_SAN="${_IC_SAN//$'\n'/ }"
  _IC_SAN="${_IC_SAN//$'\t'/ }"
  case "$_IC_SAN" in
    *[$'\001'-$'\037'$'\177']*|*$'\302'*)
      _IC_SAN="$(printf '%s' "$_IC_SAN" | LC_ALL=C "${FF_LEX_AWK:-awk}" '
        {
          gsub(/\033\[[0-9;?]*[@-~]/, "")
          gsub(/\033\][^\007\033]*(\007|\033\\)/, "")
          gsub(/\302[\200-\237]/, " ")
          gsub(/[\001-\037\177]/, " ")
          printf "%s", $0
        }
      ' 2>/dev/null)" ;;
  esac
  while :; do
    case "$_IC_SAN" in
      *'  '*) _IC_SAN="${_IC_SAN//  / }" ;;
      *) break ;;
    esac
  done
  _IC_SAN="${_IC_SAN# }"
  _IC_SAN="${_IC_SAN% }"
}

ff_ic_is_hex_sha() { # <sha>
  local s="${1-}"
  case "${#s}" in
    40|64) ;;
    *) return 1 ;;
  esac
  case "$s" in
    *[!0-9a-fA-F]*) return 1 ;;
  esac
  return 0
}

ff_ic_format_author() { # <name> <email> [<login>] → _IC_AUTHOR へ格納
  local name email login
  ff_ic_sanitize_field "${1-}"; name="$_IC_SAN"
  ff_ic_sanitize_field "${2-}"; email="$_IC_SAN"
  ff_ic_sanitize_field "${3-}"; login="$_IC_SAN"
  if [ -n "$name" ] && [ -n "$email" ]; then
    _IC_AUTHOR="${name} <${email}>"
  elif [ -n "$name" ]; then
    _IC_AUTHOR="$name"
  elif [ -n "$email" ]; then
    _IC_AUTHOR="<${email}>"
  elif [ -n "$login" ]; then
    _IC_AUTHOR="@${login}"
  else
    _IC_AUTHOR=""
  fi
}

# ローカルの git log -1 出力ファイル（1 行目 %an / 2 行目 %ae）から作成者を整形する。
ff_ic_parse_local_author_file() { # <file> → _IC_AUTHOR へ格納。非空なら rc 0
  local f="$1" name="" email="" has_line=0
  _IC_AUTHOR=""
  [ -r "$f" ] || return 1
  if IFS= read -r name || [ -n "$name" ]; then
    has_line=1
    IFS= read -r email || true
  fi < "$f"
  [ "$has_line" -eq 1 ] || return 1
  ff_ic_format_author "$name" "$email"
  [ -n "$_IC_AUTHOR" ]
}

# 期限強制コマンド（timeout / gtimeout / perl alarm）経由で外部コマンドを実行する。
# 期限強制の手段が無い環境では未制限の待機を起こさず rc 1 で打ち切る（確定済み deny の 10 秒枠を守る）。
ff_ic_run_bounded() { # <secs> <cmd...>
  local secs="$1"
  shift
  if [ -n "${IC_TMO-}" ]; then
    "$IC_TMO" "$secs" "$@"
  elif [ -n "${IC_PERL-}" ]; then
    "$IC_PERL" -e 'alarm shift @ARGV; exec @ARGV' -- "$secs" "$@"
  else
    return 1
  fi
}

# origin URL から GitHub / GHES のホスト名と owner/repo を抽出する。
ff_ic_parse_origin_url() { # <url> → _IC_ORIGIN_HOST / _IC_ORIGIN_SLUG へ格納。解析できたら rc 0
  local u="${1-}" scheme="" rest="" authority="" host="" path="" owner="" repo_name=""
  _IC_ORIGIN_HOST=""
  _IC_ORIGIN_SLUG=""
  u="${u%$'\r'}"
  [ -n "$u" ] || return 1
  case "$u" in
    https://*|http://*|ssh://*|git://*)
      scheme="${u%%://*}"
      rest="${u#*://}"
      case "$rest" in */*) ;; *) return 1 ;; esac
      authority="${rest%%/*}"
      path="${rest#*/}"
      authority="${authority##*@}"
      if [ "$scheme" = ssh ] || [ "$scheme" = git ]; then
        host="${authority%%:*}"
      else
        host="$authority"
      fi ;;
    file://*|/*|./*|../*)
      return 1 ;;
    *:*)
      authority="${u%%:*}"
      path="${u#*:}"
      case "$authority" in */*|*\\*|?) return 1 ;; esac
      host="${authority##*@}" ;;
    *)
      return 1 ;;
  esac
  case "$host" in
    ''|*[!A-Za-z0-9.:-]*|*:*:*) return 1 ;;
    *.*) ;;
    *) return 1 ;;
  esac
  while :; do
    case "$path" in
      /*) path="${path#/}" ;;
      */) path="${path%/}" ;;
      *) break ;;
    esac
  done
  path="${path%.git}"
  case "$path" in
    */*/*) return 1 ;;
    */*)
      owner="${path%%/*}"
      repo_name="${path#*/}" ;;
    *) return 1 ;;
  esac
  case "$owner" in ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
  case "$repo_name" in ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
  _IC_ORIGIN_HOST="$host"
  _IC_ORIGIN_SLUG="${owner}/${repo_name}"
  return 0
}

# 対象リポジトリの origin から gh api の宛先（ホスト・owner/repo）を解決する。
# rc: 0 = 解決済み / 1 = origin URL 未取得（stub 環境等）/ 2 = ローカル等の非リモート origin
ff_ic_origin_target() { # <qdir>
  local qdir="$1" eff="" raw=""
  _IC_ORIGIN_HOST=""
  _IC_ORIGIN_SLUG=""
  eff="$(GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false GIT_SSH_COMMAND=/usr/bin/false \
    git -C "$qdir" --no-replace-objects remote get-url origin </dev/null 2>/dev/null)" || eff=""
  eff="${eff%%$'\n'*}"
  if [ -n "$eff" ] && ff_ic_parse_origin_url "$eff"; then
    return 0
  fi
  raw="$(GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false GIT_SSH_COMMAND=/usr/bin/false \
    git -C "$qdir" --no-replace-objects config --get remote.origin.url </dev/null 2>/dev/null)" || raw=""
  raw="${raw%%$'\n'*}"
  if [ -n "$raw" ] && ff_ic_parse_origin_url "$raw"; then
    return 0
  fi
  if [ -n "$eff" ] || [ -n "$raw" ]; then
    return 2
  fi
  return 1
}

# ローカル git log -1（partial clone 遅延取得・置換 ref・対話入力を封じた単発照会）
ff_ic_branch_author_local() { # <qdir> <sha> [<tmo>] [<secs>] [<outf>]
  local qdir="$1" sha="$2" tmo="${3-}" secs="${4:-2}" outf="${5:-$IC_QTMP/loc_single.out}"
  ff_ic_is_hex_sha "$sha" || return 1
  [ -d "$qdir" ] || return 1
  if [ -n "$tmo" ]; then
    GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false GIT_SSH_COMMAND=/usr/bin/false \
      "$tmo" "$secs" git -C "$qdir" --no-replace-objects -c log.showSignature=false -c credential.interactive=never \
      log -1 --format='%an%n%ae' "$sha" -- </dev/null >"$outf" 2>/dev/null || return 1
  elif [ -n "${IC_PERL-}" ]; then
    GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false GIT_SSH_COMMAND=/usr/bin/false \
      "$IC_PERL" -e 'alarm shift @ARGV; exec @ARGV' -- "$secs" git -C "$qdir" --no-replace-objects -c log.showSignature=false -c credential.interactive=never \
      log -1 --format='%an%n%ae' "$sha" -- </dev/null >"$outf" 2>/dev/null || return 1
  else
    return 1
  fi
  ff_ic_parse_local_author_file "$outf" || return 1
  printf '%s' "$_IC_AUTHOR"
  return 0
}

# git worktree list --porcelain の出力ファイルから、対象ブランチを checkout している worktree の有無を返す。
# prunable（実体ディレクトリ削除済みの残存登録）は checkout 中として数えない。
# 取得失敗・空出力（worktree 行 0 件）は「なし」に倒さず「不明」を返す。
ff_ic_worktree_status() { # <porcelain_file> <branch_short>
  local f="$1" target="$2" line cur="" rec_br="" rec_prunable=0 saw_wt=0 matches=""
  [ -r "$f" ] || { printf '不明'; return 0; }
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      'worktree '*)
        if [ -n "$cur" ] && [ "$rec_br" = "$target" ] && [ "$rec_prunable" -eq 0 ]; then
          if [ -n "$matches" ]; then matches="${matches}, ${cur}"; else matches="$cur"; fi
        fi
        cur="${line#worktree }"
        rec_br=""
        rec_prunable=0
        saw_wt=1 ;;
      'branch refs/heads/'*)
        rec_br="${line#branch refs/heads/}" ;;
      prunable|'prunable '*)
        rec_prunable=1 ;;
      '')
        if [ -n "$cur" ] && [ "$rec_br" = "$target" ] && [ "$rec_prunable" -eq 0 ]; then
          if [ -n "$matches" ]; then matches="${matches}, ${cur}"; else matches="$cur"; fi
        fi
        cur=""
        rec_br=""
        rec_prunable=0 ;;
    esac
  done < "$f"
  if [ -n "$cur" ] && [ "$rec_br" = "$target" ] && [ "$rec_prunable" -eq 0 ]; then
    if [ -n "$matches" ]; then matches="${matches}, ${cur}"; else matches="$cur"; fi
  fi
  if [ "$saw_wt" -eq 0 ]; then
    printf '不明'
  elif [ -n "$matches" ]; then
    ff_ic_sanitize_field "$matches"
    printf 'あり（%s）' "$_IC_SAN"
  else
    printf 'なし'
  fi
}

# 衝突したリモートブランチ（IC_BR_HITS: <short>\t<sha>\t<qdir>\t<grp_pr_ok>）ごとに、最後のコミット作成者と
# worktree checkout 有無を調べ、`branch <short>\t<author>\t<worktree>` を stdout へ出す。
# run-bash-hooks.sh の子時間枠（10 秒）を確実に守るため、期限強制手段（timeout/gtimeout/perl）があり、
# 残り時間予算（最大 7 秒起点）内にある場合のみ worktree list と git log を第 1 段並列・
# 未取得 SHA の gh api 補完を第 2 段並列で実行する。
ff_ic_emit_branches() {
  local line short sha qdir pr_ok tmo="${IC_TMO-}" wt_count=0 wi wt_file="" found_wt
  local idx=0 n_br=0 gh_jobs=0 loc_jobs=0 raw_au name email login rest_au pid rem meta_tmo gh_tmo orig_rc
  local wt_dirs=() wt_files=() wt_pids=()
  local br_short=() br_sha=() br_dir=() br_pr_ok=() br_wt_idx=() br_loc_pid=() br_author=() br_wt=() br_gh_pid=()
  local dup_i
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    short="${line%%$'\t'*}"
    rest_au="${line#*$'\t'}"
    sha="${rest_au%%$'\t'*}"
    rest_au="${rest_au#*$'\t'}"
    qdir="${rest_au%%$'\t'*}"
    case "$rest_au" in
      *$'\t'*) pr_ok="${rest_au#*$'\t'}" ;;
      *) pr_ok=0 ;;
    esac
    dup_i=0
    while [ "$dup_i" -lt "$n_br" ]; do
      if [ "${br_short[dup_i]}" = "$short" ] && [ "${br_dir[dup_i]}" = "$qdir" ]; then
        [ "$pr_ok" = 1 ] && br_pr_ok[dup_i]=1
        dup_i=-1
        break
      fi
      dup_i=$((dup_i + 1))
    done
    [ "$dup_i" -eq -1 ] && continue
    br_short[n_br]="$short"
    br_sha[n_br]="$sha"
    br_dir[n_br]="$qdir"
    br_pr_ok[n_br]="$pr_ok"
    br_wt_idx[n_br]=-1
    br_loc_pid[n_br]=""
    br_author[n_br]=""
    br_wt[n_br]="不明"
    br_gh_pid[n_br]=""
    n_br=$((n_br + 1))
  done <<EOF
$IC_BR_HITS
EOF
  [ "$n_br" -gt 0 ] || return 0
  # 第 1 段（並列）: 期限強制手段があり残り予算（7 秒上限 - 経過秒）がある場合のみ worktree list とローカル git log を並列起動
  rem=$((7 - (SECONDS - ${IC_START_SEC:-$SECONDS})))
  if [ "$rem" -gt 0 ] && { [ -n "$tmo" ] || [ -n "${IC_PERL-}" ]; }; then
    meta_tmo="$rem"
    [ "$meta_tmo" -gt 2 ] && meta_tmo=2
    idx=0
    while [ "$idx" -lt "$n_br" ]; do
      qdir="${br_dir[idx]}"
      found_wt=-1
      wi=0
      while [ "$wi" -lt "$wt_count" ]; do
        if [ "${wt_dirs[wi]}" = "$qdir" ]; then
          found_wt=$wi
          break
        fi
        wi=$((wi + 1))
      done
      if [ "$found_wt" -lt 0 ] && [ "$wt_count" -lt 6 ]; then
        wt_file="$IC_QTMP/wt_${wt_count}.out"
        wt_dirs[wt_count]="$qdir"
        wt_files[wt_count]=""
        wt_pids[wt_count]=""
        if [ -d "$qdir" ]; then
          (
            export GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false GIT_SSH_COMMAND=/usr/bin/false
            ff_ic_run_bounded "$meta_tmo" git -C "$qdir" --no-replace-objects -c credential.interactive=never worktree list --porcelain </dev/null
          ) >"$wt_file" 2>/dev/null &
          wt_pids[wt_count]=$!
          wt_files[wt_count]="$wt_file"
        fi
        found_wt=$wt_count
        wt_count=$((wt_count + 1))
      fi
      br_wt_idx[idx]="$found_wt"
      if [ "$loc_jobs" -lt 6 ] && [ -d "$qdir" ] && ff_ic_is_hex_sha "${br_sha[idx]}"; then
        (
          ff_ic_branch_author_local "$qdir" "${br_sha[idx]}" "$tmo" "$meta_tmo" "$IC_QTMP/loc_${idx}.raw"
        ) >"$IC_QTMP/loc_${idx}.author" 2>/dev/null &
        br_loc_pid[idx]=$!
        loc_jobs=$((loc_jobs + 1))
      fi
      idx=$((idx + 1))
    done
    # 第 1 段の完了待ち（最大 meta_tmo 秒）
    wi=0
    while [ "$wi" -lt "$wt_count" ]; do
      pid="${wt_pids[wi]}"
      if [ -n "$pid" ]; then
        wait "$pid" 2>/dev/null || wt_files[wi]=""
      fi
      wi=$((wi + 1))
    done
    idx=0
    while [ "$idx" -lt "$n_br" ]; do
      found_wt="${br_wt_idx[idx]}"
      if [ "$found_wt" -ge 0 ] && [ -n "${wt_files[found_wt]}" ]; then
        br_wt[idx]="$(ff_ic_worktree_status "${wt_files[found_wt]}" "${br_short[idx]}")"
      fi
      pid="${br_loc_pid[idx]}"
      if [ -n "$pid" ] && wait "$pid" 2>/dev/null; then
        raw_au=""
        [ -r "$IC_QTMP/loc_${idx}.author" ] && IFS= read -r raw_au < "$IC_QTMP/loc_${idx}.author" || true
        [ -n "$raw_au" ] && br_author[idx]="$raw_au"
      fi
      idx=$((idx + 1))
    done
    # 第 2 段（並列）: 残り予算があれば、手元に無い 40/64 桁 hex SHA かつ該当組の gh pr list が成功したブランチだけ
    # 対象 SHA を返した origin のホスト・リポジトリへ gh api で補完（環境変数 GH_REPO / GH_HOST は遮断）
    rem=$((7 - (SECONDS - ${IC_START_SEC:-$SECONDS})))
    if [ "$rem" -gt 0 ]; then
      gh_tmo="$rem"
      [ "$gh_tmo" -gt 2 ] && gh_tmo=2
      idx=0
      while [ "$idx" -lt "$n_br" ]; do
        qdir="${br_dir[idx]}"
        if [ -z "${br_author[idx]}" ] && [ "${br_pr_ok[idx]}" = 1 ] && [ "$gh_jobs" -lt 3 ] \
          && [ -d "$qdir" ] && ff_ic_is_hex_sha "${br_sha[idx]}"; then
          (
            CDPATH='' cd -- "$qdir" || exit 1
            unset GH_REPO GH_HOST
            export GH_PROMPT_DISABLED=1
            orig_rc=0
            ff_ic_origin_target "$qdir" || orig_rc=$?
            if [ "$orig_rc" -eq 0 ]; then
              ff_ic_run_bounded "$gh_tmo" gh api --hostname "$_IC_ORIGIN_HOST" "repos/${_IC_ORIGIN_SLUG}/commits/${br_sha[idx]}" </dev/null
            elif [ "$orig_rc" -eq 1 ]; then
              ff_ic_run_bounded "$gh_tmo" gh api "repos/{owner}/{repo}/commits/${br_sha[idx]}" </dev/null
            else
              exit 1
            fi
          ) >"$IC_QTMP/au_${idx}.json" 2>/dev/null &
          br_gh_pid[idx]=$!
          gh_jobs=$((gh_jobs + 1))
        fi
        idx=$((idx + 1))
      done
      idx=0
      while [ "$idx" -lt "$n_br" ]; do
        pid="${br_gh_pid[idx]}"
        if [ -n "$pid" ] && wait "$pid" 2>/dev/null; then
          raw_au="$(jq -r '
            def scrub:
              if type == "string" then
                gsub("\u001b\\[[0-9;?]*[@-~]|\u001b\\][^\u0007\u001b]*(\u0007|\u001b\\\\)"; "")
                | gsub("[\u0000-\u001f\u007f-\u009f]"; " ")
              else "" end;
            select(type == "object")
            | [
                ((.commit.author.name // "") | scrub),
                ((.commit.author.email // "") | scrub),
                ((.author.login // "") | scrub)
              ] | join("\t")
          ' "$IC_QTMP/au_${idx}.json" 2>/dev/null)" || raw_au=""
          raw_au="${raw_au%%$'\n'*}"
          raw_au="${raw_au%$'\r'}"
          case "$raw_au" in
            *$'\t'*$'\t'*)
              name="${raw_au%%$'\t'*}"
              rest_au="${raw_au#*$'\t'}"
              email="${rest_au%%$'\t'*}"
              login="${rest_au#*$'\t'}"
              ff_ic_format_author "$name" "$email" "$login"
              br_author[idx]="$_IC_AUTHOR" ;;
          esac
        fi
        idx=$((idx + 1))
      done
    fi
  fi
  idx=0
  while [ "$idx" -lt "$n_br" ]; do
    printf 'branch %s\t%s\t%s\n' "${br_short[idx]}" "${br_author[idx]:-不明}" "${br_wt[idx]:-不明}"
    idx=$((idx + 1))
  done
}

# 元のコマンド文字列の、衝突した各非空区間（仕様ファイル: <区間番号>\t<対象フラグ 0|1>\t<先頭生トークン>\t<正規化区間文字列>）の
# 単純コマンド直前へ `FF_ISSUE_COLLISION_ACK=1 ` を差し込んだ書き換え案を stdout へ出す。
# コメント・heredoc 本文・引用・行継続は元のバイト列のまま保ち、コマンド内の全非空区間の総数・並び・
# 正規化文字列および対象区間の先頭トークンが全件一致した場合だけ rc 0 を返す（仕様ファイルは環境変数
# IC_RW_SPEC 経由で開き、`=` を含むパス引数を awk が代入と誤認する境界を避ける）。
_FF_IC_REWRITE_AWK='
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function normws(s) { gsub(/[ \t\r\n]+/, " ", s); return trim(s) }
  function wordstart(p) { return (p == "" || p == " " || p == "\t" || p == ";" || p == "&" || p == "|" || p == "(" || p == ")") }
  function push(x) { sp++; st[sp] = x; pd[sp] = 0 }
  function pop() { if (sp > 0) sp-- }
  function is_skip_word(w) {
    return (w == "if" || w == "then" || w == "else" || w == "elif" ||
            w == "while" || w == "until" || w == "for" || w == "do" ||
            w == "!" || w == "{" || w == "}" || w == "(")
  }
  function add_insert(ln, col,    k) {
    k = ++ins_n[ln]
    ins_col[ln, k] = col
  }
  function start_seg() {
    if (!in_seg) {
      in_seg = 1
      seg_ord++
      seg_found = 0
      expect_time_p = 0
      seg_code = ""
      cand_ln = 0
      cand_col = 0
    }
  }
  function finish_token() {
    if (!tok_active) return
    if (!seg_found) {
      if (expect_time_p && !tok_quoted && tok == "-p") {
        expect_time_p = 0
      } else if (!tok_quoted && tok == "time") {
        expect_time_p = 1
      } else if (!tok_quoted && is_skip_word(tok)) {
        expect_time_p = 0
      } else {
        expect_time_p = 0
        seg_found = 1
        if (is_target[seg_ord] && !matched[seg_ord]) {
          if (exp_tok[seg_ord] == "" || tok == exp_tok[seg_ord]) {
            cand_ln = tok_line
            cand_col = tok_col
          }
        }
      }
    }
    tok = ""; tok_active = 0; tok_quoted = 0; tok_line = 0; tok_col = 0
  }
  function end_segment(    sc) {
    finish_token()
    if (in_seg) {
      sc = normws(seg_code)
      if (!(seg_ord in has_seg) || sc != exp_code[seg_ord]) {
        seg_mismatch = 1
      } else if (is_target[seg_ord] && cand_ln > 0 && !matched[seg_ord]) {
        add_insert(cand_ln, cand_col)
        matched[seg_ord] = 1
        matched_cnt++
      }
    }
    in_seg = 0
    seg_found = 0
    expect_time_p = 0
    seg_code = ""
    cand_ln = 0
    cand_col = 0
  }
  function append_tok(ch, ln, col, is_q) {
    start_seg()
    if (!tok_active) {
      tok_active = 1
      tok_line = ln
      tok_col = col
    }
    if (is_q) tok_quoted = 1
    tok = tok ch
    seg_code = seg_code ch
  }
  function add_inner(ch) {
    if (!seg_found && tok_active) tok = tok ch
    if (in_seg) seg_code = seg_code ch
  }
  BEGIN {
    sp = 0; nd = 0; np = 0; sq = sprintf("%c", 39)
    in_seg = 0; seg_ord = 0; seg_found = 0; expect_time_p = 0
    seg_code = ""; cand_ln = 0; cand_col = 0; seg_mismatch = 0
    tok = ""; tok_active = 0; tok_quoted = 0; tok_line = 0; tok_col = 0
    continued = 0; prev_keep = ""; expected_segs = 0; expected_cnt = 0; matched_cnt = 0; nlines = 0
    spec_path = ENVIRON["IC_RW_SPEC"]
    if (spec_path != "") {
      while ((getline spec_line < spec_path) > 0) {
        t1 = index(spec_line, "\t")
        if (t1 > 0) {
          so = substr(spec_line, 1, t1 - 1) + 0
          rest_spec = substr(spec_line, t1 + 1)
          t2 = index(rest_spec, "\t")
          if (t2 > 0 && !(so in has_seg)) {
            tgt_flag = substr(rest_spec, 1, t2 - 1)
            rest_spec = substr(rest_spec, t2 + 1)
            t3 = index(rest_spec, "\t")
            if (t3 > 0) {
              has_seg[so] = 1
              expected_segs++
              exp_tok[so] = substr(rest_spec, 1, t3 - 1)
              exp_code[so] = substr(rest_spec, t3 + 1)
              if (tgt_flag == "1") {
                is_target[so] = 1
                expected_cnt++
              }
            }
          }
        }
      }
      close(spec_path)
    }
  }
  {
    nlines = NR
    lines[nlines] = $0
    s = $0
    if (nd > 0) {
      if (trim(s) == d[1]) {
        for (k = 1; k < nd; k++) d[k] = d[k + 1]
        nd--
      }
      next
    }
    n = length(s)
    if (sp > 0 && in_seg) seg_code = seg_code "\n"
    prev = (sp == 0) ? (continued ? prev_keep : "") : "x"
    continued = 0
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1); nx = substr(s, i + 1, 1)
      top = (sp > 0) ? st[sp] : "T"
      if (top == "S") {
        add_inner(c)
        if (c == sq) { pop(); prev = "x" }
        continue
      }
      if (top == "A" || top == "B") {
        add_inner(c)
        if (c == "\\") { add_inner(nx); i++; continue }
        if ((top == "A" && c == sq) || (top == "B" && c == "`")) { pop(); prev = "x" }
        continue
      }
      if (top == "D") {
        add_inner(c)
        if (c == "\\") { add_inner(nx); i++; continue }
        if (c == "\"") { pop(); prev = "x"; continue }
        if (c == "$" && nx == "(" && substr(s, i + 2, 1) == "(") { add_inner("(("); i += 2; push("M"); pd[sp] = 2; continue }
        if (c == "$" && nx == "(") { add_inner(nx); i++; push("C"); prev = "("; continue }
        if (c == "`") { push("B"); continue }
        continue
      }
      if (top == "M") {
        add_inner(c)
        if (c == "(") pd[sp]++
        else if (c == ")") { pd[sp]--; if (pd[sp] <= 0) { pop(); prev = "x" } }
        continue
      }
      if (top == "P") {
        add_inner(c)
        if (c == "\\") { add_inner(nx); i++; continue }
        if (c == sq) { push("S"); continue }
        if (c == "\"") { push("D"); continue }
        if (c == "{") pd[sp]++
        else if (c == "}") { pd[sp]--; if (pd[sp] <= 0) { pop(); prev = "x" } }
        continue
      }
      # T / C（コードの文脈）
      if (c == "\\") {
        if (i == n && np == 0) {
          continued = 1
          prev_keep = prev
          break
        }
        if (sp == 0) append_tok(c nx, nlines, i, 1)
        else add_inner(c nx)
        i++; prev = "x"; continue
      }
      if (c == sq) { if (sp == 0) append_tok(c, nlines, i, 1); else add_inner(c); push("S"); continue }
      if (c == "\"") { if (sp == 0) append_tok(c, nlines, i, 1); else add_inner(c); push("D"); continue }
      if (c == "`") { if (sp == 0) append_tok(c, nlines, i, 1); else add_inner(c); push("B"); continue }
      if (c == "$" && nx == sq) { if (sp == 0) append_tok(c nx, nlines, i, 1); else add_inner(c nx); push("A"); i++; continue }
      if (c == "$" && nx == "(" && substr(s, i + 2, 1) == "(") { if (sp == 0) append_tok("$((", nlines, i, 1); else add_inner("$(("); i += 2; push("M"); pd[sp] = 2; continue }
      if (c == "$" && nx == "(") { if (sp == 0) append_tok(c nx, nlines, i, 1); else add_inner(c nx); push("C"); i++; prev = "("; continue }
      if ((c == "<" || c == ">") && nx == "(") { if (sp == 0) append_tok(c nx, nlines, i, 1); else add_inner(c nx); push("C"); i++; prev = "("; continue }
      if (c == "$" && nx == "{") { if (sp == 0) append_tok(c nx, nlines, i, 1); else add_inner(c nx); push("P"); pd[sp] = 1; i++; continue }
      if (c == "(" && nx == "(" && wordstart(prev)) { if (sp == 0) append_tok("((", nlines, i, 1); else add_inner("(("); push("M"); pd[sp] = 2; i++; continue }
      if (c == "#" && wordstart(prev)) { if (sp == 0) finish_token(); break }
      if (top == "C") {
        if (c == "(") { add_inner(c); pd[sp]++; prev = c; continue }
        if (c == ")") { add_inner(c); if (pd[sp] == 0) { pop(); prev = "x" } else { pd[sp]--; prev = c } continue }
      }
      if (c == "<" && nx == "<" && substr(s, i + 2, 1) == "<") {
        if (sp == 0) { finish_token(); start_seg(); seg_code = seg_code "<<<" } else add_inner("<<<")
        i += 2; prev = "<"; continue
      }
      if (c == "<" && nx == "<") {
        if (sp == 0) { finish_token(); start_seg() }
        j = i + 2
        if (substr(s, j, 1) == "-") j++
        while (j <= n && (substr(s, j, 1) == " " || substr(s, j, 1) == "\t")) j++
        w = ""
        while (j <= n) {
          e = substr(s, j, 1)
          if (e == " " || e == "\t" || e == ";" || e == "|" || e == "&" || e == "<" || e == ">" || e == "(" || e == ")") break
          if (e != sq && e != "\"" && e != "\\") w = w e
          j++
        }
        if (sp > 0) add_inner(substr(s, i, j - i))
        else seg_code = seg_code substr(s, i, j - i)
        i = j - 1; prev = "x"
        if (w != "") { np++; p[np] = w }
        continue
      }
      if (sp > 0) {
        add_inner(c)
        prev = c
        continue
      }
      # 最上位（sp == 0）の区間区切り・空白・括弧・通常文字
      if (c == " " || c == "\t") { finish_token(); if (in_seg) seg_code = seg_code " "; prev = c; continue }
      if (c == ";") { end_segment(); if (nx == ";") i++; prev = ";"; continue }
      if (c == "&" && nx == "&") { end_segment(); i++; prev = "&"; continue }
      if (c == "|" && nx == "|") { end_segment(); i++; prev = "|"; continue }
      if (c == "|" && prev != ">") { end_segment(); if (nx == "&") i++; prev = "|"; continue }
      if (c == "&" && prev != ">" && prev != "<" && nx != ">" && nx != "-" && nx !~ /[0-9]/) { end_segment(); prev = "&"; continue }
      if (c == "(") { finish_token(); append_tok("(", nlines, i, 0); finish_token(); prev = "("; continue }
      if (c == ")") { finish_token(); start_seg(); seg_code = seg_code ")"; prev = ")"; continue }
      append_tok(c, nlines, i, 0)
      prev = c
    }
    if (!continued) {
      for (k = 1; k <= np; k++) { nd++; d[nd] = p[k] }
      np = 0
      if (sp == 0) end_segment()
    }
  }
  END {
    if (sp == 0) end_segment()
    if (sp > 0 || nd > 0 || seg_mismatch || expected_segs <= 0 || seg_ord != expected_segs || expected_cnt <= 0 || matched_cnt != expected_cnt) exit 1
    for (ln = 1; ln <= nlines; ln++) {
      s = lines[ln]
      cnt = ins_n[ln] + 0
      if (cnt == 0) {
        print s
      } else {
        out = ""; pos = 1
        for (k = 1; k <= cnt; k++) {
          col = ins_col[ln, k]
          out = out substr(s, pos, col - pos) "FF_ISSUE_COLLISION_ACK=1 "
          pos = col
        }
        print out substr(s, pos)
      }
    }
  }
'

ff_ic_rewrite_cmd() { # <cmd> <spec_file>
  local cmd="$1" spec="$2"
  [ -n "$cmd" ] && [ -s "$spec" ] || return 1
  printf '%s\n' "$cmd" | IC_RW_SPEC="$spec" LC_ALL=C "${FF_LEX_AWK:-awk}" "$_FF_IC_REWRITE_AWK" 2>/dev/null
}

# 1 つの組（照会する場所）について、git ls-remote と gh pr list を並行に 1 回ずつ走らせ、
# 衝突を IC_HITS（<種類 名前>\t<番号> の行）へ足す。失敗・打ち切り・照会の省略は IC_* の印へ置く。
ff_ic_query_group() { # <組> <番号の一覧（1 行 1 件）>
  local grp="$1" nums="$2" kind dir head="" repo="" rest qdir q self="" self_known=1 br_skip=0
  local search="" n sha ref short ls_rc=0 gh_rc=0 grp_pr_ok=0 pid_ls="" pid_gh="" len=0 num closed pr_hit=0 tmo
  local gh_empty=0 gh_l1="" gh_lx="" gh_extra=0 gh_first=""
  IC_QN=$((IC_QN + 1))
  q="$IC_QTMP/q$IC_QN"
  mkdir -p "$q" || { IC_PR_FAIL=1; IC_BR_FAIL=1; return 0; }
  kind="${grp%%$'\037'*}"
  rest="${grp#*$'\037'}"
  if [ "$kind" = p ]; then
    dir="${rest%%$'\037'*}"
    rest="${rest#*$'\037'}"
    head="${rest%%$'\037'*}"
    repo="${rest#*$'\037'}"
  else
    dir="$rest"
  fi
  qdir="$dir"
  [ -n "$qdir" ] || qdir="${IC_CWD:-.}"
  [ -n "$qdir" ] || qdir="."
  # 自分のブランチ（PR 作成の組だけ）: --head の値、無ければ PR を作る場所の現在ブランチ
  if [ "$kind" = p ]; then
    if [ -n "$head" ]; then
      self="${head##*:}"
    elif [ -n "$dir" ]; then
      self="$(git -C "$dir" symbolic-ref --quiet --short HEAD 2>/dev/null)" || self=""
      [ -n "$self" ] || self_known=0
    else
      self_known=0
    fi
    # 別のリポジトリへ PR を作るとき・自分のブランチを確定できないときは、リモートブランチを照会しない
    if [ -n "$repo" ]; then
      br_skip=1
      IC_SKIP_REPO=1
    elif [ "$self_known" -eq 0 ]; then
      br_skip=1
      IC_SKIP_SELF=1
    fi
  fi
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    if [ -z "$search" ]; then search="$n"; else search="$search OR $n"; fi
  done <<EOF
$nums
EOF
  tmo="${IC_TMO-}"
  # 2 本の照会を並行に走らせる（どちらも 4 秒で打ち切る。認証の対話入力は待たない）
  if [ "$br_skip" -eq 0 ]; then
    (
      if [ -n "$tmo" ]; then
        GIT_TERMINAL_PROMPT=0 "$tmo" 4 git -C "$qdir" ls-remote --heads origin
      else
        GIT_TERMINAL_PROMPT=0 git -C "$qdir" ls-remote --heads origin
      fi
    ) >"$q/ls" 2>"$q/ls.err" &
    pid_ls=$!
  fi
  if [ -d "$qdir" ]; then
    (
      cd "$qdir" || exit 1
      set -- gh pr list --state open --limit 50 --json number,title,body,headRefName --search "$search"
      [ -n "$repo" ] && set -- "$@" --repo "$repo"
      if [ -n "$tmo" ]; then "$tmo" 4 "$@"; else "$@"; fi
    ) >"$q/gh" 2>"$q/gh.err" &
    pid_gh=$!
  fi
  [ -z "$pid_ls" ] || wait "$pid_ls" || ls_rc=$?
  if [ -n "$pid_gh" ]; then
    wait "$pid_gh" || gh_rc=$?
  else
    gh_rc=1
  fi
  # open PR: 件名か本文が N を閉じるもの（PR 作成の組では自分のブランチを head に持つ PR を除く）
  if [ "$gh_rc" -ne 0 ]; then
    IC_PR_FAIL=1
  else
    # 空配列 `[]`（最多ケース）は jq / awk を起動せず即確定する
    if [ -s "$q/gh" ]; then
      IFS= read -r gh_l1 < "$q/gh" || gh_l1=""
      gh_l1="${gh_l1%$'\r'}"
      if [ "$gh_l1" = "[]" ]; then
        gh_extra=0
        { IFS= read -r _; while IFS= read -r gh_lx; do case "$gh_lx" in *[![:space:]]*) gh_extra=1; break ;; esac; done; } < "$q/gh"
        [ "$gh_extra" -eq 0 ] && gh_empty=1
      fi
    fi
    if [ "$gh_empty" -eq 1 ]; then
      grp_pr_ok=1
    elif jq -er --arg self "$self" --arg kind "$kind" '
      select(type == "array")
      | ("__LEN__\t\(length)"),
        (.[]
          | select(($kind != "p") or ($self == "") or ((.headRefName // "") != $self))
          | "\(.number)\t\((.title // "") + " " + (.body // "") | gsub("[\r\n\t]"; " "))")
    ' "$q/gh" > "$q/gh.rows" 2>/dev/null; then
      IFS= read -r gh_first < "$q/gh.rows" || gh_first=""
      case "$gh_first" in
        '__LEN__'$'\t'*)
          len="${gh_first#__LEN__$'\t'}"
          grp_pr_ok=1
          if [ "$len" -gt 0 ]; then
            if sed '1d' "$q/gh.rows" | LC_ALL=C awk "$_FF_IC_CLOSING_AWK" > "$q/closed" 2>/dev/null; then
              while IFS="$(printf '\t')" read -r num closed; do
                [ -n "$num" ] || continue
                ff_ic_has_number "$closed" "$nums" || continue
                pr_hit=1
                case "
$IC_HITS" in
                  *"
pr ${num}	${closed}	${grp}
"*) ;;
                  *) IC_HITS="${IC_HITS}pr ${num}	${closed}	${grp}"$'\n' ;;
                esac
              done < "$q/closed"
              [ "$pr_hit" -eq 1 ] || [ "$len" -ne 50 ] || IC_TRUNC=1
            else
              IC_PR_FAIL=1
              grp_pr_ok=0
            fi
          fi ;;
        *)
          IC_PR_FAIL=1 ;;
      esac
    else
      IC_PR_FAIL=1
    fi
  fi
  # リモートブランチ: refs/heads/*/#N-*（PR 作成の組では自分のブランチを除く）
  if [ "$br_skip" -eq 0 ]; then
    if [ "$ls_rc" -ne 0 ]; then
      IC_BR_FAIL=1
    else
      while IFS=$'\t' read -r sha ref || [ -n "$sha" ] || [ -n "$ref" ]; do
        sha="${sha%$'\r'}"
        ref="${ref%$'\r'}"
        case "$ref" in
          refs/heads/*) short="${ref#refs/heads/}" ;;
          *) continue ;;
        esac
        if [ "$kind" = p ] && [ "$short" = "$self" ]; then
          continue
        fi
        while IFS= read -r n; do
          [ -n "$n" ] || continue
          case "$short" in
            */"#$n"-*)
              IC_HITS="${IC_HITS}branch ${short}	${n}	${grp}"$'\n'
              IC_BR_HITS="${IC_BR_HITS}${short}	${sha}	${qdir}	${grp_pr_ok}"$'\n' ;;
          esac
        done <<EOF
$nums
EOF
      done < "$q/ls"
    fi
  fi
  return 0
}

# PR URL（https://<host>/<owner>/<repo>/pull/<N>...）から gh --repo 形式を取り出す。
ff_ic_reopen_url_repo() { # <url> → _IC_URL_REPO（github.com は owner/repo、その他は host/owner/repo）
  local u="${1-}" rest="" host="" host_l="" owner="" repo_name="" after=""
  _IC_URL_REPO=""
  case "$u" in
    https://*|http://*) rest="${u#*://}" ;;
    *) return 1 ;;
  esac
  case "$rest" in
    */*/*/pull/[0-9]*) ;;
    *) return 1 ;;
  esac
  host="${rest%%/*}"
  after="${rest#*/}"
  owner="${after%%/*}"
  after="${after#*/}"
  repo_name="${after%%/*}"
  case "$host" in ''|*[!A-Za-z0-9.:-]*) return 1 ;; esac
  case "$owner" in ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
  case "$repo_name" in ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
  host_l="$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]')"
  if [ "$host_l" = "github.com" ]; then
    _IC_URL_REPO="${owner}/${repo_name}"
  else
    _IC_URL_REPO="${host}/${owner}/${repo_name}"
  fi
  return 0
}

# --repo 形式（owner/repo・host/owner/repo・https://host/owner/repo[.git]）から小文字 owner/repo を取り出す。
ff_ic_reopen_repo_slug_lower() { # <repo_spec> → stdout: owner/repo（解析不能は空）
  local s="${1-}" rest="" own="" rep=""
  case "$s" in
    https://*|http://*) rest="${s#*://}"; rest="${rest#*/}" ;;
    */*/*) rest="${s#*/}" ;;
    */*) rest="$s" ;;
    *) return 0 ;;
  esac
  rest="${rest%/}"
  rest="${rest%.git}"
  case "$rest" in
    */*/*) return 0 ;;
    */*)
      own="${rest%%/*}"
      rep="${rest#*/}"
      case "$own" in ''|.|..|*[!A-Za-z0-9._-]*) return 0 ;; esac
      case "$rep" in ''|.|..|*[!A-Za-z0-9._-]*) return 0 ;; esac
      printf '%s/%s' "$own" "$rep" | tr '[:upper:]' '[:lower:]' ;;
  esac
}

# PR の JSON（単体オブジェクトまたは配列）を検証してストリーム展開し、各 PR が参照する Issue 鍵
# （同一リポジトリは #<N>、別リポジトリは <owner>/<repo>#<N>）を `<pr_num>\t<issue_key>` で出す。
# コードフェンス・インラインコード・HTML コメント内の記述は数えない。不正型は非 0 で返す。
ff_ic_reopen_scan_refs() { # <json_file> <single|array> <repo_lower_or_empty>
  local json_file="$1" mode="$2" repo_l="$3" stream_file=""
  stream_file="$IC_QTMP/reopen_stream_${IC_QN}.tsv"
  if ! jq -er --arg mode "$mode" --arg repo "$repo_l" '
    def valid_pr($need_num):
      (type == "object")
      and (if $need_num then ((.number | type) == "number" and (.number | floor) == .number and .number > 0)
           else ((.number == null) or ((.number | type) == "number" and (.number | floor) == .number and .number > 0)) end)
      and ((.title == null) or ((.title | type) == "string"))
      and ((.body == null) or ((.body | type) == "string"))
      and ((.headRefName == null) or ((.headRefName | type) == "string"))
      and ((.closingIssuesReferences == null) or (
        ((.closingIssuesReferences | type) == "array")
        and all(.closingIssuesReferences[]; type == "object")
      ));
    def norm_repo_ref($u):
      ($u | sub("^https?://[^/]+/"; "") | sub("/issues/"; "#") | ascii_downcase) as $tok
      | if ($repo != "") and ($tok | startswith($repo + "#")) then
          "#" + ($tok | sub("^[^#]*#"; ""))
        else $tok end;
    def emit_pr:
      ((.number // 0) | tostring) as $num
      | (
          ("HEAD\t" + $num + "\t" + ((.headRefName // "") | gsub("[\r\n\t]+"; " "))),
          ((.closingIssuesReferences // [])[]?
            | if (.url | type) == "string" and (.url | test("/issues/[0-9]+$")) then
                "CLOSING\t" + $num + "\t" + norm_repo_ref(.url)
              elif (.number | type) == "number" then
                "CLOSING\t" + $num + "\t#" + (.number | tostring)
              else empty end),
          ("TITLE\t" + $num + "\t" + ((.title // "") | gsub("[\r\n\t]+"; " "))),
          ("BODY_BEGIN\t" + $num),
          (((.body // "") | gsub("\r"; "") | split("\n"))[] | "BODY\t" + $num + "\t" + .),
          ("BODY_END\t" + $num)
        );
    if $mode == "single" then
      if valid_pr(false) then emit_pr else error("invalid single pr") end
    else
      if (type == "array") and all(.[]; valid_pr(true)) then
        (.[] | emit_pr)
      else error("invalid pr array") end
    end
  ' "$json_file" > "$stream_file" 2>/dev/null; then
    return 1
  fi
  LC_ALL=C "${FF_LEX_AWK:-awk}" -v repo="$repo_l" '
    BEGIN {
      FS = "\t"
      in_fence = 0; fence_ch = ""; fence_len = 0; in_comment = 0
    }
    function isw(c) { return (c ~ /[a-z0-9_]/) }
    function isrepo(c) { return (c ~ /[a-z0-9._-]/) }
    function emit(num, tok) {
      if (tok == "") return
      if (repo != "" && index(tok, repo "#") == 1) {
        tok = "#" substr(tok, length(repo) + 2)
      }
      if (!((num SUBSEP tok) in seen)) {
        seen[num, tok] = 1
        print num "\t" tok
      }
    }
    function branch_issue(br,    pos, rest, digits, i, c) {
      pos = index(br, "/#")
      if (pos == 0) return ""
      rest = substr(br, pos + 2)
      digits = ""
      for (i = 1; i <= length(rest); i++) {
        c = substr(rest, i, 1)
        if (c ~ /[0-9]/) digits = digits c
        else if (c == "-") return (digits != "" ? "#" digits : "")
        else return ""
      }
      return ""
    }
    function find_code_span_end(raw, start, n,    bt, j, u) {
      bt = 0
      while (start + bt <= n && substr(raw, start + bt, 1) == "`") bt++
      j = start + bt
      while (j <= n) {
        if (substr(raw, j, 1) == "`") {
          u = 0
          while (j + u <= n && substr(raw, j + u, 1) == "`") u++
          if (u == bt) return j + u - 1
          j += u
          continue
        }
        j++
      }
      return 0
    }
    function take_visible(raw,    i, n, out, rest, c, endp, bt) {
      out = ""
      i = 1
      n = length(raw)
      while (i <= n) {
        if (in_comment) {
          rest = substr(raw, i)
          if (substr(rest, 1, 3) == "-->") { in_comment = 0; i += 3; continue }
          i++
          continue
        }
        c = substr(raw, i, 1)
        if (c == "`") {
          endp = find_code_span_end(raw, i, n)
          if (endp > 0) {
            out = out substr(raw, i, endp - i + 1)
            i = endp + 1
            continue
          }
          bt = 0
          while (i + bt <= n && substr(raw, i + bt, 1) == "`") bt++
          out = out substr(raw, i, bt)
          i += bt
          continue
        }
        rest = substr(raw, i)
        if (substr(rest, 1, 4) == "<!--") { in_comment = 1; i += 4; continue }
        out = out c
        i++
      }
      return out
    }
    function strip_inline_code(raw,    i, n, out, c, endp, bt) {
      out = ""
      i = 1
      n = length(raw)
      while (i <= n) {
        c = substr(raw, i, 1)
        if (c == "`") {
          endp = find_code_span_end(raw, i, n)
          if (endp > 0) {
            out = out " "
            i = endp + 1
            continue
          }
          bt = 0
          while (i + bt <= n && substr(raw, i + bt, 1) == "`") bt++
          out = out substr(raw, i, bt)
          i += bt
          continue
        }
        out = out c
        i++
      }
      return out
    }
    function parse_issue_url_at(num, s, j,    n, p, start, own, rep, digits) {
      n = length(s)
      if (substr(s, j, 8) != "https://" && substr(s, j, 7) != "http://") return 0
      p = j + (substr(s, j, 8) == "https://" ? 8 : 7)
      while (p <= n && substr(s, p, 1) != "/" && substr(s, p, 1) !~ /[ \t]/) p++
      if (p > n || substr(s, p, 1) != "/") return 0
      p++
      start = p
      while (p <= n && isrepo(substr(s, p, 1))) p++
      if (p == start || p > n || substr(s, p, 1) != "/") return 0
      own = substr(s, start, p - start)
      p++
      start = p
      while (p <= n && isrepo(substr(s, p, 1))) p++
      if (p == start || p > n || substr(s, p, 1) != "/") return 0
      rep = substr(s, start, p - start)
      if (substr(s, p, 8) != "/issues/") return 0
      p += 8
      digits = ""
      while (p <= n && substr(s, p, 1) ~ /[0-9]/) { digits = digits substr(s, p, 1); p++ }
      if (digits == "") return 0
      if (p <= n && (isw(substr(s, p, 1)) || substr(s, p, 1) == "/")) return 0
      emit(num, own "/" rep "#" digits)
      return p
    }
    function parse_ref_at(num, s, j,    n, start, p, own, rep, digits, up) {
      n = length(s)
      if (j > n) return 0
      if (substr(s, j, 1) == "#") {
        j++
        digits = ""
        while (j <= n && substr(s, j, 1) ~ /[0-9]/) { digits = digits substr(s, j, 1); j++ }
        if (digits == "") return 0
        if (j <= n && isw(substr(s, j, 1))) return 0
        emit(num, "#" digits)
        return j
      }
      up = parse_issue_url_at(num, s, j)
      if (up > 0) return up
      start = j
      p = j
      while (p <= n && isrepo(substr(s, p, 1))) p++
      if (p == start || p > n || substr(s, p, 1) != "/") return 0
      own = substr(s, start, p - start)
      p++
      start = p
      while (p <= n && isrepo(substr(s, p, 1))) p++
      if (p == start || p > n || substr(s, p, 1) != "#") return 0
      rep = substr(s, start, p - start)
      p++
      digits = ""
      while (p <= n && substr(s, p, 1) ~ /[0-9]/) { digits = digits substr(s, p, 1); p++ }
      if (digits == "") return 0
      if (p <= n && isw(substr(s, p, 1))) return 0
      emit(num, own "/" rep "#" digits)
      return p
    }
    function scan_refs(num, text,    s, n, i, prev, c, kws, k, L, j, had_colon, nx, np, up, has_sep) {
      kws[1] = "resolved"; kws[2] = "resolves"; kws[3] = "resolve"
      kws[4] = "closes"; kws[5] = "closed"; kws[6] = "close"
      kws[7] = "fixes"; kws[8] = "fixed"; kws[9] = "fix"
      kws[10] = "refs"; kws[11] = "ref"
      s = tolower(text)
      n = length(s)
      i = 1
      while (i <= n) {
        prev = (i == 1) ? "" : substr(s, i - 1, 1)
        c = substr(s, i, 1)
        if ((i == 1 || !isw(prev)) && c == "h") {
          up = parse_issue_url_at(num, s, i)
          if (up > 0) { i = up; continue }
        }
        if ((i == 1 || !isw(prev)) && isw(c)) {
          nx = 0
          for (k = 1; k <= 11; k++) {
            L = length(kws[k])
            if (i + L - 1 > n) continue
            if (substr(s, i, L) != kws[k]) continue
            if (i + L <= n && isw(substr(s, i + L, 1))) continue
            j = i + L
            had_colon = 0
            if (j <= n && substr(s, j, 1) == ":") { had_colon = 1; j++ }
            if (!had_colon && (j > n || substr(s, j, 1) !~ /[ \t]/)) continue
            while (j <= n && substr(s, j, 1) ~ /[ \t]/) j++
            np = parse_ref_at(num, s, j)
            if (np == 0) continue
            j = np
            while (1) {
              np = j
              has_sep = 0
              while (np <= n && substr(s, np, 1) ~ /[ \t]/) np++
              if (np <= n && substr(s, np, 1) == ",") {
                has_sep = 1
                np++
                while (np <= n && substr(s, np, 1) ~ /[ \t]/) np++
              }
              if (np + 2 <= n && substr(s, np, 3) == "and" && (np + 3 > n || !isw(substr(s, np + 3, 1)))) {
                has_sep = 1
                np += 3
                while (np <= n && substr(s, np, 1) ~ /[ \t]/) np++
              }
              if (!has_sep) break
              np = parse_ref_at(num, s, np)
              if (np == 0) break
              j = np
            }
            nx = j
            break
          }
          if (nx > 0) { i = nx; continue }
        }
        i++
      }
    }
    { sub(/\r$/, "") }
    $1 == "HEAD" {
      btok = branch_issue($3)
      if (btok != "") emit($2, btok)
      next
    }
    $1 == "CLOSING" {
      emit($2, $3)
      next
    }
    $1 == "TITLE" {
      scan_refs($2, strip_inline_code($3))
      next
    }
    $1 == "BODY_BEGIN" {
      in_fence = 0; fence_ch = ""; fence_len = 0; in_comment = 0
      next
    }
    $1 == "BODY_END" {
      in_fence = 0; fence_ch = ""; fence_len = 0; in_comment = 0
      next
    }
    $1 == "BODY" {
      num = $2
      t1 = index($0, "\t")
      rest0 = substr($0, t1 + 1)
      t2 = index(rest0, "\t")
      raw = substr(rest0, t2 + 1)
      if (in_fence) {
        r = raw
        sub(/^[[:space:]]+/, "", r)
        fc = 0
        while (fc < length(r) && substr(r, fc + 1, 1) == fence_ch) fc++
        tail = substr(r, fc + 1)
        if (fc >= fence_len && tail ~ /^[[:space:]]*$/) in_fence = 0
        next
      }
      vis = take_visible(raw)
      r = vis
      sub(/^[[:space:]]+/, "", r)
      if (match(r, /^[`~]/)) {
        fc_ch = substr(r, 1, 1)
        fc_len = 0
        while (fc_len < length(r) && substr(r, fc_len + 1, 1) == fc_ch) fc_len++
        if (fc_len >= 3 && !(fc_ch == "`" && index(substr(r, fc_len + 1), "`"))) {
          in_fence = 1; fence_ch = fc_ch; fence_len = fc_len
          next
        }
      }
      if (vis ~ /[^[:space:]]/) scan_refs(num, strip_inline_code(vis))
      next
    }
  ' "$stream_file" 2>/dev/null
}

# gh pr reopen <target> の実行前確認（止めない）。
# PR の最後の close コメント要約と、同じ Issue を参照する別の open PR を IC_REOPEN_NOTES へ積む。
# 照会に失敗した・解析できない・打ち切られた・時間予算を超過した回は「未確認」と明示し、黙って通さない。
ff_ic_query_reopen() { # <qdir> <target> <explicit_repo>
  local qdir="$1" target="$2" explicit_repo="$3" list_repo="" eff_dir="" q="" label=""
  local view_rc=0 list_rc=0 refs_rc=0 tmo_sec=3 rem=0 meta="" pr_num="" pr_repo_l=""
  local c_status="" c_author="" c_at="" c_summary="" refs_out="" ref_tok=""
  local target_refs="" issues_csv="" list_len="" list_ok=1 truncated=0
  local others_status="none" others_out="" matched_list="" m_num="" m_rest="" m_issues="" m_title=""
  local block="" comment_line="" others_line=""

  IC_QN=$((IC_QN + 1))
  q="$IC_QTMP/r$IC_QN"
  mkdir -p "$q" || {
    IC_REOPEN_NOTES="${IC_REOPEN_NOTES:+${IC_REOPEN_NOTES}$'\n'}PR ${target} の reopen 前確認は未確認です（作業領域を作成できませんでした）。"
    return 0
  }

  case "$target" in
    *[!0-9]*) label="PR ${target}" ;;
    *) label="PR #${target}" ;;
  esac

  ff_ic_reopen_url_repo "$target" || true
  list_repo="${explicit_repo:-$_IC_URL_REPO}"

  if [ -z "$qdir" ] && [ -z "$list_repo" ]; then
    IC_REOPEN_NOTES="${IC_REOPEN_NOTES:+${IC_REOPEN_NOTES}$'\n'}${label} の reopen 前確認は未確認です（作業ディレクトリを確定できないため、最後の close コメントと同じ Issue の別の open PR を確認できませんでした）。黙らせる場合: コマンド直前へ FF_ISSUE_COLLISION_ACK=1 を付けて実行。"
    return 0
  fi
  eff_dir="${qdir:-${IC_CWD:-.}}"
  [ -n "$eff_dir" ] || eff_dir="."
  if [ ! -d "$eff_dir" ]; then
    IC_REOPEN_NOTES="${IC_REOPEN_NOTES:+${IC_REOPEN_NOTES}$'\n'}${label} の reopen 前確認は未確認です（作業ディレクトリが存在しないため、最後の close コメントと同じ Issue の別の open PR を確認できませんでした）。黙らせる場合: コマンド直前へ FF_ISSUE_COLLISION_ACK=1 を付けて実行。"
    return 0
  fi

  rem=$((7 - (SECONDS - ${IC_START_SEC:-$SECONDS})))
  if [ "$rem" -le 0 ]; then
    IC_REOPEN_NOTES="${IC_REOPEN_NOTES:+${IC_REOPEN_NOTES}$'\n'}${label} の reopen 前確認は未確認です（時間予算超過のため、最後の close コメントと同じ Issue の別の open PR を確認できませんでした）。黙らせる場合: コマンド直前へ FF_ISSUE_COLLISION_ACK=1 を付けて実行。"
    return 0
  fi
  tmo_sec="$rem"
  [ "$tmo_sec" -gt 3 ] && tmo_sec=3
  (
    CDPATH='' cd -- "$eff_dir" || exit 1
    unset FORCE_COLOR CLICOLOR_FORCE CLICOLOR
    export GH_PROMPT_DISABLED=1
    set -- gh pr view --json number,state,closedAt,title,body,headRefName,closingIssuesReferences,comments,url
    [ -n "$explicit_repo" ] && set -- "$@" --repo "$explicit_repo"
    set -- "$@" -- "$target"
    if [ -n "${IC_TMO-}" ]; then "$IC_TMO" "$tmo_sec" "$@"
    elif [ -n "${IC_PERL-}" ]; then "$IC_PERL" -e 'alarm shift @ARGV; exec @ARGV' -- "$tmo_sec" "$@"
    else "$@"; fi
  ) >"$q/view.json" 2>"$q/view.err" || view_rc=$?

  if [ "$view_rc" -ne 0 ] || ! jq -e 'type == "object"' "$q/view.json" >/dev/null 2>&1; then
    IC_REOPEN_NOTES="${IC_REOPEN_NOTES:+${IC_REOPEN_NOTES}$'\n'}${label} の reopen 前確認は未確認です（gh pr view に失敗したため、最後の close コメントと同じ Issue の別の open PR を確認できませんでした）。黙らせる場合: コマンド直前へ FF_ISSUE_COLLISION_ACK=1 を付けて実行。"
    return 0
  fi

  meta="$(jq -r '
    def scrub($max):
      if type == "string" then
        gsub("\u001b\\[[0-9;?]*[@-~]|\u001b\\][^\u0007\u001b]*(\u0007|\u001b\\\\)"; "")
        | gsub("[\u0000-\u001f\u007f-\u009f]"; " ")
        | gsub("[ \t]+"; " ")
        | sub("^ "; "") | sub(" $"; "")
        | if ($max > 0 and length > $max) then .[0:$max] + "…" else . end
      else "" end;
    def iso_epoch:
      if type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\\.[0-9]+)?Z$") then
        (sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601)
      else null end;
    def fmt_comment($st; $c):
      [
        $st,
        (($c.author.login // "不明") | scrub(40)),
        (($c.createdAt // "") | scrub(32)),
        (($c.body // "") | scrub(160))
      ];
    def pick_comment:
      if (has("comments") | not) or (.comments | type != "array") then
        ["unverified", "", "", ""]
      else
        (.closedAt | iso_epoch) as $closed_ep
        | ([.comments[] | select(type == "object")
            | select(((.body // "") | scrub(0)) != "")]) as $nonempty
        | ([ $nonempty[] | select((.isMinimized // false) | not) ]) as $visible
        | (if ($visible | length) > 0 then $visible else $nonempty end) as $pool
        | if ($pool | length) == 0 then
            ["none", "", "", ""]
          elif $closed_ep != null then
            ([ $pool[] | select((.createdAt | iso_epoch) as $ce | $ce != null and $ce <= ($closed_ep + 5)) ]) as $at_close
            | if ($at_close | length) > 0 then
                fmt_comment("found"; $at_close[-1])
              elif any($pool[]; (.createdAt | iso_epoch) == null) then
                ["unverified", "", "", ""]
              else
                fmt_comment("none-after"; $pool[-1])
              end
          else
            fmt_comment("found"; $pool[-1])
          end
      end;
    (if (.number | type) == "number" then (.number | tostring) else "" end) as $num
    | (if (.url | type) == "string" and (.url | test("^https?://[^/\r\n\t]+/[^/\r\n\t]+/[^/\r\n\t]+/pull/[0-9]+")) then
         (.url | sub("^https?://[^/\r\n\t]+/"; "") | sub("/pull/[0-9]+.*$"; "") | ascii_downcase | scrub(0))
       else "" end) as $repo_l
    | pick_comment as $cm
    | [$num, $repo_l, $cm[0], $cm[1], $cm[2], $cm[3]] | join("\t")
  ' "$q/view.json" 2>/dev/null)" || meta=""
  meta="${meta%$'\r'}"
  if [ -z "$meta" ]; then
    IC_REOPEN_NOTES="${IC_REOPEN_NOTES:+${IC_REOPEN_NOTES}$'\n'}${label} の reopen 前確認は未確認です（PR 情報の解析に失敗しました）。黙らせる場合: コマンド直前へ FF_ISSUE_COLLISION_ACK=1 を付けて実行。"
    return 0
  fi

  local meta_rest=""
  pr_num="${meta%%$'\t'*}"; meta_rest="${meta#*$'\t'}"
  pr_repo_l="${meta_rest%%$'\t'*}"; meta_rest="${meta_rest#*$'\t'}"
  c_status="${meta_rest%%$'\t'*}"; meta_rest="${meta_rest#*$'\t'}"
  c_author="${meta_rest%%$'\t'*}"; meta_rest="${meta_rest#*$'\t'}"
  c_at="${meta_rest%%$'\t'*}"
  c_summary="${meta_rest#*$'\t'}"
  [ -n "$pr_num" ] && label="PR #${pr_num}"
  if [ -z "$pr_repo_l" ] && [ -n "$list_repo" ]; then
    pr_repo_l="$(ff_ic_reopen_repo_slug_lower "$list_repo")"
  fi

  refs_out="$(ff_ic_reopen_scan_refs "$q/view.json" single "$pr_repo_l")" || refs_rc=$?
  if [ "$refs_rc" -ne 0 ]; then
    others_status="unverified-parse"
  else
    while IFS=$'\t' read -r _ ref_tok; do
      [ -n "$ref_tok" ] || continue
      case "
${target_refs}" in
        *"
${ref_tok}
"*) continue ;;
      esac
      target_refs="${target_refs}${ref_tok}"$'\n'
      if [ -z "$issues_csv" ]; then issues_csv="$ref_tok"; else issues_csv="${issues_csv}, ${ref_tok}"; fi
    done <<EOF
$refs_out
EOF
  fi

  if [ "$others_status" = "unverified-parse" ]; then
    :
  elif [ -z "$target_refs" ]; then
    others_status="no-issues"
  else
    rem=$((7 - (SECONDS - ${IC_START_SEC:-$SECONDS})))
    if [ "$rem" -le 0 ]; then
      others_status="unverified-budget"
    else
      tmo_sec="$rem"
      [ "$tmo_sec" -gt 3 ] && tmo_sec=3
      (
        CDPATH='' cd -- "$eff_dir" || exit 1
        unset FORCE_COLOR CLICOLOR_FORCE CLICOLOR
        export GH_PROMPT_DISABLED=1
        set -- gh pr list --state open --limit 100 --json number,title,body,headRefName,closingIssuesReferences
        [ -n "$list_repo" ] && set -- "$@" --repo "$list_repo"
        if [ -n "${IC_TMO-}" ]; then "$IC_TMO" "$tmo_sec" "$@"
        elif [ -n "${IC_PERL-}" ]; then "$IC_PERL" -e 'alarm shift @ARGV; exec @ARGV' -- "$tmo_sec" "$@"
        else "$@"; fi
      ) >"$q/list.json" 2>"$q/list.err" || list_rc=$?

      if [ "$list_rc" -ne 0 ]; then
        others_status="unverified"
      else
        list_ok=1
        list_len="$(jq -ej '
          if type != "array" then error("not-array")
          elif all(.[];
            (type == "object")
            and ((.number | type) == "number" and (.number | floor) == .number and .number > 0)
            and ((.title == null) or ((.title | type) == "string"))
            and ((.body == null) or ((.body | type) == "string"))
            and ((.headRefName == null) or ((.headRefName | type) == "string"))
            and ((.closingIssuesReferences == null) or (
              ((.closingIssuesReferences | type) == "array")
              and all(.closingIssuesReferences[]; type == "object")
            ))
          ) then length
          else error("invalid-element") end
        ' "$q/list.json" 2>/dev/null)" || list_ok=0
        list_len="${list_len%$'\r'}"
        if [ "$list_ok" -ne 1 ]; then
          others_status="unverified-parse"
        else
          case "$list_len" in
            ''|*[!0-9]*) others_status="unverified-parse" ;;
            *)
              [ "$list_len" -ge 100 ] && truncated=1
              if [ "$list_len" -gt 0 ]; then
                printf '%s' "$target_refs" > "$q/targets.txt"
                if ! jq -r '
                  def scrub($max):
                    if type == "string" then
                      gsub("\u001b\\[[0-9;?]*[@-~]|\u001b\\][^\u0007\u001b]*(\u0007|\u001b\\\\)"; "")
                      | gsub("[\u0000-\u001f\u007f-\u009f]"; " ")
                      | gsub("[ \t]+"; " ")
                      | sub("^ "; "") | sub(" $"; "")
                      | if ($max > 0 and length > $max) then .[0:$max] + "…" else . end
                    else "" end;
                  .[] | "\(.number)\t\((.title // "") | scrub(80))"
                ' "$q/list.json" > "$q/titles.tsv" 2>/dev/null; then
                  others_status="unverified-parse"
                elif ! others_out="$(ff_ic_reopen_scan_refs "$q/list.json" array "$pr_repo_l")"; then
                  others_status="unverified-parse"
                elif ! printf '%s\n' "$others_out" | LC_ALL=C "${FF_LEX_AWK:-awk}" \
                  -v self="$pr_num" -v tfile="$q/targets.txt" -v mfile="$q/titles.tsv" '
                  BEGIN {
                    FS = "\t"
                    while ((getline l < tfile) > 0) { sub(/\r$/, "", l); if (l != "") { is_t[l] = 1; t_ord[++nt] = l } }
                    close(tfile)
                    while ((getline l < mfile) > 0) {
                      sub(/\r$/, "", l)
                      p = index(l, "\t")
                      if (p > 0) titles[substr(l, 1, p - 1)] = substr(l, p + 1)
                    }
                    close(mfile)
                  }
                  {
                    sub(/\r$/, "")
                    num = $1; tok = $2
                    if (num == "" || num == "0" || (self != "" && num == self)) next
                    if (!(tok in is_t)) next
                    if (!((num SUBSEP tok) in hit)) {
                      hit[num, tok] = 1
                      if (!(num in seen_pr)) { seen_pr[num] = 1; prs[++np] = num }
                    }
                  }
                  END {
                    for (i = 1; i <= np; i++) {
                      num = prs[i]
                      iss = ""
                      for (j = 1; j <= nt; j++) {
                        tok = t_ord[j]
                        if ((num SUBSEP tok) in hit) iss = (iss == "" ? tok : iss ", " tok)
                      }
                      if (iss != "") printf "%s\t%s\t%s\n", num, iss, titles[num]
                    }
                  }
                ' > "$q/matched.raw" 2>/dev/null; then
                  others_status="unverified-parse"
                elif ! matched_list="$(LC_ALL=C sort -t$'\t' -k1,1n "$q/matched.raw" 2>/dev/null)"; then
                  others_status="unverified-parse"
                fi
              fi ;;
          esac
        fi
      fi
    fi
  fi

  case "$c_status" in
    found)
      if [ -n "$c_at" ]; then
        comment_line="最後の close コメント（@${c_author:-不明} / ${c_at}）: ${c_summary}"
      else
        comment_line="最後の close コメント（@${c_author:-不明}）: ${c_summary}"
      fi ;;
    none-after)
      if [ -n "$c_at" ]; then
        comment_line="最後の close コメント: なし（close 後にコメントあり: @${c_author:-不明} / ${c_at}: ${c_summary}）"
      else
        comment_line="最後の close コメント: なし（close 後にコメントあり: @${c_author:-不明}: ${c_summary}）"
      fi ;;
    none)
      comment_line="最後の close コメント: なし" ;;
    *)
      comment_line="最後の close コメント: 未確認（comments を確認できませんでした）" ;;
  esac

  if [ "$others_status" = "no-issues" ]; then
    others_line="同じ Issue を参照する別の open PR: 照会対象なし（この PR から参照 Issue を検出できませんでした）"
  elif [ "$others_status" = "unverified" ]; then
    others_line="同じ Issue を参照する別の open PR: 未確認（gh pr list に失敗しました）"
  elif [ "$others_status" = "unverified-parse" ]; then
    others_line="同じ Issue を参照する別の open PR: 未確認（PR 情報の解析・照合に失敗しました）"
  elif [ "$others_status" = "unverified-budget" ]; then
    others_line="同じ Issue を参照する別の open PR: 未確認（時間予算超過のため照会できませんでした）"
  else
    local formatted="" mline="" entry=""
    while IFS= read -r mline; do
      [ -n "$mline" ] || continue
      m_num="${mline%%$'\t'*}"; m_rest="${mline#*$'\t'}"
      m_issues="${m_rest%%$'\t'*}"; m_title="${m_rest#*$'\t'}"
      if [ -n "$m_title" ]; then
        entry="#${m_num}（${m_issues}: ${m_title}）"
      else
        entry="#${m_num}（${m_issues}）"
      fi
      if [ -z "$formatted" ]; then formatted="$entry"; else formatted="${formatted}, ${entry}"; fi
    done <<EOF
$matched_list
EOF
    if [ -n "$formatted" ] && [ "$truncated" -eq 1 ]; then
      others_line="同じ Issue（${issues_csv}）を参照する別の open PR: ${formatted}（※上限 100 件到達のため残りは未確認）"
    elif [ -n "$formatted" ]; then
      others_line="同じ Issue（${issues_csv}）を参照する別の open PR: ${formatted}"
    elif [ "$truncated" -eq 1 ]; then
      others_line="同じ Issue（${issues_csv}）を参照する別の open PR: 未確認（open PR の取得が 100 件で打ち切られました）"
    else
      others_line="同じ Issue（${issues_csv}）を参照する別の open PR: なし"
    fi
  fi

  block="${label} を開き直す前の確認（止めません）:
  ${comment_line}
  ${others_line}
  黙らせる場合: コマンド直前へ FF_ISSUE_COLLISION_ACK=1 を付けて実行。"
  IC_REOPEN_NOTES="${IC_REOPEN_NOTES:+${IC_REOPEN_NOTES}$'\n'}${block}"
  return 0
}

ff_issue_collision_judge() {
  local cmd="$1" cwd="$2" code="" lex_rc=0 segs="" rest piece seg_rc=0 fn grp nums note="" n line
  local hit_targets="," hit_cnt=0 ref_seg ref_grp ref_num rest_ref rw_spec rw_tok tok_line rewritten="" rw_line pairs_body=""
  local rentry rdir rtarget rrepo
  IC_START_SEC="$SECONDS"
  IC_CWD="$cwd"
  IC_NUMS=""
  IC_PAIRS=""
  IC_REOPENS=""
  IC_REOPEN_NOTES=""
  IC_SEG_ORD=0
  IC_SEG_REFS=""
  IC_SEG_TOKS=""
  IC_SEG_PIECE=()
  IC_CUR_PIECE=""
  IC_SAW_PR=0
  IC_BODY_FAIL=0
  IC_BODY_WHY=""
  IC_NOTE_REPO=0
  IC_NOTE_HERE=0
  IC_SEG_DIR=""
  case "$cmd" in
    *switch*|*checkout*|*worktree*|*'pr create'*|*'pr new'*|*reopen*) ;;
    *) printf 'allow\n'; return 0 ;;
  esac
  for fn in ff_lex_code ff_lex_segments ff_lex_tokens ff_lex_bodies ff_cwd_init ff_cwd_track ff_cwd_expand ff_cwd_unquote; do
    if [ "$(type -t "$fn")" != function ]; then
      ff_ic_emit_skip '字句解析・作業ディレクトリ追跡の関数が無く、コマンドを読めません'
      return 0
    fi
  done
  code="$(ff_lex_code "$cmd")" || lex_rc=$?
  if [ "$lex_rc" -ne 0 ]; then
    ff_ic_emit_skip 'コマンドの字句解析を完了できません'
    return 0
  fi
  lex_rc=0
  case "$cmd" in
    *'<<'*) IC_BODIES="$(ff_lex_bodies "$cmd")" || lex_rc=$? ;;
    *) IC_BODIES="" ;;
  esac
  if [ "$lex_rc" -ne 0 ]; then
    ff_ic_emit_skip 'heredoc の終端を確定できません'
    return 0
  fi
  ff_cwd_init "$cwd" "$cmd"
  lex_rc=0
  segs="$(ff_lex_segments "$code")" || lex_rc=$?
  if [ "$lex_rc" -ne 0 ]; then
    ff_ic_emit_skip 'コマンドの区間の分割を完了できません'
    return 0
  fi
  rest="${segs}"$'\001'
  while [ -n "$rest" ]; do
    piece="${rest%%$'\001'*}"
    rest="${rest#*$'\001'}"
    [ -n "$piece" ] || continue
    piece="${piece:1}"
    case "$piece" in
      *[![:space:]]*) IC_SEG_ORD=$((IC_SEG_ORD + 1)) ;;
      *) continue ;;
    esac
    IC_SEG_PIECE[IC_SEG_ORD]="$piece"
    IC_CUR_PIECE="$piece"
    seg_rc=0
    case "$piece" in
      *switch*|*checkout*|*worktree*|*pr*) ff_ic_segment "$piece" || seg_rc=$? ;;
    esac
    [ "$seg_rc" -eq 0 ] && { ff_cwd_track "$piece" || seg_rc=$?; }
    if [ "$seg_rc" -ne 0 ]; then
      ff_ic_emit_skip '引用符の未終端などで、コマンドを読めません'
      return 0
    fi
  done
  if [ "$IC_BODY_FAIL" -eq 1 ] && [ -z "$IC_NUMS" ] && [ -z "$IC_REOPENS" ]; then
    ff_ic_emit_skip "PR が閉じる Issue。$(ff_ic_body_why)"
    return 0
  fi
  [ -n "$IC_NUMS" ] || [ -n "$IC_REOPENS" ] || { printf 'allow\n'; return 0; }
  IC_HITS=""
  IC_BR_HITS=""
  IC_PR_FAIL=0
  IC_BR_FAIL=0
  IC_TRUNC=0
  IC_SKIP_REPO=0
  IC_SKIP_SELF=0
  IC_QN=0
  IC_QTMP="$(mktemp -d "${TMPDIR:-/tmp}/ff-ic.XXXXXX" 2>/dev/null)" || {
    ff_ic_emit_skip '照会の作業領域を作れません'
    return 0
  }
  IC_TMO=""
  IC_PERL=""
  if command -v timeout >/dev/null 2>&1; then
    IC_TMO="timeout"
  elif command -v gtimeout >/dev/null 2>&1; then
    IC_TMO="gtimeout"
  elif command -v perl >/dev/null 2>&1; then
    IC_PERL="perl"
  fi
  # 照会する場所（組）ごとに 1 回ずつ照会する（単一組の最多ケースは awk を起動しない）
  if [ -n "$IC_NUMS" ]; then
    pairs_body="${IC_PAIRS%$'\n'}"
    case "$pairs_body" in
      *$'\n'*)
        while IFS= read -r grp; do
          [ -n "$grp" ] || continue
          nums="$(printf '%s' "$IC_PAIRS" | awk -F'\t' -v g="$grp" '$1 == g { print $2 }')"
          ff_ic_query_group "$grp" "$nums"
        done <<EOF
$(printf '%s' "$IC_PAIRS" | awk -F'\t' '!seen[$1]++ { print $1 }')
EOF
        ;;
      *)
        if [ -n "$pairs_body" ]; then
          grp="${pairs_body%%$'\t'*}"
          nums="${pairs_body#*$'\t'}"
          ff_ic_query_group "$grp" "$nums"
        fi ;;
    esac
  fi
  if [ -n "$IC_HITS" ]; then
    printf 'deny\n'
    # 衝突した番号だけを、照会した順に並べる
    while IFS= read -r n; do
      [ -n "$n" ] || continue
      case "$IC_HITS" in
        *"	${n}	"*) printf 'issue %s\n' "$n" ;;
      esac
    done <<EOF
$IC_NUMS
EOF
    case "$IC_HITS" in
      *'pr '*) printf '%s' "$IC_HITS" | awk -F'\t' '$1 ~ /^pr / && !seen[$1]++ { print $1 }' ;;
    esac
    ff_ic_emit_branches
    # 衝突を発生させた区間番号だけを集め、全非空区間の並びを仕様ファイルへ書いて書き換え案を組む
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      ref_seg="${line%%$'\t'*}"
      rest_ref="${line#*$'\t'}"
      ref_grp="${rest_ref%%$'\t'*}"
      ref_num="${rest_ref#*$'\t'}"
      case "$IC_HITS" in
        *"	${ref_num}	${ref_grp}
"*)
          case "$hit_targets" in
            *",${ref_seg},"*) ;;
            *)
              hit_targets="${hit_targets}${ref_seg},"
              hit_cnt=$((hit_cnt + 1)) ;;
          esac ;;
      esac
    done <<EOF
$IC_SEG_REFS
EOF
    rw_spec="$IC_QTMP/rw.spec"
    : > "$rw_spec"
    if [ "$hit_cnt" -gt 0 ]; then
      ref_seg=1
      while [ "$ref_seg" -le "$IC_SEG_ORD" ]; do
        rw_tok=""
        ff_ic_norm_ws "${IC_SEG_PIECE[ref_seg]-}"
        case "$hit_targets" in
          *",${ref_seg},"*)
            while IFS= read -r tok_line; do
              case "$tok_line" in
                "${ref_seg}	"*) rw_tok="${tok_line#"${ref_seg}	"}"; break ;;
              esac
            done <<EOF
$IC_SEG_TOKS
EOF
            printf '%s\t1\t%s\t%s\n' "$ref_seg" "$rw_tok" "$_IC_NORM" >> "$rw_spec" ;;
          *)
            printf '%s\t0\t\t%s\n' "$ref_seg" "$_IC_NORM" >> "$rw_spec" ;;
        esac
        ref_seg=$((ref_seg + 1))
      done
    fi
    if [ "$hit_cnt" -gt 0 ] && rewritten="$(ff_ic_rewrite_cmd "$cmd" "$rw_spec")" && [ -n "$rewritten" ]; then
      while IFS= read -r rw_line; do
        printf 'rewrite %s\n' "$rw_line"
      done <<EOF
$rewritten
EOF
    fi
    [ "$IC_PR_FAIL" -eq 1 ] && printf 'side pr-query-failed\n'
    [ "$IC_BR_FAIL" -eq 1 ] && printf 'side branch-query-failed\n'
    rm -rf "$IC_QTMP"
    return 0
  fi
  if [ -n "$IC_REOPENS" ]; then
    while IFS= read -r rentry; do
      [ -n "$rentry" ] || continue
      rdir="${rentry%%$'\037'*}"
      rest="${rentry#*$'\037'}"
      rtarget="${rest%%$'\037'*}"
      rrepo="${rest#*$'\037'}"
      ff_ic_query_reopen "$rdir" "$rtarget" "$rrepo"
    done <<EOF
$IC_REOPENS
EOF
  fi
  rm -rf "$IC_QTMP"
  if [ "$IC_PR_FAIL" -eq 1 ] || [ "$IC_BR_FAIL" -eq 1 ] || [ "$IC_TRUNC" -eq 1 ] || [ "$IC_BODY_FAIL" -eq 1 ] \
    || [ "$IC_SKIP_REPO" -eq 1 ] || [ "$IC_SKIP_SELF" -eq 1 ]; then
    note="同じ Issue の照会を完了できませんでした（未確認）"
    [ "$IC_BR_FAIL" -eq 1 ] && note="${note}（git ls-remote）"
    [ "$IC_PR_FAIL" -eq 1 ] && note="${note}（gh pr list）"
    [ "$IC_TRUNC" -eq 1 ] && note="${note}（open PR の取得が 50 件で打ち切られ、閉じる PR を確認できません）"
    [ "$IC_BODY_FAIL" -eq 1 ] && note="${note}（本文の一部を読めません: $(ff_ic_body_why)）"
    [ "$IC_SKIP_REPO" -eq 1 ] && note="${note}（--repo で別のリポジトリを指すため、リモートブランチは照会していません）"
    [ "$IC_SKIP_SELF" -eq 1 ] && note="${note}（自分のブランチを確定できないため、リモートブランチは照会していません）"
    note="${note}
$(ff_ic_note_tail)"
  fi
  if [ -n "$IC_REOPEN_NOTES" ]; then
    if [ -n "$note" ]; then
      note="${note}
${IC_REOPEN_NOTES}"
    else
      note="$IC_REOPEN_NOTES"
    fi
  fi
  if [ -n "$note" ]; then
    printf 'note\n%s\n' "$note"
    return 0
  fi
  printf 'allow\n'
  return 0
}
