#!/usr/bin/env bash
# 空振り検出: suite-pipe-grep.sh を欠いた隔離コピーで、読み込みの診断と rc=1 を確認（2026-11-29 macOS）。完了印と読み込み集合も照合し、走査器ごとの違反・未取得・空一覧は各 cases 内の対照で検査する。
# run-all-required: yes — リポジトリ横断の静的検査と集約 hook の実登録を検査する
# run-all-depends: tests/run-all.sh tests/lib/ tests/*/verify.sh
# run-all-indirect: /**.sh /**.bash /**SKILL.md docs-template/**.md
# run-all-indirect: tests/ hooks/ scripts/lib/
# run-all-indirect: /scripts/* /plugins/*/scripts/* /.claude/hooks/*
# run-all-indirect: /plugins/*/.claude-plugin/plugin.json /oss/ff-dev-toolkit/
# run-all-not-depends: /docs/04-quality/TESTING.md タグの正本への説明であり文書は読まない

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
TESTS_DIR="${SCRIPT_DIR%/*}"
RUN_WORK="$(mktemp -d "${TMPDIR:-/tmp}/ff-repository-test-contracts.XXXXXX")"
FF_REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf -- "$RUN_WORK"
  if [ "$rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo '✗ repository-test-contracts: 最後まで到達しませんでした' >&2
    exit 1
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

PASS=0
FAIL=0
ok() { printf '  ✓ %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  ✗ %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }

# shellcheck source=../lib/suite-cases.sh
. "$TESTS_DIR/lib/suite-cases.sh"
suite_cases_source "$SCRIPT_DIR/cases" suite-pipe-grep.sh
suite_cases_source "$SCRIPT_DIR/cases" reintroduction-guards.sh
suite_cases_source "$SCRIPT_DIR/cases" mktemp-template.sh
suite_cases_source "$SCRIPT_DIR/cases" node-reporter.sh
suite_cases_source "$SCRIPT_DIR/cases" pipefail-grep.sh
suite_cases_assert_all_sourced "$SCRIPT_DIR/cases"

bash "$SCRIPT_DIR/bash-hook-batch.sh"
if [ "$FAIL" -gt 0 ] || [ "$PASS" -eq 0 ]; then
  printf '✗ repository-test-contracts: %s passed, %s failed\n' "$PASS" "$FAIL" >&2
  exit 1
fi
printf '✓ repository-test-contracts: %s checks passed\n' "$PASS"
FF_REACHED_END=1
