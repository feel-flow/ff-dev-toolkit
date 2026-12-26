#!/usr/bin/env bash
#
# weekly-health-contract: 週次 CI 健全性判定 scripts/check-weekly-run-all-health.sh の
# 挙動検査（Issue #1086 / #1017 統合。ADR-045）。
# 週 1 回の通し検査（非公開側の定期実行）の赤で公開を止める判定 scripts/check-weekly-full-gate.sh と、
# その目印を書く workflow の失敗起票の検査は cases/full-gate.sh に置く（Issue `#3395`。ADR-106）。
#
# なぜ 1 suite か: #1017（exit 契約の三値が実測されていない）と #1086（cron 生存と成功実績の
# 分離）は**同一スクリプトの同一判定経路**を対象にする。exit 契約は判定結果の写像なので、
# 分けると同じ fixture（モック gh + 疑似 run 一覧）を 2 本で二重に保守することになり、
# 片方だけが実装へ追従する drift を招く。#1017 は #1086 へ統合してクローズ済みで、
# 本 suite が両方の要求を 1 本で満たす。
#
# 固定する契約:
#   - cron 生存（CRON=）と成功実績（EVIDENCE=）が独立した行として出る。単一の HEALTH= へ
#     畳んで異常を隠さない
#   - 既定ブランチ上の完了 workflow_dispatch run は成功実績として受理される（schedule run の
#     失敗より新しければ、それが採用証拠になる）
#   - 成功した dispatch は cron 停止を隠さない — workflow disabled / schedule stale の回は
#     HEALTH が healthy にならず exit 1 のまま、両方の事実が出力に残る
#   - success 以外の**完了** run は「採用されて EVIDENCE=failed」になる（古い成功へ遡らない）。
#     受理されない = 成功実績の候補にすら入らないのは、既定ブランチ以外の ref の run と、
#     採用したうえで鮮度上限を超えていた run（EVIDENCE=stale）
#   - 判定不能（API 不達 / 壊れた JSON / 必須フィールド欠落 / ログ取得不能）は exit 2 で、
#     受理側（healthy）へは倒れない
#   - 三値の exit 契約（0 / 1 / 2）が実測で区別できる
#   - 受理を緩める逃げ道が CLI にも環境変数にも無い（負テスト。ACE-692-1 / ACE-437-5）
#   - 判定対象は公開側の週次（weekly-public-run-all.yml。ADR-086）に固定され、ワークフロー名を
#     切り替える入口が CLI にも環境変数にも無い。gh スタブはそのワークフローの API パスにだけ
#     応答し、別のワークフロー名（非公開側の weekly-run-all.yml を含む）には実 gh と同じ 404 を返す
#   - --repo を省いた回の判定対象は文字どおり feel-flow/ff-dev-toolkit で、gh の解決先（GH_REPO・
#     gh repo view）やカレントの checkout の origin からは導かれない。gh へ渡る呼び出しは
#     すべてそのリポジトリを明示する
#
# 旧判定器 `check-full-gate-reuse.sh` は `reuse-runtime.sh`（実 fixture での挙動検査）を
# 持っていた。ADR-039 で置き換わった新判定器にはそれが無く、契約は SKILL.md の文面固定
# （`sync-sha-contract`）だけだった。本 suite がその非対称を解消する。
#
# 対象は SSOT リポジトリの root スクリプト（公開配布物ではない）。無いチェックアウト
# （公開リポジトリ等）では ○ skip。
#
# gh は PATH 先頭のスタブへ差し替えるため、本 suite はネットワークに触れない。
# 空振り検出: 2026-12-23 Issue `#3306`。run の run_started_at が欠落・空文字・null・非 ISO 8601・UTC 以外の fixture は各 exit 2（判定不能）で赤側へ倒れることを測る。修正前の判定器（updated_at 順・updated_at で鮮度）へ戻すと 14 件が赤（84 件中 70 pass）、並べ替えを created_at へ戻す変異で re-run 系 2 件、鮮度を updated_at へ戻す変異で期限切れ単独 1 件、同時刻の id 決着を外す変異で 2 件、進行中 run の並べ替えを updated_at へ戻す変異で 1 件、run_started_at の UTC の検査を外す変異で 1 件が赤、無変異 84 件 rc=0。
# 空振り検出: 2026-12-25 Issue `#3395`（cases/full-gate.sh。macOS / Bash 3.2.57、木の複製へ 1 つずつ適用、無変異 157 件 rc=0）。判定スクリプトが無い・workflow が無い・ケースのファイルが無い・失敗起票の step の名前が変わるは各 1 件赤、判定が無出力で 0 を返すと 64 件赤。照会 4 種の失敗・空・壊れた JSON・項目なし、実行の項目 9 種の欠落、正の整数でない試行の番号 3 種、Issue の項目 4 種の欠落、件数だけの応答、ページの無い応答は、すべて exit 2 になることを測る。判定を外す 22 変異（開いた Issue・Issue 無しの赤・run ID の照合・timed_out・閉じた Issue の探索・再開日・event の絞り込みと応答の確認・件数の照合・照会失敗・未知の結論・開始時刻順・全ページ・目印の位置・PR の除外・取り消しの知らせ・環境変数の入口・照会の順・試行の番号の照合と形・案内に書く試行の番号）と、workflow の 13 変異（目印を消す・手動にも付ける・集約する・cron・手動の起動・定期の起動・permissions・run: への式の直接展開・起動の種類で分けない待ち行列・目印に試行の番号が無い・番号の決め打ち・題名に試行の番号が無い・手動の赤を集約しない）はすべて赤、SURVIVED 0 件。

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
CHECKER="${REPO_ROOT:+$REPO_ROOT/scripts/check-weekly-run-all-health.sh}"

if [ -z "$REPO_ROOT" ] || [ ! -f "$CHECKER" ]; then
  echo "○ skip: 判定スクリプトが無いチェックアウトのためスキップ（本 suite は SSOT リポジトリ専用の検査です）"
  exit 0
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "○ skip: jq が見つからないためスキップ（判定スクリプト自体が jq を要求します）"
  exit 0
fi

# rc=0 でも -d を検査する — 2>&1 の合流は「成功 + stderr 警告」の環境で変数へ
# 警告文が混入し、以後の処理が原因不明の失敗に化けるため。
if _ff_mktemp_out="$(mktemp -d 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TMP="$_ff_mktemp_out"
else
  echo "○ skip: 一時ディレクトリを作成できない環境のためスキップ"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  exit 0
fi

