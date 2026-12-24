# shellcheck shell=bash
# 本文ファイル（gh pr create --body-file）の読み方と、読めない回の通知（Issue `#3316`）。verify.sh が読み込む。
# 使う側の約束: $tmp / $repo / $ROOT / $h / judge_deny / judge_allow / judge_note / deny_expected / note_expected と
# git・gh の stub がある。
#
# 軸: 本文ファイルの状態（通常・番号なし・401 行目より後ろ・リンク・切れたリンク・ディレクトリ・FIFO・権限なし・
# 大きい・無い・同じ呼び出しで書き出す）× パスの書き方（絶対・相対・字面で決まる変数・決まらない変数・置換）。
# 読めた回は従来どおり重複の有無で止める / 通す。読めない回は止めず、理由・未照会であること・手で確かめる方法を出す。

bf="$tmp/bf"
mkdir -p "$bf/dir"
saved_ls="$STUB_LS"
export STUB_LS=$'abc\trefs/heads/feature/#9-other\n'
export STUB_GH_BODY='[]'
printf 'Closes %s9\n' "$h" > "$bf/dup.md"
printf 'Closes %s77\n' "$h" > "$bf/clear.md"
printf 'no issue here\n' > "$bf/none.md"
{ i=0; while [ "$i" -lt 500 ]; do echo "line $i"; i=$((i + 1)); done; printf 'Closes %s9\n' "$h"; } > "$bf/tail.md"
awk 'BEGIN { s = "xxxxxxxxxx"; l = s s s s s s s s s s; for (i = 0; i < 2700; i++) print l }' > "$bf/filler"
cat "$bf/dup.md" "$bf/filler" > "$bf/big-head.md"
cat "$bf/filler" "$bf/dup.md" > "$bf/big-tail.md"
ln -s "$bf/dup.md" "$bf/link.md"
ln -s "$bf/absent.md" "$bf/dangling.md"
mkfifo "$bf/fifo.md"
ln -s "$bf/fifo.md" "$bf/link-fifo.md"
cp "$bf/dup.md" "$bf/locked.md"
chmod 000 "$bf/locked.md"

# 読める本文: 重複があれば止め、無ければ黙って通す
judge_deny bf-regular "gh pr create --title x --body-file '$bf/dup.md'"
judge_deny bf-equals "gh pr create --title x --body-file='$bf/dup.md'"
judge_deny bf-relative "cd '$bf' && gh pr create --title x -F dup.md"
judge_allow bf-regular-clear "gh pr create --title x --body-file '$bf/clear.md'"
judge_allow bf-regular-none "gh pr create --title x --body-file '$bf/none.md'"
judge_deny bf-after-400-lines "gh pr create --title x --body-file '$bf/tail.md'"
judge_deny bf-symlink "gh pr create --title x --body-file '$bf/link.md'"
judge_deny bf-big-head "gh pr create --title x --body-file '$bf/big-head.md'"
# 同じ呼び出しの字面の代入で決まる変数のパスは、従来どおり読んで止める
judge_deny bf-static-var "B='$bf/dup.md'; gh pr create --title x --body-file \"\$B\""
judge_deny bf-static-dirvar "S='$bf'
gh pr create --title x --body-file \"\${S}/dup.md\""
# 語の全体が $'…' の書き方も、バックスラッシュが無ければ字面のパスとして読む
judge_deny bf-ansi-c "gh pr create --title x --body-file \$'$bf/dup.md'"
judge_deny bf-ansi-c-equals "gh pr create --title x --body-file=\$'$bf/dup.md'"
export STUB_LS=''
export STUB_GH_BODY="[{\"number\":41,\"title\":\"work\",\"body\":\"Closes ${h}9\",\"headRefName\":\"feature/x\"}]"
judge_deny bf-regular-open-pr "gh pr create --title x --body-file '$bf/dup.md'"
export STUB_GH_BODY='[]'
judge_allow bf-regular-no-dup "gh pr create --title x --body-file '$bf/dup.md'"
export STUB_LS=$'abc\trefs/heads/feature/#9-other\n'

