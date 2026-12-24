#!/usr/bin/env bash
# 全件ゲート走行中の作業ツリー編集・書き込みガード（hooks/guard-gate-in-flight.sh）の契約検証。
# 実装・マーカー書込・共有判定 lib・Bash/Edit 系書き込み走査・抜け道・fail-closed・public-layout 連動を固定する。
#
# 空振り検出: mutation-harness で 5 件すべて detected・SURVIVED 0・未変異対照 88 件 pass（edit-live-bypass=13 fail / bash-git-write-bypass=4 fail / dead-pid-no-reclaim=rc1 / symlink-deleted=2 fail / missing-lib-fail-open=1 fail）。
# 空振り検出: G8（別 detach worktree での baseline 実行中は元ツリーを凍結しない）は mutation-harness で 2 変異すべて detected（g8-edit-common-dir-leak=17 fail / g8-bash-collapse-protect-trees=13 fail、SURVIVED 0、対照 98 件 pass、2026-11-21 実測）。
# 空振り検出: G9（worktree 22 本環境での高速判定・プロセス抑止・symlink 非スキップ・サブディレクトリ symlink フォールバック、Issue `#2918` / `#2954`）は隔離コピーでの 3 変異すべて検出（g9-symlink-skip-leak=1 fail / g9-no-dotgit-cache=1 fail / g9-no-symlink-fallback=1 fail、対照 112 件 pass、2026-11-22 macOS 実測）。
# 空振り検出: G10（別 worktree 稼働中の非交差早期通過・別 worktree 直接書込/ファイル symlink/スクリプト本文抑止・ACK 高速経路・git check-ignore キャッシュ、Issue `#3040`）は隔離コピーでの 6 変異すべて検出・SURVIVED 0（g10-no-early-exit=rc124 timeout + 2 fail / g10-direct-write-bypass=5 fail / g10-no-symlink-follow=4 fail / g10-no-script-body-check=1 fail / g10-no-ack-fastpath=1 fail / g10-no-check-ignore-cache=1 fail、対照 138 件 pass、2026-11-29 macOS / Bash 3.2 実測）。
# 空振り検出: G11（長いコマンド。Issue `#3315`）は、記号を空白へ替える 12 連続の置換へ戻すと CPU 時間の上限（6 秒）に当たって赤、区切りを空白だけにすると既存の G2 などが赤、長い本文を空にすると「入力が長い」の検査が赤（2026-12-24 macOS 実測）。引用符と \ を消す 3 連続の置換だけを戻した写しは、この入力では上限に届かず緑のままになる。
#
# run-all-required: no — jq / git 不在での skip を許容する

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$ROOT/hooks/guard-gate-in-flight.sh"
RUN_ALL="$ROOT/tests/run-all.sh"
PUBLIC_LAYOUT="$ROOT/tests/public-layout/verify.sh"

# shellcheck source=../lib/adapter-env-isolation.sh
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
isolate_hook_env "FF_DEV_TOOLKIT_SKIP FF_GATE_IN_FLIGHT_ACK FF_REVIEW_LOCK_ACK" "$TARGET"
unset FF_GATE_IN_FLIGHT_ACK FF_REVIEW_LOCK_ACK

if ! command -v jq >/dev/null 2>&1; then
  echo "○ skip: jq が無いためスキップ（検査は 1 件も実行していません）"
  exit 0
fi
if ! command -v git >/dev/null 2>&1; then
  echo "○ skip: git が無いためスキップ（検査は 1 件も実行していません）"
  exit 0
fi

[ -s "$TARGET" ] || { echo "✗ hook missing: $TARGET" >&2; exit 1; }
[ -s "$ROOT/tests/lib/gate-in-flight.sh" ] || { echo "✗ gate-in-flight lib missing" >&2; exit 1; }
[ -s "$ROOT/tests/lib/review-write-scan.sh" ] || { echo "✗ review-write-scan lib missing" >&2; exit 1; }

# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
# shellcheck source=../lib/gate-in-flight.sh
. "$SCRIPT_DIR/../lib/gate-in-flight.sh"

WORK_RAW="$(mktemp -d "${TMPDIR:-/tmp}/ff-gate-guard.XXXXXX")"
WORK="$(cd -P "$WORK_RAW" && pwd -P)"
PL_CACHE=""
SL_PIDS=""
REACHED_END=0
PASS=0
FAIL=0

cleanup() {
  local rc=$? pid=""
  for pid in $SL_PIDS; do
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
  [ -n "$PL_CACHE" ] && rm -rf -- "$PL_CACHE" 2>/dev/null || true
  rm -rf -- "$WORK" 2>/dev/null || true
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ guard-gate-in-flight: 最後まで到達しませんでした（途中で中断）" >&2
    rc=1
  fi
  exit "$rc"
}
trap cleanup EXIT

ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

R1="$WORK/r1"
ff_git_fixture_init "$R1" "gate-guard" "gate-guard@example.invalid"
git -C "$R1" symbolic-ref HEAD refs/heads/main
printf '#!/usr/bin/env bash\necho hello\n' > "$R1/tracked.sh"
printf 'ignored.log\n' > "$R1/.gitignore"
git -C "$R1" add tracked.sh .gitignore
git -C "$R1" commit -qm "init"
mkdir -p "$R1/.review-results" "$R1/sub"
R1_GD="$(git -C "$R1" rev-parse --absolute-git-dir)"
R1_MDIR="$(ff_gate_marker_dir "$R1_GD")"

R1_LINK="$WORK/r1-link"
ln -s "$R1" "$R1_LINK"

R1_WT="$WORK/r1-wt"
git -C "$R1" worktree add -q -b wt-branch "$R1_WT"
printf 'wt\n' > "$R1_WT/wt.txt"
git -C "$R1_WT" add wt.txt
git -C "$R1_WT" commit -qm "wt init"

R2="$WORK/r2"
ff_git_fixture_init "$R2" "gate-guard" "gate-guard@example.invalid"
git -C "$R2" symbolic-ref HEAD refs/heads/main
printf 'other\n' > "$R2/other.txt"
git -C "$R2" add other.txt
git -C "$R2" commit -qm "r2 init"

OUTSIDE="$WORK/outside"
mkdir -p "$OUTSIDE"

mk_edit_json() { # <tool> <cwd> <path>
  if [ "$1" = "NotebookEdit" ]; then
    jq -nc --arg t "$1" --arg d "$2" --arg p "$3" \
      '{hook_event_name:"PreToolUse",tool_name:$t,cwd:$d,tool_input:{notebook_path:$p,new_source:"x"}}'
  elif [ "$1" = "Write" ]; then
    jq -nc --arg t "$1" --arg d "$2" --arg p "$3" \
      '{hook_event_name:"PreToolUse",tool_name:$t,cwd:$d,tool_input:{file_path:$p,content:"x"}}'
  else
    jq -nc --arg t "$1" --arg d "$2" --arg p "$3" \
      '{hook_event_name:"PreToolUse",tool_name:$t,cwd:$d,tool_input:{file_path:$p,old_string:"a",new_string:"b"}}'
  fi
}

mk_bash_json() { # <cwd> <command>
  jq -nc --arg d "$1" --arg c "$2" \
    '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:$c}}'
}

run_hook() { # <json> [<hook>]
  local json="$1" hk="${2:-$TARGET}"
  OUT="$(printf '%s' "$json" | bash "$hk")"
  RC=$?
}

expect_allow() { # <label> <json> [<hook>]
  run_hook "$2" "${3:-$TARGET}"
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
    ok "$1"
  else
    bad "$1 — 通過期待だが rc=${RC} out=${OUT}"
  fi
}

expect_deny() { # <label> <json> <expect_ack:0|1> [<hook>]
  local dec="" reason="" next_line=""
  run_hook "$2" "${4:-$TARGET}"
  dec="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // ""' 2>/dev/null || true)"
  reason="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // ""' 2>/dev/null || true)"
  next_line="$(printf '%s\n' "$reason" | tail -n 1)"
  if [ "$RC" -ne 0 ] || [ "$dec" != "deny" ]; then
    bad "$1 — deny 期待だが rc=${RC} decision=${dec} out=${OUT}"
    return 0
  fi
  case "$reason" in
    *'止めた層: ガード'*'止めた規則: gate-in-flight（tests/lib/gate-in-flight.sh）'*) : ;;
    *)
      bad "$1 — 停止文 3 行または規則名が不正: [$reason]"
      return 0
      ;;
  esac
  if [ "$3" -eq 1 ]; then
    case "$next_line" in
      *FF_GATE_IN_FLIGHT_ACK=1*) ok "$1" ;;
      *) bad "$1 — Bash の次の一手に FF_GATE_IN_FLIGHT_ACK=1 が無い: [$next_line]" ;;
    esac
  else
    case "$next_line" in
      *FF_GATE_IN_FLIGHT_ACK=1*) bad "$1 — Edit 系の次の一手に FF_GATE_IN_FLIGHT_ACK=1 を混ぜている: [$next_line]" ;;
      *) ok "$1" ;;
    esac
  fi
}

