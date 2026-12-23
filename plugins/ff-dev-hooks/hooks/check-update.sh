#!/usr/bin/env bash

# stdin は **上限付きで**読み切ってから ASDD ゲートへ入る（契約 (c)。正本は
# hooks/asdd-hook-gate.sh）。ゲートの早期終了は exit 0 なので、ゲートを先に置くと
# 「読まずに exit 0」する経路ができ、書き手（ホスト）が EPIPE / SIGPIPE を受ける
# （パイプバッファ 65536 バイト超で実測）。SessionStart の実ペイロードは今は小さいが、
# 免除は denylist であり後から足す hook を無審査で通すので、読み切る側で揃える。
#
# 上限を付けるのは、**閉じない stdin（対話端末・パイプを開いたまま書かないホスト）で
# 無限に待たないため**。無上限の `read -d ''` は EOF が来るまで戻らず、実測では
# 3 本とも 6 秒経っても戻らなかった（上限付きなら 0.1 秒台で抜ける）。上限は本 hook の
# 登録 timeout（hooks.json: 10 秒）より十分小さい値に置く — 上限が timeout を
# 超えるとホストの kill が先に来て、その kill が drain の防いでいる EPIPE を渡す。
#
# `cat` を使わないのは、PATH が空・壊れた環境で command not found となり
# stdin 未読のまま exit 0 する経路がそこから開くため。
FF_STDIN_BOUND_SECONDS=2
input=""
IFS= read -r -t "$FF_STDIN_BOUND_SECONDS" -d '' input || true

# ASDD 2.0: disabled optional hooks do not prompt, block, or mutate.
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks || exit 0
#
# ff-dev-toolkit 更新通知フック（SessionStart、Issue #165）。
#
# インストール済み plugin.json の version と、配布リポジトリ（Public）
# https://github.com/feel-flow/ff-dev-toolkit の最新 SemVer タグを比較し、
# 新版があるときだけ通知 JSON を stdout に出力する。最新版なら完全に無出力。
# 同じ (現在版, 最新版) の組み合わせについては TTL 内で一度だけ通知する（notified
# ファイルに記録し、compact 等で SessionStart が再発火しても同じ通知を context へ
# 再注入しない）。TTL を切らずに「一度だけ」にすると、通知を一度見逃した利用者が
# 更新しないまま二度と通知されない状態になる（Issue #943 の実測: 実行中 v0.14.0 /
# notified 0.61.0 のまま 1 か月無通知）。抑止のキーに現在版を含めるのは、
# 「通知した」と「更新した」を別の事実として扱うためである。
#
# 設計原則:
#   - fail-open: このフックはユーザーの全セッション起動に割り込む。リポジトリ内の
#     テストゲート群（fail-closed）とは逆に、自分の不具合・ネットワーク不達で
#     ユーザーのセッションを壊さないことを最優先し、あらゆる異常は黙って通知を
#     スキップして exit 0 で終える。stdout は通知 JSON 以外に何も出さず、stderr も
#     汚さない（外部入力は算術・比較へ渡す前に必ず検証する）。
#   - TTL キャッシュ: 成功 24h / 失敗 1h の非対称 TTL。オフライン環境での
#     毎セッション再試行を 1h に抑えつつ、復帰後は 1h 以内に追従する。
#   - 悲観的 fail マーカー: ネットワークへ出る「前」に fail を記録し、成功したら
#     ok で上書きする。hooks.json の timeout がフックごと打ち切った場合（ハング
#     するネットワーク等）でも fail マーカーが残るため、「最も遅い失敗経路でだけ
#     TTL が効かず毎セッション timeout 秒を払う」逆転を防ぐ。代償として、取得中に
#     プロセスが死んだ場合も次の 1h は再試行しない（意図した取引）。
#   - ハング対策: GIT_TERMINAL_PROMPT=0 + GIT_ASKPASS 無効化 + BatchMode で
#     認証プロンプト待ちを封じる（tests/changelog-public-tags で確立した対策と同じ）。
#     ls-remote 自体が長引く場合は hooks.json の timeout がフックごと打ち切る。
#   - 互換性: bash 3.2（stock macOS）互換。jq / timeout(1) / sort -V に依存しない。
#   - 出力の安全: タグ・キャッシュから得た version 文字列は、経路を問わず
#     ^[0-9]+\.[0-9]+\.[0-9]+$ の厳格検査を通ったものだけを JSON へ埋め込む
#     （細工されたタグ名による JSON 注入の防止）。
#
# 環境変数:
#   FF_DEV_TOOLKIT_SKIP=<鍵>[,<鍵>…]    鍵 update-check で更新チェックを、鍵 wsl-notice で Windows の Git Bash
#                                       での WSL 案内を無効化する（ユーザー向け。鍵の名簿は
#                                       scripts/lib/l4-declarations.tsv、判定は scripts/lib/l4-declarations.sh。ADR-087）
#   L4 宣言の通知: 環境に撤去した旧名（FF_DEV_TOOLKIT_SKIP_ で始まり、名前から名簿の kind=skip の鍵を
#   導けるもの）が空でない値で残っている・FF_DEV_TOOLKIT_SKIP に名簿の kind=skip に無い鍵がある・値が
#   文法に合わない、のどれかがあれば、更新チェックを止めた回も含めて毎回の SessionStart で置き換えの案内と
#   停止文の 3 行（ADR-084 決定 6）を出す（下の L4 宣言の節）
#   以下はテストシーム（tests/update-check/verify.sh が実ネットワークに触れずに
#   本スクリプトを駆動するための注入口。通常運用で設定する必要はない）:
#   FF_DEV_TOOLKIT_UPDATE_REPO_URL      参照先リポジトリ URL の上書き
#   FF_DEV_TOOLKIT_UPDATE_CACHE_DIR     キャッシュディレクトリの上書き
#   FF_DEV_TOOLKIT_UPDATE_TTL_OK        成功キャッシュ TTL 秒の上書き（既定 86400）
#   FF_DEV_TOOLKIT_UPDATE_TTL_FAIL      失敗キャッシュ TTL 秒の上書き（既定 3600）
#   FF_DEV_TOOLKIT_UPDATE_TTL_NOTIFIED  通知抑止 TTL 秒の上書き（既定 86400。0 で毎回通知）
#
# キャッシュ形式: update-check は 1 行 `<status> <latest|-> <epoch>`（status は
# ok / fail）。想定形式以外（余剰フィールド・非数値 epoch・SemVer でない latest）は
# 「キャッシュなし」として扱い、上書きして自己修復する。notified は 1 行
# `<現在版> <最新版> <epoch>` を持つ独立ファイル（update-check の TTL と直交させ、
# 取得キャッシュの timestamp を保ったまま通知履歴だけを記録できるようにする）。
# 想定形式以外（欄数違い・非数値 epoch・旧形式の version 1 行）は「未通知」として
# 扱い通知する — 形式を変えた直後に無音へ倒れると、移行した瞬間に通知が消えるため。

