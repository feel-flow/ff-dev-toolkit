# shellcheck shell=bash
# 鍵 merge-wrapper: hooks/guard-merge-wrapper.sh（PreToolUse(Bash / GitHub MCP merge_pull_request)）。止める効果 = deny。
# gh は作業ディレクトリの stub。宣言（.github/ff-merge-wrapper.json）を持つリポジトリへの直接 gh pr merge を止める。
fx_owners='hooks/guard-merge-wrapper.sh'
fx_setup() {
  mkdir -p "$fx_wk/bin" "$fx_wk/outside" "$fx_wk/state" || return 1
  cat > "$fx_wk/bin/gh" <<'EOF'
#!/bin/sh
case "$*" in
  *contents/.github/ff-merge-wrapper.json*)
    printf 'HTTP/2 200\r\nContent-Type: application/vnd.github.raw+json\r\n\r\n'
    printf '%s\n' '{"version":1,"wrapper":"scripts/merge-pr.sh","worktree_required":true,"usage":"./scripts/merge-pr.sh","doc":"docs/PR.md"}'
    exit 0
    ;;
esac
printf 'HTTP/2 404\r\n\r\n{"message":"Not Found"}\n'
exit 1
EOF
  chmod +x "$fx_wk/bin/gh" || return 1
  fx_bash_input "gh pr merge --repo acme/guarded 1 --squash" "$fx_wk/outside" > "$fx_wk/in.json"
}
fx_run() {
  PATH="$fx_wk/bin:$PATH" FF_DEV_TOOLKIT_STATE_DIR="$fx_wk/state" fx_hook hooks/guard-merge-wrapper.sh
}
fx_judge() {
  fx_judge_deny_or_late tests/lib/merge-wrapper-scan.sh \
    '秒上限を超えたため merge wrapper 確認を完了できませんでした' 'を使い切ったため merge wrapper 確認を省略しました'
}
