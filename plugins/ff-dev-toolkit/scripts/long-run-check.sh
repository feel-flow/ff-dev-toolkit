#!/usr/bin/env bash
# ============================================================================
# long-run-check.sh — 長時間実行の実行票を読み、続けるか終えるか・マージしてよいかを判定する
# ============================================================================
#
# スキル long-run は、塊（1 本の PR にまとめる Issue の集まり）を順に進める。動かし続ける役は
# Claude Code の `/goal` が持ち、その判定役は会話に出た内容だけを見る。本スクリプトは実行票の本文から
# 「続ける / 終える / 判定できない」と理由・現在時刻を計算して stdout へ出し、判定の材料を会話に載せる。
# 実行票の本文はファイルで受け取る。通信しない。何も書き換えない。
#
# 使い方:
# --- usage:start ---
#   long-run-check.sh next  --ledger <本文のファイル> [--approved <承認の写し>]
#                           [--now YYYY-MM-DDTHH:MM:SSZ]
#   long-run-check.sh merge --ledger <本文のファイル> --chunk <番号> [--security yes|no|unknown]
#                           [--approved <承認の写し>] [--now YYYY-MM-DDTHH:MM:SSZ]
# --- usage:end ---
#
#   next    1 塊が終わるたびに呼び、次の塊へ進むかを決める
#   merge   塊の PR をマージする直前に呼び、マージしてよいかを決める。--security には、実装後の差分に
#           対する review-route.sh の REVIEW_SECURITY_SENSITIVE の値を渡す。渡さない回と、yes / no 以外の
#           値は unknown として扱う（マージしない側）
#   --now   現在時刻の差し替え（UTC）。省略時は実行時刻。読めない値は判定できないに倒す
#   --approved  始める前に利用者が答えた内容で作った実行票の本文の写し（手元のファイル）。実行票は、リポジトリの
#           ほかのメンバーも書き換えられる Issue なので、承認は写しと実行票の狭いほうを使う。上限が写しより大きい・
#           写しに無い塊や Issue がある回は判定できない。渡さない回は「PR まで」「承認なし」として扱い、マージしない
#
# 実行票の書式（本文のうち、次の 2 行に挟まれた 1 ブロックだけを読む）:
#   <!-- ff-long-run:begin -->
#   - 書式: 1
#   - 任せる範囲: PR まで | マージまで
#   - 抜き出し: 承認あり | 承認なし
#   - 開始時刻: YYYY-MM-DDTHH:MM:SSZ（UTC。始める前は `-`）
#   - 上限時間: <N>h
#   - 上限の塊: <N>
#   - 続けて失敗の上限: <N>
#   - 1 塊の制限時間: <N>h
#   - 塊 <番号>: <状態> | #<Issue> #<Issue>… | セキュリティ=<区分> | 予定=<N>h | 開始=<時刻 or -> [| メモ]
#   - 推奨案で決めた: <1 行>
#   - 朝の質問: <1 行>
#   - 差し戻し: <1 行>
#   <!-- ff-long-run:end -->
#   状態     = pending（未着手）/ running（進行中）/ merged（マージ済み）/ pr-ready（受け入れ条件・レビュー・検査が
#              そろった PR があり、朝にマージを決める）/ failed（そろわないまま朝へ回した。PR があるものも含む）
#   区分     = なし（始める前の見込みで当たらない）/ 承認なし（当たる見込みで、PR までと決めた）/
#              承認あり（当たる見込みで、マージまで任せると決めた）
#   行の種別は行頭の名前だけで決め、メモと最後の 3 種の行の中身は解釈しない。行末の CR は無視する
#   （ブラウザーで編集した Issue の本文は CRLF になり得る）。
#
# 出力（stdout。1 行 1 キー。実行票の自由文は写さない）:
#   LR_DECISION=continue|stop|undetermined   next の判定
#   LR_MERGE=allow|hold                      merge の判定（merge のときだけ。LR_DECISION は出さない）
#   LR_REASON=<日本語 1 行>
#   LR_NOW=<時刻 or unknown>
#   LR_SCOPE=PR まで|マージまで              「マージまで」は、その行が 1 行だけあり値が完全に一致し、承認の写しも
#                                            「マージまで」の回だけ
#   LR_EXTRACT=承認あり|承認なし             「承認あり」も同じ条件
#   LR_ELAPSED_MIN=<開始からの分>
#   LR_NEXT_CHUNK / LR_NEXT_ISSUES / LR_NEXT_STATE   続きの塊（進行中があればそれ、無ければ最初の未着手）
#   LR_CHUNK_DEADLINE=<続きの塊の期限（UTC）>
#   LR_OVERTIME=yes|no                       進行中の塊が 1 塊の制限時間を過ぎたか
#   LR_DONE=<終えた塊 = merged + pr-ready>  LR_FAILED=<failed>  LR_ATTEMPTED=<その合計>
#   LR_DECIDED / LR_QUESTIONS / LR_RETURNED  推奨案で決めたこと・朝の質問・差し戻しの行数
#   判定できない回は LR_DECISION（または LR_MERGE=hold）・LR_REASON・LR_NOW・LR_SCOPE=PR まで・
#   LR_EXTRACT=承認なし だけを出す。
#
# 終える条件（next）: 上限時間に達した / 手を付けた塊（終えた塊 + failed）が上限の塊に達した / failed が
#   続けて失敗の上限に達したことがある（後の塊が成功しても、続けるへは戻さない）/ 未着手も進行中も無い
# 判定できない条件: ファイルが無い・読めない / ブロックが無い・2 つ以上・閉じていない / 書式の版が違う /
#   塊が 0 件 / 番号が 1 からの連番でない / 未知の状態・区分 / running が 2 つ以上 / 読めない行が 1 行でもある /
#   必要な行が無い・重なっている / 時刻が読めない（暦に無い日付を含む）/ 時刻が未来 /
#   渡された承認の写しを読めない / 実行票が承認の写しより広がっている（上限・塊・Issue）
# マージする条件（merge。すべて満たした回だけ allow）: 実行票を読めた / その塊が running / 任せる範囲が
#   「マージまで」（承認の写しも同じ）/ 制限時間内 / 実装後の判定が no で区分が「なし」、または判定が yes か no で
#   区分が「承認あり」。区分も、承認の写しより広いときは写しの側を使う
#
# 終了コード:
#   0  続ける（LR_DECISION=continue）/ マージしてよい（LR_MERGE=allow）
#   1  終える（stop）/ マージしない（hold）
#   2  判定できない
#   3  plugin root ガードの停止
#   64 引数エラー
#   呼び出し側は、終了コードが 0 で、かつ LR_DECISION=continue（または LR_MERGE=allow）の行がある回だけ
#   先へ進む。1 と 2 は、起動の失敗や構文エラーの終了コードと重なるため、片方だけで判断しない。
#
# 依存: bash 3.2 以降、awk、date。時刻の差は awk の中で暦日から通算日へ換算して求める — `date -d` /
# `date -j` は実装ごとに引数が違い、実装で分岐すると環境分岐が増える。
# ff-dev-toolkit-script-root-guard:start
# plugin root 固定ガード（script 側）。同じ停止を skill 本文の契約節も述べているが、
# ホストが実行部だけを解決済み絶対 path として注入し契約節が本文から落ちた経路では、
# 散文のガードはちょうどそのとき手元に無い（防御が守ろうとしている失敗と、防御が
# 失われる条件が同じ）。実行部と同じファイルへ置くことで、契約を読んでいない consumer
# でも止まる。**候補は探しに行かない** — cache / marketplace / 旧インストール領域の
# 走査も version 名の並べ替えによる選び直しもしない。それが本ガードの防ごうとしている
# 失敗そのもので、探索を足すと防御が防御対象を踏む。渡された handoff を canonical 化
# して自分の実体位置と比べるだけにする。handoff が 1 つも無い直接起動（端末・テスト・
# CI の pin 実行）は止めない — 比較対象が無い状態を不一致とみなすと、正規の直接起動が
# 全部止まる。
#
# 到達性は呼び出し側とセットで成り立つ。host は plugin root を Bash tool の環境へ
# export せず、実行部テキストへ解決済みの値を差し込むだけなので、handoff を運ぶのが
# skill 本文の resolver だけだと「本文が落ちた」ちょうどそのときに handoff も消え、
# ガードは比較対象なしで素通しになる。そこで固定 root 経由の実行部は
# `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/<名>"`
# の形にして handoff を**同じ 1 行へ**載せる。実行するスクリプトの path だけを別領域へ
# 書き換える事故は、この 1 行の中の不一致として検出できる。
#
# 判定不能は素通しではなく停止に倒す（fail-closed）。更新中の部分的な消失では、
# 判定材料（別 plugin かどうかを言う manifest）そのものが壊れた領域の内側にある。
#
# 外部コマンドを使わない。PATH が壊れた環境はこのガードが最後の砦になる場面そのもので、
# dirname / grep / sed に依存すると「自分の位置を判定できないまま素通し」になる。
# その代わり builtin 側の環境依存を自分で閉じる: path の canonical 化はすべて
# `CDPATH= cd -P --` で行う。`cd` は CDPATH が効くと**別のdirectoryへ移動したうえで
# 移動先を stdout へ出す**ので、export された CDPATH に同名の subdirectory があると
# 相対起動（`bash scripts/<名>`）で自分の位置を取り違え、コマンド置換も 2 行になる。
# 「止めない」と明文で約束している端末・テスト・CI の直接起動が、正規の handoff 付き
# でも止まっていた。各 script の複製は byte 一致で、tests/plugin-root-contract が固定する。
ff_script_root_guard_manifest_field() { # <plugin.json> <キー> → 値をstdoutへ / 読めなければ非0
  # JSON を「文字列の外 / 中」に分けて走査し、**root object 直下（ネスト深さ 1）のキー**
  # だけを返す。行単位に最初の `"<キー>"` を拾う形だと、`author` のような入れ子 object が
  # top-level の `name` より前にある manifest で `author.name` を掴み、別 plugin と誤読して
  # 照合ごと飛ばす（= fail-open）。同じ判定を docs-template の resolver fence の awk も
  # 「`{` 直後の name marker」として要求しており、厳しさを揃える。fence と違って version も
  # 読むので「最初のキー」ではなく「深さ 1 のキー」に寄せる。
  local file="$1" key="$2" line="" rest="" seg="" tmp="" acc=""
  local depth=0 instr=0 expect=0 last="" bs=0
  # symlink・非通常ファイル・読めないものは「確認できない」に倒す（除外の根拠にしない）。
  [ -f "$file" ] && [ ! -L "$file" ] && [ -r "$file" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    rest="$line"
    while [ -n "$rest" ]; do
      if [ "$instr" -eq 1 ]; then
        case "$rest" in
          *'"'*) seg="${rest%%'"'*}"; rest="${rest#*'"'}" ;;
          *) acc="${acc}${rest}"; rest=""; continue ;;
        esac
        # 直前が奇数個の backslash なら、その `"` は escape されていて文字列は続く。
        tmp="$seg"; bs=0
        while [ "${tmp%\\}" != "$tmp" ]; do bs=$((bs + 1)); tmp="${tmp%\\}"; done
        acc="${acc}${seg}"
        if [ $((bs % 2)) -eq 1 ]; then acc="${acc}\""; continue; fi
        instr=0
        if [ "$expect" -eq 1 ]; then printf '%s' "$acc"; return 0; fi
        last="$acc"; acc=""
        continue
      fi
      case "$rest" in
        *'"'*) seg="${rest%%'"'*}"; rest="${rest#*'"'}"; instr=1; acc="" ;;
        *) seg="$rest"; rest="" ;;
      esac
      # 深さは文字列の外に出た構造文字だけで数える（値の中の括弧に釣られない）。
      tmp="$seg"
      while [ "${tmp#*'{'}" != "$tmp" ]; do depth=$((depth + 1)); tmp="${tmp#*'{'}"; done
      tmp="$seg"
      while [ "${tmp#*'['}" != "$tmp" ]; do depth=$((depth + 1)); tmp="${tmp#*'['}"; done
      tmp="$seg"
      while [ "${tmp#*'}'}" != "$tmp" ]; do depth=$((depth - 1)); tmp="${tmp#*'}'}"; done
      tmp="$seg"
      while [ "${tmp#*']'}" != "$tmp" ]; do depth=$((depth - 1)); tmp="${tmp#*']'}"; done
      case "$seg" in
        *:*) if [ "$depth" -eq 1 ] && [ -n "$last" ] && [ "$last" = "$key" ]; then expect=1; fi ;;
      esac
      # 値が object / array なら、次に閉じる文字列はその中身であって値ではない。
      case "$seg" in
        *'{'*|*'['*|*,*) expect=0 ;;
      esac
      last=""
    done
  done < "$file"
  return 1
}
ff_assert_script_plugin_root() {
  local self="${1:-}" dir="" root="" var="" value="" canonical="" used="" skipped="" other="" version="" quiet=0
  [ -n "$self" ] || { echo "❌ 起動したスクリプトの実体位置を取得できません" >&2; return 1; }
  case "$self" in */*) dir="${self%/*}" ;; *) dir="." ;; esac
  dir="$(CDPATH= cd -P -- "$dir" 2>/dev/null && pwd -P)" || dir=""
  [ -n "$dir" ] || { echo "❌ 起動したスクリプトのdirectoryを解決できません: ${self}" >&2; return 1; }
  root="$(CDPATH= cd -P -- "${dir}/.." 2>/dev/null && pwd -P)" || root=""
  [ -n "$root" ] || { echo "❌ 自分のplugin rootを解決できません: ${dir}" >&2; return 1; }
  self="${dir}/${self##*/}"
  # スクリプト自身がsymlinkなら止める。親directoryしかcanonical化しないと、期待root内の
  # symlinkから別checkoutの実体を実行でき、「実体位置とhandoffの照合」の前提が崩れる。
  if [ -L "$self" ]; then
    {
      echo "❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（起動したスクリプトがsymlinkです）"
      echo "   起動したスクリプト: ${self}"
      echo "   symlinkは期待rootの内側から別領域の実体を指せるため、実体位置の照合が成立しません。"
      echo "   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。"
      echo "   cacheや別checkoutを探さず、実体のパスで起動してください。"
    } >&2
    return 1
  fi
  for var in FF_DEV_TOOLKIT_ROOT CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT; do
    eval "value=\${${var}:-}"
    [ -n "$value" ] || continue
    canonical="$(CDPATH= cd -P -- "$value" 2>/dev/null && pwd -P)" || canonical=""
    # 正規形は plugin root だが、scripts/ を直接指す綴りも正規に受理されている
    # （templates/codex-review.sh の canonical_toolkit_root が両方を受ける）。同じ実体を
    # 指している限り一致として扱う。
    if [ -n "$canonical" ] && { [ "$canonical" = "$root" ] || [ "$canonical" = "$dir" ]; }; then
      [ -n "$used" ] || used="$var"
      continue
    fi
    # 実在する別 plugin の root は我々への handoff ではない（別 plugin 経由の正規呼び出し
    # まで殺さない）。ただし除外できるのは「manifestが通常ファイルとして読めて、名前が別だと
    # 確認できた」ときだけにする。消えているroot も、読めないmanifest も、誰のものか判定
    # できない点は同じ。
    other=""
    if [ -n "$canonical" ]; then
      other="$(ff_script_root_guard_manifest_field "${canonical}/.claude-plugin/plugin.json" name)" || other=""
    fi
    if [ -n "$other" ] && [ "$other" != "ff-dev-toolkit" ]; then
      skipped="${skipped:+${skipped} }${var}=別plugin(${other})"
      continue
    fi
    {
      echo "❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（plugin rootが固定値と一致しません）"
      echo "   起動したスクリプト: ${self}"
      echo "   このスクリプトのplugin root: ${root}"
      echo "   hostが渡したroot（${var}）: ${value}"
      if [ -z "$canonical" ]; then
        echo "   不一致の内容: 指しているdirectoryが実在しません（plugin rootが消えています）"
      elif [ -z "$other" ]; then
        echo "   不一致の内容: 指す先のplugin manifestを読めず、誰のrootか判定できません（判定不能は停止に倒します）"
      else
        echo "   不一致の内容: このスクリプトは別のインストール領域の実体です"
      fi
      echo "   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。"
      echo "   cacheや別checkoutを探さず、pluginを再導入してからskillを呼び直してください。"
    } >&2
    return 1
  done
  # provenance（実体 path と version の 1 行）は「想定外の場所から起動された」ことを
  # agent にもログを読む人にも見せて診断コストを下げる。照合を飛ばした handoff も理由付きで
  # 出す — 渡っていた事実を「なし・直接起動」と報告すると、診断価値を損ない事実とも食い違う。
  # 出力そのものが契約になっている script（成功時は無出力・stderr を混ぜない等）では情報行が
  # 契約違反になるので、その basename だけを**この block 内の allowlist**で抑止する。
  # 外から env で抑止できる形にすると allowlist が実効的な制約にならないので、環境変数では
  # 抑止できない。抑止できるのは provenance だけで、停止の判定と案内は抑止できない。
  case "${self##*/}" in
    check-merge-freshness.sh|check-plugin-versions.sh) quiet=1 ;;
  esac
  if [ "$quiet" -ne 1 ]; then
    version="$(ff_script_root_guard_manifest_field "${root}/.claude-plugin/plugin.json" version)" || version=""
    echo "ℹ️  ff-dev-toolkit ${version:-version不明} — 実行実体: ${self}（handoff: ${used:-なし・直接起動}${skipped:+ / 照合対象外: ${skipped}}）" >&2
  fi
  return 0
}
ff_assert_script_plugin_root "${BASH_SOURCE[0]}" || exit 3
# ff-dev-toolkit-script-root-guard:end

