#!/usr/bin/env bash
#
# リポジトリ宣言（.github/ff-merge-wrapper.json）またはユーザー台帳に基づき、
# 直接の gh pr merge / GitHub MCP merge_pull_request を実行前に止めるガード（PreToolUse / Bash・GitHub MCP）。
#
# プロジェクト固有の hook は作業ディレクトリがリポジトリ外のセッションでは発火しない。
# 本ガードは対象リポジトリの宣言ファイル（既定ブランチ）またはローカル台帳を参照して
# リポジトリ外からでもラッパー迂回を止め、PR の worktree でのラッパー実行を案内する。
# 判定本体は tests/lib/merge-wrapper-scan.sh。この hook は入力取り出し・MCP 振り分け・停止文を持つ。
#
# 抜け道:
#   - Bash 今回の区間だけ通す: 区間先頭の FF_MERGE_WRAPPER_ACK=1（プロセス環境は無効）
#   - GitHub MCP 通す: 環境変数 FF_MERGE_WRAPPER_ACK=1（通知付きで通過）
#   - ガードごと止める: FF_DEV_TOOLKIT_SKIP=merge-wrapper（scripts/lib/l4-declarations.tsv）
#
# stdin は早期 return より前に読み切ります。

input=""
IFS= read -r -d '' input || true

if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  case "$input" in
    *'"tool_name":"mcp__'* | *'"tool_name": "mcp__'*)
      printf '%s\n' '{"systemMessage":"ℹ️ ff-dev-toolkit guard（マージラッパー・GitHub MCP）: ASDD Hook helper を読めないため、GitHub MCP の呼び出しを検査せずに通しました。","hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"ℹ️ ff-dev-toolkit guard（マージラッパー・GitHub MCP）: ASDD Hook helper を読めないため、GitHub MCP の呼び出しを検査せずに通しました。"}}'
      exit 0
      ;;
  esac
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks
asdd_rc=$?
# 呼び出し元 cwd の ASDD features.hooks=false（rc=3）は、対象リポジトリが呼び出し元自身と
# 同一のときだけ適用する（別リポジトリの .github/ff-merge-wrapper.json を無効化しない）。
# 非対象コマンドは下の前置フィルタが jq/gh 0 回で終了するためコスト増は無い。

# shellcheck source=../scripts/lib/l4-declarations.sh
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'merge-wrapper'; then exit 0; fi

# ---- GitHub MCP 経路（merge_pull_request）------------------------------------
GUARD_ROUTE=bash
mcp_skip() { # <理由>
  [ "$GUARD_ROUTE" = "mcp" ] && ff_github_mcp_note "マージラッパー" "$1"
  exit 0
}
case "$input" in
  *mcp__*)
    # shellcheck source=../tests/lib/github-mcp-route.sh
    if . "${BASH_SOURCE[0]%/*}/../tests/lib/github-mcp-route.sh" 2>/dev/null; then
      ff_github_mcp_route_input "マージラッパー" merge_pull_request
    else
      case "$input" in
        *'"tool_name":"mcp__'* | *'"tool_name": "mcp__'*)
          printf '%s\n' '{"systemMessage":"ℹ️ ff-dev-toolkit guard（マージラッパー・GitHub MCP）: 判定ヘルパ tests/lib/github-mcp-route.sh を読めないため、GitHub MCP の呼び出しを検査せずに通しました。","hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"ℹ️ ff-dev-toolkit guard（マージラッパー・GitHub MCP）: 判定ヘルパ tests/lib/github-mcp-route.sh を読めないため、GitHub MCP の呼び出しを検査せずに通しました。"}}'
          exit 0
          ;;
      esac
    fi
    ;;
esac

if [ "$GUARD_ROUTE" = "mcp" ]; then
  if [ "${FF_MERGE_WRAPPER_ACK:-0}" = "1" ]; then
    mcp_skip "hook の環境変数 FF_MERGE_WRAPPER_ACK=1 により、${MCP_TOOL_NAME} のマージラッパー検査を省略して通しました。この設定はセッション全体（GitHub MCP すべて）に効くため、済んだら外して再起動してください。"
  fi
  mcp_owner="$(printf '%s' "$input" | jq -r '.tool_input | select(type == "object") | .owner | strings' 2>/dev/null)" || mcp_owner=""
  mcp_repo="$(printf '%s' "$input" | jq -r '.tool_input | select(type == "object") | .repo | strings' 2>/dev/null)" || mcp_repo=""
  mcp_pr="$(printf '%s' "$input" | jq -r '.tool_input | select(type == "object") | .pullNumber | if type == "number" then (floor | tostring) elif type == "string" then . else "" end' 2>/dev/null)" || mcp_pr=""
  mcp_host="$(printf '%s' "$input" | jq -r '.tool_input | select(type == "object") | .host | strings' 2>/dev/null)" || mcp_host=""
  mcp_owner="${mcp_owner//$'\r'/}"
  mcp_repo="${mcp_repo//$'\r'/}"
  mcp_pr="${mcp_pr//$'\r'/}"
  mcp_host="${mcp_host//$'\r'/}"
  case "$mcp_owner" in
    '' | '.' | '..' | *..* | *[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-]*) mcp_owner="" ;;
  esac
  case "$mcp_repo" in
    '' | '.' | '..' | *..* | *[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-]*) mcp_repo="" ;;
  esac
  case "$mcp_pr" in
    '' | *[!0123456789]*) mcp_pr="1" ;;
  esac
  case "$mcp_host" in
    '' | .* | *. | *..* | -* | *- | *[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-]*) mcp_host="github.com" ;;
  esac
  if [ -z "$mcp_owner" ] || [ -z "$mcp_repo" ]; then
    mcp_skip "${MCP_TOOL_NAME} の tool_input から owner / repo を読めないため、マージラッパー宣言を検査せずに通しました。"
  fi
  # GitHub MCP の接続先ホストを明示し、CLI の GH_HOST 環境変数へ引きずられないようにする
  input="$(printf '%s' "$input" | jq -c --arg c "gh pr merge ${mcp_pr} --repo ${mcp_host}/${mcp_owner}/${mcp_repo}" \
    '{tool_name: "Bash", tool_input: {command: $c}, cwd: (.cwd // "")}' 2>/dev/null)" \
    || mcp_skip "${MCP_TOOL_NAME} の入力を判定用に組み立てられないため、マージラッパー宣言を検査せずに通しました。"
