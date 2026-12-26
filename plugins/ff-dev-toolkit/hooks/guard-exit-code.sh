#!/usr/bin/env bash

#
# 終了コードの誤読・握り潰しを実行前に止めるガード（PreToolUse / Bash、
# 観測台帳 OBS-003 の対策）。
#
# ## なぜ静的検出器だけでは塞がらないのか（走査面の非対称）
#
# 同型の静的検出は既に在る（正本 `tests/lib/exit-code-guard.sh`、回帰は
# `tests/run-all/verify.sh` の case 35）。その入口は 3 つとも**ファイルを入力に取る**:
#
#   exit_code_scan [file...]             shell スクリプト
#   exit_code_scan_bash_blocks [file...] Markdown の bash フェンス本文
#   exit_code_check_tracked ROOT         git 管理下の対象ファイルを横断走査
#
# **エージェントがその場で組み立てた Bash ツール呼び出しは、どのファイルにも書かれない。**
# したがって tracked 走査にも fence 走査にも原理的に載らず、この経路だけが未被覆のまま
# 残っていた。実測（2026-09-15）: エージェントが
# `<ゲート> > <log> 2>&1; echo "run-all rc=$?"` を `run_in_background: true` で起動し、
# `;` 連結の最後が `echo` なのでプロセス全体の終了コードが `echo` の 0 になり、
# **ハーネスのバックグラウンドタスク完了通知が「exit code 0」と断定した**。実際の
# ゲートは rc=1（failed=2）だった。同じセッションで 2 回起きている。
# case 35 のコメント自身が「同じ skill 実行中でも fence 外でアドホックに叩いた瞬間に
# 同じ穴が開いた（4 回目）」と述べており、アドホック起動が穴であることは既知だが、
# 対策は静的走査に閉じていた。これは走査面の問題であって判定規則の問題ではないので、
# **判定は既存の検出器をそのまま再利用し、この hook は走査面だけを足す**。
#
# ## 判定規則を複製しない（ただし名簿の綴りだけは複製している）
#
# 本 hook は `tests/lib/exit-code-guard.sh` を source して `exit_code_scan` を呼ぶだけで、
# **終了コードのどの形を違反とみなすかの判定を 1 つも持たない**。タグの意味・誤検出の除外条件・
# 対象フィルタの集合はすべて検出器側の正本に従う。背景実行の待ちの上限と、
# command -v で見つからない timeout / gtimeout の分類は `tests/lib/wait-bounds.sh` に置く。
# 検索パスの無い rg（ripgrep）が非 TTY の標準入力を読み続けて無言で止まる形（Issue `#2136`）も
# 同じ「上限の無い待ち」として扱い、判定は `tests/lib/rg-stdin-scan.sh` に置く。抜け道は先頭に並ぶ
# 代入の `FF_RG_STDIN_ACK=1`。rg の起動語を含む呼び出しに限り、ヘルパの不在・走査の失敗は判定不能として止める。
# 1 回の Bash 呼び出しで fail-fast でない git 書き込み（git add/commit/push/merge と事前 cmp）を
# `;` や改行等で繋ぐ連鎖（Issue `#2801`、導入先 OBS-104）の判定は `tests/lib/git-write-chain-scan.sh` に置く。
# Claude hook の一意な経路は先頭へ `set -e; ` を付与する書き換え候補を返し、曖昧形・非対応ホストは
# `FF_EXIT_CODE_ACK=1` 抜け道付きの deny へ倒す（候補コマンドに限り判定不能も fail-closed）。
#
# **例外は下の既定名簿 `GATE_NAME`** — 候補の前置フィルタは検出器を source する前に走る必要が
# あり（後述の fail-closed の面を候補コマンドへ限るため）、そのとき検出器の関数はまだ
# 読めない。そこで既定ゲート名簿の綴りだけをここへ写している。**検出器の `is_named_gate` へ
# 2 本目の既定ゲートを足すときは、この hook の `GATE_NAME` も併せて直すこと**（直さないと、
# その名前のコマンドは前置フィルタで無音 exit 0 になり、走査面だけが静かに欠ける。
# セルフレビューで 3 者が独立に指摘し、常に hit を返す検出器スタブで実測した）。
# 綴りが一致していることは `tests/guard-exit-code/verify.sh` が静的に照合する。
# 導入先の追加宣言は同じ環境変数から読むので、GATE_NAME へは複製せず、先頭語だけを
# 候補フィルタへ渡す（正確な起動判定は共有検出器。下の関数の注記を参照）。
#
# 止めるのは検出器が出す 5 タグすべてである。いずれも OBS-003 の同じクラス
# （「赤い結果が緑として観測される」）で、タグを選り分けること自体が検出器の判定を
# この hook 側で再決定することになる:
#   gate-exit-swallowed  ゲート起動を含む行が診断・出力整形で終端している。起動した
#                        プロセスの rc がゲートのものでなくなり、それを読む外側
#                        （background 完了通知・CI ステップ）が偽の緑を**断定**する
#   gate-exit-dropped    ゲート起動の**後続の行**が rc を伝播させずに終端している
#                        （`<ゲート> > log 2>&1`⏎`rc=$?`⏎`echo "EXIT=$rc"` — 推奨形から
#                        `exit $rc` の 1 語を落とした形。区切り子が改行なので上のタグには
#                        載らなかった。Issue `#1748`、実測 2026-09-18: failed=1 の赤を
#                        「exit code 0」と通知した）
#   pipe-exit-read       出力整形フィルタで終わるパイプラインの直後で `$?` を読んでいる
#                        （`cmd | tail -20; echo "EXIT=$?"` は tail の rc を読む）
#   pipestatus           `PIPESTATUS` を参照している（zsh では空へ展開されて機能しない）
#   pipe-and-chain       `&&` の左辺が tail / tee で終わるパイプラインになっている
#                        （`check --strict 2>&1 | tail -4 && push` は tail の rc で短絡するので、
#                        検査が失敗しても push へ進む。Issue `#2593`、導入先で実測）。同じ入力の
#                        中で先に `set -o pipefail` を宣言した形は止めない（判定は検出器）
#
# ## 誤検出の面（実測してから決めた）
#
# 検出器は**単一引用符とコメントを伏せてから**判定するので、単一引用符の散文に同じ綴りが
# 現れるだけのコマンドは当たらない。二重引用符の中は扱いが分かれる — 区切り子や
# コマンド名は伏せられるが、`$?` と `PIPESTATUS` は**実際に展開されるため判定対象に
# 残す**設計になっている（検出器の `mask` の該当コメント）。同じ近似分割を写経している
# 兄弟ガード（クォート状態を追跡しない `gsub(/&&|\|\||;|\|/, "\n")` の写し。実数は
# `grep -l` で数える）が抱える「散文中の綴りで誤 deny」クラスは、そのぶん構造的に小さい。
#
# 実測（2026-09-16。エージェントが日常的に組み立てる 35 形へ当てた）:
#   素通しした形  `git commit -m "docs: <ゲート> > log; echo rc=$? を直す"`
#                 `gh pr comment 1 --body "… は誤り"`（二重引用符の中の区切り子・コマンド名）
#                 `sed -i "" "s|<ゲート> > log 2>&1; echo done|x|" f.md`
#                 `git add <ゲート>` / `chmod +x <ゲート>` / `git diff -- <ゲート>`
#                 （引数として触るだけで実行しない形）
#                 `<ゲート> > log 2>&1`（単体起動）
#                 `<ゲート> > log 2>&1 && echo OK`（`&&` は短絡するので rc が残る）
#                 `<ゲート> > log 2>&1; rc=$?; echo "EXIT=$rc"; exit $rc`（推奨形）
#                 `printf %s x | bash "$0" >/dev/null 2>&1 || rc=$?`（入力供給パイプ）
#                 `git log --oneline -20 | head -5` / `git ls-files | wc -l`（`$?` を読まない）
#   止めた形      `<ゲート> > log 2>&1; echo "run-all rc=$?"`（実測された事故そのもの）
#                 `<ゲート> 2>&1 | tail -20` / `… || true` / `… ; exit 0`
#                 `npm test 2>&1 | tail -20; echo "EXIT=$?"`
#                 `npm test | tee log; echo "${PIPESTATUS[0]}"`
#
# 誤検出しうると分かっている形は 2 つで、どちらも検出器の規則どおりなので除外を足さない
# （抜け道で 1 手で通る）:
#   - `cat file | wc -l; rc=$?`（フィルタ終端の rc を読んでいる）
#   - `git commit -m "fix: ${PIPESTATUS[0]} の参照をやめる"`（**二重**引用符の中の
#     `PIPESTATUS`。実際のシェルでも展開されるので、散文のつもりなら単一引用符が正しい。
#     実測: 単一引用符版は素通しする）
#
# **heredoc 本文だけは落とす。** 実測（2026-09-16）: PR 本文へ Test Plan を書く
# `gh pr create --body "$(cat <<'EOF' … EOF)"` の本文に同型の綴りが入ると deny になった。
# 本文は実行されるコマンドではなくデータなので、走査の前に落とす。落とす処理は
# 共有ヘルパ `tests/lib/heredoc-strip.sh`（兄弟ガード 4 本と同じ正本。未終端は rc 3、
# awk 失敗は非 0 で返す契約。下記「未終端 heredoc」）。
#
# ## fail-closed にする面と、fail-open のままにする面
#
# 兄弟ガードは全面 fail-open だが、本 hook は**判定できないときに deny する**。理由:
# この hook が守るのは「判定不能を緑と読むな」という規律そのもので、判定できないときに
# 黙って通すと、守ろうとしている失敗（根拠の無い緑）を守り手が実演することになる。
#
# fail-closed へ倒す面:
#   - 検出器のファイルが無い / 読めない / source に失敗する / `exit_code_scan` が無い
#   - 検出器の走査（awk）が非 0 で終わる
#   - heredoc 除去の awk が非 0 で終わる（awk 不在・破損。**この経路を fail-open に
#     しておくと、前処理と検出器が同じ awk に依存しているせいで上の「走査が失敗」側へ
#     実環境では到達できない** — セルフレビューが `PATH` から awk を外して実測した）
#   - `jq` のフィルタ実行が usage(2) / compile(3) で失敗する（フィルタ式を壊した場合。
#     入力が JSON でない rc=5 だけは従来どおり fail-open）
#   - 検出器が違反を報告したのに、その出力を `開始行:タグ:論理行` として解釈できない
#
# fail-closed の面は**候補コマンドに限る**。生の入力に検出器が当たりうる綴り
# （`$?` / `PIPESTATUS` / `$GATE_NAME` / `|` の後ろの `&&`）が 1 つも無ければ、検出器を読む前に無音で通す。
# こうしないと検出器が壊れた瞬間に**すべての** Bash 呼び出しが止まり、復旧作業そのものが
# できなくなる。
#
# `jq` 自体の不在は fail-open のまま（兄弟ガードと同じ）。jq が無いとコマンド本文を
# 取り出せず、候補かどうかすら決められないので、そこを fail-closed にすると全 Bash
# 呼び出しの deny になる。1 クラスの偽の緑と引き換えに作業全体を止める取引はしない。
#
# ## 出力チャネル
#
# PreToolUse の additionalContext は書き換え通知に使う。systemMessage は利用者向けで
# エージェントのコンテキストには入らないため、未解決の違反は deny で返す（`guard-background-cwd.sh` がこの非対称を実測で確認し deny へ寄せた経緯を
# 持つ）。未解決の違反は `permissionDecision: "deny"` の理由文で復旧方法を返す。
#
# **その JSON を組み立てる `jq` が失敗したら、黙って許可に落ちない。** stdout が空の
# exit 0 は「異議なし」と同義で、判定不能を緑と読む形そのものになる。PreToolUse には
# もう 1 本のブロック経路（exit 2 + stderr がエージェントへ渡る）があるので、そちらへ
# 落とす。兄弟ガードは全面 fail-open なので同じ状況で失うのは警告 1 本だが、本 hook は
# 契約そのものが反転する。
#
# 抜け道は deny の本文で必ず案内する（案内の無い deny は詰まりになる）:
#   - **コマンドの先頭**に環境代入 `FF_EXIT_CODE_ACK=1` を付ける（先頭に限る。
#     文字列としてコマンド中に現れるだけでは無効）
#   - ガードごと止めるなら環境変数 `FF_DEV_TOOLKIT_SKIP=exit-code`
#
# ## 既知の限界（取りこぼす形。fail-open 側）
#
# いずれも検出器側の判定規則そのもので、ここで上書きすると case 35 の回帰と割れる。
# 塞ぐなら検出器を直す（別 Issue）。
#
#   - **末尾が裸の `&` で終わる形**（`<ゲート> > log 2>&1 &`。後続の区間が無い）: 区切り子
#     としては見るが、空の末尾区間は「診断で終端」ではないので当たらない。`& echo started` /
#     `{ … }; echo done` / `( … ); echo done` / `; FOO=1 echo done` は Issue `#1683` で検出器側を
#     直し、当たるようになった
#   - **末尾 `&` の background 起動の後で `wait` を読まない形**（`<ゲート> > log 2>&1 &`⏎
#     `echo started`）: rc は `$?` ではなく `wait` が運ぶので、検出器は末尾 `&` の行から
#     持ち越しを追わない（`wait $pid; rc=$?` の正当な形を止めないため）
#   - （解消済み）改行で区切った 2 行目以降: `<ゲート> > log 2>&1`⏎`echo done` と
#     `…`⏎`rc=$?`⏎`echo "EXIT=$rc"` は Issue `#1748` で検出器が論理行をまたいで rc の
#     持ち越しを追うようになり、`gate-exit-dropped` で当たる。`pipe-exit-read` は
#     以前から行をまたぐ（`prev_pipe` を空行・コメント行を挟んでも保持する）
#   - 変数展開・コマンド置換の中で組み立てられる綴り（`$CMD > log; echo $?`）
#   - heredoc 本文に書かれた形（データとして落とす。上記）
#
# ASDD ゲートが「検証不能」を返す環境（`.asdd/config.json` があり node が無い・設定を
# 読めない）は、以前はここに挙がる穴だった。共有ヘルパの rc 契約（0=有効 / 3=無効 /
# それ以外=検証不能）を読む形へ改め、候補コマンドに限り fail-closed へ倒す（Issue `#1684`）。
#
# ## 未終端 heredoc
#
# heredoc の検出は生の行に対する近似正規表現なので、引用符の中・算術式の中の `<<WORD`
# でも heredoc モードに入る。区切り子が現れないまま入力が終わると、以降の行が丸ごと
# 落ちて**検出すべきコマンドが無音で素通しする**（実測:
# `git commit -m "refactor: a << B ordering"`⏎`<ゲート> > log 2>&1; echo "rc=$?"`）。
# 未終端はヘルパが rc 3 で検出し、そのときは heredoc 除去**前**の生コマンド（ヘルパが
# 返す）を走査する。実行可能なコマンドの heredoc は必ず終端するので、未終端 = `<<` の
# 誤検出とみなせる。ヘルパ自体が読めない・awk が失敗した回は候補コマンドを止める
# （fail-closed。前処理と検出器が同じ awk に依存するため、ここを fail-open にすると
# 検出器側の fail-closed 分岐へ実環境では到達できない）。
#
# 設計原則:
#   - 互換性: bash 3.2（stock macOS）互換。連想配列・readarray・=~ は使わない
#
# 環境変数:
#   FF_DEV_TOOLKIT_SKIP=exit-code  このガードを無効化する
#   FF_EXIT_CODE_GUARD_GATES  導入先の追加ゲート。改行区切りの literal command prefix。
#     hook プロセスの環境に export する。形式と照合契約は検出器ヘッダが正本。

