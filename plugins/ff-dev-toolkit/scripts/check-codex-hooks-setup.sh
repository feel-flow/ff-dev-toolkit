#!/usr/bin/env bash
# check-codex-hooks-setup.sh — Codex CLI 環境の ff-dev-toolkit / ff-dev-hooks 状態を診断（read-only）。
#
# 使い方:
#   scripts/check-codex-hooks-setup.sh [--codex-home <dir>] [--json]
#
# 判定状態:
#   ok                    新 ff-dev-toolkit（空 hooks.codex.json）+ ff-dev-hooks（有効・非空 hooks・全承認記録あり・互換版）
#   missing-hooks-plugin  新 ff-dev-toolkit が有効だが ff-dev-hooks が未導入または無効（ガード欠落）
#   unapproved            ff-dev-hooks が有効だが有効な承認記録（trusted_content_hash / trusted_hash）が不足・無効
#   double-registered     旧 ff-dev-toolkit（非空 hooks.codex.json または hooks 未指定フォールバック）と ff-dev-hooks が併用
#   incompatible          compat.json 互換範囲外・破損、config.toml 破損、または hooks 定義の欠落・破損・空定義
#   legacy-ok             分離前の旧 ff-dev-toolkit 単独（切り戻し完了）
#   not-installed         どちらも導入されていない
#
# 承認記録の自動書き換え・信頼チェックの無効化は一切行わない（read-only）。
# 注記: config.toml 上の承認記録（enabled / trusted / ハッシュ非空）のみ検査し、
#       プラグイン内容ハッシュの再計算・照合は Codex CLI 本体が実行時に行う。
# 終了コード: 0 = ok / legacy-ok、1 = 要対応、2 = 引数不正。
set -euo pipefail

CODEX_HOME_ARG=""
OUT_JSON=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --codex-home)
      [ "$#" -ge 2 ] || { echo "✗ --codex-home にはディレクトリが必要です" >&2; exit 2; }
      CODEX_HOME_ARG="$2"
      shift 2
      ;;
    --json)
      OUT_JSON=1
      shift
      ;;
    -h|--help)
      sed -n '2,19p' "$0"
      exit 0
      ;;
    *)
      echo "✗ 未知の引数: $1" >&2
      exit 2
      ;;
  esac
done

CODEX_DIR="${CODEX_HOME_ARG:-${CODEX_HOME:-${HOME:-}/.codex}}"

command -v python3 >/dev/null 2>&1 || {
  echo "✗ python3 が見つかりません（Codex 設定の正確な診断に必要）" >&2
  exit 1
}

python3 -I -X utf8 - "$CODEX_DIR" "$OUT_JSON" <<'PY'
import json
import os
import re
import sys

codex_dir = sys.argv[1]
out_json = sys.argv[2] == "1"

def parse_semver(v):
    if not isinstance(v, str):
        return None
    m = re.match(r'^(\d+)\.(\d+)\.(\d+)$', v.strip())
    if not m:
        return None
    return tuple(int(x) for x in m.groups())

def load_json(path):
    try:
        with open(path, 'r', encoding='utf-8') as f:
            return json.load(f), None
    except Exception as e:
        return None, str(e)

def strip_toml_comment(val):
    in_dq = False
    in_sq = False
    esc = False
    out = []
    for ch in val:
        if esc:
            out.append(ch)
            esc = False
            continue
        if in_dq and ch == '\\':
            out.append(ch)
            esc = True
            continue
        if ch == '"' and not in_sq:
            in_dq = not in_dq
        elif ch == "'" and not in_dq:
            in_sq = not in_sq
        elif ch == '#' and not in_dq and not in_sq:
            break
        out.append(ch)
    return ''.join(out).strip()

