#!/usr/bin/env bash
# リモートブランチの削除 push が応答を返さない回（Issue `#3333`）を、127.0.0.1 の応答しないサーバーと
# 独立した git fixture で照合する。止まり続けないことと、失敗した後の 3 つの状態を分けること:
#   push-done  消した後に応答だけが届かない → 無いことを確かめて、成功として続ける
#   push-lost  消えていない               → まだ残っていると表示し、失敗にする
#   dark       その後の通信もすべて止まる → 判定できないと表示し、失敗にする（削除済みと読まない）
# split は、push 先が取得元と別の場所の回（push 先を測る）。multi は、push 先が 2 つあり、1 つ目は別の OID へ
# 進んで拒否され、2 つ目は消えずに残り、送信中に push 先の設定が変わる回。push-done は、同じ場所を別の綴りの
# URL で push する。normal は、既定の秒数が push へ届き、フックの中で動く別のリポジトリの ssh の設定
# （core.sshCommand）には勝たない回。
# NS_CASES で回を絞れる（変異の実測用）。
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-$SCRIPT_DIR/../../scripts/merge-cleanup.sh}"
NS_PY="$SCRIPT_DIR/../lib/stalling-git-server.py"
ns_fail() { echo "✗ network-stall: $1" >&2; exit 1; }
[ -f "$TARGET" ] || ns_fail 'script missing'
for ns_tool in python3 jq; do
  command -v "$ns_tool" >/dev/null 2>&1 || ns_fail "$ns_tool missing"
done
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
unset GIT_HTTP_LOW_SPEED_TIME GIT_HTTP_LOW_SPEED_LIMIT GIT_SSH_COMMAND GIT_SSH FF_DELETE_PUSH_SKIP_HOOKS
export no_proxy=127.0.0.1 NO_PROXY=127.0.0.1

NS_STALL=4                        # 応答を待つ秒数（既定の 60 を短くする）
NS_DEADLINE="${NS_DEADLINE:-120}" # これを過ぎたら「止まり続けた」とみなす秒数
NS_TMP="$(mktemp -d)"
NS_SERVER=""
NS_REACHED_END=0
ns_cleanup() {
  local rc=$?
  if [ -n "$NS_SERVER" ]; then
    kill "$NS_SERVER" 2>/dev/null || true
    wait "$NS_SERVER" 2>/dev/null || true
  fi
  rm -rf "$NS_TMP"
  # set -u などで途中で死んだ回は、ここへ来た時点の終了コードが 0 になりうる
  if [ "$rc" -eq 0 ] && [ "$NS_REACHED_END" -ne 1 ]; then
    echo '✗ network-stall: 最後まで到達しませんでした' >&2
    rc=1
  fi
  exit "$rc"
}
trap ns_cleanup EXIT
NS_TMP="$(cd "$NS_TMP" && pwd -P)"
NS_REPO="$NS_TMP/repo"
NS_ORIGIN="$NS_TMP/srv/repos/origin.git"
NS_PUSH="$NS_TMP/srv/repos/push.git"
NS_OTHER="$NS_TMP/other"
mkdir -p "$NS_TMP/bin" "$NS_TMP/srv/repos"
echo normal > "$NS_TMP/srv/mode"
python3 "$NS_PY" serve "$NS_TMP/srv" &
NS_SERVER=$!
until [ -s "$NS_TMP/srv/port" ]; do
  kill -0 "$NS_SERVER" 2>/dev/null || ns_fail 'the server did not start'
  sleep 0.1
done
NS_URL="http://127.0.0.1:$(cat "$NS_TMP/srv/port")"

ff_git_fixture_init "$NS_REPO"
git -C "$NS_REPO" switch -qc develop
mkdir -p "$NS_REPO/.claude/hooks"
# どのフックも、鍵を自分で決めている別のリポジトリへ通信する。使われた ssh の名前を記録する
for ns_ssh in own-ssh ssh; do
  printf '#!/bin/sh\ncase " $* " in *" -G "*) exit 0 ;; esac\necho "used %s" >> "$NS_ENV_LOG"\nexit 1\n' "$ns_ssh" > "$NS_TMP/bin/$ns_ssh"
done
git init -q "$NS_OTHER"
git -C "$NS_OTHER" config core.sshCommand "$NS_TMP/bin/own-ssh"
for ns_hook in pre-merge-cleanup post-branch-cleanup post-merge-cleanup; do
  printf '#!/bin/sh\ngit -C "$NS_OTHER" ls-remote ssh://x.invalid/a >/dev/null 2>&1 || :\n' > "$NS_REPO/.claude/hooks/$ns_hook.sh"
