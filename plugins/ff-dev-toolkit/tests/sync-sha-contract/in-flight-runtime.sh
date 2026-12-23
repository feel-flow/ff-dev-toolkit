#!/usr/bin/env bash
# 手順 0a の「公開同期サイクルが進行中か」の判定ブロックを SKILL.md から切り出し、
# 実 Git fixture と gh の stub で実行する（Issue `#3326`）。
#
# 守っている事故: 判定 (b) は「footer 追従 PR」を材料にしていたが、その PR は運用から
# なくなり、照会が 0 件のまま「追従なし」と読まれて (b) が二度と成立しなくなっていた。
# 文面の針は緑のままだった。材料が実在するかは、書き手の出力を入力にして動かさないと
# 分からない。そこで入力は次の書き手から作る:
#   - 追従コミットの件名: scripts/release-dev-toolkit.sh と
#     scripts/lib/release-pinned-footer-functions.sh の git commit の件名そのもの
#   - release Issue の本文と照会先（REST のパス）: scripts/lib/release-issue-functions.sh
# 書き手の形が変わると、件名を取り出せないか、判定が NG になって赤になる。
#
# 使い方: in-flight-runtime.sh <SKILL.md> <scripts/release-dev-toolkit.sh>
# 外部要件: git / jq。ネットワークには触らない（取得元はローカル、gh は stub）。
# bash 3.2 互換。

set -euo pipefail

# fixture リポジトリの identity を呼び出し元へ漏らさない
# shellcheck source=../lib/git-fixture.sh
. "$(cd "$(dirname "$0")" && pwd)/../lib/git-fixture.sh"

SKILL="${1:-}"
RELEASE_SCRIPT="${2:-}"
for f in "$SKILL" "$RELEASE_SCRIPT"; do
  if [[ -z "$f" || ! -f "$f" ]]; then
    echo "✗ 入力がありません: ${f:-<未指定>}" >&2
    exit 1
  fi
done
RELEASE_LIB_DIR="$(cd "$(dirname "$RELEASE_SCRIPT")" && pwd)/lib"
FOOTER_LIB="$RELEASE_LIB_DIR/release-pinned-footer-functions.sh"
ISSUE_LIB="$RELEASE_LIB_DIR/release-issue-functions.sh"
for f in "$FOOTER_LIB" "$ISSUE_LIB"; do
  [[ -f "$f" ]] || { echo "✗ リリースの lib がありません: $f" >&2; exit 1; }
done
command -v jq >/dev/null 2>&1 || { echo "✗ jq がありません" >&2; exit 1; }

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sync-in-flight.XXXXXX")"
cleanup() {
  local rc=$?
  rm -rf "$TMP_DIR"
  exit "$rc"
}
trap cleanup EXIT HUP INT TERM
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

# ---- 判定ブロックの切り出し ----------------------------------------------------
# 空振りすると「値を出さない」を期待するケースが自動で緑になるので、先に中身を確かめる。
BLOCK="$TMP_DIR/step0a.sh"
awk '
  /^### 0a\. / { in_sec = 1; next }
  in_sec && /^### / { exit }
  in_sec && /^```bash$/ { in_block = 1; buf = ""; next }
  in_block && /^```$/ { in_block = 0; if (buf ~ /WINDOW_MIN=/) { printf "%s", buf; exit } next }
  in_block { buf = buf $0 "\n" }
' "$SKILL" >"$BLOCK"
if [[ -s "$BLOCK" ]] && grep -q 'IN_FLIGHT=no' "$BLOCK" && grep -q 'NG: 判定材料を取得できない' "$BLOCK"; then
  ok "手順 0a の判定ブロックを切り出せた"
else
  bad "手順 0a の判定ブロックを切り出せない（空振りのまま後続を緑にしない）"
  exit 1
fi

