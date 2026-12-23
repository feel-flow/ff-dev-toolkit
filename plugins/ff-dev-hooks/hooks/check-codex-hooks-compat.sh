#!/usr/bin/env bash

# stdin は **上限付きで**読み切ってから ASDD ゲートへ入る（契約 (c)。正本は
# hooks/asdd-hook-gate.sh）。ゲートの早期終了は exit 0 なので、ゲートを先に置くと
# 「読まずに exit 0」する経路ができ、書き手（ホスト）が EPIPE / SIGPIPE を受ける。
# 登録 timeout（hooks.codex.json: 5 秒）より十分小さい値に置く。
FF_STDIN_BOUND_SECONDS=1
input=""
IFS= read -r -t "$FF_STDIN_BOUND_SECONDS" -d '' input || true

# ASDD 2.0: disabled optional hooks do not prompt, block, or mutate.
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-hooks: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks || exit 0
#
# check-codex-hooks-compat.sh — Codex 向け独立フックプラグイン ff-dev-hooks の
# SessionStart 互換・二重登録検査フック。
#
# 目的:
#   - 旧版 ff-dev-toolkit（非空の hooks.codex.json または hooks フィールド未指定の
#     hooks.json フォールバック）と ff-dev-hooks の併用による二重登録を検出する。
#   - ff-dev-toolkit と ff-dev-hooks/compat.json の互換範囲外・未導入を検出する。
#   - 自動書き換えや承認記録の変更は一切行わない（read-only / fail-open）。
#
# 隔離テスト:
#   - CODEX_HOME で Codex 設定ディレクトリを差し替え可能（既定: ~/.codex）。
#   - CLAUDE_PLUGIN_ROOT で ff-dev-hooks 実体を差し替え可能（既定: 本スクリプトの親）。
#
# bash 3.2 互換。jq 不在・異常時は黙って exit 0（fail-open）。

if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -d "${CLAUDE_PLUGIN_ROOT:-}" ]; then
  own_root="$CLAUDE_PLUGIN_ROOT"
else
  own_root="$(cd "$(dirname "$0")/.." 2>/dev/null && pwd -P)" || exit 0
fi