set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
使い方:
  long-run-check.sh next  --ledger <本文のファイル> [--approved <承認の写し>]
                          [--now YYYY-MM-DDTHH:MM:SSZ]
  long-run-check.sh merge --ledger <本文のファイル> --chunk <番号> [--security yes|no|unknown]
                          [--approved <承認の写し>] [--now YYYY-MM-DDTHH:MM:SSZ]
USAGE
}
die_usage() { printf '%s\n' "$1" >&2; usage; exit 64; }

MODE="${1:-}"
case "$MODE" in
  next|merge) shift ;;
  '') die_usage "next か merge を指定してください" ;;
  *) die_usage "未知のサブコマンド: ${MODE}" ;;
esac

LEDGER=""; NOW=""; NOW_GIVEN=0; CHUNK=""; SECURITY="unknown"; APPROVED=""; APPROVED_GIVEN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --ledger) [ $# -ge 2 ] || die_usage "--ledger に値がありません"; LEDGER="$2"; shift 2 ;;
    --now) [ $# -ge 2 ] || die_usage "--now に値がありません"; NOW="$2"; NOW_GIVEN=1; shift 2 ;;
    --approved) [ $# -ge 2 ] || die_usage "--approved に値がありません"; APPROVED="$2"; APPROVED_GIVEN=1; shift 2 ;;
    --chunk)
      [ "$MODE" = merge ] || die_usage "--chunk は merge でだけ使います"
      [ $# -ge 2 ] || die_usage "--chunk に値がありません"; CHUNK="$2"; shift 2 ;;
    --security)
      [ "$MODE" = merge ] || die_usage "--security は merge でだけ使います"
      [ $# -ge 2 ] || die_usage "--security に値がありません"; SECURITY="$2"; shift 2 ;;
    *) die_usage "未知の引数: $1" ;;
  esac
