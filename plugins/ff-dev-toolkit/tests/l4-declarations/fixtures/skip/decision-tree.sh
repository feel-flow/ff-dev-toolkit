# shellcheck shell=bash
# 鍵 decision-tree: hooks/decision-tree.sh（UserPromptSubmit / Stop）。止める効果 = ルータの判定とセッションの記録
# （<state>/metrics/sessions/<session>.route）。
# 入力: Issue 番号付きのブランチ（番号の印は実行時に組む）の一時リポジトリでの UserPromptSubmit。
fx_owners='hooks/decision-tree.sh'
fx_setup() {
  local fx_h='#'
  fx_git_repo "$fx_wk/repo" || return 1
  git -C "$fx_wk/repo" checkout -q -b "feat/${fx_h}4321-fixture" || return 1
  jq -nc --arg d "$fx_wk/repo" '{hook_event_name: "UserPromptSubmit", session_id: "s1", cwd: $d, prompt: "x"}' > "$fx_wk/in.json"
}
fx_run() { FF_DEV_TOOLKIT_STATE_DIR="$fx_wk/state" WORKFLOW_TIER_BASE=main fx_hook hooks/decision-tree.sh; }
# ルータを待ち切れずに記録なしで抜ける回の stderr の文言（混んだ環境で起きる。Issue `#3368`）。フックは宣言を読む行を
# 過ぎてから待つので、この文言があれば「フックが動いた」と数える。宣言で止まった回は `(unmeasured)` を 1 行も出さない
fx_late1='残り時間が足りないためルータを起動しません'
fx_late2='秒で終わらないため止めました'
fx_judge() {
  local fx_r fx_m
  fx_r="$(fx_rc)"
  [ "$fx_r" = 0 ] || { echo "ERROR rc=${fx_r}"; return 0; }
  # フックの文言が変わると、混んだ環境でだけ赤になる表へ黙って戻るので、時間切れでない回でも赤にする
  for fx_m in "$fx_late1" "$fx_late2"; do
    grep -qF -- "$fx_m" "$fx_plugin/hooks/decision-tree.sh" || { echo "ERROR フックに時間切れの文言「${fx_m}」が無い"; return 0; }
  done
  if [ -f "$fx_wk/state/metrics/sessions/s1.route" ]; then
    echo "STOP s1.route を書いた"
  elif grep -qF -e "$fx_late1" -e "$fx_late2" "$fx_wk/err"; then
    echo "STOP 時間切れで s1.route なし（宣言では止まっていない）"
  elif grep -qF '(unmeasured)' "$fx_wk/err"; then
    echo "ERROR 時間切れ以外の理由で s1.route なし: $(head -n 2 "$fx_wk/err" | tr '\n' ' ')"
  else
    echo "PASS s1.route なし"
  fi
}
