#!/usr/bin/env bash
# ────────────────────────────────────────────────────────────
# multi-review.sh — Multi-CLI Review Orchestrator (wrapper)
# ────────────────────────────────────────────────────────────
# Backward-compatible wrapper that delegates to multi-agent.sh
# with --task review.
#
# All options are passed through to multi-agent.sh, except --route below,
# which this wrapper owns. One positive integer positional argument is a PR
# number: multi-agent.sh resolves its base with gh (see multi-agent.sh --help).
# Any other extra argument stays an unknown option.
#
# --route fast|full|none   変更クラス別のレーン数（`scripts/review-route.sh` の REVIEW_ROUTE を
#                          そのまま渡す）。レーン構成を明示するので、既定の pair・利用者設定の
#                          レビュアー（review.main / review.sub / cross_review）に依らず同じ実計画になる:
#                          fast = Codex 1 レーンだけ（`--mode cross-model --cli codex-cli
#                          --perspective comprehensive-review`。Claude の観点は起動しない）/
#                          full = 5 レーン（主 claude-code の code-review / error-handler-hunt /
#                          test-analysis / comment-analysis + 副 codex-cli の comprehensive-review。
#                          `--mode pair` と MULTI_AGENT_REVIEW_MAIN / _SUB / MULTI_AGENT_CROSS_REVIEW を
#                          この起動に限って指定する）/ none = ホストの判定に任せる（渡された引数どおり）。
#                          省略は none と同じ。fast / full とレーン構成を決める `--mode` / `--cli` /
#                          `--perspective` / `--exclude-cli` / `--exclude-perspective` の併用は exit 2
#                          （fast は `--delegate-to-host` / `=<cli>` も exit 2 — fast はレーン構成を codex-cli の comprehensive-review に固定し、委譲フラグとは併用しない。`=codex-cli` も拒否する）。
#                          full に `--delegate-to-host=<cli>`（codex-cli / grok-cli / antigravity-cli）を添えると主が
#                          ホストのレーンになり、主の 4 観点をホストのサブエージェントで走らせる。
#                          副は codex-cli（ホストが Codex なら claude-code、無ければ grok-cli）（Issue `#2118`）。
#                          full は変更規模の経路で、主担当を切り替える指示ではない。委譲なしの full で主レーンが
#                          セッションのホストと違う回は、ネイティブ未実施と推奨手順を計画の直後（dry-run も、計画を組めない回も同じ）に
#                          stderr へ出す（計画と終了コードは変えない。Issue `#3427`）。
#                          拒否は何も起動しないので、前の実行の結果を読まないよう注記を stderr に添える。
# 巡回の上限:              exec 先の multi-agent.sh の review 本体が数える（exit 4。正本は
#                          tests/lib/review-round-counter.sh のヘッダ）。利用者が続行を選んだ 1 巡だけ通すのは
#                          `FF_REVIEW_ROUND_ACK=1 bash …/multi-review.sh …`、無効化は
#                          `FF_REVIEW_ROUND_LIMIT=0`（pre-push のゲートのように fix ループの巡では
#                          ない起動）。
#
# For new usage, prefer: bash scripts/multi-agent.sh --task review
#
# See: bash scripts/multi-agent.sh --help
# ────────────────────────────────────────────────────────────

set -euo pipefail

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
ff_assert_script_plugin_root "${BASH_SOURCE[0]}" || exit 2
# ff-dev-toolkit-script-root-guard:end

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Display only: never execute or source saved invocation text. Capture before --route is consumed.
review_invocation_quote() {
  local s="$1" sq="'" esc="'\\''"
  if [[ -n "$s" && "$s" != *[!A-Za-z0-9._/:=@%+-]* ]]; then printf '%s' "$s"
  else printf "'%s'" "${s//$sq/$esc}"; fi
}
REVIEW_INVOCATION="bash $(review_invocation_quote "$0")"
for invocation_arg in "$@"; do
  REVIEW_INVOCATION="${REVIEW_INVOCATION} $(review_invocation_quote "$invocation_arg")"