fi

# 安価な前置フィルタ（非対象では jq / gh を 1 回も起動せずに終了する）
case "$input" in
  *gh* | *'\u'*) ;;
  *) exit 0 ;;
esac
case "$input" in
  *merge* | *'\u'*) ;;
  *) exit 0 ;;
esac
if ! command -v jq >/dev/null 2>&1; then
  printf '%s\n' '{"systemMessage":"ℹ️ ff-dev-toolkit guard（マージラッパー）: jq が PATH に無いため、マージラッパー宣言を検査せずに通しました。","hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"ℹ️ ff-dev-toolkit guard（マージラッパー）: jq が PATH に無いため、マージラッパー宣言を検査せずに通しました。"}}'
  exit 0
fi

STOP_BLOCK_LIB="${BASH_SOURCE[0]%/*}/../scripts/lib/stop-block.sh"

deny() { # <reason> <rule-id> <正本> <理由 1 行> <次の一手>
  local out rc block="" reason
  # shellcheck source=../scripts/lib/stop-block.sh
  block="$([ -f "$STOP_BLOCK_LIB" ] && [ -r "$STOP_BLOCK_LIB" ] && . "$STOP_BLOCK_LIB" 2>/dev/null \
    && declare -F ff_stop_block >/dev/null 2>&1 && ff_stop_block ガード "${2-}" "${3-}" "${4-}" "${5-}")"
  if [ -z "$block" ]; then
    block="止めた層: ガード
止めた規則: stop-block-unavailable（scripts/lib/stop-block.sh）— 停止文の共通形を読み込めません（元の規則: ${2-}）
次の一手: ff-dev-toolkit を更新・再インストールして scripts/lib/stop-block.sh を復旧する"
  fi
  reason="$1
$block"
  out="$(jq -nc --arg r "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}' 2>/dev/null)"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
    printf 'ff-dev-toolkit guard-merge-wrapper: deny の JSON を組み立てられませんでした（jq rc=%s）。exit 2 でブロックします。\n' "$rc" >&2
    printf '%s\n' "$reason" >&2
    exit 2
  fi
  printf '%s\n' "$out"
  exit 0
}

note() { # <本文>
  local msg="$1" out
  if [ "$GUARD_ROUTE" = "mcp" ]; then
    ff_github_mcp_note "マージラッパー" "$msg"
    exit 0
  fi
  out="$(jq -nc --arg m "ℹ️ ff-dev-toolkit guard（マージラッパー）: ${msg}" '{systemMessage:$m,hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$m}}' 2>/dev/null)" || exit 0
  [ -n "$out" ] || exit 0
  printf '%s\n' "$out"
  exit 0
}

rc=0
cmd="$(printf '%s' "$input" | jq -r 'select(type == "object" and .tool_name == "Bash") | .tool_input.command | select(type == "string")' 2>/dev/null)" || rc=$?
cwd="$(printf '%s' "$input" | jq -r 'if (.cwd | type) == "string" then .cwd else "" end' 2>/dev/null)" || cwd=""
ff_drop_cr cmd
cwd="${cwd//$'\r'/}"
[ "$rc" -eq 0 ] || exit 0
[ -n "$cmd" ] || exit 0
case "$cmd" in
  *gh*)
    case "$cmd" in
      *merge*) ;;
      *) exit 0 ;;
    esac ;;
  *) exit 0 ;;
esac

if [ "$asdd_rc" -ne 0 ] && [ "$asdd_rc" -ne 3 ]; then
  note "ASDD 設定を検証できないため、マージラッパー宣言を照会せずに通しました。"
fi

