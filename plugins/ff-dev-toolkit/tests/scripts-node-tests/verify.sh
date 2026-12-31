#!/usr/bin/env bash
# scripts-node-tests: 開発元だけにある node テスト 6 本（scripts/tests/ の 4 本と ff-ad-checker・ff-mac-toolkit の各 1 本）を全件ゲートから回す。
# 空振り検出: 写しの木（当時の 3 本を 1 件ずつの合成テストに置き換えた root）で測った（2026-11-09 macOS / Bash 3.2.57 / Node 26.13.0）: 1 本を消す・名前だけ変える（.spec.mjs）・ディレクトリに置き換えるはいずれも N1 で rc 1、node を PATH から外すと N0 で rc 1、test() を 0 件にする・0 バイトにする・集計前に process.exit(0) するはいずれも node 自体は tests=1 / rc 0 を返すが N4 で rc 1（N4 を無効化した写しでは同じ 0 件ファイルが rc 0 の緑に倒れる）、失敗 1 件は N2・N3、skip 1 件と失敗する todo 1 件は N3、構文エラーは N2・N4、reporter を tap に変えた写しは集計行が読めず 3 本とも N3 で rc 1。対照（合成 3 本）と FORCE_COLOR=1 を渡した回は rc 0。ff-ad-checker の契約テストを消す・空にする・1 件失敗させた回も、それぞれ N1・N4・N2 と N3 で rc 1（2026-12-24 macOS 実測）。 ff-mac-toolkit のテストだけを欠いた写しは N1 で rc 1（2026-12-29 macOS 実測）。一覧の配布物のテスト（directory-listing）だけを欠いた写しも N1 で rc 1（2026-12-31 macOS 実測）。
#
# 背景: 3 本（ff-work-toolkit の配布物・ff-privacy-check の SSOT と公開同期の契約・
# ff-privacy-check / ff-work-toolkit のリリーススクリプト）は、以前は開発元のワークフロー
# （.github/workflows/weekly-run-all.yml）の独立 step でだけ動いていた。今は run-all の suite なので、
# 全件ゲート（公開同期の gate 段は毎回全件）と、同じワークフローの週 1 回の通しの両方で回る。
# ff-ad-checker（社内向け。公開同期の対象外）の契約テストは、Issue `#3329` で加えた。
# 公式の一覧へ出す配布物（ChatGPT / Codex 用の ZIP・一覧用アイコン・プラグイン直下の README）の契約テストは、
# Issue `#3462` で加えた。
#
# 検査（1 本ずつ別の node プロセスで、`node --test --test-reporter=spec` を開発元の root から起動する）:
#   N0. node が PATH に在る（全件ゲートの前提。無ければ赤。適用外として抜けない）
#   N1. 6 本がすべて通常ファイルとして在る（1 本でも欠ければ、どれも起動せずに赤）
#   N2. 各ファイルの終了コードが 0
#   N3. spec reporter の集計行 `ℹ tests N` / `ℹ pass N` / `ℹ fail N` が揃って読め、
#       tests が 1 以上・pass が tests と同数・fail / cancelled / skipped / todo が 0
#   N4. test() を 1 件も走らせなかったファイルではない。node はそのファイル自体を 1 件と数えて
#       tests=1・終了コード 0 で終えるので、終了コードと件数だけでは 0 件を見分けられない
#       （見分け方は file_as_test のコメント）
#
# 既知の限界: test() を走らせた後に途中で exit したファイルは、走った分だけの件数で緑になる
# （件数の下限は持たない。テストの増減のたびに本 suite を直す形を避けるため）。
#
# SSOT 専用 suite: 6 本とも公開同期の対象外なので、公開 checkout では N1 で赤になる。
# 公開側の週次（oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml）は
# EXCLUDED_SSOT_SUITES でこの suite を外す。
#
# 色の制御文字が集計行へ混ざらないように、node は FORCE_COLOR を外し NO_COLOR=1 で起動する。
# 所要は scripts/tests/ の 3 本で単独約 45 秒・他の検査と並走して約 85 秒（2026-11-09 macOS 実測）。テストは一時ディレクトリへ
# fixture を作り、作業ツリーを書き換えない（実行後の git status が空のままであることを確かめた）。
# bash 3.2 互換。パイプ入力の grep -q は使わない（集計行は awk で読む）。
#
# 依存の宣言。6 本の .mjs が読む・写す・起動するファイルは、この suite の字面に出ないので並べる（無いと、
# リリーススクリプトや配布物だけを変えた回に選ばれず、公開の直前の全件ゲートで初めて赤になる）。
# テストが読むファイルを増やしたら、ここへも足す（changed-select の照合は .mjs の中を見ない）。
# run-all-depends: /scripts/tests/
# run-all-depends: /plugins/ff-ad-checker/ /plugins/ff-mac-toolkit/ /plugins/book-toolkit/skills/copywriting/SKILL.md
# run-all-depends: /scripts/release-public-plugin.sh /scripts/release-privacy-check.sh /scripts/release-legal-checker.sh /scripts/release-work-toolkit.sh
# run-all-depends: /scripts/sync-dev-toolkit-to-public.sh /scripts/sync-privacy-check-to-public.sh /scripts/sync-legal-checker-to-public.sh /scripts/scan-unreachable-repo-refs.sh
# run-all-depends: /scripts/build-work-toolkit.mjs /.claude-plugin/marketplace.json
# run-all-depends: /plugins/ff-privacy-check/ /oss/ff-privacy-check/ /plugins/ff-legal-checker/ /oss/ff-legal-checker/ /plugins/ff-work-toolkit/
# run-all-depends: scripts/asdd/ mcp/dist/index.js .mcp.codex.json .claude-plugin/plugin.json LICENSE
# run-all-depends: /scripts/build-openai-plugin.mjs /scripts/openai-plugin.json README.md .claude-plugin/icon.png .mcp.json skills/ scripts/ docs-template/ hooks/
# run-all-depends: tests/lib/ tests/docs-gates/ tests/github-input-knowledge/README.md tests/adapter-sandbox-contract/README.md
# run-all-not-depends: /.github/workflows/weekly-run-all.yml 以前の置き場としての言及（この suite は読まない）
# run-all-not-depends: /oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml 公開側でこの suite を外す場所の案内（読まない）
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd -P)"
TEST_FILES="scripts/tests/work-toolkit.test.mjs scripts/tests/privacy-check-sync.test.mjs scripts/tests/public-plugin-release.test.mjs scripts/tests/directory-listing.test.mjs plugins/ff-ad-checker/tests/skill-contract.test.mjs plugins/ff-mac-toolkit/tests/mac-health.test.mjs"