# 途中死を沈黙させない（public-dependabot-health と同じ規律）。トラップ突入時の $? は
# `set -u` 死でも 0 になるため、「rc=0 なのに最後まで到達していない」を中断として扱う。
FF_REACHED_END=0
_ff_exit_guard() {
  _ff_rc=$?
  rm -rf "$TMP"
  if [ "$_ff_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ weekly-health-contract: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_ff_rc"
}
trap _ff_exit_guard EXIT

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

unavailable_case() { # $1: 説明。直前の run_checker の結果を判定する
  local desc="$1"
  if [ "$RC" -eq 2 ] && has_line 'HEALTH=unknown' && has_line 'INSPECTION=unavailable' \
    && ! has_line 'HEALTH=healthy'; then
    ok "判定不能: ${desc} は exit 2（受理側へ倒れない）"
  else
    bad "判定不能のはずが exit ${RC}: ${desc}: $(dump)"
  fi
}

# --- 時刻ヘルパー（GNU / BSD 両対応）---------------------------------------------
iso_ago() { # $1: 日数前 / stdout: ISO8601(UTC)
  date -u -d "-$1 days" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null && return 0
  date -u -v-"$1"d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null && return 0
  return 1
}
if ! iso_ago 1 >/dev/null 2>&1; then
  echo "○ skip: date が相対日付を解釈できないためスキップ（fixture の時刻を組めません）"
  FF_REACHED_END=1
  exit 0
fi

# --- gh スタブ -------------------------------------------------------------------
# 実 gh の呼び分けを引数で再現する。fixture は env で与える（スタブ側の env であって、
# 判定スクリプト自身は環境変数を 1 つも読まない — 下の負テストで機械保証する）:
#   STUB_REPO              gh repo view が返す OWNER/REPO（GH_REPO があればそちらが勝つ = 実 gh と同じ）。
#                          判定スクリプトは gh repo view を呼ばない（呼ぶと STUB_CALL_MARKER に残る）
#   STUB_CALL_MARKER       スタブが受けた引数列（"$*"）を 1 呼び出し 1 行で追記するファイル
#   STUB_DEFAULT_BRANCH    repos/OWNER/REPO の default_branch
#   STUB_WORKFLOW_STATE    workflow の state（既定 active）
#   STUB_WORKFLOW_CREATED  workflow の created_at（空文字を指定できるよう `:-` ではなく `-` で既定を当てる）
#   STUB_SCHEDULE_RUNS     event=schedule の workflow_runs 配列 JSON（既定 []）
#   STUB_DISPATCH_RUNS     event=workflow_dispatch の workflow_runs 配列 JSON（既定 []）
#   STUB_SCHEDULE_RUNS_FILE / STUB_DISPATCH_RUNS_FILE
#                          同じ配列 JSON をファイルで渡す（大きな fixture 用。指定があれば上より優先。
#                          読めなければ非 0 で失敗する）
#   STUB_FAIL_META / STUB_FAIL_WORKFLOW / STUB_FAIL_SCHEDULE / STUB_FAIL_DISPATCH / STUB_FAIL_LOG
#                          当該エンドポイントを非 0 で失敗させる
#   STUB_BROKEN_META / STUB_BROKEN_WORKFLOW / STUB_BROKEN_SCHEDULE
#                          壊れた JSON を返す
#   STUB_LOG_TOTALS        "<run id>=<suites total>" の空白区切り。ログ本文の総数へ反映する
#   STUB_LOG_NO_SUMMARY=1  パース可能な suite サマリー行を含まないログを返す
#   STUB_LOG_MARKER        ログを要求された run id を追記するファイル
BIN="$TMP/bin"
mkdir -p "$BIN"
cat > "$BIN/gh" <<'STUBEOF'
#!/usr/bin/env bash
set -uo pipefail
args="$*"
[ -n "${STUB_CALL_MARKER:-}" ] && printf '%s\n' "$args" >> "$STUB_CALL_MARKER"
case "$args" in
  repo\ view*)
    # 実 gh と同じく GH_REPO をローカル解決より優先する。判定スクリプトがここから判定対象を
    # 導くように戻ると、この行が判定対象を差し替える。
    printf '%s\n' "${GH_REPO:-${STUB_REPO:-owner/repo}}"
    exit 0
    ;;
  api\ repos/*/actions/workflows/weekly-public-run-all.yml/runs\?event=schedule*)
    [ "${STUB_FAIL_SCHEDULE:-0}" = 1 ] && { echo "gh: stubbed schedule runs failure" >&2; exit 1; }
    if [ "${STUB_BROKEN_SCHEDULE:-0}" = 1 ]; then
      printf '%s\n' '{"workflow_runs": [ {"id":'
      exit 0
    fi
    # 大きな fixture はファイルで渡す（Linux では環境変数 1 つも 128KB を超えると exec が失敗する）
    if [ -n "${STUB_SCHEDULE_RUNS_FILE:-}" ]; then
      runs="$(cat "$STUB_SCHEDULE_RUNS_FILE")" || { echo "gh: stub fixture unreadable" >&2; exit 1; }
      printf '{"workflow_runs": %s}\n' "$runs"
      exit 0
    fi
    printf '{"workflow_runs": %s}\n' "${STUB_SCHEDULE_RUNS:-[]}"
    exit 0
    ;;
  api\ repos/*/actions/workflows/weekly-public-run-all.yml/runs\?event=workflow_dispatch*)
    [ "${STUB_FAIL_DISPATCH:-0}" = 1 ] && { echo "gh: stubbed dispatch runs failure" >&2; exit 1; }
    if [ -n "${STUB_DISPATCH_RUNS_FILE:-}" ]; then
      runs="$(cat "$STUB_DISPATCH_RUNS_FILE")" || { echo "gh: stub fixture unreadable" >&2; exit 1; }
      printf '{"workflow_runs": %s}\n' "$runs"
      exit 0
    fi
    printf '{"workflow_runs": %s}\n' "${STUB_DISPATCH_RUNS:-[]}"
    exit 0
    ;;
  api\ repos/*/actions/workflows/weekly-public-run-all.yml)
    [ "${STUB_FAIL_WORKFLOW:-0}" = 1 ] && { echo "gh: stubbed workflow failure" >&2; exit 1; }
    if [ "${STUB_BROKEN_WORKFLOW:-0}" = 1 ]; then
      printf '%s\n' '{"state": "active"'
      exit 0
    fi
    printf '{"state":"%s","created_at":"%s"}\n' \
      "${STUB_WORKFLOW_STATE:-active}" "${STUB_WORKFLOW_CREATED-2026-01-01T00:00:00Z}"
    exit 0
    ;;
  api\ repos/*/actions/*)
    # 判定対象以外のワークフロー（非公開側の weekly-run-all.yml を含む）。公開リポジトリに
    # 存在しないワークフロー名を引いた実 gh と同じ 404 を返す。
    echo "gh: Not Found (HTTP 404)" >&2
    exit 1
    ;;
  api\ repos/*)
    [ "${STUB_FAIL_META:-0}" = 1 ] && { echo "gh: stubbed repository metadata failure" >&2; exit 1; }
    if [ "${STUB_BROKEN_META:-0}" = 1 ]; then
      printf '%s\n' '{"default_branch"'
      exit 0
    fi
    printf '{"default_branch":"%s"}\n' "${STUB_DEFAULT_BRANCH:-develop}"
    exit 0
    ;;
  run\ view\ *--log*)
    [ "${STUB_FAIL_LOG:-0}" = 1 ] && { echo "gh: stubbed run log failure" >&2; exit 1; }
    run_id="$(printf '%s\n' "$args" | awk '{print $3}')"
    [ -n "${STUB_LOG_MARKER:-}" ] && printf '%s\n' "$run_id" >> "$STUB_LOG_MARKER"
    if [ "${STUB_LOG_NO_SUMMARY:-0}" = 1 ]; then
      printf '%s\n' "run-all  ${run_id}  stub log without a parsable suite summary"
      exit 0
    fi
    total=99
    for pair in ${STUB_LOG_TOTALS:-}; do
      case "$pair" in "${run_id}="*) total="${pair#*=}" ;; esac
    done
    printf '%s\n' \
      "run-all  ${run_id}  stub log line" \
      "run-all  suites: total=${total} run=${total} passed=${total} failed=0 skipped=0 not-run=0" \
      "run-all  checks-skipped: total=0 suites=0"
    exit 0
    ;;
esac
echo "gh: unexpected stub invocation: $args" >&2
exit 1
STUBEOF
chmod +x "$BIN/gh"

# スタブが本当に効いているかを最初に測る。`$BIN/gh` が実行不能・PATH が効かない等で実 gh へ
# 流れると、以降の全ケースが「HEALTH= が想定と違う」という遠い形で落ち、原因が読めない
# （かつネットワークへ触れる）。ここで自己検査して即座に止める。
_canary="$(STUB_REPO=stub-selfcheck/ok PATH="$BIN:$PATH" gh repo view --json nameWithOwner --jq .nameWithOwner 2>&1)"
if [ "$_canary" != "stub-selfcheck/ok" ]; then
  echo "✗ weekly-health-contract: gh スタブが有効になっていません（実 gh へ流れています）: $_canary" >&2
  FF_REACHED_END=1
  exit 1
fi

mkrun() { # id status conclusion(JSON) branch created updated event [run_started_at（既定は created）]
  # run_started_at は実 API と同じく、初回の試行では created_at と同じ値になる。re-run は created_at を
  # 保ったまま run_started_at を進め、ログの保持期限切れは updated_at だけを動かす（Issue `#3306` で実測）。
  printf '{"id":%s,"status":"%s","conclusion":%s,"head_branch":"%s","created_at":"%s","updated_at":"%s","run_started_at":"%s","event":"%s","html_url":"https://example.invalid/runs/%s"}' \
    "$1" "$2" "$3" "$4" "$5" "$6" "${8:-$5}" "$7" "$1"
}

OUT=""
RC=0
run_checker() { # 残りの引数は判定スクリプトへ渡す。env は呼び出し側で指定する
  OUT="$(PATH="$BIN:$PATH" bash "$CHECKER" --repo owner/repo "$@" 2>&1)"
  RC=$?
}

run_checker_autorepo() { # $1: 実行時の cwd。--repo を渡さず、既定の判定対象で回す
  local cwd="$1"
  shift
  OUT="$(cd "$cwd" && PATH="$BIN:$PATH" bash "$CHECKER" "$@" 2>&1)"
  RC=$?
}

has_line() { grep -qxF "$1" <<<"$OUT"; }
dump()     { printf '%s' "$OUT" | tr '\n' ' '; }

# スタブが受けた呼び出しが 1 件以上あり、すべてが $2（OWNER/REPO）の公開側の週次を名指ししているか。
# 空のマーカーは「何も測っていない」なので偽にする。列挙外の呼び出し（gh repo view・別の
# ワークフロー名・別のリポジトリ）が 1 行でも混じれば偽。
all_calls_target() { # $1: STUB_CALL_MARKER のファイル / $2: OWNER/REPO
  local line n=0
  [ -s "$1" ] || return 1
  while IFS= read -r line; do
    n=$((n + 1))
    case "$line" in
      "api repos/$2") ;;
      "api repos/$2/actions/workflows/weekly-public-run-all.yml") ;;
      "api repos/$2/actions/workflows/weekly-public-run-all.yml/runs?event=schedule&per_page=100") ;;
      "api repos/$2/actions/workflows/weekly-public-run-all.yml/runs?event=workflow_dispatch&per_page=100") ;;
      "run view "*" --repo $2 --log") ;;
      *) return 1 ;;
    esac
  done < "$1"
  [ "$n" -gt 0 ]
}
calls_dump() { tr '\n' ' ' < "$1"; }

D0="$(iso_ago 0)"
D1="$(iso_ago 1)"
D2="$(iso_ago 2)"
D3="$(iso_ago 3)"
D8="$(iso_ago 8)"
D30="$(iso_ago 30)"
D40="$(iso_ago 40)"
D90="$(iso_ago 90)"
D100="$(iso_ago 100)"

SCHED_FAIL_FRESH="[$(mkrun 111 completed '"failure"' develop "$D2" "$D2" schedule)]"
SCHED_OK_FRESH="[$(mkrun 112 completed '"success"' develop "$D2" "$D2" schedule)]"
SCHED_FAIL_STALE="[$(mkrun 113 completed '"failure"' develop "$D40" "$D40" schedule)]"
SCHED_RUNNING="[$(mkrun 114 in_progress null develop "$D1" "$D1" schedule)]"
DISPATCH_OK_FRESH="[$(mkrun 221 completed '"success"' develop "$D1" "$D1" workflow_dispatch)]"
# 開始時刻（run_started_at）が最新の schedule 失敗（採用されるべき側）。created_at / run_started_at / updated_at は同じ。
SCHED_FAIL_NEWEST="[$(mkrun 115 completed '"failure"' develop "$D0" "$D0" schedule)]"
# re-run の再現: created_at は 8 日前のまま、run_started_at（試行の開始）と updated_at（完了時刻）が今日になる。
SCHED_RERUN_FAIL="[$(mkrun 900 completed '"failure"' develop "$D8" "$D0" schedule "$D0")]"
DISPATCH_OK_3D="[$(mkrun 901 completed '"success"' develop "$D3" "$D3" workflow_dispatch)]"
# cron は created_at（発火）で 30 日前 = stale、成功実績は run_started_at（1 日前に re-run）で鮮度内。
SCHED_OLD_FIRE_NEW_FINISH="[$(mkrun 902 completed '"success"' develop "$D30" "$D1" schedule "$D1")]"
# 古い順に並んだ 2 run（無ソートで .[0] を採る変異を殺す）。
SCHED_TWO_OLD_FIRST="[$(mkrun 903 completed '"success"' develop "$D8" "$D8" schedule),$(mkrun 904 completed '"success"' develop "$D1" "$D1" schedule)]"

echo "weekly-health-contract verify:"

# --- ケース 1: schedule 失敗 + より新しい既定ブランチ dispatch 成功 → healthy -------
# #1086 の実測状況（run 33335212197 failure → 33395047272 success）の再現。
MARKER="$TMP/log-requests"
: > "$MARKER"
CALLS="$TMP/calls-explicit-repo"
: > "$CALLS"
STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" \
  STUB_LOG_TOTALS="221=207 111=101" STUB_LOG_MARKER="$MARKER" STUB_CALL_MARKER="$CALLS" run_checker
# 判定対象のワークフロー（ADR-086）。healthy まで進んだ回の全呼び出しが、--repo で渡した
# リポジトリの weekly-public-run-all.yml を名指しし、非公開側の weekly-run-all.yml を引かない。
if all_calls_target "$CALLS" owner/repo \
  && grep -qxF 'api repos/owner/repo/actions/workflows/weekly-public-run-all.yml' "$CALLS" \
  && grep -qxF 'api repos/owner/repo/actions/workflows/weekly-public-run-all.yml/runs?event=schedule&per_page=100' "$CALLS" \
  && grep -qxF 'run view 221 --repo owner/repo --log' "$CALLS" \
  && ! grep -qF '/weekly-run-all.yml' "$CALLS"; then
  ok "判定対象は weekly-public-run-all.yml（workflow / run 一覧 / ログの全呼び出しが --repo のリポジトリを明示する）"
else
  bad "gh への呼び出しが公開側の週次を名指ししていない: $(calls_dump "$CALLS")"
fi
if [ "$RC" -eq 0 ] && has_line 'HEALTH=healthy' && has_line 'CRON=alive' \
  && has_line 'EVIDENCE=satisfied' && has_line 'EVIDENCE_RUN_ID=221' \
  && has_line 'EVIDENCE_EVENT=workflow_dispatch' && has_line 'EVIDENCE_CONCLUSION=success' \
  && has_line 'EVIDENCE_UPDATED_AT='"$D1"; then
  ok "schedule 失敗 + 新しい既定ブランチ dispatch 成功: exit 0 / HEALTH=healthy で dispatch run を成功実績として名指しする"
else
  bad "schedule 失敗 + dispatch 成功が healthy にならない (rc=$RC): $(dump)"
fi
if has_line 'CRON_RUN_ID=111' && has_line 'CRON_RUN_CONCLUSION=failure'; then
  ok "cron 生存は schedule run の成否と独立に判定される（失敗した schedule run でも発火は生存）"
else
  bad "cron 行が最新 schedule run を指していない: $(dump)"
fi
# 判定を据え置いたまま、赤い schedule run の事実を HEALTH の隣へ出す（Issue の実害は
# 「CRON_RUN_CONCLUSION=failure は出ていたが 20 行の出力に埋もれて 2 週間気づかれなかった」）。
if grep -q '^CRON_NOTE=' <<<"$OUT" && grep -q '^CRON_NOTE=.*concluded failure' <<<"$OUT"; then
  ok "赤い schedule run は CRON_NOTE= で名指しされる（判定は据え置き・可視性だけ上げる）"
else
  bad "赤い schedule run が CRON_NOTE= で名乗られていない: $(dump)"
fi
_note_ln="$(printf '%s\n' "$OUT" | grep -n '^CRON_NOTE=' | sed -n '1s/:.*//p' || true)"
_health_ln="$(printf '%s\n' "$OUT" | grep -n '^HEALTH=' | sed -n '1s/:.*//p' || true)"
if [ -n "${_note_ln:-}" ] && [ -n "${_health_ln:-}" ] && [ "$_note_ln" -eq $((_health_ln + 1)) ]; then
  ok "CRON_NOTE= は HEALTH= の直後に出る（埋もれさせない）"