echo "== G1: マーカー不在時はすべて通過 =="
expect_allow "G1: Edit は通る" "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")"
expect_allow "G1: Write は通る" "$(mk_edit_json Write "$R1" "$R1/new.sh")"
expect_allow "G1: MultiEdit は通る" "$(mk_edit_json MultiEdit "$R1" "$R1/tracked.sh")"
expect_allow "G1: NotebookEdit は通る" "$(mk_edit_json NotebookEdit "$R1" "$R1/nb.ipynb")"
expect_allow "G1: Bash (redirect) は通る" "$(mk_bash_json "$R1" "echo x > \"$R1/tracked.sh\"")"
expect_allow "G1: Bash (git commit) は通る" "$(mk_bash_json "$R1" "git commit -m x")"

echo "== G2: 生存マーカー（ff_gate_marker_write）中は R1 内書き込みを deny =="
MARKER_FILE="$(ff_gate_marker_write "$R1_GD" "tests/run-all.sh" "$R1")"
[ -f "$MARKER_FILE" ] && [ -f "${MARKER_FILE}.meta" ] || { bad "G2: marker 作成失敗"; exit 1; }

expect_deny "G2: Edit（絶対パス）を deny" "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")" 0
expect_deny "G2: Edit（相対パス）を deny" "$(mk_edit_json Edit "$R1" "tracked.sh")" 0
expect_deny "G2: Edit（symlink 親ディレクトリ経由）を deny" "$(mk_edit_json Edit "$R1" "$R1_LINK/tracked.sh")" 0
expect_deny "G2: Edit（sub/.. 経由）を deny" "$(mk_edit_json Edit "$R1" "$R1/sub/../tracked.sh")" 0
expect_deny "G2: Write（新規ファイル）を deny" "$(mk_edit_json Write "$R1" "$R1/new.sh")" 0
expect_deny "G2: MultiEdit を deny" "$(mk_edit_json MultiEdit "$R1" "$R1/tracked.sh")" 0
expect_deny "G2: NotebookEdit を deny" "$(mk_edit_json NotebookEdit "$R1" "$R1/nb.ipynb")" 0

for bash_case in \
  "redirect|echo x > tracked.sh" \
  "tee|printf x | tee tracked.sh" \
  "sed-i|sed -i.bak 's/hello/bye/' tracked.sh" \
  "cp|cp /dev/null new.txt" \
  "mv|mv tracked.sh moved.sh" \
  "rm|rm tracked.sh" \
  "python-write|python3 -c 'open(\"py.out\",\"w\").write(\"x\")'" \
  "git-add|git add tracked.sh" \
  "git-commit|git commit -m x" \
  "git-checkout|git checkout -- tracked.sh" \
  "git-switch|git switch -c feat" \
  "git-reset|git reset --hard" \
  "git-stash|git stash" \
  "git-clean|git clean -fd" \
  "git-clean-nodryrun|git clean -n --no-dry-run" \
  "git-cherry-pick|git cherry-pick HEAD" \
  "git-rebase|git rebase main" \
  "git-merge|git merge main"; do
  name="${bash_case%%|*}"
  cmd="${bash_case#*|}"
  expect_deny "G2: Bash (${name}) を deny" "$(mk_bash_json "$R1" "$cmd")" 1
done

expect_deny "G2: ツリー外 cwd から cd で R1 へ書き込む形を deny" \
  "$(mk_bash_json "$OUTSIDE" "cd \"$R1\" && echo x > tracked.sh")" 1
expect_deny "G2: ツリー外 cwd から引用セミコロン付き cd で R1 git commit を deny" \
  "$(mk_bash_json "$OUTSIDE" "cd \"$R1\"; git commit -m q")" 1
expect_deny "G2: ツリー外 cwd から ../r1 相対移動で R1 git commit を deny" \
  "$(mk_bash_json "$OUTSIDE" "cd ../r1 && git commit -m q")" 1
expect_deny "G2: 親 work dir から r1/tracked.sh 相対書き込みを deny" \
  "$(mk_bash_json "$WORK" "printf '%s\\n' changed > r1/tracked.sh")" 1
expect_deny "G2: 親 work dir から相対ディレクトリ git -C r1 add を deny" \
  "$(mk_bash_json "$WORK" "git -C r1 add tracked.sh")" 1
expect_deny "G2: 未作成2階層サブディレクトリ配下への新規書き込みを deny" \
  "$(mk_bash_json "$OUTSIDE" "mkdir -p \"$R1/newdir/sub\" && echo x > \"$R1/newdir/sub/f.txt\"")" 1
expect_deny "G2: ツリー外 cwd から python3 open(\"R1/...\") を deny" \
  "$(mk_bash_json "$OUTSIDE" "python3 -c 'open(\"$R1/tracked.sh\",\"w\").write(\"x\")'")" 1
expect_deny "G2: ツリー外 cwd から git -C R1 commit を deny" \
  "$(mk_bash_json "$OUTSIDE" "git -C \"$R1\" commit -m x")" 1
ln -s "$R1/tracked.sh" "$R1/.review-results/escape.sh"
expect_deny "G2: .review-results 配下から tracked.sh への symlink Write を deny" \
  "$(mk_edit_json Write "$R1" "$R1/.review-results/escape.sh")" 0
rm -f "$R1/.review-results/escape.sh"
ln -s "$R1/tracked.sh" "$OUTSIDE/escape.sh"
expect_deny "G2: ツリー外から tracked.sh への symlink Write を deny" \
  "$(mk_edit_json Write "$OUTSIDE" "$OUTSIDE/escape.sh")" 0
rm -f "$OUTSIDE/escape.sh"

ff_gate_marker_remove "$MARKER_FILE"
sleep 300 &
LIVE_PID=$!
SL_PIDS="$SL_PIDS $LIVE_PID"
LIVE_START="$(ff_gate_ps_lstart "$LIVE_PID" || true)"
[ -n "$LIVE_START" ] || { bad "G2: sleep の lstart を取得できない"; exit 1; }
LIVE_MARKER="$R1_MDIR/$LIVE_PID"
printf '%s\n' "$LIVE_START" > "$LIVE_MARKER"
printf 'label=tests/run-all.sh\ntree=%s\n' "$R1" > "${LIVE_MARKER}.meta"
expect_deny "G2: 独立別 PID マーカーで Edit を deny" "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")" 0
expect_deny "G2: 独立別 PID マーカーで Bash を deny" "$(mk_bash_json "$R1" "git commit -m x")" 1

echo "== G3: 読み取り専用・除外パス・別 worktree・別リポジトリは通過 =="
for ro_cmd in \
  "git status" \
  "git diff" \
  "git log -1" \
  "git clean -nd" \
  "git clean --no-dry-run -nd" \
  "ls -la" \
  "cat tracked.sh" \
  "grep hello tracked.sh" \
  "bash -n tracked.sh"; do
  expect_allow "G3: 読み取り専用 Bash (${ro_cmd}) は通る" "$(mk_bash_json "$R1" "$ro_cmd")"
done

expect_allow "G3: ツリー外 Edit は通る" "$(mk_edit_json Edit "$R1" "$OUTSIDE/note.txt")"
expect_allow "G3: ツリー外 Bash write は通る" "$(mk_bash_json "$R1" "echo x > \"$OUTSIDE/note.txt\"")"
expect_allow "G3: .review-results/ Edit は通る" "$(mk_edit_json Edit "$R1" "$R1/.review-results/out.md")"
expect_allow "G3: .review-results/ Write は通る" "$(mk_edit_json Write "$R1" "$R1/.review-results/out.md")"
expect_allow "G3: .review-results/ Bash write は通る" "$(mk_bash_json "$R1" "echo x > \"$R1/.review-results/out.md\"")"
expect_allow "G3: gitignore 済み Edit は通る" "$(mk_edit_json Edit "$R1" "$R1/ignored.log")"
expect_allow "G3: gitignore 済み Bash write は通る" "$(mk_bash_json "$R1" "echo x > \"$R1/ignored.log\"")"
expect_allow "G3: マーカーの無い linked worktree Edit は通る" "$(mk_edit_json Edit "$R1_WT" "$R1_WT/wt.txt")"
expect_allow "G3: マーカーの無い linked worktree Bash write は通る" "$(mk_bash_json "$R1_WT" "echo x > \"$R1_WT/wt.txt\"")"
expect_allow "G3: マーカーの無い linked worktree git commit は通る" "$(mk_bash_json "$R1_WT" "git commit -m wt")"
expect_allow "G3: 別リポジトリ Edit は通る" "$(mk_edit_json Edit "$R2" "$R2/other.txt")"
expect_allow "G3: 別リポジトリ Bash git commit は通る" "$(mk_bash_json "$R2" "git commit -m other")"

