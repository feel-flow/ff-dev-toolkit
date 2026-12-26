# shellcheck shell=bash
# gh の照会が応答しない回の検査（Issue `#3412`）。verify.sh から source して使う
# （tmp・ROOT・NOTMO_PATH・ok・bad と、$tmp/stall の代役を使う）。
#
# 対象は guard-effort-actual / guard-issue-labels / record-effort-wallclock / guard-issue-assign /
# warn-missing-ff-effort。1 回につき 1 種類の照会を、SIGALRM でも SIGTERM でも終わらない代役
# （tests/lib/stall-command.sh）に替え、次の 3 つを見る。
#   - フックの枠（10 秒）より前に自分で戻る
#   - 代役もその子も残さない
#   - 確かめられなかったことの伝え方が、フックごとの契約どおり
# 応答は返るが毎回 3 秒かかる gh（*-slow）は、1 回ずつの上限では切れない。全体の秒の上限だけが止める回として見る。
# 最後に、すぐ答える gh で番号指定のマージの記録が残ることを確かめる（effort-contract はブランチ名の指定だけを見る）。
# 待ち時間がほとんどなので、互いに独立した回として並べて走らせる。各フックの suite に置かないのは、そちらの
# 時間予算（tests/time-budget の基線）に余裕が無いため。

hg="$tmp/hook-gh-stall"
mkdir -p "$hg/bin" "$hg/out" "$hg/cwd"
unset FF_EFFORT_ACTUAL_ACK FF_EFFORT_ACTUAL_GUARD_MAX_ISSUES FF_ISSUE_LABEL_ACK FF_ISSUE_ASSIGN_ACK
# 空白や括弧の直後の番号は公開同期の追加行検査に掛かる。実行時の文字列だけを組む
hg_h='#'
cat > "$hg/bin/gh" <<'EOF'
#!/bin/sh
# HG_AT は照合のパターンとして読む。HG_SLOW があれば、その秒だけ待ってから答える
case "$*" in $HG_AT) [ -n "${HG_SLOW:-}" ] || exec "$HG_STALL" 12; "$HG_STALL" "$HG_SLOW" ;; esac
case "$HG_KIND:$1 $2" in
  'rest:pr view' | 'rest:issue view') echo 'HTTP 403: 403 Forbidden (https://api.github.com/graphql)' >&2; exit 1 ;;
