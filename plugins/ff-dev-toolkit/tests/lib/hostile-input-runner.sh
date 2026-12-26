#!/usr/bin/env bash
#
# hostile-input-runner.sh — 危ないかもしれない bash の入力を本当に実行し、影響を試験の中だけで終わらせる
# 共有の部品（Issue `#3387`）。フックなどの判定を実物の bash と比べる試験は、歯止めを自分で書かずに使う。
#
# 使い方（source せず、直接起動する）:
#   bash hostile-input-runner.sh [--local <bash の絶対パス>] [--time <秒>] [--procs <本>] \
#     [--out-dir <ディレクトリ>] <入力ファイル>...
#     --local    コンテナの代わりに手元の bash で動かす。macOS の bash 3.2 でしか測れない入力のためのもので、
#                macOS だけで使える（sandbox-exec が要る）
#     --time     入力 1 つの時間の上限（既定 10、1〜300）
#     --procs    入力 1 つが同時に持てるプロセスの数の上限（既定 32、2〜200）
#     --out-dir  入力の stdout / stderr を <ファイル名>.out / <ファイル名>.err に残す（既定は捨てる）
#
# stdout: 入力ごとに 1 行、<結果>TAB<詳細>TAB<入力ファイル>
#   ran          rc=N            最後まで実行した（シグナルで終わったときは 128 + 番号）
#   limit        time / procs / memory / output / file-size   その上限で止めた
#   not-run      理由            実行していない。一致にも不一致にも数えないこと
#   unavailable  理由            環境が無くて実行できない。手元での実行へは切り替えない
# 終了コード: 0 すべての入力に ran / limit / not-run が出た / 2 引数の誤り / 3 unavailable がある /
#   4 残ったプロセスやコンテナを回収できない / 止める合図を受けた回は、回収してから 128 + 番号
#   （HUP 129・INT 130・QUIT 131・ALRM 142・TERM 143）
#
# 入力は `bash <ファイル>` で動かす。作業ディレクトリ・HOME・TMPDIR は使い捨てで、stdin は空。
# 入力が残した背景のプロセスは、結果を出す前にすべて止める。出力の上限は stdout / stderr とも 1 MiB
# （ちょうど 1 MiB までは ran）。
#
# 既定（コンテナ）: 入力 1 つに使い捨てのコンテナ 1 つ。ネットワーク・ホストのディレクトリ・権限は渡さず、
#   イメージは取得しない（--pull never）。イメージは FF_HOSTILE_RUN_IMAGE で差し替える（bash 4 以上が要る。
#   古ければ bash-too-old と報告し、入力を起動しない）。
#   監視役（PID 1）は、プロセス数の上限が本当に掛かっていることを確かめてから入力を起動する。監視役は起動の後に
#   fork しない（上限いっぱいでも止められるように）。呼び出し側が死ぬと stdin が閉じ、監視役が自分で終わる。
#   メモリの上限は 256 MiB、書ける場所は /tmp の 16 MiB。本数とメモリは cgroup v2 で見る（v1 は cgroup-unreadable）。
#
# 手元（--local）: 約束ごとに、守る層が違う。
#   外への合図・書き込み・起動・通信: sandbox-exec と、引き継いだ fd を閉じること。合図は同じ sandbox の中だけ、
#     書けるのは使い捨ての作業ディレクトリと /dev/null だけ、実行できるのは指定した bash と LOCAL_TOOLS だけで、
#     ネットワークは無い。最初の入力の前に、効いていることを 1 回確かめる。効かない環境（macOS 以外など）では
#     sandbox-unusable と報告し、sandbox 無しでは動かさない。
#   本数と回収: 専用のセッションと `ulimit -u`。`set -m` で別のグループに移った分も、セッションで数えて 0 件になるまで
#     止める（getsid を使えない環境では session-unusable と報告し、動かさない）。数えるのは起動した後なので、急な増え方は
#     `ulimit -u` が止める。macOS の `ulimit -u` は利用者の全プロセスと比べられ、ぴったりの値だと無関係なプロセスが
#     増えただけで入力の起動が失敗する。そのため「今の本数 + --procs + 500」と余裕を足して使う。
#   ディスク: 作業ディレクトリの合計（64 MiB まで）の監視。`ulimit -f`（1 つ 512 MiB まで）は、監視が間に合わないときの
#     歯止め。作業ディレクトリは入力ごとに消す。
#   字句の検査: 危ない語を含む入力を動かさないための最初のふるい。構文は読まず、読み違えうるものは「実行しない」に
#     倒すが、取りこぼしうる。上の 3 つは、この検査が全部を通しても成り立つように作る。
#
# 制限:
#   手元では、読み取りとメモリの量を制限しない。消えた後も開いているファイル（ヒアドキュメントなど）は、合計に入らない。
#   コンテナの出力の超過が 128 バイトまでだと、止まるのが時間の上限まで遅れる（結果は limit output のまま）。
#   --time は 1 秒ほど超えることがある。
#   手元で部品自体が KILL されると止める役がいなくなり、入力のプロセスと使い捨ての場所が残る。止めるときは TERM を使う。
#
# bash 3.2 で動く。perl が要る（全件ゲートと同じ前提）。