# ---- 書き手から入力を作る ------------------------------------------------------
RELEASE_PREFIX_VALUE="$(sed -n 's/^RELEASE_PREFIX="\([^"]*\)".*/\1/p' "$RELEASE_SCRIPT")"
footer_subject_of() { # $1=書き手のファイル → 追従コミットの件名（v9.9.9 を当てたもの）
  local raw
  raw="$(sed -n 's/.*commit .*m "\(\${RELEASE_PREFIX}[^"]*\${VER}[^"]*追従\)".*/\1/p' "$1")"
  [[ -n "$raw" && "$raw" != *$'\n'* ]] || return 1
  raw="${raw/\$\{RELEASE_PREFIX\}/$RELEASE_PREFIX_VALUE}"
  printf '%s\n' "${raw/\$\{VER\}/9.9.9}"
}
SUBJECT_MAIN=""
SUBJECT_PINNED=""
if [[ -n "$RELEASE_PREFIX_VALUE" ]] \
  && SUBJECT_MAIN="$(footer_subject_of "$RELEASE_SCRIPT")" \
  && SUBJECT_PINNED="$(footer_subject_of "$FOOTER_LIB")"; then
  ok "追従コミットの件名を 2 つの書き手から取り出せた（${SUBJECT_PINNED}）"
else
  bad "追従コミットの件名を書き手から取り出せない（prefix=${RELEASE_PREFIX_VALUE:-<不在>} main=${SUBJECT_MAIN:-<不在>} pinned=${SUBJECT_PINNED:-<不在>}）"
  exit 1
fi

ISSUE_REPO="$(. "$ISSUE_LIB" && printf '%s' "$RELEASE_ISSUE_REPO")"
ISSUE_QUERY="$(sed -n 's/.*issue_api --paginate --slurp "repos\/$RELEASE_ISSUE_REPO\/\(issues?[^"]*\)".*/\1/p' "$ISSUE_LIB")"
if [[ -n "$ISSUE_REPO" && "$ISSUE_QUERY" == *state=open*labels=* && "$ISSUE_QUERY" != *$'\n'* ]]; then
  ok "release Issue の照会先を書き手から取り出せた（${ISSUE_QUERY}）"
else
  bad "release Issue の照会先を書き手から取り出せない（repo=${ISSUE_REPO:-<不在>} query=${ISSUE_QUERY:-<不在>}）"
  exit 1
fi

SHA40=0123456789abcdef0123456789abcdef01234567
STATE_QUEUED='{"schema":1,"status":"queued","head":"'$SHA40'","due":"yes","reason":"r","drift":1,"fragments":1,"fixed_head":null,"owner":null}'
STATE_STOPPED='{"schema":1,"status":"running","head":"'$SHA40'","due":"yes","reason":"r","drift":1,"fragments":1,"fixed_head":"'$SHA40'","owner":null}'
STATE_RUNNING='{"schema":1,"status":"running","head":"'$SHA40'","due":"yes","reason":"r","drift":1,"fragments":1,"fixed_head":"'$SHA40'","owner":{"executor":"other-agent","host":"other-host","token":"t","started":1797805611,"expect_version":"9.9.9","approved_head":"'$SHA40'"}}'
ISSUES="$TMP_DIR/open-release-issues.json"
issues_from() { # 状態 JSON ごとに 1 件の open Issue（本文は書き手の issue_body が描画する）
  local state body n=100
  echo '[]' >"$ISSUES"
  for state in "$@"; do
    n=$((n + 1))
    body="$(. "$ISSUE_LIB" && issue_body "$state" "")"
    [[ "$body" == *'"owner":'* ]] || { echo "✗ issue_body が状態を描画しない" >&2; exit 1; }
    raw_issue "$n" "$body"
  done
}
raw_issue() { # $1=番号 $2=本文 → ISSUES へ足す
  jq --argjson number "$1" --arg body "$2" '. + [{number:$number, body:$body}]' "$ISSUES" >"$ISSUES.new"
  mv "$ISSUES.new" "$ISSUES"
}

# gh の stub。照会先が書き手と違えば失敗し、--jq の式は本物の jq で評価する。本物と同じく 1 ページ 100 件ごとに
# 式を当て、--paginate が無ければ 1 ページ目しか返さない
BIN="$TMP_DIR/bin"
mkdir -p "$BIN"
cat >"$BIN/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
[[ "${STUB_GH_FAIL:-0}" != 1 ]] || { echo "stub: gh failed" >&2; exit 1; }
[[ "${1:-}" == api ]] || { echo "stub: 想定外の呼び出し: $*" >&2; exit 1; }
shift
path="" expr="" paginate=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --paginate) paginate=1; shift ;;
    --jq) expr="$2"; shift 2 ;;
    -*) echo "stub: 想定外の引数: $1" >&2; exit 1 ;;
    *) path="$1"; shift ;;
  esac
