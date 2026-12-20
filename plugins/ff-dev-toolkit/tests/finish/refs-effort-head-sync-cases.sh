#!/usr/bin/env bash
# finish suite の共有 Git / gh fixture で、precheck の 3 つの不整合修正（Refs 継続報告・
# push 直後の head 同期待機・checks 無し鮮度赤の案内分岐）を実測する。

_ff_finish_refs_effort_head_sync_cases() {
  local work_dir="$TMP/refs-head-fresh"
  local gate_file="$WORK/.git/ff-dev-toolkit/gate-record"
  local gate_backup="$work_dir/gate-record.bak" has_gate_backup=0
  local h='#' ref_a=9 ref_b=10 ref_c=11
  rm -rf "$work_dir"
  mkdir -p "$work_dir/bodies" "$work_dir/states" "$work_dir/comments" "$work_dir/pr-seq"

  cp "$TMP/pr.json" "$work_dir/pr.bak"
  if [ -f "$gate_file" ]; then
    cp "$gate_file" "$gate_backup"
    has_gate_backup=1
  fi
  (
    cd "$WORK" || exit 1
    env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
      bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status pass --mode fast >/dev/null
  ) || {
    bad "RE0 fixture: WORK のゲート記録を書けない"
    cp "$work_dir/pr.bak" "$TMP/pr.json"
    return 1
  }

  local unfilled_body filled_body noblock_body malformed_body
  unfilled_body="$(cat <<'BODY'
<!-- ff-effort:begin -->
- effort_unit: h
- effort_human_planned: 2.0h
- effort_ai_planned: 1.0h
- effort_ai_actual: (未記入)
<!-- ff-effort:end -->
BODY
)"
  filled_body="$(cat <<'BODY'