else
  bad "CRON_NOTE= が HEALTH= の直後に無い (health=${_health_ln:-none} note=${_note_ln:-none})"
fi

# 赤の綴りは failure だけではない。判定は allowlist ではなく fail-closed（success / pending 以外は
# すべて名乗る）で書いてあるので、**列挙に入っていない綴り**も測る — `stale` は schedule run 特有の
# 自動打ち切り、`action_required` は承認待ちで、どちらも週次 cron に現実に起きる。ここを測らないと
# 「fail-closed を allowlist へ戻す」変異が緑で通る（実測で生存した）。
for _nc in timed_out startup_failure cancelled stale action_required neutral skipped; do
  STUB_SCHEDULE_RUNS="[$(mkrun 111 completed "\"${_nc}\"" develop "$D2" "$D2" schedule)]" \
    STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" STUB_LOG_TOTALS="221=207" run_checker
  if grep -q "^CRON_NOTE=.*concluded ${_nc}" <<<"$OUT"; then
    ok "conclusion=${_nc} の schedule run も CRON_NOTE= で名指しされる"
  else
    bad "conclusion=${_nc} が CRON_NOTE= に現れない: $(dump)"
  fi
done

# 成功している回に NOTE を出さない（正常系で毎回ノイズを出さない・消費側のパースを汚さない）。
STUB_SCHEDULE_RUNS="[$(mkrun 111 completed '"success"' develop "$D2" "$D2" schedule)]" \
  STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" STUB_LOG_TOTALS="221=207" run_checker
if grep -q '^CRON_NOTE=' <<<"$OUT"; then
  bad "成功している schedule run でも CRON_NOTE= が出る（正常系のノイズ）: $(dump)"
else
  ok "成功している schedule run では CRON_NOTE= を出さない"
fi
if has_line 'SUITES_TOTAL=207' && grep -qxF '221' "$MARKER" && ! grep -qxF '111' "$MARKER"; then
  ok "ログ解析は採用した成功実績 run（dispatch）に対して行われる"
else
  bad "ログ解析の対象 run が成功実績 run と一致しない: $(dump) / requested=$(tr '\n' ' ' < "$MARKER")"
fi
# 消費側（sync-dev-toolkit 手順 0b / TESTING.md）が読む従来キーの互換。
if has_line 'RUN_ID=221' && has_line 'RUN_CONCLUSION=success' \
  && has_line 'RUN_URL=https://example.invalid/runs/221' \
  && grep -q '^SUITES_SUMMARY=suites: total=207 ' <<<"$OUT"; then
  ok "従来キー（RUN_ID / RUN_CONCLUSION / RUN_URL / SUITES_SUMMARY）が採用 run の別名として残る"
else
  bad "従来キーが欠けている（消費側の互換が壊れる）: $(dump)"
