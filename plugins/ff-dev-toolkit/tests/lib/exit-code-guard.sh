#!/usr/bin/env bash
#
# パイプ終端の終了コード誤読の静的検出（Issue #1156 / OBS-003 の 4 回目）。
#
# `cmd | head -20; echo "EXIT=$?"` は head の終了コードを読む。対象コマンドが非 0 で
# 終わっても EXIT=0 が観測されるため「赤いゲートが緑として観測される」。散文の警告は
# 手順に fence として書かれたコマンドにしか届かず、コマンドが 1 つ増えるたびに同じ穴が
# 開いた（OBS-003 Count 4）。違反の形そのものを静的に縛る。
#
# 公開関数:
#   exit_code_scan [file...]            shell スクリプトを論理行畳み込みで走査。
#                                       違反は「開始行:タグ:論理行」を stdout。
#                                       引数なしなら stdin。awk 非 0 は呼び出し側へ伝播。
#   exit_code_scan_bash_blocks [file...] Markdown の bash 系フェンス本文だけを走査。
#                                       引数なしなら stdin。
#   exit_code_check_tracked ROOT         git 管理下の対象ファイルを横断走査。
#                                       標準出力に機械可読サマリー、詳細は stderr。
#                                       終了コード: 0=違反なし / 1=違反あり or 検査不能
#
# タグ:
#   pipe-exit-read  出力整形フィルタで終わるパイプラインの直後で $? を読んでいる
#                   （同じ論理行 / 空行・コメント行を挟んだ次の実行行も含む）
#                   読む形は `echo "EXIT=$?"` / `rc=$?` のほか `if [ $? -ne 0 ]` /
#                   `[[ $? -ne 0 ]]` / `test $? -eq 0` / `exit $?` / `return $?` / `case $? in`
#   pipestatus      PIPESTATUS を参照している（zsh では空へ展開されて機能しない）
#   pipe-and-chain  `&&` の左辺が `tail` / `tee` で終わるパイプラインになっている
#                   （`check --strict 2>&1 | tail -4 && push`。`|&` の綴りも同じ）。`&&` の短絡に
#                   使われるのはパイプ終端の rc なので、左辺の検査が失敗しても後続へ進む
#                   （Issue `#2593`。導入先で `--strict` の失敗後に push まで進んだ実測）。
#                   同じ単位で先に `set -o pipefail`（`set -euo pipefail` 等。`shopt -so pipefail`
#                   も同じ）を宣言していれば止めない — パイプの rc は失敗した段のものになる。
#                   `set +o pipefail` で解除した後は再び止める。ゲート起動の行で
#                   gate-exit-swallowed が出る回は重ねて出さない。
#                   終端を tail / tee に限るのは、検査の出力の末尾を見せる・ログへ残す形が事故の形で、
#                   head / less / more / cat / wc で終わる左辺は読むだけの確認（`git status | head -2 &&`）が
#                   大半を占めるため（止めると確認のたびに deny の往復が生じる）。head は途中で読むのを
#                   やめるので、pipefail を足すと左辺が SIGPIPE（141）で落ちる点でも書き換え案に向かない。
#                   既知の限界: グループ実行（`{ cmd | tail; } && x`）とバッククォートの中は追わない
#                   対象外: `||`（`| head -1 || true` の握り潰しや、`| tee log || exit 1` で tee
#                   自身の書き込み失敗を見る用法が正しい形として多数ある）と、grep / jq の終端
#                   （終端そのものの成否を測る用法がある）
#   gate-exit-swallowed
#                   ゲート起動を含む論理行が、ゲートの成否を運ばない区間で終端している。
#                   `$?` の読み方とは**別の壊れ方**である — 読む側は正しくても、起動した
#                   プロセス全体の終了コードが最後の区間のもの（`echo` の 0）になるため、
#                   それを読む外側（background 実行の完了通知・CI ステップ・呼び出し元の
#                   `set -e`）が「赤いゲートを緑」と**断定**する。自動通知は断定として届く
#                   ぶん、ログを読み直す動機すら消える。
#                   例: `bash tests/run-all.sh > log 2>&1; echo "EXIT=$?"`
#                       → 通知は exit code 0。実際は failed=4 でも読み手に届かない
#                   握り潰すのは `;` / `||` / 単独の `&`（background 起動。`a & b` の rc は
#                   b のもの）/ パイプの 4 つ。**`&&` は対象外** — 短絡するのでゲートが赤なら
#                   右辺は実行されず、終了コードはゲートのものが残る（実測）。`{ … }` / `( … )`
#                   のグループ実行と、末尾区間が環境代入・ラッパで始まる形（`FOO=1 echo done`）
#                   も同じ判定に入る（Issue `#1683`）
#                   **`|| exit N`（N は 0 以外の数字の literal。256 の倍数を除く）で終える fail-fast の
#                   形も対象外** — `||` の右辺はゲートが失敗したときだけ走り、非 0 で終わるので赤は
#                   赤のまま外へ出る（ゲートの直後が `||` で右辺が素の `exit N` だけの平坦な行で、同じ単位の
#                   中でそれまでにブロック（サブシェル `( … )`・グループ・制御構文・関数定義・time / coproc /
#                   先頭の `!`）や trap（`trap 'exit 0' EXIT` は exit 1 を 0 へ書き換える）が出ていない
#                   行に限る。`exit 0` / 256 の倍数・パイプの手前の段のゲート・ゲートと `||` の間の別の区間・
#                   ラッパ越しの `exit`・末尾の `&` は従来どおり握り潰し。規則の本体は failfast_tail。
#                   Issue `#2813`）
#                   正しい形: `bash tests/run-all.sh > log 2>&1` で改行し、次の行で
#                       `rc=$?; echo "EXIT=$rc"; exit $rc`（診断を出したうえで伝播させる）
#   gate-exit-dropped
#                   ゲート起動の**後続の論理行**が、ゲートの rc を伝播させずに単位（stdin /
#                   ファイル / フェンス）を終えている。`gate-exit-swallowed` と同じ壊れ方
#                   （プロセス全体の終了コードが末尾行のものになる）だが、区切り子が `;` では
#                   なく改行なので論理行ごとの判定には載らなかった（Issue `#1748`。正しい形
#                   から `exit $rc` の 1 語を落としただけの形で、実測では `nohup … > log 2>&1`
#                   ⏎ `rc=$?` ⏎ `echo "EXIT=$rc"` を background 起動し、完了通知が rc=1 の
#                   ゲートを「exit code 0」と断定した）。
#                   持ち越しの追跡: ゲート起動行の rc は `$?`（単体起動 / `&&` 連結）か変数
#                   （`rc=$?` / `… || RC=$?` / `… && ok=1 || ok=0`）として次の行へ渡る。
#                     - `$?` のまま次の実行行が読まなければ（`tail log` / `echo done`）失われる
#                     - 変数は、echo / printf 以外の区間（`exit $rc` / `[ $rc -ne 0 ]` /
#                       `if … "$rc"` / `(( rc ))` / 他コマンドの引数）が参照すれば消費とみなす
#                     - 単位の終端に達しても伝播も消費もされていなければ赤（ゲート起動行を報告）
#                   検出しない形: 単体起動が単位の最終行（rc がそのまま残る）/ 末尾 `&` の
#                   background 起動（rc は `wait` が運ぶ）/ `if gate; then`（制御構文が消費）/
#                   ゲートがブロックの最終コマンド（次の行がブロック境界 = 先頭語が `fi` / `done` /
#                   `esac` / `else` / `elif` / `then` / `do` / `;;` / `}` / `)`。条件やリダイレクトが
#                   付いていても同じ。rc はブロックの rc として外へ出るので、その先は追わない）
#                   既知の限界: 引数なしの `exit` / `return` は伝播と見ない（`gate > log; exit` /
#                   同じ形を改行で分けたもの / `gate > log || exit` は赤になる）。ゲートが
#                   パイプ段・`&` の背後に在るときに「直前のコマンド」がゲートでなくなるためで、
#                   偽陽性 3 と引き換えに偽陰性 5 を閉じる選択（赤は `rc=$?; …; exit $rc` で解ける）。
#                   `set -e` の到達は静的に追わない（`gate` ⏎ `後片付け` は errexit
#                   下では正しい形だが赤にする。pipefail と同じ判断で、読み手が `set -e` を
#                   追う形へは寄せない — `rc=$?; …; exit $rc` へ書き換える）。
#                   対にならない引用符（heredoc の外の散文 `Don't` 等）は、次の同じ
#                   引用符までを 1 論理行として伏せる。結合は 20 物理行で打ち切り、超えたら
#                   開いた行だけを従来どおり解析して残りは個別に流すので、伏せられる範囲は
#                   最大 20 行に留まる。閉じないまま単位（ファイル・フェンス）が終わったときも
#                   同じ再投入を行うので、末尾の 19 行以下も個別に解析される（Issue `#1805`。
#                   heredoc 本文はそもそも読み飛ばすので対象外）
#                   背景実行（ff_exit_code_any_launch=1。hook の run_in_background）だけは名簿外の
#                   起動も主体にする（Issue `#2540`）。ただし代入・cd / pushd / popd / export / exit /
#                   return・set / shopt / unset / umask / trap と、表示だけの区間（echo / printf・ファイルへ
#                   書かない出力整形の語（tee を除く）・`git status`）は主体にしない。準備の行（heredoc で書く cat / tee、
#                   mkdir 等）の rc は、`$?` を読まない起動の無い行を挟んでも次の起動へ引き継がせる
#                   （Issue `#2672` / `#2813`。規則の本体は is_gate_launch / is_display_only / is_prep_launch /
#                   track_gate の状態 3）
#                   記録に残す起動（名簿・宣言のゲート、出力をファイルへ向けた起動など）の終了コードを直後に
#                   受け、書き換えずに末尾の `exit $rc` で返していると字面から言い切れる本文は、前後に知らない
#                   語があっても swallowed / dropped にしない（Issue `#3322`。規則の本体と既知の限界は bg_propagates）
#
# 「出力整形フィルタ」= head / tail / less / more / cat / tee / wc（`| sudo tee x` /
# `| command head -1` / `| LC_ALL=C wc -l` のように前置きが 1 段あっても同じ）。これらは測定対象の
# 成否を一切運ばないので、終端に置いたまま $? を読む形は必ず誤読になる。逆に grep / jq の
# ように「終端そのものの成否を測りたい」ことがある終端は対象にしない（誤検出になる）。
#
# 検出しない形（偽陽性を出さない）:
#   - `cmd >log 2>&1; rc=$?` / `cmd >"$OUT" 2>&1 && RC=0 || RC=$?`（パイプ無し）
#   - `if cmd | grep -q x; then`（$? を読んでいない）
#   - `if cmd | filter; then rc=0; else rc=$?; fi`（$? の直前の区間がパイプではない）
#   - `printf ... | bash "$0" >/dev/null 2>&1 || rc=$?`（パイプは入力供給で、終端が測定対象）
#   - `grep -q x < <(cmd | tail -1); echo "EXIT=$?"`（置換の内側のパイプは終端ではない）
#   - `true;# false | head -1; echo "EXIT=$?"`（`;` 直後の `#` 以降はコメント）
#   - `printf '%s' '${PIPESTATUS[@]}'`（単一引用符の中は散文と同じ）
#   - 行頭コメント・行末コメント・引用符の中（散文は対象外）
#
# pipefail 下の `cmd 2>&1 | tee "$LOG"; rc=$?` は動く形だが、この検出器は赤にする。
# pipefail の有無は静的には決まらず、読み手が `set -o pipefail` の到達を追う形へは寄せない。
# tee はファイルへ落として `$?` を直接読む形（`cmd >"$LOG" 2>&1; rc=$?`）へ書き換える。
# pipe-and-chain だけは同じ単位の `set -o pipefail` を追う（非対称は意図的）。`&&` の左辺は
# 「失敗したら止まる」ことを期待して書かれ、pipefail を前置すればその期待どおりに動く
# （Issue `#2593` の AC）。一方 `$?` を読む形は pipefail 下でも tee 等で終端の成否を混ぜるので、
# 従来どおりファイルへ落とす形へ寄せる。追うのは単位（ファイル・フェンス・stdin）の中の
# 宣言だけで、関数やサブシェルの中で宣言した pipefail がそこで終わることは追わない
# （宣言の後ろは単位の終わりまで止めない側へ倒れる。既知の限界）。
#
# 導入先の追加ゲート（任意、hook / 走査プロセスの環境へ export する）:
#   FF_EXIT_CODE_GUARD_GATES  改行区切りの literal command prefix（例: npm run ci:local）。
#     空行と前後の空白は無視し、語間の space / tab は同一視する。既存の環境代入・ラッパを
#     剥がした起動の先頭に、完全な語の列として一致する場合だけ追加ゲートとする。
#     後続引数・リダイレクトは許容するが ci:locality のような名前の前方一致はしない。
#     シェル引用・展開・正規表現・glob・eval は行わない。宣言する prefix は引用のない語の列とし、
#     実行側もその綴りを使う（引用した引数や変数で組み立てた起動は既知の字面解析の限界）。
#     未設定 / 空 / 空白行だけなら従来の run-all.sh のみ。区切りは colon ではない
#     （ci:local 自身に colon がある）。判定タグ・rc 伝播の規則は既定ゲートと共通。
#
# テストシーム（通常は未設定）:
#   FF_EXIT_CODE_GIT   git コマンド（既定: git）
#   FF_EXIT_CODE_AWK   awk コマンド（既定: awk）
#
# 本ファイルは source される前提（実行ビット不要）。
# 補足: 行頭が `# shellcheck …` の形をした散文コメントは shellcheck にディレクティブとして
# 解釈され、SC1072/SC1073 でそのファイルの静的検査が丸ごと止まる（Issue #530）。
# この注記の書き出しを変えないこと。