compat_file="$own_root/compat.json"
[ -f "$compat_file" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0

codex_home="${CODEX_HOME:-${HOME:-}/.codex}"
[ -n "$codex_home" ] && [ -d "$codex_home" ] || exit 0

json_escape() {
  printf '%s' "${1:-}" | tr -d '\n\r\t' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

emit_json() { # <systemMessage> <additionalContext>
  printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
    "$(json_escape "$1")" "$(json_escape "$2")"
}

# SemVer 3 要素の数値比較（$1 < $2 なら 0）。
is_semver() {
  local v="${1:-}"
  case "$v" in
    '' | .* | *. | *..* | *[!0-9.]*) return 1 ;;
  esac
  [ "${v//[0-9]/}" = ".." ]
}

semver_lt() {
  local a="$1" b="$2" x y i
  for i in 1 2 3; do
    x="${a%%.*}"; y="${b%%.*}"
    a="${a#*.}"; b="${b#*.}"
    [ "$((10#$x))" -lt "$((10#$y))" ] && return 0
    [ "$((10#$x))" -gt "$((10#$y))" ] && return 1
  done
  return 1
}

# パスをプラグインディレクトリ配下へ閉じ込めて正規化（絶対パス・..・多段 symlink 脱出を拒否）
resolve_within_dir() { # $1: base_dir $2: rel_path -> stdout: real_path (rc 0) or rc 1
  local base_dir="$1" rel="$2" real_base candidate cand_dir cand_base real_target hops=0 link_dir link_val
  case "$rel" in
    '' | /*) return 1 ;;
  esac
  real_base="$(cd "$base_dir" 2>/dev/null && pwd -P)" || return 1
  candidate="$base_dir/${rel#./}"
  [ -e "$candidate" ] || [ -L "$candidate" ] || return 1
  cand_dir="$(dirname "$candidate")"
  cand_base="$(basename "$candidate")"
  real_target="$(cd "$cand_dir" 2>/dev/null && pwd -P)/$cand_base" || return 1
  while [ -L "$real_target" ]; do
    hops=$((hops + 1))
    [ "$hops" -le 8 ] || return 1
    link_dir="$(cd "$(dirname "$real_target")" 2>/dev/null && pwd -P)" || return 1
    link_val="$(readlink "$real_target" 2>/dev/null)" || return 1
    case "$link_val" in
      /*) real_target="$link_val" ;;
      *) real_target="$link_dir/$link_val" ;;
    esac
    [ -e "$real_target" ] || [ -L "$real_target" ] || return 1
    real_target="$(cd "$(dirname "$real_target")" 2>/dev/null && pwd -P)/$(basename "$real_target")" || return 1
  done
  [ -e "$real_target" ] || return 1
  case "$real_target" in
    "$real_base"/*) printf '%s\n' "$real_target"; return 0 ;;
  esac
  return 1
}

toolkit_name="$(jq -r '.toolkitName // "ff-dev-toolkit"' "$compat_file" 2>/dev/null)" || exit 0
toolkit_name="${toolkit_name//$'\r'/}"
case "$toolkit_name" in
  '' | *[!A-Za-z0-9._-]* | .* | *..*) exit 0 ;;
esac

compat_min="$(jq -r '.compatibleToolkitMin // empty' "$compat_file" 2>/dev/null)" || exit 0
compat_min="${compat_min//$'\r'/}"
compat_max_excl="$(jq -r '.compatibleToolkitMaxExclusive // empty' "$compat_file" 2>/dev/null)" || exit 0
compat_max_excl="${compat_max_excl//$'\r'/}"
is_semver "$compat_min" && is_semver "$compat_max_excl" || exit 0

# config.toml の enabled 状態を確認
# has_cfg_entries=1 の場合は enabled=true の marketplace のみ対象、0 の場合はキャッシュ全部を対象。
has_cfg_entries=0
enabled_mps=""
config_toml="$codex_home/config.toml"
if [ -f "$config_toml" ]; then
  cfg_out="$(awk -v name="$toolkit_name" '
    BEGIN { sq = sprintf("%c", 39); dq = "\"" }
    substr($0, 1, 10) == "[plugins." dq || substr($0, 1, 10) == "[plugins." sq {
      q = substr($0, 10, 1)
      line = substr($0, 11)
      pos = index(line, q "]")
      if (pos > 0) {
        key = substr(line, 1, pos - 1)
        if (index(key, name "@") == 1) {
          in_p = 1
          cur_mp = substr(key, length(name) + 2)
          enabled[cur_mp] = "yes"
          any = 1
          next
        }
      }
      in_p = 0; cur_mp = ""
      next
    }
    /^\[/ { in_p = 0; cur_mp = ""; next }
    in_p && /^[[:space:]]*enabled[[:space:]]*=[[:space:]]*false([[:space:]]*(#.*)?$)/ { enabled[cur_mp] = "no" }
    in_p && /^[[:space:]]*enabled[[:space:]]*=[[:space:]]*true([[:space:]]*(#.*)?$)/ { enabled[cur_mp] = "yes" }
    END {
      if (any) {
        print "HAS=1"
        for (mp in enabled) {
          if (enabled[mp] == "yes") print mp
        }
      } else {
        print "HAS=0"
      }
    }
  ' "$config_toml" 2>/dev/null)" || cfg_out="HAS=0"
  cfg_out="${cfg_out//$'\r'/}"
  case "$cfg_out" in
    HAS=1*)
      has_cfg_entries=1
      enabled_mps="$(printf '%s\n' "$cfg_out" | sed '1d')"
      ;;
  esac
fi

mp_is_enabled() { # $1: mp
  local want="$1" line
  [ "$has_cfg_entries" -eq 0 ] && return 1
  while IFS= read -r line; do
    [ "$line" = "$want" ] && return 0
  done <<EOF
$enabled_mps
EOF
  return 1
}

# キャッシュ内の有効な toolkit 実体を探す（.codex-plugin/plugin.json 優先）
found_any=0
latest_ver=""
latest_dir=""
for mp_dir in "$codex_home"/plugins/cache/*; do
  [ -d "$mp_dir" ] || continue
  mp_name="$(basename "$mp_dir")"
  mp_is_enabled "$mp_name" || continue
  for pdir in "$mp_dir/$toolkit_name"/*; do
    [ -d "$pdir" ] || continue
    pj="$pdir/.codex-plugin/plugin.json"
    [ -f "$pj" ] || pj="$pdir/.claude-plugin/plugin.json"
    [ -f "$pj" ] || continue
    ver="$(jq -r '.version // empty' "$pj" 2>/dev/null)" || ver=""
    ver="${ver//$'\r'/}"
    found_any=1
    if is_semver "$ver"; then
      if [ -z "$latest_ver" ] || semver_lt "$latest_ver" "$ver"; then
        latest_ver="$ver"
        latest_dir="$pdir"
      fi
    elif [ -z "$latest_dir" ]; then
      latest_dir="$pdir"
    fi
  done
done

issues=""
sys_short=""

if [ "$found_any" -eq 0 ]; then
  sys_short="⚠️ ff-dev-hooks: ${toolkit_name} が Codex キャッシュに見つかりません（未導入または無効）。"
  issues="${toolkit_name} が Codex で有効化されていません。codex plugin add ${toolkit_name}@ff-dev-toolkit で導入・有効化してください。"
else
  # 互換バージョンの確認
  if is_semver "$latest_ver"; then
    if semver_lt "$latest_ver" "$compat_min" || ! semver_lt "$latest_ver" "$compat_max_excl"; then
      sys_short="⚠️ ff-dev-hooks: ${toolkit_name} ${latest_ver} は互換範囲（>=${compat_min}, <${compat_max_excl}）外です。"
      issues="${toolkit_name} ${latest_ver} は ff-dev-hooks の互換範囲（>=${compat_min}, <${compat_max_excl}）外です。互換版の組み合わせに更新するか、旧版へ切り戻してください。"
    fi
  fi

  # 二重登録の検出（旧版 toolkit が非空の hooks.codex.json または hooks 未指定/空文字フォールバックを持つ）
  tk_codex_manifest="$latest_dir/.codex-plugin/plugin.json"
  tk_hooks_field=""
  if [ -f "$tk_codex_manifest" ]; then
    tk_hooks_field="$(jq -r 'if has("hooks") and (.hooks | type) == "string" and (.hooks | length) > 0 then .hooks else "__MISSING__" end' "$tk_codex_manifest" 2>/dev/null)" || tk_hooks_field="__INVALID__"
    tk_hooks_field="${tk_hooks_field//$'\r'/}"
  else
    tk_hooks_field="__MISSING__"
  fi

  double_reg=0
  double_reason=""
  if [ "$tk_hooks_field" = "__INVALID__" ]; then
    double_reg=1
    double_reason="${toolkit_name} の .codex-plugin/plugin.json を解析できません"
  elif [ "$tk_hooks_field" = "__MISSING__" ]; then
    if [ -f "$latest_dir/hooks/hooks.json" ]; then
      if tk_hooks_real="$(resolve_within_dir "$latest_dir" "hooks/hooks.json")"; then
        if nonempty="$(jq -e '[.hooks // {} | to_entries[] | .value[]? | .hooks[]? | select((.command | type) == "string" and (.command | length) > 0)] | length' "$tk_hooks_real" 2>/dev/null)"; then
          nonempty="${nonempty//$'\r'/}"
          if [ "${nonempty:-0}" -gt 0 ]; then
            double_reg=1
            double_reason="${toolkit_name} の .codex-plugin/plugin.json に hooks 指定が無く hooks/hooks.json へフォールバックします"
          fi
        else
          double_reg=1
          double_reason="${toolkit_name} の hooks/hooks.json を解析できません"
        fi
      else
        double_reg=1
        double_reason="${toolkit_name} の hooks/hooks.json がプラグインディレクトリ外を指しています"
      fi
    fi
  else
    if tk_hooks_real="$(resolve_within_dir "$latest_dir" "$tk_hooks_field")"; then
      if [ -f "$tk_hooks_real" ]; then
        if nonempty="$(jq -e '[.hooks // {} | to_entries[] | .value[]? | .hooks[]? | select((.command | type) == "string" and (.command | length) > 0)] | length' "$tk_hooks_real" 2>/dev/null)"; then
          nonempty="${nonempty//$'\r'/}"
          if [ "${nonempty:-0}" -gt 0 ]; then
            double_reg=1
            double_reason="${toolkit_name} の ${tk_hooks_field} に非空のフック定義（${nonempty} イベント）が残っています"
          fi
        else
          double_reg=1
          double_reason="${toolkit_name} の ${tk_hooks_field} を解析できません"
        fi
      fi
    else
      double_reg=1
      double_reason="${toolkit_name} の hooks パス（${tk_hooks_field}）がプラグインディレクトリ外を指しているか不正です"
    fi
  fi

  if [ "$double_reg" -eq 1 ]; then
    sys_short="${sys_short}${sys_short:+ }⚠️ ff-dev-hooks: ${toolkit_name} 側とフック定義の競合または破損を検出しました。"
    issues="${issues}${issues:+ }競合または破損を検出しました: ${double_reason}。${toolkit_name} を分離対応版へ更新するか、ff-dev-hooks を無効化して旧版へ切り戻してください（診断: bash <ff-dev-toolkit>/scripts/check-codex-hooks-setup.sh）。"
  fi
fi

if [ -n "$issues" ]; then
  emit_json "$sys_short" "ff-dev-hooks 互換検査: ${issues}"
fi
exit 0