# set -e / set -u は使わない（判定の途中終了を自前で扱うため）。

# stdin は bash 組み込みの read で読み切る（外部コマンドに依存しない）。`cat` だと PATH が
# 空・壊れた環境で command not found → stdin 未読のまま exit 0 となり、書き手（ホスト /
# テストの printf）が EPIPE / SIGPIPE を受ける。-d '' は EOF で非 0 を返すが input には
# 内容が入っている。
input=""
IFS= read -r -d '' input || true

# ASDD ゲートはこの drain より後に置く（ゲートの早期終了は exit 0 なので、先頭へ置くと
# stdin 未読のまま抜ける経路ができ、上の drain が守っている EPIPE / SIGPIPE が漏れる）。
# ASDD 2.0: disabled optional hooks do not prompt, block, or mutate.
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
# rc を読む（`|| exit 0` にしない）。共有ヘルパの契約は 0=有効 / 3=無効 / それ以外=検証不能。
# 無効は従来どおり無音で通す。検証不能は「判定できない」なので、候補コマンドに限り下で
# fail-closed へ倒す（非候補は前置フィルタで無音 exit 0 のまま。Issue `#1684`）。
asdd_hook_enabled hooks
asdd_rc=$?
asdd_unverifiable=0
case "$asdd_rc" in
  0) : ;;
  3) exit 0 ;;
  *) asdd_unverifiable=1 ;;