# fail-open のため set -e は使わない。set -u も、未定義変数参照が非 0 終了で
# フックを汚すため使わない（参照はすべて ${VAR:-default} 形で行う）。

# ---- L4 宣言（ADR-087） ------------------------------------------------------------
# 判定は scripts/lib/l4-declarations.sh の ff_l4_skipped。lib を読めない配置（古い配布物・fixture
# コピー）では止めない側（更新チェックも WSL 案内も効いたまま）に倒し、stderr も汚さない。
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
# 通知: 名簿（scripts/lib/l4-declarations.tsv）を組み込みの read で 1 回読み、
#   (1) 環境に撤去した旧名が空でない値で残っている（FF_DEV_TOOLKIT_SKIP_ で始まる変数の名前から、共通関数の
#       ff_l4_retired_key で鍵を導き、名簿の kind=skip にある鍵になるもの。旧名はどこにも書かない）
#   (2) FF_DEV_TOOLKIT_SKIP に名簿の kind=skip に無い鍵がある
#   (3) FF_DEV_TOOLKIT_SKIP の値が文法（lib と同じ規則）に合わず、全体を未設定として扱った
# のどれかがあれば、置き換えの行と停止文の 3 行（ADR-084 決定 6）を組む。(1) の文は鍵の legacy_value_rule で
# 分ける: retired-stop の鍵（副作用を持つ 4 鍵）は旧名を見つけたので止めている、それ以外は旧名を読まなくなった
# （その鍵は効いている）。導いた鍵が名簿に無い名前は数えない。次の一手の置き換え（FF_DEV_TOOLKIT_SKIP=<鍵>）に
# 入れるのは、retired-stop の鍵（いま止まっている。動かすなら旧名を外すだけでよい、を添える）と、それ以外の鍵の
# 旧名の値が 1（旧い意味で止めていた値）のものだけ。値 0 などガードを効かせたままにする値の旧名は、外すだけを
# 案内する（止める書き換えを勧めない）。出力は更新通知・WSL 案内と同じ JSON 1 つへ
# 並べる（更新チェックを止めた回も EXIT trap で出す）。外部コマンドもサブシェルも起動しない。JSON の文字列へ
# そのまま埋め込むので、埋め込む値は名簿の形（旧名は英大文字・数字・_、鍵は文法を通った小文字のケバブ）に
# 限り、文法に合わない値そのものは埋め込まない。行の区切りは JSON のエスケープ \n（2 文字）で書く。
# 共通関数を読めない配置では (1) を数えない（旧名を導けない。(2)・(3) は今までどおり出す）。
ff_cu_tsv="${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.tsv"
ff_cu_l4_msg=""
ff_cu_l4_ctx=""
ff_cu_nl='\n'
ff_cu_l4_build() {
  local k kind rule first=1 skip_keys=" " stop_keys=" " list item rest name
  local lines="" retired_n=0 retired_names="" retired_keys="" run_keys="" unknown="" unknown_n=0 bad=0
  local suggest="" rule_id reason next
  [ -f "$ff_cu_tsv" ] && [ -r "$ff_cu_tsv" ] || return 0
  # owner / covers / legacy / remove_after の列は読み捨てる
  while IFS=$'\t' read -r k kind _ _ _ rule _ || [ -n "$k" ]; do
    case "$k" in '' | '#'*) continue ;; esac
    if [ "$first" = 1 ]; then first=0; continue; fi
    [ "$kind" = "skip" ] || continue
    case "$k" in *[!abcdefghijklmnopqrstuvwxyz0123456789-]*) continue ;; esac
    skip_keys="${skip_keys}${k} "
    [ "$rule" != "retired-stop" ] || stop_keys="${stop_keys}${k} "
  done < "$ff_cu_tsv"
  if declare -F ff_l4_retired_key > /dev/null; then
    for name in "${!FF_DEV_TOOLKIT_SKIP_@}"; do
      [ -n "${!name-}" ] || continue
      case "$name" in *[!ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_]*) continue ;; esac
      ff_l4_retired_key "$name" || continue
      k="$ff_l4_rk"
      case "$skip_keys" in *" ${k} "*) ;; *) continue ;; esac
      case "$stop_keys" in
        *" ${k} "*) lines="${lines}・旧名 ${name} を見つけたので、安全のため ${k} を止めています（旧名は読み替えません）。置き換え: FF_DEV_TOOLKIT_SKIP=${k}${ff_cu_nl}" ;;
        *) lines="${lines}・旧名 ${name} は読まなくなりました（${k} は効いています）。止めるなら FF_DEV_TOOLKIT_SKIP=${k}${ff_cu_nl}" ;;
      esac
      case "$stop_keys" in
        *" ${k} "*) case " ${run_keys} " in *" ${k} "*) ;; *) run_keys="${run_keys}${run_keys:+ }${k}" ;; esac ;;
        *) [ "${!name-}" = "1" ] || k="" ;;
      esac
      if [ -n "$k" ]; then
        case " ${retired_keys} " in *" ${k} "*) ;; *) retired_keys="${retired_keys}${retired_keys:+ }${k}" ;; esac
      fi
      retired_names="${retired_names}${retired_names:+, }${name}"
      retired_n=$((retired_n + 1))
    done
  fi
  list="${FF_DEV_TOOLKIT_SKIP-}"
  if [ -n "$list" ]; then
    case "$list" in
      *[!abcdefghijklmnopqrstuvwxyz0123456789,-]* | ,* | *, | *,,*) bad=1 ;;
      *)
        rest="${list},"
        while [ -n "$rest" ]; do
          item="${rest%%,*}"
          rest="${rest#*,}"
          case "$skip_keys" in
            *" ${item} "*) case " ${suggest} " in *" ${item} "*) ;; *) suggest="${suggest}${suggest:+ }${item}" ;; esac ;;
            *) unknown="${unknown}${unknown:+, }${item}"; unknown_n=$((unknown_n + 1)) ;;
          esac
        done
        ;;
    esac
  fi
  [ "$retired_n" -gt 0 ] || [ "$unknown_n" -gt 0 ] || [ "$bad" = 1 ] || return 0
  if [ "$unknown_n" -gt 0 ]; then
    lines="${lines}・FF_DEV_TOOLKIT_SKIP の鍵 ${unknown} は名簿の kind=skip にありません（何も止めていません。打ち間違いなら直す）${ff_cu_nl}"
  fi
  if [ "$bad" = 1 ]; then
    lines="${lines}・FF_DEV_TOOLKIT_SKIP の値が文法（小文字の鍵をカンマで並べる。空白・大文字・空の要素・前後のカンマは不可）に合わないため、全体を未設定として扱いました（どのガードも止めていません）${ff_cu_nl}"
  fi
  for item in $retired_keys; do
    case " ${suggest} " in *" ${item} "*) ;; *) suggest="${suggest}${suggest:+ }${item}" ;; esac
  done
  suggest="${suggest// /,}"
  if [ "$bad" = 1 ]; then
    rule_id="l4-declarations/invalid-value"
  elif [ "$unknown_n" -gt 0 ]; then
    rule_id="l4-declarations/unknown-key"
  else
    rule_id="l4-declarations/retired-name"
  fi
  reason="L4 宣言の読み替え（撤去した旧名 ${retired_n} 件・名簿に無い鍵 ${unknown_n} 件・文法違反 ${bad} 件）"
  next=""
  if [ "$bad" = 1 ]; then
    next="FF_DEV_TOOLKIT_SKIP を小文字の鍵のカンマ区切り（例: FF_DEV_TOOLKIT_SKIP=update-check,wsl-notice）に直す"
  elif [ -n "$suggest" ]; then
    next="FF_DEV_TOOLKIT_SKIP=${suggest} と書く"
  elif [ "$unknown_n" -gt 0 ]; then
    next="FF_DEV_TOOLKIT_SKIP から名簿に無い鍵を外す"
  fi
  [ -z "$retired_names" ] || next="${next}${next:+。}旧名（${retired_names}）は外す"
  [ -z "$run_keys" ] || next="${next}。${run_keys// /・} を動かすなら、FF_DEV_TOOLKIT_SKIP に書かずに旧名を外すだけでよい"
  next="${next}。書き換えたら新しい会話を開始する"
  ff_cu_l4_msg="⚠️ ff-dev-toolkit: L4 宣言（SKIP / ACK）に書き換えの要るところがあります。${ff_cu_nl}${lines}止めた層: 宣言${ff_cu_nl}止めた規則: ${rule_id}（scripts/lib/l4-declarations.tsv）— ${reason}${ff_cu_nl}次の一手: ${next}"
  ff_cu_l4_ctx="ff-dev-toolkit の SessionStart 検査が、利用者の L4 宣言（ADR-087。SKIP は FF_DEV_TOOLKIT_SKIP=<鍵>[,<鍵>…] の 1 変数、ACK は FF_<鍵>_ACK の型）に書き換えの要るところを見つけた。利用者に次を伝え、環境変数の書き換えを案内すること:${ff_cu_nl}${lines}止めた層: 宣言${ff_cu_nl}止めた規則: ${rule_id}（scripts/lib/l4-declarations.tsv）— ${reason}${ff_cu_nl}次の一手: ${next}"
}
ff_cu_l4_build

