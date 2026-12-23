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
#   - bash（hook）: コマンド位置にある `multi-review.sh` / `codex-review.sh` / `multi-agent.sh`。
#     区間先頭の環境代入・ラッパー（`env` / `command` / `nohup` / `time` / `exec` / `nice` /
#     `timeout` / `gtimeout`。数値・期間の引数は読み飛ばす）・制御の接頭辞（`if` / `!` / `while` /
#     `until` / `then` / `do` / `else` / `elif`）・`bash` / `sh` / `zsh` 経由を剥がして判定する。
#     行継続（行末の `\`）は 1 行へつなぐ（引用符を保つ分割は bash と同じく、コメントの中と `\\` で
#     終わる行は続けず、空白を挟まずにつなぐ）。区間は `&&` / `||` / `;` / `|` と改行で分けるが、
#     引用符（単一・二重・`$'…'`。二重引用符の中の `\"` / `\|` を含む）の中では分けない
#     （二重引用符の中の `$(…)` とバッククォートはコードへ戻るので、その中は分ける）。コードの
#     文脈で語頭にある `#` から行末まではコメントとして読む（コメントの `don't` が後続の
#     コマンドを引用符の中へ飲み込まないため）。heredoc の本文は引用符の状態に入れず、行ごとに
#     素朴に分ける（終端は bash と同じく行全体の一致。同じ行の `))` で閉じる算術の `<<` は heredoc
#     ではない）。引用符とコメントの中身も捨てずに区切って別に判定し、そこに起動の形（パス付きか、
#     `bash` などのシェル経由のスクリプト名）があって、引用符を見ない素朴な分割でも起動と読める入力は
#     数える（`bash -c '…'` / `eval "…"` / `ssh host '…'` / シェルへのパイプのように引用符の中の文字列が
#     実行される形を、実行する側の名前を列挙せずに数える）。終端で引用符・置換・heredoc が閉じていない
#     入力は、引用符を見ない素朴な分割へ戻す（判定できない入力を「起動ではない」へ倒さない）。引数の
#     うち引用符の中の語（`--description "a; --dry-run b"` の `--dry-run`）はオプションとして読まない
#   - script（multi-agent.sh の review 本体）: 自分の引数で同じ判定をする
#   数えない: `--dry-run` / `--print-reviewers` / `--set-reviewers` / `--help` / `--list-perspectives` /
#   `--archive-only[=<previous-branch>]` / `--print-toolkit-root` / `--staged`（commit 前の index レビューで PR の巡ではない）、
#   `--extract-subagent-response[=<path>]`（委譲レビューの応答の取り出し。単独操作で巡を始めない）、
#   `--task` が review 以外（`multi-agent.sh` の既定の task は review なので、`--task` 無しは数える）、
#   `bash -n` / `sh -n` / `zsh -n`（短いオプションの束に `n` を含む構文検査。実行しない）、
#   `grep … multi-review.sh` のようにコマンド位置に無い言及（引用符の中の `|` / `;` / `&&` の後ろに
#   置かれた言及を含む）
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
#   - bash（hook）: 起動コマンドの区間先頭の環境代入 `FF_REVIEW_ROUND_ACK=1`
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