esac

# opt-out も stdin を読み切ってから抜ける。
# 宣言の判定は共通関数 scripts/lib/l4-declarations.sh（ADR-087）。読めないときは止めない側に倒す。
# shellcheck source=../scripts/lib/l4-declarations.sh
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'exit-code'; then exit 0; fi

# 検出器のゲート名簿の綴り（検出器の is_named_gate と一致させること。上記「名簿の綴りだけは
# 複製している」を参照。verify.sh が静的に照合する）。
GATE_NAME='run-all.sh'

# 入力の全文に ${s//x/y} を使わない。bash 3.2 は一致のたびに残りの全体を調べ直すので、所要が長さの 3 乗で伸び、
# 64 KB の HTML を書くコマンドで 40 秒を超えて、集約入口に検査の途中で打ち切られる（Issue `#3315`）。区切り文字での
# 分割と結合は長さに比例し、外部コマンドも要らない。下の 2 つは、対応する置換と同じ文字列を返す。

# <文字列> <区切り文字の並び> <つなぎ（0〜1 文字）> → _ff_joined。区切り文字を 1 つずつ、つなぎへ置き換える。
# 区切りに空白・タブを渡すと、続いた並びを 1 つにまとめる（前後の空白を落としてから呼ぶ）。
join_fields() {
  local IFS="$2" text="$1" joiner="$3" ends=""
  # 分割は末尾の区切りを 1 つ落とすので、つなぎで補う。
  case "$text" in *["$2"]) ends="$joiner" ;; esac
  set -f
  # shellcheck disable=SC2086 # 分割が目的。glob は set -f で止めてある
  set -- $text
  set +f
  IFS="$joiner"
  _ff_joined="$*$ends"
}

# <文字列> <\ の直後の文字の並び> <置き換え先> → _ff_joined。「\ とその 1 文字」を置き換え先に替える。
replace_escapes() {
  local IFS='\' text="$1" chars="$2" to="$3" ends="" field i=0
  local -a parts
  case "$text" in *'\') ends='\' ;; esac
  set -f
  # shellcheck disable=SC2086 # 分割が目的。glob は set -f で止めてある
  set -- $text
  set +f
  parts=("${1-}")
  shift
  for field in "$@"; do
    i=$((i + 1))
    case "$field" in
      ["$chars"]*) parts[$i]="$to${field#?}" ;;
      *) parts[$i]="\\$field" ;;
    esac
  done
  IFS=''
  _ff_joined="${parts[*]}$ends"
}

# 候補判定は full literal prefix と語境界だけを見る。shellの引用・wrapperの解釈は共有検出器へ残す。
consumer_gate_normalize() {
  local text="$1" trim=$' \t\r'
  text="${text#"${text%%[!$trim]*}"}"
  text="${text%"${text##*[!$trim]}"}"
  join_fields "$text" $' \t' ' '
  _ff_consumer_gate_text="$_ff_joined"
}

# raw JSONでは宣言の先頭語を粗く探すだけにする。Unicode/escapeの表記差はjqでの抽出後に扱う。
# backslashより前だけを見るのも過大近似。JSON本文を解析/正規化せず、実command側で絞る。
has_raw_consumer_gate_candidate() {
  local candidate remaining="${FF_EXIT_CODE_GUARD_GATES:-}" newline=$'\n' backslash='\'
  while [ -n "$remaining" ]; do
    case "$remaining" in
      *"$newline"*) candidate="${remaining%%"$newline"*}"; remaining="${remaining#*"$newline"}" ;;
      *) candidate="$remaining"; remaining='' ;;
    esac
    consumer_gate_normalize "$candidate"
    candidate="$_ff_consumer_gate_text"
    [ -n "$candidate" ] || continue
    # JSON Unicode escape では先頭語自体も字面から失われる。確定は抽出後の門へ残す。
    case "$1" in *'\u'*) return 0 ;; esac
    candidate="${candidate%% *}"
    candidate="${candidate%%"$backslash"*}"
    case "$1" in *"$candidate"*) return 0 ;; esac
  done
  return 1
}

has_consumer_gate_candidate() {
  local candidate remaining="${FF_EXIT_CODE_GUARD_GATES:-}" newline=$'\n' haystack='' ready=0
  local before=$' \n;|&(){}"' after=$' \n;|&(){}"<>'
  while [ -n "$remaining" ]; do
    case "$remaining" in
      *"$newline"*) candidate="${remaining%%"$newline"*}"; remaining="${remaining#*"$newline"}" ;;
      *) candidate="$remaining"; remaining='' ;;
    esac
    consumer_gate_normalize "$candidate"
    candidate="$_ff_consumer_gate_text"
    [ -n "$candidate" ] || continue
    if [ "$ready" -eq 0 ]; then
      consumer_gate_normalize "$1"
      haystack=" $_ff_consumer_gate_text "
      ready=1
    fi
    case "$haystack" in *["$before"]"$candidate"["$after"]*) return 0 ;; esac
  done
  return 1
}

# rg（ripgrep）の起動語の候補。語の一部（merge / args）には当てない。生の入力（JSON）にも
# コマンド本文にも同じ形で当てる（Issue `#2136`。判定本体は tests/lib/rg-stdin-scan.sh）。
# 生の入力では改行・タブの後ろの rg が `\nrg` / `\trg` と escape されて届くので、その形も前の区切りに数える。
rg_word_re='(^|[^A-Za-z0-9_.-]|\\[nrt])rg(\.[Ee][Xx][Ee])?([^A-Za-z0-9_.-]|$)'
rg_word_candidate() { [[ $1 =~ $rg_word_re ]]; }

# fail-fast でない git 書き込み連鎖の事前フィルタ（Issue `#2801`、本体は tests/lib/git-write-chain-scan.sh）。
# 注意: `merge` が `*rg*` に一致するため、raw フィルタの `*rg*` 枝でも必ずここを通す。
gwc_git_word_re='(^|[^A-Za-z0-9_.-])[Gg][Ii][Tt](\.[Ee][Xx][Ee])?([^A-Za-z0-9_.-]|$)'
gwc_subcmd_re='(^|[^A-Za-z0-9_.-])(add|commit|push|merge)([^A-Za-z0-9_.-]|$)'
gwc_norm_match() {
  local base="$1" require_subcmd="$2" s_strip s_slash
  join_fields "$base" '\' ''
  s_strip="$_ff_joined"
  join_fields "$base" '\' '/'
  s_slash="$_ff_joined"
  if ! [[ $s_strip =~ $gwc_git_word_re ]] && ! [[ $s_slash =~ $gwc_git_word_re ]]; then
    return 1
  fi
  [ "$require_subcmd" -eq 0 ] && return 0
  [[ $s_strip =~ $gwc_subcmd_re ]] || [[ $s_slash =~ $gwc_subcmd_re ]]
}

git_write_chain_raw_candidate() {
  case "$1" in
    *'\u'*|*"\$'"*) return 0 ;;
  esac
  replace_escapes "$1" ntr ' '
  join_fields "$_ff_joined" "'\"" ''
  gwc_norm_match "$_ff_joined" 1
}

