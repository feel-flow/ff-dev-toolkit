# shellcheck shell=bash
# pipefail-inherited: verify.sh が source する

echo ""
echo "== case 43: node --test の reporter 未固定を横断で検出する =="

# `node --test` の既定 reporter は stdout が TTY かどうかで変わり（TTY=spec / pipe=TAP）、
# しかも Node の版で既定が動く。出力を文字列照合する検査はこの差でそのまま壊れ、「手元で
# 緑・CI で赤」と「CI で偽の緑」の両方が成立する。既定が spec の環境では pin を外す変異が
# 緑になるため**振る舞いテストでは回帰ガードを作れない**（ACE-307-2 と同型）。静的に縛る。
# 実装の正本は tests/lib/node-test-reporter.sh。

NT_LIB="$SCRIPT_DIR/../lib/node-test-reporter.sh"
[ -f "$NT_LIB" ] || { echo "✗ run-all verify: node --test reporter ガードが見つかりません: $NT_LIB" >&2; exit 1; }
# 出力タグは契約（docs/04-quality/TESTING.md）が名前で参照する。実装に実在することを
# fail-closed で確かめてから、下のケースがこの名前をアサートする。
NT_TAG='node-test-unpinned'
/usr/bin/grep -qF -- "$NT_TAG" "$NT_LIB" \
  || { echo "✗ run-all verify: タグ「${NT_TAG}」が ${NT_LIB} に見つかりません（契約名と実装が drift）" >&2; exit 1; }
# shellcheck source=../lib/node-test-reporter.sh
. "$NT_LIB"

# 検出器の自己検証。probe は 2 分割で組み立てる — 1 行に直書きすると、本検査がこのファイル
# 自身を違反として拾う（case 11 と同じ理由）。
NT_CMD='node --test'
NT_Q="'"
NT_PROBE_BAD="${NT_CMD} \"\$dir\"/*.test.mjs"
NT_PROBE_PINNED="${NT_CMD} --test-reporter=spec \"\$dir\"/*.test.mjs"
NT_PROBE_ENV="FF_X=1 ${NT_CMD} \"\$dir\"/*.test.mjs"
NT_PROBE_CAPTURE="out=\"\$(${NT_CMD} \"\$dir\"/x.test.mjs)\""
NT_PROBE_CAPTURE_PINNED="out=\"\$(${NT_CMD} --test-reporter=spec \"\$dir\"/x.test.mjs)\""
NT_PROBE_SEMI="cd \"\$dir\" && ${NT_CMD} x.test.mjs"
NT_PROBE_IF="if ${NT_CMD} x.test.mjs; then :; fi"
NT_PROBE_NODEFLAG="node --experimental-test-coverage --test x.test.mjs"
NT_PROBE_NPX="npx ${NT_CMD} x.test.mjs"
NT_PROBE_VAR="\"\$NODE\" --test x.test.mjs"
NT_PROBE_PIN_QUOTED="${NT_CMD} \"--test-reporter=\$R\" x.test.mjs"
NT_PROBE_PIN_IN_COMMENT="${NT_CMD} x.test.mjs  # TODO --test-reporter=spec"
NT_PROBE_PIN_IN_DQ="${NT_CMD} x.test.mjs || echo \"use --test-reporter=spec\""
NT_PROBE_PIN_IN_SQ="${NT_CMD} x.test.mjs || echo ${NT_Q}use --test-reporter=spec${NT_Q}"
NT_PROBE_WORD_HASH="${NT_CMD} \${files[@]#./} --test-reporter=spec"
# パターン部も NT_CMD から組み立てる。${NT_Q} で引用が切れるため、リテラルで書くと
# この行自体が違反として拾われる（自己言及の永久赤）。
NT_PROBE_PATTERN="N=\"\$(grep -cE ${NT_Q}(^|[^a-z])${NT_CMD}( |\$)${NT_Q} \"\$F\" || true)\""
NT_PROBE_QUOTED="echo \"${NT_CMD} を回す\""
NT_PROBE_ECHO="echo ${NT_CMD} \"\$dir\"/*.test.mjs"
NT_PROBE_COMMENT="# ${NT_CMD} \"\$dir\"/*.test.mjs"
NT_PROBE_CONT="${NT_CMD} \\"
NT_PROBE_CONT="${NT_PROBE_CONT}
  --test-reporter=spec \"\$dir\"/*.test.mjs"
