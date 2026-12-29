#!/usr/bin/env bash
# PR の本文ファイルと再オープン時の重複通知。共通の準備は guard-issue-collision と共有する。
# run-all-depends: hooks/guard-issue-collision.sh hooks/asdd-hook-gate.sh tests/guard-issue-collision/fixture.sh tests/lib/* scripts/lib/*
# 空振り検出: 本文の検査が空なら件数が増えず赤。reopen 照会を外した写しでは通知が消えることも確認する。
# 変異検出: 本文ファイル（body-file-cases.sh。Issue `#3316`）は、通常ファイルかの検査を外す（BF-M1）と FIFO を開いて判定が止まり、同じ呼び出しでの
#   書き出しの検査を外す（BF-M2）と古い中身を確かめたことにして黙って通し、読む量の上限を外す（BF-M3）と通知が消え、未確定のパスの検査を外す
#   （BF-M4）と理由が食い違い、tee の 2 番目以降の出力先を見ない（BF-M7）と黙って通し、上書きする古い中身を 400 行より後ろまで読む（BF-M8）と
#   送らない番号で止め、--repo の無い作成を数えない（BF-M9）と案内から今のリポジトリが消えて、それぞれ赤になる（suite の中で毎回写しへ当てる。2026-12-24 macOS 実測）。
# 変異検出: 止まった判定（BF-M1）の子孫を残さない検査は、見張りの停止をグループごとから先頭の bash だけに替えると赤になる。直す前は、
#   1 回の実行ごとに bash 2 個と head 1 個が残っていた。終了まで回した回と、BF-M1 の最中に TERM / INT / KILL を先頭だけ・グループへ
#   送った回は、どれも 3 秒以内に 0 個になる（2026-12-24 macOS 実測）。
# 空振り検出: 語の全体が $'…' の本文ファイルを読まない形へ戻すと、重複の拒否（bf-ansi-c）が「未確認」の通知に変わって赤（2026-12-24 macOS 実測）。
# 空振り検出: 本文ファイルが無い・切れたリンク・ディレクトリ・FIFO・権限なし・上限超え・未確定のパスは、どれも黙って通さず理由つきの「未確認」に
#   することを要求する。直す前の判定では、401 行目より後ろの重複・FIFO・ディレクトリ・上限超え・同じ呼び出しで書き換えるファイルを黙って通していた（2026-12-24 実測）。
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$ROOT/hooks/guard-issue-collision.sh"
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
isolate_hook_env "FF_DEV_TOOLKIT_SKIP FF_ISSUE_COLLISION_ACK" "$TARGET"
unset FF_ISSUE_COLLISION_ACK
. "$ROOT/tests/guard-issue-collision/fixture.sh"

# 本文ファイルの読み方と、読めない回の通知（Issue `#3316`）
# shellcheck source=body-file-cases.sh
. "$SCRIPT_DIR/body-file-cases.sh"

[ "$PASS" -gt 0 ] || { echo "body-file checks missing" >&2; exit 1; }

# ── gh pr reopen <N> 前の確認（止めない・ACK で黙らせられる・照会失敗は「未確認」） ──
printf 'issue-collision: gh pr reopen checks\n'
export STUB_GH_VIEW_ARGS_FILE="$tmp/gh-view.args"
export STUB_GH_LIST_ARGS_FILE="$tmp/gh-list.args"

