#!/usr/bin/env bash
# finish/verify.sh から呼ぶ、生成 MERGE_COMMAND とマージ後 /merge-cleanup の real Git 回帰検査。
# gh の merge 成否・PR state だけを stub にし、ref の照会・lease 削除・別 OID 保全は bare Git で測る。

_ff_finish_e4_guard() ( # <fixture cwd> [env assignment...]
  local hook="$PLUGIN_ROOT/hooks/guard-exit-code.sh"
  # shellcheck source=../lib/adapter-env-isolation.sh
  . "$PLUGIN_ROOT/tests/lib/adapter-env-isolation.sh"
  isolate_hook_env FF_DEV_TOOLKIT_SKIP "$hook"
  cd "$1" || exit 1
  shift
  env "$@" bash "$hook"
)

_ff_finish_merge_delete_cases() {
  local e_dir="$TMP/merge-delete" e_work e_origin e_decoy_origin e_decoy e_hooks e_ref e_branch
  local e_head e_alt e_json e_cmd e_case e_cases e_rows=0 e_rc e_cleanup_rc e_after e_pushes
  local e_expected_rc e_expected_ref e_expected_pushes e_output e_cleanup_out e_log e_precheck_rc
  local e_result e_payload e_message e_context e_run_cwd e_inherited_repo e_inherited_host
  local e_pin_rows=0 e_host_rows=0 e_state_dir e_home e_receive_pack e_receive_command
  local e_direct_case e_direct_rows=0 e_direct_out e_direct_rc
  e_work="$e_dir/consumer It's 日本語"
  e_origin="$e_dir/origin.git"
  e_decoy_origin="$e_dir/toolkit-origin.git"
  e_decoy="$e_dir/toolkit-checkout"
  e_hooks="$e_dir/hooks"
  e_state_dir="$e_dir/state"
  e_home="$e_dir/home"
  e_ref='refs/heads/feature/引用-It'"'"'s-$HOME-`x`-;semi'
  e_branch="${e_ref#refs/heads/}"
  mkdir -p "$e_dir" "$e_hooks" "$e_dir/bin" "$e_dir/cleanup-bin" "$e_state_dir" "$e_home"
  g init -q --bare "$e_origin"
  ff_git_fixture_init "$e_work"
  g -C "$e_work" checkout -q -B develop
  printf 'seed\n' >"$e_work/seed.txt"
  g -C "$e_work" add seed.txt
  g -C "$e_work" commit -qm seed
  g -C "$e_work" remote add origin "$e_origin"
  g -C "$e_work" push -q origin develop
  g -C "$e_work" checkout -q -b "$e_branch"
  printf 'head\n' >"$e_work/head.txt"
  g -C "$e_work" add head.txt
  g -C "$e_work" commit -qm 'feat: fixture head'
  g -C "$e_work" push -q -u origin "$e_branch"
  e_head="$(g -C "$e_work" rev-parse HEAD)"
  e_alt="$(printf 'alternate\n' | g -C "$e_work" commit-tree HEAD^{tree} -p "$e_head")"
  g -C "$e_work" push -q origin "$e_alt:refs/heads/fixture-alternate"
  g -C "$e_work" remote set-head origin develop
  # PR の head ブランチを別 worktree に持たせ、メイン作業ツリーは detached HEAD（HEAD == e_head）に置く。
  g -C "$e_work" checkout -q --detach "$e_head"
  g -C "$e_work" worktree add -q "$e_dir/held-head" "$e_branch"
  g clone -q --bare "$e_origin" "$e_decoy_origin"
  g clone -q "$e_decoy_origin" "$e_decoy"
  g -C "$e_work" config --local core.hooksPath "$e_hooks"

  cat >"$e_hooks/pre-push" <<'HOOK'
#!/usr/bin/env bash
set -eu
printf '%s|%s\n' "${SKIP_SIMPLE_GIT_HOOKS-unset}" "${HUSKY-unset}" >>"$E_DELETE_LOG.push"
cat >>"$E_DELETE_LOG.refs"
HOOK
  cat >"$e_dir/bin/gh" <<'GH'
#!/usr/bin/env bash
set -eu
[ "${1:-} ${2:-}" = 'pr merge' ] || { echo 'fixture: expected pr merge' >&2; exit 91; }
printf '%s\n' "$*" >>"$E_DELETE_LOG.gh"
shift 2
[ "${1:-}" = "$E_DELETE_PRN" ] || { echo 'fixture: unexpected PR number' >&2; exit 92; }
shift
selected_repo=''; selected_source=''; match_head=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --repo|-R) selected_repo="$2"; selected_source=explicit; shift 2 ;;
    --match-head-commit) match_head="$2"; shift 2 ;;
    --subject|--body) shift 2 ;;
    *) shift ;;
  esac
