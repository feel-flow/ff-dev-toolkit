#!/usr/bin/env bash
# ============================================================================
# workflow-doctor.sh — 導入先の入口規範がスキルの判定順と矛盾していないかを検査する
# ============================================================================
#
# 導入先の 1 つで、`/out-of-scope-issue` の YAGNI ゲートと束ねの設計が
# 導入先の CLAUDE.md（「別 Issue 化を口にした時点で必ず起票」）・グローバル CLAUDE.md（「issue化必須」）・
# Stop hook（deferral 語 → `gh issue create` を要求）に上書きされ、open Issue が 95 件・2 日で 28 件起票まで
# 膨らんだ。スキルは「増やさない」設計なのに入口が「必ず増やす」と書かれている状態は、スキル側からは
# 見えない。本スクリプトはその前提を read-only で検査し、ずれを重大度つきで報告する。
#
# 同じ型の上書き（入口文書の旧規定がスキルの契約を上書きする）は判定順以外でも起きる — グローバル CLAUDE.md が
# 「Codex レビューを常に必須」と書き、そのリポジトリに無い `npm run code-review:codex` を指示していた（Issue `#2089`）。
# 入口文書の旧文言は「契約表」（scan_contract の 1 行 = 1 契約）で検査し、契約を足すときは行を足す。
#
# 検査（16 項目。7 は INFO のみ。番号は SKILL.md の表と同じ）:
#   1. 判定順の矛盾   — 入口文書（CLAUDE.md / AGENTS.md / .cursor/ / copilot-instructions / グローバル CLAUDE.md）
#                       に「発見 = 起票」の旧文言が無いこと（契約表の 1 行目）
#   2. 節の必須語     — AGENTS.md（未移行で不在のときのみ CLAUDE.md）の「## スコープ外」で始まる節に
#                       YAGNI と bundle が在ること（節が無ければ WARN）
#   3. hook の文言    — settings.json の Stop hook の command 文字列と、それが参照するスクリプトの reminder が
#                       検査 1 と同じ「発見 = 起票」の旧文言だけで YAGNI を持たない形になっていないこと
#   4. 起票の受け皿   — `bundle` ラベルの open Issue が在ること（無ければ統合先が無く新規へ落ちる）
#   5. ラベルの実在   — bundle / epic / follow-up / priority:* が在ること
#   6. 親無し Issue   — open Issue のうち parent が無く epic / bundle でもないものの件数
#   7. 環境変数       — RETROSPECTIVE_FILING（自動起票の既定を利用者が把握しているか）
#   8. Draft PR       — 入口文書に「Draft PR で作る」指示が無いこと（契約表。否定文は除外）
#   9. レビュー担当   — 入口文書が特定の CLI のレビューを常に必須にしていないこと（契約表）と、入口文書が
#                       指示するレビュー用 `npm run <script>` がこのリポジトリの package.json に実在すること
#  10. 入口の一本化・隠蔽 — AGENTS.md 単一入口の維持と、CLAUDE.md / .claude/CLAUDE.md / CLAUDE.local.md による
#                           AGENTS.md 隠蔽の検出（@AGENTS.md import 互換ブリッジは除外。CLAUDE.md と AGENTS.md が
#                           並存するときは YAGNI / bundle のパリティずれも可視化する）
#  11. Draft の実態   — 自分が author の open な Draft PR が残っていないこと（`knowledge:` の ACE PR は除く）
#  12. 長時間ゲートの表示 — Terminal 能力 available 時だけ、入口の background 固定規定を WARN（行単位）
#  13. 作業ツリーの行末 — 直下の .gitattributes に LF 固定の規則（eol=lf）が在るかと、`git ls-files --eol` で
#                       作業ツリーが w/crlf の追跡ファイルの件数（eol=crlf / -text を指定したものは数えない）。
#                       CRLF を意図した導入先を FAIL にしない（WARN / INFO）。git を読めない回は SKIP
#  14. レビューの決まり — 再レビューで直す範囲を限定した導入先でグローバルの一律修正指示を WARN
#  15. 巡回の実績 — --review-rounds を指定したときだけ v1 記録を読み取り集計する（Python 3.7 以上）
#  16. 担当の応答 — --probe-reviewer で指定した CLI にだけ問い合わせる（Python 3.7 以上）
#
# 4〜6 と 11 は gh を使う。`--offline` で飛ばす（結果は SKIP として数え、緑にはしない）。
# 13 は git の index と属性を読むだけで gh を使わないので、`--offline` でも回す。
#
# 最後に「提案」を出す: 検査中に実測したこのリポジトリの事実（package.json の scripts・同梱スクリプトの在処・
# PATH 上の CLI・Draft PR の番号など）から、`SUGGEST\t<番号>\t<提案>\t根拠: <実測>` 行を出す。根拠となる実測が
# 1 件も無ければ `SUGGEST\t-\t提案なし（根拠となる実測なし）` を明示する（空の提案節を緑に見せない）。
# SUGGEST は FAIL / WARN / SKIP に数えず、終了コードも変えない。適用はしない（read-only）。
# `--fix` は持たない（意図的）。CLAUDE.md の節を定型文へ置換する自動修正は、導入先の文脈（節の前後・
# 他節からの参照）を壊しうるので、置換案を FIXTEXT 行で印字し、適用は人が行う。
#
# 使い方:
#   workflow-doctor.sh [--root <dir>] [--global-claude <path>] [--settings <path>]... [--offline] [--repo OWNER/REPO]
#     --root           導入先リポジトリのルート（既定: cwd から git rev-parse --show-toplevel）
#     --global-claude  グローバル CLAUDE.md のパス（既定: $CLAUDE_CONFIG_DIR/CLAUDE.md、無ければ ~/.claude/CLAUDE.md）
#     --settings       Stop hook を読む settings.json（繰り返し可。既定: <root>/.claude/settings.json、<root>/.claude/settings.local.json、$CLAUDE_CONFIG_DIR/settings.json）
#     --offline        gh を使う検査（4〜6・11）を SKIP にする
#     --review-rounds  巡回の実績を表示（UTC、同一ブランチ内の同一 HEAD は 1 巡）
#     --probe-reviewer claude-code|codex-cli|grok-cli|antigravity-cli の 1 つ。課金の可能性あり。--offline なら SKIP
#     --repo           gh の対象（既定: origin から解決）
#     --terminal-capability available|unavailable|unknown（既定 unknown。呼出側が起動・再観測・対象 rc 取得を確認して渡す）
#
# 出力: 1 行 1 所見 `<LEVEL>\t<番号>\t<所見>`（LEVEL は FAIL / WARN / INFO / OK / SKIP）。FIXTEXT 行は置換案。
#       SUGGEST 行は提案（SUMMARY の直前にまとめて出す）。末尾に `SUMMARY fail=<n> warn=<n> skip=<n>`。
# 終了コード: 0 = FAIL 0 件 / 1 = FAIL あり / 2 = 対象を解決できない（検査不成立）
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

set -u
export LC_ALL=C

ROOT=""; GLOBAL_CLAUDE=""; OFFLINE=0; REPO=""; SETTINGS=(); GITHUB_INPUT=""; GITHUB_TMP=""; GITHUB_REPOSITORY=""
TERMINAL_CAPABILITY=unknown
REVIEW_ROUNDS=0
PROBE_REVIEWER=""
# 絶対パスの判定は共有の 1 関数（Windows の Git Bash ではドライブ文字の形も絶対。Issue `#2367`）。
# lib が無い回は関数が無いまま進み、`/` 始まりも含めて全パスを --root へ連結する。連結先は通常存在しないので、
# その hook は未検査の SKIP に倒れる（判定を誤って OK にはしない）。
# shellcheck source=lib/abs-path.sh
. "$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/lib/abs-path.sh" 2>/dev/null || true
need_value() { # $1 option, $2 remaining argc — 値なしで最終引数のとき `shift 2` が空振りして同じ分岐を回り続ける（レビューで実測）ので、先に止める
  [ "$2" -ge 2 ] || { echo "workflow-doctor: $1 には値が要ります" >&2; exit 2; }
}
while [ $# -gt 0 ]; do
  case "$1" in
    --root) need_value "$1" $#; ROOT="$2"; shift 2 ;;
    --global-claude) need_value "$1" $#; GLOBAL_CLAUDE="$2"; shift 2 ;;
    --settings) need_value "$1" $#; SETTINGS+=("$2"); shift 2 ;;
    --offline) OFFLINE=1; shift ;;
    --review-rounds) REVIEW_ROUNDS=1; shift ;;
    --probe-reviewer)
      need_value "$1" $#
      case "$2" in
        claude-code|codex-cli|grok-cli|antigravity-cli) PROBE_REVIEWER="$2" ;;
        *) echo "workflow-doctor: --probe-reviewer の対象外です" >&2; exit 2 ;;
      esac
      shift 2 ;;
    --github-input) need_value "$1" $#; [ -n "$2" ] || { echo "--github-input requires a non-empty index path" >&2; exit 2; }; GITHUB_INPUT="$2"; shift 2 ;;
    --repo) need_value "$1" $#; REPO="$2"; shift 2 ;;
    --terminal-capability)
      need_value "$1" $#
      case "$2" in available|unavailable|unknown) TERMINAL_CAPABILITY="$2" ;;
        *) echo "workflow-doctor: --terminal-capability は available|unavailable|unknown のいずれかです" >&2; exit 2 ;;
      esac
      shift 2 ;;
    -h|--help) awk 'NR >= 2 && /^# ff-dev-toolkit-script-root-guard:st[a]rt$/ { exit } NR >= 2 { print }' "$0"; exit 0 ;;   # marker 文字列を分割して書く（marker 件数の検査に当てない）
    *) echo "workflow-doctor: 不明な引数: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$ROOT" ]; then
  ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$ROOT" ] || [ ! -d "$ROOT" ]; then
  echo "workflow-doctor: 導入先のルートを解決できません（--root を指定してください）" >&2
  exit 2
