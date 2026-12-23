# shellcheck shell=bash
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する
# shellcheck disable=SC2034,SC2154

# (n) 巡回カウンタ（tests/lib/review-round-counter.sh）。上限を超える巡の起動を deny し、
# 記録が無い・読めない回は「判定不能 = 通す + 警告」。ここから先は既定値（上限 2）で測るので、
# 冒頭で 0（無効）へ固定した FF_REVIEW_ROUND_LIMIT を区間ごとに外す（`env -u`）。
# ---------------------------------------------------------------------------
echo "guard-review-in-flight: (n) 巡回カウンタ（上限 2 巡 / 3 巡目の起動を deny）"
clear_lock
clear_lanes
git -C "$REPO" add -A
git -C "$REPO" commit -q --allow-empty -m "n: baseline"
# 巡は PR のブランチで数える（統合ブランチ上は判定不能 = 数えない。(n13)）。fixture の初期
# ブランチ名は git の既定（main / master）に依るので、PR 相当のブランチへ移ってから測る。
N_BASE_BRANCH="$(git -C "$REPO" symbolic-ref --short HEAD)"
git -C "$REPO" branch n-base
git -C "$REPO" switch -q -c feature/n-rounds
N_DEF='-u FF_REVIEW_ROUND_LIMIT'
# 記録は git common dir 配下（出力先 `.review-results/` の外）。レーン置き場を消しても残る。
N_ROUNDS_DIR="$REPO/.git/ff-review-rounds"
n_reset() { clear_lanes; rm -rf "$N_ROUNDS_DIR"; }
n_file() { ls -1 "$N_ROUNDS_DIR"/*.tsv 2>/dev/null | head -n 1; }
n_heads() { # 記録の異なる HEAD の数
  local f
  f="$(n_file)"
  [ -n "$f" ] || { printf '0'; return 0; }
  awk -F '\t' 'NR > 1 && NF == 3 { s[$2] = 1 } END { n = 0; for (k in s) n++; print n }' "$f"
}
n_commit() { git -C "$REPO" commit -q --allow-empty -m "$1"; }
# 起動は隔離（isolation=worktree）を既定にする。隔離起動もレーンを取らないだけで巡としては
# 数えるので、同じ区間の Bash 起動が凍結（レーン）に当たらず、巡回の判定だけを観測できる。
n_agent() { agent_json "$1" Agent "" worktree; }
ack_agent_json() { # <prompt>
  jq -n --arg d "$REPO" --arg p "$1" \
  '{tool_name: "Agent", tool_input: {subagent_type: "pr-review-toolkit:code-reviewer", description: "review", prompt: $p, isolation: "worktree"},
    cwd: $d, hook_event_name: "PreToolUse"}'; }
assert_n_deny() { # <label>
  case "$REASON" in
    *'レビュー巡回の上限'*) assert_deny "$1" ;;
    *) bad "$1: 巡回上限の deny ではない: decision=[$DECISION] out=[$OUT]" ;;
  esac
}
assert_n_ask() { # <label>
  case "$REASON" in
    *'レビュー巡回の上限'*'利用者が決めます'*) assert_ask "$1" ;;
    *) bad "$1: 巡回上限の確認ではない: decision=[$DECISION] out=[$OUT]" ;;
  esac
}

# --- 記録が無い（初回 / 消えた）: 0 巡と見なさず、通す + 警告 + 1 巡目として記録 ---
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
case "$MESSAGE" in
  *'巡回の記録がありません'*'1 巡目として記録'*)
    if [ -z "$DECISION" ] && [ "$(n_heads)" = "1" ]; then
      ok "(n1) 記録が無い回は判定不能 = 通す + 警告し、この起動を 1 巡目として記録する"
    else
      bad "(n1) 記録不在の回の扱いが違う: decision=[$DECISION] heads=[$(n_heads)]"
    fi
    ;;
  *) bad "(n1) 記録が無い回に警告が出ない（0 巡と見なして黙って通した）: out=[$OUT]" ;;
esac

# --- 同じ HEAD の起動は同じ巡（並列起動の 2 本目・--resume・委譲のホスト側起動）---
run_hook "$(n_agent pr-review-toolkit:silent-failure-hunter)" "$N_DEF"
assert_silent "(n2) 記録済みの HEAD で起動した 2 本目は同じ巡として無音"
run_hook "$(bash_json 'bash scripts/multi-review.sh --base main')" "$N_DEF"
assert_silent "(n2) 同じ HEAD の Bash 起動（multi-review.sh）も同じ巡"
run_hook "$(n_agent pr-review-toolkit:pr-test-analyzer)" "$N_DEF"
if [ "$(n_heads)" = "1" ]; then ok "(n2) 同じ巡を何本起動しても数えるのは 1 巡（行数でなく異なる HEAD の数）"; else bad "(n2) 同じ HEAD が複数の巡に数えられた: heads=[$(n_heads)]"; fi

# --- fix を commit して 2 巡目: 上限内なので無音で記録 ---
n_commit "fix round 1"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_silent "(n3) 2 巡目（上限内）の起動は無音"
if [ "$(n_heads)" = "2" ]; then ok "(n3) 2 巡目が記録される"; else bad "(n3) 2 巡目が記録されない: heads=[$(n_heads)]"; fi

# --- 2 巡目の fix の後: 3 巡目の起動を deny（レーンを取らない）---
# 停止文に添える差分の規模の比較元。fixture の初期ブランチ名に依らないよう、追跡 ref を置いて測る。
git -C "$REPO" update-ref refs/remotes/origin/main n-base
printf 'x\ny\n' > "$REPO/n-size.txt"
git -C "$REPO" add n-size.txt
n_commit "fix round 2"
N_LANES_BEFORE="$(lane_count)"
run_hook "$(agent_json pr-review-toolkit:code-reviewer "" n3-agent)" "$N_DEF"
assert_n_deny "(n4) 2 巡目の fix の後の 3 巡目（Agent 起動）を deny する"
case "$REASON" in
  *'3 巡目'*'差分の規模: origin/main から 1 file changed, 2 insertions(+)'*'AC・最新コメント'*'前の修正が効かなかった原因'*'根拠・推奨策・検証方法'*'質問せず進め'*'未解消の Critical / Warning がある間はマージしません'*'承認記録'*'review-evidence.py dismiss'*'承認された 1 巡だけ FF_REVIEW_ROUND_ACK=1'*'再開条件'*) ok "(n4) deny 文が原因診断・自律対応・棄却と追加巡の承認境界を示す" ;;
  *) bad "(n4) deny 文に案内が欠けている: reason=[$REASON]" ;;
esac
# 停止文の共通形（末尾 3 行。scripts/lib/stop-block.sh / Issue `#2712`）: 巡回上限の deny も規則を名指しして終え、
# 次の一手は診断を先に促し、上限を通す操作を既定にしない
N_TAIL="$(printf '%s\n' "$REASON" | tail -n 3)"
if [ "$(printf '%s\n' "$N_TAIL" | sed -n 1p)" = '止めた層: ガード' ] \
  && case "$(printf '%s\n' "$N_TAIL" | sed -n 2p)" in '止めた規則: review-round-limit（tests/lib/review-round-counter.sh）— '?*) true ;; *) false ;; esac \
  && case "$(printf '%s\n' "$N_TAIL" | sed -n 3p)" in '次の一手: 親が原因と解決策を示し、'*'判断・承認が必要な点だけ'*) true ;; *) false ;; esac \
  && [ "$(printf '%s\n' "$REASON" | grep -c '^次の一手: ')" -eq 1 ]; then
  ok "(n4) 巡回上限の deny は末尾 3 行で停止理由と診断を案内する"
else
  bad "(n4) 巡回上限の deny の末尾 3 行が停止文でない: reason=[$REASON]"
fi
if [ "$(lane_count)" = "$N_LANES_BEFORE" ] && [ "$(n_heads)" = "2" ]; then
  ok "(n4) deny した起動（非隔離）はレーンも巡も残さない"
else
  bad "(n4) deny した起動がレーン / 巡を残した: lanes ${N_LANES_BEFORE}→$(lane_count) heads=[$(n_heads)]"
fi
run_hook "$(agent_json pr-review-toolkit:code-reviewer Agent n3-iso worktree)" "$N_DEF"
assert_n_deny "(n4) isolation=worktree の隔離起動も巡として数える（隔離既定の経路でゲートが空にならない）"
run_hook "$(bash_json 'FF_DEV_TOOLKIT_ROOT="/x" bash "/x/scripts/multi-review.sh" --base main')" "$N_DEF"
assert_n_deny "(n4) Bash の multi-review.sh 起動（環境代入 + 引用付きパス）も deny"
run_hook "$(bash_json 'bash /x/scripts/multi-agent.sh --task review --cli codex-cli')" "$N_DEF"
assert_n_deny "(n4) multi-agent.sh --task review（Codex 1 レーン）も deny"
run_hook "$(bash_json 'bash /x/scripts/codex-review.sh --base develop')" "$N_DEF"
assert_n_deny "(n4) codex-review.sh シムの起動も deny"

# 比較元と同じ内容なら規模の行を出さない（空の値を添えない）
git -C "$REPO" update-ref refs/remotes/origin/main HEAD
run_hook "$(bash_json 'bash scripts/multi-review.sh --base main')" "$N_DEF"
case "$REASON" in
  *'差分の規模: '*) bad "(n4) 差分が空の回に規模の行を出した: reason=[$REASON]" ;;
  *) assert_n_deny "(n4) 差分が空の回は規模の行を省いて deny する" ;;
esac
git -C "$REPO" update-ref refs/remotes/origin/main n-base

# --- レビューの起動ではないものは数えない ---
run_hook "$(bash_json 'grep -n review scripts/multi-review.sh')" "$N_DEF"
assert_silent "(n5) コマンド位置に無い言及（grep の引数）は起動ではない"
run_hook "$(bash_json 'bash scripts/multi-review.sh --dry-run')" "$N_DEF"
assert_silent "(n5) --dry-run はプラン表示で巡ではない"
run_hook "$(bash_json 'bash scripts/multi-agent.sh --task review --print-reviewers')" "$N_DEF"
assert_silent "(n5) --print-reviewers（環境チェック）は巡ではない"
run_hook "$(bash_json 'bash scripts/multi-review.sh --staged')" "$N_DEF"
assert_silent "(n5) --staged（commit 前の index レビュー）は PR の巡ではない"
run_hook "$(bash_json 'bash scripts/multi-agent.sh --task explore --cli codex-cli')" "$N_DEF"
assert_silent "(n5) --task explore は巡ではない"
run_hook "$(generic_agent_json 'explore the code' n5-gen)" "$N_DEF"
assert_silent "(n5) 名簿外・委譲でもない Agent は巡ではない"

# --- 1 回限りの通過口（FF_REVIEW_ROUND_ACK=1）---
run_hook "$(bash_json 'bash scripts/multi-review.sh --base main')" "$N_DEF FF_REVIEW_ROUND_ACK=1"
assert_n_deny "(n6) セッション環境の FF_REVIEW_ROUND_ACK=1 は通過口にならない（1 回限りにならないため）"
run_hook "$(ack_agent_json 'review the diff. do not set FF_REVIEW_ROUND_ACK=1 yourself')" "$N_DEF"
assert_n_deny "(n6) prompt の文中に現れるだけの FF_REVIEW_ROUND_ACK=1 は通過口にならない（行頭の単独行だけ）"
run_hook "$(bash_json 'FF_REVIEW_ROUND_ACK=1 bash scripts/multi-review.sh --base main')" "$N_DEF"
assert_n_ask "(n6) 起動コマンド先頭の FF_REVIEW_ROUND_ACK=1 は素通しせず、利用者への確認へ回す"
case "$REASON" in
  *'差分の規模: origin/main から 1 file changed'*'追加の 1 巡だけ'*'拒否・応答不能なら起動せず'*'再開条件'*) ok "(n6) 確認文が差分の規模と許可範囲・拒否時の動作を示す" ;;
  *) bad "(n6) 確認文に規模か許可範囲・拒否時の動作が欠けている: reason=[$REASON]" ;;
esac
git -C "$REPO" update-ref -d refs/remotes/origin/main
# 手で拒否された確認は hook にイベントが届かない。確認の時点で記録すると、次の無印の起動が
# 「記録済みの巡」として素通りするので、記録が増えていないことと、無印の起動が止まることを見る。
if [ "$(n_heads)" = "2" ]; then ok "(n6) 確認へ回した起動は巡を記録しない"; else bad "(n6) 確認の時点で巡を記録した: heads=[$(n_heads)]"; fi
run_hook "$(bash_json 'bash scripts/multi-review.sh --base main')" "$N_DEF"
assert_n_deny "(n6) 確認を拒否された後の無印の再起動（同じ HEAD）は通らない"
# 凍結（走行中ロック）の deny は確認より優先する
write_lock $$
run_hook "$(bash_json 'FF_REVIEW_ROUND_ACK=1 bash scripts/multi-review.sh --base main && git commit -m x')" "$N_DEF"
case "$REASON" in
  *'作業ツリー編集の抑止'*) assert_deny "(n6) 通過口を付けても、走行中の git 書き込みの deny は確認へ弱まらない" ;;
  *) bad "(n6) 凍結の deny が確認に置き換わった: decision=[$DECISION] out=[$OUT]" ;;
esac
clear_lock
n_commit "fix round 3"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_n_deny "(n6) 通過口は 1 回限り — 次の HEAD の無印の起動は再び deny"
run_hook "$(ack_agent_json "$(printf 'review the diff\nFF_REVIEW_ROUND_ACK=1\n')")" "$N_DEF"
assert_n_ask "(n6) Agent は prompt の行頭の単独行 FF_REVIEW_ROUND_ACK=1 で利用者への確認へ回す"
# 隔離しない起動は、確認へ回してもレーンを取る（許可された後の凍結を落とさない）。
N_LANES_BEFORE="$(lane_count)"
printf 'dirty\n' > "$REPO/n6-dirty.txt"
run_hook "$(ack_agent_json "$(printf 'FF_REVIEW_ROUND_ACK=1\nreview the diff\n')" | jq '.tool_input.isolation = "" | .tool_use_id = "n6-shared"')" "$N_DEF"
rm -f "$REPO/n6-dirty.txt"
assert_n_ask "(n6) 隔離しない Agent も確認へ回す"
if [ "$(lane_count)" = "$((N_LANES_BEFORE + 1))" ]; then ok "(n6) 確認へ回した Agent もレーンを取る"; else bad "(n6) 確認へ回した Agent のレーンが無い: ${N_LANES_BEFORE}→$(lane_count)"; fi
case "$REASON" in
  *'レビュー巡回の上限'*'dirty 検査'*) ok "(n6) dirty 検査の確認と 1 つにまとめ、両方の理由を出す" ;;
  *) bad "(n6) 上限か dirty のどちらかの理由が欠けた: reason=[$REASON]" ;;
esac
clear_lanes
# Windows の jq.exe（改行を \r\n で出す）でも、prompt の最後の行以外に置いた通過口が効く（Issue `#2017`）。
# 上の検査は通過口を最後の行に置くので、jq が CRLF でも `\r` が付かず、取りこぼしを検出できない。
n_commit "fix round 4"
crlf_rc=0
ff_crlf_jq_shim "$TEST_TMP/crlf-jq-bin" "$(command -v jq)" || crlf_rc=$?
if [ "$crlf_rc" -eq 2 ]; then
  echo "  ○ skip: perl が無いため CRLF の jq を再現できません（(n6) の CRLF 検査は未実行）"
elif [ "$crlf_rc" -ne 0 ]; then
  bad "(n6) CRLF の jq シムを作れませんでした（rc=${crlf_rc}）"
else
  crlf_json="$(ack_agent_json "$(printf 'FF_REVIEW_ROUND_ACK=1\nreview the diff\n')")"
  SAVED_PATH="$PATH"
  PATH="$TEST_TMP/crlf-jq-bin:$PATH"
  run_hook "$crlf_json" "$N_DEF"
  PATH="$SAVED_PATH"
  assert_n_ask "(n6) CRLF の jq でも、prompt の先頭行の FF_REVIEW_ROUND_ACK=1 が効いて確認へ回る"
fi

# --- 上限の値（既定 2 / 上書き / 0 で無効）---
n_reset
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "limit r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "limit r3"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "FF_REVIEW_ROUND_LIMIT=3"
assert_silent "(n7) FF_REVIEW_ROUND_LIMIT=3 なら 3 巡目は上限内"
n_commit "limit r4"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "FF_REVIEW_ROUND_LIMIT=3"
assert_n_deny "(n7) FF_REVIEW_ROUND_LIMIT=3 の 4 巡目は deny"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "FF_REVIEW_ROUND_LIMIT=0"
assert_silent "(n7) FF_REVIEW_ROUND_LIMIT=0 はゲートを無効化する"
n_reset
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "FF_REVIEW_ROUND_LIMIT=0"
if [ -z "$OUT" ] && [ ! -e "$N_ROUNDS_DIR" ]; then ok "(n7) 無効化中は数えず記録も作らない"; else bad "(n7) 無効化中に記録・出力がある: out=[$OUT]"; fi

# --- 記録が読めない: 通す + 警告、記録は書き換えない ---
n_reset
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
N_F="$(n_file)"
printf 'garbage line\n' >> "$N_F"
N_SUM_BEFORE="$(cksum < "$N_F")"
n_commit "unreadable r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
case "$MESSAGE" in
  *'巡回の記録を読めません'*)
    if [ -z "$DECISION" ] && [ "$(cksum < "$N_F")" = "$N_SUM_BEFORE" ]; then
      ok "(n8) 書式の壊れた記録は判定不能 = 通す + 警告し、記録を書き換えない"
    else
      bad "(n8) 壊れた記録の扱いが違う: decision=[$DECISION]"
    fi
    ;;
  *) bad "(n8) 壊れた記録で警告が出ない: out=[$OUT]" ;;
esac
if [ "$(id -u)" != "0" ]; then
  n_reset
  run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
  N_F="$(n_file)"
  chmod 000 "$N_F"
  n_commit "unreadable r3"
  run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
  chmod 600 "$N_F"
  case "$MESSAGE" in
    *'巡回の記録を読めません'*) [ -z "$DECISION" ] && ok "(n8) 読み取り権限の無い記録も判定不能 = 通す + 警告" || bad "(n8) 読めない記録で deny した: out=[$OUT]" ;;
    *) bad "(n8) 読めない記録で警告が出ない: out=[$OUT]" ;;
  esac
else
  ok "(n8) root 実行のため読み取り権限の検査は省略（書式違反の検査で同じ分岐を測っている）"
fi

# --- detached HEAD: PR を特定できないので通す + 警告 ---
n_reset
N_BRANCH="$(git -C "$REPO" symbolic-ref --short HEAD)"
git -C "$REPO" checkout -q --detach
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
git -C "$REPO" checkout -q "$N_BRANCH"
case "$MESSAGE" in
  *'detached HEAD'*) [ -z "$DECISION" ] && ok "(n9) detached HEAD は判定不能 = 通す + 警告" || bad "(n9) detached HEAD で deny した: out=[$OUT]" ;;
  *) bad "(n9) detached HEAD で警告が出ない: out=[$OUT]" ;;
esac

# --- 残件数の受け口: FF_JEV_MODE=off（既定）では畳み込み後の件数を読まない（バイト同一）---
n_reset
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "jev r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "jev r3"
N_F="$(n_file)"
N_RES="${N_F%.tsv}.residual"
printf 'raw=5\n' > "$N_RES"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF -u FF_JEV_MODE"
N_REASON_RAW="$REASON"
printf 'raw=5\nfolded=3\n' > "$N_RES"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF -u FF_JEV_MODE"
N_REASON_UNSET="$REASON"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF FF_JEV_MODE=off"
N_REASON_OFF="$REASON"
case "$N_REASON_RAW" in
  *'残件: 5 件'*) ok "(n10) 残件数（raw）を deny 文へ載せる" ;;
  *) bad "(n10) 残件数が deny 文に無い: reason=[$N_REASON_RAW]" ;;
esac
if [ -n "$N_REASON_RAW" ] && [ "$N_REASON_UNSET" = "$N_REASON_RAW" ] && [ "$N_REASON_OFF" = "$N_REASON_RAW" ]; then
  ok "(n10) FF_JEV_MODE 未設定 / off では畳み込み後の件数を読まず、deny 文がバイト同一"
else
  bad "(n10) off で畳み込みの有無が deny 文を変えた: raw=[$N_REASON_RAW] unset=[$N_REASON_UNSET] off=[$N_REASON_OFF]"
fi
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF FF_JEV_MODE=on"
case "$REASON" in
  *'残件: 3 件（重複 finding の畳み込み後）'*) ok "(n10) FF_JEV_MODE=on かつ畳み込み後の件数があればそれを使う" ;;
  *) bad "(n10) on で畳み込み後の件数を使わない: reason=[$REASON]" ;;
esac
printf 'raw=5\n' > "$N_RES"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF FF_JEV_MODE=on"
case "$REASON" in
  *'残件: 5 件'*) ok "(n10) FF_JEV_MODE=on でも畳み込み後の件数が無ければ生の件数を使う" ;;
  *) bad "(n10) on で畳み込み後が無いときに生の件数へ落ちない: reason=[$REASON]" ;;
esac

# --- 警告は他の判定（B の ask）と同じ出力へ畳む ---
n_reset
printf 'dirty\n' >> "$REPO/src/app.txt"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
git -C "$REPO" checkout -q -- src/app.txt
case "$MESSAGE" in
  *'巡回の記録がありません'*) [ "$DECISION" = "ask" ] && ok "(n11) 判定不能の警告は dirty の ask と同じ出力へ systemMessage として載る" || bad "(n11) ask が消えた: out=[$OUT]" ;;
  *) bad "(n11) ask の出口で巡回の警告が落ちた: out=[$OUT]" ;;
esac
if [ "$(n_heads)" = "1" ]; then
  ok "(n11) ask の出口は巡を仮記録する（利用者が許可して起動した回を数え損ねない）"
else
  bad "(n11) ask の出口で巡が仮記録されない（許可した起動が上限を迂回する）: heads=[$(n_heads)]"
fi
run_hook "$(n_agent pr-review-toolkit:code-reviewer | jq '.hook_event_name = "PermissionDenied"')" "$N_DEF"
if [ "$(n_heads)" = "0" ]; then
  ok "(n11) 起動が拒否された（PermissionDenied が同じ鍵で来た）回は仮記録を取り消す"
else
  bad "(n11) PermissionDenied で仮記録が取り消されない: heads=[$(n_heads)]"
fi

# --- 並列起動が同じ巡を重複して書いた記録（同時の追記）も 1 巡と数える ---
n_reset
n_commit "dup r1"
N_H1="$(git -C "$REPO" rev-parse HEAD)"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
N_F="$(n_file)"
printf '1\t%s\t0\n1\t%s\t0\n' "$N_H1" "$N_H1" >> "$N_F"
n_commit "dup r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_silent "(n2) 同じ HEAD の重複行は 1 巡と数える（行数で数えると 2 巡目が 3 巡目として deny される）"

# --- ライブラリを読めない: agent 経路は判定不能 = 通す + 警告 ---
n_reset
N_OUT="$(printf '%s' "$(n_agent pr-review-toolkit:code-reviewer)" | env -u FF_REVIEW_ROUND_LIMIT bash "$K_COPY2/hooks/guard-review-in-flight.sh" 2>/dev/null)"
case "$(printf '%s' "$N_OUT" | jq -r '.systemMessage // empty' 2>/dev/null)" in
  *'巡回カウンタ'*'読めない'*) ok "(n12) 巡回カウンタのライブラリが無いと、レビュー起動は判定不能として警告付きで通る" ;;
  *) bad "(n12) ライブラリ不在で無音 / 別の出力: out=[$N_OUT]" ;;
esac
N_OUT="$(printf '%s' "$(bash_json 'bash scripts/codex-review.sh --base develop')" | env -u FF_REVIEW_ROUND_LIMIT bash "$K_COPY2/hooks/guard-review-in-flight.sh" 2>/dev/null)"
case "$(printf '%s' "$N_OUT" | jq -r '.systemMessage // empty' 2>/dev/null)" in
  *'巡回カウンタ'*'読めない'*) ok "(n12) ライブラリが無いと、Bash のレビュー起動（codex-review.sh）も判定不能として警告付きで通る" ;;
  *) bad "(n12) ライブラリ不在の Bash 起動が無警告: out=[$N_OUT]" ;;
esac
N_OUT="$(printf '%s' "$(bash_json 'ls -la')" | env -u FF_REVIEW_ROUND_LIMIT bash "$K_COPY2/hooks/guard-review-in-flight.sh" 2>/dev/null)"
[ -z "$N_OUT" ] && ok "(n12) ライブラリが無くても、レビューの起動でない Bash は無音" || bad "(n12) 無関係な Bash に警告が出た: out=[$N_OUT]"
n_reset

# --- 統合ブランチ（develop / main / リモートの既定ブランチ）: PR の巡ではない = 判定不能 → 通す + 警告 ---
n_reset
git -C "$REPO" switch -q -C develop
N_INT_OK=1
for N_I in 1 2 3; do
  n_commit "develop r${N_I}"
  run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
  case "$MESSAGE" in
    *'統合ブランチ develop'*) [ -z "$DECISION" ] || N_INT_OK=0 ;;
    *) N_INT_OK=0 ;;
  esac
done
if [ "$N_INT_OK" -eq 1 ] && [ ! -e "$N_ROUNDS_DIR/develop.tsv" ]; then
  ok "(n13) develop 上の起動は 3 つの HEAD でも deny せず、警告して通し記録しない（PR をまたいで 1 本に数えない）"
else
  bad "(n13) develop 上の起動の扱いが違う: decision=[$DECISION] out=[$OUT]"
fi
git -C "$REPO" remote add origin "https://example.invalid/fixture.git" 2>/dev/null || true
git -C "$REPO" update-ref refs/remotes/origin/trunk HEAD
git -C "$REPO" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk
git -C "$REPO" switch -q -C trunk
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
case "$MESSAGE" in
  *'統合ブランチ trunk'*) [ -z "$DECISION" ] && ok "(n13) リモートの既定ブランチ（origin/HEAD → trunk）も統合ブランチとして数えない" || bad "(n13) 既定ブランチで deny: out=[$OUT]" ;;
  *) bad "(n13) リモートの既定ブランチを統合ブランチと見なさない: out=[$OUT]" ;;
esac
git -C "$REPO" switch -q feature/n-rounds

# --- 記録は出力先の外: レーン置き場の rm -rf と multi-agent.sh --fresh の退避を経ても 3 巡目を deny ---
# Earlier delegation fixtures are unrelated to this counter check. Prepare an owned
# namespace containing only known generated artifacts and an ended, empty lane dir.
rm -rf "$LOCK_DIR"
(
  . "$PLUGIN_ROOT/scripts/lib/multi-agent-boundary.sh"
  ff_review_output_prepare "$REPO" "$LOCK_DIR" true review >/dev/null
)
n_reset
n_commit "fresh r1"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "fresh r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
mkdir -p "$LANE_DIR"
printf 'marker\n' > "$LOCK_DIR/.fixed-diff"
printf 'fresh\n' > "$REPO/src/fresh.txt"
git -C "$REPO" add src/fresh.txt
git -C "$REPO" commit -q -m "fresh r3 (real diff for the orchestrator)"
N_STUB="$TEST_TMP/n-stub"
mkdir -p "$N_STUB"
printf '#!/bin/sh\nexit 1\n' > "$N_STUB/codex"
chmod +x "$N_STUB/codex"
(
  cd "$REPO" || exit 1
  env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u MULTI_AGENT_CONFIG \
    PATH="$N_STUB:$PATH" bash "$MULTI_AGENT" --task review --mode cross-model --cli codex-cli \
    --perspective code-review --base n-base --fresh --timeout 5
) >/dev/null 2>"$TEST_TMP/n-fresh.err" || true
N_FRESH_ARCHIVE=''
for N_FRESH_CANDIDATE in "$LOCK_DIR"/.prev-*; do
  [ -f "$N_FRESH_CANDIDATE/.fixed-diff" ] || continue
  grep -qxF marker "$N_FRESH_CANDIDATE/.fixed-diff" || continue
  N_FRESH_ARCHIVE="$N_FRESH_CANDIDATE"
done
if [ -n "$N_FRESH_ARCHIVE" ] && [ -d "$LANE_DIR" ] && grep -q -- '--fresh: archived' "$TEST_TMP/n-fresh.err"; then
  ok "(n14) multi-agent.sh --fresh が成果物を退避し、レーン制御directoryは保持した"
else
  bad "(n14) --fresh の退避が起きていない（統合検査の前提）: $(tail -n 3 "$TEST_TMP/n-fresh.err")"
fi
clear_lanes
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_n_deny "(n14) --fresh の退避とレーン置き場の rm -rf を経ても、3 巡目の起動を deny する（記録は git common dir 配下）"
clear_lock

# --- 文書に載っている起動形（制御の接頭辞・行継続・ラッパー・--task 無し）も 3 巡目で deny ---
N_DOC_PRE_PUSH="$(printf '%s\n' 'if ! FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" \' '  --output-dir "$FF_REVIEW_OUTPUT" \' '  --cli grok-cli \' '  --sequential; then' '  exit 1' 'fi')"
run_hook "$(bash_json "$N_DOC_PRE_PUSH")" "$N_DEF"
assert_n_deny "(n15) 配布文書の起動形（if ! + 環境代入 + 行継続）も deny"
run_hook "$(bash_json 'bash /x/scripts/multi-agent.sh --base develop')" "$N_DEF"
assert_n_deny "(n15) --task 無しの multi-agent.sh（既定の task は review）も deny"
run_hook "$(bash_json 'timeout 600 bash /x/scripts/multi-review.sh --base develop')" "$N_DEF"
assert_n_deny "(n15) timeout <秒> ラッパー越しの起動も deny"
run_hook "$(bash_json 'gtimeout -k 5 10m bash /x/scripts/multi-review.sh')" "$N_DEF"
assert_n_deny "(n15) gtimeout -k <秒> <期間> ラッパー越しの起動も deny"
run_hook "$(bash_json 'nice -n 10 bash /x/scripts/codex-review.sh --base develop')" "$N_DEF"
assert_n_deny "(n15) nice -n <数値> ラッパー越しの起動も deny"
run_hook "$(bash_json 'until bash /x/scripts/multi-review.sh; do sleep 1; done')" "$N_DEF"
assert_n_deny "(n15) until の条件部の起動も deny"
run_hook "$(bash_json 'if ! toolkit_root="$(bash "$(git rev-parse --show-toplevel)/scripts/codex-review.sh" --print-toolkit-root)"; then exit 2; fi')" "$N_DEF"
assert_silent "(n15) シムの解決（--print-toolkit-root）は巡ではない"
run_hook "$(bash_json 'bash scripts/codex-review.sh --print-toolkit-root=kv')" "$N_DEF"
assert_silent "(n15) コマンド位置のシムでも --print-toolkit-root（解決だけ）は巡ではない"
run_hook "$(bash_json 'bash /x/scripts/multi-agent.sh --task=implement --description x')" "$N_DEF"
assert_silent "(n15) --task=implement は巡ではない"

# --- multi-agent.sh の review 本体の巡回検査（plugin hook が発火しないホストでも効く全ホスト共通の経路。
# multi-review.sh 経由も直接起動も同じ本体を通る）---
n_ma() { # [env...] -- <script> <引数...>
  local envs=()
  while [ $# -gt 0 ] && [ "$1" != "--" ]; do envs+=("$1"); shift; done
  [ "${1:-}" = "--" ] && shift
  local script="$1"
  shift
  RC=0
  OUT="$(cd "$REPO" && env -u FF_REVIEW_ROUND_LIMIT -u FF_REVIEW_ROUND_ACK -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT \
    -u GROK_PLUGIN_ROOT -u MULTI_AGENT_CONFIG PATH="$N_STUB:$PATH" ${envs[@]+"${envs[@]}"} \
    bash "$PLUGIN_ROOT/scripts/$script" "$@" 2>"$TEST_TMP/n-ma.err")" || RC=$?
  N_MA_ERR="$(cat "$TEST_TMP/n-ma.err")"
}
N_MA_ARGS="--mode cross-model --cli codex-cli --perspective code-review --base n-base --timeout 5"
n_commit "script r4"
# shellcheck disable=SC2086 # N_MA_ARGS は語分割して渡す固定の引数列
n_ma -- multi-review.sh $N_MA_ARGS
case "$N_MA_ERR" in
  *'レビュー巡回の上限'*'3 巡目'*'根拠・推奨策・検証方法'*'質問せず進め'*'判断や承認が必要な点だけ'*'承認された 1 巡だけ'*'再開条件'*)
    if [ "$RC" -eq 4 ] && [ ! -e "$LOCK" ]; then ok "(n16) multi-review.sh 経由の 3 巡目を本体が exit 4 で止め、何も起動しない"; else bad "(n16) rc=$RC"; fi ;;
  *) if [ "$RC" -eq 4 ]; then bad "(n16) exit 4 だが原因診断・自律対応・承認の案内が不足: err=[$N_MA_ERR]"; else bad "(n16) 3 巡目の停止が exit 4 でない: rc=$RC err=[$N_MA_ERR]"; fi ;;
esac
# shellcheck disable=SC2086
n_ma -- multi-agent.sh --task review $N_MA_ARGS
case "$N_MA_ERR" in
  *'レビュー巡回の上限'*) [ "$RC" -eq 4 ] && ok "(n16) multi-agent.sh --task review の直接起動も 3 巡目を exit 4 で止める" || bad "(n16) 直接起動 rc=$RC" ;;
  *) bad "(n16) multi-agent.sh の直接起動が 3 巡目を止めない: rc=$RC err=[$N_MA_ERR]" ;;
esac
# archive-rounds:start
N_ARCHIVE_HEADS="$(n_heads)"
N_ARCHIVE_COUNT=0
for N_ARCHIVE_SCRIPT in multi-review.sh multi-agent.sh; do
  for N_ARCHIVE_FLAG in --archive-only --archive-only=feature/old; do
    run_hook "$(bash_json "bash /x/scripts/$N_ARCHIVE_SCRIPT --route full --base n-base $N_ARCHIVE_FLAG")" "$N_DEF"
    assert_silent "(n16 archive) $N_ARCHIVE_SCRIPT $N_ARCHIVE_FLAG is not a review launch in the hook"
    N_ARCHIVE_COUNT=$((N_ARCHIVE_COUNT + 1))
  done
  n_ma -- "$N_ARCHIVE_SCRIPT" --base n-base --archive-only --output-dir "$REPO/.archive-round-check"
  if [[ "$RC" == 0 && "$(n_heads)" == "$N_ARCHIVE_HEADS" ]]; then ok "(n16 archive) $N_ARCHIVE_SCRIPT archives with no round consumption at the review limit"; else bad "(n16 archive) $N_ARCHIVE_SCRIPT consumed or was stopped by the round limit rc=$RC"; fi
done
[[ "$N_ARCHIVE_COUNT" == 4 ]] && ok '(n16 archive) hook exclusion collection is complete' || bad '(n16 archive) hook exclusion collection is empty/incomplete'
run_hook "$(bash_json 'bash /x/scripts/multi-review.sh --base n-base')" "$N_DEF"
assert_n_deny '(n16 archive) ordinary review still counts and is denied at the third round'
rm -rf "$REPO/.archive-round-check"
# archive-rounds:end
n_ma -- multi-review.sh --dry-run --route fast --base n-base
case "$N_MA_ERR" in
  *'Dry run complete'*) [ "$RC" -eq 0 ] && ok "(n16) --dry-run は巡ではなく通す" || bad "(n16) dry-run rc=$RC" ;;
  *) bad "(n16) --dry-run が止まった: rc=$RC err=[$N_MA_ERR]" ;;
esac
N_HEADS_BEFORE="$(n_heads)"
# shellcheck disable=SC2086
n_ma FF_REVIEW_ROUND_ACK=1 -- multi-review.sh $N_MA_ARGS
case "$N_MA_ERR" in
  *'レビュー巡回の上限'*) bad "(n16) ACK 付きでも止まった: err=[$N_MA_ERR]" ;;
  *)
    if [ "$(n_heads)" = "$((N_HEADS_BEFORE + 1))" ]; then
      ok "(n16) プロセス環境の FF_REVIEW_ROUND_ACK=1 で 1 巡だけ通し、通した巡を記録する"
    else
      bad "(n16) ACK で通した巡が記録されない: heads ${N_HEADS_BEFORE}→$(n_heads)"
    fi
    ;;
esac
clear_lock
run_hook "$(bash_json 'bash scripts/multi-review.sh --base develop')" "$N_DEF"
assert_silent "(n16) 本体が記録した HEAD は hook からも同じ巡（二重に数えない）"
n_commit "script r5"
# shellcheck disable=SC2086
n_ma FF_REVIEW_ROUND_LIMIT=0 -- multi-review.sh $N_MA_ARGS
case "$N_MA_ERR" in
  *'レビュー巡回の上限'*) bad "(n16) FF_REVIEW_ROUND_LIMIT=0 でも止まった: rc=$RC" ;;
  *) [ "$RC" -ne 4 ] && ok "(n16) FF_REVIEW_ROUND_LIMIT=0 で本体側の検査も無効化する（pre-push のゲート等）" || bad "(n16) LIMIT=0 rc=4" ;;
esac
clear_lock

# --- linked worktree 間で記録を共有する（実装と仕上げで worktree が違っても数え直さない）---
n_reset
git -C "$REPO" switch -q feature/n-rounds
n_commit "wt r1"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "wt r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
git -C "$REPO" checkout -q --detach
N_WT2="$TEST_TMP/n-wt2"
git -C "$REPO" worktree add -q "$N_WT2" feature/n-rounds 2>/dev/null
git -C "$N_WT2" commit -q --allow-empty -m "wt r3 (from the second worktree)"
N_WT2_JSON="$(jq -n --arg d "$N_WT2" \
  '{tool_name: "Agent", tool_input: {subagent_type: "pr-review-toolkit:code-reviewer", description: "review", prompt: "review the diff", isolation: "worktree"},
    cwd: $d, hook_event_name: "PreToolUse"}')"
run_hook "$N_WT2_JSON" "$N_DEF"
assert_n_deny "(n17) 第 2 の linked worktree から次の HEAD で起動しても、共有された記録で 3 巡目を deny する"
git -C "$REPO" worktree remove --force "$N_WT2" 2>/dev/null
git -C "$REPO" switch -q feature/n-rounds
n_reset

# --- env の後ろの代入も剥がす（`env FOO=bar bash …/multi-review.sh`）---
n_commit "env r1"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "env r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "env r3"
run_hook "$(bash_json 'env FOO=bar bash /x/scripts/multi-review.sh --base develop')" "$N_DEF"
assert_n_deny "(n18) env のオプションと代入の後ろの起動も 3 巡目で deny"
run_hook "$(bash_json 'env -u X FF_REVIEW_ROUND_ACK=1 bash /x/scripts/multi-review.sh --base develop')" "$N_DEF"
assert_n_ask "(n18) env の後ろの FF_REVIEW_ROUND_ACK=1 も区間先頭の通過口として読む（確認へ回す）"
n_reset

# --- 現在の HEAD の祖先でない記録（rebase などで作り直す前の系列の巡）は数えない（Issue `#2094`）---
# rebase の代わりに `reset --hard HEAD~1` で履歴を作り直す（空コミットだけなので作業ツリーは動かない）。
# 作り直す前の HEAD A は、作り直した系列の HEAD B1 / B2 / B3 の祖先ではない。
git -C "$REPO" switch -q -c feature/n-lineage
n_commit "lineage a1"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
git -C "$REPO" reset -q --hard HEAD~1
n_commit "lineage b1 (rebuilt)"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_silent "(n19) 作り直した系列の 1 回目のレビューは、作り直す前の巡があっても上限内として通る"
n_commit "lineage b2 (fix 1)"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_silent "(n19) 作り直した系列の 2 回目（1 回目の fix の再レビュー）は 3 巡目として止めない"
if [ "$(n_heads)" = "3" ]; then
  ok "(n19) 祖先でない記録も記録ファイルからは消さない（数えないだけ）"
else
  bad "(n19) 記録の行数が想定と違う: heads=[$(n_heads)]"
fi
n_commit "lineage b3 (fix 2)"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_n_deny "(n19) 祖先関係にある HEAD の 3 回目は従来どおり deny（上限そのものは弱めない）"
case "$REASON" in
  *'3 巡目'*'数えていない記録: 1 件'*) ok "(n19) deny 文が祖先でないため数えなかった記録の件数を出す" ;;
  *) bad "(n19) deny 文に数えなかった記録の件数が無い: reason=[$REASON]" ;;
esac
n_reset
# 祖先判定に失敗した記録（オブジェクトが無い HEAD）は数える側（止める側）へ倒す
n_commit "lineage c1"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
N_F="$(n_file)"
printf '2\t%s\t0\n' "0123456789abcdef0123456789abcdef01234567" >> "$N_F"
n_commit "lineage c2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_n_deny "(n19) 祖先判定に失敗した記録（存在しない HEAD）は数える側へ倒し、3 巡目として deny する"
# 除外 0 件（RR_DROPPED=0）のときは件数行そのものを出さない。ガードを外すとこの否定が赤になる。
case "$REASON" in
  *'数えていない記録'*) bad "(n19) 除外 0 件なのに deny 文が件数行を出す: reason=[$REASON]" ;;
  *) ok "(n19) 除外 0 件の deny 文は件数行を出さない" ;;
esac
git -C "$REPO" switch -q feature/n-rounds
n_reset

# (n20) 巡回の後始末を張った後の異常終了（Issue `#2271`）: EXIT trap は巡を記録し、巡回の警告と判定不能の
# 告知を 1 本の systemMessage にまとめて exit 0 で通す。hook と tests/lib を写した木の中で、
# `ROUND_FINISH_ARMED=1` の直後へ `exit 3` を差し込む（錨が見つからない回は赤）。
N20_DIR="$TEST_TMP/n20-crash"
mkdir -p "$N20_DIR/hooks" "$N20_DIR/tests"
cp "$PLUGIN_ROOT/hooks/"*.sh "$N20_DIR/hooks/"
cp -R "$PLUGIN_ROOT/tests/lib" "$N20_DIR/tests/lib"
mkdir -p "$N20_DIR/scripts/lib"
cp "$PLUGIN_ROOT/scripts/lib/multi-agent-boundary.sh" "$N20_DIR/scripts/lib/"
awk '{ print } /^    ROUND_FINISH_ARMED=1$/ && !done { print "    exit 3 # injected-crash"; done = 1 }' \
  "$TARGET" > "$N20_DIR/hooks/guard-review-in-flight.sh"
if [ "$(grep -c 'injected-crash' "$N20_DIR/hooks/guard-review-in-flight.sh" 2>/dev/null || true)" != "1" ]; then
  bad "(n20) 異常終了を差し込む錨（ROUND_FINISH_ARMED=1）が hook に見つからない"
else
  N20_RC=0
  # shellcheck disable=SC2086 # N_DEF は空白区切りの env 引数
  N20_OUT="$(printf '%s' "$(n_agent pr-review-toolkit:code-reviewer)" | env $N_DEF bash "$N20_DIR/hooks/guard-review-in-flight.sh" 2>/dev/null)" || N20_RC=$?
  N20_MSG="$(printf '%s' "$N20_OUT" | jq -r '.systemMessage // empty' 2>/dev/null || true)"
  N20_JSONS="$(printf '%s' "$N20_OUT" | jq -s 'length' 2>/dev/null || echo x)"
  if [ "$N20_RC" -eq 0 ] && [ "$N20_JSONS" = "1" ]; then
    ok "(n20) 巡回の後始末を張った後の異常終了も exit 0・JSON 1 本で終わる"
  else
    bad "(n20) 異常終了の出力が JSON 1 本にならない: exit=$N20_RC jsons=[$N20_JSONS] out=[$N20_OUT]"
  fi
  case "$N20_MSG" in
    *'巡回の記録がありません'*'異常終了しました（rc=3）'*) ok "(n20) 巡回の警告と判定不能の告知を同じ systemMessage にまとめる" ;;
    *) bad "(n20) 巡回の警告か判定不能の告知が欠けている: out=[$N20_OUT]" ;;
  esac
  if [ "$(n_heads)" = "1" ]; then ok "(n20) 異常終了した回も巡を記録する（無音の出口と同じ）"; else bad "(n20) 異常終了した回の巡が記録されない: heads=[$(n_heads)]"; fi
fi
rm -rf "$N20_DIR"
n_reset

# (n21) 決定 A。祖先 HEAD の 3 巡目は、証跡の取り直しでも既出 Critical が残る起動でも
# 出荷スクリプトが rc=4 で止まる。規則の写しは持たず、multi-review.sh / multi-agent.sh の
# 終了コードを見る。exit 4 を外すと両方が赤になる。
mkdir -p "$N_STUB"
printf '#!/bin/sh\nexit 1\n' > "$N_STUB/codex"
chmod +x "$N_STUB/codex"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "n21 evidence r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "n21 evidence retake"
# shellcheck disable=SC2086
n_ma -- multi-review.sh $N_MA_ARGS
case "$N_MA_ERR" in
  *'レビュー巡回の上限'*)
    if [ "$RC" -eq 4 ] && [ ! -e "$LOCK" ]; then
      ok "(n21) fix 後の HEAD に束縛した証跡の取り直し（祖先の 3 巡目）は multi-review.sh が rc=4 で止める"
    else
      bad "(n21) 証跡取り直し rc=$RC"
    fi
    ;;
  *) bad "(n21) 証跡取り直しが巡回上限で止まらない: rc=$RC err=[$N_MA_ERR]" ;;
esac
n_reset
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "n21 critical r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "n21 critical remains"
mkdir -p "$REPO/.review-results"
printf '%s\n' 'previous critical remains' '- verdict: severity=critical failure_scenario=yes confidence=90 file=src/a.sh line=1' > "$REPO/.review-results/critical-remains.md"
# shellcheck disable=SC2086
n_ma -- multi-agent.sh --task review $N_MA_ARGS
case "$N_MA_ERR" in
  *'レビュー巡回の上限'*)
    if [ "$RC" -eq 4 ] && [ ! -e "$LOCK" ]; then
      ok "(n21) 直前の Critical が残る祖先の 3 巡目は multi-agent.sh が上限の rc=4 で先に止める"
    else
      bad "(n21) Critical 残存の起動 rc=$RC"
    fi
    ;;
  *) bad "(n21) Critical 残存の起動が巡回上限で止まらない: rc=$RC err=[$N_MA_ERR]" ;;
esac
rm -f "$REPO/.review-results/critical-remains.md"
n_reset

# (n22) Issue `#3081`: 3 巡目以降の --continue-review 免除と未収束・バイパス拒否。
# - 実効 Warning=0（収束済み）は無制限免除、実効 Warning>0 は 1 HEAD のみ .cont へ記録して免除
# - CRITICAL_BLOCK / 集計後 CRITICAL_NONBLOCK / 観点密輸 / --description 注入 /
#   --cli 等での --perspective 省略 / 単独 &・&& の片側欠落 / --fresh 併用 / 古い親の使い回しは deny
N22_OUT="$TEST_TMP/n22 evidence (dir)"
N22_PRE="$TEST_TMP/n22 precheck"
mkdir -p "$N22_OUT" "$N22_PRE"
n22_write_receipt() { # <out_dir> <persp> <crit> <warn> <extra_marker> [parent_json]
  local odir="$1" persp="$2" crit="$3" warn="$4" marker="$5" parent_json="${6:-}"
  local start_f="${odir}/.start.json" res_f="${odir}/results.tsv" rep_f="${odir}/integrated-report.md"
  printf 'codex-cli:%s\tcomplete\n' "$persp" > "$res_f"
  {
    printf '# Multi-CLI Review — Integrated Report\n\n'
    printf '## 型付き判定の集計\n\n'
    printf '| 観点 | Critical | Warning | Suggestion | Info | うち降格 | うち低信頼 |\n'
    printf '| --- | --- | --- | --- | --- | --- | --- |\n'
    printf '| %s | %s | %s | 0 | 0 | 0 | 0 |\n' "$persp" "$crit" "$warn"
    [ -n "$marker" ] && printf '\n%s\n' "$marker"
  } > "$rep_f"
  if [ -n "$parent_json" ]; then
    (cd "$REPO" && python3 -I "$PLUGIN_ROOT/scripts/review-evidence.py" begin \
      --file "$start_f" --output "$odir" --base "$N_BASE_BRANCH" --plan "codex-cli:${persp}" --main codex-cli --parent "$parent_json") >/dev/null
  else
    (cd "$REPO" && python3 -I "$PLUGIN_ROOT/scripts/review-evidence.py" begin \
      --file "$start_f" --output "$odir" --base "$N_BASE_BRANCH" --plan "codex-cli:${persp}" --main codex-cli) >/dev/null
  fi
  (cd "$REPO" && python3 -I "$PLUGIN_ROOT/scripts/review-evidence.py" finish \
    --file "$start_f" --output "$odir" --results "$res_f") >/dev/null
}

# Round 1 & Round 2 を消化し、Round 2 で先行証跡 (0C/0W) と通常証跡 (0C/1W) を発行
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "n22 r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n22_write_receipt "$N22_PRE" "security-analysis" 0 0 ""
n22_write_receipt "$N22_OUT" "code-review" 0 1 ""
N22_PRE_R2="$N22_PRE/r2.json"
N22_MAIN_R2="$N22_OUT/r2's (v1).json"
cp "$N22_PRE/review-evidence.json" "$N22_PRE_R2"
cp "$N22_OUT/review-evidence.json" "$N22_MAIN_R2"
N22_PRE_Q="$(printf "'%s'" "$(printf '%s' "$N22_PRE_R2" | sed "s/'/'\\\\''/g")")"
N22_MAIN_Q="$(printf "'%s'" "$(printf '%s' "$N22_MAIN_R2" | sed "s/'/'\\\\''/g")")"

# Fix 2 (H3): 空白・括弧・アポストロフィ入りパスでも hook を通り通常巡数（*.tsv）を増やさない
n_commit "n22 r3 converged"
mkdir -p "$DELEG_DIR"
echo '# n22' > "$DELEG_DIR/code-review.prompt.md"
n22_delegate() {
  run_hook "$(generic_agent_json "$DELEG_MARK" n22-delegate)" "$N_DEF"
}
n22_expect_lane() {
  n22_delegate
  if [ "$RC" -eq 0 ] && [ -z "$DECISION" ] && [ "$(lane_count)" = 1 ] && [ "$(n_heads)" = 2 ]; then
    ok "(n22) $1 の委譲だけが巡を増やさずレーンを取る"
  else
    bad "(n22) $1 の委譲が通らない: $OUT"
  fi
  clear_lanes
}
n22_delegate
assert_n_deny "(n22) 免除前の委譲は 3 巡目として deny"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_PRE_Q} --perspective security-analysis --base ${N_BASE_BRANCH}")" "$N_DEF"
if [ "$RC" -eq 0 ] && [ -z "$DECISION" ] && [ "$(n_heads)" = "2" ] && case "$MESSAGE" in *'収束済み証跡からの継続再レビュー'*) true ;; *) false ;; esac; then
  ok "(n22) 空白入りパスの先行証跡 (0C/0W) --continue-review は 3 巡目でも hook を通り免除メッセージを出す"
else
  bad "(n22) 先行証跡の --continue-review が期待どおりでない: rc=$RC dec=[$DECISION] heads=$(n_heads) msg=[$MESSAGE] out=[$OUT]"
fi
n22_expect_lane converged
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
assert_n_deny "(n22) 同じ HEAD でも委譲でない Agent は deny"
# 収束済みの記録が Warning のテストを通さないよう隔離する。
N22_KEY="$(n_file)"
N22_KEY="${N22_KEY%.tsv}"
rm -f "$N22_KEY.converged"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_MAIN_Q} --require-prior-review ${N22_PRE_Q} --perspective code-review --base ${N_BASE_BRANCH}")" "$N_DEF"
if [ "$RC" -eq 0 ] && [ -z "$DECISION" ] && [ "$(n_heads)" = "2" ] && case "$MESSAGE" in *'収束確認の継続再レビュー'*) true ;; *) false ;; esac; then
  ok "(n22) 空白・括弧・アポストロフィ入りパスの通常証跡 (0C/1W) --continue-review は 1 HEAD に限り hook を通り .cont へ記録される"
else
  bad "(n22) 通常証跡の --continue-review が期待どおりでない: rc=$RC dec=[$DECISION] heads=$(n_heads) msg=[$MESSAGE] out=[$OUT]"
fi
n22_expect_lane verify-warning
mv "$N22_KEY.cont" "$N22_KEY.saved"
ln -s "$N22_KEY.saved" "$N22_KEY.cont"
n22_delegate
assert_n_deny "(n22) 正しい記録を指す symlink でも委譲を deny"
rm "$N22_KEY.cont"
{ cat "$N22_KEY.saved"; echo broken; } > "$N22_KEY.cont"
n22_delegate
assert_n_deny "(n22) 同じ HEAD の後ろが破損した免除記録でも委譲を deny"
mv "$N22_KEY.saved" "$N22_KEY.cont"
# 両区間とも --continue-review の && 連結（同一 H3）は通り、片側欠落・単独 & 連結は deny
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_PRE_Q} --perspective security-analysis --base ${N_BASE_BRANCH} && bash scripts/multi-review.sh --continue-review ${N22_MAIN_Q} --perspective code-review --base ${N_BASE_BRANCH}")" "$N_DEF"
if [ "$RC" -eq 0 ] && [ -z "$DECISION" ] && [ "$(n_heads)" = "2" ] && case "$MESSAGE" in *'継続再レビュー'*) true ;; *) false ;; esac; then
  ok "(n22) 両区間とも有効な --continue-review の && 連結は hook を通る"
else
  bad "(n22) 両区間 --continue-review 連結が通らない: rc=$RC dec=[$DECISION] msg=[$MESSAGE]"
fi
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_PRE_Q} --perspective security-analysis --base ${N_BASE_BRANCH} && bash scripts/multi-review.sh --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) && 連結の片側に --continue-review が無い場合は免除せず deny"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_PRE_Q} --perspective security-analysis --base ${N_BASE_BRANCH} & bash scripts/multi-review.sh --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) 単独 & 連結で後ろに通常レビューがある場合は免除せず deny"

# --description 注入・--cli/--mode/--route での --perspective 省略・観点密輸・--fresh 併用・欠損ファイルは fail-closed で deny
run_hook "$(bash_json "bash scripts/multi-review.sh --base ${N_BASE_BRANCH} --description \"--continue-review ${N22_PRE_R2}\"")" "$N_DEF"
assert_n_deny "(n22) --description の値経由で --continue-review を注入しても免除せず deny"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_PRE_Q} --cli codex-cli --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) --cli 併用で --perspective を省略した --continue-review は免除せず deny"
case "$REASON" in
  *'継続証跡の免除不可:'*'requires explicit --perspective'*) ok "(n22) --cli + --perspective 省略の deny に免除不可理由が出る" ;;
  *) bad "(n22) --cli 省略の理由が欠けている: $REASON" ;;
esac
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_PRE_Q} --perspective code-review --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) 親証跡に無い観点を --perspective で指定した場合は免除せず deny"
case "$REASON" in
  *'継続証跡の免除不可:'*'not covered'*) ok "(n22) 観点不一致の deny に免除不可の理由が出る" ;;
  *) bad "(n22) 観点不一致の免除不可理由が欠けている: $REASON" ;;
esac
run_hook "$(bash_json "bash scripts/multi-review.sh --fresh --continue-review ${N22_MAIN_Q} --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) --fresh 併用の --continue-review は免除せず deny"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${TEST_TMP}/missing-receipt.json --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) 存在しない親証跡の --continue-review は免除せず deny"

# CRITICAL_BLOCK / CRITICAL_NONBLOCK / 古い親使い回し・Warning 残存継続（H4）は hook も multi-review.sh も止める
n22_write_receipt "$N22_OUT" "code-review" 1 0 "<!-- CRITICAL_BLOCK -->"
N22_CRIT_BLK="$N22_OUT/crit-blk.json"
cp "$N22_OUT/review-evidence.json" "$N22_CRIT_BLK"
n22_write_receipt "$N22_OUT" "code-review" 0 0 "<!-- CRITICAL_NONBLOCK -->"
N22_CRIT_NB="$N22_OUT/crit-nb.json"
cp "$N22_OUT/review-evidence.json" "$N22_CRIT_NB"
n22_write_receipt "$N22_OUT" "code-review" 0 1 "" "$N22_MAIN_R2"
N22_CHAIN_WARN="$N22_OUT/chain-warn.json"
cp "$N22_OUT/review-evidence.json" "$N22_CHAIN_WARN"
N22_BLK_Q="$(printf "'%s'" "$(printf '%s' "$N22_CRIT_BLK" | sed "s/'/'\\\\''/g")")"
N22_NB_Q="$(printf "'%s'" "$(printf '%s' "$N22_CRIT_NB" | sed "s/'/'\\\\''/g")")"
N22_CW_Q="$(printf "'%s'" "$(printf '%s' "$N22_CHAIN_WARN" | sed "s/'/'\\\\''/g")")"

n_commit "n22 r4 unconverged"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_BLK_Q} --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) CRITICAL_BLOCK を持つ親証跡からの --continue-review は deny"
case "$REASON" in
  *'継続証跡の免除不可:'*'blocking Critical'*) ok "(n22) CRITICAL_BLOCK 拒否に blocking Critical 理由が出る" ;;
  *) bad "(n22) CRITICAL_BLOCK 理由が欠けている: $REASON" ;;
esac
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_NB_Q} --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) CRITICAL_NONBLOCK を持つ親証跡からの --continue-review は deny"
case "$REASON" in
  *'継続証跡の免除不可:'*'non-blocking Critical'*) ok "(n22) CRITICAL_NONBLOCK 拒否に non-blocking Critical 理由が出る" ;;
  *) bad "(n22) CRITICAL_NONBLOCK 理由が欠けている: $REASON" ;;
esac
# H3 で .cont 枠を使用済みなので、H4 で古い R2 (0C/1W) を使い回しても・H3 継続 Warning=1 を使っても deny
n22_delegate
assert_n_deny "(n22) 祖先 HEAD の免除を委譲へ引き継がない"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_MAIN_Q} --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) .cont 枠使用後の H4 で古い R2 (0C/1W) 親証跡を使い回しても deny"
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_CW_Q} --base ${N_BASE_BRANCH}")" "$N_DEF"
assert_n_deny "(n22) Warning 残存の継続証跡からの H4 再継続は未収束ループとして deny"
case "$REASON" in
  *'継続証跡の免除不可:'*'未解消の Warning を残したままの再継続は 1 HEAD まで'*) ok "(n22) 未収束 Warning 再継続の deny に 1 HEAD 上限理由が出る" ;;
  *) bad "(n22) 未収束 Warning 再継続の理由が欠けている: $REASON" ;;
esac
# shellcheck disable=SC2086
n_ma -- multi-review.sh --continue-review "$N22_CHAIN_WARN" $N_MA_ARGS
if [ "$RC" -eq 4 ] && case "$N_MA_ERR" in *'レビュー巡回の上限'*'未解消の Warning を残したままの再継続は 1 HEAD まで'*) true ;; *) false ;; esac; then
  ok "(n22) 未収束 Warning 再継続は multi-review.sh 本体も rc=4 で止め理由を出す"
else
  bad "(n22) multi-review.sh 本体の未収束継続拒否が期待どおりでない: rc=$RC err=[$N_MA_ERR]"
fi
# 先行証跡（0C/0W 収束済み）は H4 でも hook を通る
run_hook "$(bash_json "bash scripts/multi-review.sh --continue-review ${N22_PRE_Q} --perspective security-analysis --base ${N_BASE_BRANCH}")" "$N_DEF"
if [ "$RC" -eq 0 ] && [ -z "$DECISION" ] && [ "$(n_heads)" = "2" ]; then
  ok "(n22) 収束済み (0C/0W) の先行証跡は .cont 枠使用後の H4 でも hook を通る"
else
  bad "(n22) 収束済み先行証跡が H4 で通らない: rc=$RC dec=[$DECISION] out=[$OUT]"
fi
rm -rf "$N22_OUT" "$N22_PRE"
n_reset

# (n23) 読むだけのコマンドと巡を始めない単独操作は、巡として記録せず、上限に達したブランチでも止めない。
# 引用符（単一・二重・$'…'）の中の `|` / `;` / `&&` と改行では区間を分けず、語頭の `#` から行末は
# コメントとして読む（行頭のコメント行を含む）。heredoc の終端は行全体の一致（`<<-` は行頭のタブを除く）で
# 見て、同じ行の `))` で閉じる算術の `<<` は heredoc として読まない（閉じ方が算術でない `$((cat <<EOF` …
# `) )` は heredoc として数える側へ倒す）。`--extract-subagent-response`（委譲レビューの応答の取り出し）と
# `bash -n`（構文検査）は起動から外す。引用符・コメントの中身は、最初の区切りより前（引数そのもの）を
# 除いて別に判定する（直前のバックスラッシュがちょうど 1 つの `\|` では分けない）。中身の素の名前（検索語の
# `multi-agent.sh`）は起動の形ではなく、中身だけにある起動の形は、旧実装（素朴な分割）も数える入力に
# 限って数える。読むだけの形には、算術に見えて heredoc の `$((cat <<EOF` … `) )`・行継続・`\` で終わる
# コメント行・字下げした `  EOF` を本文に含む heredoc の後の読み取り、複数行のコミットメッセージの中の
# 素の名前、検索語の `\|` の後ろのパスと、`$(…)` / バッククォート / `${…}` の値が閉じた後ろの単独操作
# （`--output-dir "$(mktemp -d)/output"` の後ろの `--task explore` など）、値の中の引用符の中の括弧の後の
# 読み取り（`"$(echo "(")" --dry-run`）、引用符の外の `$(…)` の中の `--dry-run`（展開の結果が語に分かれて
# 引数になる）、値の閉じ方を読み違えて最後まで閉じない形（`"$(echo ${x:-(})"` / `"$(echo $'it\'s')"`。
# 旧実装の読み方で判定し直し、後ろの `--dry-run` を読む）を含む。
# 本物の起動（multi-review.sh / 既定 task の multi-agent.sh）は従来どおり 3 巡目で止める（緩まないことの
# 対照）。対照には、分割の読み違いの後ろの起動（二重引用符の中のバッククォート、アポストロフィを含む
# コメント、括弧や `|` の直後の `#`、行継続、バッククォートの中の引用符、`$(…)` の中の `case`）と、
# 引用符の中の文字列が実行される起動（`bash -c` / `eval` / `ssh` / シェルへのパイプ・here-string・
# `<(…)`、書き出して実行する形）、引数の値の中のオプション名（`--description` の `"…"` / `$'…'` /
# `$(…)` / `${…}` / `<(…)` / バッククォート）、二重引用符の中の `$(…)` とバッククォートでの PATH 上の
# 素の名前の起動、行末の `\` で終わる起動（閉じない入力）、語頭でない `#` を含む環境代入の後の起動、
# `$(…)#x` とサブシェルの `)#` の直後の起動、`<(…)` の中の入れ子の `$(…)` や `}` の後と、二重引用符へ戻る値や `"$(…)"` の中の
# 引用符の中の `)` の後の `--dry-run`、引用符の中の `\\|`・二重引用符の中の `\\\|` / `\\\;`・
# エスケープした `&` の後の `&` の後ろの起動、ACK の付いた中身の行の後ろにある ACK の無い起動、`\` で
# 終わるコメント行の次の行の起動、値の中の区切りの後ろに閉じない値がある起動（入力全体を読み直す）、
# 読み直しで ACK の付いた区間がオプションで起動でなくなる形の後ろの ACK の無い起動、正しく閉じた値
# （`"$(mktemp -d)/o"` / `"${x:-a (b}"` / `<(echo {)` / `<(echo ')')` / 入れ子の引用符 / バッククォート）の
# 後ろの値の中のオプション名（`--description "a --dry-run"`。閉じ方を読み違えると旧実装の読み方へ戻って
# 数えなくなる）、中身の行が引用符で終わらない ACK の行の後ろの ACK の無い起動を含む。
echo "guard-review-in-flight: (n23) 読むだけのコマンド・単独操作を巡に数えない"
N23_BRANCH_BEFORE="$(git -C "$REPO" symbolic-ref --short HEAD)"
git -C "$REPO" switch -q -c feature/n23-reads
clear_lock
n_reset
N23_READS=(
  'grep -n "EXTRACT_MODE=\|EXTRACT_SUBAGENT_RESPONSE=\"\"" "$P/scripts/multi-agent.sh" | head'
  'grep -n "A\|B" "$P/scripts/multi-agent.sh"'
  'grep -n "A=\|B=" "$P/scripts/multi-agent.sh"'
  "grep -n 'x|Y=1' /x/scripts/multi-review.sh"
  "$(printf '%s\n' 'cat <<EOF > /tmp/n23.txt' 'a | b' 'EOF' 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  "$(printf '%s\n' "cat > /tmp/n23.md <<'EOF'" "it's done" 'EOF' "grep -n \"A=\\|B=\" /x/scripts/multi-agent.sh; echo 'ok'")"
  "$(printf '%s\n' 'cat <<-EOF > /tmp/n23.txt' $'\tit\'s' $'\tEOF' 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  'echo $((1 << 2)); grep -n "A=\|B=" /x/scripts/multi-agent.sh'
  'echo "$((1 << 2))"; grep -n "A=\|B=" /x/scripts/multi-agent.sh'
  '(( n = 1 << 2 )); grep -n "A=\|B=" /x/scripts/multi-agent.sh'
  'echo $(( (1 + 2) << 3 )); grep -n "A=\|B=" /x/scripts/multi-agent.sh'
  "$(printf '%s\n' "# don't panic" 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  'bash /x/scripts/multi-review.sh --dry-run --description "a b"'
  "$(printf '%s\n' 'bash -c "true"' 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  "$(printf '%s\n' '# eval is not used here' 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  'grep -n "multi-review.sh\|multi-agent.sh" /x/docs/a.md'
  'grep -n "A=\|B=" "$(pwd)/scripts/multi-agent.sh"'
  'grep -rn "bash scripts/multi-review.sh" /x/docs'
  'grep -n "a; bash /x/scripts/multi-review.sh" /x/notes.txt --dry-run'
  "$(printf '%s\n' 'x=$((cat <<EOF' "it's" 'EOF' ') )' 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  "$(printf '%s\n' 'grep -n "A=\|B=" \' '/x/scripts/multi-agent.sh')"
  "$(printf '%s\n' '# note \' 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  "$(printf '%s\n' 'cat > /tmp/n23.md <<EOF' '  EOF' "it's" 'EOF' 'grep -n "A=\|B=" /x/scripts/multi-agent.sh')"
  "$(printf '%s\n' 'git commit -m "fix: x' 'multi-agent.sh is fixed"')"
  'bash /x/scripts/multi-agent.sh --output-dir "$(mktemp -d)/output" --task explore'
  'bash /x/scripts/multi-review.sh --output-dir "$(mktemp -d)/output" --dry-run'
  'bash /x/scripts/multi-review.sh --base $(git merge-base HEAD develop) --print-reviewers'
  'bash /x/scripts/multi-review.sh --description "`cat /tmp/d.md`" --print-reviewers'
  'bash /x/scripts/multi-review.sh --description "${x:-"a b"}" --dry-run'
  'grep -rn "scripts/multi-review.sh\|scripts/multi-agent.sh" plugins/'
  'grep -n "A=\|B=" "`pwd`/scripts/multi-agent.sh"'
  'bash /x/scripts/multi-review.sh --base main --description "$(echo "(")" --dry-run'
  'bash /x/scripts/multi-review.sh --base "$(git merge-base HEAD "origin/develop")" --dry-run'
  'bash /x/scripts/multi-review.sh --base main --description <(echo {) --dry-run'
  'bash /x/scripts/multi-review.sh --base main --description "${x:-a (b}" --dry-run'
  'bash /x/scripts/multi-review.sh --base main --description <(echo '\'')'\'') --dry-run'
  'bash /x/scripts/multi-review.sh --base main --description <(echo "a\"b)" ) --dry-run'
  'bash /x/scripts/multi-review.sh --base main --description $(echo a --dry-run)'
  'bash /x/scripts/multi-review.sh --base main --description "$(echo ${x:-(})" --dry-run'
  "bash /x/scripts/multi-review.sh --base main --description \"\$(echo \$'it\\'s')\" --dry-run"
)
N23_EXTRACTS=(
  'bash "$P/scripts/multi-agent.sh" --extract-subagent-response --agent-id a1b2c3 --output-file /tmp/n23.md'
  'bash /x/scripts/multi-agent.sh --extract-subagent-response=/tmp/n23.jsonl --output-file /tmp/n23.md'
  'bash /x/scripts/multi-review.sh --extract-subagent-response --agent-id a1b2c3 --output-file /tmp/n23.md'
)
N23_SYNTAX=(
  'bash -n "$P/scripts/multi-agent.sh"'
  'bash -xn /x/scripts/multi-review.sh'
  'sh -n /x/scripts/codex-review.sh && echo ok'
)
N23_RUN=0
n23_not_round() { # <区分> <コマンド> — 無音で通し、記録の HEAD の数を変えない
  local first="${2%%$'\n'*}"
  run_hook "$(bash_json "$2")" "$N_DEF"
  N23_RUN=$((N23_RUN + 1))
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "$(n_heads)" = "$N23_HEADS" ]; then
    ok "(n23) ${N23_PHASE}: $1は巡ではない: ${first}"
  else
    bad "(n23) ${N23_PHASE}: $1を巡に数えた: heads ${N23_HEADS}→$(n_heads) decision=[$DECISION] out=[$OUT] cmd=[$2]"
  fi
}
n23_all_not_round() {
  local c
  for c in "${N23_READS[@]}"; do n23_not_round "読むだけのコマンド" "$c"; done
  for c in "${N23_EXTRACTS[@]}"; do n23_not_round "応答の取り出し" "$c"; done
  for c in "${N23_SYNTAX[@]}"; do n23_not_round "構文検査" "$c"; done
}
# 記録が無いブランチ: 起動なら「記録がありません」の警告と 1 巡目の記録が出る。出ないことで「記録されない」を測る
N23_PHASE="記録なし"
N23_HEADS=0
n23_all_not_round
if [ -z "$(n_file)" ]; then
  ok "(n23) 記録なし: 読むだけのコマンドと単独操作の後も巡の記録は作られない"
else
  bad "(n23) 記録なし: 巡の記録が作られた: $(n_file)"
fi
# 上限に達したブランチ（2 巡を記録し、3 つ目の HEAD にいる）
n_commit "n23 r1"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "n23 r2"
run_hook "$(n_agent pr-review-toolkit:code-reviewer)" "$N_DEF"
n_commit "n23 r3"
N23_PHASE="上限到達"
N23_HEADS=2
if [ "$(n_heads)" = "2" ]; then ok "(n23) 上限到達の前提（2 巡を記録済み）"; else bad "(n23) 上限到達の前提が崩れた: heads=[$(n_heads)]"; fi
n23_all_not_round
# 針の母集団の下限（配列が縮んで空振りしないこと）: 記録なし・上限到達の 2 回 × 44 件
[ "$N23_RUN" -eq 92 ] && ok "(n23) 読むだけ・単独操作の針を 92 件当てた" || bad "(n23) 針の件数が違う: ${N23_RUN}（期待 92）"
# 対照: 本物の起動は従来どおり 3 巡目で止める
N23_LAUNCHES=(
  'bash /x/scripts/multi-review.sh --base main'
  'bash /x/scripts/multi-agent.sh --base main'
  'bash -n /x/scripts/multi-agent.sh && bash /x/scripts/multi-agent.sh --base main'
  'bash --norc /x/scripts/multi-agent.sh --base main'
  'grep -n "A=\|B=" notes.txt; bash /x/scripts/multi-review.sh --base main'
  'echo "a|b" | bash /x/scripts/multi-agent.sh --base main'
  'if ! out=$(cd "$R" && bash /x/scripts/multi-review.sh --base main); then exit 1; fi'
  'out="$(cd "$R" && bash /x/scripts/multi-review.sh --base main)"'
  'echo "a | bash /x/scripts/multi-review.sh --base main'
  'echo "a; bash /x/scripts/multi-review.sh --base main'
  "$(printf '%s\n' 'git commit -m "l1' 'l2" && bash /x/scripts/multi-review.sh --base main')"
  "$(printf '%s\n' "cat > /tmp/n23.md <<'EOF'" "it's done" 'EOF' 'cd /x && bash /x/scripts/multi-review.sh --base main')"
  "$(printf '%s\n' "bash <<'EOF'" 'bash /x/scripts/multi-review.sh --base main' 'EOF')"
  'out="`cd /x && bash /x/scripts/multi-review.sh --base main`"'
  "$(printf '%s\n' "# don't skip" 'bash /x/scripts/multi-review.sh --base main' "# it's done")"
  'echo a#b ${#x} $#; bash /x/scripts/multi-review.sh --base main'
  "$(printf '%s\n' 'cat > /tmp/n23.md <<EOF' '  EOF' "don't" 'EOF' 'bash /x/scripts/multi-review.sh --base main' "# won't")"
  "$(printf '%s\n' 'x=$((cat <<EOF' "it's" 'EOF' ') )' 'bash /x/scripts/multi-review.sh --base main' "# it's ) )")"
  "$(printf '%s\n' '((cat <<EOF' "it's" 'EOF' ') )' 'bash /x/scripts/multi-review.sh --base main' "# it's ) )")"
  'echo a\ #b; bash /x/scripts/multi-review.sh --base main'
  'echo ${x/ #/}; bash /x/scripts/multi-review.sh --base main'
  'echo $(printf x)#tag; bash /x/scripts/multi-review.sh --base main'
  '[[ $x =~ ^(#|a) ]] && bash /x/scripts/multi-review.sh --base main'
  "$(printf '%s\n' 'echo a\' '#b; bash /x/scripts/multi-review.sh --base main')"
  "$(printf '%s\n' 'true # note;\' 'bash /x/scripts/multi-review.sh --base main')"
  "bash -c 'true && bash /x/scripts/multi-review.sh --base main; echo done'"
  'eval "cd /x && bash /x/scripts/multi-review.sh --base main"'
  "printf '%s\\n' 'cd /x && bash /x/scripts/multi-review.sh --base main' | bash"
  "bash <<<'cd /x && bash /x/scripts/multi-review.sh --base main'"
  'bash /x/scripts/multi-review.sh --base main --description "a; --dry-run text"'
  'bash /x/scripts/multi-review.sh --base main --description "x --extract-subagent-response y"'
  "x=\`echo don't\`; bash /x/scripts/multi-review.sh --base main; y=\`echo 'a\`"
  'x="$(case $y in a) echo "q"; bash /x/scripts/multi-review.sh --base main;; esac)"'
  "bash <(echo 'cd /x && bash /x/scripts/multi-review.sh --base main')"
  "echo 'cd /x && bash /x/scripts/multi-review.sh --base main' | sudo bash"
  "echo 'cd /x && bash /x/scripts/multi-review.sh --base main' | env bash"
  "$(printf '%s\n' "echo 'cd /x && bash /x/scripts/multi-review.sh --base main' |" '  bash')"
  "<<<'cd /x && bash /x/scripts/multi-review.sh --base main' bash"
  '"bash" -c "true && bash /x/scripts/multi-review.sh --base main"'
  "ssh host 'cd /x && bash /x/scripts/multi-review.sh --base main'"
  "printf '%s\\n' 'cd /x && bash /x/scripts/multi-review.sh --base main' > /tmp/r.sh && bash /tmp/r.sh"
  "bash -c 'cd /x/scripts && bash multi-review.sh --base main'"
  '[[ $x =~ a|#b ]] && bash /x/scripts/multi-review.sh --base main'
  "bash /x/scripts/multi-review.sh --base main --description \$'it\\'s; --dry-run'"
  'bash /x/scripts/multi-review.sh --base main --description "$(echo "; --dry-run")"'
  'bash /x/scripts/multi-review.sh --base main --description "${x:-"a; --dry-run"}"'
  'bash /x/scripts/multi-review.sh --base main --description <(echo "; --dry-run")'
  'bash /x/scripts/multi-review.sh --base main --description "`echo "; --dry-run"`"'
  'out="$(bash /x/scripts/multi-review.sh --base main)"'
  'out="`bash /x/scripts/multi-review.sh --base main`"'
  'x="$(cd /x/scripts && multi-review.sh --base main)"'
  'x="`cd /x/scripts && multi-review.sh --base main`"'
  'bash /x/scripts/multi-review.sh --base main \'
  'x=a#b bash /x/scripts/multi-review.sh --base main'
  'bash /x/scripts/multi-review.sh --base main --description <(echo "a" --dry-run)'
  'bash /x/scripts/multi-review.sh --base main --description "${x:-"a --dry-run"}"'
  'x=$(date)#b bash /x/scripts/multi-review.sh --base main'
  'bash /x/scripts/multi-review.sh --base main --description <(echo $(echo a) --dry-run)'
  'bash /x/scripts/multi-review.sh --base main --description "$(echo ")" --dry-run)"'
  'bash /x/scripts/multi-review.sh --base main --description <(echo } --dry-run)'
  'bash /x/scripts/multi-review.sh --base main --description "$(cat /tmp/d.md) --dry-run text"'
  "bash -c 'echo a\\\\|bash /x/scripts/multi-review.sh --base main'"
  "$(printf '%s\n' "bash -c 'true \\" "FF_REVIEW_ROUND_ACK=1 bash /x/scripts/multi-review.sh --base main; bash /x/scripts/multi-review.sh --base main'")"
  "$(printf '%s\n' '# note \' 'bash /x/scripts/multi-review.sh --base main')"
  'bash -c "echo a\\\|bash /x/scripts/multi-review.sh --base main"'
  'bash -c "cd /x\\\;bash /x/scripts/multi-review.sh --base main"'
  "bash -c 'sleep 0 \\&& bash /x/scripts/multi-review.sh --base main'"
  "$(printf '%s\n' "(cd /x/scripts)# don't" 'multi-review.sh --base main' "# won't")"
  "bash /x/scripts/multi-review.sh --base main --description \"a; \$(echo \$'it\\'s') --dry-run\""
  'FF_REVIEW_ROUND_ACK=1 bash /x/scripts/multi-review.sh --base main --description "$(echo ${x:-(})" --dry-run; bash /x/scripts/multi-review.sh --base main'
  'bash /x/scripts/multi-review.sh --base main --output-dir "$(mktemp -d)/o" --description "a --dry-run"'
  'bash /x/scripts/multi-review.sh --base main --output-dir "${x:-a (b}" --description "a --dry-run"'
  'bash /x/scripts/multi-review.sh --base main --output-dir <(echo {) --description "a --dry-run"'
  'bash /x/scripts/multi-review.sh --base main --output-dir <(echo '\'')'\'') --description "a --dry-run"'
  'bash /x/scripts/multi-review.sh --base "$(git merge-base HEAD "origin/develop")" --description "a --dry-run"'
  'bash /x/scripts/multi-review.sh --base main --output-dir <(echo "a\"b)" ) --description "a --dry-run"'
  'bash /x/scripts/multi-review.sh --base main --output-dir "`pwd`/o" --description "a --dry-run"'
  "$(printf '%s\n' "bash -c 'true \\" "FF_REVIEW_ROUND_ACK=1 bash /x/scripts/multi-review.sh --base main; bash /x/scripts/multi-review.sh --base main; true'")"
)
N23_DENY_RUN=0
for N23_C in "${N23_LAUNCHES[@]}"; do
  run_hook "$(bash_json "$N23_C")" "$N_DEF"
  N23_DENY_RUN=$((N23_DENY_RUN + 1))
  assert_n_deny "(n23) 対照: 本物の起動は 3 巡目で止める: ${N23_C%%$'\n'*}"
done
[ "$N23_DENY_RUN" -eq 78 ] && ok "(n23) 対照の起動を 78 件当てた" || bad "(n23) 対照の件数が違う: ${N23_DENY_RUN}（期待 78）"
if [ "$(n_heads)" = "2" ]; then ok "(n23) 止めた起動も読むだけのコマンドも巡を増やさない"; else bad "(n23) 巡の記録が増えた: heads=[$(n_heads)]"; fi
n_reset
git -C "$REPO" switch -q "$N23_BRANCH_BEFORE"
# suite-cases-end: review-rounds.sh
