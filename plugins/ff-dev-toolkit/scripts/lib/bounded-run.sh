# shellcheck shell=bash
# 外部コマンドを時間の上限つきで起動する共有ヘルパ（Issue `#3408`）。source しても何も起動しない。
#
# ff_run_bounded <秒> <コマンド> [<引数>…]
#   コマンドを起動し、終わるまで待つ。標準入出力と環境変数はそのまま渡す。秒は 1 以上の整数（0 は上限なしになる）。
#   上限を過ぎたら、コマンドとその子孫（同じプロセスグループ）を SIGKILL で止め、rc 142 を返す。
#   上限内に終わった回は、コマンドの rc をそのまま返す（シグナルで終わった回は 128 + 番号）。
#   上限を掛ける手段（perl / GNU 版の timeout）が 1 つも無ければ、起動せずに rc 127 を返す。
#
# ff_bounded_within <開始時の SECONDS> <全体の秒> <1 回の秒> <コマンド> [<引数>…]
#   続けて何回も起動する呼び出し側のための形。1 回の上限を全体の残りで切り詰めて ff_run_bounded を呼ぶ。残りが
#   無ければ、起動せずに時間切れと同じ rc 142 を返す。SECONDS は秒の端数を捨てるので、1 秒を引いて全体の秒を守る。
#
# 上限は `perl -e 'alarm N; exec @ARGV'` の形で掛けない。その形で SIGALRM を受けるのはコマンド自身で、Go 製の
# gh は SIGALRM では終了しない（実測: 上限 1 秒で 7 秒たっても終わらなかった）。ここでは perl が親として残り、
# 自分の alarm で子を止める。perl を timeout より先に選ぶのは、macOS・Linux・Git Bash で同じ道を通すため。
#
# timeout には最初から SIGKILL を送らせる（-s KILL。timeout 自身も同じグループにいるので一緒に終わり、rc は 137）。
# 既定の SIGTERM と -k の組み合わせでは、コマンドが SIGTERM で終わった時点で timeout も終わり、SIGTERM を無視する
# 子が残る（実測: 子が標準出力を握ったままになり、上限 1 秒の `$(…)` が 6 秒戻らなかった）。
# timeout は GNU 版だけを使う（Ubuntu は gnutimeout、macOS の Homebrew は gtimeout の名前でも置く）。プロセスグループ
# ごと止めるのは GNU 版だけで、uutils coreutils（Ubuntu 26.04 の既定の timeout）は、-s KILL では直接の子だけを止めて
# rc 124 を返す（0.10.0 で実測: 孫が標準出力を握り、上限 1 秒の `$(…)` が 6 秒戻らなかった。Issue `#3438`）。
# rc 137 は、上限より前にコマンドが SIGKILL で終わった回にも出る。経過時間の差（SECONDS）は時刻の補正で上限に
# 届かないことがあるので使わず、コマンドが自分で終わった回だけ rc を fd 3 へ書かせて見分ける。

ff_run_bounded() {
  # 変数名の接頭辞は外さない。呼び出し側が同じ名前を export していると、local の値がコマンドの環境変数になる
  local _ffb_rc=0 _ffb_tool="" _ffb_name _ffb_limit="$1" _ffb_ended=""
  # 在っても起動できない perl（版を選んでいない shim など）を選ぶと、コマンドを起動しないまま perl の rc を返してしまう
  if perl -e 1 >/dev/null 2>&1; then
    perl -e '
      use strict;
      my $limit = shift;
      my %rc = (ALRM => 142, HUP => 129, INT => 130, TERM => 143);
      my $cut = 0;
      $SIG{CHLD} = "DEFAULT";
      my $pid = fork;
      defined $pid or exit 126;
      if (!$pid) { setpgrp(0, 0); exec { $ARGV[0] } @ARGV; exit 127 }
      setpgrp($pid, $pid);
      $SIG{$_} = sub { $cut = $rc{$_[0]}; kill("KILL", -$pid) or kill("KILL", $pid) } for keys %rc;
      alarm $limit;
      waitpid $pid, 0;
      my $st = $?;
      alarm 0;
      exit $cut if $cut && ($st & 127) == 9;
      exit($st & 127 ? 128 + ($st & 127) : $st >> 8);
    ' -- "$@"
    return
  fi
  for _ffb_name in timeout gnutimeout gtimeout; do
    case "$("$_ffb_name" --version 2>/dev/null)" in *'GNU coreutils'*) _ffb_tool="$_ffb_name"; break ;; esac
  done
  [ -n "$_ffb_tool" ] || return 127
  shift
  # shellcheck disable=SC2016 # 内側の bash が展開する
  { _ffb_ended="$("$_ffb_tool" -s KILL "$_ffb_limit" bash -c '"$@" 3>&- ; echo "$?" >&3' bash "$@" 3>&1 >&4 4>&-)" || _ffb_rc=$?; } 4>&1
  if [ -n "$_ffb_ended" ]; then _ffb_rc=$_ffb_ended
  elif [ "$_ffb_rc" -eq 137 ]; then _ffb_rc=142; fi
  return "$_ffb_rc"
}

ff_bounded_within() {
  local _ffb_left=$(($2 - (SECONDS - $1) - 1)) _ffb_limit="$3"
  shift 3
  [ "$_ffb_left" -ge 1 ] || return 142
  [ "$_ffb_left" -ge "$_ffb_limit" ] || _ffb_limit="$_ffb_left"
  ff_run_bounded "$_ffb_limit" "$@"
}
