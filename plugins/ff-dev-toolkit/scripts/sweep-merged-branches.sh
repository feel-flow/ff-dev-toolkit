#!/usr/bin/env bash
#
# sweep-merged-branches.sh — 溜まったマージ済みローカルブランチと不要 worktree を安全に棚卸し・整理する
#
# 使い方:
#   sweep-merged-branches.sh [--dry-run] [--fetch] [--base <ブランチ>] [--prune-worktrees] [--remove-worktrees] [--github-input <絶対パス>]
#   sweep-merged-branches.sh --apply [--fetch] [--base <ブランチ>] [--prune-worktrees] [--remove-worktrees] [--recovery-log <パス>] [--github-input <絶対パス>]
#   sweep-merged-branches.sh --help
#
# 設計方針:
#   - 既定は dry-run（一覧と判定理由の表示のみ）。破壊的操作は --apply 明示時のみ実行する。
#   - ローカルブランチの削除対象は、次の 5 条件をすべて満たすものに厳格に限定する:
#       1. 保護ブランチ（develop / main / master / staging / staging/* / origin/HEAD / FF_MERGE_CLEANUP_PROTECT_BRANCHES / --base）でない
#       2. upstream が [gone]（リモート削除済み）である
#       3. どの worktree（main / linked）にもチェックアウトされていない
#       4. 紐づく OPEN PR が存在しない
#       5. GitHub の same-repo MERGED PR の headRefOid とローカル OID が完全一致する、
#          もしくは origin/<base> の祖先であることが確認できる
#   - gh が利用できない・認証切れ・OPEN PR 上限打ち切り等で PR 一覧の照合ができない場合は
#     fail-closed とし、どのブランチも worktree も削除せず SKIP として安全側（rc 2）で終了する。
#   - 削除実行時は復帰用ログ（ブランチ名・OID・復帰コマンド）を作業ツリー外の
#     FF_DEV_TOOLKIT_STATE_DIR 配下へ排他作成で記録する。
#   - ブランチ削除はチェックアウト不在を再確認のうえ git update-ref -d <ref> <期待OID> で
#     原子的に実行し、照合後の別コミット進行（TOCTOU）による誤削除を防ぐ。
#
# 終了コード:
#   0 = 正常完了（dry-run / apply 完了 / 候補 0 件 / --help）
#   1 = 致命的エラーで中断（引数/環境変数不正・git リポジトリ外・復帰ログ出力先不正・--fetch 失敗・plugin root ガード停止）
#   2 = 照合不能（gh 利用不可・認証切れ・OPEN PR 上限到達等）・--github-input 契約違反・一部削除失敗（PARTIAL）
#
# bash 3.2 互換（macOS 標準 /bin/bash）。連想配列・readarray を使わない。

set -Eeuo pipefail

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
ff_assert_script_plugin_root "${BASH_SOURCE[0]}" || exit 1
# ff-dev-toolkit-script-root-guard:end

# ---- 共通関数 ----------------------------------------------------------------

# 構造化一覧の列区切りは非空白文字（ASCII Unit Separator 0x1F）を使う。
# Bash の IFS=$'\t' read は連続するタブ（空欄）を 1 つに詰めるため列ずれを起こす。
US=$'\037'

die() {
  echo "❌ $*" >&2
  exit 1
}

