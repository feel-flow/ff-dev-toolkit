#!/usr/bin/env bash
# 空振り検出: 未追跡ファイルの除外（Issue `#3211`）で、run.sh が除外指定を無視する変異は開始時 DIRTY=no の検査で、汚れた木でしか記録器へ問い合わせない変異は clean な木の不正パターンが exit 2 にならず、いずれも rc 1（2026-12-08 macOS 実測）。
# 空振り検出: 記録器の probe から除外指定の unset を外す変異は、'**' を指定した回の probe が落ちて exit 2（2026-12-09 macOS 実測）。
# 空振り検出: 空・別のスキル、異なるホスト実体、別名マニフェスト、空・欠落した記録器、symlink の scripts に対し、pnpm が起動せず exit 2 になることを検査する。
# 空振り検出: 秘密情報の検査（Issue `#3432`）を呼ばない・終了コードを捨てる・PR 用の入口だけ呼ばない変異は、検出（1）と実行不能（2）の回に pnpm が起動して rc 1。検査の欠落・空は exit 2 になることを検査する。
set -euo pipefail

source_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
fixture="$(mktemp -d)"
trap 'status=$?; rm -rf -- "$fixture"; exit "$status"' EXIT
plugin="$fixture/active toolkit"
skill="$plugin/skills/verify-gate"
project="$fixture/consumer project"
mkdir -p "$skill/scripts" "$plugin/scripts/lib" "$plugin/.claude-plugin" "$project" "$fixture/bin"
mkdir -p "$fixture/decoy/repo"
cp "$source_root/skills/verify-gate/SKILL.md" "$skill/SKILL.md"
cp "$source_root/skills/verify-gate/scripts/run.sh" "$skill/scripts/run.sh"
cp "$source_root/scripts/record-gate-head.sh" "$plugin/scripts/record-gate-head.sh"
cp "$source_root/scripts/lib/abs-path.sh" "$plugin/scripts/lib/abs-path.sh"
cp "$source_root/.claude-plugin/plugin.json" "$plugin/.claude-plugin/plugin.json"
# 検査そのものは tests/secret-scan が測る。ここでは、ゲートの前に呼ぶことと終了コードの扱いだけを見る。
cat > "$plugin/scripts/secret-scan.sh" <<'STUB'
#!/usr/bin/env bash
echo "SECRET_SCAN_STUB args=$#"
exit "${FIXTURE_SCAN_STATUS:-0}"
STUB

cat > "$fixture/bin/pnpm" <<'STUB'
#!/usr/bin/env bash
set -eu
touch "$PNPM_CALLED"
printf '%s\n' "$(pwd -P)" "$FF_DEV_TOOLKIT_ROOT" "$FF_DEV_TOOLKIT_SKILL_FILE" "$@"
if [[ "${FIXTURE_REPLACE_RECORD:-0}" == 1 ]]; then
  cp -- "$FF_GATE_RECORD_FILE" "$FF_GATE_RECORD_FILE.replacement"
  mv -f -- "$FF_GATE_RECORD_FILE.replacement" "$FF_GATE_RECORD_FILE"
fi
exit "${FIXTURE_STATUS:-0}"
STUB
chmod +x "$fixture/bin/pnpm"
export PATH="$fixture/bin:$PATH"
export PNPM_CALLED="$fixture/pnpm-called"
export FF_GATE_RECORD_FILE="$fixture/gate-record"
export FF_DEV_TOOLKIT_SKILL_FILE="$skill/SKILL.md"
export FF_DEV_TOOLKIT_ROOT="$fixture/obsolete toolkit"
unset CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT
cd -- "$project"

