#!/usr/bin/env bash

#
# 起票ラベル契約ガード（PreToolUse / Bash・GitHub MCP）。
#
# `out-of-scope-issue` / `create-issue` の verify-then-skip 契約（実在確認のうえ
# 種別 / 優先度 / `follow-up` を付与する）は SKILL.md に書かれた**手順**であり、
# 素の `gh issue create` を直接叩いた瞬間に丸ごと迂回される。迂回は外から見えず、
# backlog 側で「種別は何か」「優先度は何か」が失われる。本ガードはその迂回を起票の直前に
# 機械で捕まえる（「発生源が PR レビュー由来か」を示す `follow-up` の付与は止めも案内もせず、
# `out-of-scope-issue` の手順が担う。下の B 節）。
#
# ── 二段の設計（非対称を潰さない）──────────────────────────────────────────
#   A) 種別（type）/ 優先度（priority）の欠落は**違反**として止める。
#      どちらの起票スキルでも必須なので、`--label` に 1 つも該当が無い起票は
#      経路によらず契約違反である。片系統だけの充足を「充足」と読まない
#      （type はあるが priority が無い形も止める）。
#   B) `follow-up` の欠落は止めず、何も表示しない（Issue `#3279`）。起票が PR レビュー・
#      実装由来かどうかはコマンド文字列から機械的に読めず、`create-issue` は意図的に付けない
#      （着手前の起票ゲートであって派生発見の記録ではない）。以前は表示のみの案内
#      （systemMessage）を出していたが、systemMessage は利用者の画面にだけ出てエージェントへ
#      届かないので起票の内容を変えられず、着手前の正しい起票のたびに利用者を中断させていた。
#      派生起票での付与は `out-of-scope-issue` の手順が担う。種別と優先度が揃った起票は
#      ラベル一覧を照会せずに通す。`follow-up` の名前は、種別として数えないためにだけ正本から引く。
#
# A を「抜け道付き deny」にするのは、止めない警告の出口が無いため（PreToolUse の
# `additionalContext` はエージェントへ届くが、Claude Code の CLI と Remote Control の画面にも
# 表示される。Issue `#2614`。既存 3 ガードと同じ判断）。抜け道は deny の
# 文面自体に案内する。
#
# ── ラベル名の正本 ────────────────────────────────────────────────────────
# **本ファイルはラベル名を列挙しない。** 実行時に
# `skills/setup-github-labels/SKILL.md` の軸別表（推奨ラベル構成の正本で、
# `tests/github-labels-setup/verify.sh` が抽出正規表現で他 4 箇所と照合している）を
# 読み、軸ごとに引く。抽出できなければ無音で通す（fail-open）。
#
# 優先度（priority）の**綴り**は正本に固定しない。正本が定めるのは
# `<名前空間>:<水準語>` という形で、消費プロジェクトが別の命名（`P1-High` 等）を
# 採っている場合、綴りで照合すると優先度系統が丸ごと不可視になる（要求されないうえ、
# 優先度ラベル自身が下の否定形判定で種別として充足する = 二重の fail-open）。そこで
# **水準語は正本から**、**綴りは対象リポジトリのラベル一覧から**引く。発火は「正本の
# 綴りの優先度ラベルが対象リポジトリに 1 件も無い」ときに限るので、既定命名の
# リポジトリでは判定材料が増えない（従来と同じ判定）。詳細は本体の 4c 節。
#
# 種別（type）は**許可名簿を持たない**。起票スキル側が「具体的なラベル名は消費
# プロジェクトの分類に合わせる（代表例であり、この名前でなければならないという
# 意味ではない）」と定めているため、閉じた許可名簿を hook が持つと消費側の分類を
# 誤って違反にする。代わりに「バージョニング / 緊急度 / 優先度 / `follow-up` /
# 否定名簿の**いずれでもない**ラベルが 1 つでもあれば種別は充足」と判定する。
# 取りこぼす側（分類外のラベルを種別と読む）へ倒れるが、誤ブロックはしない。
#
# 否定名簿だけは持つ。GitHub デフォルトで在る非種別ラベル（重複・質問・対応しない
# など）まで種別として充足させると、否定形判定が素通しの箱になるため。名前は
# ここにも書かず、既存の正本 2 つ（docs-template のデフォルトラベル表 −
# `skills/create-issue/SKILL.md` 手順 5 の type 行）の差分から実行時に引く。
# 残る穴は「未知の名前空間ラベル（`area:*` など）1 個での種別充足」で、これは
# 消費プロジェクト固有の種別名を誤ブロックしないための意図的な穴。suite が現状を
# 固定しているので、後で締めたときに差分が見える。
#
# ── ラベル一覧を信用できないときは止めない ─────────────────────────────────
# 止める前に `gh label list` で**対象リポジトリに当該系統のラベルが実在するか**を
# 確かめる。照会失敗 / 空の出力 / 取得上限到達のいずれかなら「不在」と断定せず
# 素通しする（両 SKILL の「照会失敗」の扱いと同一）。存在しないラベル名を要求すると
# 起票そのものを不能にするため。
#
# ── 判定の流れ ────────────────────────────────────────────────────────────
#   0. tool_name が Bash か、GitHub MCP の issue_write（method: create）。それ以外は無音
#      （MCP の入力は下の「GitHub MCP 経路」のとおり同じ意味の gh issue create へ写してから 1 以降へ流す）
#   1. heredoc 本文（`<<` / `<<-` のトークン以降、終端行まで）を落とし、行末 `\` の
#      行継続を次行と連結する。`cat <<'EOF' > note.md` の本文に `gh issue create ...`
#      と書いただけでは発火しない。終端行の直後に続く実コマンドは落とさない
#   2. **引用符の外**の連結演算子で分割し、**コマンド位置**の `gh issue create` を持つ
#      セグメントだけを対象にする（`echo 'gh issue create ...'` では発火しない）
#   3. セグメントを引用符を解いてトークン化し、`--label` / `-l`（`=` 形・カンマ区切りを
#      含む）を集める
#   4. 軸別表から系統を引き、欠落系統を出す
#   5. 指定したラベルだけで種別と優先度が揃っていればラベル一覧を照会せずに通し、それ以外は
#      照会して（別命名の優先度もここで見分ける）、欠落系統が対象リポジトリに実在するときだけ止める
#
# 既知の限界（判定できず素通しする形）:
#   - `--label` を変数展開・コマンド置換で組み立てる形
#   - `gh issue create` を経ない起票（API 直叩き・Web UI）
#   - 未知の名前空間ラベル（`area:*` など）1 個での種別充足（意図的な穴。上記参照）
#   - 別命名の優先度系統が正本の水準の**過半に満たない**リポジトリ（`effort-high` /
#     `effort-low` の 2 水準だけ等）。順序を持つ別軸と優先度軸は名前からは区別できず、
#     読み違えると無関係なラベルが種別判定を奪って**正しい起票を誤ブロックする**ため、
#     過半を覆うファミリが 1 つに定まらない限り採らない（fail-open 側へ倒す）
#   - 過半を覆うファミリが 2 つ以上あるリポジトリ（どれを優先度軸と読むべきか決まらない）
#
# ── GitHub MCP 経路（PreToolUse / `issue_write` の method: create）────────────────
# hooks.json は MCP のツール名を matcher に持つエントリからも本ガードを起動する。振り分けは
# 共有ヘルパ tests/lib/github-mcp-route.sh の ff_github_mcp_route_input。tool_input の owner / repo /
# labels を同じ意味の `gh issue create --repo <owner>/<repo> --label <名前>...` へ写して上の判定へ
# 流すので、軸別表・否定名簿・別命名の優先度・ラベル一覧の信用判定は Bash 経路と同じ。
# `method: update` は起票ではないので無音。違うのは、gh が無い・ラベル一覧を信用できない
# （照会失敗・空・上限到達）・正本を読めない・tool_input を読めない（method / owner / repo の欠落、
# labels が文字列の配列でない、カンマや改行を含むラベル名）・判定表にないツール名・jq 不在のときに、
# 止めずに通して理由を systemMessage（利用者）と additionalContext（エージェントの文脈）に出すこと。
# MCP の呼び出しにはコマンド先頭の環境代入を付けられないので、deny 文の抜け道は gh での 1 回分
# （FF_ISSUE_LABEL_ACK=1 の前置）と、hook の環境の FF_DEV_TOOLKIT_SKIP=issue-label（ガードの無効化
# そのもの。セッションの間 Bash 経路も止まる）を案内する。
#
# 設計原則:
#   - fail-open: 全 Bash 呼び出しに割り込むため、解析不能・jq/gh 不在・抽出失敗では
#     黙って許可（exit 0・無出力）へ倒す。GitHub MCP 経路だけは、判定を省略した理由を
#     出して通す（無出力にしない）。gh の応答が時間の上限までに返らない回と、上限を掛けられない
#     （手段が無い・部品を読めない）回は、どちらの経路でも理由を出して通す（Issue `#3412`）
#   - 互換性: bash 3.2（stock macOS）互換。連想配列・readarray・=~ は使わない
#
# 環境変数:
#   FF_DEV_TOOLKIT_SKIP=issue-label  このガードを無効化する（鍵の名簿は scripts/lib/l4-declarations.tsv）。
#                                    hook の環境に置くと Bash 経路・GitHub MCP 経路の両方が止まる
#   FF_ISSUE_LABEL_ACK=1             対象コマンド（gh issue create のセグメント）先頭の環境代入で、
#                                    その 1 回だけ通す（案内する抜け道）

