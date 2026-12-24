#!/usr/bin/env bash
# 空振り検出: 判定スクリプト・スキル本文・実行票の雛形・/goal の雛形のどれかが無い、スクリプトかスキル本文が空、雛形・例・/goal の文のフェンスの言語名が変わった、質問・朝の報告・AC の照合の参照文書のどれかが空、の 12 件はどれも赤になる（2026-12-24 macOS bash 3.2 実測）。
#   ほかに隔離コピーへ 1 か所ずつ当てた変異 74 件もすべて赤、無害な追記 2 件は緑（同日の実測）。
#   承認の写し（範囲・上限・塊・Issue・セキュリティを広げる、読めない写しを信じる、本文・雛形から手順を消す）の変異 25 件もすべて赤（同日の実測）。
#   終わる条件（上限時間・上限の塊・続けて失敗・未着手なしを外す / 境界を 1 つずらす / 上限の後の成功で解除する）、
#   判定できない（ブロック無し・2 つ・閉じていない・書式の版・塊 0 件・連番・未知の状態・読めない行・値の重複・
#   暦に無い時刻・未来の時刻・進行中 2 つ を通す）、任せる範囲（前方一致・重複を通す / 判定できない回に広い側を出す）、
#   マージ（範囲・状態・制限時間・塊ごとの承認・実装後の判定の不明を通す / 既定を no にする）、awk が動かない回を
#   信じる・行と終了コードの食い違いを通す、本文を引数で渡す（「名前=値」のパスで代入と読まれる）、CR を残す、
#   雛形（既定をマージまで・上限 5・開始済み・2 行に割れた例）、/goal の文とスキル本文・参照文書から条件を消す・ゆるめる、の各形。
#
# scripts/long-run-check.sh（長時間実行の実行票を読み、続けるか終えるか・マージしてよいかを出す）の
# 振る舞い検査（Issue `#3338`）。
#
# スキル long-run は、動かし続ける役を Claude Code の `/goal` に任せる。判定役は会話に出た内容だけを
# 見るので、終わる条件はこのスクリプトの出力の行が担う。ここが壊れると、夜のあいだ誰も見ていない
# ところで「止まらない」か「任せていないマージが通る」になる。合成の実行票で実際に動かして固定する。
#
# 検査:
#   N1. 続ける: 続きの塊・期限・数・現在時刻の行（全行の一致）。進行中があればそれを先に返す
#   N2. 終える: 上限時間（ちょうどの境界）・上限の塊（failed も数える）・続けて失敗・未着手なし。
#       続けて失敗は、一度達したら後の塊が成功しても終えるのまま。1 塊の制限時間の境界
#   U1. 判定できない: ファイル・ブロック・書式・塊・時刻・値の異常。どれも rc=2・PR まで・承認なしで、
#       続けるの行を出さない
#   S1. 任せる範囲と抜き出しは、読み取れない回に任せない側へ倒し、判定は続ける
#   G1. 承認の写し: 実行票を後から広げても効かない（範囲・抜き出し・セキュリティ）。上限・塊・Issue が増えた回と、
#       渡された写しを読めない回は判定できない。狭めた回はそのまま続ける。渡さない回は任せない側
#   M1. merge: 許すのは条件がそろった回だけ。範囲・状態・制限時間・セキュリティの承認と実装後の判定
#   I1. 入力の形: CRLF・`=` を含むパス・閏日・年またぎ・自由文に書式と似た文字があっても同じ判定
#   F1. 失敗の側: awk が動かない・出力と終了コードが食い違う回は判定できない。引数エラーは rc=64
#   D1. スキル本文・雛形・`/goal` の文が、スクリプトの書式と値に合っている
#
# 依存: bash・awk・mktemp・sed・cksum。通信しない（gh を呼ばない）。一時領域を作れない環境では skip せず赤で終わる。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/long-run-check.sh .claude-plugin/plugin.json
# run-all-depends: skills/long-run/ skills/close-issue/references/ac-judgement.md
# run-all-not-depends: skills/close-issue/SKILL.md 照合する文言の中のリンク（実体は読まない）
# run-all-not-depends: scripts/review-route.sh 書いてはいけない文言の中の名前（実行しない）

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
TARGET="${PLUGIN_ROOT}/scripts/long-run-check.sh"
SKILL="${PLUGIN_ROOT}/skills/long-run/SKILL.md"
REFS="${PLUGIN_ROOT}/skills/long-run/references"
CLOSE_ISSUE="${PLUGIN_ROOT}/skills/close-issue/references/ac-judgement.md"

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

echo "== long-run-check: 続けるか終えるか・マージしてよいかの判定 =="

for f in "${TARGET}" "${SKILL}" "${REFS}/run-ledger.md" "${REFS}/goal.md" "${REFS}/questions.md" "${REFS}/morning-report.md" "${CLOSE_ISSUE}"; do
  if [[ ! -s "${f}" ]]; then
    echo "✗ long-run-check verify: 対象が見つからないか、空です: ${f}" >&2
    exit 1
  fi
done
if ! TMP="$(mktemp -d "${TMPDIR:-/tmp}/long-run-check.XXXXXX")" || [[ ! -d "${TMP}" ]]; then
  echo "✗ long-run-check verify: 一時ディレクトリを作れません（検査は 1 件も実行されていません）" >&2
  exit 1
fi
FINISHED=0
cleanup() {
  local rc=$?
  rm -rf "${TMP}"
  if [[ "${FINISHED}" -ne 1 ]]; then
    echo "✗ long-run-check verify: suite が途中で終了しました（rc=${rc}）" >&2
    exit 1
  fi
  exit "${rc}"
}
trap cleanup EXIT
finish() { FINISHED=1; exit "$1"; }

# 検査対象は作業ツリーの実体なので、継承した plugin root の handoff を外して呼ぶ。
ISOLATE=(env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u FF_DEV_TOOLKIT_SKILL_FILE)
OUT="${TMP}/out"; ERR="${TMP}/err"; RC=0
# 標準入力は閉じる: 本文を読み損ねた実装が端末の入力を待ち続けると、赤にならず止まるだけになる
run() { RC=0; "${ISOLATE[@]}" bash "${TARGET}" "$@" >"${OUT}" 2>"${ERR}" </dev/null || RC=$?; }

