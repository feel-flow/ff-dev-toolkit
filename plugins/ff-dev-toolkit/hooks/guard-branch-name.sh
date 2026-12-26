#!/usr/bin/env bash
#
# 規約外の作業ブランチ作成・改名・push を実行前に止めるガード（PreToolUse / Bash）。
#
# git switch -c / git checkout -b / git worktree add -b（-C / --create / --force-create / --orphan / -B を含む）・
# git branch -m / -M / --move / -c / -C / --copy および規約外ブランチからの git push を検査し、
# 既定のブランチ命名規約または対象リポジトリの宣言ファイル（.github/ff-branch-name.json）に
# 違反する場合に実行前にブロックして正しい形式と改名時の注意を案内する。
# 判定本体は tests/lib/branch-name-scan.sh（字句解析・cwd 追跡・branch-issue.sh を再利用）。
# この hook は入力の取り出しと停止文・通知だけを持つ。
#
# 宣言ファイルの不正スキーマ・字句解析失敗・ヘルパ読込失敗は止めず理由を出す（fail-open）。
# jq が無い、JSON でない、Bash 以外、候補でないコマンドは黙って通します。
#
# 抜け道:
#   - 今回の区間だけ通す: 区間先頭の FF_BRANCH_NAME_ACK=1
#   - ガードごと止める: FF_DEV_TOOLKIT_SKIP=branch-name
# プロセス環境の ACK は見ません。
#
# stdin は早期 return より前に読み切ります。

input=""
IFS= read -r -d '' input || true

if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks
asdd_rc=$?
[ "$asdd_rc" -eq 3 ] && exit 0

# shellcheck source=../scripts/lib/l4-declarations.sh
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'branch-name'; then exit 0; fi

# 安価な前置フィルタ（非対象では jq を 1 回も起動せずに終了する）
case "$input" in
  *git* | *'\u'*) ;;
  *) exit 0 ;;
esac
case "$input" in
  *switch* | *checkout* | *worktree* | *branch* | *push* | *'\u'*) ;;
  *) exit 0 ;;
esac
command -v jq >/dev/null 2>&1 || exit 0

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
    printf 'ff-dev-toolkit guard-branch-name: deny の JSON を組み立てられませんでした（jq rc=%s）。exit 2 でブロックします。\n' "$rc" >&2
    printf '%s\n' "$reason" >&2
    exit 2
  fi
  printf '%s\n' "$out"
  exit 0
}

note() { # <本文>
  local out
  out="$(jq -nc --arg m "ℹ️ ff-dev-toolkit guard（ブランチ命名規約）: ${1}" '{systemMessage:$m,hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$m}}' 2>/dev/null)" || exit 0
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
# 作業ツリーのパスに含まれる worktrees だけでは解析しない（副コマンドの worktree の直後に s は続かない。
# Issue `#3421`）。${cmd//…/} の置換は bash 3.2 で長い入力が終わらないので、パターンだけで分ける。
case "$cmd" in
  *git*)
    case "$cmd" in
      *switch* | *checkout* | *worktree[!s]* | *worktree | *branch* | *push*) ;;
      *) exit 0 ;;
    esac ;;
  *) exit 0 ;;
esac

if [ "$asdd_rc" -ne 0 ]; then
  note "ASDD 設定を検証できないため、ブランチ命名規約を検査せずに通しました。"
fi

root_dir="${BASH_SOURCE[0]%/*}/.."
for helper in \
  "$root_dir/tests/lib/review-shell-lex.sh" \
  "$root_dir/tests/lib/shell-cwd-track.sh" \
  "$root_dir/scripts/lib/branch-issue.sh" \
  "$root_dir/tests/lib/branch-name-scan.sh"; do
  # shellcheck disable=SC1090
  if [ ! -r "$helper" ] || [ ! -s "$helper" ] || ! . "$helper"; then
    note "判定ヘルパを読めないため、ブランチ命名規約を検査せずに通しました。"
  fi
done
for fn in ff_lex_code ff_lex_segments ff_lex_tokens ff_cwd_init ff_cwd_track ff_cwd_expand ff_cwd_unquote ff_branch_hash_hint ff_branch_name_judge; do
  [ "$(type -t "$fn")" = function ] || note "判定関数が無いため、ブランチ命名規約を検査せずに通しました。"
done