fi
CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
[ -n "$GLOBAL_CLAUDE" ] || GLOBAL_CLAUDE="$CONFIG_DIR/CLAUDE.md"
if [ ${#SETTINGS[@]} -eq 0 ]; then
  # 配布文書（ai-tools-integration.md）が settings.local.json への hook 配置も案内しているので既定対象に含める
  SETTINGS=("$ROOT/.claude/settings.json" "$ROOT/.claude/settings.local.json" "$CONFIG_DIR/settings.json")
fi

FAIL=0; WARN=0; SKIP=0
# 検査 4・6 の結果（提案の組み立てに使う。gh を使わない回は未計測のまま）
BUNDLE_OPEN=""; ORPHAN_COUNT=0
emit() { # level no message
  printf '%s\t%s\t%s\n' "$1" "$2" "$3"
  case "$1" in FAIL) FAIL=$((FAIL + 1)) ;; WARN) WARN=$((WARN + 1)) ;; SKIP) SKIP=$((SKIP + 1)) ;; esac
}
# 提案は検査の途中で積み、SUMMARY の直前にまとめて出す（所見の行と混ぜない）。根拠は実測した事実だけを書く
SUGGESTIONS=""
suggest() { # no proposal evidence
  SUGGESTIONS="${SUGGESTIONS}$(printf 'SUGGEST\t%s\t%s\t根拠: %s' "$1" "$2" "$3")
"
}

# ---- 1. 判定順の矛盾（旧文言） --------------------------------------------------
# 文字クラスは使わない（BSD grep は C ロケールで多バイトの [^。] を解釈できず一致 0 件 = fail-open。
# 導入先で実測）。固定文字列と .* だけで書く。
OLD_PATTERN='issue化必須|必ず起票|口にした時点で.*起票|即 Issue 起票|即起票|即座に GitHub Issue を作成|即座にGitHub Issueを作成|即座に Issue を作成|即座にIssueを作成|即座に GitHub Issue を起票|即座にGitHub Issueを起票|即座に Issue を起票|即座にIssueを起票|Issue化して即続行|Issue 化して即続行|と言ったら即座に.*起票|口にした/書いた時点.*起票'
targets=()
for f in AGENTS.md CLAUDE.md .claude/CLAUDE.md CLAUDE.local.md .github/copilot-instructions.md; do
  [ -f "$ROOT/$f" ] && targets+=("$ROOT/$f")
done
if [ -d "$ROOT/.cursor" ]; then
  while IFS= read -r f; do targets+=("$f"); done < <(find "$ROOT/.cursor" -type f \( -name '*.md' -o -name '*.mdc' \) | sort)
fi
[ -f "$GLOBAL_CLAUDE" ] && targets+=("$GLOBAL_CLAUDE")

# 契約表の 1 行を検査する。旧文言（pattern）に当たる行から、否定・廃止を述べる行（exempt。空なら除外しない）を
# 落として FAIL にする。行を名指しする書式（path:line:本文）と grep の rc≥2 を FAIL にする扱いは全契約で共通。
# require / exempt は**本文だけ**に当てる。`grep -H` の「path:line:本文」へ当てると、パスに語が含まれる
# だけで一致する（fixture のディレクトリ名 review-cond が require の review に当たって誤検出した — 実測）。
# strip は「行の一部だけが旧文言に見える注記」を本文から取り除いてから pattern を当て直す。exempt は行全体を
# 落とすので、注記を exempt にすると同じ行の本物の旧文言まで隠れる（レビューで実測）。strip は注記の部分だけを消す。
scan_contract() { # no pattern exempt label fixtext [require] [strip] [severity]
  local no="$1" pattern="$2" exempt="$3" label="$4" fixtext="$5" require="${6:-}" strip="${7:-}" severity="${8:-FAIL}" hits="" out rc f l text stripped
  if [ ${#targets[@]} -eq 0 ]; then
    # 同じ 1 つの事実を契約の数だけ WARN にしない（件数が水増しされる）。WARN は検査 1 の 1 件だけ
    if [ "$no" = 1 ]; then
      emit WARN "$no" "入口文書が 1 つも無い（CLAUDE.md / AGENTS.md / .cursor/ / copilot-instructions / グローバル CLAUDE.md）"
    else
      emit INFO "$no" "入口文書が無いため未検査（検査 1 の WARN を参照）"
    fi
    return
  fi
  for f in "${targets[@]}"; do
    out="$(grep -niE "$pattern" "$f" 2>&1)"; rc=$?
    if [ "$rc" -ge 2 ]; then
      emit FAIL "$no" "grep が失敗した（rc=${rc}）: $(printf '%s' "$out" | head -1)"
      return
    fi
    [ "$rc" -eq 0 ] || continue
    while IFS= read -r l; do
      [ -n "$l" ] || continue
      text="${l#*:}"
      # sed が失敗した行は注記を消さずに元の本文で判定する（空文字列にして黙って落とさない）
      if [ -n "$strip" ] && stripped="$(printf '%s\n' "$text" | sed -E "s/${strip}//g")"; then
        text="$stripped"
        grep -qiE "$pattern" <<<"$text"; rc=$?
        if [ "$rc" -ge 2 ]; then
          emit FAIL "$no" "grep が失敗した（再照合 rc=${rc}）: ${f}"
          return
        fi
        [ "$rc" -eq 0 ] || continue
      fi
      # require は「同じ行にこの語も在ること」（1 つの ERE で語順の組み合わせを書かずに連言を表す）
      if [ -n "$require" ]; then
        grep -qiE "$require" <<<"$text"; rc=$?
        if [ "$rc" -ge 2 ]; then
          emit FAIL "$no" "grep が失敗した（必須語 rc=${rc}）: ${f}"
          return
        fi
        [ "$rc" -eq 0 ] || continue
      fi
      if [ -n "$exempt" ]; then
        grep -qiE "$exempt" <<<"$text"; rc=$?
        if [ "$rc" -ge 2 ]; then
          emit FAIL "$no" "grep が失敗した（除外語 rc=${rc}）: ${f}"
          return
        fi
        [ "$rc" -eq 0 ] && continue
      fi
      hits="${hits}${f}:${l}
"
    done <<EOF
$out
EOF
  done
  if [ -n "$hits" ]; then
    while IFS= read -r line; do
      [ -n "$line" ] && emit "$severity" "$no" "${label}: ${line}"
    done <<EOF
$hits
EOF
    printf 'FIXTEXT\t%s\t%s\n' "$no" "$fixtext"
  else
    emit OK "$no" "旧文言 0 件（対象 ${#targets[@]} ファイル）"
  fi
}

scan_contract 1 "$OLD_PATTERN" "" "「発見 = 起票」の旧文言" \
  "判定順を YAGNI → 同 PR インライン → 既存 bundle へ追記 → bundle 単位で新規 の 4 段へ書き換える（正本: docs-template/05-operations/deployment/git-workflow.md「bundle（子を全件 1 PR で束ねる着手単位）」と out-of-scope-issue §1.2〜§3.1）"

# ---- 2. 節の必須語 ---------------------------------------------------------------
# 正本入口は AGENTS.md。未移行リポジトリで CLAUDE.md のみ在る場合は CLAUDE.md を暫定検査する
# （AGENTS.md 不在の警告・/init-agents-md 提案は検査 10 が担当し、1 つの事実を二重計上しない）。
entry_doc=""
entry_name=""
if [ -f "$ROOT/AGENTS.md" ]; then
  entry_doc="$ROOT/AGENTS.md"
  entry_name="AGENTS.md"
elif [ -f "$ROOT/CLAUDE.md" ]; then
  entry_doc="$ROOT/CLAUDE.md"
  entry_name="CLAUDE.md"
fi
if [ -n "$entry_doc" ]; then
  section="$(awk '/^## / && flag{exit} /^## スコープ外/{flag=1} flag{print}' "$entry_doc")"
  if [ -z "$section" ]; then
    emit WARN 2 "${entry_name} に「## スコープ外」で始まる節が無い（判定順を書く場所が無い。4 段の定型文を置く）"
  else
    for word in YAGNI bundle; do
      if grep -q "$word" <<<"$section"; then
        emit OK 2 "「スコープ外」節に ${word} あり（${entry_name}）"
      else
        emit FAIL 2 "「スコープ外」節に ${word} が無い（${entry_name}: 判定順が YAGNI 先行・bundle 既定から外れている）"
      fi
    done
  fi
else
  emit WARN 2 "AGENTS.md が無い（--root の取り違えか、未導入。/init-agents-md で作成する）"
fi

# ---- 3. hook の文言 --------------------------------------------------------------
# inline の command 文字列とスクリプト本文で**同じ判定**を使う（配置方法で結果が変わらないように 1 関数に集約）。
#   0 = 旧文言なし / 1 = 「発見 = 起票」の旧文言があり YAGNI を持たない / 2 = STEP3 が gh issue create で即起票のままで bundle への追記が無い
judge_reminder() { # $1 text
  local t="$1"
  if grep -qiE "$OLD_PATTERN" <<<"$t" && ! grep -q 'YAGNI' <<<"$t"; then return 1; fi
  if grep -q 'gh issue create で即起票' <<<"$t" && ! grep -q 'bundle' <<<"$t"; then return 2; fi
  return 0
}
hook_checked=0
for s in "${SETTINGS[@]}"; do
  [ -f "$s" ] || continue
  if ! command -v jq >/dev/null 2>&1; then
    emit SKIP 3 "jq が無いため settings.json（${s}）の Stop hook を読めない"
    continue
  fi
  # jq の失敗（settings.json が壊れている等）を「設定は無い」に畳まない — 旧 reminder が実在しても INFO で通る fail-open になる
  cmds="$(jq -r '.hooks.Stop[]?.hooks[]?.command // empty' "$s" 2>&1)"; jq_rc=$?
  if [ "$jq_rc" -ne 0 ]; then
    emit FAIL 3 "settings.json（${s}）を解釈できない（jq rc=${jq_rc}）: $(printf '%s' "$cmds" | head -1)"
    continue
  fi
  while IFS= read -r cmd; do
    [ -n "$cmd" ] || continue
    # inline のコマンド文字列そのものにも同じ判定を当てる（スクリプトを経由しない reminder を取りこぼさない）
    judge_reminder "$cmd"; jr=$?
    if [ "$jr" -ne 0 ]; then
      case "$jr" in
        1) emit FAIL 3 "Stop hook の command 文字列に「発見 = 起票」の旧文言: $(printf '%s' "$cmd" | cut -c1-120)" ;;
        2) emit FAIL 3 "Stop hook の command 文字列が STEP3 = gh issue create で即起票 のまま（既存 bundle への追記が無い）: $(printf '%s' "$cmd" | cut -c1-120)" ;;
      esac
      hook_checked=$((hook_checked + 1))
      continue
    fi
    # command 文字列から実在するパス片を全部拾う（"python3 \"$HOME/.claude/hooks/x.py\"" 形。2 本目以降も見る）
    paths="$(printf '%s' "$cmd" | grep -oE '[^" ]+\.(py|sh|mjs|js)')"
    [ -n "$paths" ] || continue
    while IFS= read -r path; do
      [ -n "$path" ] || continue
      path="${path/\$\{HOME\}/$HOME}"; path="${path/\$HOME/$HOME}"; path="${path/#\~/$HOME}"
      path="${path/\$\{CLAUDE_PROJECT_DIR\}/$ROOT}"; path="${path/\$CLAUDE_PROJECT_DIR/$ROOT}"
      { declare -F ff_path_is_absolute >/dev/null && ff_path_is_absolute "$path"; } || path="$ROOT/$path"   # 相対パスは --root 基準（起動時 cwd に依存させない）
      hook_checked=$((hook_checked + 1))
      [ -f "$path" ] || { emit SKIP 3 "Stop hook が指すスクリプトを読めない（未検査）: ${path}"; continue; }
      judge_reminder "$(cat "$path")"; jr=$?
      case "$jr" in
        1) emit FAIL 3 "Stop hook の reminder に「発見 = 起票」の旧文言があり YAGNI を持たない: ${path}" ;;
        2) emit FAIL 3 "Stop hook の reminder が STEP3 = gh issue create で即起票 のまま（既存 bundle への追記が無い）: ${path}" ;;
        *) emit OK 3 "Stop hook の reminder に旧文言なし: ${path}" ;;
      esac
    done <<EOF
