#!/usr/bin/env bash
#
# リポジトリ宣言（.github/ff-merge-wrapper.json）またはユーザー台帳に基づき、
# 直接の `gh pr merge` がマージラッパーを迂回していないかを判定する共有ヘルパ。
# PreToolUse の hooks/guard-merge-wrapper.sh が入力取り出し・MCP 変換・停止文を持ち、判定本体はここ。
#
# 依存ライブラリ（呼び出し側が先に source する）:
#   - tests/lib/review-shell-lex.sh  (ff_lex_code, ff_lex_segments, ff_lex_tokens)
#   - tests/lib/shell-cwd-track.sh   (ff_cwd_init, ff_cwd_track, ff_cwd_expand, ff_cwd_unquote, ff_cwd_var)
#   - scripts/lib/wsl-notice.sh      (ff_host_is_msys)
#
# 公開関数:
#   ff_merge_wrapper_judge <command> <cwd>
#     stdout 1 行目:
#       allow
#       deny
#       note
#     deny の 2 行目以降は違反リポジトリごとに 1 行:
#       required\t<host>\t<owner/repo>\t<wrapper>\t<worktree_required>\t<usage>\t<doc>\t<reason>\t<source>
#     （補助通知がある場合は `note\t<message>` 行も続けて出す）
#     note の 2 行目は照会・解析できなかった理由。rc は常に 0。
#
# bash 3.2（stock macOS）互換。環境分岐は ff_host_is_msys 経由のみ（env-branch-contract 準拠）。

# ASCII 大文字を小文字へ（bash 3.2 互換・外部プロセスなし）
ff_mw_lower() {
  local s="$1" out="" c pre
  local upper='ABCDEFGHIJKLMNOPQRSTUVWXYZ'
  local lower='abcdefghijklmnopqrstuvwxyz'
  while [ -n "$s" ]; do
    c="${s%"${s#?}"}"
    s="${s#?}"
    case "$c" in
      [ABCDEFGHIJKLMNOPQRSTUVWXYZ])
        pre="${upper%%"$c"*}"
        c="${lower:${#pre}:1}" ;;
    esac
    out="${out}${c}"
  done
  printf '%s' "$out"
}

ff_mw_valid_host() {
  local h="$1"
  case "$h" in
    '' | *[!abcdefghijklmnopqrstuvwxyz0123456789.-]* | .* | *. | *..* | -* | *-) return 1 ;;
  esac
  [ "${#h}" -le 253 ]
}

ff_mw_valid_slug_part() {
  local p="$1"
  case "$p" in
    '' | '.' | '..' | *[!abcdefghijklmnopqrstuvwxyz0123456789._-]* | *..*) return 1 ;;
  esac
  [ "${#p}" -le 128 ]
}

# 各種 repo 表現（owner/repo, host/owner/repo, https://host/owner/repo(.git), git@host:owner/repo.git,
# ssh://git@host[:port]/owner/repo.git）から正規化した "<host>\t<owner/repo>" を出力する。
# default_host は host を含まない owner/repo に対して使う既定ホスト。
ff_mw_parse_repo_spec() { # <spec> [<default_host>]
  local raw="${1-}" def_host="${2:-github.com}" s host owner repo rest
  def_host="$(ff_mw_lower "$def_host")"
  def_host="${def_host#https://}"
  def_host="${def_host#http://}"
  def_host="${def_host%%/*}"
  def_host="${def_host%%:*}"
  ff_mw_valid_host "$def_host" || def_host="github.com"

  s="${raw//$'\r'/}"
  s="$(ff_mw_lower "$s")"
  # 末尾のスラッシュと .git を落とす
  while [ "${#s}" -gt 1 ]; do
    case "$s" in
      */) s="${s%/}" ;;
      *) break ;;
    esac
  done
  case "$s" in
    *.git) s="${s%.git}" ;;
  esac

  case "$s" in
    https://* | http://*)
      rest="${s#*://}"
      host="${rest%%/*}"
      rest="${rest#*/}"
      [ "$rest" != "$s" ] || return 1
      host="${host##*@}"
      host="${host%%:*}"
      ;;
    ssh://*)
      rest="${s#ssh://}"
      host="${rest%%/*}"
      rest="${rest#*/}"
      host="${host##*@}"
      host="${host%%:*}"
      ;;
    *@*:*)
      host="${s%%:*}"
      host="${host##*@}"
      rest="${s#*:}"
      rest="${rest#/}"
      ;;
    */*/*)
      host="${s%%/*}"
      rest="${s#*/}"
      ;;
    */*)
      host="$def_host"
      rest="$s"
      ;;
    *)
      return 1 ;;
  esac

  # rest は owner/repo（後ろに /pull/123 等が付いていない純粋な 2 要素）
  case "$rest" in
    */*/*) return 1 ;;
    */*) ;;
    *) return 1 ;;
  esac
  owner="${rest%%/*}"
  repo="${rest#*/}"
  ff_mw_valid_host "$host" || return 1
  ff_mw_valid_slug_part "$owner" || return 1
  ff_mw_valid_slug_part "$repo" || return 1
  printf '%s\t%s/%s' "$host" "$owner" "$repo"
  return 0
}

# PR URL（https://<host>/<owner>/<repo>/pull/<N>[/...]）から "<host>\t<owner/repo>" を出力する。
ff_mw_parse_pr_url() { # <url>
  local u="${1-}" rest host owner repo tail cr=$'\r'
  u="$(ff_mw_lower "${u//"$cr"/}")"
  case "$u" in
    https://*/pull/[0-9]* | http://*/pull/[0-9]*) ;;
    *) return 1 ;;
  esac
  rest="${u#*://}"
  host="${rest%%/*}"
  rest="${rest#*/}"
  host="${host##*@}"
  host="${host%%:*}"
  owner="${rest%%/*}"
  rest="${rest#*/}"
  repo="${rest%%/*}"
  tail="${rest#*/}"
  case "$tail" in
    pull/[0-9]*) ;;
    *) return 1 ;;
  esac
  ff_mw_valid_host "$host" || return 1
  ff_mw_valid_slug_part "$owner" || return 1
  ff_mw_valid_slug_part "$repo" || return 1
  printf '%s\t%s/%s' "$host" "$owner" "$repo"
  return 0
}

# 生 JSON テキスト（最大 4096 バイト）を検証・サニタイズし、
# "<wrapper>\t<worktree_required>\t<usage>\t<doc>\t<reason>" の 1 行で返す。不正時は rc 1。
ff_mw_validate_policy() { # <raw_json>
  local raw="${1-}" byte_len out
  [ -n "$raw" ] || return 1
  byte_len="$(printf '%s' "$raw" | LC_ALL=C wc -c | tr -d '[:space:]')" || return 1
  case "$byte_len" in '' | *[!0123456789]*) return 1 ;; esac
  [ "$byte_len" -le 4096 ] || return 1
  out="$(printf '%s' "$raw" | jq -ser '
    if length != 1 then error("multi-json") else .[0] end
    | def clean($max):
        if . == null then ""
        elif type != "string" then error("non-string")
        else
          gsub("\u001b\\[[0-9;?]*[ -/]*[@-~]"; "")
          | gsub("\u001b\\][^\u0007\u001b]*(\u0007|\u001b\\\\)"; "")
          | gsub("\u001b."; "")
          | gsub("[\u0000-\u001f\u007f-\u009f]"; " ")
          | gsub("  +"; " ")
          | sub("^ +"; "") | sub(" +$"; "")
          | .[:$max]
        end;
      def safe_rel($max):
        if . == null or . == "" then ""
        elif type != "string" then error("non-string")
        elif (length > $max) then error("too-long")
        elif (contains("\n") or contains("\r")) then error("newline")
        elif test("\\A[A-Za-z0-9._/@+-]+\\z") | not then error("bad-chars")
        elif startswith("/") then error("abs")
        elif (split("/") | any(. == ".." or . == "")) then error("dotdot")
        elif . == "." then error("dot")
        else .
        end;
      if type != "object" then error("not-object") else . end
      | if ((.version | type) != "number") or (.version != 1) or ((.version | floor) != .version) then error("bad-version") else . end
      | (.wrapper | if type != "string" or length == 0 then error("missing-wrapper") else safe_rel(128) end) as $w
      | (if has("worktree_required") and .worktree_required != null then
           if (.worktree_required | type) == "boolean" then (if .worktree_required then "true" else "false" end)
           else error("bad-worktree") end
         else "true" end) as $wt
      | (.usage | clean(240)) as $u
      | (.doc | safe_rel(160)) as $d
      | (.reason | clean(240)) as $r
      | [$w, $wt, $u, $d, $r] | join("\t")
  ' 2>/dev/null)" || return 1
  out="${out//$'\r'/}"
  [ -n "$out" ] || return 1
  printf '%s' "$out"
  return 0
}

