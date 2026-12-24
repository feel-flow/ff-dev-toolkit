#!/usr/bin/env bash
# run-all-required: yes — AC 自動投入・説明文との併用・再開入力固定の回帰を消さない。
# 空振り検出: case 不在/空・構成ファイル空・取得配線なし・節集合空・file照合0件・resume再取得・本文argv化・共通helper不在/空の10変異が各rc1（2026-10-24 macOS実測）、無変異84件pass（2026-11-07 macOS実測）。完了marker不在も赤。拡張後の Issue 背景/スコープ外抽出（supp_names 空化）、PR 本文 untrusted 封入（PR 出力分岐無効化）、行頭三連バッククォート除外除去、字下げコード内 ff-effort 保護除去、空親見出し保持除去、writing.md 見出し（再現手順等）除去の独立変異はいずれも rc=1（基準 114 件緑、SURVIVED 0。2026-11-21 macOS 実測）。説明文との併用の 15 変異（説明文つきの取得なし・空の説明文でも取得・見出しなし・説明文の欠落・取得 0 件での見出し付与・説明文を変えた再開での再利用・入力記録から取得分のハッシュ除去・再実行案内の取得指定欠落と本文混入・証跡の境界への Issue 混入・固定文の出どころ説明の除去・見出しが効く条件の除去・値の無い説明文の飲み込み・オプションに似た説明文の誤読・スナップショットへの説明文混入）もいずれも rc=1（基準 151 件緑、SURVIVED 0。2026-12-16 macOS 実測）。Issue の一覧ファイルの受け渡しは、直す前の本体（絶対パスを書き、そのまま開く）と、仕掛けが一覧に当たらない変異を、引数だけを付け替える python3（中身のパスは開けない。Windows の Git Bash と同じ条件）の case が rc=1 にする。片側だけの変異（一覧へ絶対パスを書く・読む側だけ中身のパスをそのまま開く）は、先に走る全レーンの case が rc=1 にする（基準 154 件緑。2026-12-24 WSL の Ubuntu 24.04 実測）。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/multi-review.sh scripts/multi-agent.sh scripts/lib/multi-agent-*.sh
# run-all-depends: scripts/adapters/ scripts/agent-config.yaml scripts/perspectives/ .claude-plugin/
# run-all-depends: scripts/check-closing-keywords.sh scripts/lib/github-input*.sh scripts/lib/merge-message*.sh
# run-all-depends: tests/lib/git-fixture.sh tests/lib/adapter-env-isolation.sh tests/lib/multi-agent-sources.sh
# run-all-depends: tests/lib/review-round-counter*.sh tests/lib/github-mcp-fixture*.sh
# run-all-depends: scripts/lib/knowledge-read-acl.ps1
# run-all-not-depends: skills/create-issue/references/writing.md 説明の言及（見出しの出典。suite は開かない）
# run-all-not-depends: tests/github-input/fixtures/index.json 一時ディレクトリに作る入力のファイル名（別 suite の fixture は読まない）
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
source "$SCRIPT_DIR/../lib/git-fixture.sh"
source "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
source "$SCRIPT_DIR/../lib/multi-agent-sources.sh"
ma_sources_load "$PLUGIN_ROOT/scripts"
build_isolate_env "MULTI_AGENT_REVIEW_MAIN MULTI_AGENT_REVIEW_SUB" \
  "${MA_SOURCES[@]}" "$PLUGIN_ROOT"/scripts/adapters/*.sh
TMP="$(mktemp -d)"
FF_REACHED_END=0
cleanup() {
  rc=$?
  rm -rf "$TMP" || rc=1
  if [[ "$rc" -eq 0 && "$FF_REACHED_END" -ne 1 ]]; then
    echo 'ERROR: review-ac-context: suite ended before completion' >&2
    rc=1
  fi
  exit "$rc"
}
trap cleanup EXIT
ff_git_fixture_init "$TMP/repo" review-ac review-ac@example.invalid
run_isolated python3 -I -B "$SCRIPT_DIR/cases.py" "$PLUGIN_ROOT" "$TMP" > "$TMP/results.log" 2>&1 || {
  cat "$TMP/results.log"; exit 1
}
cat "$TMP/results.log"
grep -Eq '^review-ac-context: [1-9][0-9]* passed$' "$TMP/results.log" || {
  echo 'ERROR: review-ac-context: case collection did not reach its completion marker' >&2; exit 1
}
FF_REACHED_END=1
