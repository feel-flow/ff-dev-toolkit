#!/usr/bin/env bash
#
# tests/shellcheck: tracked shell スクリプトの静的検査ゲート（Issue #530）。
#
# 注意: 行頭を `# shellcheck …` で始めないこと。散文のつもりでもディレクティブとして
# 解釈され、このファイルの静的検査が丸ごと止まる（本 suite が自分自身で実測した）。
#
# 背景: 本リポジトリの成果物は大半が bash（tests/*/verify.sh・scripts/・hooks/）だが、
# 静的検査を起動するゲートも hook も CI も無かった。そのため**抑制ディレクティブの
# 構文エラー**が誰にも気付かれず入る。`# shellcheck disable=SCxxxx -- 理由` は
# ディレクティブとして解釈されて SC1073/SC1072 になり、**そのファイルの静的検査が
# 丸ごと止まる**。見た目は「抑制コメントを書いた」正しい形なのでレビューでも読み飛ばされ、
# PR #524 では実際に 2 巡のレビューを通過した。同型は行頭が `# shellcheck …` の
# **散文コメント**でも起きる（本 PR で tests/lib/mbcs-guard.sh:19 を実測・修正）。
#
# ## 重大度の線引き（AC-3）
#
# 本ゲートが赤にするのは **error のみ**。warning 以下は「今は見ていない」。
#
#   - error（採用）: 構文エラーとディレクティブのパース不能（SC1072/SC1073）が入る。
#     これらは「検査が静かに止まる」形なので、ゲートが無いと永久に気付けない。
#     実測: 本 PR 時点の tracked shell スクリプトは 1 件（上記 mbcs-guard.sh）だけで、
#     それを直せば 0 件になる。抑制（disable）は 1 件も足していない。
#   - warning 以下（不採用・段階導入）: 上記 1 件を直したあとの対象集合で実測 59 件
#     （SC2034×29 / SC2115×12 / SC2154×10 / SC1090×5 / SC2318・SC2188・SC2155 各 1）。
#     うち SC2034「appears unused」は source 前提の共有ライブラリで**正しいコードを
#     赤にする**構造的誤検出で、[ACE-160-3] が「既定で赤いゲートは赤を無視する運用を
#     生む」として一度ゲート化を見送っている。線を error に引くのはその判断と整合する。
#     warning 以下へ広げるなら、既存 59 件の解消を先に行い、本ヘッダの数字ごと更新すること。
#
# [ACE-160-3]: docs/08-knowledge/playbook/tooling.md#ace-160-3
#
# ## 検査対象（scope）
#
#   tracked な `*.sh` ∪ tracked な**実行ビット付き**ファイルのうち先頭行が
#   sh 系 shebang のもの（symlink は除外）。実測（本 PR 時点）: 前者 202 件、後者 10 件
#   （tests/*/fixtures/bin/* や tests/*/fixtures/gh-stub/gh 等のコマンド stub）。
#   件数は毎回実体から数え、サマリーへ出す。
#   実行ビットを見るのは、この suite の fixtures/*.bash（shebang を持つが実行しない
#   検出力 fixture・意図的に mode 644）を横断走査から外すため。fixture には**拡張子 .sh を
#   使わない**こと — `*.sh` は実行ビットを見るより先に対象集合へ入る。逆に言えば
#   **実行ビットの無い非 .sh のシェルスクリプトは対象外**で、実測 0 件。
#   fixtures が対象集合に入っていないことは scan.sh が固定する。
#
# ## 2 本の suite への分割（Issue `#3314`）
#
#   横断走査の CPU 時間が時間予算の上限を超えたので、対象集合を 2 区画に分け、本 suite（区画 1）と
#   tests/shellcheck-part2（区画 2）が 1 区画ずつ走査する。走査の本体は同じディレクトリの scan.sh
#   1 本で、2 本の verify.sh は区画番号だけが違う。割り当ての規則と、どの対象もちょうど 1 区画に
#   入ることの検査は scan.sh が持つ。片方だけを回しても全体を見たことにはならない。
#
# ## 抑制の不可能性（設計上の重要な性質）
#
# SC1072/SC1073 は**ファイル内から抑制できない**（`# shellcheck disable=SC1072,SC1073`
# を書いても発火する。0.11.0 で実測）。ディレクティブのパース段階のエラーだからで、
# よって「ゲートを入れたのに抑制で黙らせる」経路は存在しない。この性質があるため、
# disable 一覧に SC107x が現れないことを見張る追加ゲートは不要。
#
# ## 検出力（AC-1 / AC-5）
#
# 実ツリーが緑である限り、横断走査だけでは「何を検出できるか」が分からない。
# fixtures/bad-directive.bash（Issue の実例と同形）を毎回 shellcheck へ通し、
# **ファイル名と行番号を名指しして赤くなる**ことを常設で実測する。期待行番号は
# fixture から導出するので、fixture を編集しても期待値が腐らない。
# 対で fixtures/good-directive.bash（正しい形のディレクティブ + error 未満の指摘）を
# 置き、error では緑・warning では非空であることを固定する（[ACE-725-1]。緑が
# 「中身が無いから」ではなく「線引きどおり」であることの実証）。
# fixture 走査も横断走査も **scan.sh の sc_scan() 1 本**・同じ重大度定数（GATE_SEVERITY）を通す
# （[ACE-717-1]。例外は、`-x` を外した対照を取る 1 回だけ）。呼び出しを別実装へ分けると、横断走査側にだけ除外オプションを足す変異が
# 検出力 fixture をすり抜ける（sc_scan は追加引数を素通しするので、呼び出し行ごとに
# オプションを足す余地までは塞いでいない。塞いでいるのは実装と重大度の分岐）。
#
# 対の `-selftest` suite は**置かない**。検出力 fixture は本 suite の実行のたびに走るので
# 効き目を毎回実測できる（docs-scan-mirror が golden 一致で同じ判断をしている）。加えて
# 対を持つ `-selftest` は**既定（高速モード）で除外される**ので（ADR-034）、検出力をそちらへ
# 移すと日常の実行から丸ごと消える。in-suite なら既定でも全件実行でも走る。
#
# [ACE-725-1]: docs/08-knowledge/playbook/testing.md#ace-725-1
# [ACE-717-1]: docs/08-knowledge/playbook/testing.md#ace-717-1
#
# ## 動作を確認した shellcheck
#
# **0.11.0・0.10.0・0.9.0 で、対象を絞らない横断走査まで green を実測**（0.11.0 は macOS、0.10.0 と 0.9.0 は
# Debian のコンテナ。所要時間は 0.11.0 での測定。変異の実測は区画 2 のヘッダ）。0.9.0（Ubuntu 24.04 の
# apt の版）と 0.10.0 は、source 先の定義との前後関係（ファイルをまたぐ SC2218）を見ない。この 2 つの版に
# 限って版の違いとして受け、見ない指摘を 1 行出す。それ以外の版で出なければ「確認していない版」と名指し、
# 0.11.0 の入れ方を出して赤にする（Issue `#3365`）。要求する機能は `--norc` / `--severity` / `--format=gcc` / `-x` で、
# これらを解さない古い版では rc が 0/1 の外に出て「検査が成立していない」として**赤**になる。
#
# 一時領域・ネットワーク・課金は不要。shellcheck が PATH に無ければ丸ごと ○ skip
# （run-all では REQUIRED_SUITES に載っているので明示許可が要る）。
# 所要の実測は docs/04-quality/TESTING.md の「shell スクリプトの静的検査ゲート」節。
#
# 本ファイルは**実行ビットを立てておくこと**（mode 100755）。run-all.sh は `[[ ! -x ]]` を
# hard gate として NOT_RUN に数え、FF_RUN_ALL_ALLOW_SKIP でも救済されずに全体が非 0 になる。
#
# 変更ベースの部分ゲートで 2 本が必ず揃って選ばれるよう、下の run-all-depends は 2 本の verify.sh で同じにする
# （片方だけが選ばれると、もう片方の区画が無検査のまま緑になる。食い違いは scan.sh が赤にする）。
# run-all-depends: /plugins/*/tests/*/verify.sh /plugins/*/tests/run-all.sh /plugins/*/tests/lib/mbcs-guard.sh
# run-all-depends: tests/shellcheck/ tests/shellcheck-part2/
# run-all-indirect: /**.sh
# run-all-not-depends: /docs/08-knowledge/playbook/tooling.md 線引きの根拠への言及で、内容は読まない
# run-all-not-depends: /docs/08-knowledge/playbook/testing.md 設計判断の根拠への言及で、内容は読まない
# run-all-not-depends: /docs/04-quality/TESTING.md 所要の実測の置き場への言及で、内容は読まない
#
# 使い方: bash plugins/ff-dev-toolkit/tests/shellcheck/verify.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"

if ! command -v shellcheck >/dev/null 2>&1; then
  echo "○ skip: shellcheck が PATH に無いため shell スクリプトの静的検査をスキップ（検査は1件も実行されていません。brew install shellcheck / apt install shellcheck で有効化）"
  exit 0
fi

# shellcheck disable=SC2034 # scan.sh が読む
SC_PART=1
# shellcheck source=scan.sh
. "$SCRIPT_DIR/scan.sh"