ff_mw_add_note() {
  local msg="$1"
  [ -n "$msg" ] || return 0
  case "$MW_NOTES" in
    *"$msg"*) return 0 ;;
  esac
  MW_NOTES="${MW_NOTES}${MW_NOTES:+$'\n'}${msg}"
}

ff_mw_state_dir() {
  local d="${FF_DEV_TOOLKIT_STATE_DIR:-}"
  if [ -z "$d" ]; then
    [ -n "${HOME:-}" ] || return 1
    d="${HOME%/}/.config/ff-dev-toolkit"
  fi
  d="${d%/}"
  [ -n "$d" ] || return 1
  printf '%s' "$d"
}

# 段 1: ユーザーローカル上書き台帳 ${state_dir}/merge-wrappers.json を検索。
# 見つかったら MW_POLICY_ROW に 5 フィールドを設定して rc 0。無ければ rc 1。
ff_mw_lookup_user_registry() { # <host> <owner/repo>
  local host="$1" slug="$2" state_dir reg size entry validated
  MW_POLICY_ROW=""
  state_dir="$(ff_mw_state_dir)" || return 1
  [ ! -L "$state_dir" ] || { ff_mw_add_note "状態ディレクトリが symlink のため merge-wrappers.json を読み込みませんでした。"; return 1; }
  reg="${state_dir}/merge-wrappers.json"
  if [ -L "$reg" ]; then
    ff_mw_add_note "merge-wrappers.json が symlink のため読み込みを省略しました。"
    return 1
  fi
  [ -e "$reg" ] || return 1
  if [ ! -f "$reg" ] || [ ! -r "$reg" ]; then
    ff_mw_add_note "merge-wrappers.json を読み取れないため省略しました。"
    return 1
  fi
  size="$(LC_ALL=C wc -c < "$reg" 2>/dev/null | tr -d '[:space:]')" || size=999999
  case "$size" in '' | *[!0123456789]*) size=999999 ;; esac
  if [ "$size" -gt 65536 ]; then
    ff_mw_add_note "merge-wrappers.json が 64 KiB 上限を超えるため省略しました。"
    return 1
  fi
  entry="$(jq -cse --arg h "$host" --arg s "$slug" '
    if length != 1 then error("multi-json") else .[0] end
    | if type != "object" or (.version != 1) or ((.repos | type) != "object") then error("bad-reg") else . end
    | (.repos | to_entries | map({k: (.key | ascii_downcase), v: .value})) as $items
    | (
        ($items | map(select(.k == ($h + "/" + $s))) | .[0].v)
        // (if $h == "github.com" then ($items | map(select(.k == $s)) | .[0].v) else null end)
      )
    | if . == null then empty else . end
  ' "$reg" 2>/dev/null)" || {
    if ! jq -se 'length == 1 and (.[0] | type == "object" and .version == 1 and (.repos | type) == "object")' "$reg" >/dev/null 2>&1; then
      ff_mw_add_note "merge-wrappers.json の形式が不正なため省略しました。"
    fi
    return 1
  }
  [ -n "$entry" ] || return 1
  if validated="$(ff_mw_validate_policy "$entry")"; then
    MW_POLICY_ROW="$validated"
    return 0
  fi
  ff_mw_add_note "merge-wrappers.json の ${slug} エントリの形式が不正なため省略しました。"
  return 1
}

# 有効 cwd から git remote URL を解決し "<host>\t<owner/repo>" を返す。
# gh CLI の既定リポジトリ解決順（remote.<name>.gh-resolved → origin → 先頭リモート）に従う。
ff_mw_git_remote_repo() { # <dir>
  local dir="$1" gh_res line key val rname url remote
  [ -n "$dir" ] && [ -d "$dir" ] || return 1
  command -v git >/dev/null 2>&1 || return 1
  gh_res="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" config --get-regexp '^remote\..*\.gh-resolved$' </dev/null 2>/dev/null || true)"
  if [ -n "$gh_res" ]; then
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      key="${line%% *}"
      val="${line#* }"
      val="${val//$'\r'/}"
      rname="${key#remote.}"
      rname="${rname%.gh-resolved}"
      case "$val" in
        base)
          url="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" remote get-url "$rname" </dev/null 2>/dev/null)" || url=""
          url="${url//$'\r'/}"
          if [ -n "$url" ]; then
            ff_mw_parse_repo_spec "$url" "github.com" && return 0
          fi ;;
        */*)
          ff_mw_parse_repo_spec "$val" "github.com" && return 0 ;;
      esac
    done <<EOF
$gh_res
EOF
  fi
  url="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" remote get-url origin </dev/null 2>/dev/null)" || url=""
  if [ -z "$url" ]; then
    remote="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" remote </dev/null 2>/dev/null | head -n 1)" || remote=""
    [ -n "$remote" ] || return 1
    url="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" remote get-url "$remote" </dev/null 2>/dev/null)" || url=""
  fi
  url="${url//$'\r'/}"
  [ -n "$url" ] || return 1
  ff_mw_parse_repo_spec "$url" "github.com"
}

# 段 2: ローカル checkout の refs/remotes/<remote>/HEAD:.github/ff-merge-wrapper.json を read-only 参照。
# 短縮 ref 名（origin/HEAD）ではなく完全修飾 refs/remotes/... を使い、同名ローカルブランチ・タグによる乗っ取りを防ぐ。
# 作業ツリーや PR head ブランチは一切読まず、オンディスクキャッシュにも書き込まない。
ff_mw_lookup_local_origin_head() { # <eff_cwd> <target_host> <target_slug>
  local dir="$1" thost="$2" tslug="$3" matched_remote="" rname url rpair rhost rslug raw validated remotes
  MW_POLICY_ROW=""
  [ -n "$dir" ] && [ -d "$dir" ] || return 1
  command -v git >/dev/null 2>&1 || return 1
  # origin を先に確認し、該当しなければ全リモートから target と一致するリモートを探す
  remotes="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" remote </dev/null 2>/dev/null || true)"
  [ -n "$remotes" ] || return 1
  url="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" remote get-url origin </dev/null 2>/dev/null)" || url=""
  url="${url//$'\r'/}"
  if [ -n "$url" ] && rpair="$(ff_mw_parse_repo_spec "$url" "github.com")"; then
    rhost="${rpair%%$'\t'*}"
    rslug="${rpair#*$'\t'}"
    if [ "$rhost" = "$thost" ] && [ "$rslug" = "$tslug" ]; then
      matched_remote="origin"
    fi
  fi
  if [ -z "$matched_remote" ]; then
    while IFS= read -r rname; do
      rname="${rname//$'\r'/}"
      [ -n "$rname" ] && [ "$rname" != "origin" ] || continue
      url="$(GIT_TERMINAL_PROMPT=0 git -C "$dir" remote get-url "$rname" </dev/null 2>/dev/null)" || url=""
      url="${url//$'\r'/}"
      if [ -n "$url" ] && rpair="$(ff_mw_parse_repo_spec "$url" "github.com")"; then
        rhost="${rpair%%$'\t'*}"
        rslug="${rpair#*$'\t'}"
        if [ "$rhost" = "$thost" ] && [ "$rslug" = "$tslug" ]; then
          matched_remote="$rname"
          break
        fi
      fi
    done <<EOF
$remotes
EOF
  fi
  [ -n "$matched_remote" ] || return 1
  raw="$(GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0 git -C "$dir" --no-replace-objects show "refs/remotes/${matched_remote}/HEAD:.github/ff-merge-wrapper.json" </dev/null 2>/dev/null)" || return 1
  [ -n "$raw" ] || return 1
  if validated="$(ff_mw_validate_policy "$raw")"; then
    MW_POLICY_ROW="$validated"
    return 0
  fi
  return 1
}

ff_mw_cache_path() { # <host> <slug>
  local host="$1" slug="$2" owner repo state_dir
  owner="${slug%%/*}"
  repo="${slug#*/}"
  ff_mw_valid_host "$host" || return 1
  ff_mw_valid_slug_part "$owner" || return 1
  ff_mw_valid_slug_part "$repo" || return 1
  state_dir="$(ff_mw_state_dir)" || return 1
  printf '%s/cache/merge-wrapper/%s__%s__%s.json' "$state_dir" "$host" "$owner" "$repo"
}

