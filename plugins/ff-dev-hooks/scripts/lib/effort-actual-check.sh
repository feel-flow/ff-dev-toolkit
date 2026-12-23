#!/usr/bin/env bash
# Source-only: ff-effort ブロックの未記入判定と Refs 継続報告マーカー判定の共有ライブラリ。
# hooks/guard-effort-actual.sh と scripts/lib/finish-precheck.sh の両方がこれを読み込み、
# precheck が ready を出した Refs PR が直後の工数ガードで止まらないよう判定を 1 箇所へ揃える。
# bash 3.2 互換。呼び出し元のシェルオプション（set -e / set -u 等）を変更しない。

# ブロックがあるのに effort_ai_actual が未記入か（集計器 scripts/effort-report.sh の
# planned_only と同形の判定）。
# stdin: Issue 本文
# 終了コード:
#   0 = 未記入（整った ff-effort ブロックがあり effort_ai_actual が空・欠落・(未記入)）
#   1 = それ以外（ブロック不在・記入済み・書式不正・単位不一致）
#   2 以上 = awk 実行失敗（呼び出し側で判定不能 / fail-open を選ぶ）
ff_effort_actual_is_unfilled() {
  LC_ALL=C awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    # 集計器 as_hours(): 未記入は -1、数値でない値・0 以下は -2（書式不正）、
    # `effort_unit` の宣言と値の単位の食い違いは -3（unit_mismatch）
    function as_hours(s, unit,   v) {
      s = trim(s)
      if (s == "" || s == "(未記入)") return -1
      if (s ~ /^[0-9]+(\.[0-9]+)?h$/) {
        if (unit != "h") return -3
        sub(/h$/, "", s); v = s + 0
        return (v <= 0) ? -2 : v
      }
      if (s ~ /^[0-9]+(\.[0-9]+)?d$/) {
        if (unit == "h") return -3
        sub(/d$/, "", s); v = s + 0
        return (v <= 0) ? -2 : v * 8
      }
      return -2
    }
    {
      line = $0
      gsub(/\r/, "", line)   # CRLF / CRCRLF 本文でも集計器・ガードと同じ行に見えるようにする
      if (line == "<!-- ff-effort:begin -->") {
        if (hasblock) broken = 1   # 2 組目
        inblock = 1; hasblock = 1; next
      }
      if (line == "<!-- ff-effort:end -->") {
        if (inblock != 1) broken = 1   # begin より前 / 2 組目
        inblock = 0; closed = 1; next
      }
      if (inblock != 1) next
      if (line !~ /^-[ ]*[a-z_]+[ ]*:/) next
      colon = index(line, ":")
      key = substr(line, 1, colon - 1)
      val = substr(line, colon + 1)
      sub(/^-[ ]*/, "", key); key = trim(key)
      val = trim(val)
      if (key == "effort_human_planned") { if (hp_seen) broken = 1; hp_seen = 1; hp_raw = val }
      else if (key == "effort_ai_planned") { if (ap_seen) broken = 1; ap_seen = 1; ap_raw = val }
      else if (key == "effort_ai_actual") { if (aa_seen) broken = 1; aa_seen = 1; aa_raw = val }
      else if (key == "effort_unit") { if (un_seen) broken = 1; un_seen = 1; unit = val }
    }
    END {
      if (!hasblock) exit 1
      if (!closed) broken = 1           # 未閉鎖ブロックは集計器でも malformed
      if (broken) exit 1
      if (un_seen && unit != "h") exit 1
      hp = hp_seen ? as_hours(hp_raw, unit) : -1
      ap = ap_seen ? as_hours(ap_raw, unit) : -1
      aa = aa_seen ? as_hours(aa_raw, unit) : -1
      if (hp == -2 || ap == -2 || aa == -2) exit 1
      if (hp == -3 || ap == -3 || aa == -3) exit 1
      if (aa < 0) exit 0                # planned_only（未記入）
      exit 1
    }
  '
}

# Refs だけの未記入 Issue について、対象 PR の完了報告がコメントにあるか判定する。
# 引数:
#   $1 = {comments: [{body: ...}, ...]} 形式の JSON 文字列
#   $2 = マーカー文字列（例: <!-- close-issue-report:PR-42 -->）
# stdout:
#   hit    = 印がある
#   miss   = 読めたが印が無い
#   unread = comments を解釈できない（配列でない・要素が object でない・body が null/string でない等）
ff_effort_refs_report_state() {
  local state=""
  [ -n "${2:-}" ] || { printf '%s\n' unread; return 0; }
  state="$(printf '%s' "$1" | jq -r --arg marker "$2" '
    if (type != "object") or ((.comments | type) != "array") then "unread"
    elif any(.comments[]; (type != "object") or ((.body != null) and ((.body | type) != "string"))) then "unread"
    elif any(.comments[]; ((.body // "") | contains($marker))) then "hit"
    else "miss"
    end
  ' 2>/dev/null)" || state="unread"
  state="${state//$'\r'/}"
  case "$state" in
    hit | miss | unread) printf '%s\n' "$state" ;;
    *) printf '%s\n' unread ;;
  esac
}

_ff_effort_actual_check_loaded=1