fi

# --- ケース 2: workflow disabled + dispatch 成功 → healthy にしない -----------------
STUB_WORKFLOW_STATE=disabled_manually STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" \
  STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=disabled' && has_line 'CRON=disabled' \
  && has_line 'EVIDENCE=satisfied' && has_line 'EVIDENCE_RUN_ID=221' \
  && ! has_line 'HEALTH=healthy'; then
  ok "workflow disabled: dispatch 成功があっても exit 1 / HEALTH=disabled で、両方の事実が出力に残る"
else
  bad "disabled + dispatch 成功の判定が想定と違う (rc=$RC): $(dump)"
fi

# --- ケース 3: schedule stale + dispatch 成功 → healthy にしない --------------------
STUB_SCHEDULE_RUNS="$SCHED_FAIL_STALE" STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=stale' && has_line 'CRON=stale' \
  && has_line 'EVIDENCE=satisfied' && has_line 'EVIDENCE_RUN_ID=221' \
  && ! has_line 'HEALTH=healthy'; then
  ok "cron stale: dispatch 成功が cron 停止を隠さない（exit 1 / CRON=stale と EVIDENCE=satisfied が併記される）"
else
  bad "cron stale + dispatch 成功の判定が想定と違う (rc=$RC): $(dump)"
fi
if grep -q '^CRON_REASON=.*schedule' <<<"$OUT"; then
  ok "cron stale: 異常の理由が独立した行（CRON_REASON）で読める"
else
  bad "CRON_REASON が出ていない: $(dump)"
fi

# --- ケース 4: dispatch の conclusion が success 以外 → 受理しない -------------------
DISPATCH_FAIL_FRESH="[$(mkrun 222 completed '"failure"' develop "$D0" "$D0" workflow_dispatch)]"
STUB_SCHEDULE_RUNS="$SCHED_OK_FRESH" STUB_DISPATCH_RUNS="$DISPATCH_FAIL_FRESH" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' && has_line 'EVIDENCE=failed' \
  && has_line 'EVIDENCE_RUN_ID=222' && has_line 'EVIDENCE_CONCLUSION=failure'; then
  ok "既定ブランチ上の dispatch 失敗は実績として扱われる（古い schedule 成功を拾い直さない）"
else
  bad "新しい dispatch 失敗を飛び越えて古い成功を拾った (rc=$RC): $(dump)"
fi

# 逆方向 — 新しい schedule 失敗を古い dispatch 成功が上書きしないこと。ケース 4 だけだと
# 「dispatch を無条件に優先する」変異が生き残る（実測で 40/40 緑だった）。
STUB_SCHEDULE_RUNS="$SCHED_FAIL_NEWEST" STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' && has_line 'EVIDENCE=failed' \
  && has_line 'EVIDENCE_RUN_ID=115' && has_line 'EVIDENCE_EVENT=schedule' \
  && ! has_line 'EVIDENCE_RUN_ID=221' && ! has_line 'RUN_ID=221'; then
  ok "新しい schedule 失敗を古い dispatch 成功が上書きしない（event で優先順位を付けない）"
else
  bad "古い dispatch 成功が新しい schedule 失敗を上書きした (rc=$RC): $(dump)"
fi

# 完了 run の並べ替えは run_started_at（直近の試行の開始時刻）で行う。GitHub の re-run は元 run の
# created_at を保持するため、created_at 順だと「古い run を re-run して今日 failure」が数日前の
# success に負けて healthy へ倒れる（ADR-045。Issue `#3306` の受け入れ条件 2）。
STUB_SCHEDULE_RUNS="$SCHED_RERUN_FAIL" STUB_DISPATCH_RUNS="$DISPATCH_OK_3D" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' && has_line 'EVIDENCE_RUN_ID=900' \
  && has_line 'EVIDENCE_CREATED_AT='"$D8" && has_line 'EVIDENCE_UPDATED_AT='"$D0" \
  && ! has_line 'EVIDENCE_RUN_ID=901'; then
  ok "完了 run の選択は run_started_at 順（re-run で created_at が古いままの失敗を取り逃がさない）"
else
  bad "created_at 順で古い成功を拾った (rc=$RC): $(dump)"
fi

# cron 生存は created_at（発火）、成功実績の鮮度は run_started_at（直近の試行の開始）— 2 つの基準が
# 取り違えられていないことを、両者が食い違う単一 run（re-run 済み）で固定する。
STUB_SCHEDULE_RUNS="$SCHED_OLD_FIRE_NEW_FINISH" STUB_LOG_TOTALS="902=77" run_checker
if [ "$RC" -eq 1 ] && has_line 'CRON=stale' && has_line 'CRON_AGE_DAYS=30' \
  && has_line 'EVIDENCE=satisfied' && has_line 'EVIDENCE_AGE_DAYS=1'; then
  ok "cron は created_at 基準、成功実績の鮮度は run_started_at 基準（基準の取り違えを固定）"
else
  bad "cron / 成功実績の時刻基準が入れ替わっている (rc=$RC): $(dump)"
fi

# --- Issue `#3306`: ログの保持期限切れで updated_at だけが動いた古い run を成功実績に選ばない ---------
# 実測（run 34063370686）: created_at / run_started_at は 3 か月前・run_attempt 1・failure のまま、
# updated_at だけがログの期限切れで今日へ動いた。updated_at 順だと、この古い run が「最新の完了 run」に
# 化けて誤った failed になる。fixture は created_at / run_started_at / updated_at を軸ごとに分ける
# （ACE-1172-4）。
SCHED_EXPIRED_OLD_FAIL_AND_NEW_OK="[$(mkrun 950 completed '"failure"' develop "$D90" "$D0" schedule "$D90"),$(mkrun 951 completed '"success"' develop "$D2" "$D2" schedule)]"
STUB_SCHEDULE_RUNS="$SCHED_EXPIRED_OLD_FAIL_AND_NEW_OK" STUB_LOG_TOTALS="951=55 950=1" run_checker
if [ "$RC" -eq 0 ] && has_line 'HEALTH=healthy' && has_line 'EVIDENCE=satisfied' \
  && has_line 'EVIDENCE_RUN_ID=951' && has_line 'EVIDENCE_RUN_STARTED_AT='"$D2" \
  && has_line 'CRON_RUN_ID=951' && ! has_line 'EVIDENCE_RUN_ID=950' && ! has_line 'RUN_ID=950'; then
  ok "ログ期限切れで updated_at だけ動いた 3 か月前の failure を成功実績に選ばない（誤った failed にならない）"
else
  bad "ログ期限切れの古い failure を成功実績に選んだ (rc=$RC): $(dump)"
fi

# 逆向き（fail-open）: 期限切れで浮いた古い success が、新しい failure を隠して healthy に倒れない。
SCHED_EXPIRED_OLD_OK_AND_NEW_FAIL="[$(mkrun 952 completed '"success"' develop "$D90" "$D0" schedule "$D90"),$(mkrun 953 completed '"failure"' develop "$D2" "$D2" schedule)]"
STUB_SCHEDULE_RUNS="$SCHED_EXPIRED_OLD_OK_AND_NEW_FAIL" STUB_LOG_TOTALS="952=55" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' && has_line 'EVIDENCE=failed' \
  && has_line 'EVIDENCE_RUN_ID=953' && ! has_line 'EVIDENCE_RUN_ID=952' && ! has_line 'HEALTH=healthy'; then
  ok "ログ期限切れで浮いた古い success が新しい failure を隠さない（healthy へ倒れない）"
else
  bad "ログ期限切れの古い success が新しい failure を隠した (rc=$RC): $(dump)"
fi

# dispatch の期限切れ run も並べ替えで選ばれない（event で基準を分けない）。
DISPATCH_EXPIRED_ONLY_OK="[$(mkrun 954 completed '"success"' develop "$D100" "$D0" workflow_dispatch "$D100")]"
STUB_SCHEDULE_RUNS="$SCHED_OK_FRESH" STUB_DISPATCH_RUNS="$DISPATCH_EXPIRED_ONLY_OK" STUB_LOG_TOTALS="112=12 954=1" run_checker
if [ "$RC" -eq 0 ] && has_line 'HEALTH=healthy' && has_line 'EVIDENCE_RUN_ID=112' && ! has_line 'EVIDENCE_RUN_ID=954'; then
  ok "期限切れで updated_at だけ動いた古い dispatch success も、新しい schedule run を差し置いて選ばれない"
else
  bad "期限切れの古い dispatch run を成功実績に選んだ (rc=$RC): $(dump)"