echo "== G4: ACK 抜け道と SKIP 無効化 =="
expect_allow "G4: Bash 区間先頭の FF_GATE_IN_FLIGHT_ACK=1 は通る" \
  "$(mk_bash_json "$R1" "FF_GATE_IN_FLIGHT_ACK=1 git commit -m ack")"
expect_allow "G4: Bash リダイレクト先頭の FF_GATE_IN_FLIGHT_ACK=1 は通る" \
  "$(mk_bash_json "$R1" "FF_GATE_IN_FLIGHT_ACK=1 echo x > tracked.sh")"
if OUT="$(FF_GATE_IN_FLIGHT_ACK=1 bash "$TARGET" < <(mk_bash_json "$R1" "git commit -m env_ack"))" \
  && [ "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // ""')" = "deny" ]; then
  ok "G4: Bash プロセス環境の FF_GATE_IN_FLIGHT_ACK=1 では通過させない"
else
  bad "G4: Bash がプロセス環境の ACK で通過した: out=[$OUT]"
fi
expect_deny "G4: Bash 第 2 区間に ACK が無ければ deny" \
  "$(mk_bash_json "$R1" "FF_GATE_IN_FLIGHT_ACK=1 echo x > ignored.log; git commit -m x")" 1
expect_deny "G4: ACK 付き git 区間の後ろに未 ACK ファイル書き込みがあれば deny" \
  "$(mk_bash_json "$R1" "FF_GATE_IN_FLIGHT_ACK=1 git add tracked.sh && printf '%s\\n' changed > tracked.sh")" 1
expect_deny "G4: ACK 付き git 区間の後ろに未 ACK git 書き込みがあれば deny" \
  "$(mk_bash_json "$R1" "FF_GATE_IN_FLIGHT_ACK=1 git add tracked.sh && git reset --hard")" 1
if [ -z "$(FF_GATE_IN_FLIGHT_ACK=1 bash "$TARGET" < <(mk_edit_json Edit "$R1" "$R1/tracked.sh"))" ]; then
  ok "G4: Edit は hook プロセス環境の FF_GATE_IN_FLIGHT_ACK=1 で通る"
else
  bad "G4: Edit がプロセス環境 ACK で通らなかった"
fi
if [ -z "$(FF_DEV_TOOLKIT_SKIP=gate-in-flight bash "$TARGET" < <(mk_edit_json Edit "$R1" "$R1/tracked.sh"))" ] \
  && [ -z "$(FF_DEV_TOOLKIT_SKIP=gate-in-flight bash "$TARGET" < <(mk_bash_json "$R1" "git commit -m skip"))" ]; then
  ok "G4: FF_DEV_TOOLKIT_SKIP=gate-in-flight は Edit/Bash とも通す"
else
  bad "G4: SKIP で通らない"
fi

kill "$LIVE_PID" 2>/dev/null || true
wait "$LIVE_PID" 2>/dev/null || true
ff_gate_marker_remove "$LIVE_MARKER"

echo "== G5: 死んだ PID / 再利用 PID の自動回収と共有生存判定の契約 =="
printf 'Thu Jan  1 00:00:00 1970\n' > "$R1_MDIR/999999"
printf 'label=dead\ntree=%s\n' "$R1" > "$R1_MDIR/999999.meta"
expect_allow "G5: 死んだ PID マーカーでは Edit を通す" "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")"
if [ ! -e "$R1_MDIR/999999" ] && [ ! -e "$R1_MDIR/999999.meta" ]; then
  ok "G5: 死んだ PID マーカーと .meta を自動削除した"
else
  bad "G5: 死んだ PID マーカーが残っている"
fi

printf 'Thu Jan  1 00:00:00 1970\n' > "$R1_MDIR/$$"
printf 'label=reused\ntree=%s\n' "$R1" > "$R1_MDIR/$$.meta"
expect_allow "G5: 開始時刻不一致（PID 再利用）では Bash を通す" "$(mk_bash_json "$R1" "git commit -m reused")"
if [ ! -e "$R1_MDIR/$$" ] && [ ! -e "$R1_MDIR/$$.meta" ]; then
  ok "G5: 再利用 PID マーカーと .meta を自動削除した"
else
  bad "G5: 再利用 PID マーカーが残っている"
fi

ln -s /nonexistent "$R1_MDIR/$$"
expect_deny "G5: symlink マーカーは判定不能として安全側に deny" "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")" 0
if [ -L "$R1_MDIR/$$" ]; then
  ok "G5: symlink マーカーを勝手に削除しない"
else
  bad "G5: symlink マーカーが消された"
fi
rm -f "$R1_MDIR/$$"

_g5_saved_mdir="$WORK/g5-real-mdir"
mv "$R1_MDIR" "$_g5_saved_mdir"
ln -s /nonexistent "$R1_MDIR"
expect_deny "G5: symlink 化した run-all-in-flight dir では Edit を fail-closed で deny" "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")" 0
expect_deny "G5: symlink 化した run-all-in-flight dir では Bash 書込を fail-closed で deny" "$(mk_bash_json "$R1" "git commit -m unsafe")" 1
if [ -L "$R1_MDIR" ]; then
  ok "G5: symlink 化した run-all-in-flight dir を削除しない"
else
  bad "G5: symlink 化した run-all-in-flight dir が消された"
fi
rm -f "$R1_MDIR"
mv "$_g5_saved_mdir" "$R1_MDIR"

if grep -qF 'ff_gate_marker_status' "$TARGET" \
  && grep -qF 'tests/lib/gate-in-flight.sh' "$TARGET" \
  && grep -qF 'lib/gate-in-flight.sh' "$RUN_ALL" \
  && grep -qF 'ff_gate_scan_repo_worktree_markers' "$RUN_ALL"; then
  ok "G5: run-all.sh と guard-gate-in-flight.sh が同じ gate-in-flight.sh を共用"
else
  bad "G5: gate-in-flight.sh の共用が欠けている"
fi

echo "== G6: 判定・走査ライブラリ欠損時の fail-closed =="
REPL="$WORK/repl"
mkdir -p "$REPL/hooks" "$REPL/scripts/lib" "$REPL/tests/lib"
cp "$ROOT/hooks/"*.sh "$REPL/hooks/" 2>/dev/null || true
cp "$ROOT/scripts/lib/"*.sh "$ROOT/scripts/lib/"*.tsv "$REPL/scripts/lib/" 2>/dev/null || true
cp "$ROOT/tests/lib/"*.sh "$REPL/tests/lib/" 2>/dev/null || true
rm -f "$REPL/tests/lib/gate-in-flight.sh"
run_hook "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")" "$REPL/hooks/guard-gate-in-flight.sh"
reason_g6="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // ""' 2>/dev/null || true)"
if [ "$RC" -eq 0 ] \
  && printf '%s' "$OUT" | jq -re '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null 2>&1 \
  && case "$reason_g6" in *gate-judge-unavailable*) true ;; *) false ;; esac; then
  ok "G6: gate-in-flight.sh 欠損時は git 管理下の Edit を gate-judge-unavailable で deny"
else
  bad "G6: gate-in-flight.sh 欠損時の Edit fail-closed 失敗: [$OUT]"
fi
expect_allow "G6: gate-in-flight.sh 欠損でも git 管理外 Edit は通す" \
  "$(mk_edit_json Edit "$OUTSIDE" "$OUTSIDE/note.txt")" "$REPL/hooks/guard-gate-in-flight.sh"

cp "$ROOT/tests/lib/gate-in-flight.sh" "$REPL/tests/lib/gate-in-flight.sh"
rm -f "$REPL/tests/lib/review-write-scan.sh"
MK2="$(ff_gate_marker_write "$R1_GD" "tests/run-all.sh" "$R1")"
run_hook "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")" "$REPL/hooks/guard-gate-in-flight.sh"
dec2="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // ""' 2>/dev/null || true)"
[ "$dec2" = "deny" ] && ok "G6: review-write-scan.sh 欠損 + 生存マーカーで Edit deny" \
  || bad "G6: review-write-scan.sh 欠損 + 生存マーカーで通ってしまった: [$OUT]"
run_hook "$(mk_bash_json "$R1" "git status")" "$REPL/hooks/guard-gate-in-flight.sh"
dec3="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // ""' 2>/dev/null || true)"
[ "$dec3" = "deny" ] && ok "G6: review-write-scan.sh 欠損 + 生存マーカーで Bash deny（fail-closed）" \
  || bad "G6: review-write-scan.sh 欠損 + 生存マーカーで Bash が通った: [$OUT]"
ff_gate_marker_remove "$MK2"