# fail-open のため set -e / set -u は使わない。

# stdin は bash 組み込みの read で読み切る（外部コマンドに依存しない）。`cat` だと PATH が
# 空・壊れた環境で command not found → stdin 未読のまま exit 0 となり、書き手（ホスト）が
# EPIPE / SIGPIPE を受ける（既存ガードと同じ修正）。opt-out も stdin を読み切ってから
# 抜ける。-d '' は EOF で非 0 を返すが input には内容が入っている。
input=""
IFS= read -r -d '' input || true

# ASDD ゲートはこの drain より後に置く。ゲートの早期終了（.asdd 設定があり node が
# 無い / 当該 feature が無効 / ヘルパ自体が読めない）は exit 0 なので、ゲートを先頭へ
# 置くと stdin 未読のまま抜ける経路ができ、上の drain が守っている EPIPE / SIGPIPE が
# そこから漏れる。ゲート自身は stdin を消費しない（asdd-hook-gate.sh）ので、読み切って
# から呼んでも hook が受け取るペイロードは変わらない。
# ASDD 2.0: disabled optional hooks do not prompt, block, or mutate.
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks || exit 0

# 宣言の判定は共通関数 scripts/lib/l4-declarations.sh（ADR-087）。読めないときは止めない側に倒す。
# hook の環境の宣言はセッションの間 Bash 経路・GitHub MCP 経路の両方を止める（1 回分の前置は下の
# scan_segment が読む FF_ISSUE_LABEL_ACK）。
# shellcheck source=../scripts/lib/l4-declarations.sh
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'issue-label'; then exit 0; fi

# ---- GitHub MCP 経路（issue_write の method: create）---------------------------
# MCP の呼び出しにはコマンド文字列が無い。tool_input の owner / repo / labels を同じ意味の
# `gh issue create --repo <owner>/<repo> --label <名前>...` へ写し、下の Bash 経路の判定へ
# そのまま流す（軸別表・否定名簿・別命名の優先度・ラベル一覧の信用判定を 2 系統へ複製しない）。
# 値は jq の @sh で引用するので、ラベル名の空白や引用符で判定がずれることはない（実行もしない）。
# gh の `--label` はカンマで分割されるので、カンマ・改行を含むラベル名は同じ意味に写せない。
# その形と、owner / repo / method を読めない入力は判定を省略し、理由を systemMessage で出す。
# Bash 経路と違うのは、gh が無い・ラベル一覧の照会に失敗したときも理由を出すこと（MCP 経路では
# gh を使えなくても起票が通るため、黙って通すとガードが効いていないことに誰も気づけない）。
GUARD_ROUTE=bash
mcp_skip() { # <理由>  MCP 経路では省略した理由を出して通す。Bash 経路は従来どおり無音で通す
  [ "$GUARD_ROUTE" = "mcp" ] && ff_github_mcp_note "起票ラベル契約" "$1"
  exit 0
}
# 下の `gh` 不在での終了と tool_name の検査（Bash 以外は落とす）より前で振り分ける（後ろに
# 置くと MCP の入力が素通しで落ちる）。振り分け（tool_name の読み取り・判定表の照合）は
# 共有ヘルパの ff_github_mcp_route_input。
case "$input" in
  *mcp__*)
    # shellcheck source=../tests/lib/github-mcp-route.sh
    if . "${BASH_SOURCE[0]%/*}/../tests/lib/github-mcp-route.sh" 2>/dev/null; then
      ff_github_mcp_route_input "起票ラベル契約" issue_write
    else
      case "$input" in
        *'"tool_name":"mcp__'* | *'"tool_name": "mcp__'*)
          printf '%s\n' '{"systemMessage":"ℹ️ ff-dev-toolkit guard（起票ラベル契約・GitHub MCP）: 判定ヘルパ tests/lib/github-mcp-route.sh を読めないため、GitHub MCP の呼び出しを検査せずに通しました。"}'
          exit 0
          ;;
      esac
    fi
    ;;
