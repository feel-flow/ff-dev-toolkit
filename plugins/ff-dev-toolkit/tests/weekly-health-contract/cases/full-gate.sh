# shellcheck shell=bash
# verify.sh から読み込む。週 1 回の通し検査（非公開側の weekly-run-all.yml の定期実行）の赤が残る間は次の公開を
# 始めない、という判定 scripts/check-weekly-full-gate.sh と、その判定が読む目印を書く失敗起票の step を検査する。
#
# gh のスタブは、実行と Issue の台帳（配列の JSON）へ、本物の API と同じ絞り込み（event・branch・status・state・
# since・ページ分割）を当てて返す。判定側が絞り込みの条件を落とすと、返る中身が変わって赤になる。
# 想定外の呼び出し（書き込みを含む）は記録して失敗する。
#
# この節は判定スクリプトを 60 回あまり起動するので、スタブと補助関数は外部コマンドをなるべく起動しない
# （tests/time-budget の上限に収める）。台帳は 1 行 1 件の JSON で、スタブが jq -s で読む。

FG_CHECKER="$REPO_ROOT/scripts/check-weekly-full-gate.sh"
FG_WORKFLOW="$REPO_ROOT/.github/workflows/weekly-run-all.yml"
FG_REPO="$(printf '%s%s' 'feel-flow/feelflow-' 'plugins')"
FG="$TMP/full-gate"
FG_BIN="$FG/bin"
mkdir -p "$FG_BIN"

cat > "$FG_BIN/gh" <<'STUBEOF'
#!/usr/bin/env bash
set -uo pipefail
printf '%s\n' "$*" >> "$FG_STATE/calls"
unexpected() { printf '%s\n' "$*" >> "$FG_STATE/unexpected"; echo "gh: unexpected stub invocation: $*" >&2; exit 64; }
answer() { # $1=照会の名前。残りは台帳から応答を作る jq の引数
  local name="$1" rc=0; shift
  if [ -f "$FG_STATE/$name.fail" ]; then echo "gh: stubbed $name failure (HTTP 502)" >&2; exit 1; fi
  if [ -f "$FG_STATE/$name.raw" ]; then cat "$FG_STATE/$name.raw"; exit 0; fi
  jq -c "$@" || rc=$?
  # Issue の照会に 1 回答えた後で台帳が変わる（照会の間に人が Issue を開き直す）回
  case "$name" in issues-*) [ ! -f "$FG_STATE/issues.after" ] || mv "$FG_STATE/issues.after" "$FG_STATE/issues.json" ;; esac
  exit "$rc"
}
case "$1 $2" in
  "issue list")
    [ "$3 $4 $5 $6 $7 $8 $9" = "--state open --limit 200 --json number,title --jq" ] || unexpected "$@"
    jq -s '[.[] | select(.state == "open")]' "$FG_STATE/issues.json" | jq -r "${10}"; exit ;;
  "label list") printf '%s\n' bug documentation priority:high; exit 0 ;;
  "issue create" | "issue comment")
    printf '%s\n' "$2" >> "$FG_STATE/writes"
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --title) printf '%s' "$2" > "$FG_STATE/written-title" ;;
        --body) printf '%s' "$2" > "$FG_STATE/written-body" ;;
        --label) printf '%s\n' "$2" >> "$FG_STATE/written-labels" ;;
      esac
      shift
    done
    exit 0 ;;
esac
[ "$1 $2 $3" = "api --hostname github.com" ] || unexpected "$@"
shift 3
paged=0
if [ "$1 ${2:-}" = "--paginate --slurp" ]; then paged=1; shift 2; fi
[ "$#" -eq 1 ] || unexpected "$@"
route="$1"
q_event="" q_branch="" q_status="" q_per_page="" q_state="" q_since=""
rest="${route#*\?}&"
while [ -n "$rest" ]; do
  pair="${rest%%&*}"; rest="${rest#*&}"
  case "${pair%%=*}" in event | branch | status | per_page | state | since) printf -v "q_${pair%%=*}" '%s' "${pair#*=}" ;; esac