echo "== G7: public-layout/verify.sh の SSOT マーカーと rc=2 伝播 =="
_pl_base_parent="${XDG_CACHE_HOME:-${HOME:-}/.cache}"
_pl_skip=0
case "${_pl_base_parent}/" in
  / | "${TMPDIR:-/none}"* | /tmp/* | /private/tmp/*) _pl_skip=1 ;;
esac
if [ ! -f "$PUBLIC_LAYOUT" ]; then
  bad "G7: public-layout/verify.sh が存在しません: $PUBLIC_LAYOUT"
elif command -v yq >/dev/null 2>&1 && [ -n "${HOME:-}" ] && [ "$_pl_skip" -eq 0 ]; then
  mkdir -p "$_pl_base_parent"
  _pl_mk_rc=0
  _pl_mk_out="$(mktemp -d "${_pl_base_parent}/ff-gate-pl-test.XXXXXX" 2>&1)" || _pl_mk_rc=$?
  if [ "$_pl_mk_rc" -eq 0 ] && [ -n "$_pl_mk_out" ] && [ -d "$_pl_mk_out" ]; then
    PL_CACHE="$_pl_mk_out"
    PL_REPO="$WORK/pl-repo"
    mkdir -p "$PL_REPO/plugins/ff-dev-toolkit/tests/public-layout" \
      "$PL_REPO/plugins/ff-dev-toolkit/tests/lib" \
      "$PL_REPO/plugins/ff-dev-toolkit/mcp/node_modules" \
      "$PL_REPO/scripts"
    cp "$PUBLIC_LAYOUT" "$PL_REPO/plugins/ff-dev-toolkit/tests/public-layout/verify.sh"
    cp "$ROOT/tests/public-layout/resident-skip-allow.sh" "$PL_REPO/plugins/ff-dev-toolkit/tests/public-layout/resident-skip-allow.sh"
    cp "$ROOT/tests/lib/gate-in-flight.sh" "$PL_REPO/plugins/ff-dev-toolkit/tests/lib/gate-in-flight.sh"
    cat > "$PL_REPO/scripts/sync-dev-toolkit-to-public.sh" <<'SYNC'
#!/usr/bin/env bash
set -euo pipefail
tgt=""
while [ $# -gt 0 ]; do
  case "$1" in
    --target) tgt="$2"; shift 2 ;;
    *) shift ;;
  esac
done
mkdir -p "$tgt/plugins/ff-dev-toolkit/tests/run-all" "$tgt/plugins/ff-dev-toolkit/mcp"
cat > "$tgt/plugins/ff-dev-toolkit/tests/run-all/verify.sh" <<'SUB'
#!/usr/bin/env bash
exit 0
SUB
cat > "$tgt/plugins/ff-dev-toolkit/tests/run-all.sh" <<'RUN'
#!/usr/bin/env bash
mdir="${PL_SSOT_GIT_DIR:?}/ff-dev-toolkit/run-all-in-flight"
found=0
for f in "$mdir"/*; do
  [ -f "$f" ] || continue
  case "${f##*/}" in *[!0-9]*) continue ;; esac
  found=$((found + 1))
done
printf 'PL_SSOT_MARKERS=%s\n' "$found"
exit "${PL_STUB_RC:-0}"
RUN
chmod +x "$tgt/plugins/ff-dev-toolkit/tests/run-all/verify.sh" "$tgt/plugins/ff-dev-toolkit/tests/run-all.sh"
SYNC
    chmod +x "$PL_REPO/scripts/sync-dev-toolkit-to-public.sh"
    ff_git_fixture_init "$PL_REPO" "pl-test" "pl@example.invalid"
    git -C "$PL_REPO" symbolic-ref HEAD refs/heads/main
    git -C "$PL_REPO" add -A
    git -C "$PL_REPO" commit -qm "pl repo init"
    PL_SSOT_GD="$(git -C "$PL_REPO" rev-parse --absolute-git-dir)"

    pl_rc0=0
    pl_out0="$(env -u GITHUB_ACTIONS XDG_CACHE_HOME="$PL_CACHE" \
      PL_SSOT_GIT_DIR="$PL_SSOT_GD" PL_STUB_RC=0 FF_PUBLIC_LAYOUT_SUITES=run-all \
      bash "$PL_REPO/plugins/ff-dev-toolkit/tests/public-layout/verify.sh" 2>&1)" || pl_rc0=$?
    if [ "$pl_rc0" -eq 0 ] \
      && case "$pl_out0" in *PL_SSOT_MARKERS=1*) true ;; *) false ;; esac \
      && [ -z "$(find "$PL_SSOT_GD/ff-dev-toolkit/run-all-in-flight" -type f 2>/dev/null)" ]; then
      ok "G7: public-layout 走行中は SSOT マーカーを置き、正常終了後は削除する"
    else
      bad "G7: public-layout 正常系の SSOT マーカー挙動が不正 (rc=${pl_rc0}) out=[$pl_out0]"
    fi

    pl_rc2=0
    pl_out2="$(env -u GITHUB_ACTIONS XDG_CACHE_HOME="$PL_CACHE" \
      PL_SSOT_GIT_DIR="$PL_SSOT_GD" PL_STUB_RC=2 FF_PUBLIC_LAYOUT_SUITES=run-all \
      bash "$PL_REPO/plugins/ff-dev-toolkit/tests/public-layout/verify.sh" 2>&1)" || pl_rc2=$?
    if [ "$pl_rc2" -eq 2 ] \
      && case "$pl_out2" in *判定不能*) true ;; *) false ;; esac \
      && [ -z "$(find "$PL_SSOT_GD/ff-dev-toolkit/run-all-in-flight" -type f 2>/dev/null)" ]; then
      ok "G7: public-layout は子の rc=2 を rc=2（判定不能）として伝播し SSOT マーカーを削除する"
    else
      bad "G7: public-layout の rc=2 伝播が不正 (rc=${pl_rc2}) out=[$pl_out2]"
    fi
  else
    bad "G7: キャッシュ検証領域を作成できません (rc=${_pl_mk_rc}: ${_pl_mk_out})"
  fi
else
  echo "ℹ️  G7: yq 不在または HOME キャッシュ配置外の前提のため合成起動を省略"
fi

echo
echo "== G8: 別 detach worktree の baseline 走行中は元ツリーでの修正と commit を止めない =="
# 本ケースは hook 層（Edit/Write/Bash/git commit）が元ツリーを凍結しないことの実測。
# .sh 修正時の /pre-commit-check が呼ぶ tests/run-all/verify.sh は baseline を待たない（ゲート間の排他へ参加しない。run-all/verify.sh の case 52 / 55-I / 55-P）。
BWT="$WORK/baseline-wt"
if git -C "$R1" worktree add -q --detach "$BWT" HEAD >/dev/null 2>&1; then
  BWT_GD="$(git -C "$BWT" rev-parse --absolute-git-dir)"
  BWT_MDIR="$(ff_gate_marker_dir "$BWT_GD")"
  mkdir -p "$BWT_MDIR"
  sleep 300 &
  BWT_PID=$!
  SL_PIDS="$SL_PIDS $BWT_PID"
  BWT_START="$(ff_gate_ps_lstart "$BWT_PID" || true)"
  [ -n "$BWT_START" ] || { bad "G8: baseline sleeper の lstart を取得できない"; exit 1; }
  BWT_MARKER="$BWT_MDIR/$BWT_PID"
  printf '%s\n' "$BWT_START" > "$BWT_MARKER"
  printf 'label=tests/run-all.sh\ntree=%s\n' "$BWT" > "${BWT_MARKER}.meta"

  expect_deny "G8: baseline worktree 自体の Edit を deny" "$(mk_edit_json Edit "$BWT" "$BWT/tracked.sh")" 0
  expect_deny "G8: baseline worktree 自体の Write を deny" "$(mk_edit_json Write "$BWT" "$BWT/new.sh")" 0
  expect_deny "G8: baseline worktree 自体の git commit を deny" "$(mk_bash_json "$BWT" "git commit -m bwt")" 1

  expect_allow "G8: 元の作業ツリーでの Edit は許可される" "$(mk_edit_json Edit "$R1" "$R1/tracked.sh")"
  expect_allow "G8: 元の作業ツリーでの Write は許可される" "$(mk_edit_json Write "$R1" "$R1/review-fix.sh")"
  expect_allow "G8: 元の作業ツリーへの Bash 書き込みは許可される" "$(mk_bash_json "$R1" "echo fix >> \"$R1/tracked.sh\"")"
  expect_allow "G8: 元の作業ツリーでの git add は許可される" "$(mk_bash_json "$R1" "git add tracked.sh")"
  expect_allow "G8: 元の作業ツリーでの git commit は許可される" "$(mk_bash_json "$R1" "git commit -m fix")"

  BWT_PRE_HEAD="$(git -C "$BWT" rev-parse HEAD)"
  printf 'fix-line\n' >> "$R1/tracked.sh"
  git -C "$R1" add tracked.sh
  git -C "$R1" commit -qm "G8 review fix during baseline"
  R1_POST_HEAD="$(git -C "$R1" rev-parse HEAD)"
  BWT_POST_HEAD="$(git -C "$BWT" rev-parse HEAD)"
  BWT_DIRTY="$(git -C "$BWT" status --porcelain)"
  if [ "$R1_POST_HEAD" != "$BWT_PRE_HEAD" ] && [ "$BWT_POST_HEAD" = "$BWT_PRE_HEAD" ] && [ -z "$BWT_DIRTY" ]; then
    ok "G8: 元ツリーで修正〜commit を進めても baseline worktree は元の HEAD かつ clean（DIRTY=no）を保つ"
  else
    bad "G8: baseline worktree の独立性が崩れた（r1=${R1_POST_HEAD} bwt_pre=${BWT_PRE_HEAD} bwt_post=${BWT_POST_HEAD} dirty=${BWT_DIRTY}）"
  fi

  ff_gate_marker_remove "$BWT_MARKER"
  kill "$BWT_PID" 2>/dev/null || true
  wait "$BWT_PID" 2>/dev/null || true
  if git -C "$R1" worktree remove --force "$BWT" >/dev/null 2>&1 && [ ! -e "$BWT" ]; then
    ok "G8: baseline 終了後に git worktree remove で一時 worktree を回収できる"
  else
    bad "G8: 一時 worktree を回収できない: $BWT"
  fi
