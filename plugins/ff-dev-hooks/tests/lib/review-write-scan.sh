#!/usr/bin/env bash
#
# レビュー走行中ガード（hooks/guard-review-in-flight.sh）の **Bash 経由の作業ツリー書き込み走査**。
# hook が `hooks/../tests/lib/` から source する共有ライブラリ（`exit-code-guard.sh` /
# `heredoc-strip.sh` と同じ配置。hook 本体の行数を分割閾値の内側に保つため、判定はここに置く）。
#
# 目的: 走行中ロック / レーンが生きている間に、作業ツリー内のファイルを書き換える Bash
# コマンド（`python3` のパッチスクリプト・`sed -i` / `tee` / リダイレクト等）を deny する。
#
# 線引き:
#   - ツリー外（scratchpad / `mktemp -d` / /tmp）への書き込みは止めない。走行中の規定が求める
#     「対応は下書きに留めよ」を実行できなくなるため
#   - レビュー出力先（`${ROOT}/.review-results/`）は編集系ツールと同じく止めない
#   - 「ツリー」は**凍結の対象ツリー**の集合（ff_write_scan_init の第 4 引数。既定は cwd のツリー）。
#     hook はロックなら cwd のツリー、レーンならレーンに記録した対象ツリー（レビュー対象の worktree。
#     tests/lib/review-lane-scope.sh）を渡す。別 worktree のレビューだけが走っている間は、cwd の
#     ツリーへの書き込みも止めない（Issue `#1760` の追記。止めるのは対象ツリーを名指す書き込み）
#   - 書き込み先を判定できない（変数展開・読めないスクリプト・stdin プログラム・cd 先不明の相対
#     パス・マーカー行に書き込み先リテラルが無い）ときは、**コマンド行そのもの**（その場で組み立てた
#     `-c` / heredoc / `$(…)` を含む）で、かつ cwd のツリーが凍結対象のときに限り deny 側へ倒す。
#     既存ファイルの本文（`bash x.sh` / `./x.py` / `source x` / `< file`）の中の判定不能は止めない
#     — 本文の書き込み先は実行時の変数・引数で組まれるのが普通で、判定不能は書き込みの兆候では
#     ないため（OBS-183: 11 回の再発はすべて、書き込みの無い実行・ツリー外への書き込みを本文の
#     判定不能で止めた形）。本文でもリテラルに判定できるツリー内への書き込みは止める。Bash 経由で
#     ツリーが動いた場合の最終防御は multi-agent.sh のリビジョン検証（結果の破棄）が持つ
#   - 走査そのものが成立しない入力（字句解析の失敗・本文が空またはコメントだけ・未終端 heredoc・
#     字句解析器 / heredoc ヘルパの不在・マーカー走査の grep の失敗・バイナリ判別の失敗）は、
#     ファイル本文の中でも別ツリーのレビュー中でも止める（ws_fail。針が当たらない入力を
#     「書き込み無し」の緑へ畳まない）
#   - コメントと heredoc 本文はデータとして落とす。語分割は引用符を保ち、引用符の外のリダイレクト
#     演算子だけを独立した語にする（tests/lib/review-shell-lex.sh。`'s/a b/c d/'` を割らない）。
#     `[[ … ]]` / `(( … ))` / `$(( … ))` の中の `>` は比較演算子（算術展開内の `$(…)` やバッククォートは
#     引き続き走査し、`$( (cmd) > f )` や `$((cmd) > f)` のコマンド置換は従来どおり走査する）
#   - 実行形式（Mach-O / ELF）の直接実行は本文を読まない（PATH から引いた同名コマンドと同じ扱い）。
#     `bash -n`（構文検査）は実行しないので本文を読まない
#   - 区間先頭の `FF_REVIEW_LOCK_ACK=1` は、その区間の入れ子の走査（本文の区間）で消えない
#   - gitignore 済みのパスは**ツリー内でも止めない**。結果の破棄を決めるリビジョン指紋
#     （scripts/adapters/adapter-common.sh の capture_repo_snapshot）は
#     `git status --porcelain` / `git diff HEAD` / `git diff --cached` /
#     `git ls-files --others --exclude-standard` の 4 つで組まれており、ignored はその
#     どれにも現れない（同関数の「見えないものを明示しておく」に明記）。指紋に映らない
#     書き込みを止めても守るものが無く、`multi-review` 自身が待ち時間に勧める作業
#     （`gh` の出力を `tmp/` へ受ける形）だけが止まる。判定は `git check-ignore` で、
#     **起動できない / rc が 0 以外はすべて「ignored ではない」= deny 側**へ倒す。
#     免除に当たっても**末端が symlink ならリンク先で判定し直す**（`ignored/link -> tracked`
#     で指紋を動かせるため）。リンクを解決できない回は止める側
#   - インタプリタ（python / node / perl / ruby / awk / sh 系）は**プログラム本文**を取ってから
#     判定する。インライン（`-c` / `-e`）・stdin の heredoc 本文・here-string・`< file`・読める
#     script ファイル（先頭 256 KiB）を本文とし、sh 系（`source` / `.` を含む）は本文を再帰走査
#     （深さ 2 まで）、それ以外は書き込みマーカー（`open(…"w")` / `write_text(` / `writeFileSync(` /
#     `File.write` / perl `-i` 等）を探し、マーカー行の最初のパスリテラルを書き込み先として
#     ツリー包含を判定する（リテラルが無い = 変数経由は判定不能）。マーカーが無ければ読み取り
#     専用として通す（`python3 -c 'print(1)'` を止めない）
#   - `$(…)` / バッククォートの本文はサブシェルとして再帰走査する（`echo "$(rm x)"` を見逃さない）
#   - `cd` は相対パスの解決基準を動かす。サブシェル `( … )` と子シェル（`bash -c` / heredoc /
#     `$(…)`）の中の `cd` は親へ漏らさない（`bash -c 'cd /tmp'; touch README.md` はツリー内）
#   - パス語は引用符をまたいで展開する（`"$D"/out/*` は `$D` と `/out` を繋いだ 1 語。引用を残した
#     まま相対パスにすると、ツリー外の一時ディレクトリをツリー内と誤認する）。語全体が単一引用符の
#     ときだけ展開しない。引用されたパス変数の既定値と、単純代入内の読み取り専用の置換だけを解決する
#   - `trap` のコマンド文字列と `eval` のコマンド文字列は、トップレベルと同じ走査へ入れる。
#     `eval` の引数は先に展開する。展開できない `eval` は判定不能（コマンド行では止める）。
#     関数名だけの `trap name SIGNAL` は本文が無いので走査しない（既知の限界）
#   - 同じコマンドの heredoc がちょうど 1 つで、`cat`（ファイル引数が無い）または `tee` が
#     その標準出力をリダイレクトし、その heredoc より後ろに標準入力のリダイレクトが無いときだけ、
#     リダイレクト先がこれから実行するスクリプトと同じパスなら、まだファイルが無くても heredoc
#     本文をそのスクリプトとして走査する。後ろの標準入力が heredoc を置き換える形は本文を推測しない。
#     `printf` のように heredoc を読まないコマンドのリダイレクト先へは載せない
#   - Python の単純代入（`p = "literal"` / `p = Path("literal")` / `p = pathlib.Path("literal")`）は、その書き込み行より前の
#     ものだけを書き込み先に使う。後の代入では先の書き込み先を書き換えない。式・連結・`+=` / `/=` 等の複合代入・型注釈代入・
#     `for` / `with … as` で束縛し直した名前は、それまでのパスを捨てて判定不能にする。同じ行の
#     中で代入と書き込みが並ぶ形は追わず、判定不能のままにする
#   - `Path("literal").replace(...)` は移動元と移動先の両方を書き込みとみなす。`str.replace` は
#     書き込みではない。変数に入った Path の `.replace` は見分けない
#   - 既知の限界: マーカー走査はヒューリスティック（`from os import remove as r` と、変数経由の
#     `Path.replace` は見逃す。`os.replace` はマーカーのまま）。
#     `python3 -m MOD` / stdin から読むプログラム（`curl … | sh`）は本文が無いので判定不能側。
#     `npm` / `make` 等のビルドは対象外。ファイル本文の中の変数経由の書き込み（`D=$(git rev-parse
#     --show-toplevel); echo x > "$D/f"`）は止めない側（上の線引き）。行の途中のコメント（python の
#     `x = 1  # open("f", "w")`）は文字列と区別できないので落とさない（止める側）
#
# 公開関数（hook が呼ぶ）:
#   ff_write_scan_init <ROOT_PHYS> <CWD_PHYS> <OUTPUT_DIR_NAME> [凍結対象ツリー（物理パス。改行区切り）]
#   ff_write_scan <生コマンド> <HEREDOC_STATE: ok|unterminated|unavailable> <HEREDOC_CODE> <HEREDOC_BODIES>
#     0 = 止める対象（WRITE_REASON に理由、WRITE_OVERRIDE に区間先頭の FF_REVIEW_LOCK_ACK=1 の有無）
#     1 = 止めない
#     HEREDOC_STATE が unavailable（hook が heredoc ヘルパを読めない）なら判定不能として止める。
#     それ以外は生コマンドから字句解析し直す（コメント中の `<<` を opener と誤認しない）
# 依存: review-shell-lex.sh（コメント・heredoc の除去と語分割。読めなければ走査全体を判定不能へ倒す）。
# 検査用の差し替え口: FF_WRITE_SCAN_GREP（マーカー走査の grep。失敗（不在 127 等）を
# 「マーカー無し」に畳まず判定不能へ倒すことを suite で実測するため）。
# FF_WRITE_SCAN_GIT（ignored 判定の git。起動できない回を「ignored」に畳まず deny 側へ
# 倒すことを suite で実測するため）。FF_WRITE_SCAN_OD（バイナリ判別の od。判別できない回を
# テキスト / バイナリのどちらにも畳まず止めることを suite で実測するため）。字句解析の awk の
# 差し替え口 FF_LEX_AWK は review-shell-lex.sh のヘッダ。
# 互換性: bash 3.2（stock macOS）。連想配列・readarray・=~ は使わない。

WRITE_HIT=0
WRITE_REASON=""
WRITE_OVERRIDE=0
# 同じコマンドの heredoc が作るスクリプト（0=未記録 / 1=1 件 / 2=複数で使わない）
WS_HEREDOC_N=0
WS_HEREDOC_TARGET=""
WRITE_BASE=""      # 相対パスの解決基準（`cd` で動く。空 = 不明）
WS_ROOT_PHYS=""
WS_OUTPUT_DIR=".review-results"
WS_ACK_VAR="FF_REVIEW_LOCK_ACK"
WS_TOOLKIT_MULTI_AGENT="${BASH_SOURCE[0]%/*}/../../scripts/multi-agent.sh"
WS_TOOLKIT_MULTI_REVIEW="${BASH_SOURCE[0]%/*}/../../scripts/multi-review.sh"
WS_TOOLKIT_SAFE_SEGMENT=0
RESOLVED=""
RESOLVE_WHY=""
VAR_TABLE=""
# HEREDOC_STATE / HEREDOC_CODE / HEREDOC_BODIES は呼び出し側（hook）が決めて ff_write_scan の
# 引数で渡す。source 時にここで初期化すると、先に決めた値を上書きしてしまう
WS_SUB_DEPTH=0
WS_RS="$(printf '\001')" # 区間の区切り（改行を含む区間を運ぶ。NUL は $(…) が落とすので使わない）
WS_SUB_BASE=""
WS_SUB_VARS=""
# 凍結の対象ツリー（物理パス。改行区切り）。走行中ロック・レーンが守るのは「レビュー対象の
# ツリーが静止していること」なので、書き込み先の包含はこの集合に対して判定する（Issue `#1760`）。
# 既定は WS_ROOT_PHYS（cwd のツリー）1 本で、従来と同じ。
WS_TREES=""
# cwd のツリーが凍結の対象か（1 = 対象）。対象でないとき、書き込み先を判定できない形は
# 止めない — 判定不能な書き込み（変数展開・cd 先不明の相対パス）が落ちる先は、ほぼ cwd の
# ツリーであって、凍結されている別ツリーではない。別ツリーを名指しで書く形は判定できるので止まる。
WS_CWD_PROTECTED=1
# 既存ファイルの本文（`bash x.sh` / `./x.py` / `source x` / `< file`）を走査している深さ。
# 0 より大きい間は、書き込み先を判定できない形を止めない（リテラルで判定できる書き込みだけを止める）。
WS_IN_FILE=0
# 止めなかった判定不能の最初の理由（診断用）
WS_SOFT_NOTE=""
# 字句解析ライブラリ（引用符を保つ語分割・コメント除去）。読めない回は走査全体を判定不能へ倒す。
WS_LEX_OK=0
# shellcheck source=./review-shell-lex.sh
if . "${BASH_SOURCE[0]%/*}/review-shell-lex.sh" 2>/dev/null \
  && [ "$(type -t ff_lex_tokens 2>/dev/null)" = "function" ] \
  && [ "$(type -t ff_lex_code 2>/dev/null)" = "function" ] \
  && [ "$(type -t ff_lex_bodies 2>/dev/null)" = "function" ]; then
  WS_LEX_OK=1
fi

ff_write_scan_init() { # <ROOT_PHYS> <CWD_PHYS> <OUTPUT_DIR_NAME> [凍結対象ツリー（改行区切り）] [ACK変数名]
  local t
  WS_ROOT_PHYS="$1"
  WRITE_BASE="$2"
  WS_OUTPUT_DIR="${3:-.review-results}"
  WS_TREES="${4:-}"
  WS_ACK_VAR="${5:-${WS_ACK_VAR:-FF_REVIEW_LOCK_ACK}}"
  # 空行だけの集合（物理パスを引けなかった）は cwd のツリーへ倒す（空集合 = 何も守らない、にしない）
  case "$WS_TREES" in
    *[![:space:]]*) : ;;
    *) WS_TREES="$1" ;;
  esac
  WS_CWD_PROTECTED=0
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    [ "$t" = "$WS_ROOT_PHYS" ] && WS_CWD_PROTECTED=1
  done <<EOF
$WS_TREES
EOF
  WS_IN_FILE=0
  WS_SOFT_NOTE=""
  WRITE_HIT=0
  WRITE_REASON=""
  WRITE_OVERRIDE=0
  VAR_TABLE=""
  WS_SUB_DEPTH=0
  WS_IGNORE_CACHE=""
}

ws_phys_dir() { # <dir> → 物理パス（失敗は空）
  (cd "$1" 2>/dev/null && pwd -P 2>/dev/null)
}
ws_path_within() { # <phys> <root_phys>
  local p="$1" r="$2"
  # Windows（NTFS）は大文字小文字を区別しない。Git Bash の pwd -P は打った綴りのまま返し、git は
  # 実際の綴りを返すので、綴りの大小だけが違う同じパスをツリー外と読まないよう、Git Bash / Cygwin
  # では小文字へ揃えて比べる（揃えないとツリー内への書き込みが凍結をすり抜ける。Issue `#2018`）
  case "${OSTYPE:-}" in
    msys* | cygwin*)
      p="$(printf '%s' "$p" | tr '[:upper:]' '[:lower:]')"
      r="$(printf '%s' "$r" | tr '[:upper:]' '[:lower:]')"
      ;;
  esac
  case "$p" in
    "$r" | "$r"/*) return 0 ;;
  esac
  return 1
}
unquote1() { # <token> → 外側の引用符 1 層を剥がす
  local t="$1"
  case "$t" in
    \"*\") t="${t#\"}"; t="${t%\"}" ;;
    \'*\') t="${t#\'}"; t="${t%\'}" ;;
  esac
  printf '%s' "$t"
}
ws_trim() { # <s>
  local s="$1"
  s="${s#"${s%%[! 	]*}"}"
  s="${s%"${s##*[! 	]}"}"
  printf '%s' "$s"
}

# ---- 変数 -------------------------------------------------------------------------
# コマンド内の単純代入（`O=/path` / `D="$(mktemp -d)"`）と、hook 環境のうち秘密を持たない
# パス系の変数（WS_ENV_PATH_VARS）だけを展開する。それ以外の継承変数は値を読まずに判定不能へ倒す —
# 任意の変数を読むと、ファイル名に書かれた `$TOKEN` の値が拒否理由（WRITE_REASON）へ写る。
# `\$NAME` はシェルでもリテラルなので展開しない。既定値は許可した環境変数とリテラルに限る。
# 読み取り専用のコマンド置換は単純代入の右辺に限る。`$(mktemp …)` の代入は一時領域
# （ツリー外）として扱う — 走行中の規定が勧める「`mktemp -d` へ下書き」を止めないため。
# ただしテンプレートにディレクトリが付く形（`mktemp -d ./x.XXXXXX`）はその配置先で判定する。
# FF_DEV_TOOLKIT_ROOT / CLAUDE_PLUGIN_ROOT / GROK_PLUGIN_ROOT はパスであって秘密ではない。
# 任意の継承変数はここへ足さない（値を拒否理由へ写さないため）。
WS_ENV_PATH_VARS=" HOME TMPDIR TMP TEMP USER LOGNAME CLAUDE_PROJECT_DIR RUNNER_TEMP XDG_RUNTIME_DIR XDG_CACHE_HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME FF_DEV_TOOLKIT_ROOT CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT "
ws_variable_entry() { # <検証済みの変数名>
  printf '%s\n' "$VAR_TABLE" | LC_ALL=C sed -n "/^$1=/p; /^+$1=/p; /^!$1\$/p" | tail -n 1
}

ws_expand_parameter() { # <NAME | NAME-default | NAME:-default> [二重引用符内は 1] [構文検証のみは 1]
  local expr="$1" name="$1" mode="" fallback="" entry val
  WS_PARAMETER_DYNAMIC=0
  WS_PARAMETER_OUT=""
  case "$expr" in
    *-*)
      [ "${2:-0}" -eq 1 ] && [ "${WS_DYNAMIC_CONTEXT:-unknown}" = prefix ] || return 1
      WS_PARAMETER_DYNAMIC=1
      name="${expr%%-*}"
      fallback="${expr#*-}"
      mode='unset'
      case "$name" in *:) name="${name%:}"; mode=empty ;; esac
      case "$WS_ENV_PATH_VARS" in *" ${name} "*) : ;; *) return 1 ;; esac
      case "$fallback" in *[!A-Za-z0-9_./-]*) return 1 ;; esac
      ;;
  esac
  case "$name" in '' | [!A-Za-z_]* | *[!A-Za-z0-9_]*) return 1 ;; esac
  [ "${3:-0}" -eq 0 ] || return 0
  entry="$(ws_variable_entry "$name")" || return 1
  case "$entry" in
    !*) return 1 ;; # 再代入が解けない場合は以前の値や継承値へ戻らない
    +*=*)
      [ "${2:-0}" -eq 1 ] && [ "${WS_DYNAMIC_CONTEXT:-unknown}" != unknown ] || return 1
      WS_PARAMETER_DYNAMIC=1
      val="${entry#*=}"
      ;;
    *=*) val="${entry#*=}" ;;
    *)
      if [ "$name" = "PWD" ]; then
        [ -n "$WRITE_BASE" ] || return 1
        val="$WRITE_BASE"
      else
        case "$WS_ENV_PATH_VARS" in *" ${name} "*) : ;; *) return 1 ;; esac
        # 空文字と未設定を区別し、値に含まれる末尾の改行は取り除かない。
        if val="$(command printenv "$name" 2>/dev/null && printf '.')"; then
          case "$val" in *$'\n.') : ;; *) return 1 ;; esac
          val="${val%$'\n.'}"
        else
          # printenv の 1 だけが未設定。実行できない場合は既定値の根拠にしない。
          [ "$?" -eq 1 ] && [ -n "$mode" ] || return 1
          val="$fallback"
        fi
      fi
      ;;
  esac
  [ "$mode" != empty ] || [ -n "$val" ] || val="$fallback"
  case "$val" in *[[:cntrl:]]*) return 1 ;; esac
  case "$mode:$val" in unset:*[\*\?\[]* | empty:*[\*\?\[]*) return 1 ;; esac
  WS_PARAMETER_OUT="$val"
  printf '%s' "$val"
}

record_assignment() { # <区間> → 単純代入なら VAR_TABLE へ積む（コマンド前置の代入は積まない）
  local seg name value lexed tracked prefix=""
  seg="$(ws_trim "$1")"
  case "$seg" in
    export\ * | local\ * | declare\ * | typeset\ *) seg="$(ws_trim "${seg#* }")"; WS_DYNAMIC_CONTEXT=unknown ;;
  esac
  case "$seg" in
    [A-Za-z_]*=*) : ;;
    *) return 1 ;;
  esac
  name="${seg%%=*}"
  case "$name" in *[!A-Za-z0-9_]*) return 1 ;; esac
  value="${seg#*=}"
  # リダイレクト付き代入や NAME=v cmd は、代入として消費せずコマンド全体を走査する。
  lexed="$(ff_lex_tokens "$seg")" || return 1
  [ "$lexed" = "$seg$WS_RS" ] || return 1
  # Git や標準ユーティリティの起動環境が変わる代入以降は、動的な値の解決に hook の環境を使わない。
  case "$name" in
    BASH* | CDPATH | ENV | GIT_* | GLOBIGNORE | HOME | IFS | LANG* | LC_* | LD_* | DYLD_* | PATH | PERL* | POSIXLY_CORRECT | PWD | SHELLOPTS | XDG_CONFIG_HOME)
      WS_DYNAMIC_CONTEXT=unknown ;;
  esac
  if [ "$WS_DYNAMIC_CONTEXT" != prefix ]; then
    tracked="$(ws_variable_entry "$name")" || return 1
    case "$tracked" in
      +*=* | !*) VAR_TABLE="${VAR_TABLE}
!${name}"; return 1 ;;
    esac
  fi
  if ! value="$(ws_assignment_value "$value")"; then
    VAR_TABLE="${VAR_TABLE}
!${name}"
    return 1 # 解けない置換の本文も、従来どおり書き込み走査する
  fi
  [ "${value:0:1}" != 1 ] || prefix=+
  VAR_TABLE="${VAR_TABLE}
${prefix}${name}=${value:1}"
}

ws_assignment_value() {
  local value="$1" inner tmpl d home WS_EXPAND_DYNAMIC=0
  case "$(unquote1 "$value")" in
    '$(mktemp)' | '$(mktemp '*')')
      # 従来の mktemp の配置先判定。単一引用符の中では置換は実行されない。
      if ws_single_quoted_word "$value"; then
        value="$(unquote1 "$value")"
      else
        inner="$(unquote1 "$value")"
        inner="${inner#\$(mktemp}"
        inner="${inner%)}"
        case "$inner" in *' -p'* | *'--tmpdir'*) return 1 ;; esac
        tmpl=""
        for d in $inner; do
          case "$d" in -*) : ;; *) tmpl="$d" ;; esac
        done
        case "$tmpl" in
          */*)
            resolve_target "${tmpl%/*}" || return 1
            value="${RESOLVED}/ff-mktemp-placeholder"
            ;;
          *) value="${TMPDIR:-/tmp}/ff-mktemp-placeholder" ;;
        esac
      fi
      ;;
    *)
      ws_expand_shell_word "$value" 1 >/dev/null || return 1
      [ "$WS_EXPAND_DYNAMIC" -eq 0 ] || [ "$WS_DYNAMIC_CONTEXT" = prefix ] || return 1
      value="$WS_EXPAND_OUT"
      case "$1" in
        '~' | '~/'*) home="$(ws_expand_parameter HOME)" && [ -n "$home" ] || return 1; value="${home}${value#\~}" ;;
        '~'*) return 1 ;;
      esac
      ;;
  esac
  case "$value" in *[[:cntrl:]]*) return 1 ;; esac
  printf '%s%s' "$WS_EXPAND_DYNAMIC" "$value"
}