def parse_config_toml(path):
    if not os.path.isfile(path):
        return {}, {}, None
    try:
        import tomllib
    except ImportError:
        tomllib = None

    if tomllib is not None:
        try:
            with open(path, 'rb') as f:
                data = tomllib.load(f)
        except Exception as e:
            return {}, {}, f"config.toml parse error: {e}"
        plugins = data.get('plugins', {}) if isinstance(data.get('plugins'), dict) else {}
        hooks_state = {}
        hooks_tbl = data.get('hooks', {})
        if isinstance(hooks_tbl, dict) and isinstance(hooks_tbl.get('state'), dict):
            hooks_state = hooks_tbl['state']
        return plugins, hooks_state, None

    # Python <3.11 最小 TOML フォールバック（シングルクォート・末尾コメント対応）
    plugins = {}
    hooks_state = {}
    section = None
    subsection = None
    try:
        with open(path, 'r', encoding='utf-8') as f:
            for lineno, raw in enumerate(f, 1):
                line = strip_toml_comment(raw).strip()
                if not line:
                    continue
                m_p = re.match(r'^\[plugins\.(?:"([^"]+)"|\'([^\']+)\')\]$', line)
                if m_p:
                    section = 'plugin'
                    subsection = m_p.group(1) if m_p.group(1) is not None else m_p.group(2)
                    plugins.setdefault(subsection, {})
                    continue
                m_hs = re.match(r'^\[hooks\.state\.(?:"([^"]+)"|\'([^\']+)\')\]$', line)
                if m_hs:
                    section = 'hooks_state'
                    subsection = m_hs.group(1) if m_hs.group(1) is not None else m_hs.group(2)
                    hooks_state.setdefault(subsection, {})
                    continue
                if line.startswith('['):
                    if not re.match(r'^\[[^\s\[\]]+\]$', line) and not re.match(r'^\[[A-Za-z0-9_."\' -]+\]$', line):
                        return {}, {}, f"config.toml fallback parse error (invalid section at line {lineno})"
                    section = None
                    subsection = None
                    continue
                if '=' in line:
                    if section and subsection:
                        k, v = line.split('=', 1)
                        k = k.strip().strip('"').strip("'")
                        if not k:
                            return {}, {}, f"config.toml fallback parse error (empty key at line {lineno})"
                        v = strip_toml_comment(v)
                        if v.lower() == 'true':
                            val = True
                        elif v.lower() == 'false':
                            val = False
                        elif len(v) >= 2 and v[0] == '"' and v[-1] == '"':
                            val = v[1:-1]
                        elif len(v) >= 2 and v[0] == "'" and v[-1] == "'":
                            val = v[1:-1]
                        else:
                            val = v
                        if section == 'plugin':
                            plugins[subsection][k] = val
                        elif section == 'hooks_state':
                            hooks_state[subsection][k] = val
                    continue
                return {}, {}, f"config.toml fallback parse error (unexpected syntax at line {lineno})"
    except Exception as e:
        return {}, {}, f"config.toml fallback parse error: {e}"
    return plugins, hooks_state, None

def list_cached_plugins(codex_root, name):
    cache_dir = os.path.join(codex_root, 'plugins', 'cache')
    candidates = []
    if not os.path.isdir(cache_dir):
        return candidates
    for mp in sorted(os.listdir(cache_dir)):
        pbase = os.path.join(cache_dir, mp, name)
        if not os.path.isdir(pbase):
            continue
        for ver_dir in sorted(os.listdir(pbase)):
            full = os.path.join(pbase, ver_dir)
            if not os.path.isdir(full):
                continue
            pj = os.path.join(full, '.codex-plugin', 'plugin.json')
            if not os.path.isfile(pj):
                pj = os.path.join(full, '.claude-plugin', 'plugin.json')
            if not os.path.isfile(pj):
                continue
            meta, err = load_json(pj)
            if err or not isinstance(meta, dict):
                candidates.append({
                    "marketplace": mp,
                    "path": full,
                    "meta": {},
                    "version": None,
                    "semver": (0, 0, 0),
                    "manifestError": err or "plugin.json must be a JSON object",
                })
                continue
            ver = meta.get('version') if isinstance(meta.get('version'), str) else None
            candidates.append({
                "marketplace": mp,
                "path": full,
                "meta": meta,
                "version": ver,
                "semver": parse_semver(ver) or (0, 0, 0),
                "manifestError": None,
            })
    return candidates

def enabled_marketplaces_for(plugins_tbl, name):
    enabled = set()
    for k, v in plugins_tbl.items():
        if k.startswith(f"{name}@") and isinstance(v, dict) and v.get('enabled', True) is not False:
            enabled.add(k.split('@', 1)[1])
    return enabled

def count_executable_hooks(hooks_obj):
    if not isinstance(hooks_obj, dict):
        return 0
    total = 0
    for entries in hooks_obj.values():
        if not isinstance(entries, list):
            continue
        for entry in entries:
            if not isinstance(entry, dict):
                continue
            hlist = entry.get('hooks')
            if not isinstance(hlist, list):
                continue
            for h in hlist:
                if isinstance(h, dict) and isinstance(h.get('command'), str) and h['command'].strip():
                    total += 1
    return total

