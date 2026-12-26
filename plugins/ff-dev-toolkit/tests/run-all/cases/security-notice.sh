# shellcheck shell=bash
# RUN_OUT / RUN_RC は source 元の verify.sh の expect_* が読む（このファイル単体では未使用に見える）
# shellcheck disable=SC2034
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# case 62: セキュリティ確認の記録が古いか無いときに、最初の suite の前に 1 行で知らせる（Issue `#3388`）
#
# 判定は本物の finish.sh security-record に通す（一時リポジトリへ scripts/ を写す）。置き換えるのは gh
# だけで、渡された --jq の式は本物の jq で評価する。GitHub へは接続しない。

echo ""
echo "== case 62: セキュリティ確認の記録の不足は、最初の suite の前に知らせる =="

_c62_fx="$RUN_WORK/security-notice"
_c62_repo="$_c62_fx/repo"
_c62_plugin="$_c62_repo/plugins/ff-dev-toolkit"
_c62_runner="$_c62_plugin/tests/run-all.sh"
_c62_calls="$_c62_fx/gh-calls"

_c62_git() {
  git -C "$_c62_repo" -c commit.gpgsign=false -c user.email=t@example.invalid -c user.name=T "$@"
}

# 既定一覧を 2 本の probe へ差し替えたランナーを一時リポジトリへ置く
_c62_build() {
  mkdir -p "$_c62_plugin/tests/lib" "$_c62_plugin/tests/probe-a" "$_c62_plugin/tests/probe-b" "$_c62_fx/bin" || return 1
  cp -R "$TESTS_DIR/../scripts" "$_c62_plugin/scripts" || return 1
  cp "$TESTS_DIR/lib/gate-in-flight.sh" "$TESTS_DIR/lib/utf8-locale.sh" "$_c62_plugin/tests/lib/" || return 1
  cat > "$_c62_plugin/tests/probe-a/verify.sh" <<'PROBE'
#!/usr/bin/env bash
echo "FIXTURE-C62-A-EXECUTED"
[ "${C62_RED:-0}" = 0 ]
PROBE
  cat > "$_c62_plugin/tests/probe-b/verify.sh" <<'PROBE'
#!/usr/bin/env bash
# ランナーは skip を持つ suite から必須の一覧を導く。その形だけを置く
if false; then
  echo "○ skip: material"
  exit 0
fi
echo "FIXTURE-C62-B-EXECUTED"
PROBE
  chmod +x "$_c62_plugin/tests/probe-a/verify.sh" "$_c62_plugin/tests/probe-b/verify.sh" || return 1
  awk '
    /^  SCRIPTS=\($/ {
      print; print "    \"$SCRIPT_DIR/probe-a/verify.sh\""; print "    \"$SCRIPT_DIR/probe-b/verify.sh\""; s = 1; next
    }
    s && /^  \)$/ { s = 0; print; next }
    s { next }
    /^REQUIRED_SUITES=\($/ { print; print "  probe-b"; r = 1; next }
    /^MISS_PROBE_BASELINE=\($/ { print; print "  probe-a"; print "  probe-b"; r = 1; next }
    r && /^\)$/ { r = 0; print; next }
    r { next }
    { print }
  ' "$RUNNER" > "$_c62_runner" || return 1

  # gh の代わり。応答は C62_GH で選び、呼ばれた回数を残す
  cat > "$_c62_fx/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf 'call\n' >> "${C62_CALLS:?}"
filter="" head="" prev=""
for a in "$@"; do
  case "$prev" in --jq) filter="$a" ;; --head) head="$a" ;; esac
  prev="$a"
done
case "${C62_GH:?}" in
  fail) echo "HTTP 401" >&2; exit 1 ;;
  hang) sleep 90 & echo "$!" > "$C62_CALLS.child"; wait; exit 0 ;;