print_usage() {
  cat <<'USAGE'
使い方:
  sweep-merged-branches.sh [オプション]               既定: dry-run（何も削除せず一覧と判定理由のみ表示）
  sweep-merged-branches.sh --apply [オプション]       安全条件を満たす候補を削除し、復帰ログを残す
  sweep-merged-branches.sh --help                     この使い方を表示する

オプション:
  --dry-run                何も削除せず、削除候補・SKIP（理由つき）・worktree 状態を一覧表示する（既定）
  --apply                  実際に削除を実行する（指定がない限り一切の削除を行わない）
  --fetch                  --apply 時に削除判定の前で git fetch --prune origin を実行する
  --base <ブランチ名>       祖先判定に使う origin/<ブランチ名> を明示する（省略時は origin/HEAD・develop・main・master を自動検出）
  --prune-worktrees        --apply と併用時、実体ディレクトリ消失済みの未ロック prunable worktree 参照を git worktree prune --expire now で整理する
  --remove-worktrees       --apply と併用時、マージ済み head を保持する clean かつ未ロックの残存 linked worktree も削除する
                           （未指定時は worktree を保持し、紐づくブランチも SKIP として保護する）
  --recovery-log <パス>     削除したブランチ名と OID の復帰ログ出力先（作業ツリー外の新規通常ファイルのみ。省略時は FF_DEV_TOOLKIT_STATE_DIR 配下）
  --github-input <絶対パス> GitHub ガード一覧（cleanup.merged-list / cleanup.open-list）の取得索引 JSON を読む
  --help, -h               この使い方を表示して終了する

ローカルブランチ削除の 5 条件（1 つでも満たさないものは SKIP して保持）:
  1. 保護ブランチ（develop / main / master / staging / staging/* / origin/HEAD / FF_MERGE_CLEANUP_PROTECT_BRANCHES / --base）でない
  2. upstream が [gone]（リモート削除済み）である
  3. どの worktree（main / linked）にもチェックアウトされていない（--remove-worktrees / --prune-worktrees で解消した分を除く）
  4. 紐づく OPEN PR が存在しない
  5. GitHub の same-repo MERGED PR の headRefOid とローカル OID が完全一致、
     もしくは origin/<base> の祖先であることが確認できる

環境変数:
  FF_MERGE_CLEANUP_PROTECT_BRANCHES  追加保護パターン（':' 区切り glob、既定 release/*、'none' で追加なし）
  FF_MERGE_CLEANUP_MERGED_PR_LIMIT   MERGED PR 照合上限（正の整数、既定 1000）
  FF_DEV_TOOLKIT_STATE_DIR           復帰ログの既定出力先ルート（既定 ~/.config/ff-dev-toolkit）

終了コード:
  0 = 正常完了（dry-run / apply 完了 / 候補 0 件）
  1 = 中断（引数/環境変数不正・git リポジトリ外・復帰ログ出力先不正・--fetch 失敗）
  2 = 照合不能（gh 利用不可・認証切れ・OPEN PR 上限到達等）・--github-input 契約違反・一部削除失敗（PARTIAL）
USAGE
}

resolved_dir() {
  local dir=""
  dir="$(CDPATH='' cd -P -- "$1" 2>/dev/null && pwd -P)" || return 1
  printf '%s\n' "$dir"
}

is_hardcoded_protected_branch() {
  case "$1" in
    develop|main|master|staging|staging/*) return 0 ;;
    *) return 1 ;;
  esac
}

matched_extra_protect_pattern() {
  local pat=""
  [ "${#PROTECT_EXTRA_PATTERNS[@]}" -gt 0 ] || return 1
  for pat in "${PROTECT_EXTRA_PATTERNS[@]}"; do
    # shellcheck disable=SC2254
    case "$1" in
      $pat) printf '%s\n' "$pat"; return 0 ;;
    esac
  done
  return 1
}

is_protected_branch() {
  local branch="$1"
  is_hardcoded_protected_branch "$branch" && return 0
  if [ -n "${DEFAULT_ORIGIN_BRANCH:-}" ] && [ "$branch" = "$DEFAULT_ORIGIN_BRANCH" ]; then
    return 0
  fi
  if [ -n "${BASE_BRANCH_OPT:-}" ] && [ "$branch" = "$BASE_BRANCH_OPT" ]; then
    return 0
  fi
  matched_extra_protect_pattern "$branch" >/dev/null
}

# 指定パス（未作成の親を含む）の実在する最も深い祖先ディレクトリを物理パス解決する
resolve_nearest_existing_dir() { # <dir>
  local cur="$1" parent=""
  while [ ! -d "$cur" ]; do
    parent="$(dirname -- "$cur")"
    [ "$parent" != "$cur" ] || return 1
    cur="$parent"
  done
  resolved_dir "$cur"
}

assert_outside_repo() { # <phys_dir> <label>
  local wt_root=""
  case "$1" in
    "$REPO_ROOT_REAL"|"$REPO_ROOT_REAL"/*)
      die "${2}が作業ツリー内です（ツリー外を指定してください）: ${1}"
      ;;
  esac
  for wt_root in ${ALL_WORKTREE_ROOTS_REAL[@]+"${ALL_WORKTREE_ROOTS_REAL[@]}"}; do
    [ -n "$wt_root" ] || continue
    case "$1" in
      "$wt_root"|"$wt_root"/*)
        die "${2}がリポジトリの worktree 内です（全 worktree の外を指定してください）: ${1}"
        ;;
    esac
  done
}

# 追跡ファイルに assume-unchanged (小文字) または skip-worktree (S) が付いていれば 0（失敗時も fail-closed で 0）
wt_has_hidden_index_flags() { # <wt_path>
  local out=""
  out="$(git -C "$1" ls-files -v 2>/dev/null)" || return 0
  grep -qE '^[a-zS] ' <<<"$out"
}

# main および全 linked worktree の gitdir から rebase / bisect 進行中のブランチ名を列挙する
collect_active_op_branches() { # <out_file>
  local out_file="$1" common_dir="" gd="" f="" val=""
  : > "$out_file"
  common_dir="$(git rev-parse --git-common-dir 2>/dev/null)" || return 1
  common_dir="$(resolved_dir "$common_dir")" || return 1
  for gd in "$common_dir" "$common_dir"/worktrees/*; do
    [ -d "$gd" ] || continue
    for f in "$gd/rebase-merge/head-name" "$gd/rebase-apply/head-name"; do
      if [ -f "$f" ] && [ -r "$f" ]; then
        IFS= read -r val < "$f" || true
        case "$val" in
          refs/heads/*) printf '%s\n' "${val#refs/heads/}" >> "$out_file" ;;
        esac
      fi
    done
    if [ -f "$gd/BISECT_START" ] && [ -r "$gd/BISECT_START" ]; then
      IFS= read -r val < "$gd/BISECT_START" || true
      if [ -n "$val" ]; then
        case "$val" in
          refs/heads/*) printf '%s\n' "${val#refs/heads/}" >> "$out_file" ;;
          *) printf '%s\n' "$val" >> "$out_file" ;;
        esac
      fi
    fi
  done
  return 0
}

# ---- Step 0: 引数解析（依存確認・mktemp より前） ------------------------------

APPLY=0
DRY_RUN_EXPLICIT=0
DO_FETCH=0
PRUNE_WORKTREES=0
REMOVE_WORKTREES=0
BASE_BRANCH_OPT=""
RECOVERY_LOG_OPT=""
github_input=""
ARG_ERROR=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
    --dry-run)
      DRY_RUN_EXPLICIT=1
      ;;
    --apply)
      APPLY=1
      ;;
    --fetch)
      DO_FETCH=1
      ;;
    --prune-worktrees)
      PRUNE_WORKTREES=1
      ;;
    --remove-worktrees)
      REMOVE_WORKTREES=1
      ;;
    --base)
      if [ "$#" -lt 2 ] || [ -z "$2" ] || [[ "$2" == -* ]]; then
        ARG_ERROR="--base にはブランチ名を指定してください。"
        break
      fi
      BASE_BRANCH_OPT="$2"
      shift
      ;;
    --recovery-log)
      if [ "$#" -lt 2 ] || [ -z "$2" ] || [[ "$2" == -* ]]; then
        ARG_ERROR="--recovery-log には出力先パスを指定してください。"
        break
      fi
      RECOVERY_LOG_OPT="$2"
      shift
      ;;
    --github-input)
      if [ "$#" -lt 2 ] || [ -z "$2" ]; then
        echo 'github-input: index argument missing' >&2
        exit 2
      fi
      github_input="$2"
      shift
      ;;
    -*)
      ARG_ERROR="不明なオプションです: ${1}"
      break
      ;;
    *)
      ARG_ERROR="不要な位置引数です: ${1}（PR 番号は不要です）"
      break
      ;;
  esac
  shift
done

if [ -z "$ARG_ERROR" ] && [ "$APPLY" = "1" ] && [ "$DRY_RUN_EXPLICIT" = "1" ]; then
  ARG_ERROR="--dry-run と --apply は同時に指定できません。"
fi

if [ -n "$ARG_ERROR" ]; then
  echo "❌ ${ARG_ERROR}" >&2
  print_usage >&2
  exit 1
fi

# ---- Step 0.5: 環境変数検証 ---------------------------------------------------

PROTECT_EXTRA_PATTERNS=()
PROTECT_RAW="${FF_MERGE_CLEANUP_PROTECT_BRANCHES:-}"
if [ -z "$PROTECT_RAW" ]; then
  PROTECT_EXTRA_PATTERNS=('release/*')
elif [ "$PROTECT_RAW" = "none" ]; then
  :
else
  PROTECT_REST="${PROTECT_RAW}:"
  while [ -n "$PROTECT_REST" ]; do
    PROTECT_ITEM="${PROTECT_REST%%:*}"
    PROTECT_REST="${PROTECT_REST#*:}"
    if [ -z "$PROTECT_ITEM" ]; then
      die "FF_MERGE_CLEANUP_PROTECT_BRANCHES に空のパターンがあります: '${PROTECT_RAW}'（先頭・末尾・連続する ':' を確認。追加の保護を無くす場合は 'none' を指定）"
    fi
    case "$PROTECT_ITEM" in
      [[:space:]]*|*[[:space:]])
        die "FF_MERGE_CLEANUP_PROTECT_BRANCHES のパターンに前後の空白があります: '${PROTECT_ITEM}'"
        ;;
      *[$' \t\n\r\v\f']*)
        # ブランチ名に使えない ASCII の空白だけを拒む（全角の空白は使えるので [[:space:]] にしない）
        die "FF_MERGE_CLEANUP_PROTECT_BRANCHES のパターンの途中に空白があります: '${PROTECT_ITEM}' — 区切りは ':' です（例: 'release/*:lts/*'）。空白で区切ると全体が 1 つのパターンになり、release/* も含めて何も保護しません"
        ;;
      *\[*|*\]*)
        die "FF_MERGE_CLEANUP_PROTECT_BRANCHES に文字クラス（[...]）を含むパターンがあります: '${PROTECT_ITEM}'"
        ;;
    esac
    PROTECT_EXTRA_PATTERNS+=("$PROTECT_ITEM")
  done
fi

MERGED_PR_LIMIT="${FF_MERGE_CLEANUP_MERGED_PR_LIMIT:-1000}"
if ! [[ "$MERGED_PR_LIMIT" =~ ^[1-9][0-9]*$ ]]; then
  die "FF_MERGE_CLEANUP_MERGED_PR_LIMIT は正の整数で指定してください: '${MERGED_PR_LIMIT}'（既定 1000）"
fi

OPEN_PR_LIMIT=1000

# ---- Step 0.6: 一時ディレクトリ・共有ヘルパ・リポジトリ確認・復帰ログ事前検証 --

SELF_DIR="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" \
  || die "スクリプトの配置ディレクトリを解決できません"
LIB_DIR="${SELF_DIR}/lib"

for _lib_name in shell-quote.sh gh-rest-fallback.sh git-network-limits.sh; do
  _lib_path="${LIB_DIR}/${_lib_name}"
  [ -f "$_lib_path" ] && [ ! -L "$_lib_path" ] && [ -r "$_lib_path" ] \
    || die "同梱ライブラリを読み込めません: ${_lib_path}"
  # shellcheck source=/dev/null
  . "$_lib_path" || die "同梱ライブラリの読み込みに失敗しました: ${_lib_path}"
done
unset _lib_name _lib_path

WORK_TMP="$(mktemp -d)" || die "mktemp -d に失敗しました"
trap 'rm -rf "$WORK_TMP"' EXIT

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "git リポジトリ内で実行してください"
REPO_ROOT_REAL="$(resolved_dir "$REPO_ROOT")" || die "リポジトリルートを解決できません: ${REPO_ROOT}"

ALL_WORKTREE_ROOTS_REAL=()
while IFS= read -r _wt_line; do
  case "$_wt_line" in
    worktree\ *)
      _wt_p="${_wt_line#worktree }"
      if [ -d "$_wt_p" ]; then
        _wt_r="$(resolved_dir "$_wt_p" || true)"
        [ -n "$_wt_r" ] && ALL_WORKTREE_ROOTS_REAL+=("$_wt_r")
      fi
      ;;
  esac
done < <(git worktree list --porcelain 2>/dev/null || true)
unset _wt_line _wt_p _wt_r

if [ -n "$BASE_BRANCH_OPT" ]; then
  git check-ref-format "refs/heads/${BASE_BRANCH_OPT}" >/dev/null 2>&1 \
    || die "--base のブランチ名が不正です: '${BASE_BRANCH_OPT}'"
fi

# 復帰ログ出力先の事前検証（最初の破壊的操作より前に必ず通す）。
# 作業ツリー内・symlink・既存ファイル/ディレクトリを拒否し、worktree 削除後の途中中断を防ぐ。
RECOVERY_LOG_DIR_REAL=""
RECOVERY_LOG_BASE=""

validate_recovery_log_target() {
  local target="" target_dir="" target_base="" state_dir="" nearest="" dir_real=""
  if [ -n "$RECOVERY_LOG_OPT" ]; then
    target="$RECOVERY_LOG_OPT"
    target_dir="$(dirname -- "$target")"
    target_base="$(basename -- "$target")"
    if [ -z "$target_base" ] || [ "$target_base" = "." ] || [ "$target_base" = ".." ] || [ "$target_base" = "/" ]; then
      die "--recovery-log にファイル名を指定してください: ${target}"
    fi
    if [ -L "$target" ]; then
      die "--recovery-log に symlink は指定できません: ${target}"
    fi
    if [ -e "$target" ]; then
      die "--recovery-log の指定パスは既に存在します（上書き保護のため新規パスを指定してください）: ${target}"
    fi
    if [ -d "$target_dir" ]; then
      dir_real="$(resolved_dir "$target_dir")" || die "復帰ログのディレクトリを解決できません: ${target_dir}"
      assert_outside_repo "$dir_real" "復帰ログの出力先"
      if [ "$APPLY" = "1" ] && [ ! -w "$dir_real" ]; then
        die "復帰ログのディレクトリに書き込み権限がありません: ${dir_real}"
      fi
      RECOVERY_LOG_DIR_REAL="$dir_real"
    else
      nearest="$(resolve_nearest_existing_dir "$target_dir")" || die "復帰ログの親ディレクトリを解決できません: ${target_dir}"
      assert_outside_repo "$nearest" "復帰ログの出力先"
      if [ "$APPLY" = "1" ]; then
        mkdir -p -- "$target_dir" || die "復帰ログのディレクトリを作成できません: ${target_dir}"
        dir_real="$(resolved_dir "$target_dir")" || die "復帰ログのディレクトリを解決できません: ${target_dir}"
        assert_outside_repo "$dir_real" "復帰ログの出力先"
        [ -w "$dir_real" ] || die "復帰ログのディレクトリに書き込み権限がありません: ${dir_real}"
        RECOVERY_LOG_DIR_REAL="$dir_real"
      fi
    fi
    RECOVERY_LOG_BASE="$target_base"
  elif [ "$APPLY" = "1" ]; then
    if [ -n "${FF_DEV_TOOLKIT_STATE_DIR:-}" ]; then
      state_dir="${FF_DEV_TOOLKIT_STATE_DIR}"
    elif [ -n "${HOME:-}" ]; then
      state_dir="${HOME}/.config/ff-dev-toolkit"
    else
      state_dir="${TMPDIR:-/tmp}/ff-dev-toolkit"
    fi
    target_dir="${state_dir}/logs"
    if [ -d "$target_dir" ]; then
      dir_real="$(resolved_dir "$target_dir")" || die "復帰ログのディレクトリを解決できません: ${target_dir}"
      assert_outside_repo "$dir_real" "復帰ログの出力先"
      [ -w "$dir_real" ] || die "復帰ログのディレクトリに書き込み権限がありません: ${dir_real}"
      RECOVERY_LOG_DIR_REAL="$dir_real"
    else
      nearest="$(resolve_nearest_existing_dir "$target_dir")" || die "復帰ログの親ディレクトリを解決できません: ${target_dir}"
      assert_outside_repo "$nearest" "復帰ログの出力先"
      [ -w "$nearest" ] || die "復帰ログの親ディレクトリに書き込み権限がありません: ${nearest}"
    fi
  fi
}

validate_recovery_log_target

if [ -n "$github_input" ]; then
  _gh_in_lib="${LIB_DIR}/github-input.sh"
  [ -f "$_gh_in_lib" ] && [ ! -L "$_gh_in_lib" ] && [ -r "$_gh_in_lib" ] || { echo 'github-input: helper missing' >&2; exit 2; }
  _gh_in_shebang=""
  IFS= read -r _gh_in_shebang <"$_gh_in_lib" || true
  case "$_gh_in_shebang" in *$'\r') echo 'github-input: helper shebang must use LF' >&2; exit 2 ;; esac
  # shellcheck source=/dev/null
  . "$_gh_in_lib" || exit 2
  github_input_is_absolute "$github_input" || { _github_input_error index '--github-input must be absolute'; exit 2; }
  github_repository="$(_github_input_repository)" || exit 2
  printf '{}\n' >"$WORK_TMP/github-position.json"
  unset _gh_in_lib _gh_in_shebang
fi

SUMMARY_NOTES=()

# ---- Step 0.7: 任意 fetch --prune（--apply 時のみ） ---------------------------

if [ "$DO_FETCH" = "1" ]; then
  if [ "$APPLY" = "1" ]; then
    ff_git_network_limits
    echo "⏳ git fetch --prune --no-tags origin '+refs/heads/*:refs/remotes/origin/*' を実行しています..."
    if ! FETCH_OUT="$(git fetch --prune --no-tags origin '+refs/heads/*:refs/remotes/origin/*' 2>&1)"; then
      die "git fetch --prune origin に失敗しました: ${FETCH_OUT}"
    fi
  else
    SUMMARY_NOTES+=("dry-run のため --fetch（git fetch --prune origin）は実行していません。")
  fi
fi

# ---- Step 0.8: デフォルトブランチと祖先判定用 origin/<base> 解決 ---------------

DEFAULT_ORIGIN_BRANCH=""
if _sym="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"; then
  case "$_sym" in
    origin/*) DEFAULT_ORIGIN_BRANCH="${_sym#origin/}" ;;
  esac
fi
unset _sym

BASE_REFS=()
add_base_ref_if_exists() {
  local ref="refs/remotes/origin/$1" existing=""
  git rev-parse --verify --quiet "$ref" >/dev/null 2>&1 || return 0
  for existing in ${BASE_REFS[@]+"${BASE_REFS[@]}"}; do
    [ "$existing" = "$ref" ] && return 0
  done
  BASE_REFS+=("$ref")
}

if [ -n "$BASE_BRANCH_OPT" ]; then
  if ! git rev-parse --verify --quiet "refs/remotes/origin/${BASE_BRANCH_OPT}" >/dev/null 2>&1; then
    die "指定されたベースブランチのリモート追跡 ref が見つかりません: refs/remotes/origin/${BASE_BRANCH_OPT}"
  fi
  BASE_REFS=("refs/remotes/origin/${BASE_BRANCH_OPT}")
else
  if [ -n "$DEFAULT_ORIGIN_BRANCH" ]; then
    add_base_ref_if_exists "$DEFAULT_ORIGIN_BRANCH"
  fi
  for _b in develop main master; do
    add_base_ref_if_exists "$_b"
  done
  unset _b
fi

is_ancestor_of_any_base() { # <local_oid> -> 0 if ancestor of any origin/<base>, stdout: matched base name
  local local_oid="$1" ref=""
  for ref in ${BASE_REFS[@]+"${BASE_REFS[@]}"}; do
    if git merge-base --is-ancestor -- "$local_oid" "$ref" >/dev/null 2>&1; then
      printf '%s\n' "${ref#refs/remotes/}"
      return 0
    fi
  done
  return 1
}

# ---- Step 1: GitHub PR ガード情報の取得（fail-closed） ------------------------

GUARDS_OK=1
GUARD_FAIL_REASON=""
MERGED_LIST="$WORK_TMP/merged.list"
OPEN_LIST="$WORK_TMP/open.list"
: > "$MERGED_LIST"
: > "$OPEN_LIST"

sweep_file_guard_list() { # <op> <state> <limit>
  jq -n --arg repository "$github_repository" --arg state "$2" --argjson limit "$3" \
    '{repository:$repository,state:$state,limit:$limit}' >"$WORK_TMP/github-scope.json" || return 2
  github_file_read "$github_input" "$1" "$WORK_TMP/github-scope.json" cleanup-guards "$WORK_TMP/github-position.json" \
    >"$WORK_TMP/github-list.json" || return 2
  if [ "$GITHUB_INPUT_LAST" = false ]; then
    _github_input_error "$1" 'guard list incomplete: last=false'; return 2
  fi
  if [ -n "$GITHUB_INPUT_HTTP_STATUS" ] && [ "$GITHUB_INPUT_HTTP_STATUS" != 200 ]; then
    _github_input_error "$1" 'guard list unavailable: non-200 HTTP status'; return 2
  fi
  if ! jq -e 'type == "array" and all(.[]; type == "object" and (.headRefName | type == "string" and length > 0))' "$WORK_TMP/github-list.json" >/dev/null; then
    _github_input_error "$1" 'required guard field: [].headRefName'; return 2
  fi
  if [ "$2" = merged ] && ! jq -e 'all(.[]; (.isCrossRepository | type == "boolean") and has("headRefOid"))' "$WORK_TMP/github-list.json" >/dev/null; then
    _github_input_error "$1" 'required guard field: [].isCrossRepository/headRefOid'; return 2
  fi
  cat "$WORK_TMP/github-list.json"
}

if ! command -v jq >/dev/null 2>&1; then
  GUARDS_OK=0
  GUARD_FAIL_REASON="jq が見つからないため GitHub PR 一覧を解釈できません"
elif [ -z "$github_input" ] && ! command -v gh >/dev/null 2>&1; then
  GUARDS_OK=0
  GUARD_FAIL_REASON="gh CLI が見つからないため MERGED / OPEN PR を照合できません"
else
  # GH_REPO が設定されていて origin のリポジトリと一致しない場合は別リポジトリの PR 一覧で誤判定しないよう fail-closed
  if [ -z "$github_input" ] && [ -n "${GH_REPO:-}" ]; then
    _orig_url="$(git config --get remote.origin.url 2>/dev/null || true)"
    if [ -n "$_orig_url" ] && ff_gh_parse_repo_spec "$_orig_url"; then
      # shellcheck disable=SC2154
      _orig_repo="$(printf '%s' "${_ff_gh_resolved_repo:-}" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
      # shellcheck disable=SC2154
      _orig_host="$(printf '%s' "${_ff_gh_resolved_host:-}" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
      if ff_gh_parse_repo_spec "$GH_REPO"; then
        _gh_repo="$(printf '%s' "${_ff_gh_resolved_repo:-}" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
        _gh_host="$(printf '%s' "${_ff_gh_resolved_host:-}" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
        if [ "$_orig_repo" != "$_gh_repo" ] || [ "$_orig_host" != "$_gh_host" ]; then
          GUARDS_OK=0
          GUARD_FAIL_REASON="GH_REPO (${GH_REPO}) が origin リポジトリ (${_orig_url}) と一致しません"
        fi
      else
        GUARDS_OK=0
        GUARD_FAIL_REASON="GH_REPO (${GH_REPO}) の形式を解釈できません"
      fi
    fi
    unset _orig_url _orig_repo _orig_host _gh_repo _gh_host
  fi
fi

if [ "$GUARDS_OK" = "1" ]; then
  GH_MERGED_JSON=""
  GH_OPEN_JSON=""
  sw_merged_rc=0
  sw_merged_err="$WORK_TMP/gh-merged.err"
  : > "$sw_merged_err"
  if [ -n "$github_input" ]; then
    GH_MERGED_JSON="$(sweep_file_guard_list cleanup.merged-list merged "$MERGED_PR_LIMIT" 2>"$sw_merged_err")" || sw_merged_rc=$?
  else
    GH_MERGED_JSON="$(gh pr list --state merged --limit "$MERGED_PR_LIMIT" --json headRefName,headRefOid,isCrossRepository,baseRefName 2>"$sw_merged_err")" || sw_merged_rc=$?
    if [ "$sw_merged_rc" -ne 0 ]; then
      sw_merged_err_text="$(cat "$sw_merged_err" 2>/dev/null || true)"
      if ff_gh_is_graphql_unavailable "$sw_merged_err_text"; then
        sw_merged_rest_err="$WORK_TMP/merged-list-rest.err"
        if GH_MERGED_JSON="$(ff_gh_rest_pr_list merged "$MERGED_PR_LIMIT" "" "$PWD" "$sw_merged_rest_err")"; then
          sw_merged_rc=0
          SUMMARY_NOTES+=("GraphQL が利用できないため REST API でマージ済み PR 一覧を取得しました。")
        else
          sw_merged_rest_msg="$(cat "$sw_merged_rest_err" 2>/dev/null || true)"
          printf '%s\n' "REST API フォールバック失敗（${sw_merged_rest_msg:-不明}）" > "$sw_merged_err"
        fi
      fi
    fi
  fi

  if [ "$sw_merged_rc" -ne 0 ]; then
    GUARDS_OK=0
    GUARD_FAIL_REASON="MERGED PR 一覧の取得に失敗しました: $(tr '\n' ' ' < "$sw_merged_err")"
  elif ! printf '%s' "$GH_MERGED_JSON" | jq -e 'type == "array" and all(.[]; type == "object" and (.headRefName | type == "string" and length > 0) and (.isCrossRepository | type == "boolean") and has("headRefOid"))' >/dev/null 2>&1; then
    GUARDS_OK=0
    GUARD_FAIL_REASON="MERGED PR 一覧の JSON 形式が不正です"
  else
    sw_open_rc=0
    sw_open_err="$WORK_TMP/gh-open.err"
    : > "$sw_open_err"
    if [ -n "$github_input" ]; then
      GH_OPEN_JSON="$(sweep_file_guard_list cleanup.open-list open "$OPEN_PR_LIMIT" 2>"$sw_open_err")" || sw_open_rc=$?
    else
      GH_OPEN_JSON="$(gh pr list --state open --limit "$OPEN_PR_LIMIT" --json headRefName 2>"$sw_open_err")" || sw_open_rc=$?
      if [ "$sw_open_rc" -ne 0 ]; then
        sw_open_err_text="$(cat "$sw_open_err" 2>/dev/null || true)"
        if ff_gh_is_graphql_unavailable "$sw_open_err_text"; then
          sw_open_rest_err="$WORK_TMP/open-list-rest.err"
          if GH_OPEN_JSON="$(ff_gh_rest_pr_list open "$OPEN_PR_LIMIT" "" "$PWD" "$sw_open_rest_err")"; then
            sw_open_rc=0
            SUMMARY_NOTES+=("GraphQL が利用できないため REST API で OPEN PR 一覧を取得しました。")
          else
            sw_open_rest_msg="$(cat "$sw_open_rest_err" 2>/dev/null || true)"
            printf '%s\n' "REST API フォールバック失敗（${sw_open_rest_msg:-不明}）" > "$sw_open_err"
          fi
        fi
      fi
    fi

    if [ "$sw_open_rc" -ne 0 ]; then
      GUARDS_OK=0
      GUARD_FAIL_REASON="OPEN PR 一覧の取得に失敗しました: $(tr '\n' ' ' < "$sw_open_err")"
    elif ! printf '%s' "$GH_OPEN_JSON" | jq -e 'type == "array" and all(.[]; type == "object" and (.headRefName | type == "string" and length > 0))' >/dev/null 2>&1; then
      GUARDS_OK=0
      GUARD_FAIL_REASON="OPEN PR 一覧の JSON 形式が不正です"
    else
      OPEN_FETCHED_COUNT="$(printf '%s' "$GH_OPEN_JSON" | jq 'length' 2>/dev/null || echo "$OPEN_PR_LIMIT")"
      if [ "$OPEN_FETCHED_COUNT" -ge "$OPEN_PR_LIMIT" ]; then
        # OPEN PR 一覧が取得上限に到達すると 1001 件目以降の OPEN PR 保護が欠落するため fail-closed
        GUARDS_OK=0
        GUARD_FAIL_REASON="OPEN PR 一覧が取得上限（${OPEN_PR_LIMIT} 件）に達したため OPEN PR 不在を保証できません"
      else
        MERGED_FETCHED_COUNT="$(printf '%s' "$GH_MERGED_JSON" | jq 'length' 2>/dev/null || echo 0)"
        if [ "$MERGED_FETCHED_COUNT" -ge "$MERGED_PR_LIMIT" ]; then
          SUMMARY_NOTES+=("マージ済み PR の照合は上限 ${MERGED_PR_LIMIT} 件で打ち切っています（上限は FF_MERGE_CLEANUP_MERGED_PR_LIMIT で変更可）。")
        fi
        printf '%s' "$GH_MERGED_JSON" \
          | jq -r '.[] | select(.isCrossRepository == false) | "\(.headRefName)\t\(.headRefOid)"' \
          | LC_ALL=C sort -u > "$MERGED_LIST"
        printf '%s' "$GH_OPEN_JSON" | jq -r '.[].headRefName' \
          | LC_ALL=C sort -u > "$OPEN_LIST"
      fi
    fi
  fi
fi

# ローカルブランチのマージ済み証拠を照合する（GUARDS_OK=1 かつ OPEN PR なし前提）。
# 条件 5: same-repo MERGED PR の (headRefName, headRefOid) 完全一致、または origin/<base> の祖先のみ。
# stdout: "ok<US><理由コード><US><人間向け理由>" または "no<US><理由コード><US><人間向け理由>"
branch_merged_evidence() { # <branch> <local_oid>
  local branch="$1" local_oid="$2" matched_base=""
  if grep -qxF -- "$(printf '%s\t%s' "$branch" "$local_oid")" "$MERGED_LIST"; then
    printf 'ok%smerged_pr_oid_match%sMERGED PR の headRefOid と一致\n' "$US" "$US"
    return 0
  fi
  if matched_base="$(is_ancestor_of_any_base "$local_oid")"; then
    printf 'ok%sbase_ancestor%s%s の祖先（マージ済み）\n' "$US" "$US" "$matched_base"
    return 0
  fi
  if grep -qxF -- "$(printf '%s\tnull' "$branch")" "$MERGED_LIST"; then
    printf 'no%smerged_oid_null%sMERGED PR 一覧の headRefOid が null で照合不能\n' "$US" "$US"
    return 0
  fi
  printf 'no%sunmerged_or_oid_mismatch%s未マージまたは MERGED PR と OID 不一致\n' "$US" "$US"
}

# ---- Step 2: ブランチ ref 情報の収集 -----------------------------------------

BRANCH_REFS_US="$WORK_TMP/branch_refs.us"
if ! git for-each-ref \
  --format='%(refname:short)%1f%(upstream)%1f%(upstream:track)%1f%(objectname)' \
  refs/heads/ > "$BRANCH_REFS_US"; then
  die "ローカルブランチ一覧の取得に失敗しました"
fi

# dry-run では、明示した保護パターンのうちどのブランチにも一致しないものを名指しする（区切りの間違いの
# 手掛かり）。通信はせず、手元のブランチとリモート追跡ブランチだけを見る。読めない回は「無い」と言わない
if [ "$APPLY" != "1" ] && [ -n "$PROTECT_RAW" ] \
  && _names="$(git for-each-ref --format='%(refname:lstrip=2)' refs/heads/ \
    && git for-each-ref --format='%(refname:lstrip=3)' refs/remotes/origin/)"; then
  for _pat in ${PROTECT_EXTRA_PATTERNS[@]+"${PROTECT_EXTRA_PATTERNS[@]}"}; do
    _hit=0
    while IFS= read -r _name; do
      # shellcheck disable=SC2254
      case "$_name" in $_pat) _hit=1; break ;; esac
    done <<< "$_names"
    [ "$_hit" = "1" ] || SUMMARY_NOTES+=("保護パターン '${_pat}' に一致するブランチはありません（区切りは ':' です。空白や ',' では区切れません。まだ fetch していないリモートのブランチは見ていません）")
  done
fi
unset _names _pat _hit _name

lookup_branch_ref_info() { # <branch> -> stdout: upstream<US>track<US>oid
  LC_ALL=C BRANCH="$1" awk -F "$(printf '\037')" 'BEGIN { us = sprintf("%c", 31) } $1 == ENVIRON["BRANCH"] { print $2 us $3 us $4; exit }' "$BRANCH_REFS_US"
}

# ---- Step 3: worktree の棚卸し（と --apply 時の明示オプション実行） -----------

parse_worktrees_to_us() { # <output_us>
  # 列（0x1F 区切り）: is_main(1|0) / path / branch(空=detached) / head_oid / locked(0|1) / lock_reason / prunable(0|1) / prunable_reason
  local out_file="$1" raw_file="$WORK_TMP/worktree_porcelain.raw"
  if ! git worktree list --porcelain > "$raw_file" 2>"$WORK_TMP/worktree_porcelain.err"; then
    die "git worktree list --porcelain に失敗しました: $(cat "$WORK_TMP/worktree_porcelain.err" 2>/dev/null || true)"
  fi
  awk '
    BEGIN { us = sprintf("%c", 31) }
    function flush_block() {
      if (wt_path == "") return
      idx++
      is_main = (idx == 1) ? 1 : 0
      printf "%d%s%s%s%s%s%s%s%d%s%s%s%d%s%s\n", is_main, us, wt_path, us, wt_branch, us, wt_head, us, wt_locked, us, wt_lock_reason, us, wt_prunable, us, wt_prunable_reason
      wt_path = ""; wt_branch = ""; wt_head = ""; wt_locked = 0; wt_lock_reason = ""; wt_prunable = 0; wt_prunable_reason = ""
    }
    /^worktree / {
      flush_block()
      wt_path = substr($0, 10)
      next
    }
    /^HEAD / {
      wt_head = substr($0, 6)
      next
    }
    /^branch refs\/heads\// {
      wt_branch = substr($0, 19)
      next
    }
    /^locked$/ {
      wt_locked = 1
      next
    }
    /^locked / {
      wt_locked = 1
      wt_lock_reason = substr($0, 8)
      next
    }
    /^prunable$/ {
      wt_prunable = 1
      next
    }
    /^prunable / {
      wt_prunable = 1
      wt_prunable_reason = substr($0, 10)
      next
    }
    /^$/ {
      flush_block()
      next
    }
    END {
      flush_block()
    }
  ' "$raw_file" > "$out_file"
}

WT_LIST_US="$WORK_TMP/worktrees.us"
parse_worktrees_to_us "$WT_LIST_US"

WT_REPORT_LINES=()
WT_PRUNE_CANDIDATES=()
WT_PRUNABLE_WITH_DIR=0
WT_REMOVE_CANDIDATES_US="$WORK_TMP/wt_remove_candidates.us" # path / branch / oid / evidence
: > "$WT_REMOVE_CANDIDATES_US"
WT_FREED_BRANCHES="$WORK_TMP/wt_freed_branches.list"
: > "$WT_FREED_BRANCHES"

PRUNED_WORKTREES=()
REMOVED_WORKTREES=()
FAILED_ITEMS=()

while IFS="$US" read -r wt_is_main wt_path wt_branch _wt_head wt_locked wt_lock_reason wt_prunable _wt_prunable_reason; do
  : "$_wt_head" "$_wt_prunable_reason"
  [ -n "$wt_path" ] || continue
  [ "$wt_is_main" = "1" ] && continue

  wt_branch_disp="${wt_branch:-(detached HEAD)}"
  wt_state=""
  wt_action=""

  if [ "$wt_prunable" = "1" ] && [ -d "$wt_path" ]; then
    wt_state="prunable"
    WT_PRUNABLE_WITH_DIR=1
    wt_action="SKIP (ディレクトリ残存だが prunable: index 保護のため手動確認)"
  elif [ ! -d "$wt_path" ]; then
    wt_state="prunable"
    if [ "$wt_locked" = "1" ]; then
      wt_action="SKIP (locked: ${wt_lock_reason:-理由なし})"
    elif [ "$GUARDS_OK" != "1" ]; then
      wt_action="SKIP (GitHub PR 照合不能のため保持)"
    else
      WT_PRUNE_CANDIDATES+=("$wt_path")
      if [ "$PRUNE_WORKTREES" = "1" ]; then
        if [ "$APPLY" = "1" ]; then
          wt_action="PRUNE 対象（--prune-worktrees により整理）"
        else
          wt_action="PRUNE 候補（dry-run: --apply --prune-worktrees で整理）"
          if [ -n "$wt_branch" ]; then
            printf '%s\n' "$wt_branch" >> "$WT_FREED_BRANCHES"
          fi
        fi
      else
        wt_action="PRUNE 候補（保持: 整理するには --apply --prune-worktrees を指定）"
      fi
    fi
  else
    wt_status_err="$WORK_TMP/wt_status.err"
    wt_status_out=""
    wt_status_rc=0
    wt_status_out="$(git -C "$wt_path" -c status.showUntrackedFiles=normal status --porcelain 2>"$wt_status_err")" || wt_status_rc=$?
    wt_status_stderr="$(awk 'NF { print }' "$wt_status_err" 2>/dev/null || true)"

    if [ "$wt_status_rc" -ne 0 ] || [ -n "$wt_status_stderr" ]; then
      wt_state="error"
      wt_action="SKIP (作業ツリーの状態を確認できない: fail-closed)"
    elif [ -n "$wt_status_out" ]; then
      wt_state="dirty"
      wt_action="SKIP (dirty: 未コミット変更があるため削除候補から除外)"
    elif wt_has_hidden_index_flags "$wt_path"; then
      wt_state="dirty"
      wt_action="SKIP (dirty: assume-unchanged または skip-worktree フラグ付きファイルがあるため除外)"
    else
      wt_state="clean"
      wt_real="$(resolved_dir "$wt_path" || true)"
      if [ "$wt_locked" = "1" ]; then
        wt_action="SKIP (locked: ${wt_lock_reason:-理由なし})"
      elif [ -z "$wt_real" ]; then
        wt_action="SKIP (worktree パスを解決できないため保持: fail-closed)"
      elif [ "$wt_real" = "$REPO_ROOT_REAL" ]; then
        wt_action="SKIP (現在の作業ディレクトリのため保持)"
      elif [ -z "$wt_branch" ]; then
        wt_action="SKIP (detached HEAD のため保持)"
      elif is_protected_branch "$wt_branch"; then
        wt_action="SKIP (保護ブランチのため保持)"
      elif [ "$GUARDS_OK" != "1" ]; then
        wt_action="SKIP (GitHub PR 照合不能のため保持)"
      elif grep -qxF -- "$wt_branch" "$OPEN_LIST"; then
        wt_action="SKIP (OPEN PR が存在するため保持)"
      else
        wt_ref_info="$(lookup_branch_ref_info "$wt_branch")"
        IFS="$US" read -r _wt_up wt_track wt_local_oid <<EOF
$wt_ref_info
EOF
        : "$_wt_up"
        if [ "$wt_track" != "[gone]" ]; then
          wt_action="SKIP (upstream が [gone] でないため保持)"
        elif [ -z "$wt_local_oid" ]; then
          wt_action="SKIP (ローカル OID を確認できないため保持)"
        else
          ev_line="$(branch_merged_evidence "$wt_branch" "$wt_local_oid")"
          IFS="$US" read -r ev_status _ev_code ev_human <<EOF
$ev_line
EOF
          : "$_ev_code"
          if [ "$ev_status" != "ok" ]; then
            wt_action="SKIP (${ev_human})"
          else
            printf '%s%s%s%s%s%s%s\n' "$wt_path" "$US" "$wt_branch" "$US" "$wt_local_oid" "$US" "$ev_human" >> "$WT_REMOVE_CANDIDATES_US"
            if [ "$REMOVE_WORKTREES" = "1" ]; then
              if [ "$APPLY" = "1" ]; then
                wt_action="REMOVE 対象（${ev_human}。--remove-worktrees により削除）"
              else
                wt_action="REMOVE 候補（${ev_human}。dry-run: --apply --remove-worktrees で削除）"
                printf '%s\n' "$wt_branch" >> "$WT_FREED_BRANCHES"
              fi
            else
              wt_action="REMOVE 候補（${ev_human}。保持: 削除するには --apply --remove-worktrees を指定）"
            fi
          fi
        fi
      fi
    fi
  fi

  WT_REPORT_LINES+=("${wt_path} | 状態: ${wt_state} | ブランチ: ${wt_branch_disp} | 判定: ${wt_action}")
done < "$WT_LIST_US"

# --apply 時の worktree 整理実行（GUARDS_OK=1 のみ）
WT_MODIFIED=0
if [ "$APPLY" = "1" ] && [ "$GUARDS_OK" = "1" ] && [ "$PRUNE_WORKTREES" = "1" ] && [ "${#WT_PRUNE_CANDIDATES[@]}" -gt 0 ]; then
  if [ "$WT_PRUNABLE_WITH_DIR" = "1" ]; then
    FAILED_ITEMS+=("ディレクトリが残存する prunable worktree が存在するため、index 保護のため git worktree prune をスキップしました")
  elif PRUNE_OUT="$(git worktree prune --expire now 2>&1)"; then
    WT_AFTER_PRUNE_US="$WORK_TMP/worktrees_after_prune.us"
    parse_worktrees_to_us "$WT_AFTER_PRUNE_US"
    WT_AFTER_PATHS="$WORK_TMP/worktrees_after_prune.paths"
    awk -F "$(printf '\037')" '{ print $2 }' "$WT_AFTER_PRUNE_US" > "$WT_AFTER_PATHS"
    for _p in "${WT_PRUNE_CANDIDATES[@]}"; do
      if grep -qxF -- "$_p" "$WT_AFTER_PATHS"; then
        FAILED_ITEMS+=("worktree prune 後も参照が残存しています: ${_p}")
      else
        PRUNED_WORKTREES+=("$_p")
        WT_MODIFIED=1
      fi
    done
    unset _p
  else
    FAILED_ITEMS+=("worktree prune 失敗: ${PRUNE_OUT}")
  fi
fi

if [ "$APPLY" = "1" ] && [ "$GUARDS_OK" = "1" ] && [ "$REMOVE_WORKTREES" = "1" ] && [ -s "$WT_REMOVE_CANDIDATES_US" ]; then
  while IFS="$US" read -r rm_path rm_branch rm_oid _rm_ev; do
    : "$_rm_ev"
    [ -n "$rm_path" ] || continue
    # 削除直前の TOCTOU 再照合（HEAD / branch / clean / hidden index flags）
    cur_ref="$(git -C "$rm_path" symbolic-ref --quiet HEAD 2>/dev/null || true)"
    cur_oid="$(git -C "$rm_path" rev-parse --verify HEAD 2>/dev/null || true)"
    cur_status="$(git -C "$rm_path" -c status.showUntrackedFiles=normal status --porcelain 2>&1 || printf '__ERR__')"
    if [ "$cur_ref" != "refs/heads/${rm_branch}" ] || [ "$cur_oid" != "$rm_oid" ] || [ -n "$cur_status" ] || wt_has_hidden_index_flags "$rm_path"; then
      FAILED_ITEMS+=("worktree 削除スキップ（削除直前の状態が変化）: ${rm_path} (${rm_branch})")
      continue
    fi
    if RM_OUT="$(git worktree remove -- "$rm_path" 2>&1)"; then
      REMOVED_WORKTREES+=("${rm_path} (${rm_branch})")
      WT_MODIFIED=1
    else
      FAILED_ITEMS+=("worktree 削除失敗: ${rm_path} (${rm_branch}): ${RM_OUT}")
    fi
  done < "$WT_REMOVE_CANDIDATES_US"
fi

# apply で worktree 整理を実行した場合は、最新の worktree 一覧を再取得して保持判定に反映する
if [ "$WT_MODIFIED" = "1" ]; then
  parse_worktrees_to_us "$WT_LIST_US"
fi

# ブランチ -> 保持中 worktree パス（最新）のマップ（0x1F 区切り）
WT_HELD_US="$WORK_TMP/wt_held_branches.us"
awk -F "$(printf '\037')" 'BEGIN { us = sprintf("%c", 31) } $3 != "" { print $3 us $2 us $7 }' "$WT_LIST_US" > "$WT_HELD_US"

# rebase / bisect 進行中ブランチ一覧
ACTIVE_OP_BRANCHES="$WORK_TMP/active_op_branches.list"
collect_active_op_branches "$ACTIVE_OP_BRANCHES" || die "worktree の rebase/bisect 状態を確認できません"

# ---- Step 4: ローカルブランチの棚卸し判定 -------------------------------------

CURRENT_BRANCH="$(git branch --show-current 2>/dev/null || true)"

CANDIDATE_BRANCHES_US="$WORK_TMP/candidate_branches.us" # branch / oid / code / human_reason
: > "$CANDIDATE_BRANCHES_US"
SKIPPED_BRANCH_LINES=()

while IFS="$US" read -r b_name b_upstream b_track b_oid; do
  [ -n "$b_name" ] || continue

  # 0. シンボリック ref（refs/heads/<alias> -> refs/heads/main 等）は絶対に削除対象にしない
  if git symbolic-ref --quiet "refs/heads/${b_name}" >/dev/null 2>&1; then
    SKIPPED_BRANCH_LINES+=("${b_name}: シンボリック ref のため保持")
    continue
  fi

  # 1. 保護ブランチ
  if is_protected_branch "$b_name"; then
    SKIPPED_BRANCH_LINES+=("${b_name}: 保護ブランチ")
    continue
  fi

  # 2. 現在のブランチ・rebase/bisect 進行中・worktree 保持中
  if [ -n "$CURRENT_BRANCH" ] && [ "$b_name" = "$CURRENT_BRANCH" ]; then
    SKIPPED_BRANCH_LINES+=("${b_name}: 現在のブランチ（チェックアウト中）")
    continue
  fi

  if grep -qxF -- "$b_name" "$ACTIVE_OP_BRANCHES"; then
    SKIPPED_BRANCH_LINES+=("${b_name}: worktree 保持中（rebase / bisect 進行中）")
    continue
  fi

  held_line="$(LC_ALL=C BRANCH="$b_name" awk -F "$(printf '\037')" 'BEGIN { us = sprintf("%c", 31) } $1 == ENVIRON["BRANCH"] { print $2 us $3; exit }' "$WT_HELD_US" || true)"
  if [ -n "$held_line" ]; then
    # dry-run で --prune-worktrees / --remove-worktrees により解放予定のブランチでなければ保持
    if [ "$APPLY" != "1" ] && grep -qxF -- "$b_name" "$WT_FREED_BRANCHES"; then
      :
    else
      IFS="$US" read -r held_path held_prunable <<EOF
$held_line
EOF
      if [ "$held_prunable" = "1" ]; then
        SKIPPED_BRANCH_LINES+=("${b_name}: worktree 保持中（prunable: ${held_path}。--apply --prune-worktrees で参照整理可）")
      else
        SKIPPED_BRANCH_LINES+=("${b_name}: worktree 保持中 (${held_path})")
      fi
      continue
    fi
  fi

  # 3. upstream が [gone]
  if [ "$b_track" != "[gone]" ]; then
    if [ -z "$b_upstream" ]; then
      SKIPPED_BRANCH_LINES+=("${b_name}: upstream 未設定（[gone] でない）")
    else
      SKIPPED_BRANCH_LINES+=("${b_name}: upstream が [gone] でない（${b_upstream}${b_track:+ ${b_track}}）")
    fi
    continue
  fi

  # 4. GitHub PR ガード情報の成立確認（fail-closed）
  if [ "$GUARDS_OK" != "1" ]; then
    SKIPPED_BRANCH_LINES+=("${b_name}: GitHub PR 照合不能（fail-closed: ${GUARD_FAIL_REASON}）")
    continue
  fi

  # 5. OPEN PR の不在確認
  if grep -qxF -- "$b_name" "$OPEN_LIST"; then
    SKIPPED_BRANCH_LINES+=("${b_name}: OPEN PR が存在")
    continue
  fi

  # 6. MERGED PR OID 一致または origin/<base> 祖先確認
  ev_line="$(branch_merged_evidence "$b_name" "$b_oid")"
  IFS="$US" read -r ev_status ev_code ev_human <<EOF
$ev_line
EOF

  if [ "$ev_status" = "ok" ]; then
    printf '%s%s%s%s%s%s%s\n' "$b_name" "$US" "$b_oid" "$US" "$ev_code" "$US" "$ev_human" >> "$CANDIDATE_BRANCHES_US"
  else
    SKIPPED_BRANCH_LINES+=("${b_name}: ${ev_human}")
  fi
done < "$BRANCH_REFS_US"

# ---- Step 5: --apply 時の原子的削除実行と復帰ログ記録 -------------------------

DELETED_BRANCH_LINES=()
CANDIDATE_BRANCH_LINES=()
RECOVERY_LOG_PATH=""

prepare_recovery_log() {
  local target_dir="" state_dir="" ts=""
  if [ -n "$RECOVERY_LOG_OPT" ]; then
    RECOVERY_LOG_PATH="${RECOVERY_LOG_DIR_REAL}/${RECOVERY_LOG_BASE}"
    [ ! -L "$RECOVERY_LOG_PATH" ] || die "復帰ログの出力先が symlink です: ${RECOVERY_LOG_PATH}"
    # set -C (noclobber) により既存ファイルや作成競合を排他拒否する
    ( set -C; printf 'deleted_at\tbranch\toid\treason\trestore_command\n' > "$RECOVERY_LOG_PATH" ) \
      || die "復帰ログを排他作成できません（既存ファイルまたは書き込み不可）: ${RECOVERY_LOG_PATH}"
  else
    if [ -n "$RECOVERY_LOG_DIR_REAL" ]; then
      target_dir="$RECOVERY_LOG_DIR_REAL"
    else
      if [ -n "${FF_DEV_TOOLKIT_STATE_DIR:-}" ]; then
        state_dir="${FF_DEV_TOOLKIT_STATE_DIR}"
      elif [ -n "${HOME:-}" ]; then
        state_dir="${HOME}/.config/ff-dev-toolkit"
      else
        state_dir="${TMPDIR:-/tmp}/ff-dev-toolkit"
      fi
      target_dir="${state_dir}/logs"
      mkdir -p -- "$target_dir" || die "復帰ログのディレクトリを作成できません: ${target_dir}"
      target_dir="$(resolved_dir "$target_dir")" || die "復帰ログのディレクトリを解決できません: ${target_dir}"
      assert_outside_repo "$target_dir" "復帰ログの出力先"
    fi
    ts="$(date -u '+%Y%m%dT%H%M%SZ')"
    RECOVERY_LOG_PATH="$(mktemp "${target_dir}/sweep-merged-branches-recovery-${ts}.XXXXXX")" \
      || die "復帰ログを作成できません: ${target_dir}"
    printf 'deleted_at\tbranch\toid\treason\trestore_command\n' > "$RECOVERY_LOG_PATH" \
      || die "復帰ログへ書き込めません: ${RECOVERY_LOG_PATH}"
  fi
}

# 削除直前に最新 worktree 一覧および rebase / bisect 進行中でブランチが使用されていないことを再確認する
branch_checked_out_now() { # <branch> -> 0 if in use in any worktree or if check fails (fail-closed)
  local branch="$1" wt_out="" op_now="$WORK_TMP/active_op_now.list"
  wt_out="$(git worktree list --porcelain 2>/dev/null)" || return 0
  if grep -qxF -- "branch refs/heads/${branch}" <<<"$wt_out"; then
    return 0
  fi
  collect_active_op_branches "$op_now" || return 0
  grep -qxF -- "$branch" "$op_now"
}

if [ -s "$CANDIDATE_BRANCHES_US" ]; then
  if [ "$APPLY" = "1" ]; then
    prepare_recovery_log
    while IFS="$US" read -r c_branch c_oid c_code c_human; do
      [ -n "$c_branch" ] || continue
      if git symbolic-ref --quiet "refs/heads/${c_branch}" >/dev/null 2>&1; then
        FAILED_ITEMS+=("${c_branch}: シンボリック ref のため保護")
        continue
      fi
      if branch_checked_out_now "$c_branch"; then
        FAILED_ITEMS+=("${c_branch}: 削除直前に worktree でチェックアウトまたは rebase/bisect 中になったか状態を確認できないため保護")
        continue
      fi
      # git update-ref --no-deref -d <ref> <old_oid> はシンボリック ref を辿らず期待 OID 一致時のみ原子的に削除する（TOCTOU 対策）
      if DEL_OUT="$(git update-ref --no-deref -d "refs/heads/${c_branch}" "$c_oid" 2>&1)"; then
        git config --local --remove-section "branch.${c_branch}" >/dev/null 2>&1 || true
        del_ts="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
        restore_cmd="$(ff_shell_argv git branch "$c_branch" "$c_oid")"
        DELETED_BRANCH_LINES+=("${c_branch} (${c_oid:0:10} / ${c_human})")
        if ! printf '%s\t%s\t%s\t%s\t%s\n' "$del_ts" "$c_branch" "$c_oid" "$c_code" "$restore_cmd" >> "$RECOVERY_LOG_PATH"; then
          FAILED_ITEMS+=("${c_branch}: 削除後に復帰ログへの追記に失敗したため後続の削除を中断しました（復元コマンド: ${restore_cmd}）")
          break
        fi
      else
        FAILED_ITEMS+=("${c_branch}: 原子的削除に失敗（照合後に OID が変化したか ref 操作失敗: ${DEL_OUT}）")
      fi
    done < "$CANDIDATE_BRANCHES_US"
  else
    while IFS="$US" read -r c_branch c_oid _c_code c_human; do
      : "$_c_code"
      [ -n "$c_branch" ] || continue
      CANDIDATE_BRANCH_LINES+=("${c_branch} (${c_oid:0:10} / ${c_human})")
    done < "$CANDIDATE_BRANCHES_US"
  fi
fi

# ---- Step 6: 結果サマリー出力と終了コード判定 ---------------------------------

echo ""
echo "## ローカルブランチ・worktree 棚卸し結果"
echo ""
if [ "$APPLY" = "1" ]; then
  echo "**モード**: apply（安全条件を満たす対象を整理しました）"
else
  echo "**モード**: dry-run（既定: 何も削除していません。実行するには \`--apply\` を明示してください）"
fi
echo ""

if [ "${#SUMMARY_NOTES[@]}" -gt 0 ]; then
  for _note in "${SUMMARY_NOTES[@]}"; do
    echo "ℹ️ ${_note}"
  done
  unset _note
  echo ""
fi

if [ "$GUARDS_OK" != "1" ]; then
  echo "**⚠️ GitHub PR 照合不能（fail-closed）**: ${GUARD_FAIL_REASON}"
  echo "  照合不能なブランチ・worktree は 1 件も削除していません。"
  echo ""
fi

if [ "$APPLY" = "1" ]; then
  echo "### 削除したローカルブランチ: ${#DELETED_BRANCH_LINES[@]} 本"
  if [ "${#DELETED_BRANCH_LINES[@]}" -gt 0 ]; then
    printf '  - %s\n' "${DELETED_BRANCH_LINES[@]}"
  fi
else
  echo "### 削除候補のローカルブランチ: ${#CANDIDATE_BRANCH_LINES[@]} 本"
  if [ "${#CANDIDATE_BRANCH_LINES[@]}" -gt 0 ]; then
    printf '  - %s\n' "${CANDIDATE_BRANCH_LINES[@]}"
  fi
fi

echo ""
echo "### SKIP（保持）したローカルブランチ: ${#SKIPPED_BRANCH_LINES[@]} 本"
if [ "${#SKIPPED_BRANCH_LINES[@]}" -gt 0 ]; then
  printf '  - SKIP: %s\n' "${SKIPPED_BRANCH_LINES[@]}"
fi

echo ""
echo "### linked worktree 棚卸し: ${#WT_REPORT_LINES[@]} 件"
if [ "${#WT_REPORT_LINES[@]}" -gt 0 ]; then
  printf '  - %s\n' "${WT_REPORT_LINES[@]}"
else
  echo "  - （linked worktree はありません）"
fi

if [ "$APPLY" = "1" ]; then
  if [ "${#PRUNED_WORKTREES[@]}" -gt 0 ]; then
    echo ""
    echo "### 整理した prunable worktree: ${#PRUNED_WORKTREES[@]} 件"
    printf '  - %s\n' "${PRUNED_WORKTREES[@]}"
  fi
  if [ "${#REMOVED_WORKTREES[@]}" -gt 0 ]; then
    echo ""
    echo "### 削除した linked worktree: ${#REMOVED_WORKTREES[@]} 件"
    printf '  - %s\n' "${REMOVED_WORKTREES[@]}"
  fi
fi

if [ -n "$RECOVERY_LOG_PATH" ]; then
  echo ""
  echo "### 復帰ログ"
  echo "RECOVERY_LOG=${RECOVERY_LOG_PATH}"
  echo "  削除したブランチ名と OID、および \`git branch <名> <OID>\` の復帰コマンドを記録しました。"
fi

EXIT_CODE=0
if [ "$GUARDS_OK" != "1" ]; then
  EXIT_CODE=2
fi
if [ "${#FAILED_ITEMS[@]}" -gt 0 ]; then
  echo ""
  echo "### ⚠️ 失敗・要確認項目: ${#FAILED_ITEMS[@]} 件"
  printf '  - %s\n' "${FAILED_ITEMS[@]}"
  EXIT_CODE=2
fi

echo ""
if [ "$APPLY" != "1" ] && [ "$GUARDS_OK" = "1" ]; then
  if [ "${#CANDIDATE_BRANCH_LINES[@]}" -gt 0 ] || [ "${#WT_PRUNE_CANDIDATES[@]}" -gt 0 ] || [ -s "$WT_REMOVE_CANDIDATES_US" ]; then
    echo "次のステップ: 上の一覧を確認し、問題なければ \`--apply\`（prunable 参照の整理も含める場合は \`--apply --prune-worktrees\`、clean なマージ済み残存 worktree の削除も含める場合は \`--apply --remove-worktrees\`）を付けて実行してください。"
  else
    echo "次のステップ: 削除候補はありません。"
  fi
fi

exit "$EXIT_CODE"