def resolve_within_dir(pdir, rel_path):
    if not isinstance(rel_path, str) or not rel_path or os.path.isabs(rel_path):
        return None
    real_base = os.path.realpath(pdir)
    real_target = os.path.realpath(os.path.join(pdir, rel_path))
    try:
        if os.path.commonpath([real_base, real_target]) != real_base:
            return None
    except ValueError:
        return None
    return real_target

def plugin_hooks_state(plugin_info):
    """returns (state, detail, hook_count) where state in {'nonempty', 'empty', 'invalid', 'none'}"""
    if not plugin_info:
        return "none", "not-installed", 0
    if plugin_info.get("manifestError"):
        return "invalid", f"invalid-manifest:{plugin_info['manifestError']}", 0
    pdir = plugin_info["path"]
    codex_pj = os.path.join(pdir, '.codex-plugin', 'plugin.json')
    hooks_rel = None
    if os.path.isfile(codex_pj):
        meta, err = load_json(codex_pj)
        if err or not isinstance(meta, dict):
            return "invalid", "unreadable-codex-manifest", 0
        hval = meta.get('hooks')
        if isinstance(hval, str) and hval.strip():
            hooks_rel = hval.strip()
        elif hval is not None and not (isinstance(hval, str) and hval == ""):
            return "invalid", "invalid-hooks-field", 0
    if hooks_rel is None:
        fallback = os.path.join(pdir, 'hooks', 'hooks.json')
        if os.path.isfile(fallback):
            real_fb = resolve_within_dir(pdir, 'hooks/hooks.json')
            if real_fb is None:
                return "invalid", "fallback-hooks-escapes-plugin-dir", 0
            data, err = load_json(real_fb)
            if err or not isinstance(data, dict):
                return "invalid", "unreadable-fallback-hooks-json", 0
            hooks_obj = data.get('hooks')
            if not isinstance(hooks_obj, dict):
                return "invalid", "invalid-fallback-hooks-object", 0
            hcnt = count_executable_hooks(hooks_obj)
            return ("nonempty", "fallback-to-hooks-json", hcnt) if hcnt > 0 else ("empty", "fallback-empty", 0)
        return "none", "no-hooks", 0
    hpath = resolve_within_dir(pdir, hooks_rel)
    if hpath is None:
        return "invalid", f"hooks-path-escapes-plugin-dir:{hooks_rel}", 0
    if not os.path.isfile(hpath):
        return "invalid", f"missing-hooks-file:{hooks_rel}", 0
    data, err = load_json(hpath)
    if err or not isinstance(data, dict):
        return "invalid", f"unreadable-hooks-file:{hooks_rel}", 0
    hooks_obj = data.get('hooks')
    if not isinstance(hooks_obj, dict):
        return "invalid", f"invalid-hooks-object:{hooks_rel}", 0
    hcnt = count_executable_hooks(hooks_obj)
    return ("nonempty", hooks_rel, hcnt) if hcnt > 0 else ("empty", hooks_rel, 0)

def select_effective_plugin(codex_root, plugins_tbl, name, prefer_problem=False):
    """returns (installed_any, latest_installed, enabled_chosen, state, detail, hook_count)"""
    cands = list_cached_plugins(codex_root, name)
    if not cands:
        return False, None, None, "none", "not-installed", 0
    latest_installed = max(cands, key=lambda c: (c["semver"], c["marketplace"]))
    enabled_mps = enabled_marketplaces_for(plugins_tbl, name)
    enabled_cands = [c for c in cands if c["marketplace"] in enabled_mps]
    if not enabled_cands:
        return True, latest_installed, None, "none", "not-enabled", 0
    # まず各 marketplace ごとに最新 SemVer の 1 件を代表として選ぶ
    by_mp = {}
    for c in enabled_cands:
        mp = c["marketplace"]
        if mp not in by_mp or c["semver"] > by_mp[mp]["semver"]:
            by_mp[mp] = c
    # 異なる marketplace 間に有効な代表が複数ある場合のみ prefer_problem を適用する
    annotated = []
    for c in by_mp.values():
        st, det, hcnt = plugin_hooks_state(c)
        if prefer_problem:
            rank = 2 if st in ("nonempty", "invalid") else 1 if st == "empty" else 0
        else:
            rank = 0
        annotated.append((rank, c["semver"], c["marketplace"], c, st, det, hcnt))
    annotated.sort(key=lambda x: (x[0], x[1], x[2]))
    _, _, _, chosen, st, det, hcnt = annotated[-1]
    return True, latest_installed, chosen, st, det, hcnt

