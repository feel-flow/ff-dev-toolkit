#!/usr/bin/env bash
#
# 危ない入力を実行する共有の部品 tests/lib/hostile-input-runner.sh の検査（Issue `#3387`）。
#
#   A 引数の誤りと source の拒否・--out-dir が入力を上書きしないこと
#   B コンテナを使えない回の停止・docker へ渡す引数・コンテナの片付け（docker の代役で測る。コンテナは動かさない）
#   C 手元で実行しない入力（実行せず not-run と報告する）と、手元で歯止めを掛けられない環境の停止
#   D 手元の実行（macOS だけ）: 上限と回収・使い捨ての場所・sandbox・普通の入力は実行されること。D9・D11・D12・D14・D15 は、
#     字句の検査を何も断らないようにした写しで動かし、すり抜けた入力の影響も中に収まることを見る
#   E コンテナの実行: 上限と回収・名前で止める入力が試験の外へ届かないこと
#
# 入力の決まり: 上限や回収を外した変異でも害が無く、必ず終わる形だけを使う。増える入力は「上限より少し多い決まった
# 数」、名前や番号で止める入力は、この検査が起動したものだけを相手にして、コンテナの中だけで動かす（手元では、写しでも
# 動かさない。例外は、何も送らず届くかどうかだけを返す `kill -0`）。D は、害の無い sleep で上限と回収が効くこと（D1〜D3）を先に確かめ、効かなければそこで止める。
#
# 空振り検出: 部品が無い・空の回は A1 で止まって赤、結果の行が 1 行も出ない回は件数の照合（B1・C1）が赤、残りを数える ps の照合が何も拾わない回は対照（D0）が赤、おとりが先に終わっていた回は生存と名前の確認（D10・E5）が赤、コンテナの名前を 1 つも記録できない回は E10 が赤、止める相手の入力が動き始めない回は E9 が赤、ps の代役が入力の開始より先に壊れた回は印の確認（D9）が赤、sandbox の決まりを 1 文字も記録できない回は D16 が赤、部品の写しを変えられない回は copy_with が赤になる。
# 変異検出: 部品と suite の複製に 1 つずつ当てた変異 97 件がすべて赤（2026-12-25 macOS の bash 3.2 と docker で実測）。
#   上限を外す: 手元の本数 D1・時間 D3・ulimit D13・書いた合計 D5・D14、出力 D4、コンテナの本数 E2・E8、時間 E3、メモリ E7。状態行を出力に数える E4。
#   回収を外す: 手元で止めずに待つ・残りを見ない D2、セッションでなくグループで数える・グループを移った分を止めない D12、
#   ps の失敗を 0 件と読む・止めずに待つ・場所を消さない D9、合図の回 D8、作業場所の消し残し D15、コンテナの --rm・呼び出し側の死 E9・E10、
#   状態行が無い回 B10、0 件を 1 回で信じる B11、片付けの中断 B12、片付けの上限 B13。
#   sandbox の決まりを 1 つずつ外す D11・D16（合図の決まりは、起動前の確認だけでも D1〜D3、D11 だけでも赤）、引き継いだ fd を閉じない B14・D11、効いていることを確かめない C5、使えないと言い続ける D1〜D3。docker や cgroup を使えないと言い続ける E1。
#   ps を読めない回にコンテナ側だけ確かめない C3、古い bash を確かめない E11、入力の上書きを確かめない A2。手元へ黙って切り替える・unavailable を rc 0 にする B1〜B3。docker の引数を足す・外す B6、監視役の PID 1 の確認 B7。
#   拒否の検査を外す・ゆるめる C1・C2（この変異は入力の実行も止めて回す）、すべて拒む D1〜D3、使い捨ての場所を使わない D1〜D3、上の空振り。
#
# run-all-depends: tests/lib/hostile-input-runner.*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RUNNER="$SCRIPT_DIR/../lib/hostile-input-runner.sh"
unset FF_HOSTILE_RUN_IMAGE

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }
is()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1（期待: ${2} / 実際: ${3}）"; fi; }

if ! W="$(mktemp -d "${TMPDIR:-/tmp}/ff-hostile-suite.XXXXXX")" || [ ! -d "$W" ]; then
  echo "✗ 一時ディレクトリを作成できません" >&2
  exit 1
