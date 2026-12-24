#!/usr/bin/env bash
#
# レビューの **巡回カウンタ**（レビュー巡回の上限）。2 つの入口から source する共有ライブラリ:
#   - hooks/guard-review-in-flight.sh（Claude Code の PreToolUse。`hooks/../tests/lib/` から。
#     `review-write-scan.sh` と同じ配置で、hook 本体の行数を分割閾値の内側に保つため判定はここに置く）
#   - scripts/multi-agent.sh の review 本体（全ホスト共通の起動経路。`multi-review.sh` 経由も直接起動も
#     ここを通るので、plugin hook が発火しないホストでも同じ上限が効く）
#
# 目的: 同じブランチ（= 同じ PR）でレビューを何巡回したかを数え、上限（既定 2 巡）を超える巡の
# **起動**を止める。「2 巡目の fix の後にもう 1 巡回す」を散文の規範ではなく機械のゲートで止め、
# 残件を `/out-of-scope-issue` の bundle 統合へ流す案内を出す。
#
# Toolkit 以外の巡（Codex CLI・読み取り専用の通し読み・反証役）は、このファイルの記録にも
# 上限の母集団にも入れない。別置き場 `<git common dir>/ff-review-conducted/` を
# `scripts/record-conducted-review.sh` が HEAD ごとに 1 回書く。
#
# 記録の置き場: `<git common dir>/ff-review-rounds/<ブランチの鍵>.tsv`
#   （`git rev-parse --git-common-dir` の配下。worktree 間で共有されるので、実装と仕上げで
#   worktree が違っても数え直さない。レビュー出力先 `.review-results/` の外に置くのは、
#   凍結の復旧手順（レーン置き場の `rm -rf`）と `multi-agent.sh --fresh` の退避が出力先を
#   丸ごと動かしても巡の記録が消えないようにするため）
#
# 巡の数え方（1 巡 = 1 つの HEAD に対するレビュー起動のまとまり）:
#   - 起動時の HEAD（コミット SHA）を記録する。**記録済みの HEAD で起動した回は同じ巡**
#     （並列起動の 2 本目以降・`--resume`・委譲レビューのホスト側起動・部分再検証の再実行、
#     hook と multi-agent.sh の二重の判定は巡を増やさない）。記録に無い HEAD で起動した回が
#     次の巡になる。fix を commit してから起動するのが規定なので、「fix の後のレビュー」は
#     HEAD の変化で数えられる
#   - 数えるのはブランチ単位（`git symbolic-ref --short HEAD`）で、**異なる HEAD の個数**
#     （行数ではない。並列起動が同じ巡を 2 行書いても 1 巡）
#   - **PR 作成前のレビュー（実装途中の proactive な起動）も巡を消費する**。印で区別はしない。
#     使い切った後に PR のレビューを回す必要があれば、下の通過口で 1 巡ずつ通す
#   - **数えるのは現在の HEAD の系列の巡だけ**（Issue `#2094`）。記録された HEAD が現在の HEAD の
#     祖先でなければ（`git merge-base --is-ancestor` が rc 1）、その記録は巡に数えない。
#     rebase・amend などで履歴を作り直した後に、作り直す前の HEAD で回した巡が新しい系列の巡として
#     残り、作り直した系列の 1 回目の fix の再レビューを 3 巡目として止めないため。祖先関係にある
#     HEAD の巡は従来どおり数える（上限そのものは弱めない）。祖先判定が rc 1 以外で失敗した記録
#     （オブジェクトが無い・git が失敗した）は**数える側**（止める側）へ倒す。記録ファイルの行は
#     消さない（数えないだけ。系列を戻せば再び数える）
#
# 既定の契約（決定 A の改定 — Issue `#2227` / `#3081`）:
#   上限 2 巡を維持する（1〜2 巡目は従来どおり `<鍵>.tsv` に記録）。祖先関係にある HEAD の
#   3 巡目以降（通常のフルレビュー・未収束の fix ループ・`--continue-review` を使わない証跡の
#   取り直しを含む）はレビューの入口が rc=4 で止まる（このライブラリのゲート関数は 1 を返し、
#   multi-agent.sh が exit 4 で止める）。まず親が原因を診断し、合意済みの範囲で修正・検証する。
#   仕様判断と承認が要る操作だけを利用者に確認する。追加レビューの通過口は
#   FF_REVIEW_ROUND_ACK=1 の 1 巡ずつで、エージェントが自分の判断だけで使うものではない。
#   例外（収束済み証跡からの継続再レビュー免除、Issue `#3081`）:
#   3 巡目以降で `--continue-review <親 review-evidence.json>` を使う部分再検証・証跡再発行
#   （先行証跡・通常証跡の両方）は、`scripts/review-evidence.py check-continue`（hook は
#   `check-continue-cmd`）が以下をすべて確認できた起動に限り、巡回上限で止めない:
#     1. 親証跡が schema 1・改ざん無し・完了済みタスク・現在 HEAD の祖先かつ同一リポジトリ/ブランチ/base
#        （`--base` は `resolve_base_branch_ref` と同じ鮮度解決で照合）
#     2. 親証跡およびその `parent` / `prior` 系譜に未解消 Critical（`CRITICAL_BLOCK`・集計後の実
#        `CRITICAL_NONBLOCK`・集計表の Critical > 0）が無く、型付き判定集計表が検証可能であること
#     3. 観点別の実効 Warning 数（`parent` 系譜を古い順へ畳み込み、各巡で実行した観点だけ上書き。
#        `prior` の実効 Warning も含む）が 0 なら無制限で免除（収束済み証跡の再発行）。
#        実効 Warning > 0 なら、修正後の収束確認として現在系列につき 1 HEAD だけ免除し
#        `<git common dir>/ff-review-rounds/<ブランチの鍵>.cont` へ記録する（次の HEAD でも
#        実効 Warning > 0 が残る場合 — 古い親証跡の使い回しや Warning 観点を省いた部分継続を
#        含む — は免除せず通常の 2 巡上限で止める）
#     4. `--perspective` 指定時は親証跡のカバレッジ内であること。`--cli` / `--mode pair|cross-model` /
#        `--route fast|full` 併用時は `--perspective` 明示が必須。`--fresh` / `--resume` 併用と
#        他セグメントに `--continue-review` が無い連結起動は免除不可
#   収束済みの免除 HEAD は Warning の 1 HEAD 枠と別の `<鍵>.converged` へ記録する。
#   Agent 起動は実在する委譲プロンプトを指す FF-REVIEW-DELEGATED の場合だけ、同じブランチの
#   .cont / .converged に同じ HEAD があれば免除を引き継ぐ。読めない記録や symlink は
#   Bash 起動時の免除にも Agent への引き継ぎにも使わない。
#   いずれかを満たさない場合は fail-closed で免除せず、通常の 2 巡上限へフォールバックする
#   （deny 時は免除不可の理由を添える）。B（ハードな巡数の上限を外し、停止条件だけにする）は
#   採用しない。未解消の Critical / Warning がある間はマージしない。
#   FF_REVIEW_ROUND_LIMIT=0 はゲートを無効化する意味のまま変えない。--fresh の数え方は変えない。
#
# 母集団（巡に数える起動）:
#   - agent（hook だけ）: hook がレーンを取る対象と同じ集合（名簿の型 / 委譲レビューの prompt）。
#     `isolation: "worktree"` の隔離起動も**数える**（凍結の対象外なのは作業ツリーを共有しない
#     からで、巡であることは変わらない）
#   - bash（hook）: コマンド文字列が `multi-review.sh` / `codex-review.sh` / `multi-agent.sh` を実行する回。区間・語・
#     引用符・置換・コメント・heredoc の読み方はすべて共有の字句解析（review-shell-lex.sh の ff_lex_commands）から
#     得て、このファイルは「どの語を実行するか」だけを決める。読み違いが見つかったら、ここへ読み方の分岐を足さず、
#     字句解析の側を直す。実行するものとして読むのは次の 3 つ:
#       - コマンド位置の語。前置の環境代入とラッパー（`env` / `command` / `nohup` / `time` / `exec` / `builtin` /
#         `sudo` / `nice` / `timeout` / `gtimeout`）、シェル（`bash` / `sh` / `zsh` / `dash` / `ksh`）の後ろを含む
#       - 実行される文字列。`bash -c` / `eval` / `trap` / `ssh` の引数、`git` の `submodule foreach` / `bisect run` /
#         `rebase --exec` の引数、シェルが標準入力から読む heredoc・here-string・パイプ・`<(…)`、この本文で代入した変数
#         （`$CMD` / `"${cmd[@]}"` / `bash -c "$x"`）
#       - この本文で書き出してから実行したファイルの中身（`cat > r.sh <<EOF … EOF` の後の `bash r.sh`）。ファイルは
#         名前（最後の `/` より後ろ）で照合する。実行した文字列の中で実行する形（`bash -c 'bash r.sh'`。`cat r.sh` や
#         `bash -n r.sh` は読むだけ）、一覧に無いコマンドへ渡す形（`caffeinate -i ./r.sh`。文書の拡張子は除く）、
#         `BASH_ENV` / `ENV` / `--rcfile` で読ませる形を含む
#     文字を出す・渡すだけのコマンド（`echo` / `git` / `gh` / `grep` など。rr_takes_text の一覧）の引数と標準入力は
#     起動ではない。一覧に無いコマンドは、渡された文字列を実行しうるものとして、引数の最初の区切り（`;` / `&` / `|` /
#     改行）より後ろと標準入力の本文を読む。中身の分からない文字列を実行する本文（`eval "$1"` / `bash -c "$(…)"` / 置換で
#     受けた変数の `eval "$x"`）は、本文にあるどの文字列も実行されうるものとして同じ範囲を読む（迷ったら数える側へ倒す）。
#     `${x:-…}` の既定値の中の起動は、x の値が確定していて空でないときだけ数えない（値が分からなければ数える）。
#     字句解析が判定不能（引用符・置換・heredoc が閉じない、字句解析用の awk〔FF_LEX_AWK〕の失敗）を返した入力は、引用符を
#     見ない素朴な分割で判定する（判定できない入力を「起動ではない」へ倒さない）。素朴な分割は通常の awk を使うので、awk が
#     1 つも無い環境では数えられない。引数のオプションは引用符を外した語の単位で読み、語の途中の `--dry-run`
#     （`--description "a; --dry-run b"`）はオプションとして読まない。
#     実行される文字列を字句解析で読むのは 64 個まで（RR_BUDGET）で、残りは素朴な分割で読む。それも 256 個を越えたら、
#     起動スクリプトの名前を含むだけで数える（文字列の数だけ所要が延びる本文を、hook の制限時間の中で終える）。
#     数え落とす形（既知の限界。どれも、起動された multi-agent.sh の script のゲートが実際の引数で数える）:
#       - この本文の外にあるファイルの中の起動、alias
#       - 起動が先頭にある、実行時に決まる文字列（`f() { eval "$1"; }; f 'bash …'` / `set -- bash …; "$@"` / `while read` が
#         受ける行 / `xargs` が組み立てる引数）と、シェル以外の言語の文字列（`perl -e 'system("bash …")'`）
#       - 関数の出力を実行する形（`f() { cat <<EOF … }; f | bash`）、perl の `open` と awk の `getline` が起こすコマンド、
#         シェル以外の言語が実行するファイル（`perl -e 'exec "r.sh"'`）、`printf` の書式で作る Makefile
#       - 名前を組み立てる形（`bash "/x/$n.sh"` / `bash {a,b}.sh`）、空になって消える引用符の外の変数（`--cli $X --dry-run`）
#     数えすぎる形: 実行されない枝と呼ばない関数の中の起動、一覧に無いコマンドへ渡すだけの文字列、`… | xargs bash` の前に
#     起動を含むファイルを書き出した本文、同じ本文の中で上書きして消した中身（`echo 'bash …' > r.sh; echo true > r.sh;
#     bash r.sh`。書き出しの順は追わない）
#     どちらへも外れうる形: zsh だけの綴り（`*(N)`）・extglob・heredoc の中の `${x//'/}` は字句解析が読めず、素朴な分割で
#     判定する。引用符の中の言及を数え、起動の引数の引用符の中に `; --help` があれば数え落とす
#   - script（multi-agent.sh の review 本体）: 自分の引数で同じ判定をする
#   数えない: `--dry-run` / `--print-reviewers` / `--set-reviewers` / `--help` / `--list-perspectives` /
#   `--archive-only[=<previous-branch>]` / `--print-toolkit-root` / `--staged`（commit 前の index レビューで PR の巡ではない）、
#   `--extract-subagent-response[=<path>]`（委譲レビューの応答の取り出し。単独操作で巡を始めない）、
#   `--task` が review 以外（`multi-agent.sh` の既定の task は review なので、`--task` 無しは数える）、
#   `bash -n` / `sh -n` / `zsh -n`（短いオプションの束に `n` を含む構文検査。実行しない）、
#   配布シムの `--list-reviewers`（観点の一覧。`multi-agent.sh` の引数には現れないので script の判定では見ない）、
#   `grep … multi-review.sh` のようにコマンド位置に無い言及
#
# 判定不能（fail-soft = 通す + 警告。0 巡と見なして黙って通さない）:
#   - 記録ファイルが無い（初回の巡、または記録が消えた — 区別できない）: 通し、警告を出し、
#     この起動が通れば 1 巡目として記録する
#   - 記録ファイルが読めない・書式が壊れている・symlink: 通し、警告を出す。記録は書き換えない
#     （作り直しは利用者が `rm` する。黙って 1 巡目から数え直さない）
#   - detached HEAD / HEAD を読めない / 記録の置き場を検証・作成できない: 通し、警告を出す
#   - **統合ブランチ**（`develop` / `main` / リモートの既定ブランチ）の上: PR の巡ではないので
#     通し、警告を出す（記録しない。数えると PR をまたいで 1 本に数え、別の PR のレビューを止める）
#
# 記録する時点: 判定（deny かどうか）は起動の前に行い、記録は起動が通ると決まってから
# （`ff_review_round_commit`）。hook は deny で終わる回は記録しない。ask（dirty 検査の確認）で
# 終わる回は**仮記録**する（`ff_review_round_commit_provisional`。利用者が許可して起動した回を
# 数え損ねない）。起動が拒否されて `PermissionDenied` が来たら、同じ鍵の仮記録を取り消す
# （`ff_review_round_cancel`）。
#
# 1 回限りの通過口（利用者が続行を選んだ後に付ける。綴りは既存ガードの `FF_*_ACK=1` と同じ形）:
#   - bash（hook）: 起動コマンドの区間先頭の環境代入 `FF_REVIEW_ROUND_ACK=1`。`bash -c` / heredoc などで起こした
#     シェルの中の起動へも、環境として届く。中でこの変数に触れる本文（`unset` / `=0`）、ssh の先、出力やファイルを経た
#     起動へは引き継がない
#   - agent（hook）: prompt の行頭が `FF_REVIEW_ROUND_ACK=1` だけの 1 行
#   - script: 自分のプロセス環境の `FF_REVIEW_ROUND_ACK=1`（起動コマンドの先頭の環境代入がここへ
#     届く。hook は Claude Code のセッション環境を読まないが、script はプロセス環境しか材料が無い）
#   hook は通過口の付いた起動を素通しせず、利用者への確認（RR_VERDICT=ask）へ回す。このとき巡は
#   記録しない。利用者が確認を手で拒否しても hook にはイベントが届かないので、先に記録すると、
#   拒否された直後の同じ HEAD の再起動が「記録済みの巡」として素通りするため。許可された Bash の
#   起動は script 側が記録する。Agent の起動は記録されないので、並列の各起動で確認が出る。
#   script には確認の手段が無く、通過口があれば通して記録する（hook の無いホストでは、利用者の
#   判断を受けて付けるという手順だけが担保になる）。次の HEAD で起動すると再び止まる。
#
# 残件数の受け口（重複 finding の畳み込み）:
#   deny 文に残件数を載せる。読むのは記録と同じ置き場の `<鍵>.residual`（`raw=<n>` /
#   `folded=<n>` の key=value）。`FF_JEV_MODE=on` かつ `folded=` があれば畳み込み後の件数を、
#   それ以外は `raw=` を使う。`off`（既定）では `folded=` を**読まない**ので、畳み込みの有無で
#   deny 文は 1 バイトも変わらない。
#   residual の書き手は畳み込み側。無い間は生の件数（書き手が居なければ残件の行を出さない）。
#
# 環境変数:
#   FF_REVIEW_ROUND_LIMIT=<n>   巡の上限（既定 2。0 でゲートを無効化 = 数えず記録もしない。
#                               数値でない値は既定へ倒す）
#   FF_JEV_MODE=on|off          残件数に畳み込み後の件数を使うか（上記）
#
# 前提: agent 経路は hook 側で定義済みの `is_review_lock_type` / `is_delegated_review_prompt` と
# 変数 `input` を使う（hook の中でだけ動く）。bash / script 経路と記録の読み書きはこのファイルで
# 閉じている。bash 3.2 互換（連想配列・mapfile・=~ を使わない）。