# ---- Windows の Git Bash での WSL 案内（Issue `#2030`） ---------------------------
# Git Bash（MSYS / Cygwin）上のときだけ、WSL での利用をすすめる案内を 1 日 1 回出す。判定と文言は
# scripts/lib/wsl-notice.sh（全件ゲートの冒頭案内と共有）が持つ。hook を新設せずここへ畳むのは、
# 決定木（scripts/decision-tree/tree.tsv）の葉が当時の上限 50 に達しており、hook 1 本で 51 件になったため（上限はその後 55 へ補正した）。
#   - 更新チェックのオプトアウトより前で判定する（無効化は鍵 wsl-notice で独立）
#   - lib が読めない配置（古い配布物・fixture コピー）では WSL 案内だけを飛ばし、更新通知は従来どおり
#   - Linux / macOS / WSL の中では判定（bash 組み込みの OSTYPE）だけで抜け、プロセスを起動しない
#   - 記録（<cache>/wsl-notice）は出力の直前に書き、書けたときだけ出す（間引きは記録で成り立つ）。
#     timeout の SIGKILL で打ち切られた回は記録が残らないので、次のセッションで出し直す。SIGTERM では
#     EXIT trap が走るので、打ち切られやすい取得（git ls-remote）の最中は出さない（wsl_hold。出力を
#     読まれないまま記録だけ残ると、その日は二度と出ない）
#   - 出力は JSON 1 つ: 更新通知を出す回は同じ JSON へ並べ、出さずに終わる回は EXIT trap が出す
wsl_msg=""
wsl_ctx=""
wsl_now=""
wsl_emitted=0
wsl_hold=0
wsl_cache_dir="${FF_DEV_TOOLKIT_UPDATE_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME:-}/.cache}/ff-dev-toolkit}"
wsl_lib="${BASH_SOURCE[0]%/*}/../scripts/lib/wsl-notice.sh"
ff_cu_wsl_skip=0
if ff_l4_skipped 'wsl-notice'; then ff_cu_wsl_skip=1; fi
if [ "$ff_cu_wsl_skip" = 0 ] && [ -f "$wsl_lib" ] \
  && source "$wsl_lib" 2>/dev/null && ff_host_is_msys "${OSTYPE:-}"; then
  # 現在時刻は bash 組み込みで取る。%(...)T の無い bash 3.2 だけ date へ落とす（ここは Git Bash /
  # Cygwin の経路なので、外部プロセスを起動しても Linux / macOS の費用にはならない）
  printf -v wsl_now '%(%s)T' -1 2>/dev/null || wsl_now=""
  case "$wsl_now" in '' | *[!0-9]*) wsl_now="$(date +%s 2>/dev/null)" || wsl_now="" ;; esac
  case "$wsl_now" in
    '' | *[!0-9]*) : ;;
    *)
      if ff_wsl_notice_due "$wsl_cache_dir/wsl-notice" "$wsl_now" 86400; then
        wsl_msg="$(ff_wsl_notice_system_message)"
        wsl_ctx="$(ff_wsl_notice_context)"
      fi
      ;;
  esac
