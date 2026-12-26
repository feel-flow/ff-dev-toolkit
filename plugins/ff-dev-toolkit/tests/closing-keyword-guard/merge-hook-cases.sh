# shellcheck shell=bash
# Source-only regression layer for the Bash merge guard; every gh response is local.
closing_merge_hook_cases() {
  local tmp hook before count=0
  local issue_no=42 other_issue_no=43 pr_no=7
  local ref="#${issue_no}" other_ref="#${other_issue_no}" pr_ref="#${pr_no}"
  before=$((PASS+FAIL))
  hook="$PLUGIN_ROOT/hooks/guard-merge-closing-keyword.sh"
  # 宣言（FF_DEV_TOOLKIT_SKIP と、FF_DEV_TOOLKIT_SKIP_ で始まる撤去した旧名。`#2735`）をホストから引き継がない。
  # 素の 1 変数は起動のたびに env -u で落とし、旧名はここで全部落とす。
  local mc_test_decl="" _l4_v
  for _l4_v in "${!FF_DEV_TOOLKIT_SKIP_@}"; do unset "$_l4_v"; done
  for source in "$hook" "$PLUGIN_ROOT/scripts/lib/merge-message.sh" "$PLUGIN_ROOT/scripts/lib/bounded-run.sh" "$PLUGIN_ROOT/tests/lib/review-shell-lex.sh"; do
    if [ ! -r "$source" ] || [ ! -s "$source" ]; then bad 'merge hook: sourceが無い/読めない/空'; return; fi
  done
  tmp="$(mktemp -d)" || { bad 'merge hook: fixtureを作れない'; return; }
  mkdir -p "$tmp/bin" "$tmp/work" "$tmp/other"
  cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
[ -z "${MC_TEST_CALLS:-}" ] || printf '%s\n' "$*" >>"$MC_TEST_CALLS"
case "${MC_TEST_MODE:-}" in
  capture) printf '%s\000' "$@" >"$MC_TEST_CAPTURE"; exit 0 ;;
  fail) exit 1 ;;
  slow) exec "$MC_TEST_STALL" 8 ;;
  delay_win) perl -e 'select(undef, undef, undef, 1.1)' ;;
  delay_linux) perl -e 'select(undef, undef, undef, 1.5)' ;;
  partial) printf '%s' '{"data":'; exit 1 ;;
esac
if [ "${MC_TEST_MODE:-}" = context ]; then
  selected="${GH_REPO:-owner/repo}"
  [ "$PWD" != "$MC_TEST_OTHER_CWD" ] || selected=owner/other
  previous=""
  for arg in "$@"; do
    if [ "$previous" = --repo ]; then selected="$arg"; fi
    previous="$arg"
    case "$arg" in id=PR_other) selected=owner/other ;; esac
  done
  if [ "$selected" = owner/other ]; then
    if [ "$1" = pr ]; then printf '%s\n' '{"id":"PR_other","url":"https://github.com/owner/other/pull/7"}'; else cat "$MC_TEST_OTHER_RESPONSE"; fi
  else
    if [ "$1" = pr ]; then printf '%s\n' '{"id":"PR_fixture","url":"https://github.com/owner/repo/pull/7"}'; else cat "$MC_TEST_RESPONSE"; fi
  fi
  exit 0
fi
if [ "$1" = pr ] && [ "$2" = view ]; then
  printf '%s\n' '{"id":"PR_fixture","url":"https://github.com/owner/repo/pull/7"}'
else
  cat "$MC_TEST_RESPONSE"