RR_VERDICT="pass"
RR_NOTE=""
RR_REASON=""
RR_ACK=0
RR_PENDING_FILE=""
RR_PENDING_ROUND=""
RR_PENDING_HEAD=""
RR_DROPPED=0
RR_CONTINUE_MODE=""
RR_CONTINUE_CMD=""
RR_CONTINUE_PATH=""
RR_CONTINUE_BASE=""
RR_CONTINUE_PERSPS=""
RR_CONTINUE_PARSE_ERR=""
RR_CONTINUE_VERDICT=""
RR_CONTINUE_REJECT=""
RR_CALLER_CWD=""
RR_SEG_CONTINUE=""
RR_SEG_BASE=""
RR_SEG_PERSPS=""
RR_SEG_CONTINUE_ERR=""
RR_LIB_DIR="$(cd "${BASH_SOURCE[0]%/*}" 2>/dev/null && pwd -P 2>/dev/null || printf '%s' "${BASH_SOURCE[0]%/*}")"

# 区間・語・引用符の読み方は共有の字句解析から得る。読めない環境では rr_naive_has_launch の素朴な分割で判定する
if [ "$(type -t ff_lex_commands 2>/dev/null)" != "function" ] && [ -r "$RR_LIB_DIR/review-shell-lex.sh" ]; then
  # shellcheck source=./review-shell-lex.sh
  . "$RR_LIB_DIR/review-shell-lex.sh"
fi

RR_HEADER="# ff-review-rounds v1"

rr_limit() {
  local l="${FF_REVIEW_ROUND_LIMIT:-2}"
  case "$l" in
    '' | *[!0-9]*) l=2 ;;
  esac
  printf '%s' "$l"
}

rr_sanitize() { # <文字列> → ファイル名に使える形（記号を含む名前はハッシュ付きで一意にする）
  local stripped hashed
  stripped="$(printf '%s' "$1" | tr -dc 'A-Za-z0-9_-' 2>/dev/null)"
  [ "$stripped" = "$1" ] && { printf '%s' "$stripped"; return 0; }
  hashed="$(printf '%s' "$1" | cksum 2>/dev/null | awk '{ print $1 "-" $2 }' 2>/dev/null)"
  case "$hashed" in
    [0-9]*) printf '%s-x%s' "$stripped" "$hashed" ;;
    *) : ;;
  esac
}

rr_shq() { # <文字列> → シェルの単一引用語
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

# 起動スクリプトより後ろの引数列が、巡に数える起動か（rc 0 = 数える）。引数は引用符を外した値で受ける
# （hook は字句解析が返した語、`--raw` は multi-agent.sh が受けた argv）。`--list-reviewers` は配布シム
# `codex-review.sh` だけのオプションで、multi-agent.sh の argv には現れないので `--raw` では見ない。
# あわせて継続再レビュー判定用に RR_SEG_CONTINUE / RR_SEG_BASE / RR_SEG_PERSPS / RR_SEG_CONTINUE_ERR を設定する。
rr_args_are_launch() { # [--raw] <引数...>
  local raw=0 a prev="" task="" fresh_or_resume=0 override_plan=0 seen_continue=0
  if [ "${1:-}" = "--raw" ]; then
    raw=1
    shift
  fi
  RR_SEG_CONTINUE=""
  RR_SEG_BASE=""
  RR_SEG_PERSPS=""
  RR_SEG_CONTINUE_ERR=""
  for a in "$@"; do
    if [ -n "$prev" ]; then
      case "$prev" in
        --task) task="$a" ;;
        --continue-review)
          case "$a" in
            '' | -*) RR_SEG_CONTINUE="" ;;
            *) RR_SEG_CONTINUE="$a" ;;
          esac
          ;;
        --base)
          case "$a" in
            '' | -*) RR_SEG_BASE="" ;;
            *) RR_SEG_BASE="$a" ;;
          esac
          ;;
        --perspective)
          case "$a" in
            '' | -*) : ;;
            *) RR_SEG_PERSPS="${RR_SEG_PERSPS:+${RR_SEG_PERSPS},}${a}" ;;
          esac
          ;;
        --mode)
          case "$a" in pair | cross-model) override_plan=1 ;; esac
          ;;
        --route)
          case "$a" in fast | full) override_plan=1 ;; esac
          ;;
        --cli) override_plan=1 ;;
      esac
      prev=""
      continue
    fi
    case "$a" in
      --archive-only | --archive-only=* | --dry-run | --print-reviewers | --set-reviewers | --set-reviewers=* | --help | -h | --staged \
        | --list-perspectives | --print-toolkit-root | --print-toolkit-root=* \
        | --extract-subagent-response | --extract-subagent-response=*) return 1 ;;
      --list-reviewers) [ "$raw" -eq 1 ] || return 1 ;;
      --task=*) task="${a#--task=}" ;;
      --fresh | --resume) fresh_or_resume=1 ;;
      --cli=*) override_plan=1 ;;
      --mode=pair | --mode=cross-model | --route=fast | --route=full) override_plan=1 ;;
      --continue-review) seen_continue=1; RR_SEG_CONTINUE=""; prev="--continue-review" ;;
      --task | --base | --perspective | --description | --output-dir | --config | --cli \
        | --exclude-cli | --exclude-perspective | --require-prior-review | --mode | --strategy \
        | --timeout | --github-input | --invocation-display | --wrapper-route | --route \
        | --target-worktree)
        prev="$a"
        ;;
    esac
  done
  if [ "$seen_continue" -eq 1 ]; then
    if [ -z "$RR_SEG_CONTINUE" ]; then
      RR_SEG_CONTINUE_ERR="missing --continue-review path"
    elif [ "$fresh_or_resume" -eq 1 ]; then
      RR_SEG_CONTINUE=""
      RR_SEG_CONTINUE_ERR="--continue-review cannot be combined with --fresh or --resume"
    elif [ "$override_plan" -eq 1 ] && [ -z "$RR_SEG_PERSPS" ]; then
      RR_SEG_CONTINUE=""
      RR_SEG_CONTINUE_ERR="--continue-review with --cli/--mode/--route requires explicit --perspective"
    fi
  fi
  # multi-agent.sh の既定の task は review。`--task` が review 以外のときだけ外す
  case "$task" in
    '' | review) return 0 ;;
  esac
  RR_SEG_CONTINUE=""
  RR_SEG_CONTINUE_ERR=""
  return 1
}

# 引数中の名前・値の印（ff_lex_commands が語の中へ残す展開の印）と、レコードの区切り
RR_RS="$(printf '\001')"
RR_M="$(printf '\002')"
RR_N="$(printf '\003')"
RR_NL='
'
RR_SP="$(printf '\004')"
RR_SQ="'\\''" # 単一引用符の中に単一引用符を置く綴り
# 変数名に使える文字（範囲の `A-Z` は、ロケールによってほかの文字も拾う）
RR_ID=ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_

rr_has_names() { # <文字列> — 起動スクリプトの名前を含むか
  case "$1" in
    *multi-review.sh* | *multi-agent.sh* | *codex-review.sh*) return 0 ;;
  esac
  return 1
}

rr_is_script() { # <語> — 起動スクリプトのパス（または PATH 上の名前）か
  case "$1" in
    multi-review.sh | */multi-review.sh | codex-review.sh | */codex-review.sh | multi-agent.sh | */multi-agent.sh) return 0 ;;
  esac
  return 1
}

rr_is_shell() { # <語>
  case "$1" in
    bash | sh | zsh | dash | ksh | */bash | */sh | */zsh | */dash | */ksh) return 0 ;;
  esac
  return 1
}

# 引数と標準入力を文字として扱い、中身をシェルへ渡さないコマンド。ここに無い名前は、渡しうるものとして
# rr_passed_text_is_launch が読む（実行する側の名前を列挙すると、載せ忘れた名前の起動を落とすため）。`git` の
# うち引数をシェルで実行するものは、先に rr_git_is_launch が読む
rr_takes_text() { # <コマンド名>
  case "${1##*/}" in
    git | gh | grep | egrep | fgrep | rg | ag | sed | cat | tee | head | tail | less | wc | sort | uniq | tr | cut | paste \
      | diff | cmp | comm | jq | yq | base64 | cksum | shasum | sha256sum | md5 | md5sum | pbcopy | ls | stat | file | cp | mv | rm | ln \
      | mkdir | touch | chmod | install | mktemp | test | '[' | '[[' | '((' | 'case' | cd | pushd | read | sleep | true | false | : \
      | exit | return | set | shift | unset | type | which | command | wait | kill | curl | wget | shellcheck | shfmt | basename \
      | dirname | realpath | readlink | nl | od | xxd) return 0 ;;
  esac
  return 1
}

rr_spawns() { # <シェル以外の言語の本文> — 外部コマンドを起こす書き方があるか（無ければ、文書の書き換えなど）
  case "$1" in
    *system* | *popen* | *Popen* | *subprocess* | *exec* | *spawn* | *'shell script'* | *'`'* | *qx* | *%x*) return 0 ;;
  esac
  return 1
}

rr_is_interpreter() { # <コマンド名> — シェル以外の言語の処理系
  case "${1##*/}" in
    python | python[0-9]* | node | deno | bun | ruby | perl | php | osascript | awk | gawk | mawk | nawk) return 0 ;;
  esac
  return 1
}