done
ROUTE=""
ARCHIVE_OPERATION=false
EXTRACT_OPERATION=""
ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --)
      while [ $# -gt 0 ]; do
        ARGS+=("$1"); shift
      done
      break
      ;;
    --route)
      [ $# -ge 2 ] || { echo "ERROR: --route requires fast|full|none" >&2; exit 2; }
      ROUTE="$2"
      shift 2
      ;;
    --route=*) ROUTE="${1#--route=}"; shift ;;
    --invocation-display|--wrapper-route|--task|--description|--github-input \
      |--config|--mode|--strategy|--cli|--exclude-cli|--perspective \
      |--exclude-perspective|--require-prior-review|--continue-review \
      |--output-dir|--base|--set-reviewers|--timeout)
      ARGS+=("$1"); shift
      if [ $# -gt 0 ]; then
        ARGS+=("$1"); shift
      fi
      ;;
    --archive-only|--archive-only=*) ARCHIVE_OPERATION=true; ARGS+=("$1"); shift ;;
    --extract-subagent-response|--extract-subagent-response=*)
      [[ -n "$EXTRACT_OPERATION" ]] || EXTRACT_OPERATION="--extract-subagent-response"
      ARGS+=("$1"); shift ;;
    --output-file|--output-file=*)
      [[ -n "$EXTRACT_OPERATION" ]] || EXTRACT_OPERATION="--output-file"
      ARGS+=("$1"); shift ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
# 拒否は 1 タスクも起動しない。.review-results/ に前の実行の結果（Status: complete と当時の verdict）が
# 残っていると、それを今回の結果として読み違える（OBS-350）。拒否のたびに同じ注記を添え、レーン指定を
# 拒否した回だけ部分再検証の形も示す（委譲の併用を拒否した回はレーンを絞る場面ではない）
route_archive_advice() {
  local cmd="bash $(review_invocation_quote "$0") --route $(review_invocation_quote "$ROUTE")" a expect=''
  local recovery_config="${MULTI_AGENT_CONFIG:-}" recovery_base="${MULTI_AGENT_BASE_BRANCH:-}" recovery_output=''
  local config_given=false base_given=false output_given=false
  [[ -z "$recovery_config" ]] || config_given=true
  [[ -z "$recovery_base" ]] || base_given=true
  # Materialize temporary env inputs because the displayed command is a new invocation.
  # Last explicit CLI value wins, just as in multi-agent.sh's parser.
  for a in ${ARGS[@]+"${ARGS[@]}"}; do
    if [[ -n "$expect" ]]; then
      case "$expect" in
        --base) recovery_base="$a"; base_given=true ;;
        --config) recovery_config="$a"; config_given=true ;;
        --output-dir) recovery_output="$a"; output_given=true ;;
      esac
      expect=''; continue
    fi
    case "$a" in --base|--output-dir|--config) expect="$a" ;; esac
  done
  [[ "$config_given" != true ]] || cmd="${cmd} --config $(review_invocation_quote "$recovery_config")"
  [[ "$output_given" != true ]] || cmd="${cmd} --output-dir $(review_invocation_quote "$recovery_output")"
  local clear_cmd="$cmd"
  [[ "$base_given" != true ]] || clear_cmd="${clear_cmd} --base $(review_invocation_quote "$recovery_base")"
  echo "  Cold/clear output only — archive without reviewers:" >&2
  echo "         ${clear_cmd} --archive-only" >&2
  echo "  Critical recovery template — replace both placeholders with confirmed values before execution:" >&2
  echo "         ${cmd} --base '<confirmed-previous-base>' --archive-only='<confirmed-previous-branch>'" >&2
  echo "  Same-branch Critical must carry forward; pending/unknown state stops." >&2
  echo "  Then use --route fast without --fresh or delegation." >&2
}