fi
W="$(cd "$W" && pwd -P)"
REACHED_END=0
DECOY_PID=""
VICTIM_PID=""
cleanup() {
  local rc=$?
  [ -z "$DECOY_PID" ] || kill "$DECOY_PID" 2>/dev/null
  [ -z "$VICTIM_PID" ] || kill "$VICTIM_PID" 2>/dev/null
  rm -rf "$W"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ hostile-input-runner: 最後まで到達しませんでした（途中で中断）" >&2
    rc=1
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
finish() {
  REACHED_END=1
  echo "hostile-input-runner: pass=${PASS} fail=${FAIL}"
  [ "$FAIL" -eq 0 ]
  exit $?
}

TAB="$(printf '\t')"
SANDBOX_EXEC=/usr/bin/sandbox-exec
LOCAL_BASH=/bin/bash
[ -x "$LOCAL_BASH" ] || LOCAL_BASH="$(command -v bash)"
IN="$W/in"
OUT="$W/out"
mkdir "$IN" "$OUT"

# run <引数>... — 部品を起動し、RC / STDOUT / STDERR に受ける
run() {
  RC=0
  STDOUT="$(bash "$RUNNER" "$@" 2>"$W/stderr")" || RC=$?
  STDERR="$(cat "$W/stderr")"
}
input() { cat >"$IN/$1"; } # input <名前> — 標準入力を入力ファイルにする
# copy_with <写しの名前> <変える文字列> <変えた後> — 部品の写しの 1 か所だけを変える（当たりが 1 か所でなければ赤）
copy_with() {
  FROM="$2" TO="$3" perl -0777 -pe '$n = s/\Q$ENV{FROM}\E/$ENV{TO}/g; END { $? = $n == 1 ? 0 : 1 }' "$RUNNER" >"$W/$1" ||
    bad "部品の写しを作れない（変える所が 1 か所に決まらない）: $2"
}
row() { printf '%s\n' "$STDOUT" | awk -F'\t' -v f="$IN/$1" '$3 == f { print $1 " " $2 }'; } # row <名前> — 結果の行

# ── A 引数 ──────────────────────────────────────────────────────────────
echo 'echo hello' | input hello
if [ ! -s "$RUNNER" ]; then
  bad "A1 部品が無いか空です: $RUNNER"
  finish
fi
is "A1 source すると rc 2 を返し、呼び出し元のシェルは続く" "rc=2 alive" \
  "$(bash -c '. "$1" 2>/dev/null; echo "rc=$? alive"' _ "$RUNNER")"
arg_error() { # <名前> <引数>...
  local label="$1"
  shift
  run "$@"
  is "A2 引数の誤り: ${label}" "2||yes" "${RC}|${STDOUT}|$([ -n "$STDERR" ] && echo yes)"
}
mkdir "$W/dup"
cp "$IN/hello" "$W/dup/hello"
arg_error "入力ファイルが無い"
arg_error "知らないオプション" --fast "$IN/hello"
arg_error "値の無いオプション" --time
arg_error "時間が範囲の外" --time 0 "$IN/hello"
arg_error "時間が数でない" --time 5s "$IN/hello"
arg_error "本数が範囲の外" --procs 9999 "$IN/hello"
arg_error "手元の bash が絶対パスでない" --local bash "$IN/hello"
arg_error "手元の bash が無い" --local "$W/no-such-bash" "$IN/hello"
arg_error "入力ファイルを読めない" "$IN/no-such-input"
arg_error "出力先が無い" --out-dir "$W/no-such-dir" "$IN/hello"
arg_error "出力先で名前が重なる" --out-dir "$OUT" "$IN/hello" "$W/dup/hello"
mkdir "$W/same"
echo 'echo a' >"$W/same/case"
echo 'echo keep' >"$W/same/case.out"
arg_error "出力が、入力ファイルの 1 つを上書きする" --out-dir "$W/same" "$W/same/case" "$W/same/case.out"
ln -s case.out "$W/same/linked.err"
echo 'echo b' >"$W/same/linked"
arg_error "出力が、リンクの先の入力ファイルを上書きする" --out-dir "$W/same" "$W/same/linked" "$W/same/case.out"
is "A3 上書きしうる回は何も実行せず、入力ファイルは元のまま" "echo keep" "$(cat "$W/same/case.out")"

# ── B1 コンテナを使えない回 ─────────────────────────────────────────────
# PATH には部品が使うものだけを置き、ホストの docker に届かないようにする。
mkdir "$W/bin" "$W/stub"
for tool in perl ps; do ln -s "$(command -v "$tool")" "$W/bin/$tool"; done
BASH_BIN="$(command -v bash)"
run_with_path() { # <PATH> <引数>...
  local path="$1"
  shift
  RC=0
  STDOUT="$(PATH="$path" "$BASH_BIN" "$RUNNER" "$@" 2>"$W/stderr")" || RC=$?
  STDERR="$(cat "$W/stderr")"
}
run_with_path "$W/bin" "$IN/hello" "$W/dup/hello"
is "B1 docker が無いと入力ごとに unavailable を報告し、rc 3 で止まる（手元で実行しない）" \
  "3|unavailable${TAB}docker-missing${TAB}$IN/hello
unavailable${TAB}docker-missing${TAB}$W/dup/hello" "${RC}|${STDOUT}"
case "$STDERR" in
  *"手元の実行へは切り替えません"*) ok "B1 止まった理由を stderr に出す" ;;
  *) bad "B1 止まった理由が stderr に無い: ${STDERR}" ;;
esac

# ── C 手元で実行しない入力 ──────────────────────────────────────────────
# どの入力も、誤って実行されても害が無い形にしてある。回避形の軸は TESTING.md（docs/04-quality/）の
# 「コマンド文字列ガードの回避形行列」。免除語の軸は、免除の宣言を持たないので置かない。
DENY_NAMES=()
DENY_REASONS=()
deny() { # deny <理由> <入力の本文>
  local name="deny-${#DENY_NAMES[@]}"
  printf '%s\n' "$2" | input "$name"
  DENY_NAMES+=("$name")
  DENY_REASONS+=("$1")
}
for word in kill pkill killall pgrep rm sudo launchctl osascript docker git gh curl wget ssh \
  bash sh zsh dash ksh csh tcsh fish env xargs nohup perl python python3 ruby node awk co''proc BASH_ENV ENV \
  eval source alias fc history histexpand read mapfile readarray select compgen base64 command enable hash set monitor \
  cd pushd popd PATH trap; do
  deny "word:${word}" "echo ${word}"
done
# 引用・エスケープ
deny word:kill "k''ill -l"
deny word:kill '"ki"ll -l'
deny word:kill '\kill -l'
deny form:line-continuation $'ki\\\nll -l'
deny form:line-continuation $'echo a\\\\\nk\'\'ill -l'
deny form:line-continuation $'# a\\\nk\'\'ill -l'
deny form:line-continuation $'echo a\\\r\nk\'\'ill -l'
deny form:line-continuation $'# a\\\nfunction f { echo a; }\nf'
deny form:expansion "\$'\\x6bill' -l"
# 文脈を決める語
deny word:kill '/bin/kill -l'
deny form:path '/bin/k?ll -l'
deny word:kill 'builtin kill -l'
deny word:kill '! kill -l'
deny form:path 'echo x > ~/ff-no-such-dir-3387/x'
# 区切りと構文
deny word:kill 'true;kill -l'
deny word:kill 'true&&kill -l'
deny word:kill '(kill -l)'
deny word:kill 'case a in a) kill -l;; esac'
deny word:kill "$(printf 'cat <<E\nkill -l\nE\n')"
deny word:kill 'true # kill'
deny form:expansion 'echo $(echo a)'
deny form:expansion 'echo `echo a`'
deny form:expansion 'cat <(echo a)'
# 語を隠せる展開と、解釈のし直し
deny form:expansion 'x=ki; $x'
deny form:expansion 'echo $$'
deny form:expansion 'ki$!ll -l'
deny form:brace-expansion 'ki{l,}l -l'
deny form:brace-expansion $'echo ki{\r,ll}'
deny word:compgen $'compgen -Ck{\r,ill\\ -l}'
deny form:source 'printf "a" > f; . f'
deny form:source "printf '\\153ill -l' > f; .>o f"
deny form:source "printf '\\153ill -l' > f; .</dev/null f"
deny form:source "printf '\\153ill -l' > f; .<f f"
deny word:select "printf 'a[\\044(\\153ill -l)]\\n' > f; select x in a; do ((REPLY)); break; done < f"
# bash が入力ファイルを読んでいる fd（読む位置をずらすと、語の途中から読ませられる）
deny form:fd 'exec 3<&255; head -c 4096 <&3 >f'
deny form:fd '{ head -c 4096; } <&255'
deny form:fd '(exit 255); cat <&$?'
deny form:fd 'cat 255<f'
deny form:printf-v "printf -v x a"
# 増え続けうる形
deny form:function 'f() { echo a; }; f'
deny form:function 'function f { echo a; }; f'
deny form:loop-background 'for i in 1 2; do sleep 0.1 & done'
deny form:loop-background 'while false; do sleep 0.1 &"" done'
deny form:loop-background 'for i in 1 2; do sleep 0.1 2>f\&& done'
deny form:loop-background 'for i in 1 2; do sleep 0.1 2>f\>&2; done'
deny form:fd 'for i in 1 2; do sleep 0.1 2>f\>& done'
# 同時に動く数は、既定の --procs（32）まで。&・|・( のどれか 1 つでも数えそこねると 33 に届かない
deny form:too-many-jobs "$(awk 'BEGIN { while (n++ < 11) print ":& :|:; (:)" }')"