$paths
EOF
  done <<EOF
$cmds
EOF
done
[ "$hook_checked" -gt 0 ] || emit INFO 3 "Stop hook でスクリプトを参照する設定は無い"

# File acquisition is optional for doctor: unavailable data never means an empty set.
# @me is a selector, not proof of the host's authentication identity.
doctor_file() { # operation, selector JSON, jq projection
  local op="$1" selectors="$2" projection="$3" page=1 raw lib
  lib="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/lib/github-input.sh"
  [ -r "$lib" ] && command -v jq >/dev/null 2>&1 || return 2
  . "$lib"
  raw="$GITHUB_TMP/raw"
  jq -n --arg repository "${GITHUB_REPOSITORY:-https://github.com/$REPO}" --argjson selectors "$selectors" '$selectors + {repository:$repository}' >"$GITHUB_TMP/scope" || return 2
  printf '[]\n' >"$GITHUB_TMP/all"
  while :; do
    if [ "$op" = doctor.open-issues ]; then
      jq -n --argjson page "$page" '{page:$page}' >"$GITHUB_TMP/position"
    else
      printf '{}\n' >"$GITHUB_TMP/position"
    fi
    github_file_read "$GITHUB_INPUT" "$op" "$GITHUB_TMP/scope" inspect "$GITHUB_TMP/position" >"$raw" || return 2
    # Error bodies are not canonical successful payloads, including a normalized 404.
    case "$GITHUB_INPUT_HTTP_STATUS" in ''|200) ;; *) return 2 ;; esac
    case "$op" in
      doctor.labels) jq -e 'type == "array" and length <= 200 and all(.[]; .name | type == "string")' "$raw" >/dev/null || return 2 ;;
      doctor.bundle-list) jq -e 'type == "array" and length <= 200 and all(.[]; (.number | type == "number" and . > 0 and floor == .) and .pull_request == null)' "$raw" >/dev/null || return 2 ;;
      doctor.open-issues) jq -e 'type == "array" and all(.[]; (.number | type == "number" and . > 0 and floor == .) and (.labels | type == "array" and all(.[]; .name | type == "string")))' "$raw" >/dev/null || return 2 ;;
      doctor.parents) jq -e --argjson selectors "$selectors" '
        .data.repository as $r | ($r | type == "object") and
        (($r | keys | sort) == ($selectors.numbers | map("i" + tostring) | sort)) and
        all($selectors.numbers[]; . as $n | $r["i" + ($n | tostring)] as $i |
          ($i.number == $n) and ($i | has("parent")) and
          ($i.parent == null or ($i.parent.number | type == "number" and . > 0 and floor == .)))' "$raw" >/dev/null || return 2 ;;
      doctor.drafts) jq -e 'type == "array" and length <= 200 and all(.[]; (.number | type == "number" and . > 0 and floor == .) and (.title | type == "string"))' "$raw" >/dev/null || return 2 ;;
      *) return 2 ;;
    esac
    if [ "$op" != doctor.open-issues ]; then
      [ "$GITHUB_INPUT_LAST" = true ] || return 2
      jq -r "$projection" "$raw"; return $?
    fi
    jq -s '.[0] + .[1]' "$GITHUB_TMP/all" "$raw" >"$GITHUB_TMP/next" || return 2
    mv "$GITHUB_TMP/next" "$GITHUB_TMP/all" || return 2
    case "$GITHUB_INPUT_LAST" in
      true) jq -r "$projection" "$GITHUB_TMP/all"; return $? ;;
      false) [ "$page" -lt 10000 ] || return 2; page=$((page + 1)) ;;
      *) return 2 ;;
    esac
  done
}
if [ -n "$GITHUB_INPUT" ] && [ "$OFFLINE" -eq 0 ]; then
  GITHUB_TMP="$(mktemp -d)" || { echo 'workflow-doctor: file temporary directory unavailable' >&2; exit 2; }
  trap 'rm -rf "$GITHUB_TMP"' EXIT
fi

# ---- 4〜6. gh を使う検査 ---------------------------------------------------------
if [ "$OFFLINE" -eq 1 ]; then
  emit SKIP 4 "--offline のため未検査（bundle の open Issue）"
  emit SKIP 5 "--offline のため未検査（ラベルの実在）"
  emit SKIP 6 "--offline のため未検査（親無し Issue）"
elif [ -z "$GITHUB_INPUT" ] && ! command -v gh >/dev/null 2>&1; then
  emit SKIP 4 "gh が無いため未検査"; emit SKIP 5 "gh が無いため未検査"; emit SKIP 6 "gh が無いため未検査"