physical_project="$(pwd -P)"
physical_plugin="$(cd -- "$plugin" && pwd -P)"
expected="$(printf '%s\n' "$physical_project" "$physical_plugin" "$skill/SKILL.md" verify:gate)"
actual="$(CDPATH="$fixture/decoy" bash "$skill/scripts/run.sh" 2> "$fixture/status")"
test "$actual" = "$expected"
grep -Fx "GATE_RECORD_PATH=$FF_GATE_RECORD_FILE" "$fixture/status"
grep -Fx 'GATE_RECORD_BEFORE=missing' "$fixture/status"
grep -Fx 'GATE_RECORD_START_DIRTY=unverified' "$fixture/status"
test ! -e "$FF_GATE_RECORD_FILE"
host_output="$(env -u FF_DEV_TOOLKIT_SKILL_FILE CLAUDE_PLUGIN_ROOT="$plugin" \
  bash "$skill/scripts/run.sh" 2> "$fixture/status")"
test "$host_output" = "$(printf '%s\n' "$physical_project" "$physical_plugin" "$physical_plugin/skills/verify-gate/SKILL.md" verify:gate)"
FF_GATE_RECORD_FILE='relative record' bash "$skill/scripts/run.sh" > "$fixture/output" 2> "$fixture/status"
grep -Fx "GATE_RECORD_PATH=$physical_project/relative record" "$fixture/status"
OSTYPE=msys FF_GATE_RECORD_FILE='C:/repo/gate-record' bash "$skill/scripts/run.sh" > "$fixture/output" 2> "$fixture/status"
grep -Fx 'GATE_RECORD_PATH=C:/repo/gate-record' "$fixture/status"

# 通常 PR だけ導入先の専用コマンドを選び、明示引数・通常の入口を維持する。
echo '{"scripts":{"verify:gate":"existing"}}' > package.json
test "$(bash "$skill/scripts/run.sh" --toolkit-pr 2>"$fixture/status")" = "$expected"
echo '{"scripts":{"verify:gate":"existing","verify:gate:pr":"focused"}}' > package.json
pr_expected="$(printf '%s\n' "$physical_project" "$physical_plugin" "$skill/SKILL.md" run verify:gate:pr)"
status=0
actual="$(FIXTURE_STATUS=37 bash "$skill/scripts/run.sh" --toolkit-pr 2>"$fixture/status")" || status=$?
test "$status" -eq 37
test "$actual" = "$pr_expected"
test "$(bash "$skill/scripts/run.sh" 2>"$fixture/status")" = "$expected"
rm -f "$PNPM_CALLED"
status=0
bash "$skill/scripts/run.sh" --suite diff --toolkit-pr 2>"$fixture/status" || status=$?
test "$status" -eq 2
test ! -e "$PNPM_CALLED"
# 秘密情報の検査は、どちらの入口でもゲートより先に走り、検出（1）と実行不能（2）はゲートを起動せずに止める。
grep -Fx 'SECRET_SCAN_STUB args=0' "$fixture/status" && exit 1
for scan_status in 1 2; do
  for entry in --toolkit-pr --suite; do
    rm -f "$PNPM_CALLED"
    status=0
    actual="$(FIXTURE_SCAN_STATUS="$scan_status" bash "$skill/scripts/run.sh" "$entry" 2>"$fixture/status")" || status=$?
    test "$status" -eq "$scan_status"
    test -z "$actual"
    test ! -e "$PNPM_CALLED"
    grep -Fx 'SECRET_SCAN_STUB args=0' "$fixture/status"
  done
done
echo '{"scripts":{"verify:gate:pr":""}}' > package.json
rm -f "$PNPM_CALLED"
status=0
bash "$skill/scripts/run.sh" --toolkit-pr 2>"$fixture/status" || status=$?
test "$status" -eq 2
test ! -e "$PNPM_CALLED"