fi
STUB
  chmod +x "$tmp/bin/gh"
  # 止まらない gh の代役は、SIGALRM でも SIGTERM でも終わらない形にする（本物の gh は SIGALRM で終わらない。Issue `#3408`）
  # shellcheck source=../lib/stall-command.sh
  . "$PLUGIN_ROOT/tests/lib/stall-command.sh" || { bad 'merge hook: 止まらない gh の代役を読めない'; return; }
  local MC_TEST_STALL="$tmp/stall" STALL_PIDS="$tmp/stall-pids"
  export MC_TEST_STALL STALL_PIDS
  ff_stall_write "$MC_TEST_STALL" || { bad 'merge hook: 止まらない gh の代役を作れない'; return; }
  mc_test_cut() { # <ラベル> — 時間切れ（rc=142）として通知し、gh もその子も残していない
    local gone=0
    case "$out" in *'rc=142'*) ok "merge hook: ${1}を時間切れとして通知" ;; *) bad "merge hook: ${1}を時間切れと判定していない (out=[$out])" ;; esac
    ff_stall_gone "$STALL_PIDS" || gone=$?
    case "$gone" in
      0) ok "merge hook: ${1}の後に gh もその子も残らない" ;;
      2) bad "merge hook: ${1}で止まらない gh が起動していない" ;;
      *) bad "merge hook: ${1}の後に gh かその子が残った" ;;
    esac
    : >"$STALL_PIDS"
  }
  local MC_TEST_JQ="$(command -v jq)" MC_TEST_CAT="$(command -v cat)"
  local response="$tmp/response.json" input_file="$tmp/input.json" out="" err="" rc=0 mode=""
  jq -n --arg ref "$ref" --arg pr_ref "$pr_ref" '{data:{node:{id:"PR_fixture",number:7,url:"https://github.com/owner/repo/pull/7",title:"安全な変更",body:"Refs \($ref)",headRefOid:("a"*40),mergeStateStatus:"CLEAN",isMergeQueueEnabled:false,repository:{nameWithOwner:"owner/repo",url:"https://github.com/owner/repo"},closingIssuesReferences:{totalCount:0,nodes:[]},commits:{totalCount:1,nodes:[{commit:{oid:("b"*40),messageHeadline:"fix: \($ref) 変更",messageBody:""}}]},viewerMergeHeadlineText:"安全な変更 (\($pr_ref))",viewerMergeBodyText:"* fix: \($ref) 変更\n"}}}' >"$tmp/base.json"
  cp "$tmp/base.json" "$response"
  mc_test_run() {
    local command="$1"
    "$MC_TEST_JQ" -n --arg c "$command" --arg d "${2:-$tmp/work}" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}' >"$input_file"
    rc=0
    : >"$tmp/gh-calls"
    out="$(/usr/bin/env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u FF_DEV_TOOLKIT_SKILL_FILE -u FF_DEV_TOOLKIT_SKIP -u FF_MERGE_CLOSING_ACK -u GH_REPO PATH="$tmp/bin:$PATH" ${mc_test_decl:+"$mc_test_decl"} MC_TEST_MODE="$mode" MC_TEST_RESPONSE="$response" MC_TEST_CALLS="$tmp/gh-calls" MC_TEST_OTHER_RESPONSE="$tmp/other.json" MC_TEST_OTHER_CWD="$tmp/other" /bin/bash "$hook" <"$input_file" 2>"$tmp/stderr")" || rc=$?
    err="$("$MC_TEST_CAT" "$tmp/stderr")"
  }
  mc_test_assert() { # <deny|allow|note|silent> <label>
    count=$((count+1))
    local good=0
    if [ "$rc" -eq 0 ]; then
      case "$1" in
        deny) printf '%s' "$out" | jq -e '.hookSpecificOutput.permissionDecision=="deny" and (.hookSpecificOutput.permissionDecisionReason | contains("FF_MERGE_CLOSING_ACK=1"))' >/dev/null 2>&1 && good=1 ;;
        allow) if [ -z "$out" ]; then good=1; elif printf '%s' "$out" | jq -e '.hookSpecificOutput.permissionDecision!="deny"' >/dev/null 2>&1; then good=1; fi ;;
        note) printf '%s' "$out" | jq -e '(.systemMessage|type)=="string" and (.hookSpecificOutput.additionalContext|type)=="string" and .hookSpecificOutput.permissionDecision!="deny"' >/dev/null 2>&1 && good=1 ;;
        silent) [ -z "$out" ] && good=1 ;;
      esac
    fi
    if [ "$good" -eq 1 ]; then ok "merge hook: $2"; else bad "merge hook: $2 (rc=$rc out=[$out] err=[$err])"; fi
  }
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny '既定本文のcommit closingを拒否'
  if case "$out" in *'commit:bbbbbbbb'*'MERGE_COMMAND_BEGIN'*'--match-head-commit aaaaaaaa'*) true ;; *) false ;; esac; then ok 'merge hook: 供給源と同repo/headの復旧コマンド'; else bad 'merge hook: 供給源/復旧コマンド欠落'; fi
  local recovery
  recovery="$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecisionReason' | awk '/^MERGE_COMMAND_BEGIN$/ {on=1;next} /^MERGE_COMMAND_END$/ {on=0} on')"
  mc_test_run "$recovery"; mc_test_assert silent '生成した復旧commandを同じhookで再検査'
  local got_subject="" got_body="" arg="" next=""
  if [ -n "$recovery" ] && MC_TEST_MODE=capture MC_TEST_CAPTURE="$tmp/captured" PATH="$tmp/bin:$PATH" /bin/bash -c "$recovery" && [ -r "$tmp/captured" ]; then
    while IFS= read -r -d '' arg; do
      case "$next" in subject) got_subject="$arg"; next="" ;; body) got_body="$arg"; next="" ;; *) case "$arg" in --subject) next=subject ;; --body) next=body ;; esac ;; esac
    done <"$tmp/captured"
    if [ "$got_subject" = "安全な変更 (${pr_ref})" ] && [ "$got_body" = $'* fix: 変更\n' ]; then ok 'merge hook: 復旧subject/bodyの実argv bytes'; else bad 'merge hook: 復旧subject/bodyが検査済み値と違う'; fi
  else bad 'merge hook: 復旧commandのstub実行失敗'; fi
  mc_test_decl=FF_DEV_TOOLKIT_SKIP=merge-closing; mc_test_run 'gh pr merge 7 --squash'; mc_test_assert silent 'FF_DEV_TOOLKIT_SKIP=merge-closing でガードごと止まる'
  mc_test_decl=FF_DEV_TOOLKIT_SKIP=merge-closing-guard; mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny 'FF_DEV_TOOLKIT_SKIP の鍵の打ち間違い（merge-closing-guard）では止まったまま'
  mc_test_decl=""
  mc_test_run "gh pr merge 7 --squash --subject \"安全\" --body \"Refs ${ref}\""; mc_test_assert silent 'safe明示両値が供給源より優先'
  jq --arg ref "$ref" --arg other_ref "$other_ref" '.data.node.body="Closes \($ref)"' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert silent 'Closesは閉じる意図どおり'
  jq --arg ref "$ref" --arg other_ref "$other_ref" '.data.node.body="Closes \($other_ref)\nRefs \($ref)"' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny 'Closes混在でRefs側を省略しない'
  jq --arg ref "$ref" --arg other_ref "$other_ref" '.data.node.body="Refs \($ref)\nCloses \($ref)"' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert silent '同じIssueのClosesを差集合から除外'
  cp "$tmp/base.json" "$response"
  mode=fail; mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note 'gh失敗を理由付きallow'; mode=""
  mode=partial; mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note '非0の部分JSONを採用しない'; mode=""
  mc_test_run 'gh pr merge 7 --squash --subject "安全"'; mc_test_assert deny 'subjectのみ指定では既定本文を検査'
  jq --arg ref "$ref" --arg other_ref "$other_ref" '.data.node.viewerMergeHeadlineText="fix: \($ref) 危険" | .data.node.viewerMergeBodyText=""' "$tmp/base.json" >"$response"
  mc_test_run "gh pr merge 7 --squash --body \"Refs ${ref}\""; mc_test_assert deny 'bodyのみ指定では既定件名を検査'
  mc_test_run "gh pr merge 7 --squash --subject '' --body 'Refs ${ref}'"; mc_test_assert deny '空subjectは既定件名へ戻る'
  mc_test_run "gh pr merge 7 --squash --subject '安全' --body ''"; mc_test_assert silent '明示空bodyは有効'
  cp "$tmp/base.json" "$response"
  mc_test_run "gh pr merge 7 -s -t '日本語 Bob'\\''s 安全' -b 'Refs ${ref}