esac
case "$*" in
  'pr view '*'--json headRefName --jq .headRefName') cat "$HG_DATA/head" ;;
  'pr view '*) cat "$HG_DATA/pr.$HG_KIND" ;;
  'issue view '*'--json comments'*) printf '{"comments":[]}\n' ;;
  'issue view '*'state,assignees,url'*) sed "s/NUM/$3/g" "$HG_DATA/assign" ;;
  'issue view '*) cat "$HG_DATA/issue.$HG_KIND" 2>/dev/null || cat "$HG_DATA/issue" ;;
  'api user '*) echo me ;;
  'api '*/pulls/*) cat "$HG_DATA/rest-pr" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$hg/bin/gh"
hg_pull=https://github.com/o/r/pull/7
jq -nc --arg u "$hg_pull" '{number: 7, body: "", url: $u,
  closingIssuesReferences: [11, 12, 13 | {number: ., url: ("https://github.com/o/r/issues/" + tostring)}]}' > "$hg/pr.closes"
cp "$hg/pr.closes" "$hg/pr.filled"
jq -nc --arg u "$hg_pull" --arg h "$hg_h" '{number: 7, body: ("Refs " + $h + "11"), url: $u, closingIssuesReferences: []}' > "$hg/pr.refs"
jq -nc --arg u "$hg_pull" --arg h "$hg_h" '{number: 7, state: "open", body: ("Closes " + $h + "11"), html_url: $u}' > "$hg/rest-pr"
jq -nc '{state: "OPEN", body: "<!-- ff-effort:begin -->\n- effort_human_planned: 1.0d\n- effort_ai_planned: 0.2d\n- effort_ai_actual:\n<!-- ff-effort:end -->"}' > "$hg/issue"
jq -c '.body |= sub("effort_ai_actual:"; "effort_ai_actual: 0.3d")' "$hg/issue" > "$hg/issue.filled"
printf 'fix/%s42-x\n' "$hg_h" > "$hg/head"
jq -nc '{state: "OPEN", assignees: [], url: "https://ghe-NUM.example.com/o/r/issues/NUM"}' > "$hg/assign"

hg_bash() { # <コマンド> [<イベント> [<cwd>]]
  jq -nc --arg c "$1" --arg e "${2:-PreToolUse}" --arg d "${3:-$hg/cwd}" \
    '{tool_name: "Bash", hook_event_name: $e, tool_input: {command: $c}, tool_response: {}, session_id: "s", cwd: $d}'
}
hg_mcp() { # <ツール名> <tool_input>
  jq -nc --arg t "mcp__github__$1" --argjson i "$2" --arg d "$hg/cwd" \
    '{tool_name: $t, hook_event_name: "PreToolUse", tool_input: $i, session_id: "s", cwd: $d}'
}
hg_want=0
# 期待: note = 止めずに理由を通知 / deny = 止める / context = 追加文脈だけ / silent = 何も出さない
hg_run() { # <名前> <timeout の有無 default|both> <フック> <入力> <応答の種類> <止める照会> <期待> <文言> [<あってはならない文言>]
  local kind path
  for kind in default without-timeout; do
    case "$2:$kind" in default:without-timeout) continue ;; esac
    if [ "$kind" = default ]; then path="$PATH"; else path="$NOTMO_PATH"; fi
    hg_want=$((hg_want + 1))
    (
      started=$SECONDS gone=0 rc=0
      out="$(printf '%s' "$4" | PATH="$hg/bin:$path" HG_STALL="$tmp/stall" HG_DATA="$hg" HG_KIND="$5" HG_AT="$6" \
        STALL_PIDS="$hg/out/$1.$kind.pids" FF_DEV_TOOLKIT_STATE_DIR="$hg/state.$1.$kind" bash "$ROOT/hooks/$3" 2>/dev/null)" || rc=$?
      took=$((SECONDS - started))
      ff_stall_gone "$hg/out/$1.$kind.pids" || gone=$?
      [ -n "$out" ] || out='{}'
      printf '%s' "$out" | jq -r --arg want "$7" --arg text "$8" --arg never "${9:-}" --arg took "$took" --arg gone "$gone" --arg rc "$rc" '
        (.hookSpecificOutput // {}) as $o
        | ($o.permissionDecision // (if .systemMessage then "note" elif $o.additionalContext then "context" else "silent" end)) as $got
        | ($o.permissionDecisionReason // $o.additionalContext // "") as $msg
        | [ (if $rc != "0" then "hook rc=" + $rc else empty end),
            (if ($took | tonumber) >= 9 then "戻るまで " + $took + " 秒" else empty end),
            (if $gone == "0" then empty elif $gone == "2" then "代役が起動していない" else "代役かその子が残った" end),
            (if $got != $want then "出力が " + $got else empty end),
            (if $msg | contains($text) then empty else "文言が無い: " + ($msg | gsub("\n"; " ")) end),
            (if $never != "" and ($msg | contains($never)) then "出してはならない文言がある" else empty end),
            (if $got == "note" and .systemMessage != $msg then "利用者とエージェントへの文言が違う" else empty end)
          ] | if length == 0 then "ok" else join(" / ") end' > "$hg/out/$1.$kind.result" 2>&1
    ) &
  done
}

hg_merge="$(hg_bash 'gh pr merge 7 --repo o/r --squash')"
hg_late='時間の上限'
hg_three="git switch -c 'feature/${hg_h}12-x' && git switch -c 'feature/${hg_h}13-x' && git switch -c 'feature/${hg_h}14-x'"
hg_merge_mcp="$(hg_mcp merge_pull_request '{"owner":"o","repo":"r","pullNumber":7}')"
hg_run effort-pr both guard-effort-actual.sh "$hg_merge" closes 'pr view *' note "$hg_late"
hg_run effort-pr-mcp default guard-effort-actual.sh "$hg_merge_mcp" closes 'pr view *' note "$hg_late"
hg_run effort-issues default guard-effort-actual.sh "$hg_merge" closes 'issue view *' note "$hg_late"
hg_run effort-comments default guard-effort-actual.sh "$hg_merge" refs 'issue view *--json comments*' note "$hg_late"
hg_run effort-rest-pr default guard-effort-actual.sh "$hg_merge" rest 'api *' note "$hg_late"
hg_run effort-rest-issue default guard-effort-actual.sh "$hg_merge" rest 'api */issues/*' note "$hg_late"
# 時間切れより前に未記入を見つけた回は、残りを読めなくても止める
hg_run effort-found default guard-effort-actual.sh "$hg_merge" closes 'issue view 1[23] *' deny "Issue（${hg_h}11）"
hg_run labels both guard-issue-labels.sh "$(hg_bash 'gh issue create --repo o/r --title x --body y')" closes 'label list *' note "$hg_late"
hg_run labels-mcp default guard-issue-labels.sh "$(hg_mcp issue_write '{"method":"create","owner":"o","repo":"r","title":"x"}')" closes 'label list *' note "$hg_late"
hg_run wallclock both record-effort-wallclock.sh "$hg_merge" closes 'pr view *' silent ''
hg_run assign both guard-issue-assign.sh "$(hg_bash "git switch -c 'feature/${hg_h}12-x'")" closes '*' note '担当者照会を完了できない'
# 認証ユーザーの照会はホストごとに直列なので、1 回ずつの上限だけでは 3 ホストで枠を超える
hg_run assign-host default guard-issue-assign.sh "$(hg_bash "$hg_three")" closes 'api --hostname *' note '担当者照会を完了できない'
hg_run warn-missing both warn-missing-ff-effort.sh \
  "$(hg_bash "$hg_three" PostToolUse)" \
  closes 'issue view *' context '/knowledge-lookup' 'ff-effort ブロックがありません'
# 工数実績の全体の秒は、Git Bash の Bash 経路だけ 16 秒なので、どの環境でも 8 秒の GitHub MCP 経路で見る
HG_SLOW=3 hg_run effort-slow default guard-effort-actual.sh "$hg_merge_mcp" filled '*' note "$hg_late"
HG_SLOW=3 hg_run warn-slow default warn-missing-ff-effort.sh \
  "$(hg_bash "$hg_three && git switch -c 'feature/${hg_h}15-x'" PostToolUse)" \
  filled 'issue view *' context '/knowledge-lookup' 'ff-effort ブロックがありません'
wait

hg_n=0
for hg_f in "$hg"/out/*.result; do
  hg_n=$((hg_n + 1))
  hg_label="${hg_f##*/}"; hg_label="hook-gh-stall-${hg_label%.result}"
  hg_line="$(cat "$hg_f")"
  if [ "$hg_line" = ok ]; then ok "$hg_label"; else bad "${hg_label}: ${hg_line:-結果が空}"; fi
done
if [ "$hg_n" -ne "$hg_want" ] || [ "$hg_want" -ne 20 ]; then bad "hook-gh-stall: 結果が 20 件そろわない（起動 ${hg_want} 件・結果 ${hg_n} 件）"; fi

ff_git_fixture_init "$hg/repo" >/dev/null
hg_bash 'gh pr merge 7 --repo o/r --squash' PreToolUse "$hg/repo" \
  | PATH="$hg/bin:$PATH" HG_DATA="$hg" HG_KIND=closes HG_AT='' FF_DEV_TOOLKIT_STATE_DIR="$hg/state.record" \
    bash "$ROOT/hooks/record-effort-wallclock.sh" > "$hg/record.out" 2>/dev/null || true
hg_line="$(cut -f 1,2,6 "$hg/state.record/metrics/wallclock.tsv" 2>/dev/null)" || hg_line=""
if [ "$hg_line" = "42	end	fix/${hg_h}42-x" ] && [ ! -s "$hg/record.out" ]; then
  ok hook-gh-answers-wallclock-record
else
  bad "hook-gh-answers-wallclock-record: 番号指定のマージの記録が残らない: ${hg_line:-行が無い}"
fi