esac
if [ "$GUARD_ROUTE" = "mcp" ]; then
  mcp_method="$(printf '%s' "$input" | jq -r '.tool_input | select(type == "object") | .method | strings' 2>/dev/null)" || mcp_method=""
  mcp_method="${mcp_method//$'\r'/}"
  case "$mcp_method" in
    create) : ;;
    # 既存 Issue の更新は起票ではない（gh issue edit と同じく本ガードの対象外）
    update) exit 0 ;;
    *) mcp_skip "${MCP_TOOL_NAME} の tool_input から method（create / update）を読めないため、起票ラベルを検査せずに通しました。" ;;
  esac
  mcp_cmd="$(printf '%s' "$input" | jq -r '
    .tool_input as $t
    | if (($t.owner | type) != "string") or (($t.repo | type) != "string")
        or (($t.owner | test("^[A-Za-z0-9._-]+$")) | not) or (($t.repo | test("^[A-Za-z0-9._-]+$")) | not) then empty
      elif ($t.labels != null)
        and ((($t.labels | type) != "array") or any($t.labels[]; (type != "string") or test("[,\n\r]"))) then empty
      else "gh issue create --repo " + (($t.owner + "/" + $t.repo) | @sh)
        + ([($t.labels // [])[] | " --label " + @sh] | join(""))
      end' 2>/dev/null)" || mcp_cmd=""
  ff_drop_cr mcp_cmd
  [ -n "$mcp_cmd" ] \
    || mcp_skip "${MCP_TOOL_NAME} の tool_input から owner / repo / labels を読めない（欠落・labels が文字列の配列でない・カンマや改行を含むラベル名）ため、起票ラベルを検査せずに通しました。"
  input="$(printf '%s' "$input" | jq -c --arg c "$mcp_cmd" \
    '{tool_name: "Bash", tool_input: {command: $c}, cwd: (.cwd // "")}' 2>/dev/null)" \
    || mcp_skip "${MCP_TOOL_NAME} の入力を判定用に組み立てられないため、起票ラベルを検査せずに通しました。"
fi

# 安価な前置フィルタ（jq を起動する前に非該当を落とす）。語の連接ではなく 2 語の
# 共起で見るのは、`gh  issue  create` のような空白の揺れで取りこぼさないため。
case "$input" in
  *issue*) : ;;
  *) exit 0 ;;
esac
case "$input" in
  *create*) : ;;
  *) exit 0 ;;
esac

# jq / gh のどちらかが無ければ判定材料を作れない。stdin は上で読み切ってある。
command -v jq >/dev/null 2>&1 || exit 0
# MCP 経路は gh が無くても、与えられたラベルだけで足りる判定（種別と優先度が揃っている）までは進める
command -v gh >/dev/null 2>&1 || [ "$GUARD_ROUTE" = "mcp" ] || exit 0

tool="$(printf '%s' "$input" | jq -r '.tool_name // ""' 2>/dev/null)" || exit 0
[ "$tool" = "Bash" ] || exit 0

cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null)" || exit 0
ff_drop_cr cmd  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
[ -n "$cmd" ] || exit 0
case "$cmd" in
  *issue*) : ;;
  *) exit 0 ;;
esac
case "$cmd" in
  *create*) : ;;
  *) exit 0 ;;
esac

CWD="$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)"
[ -d "$CWD" ] || CWD="$(pwd)"

SKILL_MD="${BASH_SOURCE[0]%/*}/../skills/setup-github-labels/SKILL.md"
LABEL_DATA_TSV="${BASH_SOURCE[0]%/*}/issue-labels-data.tsv"
USE_LABEL_DATA_TSV=0
if [ -f "$SKILL_MD" ]; then
  :
elif [ -f "$LABEL_DATA_TSV" ] && [ ! -L "$LABEL_DATA_TSV" ]; then
  USE_LABEL_DATA_TSV=1
else
  mcp_skip "ラベル名の正本 skills/setup-github-labels/SKILL.md を読めないため、起票ラベルを検査せずに通しました。"
fi

# 種別の否定名簿を作るための正本 2 つ（どちらも既存。hook 内へ名前は持たない）。
# 読めなければ名簿は空のまま = 種別判定を緩める側へ倒す。
DEFAULTS_MD="${BASH_SOURCE[0]%/*}/../docs-template/05-operations/deployment/github-setup.md"
TYPE_EXAMPLES_MD="${BASH_SOURCE[0]%/*}/../skills/create-issue/SKILL.md"

strip_quotes() {
  local s="$1"
  case "$s" in
    \"*\")
      s="${s#\"}"
      s="${s%\"}"
      ;;
    \'*\')
      s="${s#\'}"
      s="${s%\'}"
      ;;
  esac
  printf '%s' "$s"
}

# 改行区切りリストに完全一致の行があるか
list_has() { # <list> <needle>
  # 完全一致（行単位）。`printf | grep` は 1 件あたり 2 fork で、ラベル 1 件につき
  # 数回呼ばれるため上限 200 ラベルでは数百プロセスになる。別命名の検出で走査が
  # 2 周するようになり、実測で照会 1 回が 2.7 秒 → 5.6 秒（hooks.json の timeout 10 秒に
  # 対して余裕が半減）まで伸びたので、pure bash の部分文字列一致へ置き換える。
  # 前後を改行で包むのは、先頭行・末尾行も `\n<値>\n` の形で当てるため。
  [ -n "$2" ] || return 1
  case "
$1
" in
    *"
$2
"*) return 0 ;;
  esac
  return 1
}

# ---- 1) heredoc 本文を落とす -------------------------------------------------
# heredoc 本文は「コマンドの並び」ではなくデータなので、判定対象から外す。
# 判定は共有ヘルパ `tests/lib/heredoc-strip.sh`（行末 `\` の継続結合を含む。正本は
# ヘルパのヘッダ）。ヘルパが読めない・awk が失敗したら元のコマンドへ倒す（fail-open
# ではなく検出側だが、抜け道は deny 文に出る）。未終端（rc 3）はヘルパが生コマンドを
# 返すので、そのまま走査する。
HEREDOC_HELPER="${BASH_SOURCE[0]%/*}/../tests/lib/heredoc-strip.sh"
# shellcheck source=../tests/lib/heredoc-strip.sh
if . "$HEREDOC_HELPER" 2>/dev/null; then
  code_only="$(ff_heredoc_strip "$cmd")"
  case $? in
    0 | 3) : ;;
    *) code_only="$cmd" ;;
  esac
