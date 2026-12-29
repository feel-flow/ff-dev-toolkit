#!/usr/bin/env bash
# 変異検出: 検査9bの前提・契約変更の新3針は、実containsと3呼出しの抜粋で正常3/0、行削除は1/2、倍率・巡数・入口・条件・実測比への差替えの各単独変異は2/1でexit 1（2026-10-22。全driver構文検査0）。実suiteは326/0・既存部分skip2件。
# 空振り検出: 同じ新3針へ不在・読取不能・同名空・同名旧本文を与えると各0/3・exit 1（2026-10-22）。旧本文は全3針の一致集合0、行削除も該当行0で赤。新3針は無条件呼出しで、空の対象を走査省略へ倒さない。
# 空振り検出: 抽出先 scripts/lib/finish-precheck.sh を空にすると323/0から322/1となり、--issue-metrics の呼び出しの針が赤になる（2026-10-22 実測。既存 partial skip2件は別枠）。
#
# 空振り検出: 並列規定を空・旧文言へ戻すと壁時計と総人時の検査が赤。換算基準の句だけを消す変異も赤（2026-10-17 実測）。
# 空振り検出: 配備の行の照合手順の作業ディレクトリを /tmp 直書きへ戻すと実行前の検査と effort.md の否定検査が赤（328/2）、乱数名（mktemp -d）へ変えると保存先の検査が赤（334/1）、mkdir の失敗を exit 2 へ戻すと 334/1、cygpath の分岐を外すと 333/2、cygpath の失敗を見ない形にすると 334/1。close-issue の 5b の送信を /tmp 直書きへ戻す・5b の cygpath 分岐を外す・5b の導出を外すと各 334/1、手順 6 の導出を外して 5b の W をあてにすると 332/3（導出と cygpath の件数・単独実行）、手順 6 を単引用符の /tmp 直書きへ戻すと 333/2。正常は 335/0・既存 skip 2 件（2026-10-25 WSL 実測）。
# 変異検出: effort-report.sh の加算予定について、乖離率の分母から加算予定を外す・加算行を last-wins で読む・加算行を単位宣言どおりに正規化しない（旧 d の ×8 と単位の食い違いの判定を外す）・読めない加算行を 0 として足す・値の後ろの照合を外す（`+3.0h + 4.0h` を先頭の値だけで読む）・加算行に似ているのに読めない行（字下げ・全角コロン・ブロックの外・`*` の箇条）を覚えない、の 6 変異がそれぞれ 検査 4i で赤になる（mutation/mut-added-*.py。run-mutations.sh は 53 / 見逃し 0。2026-11-25 WSL 実測）。
# 空振り検出: 検査 4i（加算予定）は、effort.md から書式の行を消すと 1 件、estimation.md の書式を + なしの別形へ変えると 2 件（書式の不足と別形の混入）、両文書の式を `実績 ÷ 予定` へ戻すと 2 件、後付けにしない規則と部分 PR の経路の行を消すと 3 件、補正元で見積もった Issue の書き戻しを消すと 2 件、fixtures/planned-added.json を同名の空配列にすると 21 件が赤になり、fixture を消すと検査対象の確認で exit 1 になる。正常は 535/0・skip 0（2026-11-25 WSL 実測。14j は負荷の高い回に単発で赤になることがあり、この検査とは別）。
# effort-contract: 工数 KPI 計測基盤（Issue #1136）の契約検査。
#
# 守っている事故:
#   1. 契約の複製ドリフト — ff-effort ブロックのマーカーとフィールド名は【4 箇所】に
#      複製されている: create-issue（書く側）/ close-issue（書き戻す側）/
#      effort-report.sh（読む側）/ check-issue-body-diff.sh（境界を判定する側）。
#      1 箇所だけ変えると、集計はエラーにならず **静かに 0 件へ落ちる**。共有ファイルへ
#      切り出さないのは issue-label-contract と同じ理由で、必須手順は消費地点で読まれる
#      必要があるため。ドリフト対策は共有ではなく照合で行う。
#   2. 安全ゲートの緩和のしすぎ — close-issue の本文更新は「チェックボックスのみ」から
#      「チェックボックス + ff-effort ブロック」へ条件を緩めた。緩めた述語が
#      マーカー外の編集まで通さないことを behavioral に固定する（本 suite で最重要）。
#   3. 片側記録によるバイアス — 乖離の記録が過小側だけになると、補正が「バッファを
#      積む」方向へ一方向に偏り、今度は系統的な過大見積もりになる。3 帯すべてに
#      記録先があることを検査する。
#   4. 参照経路の欠落 — 3 層に貯めても読み取り経路が無ければ「記録するだけで参照
#      されない層」になる。create-issue に 3 経路が揃っていることを検査する（3 経路は
#      工数の目安表と一緒に references/estimation.md へ切り出してあり、そちらを見る）。
#   5. 抽象度の発散 — estimation カテゴリのエントリに固有名が混ざると、次の類似
#      ケースが「新しい知見」に見えて件数が発散する（Issue #1135 の先行実験）。
#   6. 単位の静かな混入 — 単位を人日（d）から人時（h）へ移した。旧ブロック（effort_unit 行が
#      無い d 値）は ×8 で正規化して同じ母集団へ入れ、宣言と食い違う値は unit_mismatch として
#      件数で出す。正規化が抜けると旧 83 件が 1/8 の重みで混ざり、除外が抜けると単位違いが
#      黙って合流する（検査 4f）。
#   7. 実測の記録経路 — wall-clock / 指示読み込みバイトの hook（hooks/record-effort-wallclock.sh /
#      hooks/record-instruction-bytes.sh）と、その読み手（effort-report.sh --issue-metrics）。
#      記録できない環境で 0 を出さず (unmeasured) を出すこと（検査 13 / 14）。
#
# 変異検出: effort-report.sh の as_hours() の `v * 8` を `v` にすると（旧 d ブロックの正規化を外す）検査 4 の human_planned_total=192.0 / compression_denominator=50.4 と 検査 4f の human_planned_total=44.0 / ai_actual_total=13.5 が赤になる（mutation/mut-unit-normalize.py）。
# 変異検出: effort-report.sh の as_hours() から `if (unit == "h") return -3` を外す（effort_unit: h のブロックの d 値を ×8 で黙って合流させる）と 検査 4f の population=5 / excluded_unit_mismatch=2 / 列挙 303,304 が赤になる（mutation/mut-unit-mismatch.py）。
# 変異検出: effort-report.sh の as_hours() から `if (unit != "h") return -3` を外す（宣言の無いブロックの h 値を受理する）と 検査 4 の excluded_unit_mismatch=1 / population=6 と 検査 4f の excluded_unit_mismatch=2 が赤になる（mutation/mut-unit.py）。
# 変異検出: effort-report.sh の --issue-metrics がゲート分の記録不在を (unmeasured) でなく 0 で出すと 検査 13h が赤になる（mutation/mut-unavailable.py）。
# 変異検出: effort-report.sh のゲート分の読み手から repo 列の絞り込み（`$9 == repo`）を外すと 検査 13h（別リポジトリの同じ番号 55 の行が混ざり 22 分でなくなる）が赤になる（mutation/mut-gate-repo-filter.py）。
# 変異検出: effort-report.sh の巡回記録の置き場走査（find … `<type><n>-…*.tsv`）を外すと 検査 13i（削除済みブランチの 2 本目が累積から落ちて 3 巡でなくなる）が赤になる（mutation/mut-rounds-store-scan.py）。
# 空振り検出: 実施記録が無いときに hook の HEAD を review_rounds_reported へ写す（metrics_review_rounds_reported の saw 条件を外す）と検査 13k の 2 件が赤になる（633/0 が 631/2。2026-11-29 実測）。
# 変異検出: tests/run-all.sh の ff_record_gate_head 冒頭の `ff_record_gate_minutes` 呼び出し行を消すと 検査 14j（記録ブロックを単独で抽出して FF_GATE_RECORD=0 で走らせ gate.tsv 1 行を要求）が赤になる（mutation/mut-gate-minutes-call.py）。
# 変異検出: tests/run-all.sh の ff_record_gate_minutes から走行中マーカーの判定行（`! ff_gate_marker_nested || return 0`）を消すと 検査 14j（祖先の走行中マーカーがある env 隔離の入れ子で行数 3 を要求）が赤になる（mutation/mut-gate-marker-nested.py）。
# 変異検出: tests/run-all.sh の `ff_gate_marker_set` 呼び出し行を消すと 検査 14j（本物の run-all.sh を env -i で子起動して gate.tsv 1 行を要求）が、書き手の `LC_ALL=C TZ=UTC0` 固定を外すと 検査 14j（書き手 ja_JP.UTF-8 / 読み手 C.UTF-8 + Asia/Tokyo で行数 3 を要求）が赤になる（mutation/mut-gate-marker-set-call.py / mut-gate-marker-locale.py）。
# 空振り検出: 巡回カウンタの記録ファイルが無い Issue・2 ブランチ中 1 本が壊れた Issue・ライブラリを読めない配置（tests/lib を持たない複製へ effort-report.sh を写して起動）・gate.tsv 不在は 検査 13h / 13i が (unmeasured) を要求し、0 や読めた分だけの合計を出す変異で赤になる。record-gate-minutes.sh は既定ブランチ・番号の無いブランチ・`#` の無い日付入りブランチ・opt-out で 1 行も書かないことを 検査 14i が、入れ子の実行（FF_ENTERED_NESTED=1）で書かないことを 検査 14j が行数で固定する（2026-09-29 実測。入れ子を数えると全件ゲート 1 周で explicit 141 行が積まれた）。
# 変異検出: record-effort-wallclock.sh が記録置き場を作れないとき exit 2 で止めると 検査 14d が赤になる（mutation/mut-hook-failsoft.py）。
# 変異検出: effort-report.sh の wall-clock の読み手から repo 列の絞り込み（`$7 == repo`）を外すと 検査 13b（別リポジトリ・repo 列なしの同じ番号 77 が混ざり 2.5h でなくなる）が赤になる（mutation/mut-repo-filter.py）。
# 変異検出: バイト集計の 1 ファイル目判定を `FILENAME == first` から `FNR == NR` へ戻すと 検査 13e（wallclock.tsv 不在でバイトの記録を読み落とす）が赤になる（mutation/mut-fnr.py）。
# 変異検出: 読み込みバイトを wall-clock 実測済みの Issue だけで集計すると 検査 4g の instruction_bytes_population_all=4 / 中央値が赤になる（mutation/mut-bytes-coupled.py）。
# 変異検出: start が無いときの reflog からの補いを外すと 検査 13f が赤になる（mutation/mut-reflog-off.py）。
# 変異検出: 空の単位宣言（`- effort_unit:`）を旧ブロックとして読むと 検査 4f の excluded_malformed=2 / population=6 が赤になる（mutation/mut-empty-unit.py）。
# 変異検出: record-effort-wallclock.sh が読む Issue 番号抽出（scripts/lib/branch-issue.sh の re_hash）の `#` を任意に戻すと 検査 14c（`chore/2026-09-23-cleanup` を Issue として記録する）が赤になる（mutation/mut-hash-optional.py）。
# 空振り検出: bundle 規定の欠落・同じ針の写し残存は一致行数 0 / 2 以上で赤。規定 13 行を個別削除して各 exit 1、写し 1 行追加も exit 1（2026-09-28 実測）。
# 空振り検出: references/estimation.md から「遡及付与しないのはこの書き換えに限る」を消すと 1 件、git-workflow ステップ2 のリンク行を消すと 1 件、着手時追記の行を「ブロックの無い既存 Issue へは遡及付与しない」へ戻すと 2 件が赤になる。正常は 355/0・既存 skip 2 件（2026-11-02 実測）。
# 空振り検出: references/estimation.md の AI 工数の目安表から「既存の判定に乗る静的検出器・ゲート」の行を消すと 8 件、新設の倍率・回避形 2 巡を当てない句を反転すると 1 件、補正元より先に見る句を消すと 1 件、偽陽性潰しの実数を倍率へ戻すと 1 件、レビュー対応分を実装分と同額へ戻すと 1 件、除外の 2 形をこの行へ取り込むと 1 件、新設との区別の条件を消すと 1 件、出所の OBS-295 を差し替えると 1 件が赤になる。正常は 396/0・既存 skip 2 件（2026-11-06 WSL 実測）。
# 空振り検出: references/estimation.md の bundle の節から、子のレビュー対応分を束ねた 1 回分で配る規則の行を消すと 3 件（規則・1 巡目の固定費・端数）、規則の行を複製すると 3 件、単独 PR の倍率を掛けない行を消すと 1 件、その句を「掛けて足す」へ反転すると 1 件、子 3 件の例の行を消すと 1 件、例の合計を別の数値へ差し替えると 1 件、1 巡目を固定費から外すと 1 件、端数を親で調整する形へ戻すと 1 件、estimation.md を空にすると 61 件が赤になる。正常は 388/0・既存 skip 2 件（2026-11-06 WSL 実測）。
# 空振り検出: create-issue の references/estimation.md を消すと検査対象不在で exit 1、3 層参照の表を本線 SKILL.md へ戻して estimation.md から消すと 検査 9 の 3 件が赤になる（`--state closed` は補正手順の照会にも在るので残る）（2026-09-24 実測。置き場所を移した針が移動元の写しに当たって緑になる形を塞ぐ）。
# 変異検出: effort-report.sh の中央値の位置の判定を `vmed >= upper` へ倒すと 検査 4h の median-edge（上限ちょうど 2.00 は in_band）、`vmed <= lower` へ倒すと median-lower-edge（下限ちょうど 0.50 は in_band）、母集団 0 件の (unmeasured) 分岐を外すと空入力がそれぞれ 1 件赤になる（mutation/mut-median-edge.py / mut-median-lower-edge.py / mut-median-empty.py）。
# 空振り検出: references/estimation.md から既定値の表の「再置換で済む」行を消すと 検査 9b の 3 件、ガード新設の行を消すと 2 件、分岐の問い・同額の行・補正元優先の段落・並列・再掲文書・静的検出器の行を消すとそれぞれ 1 件、retrospective の較正トリガ行を消すと 3 件、close-issue の較正手順 2 を消すと 1 件が赤になる（2026-09-27 実測。規定を足した行が消えても緑のままになる形を塞ぐ）。
# 空振り検出: references/estimation.md から補正元の同種判定の「設計判断の有無」・補正元優先の限定・OBS-267 の出所・照合面の係数・OBS-147 の出所・照合面と再置換の境界の前半・後半・文書同期の行・その最小値 1.0h の句・決定 Issue の見直しの 10 針のいずれか 1 つを消すと 検査 9b の該当 1 件が赤になる（2026-09-30 実測。足した規定が消えても緑のままになる形を塞ぐ）。
# 変異検出: effort-report.sh --deploy-check のキー名照合を外すと（配備の行を読まない）検査 5b の「なし」・記入済みの 2 件、プレースホルダ（全体が [ … ]）の判定を外すと雛形のまま = unfilled の 1 件、読めない本文を present へ倒すと unavailable の 1 件、空値の判定を外すと空値の 1 件、未閉鎖判定（inblock）を外すと end の無いブロックの 1 件、判定順を「不在 → 破損」へ戻すと end だけの本文の 1 件、trim から全角空白を外す・全角括弧の（未記入）の判定を外すと全角の（未記入）の 1 件、close-issue の照合手順から取得した本文の確定（mv）を外すと統合ケース（5a の位置での単独実行）・保存先・cygpath -m の変換先の 3 件（2026-10-25 再実測）、gh 失敗時の unavailable 報告を外すと gh 失敗ケースの 1 件、排他を --issue-metrics / --unreached-leaves だけへ戻すと --input 併用の 1 件、2 組目のブロックの検出を外すと 1 件、ブロック外の end の検出を外すと余分な end・end だけの本文の 2 件が赤になる（mutation/mut-deploy-key.py / mut-deploy-unfilled.py / mut-deploy-unavailable.py / mut-deploy-empty.py / mut-deploy-unclosed.py / mut-deploy-endonly.py / mut-deploy-fullwidth.py / mut-deploy-fullwidth-paren.py / mut-deploy-step-order.py / mut-deploy-gh-fail.py / mut-deploy-opt-exclusive.py / mut-deploy-twoblocks.py / mut-deploy-extraend.py）。
# 空振り検出: create-issue の雛形から配備の行を消す・ブロックを切り出せない形にすると 検査 5b が「切り出せません」で赤になる。既存 fixture へ配備の行を 1 件も注入できない（マーカーの綴りが変わった）ときも「注入が成立していない」で赤にし、集計が変わらないことを空の比較で緑にしない。
# 空振り検出: --issue-metrics に存在しない記録ディレクトリを与えると (unmeasured) を出して exit 0 することを 検査 13a が固定し、0 を出す変異（mutation/mut-metrics-zero.py）で 13a が赤になる。
# 空振り検出: scripts/lib/branch-issue.sh の接頭辞一覧から grok を外すと 15a / 15b が、年-月の判定を外すと 15a が、record-instruction-bytes.sh の docs-template の分岐を外すと 15e が赤になる（2026-11-05 実測）。入力表の空振りは件数 19 の固定が拾う。
# 空振り検出: estimation.md の目安表 4 行（OBS-531 / OBS-033 / OBS-042 / OBS-559）・固定費の和の式・旧 1 巡固定への逆戻し・並列 bundle 畳み込み・範囲拡大の補正元除外・優先順位/非重複句・close-issue effort.md の task-notification duration_ms 集計・範囲拡大記録（追加分の所要目安 h を含む）を mutation-harness 26 件で検査し、欠落・反転の 25 変異すべて赤（detected 25 / fail 1〜7）・無害追記 1 件緑（green-ok 1 / SURVIVED 0 / FALSE-POSITIVE 0 / NOT-APPLIED 0、正常 439/0/2、2026-11-14 実測）。
# 空振り検出: references/estimation.md の AI 工数の目安表から「既存の仕組みを踏襲してつなぐ単独 PR の feature」の行を消すと 12 件、適用除外の句全体を「bundle にも当てる」へ差し替えると 2 件、適用条件から未決の設計判断を外す・値を人間工数寄りへ差し替える・人間工数に合わせない句を反転する・複数巡でも幅を変えない句を巡数で積む形へ変える・レビュー対応分だけの補正を「重ねる」へ反転する・同種の合計の補正元を「この行を優先」へ差し替える・固定費を和へ畳む・画面の行との境界を消す・適用除外の後半（検出器・bundle・並列・ADR 横断）だけを「この行を当てる」へ反転する・出所の OBS-262 を差し替える、の各変異で 1 件が赤になり、無害な追記は緑のまま（mutation-harness 13 件: detected 12 / green-ok 1 / SURVIVED 0 / FALSE-POSITIVE 0 / NOT-APPLIED 0。対照と各変異は FF_DEV_TOOLKIT_ROOT・CLAUDE_PLUGIN_ROOT を外して実行。継承したままだと対照の 13i・14j が環境由来で赤になる）。正常は 451/0・既存 skip 2 件（2026-11-19 macOS 実測）。
# 空振り検出: 2026-11-29 再較正（33 リポジトリ合算 2,366 件・0.50 / 2.00 据え置き）の 3 箇所較正日・母集団一致・各ファイル較正結果/分布記録行・役割分担文言・次回発火点（4,732 件・単一リポ確認目安 1,010 件および定期確認）・estimation.md の最小値 1.0h と固定費式非重複（導入先 OBS-299）・多件変異実測と並行マージ再ゲート除外（統一条件「見込まれる」）・4.0〜7.9h 帯過大点検（一律割引なし・2 点の内訳）を mutation-harness 23 件で検査し、欠落・反転・旧値差替え・分布行単独改変の 22 変異すべて赤（detected 22 / fail 1〜4）・無害追記 1 件緑（green-ok 1 / SURVIVED 0 / FALSE-POSITIVE 0 / NOT-APPLIED 0）。正常対照は 580/0/0（2026-11-29 macOS 実測）。
#
# 検査の書き方の規律（レビュー由来）:
#   - 否定アサーション（「〜が無いこと」）で `if grep -q …; then bad; else ok; fi` を
#     使わない。grep は「不一致=1 / エラー=2」だが、この形は rc!=0 をすべて ok へ流し、
#     grep が差し替えられた環境・ERE 不対応・読み取り失敗のいずれでも ✓ が出る
#     （effort-report.sh のヘッダが名指ししている fail-open の反転そのもの）。
#     三値で分岐する `absent()` を使う。
#   - 検査対象が存在しないことを `ok` に数えない。行頭 `○ skip` で checks-skipped へ
#     別集計する（run-all.sh の契約）。`ok` に数えると、配置違いや fixture 消失が
#     「満点」に化ける。
#
# 依存は POSIX ユーティリティ + jq + mktemp。無い環境では suite 全体を
# 行頭 `○ skip` + exit 0 で飛ばす（部分 skip はランナーの契約に抵触する）。
# 本 suite は run-all.sh の REQUIRED_SUITES に載っているので、その skip は明示許可が要る。
#
# 使い方: bash plugins/ff-dev-toolkit/tests/effort-contract/verify.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
TESTS_DIR="$(cd "$SCRIPT_DIR/.." && pwd -P)"
PLUGIN_ROOT="$(cd "$TESTS_DIR/.." && pwd -P)"
DEFAULT_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd -P)"
ROOT="${FF_DOCS_REPO_ROOT:-$DEFAULT_ROOT}"
# L4 宣言（ADR-087）をホストから引き継がない: 素の FF_DEV_TOOLKIT_SKIP と、FF_DEV_TOOLKIT_SKIP_ で始まる
# 撤去した旧名（残っていると記録は止まる。`#2735`）を全部落とす（旧名のケースは tests/l4-declarations が持つ）
unset FF_DEV_TOOLKIT_SKIP
for _l4_v in "${!FF_DEV_TOOLKIT_SKIP_@}"; do unset "$_l4_v"; done

FIX="$SCRIPT_DIR/fixtures"
CREATE="$PLUGIN_ROOT/skills/create-issue/SKILL.md"
# 過去実績の 3 層参照と工数の目安表は create-issue の条件付き reference に切り出してある。
CREATE_ESTIMATION="$PLUGIN_ROOT/skills/create-issue/references/estimation.md"
# 工数の書き戻し規則（ブロック例・単位・帯の較正）は close-issue の条件付き reference へ切り出して
# ある（本線の SKILL.md は fail-open の分岐と reference の名指しだけを持つ）。hook の記録の読み手は
# scripts/finish.sh precheck が呼ぶ。
CLOSE="$PLUGIN_ROOT/skills/close-issue/references/effort.md"
CLOSE_MAIN="$PLUGIN_ROOT/skills/close-issue/SKILL.md"
# precheck 本体の実際の配置を検査する（入口に残る名前だけでは緑にしない）。
FINISH="$PLUGIN_ROOT/scripts/lib/finish-precheck.sh"
# 乖離帯と集計手順は retrospective の条件付き reference へ切り出してある（本線の SKILL.md は
# 帯を持たない）。ラベルは dirname から導くと `references` に化けるので下で名前を固定する。
RETRO="$PLUGIN_ROOT/skills/retrospective/references/effort.md"
REPORT="$PLUGIN_ROOT/scripts/effort-report.sh"
JUDGE="$PLUGIN_ROOT/scripts/check-issue-body-diff.sh"
TMPL_PLAYBOOK="$PLUGIN_ROOT/docs-template/08-knowledge/PLAYBOOK.md"
REPO_PLAYBOOK="$ROOT/docs/08-knowledge/PLAYBOOK.md"
ESTIMATION="$ROOT/docs/08-knowledge/playbook/estimation.md"

PASS=0
FAIL=0
SKIP=0
ok()   { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad()  { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }
skip() { echo "  ○ skip: $1"; SKIP=$((SKIP + 1)); }

contains() { # <file> <needle> <label>  … 肯定側は rc!=0 で bad なので fail-closed
  if grep -qF -- "$2" "$1"; then ok "$3"; else bad "$3（不足: $2）"; fi
}

# 否定側は三値で分ける。rc 2 以上（grep 自身の失敗）を ok へ流さない
absent() { # <file> <ERE> <不在ならの label> <存在したらの label>
  grep -qE -- "$2" "$1"
  case "$?" in
    0) bad "$4" ;;
    1) ok "$3" ;;
    *) bad "$3 … 検査が成立していない（grep rc=$?、対象: $1）" ;;
  esac
}

# 出力の照合はパイプを介さないシェル内マッチで行う（パイプ下流の grep -q* は
# SIGPIPE で結果が反転しうる）。
out_has() { # <haystack> <needle> <label>
  case "$1" in
    *"$2"*) ok "$3" ;;
    *) bad "$3（不足: $2）" ;;
  esac
}

# 出力の否定側。absent() と同じ理由で外部コマンドを介さない（パイプ下流の grep は
# SIGPIPE で結果が反転しうるうえ、rc>=2 を ok へ流す形になりやすい）
out_lacks() { # <haystack> <needle> <label>
  case "$1" in
    *"$2"*) bad "$3（混入: $2）" ;;
    *) ok "$3" ;;
  esac
}

for _dep in jq mktemp awk diff cmp; do
  command -v "$_dep" >/dev/null 2>&1 || {
    echo "○ skip: ${_dep} が無いため工数契約の実測ができません"
    exit 0
  }
done

for _f in "$CREATE" "$CREATE_ESTIMATION" "$CLOSE" "$RETRO" "$REPORT" "$JUDGE" "$TMPL_PLAYBOOK"; do
  [ -f "$_f" ] || { echo "✗ 検査対象が見つかりません: ${_f}" >&2; exit 1; }
done

# fixture の消失を「検査が通った」に化けさせない。判定器は exit 2 を「ファイル不在」と
# 「マーカー構成の破損」の両方に使うため、期待値 2 の検査は fixture が消えても通る。
for _x in issues.json percentile.json suspect.json band-edge.json units.json median-under.json median-edge.json median-lower-edge.json planned-added.json review-rounds-reported.json body-base.md body-checkbox.md body-block.md \
          body-both.md body-outside.md body-marker-removed.md body-collision-base.md \
          body-collision-new.md body-reversed-base.md body-reversed-new.md body-unclosed.md; do
  [ -f "$FIX/$_x" ] || { echo "✗ fixture が見つかりません: $FIX/$_x" >&2; exit 1; }
done

BEGIN_MARK='<!-- ff-effort:begin -->'
END_MARK='<!-- ff-effort:end -->'

echo "検査 1: ブロックマーカーとフィールド名が 4 箇所で一致する"
# マーカーは境界を判定する側（判定器）にも独立に定義されている。ここを照合から
# 落とすと、他 3 箇所を揃えて変更したときに検査 1 も検査 7 も緑のまま本番だけ壊れる
# （検査 7 は fixture と判定器が互いに整合しているだけなので気づけない）。
for _f in "$CREATE" "$CLOSE" "$REPORT" "$JUDGE"; do
  _n="$(basename "$(dirname "$_f")")/$(basename "$_f")"
  contains "$_f" "$BEGIN_MARK" "${_n}: begin マーカー"
  contains "$_f" "$END_MARK" "${_n}: end マーカー"
done
for _needle in "effort_human_planned" "effort_ai_planned" "effort_ai_actual"; do
  for _f in "$CREATE" "$CLOSE" "$REPORT"; do
    contains "$_f" "$_needle" "$(basename "$(dirname "$_f")"): ${_needle}"
  done
done
for _f in "$CREATE" "$CLOSE" "$REPORT"; do
  contains "$_f" "effort_unit" "$(basename "$(dirname "$_f")"): effort_unit（単位宣言）"
done
contains "$CREATE" "effort_basis" "create-issue: effort_basis（起票時の根拠）"
contains "$CLOSE" "effort_basis" "close-issue: effort_basis（起票時のまま保持する対象）"
contains "$CLOSE" "effort_evidence" "close-issue: effort_evidence（書き戻し側だけが持つ）"

# 導出値をブロックに保存しない契約（実績の加算更新で静かに stale になるため）
for _f in "$CREATE" "$CLOSE"; do
  _n="$(basename "$(dirname "$_f")")"
  absent "$_f" '^- effort_variance:' \
    "${_n}: 乖離率をブロックへ保存していない" \
    "${_n}: 乖離率をブロックへ保存する例が混入している（導出値は都度計算する）"
  absent "$_f" '^- effort_human_actual:' \
    "${_n}: effort_human_actual を作っていない" \
    "${_n}: effort_human_actual が混入している（人間の実績は原理的に取れない）"
done

echo "検査 2: 単位契約（人時 h・effort_unit: h の宣言・旧 d は ×8 で正規化）"
for _f in "$CREATE" "$CLOSE"; do
  _n="$(basename "$(dirname "$_f")")"
  contains "$_f" '1d = 8h' "${_n}: 旧ブロックの正規化（1d = 8h）を明記"
  contains "$_f" '- effort_unit: h' "${_n}: ブロック例が effort_unit: h を宣言している"
  absent "$_f" '^- effort_(human_planned|ai_planned|ai_actual): [0-9.]+d' \
    "${_n}: ブロック例に人日（d）の値が無い" \
    "${_n}: ブロック例に人日（d）の値が混入している（新しいブロックは人時で書く）"
