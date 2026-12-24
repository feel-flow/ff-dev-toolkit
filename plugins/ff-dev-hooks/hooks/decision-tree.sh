#!/usr/bin/env bash
#
# 決定木 v0 の hook（UserPromptSubmit / Stop の 2 イベントを 1 本で受ける）。
#
# UserPromptSubmit … ルータ（scripts/decision-tree/route.sh --git）を cwd で走らせ、根の答え
#                    （fast / full / none）をセッション別の記録へ置く。**stdout には何も出さない**
#                    — FF_JEV_MODE=off（既定）では既存の発火（SKILL.md の description / hook の
#                    matcher）に対して何も足さないのが契約で、ルータは経路を測るだけで発火を変えない。
# Stop             … そのセッションで到達した葉を Issue 番号付きで記録へ追記する。到達の根拠は
#                    (1) UserPromptSubmit が置いた根の答え、(2) transcript に残る Skill ツールの
#                    起動（`"skill":"ff-dev-toolkit:<名>"`）、(3) この hook 自身。hook の葉は
#                    それぞれの hook が自分の発火を書かないと分からないので v0 では記録しない
#                    （読み手 effort-report.sh は hook の葉を 0 ではなく (unmeasured) と出す）。
#
# 記録の置き場（Wave 0 の wall-clock / 読み込みバイト記録と同じディレクトリ。追記専用）:
#   ${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/metrics/leaves.tsv
#     1 行 1 レコード（タブ区切り・ヘッダ無し）:
#       <ISO 時刻 UTC> <epoch 秒> <Issue 番号 or -> <session_id> <kind> <名> <via> <repo>
#       kind = route | skill | hook、via = root（根の答え）/ transcript（Skill 起動）/ self（この hook）
#       repo = cwd の `git rev-parse --path-format=absolute --git-common-dir`（wall-clock 記録と同じ列）
#     同じセッションで同じ葉は 1 行だけ（sessions/<session_id>.seen で重複を落とす）。.seen の
#     read → check → write は同一セッションの Stop が並行しない前提で原子性を持たない。万一の重複行は
#     読み手が集合として畳む（記録は fail-soft を優先し、ロックは持たない）
#   同 metrics/sessions/<session_id>.route … UserPromptSubmit が置く最新の根の答え（上書き）
#   同 metrics/sessions/<session_id>.seen  … 記録済みの葉（追記）
#   Issue 番号は cwd のブランチ名から取る（読み方の正本は scripts/lib/branch-issue.sh）。取れなければ `-`。
#
# fail-soft（Issue の AC）: 記録が書けない・読めない・ルータが判定できないときはワークフローを
# 止めない（exit 0・stdout 無出力）。ただし黙って 0 にせず、stderr へ `(unmeasured)` を含む
# 1 行を残して区別できるようにする（UserPromptSubmit / Stop の exit 0 では stderr はモデルへ
# 入らないので、観測点は hook ログだけになる）。
#
# 時間の上限（Issue `#3344`）: Windows のホストは時間切れで起動役の bash しか止められず、hook と route.sh は
# 残って最後まで走る。ホストの停止を当てにせず、ルータは自分の上限（ROUTE_DEADLINE_MS）で子の git
# ごと止め、その回は (unmeasured) で抜ける。
#
# 環境変数:
#   FF_DEV_TOOLKIT_SKIP=decision-tree    この hook を無効化する（ルータも記録も走らない。鍵の名簿は
#                                        scripts/lib/l4-declarations.tsv、判定は scripts/lib/l4-declarations.sh）
#   FF_DEV_TOOLKIT_STATE_DIR             記録の置き場の親（既定 $HOME/.config/ff-dev-toolkit）
#   FF_JEV_MODE / FF_JEV_POINTS          ルータへそのまま渡る（scripts/decision-tree/route.sh のヘッダ）
#
# 設計原則: fail-open（set -e / set -u は使わない）。bash 3.2 互換。依存は jq（入力 JSON の解釈。
# 不在なら (unmeasured) を残して素通し）・git・awk・grep。