else
  bad "G8: 別 detach worktree を作成できない"
fi

echo
echo "== G9: worktree 多数（22 本）環境での高速判定・プロセス抑止・fail-closed 維持 =="
G9_REPO="$WORK/g9-repo"
ff_git_fixture_init "$G9_REPO" "gate-g9" "gate-g9@example.invalid"
git -C "$G9_REPO" symbolic-ref HEAD refs/heads/main
printf '#!/usr/bin/env bash\necho g9\n' > "$G9_REPO/app.sh"
mkdir -p "$G9_REPO/docs/sub" "$G9_REPO/scripts"
printf 'doc\n' > "$G9_REPO/docs/sub/a.md"
git -C "$G9_REPO" add -A
git -C "$G9_REPO" commit -qm "g9 init"

_g9_wt_ok=1
_g9_i=1
while [ "$_g9_i" -le 22 ]; do
  _g9_wt="$WORK/g9-wt-${_g9_i}"
  if ! git -C "$G9_REPO" worktree add -q --detach "$_g9_wt" HEAD >/dev/null 2>&1; then
    _g9_wt_ok=0
    break
  fi
  _g9_i=$((_g9_i + 1))
done

if [ "$_g9_wt_ok" -eq 1 ]; then
  G9_WT1="$WORK/g9-wt-1"
  G9_WT2="$WORK/g9-wt-2"
  G9_WT15="$WORK/g9-wt-15"
  G9_WT1_GD="$(git -C "$G9_WT1" rev-parse --absolute-git-dir)"
  G9_WT1_MDIR="$(ff_gate_marker_dir "$G9_WT1_GD")"
  mkdir -p "$G9_WT1_MDIR"
  sleep 300 &
  G9_PID=$!
  SL_PIDS="$SL_PIDS $G9_PID"
  G9_START="$(ff_gate_ps_lstart "$G9_PID" || true)"
  [ -n "$G9_START" ] || { bad "G9: sleeper の lstart を取得できない"; exit 1; }
  G9_MARKER="$G9_WT1_MDIR/$G9_PID"
  printf '%s\n' "$G9_START" > "$G9_MARKER"
  printf 'label=tests/run-all.sh\ntree=%s\n' "$G9_WT1" > "${G9_MARKER}.meta"

  G9_BIN="$WORK/g9-bin"
  G9_LOG="$WORK/g9-calls.log"
  mkdir -p "$G9_BIN"
  _g9_real_git="$(command -v git)"
  _g9_real_jq="$(command -v jq)"
  cat > "$G9_BIN/git" <<WRAP
#!/bin/sh
printf 'git\n' >> "$G9_LOG"
exec "$_g9_real_git" "\$@"
WRAP
  cat > "$G9_BIN/jq" <<WRAP