done
[ -n "$LEDGER" ] || die_usage "--ledger が必要です"
if [ "$MODE" = merge ]; then
  case "$CHUNK" in ''|0*|*[!0-9]*) die_usage "--chunk は 1 以上の整数で指定します" ;; esac
fi
case "$SECURITY" in yes|no) ;; *) SECURITY="unknown" ;; esac

if [ "$NOW_GIVEN" -eq 0 ]; then
  NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)" || NOW=""
fi

# 判定できない回の出力。任せる範囲は必ず「PR まで」にする。
undetermined() { # <理由> <現在時刻>
  if [ "$MODE" = merge ]; then printf 'LR_MERGE=hold\n'; else printf 'LR_DECISION=undetermined\n'; fi
  printf 'LR_REASON=判定できない: %s\nLR_NOW=%s\nLR_SCOPE=PR まで\nLR_EXTRACT=承認なし\n' "$1" "$2"
  exit 2
}

# 判定役の会話へ載せる値なので、時刻の形をしていない --now はそのまま写さない。
case "$NOW" in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z) ;;
  *) undetermined "現在時刻を読めない（YYYY-MM-DDTHH:MM:SSZ ではない）" "unknown" ;;
esac
[ -f "$LEDGER" ] || undetermined "実行票の本文のファイルが無い" "$NOW"
[ -r "$LEDGER" ] || undetermined "実行票の本文のファイルを読めない" "$NOW"