else
  if [ -z "$REPO" ]; then
    if [ -n "$GITHUB_INPUT" ]; then
      github_lib="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/lib/github-input.sh"
      if [ -r "$github_lib" ]; then
        GITHUB_REPOSITORY="$( (cd "$ROOT" && . "$github_lib" && _github_input_repository) 2>/dev/null)" || GITHUB_REPOSITORY=""
        repo_path="${GITHUB_REPOSITORY#*://}"
        [ -z "$GITHUB_REPOSITORY" ] || REPO="${repo_path#*/}"
      fi
    else
      REPO="$(git -C "$ROOT" remote get-url origin 2>/dev/null | sed -E 's#^(https://github.com/|git@github.com:)##; s#\.git$##')"
      # 認証情報付き・別ホストの origin は sed を素通りするので、OWNER/REPO の形だけを採る。
      printf '%s' "$REPO" | grep -Eq '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' || REPO=""
    fi
  fi
  if [ -z "$REPO" ]; then
    # origin の URL は認証情報（userinfo・query）を含みうるので、有無だけを伝える。
    if git -C "$ROOT" remote get-url origin >/dev/null 2>&1; then origin_note='origin の URL は表示しません'; else origin_note='origin なし'; fi
    emit SKIP 4 "対象リポジトリを解決できない（${origin_note}。https://github.com/ と git@github.com: 以外は --repo OWNER/REPO を指定）"; emit SKIP 5 "同左"; emit SKIP 6 "同左"
  else
    if [ -n "$GITHUB_INPUT" ]; then
      labels="$(doctor_file doctor.labels '{"limit":200}' '.[].name' 2>/dev/null)"; lrc=$?
    else
      labels="$(gh label list --repo "$REPO" --limit 200 --json name --jq '.[].name' 2>/dev/null)"; lrc=$?
    fi
    if [ "$lrc" -ne 0 ] || [ -z "$labels" ]; then
      emit SKIP 5 "ラベル一覧を信用できない（取得失敗または空）— 実在を断定しない"
      emit SKIP 4 "ラベル一覧を取れないため bundle の受け皿も未検査"
    else
      for want in bundle epic follow-up; do
        if grep -qxF "$want" <<<"$labels"; then
          emit OK 5 "ラベル ${want} あり"
        else
          emit WARN 5 "ラベル ${want} が無い（/setup-github-labels で整備できる）"
        fi
      done
      # 優先度ラベルは命名がプロジェクト依存（toolkit 既定 priority:* / 導入先の実例 P1-High 等）なので、接頭辞で見る
      if grep -qE '^(priority:|P[0-9]-)' <<<"$labels"; then
        emit OK 5 "優先度ラベルあり（priority:* または P<n>-*）"
      else
        emit WARN 5 "優先度ラベルが無い（priority:* / P<n>-* のどちらも無い。/setup-github-labels で整備できる）"
      fi
      if grep -qxF bundle <<<"$labels"; then
        if [ -n "$GITHUB_INPUT" ]; then
          n="$(doctor_file doctor.bundle-list '{"state":"open","label":"bundle","limit":200}' 'length' 2>/dev/null)" || n=""
        else
          n="$(gh issue list --repo "$REPO" --state open --label bundle --limit 200 --json number --jq 'length' 2>/dev/null || echo "")"
        fi
        if [ -z "$n" ]; then emit SKIP 4 "bundle の open Issue を取得できない"
        elif [ "$n" -eq 0 ]; then BUNDLE_OPEN=0; emit WARN 4 "open な bundle が 0 件（統合先が無く、発見が新規の単独 Issue へ落ちる）"
        else BUNDLE_OPEN="$n"; emit OK 4 "open な bundle ${n} 件"; fi
      else
        emit WARN 4 "bundle ラベルが無いため受け皿を作れない"
      fi
    fi
    # 親無し Issue（epic / bundle 以外で parent が無いもの）
    owner="${REPO%%/*}"; name="${REPO##*/}"
    # `gh issue list --limit` は打ち切りを教えないので、REST をページングして全件を読む（PR は除外）
    if [ -n "$GITHUB_INPUT" ]; then
      nums="$(doctor_file doctor.open-issues '{"state":"open","per_page":100}' '.[] | select(.pull_request == null) | select((.labels | map(.name) | index("epic")) == null and (.labels | map(.name) | index("bundle")) == null) | .number' 2>/dev/null)"; nrc=$?
    else
      nums="$(gh api --paginate "repos/${REPO}/issues?state=open&per_page=100" --jq '.[] | select(.pull_request == null) | select((.labels | map(.name) | index("epic")) == null and (.labels | map(.name) | index("bundle")) == null) | .number' 2>/dev/null)"; nrc=$?
    fi
    if [ "$nrc" -ne 0 ]; then
      emit SKIP 6 "open Issue の一覧を取得できない（gh rc=${nrc}）— 親無しの有無を断定しない"
    elif [ -z "$nums" ]; then
      emit INFO 6 "epic / bundle 以外の open Issue は無い"
    else
      # 100 件ずつのバッチで parent を読む（1 クエリに全件を展開するとクエリ長・cost 上限に触れうる）
      orphans=""; grc=0; batch=""; bc=0
      flush_batch() {
        local q='query{ repository(owner:"'"$owner"'",name:"'"$name"'"){'"$batch"' } }' out
        if [ -n "$GITHUB_INPUT" ]; then
          local numbers selectors
          numbers="$(printf '%s' "$batch" | grep -oE 'issue\(number:[0-9]+' | sed 's/issue(number://' | jq -s '.')" || return 1
          selectors="$(jq -cn --argjson numbers "$numbers" '{numbers:$numbers}')" || return 1
          out="$(doctor_file doctor.parents "$selectors" '.data.repository | to_entries[] | select(.value.parent == null) | .value.number' 2>/dev/null)" || return 1
        else
          out="$(gh api graphql -f query="$q" --jq '.data.repository | to_entries[] | select(.value.parent == null) | .value.number' 2>/dev/null)" || return 1
        fi
        orphans="${orphans}${orphans:+
}${out}"
      }
      for n in $nums; do
        batch="$batch i$n: issue(number:$n){ number parent{ number } }"; bc=$((bc + 1))
        if [ "$bc" -ge 100 ]; then flush_batch || { grc=1; break; }; batch=""; bc=0; fi
      done
      if [ "$grc" -eq 0 ] && [ -n "$batch" ]; then flush_batch || grc=1; fi
      if [ "$grc" -ne 0 ]; then
        emit SKIP 6 "GraphQL で parent を取得できない"
      else
        c="$(printf '%s\n' "$orphans" | grep -c '.' || true)"
        ORPHAN_COUNT="$c"
        if [ "$c" -gt 0 ]; then
          emit WARN 6 "親無し（parent 無し・epic / bundle でもない）の open Issue が ${c} 件: $(printf '%s' "$orphans" | tr '\n' ' ')"
        else
          emit OK 6 "親無しの open Issue は 0 件"
        fi
      fi
    fi
  fi
fi

# ---- 7. 環境変数 ---------------------------------------------------------------
if [ -n "${RETROSPECTIVE_FILING:-}" ]; then
  emit INFO 7 "RETROSPECTIVE_FILING=${RETROSPECTIVE_FILING}"
else
  emit INFO 7 "RETROSPECTIVE_FILING 未設定（/retrospective の既定は承認を待たずに自動起票。止めるなら ask）"
fi

# ---- 8. Draft PR（契約表） --------------------------------------------------------
# 正本は「通常 PR として作る（Draft にしない）」。否定・廃止を述べる行（「Draft にしない」「--draft を付けない」
# 「DraftPR をやめて」）は旧文言ではないので exempt で落とす。検査 1 と同じく文字クラスは使わない。
DRAFT_PATTERN='gh pr create.*--draft|gh pr create.* -d( |$)|gh pr ready.*--undo|draft ?PR ?(を作|で作|として作|で出|として出|にする)|ドラフト ?PR ?(を作|で作|として作|で出|として出|にする)|(create|open) (a )?draft (PR|pull request)|as (a )?draft (PR|pull request)'
DRAFT_EXEMPT='しない|禁止|廃止|やめ|使わない|作らない|付けない|つけない|出さない|not |never |don.t |no longer'
scan_contract 8 "$DRAFT_PATTERN" "$DRAFT_EXEMPT" "Draft PR を作る旧文言" \
  "PR は通常 PR として作る（Draft にしない）。既に Draft の PR は gh pr ready <番号> で通常 PR へ戻す（正本: docs-template/05-operations/deployment/git-workflow.md「ステップ5: Pull Request作成」— ADR-053 / ADR-054）"