ff_mw_cache_dir_safe() { # <state_dir>
  local state_dir="$1" croot cdir
  [ ! -L "$state_dir" ] || return 1
  croot="${state_dir}/cache"
  cdir="${croot}/merge-wrapper"
  [ ! -L "$croot" ] || return 1
  [ ! -L "$cdir" ] || return 1
  if [ ! -d "$cdir" ]; then
    ( umask 077 && mkdir -p "$cdir" ) 2>/dev/null || return 1
  fi
  [ -d "$cdir" ] && [ ! -L "$cdir" ] && [ -w "$cdir" ]
}

# 段 3: キャッシュ読取。
# 返却状態（MW_CACHE_STATE）: fresh-required | fresh-none | stale-required | miss
ff_mw_read_cache() { # <host> <slug>
  local host="$1" slug="$2" state_dir cfile now checked status ttl pol validated
  MW_CACHE_STATE="miss"
  MW_POLICY_ROW=""
  MW_STALE_POLICY_ROW=""
  state_dir="$(ff_mw_state_dir)" || return 0
  [ ! -L "$state_dir" ] && [ ! -L "${state_dir}/cache" ] && [ ! -L "${state_dir}/cache/merge-wrapper" ] || return 0
  cfile="$(ff_mw_cache_path "$host" "$slug")" || return 0
  [ -f "$cfile" ] && [ ! -L "$cfile" ] && [ -r "$cfile" ] || return 0

  # host/slug がキャッシュ JSON に記録されている場合は衝突（a__b/c vs a/b__c）を弾く
  if ! jq -e --arg h "$host" --arg s "$slug" '
    type == "object"
    and ((has("host") | not) or .host == $h)
    and ((has("slug") | not) or .slug == $s)
  ' "$cfile" >/dev/null 2>&1; then
    return 0
  fi

  checked="$(jq -r 'if (.checked_at | type) == "number" then (.checked_at | floor | tostring) else "" end' "$cfile" 2>/dev/null)" || return 0
  status="$(jq -r 'if (.status | type) == "string" then .status else "" end' "$cfile" 2>/dev/null)" || return 0
  checked="${checked//$'\r'/}"
  status="${status//$'\r'/}"
  case "$checked" in '' | *[!0123456789]*) return 0 ;; esac
  now="$(date +%s 2>/dev/null)" || return 0
  now="${now//$'\r'/}"
  case "$now" in '' | *[!0123456789]*) return 0 ;; esac

  case "$status" in
    required)
      pol="$(jq -ce '.policy // empty' "$cfile" 2>/dev/null)" || return 0
      validated="$(ff_mw_validate_policy "$pol")" || return 0
      ttl=86400
      if [ "$checked" -le $((now + 60)) ] && [ $((now - checked)) -le "$ttl" ] && [ $((now - checked)) -ge -60 ]; then
        MW_CACHE_STATE="fresh-required"
        MW_POLICY_ROW="$validated"
      else
        MW_CACHE_STATE="stale-required"
        MW_STALE_POLICY_ROW="$validated"
      fi
      ;;
    none)
      ttl=3600
      if [ "$checked" -le $((now + 60)) ] && [ $((now - checked)) -le "$ttl" ] && [ $((now - checked)) -ge -60 ]; then
        MW_CACHE_STATE="fresh-none"
      fi
      ;;
  esac
}

ff_mw_write_cache() { # <host> <slug> <status: required|none> [<policy_json>]
  local host="$1" slug="$2" status="$3" pol_json="${4-}" state_dir cdir cfile now payload tmpf
  state_dir="$(ff_mw_state_dir)" || return 0
  ff_mw_cache_dir_safe "$state_dir" || return 0
  cfile="$(ff_mw_cache_path "$host" "$slug")" || return 0
  [ ! -L "$cfile" ] || return 0
  cdir="${state_dir}/cache/merge-wrapper"
  now="$(date +%s 2>/dev/null)" || return 0
  now="${now//$'\r'/}"
  case "$now" in '' | *[!0123456789]*) return 0 ;; esac
  if [ "$status" = "required" ]; then
    payload="$(jq -nc --argjson t "$now" --arg h "$host" --arg s "$slug" --argjson p "$pol_json" \
      '{checked_at:$t,host:$h,slug:$s,status:"required",policy:$p}' 2>/dev/null)" || return 0
  else
    payload="$(jq -nc --argjson t "$now" --arg h "$host" --arg s "$slug" \
      '{checked_at:$t,host:$h,slug:$s,status:"none"}' 2>/dev/null)" || return 0
  fi
  (
    umask 077
    tmpf="$(mktemp "${cdir}/.tmp.XXXXXX" 2>/dev/null)" || exit 1
    if printf '%s\n' "$payload" > "$tmpf" 2>/dev/null && mv -f "$tmpf" "$cfile" 2>/dev/null; then
      exit 0
    fi
    rm -f "$tmpf" 2>/dev/null || true
    exit 1
  ) 2>/dev/null || true
}

# 有界タイムアウト付き gh api -i 実行。
# MW_HTTP_CODE（3 桁または空）、MW_HTTP_BODY を設定する。rc: 0=HTTP 応答取得 / 2=通信・予算・ツール失敗
ff_mw_gh_api() { # <gh api args...>
  MW_HTTP_CODE=""
  MW_HTTP_BODY=""
  if [ "$MW_GH_CALLS" -ge 4 ]; then
    ff_mw_add_note "gh 照会上限（4 回）に達したため以後の merge wrapper 確認を省略しました。"
    return 2
  fi
  if ! command -v gh >/dev/null 2>&1; then
    ff_mw_add_note "gh が PATH に無いため merge wrapper 宣言を照会できませんでした。"
    return 2
  fi
  local tmode=""
  if command -v timeout >/dev/null 2>&1; then tmode="timeout"
  elif command -v gtimeout >/dev/null 2>&1; then tmode="gtimeout"
  elif command -v perl >/dev/null 2>&1; then tmode="perl"
  else
    ff_mw_add_note "タイムアウト強制ツール（timeout / gtimeout / perl）が無いため merge wrapper 照会を省略しました。"
    return 2
  fi
  [ -n "$MW_GH_STARTED" ] || MW_GH_STARTED=$SECONDS
  local elapsed=$((SECONDS - MW_GH_STARTED))
  [ "$elapsed" -ge "$MW_GH_CUT" ] || elapsed=$MW_GH_CUT
  local left=$((MW_GH_BUDGET - elapsed))
  if [ "$left" -lt 1 ]; then
    ff_mw_add_note "gh 照会の時間枠（${MW_GH_BUDGET} 秒）を使い切ったため merge wrapper 確認を省略しました。"
    return 2
  fi
  local alarm="$MW_GH_ALARM"
  [ "$left" -ge "$alarm" ] || alarm="$left"
  MW_GH_CALLS=$((MW_GH_CALLS + 1))

  local raw="" rc=0
  case "$tmode" in
    timeout | gtimeout)
      raw="$(env -u GH_REPO -u GH_HOST GH_PROMPT_DISABLED=1 "$tmode" -k 1 "$alarm" gh "$@" </dev/null 2>/dev/null)" || rc=$?
      ;;
    perl)
      raw="$(env -u GH_REPO -u GH_HOST GH_PROMPT_DISABLED=1 perl -e 'alarm shift @ARGV; exec @ARGV; exit 127' "$alarm" gh "$@" </dev/null 2>/dev/null)" || rc=$?
      ;;
  esac
  if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] || [ "$rc" -eq 142 ] || [ "$rc" -eq 143 ]; then
    MW_GH_CUT=$((MW_GH_CUT + alarm))
    ff_mw_add_note "gh 照会が ${alarm} 秒上限を超えたため merge wrapper 確認を完了できませんでした。"
    return 2
  fi
  [ -n "$raw" ] || return 2

  # -i 出力（CRLF / LF、複数 HTTP ブロック対応）から最後の HTTP ステータス行と本文（上限 64 KiB）を分離
  local parsed
  parsed="$(printf '%s' "$raw" | LC_ALL=C awk '
    BEGIN { code = ""; in_body = 0; body = ""; sep = ""; max_body = 65536 }
    {
      line = $0
      sub(/\r$/, "", line)
      if (!in_body) {
        if (line ~ /^HTTP\/[0-9.]+[ \t]+[0-9][0-9][0-9]/) {
          split(line, a, /[ \t]+/)
          code = a[2]
          next
        }
        if (line == "") {
          if (code ~ /^1[0-9][0-9]$/ || code == "301" || code == "302" || code == "307" || code == "308") {
            next
          }
          in_body = 1
          next
        }
      } else {
        if (body == "" && line ~ /^HTTP\/[0-9.]+[ \t]+[0-9][0-9][0-9]/) {
          split(line, a, /[ \t]+/)
          code = a[2]
          in_body = 0
          next
        }
        if (length(body) < max_body) {
          body = body sep line
          sep = "\n"
        }
      }
    }
    END {
      if (code ~ /^[0-9][0-9][0-9]$/) {
        printf "%s\n%s", code, body
      }
    }
  ')" || return 2
  [ -n "$parsed" ] || return 2
  MW_HTTP_CODE="${parsed%%$'\n'*}"
  if [ "$parsed" = "$MW_HTTP_CODE" ]; then
    MW_HTTP_BODY=""
  else
    MW_HTTP_BODY="${parsed#*$'\n'}"
  fi
  case "$MW_HTTP_CODE" in
    [0-9][0-9][0-9]) return 0 ;;
    *) MW_HTTP_CODE=""; MW_HTTP_BODY=""; return 2 ;;
  esac
}