def hooks_approved(hooks_state_tbl, plugin_name, marketplace=None, expected_count=1):
    if not isinstance(hooks_state_tbl, dict):
        return False, "no-hooks-state"
    matched = []
    for k, v in hooks_state_tbl.items():
        if not isinstance(v, dict):
            continue
        if marketplace:
            if k.startswith(f"plugin:{plugin_name}@{marketplace}:"):
                matched.append((k, v))
        else:
            if k.startswith(f"plugin:{plugin_name}@") and ':' in k[len(f"plugin:{plugin_name}@"):]:
                matched.append((k, v))
    if not matched:
        return False, "no-approval-entry"
    for k, v in sorted(matched, key=lambda x: x[0]):
        if v.get('enabled', True) is False or v.get('trusted') is False:
            return False, f"disabled-or-untrusted:{k}"
        h = v.get('trusted_content_hash') or v.get('trusted_hash')
        if not (isinstance(h, str) and len(h.strip()) > 0):
            return False, f"missing-trusted-hash:{k}"
    if expected_count > 0 and len(matched) < expected_count:
        return False, f"insufficient-approval-entries:{len(matched)}/{expected_count}"
    return True, f"approved-entries:{len(matched)}"

plugins_tbl, hooks_state_tbl, config_err = parse_config_toml(os.path.join(codex_dir, 'config.toml'))

if config_err:
    result = {
        "status": "incompatible",
        "message": f"Codex config.toml を解析できません（{config_err}）。",
        "remediation": "config.toml の構文エラーを修正してから再実行してください。",
        "details": {"codexHome": codex_dir, "configError": config_err},
    }
    if out_json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(f"⚠️ status={result['status']}")
        print(f"  {result['message']}")
        print(f"  次の一手: {result['remediation']}")
    sys.exit(1)

tk_installed, tk_latest, tk, tk_state, tk_hooks_detail, tk_hook_count = select_effective_plugin(codex_dir, plugins_tbl, 'ff-dev-toolkit', prefer_problem=True)
hk_installed, hk_latest, hk, hk_state, hk_hooks_detail, hk_hook_count = select_effective_plugin(codex_dir, plugins_tbl, 'ff-dev-hooks', prefer_problem=False)

tk_enabled = tk is not None
hk_enabled = hk is not None
tk_nonempty = tk_state == "nonempty"
hk_nonempty = hk_state == "nonempty"

tk_disp = tk if tk is not None else tk_latest
hk_disp = hk if hk is not None else hk_latest

status = "ok"
message = ""
remediation = ""
details = {
    "codexHome": codex_dir,
    "toolkit": {
        "installed": tk_installed,
        "enabled": tk_enabled,
        "version": tk_disp["version"] if tk_disp else None,
        "marketplace": tk_disp["marketplace"] if tk_disp else None,
        "hooksState": tk_state,
        "hooksNonEmpty": tk_nonempty,
        "hooksCount": tk_hook_count,
        "hooksDetail": tk_hooks_detail,
    },
    "hooksPlugin": {
        "installed": hk_installed,
        "enabled": hk_enabled,
        "version": hk_disp["version"] if hk_disp else None,
        "marketplace": hk_disp["marketplace"] if hk_disp else None,
        "hooksState": hk_state,
        "hooksNonEmpty": hk_nonempty,
        "hooksCount": hk_hook_count,
        "hooksDetail": hk_hooks_detail,
    },
}

if not tk_enabled and not hk_enabled:
    status = "not-installed"
    message = "ff-dev-toolkit と ff-dev-hooks のどちらも Codex で有効化されていません。"
    remediation = "codex plugin marketplace add feel-flow/ff-dev-toolkit && codex plugin add ff-dev-toolkit@ff-dev-toolkit && codex plugin add ff-dev-hooks@ff-dev-toolkit を実行してください。"
elif tk_enabled and hk_enabled and tk_state == "nonempty":
    status = "double-registered"
    message = f"旧版 ff-dev-toolkit（{tk['version']} / {tk_hooks_detail}）と ff-dev-hooks（{hk['version']}）が併用され、フックが二重登録されています。"
    remediation = "ff-dev-toolkit を分離対応版（空 hooks.codex.json）へ更新するか、切り戻す場合は `codex plugin remove ff-dev-hooks@<marketplace>` で ff-dev-hooks を外してください。"