fi
# 案内の記録。書けたときだけ 0。記録の場所がディレクトリ化した病的状態は除去する — 放置すると
# 書けないまま毎回黙り、案内が二度と出ない（notified の [ -d ] 除去と同じ理由）
wsl_record() {
  [ -n "$wsl_msg" ] || return 1
  mkdir -p "$wsl_cache_dir" 2>/dev/null || return 1
  [ -d "$wsl_cache_dir/wsl-notice" ] && rm -rf "$wsl_cache_dir/wsl-notice" 2>/dev/null
  printf '%s\n' "$wsl_now" 2>/dev/null > "$wsl_cache_dir/wsl-notice" || return 1
}
# 更新通知を出さずに終わる経路（オプトアウト・キャッシュ命中・最新版など）で、WSL 案内と L4 宣言の
# 通知だけを出す。L4 宣言の通知は記録で間引かない（毎回の SessionStart で出す）ので、WSL 案内の記録が
# 書けなかった回も L4 宣言の通知だけは出す。並びは WSL 案内 → L4 宣言（停止文の 3 行を末尾に置く）
notice_emit_only() {
  local sys="" ctx=""
  [ "$wsl_hold" = 0 ] || return 0
  [ "$wsl_emitted" = 0 ] || return 0
  wsl_emitted=1
  if wsl_record; then
    sys="$wsl_msg"
    ctx="$wsl_ctx"
  fi
  if [ -n "$ff_cu_l4_msg" ]; then
    sys="${sys}${sys:+${ff_cu_nl}${ff_cu_nl}}${ff_cu_l4_msg}"
    ctx="${ctx}${ctx:+${ff_cu_nl}${ff_cu_nl}}${ff_cu_l4_ctx}"
  fi
  [ -n "$sys" ] || return 0
  printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
    "$sys" "$ctx"
}
[ -z "${wsl_msg}${ff_cu_l4_msg}" ] || trap notice_emit_only EXIT