# ---- パス --------------------------------------------------------------------------
# 語全体が 1 つの単一引用符だけでできているか（`'a$b'`。`'a'"$b"'c'` のような混在は含めない）
ws_single_quoted_word() { # <token>
  local inner
  case "$1" in \'*\') : ;; *) return 1 ;; esac
  inner="${1#\'}"
  inner="${inner%\'}"
  case "$inner" in *\'*) return 1 ;; esac
  return 0
}

ws_double_quoted_word() { # 内部に引用符のない、二重引用符で囲んだ 1 語
  local inner
  case "$1" in \"*\") : ;; *) return 1 ;; esac
  inner="${1#\"}"
  inner="${inner%\"}"
  case "$inner" in *\"*) return 1 ;; esac
}

# 二重引用符の eval / trap 引数の 1 層を戻す（`\"` `\\` `\$` `` \` ``）。
ws_unescape_dq() {
  local s="$1" i=0 n c nx out=""
  n=${#s}
  while [ "$i" -lt "$n" ]; do
    c="${s:$i:1}"
    if [ "$c" = "\\" ]; then
      nx="${s:$((i + 1)):1}"
      case "$nx" in
        '\' | '"' | '$' | '`') out="${out}${nx}"; i=$((i + 2)); continue ;;
      esac
    fi
    out="${out}${c}"
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# 置換の式をシェルへ渡さない。語をデータとして読み、引数の形まで一致する読み取り専用の処理だけ呼ぶ。
ws_subst_arg() {
  local token="$1"
  case "$token" in
    \'*\') ws_single_quoted_word "$token" || return 1 ;;
    \"*\") ws_double_quoted_word "$token" || return 1 ;;
    *[!A-Za-z0-9_./%+-]* | '') return 1 ;;
  esac
  ws_expand_shell_word "$token"
}

ws_subst_stage() {
  local kind="$1" input="$2" segment="$3" lexed token value range helper helper_type
  local args=()
  lexed="$(ff_lex_tokens "$segment")" || return 1
  while IFS= read -r -d "$WS_RS" token; do
    args[${#args[@]}]="$token"
  done <<EOF
$lexed
EOF
  helper="${args[0]:-}"
  case "$helper" in
    git | basename | dirname | shasum | cut) helper_type=file ;;
    printf) helper_type=builtin ;;
    *) return 1 ;;
  esac
  [ "$(type -t "$helper")" = "$helper_type" ] || return 1
  case "$kind:$helper:${#args[@]}" in
    N:git:3)
      [ "${args[1]}" = rev-parse ] && [ "${args[2]}" = --show-toplevel ] || return 1
      command git rev-parse --show-toplevel
      ;;
    N:basename:2 | N:dirname:2)
      value="$(ws_subst_arg "${args[1]}")" || return 1
      case "$value" in -* | *[[:cntrl:]]*) return 1 ;; esac
      case "${args[0]}" in basename) command basename -- "$value" ;; dirname) command dirname -- "$value" ;; esac
      ;;
    N:printf:3)
      [ "$(unquote1 "${args[1]}")" = '%s' ] || return 1
      value="$(ws_subst_arg "${args[2]}")" || return 1
      builtin printf '%s' "$value"
      ;;
    P:shasum:3)
      [ "${args[1]}" = -a ] && [ "${args[2]}" = 256 ] || return 1
      builtin printf '%s' "$input" | command shasum -a 256
      ;;
    P:cut:2)
      case "${args[1]}" in -c*) range="${args[1]#-c}" ;; *) return 1 ;; esac
      case "$range" in '' | -* | *- | *[!0-9-]* | *-*-*) return 1 ;; esac
      builtin printf '%s' "$input" | command cut -c "$range"
      ;;
    *) return 1 ;;
  esac
}

ws_assignment_subst() {
  local body="$1" segments segment kind expect=N output=""
  # 括弧の入れ子、エスケープ、制御演算子、リダイレクトを含む式はこの小さな文法の対象外。
  case "$body" in '' | *[[:cntrl:]]* | *'`'* | *[\\\(\)\<\>\;\&\#]*) return 1 ;; esac
  segments="$(ff_lex_segments "$body")" || return 1
  [ -n "$segments" ] || return 1
  while IFS= read -r -d "$WS_RS" segment; do
    kind="${segment:0:1}"
    [ "$kind" = "$expect" ] || return 1
    # 各段の末尾 LF は次の段に渡し、置換全体の末尾 LF だけをシェルの置換で取り除く。
    output="$(ws_subst_stage "$kind" "$output" "${segment:1}" 2>/dev/null && printf '.')" || return 1
    output="${output%.}"
    expect=P
  done <<EOF
$segments
EOF
  [ "$expect" = P ] || return 1
  printf '%s' "$output"
}

# シェルの 1 語を展開する（引用符は結果に残さない）。`" $D "/out/*` のように引用が語の途中で
# 切れても、引用の外と二重引用符の中の `$VAR` だけを展開する。語全体が単一引用符のときは
# 呼び出し側が先に literal 扱いにすることもある。置換の解決は単純代入の二重引用符内だけで行う。
# WS_EXPAND_WHY に理由（コマンド置換 / 変数展開）を、WS_EXPAND_OUT に展開結果を残す。
# 呼び出しを $(…) に入れると理由は親へ届かない。理由を読む側はリダイレクトで呼ぶ。
ws_expand_shell_word() { # <token> [代入の読み取り専用置換を許す場合は 1] [構文検証のみは 1]
  local s="$1" i=0 n c nx out="" q="" name rest val body quoted consumed
  WS_EXPAND_WHY=""
  WS_EXPAND_OUT=""
  WS_EXPAND_DYNAMIC=0
  case "$s" in
    *\'* | *\"* | *'$'* | *'`'* | *\\*) : ;;
    *) WS_EXPAND_OUT="$s"; printf '%s' "$s"; return 0 ;;
  esac
  n=${#s}
  while [ "$i" -lt "$n" ]; do
    c="${s:$i:1}"
    if [ "$q" = "'" ]; then
      if [ "$c" = "'" ]; then q=""; else out="${out}${c}"; fi
      i=$((i + 1))
      continue
    fi
    if [ "$c" = "'" ] && [ "$q" != '"' ]; then
      q="'"
      i=$((i + 1))
      continue
    fi
    if [ "$c" = '"' ]; then
      if [ "$q" = '"' ]; then q=""; else q='"'; fi
      i=$((i + 1))
      continue
    fi
    if [ "$c" = "\\" ]; then
      nx="${s:$((i + 1)):1}"
      if [ "$q" = '"' ]; then
        case "$nx" in
          '$' | '`' | '"' | '\\') out="${out}${nx}"; i=$((i + 2)); continue ;;
        esac
        out="${out}${c}"
        i=$((i + 1))
        continue
      fi
      out="${out}${nx}"
      i=$((i + 2))
      continue
    fi
    if [ "$c" = '$' ] || [ "$c" = '`' ]; then
      nx="${s:$((i + 1)):1}"
      if [ "$c" = '`' ] || [ "$nx" = '(' ]; then
        WS_EXPAND_WHY="コマンド置換"
        [ "$c" = '$' ] && [ "$q" = '"' ] && [ "${2:-0}" -eq 1 ] &&
          [ "${WS_DYNAMIC_CONTEXT:-unknown}" = prefix ] && [ -n "$WRITE_BASE" ] || return 1
        rest="${s:$((i + 2))}"
        body="${rest%%)*}"
        [ "$body" != "$rest" ] || return 1
        val="$(builtin cd -- "$WRITE_BASE" 2>/dev/null && ws_assignment_subst "$body")" || return 1
        case "$val" in *[[:cntrl:]]* | *[\*\?\[]*) return 1 ;; esac
        WS_EXPAND_WHY=""
        WS_EXPAND_DYNAMIC=1
        out="${out}${val}"
        i=$((i + 3 + ${#body}))
        continue
      fi
      if [ "$nx" = '{' ]; then
        rest="${s:$((i + 2))}"
        name="${rest%%\}*}"
        if [ "$name" = "$rest" ]; then WS_EXPAND_WHY="変数展開"; return 1; fi
        consumed=$((3 + ${#name}))
      else
        name="$(printf '%s' "${s:$((i + 1))}" | LC_ALL=C sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\).*/\1/p')"
        consumed=$((1 + ${#name}))
      fi
      quoted=0
      [ "$q" != '"' ] || quoted=1
      ws_expand_parameter "$name" "$quoted" "${3:-0}" >/dev/null || { WS_EXPAND_WHY="変数展開"; return 1; }
      [ "$WS_PARAMETER_DYNAMIC" -eq 0 ] || WS_EXPAND_DYNAMIC=1
      out="${out}${WS_PARAMETER_OUT}"
      i=$((i + consumed))
      continue
    fi
    out="${out}${c}"
    i=$((i + 1))
  done
  if [ -n "$q" ]; then WS_EXPAND_WHY="変数展開"; return 1; fi
  WS_EXPAND_OUT="$out"
  printf '%s' "$out"
  return 0
}
# WS_LITERAL_PATHS=1 の間はパスを文字どおりに扱う（Edit / Write のファイルパスや、JavaScript /
# Python / awk の文字列リテラル。`$` も `~` もシェルの展開ではない）。単一引用符の語も同じ。
WS_LITERAL_PATHS=0
resolve_target() { # <path token> → RESOLVED（物理パス）。判定不能は 1 + RESOLVE_WHY
  local t d rest leaf pd ws_drive exp_rc home literal="${WS_LITERAL_PATHS:-0}"
  RESOLVED=""
  RESOLVE_WHY=""
  ws_single_quoted_word "$1" && literal=1
  if [ "$literal" -eq 1 ]; then
    t="$(unquote1 "$1")"
  else
    # コマンド置換にしない。理由（WS_EXPAND_WHY）はサブシェルから戻らない。
    ws_expand_shell_word "$1" >/dev/null
    exp_rc=$?
    if [ "$exp_rc" -ne 0 ]; then
      RESOLVE_WHY="${WS_EXPAND_WHY:-変数展開}"
      return 1
    fi
    t="$WS_EXPAND_OUT"
    if [ "$WS_EXPAND_DYNAMIC" -eq 1 ]; then
      ws_double_quoted_word "$1" || { RESOLVE_WHY="変数展開"; return 1; }
      case "$t" in *[\*\?\[]*) RESOLVE_WHY="変数展開"; return 1 ;; esac
    fi
  fi
  case "$t" in
    '') RESOLVE_WHY="空のパス"; return 1 ;;
  esac
  if [ "$literal" -ne 1 ] && [ "${WS_NO_TILDE:-0}" -ne 1 ]; then
    # チルダ展開は変数展開より先。引用符や変数の値から現れた ~ はリテラルの相対パス。
    case "$1" in
      '~' | '~/'*)
        home="$(ws_expand_parameter HOME)" && [ -n "$home" ] || { RESOLVE_WHY="HOME を解決できない"; return 1; }
        t="${home}${t#\~}"
        ;;
      '~'*) RESOLVE_WHY="~user 形式"; return 1 ;;
    esac
  fi
  # Windows のドライブ付き絶対パス（`C:\x` / `C:/x`。Git Bash / Cygwin のときだけ扱う。Issue `#2018`）。
  # Claude Code は Windows でツール入力をこの形で渡し、Git Bash の cd もそのまま受け付ける。区切りを
  # / へ寄せて絶対パスとして扱い、下の祖先探索はドライブの根（`C:/`）で止める。物理化は従来どおり
  # cd + pwd -P に任せる（`/c/x` へ自前で書き換えない — `/C/x` は pwd -P が `/C/x` のまま返し、
  # ROOT_PHYS の `/c/x` と食い違う）。
  # **引用符なしの `C:\x` は絶対パスにしない。** bash は引用符の外のバックスラッシュを落とし、
  # `C:x`（cwd からの相対）として実行する。ここで `C:/x` と読むと、ツリー内への書き込みが
  # ツリー外に見えて凍結をすり抜ける。bash と同じくバックスラッシュを落として相対として扱う
  ws_drive=0
  case "${OSTYPE:-}" in
    msys* | cygwin*)
      case "$t" in
        [A-Za-z]:\\* | [A-Za-z]:/*)
          case "$1" in
            \"*\" | \'*\') t="${t//\\//}" ;;
            *) t="${t//\\/}" ;;
          esac
          ;;
      esac
      case "$t" in
        [A-Za-z]:/* | [A-Za-z]:) ws_drive=1 ;;
      esac
      ;;
  esac
  # glob は最初のメタ文字の手前で切り、ディレクトリ部分だけを見る（`rm -rf x/*` は x）
  case "$t" in
    *[\*\?\[]*)
      t="${t%%[\*\?\[]*}"
      case "$t" in
        */*) t="${t%/*}" ;;
        *) t="." ;;
      esac
      ;;
  esac
  [ "$t" = "/" ] || t="${t%/}"
  case "$t" in
    /*) : ;;
    *)
      if [ "$ws_drive" -eq 1 ]; then
        # ドライブの根（`C:/` の末尾の / を上で落とした形）
        if [ "${#t}" -eq 2 ]; then t="${t}/"; fi
      else
        [ -n "$WRITE_BASE" ] || { RESOLVE_WHY="cd 先が不明な相対パス"; return 1; }
        t="${WRITE_BASE}/${t}"
      fi
      ;;
  esac
  # 存在する最深の祖先を物理化し、残り（未作成のパス・末端）はそのまま繋ぐ（末端の symlink は
  # 辿らない — ツリー内のエントリとして見る）
  d="$t"
  rest=""
  while [ ! -d "$d" ]; do
    leaf="${d##*/}"
    d="${d%/*}"
    [ -n "$d" ] || d=/
    rest="${leaf}/${rest}"
    # ドライブの根（`C:`）で止める。`C:` は Git Bash でディレクトリと判定されないため、
    # 止めないと `/` まで遡って `/C:/x` という存在しないパスを作る
    case "$d" in
      [A-Za-z]:) d="${d}/"; break ;;
    esac
    [ "$d" = "/" ] && break
  done
  pd="$(ws_phys_dir "$d")"
  [ -n "$pd" ] || { RESOLVE_WHY="親ディレクトリを解決できない"; return 1; }
  rest="${rest%/}"
  if [ -n "$rest" ]; then
    [ "$pd" = "/" ] && RESOLVED="/${rest}" || RESOLVED="${pd}/${rest}"
  else
    RESOLVED="$pd"
  fi
  return 0
}
# gitignore 済みか（0 = ignored = 止めない）。ここが走行中ガードの許可条件のうち
# 「指紋に映らない書き込み先」を判定する面で、**判定できない回はすべて deny 側**
# （「ignored ではない」）へ倒す:
#   - `git` を起動できない（PATH に無い / 差し替え口が壊れている）→ rc 127 等
#   - リポジトリ外・パス解決不能 → rc 128
#   - ignored でない → rc 1
# ignored なのは rc 0 の 1 経路だけで、それ以外を許可側へ畳まない（緩める方向の変更を
# 判定不能へ波及させない）。呼ぶのはツリー内と分かった後だけなので、`git` の起動は
# 「止める候補」に当たった回にしか払わない。
#
# **`--no-index` を足さないこと。** `check-ignore` は既定で index を見るので、ignore
# パターンに当たる **tracked なファイル**（`git add -f` された `build/keep.txt` 等）を
# 「ignored ではない」と答える（実測: rc 1）。これは指紋の側と一致している — tracked で
# ある以上その変更は `git status` にも `git diff HEAD` にも出るので、止めなければ結果は
# 破棄される。`--no-index` は純粋なパターン照合へ倒すので、この一致が壊れて fail-open に
# なる。suite の「tracked だが ignore パターンに当たるファイル」の針がここを固定する。
#
# rc 1（本当に ignored でない）と rc 127 / 128（判定そのものが不能）は**同じ「止める」だが
# 別の理由**なので、後者を WS_IGNORE_UNKNOWN / WS_IGNORE_RC で外へ出す。畳むと、git が
# 壊れた環境で ignored なパスへの書き込みが「作業ツリー内へ書き込みます」という**原因を
# 誤って名指しする** deny になり、利用者が ignored 免除の壊れた理由へ辿り着けない。
WS_IGNORE_UNKNOWN=0
WS_IGNORE_RC=""
WS_IGNORE_CACHE=""
ws_target_ignored() { # <phys> <そのツリーの物理パス> → 0 = ignored
  local rc tree="${2:-$WS_ROOT_PHYS}" git_bin="${FF_WRITE_SCAN_GIT:-git}" key="" rest="" line="" cacheable=1
  WS_IGNORE_UNKNOWN=0
  WS_IGNORE_RC=""
  [ -n "$tree" ] || return 1
  case "${git_bin}${tree}${1}" in
    *$'\n'* | *"$WS_RS"*) cacheable=0 ;;
  esac
  if [ "$cacheable" -eq 1 ]; then
    key="${git_bin}${WS_RS}${tree}${WS_RS}${1}${WS_RS}"
    case "$WS_IGNORE_CACHE" in
      *"${key}"*)
        rest="$WS_IGNORE_CACHE"
        while [ -n "$rest" ]; do
          case "$rest" in
            *$'\n'*) line="${rest%%$'\n'*}"; rest="${rest#*$'\n'}" ;;
            *) line="$rest"; rest="" ;;
          esac
          if [ "$line" = "${key}0" ]; then
            return 0
          elif [ "$line" = "${key}1" ]; then
            return 1
          fi
        done
        ;;
    esac
  fi
  "$git_bin" -C "$tree" check-ignore -q -- "$1" >/dev/null 2>&1
  rc=$?
  case "$rc" in
    0)
      if [ "$cacheable" -eq 1 ]; then
        WS_IGNORE_CACHE="${WS_IGNORE_CACHE:+${WS_IGNORE_CACHE}
}${key}0"
      fi
      return 0
      ;;
    1)
      if [ "$cacheable" -eq 1 ]; then
        WS_IGNORE_CACHE="${WS_IGNORE_CACHE:+${WS_IGNORE_CACHE}
}${key}1"
      fi
      return 1
      ;;
    *)
      WS_IGNORE_UNKNOWN=1
      WS_IGNORE_RC="$rc"
      return 1
      ;;
  esac
}