NOW="2026-05-10T06:00:00Z"
LEDGER="${TMP}/issue-body.txt"
# 検査データの Issue / PR 番号は `@101` と書き、使う直前に番号記号へ置き換える（架空の番号が、公開先から
# 辿れない参照として数えられないようにする）
numbered() { tr '@' '#'; }
# 実行票を作る。既定の行を引数で差し替える: `行頭=新しい行`（新しい行が空なら消す）。塊の行は CHUNKS で渡す
CHUNKS=""
EXTRA=""
ledger() { # [行頭=行]...
  local line key repl out spec
  {
    printf '%s\n' '# 前置きの文章' '' '<!-- ff-long-run:begin -->'
    while IFS= read -r line; do
      out="${line}"
      for spec in "$@"; do
        key="${spec%%=*}"; repl="${spec#*=}"
        case "${line}" in "- ${key}"*) out="${repl}" ;; esac
      done
      [[ -z "${out}" ]] || printf '%s\n' "${out}"
    done <<'FIELDS'
- 書式: 1
- 任せる範囲: PR まで
- 抜き出し: 承認なし
- 開始時刻: 2026-05-10T01:00:00Z
- 上限時間: 8h
- 上限の塊: 4
- 続けて失敗の上限: 2
- 1 塊の制限時間: 5h
FIELDS
    [[ -z "${CHUNKS}" ]] || printf '%s\n' "${CHUNKS}"
    [[ -z "${EXTRA}" ]] || printf '%s\n' "${EXTRA}"
    printf '%s\n' '<!-- ff-long-run:end -->' '' '## 決めたこと' '- 塊 9: ブロックの外の行は読まない'
  } | numbered >"${LEDGER}"
}
# 塊の行を 1 文字ずつの状態から作る: p=pending r=running m=merged R=pr-ready f=failed
chunks() { # <状態の並び> [進行中の開始時刻]
  local seq="$1" since="${2:-2026-05-10T05:00:00Z}" i=0 c st at
  CHUNKS=""
  while [[ "${i}" -lt "${#seq}" ]]; do
    c="${seq:${i}:1}"; i=$((i + 1)); at="2026-05-10T02:00:00Z"
    case "${c}" in
      p) st=pending; at="-" ;; r) st=running; at="${since}" ;; m) st=merged ;; R) st=pr-ready ;; f) st=failed ;;
    esac
    CHUNKS="${CHUNKS}${CHUNKS:+
}- 塊 ${i}: ${st} | @$((100 + i)) @$((200 + i)) | セキュリティ=なし | 予定=3.5h | 開始=${at} | PR @$((300 + i))"
  done
}
next() { run next --ledger "${LEDGER}" --now "${1:-${NOW}}"; }
# 承認の写し: 今の実行票を、始める前に利用者が答えた内容として残す
APPROVED="${TMP}/approved-ledger.md"
approve() { cp "${LEDGER}" "${APPROVED}"; }
nexta() { run next --ledger "${LEDGER}" --approved "${APPROVED}" --now "${NOW}"; }

has() { local want="$1" line; while IFS= read -r line; do [[ "${line}" != "${want}" ]] || return 0; done <"${OUT}"; return 1; }
expect() { # <label> <rc> [行]...
  local label="$1" want="$2" missing="" line; shift 2
  for line in "$@"; do has "${line}" || missing="${missing} [${line}]"; done
  if [[ "${RC}" -eq "${want}" && -z "${missing}" ]]; then ok "${label}"
  else bad "${label}: rc=${RC}（期待 ${want}）無い行:${missing:- なし} / 出力: $(tr '\n' ' ' <"${OUT}") $(tail -n 1 "${ERR}")"; fi
}
# 判定できない回: rc=2・任せない側の値・理由の名指しがそろい、続ける / 許す の行が無い
expect_undetermined() { # <label> <理由の部分文字列> [LR_NOW の値]
  local text; text="$(cat "${OUT}")"
  case "${text}" in
    *LR_DECISION=continue*|*LR_DECISION=stop*|*LR_MERGE=allow*) bad "$1: 続ける側の行が出ている — ${text}"; return ;;
  esac
  case "${text}" in
    *"LR_REASON=判定できない: "*"$2"*) ;;
    *) bad "$1: 理由に「$2」が無い（rc=${RC}）— ${text}"; return ;;
  esac
  expect "$1" 2 "LR_SCOPE=PR まで" "LR_EXTRACT=承認なし" "LR_NOW=${3:-${NOW}}"
}

# ── N1: 続ける ───────────────────────────────────────────────────────────────
chunks mpp; ledger; next
numbered >"${TMP}/want" <<'WANT'
LR_DECISION=continue
LR_REASON=次は塊 2
LR_NOW=2026-05-10T06:00:00Z
LR_SCOPE=PR まで
LR_EXTRACT=承認なし
LR_ELAPSED_MIN=300
LR_NEXT_CHUNK=2
LR_NEXT_ISSUES=@102 @202
LR_NEXT_STATE=pending
LR_CHUNK_DEADLINE=2026-05-10T11:00:00Z
LR_OVERTIME=no
LR_DONE=1
LR_FAILED=0
LR_ATTEMPTED=1
LR_DECIDED=0
LR_QUESTIONS=0
LR_RETURNED=0
WANT
if [[ "${RC}" -eq 0 && "$(cat "${OUT}")" == "$(cat "${TMP}/want")" ]]; then ok "N1: 1 塊が終わったら次の未着手の塊・期限・数・現在時刻を出す（全行一致）"; else bad "N1: 出力が違う（rc=${RC}）— $(tr '\n' ' ' <"${OUT}")"; fi
chunks mrp; ledger; next
expect "N1: 進行中の塊があれば、未着手より先にそれを返す（期限は塊の開始から数える）" 0 \
  "LR_DECISION=continue" "LR_NEXT_CHUNK=2" "LR_NEXT_STATE=running" "LR_CHUNK_DEADLINE=2026-05-10T10:00:00Z" "LR_DONE=1"