# コマンドの先頭のラッパー・制御の接頭辞を読み飛ばし、残りの位置を RR_I へ置く。第 1 引数が 1 なら
# 環境代入も読み飛ばす（字句解析が代入を分けて返す経路では、`env` / `sudo` の後ろだけが代入）。RR_SEG_ACK は、ここで
# 通過口を付けた（1）/ 消した・別の値にした（0）/ 触れていない（空）。
rr_skip_prefix() { # <1|0> <語...> → RR_I / RR_SEG_ACK
  local assign="$1" total
  shift
  total=$#
  RR_SEG_ACK=""
  while [ $# -gt 0 ]; do
    case "$1" in
      [A-Za-z_]*=*)
        [ "$assign" -eq 1 ] || break
        case "$1" in FF_REVIEW_ROUND_ACK=1) RR_SEG_ACK=1 ;; FF_REVIEW_ROUND_ACK[+=]*) RR_SEG_ACK=0 ;; esac
        shift
        ;;
      '!' | if | elif | then | else | do | while | until | '{' | '(') shift ;;
      command | nohup | time | exec | builtin) shift ;;
      env | */env)
        shift
        assign=1
        while [ $# -gt 0 ]; do
          case "$1${2:-}" in -uFF_REVIEW_ROUND_ACK* | --unset=FF_REVIEW_ROUND_ACK* | --unsetFF_REVIEW_ROUND_ACK*) RR_SEG_ACK=0 ;; esac
          case "$1" in
            -u | -C | -S) shift; [ $# -eq 0 ] || shift ;;
            - | -*i*) RR_SEG_ACK=0; shift ;; # `env -i` は環境を空にする
            -*) shift ;;
            *) break ;;
          esac
        done
        ;;
      sudo)
        shift
        assign=1
        while [ $# -gt 0 ]; do
          case "$1" in
            -[CDghpRTuU]) shift; [ $# -eq 0 ] || shift ;;
            -*) shift ;;
            *) break ;;
          esac
        done
        ;;
      nice)
        shift
        while [ $# -gt 0 ]; do
          case "$1" in
            -n) shift; [ $# -eq 0 ] || shift ;;
            -n* | --adjustment=* | -[0-9]*) shift ;;
            *) break ;;
          esac
        done
        ;;
      timeout | gtimeout)
        shift
        while [ $# -gt 0 ]; do
          case "$1" in
            -k | -s | --kill-after | --signal) shift; [ $# -eq 0 ] || shift ;;
            -*) shift ;;
            *) break ;;
          esac
        done
        # 期間（`600` / `10m` 等）
        [ $# -eq 0 ] || shift
        ;;
      *) break ;;
    esac
  done
  RR_I=$((total - $#))
}

# シェルの引数を読み、実行するものの種類と位置を返す。RR_SH_MODE は none（`-n` / `-o noexec` の構文検査。
# 実行しない）/ string（`-c` の文字列）/ script（スクリプトのパス）/ stdin（標準入力の本文）。
rr_shell_operand() { # <シェル名の次からの語...> → RR_SH_MODE / RR_SH_I
  local total=$# mode=""
  while [ $# -gt 0 ]; do
    case "$1" in
      - | --) shift; break ;;
      --rcfile | --init-file) shift; [ $# -eq 0 ] || { rr_ran r "$1"; shift; } ;;
      --*) shift ;;
      -* | +*)
        case "$1" in
          -*n*) mode=none ;;
          -*c*) [ "$mode" = none ] || mode=string ;;
          -*s*) [ -n "$mode" ] || mode=stdin ;;
        esac
        case "$1" in
          *o | *O)
            shift
            [ $# -gt 0 ] || break
            [ "$1" != noexec ] || mode=none
            ;;
        esac
        shift
        ;;
      *) break ;;
    esac
  done
  RR_SH_I=$((total - $#))
  if [ -z "$mode" ]; then
    if [ $# -gt 0 ]; then mode=script; else mode=stdin; fi
  fi
  RR_SH_MODE="$mode"
}

# 引用符を見ない素朴な分割（字句解析が判定不能を返した入力の戻り先）。
_RR_SPLIT_NAIVE_PROG='
  { if (sub(/\\$/, "")) { buf = buf $0 " "; next }
    line = buf $0; buf = ""
    gsub(/&&|\|\||;|\|/, "\n", line); print line }
  END { if (buf != "") print buf }
'

# 字句解析が判定不能（閉じない引用符・置換・heredoc、読めない構文、字句解析用の awk の失敗、ライブラリの不在）を返した
# 本文の判定。区切りを引用符の中でも効かせて行ごとに読むので、判定できない入力を「起動ではない」へ倒さない（分割には
# 通常の awk を使う）。
# 起動より後ろの引数は ff_lex_tokens で読み、それも閉じなければ空白で分けた語をそのまま読む。
rr_naive_has_launch() { # <本文>
  local seg i n seg_ack tok rest lexed found=1
  local toks args
  while IFS= read -r seg; do
    rr_has_names "$seg" || continue
    set -f
    # shellcheck disable=SC2206 # 素朴な空白トークン化（glob は set -f で抑止）
    toks=($seg)
    set +f
    n=${#toks[@]}
    rr_skip_prefix 1 "${toks[@]}"
    i="$RR_I"
    seg_ack="$RR_SEG_ACK"
    [ "$i" -lt "$n" ] || continue
    if rr_is_shell "${toks[$i]}"; then
      i=$((i + 1))
      rr_shell_operand "${toks[@]:$i}"
      [ "$RR_SH_MODE" != none ] || continue
      i=$((i + RR_SH_I))
      [ "$i" -lt "$n" ] || continue
    fi
    tok="${toks[$i]}"
    tok="${tok#[\"\']}"
    tok="${tok%[\"\']}"
    rr_is_script "$tok" || continue
    args=()
    rest="${toks[*]:$((i + 1))}"
    if lexed="$(ff_lex_tokens "$rest" 2>/dev/null)"; then
      while IFS= read -r -d "$RR_RS" tok; do
        args[${#args[@]}]="$tok"
      done <<EOF
$lexed
EOF
    else
      args=("${toks[@]:$((i + 1))}")
    fi
    # 付いてくる引用符・閉じ括弧を落とす（`"explore"` / `--print-toolkit-root)"` 等）
    i=0
    while [ "$i" -lt "${#args[@]}" ]; do
      tok="${args[$i]#[\"\']}"
      args[$i]="${tok%%[\)\"\']*}"
      i=$((i + 1))
    done
    rr_args_are_launch ${args[@]+"${args[@]}"} || continue
    found=0
    [ "$seg_ack" != 1 ] || RR_ACK=1
  done <<EOF
$(printf '%s\n' "$1" | awk "$_RR_SPLIT_NAIVE_PROG")
EOF
  return "$found"
}

# 本文を読むあいだに積むもの。`bash -c` などの中の本文も同じ所へ積み、番号（no）も本文をまたいだ通し番号にするので、
# 中で書き出して外で実行する形も、その逆も、同じ照合（rr_output_is_launch）に乗る。
#   RR_VAR_*                この本文で代入した変数。名前からは rr_last で最後の代入を引き、RR_VAR_PREV で前の代入へたどる
#   RR_SAID / RR_SAID_BY    出力した文字列・標準入力の本文と、そのコマンドの番号
#   RR_WROTE / _BY / _IN    書き出したファイル、そのコマンドの番号、そこへ標準入力で入る前の段の範囲
#   RR_MOVED / RR_MOVED_TO  写したファイルと行き先
#   RR_RAN                  実行したファイル。1 文字目は r = 実行した / h = 名前を知らないコマンドへ渡した /
#                           c = シェルが読む出力を作ったコマンドの引数 / p = シェル以外の処理系のスクリプト /
#                           o = `{ …; } < f` のように、まとまりの標準入力へつないだファイル
#   RR_OUTER                1 = まとまりの外側から標準入力を受けるシェルがある（`{ bash; } < f`）
#   RR_MADE                 シェル以外の処理系へ渡した本文
#   RR_PIPED / RR_FILED     シェルが標準入力から読む番号の範囲（`b,c`）/ 標準出力をファイルへ向けた番号
#   RR_CMDS                 番号ごとの語（RR_SP 区切り）
#   RR_LATER                実行した文字列のうち、中で実行するファイルをまだ読んでいないもの
#   RR_RAW                  実行した文字列のうち、字句解析で読めなかったもの
rr_begin() { # <本文>
  RR_GEN=$((${RR_GEN:-0} + 1))
  RR_VAR_VALUES=() RR_VAR_TYPES=() RR_VAR_PREV=() RR_VAR_OPEN=()
  RR_VAR_HIT=0
  RR_SAID=() RR_SAID_BY=() RR_WROTE=() RR_WROTE_BY=() RR_WROTE_IN=() RR_MOVED=() RR_MOVED_TO=() RR_RAN=() RR_MADE=()
  RR_PIPED=() RR_FILED=() RR_CMDS=() RR_LATER=() RR_RAW=""
  RR_TOP=0
  RR_OUTER=0
  RR_OPAQUE=0
  RR_BUDGET=64 # 字句解析で読む本文の数の上限（`bash -c` の入れ子・変数の値の組み合わせで増える）
  # 書き出しが無い本文では、実行したファイルの名前を集めない
  RR_WRITES=0
  case "$1" in *'>'* | *tee* | */dev/stdin*) RR_WRITES=1 ;; esac
}

# この本文で最後に代入した位置を RR_LAST へ返す（代入していなければ rc 1）。変数の数だけ探さないように、位置は
# 名前ごとの変数 RR_AT_<名前> に「世代:位置」で持つ
rr_last() { # <変数名> → RR_LAST
  local at
  case "$1" in '' | *[!$RR_ID]*) return 1 ;; esac
  at="RR_AT_$1"
  at="${!at-}"
  [ "${at%%:*}" = "$RR_GEN" ] || return 1
  RR_LAST="${at#*:}"
}

# 本文の中の代入を覚える（`CMD="bash …"; $CMD` のように、後ろで実行される値を読むため）。種類は s（文字列）/
# a（配列。値は 1 要素ずつ引用した並び）
rr_remember() { # <名前> <値> <s|a>
  local at="${#RR_VAR_VALUES[@]}" prev="" open=0
  case "$1" in '' | *[!$RR_ID]*) return 0 ;; esac
  ! rr_last "$1" || prev="$RR_LAST"
  case "$2" in *"$RR_M$1$RR_N"* | *"$RR_M\"$1$RR_N"*) rr_settle "$1" "$2" "$prev"; set -- "$1" "$RR_U" "$3" ;; esac
  if rr_is_open "$2" || { [ -n "$prev" ] && [ "${RR_VAR_OPEN[$prev]}" -eq 1 ]; }; then open=1; fi
  RR_VAR_VALUES[$at]="$2"
  RR_VAR_TYPES[$at]="$3"
  RR_VAR_PREV[$at]="$prev"
  RR_VAR_OPEN[$at]="$open"
  printf -v "RR_AT_$1" '%s' "$RR_GEN:$at"
  if rr_has_names "$2"; then
    RR_VAR_HIT=1
    [ "$3" = a ] || rr_said_arg "$2"
  fi
}

# 自分を含む値（`x="$x a"`）の中の自分の印を、前の値へ替えて RR_U へ返す。前の値が無ければ値の分からない変数、
# 長すぎれば中身の分からない置換の印にする
rr_settle() { # <名前> <値> <前の代入の位置>
  local s="$2" out="" old="${RR_M}_${RR_N}"
  if [ -n "$3" ]; then
    old="${RR_VAR_VALUES[$3]}"
    [ "${#old}" -le 1024 ] || old="${RR_M}(${RR_N}"
  fi
  while rr_mark "$s"; do
    s="$RR_REST"
    if [ "$RR_NAME" = "$1" ]; then out="${out}${RR_PRE}${old}"; else out="${out}${RR_PRE}${RR_M}${RR_NAME}${RR_N}"; fi
  done
  RR_U="${out}${s}"
}

# 配列の代入と `for` / `select` の変数。要素も 1 つずつの値として覚える（`eval "${a[0]}"` / `$f`）。必ず通る所の
# 追記（`CMD+=(--dry-run)`。字句解析の印 J）は、前の値の後ろへつなぐ
rr_remember_list() { # rr_text_has_launch の arr / arr_type / arr_join / elems を使う
  local k list="" at=""
  if [ "$arr_join" -eq 1 ] && rr_last "$arr"; then
    at="$RR_LAST"
    while [ -n "$at" ] && [ "${RR_VAR_TYPES[$at]}" != a ]; do at="${RR_VAR_PREV[$at]}"; done
  fi
  for k in ${elems[@]+"${elems[@]}"}; do
    if [ "$arr_type" = F ]; then
      rr_remember "$arr" "$k" s
      ! rr_is_open "$k" || rr_remember "$arr" '*' s # `for f in $(ls …)`: どのファイルか分からない
    else
      rr_requote "$k"
      list="${list} ${RR_Q}"
      case "$k" in *[[:space:]]*) rr_remember "$arr" "$k" s ;; esac
    fi
  done
  if [ -n "$at" ]; then
    RR_VAR_VALUES[$at]="${RR_VAR_VALUES[$at]}${list}"
    ! rr_has_names "$list" || RR_VAR_HIT=1
  elif [ "$arr_type" != F ]; then
    rr_remember "$arr" "$list" a
  fi
  arr="" arr_join=0
  elems=()
}

rr_remember_word() { # <NAME=値 の語>
  local name="${1%%=*}"
  name="${name%+}"
  rr_remember "$name" "${1#*=}" s
  # 起こしたシェルが最初に読むファイル
  case "$name" in BASH_ENV | ENV) rr_ran r "${1#*=}" ;; esac
}

# 判定に関わりうる文字列か（起動スクリプトの名前か、名前を含む値の変数がある）
rr_may_launch() { # <文字列（印を含みうる）>
  rr_has_names "$1" && return 0
  [ "$RR_VAR_HIT" -eq 1 ] || return 1
  case "$1" in
    *"$RR_M"* | *'$'*) return 0 ;;
  esac
  return 1
}

# 最初の印を読む: 前の文字を RR_PRE、印の名前（引用の印を除く）を RR_NAME、残りを RR_REST へ返す。印が無ければ rc 1。
# `${s#*印}` は、bash 3.2 では印までの長さの 2 乗だけ時間がかかるので、長さで切る
rr_mark() { # <文字列>
  case "$1" in *"$RR_M"*) : ;; *) return 1 ;; esac
  RR_PRE="${1%%"$RR_M"*}"
  RR_REST="${1:$((${#RR_PRE} + 1))}"
  RR_NAME="${RR_REST%%"$RR_N"*}"
  RR_REST="${RR_REST:$((${#RR_NAME} + 1))}"
  RR_NAME="${RR_NAME#\"}"
}

# 置換の出力（`$(…)`）か、置換の出力を値に持つ変数を含むか
rr_is_open() { # <文字列（印を含みうる）>
  local s="$1"
  case "$s" in *"$RR_M("*) return 0 ;; esac
  while rr_mark "$s"; do
    s="$RR_REST"
    ! rr_last "$RR_NAME" || [ "${RR_VAR_OPEN[$RR_LAST]}" -eq 0 ] || return 0
  done
  return 1
}