# 1 対象 (host, owner/repo) のポリシーを 4 段で解決する。
# MW_DECISION: required | allow | note、required 時は MW_POLICY_ROW と MW_POLICY_SOURCE を設定。
ff_mw_repo_readable() { # <host> <slug> -> 0 if GET /repos/<slug> returns 200
  ff_mw_gh_api api -i --hostname "$1" "repos/${2}" && [ "$MW_HTTP_CODE" = "200" ]
}

ff_mw_resolve_target_policy() { # <host> <slug> <eff_cwd>
  local host="$1" slug="$2" eff_cwd="$3" validated
  MW_DECISION="allow"
  MW_POLICY_ROW=""
  MW_POLICY_SOURCE=""

  # 段 1: ユーザーローカル上書き台帳（最優先・ローカル即時）
  if ff_mw_lookup_user_registry "$host" "$slug"; then
    MW_DECISION="required"
    MW_POLICY_SOURCE="user-registry"
    return 0
  fi

  # 段 2: ローカル checkout の origin/HEAD（read-only、キャッシュ書込なし。先行区間の none/api-fail メモより優先）
  if [ -n "$eff_cwd" ] && ff_mw_lookup_local_origin_head "$eff_cwd" "$host" "$slug"; then
    MW_DECISION="required"
    MW_POLICY_SOURCE="origin-head"
    return 0
  fi

  # 同一呼び出し内メモ化（段 3 / 段 4 の結果を共有し、重複 API 照会を防ぐ）
  local memo_key="${host}/${slug}" mline
  while IFS= read -r mline; do
    case "$mline" in
      "${memo_key}"$'\t'*)
        local rest="${mline#"${memo_key}"$'\t'}"
        MW_DECISION="${rest%%$'\t'*}"
        rest="${rest#*$'\t'}"
        if [ "$MW_DECISION" = "required" ]; then
          MW_POLICY_SOURCE="${rest%%$'\t'*}"
          MW_POLICY_ROW="${rest#*$'\t'}"
        fi
        return 0
        ;;
    esac
  done <<EOF
${MW_MEMO:-}
EOF

  # 段 3: オンディスクキャッシュ
  ff_mw_read_cache "$host" "$slug"
  case "$MW_CACHE_STATE" in
    fresh-required)
      MW_DECISION="required"
      MW_POLICY_SOURCE="cache"
      MW_MEMO="${MW_MEMO}${MW_MEMO:+$'\n'}${memo_key}"$'\t'"required"$'\t'"${MW_POLICY_SOURCE}"$'\t'"${MW_POLICY_ROW}"
      return 0
      ;;
    fresh-none)
      MW_DECISION="allow"
      MW_MEMO="${MW_MEMO}${MW_MEMO:+$'\n'}${memo_key}"$'\t'"allow"$'\t'"cache"
      return 0
      ;;
  esac

  # 段 4: 有界 GitHub REST API 照会（404 二段判別付き）
  if ff_mw_gh_api api -i --hostname "$host" -H 'Accept: application/vnd.github.raw+json' "repos/${slug}/contents/.github/ff-merge-wrapper.json"; then
    case "$MW_HTTP_CODE" in
      200)
        if validated="$(ff_mw_validate_policy "$MW_HTTP_BODY")"; then
          ff_mw_write_cache "$host" "$slug" "required" "$MW_HTTP_BODY"
          MW_DECISION="required"
          MW_POLICY_ROW="$validated"
          MW_POLICY_SOURCE="github-api"
          MW_MEMO="${MW_MEMO}${MW_MEMO:+$'\n'}${memo_key}"$'\t'"required"$'\t'"${MW_POLICY_SOURCE}"$'\t'"${MW_POLICY_ROW}"
          return 0
        else
          ff_mw_add_note "${slug} の .github/ff-merge-wrapper.json のスキーマが不正なため検証できませんでした。"
        fi
        ;;
      404)
        # 二段判別: リポジトリ自体が 200 で読めるときだけ宣言不在（none）を確定・キャッシュする
        if ff_mw_repo_readable "$host" "$slug"; then
          ff_mw_write_cache "$host" "$slug" "none"
          MW_DECISION="allow"
          MW_MEMO="${MW_MEMO}${MW_MEMO:+$'\n'}${memo_key}"$'\t'"allow"$'\t'"github-api"
          return 0
        fi
        ff_mw_add_note "${slug} のリポジトリ情報を取得できないため（認証不一致・権限不足・一時障害の可能性）、merge wrapper 宣言の有無を確定できませんでした。"
        ;;
      *)
        ff_mw_add_note "${slug} の merge wrapper 宣言照会が HTTP ${MW_HTTP_CODE} で失敗しました。"
        ;;
    esac
  else
    ff_mw_add_note "${slug} の merge wrapper 宣言を照会できませんでした。"
  fi

  # API 照会失敗・不正時: 期限切れでも既知 required キャッシュがあれば維持して deny（fail-safe）
  if [ -n "${MW_STALE_POLICY_ROW:-}" ]; then
    MW_DECISION="required"
    MW_POLICY_ROW="$MW_STALE_POLICY_ROW"
    MW_POLICY_SOURCE="stale-cache"
    MW_MEMO="${MW_MEMO}${MW_MEMO:+$'\n'}${memo_key}"$'\t'"required"$'\t'"${MW_POLICY_SOURCE}"$'\t'"${MW_POLICY_ROW}"
    return 0
  fi

  MW_DECISION="note"
  MW_MEMO="${MW_MEMO}${MW_MEMO:+$'\n'}${memo_key}"$'\t'"note"$'\t'"api-fail"
  return 0
}

ff_mw_record_violation() { # <host> <slug> <policy_row> <source>
  local host="$1" slug="$2" row="$3" src="$4" key="${1}/${2}"
  case "$MW_VIOLATION_KEYS" in
    *"|${key}|"*) return 0 ;;
  esac
  MW_VIOLATION_KEYS="${MW_VIOLATION_KEYS}|${key}|"
  MW_VIOLATIONS="${MW_VIOLATIONS}${MW_VIOLATIONS:+$'\n'}required"$'\t'"${host}"$'\t'"${slug}"$'\t'"${row}"$'\t'"${src}"
}

# 接頭辞を剥がした値部分だけを展開する（--repo="owner/repo"・GH_REPO="owner/repo" 対応）。
ff_mw_expand_val() { # <raw_val>
  local v="${1-}"
  [ -n "$v" ] || { printf ''; return 0; }
  ff_cwd_expand "$v" 2>/dev/null
}

