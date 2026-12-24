#!/usr/bin/env bash
# source の追跡の検出力 fixture（scan.sh がこのファイルだけを shellcheck へ渡す。実行はしない）。
# 関数は source 先でしか定義しないので、追跡しない走査では定義前の呼び出しが見えず緑になる。
# 拡張子 .sh を使わず、実行ビットも立てないこと。
follow_target
# shellcheck source-path=SCRIPTDIR
. follow-defs.bash