root_dir="${BASH_SOURCE[0]%/*}/.."
for helper in \
  "$root_dir/scripts/lib/wsl-notice.sh" \
  "$root_dir/scripts/lib/bounded-run.sh" \
  "$root_dir/tests/lib/review-shell-lex.sh" \
  "$root_dir/tests/lib/shell-cwd-track.sh" \
  "$root_dir/tests/lib/merge-wrapper-scan.sh"; do
  # shellcheck disable=SC1090
  if [ ! -r "$helper" ] || [ ! -s "$helper" ] || ! . "$helper"; then
    note "判定ヘルパを読めないため、マージラッパー宣言を照会せずに通しました。"
  fi
done
for fn in ff_host_is_msys ff_run_bounded ff_lex_code ff_lex_segments ff_lex_tokens ff_cwd_init ff_cwd_track ff_cwd_expand ff_cwd_unquote ff_cwd_var ff_merge_wrapper_judge; do
  [ "$(type -t "$fn")" = function ] || note "判定関数が無いため、マージラッパー宣言を照会せずに通しました。"
done

MW_ASDD_DISABLED_CWD=""
if [ "$asdd_rc" -eq 3 ]; then
  MW_ASDD_DISABLED_CWD="${cwd:-$PWD}"
fi
export MW_ASDD_DISABLED_CWD
result="$(ff_merge_wrapper_judge "$cmd" "$cwd")" || note "判定が異常終了したため、マージラッパー宣言を照会せずに通しました。"
line="${result%%$'\n'*}"
rest=""
if [ "$result" != "$line" ]; then
  rest="${result#*$'\n'}"
fi

case "$line" in
  allow) exit 0 ;;
  note) note "${rest%%$'\n'*}" ;;
  deny)
    detail=""
    first_wrapper=""
    first_slug=""
    first_wt=""
    while IFS= read -r row; do
      [ -n "$row" ] || continue
      case "$row" in
        required$'\t'*)
          # IFS=$'\t' read は連続タブを 1 区切りに畳んで空欄がずれるためパラメータ展開で分割する
          payload="${row#required$'\t'}"
          r_host="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          r_slug="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          r_wrapper="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          r_wt="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          r_usage="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          r_doc="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          r_reason="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          r_src="$payload"
          [ -n "$first_wrapper" ] || first_wrapper="$r_wrapper"
          [ -n "$first_slug" ] || first_slug="$r_slug"
          [ -n "$first_wt" ] || first_wt="$r_wt"
          detail="${detail}- 対象リポジトリ: ${r_slug}（${r_host} / 参照元: ${r_src}）
  必須ラッパー: ${r_wrapper}
"
          if [ "$r_wt" = "true" ]; then
            detail="${detail}  実行場所: 対象 PR の worktree（head ブランチを checkout した作業ツリー）へ移動してから実行してください。
"
          fi
          if [ -n "$r_usage" ]; then
            detail="${detail}  使い方: ${r_usage}
"
          fi
          if [ -n "$r_doc" ]; then
            detail="${detail}  参照文書: ${r_doc}
"
          fi
          if [ -n "$r_reason" ]; then
            detail="${detail}  理由: ${r_reason}
"
          fi
          ;;
        note$'\t'*)
          detail="${detail}  注記: ${row#note$'\t'}
" ;;
      esac
    done <<EOF
$rest
EOF
    if [ "$GUARD_ROUTE" = "mcp" ]; then
      ack_hint="例外時は環境変数 FF_MERGE_WRAPPER_ACK=1（無効化は FF_DEV_TOOLKIT_SKIP=merge-wrapper）"
      body="⚠️ ff-dev-toolkit guard（マージラッパー・GitHub MCP）: 対象リポジトリは独自のマージラッパー経由のマージを必須としています。この ${MCP_TOOL_NAME} 呼び出しは未実行です。
${detail}回避が必要な場合は環境変数 FF_MERGE_WRAPPER_ACK=1 を設定するか、ガード全体の無効化に FF_DEV_TOOLKIT_SKIP=merge-wrapper を使ってください。"
    else
      ack_hint="例外時は区間先頭へ FF_MERGE_WRAPPER_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=merge-wrapper"
      body="⚠️ ff-dev-toolkit guard（マージラッパー）: 対象リポジトリは独自のマージラッパー経由のマージを必須としています。この Bash 呼び出しは未実行です。
${detail}誤検知や緊急回避が必要な場合は、その gh pr merge の区間先頭へ FF_MERGE_WRAPPER_ACK=1 を付けて再実行してください（プロセス環境は無効）。
ガード全体の無効化: FF_DEV_TOOLKIT_SKIP=merge-wrapper。"
    fi
    if [ "$first_wt" = "false" ]; then
      next_step="${first_wrapper:-マージラッパー} 経由でマージを実行する（${ack_hint}）"
    else
      next_step="対象 PR の worktree へ移動して ${first_wrapper:-マージラッパー} を実行する（${ack_hint}）"
    fi
    deny "$body" \
      merge-wrapper tests/lib/merge-wrapper-scan.sh \
      "${first_slug:-対象リポジトリ} は ${first_wrapper:-マージラッパー} 経由のマージを必須としているため、直接マージを実行前に止めました" \
      "$next_step"
    ;;
  *) note "走査結果を解釈できないため、止めずに通しました。" ;;
esac