done
contains "$CREATE" '最小 1.0h' "create-issue: 最小値 1.0h"
contains "$CREATE" 'excluded_unit_mismatch' "create-issue: 単位の食い違いの扱い（除外）を明記"
contains "$REPORT" '^[0-9]+(\.[0-9]+)?d$' "effort-report.sh: 旧単位 d を読む正規表現がある"
contains "$REPORT" '^[0-9]+(\.[0-9]+)?h$' "effort-report.sh: 人時 h を読む正規表現がある"
# 文字列の存在だけでなく、正規化と除外を behavioral に見る（検査 4 / 4f の fixture）

echo "検査 3: 閾値定数が 3 箇所で一致する"
# 値は 2026-09-30 に 5 リポジトリ 234 件で較正し、2026-11-29 に 33 リポジトリ合算 2,366 件で据え置きを確認したもの
# （旧値 2026-09-10 の 0.71 / 1.40、出荷時の暫定値 0.77 / 1.30 を置き換えた）。
# 較正のたびにここも動く。動かし忘れると 3 箇所一致が崩れて赤になる（それが狙い）。
for _f in "$CLOSE" "$RETRO" "$REPORT"; do
  _n="$(basename "$(dirname "$_f")")"
  [ "$_f" = "$CLOSE" ] && _n="close-issue"
  [ "$_f" = "$RETRO" ] && _n="retrospective"
  contains "$_f" "0.50" "${_n}: 下限 0.50"
  contains "$_f" "2.00" "${_n}: 上限 2.00"
  contains "$_f" "2026-11-29" "${_n}: 最新較正日 2026-11-29 が 3 箇所で一致"
  contains "$_f" "2,366 件" "${_n}: 最新較正母集団 2,366 件が 3 箇所で一致"
done
# 経緯行の残存で空振りしないよう、各ファイルの最新較正結果・分布記録の行そのものを固定する。
contains "$CLOSE"  '較正に使った分布（2026-11-29・33 リポジトリ合算 2,366 件・帯内率 71%・据え置き確認）' "close-issue: 最新較正の分布記録行が 2026-11-29・2,366 件で一致"
contains "$RETRO"  '33 リポジトリの合算: 母集団 2,366 件・帯外 690 件（低 589 / 高 101、0.292、帯内率 71%）' "retrospective: 最新較正の 33 リポジトリ合算行が 2,366 件で一致"
contains "$REPORT" '2026-11-29 に 33 リポジトリ合算 2,366 件で据え置きを確認した値' "effort-report.sh: 最新較正コメント行が 2026-11-29・2,366 件で一致"
contains "$CLOSE" '1/2.00' "close-issue: 0.50 が 1/2.00（乗法的対称）である導出"
# 数字の出現だけでは、較正の経緯を書いた行（前回の値・導出式）が針に当たり、規則の行だけが
# 旧値へ戻っても緑になる（2026-09-30 実測: retrospective の記録帯の表 3 行を 0.71 / 1.40 へ戻しても
# 上の 2 件は緑のまま）。規則を持つ行そのものを針にする。
contains "$CLOSE"  '（`0.50` 未満 または `2.00` 超）にある場合、「乖離の原因」は必須' "close-issue: 原因記録を必須にする規則の行が 0.50 / 2.00"
contains "$RETRO"  '| `2.00` 超 | 過小見積もり |'            "retrospective: 記録帯の表（過小）が 2.00 超"
contains "$RETRO"  '| `0.50` 〜 `2.00`（端を含む） | **当たり** |' "retrospective: 記録帯の表（当たり）が 0.50〜2.00"
contains "$RETRO"  '| `0.50` 未満 | 過大見積もり |'          "retrospective: 記録帯の表（過大）が 0.50 未満"
contains "$REPORT" 'VARIANCE_LOWER="0.50"' "effort-report.sh: VARIANCE_LOWER の定義が 0.50"
contains "$REPORT" 'VARIANCE_UPPER="2.00"' "effort-report.sh: VARIANCE_UPPER の定義が 2.00"
# 上限 2.00 は「2 倍は前提が壊れている」の線と重なる。帯の外（原因記録の必須化）と 2 倍超
# （前提の見直し）の役割分担を 2 文書で同じ文言に保つ（片方だけ書き換わると判定がずれる）。
for _f in "$CLOSE" "$RETRO"; do
  _n="close-issue"; [ "$_f" = "$RETRO" ] && _n="retrospective"
  contains "$_f" '**帯の外と 2 倍超は役割が違う**: 帯の外（`0.50` 未満 または `2.00` 超）は「乖離の原因」の記録を必須にする線、2 倍超（乖離率 `2.00` 超。2026-09-30 の較正で上限と一致し、2026-11-29 の再較正でも据え置き）は原因の記録に加えて見積もりの前提（スコープの切り方・推定手順）そのものを見直す線である' "${_n}: 帯の外と 2 倍超の役割分担が同じ文言で書かれている"
done

echo "検査 3c: 較正手順が再現できる形で書かれている"
# 帯を「実測分布から導出した」と書くだけでは、次の較正で同じ値が引けない。
# どの統計量から引くか・母集団の条件・次の発火条件の 3 つが揃って初めて手順になる。
contains "$CLOSE" "p25" "close-issue: 帯の導出に使う分位点（p25）を名指ししている"
contains "$CLOSE" "p75" "close-issue: 帯の導出に使う分位点（p75）を名指ししている"
contains "$CLOSE" "variance_population" "close-issue: 較正母集団を集計器のキーで定義している"
contains "$RETRO" "再較正" "retrospective: 次の再較正の発火条件がある"
contains "$RETRO" "4,732 件（前回較正時の合算 2,366 件の 2 倍" "retrospective: 次回較正発火点が 4,732 件（2,366 件の 2 倍）へ更新されている"
contains "$RETRO" "最多リポジトリ 505 件の 2 倍である 1,010 件に到達した時点、または前回の合算較正から概ね四半期ごとの定期確認で複数導入先の合算を再集計して 4,732 件到達を確かめる" "retrospective: 単一リポジトリ集計での 1,010 件到達および定期確認の合算再集計トリガがある"

echo "検査 3b: 集計器に到達できる経路がある"
# 呼び出し元が無ければ「記録するだけで参照されない層」になる。実行手順を持つ
# ファイルがあることと、較正トリガの発火点が書かれていることを検査する。
contains "$RETRO" 'scripts/effort-report.sh" --repo' "retrospective に集計器の実行手順がある（--repo を渡す実行行）"
contains "$RETRO" "suspect_marker" "retrospective が綴りずれの出力の読み方を持つ"

echo "検査 4: effort-report.sh の集計が手計算と一致する（behavioral）"
KV="$(bash "$REPORT" --input "$FIX/issues.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "集計器が異常終了した: ${KV}"
else
  out_has "$KV" "issues_scanned=13"            "走査件数 13"
  out_has "$KV" "excluded_noblock=3"           "ブロック不在 3 件を除外"
  out_has "$KV" "excluded_planned_only=1"      "予定のみ・実績なし 1 件を除外"
  out_has "$KV" "excluded_malformed=2"         "書式不正 2 件を除外（重複キー・単位前の空白）"
  out_has "$KV" "excluded_unit_mismatch=1"     "宣言の無い旧ブロックの時間単位（h）は単位の食い違いとして 1 件除外"
  out_has "$KV" "excluded_no_human_planned=1"  "人間予定なしで対を作れない 1 件"
  out_has "$KV" "population=6"                 "母集団 6 件"
  out_has "$KV" "compression_pairs=5"          "圧縮率の対 5 件"
  out_has "$KV" "effort_unit=h"                "合計値の単位は人時"
  out_has "$KV" "human_planned_total=192.0"    "人間予定合計 24.0d = 192.0h（対のみ・×8 で正規化）"
  out_has "$KV" "compression_denominator=50.4" "対の AI 実績 6.3d = 50.4h"
  out_has "$KV" "compression_ratio=3.81"       "圧縮率 192.0/50.4 = 3.81（比なので単位に依らない）"
  out_has "$KV" "variance_median=1.25"         "乖離率 中央値 1.25（奇数件・丸めのタイに乗らない）"
  out_has "$KV" "variance_out_of_band=2"       "閾値外 2 件（0.40 と 2.50 のみ）"
  out_has "$KV" "suspect_marker=1"             "マーカー綴りずれの近傍検出 1 件"
fi

echo "検査 4b: nearest-rank の分位点が最大値・中央値と区別される（behavioral）"
# n=4 や n=5 では ceil(0.9n) == n となり、p90 を単なる max に置き換えても通る。
# n=10（idx=9）でのみ、nearest-rank であることが実証できる。
#
# p10 / p25 / p75 は帯の較正に使う統計量（close-issue の較正手順が名指ししている）。
# 出力が消えると較正手順が「実行できない手順」になるが、帯の 3 箇所一致（検査 3）は
# 緑のままなので気づけない。分位点の【存在】と【切り上げ規則】の両方をここで固定する。
# fixture は 0.1〜0.9（中央 2 件は 0.44 / 0.46。中央値を下限 0.50 未満へ置く）+ 外れ値 5.0 の 10 件で、切り上げを落とすと p25 が 0.20、
# p75 が 0.70 へずれる（p10 / p90 は ceil と floor が一致するのでずれない）。
PKV="$(bash "$REPORT" --input "$FIX/percentile.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "percentile fixture で集計器が異常終了した: ${PKV}"
else
  out_has "$PKV" "variance_population=10" "percentile fixture は 10 件"
  out_has "$PKV" "variance_p10=0.10"      "p10 は 1 番目の 0.10"
  out_has "$PKV" "variance_p25=0.30"      "p25 は ceil(2.5)=3 番目の 0.30（切り捨ての 0.20 ではない）"
  out_has "$PKV" "variance_median=0.45"   "中央値 (0.44+0.46)/2 = 0.45"
  out_has "$PKV" "variance_p75=0.80"      "p75 は ceil(7.5)=8 番目の 0.80（切り捨ての 0.70 ではない）"
  out_has "$PKV" "variance_p90=0.90"      "p90 は 9 番目の 0.90（最大値 5.00 ではない）"
fi
PTXT="$(bash "$REPORT" --input "$FIX/percentile.json" 2>&1)"
if [ $? -ne 0 ]; then
  bad "percentile fixture の text 形式で集計器が異常終了した: ${PTXT}"
else
  # 較正手順を実行する人が読むのは既定の text 形式。kv だけに出しても手順は回らない。
  # ラベルの存在だけを見ると、printf の引数を取り違えて p25 の位置へ p75 の値を出しても
  # 通ってしまう（kv 側は正しいままなので検査 4b の kv 検査でも気づけない）。値まで見る。
  # 桁揃えの空白幅に依存しないよう、連続する空白を 1 個へ潰してから照合する。
  PTXT_1="$(printf '%s' "$PTXT" | tr -s ' ')"
  out_has "$PTXT_1" "p10: 0.10"    "text 形式の p10 が 0.10"
  out_has "$PTXT_1" "p25: 0.30"    "text 形式の p25 が 0.30"
  out_has "$PTXT_1" "中央値: 0.45" "text 形式の中央値が 0.45"
  out_has "$PTXT_1" "p75: 0.80"    "text 形式の p75 が 0.80"
  out_has "$PTXT_1" "p90: 0.90"    "text 形式の p90 が 0.90"
fi

echo "検査 4e: 帯の端ちょうどは帯内に数える（behavioral）"
# 帯の端が開区間になると、較正で決めた下限・上限そのものを持つ Issue が「閾値外」と
# 報告される。fixture は下限ちょうど 0.50 / 上限ちょうど 2.00 / そのすぐ外 0.49 / 2.01 の
# 4 件で、閾値外は 2 件でなければならない。較正で帯を動かしたらこの fixture も動かす
# （動かし忘れは赤で出る — 端の値が帯の外へ落ちるため）。
BKV="$(bash "$REPORT" --input "$FIX/band-edge.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "band-edge fixture で集計器が異常終了した: ${BKV}"
else
  out_has "$BKV" "variance_population=4"  "band-edge fixture は 4 件"
  out_has "$BKV" "variance_out_of_band=2" "端ちょうど（0.50 / 2.00）は帯内、そのすぐ外（0.49 / 2.01）だけが閾値外"
fi

echo "検査 4f: 人時ブロックと旧 d ブロックの混在（正規化と単位の食い違いの除外・behavioral）"
# fixture: 301/306/307/308 が effort_unit: h、302 が宣言の無い旧 d ブロック（×8 で正規化して
# 母集団へ入れる）、303 は宣言ありの d 値・304 は宣言なしの h 値（どちらも unit_mismatch）、
# 305 は未知の宣言 effort_unit: d、309 は空の宣言 `- effort_unit:`（どちらも malformed）、310 は
# wall-clock だけ (unmeasured) で読み込みバイトは実測済み（検査 4g）。正規化を外すと 302 の 1.0d / 0.5d が 1.0 / 0.5 の
# まま合計へ入り、除外を外すと 303 / 304 が母集団へ黙って合流する。
UKV="$(bash "$REPORT" --input "$FIX/units.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "units fixture で集計器が異常終了した: ${UKV}"
else
  out_has "$UKV" "issues_scanned=10"           "units fixture は 10 件"
  out_has "$UKV" "population=6"                "人時 5 件 + 旧 d 1 件 = 母集団 6 件（旧ブロックを捨てない）"
  out_has "$UKV" "excluded_malformed=2"        "未知の単位宣言（effort_unit: d）と空の宣言（effort_unit:）は書式不正"
  out_has "$UKV" "excluded_unit_mismatch=2"    "宣言と食い違う単位の 2 件を除外"
  out_has "$UKV" $'excluded_unit_mismatch_issues=303,304\n' "単位の食い違いを Issue 番号で名指しする（列挙はこの 2 件で終わる）"
  out_has "$UKV" "human_planned_total=46.0"    "人間予定合計 8+8(=1.0d×8)+4+16+8+2 = 46.0h"
  out_has "$UKV" "ai_actual_total=14.5"        "AI 実績合計 2+4(=0.5d×8)+1.5+4+2+1 = 14.5h"
  out_has "$UKV" "variance_median=1.00"        "乖離率は比なので旧 d ブロックも同じ尺度で並ぶ"
fi
UTXT="$(bash "$REPORT" --input "$FIX/units.json" 2>&1)"
if [ $? -ne 0 ]; then
  bad "units fixture の text 形式で集計器が異常終了した: ${UTXT}"
else
  out_has "$UTXT" "単位の食い違い 2 件" "text 形式の除外行に単位の食い違いの件数が出る"
  # 番号の前置記号は変数で組む（公開同期の番号短縮形検査に fixture の番号を拾わせない）
  _h='#'
  out_has "$UTXT" "2 件あります: ${_h}303, ${_h}304（" "text 形式の警告が単位の食い違いの Issue を名指しする"
  out_has "$UTXT" "人間予定合計:   46.0h" "text 形式の合計値が人時で出る"
fi

echo "検査 4g: 変更クラス別の速度指標（behavioral）"
out_has "$UKV" "wallclock_population_all=3"           "wall-clock を持つ 3 件を集計（(unmeasured) の 2 件は外す）"
out_has "$UKV" "wallclock_unmeasured=2"               "wall-clock の (unmeasured) の件数を別に出す（0 と混ぜない）"
out_has "$UKV" "instruction_bytes_population_all=4"   "読み込みバイトは wall-clock から独立に集計（wall-clock 未計測の 310 も入る）"
out_has "$UKV" "instruction_bytes_unmeasured=1"       "読み込みバイトの (unmeasured) の件数を別に出す"
out_has "$UKV" "instruction_bytes_median_small=150000" "10 行以下クラスの読み込みバイト中央値（306 と wall-clock 未計測の 310）"
out_has "$UKV" "wallclock_median_h_all=1.5"           "全体の wall-clock 中央値 1.5h"
out_has "$UKV" "wallclock_p75_h_all=8.5"              "全体の wall-clock p75 8.5h（nearest-rank）"
out_has "$UKV" "wallclock_median_h_docs_only=1.5"     "docs-only クラスの中央値"
out_has "$UKV" "wallclock_median_h_small=0.5"         "10 行以下クラスの中央値"
out_has "$UKV" "wallclock_median_h_other=8.5"         "それ以外クラスの中央値"
out_has "$UKV" "instruction_bytes_median_all=300000"  "指示読み込みバイトの中央値（4 件・偶数件は上下 2 値の平均）"
out_has "$UKV" "review_rounds_population_all=3"      "レビュー巡回数を持つ 3 件を集計（(unmeasured) の 308 と書式不正 1.5 の 310 は外す）"
out_has "$UKV" "review_rounds_unmeasured=1"          "レビュー巡回数の (unmeasured) の件数を別に出す（0 と混ぜない）"
out_has "$UKV" "review_rounds_malformed=1"           "レビュー巡回数の書式不正（310 の 1.5。巡は整数）を別に数える"
out_has "$UKV" "review_rounds_median_all=1.0"        "レビュー巡回数の中央値（1,1,3 → 1.0）"
out_has "$UKV" "review_rounds_median_small=1.0"      "10 行以下クラスのレビュー巡回数（306 の 1 巡。310 は書式不正で入らない）"
out_has "$UKV" "review_rounds_median_other=3.0"      "それ以外クラスのレビュー巡回数（307 の 3 巡）"
out_has "$UKV" "review_rounds_reported_absent=8"     "実施した巡のキーが無い 8 件は absent（305 の単位 d と 309 の空宣言は速度指標の前に落ち、未計測に数えない）"
out_has "$UKV" "review_rounds_reported_population_all=0" "units fixture は実施した巡の実測を持たない"
out_has "$UKV" "review_rounds_reported_median_all=(unmeasured)" "実施した巡の母集団 0 件は (unmeasured)（0 と区別する）"
out_has "$UKV" "review_rounds_reported_unmeasured=0" "キーが無いブロックを実施した巡の未計測に数えない"
out_has "$UKV" "review_rounds_reported_malformed=0"  "units fixture に実施した巡の書式不正は無い"
out_has "$UKV" "gate_minutes_population_all=3"       "ゲート分を持つ 3 件を集計（(unmeasured) の 308 と書式不正の 310 は外す。巡回数から独立）"
out_has "$UKV" "gate_minutes_unmeasured=1"           "ゲート分の (unmeasured) の件数を別に出す"
out_has "$UKV" "gate_minutes_malformed=1"            "ゲート分の書式不正（310 の 47分。単位付きは受けない）を別に数える"
out_has "$UKV" "gate_minutes_median_all=12"          "ゲート分の中央値（5,12,60 → 12）"
out_has "$UKV" "gate_minutes_median_small=12"        "10 行以下クラスのゲート分（306 の 12 分。310 は書式不正で入らない）"
out_lacks "$UKV" "(unavailable)"                     "4 指標とも供給源が配線済みで、(unavailable) を 1 つも出さない"
out_has "$KV" "review_rounds_median_all=(unmeasured)" "実測を持つ Issue が 0 件の巡回数は (unmeasured)（0 と区別する）"
out_has "$KV" "gate_minutes_median_all=(unmeasured)"  "実測を持つ Issue が 0 件のゲート分は (unmeasured)"
out_has "$KV" "wallclock_median_h_all=(unmeasured)"   "実測を持つ Issue が 0 件なら (unmeasured)（0 と区別する）"

echo "検査 4j: 実施した巡は hook の巡回数と別の母集団で集計する（behavioral）"
# 401 は hook 1 / 実施 3（other）、402 は hook 2 だけで実施キーなし（small・absent）、
# 403 は両方 (unmeasured)（other）、404 は hook 1 / 実施 1.5（small・実施だけ書式不正）、
# 405 は hook 4 / 実施 5（docs-only）。hook の中央値へ 3 や 5 が混ざると、実施した巡を
# 古い系列へ写している。
RRKV="$(bash "$REPORT" --input "$FIX/review-rounds-reported.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "review-rounds-reported fixture で集計器が異常終了した: ${RRKV}"
else
  out_has "$RRKV" "review_rounds_population_all=4" "hook の巡回数は 4 件（403 の (unmeasured) だけを外す）"
  out_has "$RRKV" "review_rounds_unmeasured=1"     "hook の (unmeasured) は 403 の 1 件"
  out_has "$RRKV" "review_rounds_malformed=0"      "404 の 1.5 は実施した巡の値で、hook の巡回数は整数のまま"
  out_has "$RRKV" "review_rounds_median_all=1.5"   "hook の中央値は 1,1,2,4 の 1.5（実施した 3 と 5 を混ぜない）"
  out_has "$RRKV" "review_rounds_median_other=1.0" "hook の other は 401 の 1 巡だけ"
  out_has "$RRKV" "review_rounds_median_docs_only=4.0" "hook の docs-only は 405 の 4 巡"
  out_has "$RRKV" "review_rounds_median_small=1.5" "hook の small は 402 の 2 と 404 の 1"
  out_lacks "$RRKV" "review_rounds_median_all=4.0" "hook の全体中央値を実施した巡の 4.0 にしない"
  out_lacks "$RRKV" "review_rounds_median_all=3.0" "hook の全体中央値を実施した巡の 3 にしない"
  out_lacks "$RRKV" "review_rounds_median_all=5.0" "hook の全体中央値を実施した巡の 5 にしない"
  out_has "$RRKV" "review_rounds_reported_population_all=2" "実施した巡の母集団は整数の 401 と 405"
  out_has "$RRKV" "review_rounds_reported_unmeasured=1"     "実施した巡の (unmeasured) は 403"
  out_has "$RRKV" "review_rounds_reported_malformed=1"      "404 の 1.5 は実施した巡の書式不正"
  out_has "$RRKV" "review_rounds_reported_absent=1"         "402 はキーが無いので absent（未計測に数えない）"
  out_has "$RRKV" "review_rounds_reported_median_all=4.0"   "実施した巡の中央値は 3 と 5 の 4.0"
  out_has "$RRKV" "review_rounds_reported_median_other=3.0" "実施した巡の other は 401 の 3"
  out_has "$RRKV" "review_rounds_reported_median_docs_only=5.0" "実施した巡の docs-only は 405 の 5"
  out_has "$RRKV" "review_rounds_reported_median_small=(unmeasured)" "small は 402 がキーなし・404 が書式不正で母集団 0"
fi
RRTXT="$(bash "$REPORT" --input "$FIX/review-rounds-reported.json" 2>&1)"
if [ $? -ne 0 ]; then
  bad "review-rounds-reported fixture の text 形式で集計器が異常終了した: ${RRTXT}"
else
  out_has "$RRTXT" "レビュー巡回 n=4 中央値 1.5" "text 形式の hook 巡回数は n=4 中央値 1.5 のまま"
  out_has "$RRTXT" "実施した巡 未計測 1 件 / 書式不正 1 件 / キーなし 1 件" "text 形式が実施した巡の未計測・書式不正・キーなしを分ける"
  out_has "$RRTXT" "実施した巡 n=2 中央値 4.0" "text 形式の実施した巡は n=2 中央値 4.0"
fi
# 境界値: 0 は母集団に入る、空値は unmeasured、新キー重複は新系列だけ malformed（既存の effort_review_rounds を巻き込まない）
RR_EDGE_JSON="$(mktemp)" || { echo "✗ 一時ファイルを作成できません" >&2; exit 1; }
cat > "$RR_EDGE_JSON" <<'JSON'
[
  {
    "number": 411,
    "body": "<!-- ff-effort:begin -->\n- effort_unit: h\n- effort_human_planned: 4.0h\n- effort_ai_planned: 1.0h\n- effort_ai_actual: 1.0h\n- effort_review_rounds: 2\n- effort_review_rounds_reported: 0\n- effort_change_class: small\n<!-- ff-effort:end -->\n"
  },
  {
    "number": 412,
    "body": "<!-- ff-effort:begin -->\n- effort_unit: h\n- effort_human_planned: 4.0h\n- effort_ai_planned: 1.0h\n- effort_ai_actual: 1.0h\n- effort_review_rounds: 1\n- effort_review_rounds_reported: \n- effort_change_class: small\n<!-- ff-effort:end -->\n"
  },
  {
    "number": 413,
    "body": "<!-- ff-effort:begin -->\n- effort_unit: h\n- effort_human_planned: 8.0h\n- effort_ai_planned: 2.0h\n- effort_ai_actual: 2.0h\n- effort_wallclock_actual: 1.5h\n- effort_review_rounds: 2\n- effort_review_rounds_reported: 1\n- effort_review_rounds_reported: 3\n- effort_change_class: other\n<!-- ff-effort:end -->\n"
  }
]
JSON
RREKV="$(bash "$REPORT" --input "$RR_EDGE_JSON" --format kv 2>&1)"
_rre_rc=$?
rm -f "$RR_EDGE_JSON"
if [ "$_rre_rc" -ne 0 ]; then
  bad "review-rounds-reported 境界値 fixture で集計器が異常終了した: ${RREKV}"
else
  out_has "$RREKV" "review_rounds_reported_population_all=1" "4j 境界: 0 は欠測ではなく母集団 1 件に入る"
  out_has "$RREKV" "review_rounds_reported_median_all=0.0"   "4j 境界: 0 の中央値は 0.0"
  out_has "$RREKV" "review_rounds_reported_unmeasured=1"     "4j 境界: 空値は未計測 1 件"
  out_has "$RREKV" "review_rounds_reported_malformed=1"      "4j 境界: 新キー重複は新系列で malformed 1 件"
  out_has "$RREKV" "review_rounds_population_all=3"          "4j 境界: 新キー重複が既存の effort_review_rounds を母集団から落とさない"
  out_has "$RREKV" "review_rounds_malformed=0"               "4j 境界: 新キー重複が既存の review_rounds_malformed を増やさない"
  out_has "$RREKV" "wallclock_population_all=1"              "4j 境界: 新キー重複が既存の wallclock を巻き込まない"
  out_has "$RREKV" "wallclock_malformed=0"                   "4j 境界: 新キー重複が既存の wallclock_malformed を増やさない"
fi

echo "検査 4h: 中央値の位置（帯内 / 過小側 / 過大側）を較正トリガの分岐の入力として出す（behavioral）"
# 較正トリガの発火時に「帯を広げる」か「推定手順を直す」かは中央値の位置で決める
# （retrospective の references/effort.md）。3 方向と端・空の母集団を 1 つずつ固定する。
# median-under.json は中心が過小側へずれた分布（p25 1.33 / 中央値 2.25 / p75 2.50。導入先で
# 較正トリガが発火した分布の形を、中央値が上限 2.00 を超える位置へずらしたもの）で、p25〜p75 を包む較正に倒すと帯がずれを吸収してしまう。
MUKV="$(bash "$REPORT" --input "$FIX/median-under.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "median-under fixture で集計器が異常終了した: ${MUKV}"
else
  out_has "$MUKV" "variance_median=2.25" "median-under fixture の中央値 2.25"
  out_has "$MUKV" $'variance_median_position=underestimate\n' "中央値が上限 2.00 を超える分布は過小見積もり側（underestimate）"
fi
out_has "$PKV" $'variance_median_position=overestimate\n' "中央値 0.45 が下限 0.50 未満の分布は過大見積もり側（overestimate）"
out_has "$KV"  $'variance_median_position=in_band\n'      "中央値 1.25 は帯内（in_band）"
MEKV="$(bash "$REPORT" --input "$FIX/median-edge.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "median-edge fixture で集計器が異常終了した: ${MEKV}"
else
  out_has "$MEKV" "variance_median=2.00" "median-edge fixture の中央値は上限ちょうど 2.00"
  out_has "$MEKV" $'variance_median_position=in_band\n' "中央値が上限ちょうどなら帯内（variance_out_of_band と同じ閉区間）"
fi
MLKV="$(bash "$REPORT" --input "$FIX/median-lower-edge.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "median-lower-edge fixture で集計器が異常終了した: ${MLKV}"
else
  out_has "$MLKV" "variance_median=0.50" "median-lower-edge fixture の中央値は下限ちょうど 0.50"
  out_has "$MLKV" $'variance_median_position=in_band\n' "中央値が下限ちょうどでも帯内（下限側も閉区間）"
fi
EMPTY_JSON="$(mktemp)" || { echo "✗ 一時ファイルを作成できません" >&2; exit 1; }
printf '[]\n' > "$EMPTY_JSON"
EKV="$(bash "$REPORT" --input "$EMPTY_JSON" --format kv 2>&1)"
ETXT="$(bash "$REPORT" --input "$EMPTY_JSON" 2>&1)"
rm -f "$EMPTY_JSON"
out_lacks "$ETXT" "中央値の位置" "母集団 0 件の text 形式は中央値の位置を出さない（空の分布を帯内と書かない）"
out_has "$EKV" $'variance_median_position=(unmeasured)\n' "母集団 0 件では (unmeasured)（中央値 0 を過大側と読まない）"
MUTXT="$(bash "$REPORT" --input "$FIX/median-under.json" 2>&1)"
if [ $? -ne 0 ]; then
  bad "median-under fixture の text 形式で集計器が異常終了した: ${MUTXT}"
