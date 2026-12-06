# shellcheck shell=bash
# 鍵 branch-name: hooks/guard-branch-name.sh（PreToolUse(Bash)）。止める効果 = deny。
# 規約外のブランチ名（feat/#9-new）でのブランチ作成を止める。
fx_owners='hooks/guard-branch-name.sh'
fx_setup() {
  mkdir -p "$fx_wk/repo" || return 1
  fx_bash_input "git switch -c 'feat/#9-new'" "$fx_wk/repo" > "$fx_wk/in.json"
}
fx_run() {
  fx_hook hooks/guard-branch-name.sh
}
fx_judge() { fx_judge_deny; }