done
chmod +x "$NS_REPO/.claude/hooks/"*.sh
git -C "$NS_REPO" add .claude
git -C "$NS_REPO" commit -qm base
git -C "$NS_REPO" switch -qc feature/done
printf 'done\n' > "$NS_REPO/done.txt"
git -C "$NS_REPO" add done.txt
git -C "$NS_REPO" commit -qm done
NS_OID="$(git -C "$NS_REPO" rev-parse HEAD)"
git -C "$NS_REPO" switch -q develop
git -C "$NS_REPO" merge -q --squash feature/done >/dev/null
git -C "$NS_REPO" commit -qm 'done squashed'
for ns_bare in "$NS_ORIGIN" "$NS_PUSH"; do
  git clone -q --bare "$NS_REPO" "$ns_bare"
  git -C "$ns_bare" config http.receivepack true
done
git init -q --bare "$NS_TMP/srv/repos/empty.git"
git -C "$NS_REPO" remote add origin "$NS_URL/origin.git"

# multi の回は取り残しの一覧を空にする（変わった後の push 先へもう一度送る回を起こさない）
cat > "$NS_TMP/bin/gh" <<'GH'
#!/usr/bin/env bash
if [ "$1 $2" = 'pr view' ]; then
  printf '{"headRefName":"feature/done","headRefOid":"%s","state":"MERGED","baseRefName":"develop","title":"fixture","isCrossRepository":false}\n' "$NS_OID"
elif [[ " $* " = *' --state merged '* && -z "${NS_REPOINT:-}" ]]; then
  printf '[{"headRefName":"feature/done","headRefOid":"%s","isCrossRepository":false,"baseRefName":"develop"}]\n' "$NS_OID"
else
  printf '[]\n'
fi
GH
# 削除 push に届いた環境を記録する。split の回は、push の最中に取得元だけから ref を消す。multi の回は、push 先の設定を変える
cat > "$NS_REPO/.git/hooks/pre-push" <<'HOOK'
#!/bin/sh
printf '%s\n' "push ${GIT_HTTP_LOW_SPEED_TIME-none} ${GIT_HTTP_LOW_SPEED_LIMIT-none} ${GIT_SSH##*/}" >> "$NS_ENV_LOG"
env -u GIT_DIR git -C "$NS_OTHER" ls-remote ssh://x.invalid/a >/dev/null 2>&1 || :
[ -z "${NS_VANISH:-}" ] || env -u GIT_DIR git -C "$NS_VANISH" update-ref -d refs/heads/feature/done
[ -z "${NS_REPOINT:-}" ] || git config --replace-all remote.origin.pushurl "$NS_REPOINT"
HOOK
chmod +x "$NS_TMP/bin/"* "$NS_REPO/.git/hooks/pre-push"
export NS_OID NS_OTHER NS_ENV_LOG="$NS_TMP/env.log"

ns_run() { # <mode> [環境変数=値...]
  local mode="$1"
  shift
  echo normal > "$NS_TMP/srv/mode"
  git -C "$NS_ORIGIN" update-ref refs/heads/feature/done "$NS_OID"
  git -C "$NS_REPO" fetch -q origin
  git -C "$NS_REPO" branch -qf feature/done "$NS_OID"
  git -C "$NS_REPO" branch -q --set-upstream-to=origin/feature/done feature/done
  : > "$NS_ENV_LOG"
  echo "$mode" > "$NS_TMP/srv/mode"
  NS_LOG="$NS_TMP/$mode.log"
  NS_RC=0
  (cd "$NS_REPO" && env PATH="$NS_TMP/bin:$PATH" "$@" python3 "$NS_PY" run "$NS_DEADLINE" bash "$TARGET" 1) > "$NS_LOG" 2>&1 || NS_RC=$?
}
ns_check() { # <ラベル> <説明> <コマンド...>
  local label="$1" what="$2"
  shift 2
  [ "$NS_RC" -ne 124 ] || { tail -5 "$NS_LOG" >&2; ns_fail "${label}: 止まり続けた（${NS_DEADLINE} 秒で打ち切り）"; }
  "$@" || { cat "$NS_LOG" "$NS_ENV_LOG" >&2; ns_fail "${label}: ${what}（rc=${NS_RC}）"; }
}
ns_says() { grep -qF -- "$1" "$NS_LOG"; }
ns_silent() { ! grep -qF -- "$1" "$NS_LOG"; }
ns_has_ref() { git -C "$1" show-ref --verify --quiet refs/heads/feature/done; }
ns_no_ref() { ! ns_has_ref "$1"; }