'"; mc_test_assert silent '単引用の連結とUnicode/末尾LF'
  mc_test_run 'echo "gh pr merge 7 --squash $VAR"'; mc_test_assert silent '説明文字列はコマンドではない'
  mc_test_run $'cat <<\'DOC\'\ngh pr merge 7 --squash\nDOC'; mc_test_assert silent 'heredoc本文はデータ'
  mc_test_run '# gh pr merge 7 --squash'; mc_test_assert silent 'コメントはデータ'
  mc_test_run 'gh pr merge "$PR" --squash'; mc_test_assert deny '未解決変数のmergeは件名を検査できないので止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 未解決変数のmergeは照会しない'; else bad 'merge hook: 未解決変数のmergeを照会した'; fi
  mc_test_run "gh pr merge 7 --squash --subject safe --body fi'x: ${ref} literal'"; mc_test_assert deny '引用を連結したliteral値も検査'
  mc_test_run 'command gh pr merge 7 --squash'; mc_test_assert deny 'command wrapperの実行位置'
  mc_test_run 'env -u GH_TOKEN gh pr merge 7 --squash'; mc_test_assert deny 'env optionの未解決環境ではmergeを止める'
  mc_test_run 'command -p gh pr merge 7 --squash'; mc_test_assert deny 'command optionの未解決環境ではmergeを止める'
  mc_test_run '/another/bin/gh pr merge 7 --squash'; mc_test_assert deny '別path ghのmergeは照会実体を確定できないので止める'
  mc_test_run 'command -p echo "gh pr merge 7 --squash"'; mc_test_assert silent 'wrapper越しの説明文字列もデータ'
  mc_test_run 'env FF_MERGE_CLOSING_ACK=1 gh pr merge 7 --squash'; mc_test_assert note '同じ実行位置のACK'
  mc_test_run 'echo FF_MERGE_CLOSING_ACK=1; gh pr merge 7 --squash'; mc_test_assert deny '前段echoのACKは無効'
  mc_test_run 'FF_EFFORT_ACTUAL_ACK=1 gh pr merge 7 --squash'; mc_test_assert deny '工数ACKでclosingを免除しない'
  mc_test_run "gh pr merge 7 --squash --subject safe --body \"Refs ${ref}\"; gh pr merge 7 --squash"; mc_test_assert deny '2個目のmergeも検査'
  mc_test_run "gh pr merge 7 --squash --subject safe --body \"Refs ${ref}\"; gh pr merge 7 --squash --subject safe --body \"Refs ${ref}\"; gh pr merge 7 --squash"; mc_test_assert note '上限以後を未検査と通知'
  jq '.data.node.isMergeQueueEnabled=true' "$tmp/base.json" >"$response"
  mc_test_run "gh pr merge 7 --squash --subject safe --body \"Refs ${ref}\""; mc_test_assert note 'queueのmessage無視を通知'
  mc_test_run 'gh pr merge 7 --squash --admin'; mc_test_assert deny 'admin queue bypassは通常message'
  jq '.data.node.mergeStateStatus="BLOCKED"' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash --auto'; mc_test_assert note '将来autoの既定を保証しない'
  mc_test_run 'gh pr merge 7 --squash --disable-auto'; mc_test_assert silent 'disable-autoはmergeしない'
  cp "$tmp/base.json" "$response"
  mc_test_run 'gh pr merge 7 --merge'; mc_test_assert silent 'merge戦略はsquash対象外'
  printf 'Refs %s\n' "$ref" >"$tmp/work/body.txt"
  mc_test_run 'gh pr merge 7 --squash --subject safe --body-file body.txt'; mc_test_assert silent '既存regular body-fileをsnapshot読取'
  # Drive-letter body-file (Issue `#2367`): MSYS/Cygwin reads C:/… as absolute, other OSes join it to the
  # hook cwd. The C: directory exists only under the process cwd, so the two rules give deny vs note.
  case "${OSTYPE:-}" in
    msys* | cygwin*) ok 'merge hook: (real MSYS/Cygwin host: C:/… is a real drive, drive body-file cases not run)'; ok 'merge hook: (same — count only)' ;;
    *)
      mkdir -p "$tmp/drive/C:"
      printf 'fix: %s literal\n' "$ref" >"$tmp/drive/C:/body.txt"
      mc_prev_pwd="$PWD"
      cd "$tmp/drive" || return 1
      OSTYPE=msys mc_test_run 'gh pr merge 7 --squash --subject safe --body-file C:/body.txt'; mc_test_assert deny 'MSYSではC:/のbody-fileを絶対パスとして読む'
      OSTYPE=linux-gnu mc_test_run 'gh pr merge 7 --squash --subject safe --body-file C:/body.txt'; mc_test_assert note '他のOSではC:/のbody-fileをcwdへ連結する'
      cd "$mc_prev_pwd" || return 1
      ;;
  esac
  mc_test_run 'touch body.txt; gh pr merge 7 --squash --subject safe --body-file body.txt'; mc_test_assert note '先行生成のbody-fileは不明'
  mc_test_run 'gh pr merge 7 --squash --body-file -'; mc_test_assert note 'stdin bodyは未確定'
  mc_test_run 'cd /tmp && gh pr merge 7 --squash'; mc_test_assert deny '先行cwd変更のsquashは件名を検査できないので止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 先行cwd変更は照会しない'; else bad 'merge hook: 先行cwd変更を照会した'; fi
  mc_test_run 'ROOT=/tmp; cd "$ROOT" && gh pr merge 7 --squash --delete-branch'; mc_test_assert deny '代入と先行cdのsquashは通さない'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 代入と先行cdは照会しない'; else bad 'merge hook: 代入と先行cdを照会した'; fi
  mc_test_run 'cd /tmp && gh pr merge 7 --squash --repo owner/repo'; mc_test_assert deny '明示repoは先行cdの後も件名を検査する'
  if [ -s "$tmp/gh-calls" ]; then ok 'merge hook: 明示repoは先行cdの後も照会する'; else bad 'merge hook: 明示repoが先行cdで照会されなかった'; fi
  mc_test_run 'gh --repo owner/repo pr merge 7 --squash'; mc_test_assert deny 'global flagの後ろのmergeは止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: global flagのmergeは照会しない'; else bad 'merge hook: global flagのmergeを照会した'; fi
  mc_test_run 'FF_MERGE_CLOSING_ACK=1 cd /tmp && gh pr merge 7 --squash'; mc_test_assert deny '別セグメントのACKは先行cdのmergeを通さない'
  mc_test_run 'cd /tmp && FF_MERGE_CLOSING_ACK=1 gh pr merge 7 --squash'; mc_test_assert note '同じmergeのACKは先行cdでも通す'
  mc_test_run 'timeout 10 gh pr merge 7 --squash'; mc_test_assert deny 'timeoutの中のmergeは止める'
  mc_test_run 'echo "cd \"$ROOT\" && gh pr merge 7 --squash"'; mc_test_assert silent '引用の中の複合mergeは実行ではない'
  # Both repository polarities prevent a safe original PR from hiding an unsafe target,
  # or an unsafe original PR from creating a recovery command for the wrong target.
  local polarity transition context_count=0 transition_count=0 wrapper_count=0 wrapper_case
  mode=context
  for polarity in original-safe original-conflict; do
    context_count=$((context_count+1))
    if [ "$polarity" = original-safe ]; then
      jq '.data.node.body="safe"' "$tmp/base.json" >"$response"
      cp "$tmp/base.json" "$tmp/other.json"
    else
      cp "$tmp/base.json" "$response"
      jq '.data.node.body="safe"' "$tmp/base.json" >"$tmp/other.json"
    fi
    jq '.data.node.id="PR_other" | .data.node.url="https://github.com/owner/other/pull/7" | .data.node.repository={nameWithOwner:"owner/other",url:"https://github.com/owner/other"}' "$tmp/other.json" >"$tmp/other-next.json"
    mv "$tmp/other-next.json" "$tmp/other.json"
    for transition in 'cd "$TARGET"' 'pushd "$TARGET"' 'popd "$COUNT"' 'command cd "$TARGET"' 'export GH_REPO=owner/other' 'export GH_REPO="$TARGET"' 'unset GH_REPO' 'GH_REPO=owner/other' 'GH_REPO="$TARGET"' 'HARMLESS="$VALUE" cd "$TARGET"' 'HARMLESS="$VALUE" export GH_REPO=owner/other' '"$PREFIX" cd "$TARGET"'; do
      transition_count=$((transition_count+1))
      mc_test_run "$transition; gh pr merge 7 --squash"
      mc_test_assert deny "$polarity: $transition 後のmergeは止める"
      if [ ! -s "$tmp/gh-calls" ] && case "$out" in *MERGE_COMMAND_BEGIN*) false ;; *) true ;; esac; then ok "merge hook: $polarity: $transition は元repoを照会/復旧しない"; else bad "merge hook: $polarity: $transition が元repoを照会/復旧した"; fi
    done
    mc_test_run 'gh pr merge 7 --squash --repo owner/other'
    if [ "$polarity" = original-safe ]; then mc_test_assert deny 'context stub: 実対象だけの抵触を識別'; else mc_test_assert silent 'context stub: 元repoだけの抵触は実対象へ混ぜない'; fi
    mc_test_run 'gh pr merge 7 --squash' "$tmp/other"
    if [ "$polarity" = original-safe ]; then mc_test_assert deny 'context stub: 別cwdの実対象だけの抵触を識別'; else mc_test_assert silent 'context stub: 別cwdへ元repo抵触を混ぜない'; fi
    mc_test_run 'export GH_REPO=owner/other; gh pr merge 7 --squash --repo owner/repo'
    if [ "$polarity" = original-safe ]; then mc_test_assert silent '明示repoは先行GH_REPOより優先して安全'; else mc_test_assert deny '明示repoは先行GH_REPOより優先して抵触'; fi
    mc_test_run 'cd "$TARGET"; gh pr merge 7 --squash --repo owner/repo'
    if [ "$polarity" = original-safe ]; then mc_test_assert silent '未解決cwd後も明示repoを検査して安全'; else mc_test_assert deny '未解決cwd後も明示repoを検査して抵触'; fi
    mc_test_run 'HARMLESS="$VALUE" cd "$TARGET"; gh pr merge 7 --squash --repo owner/repo'; mc_test_assert deny '未解決prefix後は明示repoでもmergeを止める'
    if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 未解決prefix後の明示repoも照会しない'; else bad 'merge hook: 未解決prefix後の明示repoを元環境で照会した'; fi
    mc_test_run 'HARMLESS=value gh pr merge 7 --squash --repo owner/repo'
    if [ "$polarity" = original-safe ]; then mc_test_assert silent '確定した無関係prefixと明示repoは安全'; else mc_test_assert deny '確定した無関係prefixと明示repoも抵触を検査'; fi
    mc_test_run 'HARMLESS=value cd "$TARGET"; gh pr merge 7 --squash --repo owner/repo'
    if [ "$polarity" = original-safe ]; then mc_test_assert silent '確定prefixのcwd変更後も明示repoは安全'; else mc_test_assert deny '確定prefixのcwd変更後も明示repoの抵触を検査'; fi
    mc_test_run 'echo "$VALUE"; gh pr merge 7 --squash --repo owner/repo'
    if [ "$polarity" = original-safe ]; then mc_test_assert silent 'echoの未解決値は後続の明示repoへ混ぜない'; else mc_test_assert deny 'echoの未解決値でも後続明示repoを検査'; fi
    mc_test_run 'export HARMLESS="$VALUE"; gh pr merge 7 --squash --repo owner/repo'
    if [ "$polarity" = original-safe ]; then mc_test_assert silent '無関係exportの未解決値でも明示repoは安全'; else mc_test_assert deny '無関係exportの未解決値でも明示repoを検査'; fi
    # R2 wrapper composition: classify the executable before restoring its arguments.
    for wrapper_case in 'command -p cd "$TARGET"' 'command -- cd "$TARGET"' 'command -p -- cd "$TARGET"' "command -p cd '$tmp/other'" "command -- cd '$tmp/other'" 'command -p pushd "$TARGET"' 'command -- popd "$COUNT"' 'command -p export GH_REPO=owner/other'; do
      wrapper_count=$((wrapper_count+1))
      mc_test_run "$wrapper_case; gh pr merge 7 --squash"; mc_test_assert deny "$polarity: wrapper $wrapper_case 後のmergeは止める"
      if [ ! -s "$tmp/gh-calls" ] && case "$out" in *MERGE_COMMAND_BEGIN*) false ;; *) true ;; esac; then ok "merge hook: $polarity: wrapperは元repoを照会/復旧しない"; else bad "merge hook: $polarity: wrapperが元repoを照会/復旧した"; fi
    done
    for wrapper_case in 'command -p echo "cd $TARGET; gh pr merge 7 --squash"' 'command -- echo "gh pr merge 7 --squash $VALUE"' 'command -v cd "$TARGET"' 'command -V cd "$TARGET"' 'command -pv cd "$TARGET"' 'env -u cd echo "gh pr merge 7 --squash"' 'env -u gh echo "gh pr merge 7 --squash"' 'env -u "$NAME" echo "gh pr merge 7 --squash"' 'env -u GH_REPO cd "$TARGET"' 'env cd "$TARGET"' 'env GH_REPO=owner/other' 'command -v export GH_REPO=owner/other'; do
      wrapper_count=$((wrapper_count+1))
      mc_test_run "$wrapper_case; gh pr merge 7 --squash"
      if [ "$polarity" = original-safe ]; then mc_test_assert silent "$polarity: 非実行/外部wrapperの親文脈は安全"; else mc_test_assert deny "$polarity: 非実行/外部wrapper後の抵触を検査"; fi
    done
    for wrapper_case in 'command -p cd "$TARGET"' 'command -- cd "$TARGET"'; do
      wrapper_count=$((wrapper_count+1))
      mc_test_run "$wrapper_case; gh pr merge 7 --squash --repo owner/other"
      if [ "$polarity" = original-safe ]; then mc_test_assert deny 'wrapper cwd変更後の明示repoだけの抵触を検査'; else mc_test_assert silent 'wrapper cwd変更後も明示repoへ元repo抵触を混ぜない'; fi
      if case "$(cat "$tmp/gh-calls")" in 'pr view 7 --repo owner/other --json id,url'*) true ;; *) false ;; esac; then ok 'merge hook: wrapper後もselectorと明示repoを維持'; else bad 'merge hook: wrapper後のselector/repoが違う'; fi
    done
    for wrapper_case in gh 'command gh'; do
      wrapper_count=$((wrapper_count+1))
      mc_test_run "$wrapper_case pr merge 7 --squash --repo owner/repo"
      if [ "$polarity" = original-safe ]; then mc_test_assert silent '既知selector/通常gh wrapperは安全'; else mc_test_assert deny '既知selector/通常gh wrapperの抵触を検査'; fi
      if case "$(cat "$tmp/gh-calls")" in 'pr view 7 --repo owner/repo --json id,url'*) true ;; *) false ;; esac; then ok 'merge hook: 通常gh/command ghのselectorを維持'; else bad 'merge hook: 通常gh/command ghのselector欠落'; fi
    done
    # R2 wrapper composition end.
  done
  if [ "$context_count" -eq 2 ] && [ "$transition_count" -eq 24 ]; then ok 'merge hook: contextの2極性/24遷移を実走'; else bad 'merge hook: contextの極性/遷移集合が空/欠落'; fi
  if [ "$wrapper_count" -eq 48 ]; then ok 'merge hook: wrapperの2極性48ケースを実走'; else bad 'merge hook: wrapperのcase集合が空/欠落'; fi
  mode=""; cp "$tmp/base.json" "$response"
  # Argument text is not an executed merge. builtin and grouping see a prior cd.
  mc_test_run 'timeout 10 echo "gh pr merge 7 --squash"'; mc_test_assert silent 'timeout越しの説明文字列は実行ではない'
  mc_test_run 'sudo echo "gh pr merge 7 --squash"'; mc_test_assert silent 'sudo越しの説明文字列は実行ではない'
  mc_test_run 'gh issue create --body "gh pr merge 7 --squash"'; mc_test_assert silent '別サブコマンドの引数はmergeではない'
  mc_test_run 'gh issue edit 1 --body "gh pr merge はまだ"'; mc_test_assert silent 'issue editの本文はmergeではない'
  mc_test_run 'GH_PAGER=cat gh issue edit 1 --body "gh pr merge はまだ"'; mc_test_assert silent 'gh環境の前置代入もmergeでないことが明らかなら通知しない'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: gh環境の前置代入は照会しない'; else bad 'merge hook: gh環境の前置代入を照会した'; fi
  # マージを実行しないことが字面で明らかな操作には「検査を省略した」と出さない（Issue `#3316`）。
  local clear_count=0 clear_case
  while IFS= read -r clear_case; do
    [ -n "$clear_case" ] || continue
    clear_count=$((clear_count+1))
    mc_test_run "$clear_case"; mc_test_assert silent "マージでないことが明らか: $clear_case"
    if [ -s "$tmp/gh-calls" ]; then bad "merge hook: マージでない操作で照会した: $clear_case"; fi
  done <<'CLEAR'