done
case "$route" in
  "repos/$FG_STUB_REPO") answer repo -n '{default_branch: "develop"}' ;;
  "repos/$FG_STUB_REPO/actions/workflows/weekly-run-all.yml/runs?"*)
    answer runs -s --arg event "$q_event" --arg branch "$q_branch" --arg status "$q_status" --arg per "$q_per_page" '
      [.[] | select(($event == "" or .event == $event) and ($branch == "" or .head_branch == $branch) and ($status == "" or .status == $status))]
      | sort_by(.created_at) | reverse
      | {total_count: length, workflow_runs: .[0:($per | if . == "" then 30 else tonumber end)]}' "$FG_STATE/runs.json" ;;
  "repos/$FG_STUB_REPO/issues?"*)
    # 1 ページ 2 件に縮めて、全ページを読まない判定を見つける
    answer "issues-$q_state" -s --arg state "$q_state" --arg since "$q_since" --argjson paged "$paged" '
      [.[] | select(($state == "all" or .state == (if $state == "" then "open" else $state end)) and .updated_at >= $since)]
      | [range(0; ([length, 1] | max); 2) as $i | .[$i:$i + 2]] | if $paged == 1 then . else .[0] end' "$FG_STATE/issues.json" ;;
  *) unexpected "$@" ;;
esac
STUBEOF
chmod +x "$FG_BIN/gh"

FG_STATE="" FG_OUT="" FG_RC=0
FG_NL=$'\n'
FG_RUNS="https://github.com/$FG_REPO/actions/runs"
FG_ISSUES="https://github.com/$FG_REPO/issues"
fg_case() { # $1=ケース名。台帳を空で作り直す
  FG_STATE="$FG/$1"
  mkdir -p "$FG_STATE"
  : > "$FG_STATE/runs.json"
  : > "$FG_STATE/issues.json"
}
fg_run() { # $1=id $2=event $3=branch $4=conclusion $5=created_at [$6=run_started_at] [$7=run_attempt。JSON の値]
  printf '{"id":%s,"event":"%s","head_branch":"%s","status":"completed","conclusion":"%s","created_at":"%s","run_started_at":"%s","updated_at":"%s","run_attempt":%s,"html_url":"%s"}\n' \
    "$1" "$2" "$3" "$4" "$5" "${6:-$5}" "${6:-$5}" "${7:-1}" "$FG_RUNS/$1" >> "$FG_STATE/runs.json"
}
fg_issue() { # $1=番号 $2=state $3=本文 [$4=updated_at] [$5=pr] [$6=title]
  local body="\"$3\"" extra=""
  case "$3" in *[\"[:cntrl:]]* | *\\*) body="$(jq -n --arg body "$3" '$body')" ;; esac
  [ "${5:-}" != pr ] || extra=',"pull_request":{}'
  printf '{"number":%s,"state":"%s","title":"%s","body":%s,"updated_at":"%s","html_url":"%s"%s}\n' \
    "$1" "$2" "${6:-ci}" "$body" "${4:-2027-01-31T00:00:00Z}" "$FG_ISSUES/$1" "$extra" >> "$FG_STATE/issues.json"
}
fg_marker() { printf '<!-- weekly-run-all-schedule-red run_id=%s attempt=%s -->' "$1" "${2:-1}"; } # $1=実行の ID [$2=試行の番号]
fg_check() {
  FG_RC=0
  FG_OUT="$(FG_STATE="$FG_STATE" FG_STUB_REPO="$FG_REPO" PATH="$FG_BIN:$PATH" bash "$FG_CHECKER" "$@" 2>&1)" || FG_RC=$?
}
fg_has() { case "$FG_NL$FG_OUT$FG_NL" in *"$FG_NL$1$FG_NL"*) return 0 ;; esac; return 1; }
fg_dump() { printf '%s' "$FG_OUT" | tr '\n' ' '; }
fg_expect() { # $1=説明 $2=終了コード $3...=あるべき行（先頭が ! なら、その語で始まる行が無いこと）
  local label="$1" want="$2" line missing=""
  shift 2
  fg_check
  for line in "$@"; do
    case "$line" in
      !*) case "$FG_NL$FG_OUT" in *"$FG_NL${line#!}"*) missing="${missing} [余分: ${line#!}]" ;; esac ;;
      *) fg_has "$line" || missing="${missing} [無い: ${line}]" ;;
    esac
  done
  if [ "$FG_RC" -eq "$want" ] && [ -z "$missing" ]; then ok "通し検査の赤: $label"
  else bad "通し検査の赤: ${label}（rc=${FG_RC}、想定 ${want}）${missing}: $(fg_dump)"; fi
}
fg_unknown() { fg_expect "$1" 2 'WEEKLY_GATE=unknown' '!WEEKLY_GATE=clear' '!WEEKLY_GATE=blocked'; }