else
  out_has "$MUTXT" "中央値の位置:   過小見積もり側（中央値 > 2.00。帯を広げず推定手順を直す）" "text 形式に中央値の位置と行動が出る（過小側）"
fi
out_has "$PTXT" "中央値の位置:   過大見積もり側（中央値 < 0.50。帯を広げず推定手順を直す）" "text 形式に中央値の位置と行動が出る（過大側）"
ITXT="$(bash "$REPORT" --input "$FIX/issues.json" 2>&1)"
out_has "$ITXT" "中央値の位置:   帯内" "text 形式に中央値の位置が出る（帯内）"

echo "検査 4i: 加算予定（effort_ai_planned_added）を乖離率の分母に足す（behavioral）"
# fixture（30 件）: 401 は起票時 4.5h + 加算 3.0h に実績 13.0h（足さないと 2.89 で帯の外、足すと 1.73）。402 は
# 加算行 2 本（+2.0h / +1.0h）を合計する（last-wins で読むと 4.0 ÷ 2.0 = 2.00）。403 は加算行なし（従来と同じ）。
# 404 は宣言の無い旧 d ブロックの +0.5d を ×8 で足す（×8 しないで足すと 8.0 ÷ 4.5 = 1.78、足さないと 2.00）。
# 読める形: 410 注記の無い +1.0h（値の後ろが行末）/ 423 注記の中の内訳と入れ子の括弧 / 424 半角の (注記) /
# 425 全角空白の後の注記。疑わない形: 420 はブロックの外の散文・行全体を inline code で引いた箇条・「例:」の行、
# 429 はブロックの外のコードフェンスの中の書式の例と、キーで始まるだけの散文の箇条。読めない加算行は 18 件で、
# 乖離率の母集団からだけ外して名指しする: 405 宣言 h に d の値 / 406 先頭の + が無い / 408 単位の直後に英字 /
# 409 正でない値 / 411 読めない行の後に読める行（前の読めない行は消えない）/ 412 1 行に 2 つの値 / 413 単位の
# 直後に数字 / 414 空の値 / 415 宣言の無い旧ブロックに h の値 / 417 字下げ / 418 全角コロン / 419 end マーカーの
# 後ろ / 421 `*` の箇条 / 422 注記の後ろに 2 つ目の値 / 426 キーをバッククォートで囲む / 427 `+` の箇条 /
# 428 キーの綴りの欠け / 430 閉じていない注記。
# 407（読めない加算行）と 416（読める加算行）は実績が未記入なので予定のみ（hooks/guard-effort-actual.sh と
# finish.sh precheck が写している予定のみの判定は加算行を読まないので、そちらと処分を揃える）。
AKV="$(bash "$REPORT" --input "$FIX/planned-added.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "planned-added fixture で集計器が異常終了した: ${AKV}"
else
  out_has "$AKV" "issues_scanned=30"           "planned-added fixture は 30 件"
  out_has "$AKV" "population=28"               "読めない加算行の Issue も実績の母集団には残す（407 / 416 の予定のみ 2 件だけを外す）"
  out_has "$AKV" "excluded_planned_only=2"     "実績が未記入なら加算行の読める・読めないにかかわらず予定のみ（407 / 416）"
  out_has "$AKV" "excluded_malformed=0"        "加算行の重複（402 の 2 本）・読めない加算行を書式不正にしない"
  out_has "$AKV" "excluded_unit_mismatch=0"    "加算行の単位の食い違い（405 / 415）は Issue 全体の単位の食い違いにしない"
  out_has "$AKV" "compression_pairs=28"        "読めない加算行の Issue も圧縮率の対に残す（乖離率の母集団からだけ外す）"
  out_has "$AKV" "human_planned_total=264.0"   "圧縮率の人間予定合計 24 + 4.0d×8 + 8×26 = 264.0h"
  out_has "$AKV" "compression_denominator=181.0" "圧縮率の分母は実績合計と同じ 181.0h（読めない加算行の Issue を含む）"
  out_has "$AKV" "compression_ratio=1.46"      "圧縮率 264.0 ÷ 181.0 = 1.46"
  out_has "$AKV" "variance_population=10"      "乖離率の母集団は加算行を読めた・加算行の無い 10 件（401 / 402 / 403 / 404 / 410 / 420 / 423 / 424 / 425 / 429）"
  out_has "$AKV" "variance_excluded_added_unreadable=18" "読めない加算行の件数"
  out_has "$AKV" $'variance_excluded_added_unreadable_issues=405,406,408,409,411,412,413,414,415,417,418,419,421,422,426,427,428,430\n' "読めない加算行の Issue を番号で名指しする（ブロックの外で言及するだけの 420 / 429 と予定のみの 407 / 416 は含めない）"
  out_has "$AKV" "ai_planned_total=23.0"       "AI 予定合計は乖離率の母集団の起票時の予定 4.5 + 1.0 + 2.0 + 0.5d×8 + 1.0 + 2.0 + 4.5 + 1.0 + 1.0 + 2.0 = 23.0h（読めない加算行の Issue と加算予定を含めない）"
  out_has "$AKV" "ai_planned_added_total=16.0" "加算予定の合計 3.0 + (2.0 + 1.0) + 0.5d×8 + 1.0 + 3.0 + 1.0 + 1.0 = 16.0h（402 を last-wins で読むと 14.0）"
  out_has "$AKV" "ai_planned_added_issues=7"   "加算行を持つ 7 件（読めない加算行の Issue は数えない）"
  out_has "$AKV" "ai_actual_total=181.0"       "AI 実績合計（母集団 28 件。旧 d は ×8）= 181.0h"
  out_has "$AKV" "variance_median=1.00"        "乖離率 1.00 ×9 / 1.73 の中央値 1.00"
  out_has "$AKV" "variance_out_of_band=0"      "加算予定を分母に入れると帯の外は 0 件（入れないと 401・402・410・423 などが帯の外）"
fi
# 401 だけの母集団で、加算予定を足した乖離率そのものを固定する（13.0 ÷ (4.5 + 3.0) = 1.73。足さないと 2.89）
ONE_JSON="$(mktemp)" || { echo "✗ 一時ファイルを作成できません" >&2; exit 1; }
jq '[.[] | select(.number == 401)]' "$FIX/planned-added.json" > "$ONE_JSON"
O1KV="$(bash "$REPORT" --input "$ONE_JSON" --format kv 2>&1)"
rm -f "$ONE_JSON"
out_has "$O1KV" "variance_median=1.73" "401 の乖離率 13.0 ÷ (4.5 + 3.0) = 1.73"
ATXT="$(bash "$REPORT" --input "$FIX/planned-added.json" 2>&1)"
if [ $? -ne 0 ]; then
  bad "planned-added fixture の text 形式で集計器が異常終了した: ${ATXT}"
else
  out_has "$ATXT" "加算予定合計:   16.0h（7 件。乖離率の分母は予定 + 加算予定）" "text 形式に加算予定の合計と件数が出る"
  _h='#'
  out_has "$ATXT" "加算予定の行を読めない Issue が 18 件あります: ${_h}405, ${_h}406, ${_h}408, ${_h}409, ${_h}411, ${_h}412, ${_h}413, ${_h}414, ${_h}415, ${_h}417, ${_h}418, ${_h}419, ${_h}421, ${_h}422, ${_h}426, ${_h}427, ${_h}428, ${_h}430（" "text 形式の警告が読めない加算行の Issue を名指しする"
  out_has "$ATXT" "行頭の「- effort_ai_planned_added:」（半角コロン）" "text 形式の警告が字下げ・全角コロン・ブロックの外でも直す先を案内する"
fi
# 乖離率の母集団が読めない加算行だけで空になった回は、その理由を書く（「予定と実績が揃った Issue が無い」と書かない）
ONLY_BAD_JSON="$(mktemp)" || { echo "✗ 一時ファイルを作成できません" >&2; exit 1; }
jq '[.[] | select(.number == 412)]' "$FIX/planned-added.json" > "$ONLY_BAD_JSON"
OBTXT="$(bash "$REPORT" --input "$ONLY_BAD_JSON" 2>&1)"
rm -f "$ONLY_BAD_JSON"
out_has "$OBTXT" "算出不能（予定と実績が揃った Issue は、すべて加算予定の行を読めないため外しています）" "読めない加算行だけで乖離率の母集団が空になった回は理由を名指しする"
out_lacks "$OBTXT" "予定と実績が揃った Issue がありません" "読めない加算行で空になった回に「揃った Issue が無い」と書かない"
# 加算行の無い母集団は従来の値・表示のまま（互換）
out_has "$KV" "ai_planned_added_total=0.0"                 "加算行の無い母集団の加算予定合計は 0.0"
out_has "$KV" $'variance_excluded_added_unreadable_issues=\n' "加算行の無い母集団は読めない加算行の列挙が空"
out_lacks "$ITXT" "加算予定合計"                            "加算行の無い母集団の text 形式は加算予定の行を出さない（従来の表示のまま）"
out_lacks "$ITXT" "加算予定の行を読めない"                  "加算行の無い母集団の text 形式は読めない加算行の警告を出さない"
# 書式は 1 通り（書く側の estimation.md と書き戻す側の effort.md に同じ行）。式も両方に置く
ADDED_FMT='- effort_ai_planned_added: +N.Nh（YYYY-MM-DD <経路と件数>。<根拠 1 行>）'
contains "$CREATE_ESTIMATION" "$ADDED_FMT" "create-issue（estimation.md）: 加算予定行の書式"
contains "$CLOSE" "$ADDED_FMT" "close-issue（effort.md）: 加算予定行の書式（estimation.md と同じ 1 通り）"
for _f in "$CREATE_ESTIMATION" "$CLOSE"; do
  _n="create-issue（estimation.md）"; [ "$_f" = "$CLOSE" ] && _n="close-issue（effort.md）"
  absent "$_f" 'effort_ai_planned_added: [^+]' \
    "${_n}: 加算予定行の書式が + 始まりの 1 通りだけ" \
    "${_n}: 加算予定行に + 始まりでない別の書式が混ざっている（書式は 1 通り）"
  contains "$_f" '`実績 ÷ (予定 + 加算予定の合計)`' "${_n}: 乖離率の分母に加算予定を足す式"
done
contains "$CREATE_ESTIMATION" "足す時機は、範囲を足した時点（その分の実装を始める前）とする" "estimation.md: 加算予定は範囲を足した時点で足す"
contains "$CREATE_ESTIMATION" "| 作業を部分 PR に分け直す・部分 PR を足す | その時点で、起票時の予定に含まれていない分" "estimation.md: 部分 PR の分け直し・追加の経路（起票時の予定に無い分だけ）"
contains "$CREATE_ESTIMATION" "起票時の範囲を分け直しただけなら、PR を分けて増える固定費だけを足す" "estimation.md: 範囲を分け直しただけなら固定費の増分だけ（二重計上しない）"
contains "$CREATE_ESTIMATION" "**範囲が縮んだときは、負の値の行で引かない**" "estimation.md: 範囲の縮小は加算予定で引かない"
contains "$CLOSE" "**今回の PR で実装した追加分の加算予定行を、マージ直前に後から書き足さない**" "effort.md: 実装済みの追加分を後付けで足さない"
contains "$CLOSE" "起票時の予定に含まれていない後続分" "effort.md: Refs 運用で足すのは起票時の予定に無い後続分だけ"
contains "$CLOSE" "2 回目の送信が通った後に、工数ブロックだけを変える送信" "effort.md: スコープ変更の加算予定行は 2 回目の送信の後に足す"
contains "$REPORT" 'else if (key == "effort_ai_planned_added")' "effort-report.sh: 加算予定のキーを読む行"
# 書く側（コメントで AC・作業を足す経路）が目安を添える
contains "$PLUGIN_ROOT/skills/out-of-scope-issue/references/consolidation.md" "追記分の予定（目安）" "out-of-scope-issue（consolidation.md）: 統合のコメントに追記分の予定の目安を書く"
contains "$PLUGIN_ROOT/skills/retrospective/references/filing.md" "追記分の予定（目安）" "retrospective（filing.md）: bundle へのコメント追記に追記分の予定の目安を添える"
# 補正元で見積もった Issue は、帯の内外にかかわらず実績の内訳と範囲の変化を残す（減じた比の当否を読むため）
contains "$CLOSE" '**補正元で見積もった Issue の書き戻し**: `effort_basis` に補正元の Issue 番号がある Issue' "effort.md: 補正元で見積もった Issue の書き戻し"
contains "$CLOSE" "帯の内外にかかわらず、\`effort_evidence\` に実績の内訳（実装分とレビュー対応分）と、着手後の範囲の変化の有無" "effort.md: 補正元で見積もった Issue は帯の内外にかかわらず内訳と範囲の変化を書く"
contains "$CREATE_ESTIMATION" "**補正元で見積もった Issue の完了時の記録**" "estimation.md: 補正元の節から完了時の記録を指す"

echo "検査 4c: 既定の出力形式（text）が実行できる"
TXT="$(bash "$REPORT" --input "$FIX/issues.json" 2>&1)"
if [ $? -ne 0 ]; then
  bad "text 形式で異常終了した: ${TXT}"
else
  out_has "$TXT" "圧縮率:         3.81 倍" "text 形式の圧縮率が kv と一致"
  out_has "$TXT" "除外が過半を占めます"     "除外が過半のときの警告が出る"
  out_has "$TXT" "綴り・字下げ・行末空白"   "マーカー綴りずれの警告が出る"
fi

echo "検査 4d: suspect の近傍検出がマーカー形の行に限る + 該当 Issue を名指しする（behavioral）"
# 件数だけの警告は「読み手が直す対象を特定できない」ため、実測で 3 回連続同じ警告を
# 受け取っても直せなかった。逆に ff-effort を含む行をすべて疑うと、ブロックの外で
# その語を説明している散文・AC・表を持つ Issue（工数 KPI 計測基盤そのものの Issue が
# 実例）が疑われ、警告を消す唯一の手段が「正しい原文からその語を削る」になる。
# 両側を 1 つの fixture で同時に固定する: 名指しが出ること / 散文だけの言及は数えないこと。
SKV="$(bash "$REPORT" --input "$FIX/suspect.json" --format kv 2>&1)"
if [ $? -ne 0 ]; then
  bad "suspect fixture で集計器が異常終了した: ${SKV}"
else
  out_has  "$SKV" "suspect_marker=4"     "マーカー形の 4 件だけを疑う（綴りずれ・字下げ・行末空白・空白落ち）"
  # 末尾の改行まで含めて照合する。改行が無いと `…,206` は `…,206,207` にも一致し、
  # 疑いが 1 件増える退行を「列挙が正しい」と読んでしまう
  out_has  "$SKV" $'suspect_marker_issues=202,203,204,206\n' "疑わしい Issue 番号を機械可読に列挙する（列挙はこの 4 件で終わる）"
  out_lacks "$SKV" "suspect_marker=5"    "散文・AC・表での言及を suspect に数えない"
  # 誤検出を消すために block の解釈まで壊していないこと。散文で言及している Issue も
  # 正しいブロックを持つなら通常どおり母集団に入る（#201 + #205 の 2 件）
  out_has  "$SKV" "population=2"         "散文で言及している Issue のブロックは通常どおり集計される"
fi
STXT="$(bash "$REPORT" --input "$FIX/suspect.json" 2>&1)"
if [ $? -ne 0 ]; then
  bad "suspect fixture の text 形式で集計器が異常終了した: ${STXT}"
else
  # 閉じ括弧まで含めて照合する（列挙がこの 4 件で終わることを固定する）
  out_has   "$STXT" "4 件あります: #202, #203, #204, #206（" "警告が件数だけでなく該当 Issue 番号を列挙する"
  out_lacks "$STXT" "#201" "散文で ff-effort に言及しているだけの Issue が名指しに現れない"
  out_lacks "$STXT" "#205" "正しく書けている Issue が名指しに現れない"
  out_lacks "$STXT" "#207" "1 行に 2 個以上のコメントがある行（間の散文の言及）を名指ししない"
fi

echo "検査 5: close-issue はブロック不在で fail-open する"
contains "$CLOSE_MAIN" "ブロック不在のためスキップ" "スキップ時の報告文言"
contains "$CLOSE_MAIN" "マージは止めない" "マージを止めない旨"

echo "検査 5b: 配備の行（effort_deploy）は必須・未記入は close-issue が指摘・集計器は読まない"
# 書く側（create-issue の雛形）・指摘する側（close-issue の reference）・判定器（effort-report.sh
# --deploy-check）の 3 箇所の照合と、判定器の behavioral。雛形の行をそのまま判定器へ当てるので、
# 雛形のプレースホルダの形を変えて判定器が「記入済み」と読むようになるドリフトも赤になる。
contains "$CREATE" "- effort_deploy: " "create-issue: 雛形に配備の行がある"
contains "$CREATE" "なし（コードのみ・反映を伴わない）" "create-issue: 反映を伴わない変更の「なし」の書き方"
contains "$CLOSE" "--deploy-check" "close-issue: 配備の行の判定器を呼ぶ"
contains "$CLOSE" "配備の行が未記入" "close-issue: 未記入の指摘文言"
contains "$CLOSE" "- effort_deploy: " "close-issue: 書き戻し例のブロックに配備の行がある"
contains "$REPORT" "--deploy-check" "effort-report.sh: --deploy-check モード"
DTMP="$(mktemp -d)" || { echo "✗ 一時ディレクトリを作成できません" >&2; exit 1; }
_deploy() { bash "$REPORT" --deploy-check "$1" 2>/dev/null; }
# 雛形のブロック（begin〜end）を create-issue から切り出す。切り出せなければ判定器の検査が成立しない
awk -v b="$BEGIN_MARK" -v e="$END_MARK" '$0 == b { grab = 1 } grab { print } $0 == e { grab = 0 }' "$CREATE" > "$DTMP/tmpl.md"
if awk -v b="$BEGIN_MARK" '$0 == b { n++ } END { exit !(n == 1) }' "$DTMP/tmpl.md" \
   && awk '/^- effort_deploy: / { n++ } END { exit !(n == 1) }' "$DTMP/tmpl.md"; then
  _d="$(_deploy "$DTMP/tmpl.md")"
  [ "$_d" = "effort_deploy=unfilled" ] && ok "5b: 雛形のままの配備の行は unfilled（指摘対象）" \
    || bad "5b: 雛形のままの配備の行の判定が期待と違う: [${_d}]（期待 effort_deploy=unfilled）"
  awk '/^- effort_deploy: / { print "- effort_deploy: なし（コードのみ・反映を伴わない）"; next } { print }' "$DTMP/tmpl.md" > "$DTMP/none.md"
  _d="$(_deploy "$DTMP/none.md")"
  [ "$_d" = "effort_deploy=present" ] && ok "5b: 「なし（コードのみ・反映を伴わない）」は記入済み（指摘しない）" \
    || bad "5b: 「なし」の明示の判定が期待と違う: [${_d}]（期待 effort_deploy=present）"
  awk '/^- effort_deploy: / { print "- effort_deploy: 実装者が本番 Worker へ反映し、成否は実装者が本番ログで確認する"; next } { print }' "$DTMP/tmpl.md" > "$DTMP/filled.md"
  _d="$(_deploy "$DTMP/filled.md")"
  [ "$_d" = "effort_deploy=present" ] && ok "5b: 担当と確認方法を書いた配備の行は記入済み" \
    || bad "5b: 記入済みの判定が期待と違う: [${_d}]（期待 effort_deploy=present）"
  # 新キーを消すと指摘が出る（DoD の「新キーを消す」操作を fixture 側で固定する）
  awk '!/^- effort_deploy: /' "$DTMP/filled.md" > "$DTMP/missing.md"
  _d="$(_deploy "$DTMP/missing.md")"
  [ "$_d" = "effort_deploy=missing" ] && ok "5b: 配備の行を消したブロックは missing（指摘対象）" \
    || bad "5b: 配備の行が無いブロックの判定が期待と違う: [${_d}]（期待 effort_deploy=missing）"
  awk '/^- effort_deploy: / { print "- effort_deploy: (未記入)"; next } { print }' "$DTMP/tmpl.md" > "$DTMP/unset.md"
  _d="$(_deploy "$DTMP/unset.md")"
  [ "$_d" = "effort_deploy=unfilled" ] && ok "5b: (未記入) は unfilled" || bad "5b: (未記入) の判定が期待と違う: [${_d}]"
  awk '{ print } /^- effort_deploy: / { print }' "$DTMP/filled.md" > "$DTMP/dup.md"
  _d="$(_deploy "$DTMP/dup.md")"
  [ "$_d" = "effort_deploy=malformed" ] && ok "5b: 配備の行の重複は malformed" || bad "5b: 重複の判定が期待と違う: [${_d}]"
  # 値が空（キーの後ろに何も無い）
  awk '/^- effort_deploy: / { print "- effort_deploy:"; next } { print }' "$DTMP/tmpl.md" > "$DTMP/empty.md"
  _d="$(_deploy "$DTMP/empty.md")"
  [ "$_d" = "effort_deploy=unfilled" ] && ok "5b: 値が空の配備の行は unfilled" || bad "5b: 空値の判定が期待と違う: [${_d}]"
  # 全角空白に挟まれた全角括弧の（未記入）
  awk '/^- effort_deploy: / { print "- effort_deploy:　（未記入）　"; next } { print }' "$DTMP/tmpl.md" > "$DTMP/fullwidth.md"
  _d="$(_deploy "$DTMP/fullwidth.md")"
  [ "$_d" = "effort_deploy=unfilled" ] && ok "5b: 全角空白 + 全角括弧の（未記入）は unfilled" || bad "5b: 全角の（未記入）の判定が期待と違う: [${_d}]"
  # 閉じていないブロック（end 行の欠落）
  awk -v e="$END_MARK" '$0 != e' "$DTMP/filled.md" > "$DTMP/unclosed.md"
  _d="$(_deploy "$DTMP/unclosed.md")"
  [ "$_d" = "effort_deploy=malformed" ] && ok "5b: end の無いブロックは malformed" || bad "5b: 未閉鎖の判定が期待と違う: [${_d}]"
  # end だけの本文（begin より前の end。集計本体も malformed と扱う形）
  printf '本文\n%s\n' "$END_MARK" > "$DTMP/endonly.md"
  _d="$(_deploy "$DTMP/endonly.md")"
  [ "$_d" = "effort_deploy=malformed" ] && ok "5b: end だけの本文は malformed（noblock へ倒さない）" || bad "5b: end だけの本文の判定が期待と違う: [${_d}]"
  # 統合: close-issue の reference の照合手順（手順 5a の中で本文を .orig.md へ保存してから当てる）を
  # そのまま抽出して走らせ、記入済みの本文で present が出ること（入力未作成の unavailable にならない）
  awk '/^## 配備の行/ { sec = 1; next } sec && /^## / { sec = 0 } sec && /^```bash$/ { f = 1; next } sec && f && /^```$/ { f = 0; exit } sec && f { print }' "$CLOSE" > "$DTMP/step.sh"
  mkdir -p "$DTMP/bin" "$DTMP/tmp"
  printf '#!/bin/sh\ncat "%s"\n' "$DTMP/filled.md" > "$DTMP/bin/gh"; chmod +x "$DTMP/bin/gh"
  if grep -F '/tmp/' "$DTMP/step.sh" >/dev/null; then
    # /tmp の直書きは Windows（Git Bash）で python / node / ホストのファイル編集機能と置き場所が
    # 食い違う。走らせると TMPDIR の外へ書くので、実行せずに赤にする
    bad "5b: close-issue の照合手順が /tmp を直書きしている（作業ディレクトリ W を \${TMPDIR:-/tmp} から求める形に戻すこと）"
  elif awk '/--deploy-check/ { d++ } /gh issue view/ { s++ } END { exit !(d == 1 && s == 1) }' "$DTMP/step.sh"; then
    _step="$(cat "$DTMP/step.sh")"
    _d="$(PATH="$DTMP/bin:$PATH" TMPDIR="$DTMP/tmp" ISSUE_URL=x ISSUE_NUMBER=5 FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" bash -c "$_step" 2>/dev/null)"
    [ "$_d" = "effort_deploy=present" ] && ok "5b: close-issue の照合手順を 5a の位置で単独実行して present（.orig.md を先に保存している）" \
      || bad "5b: close-issue の照合手順の単独実行が期待と違う: [${_d}]（期待 effort_deploy=present）"
    # 初回に確保した私有領域の実パスを記録し、5b は同じ実値へ取り直す。
    # 固定名を再構築したり、後続呼び出しで再確保して別の領域へ移ったりしない。
    _saved="$(find "$DTMP/tmp" -name issue-body-5.orig.md -type f)"
    if [ -n "$_saved" ] && [ -s "$_saved" ] && [ "$(dirname "$_saved")" != "$DTMP/tmp/close-issue-5" ]; then
      ok "5b: 本文は排他的に確保した私有ディレクトリへ保存される"
    else
      bad "5b: 私有ディレクトリの本文を確認できない"
    fi
    # gh の取得失敗（stub が非 0）: 今回の私有領域に残る空ファイルを noblock と読まず
    # unavailable を報告する。この検査は過去の別領域の再利用を測るものではない。
    printf '#!/bin/sh\nexit 1\n' > "$DTMP/bin/gh"
    _d="$(PATH="$DTMP/bin:$PATH" TMPDIR="$DTMP/tmp" ISSUE_URL=x ISSUE_NUMBER=5 FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" bash -c "$_step" 2>/dev/null)"
    [ "$_d" = "effort_deploy=unavailable" ] && ok "5b: 照合手順で gh が失敗したら unavailable（空の本文を noblock と読まない）" \
      || bad "5b: gh 失敗時の照合手順の出力が期待と違う: [${_d}]（期待 effort_deploy=unavailable）"
    # 作業ディレクトリを作れない（TMPDIR が通常ファイルの下）: 任意の照合なので止めず unavailable・exit 0
    printf '#!/bin/sh\ncat "%s"\n' "$DTMP/filled.md" > "$DTMP/bin/gh"
    : > "$DTMP/notdir"
    _d="$(PATH="$DTMP/bin:$PATH" TMPDIR="$DTMP/notdir" ISSUE_URL=x ISSUE_NUMBER=5 FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" bash -c "$_step" 2>/dev/null)"; _rc=$?
    [ "$_d" = "effort_deploy=unavailable" ] && [ "$_rc" = "0" ] && ok "5b: 作業ディレクトリを作れない回は unavailable・exit 0（止めない）" \
      || bad "5b: 作業ディレクトリを作れない回の出力が期待と違う: [${_d}] rc=${_rc}（期待 effort_deploy=unavailable / 0）"
    # cygpath の分岐（WSL / Linux には cygpath が無く、素のままでは通らない）: stub に -m の変換結果を
    # 返させ、本文がその変換後のディレクトリへ保存されることを確かめる。-m 以外で呼ばれたら stub は非 0
    mkdir -p "$DTMP/cyg" "$DTMP/conv"
    printf '#!/bin/sh\n[ "$1" = "-m" ] || exit 9\nprintf "%%s\\n" "%s"\n' "$DTMP/conv" > "$DTMP/cyg/cygpath"; chmod +x "$DTMP/cyg/cygpath"
    _d="$(PATH="$DTMP/cyg:$DTMP/bin:$PATH" TMPDIR="$DTMP/tmp" ISSUE_URL=x ISSUE_NUMBER=5 FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" bash -c "$_step" 2>/dev/null)"
    [ "$_d" = "effort_deploy=present" ] && [ -s "$DTMP/conv/issue-body-5.orig.md" ] && ok "5b: cygpath がある環境では -m で変換した作業ディレクトリへ保存する" \
      || bad "5b: cygpath -m の変換結果を使っていない: [${_d}]（期待 effort_deploy=present と \$DTMP/conv/issue-body-5.orig.md）"
    # cygpath が失敗したら、その出力を W に使わず unavailable・exit 0。stub は実在する変換先らしい値を
    # 出してから非 0 で終わる（何も出さない stub だと、空の W の書き込み先＝ルート直下が Linux では
    # 書けずに同じ unavailable へ落ち、終了コードを見ない形を区別できない）
    printf '#!/bin/sh\nprintf "%%s\\n" "%s"\nexit 1\n' "$DTMP/conv" > "$DTMP/cyg/cygpath"
    _d="$(PATH="$DTMP/cyg:$DTMP/bin:$PATH" TMPDIR="$DTMP/tmp" ISSUE_URL=x ISSUE_NUMBER=5 FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" bash -c "$_step" 2>/dev/null)"; _rc=$?
    [ "$_d" = "effort_deploy=unavailable" ] && [ "$_rc" = "0" ] && ok "5b: cygpath が失敗したら空の作業ディレクトリで進まず unavailable・exit 0" \
      || bad "5b: cygpath 失敗時の出力が期待と違う: [${_d}] rc=${_rc}（期待 effort_deploy=unavailable / 0）"
  else
    bad "5b: close-issue の reference から照合手順（本文の取得 1 行 + --deploy-check 1 行）を抽出できません"
  fi
  # 2 組目のブロック・閉じたブロックの後の余分な end は、どの値を読むべきか決まらないので malformed
  # 2 組目は配備の行を持たない形にする（両方に持たせるとキーの重複で malformed になり、2 組目の検出を測れない）
  { cat "$DTMP/filled.md"; printf '%s\n- effort_unit: h\n%s\n' "$BEGIN_MARK" "$END_MARK"; } > "$DTMP/twoblocks.md"
  _d="$(_deploy "$DTMP/twoblocks.md")"
  [ "$_d" = "effort_deploy=malformed" ] && ok "5b: 2 組目のブロックは malformed" || bad "5b: 2 組目のブロックの判定が期待と違う: [${_d}]"
  { cat "$DTMP/filled.md"; printf '%s\n' "$END_MARK"; } > "$DTMP/extraend.md"
  _d="$(_deploy "$DTMP/extraend.md")"
  [ "$_d" = "effort_deploy=malformed" ] && ok "5b: 閉じたブロックの後の余分な end は malformed" || bad "5b: 余分な end の判定が期待と違う: [${_d}]"