# 語を読み終えた後に開いている状態を RR_QUOTE へ返す（空 / ' / " / $ = `$'…'` /
# X<種類><深さ>:<戻り先>:<中の引用符> = `$(…)` などの中 / B<戻り先> = バッククォートの中）。第 1 引数は語の
# 前で開いている状態。単一引用符の中は `\` を見ず、それ以外は `\` の次の 1 文字を読み飛ばす。`$(…)` の中は
# 種類 S、`(…)`（`<(…)` を含む）の中は種類 P で `(` `)` の深さを、同じ語の中で閉じない `${` の中は種類 C で
# `{` `}` の深さを、中の引用符（単一・二重）の外でだけ数え、0 に戻ったら入る前の状態（空か二重引用符）へ
# 戻る。バッククォートの中は次のバッククォートで戻る。どの語をオプションとして読むかは rr_args_are_launch が
# この状態から決める。中の二重引用符の中で入れ子にした置換の引用符（`"$(echo "$(echo ")")")"`）は数え違える
rr_quote_after() { # <開いている状態> <語>
  local q="$1" t="$2" k=0 n c nx rest d s kind iq
  n=${#t}
  while [ "$k" -lt "$n" ]; do
    c="${t:$k:1}"
    nx="${t:$((k + 1)):1}"
    case "$q" in
      X*)
        # `$(…)` / `(…)` / 閉じない `${` の中: 中の引用符の外で、開いた側の括弧の深さだけを数える
        rest="${q#X}"
        kind="${rest:0:1}"
        rest="${rest:1}"
        d="${rest%%:*}"
        rest="${rest#*:}"
        s="${rest%%:*}"
        iq="${rest#*:}"
        case "$iq" in
          "'")
            if [ "$c" = "'" ]; then iq=""; fi
            ;;
          '"')
            case "$c" in '\') k=$((k + 1)) ;; '"') iq="" ;; esac
            ;;
          *)
            case "$c" in
              '\') k=$((k + 1)) ;;
              "'" | '"') iq="$c" ;;
              '(') if [ "$kind" != C ]; then d=$((d + 1)); fi ;;
              ')') if [ "$kind" != C ]; then d=$((d - 1)); fi ;;
              '{') if [ "$kind" = C ]; then d=$((d + 1)); fi ;;
              '}') if [ "$kind" = C ]; then d=$((d - 1)); fi ;;
            esac
            ;;
        esac
        if [ "$d" -le 0 ]; then q="$s"; else q="X$kind$d:$s:$iq"; fi
        ;;
      B*)
        case "$c" in
          '\') k=$((k + 1)) ;;
          '`') q="${q#B}" ;;
        esac
        ;;
      "'")
        if [ "$c" = "'" ]; then q=""; fi
        ;;
      '$') case "$c" in '\') k=$((k + 1)) ;; "'") q="" ;; esac ;;
      *)
        # 引用符の外（空）と二重引用符の中
        case "$c" in
          '\') k=$((k + 1)) ;;
          '`') q="B$q" ;;
          '"')
            if [ "$q" = '"' ]; then q=""; else q='"'; fi
            ;;
          "'")
            if [ -z "$q" ]; then q="'"; fi
            ;;
          '(')
            if [ -z "$q" ]; then q="XP1::"; fi
            ;;
          '$')
            case "$nx" in
              '(') q="XS1:$q:"; k=$((k + 1)) ;;
              "'")
                if [ -z "$q" ]; then q='$'; k=$((k + 1)); fi
                ;;
              '{')
                rest="${t:$((k + 2))}"
                case "$rest" in
                  *'}'*) rest="${rest%%\}*}"; k=$((k + 2 + ${#rest})) ;;
                  *) q="XC1:$q:"; k=$((k + 1)) ;;
                esac
                ;;
            esac
            ;;
        esac
        ;;
    esac
    k=$((k + 1))
  done
  RR_QUOTE="$q"
}

# 起動スクリプトより後ろの引数列が、巡に数える起動か（rc 0 = 数える）。
# `--raw` を先頭に付けると argv の値を引用符・括弧剥がしせずにそのまま扱う（script 経路用）。
# あわせて継続再レビュー判定用に RR_SEG_CONTINUE / RR_SEG_BASE / RR_SEG_PERSPS / RR_SEG_CONTINUE_ERR を設定する。
rr_args_are_launch() { # [--raw] <引数...>
  local raw=0 a prev="" task="" fresh_or_resume=0 override_plan=0 seen_continue=0 val="" q="" inq
  if [ "${1:-}" = "--raw" ]; then
    raw=1
    shift
  fi
  RR_SEG_CONTINUE=""
  RR_SEG_BASE=""
  RR_SEG_PERSPS=""
  RR_SEG_CONTINUE_ERR=""
  # 最後の語まで読んでも値が閉じないなら、値の閉じ方を読み違えた印として RR_ARGS_LAST_UNCLOSED=1 を
  # 立てる（rr_segments_have_launch が起動と読んだ区間で拾い、rr_bash_is_launch が旧実装の読み方へ戻す）
  RR_ARGS_LAST_UNCLOSED=0
  if [ "$raw" -eq 0 ] && [ "${RR_ARGS_STATELESS:-0}" -eq 0 ]; then
    for a in "$@"; do
      rr_quote_after "$q" "$a"
      q="$RR_QUOTE"
    done
    [ -z "$q" ] || RR_ARGS_LAST_UNCLOSED=1
    q=""
  fi
  for a in "$@"; do
    if [ "$raw" -eq 0 ] && [ "${RR_ARGS_STATELESS:-0}" -eq 1 ]; then
      # 旧実装の読み方: どの語もオプションとして読む
      a="${a#[\"\']}"
      a="${a%%[\)\"\']*}"
    elif [ "$raw" -eq 0 ]; then
      # 空白で分けた語のうち、引用符の中から始まる語（`--description "a; --dry-run b"` の 2 語目以降）と、
      # 二重引用符の中の `$(…)` / `${…}` / バッククォートと `<(…)` の中から始まる語は、1 つの引数の値の
      # 続きなので、オプションとして読まない（`--output-dir "$(mktemp -d)/output" --task explore` は、閉じた
      # 後ろの `--task` を読む）。引用符の外の `$(…)` / `${…}` / バッククォートの中から始まる語は、展開の
      # 結果が語に分かれて引数になりうるので、旧実装と同じくオプションとして読む（`$(echo a --dry-run)` は
      # bash でも `--dry-run` を引数として渡す）
      inq="$q"
      rr_quote_after "$q" "$a"
      q="$RR_QUOTE"
      case "$inq" in
        '' | XS*::* | XC*::* | B) : ;;
        *) continue ;;
      esac
      # 素朴なトークン化で付いてくる引用符・閉じ括弧を落とす（`"explore"` / `--print-toolkit-root)"` 等）
      a="${a#[\"\']}"
      a="${a%%[\)\"\']*}"
    fi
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