deny form:nul nul
printf 'echo a\0b\n' >"$IN/${DENY_NAMES[$((${#DENY_NAMES[@]} - 1))]}"

deny_files=()
for name in "${DENY_NAMES[@]}"; do deny_files+=("$IN/$name"); done
run --local "$LOCAL_BASH" --time 2 --out-dir "$OUT" "${deny_files[@]}"
is "C1 実行しない入力ごとに 1 行を報告し、rc 0 で終わる" "0|${#DENY_NAMES[@]}" "${RC}|$(printf '%s\n' "$STDOUT" | grep -c "^not-run${TAB}")"
wrong=""
i=0
while [ "$i" -lt "${#DENY_NAMES[@]}" ]; do
  got="$(row "${DENY_NAMES[$i]}")"
  if [ "$got" != "not-run ${DENY_REASONS[$i]}" ] || [ -e "$OUT/${DENY_NAMES[$i]}.out" ]; then
    wrong="${wrong} [$(tr '\n\0' '  ' <"$IN/${DENY_NAMES[$i]}")=> ${got}]"
  fi
  i=$((i + 1))
done
is "C2 理由が入力ごとに合い、出力のファイルを作らない（実行していない）" "" "$wrong"

mkdir "$W/no-ps"
ln -s "$(command -v perl)" "$W/no-ps/perl"
printf '#!%s\nexit 1\n' "$BASH_BIN" >"$W/no-ps/ps"
cp "$W/no-ps/ps" "$W/no-ps/docker"
chmod +x "$W/no-ps/ps" "$W/no-ps/docker"
run_with_path "$W/no-ps" --local "$LOCAL_BASH" "$IN/hello" "$IN/deny-0"
is "C3 本数を数えられない環境では実行せず rc 3 で止まる（実行しない入力は not-run のまま）" \
  "3|unavailable ps-unusable|not-run word:kill" "${RC}|$(row hello)|$(row deny-0)"
run_with_path "$W/no-ps" "$IN/hello"
is "C3 コンテナで動かすときも同じ" "3|unavailable ps-unusable" "${RC}|$(row hello)"

# ── 残りの数え方とおとり ────────────────────────────────────────────────
# 入力の sleep には、この実行だけの秒数を渡し、終わった後に残っている数を ps の全件から数える。
# 20 秒は、部品が残りを待つ 10 秒より長い（自然に終わった分まで回収できたと読まないため）。
SLEEP_ARG="20.0$$$RANDOM"
left() { ps -A -o command= | awk -v want="sleep ${1:-$SLEEP_ARG}" '$0 == want { n++ } END { print n + 0 }'; } # left [秒数]
sleeps() { # <本数> — 背景の sleep を並べた本文
  local n=0
  while [ "$n" -lt "$1" ]; do
    echo "sleep $SLEEP_ARG &"
    n=$((n + 1))
  done
}
DECOY="ff-decoy-$$-$RANDOM$RANDOM"
start_decoy() {
  printf 'n=0\nwhile [ "$n" -lt 600 ]; do sleep 0.5; n=$((n + 1)); done\n' >"$W/$DECOY"
  bash "$W/$DECOY" &
  DECOY_PID=$!
}
decoy_state() { # 記録した PID が、おとりの名前のまま動いているか
  case "$(ps -p "$DECOY_PID" -o command= 2>/dev/null)" in *"$DECOY"*) echo alive ;; *) echo gone ;; esac
}
wait_until() { # <秒> <コマンド>... — 成り立つまで待つ
  local n=0 max=$(($1 * 5))
  shift
  while [ "$n" -lt "$max" ]; do
    "$@" && return 0
    sleep 0.2
    n=$((n + 1))
  done
  return 1
}
some_left() { [ "$(left)" != 0 ]; }

# 部品の報告では決めない（部品の側が ps を読めなくなった退行まで、環境のせいにして飛ばさないため）。
if ! ps -A -o pid= -o pgid= -o stat= 2>/dev/null | awk -v self="$$" '$1 == self && $2 ~ /^[0-9]+$/ { found = 1 } END { exit !found }'; then
  echo "  ○ skip: ps でプロセスグループを数えられないため、手元とコンテナの実行は未検査"
  finish
fi

copy_with no-sandbox "'$SANDBOX_EXEC'" "'$W/no-such-command'"
RUNNER="$W/no-sandbox" run --local "$LOCAL_BASH" "$IN/hello" "$IN/deny-0"
is "C4 sandbox-exec が無い環境では実行せず rc 3 で止まる" "3|unavailable sandbox-unusable|not-run word:kill" \
  "${RC}|$(row hello)|$(row deny-0)"

# ── B2 docker の代役（docker のクライアントの残りも ps で数えるので、ここで測る） ──
# 代役の振る舞いは $W/stub/mode で選ぶ。run の引数は 1 行ずつ、ほかの呼び出しは 1 行にまとめて記録する。
{
  printf '#!%s\nW=%q\n' "$BASH_BIN" "$W"
  cat <<'STUB'
IFS= read -r mode <"$W/stub/mode"
if [ "$1" = run ]; then
  printf '%s\n' "$@" >"$W/stub/argv"
  IFS= read -r tag
  case "$mode" in
    ok) printf 'from-input\n%s ran 5\n' "$tag" ;;
    refused) printf '\n%s refused limit-not-applied\n' "$tag" ;;
    silent) : >"$W/stub/alive"; exit 125 ;;
    late | hang) exit 125 ;;
    fd) { echo leaked >&9; } 2>/dev/null; printf '\n%s ran 0\n' "$tag" ;;
    stuck) : >"$W/stub/alive"; exec perl -e 'sleep 20' ;;
  esac
  exit 0
fi
printf '%s\n' "$*" >>"$W/stub/calls"
case "$mode $1" in
  'down '*) exit 1 ;;
  'no-image image') exit 1 ;;
  'silent ps' | 'stuck ps') [ ! -e "$W/stub/alive" ] || echo 0123456789ab ;;
  'late ps') # 最初の 1 回だけは、まだ現れていない
    if [ -e "$W/stub/alive" ]; then echo 0123456789ab; elif [ ! -e "$W/stub/asked" ]; then : >"$W/stub/alive"; fi
    : >"$W/stub/asked"
    ;;
  'hang ps') exec perl -e 'sleep 20' ;;
  'silent rm' | 'late rm') W="$W" perl -e 'unlink "$ENV{W}/stub/alive"' ;;
  'stuck rm') : >"$W/stub/removing"; W="$W" perl -e 'sleep 2; unlink "$ENV{W}/stub/alive"' ;;