fi
# 期限切れの古い run しか無い回: 鮮度も run_started_at で測るので「今日の updated_at」で鮮度内に化けない。
SCHED_EXPIRED_ONLY_OK="[$(mkrun 955 completed '"success"' develop "$D90" "$D0" schedule "$D90")]"
STUB_SCHEDULE_RUNS="$SCHED_EXPIRED_ONLY_OK" STUB_LOG_TOTALS="955=1" run_checker
if [ "$RC" -eq 1 ] && has_line 'CRON=stale' && has_line 'EVIDENCE=stale' \
  && has_line 'EVIDENCE_RUN_ID=955' && has_line 'EVIDENCE_AGE_DAYS=90' && ! has_line 'HEALTH=healthy'; then
  ok "期限切れの古い run だけの回は、鮮度を run_started_at で測って EVIDENCE=stale（updated_at で鮮度内に化けない）"
else
  bad "期限切れの古い run が updated_at で鮮度内に化けた (rc=$RC): $(dump)"
fi

# re-run は従来どおり拾う（受け入れ条件 2）: 3 か月前の run を今日 re-run して failure。created_at は
# 古いまま、run_started_at と updated_at が今日へ進む。数日前の success より新しい証拠として採る。
SCHED_RERUN_OLD_FAIL="[$(mkrun 956 completed '"failure"' develop "$D90" "$D0" schedule "$D0"),$(mkrun 957 completed '"success"' develop "$D3" "$D3" schedule)]"
STUB_SCHEDULE_RUNS="$SCHED_RERUN_OLD_FAIL" STUB_LOG_TOTALS="957=57" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' && has_line 'EVIDENCE=failed' \
  && has_line 'EVIDENCE_RUN_ID=956' && has_line 'EVIDENCE_AGE_DAYS=0' \
  && has_line 'EVIDENCE_CREATED_AT='"$D90" && has_line 'EVIDENCE_RUN_STARTED_AT='"$D0" \
  && ! has_line 'EVIDENCE_RUN_ID=957'; then
  ok "3 か月前の run を今日 re-run した failure は成功実績に選ばれる（ADR-045 の re-run 検出を保つ）"
else
  bad "今日 re-run した古い run の failure を取り逃がした (rc=$RC): $(dump)"
fi

# 同じ run_started_at の 2 run は id の大きい方を採る（入力順に左右されない）。schedule と dispatch に分けた回と、
# 同じ配列で並びを入れ替えた回の両方を測る（id での決着を外すと、安定ソートの reverse で小さい id が勝つ）。
STUB_SCHEDULE_RUNS="[$(mkrun 961 completed '"failure"' develop "$D2" "$D2" schedule "$D1")]" \
  STUB_DISPATCH_RUNS="[$(mkrun 960 completed '"success"' develop "$D2" "$D2" workflow_dispatch "$D1")]" \
  STUB_LOG_TOTALS="960=60" run_checker
if [ "$RC" -eq 1 ] && has_line 'EVIDENCE_RUN_ID=961' && has_line 'EVIDENCE=failed'; then
  ok "同時刻の run_started_at は event をまたいでも id の大きい方を採る"
else
  bad "同時刻の run_started_at の決め方が id 順になっていない (rc=$RC): $(dump)"
fi
_tie_same="[$(mkrun 962 completed '"failure"' develop "$D2" "$D2" schedule "$D1"),$(mkrun 963 completed '"success"' develop "$D2" "$D2" schedule "$D1")]"
_tie_same_rev="[$(mkrun 963 completed '"success"' develop "$D2" "$D2" schedule "$D1"),$(mkrun 962 completed '"failure"' develop "$D2" "$D2" schedule "$D1")]"
for _arr in "$_tie_same" "$_tie_same_rev"; do
  STUB_SCHEDULE_RUNS="$_arr" STUB_LOG_TOTALS="963=63" run_checker
  if [ "$RC" -eq 0 ] && has_line 'EVIDENCE_RUN_ID=963' && ! has_line 'EVIDENCE_RUN_ID=962'; then
    ok "同時刻の run_started_at は配列の並びによらず id の大きい run を採る"
  else
    bad "同時刻の run の採否が配列の並びに左右される (rc=$RC): $(dump)"
  fi
done

# 進行中 run のフォールバック側も run_started_at 順。先に始まった側の updated_at を新しくし、古い順に並べる。
SCHED_TWO_RUNNING="[$(mkrun 964 in_progress null develop "$D3" "$D0" schedule "$D3"),$(mkrun 965 in_progress null develop "$D2" "$D1" schedule "$D1")]"
STUB_SCHEDULE_RUNS="$SCHED_TWO_RUNNING" run_checker
if [ "$RC" -eq 0 ] && has_line 'EVIDENCE=running' && has_line 'EVIDENCE_RUN_ID=965' && ! has_line 'EVIDENCE_RUN_ID=964'; then
  ok "進行中 run の名指しも run_started_at 順（updated_at 順・無ソートに戻らない）"
else
  bad "進行中 run の名指しが run_started_at 順になっていない (rc=$RC): $(dump)"
fi

# 長時間 run の扱い: 先に始まって後に終わった run（updated_at が新しい）より、後に始まった run を採る。
SCHED_LONG_RUN="[$(mkrun 958 completed '"failure"' develop "$D3" "$D0" schedule "$D3"),$(mkrun 959 completed '"success"' develop "$D2" "$D1" schedule "$D2")]"
STUB_SCHEDULE_RUNS="$SCHED_LONG_RUN" STUB_LOG_TOTALS="959=59" run_checker
if [ "$RC" -eq 0 ] && has_line 'EVIDENCE_RUN_ID=959' && ! has_line 'EVIDENCE_RUN_ID=958'; then
  ok "長時間 run: 完了順ではなく開始順で、後に始まった run を採る"
else
  bad "長時間 run の扱いが run_started_at 順になっていない (rc=$RC): $(dump)"
fi

# schedule run が古い順に並んだ応答でも、cron 行は最新 run を指す（無ソートで .[0] を
# 採る変異を殺す）。
STUB_SCHEDULE_RUNS="$SCHED_TWO_OLD_FIRST" STUB_LOG_TOTALS="904=88" run_checker
if [ "$RC" -eq 0 ] && has_line 'CRON_RUN_ID=904' && has_line 'EVIDENCE_RUN_ID=904' \
  && ! has_line 'CRON_RUN_ID=903'; then
  ok "応答の並び順によらず最新 run を採る（API の返却順に依存しない）"
else
  bad "応答の先頭 run をそのまま採っている (rc=$RC): $(dump)"
fi

# 完了扱いなのに conclusion が null の run は「pending 扱いで success」にせず判定不能へ倒す。
COMPLETED_NULL_CONCLUSION="[$(mkrun 905 completed null develop "$D1" "$D1" schedule)]"
STUB_SCHEDULE_RUNS="$COMPLETED_NULL_CONCLUSION" run_checker
unavailable_case "completed なのに conclusion が null"

# success 以外の完了 conclusion は、どの値でも成功実績としては failed。
for _concl in cancelled timed_out skipped; do
  STUB_SCHEDULE_RUNS="[$(mkrun 906 completed "\"${_concl}\"" develop "$D1" "$D1" schedule)]" run_checker
  if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' && has_line 'EVIDENCE=failed' \
    && has_line "EVIDENCE_CONCLUSION=${_concl}"; then
    ok "conclusion=${_concl} は成功実績にならない（EVIDENCE=failed）"
  else
    bad "conclusion=${_concl} の扱いが想定と違う (rc=$RC): $(dump)"
  fi
done

# --- ケース 5: 既定ブランチ以外の dispatch 成功 → 受理しない -----------------------
DISPATCH_OTHER_BRANCH="[$(mkrun 223 completed '"success"' feature/x "$D0" "$D0" workflow_dispatch)]"
STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" STUB_DISPATCH_RUNS="$DISPATCH_OTHER_BRANCH" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' && has_line 'EVIDENCE_RUN_ID=111' \
  && ! has_line 'EVIDENCE_RUN_ID=223' && ! has_line 'RUN_ID=223'; then
  ok "既定ブランチ以外の ref で走った dispatch 成功は成功実績として受理されない"
else
  bad "既定ブランチ外の dispatch を受理した (rc=$RC): $(dump)"
fi
# 既定ブランチは API から解決する（ハードコードしていない）。
STUB_DEFAULT_BRANCH=feature/x STUB_SCHEDULE_RUNS='[]' \
  STUB_DISPATCH_RUNS="$DISPATCH_OTHER_BRANCH" STUB_LOG_TOTALS="223=42" run_checker
# schedule run が無く workflow 作成から 14 日超なので CRON=stale（exit 1）。既定ブランチが
# 動けば同じ run が成功実績として採られることを、総合判定込みで固定する。
if [ "$RC" -eq 1 ] && has_line 'DEFAULT_BRANCH=feature/x' && has_line 'CRON=stale' \
  && has_line 'EVIDENCE=satisfied' && has_line 'EVIDENCE_RUN_ID=223'; then
  ok "既定ブランチは GitHub API（repos/OWNER/REPO の default_branch）から解決する（develop をハードコードしていない）"
else
  bad "既定ブランチの解決が API 応答に従っていない (rc=$RC): $(dump)"
fi