expected="$(printf '%s\n' "$expected" --suite diff --suite format)"
printf '%s\n' 'STATUS=pass' > "$FF_GATE_RECORD_FILE"
record_stat() {
  LC_ALL=C TZ=UTC stat -c '%i %y %z' -- "$1" 2>/dev/null ||
    LC_ALL=C TZ=UTC stat -f '%i %.9Fm %.9Fc' -- "$1" 2>/dev/null
}
record_metadata="$(record_stat "$FF_GATE_RECORD_FILE")"
record_checksum="$(cksum < "$FF_GATE_RECORD_FILE")"
status=0
actual="$(CLAUDE_PLUGIN_ROOT="$plugin" GROK_PLUGIN_ROOT="$physical_plugin" FIXTURE_STATUS=37 \
  bash "$skill/scripts/run.sh" --suite diff --suite format 2> "$fixture/status")" || status=$?
test "$status" -eq 37
test "$actual" = "$expected"
grep -Fx "GATE_RECORD_BEFORE=$record_metadata | $record_checksum" "$fixture/status"
test "$(record_stat "$FF_GATE_RECORD_FILE")" = "$record_metadata"
test "$(cksum < "$FF_GATE_RECORD_FILE")" = "$record_checksum"

FIXTURE_REPLACE_RECORD=1 bash "$skill/scripts/run.sh" > "$fixture/output" 2> "$fixture/status"
grep -Fx "GATE_RECORD_BEFORE=$record_metadata | $record_checksum" "$fixture/status"
test "$(record_stat "$FF_GATE_RECORD_FILE")" != "$record_metadata"
test "$(cksum < "$FF_GATE_RECORD_FILE")" = "$record_checksum"

# 未追跡ファイルの除外指定（FF_GATE_RECORD_IGNORE_UNTRACKED。Issue `#3211`）: 開始時の汚れ判定も
# 記録器と同じ規則で外し、不正なパターンは clean な木でも pnpm を起動する前に止める。
git_project="$fixture/git project"
mkdir -p "$git_project/marks"
(
  cd -- "$git_project"
  git init -q --template= .
  git -c user.name=t -c user.email=t@example.invalid -c core.hooksPath=/dev/null -c commit.gpgSign=false \
    commit -q --allow-empty -m init
  : > marks/logo.png
  FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**' bash "$skill/scripts/run.sh" > "$fixture/output" 2> "$fixture/status"
  grep -Fx 'GATE_RECORD_START_DIRTY=no' "$fixture/status"
  grep -Fx 'GATE_RECORD_START_IGNORED_UNTRACKED=1' "$fixture/status"
  bash "$skill/scripts/run.sh" > "$fixture/output" 2> "$fixture/status"
  grep -Fx 'GATE_RECORD_START_DIRTY=yes' "$fixture/status"
  if grep -qF 'GATE_RECORD_START_IGNORED_UNTRACKED=' "$fixture/status"; then
    echo '除外を指定しない回に GATE_RECORD_START_IGNORED_UNTRACKED が出た' >&2
    exit 1
  fi
  : > other.txt
  FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**' bash "$skill/scripts/run.sh" > "$fixture/output" 2> "$fixture/status"
  grep -Fx 'GATE_RECORD_START_DIRTY=yes' "$fixture/status"
  # 記録器の probe（未追跡ファイル `untracked` で DIRTY=yes を確かめる）へ利用者の指定を漏らさない。
  # '**' は `untracked` にも一致するので、漏れると正しい記録器でも probe が落ちて exit 2 になる
  FF_GATE_RECORD_IGNORE_UNTRACKED='**' bash "$skill/scripts/run.sh" > "$fixture/output" 2> "$fixture/status"
  grep -Fx 'GATE_RECORD_START_DIRTY=no' "$fixture/status"
  grep -Fx 'GATE_RECORD_START_IGNORED_UNTRACKED=2' "$fixture/status"
  rm -f -- other.txt marks/logo.png
  rm -f -- "$PNPM_CALLED"
  status=0
  FF_GATE_RECORD_IGNORE_UNTRACKED='/marks/**' bash "$skill/scripts/run.sh" > "$fixture/output" 2>&1 || status=$?
  test "$status" -eq 2
  test ! -e "$PNPM_CALLED"
  grep -F 'FF_GATE_RECORD_IGNORE_UNTRACKED' "$fixture/output"
)