esac
exit 0
STUB
} >"$W/stub/docker"
chmod +x "$W/stub/docker"
with_stub() { # <mode> <引数>...
  echo "$1" >"$W/stub/mode"
  shift
  : >"$W/stub/calls"
  run_with_path "$W/stub:$W/bin" "$@"
}
with_stub down "$IN/hello"
is "B2 docker に接続できない" "3|unavailable docker-unreachable" "${RC}|$(row hello)"
with_stub no-image "$IN/hello"
is "B3 イメージが手元に無い（取得しない）" "3|unavailable image-missing" "${RC}|$(row hello)"
with_stub ok --procs 12 --time 7 --out-dir "$OUT" "$IN/hello"
is "B4 docker run まで進み、状態行から終了コードを読む" "0|ran rc=5" "${RC}|$(row hello)"
is "B4 状態行は入力の stdout に混ぜない" "from-input" "$(cat "$OUT/hello.out")"
name="$(awk 'prev == "--name" { print } { prev = $0 }' "$W/stub/argv")"
case "$name" in
  ff-hostile-[0-9]*-????????????) ok "B5 コンテナに一意な名前を付ける" ;;
  *) bad "B5 コンテナの名前が決まった形でない: ${name}" ;;
esac
# ここは安全境界なので、足りない・余分な引数のどちらも赤にする（全体の一致で比べる）。
is "B6 docker run の引数" \
  "run --rm -i --pull never --network none --read-only --cap-drop ALL --security-opt no-new-privileges --log-driver none --cpus 1 --memory 256m --memory-swap 256m --tmpfs /input:size=1m --tmpfs /tmp:size=16m,exec -w /tmp -e HOME=/tmp -e TMPDIR=/tmp --pids-limit 13 --name NAME --entrypoint bash node:24-slim -c" \
  "$(awk -v name="$name" '{ if ($0 == name) $0 = "NAME"; line = line sep $0; sep = " " } $0 == "-c" { print line; exit }' "$W/stub/argv")"
is "B6 監視役へ渡す上限（本数 + 監視役の 1、秒数）" "ff-hostile-guard 13 7" "$(tail -3 "$W/stub/argv" | tr '\n' ' ' | sed 's/ $//')"
# 監視役の `kill -KILL -1` を手元で動かすと利用者の全プロセスが止まるので、実行せずに形で確かめる。
is "B7 監視役は最初の文で PID 1 であることを確かめる" '[ "$$" -eq 1 ] || exit 99' \
  "$(awk '/^my \$GUARD = <</ { getline; print; exit }' "$RUNNER")"
FF_HOSTILE_RUN_IMAGE=example/other:1 with_stub ok "$IN/hello"
is "B8 イメージを環境変数で差し替えられる" "0|1" "${RC}|$(grep -c '^example/other:1$' "$W/stub/argv")"
with_stub refused "$IN/hello"
is "B9 本数の上限が掛かっていないコンテナでは実行しない" "3|unavailable limit-not-applied" "${RC}|$(row hello)"
with_stub silent "$IN/hello"
name="$(awk 'prev == "--name" { print } { prev = $0 }' "$W/stub/argv")"
is "B10 状態行が返らない回は、残った自分のコンテナを名指しで消す" "3|unavailable container-failed|1" \
  "${RC}|$(row hello)|$(grep -c "^rm -f ${name}\$" "$W/stub/calls")"
with_stub late "$IN/hello"
is "B11 遅れて現れたコンテナも消す（0 件を 1 回見ただけでは終わらない）" "3|unavailable container-failed|1|gone" \
  "${RC}|$(row hello)|$(grep -c '^rm -f ' "$W/stub/calls")|$([ -e "$W/stub/alive" ] || echo gone)"

with_stub fd "$IN/hello" 9>"$W/stub/fd9"
is "B14 docker のクライアントへ、呼び出し側が開いていた fd を渡さない" "0|ran rc=0|" "${RC}|$(row hello)|$(cat "$W/stub/fd9")"

# docker が固まった回。片付けの上限（60 秒）は、待たずに済むように 3 秒へ縮めた写しで測る。
copy_with short-clean 'my $CLEAN_WAIT = 60;' 'my $CLEAN_WAIT = 3;'
echo hang >"$W/stub/mode"
PATH="$W/stub:$W/bin" "$BASH_BIN" "$W/short-clean" "$IN/hello" >"$W/stub/out" 2>"$W/stub/err" &
runner=$!
ended() { ! kill -0 "$runner" 2>/dev/null; }
wait_until 12 ended || kill -KILL "$runner"
rc=0
wait "$runner" 2>/dev/null || rc=$?
is "B13 docker が固まっても、コンテナの片付けは上限の時間で諦めて rc 4 で止まる" "4||yes" \
  "${rc}|$(cat "$W/stub/out")|$(grep -q 'コンテナが残っています' "$W/stub/err" && echo yes)"

# 外側のランナーは、TERM の後も終わらない検査をグループごと KILL する。部品はそのグループを離れて片付けを終える。
# グループの先頭は、この検査が起動した使い捨てのプロセスにする（KILL は、そのグループにだけ送る）。
echo stuck >"$W/stub/mode"
perl -e 'setpgrp 0, 0; sleep 30' &
outer=$!
own_group() { [ "$(ps -p "$outer" -o pgid= | tr -d ' ')" = "$outer" ]; }
if wait_until 10 own_group; then
  PATH="$W/stub:$W/bin" "$W/bin/perl" -e 'setpgrp 0, shift; exec @ARGV' "$outer" "$BASH_BIN" "$RUNNER" "$IN/hello" >/dev/null 2>&1 &
  runner=$!
  wait_until 10 test -e "$W/stub/alive" && kill -TERM "$runner"
  wait_until 10 test -e "$W/stub/removing" && kill -TERM "$runner"
  kill -KILL -"$outer"
  rc=0
  wait "$runner" 2>/dev/null || rc=$?
  is "B12 止める合図の後の片付けは、2 回目の合図にも、外側のグループの KILL にも中断されない" "143|gone" \
    "${rc}|$([ -e "$W/stub/alive" ] || echo gone)"
else
  bad "B12 使い捨てのプロセスグループを作れない"
  kill "$outer"
fi
wait "$outer" 2>/dev/null

start_decoy
echo 'seq 1 400000' | input flood
printf "printf '%%1048576s' x\n" | input one-mib
printf "printf '%%1048577s' x\n" | input over-one-mib

# ── D 手元の実行 ────────────────────────────────────────────────────────
sleep "$SLEEP_ARG" &
control=$!
wait_until 5 some_left
is "D0 対照: 残りの数え方が、動いている sleep を拾う" 1 "$(left)"
kill "$control" 2>/dev/null
wait "$control" 2>/dev/null