else
  code_only="$cmd"
fi
[ -n "$code_only" ] || exit 0
case "$code_only" in
  *issue*) : ;;
  *) exit 0 ;;
esac
case "$code_only" in
  *create*) : ;;
  *) exit 0 ;;
esac

# ---- 2) コマンド位置の `gh issue create` セグメントを特定する -----------------
GH_FOUND=0
GH_TOKS=()
INLINE_OVERRIDE=0

scan_segment() {
  local toks=("$@")
  local n=${#toks[@]} i=0 t seg_override=0
  while [ "$i" -lt "$n" ]; do
    t="$(strip_quotes "${toks[$i]}")"
    case "$t" in
      FF_ISSUE_LABEL_ACK=1)
        seg_override=1
        i=$((i + 1))
        ;;
      [A-Za-z_]*=*) i=$((i + 1)) ;;
      env | command | sudo | nohup) i=$((i + 1)) ;;
      *) break ;;
    esac
  done
  [ "$i" -lt "$n" ] || return 0
  case "$(strip_quotes "${toks[$i]}")" in
    gh | */gh) : ;;
    *) return 0 ;;
  esac
  [ $((i + 2)) -lt "$n" ] || return 0
  [ "$(strip_quotes "${toks[$((i + 1))]}")" = "issue" ] || return 0
  [ "$(strip_quotes "${toks[$((i + 2))]}")" = "create" ] || return 0
  GH_FOUND=1
  INLINE_OVERRIDE="$seg_override"
  GH_TOKS=("${toks[@]:$i}")
  return 0
}

# セグメントを引用符を解いたトークン列へ割る（結果は配列 TOKS）。素朴な空白分割では
# `--label "good first issue"` が 3 片に割れ、断片が種別として読まれてしまう。
TOKS=()
tokenize_segment() { # <segment>
  local raw t
  TOKS=()
  raw="$(printf '%s\n' "$1" | awk '
    BEGIN { q = sprintf("%c", 39) }
    {
      line = $0
      n = length(line)
      i = 1
      tok = ""
      has = 0
      while (i <= n) {
        c = substr(line, i, 1)
        if (c == " " || c == "\t") {
          if (has) { print tok; tok = ""; has = 0 }
          i++
          continue
        }
        has = 1
        if (c == q) { # 単一引用符の中はエスケープが効かない
          i++
          while (i <= n && substr(line, i, 1) != q) { tok = tok substr(line, i, 1); i++ }
          i++
          continue
        }
        if (c == "\"") { # 二重引用符の中で `\` が効くのは 4 文字だけ
          i++
          while (i <= n && substr(line, i, 1) != "\"") {
            if (substr(line, i, 1) == "\\" && i < n && index("$`\"\\", substr(line, i + 1, 1)) > 0) i++
            tok = tok substr(line, i, 1)
            i++
          }
          i++
          continue
        }
        if (c == "\\" && i < n) { i++; tok = tok substr(line, i, 1); i++; continue }
        tok = tok c
        i++
      }
      if (has) print tok
    }
  ' 2>/dev/null)" || raw=""
  if [ -z "$raw" ]; then
    # 解析できなければ素朴な空白分割へ戻す（判定材料をまるごと失わない側）
    set -f
    # shellcheck disable=SC2206 # 退避経路の空白トークン化（glob は set -f で抑止）
    TOKS=($1)
    set +f
    return 0
  fi
  while IFS= read -r t; do
    TOKS+=("$t")
  done <<TOKEOF
$raw
TOKEOF
}

# 連結演算子での分割は**引用符の外**だけで行う。既存の Bash ガード 2 本は素朴な
# gsub で足りるが、あちらは「本文に何かが在る」が発火条件なので取りこぼしは
# fail-open へ倒れる。本ガードは「ラベルが無い」が発火条件なので、同じ近道は
# `--title "A | B"` / `--body "a; b"` を誤 deny する fail-closed へ反転する。
segments="$(printf '%s\n' "$code_only" | awk '
  BEGIN { q = sprintf("%c", 39); sq = 0; dq = 0; out = "" }
  {
    line = $0
    n = length(line)
    i = 1
    while (i <= n) {
      c = substr(line, i, 1)
      if (sq) {
        if (c == q) sq = 0
        out = out c; i++; continue
      }
      if (dq) {
        if (c == "\\" && i < n) { out = out c substr(line, i + 1, 1); i += 2; continue }
        if (c == "\"") dq = 0
        out = out c; i++; continue
      }
      if (c == "\\" && i < n) { out = out c substr(line, i + 1, 1); i += 2; continue }
      if (c == q) { sq = 1; out = out c; i++; continue }
      if (c == "\"") { dq = 1; out = out c; i++; continue }
      if (c == ";") { out = out "\n"; i++; continue }
      if (c == "&" && substr(line, i + 1, 1) == "&") { out = out "\n"; i += 2; continue }
      if (c == "|") {
        if (substr(line, i + 1, 1) == "|") { out = out "\n"; i += 2; continue }
        out = out "\n"; i++; continue
      }
      out = out c; i++
    }
    # 引用符の中で行が終わったら改行は文字列の一部。セグメントを割らず空白へ潰す
    out = out ((sq || dq) ? " " : "\n")
  }
  END { printf "%s", out }
' 2>/dev/null)" || segments="$(printf '%s\n' "$code_only" | awk '{ gsub(/&&|\|\||;|\|/, "\n"); print }' 2>/dev/null)"

while IFS= read -r seg; do
  [ -n "$seg" ] || continue
  case "$seg" in
    *gh*) : ;;
    *) continue ;;
  esac
  [ "$GH_FOUND" -eq 1 ] && continue
  tokenize_segment "$seg"
  scan_segment "${TOKS[@]}"
done <<EOF
$segments
EOF

[ "$GH_FOUND" -eq 1 ] || exit 0
# 案内した抜け道（対象コマンド先頭の環境代入）を明示的に使った起票は止めない
[ "$INLINE_OVERRIDE" -eq 0 ] || exit 0

