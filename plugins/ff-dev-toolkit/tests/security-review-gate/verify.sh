#!/usr/bin/env bash
# 空振り検出: security-glob の不在・空、設定の不在（明示）・読めない・yq 不在・キー検査の失敗・review 配下以外への配置・文字列でない / 空の値・未知の値、変更 0 件、根の判定不能を与えると M1 と M3〜M16 が unknown 以外（no への縮退）で、M2 は --check の緑で赤になる（M10 は root 実行者だけ skip）。主担当 codex-cli で security-diff-scan の不在（別スキルだけ・CODEX_HOME の不在・~/.codex も無い）や diff scan の基点の不在（--base も origin/HEAD も無い・解決できない --base）を与えると C4 / C5 / C6a / C14 / C15 が codex-security への縮退で赤になる。主担当 grok-cli で GROK_SUBAGENTS=0 かつ security-diff-scan が無い、またはスキルは在るが PATH に codex が無い回を grok-session にすると K3 / K3b が赤になる。
# 空振り検出: 旧 R（結果の行の書式。Issue 2956）は、security-review の回の書式を出さない・該当なしを含む全ゲートで書式を出す・書式を計画の形（「を実施する」）へ崩す・unsupported の回にも書式を出す・precheck の判定器が未記入の書式（`<N>` / 理由を含む `<…>`）を記録に数える・判定器が置き場所でない `<…>`（`<script>`）を含む記入済みの行まで捨てる、の 6 変異で各 rc=1（2026-11-25 WSL 実測。mutation-harness で detected、対照は 97 件 pass）。現在は R7b で代替書式だけを要求し、専用書式を出さない回（R6〜R8・R7b）は gate の値も照合し、review-route.sh が何も出さない回を緑にしない。
#
# セキュリティに関わる変更の判定と、主担当ホストでの専用ゲートの分岐（Issue `#2391` / `#2392` / `#2393`）。
#
# 固定するもの:
#   S. 分類（scripts/decision-tree/route.sh の security-glob と scripts/review-route.sh の写像）:
#      認証まわりの差分（--git --base の git fixture）は該当 + 根拠の path、docs だけの差分は
#      該当なし、プロジェクト設定の追加パターン・置き換え・env の 3 層が効く
#   G. 分岐: 主担当 claude-code + 該当 → security-review、grok-cli + 該当 → grok-session
#      （担当: grok-cli。「指摘なし」と書かない）、判定できないホスト → unsupported と
#      「未対応（主担当 <cli>」の 1 行、security_review=off → off、該当なし → none
#   B. /security-review の基点: 差分モードの base が origin/HEAD と一致すれば実行、食い違う・
#      origin/HEAD が無い回は unverified（走らせず未確認）、--files は照合しない（unchecked）
#   C. 主担当 codex-cli（CODEX_THREAD_ID。Issue `#2392`）: Codex Security プラグインの
#      security-diff-scan が CODEX_HOME（無ければ ~/.codex）に導入済みなら codex-security で、base の
#      食い違いでは止めない。未導入は unverified と「未確認」の 1 行、他ホストの印と併存すれば unknown
#   M. 針が当たらない入力: 分類・設定を読めない回はすべて unknown（no へ倒さない）で、unknown は
#      ゲートの対象から外れない（none にならない）
#   P. 主担当の既定（ネイティブ）と外部 CLI 用の構成の区別: REVIEW_LANES の値は変えず、REVIEW_LANES_SCOPE と
#      REVIEW_PRIMARY_LINE で読み分けられる。ホストの判定は計画側（review_session_host）と一致する
#   R. 記入例を両経路の判定に渡し、専用・代替の完了、空差分、判定不能を確認する。
# 空振り検出（Issue 3427）: REVIEW_LANES_SCOPE の行を消す変異は 10 件、REVIEW_PRIMARY_LINE の行を消す変異と REVIEW_LANES の full の値を変える変異は各 9 件、計画側の review_session_host を改名する変異は取り出し不能の 1 件を含む 9 件、計画側が印 2 つを受け入れる変異は 1 件、計画側が CLAUDECODE の値を見ない変異は 2 件が赤。印の組み合わせの集合を空にすると件数照合が 1 件赤。無変異対照 120 件は緑（2026-12-28 Linux、実測）。
# 空振り検出: R9c〜R13 は理由だけ・未記入・古い HEAD・別の起点・矛盾を rc 1、R15 は基点不明を unknown と実測。
#
# 規定の正本は docs-template/05-operations/deployment/self-review.md「レビュー担当の選択と
# 利用制限時の継続」の専用セキュリティゲート項。出力行の契約は review-route.sh のヘッダ。
#
# 使い方: bash plugins/ff-dev-toolkit/tests/security-review-gate/verify.sh

set -uo pipefail

SCRIPT_DIR="$(CDPATH= cd -P -- "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(CDPATH= cd -P -- "${SCRIPT_DIR}/../.." && pwd -P)"
REVIEW_ROUTE_SH="${PLUGIN_ROOT}/scripts/review-route.sh"
ROUTER="${PLUGIN_ROOT}/scripts/decision-tree/route.sh"
TREE="${PLUGIN_ROOT}/scripts/decision-tree/tree.tsv"

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "  ✓ $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  ✗ $1"; }

for f in "$REVIEW_ROUTE_SH" "$ROUTER" "$TREE"; do
  [ -s "$f" ] || { echo "✗ 検査対象がありません: $f" >&2; exit 1; }
done
command -v git >/dev/null 2>&1 || { echo "✗ git がありません（--git fixture を作れない）" >&2; exit 1; }

if ! TEST_TMP="$(mktemp -d "${TMPDIR:-/tmp}/security-review-gate.XXXXXX" 2>&1)" || [ ! -d "$TEST_TMP" ]; then
  echo "✗ 一時ディレクトリを作れません: ${TEST_TMP}" >&2
  exit 1
fi
trap 'chmod -R u+rwx "$TEST_TMP" 2>/dev/null; rm -rf "$TEST_TMP"' EXIT