chunks mRfp
EXTRA='- 推奨案で決めた: @101 並びは新しい順
- 朝の質問: @103 残すか | 推奨: 残す
- 朝の質問: PR @302 をマージしてよいか
- 差し戻し: PR @301 並びを戻した'
ledger; next
expect "N1: 終えた塊は merged と pr-ready、手を付けた塊は failed も含めて数え、3 種の行を数える" 0 \
  "LR_DECISION=continue" "LR_NEXT_CHUNK=4" "LR_DONE=2" "LR_FAILED=1" "LR_ATTEMPTED=3" "LR_DECIDED=1" "LR_QUESTIONS=2" "LR_RETURNED=1"
EXTRA=""
chunks p; ledger; run next --ledger "${LEDGER}"
case "$(sed -n 's/^LR_NOW=//p' "${OUT}")" in
  20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z) ok "N1: --now を省くと実行時刻を UTC で出す" ;;
  *) bad "N1: 現在時刻の行が無いか形が違う — $(tr '\n' ' ' <"${OUT}")" ;;
esac

# ── N2: 終える ───────────────────────────────────────────────────────────────
chunks mp; ledger
next 2026-05-10T08:59:59Z; expect "N2: 上限時間の 1 秒前は続ける" 0 "LR_DECISION=continue" "LR_ELAPSED_MIN=479"
next 2026-05-10T09:00:00Z; expect "N2: 上限時間ちょうどで終える" 1 "LR_DECISION=stop" "LR_REASON=上限時間（8h）に達した" "LR_NOW=2026-05-10T09:00:00Z"
chunks mrp; ledger; next 2026-05-10T09:00:00Z
expect "N2: 終えるとき、進行中の塊を朝へ回すと名指しする" 1 "LR_DECISION=stop" "LR_REASON=上限時間（8h）に達した。進行中の塊 2 は朝へ回す"
chunks mmmp; ledger; next; expect "N2: 3 塊までは続ける" 0 "LR_DECISION=continue"
chunks mRmmp; ledger; next; expect "N2: 4 塊に手を付けたら、残りがあっても終える" 1 "LR_DECISION=stop" "LR_REASON=手を付けた塊が上限（4 塊）に達した" "LR_NEXT_CHUNK=5"
chunks mfmfp; ledger; next; expect "N2: 上限の塊には failed も数える" 1 "LR_DECISION=stop" "LR_ATTEMPTED=4" "LR_DONE=2"
chunks mfp; ledger; next; expect "N2: 失敗 1 塊では続ける" 0 "LR_DECISION=continue"
chunks ffp; ledger; next; expect "N2: 2 塊続けて失敗で終える" 1 "LR_DECISION=stop" "LR_REASON=続けて 2 塊が失敗した（上限 2）"
chunks fmfpp; ledger '上限の塊=- 上限の塊: 9'; next; expect "N2: 間に成功を挟んだ失敗は、続けた失敗に数えない" 0 "LR_DECISION=continue"
chunks ffmp; ledger; next; expect "N2: 一度上限に達したら、後の塊が成功しても終えるのまま" 1 "LR_DECISION=stop" "LR_REASON=続けて 2 塊が失敗した（上限 2）"
chunks mR; ledger; next; expect "N2: 未着手の塊が無ければ終える" 1 "LR_DECISION=stop" "LR_REASON=未着手の塊が無い" "LR_NEXT_CHUNK=none" "LR_CHUNK_DEADLINE=none"
chunks rp 2026-05-10T01:00:01Z; ledger; next; expect "N2: 1 塊の制限時間の 1 秒前は過ぎていない" 0 "LR_OVERTIME=no"
chunks rp 2026-05-10T01:00:00Z; ledger; next; expect "N2: 1 塊の制限時間ちょうどで、朝へ回すよう名指しする" 0 "LR_OVERTIME=yes" "LR_NEXT_CHUNK=1" "LR_REASON=塊 1 が 1 塊の制限時間（5h）を過ぎた。朝へ回してから、もう一度調べる"

# ── U1: 判定できない ─────────────────────────────────────────────────────────
chunks mpp
run next --ledger "${TMP}/missing.md" --now "${NOW}"; expect_undetermined "U1: ファイルが無い" "ファイルが無い"
run next --ledger "${TMP}" --now "${NOW}"; expect_undetermined "U1: ファイルではなくディレクトリ" "ファイルが無い"
: >"${LEDGER}"; next; expect_undetermined "U1: 空の本文" "ブロックが見つからない"
printf '%s\n' '# 実行票' '- 塊 1: pending' >"${LEDGER}"; next; expect_undetermined "U1: 目印の無い本文" "ブロックが見つからない"
ledger; sed 's/ff-long-run:begin/ff-long-run-begin/' "${LEDGER}" >"${TMP}/x"; mv "${TMP}/x" "${LEDGER}"; next
expect_undetermined "U1: 始まりの目印の書式が違う" "ブロックが見つからない"
ledger; sed '/ff-long-run:end/d' "${LEDGER}" >"${TMP}/x"; mv "${TMP}/x" "${LEDGER}"; next
expect_undetermined "U1: 終わりの目印が無い" "ブロックが閉じていない"
ledger; cat "${LEDGER}" "${LEDGER}" >"${TMP}/x"; mv "${TMP}/x" "${LEDGER}"; next
expect_undetermined "U1: ブロックが 2 つある" "ブロックが 2 つ以上ある"
ledger '書式=- 書式: 2'; next; expect_undetermined "U1: 書式の版が違う" "書式の版が 1 ではない"
ledger '書式='; next; expect_undetermined "U1: 書式の版が無い" "書式の版が書かれていない"
CHUNKS=""; ledger; next; expect_undetermined "U1: 塊が 0 件" "塊が 0 件"
chunks mpp
ledger "上限の塊=メモ書きの行"; next; expect_undetermined "U1: ブロックの中に読めない行がある" "読めない行がある"
ledger "上限の塊=- 上限の塊：4"; next; expect_undetermined "U1: 全角のコロンで書いた行" "読めない行がある"
ledger "上限の塊=- 上限の数: 4"; next; expect_undetermined "U1: 知らない名前の行" "読めない行がある"
ledger "上限の塊=- 上限の塊: "; next; expect_undetermined "U1: 値の無い行" "読めない行がある"
EXTRA='- 朝の質問: 1 行目
続きの行'; ledger; next; expect_undetermined "U1: 自由文が 2 行に割れた" "読めない行がある"; EXTRA=""
for key in 開始時刻 上限時間 上限の塊 続けて失敗の上限 "1 塊の制限時間"; do
  ledger "${key}="; next; expect_undetermined "U1: 「${key}」の行が無い" "${key}を読めない"
