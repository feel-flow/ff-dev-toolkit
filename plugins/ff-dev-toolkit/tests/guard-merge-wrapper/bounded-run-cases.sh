# shellcheck shell=bash
# 時間の上限つきの起動 scripts/lib/bounded-run.sh の検査（Issue `#3408`）。verify.sh から source して使う
# （tmp・ROOT・ok・bad を使う）。フックを通した時間切れは、verify.sh の stall_case・
# collision-stall-cases.sh と、closing-keyword-guard の検査が見る。
#
#   1 上限内に終わる回: 標準入出力・引数・環境変数・終了コードがそのまま
#   2 上限を過ぎた回: rc 142 で上限 + 1 秒ほどで戻り、SIGALRM / SIGTERM を無視するコマンドもその子も残らない
#     （コマンドだけが SIGTERM で終わり、子が標準出力を握ったまま残る形でも同じ）
#   3 上限より前に終わったコマンドを時間切れと数えない（自分で SIGKILL を受けた回・rc 124）。コマンドが子を残して
#     終わった回も、子を待たずに戻る。待つ側が TERM で止められた回も、コマンドを残さない
#   4 perl が無く GNU 版の timeout だけがある環境でも、1 と 2 が同じになる。GNU 版でない timeout（uutils など）は
#     プロセスグループを止めないので選ばず、GNU 版が別の名前（gnutimeout / gtimeout）で在ればそちらを使う
#   5 上限を掛ける手段が 1 つも無い環境と、この部品が無い配置では、フックが gh / git の照会を起動せず、
#     確かめていないことを通知する（通知を出さない契約の 2 本は、照会を起動しないことだけを見る）
#   6 続けて起動する形（ff_bounded_within）は、1 回の上限を全体の残りで切り詰め、残りが無ければ起動しない

br="$tmp/bounded-run"
mkdir -p "$br/bin" "$br/cwd"
BR_LIB="$ROOT/scripts/lib/bounded-run.sh"
ff_stall_write "$br/stall" || bad "bounded-run: 止まりにくい代役を作れない"

br_check() { # <ラベル> <期待> <実際>
  if [ "$2" = "$3" ]; then ok "bounded-run: $1"; else bad "bounded-run: $1（期待 [$2]・実際 [$3]）"; fi
}
br_run() { # <PATH> <bash の本文> [<引数> …] — 部品を読んだ新しい bash で本文を動かす
  local path="$1" body="$2"
  shift 2
  PATH="$path" /bin/bash -c '. "$0" || exit 99
'"$body" "$BR_LIB" "$@"
}
br_common() { # <経路の名前> <PATH>
  local out rc=0 started gone=0 how
  export STALL_PIDS="$br/pids.$1"
  # shellcheck disable=SC2016 # 新しい bash が展開する
  out="$(printf 'in' | BR_ENV=e br_run "$2" 'ff_run_bounded 5 bash -c "$1" x "a b" "*"' \
    'cat; printf "|%s|%s|%s" "$1" "$2" "$BR_ENV"; echo err >&2; exit 3' 2>"$br/err")" || rc=$?
  br_check "$1: 標準入力・引数・環境変数・標準出力がそのまま" 'in|a b|*|e' "$out"
  br_check "$1: 標準エラーと終了コードがそのまま" 'err:3' "$(cat "$br/err"):$rc"
  # shellcheck disable=SC2016 # 新しい bash が展開する
  br_check "$1: 呼び出し側が export した変数は、名前によらず値が変わらない" 123456 "$(rc=1 tool=2 limit=3 ended=4 name=5 left=6 \
    br_run "$2" 'ff_bounded_within "$SECONDS" 9 5 bash -c "$1"' 'echo "$rc$tool$limit$ended$name$left"')"
  rc=0; br_run "$2" 'ff_run_bounded 5 true' || rc=$?; br_check "$1: 成功は rc 0" 0 "$rc"
  rc=0; br_run "$2" 'ff_run_bounded 5 ff-no-such-command' 2>/dev/null || rc=$?; br_check "$1: 無いコマンドは rc 127" 127 "$rc"
  # shellcheck disable=SC2016 # 新しい bash が展開する
  for rc in 124 137; do
    out="$(br_run "$2" 'rc=0; ff_run_bounded 5 bash -c "$1" || rc=$?; echo "$rc"' \
      "$([ "$rc" = 124 ] && echo 'exit 124' || echo 'kill -KILL $$')" 2>/dev/null)" || true
    br_check "$1: 上限より前に rc $rc で終わった回は時間切れと数えない" "$rc" "$out"
  done
  started=$SECONDS
  # shellcheck disable=SC2016 # 新しい bash が展開する
  out="$(br_run "$2" 'rc=0; ff_run_bounded 9 bash -c "sleep 8 >/dev/null 2>&1 & exit 3" || rc=$?; echo "$rc"')" || true
  started=$((SECONDS - started))
  if [ "$out:$((started <= 4))" = 3:1 ]; then ok "bounded-run: $1: 子を残して終わったコマンドの子を待たない"; else bad "bounded-run: $1: 子を残して終わったコマンド: rc ${out}・${started} 秒"; fi
  # 上限は 2 秒: 混んだ機械で、代役が PID を書く前に打ち切らないため。SECONDS は進まないようにしておく
  # （時刻の補正で差が上限に届かない回がある WSL2 の代わり。経過時間の差で時間切れを見分ける実装を赤にする）
  for how in 無視 term; do
    started=$SECONDS gone=0
    : > "$STALL_PIDS"
    # shellcheck disable=SC2016 # 新しい bash が展開する
    out="$(br_run "$2" 'unset SECONDS; rc=0; v="$(ff_run_bounded 2 "$1" 9 "$2")" || rc=$?; echo "rc=$rc"' "$br/stall" "$how" 2>/dev/null)" || true
    br_check "$1: 上限を過ぎた回は rc 142（SIGTERM: ${how}）" 'rc=142' "$out"
    started=$((SECONDS - started))
    if [ "$started" -le 5 ]; then ok "bounded-run: $1: 上限を過ぎてもすぐ戻る（SIGTERM: ${how}）"; else bad "bounded-run: $1: 戻るまで ${started} 秒（SIGTERM: ${how}）"; fi
    ff_stall_gone "$STALL_PIDS" || gone=$?
    br_check "$1: 上限を過ぎたコマンドもその子も残らない（SIGTERM: ${how}）" 0 "$gone"
  done
}

