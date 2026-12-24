#!/usr/bin/env bash

#
# シェルの値が別言語のプログラムへ届かず、ファイル本文が**無音で**変わる Bash 呼び出しを
# 実行前に止めるガード（PreToolUse / Bash、Issue `#1787`。導入先 hearing-realtime の観測台帳
# OBS-130 — Count 9）。
#
# ## なぜ呼び出し面に置くのか
#
# OBS-130（「ファイル本文の文字列を、シェル以外の言語のリテラル構文を通して書かない」）は、
# 規律の文言追加（CLAUDE.md の規律・文字列パッチの既定を Python / script file にする等）の
# 後も再発を続けた。ff-dev-toolkit には同じ「知っていて踏む」クラスをゲート側で止めた先例
# （guard-exit-code.sh の `pipestatus`）がある。壊れ方はエージェントがその場で組み立てる
# Bash 呼び出しの文字列に現れるので、PreToolUse の担当範囲になる。
#
# ## 何を止めるか（判定規則はこの hook に置かない）
#
# 述語の正本は共有ヘルパ `tests/lib/literal-write-scan.sh`（OBS-225）。止めるのは、呼び出し
# 文字列だけで「意図と違う本文・値になる」と断定できる形に限る（Issue `#1787` の AC1 の実測で
# 候補を絞った。構文エラーで大きな音で落ちる型は止めない）。Q は bash の値が変わることを断定し、
# 変わった値が後段（jq・perl・node）で構文エラーになるか無音で誤った結果になるかは区別しない
# （Issue `#2651` の再走査の標本で、構文エラー 7 件に対して無音の誤り・一致範囲の変化が 12 件）:
#   A: `perl -i` の単一引用符プログラムに入ったシェル変数の綴り（`"$REPO"` → Perl 変数として
#      展開されて `""`）
#   B: perl / node が `$ENV{NAME}` / `process.env.NAME` で読む NAME を、同じ呼び出しが
#      export せずに代入している（値が子プロセスへ渡らず空 / undefined）
#   D: インタプリタ（python / node / perl / ruby）へ引用付き heredoc で渡すプログラムの二重バックスラッシュ
#      + 英数字（Bash ツールが `\\` を `\` に解釈し、実際の改行・NUL が書き込まれる。Issue `#2450` / OBS-324）
#   H: 同じインタプリタへ引用なし heredoc で渡すプログラムのバッククォートやドル括弧（Issue `#2890` / OBS-585）
#   P: pwsh / powershell の -Command の本文の、二重引用符の文字列の中のバッククォート + エスケープ文字
#      （`` `b `` がバックスペースになる。Issue `#2496` / 導入先 OBS-037）
#   Q: ヒアドキュメントの本文の外（コマンド行の引数）の二重バックスラッシュのうち、Bash ツールが `\\` を `\` に
#      解釈すると bash の値が変わる形（単一引用符・引用なし・二重引用符で次が $ ` " \ 改行・$'…' で次が
#      エスケープ文字。grep のパターンや case の照合の値が黙って変わる。Issue `#2651` / OBS-324）
#
# ## 針が当たらない入力の既定（TESTING.md の同名節）
#
# fail-open（無音 exit 0）にする面 — 判定の対象外であることが入力から確定している:
#   - Bash 以外のツール / 空のコマンド / JSON でない入力（jq の rc=5）
#   - `jq` 不在（コマンド本文を取り出せず、候補かどうかも決められない）
#   - 生の入力が候補でない（`perl` の綴りと `$` の組も、`node` の綴りと `process.env` の組も、
#     heredoc とバッククォート・ドル括弧の組も、Claude Code 上の二重バックスラッシュも、
#     pwsh / powershell の綴りとバッククォートの組も無い）。H の引用・受け側の判定は共有ヘルパに委ねる。
#     二重バックスラッシュ（述語 D・Q）は Claude Code の環境（CLAUDECODE=1・grok root 無し）でだけ候補に数える —
#     ほかのホストでは D・Q を落とすので、判定不能の deny の面を広げない
#
# fail-closed（理由付き deny）にする面 — **候補コマンドに限る**。判定を完了できないのに
# 通すと、守ろうとしている失敗（無音で本文が変わる）をそのまま通す:
#   - ASDD ゲートが検証不能を返す（無効の rc 3 は素通し）
#   - 判定ヘルパのファイルが無い / 読めない / source に失敗する / 関数が無い
#   - 引用・展開・heredoc が閉じないまま入力が終わる（判定ヘルパの rc 4）
#   - awk が非 0 で終わる（不在 127・破損）
#   - jq のフィルタ実行が parse 以外で失敗する
# 候補に限るのは、ヘルパが壊れた瞬間に**すべての** Bash 呼び出しが止まって復旧作業が
# できなくなるのを避けるため（guard-exit-code.sh / guard-zsh-glob.sh と同じ面の切り方）。
#
# ## 出力チャネルと抜け道
#
# PreToolUse でエージェントに届くのは `permissionDecision: "deny"` の理由文だけなので、
# 抜け道付きの deny で返す。deny の JSON を組み立てる jq が失敗したら黙って許可に
# 落とさず、exit 2 + stderr のブロック経路へ落とす。
#   - この呼び出しだけ通す: Bash ツールへ渡すコマンドの**先頭の語**を環境代入
#     `FF_LITERAL_WRITE_ACK=1` にする（前に別の環境代入・文があると無効。guard-exit-code.sh の
#     ACK と同じ単位 — Bash ツールの 1 呼び出し）。Perl 変数を意図して書いた場合
#     （`$Config` など大文字始まりの Perl 変数）や、呼び出しの外で export 済みの名前の誤検知用
#   - ガードごと止める: 環境変数 `FF_DEV_TOOLKIT_SKIP=literal-write`
#
# 書き換え先が一意に決まる形（公開 https://github.com/feel-flow/ff-dev-toolkit/issues/163）: 検出がすべて D / Q
# （Bash ツールがコマンド文字列の `\\` を `\` に縮めること）だけで、元のコマンドに CR と JSON の Unicode
# エスケープ（`\u` + 16 進 4 桁）が無いときは、停止文にこの呼び出しのコマンドを本文として載せ（同じバイト列。
# 4000 バイトを超える回は再掲しない）、Write でファイルへ書いて `bash <ファイル>` で実行する手順を返す。
# ファイルの中の `\\` は書いたとおりに bash へ届くので、同じデータのまま 1 回で復帰できる。A / B / H / P を含む回は
# ファイルへ移しても値が変わるので載せない。JSON の Unicode エスケープ（`\u` + 16 進 4 桁）を含む回は Write
# ツールの JSON 入力で生の 1 文字へ復号されうるため載せず、`chr(92)` 等コードポイントから組み立てる注記を返す。
# 入力の書き換え（updatedInput で `bash <ファイル>` へ差し替える形）は採らない — 本文がファイルへ移ると、ホストの
# 権限判定と集約入口の再検査が中身を読めなくなる（guard-zsh-glob.sh が `bash <<'EOF'` へ包み直す案を採らないのと同じ理由）。
#
# 既知の限界（素通しする形）は判定ヘルパの冒頭にまとめてある。
#
# 互換性: bash 3.2（stock macOS）。連想配列・readarray を使わない。
# 環境変数:
#   FF_DEV_TOOLKIT_SKIP=literal-write  このガードを無効化する

