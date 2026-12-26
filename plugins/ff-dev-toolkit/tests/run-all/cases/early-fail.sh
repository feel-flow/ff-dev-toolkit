# shellcheck shell=bash
# RUN_OUT / RUN_RC は source 元の verify.sh の expect_* が読む（このファイル単体では未使用に見える）
# shellcheck disable=SC2034
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# case 63: 速い検査を先に起動し、赤が決まった時点で 1 行知らせる（early-fail:。Issue `#3389`）
#
# verify.sh から source される（ok / bad / expect_* / RUN_OUT / RUN_RC / RUNNER / TESTS_DIR / RUN_WORK を共有）。
# 逐次の回と全文を比べるときに除く行は、parallel.sh（case 30）の _norm_run_out を使う。
# 既定一覧の並列実行でしか名簿が効かないので、case 47 と同じく SCRIPTS などを疑似 suite 6 本へ差し替えた
# 複製ランナーを隔離した一時 git リポジトリへ置いて回す。
#
# 「ほかの検査が走っている間に出る」ことは、時刻ではなく順序で確かめる。登録順の先頭に置いた塞ぎ役が、
# 走行中のゲートのログに赤の行が現れるまで待ち、見えたことと log= の中身を記録してから終わる。
# 塞ぎ役が終わるまでは登録順の本文が 1 本も出ないので、本文と一緒に出す実装では待ち切れになる。

echo ""
echo "== case 63: 速い検査を先に起動し、赤が決まった時点で 1 行知らせる =="

# 63-0: 名簿の名前が登録一覧に実在すること（改名で黙って効かなくなるのを防ぐ）。登録行は行全体の一致で数える
# （部分一致では、コメントアウトした登録行も登録済みに見える）
_ef_list="$(awk '
  /^EARLY_LAUNCH_SUITES=\($/ { on = 1; next }
  on && /^\)$/ { exit }
  on { gsub(/^[[:space:]]*"/, ""); gsub(/"[[:space:]]*$/, ""); if ($0 != "") print }
' "$RUNNER")"
_ef_n=0
_ef_bad=""
for _ef_name in $_ef_list; do
  _ef_n=$((_ef_n + 1))
  [ "$(grep -cxF "    \"\$SCRIPT_DIR/${_ef_name}/verify.sh\"" "$RUNNER")" -eq 1 ] || _ef_bad="${_ef_bad} 未登録:${_ef_name}"
  [ "$(printf '%s\n' "$_ef_list" | grep -cxF -- "$_ef_name")" -eq 1 ] || _ef_bad="${_ef_bad} 重複:${_ef_name}"
  # 鮮度検査は先頭の組で起動するので、ここにあっても効かない
  [ "$(awk '/^FRESHNESS_SUITES=\($/ { on = 1; next } on && /^\)$/ { exit } on { print }' "$RUNNER" \
    | grep -cF "\"${_ef_name}\"")" -eq 0 ] || _ef_bad="${_ef_bad} 鮮度検査と重複:${_ef_name}"
done
if [ "$_ef_n" -ge 2 ] && [ -z "$_ef_bad" ]; then
  ok "63-0: 速い検査の名簿（${_ef_n} 件）はすべて登録一覧にあり、重複も鮮度検査との重なりも無い"
else
  bad "63-0: 速い検査の名簿が空に近いか、効かない名前がある（${_ef_n} 件。${_ef_bad:-不一致なし}）"
fi

_ef_fx="$RUN_WORK/ff-run-all-early-fail"
_ef_st="$_ef_fx/state"
_ef_repo="$_ef_fx/repo"
_ef_plug="$_ef_repo/plugins/ff"
rm -rf "$_ef_fx"
mkdir -p "$_ef_st" "$_ef_plug/docs" "$_ef_plug/scripts" "$_ef_plug/tests/changed-select"

# 名簿から借りる 2 本は、登録順も前回の秒の順も名簿と逆にする（どの順で起動したかを見分けるため）
_ef_e1="$(printf '%s\n' "$_ef_list" | awk 'NR == 1')"
_ef_e2="$(printf '%s\n' "$_ef_list" | awk 'NR == 2')"
_ef_names="changelog-fragments ef-rest-a ${_ef_e2} ef-required ${_ef_e1} ef-red"