esac
jq --arg head "$head" 'map(select($head == "" or .headRefName == $head))' "${C62_PRS:?}" | jq -r "$filter"
STUB
  chmod +x "$_c62_fx/bin/gh" || return 1

  git init -q "$_c62_repo" || return 1
  # 誤って通信しても外へ出ない向き先にする
  _c62_git config http.proxy http://127.0.0.1:9 || return 1
  _c62_git checkout -q -b main || return 1
  _c62_git add -A || return 1
  _c62_git commit -qm base || return 1
  _c62_git remote add origin https://github.com/example/c62.git || return 1
  _c62_git update-ref refs/remotes/origin/main HEAD || return 1
  _c62_git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main || return 1
  _c62_git checkout -q -b topic || return 1
  mkdir -p "$_c62_repo/src/auth" || return 1
  echo 'export const login = 1' > "$_c62_repo/src/auth/login.ts" || return 1
  _c62_git add -A || return 1
  _c62_git commit -qm "auth" || return 1
  _c62_git checkout -q -b plain main || return 1
  echo 'memo' > "$_c62_repo/NOTES.txt" || return 1
  _c62_git add -A || return 1
  _c62_git commit -qm "notes" || return 1
  _c62_git checkout -q topic
}

# 開いている PR の一覧を作る。引数は topic の PR のもの。plain の PR は、確認の要らない差分を持つ
_c62_prs() { # <本文> [先端のコミット] [比較元のコミット] [比較元のブランチ]
  jq -n --arg body "$1" --arg head "${2:-$_c62_head}" --arg base "${3:-$_c62_base}" --arg name "${4:-main}" '[
    {number: 6, headRefName: "topic", isCrossRepository: true, body: "fork", baseRefName: "main", baseRefOid: $base, headRefOid: "0"},
    {number: 7, headRefName: "topic", isCrossRepository: false, body: $body, baseRefName: $name, baseRefOid: $base, headRefOid: $head},
    {number: 8, headRefName: "plain", isCrossRepository: false, body: "", baseRefName: "main", baseRefOid: $base, headRefOid: "0"}
  ]' > "$_c62_fx/prs.json"
}

# <gh の応答> [ランナーの引数...]。ランナーは _c62_use、並列数は _c62_jobs、赤の回は _c62_red
_c62_use="$_c62_runner"
_c62_jobs=1
_c62_red=0
_c62_run() {
  rm -f "$_c62_calls" "$_c62_calls.child"
  RUN_RC=0
  RUN_OUT="$(_c62_exec "$@")" || RUN_RC=$?
}
# サブシェルの中で呼ぶ（そのプロセスがランナーに置き換わるので、`$!` へのシグナルが届く）
_c62_exec() {
  local reply="$1"
  shift
  exec env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED \
    -u FF_RUN_ALL_ALLOW_SKIP -u FF_RUN_ALL_WAIT -u FF_RELEASE_GATE_HEAD -u FF_DEV_TOOLKIT_ROOT -u WORKFLOW_TIER_BASE \
    FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 FF_RUN_ALL_JOBS="$_c62_jobs" FF_GATE_RECORD=0 \
    FF_RUN_ALL_ELAPSED_RECORD="$_c62_fx/history" FF_RUN_ALL_WAIT_DIR="$_c62_fx/wait" \
    C62_GH="$reply" C62_CALLS="$_c62_calls" C62_PRS="$_c62_fx/prs.json" C62_RED="$_c62_red" \
    TMPDIR="$_c62_fx" PATH="$_c62_fx/bin:$PATH" bash "$_c62_use" "$@" 2>&1
}
# 上限の秒数だけを変えたランナーを置く
_c62_limit() { # <秒>
  [[ "$(grep -cx 'SECURITY_NOTICE_SECONDS=20' "$_c62_runner")" == 1 ]] || return 1
  sed "s/^SECURITY_NOTICE_SECONDS=20\$/SECURITY_NOTICE_SECONDS=$1/" "$_c62_runner" > "$_c62_plugin/tests/run-all-short.sh"
}

_c62_ran_both() { # <検査名>
  expect_has '^FIXTURE-C62-A-EXECUTED$' "$1: 1 本目の suite が走った"
  expect_has '^FIXTURE-C62-B-EXECUTED$' "$1: 2 本目の suite が走った"
}