# fail-open の面を持つため set -e / set -u は使わない。

# stdin は bash 組み込みの read で読み切る（外部コマンドに依存しない）。opt-out や
# 早期終了の経路でも読み切ってから抜け、書き手（ホスト）に EPIPE / SIGPIPE を返さない。
input=""
IFS= read -r -d '' input || true

# ASDD ゲートは drain より後に置く（ゲートの早期終了で stdin 未読のまま抜けないため）。
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks
asdd_rc=$?
asdd_unverifiable=0
case "$asdd_rc" in
  0) : ;;
  3) exit 0 ;;
  *) asdd_unverifiable=1 ;;
esac

# 宣言の判定は共通関数 scripts/lib/l4-declarations.sh（ADR-087）。読めないときは止めない側に倒す。
# shellcheck source=../scripts/lib/l4-declarations.sh
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'literal-write'; then exit 0; fi

# ---- 安価な前置フィルタ（候補でなければ何も読まずに抜ける） -------------------------
# 候補: perl の綴りと `$` の両方がある（述語 A・B の perl 側）、または node の綴りと
# `process.env` の両方がある（述語 B の node 側。`$` を含まずに成立する）
# 述語 D（インタプリタへ渡す heredoc）と述語 Q（コマンド行）は二重バックスラッシュ、述語 P は pwsh / powershell の
# 綴りとバッククォート。述語 H は heredoc とコマンド置換の記号の組み合わせ。
# 二重バックスラッシュは、生の入力（JSON）では 1 本の `\` が `\\` で現れるので `\\\\`（4 本）で
# 探す — 2 本で探すと、Windows の cwd・transcript_path のパスを持つすべての呼び出しが候補になる。D・Q は Claude Code
# 固有なので、Claude Code の環境（CLAUDECODE=1・grok root 無し）でだけ数える（入力の model による絞り込みは後段）。
bs_host=0
if [ "${CLAUDECODE:-}" = 1 ] && [ -z "${GROK_PLUGIN_ROOT:-}" ]; then bs_host=1; fi
is_candidate() { # <text> <二重バックスラッシュの綴り（生の入力は 4 本、取り出したコマンドは 2 本）>
  case "$1" in
    *perl*) case "$1" in *'$'*) return 0 ;; esac ;;
  esac
  case "$1" in
    *node*) case "$1" in *process.env*) return 0 ;; esac ;;
  esac
  case "$1" in
    *'<<'*) case "$1" in *'`'* | *'$'*'('*) return 0 ;; esac ;;
  esac
  if [ "$bs_host" = 1 ]; then
    case "$1" in
      *"$2"*) return 0 ;;
    esac
  fi
  case "$1" in
    *[Pp][Ww][Ss][Hh]* | *[Pp][Oo][Ww][Ee][Rr][Ss][Hh][Ee][Ll][Ll]*)
      case "$1" in *'`'*) return 0 ;; esac ;;
  esac
  return 1
}
is_candidate "$input" '\\\\' || exit 0

