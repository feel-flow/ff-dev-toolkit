#!/usr/bin/env bash
#
# tests/shellcheck-part2: tracked shell スクリプトの静的検査ゲートの区画 2（Issue `#3314`）。
#
# 時間予算に収めるため、tests/shellcheck の横断走査を 2 本に分けた片割れ。設計（重大度・検査対象・
# 検出力 fixture・分割）の説明は tests/shellcheck/verify.sh のヘッダ、走査の本体は
# tests/shellcheck/scan.sh にあり、ここは区画番号だけを決める。
#
# run-all-required: yes — 黙って skip すると、区画 2 の対象の構文エラーと抑制ディレクティブのパース不能を見る検査が消える
# 空振り検出: 走査と割り当ての変異 10 種（`-x` を外す・もう片方の suite を消す / 実行ビットを落とす / 区画番号を重ねる・全件を区画 1 へ入れる・割り当てを 1 件落とす・区画 2 の番号を変える・tracked な対象を作業ツリーから消す・SC_PART を範囲外にする・依存の宣言を食い違わせる）が、残っている側の suite をすべて rc=1 にする。無変異は両 suite とも 12 件 pass（2026-12-22 Linux / bash / shellcheck 0.11.0。横断走査だけ stub に差し替えて計測）
# 空振り検出: source の追跡の検査（Issue `#3365`）は、`-x` を外す変異が 0.11.0・0.10.0・0.9.0 のどれでも両 suite を rc=1（2 件赤）にする。SC1091 の針の番号をずらす変異は「追跡の有無を見分けられない」で、0.9.0 / 0.10.0 を受ける版の一覧から外す変異は「確認していない版」と 0.11.0 の入れ方の名指しで赤。無変異は 3 つの版とも 13 件 pass（2026-12-24 実測。0.11.0 は macOS / Bash 3.2、0.10.0 と 0.9.0 は Debian のコンテナ。横断走査の対象だけを 2 件に絞った隔離コピーで計測）
# 空振り検出: 利用者の設定（`SHELLCHECK_OPTS=-x`、`.shellcheckrc` の `disable=SC1091,SC2218` / `external-sources=true`）がある回も 13 件 pass。`--norc` か `unset SHELLCHECK_OPTS` を外す変異は、それぞれの設定の下で両 suite を「追跡の有無を見分けられない」で rc=1 にする（2026-12-24 macOS / Bash 3.2 / 0.11.0 で実測。同じ隔離コピー）
#
# 変更ベースの部分ゲートで 2 本が必ず揃って選ばれるよう、下の run-all-depends は 2 本の verify.sh で同じにする
# （片方だけが選ばれると、もう片方の区画が無検査のまま緑になる。食い違いは scan.sh が赤にする）。
# run-all-depends: /plugins/*/tests/*/verify.sh /plugins/*/tests/run-all.sh /plugins/*/tests/lib/mbcs-guard.sh
# run-all-depends: tests/shellcheck/ tests/shellcheck-part2/
# run-all-indirect: /**.sh
#
# 使い方: bash plugins/ff-dev-toolkit/tests/shellcheck-part2/verify.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"

if ! command -v shellcheck >/dev/null 2>&1; then
  echo "○ skip: shellcheck が PATH に無いため shell スクリプトの静的検査をスキップ（検査は1件も実行されていません。brew install shellcheck / apt install shellcheck で有効化）"
  exit 0
fi

# shellcheck disable=SC2034 # scan.sh が読む
SC_PART=2
# shellcheck source=../shellcheck/scan.sh
. "$SCRIPT_DIR/../shellcheck/scan.sh"