# 引用符を外した値から、読み直しても同じ 1 語になる綴りを RR_Q へ作る（印は展開へ戻す）。配列の要素ごとに
# 呼ぶので、別プロセスを起こさない
rr_requote() { # <語> → RR_Q
  local s="$1"
  RR_Q=""
  while rr_mark "$s"; do
    s="$RR_REST"
    case "$RR_NAME" in '' | *[!$RR_ID]*) RR_NAME=_ ;; esac
    rr_quote_plain "$RR_PRE"
    RR_Q="${RR_Q}\"\${${RR_NAME}}\""
  done
  rr_quote_plain "$s"
}

rr_quote_plain() { # <印の無い文字列> → RR_Q の後ろへ単一引用語を足す
  local t="$1"
  RR_Q="${RR_Q}'"
  while :; do
    case "$t" in
      *"'"*) RR_Q="${RR_Q}${t%%"'"*}${RR_SQ}"; t="${t#*"'"}" ;;
      *) break ;;
    esac
  done
  RR_Q="${RR_Q}${t}'"
}

# 印を展開の綴りへ戻した本文を RR_U へ作る（読み直すと、同じ所が値の分からない展開になる）
rr_unmark() { # <文字列> → RR_U
  local s="$1"
  RR_U=""
  while rr_mark "$s"; do
    s="$RR_REST"
    case "$RR_NAME" in '' | *[!$RR_ID@*]*) RR_NAME=_ ;; esac
    RR_U="${RR_U}${RR_PRE}\${${RR_NAME}}"
  done
  RR_U="${RR_U}${s}"
}

rr_later() { # <実行した文字列>
  [ "$RR_WRITES" -eq 0 ] || RR_LATER[${#RR_LATER[@]}]="$1"
}

# 実行される文字列に起動があるか。起動スクリプトの名前が無い文字列も、展開があれば読む（`eval "$1"` のように、中身の
# 分からない文字列を実行するかどうかを rr_command_is_launch が RR_OPAQUE へ残す）。中で実行するファイルは後で読む
rr_code_has_launch() { # <文字列（印を含みうる）>
  rr_later "$1"
  if rr_may_launch "$1"; then
    rr_expanded_has_launch "$1"
    return $?
  fi
  [ "$RR_OPAQUE" -eq 0 ] || return 1
  if rr_is_open "$1"; then
    rr_expanded_has_launch "$1"
    return $?
  fi
  rr_unmark "$1"
  case "$RR_U" in *'$'* | *'`'*) rr_text_has_launch "$RR_U"; return $? ;; esac
  return 1
}

# 印のうち、この本文で代入された変数は、代入された値を 1 つずつ入れて読む。値の分からない展開は、後ろの文字と続く
# 語の途中なら空（`"$(true)bash …"`）、語の終わりなら変数のまま読む
rr_expanded_has_launch() { # <文字列（印を含みうる）>
  local out="" rest="$1" at
  while rr_mark "$rest"; do
    out="${out}${RR_PRE}"
    rest="$RR_REST"
    if [ "$RR_BUDGET" -gt 0 ] && rr_last "$RR_NAME"; then
      at="$RR_LAST"
      while [ -n "$at" ] && [ "$RR_BUDGET" -gt 0 ]; do
        RR_BUDGET=$((RR_BUDGET - 1))
        ! rr_expanded_has_launch "${out}${RR_VAR_VALUES[$at]}${rest}" || return 0
        at="${RR_VAR_PREV[$at]}"
      done
      [ "$RR_BUDGET" -gt 0 ] || RR_OPAQUE=1 # 読み切れなかった値は、本文にある文字列として rr_output_is_launch が読む
      return 1
    fi
    case "$rest" in [A-Za-z0-9_./\'\"-]*) : ;; *) out="${out}\${_}" ;; esac
  done
  rr_text_has_launch "${out}${rest}"
}

rr_tail_has_launch() { # <文字列> — 最初の区切り（`;` / `&` / `|` / 改行）より後ろに起動があるか
  local s="$1" t="${1%%[;&|$RR_NL]*}"
  [ "${#t}" -lt "${#s}" ] || return 1
  t="${s:$((${#t} + 1))}"
  rr_code_has_launch "${t#[&|]}" # `&&` / `||` の 2 文字目
}

# 起動スクリプトの語が見つかった所で、引数を見て、この起動が通過口（ACK）を持つかを残す
rr_launches() { # <起動スクリプトの次からの語...>
  rr_args_are_launch "$@" || return 1
  [ "$ack" -eq 0 ] || RR_ACK=1
}

# 変数を起動の位置に置いたコマンド（`$CMD …` / `"${cmd[@]}"` / `bash "$S" …`）。値が分からなければ起動ではない
rr_variable_is_launch() { # <印の語> <残りの語...>
  local word="$1" name at text rest="" part opaque="$RR_OPAQUE"
  shift
  name="${word#"$RR_M"}"
  case "$name" in
    *"$RR_N") name="${name%"$RR_N"}" ;;
    *) return 1 ;;
  esac
  rr_last "${name#\"}" || return 1
  at="$RR_LAST"
  for part in "$@"; do rr_requote "$part"; rest="${rest} ${RR_Q}"; done
  while [ -n "$at" ] && [ "$RR_BUDGET" -gt 0 ]; do
    RR_BUDGET=$((RR_BUDGET - 1))
    text=""
    case "${RR_VAR_TYPES[$at]}$name" in
      a*) text="${RR_VAR_VALUES[$at]}" ;;
      s"'"* | s\"*) rr_requote "${RR_VAR_VALUES[$at]}"; text="$RR_Q" ;;
      *)
        set -f
        # shellcheck disable=SC2086 # 引用符の外の `$CMD` と同じ語分割
        for part in ${RR_VAR_VALUES[$at]}; do rr_requote "$part"; text="${text} ${RR_Q}"; done
        set +f
        ;;
    esac
    case "${text}${rest}" in
      *multi-review.sh* | *multi-agent.sh* | *codex-review.sh* | *'$'*) ! rr_text_has_launch "${text}${rest}" || return 0 ;;
      *) rr_later "${text}${rest}" ;;
    esac
    at="${RR_VAR_PREV[$at]}"
  done
  # 引用した変数 1 つ（`"$S"`）が指すのはファイルで、値の分からない文字列をコードとして読むわけではない
  case "$name" in \"*) RR_OPAQUE="$opaque" ;; esac
  [ "$RR_BUDGET" -gt 0 ] || RR_OPAQUE=1
  return 1
}

# 語が指すファイルの名前（最後の `/` より後ろ）を RR_BASE へ返す。途中の `cd` で綴りが変わるので、名前だけで
# 比べる。語の中の変数は、この本文で最後に代入された値へ替える。値が分からない変数（`F="$(mktemp)"` を含む）は
# 名前のまま残すので、同じ変数どうしなら一致する。ファイルの名前になりえない長さの語は空にする
rr_file_base() { # <語> → RR_BASE
  local s="$1" out="" n=0
  RR_BASE=""
  [ "${#s}" -le 4096 ] || return 0
  while [ "$n" -lt 16 ] && rr_mark "$s"; do
    n=$((n + 1))
    out="${out}${RR_PRE}"
    s="$RR_REST"
    if rr_last "$RR_NAME"; then
      case "${RR_VAR_VALUES[$RR_LAST]}" in
        *"${RR_M}("*) : ;;
        *) s="${RR_VAR_VALUES[$RR_LAST]}${s}"; continue ;;
      esac
    fi
    out="${out}${RR_M}${RR_NAME}${RR_N}"
  done
  out="${out}${s}"
  [ "${#out}" -gt 4096 ] || RR_BASE="${out##*/}"
}

rr_ran() { # <r|h|c|p|o> <語>
  RR_RAN[${#RR_RAN[@]}]="$1$2"
}

# 文書の拡張子か（名前を知らないコマンドへ渡しただけ・どのファイルか分からない `for` では、実行したと読まない）
rr_is_document() { # <ファイルの名前>
  case "$1" in
    *.md | *.markdown | *.txt | *.log | *.json | *.jsonl | *.yml | *.yaml | *.toml | *.csv | *.tsv | *.html) return 0 ;;
  esac
  return 1
}

# 名前を知らないコマンドとその引数。書き出したファイルなら実行されうる（`caffeinate -i ./r.sh`）
rr_hand() { # <語>
  [ "$RR_WRITES" -eq 1 ] || return 0
  case "$1" in
    '' | -* | *[[:space:]]*) : ;;
    *) rr_ran h "$1" ;;
  esac
}

rr_piped() { # <字句解析が返した範囲 `b,c`（後ろに印が付きうる）> — 通し番号へ直して積む
  local x="${1%%"$RR_N"*}"
  RR_PIPED[${#RR_PIPED[@]}]="$((${x%,*} + off)),$((${x#*,} + off))"
}

# シェルが実行するもの 1 つ（w[$1] がシェル名の次の語）。rr_command_is_launch の配列を使う
rr_shell_is_launch() { # <位置>
  local i="$1" tok
  rr_shell_operand "${w[@]:$i}"
  i=$((i + RR_SH_I))
  tok="${w[$i]:-}"
  case "$RR_SH_MODE" in
    none) return 1 ;;
    string)
      ! rr_code_has_launch "$tok" || return 0
      # `bash -c 'eval "$1"' _ '…'`: 残りの引数は、実行する文字列の中の `$1` / `$@`
      for tok in "${w[@]:$((i + 1))}"; do ! rr_has_names "$tok" || rr_said_arg "$tok"; done
      return 1
      ;;
    script)
      if rr_is_script "$tok"; then rr_launches "${w[@]:$((i + 1))}"; return $?; fi
      case "$tok" in
        "$RR_M<"*) rr_piped "${tok#"$RR_M<"}"; return 1 ;;
        /dev/stdin) : ;;
        *)
          case "$tok" in "$RR_M"*"$RR_N") ! rr_variable_is_launch "$tok" "${w[@]:$((i + 1))}" || return 0 ;; esac
          rr_ran r "$tok"
          rr_passed_args_are_launch "$((i + 1))"
          return $?
          ;;
      esac
      ;;
  esac
  rr_stdin_is_launch || return 1
}

# 標準入力の本文を実行する: 自分の heredoc / here-string があればそれ、`<` ならそのファイル（`< <(…)` なら
# その出力）、パイプなら前の段の出力。どれでもなければ `{ bash; } <<EOF` のように外側から受けるので、同じ本文の全部を見る
rr_stdin_is_launch() {
  local k
  if [ "${#fed[@]}" -gt 0 ]; then
    for k in "${fed[@]}"; do ! rr_code_has_launch "$k" || return 0; done
    return 1
  fi
  case "$from" in
    '')
      [ -n "$pipe" ] || RR_OUTER=1
      RR_PIPED[${#RR_PIPED[@]}]="${pipe:-$((off + 1)),$end}"
      ;;
    "$RR_M<"*) rr_piped "${from#"$RR_M<"}" ;;
    *) rr_ran r "$from" ;;
  esac
  return 1
}

# `git` のうち、引数をシェルで実行するもの（`submodule foreach` / `bisect run` / `rebase --exec`）
rr_git_is_launch() { # <git の次の位置>
  local i="$1" k sub code=""
  while [ "$i" -lt "$n" ]; do
    case "${w[$i]}" in
      -C | -c | --git-dir | --work-tree | --namespace) i=$((i + 2)) ;;
      -*) i=$((i + 1)) ;;
      *) break ;;
    esac
  done
  sub="${w[$i]:-}"
  i=$((i + 1))
  case "$sub" in
    submodule | bisect)
      for k in foreach run; do
        while [ "$i" -lt "$n" ]; do case "${w[$i]}" in -*) i=$((i + 1)) ;; *) break ;; esac; done
        case "$sub ${w[$i]:-}" in "submodule foreach" | "bisect run") i=$((i + 1)); sub=code ;; esac
      done
      [ "$sub" = code ] && [ "$i" -lt "$n" ] || return 1
      # 語が 1 つならコマンドの文字列、2 つ以上なら 1 語ずつの引数
      if [ "$((i + 1))" -eq "$n" ]; then code="${w[$i]}"; else for k in "${w[@]:$i}"; do rr_requote "$k"; code="$code $RR_Q"; done; fi
      rr_code_has_launch "$code"
      return $?
      ;;
    rebase)
      for k in "${w[@]:$i}"; do
        [ "$code" != next ] || { ! rr_code_has_launch "$k" || return 0; code=""; continue; }
        case "$k" in
          -x | -ix | --exec) code=next ;;
          --exec=*) ! rr_code_has_launch "${k#--exec=}" || return 0 ;;
          -x*) ! rr_code_has_launch "${k#-x}" || return 0 ;;
        esac
      done
      ;;
  esac
  return 1
}

# 知らないコマンドへ渡す文字列（引数・標準入力の本文・パイプで受ける出力）に起動があるか。シェルへ渡すかは名前から
# 分からないので、渡すものとして読む。最初の区切りより前は、引数そのもの（`x "bash …/multi-review.sh"` のような
# 言及）と見分けられないので数えない
rr_passed_args_are_launch() { # <最初の引数の位置>
  local k
  for k in "${w[@]:$1}"; do
    rr_hand "$k"
    ! rr_tail_has_launch "$k" || return 0
  done
  return 1
}

rr_passed_text_is_launch() { # <最初の引数の位置>
  local k x low=""
  ! rr_passed_args_are_launch "$1" || return 0
  for k in ${fed[@]+"${fed[@]}"}; do ! rr_code_has_launch "$k" || return 0; done
  for x in $pipe; do [ -n "$low" ] && [ "$low" -le "${x%,*}" ] || low="${x%,*}"; done
  [ -n "$low" ] || return 1
  # 前の段の出力は、積んだばかりのもの。番号が範囲より前になったら終える
  k="${#RR_SAID[@]}"
  while [ "$k" -gt 0 ]; do
    k=$((k - 1))
    [ "${RR_SAID_BY[$k]}" -ge "$low" ] || return 1
    rr_in_range "${RR_SAID_BY[$k]}" "$pipe" || continue
    ! rr_said_has_launch "${RR_SAID[$k]}" || return 0
  done
  return 1
}

