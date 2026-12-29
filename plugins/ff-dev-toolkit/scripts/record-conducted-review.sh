#!/usr/bin/env bash
#
# record-conducted-review.sh — Toolkit 以外を含む、実施したレビューの巡を HEAD ごとに 1 回記録する
#
# 使い方:
# --- usage:start ---
#   record-conducted-review.sh --source <codex-cli|readonly|counter|security-review|toolkit|other>
#                              [--head <sha>] [--repo-dir <DIR>]
# --- usage:end ---
#
#   --source  その HEAD で回したレビューの出どころ。同じ HEAD は出どころが違っても 1 巡
#   --head    記録するコミット。省略時は --repo-dir の HEAD。40 桁の 16 進へ解決する
#   --repo-dir  対象リポジトリ。省略時はカレント
#
# 何のための記録か:
#   巡回上限（tests/lib/review-round-counter.sh の `<git common dir>/ff-review-rounds/`）は
#   Toolkit のレビュー起動だけを数える。Codex CLI だけ・読み取り専用の通し読みや反証役だけの巡は
#   そこへは入らない。本スクリプトは、実施した巡を別の置き場
#   `<git common dir>/ff-review-conducted/<ブランチの鍵>.tsv` へ HEAD ごとに 1 回追記する。
#   `scripts/effort-report.sh --issue-metrics` が、読める実施記録が 1 つでもある Issue について
#   上限側の HEAD と実施記録の HEAD の和集合を `review_rounds_reported=` として出す。
#   上限の記録は作らない・書き換えない。FF_REVIEW_ROUND_LIMIT=0 でも記録する（明示した記録口）。
#
# 記録しない形（exit 2。ファイルは作らない・壊れたファイルは書き換えない）:
#   - 引数の誤り（値の無いフラグ・未知のフラグ・source が許す語でない・HEAD を 40 桁にできない）
#   - detached HEAD、統合ブランチ（develop / main / リモートの既定ブランチ）
#   - 置き場を解決・作成できない、記録が symlink、既存の記録の書式が壊れている
#
# 成功時は stdout に 3 行: recorded=1（新たに書いた）または recorded=0（同じ HEAD が既にある）、
# rounds=<そのファイルの異なる HEAD の個数>、file=<パス>。
#
# 実装上の制約: macOS 標準の bash 3.2 で動くこと。

set -uo pipefail

SOURCE=""
HEAD_ARG=""
HAVE_HEAD=0
REPO_DIR="."

usage_error() {
  echo "record-conducted-review: $*" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --source)   [ $# -ge 2 ] || usage_error "--source に値がありません"; SOURCE="$2"; shift 2 ;;
    --head)
      [ $# -ge 2 ] || usage_error "--head に値がありません"
      case "$2" in '' | -*) usage_error "--head の値が不正です: ${2:-（空）}" ;; esac
      HEAD_ARG="$2"; HAVE_HEAD=1; shift 2 ;;
    --repo-dir)
      [ $# -ge 2 ] || usage_error "--repo-dir に値がありません"
      case "$2" in '' | -*) usage_error "--repo-dir の値が不正です: ${2:-（空）}" ;; esac
      REPO_DIR="$2"; shift 2 ;;
    -h | --help)
      sed -n '/^# --- usage:start ---/,/^# --- usage:end ---/p' "${BASH_SOURCE[0]}" | sed '1d;$d;s/^#   \{0,1\}//'
      exit 0 ;;
    *) usage_error "未知の引数: $1" ;;
  esac
done