git_write_chain_candidate() {
  case "$1" in
    *';'*|*"$nl"*|*'&'*|*'|'*|*'`'*|*'('*|*"\$'"*) : ;;
    *) return 1 ;;
  esac
  local s
  replace_escapes "$1" "$nl" ''
  join_fields "$_ff_joined" "'\"" ''
  s="$_ff_joined"
  case "$1" in
    *"\$'"*)
      gwc_norm_match "$s" 0 && return 0
      case "$1" in *'\x'*|*'\0'*|*'\1'*|*'\2'*|*'\3'*|*'\4'*|*'\5'*|*'\6'*|*'\7'*) return 0 ;; esac
      ;;
  esac
  gwc_norm_match "$s" 1
}

# 安価な前置フィルタ。ここを通らない入力は検出器を読まずに無音で通すので、
# fail-closed の面が全 Bash 呼び出しへ広がらない。
case "$input" in
  *'"Bash"'*) : ;;
  *) exit 0 ;;
esac
case "$input" in
  *'$?'*|*PIPESTATUS*|*"$GATE_NAME"*|*'|'*'&&'*|*'|'*'\u0026\u0026'*) : ;;
  *timeout*|*gtimeout*|*sleep*) : ;;
  *rg*) rg_word_candidate "$input" || git_write_chain_raw_candidate "$input" || has_raw_consumer_gate_candidate "$input" || exit 0 ;;
  *) git_write_chain_raw_candidate "$input" || has_raw_consumer_gate_candidate "$input" || exit 0 ;;
esac

# jq 自体の不在は fail-open（上の理由）。
command -v jq >/dev/null 2>&1 || exit 0

nl='
'

# ---- deny チャネル（以降のどの段階からでも呼べるよう、判定より前に定義する） --------

DETECTOR="${BASH_SOURCE[0]%/*}/../tests/lib/exit-code-guard.sh"
# 案内文に載せるパスから `hooks/../` を畳む。利用者が手で開くときに紛れるので、
# 兄弟ガードが TMPDIR の二重スラッシュを落としているのと同じ扱いにする。
# 読み込みには畳む前の値をそのまま使う（realpath に依存しない）。
DETECTOR_SHOWN="$DETECTOR"
case "$DETECTOR_SHOWN" in
  */hooks/../*) DETECTOR_SHOWN="${DETECTOR_SHOWN%%/hooks/../*}/${DETECTOR_SHOWN#*/hooks/../}" ;;
esac

# 停止文の共通形（末尾 3 行。scripts/lib/stop-block.sh / Issue `#2712`）。deny するときだけ読む。
# 読めないときは stop-block-unavailable の 3 行で止める（deny 自体は変えず、素通しにしない）。
STOP_BLOCK_LIB="${BASH_SOURCE[0]%/*}/../scripts/lib/stop-block.sh"

# deny の JSON を組み立てて出す。理由文の末尾へ停止文の 3 行を足す。jq が失敗したら**黙って許可に落ちない** —
# PreToolUse のもう 1 本のブロック経路（exit 2 + stderr）へ落とす（上記「出力チャネル」）。
deny() { # <reason> <rule-id> <正本> <理由 1 行> <次の一手>
  local out rc block="" reason
  # lib はサブシェルの中でだけ読む（lib の先頭の exit・set・trap・同名の関数や変数が hook 本体へ届かない）。
  # 何も出さずに終わった回（lib が途中で exit した・関数が無い）は下の stop-block-unavailable へ落ちる。
  # shellcheck source=../scripts/lib/stop-block.sh
  block="$([ -f "$STOP_BLOCK_LIB" ] && [ -r "$STOP_BLOCK_LIB" ] && . "$STOP_BLOCK_LIB" 2>/dev/null \
    && declare -F ff_stop_block >/dev/null 2>&1 && ff_stop_block ガード "${2-}" "${3-}" "${4-}" "${5-}")"
  if [ -z "$block" ]; then
    block="止めた層: ガード
止めた規則: stop-block-unavailable（scripts/lib/stop-block.sh）— 停止文の共通形を読み込めません（元の規則: ${2-}）
次の一手: ff-dev-toolkit を更新・再インストールして scripts/lib/stop-block.sh を復旧する"
  fi
  reason="$1
$block"
  out="$(jq -n --arg reason "$reason" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}' 2>/dev/null)"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
    # 停止文の 3 行が stderr の末尾に来るよう、診断行を先に出す。
    printf 'ff-dev-toolkit guard-exit-code: deny の JSON を組み立てられませんでした（jq rc=%s）。exit 2 でブロックします。\n' "$rc" >&2
    printf '%s\n' "$reason" >&2
    exit 2
  fi
  printf '%s\n' "$out"
  exit 0
}

deny_unavailable() { # <理由>
  deny "⚠️ ff-dev-toolkit guard（終了コードの誤読・握り潰し）: **判定不能**のため停止しました（$1）。
このコマンドは終了コードの扱いを検査する対象（\`\$?\` / \`PIPESTATUS\` / 全件ゲートの起動）に該当しますが、判定を完了できませんでした。
判定できないものを緑として通すと、このガードが止めようとしている失敗（根拠の無い緑）をガード自身が実演することになるため、ここは素通ししません。
検出器: ${DETECTOR_SHOWN}
次のいずれかで進めてください:
  1) 判定できる状態に戻す（検出器が読めない・awk / jq が壊れている場合はその環境を直す。配布物が壊れているならプラグインを再インストールする）
  2) このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_EXIT_CODE_ACK=1 を付けて再実行する
  3) ガードごと止める: 環境変数 FF_DEV_TOOLKIT_SKIP=exit-code を設定する" \
    exit-code-guard-unavailable tests/lib/exit-code-guard.sh \
    "終了コードの扱いを検査する対象の判定を完了できないため、判定不能として止めた" \
    "判定できる状態に戻す（プラグインを再インストールする）。このコマンドに限って通すなら先頭へ FF_EXIT_CODE_ACK=1 を付けて再実行する"
}

# ---- 入力の取り出し -------------------------------------------------------------

# 必要な 2 フィールドを 1 回の jq で取り出す。PreToolUse は全 Bash 呼び出しに乗るため
# jq の多重起動はそのまま体感コストになる。改行を含み得る `command` を最後に置いて
# 「残り全部」として拾う。
meta="$(printf '%s' "$input" | jq -r '
  (.tool_name // ""),
  (if (.tool_input.run_in_background // false) == true then "bg" else "fg" end),
  (.tool_input.command // "")' 2>/dev/null)"
jq_rc=$?
# rc=5 は「入力が JSON として読めない」= 設計上の fail-open。usage(2) / compile(3) は
# このフィルタ式を壊したときに出る値で、黙って通すと候補コマンド全件が静かに素通しになる。
if [ "$jq_rc" -ne 0 ]; then
  [ "$jq_rc" -eq 5 ] && exit 0
  deny_unavailable "コマンド本文を取り出せませんでした（jq rc=${jq_rc}）"
fi
# Windows の jq.exe は改行を \r\n で出す。`$(…)` が落とすのは末尾だけなので、値の区切りと
# command 内の改行に残る \r を落とす（落とさないと `Bash\r` が下の case に当たらず、
# ガードが黙って素通りする。Issue `#2017`）。
join_fields "$meta" $'\r' ''
meta="$_ff_joined"

run_bg=0
case "$meta" in
  Bash"$nl"bg"$nl"*) cmd="${meta#Bash"$nl"bg"$nl"}"; run_bg=1 ;;
  Bash"$nl"fg"$nl"*) cmd="${meta#Bash"$nl"fg"$nl"}" ;;
  *) exit 0 ;;
esac
[ -n "$cmd" ] || exit 0

# 抜け道: コマンドの**先頭**の環境代入だけを見る（先頭の空白は剥がす）。
ack_probe="$cmd"
while :; do
  case "$ack_probe" in
    " "*|"	"*|"$nl"*) ack_probe="${ack_probe#?}" ;;
    *) break ;;
  esac
