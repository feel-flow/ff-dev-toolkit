#!/usr/bin/env bash
#
# 規約外の作業ブランチ作成・改名・push を静的に検出する共有ヘルパ（Issue `#3166`）。
# PreToolUse の hooks/guard-branch-name.sh が入力取り出し・停止文・通知を持ち、判定本体はここ。
#
# 依存ライブラリ（呼び出し側が先に source する）:
#   - tests/lib/review-shell-lex.sh  (ff_lex_code, ff_lex_segments, ff_lex_tokens)
#   - tests/lib/shell-cwd-track.sh   (ff_cwd_init, ff_cwd_track, ff_cwd_expand, ff_cwd_unquote, ff_cwd_var)
#   - scripts/lib/branch-issue.sh    (ff_branch_issue_parse, ff_branch_hash_hint)
#
# 公開関数:
#   ff_branch_name_judge <command> <cwd>
#     stdout 1 行目:
#       allow
#       deny
#       note
#     deny の 2 行目以降は違反ごとに 1 行:
#       violation\t<action>\t<branch>\t<source>\t<hint>\t<doc>\t<suggestion>
#       （action = create | rename | push | push-refspec、source = default | origin-head | worktree）
#       （補助通知がある場合は `note\t<message>` 行も続けて出す）
#     note の 2 行目は解析・宣言読込・リポジトリ特定できなかった理由。rc は常に 0。
#   ff_branch_name_hints <command> <cwd>
#     ff_branch_name_judge と同じ走査（字句解析・cwd 追跡・作業先の解決）で、作成・改名するブランチごとに
#     その作業先のポリシーで通る `#` 付きの名前（ff_branch_hash_hint の候補）を `<branch>\t<hint>` の行で
#     出す（hooks/warn-missing-ff-effort.sh の案内用。Issue `#3215`）。通る名前が無い・作業先やポリシーを
#     確定できないブランチは出さない。区間先頭の ACK は見ない（案内した名前への改名は ACK なしで通す必要が
#     あるため）。rc は常に 0。
#
# 宣言ファイル（リポジトリ固有ルール、.github/ff-branch-name.json）:
#   解決順: (1) refs/remotes/origin/HEAD:.github/ff-branch-name.json（既定ブランチ正本、blob かつ 4096 B 以下）
#           → (2) <toplevel>/.github/ff-branch-name.json（.github とファイル本体ともに非 symlink・通常ファイル・4096 B 以下）
#           → (3) 既定ルール
#   存在する宣言ファイルが不正 JSON / 不正スキーマ / 未知キー / 不正正規表現 / symlink / 上限超過のときは、
#   黙殺せず note を出してそのリポジトリの検査を fail-open にする。
#
# 抜け道:
#   区間先頭の FF_BRANCH_NAME_ACK=1 はその区間（および内側の bash -c）だけ通す（プロセス環境は無視）。
#
# bash 3.2（stock macOS）互換。環境分岐は持たない（env-branch-contract 準拠）。

ff_bn_sanitize() {
  local s="${1-}"
  s="${s//$'\r'/}"
  s="${s//$'\n'/}"
  s="${s//$'\t'/}"
  printf '%s' "$s"
}

ff_bn_is_assignment() {
  case "${1-}" in
    [abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_]*=*)
      case "${1%%=*}" in
        *[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_]*) return 1 ;;
      esac
      return 0 ;;
  esac
  return 1
}

ff_bn_is_ack() { # <raw_token>
  local t="${1-}" val
  case "$t" in
    FF_BRANCH_NAME_ACK=*) val="${t#FF_BRANCH_NAME_ACK=}" ;;
    *) return 1 ;;
  esac
  val="$(ff_cwd_unquote "$val")"
  [ "$val" = "1" ]
}

ff_bn_is_git() { # <cmd>
  case "${1-}" in
    git | */git | '\git' | git.exe | */git.exe) return 0 ;;
  esac
  return 1
}

ff_bn_is_shell() { # <cmd>
  case "${1-}" in
    bash | sh | zsh | dash | ksh | */bash | */sh | */zsh | */dash | */ksh | '\bash' | '\sh') return 0 ;;
  esac
  return 1
}

ff_bn_add_note() {
  local msg="${1-}"
  [ -n "$msg" ] || return 0
  case "${BN_NOTES:-}" in
    *"$msg"*) return 0 ;;
  esac
  BN_NOTES="${BN_NOTES:-}${BN_NOTES:+$'\n'}${msg}"
}

# 生トークンが純粋なリダイレクト演算子か判定（プロセス置換 <( / >( は除外）。
# 0 のとき BN_REDIR_TAKES_ARG に 1（次トークンが対象）または 0（結合済み）を設定する。
ff_bn_is_redir_op() { # <raw_token>
  local r="${1-}" rest
  BN_REDIR_TAKES_ARG=0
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
      BN_REDIR_TAKES_ARG=1; return 0 ;;
    '&>' | '&>>')
      [ "$rest" = "$r" ] || return 1
      BN_REDIR_TAKES_ARG=1; return 0 ;;
    '&>'?*)
      [ "$rest" = "$r" ] || return 1
      BN_REDIR_TAKES_ARG=0; return 0 ;;
    '<&'[0-9-]* | '>&'[0-9-]*)
      BN_REDIR_TAKES_ARG=0; return 0 ;;
    '<'?* | '>'?*)
      case "$rest" in
        '<('* | '>('*) return 1 ;;
      esac
      BN_REDIR_TAKES_ARG=0; return 0 ;;
  esac
  return 1
}

# --opt=VAL 形の生トークンから値の生トークン表現を取り出す（引用を外側に寄せる）
ff_bn_eq_raw_val() { # <raw> <prefix>
  local raw="${1-}" prefix="${2-}" inner=""
  case "$raw" in
    \'*\')
      inner="${raw#\'}"
      inner="${inner%\'}"
      inner="${inner#"$prefix"}"
      printf "'%s'" "$inner" ;;
    \"*\")
      inner="${raw#\"}"
      inner="${inner%\"}"
      inner="${inner#"$prefix"}"
      printf '"%s"' "$inner" ;;
    *)
      printf '%s' "${raw#"$prefix"}" ;;
  esac
}

# 字面で決まる値に展開する。未解決変数・コマンド置換等を含めば rc 1。
# ダブルクォート内では `'` や `*`・`?`・`[` は字面のまま解釈されるため、`$` / `` ` `` / `\` / 内側 `"` を
# 含まない純粋な二重引用リテラル（例: `bash -c "git switch -c 'feat/x'"` や `"refs/heads/*:refs/heads/*"`）も許容する。
ff_bn_expand_static() { # <raw>
  local raw="${1-}" val="" inner=""
  [ -n "$raw" ] || return 1
  if val="$(ff_cwd_expand "$raw" 2>/dev/null)"; then
    val="${val//$'\r'/}"
    [ -n "$val" ] || return 1
    printf '%s' "$val"
    return 0
  fi
  case "$raw" in
    \"*\")
      inner="${raw#\"}"
      inner="${inner%\"}"
      case "$inner" in
        *'$'* | *'`'* | *\\* | *\"*) return 1 ;;
      esac
      inner="${inner//$'\r'/}"
      [ -n "$inner" ] || return 1
      printf '%s' "$inner"
      return 0 ;;
  esac
  return 1
}

ff_bn_norm_dir() { # <dir>
  local d="${1-}" p=""
  [ -n "$d" ] || return 0
  if [ -d "$d" ] && p="$(CDPATH='' cd -P -- "$d" 2>/dev/null && pwd -P)" && [ -n "$p" ]; then
    printf '%s' "$p"
    return 0
  fi
  while [ "${#d}" -gt 1 ]; do
    case "$d" in
      */) d="${d%/}" ;;
      *) break ;;
    esac
  done
  printf '%s' "$d"
}

# 生 JSON テキスト（最大 4096 バイト）を検証・正規化し、行ベースの安全形式を出力する。
# 不正時は rc 1。
ff_bn_validate_policy_json() { # <raw_json>
  local raw="${1-}" byte_len out line kind pat rc=0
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
      def check_pat:
        if type != "string" or length == 0 or length > 256 then error("bad-pattern")
        elif test("[\u0000-\u001f\u007f]") then error("ctrl-pattern")
        else .
        end;
      def check_branch:
        if type != "string" or length == 0 or length > 128 then error("bad-branch")
        elif test("[\u0000-\u0020\u007f]") then error("ctrl-branch")
        else .
        end;
      if type != "object" then error("not-object") else . end
      | if ((keys - ["version","allow_patterns","deny_patterns","include_default_exemptions","protected_branches","hint","doc","$schema"]) | length) > 0 then error("unknown-key") else . end
      | if ((.version | type) != "number") or (.version != 1) or ((.version | floor) != .version) then error("bad-version") else . end
      | (if has("allow_patterns") and .allow_patterns != null then
           if (.allow_patterns | type) != "array" or (.allow_patterns | length) == 0 or (.allow_patterns | length) > 32 then error("bad-allow")
           else (.allow_patterns | map(check_pat))
           end
         else null end) as $allow
      | (if has("deny_patterns") and .deny_patterns != null then
           if (.deny_patterns | type) != "array" or (.deny_patterns | length) > 32 then error("bad-deny")
           else (.deny_patterns | map(check_pat))
           end
         else [] end) as $deny
      | (if has("include_default_exemptions") and .include_default_exemptions != null then
           if (.include_default_exemptions | type) == "boolean" then (if .include_default_exemptions then "1" else "0" end)
           else error("bad-exempt") end
         else "1" end) as $exempt
      | (if has("protected_branches") and .protected_branches != null then
           if (.protected_branches | type) != "array" or (.protected_branches | length) > 16 then error("bad-prot")
           else (.protected_branches | map(check_branch))
           end
         else null end) as $prot
      | (.hint | clean(240)) as $hint
      | (.doc | safe_rel(160)) as $doc
      | [
          ("USE_CUSTOM_ALLOW\t" + (if $allow != null then "1" else "0" end)),
          ("INCLUDE_EXEMPT\t" + $exempt),
          ("USE_CUSTOM_PROTECTED\t" + (if $prot != null then "1" else "0" end)),
          ("HINT\t" + $hint),
          ("DOC\t" + $doc)
        ]
        + (if $allow != null then ($allow | map("ALLOW\t" + .)) else [] end)
        + ($deny | map("DENY\t" + .))
        + (if $prot != null then ($prot | map("PROT\t" + .)) else [] end)
      | join("\n")
  ' 2>/dev/null)" || return 1
  out="${out//$'\r'/}"
  [ -n "$out" ] || return 1

  # POSIX ERE の構文エラー（bash =~ の rc=2）を事前検出する
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    kind="${line%%$'\t'*}"
    case "$kind" in
      ALLOW | DENY)
        pat="${line#*$'\t'}"
        # [[ ... =~ ... ]] は構文エラー時のみ rc=2（不一致は rc=1）。set -e 安全のため if で受ける。
        # shellcheck disable=SC2319
        if [[ "probe" =~ $pat ]]; then rc=0; else rc=$?; fi
        [ "$rc" -ne 2 ] || return 1
        ;;
    esac
  done <<EOF