case "${BASH_SOURCE[0]}" in
  */*) _rcr_dir="${BASH_SOURCE[0]%/*}" ;;
  *) _rcr_dir="." ;;
esac
# shellcheck source=lib/review-conducted.sh
. "${_rcr_dir}/lib/review-conducted.sh" || usage_error "記録のライブラリを読めません"
rcd_source_ok "$SOURCE" || usage_error "--source は codex-cli / readonly / counter / security-review / toolkit / other のいずれかです"
rcd_ensure_counter || usage_error "巡回カウンタのライブラリを読めません"
command -v git >/dev/null 2>&1 || usage_error "git がありません"

branch="$(git -C "$REPO_DIR" symbolic-ref --short -q HEAD 2>/dev/null)" || branch=""
if [ -z "$branch" ]; then
  usage_error "HEAD がブランチを指していない（detached HEAD）ため、どの PR の巡かを特定できません。記録しません"
fi
if rr_is_integration_branch "$REPO_DIR" "$branch"; then
  usage_error "統合ブランチ ${branch} の上では PR の巡として記録しません"
fi

issue_num="$(rcd_branch_issue "$branch")" || usage_error "ブランチの Issue 判定ライブラリを読めません"
issue_tag="${issue_num:--}"

if [ "$HAVE_HEAD" -eq 1 ]; then
  head="$(git -C "$REPO_DIR" rev-parse --verify "${HEAD_ARG}^{commit}" 2>/dev/null)" || usage_error "HEAD を解決できません: ${HEAD_ARG}"
else
  head="$(git -C "$REPO_DIR" rev-parse --verify HEAD 2>/dev/null)" || usage_error "HEAD を読めません"
fi
head="$(printf '%s' "$head" | tr 'ABCDEF' 'abcdef')"
case "$head" in
  *[!0-9a-f]* | '') usage_error "HEAD が 40 桁の16進ではありません" ;;
esac
[ "${#head}" -eq 40 ] || usage_error "HEAD が 40 桁の16進ではありません"

dir="$(rcd_store_dir "$REPO_DIR")" || usage_error "git common dir を解決できません"
if [ -L "$dir" ] || ! mkdir -p "$dir" 2>/dev/null || [ -L "$dir" ] || [ ! -d "$dir" ]; then
  usage_error "記録の置き場を検証・作成できません: ${dir}"
fi
key="$(rr_sanitize "$branch")"
[ -n "$key" ] || usage_error "ブランチ名から記録の鍵を作れません"
file="${dir}/${key}.tsv"
qfile="$(rr_shq "$file")"

lock_dir="${file}.lock"
tmp_file=""
lock_held=0
rcr_cleanup() {
  if [ -n "$tmp_file" ]; then
    rm -f "$tmp_file" 2>/dev/null || true
    tmp_file=""
  fi
  if [ "$lock_held" -eq 1 ]; then
    rmdir "$lock_dir" 2>/dev/null || true
    lock_held=0
  fi
}
trap rcr_cleanup EXIT
trap 'rcr_cleanup; exit 130' INT
trap 'rcr_cleanup; exit 143' TERM
trap 'rcr_cleanup; exit 129' HUP

# 排他のフォルダを作る。自分が作れた回だけ rc 0。外部の mkdir の rc は排他に使えない: uutils coreutils（Ubuntu 26.04 の
# 既定）の mkdir は、別のプロセスが先に作った競合でも rc 0 で終わることがある（0.10.0 で実測。Issue `#3438`）。
# perl が無い・起動できない環境では mkdir を使う（GNU / BSD の mkdir は排他になる。uutils が既定の Ubuntu には perl が
# 必ず入る）。17 は「perl は動いたが作れなかった」の印で、perl 自身の失敗（126・127・1・2 など）と分ける
rcr_lock_mkdir() { # <フォルダ>
  local rc=0
  perl -e 'mkdir $ARGV[0] or exit 17' -- "$1" || rc=$?
  case "$rc" in 0 | 17) return "$rc" ;; esac
  mkdir -- "$1"
}

# 同一ブランチへの同時初回作成・同時追記による上書きを防ぐため、フォルダの作成で排他取得する。
if [ -L "$lock_dir" ]; then
  usage_error "ロック先が symlink です: $(rr_shq "$lock_dir")"
fi
lock_try=0
while ! rcr_lock_mkdir "$lock_dir" 2>/dev/null; do
  lock_try=$((lock_try + 1))
  if [ "$lock_try" -ge 50 ]; then
    usage_error "記録のロックを取得できません（同時実行または残存ロック: $(rr_shq "$lock_dir")）"
  fi
  sleep 0.1 2>/dev/null || sleep 1
done
lock_held=1

if [ -L "$file" ]; then
  usage_error "記録が symlink です。書き換えません。数え直す場合は記録を消してください: rm -- ${qfile}"
fi
if [ -e "$file" ] && [ ! -f "$file" ]; then
  usage_error "記録が通常ファイルではありません。書き換えません: ${qfile}"
fi

now="$(date -u +%s 2>/dev/null)" || now=""
case "$now" in
  '' | *[!0-9]*) usage_error "時刻を読めません" ;;
esac

if [ -e "$file" ]; then
  if ! rcd_read "$file"; then
    usage_error "記録を読めません（書式が壊れている・読み取り権限が無い）。記録は書き換えません。数え直す場合は記録を消してください: rm -- ${qfile}"
  fi
  found=0
  while IFS= read -r h; do
    [ "$h" = "$head" ] && found=1
  done <<EOF
$RCD_HEADS
EOF
  if [ "$found" -eq 1 ]; then
    printf 'recorded=0\nrounds=%s\nfile=%s\n' "$RCD_COUNT" "$file"
    exit 0
  fi
  tmp_file="${file}.tmp.$$"
  # 既存ファイルの末尾改行が欠けていても行結合で破損させないよう、行単位で読み直して一時ファイルへ組む。
  {
    LC_ALL=C awk '{ print }' < "$file"
    printf '%s\t%s\t%s\n' "$head" "$SOURCE" "$now"
  } > "$tmp_file" 2>/dev/null || usage_error "記録を追記できません: ${qfile}"
  rcd_read "$tmp_file" || usage_error "追記後の記録を検証できません: ${qfile}"
  mv "$tmp_file" "$file" 2>/dev/null || usage_error "記録を更新できません: ${qfile}"
  tmp_file=""
  printf 'recorded=1\nrounds=%s\nfile=%s\n' "$RCD_COUNT" "$file"
  exit 0
fi

tmp_file="${file}.tmp.$$"
{
  printf '%s\n' "$RCD_HEADER"
  printf '# issue=%s\n' "$issue_tag"
  printf '%s\t%s\t%s\n' "$head" "$SOURCE" "$now"
} > "$tmp_file" 2>/dev/null || usage_error "記録を書けません: ${qfile}"
rcd_read "$tmp_file" || usage_error "新規記録を検証できません: ${qfile}"
mv "$tmp_file" "$file" 2>/dev/null || usage_error "記録を置けません: ${qfile}"
tmp_file=""
printf 'recorded=1\nrounds=1\nfile=%s\n' "$file"
exit 0