if ! command -v perl >/dev/null 2>&1; then
  bad "bounded-run: perl が無いため、既定の経路を確かめられない"
else
  br_common perl "$PATH"
  # 待つ側（perl）だけへ TERM を送る。代役の親の PID が perl
  export STALL_PIDS="$br/pids.term"
  # shellcheck disable=SC2016 # 新しい bash が展開する
  br_run "$PATH" 'rc=0; ff_run_bounded 9 "$1" 9 || rc=$?; echo "$rc" > "$2"' "$br/stall" "$br/term.rc" </dev/null &
  br_bg=$!
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
    [ -s "$STALL_PIDS" ] && break
    sleep 0.1
  done
  br_pid=""; read -r br_pid < "$STALL_PIDS" || true
  br_parent="$(ps -o ppid= -p "${br_pid:-0}" 2>/dev/null | tr -d ' ')" || br_parent=""
  if [ -n "$br_parent" ] && [ "$br_parent" -gt 1 ]; then kill -TERM "$br_parent"; else bad "bounded-run: perl: 待つ側の PID を読めない"; fi
  wait "$br_bg" || true
  br_check "perl: 待つ側が TERM で止められた回は rc 143" 143 "$(cat "$br/term.rc" 2>/dev/null)"
  gone=0; ff_stall_gone "$STALL_PIDS" || gone=$?
  br_check "perl: 待つ側が TERM で止められてもコマンドもその子も残らない" 0 "$gone"
fi

br_no_perl="" br_gnu=""
for br_name in gnutimeout timeout gtimeout; do
  case "$("$br_name" --version 2>/dev/null)" in *'GNU coreutils'*) br_gnu="$(command -v "$br_name")"; break ;; esac
done
if [ -z "$br_gnu" ]; then
  echo '  ○ skip: bounded-run（GNU 版の timeout が無いため、perl が無い環境の時間切れ境界は未検証）'
elif br_no_perl="$(ff_path_without "$br/no-perl" perl)"; then
  br_common timeout "$br_no_perl"
  mkdir -p "$br/broken-perl"; printf '%s\n' '#!/bin/sh' 'exit 126' > "$br/broken-perl/perl"; chmod +x "$br/broken-perl/perl"
  # shellcheck disable=SC2016 # 新しい bash が展開する
  br_check "perl が在っても起動できない環境では、GNU 版の timeout で起動する" 'started:0' \
    "$(br_run "$br/broken-perl:$PATH" 'rc=0; ff_run_bounded 5 printf started || rc=$?; echo ":$rc"')"
else
  bad "bounded-run: perl を外した PATH を作れない"
fi

