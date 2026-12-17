#!/usr/bin/env bash

# stdin は上限付きで読み切ってから ASDD ゲートへ入る（契約 (c)。正本は hooks/asdd-hook-gate.sh）。
FF_STDIN_BOUND_SECONDS=1
input=""
IFS= read -r -t "$FF_STDIN_BOUND_SECONDS" -d '' input || true

# ASDD 2.0: disabled optional hooks do not prompt, block, or mutate.
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks || exit 0
#
# ff-dev-toolkit 共通入口 AGENTS.md 検査（SessionStart、ADR-099）。
#
# 対象プロジェクト（git リポジトリ）のルートに共通入口 AGENTS.md が存在するかと、
# Claude Code v2.1.277+ の既定（フォールバック）で AGENTS.md を隠蔽する
# CLAUDE.md / .claude/CLAUDE.md / CLAUDE.local.md の残存を検査し、該当時のみ
# SessionStart 通知 JSON を 1 行出す。正常または git リポジトリ外なら無出力。
#
# 設計原則:
#   - fail-open: ユーザーのセッション起動を止めない（あらゆる異常は黙って exit 0）。
#   - 破壊的操作をしない: ファイルの作成・削除は行わず、/init-agents-md 等の案内のみ行う。
#   - 互換性: bash 3.2（stock macOS）互換。jq に依存しない。
#
# 環境変数:
#   FF_DEV_TOOLKIT_SKIP=agents-md             検査を無効化する（鍵の名簿は scripts/lib/l4-declarations.tsv）
#   以下はテストシーム（tests/check-agents-md/verify.sh 用。通常運用では未設定）:
#   FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT        リポジトリルートの上書き
#   FF_DEV_TOOLKIT_AGENTS_MD_HOME             ホームディレクトリの上書き（~/.claude/CLAUDE.md 除外判定用）

# fail-open のため set -e / set -u は使わない。
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'agents-md'; then exit 0; fi