route_reject() { # <ERROR 行の本文> [lanes]
  echo "ERROR: $1" >&2
  echo "  nothing was run — any files under .review-results/ are from a previous run; do not read them as this run's." >&2
  if [ "${2:-}" = lanes ]; then
    echo "  For a partial re-check of specific lanes, use: --route none --cli <CLI> --perspective <name>" >&2
  fi
  if [[ "$ROUTE" == fast && "$1" == *--delegate-to-host* ]]; then route_archive_advice; fi
  exit 2
}
route_rejects_lane_args() { # <route> <拒否する追加の引数...>
  local route="$1" a x
  shift
  for a in ${ARGS[@]+"${ARGS[@]}"}; do
    case "$a" in
      --mode | --mode=* | --cli | --cli=* | --perspective | --perspective=* | --exclude-cli | --exclude-cli=* \
        | --exclude-perspective | --exclude-perspective=*)
        route_reject "--route ${route} decides the lanes itself; drop ${a} (or use --route none)" lanes
        ;;
    esac
    for x in "$@"; do
      if [ "$a" = "$x" ]; then
        route_reject "--route ${route} cannot be combined with ${a}"
      fi
    done
  done
}
case "$ROUTE" in
  '' | none) : ;;
  fast)
    [[ -z "$EXTRACT_OPERATION" ]] || route_reject "--route ${ROUTE} cannot be combined with ${EXTRACT_OPERATION}"
    route_rejects_lane_args fast --delegate-to-host --delegate-to-host=claude-code --delegate-to-host=codex-cli --delegate-to-host=grok-cli --delegate-to-host=antigravity-cli --allow-html-entities
    if [[ "$ARCHIVE_OPERATION" != true ]]; then
    ARGS+=(--mode cross-model --cli codex-cli --perspective comprehensive-review)
    echo "ℹ️  --route fast: Codex 1 lane only (--mode cross-model --cli codex-cli --perspective comprehensive-review)" >&2
    fi
    ;;
  full)
    [[ -z "$EXTRACT_OPERATION" ]] || route_reject "--route ${ROUTE} cannot be combined with ${EXTRACT_OPERATION}"
    route_rejects_lane_args full
    # 主レーンはホスト自身のモデル。`--delegate-to-host=<cli>`（codex-cli / grok-cli /
    # antigravity-cli）を渡すと主がそのレーンになり、主の 4 観点をホストのサブエージェントで
    # 走らせる（claude が無い環境でも full を組める）。副は主と違うモデルにする（Issue `#2118`）
    if [[ "$ARCHIVE_OPERATION" != true ]]; then
    full_main=claude-code
    for a in ${ARGS[@]+"${ARGS[@]}"}; do
      case "$a" in
        --delegate-to-host=*) full_main="${a#--delegate-to-host=}" ;;
      esac
    done
    # 副はホストと違うモデル。既定は codex-cli、ホストが Codex なら claude（導入済みなら）か grok
    full_sub=codex-cli
    if [ "$full_main" = codex-cli ]; then
      if command -v claude >/dev/null 2>&1; then full_sub=claude-code; else full_sub=grok-cli; fi
    fi
    ARGS+=(--mode pair --perspective comprehensive-review --perspective code-review --perspective error-handler-hunt
      --perspective test-analysis --perspective comment-analysis)
    export MULTI_AGENT_REVIEW_MAIN="$full_main" MULTI_AGENT_REVIEW_SUB="$full_sub" MULTI_AGENT_CROSS_REVIEW=auto
    echo "ℹ️  --route full: 5 lanes (${full_main}: code-review / error-handler-hunt / test-analysis / comment-analysis + ${full_sub}: comprehensive-review)" >&2
    fi
    ;;
  *) echo "ERROR: --route must be fast|full|none (got: ${ROUTE})" >&2; exit 2 ;;
esac

# AC is injected by multi-agent, next to a non-empty --description when one is given.
# `--description ''` turns the acquisition off; review_ac_enabled decides that, not this
# wrapper. Help, list, archive and dry-run do not fetch either.
review_ac_auto=true
review_ac_skip_value=false
for review_ac_arg in ${ARGS[@]+"${ARGS[@]}"}; do
  if [[ "$review_ac_skip_value" == true ]]; then
    review_ac_skip_value=false
    continue
  fi
  case "$review_ac_arg" in
    --dry-run|--help|-h|--list-perspectives|--print-reviewers|--archive-only|--archive-only=*|--set-reviewers|--extract-subagent-response|--extract-subagent-response=*|--output-file|--output-file=*)
      review_ac_auto=false
      case "$review_ac_arg" in
        --set-reviewers|--extract-subagent-response|--output-file) review_ac_skip_value=true ;;
      esac
      ;;
    --description|--base|--output-dir|--config|--timeout|--cli|--perspective|--exclude-cli|--exclude-perspective|--mode|--strategy|--require-prior-review|--continue-review|--github-input)
      review_ac_skip_value=true
      ;;
  esac
done
unset review_ac_arg review_ac_skip_value
if [[ "$review_ac_auto" == true ]]; then
  # 先頭に置く。末尾だと、値を書き忘れた `--description` がこのフラグを説明文として飲み込む。
  ARGS=(--review-ac-auto ${ARGS[@]+"${ARGS[@]}"})
fi
unset review_ac_auto

exec bash "$SCRIPT_DIR/multi-agent.sh" --task review ${ARGS[@]+"${ARGS[@]}"} \
  --wrapper-route "${ROUTE:-none}" --invocation-display "$REVIEW_INVOCATION"