command -v jq >/dev/null 2>&1 || exit 0

HELPER_DIR="${BASH_SOURCE[0]%/*}/../tests/lib"
HELPER_DIR_SHOWN="$HELPER_DIR"
case "$HELPER_DIR_SHOWN" in
  hooks/../*) HELPER_DIR_SHOWN="${HELPER_DIR_SHOWN#hooks/../}" ;;
  */hooks/../*) HELPER_DIR_SHOWN="${HELPER_DIR_SHOWN%%/hooks/../*}/${HELPER_DIR_SHOWN#*/hooks/../}" ;;
esac

# 停止文の共通形（末尾 3 行。scripts/lib/stop-block.sh / Issue `#2712`）。deny するときだけ読む。
# 読めないときは stop-block-unavailable の 3 行で止める（deny 自体は変えず、素通しにしない）。
STOP_BLOCK_LIB="${BASH_SOURCE[0]%/*}/../scripts/lib/stop-block.sh"

# deny の JSON を組み立てて出す。理由文の末尾へ停止文の 3 行を足す。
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
    printf 'ff-dev-toolkit guard-literal-write: deny の JSON を組み立てられませんでした（jq rc=%s）。exit 2 でブロックします。\n' "$rc" >&2
    printf '%s\n' "$reason" >&2
    exit 2
  fi
  printf '%s\n' "$out"
  exit 0
}

lw_bs='\'

deny_unavailable() { # <理由>
  deny "⚠️ ff-dev-toolkit guard（literal-write: シェルの値が別言語のプログラムへ届かない形）: **判定不能**のため停止しました（${1}）。
判定ヘルパ（${HELPER_DIR_SHOWN}/literal-write-scan.sh）で候補コマンドの走査を完了できませんでした。判定できないまま通すと、意図しない展開で実行内容やファイル本文が変わる形を素通しします。
対処:
  1) ff-dev-toolkit を更新・再インストールしてヘルパを復旧する
  2) ファイル本文は Write / Edit ツールで直接書く（シェルを経由しない。ただし ${lw_bs}uXXXX を残す本文は chr(92) や bytes([92]) などコードポイントから組み立てる）
  3) このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_LITERAL_WRITE_ACK=1 を付けて再実行する
  4) ガードごと止める: 環境変数 FF_DEV_TOOLKIT_SKIP=literal-write を設定する" \
    literal-write-unavailable tests/lib/literal-write-scan.sh \
    "判定ヘルパで走査を完了できないため、候補コマンドを判定不能として止めた" \
    "ff-dev-toolkit を更新・再インストールしてヘルパを復旧する（このコマンドに限って通すなら先頭へ FF_LITERAL_WRITE_ACK=1 を付けて再実行する）"
}