# 生トークンが純粋なリダイレクト演算子か判定（プロセス置換 <( / >( や 1"a>b" を除外）。
# 0 のとき MW_REDIR_TAKES_ARG に 1（次トークンが対象）または 0（結合済み）を設定する。
ff_mw_is_redir_op() { # <raw_token>
  local r="$1" rest
  MW_REDIR_TAKES_ARG=0
  case "$r" in
    '<('* | '>('*) return 1 ;;
  esac
  rest="$r"
  while :; do
    case "$rest" in
      [0-9]*) rest="${rest#?}" ;;
      *) break ;;
    esac
  done
  case "$rest" in
    '<' | '>' | '>>' | '<>' | '>|' | '<<' | '<<-' | '<<<' | '<&' | '>&')
      MW_REDIR_TAKES_ARG=1; return 0 ;;
    '&>' | '&>>')
      [ "$rest" = "$r" ] || return 1
      MW_REDIR_TAKES_ARG=1; return 0 ;;
    '&>'?*)
      [ "$rest" = "$r" ] || return 1
      MW_REDIR_TAKES_ARG=0; return 0 ;;
    '<&'[0-9-]* | '>&'[0-9-]*)
      MW_REDIR_TAKES_ARG=0; return 0 ;;
    '<'?* | '>'?*)
      case "$rest" in
        '<('* | '>('*) return 1 ;;
      esac
      MW_REDIR_TAKES_ARG=0; return 0 ;;
  esac
  return 1
}

# 生トークンが NAME=VAL の環境代入か判定（NAME は ASCII 識別子）
ff_mw_is_assign_raw() { # <raw_token>
  case "$1" in
    [abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_]*=*)
      case "${1%%=*}" in
        *[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_]*) return 1 ;;
      esac
      return 0 ;;
  esac
  return 1
}

# コマンド置換内の gh pr merge を検出（単一引用符リテラルは除外）
ff_mw_check_cmdsubst_note() { # <raw_token>
  local r="$1"
  case "$r" in
    \'*\') return 0 ;;
  esac
  case "$r" in
    *'$('*gh*merge* | *'`'*gh*merge*)
      ff_mw_add_note "コマンド置換内の gh pr merge は静的に判定できないため merge wrapper 確認を省略しました。" ;;
  esac
}