# 本文は標準入力で渡す（awk は `=` を含むファイル名を変数の代入と読む）。
read_ledger() { # <next | merge | approved> <承認の写しの中身（approved が出した 1 行。無ければ空）>
  LC_ALL=C awk -v mode="$1" -v approved="$2" -v now="$NOW" -v want="$CHUNK" -v security="$SECURITY" '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function fail(msg) { if (error == "") error = msg }

  # 暦日 → 1970-01-01 からの通算日
  function days(y, m, d,   era, yoe, doy) {
    if (m <= 2) y--
    era = int(y / 400); yoe = y - era * 400
    doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
    return era * 146097 + yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy - 719468
  }
  function month_days(y, m) {
    if (m == 2) return ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) ? 29 : 28
    return (m == 4 || m == 6 || m == 9 || m == 11) ? 30 : 31
  }
  # UTC の時刻 → 秒。読めなければ -1
  function epoch(s,   y, m, d, h, i, c) {
    if (s !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/) return -1
    y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
    h = substr(s, 12, 2) + 0; i = substr(s, 15, 2) + 0; c = substr(s, 18, 2) + 0
    if (y < 1970 || m < 1 || m > 12 || d < 1 || d > month_days(y, m) || h > 23 || i > 59 || c > 59) return -1
    return days(y, m, d) * 86400 + h * 3600 + i * 60 + c
  }
  function iso(e,   t, z, era, doe, yoe, y, doy, mp, d, m) {
    z = int(e / 86400); t = e - z * 86400; z += 719468
    era = int(z / 146097); doe = z - era * 146097
    yoe = int((doe - int(doe / 1460) + int(doe / 36524) - int(doe / 146096)) / 365)
    y = yoe + era * 400; doy = doe - (365 * yoe + int(yoe / 4) - int(yoe / 100))
    mp = int((5 * doy + 2) / 153); d = doy - int((153 * mp + 2) / 5) + 1
    m = mp < 10 ? mp + 3 : mp - 9
    if (m <= 2) y++
    return sprintf("%04d-%02d-%02dT%02d:%02d:%02dZ", y, m, d, int(t / 3600), int((t % 3600) / 60), t % 60)
  }

  # 1 行だけ許す行を覚える
  function single(name, value) {
    if (name in seen) { fail("「" name "」の行が 2 行以上ある"); return }
    seen[name] = 1; val[name] = value
  }
  function read_chunk(key, value,   n, f, no, start) {
    no = key; sub(/^塊 /, "", no)
    chunks++
    if (no != chunks "") { fail("塊の番号が 1 からの連番になっていない（" NR " 行目）"); return }
    n = split(value, f, /[ \t]*\|[ \t]*/)
    if (n < 5) { fail("塊 " chunks " の項目が足りない"); return }
    state[chunks] = f[1]
    if (f[1] !~ /^(pending|running|merged|pr-ready|failed)$/) fail("塊 " chunks " の状態を読めない")
    issues[chunks] = f[2]
    if (f[2] !~ /^#[1-9][0-9]*( #[1-9][0-9]*)*$/) fail("塊 " chunks " の Issue 番号を読めない")
    if (f[3] == "セキュリティ=なし") approval[chunks] = "none"
    else if (f[3] == "セキュリティ=承認なし") approval[chunks] = "denied"
    else if (f[3] == "セキュリティ=承認あり") approval[chunks] = "granted"
    else fail("塊 " chunks " のセキュリティの区分を読めない")
    if (f[4] !~ /^予定=[0-9]+(\.[0-9]+)?h$/) fail("塊 " chunks " の予定を読めない")
    start = trim(f[5])
    if (sub(/^開始=/, "", start) != 1) { fail("塊 " chunks " の開始時刻を読めない"); return }
    if (start == "-") {
      if (f[1] == "running") fail("進行中の塊 " chunks " に開始時刻が無い")
      return
    }
    started[chunks] = epoch(start)
    if (started[chunks] < 0) fail("塊 " chunks " の開始時刻を読めない")
    else if (started[chunks] > now_e) fail("塊 " chunks " の開始時刻が未来になっている")
  }

  BEGIN { now_e = epoch(now) }

  { sub(/\r$/, ""); sub(/[ \t]+$/, "") }
  $0 == "<!-- ff-long-run:begin -->" { begins++; if (inside) nested = 1; inside = 1; next }
  $0 == "<!-- ff-long-run:end -->" { ends++; if (!inside) stray = 1; inside = 0; next }
  !inside || $0 == "" { next }
  # 任せる範囲と抜き出しは、読み取れなくても判定を止めず、任せない側へ倒す
  index($0, "- 任せる範囲") == 1 { scopes++; if ($0 == "- 任せる範囲: マージまで") wide = 1; next }
  index($0, "- 抜き出し") == 1 { extracts++; if ($0 == "- 抜き出し: 承認あり") extractable = 1; next }
  {
    at = index($0, ": ")
    if (substr($0, 1, 2) != "- " || at < 4) { fail("ブロックの中に読めない行がある（" NR " 行目）"); next }
    key = substr($0, 3, at - 3); value = trim(substr($0, at + 2))
    if (key ~ /^塊 [0-9]+$/) read_chunk(key, value)
    else if (key == "推奨案で決めた") decided++
    else if (key == "朝の質問") questions++
    else if (key == "差し戻し") returned++
    else if (key == "書式" || key == "開始時刻" || key == "上限時間" || key == "上限の塊" || \
             key == "続けて失敗の上限" || key == "1 塊の制限時間") single(key, value)
    else fail("ブロックの中に読めない行がある（" NR " 行目）")
  }

  function finish_undetermined(msg) {
    print (mode == "merge" ? "LR_MERGE=hold" : "LR_DECISION=undetermined")
    print "LR_REASON=判定できない: " msg
    print "LR_NOW=" (now_e < 0 ? "unknown" : now)
    print "LR_SCOPE=PR まで"
    print "LR_EXTRACT=承認なし"
    exit 2
  }
  function hours(name) { return substr(val[name], 1, length(val[name]) - 1) + 0 }
  # セキュリティの区分の広さ。「承認なし」は「なし」より狭い（実装後に当たらなくてもマージしないと決めた塊）
  function breadth(a) { return a == "granted" ? 2 : (a == "none" ? 1 : 0) }

  # 実行票を、始める前の承認の写しと突き合わせる。承認は狭いほうを使い、進める量が増えていたら判定しない
  function narrow(   n, part, head, i, m, j, own, item) {
    if (approved == "") { wide = 0; extractable = 0; return }
    n = split(approved, part, ";"); split(part[1], head, " ")
    if (hours("上限時間") > head[3] + 0 || val["上限の塊"] + 0 > head[4] + 0 || \
        val["続けて失敗の上限"] + 0 > head[5] + 0 || hours("1 塊の制限時間") > head[6] + 0)
      finish_undetermined("上限が、始める前の承認より大きい")
    if (chunks > n - 1) finish_undetermined("始める前の承認に無い塊がある")
    for (i = 1; i <= chunks; i++) {
      split(part[i + 1], own, ":"); m = split(issues[i], item, " ")
      for (j = 1; j <= m; j++)
        if (index(" " own[1] " ", " " item[j] " ") == 0) finish_undetermined("塊 " i " に、始める前の承認に無い Issue がある")
      if (breadth(approval[i]) > breadth(own[2])) approval[i] = own[2]
    }
    if (head[1] != "1") wide = 0
    if (head[2] != "1") extractable = 0
  }

  END {
    if (now_e < 0) finish_undetermined("現在時刻が暦に無い")
    if (begins == 0) finish_undetermined("実行票のブロックが見つからない")
    if (begins > 1 || ends > 1 || nested) finish_undetermined("実行票のブロックが 2 つ以上ある")
    if (ends == 0 || inside || stray) finish_undetermined("実行票のブロックが閉じていない")
    # 版が違うと、ほかの行が読めないのは当然なので、版の違いを先に名指しする
    if (!("書式" in val)) finish_undetermined("書式の版が書かれていない")
    if (val["書式"] != "1") finish_undetermined("書式の版が 1 ではない")
    if (error != "") finish_undetermined(error)
    if (chunks == 0) finish_undetermined("塊が 0 件")
    if (val["上限時間"] !~ /^[1-9][0-9]?h$/) finish_undetermined("上限時間を読めない")
    if (val["上限の塊"] !~ /^[1-9][0-9]?$/) finish_undetermined("上限の塊を読めない")
    if (val["続けて失敗の上限"] !~ /^[1-9][0-9]?$/) finish_undetermined("続けて失敗の上限を読めない")
    if (val["1 塊の制限時間"] !~ /^[1-9][0-9]?h$/) finish_undetermined("1 塊の制限時間を読めない")
    if (mode == "approved") {
      line = (scopes == 1 && wide ? 1 : 0) " " (extracts == 1 && extractable ? 1 : 0) " " hours("上限時間") " " \
             val["上限の塊"] " " val["続けて失敗の上限"] " " hours("1 塊の制限時間")
      for (i = 1; i <= chunks; i++) line = line ";" issues[i] ":" approval[i]
      print line
      exit 0
    }
    asked = (scopes == 1 && wide)
    narrow()
    if (val["開始時刻"] == "-") finish_undetermined("開始時刻がまだ書かれていない")
    start_e = epoch(val["開始時刻"])
    if (start_e < 0) finish_undetermined("開始時刻を読めない")
    if (start_e > now_e) finish_undetermined("開始時刻が未来になっている")

    for (i = 1; i <= chunks; i++) {
      s = state[i]
      if (s == "running") { runs++; running = i }
      else if (s == "pending") { if (!pending) pending = i }
      else if (s == "failed") { failed++; streak++; if (streak > worst) worst = streak }
      else { done++; streak = 0 }
    }
    if (runs > 1) finish_undetermined("進行中の塊が 2 つ以上ある")

    chunk_limit = hours("1 塊の制限時間") * 3600
    elapsed = now_e - start_e
    attempted = done + failed
    overtime = running && now_e - started[running] >= chunk_limit
    scope = (scopes == 1 && wide) ? "マージまで" : "PR まで"
    extract = (extracts == 1 && extractable) ? "承認あり" : "承認なし"

    if (mode == "merge") {
      c = want + 0
      if (c > chunks) finish_undetermined("塊 " c " が実行票に無い")
      verdict = "hold"; code = 1
      if (state[c] != "running") why = "塊 " c " は進行中ではない"
      else if (scope != "マージまで" && asked) why = "実行票の「マージまで」を、始める前の承認の写しで確かめられないので、朝に決める"
      else if (scope != "マージまで") why = "任せる範囲が「PR まで」（読み取れない場合を含む）なので、朝に決める"
      else if (overtime) why = "塊 " c " が 1 塊の制限時間を過ぎたので、朝に決める"
      else if (approval[c] == "denied") why = "塊 " c " は始める前に「PR まで」と決めた、セキュリティに関わる塊"
      else if (security == "unknown") why = "塊 " c " がセキュリティに関わるかどうか、実装後の差分から判定できていない"
      else if (security == "yes" && approval[c] != "granted") why = "塊 " c " はセキュリティに関わるが、マージまでの承認が無い"
      else { verdict = "allow"; code = 0; why = "塊 " c " は任せる範囲の中なので、マージしてよい" }
      print "LR_MERGE=" verdict
    } else {
      code = 1; verdict = "stop"
      if (elapsed >= hours("上限時間") * 3600) why = "上限時間（" val["上限時間"] "）に達した"
      else if (attempted >= val["上限の塊"] + 0) why = "手を付けた塊が上限（" val["上限の塊"] " 塊）に達した"
      else if (worst >= val["続けて失敗の上限"] + 0) why = "続けて " worst " 塊が失敗した（上限 " val["続けて失敗の上限"] "）"
      else if (!running && !pending) why = "未着手の塊が無い"
      else {
        code = 0; verdict = "continue"
        if (overtime) why = "塊 " running " が 1 塊の制限時間（" val["1 塊の制限時間"] "）を過ぎた。朝へ回してから、もう一度調べる"
        else if (running) why = "進行中の塊 " running " を続ける"
        else why = "次は塊 " pending
      }
      if (code == 1 && running) why = why "。進行中の塊 " running " は朝へ回す"
      print "LR_DECISION=" verdict
    }
    print "LR_REASON=" why
    print "LR_NOW=" now
    print "LR_SCOPE=" scope
    print "LR_EXTRACT=" extract
    print "LR_ELAPSED_MIN=" int(elapsed / 60)
    cur = running ? running : pending
    print "LR_NEXT_CHUNK=" (cur ? cur : "none")
    print "LR_NEXT_ISSUES=" (cur ? issues[cur] : "none")
    print "LR_NEXT_STATE=" (cur ? state[cur] : "none")
    print "LR_CHUNK_DEADLINE=" (cur ? iso((running ? started[running] : now_e) + chunk_limit) : "none")
    print "LR_OVERTIME=" (overtime ? "yes" : "no")
    print "LR_DONE=" (done + 0)
    print "LR_FAILED=" (failed + 0)
    print "LR_ATTEMPTED=" (attempted + 0)
    print "LR_DECIDED=" (decided + 0)
    print "LR_QUESTIONS=" (questions + 0)
    print "LR_RETURNED=" (returned + 0)
    exit code
  }
'
}