jq_rc=0
# 空の区切り語で閉じる heredoc があるので、コマンド末尾の改行を保持する。
# Claude Code の形でない入力か（1 文字目）と CR 有無（2 文字目）を同じ 1 回の jq で取り出し、後段の jq 再起動を避ける。
jq_out="$(printf '%s' "$input" | jq -j 'if type == "object" then (if ((has("model") | not) or ((.context_window | type) == "object" and (has("turn_id") | not))) then "0" else "1" end) + (if .tool_name == "Bash" then ((.tool_input // {}) | if type == "object" then (.command // "") else "" end) | if type == "string" then (if contains("\r") then "1" else "0" end) + . else "0" end else "0" end) else "00" end + "."' 2>/dev/null)" || jq_rc=$?
if [ "$jq_rc" -ne 0 ]; then
  # rc=5 は入力が JSON でない（対象外として素通し）。それ以外はフィルタ自体の失敗。
  [ "$jq_rc" -eq 5 ] && exit 0
  deny_unavailable "コマンド本文の取り出し（jq）が失敗しました（rc=${jq_rc}）"
fi
case "$jq_out" in
  [01][01]*.)
    other_host="${jq_out:0:1}"
    has_cr="${jq_out:1:1}"
    cmd="${jq_out#??}"
    cmd="${cmd%.}"
    ff_drop_cr cmd  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
    ;;
  *)
    deny_unavailable "コマンド本文の取り出し（jq）の出力が想定形式と一致しません"
    ;;
esac
[ -n "$cmd" ] || exit 0

is_candidate "$cmd" '\\' || exit 0

# ---- 抜け道: コマンドの先頭（先頭の空白・タブ・改行だけを剥がす）の FF_LITERAL_WRITE_ACK=1 ----
# 先頭の語そのものに限る（guard-exit-code.sh / guard-zsh-glob.sh の ACK と同じリテラル判定）。
ack_probe="$cmd"
while :; do
  case "$ack_probe" in
    " "* | "	"* | "
"*) ack_probe="${ack_probe#?}" ;;
    *) break ;;
  esac
done
case "$ack_probe" in
  'FF_LITERAL_WRITE_ACK=1 '* | 'FF_LITERAL_WRITE_ACK=1	'* | 'FF_LITERAL_WRITE_ACK=1
'*) exit 0 ;;
esac

# ASDD ゲートが検証不能を返した回は、候補コマンドに限りここで止める（ACK の判定より後 —
# deny 文が案内する「先頭へ FF_LITERAL_WRITE_ACK=1」が効く位置）。
if [ "$asdd_unverifiable" -eq 1 ]; then
  deny_unavailable "ASDD 設定を検証できません（asdd_hook_enabled rc=${asdd_rc}。.asdd/config.json があるのに node が無い・設定を読めない等）"
fi

# ---- 判定（共有ヘルパへ委ねる） ------------------------------------------------
SCAN_HELPER="$HELPER_DIR/literal-write-scan.sh"
[ -f "$SCAN_HELPER" ] && [ -r "$SCAN_HELPER" ] || deny_unavailable "判定ヘルパのファイルが無いか読めません（${HELPER_DIR_SHOWN}/literal-write-scan.sh）"
# shellcheck source=../tests/lib/literal-write-scan.sh
. "$SCAN_HELPER" 2>/dev/null || deny_unavailable "判定ヘルパの読み込みに失敗しました"
[ "$(type -t ff_literal_write_scan_all 2>/dev/null)" = "function" ] || deny_unavailable "判定ヘルパに ff_literal_write_scan_all がありません"
scan_rc=0
hits="$(ff_literal_write_scan_all "$cmd")" || scan_rc=$?
case "$scan_rc" in
  0) : ;;
  5) deny_unavailable "判定ヘルパの awk が走査の完了印を出さずに終わりました（awk の差し替え・途中終了）" ;;
  4) deny_unavailable "引用・展開・heredoc（'…' / \"…\" / \${…} / \$(…) / バッククォート / <<EOF）が閉じないまま入力が終わったか、入れ子の bash -c が 3 段を超えたため、走査を完了できません" ;;
  *) deny_unavailable "判定ヘルパの走査（awk）が失敗しました（rc=${scan_rc}）" ;;