rr_in_range() { # <番号> <範囲の列（`3,5 8,9`）>
  local x
  for x in $2; do [ "$1" -lt "${x%,*}" ] || [ "$1" -gt "${x#*,}" ] || return 0; done
  return 1
}

# 実行されるかどうかを決められない文字列。heredoc の本文（改行で終わる）は全部、ほかは最初の区切りより後ろを読む
rr_said_has_launch() { # <文字列>
  case "$1" in *"$RR_NL") rr_code_has_launch "$1" ;; *) rr_tail_has_launch "$1" ;; esac
}

# コマンド 1 つが起動か（rc 0 = 起動）。rr_text_has_launch の変数を使う:
#   w = 語 / as = 前置の代入 / fed = 標準入力の本文 / from = `<` のファイル / pipe = パイプの前の段の番号 / outs = 書き出した
#   ファイル / no = 番号 / ack = このコマンドの環境に通過口があるか
rr_command_is_launch() {
  local n=${#w[@]} i k rest="" head tok
  # 前置の代入は、`x='…' bash -c 'eval "$x"'` のように起こしたシェルの中で読める
  for k in ${as[@]+"${as[@]}"}; do rr_remember_word "$k"; done
  [ "$n" -gt 0 ] || { [ -z "$from" ] || rr_ran o "$from"; return 1; }
  rr_skip_prefix 0 "${w[@]}"
  i="$RR_I"
  for k in "${w[@]:0:$i}"; do case "$k" in [A-Za-z_]*=*) rr_remember_word "$k" ;; esac; done # `env x=… bash`
  [ -z "$RR_SEG_ACK" ] || ack="$RR_SEG_ACK"
  if [ "$i" -ge "$n" ]; then
    [ -z "$from" ] || rr_ran r "$from" # `exec < r.sh` の後の `bash`
    return 1
  fi
  head="${w[$i]}"
  i=$((i + 1))
  # 起動の位置にある値の分からない展開（`$SUDO bash …` / `${x:+sudo }bash …`）は、次がシェルなら空として読む
  case "$head" in
    "$RR_M"[!\"]*"$RR_N")
      tok="${head#"$RR_M"}"
      if [ "$i" -lt "$n" ] && rr_is_shell "${w[$i]}" && ! rr_last "${tok%"$RR_N"}"; then head="${w[$i]}"; i=$((i + 1)); fi
      ;;
    "$RR_M"*"$RR_N"*) ! rr_is_shell "${head##*"$RR_N"}" || head="${head##*"$RR_N"}" ;;
  esac
  if rr_is_script "$head"; then rr_launches "${w[@]:$i}"; return $?; fi
  if rr_is_shell "$head"; then rr_shell_is_launch "$i"; return $?; fi
  case "$head" in
    source | .)
      head="${w[$i]:-}"
      if rr_is_script "$head"; then rr_launches "${w[@]:$((i + 1))}"; return $?; fi
      case "$head" in
        "$RR_M<"*) rr_piped "${head#"$RR_M<"}" ;;
        /dev/stdin) rr_stdin_is_launch; return $? ;;
        *) rr_ran r "$head" ;;
      esac
      return 1
      ;;
    eval) rr_code_has_launch "${w[*]:$i}"; return $? ;;
    trap)
      [ "${w[$i]:-}" != -- ] || i=$((i + 1))
      rr_code_has_launch "${w[$i]:-}"
      return $?
      ;;
    ssh | */ssh)
      ack=0 # 接続先へは環境が届かない
      while [ "$i" -lt "$n" ]; do
        case "${w[$i]}" in
          -[BbcDEeFIiJLlmOoPpQRSWw]) i=$((i + 2)) ;;
          -*) i=$((i + 1)) ;;
          *) break ;;
        esac
      done
      i=$((i + 1)) # 接続先
      [ "$i" -lt "$n" ] || { rr_stdin_is_launch; return $?; }
      ! rr_code_has_launch "${w[*]:$i}" || return 0
      # `ssh host 'bash -s' <<EOF`: 標準入力の本文を読むシェル
      case " ${w[*]:$i}" in *[\ /]bash* | *[\ /]sh* | *[\ /]zsh*) ;; *) return 1 ;; esac
      rr_stdin_is_launch
      return $?
      ;;
    echo | printf)
      # 出力。標準入力から読むシェルと、書き出したファイルの実行が読む
      rest="${w[*]:$i}"
      rr_worth_saying "$rest" || return 1
      if [ "$head" = printf ]; then
        printf -v rest '%s\n' "${w[@]:$i}"
        rest="${rest%"$RR_NL"}"
      fi
      rr_said "$rest"
      return 1
      ;;
    export | declare | typeset | local | readonly)
      while [ "$i" -lt "$n" ]; do
        case "${w[$i]}" in [A-Za-z_]*=*) rr_remember_word "${w[$i]}" ;; esac
        i=$((i + 1))
      done
      return 1
      ;;
    read)
      # `read -r -d '' x <<EOF`: 標準入力の本文が値になる
      [ "${#fed[@]}" -gt 0 ] || return 1
      for k in "${w[@]:$i}"; do case "$k" in -*) : ;; *) rr_remember "$k" "${fed[0]%"$RR_NL"}" s ;; esac; done
      return 1
      ;;
    tee | */tee)
      while [ "$i" -lt "$n" ]; do
        case "${w[$i]}" in -*) : ;; *) rr_wrote "${w[$i]}" ;; esac
        i=$((i + 1))
      done
      return 1
      ;;
    mv | cp | ln | install)
      # 書き出したファイルの名前を替えてから実行する形
      tok="${w[$((n - 1))]}"
      for k in "${w[@]:$i:$((n - 1 - i))}"; do
        RR_MOVED[${#RR_MOVED[@]}]="$k"
        RR_MOVED_TO[${#RR_MOVED_TO[@]}]="$tok"
        [ "$k" != /dev/stdin ] || rr_wrote "$tok"
      done
      return 1
      ;;
    git | */git) ! rr_git_is_launch "$i" || return 0 ;;
    tmux | screen | watch | parallel | script | su | flock)
      # 引数の文字列をコマンドとして実行する
      for k in "${w[@]:$i}"; do
        case "$k" in *[[:space:]]*) ! rr_code_has_launch "$k" || return 0 ;; esac
      done
      ;;
    "$RR_M"*"$RR_N")
      tok="${head#"$RR_M"}"
      tok="${tok%"$RR_N"}"
      if rr_last "${tok#\"}"; then
        ! rr_variable_is_launch "$head" "${w[@]:$i}" || return 0
        rr_ran r "$head"
      else
        case "$head" in "$RR_M\""[!@*]*) : ;; *) RR_OPAQUE=1 ;; esac
      fi
      ;;
    */*) rr_ran r "$head" ;;
    make | gmake | just | npm | pnpm | yarn)
      # 名前を書かずに実行するファイル
      for k in Makefile makefile GNUmakefile justfile Justfile package.json; do rr_ran r "$k"; done
      ;;
  esac
  rest="${w[*]:$i}"
  if rr_has_names "$rest"; then
    # このコマンドの出力に出うる文字列（`python3 -c 'print("…")' | bash`）
    for k in "${w[@]:$i}"; do ! rr_has_names "$k" || rr_said_arg "$k"; done
  fi
  if rr_is_interpreter "$head"; then
    k="$i"
    while [ "$k" -lt "$n" ]; do # 本文の書き出し先になりうるので、スクリプトのファイルも覚える
      case "${w[$k]}" in -* | *[[:space:]]*) k=$((k + 1)) ;; *) rr_ran p "${w[$k]}"; break ;; esac
    done
    rest="$rest${fed[*]-}"
    ! rr_has_names "$rest" || RR_MADE[${#RR_MADE[@]}]="$rest"
    rr_spawns "$rest" || return 1
  elif rr_takes_text "$head"; then
    return 1
  fi
  # `xargs bash -c '…'` / `find … -exec bash -c '…' \;` / `docker exec -i … sh <<EOF`: 途中の語のシェルが
  # 実行する文字列と、標準入力の本文
  case "$rest" in
    *sh*)
      k="$i"
      while [ "$k" -lt "$n" ]; do
        k=$((k + 1))
        rr_is_shell "${w[$((k - 1))]}" || continue
        rr_shell_operand "${w[@]:$k}"
        case "$RR_SH_MODE" in
          string) ! rr_code_has_launch "${w[$((k + RR_SH_I))]:-}" || return 0 ;;
          stdin)
            [ -z "${fed[*]-}$from$pipe" ] || ! rr_stdin_is_launch || return 0
            rr_ran r '*' # `… | xargs bash`: どのファイルか分からない
            ;;
          script)
            tok="${w[$((k + RR_SH_I))]}"
            case "$tok" in
              */*) if rr_is_script "$tok"; then rr_launches "${w[@]:$((k + RR_SH_I + 1))}"; return $?; fi ;;
              *'{}'*) tok='*' ;;
            esac
            rr_ran r "$tok"
            ;;
        esac
      done
      ;;
  esac
  rr_hand "$head"
  rr_passed_text_is_launch "$i"
}

# 出力した文字列を覚えておく必要があるか。書き出しのある本文では、起動の名前が無くても（別のファイルを実行しうるので）覚える
rr_worth_saying() { # <文字列>
  [ "$RR_WRITES" -eq 1 ] || rr_may_launch "$1" || rr_is_open "$1"
}

rr_said() { # <文字列> — 今のコマンドの番号で覚える
  RR_SAID[${#RR_SAID[@]}]="$1"
  RR_SAID_BY[${#RR_SAID_BY[@]}]="$no"
}

# コマンドの引数・変数の値にある文字列。空白が無く、起動スクリプトの名前で終わる語（`grep x "$P/multi-agent.sh"`）は
# 読むファイルの名前で、出力される文字列ではない。空白も展開も無い語も、名前だけの言及
rr_said_arg() { # <文字列>
  case "$1" in
    *[[:space:]]*) : ;;
    *multi-review.sh | *multi-agent.sh | *codex-review.sh) return 0 ;;
    *"$RR_M"*) : ;;
    *) return 0 ;;
  esac
  rr_said "$1"
}

rr_note_words() { # <今のコマンドの語...> → RR_CMDS
  local IFS="$RR_SP"
  RR_CMDS[$no]="$*"
}

rr_hand_words() { # <番号> — そのコマンドの語を、実行したファイルの候補として積む
  local IFS="$RR_SP" f
  set -f
  # shellcheck disable=SC2086 # RR_SP で区切った語へ戻す
  for f in ${RR_CMDS[$1]}; do rr_ran c "$f"; done
  set +f
  RR_CMDS[$1]=""
}