done
# 待ちの承認は先頭に並ぶ代入のどれでもよい。until / while は代入前置を取れないので、
# 語末の ; は代入語の一部として剥がす（FF_UNBOUNDED_WAIT_ACK=1; until …）。
# 終了コードの承認は下の既存分岐のまま（最初の語だけ）で、待ちの検査より後に置く。
ff_ack_timeout=0
ff_ack_unbounded=0
ff_ack_rg=0
ff_ack_exit_code_stmt=0
ff_ack_rest="$ack_probe"
while [ -n "$ff_ack_rest" ]; do
  ff_ack_word="${ff_ack_rest%% *}"
  ff_ack_word="${ff_ack_word%%	*}"
  ff_ack_word="${ff_ack_word%%"$nl"*}"
  case "$ff_ack_word" in
    [A-Za-z_]*=*\;*)
      case "$ff_ack_word" in
        *[\'\"\$\\]*) : ;;
        *) ff_ack_word="${ff_ack_word%%;*};" ;;
      esac
      ;;
  esac
  ff_ack_bare="$ff_ack_word"
  case "$ff_ack_bare" in
    *\;)
      ff_ack_bare="${ff_ack_bare%;}"
      if [ "$ff_ack_bare" = FF_EXIT_CODE_ACK=1 ]; then
        ff_ack_exit_code_stmt=1
      fi
      ;;
    FF_EXIT_CODE_ACK=1)
      ff_ack_tail="${ff_ack_rest#"$ff_ack_word"}"
      while :; do
        case "$ff_ack_tail" in
          " "*|"	"*) ff_ack_tail="${ff_ack_tail#?}" ;;
          *) break ;;
        esac
      done
      case "$ff_ack_tail" in
        ''|"$nl"*) ff_ack_exit_code_stmt=1 ;;
      esac
      ;;
  esac
  case "$ff_ack_bare" in
    FF_TIMEOUT_ACK=1) ff_ack_timeout=1 ;;
    FF_UNBOUNDED_WAIT_ACK=1) ff_ack_unbounded=1 ;;
    FF_RG_STDIN_ACK=1) ff_ack_rg=1 ;;
    [A-Za-z_]*=*) : ;;
    *) break ;;
  esac
  [ "$ff_ack_word" = "$ff_ack_rest" ] && break
  ff_ack_rest="${ff_ack_rest#"$ff_ack_word"}"
  while :; do
    case "$ff_ack_rest" in
      " "*|"	"*|"$nl"*) ff_ack_rest="${ff_ack_rest#?}" ;;
      *) break ;;
    esac
  done
done
# ヘルパが無いコピーは待ちを見ない（終了コードの検査はそのまま続く）。
WAIT_LIB="${BASH_SOURCE[0]%/*}/../tests/lib/wait-bounds.sh"
if [ -r "$WAIT_LIB" ]; then
  # shellcheck source=../tests/lib/wait-bounds.sh
  . "$WAIT_LIB" 2>/dev/null || true
fi
if [ "$(type -t ff_wait_bounds_reason 2>/dev/null)" = function ]; then
  wait_rc=0
  wait_reason="$(ff_wait_bounds_reason "$cmd" "$run_bg" "$ff_ack_timeout" "$ff_ack_unbounded" 2>/dev/null)" || wait_rc=$?
  if [ "$wait_rc" -ne 0 ]; then
    case "$cmd" in
      *timeout*|*gtimeout*|*sleep*)
        deny_unavailable "待ちの上限を判定できませんでした（rc=${wait_rc}）" ;;
    esac
  elif [ -n "$wait_reason" ]; then
    case "$wait_reason" in
      *FF_UNBOUNDED_WAIT_ACK=1*)
        deny "$wait_reason" wait-bounds tests/lib/wait-bounds.sh "背景実行の待ちに上限が無い" \
          "待ちを回数の上限付きのループへ書き換えて再実行する（意図した待ちなら直前の文として FF_UNBOUNDED_WAIT_ACK=1; を置く）" ;;
      *)
        deny "$wait_reason" wait-bounds tests/lib/wait-bounds.sh "上限付きの待ちに使うコマンドがこの環境に無い" \
          "理由文の書き換え案（perl が上限の秒で子ごと止める 1 行）へ直して再実行する（意図した形ならコマンドの先頭へ FF_TIMEOUT_ACK=1 を付ける）" ;;
    esac
  fi
fi
unset wait_reason wait_rc
# 検索パスの無い rg は非 TTY の標準入力を読み続けて無言で止まる（Issue `#2136`）。判定本体は
# tests/lib/rg-stdin-scan.sh。rg の起動語を含む呼び出しに限り、ヘルパの不在・走査の失敗・未終端は
# 判定不能として止める（素通しすると、止めようとしている無言の待ちを通す）。
rg_unavailable() { # <理由>
  deny "⚠️ ff-dev-toolkit guard（rg の標準入力待ち）: **判定不能**のため停止しました（$1）。
このコマンドは rg（ripgrep）の起動を含む候補ですが、検索パスの有無を判定できませんでした。
次のいずれかで進めてください:
  1) rg に検索パスを明示する（rg <パターン> .）か、標準入力を閉じる（rg <パターン> </dev/null）
  2) このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_RG_STDIN_ACK=1 を付けて再実行する
  3) ガードごと止める: 環境変数 FF_DEV_TOOLKIT_SKIP=exit-code を設定する" \
    rg-stdin-unavailable tests/lib/rg-stdin-scan.sh \
    "rg の検索パスの有無を判定できないため、判定不能として止めた" \
    "rg に検索パスを明示する（rg <パターン> .）か標準入力を閉じる（rg <パターン> </dev/null）。このコマンドに限って通すなら先頭へ FF_RG_STDIN_ACK=1 を付けて再実行する"
}
if [ "$ff_ack_rg" -ne 1 ] && rg_word_candidate "$cmd"; then
  RG_LIB="${BASH_SOURCE[0]%/*}/../tests/lib/rg-stdin-scan.sh"
  [ -f "$RG_LIB" ] && [ -r "$RG_LIB" ] || rg_unavailable "判定ヘルパのファイルが無いか読めません（tests/lib/rg-stdin-scan.sh）"
  # shellcheck source=../tests/lib/rg-stdin-scan.sh
  . "$RG_LIB" 2>/dev/null || rg_unavailable "判定ヘルパの読み込みに失敗しました"
  [ "$(type -t ff_rg_stdin_hits 2>/dev/null)" = function ] || rg_unavailable "判定ヘルパに ff_rg_stdin_hits がありません"
  rg_rc=0
  rg_hits="$(ff_rg_stdin_hits "$cmd")" || rg_rc=$?
  case "$rg_rc" in
    0) : ;;
    4) rg_unavailable "引用・展開・heredoc が閉じないまま入力が終わったため、走査を完了できません" ;;
    *) rg_unavailable "判定ヘルパの走査が失敗しました（rc=${rg_rc}）" ;;
  esac
  if [ -n "$rg_hits" ]; then
    rg_first="${rg_hits%%"$nl"*}"
    deny "⚠️ ff-dev-toolkit guard（rg の標準入力待ち）: 検索パスの無い rg（\`${rg_first}\`）は、標準入力が端末でないとき cwd ではなく**標準入力**を検索します。Bash ツールの標準入力は端末でなく EOF も来ないので、出力の無いまま待ち続け、timeout（既定 120 秒）で background へ移されます（実測: 検索パスの無い rg は timeout まで返らず、検索パスか </dev/null を付けると即座に終わる。導入先の観測台帳 OBS-028）。
次のどちらかへ書き換えて再実行してください:
  ${rg_first} .            （cwd を検索する。検索パスを明示する）
  ${rg_first} </dev/null   （標準入力を閉じる）
パイプの受け側（cmd | rg …）・標準入力のリダイレクト（< file / <<< … / heredoc）・--files / --type-list / --version は止めません。
このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_RG_STDIN_ACK=1 を付けて再実行する" \
      rg-stdin tests/lib/rg-stdin-scan.sh "検索パスの無い rg が標準入力を待ち続ける形を検出した" \
      "rg に検索パスを明示する（${rg_first} .）か標準入力を閉じる（${rg_first} </dev/null）。意図した形ならコマンドの先頭へ FF_RG_STDIN_ACK=1 を付けて再実行する"
  fi
  unset rg_hits rg_rc rg_first
fi
case "$ack_probe" in
  'FF_EXIT_CODE_ACK=1 '*|'FF_EXIT_CODE_ACK=1	'*) exit 0 ;;
esac
[ "$ff_ack_exit_code_stmt" -ne 1 ] || exit 0