elif tk_enabled and tk_state == "invalid":
    status = "incompatible"
    message = f"ff-dev-toolkit（{tk['version']}）の manifest または hooks 定義が不正です（{tk_hooks_detail}）。"
    remediation = "ff-dev-toolkit を再インストールして破損を解消してください。"
elif tk_enabled and not hk_enabled:
    if tk_state == "nonempty":
        status = "legacy-ok"
        message = f"分離前の旧 ff-dev-toolkit（{tk['version']}）単独構成です（切り戻し完了または移行前）。"
        remediation = "本体更新時の再承認を減らすには、ff-dev-toolkit を更新して `codex plugin add ff-dev-hooks@<marketplace>` を追加してください。"
    else:
        status = "missing-hooks-plugin"
        mp = tk["marketplace"] or "ff-dev-toolkit"
        message = f"分離対応版 ff-dev-toolkit（{tk['version']}）が有効ですが、ff-dev-hooks が未導入または無効のためガードと振り返りフックが動作しません。"
        remediation = f"`codex plugin add ff-dev-hooks@{mp}` を実行し、Codex を再起動して初回フック承認を完了してください。"
elif hk_enabled:
    if hk_state != "nonempty":
        status = "incompatible"
        message = f"ff-dev-hooks（{hk['version']}）のフック定義が無効・空・欠落しています（{hk_state} / {hk_hooks_detail}）。"
        remediation = "ff-dev-hooks を再インストールしてフック定義を復旧してください。"
    else:
        compat_path = os.path.join(hk["path"], "compat.json")
        compat, cerr = load_json(compat_path)
        if cerr or not isinstance(compat, dict):
            status = "incompatible"
            message = f"ff-dev-hooks/compat.json を読めません: {cerr}"
            remediation = "ff-dev-hooks を再インストールし、compat.json の破損を解消してください。"
        else:
            cmin = parse_semver(compat.get("compatibleToolkitMin"))
            cmax = parse_semver(compat.get("compatibleToolkitMaxExclusive"))
            tver = parse_semver(tk["version"]) if tk_enabled else None
            if not tk_enabled:
                status = "incompatible"
                message = "ff-dev-hooks が有効ですが、本体 ff-dev-toolkit が未導入または無効です。"
                mp = hk["marketplace"] or "ff-dev-toolkit"
                remediation = f"`codex plugin add ff-dev-toolkit@{mp}` を実行して互換版を導入してください。"
            elif cmin is None or cmax is None or tver is None or not (cmin <= tver < cmax):
                status = "incompatible"
                message = f"ff-dev-toolkit {tk['version']} は ff-dev-hooks {hk['version']} の互換範囲（>={compat.get('compatibleToolkitMin')}, <{compat.get('compatibleToolkitMaxExclusive')}）外です。"
                remediation = "ff-dev-toolkit と ff-dev-hooks を互換版の組み合わせへ更新するか、ff-dev-hooks を外して旧版へ切り戻してください。"
            else:
                approved, areason = hooks_approved(hooks_state_tbl, "ff-dev-hooks", hk["marketplace"], hk_hook_count)
                details["approval"] = {"approved": approved, "detail": areason}
                if not approved:
                    status = "unapproved"
                    message = f"ff-dev-hooks（{hk['version']}）の承認記録が確認できません（{areason}）。承認されるまでフックは実行されません。"
                    remediation = "Codex CLI を起動し、標準のフック承認プロンプトで内容を確認して承認してください（承認記録の自動書き換えや信頼チェックの無効化は行わないでください）。"
                else:
                    status = "ok"
                    message = f"ff-dev-toolkit（{tk['version']}・空 hooks.codex.json）と ff-dev-hooks（{hk['version']}・承認記録あり）が正しく構成されています。"
                    remediation = "対応不要です。"

result = {
    "status": status,
    "message": message,
    "remediation": remediation,
    "details": details,
}

if out_json:
    print(json.dumps(result, ensure_ascii=False, indent=2))
else:
    icon = "✓" if status in ("ok", "legacy-ok") else "⚠️"
    print(f"{icon} status={status}")
    print(f"  {message}")
    print(f"  次の一手: {remediation}")

sys.exit(0 if status in ("ok", "legacy-ok") else 1)
PY