else
  bad "5b: create-issue の雛形からブロック（配備の行 1 行を含む）を切り出せません"
fi
# 針が当たらない入力: ブロック不在は noblock（指摘しない = 5a のスキップ）、読めない本文は
# unavailable（present へ倒さない）。どちらも exit 0（マージを止めない）
printf 'ブロックの無い本文\n' > "$DTMP/noblock.md"
_d="$(_deploy "$DTMP/noblock.md")"
[ "$_d" = "effort_deploy=noblock" ] && ok "5b: ブロック不在は noblock" || bad "5b: ブロック不在の判定が期待と違う: [${_d}]"
_d="$(bash "$REPORT" --deploy-check "$DTMP/does-not-exist.md" 2>/dev/null)"; _rc=$?
[ "$_d" = "effort_deploy=unavailable" ] && [ "$_rc" = "0" ] && ok "5b: 読めない本文は unavailable・exit 0（記入済みへ倒さない・止めない）" \
  || bad "5b: 読めない本文の判定が期待と違う: [${_d}] rc=${_rc}"
bash "$REPORT" --deploy-check "$DTMP/noblock.md" --issue-metrics 1 >/dev/null 2>&1
[ "$?" = "2" ] && ok "5b: --deploy-check と --issue-metrics の同時指定は exit 2" || bad "5b: 同時指定が使い方の誤りにならない"
# 集計側のオプション（--input / --format）との併用も黙って無視せず exit 2
_d="$(bash "$REPORT" --deploy-check "$DTMP/noblock.md" --input "$FIX/issues.json" --format kv 2>/dev/null)"; _rc=$?
[ "$_rc" = "2" ] && [ -z "$_d" ] && ok "5b: --deploy-check と --input / --format の同時指定は exit 2（判定も集計も出さない）" \
  || bad "5b: --deploy-check と --input の同時指定が期待と違う: rc=${_rc} out=[${_d}]"
# 集計器は新キーを無視する: 既存 fixture の全ブロックへ配備の行を足しても kv 出力が 1 字も変わらない
_ins="$(jq '[.[] | (.body // "") | [scan("<!-- ff-effort:begin -->\n")] | length] | add' "$FIX/issues.json" 2>/dev/null)"
jq '[.[] | .body = ((.body // "") | gsub("<!-- ff-effort:begin -->\n"; "<!-- ff-effort:begin -->\n- effort_deploy: なし（コードのみ・反映を伴わない）\n"))]' \
  "$FIX/issues.json" > "$DTMP/issues-deploy.json" 2>/dev/null
_kv_without="$(bash "$REPORT" --input "$FIX/issues.json" --format kv 2>/dev/null)"
_kv_with="$(bash "$REPORT" --input "$DTMP/issues-deploy.json" --format kv 2>/dev/null)"
if [ "${_ins:-0}" -ge 1 ] 2>/dev/null && [ -n "$_kv_without" ]; then
  [ "$_kv_with" = "$_kv_without" ] && ok "5b: 既存 fixture の ${_ins} ブロックへ配備の行を足しても集計（kv 全行）が変わらない" \
    || bad "5b: 配備の行の有無で集計が変わった（新キーを無視していない）"
  out_has "$_kv_with" "population=6" "5b: 配備の行ありの fixture でも母集団 6 件（検査 4 と同じ）"
else
  bad "5b: 配備の行の注入が成立していない（挿入箇所 ${_ins:-?} / 集計出力の有無）"
fi
rm -rf "$DTMP"

echo "検査 6: create-issue の「非対話モードでも工数は推定してよい」非対称"
contains "$CREATE" "非対話モードでも推定してよい" "非対称の明示"
contains "$CREATE" "ask モード" "確認はオプトインである旨"

echo "検査 7: 差分述語が許可範囲を超えない（behavioral・本 suite の最重要）"
_judge2() { bash "$JUDGE" "$1" "$2" >/dev/null 2>&1; echo $?; }
_judge()  { _judge2 "$FIX/body-base.md" "$1"; }
[ "$(_judge "$FIX/body-checkbox.md")" = "0" ] \
  && ok "(a) チェックボックスの状態変更のみ → 許可" || bad "(a) チェックボックスの状態変更が許可されない"
[ "$(_judge "$FIX/body-block.md")" = "0" ] \
  && ok "(b) ff-effort ブロック内のみの変更（行追加含む） → 許可" || bad "(b) ブロック内の変更が許可されない"
[ "$(_judge "$FIX/body-both.md")" = "0" ] \
  && ok "(a)+(b) 同時 → 許可" || bad "(a)+(b) 同時が許可されない"
[ "$(_judge "$FIX/body-outside.md")" = "1" ] \
  && ok "(c) マーカーより外の本文変更 → 拒否" || bad "(c) マーカー外の変更が拒否されない（緩和が効きすぎ）"
[ "$(_judge "$FIX/body-marker-removed.md")" = "2" ] \
  && ok "(d) マーカー行の削除 → 検査不成立として拒否" || bad "(d) マーカー行の削除が拒否されない"
# (d) が fixture 消失でも通ってしまわないよう、拒否の【理由】まで見る
DOUT="$(bash "$JUDGE" "$FIX/body-base.md" "$FIX/body-marker-removed.md" 2>&1)"
out_has "$DOUT" "マーカーの構成が不正です" "(d) の exit 2 が「ファイル不在」ではなくマーカー構成の破損によるもの"
# (f) 順序逆転。件数の一致は「対応」ではない。end が begin より前だと begin 以降が
#     EOF まで不可視になり、マーカーの【外】の末尾本文を無制限に編集できる
[ "$(_judge2 "$FIX/body-reversed-base.md" "$FIX/body-reversed-new.md")" = "2" ] \
  && ok "(f) 逆順マーカー（end → begin）→ 検査不成立として拒否" \
  || bad "(f) 逆順マーカーで末尾本文の任意編集が通過する"
[ "$(_judge "$FIX/body-unclosed.md")" = "2" ] \
  && ok "(g) 未閉鎖ブロック（begin のみ）→ 拒否" || bad "(g) 未閉鎖ブロックが拒否されない"
# (h) 述語の【入力】の健全性。baseline は検査される側が作るので、先に編集してから
#     コピーすると 2 ファイルが同一になり、検査は何もせず exit 0 を返す
[ "$(_judge2 "$FIX/body-base.md" "$FIX/body-base.md")" = "2" ] \
  && ok "(h) baseline と変更後が同一 → 検査不成立として拒否" \
  || bad "(h) baseline が編集後のコピーでも exit 0 を返す（検査が空振りする）"
EMPTY="$(mktemp)" || { echo "✗ 一時ファイルを作成できません" >&2; exit 1; }
[ "$(_judge2 "$EMPTY" "$FIX/body-base.md")" = "2" ] \
  && ok "(i) baseline が空 → 検査不成立として拒否" || bad "(i) 空の baseline で exit 0 を返す"
rm -f "$EMPTY"
[ "$(_judge2 "$FIX/body-collision-base.md" "$FIX/body-collision-new.md")" = "1" ] \
  && ok "(e) マスク語彙と衝突する本文の全書き換え → 拒否（退行の早期警報）" \
  || bad "(e) マスク語彙と衝突する本文の全書き換えが通過する"