done
ledger; EXTRA='- 上限時間: 20h'; ledger; next; expect_undetermined "U1: 同じ名前の行が 2 行ある" "「上限時間」の行が 2 行以上ある"; EXTRA=""
for value in 0h 8 100h 8.5h 八h; do ledger "上限時間=- 上限時間: ${value}"; next; expect_undetermined "U1: 上限時間が ${value}" "上限時間を読めない"; done
for value in 0 -1 4塊; do ledger "上限の塊=- 上限の塊: ${value}"; next; expect_undetermined "U1: 上限の塊が ${value}" "上限の塊を読めない"; done
ledger "続けて失敗の上限=- 続けて失敗の上限: 0"; next; expect_undetermined "U1: 続けて失敗の上限が 0" "続けて失敗の上限を読めない"
ledger "1 塊の制限時間=- 1 塊の制限時間: 5時間"; next; expect_undetermined "U1: 1 塊の制限時間の単位が違う" "1 塊の制限時間を読めない"
ledger "開始時刻=- 開始時刻: -"; next; expect_undetermined "U1: 開始時刻がまだ無い" "開始時刻がまだ書かれていない"
for value in "2026-05-10 01:00" "2026-05-10T01:00:00+09:00" "2026-02-29T01:00:00Z" "2026-13-01T00:00:00Z" "2026-05-10T24:00:00Z"; do
  ledger "開始時刻=- 開始時刻: ${value}"; next; expect_undetermined "U1: 開始時刻が ${value}" "開始時刻を読めない"