# stdin は bash 組み込みの read で読み切る（`cat` だと PATH 破損で未読のまま exit 0 になり、
# 書き手が EPIPE / SIGPIPE を受ける）。opt-out も読み切ってから抜ける。
# UserPromptSubmit / Stop は応答ごと・プロンプトごとに乗るので、retrospective-stop.sh と同じく
# 上限付きで読む（hooks.json の timeout 5 秒を 2 秒の入力段 + 2 秒の捨て読み段へ割る。stdin を
# 開いたまま書かないホストでも hook が自分の予算内で終わる）。上限で切れた回は node があれば
# EOF まで捨て読みして書き手の EPIPE を防ぐ（asdd-hook-gate.sh の stdin contract (c)）。
# 上限で切れたかは、bash 4 以降の rc > 128 か、SECONDS の差（rc では見分けられない bash 3.2 用）の
# どちらかで判定する。SECONDS は壁時計に従い、WSL2 は時刻の同期で壁時計を動かすので、rc 142 で
# 切れたのに差が 1 の回があった（50 回中 2 回。捨て読みを飛ばして書き手が SIGPIPE。Issue `#2020`）。
INPUT_TIMEOUT_SECONDS=2
DRAIN_TIMEOUT_SECONDS=2
HOOK_STARTED="${EPOCHREALTIME:-}"
input=""
DRAIN_STARTED=$SECONDS
IFS= read -r -t "$INPUT_TIMEOUT_SECONDS" -d '' input
READ_RC=$?
if { [ "$READ_RC" -gt 128 ] \
     || { [ "$READ_RC" -ne 0 ] && [ "$((SECONDS - DRAIN_STARTED))" -ge "$INPUT_TIMEOUT_SECONDS" ]; }; } \
  && command -v node >/dev/null 2>&1; then
  # 捨て読みしたバイト数を受け取り、1 バイトでも捨てた回（= 入力を上限内に読み切れず、この回の判定に
  # 使えていない）は stderr へ残す。Windows の Git Bash は組み込みの read がパイプから約 25 KB/秒しか
  # 読めず、約 54 KB で打ち切って黙って素通ししていた（Issue `#2020`）。stdin を開いたまま書かない
  # ホストは 0 バイトなので出さない
  DRAINED_BYTES="$(node -e '
let n = 0;
let stopped = false;
// 数を書き切ってから終わる（POSIX のパイプへの stdout は非同期）
const stop = () => { if (stopped) return; stopped = true; process.stdout.write(String(n), () => process.exit(0)); };
const timer = setTimeout(stop, Number(process.argv[1]) * 1000 || 2000);
process.stdin.on("data", chunk => { n += chunk.length; });
process.stdin.on("error", stop);
process.stdin.on("end", () => { clearTimeout(timer); stop(); });
' "$DRAIN_TIMEOUT_SECONDS" 2>/dev/null)" || DRAINED_BYTES=""
  case "$DRAINED_BYTES" in
    '' | 0 | *[!0-9]*) ;;
    *) echo "ff-dev-toolkit: decision-tree.sh は stdin を ${INPUT_TIMEOUT_SECONDS} 秒で読み切れず、残り ${DRAINED_BYTES} バイトを捨てました（この回の入力は判定に使えていません）" >&2 ;;
  esac
fi

# ASDD ゲートは drain より後（ゲートの早期終了は exit 0 で、先に置くと未読のまま抜ける経路ができる）。
# ASDD 2.0: disabled optional hooks do not prompt, block, or mutate.
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks || exit 0

# L4 宣言（ADR-087）。lib を読めない配置では止めない側（hook は効いたまま）に倒し、stderr も汚さない
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'decision-tree' 'retired-stop'; then exit 0; fi
[ -n "$input" ] || exit 0

unmeasured() { echo "decision-tree: (unmeasured) $1" >&2; exit 0; }