rr_wrote() { # <今のコマンドが書き出したファイル>（端末・捨て先は除く）
  case "$1" in /dev/*) return 0 ;; esac
  outs[${#outs[@]}]="$1"
}

# 今のコマンドが書き出したファイルへ、何の文字列が入りうるか。自分の文字列（番号が同じもの）のほかに、パイプの
# 前の段の出力（RR_WROTE_IN の範囲）と、引数のファイルの中身（`cat a > b`。RR_MOVED）が入る。語の無い
# コマンドは `{ …; } > f` のようなまとまりのリダイレクトなので、`exec > f` と同じく、同じ本文の全部を見る
rr_note_writer() {
  local f k in="$pipe"
  case "${#w[@]}${w[0]-}" in 0 | 1exec) in="$((off + 1)),$end" ;; esac
  for f in "${outs[@]}"; do
    RR_WROTE[${#RR_WROTE[@]}]="$f"
    RR_WROTE_BY[${#RR_WROTE_BY[@]}]="$no"
    RR_WROTE_IN[${#RR_WROTE_IN[@]}]="$in"
  done
  # 組の数が多すぎれば、どのファイルも実行したものとして扱う
  if [ "$((${#w[@]} * ${#outs[@]}))" -gt 20000 ]; then rr_ran r '*'; return 0; fi
  for f in "${outs[@]}"; do
    for k in ${w[@]+"${w[@]:1}"}; do
      case "$k" in *"$RR_NL"*) continue ;; esac
      RR_MOVED[${#RR_MOVED[@]}]="$k"
      RR_MOVED_TO[${#RR_MOVED_TO[@]}]="$f"
    done
  done
}

# 通過口の変数に触れる本文（`unset` / `=0` / `export -n`）か。値を読むだけの展開（字句解析の印）は触れていない
rr_touches_ack() { # <ff_lex_commands の結果>
  local s="$1" pre
  while :; do
    case "$s" in *FF_REVIEW_ROUND_ACK*) : ;; *) return 1 ;; esac
    pre="${s%%FF_REVIEW_ROUND_ACK*}"
    s="${s:$((${#pre} + 19))}"
    case "$pre" in *"$RR_M" | *"$RR_M\"") : ;; *) return 0 ;; esac
    case "$s" in "$RR_N"*) : ;; *) return 0 ;; esac
  done
}

# 空かもしれない変数の既定値（`x=; bash -c "${x:-…}"`）を、x の値の 1 つとして覚える。どの代入よりも前に来るので、
# 「最後の代入」を引く所には影響しない。番号 0 のコマンドは無いので、出力した文字列とは読まれない
rr_remember_default() { # <NAME=値>。rr_text_has_launch の no を使う
  local no=0
  case "$1" in
    *multi-review.sh* | *multi-agent.sh* | *codex-review.sh*) : ;;
    *"$RR_M("*) return 0 ;; # 中身の分からない置換
    *"$RR_M"*) : ;;
    *) return 0 ;;
  esac
  rr_remember "${1%%=*}" "${1#*=}" s
}

# 本文 1 つに起動があるか（rc 0 = ある）。区間・語・引用符・置換・コメント・heredoc の読み方はすべて共有の
# 字句解析 ff_lex_commands の結果で、ここは「どの語を実行するか」だけを決める。
rr_text_has_launch() { # <本文>
  # 通過口（ACK）は、この本文を実行するコマンドの環境から引き継ぐ
  local inherit="$ack"
  local recs r op="" off="$RR_TOP" no="$RR_TOP" end="$RR_TOP" found=1 ack=0 from="" pipe="" arr="" arr_type="" arr_join=0
  local w as fed elems outs
  RR_BUDGET=$((RR_BUDGET - 1))
  if [ "$RR_BUDGET" -lt 0 ]; then
    # 読む本文が多すぎる入力は素朴な分割で読み、それも多すぎれば読まずに数える側へ倒す
    RR_OPAQUE=1
    [ "$RR_BUDGET" -gt -256 ] || ! rr_has_names "$1" || return 0
  fi
  if [ "$RR_BUDGET" -lt 0 ] || ! recs="$(ff_lex_commands "$1" 2>/dev/null && printf 'C%s' "$RR_RS")"; then
    [ "$RR_WRITES" -eq 0 ] || RR_RAW="${RR_RAW}${RR_NL}$1"
    rr_has_names "$1" || return 1
    rr_naive_has_launch "$1"
    return $?
  fi
  ! rr_touches_ack "$recs" || inherit=0
  w=() as=() fed=() elems=() outs=()
  while IFS= read -r -d "$RR_RS" r; do
    case "$r" in
      N*) end=$((off + ${r#N})); RR_TOP="$end" ;;
      D*) rr_remember_default "${r#D}" ;;
      C)
        [ -z "$arr" ] || rr_remember_list
        if [ "$no" -gt "$off" ]; then
          [ "$RR_WRITES" -eq 0 ] || rr_note_words ${w[@]+"${w[@]}"}
          ! rr_command_is_launch || found=0
          [ "${#outs[@]}" -eq 0 ] || rr_note_writer
        fi
        no=$((no + 1))
        w=() as=() fed=() outs=() ack="$inherit" from="" pipe=""
        ;;
      W*) w[${#w[@]}]="${r#W}" ;;
      A*)
        as[${#as[@]}]="${r#A}"
        case "$r" in AFF_REVIEW_ROUND_ACK=1) ack=1 ;; AFF_REVIEW_ROUND_ACK[+=]*) ack=0 ;; esac
        ;;
      L* | F*)
        [ -z "$arr" ] || rr_remember_list
        arr_type="${r:0:1}"
        arr="${r:1}"
        ;;
      E*) elems[${#elems[@]}]="${r#E}" ;;
      J) arr_join=1 ;;
      P*) r="${r#P}"; pipe="${pipe:+$pipe }$((${r%,*} + off)),$((${r#*,} + off))" ;;
      R*) op="${r#R}" ;;
      T*)
        r="${r#T}"
        case "$op" in
          '<<' | '<<<' | '0<<' | '0<<<')
            fed[${#fed[@]}]="$r"
            case "$r" in *"$RR_NL") : ;; *) r="$r$RR_NL" ;; esac # here-string も改行で終わる
            ! rr_worth_saying "$r" || rr_said "$r"
            ;;
          '<' | '0<') from="$r" ;;
          *'>' | *'>|')
            rr_wrote "$r"
            case "$op$r" in 2* | *">$RR_M>"*) : ;; *) RR_FILED[$no]=1 ;; esac
            ;;
        esac
        ;;
    esac
  done <<EOF
$recs
EOF
  return "$found"
}

# 範囲の列に入る番号を RR_COV へ作る（番号ごとに、入る範囲の数）
rr_cover() { # <範囲の列...>
  local x b c d
  d=()
  RR_COV=()
  for x in $*; do
    b="${x%,*}"
    c=$((${x#*,} + 1))
    d[$b]=$((${d[$b]:-0} + 1))
    d[$c]=$((${d[$c]:-0} - 1))
  done
  x=0
  c=0
  while [ "$x" -le "$RR_TOP" ]; do
    c=$((c + ${d[$x]:-0}))
    RR_COV[$x]="$c"
    x=$((x + 1))
  done
}

# 実行した文字列のうち、中で実行するファイルをまだ読んでいないものを、変数の値を入れて 1 つの本文にまとめて読む
# （1 つずつ読むと、文字列の数だけ awk を起こす）。中にまた実行する文字列があれば、無くなるまで繰り返す
rr_later_is_launch() {
  local code
  while [ "${#RR_LATER[@]}" -gt 0 ]; do
    RR_FILLED=""
    for code in "${RR_LATER[@]}"; do
      RR_FILL_LEFT=16
      rr_fill "" "$code"
    done
    RR_LATER=()
    ! rr_text_has_launch "$RR_FILLED" || return 0
  done
  return 1
}

# 印を、この本文で代入した値へ替えた文字列を RR_FILLED の後ろへ足す（値が 2 つ以上ある変数は、値ごとに 1 つずつ）。
# 組み合わせが多すぎれば、どのファイルも実行したものとして扱う
rr_fill() { # <読み終えた前半> <残り>
  local out="$1" rest="$2" at
  while rr_mark "$rest"; do
    out="${out}${RR_PRE}"
    rest="$RR_REST"
    if rr_last "$RR_NAME"; then
      at="$RR_LAST"
      while [ -n "$at" ]; do
        RR_FILL_LEFT=$((RR_FILL_LEFT - 1))
        if [ "$RR_FILL_LEFT" -lt 0 ]; then rr_ran r '*'; return 0; fi
        rr_fill "$out" "${RR_VAR_VALUES[$at]}${rest}"
        at="${RR_VAR_PREV[$at]}"
      done
      return 0
    fi
    case "$RR_NAME" in '' | *[!$RR_ID@*]*) RR_NAME=_ ;; esac
    out="${out}\${${RR_NAME}}"
  done
  RR_FILLED="${RR_FILLED}${out}${rest}${RR_NL}${RR_NL}"
}

# 積んだ文字列とファイルのうち、この本文の中で実行されるものに起動があるか（rc 0 = ある）。シェルが標準入力から
# 読む範囲のコマンドの出力（ファイルへ書いた分を除く）と、実行したファイルへ書いた文字列を読む
rr_output_is_launch() {
  local again=1 round=0 k f by any=0 loop=0 names="$RR_RS" scripts="$RR_RS" run_in globs cov run_by spawn_by
  local ran_at=0 wrote_at=0 moved_at=0 off=0 ack=0 # 出力やファイルを経た起動へは、通過口を引き継がない
  globs=()
  [ "${#RR_SAID[@]}" -gt 0 ] || return 1
  # 実行した文字列の中で別のファイルを実行しうるので、新しく実行と読んだものが無くなるまで見る。16 段より先は読まずに数える
  while [ "$again" -eq 1 ]; do
    again=0
    round=$((round + 1))
    [ "$round" -le 16 ] || return 0
    # 照合は書き出したファイルがあるときだけ行う
    [ "${#RR_WROTE[@]}" -eq 0 ] || ! rr_later_is_launch || return 0
    rr_cover ${RR_PIPED[@]+"${RR_PIPED[@]}"}
    cov=("${RR_COV[@]}")
    run_by=() spawn_by=() run_in=()
    [ "${#RR_WROTE[@]}" -eq 0 ] || rr_match_files
    rr_cover ${run_in[@]+"${run_in[@]}"}
    k=0
    while [ "$k" -lt "${#RR_SAID[@]}" ]; do
      by="${RR_SAID_BY[$k]}"
      if [ -n "${RR_SAID[$k]}" ] && rr_said_is_run "$k"; then
        f="${RR_SAID[$k]}"
        RR_SAID[$k]=""
        again=1
        ! rr_code_has_launch "$f" || return 0
      fi
      k=$((k + 1))
    done
  done
  if [ "$RR_OPAQUE" -eq 1 ]; then
    # 中身の分からない文字列を実行する本文（`eval "$1"` / `bash -c "$(…)"` / `"$@"`）では、どの文字列が実行されるかを
    # 決められない
    for k in "${RR_SAID[@]}"; do ! rr_said_has_launch "$k" || return 0; done
  fi
  # シェル以外の処理系が書き出して、後で実行する形（書き出し先は本文の中の名前で見る）
  [ "${#RR_MADE[@]}" -gt 0 ] || return 1
  names="${RR_MADE[*]}"
  for f in ${RR_RAN[@]+"${RR_RAN[@]}"}; do
    case "$f" in r*) rr_file_base "${f#r}" ;; *) continue ;; esac
    case "$RR_BASE" in '' | *"$RR_M"*) continue ;; esac
    case "$names" in *"$RR_BASE"*) : ;; *) continue ;; esac
    for k in "${RR_MADE[@]}"; do
      case "$k" in *"$RR_BASE"*) ! rr_code_has_launch "$k" || return 0 ;; esac
    done
  done
  return 1
}

# 実行したファイルと書き出したファイルを名前で照合し、中身が実行されるコマンドの番号（run_by）と、その前の段の範囲
# （run_in）、シェル以外の処理系が読むファイルへ書いたコマンドの番号（spawn_by）を作る。rr_output_is_launch の変数を使う
rr_match_files() {
  local k=0 f
  # `cat a.sh | bash` / `eval "$(cat a.sh)"`: シェルが読む出力を作ったコマンドの引数のファイルは、実行したものとして扱う
  while [ "$k" -lt "$RR_TOP" ]; do
    k=$((k + 1))
    f="${RR_CMDS[$k]-}"
    [ -n "$f" ] || continue
    case "${cov[$k]}$RR_OPAQUE$f" in 00* | 01[!c]*) continue ;; 01cat"$RR_SP"* | [1-9]*) : ;; *) continue ;; esac
    rr_hand_words "$k"
  done
  while [ "$ran_at" -lt "${#RR_RAN[@]}" ]; do
    f="${RR_RAN[$ran_at]}"
    ran_at=$((ran_at + 1))
    rr_file_base "${f:1}"
    case "$f$RR_BASE" in
      ?) continue ;;
      h*) ! rr_is_document "$RR_BASE" || continue ;;
      o*) [ "$RR_OUTER" -eq 1 ] || continue ;;
      p*) scripts="${scripts}${RR_BASE}${RR_RS}"; continue ;;
    esac
    case "$RR_BASE" in
      '') continue ;;
      '*') case "$f" in 'r*') any=1 ;; h*) : ;; *) loop=1 ;; esac ;;
      *[*?[]*)
        # 1 バイトずつ読むので、`?` と `[…]` は日本語の 1 文字に当たらない。どちらも `*` として照合する
        k="${RR_BASE//\?/*}"
        globs[${#globs[@]}]="${k//\[*\]/*}"
        ;;
      # `g() { bash "$1"; }`: どのファイルか分からない
      "$RR_M"*"$RR_N") k="${RR_BASE#"$RR_M"}"; case "$f" in r*) rr_last "${k%"$RR_N"}" || any=1 ;; esac ;;
    esac
    names="${names}${RR_BASE}${RR_RS}"
  done
  # 綴りの違う glob が多すぎれば、どのファイルも実行したものとして扱う
  [ "${#globs[@]}" -le 64 ] || any=1
  while [ "$wrote_at" -lt "${#RR_WROTE[@]}" ]; do
    rr_file_base "${RR_WROTE[$wrote_at]}"
    RR_WROTE[$wrote_at]="$RR_BASE"
    wrote_at=$((wrote_at + 1))
  done
  while [ "$moved_at" -lt "${#RR_MOVED[@]}" ]; do
    rr_file_base "${RR_MOVED[$moved_at]}"
    RR_MOVED[$moved_at]="$RR_BASE"
    rr_file_base "${RR_MOVED_TO[$moved_at]}"
    RR_MOVED_TO[$moved_at]="$RR_BASE"
    moved_at=$((moved_at + 1))
  done
  # 移した先（`mv a b` / `cat a > b`）を実行するなら、移す前のファイルも実行したものとして扱う。後ろから見るので、
  # 続けて移した形にも 1 回で届く
  k="${#RR_MOVED[@]}"
  while [ "$k" -gt 0 ]; do
    k=$((k - 1))
    [ -n "${RR_MOVED[$k]}" ] && rr_name_is_run "${RR_MOVED_TO[$k]}" || continue
    names="${names}${RR_MOVED[$k]}${RR_RS}"
    RR_MOVED[$k]=""
  done
  k=0
  while [ "$k" -lt "${#RR_WROTE[@]}" ]; do
    f="${RR_WROTE[$k]}"
    if rr_name_is_run "$f"; then
      run_by[${RR_WROTE_BY[$k]}]=1
      run_in[${#run_in[@]}]="${RR_WROTE_IN[$k]}"
    fi
    case "$scripts" in *"${RR_RS}${f}${RR_RS}"*) spawn_by[${RR_WROTE_BY[$k]}]=1 ;; esac
    k=$((k + 1))
  done
}

rr_said_is_run() { # <RR_SAID の位置> — rr_output_is_launch の変数を使う
  if [ "${cov[$by]:-0}" -gt 0 ] && [ -z "${RR_FILED[$by]-}" ]; then return 0; fi
  [ -z "${run_by[$by]-}" ] || return 0
  [ "${RR_COV[$by]:-0}" -eq 0 ] || return 0
  [ -n "${spawn_by[$by]-}" ] && rr_spawns "${RR_SAID[$1]}"
}

rr_name_is_run() { # <ファイルの名前> — 実行したファイルか、読めなかった文字列の中に出てくる名前か
  local g
  [ -n "$1" ] || return 1
  [ "$any" -eq 0 ] || return 0
  [ "$loop" -eq 0 ] || rr_is_document "$1" || return 0
  case "$names" in *"${RR_RS}$1${RR_RS}"*) return 0 ;; esac
  for g in ${globs[@]+"${globs[@]}"}; do
    # shellcheck disable=SC2254 # `bash *.sh` の綴りをパターンとして当てる
    case "$1" in $g) return 0 ;; esac
  done
  case "$RR_RAW" in *"$1"*) return 0 ;; esac
  return 1
}

# bash の起動コマンドがレビューの巡を始めるか。
rr_bash_is_launch() { # <command>
  local ack=0
  # 印と記号だけで切り分けるので、1 バイトずつ読む（UTF-8 のロケールでは、同じ本文に 2 倍の時間がかかる）
  local LC_ALL=C
  RR_ACK=0
  RR_CONTINUE_MODE=""
  RR_CONTINUE_CMD=""
  # スクリプト名が無ければ起動になりえない（Bash の呼び出しの大半は字句解析の awk を起こさない）
  rr_has_names "$1" || return 1
  rr_begin "$1"
  rr_text_has_launch "$1" || rr_output_is_launch || return 1
  case "$1" in
    *--continue-review*)
      RR_CONTINUE_MODE="cmd"
      RR_CONTINUE_CMD="$1"
      ;;
  esac
  return 0
}

rr_agent_is_launch() {
  local subagent prompt line
  RR_ACK=0
  subagent="$(printf '%s' "$input" | jq -r '.tool_input.subagent_type // ""' 2>/dev/null)"
  prompt="$(printf '%s' "$input" | jq -r '.tool_input.prompt // ""' 2>/dev/null)"
  # Windows の jq.exe は改行を \r\n で出す。落とさないと、最後の行以外に置いた
  # FF_REVIEW_ROUND_ACK=1 が `…=1\r` になって一致せず、抜け道が効かない（Issue `#2017`）
  prompt="${prompt//$'\r'/}"
  if [ -n "$prompt" ] && is_delegated_review_prompt "$prompt"; then
    RR_CONTINUE_MODE="delegated"
  elif ! is_review_lock_type "$subagent"; then
    return 1
  fi
  while IFS= read -r line; do
    [ "$line" = "FF_REVIEW_ROUND_ACK=1" ] && RR_ACK=1
  done <<EOF
$prompt
EOF
  return 0
}

# 記録を読む。RR_HEADS（改行区切りの異なる HEAD）/ RR_COUNT を設定。書式違反は rc 1。
rr_read() { # <file>
  local out
  [ -r "$1" ] || return 1
  out="$(awk -v hdr="$RR_HEADER" '
    NR == 1 { if ($0 != hdr) { bad = 1; exit } next }
    /^[[:space:]]*$/ { next }
    {
      if (split($0, f, "\t") != 3 || f[1] !~ /^[0-9]+$/ || f[2] !~ /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]+$/ || f[3] !~ /^[0-9]+$/) { bad = 1; exit }
      if (!(f[2] in seen)) { seen[f[2]] = 1; print f[2] }
    }
    END { if (NR == 0) bad = 1; if (bad) exit 3 }' "$1" 2>/dev/null)" || return 1
  RR_HEADS="$out"
  RR_COUNT=0
  [ -n "$out" ] && RR_COUNT="$(printf '%s\n' "$out" | grep -c . 2>/dev/null | tr -d '[:space:]')"
  case "$RR_COUNT" in
    '' | *[!0-9]*) return 1 ;;
  esac
  return 0
}

# RR_HEADS を現在の HEAD の系列（祖先または同一）の記録だけへ絞る。RR_HEADS / RR_COUNT を
# 設定し直し、外した件数を RR_DROPPED に置く。祖先でないと確定した記録（rc 1）だけを外し、
# 判定に失敗した記録（rc 1 以外）は数える側へ残す（Issue `#2094`）。
rr_filter_lineage() { # <repo root> <現在の HEAD>
  local h rc kept="" n=0
  RR_DROPPED=0
  while IFS= read -r h; do
    [ -n "$h" ] || continue
    rc=0
    git -C "$1" merge-base --is-ancestor "$h" "$2" >/dev/null 2>&1 || rc=$?
    if [ "$rc" -eq 1 ]; then
      RR_DROPPED=$((RR_DROPPED + 1))
      continue
    fi
    kept="${kept}${h}
"
    n=$((n + 1))
  done <<EOF
$RR_HEADS
EOF
  RR_HEADS="$kept"
  RR_COUNT="$n"
}

rr_append() { # <file> <round> <head>
  local now tmp
  now="$(date -u +%s 2>/dev/null)"
  case "$now" in
    '' | *[!0-9]*) now=0 ;;
  esac
  if [ -e "$1" ]; then
    printf '%s\t%s\t%s\n' "$2" "$3" "$now" >> "$1" 2>/dev/null
    return $?
  fi
  tmp="${1}.tmp.$$"
  { printf '%s\n' "$RR_HEADER"; printf '%s\t%s\t%s\n' "$2" "$3" "$now"; } > "$tmp" 2>/dev/null || {
    rm -f "$tmp" 2>/dev/null
    return 1
  }
  mv "$tmp" "$1" 2>/dev/null || { rm -f "$tmp" 2>/dev/null; return 1; }
}

# 残件数（deny 文へ載せる）。空 = 不明。
ff_review_round_residual() { # <記録ファイル>
  local f raw folded
  f="${1%.tsv}.residual"
  [ -r "$f" ] || return 0
  raw="$(sed -n 's/^raw=//p' "$f" 2>/dev/null | head -n 1)"
  folded="$(sed -n 's/^folded=//p' "$f" 2>/dev/null | head -n 1)"
  case "$raw" in '' | *[!0-9]*) raw="" ;; esac
  case "$folded" in '' | *[!0-9]*) folded="" ;; esac
  if [ "${FF_JEV_MODE:-off}" = "on" ] && [ -n "$folded" ]; then
    printf '%s 件（重複 finding の畳み込み後）' "$folded"
  elif [ -n "$raw" ]; then
    printf '%s 件' "$raw"
  fi
}

rr_warn() { # <本文>
  RR_NOTE="ℹ️ ff-dev-toolkit guard（レビュー巡回カウンタ）: $1"
}

# git common dir の物理パス。解決できなければ rc 1。置き場の名前は呼び出し側が足す
# （巡回上限は ff-review-rounds、実施した巡は ff-review-conducted。同じ解決を複製しない）。
rr_git_common_dir() { # <repo root>
  local c
  c="$(git -C "$1" rev-parse --git-common-dir 2>/dev/null)" || return 1
  [ -n "$c" ] || return 1
  case "$c" in
    /*) : ;;
    # Windows の git は linked worktree で `C:/repo/.git` を返す（Git Bash / Cygwin のときだけ。Issue `#2018`）
    [A-Za-z]:/*) case "${OSTYPE:-}" in msys* | cygwin*) : ;; *) c="$1/$c" ;; esac ;;
    *) c="$1/$c" ;;
  esac
  c="$(cd "$c" 2>/dev/null && pwd -P 2>/dev/null)" || return 1
  [ -n "$c" ] || return 1
  printf '%s' "$c"
}

# 記録の置き場（`<git common dir>/ff-review-rounds`）。解決できなければ rc 1。
rr_store_dir() { # <repo root>
  local c
  c="$(rr_git_common_dir "$1")" || return 1
  printf '%s/ff-review-rounds' "$c"
}

# 統合ブランチ（develop / main / いずれかのリモートの既定ブランチ）か。
rr_is_integration_branch() { # <repo root> <branch>
  local r d
  case "$2" in
    develop | main) return 0 ;;
  esac
  for r in $(git -C "$1" remote 2>/dev/null); do
    d="$(git -C "$1" symbolic-ref -q --short "refs/remotes/${r}/HEAD" 2>/dev/null)" || continue
    [ "${d#"${r}"/}" = "$2" ] && return 0
  done
  return 1
}

# 継続再レビュー（--continue-review）が収束済み親証跡に対する有効な継続かを検証する。
# 成功時は rc 0 とし RR_CONTINUE_VERDICT に "converged" または "verify-warning" を置く。
# 1 件でも通らなければ理由を RR_CONTINUE_REJECT へ置いて rc 1（fail-closed で通常上限へ戻す）。
rr_verify_converged_continuations() { # <repo root>
  local root="$1" ev_py="${RR_LIB_DIR}/../../scripts/review-evidence.py"
  local caller_cwd="${RR_CALLER_CWD:-$root}"
  local out="" rc=0 first_line="" nl='
'
  RR_CONTINUE_REJECT=""
  RR_CONTINUE_VERDICT=""
  if [ -n "$RR_CONTINUE_PARSE_ERR" ]; then
    RR_CONTINUE_REJECT="$RR_CONTINUE_PARSE_ERR"
    return 1
  fi
  if [ ! -r "$ev_py" ] || ! command -v python3 >/dev/null 2>&1; then
    RR_CONTINUE_REJECT="review-evidence.py または python3 を利用できない"
    return 1
  fi
  if [ "$RR_CONTINUE_MODE" = "cmd" ]; then
    out="$(cd "$root" && python3 -I "$ev_py" check-continue-cmd --cmd "$RR_CONTINUE_CMD" --cwd "$caller_cwd" 2>&1)" || rc=$?
  elif [ "$RR_CONTINUE_MODE" = "argv" ]; then
    if [ -z "$RR_CONTINUE_PATH" ]; then
      RR_CONTINUE_REJECT="親証跡パスが空"
      return 1
    fi
    if [ -n "$RR_CONTINUE_BASE" ] && [ -n "$RR_CONTINUE_PERSPS" ]; then
      out="$(cd "$root" && python3 -I "$ev_py" check-continue --file "$RR_CONTINUE_PATH" --cwd "$caller_cwd" --base "$RR_CONTINUE_BASE" --perspectives "$RR_CONTINUE_PERSPS" 2>&1)" || rc=$?
    elif [ -n "$RR_CONTINUE_BASE" ]; then
      out="$(cd "$root" && python3 -I "$ev_py" check-continue --file "$RR_CONTINUE_PATH" --cwd "$caller_cwd" --base "$RR_CONTINUE_BASE" 2>&1)" || rc=$?
    elif [ -n "$RR_CONTINUE_PERSPS" ]; then
      out="$(cd "$root" && python3 -I "$ev_py" check-continue --file "$RR_CONTINUE_PATH" --cwd "$caller_cwd" --perspectives "$RR_CONTINUE_PERSPS" 2>&1)" || rc=$?
    else
      out="$(cd "$root" && python3 -I "$ev_py" check-continue --file "$RR_CONTINUE_PATH" --cwd "$caller_cwd" 2>&1)" || rc=$?
    fi
  else
    RR_CONTINUE_REJECT="継続証跡が指定されていない"
    return 1
  fi
  first_line="${out%%"$nl"*}"
  first_line="${first_line%$'\r'}"
  if [ "$rc" -ne 0 ]; then
    first_line="${first_line#ERROR: review evidence: }"
    RR_CONTINUE_REJECT="${first_line:-check-continue failed (rc=${rc})}"
    return 1
  fi
  case "$first_line" in
    converged | verify-warning)
      RR_CONTINUE_VERDICT="$first_line"
      return 0
      ;;
    verify-critical)
      RR_CONTINUE_REJECT="blocking Critical の再検証は収束済みの巡回上限免除に含まれません"
      return 1
      ;;
    *)
      RR_CONTINUE_REJECT="unexpected check-continue output: ${first_line}"
      return 1
      ;;
  esac
}

# rr_read / rr_filter_lineage の出力を局所化し、通常巡の集計に混ぜない。
rr_delegated_head_recorded() { # <record> <head>
  local RR_HEADS RR_COUNT
  [ -f "$1" ] && [ ! -L "$1" ] && rr_read "$1" || return 1
  printf '%s\n' "$RR_HEADS" | grep -Fx "$2" >/dev/null
}

# 実効 Warning > 0 の親証跡に対する収束確認（verify-warning）だけ現在系列につき 1 HEAD に限る。
# 通す場合は rc 0（新規 HEAD なら RR_PENDING_* へ記録先を張る）。上限到達・読取不可は rc 1。
rr_cont_check_and_arm() { # <repo root> <cont file> <head>
  local root="$1" cont_file="$2" head="$3"
  local RR_HEADS RR_COUNT RR_DROPPED h=""
  if [ -L "$cont_file" ]; then
    RR_CONTINUE_REJECT="継続検証の記録が symlink のため免除不可: $cont_file"
    return 1
  fi
  if [ -e "$cont_file" ]; then
    if [ ! -f "$cont_file" ] || ! rr_read "$cont_file"; then
      RR_CONTINUE_REJECT="継続検証の記録を読めないため免除不可: $cont_file"
      return 1
    fi
    while IFS= read -r h; do
      if [ "$h" = "$head" ]; then
        return 0
      fi
    done <<EOF
$RR_HEADS
EOF
    if [ "$RR_CONTINUE_VERDICT" = "verify-warning" ]; then
      rr_filter_lineage "$root" "$head"
      if [ "$RR_COUNT" -ge 1 ]; then
        RR_CONTINUE_REJECT="未解消の Warning を残したままの再継続は 1 HEAD まで（既に検証済み HEAD あり）"
        return 1
      fi
    fi
  fi
  RR_PENDING_FILE="$cont_file"
  RR_PENDING_ROUND=1
  RR_PENDING_HEAD="$head"
  return 0
}

# 上限で止めるときに添える差分の規模。base を特定できない回と差分が空の回は何も出さない。
rr_diff_size() { # <repo root>
  local b stat
  for b in refs/remotes/origin/HEAD refs/remotes/origin/develop refs/remotes/origin/main refs/heads/develop refs/heads/main; do
    git -C "$1" rev-parse -q --verify "${b}^{commit}" >/dev/null 2>&1 || continue
    stat="$(LC_ALL=C git -C "$1" diff --shortstat "${b}...HEAD" 2>/dev/null)" || return 0
    [ -z "$stat" ] || printf '%s から%s' "${b#refs/*/}" "$stat"
    return 0
  done
  return 0
}