# 読めない本文: 止めずに、理由と未照会であること・手で確かめる方法を出す。パス・変数名・本文は出さない
bf_note_ok() { # <理由の一部> <判定の出力>
  case "$2" in
    note$'\n'*'照会を省略しました'*'未確認'*"$1"*'このガードでは止めていません'*'gh pr list --state open'*'git ls-remote --heads origin'*) ;;
    *) return 1 ;;
  esac
  case "$2" in
    *"$tmp"*|*SECRETISH*|*no-such*|*'xxxx'*) return 1 ;;
  esac
}
bf_note() { # <label> <理由の一部> <command>
  judge_note "$1" "$3"
  bf_note_ok "$2" "$JOUT" || { echo "body-file note for $1 lacks the reason or leaks input: $JOUT" >&2; exit 1; }
  PASS=$((PASS + 1))
}
WHY_VAR='値を確定できない変数かコマンド置換'
WHY_INCALL='同じ Bash 呼び出しの中で書き出している'
WHY_MISSING='判定の時点で見つかりません'
WHY_KIND='通常のファイルではありません'
WHY_PERM='読む権限がありません'
WHY_LARGE='256 KiB を超える'
WHY_CWD='作業ディレクトリを確定できません'
bf_note bf-var "$WHY_VAR" 'gh pr create --title x --body-file "$SECRETISH_DIR/body.md"'
bf_note bf-var-equals "$WHY_VAR" 'gh pr create --title x --body-file="${SECRETISH_DIR}/body.md"'
bf_note bf-subst "$WHY_VAR" 'gh pr create --title x --body-file "$(ls SECRETISH*)"'
bf_note bf-mktemp "$WHY_VAR" 'B="$(mktemp)"; echo hi > "$B"; gh pr create --title x --body-file "$B"'
bf_note bf-ansi-c-escape "$WHY_VAR" 'gh pr create --title x --body-file $'"'SECRETISH\\x2fbody.md'"
bf_note bf-missing "$WHY_MISSING" "gh pr create --title x --body-file '$bf/no-such.md'"
bf_note bf-dangling "$WHY_MISSING" "gh pr create --title x --body-file '$bf/dangling.md'"
bf_note bf-dir "$WHY_KIND" "gh pr create --title x --body-file '$bf/dir'"
bf_note bf-big-tail "$WHY_LARGE" "gh pr create --title x --body-file '$bf/big-tail.md'"
bf_note bf-cwd "$WHY_CWD" 'cd "$SECRETISH_DIR" && gh pr create --title x --body-file dup.md'
bf_note bf-stdin '標準入力' 'gh pr create --title x --body-file -'
bf_note bf-body-subst 'コマンド置換' 'gh pr create --title x --body "$(cat SECRETISH.md)"'
bf_note bf-fill 'コミットから作る指定' 'gh pr create --fill'
if [ -r "$bf/locked.md" ]; then
  echo '  ○ skip: 権限の無いファイルも読める利用者（root など）のため、権限なしの本文は未検査' >&2
else
  bf_note bf-locked "$WHY_PERM" "gh pr create --title x --body-file '$bf/locked.md'"