gh pr view "$PR" --json state,mergedAt
gh pr view $PR --json state,mergedAt --jq .state
gh pr view "$PR" -R "$REPO" --json mergeCommit --jq .mergeCommit.oid
gh -R "$REPO" pr view 12 --json mergedAt
gh -R owner/repo pr view 12 --json mergedAt
gh --repo="$OWNER/$NAME" pr view 12 --json mergedAt
gh pr -R "$REPO" view 12 --json mergedAt
STATE="$(gh pr view 12 --json state,mergedAt --jq .state)"
STATE="$(gh pr view "$PR" --json state,mergedAt --jq '.state')"; echo "$STATE"
STATE=$(gh pr view "$PR" --json mergedAt | jq -r .mergedAt)
export STATE="$(gh pr view "$PR" --json mergedAt)"
if [ "$(gh pr view 12 --json state,mergedAt)" = MERGED ]; then echo ok; fi
for p in $PRS; do gh pr view "$p" --json mergedAt; done
gh pr list --search "$Q" --json number,mergedAt
gh pr list --head "$(git branch --show-current)" --json mergedAt
gh pr checks "$PR" && gh pr view "$PR" --json mergedAt
gh pr comment "$PR" --body "please merge"
D="$HOME/abcd"; gh pr view 12 --json mergedAt
cd "$DIR" && gh pr view "$PR" --json mergedAt && git pull
GH_REPO=o/r gh pr view "$PR" --json mergedAt
env FOO="$X" gh pr view 12 --json mergedAt
gh api "repos/$R/pulls/$N" --jq .merged_at
gh issue comment "$N" --body "merge した"
export GH_REPO="$R"; gh pr view 12 --json mergedAt
cd "$HOME/gh-work" && gh pr view "$PR" --json mergedAt
echo gh merge; GH_REPO="$R" gh pr view "$PR" --json state
gh pr view "$PR" --json mergedAt --jq "$(git log --grep "gh pr merge" -1 --format=%s)"
GH_EDITOR=true GH_PAGER= gh pr edit "$PR" --body merge
CLEAR
  if [ "$clear_count" -eq 28 ]; then ok 'merge hook: マージでない操作の集合を全件実走'; else bad "merge hook: マージでない操作の集合が空/欠落 ($clear_count)"; fi
  # 本文を heredoc で渡す PR 作成も、本文に merge の語があるだけでは通知しない
  mc_test_run "$(printf 'gh pr create --title "$T" --body "$(cat <<%sEOF%s\nmerge の説明\nEOF\n)"' "'" "'")"; mc_test_assert silent 'マージでないことが明らか: heredoc本文のpr create'
  # 曖昧な形は今までどおり通知する。通知は未検査・操作を止めていないこと・手で確かめる方法を伝え、入力の値は出さない
  local unclear_count=0
  while IFS= read -r clear_case; do
    [ -n "$clear_case" ] || continue
    unclear_count=$((unclear_count+1))
    mc_test_run "$clear_case"; mc_test_assert note "マージでないと言い切れない: $clear_case"
    if printf '%s' "$out" | jq -e '.systemMessage == .hookSpecificOutput.additionalContext and (.systemMessage | contains("未検査") and contains("操作を止めていません") and contains("finish.sh precheck") and contains("gh pr view <PR番号>") and (contains("SECRETISH") | not))' >/dev/null 2>&1; then
      ok "merge hook: 未検査・続行・手動確認を伝え、値を出さない: $clear_case"
    else bad "merge hook: 通知の内容が足りない/値が漏れた: $clear_case (out=[$out])"; fi
  done <<'UNCLEAR'
