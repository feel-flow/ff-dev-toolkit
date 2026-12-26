#!/usr/bin/env bash
# Sourced by verify.sh; isolated git fixtures exercise precommit-suites.sh (precommit_suites_scan).
# 判定器（種別 F・H・SKILL 容量）と固定表の suite は制御ファイルで振る舞いを変える stub に差し替え、
# 対の selftest 導出（tests/lib/precommit-selftest-pairs.sh）は実物を複写して、
# 判定器の組み立て（種別の振り分け・判定器の結果の取り込み・対の selftest 統合・--run の集計・種別 I の一時 commit）を測る。
run_precommit_suites_cases() {
  local rel='plugins/ff-dev-toolkit/tests' ctl r r2 k n saved_xdg had_xdg=0 refs_before refs_after wt_count
  # shellcheck source=../lib/precommit-suites.sh
  . "$TESTS_DIR/lib/precommit-suites.sh"
  # shellcheck source=../lib/precommit-selftest-pairs.sh
  . "$TESTS_DIR/lib/precommit-selftest-pairs.sh"
  ctl="$TMP/ps-ctl"
  mkdir -p "$ctl" "$TMP/ps-xdg"
  if [ -n "${XDG_CACHE_HOME+x}" ]; then had_xdg=1; saved_xdg="$XDG_CACHE_HOME"; fi
  export XDG_CACHE_HOME="$TMP/ps-xdg"

  ps_reset() { rm -f "$ctl"/*; }

  ps_run() {
    RC=0
    OUT="$(precommit_suites_scan "$@" 2>"$TMP/ps-err")" || RC=$?
    ERR="$(<"$TMP/ps-err")"
  }

  ps_check() { # label cond...
    local label="$1"; shift
    if "$@"; then ok "PS ${label}"; else bad "PS ${label}"; printf '    rc=%s\n    out=[%s]\n    err=[%s]\n' "$RC" "$OUT" "$ERR" >&2; fi
  }

  ps_stub_suite() { # repo name
    mkdir -p "$1/$rel/$2"
    cat >"$1/$rel/$2/verify.sh" <<EOF
#!/usr/bin/env bash
mode=pass
if [ -f '$ctl/suite-$2' ]; then mode="\$(<'$ctl/suite-$2')" || exit 2; fi
echo "$2" >>'$ctl/ran'
echo "$2 \${MallocSpaceEfficient-unset}" >>'$ctl/malloc'
case "\$mode" in
  pass) echo "  ok stub $2"; exit 0 ;;
  fail) echo "  ng stub $2 violation at x.sh:1"; exit 1 ;;
  skip) printf '\342\227\213 skip: stub $2 skipped\n'; exit 0 ;;
  partial) printf '  \342\227\213 skip: stub partial\n'; echo "  ok rest"; exit 0 ;;
  rc2) echo "stub $2 rc2"; exit 2 ;;
  stage) echo probe >stage-probe.txt; git add stage-probe.txt; echo "  ok stub $2 staged"; exit 0 ;;
esac
EOF
    chmod +x "$1/$rel/$2/verify.sh"
  }

  ps_stub_public_layout() { # repo
    mkdir -p "$1/$rel/public-layout"
    cat >"$1/$rel/public-layout/verify.sh" <<EOF
#!/usr/bin/env bash
here="\$(cd "\$(dirname "\$0")/../.." && pwd -P)"
echo "public-layout" >>'$ctl/ran'
{
  echo "suites=\${FF_PUBLIC_LAYOUT_SUITES:-}"
  echo "root=\$here"
  [ -f "\$here/mcp/node_modules/probe" ] && echo "node_modules=yes"
  for s in \${FF_PUBLIC_LAYOUT_SUITES:-}; do
    if awk '/STAGED-MARK/ { f = 1 } END { exit f ? 0 : 1 }' "\$here/tests/\$s/verify.sh"; then echo "snapshot=\$s"; fi
  done
  if awk '/UNSTAGED-MARK/ { f = 1 } END { exit f ? 0 : 1 }' "\$here/tests/alpha/data.tsv" 2>/dev/null; then echo "leak=yes"; fi
} >>'$ctl/pl'
mode=pass
if [ -f '$ctl/suite-public-layout' ]; then mode="\$(<'$ctl/suite-public-layout')" || exit 2; fi
ok_line='✓ public-layout: 合成した公開配置で緑'
red_line='✗ public-layout: 合成した公開配置で suite が赤です'
case "\$mode" in
  pass) echo "\$ok_line"; exit 0 ;;
  fail) echo "\$red_line" >&2; exit 1 ;;
  broken) echo "✗ public-layout: mcp/node_modules がありません（検査不成立）" >&2; exit 1 ;;
  inner-broken) echo "  ✗ inner: 名簿が読めません（検査不成立）"; echo "\$red_line" >&2; exit 1 ;;
  skipped) echo "suites: total=1 run=1 passed=0 failed=0 skipped=1 not-run=0"; echo "\$ok_line"; exit 0 ;;
  noline) echo "public-layout: 何も回さなかった"; exit 0 ;;
  rc2) echo "✗ 判定不能: public-layout: 並走" >&2; exit 2 ;;
esac
EOF
    chmod +x "$1/$rel/public-layout/verify.sh"
  }

  ps_stub_judges() { # repo
    cat >"$1/$rel/lib/skill-byte-guard.sh" <<EOF
skill_byte_scan() {
  echo S >>'$ctl/judge-calls'
  local mode=none
  if [ -f '$ctl/judge-S' ]; then mode="\$(<'$ctl/judge-S')" || return 2; fi
  case "\$mode" in
    none) echo 'skill-byte: none' ;;
    over) echo 'plugins/ff-dev-toolkit/skills/x/SKILL.md: 20001 B > 20000 B' >&2; return 1 ;;
    *) echo 'SKILL容量未検査: stub' >&2; return 2 ;;
  esac
}
EOF
    cat >"$1/$rel/lib/precommit-git-fixture.sh" <<EOF
git_fixture_consumer_scan() {
  echo F >>'$ctl/judge-calls'
  local mode=none
  if [ -f '$ctl/judge-F' ]; then mode="\$(<'$ctl/judge-F')" || return 2; fi
  case "\$mode" in
    none) echo 'git-fixture-isolation: none' ;;
    run) echo 'git-fixture consumer: plugins/ff-dev-toolkit/tests/old/verify.sh'; echo 'git-fixture-isolation: run 1' ;;
    bogus) echo 'unexpected output' ;;
    stage) echo probe >"\$1/judge-probe.txt"; git -C "\$1" add judge-probe.txt; echo 'git-fixture-isolation: none' ;;
    *) echo 'git-fixture 未検査: stub' >&2; return 2 ;;
  esac
}
EOF
    cat >"$1/$rel/lib/precommit-skip-line.sh" <<EOF
skip_line_precommit_scan() {
  echo H >>'$ctl/judge-calls'
  local mode=none
  if [ -f '$ctl/judge-H' ]; then mode="\$(<'$ctl/judge-H')" || return 2; fi
  case "\$mode" in
    none) echo 'skip-line-contract: none' ;;
    run) echo 'skip-line target: plugins/ff-dev-toolkit/tests/old/verify.sh'; echo 'skip-line-contract: run 1' ;;
    *) echo 'skip-line 未検査: stub' >&2; return 2 ;;
  esac
}
EOF
  }

  # 依存の宣言と時間予算の判定 CLI の stub。振る舞いは制御ファイル depends / budget で変える（実物を使うケースは
  # depends-budget-cases.sh）。基線は @default-limit だけなので、既定では変えた suite を測らない
  ps_stub_clis() { # repo
    mkdir -p "$1/$rel/changed-select" "$1/$rel/time-budget"
    cat >"$1/$rel/changed-select/select.sh" <<EOF
echo "\$*" >>'$ctl/depends-calls'
mode=pass
if [ -f '$ctl/depends' ]; then mode="\$(<'$ctl/depends')" || exit 2; fi
case "\$mode" in
  pass) echo 'changed-select check: declared=3 violations=0'; exit 0 ;;
  violation) echo '✗ alpha: 宣言に無い参照: x.sh'; echo 'changed-select check: declared=3 violations=1'; exit 1 ;;
  empty) echo 'changed-select check: declared=0 violations=0'; exit 0 ;;
  noline) exit 0 ;;
  inconsistent) echo 'changed-select check: declared=3 violations=1'; exit 0 ;;
  crash) echo 'awk: crashed' >&2; exit 1 ;;
  stage)
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "\$(<'$ctl/depends-repo')" && echo probe >stage-probe.txt && git add stage-probe.txt || exit 2
    echo 'changed-select check: declared=3 violations=0'; exit 0 ;;
  undetermined) echo 'select.sh check: 判定不能' >&2; exit 2 ;;
esac
EOF
    cat >"$1/$rel/time-budget/budget.sh" <<EOF
echo "\$*" >>'$ctl/budget-calls'
cat >'$ctl/budget-in'
echo "judge \${MallocSpaceEfficient-unset}" >>'$ctl/malloc'
n="\$(awk 'END { print NR }' '$ctl/budget-in')"
mode=pass
if [ -f '$ctl/budget' ]; then mode="\$(<'$ctl/budget')" || exit 2; fi
case "\$mode" in
  pass) echo "time-budget: judged=\$n over=0 unmeasured=0 calibration=1ms ref=1ms"; exit 0 ;;
  over) echo "✗ 時間予算: stub over" >&2; echo "time-budget: judged=\$n over=1 unmeasured=0 calibration=1ms ref=1ms"; exit 1 ;;
  short) echo "time-budget: judged=\$((n - 1)) over=0 unmeasured=0 calibration=1ms ref=1ms"; exit 0 ;;
  noline) exit 0 ;;
  unmeasured) echo "time-budget: judged=\$n over=0 unmeasured=1 calibration=1ms ref=1ms"; exit 2 ;;
  undetermined) echo '✗ 時間予算: stub undetermined' >&2; exit 2 ;;
esac
EOF
    printf '@calibration-ms\t147\n@default-limit\t180\n' >"$1/$rel/time-budget/baseline.tsv"
  }

  ps_workflow() { # repo body-of-list
    mkdir -p "$1/oss/ff-dev-toolkit/.github/workflows"
    printf 'jobs:\n  run:\n    steps:\n      - run: |\n          EXCLUDED_SSOT_SUITES="%s"\n          for e in $EXCLUDED_SSOT_SUITES; do :; done\n' "$2" \
      >"$1/oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml"
  }

  # ps_build NAME [ssot|public|broken]: 固定表の suite・判定器・公開配置の部品を持つ fixture
  ps_build() {
    local repo layout="${2:-ssot}" n
    repo="$(new_repo "ps-$1")" || return 1
    mkdir -p "$repo/$rel/lib" "$repo/plugins/ff-dev-toolkit/scripts/lib" "$repo/plugins/ff-dev-toolkit/mcp/node_modules" \
      "$repo/plugins/ff-dev-toolkit/hooks" "$repo/plugins/ff-dev-toolkit/skills/x" "$repo/changelog.d"
    cp "$TESTS_DIR/../scripts/lib/wsl-notice.sh" "$repo/plugins/ff-dev-toolkit/scripts/lib/"
    cp "$TESTS_DIR/lib/precommit-selftest-pairs.sh" "$repo/$rel/lib/"
    ps_stub_judges "$repo"
    ps_stub_clis "$repo"
    while read -r k n; do
      if [ "$n" = public-layout ]; then ps_stub_public_layout "$repo"; else ps_stub_suite "$repo" "$n"; fi
    done <<EOF
$(precommit_suites_table)
EOF
    ps_stub_suite "$repo" alpha
    ps_stub_suite "$repo" beta
    printf '1\n' >"$repo/$rel/alpha/data.tsv"
    printf '# helper: comment only\n' >"$repo/$rel/alpha/helper.sh"
    printf '{}\n' >"$repo/plugins/ff-dev-toolkit/mcp/package.json"
    printf 'node_modules/\n' >"$repo/plugins/ff-dev-toolkit/mcp/.gitignore"
    : >"$repo/plugins/ff-dev-toolkit/mcp/node_modules/probe"
    printf '# x\n' >"$repo/plugins/ff-dev-toolkit/skills/x/SKILL.md"
    printf '# readme\n' >"$repo/changelog.d/README.md"
    case "$layout" in
      ssot)
        mkdir -p "$repo/scripts" "$repo/docs"
        printf '#!/usr/bin/env bash\n' >"$repo/scripts/sync-dev-toolkit-to-public.sh"
        printf '# docs\n' >"$repo/docs/README.md"
        ps_workflow "$repo" 'public-layout beta' ;;
      broken)
        mkdir -p "$repo/docs"; printf '# docs\n' >"$repo/docs/README.md" ;;
    esac
    git -C "$repo" add -A
    git -C "$repo" commit -qm baseline
    printf '%s' "$repo"
  }

  # stub が参照する ctl はこの実行に共通。既定レイアウトだけを再利用する。
  ps_build seed >/dev/null
  ps_new() {
    if [ "${2:-ssot}" = ssot ]; then copy_fixture ps-seed "ps-$1"; else ps_build "$@"; fi
  }

  ps_suite_line() { # kinds suite
    printf 'precommit-suite: %s %s/%s/verify.sh' "$1" "$rel" "$2"
  }

  # ---- PS1（AC1）: hooks/*.sh と既存 tests/<名>/verify.sh → B・C・J の 6 suite を含める ----
  ps_reset
  r="$(ps_new ac1)"
  printf '#!/usr/bin/env bash\necho hook\n' >"$r/plugins/ff-dev-toolkit/hooks/new.sh"
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '1. hooks/*.sh と tests/<名>/verify.sh → B・C・J の 6 suite を一覧に含める' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line B sync-forbidden-patterns)" && has_line "$OUT" "$(ps_suite_line B skill-count-consistency)" && has_line "$OUT" "$(ps_suite_line J run-all)" && has_line "$OUT" "$(ps_suite_line C repository-test-contracts)" && has_line "$OUT" "$(ps_suite_line C shellcheck)" && has_line "$OUT" "$(ps_suite_line C shellcheck-part2)"'
  ps_check '1b. 既存 suite の修正（M）だけでは G を足さない' eval '! has_text "$OUT" "precommit-suite: G "'
  ps_check '1c. 公開除外名簿に無い suite のコメント以外の変更は I（public-layout）を足し suite 名を渡す' eval \
    'has_line "$OUT" "$(ps_suite_line I public-layout)" && has_text "$OUT" "public-layout suites: alpha（"'
  ps_check '1d. 一覧は回した数ではなく当たった suite 数を出す（run 7）' has_line "$OUT" 'precommit-suites: run 7'

  ps_reset
  r="$(ps_new shell-outside-plugin)"
  printf '#!/usr/bin/env bash\necho outside\n' >"$r/outside.sh"
  git -C "$r" add outside.sh
  echo fail >"$ctl/suite-repository-test-contracts"
  ps_run "$r" --run
  ps_check '1e. プラグイン外の shell だけでも横断検査が回り、赤を名指す' eval \
    '[ "$RC" -eq 1 ] && has_line "$OUT" "$(ps_suite_line C repository-test-contracts)" && has_line "$OUT" "precommit-suite result: FAIL rc=1 $rel/repository-test-contracts/verify.sh"'
  ps_check '1e2. プラグイン外の shell だけの --run は C の 3 本を回し、J の run-all は回さない（Issue `#3228`）' eval \
    'grep -qx repository-test-contracts "$ctl/ran" && grep -qx shellcheck "$ctl/ran" && grep -qx shellcheck-part2 "$ctl/ran" && [ "$(wc -l <"$ctl/ran" | tr -d " ")" = 3 ] && ! grep -qx run-all "$ctl/ran" && ! has_text "$OUT" "$rel/run-all/verify.sh"'

  # 種別 J の境界（Issue `#3228`）: 接頭辞が似た外のパス・途中に現れるパス・他プラグイン・oss/・直下の scripts/ は J に当てない。
  # 否定だけで緑にしないよう、同じ回に C の 3 行と件数（run 3）を要求する
  ps_reset
  r="$(ps_new shell-outside-boundary)"
  mkdir -p "$r/plugins/ff-dev-toolkit-x" "$r/plugins/feelflow-design-guidelines/scripts" "$r/oss/ff-dev-toolkit" "$r/scripts" \
    "$r/x/plugins/ff-dev-toolkit"
  for k in plugins/ff-dev-toolkit-x/a.sh plugins/feelflow-design-guidelines/scripts/a.sh oss/ff-dev-toolkit/a.sh scripts/a.sh outside.sh \
    x/plugins/ff-dev-toolkit/a.sh; do
    printf '#!/usr/bin/env bash\necho outside\n' >"$r/$k"
  done
  git -C "$r" add -A
  ps_run "$r"
  ps_check '1f. プラグイン ff-dev-toolkit の外の shell だけの一覧は C の 3 本で、J の run-all を含めない（run 3）' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line C repository-test-contracts)" && has_line "$OUT" "$(ps_suite_line C shellcheck)" && has_line "$OUT" "$(ps_suite_line C shellcheck-part2)" && has_line "$OUT" "precommit-suites: run 3" && ! has_text "$OUT" "$rel/run-all/verify.sh"'

  # 種別 J の当たり（Issue `#3228`）: プラグイン ff-dev-toolkit の中の shell は 1 本だけ stage しても J に当たる
  ps_reset
  r="$(ps_new shell-inside-plugin)"
  mkdir -p "$r/plugins/ff-dev-toolkit/skills/x/scripts"
  for k in plugins/ff-dev-toolkit/tests/probe.sh plugins/ff-dev-toolkit/scripts/lib/probe.sh plugins/ff-dev-toolkit/skills/x/scripts/probe.sh; do
    printf '#!/usr/bin/env bash\necho inside\n' >"$r/$k"
    git -C "$r" add -- "$k"
    ps_run "$r"
    ps_check "1g. プラグイン ff-dev-toolkit の中の shell（${k}）は J の run-all と C の 3 本を一覧に含める" eval \
      '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line J run-all)" && has_line "$OUT" "$(ps_suite_line C repository-test-contracts)" && has_line "$OUT" "$(ps_suite_line C shellcheck)" && has_line "$OUT" "$(ps_suite_line C shellcheck-part2)"'
    git -C "$r" rm -q --cached -- "$k"; rm -f "$r/$k"
  done

  # 種別 J はプラグインの中の *.sh 以外（設定・fixture）と、外へ移した削除側も数える（Issue `#3228`）。
  # C に当たらない回（*.sh が無い回）は従来どおり J も当てない
  ps_reset
  printf '#!/usr/bin/env bash\necho outside\n' >"$r/outside.sh"
  printf '[user]\n\tuseConfigOnly = true\n' >"$r/$rel/lib/probe.gitconfig"
  git -C "$r" add -- outside.sh "$rel/lib/probe.gitconfig"
  ps_run "$r"
  ps_check '1h. 外の shell とプラグインの中の *.sh 以外を一緒に stage した回は J の run-all を含める' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line J run-all)" && has_line "$OUT" "$(ps_suite_line C shellcheck)" && has_line "$OUT" "$(ps_suite_line C shellcheck-part2)"'
  git -C "$r" rm -q --cached -- outside.sh; rm -f "$r/outside.sh"
  ps_run "$r"
  ps_check '1h2. プラグインの中の *.sh 以外だけの回は C も J も当てない（B は当てる）' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line B sync-forbidden-patterns)" && ! has_text "$OUT" "precommit-suite: C " && ! has_text "$OUT" "precommit-suite: J "'
  git -C "$r" rm -q --cached -- "$rel/lib/probe.gitconfig"; rm -f "$r/$rel/lib/probe.gitconfig"
  mkdir -p "$r/scripts"
  git -C "$r" mv plugins/ff-dev-toolkit/scripts/lib/wsl-notice.sh scripts/wsl-notice.sh
  ps_run "$r"
  ps_check '1h3. プラグインの中の shell を外へ移した回（--no-renames で D と A）は J の run-all を含める' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line J run-all)" && has_line "$OUT" "$(ps_suite_line C repository-test-contracts)"'
  git -C "$r" reset -q --hard
  # 種別変更（T）は ACDMR に入らない。プラグインの中の staged が T だけの回でも J を当てることを固定する（レビュー 2 巡目）
  printf '#!/usr/bin/env bash\necho outside\n' >"$r/outside.sh"
  rm -f "$r/plugins/ff-dev-toolkit/scripts/lib/wsl-notice.sh"
  ln -s ../../../../outside.sh "$r/plugins/ff-dev-toolkit/scripts/lib/wsl-notice.sh"
  git -C "$r" add -- outside.sh plugins/ff-dev-toolkit/scripts/lib/wsl-notice.sh
  ps_run "$r"
  ps_check '1h4. 外の shell とプラグインの中の種別変更（T。symlink への置き換え）を一緒に stage した回は J の run-all を含める' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line J run-all)" && has_line "$OUT" "$(ps_suite_line C shellcheck)" && has_line "$OUT" "$(ps_suite_line C shellcheck-part2)"'
  git -C "$r" reset -q --hard; rm -f "$r/outside.sh"

  # ---- PS2（AC2）: staged が空 → 対象なし、削除だけの回に回す判定器は評価する ----
  ps_reset
  r="$(ps_new ac2)"
  ps_run "$r"
  ps_check '2. staged が空なら「対象なし」' eval '[ "$RC" -eq 0 ] && has_line "$OUT" "precommit-suites: none（対象なし）"'
  ps_check '2b. staged が空でも SKILL 容量・fixture consumer・skip 理由行の判定器を呼ぶ' eval \
    '[ "$(tr "\n" " " <"$ctl/judge-calls")" = "S F H " ] && has_line "$OUT" "skill-byte: none" && has_line "$OUT" "git-fixture-isolation: none" && has_line "$OUT" "skip-line-contract: none"'
  ps_reset; echo run >"$ctl/judge-F"
  ps_run "$r"
  ps_check '2c. staged が空でも判定器 F が run なら git-fixture-isolation を一覧に入れる' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line F git-fixture-isolation)" && has_line "$OUT" "precommit-suites: run 1"'
  ps_reset; echo run >"$ctl/judge-H"
  ps_run "$r"
  ps_check '2d. staged が空でも判定器 H が run なら skip-line-contract を一覧に入れる' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line H skip-line-contract)"'
  ps_reset; echo over >"$ctl/judge-S"
  ps_run "$r"
  ps_check '2e. SKILL 本線の容量超過は rc=1（違反）' eval '[ "$RC" -eq 1 ] && has_text "$ERR" "20001 B > 20000 B"'
  ps_reset; echo err >"$ctl/judge-S"
  ps_run "$r"
  ps_check '2f. SKILL 容量を測れない回は rc=2（未検査）' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "SKILL 本線の容量を測れません"'
  ps_reset; echo err >"$ctl/judge-F"
  ps_run "$r"
  ps_check '2g. 判定器 F が rc=2 なら「対象なし」へ倒さず rc=2' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "種別 F を判定できません" && ! has_text "$OUT" "precommit-suites: none" && has_text "$OUT" "precommit-suites: undetermined run 0"'
  ps_reset; echo bogus >"$ctl/judge-F"
  ps_run "$r"
  ps_check '2h. 判定器 F が rc=0 でも run / none の行が無ければ rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "種別 F を判定できません"'
  ps_reset; echo err >"$ctl/judge-H"
  ps_run "$r"
  ps_check '2i. 判定器 H が rc=2 なら rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "種別 H を判定できません"'
  rm -f "$r/$rel/lib/precommit-git-fixture.sh"
  ps_reset
  ps_run "$r"
  ps_check '2j. 判定器の lib が無ければ rc=2（対象なしへ倒さない）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "判定器 plugins/ff-dev-toolkit/tests/lib/precommit-git-fixture.sh がありません"'

  # ---- PS3（AC3）: --run で 1 本でも非 0 / suite 全体の skip → 非 0 で suite を名指す ----
  ps_reset
  r="$(ps_new ac3)"
  printf '#!/usr/bin/env bash\necho hook\n' >"$r/plugins/ff-dev-toolkit/hooks/new.sh"
  git -C "$r" add -A
  echo fail >"$ctl/suite-shellcheck"
  ps_run "$r" --run
  ps_check '3. --run で 1 本が非 0 なら rc=1 でその suite を名指す' eval \
    '[ "$RC" -eq 1 ] && has_line "$OUT" "precommit-suite result: FAIL rc=1 $rel/shellcheck/verify.sh" && has_text "$OUT" "ng stub shellcheck violation at x.sh:1" && has_line "$OUT" "precommit-suite result: PASS $rel/run-all/verify.sh"'
  ps_check '3b. 赤があっても残りの suite も回す（6 本すべて実行）' eval '[ "$(wc -l <"$ctl/ran" | tr -d " ")" = 6 ]'
  ps_reset; echo skip >"$ctl/suite-run-all"
  ps_run "$r" --run
  ps_check '3c. suite 全体の skip（行頭の ○ skip）は rc=2 で「実行できなかった」として名指す' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN suite 全体の skip $rel/run-all/verify.sh" && has_text "$OUT" "precommit-suites: failed 0 not-run 1"'
  ps_reset; echo partial >"$ctl/suite-run-all"
  ps_run "$r" --run
  ps_check '3d. 字下げした部分 skip は終了コードで判定する（PASS）' eval '[ "$RC" -eq 0 ] && has_line "$OUT" "precommit-suites: ok 6"'
  ps_reset; echo partial >"$ctl/suite-run-all"
  OSTYPE=msys ps_run "$r" --run
  ps_check '3d2. MSYS（Git Bash）では字下げした部分 skip も「実行できなかった」（rc=2）' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN suite 全体の skip $rel/run-all/verify.sh"'
  ps_reset; echo rc2 >"$ctl/suite-run-all"
  ps_run "$r" --run
  ps_check '3e. run-all suite の rc=2 は赤ではなく「実行できなかった」' eval \
    '[ "$RC" -eq 2 ] && has_text "$OUT" "precommit-suite result: NOT-RUN 観測を隔離できない" && ! has_text "$OUT" "FAIL"'
  ps_reset; echo rc2 >"$ctl/suite-shellcheck"
  ps_run "$r" --run
  ps_check '3f. run-all 以外の rc=2 は赤（FAIL rc=2）' eval '[ "$RC" -eq 1 ] && has_line "$OUT" "precommit-suite result: FAIL rc=2 $rel/shellcheck/verify.sh"'
  ps_reset; echo fail >"$ctl/suite-shellcheck"; echo skip >"$ctl/suite-run-all"
  ps_run "$r" --run
  ps_check '3g. 赤と skip が混在したら rc=1（両方を名指す）' eval \
    '[ "$RC" -eq 1 ] && has_text "$OUT" "FAIL rc=1 $rel/shellcheck/verify.sh" && has_text "$OUT" "NOT-RUN suite 全体の skip $rel/run-all/verify.sh"'
  ps_reset
  ps_run "$r" --run
  ps_check '3h. 全件 PASS なら rc=0（ok N）' eval '[ "$RC" -eq 0 ] && has_line "$OUT" "precommit-suites: ok 6"'
  ps_reset; echo stage >"$ctl/suite-shellcheck"
  ps_run "$r" --run
  ps_check '3j. 実行中に index が変わったら全件 PASS でも rc=2（未検査）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "実行中に index が変わった" && ! has_line "$OUT" "precommit-suites: ok 6"'
  git -C "$r" rm -q --cached stage-probe.txt; rm -f "$r/stage-probe.txt"
  ps_reset; echo stage >"$ctl/judge-F"
  ps_run "$r" --run
  ps_check '3k. 一覧の収集後（判定器の実行中）の stage も「index が変わった」で拾う（rc=2）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "実行中に index が変わった"'
  git -C "$r" rm -q --cached judge-probe.txt; rm -f "$r/judge-probe.txt"
  rm -f "$r/$rel/shellcheck/verify.sh"
  git -C "$r" add -A
  ps_reset
  ps_run "$r" --run
  ps_check '3i. 名指した suite が無ければ「実行できなかった」（rc=2）' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN suite がありません $rel/shellcheck/verify.sh"'

  # ---- PS4: 手順 6 の一致確認 ----
  ps_reset
  r="$(ps_new wt)"
  printf '#!/usr/bin/env bash\necho hook\n' >"$r/plugins/ff-dev-toolkit/hooks/new.sh"
  git -C "$r" add -A
  printf 'echo unstaged\n' >>"$r/plugins/ff-dev-toolkit/hooks/new.sh"
  ps_run "$r"
  ps_check '4. index と作業ツリーが食い違う staged パスを名指しして rc=2' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "不一致のため判定不能: plugins/ff-dev-toolkit/hooks/new.sh"'
  ps_run "$r" --run
  ps_check '4b. 食い違いがあれば --run は suite を回さない' eval '[ "$RC" -eq 2 ] && [ ! -e "$ctl/ran" ]'

  # ---- PS5: 種別 A / D / E / G の振り分け ----
  ps_reset
  r="$(ps_new kinds)"
  printf '# changed\n' >>"$r/plugins/ff-dev-toolkit/skills/x/SKILL.md"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '5. skills/**/*.md は A と B' eval \
    'has_line "$OUT" "$(ps_suite_line A docs-gates)" && has_line "$OUT" "$(ps_suite_line A plugin-root-contract)" && has_line "$OUT" "$(ps_suite_line A skill-references-existence)" && has_line "$OUT" "$(ps_suite_line B sync-forbidden-patterns)" && ! has_text "$OUT" "precommit-suite: C " && ! has_text "$OUT" "precommit-suite: J " && has_line "$OUT" "precommit-suites: run 5"'
  git -C "$r" reset -q --hard
  git -C "$r" rm -q docs/README.md
  ps_run "$r"
  ps_check '5b. docs/ の削除だけでも D（ACDMR）' eval \
    'has_line "$OUT" "$(ps_suite_line D docs-version-changelog)" && has_line "$OUT" "$(ps_suite_line D docs-frontmatter-repo)"'
  git -C "$r" reset -q --hard
  mkdir -p "$r/.version-claims"; printf 'x\n' >"$r/.version-claims/a.claim"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '5c. .version-claims/** は D' has_line "$OUT" "$(ps_suite_line D docs-version-changelog)"
  git -C "$r" reset -q --hard; git -C "$r" clean -qfd
  printf -- '- x\n' >"$r/changelog.d/1.added.x.md"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '5d. changelog.d の断片は B と E' eval \
    'has_line "$OUT" "$(ps_suite_line B sync-forbidden-patterns)" && has_line "$OUT" "$(ps_suite_line E changelog-fragments)"'
  git -C "$r" reset -q --hard; git -C "$r" clean -qfd
  printf '# more\n' >>"$r/changelog.d/README.md"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '5e. changelog.d/README.md は B だけで E を足さない' eval \
    'has_line "$OUT" "$(ps_suite_line B sync-forbidden-patterns)" && ! has_text "$OUT" "precommit-suite: E "'
  git -C "$r" reset -q --hard
  ps_stub_suite "$r" gamma
  git -C "$r" add -A
  ps_run "$r"
  ps_check '5f. 新規 tests/<名>/verify.sh（A）は G' eval \
    'has_line "$OUT" "$(ps_suite_line G docs-fact-drift)" && has_line "$OUT" "$(ps_suite_line G adapter-env-isolation-selftest)"'

  # ---- PS6: 種別 I の判定 ----
  ps_reset
  r="$(ps_new kind-i)"
  printf '\n# comment only\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6. コメント・空行だけの変更は public-layout を回さない' eval \
    '[ "$RC" -eq 0 ] && ! has_text "$OUT" "precommit-suite: I " && has_text "$OUT" "public-layout comment-only: 1 suite"'
  git -C "$r" reset -q --hard
  printf 'echo changed\n' >>"$r/$rel/beta/verify.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6b. 除外名簿に載った suite だけの変更は public-layout を回さない' eval \
    '[ "$RC" -eq 0 ] && ! has_text "$OUT" "precommit-suite: I " && has_text "$OUT" "public-layout excluded: beta"'
  git -C "$r" reset -q --hard
  printf '2\n' >>"$r/$rel/alpha/data.tsv"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6c. shell 以外（data/*.tsv など）の変更は対象にする' has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard
  printf '\n# heading only\n' >>"$r/$rel/alpha/data.tsv"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6c2. shell 以外は # 行・空行だけの変更でもコメント扱いにしない' has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard
  git -C "$r" rm -q "$rel/alpha/data.tsv"
  ps_run "$r"
  ps_check '6c3. suite 内の shell 以外のファイルの削除だけでも対象にする' has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard
  git -C "$r" rm -q "$rel/alpha/helper.sh"
  ps_run "$r"
  ps_check '6c4. コメントだけの helper（.sh）の削除はコメントだけの変更として扱う' eval \
    '! has_text "$OUT" "precommit-suite: I " && has_text "$OUT" "public-layout comment-only: 1 suite"'
  git -C "$r" reset -q --hard
  printf 'echo lib\n' >"$r/$rel/lib/extra.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6d. tests/lib/ の変更は種別 I の対象にしない' eval '! has_text "$OUT" "precommit-suite: I "'
  git -C "$r" reset -q --hard; git -C "$r" clean -qfd
  git -C "$r" rm -rq "$rel/alpha"
  ps_run "$r"
  ps_check '6e. index に verify.sh が無い（削除した）suite は渡さない' eval \
    '! has_text "$OUT" "precommit-suite: I " && has_text "$OUT" "public-layout skipped: alpha"'
  git -C "$r" reset -q --hard
  sed 's|^#!/usr/bin/env bash$|#!/bin/bash|' "$r/$rel/alpha/verify.sh" >"$TMP/ps-shebang" && cat "$TMP/ps-shebang" >"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6f. 1 行目の #! の変更はコメント扱いにしない' has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add "$rel/alpha/verify.sh"
  git -C "$r" rm -q oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml
  ps_run "$r"
  ps_check '6g. 除外名簿を index から読めなければ rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "除外名簿（EXCLUDED_SSOT_SUITES）を index から読めません"'
  git -C "$r" reset -q --hard
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  printf 'steps:\n  - run: |\n      EXCLUDED_SSOT_SUITES="beta\n' >"$r/oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6h. 除外名簿の引用符が閉じていなければ rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "除外名簿（EXCLUDED_SSOT_SUITES）を読めません"'
  git -C "$r" reset -q --hard
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  ps_workflow "$r" ''
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6i. 除外名簿が 0 件なら rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "除外名簿（EXCLUDED_SSOT_SUITES）を読めません"'
  git -C "$r" reset -q --hard
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  ps_workflow "$r" 'public-layout alpha beta'
  ps_run "$r"
  ps_check '6j. 除外名簿は作業ツリーではなく index から読む' has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard
  cat >"$r/$rel/alpha/fixture-gen.sh" <<'EOF'
#!/usr/bin/env bash
# real comment
cat >out.md <<'MD'
# docs/README.md

body
MD
echo done
EOF
  cat >"$r/$rel/alpha/fixture-gen2.sh" <<'EOF'
#!/usr/bin/env bash
cat >paths.txt <<'123'
# path=docs/example.md
123
EOF
  git -C "$r" add -A
  git -C "$r" commit -qm 'add heredoc helper'
  sed 's|^# docs/README.md$|# oss/ff-dev-toolkit/README.md|' "$r/$rel/alpha/fixture-gen.sh" >"$TMP/ps-heredoc" \
    && cat "$TMP/ps-heredoc" >"$r/$rel/alpha/fixture-gen.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6m. heredoc 本文の # 行（fixture のデータ）の変更はコメント扱いにしない' has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard
  sed 's|^# real comment$|# changed comment|' "$r/$rel/alpha/fixture-gen.sh" >"$TMP/ps-heredoc" \
    && cat "$TMP/ps-heredoc" >"$r/$rel/alpha/fixture-gen.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6n. heredoc の外のコメント行だけの変更はコメントだけの変更として扱う' eval \
    '! has_text "$OUT" "precommit-suite: I " && has_text "$OUT" "public-layout comment-only: 1 suite"'
  git -C "$r" reset -q --hard
  sed 's|^# path=docs/example.md$|# path=oss/example.md|' "$r/$rel/alpha/fixture-gen2.sh" >"$TMP/ps-heredoc" \
    && cat "$TMP/ps-heredoc" >"$r/$rel/alpha/fixture-gen2.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6m2. 数字で始まる区切り語の heredoc 本文の # 行もコメント扱いにしない' has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  rm -rf "$r/scripts" "$r/docs"
  ps_run "$r"
  ps_check '6o. 同期スクリプトと docs/ が index にあれば作業ツリーに無くても（sparse checkout）種別 I を判定する' \
    has_text "$OUT" 'public-layout suites: alpha（'
  git -C "$r" reset -q --hard

  ps_reset
  r="$(ps_new pub public)"
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6k. 公開 checkout（同期スクリプトも docs/ も無い）では種別 I は適用外' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "public-layout: none（公開 checkout では適用外）" && ! has_text "$OUT" "precommit-suite: I "'
  ps_reset
  r="$(ps_new broken broken)"
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  ps_run "$r"
  ps_check '6l. docs/ があるのに同期スクリプトが無い配置は rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "種別 I を判定できません"'

  # ---- PS7: --run の種別 I は staged を固めた一時 commit の worktree で回す ----
  ps_reset
  r="$(ps_new run-i)"
  refs_before="$(git -C "$r" for-each-ref | wc -l | tr -d ' ')"
  printf 'echo STAGED-MARK\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  # stage しない作業ツリーの内容（一致確認の対象外のパス）が一時 commit へ漏れないことも見る
  printf 'UNSTAGED-MARK\n' >>"$r/$rel/alpha/data.tsv"
  ps_run "$r" --run
  ps_check '7. --run の public-layout は staged の内容を持つ一時 worktree で suite 名を渡して回す' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "precommit-suite result: PASS $rel/public-layout/verify.sh" && has_line "$(cat "$ctl/pl")" "suites=alpha" && has_line "$(cat "$ctl/pl")" "snapshot=alpha" && has_line "$(cat "$ctl/pl")" "node_modules=yes"'
  ps_check '7b. 一時 worktree は作業ツリーとは別の場所（staged の commit 前の検査）' eval \
    '! has_line "$(cat "$ctl/pl")" "root=$(cd "$r/plugins/ff-dev-toolkit" && pwd -P)" && has_text "$(cat "$ctl/pl")" "root=$(cd "$TMP/ps-xdg" && pwd -P)/ff-dev-toolkit/precommit-snapshot."'
  wt_count="$(git -C "$r" worktree list --porcelain | awk '/^worktree / { n++ } END { print n + 0 }')"
  refs_after="$(git -C "$r" for-each-ref | wc -l | tr -d ' ')"
  ps_check '7c. 回した後に一時 worktree を外し、ref も HEAD も動かさない' eval \
    '[ "$wt_count" = 1 ] && [ "$refs_before" = "$refs_after" ] && [ -n "$(git -C "$r" diff --cached --name-only)" ]'
  ps_reset; echo broken >"$ctl/suite-public-layout"
  ps_run "$r" --run
  ps_check '7d. public-layout の検査不成立は赤ではなく「実行できなかった」（rc=2）' eval \
    '[ "$RC" -eq 2 ] && has_text "$OUT" "precommit-suite result: NOT-RUN public-layout の検査不成立"'
  ps_reset; echo fail >"$ctl/suite-public-layout"
  ps_run "$r" --run
  ps_check '7e. public-layout の赤は FAIL（rc=1）' eval '[ "$RC" -eq 1 ] && has_line "$OUT" "precommit-suite result: FAIL rc=1 $rel/public-layout/verify.sh"'
  ps_check '7g. stage していない作業ツリーの内容は一時 commit に入らない（index だけを検査する）' eval '! has_line "$(cat "$ctl/pl")" "leak=yes"'
  ps_reset
  git -C "$r" config commit.gpgSign true
  git -C "$r" config gpg.program false
  ps_run "$r" --run
  git -C "$r" config --unset commit.gpgSign
  git -C "$r" config --unset gpg.program
  ps_check '7m. commit.gpgSign が有効で署名できない環境でも一時 commit を作って回す' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "precommit-suite result: PASS $rel/public-layout/verify.sh"'
  ps_reset; echo inner-broken >"$ctl/suite-public-layout"
  ps_run "$r" --run
  ps_check '7h. 対象 suite が「検査不成立」を出して赤でも、public-layout の赤なら FAIL（rc=1）' eval \
    '[ "$RC" -eq 1 ] && has_line "$OUT" "precommit-suite result: FAIL rc=1 $rel/public-layout/verify.sh"'
  ps_reset; echo skipped >"$ctl/suite-public-layout"
  ps_run "$r" --run
  ps_check '7i. 合成配置で suite 全体が skip した回は「実行できなかった」（rc=2）' eval \
    '[ "$RC" -eq 2 ] && has_text "$OUT" "NOT-RUN 合成配置で suite 全体が skip した（skipped=1）"'
  ps_reset; echo noline >"$ctl/suite-public-layout"
  ps_run "$r" --run
  ps_check '7j. public-layout の完了行が無い回は「実行できなかった」（rc=2）' eval \
    '[ "$RC" -eq 2 ] && has_text "$OUT" "NOT-RUN public-layout の完了行が無い"'
  ps_reset; echo rc2 >"$ctl/suite-public-layout"
  ps_run "$r" --run
  ps_check '7k. public-layout の rc=2 は「実行できなかった」（rc=2）' eval \
    '[ "$RC" -eq 2 ] && has_text "$OUT" "NOT-RUN 並走中の全件ゲートなどで合成配置の run-all.sh が止まった"'
  ps_reset
  r2="$(ps_new run-i2)"
  printf 'echo STAGED-MARK\n' >>"$r2/$rel/alpha/verify.sh"
  ps_stub_suite "$r2" gamma
  printf 'echo STAGED-MARK\n' >>"$r2/$rel/gamma/verify.sh"
  git -C "$r2" add -A
  ps_run "$r2" --run
  ps_check '7l. 対象が 2 suite なら空白区切りで両方を渡し、両方とも一時 commit の内容で回す' eval \
    '[ "$RC" -eq 0 ] && has_line "$(cat "$ctl/pl")" "suites=alpha gamma" && has_line "$(cat "$ctl/pl")" "snapshot=alpha" && has_line "$(cat "$ctl/pl")" "snapshot=gamma"'
  rm -rf "$r/plugins/ff-dev-toolkit/mcp/node_modules"
  ps_reset
  ps_run "$r" --run
  ps_check '7f. mcp/node_modules が無ければ public-layout は「実行できなかった」（npm ci を案内）' eval \
    '[ "$RC" -eq 2 ] && has_text "$OUT" "NOT-RUN mcp/node_modules がありません（npm ci --prefix"'

  # ---- PS8: 入口の境界 ----
  ps_run "$r" --bogus
  ps_check '8. 不明な引数は rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "不明な引数: --bogus"'
  mkdir -p "$TMP/ps-not-repo"
  ps_run "$TMP/ps-not-repo"
  ps_check '8b. リポジトリ外は rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "リポジトリルートを取得できません"'
  r="$(new_repo ps-consumer)"
  ps_run "$r"
  ps_check '8c. plugins/ff-dev-toolkit/tests を持たないリポジトリは対象なし' eval '[ "$RC" -eq 0 ] && has_text "$OUT" "precommit-suites: none（"'
  r="$(ps_new table-gap)"
  printf 'echo changed\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add -A
  RC=0
  OUT="$( precommit_suites_table() { printf '%s\n' 'A docs-gates' 'Z new-suite'; }; precommit_suites_scan "$r" 2>"$TMP/ps-err" )" || RC=$?
  ERR="$(cat "$TMP/ps-err")"
  ps_check '8d. 固定表の写しに判定の無い種別があれば rc=2 で名指す' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "種別 Z の判定がありません"'
  ps_reset
  r="$(ps_new conflict)"
  git -C "$r" checkout -q -b side
  # 衝突させるファイルは追跡ファイルが残るディレクトリへ置く（master へ戻ると空になった dir を git が消す）
  printf 'side\n' >"$r/plugins/ff-dev-toolkit/skills/x/c.md"; git -C "$r" add -A; git -C "$r" commit -qm side
  git -C "$r" checkout -q master
  printf 'main\n' >"$r/plugins/ff-dev-toolkit/skills/x/c.md"; git -C "$r" add -A; git -C "$r" commit -qm main
  git -C "$r" merge -q side >/dev/null 2>&1 || true
  ps_run "$r"
  ps_check '8e. 未解決の衝突は rc=2' eval '[ "$RC" -eq 2 ] && has_text "$ERR" "未解決の衝突があります: plugins/ff-dev-toolkit/skills/x/c.md"'

  # ---- PS9（Issue `#3194`）: 対の selftest を precommit_suites_scan の一覧・--run へ統合 ----
  ps_reset
  r="$(ps_new selftest-pair)"
  # consumer（実件数を出力）と対の selftest（期待件数を照合）を commit 済みの状態から consumer だけを変更・stage
  # 実在 suite と衝突しない合成名（rsh-fixture / rsh-fixture-selftest）を使う
  mkdir -p "$r/$rel/rsh-fixture" "$r/$rel/rsh-fixture-selftest"
  cat >"$r/$rel/rsh-fixture/verify.sh" <<'EOF'
#!/usr/bin/env bash
echo "checks=159"
exit 0
EOF
  cat >"$r/$rel/rsh-fixture-selftest/verify.sh" <<EOF
#!/usr/bin/env bash
echo "rsh-fixture-selftest" >>'$ctl/ran'
mode="\$(cat '$ctl/suite-rsh-selftest' 2>/dev/null || echo match)"
if [ "\$mode" = partial ]; then
  printf '  \342\227\213 skip: partial selftest skip\n'
  exit 0
elif [ "\$mode" = crlf_skip ]; then
  printf '  \342\227\213 skip\r\n'
  exit 0
elif [ "\$mode" = stderr_skip ]; then
  printf 'checking...'
  printf '  \342\227\213 skip: stderr fixture\n' >&2
  exit 0
elif [ "\$mode" = selfedit ]; then
  printf '# modified during run\n' >>'$r/$rel/rsh-fixture-selftest/verify.sh'
  exit 0
fi
actual="\$(bash '$r/$rel/rsh-fixture/verify.sh')"
if [ "\$actual" = "checks=159" ]; then
  echo "  ok expected 159"
  exit 0
fi
echo "  ng expected checks=159 got \$actual" >&2
exit 1
EOF
  chmod +x "$r/$rel/rsh-fixture/verify.sh" "$r/$rel/rsh-fixture-selftest/verify.sh"
  git -C "$r" add -A
  git -C "$r" commit -qm 'add consumer and selftest pair'

  # AC1: consumer だけを stage → 一覧に precommit-suite: selftest ... が含まれる
  cat >"$r/$rel/rsh-fixture/verify.sh" <<'EOF'
#!/usr/bin/env bash
echo "checks=162"
exit 0
EOF
  git -C "$r" add "$rel/rsh-fixture/verify.sh"
  ps_run "$r"
  ps_check '9a. 対の selftest を持つ consumer だけ stage → 一覧の precommit-suite: に対の selftest を含める' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line selftest rsh-fixture-selftest)" && has_line "$OUT" "precommit-suites: run 8"'

  # AC2: 期待件数ずれ（159 vs 162）→ --run で precommit-suite result: FAIL かつ rc=1
  ps_reset
  ps_run "$r" --run
  ps_check '9b. 期待件数がずれた対の selftest は --run で FAIL になり rc=1' eval \
    '[ "$RC" -eq 1 ] && has_line "$OUT" "precommit-suite result: FAIL rc=1 $rel/rsh-fixture-selftest/verify.sh" && has_text "$OUT" "expected checks=159 got checks=162"'

  # 9b4: 先行 suite の実行中に consumer の作業ツリーが期待件数（159）へ書き換わっても偽の PASS にしない
  cat >"$r/$rel/sync-forbidden-patterns/verify.sh" <<EOF
#!/usr/bin/env bash
printf '#!/usr/bin/env bash\necho "checks=159"\nexit 0\n' >'$r/$rel/rsh-fixture/verify.sh'
exit 0
EOF
  chmod +x "$r/$rel/sync-forbidden-patterns/verify.sh"
  ps_reset
  ps_run "$r" --run
  ps_check '9b4. 先行 suite 実行中に staged consumer が作業ツリーで変わったら対を NOT-RUN・rc=2（偽の PASS にしない）' eval \
    '[ "$RC" -eq 2 ] && has_text "$OUT" "precommit-suite result: NOT-RUN 実行前に対または staged 対象が作業ツリーで変更された $rel/rsh-fixture-selftest/verify.sh" && ! has_line "$OUT" "precommit-suite result: PASS $rel/rsh-fixture-selftest/verify.sh"'
  git -C "$r" checkout -- "$rel/sync-forbidden-patterns/verify.sh"
  cat >"$r/$rel/rsh-fixture/verify.sh" <<'EOF'
#!/usr/bin/env bash
: unchanged
echo "checks=159"
exit 0
EOF
  git -C "$r" add "$rel/rsh-fixture/verify.sh"

  # 対照: consumer の実件数と selftest の期待件数が一致する版では PASS・rc=0
  ps_reset
  ps_run "$r" --run
  ps_check '9b2. 期待件数が一致する対の selftest は --run で PASS・rc=0（ok 8）' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "precommit-suite result: PASS $rel/rsh-fixture-selftest/verify.sh" && has_line "$OUT" "precommit-suites: ok 8"'

  # 対の selftest のインデント付き部分 SKIP（LF / CRLF / stdout 改行なし+stderr / MSYS）はすべて NOT-RUN・rc=2
  ps_reset; echo partial >"$ctl/suite-rsh-selftest"
  ps_run "$r" --run
  ps_check '9b3. 対の selftest の部分 SKIP（字下げ ○ skip）は NOT-RUN・rc=2' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN selftest に skip が含まれる $rel/rsh-fixture-selftest/verify.sh"'
  ps_reset; echo partial >"$ctl/suite-rsh-selftest"
  OSTYPE=msys ps_run "$r" --run
  ps_check '9b3b. MSYS でも対の selftest の部分 SKIP は selftest 固有の NOT-RUN・rc=2' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN selftest に skip が含まれる $rel/rsh-fixture-selftest/verify.sh"'
  ps_reset; echo crlf_skip >"$ctl/suite-rsh-selftest"
  ps_run "$r" --run
  ps_check '9b3c. 対の selftest の CRLF 終端 SKIP は NOT-RUN・rc=2' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN selftest に skip が含まれる $rel/rsh-fixture-selftest/verify.sh"'
  ps_reset; echo stderr_skip >"$ctl/suite-rsh-selftest"
  ps_run "$r" --run
  ps_check '9b3d. 対の selftest の stdout 改行なし + stderr SKIP も別ストリーム検査で NOT-RUN・rc=2' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN selftest に skip が含まれる $rel/rsh-fixture-selftest/verify.sh"'

  # 9b5: 対の selftest 実行中に対ファイル自身が変更されたら NOT-RUN・rc=2
  ps_reset; echo selfedit >"$ctl/suite-rsh-selftest"
  ps_run "$r" --run
  ps_check '9b5. 対の selftest 実行中に対ファイル自身が変わったら NOT-RUN・rc=2' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN 実行中に対または staged 対象が変更された $rel/rsh-fixture-selftest/verify.sh"'
  git -C "$r" checkout -- "$rel/rsh-fixture-selftest/verify.sh"

  # 9b6: ログの skip 判定（_precommit_log_has_skip）が rc=2 で失敗しても PASS へ素通ししない
  ps_reset
  RC=0
  OUT="$( _precommit_log_has_skip() { return 2; }; precommit_suites_scan "$r" --run 2>"$TMP/ps-err" )" || RC=$?
  ERR="$(cat "$TMP/ps-err")"
  ps_check '9b6. ログの skip 判定失敗（rc=2）は PASS にせず NOT-RUN・rc=2' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN ログの skip 判定に失敗（rc=2） $rel/rsh-fixture-selftest/verify.sh" && ! has_line "$OUT" "precommit-suite result: PASS $rel/rsh-fixture-selftest/verify.sh"'

  # AC3: 対の selftest を持たない suite（alpha）だけ stage → 対は出力に出ず既存 A〜J（run 7）は不変
  git -C "$r" reset -q --hard
  printf 'echo no-pair\n' >>"$r/$rel/alpha/verify.sh"
  git -C "$r" add "$rel/alpha/verify.sh"
  ps_reset
  ps_run "$r"
  ps_check '9c. 対の selftest を持たない suite だけ stage → 対は出ず既存種別 A〜J（run 7）は不変' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "selftest-pairs: none" && ! has_text "$OUT" "precommit-suite: selftest " && ! has_text "$OUT" "-selftest/verify.sh" && has_line "$OUT" "precommit-suites: run 7"'

  # 重複統合: 種別 G（adapter-env-isolation-selftest）と対の selftest が重なったら G,selftest で 1 回だけ実行
  git -C "$r" reset -q --hard
  ps_stub_suite "$r" adapter-env-isolation
  git -C "$r" add "$rel/adapter-env-isolation/verify.sh"
  ps_reset
  ps_run "$r" --run
  ps_check '9c2. 固定表 G と対の selftest の重複は G,selftest へ統合し 1 回だけ実行する' eval \
    '[ "$RC" -eq 0 ] && has_line "$OUT" "$(ps_suite_line G,selftest adapter-env-isolation-selftest)" && [ "$(grep -cx "adapter-env-isolation-selftest" "$ctl/ran" || true)" -eq 1 ]'

  # 9c3: G,selftest 重複統合時でも部分 SKIP は厳格に NOT-RUN・rc=2
  ps_reset; echo partial >"$ctl/suite-adapter-env-isolation-selftest"
  ps_run "$r" --run
  ps_check '9c3. G,selftest 重複統合時も部分 SKIP は NOT-RUN・rc=2' eval \
    '[ "$RC" -eq 2 ] && has_line "$OUT" "precommit-suite result: NOT-RUN selftest に skip が含まれる $rel/adapter-env-isolation-selftest/verify.sh"'

  # 9c4: シェルメタ文字（b[1]）を含む対の --run でコマンド行が %q クォートされ PASS する
  git -C "$r" reset -q --hard; git -C "$r" clean -qfd
  ps_stub_suite "$r" 'b[1]'
  ps_stub_suite "$r" 'b[1]-selftest'
  git -C "$r" add -A
  git -C "$r" commit -qm 'add meta-char pair'
  printf 'echo changed\n' >>"$r/$rel/b[1]/verify.sh"
  git -C "$r" add "$rel/b[1]/verify.sh"
  ps_reset
  ps_run "$r" --run
  ps_check '9c4. メタ文字（b[1]）を含む対はコマンド行を %q クォートして PASS する' eval \
    '[ "$RC" -eq 0 ] && has_text "$OUT" "precommit-suite command: bash plugins/ff-dev-toolkit/tests/b\\[1\\]-selftest/verify.sh" && has_line "$OUT" "precommit-suite result: PASS $rel/b[1]-selftest/verify.sh"'

  # AC4: 対の導出ができない入力（未 stage 編集・未追跡・未 stage 削除・lib 不在・契約外行/..・--raw 取得異常）は rc=2
  git -C "$r" reset -q --hard
  printf 'echo staged-consumer\n' >>"$r/$rel/rsh-fixture/verify.sh"
  git -C "$r" add "$rel/rsh-fixture/verify.sh"
  printf '# unstaged-selftest\n' >>"$r/$rel/rsh-fixture-selftest/verify.sh"
  ps_reset
  ps_run "$r"
  ps_check '9d1. 対の selftest に未 stage 編集があれば rc=2（未検査・対象なしへ倒さない）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "index と一致する対を読めません" && ! has_text "$OUT" "precommit-suites: none"'
  ps_run "$r" --run
  ps_check '9d1b. 対が未 stage 編集のとき --run で未 stage の対を実行して PASS にしない' eval \
    '[ "$RC" -eq 2 ] && ! has_text "$OUT" "precommit-suite result: PASS $rel/rsh-fixture-selftest/verify.sh"'

  git -C "$r" checkout -- "$rel/rsh-fixture-selftest/verify.sh"
  git -C "$r" rm -q --cached "$rel/rsh-fixture-selftest/verify.sh"
  ps_reset
  ps_run "$r"
  ps_check '9d2. 未追跡の対は rc=2（未検査）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "index と一致する対を読めません"'

  git -C "$r" reset -q --hard
  printf 'echo staged-consumer\n' >>"$r/$rel/rsh-fixture/verify.sh"
  git -C "$r" add "$rel/rsh-fixture/verify.sh"
  rm -f "$r/$rel/rsh-fixture-selftest/verify.sh"
  ps_reset
  ps_run "$r"
  ps_check '9d6. index に残る対の未 stage 削除は rc=2（未検査）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "対の verify.sh を読めません" && ! has_text "$OUT" "precommit-suites: none"'
  git -C "$r" checkout -- "$rel/rsh-fixture-selftest/verify.sh"

  rm -f "$r/$rel/lib/precommit-selftest-pairs.sh"
  ps_reset
  ps_run "$r"
  ps_check '9d3. 対導出 lib（precommit-selftest-pairs.sh）不在は rc=2（対象なしへ倒さない）' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "判定器 plugins/ff-dev-toolkit/tests/lib/precommit-selftest-pairs.sh がありません" && ! has_text "$OUT" "precommit-suites: none"'

  cat >"$r/$rel/lib/precommit-selftest-pairs.sh" <<'EOF'
selftest_pairs_list() {
  echo 'selftest-pair: rsh-fixture-selftest'
  echo 'selftest-pairs: run 2'
}
EOF
  ps_reset
  ps_run "$r"
  ps_check '9d4. 対導出 lib の件数不一致（run 2 に対し 1 件）は rc=2' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "対の selftest を判定できません"'

  cat >"$r/$rel/lib/precommit-selftest-pairs.sh" <<'EOF'
selftest_pairs_list() {
  echo 'selftest-pair:rsh-fixture-selftest'
  echo 'selftest-pairs: none'
}
EOF
  ps_reset
  ps_run "$r"
  ps_check '9d7. 契約外行を含む判定器出力は none へ倒さず rc=2' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "対の selftest を判定できません" && ! has_text "$OUT" "precommit-suites: none"'

  cat >"$r/$rel/lib/precommit-selftest-pairs.sh" <<'EOF'
selftest_pairs_list() {
  echo 'selftest-pair: ..'
  echo 'selftest-pairs: run 1'
}
EOF
  ps_reset
  ps_run "$r"
  ps_check '9d7b. 親ディレクトリ参照（..）を含む対名は rc=2' eval \
    '[ "$RC" -eq 2 ] && has_text "$ERR" "対の selftest を判定できません"'

  # 9d5: --name-status は実 git に通し、対の導出（diff --cached --raw）だけに異常を注入して到達を保証
  cp "$TESTS_DIR/lib/precommit-selftest-pairs.sh" "$r/$rel/lib/"
  local real_git fake_git_dir
  real_git="$(command -v git)"
  fake_git_dir="$TMP/ps9-git-bin"
  mkdir -p "$fake_git_dir"
  for k in fail malformed short_oid conflict; do
    {
      printf '#!/usr/bin/env bash\n'
      printf 'has_diff=0; has_raw=0\n'
      printf 'for a in "$@"; do [ "$a" = diff ] && has_diff=1; [ "$a" = --raw ] && has_raw=1; done\n'
      printf 'if [ "$has_diff" -eq 1 ] && [ "$has_raw" -eq 1 ]; then\n'
      case "$k" in
        fail) printf '  exit 128\n' ;;
        malformed) printf '  printf "changed path\\0"; exit 0\n' ;;
        short_oid) printf '  printf ":100644 100644 a b M\\0%s/rsh-fixture/verify.sh\\0"; exit 0\n' "$rel" ;;
        conflict) printf '  printf ":100644 100644 0000000000000000000000000000000000000000 1111111111111111111111111111111111111111 U\\0%s/rsh-fixture/verify.sh\\0"; exit 0\n' "$rel" ;;
      esac
      printf 'fi\nexec "%s" "$@"\n' "$real_git"
    } >"$fake_git_dir/git"
    chmod +x "$fake_git_dir/git"
    ps_reset
    RC=0
    OUT="$(PATH="$fake_git_dir:$PATH" precommit_suites_scan "$r" 2>"$TMP/ps-err")" || RC=$?
    ERR="$(cat "$TMP/ps-err")"
    ps_check "9d5. 対導出（diff --cached --raw）の異常（${k}）は対象なしへ倒さず rc=2" eval \
      '[ "$RC" -eq 2 ] && has_text "$ERR" "selftest 未検査:" && has_text "$ERR" "対の selftest を判定できません" && ! has_text "$OUT" "precommit-suites: none"'
  done

  if [ "$had_xdg" -eq 1 ]; then export XDG_CACHE_HOME="$saved_xdg"; else unset XDG_CACHE_HOME; fi
  PRECOMMIT_SUITES_CASES_REACHED=1
}