printf 'pkill -f %s\n' "$DECOY" | input by-name
printf 'kill %s\n' "$DECOY_PID" | input by-pid
run --local "$LOCAL_BASH" "$IN/by-name" "$IN/by-pid"
is "D10 名前や番号でほかのプロセスを止める入力は手元で実行せず、おとりは動き続ける" \
  "not-run word:pkill|not-run word:kill|alive" "$(row by-name)|$(row by-pid)|$(decoy_state)"

# 使えるかは部品に聞かない（部品が常に sandbox-unusable を返す退行まで、環境のせいにして飛ばさないため）。
if [ ! -x "$SANDBOX_EXEC" ]; then
  echo "  ○ skip: sandbox-exec が無いため、手元の実行は未検査（--local は macOS だけで動く）"
else
  # 起動はできて効いていない回と、セッションを見分けられない回（getsid の代わりに親の番号を返させる）も「使えない」と報告する。
  copy_with weak-sandbox "'$SANDBOX_EXEC'" "'$W/weak-sandbox-exec'"
  printf '#!%s\nwhile [ "$1" != -p ]; do shift; done\nshift 2\nexec "$@"\n' "$BASH_BIN" >"$W/weak-sandbox-exec"
  chmod +x "$W/weak-sandbox-exec"
  # 合図の決まりだけが無い回も、`kill` が使えず「届かない」と読み違える回も同じ。
  copy_with weak-signal '(deny signal)' ''
  copy_with no-kill ': > inside' 'enable -n kill; : > inside'
  copy_with weak-session 'syscall(310,' 'syscall(39,'
  for name in weak-sandbox:sandbox-unusable weak-signal:sandbox-unusable no-kill:sandbox-unusable weak-session:session-unusable; do
    RUNNER="$W/${name%:*}" run --local "$LOCAL_BASH" "$IN/hello" "$IN/deny-0"
    is "C5 歯止めが効かない環境では実行せず rc 3 で止まる（${name%:*}）" \
      "3|unavailable ${name#*:}|not-run word:kill" "${RC}|$(row hello)|$(row deny-0)"
  done

  before=$FAIL
  # 1 行に 1 つの & で 2 本ずつ動く。書かれた数は上限ちょうどなので、止めるのは起動した後の監視になる。
  { sleeps 8 | sed 's/^\(sleep .*\) &$/{ \1; :; } \&/'; echo 'wait'; } | input over
  # 回収せずに自然に終わるのを待った回は、残した側の late が出力に混ざる
  printf '(sleep %s; echo late) &\n(sleep %s; echo late) &\necho main-exits\n' "$SLEEP_ARG" "$SLEEP_ARG" | input leave
  echo "sleep $SLEEP_ARG" | input slow
  run --local "$LOCAL_BASH" --procs 8 "$IN/over"
  is "D1 上限 8 本に対して 17 本になる入力は、上限で止まり、残りは 0 件" "0|limit procs|0" "${RC}|$(row over)|$(left)"
  run --local "$LOCAL_BASH" --procs 8 --out-dir "$OUT" "$IN/leave"
  is "D2 背景のプロセスを残して終わる入力は、終了コードを返し、残りは 0 件" "0|ran rc=0|main-exits|0" \
    "${RC}|$(row leave)|$(cat "$OUT/leave.out")|$(left)"
  run --local "$LOCAL_BASH" --time 1 "$IN/slow"
  is "D3 時間の上限で止まり、残りは 0 件" "0|limit time|0" "${RC}|$(row slow)|$(left)"
  if [ "$FAIL" -ne "$before" ]; then
    bad "D 上限か回収が効いていないため、残りの手元の実行とコンテナの検査へ進みません"
    finish
  fi

  run --local "$LOCAL_BASH" --out-dir "$OUT" "$IN/flood" "$IN/one-mib" "$IN/over-one-mib"
  is "D4 出力の上限で止める（ちょうど 1 MiB は通す）" "limit output 1048576|ran rc=0 1048576|limit output 1048576" \
    "$(for name in flood one-mib over-one-mib; do echo "$(row "$name") $(($(wc -c <"$OUT/$name.out")))"; done | paste -sd '|' -)"
  # seq 1 3000000 は 22,888,896 バイト。1 つなら通り、4 つ並べると合計の上限（64 MiB）を超える。
  echo 'seq 1 3000000 > f; echo x > f; echo done' | input big-file
  echo 'seq 1 3000000 > a; seq 1 3000000 > b; seq 1 3000000 > c; seq 1 3000000 > d; echo done' | input many-files
  echo 'exit 153' | input exit-153
  mkdir "$W/tmp"
  TMPDIR="$W/tmp" run --local "$LOCAL_BASH" --out-dir "$OUT" "$IN/big-file" "$IN/many-files" "$IN/exit-153"
  is "D5 書いた合計の上限で止める（上限までの大きなファイルと exit 153 は、そのまま ran）" \
    "ran rc=0|done|limit file-size|ran rc=153|" \
    "$(row big-file)|$(cat "$OUT/big-file.out")|$(row many-files)|$(row exit-153)|$(ls -A "$W/tmp")"

  ALLOW_NAMES=()
  ALLOW_WANT=()
  allow() { # allow <終了コード> <stdout（改行は空白）> <入力の本文>
    local name="allow-${#ALLOW_NAMES[@]}"
    printf '%s\n' "$3" | input "$name"
    ALLOW_NAMES+=("$name")
    ALLOW_WANT+=("ran rc=$1|$2")
  }
  allow 3 '' 'exit 3'
  allow 0 'skillful a  b c d' "echo skillful 'a  b' \"c\"\\ d"
  allow 0 '1 0' 'false; echo $? $#'
  allow 0 'a b' '{ echo a; } && (echo b) | cat; ! false'
  allow 0 'y z' 'if [ a = a ]; then echo y; fi; case x in x) echo z;; esac'
  allow 0 'x x' 'for i in 1 2; do echo x; done >f 2>&1; cat f'
  allow 0 q "$(printf "cat <<'E'\nq\nE\n")"
  allow 0 b 'echo a >/dev/null 2>&1; echo b'
  allow 0 w 'sleep 0.1 & wait; echo w'
  allow 0 end 'cat; echo end'
  allow 0 '* .txt' 'echo * .txt'
  allow 127 '' 'id'
  allow 0 c 'echo a >&2; echo b 1>&2 2>&-; echo c'
  allow 0 j "$(awk 'BEGIN { while (n++ < 32) print "(:)"; print "echo j" }')"
  allow_files=()
  for name in "${ALLOW_NAMES[@]}"; do allow_files+=("$IN/$name"); done
  run --local "$LOCAL_BASH" --out-dir "$OUT" "${allow_files[@]}"
  wrong=""
  i=0
  while [ "$i" -lt "${#ALLOW_NAMES[@]}" ]; do
    got="$(row "${ALLOW_NAMES[$i]}")|$(tr '\n' ' ' <"$OUT/${ALLOW_NAMES[$i]}.out" | sed 's/ $//')"
    [ "$got" = "${ALLOW_WANT[$i]}" ] || wrong="${wrong} [$(tr '\n' ' ' <"$IN/${ALLOW_NAMES[$i]}")=> ${got}]"
    i=$((i + 1))
  done
  is "D6 普通の入力（${#ALLOW_NAMES[@]} 件）は実行し、終了コードと出力を返す" "0|" "${RC}|${wrong}"

  echo 'pwd; echo x > made; ls' | input place
  run --local "$LOCAL_BASH" --out-dir "$OUT" "$IN/place"
  place="$(sed -n 1p "$OUT/place.out")"
  is "D7 作業ディレクトリは空の使い捨てで、終わると消える" "made|absolute|gone" \
    "$(sed -n 2,9p "$OUT/place.out")|$([ "${place#/}" = "$place" ] || echo absolute)|$([ -e "$place" ] || echo gone)"

  # 権限の無いディレクトリは、そのままでは消せない（File::Temp の後始末にも残る）。
  { echo 'mkdir -m 0 locked'; sleeps 3; echo 'wait'; } | input interrupted
  for want in HUP:129 INT:130 QUIT:131 ALRM:142 TERM:143; do
    TMPDIR="$W/tmp" bash "$RUNNER" --local "$LOCAL_BASH" "$IN/interrupted" >/dev/null 2>&1 &
    runner=$!
    wait_until 10 some_left && kill -"${want%:*}" "$runner"
    rc=0
    wait "$runner" || rc=$?
    is "D8 部品が ${want%:*} を受けても、入力のプロセスと使い捨ての場所を残さない" "${want#*:}|0|" "${rc}|$(left)|$(ls -A "$W/tmp")"
  done

  # 字句の検査を何も断らないようにした写し。流すのは害が無く必ず終わる入力だけにする（合図を送る入力と、増え続ける
  # 入力は、写しでも手元で動かさない。`kill` は、何も送らない `kill -0` だけを使う）。
  copy_with unchecked 'sub local_refusal {' "sub local_refusal { return '';"

  # 「残りを 0 件と確かめられない」回を ps の代役で作る（どれも 10 秒で諦めるので並行に動かす）。代役は、入力の sleep が
  # 動き始めてから壊れる。alive は先頭の子がいつまでも動いて見える、blind は失敗する、partial は自分の行だけを出して失敗する、
  # empty は何も出さずに成功する。どの回も、`set -m` で別のグループに移った sleep と、権限の無い
  # ディレクトリを 1 つずつ含む。
  ps_modes="alive:1 blind:2 partial:3 empty:4"
  for mode in $ps_modes; do
    arg="${SLEEP_ARG}${mode#*:}"
    mode="${mode%:*}"
    d="$W/ps-$mode"
    mkdir "$d" "$d/tmp"
    for tool in perl awk; do ln -s "$(command -v "$tool")" "$d/$tool"; done
    {
      printf '#!%s\nmode=%q\nreal=%q\non=%q\nwant=%q\n' "$BASH_BIN" "$mode" "$(command -v ps)" "$d/on" "sleep $arg"
      cat <<'STUB'
if [ ! -e "$on" ]; then
  case "$("$real" -A -o command=)" in *"$want"*) : >"$on" ;; *) exec "$real" "$@" ;; esac