# --- ケース 6: 受理対象の run が stale 閾値を超えている → stale --------------------
# cron は進行中の schedule run で生存。完了 run は 30 日前の dispatch 成功だけ。
DISPATCH_OK_STALE="[$(mkrun 224 completed '"success"' develop "$D30" "$D30" workflow_dispatch)]"
STUB_SCHEDULE_RUNS="$SCHED_RUNNING" STUB_DISPATCH_RUNS="$DISPATCH_OK_STALE" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=stale' && has_line 'CRON=alive' \
  && has_line 'EVIDENCE=stale' && has_line 'EVIDENCE_RUN_ID=224'; then
  ok "stale 閾値は dispatch run にも schedule run と同一基準で適用される"
else
  bad "stale 閾値の適用が dispatch run に効いていない (rc=$RC): $(dump)"
fi
# 閾値は --max-age-days に従う（固定値ではない）。
STUB_SCHEDULE_RUNS="$SCHED_RUNNING" STUB_DISPATCH_RUNS="$DISPATCH_OK_STALE" \
  STUB_LOG_TOTALS="224=55" run_checker --max-age-days 60
if [ "$RC" -eq 0 ] && has_line 'HEALTH=healthy' && has_line 'EVIDENCE_RUN_ID=224'; then
  ok "stale 閾値は --max-age-days で動く（14 を焼き込んでいない）"
else
  bad "--max-age-days が stale 判定へ効いていない (rc=$RC): $(dump)"
fi

# --- ケース 7: 判定不能は exit 2 で healthy へ倒れない -----------------------------
STUB_FAIL_META=1 run_checker;      unavailable_case "リポジトリメタデータ不達"
STUB_FAIL_WORKFLOW=1 run_checker;  unavailable_case "workflow 情報の不達"
STUB_FAIL_SCHEDULE=1 run_checker;  unavailable_case "schedule run 一覧の不達"
STUB_FAIL_DISPATCH=1 run_checker;  unavailable_case "workflow_dispatch run 一覧の不達"
STUB_BROKEN_META=1 run_checker;    unavailable_case "壊れた JSON（リポジトリメタデータ）"
STUB_BROKEN_WORKFLOW=1 run_checker; unavailable_case "壊れた JSON（workflow 情報）"
STUB_BROKEN_SCHEDULE=1 run_checker; unavailable_case "壊れた JSON（run 一覧）"

# 必須フィールド欠落（head_branch を落とす）— 「該当なし」と読んで受理側にも
# 非受理側にも黙って倒れないこと。
NO_BRANCH='[{"id":331,"status":"completed","conclusion":"success","created_at":"'"$D1"'","updated_at":"'"$D1"'","run_started_at":"'"$D1"'","event":"workflow_dispatch","html_url":"https://example.invalid/runs/331"}]'
STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" STUB_DISPATCH_RUNS="$NO_BRANCH" run_checker
unavailable_case "run の必須フィールド欠落（head_branch）"

# 時刻フィールドが空文字（型は string なので型検査だけでは通る）。GNU date は `date -d ""` を
# 「今日 0 時」として受理するため、素通しすると Linux でだけ「今日 = 鮮度内」の success に化ける。
EMPTY_UPDATED='[{"id":907,"status":"completed","conclusion":"success","head_branch":"develop","created_at":"'"$D1"'","updated_at":"","run_started_at":"'"$D1"'","event":"schedule","html_url":"https://example.invalid/runs/907"}]'
STUB_SCHEDULE_RUNS="$EMPTY_UPDATED" run_checker
unavailable_case "run の updated_at が空文字（型は string）"

EMPTY_CREATED='[{"id":908,"status":"completed","conclusion":"success","head_branch":"develop","created_at":"","updated_at":"'"$D1"'","run_started_at":"'"$D1"'","event":"schedule","html_url":"https://example.invalid/runs/908"}]'
STUB_SCHEDULE_RUNS="$EMPTY_CREATED" run_checker
unavailable_case "run の created_at が空文字（型は string）"

NON_ISO='[{"id":909,"status":"completed","conclusion":"success","head_branch":"develop","created_at":"yesterday","updated_at":"yesterday","run_started_at":"yesterday","event":"schedule","html_url":"https://example.invalid/runs/909"}]'
STUB_SCHEDULE_RUNS="$NON_ISO" run_checker
unavailable_case "run の時刻が ISO 8601 でない文字列"

# run_started_at は成功実績の順序と鮮度の基準（Issue `#3306`）。欠落・空文字を created_at / updated_at で
# 代替すると、それぞれ re-run の失敗の取り逃がし・ログ期限切れの誤判定へ戻るので、判定不能へ倒す。
NO_STARTED='[{"id":910,"status":"completed","conclusion":"success","head_branch":"develop","created_at":"'"$D1"'","updated_at":"'"$D1"'","event":"schedule","html_url":"https://example.invalid/runs/910"}]'
STUB_SCHEDULE_RUNS="$NO_STARTED" STUB_LOG_TOTALS="910=10" run_checker
unavailable_case "run の run_started_at が欠落"
EMPTY_STARTED='[{"id":911,"status":"completed","conclusion":"success","head_branch":"develop","created_at":"'"$D1"'","updated_at":"'"$D1"'","run_started_at":"","event":"schedule","html_url":"https://example.invalid/runs/911"}]'
STUB_SCHEDULE_RUNS="$EMPTY_STARTED" STUB_LOG_TOTALS="911=10" run_checker
unavailable_case "run の run_started_at が空文字（型は string）"
NULL_STARTED='[{"id":912,"status":"completed","conclusion":"success","head_branch":"develop","created_at":"'"$D1"'","updated_at":"'"$D1"'","run_started_at":null,"event":"schedule","html_url":"https://example.invalid/runs/912"}]'
STUB_SCHEDULE_RUNS="$NULL_STARTED" STUB_LOG_TOTALS="912=10" run_checker
unavailable_case "run の run_started_at が null"
NONISO_STARTED='[{"id":913,"status":"completed","conclusion":"success","head_branch":"develop","created_at":"'"$D1"'","updated_at":"'"$D1"'","run_started_at":"yesterday","event":"schedule","html_url":"https://example.invalid/runs/913"}]'
STUB_SCHEDULE_RUNS="$NONISO_STARTED" STUB_LOG_TOTALS="913=10" run_checker
unavailable_case "run の run_started_at だけが ISO 8601 でない文字列"
# 並べ替えは文字列順なので、UTC 以外のオフセットが混ざると時刻順とずれる。下の 2 run は failure の方が
# 1 時間新しいが、文字列順では +09:00 の success が勝ち、受理すると healthy へ倒れる。
_day2="${D2%%T*}"
OFFSET_STARTED="[$(mkrun 914 completed '"success"' develop "$D2" "$D2" schedule "${_day2}T10:00:00+09:00"),$(mkrun 915 completed '"failure"' develop "$D2" "$D2" schedule "${_day2}T02:00:00Z")]"
STUB_SCHEDULE_RUNS="$OFFSET_STARTED" STUB_LOG_TOTALS="914=10" run_checker
unavailable_case "run の run_started_at が UTC 以外のオフセット（文字列順が時刻順とずれる）"

# workflow 側の created_at も同じ基準で検査する（未発火判定の分母になるため）。
STUB_WORKFLOW_CREATED="" run_checker
unavailable_case "workflow の created_at が空文字"

# API が絞り込みを守らなかった応答（schedule を頼んだのに dispatch が混ざる）。
WRONG_EVENT="[$(mkrun 332 completed '"success"' develop "$D1" "$D1" workflow_dispatch)]"
STUB_SCHEDULE_RUNS="$WRONG_EVENT" run_checker
unavailable_case "event 絞り込みを守らない応答"

# healthy へ倒れる直前のログ取得不能。
STUB_SCHEDULE_RUNS="$SCHED_OK_FRESH" STUB_FAIL_LOG=1 run_checker
unavailable_case "成功実績 run のログ取得不能"

# ログは読めたが suite サマリー行が無い（run-all の出力形が変わった / ログが truncate された）。
STUB_SCHEDULE_RUNS="$SCHED_OK_FRESH" STUB_LOG_NO_SUMMARY=1 run_checker
unavailable_case "成功実績 run のログに suite サマリーが無い"

# --- ケース 8: 三値の exit 契約が実測で区別できる -----------------------------------
STUB_SCHEDULE_RUNS="$SCHED_OK_FRESH" STUB_LOG_TOTALS="112=101" run_checker
rc_healthy="$RC"; health_healthy="$(printf '%s\n' "$OUT" | grep '^HEALTH=' || true)"
STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" run_checker
rc_failed="$RC"; health_failed="$(printf '%s\n' "$OUT" | grep '^HEALTH=' || true)"
STUB_FAIL_WORKFLOW=1 run_checker
rc_unknown="$RC"; health_unknown="$(printf '%s\n' "$OUT" | grep '^HEALTH=' || true)"
if [ "$rc_healthy" -eq 0 ] && [ "$rc_failed" -eq 1 ] && [ "$rc_unknown" -eq 2 ] \
  && [ "$health_healthy" = 'HEALTH=healthy' ] && [ "$health_failed" = 'HEALTH=failed' ] \
  && [ "$health_unknown" = 'HEALTH=unknown' ]; then
  ok "exit 契約の三値（0 healthy / 1 failed / 2 判定不能）が実測で区別できる"