esac
[ -n "$hits" ] || exit 0
# 述語 D・Q の前提（コマンド文字列の `\\` が bash へ渡る前に `\` へ縮む）は Claude Code の Bash ツール固有なので、
# Claude Code 以外のホストでは D・Q の検出を落とす（Codex / grok では書いたとおりに届く）。Claude Code の判定は
# 書き換え系の hook（guard-exit-code.sh / guard-zsh-glob.sh）と同じく CLAUDECODE=1・grok root 無し・入力が Claude Code の
# 形（model が無いか、context_window があって turn_id が無い。Issue `#3323`）であること — Claude Code の Bash ツールから起動した codex exec は CLAUDECODE=1 を受け継ぐので、CLAUDECODE だけで決めない。
d_host="${CLAUDECODE:-}"
if [ -n "${GROK_PLUGIN_ROOT:-}" ] || [ "$other_host" = 1 ]; then
  d_host=""
fi
if [ "$d_host" != 1 ]; then
  kept=""
  while IFS= read -r hit_line; do
    case "$hit_line" in
      "" | D"	"* | Q"	"*) continue ;;
    esac
    kept="${kept:+${kept}
}${hit_line}"
  done <<EOF
$hits
EOF
  hits="$kept"
  [ -n "$hits" ] || exit 0
fi

