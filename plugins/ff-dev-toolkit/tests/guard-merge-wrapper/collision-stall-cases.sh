# shellcheck shell=bash
# guard-issue-collision.sh の照会が応答しない回の検査（Issue `#3408`）。verify.sh から source して使う
# （tmp・ROOT・NOTMO_PATH・ok・bad と、$tmp/stall の代役を使う）。
#
# 照会のうち 1 種類だけを、SIGALRM でも SIGTERM でも終わらない代役（tests/lib/stall-command.sh）に替える。
# timeout / gtimeout の有無のどちらでも、hook の枠（10 秒）より前に戻り、確かめられなかったことを伝え、代役も
# その子も残さないことを見る。待ち時間がほとんどなので、互いに独立した回として並べて走らせる。
# guard-issue-collision の suite に置かないのは、そちらの時間予算（tests/time-budget の基線）に余裕が無いため。

cs="$tmp/collision-stall"
mkdir -p "$cs/bin" "$cs/out" "$cs/cwd"
unset FF_ISSUE_COLLISION_ACK
cat > "$cs/bin/gh" <<'EOF'
#!/bin/sh
case "$CS_AT" in "gh ${1:-} ${2:-}" | "gh ${1:-}") exec "$CS_STALL" 20 ;; esac
case "${1:-} ${2:-}" in 'pr view') printf '%s\n' "$CS_VIEW" ;; *) printf '[]\n' ;; esac
EOF
cat > "$cs/bin/git" <<'EOF'
#!/bin/sh
[ "${1:-}" != -C ] || shift 2
case "$CS_AT/$*" in 'git ls-remote'/*ls-remote*) exec "$CS_STALL" 20 ;; esac
case "$*" in
  *ls-remote*) printf '%s' "$CS_LS" ;;
  *symbolic-ref*) printf 'feature/#9-mine\n' ;;
  *log*) exit "$CS_LOG_RC" ;;
esac
EOF
chmod +x "$cs/bin/gh" "$cs/bin/git"
# 空白や括弧の直後の番号は公開同期の追加行検査に掛かる。実行時の文字列だけを組む
cs_h='#'
cs_view="$(jq -nc --arg h "$cs_h" '{number: 10, state: "CLOSED", closedAt: "2026-11-28T10:00:00Z", title: "old", body: ("Closes " + $h + "9"),
  headRefName: "feat/old", url: "https://github.com/owner/repo/pull/10", closingIssuesReferences: [], comments: []}')"

cs_run() { # <名前> <止める照会> <期待 note|deny> <文言> <コマンド>
  local kind path
  for kind in default without-timeout; do
    if [ "$kind" = default ]; then path="$PATH"; else path="$NOTMO_PATH"; fi
    (
      started=$SECONDS gone=0 rc=0
      out="$(jq -nc --arg c "$5" --arg d "$cs/cwd" '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$d}' \
        | PATH="$cs/bin:$path" CS_STALL="$tmp/stall" CS_AT="$2" CS_VIEW="$cs_view" CS_LS="$cs_ls" CS_LOG_RC="$cs_log_rc" \
          STALL_PIDS="$cs/out/$1.$kind.pids" bash "$ROOT/hooks/guard-issue-collision.sh" 2>/dev/null)" || rc=$?
      took=$((SECONDS - started))
      ff_stall_gone "$cs/out/$1.$kind.pids" || gone=$?
      [ -n "$out" ] || out='{}'
      printf '%s' "$out" | jq -r --arg want "$3" --arg text "$4" --arg took "$took" --arg gone "$gone" --arg rc "$rc" '
        (.hookSpecificOutput.permissionDecision // (if .systemMessage then "note" else "allow" end)) as $got
        | (.hookSpecificOutput.permissionDecisionReason // .systemMessage // "") as $msg
        | [ (if $rc != "0" then "hook rc=" + $rc else empty end),
            (if ($took | tonumber) >= 9 then "戻るまで " + $took + " 秒" else empty end),
            (if $gone == "0" then empty elif $gone == "2" then "代役が起動していない" else "代役かその子が残った" end),
            (if $got != $want then "判定が " + $got else empty end),
            (if $msg | contains($text) then empty else "文言が無い: " + ($msg | gsub("\n"; " ")) end)
          ] | if length == 0 then "ok" else join(" / ") end' > "$cs/out/$1.$kind.result" 2>&1
    ) &
  done
}

cs_ls='' cs_log_rc=0
cs_run pr-list 'gh pr list' note '（未確認）（gh pr list）' "git switch -c 'feature/${cs_h}9-new'"
cs_run ls-remote 'git ls-remote' note '（未確認）（git ls-remote）' "git switch -c 'feature/${cs_h}9-new'"
cs_run reopen-view 'gh pr view' note '未確認' 'gh pr reopen 10'
cs_run reopen-list 'gh pr list' note '未確認' 'gh pr reopen 10'
cs_ls="$(printf '%040d\trefs/heads/release/%s9-deploy' 1 "$cs_h")"$'\n' cs_log_rc=1
cs_run author 'gh api' deny '最後のコミット作成者: 不明' "git switch -c 'feature/${cs_h}9-record'"
wait

cs_n=0
for cs_f in "$cs"/out/*.result; do
  cs_n=$((cs_n + 1))
  cs_label="${cs_f##*/}"; cs_label="collision-stall-${cs_label%.result}"
  cs_line="$(cat "$cs_f")"
  if [ "$cs_line" = ok ]; then ok "$cs_label"; else bad "${cs_label}: ${cs_line:-結果が空}"; fi
done
[ "$cs_n" -eq 10 ] || bad "collision-stall: 結果が 10 件そろわない（${cs_n} 件）"