# 最終行がバックスラッシュ継続で終わるファイル（END フラッシュの経路）。
NT_PROBE_EOF="${NT_CMD} x.test.mjs \\"

NT_SELFTEST_OK=1
nt_expect() { # $1: probe / $2: hit|nohit / $3: 成立時の名 / $4: 不成立時の名
  if _nt_out="$(printf '%s\n' "$1" | node_test_scan)"; then
    if [ "$2" = "hit" ]; then
      # タグと開始行番号まで固定する（空/非空だけだと、タグ名を変える退行が緑のまま通る）。
      case "$_nt_out" in
        1:"$NT_TAG":*) ok "$3" ;;
        "") bad "$4"; NT_SELFTEST_OK=0 ;;
        *) bad "$4（出力の形が違う: ${_nt_out%%$'\n'*}）"; NT_SELFTEST_OK=0 ;;
      esac
    else
      if [ -z "$_nt_out" ]; then ok "$3"; else bad "$4"; NT_SELFTEST_OK=0; fi
    fi
  else
    bad "node_test_scan を実行できません（$4）"
    NT_SELFTEST_OK=0
  fi
}

nt_expect "$NT_PROBE_BAD" hit \
  "検出器が reporter 未固定の起動を検出できる（self-test）" \
  "検出器が reporter 未固定の起動を検出できない — 横断検査は空振りするため実行しない"
nt_expect "$NT_PROBE_ENV" hit \
  "検出器が環境変数を前置きした起動も検出できる（self-test）" \
  "検出器が環境変数前置きの起動を取りこぼす（実在する唯一の形がこれだった）"
nt_expect "$NT_PROBE_CAPTURE" hit \
  "検出器が出力を捕捉する起動を検出できる（self-test）" \
  "検出器が出力捕捉の起動を取りこぼす — 捕捉こそ stdout が pipe になる形で、この契約が狙う当のハザード"
nt_expect "$NT_PROBE_SEMI" hit \
  "検出器が行の先頭語でない起動を検出できる（self-test）" \
  "検出器が && 連結の右辺を取りこぼす — 局所ガードより検出力が低い"
nt_expect "$NT_PROBE_IF" hit \
  "検出器が if 条件部の起動を検出できる（self-test）" \
  "検出器が制御構文のキーワードで起動を見失う"
nt_expect "$NT_PROBE_NODEFLAG" hit \
  "検出器が node 側フラグを挟んだ起動を検出できる（self-test）" \
  "検出器が --test の隣接を要求している — フラグ 1 つで pin 要求を回避できる"
nt_expect "$NT_PROBE_NPX" hit \
  "検出器がパッケージランナー経由の起動を検出できる（self-test）" \
  "検出器が npx / pnpm exec 経由を取りこぼす"
nt_expect "$NT_PROBE_VAR" hit \
  "検出器が変数で起動する形を検出できる（self-test）" \
  "検出器が変数経由を取りこぼす — 変数 1 つで pin 要求を回避できる"
nt_expect "$NT_PROBE_PIN_IN_COMMENT" hit \
  "検出器がコメント内の pin 言及を pin と数えない（self-test）" \
  "検出器がコメントの言及を pin と誤認する"
nt_expect "$NT_PROBE_PIN_IN_DQ" hit \
  "検出器が二重引用符内の pin 言及を pin と数えない（self-test）" \
  "検出器が文字列内の言及を pin と誤認する"
nt_expect "$NT_PROBE_PIN_IN_SQ" hit \
  "検出器が単一引用符内の pin 言及を pin と数えない（self-test）" \
  "検出器が文字列内の言及を pin と誤認する"
nt_expect "$NT_PROBE_PINNED" nohit \
  "検出器が pin 済みの起動を誤検出しない（self-test）" \
  "検出器が pin 済みを誤検出する — 直しようのない赤になる"
nt_expect "$NT_PROBE_CAPTURE_PINNED" nohit \
  "検出器が捕捉 + pin 済みを誤検出しない（self-test）" \
  "検出器が捕捉の中の pin を見落とす"
nt_expect "$NT_PROBE_PIN_QUOTED" nohit \
  "検出器が引用符で括った pin を誤検出しない（self-test）" \
  "検出器が伏せた版で pin を判定している — 変数を使った正当な pin が直しようのない赤になる"