# 区間分割（引用符を保つ）。区切り（`&&` / `||` / `;` / `|` と改行）はコードの文脈でだけ効く。
# 文脈はスタックで持つ: コード（最上位・`$(…)`・バッククォート）/ 二重引用符（中の `$(…)` と
# バッククォートはコードへ戻る）/ 単一引用符 / `$'…'`。引用符の中の改行は区間を分けない（同じ語の
# 続き）。コードの文脈（バッククォートの中を除く）で語頭（行頭・空白・`;&|(<>` の直後）にある
# `#` から行末まではコメントとして読み飛ばす（`$#` / `${#x}` / `a#b` は語の続きで、語頭ではない）。
# `)` の直後の `#` は、bash が `$(…)#x` / `<(…)#x` では語の続き、サブシェルの `(…)#x` ではコメントと
# 読み分けるので、ここでは見分けずに exit 12 で素朴な分割へ戻す（旧実装と同じ判定）。
# 引用符とコメントの中身（コードへ戻る `$(…)` とバッククォートの中を除く）は捨てずに、行ごとに
# 素朴に区切り、先頭に \001 を付けた行として出す。ただし、引用符・コメントごとに最初の区切りより前の
# 部分（引数そのもの。`grep … "$P/scripts/multi-agent.sh"` のパスなど）は出さない。素朴な分割でも、
# 区間の頭になるのは区切りの後ろだけだからである（行をまたぐ引用符では、改行を区切りとして扱う）。
# 中身は、直前のバックスラッシュがちょうど 1 つの `|`（`\|`）では分けない。どの引用符の中でも、実行
# される文字列ではエスケープした `|` のままだからで、`grep -rn "scripts/multi-review.sh\|scripts/multi-agent.sh"`
# の検索語は数えない。`\;` / `\&` と、バックスラッシュが 2 つ以上続く `|` は分ける（二重引用符と
# `$'…'` の中の `\\` は bash が `\` に戻すので、実行される文字列では本物の区切りになりうる。数える側）。
# 呼び出し側（rr_segments_have_launch）は、この行を 2 種類の取りこぼしに対する網として使う。1 つは、
# 引用符の中の文字列を bash が実行する形（`bash -c '…'` / `eval "…"` / `ssh host '…'` / シェルへの
# パイプ・here-string・`<(…)`、書き出して後で実行する形）。もう 1 つは、この分割の読み違い（語頭に
# 見えて bash はコメントと読まない `#`、バッククォートの中の引用符、`$(…)` の中の `case` のパターンの
# `)`）。どちらも、中身の区切りの後ろにある起動はこの行に残るので、実行する側の名前や読み違いの形を
# 列挙しなくても落とさない（区切りより前は捨てるので、読み違えた `#` の直後に区切りなしで続く起動
# `x=a\ #b bash …` は、旧実装と同じく数えない）。
# 行継続は行を読んだ結果で決める: コードの文脈の行末に対になっていない `\` があるときだけ、その行を
# `\` を除いて次の行と空白を挟まずにつなぎ、つないだ行を頭から読み直す（コメントの中の `\` と、`\\` で
# 終わる行は続けない。`a\` の次の行の `#b` は語の続き）。
# heredoc の opener はコードの文脈でだけ数え、本文の行は引用符の状態に入れずに素朴に分ける（本文の
# `don't` が後続のコマンドを引用符の中へ飲み込まないため）。終端は bash と同じく行全体の一致で見る
# （`<<-` だけ行頭のタブを除く。字下げした `  EOF` で本文を早く閉じない）。算術（`$((…))` /
# 語頭の `((…))`）の中の `<<` はシフト演算で heredoc ではない。算術かどうかは、同じ行で最初に
# 釣り合わない `)` の直後がもう一つの `)` かで決める。閉じ方が算術でない形（`$((cat <<EOF` … `) )`）と
# 同じ行で閉じない形は heredoc として扱い、数える側へ倒す（bash はこの形を構文エラーにすることがある）。
# 終端で引用符・置換・heredoc・行継続が閉じていなければ exit 12 で返し、呼び出し側は素朴な分割へ戻す。
# 区間の中の `$(…)` は従来どおり分ける（`if ! out=$(cd "$R" && bash …/multi-review.sh)` を数える）。
# 既知の残り: 空白なしで入れ子にした算術（`$(((1+2)<<3))`）は素朴な分割へ戻る（数える側）。引用符なしの
# heredoc の本文の行継続は見分けない。引用符の中で起動の前に区切りが無い形（`bash -c "bash …/multi-review.sh"`
# / `ssh host 'bash …'`）と、引用符・コメントの中の PATH 上の素の名前での起動（`bash -c 'cd /x && multi-review.sh'`。
# 検索語の素の名前と見分けられない）は、数えない（巡はスクリプト側のゲートが数える）。引用符・コメントの
# 中で、エスケープしていない区切りの後ろに起動の形がある読み取り（`git commit -m "…; bash …/multi-review.sh"`
# / `grep -nE "foo|/x/scripts/multi-agent.sh"`）は、実行される文字列と構文で見分けられないので、旧実装と
# 同じく数える（数えすぎの側）。単独の `&`（バックグラウンド）は、旧実装と同じく区切りとして読まない
# （`echo a & bash …` は数えない。`echo a \&& bash …` は旧実装が `&&` と読んで数えていたが、`\&` は
# エスケープなので、コードではこちらも数えない。引用符の中では `&&` と読んで数える）。
# 引数の読み方（rr_args_are_launch）は、値の閉じ方を読み違えることがある（二重引用符の中で入れ子にした
# 置換の中の引用符 `"$(echo "$(echo ")")")"`、`$(…)` の中の `${x:-(}`、`$'…'` の中の `\'`）。起動と読んだ
# 区間の値が最後まで閉じなければ、入力全体を旧実装の読み方で判定し直す。読み違えても途中で閉じる形は
# 判定し直さないので、閉じた後ろの語の読み方が bash と食い違いうる。引用符の外のバッククォートと `${`
# の中の `--dry-run` は、語の末尾の `` ` `` / `}` を落とさないので、旧実装と同じくオプションと読まない（数える側）。
_RR_SPLIT_QUOTED_PROG='
  function emit() { ob = ob seg "\n"; seg = "" }
  function push(x) { sp++; st[sp] = x; pd[sp] = 0; ar[sp] = 0 }
  function resume() { if (sp > 0 && st[sp] == "D") hb = hb h2 }
  function snap(   k) { ssp = sp; for (k = 1; k <= sp; k++) { sst[k] = st[k]; spd[k] = pd[k]; sar[k] = ar[k] } sseg = seg; snp = np }
  function restore(   k) { sp = ssp; for (k = 1; k <= sp; k++) { st[k] = sst[k]; pd[k] = spd[k]; ar[k] = sar[k] } seg = sseg; np = snp }
  function arith(as, ak,   an, ad, ac, aq) {
    an = length(as); ad = 0; aq = ""
    for (; ak <= an; ak++) {
      ac = substr(as, ak, 1)
      if (aq != "") { if (ac == "\\" && aq == "\"") ak++; else if (ac == aq) aq = ""; continue }
      if (ac == "\\") { ak++; continue }
      if (ac == sq || ac == "\"") { aq = ac; continue }
      if (ac == "(") { ad++; continue }
      if (ac == ")") { if (ad > 0) { ad--; continue } return substr(as, ak + 1, 1) == ")" }
    }
    return 0
  }
  BEGIN { sq = sprintf("%c", 39); hm = sprintf("%c", 1); h2 = sprintf("%c", 2); sp = 0; nd = 0; np = 0; seg = ""; buf = ""; ob = ""; hb = "" }
  {
    if (nd > 0) {
      line = $0
      if (dt[1]) sub(/^\t+/, "", line)
      if (line == d[1]) { for (k = 1; k < nd; k++) { d[k] = d[k + 1]; dt[k] = dt[k + 1] } nd-- }
      else { line = $0; gsub(/&&|\|\||;|\|/, "\n", line); print line }
      next
    }
    if (buf == "") snap()
    s = buf $0; buf = ""; n = length(s); cont = 0
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1); nx = substr(s, i + 1, 1)
      top = (sp > 0) ? st[sp] : "T"
      if (top == "S") { seg = seg c; if (c == sq) { sp--; hb = hb "\n" } else hb = hb c; continue }
      if (top == "A" || top == "D") {
        seg = seg c
        if (c == "\\") { seg = seg nx; hb = hb c nx; i++; continue }
        if ((top == "A" && c == sq) || (top == "D" && c == "\"")) { sp--; hb = hb "\n"; continue }
        if (top == "D" && c == "$" && nx == "(") { seg = seg nx; i++; push("C"); if (substr(s, i + 1, 1) == "(") ar[sp] = arith(s, i + 2); hb = hb "\n"; continue }
        if (top == "D" && c == "`") { push("B"); hb = hb "\n"; continue }
        hb = hb c
        continue
      }
      if (c == "\\" && i == n) { cont = 1; break }
      if (c == "\\") { seg = seg c nx; i++; continue }
      if (top == "B" && c == "`") { seg = seg c; sp--; resume(); continue }
      if (c == "`") { seg = seg c; push("B"); continue }
      if (c == "#" && top != "B" && i > 1 && substr(s, i - 1, 1) == ")") exit 12
      if (c == "#" && top != "B" && (i == 1 || index(" \t;&|(<>", substr(s, i - 1, 1)) > 0)) { hb = hb h2 substr(s, i) "\n"; break }
      if (c == sq) { seg = seg c; push("S"); hb = hb h2; continue }
      if (c == "\"") { seg = seg c; push("D"); hb = hb h2; continue }
      if (c == "$" && nx == sq) { seg = seg c nx; i++; push("A"); hb = hb h2; continue }
      if (c == "$" && nx == "(") { seg = seg c nx; i++; push("C"); if (substr(s, i + 1, 1) == "(") ar[sp] = arith(s, i + 2); continue }
      if (c == "(" && nx == "(" && (i == 1 || index(" \t;&|(", substr(s, i - 1, 1)) > 0)) { seg = seg c nx; i++; push("C"); ar[sp] = arith(s, i + 1); pd[sp] = 1; continue }
      if (top == "C" && c == "(") { pd[sp]++; seg = seg c; continue }
      if (top == "C" && c == ")") { if (pd[sp] > 0) pd[sp]--; else { sp--; resume() } seg = seg c; continue }
      if (c == "<" && nx == "<" && substr(s, i + 2, 1) == "<") { seg = seg "<<<"; i += 2; continue }
      if (c == "<" && nx == "<" && !(top == "C" && ar[sp])) {
        j = i + 2
        dash = 0
        if (substr(s, j, 1) == "-") { j++; dash = 1 }
        while (j <= n && index(" \t", substr(s, j, 1)) > 0) j++
        w = ""
        while (j <= n) {
          e = substr(s, j, 1)
          if (index(" \t;|&<>()", e) > 0) break
          if (e != sq && e != "\"" && e != "\\") w = w e
          j++
        }
        seg = seg substr(s, i, j - i); i = j - 1
        if (w != "") { np++; p[np] = w; pt[np] = dash }
        continue
      }
      if ((c == "&" && nx == "&") || (c == "|" && nx == "|")) { emit(); i++; continue }
      if (c == ";" || c == "|") { emit(); continue }
      seg = seg c
    }
    if (cont) { restore(); ob = ""; hb = ""; buf = substr(s, 1, n - 1); next }
    if (sp > 0 && st[sp] != "C" && st[sp] != "B") seg = seg " "
    else emit()
    if (hb != "") {
      hq = ""; hn = length(hb)
      for (hi = 1; hi <= hn; hi++) {
        hc = substr(hb, hi, 1)
        if (hc == "|" && hi > 1 && substr(hb, hi - 1, 1) == "\\" && (hi == 2 || substr(hb, hi - 2, 1) != "\\")) hc = "~"
        hq = hq hc
      }
      hb = hq
      gsub(/&&|\|\||;|\|/, "\n", hb); nh = split(hb, hp, "\n")
      for (k = 1; k <= nh; k++) if (hp[k] != "" && substr(hp[k], 1, 1) != h2) ob = ob hm hp[k] "\n"
      hb = ""
    }
    printf "%s", ob; ob = ""
    for (k = 1; k <= np; k++) { nd++; d[nd] = p[k]; dt[nd] = pt[k] }
    np = 0
  }
  END { if (sp > 0 || nd > 0 || buf != "") exit 12 }
