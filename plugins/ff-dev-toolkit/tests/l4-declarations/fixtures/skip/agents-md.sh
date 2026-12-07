# shellcheck shell=bash
# 鍵 agents-md: hooks/check-agents-md.sh（SessionStart）。止める効果 = 通知（systemMessage と
# additionalContext の JSON）。入力: AGENTS.md の無い空リポジトリを repo_root に渡して不在通知の経路を通す。
fx_owners='hooks/check-agents-md.sh'
fx_setup() { mkdir -p "$fx_wk/no-agents-repo" "$fx_wk/home" && fx_session_start; }
fx_run() {
  FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT="$fx_wk/no-agents-repo" FF_DEV_TOOLKIT_AGENTS_MD_HOME="$fx_wk/home" \
    fx_hook hooks/check-agents-md.sh
}
fx_judge() { fx_judge_notice; }