# 免除に当たるか（0 = 免除 = 止めない）。凍結対象のどのツリーの外でもない / そのツリーの
# レビュー出力先 / そのツリーで gitignore 済み、のいずれか。入れ子のツリー（本体の中に置いた
# worktree）は**最も深い**包含ツリーで判定する（外側のツリーから見ると入れ子は未追跡に見えるため）。
WS_HIT_TREE=""
ws_target_exempt() { # <phys>
  local t best="" _od
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    ws_path_within "$1" "$t" || continue
    [ "${#t}" -gt "${#best}" ] && best="$t"
  done <<EOF
${WS_TREES:-$WS_ROOT_PHYS}
EOF
  WS_HIT_TREE="$best"
  [ -n "$best" ] || return 0
  for _od in ${WS_OUTPUT_DIR:-.review-results}; do
    [ -n "$_od" ] && ws_path_within "$1" "${best}/${_od}" && return 0
  done
  ws_target_ignored "$1" "$best" && return 0
  return 1
}

# 末端が symlink のときの最終的な実体（stdout）。解決できなければ 1。
# `resolve_target` は末端の symlink を辿らない（ツリー内のエントリとして見る）ので、
# 免除の判定は**リンク名**に当たってしまう。`ignored/link.txt -> src/app.ts` の形で
# tracked を書き換えられる（実測 2026-09-18: ignored な symlink 経由の追記で
# `git diff HEAD` に tracked が現れた）。同じ穴はツリー外 symlink にも在る。
WS_LINK_MAX=8
ws_final_target() { # <phys>
  local p="$1" n=0 t d pd leaf
  while [ -L "$p" ]; do
    n=$((n + 1))
    [ "$n" -le "$WS_LINK_MAX" ] || return 1
    t="$(readlink "$p" 2>/dev/null)" || return 1
    [ -n "$t" ] || return 1
    case "$t" in
      /*) p="$t" ;;
      *)
        d="${p%/*}"
        [ "$d" != "$p" ] || d="."
        [ -n "$d" ] || d="/"
        p="${d}/${t}"
        ;;
    esac
  done
  leaf="${p##*/}"
  d="${p%/*}"
  [ "$d" != "$p" ] || d="."
  [ -n "$d" ] || d="/"
  pd="$(ws_phys_dir "$d")" || return 1
  [ -n "$pd" ] || return 1
  if [ "$pd" = "/" ]; then printf '/%s' "$leaf"; else printf '%s/%s' "$pd" "$leaf"; fi
}

target_in_tree() { # <phys> → 0 = 止める対象（ツリー内・出力先でない・ignored でない）
  local ws_final
  ws_target_exempt "$1" || return 0
  # 免除に当たっても、末端が symlink なら**リンク先**で判定し直す。リンク名の ignore /
  # ツリー外は「その名前で解決される実体」の話ではない。解決できない（壊れたリンク・
  # 深すぎる連鎖・readlink 不在）回は止める側。
  if [ -L "$1" ]; then
    ws_final="$(ws_final_target "$1")" || return 0
    ws_target_exempt "$ws_final" || return 0
  fi
  return 1
}
judge_target() { # <path token> <何の書き込みか> → 0 = hit
  case "$(unquote1 "$1")" in
    /dev/null | /dev/stdout | /dev/stderr | /dev/tty | /dev/fd/*) return 1 ;;
  esac
  if ! resolve_target "$1"; then
    undeterminable "${RESOLVE_WHY}: ${1}。${2}"
    return $?
  fi
  if target_in_tree "$RESOLVED"; then
    WRITE_HIT=1
    if [ "${WS_IGNORE_UNKNOWN:-0}" -eq 1 ]; then
      # 「ツリー内だから止めた」と「ignored かを判定できないから止めた」は別の原因。
      # 畳むと、git が壊れた環境で ignored なパスが誤った理由で名指しされる。
      WRITE_REASON="gitignore 済みかを判定できません（git check-ignore rc=${WS_IGNORE_RC:-?}: ${RESOLVED}。${2}）"
    else
      WRITE_REASON="作業ツリー内へ書き込みます: ${RESOLVED}（${2}）"
    fi
    return 0
  fi
  return 1
}
# 書き込み先を判定できない（0 = 止める / 1 = 止めない）。止めないのは次の 2 つだけ:
#   - 既存ファイルの本文を走査している間（WS_IN_FILE > 0）。スクリプト本文の書き込み先は実行時に
#     決まる変数・引数で組まれるのが普通で、静的に判定できないことは「書き込む」の兆候ではない
#     （OBS-183: 11 回の再発はすべて、書き込みの無い実行・ツリー外への書き込みを本文の判定不能で
#     止めた形）。本文のリテラルで判定できる書き込み（`echo x > README.md`）は従来どおり止める
#   - cwd のツリーが凍結の対象でない（別 worktree のレビューだけが走っている）とき
# コマンド行そのもの（その場で組み立てた `-c` / heredoc / パイプを含む）は従来どおり止める側。
undeterminable() { # <理由>
  if [ "${WS_IN_FILE:-0}" -gt 0 ] || [ "${WS_CWD_PROTECTED:-1}" -eq 0 ]; then
    [ -n "$WS_SOFT_NOTE" ] || WS_SOFT_NOTE="$1"
    return 1
  fi
  WRITE_HIT=1
  WRITE_REASON="書き込み先を判定できません（${1}）"
  return 0
}
# 走査そのものが成立しない（字句解析の失敗・検出器の失敗・ヘルパ不在）。針が当たらない入力を
# 「書き込み無し」の緑へ畳まないため、ファイル本文の中でも・別ツリーのレビュー中でも止める側。
ws_fail() { # <理由>
  WRITE_HIT=1
  WRITE_REASON="書き込み先を判定できません（${1}）"
  return 0
}

# ---- 引数 --------------------------------------------------------------------------
NONOPTS=()
collect_nonopts() { # <値を取るオプション（空白区切り）> <args...> → NONOPTS
  local valued="$1" dd=0 a
  shift
  NONOPTS=()
  while [ "$#" -gt 0 ]; do
    a="$1"
    shift
    if [ "$dd" -eq 1 ]; then NONOPTS[${#NONOPTS[@]}]="$a"; continue; fi
    case "$a" in
      '<' | '<<' | '<<-' | '<<<') [ "$#" -gt 0 ] && shift; continue ;; # 入力リダイレクトは対象ではない
      '<'*) continue ;;
      --) dd=1 ;;
      -?*)
        case " $valued " in
          *" $a "*) [ "$#" -gt 0 ] && shift ;;
        esac
        ;;
      *) NONOPTS[${#NONOPTS[@]}]="$a" ;;
    esac
  done
}
opt_value() { # <opt> <args...> → 直後の値（無ければ空）
  local opt="$1"
  shift
  while [ "$#" -gt 0 ]; do
    if [ "$1" = "$opt" ]; then printf '%s' "${2:-}"; return 0; fi
    case "$1" in "$opt"=*) printf '%s' "${1#*=}"; return 0 ;; esac
    shift
  done
  return 1
}
is_write_head() { # <basename>
  case "$1" in
    tee | sed | gsed | cp | install | ln | rsync | scp | mv | rm | rmdir | unlink | shred | mkdir | touch | truncate | mkfifo | chmod | chown | chgrp | patch | dd | mktemp | tar | unzip | zip | gzip | gunzip | bzip2 | bunzip2 | xz | unxz | zstd | curl | wget | find | xargs | eval | git | sort | sponge) return 0 ;;
  esac
  return 1
}
is_interp_head() { # <basename>
  case "$1" in
    python | python2 | python3 | node | perl | ruby | bash | sh | zsh | ksh | dash | awk | gawk | source | .) return 0 ;;
  esac
  return 1
}

# ---- 区間分割（引用符・置換を保つ）---------------------------------------------------
# 区切り子: `;`（`;;` 含む）/ `&&` / `||` / `|`（`>|` は除く）/ 単独の `&`（リダイレクト由来の
# `2>&1` `>&2` `&>` は除く）/ 改行。引用符の内側と `$(…)` / バッククォートの内側では割らない。
ws_split_segments() { ff_lex_segments "$@"; }

# `$(…)` とバッククォートの本文を 1 行 1 件で取り出す（入れ子は外側だけ）。
# 算術展開 `$(( … ))`（閉じ `))` まで括弧深さが 2 以上を保つ形）はコマンド置換として出さず、
# 内側に入れ子になった `$(…)` / バッククォートだけを再帰的に取り出す。
# `$( (cmd) > f )` や `$((cmd) > f)`（途中で深さが 1 へ落ちる形）はコマンド置換として取り出す。
ws_extract_substs() { # <区間>
  printf '%s\n' "$1" | LC_ALL=C "${FF_LEX_AWK:-awk}" '
    function arith_end(str, start,   j, len, ad, ch, nxt, qq, qsp, qat) {
      len = length(str); ad = 2; qq = ""; qsp = 0
      for (j = start; j <= len; j++) {
        ch = substr(str, j, 1); nxt = substr(str, j + 1, 1)
        if (qq != "") {
          if (qq == "\047") {
            if (ch == "\047") qq = ""
            continue
          }
          if (ch == "\\") { j++; continue }
          # 二重引用符の中の $(...) はコードへ戻す（ff_lex_tokens と同じスタック規則）。
          # 戻さないと "$(echo "))" ; cmd)" の内側引用符が外側の " を閉じて早期終端する。
          if (qq == "\"" && ch == "$" && nxt == "(") {
            qsp++; qat[qsp] = ad; qq = ""; ad++; j++; continue
          }
          if (ch == qq) qq = ""
          continue
        }
        if (ch == "\\") { j++; continue }
        if (ch == "\047" || ch == "\"" || ch == "`") { qq = ch; continue }
        if (ch == "(") ad++
        else if (ch == ")") {
          ad--
          if (qsp > 0 && ad == qat[qsp]) { qq = "\""; qsp--; continue }
          if (ad == 1) {
            if (qsp == 0 && nxt == ")") return j + 1
            return 0
          }
          if (ad <= 0) return 0
        }
      }
      return 0
    }
    function scan_str(str, strict,   i, n, c, nx, depth, body, q, iq, iqsp, iqat, ae) {
      n = length(str); depth = 0; body = ""; q = ""; iq = ""; iqsp = 0
      for (i = 1; i <= n; i++) {
        c = substr(str, i, 1); nx = substr(str, i + 1, 1)
        # 本文の中の引用符で囲まれた括弧は数えない（awk / sed のプログラムを引数に取る置換）
        if (depth > 0 && iq != "") {
          body = body c
          if (iq == "\047") {
            if (c == "\047") iq = ""
            continue
          }
          if (c == "\\") { body = body nx; i++; continue }
          if (iq == "\"" && c == "$" && nx == "(") {
            iqsp++; iqat[iqsp] = depth; iq = ""; depth++; body = body nx; i++; continue
          }
          if (c == iq) iq = ""
          continue
        }
        if (depth > 0 && (c == "\047" || c == "\"")) { iq = c; body = body c; continue }
        if (depth > 0 && c == "\\") { body = body c nx; i++; continue }
        if (depth == 0) {
          if (q == "\047") {
            if (c == "\047") q = ""
            continue
          }
          if (c == "\\") { i++; continue }
          if (q == "\"") {
            if (c == "\"") { q = ""; continue }
          } else {
            if (c == "\047" || c == "\"") { q = c; continue }
          }
          if (c == "$" && nx == "(") {
            if (substr(str, i + 2, 1) == "(") {
              ae = arith_end(str, i + 3)
              if (ae > 0) {
                scan_str(substr(str, i + 3, ae - i - 4), 1)
                i = ae
                continue
              }
            }
            depth = 1; body = ""; iq = ""; iqsp = 0; i++; continue
          }
          if (c == "`") {
            body = ""; i++
            while (i <= n && substr(str, i, 1) != "`") {
              if (substr(str, i, 1) == "\\" && i < n) { body = body substr(str, i, 2); i += 2; continue }
              body = body substr(str, i, 1); i++
            }
            if (strict && i > n) { print "(" body } else { print body }
            continue
          }
          continue
        }
        if (c == "(") depth++
        else if (c == ")") {
          depth--
          if (iqsp > 0 && depth == iqat[iqsp]) { iq = "\""; iqsp--; body = body c; continue }
          if (depth == 0) { print body; continue }
        }
        body = body c
      }
      # 算術展開の内側など既に開閉が一致している断片で未閉が残った場合は、
      # 黙って捨てず入れ子走査へ渡して fail-closed で止める
      if (strict && depth > 0) { print "(" body }
    }
    { scan_str($0, 0) }
  '
}

# ---- インタプリタ ---------------------------------------------------------------------
# プログラム本文の書き込みマーカー（言語別。ヒューリスティック）
ws_marker_re() { # <lang> → 正規表現を stdout
  case "$1" in
    python*)
      printf '%s' 'open\([^)]*["'"'"'][^"'"'"']*[wax+]["'"'"']|open\([^)]*mode *= *["'"'"'][^"'"'"']*[wax+]|write_text\(|write_bytes\(|os\.(remove|unlink|rename|renames|replace|makedirs|mkdir|rmdir|removedirs|truncate|chmod|chown|symlink|link)\(|shutil\.|\.(unlink|rename|touch|mkdir|rmdir|symlink_to|hardlink_to)\(|fileinput\.input\([^)]*inplace|subprocess\.|os\.system\(|os\.popen\(|os\.exec|\.to_(csv|json|excel|parquet)\(|savefig\(|pickle\.dump\(|Path\(["'"'"'][^"'"'"']*["'"'"']\)\.replace\(' ;;
    node)
      printf '%s' '(writeFile|appendFile|createWriteStream|copyFile|unlink|rm|rmdir|mkdir|rename|truncate|chmod|cp)(Sync)?\(|child_process|execSync\(|spawn(Sync)?\(|outputFile' ;;
    perl)
      printf '%s' 'open *\(? *[^,]+, *["'"'"']? *(>|>>|\+<)|unlink|rename|mkdir|rmdir|system *\(|`' ;;
    ruby)
      printf '%s' 'File\.(write|open\([^)]*["'"'"'][wa]|delete|unlink|rename|truncate)|FileUtils\.|IO\.write|Dir\.(mkdir|rmdir)|system *\(|`' ;;
    awk | gawk)
      printf '%s' '>>? *"|>>? *[A-Za-z_]|system\(' ;;
    *) return 1 ;;
  esac
}
# マーカー行を全部返す。rc 0 = あり / 1 = なし / 2 = 走査失敗
ws_marker_lines() { # <lang> <program>
  local re out rc cre
  re="$(ws_marker_re "$1")" || return 1
  # 行コメント（先頭が `#`。node は `//`）は実行されないデータなので、マーカーの走査から落とす
  # （Issue `#1760`。`# open("x", "w") は使わない` の注記で止めない）。行の途中のコメントは
  # 文字列と区別できないので残す（止める側）。
  case "$1" in
    node) cre='^[[:space:]]*//' ;;
    *) cre='^[[:space:]]*#' ;;
  esac
  out="$(printf '%s\n' "$2" | LC_ALL=C "${FF_WRITE_SCAN_GREP:-grep}" -v -E -- "$cre" 2>/dev/null)"
  rc=$?
  case "$rc" in
    0 | 1) : ;;
    *) return 2 ;;
  esac
  out="$(printf '%s\n' "$out" | LC_ALL=C "${FF_WRITE_SCAN_GREP:-grep}" -E -- "$re" 2>/dev/null)"
  rc=$?
  case "$rc" in
    0) printf '%s\n' "$out"; return 0 ;;
    1) return 1 ;;
    *) return 2 ;;
  esac
}
# 文字列の先頭にあるパスリテラル（"…" / '…'。先頭に引用符が無ければ空）
ws_leading_literal() { # <text>
  printf '%s\n' "$1" | LC_ALL=C sed -n 's/^[[:space:]]*["'"'"']\([^"'"'"']*\)["'"'"'].*$/\1/p' | head -n 1
}
# 非 Python 言語のメソッド形マーカー向けフォールバック（末尾側のパスリテラル抽出）
ws_trailing_literal() { # <text>
  printf '%s\n' "$1" | LC_ALL=C sed -n 's/^.*["'"'"']\([^"'"'"']*\)["'"'"'][^"'"'"']*$/\1/p' | head -n 1
}
# 末尾から <suffix> を除いた直前が ASCII 区切り文字・演算子のみ（非 ASCII を含む識別子の続きや、
# 空白を挟む属性アクセス `.` ではない）か。
ws_py_prefix_ok() { # <full> <suffix>
  local full="$1" suffix="$2" raw_pre="" trim_pre=""
  [ -n "$suffix" ] || return 1
  raw_pre="${full%"$suffix"}"
  [ "$raw_pre" != "$full" ] || return 1
  case "$raw_pre" in
    '' | *' ' | *'	' | *';' | *':' | *'=' | *'(' | *'[' | *'{' | *',' | *'+' | *'-' | *'*' | *'/' | *'%' | *'&' | *'|' | *'^' | *'~' | *'<' | *'>' | *'!') : ;;
    *) return 1 ;;
  esac
  trim_pre="$(ws_trim "$raw_pre")"
  case "$trim_pre" in
    *.) return 1 ;;
  esac
  return 0
}
# py_recv の末尾が Path("...") / pathlib.Path("...")（括弧前後・内側の空白可）なら引数のリテラルを返す。
ws_py_recv_path_literal() { # <py_recv>
  local recv="$1" call="" inner="" lit=""
  call="$(printf '%s\n' "$recv" | LC_ALL=C sed -n \
    -e 's/.*\(pathlib\.Path[[:space:]]*([[:space:]]*"[^"]*"[[:space:]]*)\)$/\1/p' \
    -e "s/.*\\(pathlib\\.Path[[:space:]]*([[:space:]]*'[^']*'[[:space:]]*)\\)\$/\\1/p" \
    | head -n 1)"
  if [ -z "$call" ]; then
    call="$(printf '%s\n' "$recv" | LC_ALL=C sed -n \
      -e 's/.*\(Path[[:space:]]*([[:space:]]*"[^"]*"[[:space:]]*)\)$/\1/p' \
      -e "s/.*\\(Path[[:space:]]*([[:space:]]*'[^']*'[[:space:]]*)\\)\$/\\1/p" \
      | head -n 1)"
  fi
  ws_py_prefix_ok "$recv" "$call" || return 1
  inner="${call#pathlib.}"
  inner="${inner#Path}"
  inner="$(ws_trim "$inner")"
  inner="${inner#(}"
  inner="${inner%)}"
  inner="$(ws_trim "$inner")"
  case "$inner" in
    \"*\") lit="${inner#\"}"; lit="${lit%\"}" ;;
    \'*\') lit="${inner#\'}"; lit="${lit%\'}" ;;
    *) return 1 ;;
  esac
  [ -n "$lit" ] || return 1
  printf '%s\n' "$lit"
}
# py_recv の末尾が Path(<ident>) / pathlib.Path(<ident>)（括弧前後・内側の空白可）なら識別子名を返す。
ws_py_recv_path_ident() { # <py_recv>
  local recv="$1" call="" ident=""
  call="$(printf '%s\n' "$recv" | LC_ALL=C sed -n \
    's/.*\(pathlib\.Path[[:space:]]*([[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*)\)$/\1/p' | head -n 1)"
  if [ -z "$call" ]; then
    call="$(printf '%s\n' "$recv" | LC_ALL=C sed -n \
      's/.*\(Path[[:space:]]*([[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*)\)$/\1/p' | head -n 1)"
  fi
  ws_py_prefix_ok "$recv" "$call" || return 1
  ident="${call#pathlib.}"
  ident="${ident#Path}"
  ident="$(ws_trim "$ident")"
  ident="${ident#(}"
  ident="${ident%)}"
  ident="$(ws_trim "$ident")"
  [ -n "$ident" ] || return 1
  printf '%s\n' "$ident"
}
# python の単純代入（`p = "literal"` / `p = Path("literal")` / `p = pathlib.Path("literal")`）だけを、行番号つきで覚える。
# 式・連結・`+=` / `/=` 等の複合代入・型注釈代入は値を覚えず、その名前の既知のパスを捨てる
# （古いツリー外パスを後の書き込みに使い続けない）。`==` は代入ではないので捨てない。
# 書き込み行より後の代入は、それ以前の書き込み先を書き換えない。
PY_ASSIGN=""
ws_py_simple_literal() { # <代入の右辺> → リテラル。単純代入でなければ 1
  local rest="$1" lit="" tail="" pre="" inner=""
  case "$rest" in
    pathlib.Path\(* | pathlib.Path[[:space:]]*\(*) rest="${rest#pathlib.}" ;;
  esac
  case "$rest" in
    \"*)
      lit="$(printf '%s\n' "$rest" | LC_ALL=C sed -n 's/^"\([^"]*\)".*/\1/p' | head -n 1)"
      [ -n "$lit" ] || return 1
      pre="\"${lit}\""
      tail="${rest#"$pre"}"
      [ "$tail" != "$rest" ] || return 1
      ;;
    \'*)
      lit="$(printf '%s\n' "$rest" | LC_ALL=C sed -n "s/^'\\([^']*\\)'.*/\\1/p" | head -n 1)"
      [ -n "$lit" ] || return 1
      pre="'${lit}'"
      tail="${rest#"$pre"}"
      [ "$tail" != "$rest" ] || return 1
      ;;
    Path\(* | Path[[:space:]]*\(*)
      inner="$(ws_trim "${rest#Path}")"
      case "$inner" in
        '('*) inner="$(ws_trim "${inner#'('}")" ;;
        *) return 1 ;;
      esac
      case "$inner" in
        \"*)
          lit="$(printf '%s\n' "$inner" | LC_ALL=C sed -n 's/^"\([^"]*\)"[[:space:]]*).*/\1/p' | head -n 1)"
          [ -n "$lit" ] || return 1
          pre="\"${lit}\""
          tail="${inner#"$pre"}"
          [ "$tail" != "$inner" ] || return 1
          tail="$(ws_trim "$tail")"
          case "$tail" in ')'*) tail="${tail#')'}" ;; *) return 1 ;; esac
          ;;
        \'*)
          lit="$(printf '%s\n' "$inner" | LC_ALL=C sed -n "s/^'\\([^']*\\)'[[:space:]]*).*/\\1/p" | head -n 1)"
          [ -n "$lit" ] || return 1
          pre="'${lit}'"
          tail="${inner#"$pre"}"
          [ "$tail" != "$inner" ] || return 1
          tail="$(ws_trim "$tail")"
          case "$tail" in ')'*) tail="${tail#')'}" ;; *) return 1 ;; esac
          ;;
        *) return 1 ;;
      esac
      ;;
    *) return 1 ;;
  esac
  tail="$(ws_trim "$tail")"
  case "$tail" in
    '' | '#'*) : ;;
    *) return 1 ;;
  esac
  case "$lit" in *$'\n'*) return 1 ;; esac
  printf '%s\n' "$lit"
}
ws_py_collect() { # <program>
  local line name rest lit lead lineno=0
  PY_ASSIGN=""
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    line="$(ws_trim "$line")"
    lead="$(printf '%s\n' "$line" | LC_ALL=C sed -n \
      -e 's/^for[[:space:]]\{1,\}\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]\{1,\}in[[:space:]].*/\1/p' \
      -e 's/^with[[:space:]].*[[:space:]]as[[:space:]]\{1,\}\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*:.*/\1/p' \
      | head -n 1)"
    if [ -n "$lead" ]; then
      PY_ASSIGN="${PY_ASSIGN}
${lineno} ${lead}="
      continue
    fi
    case "$line" in
      [A-Za-z_]*=*) : ;;
      *) continue ;;
    esac
    name="$(ws_trim "${line%%=*}")"
    rest="$(ws_trim "${line#*=}")"
    case "$rest" in
      =*) continue ;;
    esac
    case "$name" in
      *[!A-Za-z0-9_]*)
        lead="$(printf '%s\n' "$name" | LC_ALL=C sed -n \
          -e 's/^\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*[+*/%&|^@-]$/\1/p' \
          -e 's/^\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*\/\/$/\1/p' \
          -e 's/^\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*\*\*$/\1/p' \
          -e 's/^\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*<<$/\1/p' \
          -e 's/^\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*>>$/\1/p' \
          -e 's/^\([A-Za-z_][A-Za-z0-9_]*\)[[:space:]]*:[^=]*$/\1/p' \
          | head -n 1)"
        [ -n "$lead" ] || continue
        PY_ASSIGN="${PY_ASSIGN}