# ---- 9. レビュー担当（契約表 + レビュー用 npm script の実在） ------------------------------
# (a) 特定の CLI のレビューを常に必須にする旧文言。正本は「主担当（作業しているホスト）がセルフレビューし、
#     別 CLI が使えるときだけクロスレビューを 1 本足す」。CLI 名と必須の語が同じ行に在り（語順は問わない）、
#     かつレビューの語も在る行を拾い、条件付き・廃止を述べる行は落とす。
REVIEW_CLI_PATTERN='(codex|copilot|grok|gemini).*(必須|mandatory|always|必ず)|(必須|mandatory|always|必ず).*(codex|copilot|grok|gemini)'
#     除外語の「在れば / 有れば」は「あれば」の表記揺れ（NPM_COND_RE と揃える）。「`@` 必須」は @copilot の @ 記号への
#     注記で CLI への必須指定ではないが、旧文言と同じ行に並びやすい（「Copilot レビューは必須（`@` 必須）」）ので、
#     exempt ではなく strip で注記の部分だけを消して判定し直す（@ の直後に CLI 名が続く「@codex 必須」は消さない）。
#     同じ形の注記に、シェルのリダイレクト・演算子で始まる code span への「必須」がある（「codex exec … stdin が
#     TTY でない場合は `</dev/null` が必須」。導入先の CLAUDE.md で実測。助詞は「が / は / を」と無しを受ける）。code span の先頭が `<` `>` `|` `&` なら
#     CLI 名ではないので注記として消す（先頭が英字や @ の「`codex` 必須」「`@codex` 必須」は消さない。`/` は
#     sed の区切りと衝突するので先頭文字に含めない）。リダイレクト先は 1 トークンなので、空白（スペース・タブ
#     を含む `[[:space:]]`）を含む span（「`< /dev/null codex exec review` 必須」のようなコマンド全体への必須指定）
#     は消さない（クロスレビュー指摘。半角スペースだけを禁止するとタブ区切りがすり抜ける）。助詞の省略は `(が)?` と
#     括る — 素の `が?` は C ロケールで多バイト文字の最後の 1 バイトだけが省略可能になり、助詞の無い形で strip が
#     効かない（実測）。
#     3 つ目の注記は「〜を追加の必須レビューとして重ねない」— 「必須」が否定された動詞の目的語に掛かる禁止文で、
#     特定 CLI を常に必須にする文ではない（導入先の入口文書で実測）。この句だけを strip で消す。exempt に「重ねない」を
#     足して行ごと落とすと、同じ行の本物の常時必須（「Codex レビューは必須（他の CLI は重ねない）」）まで隠れる（実測）。
REVIEW_EXEMPT='使える|利用可能|available|あれば|在れば|有れば|任意|optional|廃止|しない|不要|使わない|ないとき|無いとき|fallback'
REVIEW_STRIP='`?@`? ?必須|`[<>|&][^`[:space:]]*` ?(が|は|を)?必須|を追加の必須レビューとして重ねない'
scan_contract 9 "$REVIEW_CLI_PATTERN" "$REVIEW_EXEMPT" "特定 CLI のレビューを常に必須にする旧文言" \
  "レビューは主担当（作業しているホスト）がセルフレビューし、別 CLI が使えるときだけクロスレビューを 1 本足す — Claude が主担当ならホストのサブエージェント、Codex が主担当なら Codex（特定 CLI を常に必須にしない。正本: docs-template/05-operations/deployment/self-review.md「レビュー担当の選択と利用制限時の継続」）" \
  'review|レビュー' "$REVIEW_STRIP"

# (b) 入口文書が指示するレビュー用 npm script が、このリポジトリの package.json に実在するか。グローバル CLAUDE.md は
#     全リポジトリへ効くので、あるリポジトリにだけ在る script を指示すると、他のリポジトリでは指示どおりに動けない
#     （SSOT リポジトリで実測: package.json が無いのに `npm run code-review:codex` を必須にしていた）。
#     ルートの package.json だけを見る（monorepo の下位 package は対象外。名前に review を含む script に限る）。
#     同じ行に「script が在るリポジトリでは」のような条件が書かれた参照は、リポジトリ差を書き分けた正しい形なので
#     数えない（条件の語は行単位で見る。次の行に条件を書いた参照は数える — 既知の限界）。
NPM_REVIEW_RE='npm run [A-Za-z0-9:_.-]*review[A-Za-z0-9:_.-]*'
NPM_COND_RE='(在る|ある|有る)リポジトリ|がある場合|が在る場合|が有る場合|if (it )?(exists|present)|when (it )?(exists|present)'
TOOLKIT_SCRIPTS="$(CDPATH= cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd -P)"
if [ ${#targets[@]} -gt 0 ]; then
  refs=""; rrc=0; cond_lines=0
  for f in "${targets[@]}"; do
    out="$(grep -nE "$NPM_REVIEW_RE" "$f" 2>&1)"; rc=$?
    if [ "$rc" -ge 2 ]; then rrc="$rc"; refs="$out"; break; fi
    [ "$rc" -eq 0 ] || continue
    while IFS= read -r l; do
      [ -n "$l" ] || continue
      text="${l#*:}"
      if grep -qiE "$NPM_COND_RE" <<<"$text"; then cond_lines=$((cond_lines + 1)); continue; fi
      while IFS= read -r m; do
        [ -n "$m" ] && refs="${refs}${f}"$'\t'"${m#npm run }"$'\n'
      done < <(grep -oE "$NPM_REVIEW_RE" <<<"$text")
    done <<EOF
$out
EOF
  done
  [ "$cond_lines" -gt 0 ] && emit INFO 9 "条件付き（script が在るリポジトリでは等）のレビュー用 npm run 参照 ${cond_lines} 行は数えない"
  if [ "$rrc" -ge 2 ]; then
    emit FAIL 9 "grep が失敗した（rc=${rrc}）: $(printf '%s' "$refs" | head -1)"
  elif [ -z "$refs" ]; then
    emit OK 9 "入口文書に無条件のレビュー用 npm run 参照なし"
  else
    pkg="$ROOT/package.json"
    seen=""
    while IFS="$(printf '\t')" read -r file script; do
      [ -n "$script" ] || continue
      case " $seen " in *" ${file}|${script} "*) continue ;; esac
      seen="$seen ${file}|${script}"
      present=0
      if [ -f "$pkg" ]; then
        if command -v jq >/dev/null 2>&1; then
          # jq -e の rc: 0 = キーあり / 1 = キーなし / それ以外 = 解析できない。壊れた package.json を
          # 「script が無い」に畳むと、正しい入口文書を書き換えさせる誤った FAIL と提案になる
          jq -e --arg s "$script" '(.scripts // {}) | has($s)' "$pkg" >/dev/null 2>&1; jrc=$?
          case "$jrc" in
            0) present=1 ;;
            1) : ;;
            *) emit FAIL 9 "${pkg} を解析できない（jq rc=${jrc}）— npm run ${script} の実在を判定しない（${file}）"; continue ;;
          esac
        else
          # jq が無い環境は文字列の有無で近似する（scripts 以外の欄に同じ文字列があると「在る」と読む — 既知の限界）
          grep -qF "\"${script}\"" "$pkg" && present=1
        fi
      fi
      if [ "$present" -eq 1 ]; then
        emit OK 9 "npm run ${script} は package.json に在る（${file}）"
        continue
      fi
      if [ -f "$pkg" ]; then why="${pkg} の scripts に ${script} が無い"; else why="${pkg} が無い"; fi
      # 条件の無い参照だけが残っているので、このリポジトリでは指示どおりに動けない — 契約違反として FAIL
      emit FAIL 9 "入口文書（${file}）が指示する npm run ${script} はこのリポジトリで動かない（${why}）"
      # 代わりに使える入口を、このリポジトリに実在するものから選んで提案する（推測で名前を作らない）。
      # `code-review:test` のような検査用 script はレビューの起動口ではないので、代わりの起動口を提案しない
      case "$script" in *test*) continue ;; esac
      if [ -f "$ROOT/scripts/codex-review.sh" ]; then
        suggest 9 "このリポジトリでは npm run ${script} の代わりに bash scripts/codex-review.sh でクロスレビューを起動する" "${file} が npm run ${script} を指示 / ${why} / ${ROOT}/scripts/codex-review.sh が在る"
      else
        suggest 9 "このリポジトリでは npm run ${script} の代わりに /multi-review でセルフレビュー + クロスレビューを起動する（同梱 scripts/multi-agent.sh --task review --cli <CLI> --base <base>。主担当はホスト自身）" "${file} が npm run ${script} を指示 / ${why} / ${ROOT}/scripts/codex-review.sh も無い / 同梱の ${TOOLKIT_SCRIPTS}/multi-agent.sh が在る"
      fi
    done <<EOF
$refs
EOF
  fi
fi

# ---- 10. 入口の一本化・隠蔽 ----------------------------------------------------------
# 正本入口は AGENTS.md 単一（ADR-099）。Claude Code v2.1.277+ は AGENTS.md を既定フォールバックで
# 読むが、リポジトリ内に CLAUDE.md / .claude/CLAUDE.md / CLAUDE.local.md が残っていると
# AGENTS.md が隠蔽されて読まれない（ユーザー共通のグローバル CLAUDE.md は優先判定の対象外）。
# ルートの CLAUDE.md にコードフェンス外の独立行 `@AGENTS.md` import がある場合は旧環境互換ブリッジとして隠蔽扱いしない。
has_agents_import() {
  [ -r "${1:-}" ] || return 1
  awk '
    BEGIN { in_fence = 0; fc = ""; fl = 0; found = 0 }
    {
      sub(/\r$/, "")
      if (!in_fence) {
        if (match($0, /^[[:space:]]*(`{3,}|~{3,})/)) {
          s = substr($0, RSTART, RLENGTH)
          gsub(/^[[:space:]]+/, "", s)
          fc = substr(s, 1, 1); fl = length(s)
          in_fence = 1; next
        }
        if ($0 ~ /^[[:space:]]*@AGENTS\.md[[:space:]]*$/) {
          found = 1; exit 0
        }
      } else {
        if (match($0, /^[[:space:]]*(`{3,}|~{3,})[[:space:]]*$/)) {
          s = substr($0, RSTART, RLENGTH)
          gsub(/[[:space:]]/, "", s)
          if (substr(s, 1, 1) == fc && length(s) >= fl) {
            in_fence = 0; fc = ""; fl = 0
          }
        }
      }
    }
    END { exit (found ? 0 : 1) }
  ' "$1" 2>/dev/null
}
shadow_list=""
for rel in CLAUDE.md .claude/CLAUDE.md CLAUDE.local.md; do
  cand="$ROOT/$rel"
  [ -f "$cand" ] || continue
  if [ "$rel" = "CLAUDE.md" ] && [ -f "$ROOT/AGENTS.md" ] && has_agents_import "$cand"; then
    continue
  fi
  shadow_list="${shadow_list:+${shadow_list}, }${rel}"