# ---- fail-fast でない git 書き込み連鎖（Issue `#2801`、OBS-104）------------------
gwc_unavailable() { # <理由>
  deny "⚠️ ff-dev-toolkit guard（git 書き込み連鎖）: **判定不能**のため停止しました（$1）。
このコマンドは複数の git 書き込み（または事前の比較コマンド＋git 書き込み）を繋ぐ候補ですが、fail-fast 性を判定できませんでした。
次のいずれかで進めてください:
  1) コマンド間を \`&&\` で繋ぐか、スクリプト先頭へ \`set -e\` を置いて書き直す
  2) このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_EXIT_CODE_ACK=1 を付けて再実行する
  3) ガードごと止める: 環境変数 FF_DEV_TOOLKIT_SKIP=exit-code を設定する" \
    git-write-chain-unavailable tests/lib/git-write-chain-scan.sh \
    "git 書き込み連鎖の fail-fast 性を判定できないため、判定不能として止めた" \
    "コマンド間を && で繋ぐか先頭へ set -e を置いて再実行する（意図した形ならコマンドの先頭へ FF_EXIT_CODE_ACK=1 を付ける）"
}
if [ "$ff_ack_exit_code_stmt" -ne 1 ] && git_write_chain_candidate "$cmd"; then
  if [ "$asdd_unverifiable" -eq 1 ]; then
    deny_unavailable "ASDD 設定を検証できません（asdd_hook_enabled rc=${asdd_rc}。.asdd/config.json があるのに node が無い・設定を読めない等）"
  fi
  GWC_LIB="${BASH_SOURCE[0]%/*}/../tests/lib/git-write-chain-scan.sh"
  [ -f "$GWC_LIB" ] && [ -r "$GWC_LIB" ] || gwc_unavailable "判定ヘルパのファイルが無いか読めません（tests/lib/git-write-chain-scan.sh）"
  # shellcheck source=../tests/lib/git-write-chain-scan.sh
  . "$GWC_LIB" 2>/dev/null || gwc_unavailable "判定ヘルパの読み込みに失敗しました"
  [ "$(type -t ff_git_write_chain_scan 2>/dev/null)" = "function" ] || gwc_unavailable "判定ヘルパに ff_git_write_chain_scan がありません"
  gwc_rc=0
  gwc_hits="$(ff_git_write_chain_scan "$cmd")" || gwc_rc=$?
  case "$gwc_rc" in
    0) : ;;
    4) gwc_unavailable "引用・展開・heredoc・括弧が閉じないまま入力が終わったため、走査を完了できません" ;;
    *) gwc_unavailable "判定ヘルパの走査が失敗しました（rc=${gwc_rc}）" ;;
  esac
  if [ -n "$gwc_hits" ]; then
    gwc_also_ec=0
    case "$cmd" in
      *'$?'*|*PIPESTATUS*|*"$GATE_NAME"*|*'|'*'&&'*) gwc_also_ec=1 ;;
      *) has_consumer_gate_candidate "$cmd" && gwc_also_ec=1 ;;
    esac
    if [ "$gwc_also_ec" -eq 0 ] \
      && [ "${CLAUDECODE:-}" = 1 ] && [ -n "${CLAUDE_PROJECT_DIR:-}" ] \
      && [ -z "${GROK_PLUGIN_ROOT:-}" ] \
      && printf '%s' "$input" | jq -e '.hook_event_name == "PreToolUse" and ((has("model") | not) or ((.context_window | type) == "object" and (has("turn_id") | not))) and ((.tool_input.command // "") | contains("\r") | not)' >/dev/null 2>&1 \
      && [ "$(type -t ff_git_write_chain_rewrite 2>/dev/null)" = "function" ]; then
      gwc_rewritten="$(ff_git_write_chain_rewrite "$cmd")" || gwc_rewritten=""
      if [ -n "$gwc_rewritten" ] && [ -r "${BASH_SOURCE[0]%/*}/guard-zsh-glob.sh" ]; then
        case "$input" in
          *'$'*|*'='*|*'*'*|*'?'*|*'['*)
            gwc_zsh_probe="$(printf '%s' "$input" | jq -c 'del(.session_id)' 2>/dev/null | FF_BASH_HOOKS_NOTICE_LOG='' bash "${BASH_SOURCE[0]%/*}/guard-zsh-glob.sh" 2>/dev/null)" || gwc_zsh_probe=""
            if [ -n "$gwc_zsh_probe" ] && printf '%s' "$gwc_zsh_probe" | jq -e '.hookSpecificOutput | type == "object" and has("updatedInput")' >/dev/null 2>&1; then
              gwc_rewritten=""
            fi
            unset gwc_zsh_probe
            ;;
        esac
      fi
      if [ -n "$gwc_rewritten" ]; then
        printf '%s' "$input" | jq --arg command "$gwc_rewritten" \
          '{hookSpecificOutput: {hookEventName: "PreToolUse", updatedInput: (.tool_input + {command: $command}), additionalContext: "終了コードガード（git 書き込み連鎖）: fail-fast でない git 書き込み連鎖の先頭へ set -e; を付け、前段が非 0 で失敗した時点で後続の commit / push 等を止める書き換え候補を作成しました。採用・実行は再検査と通常の権限判定に従います。"}}' || gwc_unavailable '書き換え JSON を組み立てられません'
        exit 0
      fi
    fi
    gwc_first_line="${gwc_hits%%"$nl"*}"
    IFS=$'\t' read -r gwc_h_tag gwc_h_ln gwc_h_pair _ gwc_h_ex <<< "$gwc_first_line"
    [ "$gwc_h_tag" = H ] && [ -n "${gwc_h_pair:-}" ] || gwc_unavailable "判定ヘルパの出力形式を解釈できませんでした"
    gwc_reason="⚠️ ff-dev-toolkit guard（git 書き込み連鎖）: fail-fast でない連なり（\`${gwc_h_pair}\`、${gwc_h_ln} 行目付近: \`${gwc_h_ex}\`）を検出しました。
\`;\` や改行だけで繋ぐと、前段（\`git add\` の失敗 / 事前検証 \`cmp\` の不一致 / \`commit-msg\` hook による \`git commit\` 拒否など）が非 0 で終わっても後段がそのまま走り、部分ステージでのコミットや空ブランチの \`push\` を起こします（導入先 OBS-104）。
次のいずれかへ書き換えて再実行してください:
  git add … && git commit … && git push …   （\`&&\` で失敗を短絡する）
  set -e; git add …; git commit …             （\`set -e\` で非 0 終了時に中断する）
  if git add …; then git commit …; fi       （\`if\` / \`\$?\` で成否を明示的に分岐する）
判定の正本は tests/lib/git-write-chain-scan.sh で、この hook は判定規則を複製しません。
どうしてもこの形で実行する必要がある場合:
  1) このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_EXIT_CODE_ACK=1 を付けて再実行する（括弧や複合文が先頭なら FF_EXIT_CODE_ACK=1; を置く）
  2) ガードごと止める: 環境変数 FF_DEV_TOOLKIT_SKIP=exit-code を設定する"
    deny "$gwc_reason" git-write-chain tests/lib/git-write-chain-scan.sh \
      "fail-fast でない git 書き込みの連鎖（${gwc_h_pair}）を検出した" \
      "コマンド間を && で繋ぐか先頭に set -e を置いて再実行する（意図した形ならコマンドの先頭へ FF_EXIT_CODE_ACK=1 を付ける）"
  fi
  unset gwc_hits gwc_rc gwc_also_ec gwc_rewritten gwc_first_line gwc_h_tag gwc_h_ln gwc_h_pair gwc_h_ex gwc_reason
fi

# rawのcwd/transcriptだけに宣言があっても停止しない。実commandで対象を絞ってから故障を扱う。
case "$cmd" in
  *'$?'*|*PIPESTATUS*|*"$GATE_NAME"*|*'|'*'&&'*) : ;;
  *) has_consumer_gate_candidate "$cmd" || exit 0 ;;
esac

# ASDD ゲートが検証不能を返した回は、候補コマンド（前置フィルタ通過）に限りここで止める。
# 「機能無効」と同じ素通しに畳むと、このガードの fail-closed 契約と食い違う（Issue `#1684`）。
# ACK 抜け道の判定より後に置く — deny 文が案内する「先頭へ FF_EXIT_CODE_ACK=1」が効く位置。
if [ "$asdd_unverifiable" -eq 1 ]; then
  deny_unavailable "ASDD 設定を検証できません（asdd_hook_enabled rc=${asdd_rc}。.asdd/config.json があるのに node が無い・設定を読めない等）"