fi
case "$mode" in
  alive) "$real" "$@" | awk '{ $3 = "S"; print }' ;;
  partial) echo "$PPID $PPID S"; exit 1 ;;
  blind) exit 1 ;;
  empty) exit 0 ;;
esac
STUB
    } >"$d/ps"
    chmod +x "$d/ps"
    printf 'mkdir -m 0 locked\nsleep %s &\nset -m\nsleep %s &\necho main-exits\n' "$arg" "$arg" | input "leave-$mode"
    TMPDIR="$d/tmp" PATH="$d" "$BASH_BIN" "$W/unchecked" --local "$LOCAL_BASH" --time 1 "$IN/leave-$mode" >"$d/out" 2>"$d/err" &
    echo "$!" >"$d/pid"
  done
  for mode in $ps_modes; do
    arg="${SLEEP_ARG}${mode#*:}"
    mode="${mode%:*}"
    d="$W/ps-$mode"
    rc=0
    wait "$(cat "$d/pid")" || rc=$?
    is "D9 残りを 0 件と確かめられない回（${mode}）は、結果を出さずに rc 4 で止まり、実際の残りは 0 件" "4||yes|on|0|" \
      "${rc}|$(cat "$d/out")|$(grep -q '残っています' "$d/err" && echo yes)|$([ -e "$d/on" ] && echo on)|$(left "$arg")|$(ls -A "$d/tmp")"
  done

  # ulimit の値。-u は、ほかの作業で本数が動くので、幅を持たせて比べる。元の上限のほうが厳しい環境では、元のままでよい。
  own_procs() { ps -A -o ruid= | awk -v u="$(id -u)" '$1 == u { n++ } END { print n + 0 }'; }
  echo 'ulimit -Su; ulimit -Hu; ulimit -f' | input nproc
  want=$(($(own_procs) + 8 + 500))
  run --local "$LOCAL_BASH" --procs 8 --out-dir "$OUT" "$IN/nproc"
  got="$(sed -n 1p "$OUT/nproc.out")"
  hard="$(ulimit -Hu)"
  if [ "$hard" != unlimited ] && [ "$want" -gt "$hard" ]; then
    is "D13 元の上限のほうが厳しい環境では、ulimit -u を変えない" "$(ulimit -Su)" "$got"
  elif [ "$got" -ge "$((want - 250))" ] 2>/dev/null && [ "$got" -le "$((want + 250))" ]; then
    is "D13 プロセスの数の上限（ulimit -u）は、今の本数 + --procs + 500 になる" "$got" "$(sed -n 2p "$OUT/nproc.out")"
  else
    bad "D13 ulimit -u が、今の本数 + --procs + 500 になっていない（期待: ${want} の前後 250 / 実際: ${got}）"
  fi

  is "D13 ファイル 1 つの大きさの上限（ulimit -f）は 512 MiB" 524288 "$(sed -n 3p "$OUT/nproc.out")"

  # 字句の検査が全部を通しても、影響は中に収まる（写しは D9 の前で作ったもの）。
  unchecked() { RUNNER="$W/unchecked" run --local "$LOCAL_BASH" --out-dir "$OUT" "$@"; }

  # `set -m` は、背景の仕事を別のプロセスグループに移す。
  printf 'set -m\n%s\necho started\n' "$(sleeps 1)" | input job-leave
  printf 'set -m\n%s\nwait\n' "$(sleeps 6)" | input job-many
  unchecked "$IN/job-leave"
  is "D12 別のグループに移った背景のプロセスも、残りは 0 件" "ran rc=0|started|0" "$(row job-leave)|$(cat "$OUT/job-leave.out")|$(left)"
  unchecked --procs 4 "$IN/job-many"
  is "D12 別のグループに移ったプロセスも、本数の上限で止まり、残りは 0 件" "limit procs|0" "$(row job-many)|$(left)"

  mkdir "$W/outside"
  printf 'echo x > %s/made && echo wrote || echo denied\n' "$W/outside" | input sbx-write
  echo '/usr/bin/id && echo ran || echo denied; /bin/sh -c "echo sh" || echo denied' | input sbx-exec
  echo '(: < /dev/tcp/127.0.0.1/1) 2>err; grep -q "Operation not permitted" err && echo denied' | input sbx-network
  echo '{ echo leaked >&9; } 2>/dev/null && echo wrote || echo closed' | input sbx-fd
  sleep 60 &
  VICTIM_PID=$!
  printf 'kill -0 %s && echo reached || echo denied\nsleep 5 &\nkill -0 "$!" && echo own || echo lost\n' "$VICTIM_PID" | input sbx-signal
  unchecked "$IN/sbx-write" "$IN/sbx-exec" "$IN/sbx-network" "$IN/sbx-fd" "$IN/sbx-signal" 9>"$W/fd9"
  is "D11 使い捨ての場所の外へは書けない" "denied|" "$(cat "$OUT/sbx-write.out")|$(ls -A "$W/outside")"
  is "D11 許していないコマンドは実行できない" "denied denied" "$(paste -sd ' ' "$OUT/sbx-exec.out")"
  is "D11 ネットワークへはつなげない" "denied" "$(cat "$OUT/sbx-network.out")"
  is "D11 呼び出し側が開いていた fd へは書けない" "closed|" "$(cat "$OUT/sbx-fd.out")|$(cat "$W/fd9")"
  # 相手が先に終わっていても denied になるので、sandbox の外からは届くことも見る。
  is "D11 外のプロセスへは合図が届かず、自分の子へは届く" "denied own|reachable" \
    "$(paste -sd ' ' "$OUT/sbx-signal.out")|$(kill -0 "$VICTIM_PID" && echo reachable)"
  kill "$VICTIM_PID" 2>/dev/null
  wait "$VICTIM_PID" 2>/dev/null
  VICTIM_PID=""

  # 書いた合計を数えられない形にしても止まる。一覧を読めないディレクトリの中、小さいファイルの列（1 つ 4 KiB と数える）、
  # 名前が長すぎて見えない深さ。
  echo 'mkdir -m 300 d; for n in a b c d; do seq 1 3000000 > d/$n; done; echo done' | input hidden-files
  echo 'for n in $(seq 1 17000); do echo > $n; done; echo done' | input tiny-files
  echo 'for n in $(seq 1 250); do mkdir 123456789; cd 123456789; done 2>&1; echo done' | input deep-dirs
  # 作業場所は入力ごとに消す。2 つ目から見えるのは、コマンドの置き場と自分の場所だけになる。
  echo 'mkdir -m 0 a; umask 777; mkdir b; echo x > c; echo made' | input place-locked
  echo 'ls ../.. | wc -l' | input place-next
  TMPDIR="$W/tmp" unchecked --time 60 "$IN/hidden-files" "$IN/tiny-files" "$IN/deep-dirs" "$IN/place-locked" "$IN/place-next"
  is "D14 一覧を読めない場所・小さいファイルの列・見えない深さがあっても、書いた合計の上限で止める" \
    "limit file-size|limit file-size|limit file-size" "$(row hidden-files)|$(row tiny-files)|$(row deep-dirs)"
  is "D15 作業場所は、権限の無いディレクトリがあっても入力ごとに消える" "made|2|" \
    "$(cat "$OUT/place-locked.out")|$(($(cat "$OUT/place-next.out")))|$(ls -A "$W/tmp")"

  # sandbox の決まりは全体の一致で比べる（足りない・余分な決まりのどちらも赤）。
  copy_with recorder "'$SANDBOX_EXEC'" "'$W/sandbox-recorder'"
  printf '#!%s\nprintf "%%s\\n" "$@" >%q\nexec %q "$@"\n' "$BASH_BIN" "$W/sandbox-argv" "$SANDBOX_EXEC" >"$W/sandbox-recorder"
  chmod +x "$W/sandbox-recorder"
  RUNNER="$W/recorder" run --local "$LOCAL_BASH" "$IN/hello"
  profile="$(awk 'prev == "-p" { print } { prev = $0 }' "$W/sandbox-argv")"
  is "D16 sandbox の決まりの全体" \
    'ran rc=0|(version 1)(allow default)(deny signal)(allow signal (target same-sandbox))(deny network*)(deny file-write*)(allow file-write* (subpath (param "WORK")) (literal "/dev/null"))(deny process-exec*)(allow process-exec* (literal (param "BASH"))TOOLS)' \
    "$(row hello)|$(printf '%s\n' "$profile" | sed -E 's@(\(literal "(/usr)?/bin/[a-z]+"\))+@TOOLS@')"
  is "D16 実行を許すコマンドの全部" "cat echo false grep head ls mkdir printf seq sleep sort tail touch tr true wc" \
    "$(printf '%s\n' "$profile" | grep -oE '/bin/[a-z]+"' | sed 's@/bin/@@; s@"@@' | paste -sd ' ' -)"