done
ledger "開始時刻=- 開始時刻: 2026-05-10T06:00:01Z"; next; expect_undetermined "U1: 開始時刻が未来" "開始時刻が未来になっている"
ledger
run next --ledger "${LEDGER}" --now "tomorrow"; expect_undetermined "U1: --now を読めない" "現在時刻を読めない" unknown
run next --ledger "${LEDGER}" --now ""; expect_undetermined "U1: --now が空" "現在時刻を読めない" unknown
run next --ledger "${LEDGER}" --now "2026-02-30T00:00:00Z"; expect_undetermined "U1: --now が暦に無い日付" "現在時刻が暦に無い" unknown
GOOD='- 塊 1: merged | @101 | セキュリティ=なし | 予定=3.5h | 開始=2026-05-10T02:00:00Z'
bad_chunk() { CHUNKS="${GOOD}
$2"; ledger; next; expect_undetermined "U1: $1" "$3"; }
bad_chunk "未知の状態" '- 塊 2: done | @102 | セキュリティ=なし | 予定=3.5h | 開始=-' "塊 2 の状態を読めない"
bad_chunk "番号が飛んでいる" '- 塊 3: pending | @102 | セキュリティ=なし | 予定=3.5h | 開始=-' "連番になっていない"
bad_chunk "番号が重なっている" '- 塊 1: pending | @102 | セキュリティ=なし | 予定=3.5h | 開始=-' "連番になっていない"
bad_chunk "項目が足りない" '- 塊 2: pending | @102 | 予定=3.5h | 開始=-' "項目が足りない"
bad_chunk "Issue の番号が無い" '- 塊 2: pending | なし | セキュリティ=なし | 予定=3.5h | 開始=-' "Issue 番号を読めない"
bad_chunk "セキュリティの区分が違う" '- 塊 2: pending | @102 | セキュリティ=あり | 予定=3.5h | 開始=-' "セキュリティの区分を読めない"
bad_chunk "予定が数字ではない" '- 塊 2: pending | @102 | セキュリティ=なし | 予定=半日 | 開始=-' "予定を読めない"
bad_chunk "開始の項目が違う" '- 塊 2: pending | @102 | セキュリティ=なし | 予定=3.5h | 未着手' "開始時刻を読めない"
bad_chunk "進行中なのに開始時刻が無い" '- 塊 2: running | @102 | セキュリティ=なし | 予定=3.5h | 開始=-' "進行中の塊 2 に開始時刻が無い"
bad_chunk "塊の開始時刻が未来" '- 塊 2: running | @102 | セキュリティ=なし | 予定=3.5h | 開始=2026-05-10T07:00:00Z' "塊 2 の開始時刻が未来になっている"
chunks rrp; ledger; next; expect_undetermined "U1: 進行中が 2 つある" "進行中の塊が 2 つ以上ある"

# ── S1: 任せる範囲と抜き出し ─────────────────────────────────────────────────
chunks mpp
ledger '任せる範囲=- 任せる範囲: マージまで' '抜き出し=- 抜き出し: 承認あり'; approve; nexta
expect "S1: 完全に一致した 1 行だけが「マージまで」「承認あり」になる" 0 "LR_SCOPE=マージまで" "LR_EXTRACT=承認あり"
for value in '' '- 任せる範囲: ' '- 任せる範囲: マージまで（たぶん）' '- 任せる範囲：マージまで' '- 任せる範囲: 全部'; do
  ledger "任せる範囲=${value}"; nexta; expect "S1: 範囲が「${value:-行が無い}」なら PR までとして続ける" 0 "LR_DECISION=continue" "LR_SCOPE=PR まで"
done
EXTRA='- 任せる範囲: マージまで
- 抜き出し: 承認あり'; ledger '任せる範囲=- 任せる範囲: マージまで' '抜き出し=- 抜き出し: 承認あり'; nexta
expect "S1: 同じ行が 2 行あれば、どちらも任せない側にする" 0 "LR_DECISION=continue" "LR_SCOPE=PR まで" "LR_EXTRACT=承認なし"; EXTRA=""
ledger '抜き出し='; nexta; expect "S1: 抜き出しの行が無ければ承認なしとして続ける" 0 "LR_DECISION=continue" "LR_EXTRACT=承認なし"

# ── G1: 承認の写し ───────────────────────────────────────────────────────────
WIDE=('任せる範囲=- 任せる範囲: マージまで' '抜き出し=- 抜き出し: 承認あり')
chunks mpp; ledger; approve; ledger "${WIDE[@]}"; nexta
expect "G1: 始めた後に範囲と抜き出しを広げても、写しの側を使う" 0 "LR_DECISION=continue" "LR_SCOPE=PR まで" "LR_EXTRACT=承認なし"
ledger "${WIDE[@]}"; approve; next
expect "G1: 写しを渡さない回は、実行票に書いてあっても任せない側にする" 0 "LR_DECISION=continue" "LR_SCOPE=PR まで" "LR_EXTRACT=承認なし"
ledger '上限時間=- 上限時間: 6h' '上限の塊=- 上限の塊: 3'; nexta
expect "G1: 始めた後に狭めた回は、狭いほうで続ける" 0 "LR_DECISION=continue" "LR_SCOPE=PR まで" "LR_EXTRACT=承認なし"
for value in '上限時間=- 上限時間: 9h' '上限の塊=- 上限の塊: 5' '続けて失敗の上限=- 続けて失敗の上限: 3' '1 塊の制限時間=- 1 塊の制限時間: 6h'; do
  ledger; approve; ledger "${value}"; nexta; expect_undetermined "G1: 始めた後に大きくした「${value#*=- }」" "上限が、始める前の承認より大きい"
done
ledger; approve; chunks mppp; ledger; nexta; expect_undetermined "G1: 始めた後に塊が足された" "始める前の承認に無い塊がある"
chunks mpp; ledger; approve; CHUNKS="${CHUNKS/@102 @202/@102 @999}"; ledger; nexta
expect_undetermined "G1: 始めた後に Issue が差し替えられた" "塊 2 に、始める前の承認に無い Issue がある"
chunks mpp; CHUNKS="${CHUNKS/@102 @202/@102 @20}"; ledger; nexta
expect_undetermined "G1: 番号の一部だけが同じ Issue" "塊 2 に、始める前の承認に無い Issue がある"
chunks mpp; CHUNKS="${CHUNKS/@102 @202/@202}"; ledger; nexta
expect "G1: 塊から Issue を外した回は、そのまま続ける" 0 "LR_DECISION=continue" "LR_NEXT_CHUNK=2"
ledger '開始時刻=- 開始時刻: -'; approve; ledger; nexta
expect "G1: 始める前に作った写し（開始時刻なし）を読める" 0 "LR_DECISION=continue"
awk '{ printf "%s\r\n", $0 }' "${APPROVED}" >"${TMP}/x"; mv "${TMP}/x" "${APPROVED}"; nexta
expect "G1: CRLF の写しを読める" 0 "LR_DECISION=continue"
for value in "" "${TMP}/no-such-file" "${TMP}"; do
  run next --ledger "${LEDGER}" --approved "${value}" --now "${NOW}"
  expect_undetermined "G1: 写しのファイルが無い（「${value##*/}」）" "始める前の承認の写しを読めない"
done
: >"${APPROVED}"; nexta; expect_undetermined "G1: 写しが空" "始める前の承認の写しを読めない"
ledger '書式=- 書式: 2'; approve; ledger; nexta; expect_undetermined "G1: 写しの書式の版が違う" "始める前の承認の写しを読めない"
ledger '開始時刻=- 開始時刻: -'; approve; nexta
expect_undetermined "G1: 写しが正しければ、始める前の確認は開始時刻だけを理由にする" "開始時刻がまだ書かれていない"

# ── M1: マージしてよいか ─────────────────────────────────────────────────────
# 既定の写しは、始める前に「マージまで」と答え、どの塊にも承認を付けた内容。狭い側の挙動は実行票の側で作る
chunks mpp; CHUNKS="${CHUNKS//セキュリティ=なし/セキュリティ=承認あり}"
ledger '任せる範囲=- 任せる範囲: マージまで'; approve
merge() { run merge --ledger "${LEDGER}" --approved "${APPROVED}" --now "${NOW}" "$@"; }
merge_case() { # <label> <区分> <判定 or -> <rc> <LR_MERGE の値>
  CHUNKS="- 塊 1: running | @101 | セキュリティ=$2 | 予定=3.5h | 開始=2026-05-10T05:00:00Z"
  ledger '任せる範囲=- 任せる範囲: マージまで'
  if [[ "$3" == "-" ]]; then merge --chunk 1; else merge --chunk 1 --security "$3"; fi
  expect "M1: $1" "$4" "LR_MERGE=$5"
}
merge_case "見込みに当たらず、実装後も当たらない塊は許す" なし no 0 allow
merge_case "見込みに当たらなかったが、実装後に当たった塊は止める" なし yes 1 hold
merge_case "実装後の判定が unknown なら止める" なし unknown 1 hold
merge_case "実装後の判定を渡さなければ止める" なし - 1 hold
merge_case "実装後の判定が yes / no 以外なら止める" なし YES 1 hold
merge_case "「PR まで」と決めた塊は、実装後に当たらなくても止める" 承認なし no 1 hold
merge_case "「PR まで」と決めた塊は、実装後に当たっても止める" 承認なし yes 1 hold
merge_case "マージまでの承認がある塊は、当たっても許す" 承認あり yes 0 allow
merge_case "マージまでの承認がある塊は、当たらなくても許す" 承認あり no 0 allow
merge_case "マージまでの承認があっても、判定できなければ止める" 承認あり unknown 1 hold
run merge --ledger "${LEDGER}" --now "${NOW}" --chunk 1 --security no
expect "M1: 承認の写しを渡さない回は止める" 1 "LR_MERGE=hold" "LR_SCOPE=PR まで" "LR_REASON=実行票の「マージまで」を、始める前の承認の写しで確かめられないので、朝に決める"
cp "${APPROVED}" "${TMP}/approved.wide"
widened() { # <label> <写しの区分> <実行票の区分> <実装後の判定>
  CHUNKS="- 塊 1: pending | @101 | セキュリティ=$2 | 予定=3.5h | 開始=-"; ledger '任せる範囲=- 任せる範囲: マージまで'; approve
  merge_case "$1" "$3" "$4" 1 hold
}
widened "始めた後に「承認なし」を「承認あり」へ変えても、許さない" 承認なし 承認あり yes
widened "始めた後に「承認なし」を「なし」へ変えても、許さない" 承認なし なし no
widened "始めた後に「なし」を「承認あり」へ変えても、当たった塊は許さない" なし 承認あり yes
CHUNKS="- 塊 1: running | @101 | セキュリティ=なし | 予定=3.5h | 開始=2026-05-10T05:00:00Z"
ledger; approve; ledger '任せる範囲=- 任せる範囲: マージまで'; merge --chunk 1 --security no
expect "M1: 始めた後に任せる範囲を「マージまで」へ変えても、許さない" 1 "LR_MERGE=hold" "LR_SCOPE=PR まで" "LR_REASON=実行票の「マージまで」を、始める前の承認の写しで確かめられないので、朝に決める"
mv "${TMP}/approved.wide" "${APPROVED}"
chunks rp; ledger; merge --chunk 1 --security no
expect "M1: 任せる範囲が「PR まで」なら止める" 1 "LR_MERGE=hold" "LR_SCOPE=PR まで"
ledger '任せる範囲='; merge --chunk 1 --security no; expect "M1: 任せる範囲を読み取れなければ止める" 1 "LR_MERGE=hold" "LR_SCOPE=PR まで"
chunks mp; ledger '任せる範囲=- 任せる範囲: マージまで'
merge --chunk 2 --security no; expect "M1: 未着手の塊は止める" 1 "LR_MERGE=hold" "LR_REASON=塊 2 は進行中ではない"
merge --chunk 1 --security no; expect "M1: 終わった塊は止める" 1 "LR_MERGE=hold"
merge --chunk 3 --security no; expect_undetermined "M1: 実行票に無い塊" "塊 3 が実行票に無い"; expect "M1: 実行票に無い塊は hold も出す" 2 "LR_MERGE=hold"
chunks r 2026-05-10T01:00:00Z; ledger '任せる範囲=- 任せる範囲: マージまで'; merge --chunk 1 --security no
expect "M1: 1 塊の制限時間を過ぎた塊は止める" 1 "LR_MERGE=hold" "LR_REASON=塊 1 が 1 塊の制限時間を過ぎたので、朝に決める"
chunks r; ledger '任せる範囲=- 任せる範囲: マージまで' '書式=- 書式: 2'; merge --chunk 1 --security no
expect_undetermined "M1: 実行票を判定できない" "書式の版"; expect "M1: 実行票を判定できない回は hold を出す" 2 "LR_MERGE=hold"
merge --chunk 1 --security no --now "x"; expect "M1: 現在時刻を読めない回も hold を出す" 2 "LR_MERGE=hold"

# ── I1: 入力の形 ─────────────────────────────────────────────────────────────
chunks mrp; EXTRA='- 朝の質問: 塊 2: pending | <!-- ff-long-run:end --> と - 任せる範囲: マージまで を含む文'; ledger; next
cp "${OUT}" "${TMP}/lf.out"
expect "I1: 自由文の中身は解釈しない" 0 "LR_DECISION=continue" "LR_SCOPE=PR まで" "LR_QUESTIONS=1" "LR_NEXT_CHUNK=2"; EXTRA=""
awk '{ printf "%s\r\n", $0 }' "${LEDGER}" >"${TMP}/x"; mv "${TMP}/x" "${LEDGER}"; next
if [[ "${RC}" -eq 0 ]] && cmp -s "${OUT}" "${TMP}/lf.out"; then ok "I1: CRLF の本文でも LF と同じ出力になる"; else bad "I1: CRLF で出力が変わる（rc=${RC}）— $(tr '\n' ' ' <"${OUT}")"; fi
mkdir -p "${TMP}/a=b dir"; chunks mp; ledger; cp "${LEDGER}" "${TMP}/a=b dir/x=y.md"
run next --ledger "${TMP}/a=b dir/x=y.md" --now "${NOW}"; expect "I1: 空白を含むパスを読める" 0 "LR_DECISION=continue" "LR_NEXT_CHUNK=2"
# awk が代入と読むのは「名前=値」の形の相対パスだけなので、相対パスで確かめる
cd "${TMP}/a=b dir"; run next --ledger "x=y.md" --now "${NOW}"; cd "${SCRIPT_DIR}"
expect "I1: 「名前=値」の形の相対パスを読める" 0 "LR_DECISION=continue" "LR_NEXT_CHUNK=2"
chunks p; ledger '開始時刻=- 開始時刻: 2028-02-28T23:30:00Z'; next 2028-02-29T00:30:00Z
expect "I1: 閏日をまたいでも経過と期限が合う" 0 "LR_ELAPSED_MIN=60" "LR_CHUNK_DEADLINE=2028-02-29T05:30:00Z"
ledger '開始時刻=- 開始時刻: 2026-12-31T21:00:00Z'; next 2026-12-31T23:15:30Z
expect "I1: 年をまたぐ期限を出せる" 0 "LR_ELAPSED_MIN=135" "LR_CHUNK_DEADLINE=2027-01-01T04:15:30Z"
sum="$(cksum <"${LEDGER}")"; next; if [[ "$(cksum <"${LEDGER}")" == "${sum}" ]]; then ok "I1: 実行票を書き換えない"; else bad "I1: 実行票が変わった"; fi
impls=""
for impl in mawk gawk original-awk; do
  command -v "${impl}" >/dev/null 2>&1 || continue
  impls="${impls} ${impl}"; mkdir -p "${TMP}/bin-${impl}"; ln -sf "$(command -v "${impl}")" "${TMP}/bin-${impl}/awk"
  chunks mrp; ledger; next; cp "${OUT}" "${TMP}/ref.out"
  PATH="${TMP}/bin-${impl}:${PATH}" next
  if [[ "${RC}" -eq 0 ]] && cmp -s "${OUT}" "${TMP}/ref.out"; then ok "I1: awk を ${impl} に替えても同じ出力"; else bad "I1: ${impl} で出力が変わる（rc=${RC}）"; fi
done
[[ -n "${impls}" ]] || echo "  ○ skip: mawk / gawk / original-awk のいずれも無いため、awk の実装差は未検査"

# ── F1: 失敗の側 ─────────────────────────────────────────────────────────────
chunks mp; ledger
fake_awk() { # <label> <終了コード> <stdout>
  mkdir -p "${TMP}/fake"; printf '#!/bin/sh\nprintf "%%b" "%s"\nexit %s\n' "$3" "$2" >"${TMP}/fake/awk"; chmod +x "${TMP}/fake/awk"
  PATH="${TMP}/fake:${PATH}" next; expect_undetermined "F1: $1" "実行票を読む処理が動かなかった"
}
fake_awk "awk が何も出さずに rc=0 で終わる" 0 ""
fake_awk "awk が何も出さずに rc=1 で終わる（終えると重なる値）" 1 ""
fake_awk "awk が何も出さずに rc=2 で終わる（構文エラーと同じ値）" 2 ""
fake_awk "続けるの行を出して失敗で終わる" 1 'LR_DECISION=continue\n'
fake_awk "next なのに merge の行を出す" 0 'LR_MERGE=allow\n'
chunks r; ledger '任せる範囲=- 任せる範囲: マージまで'
printf '#!/bin/sh\necho LR_DECISION=continue\n' >"${TMP}/fake/awk"
fake_merge() { PATH="${TMP}/fake:${PATH}" run merge --ledger "${LEDGER}" --now "${NOW}" --chunk 1 --security no "$@"; }
fake_merge
expect "F1: merge なのに next の行を出す回は hold にする" 2 "LR_MERGE=hold" "LR_REASON=判定できない: 実行票を読む処理が動かなかった"
printf '#!/bin/sh\necho LR_MERGE=allow\nexit 1\n' >"${TMP}/fake/awk"
fake_merge
expect "F1: 許すの行を出して失敗で終わる回は hold にする" 2 "LR_MERGE=hold" "LR_REASON=判定できない: 実行票を読む処理が動かなかった"
printf '#!/bin/sh\necho LR_MERGE=allow\n' >"${TMP}/fake/awk"; fake_merge --approved "${APPROVED}"
expect "F1: 承認の写しを読む処理が動かない回は、許すの行が出ていても hold にする" 2 "LR_MERGE=hold" "LR_REASON=判定できない: 始める前の承認の写しを読めない"
usage_case() { local label="$1"; shift; run "$@"; if [[ "${RC}" -eq 64 && ! -s "${OUT}" ]]; then ok "F1: ${label}（rc=64・stdout 無し）"; else bad "F1: ${label}: rc=${RC} $(cat "${OUT}")"; fi; }
usage_case "サブコマンドが無い"
usage_case "未知のサブコマンド" check --ledger "${LEDGER}"
usage_case "--ledger が無い" next
usage_case "未知の引数" next --ledger "${LEDGER}" --force
usage_case "next に --chunk を渡す" next --ledger "${LEDGER}" --chunk 1
usage_case "merge に --chunk が無い" merge --ledger "${LEDGER}"
usage_case "--chunk が 0" merge --ledger "${LEDGER}" --chunk 0
usage_case "--approved に値が無い" next --ledger "${LEDGER}" --approved

# ── D1: スキル本文との一致 ───────────────────────────────────────────────────
# 雛形（run-ledger.md の markdown フェンス）を取り出し、そのまま判定に掛ける
awk '/^```markdown$/ { p = 1; next } p && /^```$/ { exit } p' "${REFS}/run-ledger.md" >"${TMP}/template.md"
cp "${TMP}/template.md" "${LEDGER}"; next; expect_undetermined "D1: 雛形のまま（開始前）は続けない" "開始時刻がまだ書かれていない"
sed 's/^- 開始時刻: -$/- 開始時刻: 2026-05-10T01:00:00Z/' "${TMP}/template.md" >"${LEDGER}"; next
expect "D1: 雛形に開始時刻を入れると、塊 1 から「PR まで」で始まる" 0 "LR_DECISION=continue" "LR_NEXT_CHUNK=1" "LR_SCOPE=PR まで" "LR_CHUNK_DEADLINE=2026-05-10T11:00:00Z"
for line in '- 上限時間: 8h' '- 上限の塊: 4' '- 続けて失敗の上限: 2' '- 1 塊の制限時間: 5h'; do
  if grep -xF -- "${line}" "${TMP}/template.md" >/dev/null; then ok "D1: 雛形の既定が「${line#- }」"; else bad "D1: 雛形に「${line#- }」が無い"; fi
done
# 進めながら足す 3 種の行の例（run-ledger.md の text フェンス）も、そのまま読める
awk '/^```text$/ { p = 1; next } p && /^```$/ { exit } p' "${REFS}/run-ledger.md" >"${TMP}/examples"
EXTRA="$(cat "${TMP}/examples")"; chunks mp; ledger; EXTRA=""; next
expect "D1: 足す行の例がそのまま読め、1 件ずつ数えられる" 0 "LR_DECIDED=1" "LR_QUESTIONS=1" "LR_RETURNED=1"
# /goal の文: 字数の上限（4,000 字）に、実値で伸びる分を足しても収まる
awk '/^```text$/ { p = 1; next } p && /^```$/ { exit } p' "${REFS}/goal.md" >"${TMP}/goal.txt"
chars="$(LC_ALL=C tr -d '\200-\277' <"${TMP}/goal.txt" | wc -c | tr -d ' ')"
if [[ "${chars}" -gt 200 && "${chars}" -le 3700 ]]; then ok "D1: /goal の雛形が ${chars} 字（上限 4,000 字まで 300 字以上の余り）"; else bad "D1: /goal の雛形の字数が範囲外: ${chars}"; fi
goal="$(cat "${TMP}/goal.txt")"
for needle in "/goal " "3 つの数（終えた塊・朝の質問・差し戻し）を実行票へ書いたことが、会話に示されている" "A・B・C・D のどれでもない間は未達とする" "C: 実行票を読めない・書けない" "D: 別のセッションが同じ実行票を進めていると分かり" "LR_DECISION=stop" "LR_DECISION=continue にも stop にもならず" "LR_MERGE=allow" "公開リリース、本番への反映、履歴の書き換え、外部サービスの権限・課金の設定変更はしない" "断られた操作は繰り返さず"; do
  case "${goal}" in *"${needle}"*) ok "D1: /goal の雛形に「${needle}」がある" ;; *) bad "D1: /goal の雛形に「${needle}」が無い" ;; esac