# ---- 更新チェックのオプトアウト（更新チェックのキャッシュ読み書きを含め、以降の処理より先） ----
# 止めた回も、上の EXIT trap が WSL 案内と L4 宣言の通知を出す
if ff_l4_skipped 'update-check'; then exit 0; fi

# ---- 自バージョン取得 --------------------------------------------------------
# 実運用では Claude Code が CLAUDE_PLUGIN_ROOT を与える。テストや手動実行では
# スクリプト自身の位置（<plugin-root>/hooks/）から導出する。
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -d "${CLAUDE_PLUGIN_ROOT:-}" ]; then
  plugin_root="$CLAUDE_PLUGIN_ROOT"
else
  plugin_root="$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)" || exit 0
fi

plugin_json="$plugin_root/.claude-plugin/plugin.json"
[ -f "$plugin_json" ] || exit 0

# 別プラグイン（例: Codex 向け独立フックプラグイン ff-dev-hooks）に同梱された本フックが
# feel-flow/ff-dev-toolkit の版（v4.x.x）と比較して誤通知するのを防ぐ。
# L4 宣言通知・WSL 案内は上の EXIT trap が維持する。
plugin_name="$(sed -n 's/.*"name"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9._-][A-Za-z0-9._-]*\)".*/\1/p' "$plugin_json" 2>/dev/null | head -n 1)"
[ "$plugin_name" = "ff-dev-toolkit" ] || exit 0

# jq 非依存の version 抽出。整形済み（1 行 1 キー）の plugin.json を前提とし、
# "version": "x.y.z" を含む最初の行から読む。minify された JSON で同一行に複数の
# version キーが並ぶ場合は BRE の貪欲マッチが後方を拾う既知の限界がある（本
# プラグインの plugin.json は本リポジトリ管理の整形済み JSON なので許容）。
current="$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)".*/\1/p' "$plugin_json" 2>/dev/null | head -n 1)"
case "$current" in
  [0-9]*.[0-9]*.[0-9]*) : ;;
  *) exit 0 ;;