# 判定の本体。起動であることは呼び出し側が確かめてある。RR_VERDICT / RR_NOTE / RR_REASON と、
# 通すときに記録する内容（RR_PENDING_*）を設定する。記録そのものは ff_review_round_commit。
rr_judge() { # <repo root>
  local root="$1" limit branch head key dir file next short residual dropped rounds_list size h k
  limit="$(rr_limit)"
  branch="$(git -C "$root" symbolic-ref --short -q HEAD 2>/dev/null)"
  if [ -z "$branch" ]; then
    rr_warn "HEAD がブランチを指していない（detached HEAD）ため、どの PR の巡かを特定できません。判定不能として通します（上限 ${limit} 巡は数えていません）。"
    return 0
  fi
  if rr_is_integration_branch "$root" "$branch"; then
    rr_warn "統合ブランチ ${branch} の上での起動は PR の巡ではないため、巡を数えられません。判定不能として通します（記録しません。PR をまたいで 1 本に数えないため）。PR の巡として数えるには、その PR のブランチで起動してください。"
    return 0
  fi
  head="$(git -C "$root" rev-parse -q --verify HEAD 2>/dev/null)"
  if [ -z "$head" ]; then
    rr_warn "HEAD を読めないため巡を数えられません。判定不能として通します（ブランチ ${branch}）。"
    return 0
  fi
  short="$(printf '%s' "$head" | cut -c1-12)"
  key="$(rr_sanitize "$branch")"
  dir="$(rr_store_dir "$root")" || dir=""
  if [ -z "$key" ] || [ -z "$dir" ] || [ -L "$dir" ] || ! mkdir -p "$dir" 2>/dev/null || [ -L "$dir" ] || [ ! -d "$dir" ]; then
    rr_warn "巡回の記録の置き場（${dir:-git common dir を解決できません}）を検証・作成できないため巡を数えられません。判定不能として通します（ブランチ ${branch}）。"
    return 0
  fi
  file="${dir}/${key}.tsv"
  if [ ! -e "$file" ] && [ ! -L "$file" ]; then
    RR_PENDING_FILE="$file"
    RR_PENDING_ROUND=1
    RR_PENDING_HEAD="$head"
    rr_warn "ブランチ ${branch} の巡回の記録がありません（この PR で初回のレビューか、記録が消えたかを区別できません）。0 巡とは見なさず判定不能として通し、この起動（HEAD ${short}）が通れば 1 巡目として記録します。上限は ${limit} 巡です。記録: ${file}"
    return 0
  fi
  if [ -L "$file" ] || ! rr_read "$file"; then
    rr_warn "巡回の記録を読めません（書式が壊れている・読み取り権限が無い・symlink）。判定不能として通します（記録は書き換えません）。数え直す場合は記録を消してください: rm -- $(rr_shq "$file")"
    return 0
  fi
  while IFS= read -r h; do
    [ "$h" = "$head" ] && return 0
  done <<EOF
$RR_HEADS
EOF
  rr_filter_lineage "$root" "$head"
  next=$((RR_COUNT + 1))
  if [ "$next" -le "$limit" ]; then
    RR_PENDING_FILE="$file"
    RR_PENDING_ROUND="$next"
    RR_PENDING_HEAD="$head"
    return 0
  fi
  if [ "$RR_CONTINUE_MODE" = "delegated" ]; then
    if rr_delegated_head_recorded "${file%.tsv}.cont" "$head" ||
       rr_delegated_head_recorded "${file%.tsv}.converged" "$head"; then
      return 0
    fi
  elif [ -n "$RR_CONTINUE_MODE" ]; then
    if rr_verify_converged_continuations "$root"; then
      if [ "$RR_CONTINUE_VERDICT" = "converged" ] && rr_cont_check_and_arm "$root" "${file%.tsv}.converged" "$head"; then
        rr_warn "収束済み証跡からの継続再レビュー（--continue-review）のため、巡回上限のカウント対象外として通します（ブランチ ${branch} / HEAD ${short}）。"
        return 0
      elif [ "$RR_CONTINUE_VERDICT" = "verify-warning" ]; then
        if rr_cont_check_and_arm "$root" "${file%.tsv}.cont" "$head"; then
          rr_warn "収束確認の継続再レビュー（--continue-review）のため、1 HEAD に限り巡回上限から除外して通します（ブランチ ${branch} / HEAD ${short}）。"
          return 0
        fi
      fi
    fi
  fi
  size="$(rr_diff_size "$root")"
  # 通過口は利用者の判断の入口で、起動側が単独で使う鍵ではない。hook は確認（ask）へ回し、
  # 確認の手段が無い script は、利用者の判断を受けて付けたものとして通す。
  if [ "${RR_ACK:-0}" -eq 1 ]; then
    RR_PENDING_FILE="$file"
    RR_PENDING_ROUND="$next"
    RR_PENDING_HEAD="$head"
    RR_VERDICT="ask"
    RR_REASON="⚠️ ff-dev-toolkit guard（レビュー巡回の上限）: ブランチ ${branch} で ${next} 巡目のレビューを起動しようとしています（上限 ${limit} 巡 / HEAD ${short}）。FF_REVIEW_ROUND_ACK=1 が付いていますが、続行するかどうかは利用者が決めます。
${size:+差分の規模: ${size}
}許可は提案された追加の 1 巡だけに有効です。拒否・応答不能なら起動せず、AI が原因・推奨策・再開条件を残します。"
    return 0
  fi
  rounds_list=""
  k=0
  while IFS= read -r h; do
    [ -n "$h" ] || continue
    k=$((k + 1))
    rounds_list="${rounds_list}  ${k} 巡目: HEAD $(printf '%s' "$h" | cut -c1-12)
"
  done <<EOF
$RR_HEADS
EOF
  residual="$(ff_review_round_residual "$file")"
  dropped=""
  [ "${RR_DROPPED:-0}" -gt 0 ] && dropped="${RR_DROPPED} 件（現在の HEAD の祖先でない = rebase などで作り直す前の系列の巡）"
  RR_VERDICT="deny"
  RR_REASON="⚠️ ff-dev-toolkit guard（レビュー巡回の上限）: ブランチ ${branch} で ${next} 巡目のレビューを起動しようとしています。上限は ${limit} 巡です（${limit} 巡目の fix の後にレビューを重ねない）。
${rounds_list}  今回の起動: HEAD ${short}
${dropped:+  数えていない記録: ${dropped}
}${size:+  差分の規模: ${size}
}${residual:+  残件: ${residual}
}${RR_CONTINUE_REJECT:+  継続証跡の免除不可: ${RR_CONTINUE_REJECT}
}止めたのは追加レビューです。親の AI は元 Issue の AC・最新コメント・仕様と各巡の指摘・修正差分・テスト結果を照合し、実運用での到達性と前の修正が効かなかった原因を調べてください。
原因ごとに根拠・推奨策・検証方法を示し、合意済みで権限内の修正と対象テストは質問せず進め、結果を報告してください。未達 AC や必須の指摘を別 Issue へ移さず、未解消の Critical / Warning がある間はマージしません。
仕様・範囲・リスクの判断や承認が必要な点だけ、選択肢と影響、推奨理由、必要なら AC の修正文案を添えて確認してください。独立した作業は続け、回答後は決定を引き継ぎます。
Critical の棄却は AC 外または信頼境界外と確認できた指摘に限り、根拠と利用者の承認記録を付けて review-evidence.py dismiss へ。証拠不足では棄却しません。
追加レビューが不可欠なら理由・対象の指摘と観点・追加上限を提示し、承認された 1 巡だけ FF_REVIEW_ROUND_ACK=1 を付けます（Bash はコマンドの先頭、Agent / Task はプロンプトの行頭に単独行）。拒否・応答不能なら該当操作を止めて再開条件を残してください。
手順: multi-review §3-7（収束判定・FF_REVIEW_ROUND_LIMIT の設定。承認を迂回するために上限を変更しないでください） / 記録: ${file}"
  return 0
}