# 実行環境の設定・ホスト判定を持ち込まない。各検査が必要な env だけを前置する
run_gate() { # [VAR=値 ...] -- <review-route.sh の引数...>
  local envs=()
  while [ $# -gt 0 ] && [ "$1" != "--" ]; do envs+=("$1"); shift; done
  [ "${1:-}" = "--" ] && shift
  RC=0
  OUT="$(cd "$CWD" && env -u FF_JEV_MODE -u FF_JEV_POINTS -u FF_JEV_ENABLED \
    -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT \
    -u CLAUDECODE -u GROK_AGENT -u GROK_SUBAGENTS -u CODEX_THREAD_ID -u CODEX_HOME -u ANTIGRAVITY_AGENT -u MULTI_AGENT_CONFIG \
    -u MULTI_AGENT_SECURITY_GLOB -u MULTI_AGENT_SECURITY_GLOB_EXTRA -u MULTI_AGENT_SECURITY_REVIEW \
    -u WORKFLOW_TIER_BASE ${envs[@]+"${envs[@]}"} \
    bash "$REVIEW_ROUTE_SH" "$@" 2>"$TEST_TMP/stderr")" || RC=$?
}
kv() { printf '%s\n' "$OUT" | awk -F= -v k="$1" '!done && $1 == k { sub(/^[^=]*=/, ""); print; done = 1 }'; }
all() { printf '%s\n' "$OUT" | awk -v k="$1=" 'index($0, k) == 1 { print substr($0, length(k) + 1) }'; }
assert_gate() { # <label> <sensitive> <gate>
  if [ "$(kv REVIEW_SECURITY_SENSITIVE)" = "$2" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "$3" ]; then
    ok "$1"
  else
    bad "$1: rc=$RC sensitive=[$(kv REVIEW_SECURITY_SENSITIVE)] gate=[$(kv REVIEW_SECURITY_GATE)] line=[$(kv REVIEW_SECURITY_REPORT_LINE)]"
  fi
}

# ---- git fixture: base ブランチと、認証まわり / docs だけを変えた 2 ブランチ -----------------
REPO="$TEST_TMP/repo"
# shellcheck source=../lib/git-fixture.sh
. "${SCRIPT_DIR}/../lib/git-fixture.sh" || { echo "✗ tests/lib/git-fixture.sh を読めません" >&2; exit 1; }
ff_git_fixture_init "$REPO" || { echo "✗ git fixture を初期化できません" >&2; exit 1; }
mkdir -p "$REPO/src/auth" "$REPO/src/lib" "$REPO/docs"
(
  cd "$REPO" || exit 1
  git symbolic-ref HEAD refs/heads/base \
    && printf 'a\n' > src/lib/util.ts && printf 'a\n' > src/auth/login.ts && printf 'a\n' > docs/guide.md \
    && git add -A && git commit -qm base \
    && git checkout -qb auth-change && printf 'b\n' >> src/auth/login.ts && printf 'b\n' >> src/lib/util.ts \
    && git commit -qam auth \
    && git checkout -q base && git checkout -qb docs-change && printf 'b\n' >> docs/guide.md \
    && git commit -qam docs \
    && git update-ref refs/remotes/origin/base base \
    && git update-ref refs/remotes/origin/other docs-change \
    && git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/base
) >/dev/null 2>&1 || { echo "✗ git fixture を作れません" >&2; exit 1; }
CWD="$REPO"

echo "security-review-gate S: 分類"
git -C "$REPO" checkout -q auth-change
run_gate CLAUDECODE=1 -- --git --base base
if [ "$RC" -eq 0 ] && [ "$(kv REVIEW_SECURITY_SENSITIVE)" = "yes" ] && [ "$(all REVIEW_SECURITY_EVIDENCE)" = "src/auth/login.ts" ]; then
  ok "S1 認証まわりの差分（--git --base）は該当で、根拠の path は該当したファイルだけ"
else
  bad "S1 認証まわり: rc=$RC sensitive=[$(kv REVIEW_SECURITY_SENSITIVE)] evidence=[$(all REVIEW_SECURITY_EVIDENCE)]"
fi
case "$(kv REVIEW_SECURITY_REPORT_LINE)" in
  "専用セキュリティゲート: /security-review を実行する（根拠: src/auth/login.ts）") ok "S2 報告行に根拠の path が出る" ;;
  *) bad "S2 報告行: [$(kv REVIEW_SECURITY_REPORT_LINE)]" ;;
esac
git -C "$REPO" checkout -q docs-change
run_gate CLAUDECODE=1 -- --git --base base
assert_gate "S3 docs だけの差分は該当なし（ゲート none）" no none
[ "$(kv REVIEW_SECURITY_REPORT_LINE)" = "専用セキュリティゲート: 対象外（該当変更なし）" ] \
  && ok "S4 該当なしの報告行は「対象外（該当変更なし）」" || bad "S4 該当なしの報告行: [$(kv REVIEW_SECURITY_REPORT_LINE)]"
run_gate CLAUDECODE=1 -- --files docs/auth-guide.md SECURITY.md
assert_gate "S5 docs-glob に当たる path は名前に auth / security を含んでも該当にしない" no none
run_gate CLAUDECODE=1 -- --files src/Middleware/AUTH.TS
assert_gate "S6 大文字小文字を区別しない" yes security-review

CFG="$TEST_TMP/agent-config.yaml"
run_gate CLAUDECODE=1 -- --files app/ledger/post.rb
assert_gate "S7 既定のパターンに当たらない path は該当なし（S8 の対照）" no none
printf 'review:\n  security_glob_extra: "app/ledger/*"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
if [ "$(kv REVIEW_SECURITY_SENSITIVE)" = "yes" ] && [ "$(all REVIEW_SECURITY_EVIDENCE)" = "app/ledger/post.rb" ]; then
  ok "S8 プロジェクト設定の review.security_glob_extra で追加したパターンで該当になる"
else
  bad "S8 追加パターン: sensitive=[$(kv REVIEW_SECURITY_SENSITIVE)] evidence=[$(all REVIEW_SECURITY_EVIDENCE)]"