$out
EOF
  printf '%s' "$out"
  return 0
}

# 指定リポジトリ（BN_CTX_DIR / BN_CTX_GIT_DIR / BN_CTX_WORK_TREE）で git コマンドを安全に実行する。
ff_bn_git() { # <git args...>
  local args=()
  if [ -n "${BN_CTX_GIT_DIR:-}" ]; then
    args+=("--git-dir=${BN_CTX_GIT_DIR}")
    if [ -n "${BN_CTX_WORK_TREE:-}" ]; then
      args+=("--work-tree=${BN_CTX_WORK_TREE}")
    fi
  elif [ -n "${BN_CTX_DIR:-}" ] && [ -d "${BN_CTX_DIR}" ]; then
    args+=("-C" "${BN_CTX_DIR}")
  else
    return 1
  fi
  GIT_TERMINAL_PROMPT=0 git "${args[@]}" "$@" </dev/null 2>/dev/null
}

# 仮想ブランチ表の正規化キー（物理 git-dir、取れなければ作業ツリー/ディレクトリ）
ff_bn_repo_key() {
  local gdir=""
  if command -v git >/dev/null 2>&1; then
    if gdir="$(ff_bn_git rev-parse --absolute-git-dir)" && [ -n "$gdir" ]; then
      gdir="${gdir//$'\r'/}"
      ff_bn_norm_dir "$gdir"
      return 0
    fi
  fi
  if [ -n "${BN_CTX_WORK_TREE:-}" ]; then
    ff_bn_norm_dir "$BN_CTX_WORK_TREE"
  elif [ -n "${BN_CTX_GIT_DIR:-}" ]; then
    ff_bn_norm_dir "$BN_CTX_GIT_DIR"
  else
    ff_bn_norm_dir "${BN_CTX_DIR:-}"
  fi
}