${lineno} ${lead}="
        continue
        ;;
    esac
    if lit="$(ws_py_simple_literal "$rest")"; then
      PY_ASSIGN="${PY_ASSIGN}
${lineno} ${name}=${lit}"
    else
      PY_ASSIGN="${PY_ASSIGN}
${lineno} ${name}="
    fi
  done <<WS_PY_COLLECT
$1
WS_PY_COLLECT
}
# <本文> <行の全文> <この行番号より後> → 次に一致した行番号。無ければ 1
ws_source_line_after() {
  local n=0 line after="${3:-0}"
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    [ "$n" -gt "$after" ] || continue
    [ "$line" = "$2" ] || continue
    printf '%s\n' "$n"
    return 0
  done <<WS_SRC_LINE
$1
WS_SRC_LINE
  return 1
}
ws_py_lookup() { # <name> <行番号> → その行より前の最後の代入（同一行に再代入・再束縛があれば空）
  local name="$1" upto="${2:-0}" row ln rest val=""
  [ -n "$name" ] || return 0
  case "$name" in *[!A-Za-z0-9_]*) return 0 ;; esac
  case "$upto" in '' | *[!0-9]*) return 0 ;; esac
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    ln="${row%% *}"
    case "$ln" in *[!0-9]*) continue ;; esac
    [ "$ln" -le "$upto" ] || continue
    rest="${row#* }"
    case "$rest" in
      "${name}="*)
        if [ "$ln" -eq "$upto" ]; then
          val=""
        else
          val="${rest#"${name}="}"
        fi
        ;;
    esac
  done <<WS_PY_LOOKUP
$PY_ASSIGN
WS_PY_LOOKUP
  [ -n "$val" ] && printf '%s\n' "$val"
}
# 同一行の前半に <name> への再代入（`x = 1; p = ...; p.write_text(...)` 等）があるか（0 = あり）。
# 単純な引用文字列の中身（`label = "draft: p=old";`）は除いてから判定し、エスケープを含む複雑な引用は安全側（残す）に倒す。
ws_py_same_line_rebound() { # <before> <name>
  local stripped=""
  case "$1" in *';'* | *':'*) : ;; *) return 1 ;; esac
  stripped="$(printf '%s\n' "$1" | LC_ALL=C sed -e 's/"[^"\\]*"//g' -e "s/'[^'\\\\]*'//g")"
  printf '%s\n' "$stripped" | LC_ALL=C "${FF_WRITE_SCAN_GREP:-grep}" -Eq \
    "(^|[[:space:];:])${2}[[:space:]]*([+*/%&|^@-]|//|\*\*|<<|>>|:[^=]*)?=([^=]|$)" 2>/dev/null
}
# 本文を判定する。<hb> <lang> <program> <src> <depth>
ws_judge_program() {
  local hb="$1" lang="$2" prog="$3" src="$4" depth="$5" line lit marker rc
  if [ "$lang" = "sh" ]; then
    if [ "$depth" -ge 2 ]; then
      undeterminable "入れ子のシェル実行が深すぎる（${hb}）"
      return $?
    fi
    ws_scan_nested "$prog" $((depth + 1))
    return $?
  fi
  local lines re rest before after py_arg py_ident py_recv="" py_from=0 py_at="" py_dest=""
  case "$lang" in
    python*) ws_py_collect "$prog" ;;
    *) PY_ASSIGN="" ;;
  esac
  lines="$(ws_marker_lines "$lang" "$prog")"
  rc=$?
  case "$rc" in
    1) return 1 ;;
    2) ws_fail "書き込みマーカーの走査（grep）に失敗"; return 0 ;;
  esac
  re="$(ws_marker_re "$lang")"
  # マーカー行ごと・マーカーごとに書き込み先を判定する（最初の 1 つで許可しない）。
  # 関数形（`open(` / `os.remove(` / `writeFileSync(`）は `(` の直後のリテラル、メソッド形
  # （`Path("a").write_text(`）は手前のリテラルを対象にする。対象がリテラルでなければ判定不能
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    py_at=""
    case "$lang" in
      python*)
        py_at="$(ws_source_line_after "$prog" "$line" "$py_from")" || py_at=""
        [ -n "$py_at" ] && py_from="$py_at"
        ;;
    esac
    rest="$line"
    while :; do
      marker="$(printf '%s' "$rest" | LC_ALL=C "${FF_WRITE_SCAN_GREP:-grep}" -Eo -- "$re" 2>/dev/null | head -n 1)"
      if [ -z "$marker" ]; then
        # マーカー行として選ばれた行（最初の抽出）から何も取れないのは検出器の異常
        [ "$rest" = "$line" ] && { ws_fail "書き込みマーカーの抽出（grep -o）に失敗"; return 0; }
        break
      fi
      before="${rest%%"$marker"*}"
      after="${rest#*"$marker"}"
      case "$marker" in
        Path*\.replace\()
          lit="$(printf '%s\n' "$marker" | LC_ALL=C sed -n 's/^Path(["'"'"']\([^"'"'"']*\)["'"'"'])\.replace($/\1/p' | head -n 1)"
          py_dest="$(ws_leading_literal "$after")"
          if [ -z "$lit" ] || [ -z "$py_dest" ]; then
            undeterminable "Path.replace の対象がリテラルではない（${marker}。${src}）" && return 0
            rest="$after"
            continue
          fi
          WS_LITERAL_PATHS="${WS_PROG_LITERAL:-0}"
          judge_target "$lit" "${hb} プログラムの ${marker}（${src}）"
          rc=$?
          WS_LITERAL_PATHS=0
          [ "$rc" -eq 0 ] && return 0
          WS_LITERAL_PATHS="${WS_PROG_LITERAL:-0}"
          judge_target "$py_dest" "${hb} プログラムの ${marker} の移動先（${src}）"
          rc=$?
          WS_LITERAL_PATHS=0
          [ "$rc" -eq 0 ] && return 0
          rest="$after"
          continue
          ;;
        subprocess.* | os.system\(* | os.popen\(* | os.exec* | child_process* | execSync\(* | spawn* | system* | \`* | shutil.* | FileUtils.* | fileinput.*)
          undeterminable "任意コマンド起動・対象を特定できないユーティリティを使う ${hb} プログラム（${marker}。${src}）" && return 0
          rest="$after"
          continue
          ;;
        .* | write_text\(* | write_bytes\(*)
          case "$lang" in
            python*)
              py_recv="$(ws_trim "$before")"
              case "$marker" in
                write_text\(* | write_bytes\(*)
                  case "$py_recv" in
                    *.) py_recv="$(ws_trim "${py_recv%.}")" ;;
                    *) py_recv="" ;;
                  esac
                  ;;
              esac
              lit=""
              if [ -n "$py_recv" ]; then
                lit="$(ws_py_recv_path_literal "$py_recv" 2>/dev/null)" || lit=""
              fi
              ;;
            *) lit="$(ws_trailing_literal "$before")" ;;
          esac
          ;;
        open\(*) lit="$(ws_leading_literal "${marker#open(}")" ;;
        \>*\") lit="${after%%\"*}" ;;   # awk `print > "file"`
        \>*) lit="" ;;                    # awk `print > var`
        *\() lit="$(ws_leading_literal "$after")" ;;
        *) lit="" ;;
      esac
      if [ -z "$lit" ]; then
        case "$lang" in
          python*)
            case "$marker" in
              open\(*)
                py_arg="$(ws_trim "${marker#open(}")"
                py_arg="$(ws_trim "${py_arg%%,*}")"
                case "$py_arg" in
                  '' | *[!A-Za-z0-9_]*) ;;
                  [A-Za-z_]*)
                    if ! ws_py_same_line_rebound "$before" "$py_arg"; then
                      lit="$(ws_py_lookup "$py_arg" "$py_at")"
                    fi
                    ;;
                esac
                ;;
              .* | write_text\(* | write_bytes\(*)
                py_ident=""
                if [ -n "$py_recv" ]; then
                  case "$py_recv" in
                    *Path*\(*\))
                      py_ident="$(ws_py_recv_path_ident "$py_recv" 2>/dev/null)" || py_ident=""
                      ;;
                  esac
                  if [ -z "$py_ident" ]; then
                    py_ident="$(printf '%s\n' "$py_recv" | LC_ALL=C sed -n 's/.*[^A-Za-z0-9_]\([A-Za-z_][A-Za-z0-9_]*\)$/\1/p' | head -n 1)"
                    [ -n "$py_ident" ] || py_ident="$(printf '%s\n' "$py_recv" | LC_ALL=C sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)$/\1/p' | head -n 1)"
                    ws_py_prefix_ok "$py_recv" "$py_ident" || py_ident=""
                  fi
                fi
                case "$py_ident" in
                  '' | *[!A-Za-z0-9_]*) ;;
                  [A-Za-z_]*)
                    if ! ws_py_same_line_rebound "$before" "$py_ident"; then
                      lit="$(ws_py_lookup "$py_ident" "$py_at")"
                    fi
                    ;;
                esac
                ;;
            esac
            ;;
        esac
      fi
      if [ -z "$lit" ]; then
        undeterminable "${hb} プログラムの書き込み先がリテラルではない（${marker}。${src}）" && return 0
        rest="$after"
        continue
      fi
      # 本文がシェルの展開を受けずにインタプリタへ届く場合（ファイル・単一引用符の -c / -e・区切りを
      # 引用した heredoc）は、言語の文字列リテラルの `$` を文字どおりのファイル名として判定する。
      # 二重引用符の -c "…" や引用しない heredoc はシェルが先に `$VAR` を展開するので、従来どおり展開する
      WS_LITERAL_PATHS="${WS_PROG_LITERAL:-0}"
      judge_target "$lit" "${hb} プログラムの ${marker}（${src}）"
      rc=$?
      WS_LITERAL_PATHS=0
      [ "$rc" -eq 0 ] && return 0
      rest="$after"
    done
  done <<EOF
$lines
EOF
  return 1
}
# ツールキット自身の multi-agent.sh --extract-subagent-response 起動の高速・厳格判定（Issue `#2948`）。
# multi-agent.sh 本文（約 73KB）を毎回シェル字句解析すると 1 本約 10 秒かかり、複数本の抽出や
# ロック削除と連結した呼び出しが PreToolUse timeout（30 秒 / onFailure: block）で signal: killed になる。
# 物理実体がこのプラグイン自身の multi-agent.sh（非 symlink）と一致し、引数に --extract-subagent-response が
# 含まれる場合は通常走査（WS_IN_FILE=1 で動的書き込み先を不問とする経路）へ落とさず、全引数の語分割リスクと
# すべての --output-file を judge_target で直接判定する。--extract-subagent-response を含まない通常実行だけ 2 を返す。
ws_is_toolkit_multi_agent() { # <resolved_script_path>
  [ -n "$1" ] || return 1
  [ -f "$WS_TOOLKIT_MULTI_AGENT" ] && [ ! -L "$WS_TOOLKIT_MULTI_AGENT" ] || return 1
  [ -f "$1" ] && [ ! -L "$1" ] || return 1
  [ "$1" -ef "$WS_TOOLKIT_MULTI_AGENT" ]
}
ws_is_toolkit_multi_review() { # <resolved_script_path>
  [ -n "$1" ] || return 1
  [ -f "$WS_TOOLKIT_MULTI_REVIEW" ] && [ ! -L "$WS_TOOLKIT_MULTI_REVIEW" ] || return 1
  [ -f "$1" ] && [ ! -L "$1" ] || return 1
  [ "$1" -ef "$WS_TOOLKIT_MULTI_REVIEW" ]
}
ws_is_toolkit_review_script() { # <resolved_script_path>
  ws_is_toolkit_multi_agent "$1" || ws_is_toolkit_multi_review "$1"
}
ws_has_unquoted_word_split() { # <raw_token> → 0=引用符外に展開/語分割メタ文字あり, 1=なし
  local s="$1" i=0 len ch q="" esc=0
  len="${#s}"
  while [ "$i" -lt "$len" ]; do
    ch="${s:$i:1}"
    i=$((i + 1))
    if [ "$esc" -eq 1 ]; then
      esc=0
      continue
    fi
    if [ "$q" = "'" ]; then
      [ "$ch" = "'" ] && q=""
      continue
    fi
    if [ "$q" = '"' ]; then
      if [ "$ch" = '\' ]; then esc=1
      elif [ "$ch" = '"' ]; then q=""
      fi
      continue
    fi
    case "$ch" in
      '\') esc=1 ;;
      "'" | '"') q="$ch" ;;
      '$' | '`' | '*' | '?' | '[') return 0 ;;
    esac
  done
  return 1
}
ws_judge_toolkit_extract_output() { # <raw_out_arg> <no_tilde:0|1> [label] → 0=hit(deny), 1=safe
  local prev_nt="${WS_NO_TILDE:-0}" rc=0 label="${3:-multi-agent.sh --extract-subagent-response の --output-file}"
  WS_NO_TILDE="$2"
  judge_target "$1" "$label"
  rc=$?
  WS_NO_TILDE="$prev_nt"
  return "$rc"
}
ws_judge_toolkit_extract() { # <script_args...> → 0=hit(deny), 1=safe(allow), 2=not-extract-invocation
  local has_extract=0 tok u next_val seen_src=0 seen_out=0 out_arg no_tilde=0
  for tok in "$@"; do
    u="$(unquote1 "$tok")"
    case "$u" in
      --extract-subagent-response | --extract-subagent-response=*) has_extract=1; break ;;
    esac
  done
  [ "$has_extract" -eq 1 ] || return 2
  # extract モードでは引数に非クォートの展開・語分割メタ文字が 1 つでもあれば、
  # 実行時に追加の --output-file へ割れ得るため判定不能（deny 側）へ倒す。
  for tok in "$@"; do
    if ws_has_unquoted_word_split "$tok"; then
      undeterminable "multi-agent.sh --extract-subagent-response の引数に非クォートの展開があり書き込み先を判定できない（${tok}）"
      return $?
    fi
  done
  while [ "$#" -gt 0 ]; do
    tok="$1"
    shift
    u="$(unquote1 "$tok")"
    case "$u" in
      --extract-subagent-response)
        if [ "$#" -lt 1 ]; then
          undeterminable "multi-agent.sh --extract-subagent-response の引数が不足している"
          return $?
        fi
        next_val="$(unquote1 "$1")"
        # 取り出し元は直後の 1 つ: `--agent-id <id>` / `--agent-id=<id>`（Claude Code。Issue `#3293`）か
        # transcript のパス。ID は読み取り元の指定で書き込み先ではないので、値の存在だけを確かめる。
        case "$next_val" in
          --agent-id)
            if [ "$#" -lt 2 ]; then
              undeterminable "multi-agent.sh --agent-id の引数が不足している"
              return $?
            fi
            case "$(unquote1 "$2")" in '' | -*)
              undeterminable "multi-agent.sh --agent-id の値が不正（${2}）"
              return $? ;;
            esac
            shift 2
            ;;
          --agent-id=?*)
            shift
            ;;
          '' | -*)
            undeterminable "multi-agent.sh --extract-subagent-response の値が不正（${1}）"
            return $? ;;
          *)
            shift
            ;;
        esac
        seen_src=$((seen_src + 1))
        ;;
      --extract-subagent-response=?*)
        seen_src=$((seen_src + 1))
        ;;
      --output-file)
        if [ "$#" -lt 1 ]; then
          undeterminable "multi-agent.sh --output-file の引数が不足している"
          return $?
        fi
        next_val="$(unquote1 "$1")"
        case "$next_val" in '' | -*)
          undeterminable "multi-agent.sh --output-file の値が不正（${1}）"
          return $? ;;
        esac
        out_arg="$1"
        no_tilde=0
        case "$out_arg" in
          \"* | \'* | \\*) no_tilde=1 ;;
        esac
        ws_judge_toolkit_extract_output "$out_arg" "$no_tilde" && return 0
        seen_out=$((seen_out + 1))
        shift
        ;;
      --output-file=?*)
        case "$tok" in
          \"--output-file=*\")
            out_arg="\"${tok#\"--output-file=}"
            ;;
          \'--output-file=*\')
            out_arg="'${tok#\'--output-file=}"
            ;;
          --output-file=*)
            out_arg="${tok#--output-file=}"
            ;;
          *)
            out_arg="${u#--output-file=}"
            ;;
        esac
        # Bash は通常引数の `=` 右辺をチルダ展開しないため常にリテラル扱い。
        ws_judge_toolkit_extract_output "$out_arg" 1 && return 0
        seen_out=$((seen_out + 1))
        ;;
      --task | --wrapper-route | --invocation-display | --route)
        if [ "$#" -lt 1 ]; then
          undeterminable "multi-agent.sh ${u} の引数が不足している"
          return $?
        fi
        shift
        ;;
      --task=* | --wrapper-route=* | --invocation-display=* | --route=*)
        :
        ;;
      *)
        undeterminable "multi-agent.sh --extract-subagent-response に未対応の引数がある（${tok}）"
        return $?
        ;;
    esac
  done
  if [ "$seen_src" -ne 1 ] || [ "$seen_out" -ne 1 ]; then
    undeterminable "multi-agent.sh --extract-subagent-response の必須引数が不足または重複している（src=${seen_src}, out=${seen_out}）"
    return $?
  fi
  [ "${WS_ALLOW_TKSAFE:-0}" -eq 1 ] && WS_TOOLKIT_SAFE_SEGMENT=1
  return 1
}