esac

# ---- キャッシュ確認 ----------------------------------------------------------
repo_url="${FF_DEV_TOOLKIT_UPDATE_REPO_URL:-https://github.com/feel-flow/ff-dev-toolkit.git}"
cache_dir="${FF_DEV_TOOLKIT_UPDATE_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/ff-dev-toolkit}"
cache_file="$cache_dir/update-check"
notified_file="$cache_dir/notified"
ttl_ok="${FF_DEV_TOOLKIT_UPDATE_TTL_OK:-86400}"
ttl_fail="${FF_DEV_TOOLKIT_UPDATE_TTL_FAIL:-3600}"
ttl_notified="${FF_DEV_TOOLKIT_UPDATE_TTL_NOTIFIED:-86400}"

# TTL・epoch は算術式へ渡す前に「数字のみ」を強制する（[0-9]* は前方一致なので
# 使わない）。非数値の TTL は既定値へフォールバックする。
is_digits() {
  case "${1:-}" in
    '' | *[!0-9]*) return 1 ;;
  esac
  # 桁数上限で bash 算術のオーバーフローも防ぐ（epoch は 10 桁で 2286 年まで足りる）
  [ "${#1}" -le 12 ]
}
is_digits "$ttl_ok" || ttl_ok=86400
is_digits "$ttl_fail" || ttl_fail=3600
is_digits "$ttl_notified" || ttl_notified=86400

now="$(date +%s 2>/dev/null)" || exit 0
is_digits "$now" || exit 0

# SemVer 3 要素（数字のみ）か。JSON へ埋め込んでよいのはこれを通った文字列だけ。
is_semver() {
  printf '%s' "${1:-}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'
}

