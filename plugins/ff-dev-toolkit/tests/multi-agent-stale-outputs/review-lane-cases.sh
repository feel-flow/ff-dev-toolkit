#!/usr/bin/env bash
# 出力先を `.review-results/` の外にした外部 CLI のレビューと、サブエージェントのレビューの並走（Issue `#3420`）。
# レーンの記録は手で作らず、本物の hook（guard-review-in-flight.sh）を走行中に呼んで書かせる。hook が
# 除外していない場所へ書くようになったときも、ここが赤になる。
# 空振り検出: 除外から所有の印を外した写しと、レーンの置き場を外した写しは、どちらも結果が捨てられて赤になる
# （写しを毎回作って確かめる）。直す前のコードへこの検査を当てた回は、並走の 2 件と変異の 2 件が赤（2026-12-26 macOS 実測）。
# 証跡（--evidence）の側の除外を外したコードでは、並走の 1 件目が赤（同日実測）。コミット済みの記録の扱いは
# multi-agent-ignore-paths の単体の節が見る。
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する。

review_lane_repo() { # <dir>
  ff_git_fixture_init "$1" "multi-agent-stale-outputs-test" "test@example.com"
  git -C "$1" config commit.gpgsign false
  git -C "$1" switch -q -c develop
  printf 'base\n' > "$1/app.txt"
  git -C "$1" add app.txt
  git -C "$1" commit -qm "init"
  git -C "$1" switch -q -c feature/lane
  printf 'base\nreview change\n' > "$1/app.txt"
  git -C "$1" add app.txt
  git -C "$1" commit -qm "review change"
}

review_lane_run() { # <ケースの場所> <multi-agent.sh> [足す引数...]。during.sh があれば、レビューの走行中に 1 回だけ動く
  local rc=0 dir="$1" script="$2"
  shift 2
  (
    cd "$dir/repo" || exit 1
    run_isolated PATH="$dir/bin:$STUB:$PATH" FF_REVIEW_ROUND_LIMIT=0 bash "$script" \
      --task review --mode cross-model --sequential --cli codex-cli --perspective comprehensive-review \
      --base develop --timeout 60 --output-dir "$dir/out" "$@"
  ) >"$dir/run.log" 2>&1 || rc=$?
  return "$rc"
}

review_lane_case() { # <ケースの場所> <走行中に動かす行...>
  local dir="$1" line
  shift
  mkdir -p "$dir/bin"
  review_lane_repo "$dir/repo"
  {
    printf '%s\n' 'set -euo pipefail'
    for line in "$@"; do printf '%s\n' "$line"; done
  } > "$dir/during.sh"
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail'
    printf 'dir=%q\nnext=%q\n' "$dir" "$STUB/codex"
    cat <<'SH'
run=false
for a in "$@"; do
  case "$a" in
    exec) run=true ;;
    --help) run=false; break ;;
  esac
done
if [[ "$run" == true && -f "$dir/during.sh" ]]; then
  mv "$dir/during.sh" "$dir/during.done"
  bash "$dir/during.done"
fi
exec "$next" "$@"
SH
  } > "$dir/bin/codex"
  chmod +x "$dir/bin/codex"
}

review_lane_kept() { # <ケースの場所> <終了コード>。レーンが 1 本あり、結果を受け取れた
  local lanes
  lanes="$(find "$1/repo/.review-results/.review-in-flight.d" -name '*.lane' 2>/dev/null | wc -l | tr -d '[:space:]')"
  [[ "$2" -eq 0 && -f "$1/during.done" && "$lanes" -eq 1 \
    && -f "$1/repo/.review-results/.multi-agent-output-owner" ]] \
    && grep -q 'FRESH-RESULT' "$1/out/integrated-report.md"
}

review_lane_discarded() { # <ケースの場所> <終了コード>。レーンがあり、結果が捨てられた
  [[ "$2" -ne 0 && -f "$1/during.done" && -d "$1/repo/.review-results/.review-in-flight.d" \
    && ! -e "$1/out/integrated-report.md" ]] \
    && grep -q 'The repository changed while the review was running' "$1/run.log"
}