# ツールキット自身の multi-agent.sh（review タスク）/ multi-review.sh の起動・--resume 再実行を
# 本文全文の字句解析へ落とさずに高速・厳格判定する（抽出と再実行の複合呼び出しの timeout / deny 回帰防止）。
# --output-dir と --config / MULTI_AGENT_CONFIG は早期 return 2 より前に全引数で必ず検査する。
ws_judge_toolkit_review_rerun() { # <script_args...> → 0=hit(deny), 1=safe(allow), 2=not-handled
  local tok u next_val out_arg no_tilde=0 pos_count=0 seen_output_dir=0 seen_config=0
  local _ws_pre_expect=""
  for tok in "$@"; do
    u="$(unquote1 "$tok")"
    case "$u" in
      --extract-subagent-response | --extract-subagent-response=*) return 2 ;;
    esac
  done
  for tok in "$@"; do
    if ws_has_unquoted_word_split "$tok"; then
      undeterminable "multi-agent.sh / multi-review.sh の引数に非クォートの展開があり出力先を判定できない（${tok}）"
      return $?
    fi
  done
  # 未知フラグ・他タスクで return 2 へ抜ける前に、全引数の --output-dir と --config を必ず検査する。
  # （先に抜けると ws_judge_file_program の WS_IN_FILE=1 側へ落ち、作業ツリー内 --output-dir を逃す）
  for tok in "$@"; do
    u="$(ws_expand_shell_word "$tok" 1 0 2>/dev/null)" || u="$(unquote1 "$tok")"
    if [ "$_ws_pre_expect" = "output-dir" ]; then
      _ws_pre_expect=""
      case "$u" in '' | -*)
        undeterminable "multi-agent.sh --output-dir の値が不正（${tok}）"
        return $? ;;
      esac
      out_arg="$tok"
      no_tilde=0
      case "$out_arg" in
        \"* | \'* | \\*) no_tilde=1 ;;
      esac
      ws_judge_toolkit_extract_output "$out_arg" "$no_tilde" "multi-agent.sh / multi-review.sh の --output-dir" && return 0
      seen_output_dir=$((seen_output_dir + 1))
      continue
    elif [ "$_ws_pre_expect" = "skip" ]; then
      _ws_pre_expect=""
      continue
    fi
    case "$u" in
      --output-dir)
        _ws_pre_expect="output-dir"
        ;;
      --output-dir=?*)
        case "$tok" in
          \"--output-dir=*\") out_arg="\"${tok#\"--output-dir=}" ;;
          \'--output-dir=*\') out_arg="'${tok#\'--output-dir=}" ;;
          --output-dir=*) out_arg="${tok#--output-dir=}" ;;
          *) out_arg="${u#--output-dir=}" ;;
        esac
        ws_judge_toolkit_extract_output "$out_arg" 1 "multi-agent.sh / multi-review.sh の --output-dir" && return 0
        seen_output_dir=$((seen_output_dir + 1))
        ;;
      --config)
        seen_config=1
        _ws_pre_expect="skip"
        ;;
      --config=*)
        seen_config=1
        ;;
      --task | --mode | --strategy | --cli | --exclude-cli | --perspective | --exclude-perspective | \
      --require-prior-review | --continue-review | --base | --timeout | --github-input | \
      --wrapper-route | --invocation-display | --route | --description | --review-ac-issue | --review-ac-repo)
        _ws_pre_expect="skip"
        ;;
    esac
  done
  if [ "$_ws_pre_expect" = "output-dir" ]; then
    undeterminable "multi-agent.sh --output-dir の引数が不足している"
    return $?
  fi
  if [ "$seen_output_dir" -eq 0 ]; then
    if [ "$seen_config" -eq 1 ] || [ "${WS_SEG_HAS_MA_CONFIG:-0}" -eq 1 ] || [ -n "${MULTI_AGENT_CONFIG:-}" ]; then
      undeterminable "multi-agent.sh / multi-review.sh に --config または MULTI_AGENT_CONFIG が指定され --output-dir が明示されていないため出力先を判定できない"
      return $?
    fi
    case "
${VAR_TABLE:-}" in
      *"
MULTI_AGENT_CONFIG="*)
        undeterminable "multi-agent.sh / multi-review.sh の前に MULTI_AGENT_CONFIG が代入され --output-dir が明示されていないため出力先を判定できない"
        return $?
        ;;
    esac
  fi
  while [ "$#" -gt 0 ]; do
    tok="$1"
    shift
    u="$(unquote1 "$tok")"
    case "$u" in
      --task)
        [ "$#" -ge 1 ] || return 2
        next_val="$(unquote1 "$1")"
        [ "$next_val" = "review" ] || return 2
        shift
        ;;
      --task=review) : ;;
      --task=*) return 2 ;;
      --output-dir)
        [ "$#" -ge 1 ] || return 2
        shift
        ;;
      --output-dir=?*) : ;;
      --config | --mode | --strategy | --cli | --exclude-cli | --perspective | --exclude-perspective | \
      --require-prior-review | --continue-review | --base | --timeout | --github-input | \
      --wrapper-route | --invocation-display | --route | --description | --review-ac-issue | --review-ac-repo)
        [ "$#" -ge 1 ] || return 2
        shift
        ;;
      --config=* | --mode=* | --strategy=* | --cli=* | --exclude-cli=* | --perspective=* | --exclude-perspective=* | \
      --require-prior-review=* | --continue-review=* | --base=* | --timeout=* | --github-input=* | \
      --wrapper-route=* | --invocation-display=* | --route=* | --delegate-to-host=* | --archive-only=* | \
      --description=* | --review-ac-issue=* | --review-ac-repo=*)
        :
        ;;
      --parallel | --sequential | --evidence | --staged | --resume | --retry-exhausted | --fresh | \
      --delegate-to-host | --allow-html-entities | --dry-run | --print-reviewers | --list-perspectives | \
      --archive-only | --review-ac-auto | --review-ac-no-auto | --help | -h)
        :
        ;;
      [1-9]*)
        case "$u" in
          *[!0-9]*) return 2 ;;
        esac
        pos_count=$((pos_count + 1))
        [ "$pos_count" -le 1 ] || return 2
        ;;
      *)
        return 2
        ;;
    esac
  done
  [ "${WS_ALLOW_TKSAFE:-0}" -eq 1 ] && WS_TOOLKIT_SAFE_SEGMENT=1
  return 1
}

# インタプリタ区間: 本文を取り、判定する。<basename> <生の区間> <深さ> <args...>
judge_interpreter() {
  local hb="$1" raw="$2" depth="$3" a prog="" src="" valued script lang has_heredoc=0 stdin_file="" skip=0 nonopt=0 srcpath="" prog_literal=0 heredoc_unquoted=0 judged
  shift 3
  lang="$hb"
  case "$hb" in
    bash | sh | zsh | ksh | dash | source | .) lang="sh" ;;
  esac
  # 入力リダイレクトを引数から取り除く: `<<WORD`（heredoc = stdin プログラム）/ `<<<`（here-string
  # = インライン本文）/ `< file`（= script ファイル）。opener の語を script と誤認しない。
  set -- "$@" --ff-end--
  while [ "$1" != "--ff-end--" ]; do
    a="$1"
    shift
    if [ "$skip" -eq 1 ]; then skip=0; continue; fi
    case "$a" in
      '<<<') [ "$1" != "--ff-end--" ] && { prog="$(unquote1 "$1")"; src="here-string"; skip=1; ws_single_quoted_word "$1" && prog_literal=1; } ;;
      '<<<'*) prog="$(unquote1 "${a#<<<}")"; src="here-string"; ws_single_quoted_word "${a#<<<}" && prog_literal=1 ;;
      '<<' | '<<-') has_heredoc=1; skip=1; ws_quoted_delim "$1" || heredoc_unquoted=1 ;;
      '<<'*) has_heredoc=1; ws_quoted_delim "${a#<<}" || heredoc_unquoted=1 ;;
      '<') [ "$1" != "--ff-end--" ] && { stdin_file="$1"; skip=1; } ;;
      '<'*) stdin_file="${a#<}" ;;
      *) set -- "$@" "$a" ;;
    esac
  done
  shift
  # 1) インライン本文（-c / -e / -p / --eval / --print）は生の区間から引用符ごと取る
  if [ -z "$src" ]; then
    for a in "$@"; do
      case "$lang:$a" in
        sh:-c | python*:-c | node:-e | node:--eval | node:-p | node:--print | perl:-e | perl:-E | ruby:-e | awk:-e | gawk:-e | \
        sh:-[a-zA-Z]*c | python*:-[a-zA-Z]*c | perl:-[a-zA-Z]*[eE] | ruby:-[a-zA-Z]*e)
          prog="${raw#*"$a"}"
          prog="$(ws_trim "$prog")"
          case "$prog" in
            \"*) prog="${prog#\"}"; prog="${prog%\"*}" ;;
            \'*) prog="${prog#\'}"; prog="${prog%\'*}"; prog_literal=1 ;;
            *) prog="${prog%% *}" ;;
          esac
          src="inline"
          break
          ;;
      esac
    done
  fi
  # awk はプログラムが第 1 非オプション引数（引用符ごと生の区間から取る）
  if [ -z "$src" ] && { [ "$hb" = "awk" ] || [ "$hb" = "gawk" ]; }; then
    for a in "$@"; do
      case "$a" in
        -i | --in-place | -i*) undeterminable "awk の in-place 編集（${a}）"; return $? ;;
      esac
    done
    prog="${raw#*"$hb"}"
    prog="$(ws_trim "$prog")"
    while :; do
      case "$prog" in
        -v\ * | -F\ * | -f\ *) prog="${prog#* }"; prog="${prog#* }"; prog="$(ws_trim "$prog")" ;;
        -[!\ ]*\ *) prog="${prog#* }"; prog="$(ws_trim "$prog")" ;;
        *) break ;;
      esac
    done
    case "$prog" in
      \"*) prog="${prog#\"}"; prog="${prog%%\"*}" ;;
      \'*) prog="${prog#\'}"; prog="${prog%%\'*}"; prog_literal=1 ;;
      *) prog="${prog%% *}" ;;
    esac
    [ -n "$prog" ] || return 1
    src="inline"
  fi
  if [ -z "$src" ] && [ -n "$stdin_file" ]; then
    if resolve_target "$stdin_file" && [ -f "$RESOLVED" ] && [ -r "$RESOLVED" ]; then
      prog="$(LC_ALL=C head -c 262144 "$RESOLVED" 2>/dev/null)"
      src="file"
      srcpath="$RESOLVED"
    else
      undeterminable "stdin のファイルを読めない（${hb} < ${stdin_file}）"
      return $?
    fi
  fi
  if [ -z "$src" ]; then
    case "$lang" in
      python*) valued="-m -W -X -Q --check-hash-based-pycs" ;;
      node) valued="-r --require --input-type --loader --import" ;;
      perl) valued="-e -E -M -I -m" ;;
      ruby) valued="-e -r -I -E -C -x" ;;
      sh) valued="-o -O" ;;
    esac
    # スクリプトより後ろの語はスクリプト自身の引数（`bash w.sh -n` の -n は bash のオプションではない）
    for a in "$@"; do
      case "$a" in -*) : ;; *) break ;; esac
      case "$lang:$a" in
        python*:-m) undeterminable "モジュール実行（${hb} -m）は本文を取れない"; return $? ;;
        *:--version | *:-V | *:--help | *:-h | *:-version) return 1 ;;
        # `bash -n <file>` / `node --check <file>` は構文検査だけで何も実行しない（本文を読まない）
        sh:-n | node:--check | node:-c) return 1 ;;
      esac
    done
    collect_nonopts "$valued" "$@"
    nonopt="${#NONOPTS[@]}"
    if [ "$nonopt" -eq 0 ] || [ "${NONOPTS[0]}" = "-" ]; then
      if [ "$has_heredoc" -eq 1 ]; then
        [ "$HEREDOC_STATE" = "ok" ] || { undeterminable "heredoc を解析できない（${HEREDOC_STATE}）"; return $?; }
        prog="$HEREDOC_BODIES"
        src="heredoc"
      else
        undeterminable "stdin から読むプログラム（${hb}。本文が無い）"
        return $?
      fi
    else
      script="${NONOPTS[0]}"
      if ! resolve_target "$script"; then
        undeterminable "スクリプトのパスを解決できない（${RESOLVE_WHY}: ${script}）"
        return $?
      fi
      if [ -f "$RESOLVED" ] && [ -r "$RESOLVED" ]; then
        if [ "$lang" = "sh" ] && [ "$hb" != "source" ] && [ "$hb" != "." ] && ws_is_toolkit_review_script "$RESOLVED"; then
          local _ws_sh_skip=0 _ws_sh_found=0 _ws_sh_a _ws_sh_args=() _ws_ext_rc
          for _ws_sh_a in "$@"; do
            if [ "$_ws_sh_found" -eq 1 ]; then
              _ws_sh_args+=("$_ws_sh_a")
              continue
            fi
            if [ "$_ws_sh_found" -eq 2 ]; then
              _ws_sh_found=1
              continue
            fi
            if [ "$_ws_sh_skip" -eq 1 ]; then _ws_sh_skip=0; continue; fi
            case "$_ws_sh_a" in
              --) _ws_sh_found=2 ;;
              -o | -O | +o | +O) _ws_sh_skip=1 ;;
              -* | +*) : ;;
              *) _ws_sh_found=1 ;;
            esac
          done
          if [ "$_ws_sh_found" -eq 1 ]; then
            if [ "${#_ws_sh_args[@]}" -gt 0 ]; then
              ws_judge_toolkit_extract "${_ws_sh_args[@]}"
              _ws_ext_rc=$?
              [ "$_ws_ext_rc" -ne 2 ] && return "$_ws_ext_rc"
              ws_judge_toolkit_review_rerun "${_ws_sh_args[@]}"
              _ws_ext_rc=$?
              [ "$_ws_ext_rc" -ne 2 ] && return "$_ws_ext_rc"
            else
              ws_judge_toolkit_review_rerun
              _ws_ext_rc=$?
              [ "$_ws_ext_rc" -ne 2 ] && return "$_ws_ext_rc"
            fi
          fi
        fi
        # 最上位区間の先頭に ACK（FF_GATE_IN_FLIGHT_ACK=1 / FF_REVIEW_LOCK_ACK=1）が付いたスクリプト起動は
        # ツールキット安全判定を通した後で 256 KiB の本文走査を省略する（source / . は基準ディレクトリ変更の
        # 可能性があるため除外。後続区間の未 ACK 書き込みは ws_scan_code が引き続き検査する）。
        if [ "${WS_SEG_OVR:-0}" -eq 1 ] && [ "$depth" -eq 0 ] && [ "$hb" != "source" ] && [ "$hb" != "." ]; then
          return 0
        fi
        prog="$(LC_ALL=C head -c 262144 "$RESOLVED" 2>/dev/null)"
        src="file"
        srcpath="$RESOLVED"
      elif [ "${WS_HEREDOC_N:-0}" -eq 1 ] && [ -n "$WS_HEREDOC_TARGET" ] \
        && [ "$RESOLVED" = "$WS_HEREDOC_TARGET" ] && [ "$HEREDOC_STATE" = "ok" ] \
        && [ -n "$HEREDOC_BODIES" ]; then
        # 同じコマンドの heredoc が、まだディスクに無いこのスクリプトを作っている。
        prog="$HEREDOC_BODIES"
        src="heredoc"
      else
        undeterminable "スクリプトを読めない（${RESOLVED}）"
        return $?
      fi
    fi
  fi
  case "$prog" in
    '$'* | '`'*) undeterminable "${hb} の本文が変数展開・コマンド置換（${src}）"; return $? ;;
  esac
  case "$src" in
    file) prog_literal=1 ;;
    heredoc) [ "$heredoc_unquoted" -eq 1 ] || prog_literal=1 ;;
  esac
  WS_PROG_LITERAL="$prog_literal"
  if [ "$src" = "file" ]; then
    ws_judge_file_program "$hb" "$lang" "$prog" "$srcpath" "$depth"
  else
    ws_judge_program "$hb" "$lang" "$prog" "$src" "$depth"
  fi
  judged=$?
  WS_PROG_LITERAL=0
  return "$judged"
}
# heredoc の区切り語が引用されているか（`'PY'` / `"PY"` / `\PY`。本文はシェルの展開を受けない）
ws_quoted_delim() { # <区切り語>
  case "$1" in *\'* | *\"* | *\\*) return 0 ;; esac
  return 1
}