# GNU 版でない timeout の代役（uutils 0.10.0 で実測した形: 版の表示に GNU が無く、上限を過ぎると直接の子だけを
# 止めて rc 124 で終わる）。起動されたら記録を残す
if br_other="$(ff_path_without "$br/other-timeout" perl timeout gtimeout gnutimeout)"; then
  # shellcheck disable=SC2016 # 代役の中で展開する
  printf '%s\n' '#!/bin/bash' '[ "$1" != --version ] || { echo "timeout (uutils coreutils) 0.10.0"; exit 0; }' \
    'echo used >> "$BR_OTHER_USED"' 'shift 2; limit="$1"; shift' '"$@" & pid=$!' \
    '( sleep "$limit"; kill -KILL "$pid" 2>/dev/null ) >/dev/null 2>&1 & wait "$pid"; rc=$?' \
    '[ "$rc" -ne 137 ] || rc=124; exit "$rc"' > "$br_other/timeout"
  chmod +x "$br_other/timeout"
  # 代役が起動できないと、下の試験は GNU 版かを見ない実装でも緑になる
  case "$(PATH="$br_other" timeout --version 2>/dev/null)" in uutils* | *'(uutils'*) ;; *) bad "bounded-run: GNU 版でない timeout の代役が動かない" ;; esac
  export BR_OTHER_USED="$br/other.used"
  : > "$BR_OTHER_USED"
  # shellcheck disable=SC2016 # 新しい bash が展開する
  br_check 'GNU 版でない timeout しか無い回は、コマンドを起動せずに rc 127' 'rc=127' \
    "$(br_run "$br_other" 'rc=0; ff_run_bounded 2 echo started || rc=$?; echo "rc=$rc"' 2>/dev/null)"
  if [ -n "$br_gnu" ]; then
    for br_name in gnutimeout gtimeout; do
      ln -s "$br_gnu" "$br_other/$br_name"
      # shellcheck disable=SC2016 # 新しい bash が展開する
      br_check "GNU 版でない timeout があっても、GNU 版の ${br_name} で止める" 'rc=142' \
        "$(br_run "$br_other" 'rc=0; ff_run_bounded 1 sleep 5 || rc=$?; echo "rc=$rc"' 2>/dev/null)"
      rm -f "$br_other/$br_name"
    done
  fi
  br_check 'GNU 版でない timeout は一度も使わない' '' "$(cat "$BR_OTHER_USED")"
else
  bad "bounded-run: timeout を外した PATH を作れない"
fi

# 5: gh / git の代役は、起動されたことだけを記録する
for br_name in gh git; do
  printf '%s\n' '#!/bin/sh' "case \"$br_name \$*\" in *ls-remote* | 'gh '*) printf '%s\\n' \"$br_name \$*\" >> \"\$BR_CALLS\" ;; esac" 'exit 1' > "$br/bin/$br_name"