run_review_lane_cases() {
  local work="$TMP/review-lane" event open rc dir snapshot options name paths hook hook_env
  mkdir -p "$work"
  event="$work/lane-event.sh"
  hook="$PLUGIN_ROOT/hooks/guard-review-in-flight.sh"
  # hook が読む環境変数は hook から抽出して落とす。この suite の名簿（ISOLATE_ENV）を変えないよう、子のシェルで組む。
  hook_env="$(isolate_hook_env "FF_DEV_TOOLKIT_SKIP FF_REVIEW_LOCK_ACK" "$hook"; printf '%q ' "${ISOLATE_ENV[@]}")"
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail'
    printf 'hook_env=(%s)\n' "$hook_env"
    cat <<'SH'
# <hook> <start|stop> <リポジトリ> <起動の id>。本物の hook へ、サブエージェントの開始か終了を 1 回渡す
case "$2" in
  start) json="$(jq -nc --arg d "$3" --arg u "$4" '{hook_event_name: "PreToolUse", tool_name: "Agent",
    tool_use_id: $u, cwd: $d, tool_input: {subagent_type: "pr-review-toolkit:code-reviewer",
    description: "review", prompt: "review the diff"}}')" ;;
  stop) json="$(jq -nc --arg d "$3" --arg u "$4" '{hook_event_name: "SubagentStop", cwd: $d,
    agent_id: $u, agent_type: "pr-review-toolkit:code-reviewer", stop_hook_active: false}')" ;;
esac
printf '%s' "$json" | env "${hook_env[@]}" FF_REVIEW_ROUND_LIMIT=0 bash "$1" >/dev/null
SH
  } > "$event"
  open="$(printf 'bash %q %q' "$event" "$hook")"

  dir="$work/first"
  review_lane_case "$dir" "$open start $(printf %q "$dir/repo") tu1"
  rc=0; review_lane_run "$dir" "$MULTI_AGENT" --evidence || rc=$?
  if review_lane_kept "$dir" "$rc" && [[ -s "$dir/out/review-evidence.json" ]]; then
    ok "外部 CLI のレビュー中にサブエージェントのレビューを始めても、結果と証跡（--evidence）を受け取れる"
  else
    bad "レーンの記録が増えただけで結果が捨てられた（rc=${rc}）"
    tail -12 "$dir/run.log" | sed 's/^/    | /' >&2
  fi

  dir="$work/reverse"
  review_lane_case "$dir" "$open stop $(printf %q "$dir/repo") tu1" "$open start $(printf %q "$dir/repo") tu2"
  bash "$event" "$hook" start "$dir/repo" tu1
  rc=0; review_lane_run "$dir" "$MULTI_AGENT" || rc=$?
  if review_lane_kept "$dir" "$rc"; then
    ok "サブエージェントのレビューが先でも、その終了と次の開始をまたいで結果を受け取れる"
  else
    bad "先に始めたサブエージェントのレビューの出入りで結果が捨てられた（rc=${rc}）"
    tail -12 "$dir/run.log" | sed 's/^/    | /' >&2
  fi

  for name in tracked untracked; do
    dir="$work/$name"
    case "$name" in
      tracked) paths="$dir/repo/app.txt" ;;
      untracked) paths="$dir/repo/.review-results/other.md" ;;
    esac
    review_lane_case "$dir" "$open start $(printf %q "$dir/repo") tu1" "echo moved >> $(printf %q "$paths")"
    rc=0; review_lane_run "$dir" "$MULTI_AGENT" || rc=$?
    if review_lane_discarded "$dir" "$rc"; then
      ok "レーンの記録のほかも変わった回は、今までどおり結果を捨てる: ${paths#"$dir/repo/"}"
    else
      bad "レーンの記録の除外が、ほかの変更まで隠した: ${paths#"$dir/repo/"}（rc=${rc}）"
      tail -12 "$dir/run.log" | sed 's/^/    | /' >&2
    fi
  done

  snapshot="$work/mutant"
  (umask 077; mkdir -p "$snapshot/tests"; cp -R "$PLUGIN_ROOT/scripts" "$snapshot/scripts"; \
    cp -R "$PLUGIN_ROOT/.claude-plugin" "$snapshot/.claude-plugin"; \
    cp -R "$PLUGIN_ROOT/tests/lib" "$snapshot/tests/lib")
  options="scripts/lib/adapter-common-git.sh"
  for name in owner lanes; do
    case "$name" in
      owner) paths=".review-results/.multi-agent-output-owner" ;;
      lanes) paths=".review-results/.review-in-flight.d/" ;;
    esac
    grep -vF "  ':(exclude,glob,top)${paths}" "$PLUGIN_ROOT/$options" > "$snapshot/$options"
    if cmp -s "$PLUGIN_ROOT/$options" "$snapshot/$options"; then
      bad "変異 ${name}: 除外の行を書き換えられなかった"
      continue
    fi
    dir="$work/mutant-$name"
    review_lane_case "$dir" "$open start $(printf %q "$dir/repo") tu1"
    rc=0; review_lane_run "$dir" "$snapshot/scripts/multi-agent.sh" || rc=$?
    if review_lane_discarded "$dir" "$rc"; then
      ok "変異 ${name}: 除外を 1 つ外すと、レーンが始まっただけで結果が捨てられる"
    else
      bad "変異 ${name}: 除外を 1 つ外しても結果が捨てられない（rc=${rc}。検査が空振りしている）"
      tail -12 "$dir/run.log" | sed 's/^/    | /' >&2
    fi
  done
}