else
  bad "三値の exit 契約が区別できない: healthy=$rc_healthy failed=$rc_failed unknown=$rc_unknown"
fi
run_checker --max-age-days -1
if [ "$RC" -eq 64 ]; then
  ok "引数不正は exit 64（判定の三値と混ざらない）"
else
  bad "引数不正が exit 64 でない (rc=$RC): $(dump)"
fi

# --- ケース 9: 進行中 / 初回発火前は exit 0 だが healthy ではない -------------------
STUB_SCHEDULE_RUNS="$SCHED_RUNNING" run_checker
if [ "$RC" -eq 0 ] && has_line 'HEALTH=running' && has_line 'EVIDENCE=running' \
  && has_line 'CRON=alive'; then
  ok "完了 run が無く進行中の run だけ: exit 0 / HEALTH=running（healthy ではない）"
else
  bad "進行中の判定が想定と違う (rc=$RC): $(dump)"
fi
STUB_WORKFLOW_CREATED="$D1" run_checker
if [ "$RC" -eq 0 ] && has_line 'HEALTH=warming-up' && has_line 'CRON=warming-up' \
  && has_line 'EVIDENCE=none'; then
  ok "run が 1 件も無く観測窓の内側: exit 0 / HEALTH=warming-up"
else
  bad "warming-up の判定が想定と違う (rc=$RC): $(dump)"
fi
STUB_WORKFLOW_CREATED="$D40" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=stale' && has_line 'CRON=stale'; then
  ok "run が 1 件も無く観測窓を超過: exit 1 / HEALTH=stale"
else
  bad "未発火 stale の判定が想定と違う (rc=$RC): $(dump)"
fi
# cron が未証明のまま dispatch 成功だけがある回は healthy にしない（発火の証拠が無い）。
STUB_WORKFLOW_CREATED="$D1" STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" run_checker
if [ "$RC" -eq 0 ] && has_line 'HEALTH=warming-up' && has_line 'CRON=warming-up' \
  && has_line 'EVIDENCE=satisfied' && ! has_line 'HEALTH=healthy'; then
  ok "cron 未発火（warming-up）+ dispatch 成功: 成功実績はあっても healthy にしない"
else
  bad "cron 未証明のまま healthy へ倒れた (rc=$RC): $(dump)"
fi

# 既定ブランチの改名直後（cron は発火しているのに既定ブランチ上の run が 1 件も無い）は、
# 初回発火前の warming-up と同じ exit 0 にしない — 担保が欠けた状態が黙って通る。
STUB_DEFAULT_BRANCH=main STUB_SCHEDULE_RUNS="$SCHED_OK_FRESH" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=stale' && has_line 'CRON=alive' \
  && has_line 'EVIDENCE=none' && ! has_line 'HEALTH=warming-up'; then
  ok "cron は発火しているのに既定ブランチ上の run が無い: exit 1（warming-up として黙らせない）"
else
  bad "既定ブランチと実行先の食い違いが exit 0 で黙った (rc=$RC): $(dump)"
fi

# --- ケース 10: 受理を緩める逃げ道が無い（負テスト。ACE-692-1）---------------------
for flag in --event --accept-dispatch --allow-any-branch --force-healthy --skip-cron-check --workflow; do
  STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" STUB_DISPATCH_RUNS="$DISPATCH_OTHER_BRANCH" \
    run_checker "$flag" schedule
  if [ "$RC" -eq 64 ] && ! has_line 'HEALTH=healthy'; then
    ok "負テスト: ${flag} は usage error（exit 64）で、判定を緩める入口にならない"
  else
    bad "負テスト: ${flag} が受理された (rc=$RC): $(dump)"
  fi
done

# 環境変数による緩和も無いこと。もっともらしい名前を一斉に立てても、既定ブランチ外の
# dispatch 成功は受理されない（判定は case 5 と同一結果のまま）。
FF_WEEKLY_HEALTH_ACCEPT_DISPATCH=1 WEEKLY_HEALTH_FORCE_HEALTHY=1 \
  FF_ALLOW_DISPATCH_BRANCH=any FF_CHECK_WEEKLY_RELAX=1 CHECK_WEEKLY_RUN_ALL_HEALTH_FORCE=healthy \
  STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" STUB_DISPATCH_RUNS="$DISPATCH_OTHER_BRANCH" run_checker
if [ "$RC" -eq 1 ] && has_line 'HEALTH=failed' \
  && ! has_line 'EVIDENCE_RUN_ID=223' && ! has_line 'RUN_ID=223'; then
  ok "負テスト: 緩和を示唆する環境変数を立てても判定は変わらない"
else
  bad "負テスト: 環境変数で判定が変わった (rc=$RC): $(dump)"
fi

# 上の実行時テストは「今ある名前」しか塞げない。判定スクリプトが**環境変数を 1 つも
# 読まない**ことを構造で固定する（新しい名前の逃げ道が足された時点で赤くなる）。
#
# 判定は「代入されない大文字変数を読んでいるか」だけでは足りない — 環境からの逃げ道は
# `VAR="${VAR:-0}"` の形で書かれるのが最も自然で、その行は代入も読みも同時に立てるため
# 単純な集合差では素通りする（実測: 総合判定の直前へ `FORCE_HEALTHY="${FORCE_HEALTHY:-0}"`
# を挿した変異が緑のままだった）。そこで**自分の最初の代入行より前（同じ行を含む）に
# 現れる読み**を環境読み取りとみなす。現行の
# `MAX_AGE_DAYS="$(... "$MAX_AGE_DAYS" ...)"` は先行行に `MAX_AGE_DAYS=14` があるため
# 誤検出しない。
undeclared_env_reads() { # $1: 判定スクリプト / stdout: 最初の代入より前に読まれる大文字変数
  awk '''
  {
    # コメント行も走査対象に含める（コメントだけ除外すると、そこに書かれた読み取りを
    # 見落とす形の空振りが起きる）。誤検出が出たらコメントの書き方を直す。
    decl = $0
    sub(/^[[:space:]]*/, "", decl)
    sub(/^local[[:space:]]+/, "", decl)
    if (match(decl, /^[A-Z][A-Z0-9_]*\+?=/)) {
      name = substr(decl, 1, RLENGTH - 1)
      sub(/\+$/, "", name)
      if (!(name in first_assign)) first_assign[name] = NR
    }
    if (match(decl, /^for[[:space:]]+[A-Za-z_][A-Za-z0-9_]*[[:space:]]/)) {
      split(decl, parts, /[[:space:]]+/)
      if (!(parts[2] in first_assign)) first_assign[parts[2]] = NR
    }
    line = $0
    while (match(line, /\$\{?#?[A-Za-z_][A-Za-z0-9_]*/)) {
      token = substr(line, RSTART, RLENGTH)
      sub(/^\$\{?#?/, "", token)
      if (token ~ /^[A-Z][A-Z0-9_]*$/ && !(token in first_use)) first_use[token] = NR
      line = substr(line, RSTART + RLENGTH)
    }
  }
  END {
    for (name in first_use) {
      if (!(name in first_assign) || first_use[name] <= first_assign[name]) print name
    }
  }
''' "$1" | sort
}
undeclared="$(undeclared_env_reads "$CHECKER")"
if [ -z "$undeclared" ]; then
  ok "負テスト: 判定スクリプトは環境変数を 1 つも読まない（自己参照代入の既定取りを含めて構造で塞ぐ）"
else
  bad "負テスト: 最初の代入より前に読まれる大文字変数がある（環境から緩和されうる）: $(printf '%s' "$undeclared" | tr '\n' ' ')"
fi

# --repo を省いた回の判定対象は文字どおり feel-flow/ff-dev-toolkit（ADR-086）。gh の解決先は
# GH_REPO やカレントの checkout で動き、非公開側の checkout で回すと非公開側を指す。そこから
# 導くと、別リポジトリの healthy で判定をすり替えられる（--repo と違い出力に選択の痕跡が残らない）。
# 差し替えの入口を一斉に立てる: GH_REPO、gh repo view の応答、origin が別リポジトリの checkout、
# 判定スクリプトの内部変数と同名の環境変数（REPO / WORKFLOW）。
ORIGIN_CHECKOUT="$TMP/other-checkout"
_origin_url=""
if git init -q "$ORIGIN_CHECKOUT" >/dev/null 2>&1 \
  && git -C "$ORIGIN_CHECKOUT" remote add origin https://github.com/other-owner/other-repo >/dev/null 2>&1; then
  _origin_url="$(git -C "$ORIGIN_CHECKOUT" config --get remote.origin.url 2>/dev/null || true)"