nt_expect "$NT_PROBE_WORD_HASH" nohit \
  "検出器が語中の # をコメント開始と数えない（self-test）" \
  "検出器が \${files[@]#./} をコメント開始と読み、その後ろの pin を見失う"
nt_expect "$NT_PROBE_PATTERN" nohit \
  "検出器が置換内のパターン文字列を起動と数えない（self-test）" \
  "検出器が grep のパターン文字列を起動として拾う — 検出器自身を縛る検査が永久に赤くなる"
nt_expect "$NT_PROBE_CONT" nohit \
  "検出器がバックスラッシュ行継続をまたいだ pin を認識する（self-test）" \
  "検出器が行継続で pin を見失う — 折り返して書いた起動が直しようのない赤になる"
nt_expect "$NT_PROBE_QUOTED" nohit \
  "検出器が引用符の中の散文を起動と数えない（self-test）" \
  "検出器が散文を起動と数える — 検出器自身やテストの期待値で永久に赤くなる"
nt_expect "$NT_PROBE_ECHO" nohit \
  "検出器がコマンド語が node でない行を起動と数えない（self-test）" \
  "検出器が echo 経由の言及を起動と数える"
nt_expect "$NT_PROBE_COMMENT" nohit \
  "検出器がコメント行を起動と数えない（self-test）" \
  "検出器がコメントを起動と数える"
# 最終行が継続で終わるファイルは END でフラッシュしないと違反が黙って消える。
if _nt_eof="$(printf '%s\n' "$NT_PROBE_EOF" | node_test_scan)"; then
  case "$_nt_eof" in
    *"$NT_TAG"*) ok "検出器が末尾の行継続を END でフラッシュする（self-test）" ;;
    *) bad "検出器が末尾の行継続をフラッシュしない — ファイル末尾の違反が黙って消える"; NT_SELFTEST_OK=0 ;;
  esac
else
  bad "node_test_scan を実行できません（末尾フラッシュ）"; NT_SELFTEST_OK=0
fi

# batch-scan-regressions:start
# Batch controls exercise the real scanners with a fake tracked roster (no live git
# mutation). Successful batches must inspect the same files; failed batches stay red.
batch_scan_regressions() {
  local fx out rc calls fn mode expected
  fx="$(mktemp -d "${TMPDIR:-/tmp}/ff-batch-scan.XXXXXX")" || { bad "batch scan fixture を作れない"; return; }
  local FIXTURE_BATCH_ROOT="$fx" FIXTURE_BATCH_REAL_AWK
  FIXTURE_BATCH_REAL_AWK="$(command -v awk)"
  local FIXTURE_BATCH_AWK_FAIL="" FIXTURE_BATCH_EMPTY_LIST=0
  local FF_NODE_TEST_GIT="$fx/git-stub" FF_EXIT_CODE_GIT="$fx/git-stub"
  local FF_NODE_TEST_AWK="$fx/awk-stub" FF_EXIT_CODE_AWK="$fx/awk-stub"
  export FIXTURE_BATCH_ROOT FIXTURE_BATCH_REAL_AWK FIXTURE_BATCH_AWK_FAIL FIXTURE_BATCH_EMPTY_LIST
  export FF_NODE_TEST_GIT FF_EXIT_CODE_GIT FF_NODE_TEST_AWK FF_EXIT_CODE_AWK
  cat >"$fx/git-stub" <<'EOF'
#!/usr/bin/env bash
case " $* " in
  *' rev-parse '*) printf '%s\n' "$FIXTURE_BATCH_ROOT" ;;
  *' ls-files '*)
    [ "$FIXTURE_BATCH_EMPTY_LIST" = 0 ] || exit 0
    while IFS= read -r file; do
      case " $* " in *' -z '*) printf '%s\0' "$file" ;; *) printf '%s\n' "$file" ;; esac
    done <"$FIXTURE_BATCH_ROOT/roster"
    ;;
  *) exit 97 ;;
esac
EOF
  cat >"$fx/awk-stub" <<'EOF'