done
[[ "$path" == "$STUB_PATH" && -n "$expr" ]] || { echo "stub: 照会先が違う: $path" >&2; exit 1; }
total="$(jq length "$STUB_ISSUES")"
start=0
while :; do
  jq --argjson start "$start" '.[$start:$start + 100]' "$STUB_ISSUES" | jq -r "$expr"
  start=$((start + 100))
  [[ "$paginate" -eq 1 && "$start" -lt "$total" ]] || break
done
STUB
# develop の履歴の読み取り（git log）だけを、出力した後で失敗させられる git
cat >"$BIN/git" <<'STUB'
#!/usr/bin/env bash
rc=0
"$STUB_REAL_GIT" "$@" || rc=$?
[[ "${STUB_GIT_LOG_FAIL:-0}" != 1 || "${1:-}" != log ]] || { echo "stub: git log failed" >&2; exit 128; }
exit "$rc"
STUB
chmod +x "$BIN/gh" "$BIN/git"

# ---- fixture リポジトリ --------------------------------------------------------
SSOT_ORIGIN="$TMP_DIR/ssot-origin"
PUB_ORIGIN="$TMP_DIR/pub-origin"
SSOT="$TMP_DIR/ssot"
PUB="$TMP_DIR/pub"
REAL_GIT="$(command -v git)"
NOW=""

add_commit() { # $1=repo $2=ref $3=何秒前か $4=件名。ref が在ればその上へ積む
  local tree sha parent stamp
  tree="$(git -C "$1" mktree </dev/null)"
  stamp="@$((NOW - $3)) +0000"
  if parent="$(git -C "$1" rev-parse --verify --quiet "refs/heads/$2")"; then
    sha="$(GIT_AUTHOR_DATE="$stamp" GIT_COMMITTER_DATE="$stamp" git -C "$1" commit-tree "$tree" -p "$parent" -m "$4")"
  else
    sha="$(GIT_AUTHOR_DATE="$stamp" GIT_COMMITTER_DATE="$stamp" git -C "$1" commit-tree "$tree" -m "$4")"
  fi
  git -C "$1" update-ref "refs/heads/$2" "$sha"
}
history() { # $1=公開側の直近 sync が何秒前か $2=追従コミットが何秒前か（none なら作らない） [$3=件名]
  NOW="$(date -u +%s)" # ケースごとに測り直す（混んだマシンで前のケースが長引いても、窓の境目をまたがない）
  git -C "$PUB_ORIGIN" update-ref -d refs/heads/main
  git -C "$SSOT_ORIGIN" update-ref -d refs/heads/develop
  add_commit "$PUB_ORIGIN" main "$1" "sync: 0123456 を反映"
  add_commit "$SSOT_ORIGIN" develop 900000 "feat: base"
  [[ "$2" == none ]] || add_commit "$SSOT_ORIGIN" develop "$2" "${3:-$SUBJECT_PINNED}"
  # 追従以外のコミットは sync より後でも材料にしない（通常のマージで毎回止まらない）
  add_commit "$SSOT_ORIGIN" develop 1 "knowledge: OBS-001"
}
for repo in "$SSOT_ORIGIN" "$PUB_ORIGIN"; do
  ff_git_fixture_init "$repo" "In Flight Test" "in-flight-test@example.invalid"
done
history 900000 900004
git clone -q --branch develop "$SSOT_ORIGIN" "$SSOT"
git clone -q --branch main "$PUB_ORIGIN" "$PUB"

run_block() {
  (cd "$SSOT" && PUBLIC="$PUB" PATH="$BIN:$PATH" STUB_ISSUES="$ISSUES" \
    STUB_PATH="repos/$ISSUE_REPO/$ISSUE_QUERY" STUB_REAL_GIT="$REAL_GIT" bash "$BLOCK" 2>"$TMP_DIR/err") || true
}
expect_value() { # $1=ラベル $2=yes|no $3=当たった材料 [$4=出力に要る文字列]
  local out
  out="$(run_block)"
  if [[ "$out" == "IN_FLIGHT=$2 / 当たった材料=$3 / "* && "$out" == *"${4:-}"* && "$out" != *"NG:"* ]]; then
    ok "$1 → IN_FLIGHT=$2 / $3"
  else
    bad "$1: 期待 IN_FLIGHT=$2 / $3 ${4:-} / 実際 ${out:-<空>}（stderr: $(tr '\n' ' ' <"$TMP_DIR/err")）"
  fi
}
expect_ng() { # $1=ラベル
  local out
  out="$(run_block)"
  if [[ "$out" == *"NG: 判定材料を取得できない"* && "$out" != *"IN_FLIGHT="* ]]; then
    ok "$1 → 値を出さずに NG"
  else
    bad "$1: NG だけを期待 / 実際 ${out:-<空>}（stderr: $(tr '\n' ' ' <"$TMP_DIR/err")）"
  fi
}