contains "$CLOSE_MAIN" "check-issue-body-diff.sh" "close-issue が判定器を呼んでいる（目視判定に戻していない）"
contains "$CLOSE_MAIN" 'FF_DEV_TOOLKIT_ROOT:?' "close-issue の判定器呼び出しが未解決ルートで fail-closed"
contains "$CLOSE_MAIN" "上記以外" "close-issue が列挙外の終了コード（起動失敗等）を検査不成立として扱う"
# 5b・6 は先に記録した私有領域の実値を明示して受け取り、再確保しない。
_n="$(grep -cF ': "${W:?' "$CLOSE_MAIN")"
[ "${_n:-0}" -eq 2 ] && ok "close-issue の 5b・6 は記録済み W の明示を要求する" \
  || bad "close-issue の W 引き継ぎ契約が欠けている"
contains "$CLOSE_MAIN" 'mktemp も再実行しない' "close-issue は同じ私有領域の寿命を維持する"
absent "$CLOSE_MAIN" '/tmp/' "close-issue の SKILL.md に /tmp 直書きのパスが無い" \
  "close-issue の SKILL.md が /tmp を直書きしている"
absent "$CLOSE" '/tmp/' "close-issue の references/effort.md に /tmp 直書きのパスが無い" \
  "close-issue の references/effort.md が /tmp を直書きしている"
S6TMP="$(mktemp -d)" || exit 1
awk '/^### 6[.]/ { sec = 1; next } sec && /^### / { sec = 0 } sec && /^```bash$/ { f = 1; next } sec && f && /^```$/ { exit } sec && f { print }' "$CLOSE_MAIN" > "$S6TMP/step6.sh"
mkdir -p "$S6TMP/bin" "$S6TMP/tmp"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s"\n' "$S6TMP/gh-args" > "$S6TMP/bin/gh"; chmod +x "$S6TMP/bin/gh"
_exp="$(mktemp -d "$S6TMP/tmp/close-issue-5.XXXXXX")" || exit 1
if command -v cygpath >/dev/null 2>&1; then _exp="$(cygpath -m "$_exp")" || exit 1; fi
printf '%s\n' report >"$_exp/close-issue-report-5.md"
if grep -F 'gh issue comment' "$S6TMP/step6.sh" >/dev/null; then
  env W="$_exp" PATH="$S6TMP/bin:$PATH" TMPDIR="$S6TMP/tmp" ISSUE_URL=x ISSUE_NUMBER=5 bash "$S6TMP/step6.sh" >/dev/null 2>&1; _rc=$?
  if [ "$_rc" = 0 ] && grep -qxF -- "$_exp/close-issue-report-5.md" "$S6TMP/gh-args" 2>/dev/null; then
    ok "close-issue 手順 6 は別の呼び出しでも記録済みの私有領域の報告を渡す"
  else
    bad "close-issue 手順 6 が記録済みの報告を渡せない"
  fi
  rm -f "$S6TMP/gh-args"
  env -u W PATH="$S6TMP/bin:$PATH" ISSUE_URL=x ISSUE_NUMBER=5 bash "$S6TMP/step6.sh" >/dev/null 2>&1; _rc=$?
  if [ "$_rc" -ne 0 ] && [ ! -e "$S6TMP/gh-args" ]; then
    ok "close-issue 手順 6 は W 不在で送信しない"
  else
    bad "close-issue 手順 6 が W を失ったまま送信した"
  fi
else
  bad "close-issue 手順 6 の送信フェンスを抽出できません"
fi
rm -rf "$S6TMP"

echo "検査 8: カテゴリ語彙が配布テンプレと自リポで一致する"
_norm_cat() { awk '/^\| `estimation`/ { gsub(/[ \t]+/, " "); print; exit }' "$1"; }
T_ROW="$(_norm_cat "$TMPL_PLAYBOOK")"
if [ -z "$T_ROW" ]; then
  bad "estimation の行が配布テンプレに無い"
elif [ -f "$REPO_PLAYBOOK" ]; then
  R_ROW="$(_norm_cat "$REPO_PLAYBOOK")"
  if [ "$T_ROW" = "$R_ROW" ]; then
    ok "estimation の行が両 PLAYBOOK で一致"
  else
    bad "estimation の行が一致しない（テンプレ='${T_ROW}' / 自リポ='${R_ROW}'）"
  fi
else
  # 公開リポジトリはリポジトリ側 docs/ を持たない。対象不在は ok に数えない
  skip "自リポ側 PLAYBOOK が無いため両者の一致は未検査（配布物のみ確認）"
fi
contains "$TMPL_PLAYBOOK" "件数上限 20 件" "配布テンプレに件数上限 20 件の契約"
# 「機械検査する」が配布先でも成り立つかのごまかしを禁じる。検査の所在を書くこと
contains "$TMPL_PLAYBOOK" "提供元リポジトリ" "配布テンプレが機械検査の所在を明示している"
if [ -f "$REPO_PLAYBOOK" ]; then
  contains "$REPO_PLAYBOOK" "件数上限 20 件" "自リポ PLAYBOOK にも件数上限 20 件（片側書き換えを防ぐ）"
else
  skip "自リポ側 PLAYBOOK が無いため件数上限の記載は未検査"
fi

echo "検査 9: create-issue（references/estimation.md）に 3 層すべての参照経路がある"
contains "$CREATE_ESTIMATION" 'estimation` カテゴリ' "知見層: estimation カテゴリを明示して引く"
contains "$CREATE_ESTIMATION" "OBSERVATIONS.md" "パターン層: 観測台帳を引く"
contains "$CREATE_ESTIMATION" "--state closed" "データ層: closed Issue の実績を引く"
contains "$CREATE_ESTIMATION" "Kind: keep" "パターン層で keep も見る（片側参照にしない）"

echo "検査 9b: レビュー対応分の既定値が fix の中身で分岐する（references/estimation.md）"
# 既定値 1 本（実装分と同額）は、文言の再置換で済む PR では過大側へ、新設ガードでは過小側へ
# 系統的に倒れた（OBS-160 / 導入先の観測台帳）。分岐の問い・各行の比率・並列と再掲文書の積み方を固定する。
contains "$CREATE_ESTIMATION" "レビュー指摘の fix が実装・ゲートのロジックの作り直しを伴うか" "既定値の前に fix の中身を問う"
# 前提・契約の行、着手時の入口、提案目安と時間比の境界をそれぞれ無条件で検査する。
contains "$CREATE_ESTIMATION" '| 前提・契約（書き込みの意味論・規範・金額・失敗経路の追加）を変え、下流の等式が一斉に動く | 実装分の **1.5〜2 倍**（2 巡を前提） |' "前提・契約の変更は実装分の1.5〜2倍・二巡前提の行"
contains "$CREATE_ESTIMATION" '着手時に「この PR の主張（変える前提・契約）は何か、外れたら何が起きるか」を 1 行で書けるかを判定の入口にする。' "着手時に変える主張と外れた場合を一行で確認"
contains "$CREATE_ESTIMATION" '倍率は観測に基づく目安で、独立に計測したレビュー時間の比ではない' "契約変更の倍率を実測時間比と混同しない"
contains "$CREATE_ESTIMATION" "契約針の差し替え・要約再掲文書の同期・案内文の更新・コード 0 行の純削除" "再置換で済む形の列挙"
contains "$CREATE_ESTIMATION" "実装分の **1/3〜1/2**" "再置換で済む形は実装分の 1/3〜1/2"
contains "$CREATE_ESTIMATION" "観測台帳 OBS-160（実測 3 件で昇格" "1/3〜1/2 の根拠（OBS-160 の実測）"
contains "$CREATE_ESTIMATION" "実装分の **1.5 倍以上**（下限）" "偽陽性潰し分を積まない検査・ガードの新設は実装分の 1.5 倍以上"
contains "$CREATE_ESTIMATION" "その行には重ねない" "静的検出器の行（偽陽性潰し分あり）へ 1.5 倍を重ねない"
contains "$CREATE_ESTIMATION" "| 実装の作り直しを伴う（通常の実装・修正） | 実装分と**同額** |" "通常の実装は実装分と同額（OBS-111）"
contains "$CREATE_ESTIMATION" "補正元が見つかったときは表より補正元の実績比を優先する" "補正元の実績比が表の既定値より優先する"
contains "$CREATE_ESTIMATION" '壁時計の短縮は別に記録し、最長レーンだけを総人時として採用しない。' "並列計画では壁時計と総人時を区別する"
contains "$CREATE_ESTIMATION" '人時換算の基準・担当数・重複除外を `effort_basis` に書く。' "並列計画では人時換算の基準を effort_basis に明記する"
contains "$CREATE_ESTIMATION" '同じ規則を再掲する生存文書を `grep` で数え上げ' "規則の文言変更は再掲文書の本数を別項目で積む"
contains "$CREATE_ESTIMATION" "回避形への対応を 2 巡" "コマンド文字列型の検出器は回避形対応 2 巡"
contains "$CREATE_ESTIMATION" "| 既存の判定に乗る静的検出器・ゲート（" "既存の判定に乗る静的検出器の行"
contains "$CREATE_ESTIMATION" "「静的検出器・ゲートの新設」行の倍率・回避形 2 巡・ライブラリ化の項目と、既定値の表の「検査・ガードの新設」行（1.5 倍以上）は当てない" "既存の判定に乗る検出器へ新設の倍率・回避形 2 巡を当てない"
contains "$CREATE_ESTIMATION" "この行は先勝ちの表と同じく補正元より先に見て、補正元の実績比・既定値の表を重ねない" "既存の判定に乗る検出器の行は補正元より先"
contains "$CREATE_ESTIMATION" "偽陽性潰し分は、母集団の再走査と標本の読み取りの実数で積む" "既存の判定に乗る検出器の偽陽性潰しは実数"
contains "$CREATE_ESTIMATION" "レビュー対応分は 1 巡分として実装分の 1/3〜1/2 で積む" "既存の判定に乗る検出器のレビュー対応は 1 巡分"
contains "$CREATE_ESTIMATION" "既存の検出器に状態を足す拡張（前の呼び出しの結果を次の判定に使う等）と、判定を新しい入力経路（別の入力形式・件数の上限・取得失敗）へ広げる拡張はこの行に当てない" "状態・入力経路を足す拡張は除外"
contains "$CREATE_ESTIMATION" "検出規則を既存資産の全体へ当てて初めて偽陽性クラスが分かるもの）は、「静的検出器・ゲートの新設」行で積む" "新設との区別の条件"
contains "$CREATE_ESTIMATION" "観測台帳 OBS-295（実測 3 件はすべて過大側" "既存の判定に乗る検出器の出所（OBS-295 の実測 3 件）"
# 補正元の同種判定・照合面の分・文書同期の行は、どれも既定値 1 本が一方向へ倒れた導入先の実測から
# 足した規定（設計判断の有無は過大側 5 件、照合面は過小側 3 件、文書同期は過大側 3 件）。
contains "$CREATE_ESTIMATION" "同じ変更の質・**設計判断の有無**が一致する" "補正元の同種判定に設計判断の有無の一致を含める"
contains "$CREATE_ESTIMATION" "設計判断の有無が一致する補正元に限る" "補正元優先は設計判断の有無が一致する補正元に限る"
contains "$CREATE_ESTIMATION" "（導入先の観測台帳 OBS-267。判断込みの補正元の比率を持ち込んだ実測 5 件" "設計判断の有無の出所（OBS-267 の実測 5 件）"
contains "$CREATE_ESTIMATION" "**食い違い 1 件あたり 0.15〜0.6h**" "挙動を述べる新しい主張は見込む食い違い 1 件ごとに照合面の分を積む"
contains "$CREATE_ESTIMATION" "導入先の観測台帳（OBS-147）の実測 3 件" "照合面の係数の出所（OBS-147 の実測 3 件）"
contains "$CREATE_ESTIMATION" "挙動を述べる主張を新しく書くものには、既定値の表の「文言・ファイルの再置換で済む」" "照合面と再置換の既定の境界"
contains "$CREATE_ESTIMATION" "再置換の既定を当ててよいのは、書き換えが既存の主張の差し替え・写しに留まり" "再置換の既定を当ててよい条件"
contains "$CREATE_ESTIMATION" "| 文書同期・決定記録の docs Issue（ADR 1 件 + 複数文書の注記） |" "文書同期・決定記録の docs Issue の行"
contains "$CREATE_ESTIMATION" "和が最小値 1.0h を下回るときは最小値を置く" "文書同期の行も最小値 1.0h を下回らない"
# 運用文書 1 本と対応スキルへの分岐・手順追記。導入先の実測 3 件
# （いずれも実績 1.0h。予定が実績より大きかった 2 件は過大側）から足した。
# 1.0h は実装分とレビュー対応分を含む総額で、照合面の分は含まない
# （ACE-1993-2）。補正元の実績比でこの総額は差し替えない。
contains "$CREATE_ESTIMATION" "| 運用文書 1 本と対応スキルへの分岐・手順追記（" "運用文書 1 本への分岐・手順追記の行"
contains "$CREATE_ESTIMATION" "| **1.0h**（最小値）を置く。この値は実装分とレビュー対応分の和に最小値を適用した総額で" "分岐・手順追記の目安は 1.0h（最小値）の総額"
contains "$CREATE_ESTIMATION" "レビュー対応分（実装分の **1/2** 程度）を含む" "分岐・手順追記の 1.0h はレビュー対応分（実装分の 1/2 程度）を含む"
contains "$CREATE_ESTIMATION" "レーン数や巡数を理由に、レビュー対応分を実装分と同額へ上げない" "分岐・手順追記はレーン数で同額へ上げない"
contains "$CREATE_ESTIMATION" "決定が済んだ内容を複数文書へ同期する作業は、上の「文書同期・決定記録の docs Issue」行で積む" "分岐・手順追記は文書同期の行と分ける"
contains "$CREATE_ESTIMATION" "新規の決定記録と移行契約の策定は、下の「新設 ADR・移行・互換契約の設計専用 docs Issue」行で積む" "分岐・手順追記は設計専用の行と分ける"
contains "$CREATE_ESTIMATION" "下の「bundle の固定費と子の内訳」の式は、この 1.0h に重ねない" "分岐・手順追記の 1.0h に固定費の式を重ねない"
contains "$CREATE_ESTIMATION" "再置換の既定（実装分の 1/3〜1/2）は、この 1/2 に重ねない" "分岐・手順追記の 1/2 に再置換の既定を重ねない"
contains "$CREATE_ESTIMATION" "この 1.0h は照合面の分を含まない" "分岐・手順追記の 1.0h は照合面の分を含まない"
contains "$CREATE_ESTIMATION" "既定値の表の同額は、この 1/2 に重ねない" "分岐・手順追記の 1/2 に既定値の表の同額を重ねない"
contains "$CREATE_ESTIMATION" "補正元の実績比の額で、この 1/2 もこの 1.0h も差し替えない" "分岐・手順追記は実績比で 1.0h を差し替えない"
contains "$CREATE_ESTIMATION" "挙動を述べる新しい主張を含むときで、照合の往復を含む正の実績比が無いときは、下の「照合面の分」をレビュー対応分の別項目として足す" "正の実績比が無いときは照合面の分を別項目で足す"
contains "$CREATE_ESTIMATION" "補正元が無いときと、補正元があっても実績比の計算結果が 0 以下で既定値へ戻るときを含む" "補正元があっても正の実績比が無いときは照合面を足す"
contains "$CREATE_ESTIMATION" "そのときは再置換の行を当てない" "挙動を述べる主張があるときは再置換の行を当てない"
contains "$CREATE_ESTIMATION" "挙動を述べる新しい主張を含まないときは、照合面の分を足さない" "主張が無いときは照合面を足さない"
contains "$CREATE_ESTIMATION" "照合の往復を含む正の実績比があるときは、その額でこの 1/2 やこの 1.0h を置き換えず、照合面の分も足さない" "正の実績比があっても 1.0h を置き換えず照合面も足さない"
contains "$CREATE_ESTIMATION" "下の「照合面の分」の、補正元があるときは足さない規定は、この行では照合の往復を含む正の実績比があるときに限って当てる" "この行の照合面の除外は正の実績比があるときに限る"
contains "$CREATE_ESTIMATION" "fix 2 本・壁時計約 0.5h" "分岐・手順追記の実測 1 は壁時計約 0.5h"
contains "$CREATE_ESTIMATION" "fast 1 レーン 2 巡・docs-only ゲート 2 回" "分岐・手順追記の実測 2 は docs-only ゲート 2 回"
contains "$CREATE_ESTIMATION" "tooling-only ゲート 2 回 10 分・壁時計 0.7h" "分岐・手順追記の実測 3 は tooling-only ゲート"
contains "$CREATE_ESTIMATION" "導入先の観測台帳（OBS-141・Kind: keep・Count 3）" "分岐・手順追記の出所（導入先の観測台帳 OBS-141）"
contains "$CREATE_ESTIMATION" "予定 1.8h → 実績 1.0h（乖離率 0.56" "分岐・手順追記の実測 1（乖離率 0.56）"
contains "$CREATE_ESTIMATION" "乖離率は 0.67" "分岐・手順追記の実測 2（乖離率は 0.67）"
contains "$CREATE_ESTIMATION" "乖離率 1.00、full 5 レーン 4 巡" "分岐・手順追記の実測 3（full 5 レーン）"
contains "$CREATE_ESTIMATION" "運用文書 1 本と対応スキルへの分岐・手順追記は、下の「運用文書 1 本と対応スキルへの分岐・手順追記」行で積む" "文書同期の行から分岐・手順追記の行へ送る"
contains "$CREATE_ESTIMATION" "未決の論点数を数え直して AI 予定を見直す" "決定 Issue は着手時に未決の論点数で見直す"
contains "$CREATE_ESTIMATION" "| ADR を伴う複数コンポーネント横断の機能追加 |" "ADR を伴う複数コンポーネント横断の機能追加の行"
contains "$CREATE_ESTIMATION" "下限（**40h**）" "ADR 横断変更の人間換算下限 40h"
contains "$CREATE_ESTIMATION" "8.0h → 4.3h / 乖離率 0.54、6.3h → 4.3h / 0.68、13.5h → 8.3h / 0.61" "ADR 横断変更の実測 3 件と乖離率"
contains "$CREATE_ESTIMATION" "bundle の固定費と子の内訳」の式で別建てにする" "ADR 横断変更でも固定費は別建て式を使う"
contains "$CREATE_ESTIMATION" "観測台帳 OBS-531（実測 3 件" "ADR 横断変更の根拠（OBS-531 実測 3 件と乖離率）"
# 新設 ADR・移行契約の設計専用（docs-only）の行。決定後の同期へ寄せると過小、
# 実装込みの横断へ寄せると過大になるのを防ぐ。1/3〜1/2 の積み方が当たり帯に
# 収まった導入先の実測 3 件から足した。行の適用は設計専用であることを基準にし、
# 後続 bundle の分割はこの Issue で行うときだけ同じ行に含める。
contains "$CREATE_ESTIMATION" "| 新設 ADR・移行・互換契約の設計専用 docs Issue（" "設計専用 docs-only の行"
contains "$CREATE_ESTIMATION" "レビュー・再照合を執筆の **1/3〜1/2** で積む" "設計専用行はレビュー・再照合を執筆の 1/3〜1/2 で積む"
contains "$CREATE_ESTIMATION" "決定後の文書同期（上の「文書同期・決定記録の docs Issue」行の、文書数 × 2〜5 分）は当てない" "設計専用行は決定後の同期行と分ける"
contains "$CREATE_ESTIMATION" "実装を含む複数コンポーネント横断（上の「ADR を伴う複数コンポーネント横断の機能追加」行の人間工数下限 40h と実装込みの内訳）も当てない" "設計専用行は実装込みの ADR 横断行と分ける"
contains "$CREATE_ESTIMATION" "スコープは契約照合と設計不変条件の固定に絞る" "設計専用行は契約照合と設計不変条件に絞る"
contains "$CREATE_ESTIMATION" "この 1/3〜1/2 に重ねない" "設計専用行の 1/3〜1/2 に契約変更の倍率や照合面を重ねない"
contains "$CREATE_ESTIMATION" "乖離率 1.13" "設計専用行の実測 1（乖離率 1.13）"
contains "$CREATE_ESTIMATION" "乖離率 1.33" "設計専用行の実測 2（乖離率 1.33）"
contains "$CREATE_ESTIMATION" "乖離率 0.67" "設計専用行の実測 3（乖離率 0.67）"
contains "$CREATE_ESTIMATION" "新規 ADR と移行・互換契約をこの Issue で策定する設計専用（docs-only）は、下の「新設 ADR・移行・互換契約の設計専用 docs Issue」行で積む" "文書同期の行から設計専用行へ送る"
contains "$CREATE_ESTIMATION" "行の適用は、新規 ADR と移行・互換契約をこの Issue で策定する設計専用であることを基準にする" "設計専用行の適用は設計専用であることを基準にする"
contains "$CREATE_ESTIMATION" "分割が無く、後続を既存の bundle に載せる設計専用も、この行で積む" "設計専用行は bundle 分割が無くても使う"
contains "$CREATE_ESTIMATION" "後続実装を新しい bundle に分ける作業をこの Issue で行うときは、その分割もこの行の執筆に含める" "設計専用行は、この Issue で行う bundle 分割を執筆に含める"
contains "$CREATE_ESTIMATION" "実装を含まず、新規 ADR と移行・互換契約を策定する設計専用（docs-only）は、後続 bundle の分割がこの Issue に無くても、下の「新設 ADR・移行・互換契約の設計専用 docs Issue」行で積む" "実装込みの ADR 横断行から設計専用行へ送る"
contains "$CREATE_ESTIMATION" "新設 ADR は無く、hook の文言と判定規律を文書として固めただけで挙動は変えていない" "設計専用行の 2 件目は新設 ADR の無い近い型"
contains "$CREATE_ESTIMATION" "新設 ADR・移行・互換契約の設計専用（docs-only）は、上の「新設 ADR・移行・互換契約の設計専用 docs Issue」行で積む" "踏襲してつなぐ feature から設計専用行へ送る"
contains "$CREATE_ESTIMATION" "着手時に、別の ADR・PR で決着済みの論点を外し、残っている策定の物量をこの行で積み直す" "設計専用行は着手時に残っている策定の物量を積み直す"
contains "$CREATE_ESTIMATION" "未決の論点数だけを数える決定 Issue の見直しや、決定後の同期の行へは寄せない。" "決定 Issue の数え直しへ設計専用行を寄せない"
# 既存の仕組みを踏襲してつなぐ feature の行。人間工数の量に AI 予定を合わせて
# 過大側へ外れた導入先の実測 3 件から足した。出所の 3 件は全件ゲートが各 1 回なので、固定費は
# 和へ畳まず別建てにする（ゲートの重い環境で OBS-509 の過小へ戻さない）。
contains "$CREATE_ESTIMATION" "| 既存の仕組みを踏襲してつなぐ単独 PR の feature（" "既存の仕組みを踏襲してつなぐ feature の行"
contains "$CREATE_ESTIMATION" "起票時にその再利用を Issue の背景か実在確認で名指しできて、新しい仕組みの設計や未決の設計判断を含まないもの）" "踏襲してつなぐ feature の適用条件（再利用の名指しと未決の設計判断なし）"
contains "$CREATE_ESTIMATION" "**実装分 1.0〜1.5h + レビュー対応分 0.5〜1.0h** で置く" "踏襲してつなぐ feature の実装分 1.0〜1.5h とレビュー対応分 0.5〜1.0h"
contains "$CREATE_ESTIMATION" "AI 予定をその人間工数の量に合わせて置かない" "踏襲してつなぐ feature は AI 予定を人間工数の量に合わせない"
contains "$CREATE_ESTIMATION" "レビューが複数巡に及ぶ見込みでもこの幅で置く" "踏襲してつなぐ feature は複数巡の見込みでも幅を変えない"
contains "$CREATE_ESTIMATION" "レビュー対応分だけを補正する手順（先勝ちの表・補正元の実績比・既定値の表の同額や「前提・契約を変える」行の 1.5〜2 倍）は当てない" "踏襲してつなぐ feature にレビュー対応分だけの補正を当てない"
contains "$CREATE_ESTIMATION" "同節の手順 2 で実装分とレビュー対応分の合計を差し替える" "踏襲してつなぐ feature は同種の合計の補正元で差し替える"
contains "$CREATE_ESTIMATION" "固定費は下の「bundle の固定費と子の内訳」の式で別建てにする（出所の 3 件は全件ゲートが各 1 回で" "踏襲してつなぐ feature の固定費は別建て"
contains "$CREATE_ESTIMATION" "変更の中心が既存の中核の処理へのつなぎ込みならこの行を採る" "踏襲してつなぐ feature と画面の行の境界"
contains "$CREATE_ESTIMATION" "中核の処理に触れず画面・型・分岐そのものを変える回は「View・画面の変更」行か" "踏襲してつなぐ feature の適用除外（画面の行）"
contains "$CREATE_ESTIMATION" "検出器・ゲートは静的検出器・ゲートの 2 行で、bundle・並列サブエージェントの実装と ADR を伴う横断の機能追加はそれぞれ専用の行で積む" "踏襲してつなぐ feature の適用除外（検出器・bundle・並列・ADR 横断）"
contains "$CREATE_ESTIMATION" "導入先の観測台帳 OBS-262（実測 3 件はすべて過大側、乖離率 0.20 / 0.25 / 0.29" "踏襲してつなぐ feature の出所（OBS-262 の実測 3 件）"
contains "$CREATE_ESTIMATION" "| 記事・レポート（一次ソース・調査結果が起票時点で確定している） |" "記事・レポート（材料確定）の行"
contains "$CREATE_ESTIMATION" "1.0〜1.5h + レビュー対応分は実装分の **1/3**" "記事・レポートの実装分 1.0〜1.5h とレビュー対応 1/3"
contains "$CREATE_ESTIMATION" "予約公開・本番反映・SNS 告知を DoD に含む場合は別項目で 0.5h" "記事・レポートの反映・告知 0.5h 別項目"
contains "$CREATE_ESTIMATION" "再置換の既定・同額の表を重ねない" "記事・レポートの 1/3 と既定値表の非重複"
contains "$CREATE_ESTIMATION" "追加分を除いた起票時スコープ相当の値で \`補正元\` の実績比を優先して差し替える" "記事・レポートの補正元優先と追加分除外"
contains "$CREATE_ESTIMATION" "材料が揃っていない（調査から始める）記事には当てず" "記事・レポートの適用除外（材料未確定）"
contains "$CREATE_ESTIMATION" "導入先の観測台帳 OBS-033（実測 3 件、乖離率 0.50 / 0.50 / 0.36）" "記事・レポートの出所（OBS-033 実測 3 件と乖離率）"
contains "$CREATE_ESTIMATION" "| 既存の回帰 suite・fixture・検証環境を流用できる Native / UI 変更 |" "流用できる Native / UI 変更の行"
contains "$CREATE_ESTIMATION" "**差分の物量**だけで実装分を積む" "流用できる Native / UI 変更は差分の物量で積む"
contains "$CREATE_ESTIMATION" "直列見積もりから補正する場合と先行成果物の減算」と二重に差し引かない" "流用できる Native / UI 変更の二重減算防止"
contains "$CREATE_ESTIMATION" "導入先の観測台帳 OBS-042（実測 3 件はいずれも過大側、乖離率 0.37 / 0.375 / 0.33）" "流用できる Native / UI 変更の出所（OBS-042）"
contains "$CREATE_ESTIMATION" "| 新規プラットフォーム・外部仕様統合 bundle（一次公式仕様を実装着手前に実地確認済み） |" "一次仕様事前確認済み bundle の行"
contains "$CREATE_ESTIMATION" "read-only で確認してから" "一次仕様事前確認済み bundle は着手に先立ち read-only で確認"
contains "$CREATE_ESTIMATION" "過度な探索バッファ（2 倍超の上乗せや 8.0h 以上の一括見積もり）を積まず" "一次仕様事前確認済み bundle で過大バッファを積まない"
contains "$CREATE_ESTIMATION" "おおよそ **1:0.8〜1.0**" "一次仕様事前確認済み bundle の実態比 1:0.8〜1.0"
contains "$CREATE_ESTIMATION" "既定値の表［1 倍・1.5 倍］より先に見て重ねず" "一次仕様事前確認済み bundle と既定値表の先勝ち・非重複"
contains "$CREATE_ESTIMATION" "観測台帳 OBS-559（連続 3 bundle の実測、乖離率 0.89〜1.03" "一次仕様事前確認済み bundle の出所（OBS-559 実測 3 件と 0.89〜1.03）"
# 2026-11-29 再較正（33 リポジトリ 2,366 件）と導入先 OBS-299 の反映。
# 最小値 1.0h の小変更へ固定費式を重ねない境界、多件変異・並行再ゲートの適用除外、
# および 4.0〜7.9h 帯の過大点検（一律割引なし）を固定する。
contains "$CREATE_ESTIMATION" "この 1.0h はゲートとレビューの固定費を含む総額なので、下の「bundle の固定費と子の内訳」の式を重ねない" "最小値 1.0h の小変更には固定費式を重ねない"
contains "$CREATE_ESTIMATION" "重量契約 suite への多件変異実測（10 件超）や並行マージによる base 先行再ゲートが見込まれる変更はこの行に当てず、固定費の式と変異実測分を別に積む" "多件変異実測・並行マージ再ゲートは最小値行から除外して別に積む"
contains "$CREATE_ESTIMATION" "導入先の観測台帳（OBS-299・Keep・Count 3）" "最小値 1.0h と固定費非重複の出所（OBS-299 Keep 3 件）"
contains "$CREATE_ESTIMATION" "| 1 件で 4.0〜7.9h になる見積もり（8.0h 未満の過大帯） |" "4.0〜7.9h 帯の過大点検行"
contains "$CREATE_ESTIMATION" "**一律の割引係数は掛けず**、確定前に 2 点を点検する" "4.0〜7.9h 帯は一律割引をせず 2 点を点検する"
contains "$CREATE_ESTIMATION" "や「設計判断が済んだ実装の合計を補正する」節に当たらないか、(2) ファイル・画面数ごとの小項目加算へレビュー同額を機械的に重ねていないか" "4.0〜7.9h 帯の点検 2 項目（専用行・節と小項目加算へのレビュー同額重ね）"
contains "$CREATE_ESTIMATION" "AI 予定 4.0〜7.9h（\`effort_unit: h\`・加算なし）の 387 件は中央値 0.50・帯内率 52.2%・過大帯外 45.0%" "4.0〜7.9h 帯の実測根拠（387 件・中央値 0.50・過大 45.0%）"
contains "$CREATE_ESTIMATION" "最小値行（「1h 未満で済む小変更」および「運用文書 1 本と対応スキルへの分岐・手順追記」）を採った小変更にはこの式を重ねない（導入先 OBS-299" "固定費節からも導入先 OBS-299 を明示して最小値行との非重複を明記する"
contains "$CREATE_ESTIMATION" "重量契約 suite への多件変異実測（10 件超）や並行マージによる base 先行再ゲートが見込まれる変更では、小規模差分でも 1.0〜1.5h へ畳まず再ゲート回数・変異実測分を別項目または幅へ見込む" "固定費式の補足に多件変異実測・並行再ゲートの統一条件と別見込みがある"
contains "$CREATE_ESTIMATION" "**起票後に範囲が広がった補正元の扱い**" "補正元選定で起票後の範囲拡大を除外する規定"
contains "$CREATE_ESTIMATION" "その追加分を除いた起票時スコープ相当の値（追加分を実績に含めず記録したものはそのままの値）で比べる" "範囲拡大時の追加分除外と未混入値の保持"
contains "$CREATE_ESTIMATION" "導入先の観測台帳 OBS-290、4 件の実測" "起票後の範囲拡大除外の出所（OBS-290 実測 4 件）"
contains "$CREATE_ESTIMATION" "**並列サブエージェントで実装する bundle における子の実装分と固定費**" "並列実装 bundle での子実装と固定費の関係"
contains "$CREATE_ESTIMATION" "実測 **0.33〜0.37 倍**" "並列実装で子の実装分が 0.33〜0.37 倍へ畳み込まれる"
contains "$CREATE_ESTIMATION" "観測台帳 OBS-516" "並列実装での畳み込みが OBS-516（共有判定差し引き）と整合"
contains "$CREATE_ESTIMATION" "固定費は並列化で縮まないため別建てで積む" "並列実装 bundle でも固定費は別建てで積む"
contains "$CLOSE" "task-notification" "close-issue effort.md: task-notification 完了通知の参照"
contains "$CLOSE" "duration_ms" "close-issue effort.md: 完了通知の duration_ms を担当別合算"
contains "$CLOSE" '完了済みの担当ごとに足して `effort_evidence` に並べ' "close-issue effort.md: 完了済み担当別に合算し effort_evidence へ記録"
contains "$CLOSE" "統括の分を「約」として分けて書く" "close-issue effort.md: 統括の分を「約」で分離"
contains "$CLOSE" "API の上限・エラー・中断などで途中で止まった回の通知は数えない" "close-issue effort.md: 上限や中断で停止した回は除外"
contains "$CLOSE" "**起票後に範囲が広がった Issue の書き戻し**" "close-issue effort.md: 起票後の範囲拡大時の書き戻し規定"
contains "$CLOSE" '`effort_ai_actual` に何を含めたか' "close-issue effort.md: effort_ai_actual の対象範囲と追加内訳を明記"
contains "$CLOSE" '追加分の所要目安 `h` も記す' "close-issue effort.md: 追加分を含めた場合は所要目安 h も記録"
contains "$CLOSE" '追加分の内訳（追加分を含めた場合は後から差し引けるよう追加分の所要目安 `h` も記す）を `effort_evidence` に書く' "close-issue effort.md: 追加分の内訳を effort_evidence に記載"

echo "検査 9e: 先勝ちは補正元より先（references/estimation.md）"
contains "$CREATE_ESTIMATION" "条件が真になる最初の行だけを採る" "先勝ちは条件が真になる最初の行だけ"
contains "$CREATE_ESTIMATION" "補正元があっても先に見る" "先勝ちは補正元があっても先に見る"
contains "$CREATE_ESTIMATION" "直近の同形リリースが補正元の条件を満たしても" "本番リリースは補正元になってもレビュー対応分を積まない"
contains "$CREATE_ESTIMATION" "develop → main の本番リリース" "本番リリースは develop から main"
contains "$CREATE_ESTIMATION" "レビュー対応分は積まない" "本番リリースにレビュー対応分を積まない"
contains "$CREATE_ESTIMATION" "起票前に原因の調査と設計が済んでいて" "写すだけの実装は起票前に調査と設計が済んでいる"
contains "$CREATE_ESTIMATION" "レビュー対応分は実装分の **1/3**" "写すだけのレビュー対応分は実装分の 1/3"
contains "$CREATE_ESTIMATION" "同額へ落とさない" "写すだけを同額へ落とさない"
contains "$CREATE_ESTIMATION" "手元の再現か区間計測" "原因を絞れる不具合は手元の再現か区間計測"
contains "$CREATE_ESTIMATION" "原因を 1 つに絞れないときはこの行を使わず" "原因を絞れない不具合はこの行を使わない"
contains "$CREATE_ESTIMATION" "テスト整理・高速化" "テスト整理・高速化の行"
contains "$CREATE_ESTIMATION" "新しい係数も固定時間も置かない" "テスト整理に新しい係数も固定時間も置かない"
contains "$CREATE_ESTIMATION" "8.0h 以上の根拠再確認を二重に数えない" "8.0h 以上の根拠再確認を二重に数えない"
contains "$CREATE_ESTIMATION" "固定費は bundle で 1 回だけ数え、子ごとに数えない" "bundle の固定費は子ごとに数えない"
contains "$CREATE_ESTIMATION" "skill:create-issue" "観測台帳の所在は skill:create-issue"
first_match_table="$(awk '
  index($0, "| 条件 | 積み方 | 出所 |") { grab=1; next }
  grab && $0 == "" { exit }
  grab { print }
' "$CREATE_ESTIMATION")"
first_match_order_prev=0
first_match_order_ok=1
while IFS= read -r first_match_needle; do
  [ -n "$first_match_needle" ] || continue
  first_match_line="$(printf '%s\n' "$first_match_table" | awk -v n="$first_match_needle" '!done && index($0, n) { print NR; done = 1 }')"
  if [ -z "$first_match_line" ]; then
    bad "先勝ちの表に行が無い: ${first_match_needle}"
    first_match_order_ok=0
    continue
  fi
  if [ "$first_match_line" -le "$first_match_order_prev" ]; then
    bad "先勝ちの行順が違う: ${first_match_needle} は ${first_match_line} 行目"
    first_match_order_ok=0
  fi
  first_match_order_prev="$first_match_line"
done <<'EOF'
develop → main の本番リリース
起票前に原因の調査と設計が済んでいて
原因を手元の再現か区間計測で 1 つに絞れる不具合
テスト整理・高速化
並列サブエージェントと、先行 bundle の成果を引く実装
EOF
if [ "$first_match_order_ok" -eq 1 ]; then
  ok "先勝ちの5行は本番リリース、写すだけ、原因を絞る不具合、テスト整理、並列の順"
fi

echo "検査 9d: bundle の固定費を一度だけ記録する"
# 写しが本体の欠落を隠さないよう、一致行はちょうど 1 行を要求する（ACE-1825-1）。
bundle_rule_once() {
  local count rc=0
  count="$(grep -Fc -- "$2" "$1")" || rc=$?
  if [ "$rc" -le 1 ] && [ "$count" = 1 ]; then ok "$3"; else bad "$3: 一致行数=${count:-未取得} rc=$rc"; fi
}
bundle_rule_once "$CREATE_ESTIMATION" '固定費（ブランチ作成・PR 作成・全件ゲート・レビュー・cleanup）は、次の和で積む式を使い、bundle では共通固定費として親へ 1 回だけ置く（子へ二重計上しない）' 'bundle 固定費を式で積み親へ 1 回だけ置く'
absent "$CREATE_ESTIMATION" 'レビュー 1 巡・全件ゲート・cleanup' \
  '旧 1 巡固定の bundle 固定費文言が残っていない' \
  '旧 1 巡固定の bundle 固定費文言（レビュー 1 巡・全件ゲート・cleanup）が estimation.md に残っている'
bundle_rule_once "$CREATE_ESTIMATION" '**全件ゲートの回数（見込むレビュー巡回数 + 1）× 1 回の所要**' '固定費の式: 全件ゲートの回数×所要'
bundle_rule_once "$CREATE_ESTIMATION" '**レビューの層（照合役・セルフレビュー・差分の再レビュー）の数**' '固定費の式: レビューの層の数'
bundle_rule_once "$CREATE_ESTIMATION" '同じ再レビューを親や単独の固定費へ重ねて二重計上しない' '固定費の式: 再レビュー起動の二重計上禁止'
bundle_rule_once "$CREATE_ESTIMATION" '**セキュリティに関わる変更なら、専用セキュリティゲートの巡回**' '固定費の式: 専用セキュリティゲートの巡回'
bundle_rule_once "$CREATE_ESTIMATION" '子は実装分 + レビュー対応分に留める' '子の見積もり範囲'
bundle_rule_once "$CREATE_ESTIMATION" '子のレビュー対応分は、束ねた PR のレビュー対応 1 回分を子の実装の比で配って決める' '子のレビュー対応は束ねた 1 回分を配る'
bundle_rule_once "$CREATE_ESTIMATION" '1 巡目の起動と読み取りは固定費として親に置き、2 巡目以降の起動と読み取り・各巡の指摘の修正を 1 回分に入れる' 'レビュー 1 巡目は固定費のまま親に置く'
bundle_rule_once "$CREATE_ESTIMATION" '割り切れない端数は、この 1 回分に限り親ではなく最も大きい子で調整し' '配分の端数を親の固定費へ入れない'
bundle_rule_once "$CREATE_ESTIMATION" '子ごとに単独 PR の倍率を掛けて足さない' '子ごとに単独 PR の倍率で積まない'
bundle_rule_once "$CREATE_ESTIMATION" '子のレビュー対応分の合計 0.8 + 0.6 + 0.6 = 2.0h は 1 回分と一致する' '例の配分の合計が 1 回分と一致'
bundle_rule_once "$CREATE_ESTIMATION" 'bundle 親の工数ブロックには固定費だけ、子には各自の実装分だけを記録する' '親子の二重計上を避ける'
bundle_rule_once "$CREATE_ESTIMATION" '既存 Issue の予定値と `effort_basis` は遡って書き換えない' '過去予定を保持'
bundle_rule_once "$CREATE_ESTIMATION" '遡及付与しないのはこの書き換えに限る' '遡及付与しない範囲'
bundle_rule_once "$CREATE_ESTIMATION" 'git-workflow.md#ステップ2-ブランチ作成' '着手時追記はステップ2'
absent "$CREATE_ESTIMATION" 'ff-effort` ブロックの無い既存 Issue へは遡及付与しない' \
  '旧い遡及付与しない文は estimation に無い' \
  '旧い遡及付与しない文が estimation に戻っている'
bundle_rule_once "$CLOSE" '実装分だけを子の見積もり比で配り、固定費は束ね全体で 1 回分として扱う' '実績の固定費分離'
bundle_rule_once "$CLOSE" '親には固定費だけ、子には配分した実装分だけを書き戻す' '実績の親子二重計上を避ける'
bundle_rule_once "$CLOSE" 'ブロックを持つ子が 1 件だけ、または全子の実装分の比を確定できない場合は、編集面・作業記録など何の比で配ったかを `effort_evidence` に書く' '比を引けない場合の根拠'
bundle_rule_once "$CLOSE" '記録した合計 + ブロック不在分 + 丸め差 = PR 全体実績' '実績総額の保存'
bundle_rule_once "$CLOSE" '束ねたことによる固定費の畳み込み' '過大乖離の原因を明記'

bundle_rule_once "$CREATE_ESTIMATION" '最小 1.0h を適用する単位は bundle 全体' '最小値は束ね全体'
bundle_rule_once "$CREATE" 'bundle は references/estimation.md のとおり束ね全体へ適用する' '本線も bundle の最小値へ接続'
bundle_rule_once "$CLOSE" '上表の一括按分より、この規則を優先する' 'bundle 規則の優先'
bundle_rule_once "$CLOSE" '丸め差は完了報告に別記し、親の固定費へ押し込まない' '異なる単位の丸め差を分離'

echo "検査 9c: 較正トリガの分岐が中央値の位置で決まる（retrospective / close-issue / 集計器）"
contains "$RETRO" '直す側は `variance_median_position` の 1 条件で決める' "retrospective: 較正の分岐を中央値の位置 1 条件で書く"
contains "$RETRO" "分布では**帯を広げず**、推定手順" "retrospective: 中央値が帯外なら帯を広げず推定手順を直す"
contains "$RETRO" '中央値が帯内で裾だけ広い（`in_band`）場合に限り' "retrospective: 帯を広げるのは中央値が帯内の場合だけ"
contains "$CLOSE" '`variance_median_position` が `in_band` でなければ 3 以降へ進まない' "close-issue: 較正手順が中央値の位置で止まる"

echo "検査 10: retrospective に乖離 3 帯すべての記録先がある"
contains "$RETRO" "過小見積もり" "帯: 過小"
contains "$RETRO" "過大見積もり" "帯: 過大"
contains "$RETRO" 'Kind: keep' "帯: 当たり → Kind: keep"
contains "$RETRO" 'Kind: problem' "帯: 外した側 → Kind: problem"

# 検査 11 / 12 は estimation カテゴリファイル（${ESTIMATION}）が未作成の間は恒常 skip
# になる。これは放置ではなく据え置きの決定である（DECISIONS.md の ACE 抽象度下限の
# 決定。estimation の先行実験は他カテゴリへ展開せず、契約自体は据え置いて実運用が
# 始まった時点で改めて評価すると定めている）。
#
# 「据え置き」を選んだ理由:
#   - 撤去すると、estimation エントリが実際に生まれたときに固有名混入・件数上限の
#     歯止めが無い状態からの再導入になり、先行実験の設計コストを再び払う
#   - 「初回エントリ昇格時に自動的に有効化される」仕様は下の `[ -f "$ESTIMATION" ]`
#     分岐がすでに満たしている — estimation.md が作られた回から検査 11 / 12 は
#     自動的に ok/bad の判定に切り替わり、追加のコード変更は要らない。したがって
#     「据え置き」と「初回エントリ昇格時に有効化」は本 suite では同一の状態を指す
#   - 現時点でカテゴリファイルが無いのは skip 常態化ではなく「まだ発火していない」
#     だけであることを、この分岐自体が保証している（fixture 消失を ok に数えない
#     契約と同じ理由で、対象不在は skip に別集計している）
echo "検査 11: estimation エントリ本文に固有名が混ざらない"
if [ -f "$ESTIMATION" ]; then
  # 除外するのはメタ行だけ。行頭 `|` の全行を除外すると、本文中の Markdown 表に
  # 書いた `PR #1140` まで見逃す。メタ行は Category / Date / Helpful / Status の
  # 4 種に限られる（PLAYBOOK のコンパクト正準フォーマット）。
  VIOL="$(awk '
    /^\| *(Category|Date|Helpful|Status) *\|/ { next }
    /^### ACE-/ { next }
    /^<a id=/ { next }
    /#[0-9]+/ { print FILENAME ":" FNR ": " $0 }
  ' "$ESTIMATION")"
  if [ -z "$VIOL" ]; then
    ok "estimation エントリ本文に Issue / PR 参照が無い"
  else
    bad "estimation エントリ本文に Issue / PR 参照が混入している:"
    printf '%s\n' "$VIOL" >&2
  fi
else
  skip "estimation カテゴリファイルは未作成のため本文検査は未実施（最初のエントリ昇格時に作られる）"
fi

echo "検査 12: estimation の件数上限 20 件"
LIMIT=20
if [ -f "$ESTIMATION" ]; then
  N="$(awk '/^### ACE-/ { n++ } END { print n + 0 }' "$ESTIMATION")"
  if [ "$N" -le "$LIMIT" ]; then
    ok "estimation の件数 ${N} 件 ≤ 上限 ${LIMIT} 件"
  else
    bad "estimation の件数 ${N} 件 > 上限 ${LIMIT} 件（抽象度を 1 段上げて統合すること）"
  fi
else
  skip "estimation カテゴリファイルは未作成のため件数検査は未実施"
fi

echo "検査 13: --issue-metrics が hook の記録から 1 Issue 分の実測を読む（behavioral）"
MTMP="$(mktemp -d)" || { echo "✗ 一時ディレクトリを作成できません" >&2; exit 1; }
# fixture の Git リポジトリ（記録はリポジトリの共通 git dir で分ける）。identity は隔離初期化の
# ヘルパで fixture 自身へ書く（呼び出し元リポジトリの設定を汚さない）
# shellcheck source=../lib/git-fixture.sh
. "$TESTS_DIR/lib/git-fixture.sh"
# shellcheck source=../lib/blind-mkdir.sh
. "$TESTS_DIR/lib/blind-mkdir.sh"
_mk_repo() { # <dir> → 初期コミット 1 件の fixture リポジトリを作り、共通 git dir を stdout へ
  mkdir -p "$1" && ff_git_fixture_init "$1" >/dev/null 2>&1 \
    && git -C "$1" commit -q --allow-empty -m init >/dev/null 2>&1 \
    && git -C "$1" rev-parse --path-format=absolute --git-common-dir
}
REPO_A="$MTMP/repoA"; REPO_B="$MTMP/repoB"
KEY_A="$(_mk_repo "$REPO_A")" || { echo "✗ fixture リポジトリを作成できません: $REPO_A" >&2; exit 1; }
KEY_B="$(_mk_repo "$REPO_B")" || { echo "✗ fixture リポジトリを作成できません: $REPO_B" >&2; exit 1; }
[ -n "$KEY_A" ] && [ -n "$KEY_B" ] && [ "$KEY_A" != "$KEY_B" ] \
  || { echo "✗ fixture リポジトリの共通 git dir を区別できません: [$KEY_A] [$KEY_B]" >&2; exit 1; }
_metrics() { bash "$REPORT" --issue-metrics "$1" --metrics-dir "$2" --repo-dir "$3" 2>/dev/null; }
# 13a: 記録ディレクトリが無い（空振り）。0 ではなく (unmeasured) を出し、exit 0 で止めない
MOUT="$(_metrics 77 "$MTMP/absent" "$REPO_A")"
_mrc=$?
[ "$_mrc" = "0" ] && ok "13a: 記録ディレクトリ不在でも exit 0（ワークフローを止めない）" \
  || bad "13a: 記録ディレクトリ不在で exit ${_mrc}"
out_has "$MOUT" "wallclock_actual_h=(unmeasured)" "13a: 記録不在の wall-clock は (unmeasured)"
out_has "$MOUT" "instruction_bytes=(unmeasured)"  "13a: 記録不在の読み込みバイトは (unmeasured)"
out_lacks "$MOUT" "wallclock_actual_h=0"          "13a: 記録不在を 0 と書かない"
# 13b: start 2 件（最初を採る）・end 2 件（start 以降の最後を採る）・別 Issue の行は無視。
# 記録置き場はリポジトリ横断で共有されるので、別リポジトリ（repoB）の同じ番号 77 の行と、
# repo 列の無い旧形式の行を混ぜる。どちらも採らない（混ぜると start が 100 / 50 まで遡る）
mkdir -p "$MTMP/m"
{
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    77 start 1000 t0 sessA 'fix/#77-a' "$KEY_A" \
    77 start 4600 t1 sessA 'fix/#77-a' "$KEY_A" \
    78 start 1000 t0 sessB 'fix/#78-b' "$KEY_A" \
    77 end 5500 t2 sessA 'fix/#77-a' "$KEY_A" \
    77 end 10000 t3 sessA 'fix/#77-a' "$KEY_A" \
    78 end 90000 t4 sessB 'fix/#78-b' "$KEY_A" \
    77 start 100 tB sessZ 'fix/#77-other' "$KEY_B" \
    77 end 99999999 tBend sessZ 'fix/#77-other' "$KEY_B"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' 77 start 50 tOld sessA 'fix/#77-a'
} > "$MTMP/m/wallclock.tsv"
# 読み込み: 77 の行 100 + 200、sessA の Issue 未確定行 50（sessA は 77 だけを開始 → 寄せる）、
# sessB の未確定行 7（78 のセッション → 77 へ寄せない）、78 の行 999（無視）、
# repoB の 77 の行 5000 と repo 列の無い旧形式の 77 の行 3000（どちらも採らない）
{
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
    77 sessA 100 1 /r/skills/a/SKILL.md "$KEY_A" \
    77 sessA 200 2 /r/docs/b.md "$KEY_A" \
    - sessA 50 0 /r/skills/c/SKILL.md "$KEY_A" \
    - sessB 7 0 /r/docs/d.md "$KEY_A" \
    78 sessB 999 3 /r/docs/e.md "$KEY_A" \
    77 sessZ 5000 4 /o/docs/f.md "$KEY_B"
  printf '%s\t%s\t%s\t%s\t%s\n' 77 sessA 3000 5 /r/docs/old.md
} > "$MTMP/m/instruction-bytes.tsv"
MOUT="$(_metrics 77 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "wallclock_actual_h=2.5" "13b: 最初の start（1000）から最後の end（10000）まで = 2.5h（別リポジトリ・repo 列なしの行を混ぜない）"
out_has "$MOUT" "wallclock_end=t3"       "13b: end は start 以降の最後の試行を採る"
out_has "$MOUT" "wallclock_source=hook"  "13b: 開始は hook の記録から取った"
out_has "$MOUT" "instruction_bytes=350"  "13b: Issue の行 + その Issue だけを開始したセッションの未確定行（100+200+50。repoB・旧形式の行は採らない）"
MOUT="$(_metrics 77 "$MTMP/m" "$REPO_B")"
out_has "$MOUT" "instruction_bytes=5000" "13b: --repo-dir を替えると別リポジトリの同じ番号だけを読む"
# 13c: end が無い（マージ前）→ now まで。別 Issue の end を自分の end として採らない
MOUT="$(_metrics 78 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "wallclock_end=t4" "13c: Issue 番号で end を分ける"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' 79 start 1000 t0 sessC 'fix/#79-c' "$KEY_A" >> "$MTMP/m/wallclock.tsv"
MOUT="$(_metrics 79 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "wallclock_end=now" "13c: end がまだ無い Issue は書き戻し時点（now）まで"
out_has "$MOUT" "instruction_bytes=(unmeasured)" "13c: 読み込み記録の無い Issue は (unmeasured)"
# 13d: 不正な Issue 番号は起動の誤りとして exit 2
bash "$REPORT" --issue-metrics abc --metrics-dir "$MTMP/m" --repo-dir "$REPO_A" >/dev/null 2>&1
_mrc=$?
[ "$_mrc" = "2" ] && ok "13d: 数字でない Issue 番号は exit 2" || bad "13d: 数字でない Issue 番号で exit ${_mrc}"
# 13e: バイトの記録だけがある（wallclock.tsv 不在）。1 ファイル目が空でもバイトを読み落とさない
mkdir -p "$MTMP/bytes-only"
printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  77 sessA 100 1 /r/docs/a.md "$KEY_A" \
  77 sessA 200 2 /r/docs/b.md "$KEY_A" > "$MTMP/bytes-only/instruction-bytes.tsv"
MOUT="$(_metrics 77 "$MTMP/bytes-only" "$REPO_A")"
out_has "$MOUT" "instruction_bytes=300" "13e: wallclock.tsv が無くてもバイトの記録を読む（100+200）"
# 13f: start の記録が無い Issue は、対象リポジトリのブランチ reflog の最古エントリから補う
git -C "$REPO_A" checkout -q -b 'fix/#91-reflog' >/dev/null 2>&1
MOUT="$(_metrics 91 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "wallclock_source=reflog" "13f: start が無ければブランチの reflog から開始を補う"
out_has "$MOUT" "wallclock_actual_h=0.0"  "13f: reflog の開始（直前）から now まで"
MOUT="$(_metrics 92 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "wallclock_actual_h=(unmeasured)" "13f: reflog にも該当ブランチが無ければ (unmeasured)"
# 13g: 対象リポジトリを解決できない（Git 管理外）→ どの行も採らず (unmeasured)
mkdir -p "$MTMP/not-git"
MOUT="$(_metrics 77 "$MTMP/m" "$MTMP/not-git")"
out_has "$MOUT" "wallclock_actual_h=(unmeasured)" "13g: リポジトリを解決できなければ wall-clock は (unmeasured)"
out_has "$MOUT" "instruction_bytes=(unmeasured)"  "13g: リポジトリを解決できなければ読み込みバイトは (unmeasured)"
out_has "$MOUT" "review_rounds=(unmeasured)"      "13g: リポジトリを解決できなければ巡回数は (unmeasured)"
out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13g: リポジトリを解決できなければ実施した巡は (unmeasured)"
out_has "$MOUT" "gate_minutes=(unmeasured)"       "13g: リポジトリを解決できなければゲート分は (unmeasured)"
# 13h: ゲート分は gate.tsv（列: issue / gate / epoch / iso / seconds / mode / status / branch / repo）の
# その Issue・そのリポジトリの正規ゲート起動（mode=fast / full / changed）の行の秒だけを合算し、
# 分（四捨五入）と回数で出す。mode=explicit / - の行・別リポジトリの同じ番号・秒が数値でない行・
# 別 Issue の行は採らない。対象行が無い Issue は (unmeasured)（0 と区別する）
MOUT="$(_metrics 77 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "gate_minutes=(unmeasured)" "13h: gate.tsv が無い Issue のゲート分は (unmeasured)"
out_has "$MOUT" "gate_runs=(unmeasured)"    "13h: gate.tsv が無い Issue のゲート回数は (unmeasured)"
out_lacks "$MOUT" "gate_minutes=0"          "13h: 記録不在を 0 と書かない"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
  55 gate 2000 t0 90 fast pass 'chore/#55-x' "$KEY_A" \
  55 gate 3000 t1 1230 full fail 'chore/#55-x' "$KEY_A" \
  55 gate 3500 t1 600 explicit partial 'chore/#55-x' "$KEY_A" \
  55 gate 3600 t1 300 - pass 'chore/#55-x' "$KEY_A" \
  56 gate 3000 t1 6000 full pass 'chore/#56-y' "$KEY_A" \
  55 gate 3000 t1 abc full pass 'chore/#55-x' "$KEY_A" \
  55 gate 4000 t2 36000 full pass 'chore/#55-other' "$KEY_B" \
  58 gate 4000 t2 150 fast pass 'chore/#58-half' "$KEY_A" \
  59 gate 4000 t2 20 fast pass 'chore/#59-tiny' "$KEY_A" \
  60 gate 4000 t2 120 changed partial 'chore/#60-chg' "$KEY_A" \
  60 gate 4100 t2 900 explicit partial 'chore/#60-chg' "$KEY_A" \
  61 gate 4000 t2 180 explicit partial 'chore/#61-exp-only' "$KEY_A" > "$MTMP/m/gate.tsv"
MOUT="$(_metrics 55 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "gate_runs=2"     "13h: 秒が数値かつ mode=fast/full/changed の行だけを回数に数える（explicit・-・abc・別 Issue・別リポジトリは採らない）"
out_has "$MOUT" "gate_minutes=22" "13h: 90 + 1230 秒 = 22 分（四捨五入。explicit 600 秒や別リポジトリ 36000 秒を混ぜない）"
MOUT="$(_metrics 58 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "gate_minutes=3"  "13h: 150 秒 = 2.5 分は 3 分へ切り上げる（awk の %.0f の偶数丸めで 2 にしない）"
MOUT="$(_metrics 59 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "gate_minutes=0"  "13h: 20 秒は 0 分（記録はあるので (unmeasured) ではない。gate_runs=1 が実測の印）"
out_has "$MOUT" "gate_runs=1"     "13h: 0 分でも回数は 1"
MOUT="$(_metrics 60 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "gate_runs=1"     "13h: mode=changed（ADR-094 の通常 PR 変更ベースゲート）は計上し、同 Issue の explicit は除外する"
out_has "$MOUT" "gate_minutes=2"  "13h: mode=changed 120 秒 = 2 分（explicit 900 秒を合算しない）"
MOUT="$(_metrics 61 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "gate_runs=(unmeasured)"    "13h: mode=explicit だけの Issue のゲート回数は (unmeasured)"
out_has "$MOUT" "gate_minutes=(unmeasured)" "13h: mode=explicit だけの Issue のゲート分は (unmeasured)"
MOUT="$(_metrics 55 "$MTMP/m" "$REPO_B")"
out_has "$MOUT" "gate_minutes=600" "13h: --repo-dir を替えると別リポジトリの同じ番号だけを読む"
MOUT="$(_metrics 57 "$MTMP/m" "$REPO_A")"
out_has "$MOUT" "gate_minutes=(unmeasured)" "13h: 行の無い Issue は gate.tsv があっても (unmeasured)"
# 13i: レビュー巡回数は巡回カウンタの記録（<git common dir>/ff-review-rounds/<ブランチの鍵>.tsv）から、
# その Issue のブランチ（wallclock.tsv の start 行の branch 列。無ければローカルブランチ名）の
# 異なる HEAD の個数を合算する。鍵と読み方は書き手のライブラリ（tests/lib/review-round-counter.sh）を
# source して同じ関数で解く。記録が無い・書式が壊れている・ライブラリが読めないときは (unmeasured)
RR_LIB="$TESTS_DIR/lib/review-round-counter.sh"
if [ -r "$RR_LIB" ]; then
  # shellcheck source=../lib/review-round-counter.sh
  . "$RR_LIB"
  RR_STORE="$(cd "$KEY_A" && pwd -P)/ff-review-rounds"
  mkdir -p "$RR_STORE"
  _rr_key() { rr_sanitize "$1"; }
  # 77 のブランチ fix/#77-a（wallclock.tsv の start 行）: 3 行だが HEAD は 2 種 → 2 巡
  { printf '# ff-review-rounds v1\n'; printf '%s\t%s\t%s\n' 1 aaaaaaa1 100 1 aaaaaaa1 101 2 bbbbbbb2 200; } > "$RR_STORE/$(_rr_key 'fix/#77-a').tsv"
  MOUT="$(_metrics 77 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=2" "13i: 巡回カウンタの記録から異なる HEAD の個数（3 行 / 2 種 → 2 巡）を読む"
  # 78 は wallclock.tsv に start があるが記録ファイルが無い → (unmeasured)
  MOUT="$(_metrics 78 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13i: 記録ファイルの無い Issue は (unmeasured)（0 と区別する）"
  out_lacks "$MOUT" "review_rounds=0"          "13i: 記録不在を 0 と書かない"
  # 91 は start 記録が無くローカルブランチ fix/#91-reflog だけがある → ブランチ名から鍵を引く
  { printf '# ff-review-rounds v1\n'; printf '%s\t%s\t%s\n' 1 ccccccc3 300; } > "$RR_STORE/$(_rr_key 'fix/#91-reflog').tsv"
  MOUT="$(_metrics 91 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=1" "13i: start 記録が無ければローカルブランチ名から鍵を引く"
  # 書式の壊れた記録（ヘッダ違い）は (unmeasured)
  printf 'not a header\n1\tddddddd4\t400\n' > "$RR_STORE/$(_rr_key 'fix/#78-b').tsv"
  MOUT="$(_metrics 78 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13i: 書式の壊れた記録は (unmeasured)（黙って 0 巡にしない）"
  # 同じ Issue の 2 本目のブランチ（start 記録なし・ローカルブランチだけ = git worktree add -b の形）は
  # start 記録のブランチと併合して合算する。1 本でも壊れていれば読めた分だけを出さず (unmeasured)
  git -C "$REPO_A" branch -q 'fix/#77-b' >/dev/null 2>&1
  { printf '# ff-review-rounds v1\n'; printf '%s\t%s\t%s\n' 1 eeeeeee5 500; } > "$RR_STORE/$(_rr_key 'fix/#77-b').tsv"
  MOUT="$(_metrics 77 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=3" "13i: start 記録のブランチ（2 巡）とローカルブランチだけの 2 本目（1 巡）を併合して合算する"
  printf 'not a header\n' > "$RR_STORE/$(_rr_key 'fix/#77-b').tsv"
  MOUT="$(_metrics 77 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13i: 2 本のうち 1 本が壊れていれば読めた分だけの合計（2）を出さず (unmeasured)"
  out_lacks "$MOUT" "review_rounds=2"          "13i: 部分的に読めた合計を実測として出さない"
  # ホストが作る claude/issue-<n>-… も、ブランチが消えた後の置き場の走査で拾う
  { printf '# ff-review-rounds v1\n'; printf '%s\t%s\t%s\n' 1 fffffff6 600; } > "$RR_STORE/$(_rr_key 'claude/issue-245-x').tsv"
  MOUT="$(_metrics 245 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=1" "13i: 削除済みの claude/issue-<n>-… の記録を置き場の走査で拾う"
  # 削除済みブランチ（start 記録なし・ローカルブランチも無い = 最初の PR の後片付けで消えた形）の
  # 記録は置き場の走査で拾う。別 Issue（177）の記録は Issue 77 に当たらない
  { printf '# ff-review-rounds v1\n'; printf '%s\t%s\t%s\n' 1 eeeeeee5 500; } > "$RR_STORE/$(_rr_key 'fix/#77-b').tsv"
  git -C "$REPO_A" branch -q -D 'fix/#77-b' >/dev/null 2>&1
  { printf '# ff-review-rounds v1\n'; printf '%s\t%s\t%s\n' 1 fffffff6 600 2 0000007 601; } > "$RR_STORE/$(_rr_key 'fix/#177-b').tsv"
  MOUT="$(_metrics 77 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=3" "13i: ブランチを削除しても置き場の走査で 2 本目（1 巡）を拾い、fix177-b（Issue 177）は混ぜない"
  # ライブラリを読めない配置（tests/lib を持たない複製へ写した effort-report.sh）は (unmeasured)
  NOLIB="$MTMP/nolib"; mkdir -p "$NOLIB/scripts" "$NOLIB/.claude-plugin"
  cp "$REPORT" "$NOLIB/scripts/effort-report.sh"; cp "$PLUGIN_ROOT/.claude-plugin/plugin.json" "$NOLIB/.claude-plugin/"
  MOUT="$(bash "$NOLIB/scripts/effort-report.sh" --issue-metrics 91 --metrics-dir "$MTMP/m" --repo-dir "$REPO_A" 2>/dev/null)"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13i: 巡回カウンタのライブラリを読めない配置では記録があっても (unmeasured)（0 にしない）"
  out_lacks "$MOUT" "review_rounds=1"          "13i: ライブラリ不在で鍵を自前で解かない"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13i: ライブラリを読めない配置では実施した巡も (unmeasured)"
  out_lacks "$MOUT" "review_rounds_reported=1" "13i: ライブラリ不在で実施した巡を hook の 1 にしない"
  # 13k: 実施した巡は別置き場。hook の記録が無くても巡を出し、hook の値は写さない。
  # 同じ HEAD は出どころが違っても 1 巡。壊れたファイルは (unmeasured)。記録口は上限の
  # 置き場を作らず、統合ブランチと detached HEAD ではファイルを作らない。
  echo "検査 13k: 実施した巡の記録を hook の巡回数と別に読む（behavioral）"
  RCD_STORE="$(cd "$KEY_A" && pwd -P)/ff-review-conducted"
  mkdir -p "$RCD_STORE"
  RCR="$PLUGIN_ROOT/scripts/record-conducted-review.sh"
  [ -f "$RCR" ] && ok "13k: record-conducted-review.sh がある" || bad "13k: record-conducted-review.sh が無い"
  _rcd_write() { # <branch> <body...>
    local f="$RCD_STORE/$(_rr_key "$1").tsv"
    shift
    printf '%s\n' "$@" > "$f"
  }
  _rr_write() { # <branch> <rows of round/sha/epoch via remaining args printed as-is>
    local f="$RR_STORE/$(_rr_key "$1").tsv"
    shift
    { printf '# ff-review-rounds v1\n'; printf '%s\n' "$@"; } > "$f"
  }
  # (1) 実施記録だけ（4 行・HEAD は 3 種）。hook のファイルは無い
  _rcd_write 'feature/#8801-only' \
    '# ff-review-conducted v1' \
    $'aaaaaaaa\tcodex-cli\t100' \
    $'aaaaaaaa\treadonly\t101' \
    $'bbbbbbbb\tcounter\t102' \
    $'cccccccc\tsecurity-review\t103'
  MOUT="$(_metrics 8801 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13k: 実施記録だけでは hook の巡回数を埋めない"
  out_has "$MOUT" "review_rounds_reported=3" "13k: 同じ HEAD の別出どころは 1 巡（4 行 / 3 HEAD）"
  out_lacks "$MOUT" "review_rounds_reported=0" "13k: 実施記録がある巡を 0 と書かない"
  out_lacks "$MOUT" "review_rounds_reported=4" "13k: 行数を巡の数にしない"
  # (2) hook 1 HEAD + 実施側の別 HEAD 2 つ → hook は 1、和集合は 3
  _rr_write 'feature/#8802-union' $'1\taaaaaaa1\t100'
  _rcd_write 'feature/#8802-union' \
    '# ff-review-conducted v1' \
    $'bbbbbbb2\tcodex-cli\t200' \
    $'ccccccc3\treadonly\t201'
  MOUT="$(_metrics 8802 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=1" "13k: hook の巡回数は上限側の 1 HEAD のまま"
  out_has "$MOUT" "review_rounds_reported=3" "13k: 実施した巡は上限側と実施側の和集合"
  # (3) 同じ HEAD が両方にある → どちらも 1
  _rr_write 'feature/#8803-same' $'1\tddddddd4\t400'
  _rcd_write 'feature/#8803-same' \
    '# ff-review-conducted v1' \
    $'ddddddd4\ttoolkit\t400'
  MOUT="$(_metrics 8803 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=1" "13k: 同じ HEAD の hook 巡回数は 1"
  out_has "$MOUT" "review_rounds_reported=1" "13k: 同じ HEAD は和集合でも 1 巡"
  # (4) 実施記録が壊れていて hook は読める → 実施した巡だけ (unmeasured)
  _rr_write 'feature/#8804-bad' $'1\teeeeeee5\t500'
  printf 'not a header\n' > "$RCD_STORE/$(_rr_key 'feature/#8804-bad').tsv"
  MOUT="$(_metrics 8804 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=1" "13k: 壊れた実施記録は hook の巡回数を落とさない"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: 壊れた実施記録は和集合を出さず (unmeasured)"
  out_lacks "$MOUT" "review_rounds_reported=1" "13k: 壊れた実施記録を hook の 1 として出さない"
  # (5) 実施記録が無い。hook は 2 HEAD。写さない
  _rr_write 'feature/#8805-copy' $'1\teeeeeee5\t500' $'2\tfffffff6\t501'
  MOUT="$(_metrics 8805 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=2" "13k: 実施記録が無くても hook の巡回数は 2"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: 実施記録が無い Issue は hook の値を写さない"
  out_lacks "$MOUT" "review_rounds_reported=2" "13k: hook の 2 を実施した巡として出さない"
  out_lacks "$MOUT" "review_rounds_reported=0" "13k: 実施記録の不在を 0 と書かない"
  # (6) ヘッダだけの実施記録は 0（欠測ではない）。書き手はヘッダだけを作らない
  printf '%s\n' '# ff-review-conducted v1' > "$RCD_STORE/$(_rr_key 'feature/#8806-empty').tsv"
  MOUT="$(_metrics 8806 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=0" "13k: 読める実施記録の HEAD が 0 件なら 0"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13k: ヘッダだけの実施記録は hook の巡回数を 0 にしない"
  # (7) 記録口。同じ HEAD は増やさない。空コミットの次の HEAD は増やす。上限の置き場は作らない
  _rcr() {
    RCR_RC=0
    RCR_OUT="$(bash "$RCR" --repo-dir "$REPO_A" "$@" 2>"$MTMP/rcr.err")" || RCR_RC=$?
  }
  _rcd_list() { find "$RCD_STORE" -type f -print 2>/dev/null | LC_ALL=C sort; }
  git -C "$REPO_A" checkout -q -b 'feature/#8810-conducted' >/dev/null 2>&1
  _rcr --source nope
  [ "$RCR_RC" = "2" ] && ok "13k: 許さない source は exit 2" || bad "13k: 許さない source の exit が ${RCR_RC}"
  _k8810="$(_rr_key 'feature/#8810-conducted')"
  [ ! -e "$RCD_STORE/${_k8810}.tsv" ] && ok "13k: 失敗した記録は実施記録のファイルを作らない" \
    || bad "13k: 失敗した記録がファイルを作った"
  [ ! -e "$RR_STORE/${_k8810}.tsv" ] && ok "13k: 実施記録の入口は上限の記録を作らない" \
    || bad "13k: 上限の記録が作られた"
  _rcr --source codex-cli
  [ "$RCR_RC" = "0" ] && ok "13k: 最初の HEAD の記録は exit 0" || bad "13k: 最初の記録が exit ${RCR_RC}"
  out_has "$RCR_OUT" "recorded=1" "13k: 最初の HEAD は recorded=1"
  out_has "$RCR_OUT" "rounds=1" "13k: 最初の HEAD は rounds=1"
  case "$RCR_OUT" in
    *"file=${RCD_STORE}/${_k8810}.tsv"*) ok "13k: 記録先は ff-review-conducted のブランチ鍵" ;;
    *) bad "13k: 記録先が期待と違う: [${RCR_OUT}]" ;;
  esac
  _rcr --source readonly
  [ "$RCR_RC" = "0" ] && ok "13k: 同じ HEAD の再記録は exit 0" || bad "13k: 再記録が exit ${RCR_RC}"
  out_has "$RCR_OUT" "recorded=0" "13k: 同じ HEAD の別出どころは recorded=0"
  out_has "$RCR_OUT" "rounds=1" "13k: 同じ HEAD の再記録は rounds=1 のまま"
  [ "$(awk 'END { print NR + 0 }' "$RCD_STORE/${_k8810}.tsv")" = "3" ] \
    && ok "13k: 同じ HEAD の再記録は行を足さない" || bad "13k: 再記録で行が増えた"
  git -C "$REPO_A" commit -q --allow-empty -m 'r2' >/dev/null 2>&1
  _rcr --source counter
  [ "$RCR_RC" = "0" ] && ok "13k: 新しい HEAD の記録は exit 0" || bad "13k: 2 巡目の記録が exit ${RCR_RC}"
  out_has "$RCR_OUT" "recorded=1" "13k: 新しい HEAD は recorded=1"
  out_has "$RCR_OUT" "rounds=2" "13k: 新しい HEAD は rounds=2"
  git -C "$REPO_A" commit -q --allow-empty -m 'r3' >/dev/null 2>&1
  RCR_RC=0
  RCR_OUT="$(FF_REVIEW_ROUND_LIMIT=0 bash "$RCR" --repo-dir "$REPO_A" --source toolkit 2>"$MTMP/rcr.err")" || RCR_RC=$?
  [ "$RCR_RC" = "0" ] && ok "13k: 巡回上限 0 でも記録は exit 0" || bad "13k: 上限 0 の記録が exit ${RCR_RC}"
  out_has "$RCR_OUT" "recorded=1" "13k: 巡回上限 0 でも新しい HEAD は recorded=1"
  out_has "$RCR_OUT" "rounds=3" "13k: 巡回上限 0 でも rounds=3"
  [ ! -e "$RR_STORE/${_k8810}.tsv" ] && ok "13k: 記録後も上限の置き場にファイルを作らない" \
    || bad "13k: 上限の記録が後から作られた"
  MOUT="$(_metrics 8810 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13k: 記録口だけが書いた巡は hook の巡回数に入らない"
  out_has "$MOUT" "review_rounds_reported=3" "13k: 記録口の 3 HEAD を実施した巡として読む"
  # (8) develop / main / detached は記録しない。壊れたファイルと symlink は書き換えない
  _before_files="$(_rcd_list)"
  git -C "$REPO_A" checkout -q -b develop >/dev/null 2>&1
  _rcr --source codex-cli
  [ "$RCR_RC" = "2" ] && [ ! -e "$RCD_STORE/develop.tsv" ] \
    && ok "13k: develop では exit 2 で記録しない" || bad "13k: develop で記録した rc=${RCR_RC}"
  git -C "$REPO_A" checkout -q -b main >/dev/null 2>&1
  _rcr --source codex-cli
  [ "$RCR_RC" = "2" ] && [ ! -e "$RCD_STORE/main.tsv" ] \
    && ok "13k: main では exit 2 で記録しない" || bad "13k: main で記録した rc=${RCR_RC}"
  git -C "$REPO_A" checkout -q --detach >/dev/null 2>&1
  _rcr --source codex-cli
  [ "$RCR_RC" = "2" ] && [ "$(_rcd_list)" = "$_before_files" ] \
    && ok "13k: detached HEAD ではファイルを増やさない" || bad "13k: detached HEAD で記録した rc=${RCR_RC}"
  git -C "$REPO_A" checkout -q -b 'feature/#8811-bad' >/dev/null 2>&1
  _k8811="$(_rr_key 'feature/#8811-bad')"
  printf 'not a header\n' > "$RCD_STORE/${_k8811}.tsv"
  _ck="$(cksum "$RCD_STORE/${_k8811}.tsv" | awk '{ print $1 }')"
  _rcr --source codex-cli
  [ "$RCR_RC" = "2" ] && [ "$(cksum "$RCD_STORE/${_k8811}.tsv" | awk '{ print $1 }')" = "$_ck" ] \
    && ok "13k: 壊れた記録は exit 2 で書き換えない" || bad "13k: 壊れた記録を書き換えた rc=${RCR_RC}"
  git -C "$REPO_A" checkout -q -b 'feature/#8812-link' >/dev/null 2>&1
  _k8812="$(_rr_key 'feature/#8812-link')"
  ln -s "$MTMP/conducted-link-target" "$RCD_STORE/${_k8812}.tsv"
  _rcr --source other
  { [ "$RCR_RC" = "2" ] && [ -L "$RCD_STORE/${_k8812}.tsv" ] && [ ! -e "$RCD_STORE/${_k8812}.tsv" ]; } \
    && ok "13k: symlink の記録は exit 2 で辿って書かない" || bad "13k: symlink を書き換えた rc=${RCR_RC}"
  # (9) Issue に紐づかないブランチ（fix/404-page）の記録を Issue 404 へ誤計上しない
  git -C "$REPO_A" checkout -q -b 'fix/404-page' >/dev/null 2>&1
  _rcr --source codex-cli
  [ "$RCR_RC" = "0" ] && ok "13k: 番号なしブランチでも記録自体は成功する" || bad "13k: 番号なしブランチで失敗 rc=${RCR_RC}"
  MOUT="$(_metrics 404 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: fix/404-page の記録を Issue 404 へ誤計上しない"
  out_lacks "$MOUT" "review_rounds_reported=1" "13k: fix/404-page の巡を Issue 404 の 1 として出さない"
  # (10) 実施記録が正常・上限側が破損の逆パターン → (unmeasured)
  _rcd_write 'feature/#8813-revbad' '# ff-review-conducted v1' '# issue=8813' $'aaaaaaa1\tcodex-cli\t100'
  printf 'broken header\n' > "$RR_STORE/$(_rr_key 'feature/#8813-revbad').tsv"
  MOUT="$(_metrics 8813 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=(unmeasured)" "13k: 上限側破損で hook 巡回数は (unmeasured)"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: 実施側正常でも上限側破損なら和集合を出さず (unmeasured)"
  # (11) 読み取り側の symlink 拒否（実施側 symlink・dangling symlink・上限側 symlink・ディレクトリ symlink）
  _rcd_write 'feature/#8814-sym' '# ff-review-conducted v1' '# issue=8814' $'aaaaaaa1\tcodex-cli\t100'
  ln -s "$MTMP/dangling-target" "$RCD_STORE/$(_rr_key 'feature/#8814-dangling').tsv"
  MOUT="$(_metrics 8814 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: 同一 Issue に dangling symlink が併存すれば (unmeasured)"
  _rcd_write 'feature/#8815-rrsym' '# ff-review-conducted v1' '# issue=8815' $'aaaaaaa1\tcodex-cli\t100'
  _rr_write 'feature/#8815-real' $'1\tbbbbbbb2\t200'
  ln -s "$RR_STORE/$(_rr_key 'feature/#8815-real').tsv" "$RR_STORE/$(_rr_key 'feature/#8815-rrsym').tsv"
  MOUT="$(_metrics 8815 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: 上限側記録が symlink なら読み取り側が拒否して (unmeasured)"
  _rcd_real_dir="$MTMP/rcd-real-dir"
  mv "$RCD_STORE" "$_rcd_real_dir"
  ln -s "$_rcd_real_dir" "$RCD_STORE"
  MOUT="$(_metrics 8801 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: 実施記録の置き場が symlink ディレクトリなら (unmeasured)"
  rm -f "$RCD_STORE"
  mv "$_rcd_real_dir" "$RCD_STORE"
  # (12) --head の短縮 SHA 解決・空値/不正値 exit 2・末尾改行なしファイルへの追記非破壊
  git -C "$REPO_A" checkout -q -b 'feature/#8816-head' >/dev/null 2>&1
  _h8816_1="$(git -C "$REPO_A" rev-parse --short HEAD)"
  git -C "$REPO_A" commit -q --allow-empty -m 'h2' >/dev/null 2>&1
  _h8816_2="$(git -C "$REPO_A" rev-parse HEAD)"
  _rcr --source codex-cli --head ""
  [ "$RCR_RC" = "2" ] && ok "13k: --head 空文字列は exit 2（現在 HEAD にフォールバックしない）" || bad "13k: --head 空文字列の rc=${RCR_RC}"
  _rcr --source codex-cli --head "not-a-commit"
  [ "$RCR_RC" = "2" ] && ok "13k: --head 不正 SHA は exit 2" || bad "13k: --head 不正 SHA の rc=${RCR_RC}"
  _rcr --source codex-cli --head "$_h8816_1"
  [ "$RCR_RC" = "0" ] && out_has "$RCR_OUT" "recorded=1" "13k: --head 短縮 SHA を 40 桁解決して記録できる"
  _k8816="$(_rr_key 'feature/#8816-head')"
  # 末尾改行を落とした有効 TSV へ追記しても破損しないこと
  python3 -c 'import pathlib,sys; p=pathlib.Path(sys.argv[1]); p.write_bytes(p.read_bytes().rstrip(b"\n"))' "$RCD_STORE/${_k8816}.tsv"
  _rcr --source readonly --head "$_h8816_2"
  [ "$RCR_RC" = "0" ] && out_has "$RCR_OUT" "rounds=2" "13k: 末尾改行なし既存ファイルへの追記で破損せず rounds=2"
  # (13) 並列初回記録で 2 つの異なる HEAD が欠落せず両方残る
  git -C "$REPO_A" checkout -q -b 'feature/#8817-race' >/dev/null 2>&1
  _h8817_1="$(git -C "$REPO_A" rev-parse HEAD)"
  git -C "$REPO_A" commit -q --allow-empty -m 'race2' >/dev/null 2>&1
  _h8817_2="$(git -C "$REPO_A" rev-parse HEAD)"
  bash "$RCR" --repo-dir "$REPO_A" --source codex-cli --head "$_h8817_1" >"$MTMP/race1.out" 2>"$MTMP/race1.err" &
  _p1=$!
  bash "$RCR" --repo-dir "$REPO_A" --source readonly --head "$_h8817_2" >"$MTMP/race2.out" 2>"$MTMP/race2.err" &
  _p2=$!
  _rc1=0; _rc2=0
  wait "$_p1" || _rc1=$?
  wait "$_p2" || _rc2=$?
  MOUT="$(_metrics 8817 "$MTMP/m" "$REPO_A")"
  if [ "$_rc1" = "0" ] && [ "$_rc2" = "0" ]; then
    out_has "$MOUT" "review_rounds_reported=2" "13k: 同時初回記録で両 HEAD が欠落せず 2 巡残る"
  else
    bad "13k: 同時初回記録で子プロセスが失敗した（rc1=${_rc1}, rc2=${_rc2}）"
  fi
  # (13a) 競合した mkdir が rc 0 で終わる環境（uutils）でも、取られているロックを取れたことにしない（Issue `#3438`）。
  # 上の (13) は競合が起きた回だけ赤になるので、その結果だけを代役で毎回起こす。待ちの sleep は代役で省く
  git -C "$REPO_A" checkout -q -b 'feature/#8821-held' >/dev/null 2>&1
  _held="$RCD_STORE/$(_rr_key 'feature/#8821-held').tsv"
  if ff_blind_mkdir_write "$MTMP/blind-mkdir" && echo '#!/bin/sh' > "$MTMP/blind-mkdir/sleep" && chmod +x "$MTMP/blind-mkdir/sleep"; then
    mkdir "$_held.lock"
    RCR_RC=0
    PATH="$MTMP/blind-mkdir:$PATH" bash "$RCR" --repo-dir "$REPO_A" --source codex-cli >/dev/null 2>"$MTMP/rcr.err" || RCR_RC=$?
    if [ "$RCR_RC" = 2 ] && [ -d "$_held.lock" ] && [ ! -e "$_held" ] && grep -q 'ロックを取得できません' "$MTMP/rcr.err"; then
      ok "13k: mkdir が rc 0 を返しても、取られているロックの記録は書かずに exit 2"
    else
      bad "13k: 取られているロックを取れたことにした（rc=${RCR_RC}, lock=$([ -d "$_held.lock" ] && echo 残 || echo 無): $(cat "$MTMP/rcr.err")）"
    fi
    rmdir "$_held.lock" 2>/dev/null || true
  else
    bad "13k: mkdir の代役を作れない"
  fi
  # perl が無い環境と、在っても起動できない環境（版を選んでいない shim など）では、これまでどおり mkdir でロックを取る
  if _noperl="$(. "$TESTS_DIR/lib/stall-command.sh" && ff_path_without "$MTMP/no-perl" perl)" \
    && mkdir "$MTMP/broken-perl" && printf '%s\n' '#!/bin/sh' 'exit 126' > "$MTMP/broken-perl/perl" && chmod +x "$MTMP/broken-perl/perl"; then
    for _perl_path in "$_noperl" "$MTMP/broken-perl:$PATH"; do
      case "$_perl_path" in "$_noperl") _perl=無い ;; *) _perl=起動できない ;; esac
      rm -f "$_held"
      RCR_RC=0
      RCR_OUT="$(PATH="$_perl_path" bash "$RCR" --repo-dir "$REPO_A" --source codex-cli 2>"$MTMP/rcr.err")" || RCR_RC=$?
      if [ "$RCR_RC" = 0 ] && [ ! -e "$_held.lock" ]; then out_has "$RCR_OUT" "recorded=1" "13k: perl が${_perl}環境でも記録できる"
      else bad "13k: perl が${_perl}環境で記録できない（rc=${RCR_RC}: $(cat "$MTMP/rcr.err")）"; fi
    done
  else
    bad "13k: perl が無い・起動できない PATH を作れない"
  fi
  # ロックを取る関数は、単独で配る都合で使うファイルごとに写しがある。動きは、上の 3 つの検査がこの記録
  # スクリプトで代表して見る。ここでは、写しが同じ中身であることを見る（公開側には、後から足す 2 つが無い）
  _lock_body() { sed -n '/^[a-z_]*lock_mkdir() {/,/^}/p' "$1" 2>/dev/null | sed 1d; }
  _lock_ref="$(_lock_body "$RCR")"
  _lock_copies=("$PLUGIN_ROOT/scripts/ace-pending.sh" "$PLUGIN_ROOT/scripts/lib/multi-agent-boundary.sh"
    "$PLUGIN_ROOT/docs-template/scripts/ace/run-subagent.sh" "$TESTS_DIR/lib/gate-in-flight.sh")
  [ ! -f "$DEFAULT_ROOT/scripts/sync-dev-toolkit-to-public.sh" ] || _lock_copies+=("$DEFAULT_ROOT/scripts/ace/run-subagent.sh"
    "$DEFAULT_ROOT/plugins/ff-media-toolkit/scripts/lib/codex-version.sh")
  _lock_diff=""
  for _lock_copy in "${_lock_copies[@]}"; do
    [ "$(_lock_body "$_lock_copy")" = "$_lock_ref" ] || _lock_diff="$_lock_diff ${_lock_copy#"$DEFAULT_ROOT"/}"
  done
  if [ -n "$_lock_ref" ] && [ -z "$_lock_diff" ]; then ok "13k: ロックを取る関数の写し ${#_lock_copies[@]} つが同じ中身"
  else bad "13k: ロックを取る関数の写しを読めないか、中身が違う:${_lock_diff:- $RCR}"; fi
  # (13b) fix/404-page の上限側記録と fix/#404-docs の実施記録が併存しても Issue 404 の和集合へ混ぜない
  _rr_write 'fix/404-page' $'1\t11111111\t100'
  _rcd_write 'fix/#404-docs' '# ff-review-conducted v1' '# issue=404' $'22222222\tcodex-cli\t200'
  MOUT="$(_metrics 404 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=1" "13k: fix/404-page の上限側記録を Issue 404 の実施した巡へ混ぜない"
  out_lacks "$MOUT" "review_rounds_reported=2" "13k: fix/404-page の HEAD を足して 2 巡にしない"
  # (13c) 削除済みブランチ相当の .tsv がディレクトリへ置き換わったら (unmeasured)、旧系列は別名 symlink を二重計上しない
  _rcd_write 'feature/#8819-ok' '# ff-review-conducted v1' '# issue=8819' $'33333333\tcodex-cli\t300'
  mkdir -p "$RCD_STORE/feature8819-dir.tsv"
  MOUT="$(_metrics 8819 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=(unmeasured)" "13k: 削除済みブランチの .tsv がディレクトリなら fail-closed で (unmeasured)"
  _rr_write 'feature/#8820-orig' $'1\t44444444\t400'
  ln -s "$RR_STORE/$(_rr_key 'feature/#8820-orig').tsv" "$RR_STORE/feature8820-alias.tsv"
  MOUT="$(_metrics 8820 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds=1" "13k: 旧系列は ff-review-rounds の別名 symlink を二重計上しない"
  out_lacks "$MOUT" "review_rounds=2" "13k: 旧系列で別名 symlink による 2 巡の二重計上を起こさない"
  # (14) 複数ブランチ（削除済みブランチ含む）の和集合と重複 HEAD の 1 巡化、およびリモート既定ブランチ trunk での exit 2
  git -C "$REPO_A" checkout -q -b 'feature/#8818-b1' >/dev/null 2>&1
  _h8818_shared="$(git -C "$REPO_A" rev-parse HEAD)"
  _rcr --source codex-cli --head "$_h8818_shared"
  git -C "$REPO_A" checkout -q -b 'feature/#8818-b2' >/dev/null 2>&1
  _rcr --source readonly --head "$_h8818_shared"
  git -C "$REPO_A" commit -q --allow-empty -m 'b2-new' >/dev/null 2>&1
  _rcr --source counter
  git -C "$REPO_A" checkout -q 'fix/#91-reflog' >/dev/null 2>&1
  git -C "$REPO_A" branch -D 'feature/#8818-b1' 'feature/#8818-b2' >/dev/null 2>&1
  MOUT="$(_metrics 8818 "$MTMP/m" "$REPO_A")"
  out_has "$MOUT" "review_rounds_reported=2" "13k: 削除済み含む複数ブランチで共有 HEAD は 1 巡・和集合 2 巡"
  git -C "$REPO_A" checkout -q -b trunk >/dev/null 2>&1
  git -C "$REPO_A" remote add origin "https://example.invalid/repo.git" >/dev/null 2>&1 || true
  git -C "$REPO_A" update-ref refs/remotes/origin/trunk "$(git -C "$REPO_A" rev-parse HEAD)" >/dev/null 2>&1
  git -C "$REPO_A" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk >/dev/null 2>&1
  _rcr --source codex-cli
  [ "$RCR_RC" = "2" ] && [ ! -e "$RCD_STORE/trunk.tsv" ] \
    && ok "13k: リモート既定ブランチ（trunk）では exit 2 で記録しない" || bad "13k: trunk で記録した rc=${RCR_RC}"
  git -C "$REPO_A" checkout -q 'fix/#91-reflog' >/dev/null 2>&1