# 単一区間を走査する。bash -c / sh -c は深さ 4 まで再帰走査する。
ff_mw_scan_segment() { # <segment> <depth> [<seg_kind>] [<next_kind>]
  local seg="$1" depth="${2:-0}" seg_kind="${3:-N}" next_kind="${4:-N}"
  if [ "$depth" -gt 4 ]; then
    ff_mw_add_note "入れ子 shell の深さ上限を超えたため一部の merge 判定を省略しました。"
    return 0
  fi
  local can_mutate_env=1
  case "$seg_kind" in
    O | P | B) can_mutate_env=0 ;;
    A) [ "$next_kind" = "A" ] || can_mutate_env=0 ;;
  esac
  case "$next_kind" in
    P | B) can_mutate_env=0 ;;
  esac
  local tokens stream raw tok
  tokens="$(ff_lex_tokens "$seg")" || {
    case "$seg" in
      *gh*merge*) ff_mw_add_note "コマンドの字句解析に失敗したため一部の merge 判定を省略しました。" ;;
    esac
    return 0
  }

  local arr=() n=0 i=0
  stream="$tokens"
  while [ -n "$stream" ]; do
    case "$stream" in
      *$'\001'*) raw="${stream%%$'\001'*}"; stream="${stream#*$'\001'}" ;;
      *) break ;;
    esac
    arr[$n]="$raw"
    n=$((n + 1))
  done

  # サブシェル ( / ) に合わせて MW_ENV_GH_REPO / MW_ENV_GH_HOST / 公開状態をスタック退避・復元する
  local sub_opens=0 sub_closes=0
  local p_idx=0
  while [ "$p_idx" -lt "$n" ] && [ "${arr[$p_idx]}" = "(" ]; do
    sub_opens=$((sub_opens + 1))
    p_idx=$((p_idx + 1))
  done
  local t_idx=$((n - 1))
  while [ "$t_idx" -ge "$p_idx" ] && [ "${arr[$t_idx]}" = ")" ]; do
    sub_closes=$((sub_closes + 1))
    t_idx=$((t_idx - 1))
  done
  local _k=0
  while [ "$_k" -lt "$sub_opens" ]; do
    MW_SUB_REPO[$MW_SUB_N]="${MW_ENV_GH_REPO:-}"
    MW_SUB_HOST[$MW_SUB_N]="${MW_ENV_GH_HOST:-}"
    MW_SUB_EXP_REPO[$MW_SUB_N]="${MW_EXPORTED_GH_REPO:-0}"
    MW_SUB_EXP_HOST[$MW_SUB_N]="${MW_EXPORTED_GH_HOST:-0}"
    MW_SUB_N=$((MW_SUB_N + 1))
    _k=$((_k + 1))
  done

  # export / unset で持続する GH_REPO / GH_HOST を追跡しつつ、実行コマンド位置を特定する
  local ack=0 inline_repo="" inline_host="" has_inline_repo=0 has_inline_host=0
  local mode="cmd" consume=0 resume="" shell_has_c=0 shell_opt_end=0 env_unset_next=0
  local cmd_idx=-1 cmd_verb cmd_base aname aval_raw aval_exp
  local ran_special=0 has_non_assign_cmd=0

  while [ "$i" -lt "$n" ]; do
    raw="${arr[$i]}"
    if [ "$consume" -eq 1 ]; then
      consume=0
      if [ "$env_unset_next" -eq 1 ]; then
        env_unset_next=0
        tok="$(ff_cwd_unquote "$raw")"
        case "$tok" in
          GH_REPO) inline_repo=""; has_inline_repo=1 ;;
          GH_HOST) inline_host=""; has_inline_host=1 ;;
        esac
      fi
      [ -n "$resume" ] && mode="$resume"
      resume=""
      i=$((i + 1))
      continue
    fi
    case "$raw" in
      '{' | '}' | '(' | ')') i=$((i + 1)); continue ;;
    esac
    if ff_mw_is_redir_op "$raw"; then
      if [ "$MW_REDIR_TAKES_ARG" -eq 1 ]; then
        consume=1; resume="$mode"
      fi
      i=$((i + 1))
      continue
    fi

    # cmd / env モードでの NAME=VAL 代入は接頭辞と値を分離して展開する（GH_REPO="owner/repo" 等に対応）
    if [ "$mode" = "cmd" ] || [ "$mode" = "env" ]; then
      if ff_mw_is_assign_raw "$raw"; then
        aname="${raw%%=*}"
        aval_raw="${raw#*=}"
        ff_mw_check_cmdsubst_note "$aval_raw"
        if aval_exp="$(ff_mw_expand_val "$aval_raw")"; then
          :
        else
          aval_exp=""
        fi
        case "$aname" in
          FF_MERGE_WRAPPER_ACK) [ "$aval_exp" = "1" ] && ack=1 ;;
          GH_REPO) inline_repo="$aval_exp"; has_inline_repo=1 ;;
          GH_HOST) inline_host="$aval_exp"; has_inline_host=1 ;;
        esac
        i=$((i + 1))
        continue
      fi
    fi

    if ! tok="$(ff_cwd_expand "$raw" 2>/dev/null)"; then
      tok="$(ff_cwd_unquote "$raw")"
    fi

    case "$mode" in
      cmd)
        cmd_verb="${tok#\\}"
        cmd_base="${cmd_verb##*/}"
        case "$cmd_base" in
          ! | if | then | else | elif | do | while | until | builtin) ;;
          export)
            ran_special=1
            if [ "$can_mutate_env" -eq 1 ]; then
              local j=$((i + 1)) eraw ename eval_raw eval_exp
              while [ "$j" -lt "$n" ]; do
                eraw="${arr[$j]}"
                case "$eraw" in
                  '(' | ')' | '{' | '}') j=$((j + 1)); continue ;;
                  -*) j=$((j + 1)); continue ;;
                esac
                if ff_mw_is_assign_raw "$eraw"; then
                  ename="${eraw%%=*}"
                  eval_raw="${eraw#*=}"
                  ff_mw_check_cmdsubst_note "$eval_raw"
                  eval_exp="$(ff_mw_expand_val "$eval_raw" || ff_cwd_unquote "$eval_raw")"
                  case "$ename" in
                    GH_REPO) MW_ENV_GH_REPO="$eval_exp"; MW_EXPORTED_GH_REPO=1 ;;
                    GH_HOST) MW_ENV_GH_HOST="$eval_exp"; MW_EXPORTED_GH_HOST=1 ;;
                  esac
                else
                  ename="$(ff_cwd_unquote "$eraw")"
                  case "$ename" in
                    GH_REPO)
                      MW_EXPORTED_GH_REPO=1
                      if eval_exp="$(ff_cwd_var GH_REPO 2>/dev/null)"; then
                        MW_ENV_GH_REPO="$eval_exp"
                      fi ;;
                    GH_HOST)
                      MW_EXPORTED_GH_HOST=1
                      if eval_exp="$(ff_cwd_var GH_HOST 2>/dev/null)"; then
                        MW_ENV_GH_HOST="$eval_exp"
                      fi ;;
                  esac
                fi
                j=$((j + 1))
              done
            fi
            break
            ;;
          unset)
            ran_special=1
            if [ "$can_mutate_env" -eq 1 ]; then
              local j=$((i + 1)) uraw utok
              while [ "$j" -lt "$n" ]; do
                uraw="${arr[$j]}"
                utok="$(ff_cwd_unquote "$uraw")"
                case "$utok" in
                  GH_REPO) MW_ENV_GH_REPO=""; MW_EXPORTED_GH_REPO=0 ;;
                  GH_HOST) MW_ENV_GH_HOST=""; MW_EXPORTED_GH_HOST=0 ;;
                esac
                j=$((j + 1))
              done
            fi
            break
            ;;
          command) has_non_assign_cmd=1; mode="command" ;;
          env) has_non_assign_cmd=1; mode="env" ;;
          exec) has_non_assign_cmd=1; mode="exec" ;;
          sudo) has_non_assign_cmd=1; mode="sudo" ;;
          nohup | time) has_non_assign_cmd=1; mode="simplewrap" ;;
          nice) has_non_assign_cmd=1; mode="nice" ;;
          timeout | gtimeout) has_non_assign_cmd=1; mode="timeout" ;;
          bash | sh) has_non_assign_cmd=1; mode="shell"; shell_has_c=0; shell_opt_end=0 ;;
          gh | gh.exe) has_non_assign_cmd=1; cmd_idx=$i; break ;;
          *) has_non_assign_cmd=1; break ;;
        esac ;;
      command)
        case "$tok" in
          --) mode="cmd" ;;
          -*[vV]*) break ;;
          -*) ;;
          *) mode="cmd"; continue ;;
        esac ;;
      env)
        case "$tok" in
          -u | --unset) consume=1; resume="env"; env_unset_next=1 ;;
          --unset=*)
            case "${tok#--unset=}" in
              GH_REPO) inline_repo=""; has_inline_repo=1 ;;
              GH_HOST) inline_host=""; has_inline_host=1 ;;
            esac ;;
          -i | --ignore-environment)
            inline_repo=""; has_inline_repo=1
            inline_host=""; has_inline_host=1 ;;
          -C | --chdir | -S | --split-string) consume=1; resume="env" ;;
          -0 | -v | --chdir=* | --split-string=*) ;;
          --) mode="cmd" ;;
          -*) ;;
          *) mode="cmd"; continue ;;
        esac ;;
      exec)
        case "$tok" in
          -a) consume=1; resume="exec" ;;
          --) mode="cmd" ;;
          -*) ;;
          *) mode="cmd"; continue ;;
        esac ;;
      sudo)
        case "$tok" in
          --) mode="cmd" ;;
          -u | -g | -p | -C | -D | -R | -T | --user | --group | --prompt | --chdir) consume=1; resume="sudo" ;;
          -*) ;;
          *) mode="cmd"; continue ;;
        esac ;;
      simplewrap)
        case "$tok" in
          --) mode="cmd" ;;
          -*) ;;
          *) mode="cmd"; continue ;;
        esac ;;
      nice)
        case "$tok" in
          -n | --adjustment) consume=1; resume="nice" ;;
          --) mode="cmd" ;;
          -*) ;;
          *) mode="cmd"; continue ;;
        esac ;;
      timeout)
        case "$tok" in
          -k | --kill-after | -s | --signal) consume=1; resume="timeout" ;;
          --) mode="timeoutdur" ;;
          -*) ;;
          *) mode="cmd" ;;
        esac ;;
      timeoutdur) mode="cmd" ;;
      shell)
        if [ "$shell_opt_end" -eq 0 ]; then
          case "$tok" in
            --) shell_opt_end=1; i=$((i + 1)); continue ;;
            -c) shell_has_c=1; i=$((i + 1)); continue ;;
            --rcfile | --init-file | -o | -O | +o | +O) consume=1; resume="shell"; i=$((i + 1)); continue ;;
            --*) i=$((i + 1)); continue ;;
            +*) i=$((i + 1)); continue ;;
            -*c*) shell_has_c=1; i=$((i + 1)); continue ;;
            -*) i=$((i + 1)); continue ;;
          esac
        fi
        # 最初の非オプション引数: -c が指定されていればスクリプト本文として再帰走査する
        if [ "$shell_has_c" -eq 1 ]; then
          ran_special=1
          local saved_cwd="${SCW_CWD:-}" saved_unk="${SCW_UNKNOWN:-0}" saved_vars="${SCW_VARS:-}"
          local saved_env_repo="${MW_ENV_GH_REPO:-}" saved_env_host="${MW_ENV_GH_HOST:-}"
          local saved_exp_repo="${MW_EXPORTED_GH_REPO:-0}" saved_exp_host="${MW_EXPORTED_GH_HOST:-0}"
          local saved_mw_sub_n="$MW_SUB_N"
          if [ "$has_inline_repo" -eq 1 ]; then MW_ENV_GH_REPO="$inline_repo"; MW_EXPORTED_GH_REPO=1; fi
          if [ "$has_inline_host" -eq 1 ]; then MW_ENV_GH_HOST="$inline_host"; MW_EXPORTED_GH_HOST=1; fi
          local inner_code inner_segs iraw iseg ikind inext_kind
          if inner_code="$(ff_lex_code "$tok" 2>/dev/null)" && inner_segs="$(ff_lex_segments "$inner_code" 2>/dev/null)"; then
            while [ -n "$inner_segs" ]; do
              iraw="${inner_segs%%$'\001'*}"
              case "$inner_segs" in
                *$'\001'*) inner_segs="${inner_segs#*$'\001'}" ;;
                *) break ;;
              esac
              ikind="${iraw%"${iraw#?}"}"
              iseg="${iraw#?}"
              inext_kind="N"
              [ -n "$inner_segs" ] && inext_kind="${inner_segs%"${inner_segs#?}"}"
              [ -n "$iseg" ] || continue
              ff_mw_scan_segment "$iseg" $((depth + 1)) "$ikind" "$inext_kind"
              ff_cwd_track "$iseg" || true
            done
          else
            case "$tok" in
              *gh*merge*) ff_mw_add_note "bash -c 内の字句解析に失敗したため merge 判定を省略しました。" ;;
            esac
          fi
          SCW_CWD="$saved_cwd"
          SCW_UNKNOWN="$saved_unk"
          SCW_VARS="$saved_vars"
          MW_ENV_GH_REPO="$saved_env_repo"
          MW_ENV_GH_HOST="$saved_env_host"
          MW_EXPORTED_GH_REPO="$saved_exp_repo"
          MW_EXPORTED_GH_HOST="$saved_exp_host"
          MW_SUB_N="$saved_mw_sub_n"
        fi
        break
        ;;
    esac
    i=$((i + 1))
  done

  # 既に export 済みの変数への単独代入（GH_REPO=owner/repo）は以降のコマンドへ反映する
  if [ "$has_non_assign_cmd" -eq 0 ] && [ "$cmd_idx" -lt 0 ] && [ "$ran_special" -eq 0 ] && [ "$can_mutate_env" -eq 1 ]; then
    if [ "$has_inline_repo" -eq 1 ] && [ "${MW_EXPORTED_GH_REPO:-0}" -eq 1 ]; then
      MW_ENV_GH_REPO="$inline_repo"
    fi
    if [ "$has_inline_host" -eq 1 ] && [ "${MW_EXPORTED_GH_HOST:-0}" -eq 1 ]; then
      MW_ENV_GH_HOST="$inline_host"
    fi
  fi

  if [ "$cmd_idx" -ge 0 ]; then
    # gh の引数走査: pr と merge の位置、-R/--repo/--hostname（後勝ち）、短縮フラグ結合、--help/--disable-auto[=bool]、PR URL を抽出
    local stage="gh" repo_arg="" repo_unresolved=0 host_arg="" pr_url="" is_help=0 is_disable=0
    local j=$((cmd_idx + 1)) arg raw_arg val_raw val_exp arg_resolved=0 raw_val frest fch bool_val
    while [ "$j" -lt "$n" ]; do
      raw_arg="${arr[$j]}"
      case "$raw_arg" in
        '{' | '}' | '(' | ')') j=$((j + 1)); continue ;;
      esac
      if ff_mw_is_redir_op "$raw_arg"; then
        [ "$MW_REDIR_TAKES_ARG" -eq 1 ] && j=$((j + 1))
        j=$((j + 1))
        continue
      fi

      # --repo=... / --hostname=... は値部分だけを展開する（--repo="owner/repo" 等に対応）
      case "$raw_arg" in
        --repo=*)
          raw_val="${raw_arg#--repo=}"
          if val_exp="$(ff_mw_expand_val "$raw_val")"; then
            repo_arg="$val_exp"; repo_unresolved=0
          else
            repo_arg=""; repo_unresolved=1
          fi
          j=$((j + 1)); continue ;;
        --hostname=*)
          raw_val="${raw_arg#--hostname=}"
          host_arg="$(ff_mw_expand_val "$raw_val" || ff_cwd_unquote "$raw_val")"
          j=$((j + 1)); continue ;;
      esac

      if val_exp="$(ff_cwd_expand "$raw_arg" 2>/dev/null)"; then
        arg="$val_exp"
        arg_resolved=1
      else
        arg="$(ff_cwd_unquote "$raw_arg")"
        arg_resolved=0
      fi

      # 全体引用された "--repo=..." / "--hostname=..."
      case "$arg" in
        --repo=*)
          if [ "$arg_resolved" -eq 1 ]; then repo_arg="${arg#--repo=}"; repo_unresolved=0
          else repo_arg=""; repo_unresolved=1; fi
          j=$((j + 1)); continue ;;
        --hostname=*)
          host_arg="${arg#--hostname=}"
          j=$((j + 1)); continue ;;
      esac

      case "$stage" in
        gh)
          case "$arg" in
            pr) stage="pr" ;;
            -h | --help) is_help=1 ;;
            --help=*)
              bool_val="$(ff_mw_lower "${arg#--help=}")"
              case "$bool_val" in 1|t|true) is_help=1 ;; 0|f|false) is_help=0 ;; esac ;;
            -R | --repo)
              j=$((j + 1))
              [ "$j" -lt "$n" ] || { repo_unresolved=1; break; }
              val_raw="${arr[$j]}"
              if val_exp="$(ff_mw_expand_val "$val_raw")"; then
                repo_arg="$val_exp"; repo_unresolved=0
              else
                repo_arg=""; repo_unresolved=1
              fi ;;
            -R?*)
              raw_val="${raw_arg#-R}"
              if val_exp="$(ff_mw_expand_val "$raw_val")"; then
                repo_arg="$val_exp"; repo_unresolved=0
              elif [ "$arg_resolved" -eq 1 ]; then
                repo_arg="${arg#-R}"; repo_unresolved=0
              else
                repo_arg=""; repo_unresolved=1
              fi ;;
            --hostname)
              j=$((j + 1))
              [ "$j" -lt "$n" ] || break
              val_raw="${arr[$j]}"
              host_arg="$(ff_mw_expand_val "$val_raw" || ff_cwd_unquote "$val_raw")" ;;
            -*) ;;
            *) stage="other"; break ;;
          esac ;;
        pr)
          case "$arg" in
            merge) stage="merge" ;;
            -h | --help) is_help=1 ;;
            --help=*)
              bool_val="$(ff_mw_lower "${arg#--help=}")"
              case "$bool_val" in 1|t|true) is_help=1 ;; 0|f|false) is_help=0 ;; esac ;;
            -R | --repo)
              j=$((j + 1))
              [ "$j" -lt "$n" ] || { repo_unresolved=1; break; }
              val_raw="${arr[$j]}"
              if val_exp="$(ff_mw_expand_val "$val_raw")"; then
                repo_arg="$val_exp"; repo_unresolved=0
              else
                repo_arg=""; repo_unresolved=1
              fi ;;
            -R?*)
              raw_val="${raw_arg#-R}"
              if val_exp="$(ff_mw_expand_val "$raw_val")"; then
                repo_arg="$val_exp"; repo_unresolved=0
              elif [ "$arg_resolved" -eq 1 ]; then
                repo_arg="${arg#-R}"; repo_unresolved=0
              else
                repo_arg=""; repo_unresolved=1
              fi ;;
            --hostname)
              j=$((j + 1))
              [ "$j" -lt "$n" ] || break
              val_raw="${arr[$j]}"
              host_arg="$(ff_mw_expand_val "$val_raw" || ff_cwd_unquote "$val_raw")" ;;
            -*) ;;
            *) stage="other"; break ;;
          esac ;;
        merge)
          case "$arg" in
            -h | --help) is_help=1 ;;
            --help=*)
              bool_val="$(ff_mw_lower "${arg#--help=}")"
              case "$bool_val" in 1|t|true) is_help=1 ;; 0|f|false) is_help=0 ;; esac ;;
            --disable-auto) is_disable=1 ;;
            --disable-auto=*)
              bool_val="$(ff_mw_lower "${arg#--disable-auto=}")"
              case "$bool_val" in 1|t|true) is_disable=1 ;; 0|f|false) is_disable=0 ;; esac ;;
            -R | --repo)
              j=$((j + 1))
              [ "$j" -lt "$n" ] || { repo_unresolved=1; break; }
              val_raw="${arr[$j]}"
              if val_exp="$(ff_mw_expand_val "$val_raw")"; then
                repo_arg="$val_exp"; repo_unresolved=0
              else
                repo_arg=""; repo_unresolved=1
              fi ;;
            --hostname)
              j=$((j + 1))
              [ "$j" -lt "$n" ] || break
              val_raw="${arr[$j]}"
              host_arg="$(ff_mw_expand_val "$val_raw" || ff_cwd_unquote "$val_raw")" ;;
            -t | --subject | -b | --body | -F | --body-file | --match-head-commit | -A | --author-email)
              j=$((j + 1)) ;;
            --*) ;;
            -[!-]*)
              # 短縮フラグ結合（-sR owner/repo, -sdR"owner/repo", -sb --help 等）を 1 文字ずつ走査
              frest="${raw_arg#-}"
              if [ "$frest" = "$raw_arg" ]; then
                frest="${arg#-}"
              fi
              while [ -n "$frest" ]; do
                fch="${frest%"${frest#?}"}"
                frest="${frest#?}"
                case "$fch" in
                  h) is_help=1 ;;
                  R)
                    if [ -n "$frest" ]; then
                      if val_exp="$(ff_mw_expand_val "$frest")"; then
                        repo_arg="$val_exp"; repo_unresolved=0
                      else
                        repo_arg=""; repo_unresolved=1
                      fi
                    else
                      j=$((j + 1))
                      if [ "$j" -lt "$n" ]; then
                        val_raw="${arr[$j]}"
                        if val_exp="$(ff_mw_expand_val "$val_raw")"; then
                          repo_arg="$val_exp"; repo_unresolved=0
                        else
                          repo_arg=""; repo_unresolved=1
                        fi
                      else
                        repo_unresolved=1
                      fi
                    fi
                    break ;;
                  b | t | F | A)
                    if [ -z "$frest" ]; then
                      j=$((j + 1))
                    fi
                    break ;;
                esac
              done ;;
            *)
              case "$(ff_mw_lower "$arg")" in
                https://*/pull/[0-9]* | http://*/pull/[0-9]*)
                  [ -n "$pr_url" ] || pr_url="$arg" ;;
              esac ;;
          esac ;;
      esac
      j=$((j + 1))
    done

    if [ "$stage" = "merge" ] && [ "$is_help" -eq 0 ] && [ "$is_disable" -eq 0 ] && [ "$ack" -eq 0 ]; then
      # 対象 (host, owner/repo) の解決優先順位は gh CLI に合わせる:
      #   1. PR URL（gh は --repo より PR URL を優先して実効マージ先を決める）
      #   2. --repo / -R
      #   3. GH_REPO（区間前置 > export 済み環境）
      #   4. cwd git remote（remote.<name>.gh-resolved → origin → 先頭リモート）
      local eff_host="github.com"
      if [ -n "$host_arg" ]; then eff_host="$host_arg"
      elif [ "$has_inline_host" -eq 1 ]; then eff_host="${inline_host:-github.com}"
      elif [ -n "${MW_ENV_GH_HOST:-}" ]; then eff_host="$MW_ENV_GH_HOST"
      fi

      local pair="" target_host="" target_slug="" resolved_ok=1
      if [ -n "$pr_url" ]; then
        pair="$(ff_mw_parse_pr_url "$pr_url")" || {
          ff_mw_add_note "gh pr merge の PR URL を解釈できないため merge wrapper 確認を省略しました。"
          resolved_ok=0
        }
      elif [ "$repo_unresolved" -eq 1 ]; then
        ff_mw_add_note "gh pr merge の --repo 値が未解決変数のため merge wrapper 確認を省略しました。"
        resolved_ok=0
      elif [ -n "$repo_arg" ]; then
        pair="$(ff_mw_parse_repo_spec "$repo_arg" "$eff_host")" || {
          ff_mw_add_note "gh pr merge の --repo（${repo_arg}）を解釈できないため merge wrapper 確認を省略しました。"
          resolved_ok=0
        }
      elif [ "$has_inline_repo" -eq 1 ]; then
        if [ -n "$inline_repo" ]; then
          pair="$(ff_mw_parse_repo_spec "$inline_repo" "$eff_host")" || {
            ff_mw_add_note "GH_REPO（${inline_repo}）を解釈できないため merge wrapper 確認を省略しました。"
            resolved_ok=0
          }
        else
          # GH_REPO= や env -u GH_REPO / env -i で明示解除 → cwd git remote へ
          if [ "${SCW_UNKNOWN:-0}" -eq 0 ] && [ -n "${SCW_CWD:-}" ]; then
            pair="$(ff_mw_git_remote_repo "$SCW_CWD")" || pair=""
          fi
          if [ -z "$pair" ]; then
            ff_mw_add_note "gh pr merge の対象リポジトリを作業ディレクトリから特定できないため merge wrapper 確認を省略しました。"
            resolved_ok=0
          fi
        fi
      elif [ -n "${MW_ENV_GH_REPO:-}" ]; then
        pair="$(ff_mw_parse_repo_spec "$MW_ENV_GH_REPO" "$eff_host")" || {
          ff_mw_add_note "GH_REPO（${MW_ENV_GH_REPO}）を解釈できないため merge wrapper 確認を省略しました。"
          resolved_ok=0
        }
      else
        if [ "${SCW_UNKNOWN:-0}" -eq 0 ] && [ -n "${SCW_CWD:-}" ]; then
          pair="$(ff_mw_git_remote_repo "$SCW_CWD")" || pair=""
        fi
        if [ -z "$pair" ]; then
          ff_mw_add_note "gh pr merge の対象リポジトリを作業ディレクトリから特定できないため merge wrapper 確認を省略しました。"
          resolved_ok=0
        fi
      fi

      if [ "$resolved_ok" -eq 1 ]; then
        target_host="${pair%%$'\t'*}"
        target_slug="${pair#*$'\t'}"
        # 呼び出し元 cwd が ASDD features.hooks=false の場合、その呼び出し元自身のリポジトリだけを免除し、
        # 別リポジトリを明示したマージは止め続ける
        if [ -n "${MW_ASDD_DISABLED_CWD:-}" ]; then
          local asdd_pair asdd_host asdd_slug
          if asdd_pair="$(ff_mw_git_remote_repo "$MW_ASDD_DISABLED_CWD")"; then
            asdd_host="${asdd_pair%%$'\t'*}"
            asdd_slug="${asdd_pair#*$'\t'}"
            if [ "$asdd_host" = "$target_host" ] && [ "$asdd_slug" = "$target_slug" ]; then
              resolved_ok=0
            fi
          fi
        fi
      fi

      if [ "$resolved_ok" -eq 1 ]; then
        local eff_cwd=""
        [ "${SCW_UNKNOWN:-0}" -eq 0 ] && eff_cwd="${SCW_CWD:-}"

        ff_mw_resolve_target_policy "$target_host" "$target_slug" "$eff_cwd"
        if [ "$MW_DECISION" = "required" ]; then
          ff_mw_record_violation "$target_host" "$target_slug" "$MW_POLICY_ROW" "$MW_POLICY_SOURCE"
        fi
      fi
    fi
  elif [ "$ran_special" -eq 0 ]; then
    # gh を直接実行しなかった区間でも、非単一引用トークン内の $(gh pr merge ...) 等があれば通知する
    local ci=0
    while [ "$ci" -lt "$n" ]; do
      ff_mw_check_cmdsubst_note "${arr[$ci]}"
      ci=$((ci + 1))
    done
  fi

  # ) の数だけサブシェル退避済み環境変数を復元
  while [ "$sub_closes" -gt 0 ]; do
    if [ "$MW_SUB_N" -gt 0 ]; then
      MW_SUB_N=$((MW_SUB_N - 1))
      MW_ENV_GH_REPO="${MW_SUB_REPO[$MW_SUB_N]}"
      MW_ENV_GH_HOST="${MW_SUB_HOST[$MW_SUB_N]}"
      MW_EXPORTED_GH_REPO="${MW_SUB_EXP_REPO[$MW_SUB_N]}"
      MW_EXPORTED_GH_HOST="${MW_SUB_EXP_HOST[$MW_SUB_N]}"
    fi
    sub_closes=$((sub_closes - 1))
  done
  return 0
}

