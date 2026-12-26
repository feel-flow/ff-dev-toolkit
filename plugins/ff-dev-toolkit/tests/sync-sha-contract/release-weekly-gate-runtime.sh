# shellcheck shell=bash
# release-runtime.sh の既存 fixture の中で、週 1 回の通し検査の赤が残る間は公開を始めないこと（ADR-106 決定 6）を
# 検査する。判定は実物の scripts/check-weekly-full-gate.sh に任せ、gh の応答だけを台帳（$STATE/weekly/）で差し替える。
# 判定そのものの場合分けは weekly-health-contract が持ち、ここは止まり方・進み方と、止まるまでに何もしていないことを見る。
release_weekly_gate_cases() {
  local dir="$STATE/weekly" repo runs issues marker before_ssot before_public before_runs before_materialize calls
  echo '-- release: 週 1 回の通し検査の赤が残る間は公開を始めない --'
  repo="$(printf '%s%s' 'feel-flow/feelflow-' 'plugins')"
  runs="https://github.com/$repo/actions/runs"
  issues="https://github.com/$repo/issues"
  marker='<!-- weekly-run-all-schedule-red run_id=701 attempt=1 -->'
  weekly_runs() { # $1=結論。空なら定期実行が 1 回も無い
    jq -n --arg c "$1" --arg url "$runs/701" '
      [{id: 701, event: "schedule", head_branch: "develop", status: "completed", conclusion: $c, run_attempt: 1,
        created_at: "2027-01-03T21:00:05Z", run_started_at: "2027-01-03T21:00:05Z", html_url: $url} | select($c != "")]
      | {total_count: length, workflow_runs: .}' >"$dir/runs.json"
  }
  weekly_issue() { # $1=open|all $2=state $3=本文。$2 が空なら 0 件
    jq -n --arg state "$2" --arg body "$3" --arg url "$issues/77" \
      '[[{number: 77, state: $state, body: $body, html_url: $url} | select($state != "")]]' >"$dir/issues-$1.json"
  }
  mkdir -p "$dir"
  printf '%s\n' "$REPO_ROOT/scripts/check-weekly-full-gate.sh" >"$STATE/weekly-gate.real"
  before_ssot="$(git -C "$SSOT_ORIGIN" rev-parse develop)"
  before_public="$(git -C "$PUB_ORIGIN" rev-parse main)"
  before_runs="$(count_runall)"
  before_materialize="$(cat "$STATE/materialize.log" 2>/dev/null || true)"
  weekly_untouched() {
    [[ "$(git -C "$SSOT_ORIGIN" rev-parse develop)" == "$before_ssot" && "$(git -C "$PUB_ORIGIN" rev-parse main)" == "$before_public" \
      && "$(count_runall)" -eq "$before_runs" && "$(cat "$STATE/materialize.log" 2>/dev/null || true)" == "$before_materialize" \
      && ! -d "$SSOT/.git/ff-release-in-flight" && -z "$(stage_order)" ]]
  }

  weekly_runs failure; weekly_issue open open "$marker"$'\n\n赤の説明'; weekly_issue all open "$marker"
  run_orch
  if [[ "$RC" -eq 1 ]] && has "RELEASE_RESULT=stopped" && has "NG: [preflight] 週 1 回の通し検査が赤になったときの Issue が開いている: $issues/77" \
    && [[ "$(stop_tail 3)" == "次の一手: Issue の実行ログを見て赤を直し、直したら Issue を閉じてから再実行する" ]] && weekly_untouched; then
    ok "定期実行の赤の Issue が開いていれば、本実行は検査も印の取得もせずに止まり、Issue の URL と次の一手を出す"
  else bad "定期実行の赤の Issue が開いているのに止まらない、または止まる前に何かした (rc=$RC)"; dump; fi
  weekly_runs success
  run_orch --only footer
  if [[ "$RC" -eq 1 ]] && has "RELEASE_RESULT=stopped" && has "$issues/77" && weekly_untouched; then
    ok "直近の定期実行が合格でも前の赤の Issue が開いていれば止まる（段を 1 つだけ呼ぶ入口も同じ）"
  else bad "前の赤の Issue が開いているのに進んだ (rc=$RC)"; dump; fi

  weekly_runs failure; weekly_issue open "" ""; weekly_issue all "" ""
  run_orch --dry-run
  if [[ "$RC" -eq 1 ]] && has "RELEASE_RESULT=stopped" && has "その回の Issue がどこにも無い（自動起票の失敗とみなす）: $runs/701" \
    && [[ "$(stop_tail 3)" == *"$marker"* ]] && weekly_untouched; then
    ok "直近の定期実行が赤で Issue がどこにも無ければ、dry-run の時点で止まり、実行の URL と Issue の立て方を出す"
  else bad "自動起票の失敗で止まらない、または実行の URL を出さない (rc=$RC)"; dump; fi

  rm -f "$dir/issues-open.json"
  run_orch
  if [[ "$RC" -eq 2 ]] && has "RELEASE_RESULT=unavailable" && has "NG: [preflight] 判定材料を取得できない — 週 1 回の通し検査の状態を判定できない（rc=2・" && weekly_untouched; then
    ok "Issue の状態を照会できなければ、判定できないとして止まる（rc=2）"
  else bad "Issue の状態を照会できないのに進んだ (rc=$RC)"; dump; fi
  : >"$STATE/weekly-gate.silent"
  run_orch
  rm -f "$STATE/weekly-gate.silent"
  if [[ "$RC" -eq 2 ]] && has "RELEASE_RESULT=unavailable" && has "WEEKLY_GATE= の行を読めない" && weekly_untouched; then
    ok "判定が何も言わずに 0 で終わっても、進んでよいとは読まない（rc=2）"
  else bad "判定の行が無いのに進んだ (rc=$RC)"; dump; fi

  weekly_issue open "" ""; weekly_issue all closed "$marker"
  run_orch --dry-run
  if [[ "$RC" -eq 0 ]] && has "RELEASE_RESULT=dry-run" && has "RUN_CONCLUSION=failure"; then ok "直近の定期実行が赤でも、その回の Issue が閉じていれば進む"
  else bad "閉じた Issue の赤で止まった (rc=$RC)"; dump; fi
  weekly_runs ""; weekly_issue open open '手で起動したフル run-all（weekly-run-all）が失敗しました。'
  run_orch --dry-run
  if [[ "$RC" -eq 0 ]] && has "RELEASE_RESULT=dry-run" && has "NOTE=週 1 回の通し検査は、"; then ok "手で起動した回の赤だけなら止まらない（定期実行がまだ無いことは知らせる）"
  else bad "手で起動した回の赤で止まった、または知らせずに進んだ (rc=$RC)"; dump; fi

  calls="$(grep -c . "$STATE/weekly-gate.log")"
  run_orch --due
  if [[ "$(grep -c . "$STATE/weekly-gate.log")" == "$calls" ]]; then ok "公開を始めない入口（--due）は、週 1 回の通し検査を確かめない"
  else bad "--due が週 1 回の通し検査を確かめた (rc=$RC)"; dump; fi
  rm -rf "$dir" "$STATE/weekly-gate.real"
  # release-runtime.sh がこのケース群の完走を確かめる
  # shellcheck disable=SC2034
  RELEASE_WEEKLY_GATE_REACHED=1
}