fi
# FIFO は書き手が来るまで開けないので、読みに行くと判定ごと止まる。別プロセスで動かし、止まったら赤にする。
# 止まるのは判定の孫（FIFO を開く head）なので、先頭の bash だけを止めると残りが親を失って残り続ける。判定を専用の
# プロセスグループで起こし、上限の時間が来たとき・この suite が先に終わったとき（中断・強制終了。親の PID が変わる）に、
# 見張りがグループごと止める。見張りも別のグループへ移り、suite がグループごと止められても残って片付ける。
BF_WATCH='use POSIX ":sys_wait_h"; my $limit = shift; my $parent = getppid();
setpgrp(0, 0); $SIG{$_} = "IGNORE" for qw(HUP INT TERM);
my $pid = fork; defined $pid or exit 125;
if (!$pid) { setpgrp(0, 0); $SIG{$_} = "DEFAULT" for qw(HUP INT TERM); exec @ARGV; exit 127 }
my $end = time + $limit;
while (waitpid($pid, WNOHANG) == 0) {
  if (time >= $end || getppid() != $parent) { kill "KILL", -$pid; kill "KILL", $pid; waitpid($pid, 0); exit 142 }
  select(undef, undef, undef, 0.05);
}
my $rc = $?; kill "KILL", -$pid;
exit(($rc & 127) ? 128 + ($rc & 127) : ($rc >> 8));'
bf_fifo() { # <判定ヘルパ> <file> <上限秒> — 判定の出力を JOUT へ。上限まで止まった回だけ stuck、ほかの失敗は rc を残す
  local rc=0
  JOUT="$(perl -e "$BF_WATCH" "$3" bash -c '. "$1/review-shell-lex.sh"; . "$1/shell-cwd-track.sh"; . "$2"
    ff_issue_collision_judge "$3" "$4"' _ "$ROOT/tests/lib" "$1" "gh pr create --title x --body-file '$bf/$2'" "$repo" </dev/null 2>/dev/null)" || rc=$?
  case "$rc" in 0) ;; 142) JOUT=stuck ;; *) JOUT="failed rc=$rc: $JOUT" ;; esac
}
for f in fifo.md link-fifo.md; do
  bf_fifo "$ROOT/tests/lib/issue-collision-scan.sh" "$f" 30
  bf_note_ok "$WHY_KIND" "$JOUT" || { echo "fifo body was opened or unexplained ($f): $JOUT" >&2; exit 1; }
  PASS=$((PASS + 1))
  printf 'ok note bf-%s\n' "$f"
done
# 同じ呼び出しで書き出す本文: まだ無いファイルも、古い中身が残っているファイルも「確かめた」ことにしない
for form in "cat > '$bf/no-such.md' <<'E'" "cat >'$bf/no-such.md' <<'E'" "cat <<'E' | tee '$bf/no-such.md'"; do
  bf_note bf-incall-new "$WHY_INCALL" "$form
Closes ${h}9
E
gh pr create --title x --body-file '$bf/no-such.md'"
done
bf_note bf-incall-stale "$WHY_INCALL" "cat > '$bf/none.md' <<'E'
Closes ${h}9
E
gh pr create --title x --body-file '$bf/none.md'"
# 書き出し側と gh 側で、引用・先頭の ./・空白の書き方が違っても、同じファイルなら同じ扱いにする
bf_forms=0
while IFS='|' read -r w r; do
  bf_forms=$((bf_forms + 1))
  bf_note "bf-incall-form-$bf_forms" "$WHY_INCALL" "cd '$bf'; echo x > $w; gh pr create --title x --body-file $r"
done <<'FORMS'
"none.md"|none.md
none.md|"none.md"
'none.md'|none.md
./none.md|none.md
none.md|./none.md
  "none.md"|'none.md'
"none".md|none.md
FORMS
[ "$bf_forms" -eq 7 ] || { echo "body-file form set is empty or truncated ($bf_forms)" >&2; exit 1; }
bf_note bf-incall-tee-quoted "$WHY_INCALL" "cd '$bf'; echo x | tee \"none.md\"; gh pr create --title x --body-file none.md"
# tee は出力先を並べて書ける。2 番目以降とオプションの後ろも見る。名前が違うファイルだけなら数えない
bf_tees=0
while IFS= read -r w; do
  bf_tees=$((bf_tees + 1))
  bf_note "bf-incall-tee-$bf_tees" "$WHY_INCALL" "cd '$bf'; echo x | $w; gh pr create --title x --body-file none.md"