ff_merge_wrapper_judge() { # <cmd> <cwd>
  local cmd="${1-}" cwd="${2-}" code segments raw seg skind nkind
  MW_VIOLATIONS=""
  MW_VIOLATION_KEYS=""
  MW_NOTES=""
  MW_MEMO=""
  MW_GH_CALLS=0
  MW_GH_STARTED=""
  MW_GH_CUT=0
  MW_ENV_GH_REPO="${GH_REPO:-}"
  MW_ENV_GH_HOST="${GH_HOST:-}"
  MW_EXPORTED_GH_REPO=0
  MW_EXPORTED_GH_HOST=0
  [ "${GH_REPO+set}" = "set" ] && MW_EXPORTED_GH_REPO=1
  [ "${GH_HOST+set}" = "set" ] && MW_EXPORTED_GH_HOST=1
  MW_SUB_N=0
  MW_SUB_REPO=()
  MW_SUB_HOST=()
  MW_SUB_EXP_REPO=()
  MW_SUB_EXP_HOST=()

  case "$cmd" in
    *$'\001'*)
      printf 'note\n%s\n' 'コマンドに制御文字が含まれるため merge wrapper 確認を省略しました。'
      return 0 ;;
  esac

  if ff_host_is_msys "${OSTYPE:-}"; then
    MW_GH_ALARM=3
    MW_GH_BUDGET=8
  else
    MW_GH_ALARM=2
    MW_GH_BUDGET=5
  fi

  if ! code="$(ff_lex_code "$cmd")"; then
    printf 'note\n%s\n' 'コマンドの字句解析に失敗したため merge wrapper 確認を省略しました。'
    return 0
  fi
  if ! segments="$(ff_lex_segments "$code")"; then
    printf 'note\n%s\n' 'コマンドの区間分割に失敗したため merge wrapper 確認を省略しました。'
    return 0
  fi

  ff_cwd_init "$cwd" "$cmd"
  while [ -n "$segments" ]; do
    raw="${segments%%$'\001'*}"
    case "$segments" in
      *$'\001'*) segments="${segments#*$'\001'}" ;;
      *) break ;;
    esac
    skind="${raw%"${raw#?}"}"
    seg="${raw#?}"
    nkind="N"
    [ -n "$segments" ] && nkind="${segments%"${segments#?}"}"
    [ -n "$seg" ] || continue
    ff_mw_scan_segment "$seg" 0 "$skind" "$nkind"
    ff_cwd_track "$seg" || true
  done

  if [ -n "$MW_VIOLATIONS" ]; then
    printf 'deny\n%s\n' "$MW_VIOLATIONS"
    if [ -n "$MW_NOTES" ]; then
      local nline
      while IFS= read -r nline; do
        [ -n "$nline" ] && printf 'note\t%s\n' "$nline"
      done <<EOF
$MW_NOTES
EOF
    fi
    return 0
  fi
  if [ -n "$MW_NOTES" ]; then
    local joined="${MW_NOTES//$'\n'/ }"
    printf 'note\n%s\n' "$joined"
    return 0
  fi
  printf 'allow\n'
  return 0
}