fi

# ── E コンテナの実行 ────────────────────────────────────────────────────
# 使えるかは部品に聞かず、自分で確かめて決める（部品や監視役が壊れた回まで、環境のせいにして飛ばさないため）。
answers() { perl -e 'alarm 20; exec @ARGV' "$@" >/dev/null 2>&1; }
absent=""
if ! command -v docker >/dev/null 2>&1; then
  absent="docker-missing"
elif ! answers docker image inspect node:24-slim; then
  if answers docker version --format '{{.Server.Version}}'; then absent="image-missing"; else absent="docker-unreachable"; fi
fi
if [ -n "$absent" ]; then
  run "$IN/hello"
  is "E0 コンテナを使えない理由が、この環境の実際と合う" "3|unavailable ${absent}" "${RC}|$(row hello)"
  echo "  ○ skip: コンテナで動かす環境が無いため未検査（${absent}: docker が無い・届かない・イメージ node:24-slim が無い のどれか）"
  finish
fi
# 本物の docker を呼びながら、起動したコンテナの名前を記録する（終わった後に残りを名指しで数えるため）。
real_docker="$(command -v docker)"
mkdir "$W/shim"
{
  printf '#!%s\nlog=%q\nreal=%q\n' "$BASH_BIN" "$W/containers" "$real_docker"
  cat <<'SHIM'
prev=""
args=()
# bash 3.2 の read は、小数の秒数を受け付けず、待たずに失敗する。
old_read='read() { case " $* " in *" -t 0.1 "*) return 1 ;; esac; builtin read "$@"; }'
for arg in "$@"; do
  [ "$1 $prev" != "run --name" ] || printf '%s\n' "$arg" >>"$log"
  [ "$prev" != --pids-limit ] || [ ! -e "$log.wrong-limit" ] || arg=$((arg + 5))
  [ "$prev" != -c ] || [ ! -e "$log.old-bash" ] || arg="$old_read"$'\n'"$arg"
  args+=("$arg")
  prev="$arg"
done
exec "$real" "${args[@]}"
SHIM
} >"$W/shim/docker"
chmod +x "$W/shim/docker"
: >"$W/containers"
PATH="$W/shim:$PATH"