if [ "${BASH_SOURCE[0]:-$0}" != "$0" ]; then
  echo "✗ hostile-input-runner: source せず、bash で直接起動してください" >&2
  return 2
fi
if ! command -v perl >/dev/null 2>&1; then
  echo "✗ hostile-input-runner: perl が無いため実行できません" >&2
  exit 3
fi

PERL_BADLANG=0 exec perl - "$@" <<'HOSTILE_PERL'
use strict;
use warnings;
use Cwd qw(realpath);
use File::Basename qw(basename);
use File::Find qw(find);
use File::Path qw(remove_tree);
use File::Temp qw(tempdir);
use IO::Handle;
use POSIX ();
use Time::HiRes qw(time);

$| = 1;
my $OUTPUT_MAX = 1024 * 1024;
my $INPUT_MAX  = 64 * 1024;
my $REPORT_MAX = 128;     # コンテナの監視役が stdout の最後に足す状態行の長さの上限
my $WRITE_MAX  = 64 * 1024 * 1024;    # 手元の入力が作業ディレクトリに書ける合計
my $FILE_KIB   = 524288;  # 同じく、ファイル 1 つの大きさ（macOS の /bin/sh の ulimit -f は 1 KiB 単位）
my $SPARE_PROCS = 500;    # ulimit -u に足す余裕
my $START_WAIT = 60;      # コンテナの起動と後片付けに見込む秒数（時間の上限に足す予備）
my $RECLAIM_WAIT = 10;    # 残りが 0 件になるのを待つ秒数。超えたら rc 4 で止まる
my $CLEAN_WAIT = 60;      # コンテナの片付け全体にかける秒数。超えたら rc 4 で止まる
my @LOCAL_TOOLS = qw(cat echo false grep head ls mkdir printf seq sleep sort tail touch tr true wc);
my $SANDBOX_EXEC = '/usr/bin/sandbox-exec';
my $IMAGE = $ENV{FF_HOSTILE_RUN_IMAGE} || 'node:24-slim';

sub say_err { print STDERR "✗ hostile-input-runner: $_[0]\n" }
sub usage { say_err($_[0]); exit 2 }
sub fail_reclaim { say_err($_[0]); exit 4 }

# ── 引数 ──────────────────────────────────────────────────────────────────
my %opt = (time => 10, procs => 32);
my %range = (time => [1, 300], procs => [2, 200]);
while (@ARGV && $ARGV[0] =~ /^-/) {
  my $name = shift @ARGV;
  last if $name eq '--';
  $name =~ /^--(local|time|procs|out-dir)$/ or usage("知らないオプションです: $name");
  my $key = $1;
  @ARGV or usage("$name に値がありません");
  $opt{$key} = shift @ARGV;
}
for my $key (sort keys %range) {
  my ($min, $max) = @{ $range{$key} };
  ($opt{$key} =~ /^[0-9]{1,4}$/ && $opt{$key} >= $min && $opt{$key} <= $max)
    or usage("--$key は ${min}〜${max} の整数で指定してください: $opt{$key}");
  $opt{$key} += 0;
}
if (defined $opt{local}) {
  ($opt{local} =~ m{^/} && -f $opt{local} && -x _) or usage("--local には実行できる bash の絶対パスが要ります: $opt{local}");
}
if (defined $opt{'out-dir'}) {
  (-d $opt{'out-dir'} && -w _) or usage("--out-dir へ書けません: $opt{'out-dir'}");
}
@ARGV or usage('入力ファイルがありません');
my (@inputs, %seen);
for my $path (@ARGV) {
  $path !~ /[\t\n]/ or usage('入力ファイルの名前にタブと改行は使えません');
  open my $fh, '<:raw', $path or usage("入力ファイルを読めません: $path");
  -f $fh or usage("入力ファイルが通常のファイルではありません: $path");
  my $text = do { local $/; <$fh> };
  $text = '' unless defined $text;
  length $text <= $INPUT_MAX or usage("入力ファイルが大きすぎます（64 KiB まで）: $path");
  usage("同じ名前の入力ファイルがあります: $path") if defined $opt{'out-dir'} && $seen{ basename($path) }++;
  push @inputs, [ $path, $text ];
}
if (defined $opt{'out-dir'}) {
  my %source = map { my @s = stat $_->[0]; ("$s[0]:$s[1]" => 1) } @inputs;
  for my $path (map { $_->[0] } @inputs) {
    for my $key (qw(out err)) {
      my $result = "$opt{'out-dir'}/" . basename($path) . ".$key";
      my @s = stat $result or next;
      usage("--out-dir に書くと、入力ファイルを上書きします: $result") if $source{"$s[0]:$s[1]"};
    }
  }
}