fi

# ---- heredoc 本文を走査対象から落とす ------------------------------------------
# heredoc 本文は実行されるコマンドではなくデータなので、`gh pr create --body "$(cat <<EOF
# … EOF)"` のような引用で停止すると、PR / Issue へ手順を書く操作がゲートに引っかかる。
# 判定は共有ヘルパ `tests/lib/heredoc-strip.sh`（正本はヘルパのヘッダ。未終端は rc 3 +
# 生コマンド、awk 失敗は非 0 で返す契約）。本 hook は fail-closed 側なので、ヘルパが
# 読めない・awk が失敗した回は候補コマンドを止める（下記）。
HEREDOC_HELPER="${BASH_SOURCE[0]%/*}/../tests/lib/heredoc-strip.sh"
[ -f "$HEREDOC_HELPER" ] && [ -r "$HEREDOC_HELPER" ] || deny_unavailable "heredoc 除去ヘルパのファイルが無いか読めません（${HEREDOC_HELPER}）"
# shellcheck source=../tests/lib/heredoc-strip.sh
. "$HEREDOC_HELPER" 2>/dev/null || deny_unavailable "heredoc 除去ヘルパの読み込みに失敗しました"
[ "$(type -t ff_heredoc_strip 2>/dev/null)" = "function" ] || deny_unavailable "heredoc 除去ヘルパに ff_heredoc_strip がありません"
code_only="$(ff_heredoc_strip "$cmd")"
awk_rc=$?
if [ "$awk_rc" -eq 3 ]; then
  # 未終端。ヘルパが heredoc 除去前の生コマンドを返しているので、行を捨てずに走査する
  # （上記「未終端 heredoc」）。
  :
elif [ "$awk_rc" -ne 0 ]; then
  # awk 不在（127）・破損。前処理と検出器が同じ awk に依存しているので、ここを
  # fail-open にすると検出器側の fail-closed 分岐へ実環境では到達できない。
  deny_unavailable "heredoc 除去（awk）が失敗しました（rc=${awk_rc}）"
fi
[ -n "$code_only" ] || exit 0

# 単語分割の書き換え（Issue `#2491`）が先頭へ付ける文は、実行されるコマンドには残る。
# 判定入力だけから、共有定義と先頭が一致する 1 つを外してから候補判定と検出器へ渡す
# （Issue `#2701`）。検出器へ setopt を前置きの形として足さない。定義が読めない・空・
# 先頭が一致しないときは外さない。外さないと、伝播している起動は止まる。1 行目で
# ゲートを起動して伝播を欠く起動は、検出器が起動と読めず素通しになる。
# 集約入口では外さない。外すと再検査が同じ文を重ね、書き換えを拒否する。
# 定義ファイルはサブシェルで読む。トップレベルの exit がこの hook を終わらせないため。
# 落とす区間は終了コードの根拠を含まない文面だけなので、根拠は残った区間で足りる。
ff_zsh_prefix_lib="${BASH_SOURCE[0]%/*}/../tests/lib/zsh-word-split-prefix.sh"
ff_zsh_prefix=""
if [ -r "$ff_zsh_prefix_lib" ]; then
  ff_zsh_prefix="$(
    unset FF_ZSH_WORD_SPLIT_PREFIX
    # shellcheck source=../tests/lib/zsh-word-split-prefix.sh
    . "$ff_zsh_prefix_lib" 2>/dev/null && printf '%s' "${FF_ZSH_WORD_SPLIT_PREFIX-}"
  )" || ff_zsh_prefix=""
fi
if [ -n "$ff_zsh_prefix" ] && [ "${code_only#"$ff_zsh_prefix"}" != "$code_only" ]; then
  code_only="${code_only#"$ff_zsh_prefix"}"
fi
[ -n "$code_only" ] || exit 0
unset ff_zsh_prefix ff_zsh_prefix_lib

# heredoc を落とした後にもう一度候補判定する（本文だけが綴りを持っていた入力を
# 検出器へ渡さない）。
case "$code_only" in
  *'$?'*|*PIPESTATUS*|*"$GATE_NAME"*|*'|'*'&&'*) : ;;
  *) has_consumer_gate_candidate "$code_only" || exit 0 ;;
esac

# ---- 判定（検出器の再利用） ----------------------------------------------------

[ -f "$DETECTOR" ] && [ -r "$DETECTOR" ] || deny_unavailable "検出器のファイルが無いか読めません"

# shellcheck source=../tests/lib/exit-code-guard.sh
. "$DETECTOR" 2>/dev/null || deny_unavailable "検出器の読み込みに失敗しました"
[ "$(type -t exit_code_scan 2>/dev/null)" = "function" ] || deny_unavailable "検出器に exit_code_scan がありません"

# 検出器は awk の非 0 を呼び出し側へ伝播させる契約なので、その rc を判定不能として扱う。
# 背景実行のときだけ名簿外の起動も主体にする。名前は FF_ にしない（公開面の契約変数ではない）。
# 前置きの行（代入・cd）を起動に数えない規則と、準備の行（heredoc でスクリプトを書く行・mkdir 等）
# の rc を次の行の起動へ引き継がせる規則も検出器側にある（Issue `#2672`。hook は判定を足さない）。
# ゲートの直後が `|| exit N`（N は 0 以外。256 の倍数を除く）だけの平坦な fail-fast の行を握り潰しと見ない規則、表示だけの行
# （git status / tail 等）を主体にしない規則、準備の行の rc を cd などの起動の無い行越しに引き継ぐ規則も
# 同じく検出器側（Issue `#2813`）。
if [ "$run_bg" = 1 ]; then
  export ff_exit_code_any_launch=1
else
  unset ff_exit_code_any_launch
fi
hits="$(printf '%s\n' "$code_only" | exit_code_scan 2>/dev/null)"
scan_rc=$?
unset ff_exit_code_any_launch
[ "$scan_rc" -eq 0 ] || deny_unavailable "検出器の走査が失敗しました（rc=${scan_rc}）"

[ -n "$hits" ] || exit 0

# 入力書き換えを確認した Claude hook 環境だけが対象。他ホストは従来の deny。
# 入力の形の見分け方（model だけで決めない理由）は hooks/guard-zsh-glob.sh の is_claude_code_host と同じ（Issue `#3323`）。
# allow を返さず、ホストの通常の権限判定を保つ。全tool_inputを複製する。
if [ "${CLAUDECODE:-}" = 1 ] && [ -n "${CLAUDE_PROJECT_DIR:-}" ] \
  && [ -z "${GROK_PLUGIN_ROOT:-}" ] \
  && printf '%s' "$input" | jq -e '.hook_event_name == "PreToolUse" and ((has("model") | not) or ((.context_window | type) == "object" and (has("turn_id") | not)))' >/dev/null 2>&1; then
  rewrite_helper="${BASH_SOURCE[0]%/*}/../tests/lib/exit-code-rewrite.sh"
  if [ -r "$rewrite_helper" ] && source "$rewrite_helper" \
    && [ "$(type -t ff_exit_code_rewrite)" = function ]; then
    rewritten="$(ff_exit_code_rewrite "$cmd")" || rewritten=""
    if [ -n "$rewritten" ]; then
      printf '%s' "$input" | jq --arg command "$rewritten" \
        '{hookSpecificOutput: {hookEventName: "PreToolUse", updatedInput: (.tool_input + {command: $command}), additionalContext: "終了コードガード: 出力をシェル変数へ受け（&& で後続を繋ぐ形では、先頭の cd <絶対パス> && をそのまま残す）、測定コマンドの終了コードを終了判定と後続コマンドの条件に使う書き換え候補を作成しました。採用・実行は再検査と通常の権限判定に従います。"}}' || deny_unavailable '書き換え JSON を組み立てられません'
      exit 0
    fi
  fi
fi

# ---- deny 本文の組み立て（実値で案内する） -------------------------------------