#!/bin/sh
printf 'jq\n' >> "$G9_LOG"
exec "$_g9_real_jq" "\$@"
WRAP
  chmod +x "$G9_BIN/git" "$G9_BIN/jq"

  G9_CMD="bash -n \"$G9_REPO/app.sh\" \"$G9_REPO/docs/sub/a.md\" \"$G9_REPO/scripts/missing.sh\" \"$G9_REPO/app.sh\" \"$G9_REPO/docs/sub/a.md\" \"$G9_WT2/app.sh\" \"$G9_WT2/docs/sub/a.md\" docs/sub/a.md scripts/missing.sh"
  G9_JSON="$(mk_bash_json "$G9_REPO" "$G9_CMD")"
  : > "$G9_LOG"
  _g9_t0="$(date +%s)"
  G9_OUT="$(printf '%s' "$G9_JSON" | PATH="$G9_BIN:$PATH" bash "$TARGET")"
  G9_RC=$?
  _g9_t1="$(date +%s)"
  _g9_elapsed=$((_g9_t1 - _g9_t0))
  _g9_git_cnt="$(grep -c '^git$' "$G9_LOG" 2>/dev/null || true)"
  _g9_jq_cnt="$(grep -c '^jq$' "$G9_LOG" 2>/dev/null || true)"
  _g9_git_cnt="${_g9_git_cnt:-0}"
  _g9_jq_cnt="${_g9_jq_cnt:-0}"

  if [ "$G9_RC" -eq 0 ] && [ -z "$G9_OUT" ]; then
    ok "G9: worktree 22 本＋別 worktree ゲート並走中でも読み取り専用 Bash は通過"
  else
    bad "G9: 読み取り専用 Bash が誤停止 (rc=${G9_RC} out=${G9_OUT})"
  fi
  if [ "$_g9_elapsed" -lt 10 ]; then
    ok "G9: worktree 22 本環境で判定が 10 秒未満で完了（実測 ${_g9_elapsed}s）"
  else
    bad "G9: worktree 22 本環境で判定が遅すぎる（実測 ${_g9_elapsed}s）"
  fi
  if [ "$_g9_jq_cnt" -eq 1 ]; then
    ok "G9: 起動時の jq 呼び出しを 1 回に集約（実測 ${_g9_jq_cnt} 回）"
  else
    bad "G9: jq 呼び出しが 1 回でない（実測 ${_g9_jq_cnt} 回）"
  fi
  if [ "$_g9_git_cnt" -le 3 ]; then
    ok "G9: 22 worktree + 9 パス候補でも git 呼び出しが線形爆発しない（実測 ${_g9_git_cnt} 回）"
  else
    bad "G9: git 呼び出しが多すぎる（実測 ${_g9_git_cnt} 回）"
  fi

  expect_deny "G9: 22 worktree 環境でも稼働中 worktree への Edit は deny" \
    "$(mk_edit_json Edit "$G9_WT1" "$G9_WT1/app.sh")" 0
  expect_deny "G9: 22 worktree 環境でも稼働中 worktree への Bash 書込は deny" \
    "$(mk_bash_json "$G9_REPO" "echo x > \"$G9_WT1/app.sh\"")" 1
  expect_allow "G9: 22 worktree 環境でも Bash の FF_GATE_IN_FLIGHT_ACK=1 は通過" \
    "$(mk_bash_json "$G9_REPO" "FF_GATE_IN_FLIGHT_ACK=1 echo x > \"$G9_WT1/app.sh\"")"

  # GIT_TRACE=1 が継承されても stderr 混入で fail-open しない
  _g9_tr_e="$(GIT_TRACE=1 bash "$TARGET" < <(mk_edit_json Edit "$G9_WT1" "$G9_WT1/app.sh"))"
  _g9_tr_b="$(GIT_TRACE=1 bash "$TARGET" < <(mk_bash_json "$G9_WT1" "echo x > app.sh"))"
  if [ "$(printf '%s' "$_g9_tr_e" | jq -r '.hookSpecificOutput.permissionDecision // ""' 2>/dev/null || true)" = "deny" ] \
    && [ "$(printf '%s' "$_g9_tr_b" | jq -r '.hookSpecificOutput.permissionDecision // ""' 2>/dev/null || true)" = "deny" ]; then
    ok "G9: GIT_TRACE=1 継承下でも Edit / Bash 書き込みを fail-open させず deny"
  else
    bad "G9: GIT_TRACE=1 継承下で fail-open した (edit=[$_g9_tr_e] bash=[$_g9_tr_b])"
  fi

  # .claude/worktrees/ 形式の隠しディレクトリ配下でも 0-fork の .git 親探索キャッシュが効く
  G9_DOT_WT="$WORK/.claude/worktrees/g9-dot-wt"
  mkdir -p "$WORK/.claude/worktrees"
  if git -C "$G9_REPO" worktree add -q --detach "$G9_DOT_WT" HEAD >/dev/null 2>&1; then
    G9_DOT_CMD="bash -n \"$G9_DOT_WT/app.sh\" \"$G9_DOT_WT/docs/sub/a.md\" \"$G9_DOT_WT/scripts/missing.sh\" docs/sub/a.md"
    G9_DOT_JSON="$(mk_bash_json "$G9_DOT_WT" "$G9_DOT_CMD")"
    : > "$G9_LOG"
    G9_DOT_OUT="$(printf '%s' "$G9_DOT_JSON" | PATH="$G9_BIN:$PATH" bash "$TARGET")"
    G9_DOT_RC=$?
    _g9_dot_git="$(grep -c '^git$' "$G9_LOG" 2>/dev/null || true)"
    _g9_dot_git="${_g9_dot_git:-0}"
    if [ "$G9_DOT_RC" -eq 0 ] && [ -z "$G9_DOT_OUT" ] && [ "$_g9_dot_git" -le 2 ]; then
      ok "G9: .claude/worktrees/ 配下でも 0-fork キャッシュが効き git 呼び出しが抑止される（実測 ${_g9_dot_git} 回）"
    else
      bad "G9: .claude/worktrees/ 配下で git 呼び出しが抑止されない (rc=${G9_DOT_RC} git=${_g9_dot_git} out=${G9_DOT_OUT})"
    fi
  else
    bad "G9: .claude/worktrees/ 配下の worktree 作成に失敗"
  fi

  # 親パスに | を含む linked worktree でも走行中マーカーを見落とさない
  G9_PIPE_WT="$WORK/team|archive/wt"
  mkdir -p "$WORK/team|archive"
  if git -C "$G9_REPO" worktree add -q --detach "$G9_PIPE_WT" HEAD >/dev/null 2>&1; then
    G9_PIPE_GD="$(git -C "$G9_PIPE_WT" rev-parse --absolute-git-dir)"
    G9_PIPE_MDIR="$(ff_gate_marker_dir "$G9_PIPE_GD")"
    mkdir -p "$G9_PIPE_MDIR"
    printf '%s\n' "$G9_START" > "$G9_PIPE_MDIR/$G9_PID"
    printf 'label=tests/run-all.sh\ntree=%s\n' "$G9_PIPE_WT" > "$G9_PIPE_MDIR/${G9_PID}.meta"
    expect_deny "G9: 親パスに | を含む linked worktree の相対 Bash 書き込みを deny" \
      "$(mk_bash_json "$G9_PIPE_WT" "echo x > app.sh")" 1
    ff_gate_marker_remove "$G9_PIPE_MDIR/$G9_PID"
  else
    bad "G9: パイプ文字を含むパスの worktree 作成に失敗"
  fi

  # 相対パスで登録された linked worktree（$wt/gitdir が相対パス、.meta に tree= 無し）でもメインから書き込みを deny
  G9_REL_WT="$WORK/g9-rel-wt"
  if git -C "$G9_REPO" worktree add -q --detach "$G9_REL_WT" HEAD >/dev/null 2>&1; then
    G9_REL_GD="$(git -C "$G9_REL_WT" rev-parse --absolute-git-dir)"
    G9_REL_MDIR="$(ff_gate_marker_dir "$G9_REL_GD")"
    mkdir -p "$G9_REL_MDIR"
    # gitdir を worktree 管理ディレクトリ基準の相対パスへ書き換えて再現
    printf '../../../../g9-rel-wt/.git\n' > "$G9_REL_GD/gitdir"
    [ -f "$G9_REL_GD/../../../../g9-rel-wt/.git" ] || bad "G9: 相対パス gitdir のテスト前提が不正"
    printf '%s\n' "$G9_START" > "$G9_REL_MDIR/$G9_PID"
    printf 'label=tests/run-all.sh\n' > "$G9_REL_MDIR/${G9_PID}.meta"
    expect_deny "G9: 相対パス gitdir の linked worktree（tree= 無し）への Bash 書き込みを deny" \
      "$(mk_bash_json "$G9_REPO" "echo x > \"$G9_REL_WT/app.sh\"")" 1
    ff_gate_marker_remove "$G9_REL_MDIR/$G9_PID"
  else
    bad "G9: 相対パス gitdir 検証用 worktree の作成に失敗"
  fi

  # ツリー外 cwd から稼働中 worktree のサブディレクトリへの symlink 経由で Bash 書き込み（直下に .git が無いため [ -L ] フォールバックが必須）
  G9_WT1_LINK="$WORK/g9-wt1-sub-link"
  ln -s "$G9_WT1/docs/sub" "$G9_WT1_LINK"
  expect_deny "G9: ツリー外 cwd からサブディレクトリ symlink 経由での Bash 書き込みを deny（find_dotgit_ancestor フォールバック）" \
    "$(mk_bash_json "$OUTSIDE" "echo x > \"$G9_WT1_LINK/a.md\"")" 1
  rm -f "$G9_WT1_LINK"

  # 末尾に不正文字列が続く壊れた JSON は fail-open（無音通過）
  expect_allow "G9: 末尾に不正文字列を含む壊れた JSON は無音で通過" \
    "$(mk_bash_json "$G9_WT1" "echo x > app.sh") trailing-garbage"

  ff_gate_marker_remove "$G9_MARKER"
  kill "$G9_PID" 2>/dev/null || true
  wait "$G9_PID" 2>/dev/null || true

  G9_WT15_GD="$(git -C "$G9_WT15" rev-parse --absolute-git-dir)"
  G9_WT15_MDIR="$(ff_gate_marker_dir "$G9_WT15_GD")"
  mkdir -p "$(dirname "$G9_WT15_MDIR")"
  ln -s /nonexistent "$G9_WT15_MDIR"
  expect_deny "G9: 22 worktree の 15 本目で symlink 化したマーカー領域をスキップせず fail-closed deny" \
    "$(mk_bash_json "$G9_REPO" "git -C \"$G9_WT15\" commit -m unsafe")" 1
  rm -f "$G9_WT15_MDIR"
else
  bad "G9: 22 本の worktree 作成に失敗"
fi

echo "== G10: 別 worktree 稼働中の非交差早期通過・symlink 脱出抑止・ACK/check-ignore 最適化（Issue \`#3040\`） =="
G10_WT_A="$WORK/g10-wt-a"
G10_WT_B="$WORK/g10-wt-b"
G10_WT_PREF="$WORK/g10-wt-b-sibling"
ff_git_fixture_init "$G10_WT_A" "gate-guard" "gate-guard@example.invalid"
git -C "$G10_WT_A" symbolic-ref HEAD refs/heads/main
printf 'echo g10\n' > "$G10_WT_A/tracked.sh"
printf 'ignored.log\nignored_escape.log\n' > "$G10_WT_A/.gitignore"
git -C "$G10_WT_A" add tracked.sh .gitignore
git -C "$G10_WT_A" commit -q -m init
git -C "$G10_WT_A" worktree add -q -b g10-b "$G10_WT_B"
git -C "$G10_WT_A" worktree add -q -b g10-b-sib "$G10_WT_PREF"
cp "$RUN_ALL" "$G10_WT_A/big.sh"
printf '#!/usr/bin/env bash\necho cross > "%s/tracked.sh"\n' "$G10_WT_B" > "$G10_WT_A/helper_cross.sh"
ln -s "$G10_WT_B/tracked.sh" "$G10_WT_A/escape_link"
ln -s "$G10_WT_B/tracked.sh" "$G10_WT_B/ignored_escape.log"

G10_WT_B_GD="$(git -C "$G10_WT_B" rev-parse --absolute-git-dir)"
G10_WT_B_PHYS="$(cd "$G10_WT_B" && pwd -P)"
G10_WT_B_MDIR="$(ff_gate_marker_dir "$G10_WT_B_GD")"
mkdir -p "$G10_WT_B_MDIR"
sleep 300 &
G10_PID=$!
SL_PIDS="$SL_PIDS $G10_PID"
G10_START="$(ff_gate_ps_lstart "$G10_PID" || true)"
[ -n "$G10_START" ] || { bad "G10: sleeper の lstart を取得できない"; exit 1; }
G10_MARKER="$G10_WT_B_MDIR/$G10_PID"
printf '%s\n' "$G10_START" > "$G10_MARKER"
printf 'label=tests/run-all.sh\ntree=%s\n' "$G10_WT_B_PHYS" > "${G10_MARKER}.meta"

G10_BIN="$WORK/g10-bin"
G10_LOG="$WORK/g10-calls.log"
mkdir -p "$G10_BIN"
_g10_real_git="$(command -v git)"
_g10_real_awk="$(command -v awk)"
cat > "$G10_BIN/git" <<WRAP
#!/bin/sh
printf 'git %s\n' "\$*" >> "$G10_LOG"
exec "$_g10_real_git" "\$@"
WRAP
cat > "$G10_BIN/awk" <<WRAP
#!/bin/sh
printf 'awk\n' >> "$G10_LOG"
exec "$_g10_real_awk" "\$@"
WRAP
chmod +x "$G10_BIN/git" "$G10_BIN/awk"