fi
mkdir -p "$REPO/.claude"
cp "$CFG" "$REPO/.claude/agent-config.yaml"
run_gate CLAUDECODE=1 -- --files app/ledger/post.rb
assert_gate "S9 MULTI_AGENT_CONFIG が無ければ <repo>/.claude/agent-config.yaml を読む" yes security-review
rm -f "$REPO/.claude/agent-config.yaml"
printf 'review:\n  security_glob: "app/ledger/*"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files src/auth/login.ts
assert_gate "S10 review.security_glob は既定を置き換える（既定の *auth* が外れる）" no none
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" "MULTI_AGENT_SECURITY_GLOB=src/*" -- --files src/auth/login.ts
assert_gate "S11 env はプロジェクト設定より優先する" yes security-review
run_gate CLAUDECODE=1 "MULTI_AGENT_SECURITY_GLOB_EXTRA=app/ledger/*" -- --files app/ledger/post.rb
assert_gate "S12 env の MULTI_AGENT_SECURITY_GLOB_EXTRA だけでも追加できる" yes security-review
printf 'review: {security_glob_extra: "app/ledger/*"}\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
assert_gate "S13 フロー形式（review: {security_glob_extra: …}）のキーも読む" yes security-review
printf 'review:\n  "security_glob_extra": "app/ledger/*"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
assert_gate "S14 引用付きのキーも読む" yes security-review
run_gate CLAUDECODE=1 -- --files src/auth/a.ts src/session/b.ts docs/auth.md
if [ "$(all REVIEW_SECURITY_EVIDENCE | awk 'NF { n++ } END { print n + 0 }')" = "2" ] \
  && [ "$(kv REVIEW_SECURITY_REPORT_LINE)" = "専用セキュリティゲート: /security-review を実行する（根拠: src/auth/a.ts ほか 1 件）" ]; then
  ok "S15 根拠が複数なら 1 行 1 path で全件を出し、報告行は「ほか N 件」"
else
  bad "S15 複数の根拠: evidence=[$(all REVIEW_SECURITY_EVIDENCE)] line=[$(kv REVIEW_SECURITY_REPORT_LINE)]"
fi

echo "security-review-gate G: 主担当ホストでの分岐"
run_gate CLAUDECODE=1 -- --files src/auth/login.ts
[ "$(kv REVIEW_PRIMARY_HOST)" = "claude-code" ] && ok "G1 CLAUDECODE=1 は主担当 claude-code" || bad "G1 主担当: [$(kv REVIEW_PRIMARY_HOST)]"
run_gate GROK_AGENT=1 -- --files src/auth/login.ts
assert_gate "G2 主担当 grok-cli で該当 → grok-session" yes grok-session
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$line" in
  "専用セキュリティゲート: grok CLI のセッション内レビューを実行する（担当: grok-cli。対象: --files の変更。根拠: src/auth/login.ts）")
    case "$line" in *指摘なし*) bad "G3 実行行が「指摘なし」を含む: [$line]" ;; *) ok "G3 報告行は担当 grok-cli と対象を出し、「指摘なし」と書かない" ;; esac ;;
  *) bad "G3 報告行: [$line]" ;;
esac
run_gate -- --files src/auth/login.ts
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
if [ "$(kv REVIEW_PRIMARY_HOST)" = "unknown" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "unsupported" ]; then
  case "$line" in
    *"未対応（主担当 unknown"*) case "$line" in *指摘なし*) bad "G4 「指摘なし」を含む: [$line]" ;; *) ok "G4 ホストを判定できない回は unknown / unsupported と「未対応（主担当 unknown」（黙って省略しない）" ;; esac ;;
    *) bad "G4 判定できないホストの報告行: [$line]" ;;
  esac
else
  bad "G4 判定できないホスト: host=[$(kv REVIEW_PRIMARY_HOST)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
run_gate CLAUDECODE=1 GROK_AGENT=1 -- --files src/auth/login.ts
[ "$(kv REVIEW_PRIMARY_HOST)" = "unknown" ] && ok "G5 両方の印が立つ回は入れ子の向きが分からないので unknown" || bad "G5 両方: [$(kv REVIEW_PRIMARY_HOST)]"
run_gate CLAUDECODE=1 MULTI_AGENT_SECURITY_REVIEW=off -- --files src/auth/login.ts
assert_gate "G6 security_review=off（env）は判定を出したうえで off" yes off
printf 'review:\n  security_review: "off"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files src/auth/login.ts
assert_gate "G7 security_review=off（プロジェクト設定）" yes off
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" MULTI_AGENT_SECURITY_REVIEW=auto -- --files src/auth/login.ts
assert_gate "G8 env の auto はプロジェクト設定の off より優先する" yes security-review
run_gate CLAUDECODE=1 -- --files src/auth/login.ts --lines 40
[ "$RC" -eq 0 ] && [ "$(kv REVIEW_ROUTE)" = "full" ] && [ "$(kv REVIEW_LANES)" = "codex:1+claude:4" ] \
  && ok "G9 専用ゲートの行は経路（REVIEW_ROUTE / LANES）を変えない" || bad "G9 経路: rc=$RC route=[$(kv REVIEW_ROUTE)]"

echo "security-review-gate B: /security-review の基点（origin/HEAD）と base の照合"
git -C "$REPO" checkout -q auth-change
run_gate CLAUDECODE=1 -- --git --base origin/base
[ "$(kv REVIEW_SECURITY_BASE_CHECK)" = "match" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "security-review" ] \
  && ok "B1 base が origin/HEAD と一致 → match / security-review" || bad "B1 一致: check=[$(kv REVIEW_SECURITY_BASE_CHECK)] gate=[$(kv REVIEW_SECURITY_GATE)]"
run_gate CLAUDECODE=1 -- --git --base origin/other
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
if [ "$(kv REVIEW_SECURITY_BASE_CHECK)" = "mismatch" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ]; then
  case "$line" in
    *"未確認（/security-review の基点 origin/base が base origin/other と食い違います"*) ok "B2 base が origin/HEAD と食い違う → unverified と「未確認」の 1 行（走らせない）" ;;
    *) bad "B2 食い違いの報告行: [$line]" ;;
  esac
else
  bad "B2 食い違い: check=[$(kv REVIEW_SECURITY_BASE_CHECK)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
git -C "$REPO" symbolic-ref --delete refs/remotes/origin/HEAD
run_gate CLAUDECODE=1 -- --git --base origin/base
[ "$(kv REVIEW_SECURITY_BASE_CHECK)" = "no-origin-head" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ] \
  && ok "B3 origin/HEAD が無い → unverified（/security-review はそのままでは動かない）" || bad "B3 origin/HEAD なし: check=[$(kv REVIEW_SECURITY_BASE_CHECK)] gate=[$(kv REVIEW_SECURITY_GATE)]"
git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/base
run_gate CLAUDECODE=1 -- --files src/auth/login.ts
[ "$(kv REVIEW_SECURITY_BASE_CHECK)" = "unchecked" ] && ok "B4 --files は base を持たないので unchecked" || bad "B4 --files: [$(kv REVIEW_SECURITY_BASE_CHECK)]"
run_gate GROK_AGENT=1 -- --git --base origin/other
[ "$(kv REVIEW_SECURITY_BASE_CHECK)" = "mismatch" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "grok-session" ] \
  && ok "B5 主担当 grok-cli は origin/HEAD の食い違いでは止めない（対象範囲は --base）" \
  || bad "B5 grok + 食い違い: check=[$(kv REVIEW_SECURITY_BASE_CHECK)] gate=[$(kv REVIEW_SECURITY_GATE)]"
# 名前が揃っていても指すコミットが違えば食い違い（ローカルの base が origin より古い回）
git -C "$REPO" update-ref refs/remotes/origin/base docs-change
run_gate CLAUDECODE=1 -- --git --base base
[ "$(kv REVIEW_SECURITY_BASE_CHECK)" = "mismatch" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ] \
  && ok "B6 base と origin/HEAD は名前ではなくコミットで照合する（名前一致・コミット不一致 → mismatch）" \
  || bad "B6 コミット照合: check=[$(kv REVIEW_SECURITY_BASE_CHECK)] gate=[$(kv REVIEW_SECURITY_GATE)]"
git -C "$REPO" update-ref refs/remotes/origin/base base
# 決定木のルータが無い配置: 何も判定できないので unknown / unverified と未確認の 1 行、exit 2
NOROUTER="$TEST_TMP/norouter"
mkdir -p "$NOROUTER/scripts" "$NOROUTER/.claude-plugin"
cp "$REVIEW_ROUTE_SH" "$NOROUTER/scripts/"
cp "$PLUGIN_ROOT/.claude-plugin/plugin.json" "$NOROUTER/.claude-plugin/"
RC=0
OUT="$(cd "$CWD" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u ANTIGRAVITY_AGENT CLAUDECODE=1 bash "$NOROUTER/scripts/review-route.sh" --files src/auth/login.ts 2>/dev/null)" || RC=$?
[ "$RC" -eq 2 ] && [ "$(kv REVIEW_SECURITY_SENSITIVE)" = "unknown" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ] \
  && [ "$(kv REVIEW_SECURITY_REPORT_LINE)" = "専用セキュリティゲート: 未確認（判定不能: 決定木のルータがありません）" ] \
  && ok "B7 ルータが無い配置は unknown / unverified と「未確認」の 1 行で exit 2" \
  || bad "B7 ルータ不在: rc=$RC gate=[$(kv REVIEW_SECURITY_GATE)] line=[$(kv REVIEW_SECURITY_REPORT_LINE)]"
[ "$(kv REVIEW_LANES_SCOPE)" = "host" ] && [ "$(kv REVIEW_PRIMARY_LINE)" = "主担当レビュー: 判定不能（決定木のルータがありません）" ] \
  && ok "B8 ルータが無い配置も、レーンの範囲と主担当の行を欠かさず判定不能と書く" \
  || bad "B8 ルータ不在: scope=[$(kv REVIEW_LANES_SCOPE)] line=[$(kv REVIEW_PRIMARY_LINE)]"

echo "security-review-gate P: 主担当ホストの既定と、外部 CLI 用の構成の区別"
# REVIEW_LANES の値は変えずに、外部 CLI 用の構成であることと主担当を並べて出す（Issue 3427）。
# 主担当の判定は scripts/lib/multi-agent-advice.sh の review_session_host と 2 か所にあるので、
# 同じ印から同じ答え（判定不能は向こうが空、こちらが unknown）になることも照合する
ADVICE_LIB="${PLUGIN_ROOT}/scripts/lib/multi-agent-advice.sh"
SESSION_HOST_FN="$(awk '/^review_session_host\(\) \{$/ { p = 1 } p { print } p && /^}$/ { exit }' "$ADVICE_LIB")"
case "$SESSION_HOST_FN" in
  "review_session_host() {"*"}") ok "P0 review_session_host を取り出せる" ;;
  *) bad "P0 ${ADVICE_LIB} から review_session_host を取り出せない（一致の照合が成立しない）" ;;
esac
session_host() { # <NAME=値...> → review_session_host の答え（空は unknown）
  local got
  got="$(env -u CLAUDECODE -u CODEX_THREAD_ID -u GROK_AGENT -u ANTIGRAVITY_AGENT "$@" \
    bash -c "set -euo pipefail; ${SESSION_HOST_FN}"$'\n''review_session_host')" || { printf 'error'; return 0; }
  printf '%s' "${got:-unknown}"
}
P_LANES_NOTE="。REVIEW_LANES は外部 CLI 経路（multi-review.sh --route）の構成で、主担当を切り替えない"
P_UNKNOWN="判定不能（ホストの印が無いか 2 つ以上ある）"
P_COUNT=0
while IFS='|' read -r p_name p_marks p_host; do
  [ -n "$p_name" ] || continue
  P_COUNT=$((P_COUNT + 1))
  if [ "$p_host" = unknown ]; then p_text="$P_UNKNOWN"; else p_text="${p_host} のネイティブレビュー（既定）"; fi
  # shellcheck disable=SC2086 # 印は空白区切りの NAME=値 の並びとして渡す
  run_gate $p_marks -- --files src/lib/util.ts --lines 40
  # shellcheck disable=SC2086 # 同上（X=1 は印が空の回に env へ渡す無関係な変数）
  p_session="$(session_host X=1 $p_marks)"
  if [ "$RC" -eq 0 ] && [ "$(kv REVIEW_LANES)" = "codex:1+claude:4" ] && [ "$(kv REVIEW_LANES_SCOPE)" = "external-cli" ] \
    && [ "$(kv REVIEW_PRIMARY_HOST)" = "$p_host" ] && [ "$(kv REVIEW_PRIMARY_LINE)" = "主担当レビュー: ${p_text}${P_LANES_NOTE}" ] \
    && [ "$p_session" = "$p_host" ]; then
    ok "P1 full（${p_name}）: 構成は外部 CLI 用、主担当は ${p_host} と読み分けられ、計画側の判定とも一致する"
  else
    bad "P1 full（${p_name}）: rc=$RC lanes=[$(kv REVIEW_LANES)] scope=[$(kv REVIEW_LANES_SCOPE)] host=[$(kv REVIEW_PRIMARY_HOST)] line=[$(kv REVIEW_PRIMARY_LINE)] 計画側=[${p_session}]"
  fi
done <<'P_CASES'
Codex|CODEX_THREAD_ID=t-1|codex-cli
Claude Code|CLAUDECODE=1|claude-code
grok|GROK_AGENT=1|grok-cli
Google Antigravity|ANTIGRAVITY_AGENT=1|antigravity-cli
印なし||unknown
印が 2 つ|CLAUDECODE=1 CODEX_THREAD_ID=t-1|unknown
印の値が 1 でない|CLAUDECODE=0 ANTIGRAVITY_AGENT=0|unknown
無効な印と有効な印|CLAUDECODE=0 CODEX_THREAD_ID=t-1|codex-cli
P_CASES
[ "$P_COUNT" -eq 8 ] && ok "P1 の印の組み合わせ 8 件をすべて回した" || bad "P1 の印の組み合わせが 8 件ではない: ${P_COUNT}"
run_gate CODEX_THREAD_ID=t-1 -- --files docs/guide.md --lines 3
[ "$(kv REVIEW_ROUTE)" = "fast" ] && [ "$(kv REVIEW_LANES)" = "parent-read+codex:1" ] && [ "$(kv REVIEW_LANES_SCOPE)" = "external-cli" ] \
  && ok "P2 fast も外部 CLI 用の構成と示し、REVIEW_LANES の値は変えない" \
  || bad "P2 fast: route=[$(kv REVIEW_ROUTE)] lanes=[$(kv REVIEW_LANES)] scope=[$(kv REVIEW_LANES_SCOPE)]"
: > "$TEST_TMP/empty-p.txt"
run_gate CODEX_THREAD_ID=t-1 -- --files-from "$TEST_TMP/empty-p.txt"
[ "$(kv REVIEW_ROUTE)" = "none" ] && [ "$(kv REVIEW_LANES_SCOPE)" = "host" ] && [ "$(kv REVIEW_PRIMARY_LINE)" = "主担当レビュー: codex-cli のネイティブレビュー（既定）" ] \
  && ok "P3 none はレーンの範囲が host で、外部 CLI 用の構成の注記を付けない" \
  || bad "P3 none: route=[$(kv REVIEW_ROUTE)] scope=[$(kv REVIEW_LANES_SCOPE)] line=[$(kv REVIEW_PRIMARY_LINE)]"

echo "security-review-gate C: 主担当 codex-cli の専用ゲート（Codex Security の security-diff-scan）"
# 導入済みの Codex Security プラグインを模す CODEX_HOME と、導入していない CODEX_HOME
CODEX_ON="$TEST_TMP/codex-on"
mkdir -p "$CODEX_ON/plugins/cache/openai-curated-remote/codex-security/0.1.32/skills/security-diff-scan"
printf -- '---\nname: security-diff-scan\n---\n' > "$CODEX_ON/plugins/cache/openai-curated-remote/codex-security/0.1.32/skills/security-diff-scan/SKILL.md"
CODEX_OFF="$TEST_TMP/codex-off"
# プラグインの置き場はあるが security-diff-scan が無い（別スキルだけ）— ディレクトリの有無で導入と読まない
mkdir -p "$CODEX_OFF/plugins/cache/openai-curated-remote/codex-security/0.1.32/skills/security-scan"
printf -- '---\nname: security-scan\n---\n' > "$CODEX_OFF/plugins/cache/openai-curated-remote/codex-security/0.1.32/skills/security-scan/SKILL.md"
git -C "$REPO" checkout -q auth-change
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" -- --git --base origin/base
if [ "$RC" -eq 0 ] && [ "$(kv REVIEW_PRIMARY_HOST)" = "codex-cli" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "codex-security" ]; then
  ok "C1 CODEX_THREAD_ID が立つ回は主担当 codex-cli で、該当なら codex-security（exit 0）"
else
  bad "C1 codex: rc=$RC host=[$(kv REVIEW_PRIMARY_HOST)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
[ "$(kv REVIEW_SECURITY_REPORT_LINE)" = "専用セキュリティゲート: Codex Security の security-diff-scan を実行する（対象: origin/base...HEAD。根拠: src/auth/login.ts）" ] \
  && ok "C2 報告行は diff scan の対象範囲（base...HEAD）と根拠の path を出す" || bad "C2 報告行: [$(kv REVIEW_SECURITY_REPORT_LINE)]"
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" -- --git --base origin/other
assert_gate "C3 base が origin/HEAD と食い違っても codex-security（diff scan は base を明示で受ける）" yes codex-security
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_OFF" -- --git --base origin/base
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
if [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ]; then
  case "$line" in
    *"未確認（Codex Security プラグインの security-diff-scan が ${CODEX_OFF}/plugins/cache にありません"*)
      case "$line" in *指摘なし*) bad "C4 未導入の行が「指摘なし」を含む: [$line]" ;; *) ok "C4 security-diff-scan が無い CODEX_HOME（別スキルだけ）→ unverified と「未確認」の 1 行" ;; esac ;;
    *) bad "C4 未導入の報告行: [$line]" ;;
  esac
else
  bad "C4 未導入: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]"
fi
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$TEST_TMP/no-such-codex-home" -- --files src/auth/login.ts
assert_gate "C5 存在しない CODEX_HOME → unverified（導入済みと読まない）" yes unverified
run_gate CODEX_THREAD_ID=t-1 "HOME=$CODEX_ON/.." -- --files src/auth/login.ts
assert_gate "C6a 対照: CODEX_HOME も ~/.codex も無い → unverified" yes unverified
mkdir -p "$TEST_TMP/home-on"
ln -s "$CODEX_ON" "$TEST_TMP/home-on/.codex"
run_gate CODEX_THREAD_ID=t-1 "HOME=$TEST_TMP/home-on" -- --files src/auth/login.ts
assert_gate "C6 CODEX_HOME が無ければ ~/.codex を見る" yes codex-security
[ "$(kv REVIEW_SECURITY_REPORT_LINE)" = "専用セキュリティゲート: Codex Security の security-diff-scan を実行する（対象: --files の変更。根拠: src/auth/login.ts）" ] \
  && ok "C7 --files は base を持たないので対象を「--files の変更」と書く" || bad "C7 --files の報告行: [$(kv REVIEW_SECURITY_REPORT_LINE)]"
git -C "$REPO" checkout -q docs-change
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" -- --git --base origin/base
assert_gate "C8 主担当 codex-cli で該当なし → none（対象外）" no none
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" MULTI_AGENT_SECURITY_REVIEW=off -- --files src/auth/login.ts
assert_gate "C9 主担当 codex-cli でも security_review=off → off" yes off
: > "$TEST_TMP/empty-c.txt"
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" -- --files-from "$TEST_TMP/empty-c.txt"
assert_gate "C10 判定不能（変更 0 件）でも none へ倒さず codex-security" unknown codex-security
run_gate CODEX_THREAD_ID=t-1 CLAUDECODE=1 "CODEX_HOME=$CODEX_ON" -- --files src/auth/login.ts
if [ "$(kv REVIEW_PRIMARY_HOST)" = "unknown" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "unsupported" ]; then
  ok "C11 CODEX_THREAD_ID と CLAUDECODE=1 が両方立つ回は入れ子の向きが分からないので unknown / unsupported"
else
  bad "C11 入れ子: host=[$(kv REVIEW_PRIMARY_HOST)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
run_gate CODEX_THREAD_ID=t-1 GROK_AGENT=1 "CODEX_HOME=$CODEX_ON" -- --files src/auth/login.ts
[ "$(kv REVIEW_PRIMARY_HOST)" = "unknown" ] && ok "C12 CODEX_THREAD_ID と GROK_AGENT が両方立つ回も unknown" || bad "C12 入れ子: [$(kv REVIEW_PRIMARY_HOST)]"
run_gate CODEX_THREAD_ID= "CODEX_HOME=$CODEX_ON" -- --files src/auth/login.ts
[ "$(kv REVIEW_PRIMARY_HOST)" = "unknown" ] && ok "C13 空の CODEX_THREAD_ID は Codex の印にしない" || bad "C13 空: [$(kv REVIEW_PRIMARY_HOST)]"
# 差分モードで diff scan の基点を決められない回は、範囲の無い実行指示を出さない（根は origin/develop 等へ戻って分類する）
git -C "$REPO" checkout -q auth-change
git -C "$REPO" symbolic-ref --delete refs/remotes/origin/HEAD
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" -- --git
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$(kv REVIEW_SECURITY_GATE)|$line" in
  "unverified|"*"未確認（diff scan の基点を解決できません"*) ok "C14 --base も WORKFLOW_TIER_BASE も origin/HEAD も無い --git → unverified（範囲を書けない実行指示を出さない）" ;;
  *) bad "C14 基点なし: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]" ;;
esac
git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/base
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" -- --git --base no-such-ref
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$(kv REVIEW_SECURITY_GATE)|$line" in
  "unverified|"*"未確認（diff scan の基点 no-such-ref を解決できません"*) ok "C15 解決できない --base → unverified と基点の名指し" ;;
  *) bad "C15 解決できない base: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]" ;;
esac
run_gate CODEX_THREAD_ID=t-1 CODEX_HOME= "HOME=$TEST_TMP/home-on" -- --files src/auth/login.ts
assert_gate "C16 空の CODEX_HOME は未設定と同じく ~/.codex を見る" yes codex-security
run_gate CODEX_THREAD_ID=t-1 CODEX_HOME= HOME= -- --files src/auth/login.ts
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$(kv REVIEW_SECURITY_GATE)|$line" in
  "unverified|"*"CODEX_HOME も HOME も無いため"*) ok "C17 CODEX_HOME も HOME も空 → unverified と探せない理由の名指し" ;;
  *) bad "C17 探し場所なし: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]" ;;
esac

echo "security-review-gate K: 主担当 grok-cli の専用ゲート（セッション内レビュー）"
git -C "$REPO" checkout -q docs-change
run_gate GROK_AGENT=1 -- --git --base origin/base
assert_gate "K1 主担当 grok-cli で該当なし → none（対象外。ゲートは実行しない）" no none
[ "$(kv REVIEW_SECURITY_REPORT_LINE)" = "専用セキュリティゲート: 対象外（該当変更なし）" ] \
  && ok "K1a 該当なしの報告行は「対象外（該当変更なし）」" || bad "K1a 報告行: [$(kv REVIEW_SECURITY_REPORT_LINE)]"
git -C "$REPO" checkout -q auth-change
run_gate GROK_AGENT=1 MULTI_AGENT_SECURITY_REVIEW=off -- --files src/auth/login.ts
assert_gate "K2 主担当 grok-cli でも security_review=off → off" yes off
: > "$TEST_TMP/empty-k.txt"
run_gate GROK_AGENT=1 -- --files-from "$TEST_TMP/empty-k.txt"
assert_gate "K2a 判定不能（変更 0 件）でも none へ倒さず grok-session" unknown grok-session
# K3 / K4 / K5 / K8 は「PATH に codex がある」回なので、実機の codex の有無に頼らずスタブを PATH の
# 先頭へ置く。頼ると codex の無い runner（週次 CI）で K4 / K5 / K8 が赤になり、K3 は codex の不在だけで
# 緑になる（security-diff-scan の不在を測らない）
CODEX_STUB_BIN="$TEST_TMP/codex-stub-bin"
mkdir -p "$CODEX_STUB_BIN"
printf '#!/bin/sh\nexit 0\n' > "$CODEX_STUB_BIN/codex"
chmod +x "$CODEX_STUB_BIN/codex"
WITHCODEX_PATH="$CODEX_STUB_BIN:$PATH"
run_gate GROK_AGENT=1 GROK_SUBAGENTS=0 "CODEX_HOME=$CODEX_OFF" "PATH=$WITHCODEX_PATH" -- --files src/auth/login.ts
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
if [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ]; then
  case "$line" in
    *"codex が PATH にありません"*) bad "K3 スタブの codex が PATH に届いていない: [$line]" ;;
    *"未確認（実行できる CLI なし"*"security-diff-scan が"*"にありません"*)
      case "$line" in
        *指摘なし*) bad "K3 「実行できる CLI なし」の行が「指摘なし」を含む: [$line]" ;;
        *) ok "K3 GROK_SUBAGENTS=0 で security-diff-scan が無い → unverified と「実行できる CLI なし」（指摘なしと書かない）" ;;
      esac ;;
    *) bad "K3 報告行: [$line]" ;;
  esac
else
  bad "K3 無効 + プラグインなし: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]"
fi
NOCODEX_PATH="$TEST_TMP/nocodex-bin"
mkdir -p "$NOCODEX_PATH"
for tool in bash env git awk grep sed cat tr mktemp dirname rm cut sort; do
  p="$(command -v "$tool" 2>/dev/null)" && [ -n "$p" ] && ln -s "$p" "$NOCODEX_PATH/$tool"
done
run_gate GROK_AGENT=1 GROK_SUBAGENTS=0 "CODEX_HOME=$CODEX_ON" "PATH=$NOCODEX_PATH" -- --files src/auth/login.ts
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
if [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ]; then
  case "$line" in
    *"実行できる CLI なし"*"codex が PATH にありません"*) ok "K3b スキルは在るが PATH に codex が無い → unverified（grok-session へ縮退しない）" ;;
    *) bad "K3b 報告行: [$line]" ;;
  esac
else
  bad "K3b PATH に codex が無い: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]"
fi
run_gate GROK_AGENT=1 GROK_SUBAGENTS=0 "CODEX_HOME=$CODEX_ON" "PATH=$WITHCODEX_PATH" -- --files src/auth/login.ts
if [ "$(kv REVIEW_SECURITY_GATE)" = "codex-security" ] && [ "$(kv REVIEW_PRIMARY_HOST)" = "grok-cli" ]; then
  line="$(kv REVIEW_SECURITY_REPORT_LINE)"
  case "$line" in
    "専用セキュリティゲート: Codex Security の security-diff-scan を実行する（担当: codex-cli。対象: --files の変更。根拠: src/auth/login.ts）")
      ok "K4 セッション内レビューが無効で security-diff-scan と codex が使える → 担当 codex-cli" ;;
    *) bad "K4 報告行: [$line]" ;;
  esac
else
  bad "K4 フォールバック: host=[$(kv REVIEW_PRIMARY_HOST)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
run_gate GROK_AGENT=1 GROK_SUBAGENTS=0 "CODEX_HOME=$CODEX_ON" "PATH=$WITHCODEX_PATH" -- --git --base origin/other
assert_gate "K5 フォールバックの diff scan も origin/HEAD の食い違いでは止めない" yes codex-security
git -C "$REPO" symbolic-ref --delete refs/remotes/origin/HEAD
run_gate GROK_AGENT=1 -- --git
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$(kv REVIEW_SECURITY_GATE)|$line" in
  "unverified|"*"未確認（セッション内レビューの基点を解決できません"*) ok "K6 セッション内レビューの基点が無い --git → unverified（範囲を書けない実行指示を出さない）" ;;
  *) bad "K6 基点なし: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]" ;;
esac
git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/base
run_gate GROK_AGENT=1 -- --git --base no-such-ref
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$(kv REVIEW_SECURITY_GATE)|$line" in
  "unverified|"*"未確認（セッション内レビューの基点 no-such-ref を解決できません"*) ok "K7 解決できない --base → unverified と基点の名指し" ;;
  *) bad "K7 解決できない base: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]" ;;
esac
git -C "$REPO" symbolic-ref --delete refs/remotes/origin/HEAD
run_gate GROK_AGENT=1 GROK_SUBAGENTS=0 "CODEX_HOME=$CODEX_ON" "PATH=$WITHCODEX_PATH" -- --git
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$(kv REVIEW_SECURITY_GATE)|$line" in
  "unverified|"*"未確認（diff scan の基点を解決できません"*)
    case "$line" in
      *"実行できる CLI なし"*) bad "K8 基点が無い回を「実行できる CLI なし」と書いた: [$line]" ;;
      *) ok "K8 フォールバック先の基点が無い --git → unverified（実行できる CLI なし、にはしない）" ;;
    esac ;;
  *) bad "K8 フォールバックの基点なし: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]" ;;
esac
git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/base

echo "security-review-gate M: 針が当たらない入力は unknown（no へ倒さない）"
NOSEC_TREE="$TEST_TMP/tree-nosec.tsv"
awk -F'\t' '!($1 == "rule" && $3 == "security-glob")' "$TREE" > "$NOSEC_TREE"
run_gate CLAUDECODE=1 -- --files src/auth/login.ts --tree "$NOSEC_TREE"
assert_gate "M1 木データに security-glob が無い → unknown（ゲートの対象のまま）" unknown security-review
RC=0; bash "$ROUTER" --check --tree "$NOSEC_TREE" --plugin-root "$PLUGIN_ROOT" >"$TEST_TMP/check.out" 2>&1 || RC=$?
[ "$RC" -eq 1 ] && grep -q 'rule security-glob がありません' "$TEST_TMP/check.out" \
  && ok "M2 route.sh --check は security-glob の欠落を赤にする" || bad "M2 --check: rc=$RC"
run_gate CLAUDECODE=1 "MULTI_AGENT_SECURITY_GLOB= " -- --files src/auth/login.ts
assert_gate "M3 空白だけの security-glob → unknown" unknown security-review
printf 'tasks:\n  review:\n    security_glob_extra: "app/ledger/*"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
assert_gate "M4 security_* キーを review 配下以外（tasks.review）に置いた → unknown" unknown security-review
printf 'review:\n  security_review: false\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
assert_gate "M5 文字列でない値（YAML の false）→ unknown（off にも auto にも読み替えない）" unknown security-review
printf 'review:\n  security_glob_extra:\n    - "app/ledger/*"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
assert_gate "M6 YAML リストのパターン → unknown" unknown security-review
run_gate CLAUDECODE=1 MULTI_AGENT_SECURITY_REVIEW=disabled -- --files app/ledger/post.rb
assert_gate "M7 security_review の未知の値 → unknown" unknown security-review
: > "$TEST_TMP/empty.txt"
run_gate CLAUDECODE=1 -- --files-from "$TEST_TMP/empty.txt"
assert_gate "M8 変更 0 件 → unknown（空集合を該当なしにしない）" unknown security-review
run_gate CLAUDECODE=1 -- --files src/lib/util.ts --lines abc
[ "$RC" -eq 2 ] && [ "$(kv REVIEW_SECURITY_SENSITIVE)" = "unknown" ] \
  && ok "M9 根が判定不能（exit 2）の回も unknown" || bad "M9 判定不能: rc=$RC sensitive=[$(kv REVIEW_SECURITY_SENSITIVE)]"
printf 'review:\n  security_glob_extra: "app/ledger/*"\n' > "$CFG"
chmod 000 "$CFG"
if [ -r "$CFG" ]; then
  echo "  ○ skip: 権限を外してもファイルを読める実行者（root 等）なので M10 は未実行"
else
  run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
  assert_gate "M10 読めないプロジェクト設定 → unknown" unknown security-review
fi
chmod 644 "$CFG"
NOYQ_PATH="$TEST_TMP/noyq-bin"
mkdir -p "$NOYQ_PATH"
for tool in bash env git awk grep sed cat tr mktemp dirname rm cut sort; do
  p="$(command -v "$tool" 2>/dev/null)" && [ -n "$p" ] && ln -s "$p" "$NOYQ_PATH/$tool"
done
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" "PATH=$NOYQ_PATH" -- --files app/ledger/post.rb
assert_gate "M11 yq が無い環境で security_* キーがある → unknown（追加パターンを黙って捨てない）" unknown security-review
# yq が無い環境でキーの有無を見る awk 自体が失敗した回（rc 2 以上）を「キーが無い」と読まない。
# キーを持たない設定で測る — 正常なら no（M12a の対照）、検査の失敗だけが unknown にする
BADAWK_PATH="$TEST_TMP/badawk-bin"
mkdir -p "$BADAWK_PATH"
REAL_AWK="$(command -v awk)"
printf '#!/bin/sh\ncase "$*" in *security_*) exit 2 ;; esac\nexec "%s" "$@"\n' "$REAL_AWK" > "$BADAWK_PATH/awk"
chmod +x "$BADAWK_PATH/awk"
printf 'version: "2.0"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" "PATH=$NOYQ_PATH" -- --files app/ledger/post.rb
assert_gate "M12a 対照: yq の無い環境でキーを持たない設定は no" no none
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" "PATH=$BADAWK_PATH:$NOYQ_PATH" -- --files app/ledger/post.rb
assert_gate "M12 設定キーの検査（awk）が失敗した → unknown" unknown security-review
assert_reason() { # <label> <理由の部分文字列>
  case "$(kv REVIEW_SECURITY_REPORT_LINE)" in
    *"$2"*) ok "$1" ;;
    *) bad "$1: line=[$(kv REVIEW_SECURITY_REPORT_LINE)]" ;;
  esac
}
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$TEST_TMP/no-such-config.yaml" -- --files app/ledger/post.rb
assert_gate "M13 MULTI_AGENT_CONFIG で明示したファイルが無い → unknown（既定へ戻さない）" unknown security-review
assert_reason "M13a 報告行は明示した設定ファイルの不在を名指しする" "MULTI_AGENT_CONFIG の設定ファイルがありません"
printf 'review:\n  security_review: auto\ntasks:\n  review:\n    security_glob_extra: "app/ledger/*"\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
assert_gate "M14 review 配下の正しいキーと置き場違いのキーの併記 → unknown（置き場違いを黙って捨てない）" unknown security-review
assert_reason "M14a 報告行は置き場違いを名指しする" "review 配下以外にあります"
printf 'review:\n  security_glob_extra: ""\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" -- --files app/ledger/post.rb
assert_gate "M15 review 配下の空文字の値 → unknown" unknown security-review
assert_reason "M15a 報告行は空の値を名指しする（置き場違いと誤報しない）" "review.security_glob_extra が空です"
printf 'review: {security_glob_extra: "app/ledger/*"}\n' > "$CFG"
run_gate CLAUDECODE=1 "MULTI_AGENT_CONFIG=$CFG" "PATH=$NOYQ_PATH" -- --files app/ledger/post.rb
assert_gate "M16 yq が無い環境でフロー形式のキーがある → unknown（行頭一致で見落とさない）" unknown security-review

echo "security-review-gate AG: 主担当 antigravity-cli の専用ゲート（ANTIGRAVITY_AGENT=1）"
git -C "$REPO" checkout -q auth-change
git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/base
run_gate ANTIGRAVITY_AGENT=1 -- --files src/auth/login.ts
if [ "$RC" -eq 0 ] && [ "$(kv REVIEW_PRIMARY_HOST)" = "antigravity-cli" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "antigravity-session" ]; then
  ok "AG1 ANTIGRAVITY_AGENT=1 で該当 → antigravity-cli / antigravity-session"
else
  bad "AG1 antigravity: rc=$RC host=[$(kv REVIEW_PRIMARY_HOST)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
case "$line" in
  "専用セキュリティゲート: Antigravity のセッション内レビューを実行する（担当: antigravity-cli。対象: --files の変更。根拠: src/auth/login.ts）")
    case "$line" in *指摘なし*) bad "AG2 実行行が「指摘なし」を含む: [$line]" ;; *) ok "AG2 報告行は担当 antigravity-cli と対象を出し、「指摘なし」と書かない" ;; esac ;;
  *) bad "AG2 報告行: [$line]" ;;
esac
run_gate ANTIGRAVITY_AGENT=1 -- --git --base origin/other
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
if [ "$(kv REVIEW_SECURITY_BASE_CHECK)" = "mismatch" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "antigravity-session" ]; then
  case "$line" in
    *"対象: origin/other...HEAD"*) ok "AG3 base が origin/HEAD と食い違っても antigravity-session（対象範囲は --base）" ;;
    *) bad "AG3 報告行に origin/other...HEAD が無い: [$line]" ;;
  esac
else
  bad "AG3 antigravity + mismatch: check=[$(kv REVIEW_SECURITY_BASE_CHECK)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
run_gate CLAUDECODE=1 ANTIGRAVITY_AGENT=1 -- --files src/auth/login.ts
if [ "$(kv REVIEW_PRIMARY_HOST)" = "unknown" ] && [ "$(kv REVIEW_SECURITY_GATE)" = "unsupported" ]; then
  ok "AG4 CLAUDECODE=1 と ANTIGRAVITY_AGENT=1 の競合は unknown / unsupported"
else
  bad "AG4 競合: host=[$(kv REVIEW_PRIMARY_HOST)] gate=[$(kv REVIEW_SECURITY_GATE)]"
fi
run_gate ANTIGRAVITY_AGENT=1 -- --git --base no-such-branch
line="$(kv REVIEW_SECURITY_REPORT_LINE)"
if [ "$(kv REVIEW_SECURITY_GATE)" = "unverified" ]; then
  case "$line" in
    *"未確認（セッション内レビューの基点 no-such-branch を解決できません"*) ok "AG5 解決できない --base は unverified" ;;
    *) bad "AG5 未解決 base の報告行: [$line]" ;;
  esac
else
  bad "AG5 未解決 base: gate=[$(kv REVIEW_SECURITY_GATE)] line=[$line]"
fi

echo "security-review-gate R: PR 本文へ書く結果の行の書式（Issue 2956）"
skipped_want="専用セキュリティゲート: 未確認（<理由>）"
alt_want="代替セキュリティレビュー: 読み取り専用サブエージェント 実施（指摘 <N> 件、HEAD <HEAD>）"
base_want="セキュリティレビュー比較元: <merge-base>"
assert_record() { # <label> <DONE の期待値（空なら DONE は出ない）> [<空のときの gate の期待値>]
  local done_line skipped_line gate_line
  done_line="$(kv REVIEW_SECURITY_RECORD_DONE)"
  skipped_line="$(kv REVIEW_SECURITY_RECORD_SKIPPED)"
  gate_line="$(kv REVIEW_SECURITY_GATE)"
  if [ "$gate_line" = none ] || [ "$gate_line" = off ]; then
    # 書式が無いことだけを見ると、review-route.sh が何も出さない回・別の gate へずれた回も緑になる
    if [ -z "$OUT" ] || [ -z "${3:-}" ] || [ "$gate_line" != "$3" ]; then
      bad "$1: gate=[$gate_line]（期待 [${3:-}]）rc=$RC"
    elif grep -q '^REVIEW_SECURITY_RECORD_' <<<"$OUT"; then
      bad "$1: gate=[$gate_line] に結果の書式が出た: [$done_line] / [$skipped_line]"
    else
      ok "$1"
    fi
  elif [ "$done_line" = "$2" ] && [ "$skipped_line" = "$skipped_want" ] \
    && [ "$gate_line" = "${3:-$gate_line}" ] && [ "$(kv REVIEW_SECURITY_RECORD_ALTERNATIVE)" = "$alt_want" ] \
    && [ "$(kv REVIEW_SECURITY_RECORD_BASE)" = "$base_want" ]; then
    ok "$1"
  else
    bad "$1: gate=[$(kv REVIEW_SECURITY_GATE)] done=[$done_line] skipped=[$skipped_line]"
  fi
}
git -C "$REPO" checkout -q auth-change
run_gate CLAUDECODE=1 -- --git --base base
assert_record "R1 security-review の回は /security-review 実施（指摘 <N> 件、HEAD <HEAD>）と未確認の書式" \
  "専用セキュリティゲート: /security-review 実施（指摘 <N> 件、HEAD <HEAD>）"
record_done_r1="$(kv REVIEW_SECURITY_RECORD_DONE)"
record_skipped_r1="$(kv REVIEW_SECURITY_RECORD_SKIPPED)"
record_report_r1="$(kv REVIEW_SECURITY_REPORT_LINE)"
run_gate GROK_AGENT=1 -- --files src/auth/login.ts
assert_record "R2 grok-session の回は grok-cli セッション内レビュー実施の書式" \
  "専用セキュリティゲート: grok-cli セッション内レビュー 実施（指摘 <N> 件、HEAD <HEAD>）"
run_gate ANTIGRAVITY_AGENT=1 -- --files src/auth/login.ts
assert_record "R3 antigravity-session の回は antigravity-cli セッション内レビュー実施の書式" \
  "専用セキュリティゲート: antigravity-cli セッション内レビュー 実施（指摘 <N> 件、HEAD <HEAD>）"
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_ON" -- --git --base origin/base
assert_record "R4 codex-security の回は Codex Security security-diff-scan 実施の書式" \
  "専用セキュリティゲート: Codex Security security-diff-scan 実施（指摘 <N> 件、HEAD <HEAD>）"
run_gate GROK_AGENT=1 GROK_SUBAGENTS=0 "CODEX_HOME=$CODEX_ON" "PATH=$WITHCODEX_PATH" -- --files src/auth/login.ts
assert_record "R5 grok-cli から codex へ縮退した回は専用ゲート名を使う" \
  "専用セキュリティゲート: Codex Security security-diff-scan 実施（指摘 <N> 件、HEAD <HEAD>）"
git -C "$REPO" checkout -q docs-change
run_gate CLAUDECODE=1 -- --git --base base
assert_record "R6 該当なし（none）の回は結果の書式を出さない" "" none
git -C "$REPO" checkout -q auth-change
run_gate CODEX_THREAD_ID=t-1 "CODEX_HOME=$CODEX_OFF" -- --git --base origin/base
assert_record "R7 unverified の回は代替の書式だけを出す" "" unverified
run_gate -- --git --base base
assert_record "R7b unsupported（主担当を判定できない回）は代替の書式だけを出す" "" unsupported
run_gate CLAUDECODE=1 MULTI_AGENT_SECURITY_REVIEW=off -- --git --base base
assert_record "R8 security_review=off の回は書式を出さない" "" off
# 各書式を実測値で埋め、記録の有無と終了コードを独立して照合する。
check_body() {
  local label="$1" expected="$2" result="$3" out="" rc=0
  shift 3
  printf '%s\n' "$@" > "$TEST_TMP/record-body.md"
  out="$(cd "$REPO" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u MULTI_AGENT_CONFIG \
    -u MULTI_AGENT_SECURITY_GLOB -u MULTI_AGENT_SECURITY_GLOB_EXTRA -u MULTI_AGENT_SECURITY_REVIEW \
    bash "$PLUGIN_ROOT/scripts/finish.sh" security-record --body-file "$TEST_TMP/record-body.md" --base "${check_ref:-base}" 2>/dev/null)" || rc=$?
  if [ -n "${expect_record:-}" ] && ! grep -xF "SECURITY_RECORD_GATE=$expect_record" <<<"$out" >/dev/null; then
    bad "$label: 記録の有無が違う [$out]"
  elif [ "$rc" = "$expected" ] && grep -qxF "SECURITY_REVIEW_GATE=$result" <<<"$out"; then
    ok "$label"
  else
    bad "$label: rc=$rc [$out]"
  fi
}
head_oid="$(git -C "$REPO" rev-parse HEAD)"
merge_base="$(git -C "$REPO" merge-base base HEAD)"
filled_done="${record_done_r1/<N>/0}"
filled_done="${filled_done/<HEAD>/$head_oid}"
filled_skipped="${record_skipped_r1/<理由>/起動不能}"
filled_alt="${alt_want/<N>/1}"
filled_alt="${filled_alt/<HEAD>/$head_oid}"
filled_base="${base_want/<merge-base>/$merge_base}"
check_body "R9 専用完了" 0 dedicated "$filled_done" "$filled_base"
check_body "R9b 代替完了" 0 alternative "$filled_skipped" "$filled_alt" "$filled_base"
check_body "R9c 理由だけでは止まる" 1 incomplete "$filled_skipped" "$filled_base"
check_body "R10 報告行だけでは止まる" 1 incomplete "$record_report_r1"
expect_record=missing check_body "R10b 担当結果が未記入" 1 incomplete "$record_done_r1" "$filled_base"
expect_record=missing check_body "R10c 理由が未記入" 1 incomplete "$record_skipped_r1" "$filled_alt" "$filled_base"
check_body "R10d 比較元が未記入" 1 incomplete "$filled_done" "$base_want"
expect_record=recorded check_body "R11 旧書式の指摘に含まれる <script> は記録あり・完了情報不足" 1 incomplete \
  "専用セキュリティゲート: /security-review 実施（指摘 1 件。<script> のエスケープ漏れを修正）"
check_body "R11b 古い HEAD" 1 incomplete "${filled_done/$head_oid/$merge_base}" "$filled_base"
check_body "R12 別の起点" 1 incomplete "$filled_done" "${filled_base/$merge_base/$head_oid}"
check_body "R13 矛盾" 1 incomplete "$filled_done" "$filled_skipped" "$filled_alt" "$filled_base"
git -C "$REPO" checkout -q base
check_body "R14 空差分" 0 not-required ""
git -C "$REPO" checkout -q auth-change
check_ref=missing-base check_body "R15 取得不能" 1 unknown "$filled_done" "$filled_base"

echo ""
echo "security-review-gate: passed=${PASS} failed=${FAIL}"
[ "$FAIL" -eq 0 ]