# ルータを打ち切る時刻（この hook の起動からのミリ秒）。hooks.json の timeout 5 秒より、bash の起動と
# 打ち切り後の後始末のぶん（Windows の実測で合わせて 0.5 秒ほど）を引いて短くする
ROUTE_DEADLINE_MS=4300
# 打ち切りまでの残りを `秒.ミリ秒` で limit へ置く。残りが 0.1 秒も無い回と、時計が動いて範囲を外れた回は 1 を返す。
# SECONDS は秒の境目をまたぐだけで 1 増え、持ち時間を最大 1 秒読み違えて間に合うはずの回まで打ち切る（Windows で
# 5 回中 1 回）。EPOCHREALTIME の無い bash 4 以前だけ SECONDS で代える
set_route_limit() {
  local now="${EPOCHREALTIME:-}" spent left
  if [ -n "$HOOK_STARTED" ] && [ -n "$now" ]; then
    spent=$(((${now/[.,]/} - ${HOOK_STARTED/[.,]/}) / 1000))
  else
    spent=$((SECONDS * 1000))
  fi
  left=$((ROUTE_DEADLINE_MS - spent))
  [ "$left" -ge 100 ] && [ "$left" -le "$ROUTE_DEADLINE_MS" ] || return 1
  printf -v limit '%d.%03d' "$((left / 1000))" "$((left % 1000))"
}
# $1 秒で終わらないルータを、子の git ごと止める。`set -m` の背景ジョブは自分のプロセスグループを持つので、負の pid への
# 1 回の kill がグループ全体へ届く（直接の子だけを止めると git が残る）。監督役も先に別のグループへ移し、ルータと
# 見張りはその中で起動する。hook がどの時点で止められても監督役が残り、ルータを上限で片付けて、見張りと作業用の
# 置き場も消す。
# `kill 0`（自分のグループ全体）は使わない: グループを作れなかった回に、hook を起動したホストまで止める。
# 見張りの出力は閉じておく（呼び出し元の $(…) のパイプを握ると、上限まで戻らない）。
# 届かない範囲: Windows では、git.exe が自分で起動した子（サブモジュールの中の git status）は止まらず、自分の仕事が
# 終わるまで残る。
route_within() {
  local router watchdog rc
  {
    set -m
    {
      set -m
      bash "$ROUTER" --git --route-only --scratch "$scratch" </dev/null 2>/dev/null &
      router=$!
      { sleep "$1"; kill -KILL -- "-$router" || kill -KILL "$router"; } </dev/null >/dev/null 2>&1 &
      watchdog=$!
      wait "$router"; rc=$?
      kill -KILL -- "-$watchdog" || kill -KILL "$watchdog"
      rm -rf "$scratch"
      exit "$rc"
    } &
    wait "$!"; rc=$?
    set +m
  } 2>/dev/null
  return "$rc"
}

command -v jq >/dev/null 2>&1 || unmeasured "jq が無いため hook 入力を解釈できません"

nl='
'
meta="$(printf '%s' "$input" | jq -r '
  (.hook_event_name // ""),
  (.session_id // ""),
  (.cwd // ""),
  (.transcript_path // "")' 2>/dev/null)" || unmeasured "hook 入力が JSON として読めません"
# Windows の jq.exe は改行を \r\n で出す。`$(…)` が落とすのは末尾だけなので、値の区切りに
# 残る \r を落とす（落とさないと event が `UserPromptSubmit\r` になり無記録で終わる。Issue `#2017`）。
ff_drop_cr meta
meta_rest="$meta"
FIELD=""
pop_field() {
  case "$meta_rest" in
    *"$nl"*) FIELD="${meta_rest%%"$nl"*}"; meta_rest="${meta_rest#*"$nl"}" ;;
    *) FIELD="$meta_rest"; meta_rest="" ;;
  esac
}
pop_field; event="$FIELD"
pop_field; session_id="$FIELD"
pop_field; cwd="$FIELD"
pop_field; transcript="$FIELD"

case "$event" in
  UserPromptSubmit|Stop) ;;
  *) exit 0 ;;
