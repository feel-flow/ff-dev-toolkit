#!/usr/bin/env bash
# finish.sh の toolkit-ledger 構成ファイル（Issue `#3384`・ADR-105）。bash 3.2 互換。
# ツールキット自体の観測を、書き込める人だけが開発元（SSOT）の観測台帳へ直接記録するための
# 置き場を開き（open）、記録が終わったら片付ける（close）。記録そのもの（照合・grep・add・commit・push）は
# 開いた置き場を cwd にして、作業中リポジトリの台帳と同じ手順で行う。
# pipefail-inherited: finish.sh が set -uo pipefail の下で source する
#
# 送信先の条件（すべて満たすときだけ。1 つでも欠ける・確かめられない回は local = 従来どおり）:
#   1. 登録済みマーケットプレイスの checkout に、開発元だけが持つファイルの組がある。
#      `oss/ff-dev-toolkit/` は公開ミラーへ同期されないので、ミラーはここで外れる。権限では
#      分けられない — 開発元の管理者はミラーにも書き込め、plugin.json の repository もミラーを指す。
#      さらに、同梱のほかのプラグインが repository に宣言する開発元と、checkout の remote が一致する
#      （目印ごと写した非公開の複製を、開発元と取り違えない）
#   2. GitHub が PRIVATE・fork でもアーカイブ済みでもない・WRITE 以上と答える（観測を公開の場所へ送らない）
#   3. 使い捨てのクローンを用意でき、実際の push 先が 2. で確かめたリポジトリと一致し、`git push --dry-run` が
#      通る（権限の不足を書き始める前に見つける。ブランチの保護は push のときに分かる）
#
# 書き込みに登録済み checkout を使わないのは、マーケットプレイスの自動更新と、利用者の作業中の
# 変更に触れないため。クローンは毎回 origin の先端から作るので、台帳は常に最新から始まる。

if [[ "${_finish_tl_loading:-}" != "1" ]]; then
  echo "finish-toolkit-ledger.sh は finish.sh toolkit-ledger から読み込んでください" >&2
  exit 2
fi

# shellcheck disable=SC2154
plugin_root="${plugin_root-}"

TL_LEDGER="docs/08-knowledge/OBSERVATIONS.md"
TL_PLUGIN="plugins/ff-dev-toolkit"

tl_usage() {
  cat >&2 <<'USAGE'
Usage: finish.sh toolkit-ledger open
       finish.sh toolkit-ledger close [--discard] <TOOLKIT_LEDGER_ROOT の値>
USAGE
  exit 2
}

tl_is_source() { # <checkout のルート> → 0 = 開発元
  [[ -d "$1/oss/ff-dev-toolkit" && -f "$1/$TL_PLUGIN/.claude-plugin/plugin.json" && -f "$1/$TL_LEDGER" ]]
}

# 登録済みマーケットプレイスの checkout を 1 行 1 件で出す。同梱 resource の解決には使わない
# （plugin root は固定済みの 1 つだけを使う）。Claude Code は登録簿、Codex・grok・Antigravity は
# checkout の置き場を読む。登録簿を読めない回は 1（ほかのホストの候補は出す）。
tl_candidates() {
  local registry="${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}/plugins/known_marketplaces.json" dir rc=0
  if [[ -f "$registry" ]]; then
    # 空のファイルは jq が成功で返すので、中身の有無を先に見る
    { [[ -s "$registry" ]] && jq -r '.[]? | .installLocation? // empty' "$registry" 2>/dev/null | tr -d '\r'; } || rc=1
  fi
  for dir in "${CODEX_HOME:-${HOME:-}/.codex}"/.tmp/marketplaces/*/ \
    "${GROK_HOME:-${HOME:-}/.grok}"/marketplace-cache/*/ "$(tl_state_dir)"/antigravity/repos/*/; do
    [[ ! -e "${dir}.git" ]] || printf '%s\n' "${dir%/}"
  done
  return "$rc"
}

tl_state_dir() { printf '%s\n' "${FF_DEV_TOOLKIT_STATE_DIR:-${HOME:-}/.config/ff-dev-toolkit}"; }

tl_base_dir() { # → 使い捨てクローンの置き場（stdout） / 1
  local base
  [[ -n "${FF_DEV_TOOLKIT_STATE_DIR:-}${HOME:-}" ]] || return 1
  base="$(tl_state_dir)/toolkit-ledger"
  mkdir -p "$base" 2>/dev/null || return 1
  (CDPATH='' cd -P -- "$base" && pwd -P)
}

tl_slug() { # <URL> → github.com の owner/repo（stdout） / 1
  # github_repo は owner/repo だけの相対パスも受けるので、ホストを先に確かめる
  case "$1" in https://github.com/* | git@github.com:* | ssh://git@github.com/*) ;; *) return 1 ;; esac
  # shellcheck disable=SC2016 # $u は jq の変数
  jq -L "$plugin_root/scripts/lib" -rn --arg u "$1" 'include "plugin-versions"; $u | github_repo' 2>/dev/null | tr -d '\r'
}

# 開発元の内容を別のリポジトリへ写しても、plugin.json の repository は開発元を指したまま残る
tl_declares() { # <checkout> <owner/repo> → 0 = どれかのプラグインがこのリポジトリを repository に宣言している
  jq -en --arg u "https://github.com/$2" 'any(inputs; .repository? == $u)' "$1"/plugins/*/.claude-plugin/plugin.json >/dev/null 2>&1
}