X="$(gh pr merge 12 --squash --subject SECRETISH)"
X=$(gh pr merge "$SECRETISH" --squash)
gh pr view "$(gh pr merge 5 --squash)" --json mergedAt
gh pr view "$(echo "$(gh pr merge 5 --squash)")" --json mergedAt
gh pr view "$SECRETISH" --json mergedAt --jq "$(eval "$SECRETISH")"
gh pr view "$PR" --json mergedAt > >(gh pr merge 5)
gh pr view "$SECRETISH" --json mergedAt --jq =(gh pr merge 5 --squash)
gh pr view "`gh pr merge 5`" --json mergedAt
gh pr "$SECRETISH" merge
gh "$SECRETISH" merge
gh $SECRETISH pr view --json mergedAt
gh -R $SECRETISH pr view 12 --json mergedAt
gh -R "$@" pr view 12 --json mergedAt
gh -R "${SECRETISH[@]}" pr view 12 --json mergedAt
GH_REPO="$SECRETISH" gh "$SUB" merge
gh api -X PUT "repos/$R/pulls/$SECRETISH/merge"
gh api "repos/$R/pulls/$SECRETISH/merge" --method "$M"
gh api graphql -f query="mutation { mergePullRequest $SECRETISH }"
gh api "$SECRETISH" "repos/$R/pulls/5/merge"
gh api "-X" PUT "repos/$R/pulls/$SECRETISH/merge"
gh api $SECRETISH --jq .merged_at
gh alias set x "$SECRETISH merge"
gh codespace ssh -- "gh pr merge $SECRETISH"
Y="$(M=merge; gh pr $M 5)" gh pr comment 1 --body merge
gh pr view "$SECRETISH" --json mergedAt --jq$(gh pr merge 5 --squash)=$(echo .mergedAt)
gh pr view "$SECRETISH" --json mergedAt --j$(gh pr merge 5 --squash)q="$(echo .mergedAt)"
echo gh merge; GH_REPO="$SECRETISH" gh pr "$SUB" 5 --squash
echo gh merge; HOME="$SECRETISH" gh "$SUB" 5 --body cd
X=$(git rebase --exec "gh pr merge 5" "$SECRETISH")
gh pr view "$SECRETISH" --json mergedAt --jq "$(git ls-remote --upload-pack "gh pr merge 5" "$B")"
X=$(gh -R {o/SECRETISH,pr,merge,5,--squash,--subject} status)
X=$(gh -R SECRETISH{,pr,merge,5,--squash,--subject} status)
X=$(gh pr -R {o/SECRETISH,merge,5,--squash,--subject} view)
X=$(gh -R SECRETISH* status merge)
X=$(gh -R {o/SECRETISH,pr,merge,5,--subject}"$V" status)
GH_EDITOR='gh pr merge 5 --squash --subject SECRETISH' gh pr edit 5
env GH_PAGER="gh pr merge $SECRETISH" gh pr view 5
GH_BROWSER="$SECRETISH" gh pr view 5 --web; echo gh merge
gh pr view ${(e)SECRETISH} merge
gh pr view "${SECRETISH@P}" merge
GIT_SSH_COMMAND='gh pr merge 5 --squash --subject SECRETISH' gh pr checkout "$N"
UNCLEAR
  if [ "$unclear_count" -eq 41 ]; then ok 'merge hook: 曖昧な操作の集合を全件実走'; else bad "merge hook: 曖昧な操作の集合が空/欠落 ($unclear_count)"; fi
  # 通知の要否を決める字句解析は、1 回の呼び出しで 32 回まで。超えた分は調べずに知らせる（置換の中の区間が多い
  # 入力で時間切れになると、同じ呼び出しの後ろにあるマージの拒否が消えるため）。回数は呼び出し全体で数える
  local clear_many='jq' clear_split='' clear_index=1
  while [ "$clear_index" -lt 40 ]; do clear_many="$clear_many|jq"; clear_split="$clear_split \"\$(jq a)\""; clear_index=$((clear_index+1)); done
  mc_test_run "gh pr view \"\$N\" --json mergedAt \"\$(jq|jq|jq|jq|jq|jq|jq|jq)\""; mc_test_assert silent '置換の中の区間が上限に収まれば、通知しない'
  mc_test_run "gh pr view \"\$N\" --json mergedAt \"\$($clear_many)\""; mc_test_assert note '1 つの置換の区間が多すぎる入力は、調べずに知らせる'
  mc_test_run "gh pr view \"\$N\" --json mergedAt$clear_split"; mc_test_assert note '置換の数が多すぎる入力は、調べずに知らせる'
  mc_test_run "gh pr view \"\$N\" --json mergedAt \"\$($clear_many)\"