# 1. close コメント（closedAt より後の非 minimized コメントには上書きされない / バックスラッシュを二重化しない）と
#    同じ Issue を参照する別の open PR（Refs / headRefName / 直接 URL / 複数バッククォート後）を note で名指し（止めない・--search を使わない）
export STUB_GH_VIEW_RC=0
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{
  number: 10,
  state: "CLOSED",
  closedAt: "2026-11-28T10:00:00Z",
  title: "old attempt",
  body: ("Closes " + $h + "9"),
  headRefName: ("feat/" + $h + "9-old"),
  url: "https://github.com/owner/repo/pull/10",
  closingIssuesReferences: [],
  comments: [
    {author: {login: "bot"}, createdAt: "2026-11-27T01:00:00Z", body: "古いコメント", isMinimized: false},
    {author: {login: "alice"}, createdAt: "2026-11-28T09:59:58Z", body: "同じ Issue を別の PR に一本化する\nパス C:\\work\\a.sh", isMinimized: false},
    {author: {login: "bob"}, createdAt: "2026-11-28T10:05:00Z", body: "close 5 分後の通常コメント", isMinimized: false},
    {author: {login: "noise"}, createdAt: "2026-11-28T10:06:00Z", body: "折りたたまれた雑音", isMinimized: true}
  ]
}')"
export STUB_GH_RC=0
export STUB_GH_BODY="$(jq -nc --arg h "$h" '[
  {number: 10, title: "self closed", body: ("Closes " + $h + "9"), headRefName: ("feat/" + $h + "9-old"), closingIssuesReferences: []},
  {number: 12, title: "一本化先の PR", body: ("Refs:" + $h + "9"), headRefName: "feat/unified", closingIssuesReferences: []},
  {number: 13, title: "別案ブランチ", body: "本文なし", headRefName: ("feat/" + $h + "9-alt"), closingIssuesReferences: []},
  {number: 15, title: "直接 URL", body: "Tracking: https://github.com/owner/repo/issues/9", headRefName: "chore/url", closingIssuesReferences: []},
  {number: 16, title: "二重バッククォート後", body: ("記法 ``<!--`` の後ろ\nCloses " + $h + "1, and " + $h + "9"), headRefName: "chore/bt", closingIssuesReferences: []},
  {number: 17, title: ("docs: explain `Closes " + $h + "9`"), body: "本文なし", headRefName: "chore/title-code", closingIssuesReferences: []},
  {number: 14, title: "フェンス内のみ", body: ("```\nCloses " + $h + "9\n```"), headRefName: "chore/doc", closingIssuesReferences: []}
]')"
note_expected reopen-e2e "gh pr reopen 10"
reopen_msg="$(printf '%s' "$OUT" | jq -r '.systemMessage')"
case "$reopen_msg" in
  *"PR ${h}10"*'最後の close コメント（@alice / 2026-11-28T09:59:58Z）: 同じ Issue を別の PR に一本化する パス C:\work\a.sh'*"${h}12"*"一本化先の PR"*"${h}13"*"別案ブランチ"*"${h}15"*"直接 URL"*"${h}16"*"二重バッククォート後"*'FF_ISSUE_COLLISION_ACK=1'*) ;;
  *) echo "reopen note missing expected fields: $reopen_msg" >&2; exit 1 ;;
esac
case "$reopen_msg" in
  *'close 5 分後の通常コメント'*|*'折りたたまれた雑音'*|*'C:\\work'*|*"${h}14"*|*"${h}17"*) echo "reopen note included post-close/minimized/escaped/quoted noise: $reopen_msg" >&2; exit 1 ;;
esac
case "$reopen_msg" in
  *"別の open PR:"*"${h}10"*) echo "reopen note listed self PR as other open PR: $reopen_msg" >&2; exit 1 ;;
esac
case "$(cat "$STUB_GH_LIST_ARGS_FILE")" in
  *'--search'*) echo "reopen gh pr list must not use --search (drops headRefName-only PRs): $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
  *'--limit 100'*) ;;
  *) echo "reopen gh pr list missing --limit 100: $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
esac
PASS=$((PASS + 2))

# 2. ACK（区間先頭）で黙る。プロセス環境の ACK は効かない。SKIP=issue-collision で黙る。--help は黙る。
allow_expected reopen-ack "FF_ISSUE_COLLISION_ACK=1 gh pr reopen 10"
FF_ISSUE_COLLISION_ACK=1 note_expected reopen-env-ack-ignored "gh pr reopen 10"
FF_DEV_TOOLKIT_SKIP=issue-collision allow_expected reopen-skip "gh pr reopen 10"
judge_allow reopen-help "gh pr reopen --help"

# 3. PR URL・#付き番号・-c コメント・-R repo・cd 先の作業ディレクトリ・前置リダイレクト・-- 経由ターゲット
judge_note reopen-url "gh pr reopen https://github.com/other/proj/pull/10 -c 'retry'"
case "$(cat "$STUB_GH_LIST_ARGS_FILE")" in
  *'--repo other/proj'*) ;;
  *) echo "reopen URL did not pass --repo to gh pr list: $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-hash-num "gh -R org/custom pr reopen '${h}10'"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  *'--repo org/custom -- 10'*) ;;
  *) echo "reopen -R / hash-num normalization failed: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-cd-wt "cd '$wt' && gh pr reopen 10"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  "PWD=${wt}"$'\t'*) ;;
  *) echo "reopen cd wt did not track view PWD: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
case "$(cat "$STUB_GH_LIST_ARGS_FILE")" in
  "PWD=${wt}"$'\t'*) ;;
  *) echo "reopen cd wt did not track list PWD: $(cat "$STUB_GH_LIST_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-redir "gh pr reopen 2>/dev/null 10"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  *' -- 10'*) ;;
  *) echo "reopen leading redirect misparsed target: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
judge_note reopen-dash-branch "gh pr reopen -- -dash-branch"
case "$(cat "$STUB_GH_VIEW_ARGS_FILE")" in
  *' -- -dash-branch'*) ;;
  *) echo "reopen -- target failed: $(cat "$STUB_GH_VIEW_ARGS_FILE")" >&2; exit 1 ;;
esac
PASS=$((PASS + 5))