if [ ! -f "$FG_CHECKER" ] || [ ! -f "$FG_WORKFLOW" ]; then
  bad "通し検査の赤の判定スクリプトか workflow が無い（この節は何も測っていない）: $FG_CHECKER / $FG_WORKFLOW"
else

# --- 判定（公開を始めてよいか）---------------------------------------------------
fg_case red-open
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
fg_issue 11 open "$(fg_marker 501)"$'\n\n赤の説明'
fg_expect '直近が赤で Issue が開いていれば止まり、Issue の URL と次の一手を出す' 1 \
  'WEEKLY_GATE=blocked' "ISSUE_URL=$FG_ISSUES/11" 'RUN_ID=501' "RUN_URL=$FG_RUNS/501" \
  'NEXT=Issue の実行ログを見て赤を直し、直したら Issue を閉じてから再実行する'

fg_case green-old-open
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
fg_run 502 schedule develop success 2027-01-10T21:00:05Z
fg_issue 11 open "$(fg_marker 501)"
fg_expect '直近が合格でも、前の赤の Issue が開いていれば止まる' 1 \
  'WEEKLY_GATE=blocked' "ISSUE_URL=$FG_ISSUES/11" 'RUN_ID=502' 'RUN_CONCLUSION=success'

fg_case two-open
fg_run 503 schedule develop timed_out 2027-01-17T21:00:05Z
fg_issue 11 open "$(fg_marker 501)"
fg_issue 12 closed 'ほかの Issue'
fg_issue 13 open 'ほかの Issue'
fg_issue 14 open "$(fg_marker 503)"$'\r\n\r\n行末が CRLF の本文'
fg_expect '開いている赤の Issue は、2 ページ目のものと CRLF の本文も含めて全部出す' 1 \
  'WEEKLY_GATE=blocked' "ISSUE_URL=$FG_ISSUES/11" "ISSUE_URL=$FG_ISSUES/14" "!ISSUE_URL=$FG_ISSUES/13"

fg_case manual-red-only
fg_run 601 workflow_dispatch chore/work failure 2027-01-05T03:00:00Z
fg_run 602 workflow_dispatch develop failure 2027-01-06T03:00:00Z
fg_issue 21 open '手で起動したフル run-all（weekly-run-all）が失敗しました。'
fg_expect '手で起動した回の赤だけなら止まらず、定期実行がまだ無いことを知らせて進む' 0 \
  'WEEKLY_GATE=clear' 'NOTE=週 1 回の通し検査は、2026-12-25 に戻してからまだ 1 回も完了していない' '!RUN_ID=' '!ISSUE_URL='

fg_case manual-red-newer
fg_run 502 schedule develop success 2027-01-10T21:00:05Z
fg_run 603 workflow_dispatch develop failure 2027-01-12T03:00:00Z
fg_issue 21 open '手で起動したフル run-all（weekly-run-all）が失敗しました。'
fg_expect '直近の定期実行が合格なら、その後に手で起動した回の赤では止まらない' 0 \
  'WEEKLY_GATE=clear' 'RUN_ID=502' 'RUN_CONCLUSION=success' '!NOTE='

fg_case green
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
fg_run 502 schedule develop success 2027-01-10T21:00:05Z
fg_issue 11 closed "$(fg_marker 501)"
fg_expect '直近が合格で赤の Issue が開いていなければ、何も足さずに進む' 0 \
  'WEEKLY_GATE=clear' 'RUN_ID=502' '!NOTE=' '!ISSUE_URL=' '!REASON='