done

if [ -f "$ROOT/AGENTS.md" ]; then
  if [ -z "$shadow_list" ]; then
    if [ -f "$ROOT/CLAUDE.md" ]; then
      emit OK 10 "AGENTS.md 単一入口（CLAUDE.md は @AGENTS.md import 互換ブリッジ）"
    else
      emit OK 10 "AGENTS.md 単一入口（隠蔽する CLAUDE.md 系ファイルなし）"
    fi
  else
    emit WARN 10 "AGENTS.md を隠蔽する CLAUDE.md 系ファイルが残っている（${shadow_list}。Claude Code の既定フォールバックで AGENTS.md が読まれない）"
    suggest 10 "CLAUDE.md 系ファイル（${shadow_list}）の内容を AGENTS.md へ統合して退役するか、旧環境互換が必要な間だけ CLAUDE.md に @AGENTS.md を 1 行書く" "${ROOT}/AGENTS.md と隠蔽ファイル（${shadow_list}）が並存"
    if [ -f "$ROOT/CLAUDE.md" ] && ! has_agents_import "$ROOT/CLAUDE.md"; then
      for word in YAGNI bundle; do
        grep -q "$word" "$ROOT/CLAUDE.md"; in_c=$?
        grep -q "$word" "$ROOT/AGENTS.md"; in_a=$?
        # rc≥2（読めない）を「語が無い」と同じに扱わない — 両方読めないと「揃っている」の OK になる
        if [ "$in_c" -ge 2 ] || [ "$in_a" -ge 2 ]; then
          emit SKIP 10 "CLAUDE.md / AGENTS.md を読めないため ${word} のパリティは未検査"
          continue
        fi
        in_c=$((1 - in_c)); in_a=$((1 - in_a))
        if [ "$in_c" -eq "$in_a" ]; then
          emit OK 10 "CLAUDE.md と AGENTS.md で ${word} の有無が揃っている"
        elif [ "$in_c" -eq 1 ]; then
          emit WARN 10 "${word} が CLAUDE.md にだけ在る（AGENTS.md を読む Codex / grok / Antigravity には契約が届かない）"
        else
          emit WARN 10 "${word} が AGENTS.md にだけ在る（CLAUDE.md が隠蔽しているため Claude Code には契約が届かない）"
        fi
      done
    fi
  fi
elif [ -n "$shadow_list" ]; then
  emit WARN 10 "AGENTS.md が無い（${shadow_list} のみ存在。標準の単一入口 AGENTS.md へ移行する）"
  suggest 10 "/init-agents-md で AGENTS.md を作成し、${shadow_list} の契約（判定順・Draft にしない・レビュー担当）を統合して退役する" "${shadow_list} が存在し ${ROOT}/AGENTS.md が無い"
else
  emit INFO 10 "AGENTS.md / CLAUDE.md 系ファイルのどちらも無いため隠蔽・一本化は未検査（検査 2 の WARN を参照）"
  suggest 10 "/init-agents-md で共通入口 AGENTS.md を作成する" "${ROOT}/AGENTS.md が無い"
fi

# ---- 11. Draft PR の実態（gh） ------------------------------------------------------
# 入口文書が正しくても、旧版のスキルや手癖で作られた Draft が残っていれば契約は守られていない。
# `knowledge:` の ACE PR は自律フローの人の確認待ち（ace-capture の契約）なので数えない。
if [ "$OFFLINE" -eq 1 ]; then
  emit SKIP 11 "--offline のため未検査（Draft PR の実態）"
elif [ -z "$GITHUB_INPUT" ] && ! command -v gh >/dev/null 2>&1; then
  emit SKIP 11 "gh が無いため未検査"
elif [ -z "$REPO" ]; then
  emit SKIP 11 "対象リポジトリを解決できない（--repo OWNER/REPO を指定）"
else
  if [ -n "$GITHUB_INPUT" ]; then
    drafts="$(doctor_file doctor.drafts '{"state":"open","draft":true,"author":"@me","limit":200}' '.[] | "\(.number)\t\(.title)"' 2>/dev/null)"; drc=$?
  else
    drafts="$(gh pr list --repo "$REPO" --state open --draft --author '@me' --limit 200 --json number,title --jq '.[] | "\(.number)\t\(.title)"' 2>/dev/null)"; drc=$?
  fi
  if [ "$drc" -ne 0 ]; then
    emit SKIP 11 "Draft PR の一覧を取得できない（gh rc=${drc}）— 有無を断定しない"
  else
    stray=""; ace=0
    while IFS="$(printf '\t')" read -r num title; do
      [ -n "$num" ] || continue
      case "$title" in knowledge:*) ace=$((ace + 1)) ;; *) stray="${stray:+$stray }#${num}" ;; esac
    done <<EOF
$drafts
EOF
    if [ -n "$stray" ]; then
      emit WARN 11 "自分が author の open な Draft PR: ${stray}（契約は通常 PR）"
      suggest 11 "Draft のまま残っている PR を通常 PR へ戻す: gh pr ready <番号>（対象: ${stray}）。作り方の出所は検査 8 の入口文書と、Draft を付けて作る手元のスクリプト・エイリアスを確かめる" "gh pr list --draft --author @me（${REPO}）が ${stray} を返した"
    else
      emit OK 11 "自分が author の open な Draft PR は 0 件（${REPO}）"
    fi
    [ "$ace" -gt 0 ] && emit INFO 11 "knowledge: の ACE PR の Draft ${ace} 件は除外（自律フローの人の確認待ち）"
  fi
fi

# ---- 12. 長時間ゲートの表示（ホストの能力は明示入力だけで受け取る） -------------
if [ "$TERMINAL_CAPABILITY" != available ]; then
  emit INFO 12 "Terminal 能力 ${TERMINAL_CAPABILITY} のため未検査（能力なし／未確認を適合 OK にしない）"