# 4. コメントなし & 別 open PR なし / close 後コメントのみのケース
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:15,state:"CLOSED",closedAt:"2026-11-28T10:00:00Z",title:"clean",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[],comments:[]}')"
export STUB_GH_BODY='[]'
judge_note reopen-clean "gh pr reopen 15"
case "$JOUT" in
  *'最後の close コメント: なし'*'別の open PR: なし'*) ;;
  *) echo "reopen clean case mismatch: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:15,state:"CLOSED",closedAt:"2026-11-28T10:00:00Z",title:"after only",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[],comments:[{author:{login:"bob"},createdAt:"2026-11-28T10:05:00Z",body:"後追いコメント",isMinimized:false}]}')"
judge_note reopen-post-close-only "gh pr reopen 15"
case "$JOUT" in
  *'最後の close コメント: なし（close 後にコメントあり: @bob / 2026-11-28T10:05:00Z: 後追いコメント）'*) ;;
  *) echo "reopen post-close-only mismatch: $JOUT" >&2; exit 1 ;;
esac
PASS=$((PASS + 2))

# 5. 照会失敗・解析不能・打ち切りは「未確認」と出して黙って通さない
export STUB_GH_VIEW_RC=1
note_expected reopen-view-fail "gh pr reopen 10"
case "$(printf '%s' "$OUT" | jq -r '.systemMessage')" in
  *'未確認'*) ;;
  *) echo "reopen view fail missing 未確認: $OUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_RC=0
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:10,state:"CLOSED",title:"no comments key",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[]}')"
export STUB_GH_RC=1
judge_note reopen-list-fail-and-no-comments "gh pr reopen 10"
case "$JOUT" in
  *'最後の close コメント: 未確認'*'別の open PR: 未確認'*) ;;
  *) echo "reopen list fail / missing comments did not emit 未確認: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_BODY='{"number":10,"state":"CLOSED","title":"bad body","body":{},"headRefName":"feat/x","comments":[]}'
export STUB_GH_RC=0
export STUB_GH_BODY='[]'
judge_note reopen-bad-body-type "gh pr reopen 10"
case "$JOUT" in
  *'別の open PR: 未確認'*) ;;
  *) echo "reopen body:{} fell back instead of 未確認: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_VIEW_BODY="$(jq -nc --arg h "$h" '{number:10,state:"CLOSED",title:"ok",body:("Closes "+$h+"9"),headRefName:"feat/x",closingIssuesReferences:[],comments:[{author:{login:"bob"},body:"別 PR に統合"}]}')"
export STUB_GH_BODY='[{}]'
judge_note reopen-bad-list-elem "gh pr reopen 10"
case "$JOUT" in
  *'別の open PR: 未確認'*) ;;
  *) echo "reopen [{}] list element fell back instead of 未確認: $JOUT" >&2; exit 1 ;;
esac
export STUB_GH_BODY="$(jq -nc '[range(100;200) | {number:.,title:"filler",body:"",headRefName:"chore/x",closingIssuesReferences:[]}]')"
judge_note reopen-list-truncated "gh pr reopen 10"
case "$JOUT" in
  *'別 PR に統合'*'未確認'*) ;;
  *) echo "reopen truncated list missing 未確認: $JOUT" >&2; exit 1 ;;
esac
judge_note reopen-unknown-cd 'cd "$1" && gh pr reopen 10'
case "$JOUT" in
  *'未確認'*) ;;
  *) echo "reopen unknown cd missing 未確認: $JOUT" >&2; exit 1 ;;
esac
PASS=$((PASS + 6))

# 6. reopen 変異検出: ff_ic_query_reopen を空にした写しでは reopen note が消えて検出できる
mkdir -p "$tmp/mut-reopen/hooks" "$tmp/mut-reopen/tests/lib"
cp "$TARGET" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/mut-reopen/hooks/"
cp "$ROOT/tests/lib/review-shell-lex.sh" "$ROOT/tests/lib/shell-cwd-track.sh" "$ROOT/tests/lib/issue-collision-scan.sh" "$tmp/mut-reopen/tests/lib/"
mkdir -p "$tmp/mut-reopen/scripts/lib"
cp "$ROOT/scripts/lib/bounded-run.sh" "$tmp/mut-reopen/scripts/lib/"
printf '\nff_ic_query_reopen() { return 0; }\n' >> "$tmp/mut-reopen/tests/lib/issue-collision-scan.sh"
run "gh pr reopen 10" "$tmp/mut-reopen/hooks/guard-issue-collision.sh"
[ -z "$OUT" ] || { echo "reopen-drop mutation unexpectedly emitted output: $OUT" >&2; exit 1; }
unset STUB_GH_VIEW_RC STUB_GH_VIEW_BODY STUB_GH_VIEW_ARGS_FILE STUB_GH_LIST_ARGS_FILE
PASS=$((PASS + 1))
printf 'ok reopen checks and mutation detected\n'

echo "issue-collision-pr: all $PASS checks passed"
REACHED_END=1