latest=""
if [ -f "$cache_file" ]; then
  # 余剰フィールドは c_junk が吸収し「想定形式以外」として検出する。読み取り
  # 失敗（権限等）のエラーは 2>/dev/null を「先に」置いて入力リダイレクトの
  # 失敗メッセージごと封じる（リダイレクトは左から右に処理されるため）。
  IFS=' ' read -r c_status c_latest c_ts c_junk 2>/dev/null < "$cache_file" || c_status=""
  if [ -z "${c_junk:-}" ] && is_digits "${c_ts:-}"; then
    # 10# の基数指定は先頭ゼロ（"08" 等）の八進数解釈エラーを防ぐ
    age=$((now - 10#$c_ts))
    if [ "${c_status:-}" = "ok" ] && is_semver "${c_latest:-}" \
      && [ "$age" -ge 0 ] && [ "$age" -lt "$ttl_ok" ]; then
      latest="$c_latest"
    elif [ "${c_status:-}" = "fail" ] && [ "$age" -ge 0 ] && [ "$age" -lt "$ttl_fail" ]; then
      # 直近の取得失敗から間もない。再試行せず静かに終える
      exit 0
    fi
    # ok なのに latest が SemVer でない（例: "ok - <ts>"）場合はここに落ち、
    # キャッシュなし扱いでネットワーク経路へ進んで上書き自己修復する
  fi
fi

# ---- 最新タグ取得（キャッシュ未ヒット時のみネットワークへ） -------------------
write_cache() {
  # 引数: <status> <latest|->。書き込み失敗も fail-open（次回また試すだけ）。
  # cache_file がディレクトリ化した病的状態は除去して自己修復する。
  mkdir -p "$cache_dir" 2>/dev/null || return 0
  [ -d "$cache_file" ] && rm -rf "$cache_file" 2>/dev/null
  # 並行セッション対策: 自分より新しい結果は上書きしない（遅延した古い取得が
  # 新しい成功結果を巻き戻すのを防ぐ）。同時刻の ok を fail で潰すのも避ける。
  if [ -f "$cache_file" ]; then
    IFS=' ' read -r e_status _e_latest e_ts _e_junk 2>/dev/null < "$cache_file" || e_status=""
    if is_digits "${e_ts:-}"; then
      if [ "$((10#$e_ts))" -gt "$now" ]; then
        # 並行セッション由来の「わずかに新しい」結果だけを守る。遠未来は clock skew
        # による破損で、無条件に守ると fail マーカーも ok も永久に書けず、
        # キャッシュが二度と修復されないまま毎セッション ls-remote を払い続ける
        # （ヘッダーが述べる「最も遅い失敗経路で毎セッション timeout を払う逆転」
        #  そのもの。実測: 未来 timestamp を 1 度書くと 3 回実行しても未修復）。
        if [ "$((10#$e_ts - now))" -le 300 ]; then
          return 0
        fi
      fi
      if [ "$((10#$e_ts))" -eq "$now" ] && [ "${e_status:-}" = "ok" ] && [ "$1" = "fail" ]; then
        return 0
      fi
    fi
  fi
  # timeout kill で孤児化した過去の一時ファイルを掃除してから書く（PID が変わる
  # ため自前の rm では回収できない。他セッションの書き込み中 tmp を消しても、
  # その mv が失敗して fail-open で流れるだけで実害はない）
  rm -f "$cache_file".* 2>/dev/null
  tmp="$cache_file.$$"
  printf '%s %s %s\n' "$1" "$2" "$now" > "$tmp" 2>/dev/null && mv -f "$tmp" "$cache_file" 2>/dev/null
  rm -f "$tmp" 2>/dev/null
  return 0
}

if [ -z "$latest" ]; then
  # 悲観的 fail マーカー（ヘッダー「設計原則」参照): ここでフックが timeout に
  # kill されても fail が残り、次セッションは 1h スキップされる
  write_cache fail -

  # 認証プロンプト封じ: 対象は public リポジトリなので、認証を求められる状況は
  # すべて異常系。プロンプトで固まるくらいなら即失敗させ、無音で抜ける
  # （fail マーカーは上で書いてあるので TTL 内は再試行しない）。
  # 取得中は timeout で打ち切られやすいので、WSL 案内の EXIT trap を止めておく（上の WSL 案内の節）
  wsl_hold=1
  tags="$(GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/usr/bin/false \
    GIT_SSH_COMMAND='ssh -oBatchMode=yes' \
    git ls-remote --tags "$repo_url" 2>/dev/null)" || tags=""
  wsl_hold=0

  [ -z "$tags" ] && exit 0

  # peeled ref（^{} 付き）は $ アンカーで除外。SemVer 3 要素の v タグのみ採用し、
  # ゼロ埋め比較キーで最大値を選ぶ（BSD sort に -V が無いため）。%012d は最小幅
  # 指定なので 13 桁以上の要素は辞書順が壊れるが、実用上の version 要素は
  # 12 桁に収まる前提を置く（awk の数値精度の上限もほぼ同じ桁数）。
  latest="$(printf '%s\n' "$tags" \
    | sed -n 's|.*refs/tags/v\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)$|\1|p' \
    | awk -F. '{ printf "%012d.%012d.%012d %s\n", $1, $2, $3, $0 }' \
    | sort | tail -n 1 | awk '{ print $2 }')"

  # 到達はできたが SemVer タグが読めない場合も通知しない（fail マーカーは
  # 悲観書き込み済みなのでそのまま残る）
  is_semver "$latest" || exit 0
  write_cache ok "$latest"
fi

# キャッシュ経由・ネットワーク経由のどちらでも、JSON へ埋め込む前の最終ゲート
is_semver "$latest" || exit 0

# ---- SemVer 比較 -------------------------------------------------------------
# $1 > $2 なら真。数値比較なので 0.9.9 < 0.10.0 を正しく扱う。
version_gt() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    split(a, x, "."); split(b, y, ".")
    for (i = 1; i <= 3; i++) {
      if (x[i] + 0 > y[i] + 0) exit 0
      if (x[i] + 0 < y[i] + 0) exit 1
    }
    exit 1
  }'
}

version_gt "$latest" "$current" || exit 0

