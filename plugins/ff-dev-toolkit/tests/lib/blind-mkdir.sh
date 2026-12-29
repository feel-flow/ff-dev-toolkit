# shellcheck shell=bash
# 排他を確かめる試験の部品: 既に在るフォルダでも rc 0 で終わる mkdir の代役（Issue `#3438`）。
#
# uutils coreutils（Ubuntu 26.04 の既定）の mkdir は、先に有無を調べてから作り、その間に別のプロセスが作ると、
# 作れていないのに rc 0 で終わる。この競合は実行ごとに起きたり起きなかったりするので、結果だけを代役で毎回起こす。
# 排他に外部の mkdir の rc を使う実装は、取られているロックを取れたことにして赤になる。
#
# 変異検出: ロックを取る所を 1 か所ずつ外部の mkdir へ戻すと、それぞれの suite（effort-contract・ace-pending・
# adapter-prompt-guard・multi-agent-stale-outputs・multi-agent-skip-poisoned-cli・run-all・ff-media-toolkit の codex-update）が赤になる
# （2026-12-28 に Linux で実測。run-all は case 55-K2 の部分だけを取り出して測った）。
# 空振り検出: 代役が、既に在るフォルダに rc 0 を返さない（最後の行を false に替えた）と、ff_blind_mkdir_write が失敗し、
# 呼び出し側の suite が「mkdir の代役を作れない」で赤になる（2026-12-28 に ace-pending で実測）。
#
# ff_blind_mkdir_write <フォルダ>   フォルダを作り、代役を <フォルダ>/mkdir へ置く（PATH の先頭へ足して使う）
# shellcheck disable=SC2016 # 代役の中で展開する

ff_blind_mkdir_write() {
  mkdir -p "$1" || return 1
  printf '%s\n' '#!/bin/sh' \
    '/bin/mkdir "$@" 2>/dev/null && exit 0' \
    'for last in "$@"; do :; done' \
    '[ -d "$last" ]' > "$1/mkdir" || return 1
  chmod +x "$1/mkdir" || return 1
  # 代役が効かないと、呼び出し側の試験は直す前の実装でも緑になる
  "$1/mkdir" "$1"
}
