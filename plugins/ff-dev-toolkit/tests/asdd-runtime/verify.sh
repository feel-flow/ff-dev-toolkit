#!/usr/bin/env bash
# 空振り検出: 市民開発の公開前の案内がない旧版の generate.mjs に新しい runtime.test.mjs を当て、見出しが無く赤になることを実測（2026-12-29）。
# 空振り検出: 同梱 Python の作業フォルダ探索の検査は、単体 3 本と埋め込み 2 か所の直しを 1 つずつ外した 5 変異がすべて赤（変数を外した対照が Windows で ran にならない回・対象が見つからない回も赤。2026-12-28 WSL 実測）。
# 空振り検出: 不完全/欠落検索・未信頼marker・検索0件の一覧省略・raw stderr漏洩・workテスト本体の無効化を変異で赤、無害コメントを緑と実測。必須ケースの成功出力が無い回も赤。
# 空振り検出: 既存Issueの紐付け（信頼できない作成者・別taskIdの印・別Issueに記録済み・読み戻し）と起票ラベル（実在照合・照会失敗をunverified・既存Issueのラベル不変、再試行で前回の報告を引き継ぐ条件の名前照合・本文に今回のevent、labelsを外した再試行で前回の報告を捨てる、今回Issueを記録していない失敗で報告を返さない、最新の本文に印があれば追記しない）の判定を1つずつ外す変異12件と、issue/labelsをeventへ含める変異1件、印の早期returnを信頼判定より前へ動かす変異1件、Issue確定の判定を前回から引き継いだIssueで代用する変異1件の計15件を、それぞれ対応するworkテストの赤として実測（2026-12-03）。
# 空振り検出: generate.mjs の probeMultiReview が MULTI_AGENT_LANE_PRECHECK=off を渡さないと、--check が codex app-server を呼んだとして 1 件赤になる（2026-11-25 実測）。
set -euo pipefail
test_root="$(cd "$(dirname "$0")" && pwd)"
# 部分 skip は reporter に依存しない経路で受け取る。node の TAP reporter はテスト内の
# stdout を `# ` 付きコメントへ畳むため（v22 の非 TTY 既定がこれ）、テストが console.log
# した `  ○ skip:` は `#   ○ skip:` になり、run-all の集計（行頭空白 + ○ skip）から漏れる。
# テスト側はマーカーファイルへ理由を書き、ここが suite の出力として 1 行ずつ出す。
marker="$(mktemp "${TMPDIR:-/tmp}/asdd-skip.XXXXXX")"
output="$(mktemp "${TMPDIR:-/tmp}/asdd-output.XXXXXX")"
trap 'rm -f "$marker" "$output"' EXIT HUP INT TERM
rc=0
# 必須ケースの成功行を照合するため reporter を固定する。既定 reporter は
# stdout が TTY かどうかと Node の版で動き、手元と CI で結果が変わる。
# 起動側へ一律 pin するのが横断ガードの契約
# （tests/lib/node-test-reporter.sh）。下の marker 経由の skip 受け渡しは reporter に
# 依存しない経路なので、pin しても出力の二重計上は起きない（test 側の console.log は
# marker 未設定のときだけ走る分岐）。
FORCE_COLOR=0 FF_ASDD_SKIP_MARKER="$marker" node --test --test-reporter=spec "$test_root"/*.test.mjs >"$output" 2>&1 || rc=$?
cat "$output" || rc=1
# 名前だけ残った/空になったworkテスト・権限テストを、他ファイルの成功で緑にしない。
for required in \
  'programs in the target folder are never started by bare name' \
  'bundled Python never starts programs in the target folder by bare name' \
  'a new project denies credential reads and asks before delete, send, deploy and billing without hooks' \
  'hand-written Claude settings keep every value, order and decision while only missing rules are added' \
  'an existing Codex configuration is never rewritten and the missing part is proposed' \
  'check reports missing permissions and full-permission defaults together with the fix' \
  'a secret finding or an unusable scan stops the save before commit and leaves nothing staged' \
  'large history reuses a closed trusted task with one search and one current Issue read' \
  'search indexing delay falls back to bounded pages and finds historical records before creating' \
  'the real child-process adapter redacts authentication errors for record and status CLI' \
  'records that name no Issue or labels keep the event, calls and create argv unchanged' \
  'a named existing Issue is linked once and later records and status find it without naming it' \
  'linking refuses pull requests, other repositories, untrusted openers, other tasks and a task recorded elsewhere before any write' \
  'labels are verified across pages and only existing names reach the create argv' \
  'a lost link response is reconciled by its marker without editing again' \
  'a failed or malformed label lookup files the Issue without labels and reports them unverified' \
  'a lost creation response keeps the labels report of the filing that happened' \
  'a filing that truly failed is never reported as labels applied to the Issue used afterwards' \
  'issue and labels values are validated before any GitHub call'; do
  if ! grep -F "✔ ${required} (" "$output" >/dev/null; then
    echo "✗ ASDD recording case was not successfully executed: ${required}" >&2
    rc=1
  fi
done
while IFS= read -r reason; do
  [ -n "$reason" ] && printf '  ○ skip: %s\n' "$reason"
done < "$marker"
exit "$rc"
