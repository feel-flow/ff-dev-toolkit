#!/usr/bin/env bash
# PreToolUse / Bash: prevent known credential-file, env-file, and secret-prefix search display before execution.
# Candidate-only fail-closed scanner, optional hook lifecycle matches siblings.
# stdin is drained before any early return (ACE-1331-1).
input=""
IFS= read -r -d '' input || true
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks
asdd_rc=$?
[ "$asdd_rc" -eq 3 ] && exit 0
# 宣言の判定は共通関数 scripts/lib/l4-declarations.sh（ADR-087）。読めないときは止めない側に倒す。
# shellcheck source=../scripts/lib/l4-declarations.sh
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'credential-output'; then exit 0; fi

# Character classes avoid raw secret-prefix literals matching public-sync checks.
candidate_name() {
  case "$1" in
    *[nN][pP][mM][rR][cC]*|*[nN][eE][tT][rR][cC]*|*[pP][yY][pP][iI][rR][cC]*|*[cC][rR][eE][dD][eE][nN][tT][iI][aA][lL][sS]*|*[cC][oO][nN][fF][iI][gG].[jJ][sS][oO][nN]*|*[hH][oO][sS][tT][sS].[yY][mM][lL]*|*[pP][nN][pP][mM]*) return 0 ;;
    [.][eE][nN][vV]*|*[![:alnum:]_][.][eE][nN][vV]*|*[.][dD][eE][vV][.][vV][aA][rR][sS]*) return 0 ;;
    *[fF][.][eE][nN][vV]*)
      local re='(^|[^A-Za-z0-9_])-[A-Za-z0-9.]*[fF]\.[eE][nN][vV]'
      [[ "$1" =~ $re ]] && return 0
      ;;
  esac
  case "$1" in
    *[sS][kK]-[pP][rR][oO][jJ]-*|*[sS][kK]-[aA][nN][tT]-*|*[sS][kK]-[sS][vV][cC][aA][cC][cC][tT]-*|*[sS][kK]-[aA][dD][mM][iI][nN]-*|*[sS][kK]-[oO][rR]-[vV]1-*) return 0 ;;
    *[sS][kK]_[lL][iI][vV][eE]_*|*[sS][kK]_[tT][eE][sS][tT]_*|*[rR][kK]_[lL][iI][vV][eE]_*|*[rR][kK]_[tT][eE][sS][tT]_*|*[wW][hH][sS][eE][cC]_*) return 0 ;;
    *[gG][hH][pPoOuUsSrR]_*|*[gG][iI][tT][hH][uU][bB]_[pP][aA][tT]_*|*AKIA*|*AIza*|*[xX][oO][xX][bBpPaArR]-*|*[xX][aA][pP][pP]-*) return 0 ;;
    *[sS][bB][pP]_*|*[sS][bB]_[sS][eE][cC][rR][eE][tT]_*|*[gG][lL][pP][aA][tT]-*|*[lL][iI][nN]_[aA][pP][iI]_*|*[pP][pP][lL][xX]-*|*[gG][sS][kK]_*) return 0 ;;
    *[sS][nN][tT][rR][yY][sSuU]_*|*[dD][oO][pPoO]_[vV]1_*|*[sS][hH][pP][aA][tT]_*|*[sS][hH][pP][cC][aA]_*|*[sS][hH][pP][pP][aA]_*) return 0 ;;
    *[sS][kK]-\(*[pP][rR][oO][jJ]*|*[sS][kK]-\(*[aA][nN][tT]*|*[sS][kK]-\(*[sS][vV][cC][aA][cC][cC][tT]*|*[sS][kK]-\(*[aA][dD][mM][iI][nN]*|*[sS][kK]-\(*[oO][rR]-[vV]1*|*[sS][kK]-\(*[lL][iI][vV][eE]*|*[sS][kK]-\(*[tT][eE][sS][tT]*) return 0 ;;
    *[rR][kK]-\(*[lL][iI][vV][eE]*|*[rR][kK]-\(*[tT][eE][sS][tT]*|*[sS][kK]_\(*[lL][iI][vV][eE]*|*[sS][kK]_\(*[tT][eE][sS][tT]*|*[rR][kK]_\(*[lL][iI][vV][eE]*|*[rR][kK]_\(*[tT][eE][sS][tT]*) return 0 ;;
    *\([sS][kK]\|[rR][kK]\)_*|*\([rR][kK]\|[sS][kK]\)_*|*[gG][hH]\[*\]_*) return 0 ;;
  esac
  return 1
}
# ${s//x/} は使わない。bash 3.2 は一致のたびに残りの全体を調べ直すので、所要が長さの 3 乗で伸び、64 KB の
# HTML を書くコマンドで 40 秒を超えて、集約入口に検査の途中で打ち切られる（Issue `#3315`）。区切り文字での
# 分割と結合は長さに比例し、外部コマンドも要らず、結果は同じ（空の区間も残り、消えるのは区切り文字だけ）。
drop_chars() { # <文字列> <消す文字の並び（空白・タブ・改行は不可）> → _ff_dropped
  local IFS="$2"
  set -f
  # shellcheck disable=SC2086 # 分割が目的。glob は set -f で止めてある
  set -- $1
  set +f
  IFS=''
  _ff_dropped="$*"
}
candidate() {
  candidate_name "$1" && return 0
  drop_chars "$1" "\"'\\"
  candidate_name "$_ff_dropped"
}
candidate "$input" || exit 0
command -v jq >/dev/null 2>&1 || exit 0
CRED_GUIDANCE='認証設定の本文を表示せず、npm config get registry のような非秘密キーだけを個別に照会してください。
grep -v による除外やキー名抽出は免除になりません。'
ENV_GUIDANCE='環境ファイルの本文を表示せず、値を出さない形（grep -l / grep -c / grep -q による有無・件数確認、またはキー名と値の長さだけを出力するスクリプト）へ書き換えてください。
grep -v による除外は免除になりません。'
SEARCH_GUIDANCE='一致行を表示せず、値を出さない形（git grep -l / grep -l / grep -c / grep -q などファイル名・件数・有無だけを返す形）へ書き換えてください。
後段の grep -v による除外では値が出力されるため免除になりません。'
deny() {
  local head="$1" guidance="${2:-$CRED_GUIDANCE}" reason out
  reason="認証設定の表示ガード: ${head} この Bash 呼び出しは未実行です。
${guidance}
誤検知の場合だけ、コマンド先頭に FF_CREDENTIAL_OUTPUT_ACK=1 を付けられます。
ガード全体の無効化: FF_DEV_TOOLKIT_SKIP=credential-output。"
  out="$(jq -nc --arg r "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}' 2>/dev/null)" || {
    printf '%s\n' "$reason" >&2
    exit 2
  }
  [ -n "$out" ] || { printf '%s\n' "$reason" >&2; exit 2; }
  printf '%s\n' "$out"
  exit 0
}
rc=0
cmd="$(printf '%s' "$input" | jq -r 'select(type == "object" and .tool_name == "Bash") | .tool_input.command | select(type == "string")' 2>/dev/null)" || rc=$?
drop_chars "$cmd" $'\r'
cmd="$_ff_dropped"
[ "$rc" -eq 5 ] && exit 0
[ "$rc" -eq 0 ] || deny '判定不能（入力の解析失敗）。toolkit を復旧してください。'
[ -n "$cmd" ] || exit 0
candidate "$cmd" || exit 0
ack="$cmd"
while :; do
  case "$ack" in ' '*|$'\t'*|$'\n'*) ack="${ack#?}" ;; *) break ;; esac
done
case "$ack" in FF_CREDENTIAL_OUTPUT_ACK=1[[:space:]]*) exit 0 ;; esac
[ "$asdd_rc" -eq 0 ] || deny '判定不能（ASDD 設定）。toolkit を復旧してください。'
scanner="${BASH_SOURCE[0]%/*}/../tests/lib/credential-output-scan.awk"
[ -f "$scanner" ] && [ -r "$scanner" ] || deny '判定不能（scanner 不在）。toolkit を復旧してください。'
# Shell punctuation and the protected basenames are ASCII. Byte-oriented awk
# preserves opaque UTF-8 path bytes and avoids BSD awk multibyte substring errors.
result="$(printf '%s\n' "$cmd" | LC_ALL=C awk -f "$scanner" 2>/dev/null)" || deny '判定不能（scanner 失敗）。toolkit を復旧してください。'
case "$result" in
  clear) exit 0 ;;
  blocked) deny '既知の認証設定を表示コマンドの入力に指定しています。' "$CRED_GUIDANCE" ;;
  blocked-env) deny '環境ファイル（.env / .dev.vars 系）の本文を表示する入力に指定しています。' "$ENV_GUIDANCE" ;;
  blocked-secret-search) deny '鍵の接頭辞を検索語に含み、一致行を表示する検索を指定しています。' "$SEARCH_GUIDANCE" ;;
  *) deny '判定不能（走査未完了）。単純な非秘密キーの個別照会に書き換えてください。' ;;
esac