# awk 本体。mode=sh は全行、mode=md は bash 系フェンス本文だけを流す。
# 判定は「引用符・行末コメントを伏せた版（mask）」の上で行い、`$?` だけは二重引用符の
# 中でも残す（`echo "EXIT=$?"` を読み落とさないため）。引用符の**中身**は `_` で伏せ、
# 引用符**そのもの**は識別子文字ではない `.`（QF）で伏せる — `exit "$rc"` を mask(line, 1) で
# 見たとき `$rc.` となり、変数参照の語境界（`[^A-Za-z0-9_]`）が引用符の位置で切れる。
# 両方を `_` にすると `$rc_` が別名の変数に見えて、引用した参照が全部読み落ちる。PIPESTATUS の照合は「単一引用符と
# コメントだけを伏せ、二重引用符の中は残した版（mask(line, 1)）」に当てる — `st=("${PIPESTATUS[@]}")`
# は二重引用符の中にあり、`printf '%s' '${PIPESTATUS[@]}'` は単一引用符の中の散文だから。
_FF_EXIT_CODE_AWK_PROG='
# 二重引用符の中の `$( … )` は bash が引用状態を抜けて再解釈する区間なので、内側の `"` を
# 外側の閉じ引用符と誤認しないよう、対応する `)` まで不透明（`_`、keepdq なら生の文字）に
# 伏せる（`run_hook "$(payload <単一引用符の中の bash tests/run-all.sh> x "")"` の綴りを起動と
# 誤認して赤にした実測、Issue `#1748` の偽陽性潰し）。呼び出し後 MASK_OPEN に「閉じていない
# 引用符」（SQ / DQ / 空）が残る — feed が複数行の引用文字列を 1 論理行へ結合するのに使う。
function mask(s, keepdq,   i, n, c, out, q, prev, sub_depth, sub_q) {
  n = length(s); q = ""; out = ""; prev = " "; sub_depth = 0; sub_q = ""
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (sub_depth > 0) {
      if (sub_q != "") {
        if (c == sub_q) { sub_q = ""; out = out QF; continue }
        if (sub_q == DQ && c == "\\") { out = out "__"; i++; continue }
        out = out (keepdq == 1 ? c : "_"); continue
      }
      if (c == SQ || c == DQ) { sub_q = c; out = out QF; continue }
      if (c == "\\") { out = out "__"; i++; continue }
      if (c == "(") sub_depth++
      else if (c == ")") sub_depth--
      out = out (keepdq == 1 ? c : "_"); continue
    }
    if (q == "") {
      if (c == "#" && (prev == " " || prev == "\t" || prev == ";" || prev == "&" || prev == "|")) break
      if (c == "\\") { out = out "__"; i++; prev = "_"; continue }
      if (c == SQ || c == DQ) { q = c; out = out QF; prev = "_"; continue }
      out = out c; prev = c; continue
    }
    if (c == q) { q = ""; out = out QF; prev = "_"; continue }
    if (q == DQ && c == "\\") { out = out "__"; i++; prev = "_"; continue }
    if (q == DQ && c == "$" && substr(s, i + 1, 1) == "(") { sub_depth = 1; out = out "__"; i++; prev = "_"; continue }
    if (q == DQ && keepdq == 1) { out = out c; prev = "_"; continue }
    if (q == DQ && c == "$" && substr(s, i + 1, 1) == "?") { out = out "$?"; i++; prev = "?"; continue }
    out = out "_"; prev = "_"
  }
  MASK_OPEN = (sub_depth > 0) ? (sub_q != "" ? sub_q : DQ) : q
  return out
}
# コマンド置換・プロセス置換の内側を伏せる。`grep -q x < <(cmd | tail -1); echo "EXIT=$?"` の
# 内側のパイプは入力供給であって終端ではないため、トップレベルのパイプだけを終端判定に使う。
function strip_subst(s,   i, n, c, nx, out, depth) {
  n = length(s); out = ""; depth = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    nx = substr(s, i + 1, 1)
    if (depth == 0) {
      if ((c == "$" || c == "<" || c == ">") && nx == "(") { out = out "__"; i++; depth = 1; continue }
      out = out c; continue
    }
    if (c == "(") depth++
    else if (c == ")") depth--
    out = out "_"
  }
  return out
}
function pipe_last_word(s,   k, arr, t, w) {
  if (s !~ /[|]/) return ""
  k = split(s, arr, "[|]")
  t = arr[k]
  # `cmd |& tail` の `&` は stderr も渡すパイプの綴りで、最終段の一部ではない
  sub(/^[[:space:]]*&?[[:space:]]*/, "", t)
  w = t
  sub(/[[:space:]].*$/, "", w)
  # `| sudo tee x` / `| command head -1` / `| LC_ALL=C wc -l` は先頭語がフィルタではない。
  # 前置きは 1 段だけ剥がす（多段の前置きは実在しないので追わない）。
  if (w ~ /^(sudo|command|env)$/ || w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) {
    sub(/^[^[:space:]]+[[:space:]]+/, "", t)
    w = t
    sub(/[[:space:]].*$/, "", w)
  }
  sub(/^.*\//, "", w)
  return w
}
# 出力整形の語（下の「出力整形フィルタ」）。パイプ終端の判定（is_pipe）・診断終端の判定
# （is_silent_tail）・背景実行で終了コードの主体にしない表示の判定（is_display_only）が同じ語彙を使う。
function is_fmt_word(w) {
  return (w ~ /^(head|tail|less|more|cat|tee|wc)$/)
}
function is_pipe(s,   w) {
  w = pipe_last_word(s)
  return is_fmt_word(w)
}
# 区間の前置きを剥がす。グループ実行の括弧（`{` / `(` と対応する `}` / `)`）、環境変数代入、
# ラッパ（timeout / nohup / stdbuf / env / command / sudo / time）は background 起動の定番形で、
# ここを剥がさないと**実際に事故が起きる形だけ**が素通りする。`is_pipe` が同じファイル内で
# sudo / command / env を剥がしているのに、起動側だけ・終端側だけ剥がさない非対称は境界として
# 説明できない（Issue `#1683`）ので、起動判定（is_gate_launch）と終端判定（is_silent_tail）の
# 両方がこの 1 つを使う。
function strip_prefix(s,   w, guard) {
  sub(/^[[:space:]]+/, "", s)
  sub(/[[:space:]]+$/, "", s)
  guard = 0
  while (guard++ < 8) {
    # グループ実行の括弧は語として現れる（`{ cmd; }` / `( cmd )`）。先頭・末尾から剥がす
    if (s ~ /^[{}()]([[:space:]]|$)/) { sub(/^[{}()][[:space:]]*/, "", s); continue }
    # `(` `)` は語境界を要らない（`(cmd); echo` も有効な bash）。`{` `}` は語なので空白が要る
    if (s ~ /^\(/) { sub(/^\(/, "", s); continue }
    if (s ~ /\)$/) { sub(/[[:space:]]*\)$/, "", s); continue }
    if (s ~ /[[:space:]][{}()]$/) { sub(/[[:space:]]+[{}()]$/, "", s); continue }
    if (s ~ /^[{}()]$/) { s = ""; break }
    if (s ~ /^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]/) { sub(/^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+/, "", s); continue }
    w = s; sub(/[[:space:]].*$/, "", w); sub(/^.*\//, "", w)
    if (w == "timeout") {
      sub(/^[^[:space:]]+[[:space:]]+/, "", s)
      while (s ~ /^-[^[:space:]]*[[:space:]]/) sub(/^-[^[:space:]]*[[:space:]]+/, "", s)
      sub(/^[0-9][^[:space:]]*[[:space:]]+/, "", s)
      continue
    }
    if (w ~ /^(nohup|stdbuf|env|command|sudo|time)$/) {
      sub(/^[^[:space:]]+[[:space:]]+/, "", s)
      while (s ~ /^-[^[:space:]]*[[:space:]]/) sub(/^-[^[:space:]]*[[:space:]]+/, "", s)
      while (s ~ /^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]/) sub(/^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+/, "", s)
      continue
    }
    break
  }
  return s
}
# ゲート起動を含むか。対象は「赤なら止めるべき検証の入口」で、名前で拾う。ここを
# 「あらゆるコマンド」へ広げると、診断で終わる普通のスクリプトが全部赤になる。
function is_gate_launch(s,   w, raw) {
  raw = s
  s = strip_prefix(s)
  # 背景実行の 1 回だけ、名簿外の起動も終了コードの主体にする。静的走査はこの変数を
  # export しないので、診断で終わる普通のスクリプトは赤にならない。echo / printf は
  # 診断であって起動ではない。
  if (ENVIRON["ff_exit_code_any_launch"] == "1") {
    # 既に前のゲートの rc を変数へ捕獲して保持中（g_state == 2）で、この行が exit 以外でその変数を
    # 消費しないログ要約・表示区間（`grep ... | grep -v ... | tail -8` / `sed` / `ls` / `tail > file` 等）は
    # 新規ゲート起動に数えない。後続の独立した検査（`npm test` / `pnpm build` 等）は引き続き追跡し
    # （本文が終了コードを返していると言い切れるときは bg_propagates が先に外す）、
    # 末尾の `exit $rc` を落とせば元のゲート行が単位終端で gate-exit-dropped になる（Issue `#2907` / `#2839`）
    if (skip_other_launch && is_log_summary_seg(s)) return is_named_gate(s)
    w = s
    sub(/[[:space:]].*$/, "", w)
    # 代入だけの区間（`SP=<dir>` / `FF_DEV_TOOLKIT_ROOT="<path>"`。後ろにコマンドが続く
    # `NAME=v cmd` は strip_prefix が代入を剥がし済み）と、シェルの状態を変えるだけの組み込み
    # （cd / pushd / popd / export）は、ゲートの前置きであって終了コードの主体ではない。
    # `exit` / `return` も起動ではない（`cd <dir> || exit 2` の右辺を起動に数えると、その行が
    # 持ち越しを始めて次の行で dropped になる）。
    # ここを起動に数えると、1 行目が `SP=…` / `cd <dir>` / `cd <dir> || exit 2` で末尾が
    # `rc=$?; …; exit $rc` の正しい背景起動を、前置きの行を名指しした dropped / swallowed で
    # 止めていた（Issue `#2672`、観測台帳 OBS-460 / 468 / 475 / 484）。名簿のゲート判定
    # （下の is_named_gate）も代入を起動と見ないので、静的走査の判定と揃う。
    # basename を剥がす前に見る（剥がすと `SP=/mnt/c/x` の `=` が消える）。
    # ただしコマンド置換の代入（`result=$(npm test)` / `` x=`cmd` ``）の rc は置換したコマンドの
    # rc なので起動のまま数える。区間は置換の中身・二重引用符の中身を `_` へ伏せた版なので、
    # 生の論理行に `$(` かバッククォートがあり（line_subst。analyze が設定）、値に `_` が 3 つ以上
    # 続く（最短の `$(a)` が 4 つ、二重引用符の中のバッククォート置換も 3 つ以上になる）か、値に
    # 伏せられていないバッククォートがあるときを置換とみなす。値の前後に字が付く形
    # （`result=prefix$(npm test)`）や二重引用符の中のバッククォート（`result="`npm test`"`）も
    # 当たる。同じ行の置換と無関係な引用値（`X="abc"`）を起動に数える過大近似は止める側へ倒す。
    # 見るのは strip_prefix で剥がす前の区間（raw）全体 — 代入を並べた 1 文（`out=$(cmd) rc=$?`）は
    # strip_prefix が先頭の `out=…` を前置きとして剥がし、残る `rc=$?` の値には置換が無いが、
    # `$?` は置換したコマンドの rc になる（Issue `#2683`。残った値だけを見ると、検査の失敗を
    # `echo "EXIT=$rc"` で終える本文を素通しにしていた）。区間全体を見るので、置換を含む代入の後ろに
    # 置換と無関係な代入を並べた 1 文（`OUT="$(mktemp)" RC=0`）も起動に数える — 代入 1 つの
    # `OUT="$(mktemp)"` を起動に数えるのと同じ過大近似で、止める側へ倒す。
    if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) {
      if (index(raw, "`") || (line_subst && raw ~ /___/)) return 1
      return 0
    }
    if (w ~ /^(cd|pushd|popd|export|exit|return)$/) return 0
    # `set -euo pipefail` などシェルの状態を変えるだけの組み込みも、終了コードの主体ではない
    # （1 行目に置いた背景起動を、その行を名指した dropped で止めていた。Issue `#2813` の調査で実測）
    if (w ~ /^(set|shopt|unset|umask|trap)$/) return 0
    # ブロック境界の予約語（複数行 `if ... then ... fi` の `fi` 等）は単独の起動ではない（Issue `#2907`）
    if (w ~ /^(fi|done|esac|else|elif|then|do)$/) return 0
    sub(/^.*\//, "", w)
    if (w == "" || w == "echo" || w == "printf") return 0
    # 表示だけのコマンド（出力整形の語と `git status`）も echo / printf と同じく主体にしない（Issue `#2813`）
    if (is_display_only(s)) return 0
    return 1
  }
  return is_named_gate(s)
}
# `rc=$?` 保持中（g_state == 2）にログ要約・状態表示として許す区間か（パイプの全段が読み取り・要約コマンド）。
# `npm test` / `pnpm build` や `npm test | tail -8` のような後続の検証コマンドは 0 を返し、引き続き追跡する。
function is_log_summary_seg(s,   k, arr, i, seg, w) {
  k = split(s, arr, "[|]")
  if (k < 1) return 0
  for (i = 1; i <= k; i++) {
    seg = arr[i]
    sub(/^[[:space:]]*&?[[:space:]]*/, "", seg)
    seg = strip_prefix(seg)
    if (seg == "") return 0
    w = seg
    sub(/[[:space:]].*$/, "", w)
    sub(/^.*\//, "", w)
    if (w ~ /^(grep|egrep|fgrep|rg|sed|awk|cut|sort|uniq|tr|ls|stat|file|jq|head|tail|cat|wc|less|more|echo|printf)$/) continue
    if (is_display_only(seg)) continue
    return 0
  }
  return 1
}
# 背景実行で終了コードの主体にしない、表示だけの区間か（s は strip_prefix 済み）。出力整形の語
# （is_fmt_word。引数のファイルへ書く tee は除く）と、作業ツリーの状態を見せる `git status`（`-C <dir>` などの大域オプションを挟んでもよい）。
# これらの rc は検査の成否ではないので、落としても偽の緑にならない。ここを主体にすると、
# `pnpm build > log; rc=$?` ⏎ `tail -n 15 log` ⏎ `echo "EXIT=$rc"; exit $rc` の tail や、ゲートより
# 前の `git status --short <file>` を名指した dropped で、伝播している背景起動を止める（Issue `#2813`）。
# ファイルへ書く形（出力のリダイレクト `>` と heredoc `<<`。`cat a b > c` や `cat > <script> <<EOF`）は
# 表示ではなく、データやスクリプトを用意する起動として従来どおり数える（heredoc の cat / tee は
# is_prep_launch の準備の行）。判定は**主体を落とされる側**の性質で行う — ゲートの rc を持ち越して
# いる最中に表示の行が来れば、ゲートの rc は従来どおり dropped になる（track_gate の持ち越しは起動の
# 有無より先に判定する）。`git diff` のように成否を返す用法（`--exit-code` / `--quiet`）を持つものや、
# `git` 全体は含めない。
function is_display_only(s,   w, rest, t) {
  w = s
  sub(/[[:space:]].*$/, "", w)
  sub(/^.*\//, "", w)
  # 標準エラー出力の向け先（`2>/dev/null` / `2>&1`）と fd の複製（`>&2`）は、出力をファイルへ書く形ではない
  # （`tail -n 15 log 2>/dev/null` を表示のまま数える。2 巡目までのレビュー後の再点検で実測）
  t = s; gsub(/[0-9]*>&[0-9-]+/, "", t); gsub(/2>>?[^[:space:]]*/, "", t)
  if (index(t, ">") || index(t, "<<")) return 0
  # tee は引数のファイルへ書く（`tee /path/out < in` も書き込みに失敗しうる）ので表示にしない
  if (w == "tee") return 0
  if (is_fmt_word(w)) return 1
  if (w != "git") return 0
  rest = s
  sub(/^[^[:space:]]+/, "", rest)
  while (rest ~ /^[[:space:]]+-/) {
    if (rest ~ /^[[:space:]]+-[Cc][[:space:]]+[^[:space:]]+/) sub(/^[[:space:]]+-[Cc][[:space:]]+[^[:space:]]+/, "", rest)
    else sub(/^[[:space:]]+-[^[:space:]]*/, "", rest)
  }
  return (rest ~ /^[[:space:]]+status([[:space:]]|$)/)
}
# 名簿のゲート（既定の run-all.sh と導入先の宣言）の起動か。背景実行かどうかに関わらない判定
# （静的走査と前景の hook はこれだけを起動に数える）。
function is_named_gate(s,   w, rest, i, prefix, after) {
  s = strip_prefix(s)
  # 宣言は ENVIRON から読む。awk -v へ渡すと backslash が再解釈され、literal でなくなる。
  # prefix は文字列比較だけに使い、正規表現や shell として実行しない。
  rest = s
  gsub(/[ \t]+/, " ", rest)
  for (i = 1; i <= consumer_gate_n; i++) {
    prefix = consumer_gates[i]
    if (index(rest, prefix) == 1) {
      after = substr(rest, length(prefix) + 1, 1)
      if (after == "" || after ~ /[ <>]/ || (after == "&" && substr(rest, length(prefix) + 2, 1) == ">")) return 1
    }
  }
  if (s !~ /run-all\.sh/) return 0
  w = s
  sub(/[[:space:]].*$/, "", w)
  # 代入は起動ではない（`RUNNER=tests/run-all.sh; echo done` を赤にすると直しようがない）。
  if (w ~ /=/) return 0
  sub(/^.*\//, "", w)
  # basename の完全一致で見る。後方一致だと `prerun-all.sh` のような別スクリプトを本ゲートと
  # 誤認して、起動していない行まで止める。
  if (w == "run-all.sh") return 1
  if (w ~ /^(bash|sh|zsh|ksh|dash)$/) {
    rest = s
    sub(/^[^[:space:]]+[[:space:]]+/, "", rest)
    while (rest ~ /^-[^[:space:]]*[[:space:]]/) sub(/^-[^[:space:]]*[[:space:]]+/, "", rest)
    w = rest
    sub(/[[:space:]].*$/, "", w)
    sub(/^.*\//, "", w)
    return (w == "run-all.sh")
  }
  return 0
}
# `exit $?` / `return $?` の形か。ゲート直後なら伝播するが、診断を 1 つ挟むとその 0 を読む。
# **引数なしの `exit` / `return` は含めない。** 字面どおりには「直前のコマンドの rc を運ぶ」が、
# ここでの呼び出し側 3 箇所はいずれも「直前のコマンド = ゲート」を前提に早期 return する。
# ゲートがパイプの手前段・`&` の背後・`||` の左辺に在るとき「直前のコマンド」はゲートではなく
# パイプライン全体や background 起動なので、含めると 5 形（`gate | tail; exit` /
# `{ gate | tail; exit; }` / `nohup gate & exit` / `gate | tail || exit` / `gate | tail && exit`）が
# 無音で素通しする — 本ガードが塞ぐべき「偽の緑」そのもの。実測で 14 形を旧実装と突き合わせ、
# 偽陽性 3 と引き換えに偽陰性 5 が開くことを確認して元へ戻した（PR の設計疑義メモ）。
function is_status_exit(s, s1,   t) {
  t = (s1 != "") ? s1 : s
  sub(/^[[:space:]]+/, "", t)
  sub(/[[:space:]]+$/, "", t)
  return (t ~ /^(exit|return)[[:space:]]+\.?\$(\?|\{\?\})\.?$/)
}
# 位置 i の `&` が background 起動の区切り子か。リダイレクト由来の `&`（`2>&1` / `>&2` /
# `&>log` / `>&-` / `<&0`）は区切りではない: 直前の非空白が `>` / `<`、または直後が `>` /
# 数字 / `-` の形を除く（`&&` は呼び出し側で先に判定済み）。
function is_bg_amp(s, i,   j, p, nx) {
  j = i - 1
  while (j >= 1 && (substr(s, j, 1) == " " || substr(s, j, 1) == "\t")) j--
  p = (j >= 1) ? substr(s, j, 1) : ""
  nx = substr(s, i + 1, 1)
  if (p == ">" || p == "<") return 0
  # `|&` は stderr も渡すパイプ（`2>&1 |` と同じ）。background 起動の区切りではない
  if (p == "|") return 0
  if (nx == ">" || nx == "-" || nx ~ /[0-9]/) return 0
  return 1
}
# 論理行を区間へ割り、区切り子の種別と各区間の開始位置（1 始まり）を保つ。単一の `|` では割らない
# （パイプは区間の内側）。単独の `&`（background 起動）は区切り子（seps = "&"）。
function split_segments(s, segs, seps, spos,   i, c, seg, n, st) {
  n = 0; seg = ""; st = 1
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == ";") { segs[++n] = seg; seps[n] = ";"; spos[n] = st; seg = ""; st = i + 1 }
    else if (c == "&" && substr(s, i + 1, 1) == "&") { segs[++n] = seg; seps[n] = "&&"; spos[n] = st; seg = ""; st = i + 2; i++ }
    else if (c == "|" && substr(s, i + 1, 1) == "|") { segs[++n] = seg; seps[n] = "||"; spos[n] = st; seg = ""; st = i + 2; i++ }
    else if (c == "&" && is_bg_amp(s, i)) { segs[++n] = seg; seps[n] = "&"; spos[n] = st; seg = ""; st = i + 1 }
    else seg = seg c
  }
  segs[++n] = seg; seps[n] = ""; spos[n] = st
  return n
}
# 区間のどこか（パイプの段を含む）にゲート起動があるか。入力供給パイプ
# （`printf x | bash tests/run-all.sh`）は先頭語がゲートでないので、段ごとに見ないと落ちる。
function seg_has_gate(s,   k, arr, i) {
  if (is_gate_launch(s)) return 1
  if (s !~ /[|]/) return 0
  k = split(s, arr, "[|]")
  for (i = 1; i <= k; i++) if (is_gate_launch(arr[i])) return 1
  return 0
}
# 背景実行で起動に数える区間のうち、ファイルやデータを用意する準備の区間か。mkdir / chmod /
# touch / cp / mv / ln / rm、heredoc でスクリプトを書く cat / tee、および `2>&1` を伴わない
# ファイル出力リダイレクト（`> file`）付きの非名簿 heredoc（`python3 - <<EOF > /tmp/prompt.txt` 等）を
# 準備とみなす。出力ファイルを持たない heredoc（`bash -s <<EOF` / `npm test <<EOF`）やログ採取の
# `2>&1` 付き heredoc は検査として扱い、準備にしない（Issue `#2907` / `#2837` 2026-11-28 実測）。
function has_stdout_file_redir(s,   t) {
  if (s ~ /2>&1/) return 0
  t = s; gsub(/[0-9]*>&[0-9-]+/, "", t); gsub(/2>>?[^[:space:]]*/, "", t)
  return (index(t, ">") > 0)
}
function is_prep_launch(s,   w, t) {
  s = strip_prefix(s)
  w = s
  sub(/[[:space:]].*$/, "", w)
  sub(/^.*\//, "", w)
  if (w ~ /^(mkdir|chmod|touch|cp|mv|ln|rm)$/) return 1
  t = s; gsub(/<<</, "", t)
  if (w ~ /^(cat|tee)$/ && index(t, "<<")) return 1
  if (index(t, "<<") && !is_named_gate(s) && has_stdout_file_redir(s)) return 1
  return 0
}
# 論理行・区間 s（伏せた版）に永続ブロック（サブシェル・グループ・ループ・case・関数定義・time・
# coproc・trap）や区間の先頭の `!`（終了コードを反転する）があれば 1 を返す。`${var}` の展開は除く。
# `if` / `then` / `else` / `elif` / `fi` はトップレベルの開閉を if_depth で追うためここには含めない
# （閉じた `if ... fi` ガードの後ろの平坦な `[ ... ] || exit 2` を誤拒否しない。Issue `#2907`）。
function has_blk_mark(s,   k, arr, i, t) {
  gsub(/[$][{][^}]*[}]/, "_", s)
  if (s ~ /[(){}]/) return 1
  k = split(s, arr, /[[:space:];&|]+/)
  # coproc は文字クラスで綴る — env-branch-contract は行をまたぐ引用符の 2 行目以降を引用符の外と読み（既知の
  # 限界）、この awk 本体の語を能力層の外の環境分岐と数える。照合する語は coproc のまま変わらない
  for (i = 1; i <= k; i++) if (arr[i] ~ /^(for|while|until|select|do|done|case|esac|function|time|copro[c]|trap)$/) return 1
  k = split(s, arr, /[;&|]+/)
  for (i = 1; i <= k; i++) { t = arr[i]; sub(/^[[:space:]]+/, "", t); if (t ~ /^!([[:space:]]|$)/) return 1 }
  return 0
}
# 区間 s の先頭語（パイプの各段を含む）に if 系予約語があるか。
function has_if_word(s,   k, arr, i, t, w) {
  k = split(s, arr, /[|]/)
  for (i = 1; i <= k; i++) {
    t = arr[i]; sub(/^[[:space:]]*&?[[:space:]]*/, "", t)
    w = t; sub(/[[:space:]].*$/, "", w)
    if (w ~ /^(if|then|else|elif|fi)$/) return 1
  }
  return 0
}
# 論理行 m（split_segments 済みの segs[1..n0]）にあるコマンド位置の if / fi で if_depth を更新する。
# 条件部に入れ子の if が並ぶ形（`if if ...; then ...; fi; then`）も全段加算し、空白なしリダイレクト
# （`fi>/dev/null`）も語境界として扱う。対応する if が無い fi は安全側として blk_ever を立てる。
function update_if_depth(segs, n0,   i, k, arr, j, t, w) {
  for (i = 1; i <= n0; i++) {
    k = split(segs[i], arr, /[|]/)
    for (j = 1; j <= k; j++) {
      t = arr[j]; sub(/^[[:space:]]*&?[[:space:]]*/, "", t)
      while (t ~ /^(if|then|else|elif)[[:space:]]+/) {
        if (t ~ /^if[[:space:]]+/) if_depth++
        sub(/^(if|then|else|elif)[[:space:]]+/, "", t)
      }
      w = t; sub(/([[:space:]]|[<>]).*$/, "", w)
      if (w == "if") if_depth++
      else if (w == "fi") {
        if (if_depth > 0) if_depth--
        else blk_ever = 1
      }
    }
  }
}
# 生の区間（strip_prefix を通さない）が 0 以外（256 の倍数を除く）の数字リテラルの `exit N` か。
function is_nonzero_exit_literal(s,   v) {
  sub(/^[[:space:]]+/, "", s)
  sub(/[[:space:]]+$/, "", s)
  if (s !~ /^exit[[:space:]]+[0-9]+$/) return 0
  v = s
  sub(/^exit[[:space:]]+/, "", v)
  return ((v + 0) % 256 != 0)
}
# `<ゲート> || exit N` または `<ゲート> || { echo/printf ...; exit N; }`（N は 0 以外・256 の倍数を除く）
# だけの平坦な行か（Issue `#2813` / `#2816`）。
# `||` の右辺はゲートが失敗したときだけ走り、プロセスは非 0 で終わるので、赤は赤のまま外へ出る。
# グループの形（`|| { echo …; exit N; }`）は、先頭が `{`・末尾が `}`（fd 複製リダイレクト `>&2` 以外の
# 後続やパイプ・`&` を持たない）・中が `;` 区切りの素の `echo` / `printf`（パイプ・括弧なし）と
# 末尾の素の `exit N`（ラッパなし）だけに限る。サブシェル `( … )`・`exit 0` / 256 の倍数・ラッパ越し
# `exit`・`echo`/`printf` 以外のコマンド・`||` 区切り・`&` / `|` 付き・未閉鎖の `if` や永続ブロックの
# 印（blk_before / 前半の has_blk_mark）がある形はすべて従来どおり握り潰しとして止める。
function failfast_tail(segs, seps, gi, n, n0, blk_before, if_before,   i, d, dchk, w) {
  if (blk_before || if_before > 0) return 0
  if (seps[gi] != "||") return 0
  for (i = 1; i <= gi; i++) {
    if (has_blk_mark(segs[i]) || has_if_word(segs[i])) return 0
  }
  if (n == gi + 1 && n == n0 && seps[n] != "&") {
    return is_nonzero_exit_literal(segs[n])
  }
  if (n >= gi + 2 && n + 1 == n0 && seps[n] == ";" && seps[n0] != "&") {
    if (segs[n + 1] !~ /^[[:space:]]*\}([[:space:]]+[0-9]*>&[0-9-]+)*[[:space:]]*$/) return 0
    if (segs[gi + 1] !~ /^[[:space:]]*\{[[:space:]]+/) return 0
    for (i = gi + 1; i < n; i++) {
      if (seps[i] != ";") return 0
      d = segs[i]
      if (i == gi + 1) sub(/^[[:space:]]*\{[[:space:]]+/, "", d)
      sub(/^[[:space:]]+/, "", d)
      sub(/[[:space:]]+$/, "", d)
      if (d ~ /[|]/) return 0
      dchk = d; gsub(/[$][{][^}]*[}]/, "_", dchk)
      if (dchk ~ /[(){}]/) return 0
      w = d; sub(/[[:space:]].*$/, "", w)
      if (w != "echo" && w != "printf") return 0
    }
    return is_nonzero_exit_literal(segs[n])
  }
  return 0
}
# パイプの**手前の段**にゲート起動があるか（`bash tests/run-all.sh 2>&1 | tail -20` の形）。
function pipe_head_has_gate(s,   k, arr, i) {
  if (s !~ /[|]/) return 0
  k = split(s, arr, "[|]")
  for (i = 1; i < k; i++) if (is_gate_launch(arr[i])) return 1
  return 0
}
# その区間がゲートの成否を運ぶか。運ばない＝診断・出力整形で終端している。
# `exit $rc` / `exit "$rc"` / `exit $?` / 代入 / 制御構文は運ぶ側（後段で使える）なので対象外。
# 二重引用符の中の変数参照（`exit "$rc"`）を見るため、s1（mask(line, 1) 側の対応スライス）を使う。
function is_silent_tail(s, s1,   w, rest, raw1) {
  raw1 = (s1 != "") ? s1 : s
  # 起動側と同じ前置き剥がし（`FOO=1 echo done` / `command tail -5 log` / `{ … }` の閉じ）
  s = strip_prefix(s)
  if (s == "") return 0
  if (is_pipe(s)) return 1
  w = s
  sub(/[[:space:]].*$/, "", w)
  sub(/^.*\//, "", w)
  # 診断（echo / printf）に加えて、**裸の出力整形コマンド**も成否を運ばない
  # （`gate > log; tail -25 log` の形。`is_pipe` が持つ集合と同じものを終端側でも見る）。
  if (w == "echo" || w == "printf" || is_fmt_word(w)) return 1
  # 赤を消す最短手そのもの。診断文が「抜け道も塞ぐ」と書く以上、実際に塞ぐ。
  if (w ~ /^(true|:)$/) return 1
  if (w == "exit") {
    rest = strip_prefix(raw1)
    sub(/^exit[[:space:]]*/, "", rest)
    # `exit $rc` / `exit "$rc"` / `exit $?` は変数参照を持つ。`exit 0` / 素の `exit` は成否を運ばない。
    return (rest !~ /\$/)
  }
  return 0
}
function is_exit_cmd(s,   w) {
  s = strip_prefix(s)
  w = s
  sub(/[[:space:]].*$/, "", w)
  sub(/^.*\//, "", w)
  return (w == "exit")
}
function is_status(s) {
  sub(/^[[:space:]]+/, "", s)
  sub(/[[:space:]]+$/, "", s)
  if (s !~ /\$\?/) return 0
  if (s ~ /^(echo|printf)([[:space:]]|$)/) return 1
  if (s ~ /^(local[[:space:]]+|export[[:space:]]+|declare[[:space:]]+|typeset[[:space:]]+)?[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*\$\?/) return 1
  # 制御構文で直接読む形（`if [ $? -ne 0 ]` / `[[ $? -ne 0 ]]` / `test $? -eq 0` /
  # `exit $?` / `return $?` / `case $? in`）も同じ誤読になる。
  sub(/^(if|elif)[[:space:]]+/, "", s)
  if (s ~ /^(\[\[?|test)([[:space:]]|$)/) return 1
  if (s ~ /^(exit|return)([[:space:]]|$)/) return 1
  if (s ~ /^case[[:space:]]/) return 1
  return 0
}
# グループ閉じ（`}` / `)`）またはその直後にリダイレクトだけが付いた区間か（パイプや他コマンドは含まない）。
function is_group_close_seg(s) {
  if (strip_prefix(s) == "") return 1
  return (s ~ /^[[:space:]]*[})]([[:space:]]*[0-9]*[<>]+(&[0-9-]+|[^[:space:]|&;]*))*[[:space:]]*$/)
}
# 代入区間の右辺が 0 相当のリテラル（0・256 の倍数・空）か。`gate || rc=0; exit "$rc"` の偽の緑を弾く。
function assign_is_zero(s,   t, v) {
  t = strip_prefix(s)
  sub(/^(local|export|declare|typeset)[[:space:]]+(-[A-Za-z]+[[:space:]]+)?/, "", t)
  if (t !~ /^[A-Za-z_][A-Za-z0-9_]*=/) return 0
  v = t
  sub(/^[^=]*=/, "", v)
  sub(/[[:space:]].*$/, "", v)
  gsub(/\./, "", v)
  if (v == "") return 1
  if (v ~ /^[0-9]+$/) return ((v + 0) % 256 == 0)
  return 0
}
# ゲートの終了コードが、この論理行のプロセス rc として残らない形か。
#
# rc が残るのは次のどれか:
#   (1) ゲート区間がそのまま終端（単体起動）
#   (2) ゲート以降の区切り子が**全部 `&&`** — 短絡するのでゲートが赤なら後続は走らない
#   (3) `<ゲート> || exit N` / `<ゲート> || { echo/printf ...; exit N; }`（failfast_tail）
#   (4) 同じ行の中で直後に変数へ捕獲し（`; rc=$?` / `|| rc=$?` 等）、上書き・再捕獲せずに
#       末尾でその変数を `exit "$rc"` で返すか、非 silent の後続区間へ引き継ぐ形
# 落ちるのは:
#   (a) ゲートがパイプの最終段でない（rc はパイプ終端のものになる。後続の区切り子に関係なく）
#   (b) グループ閉じ直後のパイプ（`{ ...; } | cmd`）や末尾の背景化（`exit "$rc" &`）
#   (c) ゲート以降に `;` か `||` か単独の `&` があり、捕獲した変数を上書き・再捕獲・silent 終端・
#       別変数 exit する形、または未捕獲のまま silent 終端・非直後 `exit $?`・任意 `exit` で終わる形
function gate_swallowed(line, m, m1, blk_before, if_before,   segs, seps, spos, n0, n, i, gi, last1, only_and, cap_idx, cap_v, cap_re, v1, v2, ev, cond_prev, seg1, a) {
  ff_tail_matched = 0
  line_cap_v = ""
  if (ENVIRON["ff_exit_code_any_launch"] != "1" && consumer_gate_n == 0 && index(m, "run-all.sh") == 0) return 0
  n0 = split_segments(m, segs, seps, spos)
  if (n0 < 1) return 0
  gi = 0
  for (i = 1; i <= n0; i++) if (seg_has_gate(segs[i])) { gi = i; break }
  if (gi == 0) return 0
  # グループ閉じ直後にパイプが続く形（`{ ...; } | true` / `{ ...; } | sed ...`）はサブシェルで握り潰す
  if (n0 > gi && segs[n0] ~ /^[[:space:]]*[})][[:space:]]*\|/) return 1
  # 末尾がグループの閉じ（`{ echo done; }` / `} >&2` / `} >/dev/null`）だけなら、その手前の区間を終端として見る
  n = n0
  while (n > gi && is_group_close_seg(segs[n])) n--
  last1 = substr(m1, spos[n], length(segs[n]))
  # (a) ゲートがパイプの手前の段にある = rc は既に落ちている。
  # 引用符付き `exit "$rc"` を含む exit 終端も、パイプ末段の rc を返すだけなので握り潰しとする。
  if (pipe_head_has_gate(segs[gi])) {
    if (is_status_exit(segs[n], last1) || is_silent_tail(segs[n], last1) || is_exit_cmd(segs[n])) return 1
    return 0
  }
  if (gi == n) return 0
  # (c) `<ゲート> || exit N` / `<ゲート> || { echo/printf ...; exit N; }` の fail-fast 形（failfast_tail）
  if (failfast_tail(segs, seps, gi, n, n0, blk_before, if_before)) {
    ff_tail_matched = 1
    return 0
  }
  # ゲート以降の区切り子がすべて `&&` なら短絡するので rc は残る
  only_and = 1
  for (i = gi; i < n; i++) if (seps[i] != "&&") only_and = 0
  if (only_and) return 0
  # 同じ論理行の中で失敗時の rc を変数へ捕獲しているか（`; rc=$?` / `|| rc=$?` / `|| failed=1` / `&& ok=1 || ok=0` / `out=$(cmd) rc=$?`）
  # `&& rc=$?` はゲート失敗時にスキップされ、`|| rc=0` は失敗を 0 に変えるため捕獲とみなさない。
  cap_idx = 0; cap_v = ""
  v1 = capture_var(substr(m1, spos[gi], length(segs[gi])))
  if (v1 != "" && seps[gi] != "&") {
    cap_idx = gi; cap_v = v1
  } else if (gi + 1 <= n && (seps[gi] == ";" || seps[gi] == "||")) {
    v1 = capture_var(substr(m1, spos[gi + 1], length(segs[gi + 1])))
    if (v1 != "") {
      cap_idx = gi + 1; cap_v = v1
    } else if (seps[gi] == "||") {
      v1 = assign_var(segs[gi + 1])
      if (v1 != "" && !assign_is_zero(segs[gi + 1])) { cap_idx = gi + 1; cap_v = v1 }
    }
  } else if (gi + 2 <= n && seps[gi] == "&&" && seps[gi + 1] == "||") {
    v1 = assign_var(segs[gi + 1]); v2 = assign_var(segs[gi + 2])
    if (v1 != "" && v1 == v2 && !assign_is_zero(segs[gi + 2])) { cap_idx = gi + 2; cap_v = v1 }
  }
  if (cap_v != "") {
    if (cap_idx == n) { line_cap_v = cap_v; return 0 }
    if (seps[n] == "&") return 1
    # 末尾が silent（echo / tail / true / exit 0 等）なら途中に参照があっても終了コードは 0 になる
    if (is_silent_tail(segs[n], last1)) return 1
    ev = var_event(line, cap_v, spos[cap_idx + 1], 1)
    if (ev == 2) return 1
    if (is_exit_cmd(segs[n])) {
      cap_re = "[$][{]?" cap_v "([^A-Za-z0-9_]|$)"
      if (last1 !~ cap_re) return 1
      if (seps[n - 1] == "||") return 1
      # 末尾の exit より前の区間で捕獲変数が無条件に上書き・再捕獲されていないか確認する
      for (i = cap_idx + 1; i < n; i++) {
        cond_prev = (i > cap_idx + 1 && (seps[i - 1] == "&&" || seps[i - 1] == "||"))
        seg1 = substr(m1, spos[i], length(segs[i]))
        a = assign_var(segs[i])
        if (!cond_prev && a == cap_v && seg1 !~ cap_re && !(seg1 ~ /\(\(/ && seg1 ~ ("[^A-Za-z0-9_$]" cap_v "[^A-Za-z0-9_]"))) return 1
      }
      return 0
    }
    if (ev == 1) return 0
    line_cap_v = cap_v
    return 0
  }
  # `exit $?` / `exit "$?"` は「ゲート区間の直後」（かつ `&` でない）でだけ伝播する。
  if (is_status_exit(segs[n], last1)) {
    return (n == gi + 1 && seps[gi] != "&") ? 0 : 1
  }
  if (is_silent_tail(segs[n], last1)) return 1
  if (is_exit_cmd(segs[n])) return 1
  return 0
}
# ── 論理行をまたぐ持ち越しの追跡（Issue `#1748`）────────────────────────────────
# 直前のゲート起動行の rc を「$?」（g_state=1）または変数（g_state=2, g_var）として持ち越し、
# 単位の終端（unit_end）までに伝播も消費もされなければ gate-exit-dropped を出す。
# 報告する行はゲート起動行（開始行番号 / 論理行）— 直す場所は「その後ろ」だが、hook が実値の
# 書き換え案（起動行 + `rc=$?; echo "EXIT=$rc"; exit $rc`）を組み立てるのに起動行が要る。
function capture_var(s,   t) {
  t = strip_prefix(s)
  sub(/^(local|export|declare|typeset)[[:space:]]+(-[A-Za-z]+[[:space:]]+)?/, "", t)
  if (t ~ /^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*\$(\?|\{\?\})/) { sub(/=.*$/, "", t); return t }
  return ""
}
function assign_var(s,   t) {
  t = strip_prefix(s)
  sub(/^(local|export|declare|typeset)[[:space:]]+(-[A-Za-z]+[[:space:]]+)?/, "", t)
  if (t ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { sub(/=.*$/, "", t); return t }
  return ""
}
# ブロック境界の行か。bash の予約語（`fi` / `done` / `esac` / `else` / `elif` / `then` / `do`）、
# case 分岐の終端（`;;`）、グループの閉じ（`}` / `)`）で始まる行は、構文の境界であって新しい
# コマンドの実行ではない。ゲートがそのブロックの最終コマンドなら rc はブロックの rc として
# 外へ出るので、ここで追跡を閉じる（外で誰が受けるかは静的に追えない）。
#
# **判定は先頭語だけで行う。** 条件やリダイレクトが付いても境界であることは変わらない
# （`elif [ x = y ]; then` / `done < list` / `done | tail -5` / `} > out` / `esac > out`）。
# ここを「行全体の完全一致」で書くと、付属物のある形だけが取りこぼされて**正しい形を deny する**。
# 実際 `elif` と `done < file` がそうなっており、名簿へ語を足しても次は `;;` や `done > out` が
# 出る構造だった（クロスモデルレビュー + 実測。名簿方式そのものを捨てた）。
#
# 予約語は完全一致で見る（`donefoo` / `fifo` / `do_something` を拾わない）。閉じ括弧は語境界を
# 要らないので前置一致で見る（`};` / `)` / `} > out`）。**開き側（`{` / `(`）は含めない** —
# `( echo x )` のように中身を実行する形があり、`$?` を上書きするため。
function is_block_boundary(s,   w) {
  sub(/^[[:space:]]+/, "", s)
  sub(/[[:space:]]+$/, "", s)
  if (s == "") return 1
  if (s ~ /^;;/) return 1
  w = s
  sub(/[[:space:]].*$/, "", w)
  if (w ~ /^(fi|done|esac|else|elif|then|do)$/) return 1
  if (w ~ /^[})]/) return 1
  return 0
}
# 変数 var に対して、この論理行で**最初に起きる**出来事を区間の実行順に返す。
#   1 = 消費（echo / printf 以外の区間が参照する。参照の有無は二重引用符の中を残した版
#       mask(line, 1) で見る — `exit "$rc"` / `[ "$rc" -ne 0 ]` は引用符の中に参照がある。
#       echo / printf だけの参照（`echo "EXIT=$rc"` / `echo "$rc" > rcfile`）は診断であって
#       消費ではない）
#   2 = 上書き（`$?` 由来でも自己参照でもない値の代入。`rc=0`）
#   0 = どちらも無い
# 消費と上書きを「行のどこかに在るか」で別々に見ると、同じ行に `rc=0; exit $rc` と並んだとき
# 参照（`exit $rc`）が先に追跡を解いてしまい、上書きへ到達しない（Issue `#1805`。codex-cli が
# 3 回転連続で報告した偽陰性）。上書きの後の参照は上書き後の値を読むので、元の rc の消費ではない。
# 区間の境界は mask(line) 上で取り、右辺の自己参照（`rc=${rc:-0}` / `rc=$((rc|x))`）の判定は
# **同じ範囲の** mask(line, 1) スライスへ当てる。論理行全体へ当てると、同じ行の診断
# （`echo "$rc"; rc=0`）が自己参照に見えて上書きを見逃す（codex-cli / grok-cli）。
# `&&` / `||` の直後の代入は短絡で実行されないことがある（`false && rc=0; exit $rc` は元の rc を
# 伝播する）ので、そこで打ち切らず印だけ付ける。後続の区間が参照すれば消費（1）、参照が無ければ
# 上書き（2。行を分けた `cond && rc=0` を上書きと数える従来の判定と同じ）を返す。
function var_event(line, var, from_pos, no_recapture,   m0, m1, i, n, c, k, st, seg0, seg1, w, a, re, cond, ow) {
  m0 = strip_subst(mask(line)); m1 = mask(line, 1)
  re = "[$][{]?" var "([^A-Za-z0-9_]|$)"
  n = length(m0); st = (from_pos + 0 > 1) ? (from_pos + 0) : 1; cond = 0; ow = 0
  for (i = st; i <= n + 1; i++) {
    c = (i <= n) ? substr(m0, i, 1) : ";"
    k = 0
    if (c == ";") k = 1
    else if (c == "&" && substr(m0, i + 1, 1) == "&") k = 2
    else if (c == "|" && substr(m0, i + 1, 1) == "|") k = 2
    else if (c == "&" && is_bg_amp(m0, i)) k = 1
    if (k == 0) continue
    seg0 = substr(m0, st, i - st)
    seg1 = substr(m1, st, i - st)
    if (seg1 ~ re || (seg1 ~ /^[[:space:]]*\(\(/ && seg1 ~ ("[^A-Za-z0-9_$]" var "[^A-Za-z0-9_]"))) {
      w = strip_prefix(seg0)
      sub(/[[:space:]].*$/, "", w); sub(/^.*\//, "", w)
      if (w !~ /^(echo|printf)$/) return 1
    }
    a = assign_var(seg0)
    if (a == var && (no_recapture || capture_var(seg0) == "") && seg1 !~ re) {
      if (!(seg1 ~ /\(\(/ && seg1 ~ ("[^A-Za-z0-9_$]" var "[^A-Za-z0-9_]"))) {
        if (!cond) return 2
        ow = 1
      }
    }
    cond = (k == 2) ? 1 : 0
    st = i + k; i = i + k - 1
  }
  return ow ? 2 : 0
}
function track_gate(line, start, m, swallowed,   m1, segs, seps, spos, n, n0, i, gi, last, last1, seg1_first, v, only_and, t, ev, q) {
  if (bg_body_ok) return
  if (ENVIRON["ff_exit_code_any_launch"] != "1" && g_state == 0 && g_pvar == "" && consumer_gate_n == 0 && index(m, "run-all.sh") == 0) return
  m1 = line_m1
  n0 = split_segments(m, segs, seps, spos)
  gi = 0
  for (i = 1; i <= n0; i++) if (seg_has_gate(segs[i])) { gi = i; break }
  t = strip_prefix(segs[1])
  seg1_first = substr(m1, spos[1], length(segs[1]))
  # 0) ブロック境界の行（判定は is_block_boundary。先頭語だけを見る）は `$?` を書き換えない
  #    透過行。`$?` のまま持ち越し中（g_state=1）なら、ゲートがそのブロックの最終コマンド =
  #    ブロックの rc としてそのまま外へ出る形（関数本体の暗黙 return / `if … then` ⏎ ゲート ⏎
  #    `fi` / `elif` を挟む分岐 / `done < list` で閉じるループ）なので追跡を閉じる。変数で
  #    持ち越し中（g_state=2）は消費を追い続ける。
  if (gi == 0 && is_block_boundary(segs[1])) {
    if (g_state == 1) g_state = 0
    return
  }
  # 1) 消費判定 — **ゲート起動行かどうかに関わらず先に行う**。ゲート行でも、ゲートより前の
  #    区間は持ち越した rc を読む場でありうる（`[ $? -eq 0 ] && <ゲート2>` /
  #    `[ "$rc" -eq 0 ] && <ゲート2>` — fast ゲートが緑なら全件を続ける自然な形）。判定を
  #    非ゲート行の側にだけ置くと、この形が「読まずに上書きした」と誤認されて hook が deny
  #    する（クロスモデルレビューで 3 回転続いた同クラスの指摘。分岐の順序を直して閉じた）。
  # 保存変数を `$?` でも自分自身の参照でもない値で上書きする区間（`rc=0`）は、その時点で
  # 元の rc を失う（`rc=$?` ⏎ `rc=0` ⏎ `exit $rc` はプロセス 0 で終わる。codex-cli の実測）。
  # 消費と上書きは var_event が区間の実行順に判定する（同じ行の `rc=0; exit $rc` も上書き）。
  if (g_pvar != "") {
    ev = var_event(line, g_pvar)
    if (ev == 2) print g_pstart ":gate-exit-dropped:" g_pline
    if (ev != 0) g_pvar = ""
  }
  if (g_state == 2) {
    ev = var_event(line, g_var)
    if (ev == 2) print g_start ":gate-exit-dropped:" g_line
    if (ev != 0) g_state = 0
  }
  if (g_state == 3) {
    # 準備の行の rc を、起動の無い行越しに引き継ぎ先の起動まで待っている（`$?` はもう準備の rc ではない）。
    # 起動の行が来れば引き継ぐ。`$?` を読まない起動の無い行は待ち続ける（ブロック境界の行は冒頭の 0) で
    # 戻るので状態 3 のまま）。`$?` を読む行は、準備ではない行の rc を準備の rc として読む形なので、
    # 準備の rc を落とした形として報告する。引き継ぎ先が来ないまま単位が終われば、unit_end が
    # 状態 0 / 1 以外の持ち越しとして準備の行を報告する。
    # 起動の行でも、起動までの区間（`[ $? -eq 0 ] || exit 1` の `[` 自身を含む）が `$?` を読むなら、
    # 準備ではない行の rc を準備の rc として読む形なので引き継がない（PR のクロスモデルレビュー 2 巡目）
    q = 0
    for (i = 1; i <= gi; i++) if (segs[i] ~ /[$][?]/) q = 1
    if (gi > 0 && !q) g_state = 0
    else if (gi == 0 && mask(line, 1) !~ /[$][?]/) return
    else { print g_start ":gate-exit-dropped:" g_line; g_state = 0 }
  }
  if (g_state == 1) {
    # `$?` を持ち越している。この行の先頭区間で読まなければ失われる（後段では読めない）。
    v = capture_var(seg1_first)
    if (v != "") {
      g_state = 2; g_var = v
      # 捕獲と同じ行の後続区間（`rc=$?; rc=0; exit $rc`）も実行順に見る
      ev = var_event(line, v)
      if (ev == 2) print g_start ":gate-exit-dropped:" g_line
      if (ev != 0) g_state = 0
    } else if (is_status_exit(segs[1], seg1_first)) {
      g_state = 0
    } else if (is_status(segs[1]) && t !~ /^(echo|printf)([[:space:]]|$)/) {
      # 制御構文が読む形（`if [ $? -ne 0 ]` / `case $? in`）は消費。echo / printf が読む形は
      # 診断だけなので落ちる（`; echo "EXIT=$?"` を握り潰しと見る規則と同じ）。
      g_state = 0
    } else if (ENVIRON["ff_exit_code_any_launch"] == "1" && g_prep && gi > 0) {
      # 背景実行では名簿外のコマンドも起動に数えるので、`cat > <script> <<EOF` や `mkdir -p x`
      # のような準備の行も持ち越しを始める。持ち越している行が準備の行（g_prep。is_prep_launch）
      # で次の行が別の起動なら、プロセスの終了コードを運ぶ主体はその起動へ移っただけで、準備の
      # 行の rc を落としたことにはしない（Issue `#2672`。OBS-460 は heredoc でスクリプトを書く行を
      # 名指しして止めた）。準備でない起動（検査・名簿のゲート）の rc は、後続の行が何であれ
      # 従来どおり dropped にする。
      g_state = 0
    } else if (ENVIRON["ff_exit_code_any_launch"] == "1" && g_prep && gi == 0 && mask(line, 1) !~ /[$][?]/) {
      # 準備の行の rc を持ち越している最中の、起動の無い行（`cd out || exit 2` / 代入 / set / 表示の
      # `git status` / echo）は引き継ぎを打ち切らない。準備の rc はこの行で失われるが、次の起動へ引き継がせて
      # よい rc なので、引き継ぎ先の起動が来るまで待つ（Issue `#2813`。`cp a b` ⏎ `git status --short` ⏎
      # ゲートも止めない）。`$?` はもう準備の rc ではないので `$?` の持ち越し（g_state=1）とは別の状態 3 に
      # する — 1 のままにすると、後続の `rc=$?` が cd の rc を準備の rc として捕獲し、`exit $rc` で 0 を返す
      # 本文を通す（PR のクロスモデルレビュー）
      g_state = 3
    } else {
      print g_start ":gate-exit-dropped:" g_line
      g_state = 0
    }
  }
  if (gi == 0) return
  # 2) 新しいゲート起動行。変数へ受けた rc（g_state=2）が未消費なら、後段でまとめて消費しうる
  #    （`gate1 || RC=$?` ⏎ `gate2 || RC=$?` ⏎ `exit $RC`）ので報告せず 1 本前として持ち越す。
  #    2 本前がまだ在り、かつ別名の変数なら消費されないまま 2 回上書きされたので報告する
  #    （同名は条件付き集約の途中なので報告しない）。
  if (g_state == 2) {
    if (g_pvar != "" && g_pvar != g_var) print g_pstart ":gate-exit-dropped:" g_pline
    g_pvar = g_var; g_pline = g_line; g_pstart = g_start
  }
  # 握り潰し（同一行）は analyze が報告済みなので、ここでは rc が次の行へどう渡るかだけを決める。
  g_state = 0; g_line = line; g_start = start
  # 準備の行（次の行の起動へ rc を引き継がせてよい行）は、行の中の起動がすべて準備のときだけ。
  # `mkdir -p out && npm test > log` や `npm ci && bash run-all.sh > log` は準備ではない
  g_prep = 1
  for (i = gi; i <= n0; i++) if (seg_has_gate(segs[i]) && !is_prep_launch(segs[i])) g_prep = 0
  if (swallowed) return
  if (line_cap_v != "") { g_state = 2; g_var = line_cap_v; return }
  n = n0
  while (n > gi && is_group_close_seg(segs[n])) n--
  # 末尾 `&` の background 起動は rc を `$?` に残さない（`wait` が運ぶ）ので追わない
  if (n < n0 && seps[n] == "&") return
  last = segs[n]
  last1 = substr(m1, spos[n], length(segs[n]))
  only_and = 1
  for (i = gi; i < n; i++) if (seps[i] != "&&") only_and = 0
  v = capture_var(last1)
  # `$?` 由来でない末尾代入（`… && ok=1 || ok=0`）は `||` を含む形だけ捕獲とみなす。
  # `gate && ok=1` は短絡でゲートの rc が `$?` に残る（代入は緑のときしか走らない）ので
  # 変数ではなく `$?` の持ち越し（grok-cli の実測: 単位末尾に置くと偽陽性になっていた）。
  if (v == "" && !only_and) v = assign_var(last)
  if (v != "") { g_state = 2; g_var = v; return }
  if (n > gi && (is_status_exit(last, last1) || is_status(last))) return
  if (n == gi || only_and) g_state = 1
}
# 単位（stdin / ファイル / フェンス）の終端。持ち越したまま終わっていれば赤。
# 単体起動が最終行なら rc はそのまま残る（正しい形）ので出さない。
# g_state=1（`$?` の持ち越し）は次の実行行で必ず 2 か 0 へ解決されるので、ここで 1 のまま
# 残っているのは「ゲート起動行が単位の最終行」の形だけ = rc はそのまま残る（正しい形）。
function unit_end() {
  if (g_pvar != "") { print g_pstart ":gate-exit-dropped:" g_pline; g_pvar = "" }
  if (g_state == 0) return
  if (g_state == 1) { g_state = 0; return }
  print g_start ":gate-exit-dropped:" g_line
  g_state = 0
}
# 区間が pipefail を宣言 / 解除するか（1 = 宣言 / -1 = 解除 / 0 = どちらでもない）。
# 見るのは `set` の `-o pipefail`（`-euo pipefail` のように他の 1 文字オプションと束ねた形を含む）・
# `+o pipefail` と、`shopt` の `-so pipefail` / `-s -o pipefail` / `-uo pipefail`。
function pipefail_decl(s,   t) {
  t = strip_prefix(s)
  if (t ~ /^set[[:space:]]/) {
    if (t ~ /[[:space:]]-[A-Za-z]*o[[:space:]]+pipefail([[:space:]]|$)/) return 1
    if (t ~ /[[:space:]][+][A-Za-z]*o[[:space:]]+pipefail([[:space:]]|$)/) return -1
    return 0
  }
  if (t ~ /^shopt[[:space:]]/ && t ~ /[[:space:]]pipefail([[:space:]]|$)/ && t ~ /[[:space:]]-[A-Za-z]*o/) {
    if (t ~ /[[:space:]]-[A-Za-z]*s/) return 1
    if (t ~ /[[:space:]]-[A-Za-z]*u/) return -1
  }
  return 0
}
# `&&` の左辺が tail / tee で終わるパイプか（タグ pipe-and-chain。判定の範囲はヘッダ）。
# 区間を実行順に見て、pipefail の宣言・解除を同じ行の後続区間と後続行へ持ち越す（pipefail_on）。
function pipe_and_chain(m,   segs, seps, spos, n, i, d, hit) {
  n = split_segments(m, segs, seps, spos)
  hit = 0
  for (i = 1; i <= n; i++) {
    d = pipefail_decl(segs[i])
    if (d == 1) pipefail_on = 1
    else if (d == -1) pipefail_on = 0
    if (i < n && seps[i] == "&&" && pipefail_on == 0 && pipe_last_word(segs[i]) ~ /^(tail|tee)$/) hit = 1
  }
  return hit
}
# ── 背景実行の本文が終了コードを返しているかの先読み（Issue `#3322`）────────────────
# 背景実行では名簿外の語もすべて起動に数えるので、ゲートの前の `node -v` や、`rc=$?` と `exit $rc` の
# 間の `date` が主体になり、終了コードを返している本文まで止まっていた。知らない語を例外の一覧へ足しても
# 次の語で同じ誤りが出るので、本文（単位）を先に 1 回読み、下をすべて字面から言えるときだけ
# gate-exit-swallowed / gate-exit-dropped を出さない（bg_propagates）。1 つでも言えなければ、
# 従来の判定（知らない語も起動に数える）をそのまま当てる。変わるのは「止める → 通す」の向きだけ。
#   - 最後の文が `exit $V`（引用符と `${V}` を含む）で、その前の区切りが `;` か改行
#   - 記録に残す起動（bg_is_logged）の終了コードが、どれも `V=$?` へ直後に渡るか、`|| exit N`（N は 0 以外）で
#     外へ出る。前の起動の終了コードを落とした本文と、間に別のコマンドを挟んでから `$?` を読む本文は
#     従来の判定へ回る
#   - 記録に残していないゲート（`npm test` をそのまま起動）は、直後に `V=$?` で受けていて、前にほかの起動が
#     無いときだけ同じに扱う。`npm run lint` ⏎ `npm test` と `date` ⏎ `npm test` は字面で区別できない
#   - V は 1 回だけ受け、その後に書き換えない（代入の組み込みと読み込みも置かない）。`$?` をほかの場所で読まない
#   - ブロック・サブシェル・関数・`!`・trap・eval・exec・背景化が無く、途中で 0 を返しうる `exit` が無い
#     （ゲートより前の、待つだけの繰り返しは除く。bg_cut_waits）
# 判定は**落とされる側**の性質で行う（奪う側のコマンド名では選ばない）。
# 既知の限界: 名簿にも宣言にも無く、出力をファイルへ向けていない検査（`npm test > log` の前の
# `npm run lint` や、`rc=$?` の後の `npm run e2e`）の失敗は、本文がゲートの終了コードを返していれば
# 止めない。`node -v` と字面で区別できないため。止めたい検査は FF_EXIT_CODE_GUARD_GATES で宣言する。
#
# 記録に残す起動か: 名簿・宣言のゲート、出力をファイルへ向けた起動、heredoc を入力に取る起動、tee。
# 準備の区間（is_prep_launch）と echo / printf / `: > f` は、従来の判定でも終了コードの主体にしないので除く。
function bg_is_logged(s,   k, arr, i, t) {
  k = split(s, arr, "[|]")
  for (i = 1; i <= k; i++) if (is_named_gate(arr[i]) || (i > 1 && bg_has_tee(arr[i]))) return 1
  # heredoc は、中身をファイルへ書くだけの cat / tee に限って準備とみなす（`bash -s > log <<EOF` は検査でありうる）
  if (k == 1 && (bg_word(s) ~ /^(echo|printf|:|true)$/ || (is_prep_launch(s) && (!index(s, "<<") || bg_word(s) ~ /^(cat|tee)$/)))) return 0
  # 知らないラッパ越し（`caffeinate -i bash tests/run-all.sh`）は is_named_gate に当たらないので、名前が出て
  # くれば起動とみなす。代入（`R=tests/run-all.sh`）も含める — 後ろの `bash $R` には名前が現れない
  if (bg_names_gate(s) || bg_word(s) == "tee") return 1
  t = s; gsub(/<<</, "", t)
  return (index(t, "<<") > 0 || bg_file_redirs(t) > 0)
}
function bg_has_tee(s) { return (s ~ /(^|[^A-Za-z0-9_-])tee([^A-Za-z0-9_-]|$)/) }
# 区間（パイプの段）のコマンドの語。前置きは起動の判定と同じ strip_prefix で剥がす。
function bg_word(s,   w) {
  sub(/^[[:space:]]*&?[[:space:]]*/, "", s)
  w = strip_prefix(s)
  sub(/[[:space:]].*$/, "", w); sub(/^.*\//, "", w)
  return w
}
# 出力をファイルへ向ける `>` の数。fd の複製（`2>&1`）と標準エラー出力を捨てる `2>/dev/null` は数えない。
function bg_file_redirs(s) {
  s = s " "  # 向け先の語の全体が fd のときだけ落とす（`>&2026-12-22.log` はファイル）
  while (match(s, /[0-9]*>&([0-9]+-?|-)[[:space:];|&<>()"\047`]/)) s = substr(s, 1, RSTART - 1) substr(s, RSTART + RLENGTH - 1)
  gsub(/2>>?[[:space:]]*\/dev\/null/, "", s)
  return gsub(/>/, "", s)
}
# 名簿・宣言のゲートの名前が出てくるか（起動かどうかは問わない）。
function bg_names_gate(s,   i, at, t) {
  if (s ~ /run-all\.sh([^A-Za-z0-9_.-]|$)/) return 1
  gsub(/[ \t]+/, " ", s)
  for (i = 1; i <= consumer_gate_n; i++) {
    for (t = s; (at = index(t, consumer_gates[i])) > 0; t = substr(t, at + 1))
      if (substr(t, at + length(consumer_gates[i]), 1) !~ /[A-Za-z0-9_.:-]/) return 1
  }
  return 0
}
# 引用符や置換の中（伏せた版 s では見えない所）に、名簿・宣言のゲートかファイルへの出力があるか。
# `out=$(bash tests/run-all.sh)` / `bash -c "npm test > log"` を、知らない語として見過ごさないため。
# 実行されない echo / printf の文字列は、置換を含むか、パイプの先（`echo … | bash`）へ渡るときだけ見る。
function bg_hides_gate(raw, s) {
  if (s ~ /^[[:space:]]*(echo|printf)([[:space:]]|$)/ && !index(s, "|") && raw !~ /[$]\(|`/) return 0
  # 引用符の外のバッククォートは伏せた版にも残るので、ここで落とす（対にならないものは言い切れない）
  gsub(/`[^`]*`/, "_", s)
  if (index(s, "`")) return 1
  if (bg_has_tee(raw) && !bg_has_tee(s)) return 1
  return (bg_file_redirs(raw) > bg_file_redirs(s) || (bg_names_gate(raw) && !bg_names_gate(s)))
}
# ── ゲートより前の、上限つきで待つだけの繰り返し（Issue `#3340`）──
# `until … ; do sleep 5; n=$((n+1)); done; npm test > log; rc=$?; exit $rc` は、`done` の後で改行すれば止まらないのに、
# 1 行だと繰り返しの語が主体になって止まっていた。検査の成否を運ばないと字面から言える繰り返しだけ、先読みでは `echo`
# （主体にならず、`$?` を書き換える語）1 つに置き換え、残りを bg_propagates で判定する。前後の区切りはそのまま残るので、
# ゲートと `rc=$?` の間や、背景化した繰り返しは、従来どおり言い切れない側になる。
# **受け入れる形のほうを列挙し、1 つでも外れれば置き換えない**（従来の判定に任せる。止める側の形を並べると漏れる）:
#   - 1 つの物理行に収まり、ほかに何も付かない `done` で閉じ、最初に `$?` を読む所より前にある（後ろでは、
#     受けた変数を本体が書き換えうる）
#   - 各区間は、制御の語の後に「待つ語のコマンド」「代入だけの文」「`[[ … ]]` か `(( … ))` だけ」のどれか 1 つ
#     （bg_is_wait）。`for` の見出しは `名前 in …` か `(( … ))` だけ（`for ((…)) do <検査>` は `;` が要らない）
#   - 算術・`$( … )`・`{1..60}` のほかに括弧・波括弧が無く、`$( … )` の中も同じ語だけ（bg_substs_wait）
#   - 上限がある（bg_wait_bounded）
#
# 待つ・読む・表示する区間か（パイプの段ごと）。前置きもパスも剥がさず、綴りがそのまま一覧にあるものだけを数える
# （`./test` / `X+=1 npm run lint` は検査）。宣言されたゲートは一覧の語でも数えない。`[[]]` は bg_tokens の印で、
# zsh は `if [[ … ]] <検査>` と書けるので、後ろに何か付けば数えない。
function bg_is_wait(s,   k, arr, i, t, w) {
  k = split(s, arr, "[|]")
  for (i = 1; i <= k; i++) {
    t = arr[i]; sub(/^[[:space:]]+/, "", t); sub(/[[:space:]]+$/, "", t)
    if ((t " ") ~ /^([A-Za-z_][A-Za-z0-9_]*[+]?=[^[:space:]]*[[:space:]]+)+$/ || t == "[[]]") continue
    w = t; sub(/[[:space:]].*$/, "", w)
    if (w !~ /^(\[|test|:|true|false|sleep|break|let|echo|printf|grep|egrep|fgrep|awk|cut|tr|head|tail|cat|wc|ls|stat|jq|bc|expr|seq|date|uptime|sysctl|nproc|ps|pgrep|lsof|nc|curl|kill)$/) return 0
    if (is_named_gate(t) || (w == "kill" && t !~ /^kill[[:space:]]+-0[[:space:]]/)) return 0
  }
  return (k > 0)
}
# 生の綴り raw の中のコマンド置換が、どれも待つ語だけか。引用符を 1 文字ずつ追い、読み切れない綴り（バッククォート・
# 入れ子の括弧・`$( … )` の中の `\`・`$` 付きの単一引用符・zsh の `${(…)…}`）があれば 0。awk は、プログラムの中の
# パイプ・system・getline と、`-f` で読むファイルから何でも起動できるので、その形も 0。
function bg_substs_wait(raw,   has_awk, len, i, j, c, q, segs, seps, spos, n, k) {
  has_awk = (raw ~ /awk/)
  if (index(raw, "$" SQ) || index(raw, "${(") || (has_awk && raw ~ /system|getline|[[:space:]]-f/)) return 0
  len = length(raw); q = ""
  for (i = 1; i <= len; i++) {
    c = substr(raw, i, 1)
    if (has_awk && q != "" && c == "|") return 0
    if (q == SQ) { if (c == SQ) q = ""; continue }
    if (c == "\\") { i++; continue }
    if (c == "`") return 0
    if (c == DQ) { q = (q == DQ) ? "" : DQ; continue }
    if (c == SQ && q == "") { q = SQ; continue }
    if (c != "$" || substr(raw, i + 1, 1) != "(") continue
    if (match(substr(raw, i), /^[$]\(\([^()`]*\)\)/)) { i += RLENGTH - 1; continue }
    k = q; q = ""
    for (j = i + 2; j <= len; j++) {
      c = substr(raw, j, 1)
      if (has_awk && q != "" && c == "|") return 0
      if (q == SQ) { if (c == SQ) q = ""; continue }
      if (c == "\\" || c == "`" || c == "(") return 0
      if (c == DQ) q = (q == DQ) ? "" : DQ
      else if (c == SQ && q == "") q = SQ
      else if (c == ")" && q == "") break
    }
    if (j > len) return 0
    q = k
    n = split_segments(mask(substr(raw, i + 2, j - i - 2)), segs, seps, spos)
    for (k = 1; k <= n; k++) if (!bg_is_wait(segs[k])) return 0
    i = j
  }
  return (q == "")
}
# `(( … ))` と、命令の位置の `[[ … ]]` を、長さを変えずに印 `[[]]` へ置き換える。中の `;` `||` `&&` で区切らないため。
function bg_tokens(m,   out, e, b) {
  while (match(m, /\(\([^()]*\)\)/)) m = substr(m, 1, RSTART - 1) sprintf("%-" RLENGTH "s", "[[]]") substr(m, RSTART + RLENGTH)
  out = ""
  while (match(m, /\[\[[[:space:]]/)) {
    out = out substr(m, 1, RSTART - 1); m = substr(m, RSTART)
    e = match(m, /[[:space:]]\]\]/)
    b = e ? substr(m, 3, e - 2) : ";"
    if (b !~ /;|\[\[/ && out ~ /(^|[;&|])[[:space:]]*((until|while|if|elif|then|else|do|!)[[:space:]]+)*$/) {
      out = out sprintf("%-" (e + 2) "s", "[[]]"); m = substr(m, e + 3)
    } else { out = out "[["; m = substr(m, 3) }
  }
  return out m
}
# 区間 a から z の手前までで、変数を増減しうる文を `@` でつないで返す。代入と `let` は区間の先頭にあるもの、`(( … ))` は
# 単一引用符の外のどこでも。`echo "n++"` のような、ただの文字は入れない。
function bg_steps(line, segs, spos, a, z,   j, t, out) {
  out = ""
  for (j = a; j < z; j++) {
    t = substr(line, spos[j], length(segs[j])); gsub(SQ "[^" SQ "]*" SQ, "", t)
    while (sub(/^[[:space:]]*(until|while|if|elif|then|else|do|!)[[:space:]]+/, "", t)) { }
    sub(/^[[:space:]]+/, "", t)
    if (t ~ /^([A-Za-z_][A-Za-z0-9_]*[+]?=|let[[:space:]])/) out = out "@" t
    while (match(t, /\(\([^()]*\)\)/)) { out = out "@" substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH) }
  }
  return out
}
# 比較 r に出てくる変数が、steps（bg_steps の返す形）の中で増減しているか（時刻との比較も上限に数える）。
function bg_counts(r, steps,   v, b) {
  if (r ~ /SECONDS|date [+]%s/) return 1
  b = "@(\\(\\(|let[[:space:]])([^@]*[^A-Za-z0-9_@])?"
  while (match(r, /[A-Za-z_][A-Za-z0-9_]*/)) {
    v = substr(r, RSTART, RLENGTH); r = substr(r, RSTART + RLENGTH)
    if (steps ~ ("@" v "([+]=|=\"?[$]\\((\\(|expr[[:space:]])([^()]*[^()A-Za-z0-9_])?" v "[}\"]?[[:space:]]*[-+])") ||
        steps ~ (b v "([+][+]|--|[[:space:]]*[-+]=|[[:space:]]*=([^@]*[^A-Za-z0-9_@])?" v "[[:space:]]*[-+])") ||
        steps ~ (b "([+][+]|--)" v "([^A-Za-z0-9_]|$)")) return 1
  }
  return 0
}
# 数の比較か（o は、引用符の中を伏せ、印へ置き換える前の区間）。
function bg_is_limit(o) {
  gsub(/[|][|]/, "", o)
  return (!index(o, "|") && (o ~ /(^|[[:space:]])(\[|\[\[|test)[[:space:]].*[[:space:]]-(lt|le|gt|ge|eq|ne)[[:space:]]/ || o ~ /\(\([^()]*([<>]|[!=]=)/))
}
# 区間 a の見出しから区間 z の `done` までの繰り返しに上限があるか。`名前 in …` は並びの数で終わる。`for ((…))` は、
# 2 つ目の式が比べる変数を 3 つ目の式が増減すること。それ以外は、
# 繰り返しの中で増減する変数との比較があり、それだけで抜けられること。見出しなら、`until` は `||`、`while` は `&&` だけで
# つないだ条件の 1 つ。本体なら、何の条件も付かずに読まれ、直後に抜けるもの（body は bg_wait_end が集めた区間番号）。
function bg_wait_bounded(line, m0, kind, body, segs, seps, spos, a, z,   j, k, arr, steps, op, no) {
  steps = bg_steps(line, segs, spos, a, z)
  k = split(body, arr, " ")
  for (j = 1; j <= k; j++) if (bg_counts(substr(line, spos[arr[j]], length(segs[arr[j]])), steps)) return 1
  if (kind == "for") {
    if (!index(substr(line, spos[a], length(segs[a])), "((")) return 1
    return (split(substr(line, spos[a], length(segs[a])), arr, ";") == 3 && arr[2] ~ /[<>]|!=/ && bg_counts(arr[2], "@((" arr[3]))
  }
  op = (kind == "until") ? "||" : "&&"; no = (kind == "until") ? "&&|[[:space:]]-a[[:space:]]" : "[|][|]|[[:space:]]-o[[:space:]]"
  k = 0
  for (j = a; j < z; j++) {
    if (j > a && segs[j] ~ /^[[:space:]]*do([[:space:]]|$)/) return (seps[j - 1] == ";" && k)
    if ((j > a && seps[j - 1] != op) || substr(m0, spos[j], length(segs[j])) ~ no) return 0
    if (bg_is_limit(substr(m0, spos[j], length(segs[j]))) && bg_counts(substr(line, spos[j], length(segs[j])), steps)) k = 1
  }
  return 0
}
# 繰り返しを抜ける区間か（`break` か、0 でない `exit`）。
function bg_leaves(s) {
  sub(/^[[:space:]]*then[[:space:]]+/, "", s)
  return (s ~ /^[[:space:]]*break[[:space:]]*$/ || is_nonzero_exit_literal(s))
}
# 区間 i から始まる繰り返しが、上限つきで待つだけのものなら、閉じる `done` の区間番号を返す（違えば 0）。
# mk は引用符の中だけを伏せた行、m0 は置換も伏せた行、m は bg_tokens を通した行（どれも line と同じ長さ）。
function bg_wait_end(line, mk, m0, m, segs, seps, spos, i, n,   d, j, t, w, p, at, kind, body, in_body, ifs, k) {
  if (segs[i] !~ /^[[:space:]]*(until|while|for)[[:space:]]/) return 0
  d = 0; ifs = 0
  for (j = i; j <= n; j++) {
    t = segs[j]; w = ""
    if (seps[j] == "&") return 0
    while (w != "for" && match(t, /^[[:space:]]*(until|while|for|do|if|then|elif|else|!)[[:space:]]+/)) {
      p = w; w = substr(t, 1, RLENGTH); gsub(/[[:space:]]/, "", w)
      t = substr(t, RLENGTH + 1)
      if (w == "do") in_body[d] = 1
      if (w == "if") ifs++
      if (w !~ /^(until|while|for)$/) continue
      if (p ~ /^(until|while)$/) return 0
      d++; at[d] = j; kind[d] = w; body[d] = ""; in_body[d] = 0
    }
    sub(/[[:space:]]+$/, "", t)
    if (w == "for") {
      if (t != "[[]]" && (t !~ /^[A-Za-z_][A-Za-z0-9_]*[[:space:]]+in([[:space:]]|$)/ || index(t, "|"))) return 0
      continue
    }
    if (t ~ /^[[:space:]]*done$/) {
      if (!bg_wait_bounded(line, m0, kind[d], body[d], segs, seps, spos, at[d], j)) return 0
      if (--d > 0) continue
      t = substr(m, spos[i], spos[j] - spos[i])
      gsub(/[$][{][A-Za-z_][^(){}]*[}]/, "_", t); gsub(/[{][0-9]+[.][.][0-9]+[}]/, "_", t)
      if (t ~ /[(){}]|<</ || substr(mk, spos[i], spos[j] - spos[i]) ~ /[<>]\(/) return 0
      return bg_substs_wait(substr(line, spos[i], spos[j] - spos[i])) ? j : 0
    }
    if (t ~ /^[[:space:]]*fi$/) { ifs--; continue }
    if (is_nonzero_exit_literal(t)) continue
    if (!bg_is_wait(t)) return 0
    if (!in_body[d] || ifs != (w == "if") || (seps[j - 1] != ";" && segs[j] !~ /^[[:space:]]*do[[:space:]]/) || !bg_is_limit(substr(m0, spos[j], length(segs[j])))) continue
    # `[ "$n" -ge 60 ] && break` / `if [ "$n" -ge 60 ]; then echo timeout; exit 1; fi`
    k = j + 1
    if (w == "if") { if (seps[j] != ";" || segs[k] !~ /^[[:space:]]*then[[:space:]]/) continue; if (segs[k] ~ /^[[:space:]]*then[[:space:]]+(echo|printf)[[:space:]]/ && seps[k] == ";") k++ }
    else if (seps[j] !~ /^(&&|[|][|])$/) continue
    if (bg_leaves(segs[k])) body[d] = body[d] " " j
  }
  return 0
}
function bg_cut_waits(line, start,   mk, m0, m, segs, seps, spos, n, i, j, from, out) {
  # 引用符の中の改行や行末の `\` でつないだ行は、つなぎ目が空白に変わっているので置き換えない。`$?` を読んだかは、
  # 置き換えない行でも生の綴りで見る（後ろの行の繰り返しが、受けた変数を書き換えうる）
  if (line != bg_line[start] || index(line, "$" SQ)) { if (line ~ /[$][{]?[?]/) bg_status_read = 1; return line }
  mk = mask(line); m0 = strip_subst(mk); m = bg_tokens(m0)
  n = split_segments(m, segs, seps, spos); from = 1; out = ""
  for (i = 1; i <= n && !bg_status_read; i++) {
    if (substr(line, spos[i], length(segs[i])) ~ /[$][{]?[?]/) bg_status_read = 1
    else if ((j = bg_wait_end(line, mk, m0, m, segs, seps, spos, i, n)) > 0) {
      out = out substr(line, from, spos[i] - from) " echo"
      from = spos[j] + length(segs[j]); i = j
    }
  }
  return out substr(line, from)
}
# 先読みの 1 論理行分を区間へ割って溜める。行の終わりは `;` と同じ区切りとして扱う。
function bg_collect(line, start,   m, m1, segs, seps, spos, n, i, j, k, arr, w, at, raw) {
  line = bg_cut_waits(line, start)
  m = strip_subst(mask(line)); m1 = strip_subst(mask(line, 1))
  sub(/[[:space:]]*;[[:space:]]*$/, "", m)
  w = m; gsub(/[$][{][^}]*[}]/, "_", w)
  if (w ~ /[(){}]/ || index(line, "((")) bg_unsure = 1
  n = split_segments(m, segs, seps, spos)
  for (i = 1; i <= n; i++) {
    bg_n++
    bg_seg[bg_n] = segs[i]; bg_sep[bg_n] = (i < n) ? seps[i] : ";"
    bg_seg1[bg_n] = substr(m1, spos[i], length(segs[i]))
    bg_raw[bg_n] = substr(line, spos[i], length(segs[i]))
    if (segs[i] ~ /^[[:space:]]*$/ || bg_sep[bg_n] == "&") bg_unsure = 1
    k = split(segs[i], arr, "[|]"); at = 1
    for (j = 1; j <= k; j++) {
      raw = substr(bg_raw[bg_n], at, length(arr[j])); at += length(arr[j]) + 1
      # `"exit" 0` / `\exit 0` も exit として動くので、引用符を外した綴りでも見る
      if (gsub(/[$]?["\047\\]/, "", raw) && bg_word(raw) == "exit" && bg_word(arr[j]) != "exit") bg_unsure = 1
      w = bg_word(raw) " " bg_word(arr[j])
      # coproc の綴りは has_blk_mark と同じ理由で文字クラスにする
      if (w ~ /(^| )(!|if|then|else|elif|fi|for|while|until|select|do|done|case|esac|function|copro[c]|trap|eval|exec|return|alias|enable|builtin)( |$)/) bg_unsure = 1
    }
  }
}
function bg_propagates(   i, j, v, cap, re, unk) {
  if (bg_unsure) return 0
  v = bg_seg1[bg_n]
  if (v !~ /^[[:space:]]*exit[[:space:]]+\.?[$]([A-Za-z][A-Za-z0-9_]*|[{][A-Za-z][A-Za-z0-9_]*[}])\.?[[:space:]]*$/) return 0
  if (bg_sep[bg_n - 1] != ";") return 0
  sub(/^[^$]*[$][{]?/, "", v); sub(/[^A-Za-z0-9_].*$/, "", v)
  cap = 0; unk = 0
  skip_other_launch = 0  # is_gate_launch の g_state == 2 の読み飛ばしは使わない
  re = "^[[:space:]]*" v "=\\.?[$][?]\\.?[[:space:]]*$"
  for (i = 1; i < bg_n; i++) {
    if (bg_seg[i] ~ /(^|[[:space:]|])exit([[:space:]]|$)/ && !(i > 1 && bg_sep[i - 1] == "||" && is_nonzero_exit_literal(bg_seg[i]))) return 0
    if (bg_hides_gate(bg_raw[i], bg_seg[i])) return 0
    line_subst = (bg_raw[i] ~ /[$]\(|`/)  # 置換を含む代入（`out=$(npm test)`）は起動に数える
    if (!bg_is_logged(bg_seg[i])) {
      # ログへ向けていない起動は、直後に V で受けていて、前にほかの起動が無いときだけ主体と言い切れる
      # （`npm test; date; rc=$?` と `date; npm test; rc=$?` は字面で区別できない）
      if (bg_sep[i] != ";" || bg_seg1[i + 1] !~ re) { if (is_gate_launch(bg_seg[i]) && !is_prep_launch(bg_seg[i])) unk = 1; continue }
      if (unk) return 0
    }
    if (index(bg_seg[i], "|")) return 0
    for (j = i; j > 1 && bg_sep[j - 1] == "&&"; j--) { }
    if (j > 1 && bg_sep[j - 1] == "||") return 0
    for (j = i; bg_sep[j] == "&&"; j++) { }
    if (bg_sep[j] == "||" && is_nonzero_exit_literal(bg_seg[j + 1])) continue
    if (bg_sep[j] != ";" || bg_seg1[j + 1] !~ re) return 0
    cap = j + 1
  }
  if (!cap) return 0
  re = "[$][{]" v "[}]|[$]" v "([^A-Za-z0-9_]|$)"
  for (i = 1; i < bg_n; i++) {
    if (i != cap && bg_seg1[i] ~ /[$]([?]|[{][?][}])/) return 0
    if (i == cap) continue
    # 受けた後の読み込みと代入の組み込みは、書き込む先の名前を字面から決められない（`export "$t=0"`）
    if (i > cap && bg_word(bg_seg[i]) ~ /^(source|\.|export|declare|typeset|local|readonly|unset|let|read|mapfile|readarray|getopts)$/) return 0
    if (i > cap && bg_seg[i] ~ /^[[:space:]]*printf[[:space:]].*-v/) return 0
    j = bg_raw[i]; gsub(re, " ", j)
    # 受ける前の `rc=0` は書き換えではない。名前を値に持つ形（`declare -n ref=rc` の後の `ref=0`）は言い切れない
    if (i < cap) gsub(v "=", " ", j)
    # `echo "rc=$rc"` / `printf 'rc=%s' "$rc"` の文字列は書き換えではない。パイプ（zsh の `echo 0 | read rc`）と
    # 展開（`${rc::=0}`）を含む形は除かない。printf は名前を引数に取る形（`printf %n rc`）で書き換えられる
    if (!index(bg_seg[i], "|") && j !~ /[$][{(\[]|`/) {
      if (bg_seg[i] ~ /^[[:space:]]*echo([[:space:]]|$)/) continue
      if (bg_seg[i] ~ /^[[:space:]]*printf[[:space:]]/) gsub(v "=", " ", j)
    }
    if (j ~ ("(^|[^A-Za-z0-9_])" v "([^A-Za-z0-9_]|$)")) return 0
  }
  return 1
}
# 背景実行の 1 単位: 先読みで bg_body_ok を決めてから、溜めた行を従来の走査へ流す。
function bg_run(   i) {
  if (bg_ln == 0) return
  bg_n = 0; bg_unsure = 0; bg_status_read = 0; bg_body_ok = 0; bg_peek = 1
  for (i = 1; i <= bg_ln; i++) feed(bg_line[i], i)
  unit_close(); bg_peek = 0
  bg_body_ok = bg_propagates()
  for (i = 1; i <= bg_ln; i++) feed(bg_line[i], i)
  unit_close(); bg_ln = 0; bg_body_ok = 0
}
function analyze(line, start,   m, m1, k, arr, segs, seps, spos, n0, i, hit, swallowed, blk_before, if_before, non_exit_consume, seg1_i, w_i, re_g) {
  if (bg_peek) { bg_collect(line, start); return }
  if (index(line, "PIPESTATUS") && mask(line, 1) ~ /\$\{?PIPESTATUS/) print start ":pipestatus:" line
  # 背景実行の起動判定がコマンド置換の代入を見分けるため（is_gate_launch）。伏せた版では `$(` と
  # 二重引用符の中のバッククォートが消えるので生の行で見る（単一引用符の中も数える過大近似 =
  # 止める側へ倒す）
  line_subst = (index(line, "$(") > 0 || index(line, "`") > 0)
  m = strip_subst(mask(line))
  m1 = strip_subst(mask(line, 1))
  blk_before = blk_ever
  if_before = if_depth
  sub(/[[:space:]]*(;|&&|[|][|])[[:space:]]*$/, "", m)
  m1 = substr(m1, 1, length(m))
  line_m1 = m1
  n0 = split_segments(m, segs, seps, spos)
  # 既に前のゲートの rc を変数へ捕獲済み（g_state == 2）の行では、exit 以外の区間がその変数を
  # 消費して新ゲートへ進む形（`[ "$rc" -eq 0 ] && <ゲート2>` / `echo ...; [ "$rc" -eq 0 ] && <ゲート2>`）
  # を除き、ログ要約・表示区間（is_log_summary_seg）を新規ゲート起動に数えない（Issue `#2907` / `#2839`）。
  skip_other_launch = 0
  if (ENVIRON["ff_exit_code_any_launch"] == "1" && g_state == 2) {
    non_exit_consume = 0
    re_g = "[$][{]?" g_var "([^A-Za-z0-9_]|$)"
    for (i = 1; i <= n0; i++) {
      seg1_i = substr(m1, spos[i], length(segs[i]))
      if (seg1_i ~ re_g || (seg1_i ~ /^[[:space:]]*\(\(/ && seg1_i ~ ("[^A-Za-z0-9_$]" g_var "[^A-Za-z0-9_]"))) {
        w_i = strip_prefix(segs[i]); sub(/[[:space:]].*$/, "", w_i); sub(/^.*\//, "", w_i)
        if (w_i !~ /^(echo|printf|exit)$/) { non_exit_consume = 1; break }
      }
    }
    if (!non_exit_consume) skip_other_launch = 1
  }
  k = split(m, arr, SEP)
  hit = 0
  if (prev_pipe == 1 && is_status(arr[1])) hit = 1
  for (i = 2; i <= k; i++) if (is_status(arr[i]) && is_pipe(arr[i - 1])) hit = 1
  if (hit) print start ":pipe-exit-read:" line
  # ゲート起動を含む論理行が診断・出力整形で終端していると、その**プロセスの終了コード**が
  # ゲートの成否を運ばない。区間が 2 つ以上あるときだけ見る（単体起動は正しい形）。
  swallowed = gate_swallowed(line, m, m1, blk_before, if_before)
  if (bg_body_ok) swallowed = 0
  if (swallowed) print start ":gate-exit-swallowed:" line
  # pipefail の状態は毎行更新する（gate-exit-swallowed の行でも宣言は後続行へ効く）
  if (pipe_and_chain(m) && !swallowed) print start ":pipe-and-chain:" line
  track_gate(line, start, m, swallowed)
  # 平坦な failfast_tail 行（`|| exit N` / `|| { echo/printf ...; exit N; }`）は行内で完結するため、
  # 後続行の blk_ever / if_depth を汚染しない。それ以外の行は次行へ向けてブロック状態を更新する。
  if (!ff_tail_matched) {
    if (has_blk_mark(m)) blk_ever = 1
    update_if_depth(segs, n0)
  }
  prev_pipe = is_pipe(arr[k]) ? 1 : 0
}
# 論理行の確定（空行・コメント行・単位の終端）。引用符が閉じないまま単位の終端へ達したときは、
# feed の 20 行打ち切りと**同じ再投入**を行う — 開いた行だけを 1 論理行として解析し、溜めた行は
# 個別に流し直す。ここで溜めた行ごと 1 論理行として解析すると、ファイル末尾が「閉じない引用符 +
# 19 行以下」の形だけ範囲内の違反が伏せられ、打ち切り経路と終端経路で境界が分かれていた
# （Issue `#1805`）。流し直した行が再び引用符を開いても、1 回ごとに開いた行を 1 行消費するので
# 再帰は必ず終わる。
function flush(   i, n, keep, keepln) {
  if (open_q != "" && buf != "") {
    n = q_n
    for (i = 1; i <= n; i++) { keep[i] = q_pend[i]; keepln[i] = q_pendln[i] }
    q_n = 0; open_q = ""; buf = ""
    complete(q_head, q_head_start)
    for (i = 1; i <= n; i++) feed(keep[i], keepln[i])
    flush()
    return
  }
  if (buf != "") { complete(buf, buf_start); buf = "" }; open_q = ""; q_n = 0
}
# 論理行が確定した。heredoc の opener（`<<WORD` / `<<-WORD`。`<<<` は here-string）を
# 引用符・置換を伏せた版で探し、区切り語（生の行の同じ位置から取る — mask は長さを保つ）を
# 積んでから解析する。以降の物理行は区切り語だけの行が来るまで本文として読み飛ばす
# （行番号は保つ）。hook 経路は共有ヘルパ tests/lib/heredoc-strip.sh が先に本文を落とすが、
# tracked 走査（sh モード）はファイルを直接流すので、本文の対にならない引用符（英語の所有格の apostrophe など）が
# 後続の実行コードを引用文字列として伏せる後退があった（クロスモデルレビューの指摘）。
# 引用符の中・`$((…))` の中の `<<` は伏せた版に残らないので opener と誤認しない。
function complete(logical, start,   m, pos, rest, tok, raw, dash) {
  m = strip_subst(mask(logical))
  gsub(/<<</, "___", m)
  pos = 1
  while (match(substr(m, pos), /<<-?[ \t]*/)) {
    dash = (substr(m, pos + RSTART + 1, 1) == "-") ? 1 : 0
    pos = pos + RSTART + RLENGTH - 1
    raw = substr(logical, pos)
    if (raw ~ /^\\/) raw = substr(raw, 2)
    if (raw ~ /^"/) { tok = raw; sub(/^"/, "", tok); sub(/".*$/, "", tok) }
    else if (substr(raw, 1, 1) == SQ) { tok = substr(raw, 2); if (index(tok, SQ) > 0) tok = substr(tok, 1, index(tok, SQ) - 1) }
    else { tok = raw; sub(/[^A-Za-z0-9_].*$/, "", tok) }
    if (tok != "" && hd_off == 0) { hd_d[++hd_n] = tok; hd_dash[hd_n] = dash }
  }
  analyze(logical, start)
}
# 単位の終端。heredoc が終端していないまま終わったら、それは `<<` の誤検出（または hook が
# 共有ヘルパで本文と終端行を先に落とした入力）なので、読み飛ばした行を捨てずに heredoc
# 認識を切って流し直す（共有ヘルパの「未終端は解析成功にしない」と同じ契約）。
# 引用符の再投入（flush）が流し直した行の中で再び `<<` が開くことがあるので、heredoc と引用符の
# どちらも残らなくなるまで繰り返す（1 回ごとに開いた行を消費するので必ず終わる。Issue `#1805`）。
function unit_close(   i, n, keep, keepln) {
  while (hd_n > 0 || (open_q != "" && buf != "")) {
    if (hd_n > 0) {
      n = hd_cnt
      for (i = 1; i <= n; i++) { keep[i] = hd_lines[i]; keepln[i] = hd_ln[i] }
      hd_n = 0; hd_cnt = 0; hd_off = 1
      for (i = 1; i <= n; i++) feed(keep[i], keepln[i])
      hd_off = 0
    } else {
      flush()
    }
  }
  flush(); unit_end()
}
function feed(line, lineno,   t, m, i, n, was_open, keep, keepln) {
  # heredoc 本文の読み飛ばし（区切り語だけの行で 1 段閉じる）。bash と同じく `<<-` のときだけ
  # 先頭タブを剥がして照合し、`<<` はインデント付きの `  EOF` を本文として扱う。
  if (hd_n > 0) {
    hd_lines[++hd_cnt] = line; hd_ln[hd_cnt] = lineno
    t = line; sub(/[ \t]+$/, "", t)
    if (hd_dash[1] == 1) sub(/^\t+/, "", t)
    if (t == hd_d[1]) {
      for (i = 1; i < hd_n; i++) { hd_d[i] = hd_d[i + 1]; hd_dash[i] = hd_dash[i + 1] }
      hd_n--
      if (hd_n == 0) hd_cnt = 0
    }
    return
  }
  # 空行もコメント行も $? を書き換えないので prev_pipe は保持する（`cmd | tail -20` の次に
  # コメントを 1 行挟んでから `rc=$?` を読む形も誤読）。フェンス境界・ファイル境界だけで倒す。
  # ただし引用符が開いたまま（open_q）の物理行は引用文字列の続きなので、空行・`#` 行でも
  # 論理行を切らない（`jq --arg c <単一引用符で 3 行にわたる bash tests/run-all.sh>` の中間行を起動と誤認しない）。
  if (buf == "" || open_q == "") {
    if (line ~ /^[[:space:]]*$/ || line ~ /^[[:space:]]*#/) { flush(); return }
    if (buf == "") buf_start = lineno
  }
  t = line
  if (open_q == "" && t ~ /\\[[:space:]]*$/) { sub(/\\[[:space:]]*$/, "", t); buf = buf t " "; return }
  was_open = open_q
  if (was_open != "") { q_pend[++q_n] = line; q_pendln[q_n] = lineno }
  buf = buf t
  m = mask(buf); open_q = MASK_OPEN
  if (open_q != "") {
    if (was_open == "") { q_head = buf; q_head_start = buf_start; q_n = 0 }
    # 結合は QUOTE_JOIN_MAX 物理行まで。閉じないまま超えたら「引用符が対になっていない」と
    # みなし、開いた行だけを従来どおり 1 論理行として解析し、溜めた行は個別に流し直す
    # （対にならない apostrophe 以降が単位終端まで伏せられる後退を、上限で打ち切る）。
    if (q_n < QUOTE_JOIN_MAX) { buf = buf " "; return }
    n = q_n
    for (i = 1; i <= n; i++) { keep[i] = q_pend[i]; keepln[i] = q_pendln[i] }
    q_n = 0; open_q = ""; buf = ""
    complete(q_head, q_head_start)
    for (i = 1; i <= n; i++) feed(keep[i], keepln[i])
    return
  }
  q_n = 0
  if (m ~ /([|]|&&)[[:space:]]*$/) { buf = buf " "; return }
  complete(buf, buf_start); buf = ""
}
BEGIN {
  SQ = sprintf("%c", 39); DQ = sprintf("%c", 34); QF = "."; SEP = ";|&&|[|][|]"; QUOTE_JOIN_MAX = 20; hd_n = 0; hd_cnt = 0; hd_off = 0; q_n = 0
  consumer_gate_n = 0
  n = split(ENVIRON["FF_EXIT_CODE_GUARD_GATES"], declared_gates, "\n")
  for (i = 1; i <= n; i++) {
    prefix = declared_gates[i]
    sub(/^[ \t\r]+/, "", prefix); sub(/[ \t\r]+$/, "", prefix)
    gsub(/[ \t]+/, " ", prefix)
    if (prefix != "") consumer_gates[++consumer_gate_n] = prefix
  }
}
FNR == 1 { bg_run(); unit_close(); buf = ""; prev_pipe = 0; in_block = 0; g_state = 0; g_pvar = ""; hd_n = 0; hd_cnt = 0; pipefail_on = 0; blk_ever = 0; if_depth = 0 }
{ sub(/\r$/, "") }
mode != "md" && ENVIRON["ff_exit_code_any_launch"] == "1" { bg_line[++bg_ln] = $0; next }
mode != "md" { feed($0, FNR); next }
in_block == 0 {
  if ($0 ~ /^[[:space:]]*(```|~~~)/) {
    fence = $0
    sub(/^[[:space:]]*/, "", fence)
    fence_char = substr(fence, 1, 1)
    fence_len = 0
    while (substr(fence, fence_len + 1, 1) == fence_char) fence_len++
    info = substr(fence, fence_len + 1)
    sub(/^[[:space:]]*/, "", info)
    sub(/[[:space:]].*$/, "", info)
    in_block = 1
    is_bash = (info ~ /^(bash|sh|shell|zsh)$/) ? 1 : 0
    buf = ""; prev_pipe = 0; g_state = 0; g_pvar = ""; hd_n = 0; hd_cnt = 0; pipefail_on = 0; blk_ever = 0; if_depth = 0
  }
  next
}
{
  stripped = $0
  sub(/^[[:space:]]*/, "", stripped)
  sub(/[[:space:]]*$/, "", stripped)
  if (stripped ~ /^(`+|~+)$/ && substr(stripped, 1, 1) == fence_char && length(stripped) >= fence_len) {
    unit_close(); prev_pipe = 0; in_block = 0; next
  }
  if (is_bash == 0) next
  feed($0, FNR)
}
END { bg_run(); unit_close() }
'

_ff_exit_code_awk() {
  local mode="$1"
  shift
  LC_ALL=C "${FF_EXIT_CODE_AWK:-awk}" -v mode="$mode" "$_FF_EXIT_CODE_AWK_PROG" "$@"
}

exit_code_scan() { _ff_exit_code_awk sh "$@"; }

exit_code_scan_bash_blocks() { _ff_exit_code_awk md "$@"; }

# 走査対象か判定する（0=対象・shell / 2=対象・Markdown フェンス / 1=対象外）。
# 対象は shell スクリプト（*.sh）と、SKILL.md・docs-template の Markdown。
# 散文の Markdown（observations / playbook 等）は誤読の再現ではなく記録なので対象外。
_ff_exit_code_kind() {
  case "$1" in
    *.sh) return 0 ;;
    */SKILL.md|SKILL.md) return 2 ;;
    plugins/ff-dev-toolkit/docs-template/*.md) return 2 ;;
    *) return 1 ;;
  esac
}

# リポジトリ ROOT の tracked 対象ファイルを横断検査する。
# stdout（1 行）: EXIT_CODE_RESULT=<code> SCANNED=<n> HITS=<0|1> ERRORS=<0|1> SKIPPED=<n>
#   code: ok | hits | error_repo | error_list | error_scan
# stderr: 人間向け詳細（hits / errors / skipped 一覧）
# exit: 0=ok のみ / 1=それ以外
exit_code_check_tracked() {
  local repo_root="$1"
  local git_cmd="${FF_EXIT_CODE_GIT:-git}"
  local all_hits="" scan_errors="" skipped="" scanned=0
  local list_file="" file hits rc kind batch_retry=0
  local -a scan_files=() sh_paths=() md_paths=()

  if ! repo_root="$("$git_cmd" -C "$repo_root" rev-parse --show-toplevel 2>/dev/null)"; then
    printf 'EXIT_CODE_RESULT=error_repo SCANNED=0 HITS=0 ERRORS=1 SKIPPED=0\n'
    echo "リポジトリルートを解決できない（git rev-parse 失敗）" >&2
    return 1
  fi

  # 一覧は NUL 区切りで受ける。既定の ls-files は改行を含むパスを C-style で引用して返し
  # （`"a\nb.sh"`）、引用符が付いた名前は拡張子判定にも `[ -f ]` にも当たらず、走査対象から
  # 静かに落ちて緑のまま残る（skipped にも errors にも数えられない）。-z は引用しない。
  # NUL は変数へ入らないので一時ファイルで受ける。
  if ! list_file="$(mktemp)"; then
    printf 'EXIT_CODE_RESULT=error_list SCANNED=0 HITS=0 ERRORS=1 SKIPPED=0\n'
    echo "一時ファイルを作成できない（mktemp 失敗）— tracked 一覧を受け取れない" >&2
    return 1
  fi
  if ! "$git_cmd" -C "$repo_root" ls-files -z >"$list_file" 2>/dev/null; then
    rm -f "$list_file"
    printf 'EXIT_CODE_RESULT=error_list SCANNED=0 HITS=0 ERRORS=1 SKIPPED=0\n'
    echo "tracked ファイル一覧を取得できない（git ls-files 失敗）" >&2
    return 1
  fi
  if [ ! -s "$list_file" ]; then
    rm -f "$list_file"
    printf 'EXIT_CODE_RESULT=error_list SCANNED=0 HITS=0 ERRORS=1 SKIPPED=0\n'
    echo "tracked ファイル一覧が空 — 0 件の主張はできない" >&2
    return 1
  fi

  while IFS= read -r -d "" file; do
    [ -n "$file" ] || continue
    set +e
    _ff_exit_code_kind "$file"
    kind=$?
    set -e
    [ "$kind" -ne 1 ] || continue
    if [ ! -f "$repo_root/$file" ]; then
      skipped="${skipped}${file}
"
      continue
    fi
    if [ ! -r "$repo_root/$file" ]; then
      scan_errors="${scan_errors}${file} (unreadable)
"
      continue
    fi
    scan_files+=("$file")
    if [ "$kind" -eq 2 ]; then
      md_paths+=("$repo_root/$file")
    else
      sh_paths+=("$repo_root/$file")
    fi
  done <"$list_file"
  rm -f "$list_file"

  # Keep shell and Markdown states in separate batches. The scanner closes its
  # pending logical line/state at every file boundary and at EOF. A clean batch
  # needs no per-file process; failures retry solely to retain named diagnostics.
  for kind in sh md; do
    rc=0
    if [ "$kind" = sh ]; then
      [ "${#sh_paths[@]}" -gt 0 ] || continue
      hits="$(exit_code_scan "${sh_paths[@]}" 2>/dev/null)" || rc=$?
    else
      [ "${#md_paths[@]}" -gt 0 ] || continue
      hits="$(exit_code_scan_bash_blocks "${md_paths[@]}" 2>/dev/null)" || rc=$?
    fi
    if [ "$rc" -ne 0 ]; then
      scan_errors="${scan_errors}${kind} batch (awk rc=${rc})
"
      batch_retry=1
    elif [ -n "$hits" ]; then
      batch_retry=1
    fi
  done
  if [ "$batch_retry" -eq 0 ]; then
    scanned=${#scan_files[@]}
  elif [ "${#scan_files[@]}" -gt 0 ]; then
    for file in "${scan_files[@]}"; do
      kind=0
      _ff_exit_code_kind "$file" || kind=$?
      set +e
      if [ "$kind" -eq 2 ]; then
        hits="$(exit_code_scan_bash_blocks "$repo_root/$file" 2>/dev/null)"
      else
        hits="$(exit_code_scan "$repo_root/$file" 2>/dev/null)"
      fi
      rc=$?
      set -e
      if [ "$rc" -ne 0 ]; then
        scan_errors="${scan_errors}${file} (awk rc=${rc})
"
        continue
      fi
      scanned=$((scanned + 1))
      if [ -n "$hits" ]; then
        all_hits="${all_hits}${file}:
${hits}
"
      fi
    done
  fi

  local skipped_n=0
  if [ -n "$skipped" ]; then
    skipped_n="$(printf '%s' "$skipped" | grep -c . || true)"
  fi
  local has_hits=0 has_errors=0 result=ok
  [ -n "$all_hits" ] && has_hits=1
  [ -n "$scan_errors" ] && has_errors=1

  if [ -n "$skipped" ]; then
    echo "（参考）作業ツリーに実体が無く走査対象外: ${skipped_n} 件" >&2
    printf '%s' "$skipped" | sed 's/^/  | /' >&2
  fi
  # 走査失敗は「0 件」を主張できないので hits より優先して error_scan にする。
  if [ "$has_hits" -eq 1 ]; then
    result=hits
    echo "パイプ終端の終了コードを読む書き方が混入した" >&2
    echo "  pipe-exit-read: パイプを外し、出力をファイルへ受けて終了コードを直接読む（cmd >log 2>&1; rc=\$?）" >&2
    echo "                  pipefail 下の tee も赤にする（静的には pipefail の到達を決められない）— ファイルへ落として \$? を直接読む形へ寄せる" >&2
    echo "  pipestatus:     PIPESTATUS は zsh では空へ展開されて機能しない — 使わない" >&2
    echo "  pipe-and-chain: \`cmd | tail && next\` は tail の rc で短絡するので、cmd が失敗しても next へ進む。" >&2
    echo "                  ファイルへ受けて rc を保つ（cmd >log 2>&1; rc=\$?; tail log; [ \"\$rc\" -eq 0 ] && next）か、" >&2
    echo "                  同じ単位で先に set -o pipefail を宣言する" >&2
    echo "  gate-exit-swallowed: ゲート起動を含む行を診断・出力整形で終端しない。プロセスの終了コードが" >&2
    echo "                  その診断のもの（0）になり、background 実行の完了通知や CI ステップが" >&2
    echo "                  「赤いゲートを緑」と断定する。診断を出したいなら伝播まで書く:" >&2
    echo "                    bash tests/run-all.sh > run-all.log 2>&1" >&2
    echo "                    rc=\$?; echo \"RUN_ALL_EXIT=\$rc\"; exit \$rc" >&2
    echo "                  抜け道も塞いである: 末尾へ \`| tail\` \`| head\` を足す・\`; echo\` や" >&2
    echo "                  \`; tail log\` を足す・\`|| echo\` で失敗時だけ診断する・\`|| true\` や" >&2
    echo "                  \`; exit 0\` で握り潰す — いずれも同じ偽の緑になるので同じタグで止まる" >&2
    echo "                  \`&&\` は左辺がパイプで終わらないときだけ例外（短絡するのでゲートが赤なら後続は走らない）。ログを" >&2
    echo "                  読ませたいなら伝播させたうえで別コマンドで読む" >&2
    echo "  gate-exit-dropped: ゲート起動の後続の行が rc を伝播させずに終端している（改行区切りで" >&2
    echo "                  \`rc=\$?\` ⏎ \`echo\` だけを置き、末尾の \`exit \$rc\` を落とした形）。上と同じ" >&2
    echo "                  壊れ方なので同じ直し方: 起動行の後に \`rc=\$?; echo \"EXIT=\$rc\"; exit \$rc\`" >&2
    printf '%s' "$all_hits" | sed 's/^/  | /' >&2
  fi
  if [ "$has_errors" -eq 1 ]; then
    result=error_scan
    echo "走査に失敗したファイルがある — そのファイルの 0 件は主張できない" >&2
    printf '%s' "$scan_errors" | sed 's/^/  | /' >&2
  fi

  printf 'EXIT_CODE_RESULT=%s SCANNED=%s HITS=%s ERRORS=%s SKIPPED=%s\n' \
    "$result" "$scanned" "$has_hits" "$has_errors" "$skipped_n"

  if [ "$result" = "ok" ]; then
    return 0
  fi
  return 1
}