esac
# session_id は記録ファイル名になる。パス区切りや空を通さない（`..` も弾く）。
case "$session_id" in
  ''|*/*|*..*|.*) unmeasured "session_id が記録のキーに使えません" ;;
  *[!A-Za-z0-9._-]*) unmeasured "session_id に想定外の文字が含まれています" ;;
esac

PLUGIN_ROOT="${BASH_SOURCE[0]%/*}/.."
ROUTER="$PLUGIN_ROOT/scripts/decision-tree/route.sh"
[ -f "$ROUTER" ] || unmeasured "ルータがありません: ${ROUTER}"
STATE_DIR="${FF_DEV_TOOLKIT_STATE_DIR:-${HOME:-}/.config/ff-dev-toolkit}/metrics"
SESS_DIR="$STATE_DIR/sessions"
LEAVES="$STATE_DIR/leaves.tsv"

if ! mkdir -p "$SESS_DIR" 2>/dev/null || [ ! -w "$SESS_DIR" ]; then
  unmeasured "記録の置き場を作れません / 書けません: ${SESS_DIR}"
fi

now_iso="$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null)" || now_iso="-"
now_epoch="$(date -u +%s 2>/dev/null)" || now_epoch="0"

# ---- UserPromptSubmit: 根の答えをセッション記録へ ----------------------------------------
if [ "$event" = "UserPromptSubmit" ]; then
  [ -n "$cwd" ] && [ -d "$cwd" ] || unmeasured "cwd が無いためルータを走らせられません"
  # git の index の写しと一時ファイルの置き場（監督役が消す）。hook ごとに別の名前にする: 同じセッションの回が重なると、
  # 互いの写しを消し合い、git は無い index を空と読んで全ファイルを削除扱いにする。記録の置き場ではなく一時領域に
  # 置く: 記録の置き場がリポジトリの中にあると、写しが未追跡ファイルとして判定に入る。`-p` を付けず、既にある名前は使わない。権限は umask で絞る（Git Bash の
  # `mkdir -m` は、作った後の権限の変更に失敗してエラーを返す）
  scratch="${TMPDIR:-/tmp}/ff-decision-tree.$$.$RANDOM"
  case "$scratch" in /* | [A-Za-z]:*) ;; *) scratch="$PWD/$scratch" ;; esac
  (umask 077 && mkdir "$scratch") 2>/dev/null || unmeasured "作業用の置き場を作れません: ${scratch}"
  # 残り時間はルータを起動する直前に測る
  set_route_limit || { rmdir "$scratch" 2>/dev/null; unmeasured "残り時間が足りないためルータを起動しません"; }
  out="$(cd "$cwd" 2>/dev/null && route_within "$limit")"
  rc=$?
  # 137 = 128 + SIGKILL。見張りが止めた回
  [ "$rc" -ne 137 ] || unmeasured "ルータが ${limit} 秒で終わらないため止めました"
  route="$(printf '%s\n' "$out" | awk -F= '/^DT_ROUTE=/ { print $2; exit }')"
  reason="$(printf '%s\n' "$out" | awk -F= '/^DT_REASON=/ { sub(/^DT_REASON=/, ""); print; exit }')"
  case "$route" in
    fast|full|none) ;;
    *) unmeasured "ルータが経路を返しませんでした（rc=${rc}）" ;;
  esac
  # ルータの exit 2（判定不能）も none として記録する — 理由は DT_REASON=error:… が運ぶ
  printf '%s\t%s\t%s\t%s\n' "$now_iso" "$now_epoch" "$route" "$reason" > "$SESS_DIR/${session_id}.route" 2>/dev/null \
    || unmeasured "根の答えを書けません: ${SESS_DIR}/${session_id}.route"
  exit 0
fi

# ---- Stop: 到達した葉を leaves.tsv へ ------------------------------------------------------
# repo 列（8 列目）は wall-clock 記録と同じ `git rev-parse --path-format=absolute --git-common-dir`
# （linked worktree 間で共通）。記録置き場はリポジトリ横断で共有されるので、読み手はこの列で
# 別リポジトリの到達を分ける。repo を引けないときは記録しない（同じ規約）。
issue="-"
repo_key=""
if [ -n "$cwd" ] && [ -d "$cwd" ]; then
  repo_key="$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || repo_key=""
  branch="$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null)" || branch=""
  # shellcheck source=../scripts/lib/branch-issue.sh
  if . "${BASH_SOURCE[0]%/*}/../scripts/lib/branch-issue.sh" 2>/dev/null; then
    ff_branch_issue_parse "$branch"
    if [ -n "$_branch_issue_value" ]; then
      issue="$_branch_issue_value"
    fi
  fi
fi
[ -n "$repo_key" ] || unmeasured "cwd の repo（git-common-dir）を引けないため葉を記録しません"

seen_file="$SESS_DIR/${session_id}.seen"
seen=""
[ -f "$seen_file" ] && seen="$(cat "$seen_file" 2>/dev/null)"
seen="${nl}${seen}${nl}"

candidates=""
route_file="$SESS_DIR/${session_id}.route"
if [ -f "$route_file" ]; then
  route="$(awk -F'\t' 'NR == 1 { print $3 }' "$route_file" 2>/dev/null)"
  case "$route" in
    fast|full|none) candidates="route	${route}	root" ;;
  esac
fi
candidates="${candidates}${nl}hook	decision-tree	self"

# transcript の Skill 起動。採るのは次の 2 形だけ（本文やレビュー対象コードに `"skill":"…"` の
# 文字列があるだけでは採らない — 構造を見ずに全文 grep すると偽の到達を記録する）:
#   (1) Skill ツールの tool_use: 同じ行に `"name":"Skill","input":{"skill":"<名>"` が隣接する
#       （Claude Code の transcript は tool_use ブロックをこの順で 1 行に書く。実測 2026-09-23）
#   (2) スラッシュコマンド: `<command-name>/ff-dev-toolkit:<名></command-name>`（接頭辞は省略可）
# どちらの痕跡も無い transcript は「Skill 起動 0」ではなく (unmeasured) として skill の葉を
# 記録しない。木の skill の葉と一致する名前だけを採る（他プラグインのスキルは葉ではない）。
if [ -n "$transcript" ] && [ -r "$transcript" ]; then
  skill_leaves="$(bash "$ROUTER" --leaves 2>/dev/null | awk -F'\t' '$1 == "skill" { print $2 }')"
  invoked=""
  if [ -n "$skill_leaves" ]; then
    invoked="$( {
      grep -o '"name":"Skill","input":{"skill":"\(ff-dev-toolkit:\)\{0,1\}[a-z][a-z0-9-]*"' "$transcript" 2>/dev/null \
        | sed 's/^.*"skill":"//; s/^ff-dev-toolkit://; s/"$//'
      grep -o '<command-name>/\(ff-dev-toolkit:\)\{0,1\}[a-z][a-z0-9-]*</command-name>' "$transcript" 2>/dev/null \
        | sed 's/^<command-name>\///; s/^ff-dev-toolkit://; s/<\/command-name>$//'
    } | LC_ALL=C sort -u)"
  fi
  if [ -z "$invoked" ]; then
    echo "decision-tree: (unmeasured) transcript に Skill 起動の痕跡（tool_use / スラッシュコマンド）が無いため skill の葉は記録しません" >&2
  fi
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    case "${nl}${skill_leaves}${nl}" in
      *"${nl}${name}${nl}"*) candidates="${candidates}${nl}skill	${name}	transcript" ;;
    esac
  done <<EOF
$invoked
EOF
else
  echo "decision-tree: (unmeasured) transcript を読めないため Skill 起動の葉は記録しません" >&2
fi

appended=0
while IFS= read -r cand; do
  [ -n "$cand" ] || continue
  kind="${cand%%	*}"; rest="${cand#*	}"; name="${rest%%	*}"; via="${rest#*	}"
  key="${kind}:${name}"
  case "$seen" in
    *"${nl}${key}${nl}"*) continue ;;
  esac
  if printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$now_iso" "$now_epoch" "$issue" "$session_id" "$kind" "$name" "$via" "$repo_key" >> "$LEAVES" 2>/dev/null \
    && printf '%s\n' "$key" >> "$seen_file" 2>/dev/null; then
    seen="${seen}${key}${nl}"
    appended=$((appended + 1))
  else
    unmeasured "葉の記録を書けません: ${LEAVES}"
  fi
done <<EOF
$candidates
EOF

exit 0