# ---- 実行ファイルの種別 ----------------------------------------------------------------
# 0 = バイナリ（Mach-O / ELF / 先頭 1 KiB に NUL を含む）/ 1 = テキスト / 2 = 判別できない。
# 判別は `od` で先頭 4 バイトの magic を読み、NUL は `tr` で数える。どちらかが動かない回は 2
# （テキストとみなして機械語を本文走査へ回すことも、バイナリとみなして読み飛ばすこともしない）。
# 検査用の差し替え口: FF_WRITE_SCAN_OD（od の代替。判別不能を suite で実測するため）。
ws_is_binary() { # <file>
  local magic all nonul
  magic="$(LC_ALL=C "${FF_WRITE_SCAN_OD:-od}" -An -tx1 -N4 "$1" 2>/dev/null)" || return 2
  magic="$(printf '%s' "$magic" | tr -d ' \n\t')"
  case "$magic" in
    '') return 2 ;;
    7f454c46 | cffaedfe | cefaedfe | feedface | feedfacf | cafebabe | bebafeca) return 0 ;;
  esac
  all="$(LC_ALL=C head -c 1024 "$1" 2>/dev/null | wc -c | tr -d ' ')" || return 2
  nonul="$(LC_ALL=C head -c 1024 "$1" 2>/dev/null | LC_ALL=C tr -d '\000' | wc -c | tr -d ' ')" || return 2
  case "$all:$nonul" in
    *[!0-9:]* | :* | *:) return 2 ;;
  esac
  [ "$all" -eq "$nonul" ] && return 1
  return 0
}

# ---- 1 区間 ----------------------------------------------------------------------------
# <区間> <深さ> → 0 = hit。WRITE_OVERRIDE に**この区間の**先頭の FF_REVIEW_LOCK_ACK=1 の有無を返す。
# 区間の走査は入れ子（インタプリタの本文・`$(…)`）の区間を再帰的に走査するので、入れ子の区間が
# 書いた WRITE_OVERRIDE（入れ子の区間には override が無い = 0）で外側の区間の override が上書き
# される。そのため override の決定は区間ごとの退避・復元で持つ（上書きされたままだと、
# `FF_REVIEW_LOCK_ACK=1 bash x.sh` の override が本文の走査で消え、案内どおりに前置しても
# 通らない。OBS-183 の「override も効かず」の実体）。
WS_SEG_OVR=0
scan_segment() {
  local saved="$WS_SEG_OVR" rc
  WS_SEG_OVR=0
  ws_scan_segment_body "$@"
  rc=$?
  WRITE_OVERRIDE="$WS_SEG_OVR"
  WS_SEG_OVR="$saved"
  return $rc
}

ws_dynamic_segment_is_safe() { # <字句解析済みの語...>
  local token head="${1:-}"
  [ "$head" != '(' ] || head="${2:-}"
  case "$head" in [A-Za-z_]*=*) return 1 ;; esac
  for token in "$@"; do
    case "$token" in
      '((' | '[[' | '<('* | '>('* | '<<' | '<<-' | [0-9]*'<<' | [0-9]*'<<-' | '{'?*'}') return 1 ;;
      *'$'* | *'`'*) ws_expand_shell_word "$token" 0 1 >/dev/null || return 1 ;;
    esac
  done
}

ws_scan_segment_body() {
  local seg="$1" depth="$2" toks n i tok t target inq hb head seg_override=0 a body lexed wrap="" lrc ws_hcount ws_ht ws_hi ws_producer="" ws_ops=0 ws_j=0 ws_heredoc_at=-1 ws_stdin_after=0 ws_k=0
  local WS_DYNAMIC_CONTEXT="${WS_DYNAMIC_CONTEXT:-unknown}" seg_dyn_safe=1 seg_has_subst=0 WS_ALLOW_TKSAFE=0 WS_SEG_HAS_MA_CONFIG=0
  # 語分割は引用符を保つ（`'s/a b/c d/'` を 1 語のまま扱う。Issue `#1868`）。引用符の外の
  # リダイレクト演算子は独立した語として切り出されるので、`hi>f` / `2>/dev/null` も同じ形で読める。
  # 字句解析に失敗した区間（引用符が閉じない）は断片を書き込み先として名指ししないよう、
  # 判定不能として止める側へ倒す。
  toks=()
  lexed="$(ff_lex_tokens "$seg")"
  lrc=$?
  if [ "$lrc" -ne 0 ]; then
    if [ "$lrc" -ne 12 ]; then
      ws_fail "字句解析器が失敗（rc=${lrc}）"
      return 0
    fi
    if [ "$depth" -eq 0 ]; then
      ws_fail "字句解析に失敗（引用符が閉じていない区間: ${seg%%
*}）"
      return 0
    fi
    undeterminable "字句解析に失敗（入れ子の本文で引用符が閉じていない区間: ${seg%%