# 対象リポジトリのルートと既定ブランチ、宣言ファイルポリシーを読み込む。
# 前提: BN_CTX_DIR / BN_CTX_GIT_DIR / BN_CTX_WORK_TREE / BN_CTX_UNRESOLVED を設定済み。
ff_bn_load_policy() {
  local top="" def_br="" raw="" parsed="" src="default"
  local obj_type="" obj_size="" file_path="" gh_dir="" fsize="" line kind val

  BN_POL_STATE="ok"
  BN_POL_SOURCE="default"
  BN_POL_DEFAULT_BRANCH=""
  BN_POL_USE_CUSTOM_ALLOW=0
  BN_POL_INCLUDE_EXEMPT=1
  BN_POL_USE_CUSTOM_PROTECTED=0
  BN_POL_HINT=""
  BN_POL_DOC=""
  BN_POL_ALLOW_PATS=()
  BN_POL_DENY_PATS=()
  BN_POL_PROT_BRANCHES=()

  if [ "${BN_CTX_UNRESOLVED:-0}" -eq 1 ]; then
    BN_POL_STATE="invalid"
    ff_bn_add_note "対象リポジトリ（cwd / -C / --git-dir / --work-tree）を静的に確定できないため、ブランチ命名規約の検査を省略しました。"
    return 0
  fi

  if command -v git >/dev/null 2>&1; then
    if [ -n "${BN_CTX_WORK_TREE:-}" ] && [ -d "${BN_CTX_WORK_TREE}" ]; then
      top="$(ff_bn_norm_dir "$BN_CTX_WORK_TREE")"
    elif top="$(ff_bn_git rev-parse --show-toplevel)"; then
      top="${top//$'\r'/}"
      [ -n "$top" ] && top="$(ff_bn_norm_dir "$top")"
    else
      top=""
    fi

    def_br="$(ff_bn_git symbolic-ref --quiet refs/remotes/origin/HEAD || true)"
    def_br="${def_br//$'\r'/}"
    case "$def_br" in
      refs/remotes/origin/*) def_br="${def_br#refs/remotes/origin/}" ;;
      refs/remotes/*/*) def_br="${def_br#refs/remotes/*/}" ;;
      *) def_br="" ;;
    esac
    BN_POL_DEFAULT_BRANCH="$def_br"

    # 段 1: refs/remotes/origin/HEAD:.github/ff-branch-name.json（完全修飾 ref・blob 型・4096 B 以下事前確認）
    if GIT_NO_LAZY_FETCH=1 ff_bn_git --no-replace-objects cat-file -e "refs/remotes/origin/HEAD:.github/ff-branch-name.json"; then
      src="origin-head"
      obj_type="$(GIT_NO_LAZY_FETCH=1 ff_bn_git --no-replace-objects cat-file -t "refs/remotes/origin/HEAD:.github/ff-branch-name.json" || true)"
      obj_size="$(GIT_NO_LAZY_FETCH=1 ff_bn_git --no-replace-objects cat-file -s "refs/remotes/origin/HEAD:.github/ff-branch-name.json" || true)"
      obj_type="${obj_type//$'\r'/}"
      obj_size="${obj_size//$'\r'/}"
      if [ "$obj_type" != "blob" ]; then
        BN_POL_STATE="invalid"
        BN_POL_SOURCE="origin-head"
        ff_bn_add_note "refs/remotes/origin/HEAD:.github/ff-branch-name.json が通常ファイル（blob）でないため、このリポジトリのブランチ命名検査を省略しました。"
        return 0
      fi
      case "$obj_size" in '' | *[!0123456789]*) obj_size=999999 ;; esac
      if [ "$obj_size" -gt 4096 ]; then
        BN_POL_STATE="invalid"
        BN_POL_SOURCE="origin-head"
        ff_bn_add_note "refs/remotes/origin/HEAD:.github/ff-branch-name.json が 4096 バイト上限を超えるため、このリポジトリのブランチ命名検査を省略しました。"
        return 0
      fi
      raw="$(GIT_NO_LAZY_FETCH=1 ff_bn_git --no-replace-objects cat-file blob "refs/remotes/origin/HEAD:.github/ff-branch-name.json" || true)"
      if ! parsed="$(ff_bn_validate_policy_json "$raw")"; then
        BN_POL_STATE="invalid"
        BN_POL_SOURCE="origin-head"
        ff_bn_add_note "refs/remotes/origin/HEAD:.github/ff-branch-name.json の形式または正規表現が不正なため、このリポジトリのブランチ命名検査を省略しました。"
        return 0
      fi
    elif [ -n "$top" ] && [ -d "$top" ]; then
      # 段 2: 作業ツリーの .github/ff-branch-name.json（.github とファイル本体ともに非 symlink・通常ファイル・4096 B 以下）
      gh_dir="${top}/.github"
      file_path="${gh_dir}/ff-branch-name.json"
      if [ -L "$gh_dir" ] || [ -L "$file_path" ]; then
        BN_POL_STATE="invalid"
        BN_POL_SOURCE="worktree"
        ff_bn_add_note ".github または .github/ff-branch-name.json が symlink のため、このリポジトリのブランチ命名検査を省略しました。"
        return 0
      elif [ -e "$file_path" ]; then
        src="worktree"
        if [ ! -f "$file_path" ] || [ ! -r "$file_path" ]; then
          BN_POL_STATE="invalid"
          BN_POL_SOURCE="worktree"
          ff_bn_add_note ".github/ff-branch-name.json を読み取れないため、このリポジトリのブランチ命名検査を省略しました。"
          return 0
        fi
        fsize="$(LC_ALL=C wc -c < "$file_path" 2>/dev/null | tr -d '[:space:]')" || fsize=999999
        case "$fsize" in '' | *[!0123456789]*) fsize=999999 ;; esac
        if [ "$fsize" -gt 4096 ]; then
          BN_POL_STATE="invalid"
          BN_POL_SOURCE="worktree"
          ff_bn_add_note ".github/ff-branch-name.json が 4096 バイト上限を超えるため、このリポジトリのブランチ命名検査を省略しました。"
          return 0
        fi
        raw="$(cat "$file_path" 2>/dev/null)" || raw=""
        if ! parsed="$(ff_bn_validate_policy_json "$raw")"; then
          BN_POL_STATE="invalid"
          BN_POL_SOURCE="worktree"
          ff_bn_add_note ".github/ff-branch-name.json の形式または正規表現が不正なため、このリポジトリのブランチ命名検査を省略しました。"
          return 0
        fi
      fi
    fi
  fi

  BN_POL_SOURCE="$src"
  if [ -n "$parsed" ]; then
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      kind="${line%%$'\t'*}"
      val="${line#*$'\t'}"
      case "$kind" in
        USE_CUSTOM_ALLOW) BN_POL_USE_CUSTOM_ALLOW="$val" ;;
        INCLUDE_EXEMPT) BN_POL_INCLUDE_EXEMPT="$val" ;;
        USE_CUSTOM_PROTECTED) BN_POL_USE_CUSTOM_PROTECTED="$val" ;;
        HINT) BN_POL_HINT="$val" ;;
        DOC) BN_POL_DOC="$val" ;;
        ALLOW) BN_POL_ALLOW_PATS[${#BN_POL_ALLOW_PATS[@]}]="$val" ;;
        DENY) BN_POL_DENY_PATS[${#BN_POL_DENY_PATS[@]}]="$val" ;;
        PROT) BN_POL_PROT_BRANCHES[${#BN_POL_PROT_BRANCHES[@]}]="$val" ;;
      esac
    done <<EOF
$parsed
EOF
  fi
  return 0
}

# 現在ロード済みのポリシー（BN_POL_*）でブランチ名が許可されるか判定する。
# 許可: rc 0 / 違反: rc 1
ff_bn_branch_allowed() { # <branch>
  local br="${1-}" i n pat re

  [ -n "$br" ] || return 0

  # 1. deny_patterns が最優先（明示禁止）
  n="${#BN_POL_DENY_PATS[@]}"
  i=0
  while [ "$i" -lt "$n" ]; do
    pat="${BN_POL_DENY_PATS[$i]}"
    if [[ "$br" =~ $pat ]]; then
      return 1
    fi
    i=$((i + 1))
  done

  # 2. 保護ブランチ（完全一致）
  if [ "$BN_POL_USE_CUSTOM_PROTECTED" -eq 1 ]; then
    n="${#BN_POL_PROT_BRANCHES[@]}"
    i=0
    while [ "$i" -lt "$n" ]; do
      [ "$br" = "${BN_POL_PROT_BRANCHES[$i]}" ] && return 0
      i=$((i + 1))
    done
  else
    case "$br" in
      main | master | develop) return 0 ;;
    esac
    if [ -n "${BN_POL_DEFAULT_BRANCH:-}" ] && [ "$br" = "$BN_POL_DEFAULT_BRANCH" ]; then
      return 0
    fi
  fi

  # 3. 既定の免除対象（知見ブランチ・ホスト自動生成ブランチ）
  if [ "$BN_POL_INCLUDE_EXEMPT" -eq 1 ]; then
    re='^chore/(ace|retro)-from-[A-Za-z0-9._-]+$'
    [[ "$br" =~ $re ]] && return 0
    re='^chore/ace-(refine|domain)-[A-Za-z0-9._-]+$'
    [[ "$br" =~ $re ]] && return 0
    re='^knowledge/(staging|flush-[A-Za-z0-9._-]+)$'
    [[ "$br" =~ $re ]] && return 0
    re='^(codex|claude|grok)/[A-Za-z0-9._/#-]+$'
    [[ "$br" =~ $re ]] && return 0
  fi

  # 4. 許可パターン（カスタム指定時はカスタムのみ、未指定時は既定作業ブランチ規約）
  if [ "$BN_POL_USE_CUSTOM_ALLOW" -eq 1 ]; then
    n="${#BN_POL_ALLOW_PATS[@]}"
    i=0
    while [ "$i" -lt "$n" ]; do
      pat="${BN_POL_ALLOW_PATS[$i]}"
      if [[ "$br" =~ $pat ]]; then
        return 0
      fi
      i=$((i + 1))
    done
    return 1
  fi

  # 既定の標準ブランチ規約（docs-template/05-operations/deployment/git-workflow.md・AGENTS.md・branch-issue.sh）
  re='^(feature|fix|hotfix|chore|docs|test)/#[0-9]+([-_/][A-Za-z0-9._/-]+)?$'
  [[ "$br" =~ $re ]] && return 0
  re='^release/[A-Za-z0-9][A-Za-z0-9._-]*$'
  [[ "$br" =~ $re ]] && return 0

  return 1
}

# 読み込み済みのポリシー（BN_POL_*）で通る `#` 付きの名前だけを _bn_allowed_hint へ置く（無ければ空）。
# ff_branch_hash_hint の候補をこの判定に通すのは、停止文の修正候補と Issue 番号の案内
# （ff_branch_name_hints）の両方がここを使うため。案内だけが候補を直に勧めると、ガードの止める
# 名前（release/#… など）を勧めて食い違う（Issue `#3215`）。常に rc 0。
ff_bn_allowed_hash_hint() { # <branch>
  _bn_allowed_hint=""
  declare -F ff_branch_hash_hint >/dev/null 2>&1 || return 0
  ff_branch_hash_hint "${1-}"
  if [ -n "${_branch_hash_hint:-}" ] && ff_bn_branch_allowed "$_branch_hash_hint"; then
    _bn_allowed_hint="$_branch_hash_hint"
  fi
  return 0
}

# 違反ブランチ名から、現行ポリシーを通過する修正候補を 1 つ組み立てる（無ければ空）
ff_bn_suggest_branch() { # <branch>
  local br="${1-}" cand=""
  case "$br" in
    feat/*) cand="feature/${br#feat/}" ;;
    bugfix/*) cand="fix/${br#bugfix/}" ;;
  esac
  if [ -n "$cand" ]; then
    if ff_bn_branch_allowed "$cand"; then
      printf '%s' "$cand"
      return 0
    fi
    ff_bn_allowed_hash_hint "$cand"
    if [ -n "$_bn_allowed_hint" ]; then
      printf '%s' "$_bn_allowed_hint"
      return 0
    fi
  fi
  ff_bn_allowed_hash_hint "$br"
  if [ -n "$_bn_allowed_hint" ]; then
    printf '%s' "$_bn_allowed_hint"
  fi
  return 0
}

# 停止文へ表示する許可形式ヒントを組み立てる。
# カスタム allow_patterns 指定時に hint が省略されていれば、既定例を出さず allow_patterns を表示する。
ff_bn_effective_hint() {
  if [ -n "${BN_POL_HINT:-}" ]; then
    printf '%s' "$BN_POL_HINT"
    return 0
  fi
  if [ "${BN_POL_USE_CUSTOM_ALLOW:-0}" -eq 1 ]; then
    local i=0 n="${#BN_POL_ALLOW_PATS[@]}" joined=""
    while [ "$i" -lt "$n" ]; do
      if [ -n "$joined" ]; then
        joined="${joined} / ${BN_POL_ALLOW_PATS[$i]}"
      else
        joined="${BN_POL_ALLOW_PATS[$i]}"
      fi
      i=$((i + 1))
    done
    printf '.github/ff-branch-name.json の allow_patterns: %s' "$joined"
    return 0
  fi
  return 0
}

ff_bn_record_violation() { # <action> <branch>
  local action="$1" br="$2" key sug eff_hint s_br s_hint s_doc s_sug
  key="${action}|${br}|${BN_POL_SOURCE}"
  case "${BN_VIOLATION_KEYS:-}" in
    *"|${key}|"*) return 0 ;;
  esac
  BN_VIOLATION_KEYS="${BN_VIOLATION_KEYS:-}|${key}|"
  sug="$(ff_bn_suggest_branch "$br")"
  eff_hint="$(ff_bn_effective_hint)"
  s_br="$(ff_bn_sanitize "$br")"
  s_hint="$(ff_bn_sanitize "$eff_hint")"
  s_doc="$(ff_bn_sanitize "${BN_POL_DOC:-}")"
  s_sug="$(ff_bn_sanitize "$sug")"
  BN_VIOLATIONS="${BN_VIOLATIONS:-}${BN_VIOLATIONS:+$'\n'}violation"$'\t'"${action}"$'\t'"${s_br}"$'\t'"${BN_POL_SOURCE}"$'\t'"${s_hint}"$'\t'"${s_doc}"$'\t'"${s_sug}"
}

# 仮想現在ブランチ・仮想ローカルブランチ一覧の追跡（同一呼び出し内の先行 switch / checkout / branch 操作を反映）
ff_bn_vbranch_set() { # <branch>
  local br="$1" rkey="" line kept=""
  [ -n "$br" ] || return 0
  rkey="$(ff_bn_repo_key)"
  [ -n "$rkey" ] || return 0
  if [ -n "${BN_VBRANCH_MAP:-}" ]; then
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      case "$line" in
        "${rkey}"$'\t'*) continue ;;
      esac
      kept="${kept}${kept:+$'\n'}${line}"
    done <<EOF
$BN_VBRANCH_MAP
EOF
  fi
  BN_VBRANCH_MAP="${kept}${kept:+$'\n'}${rkey}"$'\t'"${br}"
  BN_OR_POOL="${BN_OR_POOL:-}${BN_OR_POOL:+$'\n'}${rkey}"$'\t'"${br}"
}

ff_bn_vbranch_get() {
  local rkey="" line
  [ -n "${BN_VBRANCH_MAP:-}" ] || return 1
  rkey="$(ff_bn_repo_key)"
  [ -n "$rkey" ] || return 1
  while IFS= read -r line; do
    case "$line" in
      "${rkey}"$'\t'*)
        printf '%s' "${line#*$'\t'}"
        return 0 ;;
    esac
  done <<EOF
$BN_VBRANCH_MAP
EOF
  return 1
}

ff_bn_vlist_add() { # <branch>
  local br="$1" rkey=""
  [ -n "$br" ] || return 0
  rkey="$(ff_bn_repo_key)"
  [ -n "$rkey" ] || return 0
  BN_VLIST_OPS="${BN_VLIST_OPS:-}${BN_VLIST_OPS:+$'\n'}${rkey}"$'\t'"ADD"$'\t'"${br}"
}

ff_bn_vlist_del() { # <branch>
  local br="$1" rkey=""
  [ -n "$br" ] || return 0
  rkey="$(ff_bn_repo_key)"
  [ -n "$rkey" ] || return 0
  BN_VLIST_OPS="${BN_VLIST_OPS:-}${BN_VLIST_OPS:+$'\n'}${rkey}"$'\t'"DEL"$'\t'"${br}"
}

ff_bn_disk_current_branch() {
  local br=""
  command -v git >/dev/null 2>&1 || return 1
  br="$(ff_bn_git symbolic-ref --quiet HEAD)" || return 1
  br="${br//$'\r'/}"
  case "$br" in
    refs/heads/*) br="${br#refs/heads/}" ;;
    *) return 1 ;;
  esac
  [ -n "$br" ] || return 1
  printf '%s' "$br"
  return 0
}

ff_bn_current_branch() {
  local vb=""
  if vb="$(ff_bn_vbranch_get 2>/dev/null)" && [ -n "$vb" ]; then
    printf '%s' "$vb"
    return 0
  fi
  ff_bn_disk_current_branch
}

# 現在の制御フロー位置で到達し得る現在ブランチ候補を 1 行 1 件で返す（重複除去）。
# 通常経路・&& 連鎖中は単一ブランチ、|| 分岐中のみ先行 && 連鎖で到達し得るブランチ集合を返す。
ff_bn_current_branch_candidates() {
  local rkey="" cur="" line val seen=$'\n'
  if [ "${BN_IN_OR:-0}" -ne 1 ]; then
    if cur="$(ff_bn_current_branch 2>/dev/null)" && [ -n "$cur" ]; then
      printf '%s\n' "$cur"
    fi
    return 0
  fi
  rkey="$(ff_bn_repo_key)"
  if cur="$(ff_bn_current_branch 2>/dev/null)" && [ -n "$cur" ]; then
    seen="${seen}${cur}"$'\n'
    printf '%s\n' "$cur"
  fi
  if [ -n "$rkey" ] && [ -n "${BN_OR_POOL:-}" ]; then
    while IFS= read -r line; do
      case "$line" in
        "${rkey}"$'\t'*)
          val="${line#*$'\t'}"
          case "$seen" in
            *$'\n'"${val}"$'\n'*) ;;
            *)
              seen="${seen}${val}"$'\n'
              printf '%s\n' "$val" ;;
          esac ;;
      esac
    done <<EOF
$BN_OR_POOL
EOF
  fi
}

# 仮想変更（作成・改名・削除）を反映したローカルブランチ一覧を 1 行 1 件で返す
ff_bn_list_local_branches() {
  local rkey="" raw_refs="" line br rest op_kind op_br list=$'\n' kept=""
  rkey="$(ff_bn_repo_key)"
  if command -v git >/dev/null 2>&1; then
    raw_refs="$(ff_bn_git for-each-ref --format='%(refname)' refs/heads || true)"
    while IFS= read -r line; do
      line="${line//$'\r'/}"
      case "$line" in
        refs/heads/*)
          br="${line#refs/heads/}"
          [ -n "$br" ] || continue
          case "$list" in
            *$'\n'"${br}"$'\n'*) ;;
            *) list="${list}${br}"$'\n' ;;
          esac ;;
      esac
    done <<EOF
$raw_refs
EOF
  fi
  if [ -n "$rkey" ] && [ -n "${BN_VLIST_OPS:-}" ]; then
    while IFS= read -r line; do
      case "$line" in
        "${rkey}"$'\t'*)
          rest="${line#*$'\t'}"
          op_kind="${rest%%$'\t'*}"
          op_br="${rest#*$'\t'}"
          [ -n "$op_br" ] || continue
          if [ "$op_kind" = "ADD" ]; then
            case "$list" in
              *$'\n'"${op_br}"$'\n'*) ;;
              *) list="${list}${op_br}"$'\n' ;;
            esac
          elif [ "$op_kind" = "DEL" ]; then
            kept=$'\n'
            while IFS= read -r br; do
              [ -n "$br" ] || continue
              [ "$br" = "$op_br" ] && continue
              kept="${kept}${br}"$'\n'
            done <<EOF2
$list
EOF2
            list="$kept"
          fi ;;
      esac
    done <<EOF
$BN_VLIST_OPS
EOF
  fi
  while IFS= read -r br; do
    [ -n "$br" ] && printf '%s\n' "$br"
  done <<EOF
$list
EOF
}

ff_bn_branch_exists_virt() { # <branch>
  local target="${1-}" br=""
  [ -n "$target" ] || return 1
  while IFS= read -r br; do
    [ "$br" = "$target" ] && return 0
  done <<EOF
$(ff_bn_list_local_branches)
EOF
  return 1
}

ff_bn_is_tag_only() { # <refname>
  local ref="${1-}"
  [ -n "$ref" ] && command -v git >/dev/null 2>&1 || return 1
  if ff_bn_git show-ref --verify --quiet "refs/tags/${ref}" \
    && ! ff_bn_branch_exists_virt "$ref"; then
    return 0
  fi
  return 1
}

ff_bn_is_branch_ref() { # <refname>
  local ref="${1-}"
  [ -n "$ref" ] || return 1
  ff_bn_branch_exists_virt "$ref"
}

# 有効なリポジトリ文脈（BN_CTX_DIR / BN_CTX_GIT_DIR / BN_CTX_WORK_TREE / BN_CTX_UNRESOLVED）を決定する。
# git は -C を先に適用してから相対 --git-dir / --work-tree を解決するため、同じ順で解決する。
ff_bn_set_repo_ctx() { # <repo_c> <git_dir> <work_tree> <unresolved>
  local rc_c="$1" gd="$2" wt="$3" unres="$4" base_dir=""
  BN_CTX_DIR=""
  BN_CTX_GIT_DIR=""
  BN_CTX_WORK_TREE=""
  BN_CTX_UNRESOLVED=0

  if [ "$unres" -ne 0 ]; then
    BN_CTX_UNRESOLVED=1
    return 0
  fi

  case "$rc_c" in
    /*) base_dir="$(ff_bn_norm_dir "$rc_c")" ;;
    *)
      if [ "${SCW_UNKNOWN:-0}" -eq 0 ] && [ -n "${SCW_CWD:-}" ]; then
        if [ -n "$rc_c" ]; then
          base_dir="$(ff_bn_norm_dir "${SCW_CWD%/}/${rc_c}")"
        else
          base_dir="$(ff_bn_norm_dir "$SCW_CWD")"
        fi
      fi ;;
  esac

  # --git-dir / --work-tree（および GIT_DIR / GIT_WORK_TREE）が明示されている場合
  if [ -n "$gd" ] || [ -n "$wt" ]; then
    if [ -n "$gd" ]; then
      case "$gd" in
        /*) BN_CTX_GIT_DIR="$(ff_bn_norm_dir "$gd")" ;;
        *)
          if [ -n "$base_dir" ]; then
            BN_CTX_GIT_DIR="$(ff_bn_norm_dir "${base_dir%/}/${gd}")"
          else
            BN_CTX_UNRESOLVED=1; return 0
          fi ;;
      esac
    fi
    if [ -n "$wt" ]; then
      case "$wt" in
        /*) BN_CTX_WORK_TREE="$(ff_bn_norm_dir "$wt")" ;;
        *)
          if [ -n "$base_dir" ]; then
            BN_CTX_WORK_TREE="$(ff_bn_norm_dir "${base_dir%/}/${wt}")"
          else
            BN_CTX_UNRESOLVED=1; return 0
          fi ;;
      esac
      BN_CTX_DIR="$BN_CTX_WORK_TREE"
    elif [ -n "$base_dir" ]; then
      BN_CTX_DIR="$base_dir"
    fi
    if [ -z "$BN_CTX_DIR" ] && [ -z "$BN_CTX_GIT_DIR" ]; then
      BN_CTX_UNRESOLVED=1
    fi
    return 0
  fi

  if [ -z "$base_dir" ]; then
    BN_CTX_UNRESOLVED=1
    return 0
  fi
  BN_CTX_DIR="$base_dir"
}

# ブランチ 1 件を現行ポリシーで検査し、違反なら記録する
ff_bn_check_branch() { # <action> <branch> <acked>
  local action="$1" br="$2" acked="$3"
  [ -n "$br" ] || return 0
  if [ "${BN_COLLECT_HINTS:-0}" -eq 1 ]; then
    case "$action" in
      create | rename) ff_bn_collect_hint "$br" ;;
    esac
    return 0
  fi
  [ "$acked" -eq 0 ] || return 0
  ff_bn_load_policy
  [ "$BN_POL_STATE" = "ok" ] || return 0
  if ! ff_bn_branch_allowed "$br"; then
    ff_bn_record_violation "$action" "$br"
  fi
}

# 案内の収集（ff_branch_name_hints）: いまの作業先のポリシーで通る `#` 付きの名前を BN_HINTS へ足す
ff_bn_collect_hint() { # <branch>
  local br="${1-}" pair
  ff_bn_load_policy
  [ "$BN_POL_STATE" = "ok" ] || return 0
  ff_bn_allowed_hash_hint "$br"
  [ -n "$_bn_allowed_hint" ] || return 0
  pair="$(ff_bn_sanitize "$br")"$'\t'"$(ff_bn_sanitize "$_bn_allowed_hint")"
  case $'\n'"${BN_HINTS:-}" in
    *$'\n'"${pair}"$'\n'*) return 0 ;;
  esac
  BN_HINTS="${BN_HINTS:-}${pair}"$'\n'
}

# git switch の引数（BN_ARG）を解析する
ff_bn_handle_switch() { # <acked> <can_mutate>
  local acked="$1" can_mutate="$2"
  local idx=0 raw t create_raw="" is_force=0 first_pos_raw="" after_dd=0 is_detach=0 short_rest ch
  while [ "$idx" -lt "$BN_ARGC" ]; do
    raw="${BN_ARG[$idx]}"
    t="$(ff_cwd_unquote "$raw")"
    if [ "$after_dd" -eq 1 ]; then
      [ -n "$first_pos_raw" ] || first_pos_raw="$raw"
      idx=$((idx + 1)); continue
    fi
    case "$t" in
      --) after_dd=1; idx=$((idx + 1)); continue ;;
      -h | --help | --help=true | --help=1) return 0 ;;
      -d | --detach) is_detach=1; idx=$((idx + 1)); continue ;;
      -c | --create)
        is_force=0
        idx=$((idx + 1))
        if [ "$idx" -lt "$BN_ARGC" ]; then
          create_raw="${BN_ARG[$idx]}"
        fi
        idx=$((idx + 1)); continue ;;
      -C | --force-create | --orphan)
        is_force=1
        idx=$((idx + 1))
        if [ "$idx" -lt "$BN_ARGC" ]; then
          create_raw="${BN_ARG[$idx]}"
        fi
        idx=$((idx + 1)); continue ;;
      --create=*)
        is_force=0
        create_raw="$(ff_bn_eq_raw_val "$raw" "${t%%=*}=")"
        idx=$((idx + 1)); continue ;;
      --force-create=* | --orphan=*)
        is_force=1
        create_raw="$(ff_bn_eq_raw_val "$raw" "${t%%=*}=")"
        idx=$((idx + 1)); continue ;;
      --conflict)
        idx=$((idx + 2)); continue ;;
      --*=* | --*)
        idx=$((idx + 1)); continue ;;
      -[!-]*)
        short_rest="${t#-}"
        while [ -n "$short_rest" ]; do
          ch="${short_rest%"${short_rest#?}"}"
          short_rest="${short_rest#?}"
          case "$ch" in
            h) return 0 ;;
            d) is_detach=1 ;;
            c | C)
              if [ "$ch" = "C" ]; then is_force=1; else is_force=0; fi
              if [ -n "$short_rest" ]; then
                create_raw="$short_rest"
              else
                idx=$((idx + 1))
                [ "$idx" -lt "$BN_ARGC" ] && create_raw="${BN_ARG[$idx]}"
              fi
              break ;;
          esac
        done
        idx=$((idx + 1)); continue ;;
      *)
        [ -n "$first_pos_raw" ] || first_pos_raw="$raw"
        idx=$((idx + 1)); continue ;;
    esac
  done

  local br=""
  if [ -n "$create_raw" ]; then
    if br="$(ff_bn_expand_static "$create_raw")"; then
      ff_bn_check_branch "create" "$br" "$acked"
      if [ "$can_mutate" -eq 1 ]; then
        # 非強制 -c で既存ブランチを指定した場合は git switch が失敗するため仮想状態を更新しない
        if [ "$is_force" -eq 1 ] || ! ff_bn_branch_exists_virt "$br"; then
          ff_bn_vbranch_set "$br"
          ff_bn_vlist_add "$br"
        fi
      fi
    fi
  elif [ "$can_mutate" -eq 1 ] && [ "$is_detach" -eq 0 ] && [ -n "$first_pos_raw" ]; then
    if br="$(ff_bn_expand_static "$first_pos_raw")"; then
      case "$br" in
        - | HEAD | @ | *@* | *^* | *~*) ;;
        *) ff_bn_vbranch_set "$br" ;;
      esac
    fi
  fi
}

# git checkout の引数（BN_ARG）を解析する
ff_bn_handle_checkout() { # <acked> <can_mutate>
  local acked="$1" can_mutate="$2"
  local idx=0 raw t create_raw="" is_force=0 first_pos_raw="" pos_n=0 after_dd=0 has_dd=0 non_switch=0 short_rest ch
  while [ "$idx" -lt "$BN_ARGC" ]; do
    raw="${BN_ARG[$idx]}"
    t="$(ff_cwd_unquote "$raw")"
    if [ "$after_dd" -eq 1 ]; then
      idx=$((idx + 1)); continue
    fi
    case "$t" in
      --) after_dd=1; has_dd=1; idx=$((idx + 1)); continue ;;
      -h | --help | --help=true | --help=1) return 0 ;;
      -d | --detach | -p | --patch | -2 | --ours | -3 | --theirs)
        non_switch=1; idx=$((idx + 1)); continue ;;
      -b)
        is_force=0
        idx=$((idx + 1))
        if [ "$idx" -lt "$BN_ARGC" ]; then
          create_raw="${BN_ARG[$idx]}"
        fi
        idx=$((idx + 1)); continue ;;
      -B | --orphan)
        is_force=1
        idx=$((idx + 1))
        if [ "$idx" -lt "$BN_ARGC" ]; then
          create_raw="${BN_ARG[$idx]}"
        fi
        idx=$((idx + 1)); continue ;;
      --orphan=*)
        is_force=1
        create_raw="$(ff_bn_eq_raw_val "$raw" "--orphan=")"
        idx=$((idx + 1)); continue ;;
      --conflict | --pathspec-from-file)
        idx=$((idx + 2)); continue ;;
      --*=* | --*)
        idx=$((idx + 1)); continue ;;
      -[!-]*)
        short_rest="${t#-}"
        while [ -n "$short_rest" ]; do
          ch="${short_rest%"${short_rest#?}"}"
          short_rest="${short_rest#?}"
          case "$ch" in
            h) return 0 ;;
            d | p | 2 | 3) non_switch=1 ;;
            b | B)
              if [ "$ch" = "B" ]; then is_force=1; else is_force=0; fi
              if [ -n "$short_rest" ]; then
                create_raw="$short_rest"
              else
                idx=$((idx + 1))
                [ "$idx" -lt "$BN_ARGC" ] && create_raw="${BN_ARG[$idx]}"
              fi
              break ;;
          esac
        done
        idx=$((idx + 1)); continue ;;
      *)
        [ -n "$first_pos_raw" ] || first_pos_raw="$raw"
        pos_n=$((pos_n + 1))
        idx=$((idx + 1)); continue ;;
    esac
  done

  local br="" check_path=""
  if [ -n "$create_raw" ]; then
    if br="$(ff_bn_expand_static "$create_raw")"; then
      ff_bn_check_branch "create" "$br" "$acked"
      if [ "$can_mutate" -eq 1 ]; then
        if [ "$is_force" -eq 1 ] || ! ff_bn_branch_exists_virt "$br"; then
          ff_bn_vbranch_set "$br"
          ff_bn_vlist_add "$br"
        fi
      fi
    fi
  elif [ "$can_mutate" -eq 1 ] && [ "$has_dd" -eq 0 ] && [ "$non_switch" -eq 0 ] && [ "$pos_n" -eq 1 ] && [ -n "$first_pos_raw" ]; then
    if br="$(ff_bn_expand_static "$first_pos_raw")"; then
      case "$br" in
        - | HEAD | @ | *@* | *^* | *~* | ./* | ../* | /*) ;;
        *)
          # refs/heads/$br が存在すればブランチ切替。存在せず作業ツリーに同名ファイルがあればファイル復元なので追跡しない。
          if ff_bn_is_branch_ref "$br"; then
            ff_bn_vbranch_set "$br"
          else
            check_path="${BN_CTX_DIR:+${BN_CTX_DIR%/}/}${br}"
            if [ -z "${BN_CTX_DIR:-}" ] || [ ! -e "$check_path" ]; then
              ff_bn_vbranch_set "$br"
            fi
          fi ;;
      esac
    fi
  fi
}

# git worktree の引数（BN_ARG）を解析する
ff_bn_handle_worktree() { # <acked>
  local acked="$1"
  local idx=0 raw t sub="" create_raw="" after_dd=0 short_rest ch
  while [ "$idx" -lt "$BN_ARGC" ]; do
    raw="${BN_ARG[$idx]}"
    t="$(ff_cwd_unquote "$raw")"
    case "$t" in
      -h | --help | --help=true | --help=1) return 0 ;;
      -*) idx=$((idx + 1)); continue ;;
      *) sub="$t"; idx=$((idx + 1)); break ;;
    esac
  done
  [ "$sub" = "add" ] || return 0

  while [ "$idx" -lt "$BN_ARGC" ]; do
    raw="${BN_ARG[$idx]}"
    t="$(ff_cwd_unquote "$raw")"
    if [ "$after_dd" -eq 1 ]; then
      idx=$((idx + 1)); continue
    fi
    case "$t" in
      --) after_dd=1; idx=$((idx + 1)); continue ;;
      -h | --help | --help=true | --help=1) return 0 ;;
      -b | -B)
        idx=$((idx + 1))
        if [ "$idx" -lt "$BN_ARGC" ]; then
          create_raw="${BN_ARG[$idx]}"
        fi
        idx=$((idx + 1)); continue ;;
      --reason)
        idx=$((idx + 2)); continue ;;
      --*=* | --*)
        idx=$((idx + 1)); continue ;;
      -[!-]*)
        short_rest="${t#-}"
        while [ -n "$short_rest" ]; do
          ch="${short_rest%"${short_rest#?}"}"
          short_rest="${short_rest#?}"
          case "$ch" in
            h) return 0 ;;
            b | B)
              if [ -n "$short_rest" ]; then
                create_raw="$short_rest"
              else
                idx=$((idx + 1))
                [ "$idx" -lt "$BN_ARGC" ] && create_raw="${BN_ARG[$idx]}"
              fi
              break ;;
          esac
        done
        idx=$((idx + 1)); continue ;;
      *)
        idx=$((idx + 1)); continue ;;
    esac
  done

  local br=""
  if [ -n "$create_raw" ]; then
    if br="$(ff_bn_expand_static "$create_raw")"; then
      ff_bn_check_branch "create" "$br" "$acked"
      ff_bn_vlist_add "$br"
    fi
  fi
}

# git branch の引数（BN_ARG）を解析する（-m/-M/--move/-c/-C/--copy、および -d/-D の仮想一覧反映）
ff_bn_handle_branch() { # <acked> <can_mutate>
  local acked="$1" can_mutate="$2"
  local idx=0 raw t mode="" is_force=0 is_del=0 after_dd=0 short_rest ch
  local pos_raw=() pos_n=0

  while [ "$idx" -lt "$BN_ARGC" ]; do
    raw="${BN_ARG[$idx]}"
    t="$(ff_cwd_unquote "$raw")"
    if [ "$after_dd" -eq 1 ]; then
      pos_raw[pos_n]="$raw"
      pos_n=$((pos_n + 1))
      idx=$((idx + 1)); continue
    fi
    case "$t" in
      --) after_dd=1; idx=$((idx + 1)); continue ;;
      -h | --help | --help=true | --help=1) return 0 ;;
      -f | --force) is_force=1; idx=$((idx + 1)); continue ;;
      -m | --move) mode="rename"; idx=$((idx + 1)); continue ;;
      -M) mode="rename"; is_force=1; idx=$((idx + 1)); continue ;;
      -c | --copy) mode="create"; idx=$((idx + 1)); continue ;;
      -C) mode="create"; is_force=1; idx=$((idx + 1)); continue ;;
      -d | -D | --delete) is_del=1; idx=$((idx + 1)); continue ;;
      -u | --set-upstream-to | --format | --sort | --contains | --no-contains | --merged | --no-merged | --points-at)
        idx=$((idx + 2)); continue ;;
      --*=* | --*)
        idx=$((idx + 1)); continue ;;
      -[!-]*)
        short_rest="${t#-}"
        while [ -n "$short_rest" ]; do
          ch="${short_rest%"${short_rest#?}"}"
          short_rest="${short_rest#?}"
          case "$ch" in
            h) return 0 ;;
            f) is_force=1 ;;
            m) mode="rename" ;;
            M) mode="rename"; is_force=1 ;;
            c) mode="create" ;;
            C) mode="create"; is_force=1 ;;
            d | D) is_del=1 ;;
            u)
              if [ -z "$short_rest" ]; then idx=$((idx + 1)); fi
              break ;;
          esac
        done
        idx=$((idx + 1)); continue ;;
      *)
        pos_raw[pos_n]="$raw"
        pos_n=$((pos_n + 1))
        idx=$((idx + 1)); continue ;;
    esac
  done

  if [ "$is_del" -eq 1 ]; then
    if [ "$can_mutate" -eq 1 ]; then
      local di=0 del_br=""
      while [ "$di" -lt "$pos_n" ]; do
        if del_br="$(ff_bn_expand_static "${pos_raw[$di]}" 2>/dev/null)" && [ -n "$del_br" ]; then
          ff_bn_vlist_del "$del_br"
        fi
        di=$((di + 1))
      done
    fi
    return 0
  fi
  [ -n "$mode" ] || return 0
  [ "$pos_n" -ge 1 ] || return 0

  local target_raw="" old_raw="" target_br="" old_br="" cur_br=""
  if [ "$pos_n" -eq 1 ]; then
    target_raw="${pos_raw[0]}"
  else
    old_raw="${pos_raw[0]}"
    target_raw="${pos_raw[1]}"
  fi
  if target_br="$(ff_bn_expand_static "$target_raw")"; then
    ff_bn_check_branch "$mode" "$target_br" "$acked"
    if [ "$can_mutate" -eq 1 ]; then
      cur_br="$(ff_bn_current_branch 2>/dev/null || true)"
      if [ "$pos_n" -eq 1 ]; then
        old_br="$cur_br"
      else
        old_br="$(ff_bn_expand_static "$old_raw" 2>/dev/null || true)"
      fi
      if [ "$is_force" -eq 1 ] || [ "$target_br" = "$old_br" ] || ! ff_bn_branch_exists_virt "$target_br"; then
        if [ "$mode" = "rename" ]; then
          [ -n "$old_br" ] && ff_bn_vlist_del "$old_br"
          ff_bn_vlist_add "$target_br"
          if [ -n "$old_br" ] && [ -n "$cur_br" ] && [ "$cur_br" = "$old_br" ]; then
            ff_bn_vbranch_set "$target_br"
          fi
        else
          ff_bn_vlist_add "$target_br"
        fi
      fi
    fi
  fi
}

# 仮想ローカルブランチ一覧すべてを push 対象として検査する
ff_bn_check_all_local_branches() { # <acked>
  local acked="$1" br_line=""
  while IFS= read -r br_line; do
    [ -n "$br_line" ] && ff_bn_check_branch "push" "$br_line" "$acked"
  done <<EOF
$(ff_bn_list_local_branches)
EOF
}

# 到達可能な現在ブランチ候補すべてを push 対象として検査する
ff_bn_check_current_branch_push() { # <acked>
  local acked="$1" cand_br=""
  while IFS= read -r cand_br; do
    [ -n "$cand_br" ] && ff_bn_check_branch "push" "$cand_br" "$acked"
  done <<EOF
$(ff_bn_current_branch_candidates)
EOF
}

# glob refspec（* を含む src:dst または単一 spec）を仮想ローカルブランチ集合へ展開して検査する
ff_bn_check_push_glob() { # <src_pat> <dst_pat> <acked>
  local sp="$1" dp="$2" acked="$3" s_pre s_suf d_pre d_suf br mid target
  sp="${sp#refs/heads/}"
  dp="${dp#refs/heads/}"
  s_pre="${sp%%\**}"
  s_suf="${sp#*\*}"
  d_pre="${dp%%\**}"
  d_suf="${dp#*\*}"
  while IFS= read -r br; do
    [ -n "$br" ] || continue
    case "$br" in
      "${s_pre}"*"${s_suf}")
        mid="${br#"$s_pre"}"
        mid="${mid%"$s_suf"}"
        target="${d_pre}${mid}${d_suf}"
        if [ "$target" = "$br" ]; then
          ff_bn_check_branch "push" "$target" "$acked"
        else
          ff_bn_check_branch "push-refspec" "$target" "$acked"
        fi ;;
    esac
  done <<EOF
$(ff_bn_list_local_branches)
EOF
}

# 単一の push refspec を検査する（CLI 引数および remote.<r>.push 共通）
ff_bn_check_push_refspec() { # <spec> <cur_br> <acked>
  local spec="$1" cur_br="$2" acked="$3" src="" dst="" cand=""
  case "$spec" in
    +*) spec="${spec#+}" ;;
  esac
  [ -n "$spec" ] || return 0
  case "$spec" in
    *:*)
      src="${spec%%:*}"
      dst="${spec#*:}"
      # `:` 単独は matching push（同名ブランチ一括更新）。`:dst`（dst 非空）だけが削除 push。
      if [ -z "$src" ]; then
        if [ -z "$dst" ]; then
          ff_bn_check_all_local_branches "$acked"
        fi
        return 0
      fi
      # 宛先名前空間が明示されている場合は宛先を優先判定（refs/tags/v1:refs/heads/bad を逃さない）
      case "$dst" in
        refs/tags/*) return 0 ;;
        refs/heads/*)
          case "$src" in
            *\**)
              case "$dst" in
                *\**) ff_bn_check_push_glob "$src" "$dst" "$acked"; return 0 ;;
              esac ;;
          esac
          cand="${dst#refs/heads/}"
          if [ -n "$cur_br" ] && [ "$cand" = "$cur_br" ]; then
            ff_bn_check_branch "push" "$cand" "$acked"
          else
            ff_bn_check_branch "push-refspec" "$cand" "$acked"
          fi
          return 0 ;;
        refs/*) return 0 ;;
      esac
      # 宛先に refs/ が無い（または空）場合のみ、送信元がタグならタグ push として除外
      case "$src" in
        refs/tags/*) return 0 ;;
      esac
      if ff_bn_is_tag_only "$src"; then
        return 0
      fi
      if [ -z "$dst" ]; then
        cand="$src"
      else
        cand="$dst"
      fi
      case "$src" in
        *\**)
          case "$cand" in
            *\**) ff_bn_check_push_glob "$src" "$cand" "$acked"; return 0 ;;
          esac ;;
      esac
      case "$cand" in
        HEAD | @) ff_bn_check_current_branch_push "$acked" ;;
        refs/heads/*)
          cand="${cand#refs/heads/}"
          if [ -n "$cur_br" ] && [ "$cand" = "$cur_br" ]; then
            ff_bn_check_branch "push" "$cand" "$acked"
          else
            ff_bn_check_branch "push-refspec" "$cand" "$acked"
          fi ;;
        refs/*) ;;
        *)
          if [ -n "$cur_br" ] && [ "$cand" = "$cur_br" ]; then
            ff_bn_check_branch "push" "$cand" "$acked"
          else
            ff_bn_check_branch "push-refspec" "$cand" "$acked"
          fi ;;
      esac
      ;;
    *)
      case "$spec" in
        HEAD | @) ff_bn_check_current_branch_push "$acked" ;;
        refs/tags/*) ;;
        refs/heads/*)
          case "$spec" in
            *\**) ff_bn_check_push_glob "$spec" "$spec" "$acked"; return 0 ;;
          esac
          cand="${spec#refs/heads/}"
          if [ -n "$cur_br" ] && [ "$cand" = "$cur_br" ]; then
            ff_bn_check_branch "push" "$cand" "$acked"
          else
            ff_bn_check_branch "push-refspec" "$cand" "$acked"
          fi ;;
        refs/*) ;;
        *)
          if [ "$BN_CTX_UNRESOLVED" -eq 1 ]; then
            ff_bn_load_policy
          elif ! ff_bn_is_tag_only "$spec"; then
            case "$spec" in
              *\**) ff_bn_check_push_glob "$spec" "$spec" "$acked"; return 0 ;;
            esac
            if [ -n "$cur_br" ] && [ "$spec" = "$cur_br" ]; then
              ff_bn_check_branch "push" "$spec" "$acked"
            else
              ff_bn_check_branch "push-refspec" "$spec" "$acked"
            fi
          fi ;;
      esac
      ;;
  esac
}

# git push の引数（BN_ARG）を解析する
ff_bn_handle_push() { # <acked>
  local acked="$1"
  local idx=0 raw t is_del=0 is_dry=0 is_tags=0 is_all=0 after_dd=0 short_rest ch
  local opt_repo="" pos_raw=() pos_n=0

  while [ "$idx" -lt "$BN_ARGC" ]; do
    raw="${BN_ARG[$idx]}"
    t="$(ff_cwd_unquote "$raw")"
    if [ "$after_dd" -eq 1 ]; then
      pos_raw[pos_n]="$raw"
      pos_n=$((pos_n + 1))
      idx=$((idx + 1)); continue
    fi
    case "$t" in
      --) after_dd=1; idx=$((idx + 1)); continue ;;
      -h | --help | --help=true | --help=1) return 0 ;;
      -d | --delete) is_del=1; idx=$((idx + 1)); continue ;;
      --no-delete) is_del=0; idx=$((idx + 1)); continue ;;
      -n | --dry-run) is_dry=1; idx=$((idx + 1)); continue ;;
      --no-dry-run) is_dry=0; idx=$((idx + 1)); continue ;;
      --tags) is_tags=1; idx=$((idx + 1)); continue ;;
      --no-tags) is_tags=0; idx=$((idx + 1)); continue ;;
      --all | --branches | --mirror) is_all=1; idx=$((idx + 1)); continue ;;
      --no-all | --no-branches | --no-mirror) is_all=0; idx=$((idx + 1)); continue ;;
      --repo)
        idx=$((idx + 1))
        if [ "$idx" -lt "$BN_ARGC" ]; then
          opt_repo="$(ff_bn_expand_static "${BN_ARG[$idx]}" 2>/dev/null || true)"
        fi
        idx=$((idx + 1)); continue ;;
      --repo=*)
        opt_repo="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "--repo=")" 2>/dev/null || true)"
        idx=$((idx + 1)); continue ;;
      -o | --push-option | --receive-pack | --exec | --recurse-submodules)
        idx=$((idx + 2)); continue ;;
      --*=* | --*)
        idx=$((idx + 1)); continue ;;
      -[!-]*)
        short_rest="${t#-}"
        while [ -n "$short_rest" ]; do
          ch="${short_rest%"${short_rest#?}"}"
          short_rest="${short_rest#?}"
          case "$ch" in
            h) return 0 ;;
            d) is_del=1 ;;
            n) is_dry=1 ;;
            o)
              if [ -z "$short_rest" ]; then idx=$((idx + 1)); fi
              break ;;
          esac
        done
        idx=$((idx + 1)); continue ;;
      *)
        pos_raw[pos_n]="$raw"
        pos_n=$((pos_n + 1))
        idx=$((idx + 1)); continue ;;
    esac
  done

  [ "$is_del" -eq 0 ] && [ "$is_dry" -eq 0 ] || return 0

  # 位置引数が 1 つだけの場合は常に <repository>、refspec は pos_raw[1] 以降（--repo= 併用時も同じ）
  local start_ref=1
  local cur_br="" spec="" remote_name="" cfg_specs="" cfg_line="" push_def=""

  if [ "$pos_n" -le "$start_ref" ]; then
    # refspec 省略: --tags 単独ならタグのみなので許可
    [ "$is_tags" -eq 0 ] || return 0
    if [ "$BN_CTX_UNRESOLVED" -eq 1 ]; then
      ff_bn_load_policy
      return 0
    fi
    if [ "$is_all" -eq 1 ]; then
      ff_bn_check_all_local_branches "$acked"
      return 0
    fi
    cur_br="$(ff_bn_current_branch 2>/dev/null || true)"
    if [ "$pos_n" -eq 1 ]; then
      remote_name="$(ff_bn_expand_static "${pos_raw[0]}" 2>/dev/null || true)"
    elif [ -n "$opt_repo" ]; then
      remote_name="$opt_repo"
    else
      if [ -n "$cur_br" ]; then
        remote_name="$(ff_bn_git config --get "branch.${cur_br}.pushRemote" || true)"
      fi
      [ -n "$remote_name" ] || remote_name="$(ff_bn_git config --get remote.pushDefault || true)"
      if [ -z "$remote_name" ] && [ -n "$cur_br" ]; then
        remote_name="$(ff_bn_git config --get "branch.${cur_br}.remote" || true)"
      fi
      [ -n "$remote_name" ] || remote_name="origin"
    fi
    remote_name="${remote_name//$'\r'/}"
    if [ -n "$remote_name" ]; then
      cfg_specs="$(ff_bn_git config --get-all "remote.${remote_name}.push" || true)"
    fi
    if [ -n "$cfg_specs" ]; then
      while IFS= read -r cfg_line; do
        cfg_line="${cfg_line//$'\r'/}"
        [ -n "$cfg_line" ] && ff_bn_check_push_refspec "$cfg_line" "$cur_br" "$acked"
      done <<EOF
$cfg_specs
EOF
      return 0
    fi
    push_def="$(ff_bn_git config --get push.default || true)"
    push_def="${push_def//$'\r'/}"
    if [ "$push_def" = "matching" ]; then
      ff_bn_check_all_local_branches "$acked"
      return 0
    fi
    ff_bn_check_current_branch_push "$acked"
    return 0
  fi

  # 明示 refspec あり（--tags が付いていても明示 refspec のブランチは検査する）
  cur_br="$(ff_bn_current_branch 2>/dev/null || true)"
  idx="$start_ref"
  while [ "$idx" -lt "$pos_n" ]; do
    if spec="$(ff_bn_expand_static "${pos_raw[$idx]}")"; then
      # `git push origin tag <name>` は refs/tags/<name> の別名
      if [ "$spec" = "tag" ]; then
        idx=$((idx + 2))
        continue
      fi
      ff_bn_check_push_refspec "$spec" "$cur_br" "$acked"
    fi
    idx=$((idx + 1))
  done
}

# 単一区間を走査する。bash -c / sh -c は深さ 4 まで再帰走査する。
ff_bn_scan_segment() { # <segment> <depth> [<seg_kind>] [<next_kind>] [<inherited_git_dir>] [<inherited_work_tree>] [<inherited_unres>] [<inherited_ack>]
  local seg="$1" depth="${2:-0}" seg_kind="${3:-N}" next_kind="${4:-N}"
  local inh_gd="${5-}" inh_wt="${6-}" inh_unres="${7:-0}" inh_ack="${8:-0}"
  if [ "$depth" -gt 4 ]; then
    ff_bn_add_note "入れ子 shell の深さ上限を超えたため一部のブランチ命名判定を省略しました。"
    return 0
  fi

  local can_mutate=1
  case "$seg_kind" in
    O | P | B) can_mutate=0 ;;
  esac
  case "$next_kind" in
    O | P | B) can_mutate=0 ;;
  esac

  local tokens stream raw tok
  tokens="$(ff_lex_tokens "$seg")" || {
    case "$seg" in
      *git*) ff_bn_add_note "コマンドの字句解析に失敗したため一部のブランチ命名判定を省略しました。" ;;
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
    arr[n]="$raw"
    n=$((n + 1))
  done

  # 先頭の環境代入・ラッパー・キーワードを剥がし、区間先頭 ACK・env/sudo -C/-D・GIT_DIR/GIT_WORK_TREE を処理する
  local acked="$inh_ack" env_gd="$inh_gd" env_wt="$inh_wt" env_unres="$inh_unres" env_chdir="" env_chdir_unres=0
  local negated=0 val_tmp=""
  while [ "$i" -lt "$n" ]; do
    raw="${arr[$i]}"
    if ff_bn_is_redir_op "$raw"; then
      i=$((i + 1 + BN_REDIR_TAKES_ARG))
      continue
    fi
    tok="$(ff_cwd_unquote "$raw")"
    [ -n "$tok" ] || { i=$((i + 1)); continue; }
    if ff_bn_is_ack "$raw"; then
      acked=1
      i=$((i + 1)); continue
    fi
    if ff_bn_is_assignment "$raw"; then
      case "$tok" in
        GIT_DIR=*)
          if val_tmp="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "GIT_DIR=")")"; then
            env_gd="$val_tmp"
          else
            env_unres=1
          fi ;;
        GIT_WORK_TREE=*)
          if val_tmp="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "GIT_WORK_TREE=")")"; then
            env_wt="$val_tmp"
          else
            env_unres=1
          fi ;;
      esac
      i=$((i + 1)); continue
    fi
    case "$tok" in
      '!')
        negated=1
        i=$((i + 1)); continue ;;
      '(' | ')' | '{' | '}' | if | then | elif | else | fi | do | done | while | until | builtin | exec)
        i=$((i + 1)); continue ;;
      command)
        i=$((i + 1))
        while [ "$i" -lt "$n" ]; do
          tok="$(ff_cwd_unquote "${arr[$i]}")"
          case "$tok" in
            --) i=$((i + 1)); break ;;
            -p) i=$((i + 1)); continue ;;
            -v | -V) return 0 ;;
            *) break ;;
          esac
        done
        continue ;;
      time)
        i=$((i + 1))
        if [ "$i" -lt "$n" ] && [ "$(ff_cwd_unquote "${arr[$i]}")" = "-p" ]; then
          i=$((i + 1))
        fi
        continue ;;
      env | */env)
        i=$((i + 1))
        while [ "$i" -lt "$n" ]; do
          raw="${arr[$i]}"
          tok="$(ff_cwd_unquote "$raw")"
          case "$tok" in
            --) i=$((i + 1)); break ;;
            -C | --chdir)
              i=$((i + 1))
              if [ "$i" -lt "$n" ]; then
                if val_tmp="$(ff_bn_expand_static "${arr[$i]}")"; then env_chdir="$val_tmp"; env_chdir_unres=0; else env_chdir_unres=1; fi
              else
                env_chdir_unres=1
              fi
              i=$((i + 1)); continue ;;
            --chdir=*)
              if val_tmp="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "--chdir=")")"; then env_chdir="$val_tmp"; env_chdir_unres=0; else env_chdir_unres=1; fi
              i=$((i + 1)); continue ;;
            -C*)
              if val_tmp="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "-C")")"; then env_chdir="$val_tmp"; env_chdir_unres=0; else env_chdir_unres=1; fi
              i=$((i + 1)); continue ;;
            -u | --unset | -S | --split-string | --default-signal | --ignore-signal | --block-signal | --argv0)
              i=$((i + 2)); continue ;;
            -*)
              i=$((i + 1)); continue ;;
            *=*)
              if ff_bn_is_ack "$raw"; then acked=1; fi
              case "$tok" in
                GIT_DIR=*)
                  if val_tmp="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "GIT_DIR=")")"; then env_gd="$val_tmp"; else env_unres=1; fi ;;
                GIT_WORK_TREE=*)
                  if val_tmp="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "GIT_WORK_TREE=")")"; then env_wt="$val_tmp"; else env_unres=1; fi ;;
              esac
              i=$((i + 1)); continue ;;
            *) break ;;
          esac
        done
        continue ;;
      sudo | */sudo)
        i=$((i + 1))
        while [ "$i" -lt "$n" ]; do
          raw="${arr[$i]}"
          tok="$(ff_cwd_unquote "$raw")"
          case "$tok" in
            --) i=$((i + 1)); break ;;
            -D | --chdir)
              i=$((i + 1))
              if [ "$i" -lt "$n" ]; then
                if val_tmp="$(ff_bn_expand_static "${arr[$i]}")"; then env_chdir="$val_tmp"; env_chdir_unres=0; else env_chdir_unres=1; fi
              else
                env_chdir_unres=1
              fi
              i=$((i + 1)); continue ;;
            --chdir=*)
              if val_tmp="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "--chdir=")")"; then env_chdir="$val_tmp"; env_chdir_unres=0; else env_chdir_unres=1; fi
              i=$((i + 1)); continue ;;
            -u | --user | -g | --group | -h | --host | -p | --prompt | -C | --close-from | -R | --chroot | -T | --command-timeout | -U | --other-user)
              i=$((i + 2)); continue ;;
            --*=* | -*)
              i=$((i + 1)); continue ;;
            *=*)
              if ff_bn_is_ack "$raw"; then acked=1; fi
              i=$((i + 1)); continue ;;
            *) break ;;
          esac
        done
        continue ;;
      nice | */nice)
        i=$((i + 1))
        while [ "$i" -lt "$n" ]; do
          tok="$(ff_cwd_unquote "${arr[$i]}")"
          case "$tok" in
            --) i=$((i + 1)); break ;;
            -n | --adjustment) i=$((i + 2)); continue ;;
            --*=* | -*) i=$((i + 1)); continue ;;
            *) break ;;
          esac
        done
        continue ;;
      nohup | */nohup)
        i=$((i + 1))
        continue ;;
      timeout | gtimeout | */timeout | */gtimeout)
        i=$((i + 1))
        while [ "$i" -lt "$n" ]; do
          tok="$(ff_cwd_unquote "${arr[$i]}")"
          case "$tok" in
            --) i=$((i + 1)); break ;;
            -s | -k | --signal | --kill-after) i=$((i + 2)); continue ;;
            --*=* | -*) i=$((i + 1)); continue ;;
            [0-9]* | *.*)
              i=$((i + 1)); break ;;
            *) break ;;
          esac
        done
        continue ;;
      *) break ;;
    esac
  done

  [ "$negated" -eq 0 ] || can_mutate=0

  if [ "$i" -lt "$n" ]; then
    local cmd_raw="${arr[$i]}" cmd_tok
    cmd_tok="$(ff_cwd_unquote "$cmd_raw")"

    # bash -c / sh -c の入れ子走査（ACK 付きでも後続区間の判定に必要な仮想ブランチ変更は追跡する）
    if ff_bn_is_shell "$cmd_tok"; then
      local si=$((i + 1)) saw_c=0 inner_raw="" inner_cmd="" st
      while [ "$si" -lt "$n" ]; do
        st="$(ff_cwd_unquote "${arr[$si]}")"
        case "$st" in
          --) si=$((si + 1)); break ;;
          -c) saw_c=1; si=$((si + 1)); break ;;
          --rcfile | --init-file | -o | +o | -O | +O)
            si=$((si + 2)); continue ;;
          -[!-]*c* | +[!-]*c*)
            saw_c=1; si=$((si + 1)); break ;;
          --*=* | --* | -* | +*)
            si=$((si + 1)); continue ;;
          *) break ;;
        esac
      done
      if [ "$saw_c" -eq 1 ] && [ "$si" -lt "$n" ]; then
        inner_raw="${arr[$si]}"
        if inner_cmd="$(ff_bn_expand_static "$inner_raw" 2>/dev/null)" && [ -n "$inner_cmd" ]; then
          local saved_cwd="$SCW_CWD" saved_unk="$SCW_UNKNOWN" saved_vars="$SCW_VARS"
          local saved_vb="${BN_VBRANCH_MAP:-}" saved_vl="${BN_VLIST_OPS:-}" saved_pool="${BN_OR_POOL:-}" saved_or="${BN_IN_OR:-0}"
          if [ "$env_chdir_unres" -eq 1 ]; then
            SCW_UNKNOWN=1
          elif [ -n "$env_chdir" ]; then
            case "$env_chdir" in
              /*) SCW_CWD="$env_chdir"; SCW_UNKNOWN=0 ;;
              *) [ "$SCW_UNKNOWN" -eq 0 ] && SCW_CWD="${SCW_CWD%/}/${env_chdir}" ;;
            esac
          fi
          ff_bn_scan_script "$inner_cmd" $((depth + 1)) "$env_gd" "$env_wt" "$env_unres" "$acked"
          SCW_CWD="$saved_cwd"
          SCW_UNKNOWN="$saved_unk"
          SCW_VARS="$saved_vars"
          BN_IN_OR="$saved_or"
          if [ "$can_mutate" -eq 0 ]; then
            BN_VBRANCH_MAP="$saved_vb"
            BN_VLIST_OPS="$saved_vl"
            BN_OR_POOL="$saved_pool"
          fi
        fi
      fi
    elif ff_bn_is_git "$cmd_tok"; then
      # git の大域オプションを剥がす
      local gi=$((i + 1)) repo_c="" git_gd="$env_gd" git_wt="$env_wt" git_unres="$env_unres" gt gv
      [ "$env_chdir_unres" -eq 0 ] || git_unres=1
      if [ -n "$env_chdir" ]; then
        repo_c="$env_chdir"
      fi
      while [ "$gi" -lt "$n" ]; do
        raw="${arr[$gi]}"
        if ff_bn_is_redir_op "$raw"; then
          gi=$((gi + 1 + BN_REDIR_TAKES_ARG))
          continue
        fi
        gt="$(ff_cwd_unquote "$raw")"
        case "$gt" in
          -C)
            gi=$((gi + 1))
            if [ "$gi" -lt "$n" ] && gv="$(ff_bn_expand_static "${arr[$gi]}")"; then
              case "$gv" in
                /*) repo_c="$gv"; [ "$env_unres" -eq 0 ] && git_unres=0 ;;
                *)
                  if [ -n "$repo_c" ]; then repo_c="${repo_c%/}/${gv}"; else repo_c="$gv"; fi ;;
              esac
            else
              git_unres=1
            fi
            gi=$((gi + 1)); continue ;;
          -C*)
            if gv="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "-C")")"; then
              case "$gv" in
                /*) repo_c="$gv"; [ "$env_unres" -eq 0 ] && git_unres=0 ;;
                *)
                  if [ -n "$repo_c" ]; then repo_c="${repo_c%/}/${gv}"; else repo_c="$gv"; fi ;;
              esac
            else
              git_unres=1
            fi
            gi=$((gi + 1)); continue ;;
          --git-dir)
            gi=$((gi + 1))
            if [ "$gi" -lt "$n" ] && gv="$(ff_bn_expand_static "${arr[$gi]}")"; then
              git_gd="$gv"
            else
              git_unres=1
            fi
            gi=$((gi + 1)); continue ;;
          --git-dir=*)
            if gv="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "--git-dir=")")"; then
              git_gd="$gv"
            else
              git_unres=1
            fi
            gi=$((gi + 1)); continue ;;
          --work-tree)
            gi=$((gi + 1))
            if [ "$gi" -lt "$n" ] && gv="$(ff_bn_expand_static "${arr[$gi]}")"; then
              git_wt="$gv"
            else
              git_unres=1
            fi
            gi=$((gi + 1)); continue ;;
          --work-tree=*)
            if gv="$(ff_bn_expand_static "$(ff_bn_eq_raw_val "$raw" "--work-tree=")")"; then
              git_wt="$gv"
            else
              git_unres=1
            fi
            gi=$((gi + 1)); continue ;;
          -c | --namespace | --exec-path | --super-prefix | --config-env)
            gi=$((gi + 2)); continue ;;
          -h | --help | --version)
            gi="$n"; break ;;
          --*=* | --* | -*)
            gi=$((gi + 1)); continue ;;
          *) break ;;
        esac
      done

      if [ "$gi" -lt "$n" ]; then
        local sub_cmd
        sub_cmd="$(ff_cwd_unquote "${arr[$gi]}")"
        gi=$((gi + 1))
        BN_ARG=()
        BN_ARGC=0
        while [ "$gi" -lt "$n" ]; do
          raw="${arr[$gi]}"
          if [ "$raw" = ")" ] || [ "$raw" = "}" ]; then
            gi=$((gi + 1)); continue
          fi
          if ff_bn_is_redir_op "$raw"; then
            gi=$((gi + 1 + BN_REDIR_TAKES_ARG))
            continue
          fi
          BN_ARG[BN_ARGC]="$raw"
          BN_ARGC=$((BN_ARGC + 1))
          gi=$((gi + 1))
        done

        ff_bn_set_repo_ctx "$repo_c" "$git_gd" "$git_wt" "$git_unres"
        case "$sub_cmd" in
          switch) ff_bn_handle_switch "$acked" "$can_mutate" ;;
          checkout) ff_bn_handle_checkout "$acked" "$can_mutate" ;;
          worktree) ff_bn_handle_worktree "$acked" ;;
          branch) ff_bn_handle_branch "$acked" "$can_mutate" ;;
          push) ff_bn_handle_push "$acked" ;;
        esac
      fi
    fi
  fi
  return 0
}

ff_bn_scan_script() { # <script> <depth> [<inh_gd>] [<inh_wt>] [<inh_unres>] [<inh_ack>]
  local script="$1" depth="${2:-0}" inh_gd="${3-}" inh_wt="${4-}" inh_unres="${5:-0}" inh_ack="${6:-0}"
  local code segs_raw entry seg kind
  local seg_list=() kind_list=() count=0 idx=0 next_kind
  local in_and_chain=0 pre_and_vb="" pre_and_vl="" pre_stmt_vb="" pre_stmt_vl=""
  code="$(ff_lex_code "$script")" || {
    ff_bn_add_note "コマンドの字句解析に失敗したため、ブランチ命名規約の検査を省略しました。"
    return 0
  }
  segs_raw="$(ff_lex_segments "$code")" || {
    ff_bn_add_note "コマンド区間の分割に失敗したため、ブランチ命名規約の検査を省略しました。"
    return 0
  }
  while [ -n "$segs_raw" ]; do
    case "$segs_raw" in
      *$'\001'*) entry="${segs_raw%%$'\001'*}"; segs_raw="${segs_raw#*$'\001'}" ;;
      *) break ;;
    esac
    [ -n "$entry" ] || continue
    kind="${entry%"${entry#?}"}"
    seg="${entry#?}"
    seg_list[count]="$seg"
    kind_list[count]="$kind"
    count=$((count + 1))
  done

  idx=0
  while [ "$idx" -lt "$count" ]; do
    seg="${seg_list[$idx]}"
    kind="${kind_list[$idx]}"
    next_kind="N"
    if [ $((idx + 1)) -lt "$count" ]; then
      next_kind="${kind_list[$((idx + 1))]}"
    fi
    # 条件付き && 連鎖（kind=A）の中での仮想変更は連鎖終了時に戻す。
    # || 分岐（kind=O）は前段のどこかで失敗したときに走るため、文頭状態へ戻しつつ
    # 先行 && 連鎖で到達し得たブランチ集合（BN_OR_POOL）を候補として残す。
    case "$kind" in
      N | S)
        if [ "$in_and_chain" -eq 1 ]; then
          BN_VBRANCH_MAP="$pre_and_vb"
          BN_VLIST_OPS="$pre_and_vl"
          in_and_chain=0
        fi
        BN_IN_OR=0
        pre_stmt_vb="${BN_VBRANCH_MAP:-}"
        pre_stmt_vl="${BN_VLIST_OPS:-}"
        BN_OR_POOL="${BN_VBRANCH_MAP:-}"
        ;;
      A)
        BN_IN_OR=0
        if [ "$in_and_chain" -eq 0 ]; then
          in_and_chain=1
          pre_and_vb="${BN_VBRANCH_MAP:-}"
          pre_and_vl="${BN_VLIST_OPS:-}"
        fi
        ;;
      O)
        BN_VBRANCH_MAP="$pre_stmt_vb"
        BN_VLIST_OPS="$pre_stmt_vl"
        BN_IN_OR=1
        in_and_chain=0
        ;;
      *)
        if [ "$in_and_chain" -eq 1 ]; then
          BN_VBRANCH_MAP="$pre_and_vb"
          BN_VLIST_OPS="$pre_and_vl"
          in_and_chain=0
        fi
        BN_IN_OR=0
        ;;
    esac
    ff_bn_scan_segment "$seg" "$depth" "$kind" "$next_kind" "$inh_gd" "$inh_wt" "$inh_unres" "$inh_ack"
    ff_cwd_track "$seg" >/dev/null 2>&1 || true
    idx=$((idx + 1))
  done
  if [ "$in_and_chain" -eq 1 ]; then
    BN_VBRANCH_MAP="$pre_and_vb"
    BN_VLIST_OPS="$pre_and_vl"
  fi
  BN_IN_OR=0
  return 0
}

# 公開入口
ff_bn_reset_scan_state() {
  BN_VIOLATIONS=""
  BN_VIOLATION_KEYS=""
  BN_NOTES=""
  BN_VBRANCH_MAP=""
  BN_VLIST_OPS=""
  BN_OR_POOL=""
  BN_IN_OR=0
  BN_HINTS=""
  BN_COLLECT_HINTS=0
}

ff_branch_name_hints() { # <command> <cwd>
  local cmd="${1-}" cwd="${2-}"
  ff_bn_reset_scan_state
  case "$cmd" in
    *$'\001'*) return 0 ;;
  esac
  BN_COLLECT_HINTS=1
  ff_cwd_init "${cwd:-$PWD}" "$cmd"
  ff_bn_scan_script "$cmd" 0
  BN_COLLECT_HINTS=0
  printf '%s' "$BN_HINTS"
  return 0
}

ff_branch_name_judge() { # <command> <cwd>
  local cmd="${1-}" cwd="${2-}"
  ff_bn_reset_scan_state

  case "$cmd" in
    *$'\001'*)
      printf 'note\nコマンドに制御文字が含まれるため、ブランチ命名規約の検査を省略しました。\n'
      return 0 ;;
  esac

  ff_cwd_init "${cwd:-$PWD}" "$cmd"
  ff_bn_scan_script "$cmd" 0

  if [ -n "$BN_VIOLATIONS" ]; then
    printf 'deny\n%s\n' "$BN_VIOLATIONS"
    if [ -n "$BN_NOTES" ]; then
      local nline
      while IFS= read -r nline; do
        [ -n "$nline" ] && printf 'note\t%s\n' "$(ff_bn_sanitize "$nline")"
      done <<EOF
$BN_NOTES
EOF
    fi
    return 0
  fi

  if [ -n "$BN_NOTES" ]; then
    printf 'note\n%s\n' "${BN_NOTES%%$'\n'*}"
    return 0
  fi

  printf 'allow\n'
  return 0
}