# 疑似 suite の本体。役は state/plan の行（<suite 名> <役>）で切り替える。塞ぎ役は標準出力を変えない
# （逐次の回と全文を比べるため）。待ちはどれも上限つきで、待ち切れても終わる。
#   red        … 赤で終わる
#   hold       … ほかの 5 本が終わるまで 1 スロットを塞ぐ
#   hold-watch … その前に、plan で赤にした suite 全部の early-fail 行がログに現れるのを待ち、seen へ記録する
# 塞ぎ役の居る回では、ほかの役は塞ぎ役の開始を待ってから終わる（起動が負荷で遅れても、開始の並びが揺れない）。
cat > "$_ef_st/probe.sh" <<'PROBE'
#!/usr/bin/env bash
set -euo pipefail
st="${0%/*}"
name="$1"
role="$(awk -v n="$name" '$1 == n { print $2 }' "$st/plan")"
printf 'S %s\n' "$name" >>"$st/events"
echo "EF-BODY $name"
rc=0
case "$role" in
  red) sleep 0.5; echo "EF-RED-DETAIL $name"; rc=1 ;;
  hold-watch)
    n=0
    for red in $(awk '$2 == "red" { print $1 }' "$st/plan"); do
      log=""
      while [ -z "$log" ] && [ "$n" -lt 600 ]; do
        n=$((n + 1))
        sleep 0.1
        log="$(sed -n "s/^early-fail: suite=$red rc=1 sec=[0-9][0-9]* log=//p" "$st/gate.log")"
      done
      detail="$(grep -cxF "EF-RED-DETAIL $red" "$log" 2>/dev/null)" || detail=0
      printf '%s detail=%s\n' "$red" "$detail" >>"$st/seen"
    done
    ;;
esac
case "$role" in
  hold*)
    n=0
    while [ "$(grep -c '^E ' "$st/events")" -lt 5 ] && [ "$n" -lt 600 ]; do n=$((n + 1)); sleep 0.1; done
    ;;
  *)
    hold="$(awk '$2 ~ /^hold/ { print $1 }' "$st/plan")"
    n=0
    while [ -n "$hold" ] && [ "$(grep -cxF "S $hold" "$st/events")" -eq 0 ] && [ "$n" -lt 200 ]; do n=$((n + 1)); sleep 0.1; done
    ;;
esac
printf 'E %s\n' "$name" >>"$st/events"
exit "$rc"
PROBE

for _ef_name in $_ef_names; do
  mkdir -p "$_ef_plug/tests/$_ef_name"
  # 変更範囲の選択（63-E）は、参照が 1 つも無い suite を常に選ぶ。名簿に無い 2 本だけが alpha を参照する
  _ef_ref=beta
  case "$_ef_name" in ef-rest-a | ef-required) _ef_ref=alpha ;; esac
  {
    printf '%s\n' '#!/usr/bin/env bash' 'ROOT="$(cd "$(dirname "$0")/../.." && pwd)"'
    printf 'REF="$ROOT/docs/%s.md"\n' "$_ef_ref"
    # REQUIRED_SUITES は空にできない（case 39 と同じ理由）ので、実行されない skip 分岐を持つ材料を 1 本置く
    if [ "$_ef_name" = ef-required ]; then
      printf '%s\n' 'if false; then echo "○ skip: 名簿掲載の材料（この分岐は実行されない）"; fi'
    fi
    printf 'exec bash %q %q\n' "$_ef_st/probe.sh" "$_ef_name"
  } > "$_ef_plug/tests/$_ef_name/verify.sh"
  chmod +x "$_ef_plug/tests/$_ef_name/verify.sh"