# AC1: 別 worktree（G10_WT_B）のみ稼働中、自 worktree（G10_WT_A）および接頭辞一致兄弟（G10_WT_PREF）の非交差コマンドは早期通過
: > "$G10_LOG"
G10_RC=0
G10_OUT="$(printf '%s' "$(mk_bash_json "$G10_WT_A" "echo x > ignored.log 2>&1")" | PATH="$G10_BIN:$PATH" bash "$TARGET")" || G10_RC=$?
_g10_awk_cnt="$(grep -c '^awk$' "$G10_LOG" 2>/dev/null || true)"
_g10_ci_cnt="$(grep -c 'check-ignore' "$G10_LOG" 2>/dev/null || true)"
_g10_awk_cnt="${_g10_awk_cnt:-0}"
_g10_ci_cnt="${_g10_ci_cnt:-0}"
if [ "$G10_RC" -eq 0 ] && [ -z "$G10_OUT" ] && [ "$_g10_awk_cnt" -le 2 ] && [ "$_g10_ci_cnt" -eq 0 ]; then
  ok "G10: 別 worktree のみ稼働中、自 worktree のリダイレクト付きコマンドが書き込み走査へ入らず早期通過（awk=${_g10_awk_cnt} ci=${_g10_ci_cnt}）"
else
  bad "G10: 非交差リダイレクトが早期通過しない (rc=${G10_RC} awk=${_g10_awk_cnt} ci=${_g10_ci_cnt} out=${G10_OUT})"
fi

: > "$G10_LOG"
G10_RC=0
G10_OUT="$(printf '%s' "$(mk_bash_json "$G10_WT_PREF" "echo x > \"$G10_WT_PREF/ignored.log\" 2>&1")" | PATH="$G10_BIN:$PATH" bash "$TARGET")" || G10_RC=$?
_g10_awk_cnt="$(grep -c '^awk$' "$G10_LOG" 2>/dev/null || true)"
_g10_ci_cnt="$(grep -c 'check-ignore' "$G10_LOG" 2>/dev/null || true)"
_g10_awk_cnt="${_g10_awk_cnt:-0}"
_g10_ci_cnt="${_g10_ci_cnt:-0}"
if [ "$G10_RC" -eq 0 ] && [ -z "$G10_OUT" ] && [ "$_g10_awk_cnt" -le 2 ] && [ "$_g10_ci_cnt" -eq 0 ]; then
  ok "G10: 保護ツリー名と前方一致する兄弟ツリー（g10-wt-b-sibling）でも境界誤認せず早期通過（awk=${_g10_awk_cnt} ci=${_g10_ci_cnt}）"
else
  bad "G10: 前方一致兄弟ツリーで早期通過しない (rc=${G10_RC} awk=${_g10_awk_cnt} ci=${_g10_ci_cnt} out=${G10_OUT})"
fi

: > "$G10_LOG"
_g10_t0="$(date +%s)"
G10_RC=0
G10_OUT="$(printf '%s' "$(mk_bash_json "$G10_WT_A" "bash \"$G10_WT_A/big.sh\" > \"$OUTSIDE/g10-big.log\" 2>&1")" | PATH="$G10_BIN:$PATH" bash "$TARGET")" || G10_RC=$?
_g10_t1="$(date +%s)"
_g10_elapsed=$((_g10_t1 - _g10_t0))
_g10_awk_cnt="$(grep -c '^awk$' "$G10_LOG" 2>/dev/null || true)"
_g10_awk_cnt="${_g10_awk_cnt:-0}"
if [ "$G10_RC" -eq 0 ] && [ -z "$G10_OUT" ] && [ "$_g10_elapsed" -lt 5 ] && [ "$_g10_awk_cnt" -le 2 ]; then
  ok "G10: 別 worktree のみ稼働中、自 worktree の巨大スクリプト実行が早期通過（${_g10_elapsed}s / awk=${_g10_awk_cnt}）"
else
  bad "G10: 非交差の巨大スクリプト実行が早期通過しない (rc=${G10_RC} elapsed=${_g10_elapsed}s awk=${_g10_awk_cnt} out=${G10_OUT})"
fi

# AC2: 別 worktree 配下への書き込み（絶対・相対・2 段階 cd・変数組立・クオート連結・symlink・スクリプト本文・特殊文字相対パス）は従来どおり deny
expect_deny "G10: 自 worktree から稼働中別 worktree への絶対パスリダイレクトは deny" \
  "$(mk_bash_json "$G10_WT_A" "echo x > \"$G10_WT_B/tracked.sh\"")" 1
expect_deny "G10: 自 worktree から稼働中別 worktree への相対パス（..）リダイレクトは deny" \
  "$(mk_bash_json "$G10_WT_A" "echo x > ../g10-wt-b/tracked.sh")" 1
expect_deny "G10: 自 worktree から cd で稼働中別 worktree へ移動しての git commit は deny" \
  "$(mk_bash_json "$G10_WT_A" "cd \"$G10_WT_B\" && git commit -m cross")" 1
expect_deny "G10: 自 worktree から 2 段階相対 cd で稼働中別 worktree へ移動しての書込は deny" \
  "$(mk_bash_json "$G10_WT_A" "cd ..; cd g10-wt-b; echo x > tracked.sh")" 1
expect_deny "G10: 自 worktree から変数組立パスでの稼働中別 worktree 書込は deny" \
  "$(mk_bash_json "$G10_WT_A" "P=\"$WORK\"; W=\"g10-wt-b\"; echo x > \"\$P/\$W/tracked.sh\"")" 1
expect_deny "G10: 自 worktree から \$PWD 相対パスでの稼働中別 worktree 書込は deny" \
  "$(mk_bash_json "$G10_WT_A" 'echo x > "$PWD/../g10-wt-b/tracked.sh"')" 1
expect_deny "G10: 自 worktree からクオート連結パスでの稼働中別 worktree 書込は deny" \
  "$(mk_bash_json "$G10_WT_A" "echo x > \"$WORK/g10-wt-\"\"b/tracked.sh\"")" 1
expect_deny "G10: 自 worktree 内の空白なしリダイレクト（>escape_link）経由での別 worktree 書込は deny" \
  "$(mk_bash_json "$G10_WT_A" ">escape_link")" 1
expect_deny "G10: 自 worktree 内のバックスラッシュ付き symlink（escape\\_link）経由での別 worktree 書込は deny" \
  "$(mk_bash_json "$G10_WT_A" 'echo x > escape\_link')" 1
expect_deny "G10: 自 worktree 内の裸のファイル symlink 経由での稼働中別 worktree 書込は deny" \
  "$(mk_bash_json "$G10_WT_A" "echo x > escape_link")" 1
expect_deny "G10: 自 worktree 内の絶対パスファイル symlink 経由での稼働中別 worktree 書込は deny" \
  "$(mk_bash_json "$G10_WT_A" "echo x > \"$G10_WT_A/escape_link\"")" 1
expect_deny "G10: 自 worktree 内スクリプト本文に別 worktree 書込がある bash 実行は deny" \
  "$(mk_bash_json "$G10_WT_A" "bash \"$G10_WT_A/helper_cross.sh\"")" 1

G10_SPEC_WT="$WORK/g10|space wt/wt"
mkdir -p "$WORK/g10|space wt"
if git -C "$G10_WT_A" worktree add -q --detach "$G10_SPEC_WT" HEAD >/dev/null 2>&1; then
  G10_SPEC_GD="$(git -C "$G10_SPEC_WT" rev-parse --absolute-git-dir)"
  G10_SPEC_PHYS="$(cd "$G10_SPEC_WT" && pwd -P)"
  G10_SPEC_MDIR="$(ff_gate_marker_dir "$G10_SPEC_GD")"
  mkdir -p "$G10_SPEC_MDIR"
  printf '%s\n' "$G10_START" > "$G10_SPEC_MDIR/$G10_PID"
  printf 'label=tests/run-all.sh\ntree=%s\n' "$G10_SPEC_PHYS" > "$G10_SPEC_MDIR/${G10_PID}.meta"
  expect_deny "G10: 空白と | を含む別 worktree 稼働中、絶対パス直接書込も deny" \
    "$(mk_bash_json "$G10_WT_A" "echo x > \"$G10_SPEC_WT/tracked.sh\"")" 1
  expect_deny "G10: 空白と | を含む別 worktree 稼働中、引用相対パス直接書込も deny" \
    "$(mk_bash_json "$G10_WT_A" 'echo x > "../g10|space wt/wt/tracked.sh"')" 1
  ff_gate_marker_remove "$G10_SPEC_MDIR/$G10_PID"
else
  bad "G10: 特殊文字パス worktree の作成に失敗"
fi