PASS=0
FAIL=0
ok() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

echo "== scripts-node-tests: ${REPO_ROOT} の node テスト =="

# N0. node の有無
if ! command -v node >/dev/null 2>&1; then
  echo "✗ scripts-node-tests: node が PATH にありません（全件ゲートの前提。検査は 1 件も実行されていません）" >&2
  exit 1
fi
ok "N0: node が在る（$(command -v node) / $(node --version 2>/dev/null || echo 'version 不明')）"

# N1. 6 本の実在（1 本でも欠ければ起動しない — 欠けた 1 本を残りの緑で覆わない）
missing=""
for f in $TEST_FILES; do
  if [ ! -f "$REPO_ROOT/$f" ]; then
    missing="$missing $f"
  fi
done
if [ -n "$missing" ]; then
  echo "✗ scripts-node-tests: node テストが見つかりません:${missing}（改名・削除なら本 suite の TEST_FILES を同時に直す。検査は 1 件も実行されていません）" >&2
  exit 1
fi
ok "N1: 6 本が在る（${TEST_FILES}）"

# 集計行 `ℹ <key> <N>` の N を返す（無ければ空）。最後の出現を採る。
summary_value() { # $1=出力 $2=key
  printf '%s\n' "$1" | awk -v k="$2" '$1 == "ℹ" && $2 == k && $3 ~ /^[0-9]+$/ { v = $3 } END { print v }'
}
# test() を 1 件も走らせなかったファイル（空・test() の消失・集計前の exit）を、node は
# 「ファイル自体を 1 件」と数えて pass にする（tests=1 / 終了コード 0。2026-11-09 Node 26 で実測）。
# そのとき結果行の名前は起動時に渡したパスそのものになるので、その行の有無で見分ける。
file_as_test() { # $1=出力 $2=起動時に渡したパス → 1 / 0
  printf '%s\n' "$1" | awk -v p="$2" '
    index($0, "✔ " p " (") == 1 || index($0, "✖ " p " (") == 1 { hit = 1 }
    END { print hit + 0 }'
}

for f in $TEST_FILES; do
  echo "-- node --test --test-reporter=spec ${f}"
  rc=0
  out="$(cd "$REPO_ROOT" && env -u FORCE_COLOR NO_COLOR=1 node --test --test-reporter=spec "$f" 2>&1)" || rc=$?
  printf '%s\n' "$out" | sed 's/^/    /'

  if [ "$rc" -eq 0 ]; then
    ok "N2: ${f} の終了コードが 0"
  else
    bad "N2: ${f} の終了コードが ${rc}（失敗したテストは上の出力の ✖ 行）"
  fi

  tests="$(summary_value "$out" tests)"
  pass="$(summary_value "$out" pass)"
  fail="$(summary_value "$out" fail)"
  cancelled="$(summary_value "$out" cancelled)"
  skipped="$(summary_value "$out" skipped)"
  todo="$(summary_value "$out" todo)"
  if [ -z "$tests" ] || [ -z "$pass" ] || [ -z "$fail" ] || [ -z "$cancelled" ] || [ -z "$skipped" ] || [ -z "$todo" ]; then
    bad "N3: ${f} の集計行（ℹ tests / pass / fail / cancelled / skipped / todo）が揃って読めない（reporter の書式変更か途中終了。件数を確かめられない回を緑にしない）"
    continue
  fi
  if [ "$tests" -lt 1 ]; then
    bad "N3: ${f} で走ったテストが 0 件"
  elif [ "$(file_as_test "$out" "$f")" = 1 ]; then
    bad "N4: ${f} は test() を 1 件も走らせていない（node がファイル自体を 1 件と数えた結果行 \`${f} (…)\` がある。空ファイル・test() の消失・集計前の exit）"
  elif [ "$pass" -ne "$tests" ] || [ "$fail" -ne 0 ] || [ "$cancelled" -ne 0 ] || [ "$skipped" -ne 0 ] || [ "$todo" -ne 0 ]; then
    bad "N3: ${f} の集計が全件 pass ではない（tests=${tests} pass=${pass} fail=${fail} cancelled=${cancelled} skipped=${skipped} todo=${todo}）"
  else
    ok "N3: ${f} は ${tests} 件すべて pass（fail / cancelled / skipped / todo は 0）"
  fi
done

echo
echo "scripts-node-tests: pass=${PASS} fail=${FAIL}"
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
echo "✓ scripts-node-tests: node テスト 6 本がすべて通った"