done
skill="$(cat "${SKILL}")"
for needle in "長時間実行" "寝ている間に進めて" \
  "FF_DEV_TOOLKIT_ROOT=\"\${FF_DEV_TOOLKIT_ROOT}\" bash \"\${FF_DEV_TOOLKIT_ROOT}/scripts/long-run-check.sh\" next --ledger " \
  "FF_DEV_TOOLKIT_ROOT=\"\${FF_DEV_TOOLKIT_ROOT}\" bash \"\${FF_DEV_TOOLKIT_ROOT}/scripts/long-run-check.sh\" merge --ledger " \
  "終了コードが 0 で、かつ \`LR_DECISION=continue\` の行がある回だけ" \
  "**任せる範囲の既定は「PR まで」**" "**この中でやらないこと**: 公開リリース、本番への反映、履歴の書き換え" \
  "断られた操作は、書き方や道具を変えて繰り返さない" "それ以外: マージしない" "**どの呼び方でも、最初にホストを確かめる**" \
  "\`FAILURE\` / \`ERROR\` | 終える" "の手順 1（precheck）](../close-issue/SKILL.md#1-固定手順の実行precheck)を **その塊の PR 番号** で実行した出力の" "\`SECURITY_SENSITIVE=\` の値を渡す" \
  "どの答えでもマージせず、任せる範囲を「PR まで」に固定する" "写しを実行票から作り直さない" "**「PR まで」の塊も行う**" \
  "**マージのコマンドを実行する直前に、実行票の本文を取り直して同じコマンドをもう一度実行する**" \
  "先に、その Issue のために入れた変更をブランチから取り除き" "next --ledger \"<実行票の本文のファイル>\" --approved \"<承認の写し>\"" \
  "--security \"<yes か no か unknown>\" --approved \"<承認の写し>\"" \
  "「開始時刻がまだ書かれていない」なら正しい" "1 塊の制限時間が延びる" "その回だけの答えなので毎回聞き直す" \
  "\`- #<決定 Issue の番号> へ移した: <元の条件>\`"; do
  case "${skill}" in *"${needle}"*) ok "D1: スキル本文に「${needle}」がある" ;; *) bad "D1: スキル本文に「${needle}」が無い" ;; esac