'

# 引用符を見ない素朴な分割（引用符の状態が閉じない入力の戻り先）。
_RR_SPLIT_NAIVE_PROG='
  { if (sub(/\\$/, "")) { buf = buf $0 " "; next }
    line = buf $0; buf = ""
    gsub(/&&|\|\||;|\|/, "\n", line); print line }
  END { if (buf != "") print buf }
'

rr_split_naive() { # <command> → 引用符を見ない素朴な分割（旧実装の分け方）
  printf '%s\n' "$1" | awk "$_RR_SPLIT_NAIVE_PROG"
}

rr_split_segments() { # <command> → 区間を 1 行に 1 つ（引用符・コメントの中身は先頭に \001 を付けた行）
  local out
  if out="$(printf '%s\n' "$1" | awk "$_RR_SPLIT_QUOTED_PROG" 2>/dev/null)"; then
    printf '%s\n' "$out"
    return 0
  fi
  rr_split_naive "$1"
}

# 引用符・コメントの中身を表す行の先頭の印（_RR_SPLIT_QUOTED_PROG が付ける \001）
RR_HIDDEN_MARK="$(printf '\001')"

# 区間の列に起動があるか（rc 0 = ある）。第 2 引数 code は印の無い行（コードの区間と heredoc の本文）
# だけを、hidden は印の付いた行（引用符・コメントの中身）だけを読む。hidden では、パス付きのスクリプト名
# か `bash` などのシェル経由の起動だけを数える（`grep "multi-review.sh\|multi-agent.sh"` の検索語の
# ような素の名前は起動の形ではない）。起動と読んだ区間の先頭に `FF_REVIEW_ROUND_ACK=1` があれば RR_ACK=1。
rr_segments_have_launch() { # <区間の列> <code|hidden>
  local seg tok i n seg_ack noexec via_shell found=1
  while IFS= read -r seg; do
    case "$seg" in
      "$RR_HIDDEN_MARK"*)
        [ "$2" = "hidden" ] || continue
        seg="${seg#"$RR_HIDDEN_MARK"}"
        ;;
      *)
        [ "$2" = "code" ] || continue
        ;;
    esac
    case "$seg" in
      *multi-review.sh* | *multi-agent.sh* | *codex-review.sh*) : ;;
      *) continue ;;
    esac
    set -f
    # shellcheck disable=SC2206 # 素朴な空白トークン化（hook の git 走査と同じ。glob は set -f で抑止）
    local toks=($seg)
    set +f
    n=${#toks[@]}
    i=0
    seg_ack=0
    via_shell=0
    # 区間先頭の環境代入・ラッパー・制御の接頭辞を剥がす
    while [ "$i" -lt "$n" ]; do
      case "${toks[$i]}" in
        FF_REVIEW_ROUND_ACK=1) seg_ack=1; i=$((i + 1)) ;;
        [A-Za-z_]*=*) i=$((i + 1)) ;;
        '!' | if | elif | then | else | do | while | until | '{' | '(') i=$((i + 1)) ;;
        command | nohup | time | exec | builtin) i=$((i + 1)) ;;
        env)
          # env のオプションだけを消費する。後ろの `NAME=VALUE`（`env FOO=bar bash …`）と
          # `FF_REVIEW_ROUND_ACK=1` は、外側のループの環境代入の分岐がそのまま消費する
          i=$((i + 1))
          while [ "$i" -lt "$n" ]; do
            case "${toks[$i]}" in
              -u | -C | -S) i=$((i + 2)) ;;
              -*) i=$((i + 1)) ;;
              *) break ;;
            esac
          done
          ;;
        nice)
          i=$((i + 1))
          while [ "$i" -lt "$n" ]; do
            case "${toks[$i]}" in
              -n) i=$((i + 2)) ;;
              -n* | --adjustment=* | -[0-9]*) i=$((i + 1)) ;;
              *) break ;;
            esac
          done
          ;;
        timeout | gtimeout)
          i=$((i + 1))
          while [ "$i" -lt "$n" ]; do
            case "${toks[$i]}" in
              -k | -s | --kill-after | --signal) i=$((i + 2)) ;;
              -*) i=$((i + 1)) ;;
              *) break ;;
            esac
          done
          # 期間（`600` / `10m` 等）
          [ "$i" -lt "$n" ] && i=$((i + 1))
          ;;
        *) break ;;
      esac
    done
    [ "$i" -lt "$n" ] || continue
    # `bash` / `sh` / `zsh` 経由なら、そのオプションの次がスクリプト。短いオプションの束に
    # `n`（noexec）を含む起動（`bash -n` / `-xn`）は構文検査だけで実行しないので巡ではない
    # （`--norc` などの長いオプションは束ではないので対象外）
    case "${toks[$i]}" in
      bash | sh | zsh | */bash | */sh | */zsh)
        i=$((i + 1)); via_shell=1
        noexec=0
        while [ "$i" -lt "$n" ]; do
          case "${toks[$i]}" in
            --*) i=$((i + 1)) ;;
            -*n*) noexec=1; i=$((i + 1)) ;;
            -*) i=$((i + 1)) ;;
            *) break ;;
          esac
        done
        [ "$noexec" -eq 0 ] || continue
        ;;
    esac
    [ "$i" -lt "$n" ] || continue
    tok="${toks[$i]}"
    tok="${tok#\"}"
    tok="${tok%\"}"
    tok="${tok#\'}"
    tok="${tok%\'}"
    case "$tok" in
      multi-review.sh | */multi-review.sh | codex-review.sh | */codex-review.sh | multi-agent.sh | */multi-agent.sh) : ;;
      *) continue ;;
    esac
    if [ "$2" = "hidden" ] && [ "$via_shell" -eq 0 ]; then
      case "$tok" in
        */*) : ;;
        *) continue ;;
      esac
    fi
    rr_args_are_launch "${toks[@]:$((i + 1))}" || continue
    [ "$RR_ARGS_LAST_UNCLOSED" -eq 0 ] || RR_ARGS_UNCLOSED=1
    found=0
    [ "$seg_ack" -eq 1 ] && RR_ACK=1
  done <<EOF
$1
EOF
  return "$found"
}

# bash の起動コマンドがレビューの巡を始めるか。区間は rr_split_segments で分ける。コードの区間に起動が
# あれば数える。無くても、引用符・コメントの中身に起動の形があり、引用符を見ない素朴な分割（旧実装）でも
# 起動と読めるなら数える（中身が実行されるかは構文から決まらないので、旧実装と同じ側へ倒す。素朴な
# 分割の側を条件に入れるのは、`grep -rn "bash scripts/multi-review.sh" docs/` のように旧実装が数えなかった
# 読み取りを新たに数えないため）。RR_ACK は数えると決めた側の区間から取る。
rr_bash_is_launch() { # <command>
  local segments rc=0
  RR_ACK=0
  RR_CONTINUE_MODE=""
  RR_CONTINUE_CMD=""
  RR_ARGS_UNCLOSED=0
  RR_ARGS_STATELESS=0
  # どの区間にもスクリプト名が無ければ起動になりえない（Bash の呼び出しの大半は分割の awk を起こさない）
  case "$1" in
    *multi-review.sh* | *multi-agent.sh* | *codex-review.sh*) : ;;
    *) return 1 ;;
  esac
  segments="$(rr_split_segments "$1")"
  if ! rr_segments_have_launch "$segments" code; then
    if rr_segments_have_launch "$segments" hidden; then
      RR_ACK=0
      rr_segments_have_launch "$(rr_split_naive "$1")" code || rc=1
    else
      rc=1
    fi
  fi
  if [ "$rc" -eq 0 ] && [ "$RR_ARGS_UNCLOSED" -eq 1 ]; then
    # 起動と読んだ区間の値が最後まで閉じなかった（値の閉じ方を読み違えた印。読み違えた値の後ろの
    # `--dry-run` などを読み飛ばしうる）。入力全体を旧実装と同じく、素朴な分割と状態を持たない語の
    # 読み方で判定し直す（その区間だけを読み直すと、値の中の区切りの後ろにある語を本物と読みうる）
    RR_ACK=0
    RR_ARGS_STATELESS=1
    rr_segments_have_launch "$(rr_split_naive "$1")" code || rc=1
    RR_ARGS_STATELESS=0
  fi
  [ "$rc" -eq 0 ] || return 1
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