result="$(ff_branch_name_judge "$cmd" "$cwd")" || note "判定が異常終了したため、ブランチ命名規約を検査せずに通しました。"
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
    first_action=""
    first_branch=""
    first_hint=""
    first_doc=""
    first_sug=""
    default_hint='feature/#<番号>-<slug> / fix/#<番号>-<slug> / hotfix/#<番号>-<slug> / chore/#<番号>-<slug> / docs/#<番号>-<slug> / test/#<番号>-<slug> / release/<version>'
    while IFS= read -r row; do
      [ -n "$row" ] || continue
      case "$row" in
        violation$'\t'*)
          payload="${row#violation$'\t'}"
          v_action="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          v_branch="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          v_source="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          v_hint="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          v_doc="${payload%%$'\t'*}"; payload="${payload#*$'\t'}"
          v_sug="$payload"
          [ -n "$first_action" ] || first_action="$v_action"
          [ -n "$first_branch" ] || first_branch="$v_branch"
          [ -n "$first_hint" ] || first_hint="$v_hint"
          [ -n "$first_doc" ] || first_doc="$v_doc"
          [ -n "$first_sug" ] || first_sug="$v_sug"
          case "$v_action" in
            create) act_ja="ブランチ作成" ;;
            rename) act_ja="ブランチ改名" ;;
            push) act_ja="git push（現在ブランチ）" ;;
            push-refspec) act_ja="git push（refspec 宛先）" ;;
            *) act_ja="$v_action" ;;
          esac
          case "$v_source" in
            origin-head) src_ja="リポジトリ宣言 .github/ff-branch-name.json（origin/HEAD）" ;;
            worktree) src_ja="リポジトリ宣言 .github/ff-branch-name.json（作業ツリー）" ;;
            *) src_ja="既定のブランチ命名規約" ;;
          esac
          detail="${detail}- 検出操作: ${act_ja} / ブランチ名: \`${v_branch}\`（基準: ${src_ja}）
"
          if [ -n "$v_sug" ]; then
            detail="${detail}  修正候補: \`${v_sug}\`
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
    allowed_hint="${first_hint:-$default_hint}"
    doc_line=""
    if [ -n "$first_doc" ]; then
      doc_line="参照文書: ${first_doc}
"
    fi
    if [ "$first_action" = "push-refspec" ]; then
      rename_guide="対処手順:
- 明示された refspec の宛先ブランチ名が規約外です。ローカルブランチを改名せず、push 先の refspec 宛先名を許可される形式へ直して再実行してください。
- PR 作成後にリモートブランチを改名すると PR が自動で閉じるため、改名せず正しい名前の新しいブランチで出し直してください。"
    else
      rename_guide="改名時の注意:
- 最初の push 前なら \`git branch -m <正しいブランチ名>\` で改名できます。
- PR 作成後にブランチを改名すると PR が自動で閉じるため、改名せず正しい名前の新しいブランチを作って出し直してください。"
    fi
    body="⚠️ ff-dev-toolkit guard（ブランチ命名規約）: 規約外のブランチ名（\`${first_branch:-不明}\`）が指定されたため実行前に止めました。この Bash 呼び出しは未実行です。
${detail}許可される命名形式の例: ${allowed_hint}
${doc_line}${rename_guide}
誤検知や例外的に通す場合は、その区間の先頭へ FF_BRANCH_NAME_ACK=1 を付けて再実行してください（プロセス環境は無効）。
ガード全体の無効化: FF_DEV_TOOLKIT_SKIP=branch-name。"
    if [ "$first_action" = "push-refspec" ]; then
      if [ -n "$first_sug" ]; then
        next_step="git push の refspec 宛先ブランチ名を正しい形式（例: \`${first_sug}\`）へ直して再実行する（PR 作成済みのリモートブランチは改名せず新ブランチで出し直す。例外時は区間先頭へ FF_BRANCH_NAME_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=branch-name）"
      else
        next_step="git push の refspec 宛先ブランチ名を許可される形式（${allowed_hint}）へ直して再実行する（PR 作成済みのリモートブランチは改名せず新ブランチで出し直す。例外時は区間先頭へ FF_BRANCH_NAME_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=branch-name）"
      fi
      short_reason="規約外の宛先ブランチ（${first_branch:-不明}）への git push を実行前に止めました"
    elif [ "$first_action" = "push" ]; then
      if [ -n "$first_sug" ]; then
        next_step="最初の push 前なら \`git branch -m '${first_sug}'\` で改名してから push、PR 作成後なら改名せず新ブランチで出し直す（例外時は区間先頭へ FF_BRANCH_NAME_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=branch-name）"
      else
        next_step="最初の push 前なら \`git branch -m <正しいブランチ名>\` で改名してから push、PR 作成後なら改名せず新ブランチで出し直す（例外時は区間先頭へ FF_BRANCH_NAME_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=branch-name）"
      fi
      short_reason="規約外のブランチ（${first_branch:-不明}）からの git push を実行前に止めました"
    else
      if [ -n "$first_sug" ]; then
        next_step="正しいブランチ名（例: \`${first_sug}\`）で作成・改名し直す。push 前の改名は \`git branch -m\`、PR 作成後は新ブランチで出し直す（例外時は区間先頭へ FF_BRANCH_NAME_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=branch-name）"
      else
        next_step="許可される形式（${allowed_hint}）のブランチ名で作成・改名し直す。push 前の改名は \`git branch -m\`、PR 作成後は新ブランチで出し直す（例外時は区間先頭へ FF_BRANCH_NAME_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=branch-name）"
      fi
      short_reason="規約外のブランチ名（${first_branch:-不明}）の作成・改名を実行前に止めました"
    fi
    deny "$body" \
      branch-name tests/lib/branch-name-scan.sh \
      "$short_reason" \
      "$next_step"
    ;;
  *) note "走査結果を解釈できないため、止めずに通しました。" ;;
esac