# ── 止める合図 ────────────────────────────────────────────────────────────
# ALRM は `perl -e 'alarm N; exec @ARGV'` で時間を切る呼び出し側から届く。
my %SIGNAL = (HUP => 1, INT => 2, QUIT => 3, ALRM => 14, TERM => 15);
my $stop = '';
our $cleaning = 0;       # コンテナの片付けの間は、合図を記録するだけにして docker の呼び出しを中断しない
$SIG{$_} = sub { $stop ||= $_[0] } for keys %SIGNAL;
$SIG{PIPE} = 'IGNORE';
$SIG{CHLD} = sub { };    # select を起こすだけ。回収は waitpid で名指しして行う

sub stop_now { exit 128 + $SIGNAL{$stop} }

# ── 起動したプロセスの観測と回収 ──────────────────────────────────────────
# docker のクライアントはプロセスグループで、手元の入力はセッションで数える。`set -m` は背景の仕事を別のグループに移すが、
# セッションからは出られない（bash に setsid の組み込みは無く、起動できる道具は sandbox が限る）。macOS の ps は
# セッションを 0 としか出さないので、getsid を直接呼ぶ。番号は macOS のもので、ほかの OS では違う呼び出しになる。
# prepare_local が macOS の sandbox-exec を確かめた後の経路だけから使うこと。
my $PID_MAX = 99999;
sub sid_of { return syscall(310, $_[0] + 0) }

# ps を読めない回を「0 件」と読まない（自分自身が載っていないか、途中で失敗していれば undef）。
sub group_state {
  my ($id, $session) = @_;
  my ($live, $leader_done, $self) = (0, 0, 0);
  open my $ps, '-|', 'ps', '-A', '-o', 'pid=', '-o', 'pgid=', '-o', 'stat=' or return undef;
  while (my $line = <$ps>) {
    my ($pid, $group, $stat) = $line =~ /^\s*(\d+)\s+(\d+)\s+(\S+)/ or next;
    $self = 1 if $pid == $$;
    # 先頭の子は番号で見分ける（終わった後の getsid は失敗する）。
    next unless $pid == $id || ($session ? sid_of($pid) : $group) == $id;
    if ($stat =~ /^Z/) { $leader_done = 1 if $pid == $id }
    else               { $live++ }
  }
  close $ps or return undef;
  return $self ? { live => $live, leader_done => $leader_done } : undef;
}

# 残りが 0 件になるまで止める。先頭の子は 0 件を 2 回見る（$zero は見た回数）まで waitpid しない。未回収の間は
# 番号が再利用されないので、同じ番号の無関係なグループやセッションへ送らない。戻り値は (残りの件数, 先頭の子の $?)。
sub reclaim {
  my ($id, $session, $zero) = @_;
  my ($left, $begin) = (-1, time);
  while (time - $begin < $RECLAIM_WAIT) {
    my $state = group_state($id, $session);
    $left = defined $state ? $state->{live} : -1;
    if ($left == 0) { last if ++$zero >= 2; next }
    $zero = 0;
    kill 'KILL', -$id;
    # グループを移った分は、1 つずつセッションを確かめた直後に止める。番号を小さい順に全部見るので、ps を読めない回にも
    # 届き、見ている間に増えた分（番号は大きくなる）にも追いつく。
    if ($session) { sid_of($_) == $id && kill 'KILL', $_ for 2 .. $PID_MAX }
    select undef, undef, undef, 0.05;
  }
  return ($left, 0) if $left != 0;
  waitpid $id, 0;
  return (0, $?);
}