<!-- ff-effort:begin -->
- effort_unit: h
- effort_human_planned: 2.0h
- effort_ai_planned: 1.0h
- effort_ai_actual: 1.2h
<!-- ff-effort:end -->
BODY
)"
  noblock_body="工数ブロックを持たない Issue 本文"
  malformed_body="$(cat <<'BODY'
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: (未記入)
BODY
)"

  local work_commits_json=""
  work_commits_json="$(git -C "$WORK" log --format='%H%x09%s' "origin/develop..${HEAD_OID}" | jq -Rsc '[split("\n")[] | select(length > 0) | split("\t") | {oid:.[0], messageHeadline:.[1], messageBody:""}]')"
  _ff_re_write_pr() {
    write_pr_json "$1" "$2"
    jq --argjson commits "$work_commits_json" '.commits = $commits' "$TMP/pr.json" >"$work_dir/pr-commits.json"
    cp "$work_dir/pr-commits.json" "$TMP/pr.json"
  }

  echo
  echo "== RE. Refs だけの PR の継続報告照合 =="

  # RE1: Refs 群に effort_ai_actual 空かつ報告なしの Issue が 2 件 → 両方を列挙し blocked (rc 1)
  printf '%s\n' "$unfilled_body" >"$work_dir/bodies/${ref_a}.md"
  printf '%s\n' "$unfilled_body" >"$work_dir/bodies/${ref_b}.md"
  printf 'OPEN\n' >"$work_dir/states/${ref_a}.state"
  printf 'OPEN\n' >"$work_dir/states/${ref_b}.state"
  printf '{"comments":[]}\n' >"$work_dir/comments/${ref_a}.json"
  printf '{"comments":[]}\n' >"$work_dir/comments/${ref_b}.json"
  _ff_re_write_pr "$(printf 'Refs %s%s\nRefs %s%s' "$h" "$ref_a" "$h" "$ref_b")" '[]'
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial progress" --body "Refs ${h}${ref_a}, Refs ${h}${ref_b}"
  if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_a}" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_b}" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=2" \
    && has_text "$ERR" "列挙した全 Issue に /close-issue の継続報告を投稿してから" \
    && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
    ok "RE1: Refs 群の未記入・未報告 Issue 2 件を全件 EFFORT_REPORT_MISSING に出し PRECHECK=blocked で止める"
  else
    bad "RE1: 複数 Refs 未報告の停止が違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE1b: CR CR LF 行末の ff-effort ブロックでも未記入として検出し列挙する
  printf '%s\n' "$unfilled_body" | awk '{ printf "%s\r\r\n", $0 }' >"$work_dir/bodies/${ref_b}.md"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial progress" --body "Refs ${h}${ref_a}, Refs ${h}${ref_b}"
  if [ "$RC" -eq 1 ] && has_line "$OUT" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_a}" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_b}" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=2"; then
    ok "RE1b: CR CR LF 行末の ff-effort ブロックでも未記入を落とさず列挙する"
  else
    bad "RE1b: CR CR LF 行末の判定が違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi
  printf '%s\n' "$unfilled_body" >"$work_dir/bodies/${ref_b}.md"

  # RE2: 1 件目だけ報告済み・2 件目は別 PR 番号（PR-70）の印のみ → 2 件目だけを列挙して blocked
  jq -n --arg m "<!-- close-issue-report:PR-${PRN} -->" '{comments:[{body:($m + "\n継続報告")}]}' >"$work_dir/comments/${ref_a}.json"
  jq -n --arg m "<!-- close-issue-report:PR-${PRN}0 -->" '{comments:[{body:($m + "\n別 PR の報告")}]}' >"$work_dir/comments/${ref_b}.json"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial progress" --body "Refs ${h}${ref_a}, Refs ${h}${ref_b}"
  if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" \
    && ! has_line "$OUT" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_a}" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_b}" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=1" \
    && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
    ok "RE2: 報告済みは除外し、別 PR 番号の印しかない 2 件目だけを EFFORT_REPORT_MISSING に出して止める"
  else
    bad "RE2: 部分報告・別 PR 印の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE3: 全件報告済み → ready (rc 0) で進み、生成 MERGE_COMMAND が実 hooks/guard-effort-actual.sh も通過する
  jq -n --arg m "<!-- close-issue-report:PR-${PRN} -->" '{comments:[{body:($m + "\n2 件目の継続報告")}]}' >"$work_dir/comments/${ref_b}.json"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial progress" --body "Refs ${h}${ref_a}, Refs ${h}${ref_b}"
  local re3_merge_cmd="" re3_guard_out="" re3_guard_rc=0
  re3_merge_cmd="$(printf '%s\n' "$OUT" | awk '$0=="MERGE_COMMAND_BEGIN"{f=1;next} $0=="MERGE_COMMAND_END"{f=0} f{print}')"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=0" \
    && ! has_line "$OUT" "EFFORT_REPORT_MISSING=" && [ -n "$re3_merge_cmd" ]; then
    re3_guard_out="$(jq -n --arg cmd "$re3_merge_cmd" --arg cwd "$WORK" '{tool_name:"Bash",tool_input:{command:$cmd},cwd:$cwd}' \
      | PATH="$BIN:$PATH" STUB_PR_JSON="$TMP/pr.json" STUB_LOG="$STUB_LOG" \
        STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
        bash "$PLUGIN_ROOT/hooks/guard-effort-actual.sh" 2>&1)" || re3_guard_rc=$?
    if [ "$re3_guard_rc" -eq 0 ] && ! has_text "$re3_guard_out" '"permissionDecision"'; then
      ok "RE3: 全件報告済みは PRECHECK=ready で進み、生成 MERGE_COMMAND が実 guard-effort-actual.sh も通過する"
    else
      bad "RE3: precheck が ready でも guard-effort-actual.sh で止まった（rc=${re3_guard_rc}）: ${re3_guard_out}"
    fi
    # RE3b（対照）: 同じ生成 MERGE_COMMAND でも片方の報告を外すと実 guard-effort-actual.sh が deny で止める
    printf '{"comments":[]}\n' >"$work_dir/comments/${ref_b}.json"
    local re3b_guard_out="" re3b_guard_rc=0
    re3b_guard_out="$(jq -n --arg cmd "$re3_merge_cmd" --arg cwd "$WORK" '{tool_name:"Bash",tool_input:{command:$cmd},cwd:$cwd}' \
      | PATH="$BIN:$PATH" STUB_PR_JSON="$TMP/pr.json" STUB_LOG="$STUB_LOG" \
        STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
        bash "$PLUGIN_ROOT/hooks/guard-effort-actual.sh" 2>&1)" || re3b_guard_rc=$?
    local re3b_decision=""
    re3b_decision="$(printf '%s\n' "$re3b_guard_out" | jq -r '.hookSpecificOutput.permissionDecision // ""' 2>/dev/null || true)"
    if [ "$re3b_guard_rc" -eq 0 ] && [ "$re3b_decision" = "deny" ] \
      && has_text "$re3b_guard_out" "${h}${ref_b}"; then
      ok "RE3b: 対照: 同じ MERGE_COMMAND でも片方の報告を外すと実 guard-effort-actual.sh が deny する"
    else
      bad "RE3b: 対照のガード deny が効いていない（rc=${re3b_guard_rc}）: ${re3b_guard_out}"
    fi
    jq -n --arg m "<!-- close-issue-report:PR-${PRN} -->" '{comments:[{body:($m + "\n2 件目の継続報告")}]}' >"$work_dir/comments/${ref_b}.json"
  else
    bad "RE3: 全件報告済みで ready にならない（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE3c: Refs 参照 + 経緯説明のコード span 引用（Closes）+ 継続報告あり → precheck ready かつ実 guard も通過
  _ff_re_write_pr "$(printf 'Refs %s%s（open 維持）\n\n経緯: `Closes %s%s` を `Refs %s%s` へ変更。' "$h" "$ref_a" "$h" "$ref_a" "$h" "$ref_a")" '[]'
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial progress" --body "Refs ${h}${ref_a}"
  local re3c_cmd="" re3c_guard="" re3c_rc=0
  re3c_cmd="$(printf '%s\n' "$OUT" | awk '$0=="MERGE_COMMAND_BEGIN"{f=1;next} $0=="MERGE_COMMAND_END"{f=0} f{print}')"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && [ -n "$re3c_cmd" ]; then
    re3c_guard="$(jq -n --arg cmd "$re3c_cmd" --arg cwd "$WORK" '{tool_name:"Bash",tool_input:{command:$cmd},cwd:$cwd}' \
      | PATH="$BIN:$PATH" STUB_PR_JSON="$TMP/pr.json" STUB_LOG="$STUB_LOG" \
        STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
        bash "$PLUGIN_ROOT/hooks/guard-effort-actual.sh" 2>&1)" || re3c_rc=$?
    if [ "$re3c_rc" -eq 0 ] && ! has_text "$re3c_guard" '"permissionDecision"'; then
      ok "RE3c: Refs + コード span 内 Closes 引用でも継続報告済みなら precheck も実 guard-effort-actual.sh も通過する"
    else
      bad "RE3c: 引用 Closes 付き Refs で実ガードが止まった（rc=${re3c_rc}）: ${re3c_guard}"
    fi
  else
    bad "RE3c: 引用 Closes 付き Refs で precheck が ready にならない（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE4: 記入済み・ブロック不在・CLOSED・書式不正の Refs Issue は列挙せずコメントも取りに行かない
  printf '%s\n' "$filled_body" >"$work_dir/bodies/${ref_a}.md"
  printf '%s\n' "$noblock_body" >"$work_dir/bodies/${ref_b}.md"
  printf '%s\n' "$unfilled_body" >"$work_dir/bodies/${ref_c}.md"
  printf '%s\n' "$malformed_body" >"$work_dir/bodies/12.md"
  printf 'OPEN\n' >"$work_dir/states/${ref_a}.state"
  printf 'OPEN\n' >"$work_dir/states/${ref_b}.state"
  printf 'CLOSED\n' >"$work_dir/states/${ref_c}.state"
  printf 'OPEN\n' >"$work_dir/states/12.state"
  _ff_re_write_pr "$(printf 'Refs %s%s\nRefs %s%s\nRefs %s%s\nRefs %s12' "$h" "$ref_a" "$h" "$ref_b" "$h" "$ref_c" "$h")" '[]'
  : >"$STUB_LOG"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_MISSING=1 \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial progress" --body "Refs ${h}${ref_a}"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=0" \
    && ! has_line "$OUT" "EFFORT_REPORT_MISSING=" \
    && ! awk 'index($0, "--json comments") { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
    ok "RE4: 記入済み・ブロック不在・CLOSED・書式不正の Refs Issue は列挙せずコメントも取得しない"
  else
    bad "RE4: 対象外 Refs Issue の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE5: Closes 併用 PR では Closes の EFFORT_ACTUAL_MISSING のみを扱い、Refs（tracking/Epic）で止めない
  printf '%s\n' "$unfilled_body" >"$work_dir/bodies/${PRN}.md"
  printf '%s\n' "$unfilled_body" >"$work_dir/bodies/${ref_a}.md"
  printf 'OPEN\n' >"$work_dir/states/${PRN}.state"
  printf 'OPEN\n' >"$work_dir/states/${ref_a}.state"
  printf '{"comments":[]}\n' >"$work_dir/comments/${ref_a}.json"
  _ff_re_write_pr "$(printf 'Closes %s%s\nRefs %s%s' "$h" "$PRN" "$h" "$ref_a")" '[]'
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: close child" --body "Closes ${h}${PRN}"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" \
    && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo${h}${PRN}" \
    && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=1" \
    && ! has_line "$OUT" "EFFORT_REPORT_MISSING"; then
    ok "RE5: closingIssuesReferences がある Closes 併用 PR では EFFORT_ACTUAL_MISSING は従来どおりで、Refs 先を止めない"
  else
    bad "RE5: Closes 併用 PR の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE5b: 非デフォルト base（closingIssuesReferences=[]）の Closes + Refs 併用 PR はガードと同じく Refs の継続報告も照合する
  printf '%s\n' "$filled_body" >"$work_dir/bodies/${PRN}.md"
  PR_CLOSING_REFS_JSON='[]' _ff_re_write_pr "$(printf 'Closes %s%s\nRefs %s%s' "$h" "$PRN" "$h" "$ref_a")" '[]'
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: close child" --body "Closes ${h}${PRN}"
  local re5b_block_rc="$RC" re5b_block_out="$OUT"
  jq -n --arg m "<!-- close-issue-report:PR-${PRN} -->" '{comments:[{body:($m + "\n継続報告")}]}' >"$work_dir/comments/${ref_a}.json"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: close child" --body "Closes ${h}${PRN}"
  local re5b_cmd="" re5b_guard="" re5b_guard_rc=0
  re5b_cmd="$(printf '%s\n' "$OUT" | awk '$0=="MERGE_COMMAND_BEGIN"{f=1;next} $0=="MERGE_COMMAND_END"{f=0} f{print}')"
  if [ "$re5b_block_rc" -eq 1 ] && has_line "$re5b_block_out" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_a}" \
    && [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && [ -n "$re5b_cmd" ]; then
    re5b_guard="$(jq -n --arg cmd "$re5b_cmd" --arg cwd "$WORK" '{tool_name:"Bash",tool_input:{command:$cmd},cwd:$cwd}' \
      | PATH="$BIN:$PATH" STUB_PR_JSON="$TMP/pr.json" STUB_LOG="$STUB_LOG" \
        STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
        bash "$PLUGIN_ROOT/hooks/guard-effort-actual.sh" 2>&1)" || re5b_guard_rc=$?
    if [ "$re5b_guard_rc" -eq 0 ] && ! has_text "$re5b_guard" '"permissionDecision"'; then
      ok "RE5b: closingIssuesReferences 空の Closes+Refs 併用 PR でも未報告を止め、報告済みなら実ガードも通過する"
    else
      bad "RE5b: 非デフォルト base 併用 PR で実ガードが止まった（rc=${re5b_guard_rc}）: ${re5b_guard}"
    fi
  else
    bad "RE5b: 非デフォルト base 併用 PR の挙動が違う（block=${re5b_block_rc} ready=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE6: 先着停止（--subject / --body 欠落）と Refs 報告欠落の併発 → 上書きせず併記する。
  # コミット由来の抵触（conflict-commit）は既定値の組み立て（Issue `#3225`）で先着停止にならないので、
  # コミット件名を抵触の無い形（KEYWORD_GATE=ok。明示が必須のまま）へ差し替えて先着停止を作る
  printf '%s\n' "$unfilled_body" >"$work_dir/bodies/${ref_a}.md"
  printf 'OPEN\n' >"$work_dir/states/${ref_a}.state"
  printf '{"comments":[]}\n' >"$work_dir/comments/${ref_a}.json"
  _ff_re_write_pr "Refs ${h}${ref_a}" '[]'
  jq '.commits |= map(.messageHeadline = "chore: x")' "$TMP/pr.json" >"$work_dir/pr-commits.json"
  cp "$work_dir/pr-commits.json" "$TMP/pr.json"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN"
  if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" \
    && has_line "$OUT" "KEYWORD_GATE=ok" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" \
    && has_line "$OUT" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_a}" \
    && has_text "$ERR" "--subject / --body が無い" \
    && has_text "$ERR" "／さらにRefs 対象の Issue に effort_ai_actual が空で"; then
    ok "RE6: 先着停止理由と Refs 継続報告欠落が併発しても上書きせず併記する"
  else
    bad "RE6: 先着停止との併記が違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # RE7: Refs の本文取得失敗・コメント取得失敗・不正コメント JSON は継続報告ありへ倒さず rc 2
  STUB_ISSUE_MISSING=1 run_finish "$WORK" precheck "$PRN" --subject "chore: partial" --body "Refs ${h}${ref_a}"
  local re7_body_rc="$RC"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_MISSING=1 \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial" --body "Refs ${h}${ref_a}"
  local re7_comm_rc="$RC"
  printf '{"comments":"not-array"}\n' >"$work_dir/comments/${ref_a}.json"
  STUB_ISSUE_BODY_DIR="$work_dir/bodies" STUB_ISSUE_STATE_DIR="$work_dir/states" STUB_ISSUE_COMMENTS_DIR="$work_dir/comments" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial" --body "Refs ${h}${ref_a}"
  local re7_bad_rc="$RC"
  if [ "$re7_body_rc" -eq 2 ] && [ "$re7_comm_rc" -eq 2 ] && [ "$re7_bad_rc" -eq 2 ]; then
    ok "RE7: Refs の本文取得失敗・コメント取得失敗・不正コメント JSON は rc 2（fail-closed）で止める"
  else
    bad "RE7: fail-closed が効いていない（body=${re7_body_rc} comm=${re7_comm_rc} bad=${re7_bad_rc}）"
  fi

  # RE8: GraphQL 403 時の REST API フォールバックでも Refs 継続報告を判定できる
  jq -n --arg body "$unfilled_body" '{number:9, state:"open", body:$body}' >"$work_dir/rest-issue.json"
  printf '[]\n' >"$work_dir/rest-comments-empty.json"
  jq -n --arg m "<!-- close-issue-report:PR-${PRN} -->" '[{body:($m + "\nREST 経由の報告")}]' >"$work_dir/rest-comments-hit.json"
  STUB_ISSUE_GRAPHQL_403=1 STUB_ISSUE_COMMENTS_GRAPHQL_403=1 \
    STUB_REST_ISSUE_JSON="$work_dir/rest-issue.json" STUB_REST_COMMENTS_JSON="$work_dir/rest-comments-empty.json" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial" --body "Refs ${h}${ref_a}"
  local re8_miss_rc="$RC" re8_miss_out="$OUT"
  STUB_ISSUE_GRAPHQL_403=1 STUB_ISSUE_COMMENTS_GRAPHQL_403=1 \
    STUB_REST_ISSUE_JSON="$work_dir/rest-issue.json" STUB_REST_COMMENTS_JSON="$work_dir/rest-comments-hit.json" \
    run_finish "$WORK" precheck "$PRN" --subject "chore: partial" --body "Refs ${h}${ref_a}"
  if [ "$re8_miss_rc" -eq 1 ] && has_line "$re8_miss_out" "EFFORT_REPORT_MISSING=owner/repo${h}${ref_a}" \
    && [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=0"; then
    ok "RE8: GraphQL 403 の REST フォールバックでも Refs 継続報告の有無を正しく判定する"
  else
    bad "RE8: REST フォールバックの Refs 判定が違う（miss=${re8_miss_rc} hit=${RC}）: ${OUT} / ${ERR}"
  fi

  echo
  echo "== HS. push 直後の PR headRefOid と ls-remote の同期確認 =="

  # HS1: PR headRefOid と origin の refs/heads/<headRefName> が一致 → 追加の pr view なし・従来どおり
  write_pr_json "Closes ${h}${PRN}" '[]'
  : >"$STUB_LOG"
  run_finish "$WORK" precheck "$PRN"
  local hs1_pr_views=""
  hs1_pr_views="$(awk 'index($0, "pr view ") == 1 { n++ } END { print n + 0 }' "$STUB_LOG")"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "PR_HEAD_OID=${HEAD_OID}" \
    && ! has_line "$OUT" "PR_HEAD_SYNC=" && [ "$hs1_pr_views" -eq 2 ]; then
    ok "HS1: PR head と push 済み head が一致していれば追加の再読込も余分な出力もなく従来どおり ready"
  else
    bad "HS1: 一致時の挙動が変わった（rc=${RC} pr_views=${hs1_pr_views}）: ${OUT} / ${ERR}"
  fi

  # HS2: 1 回目は古い headRefOid（BASE_OID）、2 回目で HEAD_OID に追いつく → 待機して ready（PR_SNAPSHOT=changed にならない）
  local stale_pr_json="$work_dir/stale-pr.json"
  jq --arg old "$BASE_OID" '.headRefOid = $old' "$TMP/pr.json" >"$stale_pr_json"
  cp "$stale_pr_json" "$work_dir/pr-seq/1.json"
  cp "$TMP/pr.json" "$work_dir/pr-seq/2.json"
  cp "$TMP/pr.json" "$work_dir/pr-seq/3.json"
  rm -f "$work_dir/pr-seq/count"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=3 FF_PRECHECK_HEAD_WAIT_INTERVAL=0 STUB_PR_SEQ_DIR="$work_dir/pr-seq" \
    run_finish "$WORK" precheck "$PRN"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "PR_SNAPSHOT=unchanged" \
    && has_line "$OUT" "PR_HEAD_OID=${HEAD_OID}" \
    && ! has_line "$OUT" "PR_HEAD_OID=${BASE_OID}" \
    && ! has_line "$OUT" "PR_HEAD_SYNC=" \
    && has_text "$ERR" "一致しました（再読込 1 回）"; then
    ok "HS2: push 直後の古い headRefOid が再読込で追いつけば、新しい PR_JSON で初回判定へ進み ready になる"
  else
    bad "HS2: head 追いつき待機が違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # HS2b: 待機中に追加 push（C）があり origin と PR がともに C へ進んだとき、古い B（HEAD_OID）で誤停止しない
  local hs2b_origin="$work_dir/hs2b-origin.git" hs2b_work="$work_dir/hs2b-work" hs2b_seq="$work_dir/hs2b-seq"
  local hs2b_a="" hs2b_b="" hs2b_c=""
  mkdir -p "$hs2b_seq"
  g init -q --bare "$hs2b_origin" >/dev/null 2>&1
  g clone -q "$hs2b_origin" "$hs2b_work" >/dev/null 2>&1
  ( cd "$hs2b_work" \
    && printf 'seed\n' >seed.txt && g add seed.txt >/dev/null 2>&1 && g commit -qm seed >/dev/null 2>&1 \
    && g push -q origin develop >/dev/null 2>&1 \
    && g checkout -q -b "feature/${h}${PRN}-x" >/dev/null 2>&1 \
    && printf 'a\n' >a.txt && g add a.txt >/dev/null 2>&1 && g commit -qm "feat: a" >/dev/null 2>&1 \
    && printf 'b\n' >b.txt && g add b.txt >/dev/null 2>&1 && g commit -qm "feat: b" >/dev/null 2>&1 \
    && g push -q -u origin "feature/${h}${PRN}-x" >/dev/null 2>&1 )
  g -C "$hs2b_work" remote set-head origin develop >/dev/null 2>&1
  hs2b_a="$(g -C "$hs2b_work" rev-parse HEAD~1)"
  hs2b_b="$(g -C "$hs2b_work" rev-parse HEAD)"
  ( cd "$hs2b_work" && printf 'c\n' >c.txt && g add c.txt >/dev/null 2>&1 && g commit -qm "feat: c" >/dev/null 2>&1 )
  hs2b_c="$(g -C "$hs2b_work" rev-parse HEAD)"
  ( cd "$hs2b_work" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
      bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status pass --mode fast >/dev/null )
  jq --arg h "$hs2b_a" --arg base "$(g -C "$hs2b_work" rev-parse origin/develop)" '.headRefOid = $h | .baseRefOid = $base' "$TMP/pr.json" >"$hs2b_seq/1.json"
  jq --arg h "$hs2b_c" --arg base "$(g -C "$hs2b_work" rev-parse origin/develop)" '.headRefOid = $h | .baseRefOid = $base' "$TMP/pr.json" >"$hs2b_seq/2.json"
  cp "$hs2b_seq/2.json" "$hs2b_seq/3.json"
  printf '#!/usr/bin/env bash\ngit -C %q push -q origin %q >/dev/null 2>&1\n' "$hs2b_work" "feature/${h}${PRN}-x" >"$hs2b_seq/2.hook"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=2 FF_PRECHECK_HEAD_WAIT_INTERVAL=0 STUB_PR_SEQ_DIR="$hs2b_seq" \
    run_finish "$hs2b_work" precheck "$PRN"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "PR_HEAD_OID=${hs2b_c}" \
    && ! has_line "$OUT" "PR_HEAD_SYNC="; then
    ok "HS2b: 待機中の追加 push で PR と origin がともに新しい SHA へ進んだ場合も古い SHA で誤停止しない"
  else
    bad "HS2b: 待機中追加 push の追従に失敗（rc=${RC} a=${hs2b_a} b=${hs2b_b} c=${hs2b_c}）: ${OUT} / ${ERR}"
  fi

  # HS2c: 先頭 0 の FF_PRECHECK_HEAD_WAIT_ATTEMPTS=08 / INTERVAL=00 でも 8 進数エラーにならず追いついて ready
  rm -f "$work_dir/pr-seq/count"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=08 FF_PRECHECK_HEAD_WAIT_INTERVAL=00 STUB_PR_SEQ_DIR="$work_dir/pr-seq" \
    run_finish "$WORK" precheck "$PRN"
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "PR_HEAD_OID=${HEAD_OID}"; then
    ok "HS2c: ゼロ埋めの待機設定（08 / 00）も 10 進数として解釈し再読込できる"
  else
    bad "HS2c: ゼロ埋め待機設定でエラーになった（rc=${RC}）: ${OUT} / ${ERR}"
  fi

  # HS3: 上限回数（2 回）を超えても古い headRefOid のまま → 初回判定に入る前に両方の SHA と次の一手を出して止まる
  cp "$stale_pr_json" "$work_dir/pr-seq/1.json"
  cp "$stale_pr_json" "$work_dir/pr-seq/2.json"
  cp "$stale_pr_json" "$work_dir/pr-seq/3.json"
  rm -f "$work_dir/pr-seq/count"
  : >"$STUB_LOG"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=2 FF_PRECHECK_HEAD_WAIT_INTERVAL=0 STUB_PR_SEQ_DIR="$work_dir/pr-seq" \
    run_finish "$WORK" precheck "$PRN"
  local hs3_pr_views=""
  hs3_pr_views="$(awk 'index($0, "pr view ") == 1 { n++ } END { print n + 0 }' "$STUB_LOG")"
  if [ "$RC" -eq 1 ] && has_line "$OUT" "PR_HEAD_SYNC=mismatch" \
    && has_line "$OUT" "PR_HEAD_OID=${BASE_OID}" \
    && has_line "$OUT" "REMOTE_REF_OID=${HEAD_OID}" \
    && has_line "$OUT" "PRECHECK=blocked" \
    && ! has_line "$OUT" "PR_SNAPSHOT=" \
    && ! has_line "$OUT" "TARGET_REPO=" \
    && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" \
    && has_text "$ERR" "$BASE_OID" && has_text "$ERR" "$HEAD_OID" \
    && has_text "$ERR" "次の一手:" \
    && [ "$hs3_pr_views" -eq 3 ]; then
    ok "HS3: 待機上限超過時は初回判定へ進まず両方の SHA と次の一手を出して rc 1 で止める（PR_SNAPSHOT まで進まない）"
  else
    bad "HS3: 待機上限超過の停止が違う（rc=${RC} pr_views=${hs3_pr_views}）: ${OUT} / ${ERR}"
  fi

  # HS4: ls-remote 失敗（到達不能な origin）やリモートに該当ブランチ不在 → 照合をスキップして従来どおり進む
  local broken_work="$work_dir/broken-origin"
  cp -R "$WORK" "$broken_work"
  g -C "$broken_work" remote set-url origin "$work_dir/no-such-origin.git"
  jq --arg old "$BASE_OID" '.headRefOid = $old' "$TMP/pr.json" >"$work_dir/pr-stale-only.json"
  (
    cd "$broken_work" || exit 1
    env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
      bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status pass --mode fast >/dev/null
  )
  cp "$TMP/pr.json" "$work_dir/pr-before-hs4.json"
  cp "$work_dir/pr-stale-only.json" "$TMP/pr.json"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=1 FF_PRECHECK_HEAD_WAIT_INTERVAL=0 run_finish "$broken_work" precheck "$PRN"
  local hs4_rc="$RC" hs4_out="$OUT" hs4_err="$ERR"
  cp "$work_dir/pr-before-hs4.json" "$TMP/pr.json"
  if [ "$hs4_rc" -eq 1 ] && has_line "$hs4_out" "FRESH_STATUS=1" \
    && ! has_line "$hs4_out" "PR_HEAD_SYNC="; then
    ok "HS4: ls-remote 失敗時は head 同期照合をスキップして従来どおり後続判定へ進む"
  else
    bad "HS4: ls-remote 失敗時に従来どおり進まなかった（rc=${hs4_rc}）: ${hs4_out} / ${hs4_err}"
  fi

  # HS4b: ローカルに refs/heads/<headRefName> を持たない checkout（develop のみ）では待機・停止せず従来どおり進む
  local no_local_branch_work="$work_dir/no-local-branch"
  g clone -q "$TMP/origin.git" "$no_local_branch_work" >/dev/null 2>&1
  g -C "$no_local_branch_work" checkout -q develop >/dev/null 2>&1
  g -C "$no_local_branch_work" remote set-head origin develop >/dev/null 2>&1
  cp "$work_dir/pr-stale-only.json" "$TMP/pr.json"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=1 FF_PRECHECK_HEAD_WAIT_INTERVAL=0 run_finish "$no_local_branch_work" precheck "$PRN"
  local hs4b_rc="$RC" hs4b_out="$OUT" hs4b_err="$ERR"
  cp "$work_dir/pr-before-hs4.json" "$TMP/pr.json"
  if [ "$hs4b_rc" -eq 2 ] && has_line "$hs4b_out" "FRESH_STATUS=2" \
    && ! has_line "$hs4b_out" "PR_HEAD_SYNC="; then
    ok "HS4b: ローカルに head ブランチを持たない checkout では head 同期照合をスキップして従来どおり進む"
  else
    bad "HS4b: ローカル head ブランチ不在で停止した（rc=${hs4b_rc}）: ${hs4b_out} / ${hs4b_err}"
  fi

  # HS5: fork PR（isCrossRepository=true）では origin の同名ブランチと比べない
  jq --arg old "$BASE_OID" '.headRefOid = $old | .isCrossRepository = true' "$TMP/pr.json" >"$work_dir/pr-fork-stale.json"
  cp "$work_dir/pr-fork-stale.json" "$TMP/pr.json"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=1 FF_PRECHECK_HEAD_WAIT_INTERVAL=0 run_finish "$WORK" precheck "$PRN"
  local hs5_rc="$RC" hs5_out="$OUT" hs5_err="$ERR"
  cp "$work_dir/pr-before-hs4.json" "$TMP/pr.json"
  if [ "$hs5_rc" -eq 1 ] && has_line "$hs5_out" "FRESH_STATUS=1" \
    && ! has_line "$hs5_out" "PR_HEAD_SYNC="; then
    ok "HS5: fork PR（isCrossRepository=true）では origin の同名ブランチと照合しない"
  else
    bad "HS5: fork PR で誤って head 同期停止した（rc=${hs5_rc}）: ${hs5_out} / ${hs5_err}"
  fi

  # HS6: 非 OPEN PR（MERGED / CLOSED）では head 同期照合・待機を行わず従来どおり参考判定へ進む
  jq --arg old "$BASE_OID" '.headRefOid = $old | .state = "MERGED"' "$TMP/pr.json" >"$work_dir/pr-merged-stale.json"
  cp "$work_dir/pr-merged-stale.json" "$TMP/pr.json"
  FF_PRECHECK_HEAD_WAIT_ATTEMPTS=1 FF_PRECHECK_HEAD_WAIT_INTERVAL=0 run_finish "$WORK" precheck "$PRN"
  local hs6_rc="$RC" hs6_out="$OUT" hs6_err="$ERR"
  cp "$work_dir/pr-before-hs4.json" "$TMP/pr.json"
  if [ "$hs6_rc" -eq 1 ] && has_line "$hs6_out" "FRESH_STATUS=1" \
    && ! has_line "$hs6_out" "PR_HEAD_SYNC="; then
    ok "HS6: 非 OPEN PR（MERGED）では head 同期照合・待機を行わない"
  else
    bad "HS6: 非 OPEN PR で誤って head 同期停止した（rc=${hs6_rc}）: ${hs6_out} / ${hs6_err}"
  fi

  echo
  echo "== SF. 鮮度赤だけの FRESH_ACTION の checks 有無分岐 =="

  # SF1: 鮮度赤だけ + checks 無し → 通常 PR と同じモードでの通し回し直しを案内し、部分再実行で進めると書かない
  (
    cd "$WORK" || exit 1
    env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
      bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status fail --mode fast --stale-only "changelog-fragments shared-version-convergence" >/dev/null
  )
  write_pr_json "Closes ${h}${PRN}" '[]'
  run_finish "$WORK" precheck "$PRN"
  local sf1_action=""
  sf1_action="$(printf '%s\n' "$OUT" | sed -n 's/^FRESH_ACTION=//p' | head -n 1)"
  if [ "$RC" -eq 2 ] && has_line "$OUT" "CHECKS=none" && has_line "$OUT" "FRESH_STATUS=2" \
    && has_line "$OUT" "RERUN_FULL_GATE=see-action" \
    && has_text "$sf1_action" "通常 PR と同じモード" \
    && has_text "$sf1_action" "通しで 1 回回し直す" \
    && ! has_text "$sf1_action" "部分実行の記録になり" \
    && ! has_text "$sf1_action" "ゲート全体を回し直さずに進める" \
    && has_text "$ERR" "通常 PR と同じモード" \
    && ! has_text "$ERR" "clean な木で全件ゲートを回してから"; then
    ok "SF1: checks の無い PR の鮮度赤は stdout / stderr とも通常 PR と同じモードでの通し回し直しを案内し、部分再実行や全件モード昇格を書かない"
  else
    bad "SF1: checks 無しの FRESH_ACTION または stderr 復帰案内が違う（rc=${RC}, action=${sf1_action}）: ${OUT} / ${ERR}"
  fi

  # SF2: 同じ鮮度赤 + checks 全件成功 → 従来どおり部分再実行を案内する
  write_pr_json "Closes ${h}${PRN}" '[{"name":"lint","conclusion":"SUCCESS"}]'
  run_finish "$WORK" precheck "$PRN"
  local sf2_action=""
  sf2_action="$(printf '%s\n' "$OUT" | sed -n 's/^FRESH_ACTION=//p' | head -n 1)"
  if [ "$RC" -eq 2 ] && has_line "$OUT" "CHECKS=passed" && has_line "$OUT" "FRESH_STATUS=2" \
    && has_line "$OUT" "RERUN_FULL_GATE=see-action" \
    && has_text "$sf2_action" "赤だった suite だけを" \
    && has_text "$sf2_action" "verify.sh のパスで名指し" \
    && has_text "$sf2_action" "PR の checks が全件成功していればゲート全体を回し直さずに進める"; then
    ok "SF2: checks 全件成功の PR の鮮度赤は従来どおり部分再実行を案内する"
  else
    bad "SF2: checks ありの FRESH_ACTION が変わった（rc=${RC}, action=${sf2_action}）: ${OUT} / ${ERR}"
  fi

  # 後片付け: pr.json と gate-record を復元
  cp "$work_dir/pr.bak" "$TMP/pr.json"
  if [ "$has_gate_backup" -eq 1 ]; then
    cp "$gate_backup" "$gate_file"
  else
    rm -f "$gate_file"
  fi
}