# 公開範囲を尋ねた URL と、git が実際に送る URL は別物になりうる（pushurl・insteadOf・pushInsteadOf）。
# 実際の push 先がすべて確認済みのリポジトリのときだけ 0
tl_pushes_only_to() { # <クローン> <owner/repo>
  local urls url
  urls="$(git -C "$1" remote get-url --push --all origin 2>/dev/null)" || return 1
  while IFS= read -r url; do
    [[ "$(tl_slug "$url")" == "$2" ]] || return 1
  done <<<"$urls"
}

# クローンを用意する。成功すれば tl_root に置き場、失敗すれば tl_reason に理由を置く
tl_prepare() { # <remote URL> <owner/repo> → 0 / 1
  local base work branch
  base="$(tl_base_dir)" || { tl_reason="クローンの置き場を作れない"; return 1; }
  work="$(mktemp -d "$base/clone.XXXXXX" 2>/dev/null)" || { tl_reason="クローンの置き場を作れない"; return 1; }
  # 台帳に加えて、commit 前の Markdown 検査に要る suite と mcp（検査の実行ファイルを入れる）を取り出す。
  # suite か設定が無い作業ツリーでは knowledge-commit が検査を黙って省く（設定はルートにあり、cone モードが必ず含める）
  if ! git clone -q --filter=blob:none --sparse "$1" "$work" </dev/null >/dev/null 2>&1; then
    tl_reason="開発元リポジトリを取得できない（通信か git の認証）"
  elif ! tl_pushes_only_to "$work" "$2"; then
    tl_reason="git の設定を適用した push 先が確認済みの開発元リポジトリだけだと確かめられない（pushurl・insteadOf・pushInsteadOf）"
  elif ! {
    git -C "$work" sparse-checkout init --cone \
      && git -C "$work" sparse-checkout set "${TL_LEDGER%/*}" "$TL_PLUGIN/tests/markdownlint" "$TL_PLUGIN/mcp"
  } </dev/null >/dev/null 2>&1; then
    tl_reason="台帳と検査のファイルを取り出せない（git sparse-checkout）"
  elif [[ ! -f "$work/$TL_LEDGER" ]]; then
    tl_reason="開発元の既定ブランチに観測台帳が無い"
  elif [[ -z "$(git -C "$work" config --get user.email)" ]]; then
    tl_reason="git の user.email が作業中のリポジトリの外で未設定"
  elif ! npm ci --prefix "$work/$TL_PLUGIN/mcp" --ignore-scripts --no-audit --no-fund </dev/null >/dev/null 2>&1 \
    || [[ ! -x "$work/$TL_PLUGIN/mcp/node_modules/.bin/markdownlint-cli2" ]]; then
    tl_reason="コミット前の Markdown 検査に要る依存を入れられない（npm）"
  elif ! branch="$(git -C "$work" symbolic-ref --quiet --short HEAD)" \
    || ! git -C "$work" push -q --dry-run origin "HEAD:refs/heads/$branch" </dev/null >/dev/null 2>&1; then
    tl_reason="開発元リポジトリへ push できない"
  else
    tl_root="$work"
    return 0
  fi
  rm -rf -- "$work"
  return 1
}