# 出力は「開始行:タグ:論理行」。タグごとに最初の 1 件だけを実値として載せる
# （同じ形が複数当たっても、直す手は同じなので列挙しない）。
first_tag=""
first_line=""
tags=""
while IFS= read -r hit; do
  [ -n "$hit" ] || continue
  rest="${hit#*:}"      # タグ以降
  tag="${rest%%:*}"
  body="${rest#*:}"
  case " $tags " in
    *" $tag "*) continue ;;
  esac
  tags="$tags $tag"
  if [ -z "$first_tag" ]; then
    first_tag="$tag"
    first_line="$body"
  fi
done <<EOF
$hits
EOF

# 違反は報告されているのに形式が読めない = 判定が出ている唯一の地点での解釈不能。
# ここを素通しにすると、検出器の出力形式が変わった日にガードが静かに全件許可へ退行する。
[ -n "$first_tag" ] || deny_unavailable "検出器の出力を解釈できませんでした（期待する形式: 開始行:タグ:論理行）"

# 伝播させる形の提案。**曖昧なら実値の案を出さない** — セルフレビューで
# `cd /repo && <ゲート> …; echo done` の案内からゲートが消える（`cd /repo` だけになる）
# 形と、引用符の中の `;` で切れて構文が壊れる形が実測された。案内どおり再実行すると
# 別のことをする案内は、案内が無いより悪い。
#
# 実値の案を出す条件（すべて満たすときだけ）:
#   1. 成否を落とす区切り（`;` / `||`）がちょうど 1 個 — 位置が一意に決まる。
#      `gate-exit-dropped` は逆にちょうど 0 個 — 検出行はゲート起動行そのもの（`<ゲート> > log 2>&1`）
#      で、直す場所は「その後ろの行」なので起動行を丸ごと案内できるが、区切りが在ればそれは
#      前置コマンドで、切り出すとゲートが案内から消える
#   2. パイプを含まない — ゲートがパイプのどの段にいるか分からないため切れない
#   3. 切り出した結果が `bash -n` を通る — 引用符の中で割れた形を捨てる
# ここはクォート状態を解釈しない素朴な切り出しで、**案内文の生成にだけ**使う
# （判定には一切使わない。判定は検出器が済ませてある）。
norm="${first_line//||/;}"
sep_n=0
sep_rest="$norm"
while :; do
  case "$sep_rest" in
    *";"*) sep_n=$((sep_n + 1)); sep_rest="${sep_rest#*;}" ;;
    *) break ;;
  esac
done
launch_ok=1
case "$first_tag" in
  # dropped の検出行はゲート起動行そのもの。区切りが在ればそれは前置コマンド（`cd x;` /
  # `true ||`）で、`%%;*` の切り出しはゲートを落として前置だけを案内する（grok-cli の指摘）
  gate-exit-dropped) [ "$sep_n" -eq 0 ] || launch_ok=0 ;;
  *) [ "$sep_n" -eq 1 ] || launch_ok=0 ;;
esac
case "$norm" in *"|"*) launch_ok=0 ;; esac
launch=""
if [ "$launch_ok" -eq 1 ]; then
  case "$first_line" in
    *";"*) launch="${first_line%%;*}" ;;
    *) launch="${first_line%%||*}" ;;
  esac
  while :; do
    case "$launch" in
      *" "|*"	") launch="${launch%?}" ;;
      *) break ;;
    esac
  done
  [ -n "$launch" ] || launch_ok=0
  if [ "$launch_ok" -eq 1 ]; then
    printf '%s\n' "$launch" | bash -n 2>/dev/null || launch_ok=0
  fi
fi

case "$first_tag" in
  gate-exit-swallowed)
    what="ゲートを起動する行が診断・出力整形で終端しているため、**このコマンドのプロセス終了コードがゲートのものになりません**。バックグラウンド実行の完了通知や CI ステップは、その 0 を「exit code 0」として**断定**で報告します（実測 2026-09-15: 実際は failed=2 の赤を「exit code 0」と通知した）。"
    ;;
  gate-exit-dropped)
    what="ゲートを起動した後の行が、その終了コードを伝播させずに終端しています。\`rc=\$?\` で受けても \`exit \$rc\` まで書かなければ、**このコマンドのプロセス終了コードは末尾の行のもの**になります。バックグラウンド実行の完了通知や CI ステップは、その 0 を「exit code 0」として**断定**で報告します（実測 2026-09-18: 実際は failed=1 の赤を「exit code 0」と通知した）。"
    ;;
  pipe-exit-read)
    what="出力整形フィルタ（head / tail / less / more / cat / tee / wc）で終わるパイプラインの直後で \`\$?\` を読んでいます。**読めるのはフィルタの終了コード**で、測りたいコマンドの成否は運ばれません（ACE-259-3）。"
    ;;
  pipestatus)
    what="\`PIPESTATUS\` を参照しています。**zsh では空へ展開されて機能しません**（このホストの既定シェルが zsh の場合、比較は常に成立しません）。"
    ;;
  pipe-and-chain)
    what="\`&&\` の左辺が tail / tee で終わるパイプラインです。**\`&&\` の短絡に使われるのは tail / tee の終了コード**なので、左辺のコマンドが失敗しても右辺（push・マージなど）へ進みます。"
    ;;
  *)
    what="終了コードの扱いが誤読・握り潰しの形になっています。"
    ;;
esac

pipefail_unsafe_re='[|][[:space:]]*(head|less|more)([[:space:]]|$)|grep[[:space:]]+(-[A-Za-z]*q|--quiet)'
file_form="  <測りたいコマンド> > <ログ> 2>&1
  rc=\$?; tail -4 <ログ>; [ \"\$rc\" -eq 0 ] && <次>"
if [ "$first_tag" = pipe-and-chain ]; then
  # 同じ行に途中で読むのをやめる段（head / less / more / grep -q）があると、pipefail の下では
  # その手前のコマンドが SIGPIPE（141）で落ち、後続が走らなくなる。そのときは pipefail を勧めない
  if [[ ! "$first_line" =~ $pipefail_unsafe_re ]] \
    && printf 'set -o pipefail; %s\n' "$first_line" | bash -n 2>/dev/null; then
    fix="  set -o pipefail; ${first_line}
（または左辺の出力をファイルへ受けて rc を保つ:
${file_form}）"
  else
    fix="${file_form}
（同じ行に head / less / more / grep -q の段があるため、set -o pipefail の前置は勧めません — 途中で読むのをやめる段の手前が SIGPIPE で落ちます）"
  fi
elif [ "$launch_ok" -eq 1 ]; then
  fix="  ${launch}
  rc=\$?; echo \"EXIT=\$rc\"; exit \$rc"
else
  fix="  <測りたいコマンド> > <ログ> 2>&1
  rc=\$?; echo \"EXIT=\$rc\"; exit \$rc
（パイプは外し、出力はファイルへ受けてから読むこと。上の検出行は切り出しが一意に決まらないため、実値の書き換え案は出していません）"
fi

reason="⚠️ ff-dev-toolkit guard（終了コードの誤読・握り潰し）: 検出タグ \`${first_tag}\`。
${what}
検出した形（実値）:
  ${first_line}
終了コードを伝播させる形へ書き換えてください:
${fix}
ポイント: 診断（\`echo\` / \`tail\`）は**出してよい**が、その後に \`exit \$rc\` まで書いて伝播させること。\`|| true\` / \`; exit 0\` / 末尾に \`| tail\` を足す形も同じ偽の緑になるので同じタグで止まります。\`&&\` は左辺がパイプで終わらないときだけ例外です（短絡するのでゲートが赤なら後続は走りません。左辺がパイプなら短絡に使われるのはパイプ終端の終了コードです）。
判定の正本は ${DETECTOR_SHOWN} で、この hook は判定を持ちません（走査面だけを足しています）。
どうしてもこの形で実行する必要がある場合:
  1) このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_EXIT_CODE_ACK=1 を付けて再実行する
  2) ガードごと止める: 環境変数 FF_DEV_TOOLKIT_SKIP=exit-code を設定する"

deny "$reason" exit-code-misread tests/lib/exit-code-guard.sh \
  "終了コードの誤読・握り潰しの形（検出タグ ${first_tag}）を検出した" \
  "測りたいコマンドの終了コードを伝播させる形へ書き換えて再実行する（意図した形ならコマンドの先頭へ FF_EXIT_CODE_ACK=1 を付ける）"