fi
if [ "$_origin_url" != "https://github.com/other-owner/other-repo" ]; then
  bad "origin が別リポジトリの checkout を作れていない（この検査は何も測っていない）: ${_origin_url:-none}"
else
  CALLS="$TMP/calls-default-repo"
  : > "$CALLS"
  GH_REPO=attacker/repo STUB_REPO=other-owner/other-repo REPO=attacker/repo WORKFLOW=weekly-run-all.yml \
    STUB_DEFAULT_BRANCH=main STUB_SCHEDULE_RUNS="[$(mkrun 801 completed '"success"' main "$D2" "$D2" schedule)]" \
    STUB_LOG_TOTALS="801=64" STUB_CALL_MARKER="$CALLS" run_checker_autorepo "$ORIGIN_CHECKOUT"
  if [ "$RC" -eq 0 ] && has_line 'HEALTH=healthy' && has_line 'REPO=feel-flow/ff-dev-toolkit' \
    && has_line 'DEFAULT_BRANCH=main' && has_line 'EVIDENCE_RUN_ID=801' \
    && ! has_line 'REPO=attacker/repo' && ! has_line 'REPO=other-owner/other-repo'; then
    ok "--repo 省略時の判定対象は feel-flow/ff-dev-toolkit（GH_REPO・origin・同名の環境変数で動かない）"
  else
    bad "--repo 省略時の判定対象が feel-flow/ff-dev-toolkit でない (rc=$RC): $(dump)"
  fi
  if all_calls_target "$CALLS" feel-flow/ff-dev-toolkit \
    && grep -qxF 'run view 801 --repo feel-flow/ff-dev-toolkit --log' "$CALLS"; then
    ok "--repo 省略時も gh への呼び出しはすべて feel-flow/ff-dev-toolkit の weekly-public-run-all.yml を明示する（gh repo view を呼ばない）"
  else
    bad "--repo 省略時の gh 呼び出しが既定の判定対象だけを名指ししていない: $(calls_dump "$CALLS")"
  fi
fi
# 陰性対照 — スタブ側は実 gh と同じく GH_REPO を優先する。判定スクリプトが gh repo view から
# 判定対象を導くように戻れば、上の検査は attacker/repo を観測して赤になる（空振りでないこと）。
_stub_repo_out="$(GH_REPO=attacker/repo STUB_REPO=owner/repo PATH="$BIN:$PATH" gh repo view --json nameWithOwner --jq .nameWithOwner)"
if [ "$_stub_repo_out" = "attacker/repo" ]; then
  ok "負テスト: スタブは実 gh と同様 GH_REPO を優先する（上の検査が空振りでない）"
else
  bad "負テスト: スタブが GH_REPO を無視している（GH_REPO の検査が空振りする）: $_stub_repo_out"
fi
# 陰性対照 — スタブは判定対象以外のワークフロー名（非公開側の weekly-run-all.yml）へ実 gh と
# 同じ 404 で応じる。判定スクリプトの WORKFLOW が戻れば、全ケースが判定不能へ倒れて赤になる。
if _stub_wf_out="$(PATH="$BIN:$PATH" gh api repos/owner/repo/actions/workflows/weekly-run-all.yml 2>&1)"; then
  bad "負テスト: スタブが非公開側のワークフロー名にも応答する（判定対象の検査が空振りする）: $_stub_wf_out"
elif [ "$_stub_wf_out" = "gh: Not Found (HTTP 404)" ]; then
  ok "負テスト: スタブは非公開側のワークフロー名へ 404 を返す（判定対象の検査が空振りでない）"
else
  bad "負テスト: 非公開側のワークフロー名へのスタブ応答が想定と違う: $_stub_wf_out"
fi
# 判定対象の定数を構造で固定する（ADR-086）。上書きの入口が増えていないことは、上の
# 「最初の代入より前に読まれる大文字変数」と引数パーサの catch-all が別に塞ぐ。
if [ "$(grep -c '^WORKFLOW=' "$CHECKER")" = 1 ] && grep -qxF 'WORKFLOW="weekly-public-run-all.yml"' "$CHECKER" \
  && [ "$(grep -c '^REPO=' "$CHECKER")" = 1 ] && grep -qxF 'REPO="feel-flow/ff-dev-toolkit"' "$CHECKER"; then
  ok "判定対象の定数は WORKFLOW=weekly-public-run-all.yml / REPO=feel-flow/ff-dev-toolkit の各 1 箇所"
else
  bad "判定対象の定数が想定と違う（WORKFLOW / REPO の代入が 1 箇所でない、または値が違う）"
fi

# 引数パーサの catch-all を構造で固定する。上のフラグ列挙は「いま名前を知っているもの」
# しか塞げず、catch-all が消えると未知のフラグが黙って無視される（受理側へ倒れうる）。
if grep -qF '*) die_usage "不明な引数: $1" ;;' "$CHECKER"; then
  ok "負テスト: 引数パーサが未知のフラグを catch-all で usage error にする"
else
  bad "負テスト: 引数パーサの catch-all が無い（未知のフラグが黙って無視される）"
fi

# --- ケース 11: 消費側の受理条件（HEALTH=healthy の行一致）が実際に成立する ---------
# sync-dev-toolkit 手順 0b は出力を行単位で包含判定する。行頭・行末の余計な装飾で
# その判定が空振りしないことを、同じ形の判定で確かめる。
STUB_SCHEDULE_RUNS="$SCHED_FAIL_FRESH" STUB_DISPATCH_RUNS="$DISPATCH_OK_FRESH" \
  STUB_LOG_TOTALS="221=207" run_checker
if [[ $'\n'"$OUT"$'\n' == *$'\n'"HEALTH=healthy"$'\n'* ]]; then
  ok "消費側と同じ行包含判定で HEALTH=healthy を受理できる"
else
  bad "消費側の行包含判定が空振りする: $(dump)"
fi

# --- ケース 12: 実行履歴の JSON が大きくても判定が成立する（Issue `#2031`）------------
# 実 API の run は 1 件 14KB ほどあり、workflow_dispatch の履歴 13 件で 184KB、schedule の 5 件で
# 64KB になった。jq へコマンドライン引数で渡すと、Linux の引数 1 つの上限（128KB）や Windows の
# コマンドライン全体の上限（32,767 文字）を超えて jq が起動できず HEALTH=unknown へ倒れていた。
# schedule と workflow_dispatch の両方を 140KB を超える履歴にして、ケース 1 と同じ判定になることを
# 確かめる（片側だけを大きくすると、もう片側だけが引数渡しへ戻る退行を見逃す）。fixture はファイルで
# 渡す（環境変数 1 つにも同じ上限があるため）。
BIG_SCHEDULE="$TMP/big-schedule.json"
BIG_DISPATCH="$TMP/big-dispatch.json"
jq -cn --argjson r "$(mkrun 111 completed '"failure"' develop "$D2" "$D2" schedule)" \
  '[$r + {pad: ("x" * 150000)}]' > "$BIG_SCHEDULE"
jq -cn --argjson r "$(mkrun 221 completed '"success"' develop "$D1" "$D1" workflow_dispatch)" \
  '[$r + {pad: ("x" * 150000)}]' > "$BIG_DISPATCH"
_big_sched="$(wc -c < "$BIG_SCHEDULE" | tr -d ' ')"
_big_disp="$(wc -c < "$BIG_DISPATCH" | tr -d ' ')"
if [ "${_big_sched:-0}" -gt 140000 ] && [ "${_big_disp:-0}" -gt 140000 ]; then
  STUB_SCHEDULE_RUNS_FILE="$BIG_SCHEDULE" STUB_DISPATCH_RUNS_FILE="$BIG_DISPATCH" \
    STUB_LOG_TOTALS="221=207 111=101" run_checker
  if [ "$RC" -eq 0 ] && has_line 'HEALTH=healthy' && has_line 'EVIDENCE_RUN_ID=221'; then
    ok "140KB を超える実行履歴（schedule ${_big_sched} / dispatch ${_big_disp} バイト）でも結合で落ちず、HEALTH=healthy と判定する"
  else
    bad "大きな実行履歴で判定が成立しない (rc=$RC): $(dump)"
  fi
else
  bad "大きな実行履歴の fixture を作れていない（schedule ${_big_sched:-0} / dispatch ${_big_disp:-0} バイト。この検査は何も測っていない）"
fi

# --- 週 1 回の通し検査（非公開側の定期実行）の赤で公開を止める判定（ADR-106）---------
FULL_GATE_CASES_REACHED=0
# shellcheck source=cases/full-gate.sh
. "$SCRIPT_DIR/cases/full-gate.sh"
[ "$FULL_GATE_CASES_REACHED" -eq 1 ] || bad '週 1 回の通し検査のケース（cases/full-gate.sh）を最後まで実行していない'

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✗ weekly-health-contract verify: ${FAIL} 件 fail / ${PASS} 件 pass" >&2
  FF_REACHED_END=1
  exit 1
fi
echo "✓ weekly-health-contract verify: 全 ${PASS} 件 pass"
FF_REACHED_END=1
exit 0