fg_case red-closed
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
fg_issue 11 closed "$(fg_marker 501)" 2027-01-04T02:00:00Z
fg_expect '直近が赤でも、その回の Issue が閉じていれば直したとみなして進む' 0 'WEEKLY_GATE=clear' 'RUN_ID=501' 'RUN_CONCLUSION=failure'

fg_case red-no-issue
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
fg_run 503 schedule develop timed_out 2027-01-17T21:00:05Z '' 2
fg_issue 11 closed "$(fg_marker 501 2)"
fg_issue 12 closed 'ci: weekly run-all red（定期実行 503 の 2 回目・自動起票）を直した記録'
fg_expect '直近が赤でその回の Issue がどこにも無ければ、起票の失敗とみなして止まり、実行の URL を出す' 1 \
  'WEEKLY_GATE=blocked' 'RUN_ID=503' "RUN_URL=$FG_RUNS/503" '!ISSUE_URL='
# 案内した次の一手（目印を 1 行目に書いた Issue を立て、直して閉じる）を実行すると、実際に進めること
fg_next_marker="$(sed -n 's/^NEXT=.*「\(<!-- .* -->\)」.*$/\1/p' <<<"$FG_OUT")"
fg_issue 15 closed "${fg_next_marker:-目印を読み取れない}"
fg_expect '起票の失敗で止まった後、案内どおりに立てた Issue を閉じれば進む' 0 'WEEKLY_GATE=clear' 'RUN_ID=503'

fg_case rerun-red
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z 2027-01-12T01:00:00Z 2
fg_run 502 schedule develop success 2027-01-10T21:00:05Z
fg_expect '直近は試行の開始時刻で決める（古い回の re-run の赤を先に始まった合格で隠さない）' 1 'WEEKLY_GATE=blocked' 'RUN_ID=501'

# 同じ実行をやり直した赤。前の試行の Issue は、やり直しが走っている間に閉じた
fg_case rerun-red-old-issue
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z 2027-01-12T01:00:00Z 2
fg_issue 11 closed "$(fg_marker 501 1)" 2027-01-12T01:30:00Z
fg_expect '前の試行の Issue は、閉じた時刻に関わらず、やり直しの赤の Issue に数えない（自動起票の失敗を隠さない）' 1 \
  'WEEKLY_GATE=blocked' 'RUN_ID=501' '!ISSUE_URL='
fg_issue 12 closed "$(fg_marker 501 2)" 2027-01-12T03:00:00Z
fg_expect 'やり直しの赤の Issue が閉じていれば、直したとみなして進む' 0 'WEEKLY_GATE=clear' 'RUN_ID=501'

fg_case reopened
fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
fg_issue 11 open "$(fg_marker 501)"
mv "$FG_STATE/issues.json" "$FG_STATE/issues.after"
fg_issue 11 closed "$(fg_marker 501)"
fg_expect '照会の間に開き直された Issue も、開いている Issue として止まる' 1 'WEEKLY_GATE=blocked' "ISSUE_URL=$FG_ISSUES/11"

fg_case before-resume
fg_run 401 schedule develop failure 2026-11-08T21:01:03Z
fg_expect '定期実行を戻す前の赤では止まらない' 0 'WEEKLY_GATE=clear' 'NOTE=週 1 回の通し検査は、2026-12-25 に戻してからまだ 1 回も完了していない' '!RUN_ID='

fg_case cancelled
fg_run 501 schedule develop cancelled 2027-01-03T21:00:05Z
fg_expect '途中で取り消された回は、合否が出ていないことを知らせて進む' 0 'WEEKLY_GATE=clear' 'NOTE=直近の週 1 回の通し検査は合否が出ていない（cancelled）'

fg_case lookalikes
fg_run 502 schedule develop success 2027-01-10T21:00:05Z
fg_issue 31 open $'目印の説明\n'"$(fg_marker 501)"
fg_issue 32 open "$(fg_marker 501)" 2027-01-31T00:00:00Z pr
fg_issue 33 open "$(fg_marker 50x)"
fg_expect '目印を本文の途中で引用した Issue・PR・実行の ID が数字でない行は、赤の Issue に数えない' 0 'WEEKLY_GATE=clear' '!ISSUE_URL='