else
  skip "13i: 巡回カウンタのライブラリが無い（${RR_LIB}）"
fi

echo "検査 14: wall-clock / 読み込みバイトの hook が記録し、書けないときは止めない（behavioral）"
WC_HOOK="$PLUGIN_ROOT/hooks/record-effort-wallclock.sh"
IB_HOOK="$PLUGIN_ROOT/hooks/record-instruction-bytes.sh"
HOOKS_JSON="$PLUGIN_ROOT/hooks/hooks.json"
for _f in "$WC_HOOK" "$IB_HOOK" "$HOOKS_JSON"; do
  [ -f "$_f" ] || { echo "✗ 検査対象が見つかりません: ${_f}" >&2; exit 1; }
done
HSTATE="$MTMP/state"
_bash_payload() { jq -n --arg c "$1" --arg d "$2" --arg s "${3:-sessX}" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d, session_id: $s, hook_event_name: "PreToolUse"}'; }
_run_hook() { # <hook> <payload> [env...] → HOUT / HRC
  local h="$1" pl="$2"; shift 2
  HRC=0
  HOUT="$(printf '%s' "$pl" | env "$@" bash "$h" 2>/dev/null)" || HRC=$?
}
_run_hook "$WC_HOOK" "$(_bash_payload "git fetch origin --prune && git checkout -B 'chore/#1837-effort' origin/develop" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
{ [ "$HRC" = "0" ] && [ -z "$HOUT" ]; } && ok "14a: ブランチ作成は止めず無出力" || bad "14a: exit=${HRC} out=[${HOUT}]"
_wc_rows() { awk -F '\t' -v e="$1" '$2 == e { print $1 "|" $6 "|" ($7 != "" ? "repo" : "norepo") }' "$HSTATE/metrics/wallclock.tsv" 2>/dev/null; }
case "$(_wc_rows start)" in
  "1837|chore/#1837-effort|repo") ok "14a: git checkout -B のブランチ名から Issue 番号 1837 の start を repo 列つきで記録（連結の後段も読む）" ;;
  *) bad "14a: start 記録が期待と違う: [$(_wc_rows start)]" ;;