gh pr merge \"\$N\" --squash"; mc_test_assert deny '上限を超えた入力の後ろのマージも止める'
  # 語と区間の数にも上限がある。空の区間（置換の中の空行）も数える
  local clear_blank clear_words
  clear_blank="$(printf '%600s' '' | tr ' ' '\n'; printf jq)"; clear_words="$(printf '%600s' '' | sed 's/ / a/g')"
  mc_test_run "gh pr view \"\$N\" --json mergedAt \"\$($clear_blank)\""; mc_test_assert note '置換の中の空行が多すぎる入力は、調べずに知らせる'
  mc_test_run "gh pr view \"\$N\" --json mergedAt$clear_words"; mc_test_assert note '語が多すぎる入力は、調べずに知らせる'
  mc_test_run "gh pr view \"\$N\" --json mergedAt \"\$($clear_blank)\"
gh pr merge \"\$N\" --squash"; mc_test_assert deny '空行が多すぎる入力の後ろのマージも止める'
  # 明らかにマージでない操作と同居していても、マージは止める
  for clear_case in 'gh pr view "$PR" --json mergedAt; gh pr merge "$PR" --squash' 'STATE="$(gh pr view "$PR" --json mergedAt)"; gh pr merge "$PR" --squash' 'D="$HOME/abcd"; gh pr merge 7 --squash' \
    'STATE="$(gh pr view 7 --json mergedAt)" gh pr merge 7 --squash' 'gh -R "$REPO" pr merge 7 --squash' 'gh pr view 7 --json mergedAt && gh pr merge 7 --squash'; do
    mc_test_run "$clear_case"; mc_test_assert deny "同居するmergeは止める: $clear_case"
  done
  # ACK は利用者が選んだ省略なので、手で確かめる案内を付けない
  mc_test_run 'FF_MERGE_CLOSING_ACK=1 gh pr merge 7 --squash'
  if printf '%s' "$out" | jq -e '.systemMessage | contains("FF_MERGE_CLOSING_ACK=1により検査を省略しました") and (contains("finish.sh precheck") | not)' >/dev/null 2>&1; then ok 'merge hook: ACKの省略は案内を足さず知らせる'; else bad "merge hook: ACKの通知が違う (out=[$out])"; fi
  # 変異: 判定を外す / 緩めると、上の 2 つの集合がそれぞれ赤になることを写しで確かめる
  local clear_real="$hook" clear_mut="$tmp/mc-mut"
  mkdir -p "$clear_mut/tests" "$clear_mut/scripts"
  cp -R "$PLUGIN_ROOT/hooks" "$clear_mut/hooks"; cp -R "$PLUGIN_ROOT/scripts/lib" "$clear_mut/scripts/lib"; cp -R "$PLUGIN_ROOT/tests/lib" "$clear_mut/tests/lib"
  hook="$clear_mut/hooks/guard-merge-closing-keyword.sh"
  mc_clear_mutate() { # <label> <sed式>
    sed "$2" "$clear_real" >"$hook"
    if cmp -s "$clear_real" "$hook"; then bad "merge hook: $1 の変異が当たっていない"; return 1; fi
  }
  if mc_clear_mutate MC-CLEAR-M1 's/^mc_clearly_not_merge() {$/mc_clearly_not_merge() { return 1/'; then
    mc_test_run 'gh pr view "$PR" --json state,mergedAt'; mc_test_assert note 'MC-CLEAR-M1: 判定を外すと状態照会へ通知が戻る'
  fi
  if mc_clear_mutate MC-CLEAR-M2 's/^mc_clear_value() {$/mc_clear_value() { return 0/'; then
    mc_test_run 'gh pr view "$(gh pr merge 5 --squash)" --json mergedAt'; mc_test_assert silent 'MC-CLEAR-M2: 置換の中を見ないと隠れたmergeの通知が消える'
  fi
  if mc_clear_mutate MC-CLEAR-M3 's/^mc_clear_single() {$/mc_clear_single() { return 0/'; then
    mc_test_run 'gh -R $SECRETISH pr view 12 --json mergedAt'; mc_test_assert silent 'MC-CLEAR-M3: 単語分割する値を許すと曖昧なglobal flagの通知が消える'
  fi
  if mc_clear_mutate MC-CLEAR-M6 "s/^  case .*!.*'{'\*) return 1 ;; esac\$//"; then
    mc_test_run 'X=$(gh -R {o/r,pr,merge,5,--squash,--subject} status)'; mc_test_assert silent 'MC-CLEAR-M6: ブレース展開を1語とみなすと、展開後のmergeの通知が消える'
  fi
  if mc_clear_mutate MC-CLEAR-M4 's/^      case "\${clear_inner%%=\*}" in .*$//'; then
    mc_test_run 'gh pr view "$PR" --json mergedAt --jq$(gh pr merge 5 --squash)=$(echo .mergedAt)'; mc_test_assert silent 'MC-CLEAR-M4: オプション名を確かめないと、名前に隠れたmergeの通知が消える'
  fi
  if mc_clear_mutate MC-CLEAR-M5 's/^  case "\$1" in \*\[Gg\]\[Hh\]\*) ;; /  case "$1" in *gh*merge*) ;; /'; then
    mc_test_run 'echo gh merge; GH_REPO="$R" gh pr "$SUB" 5 --squash'; mc_test_assert silent 'MC-CLEAR-M5: mergeの綴りが無いことを根拠にすると、サブコマンドが変数の回の通知が消える'
  fi
  if mc_clear_mutate MC-CLEAR-M8 's/^MC_CLEAR_LEX_MAX=32$/MC_CLEAR_LEX_MAX=99999/'; then
    mc_test_run "gh pr view \"\$N\" --json mergedAt \"\$($clear_many)\""; mc_test_assert silent 'MC-CLEAR-M8: 回数の上限を外すと、区間が多い入力も最後まで調べる'
  fi
  if mc_clear_mutate MC-CLEAR-M11 's/^MC_CLEAR_STEP_MAX=512$/MC_CLEAR_STEP_MAX=99999/'; then
    mc_test_run "gh pr view \"\$N\" --json mergedAt \"\$($clear_blank)\""; mc_test_assert silent 'MC-CLEAR-M11: 語と区間の上限を外すと、空行が多い入力も最後まで調べる'
  fi
  if mc_clear_mutate MC-CLEAR-M9 's/^          \*EDITOR|VISUAL.*$//'; then
    mc_test_run "GH_EDITOR='gh pr merge 5 --squash' gh pr edit 5"; mc_test_assert silent 'MC-CLEAR-M9: 起動するプログラムの指定を見ないと、値に書いたmergeの通知が消える'
  fi
  if mc_clear_mutate MC-CLEAR-M10 '/zsh の展開フラグ/{n;d;}'; then
    mc_test_run 'gh pr view ${(e)X} merge'; mc_test_assert silent 'MC-CLEAR-M10: 展開フラグを見ないと、変数の中のmergeの通知が消える'
  fi
  if mc_clear_mutate MC-CLEAR-M7 's/^      case "\$MC_CLEAR_GIT" in .*$/      case "$clear_raw" in [a-z]*) clear_state=args; continue ;; esac/'; then
    mc_test_run 'X=$(git rebase --exec "gh pr merge 5" "$B")'; mc_test_assert silent 'MC-CLEAR-M7: gitのサブコマンドを問わないと、--execに渡したmergeの通知が消える'
  fi
  hook="$clear_real"
  mc_test_run 'gh "pr" merge "$PR" --squash'; mc_test_assert deny '引用したprでも未解決変数のmergeは止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 引用したprの未解決mergeは照会しない'; else bad 'merge hook: 引用したprの未解決mergeを照会した'; fi
  mc_test_run 'gh "pr" merge 7 --squash'; mc_test_assert deny '引用したprのsquashも件名を検査する'
  if [ -s "$tmp/gh-calls" ]; then ok 'merge hook: 引用したprのsquashは照会する'; else bad 'merge hook: 引用したprのsquashを照会しなかった'; fi
  mc_test_run 'builtin cd /other && gh pr merge 7 --squash --delete-branch'; mc_test_assert deny 'builtin cdのsquashは件名を検査できないので止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: builtin cdは照会しない'; else bad 'merge hook: builtin cdを照会した'; fi
  mc_test_run '{ cd /other && gh pr merge 7 --squash --delete-branch; }'; mc_test_assert deny 'ブレース内の先行cdは件名を検査できないので止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: ブレース内の先行cdは照会しない'; else bad 'merge hook: ブレース内の先行cdを照会した'; fi
  mc_test_run '( cd /other && gh pr merge 7 --squash --delete-branch )'; mc_test_assert deny '括弧内の先行cdは件名を検査できないので止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 括弧内の先行cdは照会しない'; else bad 'merge hook: 括弧内の先行cdを照会した'; fi
  mc_test_run 'builtin cd /other && gh pr merge 7 --squash --repo owner/repo'; mc_test_assert deny '明示repoはbuiltin cdの後も件名を検査する'
  if [ -s "$tmp/gh-calls" ]; then ok 'merge hook: 明示repoはbuiltin cdの後も照会する'; else bad 'merge hook: 明示repoがbuiltin cdで照会されなかった'; fi
  mc_test_run '{ cd /other && gh pr merge 7 --squash --repo owner/repo; }'; mc_test_assert deny '明示repoはブレース内の先行cdの後も件名を検査する'
  if [ -s "$tmp/gh-calls" ]; then ok 'merge hook: 明示repoはブレース内の先行cdの後も照会する'; else bad 'merge hook: 明示repoがブレース内の先行cdで照会されなかった'; fi
  mc_test_run 'bash -c "gh pr merge 7 --squash"'; mc_test_assert deny 'bash -cの中のmergeは止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: bash -cのmergeは照会しない'; else bad 'merge hook: bash -cのmergeを照会した'; fi
  mc_test_run 'bash -c "echo \"gh pr merge 7 --squash\""'; mc_test_assert silent 'bash -cの説明文字列は実行ではない'
  mc_test_run 'bash -lc "gh pr merge 7 --squash"'; mc_test_assert deny 'bash -lcの中のmergeは止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: bash -lcのmergeは照会しない'; else bad 'merge hook: bash -lcのmergeを照会した'; fi
  mc_test_run 'bash -c "echo ready; gh pr merge 7 --squash"'; mc_test_assert deny 'bash -cの複文にあるmergeは止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: bash -cの複文は照会しない'; else bad 'merge hook: bash -cの複文を照会した'; fi
  mc_test_run 'bash -c "echo ready; echo done"'; mc_test_assert silent 'bash -cの複文echoは実行mergeではない'
  mc_test_run 'bash -lc "echo ready"'; mc_test_assert silent 'bash -lcのechoは実行mergeではない'
  mc_test_run 'bash -o pipefail -c "gh pr merge 7 --squash"'; mc_test_assert deny 'bash -oの後のmergeは止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: bash -oのmergeは照会しない'; else bad 'merge hook: bash -oのmergeを照会した'; fi
  mc_test_run 'bash -o pipefail -c "echo \"gh pr merge 7 --squash\""'; mc_test_assert silent 'bash -oの後の説明文字列は実行ではない'
  mc_test_run 'gh pr merge 7 --merge --json'; mc_test_assert silent 'squash以外の未知flagは止めない'
  mc_test_run 'gh pr merge 7 --squash --json'; mc_test_assert deny 'squashの未知flagは照会前に止める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: squashの未知flagは照会しない'; else bad 'merge hook: squashの未知flagを照会した'; fi
  for wrapper_case in 'command -v gh pr merge 7 --squash' 'command -V gh pr merge 7 --squash'; do
    mc_test_run "$wrapper_case"; mc_test_assert silent 'command lookupだけならmergeを実行しない'
    if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: command lookupはgh照会しない'; else bad 'merge hook: command lookupをmergeと混同'; fi
  done
  mc_test_run 'echo "export GH_REPO=owner/other; cd \"$TARGET\""; gh pr merge 7 --squash'; mc_test_assert deny 'echo内の環境/cwd説明は状態を変えない'
  mc_test_run 'export HARMLESS=value; gh pr merge 7 --squash'; mc_test_assert deny '無関係なexportは検査を妨げない'
  mc_test_run 'export GH_HOST=other.example; gh pr merge 7 --squash --repo owner/repo'; mc_test_assert deny 'GH_HOST未確定はowner/repo指定でもmergeを止める'
  jq '.data.node.commits.totalCount=2 | .data.node.commits.nodes += [{commit:{oid:("c"*40),messageHeadline:"safe neighbor",messageBody:""}}]' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny '複数commit中の抵触を拒否'
  if case "$out" in *commit:cccccccc*) false ;; *commit:bbbbbbbb*) true ;; *) false ;; esac; then ok 'merge hook: 抵触行に一致するcommitだけを供給源表示'; else bad 'merge hook: 非抵触の隣接commitを混同/抵触元欠落'; fi
  jq '.data.node.commits.nodes[0].commit.messageBody={}' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny '任意の供給源表示が失敗しても既知denyを保つ'
  if case "$out" in *commit:bbbbbbbb*) false ;; *) true ;; esac; then ok 'merge hook: 表示失敗時に供給源を断定しない'; else bad 'merge hook: 表示失敗時の供給源が残った'; fi
  cp "$tmp/base.json" "$response"
  jq 'del(.data.node.isMergeQueueEnabled)' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note 'JSON必須field欠損を通知'
  cp "$tmp/base.json" "$response"
  jq --arg ref "$ref" --arg other_ref "$other_ref" '.data.node.viewerMergeBodyText="fix: \($ref) 一行\nfix: \($ref) 二行\nfix: \($ref) 三行\nfix: \($ref) 四行\n"' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny '複数行の同一Refs抵触を拒否'
  recovery="$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecisionReason' | awk '/^MERGE_COMMAND_BEGIN$/ {on=1;next} /^MERGE_COMMAND_END$/ {on=0} on')"
  if [ -n "$recovery" ]; then mc_test_run "$recovery"; mc_test_assert silent '全抵触行をsanitizeした復旧command'; else bad 'merge hook: 複数行の復旧command欠落'; fi
  cp "$tmp/base.json" "$response"
  mc_test_run "$(printf "gh pr merge 7 --squash --subject safe --body 'prefix\tfix: %s 本文'" "$ref")"; mc_test_assert deny '本文内TABを供給源区切りに誤読しない'
  local explanation prefix long_body
  explanation="$(jq -nr '"説明文" * 1000')"
  prefix="echo 'gh pr merge 7 --squash $explanation'"
  mc_test_run "$prefix"; mc_test_assert silent '日本語の長い引用はマージしない'
  mc_test_run "# gh pr merge 7 --squash $explanation"; mc_test_assert silent '長いコメントはマージしない'
  mc_test_run "cat <<'DOC'