# AC3 + 方針 2: 自 worktree 稼働中の deny / ACK / SKIP 契約、ACK 高速経路、非書き込み ACK 契約、git check-ignore キャッシュ
expect_deny "G10: 自 worktree 稼働中の tracked 書込（Bash）は従来どおり deny" \
  "$(mk_bash_json "$G10_WT_B" "echo x > tracked.sh")" 1
expect_deny "G10: 自 worktree 稼働中の tracked 編集（Edit）は従来どおり deny" \
  "$(mk_edit_json Edit "$G10_WT_B" "$G10_WT_B/tracked.sh")" 0
G10_SKIP_RC=0
G10_SKIP_OUT="$(FF_DEV_TOOLKIT_SKIP=gate-in-flight bash "$TARGET" < <(mk_bash_json "$G10_WT_B" "echo x > tracked.sh"))" || G10_SKIP_RC=$?
if [ "$G10_SKIP_RC" -eq 0 ] && [ -z "$G10_SKIP_OUT" ]; then
  ok "G10: 自 worktree 稼働中でも FF_DEV_TOOLKIT_SKIP=gate-in-flight は rc=0 無音で通過"
else
  bad "G10: FF_DEV_TOOLKIT_SKIP=gate-in-flight で正常通過しない (rc=${G10_SKIP_RC} out=${G10_SKIP_OUT})"
fi

: > "$G10_LOG"
_g10_t0="$(date +%s)"
G10_RC=0
G10_OUT="$(printf '%s' "$(mk_bash_json "$G10_WT_B" "FF_GATE_IN_FLIGHT_ACK=1 bash \"$G10_WT_A/big.sh\"")" | PATH="$G10_BIN:$PATH" bash "$TARGET")" || G10_RC=$?
_g10_t1="$(date +%s)"
_g10_elapsed=$((_g10_t1 - _g10_t0))
_g10_awk_cnt="$(grep -c '^awk$' "$G10_LOG" 2>/dev/null || true)"
_g10_awk_cnt="${_g10_awk_cnt:-0}"
if [ "$G10_RC" -eq 0 ] && [ -z "$G10_OUT" ] && [ "$_g10_elapsed" -lt 5 ] && [ "$_g10_awk_cnt" -le 8 ]; then
  ok "G10: 自 worktree 稼働中でも区間先頭 FF_GATE_IN_FLIGHT_ACK=1 付き巨大スクリプトは短時間で通過（${_g10_elapsed}s / awk=${_g10_awk_cnt}）"
else
  bad "G10: ACK 付き巨大スクリプトが短時間で通過しない (rc=${G10_RC} elapsed=${_g10_elapsed}s awk=${_g10_awk_cnt} out=${G10_OUT})"
fi

expect_deny "G10: ACK 付き巨大スクリプト区間の後ろに未 ACK 書込があれば deny（ACK 漏れ無し）" \
  "$(mk_bash_json "$G10_WT_B" "FF_GATE_IN_FLIGHT_ACK=1 bash \"$G10_WT_A/big.sh\"; echo x > tracked.sh")" 1
expect_deny "G10: ACK 付き cd 区間の後ろに未 ACK 書込があれば deny" \
  "$(mk_bash_json "$G10_WT_A" "FF_GATE_IN_FLIGHT_ACK=1 cd \"$G10_WT_B\"; echo x > tracked.sh")" 1

# 非書き込みコマンドへの ACK 前置は ff_write_scan が rc=1（非検出）を維持する（stale ロック通知契約の保持）
G10_NONWRITE_RC=0
(
  # shellcheck source=../lib/review-write-scan.sh
  . "$ROOT/tests/lib/review-write-scan.sh"
  ff_write_scan_init "$G10_WT_B_PHYS" "$G10_WT_B_PHYS" ".review-results" "$G10_WT_B_PHYS" FF_GATE_IN_FLIGHT_ACK
  ff_write_scan 'FF_GATE_IN_FLIGHT_ACK=1 echo hello' ok 'FF_GATE_IN_FLIGHT_ACK=1 echo hello' ''
) || G10_NONWRITE_RC=$?
if [ "$G10_NONWRITE_RC" -eq 1 ]; then
  ok "G10: 非書き込みコマンドへの ACK 前置は ff_write_scan の rc=1 契約を維持"
else
  bad "G10: 非書き込みコマンドへの ACK 前置が rc=1 を維持しない (rc=${G10_NONWRITE_RC})"
fi

: > "$G10_LOG"
G10_MULTI_REDIR="echo 1 > ignored.log; echo 2 > ignored.log; echo 3 > ignored.log; echo 4 > ignored.log; echo 5 > ignored.log; echo 6 > ignored.log; echo 7 > ignored.log; echo 8 > ignored.log; echo 9 > ignored.log; echo 10 > ignored.log"
G10_RC=0
G10_OUT="$(printf '%s' "$(mk_bash_json "$G10_WT_B" "$G10_MULTI_REDIR")" | PATH="$G10_BIN:$PATH" bash "$TARGET")" || G10_RC=$?
_g10_ci_cnt="$(grep -c 'check-ignore' "$G10_LOG" 2>/dev/null || true)"
_g10_ci_cnt="${_g10_ci_cnt:-0}"
if [ "$G10_RC" -eq 0 ] && [ -z "$G10_OUT" ] && [ "$_g10_ci_cnt" -eq 1 ]; then
  ok "G10: 同一 ignored パスへの 10 連続リダイレクトで git check-ignore を 1 回に集約（実測 ${_g10_ci_cnt} 回）"
else
  bad "G10: git check-ignore キャッシュが効いていない (rc=${G10_RC} ci=${_g10_ci_cnt} out=${G10_OUT})"
fi
expect_deny "G10: ignored キャッシュ存在下でも ignored symlink → tracked 脱出は deny" \
  "$(mk_bash_json "$G10_WT_B" "echo 1 > ignored.log; echo 2 > ignored_escape.log")" 1

echo "== G11: 長いコマンドでも、時間切れにならずに判定まで届く（Issue \`#3315\`） =="
# 直す前は、引用符や記号を含む 16 KB で bash 3.2 が 10 秒以上、64 KB で登録の制限時間（30 秒）を超え、ゲートが
# 走っていない回まで Bash の呼び出しごと止まっていた。混んだマシンで揺れないよう、上限は CPU 時間で切る。
G11_CPU=6
G11_BODY="$(awk 'BEGIN { for (i = 0; i < 1000; i++) printf "<p class=\"c\" data-x='\''1'\''>(a, b); `c` &amp; d|e \\n</p>\n" }')"
G11_CMD="cat > \"$OUTSIDE/x.html\" <<'HTML'
${G11_BODY}
HTML
"
[ "${#G11_CMD}" -gt 40000 ] && ok "G11: 入力が長い（${#G11_CMD} 字）" || bad "G11: 長い入力になっていない（${#G11_CMD} 字）"
g11_seen=""
for g11_sh in /bin/bash "$(command -v bash)"; do
  [ -x "$g11_sh" ] && [ "$g11_sh" != "$g11_seen" ] || continue
  g11_seen="$g11_sh"
  if ! "$g11_sh" -c "ulimit -t $G11_CPU && [ \"\$(ulimit -t)\" = $G11_CPU ]" 2>/dev/null; then
    echo "  ○ skip: ulimit -t が効かないため、長い入力の CPU 時間の上限は未検査（${g11_sh}）"
    continue
  fi
  for g11_case in "deny|echo x > \"$G10_WT_B/tracked.sh\"" "allow|echo x > \"$OUTSIDE/y\""; do
    G11_RC=0
    G11_OUT="$(mk_bash_json "$G10_WT_B" "${G11_CMD}${g11_case#*|}" | "$g11_sh" -c "ulimit -t $G11_CPU || exit 97; exec \"\$0\" \"\$1\"" "$g11_sh" "$TARGET")" || G11_RC=$?
    g11_got=allow
    case "$G11_OUT" in *'"deny"'*'gate-in-flight'*) g11_got=deny ;; ?*) g11_got=other ;; esac
    if [ "$G11_RC" -eq 0 ] && [ "$g11_got" = "${g11_case%%|*}" ]; then
      ok "G11: 長い入力の後の書き込みを判定する（${g11_case%%|*}、${g11_sh}）"
    else
      bad "G11: 長い入力の後の書き込みを CPU 時間 ${G11_CPU} 秒以内に判定できない（期待 ${g11_case%%|*}、${g11_sh}） — rc=${G11_RC} out=${G11_OUT:0:200}"
    fi
  done
done

ff_gate_marker_remove "$G10_MARKER"
kill "$G10_PID" 2>/dev/null || true
wait "$G10_PID" 2>/dev/null || true

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✗ guard-gate-in-flight verify: ${FAIL} 件失敗 / ${PASS} 件成功" >&2
  exit 1
fi
REACHED_END=1
echo "✓ guard-gate-in-flight verify: 全 ${PASS} 件 pass"