esac
_repo_col="$(awk -F '\t' 'NR == 1 { print $7 }' "$HSTATE/metrics/wallclock.tsv" 2>/dev/null)"
[ "$_repo_col" = "$KEY_A" ] && ok "14a: repo 列は cwd の共通 git dir" || bad "14a: repo 列が期待と違う: [${_repo_col}]（期待: ${KEY_A}）"
_run_hook "$WC_HOOK" "$(_bash_payload "git switch -c feature/#42-x" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$WC_HOOK" "$(_bash_payload "gh pr merge 'feature/#42-x' --squash" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
case "$(_wc_rows end)" in
  "42|feature/#42-x|repo") ok "14b: gh pr merge <ブランチ> で Issue 42 の end を記録（git switch -c の start と対）" ;;
  *) bad "14b: end 記録が期待と違う: [$(_wc_rows end)]" ;;
esac
_before="$(wc -l < "$HSTATE/metrics/wallclock.tsv" | tr -d ' ')"
_run_hook "$WC_HOOK" "$(_bash_payload "$(printf '%s\n' "cat > note.md <<'EOF'" "git checkout -b fix/#9-memo" "EOF")" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$WC_HOOK" "$(_bash_payload "git checkout -b spike-no-issue" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$WC_HOOK" "$(_bash_payload "git checkout -b chore/2026-09-23-cleanup" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$WC_HOOK" "$(_bash_payload "echo git checkout -b fix/#10-x" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$WC_HOOK" "$(_bash_payload "git checkout -b fix/#11-x" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE" FF_DEV_TOOLKIT_SKIP=effort-metrics
_run_hook "$WC_HOOK" "$(_bash_payload "git checkout -b fix/#12-x" "$MTMP/not-git")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_after="$(wc -l < "$HSTATE/metrics/wallclock.tsv" | tr -d ' ')"
[ "$_before" = "$_after" ] && ok "14c: heredoc 本文・番号の無いブランチ・# の無い日付入りブランチ・echo の文字列・opt-out・Git 管理外の cwd では記録しない" \
  || bad "14c: 記録してはいけない形で行が増えた（${_before} → ${_after}）: $(tail -n +"$((_before + 1))" "$HSTATE/metrics/wallclock.tsv" | tr '\n\t' '; ')"
# 書けない記録置き場（親がファイル）: 止めず・無出力で抜ける（空振りを 0 や停止にしない）
: > "$MTMP/not-a-dir"
_run_hook "$WC_HOOK" "$(_bash_payload "git checkout -b fix/#12-x" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$MTMP/not-a-dir"
{ [ "$HRC" = "0" ] && [ -z "$HOUT" ]; } && ok "14d: 記録置き場を作れなくても exit 0・無出力（fail-soft）" || bad "14d: exit=${HRC} out=[${HOUT}]"
# 読み込みバイト: SKILL.md / references/*.md / docs 配下の任意の深さ / 本プラグインの Skill を数え、
# 対象外パス・他プラグインの Skill・Git 管理外の cwd は数えない
mkdir -p "$REPO_A/skills/demo" "$REPO_A/src" "$REPO_A/skills/demo/references" "$REPO_A/docs/sub"
printf '0123456789' > "$REPO_A/skills/demo/SKILL.md"
printf 'abc' > "$REPO_A/src/app.md"
printf '12345' > "$REPO_A/skills/demo/references/x.md"
printf '1234567' > "$REPO_A/docs/sub/x.md"
_read_payload() { jq -n --arg f "$1" --arg d "$2" --arg s "${3:-sessX}" '{tool_name: "Read", tool_input: {file_path: $f}, cwd: $d, session_id: $s, hook_event_name: "PreToolUse"}'; }
git -C "$REPO_A" checkout -q -b 'spike-reads' >/dev/null 2>&1
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/skills/demo/SKILL.md" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
{ [ "$HRC" = "0" ] && [ -z "$HOUT" ]; } && ok "14e: Read は止めず無出力" || bad "14e: exit=${HRC} out=[${HOUT}]"
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/src/app.md" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/skills/demo/references/x.md" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/docs/sub/x.md" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$IB_HOOK" "$(jq -n --arg d "$REPO_A" '{tool_name: "Skill", tool_input: {skill: "ff-dev-toolkit:close-issue"}, cwd: $d, session_id: "sessX"}')" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$IB_HOOK" "$(jq -n --arg d "$REPO_A" '{tool_name: "Skill", tool_input: {skill: "other-plugin:close-issue"}, cwd: $d, session_id: "sessX"}')" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/docs/sub/x.md" "$MTMP/not-git")" FF_DEV_TOOLKIT_STATE_DIR="$HSTATE"
_close_bytes="$(wc -c < "$CLOSE_MAIN" | tr -d ' ')"
_ib_rows="$(awk -F '\t' '{ print $1 "|" $2 "|" $3 "|" ($6 != "" ? "repo" : "norepo") }' "$HSTATE/metrics/instruction-bytes.tsv" 2>/dev/null | tr '\n' ' ')"
case "$_ib_rows" in
  "-|sessX|10|repo -|sessX|5|repo -|sessX|7|repo -|sessX|${_close_bytes}|repo ") ok "14e: SKILL.md・references/*.md・docs/sub/*.md の Read と本プラグインの Skill を repo 列つきで数え、対象外パス・他プラグインの Skill・Git 管理外の cwd は数えない（番号の無いブランチ上は Issue 未確定 -）" ;;
  *) bad "14e: 読み込み記録が期待と違う: [${_ib_rows}]（期待: -|sessX|10|repo -|sessX|5|repo -|sessX|7|repo -|sessX|${_close_bytes}|repo）" ;;
esac
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/skills/demo/SKILL.md" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$MTMP/not-a-dir"
{ [ "$HRC" = "0" ] && [ -z "$HOUT" ]; } && ok "14f: 記録置き場を作れなくても exit 0・無出力（fail-soft）" || bad "14f: exit=${HRC} out=[${HOUT}]"
# 14h: end-to-end — `<type>/#<n>-…` ブランチを切る fixture リポジトリで、hook の記録から
# --issue-metrics の回収までを 1 本通す（ブランチ前の読み込みは同じセッションの Issue へ寄る）
REPO_E="$MTMP/repoE"; ESTATE="$MTMP/state-e"
_mk_repo "$REPO_E" >/dev/null || { echo "✗ fixture リポジトリを作成できません: $REPO_E" >&2; exit 1; }
mkdir -p "$REPO_E/docs"
printf '1234' > "$REPO_E/docs/pre.md"
printf '123456789' > "$REPO_E/docs/a.md"
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_E/docs/pre.md" "$REPO_E" sessE)" FF_DEV_TOOLKIT_STATE_DIR="$ESTATE"
_run_hook "$WC_HOOK" "$(_bash_payload "git checkout -b 'feature/#88-e2e'" "$REPO_E" sessE)" FF_DEV_TOOLKIT_STATE_DIR="$ESTATE"
git -C "$REPO_E" checkout -q -b 'feature/#88-e2e' >/dev/null 2>&1
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_E/docs/a.md" "$REPO_E" sessE)" FF_DEV_TOOLKIT_STATE_DIR="$ESTATE"
MOUT="$(_metrics 88 "$ESTATE/metrics" "$REPO_E")"
out_has "$MOUT" "wallclock_source=hook"  "14h: ブランチ作成の hook 記録から開始を取る（end-to-end）"
out_has "$MOUT" "wallclock_actual_h=0.0" "14h: 開始から書き戻し時点までの wall-clock を回収する"
out_has "$MOUT" "instruction_bytes=13"   "14h: ブランチ前（4）と後（9）の読み込みを Issue 88 として回収する"
# hooks.json への配線（既存の Bash ガードを外していないことも見る）
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("record-effort-wallclock.sh"))' "$HOOKS_JSON" >/dev/null 2>&1 \
  && jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-effort-actual.sh"))' "$HOOKS_JSON" >/dev/null 2>&1; then
  ok "14g: record-effort-wallclock.sh が PreToolUse（Bash）に配線され、既存ガードも残っている"
else
  bad "14g: hooks.json の PreToolUse（Bash）に record-effort-wallclock.sh が無い、または既存ガードが外れている"
fi
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Read|Skill") | .hooks[] | select(.command | contains("record-instruction-bytes.sh"))' "$HOOKS_JSON" >/dev/null 2>&1; then
  ok "14g: record-instruction-bytes.sh が PreToolUse（Read|Skill）に配線されている"
else
  bad "14g: hooks.json の PreToolUse（Read|Skill）に record-instruction-bytes.sh が無い"