assert_stops() {
  local recorded_status=0
  rm -f -- "$PNPM_CALLED"
  bash "$skill/scripts/run.sh" > "$fixture/output" 2>&1 || recorded_status=$?
  test "$recorded_status" -eq 2
  test ! -e "$PNPM_CALLED"
  grep -F 'このskillを再呼び出してください' "$fixture/output"
}

touch "$fixture/other-SKILL.md"
FF_DEV_TOOLKIT_SKILL_FILE="$fixture/other-SKILL.md" assert_stops
: > "$skill/SKILL.md"
assert_stops
cp "$source_root/skills/verify-gate/SKILL.md" "$skill/SKILL.md"
printf '%s\n' 'exit 0' > "$plugin/scripts/lib/abs-path.sh"
assert_stops
cp "$source_root/scripts/lib/abs-path.sh" "$plugin/scripts/lib/abs-path.sh"
mv -- "$plugin/scripts/secret-scan.sh" "$fixture/secret-scan.sh"
assert_stops
: > "$plugin/scripts/secret-scan.sh"
assert_stops
mv -f -- "$fixture/secret-scan.sh" "$plugin/scripts/secret-scan.sh"
CLAUDE_PLUGIN_ROOT="$fixture/missing-toolkit" assert_stops
GROK_PLUGIN_ROOT="$fixture" assert_stops
mv -- "$plugin/scripts" "$fixture/other-scripts"
ln -s -- "$fixture/other-scripts" "$plugin/scripts"
assert_stops
rm -- "$plugin/scripts"
mv -- "$fixture/other-scripts" "$plugin/scripts"
sed 's/"name": "ff-dev-toolkit"/"name": "another-toolkit"/' \
  "$source_root/.claude-plugin/plugin.json" > "$plugin/.claude-plugin/plugin.json"
assert_stops
printf '{\n  "name": "ff-dev-toolkit",\n' > "$plugin/.claude-plugin/plugin.json"
assert_stops
{
  printf '\357\273\277'
  cat "$source_root/.claude-plugin/plugin.json"
} > "$plugin/.claude-plugin/plugin.json"
assert_stops
cp "$source_root/.claude-plugin/plugin.json" "$plugin/.claude-plugin/plugin.json"
cat > "$plugin/scripts/record-gate-head.sh" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == --print-path ]] || exit 2
printf '%s\n' "$FF_GATE_RECORD_FILE"
STUB
assert_stops
cat > "$plugin/scripts/record-gate-head.sh" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == --print-path ]]; then
  printf '%s\n' "$FF_GATE_RECORD_FILE"
fi
exit 0
STUB
assert_stops
sed '/printf .*RECORD_VERSION=/d' "$source_root/scripts/record-gate-head.sh" > "$plugin/scripts/record-gate-head.sh"
assert_stops
sed '/printf .*DIRTY=/d' "$source_root/scripts/record-gate-head.sh" > "$plugin/scripts/record-gate-head.sh"
assert_stops
sed 's/--porcelain --untracked-files=normal/--porcelain/g' "$source_root/scripts/record-gate-head.sh" > "$plugin/scripts/record-gate-head.sh"
assert_stops
sed '/^  git_dir="\$(git rev-parse/i\
  [[ "$PRINT_PATH" -eq 1 ]] || return 1
' "$source_root/scripts/record-gate-head.sh" > "$plugin/scripts/record-gate-head.sh"
assert_stops
test "$(cksum < "$FF_GATE_RECORD_FILE")" = "$record_checksum"
printf '%s\n' '# obsolete recorder' > "$plugin/scripts/record-gate-head.sh"
assert_stops
: > "$plugin/scripts/record-gate-head.sh"
assert_stops
rm -- "$plugin/scripts/record-gate-head.sh"
assert_stops
echo 'Project quality gate handoff checks passed.'