done <<'TEES'
tee log.md none.md
tee -a log.md ./none.md
tee -- none.md
/usr/bin/tee log.md 'none.md' > /dev/null
{ tee log.md none.md; }
TEES
[ "$bf_tees" -eq 5 ] || { echo "tee form set is empty or truncated ($bf_tees)" >&2; exit 1; }
judge_allow bf-tee-other "cd '$bf' && echo x | tee none.md.bak log.md && echo none.md && gh pr create --title x --body-file none.md"
# 上書きする古い中身は、従来と同じ先頭の 400 行までしか根拠にしない。書き出さない回は最後まで読む
{ awk 'BEGIN { for (i = 1; i <= 450; i++) print "line " i }'; printf 'Closes %s9\n' "$h"; } > "$bf/late.md"
judge_deny bf-late "gh pr create --title x --body-file '$bf/late.md'"
bf_note bf-incall-late "$WHY_INCALL" "echo x > '$bf/late.md'; gh pr create --title x --body-file '$bf/late.md'"
# 指定のある作成と無い作成が混じる回は、両方のリポジトリを案内する
for form in 'gh pr create -R SECRETISH/r --title a --body b; gh pr create --title b -F "$SECRETISH_DIR/b.md"' \
  'gh pr create --title b -F "$SECRETISH_DIR/b.md"; gh pr create --title a --body b --repo SECRETISH/r'; do
  judge_note bf-repo-both "$form"
  case "$JOUT" in
    *SECRETISH*) echo "mixed repo note leaks input: $JOUT" >&2; exit 1 ;;
    *'gh pr list --repo <--repo で指定したリポジトリ>'*'--repo を付けていない分は gh pr list --state open'*'--heads origin'*) PASS=$((PASS + 1)) ;;
    *) echo "mixed repo note lacks one of the repositories: $JOUT" >&2; exit 1 ;;
  esac
done
# --repo（-R）で別のリポジトリを指す回は、今の checkout や origin ではなく、そのリポジトリを調べる案内にする
for form in 'gh pr create --repo SECRETISH/r --title x --body-file "$SECRETISH_DIR/b.md"' 'gh pr create --title x -F "$SECRETISH_DIR/b.md" -R SECRETISH/r' \
  'gh pr create --title x --body-file="$SECRETISH_DIR/b.md" --repo=SECRETISH/r' 'gh -R SECRETISH/r pr create --title x --body-file "$SECRETISH_DIR/b.md"'; do
  judge_note bf-repo "$form"
  case "$JOUT" in
    *SECRETISH*|*'--heads origin'*|*'gh pr list --state'*) echo "repo note points at the wrong place or leaks input: $JOUT" >&2; exit 1 ;;
    *"$WHY_VAR"*'gh pr list --repo <--repo で指定したリポジトリ>'*'git ls-remote --heads <そのリポジトリの URL>'*) PASS=$((PASS + 1)) ;;
    *) echo "repo note lacks the target repository: $JOUT" >&2; exit 1 ;;
  esac
done
# 古い中身に重複があれば、従来どおり止める。別の名前（後ろに続きがある）への書き出しは数えない
judge_deny bf-incall-stale-dup "echo done >> '$bf/dup.md'; gh pr create --title x --body-file '$bf/dup.md'"
judge_allow bf-other-write "cd '$bf' && echo x > none.md.bak && gh pr create --title x --body-file none.md"
# 件名から番号が分かり、本文だけ読めない回も、読めなかった理由と確かめ方を出す
export STUB_LS=''
judge_note bf-partial "gh pr create --title 'fixes ${h}77' --body-file '$bf/no-such.md'"
case "$JOUT" in
  *"$tmp"*) echo "partial note leaks the path: $JOUT" >&2; exit 1 ;;
  *'未確認'*'本文の一部を読めません'*"$WHY_MISSING"*'このガードでは止めていません'*'gh pr list'*) PASS=$((PASS + 1)) ;;
  *) echo "partial note lacks the reason: $JOUT" >&2; exit 1 ;;
esac
export STUB_LS=$'abc\trefs/heads/feature/#9-other\n'
# hook の出口: 画面（systemMessage）とエージェント（additionalContext）の両方へ同じ内容が届く
note_expected bf-hook-note 'gh pr create --title x --body-file "$SECRETISH_DIR/body.md"'
printf '%s' "$OUT" | jq -e --arg w "$WHY_VAR" '.systemMessage == .hookSpecificOutput.additionalContext
  and (.systemMessage | contains($w) and contains("このガードでは止めていません") and (contains("SECRETISH") | not))' >/dev/null
deny_expected bf-hook-deny "gh pr create --title x --body-file '$bf/dup.md'"