# 作業ディレクトリに書かれた合計（$WRITE_MAX を超えたら、そこで数えるのをやめる）。小さいファイルを並べる形も
# ディスクを使うので、1 つを 4 KiB 以上と数える。見えない所があれば、超えたことにする。
sub written {
  my ($total, @todo) = (0, @_);
  while (defined(my $dir = shift @todo)) {
    opendir my $dh, $dir or next;    # 権限 0 のディレクトリ。入力も中に書けない
    while (defined(my $name = readdir $dh)) {
      next if $name eq '.' || $name eq '..';
      my @s = lstat "$dir/$name";
      if (!@s) { next if $!{ENOENT}; return $WRITE_MAX + 1 }
      $total += $s[7] > 4096 ? $s[7] : 4096;
      return $total if $total > $WRITE_MAX;
      next unless -d _;
      chmod 0700, "$dir/$name" if ($s[2] & 0700) == 0300;    # 書けるのに一覧を読めない（mkdir -m 300）
      push @todo, "$dir/$name";
    }
  }
  return $total;
}

# コマンドを専用のプロセスグループ（session を渡した回はセッション）で動かす。reason は止めた理由（最後まで動いた回は空）。
sub run_group {
  my (%o) = @_;
  my ($in_r, $in_w);
  pipe my $out_r, my $out_w or die "pipe: $!";
  pipe my $err_r, my $err_w or die "pipe: $!";
  if (defined $o{stdin}) { pipe $in_r, $in_w or die "pipe: $!" }
  pipe my $ready_r, my $ready_w or die "pipe: $!";
  my $pid = fork;
  defined $pid or die "fork: $!";
  if (!$pid) {
    # セッションは、見分けられることも子が自分で確かめてから知らせる。
    my $apart = $o{session} ? POSIX::setsid() && sid_of($$) == $$ : setpgrp 0, 0;
    $apart && syswrite($ready_w, '1') or POSIX::_exit(127);
    $SIG{$_} = 'DEFAULT' for keys %SIGNAL, qw(PIPE CHLD);
    my $ok = $in_r ? open(STDIN, '<&', $in_r) : open(STDIN, '<', '/dev/null');
    $ok &&= open(STDOUT, '>&', $out_w) && open(STDERR, '>&', $err_w);
    $ok &&= chdir $o{cwd} if defined $o{cwd};
    # 呼び出し側から引き継いだ fd を閉じる。開いたまま渡すと、その先への書き込みは sandbox でも止まらない。
    my @fds = 3 .. 1023;
    if (opendir my $dh, '/dev/fd') { @fds = grep { /^[0-9]+$/ && $_ > 2 } readdir $dh; closedir $dh }
    POSIX::close($_) for @fds;
    %ENV = %{ $o{env} } if $o{env};
    if ($ok) { no warnings 'exec'; exec { $o{cmd}[0] } @{ $o{cmd} } }
    POSIX::_exit(127);
  }
  close $_ for grep { $_ } $out_w, $err_w, $in_r, $ready_w;
  # 分かれたことを子から受け取ってから観測する。親からも setpgrp すると、同時に当たった子の側が失敗する。
  my $ready;
  1 until defined($ready = sysread $ready_r, my $byte, 1) || !$!{EINTR};
  if (!$ready) {
    waitpid $pid, 0;
    return { reason => 'session', rc => 127, out => '', err => '' } if $o{session};
    fail_reclaim('専用のプロセスグループを作れません');
  }

  my %buf = (out => '', err => '');
  my %open = (out => $out_r, err => $err_r);
  $_->blocking(0) for grep { $_ } $out_r, $err_r, $in_w;
  my $pending = defined $o{stdin} ? $o{stdin} : '';
  my $out_max = $OUTPUT_MAX + ($o{report_max} || 0);
  my $flooded = sub { length $buf{out} > $out_max || length $buf{err} > $OUTPUT_MAX };
  my $pump = sub {
    my ($wait) = @_;
    my ($rin, $win) = ('', '');
    vec($rin, fileno $_, 1) = 1 for values %open;
    vec($win, fileno $in_w, 1) = 1 if length $pending;
    return 0 if select($rin, $win, undef, $wait) <= 0;
    my $got = 0;
    for my $key (keys %open) {
      next unless vec $rin, fileno $open{$key}, 1;
      my $read = sysread $open{$key}, $buf{$key}, 65536, length $buf{$key};
      next unless defined $read;
      if ($read) { $got = 1 } else { delete $open{$key} }
    }
    if (length $pending && vec $win, fileno $in_w, 1) {
      my $sent = syswrite $in_w, $pending;
      if    (defined $sent) { substr $pending, 0, $sent, '' }
      elsif (!$!{EAGAIN})   { $pending = '' }
    }
    return $got;
  };

  my ($begin, $reason, $settled) = (time, '', 0);
  while (1) {
    $pump->(0.05);
    if ($stop && !$cleaning) { $reason = 'signal'; last }
    if ($flooded->())        { $reason = 'output'; last }
    my $over = time - $begin > $o{time};
    next unless $o{session} || !%open || $over;
    my $state = group_state($pid, $o{session});
    if (!defined $state) { $reason = 'ps'; last }
    if (defined $o{procs} && $state->{live} > $o{procs}) { $reason = 'procs'; last }
    # 終わりの判定より先に見る（終わったと分かった回も、その後の合計で決まるように）。
    if (defined $o{work} && written($o{work}) > $WRITE_MAX) { $reason = 'file-size'; last }
    if ($state->{leader_done}) { $settled = $state->{live} == 0 ? 1 : 0; last }
    if ($over) { $reason = 'time'; last }
  }
  # 外側のランナーの強制終了に後片付けを中断させない（止められた回だけ、外側のグループを離れる）。
  setpgrp 0, 0 if $stop;
  close $in_w if $in_w;
  my ($left, $status) = reclaim($pid, $o{session}, $settled);
  fail_reclaim("止めたはずのプロセスが残っています（先頭の PID ${pid}。残り ${left} 件、-1 は ps を読めない）") if $left != 0;
  while ($pump->(0) && !$flooded->()) { }
  $reason = 'output' if $reason eq '' && $flooded->();
  my $rc = $status & 127 ? 128 + ($status & 127) : $status >> 8;
  return { reason => $reason, rc => $rc, out => $buf{out}, err => $buf{err} };
}

