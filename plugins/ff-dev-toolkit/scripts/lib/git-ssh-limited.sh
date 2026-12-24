#!/bin/sh
# git の SSH 通信に、応答が無いまま待つ時間の上限を付ける。git-network-limits.sh が GIT_SSH で渡す。
# 応答が無ければ間隔ごとに 3 回まで確かめ、4 回目の時刻に切る（間隔 × 4 が上限になる。間隔は秒単位なので、
# 4 で割り切れない秒数は次の 4 の倍数まで延びる）。
secs="${GIT_HTTP_LOW_SPEED_TIME:-60}"
exec ssh -o "ConnectTimeout=$secs" -o "ServerAliveInterval=$(((secs + 3) / 4))" -o ServerAliveCountMax=3 "$@"