# ---- 成立しない入力（正しく終わった後）----------------------------------------
# 実際のリリースと同じ並び: 追従コミットの数秒後に公開側へ反映が入り、30 分を過ぎた
issues_from
history 1860 1864
expect_value "正しく終わって 31 分後・open の release Issue なし" no なし
issues_from "$STATE_QUEUED"
expect_value "正しく終わって 31 分後・受付中の Issue だけ" no なし
issues_from "$STATE_QUEUED" "$STATE_STOPPED"
expect_value "走行中の Issue はあるが担当がいない（準備の後で止まった回）" no なし
issues_from
history 90000 90004
add_commit "$SSOT_ORIGIN" develop 0 "docs: 変更履歴の説明

$SUBJECT_PINNED"
expect_value "追従の件名が、後から入った別のコミットの本文にだけある" no なし

# ---- 成立する入力 --------------------------------------------------------------
issues_from
history 1680 1684
expect_value "公開側の直近 sync が 28 分前" yes "(a)"
for subject in "$SUBJECT_MAIN" "$SUBJECT_PINNED"; do
  history 7226 7200 "$subject"
  expect_value "追従コミットが develop だけにある（公開側へ未反映）" yes "(b)"
done
issues_from "$STATE_QUEUED" "$STATE_RUNNING"
history 90000 90004
expect_value "別ホストの本実行がゲート中（公開側にも develop にも新しい痕跡なし）" yes "(c)" "102 other-agent@other-host"
history 20 10
expect_value "追従コミットの push 直後・公開側への反映の直前" yes "(a)(b)(c)"
issues_from
idle_body="$(. "$ISSUE_LIB" && issue_body "$STATE_QUEUED" "")"
jq -n --arg body "$idle_body" '[range(100) | {number: (1000 + .), body: $body}]' >"$ISSUES"
raw_issue 2000 "$(. "$ISSUE_LIB" && issue_body "$STATE_RUNNING" "")"
history 90000 90004
expect_value "担当のいる release Issue が 101 件目（2 ページ目）にある" yes "(c)" "2000 other-agent@other-host"
issues_from
git -C "$PUB" config remote.origin.fetch '+refs/heads/none*:refs/remotes/origin/none*'
git -C "$SSOT" config remote.origin.fetch '+refs/heads/none*:refs/remotes/origin/none*'
history 20 10
expect_value "取得設定が main / develop を含まない clone でも最新を読む" yes "(a)(b)"
git -C "$PUB" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
git -C "$SSOT" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'

# ---- 材料が取れない入力 --------------------------------------------------------
# どれも手元には「正しく終わった後」の古い値が残っている。値を出せば no になる並びで測る
issues_from
history 90000 90004
expect_value "対照: 材料が揃っていれば no" no なし
STUB_GH_FAIL=1 expect_ng "release Issue の照会が失敗"
git -C "$PUB" remote set-url origin "$TMP_DIR/absent"
expect_ng "公開側の fetch が失敗（古い origin/main が残っている）"
git -C "$PUB" remote set-url origin "$PUB_ORIGIN"
git -C "$SSOT" remote set-url origin "$TMP_DIR/absent"
expect_ng "develop の fetch が失敗（古い origin/develop が残っている）"
git -C "$SSOT" remote set-url origin "$SSOT_ORIGIN"
history 90000 none
expect_ng "追従コミットが 0 件"
history 90000 90004
STUB_GIT_LOG_FAIL=1 expect_ng "develop の履歴の読み取りが、追従コミットを出した後で失敗"
raw_issue 201 "人が書いた本文"
expect_ng "release Issue の本文に状態 JSON が無い"
echo '[]' >"$ISSUES"
raw_issue 202 '<!-- ff-release-state {"schema":2,"status":"running"} -->'
expect_ng "release Issue の状態 JSON に owner が無い"

if [[ "$FAIL" -gt 0 ]]; then
  echo "✗ in-flight runtime: $FAIL 件失敗 / $PASS 件成功" >&2
  exit 1
fi
echo "✓ in-flight runtime: 全 $PASS 件 pass"
