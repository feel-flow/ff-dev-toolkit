#!/usr/bin/env bash

# stdin は **上限付きで**読み切ってから ASDD ゲートへ入る（契約 (c)。正本は
# hooks/asdd-hook-gate.sh）。ゲートの早期終了は exit 0 なので、ゲートを先に置くと
# 「読まずに exit 0」する経路ができ、書き手（ホスト）が EPIPE / SIGPIPE を受ける
# （パイプバッファ 65536 バイト超で実測）。SessionStart の実ペイロードは今は小さいが、
# 免除は denylist であり後から足す hook を無審査で通すので、読み切る側で揃える。
#
# 上限を付けるのは、**閉じない stdin（対話端末・パイプを開いたまま書かないホスト）で
# 無限に待たないため**。無上限の `read -d ''` は EOF が来るまで戻らず、実測では
# 3 本とも 6 秒経っても戻らなかった（上限付きなら 0.1 秒台で抜ける）。上限は本 hook の
# 登録 timeout（hooks.json: 120 秒）より十分小さい値に置く — 上限が timeout を
# 超えるとホストの kill が先に来て、その kill が drain の防いでいる EPIPE を渡す。
#
# `cat` を使わないのは、PATH が空・壊れた環境で command not found となり
# stdin 未読のまま exit 0 する経路がそこから開くため。
FF_STDIN_BOUND_SECONDS=2
input=""
IFS= read -r -t "$FF_STDIN_BOUND_SECONDS" -d '' input || true

# ASDD 2.0: disabled optional hooks do not prompt, block, or mutate.
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
asdd_hook_enabled hooks || exit 0
# auto-update-marketplace.sh — 登録済みマーケットプレイスの自動更新（Issue #856）
#
# サードパーティマーケットプレイスのプラグインは、クライアント既定では自動更新
# されない（既定 autoUpdate 有効は公式マーケットプレイスのみ）。
# 実測として導入メンバーの環境で約 6 週間古いまま放置された事例があるため、
# プラグイン自身に SessionStart hook を同梱し、セッション起動時にマーケット
# プレイスの更新（+ 本体更新の best-effort）を自動実行する。一度この版へ更新
# すれば、以降は各ユーザーの autoUpdate 設定に依存せず最新へ追従する。
#
# 設計:
#   - fail-silent 全体: claude CLI 不在・オフライン・権限異常でもセッション起動を
#     一切妨げない（すべての失敗を握って exit 0。安全ゲートではなく利便 hook）
#   - hooks.json 側で async 実行（起動をブロックしない）。反映は次回セッション
#     起動時（Claude Code の仕様。restart required）
#   - マーケットプレイス更新は**引数なし**＝利用者が登録している全マーケット
#     プレイスを更新する。登録名が導入経路で異なるうえ、名前のハードコードは
#     配布物に開発元の識別子を埋め込むことになるため、名前には依存しない
#     （本プラグイン以外の登録マーケットプレイスも更新される副作用を含む —
#     README に明記）
#   - プラグイン本体更新（claude plugin update）: 導入済みの `ff-dev-toolkit@<marketplace>`
#     に現れる marketplace 名の集合を算出し、`ff-dev-toolkit` 自身を優先して先に更新した
#     あと、同じマーケットプレイスに属する他の導入済みプラグインをそれぞれの scope で
#     重複なく更新する（別のマーケットプレイス・claude.ai 同期 `scope=synced` / `@synced`・
#     ビルトイン `@builtin` は対象外）。登録 ID と scope は `claude plugin list --json` から
#     解決する（jq 不在時または JSON 解決不能時は plain 出力から同じマーケットプレイスの
#     登録 ID をすべて拾い、既定 scope=user へ fallback — user 以外の導入は jq がある
#     環境でのみ追従できる既知の限界）。非 TTY では `-y` が必須（無いと常に失敗する —
#     CLI ヘルプで実測）
#   - 頻度制御 + 並行排他: 日付付きゲートファイルを noclobber の atomic create
#     で取り、取れなければ（同日実行済み / 並行セッションが先行 / 書き込み
#     不能）黙って exit 0。check-then-act の非アトミック競合と、書き込み不能
#     環境での毎セッション再試行の両方を 1 つのゲートで防ぐ
#
# 無効化: 環境変数 FF_DEV_TOOLKIT_SKIP=auto-update（鍵の名簿は scripts/lib/l4-declarations.tsv）。
#   撤去した旧名が環境に残っていれば、値に依らず（0 でも）止める（名簿の legacy_value_rule=retired-stop。
#   旧名で止めていた自動更新を黙って動かし始めない。案内は SessionStart の hooks/check-update.sh が出す）
# ゲートの上書き（テスト用）: FF_DEV_TOOLKIT_AUTO_UPDATE_STAMP=<base path>

# L4 宣言（ADR-087）。lib を読めない配置では止めない側（自動更新は効いたまま）に倒し、stderr も汚さない
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'auto-update' 'retired-stop'; then exit 0; fi
if [ "${FF_DEV_TOOLKIT_AGY_HOOK_EVENT:-}" = "SessionStart" ]; then
  if [ -r "${BASH_SOURCE[0]%/*}/../scripts/antigravity/auto-update.sh" ]; then
    (
      unset FF_DEV_TOOLKIT_AGY_HOOK_EVENT || true
      bash "${BASH_SOURCE[0]%/*}/../scripts/antigravity/auto-update.sh" --hook
    ) >/dev/null 2>&1 || true
  fi
  exit 0
fi
command -v claude >/dev/null 2>&1 || exit 0