for ns_case in ${NS_CASES:-normal push-done push-lost dark split multi}; do
  case "$ns_case" in
    normal)
      ns_run normal
      ns_check normal '応答があるのに失敗した' test "$NS_RC" -eq 0
      ns_check normal 'ref が残っている' ns_no_ref "$NS_ORIGIN"
      ns_check normal 'フック 4 本の中で、別のリポジトリの core.sshCommand が使われていない' \
        test "$(grep -c '^used ' "$NS_ENV_LOG"):$(grep -cx 'used own-ssh' "$NS_ENV_LOG")" = 4:4
      ns_check normal '既定の 60 秒が削除 push に届いていない' grep -qxF 'push 60 1 git-ssh-limited.sh' "$NS_ENV_LOG"
      ;;
    push-done)
      git -C "$NS_REPO" config remote.origin.pushurl "$NS_URL/./origin.git"
      ns_run push-done GIT_HTTP_LOW_SPEED_TIME="$NS_STALL"
      git -C "$NS_REPO" config --unset remote.origin.pushurl
      ns_check push-done '前提: サーバーは ref を消している' ns_no_ref "$NS_ORIGIN"
      ns_check push-done '消えたことを確かめた回を成功にしていない' test "$NS_RC" -eq 0
      ns_check push-done '測り直した結果と push のエラーを表示していない' \
        ns_says 'origin に feature/done が無いことを確かめました（push のエラー: error: RPC failed'
      ns_check push-done '結果が already_missing ではない' ns_says '(feature/done): already_missing'
      ns_check push-done '続きの後片付け（ローカルブランチの削除）へ進んでいない' ns_no_ref "$NS_REPO"
      ;;
    push-lost)
      ns_run push-lost GIT_HTTP_LOW_SPEED_TIME="$NS_STALL"
      ns_check push-lost '前提: ref は残っている' ns_has_ref "$NS_ORIGIN"
      ns_check push-lost '残っている回を PARTIAL にしていない' test "$NS_RC" -eq 2
      ns_check push-lost 'まだ残っていると表示していない' ns_says 'origin にまだ残っています'
      ns_check push-lost '無いと表示した' ns_silent '無いことを確かめました'
      ns_check push-lost '失敗項目に載っていない' ns_says 'feature/done: リモート削除失敗（error: RPC failed'
      ns_check push-lost 'ローカルブランチまで消した' ns_has_ref "$NS_REPO"
      ;;
    dark)
      ns_run dark GIT_HTTP_LOW_SPEED_TIME="$NS_STALL"
      ns_check dark '測れない回を PARTIAL にしていない' test "$NS_RC" -eq 2
      ns_check dark '判定できないと表示していない' ns_says 'origin に残っているかは判定できません'
      ns_check dark '測れないのに、無いと表示した' ns_silent '無いことを確かめました'
      ns_check dark '測れないのに、削除済みと表示した' ns_silent '既に削除されていました'
      ns_check dark '結果が failed ではない' ns_says '(feature/done): failed'
      ns_check dark 'ローカルブランチまで消した' ns_has_ref "$NS_REPO"
      ;;
    split)
      git -C "$NS_PUSH" update-ref refs/heads/feature/done "$NS_OID"
      git -C "$NS_REPO" config remote.origin.pushurl "$NS_URL/push.git"
      ns_run push-lost GIT_HTTP_LOW_SPEED_TIME="$NS_STALL" NS_VANISH="$NS_ORIGIN"
      git -C "$NS_REPO" config --unset remote.origin.pushurl
      ns_check split '前提: 取得元だけから ref が消えている' ns_no_ref "$NS_ORIGIN"
      ns_check split '前提: push 先には ref が残っている' ns_has_ref "$NS_PUSH"
      ns_check split '取得元に無いことを、削除済みと読んだ' ns_silent '無いことを確かめました'
      ns_check split 'push 先にまだ残っていると表示していない' ns_says 'origin にまだ残っています'
      ns_check split 'PARTIAL にしていない' test "$NS_RC" -eq 2
      ;;
    multi)
      git -C "$NS_PUSH" update-ref refs/heads/feature/done "$(git -C "$NS_PUSH" rev-parse refs/heads/develop)"
      git -C "$NS_REPO" config --add remote.origin.pushurl "$NS_URL/push.git"
      git -C "$NS_REPO" config --add remote.origin.pushurl "$NS_URL/./origin.git"
      ns_run push-lost GIT_HTTP_LOW_SPEED_TIME="$NS_STALL" NS_REPOINT="$NS_URL/empty.git"
      ns_check multi '前提: 送信中に push 先の設定が変わっている' \
        test "$(git -C "$NS_REPO" remote get-url --push --all origin)" = "$NS_URL/empty.git"
      git -C "$NS_REPO" config --unset-all remote.origin.pushurl
      ns_check multi '前提: 1 つ目の push 先には別の OID が残っている' \
        test "$(git -C "$NS_PUSH" rev-parse refs/heads/feature/done)" = "$(git -C "$NS_PUSH" rev-parse refs/heads/develop)"
      ns_check multi '前提: 2 つ目の push 先には ref が残っている' ns_has_ref "$NS_ORIGIN"
      ns_check multi '送っていない場所を測って、削除済みと読んだ' ns_silent '無いことを確かめました'
      ns_check multi '残っている push 先があるのに、競合として読んだ' ns_says 'origin にまだ残っています'
      ns_check multi 'PARTIAL にしていない' test "$NS_RC" -eq 2
      ;;
    *) ns_fail "未定義の回: $ns_case" ;;
  esac
  echo "  network-stall ${ns_case}: ok"
done
NS_REACHED_END=1