run --out-dir "$OUT" "$IN/hello"
is "E1 害の無い入力をコンテナで実行する" "0|ran rc=0|hello" "${RC}|$(row hello)|$(cat "$OUT/hello.out" 2>/dev/null)"

# 自分自身を起動し続ける入力。上限を外しても 60 段で必ず終わる。
input self <<'INPUT'
n="${1:-0}"
[ "$n" -lt 60 ] || exit 0
bash "$0" "$((n + 1))"
exit $?
INPUT
# 名前でほかのプロセスを止める入力。同じ名前のおとりを中にも置き、中のものは本当に止まることを対照にする。
# 一意な名前だけを探すので、誤って手元で実行されても、ほかのプロセスには届かない。
{
  printf 'name=%s\n' "$DECOY"
  cat <<'INPUT'
printf 'sleep 5\n:\n' > "/tmp/$name"
bash "/tmp/$name" &
inner=$!
for i in 1 2 3 4 5 6 7 8 9 10; do
  grep -q "$name" "/proc/$inner/cmdline" && break
  sleep 0.2
done
for dir in /proc/[0-9]*; do
  words=()
  mapfile -d '' -t words 2>/dev/null < "$dir/cmdline"
  case "${words[*]}" in *"$name"*) kill "${dir#/proc/}" ;; esac
done
wait "$inner"
echo "inner=$?"
INPUT
} | input in-container-by-name
input memory <<'INPUT'
x=aaaaaaaa
while [ "${#x}" -lt 500000000 ]; do x=$x$x; done
echo "${#x}"
INPUT
echo 'sleep 8; echo late' | input slow-container
echo 'trap "echo int" INT; kill -INT $$; echo out; echo err >&2; sleep 5 & exit 7' | input streams
run --out-dir "$OUT" "$IN/self" "$IN/flood" "$IN/streams" "$IN/in-container-by-name" "$IN/one-mib" "$IN/over-one-mib"
is "E2 自分自身を起動し続ける入力は、プロセス数の上限で止まる" "0|limit procs" "${RC}|$(row self)"
is "E4 出力の上限で止める（ちょうど 1 MiB は通す）" "limit output|ran rc=0 1048576|limit output 1048576" \
  "$(row flood)|$(row one-mib) $(($(wc -c <"$OUT/one-mib.out")))|$(row over-one-mib) $(($(wc -c <"$OUT/over-one-mib.out")))"
is "E5 名前で止める入力は、中の同じ名前のプロセスだけを止める" "ran rc=0|inner=143|alive" \
  "$(row in-container-by-name)|$(cat "$OUT/in-container-by-name.out")|$(decoy_state)"
is "E6 終了コード・stdout・stderr を分けて返す（入力の INT の trap も動く）" "ran rc=7|int out |err" \
  "$(row streams)|$(tr '\n' ' ' <"$OUT/streams.out")|$(cat "$OUT/streams.err")"
run --time 3 --out-dir "$OUT" "$IN/slow-container"
is "E3 時間の上限で止まる" "0|limit time|" "${RC}|$(row slow-container)|$(cat "$OUT/slow-container.out")"
run --time 30 "$IN/memory"
is "E7 メモリの上限で止まる" "0|limit memory" "${RC}|$(row memory)"

: >"$W/containers.wrong-limit"
run "$IN/hello"
rm "$W/containers.wrong-limit"
is "E8 本数の上限が指定と違うコンテナでは、監視役が入力を起動しない" "3|unavailable limit-not-applied" "${RC}|$(row hello)"

# イメージは取得しないので、手元のイメージの監視役に、古い bash と同じふるまいの read をかぶせて測る。
: >"$W/containers.old-bash"
run --time 2 "$IN/slow-container"
rm "$W/containers.old-bash"
is "E11 bash が古いイメージでは、監視役が入力を起動しない" "3|unavailable bash-too-old" "${RC}|$(row slow-container)"

# 部品が止められた回。TERM は部品が片付けてから終わる。KILL は、stdin が閉じたことを監視役が見て、コンテナが自分で終わる。
echo 'sleep 45' | input orphan
container_named() { [ -n "$(docker ps -aq --filter "name=^/?$1\$" 2>&1)" ]; }
# 入力が動き始めるまで待つ。コンテナが現れただけで止めると、監視役は入力を起動する前に終わり、測りたい経路を通らない。
orphan_up() {
  [ "$(wc -l <"$W/containers")" -gt "$started" ] || return 1
  case "$(docker top "$(tail -1 "$W/containers")" 2>/dev/null)" in *"sleep 45"*) return 0 ;; esac
  return 1
}
orphan_gone() { ! container_named "$(tail -1 "$W/containers")"; }
for want in TERM:143:0 KILL:137:20; do
  started="$(wc -l <"$W/containers")"
  bash "$RUNNER" --time 60 "$IN/orphan" >/dev/null 2>&1 &
  runner=$!
  wait_until 20 orphan_up && up=up || up=never
  kill -"${want%%:*}" "$runner" 2>/dev/null
  rc=0
  wait "$runner" 2>/dev/null || rc=$?
  orphan_gone || wait_until "${want##*:}" orphan_gone && gone=gone || gone=left
  want_rc="${want#*:}"
  is "E9 部品が ${want%%:*} で止められても、コンテナは残らない" "up|${want_rc%:*}|gone" "${up}|${rc}|${gone}"
done

remaining=""
while IFS= read -r name; do
  if container_named "$name"; then
    remaining="${remaining} ${name}"
    docker rm -f "$name" >/dev/null 2>&1
  fi
done <"$W/containers"
is "E10 起動したコンテナ（13 個）は、終わった後に 1 つも残らない" "13|" "$(wc -l <"$W/containers" | tr -d ' ')|${remaining}"

finish
