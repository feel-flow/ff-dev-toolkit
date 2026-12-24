#!/usr/bin/env bash
# Source-only: git の通信に「応答が無いまま待つ時間」の上限を付ける。bash 3.2 互換。
# merge-cleanup.sh（構成ファイルとして読む）・sweep-merged-branches.sh・finish.sh toolkit-ledger が使う。
#
# git は既定で、切れた接続の応答を待ち続ける。作業中にネットワークが切り替わると、削除の push が
# 終わらず、後片付けの全体が止まった（Issue `#3333`）。
#
# 測るのは壁時計ではなく、通信がほぼ止まっている時間（1 秒に 1 バイト未満）。git push の中で走る
# 導入先の pre-push フック（10 分を超えることがある）や、時間のかかる正常な転送は打ち切らない。
#
# 秒数は git 自身の環境変数 GIT_HTTP_LOW_SPEED_TIME で変えられる（既定 60。使えない値は 60 へ戻す）。
# 環境変数で渡すのは、-c や http.lowSpeed* の設定より優先され、git の引数の形を変えないため。
#
# 効く範囲（かっこ内は、断りが無ければ上限を 3 秒にして応答しない 127.0.0.1 のサーバーと届かないアドレスで測った値。
# macOS、git 2.54 / curl 8.14 / OpenSSH 10.6）:
#   - HTTP(S) で、接続した後に応答が来ない … 上限どおりに失敗で終わる（3 秒）
#   - SSH で、接続の確立と相手の最初の応答が来ない … 上限どおりに失敗で終わる（3 秒）
#   - SSH で、認証の後に接続そのものが途切れる … ServerAlive* が切る（上限 4 秒で、認証後に sshd を止めて約 4 秒）
# 効かない範囲:
#   - HTTP(S) の TCP 接続の確立 … OS の時間切れまで待つ（75 秒）。git に短くする設定が無い
#   - HTTPS の TLS ハンドシェイク … curl の接続の上限まで待つ（300 秒）。同上
#   - SSH で、接続は生きたまま相手の git の処理だけが止まる … ServerAlive* には応答が返るので待ち続ける
#   - SSH で、張ってある接続を使い回す（ssh_config の ControlMaster）… その接続を張ったときの設定に従う
#   - 利用者が ssh のコマンドを決めている（GIT_SSH_COMMAND / GIT_SSH / core.sshCommand）… 触らない
#   - gh … git の通信ではない
# 上限は通信 1 回ごと。環境変数なので、導入先のフックの中で動く git にも届く（SSH は、そのリポジトリの
# core.sshCommand が優先される）。

_ff_git_ssh_limited="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/git-ssh-limited.sh"

# 以後の git に上限を付ける。最初の通信より前に 1 回呼ぶ
ff_git_network_limits() {
  local secs="${GIT_HTTP_LOW_SPEED_TIME:-60}"
  # 桁を切るのは、ssh が大きすぎる秒数を拒んで接続そのものが失敗するため
  if [[ ! "$secs" =~ ^[1-9][0-9]{0,4}$ ]]; then
    echo "⚠️ GIT_HTTP_LOW_SPEED_TIME は 1〜99999 の整数（秒）で指定してください: '${secs}'。既定の 60 秒で続けます。" >&2
    secs=60
  fi
  export GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_HTTP_LOW_SPEED_TIME="$secs"
  # GIT_SSH_COMMAND ではなく GIT_SSH で渡す。環境変数は導入先のフックにも引き継がれるが、git は
  # GIT_SSH より core.sshCommand を優先するので、フックの中で動く別のリポジトリの設定にも勝たない
  if [[ -z "${GIT_SSH:-}" ]]; then
    if [[ -x "$_ff_git_ssh_limited" ]]; then
      export GIT_SSH="$_ff_git_ssh_limited"
    else
      echo "⚠️ ${_ff_git_ssh_limited} を実行できないため、SSH の通信には待つ時間の上限を付けません。" >&2
    fi
  fi
}

# merge-cleanup.sh が構成ファイルの読み込み完了を確かめる印（最後の行に置く）
_mc_part_loaded="git-network-limits.sh"