done
chmod +x "$br/bin/gh" "$br/bin/git"
export BR_CALLS="$br/calls"
br_hash='#'
br_event() { # <フック> — そのフックが登録されているイベント
  case "$1" in warn-missing-ff-effort.sh) echo PostToolUse ;; *) echo PreToolUse ;; esac
}
br_hook() { # <配置の名前> <プラグイン root> <PATH> <フック> <コマンド> <通知の文言。空なら通知を出さない契約>
  local out rc=0
  : > "$BR_CALLS"
  out="$(jq -nc --arg c "$5" --arg d "$br/cwd" --arg e "$(br_event "$4")" '{tool_name:"Bash",hook_event_name:$e,tool_input:{command:$c},cwd:$d}' \
    | PATH="$br/bin:$3" FF_DEV_TOOLKIT_STATE_DIR="$br/state" bash "$2/hooks/$4" 2>/dev/null)" || rc=$?
  [ -n "$out" ] || out='{}'
  br_check "$1: $4 は止めずに通す" '0:none' "$rc:$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // "none"' 2>/dev/null)"
  case "$6:$(printf '%s' "$out" | jq -r '.systemMessage // ""' 2>/dev/null)" in
    :) ok "bounded-run: $1: $4 は通知を出さない" ;;
    :*) bad "bounded-run: $1: $4 が通知を出した（out=[$out]）" ;;
    *:*"$6"*) ok "bounded-run: $1: $4 は確かめていないことを通知する" ;;
    *) bad "bounded-run: $1: $4 の通知に「$6」が無い（out=[$out]）" ;;
  esac
  br_check "$1: $4 は gh も git ls-remote も起動しない" '' "$(cat "$BR_CALLS")"
}
br_hooks() { # <配置の名前> <プラグイン root> <PATH> <merge-closing の文言> <merge-wrapper の文言> <issue-collision の文言> <effort-actual と issue-labels の文言> <issue-assign の文言>
  br_hook "$1" "$2" "$3" guard-merge-closing-keyword.sh 'gh pr merge 7 --squash' "$4"
  br_hook "$1" "$2" "$3" guard-merge-wrapper.sh 'gh pr merge --repo acme/guarded 7 --squash' "$5"
  br_hook "$1" "$2" "$3" guard-issue-collision.sh "git switch -c 'feature/${br_hash}9-new'" "$6"
  br_hook "$1" "$2" "$3" guard-effort-actual.sh 'gh pr merge 7 --squash' "$7"
  br_hook "$1" "$2" "$3" guard-issue-labels.sh 'gh issue create --title x --body y' "$7"
  br_hook "$1" "$2" "$3" guard-issue-assign.sh "git switch -c 'feature/${br_hash}9-new'" "$8"
  br_hook "$1" "$2" "$3" record-effort-wallclock.sh 'gh pr merge 7 --squash' ''
  br_hook "$1" "$2" "$3" warn-missing-ff-effort.sh "git switch -c 'feature/${br_hash}9-new'" ''
}
# 陽性の対照: 手段がある配置では、どのフックも代役の起動が記録される（記録が効いていないのに「起動しない」を通さない）
br_starts() { # <配置の名前> <PATH>
  local hook cmd want
  while IFS='|' read -r hook want cmd; do
    : > "$BR_CALLS"
    jq -nc --arg d "$br/cwd" --arg c "$cmd" --arg e "$(br_event "$hook")" '{tool_name:"Bash",hook_event_name:$e,tool_input:{command:$c},cwd:$d}' \
      | PATH="$br/bin:$2" FF_DEV_TOOLKIT_STATE_DIR="$br/state" bash "$ROOT/hooks/$hook" >/dev/null 2>&1 || true
    if grep -q "^$want" "$BR_CALLS"; then ok "bounded-run: $1: $hook は照会を起動する（${want}）"
    else bad "bounded-run: $1: $hook の照会の起動が記録されない（$(tr '\n' ';' < "$BR_CALLS")）"; fi
  done <<EOF
guard-merge-closing-keyword.sh|gh pr view|gh pr merge 7 --squash
guard-merge-wrapper.sh|gh api|gh pr merge --repo acme/guarded 7 --squash
guard-issue-collision.sh|gh pr list|git switch -c 'feature/${br_hash}9-new'
guard-issue-collision.sh|git .*ls-remote|git switch -c 'feature/${br_hash}9-new'
guard-effort-actual.sh|gh pr view|gh pr merge 7 --squash
guard-issue-labels.sh|gh label list|gh issue create --title x --body y
guard-issue-assign.sh|gh issue view|git switch -c 'feature/${br_hash}9-new'
record-effort-wallclock.sh|gh pr view|gh pr merge 7 --squash
warn-missing-ff-effort.sh|gh issue view|git switch -c 'feature/${br_hash}9-new'
EOF
}
br_starts 対照 "$PATH"
[ -z "$br_no_perl" ] || br_starts 'perl なし・timeout あり' "$br_no_perl"

if br_path="$(ff_path_without "$br/no-bounder" perl timeout gtimeout gnutimeout)"; then
  br_hooks 手段なし "$ROOT" "$br_path" '時間の上限を掛ける手段' '時間の上限を掛ける手段' '未確認' '時間の上限を掛ける手段' '担当者照会を完了できない'
else
  bad "bounded-run: 上限を掛ける手段を外した PATH を作れない"
fi
mkdir -p "$br/plugin/tests" "$br/plugin/scripts"
cp -R "$ROOT/hooks" "$br/plugin/hooks"
cp -R "$ROOT/tests/lib" "$br/plugin/tests/lib"
cp -R "$ROOT/scripts/lib" "$br/plugin/scripts/lib"
ln -s "$ROOT/skills" "$ROOT/docs-template" "$br/plugin/"
rm -f "$br/plugin/scripts/lib/bounded-run.sh"
br_hooks 部品なし "$br/plugin" "$PATH" '判定helperを読めないため' '判定ヘルパを読めないため' '判定ヘルパを読めないため' '時間の上限を掛ける部品' '判定ヘルパを読めないため'

# 6: 起動されたかどうかと、切り詰めた秒を、ff_run_bounded を記録だけの関数に替えて見る
br_within() { # <経過した秒> <全体の秒> <1 回の秒>
  # shellcheck disable=SC2016 # 新しい bash が展開する
  br_run "$PATH" 'ff_run_bounded() { echo "run $*"; return 3; }; SECONDS=$1; rc=0; ff_bounded_within 0 "$2" "$3" cmd "a b" || rc=$?; echo "rc=$rc"' "$@" | tr '\n' ' '
}
br_check "全体の残りがある回は 1 回の上限のまま起動し、rc をそのまま返す" 'run 4 cmd a b rc=3 ' "$(br_within 0 8 4)"
br_check "全体の残りが 1 回の上限より短い回は、残りで切り詰める" 'run 2 cmd a b rc=3 ' "$(br_within 5 8 4)"
br_check "全体の残りが無い回は、起動せずに rc 142" 'rc=142 ' "$(br_within 7 8 4)"
unset BR_CALLS STALL_PIDS