#!/usr/bin/env bash
n=0
for arg in "$@"; do
  case "$arg" in "$FIXTURE_BATCH_ROOT"/*) n=$((n + 1)) ;; esac
done
printf '%s\n' "$n" >>"$FIXTURE_BATCH_ROOT/calls"
case "$FIXTURE_BATCH_AWK_FAIL" in
  always) exit 23 ;;
  batch) [ "$n" -le 1 ] || exit 23 ;;
esac
exec "$FIXTURE_BATCH_REAL_AWK" "$@"
EOF
  chmod +x "$fx/git-stub" "$fx/awk-stub"
  printf '%s\n' a.sh b.sh SKILL.md >"$fx/roster"
  printf ':\n' >"$fx/a.sh"
  printf ':' >"$fx/b.sh"
  printf '%s\n' '```bash' ':' '```' >"$fx/SKILL.md"
  for fn in node_test_check_tracked exit_code_check_tracked; do
    : >"$fx/calls"
    rc=0; out="$($fn "$fx" 2>"$fx/err")" || rc=$?
    calls="$(cat "$fx/calls")"
    if [ "$fn" = node_test_check_tracked ]; then
      expected='NODE_TEST_RESULT=ok SCANNED=2 HITS=0 ERRORS=0 SKIPPED=0'
      mode=2
    else
      expected='EXIT_CODE_RESULT=ok SCANNED=3 HITS=0 ERRORS=0 SKIPPED=0'
      mode=$'2\n1'
    fi
    if [ "$rc" -eq 0 ] && [ "$out" = "$expected" ] && [ "$calls" = "$mode" ]; then
      ok "$fn: 正常な全対象を種別ごとの一括走査で検証（改行なし最終行も含む）"
    else
      bad "$fn: 一括走査の結果・対象件数・起動数が不正: rc=$rc out=[$out] calls=[$calls]"
    fi
    for FIXTURE_BATCH_AWK_FAIL in batch always; do
      rc=0; out="$($fn "$fx" 2>"$fx/err")" || rc=$?
      if [ "$rc" -ne 0 ] && [[ "$out" == *'_RESULT=error_scan '* ]] && [[ "$out" == *'ERRORS=1 '* ]]; then
        ok "$fn: 走査器エラー（${FIXTURE_BATCH_AWK_FAIL}）を個別再走査後も保持"
      else
        bad "$fn: 走査器エラー（${FIXTURE_BATCH_AWK_FAIL}）が消えた: rc=$rc out=[$out]"
      fi
    done
    FIXTURE_BATCH_AWK_FAIL=""
    FIXTURE_BATCH_EMPTY_LIST=1
    : >"$fx/calls"
    rc=0; out="$($fn "$fx" 2>"$fx/err")" || rc=$?
    if [ "$rc" -ne 0 ] && [[ "$out" == *'_RESULT=error_list '* ]] && [ ! -s "$fx/calls" ]; then
      ok "$fn: 空の tracked 一覧は未走査のまま拒否"
    else
      bad "$fn: 空一覧が緑、または stdin を走査した: rc=$rc out=[$out]"
    fi
    FIXTURE_BATCH_EMPTY_LIST=0
  done

  # A following file must not supply a reporter pin or consume a prior file's rc.
  printf '%s\n' 'node --test x \' >"$fx/a.sh"
  : >"$fx/empty.sh"
  printf '%s' '--test-reporter=spec' >"$fx/b.sh"
  rc=0; out="$(node_test_scan "$fx/a.sh" "$fx/empty.sh" "$fx/b.sh")" || rc=$?
  if [ "$rc" -eq 0 ] && [[ "$out" == '1:node-test-unpinned:'* ]]; then
    ok "Node scan: 空ファイルを挟んでも前ファイルの末尾継続を独立して検査"
  else
    bad "Node scan: 次のファイルの pin が前のファイルの違反を隠した: [$out]"
  fi
  printf '%s\n' 'bash tests/run-all.sh' 'rc=$?' 'echo done' >"$fx/a.sh"
  printf '%s' 'exit $rc' >"$fx/b.sh"
  rc=0; out="$(exit_code_scan "$fx/a.sh" "$fx/empty.sh" "$fx/b.sh")" || rc=$?
  if [ "$rc" -eq 0 ] && [[ "$out" == *'gate-exit-dropped:'* ]]; then
    ok "Exit-code scan: 次のファイルは前ファイルが持ち越した rc を消費しない"
  else
    bad "Exit-code scan: ファイル境界で未伝播の rc が隠れた: [$out]"
  fi
  printf '%s\n' 'bash tests/run-all.sh' 'rc=$?' 'exit $rc' >"$fx/a.sh"
  printf '%s' 'echo done' >"$fx/b.sh"
  rc=0; out="$(exit_code_scan "$fx/a.sh" "$fx/empty.sh" "$fx/b.sh")" || rc=$?
  if [ "$rc" -eq 0 ] && [ -z "$out" ]; then
    ok "Exit-code scan: 同一ファイル内で伝播した rc は後続ファイルへ持ち越さない"
  else
    bad "Exit-code scan: 伝播済みの状態がファイル境界を越えた: [$out]"
  fi

  # Force each scanner's hit path and preserve the original filename diagnostics.
  for fn in node_test_check_tracked exit_code_check_tracked; do
    if [ "$fn" = node_test_check_tracked ]; then
      printf '%s' 'node --test x' >"$fx/a.sh"
    else
      printf '%s' 'bash tests/run-all.sh; echo done' >"$fx/a.sh"
    fi
    rc=0; out="$($fn "$fx" 2>"$fx/err")" || rc=$?
    if [ "$rc" -ne 0 ] && [[ "$out" == *'_RESULT=hits '* ]] && grep -F 'a.sh:' "$fx/err" >/dev/null; then
      ok "$fn: 一括検出した違反を個別走査で元ファイルへ帰属させる"
    else
      bad "$fn: 違反の終了コードまたはファイル名が消えた: rc=$rc out=[$out]"
    fi
    printf ':\n' >"$fx/a.sh"
    chmod 000 "$fx/a.sh"
    if [ -r "$fx/a.sh" ]; then
      echo "  ○ skip: $fn の未読 probe は chmod 000 でも読める環境のため未実施"
    else
      rc=0; out="$($fn "$fx" 2>"$fx/err")" || rc=$?
      if [ "$rc" -ne 0 ] && [[ "$out" == *'_RESULT=error_scan '* ]] && grep -F 'a.sh (unreadable)' "$fx/err" >/dev/null; then
        ok "$fn: 読めない対象を一括成功へ混ぜない"
      else
        bad "$fn: 読めない対象の検査が成立しない: rc=$rc out=[$out]"
      fi
    fi
    chmod 644 "$fx/a.sh"
    printf '%s\n' missing.sh >"$fx/roster"
    : >"$fx/calls"
    rc=0; out="$($fn "$fx" 2>"$fx/err")" || rc=$?
    if [ "$rc" -eq 0 ] && [[ "$out" == *'_RESULT=ok SCANNED=0 '*'SKIPPED=1' ]] && [ ! -s "$fx/calls" ]; then
      ok "$fn: 実体の無い対象は未走査を報告し、空配列で stdin を読まない"
    else
      bad "$fn: 欠損対象を走査済みとした: rc=$rc out=[$out]"
    fi
    printf '%s\n' a.sh b.sh SKILL.md >"$fx/roster"
  done
  # Reuse every existing scanner probe to compare exact per-file output with the
  # corresponding batch. This includes malformed endings and stateful rc probes.
  local scanner prefix probe part_rc
  local -a probe_files=()
  for mode in node sh md; do
    probe_files=()
    case "$mode" in
      node) scanner=node_test_scan; prefix=NT_PROBE_ ;;
      sh) scanner=exit_code_scan; prefix=EXITCODE_PROBE_ ;;
      md) scanner=exit_code_scan_bash_blocks; prefix=EXITCODE_PROBE_MD_ ;;
    esac
    : >"$fx/single.out"
    rc=0
    while IFS= read -r probe; do
      case "$mode:$probe" in sh:EXITCODE_PROBE_MD_*) continue ;; esac
      printf '%s\n' "${!probe}" >"$fx/$probe"
      probe_files+=("$fx/$probe")
      part_rc=0
      "$scanner" "$fx/$probe" >>"$fx/single.out" || part_rc=$?
      [ "$part_rc" -eq 0 ] || rc=$part_rc
    done < <(compgen -A variable "$prefix")
    if [ "${#probe_files[@]}" -eq 0 ]; then
      bad "$scanner: 既存 probe 集合が空（比較不成立）"
      continue
    fi
    "$scanner" "${probe_files[@]}" >"$fx/batch.out" || rc=$?
    if [ "$rc" -eq 0 ] && cmp -s "$fx/single.out" "$fx/batch.out"; then
      ok "$scanner: 既存 probe ${#probe_files[@]} 件の単独走査と一括走査の出力が一致"
    else
      bad "$scanner: 既存 probe の単独・一括走査が不一致（rc=${rc}）"
    fi
  done
  rm -rf "$fx"
}
batch_scan_regressions
# batch-scan-regressions:end

if [ "$NT_SELFTEST_OK" -eq 1 ]; then
  NT_REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)" || NT_REPO_ROOT=""
  if [ -z "$NT_REPO_ROOT" ]; then
    bad "リポジトリルートを解決できない（git rev-parse 失敗）— 横断検査を実行できない"
  else
    set +e
    NT_SUMMARY="$(node_test_check_tracked "$NT_REPO_ROOT" 2>/dev/null)"
    set -e
    case "$NT_SUMMARY" in
      NODE_TEST_RESULT=ok\ *)
        NT_SCANNED="$(printf '%s\n' "$NT_SUMMARY" | sed -E 's/.*SCANNED=([0-9]+).*/\1/')"
        # 走査 0 件は「違反 0 件」の根拠にならないし、**下限では対象集合の縮小を捕まえられない**
        # （shebang 判定を落とす変異で 282 → 255 になっても、緩い下限なら通る。実測で生存した）。
        # 対象集合を**独立に数えて一致**を要求する。予測子は tests/shellcheck/scan.sh の
        # SHEBANG_RE と同じ形で、2 つのガードが同じ集合を別定義で持つ drift もここで赤になる。
        NT_EXPECT=0
        while IFS= read -r _nt_f; do
          [ -n "$_nt_f" ] || continue
          [ -f "$NT_REPO_ROOT/$_nt_f" ] || continue
          case "$_nt_f" in
            *.sh) NT_EXPECT=$((NT_EXPECT + 1)); continue ;;
          esac
          _nt_first=""
          IFS= read -r _nt_first < "$NT_REPO_ROOT/$_nt_f" || true
          case "$_nt_first" in
            '#!'*[/\ ]sh|'#!'*[/\ ]sh' '*|'#!'*[/\ ]bash|'#!'*[/\ ]bash' '*|'#!'*[/\ ]dash|'#!'*[/\ ]dash' '*|'#!'*[/\ ]ksh|'#!'*[/\ ]ksh' '*) NT_EXPECT=$((NT_EXPECT + 1)) ;;
          esac
        done < <(git -C "$NT_REPO_ROOT" -c core.quotepath=false ls-files)
        if [ "${NT_SCANNED:-0}" -lt 1 ]; then
          bad "走査対象が 0 件 — 違反 0 件を主張できない"
        elif [ "${NT_SCANNED:-0}" -eq "$NT_EXPECT" ]; then
          ok "tracked shell の node --test はすべて reporter を固定している（${NT_SCANNED} ファイル走査・独立集計と一致）"
        else
          bad "走査対象の件数が独立集計と一致しない（走査 ${NT_SCANNED} / 期待 ${NT_EXPECT}）— 対象集合が黙って縮んでいる"
        fi
        ;;
      NODE_TEST_RESULT=hits\ *)
        bad "reporter を固定しない node --test が混入した"
        node_test_check_tracked "$NT_REPO_ROOT" >/dev/null || true
        ;;
      NODE_TEST_RESULT=error_repo\ *)
        bad "リポジトリルートを解決できない（git rev-parse 失敗）— 横断検査を実行できない"
        ;;
      NODE_TEST_RESULT=error_list\ *)
        bad "検査対象の tracked ファイル一覧を取得できない（git ls-files 失敗/空）— 0 件の主張はできない"
        ;;
      NODE_TEST_RESULT=error_scan\ *)
        bad "走査に失敗したファイルがある — そのファイルの 0 件は主張できない"
        node_test_check_tracked "$NT_REPO_ROOT" >/dev/null || true
        ;;
      *)
        bad "横断検査のサマリーを解釈できない（実際: ${NT_SUMMARY}）"
        ;;
    esac

    # 集約層（scan → all_hits → result=hits → rc=1）と、利用者へ届く stderr を隔離 fixture で
    # 実測する。実リポジトリの ok だけを見る形では、集約を no-op 化する変異が緑のまま通る。
    if ! command -v git >/dev/null 2>&1; then
      echo "  ○ skip: git が無いため横断検査の hits / fail-closed 経路をスキップ（この検査は 1 件も実行していません）"
    else
      _nt_fx="$RUN_WORK/ff-node-test-guard"
      rm -rf "$_nt_fx"; mkdir -p "$_nt_fx"
      printf '%s\n' '#!/usr/bin/env bash' "$NT_PROBE_BAD" > "$_nt_fx/violate.sh"
      _nt_git() { git -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T -c init.defaultBranch=main "$@"; }
      _nt_setup=0
      _nt_git -C "$_nt_fx" init -q . >/dev/null 2>&1 || _nt_setup=1
      _nt_git -C "$_nt_fx" add -A >/dev/null 2>&1 || _nt_setup=1
      _nt_git -C "$_nt_fx" commit -qm fixture >/dev/null 2>&1 || _nt_setup=1
      if [ "$_nt_setup" -ne 0 ]; then
        bad "横断検査 hits 経路の git fixture を作れない（検査が成立していない）"
      else
        set +e
        _nt_err="$(node_test_check_tracked "$_nt_fx" 2>&1 >/dev/null)"
        _nt_sum="$(node_test_check_tracked "$_nt_fx" 2>/dev/null)"
        _nt_rc=$?
        set -e
        case "$_nt_sum" in
          NODE_TEST_RESULT=hits\ *) ok "横断検査は違反入り fixture で hits へ倒れる（集約層）" ;;
          *) bad "横断検査が違反を hits にしない（実際: ${_nt_sum}）— 集約を no-op 化する変異が通る" ;;
        esac
        if [ "$_nt_rc" -ne 0 ]; then ok "横断検査は違反ありで非 0 を返す"; else bad "横断検査が違反ありでも 0 を返す"; fi
        for _nt_needle in "$NT_TAG" '--test-reporter=spec' '照合の有無は静的に決められず'; do
          case "$_nt_err" in
            *"$_nt_needle"*) ok "横断検査の stderr が「${_nt_needle}」を含む" ;;
            *) bad "横断検査の stderr から「${_nt_needle}」が消えている（タグだけでは直し方が伝わらない）" ;;
          esac
        done
        # fail-closed の 3 経路。テストシームが用意されているのに使われていないと、
        # 「0 件」を主張できない状態を素通りさせる変異が緑で通る。
        printf '%s\n' '#!/usr/bin/env bash' 'exit 3' > "$_nt_fx/git-stub"
        chmod +x "$_nt_fx/git-stub"
        set +e
        _nt_s1="$(FF_NODE_TEST_GIT="$_nt_fx/git-stub" node_test_check_tracked "$_nt_fx" 2>/dev/null)"
        printf '%s\n' '#!/usr/bin/env bash' 'exit 9' > "$_nt_fx/awk-stub"
        chmod +x "$_nt_fx/awk-stub"
        _nt_s2="$(FF_NODE_TEST_AWK="$_nt_fx/awk-stub" node_test_check_tracked "$_nt_fx" 2>/dev/null)"
        set -e
        case "$_nt_s1" in
          NODE_TEST_RESULT=error_repo\ *) ok "git が使えない回は error_repo（0 件を主張しない）" ;;
          *) bad "git が使えない回に error_repo を返さない（実際: ${_nt_s1}）" ;;
        esac
        case "$_nt_s2" in
          NODE_TEST_RESULT=error_scan\ *) ok "走査器が壊れている回は error_scan（0 件を主張しない）" ;;
          *) bad "走査器が壊れている回に error_scan を返さない（実際: ${_nt_s2}）" ;;
        esac
        # tracked 一覧が空の回。ここを ok へ倒す変異は「走査 0 件なのに違反 0 件」を主張させる
        # 典型的な fail-open で、実測で生存した経路でもある。
        _nt_empty="$_nt_fx/empty"
        mkdir -p "$_nt_empty"
        _nt_git -C "$_nt_empty" init -q . >/dev/null 2>&1 || true
        set +e
        _nt_s3="$(node_test_check_tracked "$_nt_empty" 2>/dev/null)"
        _nt_rc3=$?
        set -e
        case "$_nt_s3" in
          NODE_TEST_RESULT=error_list\ *) ok "tracked 一覧が空の回は error_list（0 件を主張しない）" ;;
          *) bad "tracked 一覧が空の回に error_list を返さない（実際: ${_nt_s3}）— 走査 0 件で緑になる" ;;
        esac
        if [ "$_nt_rc3" -ne 0 ]; then ok "tracked 一覧が空の回は非 0 を返す"; else bad "tracked 一覧が空でも 0 を返す"; fi
      fi
      rm -rf "$_nt_fx"
    fi
  fi
fi

# suite-cases-end: node-reporter.sh