# --- 判定できない入力（値を推測して進まない）-------------------------------------
fg_red() { # $1=ケース名。Issue の照会まで進む赤の台帳
  fg_case "$1"
  fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
  fg_issue 11 closed "$(fg_marker 501)"
}
for fg_name in repo runs issues-open issues-all; do
  fg_red "fail-$fg_name"; : > "$FG_STATE/$fg_name.fail"
  fg_unknown "${fg_name} の照会が失敗したら、判定できないとして止まる"
  fg_red "empty-$fg_name"; : > "$FG_STATE/$fg_name.raw"
  fg_unknown "${fg_name} の応答が空なら、判定できないとして止まる"
  fg_red "broken-$fg_name"; printf '%s\n' '{"workflow_runs": [ {"id":' > "$FG_STATE/$fg_name.raw"
  fg_unknown "${fg_name} の JSON が壊れていれば、判定できないとして止まる"
  fg_red "shape-$fg_name"; printf '%s\n' '{}' > "$FG_STATE/$fg_name.raw"
  fg_unknown "${fg_name} の応答に項目が無ければ、判定できないとして止まる"
done
for fg_name in id event head_branch status conclusion created_at run_started_at run_attempt html_url; do
  fg_red "run-without-$fg_name"
  jq -s --arg k "$fg_name" '{total_count: length, workflow_runs: map(del(.[$k]))}' "$FG_STATE/runs.json" > "$FG_STATE/runs.raw"
  fg_unknown "定期実行の ${fg_name} が無ければ、判定できないとして止まる"
done
for fg_name in 0 1.5 '"1"'; do
  fg_case "run-attempt-$fg_name"; fg_run 501 schedule develop success 2027-01-03T21:00:05Z '' "$fg_name"
  fg_unknown "試行の番号が正の整数でなければ（${fg_name}）、判定できないとして止まる"
done
fg_red runs-count-only; printf '%s\n' '{"total_count": 3, "workflow_runs": []}' > "$FG_STATE/runs.raw"
fg_unknown '件数はあるのに一覧が空なら、定期実行がまだ無いとは読まない'
fg_red runs-unfiltered; fg_run 603 workflow_dispatch develop success 2027-01-12T03:00:00Z
jq -s '{total_count: length, workflow_runs: .}' "$FG_STATE/runs.json" > "$FG_STATE/runs.raw"
fg_unknown '定期実行でない回が一覧に混ざれば、判定できないとして止まる'
fg_case odd-conclusion; fg_run 501 schedule develop someday 2027-01-03T21:00:05Z
fg_unknown '知らない結論は、合格にも赤にも数えずに止まる'
for fg_name in number state html_url body; do
  for fg_state in open all; do
    fg_red "issue-without-$fg_name-$fg_state"
    jq -s --arg k "$fg_name" '[map(del(.[$k]))]' "$FG_STATE/issues.json" > "$FG_STATE/issues-$fg_state.raw"
    fg_unknown "Issue の ${fg_name} が無ければ、判定できないとして止まる（state=${fg_state}）"
  done
done
fg_red no-pages; printf '[]\n' > "$FG_STATE/issues-open.raw"
fg_unknown 'Issue のページが 1 つも無い応答は、赤の Issue が無いとは読まない'

# --- 判定を緩める入口が無いこと・読み取りだけであること ---------------------------
fg_red options
for fg_name in --force --allow-red --repo; do
  fg_check "$fg_name"
  if [ "$FG_RC" -eq 64 ] && ! fg_has 'WEEKLY_GATE=clear'; then ok "通し検査の赤: ${fg_name} は使い方の誤り（64）で、判定を緩める入口にならない"
  else bad "通し検査の赤: ${fg_name} が受理された（rc=${FG_RC}）: $(fg_dump)"; fi
done
fg_undeclared="$(undeclared_env_reads "$FG_CHECKER")"
if [ -z "$fg_undeclared" ]; then ok '通し検査の赤: 判定スクリプトは環境変数を読まない'
else bad "通し検査の赤: 判定スクリプトが環境変数を読む: $(tr '\n' ' ' <<<"$fg_undeclared")"; fi
if cat "$FG"/*/unexpected >/dev/null 2>&1; then
  bad "通し検査の赤: 想定外の gh の呼び出しがある: $(cat "$FG"/*/unexpected | tr '\n' ' ')"