done
# 別の作業ツリーの差分を読む判定を、マージの可否に渡さない（手順 3 の --files は始める前の見込みなので別）
case "${skill}" in *"review-route.sh --git --base"*) bad "D1: マージの可否に、今いる作業ツリーの差分の判定を渡している" ;; *) ok "D1: マージの可否に、今いる作業ツリーの差分の判定を渡さない" ;; esac
# 安全側の既定は、質問の表と実行票の書き方にもある。推奨案の列が「マージまで」に変わったら赤
row_default() { # <ファイル> <行頭> <推奨案の列の値>
  local got; got="$(LC_ALL=C awk -F ' [|] ' -v head="$2" 'index($0, head) == 1 { n++; v = $4 } END { print n + 0 ":" v }' "$1")"
  if [[ "${got}" == "1:$3" ]]; then ok "D1: 「$2」の推奨案が「$3」"; else bad "D1: 「$2」の推奨案が「$3」でない: ${got}"; fi
}
row_default "${REFS}/questions.md" "| Q1 | 今回の全体 | どこまで任せるか" "PR まで"
row_default "${REFS}/questions.md" "| Q3 | 塊 2" "PR まで"
row_default "${REFS}/questions.md" "| Q4 |" "今回は入れない"
text_has() { # <ファイル> <文>
  if grep -F -- "$2" "$1" >/dev/null; then ok "D1: ${1##*/} に「$2」がある"; else bad "D1: ${1##*/} に「$2」が無い"; fi
}
text_has "${REFS}/questions.md" 'Q1 の推奨案は常に「PR まで」。前の回の答えは持ち越さない'
text_has "${REFS}/questions.md" 'では、Q1 を聞かずに「PR まで」に固定し'
text_has "${REFS}/run-ledger.md" '「全部推奨で」の返事は `PR まで`'
text_has "${REFS}/morning-report.md" '`running` の塊を朝へ回した後に実行した `long-run-check.sh next` の出力から写す'
text_has "${CLOSE_ISSUE}" 'その実行票で `running` の塊に入っている Issue から、実行中に抜き出す場合だけ'
text_has "${CLOSE_ISSUE}" '`- #<決定 Issue の番号> へ移した: <元の条件>`（チェックボックスなし）'

echo
if [[ "${FAIL}" -gt 0 ]]; then
  echo "✗ long-run-check verify: ${FAIL} 件失敗 / ${PASS} 件成功" >&2
  finish 1
fi
echo "✓ long-run-check verify: ${PASS} 件成功"
finish 0