gh pr merge 7 --squash $explanation
DOC"
  mc_test_assert silent '長いheredoc本文はマージしない'
  mc_test_run "$prefix; gh pr merge 7 --squash"
  mc_test_assert deny '長い説明に続く実際のマージは既定本文の抵触を検査'
  mc_test_run "$prefix; gh pr merge 7 --squash --body safe"
  mc_test_assert silent '長い説明に続く安全なマージを許可'
  if [ -s "$tmp/gh-calls" ]; then ok 'merge hook: 長い説明の後も照会した'; else bad 'merge hook: 安全なマージの照会が抜けた'; fi
  mc_test_run "gh pr merge 7 --squash --body '$explanation
fix: $ref'"
  mc_test_assert deny '8 KiB より後の本文末尾の抵触も拒否'
  # LC_ALL=C in the hook counts bytes. 9000 bytes of Japanese plus ASCII padding.
  long_body="$explanation$(printf '%*s' $((16384 - 9000 - 4)) x)"
  mc_test_run "gh pr merge 7 --squash --subject safe --body '$long_body'"
  mc_test_assert silent '実効件名と本文が合計16 KiBなら検査'
  mc_test_run "gh pr merge 7 --squash --subject safe --body '${long_body}x'"
  mc_test_assert note '実効messageが16 KiBを1バイト超えたら通知'
  case "$out" in *'16 KiB'*'finish.sh precheck'*) ok 'merge hook: 実効message上限で手動検査を案内' ;; *) bad 'merge hook: 実効messageの案内欠落' ;; esac
  prefix="gh pr merge 7 --squash #$explanation"
  prefix="$prefix$(printf '%*s' $((32768 - 9000 - 24)) x)"
  mc_test_run "$prefix"; mc_test_assert deny '32 KiBちょうどのcommandは検査'
  mc_test_run "${prefix}x"; mc_test_assert note 'commandが32 KiBを1バイト超えたら通知'
  case "$out" in *'32 KiB'*'finish.sh precheck'*) ok 'merge hook: 上限超過は手動検査を案内' ;; *) bad 'merge hook: 上限超過の案内欠落' ;; esac
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 大きなcommandは照会前に戻る'; else bad 'merge hook: command上限が照会に先行しない'; fi
  mc_test_run "$prefix"$'\n'; mc_test_assert note '末尾の改行1バイトもcommand上限に含める'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 末尾改行で上限を超えたら照会しない'; else bad 'merge hook: 末尾改行で上限を超えても照会した'; fi
  jq --arg big "$long_body" '.data.node.viewerMergeBodyText=$big' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note '大きなserver messageを通知'
  cp "$tmp/base.json" "$response"
  printf '%s' "$explanation" >"$tmp/work/large-body.txt"
  mc_test_run 'gh pr merge 7 --squash --body-file large-body.txt'; mc_test_assert note '大きなbody-fileを読込前に通知'
  if [ ! -s "$tmp/gh-calls" ]; then ok 'merge hook: 大きなbody-fileは照会前に戻る'; else bad 'merge hook: body-file上限が照会に先行しない'; fi
  jq '.data.node.body=([range(1;35)|"Refs #"+tostring]|join("\n"))' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note 'Refs集合の固定上限を通知'
  jq '.data.node.body=([range(1;7)|"Refs #"+tostring]|join("\n")) | .data.node.viewerMergeBodyText=([range(1;7)|"fix: #"+tostring]|join(" "))' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny '復旧反復上限でも既知抵触は停止'
  if case "$out" in *MERGE_COMMAND_BEGIN*) false ;; *手動precheck*) true ;; *) false ;; esac; then ok 'merge hook: 反復超過は未検査復旧を出さない'; else bad 'merge hook: 反復上限/手動案内が成立しない'; fi
  jq -n --argjson base "$(cat "$tmp/base.json")" '$base+{padding:("x"*66000)}' >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note '大きな照会応答を通知'
  cp "$tmp/base.json" "$response"
  local save_path="$PATH"
  mkdir -p "$tmp/no-bounder"
  for dep in jq awk sed bash cat; do ln -s "$(command -v "$dep")" "$tmp/no-bounder/$dep"; done
  ln -s "$tmp/bin/gh" "$tmp/no-bounder/gh"
  PATH="$tmp/no-bounder"; mc_test_run 'gh pr merge 7 --squash'; PATH="$save_path"; mc_test_assert note '時間の上限を掛ける手段の不在を理由付きallow'
  local started=$SECONDS
  mode=slow; OSTYPE=linux-gnu mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note 'gh時間上限で10秒前に通知'; mode=""
  if [ $((SECONDS-started)) -lt 4 ]; then ok 'merge hook: slow照会も4秒未満で戻る'; else bad 'merge hook: slow照会上限が成立しない'; fi
  mc_test_cut 'slow照会'
  # Windows Git Bash: gh alone takes about 0.9 s, so MSYS / Cygwin get 3 s per call and 8 s from the first
  # call (Issue `#2377`). Use 1.1 s on MSYS / Cygwin (above the 1 s Linux alarm with 1.9 s headroom under
  # the 3 s Windows alarm so >1 s parallel load jitter does not flake without an override hook env) and
  # 1.5 s on Linux (exceeds 1 s while staying under the 2nd-call left budget when MC_GH_ALARM is mutated to
  # 3 s; Issue `#3196`).
  jq --arg ref "$ref" '.data.node.body="Closes \($ref)"' "$tmp/base.json" >"$response"
  mode=delay_win; OSTYPE=msys mc_test_run 'gh pr merge 7 --squash'; mc_test_assert silent 'MSYSでは1秒超（1.1秒）かかるgh照会も検査する'
  mode=delay_win; OSTYPE=cygwin mc_test_run 'gh pr merge 7 --squash'; mc_test_assert silent 'Cygwinでも1秒超（1.1秒）かかるgh照会を検査する'
  mode=delay_linux; OSTYPE=linux-gnu mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note '他のOSでは1秒超（1.5秒）かかるgh照会を1秒で打ち切る'; mode=""
  cp "$tmp/base.json" "$response"
  started=$SECONDS
  mode=slow; OSTYPE=msys mc_test_run 'gh pr merge 7 --squash'; mc_test_assert note 'MSYSでもgh時間上限で通知'; mode=""
  if [ $((SECONDS-started)) -lt 8 ]; then ok 'merge hook: MSYSのslow照会も8秒未満で戻る'; else bad 'merge hook: MSYSのslow照会上限が成立しない'; fi
  mc_test_cut 'MSYSのslow照会'
  # All calls share the window from the first call: four slow merges would take 12 s at 3 s each.
  # The note text is checked because the first cut-off call already yields a (different) note.
  started=$SECONDS
  mode=slow; OSTYPE=msys mc_test_run 'gh pr merge 7 --squash; gh pr merge 7 --squash; gh pr merge 7 --squash; gh pr merge 7 --squash'
  mc_test_assert note 'MSYSでは時間枠を使い切ったら以後を未検査と通知'; mode=""
  case "$out" in *時間枠*) ok 'merge hook: MSYSの通知が時間枠の使い切りを名指しする' ;; *) bad "merge hook: MSYSの時間枠の通知が無い (out=[$out])" ;; esac
  if [ $((SECONDS-started)) -lt 12 ]; then ok 'merge hook: MSYSで遅い照会が続いても照会の時間枠（8秒）と解析の余裕の内に戻る'; else bad 'merge hook: MSYSの全体の時間枠が成立しない'; fi
  jq --arg ref "$ref" '.data.node.body="Refs \($ref)\n経緯で `Closes \($ref)` を引用"' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny 'PR本文の引用内ClosesだけではRefs運用を解除せずcommit抵触を止める'
  jq --arg ref "$ref" '.data.node.body=("Refs " + $ref + "\n```md\n    ```\nCloses " + $ref + "\n```")' "$tmp/base.json" >"$response"
  mc_test_run 'gh pr merge 7 --squash'; mc_test_assert deny 'フェンス内4スペース字下げ```の次行ClosesではRefs運用を解除しない'
  cp "$tmp/base.json" "$response"
  if [ "$count" -gt 0 ] && [ $((PASS+FAIL)) -gt "$before" ]; then ok 'merge hook: case集合は空でない'; else bad 'merge hook: case集合が空'; fi
  rm -rf "$tmp"
}