# 知らせがちょうど 1 行で、最初の suite の出力より前にあること。<行頭の BRE> <検査名>
_c62_one_line_first() {
  local n first
  n="$(printf '%s\n' "$RUN_OUT" | grep -c '^security-record: ')" || :
  first="$(printf '%s\n' "$RUN_OUT" | awk '/^security-record: / && !a { a = NR } /^FIXTURE-C62-/ && !b { b = NR } END { print (a && b && a < b) ? "yes" : "no" }')"
  expect_has "$1" "$2: 理由つきで知らせる"
  if [[ "$n" == 1 && "$first" == yes ]]; then
    ok "$2: 1 行だけ、最初の suite より前に出る"
  else
    bad "$2: 知らせが ${n} 行、suite より前か=${first}"
    dump_out
  fi
}

_c62_gh_calls() { # <期待する回数> <検査名>
  local n=0
  [[ ! -f "$_c62_calls" ]] || n="$(grep -c '^call$' "$_c62_calls")" || :
  if [[ "$n" == "$1" ]]; then ok "$2"; else bad "$2 — gh の呼び出しが ${n} 回（期待 $1 回）"; fi
}

# 応答しない gh のスタブが残した子が、止まっているか
_c62_child_gone() { # <検査名>
  local child="" tries=0
  child="$(cat "$_c62_calls.child" 2>/dev/null)" || child=""
  if [[ ! "$child" =~ ^[1-9][0-9]*$ ]]; then
    bad "$1: gh の子の PID が記録されていない"
    return 0
  fi
  while kill -0 "$child" 2>/dev/null && [[ "$tries" -lt 40 ]]; do
    case "$(ps -o stat= -p "$child" 2>/dev/null)" in Z*) break ;; esac
    tries=$((tries + 1))
    sleep 0.05
  done
  if [[ "$tries" -lt 40 ]]; then ok "$1: gh が残した子も止まっている"; else bad "$1: gh の子 $child が残っている"; fi
}

if ! command -v git >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  bad "case 62: git か jq が無いため検証できない"
elif ! _c62_build > "$_c62_fx.log" 2>&1; then
  bad "case 62: 一時リポジトリを用意できない（以降の検査は成立していません）"
  sed 's/^/    | /' "$_c62_fx.log" >&2