done
[ "$match_head" = "$E_DELETE_HEAD" ] || { echo 'fixture: unexpected head OID' >&2; exit 93; }
if [ -z "$selected_repo" ]; then
  if [ -n "${GH_REPO:-}" ]; then
    selected_repo="$GH_REPO"; selected_source=env
  elif [ "$(git rev-parse --show-toplevel)" = "$(git -C "$E_DELETE_WORK" rev-parse --show-toplevel)" ]; then
    selected_repo=https://github.com/owner/repo; selected_source=cwd
  else
    selected_repo=https://mirror.example.test/owner/repo; selected_source=cwd
  fi
fi
# ghrepo.FromFullName: URL/HOST/OWNER/REPO はhostを持ち、OWNER/REPOだけがDefaultHostへ委ねる。
case "$selected_repo" in
  http://*|https://*) selected_identity="${selected_repo#*://}"; selected_host="${selected_identity%%/*}"; selected_nwo="${selected_identity#*/}"; host_source=explicit ;;
  */*/*) selected_host="${selected_repo%%/*}"; selected_nwo="${selected_repo#*/}"; host_source=explicit ;;
  */*) selected_host="${GH_HOST:-github.com}"; selected_nwo="$selected_repo"; host_source=default; [ -z "${GH_HOST:-}" ] || host_source=GH_HOST ;;
  *) echo 'fixture: invalid repository identity' >&2; exit 94 ;;
esac
# Overrideなしのremote解決はGH_HOSTでfilterされる。別hostのremoteを勝手に発明しない。
if [ "$selected_source" = cwd ] && [ -n "${GH_HOST:-}" ] && [ "$selected_host" != "$GH_HOST" ]; then
  echo 'fixture: cwd remote does not match GH_HOST' >&2
  exit 95
fi
selected_repo="https://$selected_host/$selected_nwo"
case "$selected_repo" in
  https://github.com/owner/repo) selected_origin="$E_DELETE_ORIGIN"; selected_marker=A ;;
  https://mirror.example.test/owner/repo) selected_origin="$E_DELETE_DECOY_ORIGIN"; selected_marker=B ;;
  *) echo 'fixture: unknown repository' >&2; exit 94 ;;
esac
printf '%s\n' "$selected_host" >"$E_DELETE_LOG.selected-host"
printf '%s\n' "$selected_nwo" >"$E_DELETE_LOG.selected-nwo"
printf '%s\n' "$host_source" >"$E_DELETE_LOG.host-source"
printf '%s\n' "$selected_repo" >"$E_DELETE_LOG.selected"
printf '%s\n' "$selected_source" >"$E_DELETE_LOG.selection-source"
[ "$E_DELETE_CASE" != merge-failed ] || exit 7
printf '%s\n' "$selected_repo" >"$E_DELETE_LOG.merged-$selected_marker"
case "$E_DELETE_CASE" in
  already-missing) git --git-dir="$selected_origin" update-ref -d "$E_DELETE_REF" "$E_DELETE_HEAD" ;;
  changed) git --git-dir="$selected_origin" update-ref "$E_DELETE_REF" "$E_DELETE_ALT" "$E_DELETE_HEAD" ;;
esac
GH
  # finish.sh cleanup が呼ぶ gh stub（MERGED の PR 情報と merged/open 一覧を返す）
  cat >"$e_dir/cleanup-bin/gh" <<'GH'
#!/usr/bin/env bash
set -eu
case "${1:-} ${2:-}" in
  'pr view')
    jq -cn --arg head "$E_DELETE_BRANCH" --arg oid "$E_DELETE_HEAD" \
      '{state:"MERGED",headRefName:$head,baseRefName:"develop",title:"feat: fixture head",isCrossRepository:false,headRefOid:$oid}'
    ;;
  'pr list')
    case "$*" in
      *'--state merged'*)
        jq -cn --arg head "$E_DELETE_BRANCH" --arg oid "$E_DELETE_HEAD" \
          '[{headRefName:$head,headRefOid:$oid,isCrossRepository:false,baseRefName:"develop"}]'
        ;;
      *'--state open'*) printf '[]\n' ;;
      *) echo "fixture cleanup gh: unexpected list args: $*" >&2; exit 96 ;;
    esac
    ;;
  *) echo "fixture cleanup gh: unexpected args: $*" >&2; exit 96 ;;
esac
GH
  # git push が receive-pack を起動する直前（ls-remote 照合を通過した後）に同名 ref を別 OID へ進める。
  # --force-with-lease を外した退行ではこのケースで別 OID が消えて赤になる。
  cat >"$e_dir/bin/receive-pack" <<'RECEIVE'
#!/usr/bin/env bash
set -eu
if [ "${E_DELETE_CASE:-}" = lease-race ] && [ ! -f "$E_DELETE_LOG.transport" ]; then
  env -u GIT_DIR -u GIT_WORK_TREE git --git-dir="$E_DELETE_ORIGIN" update-ref "$E_DELETE_REF" "$E_DELETE_ALT" "$E_DELETE_HEAD"
  printf '%s\n' "$E_DELETE_HEAD $E_DELETE_ALT" >"$E_DELETE_LOG.transport"
fi
exec "${E_DELETE_RECEIVE_PACK:?}" "$@"
RECEIVE
  chmod +x "$e_hooks/pre-push" "$e_dir/bin/gh" "$e_dir/cleanup-bin/gh" "$e_dir/bin/receive-pack"
  e_receive_pack="$(git --exec-path)/git-receive-pack"
  [ -x "$e_receive_pack" ] || { bad 'E4 fixture: git-receive-pack を実行できません'; return 0; }
  e_receive_command="$(jq -nr --arg path "$e_dir/bin/receive-pack" '$path | @sh')"
  e_json="$e_dir/pr.json"
  jq --arg ref "$e_branch" --arg head "$e_head" --arg base "$(g -C "$e_work" rev-parse origin/develop)" \
    '.headRefName=$ref | .headRefOid=$head | .baseRefOid=$base | .commits=[{oid:$head,messageHeadline:"feat: fixture head",messageBody:"body"}]' \
    "$TMP/pr.json" >"$e_json"
  (cd "$e_work" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
    bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status pass --mode fast >/dev/null)
  STUB_PR_JSON="$e_json" run_finish "$e_work" precheck "$PRN"
  e_precheck_rc="$RC"
  e_cmd="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c=1; next } /^MERGE_COMMAND_END$/ { c=0 } c')"
  if [ "$e_precheck_rc" -eq 0 ] && has_line "$OUT" 'DELETE_BRANCH_MODE=separate-cleanup' \
    && has_line "$OUT" 'HEAD_HELD_BY=' && has_line "$OUT" 'HEAD_DELETE=merge-cleanup' \
    && has_text "$OUT" "DELETE_BRANCH_NOTE=" && has_text "$OUT" "/merge-cleanup ${PRN}" \
    && [ "$e_cmd" = "gh pr merge ${PRN} --repo 'https://github.com/owner/repo' --squash --match-head-commit ${e_head}" ] \
    && ! has_text "$e_cmd" '--delete-branch' && ! has_text "$e_cmd" 'bash -c' \
    && ! has_text "$e_cmd" '&&' && ! has_text "$e_cmd" 'ff-delete-merged-head'; then
    ok 'E4 fixture: head を別 worktree が持つ回の MERGE_COMMAND は gh pr merge 1 コマンドだけで /merge-cleanup を案内する'
  else
    bad "E4 fixture: 実 precheck の生成が成立しない（rc=${e_precheck_rc}）: ${OUT} / ${ERR}"
    g -C "$e_work" worktree remove --force "$e_dir/held-head" >/dev/null 2>&1 || true
    return 0
  fi

  # 生成した 1 コマンドを GitHub に送らず、PreToolUse の実ガードへ同じ入力として渡す。
  e_payload="$(jq -cn --arg command "$e_cmd" --arg cwd "$e_work" \
    '{tool_name:"Bash",tool_input:{command:$command},cwd:$cwd,hook_event_name:"PreToolUse"}')"
  e_rc=0
  e_result="$(printf '%s' "$e_payload" | _ff_finish_e4_guard "$e_work")" || e_rc=$?
  if [ "$e_rc" -eq 0 ] && [ -z "$e_result" ]; then
    ok 'E4 guard: 実 precheck の gh pr merge 1 コマンドを許可する'
  else
    bad "E4 guard: 生成済みのコマンドを停止した（rc=${e_rc}）: ${e_result}"
  fi
  # 生成コマンドに git 書き込み連鎖が無いため、同じヘルパへ git 書き込み連鎖の負対照を渡してガードの起動自体を確かめる。
  e_rc=0
  e_result="$(jq -cn --arg command "${e_cmd} && git push origin :refs/heads/x" --arg cwd "$e_work" \
    '{tool_name:"Bash",tool_input:{command:$command},cwd:$cwd,hook_event_name:"PreToolUse"}' \
    | _ff_finish_e4_guard "$e_work" FF_GIT_WRITE_CHAIN_AWK=false)" || e_rc=$?
  if [ "$e_rc" -eq 0 ] && printf '%s' "$e_result" | jq -e \
    '.hookSpecificOutput | .permissionDecision == "deny" and (.permissionDecisionReason | contains("git-write-chain-unavailable"))' >/dev/null; then
    ok 'E4 guard liveness: git 書き込み連鎖の負対照で走査器が失敗すると判定不能の deny を返す'
  else
    bad "E4 guard liveness: 走査器の失敗がガードの拒否に届かない（rc=${e_rc}）: ${e_result}"
  fi

  # マージ（MERGE_COMMAND そのまま実行）→ /merge-cleanup（finish.sh cleanup）の連続フローを実 Git で測る。
  # expected: head OID 一致で lease 付き削除 / changed: cleanup 前の別 OID 更新を事前照合で保全 /
  # lease-race: ls-remote 通過後〜push 広告前の更新を実 Git の --force-with-lease で拒否して保全 /
  # already-missing: push せず成功 / merge-failed: ref 不変
  e_cases='expected changed lease-race already-missing merge-failed'
  for e_case in $e_cases; do
    e_rows=$((e_rows + 1))
    e_log="$e_dir/$e_case"
    e_output="$e_log.output"
    e_cleanup_out="$e_log.cleanup"
    rm -f "$e_log.transport"
    : >"$e_log.push"; : >"$e_log.refs"; : >"$e_log.gh"
    g --git-dir="$e_origin" update-ref "$e_ref" "$e_head"
    g --git-dir="$e_decoy_origin" update-ref "$e_ref" "$e_head"
    if [ "$e_case" = lease-race ]; then
      g -C "$e_work" config --local remote.origin.receivepack "$e_receive_command"
    else
      g -C "$e_work" config --local --unset remote.origin.receivepack >/dev/null 2>&1 || true
    fi
    # 各ケースの前に head 保持 worktree を復元（前ケースの cleanup で回収されうる）
    if [ ! -d "$e_dir/held-head" ]; then
      g -C "$e_work" branch -f "$e_branch" "$e_head" >/dev/null
      g -C "$e_work" worktree add -q "$e_dir/held-head" "$e_branch"
    fi
    g -C "$e_work" checkout -q develop
    e_rc=0
    (cd "$e_decoy" && env -u SKIP_SIMPLE_GIT_HOOKS -u HUSKY \
      E_DELETE_CASE="$e_case" E_DELETE_LOG="$e_log" E_DELETE_ORIGIN="$e_origin" \
      E_DELETE_WORK="$e_work" E_DELETE_DECOY_ORIGIN="$e_decoy_origin" E_DELETE_PRN="$PRN" \
      E_DELETE_REF="$e_ref" E_DELETE_HEAD="$e_head" E_DELETE_ALT="$e_alt" \
      PATH="$e_dir/bin:$PATH" LC_ALL=C bash -c "$e_cmd") >"$e_output" 2>&1 || e_rc=$?
    e_expected_rc=0; e_expected_ref=''; e_expected_pushes=0
    case "$e_case" in
      expected) e_expected_pushes=1 ;;
      changed) e_expected_ref="$e_alt" ;;
      lease-race) e_expected_ref="$e_alt"; e_expected_pushes=1 ;;
      already-missing) e_expected_ref='' ;;
      merge-failed) e_expected_rc=7; e_expected_ref="$e_head" ;;
    esac
    if [ "$e_rc" -eq "$e_expected_rc" ] && [ "$(awk 'END {print NR+0}' "$e_log.gh")" -eq 1 ]; then
      ok "E4/$e_case: 生成コマンドの終了コードと gh 呼出数が一致（rc=${e_rc}）"
    else
      bad "E4/$e_case: マージコマンド結果が違う（expected=${e_expected_rc} rc=${e_rc}）: $(cat "$e_output")"
    fi
    if [ "$(cat "$e_log.selected")" = https://github.com/owner/repo ] && [ "$(cat "$e_log.selection-source")" = explicit ] \
      && [ ! -f "$e_log.merged-B" ]; then
      ok "E4/$e_case: merge は生成元 A を明示し、別 checkout B を merge しない"
    else
      bad "E4/$e_case: merge が別 repository を選択した: $(cat "$e_log.selected" "$e_log.selection-source")"
    fi
    if [ "$e_case" != merge-failed ]; then
      e_cleanup_rc=0
      (cd "$e_work" && env -u SKIP_SIMPLE_GIT_HOOKS -u HUSKY \
        -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
        -u FF_DELETE_PUSH_SKIP_HOOKS -u FF_MERGE_CLEANUP_IGNORE_PATHS \
        -u FF_MERGE_CLEANUP_MERGED_PR_LIMIT -u FF_MERGE_CLEANUP_PROTECT_BRANCHES \
        -u FF_MERGE_CLEANUP_PROJECTS_DIR -u FF_MERGE_CLEANUP_TRANSCRIPT_ARCHIVE_DIR \
        -u CLAUDE_CONFIG_DIR \
        HOME="$e_home" FF_MERGE_CLEANUP_TRANSCRIPTS=off \
        FF_DEV_TOOLKIT_STATE_DIR="$e_state_dir" \
        E_DELETE_CASE="$e_case" E_DELETE_LOG="$e_log" E_DELETE_ORIGIN="$e_origin" \
        E_DELETE_REF="$e_ref" E_DELETE_BRANCH="$e_branch" E_DELETE_HEAD="$e_head" E_DELETE_ALT="$e_alt" \
        E_DELETE_RECEIVE_PACK="$e_receive_pack" \
        PATH="$e_dir/cleanup-bin:$PATH" LC_ALL=C bash "$FINISH" cleanup "$PRN") >"$e_cleanup_out" 2>&1 || e_cleanup_rc=$?
      if [ "$e_cleanup_rc" -eq 0 ] && has_line "$(cat "$e_cleanup_out")" "CLEANUP_RC=0"; then
        ok "E4/$e_case: マージ後の /merge-cleanup が完了する（rc=0）"
      else
        bad "E4/$e_case: マージ後の /merge-cleanup が失敗した（rc=${e_cleanup_rc}）: $(cat "$e_cleanup_out")"
      fi
    fi
    e_after="$(g --git-dir="$e_origin" rev-parse --verify "$e_ref" 2>/dev/null || true)"
    e_pushes="$(awk 'END { print NR+0 }' "$e_log.push")"
    if [ "$e_after" = "$e_expected_ref" ] && [ "$e_pushes" = "$e_expected_pushes" ]; then
      ok "E4/$e_case: remote ref と削除 push 回数が期待どおり（push=${e_pushes}）"
    else
      bad "E4/$e_case: ref/push 数が違う（expected_ref=${e_expected_ref} actual=${e_after} pushes=${e_pushes}/${e_expected_pushes}）: $(cat "$e_cleanup_out" 2>/dev/null || true)"
    fi
    if [ "$e_expected_pushes" -eq 1 ]; then
      if [ "$e_case" = lease-race ]; then
        if [ "$(cat "$e_log.push")" = '1|0' ] && [ -s "$e_log.transport" ] && [ ! -s "$e_log.refs" ]; then
          ok "E4b/$e_case: ls-remote 後の ref 更新を実 Git の --force-with-lease が拒否し削除 refspec を送らない"
        else
          bad "E4b/$e_case: lease 拒否の挙動が違う: push=$(cat "$e_log.push") transport=$(cat "$e_log.transport" 2>/dev/null || true) refs=$(cat "$e_log.refs")"
        fi
      elif [ "$(cat "$e_log.push")" = '1|0' ] \
        && has_text "$(cat "$e_log.refs")" "0000000000000000000000000000000000000000 $e_ref $e_head"; then
        ok "E4b/$e_case: /merge-cleanup の削除 push に hook 抑止 env と削除対象 ref/リモート OID が実 Git へ届く"
      else
        bad "E4b/$e_case: env または削除対象が違う: $(cat "$e_log.push" "$e_log.refs")"
      fi
    fi
    if [ "$e_case" = changed ] || [ "$e_case" = lease-race ]; then
      if has_text "$(cat "$e_cleanup_out")" "skipped_lease_rejected"; then
        ok "E4/$e_case: 別 OID へ進んだ head を /merge-cleanup が保全し skipped_lease_rejected を報告する"
      else
        bad "E4/$e_case: 保全の報告が無い: $(cat "$e_cleanup_out")"
      fi
    fi
    if [ "$(g --git-dir="$e_decoy_origin" rev-parse --verify "$e_ref")" = "$e_head" ]; then
      ok "E4/$e_case: 別 checkout の origin は同名 ref を保全する"
    else
      bad "E4/$e_case: 別 checkout の origin の同名 ref を変更した"
    fi
  done
  g -C "$e_work" config --local --unset remote.origin.receivepack >/dev/null 2>&1 || true
  if [ "$e_rows" -eq 5 ]; then
    ok 'E4 matrix: 5 ケース（expected/changed/lease-race/already-missing/merge-failed）を実行した'
  else
    bad "E4 matrix: 実行数が違う（${e_rows}/5）"
  fi

  # MCP merge 後に直接実行する finish-delete-merged-head.sh の最小回帰（埋め込みではなく直接起動契約）。
  for e_direct_case in expected already-missing preserved-different-oid lease-race query-failed; do
    e_direct_rows=$((e_direct_rows + 1))
    e_log="$e_dir/direct-$e_direct_case"
    rm -f "$e_log.transport"
    : >"$e_log.push"; : >"$e_log.refs"
    g --git-dir="$e_origin" update-ref "$e_ref" "$e_head"
    case "$e_direct_case" in
      already-missing) g --git-dir="$e_origin" update-ref -d "$e_ref" "$e_head" ;;
      preserved-different-oid) g --git-dir="$e_origin" update-ref "$e_ref" "$e_alt" "$e_head" ;;
      query-failed) mv "$e_origin" "$e_origin.away" ;;
    esac
    if [ "$e_direct_case" = lease-race ]; then
      g -C "$e_work" config --local remote.origin.receivepack "$e_receive_command"
    else
      g -C "$e_work" config --local --unset remote.origin.receivepack >/dev/null 2>&1 || true
    fi
    e_direct_rc=0
    e_direct_out="$(env -u SKIP_SIMPLE_GIT_HOOKS -u HUSKY -u FF_MERGE_CLEANUP_PROTECT_BRANCHES \
      E_DELETE_CASE="$e_direct_case" E_DELETE_LOG="$e_log" E_DELETE_ORIGIN="$e_origin" \
      E_DELETE_REF="$e_ref" E_DELETE_HEAD="$e_head" E_DELETE_ALT="$e_alt" \
      E_DELETE_RECEIVE_PACK="$e_receive_pack" \
      LC_ALL=C bash "$PLUGIN_ROOT/scripts/lib/finish-delete-merged-head.sh" "$e_work" "$e_branch" "$e_head" 2>&1)" || e_direct_rc=$?
    [ ! -d "$e_origin.away" ] || mv "$e_origin.away" "$e_origin"
    e_after="$(g --git-dir="$e_origin" rev-parse --verify "$e_ref" 2>/dev/null || true)"
    e_pushes="$(awk 'END { print NR+0 }' "$e_log.push")"
    case "$e_direct_case" in
      expected)
        if [ "$e_direct_rc" -eq 0 ] && has_line "$e_direct_out" 'HEAD_DELETE_RESULT=deleted' \
          && [ -z "$e_after" ] && [ "$e_pushes" -eq 1 ] && [ "$(cat "$e_log.push")" = '1|0' ]; then
          ok 'E4d/expected: finish-delete-merged-head.sh 直接起動が hook 抑止 env 付きで削除する'
        else
          bad "E4d/expected: 直接削除が違う（rc=${e_direct_rc} after=${e_after} push=$(cat "$e_log.push")）: ${e_direct_out}"
        fi
        ;;
      already-missing)
        if [ "$e_direct_rc" -eq 0 ] && has_line "$e_direct_out" 'HEAD_DELETE_RESULT=already-missing' \
          && [ -z "$e_after" ] && [ "$e_pushes" -eq 0 ]; then
          ok 'E4d/already-missing: 不在 ref は push せず already-missing を返す'
        else
          bad "E4d/already-missing: 不在扱いが違う（rc=${e_direct_rc} pushes=${e_pushes}）: ${e_direct_out}"
        fi
        ;;
      preserved-different-oid)
        if [ "$e_direct_rc" -eq 0 ] && has_line "$e_direct_out" 'HEAD_DELETE_RESULT=preserved-different-oid' \
          && [ "$e_after" = "$e_alt" ] && [ "$e_pushes" -eq 0 ]; then
          ok 'E4d/preserved-different-oid: 別 OID の ref は push せず保全する'
        else
          bad "E4d/preserved-different-oid: 別 OID 保全が違う（rc=${e_direct_rc} after=${e_after} pushes=${e_pushes}）: ${e_direct_out}"
        fi
        ;;
      lease-race)
        if [ "$e_direct_rc" -eq 0 ] && has_line "$e_direct_out" 'HEAD_DELETE_RESULT=preserved-different-oid' \
          && [ "$e_after" = "$e_alt" ] && [ "$e_pushes" -eq 1 ] && [ -s "$e_log.transport" ] && [ ! -s "$e_log.refs" ]; then
          ok 'E4d/lease-race: ls-remote 後の更新を --force-with-lease で拒否し preserved-different-oid で保全する'
        else
          bad "E4d/lease-race: 直接起動の lease 拒否が違う（rc=${e_direct_rc} after=${e_after} pushes=${e_pushes}）: ${e_direct_out}"
        fi
        ;;
      query-failed)
        if [ "$e_direct_rc" -eq 1 ] && ! has_text "$e_direct_out" 'HEAD_DELETE_RESULT=' \
          && [ "$e_after" = "$e_head" ] && [ "$e_pushes" -eq 0 ]; then
          ok 'E4d/query-failed: 照会失敗は rc 1 で停止し ref を消さない'
        else
          bad "E4d/query-failed: 照会失敗の扱いが違う（rc=${e_direct_rc} after=${e_after} pushes=${e_pushes}）: ${e_direct_out}"
        fi
        ;;
    esac
  done
  g -C "$e_work" config --local --unset remote.origin.receivepack >/dev/null 2>&1 || true
  if [ "$e_direct_rows" -eq 5 ]; then
    ok 'E4d matrix: MCP merge 用直接起動の 5 ケースを実行した'
  else
    bad "E4d matrix: 直接起動ケースが欠けた（${e_direct_rows}/5）"
  fi

  # 別 host の同じ owner/repo・PR 番号・head OID の B があっても、A の生成物は A の merge に限る。
  # --subject/--body 有無と、cwd/GH_REPO/GH_HOST の別 repository 選択を独立に測る。
  if [ ! -d "$e_dir/held-head" ]; then
    g -C "$e_work" branch -f "$e_branch" "$e_head" >/dev/null
    g -C "$e_work" worktree add -q "$e_dir/held-head" "$e_branch"
  fi
  g -C "$e_work" checkout -q --detach "$e_head"
  (cd "$e_work" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
    bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status pass --mode fast >/dev/null)
  for e_message in plain message; do
    g --git-dir="$e_origin" update-ref "$e_ref" "$e_head"
    g --git-dir="$e_decoy_origin" update-ref "$e_ref" "$e_head"
    if [ "$e_message" = message ]; then
      STUB_PR_JSON="$e_json" run_finish "$e_work" precheck "$PRN" --subject 'chore: approved message' --body "Closes #${PRN}"
    else
      STUB_PR_JSON="$e_json" run_finish "$e_work" precheck "$PRN"
    fi
    e_cmd="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c=1; next } /^MERGE_COMMAND_END$/ { c=0 } c')"
    if [ "$RC" -ne 0 ] || [ -z "$e_cmd" ] || has_text "$e_cmd" 'bash -c'; then
      bad "E4c/$e_message: A の 1 コマンド生成が成立しない（rc=${RC}）: ${e_cmd}"
      continue
    fi
    for e_context in cwd env host; do
      e_pin_rows=$((e_pin_rows + 1))
      e_run_cwd="$e_decoy"; e_inherited_repo=''; e_inherited_host=''
      if [ "$e_context" = env ]; then e_run_cwd="$e_work"; e_inherited_repo=https://mirror.example.test/owner/repo; fi
      if [ "$e_context" = host ]; then e_run_cwd="$e_work"; e_inherited_host=mirror.example.test; e_host_rows=$((e_host_rows + 1)); fi
      e_log="$e_dir/pin-$e_message-$e_context"
      g --git-dir="$e_origin" update-ref "$e_ref" "$e_head"
      g --git-dir="$e_decoy_origin" update-ref "$e_ref" "$e_head"
      e_rc=0
      (cd "$e_run_cwd" && env -u SKIP_SIMPLE_GIT_HOOKS -u HUSKY \
        GH_REPO="$e_inherited_repo" GH_HOST="$e_inherited_host" E_DELETE_CASE=expected E_DELETE_LOG="$e_log" E_DELETE_ORIGIN="$e_origin" \
        E_DELETE_WORK="$e_work" E_DELETE_DECOY_ORIGIN="$e_decoy_origin" E_DELETE_PRN="$PRN" \
        E_DELETE_REF="$e_ref" E_DELETE_HEAD="$e_head" E_DELETE_ALT="$e_alt" \
        PATH="$e_dir/bin:$PATH" LC_ALL=C bash -c "$e_cmd") >"$e_log.output" 2>&1 || e_rc=$?
      if [ "$e_rc" -eq 0 ] && [ "$(cat "$e_log.selected")" = https://github.com/owner/repo ] \
        && [ "$(cat "$e_log.selection-source")" = explicit ] \
        && [ "$(cat "$e_log.merged-A")" = https://github.com/owner/repo ] && [ ! -f "$e_log.merged-B" ]; then
        ok "E4c/$e_message/$e_context: 生成元 A だけを merge し、同番号・同 OID の B は merge しない"
      else
        bad "E4c/$e_message/$e_context: merge の repository が固定されていない（rc=${e_rc} selected=$(cat "$e_log.selected") source=$(cat "$e_log.selection-source")）: $(cat "$e_log.output")"
      fi
      # MERGE_COMMAND 自体は削除を行わないため、A/B どちらの origin も ref が残る（削除は /merge-cleanup の責務）
      if [ "$(g --git-dir="$e_origin" rev-parse --verify "$e_ref")" = "$e_head" ] \
        && [ "$(g --git-dir="$e_decoy_origin" rev-parse --verify "$e_ref")" = "$e_head" ]; then
        ok "E4c/$e_message/$e_context: MERGE_COMMAND 単独実行では ref を直接削除せず B の origin も保全する"
      else
        bad "E4c/$e_message/$e_context: MERGE_COMMAND 単独実行で予期しない ref 変更が起きた"
      fi
    done
  done
  if [ "$e_pin_rows" -eq 6 ]; then
    ok 'E4c matrix: メッセージ有無×cwd/env/host の6組を実行した'
  else
    bad "E4c matrix: repository 固定のケースが欠けた（${e_pin_rows}/6）"
  fi
  if [ "$e_host_rows" -eq 2 ]; then
    ok 'E4c host: GH_HOST の2組を実行した（旧4組だけで緑にしない）'
  else
    bad "E4c host: host のケースが欠けた（${e_host_rows}/2）"
  fi
  g -C "$e_work" worktree remove --force "$e_dir/held-head" >/dev/null 2>&1 || true
}

_ff_finish_precheck_guards() {
  local guard_lib="$ROOT/scripts/lib/finish-precheck.sh" guard_kind guard_rows=0
  cp "$guard_lib" "$TMP/precheck.saved"
  for guard_kind in missing empty incomplete; do
    guard_rows=$((guard_rows + 1))
    cp "$TMP/precheck.saved" "$guard_lib"
    case "$guard_kind" in
      missing) rm "$guard_lib" ;;
      empty) : >"$guard_lib" ;;
      incomplete) sed 's/^_finish_precheck_loaded=1$/_finish_precheck_loaded=0/' "$TMP/precheck.saved" >"$guard_lib" ;;
    esac
    : >"$STUB_LOG"
    run_finish "$WORK" precheck "$PRN"
    if [ "$RC" -eq 2 ] && [ ! -s "$STUB_LOG" ] && ! has_text "$OUT" MERGE_COMMAND_BEGIN \
      && has_text "$ERR" '復帰:'; then
      ok "S11/$guard_kind: precheck 構成ファイルの不在・空・不完全を gh より前に rc2 で止める"
    else
      bad "S11/$guard_kind: 読込み不成立が停止しない（rc=${RC}）: ${OUT} / ${ERR}"
    fi
  done
  cp "$TMP/precheck.saved" "$guard_lib"
  if [ "$guard_rows" -eq 3 ]; then
    ok 'S11 matrix: 構成ファイルの異常3ケースを実行した'
  else
    bad "S11 matrix: 異常ケースが欠けた（${guard_rows}/3）"
  fi
}

_ff_finish_repository_url_guards() {
  local url_case url_rows=0 url_json="$TMP/repo-url.json"
  write_pr_json "Closes #${PRN}" '[]'
  for url_case in missing empty null type host path query; do
    url_rows=$((url_rows + 1))
    case "$url_case" in
      missing) printf '%s\n' '{"nameWithOwner":"owner/repo"}' >"$url_json" ;;
      empty) printf '%s\n' '{"nameWithOwner":"owner/repo","url":""}' >"$url_json" ;;
      null) printf '%s\n' '{"nameWithOwner":"owner/repo","url":null}' >"$url_json" ;;
      type) printf '%s\n' '{"nameWithOwner":"owner/repo","url":17}' >"$url_json" ;;
      host) printf '%s\n' '{"nameWithOwner":"owner/repo","url":"https:///owner/repo"}' >"$url_json" ;;
      path) printf '%s\n' '{"nameWithOwner":"owner/repo","url":"https://github.com/other/repo"}' >"$url_json" ;;
      query) printf '%s\n' '{"nameWithOwner":"owner/repo","url":"https://github.com/owner/repo?x=1"}' >"$url_json" ;;
    esac
    STUB_REPO_JSON="$url_json" GH_HOST=mirror.example.test run_finish "$WORK" precheck "$PRN"
    if [ "$RC" -eq 2 ] && ! has_text "$OUT" MERGE_COMMAND_BEGIN && ! has_text "$OUT" MERGE_COMMAND_END \
      && has_text "$ERR" 'ホストを含むリポジトリ URL を解決できません'; then
      ok "U1/$url_case: 不正URLをGH_HOSTで補完せずBEGIN前にrc2で止める"
    else
      bad "U1/$url_case: URLの解決不能を止めない（rc=${RC}）: ${OUT} / ${ERR}"
    fi
  done
  if [ "$url_rows" -eq 7 ]; then
    ok 'U1 matrix: URL missing/empty/null/type/host/path/query の7組を実行した'
  else
    bad "U1 matrix: URL検査のケースが欠けた（${url_rows}/7）"
  fi
}