json_escape() {
  printf '%s' "${1:-}" | tr -d '\n\r\t' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

emit_json() {
  local sys ctx
  sys="$(json_escape "$1")"
  ctx="$(json_escape "$2")"
  printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
    "$sys" "$ctx"
}

canon_dir() {
  local d="${1:-}"
  [ -n "$d" ] && [ -d "$d" ] || return 1
  (CDPATH='' cd -P -- "$d" 2>/dev/null && pwd -P)
}

# ---- リポジトリルートの解決 ----------------------------------------------------
repo_root="${FF_DEV_TOOLKIT_AGENTS_MD_REPO_ROOT:-}"
if [ -z "$repo_root" ]; then
  repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || repo_root=""
fi
[ -n "$repo_root" ] && [ -d "$repo_root" ] || exit 0
repo_root="$(canon_dir "$repo_root")" || exit 0

# ユーザー共通 ~/.claude/CLAUDE.md（または CLAUDE_CONFIG_DIR/CLAUDE.md）は
# Claude Code のフォールバック優先判定から除外されるため、隠蔽候補に含めない。
home_dir="${FF_DEV_TOOLKIT_AGENTS_MD_HOME:-${HOME:-}}"
user_claude_dir=""
if [ -n "${CLAUDE_CONFIG_DIR:-}" ] && [ -z "${FF_DEV_TOOLKIT_AGENTS_MD_HOME:-}" ]; then
  user_claude_dir="$(canon_dir "$CLAUDE_CONFIG_DIR" 2>/dev/null)" || user_claude_dir="${CLAUDE_CONFIG_DIR%/}"
elif [ -n "$home_dir" ]; then
  user_claude_dir="$(canon_dir "$home_dir/.claude" 2>/dev/null)" || user_claude_dir="${home_dir%/}/.claude"
fi
user_global_claude=""
[ -n "$user_claude_dir" ] && user_global_claude="${user_claude_dir%/}/CLAUDE.md"

has_agents_md=0
[ -f "$repo_root/AGENTS.md" ] && has_agents_md=1

# ---- 隠蔽する CLAUDE.md 系ファイルの探索（cwd または repo_root から祖先方向） ---
# 各作業ツリー直下の CLAUDE.md がコードフェンス外の独立行 `@AGENTS.md` で実在する AGENTS.md を読み込む場合は除外する。
has_agents_import() {
  local f="${1:-}"
  [ -r "$f" ] || return 1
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
  ' "$f" 2>/dev/null
}

# 祖先の作業ツリーは、親チェックアウトでも別リポジトリでも同じ条件で判定する。
# 途中のディレクトリは同名の 2 ファイルがあっても除外しない。
is_worktree_root() {
  local dir="$1" top
  [ "$dir" = "$repo_root" ] && return 0
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 1
  [ "$(canon_dir "$top")" = "$dir" ]
}

# セッションの cwd が repo_root 配下にある場合は cwd から祖先方向へ探索し、
# サブディレクトリ（例: packages/app/CLAUDE.md）の隠蔽も検出する。
start_dir="$repo_root"
cwd_canon="$(canon_dir "${PWD:-}" 2>/dev/null)" || cwd_canon=""
if [ -n "$cwd_canon" ]; then
  case "$cwd_canon" in
    "$repo_root"|"$repo_root"/*) start_dir="$cwd_canon" ;;
  esac
fi

shadowing=""
cur="$start_dir"
while :; do
  base="${cur%/}"
  for rel in "CLAUDE.md" ".claude/CLAUDE.md" "CLAUDE.local.md"; do
    cand="${base}/${rel}"
    [ -f "$cand" ] || continue
    # ユーザー共通グローバル CLAUDE.md は優先判定の対象外
    if [ -n "$user_global_claude" ]; then
      cand_dir="$(canon_dir "${cand%/*}" 2>/dev/null)" || cand_dir="${cand%/*}"
      cand_canon="${cand_dir%/}/${cand##*/}"
      [ "$cand_canon" = "$user_global_claude" ] && continue
    fi
    # import 先の有無は CLAUDE.md がある作業ツリーごとに判定する。
    if [ "$rel" = "CLAUDE.md" ] && [ -f "$cur/AGENTS.md" ] &&
       has_agents_import "$cand" && is_worktree_root "$cur"; then
      continue
    fi
    shadowing="${shadowing:+${shadowing}, }${cand}"
  done
  parent="${cur%/*}"
  [ -n "$parent" ] || parent="/"
  [ "$cur" = "$parent" ] && break
  cur="$parent"
done

# 正常: AGENTS.md が存在し、隠蔽する CLAUDE.md 系も無い
if [ "$has_agents_md" -eq 1 ] && [ -z "$shadowing" ]; then
  exit 0
fi

sys=""
ctx=""
if [ "$has_agents_md" -eq 0 ]; then
  sys="⚠️ このプロジェクトに共通入口 AGENTS.md がありません。/init-agents-md（文書一式も整えるなら /init-docs または /asdd-init）で作成してください。"
  ctx="対象リポジトリ（${repo_root}）のルートに AGENTS.md が存在しません。AI 仕様駆動開発の共通入口として /init-agents-md（docs/ 未作成から始める場合も単体生成可、文書一式とまとめて作るなら /init-docs または /asdd-init）の実行を案内してください。"
fi
if [ -n "$shadowing" ]; then
  shadow_sys="⚠️ AGENTS.md を隠蔽する CLAUDE.md 系ファイルを検出しました（${shadowing}）。Claude Code の既定フォールバックでは AGENTS.md が無視されます。"
  shadow_ctx="検出した CLAUDE.md 系ファイル（${shadowing}）が存在すると、Claude Code v2.1.277+ の既定設定（claude-md-or-agents-md）では AGENTS.md が読まれません。既存ファイルは自動削除せず、AGENTS.md へ統合して退役するか、旧環境互換が必要な間だけ CLAUDE.md に @AGENTS.md の import を置く案をユーザーへ提示してください。"
  if [ -n "$sys" ]; then
    sys="${sys} ${shadow_sys}"
  else
    sys="$shadow_sys"
  fi
  ctx="${ctx:+${ctx} }${shadow_ctx}"
fi

ctx="${ctx} この通知を止めたい場合は FF_DEV_TOOLKIT_SKIP=agents-md を設定してください。"
emit_json "$sys" "$ctx"
exit 0