else
  _c62_base="$(_c62_git rev-parse main)"
  _c62_head="$(_c62_git rev-parse topic)"
  _c62_record() { # <HEAD>
    printf '%s\n' "## レビュー" "- 専用セキュリティゲート: /security-review 実施（指摘 0 件、HEAD $1）" "- セキュリティレビュー比較元: $_c62_base"
  }

  _c62_prs "記録はまだありません"
  _c62_run ok
  expect_rc 0 "62-A: 記録が無くても緑のまま"
  _c62_one_line_first "^security-record: 要確認 — PR 7 .*${_c62_head:0:7} に対する記録がありません" "62-A"
  _c62_ran_both "62-A"
  _c62_jobs=2 _c62_run ok
  expect_rc 0 "62-A 並列: 緑のまま"
  _c62_one_line_first '^security-record: 要確認 — PR 7 ' "62-A 並列"
  _c62_red=1 _c62_run ok
  expect_rc 1 "62-A 赤: suite の失敗はそのまま赤"
  expect_has '^suites: total=2 run=2 passed=1 failed=1 skipped=0 not-run=0$' "62-A 赤: 知らせは集計に入らない"

  # 直しをコミットして push する前の回。PR の先端も、記録の対象も 1 つ前のコミットのまま
  _c62_prs "$(_c62_record "$_c62_base")" "$_c62_base"
  _c62_run ok
  expect_rc 0 "62-B: 記録が古くても緑のまま"
  _c62_one_line_first '^security-record: 要確認 — PR 7 .*に対する記録が古いか、書きかけです' "62-B"

  _c62_prs "$(_c62_record "$_c62_head")"
  _c62_run ok
  expect_rc 0 "62-C: 記録が最新の回"
  expect_lacks '^security-record: ' "62-C: 記録が最新なら何も出さない"
  _c62_gh_calls 1 "62-C: PR を読んだうえで黙っている"
  _c62_prs "$(printf '%s\n' "- 専用セキュリティゲート: 未確認（起動できない）" "- 代替セキュリティレビュー: 読み取り専用サブエージェント 実施（指摘 0 件、HEAD ${_c62_head}）" "- セキュリティレビュー比較元: $_c62_base")"
  _c62_run ok
  expect_rc 0 "62-C: 代替レビューの記録が最新の回"
  expect_lacks '^security-record: ' "62-C: 代替レビューの記録が最新なら何も出さない"

  _c62_run fail
  expect_rc 0 "62-D: PR を読めなくても緑のまま"
  _c62_one_line_first '^security-record: 未確認 — .*PR を読めないため' "62-D"
  _c62_ran_both "62-D"

  # 応答しない gh を孫ごと上限で止める
  if ! _c62_limit 5; then
    bad "62-E: 上限の秒数の差し替え箇所が不在または重複"
  else
    _c62_t0="$SECONDS"
    _c62_use="$_c62_plugin/tests/run-all-short.sh" FF_RUN_ALL_ALLOW_DIRTY=1 _c62_run hang
    _c62_took=$((SECONDS - _c62_t0))
    rm -f "$_c62_plugin/tests/run-all-short.sh"
    expect_rc 0 "62-E: 応答しない gh でも緑のまま"
    _c62_one_line_first '^security-record: 未確認 — .*5 秒の上限' "62-E"
    _c62_ran_both "62-E"
    if [[ "$_c62_took" -lt 40 ]]; then ok "62-E: 上限で打ち切って先へ進む"; else bad "62-E: ${_c62_took} 秒かかった"; fi
    _c62_child_gone "62-E"
  fi

  printf '[]\n' > "$_c62_fx/prs.json"
  _c62_run ok
  expect_rc 0 "62-F: PR が無い回"
  expect_lacks '^security-record: ' "62-F: PR が無ければ何も出さない"
  _c62_gh_calls 1 "62-F: PR を探したうえで黙っている"

  # 名指しの実行と、確認の要らない差分
  _c62_prs "記録はまだありません"
  _c62_run ok "$_c62_plugin/tests/probe-a/verify.sh"
  expect_rc 0 "62-G: 名指しの実行"
  expect_lacks '^security-record: ' "62-G: 名指しの実行では出さない"
  _c62_gh_calls 0 "62-G: 名指しの実行では問い合わせない"
  _c62_git checkout -q plain
  _c62_run ok
  expect_rc 0 "62-G: 確認の要らない差分"
  expect_lacks '^security-record: ' "62-G: 確認の要らない差分では出さない"
  _c62_gh_calls 1 "62-G: PR を読んだうえで黙っている"
  # 比較元が分からない回に、既定ブランチとの差分で「確認は要らない」と決めない
  _c62_run fail
  expect_rc 0 "62-G: 既定ブランチとの差分に確認が要らず、PR を読めない回"
  _c62_one_line_first '^security-record: 未確認 — .*PR を読めないため' "62-G"

  # ブランチ名の無い回は、先端が同じ PR を探す
  _c62_git checkout -q --detach topic
  _c62_run ok
  expect_rc 0 "62-H: detached の回"
  _c62_one_line_first '^security-record: 要確認 — PR 7 ' "62-H"
  _c62_git checkout -q topic

  # 比較元のコミットが手元に無い回は origin/main で代える。同じ名前のタグ（差分が空になる向き）は使わない
  _c62_git tag origin/main topic
  _c62_gone="$(printf '%040d' 1)"
  _c62_prs "記録はまだありません" "$_c62_head" "$_c62_gone"
  _c62_run ok
  expect_rc 0 "62-I: 比較元が手元に無い回"
  _c62_one_line_first '^security-record: 要確認 — PR 7 .*に対する記録がありません' "62-I"
  _c62_prs "$(_c62_record "$_c62_head")" "$_c62_head" "$_c62_gone"
  _c62_run ok
  expect_rc 0 "62-I: 比較元が手元に無く、記録は最新の回"
  expect_lacks '^security-record: ' "62-I: 記録が最新なら何も出さない"
  _c62_git tag -d origin/main >/dev/null

  # 比較元が既定ブランチと違う PR。既定ブランチとの差分は空でも、PR の差分には確認が要る
  _c62_git update-ref refs/remotes/origin/develop topic
  _c62_git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
  _c62_prs "記録はまだありません"
  _c62_run ok
  expect_rc 0 "62-K: 比較元が既定ブランチと違う回"
  _c62_one_line_first '^security-record: 要確認 — PR 7 .*に対する記録がありません' "62-K"

  # 同じブランチから比較元の違う PR が 2 件ある回。先頭の 1 件だけで決めない
  jq '. + [(.[1] | .number = 9 | .baseRefName = "develop" | .baseRefOid = .headRefOid)] | reverse' \
    "$_c62_fx/prs.json" > "$_c62_fx/prs-2.json" && mv "$_c62_fx/prs-2.json" "$_c62_fx/prs.json"
  _c62_run ok
  expect_rc 0 "62-N: 同じブランチの PR が 2 件ある回"
  _c62_one_line_first '^security-record: 未確認 — .*開いている PR が 2 件以上' "62-N"

  # 比較元がどこにも無く、要否を判定できない回
  _c62_git symbolic-ref -d refs/remotes/origin/HEAD
  _c62_git update-ref -d refs/remotes/origin/develop
  _c62_prs "記録はまだありません" "$_c62_head" "$_c62_gone" gone
  _c62_run ok
  expect_rc 0 "62-L: 記録を判定できない回"
  _c62_one_line_first '^security-record: 未確認 — .*PR 7 の記録を判定できないため' "62-L"

  # 応答を待つ間の TERM。上限（60 秒）まで待たずに終わる
  if ! _c62_limit 60; then
    bad "62-M: 上限の秒数の差し替え箇所が不在または重複"
  else
    rm -f "$_c62_calls" "$_c62_calls.child"
    (_c62_use="$_c62_plugin/tests/run-all-short.sh"; export FF_RUN_ALL_ALLOW_DIRTY=1; _c62_exec hang) > "$_c62_fx/term.out" &
    _c62_pid=$!
    _c62_tries=0
    while [[ ! -s "$_c62_calls.child" && "$_c62_tries" -lt 600 ]]; do
      _c62_tries=$((_c62_tries + 1))
      sleep 0.05
    done
    _c62_t0="$SECONDS"
    kill -TERM "$_c62_pid" 2>/dev/null || :
    RUN_RC=0
    wait "$_c62_pid" || RUN_RC=$?
    _c62_took=$((SECONDS - _c62_t0))
    RUN_OUT="$(cat "$_c62_fx/term.out")"
    rm -f "$_c62_plugin/tests/run-all-short.sh"
    expect_rc 143 "62-M: TERM で終わる"
    if [[ -s "$_c62_calls.child" && "$_c62_took" -lt 30 ]]; then
      ok "62-M: 上限を待たずに終わる"
    else
      bad "62-M: gh が応答を待つところまで進んでいないか、終わるまで ${_c62_took} 秒かかった"
    fi
    expect_lacks '^FIXTURE-C62-' "62-M: 検査を始めずに終わる"
    _c62_child_gone "62-M"
  fi

  _c62_git remote set-url origin "$_c62_fx/bare.git"
  _c62_run ok
  expect_rc 0 "62-J: remote がローカルのパスの回"
  expect_lacks '^security-record: ' "62-J: remote がローカルのパスなら出さない"
  _c62_gh_calls 0 "62-J: remote がローカルのパスなら問い合わせない"
fi
# suite-cases-end: security-notice.sh