# ---- deny 文（検出した名前と書き換え案。最大 5 件） ---------------------------------
tab='	'
listed=""
hit_n=0
has_a=0
has_b=0
has_d=0
has_h=0
has_p=0
has_q=0
while IFS= read -r hit_line; do
  [ -n "$hit_line" ] || continue
  hit_n=$((hit_n + 1))
  kind="${hit_line%%"${tab}"*}"
  rest="${hit_line#*"${tab}"}"
  name="${rest%%"${tab}"*}"
  lang="${rest#*"${tab}"}"
  case "$kind" in
    A) has_a=1 ;;
    B) has_b=1 ;;
    D) has_d=1 ;;
    H) has_h=1 ;;
    P) has_p=1 ;;
    Q) has_q=1 ;;
  esac
  [ "$hit_n" -le 5 ] || continue
  case "$kind" in
    A) listed="${listed}
  \$${name}（perl -i のプログラム）→ Perl 変数 \$${name} として展開され、未定義なので空文字になります" ;;
    B) listed="${listed}
  ${name}（${lang} が環境から読む）→ この呼び出しで export せずに代入しているので子プロセスへ渡らず、空 / undefined になります" ;;
    D) listed="${listed}
  ${name}（${lang} へ引用付き heredoc で渡すプログラム）→ Bash ツールが \\\\ を \\ に解釈するので、プログラムには 1 本のバックスラッシュの escape が届き、文字列リテラルの中で実際の改行・NUL などに変わります" ;;
    H)
      case "$name" in
        backtick) marker='バッククォート' ;;
        dollar-paren) marker='$(' ;;
        *) marker='コマンド置換の記号' ;;
      esac
      listed="${listed}
  ${marker}（${lang} へ渡す引用なし heredoc の本文）→ シェルがインタプリタへ渡す前に展開します" ;;
    P) listed="${listed}
  ${name}（PowerShell の -Command に渡す本文の二重引用符の文字列）→ PowerShell のエスケープとして解釈され（\`b はバックスペース・\`n は改行・\`0 は NUL など）、照合する文字列や書き込む本文が変わります" ;;
    Q)
      case "$lang" in
        single) where="単一引用符の中" ;;
        double) where="二重引用符の中で、次が \$ / バッククォート / \" / \\ / 改行" ;;
        bare) where="引用の外" ;;
        *) where="\$'…' の中で、次がエスケープ文字" ;;
      esac
      listed="${listed}
  ${name}（コマンド行の引数・${where}）→ Bash ツールが \\\\ を \\ に解釈してから bash へ渡すので、bash が作る値が書いたものと変わります" ;;
  esac
done <<EOF
$hits
EOF
[ "$hit_n" -le 5 ] || listed="${listed}
  （ほか $((hit_n - 5)) 件）"

summary=""
[ "$has_h" -eq 0 ] || summary="引用なし heredoc の本文に、シェルがインタプリタへ渡す前に展開する記号があります。"
[ "$has_a" -eq 0 ] && [ "$has_b" -eq 0 ] || summary="${summary}この Bash 呼び出しは、シェルの変数を別言語（perl / node）のプログラムの中で読もうとしていますが、値がそのプログラムへ届きません。エラーにならずに**ファイル本文が無音で変わります**（空文字の挿入・\`\"\$REPO\"\` → \`\"\"\`。導入先の観測台帳 OBS-130 の再発機序）。"
[ "$has_d" -eq 0 ] || summary="${summary}この Bash 呼び出しは、インタプリタ（python / node / perl / ruby）へ引用付き heredoc で渡すプログラムに二重バックスラッシュの escape（\\\\n / \\\\0 など）を含みます。Claude Code の Bash ツールはコマンド文字列の \\\\ を bash へ渡す前に \\ へ解釈するので、区切り語を引用した heredoc でも防げず、プログラムが書き込む本文に**実際の改行・NUL が無音で入ります**（観測台帳 OBS-324 の再発機序）。"
[ "$has_q" -eq 0 ] || summary="${summary}この Bash 呼び出しは、コマンド行の引数（ヒアドキュメントの本文の外）に二重バックスラッシュを含みます。Claude Code の Bash ツールはコマンド文字列の \\\\ を bash へ渡す前に \\ へ解釈するので、単一引用符の中・引用の外などでは、grep のパターン・printf の書式・case の照合・パスの**値が書いたものから無音で変わります**（観測台帳 OBS-324 の再発機序）。"
[ "$has_p" -eq 0 ] || summary="${summary}この Bash 呼び出しは、pwsh / powershell の -Command に渡す本文の二重引用符の文字列の中に、バッククォート + PowerShell のエスケープ文字を含みます。PowerShell は二重引用符の中のバッククォートをエスケープとして読むので、Markdown のインラインコード（\`b2821ed\` など）を含む置換文字列は**照合する文字列も書き込む本文も無音で変わります**（導入先の観測台帳 OBS-037 の再発機序）。"

# JSON の Unicode エスケープ（\u + 16 進 4 桁）を含むコマンドは、Write / Edit ツールの入力 JSON で
# 生の 1 文字へ復号されうるため、述語別案内と unique_block の両方で直接書き込みを案内しない。
has_u_escape=0
case "$cmd" in
  *'\u'[0123456789ABCDEFabcdef][0123456789ABCDEFabcdef][0123456789ABCDEFabcdef][0123456789ABCDEFabcdef]*) has_u_escape=1 ;;
esac

advice=""
[ "$has_h" -eq 0 ] || advice="${advice}
  - heredoc の区切り語を引用する（例: <<'PY'）。本文に差し込む値は環境変数またはファイルでインタプリタへ渡す。"
if [ "$has_a" -ne 0 ] || [ "$has_b" -ne 0 ]; then
  if [ "$has_u_escape" -eq 1 ]; then
    advice="${advice}
  - 新規ファイルや追記は、引用付き heredoc で置く: cat > <file> <<'EOF' … EOF（区切り語を引用すると本文は何も展開されない。ただし Claude Code では本文の \\\\ も \\ に縮み、${lw_bs}uXXXX を含む本文は Write ツールでも復号されうるため、コードポイントから組み立てるスクリプトで書き出す）"
  else
    advice="${advice}
  - 新規ファイルや追記は、引用付き heredoc で置く: cat > <file> <<'EOF' … EOF（区切り語を引用すると本文は何も展開されない。ただし Claude Code では本文の \\\\ も \\ に縮むので、バックスラッシュを含む本文は Write ツールで書く）"
  fi
fi
if [ "$has_a" -ne 0 ]; then
  if [ "$has_u_escape" -eq 1 ]; then
    advice="${advice}
  - 置換後の本文にシェル変数の値を入れたいなら: ${lw_bs}uXXXX を含む本文はコードポイントから組み立てて書き出す。perl に渡すなら export して \$ENV{NAME} で読むか、二重引用符のプログラムにしてシェルに展開させる
  - 本文へ \`\$NAME\` という文字列そのものを書きたいなら: Perl 側で \\\$NAME とエスケープする（単一引用符の中の \\\$ はそのまま perl へ届く）"
  else
    advice="${advice}
  - 置換後の本文にシェル変数の値を入れたいなら: 本文を Write / Edit ツールで直接書く。perl に渡すなら export して \$ENV{NAME} で読むか、二重引用符のプログラムにしてシェルに展開させる
  - 本文へ \`\$NAME\` という文字列そのものを書きたいなら: Perl 側で \\\$NAME とエスケープする（単一引用符の中の \\\$ はそのまま perl へ届く）"
  fi
fi
[ "$has_b" -eq 0 ] || advice="${advice}
  - 環境経由で渡すなら: 代入を export NAME=… にする、またはコマンドの前置代入（NAME=… perl …）にする"
if [ "$has_d" -ne 0 ]; then
  if [ "$has_u_escape" -eq 1 ]; then
    advice="${advice}
  - プログラムは Write / Edit ツールでファイル（scratchpad の patch.py など）に書き、中の ${lw_bs}uXXXX は直接書かず chr(92) や bytes([92]) 等で組み立ててから python3 <そのファイル> のように実行する。実行前に保存したバイトを期待値と照合する（markdown-patch-discipline.md「リテラル書き込みの既定経路」）"
  else
    advice="${advice}
  - プログラムは Write / Edit ツールでファイル（scratchpad の patch.py など）に書き、python3 <そのファイル> のように実行する。実行前に保存したバイトを期待値と照合する（markdown-patch-discipline.md「リテラル書き込みの既定経路」）"
  fi
fi
if [ "$has_q" -ne 0 ]; then
  if [ "$has_u_escape" -eq 1 ]; then
    advice="${advice}
  - このコマンドには ${lw_bs}uXXXX が含まれるため、run.sh や grep -f のパターンファイルを Write ツールで直接書かず、chr(92) や bytes([92]) のようにコードポイントから組み立てるスクリプトで書き出し、保存バイトを期待値と照合してから実行・参照する"
  else
    advice="${advice}
  - コマンドを Write ツールでスクリプトファイル（scratchpad の run.sh など）に書き、bash <そのファイル> で実行する（ファイルの中の \\\\ は書いたとおりに bash へ届く）
  - grep のパターンは Write ツールでファイルに書き、grep -f <ファイル> で渡す"
  fi
fi
if [ "$has_p" -ne 0 ]; then
  if [ "$has_u_escape" -eq 1 ]; then
    advice="${advice}
  - PowerShell の置換の値は ${lw_bs}uXXXX を直接書かずコードポイントから組み立ててファイルへ書き出し、[IO.File]::ReadAllText('<ファイル>') で読む
  - 文字列を単一引用符（'…'）かヒアストリング @'…'@ にする（中のバッククォートをエスケープとして読まない）。スクリプトは ${lw_bs}uXXXX を直書きしない形で .ps1 へ用意して -File で渡す"
  else
    advice="${advice}
  - PowerShell の置換の値は Write ツールでファイルにし、[IO.File]::ReadAllText('<ファイル>') で読む
  - 文字列を単一引用符（'…'）かヒアストリング @'…'@ にする（中のバッククォートをエスケープとして読まない）。スクリプトは Write で .ps1 に書いて -File で渡す"
  fi
fi

# ---- 書き換え先が一意に決まる形（公開 https://github.com/feel-flow/ff-dev-toolkit/issues/163） ----------------
# 検出がすべて D / Q（Bash ツールがコマンド文字列の \\ を \ に縮めること）だけなら、同じコマンドをファイルから
# bash へ渡せば、ファイルの中の \\ は書いたとおりに届く。書き換え先はこの呼び出しのコマンドそのもの（同じバイト列）
# なので、停止文に本文として載せ、Write でファイルへ書いて bash <ファイル> で実行する手順を返す。
# A / B / H / P を含む回は、ファイルへ移しても値が変わる（変数が届かない・展開される・PowerShell が読む）ので載せない。
# 入力の書き換え（updatedInput で bash <ファイル> へ差し替える）は使わない — 本文がファイルへ移ると、ホストの
# 権限判定と集約入口の再検査が中身を読めなくなる（guard-zsh-glob.sh の「案 B を採らない」と同じ理由）。
# 元のコマンドに CR がある回は、判定用に CR を落とした cmd が元と同じバイト列でないので載せない。
# 元のコマンドに JSON の Unicode エスケープ（\u + 16 進 4 桁）を含む回は、Write ツールの入力 JSON で生の 1 文字へ
# 復号されうるため「1 文字も変えずに書く」一意な書き換え先を出さず、コードポイントから組み立てる手順の注記を返す。
unique_block=""
lw_begin='----- 本文ここから -----'
lw_end='----- 本文ここまで -----'
if [ "$has_a" -eq 0 ] && [ "$has_b" -eq 0 ] && [ "$has_h" -eq 0 ] && [ "$has_p" -eq 0 ] \
  && { [ "$has_d" -eq 1 ] || [ "$has_q" -eq 1 ]; } \
  && [ "$has_cr" = 0 ]; then
  case "$has_u_escape:$cmd" in
    1:*)
      unique_block="
（このコマンドには JSON の Unicode エスケープ（${lw_bs}uXXXX）が含まれるため、Write ツールでそのまま書き出す一意な書き換え先は出しません。上の手順のとおり chr(92) や bytes([92]) のようにコードポイントから組み立てるスクリプトで書き出し、実行前に保存バイトを照合してください）"
      ;;
    *"$lw_begin"* | *"$lw_end"*) : ;;
    *)
      _lw_had_lc=0
      [ -n "${LC_ALL+x}" ] && _lw_had_lc=1
      _lw_old_lc="${LC_ALL-}"
      LC_ALL=C
      cmd_bytes="${#cmd}"
      if [ "$_lw_had_lc" -eq 1 ]; then LC_ALL="$_lw_old_lc"; else unset LC_ALL; fi
      unique_block="
書き換え先（一意に決まります）: 検出はどれも Bash ツールがコマンド文字列の \\\\ を \\ に縮めることによるもので、同じコマンドをファイルから bash へ渡せば、ファイルの中の \\\\ は書いたとおりに届きます。
  1) Write ツールで、作業ツリーの外のファイル（例: scratchpad の run.sh）へ、この呼び出しのコマンドを 1 文字も変えずに書く
  2) Bash ツールで bash <そのファイルの絶対パス> を実行する（ホストのシェルが zsh でも bash で実行されます。Bash ツールへ渡すコマンドには \\\\ を書かない）"
      if [ "$cmd_bytes" -le 4000 ]; then
        cmd_shown="$cmd"
        case "$cmd_shown" in
          *"
") : ;;
          *) cmd_shown="${cmd_shown}
" ;;
        esac
        unique_block="${unique_block}
本文（この呼び出しのコマンドと同じバイト列。区切りの 2 行は含めない）:
${lw_begin}
${cmd_shown}${lw_end}"
      else
        unique_block="${unique_block}
（コマンドが ${cmd_bytes} バイトと長いので、本文はここに再掲しません。この呼び出しのコマンドをそのまま書いてください）"
      fi
      ;;
  esac
fi

deny "⚠️ ff-dev-toolkit guard（literal-write: 書き込む本文がシェル・別言語の解釈で無音に変わる形）: ${summary}
検出した箇所:${listed}
次のいずれかで書き直してください:
  - ファイル本文は Write / Edit ツールで直接書く（シェルも別言語のリテラルも経由しない。ただし下の Unicode エスケープを残す本文を除く）
  - JSON の Unicode エスケープ（${lw_bs}uXXXX、例: C# の ${lw_bs}uE838）を文字として残したい本文・検索パターンは、Write / Edit ツールでも入力 JSON の復号で生の 1 文字へ変わりうるため直接書かず、chr(92) や bytes([92]) のようにコードポイントから組み立てて書き出すスクリプトを Write ツールで作成して実行し、実行・適用前に保存バイトを独立の期待値と照合する（markdown-patch-discipline.md「リテラル書き込みの既定経路」）${advice}${unique_block}
誤検知の場合（大文字始まりの Perl 変数を意図して書いた・呼び出しの外で export 済み・バックスラッシュ / バッククォートの解釈を承知のうえで書いた等）は、コマンドの**先頭**へ環境代入を付けて再実行します: FF_LITERAL_WRITE_ACK=1 <コマンド>
このガードを止める場合は環境変数 FF_DEV_TOOLKIT_SKIP=literal-write を設定します。判定の正本は ${HELPER_DIR_SHOWN}/literal-write-scan.sh です。" \
  literal-write tests/lib/literal-write-scan.sh \
  "書き込む本文・値がシェルや別言語の解釈で無音に変わる形を検出した" \
  "ファイル本文は Write / Edit ツールで直接書く（${lw_bs}uXXXX を残す場合はコードポイントから組み立てる。誤検知ならコマンドの先頭へ FF_LITERAL_WRITE_ACK=1 を付けて再実行する）"