elif [ "$(cat "$FG"/*/calls 2>/dev/null | grep -c '^api --hostname github.com ')" -gt 100 ]; then
  ok '通し検査の赤: 判定の gh の呼び出しは、名指しした非公開リポジトリの読み取りだけ'
else bad '通し検査の赤: gh の呼び出しの記録が足りない（この検査は何も測っていない）'; fi

# --- workflow: 毎週の起動と、失敗起票の目印 --------------------------------------
fg_block() { awk -v head="$1:" '$0 == head { f = 1; next } /^#/ { next } f && /^[^ ]/ { exit } f && NF { print }' "$FG_WORKFLOW"; }
if [ "$(fg_block on)" = $'  schedule:\n    - cron: "0 21 * * 0"\n  workflow_dispatch: {}' ]; then
  ok 'workflow: 日曜 21:00 UTC（月曜 6:00 日本時間）の定期実行と、手動の起動だけを持つ'
else bad "workflow: 起動の条件が想定と違う: $(fg_block on | tr '\n' ' ')"; fi
if [ "$(fg_block permissions)" = $'  contents: read\n  issues: write' ]; then ok 'workflow: 権限は contents: read と issues: write だけ'
else bad "workflow: 権限が想定と違う: $(fg_block permissions | tr '\n' ' ')"; fi
# shellcheck disable=SC2016  # 式の書き出しを文字どおりに比べる
if [ "$(fg_block concurrency)" = $'  group: weekly-run-all-${{ github.event_name }}\n  cancel-in-progress: false' ]; then
  ok 'workflow: 定期の回と手で起動した回は、別の待ち行列に入る（手で起動した回が、待っている定期の回を取り消さない）'
else bad "workflow: concurrency が想定と違う: $(fg_block concurrency | tr '\n' ' ')"; fi

# 失敗起票の step の run: をそのまま取り出して動かす（workflow の書式が変わって取り出せなければ赤）
fg_step="$FG/failure-step.sh"
awk '/^      - name: File or update failure issue$/ { s = 1; next }
     s && /^      - / { exit }
     s && /^        if: failure\(\)$/ { cond = 1 }
     s && cond && /^        run: \|$/ { r = 1; next }
     r && /^          / { print substr($0, 11); next }
     r && NF { exit }' "$FG_WORKFLOW" > "$fg_step"
fg_file_failure() { # $1=event $2=run_id [$3=試行の番号]。Issue を立てた（追記した）内容を台帳のケースへ残す
  rm -f "$FG_STATE"/writes "$FG_STATE"/written-*
  FG_STATE="$FG_STATE" FG_STUB_REPO="$FG_REPO" PATH="$FG_BIN:$PATH" GITHUB_EVENT_NAME="$1" GITHUB_RUN_ID="$2" \
    GITHUB_RUN_ATTEMPT="${3:-1}" RUN_URL="$FG_RUNS/$2" bash -e "$fg_step" > "$FG_STATE/step.log" 2>&1
}
fg_filed() { # $1=番号。起票した内容を台帳へ足す（開いている Issue にする。題名は、同じ題名の Issue を探す側が使う）
  fg_issue "$1" open "$(cat "$FG_STATE/written-body" 2>/dev/null)" '' '' "$(cat "$FG_STATE/written-title" 2>/dev/null)"
}
if ! awk 'index($0, "${{") { found = 1 } END { exit !(NR >= 20 && !found) }' "$fg_step"; then
  bad 'workflow: 失敗起票の step を取り出せないか、run: の中へ式を直接展開している'