# 変異: 直しを 1 つずつ外した写しで、上の検査が区別できることを確かめる
bf_mut() { # <label> <sed 式> — 写しを $bf/mut.sh へ
  sed "$2" "$ROOT/tests/lib/issue-collision-scan.sh" > "$bf/mut.sh"
  if cmp -s "$ROOT/tests/lib/issue-collision-scan.sh" "$bf/mut.sh"; then echo "$1: mutation did not apply" >&2; exit 1; fi
}
bf_mut_judge() { JOUT="$(. "$bf/mut.sh"; ff_issue_collision_judge "$1" "$repo")"; }
bf_mut BF-M1 's/^  if \[ ! -f "\$f" \]; then/  if false; then/'
bf_fifo "$bf/mut.sh" fifo.md 3
[ "$JOUT" = stuck ] || { echo "BF-M1 survived: $JOUT" >&2; exit 1; }
# 止まった判定の子孫（FIFO を開く head まで）が残っていない
if ps -ww -Ao command= >"$bf/ps.out" 2>/dev/null; then
  n=0
  while grep -F "$bf/fifo.md" "$bf/ps.out" >/dev/null; do
    n=$((n + 1))
    [ "$n" -lt 30 ] || { echo 'BF-M1 left stuck processes behind' >&2; exit 1; }
    sleep 0.1
    ps -ww -Ao command= >"$bf/ps.out"
  done
  PASS=$((PASS + 1))
else
  echo '  ○ skip: ps -Ao が使えないため、止まった判定の子孫が残らないことは未検査' >&2
fi
bf_mut BF-M2 's/^ff_ic_written_in_call() {.*/ff_ic_written_in_call() { return 1/'
bf_mut_judge "echo x > '$bf/none.md'; gh pr create --title x --body-file '$bf/none.md'"
[ "$JOUT" = allow ] || { echo "BF-M2 survived: $JOUT" >&2; exit 1; }
bf_mut BF-M3 's/^IC_BODY_MAX=.*/IC_BODY_MAX=1000000/'
bf_mut_judge "gh pr create --title x --body-file '$bf/big-tail.md'"
[ "${JOUT%%$'\n'*}" = deny ] || { echo "BF-M3 survived: $JOUT" >&2; exit 1; }
bf_mut BF-M4 's/^  if ff_ic_path_unresolved "\$raw"; then/  if false; then/'
bf_mut_judge 'gh pr create --title x --body-file "$SECRETISH_DIR/body.md"'
if bf_note_ok "$WHY_VAR" "$JOUT"; then echo 'BF-M4 survived' >&2; exit 1; fi
bf_mut BF-M5 's/^    _ff_ic_plain "\$piece"; piece=.*$//'
bf_mut_judge "echo x > \"$bf/none.md\"; gh pr create --title x --body-file $bf/none.md"
[ "$JOUT" = allow ] || { echo "BF-M5 survived: $JOUT" >&2; exit 1; }
bf_mut BF-M7 's/^_ff_ic_tee_writes() {.*/_ff_ic_tee_writes() { return 1/'
bf_mut_judge "cd '$bf'; echo x | tee log.md none.md; gh pr create --title x --body-file none.md"
[ "$JOUT" = allow ] || { echo "BF-M7 survived: $JOUT" >&2; exit 1; }
bf_mut BF-M8 's/^  \[ "\$incall" -eq 0 \] || out=.*$//'
bf_mut_judge "echo x > '$bf/late.md'; gh pr create --title x --body-file '$bf/late.md'"
[ "${JOUT%%$'\n'*}" = deny ] || { echo "BF-M8 survived: $JOUT" >&2; exit 1; }
bf_mut BF-M9 's/ else IC_NOTE_HERE=1; fi$/ fi/'
bf_mut_judge 'gh pr create -R o/r --title a --body b; gh pr create --title b -F "$SECRETISH_DIR/b.md"'
case "$JOUT" in *'--heads origin'*) echo "BF-M9 survived: $JOUT" >&2; exit 1 ;; esac
bf_mut BF-M6 's/then IC_NOTE_REPO=1; else/then :; else/'
bf_mut_judge 'gh pr create --repo o/r --title x --body-file "$SECRETISH_DIR/b.md"'
case "$JOUT" in *'--heads origin'*) ;; *) echo "BF-M6 survived: $JOUT" >&2; exit 1 ;; esac
PASS=$((PASS + 9))
printf 'ok body-file mutations detected\n'
chmod 600 "$bf/locked.md"
export STUB_LS="$saved_ls"