# 通すと決まった起動を記録する。追記できなければ RR_NOTE へ警告を足して rc 1（起動は止めない）。
ff_review_round_commit() {
  local f="$RR_PENDING_FILE" r="$RR_PENDING_ROUND" h="$RR_PENDING_HEAD"
  [ -n "$f" ] || return 0
  RR_PENDING_FILE=""
  if [ -L "$f" ] || ! rr_append "$f" "$r" "$h"; then
    RR_NOTE="${RR_NOTE:+${RR_NOTE}
}ℹ️ ff-dev-toolkit guard（レビュー巡回カウンタ）: 巡回の記録へ追記できませんでした（${f}）。この起動（${r} 巡目）は通しますが、次の巡を数え損ねる可能性があります。"
    return 1
  fi
  return 0
}

# ask の出口用: 記録したうえで、取り消し用の印（`<鍵>.prov.<起動の鍵>`）を残す。印は、この起動が
# 新しい HEAD を足した回だけ置く（既に記録済みの HEAD を取り消すと、別の起動の巡を消すため）。
ff_review_round_commit_provisional() { # <起動の鍵（tool_use_id 由来）>
  local f="$RR_PENDING_FILE" h="$RR_PENDING_HEAD" dir
  [ -n "$f" ] || return 0
  ff_review_round_commit || return 1
  [ -n "$1" ] || return 0
  printf 'head=%s\n' "$h" > "${f%.tsv}.prov.$1" 2>/dev/null || return 0
  # 取り消されなかった古い印（許可されて起動した回）を片付ける
  dir="${f%/*}"
  find "$dir" -maxdepth 1 -name '*.prov.*' -type f -mmin +60 -exec rm -f {} + 2>/dev/null
  return 0
}

# PermissionDenied の入口: 同じ起動の鍵の仮記録を取り消す（その HEAD の行を記録から消す）。
ff_review_round_cancel() { # <repo root> <起動の鍵>
  local dir p f h tmp
  [ -n "$2" ] || return 0
  dir="$(rr_store_dir "$1")" || return 0
  [ -d "$dir" ] && [ ! -L "$dir" ] || return 0
  for p in "$dir"/*.prov."$2"; do
    [ -f "$p" ] && [ ! -L "$p" ] || continue
    f="${p%.prov.*}.tsv"
    h="$(sed -n 's/^head=//p' "$p" 2>/dev/null | head -n 1)"
    rm -f "$p" 2>/dev/null
    [ -n "$h" ] && [ -f "$f" ] && [ ! -L "$f" ] || continue
    tmp="${f}.tmp.$$"
    if awk -F '\t' -v h="$h" 'NR == 1 || $2 != h' "$f" > "$tmp" 2>/dev/null; then
      mv "$tmp" "$f" 2>/dev/null || rm -f "$tmp" 2>/dev/null
    else
      rm -f "$tmp" 2>/dev/null
    fi
  done
  return 0
}

rr_reset() {
  RR_VERDICT="pass"
  RR_NOTE=""
  RR_REASON=""
  RR_PENDING_FILE=""
  RR_PENDING_ROUND=""
  RR_PENDING_HEAD=""
  RR_CONTINUE_MODE=""
  RR_CONTINUE_CMD=""
  RR_CONTINUE_PATH=""
  RR_CONTINUE_BASE=""
  RR_CONTINUE_PERSPS=""
  RR_CONTINUE_PARSE_ERR=""
  RR_CONTINUE_VERDICT=""
  RR_CONTINUE_REJECT=""
  RR_CALLER_CWD=""
  RR_SEG_CONTINUE=""
  RR_SEG_BASE=""
  RR_SEG_PERSPS=""
  RR_SEG_CONTINUE_ERR=""
}

# hook の入口。rc 1 = この呼び出しはレビューの起動ではない（何もしない）。rc 0 = 判定した
# （RR_VERDICT が pass / ask / deny、RR_NOTE は警告、RR_REASON は ask / deny の文、RR_PENDING_* は通すときの記録）。
# 前提: hook の変数 `input` / `ROOT`。
ff_review_round_gate() { # <agent|bash>
  local limit cmd
  rr_reset
  limit="$(rr_limit)"
  [ "$limit" -eq 0 ] && return 1
  case "$1" in
    agent) rr_agent_is_launch || return 1 ;;
    bash)
      cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null)"
      [ -n "$cmd" ] || return 1
      RR_CALLER_CWD="$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)"
      rr_bash_is_launch "$cmd" || return 1
      ;;
    *) return 1 ;;
  esac
  rr_judge "$ROOT"
  return 0
}

# multi-agent.sh の review 本体の入口（全ホスト共通）。引数は multi-agent.sh が受けた引数。
# rc 0 = 通す（記録済み。警告は stderr）/ rc 1 = 上限超過（deny 文を stderr へ出した）。
# 通過口はプロセス環境の FF_REVIEW_ROUND_ACK=1。cwd の git リポジトリが材料。
ff_review_round_script_gate() { # <引数...>
  local limit root
  rr_reset
  limit="$(rr_limit)"
  [ "$limit" -eq 0 ] && return 0
  rr_args_are_launch --raw "$@" || return 0
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 0
  [ -n "$root" ] || return 0
  RR_CALLER_CWD="$PWD"
  if [ -n "$RR_SEG_CONTINUE" ] || [ -n "$RR_SEG_CONTINUE_ERR" ]; then
    RR_CONTINUE_MODE="argv"
    RR_CONTINUE_PATH="$RR_SEG_CONTINUE"
    RR_CONTINUE_BASE="$RR_SEG_BASE"
    RR_CONTINUE_PERSPS="$RR_SEG_PERSPS"
    RR_CONTINUE_PARSE_ERR="$RR_SEG_CONTINUE_ERR"
  fi
  RR_ACK=0
  [ "${FF_REVIEW_ROUND_ACK:-}" = "1" ] && RR_ACK=1
  rr_judge "$root"
  if [ "$RR_VERDICT" = "deny" ]; then
    printf '%s\n' "$RR_REASON" >&2
    return 1
  fi
  ff_review_round_commit
  [ -z "$RR_NOTE" ] || printf '%s\n' "$RR_NOTE" >&2
  return 0
}