*}）"
    return $?
  fi
  while IFS= read -r -d "$WS_RS" tok; do
    toks[${#toks[@]}]="$tok"
  done <<EOF
$lexed
EOF
  n=${#toks[@]}
  # 空白でない区間から語が 1 つも出ないのは字句解析器の異常（空振りを「何もしない区間」へ畳まない）
  [ "$n" -gt 0 ] || { ws_fail "字句解析器が語を返さない"; return 0; }
  # 同じ区間の引数評価が変数を変えうる。書き込み先の判定より先に語の構文を照合し、
  # 解決を許すのは、値を読み取るだけの形に限る。
  if ! ws_dynamic_segment_is_safe "${toks[@]}"; then
    seg_dyn_safe=0
    WS_DYNAMIC_CONTEXT=unknown
  fi
  # a) `$(…)` / バッククォートの本文はサブシェルとして先に走査する（含まない区間は awk 起動を省く）
  case "$seg" in
    *'$('* | *'`'*)
      body="$(ws_extract_substs "$seg")" || { ws_fail "置換の本文の切り出し（awk）が失敗"; return 0; }
      while IFS= read -r a; do
        [ -n "$a" ] || continue
        seg_has_subst=1
        if ws_scan_nested "$a" $((depth + 1)); then return 0; fi
      done <<EOF
$body
EOF
      ;;
  esac
  # 最上位・副作用なし・置換なしの区間だけが、ツールキット高速免除の通過後に
  # 動的変数コンテキストの維持（WS_TOOLKIT_SAFE_SEGMENT=1）を親へ返せる。
  [ "$depth" -eq 0 ] && [ "$seg_dyn_safe" -eq 1 ] && [ "$seg_has_subst" -eq 0 ] && WS_ALLOW_TKSAFE=1
  # b) 前置き（グループ括弧・制御語・環境代入・ラッパ）を剥がし、区間先頭の override を確定する
  while [ "$n" -gt 0 ]; do
    case "${toks[$((n - 1))]}" in
      ')' | '))' | '}' | ';' | '&' | ';;' | 'fi' | 'done' | 'esac') n=$((n - 1)) ;;
      *) break ;;
    esac
  done
  i=0
  while [ "$i" -lt "$n" ]; do
    case "${toks[$i]}" in
      '(' | '{' | '&' | '!' | do | then | else | elif | if | while | until) i=$((i + 1)) ;;
      # ラッパの後ろのオプション（`command -p bash x` / `env -i` / `sudo -u u`）も剥がす。剥がさないと
      # オプションを頭と読み、後ろのインタプリタ・書き込みコマンドを見ない（素通し）
      time | exec | builtin | env | command | sudo | nohup | nice) wrap="${toks[$i]}"; i=$((i + 1)) ;;
      # 関数定義（`f() { …` / `function f { …`）の名前と括弧は剥がし、本体の先頭コマンドを見る
      function) i=$((i + 2)); [ "${toks[$i]:-}" = "(" ] && [ "${toks[$((i + 1))]:-}" = ")" ] && i=$((i + 2)) ;;
      timeout | gtimeout) wrap="timeout"; i=$((i + 1)) ;;
      [0-9]*)
        # `timeout 600 cmd` の時間の語
        if [ "$wrap" = "timeout" ]; then wrap="timeout-done"; i=$((i + 1)); continue; fi
        break
        ;;
      case)
        # `case x in pat) cmd` — パターン（`)` で終わる語）までを読み飛ばす
        i=$((i + 1))
        while [ "$i" -lt "$n" ]; do
          case "${toks[$i]}" in *')') i=$((i + 1)); break ;; *) i=$((i + 1)) ;; esac
        done
        ;;
      *')') i=$((i + 1)) ;; # case のパターン（`x)`）
      [A-Za-z_]*=*)
        if [ "${toks[$i]}" = "${WS_ACK_VAR:-FF_REVIEW_LOCK_ACK}=1" ]; then
          seg_override=1
        fi
        case "${toks[$i]}" in
          MULTI_AGENT_CONFIG=?*) WS_SEG_HAS_MA_CONFIG=1 ;;
        esac
        i=$((i + 1))
        ;;
      -*)
        [ -n "$wrap" ] || break
        case "$wrap:${toks[$i]}" in
          env:-u | env:-C | env:-S | sudo:-u | sudo:-g | sudo:-C | sudo:-D | sudo:-h | sudo:-p | sudo:-r | sudo:-t | sudo:-U | \
          timeout:-s | timeout:-k | timeout:--signal | timeout:--kill-after | nice:-n | nice:--adjustment) i=$((i + 2)) ;;
          *) i=$((i + 1)) ;;
        esac
        ;;
      *)
        # 関数定義 `f ( )` の名前と括弧
        if [ $((i + 2)) -lt "$n" ] && [ "${toks[$((i + 1))]}" = "(" ] && [ "${toks[$((i + 2))]}" = ")" ]; then
          i=$((i + 3))
          continue
        fi
        # 語分割で `)` が独立した語になった case のパターン（`x )` / `a|b )`）
        if [ $((i + 1)) -lt "$n" ] && [ "${toks[$((i + 1))]}" = ")" ]; then
          i=$((i + 2))
          continue
        fi
        break
        ;;
    esac
  done
  WRITE_OVERRIDE="$seg_override"
  WS_SEG_OVR="$seg_override"
  # 同じコマンドの heredoc が 1 つだけで、cat（ファイル引数なし）または tee が標準出力へ
  # 書いているときだけ、そのリダイレクト先を「これから作るスクリプト」として覚える。
  # printf のように heredoc を読まないコマンドへは載せない。入れ子では外側の記録を上書きしない。
  if [ "$depth" -eq 0 ]; then
    ws_hcount=0
    for ws_ht in "${toks[@]}"; do
      case "$ws_ht" in
        '<<' | '<<-') ws_hcount=$((ws_hcount + 1)) ;;
      esac
    done
    if [ "$ws_hcount" -gt 1 ]; then
      WS_HEREDOC_N=2
      WS_HEREDOC_TARGET=""
    elif [ "$ws_hcount" -eq 1 ]; then
      ws_producer=""
      if [ "$i" -lt "$n" ]; then ws_producer="${toks[$i]##*/}"; fi
      case "$ws_producer" in
        cat | tee) : ;;
        *) ws_producer="" ;;
      esac
      if [ "$ws_producer" = "cat" ]; then
        ws_ops=0
        ws_j=$((i + 1))
        while [ "$ws_j" -lt "$n" ]; do
          case "${toks[$ws_j]}" in
            '>' | '>>' | '>|' | '&>' | '&>>' | [0-9]*'>' | [0-9]*'>>' | [0-9]*'>|' | '>&' | '&>&' | '<' | '<<' | '<<-' | '<<<' | [0-9]*'<')
              ws_j=$((ws_j + 2))
              continue
              ;;
            '>'* | '&>'* | [0-9]*'>&'* | '<'*)
              ws_j=$((ws_j + 1))
              continue
              ;;
            -*)
              ws_j=$((ws_j + 1))
              continue
              ;;
            *)
              ws_ops=$((ws_ops + 1))
              ws_j=$((ws_j + 1))
              ;;
          esac
        done
        [ "$ws_ops" -eq 0 ] || ws_producer=""
      fi
      if [ -n "$ws_producer" ]; then
        ws_heredoc_at=-1
        ws_k=0
        while [ "$ws_k" -lt "$n" ]; do
          case "${toks[$ws_k]}" in
            '<<' | '<<-') ws_heredoc_at=$ws_k; break ;;
          esac
          ws_k=$((ws_k + 1))
        done
        ws_stdin_after=0
        ws_k=$((ws_heredoc_at + 1))
        while [ "$ws_heredoc_at" -ge 0 ] && [ "$ws_k" -lt "$n" ]; do
          case "${toks[$ws_k]}" in
            '<'* | '0<'*) ws_stdin_after=1; break ;;
          esac
          ws_k=$((ws_k + 1))
        done
        [ "$ws_stdin_after" -eq 0 ] || ws_producer=""
      fi
      if [ -n "$ws_producer" ]; then
        ws_hi=0
        while [ "$ws_hi" -lt "${#toks[@]}" ]; do
          case "${toks[$ws_hi]}" in
            '>' | '>>' | '>|' | '&>' | '&>>')
              ws_ht="${toks[$((ws_hi + 1))]:-}"
              if [ -n "$ws_ht" ] && resolve_target "$ws_ht"; then
                if [ "${WS_HEREDOC_N:-0}" -eq 0 ]; then
                  WS_HEREDOC_TARGET="$RESOLVED"
                  WS_HEREDOC_N=1
                else
                  WS_HEREDOC_N=2
                  WS_HEREDOC_TARGET=""
                fi
              fi
              break
              ;;
          esac
          ws_hi=$((ws_hi + 1))
        done
      fi
    fi
  fi
  # c) リダイレクト（区間のどこにあっても書き込み）。語分割が引用符の外の演算子だけを独立した語に
  # するので、演算子の語の次の語が書き込み先。`[[ … ]]` / `(( … ))` の中の `>` / `<` は比較演算子。
  # 書き込み先の位置に来た閉じ括弧・`;;`（`> )` は構文エラーで、ファイル名にはならない）は
  # パスではない。`]` / `}` は `echo x > ]` で実在のファイル名になりうるので判定に回す（理由文に
  # `<root>/]` が出たのは、素朴な語分割が引用符・置換の途中で語を割っていたため）
  inq=0
  t=0
  while [ "$t" -lt "$n" ]; do
    tok="${toks[$t]}"
    t=$((t + 1))
    case "$tok" in
      '((' | '[[') inq=1; continue ;;
      '))' | ']]') inq=0; continue ;;
    esac
    [ "$inq" -eq 0 ] || continue
    case "$tok" in
      '>('*) undeterminable "プロセス置換への書き込み（>(…)）" && return 0 ;;
      '>' | '>>' | '>|' | '&>' | '&>>' | [0-9]*'>' | [0-9]*'>>' | [0-9]*'>|' | '>&' | '&>&')
        [ "$t" -lt "$n" ] || continue
        target="${toks[$t]}"
        t=$((t + 1))
        case "$target" in '&'* | ')' | '))' | ';;') continue ;; esac
        # `>&2` は語分割で 1 語になるので、ここへ来る `>&` の次の語は fd 番号でなければファイル
        case "$tok:$target" in '>&:'[0-9]* | '>&:-' | '&>&:'[0-9]*) continue ;; esac
        judge_target "$target" "リダイレクト ${tok}" && return 0
        ;;
    esac
  done
  [ "$i" -lt "$n" ] || return 1
  head="${toks[$i]}"
  hb="${head##*/}"
  i=$((i + 1))
  # 引数からは出力リダイレクトの語（判定済み）を除く。`tee OUT >/dev/null` の `>/dev/null` を
  # 書き込み先と誤認しない。`<` 系はインタプリタが stdin として読むので残す
  set --
  while [ "$i" -lt "$n" ]; do
    tok="${toks[$i]}"
    i=$((i + 1))
    case "$tok" in
      '>' | '>>' | '>|' | '&>' | '&>>' | [0-9]*'>' | [0-9]*'>>' | [0-9]*'>|') i=$((i + 1)); continue ;;
      '>'* | '&>'* | [0-9]*'>&'*) continue ;;
    esac
    set -- "$@" "$tok"
  done
  case "$hb" in
    cd)
      if [ "$#" -eq 0 ] || [ "$1" = "-" ]; then WRITE_BASE=""; return 1; fi
      a="$1"
      case "$a" in -*) shift; a="${1:-}" ;; esac
      # 行き先が無い cd は失敗し、後続は元の場所で走るので、移動先へ動かさず「不明」へ倒す
      if [ -n "$a" ] && resolve_target "$a" && [ -d "$RESOLVED" ]; then WRITE_BASE="$RESOLVED"; else WRITE_BASE=""; fi
      return 1
      ;;
    pushd | popd) WRITE_BASE=""; return 1 ;;
    trap)
      local trap_a trap_body="" trap_mode=""
      for trap_a in "$@"; do
        case "$trap_a" in
          -l | --help | -p | -p*) return 1 ;;
          --) continue ;;
          -) trap_mode=reset; continue ;;
          -*) undeterminable "trap のオプションを解釈できない（${trap_a}）"; return $? ;;
        esac
        if [ "$trap_mode" = "reset" ]; then continue; fi
        if [ -z "$trap_mode" ]; then
          case "$trap_a" in
            \'*\') trap_body="$(unquote1 "$trap_a")"; trap_mode=cmd ;;
            [A-Za-z_]*) return 1 ;;
            *)
              trap_body="$(ws_expand_shell_word "$trap_a")" || {
                undeterminable "trap は本文を静的に取れない"
                return $?
              }
              trap_mode=cmd
              ;;
          esac
          continue
        fi
      done
      [ "$trap_mode" = "cmd" ] || return 1
      ws_scan_nested "$trap_body" $((depth + 1))
      return $?
      ;;
    eval)
      local eval_body="" eval_a eval_part
      [ "$#" -gt 0 ] || { undeterminable "eval は本文を静的に取れない"; return $?; }
      for eval_a in "$@"; do
        eval_part="$(ws_expand_shell_word "$eval_a")" || {
          undeterminable "eval は本文を静的に取れない"
          return $?
        }
        if [ -n "$eval_body" ]; then eval_body="${eval_body} ${eval_part}"; else eval_body="$eval_part"; fi
      done
      [ -n "$eval_body" ] || { undeterminable "eval は本文を静的に取れない"; return $?; }
      ws_scan_nested "$eval_body" $((depth + 1))
      return $?
      ;;
    git)
      # 別リポジトリ指定（-C）は git 走査の担当。ここでは cwd のリポジトリへの書き込み系だけ
      for a in "$@"; do case "$a" in -C | --git-dir* | --work-tree*) return 1 ;; esac; done
      collect_nonopts "-c --namespace --exec-path" "$@"
      [ "${#NONOPTS[@]}" -gt 0 ] || return 1
      case "${NONOPTS[0]}" in
        clean)
          ws_git_clean_is_dry_run after-git "$@" && return 1
          [ -n "$WRITE_BASE" ] || { undeterminable "git ${NONOPTS[0]}（cd 先が不明）"; return $?; }
          if target_in_tree "$WRITE_BASE"; then
            WRITE_HIT=1
            WRITE_REASON="作業ツリー内へ書き込みます: ${WRITE_BASE}（git ${NONOPTS[0]}）"
            return 0
          fi
          ;;
        rm | mv | commit | rebase | checkout | switch | merge | reset | apply | cherry-pick | revert | am | pull)
          [ -n "$WRITE_BASE" ] || { undeterminable "git ${NONOPTS[0]}（cd 先が不明）"; return $?; }
          if target_in_tree "$WRITE_BASE"; then
            WRITE_HIT=1
            WRITE_REASON="作業ツリー内へ書き込みます: ${WRITE_BASE}（git ${NONOPTS[0]}）"
            return 0
          fi
          ;;
      esac
      return 1
      ;;
    tee)
      collect_nonopts "" "$@"
      for a in "${NONOPTS[@]+"${NONOPTS[@]}"}"; do
        [ "$a" = "-" ] && continue
        judge_target "$a" "tee" && return 0
      done
      return 1
      ;;
    sed | gsed)
      local inplace=0 has_script_opt=0 first=1
      for a in "$@"; do
        case "$a" in
          --in-place*) inplace=1 ;;
          -e | -f | --expression | --file | --expression=* | --file=*) has_script_opt=1 ;;
          --*) : ;;
          -*i*) inplace=1 ;;
        esac
      done
      [ "$inplace" -eq 1 ] || return 1
      collect_nonopts "-e -f --expression --file" "$@"
      for a in "${NONOPTS[@]+"${NONOPTS[@]}"}"; do
        case "$a" in "''" | '""') continue ;; esac
        if [ "$has_script_opt" -eq 0 ] && [ "$first" -eq 1 ]; then first=0; continue; fi
        first=0
        judge_target "$a" "sed -i" && return 0
      done
      return 1
      ;;
    perl)
      local pinplace=0 cl
      for a in "$@"; do
        case "$a" in
          --* | -M* | -I* | -m*) : ;;
          -*)
            # 短いクラスタ（`-pi` / `-i.bak` / `-ni`）に `i` を含むときだけ in-place
            cl="${a#-}"
            cl="${cl%%.*}"
            case "$cl" in *i*) pinplace=1 ;; esac
            ;;
        esac
      done
      if [ "$pinplace" -eq 1 ]; then
        collect_nonopts "-e -E -M -I -m" "$@"
        for a in "${NONOPTS[@]+"${NONOPTS[@]}"}"; do
          judge_target "$a" "perl -i" && return 0
        done
      fi
      judge_interpreter "$hb" "$seg" "$depth" "$@"
      return $?
      ;;
    cp | install | ln | rsync | scp)
      local dest="" valued=""
      case "$hb" in
        install) valued="-m -o -g -t --target-directory" ;;
        ln) valued="-t --target-directory" ;;
        rsync) valued="-e --rsh" ;;
        cp) valued="-t --target-directory" ;;
      esac
      dest="$(opt_value -t "$@")" || dest="$(opt_value --target-directory "$@")" || dest=""
      if [ -n "$dest" ]; then judge_target "$dest" "$hb" && return 0; return 1; fi
      collect_nonopts "$valued" "$@"
      [ "${#NONOPTS[@]}" -ge 2 ] || { undeterminable "${hb} の書き込み先が無い"; return $?; }
      judge_target "${NONOPTS[$((${#NONOPTS[@]} - 1))]}" "$hb" && return 0
      return 1
      ;;
    mv)
      local dest=""
      dest="$(opt_value -t "$@")" || dest="$(opt_value --target-directory "$@")" || dest=""
      [ -n "$dest" ] && judge_target "$dest" "mv" && return 0
      collect_nonopts "-t --target-directory" "$@"
      for a in "${NONOPTS[@]+"${NONOPTS[@]}"}"; do
        judge_target "$a" "mv（移動元も作業ツリーの変更）" && return 0
      done
      return 1
      ;;
    rm | rmdir | unlink | shred | mkdir | touch | truncate | mkfifo | chmod | chown | chgrp | gzip | gunzip | bzip2 | bunzip2 | xz | unxz | zstd)
      local valued="" skip1=0
      case "$hb" in
        touch) valued="-t -r -d --reference --date" ;;
        truncate) valued="-s -r --size --reference" ;;
        mkdir) valued="-m --mode" ;;
        chown | chgrp) valued="--reference"; skip1=1 ;;
        chmod) skip1=1 ;;
        gzip | gunzip | bzip2 | bunzip2 | xz | unxz | zstd)
          for a in "$@"; do case "$a" in -c | --stdout | -t | --test | -l | --list) return 1 ;; esac; done
          ;;
      esac
      collect_nonopts "$valued" "$@"
      for a in "${NONOPTS[@]+"${NONOPTS[@]}"}"; do
        if [ "$skip1" -eq 1 ]; then skip1=0; continue; fi
        judge_target "$a" "$hb" && return 0
      done
      return 1
      ;;
    patch)
      local pdir=""
      pdir="$(opt_value -d "$@")" || pdir="$(opt_value --directory "$@")" || pdir=""
      [ -n "$pdir" ] || pdir="."
      judge_target "$pdir" "patch" && return 0
      return 1
      ;;
    sort)
      local out=""
      out="$(opt_value -o "$@")" || out="$(opt_value --output "$@")" || out=""
      [ -n "$out" ] && judge_target "$out" "sort -o" && return 0
      return 1
      ;;
    sponge)
      collect_nonopts "" "$@"
      for a in "${NONOPTS[@]+"${NONOPTS[@]}"}"; do judge_target "$a" "sponge" && return 0; done
      return 1
      ;;
    dd)
      for a in "$@"; do
        case "$a" in of=*) judge_target "${a#of=}" "dd of=" && return 0 ;; esac
      done
      return 1
      ;;
    mktemp)
      local tdir=""
      tdir="$(opt_value -p "$@")" || tdir="$(opt_value --tmpdir "$@")" || tdir=""
      if [ -n "$tdir" ]; then judge_target "$tdir" "mktemp -p" && return 0; return 1; fi
      collect_nonopts "-p --tmpdir" "$@"
      [ "${#NONOPTS[@]}" -gt 0 ] || return 1
      case "${NONOPTS[0]}" in
        */*) judge_target "${NONOPTS[0]%/*}" "mktemp" && return 0 ;;
        *) : ;; # TMPDIR 配下
      esac
      return 1
      ;;
    tar)
      local mode="" tdir="" tfile="" prevf=0 first=1 cl
      # フラグは先頭クラスタ（`xf`）でも `-`/`--` 付き（どの位置でも）でも読む。`f` を含む
      # クラスタの直後の引数がアーカイブ名
      for a in "$@"; do
        if [ "$prevf" -eq 1 ]; then tfile="$a"; prevf=0; first=0; continue; fi
        case "$a" in
          --extract | --get) mode="x" ;;
          --create | --append | --update) mode="c" ;;
          --file=*) tfile="${a#--file=}" ;;
          --file) prevf=1 ;;
          --*) : ;;
          -*)
            cl="${a#-}"
            case "$cl" in *x*) mode="x" ;; *c* | *r* | *u*) mode="c" ;; esac
            case "$cl" in *f) prevf=1 ;; esac
            ;;
          *)
            if [ "$first" -eq 1 ]; then
              cl="$a"
              case "$cl" in *x*) mode="x" ;; *c* | *r* | *u*) mode="c" ;; esac
              case "$cl" in *f*) prevf=1 ;; esac
            fi
            ;;
        esac
        first=0
      done
      case "$mode" in
        x)
          tdir="$(opt_value -C "$@")" || tdir="$(opt_value --directory "$@")" || tdir="."
          judge_target "$tdir" "tar -x" && return 0
          ;;
        c)
          [ -n "$tfile" ] && [ "$tfile" != "-" ] && judge_target "$tfile" "tar -c" && return 0
          ;;
      esac
      return 1
      ;;
    zip)
      collect_nonopts "" "$@"
      [ "${#NONOPTS[@]}" -gt 0 ] || return 1
      judge_target "${NONOPTS[0]}" "zip" && return 0
      return 1
      ;;
    unzip)
      local tdir=""
      tdir="$(opt_value -d "$@")" || tdir="."
      for a in "$@"; do case "$a" in -l | -t | -Z | -p | -c) return 1 ;; esac; done
      judge_target "$tdir" "unzip" && return 0
      return 1
      ;;
    curl)
      local out="" prevo=0
      out="$(opt_value --output "$@")" || out=""
      for a in "$@"; do
        if [ "$prevo" -eq 1 ]; then out="$a"; prevo=0; continue; fi
        case "$a" in
          --remote-name | --remote-header-name) judge_target "." "curl -O" && return 0 ;;
          --*) : ;;
          -*o) prevo=1 ;;            # `-o FILE` / `-sSLo FILE`
          -*O* | -*J*) judge_target "." "curl -O" && return 0 ;; # `-O` / `-sO`
        esac
      done
      if [ -n "$out" ]; then judge_target "$out" "curl -o" && return 0; fi
      return 1
      ;;
    wget)
      local out=""
      out="$(opt_value -O "$@")" || out="$(opt_value --output-document "$@")" || out=""
      if [ -n "$out" ]; then judge_target "$out" "wget -O" && return 0; return 1; fi
      out="$(opt_value -P "$@")" || out="$(opt_value --directory-prefix "$@")" || out="."
      for a in "$@"; do case "$a" in --spider) return 1 ;; esac; done
      judge_target "$out" "wget" && return 0
      return 1
      ;;
    find)
      local writes=0 nxt="" starts=0 j
      j=1
      while [ "$j" -le "$#" ]; do
        eval "a=\${$j}"
        case "$a" in
          -delete) writes=1 ;;
          -exec | -execdir | -ok | -okdir)
            eval "nxt=\${$((j + 1)):-}"
            nxt="${nxt##*/}"
            if is_write_head "$nxt" || is_interp_head "$nxt"; then writes=1; fi
            ;;
        esac
        j=$((j + 1))
      done
      [ "$writes" -eq 1 ] || return 1
      for a in "$@"; do
        case "$a" in
          -* | '(' | '!') break ;;
          *) starts=1; judge_target "$a" "find（-delete / -exec）" && return 0 ;;
        esac
      done
      [ "$starts" -eq 1 ] || { judge_target "." "find（-delete / -exec）" && return 0; }
      return 1
      ;;
    xargs)
      local wrapped=""
      collect_nonopts "-I -i -n -P -L -s -d -a -E" "$@"
      [ "${#NONOPTS[@]}" -gt 0 ] && wrapped="${NONOPTS[0]##*/}"
      if [ -n "$wrapped" ] && { is_write_head "$wrapped" || is_interp_head "$wrapped"; }; then
        undeterminable "xargs 経由の ${wrapped}（対象は stdin から来る）"
        return $?
      fi
      return 1
      ;;
  esac
  if is_interp_head "$hb"; then
    judge_interpreter "$hb" "$seg" "$depth" "$@"
    return $?
  fi
  # `./patch.sh` / `/abs/x.py` の直接実行: 読める通常ファイルなら shebang（無ければ拡張子）で
  # 言語を決め、本文をインタプリタと同じ規則で判定する。読めなければ判定不能
  case "$head" in
    */*)
      local shebang="" lang2="sh" brc
      if resolve_target "$head" && [ -f "$RESOLVED" ] && [ -r "$RESOLVED" ]; then
        # 実行形式（Mach-O / ELF 等のバイナリ）はスクリプトではない。本文として読むと機械語の
        # 断片を「直接実行するスクリプト」と誤読して判定不能へ倒れる（`/usr/bin/grep` や、
        # deny 文が案内する復旧手順の `rm` が止まった。Issue `#1792`）。既知の書き込みコマンドは
        # 上の名前（basename）の分岐で argv を判定済みなので、ここへ来るバイナリは PATH から
        # 引いた同名のコマンドと同じく読み取り側として通す。判別できない回は判定不能（止める側）。
        ws_is_binary "$RESOLVED"
        brc=$?
        case "$brc" in
          0) return 1 ;;
          1) : ;;
          *) ws_fail "実行ファイルがバイナリかを判別できない（${RESOLVED}）"; return 0 ;;
        esac
        shebang="$(LC_ALL=C head -n 1 "$RESOLVED" 2>/dev/null)"
        case "$shebang" in
          '#!'*python*) lang2="python3" ;;
          '#!'*node*) lang2="node" ;;
          '#!'*perl*) lang2="perl" ;;
          '#!'*ruby*) lang2="ruby" ;;
          '#!'*awk*) lang2="awk" ;;
          '#!'*) lang2="sh" ;;
          *)
            case "$head" in
              *.py) lang2="python3" ;; *.js | *.mjs | *.cjs) lang2="node" ;; *.pl) lang2="perl" ;; *.rb) lang2="ruby" ;; *.awk) lang2="awk" ;;
            esac
            ;;
        esac
        if ws_is_toolkit_review_script "$RESOLVED"; then
          local _ws_ext_rc2
          ws_judge_toolkit_extract "$@"
          _ws_ext_rc2=$?
          [ "$_ws_ext_rc2" -ne 2 ] && return "$_ws_ext_rc2"
          ws_judge_toolkit_review_rerun "$@"
          _ws_ext_rc2=$?
          [ "$_ws_ext_rc2" -ne 2 ] && return "$_ws_ext_rc2"
        fi
        if [ "${WS_SEG_OVR:-0}" -eq 1 ] && [ "$depth" -eq 0 ]; then
          return 0
        fi
        ws_judge_file_program "$hb" "$lang2" "$(LC_ALL=C head -c 262144 "$RESOLVED" 2>/dev/null)" "$RESOLVED" "$depth"
        return $?
      fi
      case "$head" in
        ./* | ../* | /*) undeterminable "直接実行するスクリプトを読めない（${head}）"; return $? ;;
      esac
      ;;
  esac
  return 1
}

# ---- コマンド全体 -----------------------------------------------------------------------
# 入れ子（`bash -c '…'` / sh の heredoc 本文 / `$(…)`）は自分で heredoc を落とし、cd と変数の
# 状態を親へ漏らさない。<生の本文> <深さ> → 0 = hit
ws_scan_nested() {
  local raw="$1" depth="$2" code rc base_saved vars_saved state_saved bodies_saved sub_saved tksafe_saved lrc
  base_saved="$WRITE_BASE"; vars_saved="$VAR_TABLE"; sub_saved="$WS_SUB_DEPTH"; tksafe_saved="${WS_TOOLKIT_SAFE_SEGMENT:-0}"
  state_saved="$HEREDOC_STATE"; bodies_saved="$HEREDOC_BODIES"
  WS_TOOLKIT_SAFE_SEGMENT=0
  # コメントと heredoc 本文は実行されないデータ（Issue `#1760`）。引用符・算術式を認識する字句解析
  # （tests/lib/review-shell-lex.sh）で落とす: `echo "# x" > f` / `${x#foo} > f` の書き込みは残り、
  # 引用符の中の `<<` を opener と誤認しない。字句解析が使えない・失敗した回は、断片を判定に
  # 回さず判定不能（止める側。ファイル本文の中でも止める = ws_fail）へ倒す。
  if [ "$WS_LEX_OK" -ne 1 ]; then
    HEREDOC_STATE=unavailable
    code="$raw"
  else
    code="$(ff_lex_code "$raw")"
    lrc=$?
    case "$lrc" in
      0)
        # 本文の取り出しの失敗を「本文が空」へ畳まない（heredoc のプログラムが空として通る）。
        # `<<` を含まない本文では heredoc が存在しないため ff_lex_bodies の awk 起動を省略する。
        case "$raw" in
          *'<<'*)
            if ! HEREDOC_BODIES="$(ff_lex_bodies "$raw")"; then
              HEREDOC_BODIES=""
              HEREDOC_STATE=unavailable
            else
              HEREDOC_STATE=ok
            fi
            ;;
          *)
            HEREDOC_BODIES=""
            HEREDOC_STATE=ok
            ;;
        esac
        ;;
      13) HEREDOC_STATE=unterminated; code="$raw" ;;
      12)
        # 最上位（コマンド行そのもの）の失敗は走査が成立しない（止める側）。入れ子（`$(…)` の本文・
        # `-c` の本文・ファイル本文の中の切り出し）は切り出しの近似が割った形でありうるので、
        # 判定不能として扱う（ファイル本文の中では止めない）。ファイル本文**全体**の字句解析の
        # 失敗は ws_judge_file_program が止める側で扱う。
        if [ "$depth" -eq 0 ]; then
          ws_fail "字句解析に失敗（引用符・コマンド置換が閉じていない）"
          lrc=0
        else
          undeterminable "字句解析に失敗（入れ子の本文の引用符・コマンド置換が閉じていない）"
          lrc=$?
        fi
        WRITE_BASE="$base_saved"; VAR_TABLE="$vars_saved"; WS_SUB_DEPTH="$sub_saved"; WS_TOOLKIT_SAFE_SEGMENT="$tksafe_saved"
        HEREDOC_STATE="$state_saved"; HEREDOC_BODIES="$bodies_saved"
        return $lrc
        ;;
      *) HEREDOC_STATE=unavailable; code="$raw" ;;
    esac
  fi
  WS_SUB_DEPTH=0
  ws_scan_code "$code" "$depth"
  rc=$?
  WRITE_BASE="$base_saved"; VAR_TABLE="$vars_saved"; WS_SUB_DEPTH="$sub_saved"; WS_TOOLKIT_SAFE_SEGMENT="$tksafe_saved"
  HEREDOC_STATE="$state_saved"; HEREDOC_BODIES="$bodies_saved"
  return $rc
}

ws_keeps_dynamic_context() { # <区間>
  local segment="$1" head operand expected name
  case "$segment" in
    'mkdir -p '*) head=mkdir; expected=file; operand="${segment#mkdir -p }" ;;
    'mkdir '*) head=mkdir; expected=file; operand="${segment#mkdir }" ;;
    '(cd '*) head=cd; expected=builtin; operand="${segment#(cd }" ;;
    'cd '*) head=cd; expected=builtin; operand="${segment#cd }" ;;
    *) return 1 ;;
  esac
  # 引数評価の途中でシェル状態を変えない、二重引用符付きの単純な変数参照 1 語に限る。
  case "$operand" in '"$'*'"') : ;; *) return 1 ;; esac
  name="${operand#\"\$}"
  name="${name%\"}"
  case "$name" in '' | [!A-Za-z_]* | *[!A-Za-z0-9_]*) return 1 ;; esac
  [ "$(type -t "$head")" = "$expected" ]
}

ws_scan_code() { # <heredoc 除去後の本文> <深さ> → 0 = hit
  local code="$1" depth="$2" segs seg rc=1 trimmed opened=0
  # 動的な値はトップレベルの単純代入列で確定し、既知の mkdir / cd を越える間だけ再利用する。
  # 入れ子の評価環境や任意のコマンドが実行された後のシェル状態は再現しない。
  local WS_DYNAMIC_CONTEXT=prefix
  [ "$depth" -eq 0 ] || WS_DYNAMIC_CONTEXT=unknown
  if [ "$HEREDOC_STATE" != "ok" ]; then
    case "$HEREDOC_STATE" in
      unterminated) ws_fail "heredoc が終端していない" ;;
      *) ws_fail "字句解析ライブラリ（tests/lib/review-shell-lex.sh）または heredoc 除去ヘルパ（tests/lib/heredoc-strip.sh）を使えない" ;;
    esac
    return 0
  fi
  local kind base_before vars_before override_hit=0 prev_base="$WRITE_BASE" prev_vars="$VAR_TABLE"
  segs="$(ws_split_segments "$code")" || { ws_fail "区間分割（awk）が失敗"; return 0; }
  case "$code" in
    *[![:space:]]*) [ -n "$segs" ] || { ws_fail "区間分割（awk）が区間を返さない"; return 0; } ;;
  esac
  while IFS= read -r -d "$WS_RS" seg || [ -n "$seg" ]; do
    kind="${seg%%[!NSAOPB]*}"
    kind="${kind:0:1}"
    seg="${seg#?}"
    trimmed="$(ws_trim "$seg")"
    [ -n "$trimmed" ] || continue
    case "$kind" in O | P | B) WS_DYNAMIC_CONTEXT=unknown ;; esac
    if [ "$kind" = "B" ]; then
      # 直前の区間は `&` で background に投げられた = サブシェル。その cd と代入は親へ漏れない
      WRITE_BASE="$prev_base"
      VAR_TABLE="$prev_vars"
    fi
    prev_base="$WRITE_BASE"
    prev_vars="$VAR_TABLE"
    base_before="$WRITE_BASE"
    vars_before="$VAR_TABLE"
    # サブシェル `( … )` の cd / 代入は親へ漏らさない（開きで保存し、閉じで復元する）
    opened=0
    case "$trimmed" in
      '('*)
        if [ "$WS_SUB_DEPTH" -eq 0 ]; then WS_SUB_BASE="$WRITE_BASE"; WS_SUB_VARS="$VAR_TABLE"; fi
        WS_SUB_DEPTH=$((WS_SUB_DEPTH + 1))
        opened=1
        ;;
    esac
    if ! record_assignment "$trimmed"; then
      WS_TOOLKIT_SAFE_SEGMENT=0
      if scan_segment "$trimmed" "$depth"; then
        # 区間先頭の override が付いた書き込みは通す（その区間だけ）。走査は続け、
        # override の無い書き込みが後ろにあれば止める
        if [ "${WRITE_OVERRIDE:-0}" -eq 1 ]; then
          override_hit=1
          WRITE_HIT=0
          WRITE_REASON=""
        else
          rc=0
          break
        fi
      fi
      if [ "$WS_DYNAMIC_CONTEXT" != unknown ]; then
        if [ "${WS_TOOLKIT_SAFE_SEGMENT:-0}" -eq 1 ] || ws_keeps_dynamic_context "$trimmed"; then WS_DYNAMIC_CONTEXT=known; else WS_DYNAMIC_CONTEXT=unknown; fi
      fi
    fi
    # パイプ（`x | cd d`）・background（`cd d &`）の区間はサブシェルで走るので cd と代入は親へ
    # 漏れない。`&&` / `||` で繋いだ区間の cd は条件付き（実行されないことがある）なので、
    # 動いた基準は「不明」へ倒す（以後の相対パスは判定不能 = deny 側）
    case "$kind" in
      P) WRITE_BASE="$base_before"; VAR_TABLE="$vars_before" ;;
      A | O) [ "$WRITE_BASE" = "$base_before" ] || WRITE_BASE="" ;;
    esac
    case "$trimmed" in
      *')' | *');;' | *') ;;')
        if [ "$WS_SUB_DEPTH" -gt 0 ]; then
          case "$trimmed" in
            *')')
              WS_SUB_DEPTH=$((WS_SUB_DEPTH - 1))
              [ "$WS_SUB_DEPTH" -eq 0 ] && { WRITE_BASE="$WS_SUB_BASE"; VAR_TABLE="$WS_SUB_VARS"; }
              ;;
          esac
        fi
        ;;
    esac
  done <<EOF
$segs
EOF
  if [ "$rc" -ne 0 ] && [ "$override_hit" -eq 1 ]; then
    WRITE_HIT=1
    WRITE_OVERRIDE=1
    WRITE_REASON="override 付きの書き込み（区間先頭の ${WS_ACK_VAR:-FF_REVIEW_LOCK_ACK}=1）"
    return 0
  fi
  return $rc
}
ff_write_scan() { # <生コマンド> <HEREDOC_STATE> <HEREDOC_CODE> <HEREDOC_BODIES> → 0 = hit
  WRITE_HIT=0
  WRITE_REASON=""
  WRITE_OVERRIDE=0
  HEREDOC_STATE="$2"
  HEREDOC_CODE="$3"
  HEREDOC_BODIES="$4"
  WS_SUB_DEPTH=0
  WS_IN_FILE=0
  WS_HEREDOC_N=0
  WS_HEREDOC_TARGET=""
  WS_IGNORE_CACHE=""
  # heredoc ヘルパを読めなかった回（hook 側の判定が unavailable）は従来どおり判定不能へ倒す。
  # それ以外は生コマンドからコメントを落としてから heredoc を解き直す（コメント中の `<<` を
  # opener と誤認して「未終端」へ倒さない）。
  if [ "$HEREDOC_STATE" = "unavailable" ]; then
    ws_scan_code "$HEREDOC_CODE" 0
    return $?
  fi
  ws_scan_nested "$1" 0
}
# 既存ファイルの本文を判定する（WS_IN_FILE を 1 段深くして ws_judge_program を呼ぶ）。
# <hb> <lang> <本文> <出所（表示用）> <深さ>
ws_judge_file_program() {
  local rc body lrc
  body="$3"
  # 本文全体の字句解析に失敗した回と、本文が空・コメントだけの回は、字句解析の取りこぼしと
  # 区別できないので判定不能（止める側。針が当たらない入力を「書き込み無し」へ畳まない）。
  if [ "$2" = "sh" ]; then
    body="$(ff_lex_code "$3" 2>/dev/null)"
    lrc=$?
    if [ "$lrc" -ne 0 ]; then
      # 読み込みの上限（先頭 256 KiB）で切り詰めた本文は、引用符・heredoc の途中で切れて
      # 字句解析に失敗しうる。その失敗は入力ではなく切り詰めが作ったものなので、本文の
      # 判定を諦める（ファイル本文の判定不能 = 止めない）。切り詰めていない本文の失敗は止める側。
      if { [ "$lrc" -eq 12 ] || [ "$lrc" -eq 13 ]; } && [ -f "$4" ] \
        && [ "$(LC_ALL=C wc -c < "$4" 2>/dev/null | tr -d ' ')" -gt 262144 ] 2>/dev/null; then
        [ -n "$WS_SOFT_NOTE" ] || WS_SOFT_NOTE="本文が 256 KiB を超え、切り詰めた本文を字句解析できない（${4}）"
        return 1
      fi
      ws_fail "スクリプト本文の字句解析に失敗（rc=${lrc}: ${4}）"
      return 0
    fi
  fi
  case "$body" in
    *[![:space:]]*) : ;;
    *) ws_fail "スクリプト本文が空、またはコメントだけ（${4}。字句解析の取りこぼしと区別できない）"; return 0 ;;
  esac
  WS_IN_FILE=$((WS_IN_FILE + 1))
  ws_judge_program "$1" "$2" "$3" "file" "$5"
  rc=$?
  WS_IN_FILE=$((WS_IN_FILE - 1))
  return $rc
}

ws_trees_has_exact() { # <phys_dir>
  local t=""
  [ -n "$1" ] || return 1
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    [ "$1" = "$t" ] && return 0
  done <<EOF
$WS_TREES
EOF
  return 1
}

ws_trees_has_within() { # <phys_dir>
  local t=""
  [ -n "$1" ] || return 1
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    ws_path_within "$1" "$t" && return 0
  done <<EOF
$WS_TREES
EOF
  return 1
}

ws_git_clean_is_dry_run() { # <after-git|after-clean> <tokens...> -> 0 = dry-run (-n / --dry-run)
  local mode="${1:-after-clean}" clean_dry=0 end_opts=0 skip_next=0 tok_c="" seen_clean=0 skip_g=0
  shift || return 1
  while [ $# -gt 0 ]; do
    tok_c="$1"
    shift
    if [ "$mode" = "after-git" ] && [ "$seen_clean" -eq 0 ]; then
      if [ "$skip_g" -eq 1 ]; then
        skip_g=0
        continue
      fi
      case "$tok_c" in
        -c | --namespace | --exec-path) skip_g=1 ;;
        -*) : ;;
        clean) seen_clean=1 ;;
      esac
      continue
    fi
    if [ "$skip_next" -eq 1 ]; then
      skip_next=0
      continue
    fi
    if [ "$end_opts" -eq 0 ]; then
      case "$tok_c" in
        --) end_opts=1 ;;
        -e | --exclude) skip_next=1 ;;
        --dry-run | -n) clean_dry=1 ;;
        --no-dry-run) clean_dry=0 ;;
        -*)
          case "$tok_c" in
            --*) : ;;
            *e*)
              case "${tok_c#-}" in *n*) clean_dry=1 ;; esac
              case "${tok_c#-}" in *e) skip_next=1 ;; esac
              ;;
            *n*) clean_dry=1 ;;
          esac
          ;;
      esac
    fi
  done
  [ "$clean_dry" -eq 1 ]
}

# Bash コマンド内の作業ツリーを変更する git コマンドを検出する（共有判定）。
# 事前に ff_write_scan_init 済みであること。
# 引数: <HEREDOC 除去後の本文> <hook 入力の cwd> [is_msys=0] [include_index_writes=0]
# 戻り値: 0 = 止める git 書き込みを検出（WRITE_GIT_OVERRIDE に区間先頭 ACK 有無）/ 1 = 非検出
ff_worktree_git_write_scan() { # <code_only> <cwd> [is_msys=0] [include_index_writes=0]
  local code_only="$1" cwd="$2" is_msys="${3:-0}" inc_index="${4:-0}"
  local has_git=0 segments="" git_base="" git_sub_saved="" git_restore=0 git_override_hit=0
  local seg="" ctoks=() cj=0 cdir="" craw="" toks=() n=0 i=0 seg_override=0
  local gitdir="" seg_root="" j=0 staged=0 worktree=0
  local ack_token="${WS_ACK_VAR:-FF_REVIEW_LOCK_ACK}=1"
  WRITE_GIT_HIT=0
  WRITE_GIT_OVERRIDE=0

  case "$code_only" in
    *git*) has_git=1 ;;
  esac
  [ "$has_git" -eq 1 ] || return 1

  segments="$(printf '%s\n' "$code_only" | awk '{ gsub(/&&|\|\||;|\|/, "\n"); print }')"
  git_base="$cwd"
  while IFS= read -r seg; do
    [ -n "$seg" ] || continue
    if [ "$git_restore" -eq 1 ]; then git_base="$git_sub_saved"; git_sub_saved=""; git_restore=0; fi
    case "$seg" in *')' | *') ') [ -n "$git_sub_saved" ] && git_restore=1 ;; esac
    set -f
    # shellcheck disable=SC2206 # 素朴な空白トークン化（意図的。glob は set -f で抑止）
    ctoks=($seg)
    set +f
    case "${ctoks[0]:-}" in '(' | '(cd' | '(pushd') [ -n "$git_sub_saved" ] || git_sub_saved="$git_base" ;; esac
    cj=0
    case "${ctoks[0]:-}" in '(' | '{') cj=1 ;; '(cd' | '(pushd') ctoks[0]="${ctoks[0]#(}" ;; esac
    case "${ctoks[$cj]:-}" in
      cd | pushd)
        cj=$((cj + 1))
        while :; do case "${ctoks[$cj]:-}" in -- | -P | -L | -e | -@) cj=$((cj + 1)) ;; *) break ;; esac; done
        cdir="${ctoks[$cj]:-}"
        craw="$cdir"
        cdir="${cdir#[\"\']}"
        cdir="${cdir%[\"\']}"
        if [ -z "$cdir" ] || [ $((cj + 1)) -lt "${#ctoks[@]}" ]; then
          git_base="?"
        else
          case "$cdir" in
            '~' | '~/'*) git_base="${HOME}${cdir#\~}" ;;
            /*) git_base="$cdir" ;;
            [A-Za-z]:\\* | [A-Za-z]:/*)
              if [ "$is_msys" = "1" ]; then
                case "$craw" in
                  [A-Za-z]:/* | [\"\']*) git_base="${cdir//\\//}" ;;
                  *) git_base="?" ;;
                esac
              else
                [ "$git_base" != "?" ] && git_base="${git_base}/${cdir}"
              fi
              ;;
            -* | *'$'* | '~'* | *'`'*) git_base="?" ;;
            *) [ "$git_base" != "?" ] && git_base="${git_base}/${cdir}" ;;
          esac
          [ "$git_base" = "?" ] || [ -d "$git_base" ] || git_base="?"
        fi
        continue
        ;;
    esac
    case "$seg" in
      *git*) : ;;
      *) continue ;;
    esac
    set -f
    # shellcheck disable=SC2206 # 素朴な空白トークン化（意図的。glob は set -f で抑止）
    toks=($seg)
    set +f
    n=${#toks[@]}
    i=0
    seg_override=0
    while [ "$i" -lt "$n" ]; do
      case "${toks[$i]}" in
        [A-Za-z_]*=*)
          [ "${toks[$i]}" = "$ack_token" ] && seg_override=1
          i=$((i + 1))
          ;;
        env | command | sudo | nohup) i=$((i + 1)) ;;
        *) break ;;
      esac
    done
    [ "$i" -lt "$n" ] || continue
    case "${toks[$i]}" in
      git | */git) : ;;
      *) continue ;;
    esac
    i=$((i + 1))
    gitdir="$git_base"
    while [ "$i" -lt "$n" ]; do
      case "${toks[$i]}" in
        -C)
          i=$((i + 1))
          if [ "$i" -lt "$n" ]; then
            cdir="${toks[$i]}"
            craw="$cdir"
            case "$cdir" in
              \"*\") cdir="${cdir#\"}"; cdir="${cdir%\"}" ;;
              \'*\') cdir="${cdir#\'}"; cdir="${cdir%\'}" ;;
            esac
            case "$cdir" in
              /*) gitdir="$cdir" ;;
              [A-Za-z]:\\* | [A-Za-z]:/*)
                if [ "$is_msys" = "1" ]; then
                  case "$craw" in
                    [A-Za-z]:/* | [\"\']*) gitdir="${cdir//\\//}" ;;
                    *) gitdir="?" ;;
                  esac
                else
                  [ "$gitdir" = "?" ] || gitdir="$gitdir/$cdir"
                fi
                ;;
              ?*) [ "$gitdir" = "?" ] || gitdir="$gitdir/$cdir" ;;
            esac
          fi
          i=$((i + 1))
          ;;
        -c | --git-dir | --work-tree | --namespace | --exec-path) i=$((i + 2)) ;;
        -*) i=$((i + 1)) ;;
        *) break ;;
      esac
    done
    [ "$i" -lt "$n" ] || continue
    if [ "$gitdir" = "?" ]; then
      :
    elif [ "$gitdir" != "$cwd" ]; then
      [ -d "$gitdir" ] || continue
      if seg_root="$(git -C "$gitdir" rev-parse --show-toplevel 2>/dev/null)" && [ -n "$seg_root" ]; then
        seg_root="$(ws_phys_dir "$seg_root")"
        ws_trees_has_exact "$seg_root" || continue
      else
        ws_trees_has_within "$(ws_phys_dir "$gitdir")" || continue
      fi
    else
      [ "$WS_CWD_PROTECTED" -eq 1 ] || continue
    fi
    case "${toks[$i]}" in
      add) [ "$inc_index" = "1" ] || continue ;;
      clean)
        if [ $((i + 1)) -lt "$n" ] && ws_git_clean_is_dry_run after-clean "${toks[@]:$((i + 1))}"; then
          continue
        fi
        ;;
      rm | mv | commit | rebase | checkout | switch | merge | reset | apply | cherry-pick | revert | am | pull) : ;;
      stash)
        j=$((i + 1))
        while [ "$j" -lt "$n" ]; do
          case "${toks[$j]}" in
            -*) j=$((j + 1)) ;;
            *) break ;;
          esac
        done
        if [ "$j" -lt "$n" ]; then
          case "${toks[$j]}" in
            list | show) continue ;;
          esac
        fi
        ;;
      restore)
        staged=0
        worktree=0
        j=$((i + 1))
        while [ "$j" -lt "$n" ]; do
          case "${toks[$j]}" in
            --) break ;;
            --staged | -S) staged=1 ;;
            --worktree | -W) worktree=1 ;;
          esac
          j=$((j + 1))
        done
        if [ "$staged" -eq 1 ] && [ "$worktree" -eq 0 ]; then
          continue
        fi
        ;;
      *) continue ;;
    esac
    if [ "$seg_override" -eq 1 ]; then
      git_override_hit=1
      continue
    fi
    WRITE_GIT_HIT=1
    WRITE_GIT_OVERRIDE=0
    return 0
  done <<EOF
$segments
EOF
  if [ "$git_override_hit" -eq 1 ]; then
    WRITE_GIT_HIT=1
    WRITE_GIT_OVERRIDE=1
    return 0
  fi
  return 1
}