tl_open() {
  local top tool candidates dir url slug facts tried=" "
  tl_root=""; tl_reason="開発元リポジトリの checkout がマーケットプレイスに登録されていない"
  if top="$(git rev-parse --show-toplevel 2>/dev/null)" && tl_is_source "$top"; then
    echo "TOOLKIT_LEDGER=self"
    return 0
  fi
  if ! command -v jq >/dev/null 2>&1; then
    printf 'TOOLKIT_LEDGER=local\nTOOLKIT_LEDGER_REASON=jq が無く、開発元の登録を確認できない\n'
    return 0
  fi
  candidates="$(tl_candidates)" || tl_reason="マーケットプレイスの登録簿を読めない"
  # 認証の入力待ちで止めない・切れた接続を待ち続けない
  export GIT_TERMINAL_PROMPT=0
  ff_git_network_limits
  while IFS= read -r dir; do
    { [[ -e "$dir/.git" ]] && tl_is_source "$dir"; } || continue
    for tool in gh npm; do
      command -v "$tool" >/dev/null 2>&1 || { tl_reason="${tool} が無い"; continue 2; }
    done
    url="$(git -C "$dir" config --get remote.origin.url 2>/dev/null)" \
      || { tl_reason="登録された開発元の remote を読めない"; continue; }
    slug="$(tl_slug "$url")" \
      || { tl_reason="登録された開発元の remote を github.com のリポジトリとして読めない"; continue; }
    tl_declares "$dir" "$slug" \
      || { tl_reason="登録された checkout の remote が、中のプラグインが宣言する開発元と違う（複製か移転）"; continue; }
    # 複数のホストに同じ URL で登録されている環境で、結果の変わらない確認とクローンを繰り返さない。
    # 同じリポジトリでも https と ssh では使う認証が違うので、owner/repo ではなく URL で見分ける
    [[ "$tried" != *" $url "* ]] || continue
    tried="$tried$url "
    facts="$(gh repo view "github.com/$slug" --json visibility,isFork,isArchived,viewerPermission 2>/dev/null)" \
      || { tl_reason="開発元リポジトリの公開範囲と権限を確認できない（gh の認証か通信）"; continue; }
    jq -e '.visibility == "PRIVATE" and .isFork == false and .isArchived == false
      and (.viewerPermission | . == "ADMIN" or . == "MAINTAIN" or . == "WRITE")' <<<"$facts" >/dev/null 2>&1 \
      || { tl_reason="開発元リポジトリが条件（非公開・書き込み権限あり・fork やアーカイブではない）を満たさない"; continue; }
    if tl_prepare "$url" "$slug"; then
      printf 'TOOLKIT_LEDGER=toolkit\nTOOLKIT_LEDGER_REPO=%s\nTOOLKIT_LEDGER_ROOT=%s\n' "$slug" "$tl_root"
      return 0
    fi
  done <<<"$candidates"
  printf 'TOOLKIT_LEDGER=local\nTOOLKIT_LEDGER_REASON=%s\n' "$tl_reason"
}

tl_close() { # [--discard] <ROOT>
  local discard=0 base root dirty unsent
  if [[ "${1:-}" == --discard ]]; then discard=1; shift; fi
  [[ $# -eq 1 && -n "$1" ]] || tl_usage
  base="$(tl_base_dir)" || die_env "クローンの置き場を解決できません" "HOME か FF_DEV_TOOLKIT_STATE_DIR を確かめて再実行する"
  root="$(CDPATH='' cd -P -- "$1" 2>/dev/null && pwd -P)" || die_env "指定された置き場がありません: $1" "open が出した TOOLKIT_LEDGER_ROOT の値を渡す"
  case "$root" in
    "$base"/clone.*/*) die_env "クローンのルートではありません: ${root}" "open が出した TOOLKIT_LEDGER_ROOT の値を渡す" ;;
    "$base"/clone.*) ;;
    *) die_env "toolkit-ledger open が作った置き場ではありません: ${root}" "open が出した TOOLKIT_LEDGER_ROOT の値を渡す" ;;
  esac
  if [[ "$discard" -eq 0 ]]; then
    # 送れていない観測を黙って捨てない。push が成功すると origin の追跡 ref が進むので、どの追跡 ref からも
    # 届かないコミットが未送信。PR 用の枝に残した記録も見るため、HEAD だけでなく全部の枝を数える
    if ! { dirty="$(git -C "$root" status --porcelain 2>/dev/null)" \
      && unsent="$(git -C "$root" rev-list --max-count=1 HEAD --branches --not --remotes=origin 2>/dev/null)"; }; then
      die_env "置き場の状態を確認できません: ${root}" "台帳の変更が開発元へ届いているか確かめ、不要な置き場なら close --discard で捨てる"
    fi
    if [[ -n "$dirty$unsent" ]]; then
      die_stop "まだ送っていない記録が残っています: ${root}" "この置き場で commit と push を済ませる。記録し直した後の不要な置き場なら close --discard で捨てる"
    fi
  fi
  rm -rf -- "$root" || die_stop "置き場を削除できません: ${root}" "権限を確かめて手で削除する"
  echo "TOOLKIT_LEDGER_CLOSED=${root}"
}

cmd_toolkit_ledger() {
  local sub="${1:-}"
  [[ $# -eq 0 ]] || shift
  case "$sub" in
    open) [[ $# -eq 0 ]] || tl_usage; tl_open ;;
    close) tl_close "$@" ;;
    *) tl_usage ;;
  esac
}

_finish_tl_loaded=1