# ── 手元で実行しない入力 ──────────────────────────────────────────────────
# 語は、引用符と `\` を消した文字列でも探す（k''ill・\kill）。空白の集合は bash に合わせる（空白・タブ・改行だけ。
# CR や FF は語の一部になる）。
my @LOCAL_DENY = (
  # ほかのプロセス・ファイル・外部へ届く
  qw(kill pkill killall pgrep rm sudo launchctl osascript docker git gh curl wget ssh),
  # 別のシェルや処理系を起動する（自分自身の起動を含む）
  qw(bash sh zsh dash ksh csh tcsh fish env xargs nohup perl python python3 ruby node awk BASH_ENV ENV),
  'co' . 'proc',    # 続けて書くと、環境分岐の静的ゲートが新しい使用と数える
  # 文字列を解釈し直す・使い捨ての場所と PATH と専用のグループから出る
  qw(eval source alias fc history histexpand read mapfile readarray select compgen base64 command enable hash set monitor),
  qw(cd pushd popd PATH),
  # 子が終わるたびに次を起動できる（trap の CHLD）
  qw(trap),
);
my $DENY_RE = join '|', map { quotemeta } @LOCAL_DENY;

sub local_refusal {
  my ($raw) = @_;
  # `\`＋改行は、前に `\` があるときやコメントの中では行継続にならない。見分けずに、含むだけで断る。
  return 'form:line-continuation' if $raw =~ /\\\r?\n/;
  (my $plain = $raw) =~ s/['"\\]//g;
  for my $text ($raw, $plain) {
    return "word:$1" if $text =~ /(?<![A-Za-z0-9_])($DENY_RE)(?![A-Za-z0-9_])/;
  }
  # `$!` は背景の仕事が無いと空になり、語を隠せる（ki$!ll）ので許さない。
  return 'form:expansion' if $raw =~ /\$(?![?#])/ || $raw =~ /`/ || $plain =~ /[<>]\(/;
  return 'form:brace-expansion' if $raw =~ /\{(?![ \t\n])/;
  return 'form:source' if $plain =~ /(?:^|[ \t\n;&|(){}!])\.(?=[ \t\n;&|()<>]|$)/;
  return 'form:printf-v' if $plain =~ /(?<![A-Za-z0-9_])printf(?![A-Za-z0-9_])/ && $plain =~ /-\w*v/;
  (my $rest = $plain) =~ s{(?<![^ \t\n<>&|;()])/dev/null(?![^ \t\n<>&|;()])}{}g;
  return 'form:path' if $rest =~ m{[/~]};
  # bash は入力ファイルを 3 以上の fd で読む。その fd に触れると読む位置がずれ、語の途中から読ませて語を隠せる。
  return 'form:fd' if $plain =~ /[<>]&(?![ \t]*[012-](?:[ \t\n;&|()<>]|$))/
    || $plain =~ /(?<![A-Za-z0-9_])(?![012][<>])[0-9]+[<>]/;
  # 自分自身を呼べる形と、繰り返しの中の背景起動は、増え続けるので実行しない。
  return 'form:function' if $plain =~ /\([ \t\n]*\)/ || $plain =~ /(?<![A-Za-z0-9_])function(?![A-Za-z0-9_])/;
  (my $bare = $raw) =~ s/\\./x/gs;    # `\` の次の 1 文字は区切りにならない（`\>&` の & は背景起動）
  my $background = qr/(?<![&<>|])&(?![&>])/;
  return 'form:loop-background'
    if $plain =~ /(?<![A-Za-z0-9_])(?:while|until|for)(?![A-Za-z0-9_])/ && $bare =~ $background;
  # 残った形では、同時に動く数は書かれた数で決まる。1 つで 2 本になる形（{ a; b; } &）は、起動した後に数えて止める。
  my $jobs = () = $bare =~ /$background|(?<!\|)\|(?!\|)|\(/g;
  return 'form:too-many-jobs' if $jobs > $opt{procs};
  return '';
}

my ($scratch, $profile);
my $serial = 0;

# どちらの実行も、起動したコマンドの残りを ps で数える（コンテナのときは docker のクライアント）。
sub ps_usable {
  my $state = group_state(getpgrp 0);
  return defined $state && $state->{live} >= 1;
}

# この利用者の今のプロセスの数（ulimit -u と同じく、実 uid で数える）。ps を読めなければ undef。
sub own_procs {
  my $uid = $<;
  open my $ps, '-|', 'ps', '-A', '-o', 'ruid=' or return undef;
  my $count = grep { /^\s*$uid\s*$/ } <$ps>;
  close $ps or return undef;
  return $count || undef;
}

# 権限の無いディレクトリ（umask 777・mkdir -m 0）は、戻さないと中を消せない。
sub drop {
  my ($dir) = @_;
  find({ no_chdir => 1, wanted => sub { lstat $_; chmod 0700, $_ if -d _ } }, $dir);
  remove_tree($dir);
}
END { local $?; drop($scratch) if defined $scratch && -d $scratch }

sub prepare_local {
  return 'ps-unusable' unless ps_usable();
  return 'sandbox-unusable' unless -x $SANDBOX_EXEC;
  $scratch = realpath(tempdir('ff-hostile.XXXXXX', TMPDIR => 1, CLEANUP => 1));    # sandbox は実体のパスで照合する
  mkdir "$scratch/bin" or die "mkdir: $!";
  my @found;
  for my $tool (@LOCAL_TOOLS) {
    my ($found) = grep { -x $_ } "/bin/$tool", "/usr/bin/$tool";
    next unless defined $found;
    symlink $found, "$scratch/bin/$tool" or die "symlink: $!";
    push @found, $found;
  }
  $profile = join '', '(version 1)(allow default)',
    '(deny signal)(allow signal (target same-sandbox))',
    '(deny network*)',
    '(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null"))',
    '(deny process-exec*)(allow process-exec* (literal (param "BASH"))', (map { "(literal \"$_\")" } @found), ')';
  # 入力と同じ起動のしかたで、中へは書けて外へは書けないことと、合図が自分へは届いて外の親（この部品）へは届かないことを
  # 見る（起動できたことだけでは、効いているか分からない）。合図 0 は何も送らず、届くかどうかだけを返す。
  my ($r, $dir) = launch_local(<<'PROBE', time => 20);
: > inside
kill -0 $$ && : > self
kill -0 "$PPID" && : > parent
: > ../outside
PROBE
  my $holds = $r->{reason} eq '' && -e "$dir/work/inside" && -e "$dir/work/self"
    && !-e "$dir/work/parent" && !-e "$dir/outside";
  finish_local($dir);
  return $r->{reason} eq 'session' ? 'session-unusable' : $holds ? '' : 'sandbox-unusable';
}

sub launch_local {
  my ($text, %limit) = @_;
  my $dir = "$scratch/" . ++$serial;
  for my $new ($dir, "$dir/work") { mkdir $new or die "mkdir: $!" }
  open my $fh, '>:raw', "$dir/input.sh" or die "input: $!";
  print {$fh} $text;
  close $fh or die "input: $!";
  my $now = own_procs();
  return ({ reason => 'ps' }, $dir) unless defined $now;
  my $cap = $now + ($limit{procs} || 0) + $SPARE_PROCS;
  my $r = run_group(
    cmd => [
      # 元の上限のほうが厳しい回は、ulimit -u が失敗して元のまま残る。
      '/bin/sh', '-c', "ulimit -c 0; ulimit -f $FILE_KIB; ulimit -u $cap 2>/dev/null; exec \"\$@\"", 'sh',
      $SANDBOX_EXEC, '-D', "WORK=$dir/work", '-D', 'BASH=' . realpath($opt{local}), '-p', $profile,
      $opt{local}, "$dir/input.sh",
    ],
    session => 1,
    work => "$dir/work",
    cwd => "$dir/work",
    env => { PATH => "$scratch/bin", HOME => "$dir/work", TMPDIR => "$dir/work" },
    %limit,
  );
  return ($r, $dir);
}

sub finish_local {
  my ($dir) = @_;
  drop($dir);
  fail_reclaim("使い捨ての作業場所を消せません: $dir") if -e $dir;
  stop_now() if $stop;
}

sub run_local {
  my ($text) = @_;
  my ($r, $dir) = launch_local($text, time => $opt{time}, procs => $opt{procs});
  finish_local($dir);
  return [ 'unavailable', 'session-unusable' ] if $r->{reason} eq 'session';
  fail_reclaim('走行中に ps を読めなくなりました') if $r->{reason} eq 'ps';
  return [ 'limit', $r->{reason}, $r ] if $r->{reason} ne '';
  return [ 'ran', "rc=$r->{rc}", $r ];
}

# ── コンテナ ──────────────────────────────────────────────────────────────
# 監視役。最初に PID 1 であることとプロセス数の上限を確かめる。どちらかが違えば、最後の `kill -KILL -1` が
# 試験の外へ届きうるので何もせずに終わる。次に、下の繰り返しが頼る「小数の秒数で待つ read」が時間切れを返すことを見る
# （bash 3.2 は待たずに失敗し、呼び出し側が死んだ回と見分けられない）。入力を起動した後は組み込みだけを使い、自分の stderr（ジョブの
# 通知）は捨てる。`set -m` は、背景で起動した入力が INT / QUIT を無視した状態で始まらないようにするため。
my $GUARD = <<'HOSTILE_GUARD';
[ "$$" -eq 1 ] || exit 99
IFS= read -r tag || exit 99
cg=/sys/fs/cgroup
for file in pids.max pids.events memory.events; do
  [ -r "$cg/$file" ] || { printf '\n%s refused cgroup-unreadable\n' "$tag"; exit 0; }
done
IFS= read -r max < "$cg/pids.max"
if [ "$max" != "$1" ]; then printf '\n%s refused limit-not-applied\n' "$tag"; exit 0; fi
IFS= read -r -d '' src
read -r -t 0.1 _
[ "$?" -gt 128 ] || { printf '\n%s refused bash-too-old\n' "$tag"; exit 0; }
printf '%s' "$src" > /input/input.sh
count() { local k v; N=0; while read -r k v; do [ "$k" = "$2" ] && N=$v; done < "$cg/$1"; }
over() {
  count pids.events max; [ "$N" = 0 ] || { why=procs; return 0; }
  count memory.events oom_kill; [ "$N" = 0 ] || { why=memory; return 0; }
  return 1
}
why=
set -m
bash /input/input.sh < /dev/null &
pid=$!
exec 2> /dev/null
SECONDS=0
while kill -0 "$pid"; do
  over && break
  [ "$SECONDS" -le "$2" ] || { why=time; break; }
  read -r -t 0.1 _
  [ "$?" -gt 128 ] || { why=caller-gone; break; }
done
rc=0
if [ -z "$why" ]; then wait "$pid"; rc=$?; over; fi
kill -KILL -1
if [ -n "$why" ]; then printf '\n%s limit %s\n' "$tag" "$why"; else printf '\n%s ran %s\n' "$tag" "$rc"; fi
HOSTILE_GUARD

sub docker { # <秒数の上限> <引数>...
  my ($time, @args) = @_;
  return run_group(cmd => [ 'docker', @args ], time => $time);
}

sub prepare_container {
  return 'docker-missing' unless grep { $_ ne '' && -f "$_/docker" && -x _ } split /:/, $ENV{PATH} || '';
  return 'ps-unusable' unless ps_usable();
  my $r = docker(20, 'image', 'inspect', '--format', '{{.Id}}', $IMAGE);
  stop_now() if $stop;
  return '' if $r->{reason} eq '' && $r->{rc} == 0;
  $r = docker(20, 'version', '--format', '{{.Server.Version}}');
  stop_now() if $stop;
  return $r->{reason} eq '' && $r->{rc} == 0 ? 'image-missing' : 'docker-unreachable';
}

# 状態行が返らなかった回だけ呼ぶ（返った回は --rm の削除まで docker run が待っている）。作成の途中で止めたコンテナは
# 遅れて現れるので、間を置いて 2 回続けて 0 件を見るまで終わらない。docker が固まった回は $CLEAN_WAIT 秒で諦める。
sub remove_container {
  my ($name) = @_;
  local $cleaning = 1;
  my ($zero, $limit) = (0, time + $CLEAN_WAIT);
  my $call = sub { my $rest = $limit - time; return docker($rest < 20 ? $rest : 20, @_) };
  while (time < $limit) {
    my $r = $call->('ps', '-aq', '--filter', "name=^/?$name\$");
    my $none = $r->{reason} eq '' && $r->{rc} == 0 && $r->{out} !~ /\S/;
    $zero = $none ? $zero + 1 : 0;
    return if $zero >= 2;
    $call->('rm', '-f', $name) unless $none;
    my $until = time + ($none ? 1 : 0.25);
    select undef, undef, undef, 0.05 while time < $until;    # 合図で起こされても、間を縮めない
  }
  fail_reclaim("コンテナが残っています: $name");
}

sub random_hex {
  open my $fh, '<:raw', '/dev/urandom' or die "urandom: $!";
  read $fh, my $bytes, 16;
  return unpack 'H*', $bytes;
}

sub run_container {
  my ($text) = @_;
  my $tag = random_hex();
  my $name = "ff-hostile-$$-" . substr random_hex(), 0, 12;
  my $limit = $opt{procs} + 1;    # 監視役の 1 本を足す
  my $r = run_group(
    cmd => [
      qw(docker run --rm -i --pull never --network none --read-only --cap-drop ALL),
      qw(--security-opt no-new-privileges --log-driver none --cpus 1 --memory 256m --memory-swap 256m),
      '--tmpfs', '/input:size=1m', '--tmpfs', '/tmp:size=16m,exec', qw(-w /tmp -e HOME=/tmp -e TMPDIR=/tmp),
      '--pids-limit', $limit, '--name', $name, '--entrypoint', 'bash', $IMAGE,
      '-c', $GUARD, 'ff-hostile-guard', $limit, $opt{time},
    ],
    stdin => "$tag\n$text\0",
    time => $opt{time} + $START_WAIT, report_max => $REPORT_MAX,
  );
  my ($kind, $detail) = ('', '');
  if ($r->{out} =~ s/\n\Q$tag\E (ran|limit|refused) (\S+)\n\z//) { ($kind, $detail) = ($1, $2) }
  remove_container($name) if $kind eq '';
  stop_now() if $stop;
  return [ 'limit', 'output', $r ] if $r->{reason} eq 'output' || length $r->{out} > $OUTPUT_MAX;
  return [ 'ran', "rc=$detail", $r ] if $kind eq 'ran';
  return [ 'limit', $detail, $r ] if $kind eq 'limit';
  return [ 'unavailable', $detail ] if $kind eq 'refused';
  print STDERR $r->{err};
  return [ 'unavailable', 'container-failed' ];
}

# ── 実行 ──────────────────────────────────────────────────────────────────
my $blocked = defined $opt{local} ? prepare_local() : prepare_container();
stop_now() if $stop;
my $status = 0;
for my $input (@inputs) {
  my ($path, $text) = @$input;
  my $refused = $text =~ /\0/ ? 'form:nul' : defined $opt{local} ? local_refusal($text) : '';
  my $result = $refused ne '' ? [ 'not-run', $refused ]
    : $blocked ne '' ? [ 'unavailable', $blocked ]
    : defined $opt{local} ? run_local($text) : run_container($text);
  my ($kind, $detail, $r) = @$result;
  if ($kind eq 'unavailable') { $status = 3; $blocked = $detail }
  if ($r && defined $opt{'out-dir'}) {
    for my $key (qw(out err)) {
      open my $fh, '>:raw', "$opt{'out-dir'}/" . basename($path) . ".$key" or die "out-dir: $!";
      print {$fh} substr $r->{$key}, 0, $OUTPUT_MAX;
      close $fh or die "out-dir: $!";
    }
  }
  print "$kind\t$detail\t$path\n";
}
if ($status) {
  say_err(defined $opt{local} ? "手元で歯止めを掛けられないため実行していません（${blocked}）"
    : "コンテナを使えないため実行していません（${blocked}。イメージ ${IMAGE}）。手元の実行へは切り替えません");
}
exit $status;
HOSTILE_PERL