else
  terminal_inputs_ok=1
  if [ ${#targets[@]} -eq 0 ]; then
    emit FAIL 12 "入口文書が無いため検査不成立"
    terminal_inputs_ok=0
  fi
  for f in ${targets[@]+"${targets[@]}"}; do
    if [ ! -r "$f" ] || [ ! -s "$f" ]; then
      emit FAIL 12 "入口文書が空または読めない: ${f}"
      terminal_inputs_ok=0
    else
      grep -q '[^[:space:]]' "$f"; terminal_content_rc=$?
      if [ "$terminal_content_rc" -ne 0 ]; then
        emit FAIL 12 "入口文書が空または読めない（grep rc=${terminal_content_rc}）: ${f}"
        terminal_inputs_ok=0
      fi
    fi
  done
  if [ "$terminal_inputs_ok" -eq 1 ]; then
    # 同じ行の明示的な能力なし fallback だけを除く。「Terminal を使わず常に」は除外しない。
    terminal_fallback='(Terminal|terminal|ターミナル|能力).*((無い|ない|未確認|使えない)((場合|とき)(は|だけ|、|:|$)|なら|(ホスト|環境)(（.*）|[(].*[)])?(では|なら))|なければ|無ければ)|if.*(Terminal|terminal).*(unavailable|unknown)'
    # 否定された background 語だけを消す。行全体を除くと同じ行の旧規定まで隠れる。
    terminal_strip='`?(run_in_background|background|バックグラウンド)`?[[:space:]]*(実行[[:space:]]*)?(オプション)?[[:space:]]*(を|は)?(使わない|使用しない|禁止)|do not (use )?`?(run_in_background|background)`?|自動[[:space:]]*background[[:space:]]*化|長時間ゲートを[[:space:]]*background[[:space:]]*へ回すコマンドは、状態を変える短い検証・修正コマンドと連結しない|`?(run_in_background|background|バックグラウンド)`?[[:space:]]*で[[:space:]]*実行しない'
    scan_contract 12 'run_in_background|background|バックグラウンド' "$terminal_fallback" \
      "長時間ゲートの background 固定候補" \
      "当該セッションの能力を確認し、長時間ゲートの進捗表示へ合わせる（正本: docs-template/05-operations/deployment/git-workflow.md）。能力ありなら Terminal、なし／未確認なら従来経路。対象処理の rc を確認し、表示だけを成功証拠にしない" \
      '長時間|ゲート|run-all|suite|push|long.running|long gate' "$terminal_strip" WARN
  fi
fi

# ---- 13. 作業ツリーの行末（git の index と属性を読むだけ。gh は使わない） -----------
# 導入先の作業ツリーが CRLF のままだと、LF 前提の置換が 0 件一致で空振りする。プラグイン側の .gitattributes は
# 導入先へ届かないので、導入先のリポジトリで測る。判定は 1 ファイルずつ git の attr 欄で行う — w/crlf のうち
# eol=crlf / -text を指定したものは「意図した CRLF」として数えず、eol=lf は「checkout し直しが要る」、
# eol の指定なしは「規則が当たっていない」に分ける。CRLF を選んだ導入先を FAIL にしない（WARN / INFO）。
# 手順は正本の文書を指すだけで複製しない。git を読めない回（不在・作業ツリーでない・rc≠0・解釈できた行 0 件）は
# OK ではなく SKIP。`--show-cdup` が空 = --root が作業ツリーのルート（Git Bash では --show-toplevel の C:/… と
# pwd の /c/… が文字列で一致しないので、パスの比較では判定しない）。
EOL_DOC='docs-template/05-operations/deployment/markdown-patch-discipline.md「まず作業ツリーを LF に固定する」'
eol_cdup="$(git -C "$ROOT" rev-parse --show-cdup 2>/dev/null)"; eol_rc=$?
if [ "$eol_rc" -ne 0 ]; then
  emit SKIP 13 "git の作業ツリーとして読めないため未検査（git rev-parse rc=${eol_rc}）— 行末の状態を断定しない"
elif [ -n "$eol_cdup" ]; then
  emit SKIP 13 "--root が git の作業ツリーのルートではないため未検査（上位のリポジトリを測らない）"
else
  eol_out="$(git -C "$ROOT" ls-files --eol 2>/dev/null)"; eol_rc=$?
  # 直下の .gitattributes の規則（コメント行を除き、パターンの後ろの属性に eol=lf が在る行）。この文書自体が
  # CRLF で checkout されていることがあるので、行末の CR を落としてから読む
  eol_rule=0; eol_rule_rc=0
  if [ -e "$ROOT/.gitattributes" ] && { [ ! -f "$ROOT/.gitattributes" ] || [ ! -r "$ROOT/.gitattributes" ]; }; then
    eol_rule_rc=1   # 在るのに読めない（ディレクトリ・権限なし）を「規則なし」に畳まない
  elif [ -f "$ROOT/.gitattributes" ]; then
    eol_rule="$(tr -d '\r' < "$ROOT/.gitattributes" 2>/dev/null | awk '
      /^[[:space:]]*#/ { next }
      { for (i = 2; i <= NF; i++) if ($i == "eol=lf") { c++; break } }
      END { print c + 0 }')" || eol_rule_rc=1
    case "$eol_rule" in ''|*[!0-9]*) eol_rule_rc=1 ;; esac
  fi
  # 1 行 = `i/<eol> w/<eol> attr/<属性> <TAB><path>`。TAB より前だけを読む（path は git が必要に応じて引用する）
  eol_stat="$(printf '%s\n' "$eol_out" | awk -F'\t' '
    { sub(/\r$/, "") }
    $0 == "" { next }
    {
      info = $1
      if (info !~ /^i\/[^ ]* +w\/[^ ]* +attr\//) { bad++; next }
      path = substr($0, length($1) + 2)
      if (path in seen) next   # 未解決の競合は同じ path が stage ごとに並ぶ。1 件として数える
      seen[path] = 1
      parsed++
      if (info !~ / w\/crlf /) next
      attr = info; sub(/^.*attr\//, "", attr)
      if (attr ~ /(^| )eol=crlf( |$)/ || attr ~ /(^| )-text( |$)/) { intended++; next }
      if (attr ~ /(^| )eol=lf( |$)/) { fixed++; if (info ~ /^i\/crlf /) stale++; if (fixed <= 3) fs = fs (fs == "" ? "" : ", ") path; next }
      norule++; if (norule <= 3) ns = ns (ns == "" ? "" : ", ") path
    }
    END {
      # 空の欄は「-」で埋める（TAB は IFS の空白扱いで、連続する空欄が詰まって例の欄がずれる）
      printf "%d\t%d\t%d\t%d\t%d\t%d\t%s\t%s\n", parsed, bad, fixed, norule, intended, stale, (fs == "" ? "-" : fs), (ns == "" ? "-" : ns)
    }')"
  IFS="$(printf '\t')" read -r eol_parsed eol_bad eol_fixed eol_norule eol_intended eol_stale eol_fixed_ex eol_norule_ex <<EOF
$eol_stat
EOF
  case "${eol_parsed:-}${eol_bad:-x}${eol_fixed:-x}${eol_norule:-x}${eol_intended:-x}${eol_stale:-x}" in ''|*[!0-9]*) eol_parsed="" ;; esac
  if [ "$eol_rc" -ne 0 ]; then
    emit SKIP 13 "git ls-files --eol が失敗したため未検査（rc=${eol_rc}）— w/crlf の有無を断定しない"
  elif [ "$eol_rule_rc" -ne 0 ]; then
    emit SKIP 13 "直下の .gitattributes を読めないため未検査 — 規則の有無を断定しない"
  elif [ -z "$eol_parsed" ] || [ "$eol_bad" -gt 0 ] || [ "$eol_parsed" -eq 0 ]; then
    emit SKIP 13 "git ls-files --eol の出力を解釈できない、または追跡ファイルが 0 件のため未検査（解釈 ${eol_parsed:-0} 行 / 不明 ${eol_bad:-0} 行）"
  else
    if [ "$eol_rule" -gt 0 ]; then eol_rule_note="直下の .gitattributes に LF 固定の規則（eol=lf）あり"; else eol_rule_note="直下の .gitattributes に LF 固定の規則（eol=lf）なし"; fi
    if [ "$eol_fixed" -gt 0 ]; then
      # index 側も CRLF（i/crlf）のファイルは、取り出し直しても CRLF のまま戻る。先に index を LF へそろえる手順が要る
      eol_stale_note=""
      [ "$eol_stale" -gt 0 ] && eol_stale_note="うち ${eol_stale} 件は index も CRLF（i/crlf）で、取り出し直す前に renormalize が要る。"
      emit WARN 13 "LF 固定の規則（eol=lf）が当たっているのに作業ツリーが w/crlf の追跡ファイルが ${eol_fixed} 件（checkout し直しが要る。${eol_stale_note}例: ${eol_fixed_ex}）。取り出し直す手順: ${EOL_DOC}"
    fi
    if [ "$eol_norule" -gt 0 ]; then
      emit WARN 13 "行末を LF に固定する規則が当たっていない w/crlf の追跡ファイルが ${eol_norule} 件（${eol_rule_note}。例: ${eol_norule_ex}）。LF に固定する手順: ${EOL_DOC}（CRLF を意図したファイルは eol=crlf を指定すれば数えない）"
    fi
    if [ "$eol_fixed" -eq 0 ] && [ "$eol_norule" -eq 0 ]; then
      if [ "$eol_rule" -gt 0 ]; then
        emit OK 13 "${eol_rule_note} / 規則に反して w/crlf の追跡ファイルは 0 件（追跡 ${eol_parsed} 件）"
      else
        emit INFO 13 "${eol_rule_note}。w/crlf の追跡ファイルは 0 件だが、core.autocrlf=true の環境で checkout すると CRLF になる（固定する手順: ${EOL_DOC}）"
      fi
    else
      eol_autocrlf="$(git -C "$ROOT" config --get core.autocrlf 2>/dev/null)" || eol_autocrlf=""
      suggest 13 "作業ツリーの行末を LF に固定し、w/crlf のまま残った未変更のファイルを取り出し直す（手順は複製しない。正本: ${EOL_DOC}）" "git ls-files --eol（${ROOT}）: eol=lf の属性で w/crlf ${eol_fixed} 件 / eol の指定なしで w/crlf ${eol_norule} 件 / ${eol_rule_note} / core.autocrlf=${eol_autocrlf:-未設定}"
    fi
    [ "$eol_intended" -gt 0 ] && emit INFO 13 "eol=crlf / -text を指定した w/crlf ${eol_intended} 件は意図した指定として数えない"
  fi
fi

# 14. 導入先だけの合意なので、入口文書に一律適用する scan_contract とは分ける。
review_policy_lines() { # policy | global, path
  awk -v kind="$1" '
    function round_label(s) {
      return s ~ /(1[ \t]*(巡目|回目)|第[ \t]*1[ \t]*回|初回(レビュー|のみ)|2[ \t]*(巡目|回目)以降|fix commit の後)/
    }
    { sub(/\r$/, "") }
    comment { if (/-->/) comment = 0; next }
    {
      text = $0
      sub(/^[ \t]*/, "", text)
      indent = length($0) - length(text)
      if (match(text, /^(```+|~~~+)/)) {
        if (!fence) fence = substr(text, 1, RLENGTH)
        else if (index(text, fence) == 1 && substr(text, RLENGTH + 1) ~ /^[ \t]*$/) fence = ""
        next
      }
    }
    fence || /^[ \t]*>/ || /^    / || /^\t/ { next }
    kind == "policy" && /^[ ]*<!-- ff-review-response: scoped-followup -->[ \t]*$/ { print NR; next }
    /<!--/ { if (!/-->/) comment = 1; next }
    kind == "policy" {
      if (/^#+[ \t]+2[ \t]*巡目以降は直す指摘を絞る[ \t]*$/) print NR
      next
    }
    /^#+[ \t]/ {
      match($0, /^#+/)
      level = RLENGTH
      if (level <= scope) scope = 0
      if (!scope && (round_label($0) || /[ \t]初回[ \t]*$/)) scope = level
      item = 0
      next
    }
    NF && indent < item { item = 0 }
    /^[ \t]*[-+*][ \t]+/ && round_label($0) { item = indent + 1; next }
    item && indent >= item { next }
    scope || /`|「|」/ { next }
    {
      gsub(/[*]/, "")
      sub(/^[ \t]*\|[ \t]*[Ww]arnings?[ \t]*\|/, "Warnings:")
      sub(/[ \t]*\|[ \t]*$/, "")
      sub(/^[ \t]*([-+][ \t]+)?[Cc]ritical[ \t]*\/[ \t]*/, "")
      if (/^[ \t]*([-+][ \t]+)?[Ww]arnings?[ \t]*(:|：)[ \t]*必ず修正(する)?(。|[.!]|！)?[ \t]*$/) print NR
    }
  ' "$2"
}
doctor_review_policy() {
  local file decl hits line
  for file in "$ROOT/docs/05-operations/PR_REVIEW_WORKFLOW.md" "$ROOT/docs/05-operations/deployment/review-response-policy.md"; do
    [ -e "$file" ] || continue
    if [ ! -f "$file" ] || ! decl="$(review_policy_lines policy "$file")"; then
      emit SKIP 14 "正本を読めない（${file}）"; return
    fi
    [ -n "$decl" ] || continue
    if [ ! -e "$GLOBAL_CLAUDE" ]; then
      emit OK 14 "グローバル CLAUDE.md なし（正本 ${file}）"
    elif [ ! -f "$GLOBAL_CLAUDE" ] || ! hits="$(review_policy_lines global "$GLOBAL_CLAUDE")"; then
      emit SKIP 14 "グローバル CLAUDE.md を読めない（${GLOBAL_CLAUDE}）"
    elif [ -z "$hits" ]; then
      emit OK 14 "巡を区別しない Warning の修正指示なし（正本 ${file}）"
    else
      for line in $hits; do
        emit WARN 14 "$GLOBAL_CLAUDE:$line 巡の区別がない Warning の修正指示。正本 $file と照合する"
      done
    fi
    return
  done
  emit OK 14 "導入先に再レビューの対象を絞る宣言なし"
}
doctor_review_policy

# 15. v1 の同一 HEAD を 1 巡と数える。親リポジトリの記録を混ぜない。
doctor_rounds() {
  local common result cdup
  if ! cdup="$(git -C "$ROOT" rev-parse --show-cdup 2>/dev/null)" || [ -n "$cdup" ] ||
     ! common="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || [ -z "$common" ]; then
    emit SKIP 15 "git common dir を取得できない"; return
  fi
  if ! command -v python3 >/dev/null 2>&1; then emit SKIP 15 "python3 が必要"; return; fi
  if result="$(python3 -I -X utf8 - "$common/ff-review-rounds" <<'PY'
import datetime, pathlib, re, statistics, sys
directory = pathlib.Path(sys.argv[1])
counts, times, gaps = [], [], []
def day(epoch):
    return datetime.datetime.fromtimestamp(epoch, datetime.timezone.utc).date()
try:
    if directory.is_symlink():
        raise ValueError
    for path in directory.iterdir() if directory.exists() else ():
        if path.suffix != ".tsv":
            continue
        if path.is_symlink() or not path.is_file():
            raise ValueError
        with path.open(encoding="utf-8") as stream:
            if stream.readline().rstrip("\n") != "# ff-review-rounds v1":
                raise ValueError
            heads = {}
            for row in stream:
                if not row.strip():
                    continue
                if not re.fullmatch(r"[0-9]+\t[0-9a-f]{7,}\t[0-9]+\n?", row):
                    raise ValueError
                _, head, stamp = row.split("\t")
                # 期間は重複を含む全記録。巡の開始だけ初回の時刻を使う。
                times.append(int(stamp))
                heads.setdefault(head, int(stamp))
        if heads:
            starts = list(heads.values())
            counts.append(len(starts))
            for left, right in zip(starts, starts[1:]):
                if right and right < left:
                    raise ValueError
                gaps.append(right - left)
    if not counts:
        print("記録なし")
    else:
        n, total = len(counts), sum(counts)
        def rate(k):
            return sum(c >= k for c in counts) / n
        gap = f"{statistics.median(gaps):g}秒" if gaps else "対象なし"
        if 0 in times:  # rr_append は時刻を取得できなかった場合に 0 を記録する
            period, gap = "期間不明", "不明"
        else:
            period = f"{day(min(times))}〜{day(max(times))} UTC"
        print(f"{period} ブランチ={n} 合計={total} 平均={total/n:.2f} "
              f"2巡以上={rate(2):.1%} 3巡以上={rate(3):.1%} 間隔の中央値={gap}")
except (OSError, ValueError, OverflowError):
    sys.exit(1)
PY
  )" && [ -n "$result" ]; then emit INFO 15 "$result"
  else emit WARN 15 "巡回記録を集計できない（読み取り・形式・時刻を確認）"; fi
}
[ "$REVIEW_ROUNDS" -eq 0 ] || doctor_rounds

# 16. 固定の一問だけを空の作業場所から送る。認証情報を含み得る生の出力は表示しない。
doctor_probe_reviewer() {
  local result
  if [ "$OFFLINE" -eq 1 ]; then emit SKIP 16 "--offline のため応答確認なし"; return; fi
  if ! command -v python3 >/dev/null 2>&1; then emit SKIP 16 "python3 が必要"; return; fi
  result="$(python3 -I -X utf8 - "$1" <<'PY'
import os, shutil, subprocess, sys, tempfile
commands = {
    "claude-code": ["claude", "-p", "--tools", "", "--strict-mcp-config", "--no-session-persistence", "--output-format", "text"],
    "codex-cli": ["codex", "exec", "--ephemeral", "--sandbox", "read-only", "--skip-git-repo-check", "-"],
    "grok-cli": ["grok", "--sandbox", "read-only", "--output-format", "plain", "--prompt-file", "probe.txt"],
    "antigravity-cli": ["agy", "-p", "", "--input-format", "text", "--output-format", "text", "--sandbox", "--disable-slash-commands"],
}
args = commands[sys.argv[1]]
prompt = b"Reply only with REVIEWER_OK. Do not use tools.\n"
try:
    with tempfile.TemporaryDirectory() as tmp:
        # On Windows, which() before Python 3.12 always tries the working folder first, even with
        # NoDefaultCurrentDirectoryInExePath set. Look the CLI up from this empty folder instead.
        # Both paths may be relative, so make them absolute before the working folder changes again.
        tmp = os.path.abspath(tmp)
        os.chdir(tmp)
        exe = shutil.which(args[0])
        args[0] = os.path.abspath(exe or "")
        os.chdir(os.path.dirname(tmp))  # Windows cannot delete the working folder.
        if not exe:
            print("コマンドなし")
            sys.exit()
        if sys.argv[1] == "grok-cli":
            with open(os.path.join(tmp, "probe.txt"), "wb") as f:
                f.write(prompt)
        proc = subprocess.run(args, cwd=tmp, input=prompt, capture_output=True, timeout=30,
                              env=dict(os.environ, RETROSPECTIVE_MODE="off"))
        text = (proc.stdout + proc.stderr).lower()
        if proc.returncode == 0 and proc.stdout.strip() == b"REVIEWER_OK":
            print("ok")
        elif any(k in text for k in (b"unauthorized", b"login", b"not logged in", b"authentication", b"401",
                                     b"failed to authenticate", b"oauth session expired", b"could not be refreshed")):
            print("認証を確認")
        elif any(k in text for k in (b"rate limit", b"quota", b"429")):
            print("利用枠を確認")
        else:
            print(f"終了コード {proc.returncode}" if proc.returncode else "期待した返答なし")
except subprocess.TimeoutExpired:
    print("30 秒でタイムアウト")
except OSError:
    print("起動環境を確認")
PY
  )" || result="確認処理が失敗"
  if [ "$result" = ok ]; then emit OK 16 "$1 応答あり"
  else emit WARN 16 "$1 応答しない（${result}）"; fi
}
[ -z "$PROBE_REVIEWER" ] || doctor_probe_reviewer "$PROBE_REVIEWER"

# 受け皿が無いのに親無し Issue が溜まっている（検査 4・6 の組み合わせ）
if [ "${BUNDLE_OPEN:-}" = 0 ] && [ "${ORPHAN_COUNT:-0}" -gt 0 ]; then
  suggest 6 "テーマごとに create-issue --bundle で bundle を立て、親無しの Issue を scripts/link-sub-issues.sh で子へ付け替える（根拠の無いものは YAGNI コメントで close）" "open な bundle が 0 件 / 親無しの open Issue が ${ORPHAN_COUNT} 件（${REPO}）"
fi

# ---- 提案 ---------------------------------------------------------------------------
if [ -n "$SUGGESTIONS" ]; then
  printf '%s' "$SUGGESTIONS"
else
  printf 'SUGGEST\t-\t%s\n' "提案なし（根拠となる実測なし）"
fi

printf 'SUMMARY fail=%d warn=%d skip=%d\n' "$FAIL" "$WARN" "$SKIP"
[ "$FAIL" -eq 0 ]