# 承認の写しも同じ書式で厳しく読む。渡されたのに読めない回は、狭めて続けずに止める（写しの置き場の間違いに、
# 始める前の確認で気付けるようにする）。
APPROVAL=""
if [ "$APPROVED_GIVEN" -eq 1 ]; then
  if [ ! -f "$APPROVED" ] || [ ! -r "$APPROVED" ]; then undetermined "始める前の承認の写しを読めない" "$NOW"; fi
  APPROVAL="$(read_ledger approved "" <"$APPROVED")" || undetermined "始める前の承認の写しを読めない" "$NOW"
  case "$APPROVAL" in
    [01]" "[01]" "[1-9]*";#"*) ;;
    *) undetermined "始める前の承認の写しを読めない" "$NOW" ;;
  esac
fi

RC=0
OUT="$(read_ledger "$MODE" "$APPROVAL" <"$LEDGER")" || RC=$?

# awk が動かなかった回の終了コードは 1・2 と重なる。判定の行と終了コードの組が合った回だけ、その判定を返す。
case "${RC}:${OUT}" in
  "0:LR_DECISION=continue"*|"1:LR_DECISION=stop"*|"2:LR_DECISION=undetermined"*) [ "$MODE" = next ] || RC=99 ;;
  "0:LR_MERGE=allow"*|"1:LR_MERGE=hold"*|"2:LR_MERGE=hold"*) [ "$MODE" = merge ] || RC=99 ;;
  *) RC=99 ;;
esac
[ "$RC" -ne 99 ] || undetermined "実行票を読む処理が動かなかった" "$NOW"
printf '%s\n' "$OUT"
exit "$RC"