# ---- 3) `--label` の値と `--repo` を集める -----------------------------------
given_labels=""
repo_arg=""
n=${#GH_TOKS[@]}
i=0
while [ "$i" -lt "$n" ]; do
  t="$(strip_quotes "${GH_TOKS[$i]}")"
  val=""
  case "$t" in
    --label | -l)
      i=$((i + 1))
      [ "$i" -lt "$n" ] && val="$(strip_quotes "${GH_TOKS[$i]}")"
      ;;
    --label=*) val="$(strip_quotes "${t#--label=}")" ;;
    --repo | -R)
      i=$((i + 1))
      [ "$i" -lt "$n" ] && repo_arg="$(strip_quotes "${GH_TOKS[$i]}")"
      ;;
    --repo=*) repo_arg="$(strip_quotes "${t#--repo=}")" ;;
  esac
  if [ -n "$val" ]; then
    # `--label "bug,priority:high"` のカンマ区切りを展開する
    given_labels="${given_labels}$(printf '%s' "$val" | tr ',' '\n')
"
  fi
  i=$((i + 1))
done
given_labels="$(printf '%s' "$given_labels" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' 2>/dev/null)"

# ---- 4) 軸別表（正本）から系統を引く ------------------------------------------
# `tests/github-labels-setup/verify.sh` の extract_skill_axis_names と同じ表・同じ
# トークン文法にスコープし、軸（行頭セル）で絞り込む点だけを足している。
extract_tsv_kind() { # <kind>
  LC_ALL=C awk -F '\t' -v want="$1" '$1 == want && NF >= 2 && $2 != "" { print $2 }' "$LABEL_DATA_TSV" 2>/dev/null
}

extract_axis_labels() { # <軸名>
  if [ "$USE_LABEL_DATA_TSV" -eq 1 ]; then
    case "$1" in
      '優先度') extract_tsv_kind 'priority' ;;
      'バージョニング') extract_tsv_kind 'versioning' ;;
      '緊急度') extract_tsv_kind 'urgency' ;;
      '分類の補完') extract_tsv_kind 'classify' ;;
    esac
    return 0
  fi
  LC_ALL=C awk -v want="$1" '
    /^\|[[:space:]]*軸[[:space:]]*\|/ { on = 1; next }
    on && !/^\|/ { on = 0 }
    on {
      row = $0
      sub(/^\|/, "", row)
      idx = index(row, "|")
      if (idx == 0) next
      axis = substr(row, 1, idx - 1)
      sub(/^[ \t]+/, "", axis)
      sub(/[ \t]+$/, "", axis)
      if (axis != want) next
      rest = substr(row, idx + 1)
      while (match(rest, /`[^`]+`/)) {
        tok = substr(rest, RSTART + 1, RLENGTH - 2)
        rest = substr(rest, RSTART + RLENGTH)
        if (tok ~ /^[a-z][a-z0-9:-]*$/) print tok
      }
    }
  ' "$SKILL_MD" 2>/dev/null
}

PRIORITY_NAMES="$(extract_axis_labels '優先度')"
VERSIONING_NAMES="$(extract_axis_labels 'バージョニング')"
URGENCY_NAMES="$(extract_axis_labels '緊急度')"
CLASSIFY_NAMES="$(extract_axis_labels '分類の補完')"

# 正本を読めなければ何も主張しない（名前を hook 内へ持たないので代替が無い）
[ -n "$PRIORITY_NAMES" ] || mcp_skip "ラベル名の正本（setup-github-labels の軸別表）から優先度を読めないため、起票ラベルを検査せずに通しました。"
[ -n "$CLASSIFY_NAMES" ] || mcp_skip "ラベル名の正本（setup-github-labels の軸別表）から分類の補完を読めないため、起票ラベルを検査せずに通しました。"

# 優先度の名前空間接頭辞も正本から導く（消費プロジェクト固有の `priority:*` を
# 「優先度あり」と読むための緩い網。厳格照合と二段構えにする）。
PRIORITY_PREFIX=""
first_priority="$(printf '%s\n' "$PRIORITY_NAMES" | head -1)"
case "$first_priority" in
  *:*) PRIORITY_PREFIX="${first_priority%%:*}:" ;;
esac

# `follow-up` は名前を書かず、分類の補完 軸から**選ぶ**（正本を 1 つに保つ）。使い道は
# 種別として数えないことだけ（欠落は止めず、案内もしない。ヘッダの B）。
FOLLOWUP_NAME="$(printf '%s\n' "$CLASSIFY_NAMES" | grep -Ex 'follow[-_]?up' 2>/dev/null | head -1)"

# ---- 4b) 種別の否定名簿（GitHub デフォルトのうち種別でないもの）----------------
# 否定形判定（他の軸でなければ種別）は `wontfix` / `question` のような GitHub
# デフォルトラベルまで種別として充足させてしまう。名前は hook に持たず、既存の
# 正本 2 つの差分から実行時に引く:
#   (1) docs-template の「GitHubデフォルトラベル（そのまま使用）」表 = 既定で在る名前
#   (2) create-issue の手順 5 type 行 = そのうち種別として使う名前
# (1) − (2) が「既定で在るが種別ではない」名前。どちらかが抽出できなければ名簿は
# 空のまま（種別判定を緩める側 = 誤ブロックしない側）へ倒す。
extract_default_label_names() {
  if [ "$USE_LABEL_DATA_TSV" -eq 1 ]; then
    extract_tsv_kind 'default'
    return 0
  fi
  [ -f "$DEFAULTS_MD" ] || return 0
  awk '
    /^#### / { on = ($0 ~ /デフォルトラベル/) ? 1 : 0; next }
    on && /^[[:space:]]*$/ { next }
    on && !/^\|/ { on = 0; next }
    on {
      line = $0
      while (match(line, /`[^`]+`/)) {
        tok = substr(line, RSTART + 1, RLENGTH - 2)
        line = substr(line, RSTART + RLENGTH)
        if (tok ~ /^[a-z][a-z0-9 _:-]*$/) { print tok; break } # 行頭セル（ラベル名）だけ
      }
    }
  ' "$DEFAULTS_MD" 2>/dev/null
}

