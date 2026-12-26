#!/usr/bin/env bash
# Sourced by verify.sh after precommit-suites-cases.sh（ps_* の部品を使う）。依存の宣言と時間予算の 2 つの照合を測る。
# D1〜D3 と B1・B2 は判定 CLI の実物（select.sh・budget.sh）を fixture へ写して回す。残りは制御ファイルで振る舞いを
# 変える stub で、呼ぶ条件・未検査への倒し方・集計を測る。
run_depends_budget_cases() {
  local rel='plugins/ff-dev-toolkit/tests' ctl="$TMP/ps-ctl" r k saved_xdg had_xdg=0
  if [ -n "${XDG_CACHE_HOME+x}" ]; then had_xdg=1; saved_xdg="$XDG_CACHE_HOME"; fi
  export XDG_CACHE_HOME="$TMP/ps-xdg"

  # beta は公開配置の除外名簿に載っているので、変えても種別 I が当たらず軽量手順（A・B・C・J・E）に収まる
  db_touch() { printf 'echo changed\n' >>"$1/$rel/${2:-beta}/verify.sh"; git -C "$1" add "$rel/${2:-beta}/verify.sh"; }
  db_limit() { # repo suite limit: 基線へ行を足して stage する
    printf '%s\t%s\n' "$2" "$3" >>"$1/$rel/time-budget/baseline.tsv"; git -C "$1" add "$rel/time-budget/baseline.tsv"
  }
  db_ran() { [ -f "$ctl/ran" ] && grep -qx "$1" "$ctl/ran"; }
  db_reset() { ps_reset; git -C "$r" reset -q --hard; git -C "$r" clean -qfd; }

  # ---- D: 依存の宣言（実物の select.sh） ----
  ps_reset
  r="$(ps_new depends)"
  cp "$TESTS_DIR/changed-select/select.sh" "$r/$rel/changed-select/select.sh"
  printf 'echo a\n' >"$r/plugins/ff-dev-toolkit/scripts/used-a.sh"
  printf 'echo b\n' >"$r/plugins/ff-dev-toolkit/scripts/used-b.sh"
  ps_stub_suite "$r" decl
  # shellcheck disable=SC2016 # fixture へ書く字面
  printf '# run-all-%s: scripts/used-a.sh\nbash "$ROOT/scripts/used-a.sh"\n' depends >>"$r/$rel/decl/verify.sh"
  git -C "$r" add -A; git -C "$r" commit -qm 'declared suite'
  printf ': "$ROOT"\n' >>"$r/$rel/decl/verify.sh"; git -C "$r" add -A
  ps_run "$r"
  ps_check 'D1. 宣言と参照が合う suite の変更は rc=0（無違反の対照）' eval '[ "$RC" -eq 0 ] && has_line "$OUT" "run-all-depends: ok 1"'
  printf 'bash "$ROOT/scripts/used-b.sh"\n' >>"$r/$rel/decl/verify.sh"; git -C "$r" add -A
  ps_run "$r"
  ps_check 'D1b. 宣言に無いファイルを参照すると一覧だけの呼び出しでも rc=1 で、suite 名とパスを名指す' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "✗ decl: 宣言に無い参照: plugins/ff-dev-toolkit/scripts/used-b.sh" && has_text "$OUT" "precommit-suites: violation run "'
  git -C "$r" reset -q --hard
  printf '# run-all-%s: scripts/no-such-file.sh\n' depends >>"$r/$rel/decl/verify.sh"; git -C "$r" add -A
  ps_run "$r"
  ps_check 'D1c. 実体に当たらない余りの宣言も rc=1 で名指す' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "✗ decl: 宣言が実体に当たらない: scripts/no-such-file.sh"'
  git -C "$r" reset -q --hard
  printf '# 似た処理は scripts/used-b.sh にある\n' >>"$r/$rel/decl/verify.sh"; git -C "$r" add -A
  ps_run "$r"
  ps_check 'D2. コメントに実在するファイルの名前を足しただけでも、宣言に無ければ rc=1' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "✗ decl: 宣言に無い参照: plugins/ff-dev-toolkit/scripts/used-b.sh" && has_text "$OUT" "time-budget comment-only: 1 suite"'
  git -C "$r" reset -q --hard
  git -C "$r" rm -q plugins/ff-dev-toolkit/scripts/used-a.sh
  ps_run "$r"
  ps_check 'D3. tests/ の外のファイルを消して宣言が宙に浮いた回も rc=1' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "✗ decl: 宣言が実体に当たらない: scripts/used-a.sh"'

  # 照合の相手は commit される内容（index の写し）。作業ツリーの状態で緑にも赤にもしない
  git -C "$r" reset -q --hard
  printf 'echo c\n' >"$r/plugins/ff-dev-toolkit/scripts/used-c.sh"
  printf '# run-all-%s: scripts/used-c.sh\nbash "$ROOT/scripts/used-c.sh"\n' depends >>"$r/$rel/decl/verify.sh"; git -C "$r" add "$rel/decl/verify.sh"
  ps_run "$r"
  ps_check 'D3b. 宣言したファイルを add し忘れた回は、作業ツリーにあっても rc=1' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "✗ decl: 宣言が実体に当たらない: scripts/used-c.sh"'
  git -C "$r" add -A; git -C "$r" commit -qm 'used-c'
  printf 'bash "$ROOT/scripts/used-b.sh"\n' >>"$r/$rel/decl/verify.sh"; db_touch "$r"
  ps_run "$r"
  ps_check 'D3c. stage していない別の suite の書きかけでは赤にしない' eval '[ "$RC" -eq 0 ] && has_line "$OUT" "run-all-depends: ok 1"'

  # ---- D: 呼ぶ条件と未検査（stub） ----
  ps_reset
  r="$(ps_new depends-wiring)"
  printf '# changed\n' >>"$r/plugins/ff-dev-toolkit/skills/x/SKILL.md"; git -C "$r" add -A
  ps_run "$r"
  ps_check 'D4. tests/ の外の修正（M）だけなら照合を呼ばず、対象なしと出す' eval \
    '[ "$RC" -eq 0 ] && [ ! -e "$ctl/depends-calls" ] && has_text "$OUT" "run-all-depends: none（"'
  printf 'x\n' >"$r/outside.txt"; git -C "$r" add -A
  ps_run "$r"
  ps_check 'D4b. リポジトリのどこかにファイルを足した回は照合を呼ぶ' eval '[ "$RC" -eq 0 ] && [ -s "$ctl/depends-calls" ]'
  db_reset
  printf 'echo x\n' >>"$r/$rel/lib/precommit-skip-line.sh"; git -C "$r" add -A
  ps_run "$r"
  ps_check 'D4c. tests/lib/ の修正だけでも照合を呼ぶ' eval '[ "$RC" -eq 0 ] && [ -s "$ctl/depends-calls" ]'
  db_reset
  printf 'x\n' >"$r/outside.txt"; git -C "$r" add -A
  git -C "$r" update-index --skip-worktree "$rel/changed-select/select.sh"; rm -f "$r/$rel/changed-select/select.sh"
  ps_run "$r"
  ps_check 'D4d. sparse checkout で照合の CLI を展開していない開発元でも、index から照合する' eval \
    '[ "$RC" -eq 0 ] && [ -s "$ctl/depends-calls" ] && has_text "$OUT" "run-all-depends: ok "'
  git -C "$r" update-index --no-skip-worktree "$rel/changed-select/select.sh"
  db_reset; db_touch "$r"
  for k in empty noline inconsistent crash undetermined; do
    ps_reset; echo "$k" >"$ctl/depends"
    ps_run "$r"
    ps_check "D5. 照合が成立しない回（${k}）は違反なしへ倒さず rc=2" eval \
      '[ "$RC" -eq 2 ] && has_text "$ERR" "依存の宣言を照合できません" && has_text "$OUT" "precommit-suites: undetermined run "'
  done
  ps_reset; git -C "$r" rm -q --cached "$rel/changed-select/select.sh"
  ps_run "$r"
  ps_check 'D5b. 照合の CLI が index に無い回は rc=2 で名指す' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "changed-select/select.sh が index にありません"'
  git -C "$r" add "$rel/changed-select/select.sh"
  ps_reset; echo violation >"$ctl/depends"
  ps_run "$r" --run
  ps_check 'D6. --run でも宣言の食い違いは rc=1（固定表の suite が PASS でも）' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "precommit-suites: violation（回した " && db_ran shellcheck'
  ps_reset; echo violation >"$ctl/depends"
  ps_run "$r" --light
  ps_check 'D6b. --light でも宣言の食い違いは rc=1' eval '[ "$RC" -eq 1 ] && has_text "$OUT" "precommit-suites: light violation"'
  ps_reset; printf 'echo unstaged\n' >>"$r/$rel/beta/verify.sh"
  ps_run "$r" --light
  ps_check 'D7. index と作業ツリーが食い違う回は測らず rc=2' eval \
    '[ "$RC" -eq 2 ] && [ ! -e "$ctl/ran" ] && has_text "$ERR" "不一致のため判定不能: $rel/beta/verify.sh"'
  db_reset
  printf 'x\n' >"$r/outside.txt"; git -C "$r" add outside.txt; echo stage >"$ctl/depends"; printf '%s\n' "$r" >"$ctl/depends-repo"
  ps_run "$r" --light
  ps_check 'D8. 固定表にも測定にも当たらない回でも、照合の間に index が変われば「対象なし」にせず rc=2（案内は回したモード）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "実行中に index が変わった" && has_text "$ERR" "stage し直したら --light を回し直す" && ! has_text "$OUT" "precommit-suites: none"'
  r="$(ps_new depends-public public)"
  ps_reset; db_touch "$r"; echo violation >"$ctl/depends"
  ps_run "$r"
  ps_check 'D9. 公開 checkout では、開発元のファイルを指す宣言が実体に当たらないので照合しない' eval \
    '[ "$RC" -eq 0 ] && [ ! -e "$ctl/depends-calls" ] && has_line "$OUT" "run-all-depends: none（公開 checkout では適用外）"'

  # ---- B: 時間予算（実物の budget.sh）。基線の @calibration-ms を振って、超過と上限内を決定的に作る ----
  ps_reset
  r="$(ps_new budget)"
  cp "$TESTS_DIR/time-budget/budget.sh" "$r/$rel/time-budget/budget.sh"
  printf 'for i in 1 2 3 4 5 6 7 8 9 10; do bash -c ":" || exit 1; done\n' >"$r/$rel/beta/busy.sh"
  sed 's|^mode=pass$|mode=pass; bash "$(dirname "$0")/busy.sh"|' "$r/$rel/beta/verify.sh" >"$TMP/db-busy" && cat "$TMP/db-busy" >"$r/$rel/beta/verify.sh"
  printf '@calibration-ms\t99999999\n@default-limit\t180\nbeta\t11\n' >"$r/$rel/time-budget/baseline.tsv"
  git -C "$r" add -A; git -C "$r" commit -qm 'real budget'
  db_touch "$r"
  RC=0
  OUT="$(FF_TIME_BUDGET_CALIBRATION_MS=999999999999 precommit_suites_scan "$r" --light 2>"$TMP/ps-err")" || RC=$?
  ERR="$(<"$TMP/ps-err")"
  ps_check 'B1. 変えた suite が単独の測定で上限を超えると rc=1 で、suite 名・上限・実測を出す（較正の差し替えも効かない）' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "✗ 時間予算: beta が上限 11 秒（基線）を超えました: 実測 " && has_text "$OUT" "time-budget over（全出力: "'
  ps_check 'B1b. 超えた suite は通しの検査と同じく単独で測り直し、待ちは入れない' eval \
    'has_text "$OUT" "time-budget-remeasure: beta " && has_text "$OUT" " tries=2 result=over wait=0s"'
  printf '@calibration-ms\t1\n@default-limit\t180\nbeta\t11\n' >"$r/$rel/time-budget/baseline.tsv"; git -C "$r" add -A
  ps_reset
  ps_run "$r" --light
  ps_check 'B2. 上限内なら rc=0 で、測った本数を出す（無違反の対照）' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "time-budget: ok 1" && has_text "$OUT" "time-budget: judged=1 over=0 " && has_text "$OUT" "precommit-suites: light ok（"'

  # ---- B: 対象の選び方と未検査（stub） ----
  ps_reset
  r="$(ps_new budget-wiring)"
  db_limit "$r" beta 60; db_limit "$r" alpha 61; git -C "$r" commit -qm 'limits'
  db_touch "$r"
  ps_run "$r"
  ps_check 'B3. 一覧だけの呼び出しは測らず、測っていないことと対象の名前を出す' eval \
    '[ "$RC" -eq 0 ] && [ ! -e "$ctl/ran" ] && has_line "$OUT" "time-budget target: beta（上限 60 秒）" && has_text "$OUT" "time-budget: pending 1（"'
  ps_run "$r" --light
  ps_check 'B4. --light は 2 つの照合を回し、固定表の suite は回さない（上限 60 秒ちょうどは測る）' eval \
    '[ "$RC" -eq 0 ] && [ -s "$ctl/depends-calls" ] && db_ran beta && [ "$(wc -l <"$ctl/ran" | tr -d " ")" = 1 ] && has_text "$OUT" "precommit-suites: light ok（依存の宣言と時間予算だけ。時間を測った suite は 1 本。固定表の 6 suite は回していない）"'
  ps_check 'B4b. 測った CPU 時間を suite 名つきで judge へ渡し、基線は index の写し・測り直しは tests の実パス' eval \
    'grep -Eq "^beta	[0-9]+m[0-9.]+s [0-9]+m[0-9.]+s	pass$" "$ctl/budget-in" && grep -q "^judge --baseline .*/baseline --tests-dir $(cd "$r/$rel" && pwd -P)$" "$ctl/budget-calls"'
  ps_reset
  RC=0
  OUT="$(MallocSpaceEfficient=1 precommit_suites_scan "$r" --light 2>"$TMP/ps-err")" || RC=$?
  ERR="$(<"$TMP/ps-err")"
  ps_check 'B4e. awk の CPU 時間を膨らませる MallocSpaceEfficient は、測る suite にも judge にも渡さない' eval \
    '[ "$RC" -eq 0 ] && [ "$(tr "\n" " " <"$ctl/malloc")" = "beta unset judge unset " ]'
  ps_reset
  ps_run "$r" --run
  ps_check 'B4c. --run は 2 つの照合と固定表の suite を両方回す' eval \
    '[ "$RC" -eq 0 ] && [ -s "$ctl/depends-calls" ] && [ -s "$ctl/budget-calls" ] && db_ran beta && db_ran shellcheck && has_line "$OUT" "precommit-suites: ok 6"'
  ps_reset; echo over >"$ctl/budget"
  ps_run "$r" --run
  ps_check 'B4d. --run で時間予算だけが超えた回も rc=1' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "precommit-suites: failed 0 not-run 0 time-budget over（"'
  for k in fail skip; do
    ps_reset; echo "$k" >"$ctl/suite-beta"
    ps_run "$r" --light
    ps_check "B5. 変えた suite が測れない回（${k}）は違反なしにせず rc=2 で名指す" eval \
      '[ "$RC" -eq 2 ] && has_text "$ERR" "beta の時間予算を測れません（" && [ ! -e "$ctl/budget-calls" ] && ! has_text "$OUT" "light ok"'
  done
  ps_reset
  RC=0
  OUT="$( times() { :; }; precommit_suites_scan "$r" --light 2>"$TMP/ps-err" )" || RC=$?
  ERR="$(<"$TMP/ps-err")"
  ps_check 'B5b. CPU 時間を読めない回も rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "beta の時間予算を測れません（CPU 時間を読めない）"'
  for k in short noline unmeasured undetermined; do
    ps_reset; echo "$k" >"$ctl/budget"
    ps_run "$r" --light
    ps_check "B5c. judge が判定しきれない回（${k}）は rc=2" eval '[ "$RC" -eq 2 ] && has_text "$ERR" "時間予算を判定できません（budget.sh judge rc="'
  done
  ps_reset; echo partial >"$ctl/suite-beta"
  OSTYPE=msys ps_run "$r" --light
  ps_check 'B5e. 一部だけ skip した suite は、Git Bash でも測れたものとして扱う（judge と同じ）' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "time-budget: ok 1" && has_text "$OUT" "時間を測った suite は 1 本"'
  ps_reset; printf 'x\n' >"$r/$rel/beta/wip.sh"
  ps_run "$r" --light
  ps_check 'B5f. 測る suite の中に stage していないファイルがある回は、測らずに名指して rc=2' eval \
    '[ "$RC" -eq 2 ] && [ ! -e "$ctl/ran" ] && has_text "$ERR" "beta の時間予算を測れません（suite の中に stage していない変更がある: $rel/beta/wip.sh）"'
  rm -f "$r/$rel/beta/wip.sh"
  ps_reset; printf '# wip\n' >>"$r/$rel/time-budget/budget.sh"
  ps_run "$r" --light
  ps_check 'B5h. 判定の budget.sh に stage していない変更がある回は、測らずに名指して rc=2' eval \
    '[ "$RC" -eq 2 ] && [ ! -e "$ctl/ran" ] && [ ! -e "$ctl/budget-calls" ] && has_text "$ERR" "時間予算の判定 $rel/time-budget/budget.sh に stage していない変更がある"'
  git -C "$r" checkout -q -- "$rel/time-budget/budget.sh"
  ps_reset; echo stage >"$ctl/suite-beta"
  ps_run "$r" --light
  ps_check 'B5d. 測っている間に index が変わった回は rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "実行中に index が変わった"'
  db_reset
  db_limit "$r" docs-gates 60; git -C "$r" commit -qm 'second target'
  db_touch "$r"; db_touch "$r" docs-gates; echo fail >"$ctl/suite-beta"
  ps_run "$r" --run
  ps_check 'B5g. 一部の suite だけ測れなかった回は、残りを判定しても「time-budget: ok」を出さず rc=2' eval \
    '[ "$RC" -eq 2 ] && [ -s "$ctl/budget-calls" ] && ! has_text "$OUT" "time-budget: ok" && has_text "$OUT" "time-budget undetermined（"'
  db_reset
  db_touch "$r" alpha; db_touch "$r" shellcheck
  ps_run "$r" --run
  ps_check 'B6. 上限が 60 秒を超える suite と、行が無く既定の上限になる suite は測らず、名前と通しの検査で判定することを出す' eval \
    '[ "$RC" -eq 0 ] && ! db_ran alpha && [ ! -e "$ctl/budget-calls" ] && has_line "$OUT" "time-budget not measured: alpha（上限 61 秒が、commit 前に測る 60 秒を超える。通しの検査で判定する）" && has_text "$OUT" "time-budget not measured: shellcheck（上限の行が無く、既定の 180 秒が"'
  db_reset
  mkdir -p "$r/plugins/ff-dev-toolkit/hooks"
  printf 'echo hook\n' >"$r/plugins/ff-dev-toolkit/hooks/new.sh"
  printf 'echo lib\n' >"$r/$rel/lib/extra.sh"
  printf '\n# comment only\n' >>"$r/$rel/beta/verify.sh"
  git -C "$r" rm -rq "$rel/alpha"; git -C "$r" add -A
  ps_run "$r" --run
  ps_check 'B7. suite の中身を変えていない回（hook・tests/lib・コメントだけ・削除した suite）は 1 本も測らない' eval \
    '[ "$RC" -eq 0 ] && [ ! -e "$ctl/budget-calls" ] && ! db_ran beta && ! db_ran alpha && has_text "$OUT" "time-budget: none（"'
  db_reset
  printf 'x\n' >"$r/$rel/beta/data.tsv"; git -C "$r" add -A; git -C "$r" commit -qm data
  git -C "$r" rm -q "$rel/beta/data.tsv"
  ps_run "$r" --light
  ps_check 'B7b. suite のファイルを消しただけ（固定表は対象なし）でも測る' eval '[ "$RC" -eq 0 ] && db_ran beta && has_line "$OUT" "time-budget: ok 1"'
  db_reset
  db_touch "$r"; printf 'x\n' >"$r/docs/new.md"; git -C "$r" add -A
  ps_run "$r" --light
  ps_check 'B8. 軽量手順で扱えない種別（D など）がある回の --light は、測らずに rc=2 で --run を案内する' eval \
    '[ "$RC" -eq 2 ] && [ ! -e "$ctl/ran" ] && has_text "$ERR" "軽量手順で扱えない種別がある（D）" && has_text "$ERR" "--run で回す"'
  db_reset
  db_touch "$r"
  printf '@calibration-ms\t147\n@default-limit\t180\n' >"$r/$rel/time-budget/baseline.tsv"
  ps_run "$r" --light
  ps_check 'B9. 上限は stage していない基線ではなく index の基線から引く' eval '[ "$RC" -eq 0 ] && has_line "$OUT" "time-budget target: beta（上限 60 秒）"'
  printf 'beta\t60\n' >"$r/$rel/time-budget/baseline.tsv"; git -C "$r" add -A
  ps_reset
  ps_run "$r" --light
  ps_check 'B9b. @default-limit の無い基線は rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "基線に @default-limit がありません"'
  git -C "$r" rm -qf "$rel/time-budget/baseline.tsv"
  ps_reset
  ps_run "$r" --light
  ps_check 'B9c. 基線が index に無ければ rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "時間予算の基線を index から読めません"'

  if [ "$had_xdg" -eq 1 ]; then export XDG_CACHE_HOME="$saved_xdg"; else unset XDG_CACHE_HOME; fi
  DEPENDS_BUDGET_CASES_REACHED=1
}