fi
contains "$FINISH" "--issue-metrics" "close-issue 5a が hook の記録の読み手を呼ぶ（finish.sh precheck 経由）"
contains "$CLOSE" "effort_wallclock_actual" "close-issue 5a が wall-clock を書き戻す"
contains "$CLOSE" "effort_instruction_bytes" "close-issue 5a が読み込みバイトを書き戻す"
contains "$CLOSE" "effort_review_rounds" "close-issue 5a がレビュー巡回数を書き戻す"
contains "$CLOSE" "effort_review_rounds_reported" "close-issue 5a が実施した巡を書き戻す"
contains "$CLOSE" "effort_gate_minutes" "close-issue 5a がゲート分を書き戻す"
contains "$CLOSE" "(unmeasured)" "close-issue 5a が記録なしを (unmeasured) と書く（0 と書かない）"
# 14i: ゲート分の記録器（tests/run-all.sh が終了時に呼ぶ）。Issue 番号付きブランチでだけ 1 行書き、
# 統合ブランチ・番号の無いブランチ・秒が数値でない・opt-out・Git 管理外では書かない（fail-soft）
GM_REC="$PLUGIN_ROOT/scripts/record-gate-minutes.sh"
RUNNER="$PLUGIN_ROOT/tests/run-all.sh"
if [ -f "$GM_REC" ]; then
  REPO_G="$MTMP/repoG"; GSTATE="$MTMP/state-g/metrics"
  _mk_repo "$REPO_G" >/dev/null || { echo "✗ fixture リポジトリを作成できません: $REPO_G" >&2; exit 1; }
  _gm() { bash "$GM_REC" --repo-dir "$REPO_G" --metrics-dir "$GSTATE" "$@" >/dev/null 2>&1; echo $?; }
  _gm_rows() { [ -f "$GSTATE/gate.tsv" ] && awk 'END { print NR + 0 }' "$GSTATE/gate.tsv" || echo 0; }
  git -C "$REPO_G" checkout -q -B develop >/dev/null 2>&1
  [ "$(_gm --seconds 90 --status pass --mode fast)" = "0" ] && [ "$(_gm_rows)" = "0" ] \
    && ok "14i: 番号の無い既定ブランチ（develop）では記録せず exit 0" || bad "14i: develop で記録した（rows=$(_gm_rows)）"
  git -C "$REPO_G" checkout -q -b 'chore/2026-09-23-cleanup' >/dev/null 2>&1
  _gm --seconds 90 --status pass --mode fast >/dev/null
  [ "$(_gm_rows)" = "0" ] && ok "14i: # の無い日付入りブランチの 2026 を Issue 番号として記録しない" \
    || bad "14i: 日付入りブランチで記録した: $(tr '\n\t' '; ' < "$GSTATE/gate.tsv" 2>/dev/null)"
  git -C "$REPO_G" checkout -q -b 'chore/#66-gate' >/dev/null 2>&1
  _gm --seconds 90 --status pass --mode fast >/dev/null
  _gm --seconds 1230 --status fail --mode full >/dev/null
  _gm --seconds abc --status pass --mode fast >/dev/null
  FF_DEV_TOOLKIT_SKIP=update-check,effort-metrics bash "$GM_REC" --repo-dir "$REPO_G" --metrics-dir "$GSTATE" --seconds 5 >/dev/null 2>&1
  bash "$GM_REC" --repo-dir "$MTMP/not-git" --metrics-dir "$GSTATE" --seconds 5 >/dev/null 2>&1
  [ "$(_gm_rows)" = "2" ] && ok "14i: Issue 番号付きブランチで秒が数値の 2 回だけ記録（abc・opt-out・Git 管理外は書かない）" \
    || bad "14i: 記録行数が期待と違う: $(_gm_rows)（期待 2）: $(tr '\n\t' '; ' < "$GSTATE/gate.tsv" 2>/dev/null)"
  _gm_cols="$(awk -F '\t' 'NR == 2 { print $1 "|" $2 "|" $5 "|" $6 "|" $7 "|" $8 "|" ($9 != "" ? "repo" : "norepo") }' "$GSTATE/gate.tsv" 2>/dev/null)"
  [ "$_gm_cols" = "66|gate|1230|full|fail|chore/#66-gate|repo" ] && ok "14i: 列は issue / gate / epoch / iso / seconds / mode / status / branch / repo（赤い回も記録する）" \
    || bad "14i: 列が期待と違う: [${_gm_cols}]"
  MOUT="$(_metrics 66 "$GSTATE" "$REPO_G")"
  out_has "$MOUT" "gate_minutes=22" "14i: 記録器 → 読み手を 1 本通す（90 + 1230 秒 = 22 分）"
  git -C "$REPO_G" checkout -q -b 'spike-no-issue' >/dev/null 2>&1
  _gm --seconds 30 >/dev/null
  [ "$(_gm_rows)" = "2" ] && ok "14i: 番号の無いブランチでは記録しない" || bad "14i: 番号の無いブランチで記録した（rows=$(_gm_rows)）"
  [ "$(_gm --bogus)" = "2" ] && ok "14i: 未知の引数は使い方の誤りとして exit 2" || bad "14i: 未知の引数で exit 2 にならない"
  # --branch は現在のブランチより優先する（run-all.sh は開始時のブランチを渡す）
  _gm --seconds 60 --status pass --mode fast --branch 'fix/#68-start' >/dev/null
  _gm_last="$(awk -F '\t' 'END { print $1 "|" $8 }' "$GSTATE/gate.tsv" 2>/dev/null)"
  [ "$_gm_last" = "68|fix/#68-start" ] && ok "14i: --branch が現在のブランチ（spike-no-issue）より優先され Issue 68 として記録する" \
    || bad "14i: --branch の優先が期待と違う: [${_gm_last}]"
  # 14j: run-all.sh の記録ブロック（>>> ff-gate-record-block）を単独で抽出して走らせ、鮮度記録が
  # 書かれない回（FF_GATE_RECORD=0）でもゲート分が記録されること・帰属先が開始時のブランチである
  # こと・部分実行の緑が partial になることを固定する（呼び出しの綴りが残っているだけの状態では緑にしない）
  BLOCK="$MTMP/gate-record-block.sh"
  awk '/^# >>> ff-gate-record-block/ { grab = 1; next } /^# <<< ff-gate-record-block/ { grab = 0 } grab { print }' "$RUNNER" > "$BLOCK"
  JSTATE="$MTMP/state-j"
  mkdir -p "$REPO_G/tests" "$REPO_G/scripts/lib"
  cp "$GM_REC" "$REPO_G/scripts/record-gate-minutes.sh"
  cp "$PLUGIN_ROOT/scripts/lib/branch-issue.sh" "$REPO_G/scripts/lib/branch-issue.sh"
  _run_block() { # <status> <using_default> <fast> → block 内の ff_record_gate_head を実行
    ( cd "$REPO_G/tests" && env FF_DEV_TOOLKIT_STATE_DIR="$JSTATE" FF_GATE_RECORD=0 bash -c '
        set -uo pipefail
        SCRIPT_DIR="$1"; FF_GATE_START_EPOCH=$(( $(date +%s) - 120 )); FF_GATE_START_BRANCH="chore/#67-block"
        USING_DEFAULT_SCRIPTS="$4"; FAST_MODE="$5"; CHANGED_MODE=0
        PASSED=(a); FAILED=(); SKIPPED=(); NOT_RUN=(); FAST_EXCLUDED=(); REQUIRED_SKIPPED=(); STALE=()
        . "$2" && ff_record_gate_head "$3"
      ' _ "$REPO_G/tests" "$BLOCK" "$@" ) >/dev/null 2>&1
  }
  if [ "$(awk 'END { print NR + 0 }' "$BLOCK")" -ge 5 ]; then
    _run_block pass 1 1
    _j="$(awk -F '\t' 'NR == 1 { print $1 "|" ($5 >= 120 ? "sec>=120" : "sec<120") "|" $6 "|" $7 "|" $8 }' "$JSTATE/metrics/gate.tsv" 2>/dev/null)"
    [ "$_j" = "67|sec>=120|fast|pass|chore/#67-block" ] && ok "14j: 記録ブロック単独で FF_GATE_RECORD=0 でもゲート分を開始ブランチ chore/#67-block へ記録する（鮮度記録から独立）" \
      || bad "14j: 記録ブロック単独の記録が期待と違う: [${_j}]（期待 67|sec>=120|fast|pass|chore/#67-block）"
    _run_block pass 0 0
    _j="$(awk -F '\t' 'NR == 2 { print $6 "|" $7 }' "$JSTATE/metrics/gate.tsv" 2>/dev/null)"
    [ "$_j" = "explicit|partial" ] && ok "14j: 明示引数の緑は鮮度記録と同じく explicit / partial で記録する" \
      || bad "14j: 部分実行の写像が期待と違う: [${_j}]（期待 explicit|partial）"
    _run_block fail 1 0
    _j="$(awk -F '\t' 'NR == 3 { print $6 "|" $7 }' "$JSTATE/metrics/gate.tsv" 2>/dev/null)"
    [ "$_j" = "full|fail" ] && ok "14j: 赤い回も full / fail で記録する" || bad "14j: 赤い回の記録が期待と違う: [${_j}]"
    # 入れ子（suite が本ランナーを明示引数で再起動した回）は記録しない
    FF_ENTERED_NESTED=1 _run_block pass 0 0
    _j="$(awk 'END { print NR + 0 }' "$JSTATE/metrics/gate.tsv" 2>/dev/null)"
    [ "$_j" = "3" ] && ok "14j: 入れ子の実行（FF_ENTERED_NESTED=1）は記録しない（外側の 1 回に含まれる）" \
      || bad "14j: 入れ子の実行を記録した（rows=${_j}、期待 3）"
    # env を隔離した入れ子（FF_ENTERED_NESTED が届かない回）: 書く側（>>> ff-gate-marker-block の
    # ff_gate_marker_set）をこの suite 自身（子の祖先）の PID で実行し、子の記録ブロックが入れ子と
    # 判定することを測る。書く側は利用者のロケール（ja_JP.UTF-8）、読む側は env 隔離の子が固定される
    # C.UTF-8 と別の TZ — lstart の表記が変わっても一致すること（LC_ALL=C TZ=UTC0 の固定）を含む
    MBLOCK="$MTMP/gate-marker-block.sh"
    awk '/^# >>> ff-gate-marker-block/ { grab = 1; next } /^# <<< ff-gate-marker-block/ { grab = 0 } grab { print }' "$RUNNER" > "$MBLOCK"
    _jm_dir="$(git -C "$REPO_G" rev-parse --absolute-git-dir 2>/dev/null)/ff-dev-toolkit/run-all-in-flight"
    _mset() { # [NAME=VALUE ...] → 本 suite のシェル（$$）として ff_gate_marker_set を実行し、置いたファイルを stdout
      ( SCRIPT_DIR="$REPO_G/tests"; FF_ENTERED_NESTED=0; GATE_MARKER_FILE=""
        for _kv in "$@"; do export "${_kv?}"; done
        . "$MBLOCK" && ff_gate_marker_set; printf '%s' "$GATE_MARKER_FILE" ) 2>/dev/null
    }
    # ps が開始時刻を返さない環境を作る偽の ps（ppid の問い合わせは本物へ渡す）
    mkdir -p "$MTMP/fakeps"
    printf '#!/bin/sh\ncase "$*" in *lstart*) exit 1 ;; esac\nexec /bin/ps "$@"\n' > "$MTMP/fakeps/ps"
    chmod +x "$MTMP/fakeps/ps"
    if [ "$(awk 'END { print NR + 0 }' "$MBLOCK")" -lt 5 ]; then
      bad "14j: 走行中マーカーの書き手を抽出できません（マーカー >>> ff-gate-marker-block を確認）"
    elif [ -z "$(LC_ALL=C ps -o lstart= -p "$$" 2>/dev/null)" ]; then
      skip "14j: ps -o lstart= が使えないため env 隔離の入れ子を検査できません（記録側はこの環境で環境変数の判定だけに倒れる）"
    else
      _jm_file="$(_mset LC_ALL=ja_JP.UTF-8 TZ=UTC0)"
      if [ "$_jm_file" = "$_jm_dir/$$" ] && [ -s "$_jm_file" ]; then
        ok "14j: ff_gate_marker_set が git dir の ff-dev-toolkit/run-all-in-flight/<PID> へ開始時刻を書く"
      else
        bad "14j: ff_gate_marker_set のマーカーが期待と違う: [${_jm_file}]（期待 ${_jm_dir}/$$ が非空）"
      fi
      LC_ALL=C.UTF-8 TZ=Asia/Tokyo FF_ENTERED_NESTED=0 _run_block pass 0 0
      _j="$(awk 'END { print NR + 0 }' "$JSTATE/metrics/gate.tsv" 2>/dev/null)"
      [ "$_j" = "3" ] && ok "14j: env を隔離した入れ子（祖先の走行中マーカーあり・書き手 ja_JP.UTF-8 / 読み手 C.UTF-8 + Asia/Tokyo）は記録しない" \
        || bad "14j: env を隔離した入れ子を記録した（rows=${_j}、期待 3。ロケール / TZ の固定を確認）"
      # PID が同じでも開始時刻が違うマーカー（前回の異常終了の残骸が再利用 PID を指す形）では
      # 入れ子にしない — 手で回した明示実行を従来どおり 1 行記録する
      printf 'stale\n' > "$_jm_dir/$$"
      FF_ENTERED_NESTED=0 _run_block pass 0 0
      _j="$(awk -F '\t' 'END { print NR "|" $6 "|" $7 }' "$JSTATE/metrics/gate.tsv" 2>/dev/null)"
      [ "$_j" = "4|explicit|partial" ] && ok "14j: 開始時刻の合わない残骸マーカーでは入れ子にせず、明示実行を explicit / partial で 1 行記録する" \
        || bad "14j: 残骸マーカーで記録が期待と違う: [${_j}]（期待 4|explicit|partial）"
      # 開始時刻を取れない（ps が失敗する）とき: 書く側はマーカーを置かず、読む側は空同士を一致させない
      rm -f "$_jm_dir/$$"
      _jm_file="$(_mset PATH="$MTMP/fakeps:$PATH")"
      { [ -z "$_jm_file" ] && [ ! -e "$_jm_dir/$$" ]; } && ok "14j: 開始時刻を取れない回は走行中マーカーを置かない" \
        || bad "14j: 開始時刻を取れないのにマーカーを置いた: [${_jm_file}]"
      : > "$_jm_dir/$$"
      PATH="$MTMP/fakeps:$PATH" FF_ENTERED_NESTED=0 _run_block pass 0 0
      _j="$(awk 'END { print NR + 0 }' "$JSTATE/metrics/gate.tsv" 2>/dev/null)"
      [ "$_j" = "5" ] && ok "14j: 空のマーカーと取れない開始時刻（空同士）を一致させず、明示実行を記録する" \
        || bad "14j: 空同士の一致で入れ子扱いにした（rows=${_j}、期待 5）"
      rm -f "$_jm_dir/$$"
    fi
    # 本物の経路: fixture リポジトリに複製した run-all.sh を外側で起動し、その suite が `env -i`
    # （PATH / HOME / 記録置き場だけを渡す）で同じ run-all.sh を子として再起動する。gate.tsv は外側の
    # 1 行だけで、終了後にマーカーが残らないこと（ff_gate_marker_set の呼び出しと後片付けの配線）
    REPO_E="$MTMP/repoE"; ESTATE="$MTMP/state-e"
    if _mk_repo "$REPO_E" >/dev/null; then
      mkdir -p "$REPO_E/tests/lib" "$REPO_E/tests/leaf" "$REPO_E/tests/child" "$REPO_E/scripts/lib"
      cp "$RUNNER" "$REPO_E/tests/run-all.sh"
      cp "$GM_REC" "$REPO_E/scripts/record-gate-minutes.sh"
      cp "$PLUGIN_ROOT/scripts/lib/branch-issue.sh" "$REPO_E/scripts/lib/branch-issue.sh"
      [ ! -f "$PLUGIN_ROOT/tests/lib/utf8-locale.sh" ] || cp "$PLUGIN_ROOT/tests/lib/utf8-locale.sh" "$REPO_E/tests/lib/"
      printf '#!/usr/bin/env bash\necho "✓ leaf: pass"\n' > "$REPO_E/tests/leaf/verify.sh"
      printf '%s\n' '#!/usr/bin/env bash' 'd="$(cd "$(dirname "$0")/.." && pwd)"' \
        'env -i PATH="$PATH" HOME="$HOME" FF_DEV_TOOLKIT_STATE_DIR="$FF_DEV_TOOLKIT_STATE_DIR" bash "$d/run-all.sh" "$d/leaf/verify.sh" >/dev/null 2>&1 || exit 1' \
        'echo "✓ child: pass"' > "$REPO_E/tests/child/verify.sh"
      chmod +x "$REPO_E/tests/leaf/verify.sh" "$REPO_E/tests/child/verify.sh"
      git -C "$REPO_E" add -A >/dev/null 2>&1 && git -C "$REPO_E" commit -q -m fixture >/dev/null 2>&1
      git -C "$REPO_E" checkout -q -b 'chore/#69-nested' >/dev/null 2>&1
      env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED \
        FF_DEV_TOOLKIT_STATE_DIR="$ESTATE" FF_GATE_RECORD=0 FF_RUN_ALL_JOBS=1 \
        bash "$REPO_E/tests/run-all.sh" "$REPO_E/tests/child/verify.sh" >"$MTMP/e2e.log" 2>&1
      _e_rc=$?
      _j="$(awk -F '\t' '{ n++; last = $1 "|" $6 "|" $7 } END { print n + 0 "|" last }' "$ESTATE/metrics/gate.tsv" 2>/dev/null)"
      _e_left="$(ls "$(git -C "$REPO_E" rev-parse --absolute-git-dir)/ff-dev-toolkit/run-all-in-flight" 2>/dev/null | wc -l | tr -d ' ')"
      { [ "$_e_rc" = "0" ] && [ "$_j" = "1|69|explicit|partial" ]; } \
        && ok "14j: 本物の run-all.sh が env -i で子を再起動しても gate.tsv は外側の 1 行（explicit / partial）だけ" \
        || bad "14j: env -i の入れ子経路の記録が期待と違う: rc=${_e_rc} [${_j}]（期待 rc=0 1|69|explicit|partial）: $(tail -3 "$MTMP/e2e.log" | tr '\n' ' ')"
      [ "$_e_left" = "0" ] && ok "14j: 外側の run-all.sh は終了時に走行中マーカーを消す" \
        || bad "14j: 走行中マーカーが残った（${_e_left} 件）"
      # 14k: 単体 run-all/verify.sh 等の fixture 実行が実環境の metrics/gate.tsv へ混入しない構造契約（OBS-582）
      # (1) 書き手側の隔離: run-all/verify.sh 冒頭（run_runner / suite_cases_source より前）が
      #     FF_DEV_TOOLKIT_STATE_DIR を一時ディレクトリへ逃がし、merge-freshness /
      #     precommit-selftest-pairs / public-layout の直接 run-all.sh 起動も隔離する
      contains "$TESTS_DIR/run-all/verify.sh" 'export FF_DEV_TOOLKIT_STATE_DIR="$RUN_WORK/state"' \
        "14k: run-all/verify.sh は単体実行時に FF_DEV_TOOLKIT_STATE_DIR を一時ディレクトリへ隔離する"
      _k_exp_ln="$(awk '/^[[:space:]]*export FF_DEV_TOOLKIT_STATE_DIR="\$RUN_WORK\/state"[[:space:]]*$/ { print NR; exit }' "$TESTS_DIR/run-all/verify.sh")"
      _k_run_ln="$(awk '/^run_runner\(\)/ { print NR; exit }' "$TESTS_DIR/run-all/verify.sh")"
      _k_src_ln="$(awk '/^[[:space:]]*suite_cases_source / { print NR; exit }' "$TESTS_DIR/run-all/verify.sh")"
      if [ -n "$_k_exp_ln" ] && [ -n "$_k_run_ln" ] && [ -n "$_k_src_ln" ] && [ "$_k_exp_ln" -lt "$_k_run_ln" ] && [ "$_k_exp_ln" -lt "$_k_src_ln" ]; then
        ok "14k: run-all/verify.sh の非コメント行 export FF_DEV_TOOLKIT_STATE_DIR 隔離が run_runner / suite_cases_source より前にある"
      else
        bad "14k: run-all/verify.sh の FF_DEV_TOOLKIT_STATE_DIR 隔離位置が不正（export=${_k_exp_ln:-none}, run_runner=${_k_run_ln:-none}, cases=${_k_src_ln:-none}）"
      fi
      contains "$TESTS_DIR/merge-freshness/verify.sh" 'FF_DEV_TOOLKIT_STATE_DIR="$WORK/state"' \
        "14k: merge-freshness/verify.sh の run-all.sh 直接起動も FF_DEV_TOOLKIT_STATE_DIR を隔離する"
      contains "$TESTS_DIR/precommit-selftest-pairs/verify.sh" 'FF_DEV_TOOLKIT_STATE_DIR="$TMP/state"' \
        "14k: precommit-selftest-pairs/verify.sh の run-all.sh 直接起動も FF_DEV_TOOLKIT_STATE_DIR を隔離する"
      contains "$TESTS_DIR/public-layout/verify.sh" 'FF_DEV_TOOLKIT_STATE_DIR="$WORK/state"' \
        "14k: public-layout/verify.sh の run-all.sh 直接起動も FF_DEV_TOOLKIT_STATE_DIR を隔離する"
      # (2) 仕様定義の一致: effort.md と record-gate-minutes.sh が mode=explicit を合算対象外と明記する
      contains "$CLOSE" 'mode=fast` / `full` / `changed`' \
        "14k: effort.md に gate_minutes / gate_runs の集計対象モード（fast / full / changed）が明記されている"
      contains "$CLOSE" 'mode=explicit` 等の明示引数実行は合算しない' \
        "14k: effort.md に mode=explicit 非合算が明記されている"
      contains "$GM_REC" 'mode=explicit 等）は' \
        "14k: record-gate-minutes.sh に mode=explicit の扱いが明記されている"
      contains "$GM_REC" '計上対象から外す' \
        "14k: record-gate-minutes.sh に mode=explicit 等を計上対象から外す仕様が明記されている"
      # (3) 動的実測: 実ゲート 1 回（mode=fast / 120 秒 = 2 分）の後、単体 verify 相当の明示引数実行を
      #     (a) FF_DEV_TOOLKIT_STATE_DIR 隔離下で回せば rc=0 かつ隔離先へ explicit 行が書かれ、実 gate.tsv の行数は増えず、
      #     (b) 仮に未隔離のまま explicit 行（実起動 + 600 秒の explicit 行）が追記されても
      #         effort-report.sh --issue-metrics は実ゲート 1 回 / 2 分だけを返す
      KSTATE="$MTMP/state-k"
      KISO="$MTMP/state-k-isolated"
      bash "$GM_REC" --repo-dir "$REPO_E" --metrics-dir "$KSTATE/metrics" --seconds 120 --status pass --mode fast --branch 'chore/#69-nested' >/dev/null 2>&1
      _k_before="$(awk 'END { print NR + 0 }' "$KSTATE/metrics/gate.tsv" 2>/dev/null)"
      _k_iso_rc=0
      env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED \
        FF_DEV_TOOLKIT_STATE_DIR="$KISO" FF_GATE_RECORD=0 FF_RUN_ALL_JOBS=1 \
        bash "$REPO_E/tests/run-all.sh" "$REPO_E/tests/leaf/verify.sh" >/dev/null 2>&1 || _k_iso_rc=$?
      _k_after_iso="$(awk 'END { print NR + 0 }' "$KSTATE/metrics/gate.tsv" 2>/dev/null)"
      _k_iso_rec="$(awk -F '\t' '{ n++; last = $1 "|" $6 "|" $7 } END { print n + 0 "|" last }' "$KISO/metrics/gate.tsv" 2>/dev/null)"
      if [ "$_k_iso_rc" -eq 0 ] && [ "$_k_iso_rec" = "1|69|explicit|partial" ] && [ "$_k_before" = "1" ] && [ "$_k_after_iso" = "1" ]; then
        ok "14k: FF_DEV_TOOLKIT_STATE_DIR 隔離下の単体 run-all.sh 実行は rc=0 で隔離先へ 1 行書き、実 gate.tsv は 1 行も増えない"
      else
        bad "14k: 隔離下の単体実行が期待と違う（rc=${_k_iso_rc}, iso=[${_k_iso_rec}], real=${_k_before}->${_k_after_iso}）"
      fi
      _k_uniso_rc=0
      env -u FF_RUN_ALL_NESTED -u FF_RUN_ALL_FAST -u FF_RUN_ALL_FULL -u FF_RUN_ALL_CHANGED \
        FF_DEV_TOOLKIT_STATE_DIR="$KSTATE" FF_GATE_RECORD=0 FF_RUN_ALL_JOBS=1 \
        bash "$REPO_E/tests/run-all.sh" "$REPO_E/tests/leaf/verify.sh" >/dev/null 2>&1 || _k_uniso_rc=$?
      bash "$GM_REC" --repo-dir "$REPO_E" --metrics-dir "$KSTATE/metrics" --seconds 600 --status partial --mode explicit --branch 'chore/#69-nested' >/dev/null 2>&1
      _k_after_uniso="$(awk 'END { print NR + 0 }' "$KSTATE/metrics/gate.tsv" 2>/dev/null)"
      KMOUT="$(_metrics 69 "$KSTATE/metrics" "$REPO_E")"
      [ "$_k_uniso_rc" -eq 0 ] && [ "$_k_after_uniso" = "3" ] \
        && ok "14k: 未隔離の明示引数実行（rc=0）+ 600 秒 explicit 行で gate.tsv が 3 行になる（フィルタ実測の前提）" \
        || bad "14k: 未隔離 explicit 行が gate.tsv に書かれなかった（rc=${_k_uniso_rc}, rows=${_k_after_uniso}、前提不成立）"
      out_has "$KMOUT" "gate_runs=1"    "14k: 未隔離 explicit 行が混入しても effort-report.sh の gate_runs は実ゲート 1 回と一致する"
      out_has "$KMOUT" "gate_minutes=2" "14k: 未隔離 explicit 600 秒が混入しても effort-report.sh の gate_minutes は実ゲート 2 分と一致する（12 分にならない）"
    else
      bad "14j: fixture リポジトリを作成できません: $REPO_E"
    fi
  else
    bad "14j: 記録ブロックを抽出できません（マーカー >>> ff-gate-record-block を確認）"
  fi
else
  bad "14i: 記録器が見つかりません: ${GM_REC}"
fi

echo "検査 15: ブランチ名の解析の入力表と、記録・読み手の経路（behavioral）"
BI_LIB="$PLUGIN_ROOT/scripts/lib/branch-issue.sh"
GROK_SHIM="$PLUGIN_ROOT/scripts/grok/hook-shim.sh"
for _f in "$BI_LIB" "$GROK_SHIM"; do
  [ -f "$_f" ] || { echo "✗ 検査対象が見つかりません: ${_f}" >&2; exit 1; }
done
# 1 行 = <ブランチ名>|<期待する Issue 番号（空 = 読まない）>。表が空でも緑にならないよう件数も固定する
_bi_seen=0
while IFS='|' read -r _b _want; do
  [ -n "$_b" ] || continue
  _bi_seen=$((_bi_seen + 1))
  _got="$(bash -c '. "$1" && ff_branch_issue "$2"' _ "$BI_LIB" "$_b" 2>/dev/null)"
  [ "$_got" = "$_want" ] && ok "15a: ${_b} → ${_want:-（読まない）}" || bad "15a: ${_b}: 期待 [${_want}] 実際 [${_got}]"
done <<'EOF'
feature/#2637-x|2637
fix/#77|77
codex/#2635-katex|2635
codex/274-x|274
claude/264-x|264
claude/issue-245-x|245
grok/274-x|274
codex/2034-hero-video-tests|2034
codex/2634-10-items|2634
codex/issue-53-ops|53
chore/2026-09-23-cleanup|
codex/2026-09-23-x|
claude/issue-2026-09-x|
codex/20261105-x|
chore/ace-from-pr-7233|
fix/404-page|
feature/274-x|
develop|
codex/bpr-layout|
EOF
[ "$_bi_seen" -eq 19 ] && ok "15a: 入力表 19 件を全件通した" || bad "15a: 入力表の件数が違う: ${_bi_seen}"
# `/` の直後でない `#` は読まない。名前は公開同期の番号参照検査に当たらないよう組み立てる
_retro_name="chore/retro-from-pr-6157-"'#'"6156"
_got="$(bash -c '. "$1" && ff_branch_issue "$2"' _ "$BI_LIB" "$_retro_name" 2>/dev/null)"
[ -z "$_got" ] && ok "15a: 途中に # を含む振り返りのブランチは読まない" || bad "15a: 途中の # を読んだ: [${_got}]"
BSTATE="$MTMP/state-branch"
for _b in codex/274-x claude/issue-245-x grok/31-x; do
  _run_hook "$WC_HOOK" "$(_bash_payload "git switch -c $_b" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$BSTATE"
done
for _b in codex/2026-09-23-x fix/404-page chore/ace-from-pr-7233; do
  _run_hook "$WC_HOOK" "$(_bash_payload "git switch -c $_b" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$BSTATE"
done
_b_rows="$(awk -F '\t' '{ print $1 "|" $6 }' "$BSTATE/metrics/wallclock.tsv" 2>/dev/null | tr '\n' ' ')"
[ "$_b_rows" = "274|codex/274-x 245|claude/issue-245-x 31|grok/31-x " ] \
  && ok "15b: ホストが作るブランチの start を Issue 番号付きで記録し、Issue でない名前は記録しない" \
  || bad "15b: wall-clock の記録が期待と違う: [${_b_rows}]"
# grok の入力（run_terminal_command）をシム経由で渡しても同じ規則で記録する
_g_before="$(wc -l < "$BSTATE/metrics/wallclock.tsv" | tr -d ' ')"
jq -n --arg d "$REPO_A" '{tool_name: "run_terminal_command", tool_input: {command: "git switch -c grok/77-x"}, cwd: $d, session_id: "sessG", hook_event_name: "PreToolUse"}' \
  | env FF_DEV_TOOLKIT_STATE_DIR="$BSTATE" bash "$GROK_SHIM" bash "$WC_HOOK" >/dev/null 2>&1
_g_last="$(awk -F '\t' 'END { print $1 "|" $6 }' "$BSTATE/metrics/wallclock.tsv" 2>/dev/null)"
_g_after="$(wc -l < "$BSTATE/metrics/wallclock.tsv" | tr -d ' ')"
{ [ "$_g_last" = "77|grok/77-x" ] && [ "$_g_after" = "$((_g_before + 1))" ]; } \
  && ok "15c: grok の hook 入力もシム経由で同じ記録になる" \
  || bad "15c: シム経由の記録が期待と違う: [${_g_last}] ${_g_before} → ${_g_after}"
bash "$GM_REC" --seconds 5 --status pass --mode fast --branch codex/274-x --repo-dir "$REPO_A" --metrics-dir "$BSTATE/metrics" >/dev/null 2>&1
bash "$GM_REC" --seconds 5 --status pass --mode fast --branch fix/404-page --repo-dir "$REPO_A" --metrics-dir "$BSTATE/metrics" >/dev/null 2>&1
_gm_rows="$(awk -F '\t' '{ print $1 "|" $8 }' "$BSTATE/metrics/gate.tsv" 2>/dev/null | tr '\n' ' ')"
[ "$_gm_rows" = "274|codex/274-x " ] && ok "15d: ゲートの記録も同じ規則で Issue 番号を読む" || bad "15d: gate.tsv が期待と違う: [${_gm_rows}]"
# 読み込みバイト: 配布元の docs-template の .md を数え、.md 以外は数えない
mkdir -p "$REPO_A/docs-template/05-operations" "$REPO_A/docs-template/scripts"
printf '123456' > "$REPO_A/docs-template/05-operations/x.md"
printf '1234567890123' > "$REPO_A/docs-template/scripts/a.ts"
git -C "$REPO_A" checkout -q -b 'codex/555-reads' >/dev/null 2>&1
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/docs-template/05-operations/x.md" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$BSTATE"
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/docs-template/scripts/a.ts" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$BSTATE"
_run_hook "$IB_HOOK" "$(_read_payload "$REPO_A/docs/sub/x.md" "$REPO_A")" FF_DEV_TOOLKIT_STATE_DIR="$BSTATE"
_ib2="$(awk -F '\t' '{ print $1 "|" $3 }' "$BSTATE/metrics/instruction-bytes.tsv" 2>/dev/null | tr '\n' ' ')"
[ "$_ib2" = "555|6 555|7 " ] \
  && ok "15e: docs-template の .md と従来の docs/*.md を数え、.md 以外は数えず、ホストのブランチの Issue へ帰属する" \
  || bad "15e: 読み込みバイトの記録が期待と違う: [${_ib2}]"
# reflog の補いも同じ規則でホストのブランチを読む（hook の start が無い Issue）
mkdir -p "$MTMP/state-empty/metrics"
_reflog_src="$(bash "$REPORT" --issue-metrics 555 --repo-dir "$REPO_A" --metrics-dir "$MTMP/state-empty/metrics" 2>/dev/null | sed -n 's/^wallclock_source=//p')"
[ "$_reflog_src" = "reflog" ] && ok "15f: start の無い Issue の開始をホストのブランチの reflog から補う" || bad "15f: wallclock_source が期待と違う: [${_reflog_src}]"
# 計上先を持つ子は未計測へ数えない。本当に未計測の Issue は従来どおり数える
_eblock() { printf -- '<!-- ff-effort:begin -->\n- effort_unit: h\n- effort_human_planned: 8.0h\n- effort_ai_planned: 1.0h\n- effort_ai_actual: 1.0h\n%s\n<!-- ff-effort:end -->\n' "$1"; }
_measured_line='- effort_measured_on: #'"3"
jq -n --arg a "$(_eblock "$_measured_line")" \
  --arg b "$(_eblock "$(printf -- '- effort_wallclock_actual: (unmeasured)\n- effort_instruction_bytes: (unmeasured)\n- effort_review_rounds: (unmeasured)\n- effort_gate_minutes: (unmeasured)')")" \
  --arg c "$(_eblock "$(printf -- '- effort_wallclock_actual: 2.0h\n- effort_instruction_bytes: 100\n- effort_review_rounds: 1\n- effort_gate_minutes: 3')")" \
  '[{number: 1, body: $a}, {number: 2, body: $b}, {number: 3, body: $c}]' > "$MTMP/measured-on.json"
_mkv="$(bash "$REPORT" --input "$MTMP/measured-on.json" --format kv 2>&1)"
_mv_bad=""
for _k in wallclock_unmeasured=1 instruction_bytes_unmeasured=1 review_rounds_unmeasured=1 gate_minutes_unmeasured=1 \
  wallclock_malformed=0 instruction_bytes_malformed=0 review_rounds_malformed=0 gate_minutes_malformed=0 wallclock_population_all=1; do
  case $'\n'"$_mkv"$'\n' in
    *$'\n'"$_k"$'\n'*) : ;;
    *) _mv_bad="${_mv_bad} ${_k}" ;;
  esac
done
[ -z "$_mv_bad" ] && ok "15g: effort_measured_on だけの Issue は未計測・書式不正・母集団のどれにも入らない" || bad "15g: 集計が期待と違う:${_mv_bad} / ${_mkv}"
rm -rf "$MTMP"

echo
echo "----------------------------------------"
echo "  pass: ${PASS} / fail: ${FAIL} / skip: ${SKIP}"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