extract_type_example_names() {
  if [ "$USE_LABEL_DATA_TSV" -eq 1 ]; then
    extract_tsv_kind 'type_example'
    return 0
  fi
  [ -f "$TYPE_EXAMPLES_MD" ] || return 0
  awk '
    /^### / { insec = ($0 ~ /ラベルの決定/) ? 1 : 0 }
    insec && /^\|[[:space:]]*type[[:space:]]*\|/ {
      line = $0
      while (match(line, /`[^`]+`/)) {
        tok = substr(line, RSTART + 1, RLENGTH - 2)
        line = substr(line, RSTART + RLENGTH)
        # conventional-commit プレフィックス（末尾 `:`）はラベル名ではない
        if (tok ~ /^[a-z][a-z0-9_-]*$/) print tok
      }
    }
  ' "$TYPE_EXAMPLES_MD" 2>/dev/null
}

NON_TYPE_DEFAULTS=""
default_names="$(extract_default_label_names)"
type_example_names="$(extract_type_example_names)"
if [ -n "$default_names" ] && [ -n "$type_example_names" ]; then
  while IFS= read -r dn; do
    [ -n "$dn" ] || continue
    list_has "$type_example_names" "$dn" && continue
    NON_TYPE_DEFAULTS="${NON_TYPE_DEFAULTS}${dn}
"
  done <<EOF
$default_names
EOF
fi

# ---- 4c) 優先度の別命名（綴りは消費側の実体から引く）--------------------------
# 正本の綴り（`<名前空間>:<水準語>`）へ判定を固定すると、別の命名規則を採る消費
# プロジェクトでは優先度系統が**丸ごと不可視**になる。要求されないだけでなく、優先度
# ラベル自身が下の否定形判定をすり抜けて種別として充足するので、倒れ方は二重の fail-open。
#
# 消費側と共有されるのは名前空間の綴りではなく**水準語**（正本の `:` 以降）である。
# そこで水準語は正本から引き、綴りは**対象リポジトリのラベル一覧**から引く。ラベル名を
# hook が持たない不変（ヘッダ「ラベル名の正本」）はそのまま保つ。
#
# 発火は次の 3 つを**すべて**満たすときだけに絞る。緩めると、優先度軸を持たない
# リポジトリで無関係なラベルが優先度として読まれ、**正しい起票が誤ブロックされる**
# （実測: `effort-high` / `effort-low` しか無いリポジトリで `--label bug --label follow-up`
# が「優先度（例: effort-high）」で停止した）:
#   (a) 正本の綴りの優先度ラベルが対象リポジトリに 1 件も無い
#   (b) 同一の**ファミリ**（後述の鍵）が正本の水準の**過半**を覆う
#   (c) その条件を満たすファミリが**ちょうど 1 つ**（複数あればどれを優先度軸と読むべきか
#       決まらないので、読まない側＝従来どおりへ倒す）
PRIORITY_LEVELS=""
PRIORITY_LEVEL_COUNT=0
while IFS= read -r _pn; do
  [ -n "$_pn" ] || continue
  # 名前空間を持たない正本からは水準語を切り出せない（`major` のような単語は、区切りで
  # 分けられる「軸の綴り」と「水準」を持たない）。
  case "$_pn" in
    *:*) _pn="${_pn##*:}" ;;
    *) continue ;;
  esac
  [ -n "$_pn" ] || continue
  if ! list_has "$PRIORITY_LEVELS" "$_pn"; then
    PRIORITY_LEVELS="${PRIORITY_LEVELS}${_pn}
"
    PRIORITY_LEVEL_COUNT=$((PRIORITY_LEVEL_COUNT + 1))
  fi
done <<EOF
$PRIORITY_NAMES
EOF

# 大小無視の照合はパターン側を前計算する（`high` → `[hH][iI][gG][hH]`）。bash 3.2 には
# `${v,,}` が無く、`shopt -s nocasematch` は他の case まで巻き込むグローバル状態なので
# 使わない。ラベル 1 件ごとに `tr` を起動する形も避ける（照会 1 回で数百のプロセス生成に
# なる）。前計算は水準語の数（数件）だけ回る。
CI_LOWER="abcdefghijklmnopqrstuvwxyz"
CI_UPPER="ABCDEFGHIJKLMNOPQRSTUVWXYZ"
ci_pattern() { # <小文字語> → 大小無視のグロブ
  local w="$1" out="" c rest idx
  while [ -n "$w" ]; do
    c="${w%"${w#?}"}"
    w="${w#?}"
    rest="${CI_LOWER#*"$c"}"
    if [ "${#rest}" -lt "${#CI_LOWER}" ]; then
      idx=$((${#CI_LOWER} - ${#rest} - 1))
      out="${out}[${c}${CI_UPPER:$idx:1}]"
    else
      out="${out}${c}"
    fi
  done
  printf '%s' "$out"
}

PRIORITY_LEVEL_PATTERNS=""
while IFS= read -r _lv; do
  [ -n "$_lv" ] || continue
  PRIORITY_LEVEL_PATTERNS="${PRIORITY_LEVEL_PATTERNS}$(ci_pattern "$_lv")
"
done <<EOF
$PRIORITY_LEVELS
EOF

# ファミリ鍵の正規化: 小文字化し、**数字の連なりを `#` へ潰す**。潰さないと
# `P0-` / `P1-` / `P2-` / `P3-` が 4 つの別ファミリへ割れ、水準ごとに番号が変わる実在の
# 別命名（報告された消費側がこの形）が 1 水準ずつになって (b) を満たせない。
norm_family_key() { # <文字列> → 正規化した鍵
  local s="$1" out="" c rest idx prev_digit=0
  while [ -n "$s" ]; do
    c="${s%"${s#?}"}"
    s="${s#?}"
    case "$c" in
      [0-9])
        [ "$prev_digit" -eq 1 ] || out="${out}#"
        prev_digit=1
        continue
        ;;
    esac
    prev_digit=0
    rest="${CI_UPPER#*"$c"}"
    if [ "${#rest}" -lt "${#CI_UPPER}" ]; then
      idx=$((${#CI_UPPER} - ${#rest} - 1))
      out="${out}${CI_LOWER:$idx:1}"
    else
      out="${out}${c}"
    fi
  done
  printf '%s' "$out"
}

# ラベルを「ファミリ鍵」と「水準パターン」へ分解する。区切り 1 文字を挟んで水準語で
# 終わる形だけを取り（`P1-High` / `sev_LOW` / `Priority: High`）、水準語そのもの（`high`）や
# 区切りの無い連結（`workflow` の末尾 `low`）は取らない。**この区切りの要求が無いと、
# 水準語で終わるだけの種別ラベルが優先度として読まれる**（実測: `workflow` が水準 `low`
# として読まれ、種別の欠落で誤ブロックされた）。
ALIAS_RS="$(printf '\001')"
priority_family_of() { # <name> → "<鍵>\001<水準パターン>"（一致しなければ非 0）
  local name="$1" pat head
  [ -n "$name" ] || return 1
  while IFS= read -r pat; do
    [ -n "$pat" ] || continue
    case "$name" in
      *[-_:/.\ ]$pat)
        head="${name%$pat}"
        printf '%s%s%s' "$(norm_family_key "$head")" "$ALIAS_RS" "$pat"
        return 0
        ;;
    esac
  done <<EOF
$PRIORITY_LEVEL_PATTERNS
EOF
  return 1
}

PRIORITY_ALIAS_ACTIVE=0
PRIORITY_ALIAS_FAMILY=""
detect_priority_alias() { # <ラベル一覧（改行区切り）> → 0 = 別命名の優先度系統が実在する
  local pairs="" seen_key="" lb kp kp2 key n families=0 best=""
  [ -n "$PRIORITY_LEVEL_PATTERNS" ] || return 1
  [ "$PRIORITY_LEVEL_COUNT" -gt 0 ] || return 1
  while IFS= read -r lb; do
    [ -n "$lb" ] || continue
    kp="$(priority_family_of "$lb")" || continue
    list_has "$pairs" "$kp" && continue
    pairs="${pairs}${kp}
"
  done <<EOF
$1
EOF
  [ -n "$pairs" ] || return 1
  while IFS= read -r kp; do
    [ -n "$kp" ] || continue
    key="${kp%%"$ALIAS_RS"*}"
    list_has "$seen_key" "$key" && continue
    seen_key="${seen_key}${key}
"
    n=0
    while IFS= read -r kp2; do
      [ -n "$kp2" ] || continue
      [ "${kp2%%"$ALIAS_RS"*}" = "$key" ] && n=$((n + 1))
    done <<EOF
$pairs
EOF
    # 過半は**正本の水準数から導く**（軸別表の水準が増減しても追随する。閾値の定数を
    # 持たない）。正本が 4 水準なら 3 水準以上が要る — 2 水準では `effort-high` /
    # `effort-low` のような別の順序軸と区別できない。
    if [ $((n * 2)) -gt "$PRIORITY_LEVEL_COUNT" ]; then
      families=$((families + 1))
      best="$key"
    fi
  done <<EOF
$pairs
EOF
  [ "$families" -eq 1 ] || return 1
  PRIORITY_ALIAS_FAMILY="$best"
  return 0
}

is_priority_label() { # <name>
  [ -n "$1" ] || return 1
  list_has "$PRIORITY_NAMES" "$1" && return 0
  if [ -n "$PRIORITY_PREFIX" ]; then
    case "$1" in
      "$PRIORITY_PREFIX"?*) return 0 ;;
    esac
  fi
  # 別命名は、対象リポジトリで系統の実在を確かめたときだけ材料にする（4c）。
  # 検出したファミリの所属だけを優先度として読む — 水準語で終わるというだけで採ると、
  # 無関係なラベルが優先度を充足し（種別の欠落で誤ブロック）、あるいは優先度を要求した
  # まま別軸のラベルで満たされる（両方向の実測あり）。
  if [ "$PRIORITY_ALIAS_ACTIVE" -eq 1 ] && [ -n "$PRIORITY_ALIAS_FAMILY" ]; then
    local _kp
    _kp="$(priority_family_of "$1")" || return 1
    [ "${_kp%%"$ALIAS_RS"*}" = "$PRIORITY_ALIAS_FAMILY" ] && return 0
  fi
  return 1
}

# 種別は許可名簿を持たない: 他の 3 軸・follow-up・否定名簿の**いずれでもない**なら
# 種別とみなす。引用符を含むトークンはトークン化に失敗した断片なので候補にしない
# （空白を含むだけのトークンは `good first issue` のような正規のラベル名なので除かない）。
is_type_label() { # <name>
  [ -n "$1" ] || return 1
  case "$1" in
    *[\"\']*) return 1 ;;
  esac
  is_priority_label "$1" && return 1
  list_has "$VERSIONING_NAMES" "$1" && return 1
  list_has "$URGENCY_NAMES" "$1" && return 1
  list_has "$NON_TYPE_DEFAULTS" "$1" && return 1
  [ -n "$FOLLOWUP_NAME" ] && [ "$1" = "$FOLLOWUP_NAME" ] && return 1
  return 0
}

# 与えられたラベルの走査は 2 度回りうる（別命名を検出したら材料が変わるため）。
# 毎回 0 から数え直す（前回の充足を持ち越すと、別命名の優先度ラベルが種別として
# 立てた has_type が再走査後も残り、AC「優先度ラベルは種別として充足しない」が緑のまま
# 通ってしまう）。
has_type=0
has_priority=0
scan_given_labels() {
  has_type=0
  has_priority=0
  local lb
  while IFS= read -r lb; do
    [ -n "$lb" ] || continue
    is_priority_label "$lb" && has_priority=1
    is_type_label "$lb" && has_type=1
  done <<EOF
$given_labels
EOF
}
scan_given_labels

# 種別と優先度が揃っていれば止める系統が無いので、ラベル一覧を照会せずに通す（`follow-up` の有無は
# 見ない。ヘッダの B。Issue `#3279`）。ここで揃うのは、指定したラベルだけで種別と優先度を見分けられた
# 回に限る。別命名の優先度（`P1-High` など）は一覧を照会して detect_priority_alias で見分けてから、
# 下の 2 回目の判定で通す（MCP 経路では照会に失敗した回の通知もそこで出る）。
if [ "$has_type" -eq 1 ] && [ "$has_priority" -eq 1 ]; then
  exit 0
fi

# ---- 5) 対象リポジトリのラベル実在確認（信用できなければ止めない）-------------
LABEL_LIMIT=200
command -v gh >/dev/null 2>&1 \
  || mcp_skip "gh が PATH に無いため、${repo_arg} への issue_write（method: create）の labels に種別 / 優先度があるかを、対象リポジトリのラベル一覧と照合せずに通しました。"
label_list_failed="gh label list が失敗した（認証切れ・オフライン・リポジトリが見つからない）ため、${repo_arg} への issue_write（method: create）の labels を対象リポジトリのラベル一覧と照合せずに通しました。"
# gh は応答が無いと返らない。フックの枠（10 秒）で切られると、理由を出せないうえに gh のプロセスも残るので、枠より前に
# 自分で打ち切る（Issue `#3412`）。この 2 つの理由は、待たせたうえに検査もしていないので Bash 経路でも出して通す。
LABEL_LIMIT_SEC=5
late_skip() { # <理由>
  [ "$GUARD_ROUTE" = "mcp" ] && mcp_skip "$1"
  jq -n --arg m "ℹ️ ff-dev-toolkit guard（起票ラベル契約）: $1" \
    '{systemMessage: $m, hookSpecificOutput: {hookEventName: "PreToolUse", additionalContext: $m}}' 2>/dev/null
  exit 0
}
label_unchecked="${repo_arg:-現在のリポジトリ} への起票に種別 / 優先度のラベルがあるかを、ラベル一覧と照合せずに通しました。"
# shellcheck source=../scripts/lib/bounded-run.sh
if ! . "${BASH_SOURCE[0]%/*}/../scripts/lib/bounded-run.sh" 2>/dev/null || [ "$(type -t ff_run_bounded)" != "function" ]; then
  late_skip "時間の上限を掛ける部品 scripts/lib/bounded-run.sh を読めないため、${label_unchecked}"
fi
label_rc=0
if [ -n "$repo_arg" ]; then
  repo_labels="$(ff_run_bounded "$LABEL_LIMIT_SEC" gh label list --repo "$repo_arg" --limit "$LABEL_LIMIT" --json name --jq '.[].name' 2>/dev/null)" || label_rc=$?
else
  repo_labels="$(cd "$CWD" 2>/dev/null && ff_run_bounded "$LABEL_LIMIT_SEC" gh label list --limit "$LABEL_LIMIT" --json name --jq '.[].name' 2>/dev/null)" || label_rc=$?
fi
case "$label_rc" in
  0) ;;
  142) late_skip "gh label list の応答が時間の上限（${LABEL_LIMIT_SEC} 秒）までに返らなかったため、${label_unchecked}" ;;
  127) late_skip "時間の上限を掛ける手段（perl / timeout / gtimeout）が無いか、gh を起動できないため、${label_unchecked}" ;;
  *) mcp_skip "$label_list_failed" ;;
esac
# 空の出力（1 件も無いリポジトリと絞り込み不発を区別できない）と上限到達
# （その先にあるラベルの不在を主張できない）は「照会失敗」として扱う。
#
# **空の行は冗長な二重防御**: この行を削っても後段で `*_available` が全部 0 になり
# 結果は一致する（単独変異で suite は緑のまま = 振る舞いでは検出できない）。それでも
# 残すのは、両 SKILL.md が「失敗 / 空 / 上限到達」の 3 条件を並べて定めており、
# コード側でも 3 条件を並べて書いておかないと後段の実装を変えたときに「空」の扱いだけ
# 静かに落ちるため。suite の当該ラベルも「回帰の針ではない」と明記してある。
[ -n "$repo_labels" ] || mcp_skip "gh label list の出力が空だった（ラベルが 1 件も無い・絞り込みが効かない）ため、${repo_arg} への issue_write（method: create）の labels を対象リポジトリのラベル一覧と照合せずに通しました。"
label_count="$(printf '%s\n' "$repo_labels" | grep -c '' 2>/dev/null)" || mcp_skip "$label_list_failed"
[ "$label_count" -lt "$LABEL_LIMIT" ] || mcp_skip "対象リポジトリ ${repo_arg} のラベルが取得上限（${LABEL_LIMIT} 件）に達し、一覧の全体を確認できないため、issue_write（method: create）の labels を照合せずに通しました。"

priority_available=0
type_available=0
type_example=""
priority_example=""
scan_repo_labels() {
  priority_available=0
  type_available=0
  type_example=""
  priority_example=""
  local lb
  while IFS= read -r lb; do
    [ -n "$lb" ] || continue
    if is_priority_label "$lb"; then
      priority_available=1
      [ -n "$priority_example" ] || priority_example="$lb"
    elif is_type_label "$lb"; then
      type_available=1
      [ -n "$type_example" ] || type_example="$lb"
    fi
  done <<EOF
$repo_labels
EOF
}
scan_repo_labels

# ---- 5b) 別命名の優先度系統を材料に加える（4c）--------------------------------
# 正本の綴りの優先度ラベルが対象リポジトリに 1 件も無いときだけ探す。見つかったら
# 両方の走査を**やり直す**: 与えられたラベル側では別命名が優先度として充足し、同時に
# 種別としては充足しなくなる（従来は優先度ラベルが種別を満たしてしまっていた）。
if [ "$priority_available" -eq 0 ] && detect_priority_alias "$repo_labels"; then
  PRIORITY_ALIAS_ACTIVE=1
  scan_repo_labels
  scan_given_labels
  if [ "$has_type" -eq 1 ] && [ "$has_priority" -eq 1 ]; then
    exit 0
  fi
fi

missing=""
add_missing() { missing="${missing:+$missing / }$1"; }
[ "$has_type" -eq 0 ] && [ "$type_available" -eq 1 ] && add_missing "種別（例: ${type_example}）"
[ "$has_priority" -eq 0 ] && [ "$priority_available" -eq 1 ] && add_missing "優先度（例: ${priority_example}）"

# ラベルの渡し方と抜け道の案内だけが経路で違う（MCP の呼び出しにはコマンド先頭の環境代入を付けられない）
if [ "$GUARD_ROUTE" = "mcp" ]; then
  label_target="GitHub MCP の issue_write（method: create）に渡す labels "
  add_line="2) 上の系統を labels へ足す（対象リポジトリで実在を確認済みの例を上に添えています）"
  skip_line="3) 意図的にラベル無しで起票する場合は、gh で FF_ISSUE_LABEL_ACK=1 gh issue create ... を実行する（その 1 回だけ通る）。gh を使えないなら hook の環境変数 FF_DEV_TOOLKIT_SKIP=issue-label を設定して再起動してから再実行する（GitHub MCP の呼び出しにはコマンド先頭の環境代入を付けられないため。この変数はガードの無効化そのもので、セッションの間 Bash 経路の gh issue create も含めて止まるので、済んだら外して再起動する）"
else
  label_target="gh issue create に付ける --label "
  add_line="2) 上の系統を --label で足す（対象リポジトリで実在を確認済みの例を上に添えています）"
  skip_line="3) 意図的にラベル無しで起票する場合は FF_ISSUE_LABEL_ACK=1 を先頭に置いて再実行する（その 1 回だけ通る）"
fi

if [ -n "$missing" ]; then
  reason="⚠️ ff-dev-toolkit guard（起票ラベル契約・警告）: ${label_target}に、次の系統が見つかりません: ${missing}
無ラベルの Issue は backlog 一覧で種別も優先度も読めず、「今どれを拾うべきか」を Issue を 1 件ずつ開かないと判断できなくなります。次のいずれかで再実行してください:
  1) 起票スキル経由にする（PR レビュー・実装から派生した発見なら /out-of-scope-issue、着手前の起票なら /create-issue。どちらも実在確認のうえラベルを付けます）
  ${add_line}
  ${skip_line}
このガード自体を止める場合は環境変数 FF_DEV_TOOLKIT_SKIP=issue-label を設定します。"
  jq -n --arg reason "$reason" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}' 2>/dev/null
  exit 0
fi

# 欠けた系統が対象リポジトリに実在しない（要求できない）起票は通す。follow-up の欠落は案内しない（ヘッダの B）。
exit 0