# ---- 通知済みチェック（同じ組み合わせは TTL 内で一度だけ） -------------------
# 抑止するのは「同じ (現在版, 最新版) を TTL 内に通知済み」のときだけ。抑止キーへ
# 現在版を含めるのは、**部分更新**（0.13.3 → 0.14.0、最新は 0.14.1）で TTL を待たずに
# 通知するため — この経路は実在し、現在版がここで変わらないと考えてキーを latest 単独へ
# 「簡素化」すると Issue #943 の欠陥がそのまま戻る。ここへ来た = version_gt が通った =
# 利用者はまだ最新に届いていない。時間で区切ることで、更新するまで通知が届き続ける。
if [ -f "$notified_file" ]; then
  # 余剰フィールドは n_junk が吸収する。読み取り失敗のエラーは 2>/dev/null を
  # 「先に」置いて入力リダイレクトの失敗メッセージごと封じる（update-check の
  # キャッシュ読み取りと同じ形）。
  IFS=' ' read -r n_current n_latest n_ts n_junk 2>/dev/null < "$notified_file" || n_current=""
  if [ -z "${n_junk:-}" ] && [ "${n_current:-}" = "$current" ] \
    && [ "${n_latest:-}" = "$latest" ] && is_digits "${n_ts:-}"; then
    # 10# の基数指定は先頭ゼロの八進数解釈エラーを防ぐ
    n_age=$((now - 10#$n_ts))
    if [ "$n_age" -ge 0 ] && [ "$n_age" -lt "$ttl_notified" ]; then
      exit 0
    fi
  fi
  # 旧形式（version 1 行）・欄数違い・非数値 epoch・未来 timestamp はここへ落ち、
  # 「未通知」として通知経路へ進んで新形式で上書き自己修復する
fi

# ---- 通知出力 ----------------------------------------------------------------
# systemMessage: ユーザーへ直接表示。additionalContext: Claude へ更新手順を注入し、
# 「更新して」と言われたときに正しいコマンドを案内できるようにする。
# marketplace 名はユーザーのローカル登録名に依存するため固定しない
# （引数なしの `claude plugin marketplace update` は全 marketplace を更新する）。
# WSL 案内と L4 宣言の通知が出る回は同じ JSON の末尾へこの順で並べる（JSON は 1 回の実行で 1 つ。
# 停止文の 3 行を末尾に置く）。'\n\n' は JSON のエスケープとして埋め込む（%s の引数は printf の
# エスケープ解釈を受けない）。この後は EXIT trap が案内だけの JSON を重ねて出さないよう、記録の成否に
# 関わらず出力済みにする
wsl_sys_tail=""
wsl_ctx_tail=""
if [ "$wsl_emitted" = 0 ] && wsl_record; then
  wsl_sys_tail='\n\n'"$wsl_msg"
  wsl_ctx_tail='\n\n'"$wsl_ctx"
fi
if [ "$wsl_emitted" = 0 ] && [ -n "$ff_cu_l4_msg" ]; then
  wsl_sys_tail="${wsl_sys_tail}"'\n\n'"$ff_cu_l4_msg"
  wsl_ctx_tail="${wsl_ctx_tail}"'\n\n'"$ff_cu_l4_ctx"
fi
wsl_emitted=1
printf '{"systemMessage":"📦 ff-dev-toolkit v%s が利用可能です（現在 v%s）。自動更新 hook が有効なら裏で更新済みのことがあり、新しい会話の開始で反映されます。手動更新: claude plugin marketplace update → claude plugin list で登録 ID を確認 → claude plugin update その ID%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"ff-dev-toolkit の新バージョン v%s が公開されています（インストール済みは v%s）。同梱の自動更新 hook（auto-update-marketplace.sh）が有効な環境では、この更新は既にバックグラウンドで実行済みのことがあり、その場合は新しい会話を開始するだけで反映される（本通知は現在版が変わるまで日次で続く）。ユーザーが手動更新を希望したら次の手順を案内すること: (1) claude plugin marketplace update （引数なし。marketplace 名はユーザーの登録名に依存するため） (2) claude plugin list で登録 ID を確認する。ID は プラグイン名@marketplace名 の形式で、素の名前を渡すと Plugin not found で失敗する (3) claude plugin update に (2) で確認した ID を渡す (4) 適用には Claude Code の再起動が必要。ただし既存の会話を再開すると古いプラグインのスナップショットへ再接続されるため、新しい会話を開始すること。変更点は https://github.com/feel-flow/ff-dev-toolkit/blob/main/CHANGELOG.md を参照。この通知を止めたい場合は環境変数 FF_DEV_TOOLKIT_SKIP=update-check を設定する（ほかの鍵と並べるときはカンマ区切り）。%s"}}\n' \
  "$latest" "$current" "$wsl_sys_tail" "$latest" "$current" "$wsl_ctx_tail"

# 通知済みを記録（書き込み失敗は fail-open: 次セッションで再通知されるだけ）。
# notified がディレクトリ化した病的状態は除去する — 放置すると mv がその中へ潜り込んで
# rc=0 を返すため、記録が永久に成立せず毎セッション・毎 compact で再通知になる
# （update-check 側 write_cache の [ -d ] 除去と同じ理由）。timeout kill で孤児化した
# 過去の一時ファイルも掃除する（PID が変わるため自前の rm では回収できない）。
if mkdir -p "$cache_dir" 2>/dev/null; then
  [ -d "$notified_file" ] && rm -rf "$notified_file" 2>/dev/null
  rm -f "$notified_file".* 2>/dev/null
  printf '%s %s %s\n' "$current" "$latest" "$now" > "$notified_file.$$" 2>/dev/null \
    && mv -f "$notified_file.$$" "$notified_file" 2>/dev/null
  rm -f "$notified_file.$$" 2>/dev/null
fi

exit 0