stamp="${FF_DEV_TOOLKIT_AUTO_UPDATE_STAMP:-$HOME/.claude/.ff-dev-toolkit-auto-update-stamp}"
today="$(date +%Y-%m-%d 2>/dev/null)" || exit 0
gate="${stamp}.${today}"
mkdir -p "$(dirname "$gate")" 2>/dev/null || exit 0
# atomic create（noclobber）。既存 = 同日実行済み or 並行セッションが先行。
# リダイレクト失敗の診断はシェルが出すため、ブロックごと stderr を捨てる
{ ( set -o noclobber; : > "$gate" ) ; } 2>/dev/null || exit 0
# 前日以前のゲートを掃除（best-effort。glob 不一致は nullglob 無しでも -e で弾く）
for old in "${stamp}".*; do
  [ -e "$old" ] || continue
  [ "$old" = "$gate" ] || rm -f "$old" 2>/dev/null || true
done

claude plugin marketplace update </dev/null >/dev/null 2>&1 || true

updated_any=0
if command -v jq >/dev/null 2>&1; then
  pairs="$(claude plugin list --json </dev/null 2>/dev/null \
    | jq -r '
        if type == "array" then
          ([ .[]
             | select(
                 type == "object"
                 and (.id? | type) == "string"
                 and (.id | startswith("ff-dev-toolkit@"))
                 and (.scope? != "synced")
                 and (.scope? != "builtin")
               )
             | .id | split("@")
             | select(
                 length == 2
                 and (.[1] | test("\\A[A-Za-z0-9._-]+\\z"))
                 and (.[1] != "synced")
                 and (.[1] != "builtin")
               )
             | .[1]
           ] | unique) as $mps
          | if ($mps | length) == 0 then empty
            else
              ([ .[]
                 | select(
                     type == "object"
                     and (.id? | type) == "string"
                     and (.scope? != "synced")
                     and (.scope? != "builtin")
                   )
                 | (.id | split("@")) as $parts
                 | select(
                     ($parts | length) == 2
                     and ($parts[0] | test("\\A[A-Za-z0-9_][A-Za-z0-9._-]*\\z"))
                     and ($parts[1] | test("\\A[A-Za-z0-9._-]+\\z"))
                     and ($parts[1] != "synced")
                     and ($parts[1] != "builtin")
                     and ($mps | index($parts[1]) != null)
                   )
                 | (if (.scope? | type) == "string" and (.scope | test("\\A[A-Za-z0-9_][A-Za-z0-9._-]*\\z")) then .scope else "user" end) as $scope
                 | { self: ($parts[0] == "ff-dev-toolkit"), line: "\(.id) \($scope)" }
               ]) as $items
              | ([ ($items[] | select(.self) | .line), ($items[] | select(.self | not) | .line) ]
                 | reduce .[] as $line ({seen: {}, out: []}; if .seen[$line] then . else .seen[$line] = true | .out += [$line] end)
                 | .out[])
            end
        else empty end
      ' 2>/dev/null)" || pairs=""
  pairs="${pairs//$'\r'/}"  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
  if [ -n "$pairs" ]; then
    while IFS=' ' read -r id scope; do
      [ -n "$id" ] || continue
      claude plugin update -y --scope "${scope:-user}" "$id" </dev/null >/dev/null 2>&1 || true
      updated_any=1
    done <<FF_PAIRS
$pairs
FF_PAIRS
  fi
fi
if [ "$updated_any" -eq 0 ]; then
  # jq 不在 or JSON 解決不能の fallback: plain 出力から ff-dev-toolkit と同じ
  # マーケットプレイスの登録 ID をすべて拾う（ff-dev-toolkit 優先・scope は既定 user）
  ids="$(claude plugin list </dev/null 2>/dev/null | LC_ALL=C awk '
    { sub(/\r$/, "") }
    /^[[:space:]]*(Synced from claude\.ai|Built-in plugins):/ { in_non_installed = 1; next }
    /^[[:space:]]*Installed plugins:/ { in_non_installed = 0; next }
    in_non_installed { next }
    {
      if (NF == 0) next
      if ($1 == "❯" || $1 == "-" || $1 == "*" || $1 == ">" || $1 == "•") {
        if (NF < 2) next
        tok = $2
      } else {
        tok = $1
      }
      gsub(/^["\047([,;]+|[]"\047),;:]+$/, "", tok)
      if (tok ~ /^[A-Za-z0-9_][A-Za-z0-9._-]*@[A-Za-z0-9._-]+$/) {
        n = split(tok, parts, "@")
        if (n == 2 && parts[2] != "synced" && parts[2] != "builtin") {
          cands[++nc] = tok
          cand_mp[nc] = parts[2]
          if (parts[1] == "ff-dev-toolkit") {
            cand_self[nc] = 1
            mps[parts[2]] = 1
          }
        }
      }
    }
    END {
      for (pass = 1; pass <= 2; pass++) {
        for (i = 1; i <= nc; i++) {
          is_self = (i in cand_self) ? 1 : 0
          if ((pass == 1 && !is_self) || (pass == 2 && is_self)) continue
          tok = cands[i]
          if ((cand_mp[i] in mps) && !(tok in seen)) {
            seen[tok] = 1
            print tok
          }
        }
      }
    }
  ' 2>/dev/null)" || ids=""
  ids="${ids//$'\r'/}"
  if [ -n "$ids" ]; then
    while IFS= read -r id; do
      [ -n "$id" ] || continue
      claude plugin update -y "$id" </dev/null >/dev/null 2>&1 || true
    done <<AUTO_UPDATE_IDS
$ids
AUTO_UPDATE_IDS
  fi
fi

exit 0