done
printf 'alpha\n' > "$_ef_plug/docs/alpha.md"
printf 'beta\n' > "$_ef_plug/docs/beta.md"
cp "$TESTS_DIR/../scripts/record-gate-head.sh" "$_ef_plug/scripts/record-gate-head.sh"
cp "$TESTS_DIR/changed-select/select.sh" "$_ef_plug/tests/changed-select/select.sh"
awk -v names="$_ef_names" '
  function fill(pre, post,   i, n, a) { n = split(names, a, " "); for (i = 1; i <= n; i++) print pre a[i] post }
  /^  SCRIPTS=\($/ { print; fill("    \"$SCRIPT_DIR/", "/verify.sh\""); skip = "  )"; next }
  /^MISS_PROBE_BASELINE=\($/ { print; fill("  ", ""); skip = ")"; next }
  /^REQUIRED_SUITES=\($/ { print; print "  ef-required"; skip = ")"; next }
  /^CHANGED_DOC_SUITES=\($/ { print; print "  \"ef-required\""; skip = ")"; next }
  skip != "" && $0 == skip { skip = ""; print; next }
  skip != "" { next }
  { print }
' "$RUNNER" > "$_ef_plug/tests/run-all.sh"

_ef_git() {
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_OBJECT_DIRECTORY \
    git -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T -c init.defaultBranch=main -C "$_ef_repo" "$@"
}
# 途中で失敗したら、その先の書き込みへ進まない。git dir が一時リポジトリ自身でない回に add と
# commit を続けると、外側のリポジトリへ書いてしまう。
_ef_gitdir_ok() {
  local got
  got="$(_ef_git rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  [ -d "$got" ] && [ "$(cd "$got" && pwd -P)" = "$(cd "$_ef_repo" && pwd -P)/.git" ]
}
_ef_ready=0
_ef_base=""
if [ "$(grep -c 'ef-required' "$_ef_plug/tests/run-all.sh")" -eq 4 ] \
  && _ef_git init -q . >/dev/null 2>&1 \
  && _ef_gitdir_ok \
  && _ef_git add -A >/dev/null 2>&1 \
  && _ef_git commit -qm base >/dev/null 2>&1 \
  && _ef_base="$(_ef_git rev-parse HEAD 2>/dev/null)"; then
  _ef_ready=1
fi

# 出力は走行中に塞ぎ役が読むので、ファイルへ落とす。記録（前回の秒）は毎回同じ値から始める。
_ef_run() { # <同時実行数> <plan の行（"suite 役" をカンマ区切り）> [追加の env 代入...]
  local jobs="$1" plan="$2"
  shift 2
  printf '%s\n' "$plan" | tr ',' '\n' > "$_ef_st/plan"
  : > "$_ef_st/events"
  : > "$_ef_st/seen"
  printf '%s\t%s\n' changelog-fragments 5 ef-rest-a 10 "$_ef_e2" 90 ef-required 80 "$_ef_e1" 1 ef-red 20 > "$_ef_st/rec.tsv"
  RUN_RC=0
  env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED -u FF_RUN_ALL_ALLOW_SKIP \
    -u FF_RUN_ALL_ALLOW_DIRTY -u FF_RELEASE_GATE_HEAD "$@" FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS="$jobs" \
    FF_RUN_ALL_ELAPSED_RECORD="$_ef_st/rec.tsv" FF_GATE_RECORD_FILE="$_ef_fx/gate-record" \
    bash "$_ef_plug/tests/run-all.sh" >"$_ef_st/gate.log" 2>&1 || RUN_RC=$?
  RUN_OUT="$(cat "$_ef_st/gate.log")"
}
_ef_same() { # <期待> <実際> <検査名>
  if [ "$1" = "$2" ]; then ok "$3"; else bad "$3 — 期待 '$1' / 実際 '$2'"; dump_out; fi
}
_ef_count() { printf '%s\n' "$RUN_OUT" | grep -c -- "$1" || true; }
_ef_heads() { printf '%s\n' "$RUN_OUT" | awk '/^== / && $2 != "summary" { o = o (o == "" ? "" : " ") $2 } END { print o }'; }
# 塞ぎ役を除いた開始の並び。同時実行数 2 では、残りの 1 スロットで 1 本ずつ起動するので揺れない。
# 塞ぎ役（鮮度検査の名前を借りている）の開始が 3 番目以降なら、先頭に「late:」を付ける。
_ef_starts() {
  awk '
    $1 == "S" { n++; if ($2 == "changelog-fragments") { if (n > 2) late = "late:"; next } o = o (o == "" ? "" : " ") $2 }
    END { print late o }' "$_ef_st/events"
}
_ef_same_body() { # <逐次の回の全文> <検査名>
  local got
  got="$(_norm_run_out "$RUN_OUT")"
  if [ -n "$1" ] && [ "$1" = "$got" ]; then
    ok "$2"
  else
    bad "$2（下は逐次の回との差分）"
    diff <(printf '%s\n' "$1") <(printf '%s\n' "$got") >&2 || true
  fi
}

if [ "$_ef_ready" -ne 1 ] || [ -z "$_ef_base" ] || [ -z "$_ef_e2" ]; then
  bad "case 63: 既定一覧の複製リポジトリを用意できず実測できません（空振り）"
else
  _ef_note="鮮度検査 1 件（changelog-fragments）を先頭で起動。速い検査 2 件（${_ef_e1} ${_ef_e2}）を残りより先に起動"
  _ef_reds="${_ef_e1} red,ef-red red"

  # 逐次の回を比べる相手にする。逐次では本文がその場で出るので、知らせる行は出ない。
  _ef_run 1 "$_ef_reds"
  expect_rc 1 "63-A jobs=1: 赤を含む回は非 0"
  expect_has '^suites: total=6 run=6 passed=4 failed=2 skipped=0 not-run=0$' "63-A jobs=1: 6 本を回して 2 本が赤"
  expect_lacks '^early-fail: ' "63-A jobs=1: 逐次実行では知らせる行を出さない"
  _ef_seq_red="$(_norm_run_out "$RUN_OUT")"

  # 6 = すべて一度に起動して空きを待たない回。2 = 空いたスロットへ順に投入する回。
  for _ef_jobs in 6 2; do
    _ef_run "$_ef_jobs" "changelog-fragments hold-watch,${_ef_reds}"
    _ef_same "${_ef_e1} detail=1"$'\n'"ef-red detail=1" "$(cat "$_ef_st/seen")" \
      "63-B jobs=${_ef_jobs}: 登録順の先頭が走っている間に、赤の 2 本の行がログに出て、log= のファイルを読める"
    _ef_same 2 "$(_ef_count '^early-fail: ')" "63-B jobs=${_ef_jobs}: 赤 1 本につき 1 行だけ出し、緑では出さない"
    expect_rc 1 "63-B jobs=${_ef_jobs}: 終了コードは逐次の回と同じ"
    _ef_same_body "$_ef_seq_red" \
      "63-B jobs=${_ef_jobs}: 赤の後も残りを最後まで回し、知らせる行のほかは逐次の回と全文が同じ"
  done
  _ef_same "${_ef_e1} ${_ef_e2} ef-required ef-red ef-rest-a" "$(_ef_starts)" \
    "63-C: 鮮度検査の次に名簿の 2 本を名簿の順で起動し、残りは秒の長い順のまま"
  expect_has "^🧵 起動順: 前回の経過秒の長い順（記録なし 0 件を先に、記録あり 6 件を秒の降順で起動）。${_ef_note}\$" \
    "63-C: 先に起動した名簿の検査を起動順の行で名乗る"

  # 全部緑
  _ef_run 1 ""
  _ef_seq_green="$(_norm_run_out "$RUN_OUT")"
  _ef_run 2 "changelog-fragments hold"
  expect_rc 0 "63-D: 全部緑の回は rc=0"
  expect_has '^suites: total=6 run=6 passed=6 failed=0 skipped=0 not-run=0$' "63-D: 6 本とも通過"
  expect_lacks '^early-fail: ' "63-D: 全部緑なら知らせる行を出さない"
  _ef_same "$_ef_names" "$(_ef_heads)" "63-D: 見出しは登録順のまま"
  _ef_same_body "$_ef_seq_green" "63-D: 全文が逐次の回と同じ"

  # 名簿の検査が 1 本も選ばれない変更
  printf 'alpha2\n' > "$_ef_plug/docs/alpha.md"
  _ef_git commit -qam change >/dev/null 2>&1 || bad "63-E: 場面の変更をコミットできない"
  _ef_run 2 "" FF_RUN_ALL_CHANGED="$_ef_base"
  expect_rc 0 "63-E: 変更範囲で選んだ回が rc=0"
  expect_has '^🧵 起動順: ' "63-E: 並列の経路で起動順を決めている（空振りの確認）"
  expect_has '^suites: selected=2 registered=6$' "63-E: 選んだのは名簿に無い 2 本だけ"
  _ef_same "ef-required ef-rest-a" "$(_ef_starts | tr ' ' '\n' | LC_ALL=C sort | paste -sd ' ' -)" \
    "63-E: 選ばれていない名簿の検査は起動しない"
  expect_lacks '速い検査' "63-E: 起動順の行にも名簿の検査を載せない"
fi
rm -rf "$_ef_fx"
# suite-cases-end: early-fail.sh