else
  fg_case step-schedule
  fg_run 501 schedule develop failure 2027-01-03T21:00:05Z
  if fg_file_failure schedule 501 && [ "$(cat "$FG_STATE/writes")" = create ] \
    && [ "$(head -n 1 "$FG_STATE/written-body")" = "$(fg_marker 501)" ] && grep -qF "$FG_RUNS/501" "$FG_STATE/written-body" \
    && [ "$(tr '\n' ' ' < "$FG_STATE/written-labels")" = 'bug priority:high ' ]; then
    ok 'workflow: 定期実行の赤は、実行の ID と試行の番号を入れた目印を 1 行目に持つ Issue を新しく立てる'
  else bad "workflow: 定期実行の赤の起票が想定と違う: $(cat "$FG_STATE/step.log" "$FG_STATE/written-body" 2>/dev/null | head -n 3)"; fi
  fg_filed 41
  fg_expect 'workflow が立てた Issue が開いている間は止まる' 1 'WEEKLY_GATE=blocked' "ISSUE_URL=$FG_ISSUES/41"
  # 同じ実行をやり直してまた赤なら、前の試行の Issue が開いていても、その試行の Issue を別に立てる
  : > "$FG_STATE/runs.json"
  fg_run 501 schedule develop failure 2027-01-03T21:00:05Z 2027-01-12T01:00:00Z 2
  if fg_file_failure schedule 501 2 && [ "$(cat "$FG_STATE/writes")" = create ] && [ "$(head -n 1 "$FG_STATE/written-body")" = "$(fg_marker 501 2)" ]; then
    ok 'workflow: やり直しの赤は、前の試行の Issue へ追記せず、その試行の番号を入れた Issue を別に立てる'
  else bad "workflow: やり直しの赤が、その試行の Issue にならない: $(cat "$FG_STATE/writes" "$FG_STATE/step.log" 2>/dev/null | tr '\n' ' ')"; fi
  fg_filed 42
  fg_expect '前の試行とやり直しの Issue は、どちらも開いている間は止める' 1 'WEEKLY_GATE=blocked' "ISSUE_URL=$FG_ISSUES/41" "ISSUE_URL=$FG_ISSUES/42"
  # 別の回の赤は、前の赤の Issue が開いていても、その回の Issue を立てる
  if fg_file_failure schedule 502 && [ "$(cat "$FG_STATE/writes")" = create ] && [ "$(head -n 1 "$FG_STATE/written-body")" = "$(fg_marker 502)" ]; then
    ok 'workflow: 別の回の赤は、その回の Issue を別に立てる'
  else bad "workflow: 別の回の赤が、その回の Issue にならない: $(cat "$FG_STATE/writes" "$FG_STATE/step.log" 2>/dev/null | tr '\n' ' ')"; fi
  jq -c '.state = "closed"' "$FG_STATE/issues.json" > "$FG_STATE/issues.next" && mv "$FG_STATE/issues.next" "$FG_STATE/issues.json"
  fg_expect 'workflow が立てた Issue を閉じれば進む' 0 'WEEKLY_GATE=clear' 'RUN_ID=501'

  fg_case step-manual
  fg_run 502 schedule develop success 2027-01-10T21:00:05Z
  if fg_file_failure workflow_dispatch 603 && [ "$(cat "$FG_STATE/writes")" = create ] && [ "$(cat "$FG_STATE/written-title")" = 'ci: weekly run-all red（自動起票）' ] \
    && ! grep -qF 'weekly-run-all-schedule-red' "$FG_STATE/written-body"; then
    ok 'workflow: 手で起動した回の赤は、目印の無い集約 Issue になる'
  else bad "workflow: 手で起動した回の赤の起票が想定と違う: $(cat "$FG_STATE/step.log" "$FG_STATE/written-body" 2>/dev/null | head -n 3)"; fi
  fg_filed 43
  fg_expect '手で起動した回の Issue が開いていても止まらない' 0 'WEEKLY_GATE=clear' '!ISSUE_URL='
  if fg_file_failure workflow_dispatch 604 && [ "$(cat "$FG_STATE/writes")" = comment ]; then ok 'workflow: 手で起動した別の回の赤は、開いている集約 Issue へ追記する'
  else bad "workflow: 手で起動した回の赤が、集約 Issue にまとまらない: $(cat "$FG_STATE/writes" "$FG_STATE/step.log" 2>/dev/null | tr '\n' ' ')"; fi
fi
fi
# verify.sh が、この節を最後まで読み込んだことを確かめる
# shellcheck disable=SC2034
FULL_GATE_CASES_REACHED=1
