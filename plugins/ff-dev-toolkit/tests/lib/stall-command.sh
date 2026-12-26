# shellcheck shell=bash
# 時間の上限を確かめる試験の部品: 「止まりにくい」コマンドの代役と、その後始末の確認（Issue `#3408`）。
#
# 代役は SIGALRM でも SIGTERM でも終わらず、孫を 1 つ起動して待つ。本物の gh は Go 製で、SIGALRM を受けても
# 終了しない（実測: 上限 1 秒の `alarm` を掛けて exec した gh は 7 秒たっても終わらなかった）。`sleep` だけの代役は
# SIGALRM で終わるので、上限の効かない実装でも試験が通ってしまう。
#
# ff_stall_write <パス>            代役を書く。起動は `<パス> <秒> [term]`。起動のたびに自分と孫の PID を
#                                  $STALL_PIDS のファイルへ 1 行ずつ足す。term を付けた回は、代役だけが SIGTERM で
#                                  終わり、孫は残る（SIGTERM を送るだけの打ち切りでは止まらない形）
# ff_stall_gone <PID のファイル>   記録した PID がどれも残っていなければ 0。残っていれば、その PID だけを止めて 1、
#                                  1 件も記録が無ければ 2（代役が起動していない = 何も確かめていない）
# ff_path_without <作業用ディレクトリ> <名前…>
#                                  いまの PATH から名前のコマンドだけを外した PATH を stdout へ

ff_stall_write() {
  cat > "$1" <<'STALL' || return 1
#!/bin/bash
trap '' ALRM TERM
sleep "$1" &
printf '%s\n%s\n' "$$" "$!" >> "$STALL_PIDS"
[ "${2:-}" != term ] || trap - TERM
wait
STALL
  chmod +x "$1"
}

ff_stall_gone() {
  local pid left="" try=0
  [ -s "$1" ] || return 2
  # 止められた孫を init が回収するまでの間は kill -0 が通るので、最長 2 秒待つ。PID 1 が回収しない
  # コンテナで zombie のまま残る PID は、終わったものとして数えない
  while [ "$try" -lt 20 ]; do
    left=""
    while IFS= read -r pid; do
      kill -0 "$pid" 2>/dev/null || continue
      case "$(ps -o stat= -p "$pid" 2>/dev/null)" in Z*) continue ;; esac
      left="$left $pid"
    done < "$1"
    [ -n "$left" ] || return 0
    sleep 0.1
    try=$((try + 1))
  done
  for pid in $left; do kill -KILL "$pid" 2>/dev/null; done
  return 1
}

ff_path_without() {
  local shim="$1" dir name
  shift
  mkdir -p "$shim" || return 1
  # PATH の前にある方を残す。同じ名前の 2 つ目は ln が断るので、その失敗は見ない
  local IFS=':'
  for dir in $PATH; do
    # WSL の PATH に混ざる Windows 側のフォルダーは、数が多いうえに試験で使わない
    case "$dir" in /mnt/?/*) continue ;; esac
    [ -d "$dir" ] || continue
    ln -s "$dir"/* "$shim"/ 2>/dev/null || true
  done
  unset IFS
  # command -v では見ない（bash 3.2 は、同じシェルで一度使ったコマンドの場所を PATH を替えても覚えている）
  for name in "$@"; do rm -f "${shim:?}/$name" || return 1; done
  [ -x "$shim/bash" ] || return 1
  printf '%s' "$shim"
}
