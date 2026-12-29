#!/usr/bin/env bash
# 起動時の負荷・並走観測（Issue `#2042`）: 論理コア数×10を超えるload、または同じホストの
# 独立run-all（別repo/worktreeを含む）をstderrへ警告する。親子系列は並走に数えない。
# 高負荷・並走・測定不能の回だけstartup-load summaryを足す。通常出力・jobs・合否・rcは維持。
# FF_RUN_ALL_LOAD_SAMPLEは検査専用の注入口。通常は未設定にする。
#
# ff-dev-toolkit prompt fixture regression test runner.
#
# 実行対象の suite を最初の red で止めず全部回し、結果を集約して報告する（Issue #146）。
# 「実行対象」は既定では高速モードの集合（対を持つ selftest を除いた残り。ADR-034）で、
# 登録されている全 suite を回すのは FF_RUN_ALL_FULL=1 のとき。最初の失敗で停止する
# fail-fast だと、1 件のゲート違反が無関係な後続 suite の検出力をまとめて 0 にする。
# 実際に PR #144 の changelog-version red が 2 日間、後続 4 suite（破壊的操作を扱う
# merge-cleanup を含む）の実行を止め、その隙間で別の回帰が隠れていた。fail-fast は
# 「red は即座に直される」前提でのみ成立し、放置された瞬間に fail-silent へ反転する。
#
# suite との契約:
#   - 成功なら exit 0、失敗なら非 0 を返す
#   - 環境の都合で**検証本体をまるごと実行できなかった**場合は exit 0 を返しつつ、
#     行頭が `○ skip` の行を出力する（read-only 環境の merge-cleanup など）。ランナーは
#     これを pass ではなく skip として数え、サマリーで名指しする。マーカー文言は
#     tests/run-all/verify.sh が実在を検査するので、変えると red になる。
#     一部の検査だけを飛ばす「部分 skip」でこのマーカーを出さないこと（1 行でも
#     あると suite 全体が skip 扱いになり、実際に走った検査が報告から消える）。
#     suite が書く部分 skip は字下げ 2 つの `  ○ skip:` だけ（検査は
#     tests/lib/skip-line-contract.sh）。ランナーの計数は、親が写した 1 文字以上の
#     字下げも `checks-skipped` として受ける。suite-level の skipped /
#     REQUIRED_SUITES 判定へは混ぜない
#     **suite 全体の skip 経路を新しく足した suite は既定で必須になる**（fail-closed）。
#     `REQUIRED_SUITES` へ 1 行足すか、verify.sh へ `# run-all-required: no — 理由`
#     （理由は必須。無いと赤）を書くまで登録照合が赤になる。導出規則は下の
#     check_suite_registration 直前のコメント「必須名簿の逆向き導出」を参照。
#     **新設 suite は「針が当たらない入力」で赤になる実測を verify.sh のヘッダへ宣言する**
#     （`# 空振り検出: <針が当たらない入力> を与えると (検査番号) が赤になる。`。本文は
#     同じ行に書き、最初の非コメント行より前に置く。それ以降・heredoc 内の同形は数えない）。
#     宣言が無いと登録照合が赤になる。既存 suite は MISS_PROBE_BASELINE の名簿で免除
#     するが、名簿は縮める方向にしか動かさない（規定の正本は docs/04-quality/TESTING.md
#     「針が当たらない入力の既定」節。Issue `#1665`）
#   - 終了コード: 失敗 or 未実行が 1 件でもあれば 1、それ以外は 0。ただし passed が
#     0 で skipped だけの場合も 1（検証が 1 件も成立していない状態を緑にしない）。
#     既定一覧の実行では、通過した suite の CPU 時間が時間予算（tests/time-budget/baseline.tsv）を
#     超えた・判定できない回も 1（末尾の ff_time_budget。規定は docs/04-quality/TESTING.md
#     「suite の時間予算」。Issue `#3005`）。FF_RUN_ALL_TIME_BUDGET=off で判定を外した回は
#     終了コードを変えないが、鮮度記録を partial にする（マージ前の照合の証拠にしない）
#     起動ガードで suite を 1 件も実行せずに終わる回は、dirty tree 検査は 1、root handoff
#     の混入・一時領域配下リポジトリルート・MCP 依存不足は 3 を返す（サマリー行は出ない。
#     未実行を合格と読まないこと）
#
# 引数に suite のパスを渡すと、既定の一覧ではなくその一覧だけを実行する。
# tests/run-all/verify.sh が疑似 suite を渡して本ランナー自身の挙動を検証するための
# 口で、自己テストは常に明示引数で呼ぶため既定の一覧に自身が居ても再帰しない。
# サマリーの suite 識別子は親ディレクトリ名なので、渡す suite は親ディレクトリ名が
# 互いに一意であること（同名だとどちらが失敗したのか報告から読めない）。
#
# ── 実行モード: 既定は高速モード（ADR-034）──────────────────────────────────
# **引数なしの既定一覧は高速モードで走る。** 高速モードは、suite 名（親ディレクトリ名）が
# `-selftest` で終わり **かつ対になる本体 suite（名前から `-selftest` を落としたディレクトリ
# の verify.sh）が実在する** suite だけを実行対象から除外する。この種の selftest はゲート
# 本体（tests/*/verify.sh）の検出力を変異注入で実測するもので、検査対象を変更しない限り
# 原理的に結果が変わらない。既定を反転した回の実測（所要時間の前後比較）は ADR-034 が指す
# Issue のコメントに残す — ここへ数値を書くと suite の増減で静かに腐る（旧ヘッダーが抱えて
# いた「53.9%」がまさにその形で、現在値との乖離を注記で釈明する状態になっていた）。
# 判定は命名規約と対の実在だけで導出し除外名簿を持たないため、新規 selftest も自動的に
# 対象になる。除外は SKIPPED とは別勘定で、REQUIRED_SUITES の必須 skip 判定には掛からない
# （意図的な除外と環境都合の skip を区別する）。
#
# **全件実行は明示指定する**: FF_RUN_ALL_FULL=1（値が 1 のときだけ有効。`0` と空値は
# 「無効」、それ以外の非空値は解釈できない指定として 1 行警告のうえ全件実行で続行する）。
# 公開同期の定期実行点（scripts/release-dev-toolkit.sh の gate 段）は毎回この全件実行で回す
# （ADR-086。週次 CI の健全性判定で高速モードへ切り替える形は取らない。docs/04-quality/TESTING.md）。
#
# FF_RUN_ALL_FAST は後方互換のために残す。`1` は高速モード（既定と同じなので実質 no-op、
# ただし明示引数への適用だけは下記のとおり変える）、`0` は「明示的に高速モードでない」=
# 全件実行として扱う — 既定反転より前に `export FF_RUN_ALL_FAST=0` で全件実行を意図して
# いた呼び出し側の検出力を、既定の変更で黙って落とさないため（`0` と空値を等価に扱って
# いた ADR-031 決定 3 からの意図的な変更）。`1` / `0` / 空値以外は 1 行警告のうえ全件実行
# （fail-safe 側）。FF_RUN_ALL_FULL=1 と FF_RUN_ALL_FAST=1 の同時指定は矛盾なので 1 行
# 警告し、除外しない側（既定一覧なら全件実行、明示引数なら名指しの全実行）を採る。
#
# 対になる本体 suite を持たない `-selftest` は除外しない（Issue #602 / ADR-031）。根拠は
# 「live な検査だから」ではない — release-required-selftest は隔離 fixture への変異注入だけを
# 行い、ライブリポジトリの状態を見ない（同 suite のヘッダーに明記）。対が無いということは
# **その検査対象を見る suite が他に無い**ということで、除外するとその対象を触った変更が
# 無検査で通る（#602 時点で 3 件: release-required-selftest
# 〔scripts/check-release-required.sh の唯一の検査〕・mcp-state-selftest〔dist_state
# wrapper の byte 一致など〕・adapter-env-isolation-selftest〔consumer 名簿の照合など〕）。
# 除外しなかった件数と suite 名はサマリーへ出す。
#
# 明示引数の実行は「名指ししたものを走らせる」を既定にする（ADR-034 で ADR-031 決定 4 を
# 変更）。既定一覧の高速化と違い、名指しした suite を黙って落とすのは意図と端的に食い違う
# ためで、既定反転後は `bash tests/run-all.sh tests/<名>-selftest/verify.sh` が何も実行しない
# 形になってしまう。ただし **FF_RUN_ALL_FAST=1 を明示したときだけ**は従来どおり明示引数にも
# 除外を適用する — tests/run-all/verify.sh が疑似 suite を明示引数で渡すことが「除外で実行
# 対象が 0 件 → exit 1」の fail-closed 経路を実測する唯一の口だから（既定一覧では本体 suite が
# 必ず残るうえ、selftest だけの木は登録漏れ検査が先に落ちる）。そのとき名指しした suite が
# 除外されたら stderr へ 1 行警告し、矛盾を可視化する。
#
# 残るトレードオフ（意図的な選択）: 対を持つ selftest は既定で除外されるので、その検査対象
# （tests/*/verify.sh・tests/lib/*.sh）を変更した回を既定のまま通すと、ゲートの検出力の退行は
# 全件実行まで検出されない。**既定反転により、このトレードオフは毎回取られることになる。**
# その全件実行は開発元リポジトリの公開同期の定期実行点（scripts/release-dev-toolkit.sh の gate 段。
# 配布物には含まれない）が毎回担う（ADR-086）。`tests/` 等の変更時に高速モードを拒否する
# 安全弁は置かない — 条件分岐を増やさず、挙動を単純に保つ（ADR-034 で再確認した）。
#
# 実行方式のトレードオフ: 各 suite の出力は skip マーカー判定のため command
# substitution で丸ごと受けてから出力する。そのため suite 実行中のリアルタイム進捗は
# 出ず（merge-cleanup は実 git 操作を伴うので体感差がある）、途中で kill された場合は
# 実行中 suite の出力が残らない。stdout/stderr も 1 本に合流する。skip を pass から
# 区別するために意図して受け入れているトレードオフ。
#
# ── 変更ベースの部分ゲート: FF_RUN_ALL_CHANGED（ADR-062）───────────────────────
# `FF_RUN_ALL_CHANGED=<base>`（`1` は origin/HEAD を base にする略記。`0` と空値は無効）を
# 与えると、既定一覧を「base との差分に関係する suite」だけへ絞る。関係の判定は、各 suite の
# ディレクトリにあるスクリプト（fixtures/ を除く）の字面からパス様の token を拾い、変更ファイルと
# パス成分の境界で交差させて導出する — 字面から導けば参照を消した側が選択からも消える。suite は
# 自分の依存を `# run-all-depends:` で宣言でき、宣言した suite は字面の照合をやめて宣言のパターンで
# だけ選ばれる（汎用の token で重い suite が選ばれるのを suite 側で止める口。ADR-096）。宣言だけが
# 古いまま残って選択から黙って漏れないよう、宣言と実際の参照の食い違いは changed-select suite が
# 毎回赤にする。導出・宣言・照合・共有 lib の利用側の逆引きの規則の正本は
# tests/changed-select/select.sh のヘッダ（ランナーは呼ぶだけで、名簿と別名・強制選択・束はここ）。
#
# 倒れる向きはすべて「多く回す」側に置く:
#   - 実行基盤の契約面（CHANGED_FULL_PLUGIN_PATHS / CHANGED_FULL_PLUGIN_NONSHELL_DIRS /
#     CHANGED_FULL_REPO_PATHS。名簿の正本は実装箇所）に触れた変更、base / merge-base / 差分一覧を
#     解決できない回は全件実行へ倒し、理由を出す
#   - ランナー自身と共有 lib（tests/lib のシェル）の変更は全件へ倒さない（ADR-096）。ランナーの変更では
#     ランナー自身の suite（run-all）を必ず選び、lib の変更ではその名前に触れるファイルへ推移的に広げてから
#     導出する（利用側をすべて選ぶ）
#   - 文書契約面（CHANGED_DOC_PLUGIN_PATHS / CHANGED_DOC_REPO_PATHS。配布テンプレートの文書と root の
#     2 入口）だけに触れた変更は全件へ倒さず、字面の交差に文書横断 suite の束（CHANGED_DOC_SUITES）を
#     必ず足す。束は手書きの名簿で、文書の集合そのものを入力に取る検査（節参照・入口のパリティ・
#     版の claim など）が変更パスを字面に持たないために置く。束の名前が登録一覧に 1 つでも無い回は、
#     少なく回さず全件へ倒す。実行基盤の契約面と同時に触れた変更も、配布テンプレートの配下で文書で
#     ないファイル（同梱の実行コード・設定）の変更も全件へ倒す
#   - suite 自身のディレクトリの変更はその suite を選ぶ。参照パスを 1 つも導出できない
#     suite は常に選ぶ
#   - 交差が 0 件なら「何も回さない緑」にせず、登録照合（メタ検査）だけを実行したことを
#     `suites: selected=0 registered=N` として明示する
# 「多く回す」の例外は 2 つ:
#   - 依存を宣言した suite は、直接入力の宣言に当たらない変更では選ばない（宣言と実際の参照の照合を
#     条件にする。ADR-096）
#   - このランナーからは環境に関係なく常に suite ごと skip する suite（CHANGED_NEVER_RUN_SUITES。公開同期の
#     直前にだけ明示起動する公開検査）は、選択の条件に当たっても選択に入れず、外したことを 1 行で名乗る。
#     選んでも検査は 1 件も走らず、skip の混入で下の COVERS_DIFF が永久に付かなくなるため（全件ゲートでも
#     回らないので、覆う範囲は減らない。ADR-095）
# 部分実行なので鮮度記録は `STATUS=partial` / `MODE=changed` で書く（全件緑へ昇格しない）。
# 実行基盤の契約面に非該当で選択 suite が 1 件以上あり、skip / 未実行 0 件で pass した回だけ、
# 解決済みの base SHA（40 桁小文字 16 進）を `COVERS_DIFF` として記録する（ADR-094。文書契約面
# だけの変更も同じ条件で記録する。ADR-095）。skip 混入・失敗・交差 0 件・全件フォールバックでは
# `COVERS_DIFF` を付けない（fail-closed）。
# 対を持つ selftest の除外（高速モード）は掛けない — 選ぶかどうかは参照の交差だけで決める。
# FULL / FAST との同時指定は既存の矛盾警告と同じ形で 1 行警告し、除外の少ない側を採る。
# 明示引数の実行では無視する（名指しを優先。1 行警告）。
#
# ── 赤の検査だけの回し直し: FF_RUN_ALL_RERUN_RED（ADR-106。Issue `#3394`）─────────
# 既定一覧の回が赤で終わったとき、1 回目と同じ前置に `FF_RUN_ALL_RERUN_RED=1` を足すと、赤の検査だけを
# 1 回回し直して合格にできる。赤の回の最後に、そのまま貼れるコマンドを出す。
#   - 使うのは、同じコミット・同じブランチ・変更の無い作業ツリー・同じ前置で書いた直前の記録（gate-record の
#     `SUITE_RESULTS`）だけ。使えない回は suite を回さず、記録も変えずに 1 で終わる
#   - 回すのは、合格でなかった検査（赤と skip）と、リポジトリの外の状態で結果が変わる検査
#     （EXTERNAL_STATE_SUITES）。赤だった検査は合格だけを受ける。逐次で回し、上限で止めた検査の
#     回し直しと、予算を超えた検査の測り直しはしない
#   - 回し直しは 1 回だけ。上限で止めて回し直した検査と、予算を測り直した検査は、もう 1 回を使っている。
#     途中で止めた回も使ったものと数え、通しの回は回し始めに、前の回の結果を使えなくする
#   - 全部そろえば `STATUS=partial` のまま `RERUN_SUITES` を付けて記録し、マージ前の照合が合格と読む
#     （変更ベースの回は、これまでどおり `COVERS_DIFF` で読む）
#
# ── 並列実行（Issue #595）────────────────────────────────────────────────────
# suite は既定で並列に走る。**実行対象は変わらない** — 変わるのは起動の順序と同時
# 実行数だけで、「全 suite を必ず実行して結果を集約する」設計（Issue #146）はそのまま。
# 出力は完了順ではなく**登録順**に suite 単位でまとめて出す（逐次実行と同じ並び。
# 完了順にすると同じ suite 一覧でも実行のたびに並びが変わり、前回との差分が読めない）。
#
#   既定の同時実行数: 論理 CPU 数（上限 5）
#   上書き: FF_RUN_ALL_JOBS=<1〜256 の整数>。`1` で逐次実行へ戻る。解釈できない値と
#           上限超過は 1 行警告のうえ既定値で続行する（fail-safe 側）
#   入れ子（外側の run-all.sh から suite として呼ばれた回）は、FF_RUN_ALL_JOBS を
#   明示しない限り逐次で走る — 外側と内側で同時実行数が掛け算になるのを避ける
#
# 上限を 5 に置くのは、並列負荷と実時間の上限を見る suite の競合を抑えるため（multi-agent-timeout の
# 「早く終われば早く返る（< 8 秒）」など）。同時実行数を上げすぎると、その幅を負荷
# 経由で食って «間違った理由で赤い» を作る。数値の実測は Issue `#1907` の PR に残す
# — ここへ書くと suite の増減で静かに腐る（ADR-034 のヘッダーが辿った形）。
#
# ── 起動順: 前回の経過秒の長い順（Issue `#2535`）──────────────────────────
# 並列実行では、前回の実行で記録した suite 別の経過秒が長い順に起動する。長い suite が
# 登録順の後方にあると、最後に 1 本だけ残って全体の壁時計を引き延ばすため。**変えるのは
# 起動順だけ**で、実行対象・同時実行数・出力順（登録順）・elapsed-sec の並びは変えない。
#
#   例外: 鮮度検査（FRESHNESS_SUITES。origin の既定ブランチが先に進むと赤になる suite）は、所要に
#         関係なく最初に起動する（Issue `#3342`）。所要の順だと開始が走行の後半になり、走行中に別の
#         PR がマージされただけで、ほかが全部通ったゲートが赤になるため。記録が無い・崩れている
#         回も同じ。この 2 本が終わった後の前進は、この回では見つけない
#   例外: その次に、速い検査の名簿（EARLY_LAUNCH_SUITES）を名簿に書いた順で起動する（Issue `#3389`）。
#         この回で選ばれていない検査は足さない
#
#   記録: 既定一覧の実行は <git common dir>/ff-dev-toolkit/run-all-elapsed.tsv を読み書きする
#         （`<suite 名>\t<秒>` の行）。common dir なので同じリポジトリの worktree 間で共有する —
#         suite の所要は checkout ではなくリポジトリで決まり、新しい worktree の初回から効く。
#         実行後に今回 pass した suite の経過秒で上書きする（赤・skip の短い秒数は載せない）。
#         上限で止めて回し直した suite は、前回の記録より長いときだけ上書きする（1 本だけで走らせた
#         短い秒で次の回の上限を下げない）。
#         前回の記録が形式どおりに読めた回は、今回更新しなかった suite の行を残す
#   上書き: FF_RUN_ALL_ELAPSED_RECORD=<パス>。明示引数の実行はこれを与えたときだけ並べ替えと
#         記録を行う（与えなければ従来どおり登録順で、何も書かない）。上書きは単発の実行に付け、
#         export したままにしない — env を隔離して runner を起動し直す suite（入れ子の判定が外れる。
#         下の走行中マーカーの節）の実行もその記録を読み書きし、負荷込みの秒数で汚す
#   記録に無い suite（新設など）は記録のある suite より先に起動する（長いかもしれないものを
#   後ろへ回さない側へ倒す）。同じ秒数どうし・記録なしどうしは登録順を保つ
#   記録が無い・読めない・1 行でも形式が崩れている回は登録順で起動し、理由を 1 行出す
#   逐次実行は上限の計算にだけ記録を読み、並べ替えも更新もしない。入れ子は記録を使わない。
#   逐次・並列とも Perl で suite ごとに経過時間を制限する。上限で止めた suite は、ほかの suite が
#   すべて終わった後に 1 本ずつ 1 回だけ回し直し、その結果で数える（Issue `#3386`）。上限は前回の
#   経過秒から決まるので、空いた回の記録が残っていると、混んだ回では止まっていない suite も超えるため。
#   2 回目も同じ上限を超えたら、名指しで failed に数える。上限以外の赤は回し直さない
#   記録を書けない回（read-only の環境など）は黙って何もしない。終了コードは変えない
#
# ── 赤が決まった時点の知らせ（early-fail:）（Issue `#3389`）─────────────────
# 並列実行の本文は登録順にまとめて出るので、先に終わった suite の赤がログに出るのは、登録順で前に
# ある suite がすべて終わった後になる。そこで、suite が赤で終わったことを親が見つけた時点で 1 行出す:
#
#   early-fail: suite=<suite 名> rc=<終了コード> sec=<経過秒。測れない回は unknown> log=<出力のファイル>
#
# rc は時間の上限を見る親が返す値で、suite 自身の終了コードが 1 以外の失敗も 1 になる。
# 知らせるだけで、残りの suite・本文の並び・集計・終了コードは変えない。止めるかどうかは読む側が決める。
# log= のファイルは、その suite の本文が登録順で出るまで読める。緑と、上限で止めた回（124）では出さない。
# 上限で止めた suite は回し直しの結果で決まり、2 回目の超過は timeout-rerun: の行で読む。回し直しが
# 上限以外の赤で終わった回は、ほかの赤と同じように出す。逐次実行は本文がその場で出るので出さない。
# 未実行（not-run）などで赤になる回も出ない。
#
# ── 経過秒（elapsed-sec / slowest）──────────────────────────────────────────
# 実行した suite のプロセス経過を整数秒でサマリーへ出す。数値は文書へ書かない
# （suite の増減で腐る）。並列実行の秒は負荷を含むプロセス時間であり、孤立時間では
# ない。未実行（missing / not executable / process gone）は載せない。上限で止めて回し直した
# suite は、回し直しの秒だけを載せる（CPU 時間も同じ）。時計が取れない
# 環境では両行を出さず、終了コードは変えない。出力は ff_emit_summary_head の外
# （指紋ブロックの後）に置く — サマリー行の「出た ⟹ 指紋照合を通った」契約を
# 計測行の増減で壊さないため。
#
# 並列実行は spool ディレクトリ（mktemp -d）を要求するため、下の read-only 制約から
# 外れる。**制約は逐次実行の経路で維持する** — 一時領域を確保できない環境では 1 行
# 警告して逐次へ退避し、skip も失敗もしない（実行対象と結果は同じで所要時間だけ伸びる）。
# 各 suite の出力はファイルへ落とし、終了コードは本文を書き終えた**後に** rename で
# 置く。「rc ファイルの実在 = その suite の出力が完成している」を親が追加の同期なしに
# 読めるようにするため。rc を残さず子が消えた場合は pass にも fail にも倒さず未実行
# として数える。spool の後片付けに EXIT トラップは置かない（理由は該当箇所のコメント。
# 終了コードの正しさを一時ディレクトリの残骸より優先する）。
#
# ── 起動ガード: dirty tree では既定一覧を走らせない ──────────────────────────
# 引数なしの既定一覧は、作業ツリーに未コミットの変更（未追跡ファイルを含む）があると
# suite を 1 つも実行せずに非 0 で終わる。汚れた木の実行結果は特定のコミットに対する
# 実測ではなく、鮮度記録が `DIRTY=yes` になってマージ直前の照合が「判定不能」に落ちる
# ため、数分〜十数分をかけた実行がまるごと証拠にならないからである。
#
#   オプトアウト: FF_RUN_ALL_ALLOW_DIRTY=1（値が 1 のときだけ有効。`0` と空値は quiet で
#                 無効、それ以外の非空値は 1 行警告のうえガード有効のまま続行する）。
#                 記録は従来どおり `DIRTY=yes` で書かれる = 証拠にはならない。汚れの
#                 確認自体ができずに停止する回（下記）も同じ変数で解除する
#
# 汚れているかを確認できない場合（git が無い / リポジトリの外）も clean と断定せずに
# 停止する（fail-closed）。判定は記録側 scripts/record-gate-head.sh と同じ述語
# （`git status --porcelain` の stdout が非空）で、ずれると「ガードは通ったのに
# DIRTY=yes」が起きる。明示引数の実行と検査専用モード（宣言ダンプ・登録照合のみ）は
# 対象外。詳細は docs/04-quality/TESTING.md。
#   未追跡ファイルの除外: FF_GATE_RECORD_IGNORE_UNTRACKED（':' 区切りの glob）に一致する
#                 未追跡ファイルだけが残る木は止めない。判定は記録器の `--print-dirty` に任せ、
#                 起動ガード・待機明けの再確認・終了時の再評価・記録が同じ規則で外す（追跡ファイルの
#                 変更は外さない。除外したパスは記録と finish.sh precheck の報告に残る。指定がある回は
#                 明示引数・FF_RUN_ALL_ALLOW_DIRTY=1 の実行でも、clean な木でも起動時に問い合わせ、
#                 不正なパターンを suite を 1 つも回さずに止める。Issue `#3211`）
#
# **この述語を当てるのは起動時の 1 回だけではない**。起動ガードが clean と断定できた回は、
# サマリー出力の直後・鮮度記録を書く前に同じ述語をもう一度当てて、走行中に汚れていれば
# fail-loud する（終了コードは変えない。実装は下方の「走行中に汚れなかったかを終了時に
# 再評価する」節、規約側は docs/04-quality/TESTING.md）。
#
# ── 起動ガード: 同梱 MCP の依存が無い回は「環境の未整備」として先に止める ──────────
# 引数なしの既定一覧は、plugins/ff-dev-toolkit/mcp の依存が揃っていないと suite を 1 つも
# 実行せずに非 0（3）で終わる。この状態の既定一覧は**必ず赤になる** — ace-refine と
# live-ace-gates が esbuild 不在で fail し、依存を要する残りの suite が必須 skip に落ちる
# ためである（どの suite がどちらへ倒れるかの一覧は docs/04-quality/TESTING.md「npm ci の
# 前提」節が正本。ここへ書き写すと suite の増減で静かに腐る）。その赤は変更の是非を何も語らないのに、変更起因の赤と
# 同じ形（suite の ✗）で十数分かけて出てくるので、読み手が毎回「これは環境か自分か」を
# 判定していた（2026-09-12 の一括対応で 6 体以上のエージェントが同一事象を
# 報告している）。**赤の分類を出力の形で分ける**のがこのガードの目的であり、検査を増やす
# ものではない。停止する回はもともと必ず赤だったので、緑にできた実行は失われない — 変更起因の
# 赤である登録漏れ検査だけはガードより前に残してあり、未整備環境でも従来どおり出る。
#
#   述語: mcp/package.json が在るのに mcp/node_modules が無い
#         — 同梱 MCP を持たない checkout（配布物・fixture 複製）では入れる先が無いので
#           案内が成立しない。そこまで止めると回せる実行を奪うだけになる
#   オプトアウト: FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=1（値が 1 のときだけ有効。`0` と空値は
#                 quiet で無効、それ以外の非空値は 1 行警告のうえガード有効のまま続行する。
#                 dirty ガードと同じ解釈規則）。従来どおり赤 / skip のまま進む
#
# 明示引数の実行は対象外 — 依存が要る suite を避けて名指しで回すのは正当な用途である。
# skip 経路の新設ではないので fail-closed 規約（skip 経路を持つ suite は既定で必須）とも
# 衝突しない: suite の必須性は何も変えず、起動前に**実行しない**ことだけを決めている。
# 依存の導入自体は自動化しない（ゲートの実行時間とネットワーク副作用を増やすため。
# 案内に留める判断は導入 PR の本文に記録）。詳細は docs/04-quality/TESTING.md。
#
# Keep this read-only friendly: do not create temporary files and avoid here-doc / here-string.

set -euo pipefail

# Electron / Chromium 由来ホスト（Google Antigravity 等）が子シェルへ継承する
# MallocSpaceEfficient=1 は macOS /usr/bin/awk の sys CPU 時間を数倍へ肥大化させ、
# 変更と無関係な時間予算超過とゲート遅延を招くため、ランナー起動時に解除する
# （Issue `#3107` / OBS-658）。
unset MallocSpaceEfficient

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# ロケールが POSIX（LANG / LC_ALL / LC_CTYPE 未設定。Claude Code cloud の既定）だと、
# マルチバイト正規表現を持つ suite（docs-gates / docs-gates-runtime ほか）が docs の内容と
# 無関係に赤になる。子 suite へ継承させるため、ここで 1 回だけ UTF-8 ロケールへ固定する
# （既に UTF-8 なら何もしない。無ければ 1 行警告して続行）。lib が無い fixture コピー
# （tests/run-all/verify.sh は本ファイルだけを複製する）では素通しする。
if [ -f "$SCRIPT_DIR/lib/utf8-locale.sh" ]; then
  # shellcheck source=lib/utf8-locale.sh
  . "$SCRIPT_DIR/lib/utf8-locale.sh"
  ff_ensure_utf8_locale
fi

if [ -r "$SCRIPT_DIR/lib/gate-in-flight.sh" ]; then
  # shellcheck source=lib/gate-in-flight.sh
  . "$SCRIPT_DIR/lib/gate-in-flight.sh"
fi

# Windows の Git Bash（MSYS / Cygwin）では全件ゲートが完走しないことがあるので、WSL で流す手順を
# 冒頭に案内する（Issue `#2030`）。実行は止めない。Linux / macOS では何も出さない（判定は bash
# 組み込みの OSTYPE だけ）。lib が無い fixture コピーでは素通しする（上のロケールと同じ扱い）。
# 入れ子の run-all（公開レイアウトの検査など）では外側が出し済みなので繰り返さない。
if [ "${FF_RUN_ALL_NESTED:-0}" = "0" ] && [ -f "$SCRIPT_DIR/../scripts/lib/wsl-notice.sh" ]; then
  # shellcheck source=../scripts/lib/wsl-notice.sh
  . "$SCRIPT_DIR/../scripts/lib/wsl-notice.sh"
  if ff_host_is_msys "${OSTYPE:-}"; then
    ff_run_all_msys_notice "${OSTYPE:-}" "$(git -C "$SCRIPT_DIR/.." rev-parse --show-prefix 2>/dev/null || true)"
  fi
fi

if [[ $# -gt 0 ]]; then _ff_orig_args=("$@"); else _ff_orig_args=(); fi
if [[ -n "${FF_RUN_ALL_CHANGED+x}" ]]; then
  _ff_orig_changed_set=1
  _ff_orig_changed="$FF_RUN_ALL_CHANGED"
else
  _ff_orig_changed_set=0
  _ff_orig_changed=""
fi
# 赤の回し直しの指定（ADR-106 規則 A）。suite が内側で起動するランナーへ漏らさないので、控えてすぐ外す。
RERUN_RED=0
[[ "${FF_RUN_ALL_RERUN_RED:-}" != "1" ]] || RERUN_RED=1
unset FF_RUN_ALL_RERUN_RED

# 入れ子で既定 suite 一覧を走らせると、自己テスト → 本ランナー → 自己テスト … と
# 無限再帰する（merge-cleanup の一時 git リポジトリ生成まで巻き込んで暴走する）。
# 明示引数付きの入れ子だけを許し、引数なしの入れ子は fail-closed で止める。
# 入れ子だったかを export で潰す前に控える。既定の同時実行数の決定（Issue #595）が
# 「外側の run-all.sh から呼ばれた回か」を見るために要る。
if [[ "${FF_RUN_ALL_NESTED:-0}" != "0" ]]; then
  FF_ENTERED_NESTED=1
else
  FF_ENTERED_NESTED=0
fi

if [[ "${FF_RUN_ALL_NESTED:-0}" != "0" && $# -eq 0 ]]; then
  echo "✗ run-all.sh を入れ子で引数なし実行しようとしました（既定 suite 一覧は無限再帰します）" >&2
  echo "  入れ子からは検証したい suite のパスを明示引数で渡してください" >&2
  exit 1
fi
export FF_RUN_ALL_NESTED=1

GATE_WAIT_MARKER_FILE=""
GATE_ACTIVE_MARKER_FILE=""
ff_wait_cleanup_state() {
  if [[ -n "${GATE_WAIT_MARKER_FILE:-}" ]]; then
    if declare -F ff_gate_wait_marker_remove >/dev/null 2>&1; then
      ff_gate_wait_marker_remove "$GATE_WAIT_MARKER_FILE"
    else
      rm -f -- "$GATE_WAIT_MARKER_FILE" 2>/dev/null || true
    fi
    GATE_WAIT_MARKER_FILE=""
  fi
  if [[ -n "${GATE_ACTIVE_MARKER_FILE:-}" ]]; then
    if declare -F ff_gate_active_marker_remove >/dev/null 2>&1; then
      ff_gate_active_marker_remove "$GATE_ACTIVE_MARKER_FILE"
    else
      rm -f -- "$GATE_ACTIVE_MARKER_FILE" "${GATE_ACTIVE_MARKER_FILE}.meta" 2>/dev/null || true
    fi
    GATE_ACTIVE_MARKER_FILE=""
  fi
  if declare -F ff_gate_wait_lock_release >/dev/null 2>&1; then
    ff_gate_wait_lock_release 2>/dev/null || true
  fi
  if [[ -z "${GATE_MARKER_FILE:-}" ]]; then
    trap - INT TERM
  fi
}

if [[ "${FF_RUN_ALL_DUMP_DECLARATIONS:-0}" != "1" && "${FF_RUN_ALL_CHECK_REGISTRATION:-0}" != "1" ]] \
  && declare -F ff_gate_active_marker_adopt_self >/dev/null 2>&1; then
  GATE_ACTIVE_MARKER_FILE="$(ff_gate_active_marker_adopt_self 2>/dev/null || true)"
  if [[ -n "$GATE_ACTIVE_MARKER_FILE" ]]; then
    trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup INT "${GATE_MARKER_FILE:-}"; else ff_wait_cleanup_state; trap - INT; kill -s INT "$$" 2>/dev/null || exit 1; fi' INT
    trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup TERM "${GATE_MARKER_FILE:-}"; else ff_wait_cleanup_state; trap - TERM; kill -s TERM "$$" 2>/dev/null || exit 1; fi' TERM
  fi
fi

if [[ -z "${GATE_ACTIVE_MARKER_FILE:-}" && "${FF_RUN_ALL_DUMP_DECLARATIONS:-0}" != "1" && "${FF_RUN_ALL_CHECK_REGISTRATION:-0}" != "1" && "$FF_ENTERED_NESTED" == "0" && "${FF_RUN_ALL_WAIT:-}" == "1" ]] \
  && declare -F ff_gate_wait_marker_write >/dev/null 2>&1; then
  GATE_WAIT_MARKER_FILE="$(ff_gate_wait_marker_write 2>/dev/null || true)"
  if [[ -n "$GATE_WAIT_MARKER_FILE" ]]; then
    trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup INT "${GATE_MARKER_FILE:-}"; else ff_wait_cleanup_state; trap - INT; kill -s INT "$$" 2>/dev/null || exit 1; fi' INT
    trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup TERM "${GATE_MARKER_FILE:-}"; else ff_wait_cleanup_state; trap - TERM; kill -s TERM "$$" 2>/dev/null || exit 1; fi' TERM
  fi
fi

# ゲート開始時の HEAD を控える。全件実行は長く、その間に commit があると終了時の HEAD は
# 「一度も読んでいないツリー」になる。記録側へ渡して、動いていたら記録させない（Issue #880）。
FF_GATE_START_HEAD="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
# ゲート開始時刻（epoch 秒）。終了時に所要秒を scripts/record-gate-minutes.sh へ渡し、Issue 番号
# キーの「ゲート分」として ff-effort の速度指標の供給源にする（取れなければ記録しない）。
FF_GATE_START_EPOCH="$(date +%s 2>/dev/null || true)"
# 帰属先（ブランチ）も開始時に固定する。長いゲートの途中で checkout すると、終了時のブランチで
# 引いた Issue 番号へ全時間が付く（統合ブランチへ移れば記録ごと消える）。
FF_GATE_START_BRANCH="$(git -C "$SCRIPT_DIR" symbolic-ref --short -q HEAD 2>/dev/null || true)"

# 走行中にランナー自身が書き換えられた実行を「緑」として観測させない（Issue #885）。
# bash はスクリプトを一括で読まず**実行しながら読み進める**ため、走行中にファイルが
# 書き換わるとオフセットがずれ、無関係な位置から読み直す。実測（Issue #880 / PR #883）
# では `run-all.sh: line 878: king: command not found` を出し、サマリー行を一切出さない
# まま **exit 0** で終わった — 破棄された実行が「静かに終わった緑」に化ける。
#
# 指紋は外部依存の少ない順に cksum → wc -c で取る。git は worktree の外や未インストール
# 環境で使えず、mtime は stat の方言差（BSD/GNU）を抱える。どちらも標準入力で完結し
# 一時ファイルを作らないので、本ファイル冒頭の read-only 制約を守れる。
#
# **この検査は「最終行まで到達できた場合の保険」**である。走行中の書き換えはプロセス
# 自体を壊すため、多くの場合ここへ到達しない。到達しなかった実行の検出は
# **サマリー行（`suites: total=…`）の不在**で行う（呼び出し側の契約。docs/04-quality/TESTING.md）。
SELF_PATH="$SCRIPT_DIR/$(basename "$0")"
ff_self_fingerprint() { # -> stdout（取得できなければ空 + 非 0）
  if command -v cksum >/dev/null 2>&1; then
    cksum < "$SELF_PATH" 2>/dev/null && return 0
  fi
  wc -c < "$SELF_PATH" 2>/dev/null
}
# 指紋が取れない環境では検査を無効化する（この検査は保険であり、取得不能を赤にすると
# 本来の検証結果が環境事情で潰れる）。ただし無効化したことは黙らせない。
FF_SELF_FINGERPRINT_START="$(ff_self_fingerprint || true)"
if [[ -z "$FF_SELF_FINGERPRINT_START" ]]; then
  echo "⚠️  ランナー自身の指紋を取得できません（${SELF_PATH}）— 走行中の自己書き換え検査は無効です" >&2
fi

# >>> ff-summary-head-block（tests/run-all/verify.sh がこのマーカーで切り出し、
# 指紋照合とサマリー行の出力が同一関数に同居していることを静的に検査する）
# 指紋照合と**サマリー冒頭 3 行の出力**を同じ関数に置く。bash の関数定義は読み込み時に
# 本体ごとパースされるので、suite ループより前に定義したこの関数の中身は走行中の
# 書き換えでは変わらない。結果として **「サマリー行が出た ⟹ 指紋照合を通った」** が
# **構造的に**成り立つ。
#
# 照合を「サマリー出力の直前の行」に置くだけでは、位置による保証にしかならない。
# 読み取りオフセットのずれ先が照合ブロックより後だった場合、照合を経ずにサマリーが
# 出て exit 0 になりうる（レビュー指摘）。呼び出し行ごと飛ばされた場合はサマリー行が
# 出ないので、そちらは読み手側の契約（サマリー行の不在 = 未完了）で受け止める。
#
# `exit` は関数内でもシェル全体を終わらせる。RUN も内側で組み立てて、外へ出す情報を
# この関数だけに閉じる。
ff_emit_summary_head() {
  local _now
  if [[ -n "$FF_SELF_FINGERPRINT_START" ]]; then
    _now="$(ff_self_fingerprint || true)"
    if [[ "$_now" != "$FF_SELF_FINGERPRINT_START" ]]; then
      echo "✗ 実行中にランナー自身が書き換えられました: ${SELF_PATH}" >&2
      echo "  起動時の指紋: ${FF_SELF_FINGERPRINT_START} / 現在: ${_now:-取得不能}" >&2
      echo "  bash は実行しながらスクリプトを読み進めるため、この実行がどのスナップショットに対するものか不明です。" >&2
      echo "  この実行の結果は証拠に使えません。編集を確定させてから最初から回し直してください。" >&2
      exit 1
    fi
  fi
  RUN=$(( ${#PASSED[@]} + ${#FAILED[@]} + ${#SKIPPED[@]} ))
  ff_stdout_retry_cmd echo "== summary =="
  ff_stdout_retry_cmd echo "suites: total=${#SCRIPTS[@]} run=$RUN passed=${#PASSED[@]} failed=${#FAILED[@]} skipped=${#SKIPPED[@]} not-run=${#NOT_RUN[@]}"
  ff_stdout_retry_cmd echo "checks-skipped: total=${CHECKS_SKIPPED_TOTAL} suites=${#CHECKS_SKIPPED[@]}"
}
# <<< ff-summary-head-block

# >>> ff-stdout-write-block
# 大量出力を PTY へ直接書く際に並列子の SIGCHLD 等で EINTR（Interrupted system call）が
# 起きると、stock bash の builtin printf / echo が rc=1 を返して set -e でランナーごと即死し、
# 全 suite 通過後にサマリーと鮮度記録（gate-record）が失われる。各出力行ごとに最大 3 回試行
# （初回 1 回＋再試行 2 回。再試行時は部分書き込み残余と連結して `^suites:` 等の行頭判定を
# 壊さないよう改行を先行させて新しい行頭から書き直す）し、それでも書けない場合も 1 回だけ
# stderr へ警告を出して集計・鮮度記録・終了コード判定を継続する（終了コードは suite の成否
# と gate-record の STATUS だけで決める — fail-closed 維持）。
# また Bash 3.2（macOS BSD libc）では親シェルの builtin printf / echo が書き込み失敗すると
# stdout の stdio バッファに未送出バイトが残留し、後続の $(...) コマンド置換の fork 先へ
# 混入して suite 判定を壊すため、出力はサブシェル内へ隔離して親の stdio バッファを汚染させない。
STDOUT_WRITE_ERRORS=0
STDOUT_WRITE_WARNED=0
ff_stdout_note_error() { # <rc>
  local rc="${1:-1}"
  STDOUT_WRITE_ERRORS=$((STDOUT_WRITE_ERRORS + 1))
  if [[ "$STDOUT_WRITE_WARNED" -eq 0 ]]; then
    STDOUT_WRITE_WARNED=1
    ( printf '%s\n' "⚠️  標準出力への書き込みに失敗しました（rc=${rc}）。テストの集計と鮮度記録は継続します" >&2 ) || true
  fi
  return 0
}
ff_stdout_retry_cmd() { # <cmd> [args...]
  local attempt=0 rc=0
  while [[ "$attempt" -lt 3 ]]; do
    rc=0
    if [[ "$attempt" -gt 0 ]]; then
      ( printf '\n' && "$@" ) || rc=$?
    else
      ( "$@" ) || rc=$?
    fi
    if [[ "$rc" -eq 0 ]]; then
      return 0
    fi
    attempt=$((attempt + 1))
  done
  ff_stdout_note_error "$rc"
  return 0
}
ff_stdout_write() { # [text]
  if [[ $# -eq 0 ]]; then
    ff_stdout_retry_cmd printf '\n'
  else
    ff_stdout_retry_cmd printf '%s\n' "$1"
  fi
}
# <<< ff-stdout-write-block

# >>> ff-startup-load-block
ff_startup_sysctl() {
  if command -v sysctl >/dev/null 2>&1; then
    LC_ALL=C sysctl "$@"
  elif [[ -x /usr/sbin/sysctl ]]; then
    LC_ALL=C /usr/sbin/sysctl "$@"
  else
    return 127
  fi
}
ff_startup_measure_load() {
  local sample=""
  if [[ -n "${FF_RUN_ALL_LOAD_SAMPLE:-}" ]]; then
    sample="$FF_RUN_ALL_LOAD_SAMPLE"
  elif [[ -r /proc/loadavg ]]; then
    sample="$(awk '{print $1; exit}' /proc/loadavg 2>/dev/null)" || sample=""
  else
    # macOS: "{ 3.74 4.48 14.04 }"
    sample="$(ff_startup_sysctl -n vm.loadavg 2>/dev/null | awk '{gsub(/[{}]/, ""); print $1; exit}')" || sample=""
  fi
  [[ "$sample" =~ ^[0-9]+([.][0-9]+)?$ ]] || return 1
  printf '%s\n' "$sample"
}
ff_startup_measure_cores() {
  local cores=""
  if command -v getconf >/dev/null 2>&1; then
    cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null)" || cores=""
  fi
  if [[ ! "$cores" =~ ^[1-9][0-9]*$ ]] && command -v nproc >/dev/null 2>&1; then
    cores="$(nproc 2>/dev/null)" || cores=""
  fi
  if [[ ! "$cores" =~ ^[1-9][0-9]*$ ]]; then
    cores="$(ff_startup_sysctl -n hw.ncpu 2>/dev/null)" || cores=""
  fi
  [[ "$cores" =~ ^[1-9][0-9]*$ ]] || return 1
  printf '%s\n' "$cores"
}
# Startup observation is diagnostic only; selection, scheduling and exit stay unchanged.
FF_STARTUP_LOAD_PER_CORE=10

# Independent runners are found across repositories/worktrees. The existing Git-dir
# marker serves nested effort accounting and is deliberately not a host registry.
# >>> ff-startup-other-gates
# tests/run-all/verify.sh と cases/unit-isolation.sh がこの関数だけを抽出して呼ぶ（観測の隔離の
# 確認と、合成したプロセス一覧での境界の検査）。
ff_startup_other_gates() {
  local snapshot candidates pid script recorded observed cwd_info process_cwd
  snapshot="$(LC_ALL=C ps -ww -eo pid=,ppid=,args= 2>/dev/null)" || return 1
  candidates="$(printf '%s\n' "$snapshot" | awk -v self="$$" '
    function base(s) { sub(/^.*\//, "", s); return s }
    function runner(s, a,n,i,p,b) {
      n=split(s,a,/[[:space:]]+/); b=base(a[1])
      if (b=="run-all.sh") return a[1]
      if (b!="bash" && b!="sh") return ""
      for(i=2;i<=n;i++) {
        if(a[i]=="-c" || a[i] ~ /^-[^-]*c/) return ""
        if(a[i]=="-o" || a[i]=="+o" || a[i]=="-O" || a[i]=="+O" || a[i]=="--rcfile" || a[i]=="--init-file") { i++; continue }
        if(a[i]=="--") { i++; break }
        if(a[i] ~ /^[-+]/) continue
        break
      }
      p=a[i]
      if(base(p)=="run-all.sh") return p
      if(p ~ /[.]sh$/) return ""
      # ps flattens argv: a script path containing spaces spans several words.
      # The caller only accepts this ambiguous form if that full path exists.
      for(i++;i<=n;i++) {
        p=p " " a[i]
        if(a[i] ~ /(^|\/)run-all[.]sh$/) return p
        if(a[i] ~ /[.]sh$/) return ""
      }
      return ""
    }
    function ancestor(a,b, i) {
      for(i=0;i<=count && b in parent;i++) {
        if(a==b) return 1
        if(b==0 || parent[b]==b) break
        b=parent[b]
      }
      return 0
    }
    # The runner self-test (tests/run-all/verify.sh) starts run-all.sh on throwaway
    # fixtures. Those children are not gates: a candidate with such a suite process
    # among its ancestors is dropped. A gate that runs the self-test as one of its
    # suites is still reported through its own row (it has no such ancestor).
    # Only the shell-script form with a recognisable path counts; anything else keeps
    # the old reading and is reported.
    function unitsuite(s, a,n,i,b) {
      n=split(s,a,/[[:space:]]+/); b=base(a[1])
      if(a[1] ~ /(^|\/)run-all\/verify[.]sh$/) return 1
      if(b!="bash" && b!="sh") return 0
      for(i=2;i<=n;i++) {
        if(a[i]=="-c" || a[i] ~ /^-[^-]*c/) return 0
        if(a[i]=="-o" || a[i]=="+o" || a[i]=="-O" || a[i]=="+O" || a[i]=="--rcfile" || a[i]=="--init-file") { i++; continue }
        if(a[i]=="--") { i++; break }
        if(a[i] ~ /^[-+]/) continue
        break
      }
      return (a[i] ~ /(^|\/)run-all\/verify[.]sh$/) ? 1 : 0
    }
    function underunit(p, i) {
      for(i=0;i<=count && p in parent;i++) {
        if(p==0 || parent[p]==p) break
        p=parent[p]
        if(p in units) return 1
      }
      return 0
    }
    function samegate(a,b, g) {
      for(g in gates) if(ancestor(g,a) && ancestor(g,b)) return 1
      return 0
    }
    NF {
      if($1 !~ /^[0-9]+$/ || $2 !~ /^[0-9]+$/ || NF<3) { bad=1; next }
      pid=$1; parent[pid]=$2; count++
      command=$0; sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+[[:space:]]+/, "", command)
      commands[pid]=command
    }
    END {
      if(bad || !(self in parent)) exit 1
      for(pid in commands) if(unitsuite(commands[pid])) units[pid]=1
      for(pid in commands) {
        paths[pid]=runner(commands[pid])
        if(paths[pid]!="" && !underunit(pid)) gates[pid]=1
      }
      for(pid in gates) {
        path=paths[pid]
        if(!ancestor(pid,self) && !ancestor(self,pid) && !samegate(pid,self)) {
          anc=""
          for(g in gates) if(g != pid && ancestor(g, pid)) anc = (anc == "" ? g : anc "," g)
          printf "%s\t%s\t%s\t%s\n",pid,anc,path,commands[pid]
        }
      }
    }
  ')" || return 1
  [[ -n "$candidates" ]] || return 0
  printf '%s\n' "$candidates" | {
    local unavailable=0 valid_rows="" valid_pids=" " anc="" _cand_line="" _r="" _tab=""
    _tab="$(printf '\t')"
    while IFS= read -r _cand_line; do
      [[ -n "$_cand_line" ]] || continue
      pid="${_cand_line%%"${_tab}"*}"
      _r="${_cand_line#*"${_tab}"}"
      anc="${_r%%"${_tab}"*}"
      _r="${_r#*"${_tab}"}"
      script="${_r%%"${_tab}"*}"
      recorded="${_r#*"${_tab}"}"
      case "$script" in
        *' '*)
          case "$script" in
            /*) [[ -f "$script" ]] || continue ;;
            *)
              # A relative argv belongs to the observed process, not our cwd.
              if [[ -d "/proc/$pid/cwd" ]]; then
                [[ -f "/proc/$pid/cwd/$script" ]] || continue
              else
                cwd_info="$(LC_ALL=C lsof -a -p "$pid" -d cwd -Fn 2>/dev/null)" || { unavailable=1; continue; }
                process_cwd="$(printf '%s\n' "$cwd_info" | awk '/^n\// { sub(/^n/, ""); print; count++ } END { if(count!=1) exit 1 }')" || { unavailable=1; continue; }
                [[ -f "$process_cwd/$script" ]] || continue
              fi
              ;;
          esac
          ;;
      esac
      if observed="$(LC_ALL=C ps -ww -o args= -p "$pid" 2>/dev/null)"; then
        observed="${observed#"${observed%%[![:space:]]*}"}"
        # Re-read the PID so an exited/reused process cannot be a stale gate.
        [[ -n "$observed" && "$observed" == "$recorded" ]] || continue
        valid_pids="${valid_pids}${pid} "
        valid_rows="${valid_rows:+${valid_rows}
}${pid}${_tab}${anc}${_tab}${script}"
      elif kill -0 "$pid" 2>/dev/null; then
        unavailable=1
      fi
    done
    # パス実在と argv 一致を確認済みの候補同士だけで祖先畳み込みを行う（未検証の親候補で真の子候補を隠さない）
    local _rrest="$valid_rows" _rline="" _rrest2="" _ap="" _anc_hit=0
    while [[ -n "$_rrest" ]]; do
      case "$_rrest" in
        *$'\n'*) _rline="${_rrest%%$'\n'*}"; _rrest="${_rrest#*$'\n'}" ;;
        *) _rline="$_rrest"; _rrest="" ;;
      esac
      [[ -n "$_rline" ]] || continue
      pid="${_rline%%"${_tab}"*}"
      _rrest2="${_rline#*"${_tab}"}"
      anc="${_rrest2%%"${_tab}"*}"
      script="${_rrest2#*"${_tab}"}"
      _anc_hit=0
      if [[ -n "$anc" ]]; then
        local _arest="$anc"
        while [[ -n "$_arest" ]]; do
          case "$_arest" in
            *,*) _ap="${_arest%%,*}"; _arest="${_arest#*,}" ;;
            *) _ap="$_arest"; _arest="" ;;
          esac
          case "$valid_pids" in
            *" ${_ap} "*) _anc_hit=1; break ;;
          esac
        done
      fi
      [[ "$_anc_hit" -eq 0 ]] || continue
      printf '%s:%s\n' "$pid" "$script"
    done
    [[ "$unavailable" == 0 ]]
  }
}
# <<< ff-startup-other-gates

ff_capture_startup_load() {
  local others others_rc=0 comparison_rc core_digits_limit=8
  FF_STARTUP_LOAD=unknown
  FF_STARTUP_CORES=unknown
  FF_STARTUP_THRESHOLD=unknown
  FF_STARTUP_OTHER_GATES=unknown
  FF_STARTUP_PRESSURE=0
  FF_STARTUP_REPORT=0
  FF_STARTUP_LOAD="$(ff_startup_measure_load)" || FF_STARTUP_LOAD=unknown
  FF_STARTUP_CORES="$(ff_startup_measure_cores)" || FF_STARTUP_CORES=unknown
  # A machine cannot have a useful core count of hundreds of millions; avoid
  # arithmetic overflow on malformed command output without inventing a fallback.
  if [[ "$FF_STARTUP_CORES" != unknown && ${#FF_STARTUP_CORES} -le "$core_digits_limit" ]]; then
    FF_STARTUP_THRESHOLD=$((FF_STARTUP_CORES * FF_STARTUP_LOAD_PER_CORE))
  else
    FF_STARTUP_CORES=unknown
  fi
  if [[ "$FF_STARTUP_LOAD" != unknown && "$FF_STARTUP_THRESHOLD" != unknown ]]; then
    if awk -v l="$FF_STARTUP_LOAD" -v t="$FF_STARTUP_THRESHOLD" 'BEGIN { exit !(l > t) }' 2>/dev/null; then
      FF_STARTUP_PRESSURE=1
    else
      comparison_rc=$?
      [[ "$comparison_rc" == 1 ]] || FF_STARTUP_LOAD=unknown
    fi
  fi
  others="$(ff_startup_other_gates)" || others_rc=$?
  FF_STARTUP_OTHER_GATES_RAW="$others"
  FF_STARTUP_OTHER_GATES_RC="$others_rc"
  if [[ -n "$others" ]]; then
    FF_STARTUP_OTHER_GATES="${others//$'\n'/,}"
    [[ "$others_rc" == 0 ]] || FF_STARTUP_OTHER_GATES="${FF_STARTUP_OTHER_GATES},unknown"
    FF_STARTUP_PRESSURE=1
  elif [[ "$others_rc" == 0 ]]; then
    FF_STARTUP_OTHER_GATES=none
  fi
  if [[ "$FF_STARTUP_PRESSURE" == 1 || "$FF_STARTUP_LOAD" == unknown ||
        "$FF_STARTUP_CORES" == unknown || "$FF_STARTUP_OTHER_GATES" == unknown ]]; then
    FF_STARTUP_REPORT=1
  fi
  if [[ "$FF_STARTUP_PRESSURE" == 1 && "${FF_DEFER_STARTUP_LOAD_WARN:-0}" != "1" ]]; then
    echo "⚠️  起動時の負荷: load average ${FF_STARTUP_LOAD}; 閾値 ${FF_STARTUP_THRESHOLD}（${FF_STARTUP_CORES} コア × ${FF_STARTUP_LOAD_PER_CORE}）; 他ゲート ${FF_STARTUP_OTHER_GATES} — ゲートを続行します" >&2
  fi
  return 0
}

ff_emit_startup_load() {
  [[ "$FF_STARTUP_REPORT" == 1 ]] || return 0
  ff_stdout_write "startup-load: load=${FF_STARTUP_LOAD} cores=${FF_STARTUP_CORES} threshold=${FF_STARTUP_THRESHOLD} other-gates=${FF_STARTUP_OTHER_GATES} (unknown=未測定)"
  if [[ "$FF_STARTUP_PRESSURE" == 1 && ${#FAILED[@]} -gt 0 ]]; then
    ff_stdout_write "⚠️  負荷の高い状態または別ゲートの並走中に開始しました。赤の suite は単体で再実行して切り分けてください。"
  fi
  return 0
}
FF_DEFER_STARTUP_LOAD_WARN=1
ff_capture_startup_load
FF_DEFER_STARTUP_LOAD_WARN=0
# <<< ff-startup-load-block

if [[ $# -gt 0 ]]; then
  SCRIPTS=("$@")
  USING_DEFAULT_SCRIPTS=0
else
  USING_DEFAULT_SCRIPTS=1
  SCRIPTS=(

    # 重い suite を先に投入し、最後の 1 本だけを待つ時間を減らす。検査対象は変えない。
    "$SCRIPT_DIR/run-all/verify.sh"
    "$SCRIPT_DIR/repository-test-contracts/verify.sh"
    # 起動時の負荷・独立並走・unknownを成功/失敗の実runnerで検証する。
    "$SCRIPT_DIR/run-all-startup-load/verify.sh"
    # 赤の検査だけの回し直し（FF_RUN_ALL_RERUN_RED=1。Issue `#3394`）が、偽の合格を作らないこと。
    "$SCRIPT_DIR/run-all-rerun-red/verify.sh"
    # 統合レポートの CRITICAL_BLOCK 判定の構造検査（Issue `#272`）と観点別段階化の
    # 契約検査（Issue `#645`）。一時 git リポジトリ + stub CLI で orchestrator を
    # ケースごとに実走する（1 ケース数秒）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-critical-marker/verify.sh"
    # docs-template の実行可能フェンスを抽出して fixture 実行する動的検査。
    # 変異ケースを含むため、実時間の長い suite として先に投入する。
    "$SCRIPT_DIR/docs-gates-runtime/verify.sh"
    # 実タイムアウトの待機を他の検査と重ねる。末尾に残すと待機だけが壁時計へ加算される。
    "$SCRIPT_DIR/multi-agent-timeout/verify.sh"
    # tracked shell スクリプト全体の静的検査（Issue `#530`）。Markdown 側の
    # markdownlint と対になる shell 側の lint ゲート。赤にするのは
    # error 重大度のみ（構文エラーと抑制ディレクティブのパース不能。線引きの根拠は
    # suite のヘッダ）。抑制ディレクティブの構文エラーは「そのファイルの静的検査が
    # 丸ごと止まる」形なので、ゲートが無いと永久に気付けない。検出力は同 suite 内の
    # fixture 2 本（不正ディレクティブ / 正しいディレクティブ + error 未満の指摘）で
    # 常設実測する。shellcheck が PATH に無ければ丸ごと ○ skip。
    # CPU 時間を時間予算に収めるため、対象集合を 2 区画に分けて 1 区画ずつ走査する（Issue `#3314`）。
    "$SCRIPT_DIR/shellcheck/verify.sh"
    "$SCRIPT_DIR/shellcheck-part2/verify.sh"
    # GNU / BSD で意味が変わる短オプション（stat -f / date -r）を `||` の先頭側に置き、後ろの腕で
    # 同じコマンドの別方言へ倒す形を tracked shell ソース全体で静的に止める（Issue `#1807`）。
    # 針が 1 ファイル（changelog 断片ライブラリ）にしか当たっておらず adapter-common.sh で
    # 再発した（Issue `#1806`）ため、母集団をリポジトリ全体にした。検出器の陽性 / 陰性 fixture・
    # 再発元を修正前の形へ戻したコピー・検査不成立の既定（0 件・対象不在）を毎回実測する。
    "$SCRIPT_DIR/dialect-fallback/verify.sh"
    # 能力層（ADR-084 決定 3）の外に新しい環境分岐（OSTYPE / MSYSTEM / BASH_VERSINFO /
    # BASH_VERSION / uname -s|-m|-o / coproc）を書けなくする非回帰ゲート（Issue `#2713`）。
    # dialect-fallback と同じ母集団・伏せ規則で plugin 配下の tracked shell を走査し、既存の分岐は
    # 縮小のみの基線（tests/env-branch-contract/baseline.tsv）で受ける。skip 経路なし。
    "$SCRIPT_DIR/env-branch-contract/verify.sh"
    # コマンド置換・プロセス置換の本文に直接書いた CR の ANSI-C 引用を tracked shell ソース全体で
    # 静的に止める（Issue `#3300`）。Git for Windows の bash はその本文を解析し直すときに CR を落とし、
    # Linux の CI の振る舞いテストでは当たらない。字句の追跡が破綻したら検査不成立の赤。skip 経路なし。
    "$SCRIPT_DIR/comsub-cr-escape/verify.sh"
    # 危ない入力を実行する共有の部品（tests/lib/hostile-input-runner.sh。Issue `#3387`）。数秒で終わる入力だけで、
    # 上限・回収・手元で実行しない入力・コンテナを使えない回の停止を実測する。docker か既定のイメージが無い
    # 環境ではコンテナの分だけ、sandbox-exec が無い環境（macOS 以外）では手元の分だけを部分 skip する。イメージは
    # 取得しない。
    "$SCRIPT_DIR/hostile-input-runner/verify.sh"
    # Jev 判定アダプタ（scripts/jev/jev-judge.sh）と offline 評価ハーネス（jev-eval.sh）の
    # 契約。PATH 先頭の偽 curl で呼び出しの形（-K - で設定を stdin 経由・argv にキーを
    # 載せない）と HTTP ステータス種別ごとの終了コード・再試行・入力不正の不送信・
    # ハーネスの fail-closed（空セット / 読めない行 / 判定失敗は集計しない）を実測する。
    # 実網には出ない。jq と一時領域を要し、無ければ skip ではなく赤。
    "$SCRIPT_DIR/jev-adapter/verify.sh"
    # docs-fact-drift の検出力を、記載側 / 実体側の双方向の変異と対象外範囲（ACE 分割
    # ファイル・Changelog 節）で実測する（Issue `#519`）。
    "$SCRIPT_DIR/docs-fact-drift-selftest/verify.sh"
    # 以下は既存の分類順に報告する。全 suite を必ず実行する。
    "$SCRIPT_DIR/skill-frontmatter/verify.sh"
    # 同梱resourceを使う全skillが、読み込み元rootを実行中に固定し、cache再探索や
    # 別version fallbackをしない契約を持つことをlive走査 + negative controlで固定する。
    "$SCRIPT_DIR/plugin-root-contract/verify.sh"
    "$SCRIPT_DIR/skill-bash-blocks/verify.sh"
    # 全プラグイン SKILL.md の references 相対参照（バッククォート単一トークンと
    # Markdown リンクの `references/…` / `../<skill>/…`）の実在・プラグイン内収まりの
    # 検査（Issue #889）。同じ SKILL.md 横断走査なので skill-bash-blocks の直後に置く。
    # 検出力は同 suite 内の fixture（抽出・非検出・変種・解決の 4 系統）で毎回実測する。
    "$SCRIPT_DIR/skill-references-existence/verify.sh"
    # 文書が「ファイルパス + 節名」の形（パスの直後の「」・の「」節）で指す見出しが、解決先の
    # ファイルに実在するかの検査（Issue `#1826` / OBS-081）。節の移動・改名で参照だけが古い
    # ファイルを指したまま残る取りこぼしを、同じ PR のうちに赤にする。参照の実在検査として
    # skill-references-existence の直後に置く。抽出・解決・照合の検出力は一時領域の fixture で毎回実測する。
    "$SCRIPT_DIR/section-ref-existence/verify.sh"
    # ルート設定で tracked Markdown 全体を lint し、DoD の「markdownlint エラーなし」を
    # 実行可能にする。依存は同梱 MCP の node_modules から借り、直後の selftest が
    # 新規違反を非 0・ファイル名付きで検出することを固定する（Issue #295）。
    # 同じ設定で knowledge-commit が commit 前に止まることも selftest が固定する（Issue `#2671`）。
    "$SCRIPT_DIR/markdownlint/verify.sh"
    "$SCRIPT_DIR/markdownlint-selftest/verify.sh"
    # case 11（*.sh MBCS）の fail-closed 経路をシームで自動回帰（Issue #312）。
    # skill-bash-blocks の直後: 同欠陥クラスの SKILL.md 側ガードと並べて報告する。
    "$SCRIPT_DIR/mbcs-guard-failclosed/verify.sh"
    # /pre-commit-check 手順 8 の実行ビット検査（tests/lib/exec-bit-guard.sh の exec_bit_scan）
    # を隔離 git fixture で叩く（Issue `#1741` / OBS-206）。同じ commit 前ガード lib の回帰として
    # mbcs-guard-failclosed の直後に置く。一時領域・git が無ければ skip せず赤（1 秒前後）。
    "$SCRIPT_DIR/precommit-exec-bit/verify.sh"
    # 同じ手順 8 の一括判定（tests/lib/precommit-suites.sh。固定表の振り分け・--run の集計・依存の宣言と時間予算）を
    # 隔離 git fixture で叩く。一時領域・git が無ければ skip せず赤。
    "$SCRIPT_DIR/precommit-suites/verify.sh"
    # staged suite の対を名指し・実行する commit 前検査（隔離 Git fixture）。
    "$SCRIPT_DIR/precommit-selftest-pairs/verify.sh"
    # 共通 lib tests/lib/section-scope.sh のフェンス状態機械（字下げ・チルダ・4 連・未閉じ）と
    # 見出し本数のガードを fixture 文書で直接叩く。consumer 文書はチルダ・未閉じを踏まないので、
    # その分岐はここでしか実行されない。一時領域が作れなければ skip せず赤で止める（1 秒未満）。
    "$SCRIPT_DIR/section-scope-lib/verify.sh"
    "$SCRIPT_DIR/no-hardcoded-model/verify.sh"
    # 上の「外部コマンド不要」の例外で、yq に依存する（agent-config.yaml の構造検査 —
    # 単一ドキュメント性と全 map 横断の重複キー — を削除したミラー 2 suite から引き継いだ）。
    # 読み取り専用の静的検査。yq 不在なら丸ごと ○ skip（REQUIRED_SUITES 掲載）。
    "$SCRIPT_DIR/cli-registry-completeness/verify.sh"
    # ホスト経路パリティ。ホスト間非対称の正本表（開発元の
    # docs/06-reference/HOST-PARITY.md）と実体を双方向で突き合わせ、規定が 1 ホスト
    # 経路だけに入っている状態を検出する。あわせて単一入口 AGENTS.md の通常ファイル性・
    # host-specific マーカー不在・24,000 bytes 上限も検査する（旧 root-instructions-parity
    # は CLAUDE.md 廃止に伴い本 suite へ統合。ADR-099）。ALL_CLIS を静的 parser で読む点で
    # cli-registry-completeness の直後に置く。外部コマンド不要の読み取り専用検査で、
    # 正本表を持たない配布先 checkout では丸ごと ○ skip（適用外なので必須名簿には
    # 載せず、verify.sh の `# run-all-required: no` 宣言で明示する）。
    "$SCRIPT_DIR/host-route-parity/verify.sh"
    # 収録スキル数の手入力メタデータ（marketplace.json root/oss・plugin.json）と
    # skills/*/SKILL.md の実数の整合検査（Issue #502）。jq のみに依存する読み取り
    # 専用の静的検査。件数の複製を扱う点で cli-registry-completeness の直後に置く。
    "$SCRIPT_DIR/skill-count-consistency/verify.sh"
    # 上の gate の検出力を mktemp fixture への変異（スキル±1・補助物混入・root/oss
    # 片側更新・内訳合計不一致・抽出空振り）で実測する。一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/skill-count-consistency-selftest/verify.sh"
    # 全プラグインの description が列挙するスキル名の集合整合（Issue #1004）。
    # 上の suite は ff-dev-toolkit 1 件しか見ないため、他 8 プラグインは
    # 「plugin.json だけ更新して marketplace.json を取り残す」drift が無検査だった
    # （PR #1003 で実際に発生）。jq のみに依存する読み取り専用の静的検査。
    "$SCRIPT_DIR/plugin-description-enumeration/verify.sh"
    # 上の gate の検出力を mktemp fixture への変異（片側だけの更新・両側未更新・
    # プラグイン集合の片側走査・実在しない名前・部分文字列の誤読・source 欠落・
    # 同名エントリの重複・免除と非列挙の名簿の腐り・抽出失敗）で実測する。
    # 一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/plugin-description-enumeration-selftest/verify.sh"
    # agent-config.yaml の「実際に読まれるキー」の説明が単一正本で、その主張が
    # multi-agent.sh の yq 読み取りと連動し、消費側 4 スキル（multi-* 3 本 +
    # init-agents-md）が複製ではなく参照 1 行を持つことの静的検査。外部コマンド不要だが、
    # 同じ設定ファイルを扱う cli-registry-completeness の直後に置く。
    "$SCRIPT_DIR/agent-config-doc-sync/verify.sh"
    "$SCRIPT_DIR/ace-curate-commit/verify.sh"
    # 容量停止候補の保存・再評価・lookup（Issue `#2040`）。skip不可。
    "$SCRIPT_DIR/ace-pending/verify.sh"
    # 行数バジェット例外の運用 SSOT（PLAYBOOK）と live、README の参照、見本
    # ACE-000-3 の 4 条件を静的に照合する（Issue #351）。外部コマンド・一時領域不要。
    "$SCRIPT_DIR/ace-line-budget-docs/verify.sh"
    # docs-template/scripts/ace/*.ts（SSOT）と repository root scripts/ace/*.ts
    # （実行用 mirror）のファイル集合 + byte-identical、および #318 で統合した
    # entryHeadingSource の既知 consumer が共有 import を使うことを静的に固定する。
    # README は配置文脈に応じた正当な差分があるため対象外（Issue #338）。
    "$SCRIPT_DIR/ace-scripts-mirror/verify.sh"
    # 上の gate を隔離コピーへ 1 byte drift / 片側ファイル / ローカル regex 書き戻しで
    # poison し、検出器自身が red になることを実測する。perl / 一時領域が無い場合だけ
    # suite 全体を ○ skip する（実作業ツリーは変更しない）。
    "$SCRIPT_DIR/ace-scripts-mirror-selftest/verify.sh"
    # 版の一致（旧 changelog-version）と参照境界を 1 本で見る（Issue #800 で統合）。
    # どちらも同じ CHANGELOG を同じ手順で解決し、外部依存を持たず read-only で完走する
    # ため可用性条件が一致する（ACE-927-3: 混ぜてよいのはここが揃うときだけ）。
    "$SCRIPT_DIR/changelog-contract/verify.sh"
    # 上の gate の検出力を fixture への変異注入で実測する（Issue #610）。本体は実
    # CHANGELOG を検査するので、緑のままでは「何を検出できるか」が分からない。
    # perl / 一時領域が無い場合は ○ skip するが、検出力が丸ごと消えるため
    # REQUIRED_SUITES に載せて明示許可を要求する。
    # 検査対象の直後に置くことを優先し、安価な順の例外として扱う。
    "$SCRIPT_DIR/changelog-contract-selftest/verify.sh"
    # Issue 単位の CHANGELOG 断片 schema、materialize の冪等性、2 branch の
    # 無競合直列マージを fixture で実測する（ADR-038 / Issue #764）。
    "$SCRIPT_DIR/changelog-fragments/verify.sh"
    # バージョン区間の CHANGELOG 要約（changelog-digest.sh）の区間・fail-closed・
    # 幅・UTF-8 文字境界・自動解決を隔離 fixture で実測する（Issue #947）。
    "$SCRIPT_DIR/changelog-digest/verify.sh"
    # マーケットプレイス自動更新 hook の発行内容・日次間引き・fail-silent・
    # オプトアウト・hooks.json 登録（async）を stub claude で実測する（Issue #856）。
    "$SCRIPT_DIR/auto-update-hook/verify.sh"
    # 文書 / PLAYBOOK の共有版を、non-fast-forward 後に merged tree から再生成して
    # 収束させる手順と 2 clone 実測（ADR-038 / Issue #764）。
    "$SCRIPT_DIR/shared-version-convergence/verify.sh"
    "$SCRIPT_DIR/docs-gates/verify.sh"
    # /out-of-scope-issue の判定・検索・統合・起票の規定と消費側文書の整合。針は本線の
    # SKILL.md と条件付きの references/*.md のうち規定が置かれたファイルへ張り、ちょうど
    # 1 行に出現することまで見る（行数閾値と prefix 優先順位は値ごと針にする）。振り分け表と
    # references の実体の双方向一致・スキル内の相対リンクの解決も見る。外部コマンド・
    # 一時領域不要。
    "$SCRIPT_DIR/out-of-scope-routing/verify.sh"
    # /refine-issue の skip 条件契約（Issue #683）: 手順 6・7 を skip してよいのは
    # 「6 観点違反 0 件 かつ SubAgent 論点 0 件」のときだけ、という AND を SKILL.md の
    # 3 箇所（skip 条件・階層化判定の入口・skip 時の報告見出し）で固定する。単一条件へ
    # 戻すと上流ゲートの検出結果が後段へ届かず落ちる。本線の上限バイト数（20,000 B）も
    # fail-closed で見る。外部コマンド・一時領域不要。
    # 同じ「スキルの契約文言」を扱う out-of-scope 系に続けて置く。
    "$SCRIPT_DIR/refine-issue-skip-contract/verify.sh"
    # removal-sweep の 3 系統走査契約（Issue #991）: 撤去 PR の残存参照走査
    # 3 系統（識別子 / 表示文言 / 構造セレクタ・モック応答）が SKILL.md から
    # 個別に消えないこと、E2E / スナップショット / a11y の名指しと「デプロイ済み
    # 成果物はブランチで検出できない」警告を literal 針で固定する。外部コマンド・
    # 一時領域不要。同じ「スキルの契約文言」を扱う out-of-scope 系に続けて置く。
    "$SCRIPT_DIR/removal-sweep/verify.sh"
    # /retrospective の規定（提案閾値・承認境界・read-only 境界・ask モード・trigger 語）
    # と、ワークフローチェーン記載の相互整合の静的検査。針は本線の SKILL.md と
    # 条件付きの references/*.md のうち規定が置かれたファイルへ張り、ちょうど 1 行に出現する
    # ことまで見る（写しが残って本体を消しても緑、を塞ぐ）。上限と 1 行報告の文面は
    # SKILL.md から導出して消費側文書へ伝播しているかを照合する。外部コマンド・一時領域
    # 不要。同じ「スキルの契約文言 × 消費側文書」を扱う out-of-scope 系に続けて置く。
    "$SCRIPT_DIR/retrospective-contract/verify.sh"
    # 上の gate は「文言が在る」ことしか見ない。台帳直 push の base 先行ガードだけは
    # SKILL.md からフェンスを抽出し、隔離 git fixture で実際に走らせる（Issue `#1570`）。
    # 引数の向き・cwd 依存の pathspec・停止点の fail-open は、実行しないと測れない。
    # 文言の gate と分けてあるのは、実行検査は git fixture の構築を払うため（文言の gate を
    # 一時領域不要の 1 秒未満に保つ）。git / 一時領域が無ければ ○ skip。
    "$SCRIPT_DIR/retrospective-ledger-freshness/verify.sh"
    # `retrospective-contract` は prompt 文言だけを固定する。実際の plugin context / Stop hook が
    # 初回に block し、継続中・off・不正入力では fail-open するランタイム契約を fixture
    # で実行する（Issue #583）。直後の selftest は入出力・再入・mode・依存・副作用・
    # SKILL 同期・登録の変異を赤化し、consumer の検査総数も固定する。
    "$SCRIPT_DIR/retrospective-stop-hook/verify.sh"
    "$SCRIPT_DIR/retrospective-stop-hook-selftest/verify.sh"
    # PreToolUse（Bash）の未コミット変更ガード（hooks/guard-checkout-restore.sh、
    # Issue #673）。fixture の git リポジトリ + stdin JSON で発火（dirty への
    # checkout/restore を deny + 代替案内）と非発火（ブランチ切り替え・clean/untracked・
    # --staged 単独・バイパス・fail-open）の両側を固定する。実作業ツリーには触れない。
    "$SCRIPT_DIR/guard-checkout-restore/verify.sh"
    # PreToolUse（Bash）の PR フォローアップ宣言ガード（hooks/guard-pr-followup.sh、
    # Issue #771）。宣言マーカーと Issue 参照の共起判定・no-followup 抜け道・
    # --body-file / heredoc 経由・既知の限界の素通しを stdin JSON fixture で固定する。
    "$SCRIPT_DIR/guard-pr-followup/verify.sh"
    # grok CLI 向け hook 展開（scripts/grok/sync-hooks.sh）と tool_name 正規化シム
    # （scripts/grok/hook-shim.sh、Issue `#2116`）。生成物のイベント集合・置換・シム経由起動と、
    # grok 形式の入力で展開後の guard が deny することを一時領域で固定する。
    "$SCRIPT_DIR/grok-hooks-sync/verify.sh"
    # Google Antigravity 向けプラグイン・MCP 展開（scripts/antigravity/sync-plugins.sh、
    # Issue `#2784`）。単一/marketplace 展開・skills symlink（SKILL.md 非複製）・
    # mcp_config.json 名前空間化と実パス展開・--project-root・--check・異常系・MCP stdio を固定する。
    "$SCRIPT_DIR/antigravity-plugins-sync/verify.sh"
    # Google Antigravity 向け hooks 展開・双方向シム・振り返り対応（scripts/antigravity/sync-hooks.sh、
    # hook-shim.sh、retrospective-chain-tail.mjs、Issue `#2786`）。
    "$SCRIPT_DIR/antigravity-hooks-sync/verify.sh"
    # Codex CLI 向けマニフェスト（.codex-plugin/plugin.json）と fail-open フック派生
    # （hooks/hooks.codex.json、Issue `#3150`）の整合・Codex 形式起動再現・変異検出。
    "$SCRIPT_DIR/codex-hooks-manifest/verify.sh"
    # PreToolUse（Bash）の cwd ガード（hooks/guard-background-cwd.sh）。linked worktree のある
    # repo で先頭が相対パスの cd を deny することと、deny の面を広げない線引き（絶対パス・
    # 置換・展開・オプション付きの cd、heredoc 本文）を stdin JSON fixture で固定する。
    # それ以外の呼び出し（廃止した警告面の入力を含む）は systemMessage も additionalContext も
    # 出さない（stdout が空）ことも見る（Issue `#2614`）。
    "$SCRIPT_DIR/guard-background-cwd/verify.sh"
    # PreToolUse（Bash）の委譲先 長時間ゲート background ガード
    # （hooks/guard-long-gate-background.sh、観測台帳 OBS-036 の対策）。
    # サブエージェントが run-all.sh を run_in_background で起こす形と、timeout 未指定 /
    # foreground 上限未満でハーネスに自動 background 化される形の両方を抜け道付き
    # deny で止める。**親の呼び出しを対象にしない**
    # 非適用（意図的な background 運用を壊さない）と、発火の記録がリポジトリの外へ
    # 出ることを stdin JSON fixture で固定する。
    "$SCRIPT_DIR/guard-long-gate-background/verify.sh"
    # PreToolUse（Bash）の工数実績 未記入マージガード（hooks/guard-effort-actual.sh）。
    # ff-effort ブロックがあるのに effort_ai_actual が未記入の Issue を閉じる
    # gh pr merge を止める側と、ブロック不在・記入済み・非該当コマンド・gh/jq 不在で
    # 止めない側を stdin JSON fixture + gh スタブで固定する。close-issue 手順 5a の
    # fail-open 契約（ブロック不在は素通し）と矛盾しないことも併せて見る。
    # Refs だけの PR は、対象 Issue のコメントにその PR の完了報告があるときだけ未記入でも通す。
    # マージコマンドの subject / body が closing keyword で閉じる Issue は、報告があっても実績を求める。
    "$SCRIPT_DIR/guard-effort-actual/verify.sh"
    # PreToolUse（Edit/Write/MultiEdit/NotebookEdit/Bash/Agent）のレビュー走行中ロック +
    # 起動時 dirty ガード（hooks/guard-review-in-flight.sh）。ロック生存中の編集・git 書き込みの
    # deny、FF_REVIEW_LOCK_ACK での解除、ロック不在・stale PID の非 deny、
    # pr-review-toolkit エージェント起動時の dirty 確認（ask）と clean / ignored のみの非発火を
    # stdin JSON fixture で固定する。orchestrator 側のロック 3 経路は
    # multi-agent-revision-guard が実走で見る。
    "$SCRIPT_DIR/guard-review-in-flight/verify.sh"
    # PreToolUse（Bash）の起票ラベル契約ガード（hooks/guard-issue-labels.sh）。
    # 起票スキルを経由しない gh issue create に対し、種別 / 優先度の欠落は抜け道付き
    # deny、種別 / 優先度が揃えば follow-up の有無によらず無出力（Issue `#3279`）を stdin JSON
    # fixture で固定する。ラベル一覧を信用できないとき（照会失敗 / 空 / 上限到達）に
    # 止めないこと、heredoc 本文の素通しと終端行直後の実コマンド検出の対、
    # ラベル名の正本が setup-github-labels の軸別表であることを隔離コピーへの
    # 変異注入で実測する。gh は fixture の stub に解決させ、実リポジトリは照会しない。
    "$SCRIPT_DIR/guard-issue-labels/verify.sh"
    # PreToolUse（Bash）の sub-issues integer フィールドガード
    # （hooks/guard-sub-issue-id.sh、観測台帳 OBS-052 の対策）。
    # `gh api -f sub_issue_id=` を実行前に抜け道付き deny し、`-F` と
    # 同梱ヘルパを案内する。対象を -f 全般へ広げない判断（query / base /
    # per_page は素通し）も stdin JSON fixture で固定する。
    "$SCRIPT_DIR/guard-sub-issue-id/verify.sh"
    # PreToolUse（Bash）の終了コード誤読・握り潰しガード
    # （hooks/guard-exit-code.sh、観測台帳 OBS-003 の対策）。静的検出器
    # （tests/lib/exit-code-guard.sh）はファイルしか走査できず、エージェントがその場で
    # 組み立てた Bash 呼び出しに原理的に届かない。その走査面だけを足した hook が、
    # 実測された事故形（ゲート起動を診断で終端する形）を deny し、単体起動・`&&` 連結・
    # 推奨形・引用符の中の同型・heredoc 本文を素通しすることを stdin JSON fixture で
    # 固定する。検出器を読み込めないときの fail-closed と、その面が候補コマンドに
    # 限られること（検出器が壊れても復旧作業ができる）も併せて見る。判定を複製して
    # いないことは、検出器スタブへ向けたコピーで verdict が追随することで実測する。
    "$SCRIPT_DIR/guard-exit-code/verify.sh"
    # PreToolUse（Write|Edit）の shell 保存時ガード（hooks/guard-shell-save.sh、観測台帳
    # OBS-042 の対策。Issue `#1801`）。保存先が .sh のとき保存後の全体を組み立てて 3 検出器
    # （mbcs-guard / pipefail-grep-q / exit-code-guard）を当て、保存前に無かった違反だけを
    # deny する。Write / Edit・3 検出器それぞれの発火、.sh 以外と既存違反の持ち越しの素通し、
    # FF_SHELL_SAVE_ACK の抜け道、検出器不在・走査失敗の fail-closed を stdin JSON fixture で固定する。
    "$SCRIPT_DIR/guard-shell-save/verify.sh"
    # PreToolUse（Bash）の zsh 未引用 glob ガード（hooks/guard-zsh-glob.sh、Issue `#1774`）。
    # zsh ホストで `--flag=<未引用 glob>` を deny し、引用済み・一般のパス glob・case パターン・
    # [[ ]]・noglob・heredoc 本文・bash ホストは素通しすることを stdin JSON fixture で固定し、
    # 述語が真陽性とした形が実際の zsh で NOMATCH になることも実測する（zsh 不在なら Z / X 系の
    # 実シェル検証だけを検査単位で skip する。suite 全体の skip は jq 不在だけ）。
    "$SCRIPT_DIR/guard-zsh-glob/verify.sh"
    # PreToolUse（Bash）の literal-write ガード（hooks/guard-literal-write.sh、Issue `#1787`）。
    # シェルの値が別言語のプログラムへ届かずファイル本文が無音で変わる形（perl -i の単一引用符
    # プログラムのシェル変数の綴り / export しない代入を Perl の ENV ハッシュ / process.env で読む形）を deny し、
    # エスケープ済み・export 済み・引用付き heredoc・Write ツールは素通しすることを固定する。
    "$SCRIPT_DIR/guard-literal-write/verify.sh"
    # Static credential-file display prevention.
    "$SCRIPT_DIR/guard-credential-output/verify.sh"
    # Git Bash から wsl へ $ を含む bash -c 本文を渡す形の事前停止。
    "$SCRIPT_DIR/guard-wsl-shell/verify.sh"
    # 既定ブランチ上の git commit を実行前に止める。
    "$SCRIPT_DIR/guard-default-branch-commit/verify.sh"
    # 規約外の作業ブランチ作成・改名・push を実行前に止め、宣言ファイル（.github/ff-branch-name.json）で上書きできる。
    "$SCRIPT_DIR/guard-branch-name/verify.sh"
    # 同じ番号の open PR またはリモートブランチがあるときのブランチ作成と PR 作成を止める。
    "$SCRIPT_DIR/guard-issue-collision/verify.sh"
    "$SCRIPT_DIR/issue-collision-pr/verify.sh"
    # 未アサインの open Issue に対するブランチ作成（git switch -c / checkout -b / worktree add -b）を止める。
    "$SCRIPT_DIR/guard-issue-assign/verify.sh"
    # リポジトリ宣言（.github/ff-merge-wrapper.json）またはユーザー台帳に基づき、
    # 直接 gh pr merge / GitHub MCP merge_pull_request を実行前に止めてラッパー利用を案内する。
    "$SCRIPT_DIR/guard-merge-wrapper/verify.sh"
    # PreToolUse（Edit/Write/MultiEdit/NotebookEdit/Bash）の全件ゲート走行中ガード
    # （hooks/guard-gate-in-flight.sh）。共有ライブマーカー判定・死んだ PID/再利用 PID 回収・
    # 作業ツリー内書き込み遮断・ツリー外/.review-results/gitignore/別worktree 通過・抜け道を固定する。
    "$SCRIPT_DIR/guard-gate-in-flight/verify.sh"
    # 上の 5 本の Bash ガード（effort-actual / issue-labels / long-gate-background /
    # review-in-flight / exit-code）が共有する heredoc 除去ヘルパ（tests/lib/heredoc-strip.sh）
    # の契約: 正常終端は本文だけを落とし、未終端は rc 3 で生コマンドを返し、awk 失敗は
    # 0/3 以外の rc で返す。写経を 1 本化した Issue `#1682` の回帰。
    "$SCRIPT_DIR/heredoc-strip/verify.sh"
    # 上のガードが案内する呼び出し口（scripts/link-sub-issues.sh）。
    # POST は `-F sub_issue_id=` 固定、失敗時は HTTP 本文を出し 1 件目で止まる。
    # gh は stub に解決させ、ネットワークには出ない。
    "$SCRIPT_DIR/link-sub-issues/verify.sh"
    # file acquisition helper only: raw bytes, exact scope/phase/position and pending PLAN.
    "$SCRIPT_DIR/github-input/verify.sh"
    # Explicit gh/file acquisition parity for precheck, sub-issues and cleanup.
    "$SCRIPT_DIR/github-input-precheck/verify.sh"
    # Optional knowledge acquisition and exact pending PR/read-back behavior.
    "$SCRIPT_DIR/github-input-knowledge/verify.sh"
    # SSOT root release acquisition; public layout is explicitly inapplicable.
    "$SCRIPT_DIR/github-input-release/verify.sh"
    # 導入先の入口規範とスキルの判定順の矛盾検査（read-only。--offline で gh に出ない）
    "$SCRIPT_DIR/workflow-doctor/verify.sh"
    # gh の認証を文脈ごとに gh api user で測る診断と device flow の再ログイン（偽の gh / PowerShell /
    # wsl.exe だけを PATH に置き、実ネットワークにも実の資格情報にも触れない）
    "$SCRIPT_DIR/gh-auth-doctor/verify.sh"
    # ACE Playbook と観測台帳の統合読み出し器（scripts/knowledge-lookup.sh。Issue `#1778`）。
    # 状態切り分け（promoted / mitigated を未対策として返さない）と、store 不在・読めない・
    # 見出し書式の変更・配置の曖昧さに対する既定を隔離 fixture で実測する。gh は stub に
    # 解決させ、ネットワークには出ない。
    "$SCRIPT_DIR/knowledge-lookup/verify.sh"
    # 観測台帳の定期整理（scripts/observation-refine.sh。Issue `#2523`）。候補の算出（stale の境界・
    # 母集団・類似の信号・Issue 一覧の不足を「未確認」に倒す既定）と、適用が履歴を消していないことの
    # 照合を合成の台帳 fixture で実測する。通信しない。fixture の置き場を作れない回は skip せず赤。
    "$SCRIPT_DIR/observation-refine/verify.sh"
    # 長時間実行の判定（scripts/long-run-check.sh。Issue `#3338`）。実行票を読めない・書式が違う・
    # 塊 0 件の回が「続ける」にならないこと、任せていないマージが通らないことを合成の実行票で実測する。
    # 通信しない。一時領域を作れない回は skip せず赤。
    "$SCRIPT_DIR/long-run-check/verify.sh"
    # 読み取り境界の Windows 経路のうち、ACL helper を常駐させる経路（W6 / W7 / W16。Issue `#2711`）。
    # coproc と動的 FD（bash 4 以上）でだけ成立するので、それらの無い shell では suite ごと ○ skip する
    # （`# run-all-required: no`。部分 skip を出さない）。stub は knowledge-lookup の fixture を共有する。
    "$SCRIPT_DIR/knowledge-lookup-resident-acl/verify.sh"
    # 知見の反映モード（ADR-083。Issue `#2690`）。マージごと（既定）の出力が変わらないことと、まとめるモードの
    # 書き込み先（staging への fast-forward・base への直接書き込みの拒否）・flush の送信範囲と衝突時の停止・
    # lookup の未反映表示を、bare の origin と clone で実際に動かして測る。gh は stub でネットワークに出ない。
    "$SCRIPT_DIR/knowledge-delivery/verify.sh"
    # Opt-in Claude result allowlist, interval union and missing-data behavior.
    "$SCRIPT_DIR/claude-measurement/verify.sh"
    # squash 件名の closing keyword が Refs 運用の Issue を閉じる経路のガード。
    # 検査ロジック（scripts/check-closing-keywords.sh）の振る舞いと、SKILL.md /
    # git-workflow.md 側の規約が drift していないことを併せて見る。外部コマンド
    # 不要・一時ディレクトリ不要なので静的検査群に置く。
    "$SCRIPT_DIR/closing-keyword-guard/verify.sh"
    # close-issue が組み立てる merge コマンドの引用がロケールに依存しないこと。
    # printf %q は現在のロケールで文字境界を解釈するため、非 UTF-8 ロケールでは
    # 日本語の件名・本文が生バイトと $'\NNN' の混在になり、貼って実行する手順が壊れる。
    # SKILL.md から引用関数を抽出して LC_ALL=C で round-trip を実測する。
    # 同じ SKILL.md の同じ窓（マージ直前）を守るので closing-keyword-guard の隣に置く。
    "$SCRIPT_DIR/close-issue-shell-quote/verify.sh"
    # マージ前のゲートの分岐: checks がある既定の形ではローカル全件をリリース前と実行基盤の
    # 契約面の変更時に限り（ADR-062 / ADR-095）、PR トリガーの CI を持たない repo では checks を待たず
    # ローカル全件ゲート + 鮮度照合をマージ根拠にする（OBS-070 Count 3 昇格）。
    # close-issue/SKILL.md 手順 7 と git-workflow.md マージ節の 2 文言を節スコープで
    # 固定する。同じ「マージ直前の窓」を守る契約なので close-issue-shell-quote の
    # 隣に置く。外部コマンド・一時領域不要。
    "$SCRIPT_DIR/no-checks-merge-basis-contract/verify.sh"
    # マージ直前の鮮度ゲート（Issue #880）: 「リモート先端 == ゲート実測対象」の照合と、
    # 記録側（scripts/record-gate-head.sh）・本ランナーの配線・SKILL / ワークフロー文書の
    # 文言が drift していないこと。一時領域と git を要するが、closing-keyword-guard と
    # 同じ「マージ直前の窓」を守る契約なので、安価な順より主題の近さを優先して隣に置く。
    "$SCRIPT_DIR/merge-freshness/verify.sh"
    # 工数 KPI の契約（Issue #1136）: ff-effort ブロックのマーカーとフィールド名が
    # 書く側（create-issue）・書き戻す側（close-issue）・読む側（effort-report.sh）で
    # 一致すること、緩めた本文差分の述語がマーカー外の編集を通さないこと、乖離の記録が
    # 3 帯すべてを覆うこと。マージ直前の窓（Issue 本文の書き換え）を守る契約なので
    # merge-freshness の隣に置く。jq と一時領域を要する。
    "$SCRIPT_DIR/effort-contract/verify.sh"
    # ブランチ名の Issue に ff-effort ブロックが無いときの注意（PostToolUse）。
    # 配布 hook を直接駆動し、注意句を消すと赤になる。effort-contract の隣に置く。
    "$SCRIPT_DIR/warn-missing-ff-effort/verify.sh"
    # PR の尾の固定手順（scripts/finish.sh precheck / cleanup / knowledge-commit）の振る舞い契約と、
    # 本線を 20 KB 以下へ畳んだスキルの本線バイト上限の名簿。precheck は stub gh + 本物の記録で
    # 前提崩れ（PR 不在 / gh 不通 / 記録不在）が非 0 で名指しされることを、knowledge-commit は
    # bare origin への直 push と保護ルールの拒否を実測する。マージ直前の窓の契約なので
    # effort-contract の隣に置く。git・jq・一時領域を要する。
    "$SCRIPT_DIR/finish/verify.sh"
    # clean な detached worktree でゲートを実行し gate-record と後始末コマンドを返す 1 コマンド入口
    # （scripts/finish.sh clean-gate / scripts/lib/finish-clean-gate.sh、Issue `#3074`）。
    # 未追跡計画書を残した状態での正常完走・freshness 照合・effort_gate_minutes 帰属・worktree 先行削除耐性と、
    # $TMPDIR / /tmp / symlink / リポジトリ内拒否・worktree add 失敗・npm ci 失敗・ゲート失敗終了コード伝搬を
    # 隔離 fixture と stub npm で実測する。
    "$SCRIPT_DIR/clean-gate/verify.sh"
    # Git Workflow の tier 判定（scripts/workflow-tier.sh）の振る舞いと、段の単一正本の
    # 契約（Issue #801）。判定は path 一覧を受ける入口を持つので git の状態を捏造せずに
    # 全ケースを回せる。段数・tier 件数・分布の手書きが無いことは否定の主張なので、
    # 一時コピーへの変異注入で検出力を毎回実測する（一時領域が無い場合はその部分だけ
# 名指しで skip）。ワークフロー文書の契約群（closing-keyword-guard /
    # review-rejection-discipline）と同じ並びに置く。
    "$SCRIPT_DIR/workflow-tier/verify.sh"
    # レビュー指摘を却下するときの検証規律（Issue #655）: review-response-policy の
    # 却下 4 要件（単変数実測・実測範囲のみ記載・指示形禁止・趣旨と実装の分離）と、
    # 実測要求を技術的制約の主張に絞る発動条件を節スコープで、対応フローからの導線と
    # multi-review の委譲行を全文針で静的に固定する。外部コマンド・一時領域不要。
    # 同じくワークフロー文書（docs-template/deployment）の契約文言を固定する
    # closing-keyword-guard の直後に置く。
    "$SCRIPT_DIR/review-rejection-discipline/verify.sh"
    # 起票スキル 2 本（create-issue / out-of-scope-issue）に意図的に複製されている
    # verify-then-skip ラベル契約（body-file + 単純コマンド分割方式。Issue #715）の
    # 散文照合と、起票フェンスが複合構文を含まないことの構造検査、
    # 候補の系統の違いと共通の起票時アサイン方針を固定する。jq / gh / yq 不要の静的検査。
    # 検査対象の一方 out-of-scope-issue を共有するので、out-of-scope 系・retrospective 系の
    # 契約検査群に続けて置く。
    "$SCRIPT_DIR/issue-label-contract/verify.sh"
    # 推奨ラベル・セットアップの SSOT（docs-template/scripts/setup-github-labels.sh の
    # LABEL_DEFS）と github-setup.md の表・手動例・setup-github-labels SKILL.md
    # 軸別表の 4 箇所照合 + delete 案内との交差 + 名前の正本との位置比較 +
    # stub gh での振る舞い実測（冪等・fail-closed・部分失敗）。実 CLI・ネットワーク・
    # 課金・一時ファイルを伴わない。ラベル契約つながりで issue-label-contract の直後に置く。
    "$SCRIPT_DIR/github-labels-setup/verify.sh"
    # 起票スキルが参照するラベル名 ⊆ (LABEL_DEFS ∪ GitHub デフォルト allowlist) の
    # 包含照合（Issue #624）。issue-label-contract はスキル間で複製された契約
    # テキストの同期（ラベル付与手順・粒度チェック項目リスト）、
    # github-labels-setup は供給側 4 箇所の同期を見るのに対し、本 suite は
    # 参照側と供給側をまたぐ包含を見る（verify-then-skip の fail-soft により、
    # 供給されない参照は「起票成功のままラベルだけ黙って落ちる」ため）。
    # gh / jq / yq・一時ファイル不要の静的検査。
    "$SCRIPT_DIR/issue-label-supply/verify.sh"
    # create-issue（references/filing.md）の ISSUE_TEMPLATE 節 pre-flight（テンプレートの `## ` 見出しを
    # 本文と照合し、無い節を fail-soft で報告する）が実装から消えないことの固定。
    # 起票ステップ1の実行指示、手順7の完了報告への報告義務、git-workflow.md
    # ステップ1の raw `gh issue create` 前の確認手順も見る。jq / gh 不要の静的検査。
    # ラベル契約つながりで issue-label-supply の直後に置く。
    "$SCRIPT_DIR/create-issue-template-preflight/verify.sh"
    # setup-multi-agent.sh の yq 導入が Mike Farah v4 を明示取得し、非互換 yq
    # （distro パッケージ / Python / v3）を利用可能と誤認しないこと（Issue #271）。
    # install の exit 0 を信用せず post-install で flavor/capability を再検証する。
    # 一時ディレクトリと PATH 上の shim を使うが、ネットワーク・実インストールは伴わない。
    "$SCRIPT_DIR/setup-multi-agent-yq/verify.sh"
    "$SCRIPT_DIR/init-agents-md/verify.sh"
    "$SCRIPT_DIR/asdd-runtime/verify.sh"
    "$SCRIPT_DIR/assess-impact/verify.sh"
    # 決定木 v0（scripts/decision-tree/tree.tsv + route.sh / hooks/decision-tree.sh /
    # effort-report.sh --unreached-leaves）の到達性と契約。実 tree の静的検査（葉の実在・
    # 到達性・深さ ≤ 4・葉 ≤ 65・木に載っていないスキル / hook）を route.sh --check で通し、
    # 合成 plugin root への変異注入で --check の検出力を毎回測る。根の規則（off / 未設定で
    # バイト同一・jev-decide を呼ばない）と FF_JEV_MODE=on の二段構え（偽 jev-decide の
    # exit 0 / 10 / 11 / 12 / 2）、hook の記録と fail-soft、読み手の (unmeasured) /
    # (unavailable) を固定する。jq / git / 一時領域が無ければ ○ skip。
    "$SCRIPT_DIR/decision-tree/verify.sh"
    # セキュリティに関わる変更の判定（根の security-glob）と主担当ホスト別の専用セキュリティゲート
    # （review-route.sh の REVIEW_SECURITY_* 行、Issue `#2391` / `#2392`）。git fixture で --git --base の
    # 判定・/security-review の基点照合・主担当 codex-cli の Codex Security 導入確認を実測し、
    # 設定の 3 層と、読めない・空・置き場違いの設定が unknown（該当なしへ倒さない）になることを固定する。
    "$SCRIPT_DIR/security-review-gate/verify.sh"
    # 変異ハーネス（scripts/mutation-harness.sh）の契約。fixture リポジトリへ実際に回し、
    # 空の変異表・対照の赤で止まること、判定 5 種と終了コード、--work-dir の一意な子だけを
    # 消す cleanup、symlink 越しの変異を NOT-APPLIED にする写しの境界、対照の副作用の隔離、
    # 引数の末尾改行の保持を固定する。git / 一時領域が無ければ ○ skip。
    "$SCRIPT_DIR/mutation-harness/verify.sh"
    "$SCRIPT_DIR/validate-docs/verify.sh"
    # /validate-docs §4 のプレースホルダー免除（閉じたフェンス / コメント /
    # インラインコードスパン、閉じ忘れは除外区間にしない）を fixture のトークン
    # 残存数で固定する。LLM を介さない機械照合（Issue #518）。
    "$SCRIPT_DIR/validate-docs-placeholders/verify.sh"
    # 上の gate の検出力を、マスク実装の除外範囲の拡大 / 縮小で実測する。
    # perl 不在または一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/validate-docs-placeholders-selftest/verify.sh"
    # docs-template 初期セット 21 文書の構造契約（Frontmatter 必須6フィールド +
    # 文末 Changelog + init-docs SKILL ツリーとの集合一致）。/validate-docs の
    # 拡張文書チェックはオプトイン設計なので、テンプレートの Frontmatter 欠落は
    # この gate だけが守る。外部コマンド不要の静的検査（Issue #509）。
    "$SCRIPT_DIR/docs-template-frontmatter/verify.sh"
    # init-docs/SKILL.md 置換ポリシーの「ステップ1で埋まるプレースホルダー一覧」が
    # 同梱テンプレートの実体から乖離していないことを固定する（Issue #1317）。
    "$SCRIPT_DIR/init-docs-placeholder-list/verify.sh"
    # 配布先レイアウトで .github 配下と初期セット 21 文書のリンク・references・inline path
    # が解決し、初期セット内文書が初期セット外へ角括弧リンクを張っていないこと（Issue #1319）、
    # init-docs + ace-setup で露出したテンプレート 8 欠陥が戻らないことを固定する
    # （Issue #981）。Node.js 組み込み API のみを使う静的検査。
    "$SCRIPT_DIR/docs-template-portability/verify.sh"
    # 上の gate の検出力を mktemp fixture への変異（FM 除去・フィールド欠落・
    # 値域外・未閉鎖・ファイル削除・ツリー片側更新・抽出空振り・重複キー（引用符付き
    # キーを含む）・SemVer 先頭ゼロ・status の中間状態・日付プレースホルダー免除の
    # 境界・created/updated の前後関係）で実測する。赤ケースは理由の文言まで照合する
    # （ケース消失の検出は全件実行〈公開同期の gate 段は毎回全件〉での selftest 実行とレビューが
    # 担う。検査総数ガードは廃止した）。
    # perl 不在または一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/docs-template-frontmatter-selftest/verify.sh"
    # 対象プロジェクトの docs/ 側 Frontmatter 付与規則の回帰ゲート。MASTER.md の
    # 付与対象 / 付与しない表から両側を導出して集合一致を見る（規則と実体の drift 検出）。
    # docs/ を持たない checkout では丸ごと ○ skip（Issue #513）。
    "$SCRIPT_DIR/docs-frontmatter-repo/verify.sh"
    # 上の gate の検出力を mktemp fixture への変異（FM 除去・値域外・未閉鎖・
    # 実体/規則の片側追加・抽出空振り・除外規則の効き）で実測する（Issue #513）。
    "$SCRIPT_DIR/docs-frontmatter-repo-selftest/verify.sh"
    # frontmatter の version が文書自身の Changelog 節の最大版エントリ（### [x.y.z]）
    # と一致することの検査（Issue #884）。docs-frontmatter-repo は構造（節の有無）
    # まで、roadmap-release-facts は ROADMAP のリリース表専用。**PLAYBOOK.md は
    # 対象外** — ACE 側ゲート（live-ace-gates が回す sync-playbook-frontmatter.ts
    # --check。先頭エントリ一致・最大版なしの別仕様）が検査するため、判定条件の
    # 異なる検査を同一文書へ重ねない。本 suite が埋める
    # のは PLAYBOOK.md 以外の docs 文書。対象は実体から導出（Frontmatter +
    # Changelog 節を持つ docs/**/*.md）。docs/ を持たない checkout では丸ごと ○ skip。
    "$SCRIPT_DIR/docs-version-changelog/verify.sh"
    # 上の gate の検出力を、実 docs/ を写した隔離 fixture への変異（frontmatter のみ
    # bump / エントリのみ追加 / version 欠落・重複・不正形式 / エントリ 0 件 / 不正
    # 見出し / FM 未閉鎖 / 読み取り失敗 / 対象 0 件）と正例（フェンス・コメント内の
    # 偽見出し無視 / 昇順 Changelog / PLAYBOOK 除外）で実測する（Issue #884）。
    "$SCRIPT_DIR/docs-version-changelog-selftest/verify.sh"
    # docs/ に手書きした件数・閾値と実体のドリフト検査。期待値はすべて実体から導出し、
    # 正準表現に 1 件も一致しなければ赤（抽出の空振りを緑にしない。Issue `#519`）。
    "$SCRIPT_DIR/docs-fact-drift/verify.sh"
    # docs/ のリリース表と CHANGELOG 実体の照合。docs-fact-drift は数値 claim 専用で
    # 版番号を見ないため、版・日付の乖離と「いまここ」を指す現在値マーカー（腐る書き方）
    # をこちらで弾く（Issue #841）。
    "$SCRIPT_DIR/roadmap-release-facts/verify.sh"
    # 上の gate の検出力を、隔離 fixture への変異（日付ズレ・不在版・マーカー混入・
    # 書式変更による抽出空振り・CHANGELOG 欠落）で実測する（Issue #841）。
    "$SCRIPT_DIR/roadmap-release-facts-selftest/verify.sh"
    # アダプタが CLI へ渡す argv の実測。一時ディレクトリと stub CLI を使うが
    # 実 CLI・ネットワーク・課金は伴わない（〜2 秒）。静的検査の後、ネットワーク
    # 検査の前に置く。
    "$SCRIPT_DIR/adapter-model-args/verify.sh"
    # アダプタが渡す sandbox 値が、その CLI が実際に受け付ける値かの契約検査
    # （Issue #403）。同じ argv 実測のクラスなので adapter-model-args の直後。
    # 層 1 は stub CLI。層 2 は help / sandbox / exec の各 probe を含む。
    # 呼出の内容と成立条件は suite README を参照。CLI 不在は照合ごとに skip。
    "$SCRIPT_DIR/adapter-sandbox-contract/verify.sh"
    # 対の selftest は実 suite の入口を隔離 Git fixture と偽 CLI で検証する。
    "$SCRIPT_DIR/adapter-sandbox-contract-selftest/verify.sh"
    # 同梱レビューラッパー（シム）の契約（Issue #406）: AI CLI を直接起動しない
    # こと（stdin の罠を構造的に持たないこと）と、オプション・env を黙って捨てない
    # こと、setup による配置が冪等であることを固定する。stub オーケストレータのみで
    # 完結し、実 CLI・ネットワーク・課金は伴わない（〜2 秒）。
    "$SCRIPT_DIR/review-wrapper-shim/verify.sh"
    # 主+副レビュワーの解決・保存・縮退。一時ディレクトリと git リポジトリを使うが
    # 実 CLI・ネットワーク・課金は伴わない。設定の保存先は XDG_CONFIG_HOME を
    # 一時ディレクトリへ向けて隔離するので、利用者の実設定には触れない。
    "$SCRIPT_DIR/reviewer-pair/verify.sh"
    # 実行環境分離ライブラリの検出力を、現consumer 9 suiteの名簿照合と隔離copyへの
    # mutation（run_isolated除去 / センチネル部分欠落 / probe内unset / シム素起動）で
    # 常設する（Issue #439）。一時領域のみ使い、実CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/adapter-env-isolation-selftest/verify.sh"
    # fixture リポジトリの隔離初期化（tests/lib/git-fixture.sh）の回帰（Issue #1348 / #1368）:
    # GIT_DIR export 下や .git 不在の fixture で identity が呼び出し元の .git/config へ
    # 漏れないこと（fail-closed）と、user.name / user.email の設定が隔離ヘルパー
    # 経由であること（直書きは allowlist 以外拒否）。一時領域のみ使い、実 CLI・ネットワーク・課金は伴わない（〜1 秒）。
    "$SCRIPT_DIR/git-fixture-isolation/verify.sh"
    # 公開リポジトリへの実ネットワーク到達を試みる suite（接続不可のみ丸ごと
    # ○ skip、それ以外は fail）。静的検査より後、破壊的操作を伴う
    # merge-cleanup より前に置く。他の suite を network-dependent 化する場合も
    # この位置関係（静的 → ネットワーク → 破壊的操作 → 低速）を保つこと。
    # footer の比較リンクの実タグ追従（Issue #161）と、最新版節の path-like マーカーが
    # compare 範囲で実際に追加・変更されたかの限定検査（Issue #332 / ADR-020）を
    # 1 本にまとめた suite（Issue #1021 で changelog-links + changelog-attribution を統合）。
    # ネットワーク到達の判定は suite 内 1 箇所で、接続不可のみ丸ごと ○ skip。
    "$SCRIPT_DIR/changelog-public-tags/verify.sh"
    # 上の回帰検証（ローカル bare リポジトリ fixture のみ使用、実ネットワークには
    # 触らない）。本体の直後に置く。
    "$SCRIPT_DIR/changelog-public-tags-selftest/verify.sh"
    # 更新通知フック（hooks/check-update.sh）の回帰検証。ローカル bare リポジトリ
    # fixture のみ使用し、実ネットワークには触らない。
    "$SCRIPT_DIR/update-check/verify.sh"
    # GitHub / ローカル登録 / Desktop の3層検査。実ネットワークを使わない。
    "$SCRIPT_DIR/plugin-version-check/verify.sh"
    # スキル実体ドリフト検査（hooks/check-skill-drift.sh、Issue #656）。
    # リポジトリ skills/ とインストール実体の集合差分・ユニーク version 併存・検出不能
    # ・一致時無音（同一 version の cache+marketplace 含む）を fixture で固定し、
    # 差分検出を落とす変異と併存列挙を 1 件に潰す変異の検出力も同じ suite で実測する。
    # 実 ~/.claude には触れない。
    "$SCRIPT_DIR/skill-drift-check/verify.sh"
    # 共通入口 AGENTS.md 検査・CLAUDE.md 隠蔽検出フック（hooks/check-agents-md.sh、
    # ADR-099）。実 ~/.claude に触れず fixture で不在・隠蔽・互換ブリッジ・
    # L4 スキップ・ASDD hooks=false・変異対照を検証する。
    "$SCRIPT_DIR/check-agents-md/verify.sh"
    # SSOT リポジトリの .claude/settings.json にある hook 起動コマンドのパス解決
    # （Issue #273）。settings.json が無いチェックアウト（公開リポジトリ等）では
    # ○ skip。一時ディレクトリ + stub hook のみ（〜2 秒）。
    "$SCRIPT_DIR/claude-hooks-path/verify.sh"
    # クラウド環境セットアップ: scripts/setup-cloud-env.sh の「導入不能でも
    # exit 0 / 1 行報告 / --dry-run は導入を実行しない」契約、tests/lib/utf8-locale.sh の
    # UTF-8 ロケール固定（run-all.sh / docs-gates / docs-gates-runtime / plugin-root-contract の入口）、
    # scripts/probe-env-capabilities.sh のロケール行。apt-get / npm / curl は stub、gh の
    # 不在は絞った PATH で作る。root scripts/ を持たない配布先 checkout では ○ skip。
    "$SCRIPT_DIR/cloud-env-setup/verify.sh"
    "$SCRIPT_DIR/security-runbooks/verify.sh"
    # 日本語の完全一致・集合演算は呼び出し単位でバイト照合する（Issue `#2240`）。
    "$SCRIPT_DIR/locale-comparison/verify.sh"
    # 公開リポジトリの Dependabot 健全性検知（Issue #472）。依存グラフ無効の再発と
    # 実在しない manifest パスに紐づく幽霊 alert を分けて捕捉する。検知スクリプト／
    # hook が無いチェックアウト（公開リポジトリ等）では ○ skip。gh はスタブへ
    # 差し替えるため実ネットワークには触らない。
    "$SCRIPT_DIR/public-dependabot-health/verify.sh"
    # 公開対象の禁止パターン検査（Issue #476）。同期スクリプトの --check-only
    # を使い、パターン配列は同期スクリプト側のまま再利用する。スクリプトや
    # 公開対象ディレクトリが無い checkout（公開リポジトリ等）では ○ skip。
    "$SCRIPT_DIR/sync-forbidden-patterns/verify.sh"
    # sync-dev-toolkit SKILL の「記録 SHA = 同期内容」契約の静的検査（Issue #634）。
    # skip の鍵は sync スクリプトの存在（sync-forbidden-patterns と同じ判定軸）:
    # 公開 checkout（スクリプト不在）は ○ skip、SSOT なのに SKILL 不在は red。
    # read-only・外部コマンド不要（〜1 秒）。sync 系ゲートの並びに置く。
    "$SCRIPT_DIR/sync-sha-contract/verify.sh"
    # 部分 skip の書式と、捕捉した子の skip 行の中継。
    "$SCRIPT_DIR/skip-line-contract/verify.sh"
    # 停止文の共通形（末尾 3 行: 止めた層 / 止めた規則 / 次の一手）の lib・採用名簿・hook の deny（Issue `#2712`）。
    # skip 経路なし（jq は必須ツール）。read-only・外部ネットワークなし（〜数秒）。
    "$SCRIPT_DIR/stop-block-contract/verify.sh"
    # L4 宣言（SKIP / ACK）の名簿 scripts/lib/l4-declarations.tsv と、呼び出しの鍵・第 2 引数（retired-stop）、
    # PUBLIC-SURFACE 4-3、oss README の鍵の表、配布実行物の ACK の型、撤去した旧名の書き戻し、試験の隔離の既定の
    # unset、共通関数の終了コードと子プロセスを起こさないこと（ADR-087 / `#2735`）。skip 経路なし（jq / git は必須）。
    # selftest は合成 root への変異注入で各検査の検出力を測る（高速モードでは除外）。
    "$SCRIPT_DIR/l4-declarations/verify.sh"
    "$SCRIPT_DIR/l4-declarations-selftest/verify.sh"
    # 毎 sync リリース運用ゲート scripts/check-release-required.sh の検出力実測
    # （Issue #552）。live 状態は検査しない — 「実変更 + [Unreleased] 非空 + version
    # 据え置き」は開発中の PR では正常で、live 検査を常時ゲートに入れると通常開発が
    # 恒常的に赤くなる。疑似 SSOT + 疑似公開 clone の fixture のみ使い、実 CLI・
    # ネットワーク・課金は伴わない（〜3 秒）。同じ sync 系スクリプトを扱う
    # sync-forbidden-patterns の直後に置く。スクリプト不在の checkout・jq 不在・
    # 一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/release-required-selftest/verify.sh"
    # 公開側の週次 CI（weekly-public-run-all.yml）の健全性判定 scripts/check-weekly-run-all-health.sh と、
    # 開発元の週 1 回の通しの赤で公開を止める判定 scripts/check-weekly-full-gate.sh（ADR-106）の
    # 挙動検査（ADR-045 / ADR-086）。cron 生存と成功実績の分離・既定ブランチ上の
    # workflow_dispatch 成功の受理と非受理の境界・三値の exit 契約・緩和の逃げ道が無いこと
    # （負テスト）を、PATH 差し替えのモック gh で実測する。公開同期の report 段が読む判定の
    # 検査なので、同じ公開同期の契約を見る sync-sha-contract / release-required-selftest の
    # 並びに置く。実ネットワーク・実 CLI は伴わない（〜20 秒）。スクリプト不在の checkout・
    # jq 不在・一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/weekly-health-contract/verify.sh"
    # 開発元の scripts/tests/ にある node テスト 3 本（ff-work-toolkit の配布物・ff-privacy-check の
    # 公開同期の契約・両プラグインのリリーススクリプト）を node --test --test-reporter=spec で回す
    # （ADR-086。手動起動になった週次ワークフローの独立 step から移した）。3 本の欠落・node 不在・
    # test() が 0 件のファイル・1 件の失敗はどれも赤で、skip 経路は持たない。SSOT 専用なので
    # 公開側の週次は EXCLUDED_SSOT_SUITES で外す。単独で約 45 秒。
    "$SCRIPT_DIR/scripts-node-tests/verify.sh"
    "$SCRIPT_DIR/merge-cleanup/verify.sh"
    # PR 番号なしのローカルブランチ・worktree 棚卸し・整理（既定 dry-run / --apply 明示時のみ削除）。
    "$SCRIPT_DIR/sweep-merged-branches/verify.sh"
    # 既存の孤児トランスクリプト sweep（実 ~/.claude は触らず隔離 tmp のみ）。
    # merge-cleanup の Step 5.5 と同じアーカイブ思想の別口。直後に置く。
    "$SCRIPT_DIR/sweep-orphan-transcripts/verify.sh"
    # perspective フィルタの dry-run 契約。stub CLI の存在確認だけで完結し、
    # 実 CLI・ネットワーク・課金を伴わない。
    "$SCRIPT_DIR/multi-agent-plan/verify.sh"
    # 同一入力の成功済み観点を内容hash付きで再利用し、未完了だけを再実行する
    # --resume 契約（Issue #586）。9観点中8成功・1失敗、HEAD/設定/観点定義/集合変更、
    # 破損キャッシュ、統合レポートのreused/executedを逐次stub CLIで実測する。
    "$SCRIPT_DIR/multi-agent-resume/verify.sh"
    # Issue の AC / DoD を各観点へ渡す。明示 --description とは出どころを分けて併せ、空の説明文では
    # 取得せず、同じ HEAD の再開では取得し直さない。stub gh / CLI だけで完結する。
    "$SCRIPT_DIR/review-ac-context/verify.sh"
    # 前回実行の観点ファイルが「今回の結果」として読まれないことの実挙動検査
    # （Issue #537 / #654）。プラン外 × orchestrator 自筆の結果を <cli>/previous/ へ
    # 退避し、利用者の .md・プラン外 CLI・非 .md・サブディレクトリには触れず名指しだけ
    # する、previous/ の symlink は追わずリンクを消す、<cli> が自分以外を指す symlink
    # （出力先の内外どちらでも）なら**何も書かず消さずに**中断する、を stub CLI の
    # 実走で固定する（部分 / 完全 resume の再利用分を自分で退避しないことを含む。
    # 一時 git リポジトリ + stub CLI で 9 回実走、単独で〜30 秒）。
    # resume と同じ「前回実行との関係」を扱うので直後に置く。
    # 環境都合で skip すると退避の検出力が丸ごと消えるため REQUIRED_SUITES に載せる。
    "$SCRIPT_DIR/multi-agent-stale-outputs/verify.sh"
    # build_prompt の実行境界（再帰防止ガード）の回帰検査（Issue #263）。一時 git
    # リポジトリ + stub CLI（〜3 秒）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/adapter-prompt-guard/verify.sh"
    # diff が実寸の ARG_MAX を超えても 4 アダプタが完走することの実測（Issue #1148 /
    # 公開 feel-flow/ff-dev-toolkit#55）。adapter-prompt-guard の受け渡し形検査は
    # 240KB fixture なので、報告された再現条件（ARG_MAX 超え）自体は跨がない。
    # 一時 git リポジトリ + stub CLI（〜3 秒）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/adapter-argv-limit/verify.sh"
    # 呼び出し側のロケールに依存せずプロンプトが valid UTF-8 で CLI へ届くこと、
    # 不正な UTF-8 は CLI 起動前に fail-loud で止まること、再実行案内の引用が
    # ロケール非依存であることの回帰検査。一時 git リポジトリ + stub CLI（〜5 秒）。
    # 実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/adapter-prompt-utf8/verify.sh"
    # auth / billing で落ちた CLI の残タスクを同一実行内でスキップする契約
    # （Issue #1143）。逐次ワーカー経路・--sequential 経路・fail-open の陰性対照を
    # stub CLI の起動回数で実測する。一時 git リポジトリ + stub CLI（〜10 秒）。
    # 実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-skip-poisoned-cli/verify.sh"
    # 起動前のレーン確認（モデルを起動しない利用枠・認証の取得）と、同じレビュー入力の --resume の中での
    # 利用不可の記憶（Issue `#2044`）。codex / claude / grok を副担当にした 3 通りと陰性対照を stub CLI の
    # 起動回数で実測する。一時 git リポジトリ + stub CLI（〜2 分）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-lane-precheck/verify.sh"
    # 停止理由の候補（stderr を 4KB へ切り詰める前に拾う。Issue `#2140`）を 3 アダプタで実走して、
    # 結果ファイル先頭と統合レポートの未完了の観点への表示、偽のエラー行・偽メタ情報の境界、
    # 制御の分類へ流れないことを見る。一時 git リポジトリ + stub CLI（〜1 分）。実 CLI・課金は伴わない。
    "$SCRIPT_DIR/stop-reason-evidence/verify.sh"
    # claude-code レーンを CLI spawn ではなくホストのセッション内エージェントで走らせる
    # 選択肢。CLI 起動回数 0・handoff の stdout 契約・委譲待ちの終了コード 3・
    # レポートの DELEGATED / INCOMPLETE・書き戻しの受理と拒否（別入力 / 本文不成立）・
    # 既定の挙動が変わっていないことを stub CLI の起動回数で実測する。
    # 一時 git リポジトリ + stub CLI（〜20 秒）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-host-delegation/verify.sh"
    "$SCRIPT_DIR/native-self-review-docs/verify.sh"
    # レビュー本文を含まない捕捉結果の fail-loud 契約（Issue #893）: 受理条件
    # （正は scripts/adapters/adapter-common.sh の review_body_present ヘッダ —
    # ここに列挙を複製しない）の両方向 + アダプタ実走での INCOMPLETE 降格 +
    # 4 アダプタへのゲート常在の静的 pin + build_prompt の集約指示と perspective
    # 出力契約の一本化検査（review 限定）。
    # 併せて**成果物書き込みの fail-loud 契約**もここが唯一の持ち場になった:
    # write_output の rc（書き込み失敗・完成バイト数の不一致・rename 失敗・宛先が
    # ディレクトリ・publish 後の存在確認）、一時ファイル + rename による publish と
    # 一時ファイル名の予測不能性、委譲経路の書き込み失敗が出力先を名指しすること、
    # orchestrator が 125 を「CLI ではなくこちら側の失敗」として分類すること
    # （並列・逐次の両回収経路）、4 アダプタの `|| fail_output_write` 行順 pin。
    # 一時 git リポジトリ + stub CLI + orchestrator 2 回（〜15 秒）。
    # 実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/review-capture-fail-loud/verify.sh"
    # 受理ゲートと集約 Critical 検出の積集合契約（Issue #908）: 同じ入力表を
    # 両側の公開入口（review_body_present / critical_findings_present — どちらも
    # adapter-common.sh の共有パーサー _ff_severity_scan へ委譲）に流し、
    # 「受理される全形式の Critical 指摘行で検出が発火する」を行ごとに固定 +
    # 委譲の静的 pin。一時領域のみ（〜2 秒）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/severity-parser-intersection/verify.sh"
    # レビュー finding の型付き判定行（`- verdict: ...` / `- verdict: none`）の文法と
    # パーサ: 受理は「型付き or 散文」の二重、Critical 検出は型付き優先、欠落・値域外は
    # 名指しの診断つきで不採用、フェンス内は引用として無視。3 つの公開入口
    # （review_body_present / critical_findings_present / typed_verdicts_extract）を
    # 通す。一時領域のみ（〜3 秒）。一時領域を作れなければ skip せず赤。
    # 実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/typed-verdict-parser/verify.sh"
    # レビュー指摘の差分スコープ契約（Issue #556）: 全 review perspective のスコープ
    # 言及 + build_prompt(review) の [OUT-OF-DIFF] ラベル契約。一時 git リポジトリのみ
    # （〜2 秒）。実 CLI・ネットワーク・課金は伴わない。一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/review-diff-scope/verify.sh"
    # base ブランチ解決の鮮度契約: ローカル base が remote-tracking ref の真の祖先
    # （= pull し忘れ）なら origin 側を採り、一致・先行・分岐ではローカルを維持する。
    # bare origin + clone の一時 git リポジトリのみ（〜2 秒）。実 CLI・ネットワーク・
    # 課金は伴わない。一時領域不可なら丸ごと ○ skip。
    "$SCRIPT_DIR/adapter-base-ref-freshness/verify.sh"
    # レビュー観点テンプレートの重大度スコープ契約（Issue #713 / #714）: 9 観点すべての
    # Severity Classification に「diff が導入または悪化させた」配置規則ブロックが同一
    # 本文で存在すること + test-analysis の Important 限定と Output Template の整合。
    # build_prompt は perspective を 1 本しか読まないため規則は各ファイル持ちで、drift を
    # この suite が縛る。純粋な静的検査で一時領域も git も要らず、skip 経路を持たない。
    "$SCRIPT_DIR/review-severity-scope/verify.sh"
    # push の前に秘密情報を止める検査（scripts/secret-scan.sh。Issue `#3432`）。gitleaks は代役を使う。
    "$SCRIPT_DIR/secret-scan/verify.sh"
    # レビュー実行中の作業ツリー凍結の契約（Issue #818）: オーケストレータ（親）が
    # 読解中のツリーを書き換えない規定を、git-workflow.md ステップ6 の節スコープと
    # 消費側 2 文書で固定する。機械検査の無いホストのサブエージェント経路では手順書の
    # 文言だけが防御になるため、文言の消失を回帰として扱う。純粋な静的検査で一時領域も
    # git も要らず、skip 経路を持たない（部分 skip をマーカーで出さないため独立 suite）。
    "$SCRIPT_DIR/review-freeze-contract/verify.sh"
    # toolkit 変更 PR でレビュー基盤が旧実装（インストール済み実体から読み込んだ場合）で
    # 動く制約の明示と、worktree 実装への切替オプトを実装しない設計判断
    # （Issue #915 / ADR-043）: multi-review/SKILL.md の制約・担保（変更対象に対応する
    # suite の worktree 実走）の文言針 + ADR-043 決定文との相互照合 + scripts/ に
    # オプトのフラグ（use[-_]worktree[-_]scripts 族）が現れない実体 pin。純粋な静的
    # 検査で一時領域も git も要らず、suite-level の skip 経路を持たない（repository
    # docs/ の無い配布先 checkout では ADR 照合だけをインデント付き部分 skip にする）。
    "$SCRIPT_DIR/review-worktree-scripts-decision/verify.sh"
    # 長時間タスク委譲のこまめコミット契約（Issue #913）: 正本
    # multi-cli-agent-orchestration.md の契約節（こまめ commit + push・フェーズ分割・
    # ストール再開時のコミット確認）を節スコープで固定し、消費側 multi-implement の
    # 参照リンクも見る。文言だけが防御の文書契約なので、消失を回帰として扱う。
    # 純粋な静的検査で一時領域も git も要らず、skip 経路を持たない。
    "$SCRIPT_DIR/long-task-commit-contract/verify.sh"
    # Markdown 文字列パッチ規律の「正本 1 本 + 参照 N 本」（Issue `#1753`）: 正本
    # docs-template/05-operations/deployment/markdown-patch-discipline.md の 3 節の実在と、
    # 本文パッチを行う 6 スキルがフェンス外で同一リテラルの参照を持つことを固定する。
    # 規律本文がスキル側へ書き戻される逆方向（正本が 2 本目に増える）も赤にする。
    # 純粋な静的検査で一時領域も git も要らず、skip 経路を持たない。
    "$SCRIPT_DIR/markdown-patch-discipline-refs/verify.sh"
    # worktree 委譲の依存プリフライト契約（Issue #1444）: 正本
    # multi-cli-agent-orchestration.md の契約節（委譲プロンプトへの常置・コマンドを実値で
    # 書く・対象はゲートを回す委譲すべて・lockfile 変更時の入れ直し）を節スコープで固定し、
    # 消費側 multi-implement / 配布 git-workflow の参照と、貼り付け定型文がコマンドの実値を
    # 保っていること（リンクへ退化していないこと）も見る。文言だけが防御の文書契約。
    # 純粋な静的検査で一時領域も git も要らず、skip 経路を持たない。
    "$SCRIPT_DIR/worktree-preflight-contract/verify.sh"
    # 委譲先の完了後に残る background 子プロセスの回収契約: 正本
    # multi-cli-agent-orchestration.md の契約節（完了報告を受けたら確認・探し方は内容では
    # なく経過時間・待機ループに限定しない・子孫ごと段階的に回収・稼働中の子は落とさない）を
    # 節スコープで固定し、検出コマンドの 4 要素（経過時間 / ps でホスト PID / marker /
    # 自分自身の除外）を個別に見る。どれか 1 つが消えると「動くが効かない」状態になるため。
    # フェンス内のコマンドは bash -n まで掛ける（読者が貼って初めて壊れに気付く形を避ける）。
    # 文言だけが防御の文書契約。純粋な静的検査で一時領域も git も要らず、skip 経路を持たない。
    "$SCRIPT_DIR/background-child-reclaim-contract/verify.sh"
    # flat-rate CLI への観点集中の制御（Issue #251、#783 で free-tier から付替）: プラン警告 + minimize_cost 限定の
    # 同一 CLI 内逐次化 + standard の並列維持 + 途中失敗の継続。一時 git リポジトリ +
    # stub CLI で orchestrator を 4 回実走（単独実測 約 20 秒。詳細は suite README。
    # standard の逐次化変異は期限付きバリアで検出）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-serialization/verify.sh"
    # レーン起動前の負荷判定（Issue `#1810`）と --perspective のカンマ区切り（Issue `#1833`）:
    # 正本の規定行を節スコープで固定し、load average を注入値で与えて閾値超 → 逐次 /
    # 閾値以下 → 無出力で並列 / 係数 0・不正・1 タスク・実測不能の各分岐を stub CLI で実走する。
    # 負荷判定の呼び出しとカンマ分割を外す変異の検出も同じ実行内で実測する（単独 約 12 秒）。
    "$SCRIPT_DIR/multi-agent-load-gate/verify.sh"
    # 実行中にレビュー対象（HEAD / ブランチ / 作業ツリー）が動いたときに結果を黙って
    # 返さないこと（公開 Issue #11）。diff の固定と前後のリビジョン検証を、一時 git
    # リポジトリ + stub CLI で実走して確かめる。ミューテーション 5 件つき（詳細は
    # suite README）。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-revision-guard/verify.sh"
    "$SCRIPT_DIR/review-evidence/verify.sh"
    # リビジョンガードのツリー変化判定パス除外（Issue #747）: FF_MULTI_AGENT_IGNORE_PATHS
    # と既定 .superpowers/** の除外が効くこと・除外の外は従来どおり破棄すること・
    # 空/空白パターンの fail-closed。一時 git リポジトリ + stub CLI で実走し、
    # ミューテーション 2 件つき。実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-ignore-paths/verify.sh"
    # review タスク起動時の「完了まで worktree を触らない」バナー: 並列でも
    # --sequential でもタスク実行前に 1 回だけ・起動時 HEAD の short-sha 付きで
    # stderr へ出ること（stdout には出ないこと）、explore では出ないこと。一時 git
    # リポジトリ + stub CLI で実走し、ミューテーション 1 件つき。実 CLI・ネット
    # ワーク・課金は伴わない。破棄ロジック自体は multi-agent-revision-guard の
    # 担当で、ここでは触れない。
    "$SCRIPT_DIR/multi-agent-review-banner/verify.sh"
    # multi-agent.sh の分割の契約（ADR-075）: 入口の MULTI_AGENT_PARTS と scripts/lib/multi-agent-*.sh の
    # 一致・各ファイル 1200 行以下・構成ファイルの形・読めない構成ファイルで CLI 起動前に rc=2 で
    # 止まること（写しで実測）・registry の境界外検査が構成ファイルにも掛かること。stub CLI だけで、
    # 実 CLI・ネットワーク・課金は伴わない。
    "$SCRIPT_DIR/multi-agent-parts/verify.sh"
    # 同梱 MCP サーバーの実検査 4 本。node_modules が無い環境ではいずれも ○ skip
    # （型検査の 2 本は node が PATH に無い環境でも ○ skip。tsc の shebang が node を
    # 要求するため、環境都合の失敗を型エラーと混ぜないための分岐）。
    # dist-gate（フレッシュビルド比較 + stdio-only 不変条件、〜1 秒）を先に、
    # vitest（実プロセス起動を含む全テスト、〜5 秒）を後に置く — dist が stale
    # なら先に dist-gate が名指しし、vitest の「stale な dist で green」を防ぐ。
    # dist_state / tree_state の共通 fail-closed 実装を mutation で、2 本の dist_state
    # wrapper の byte 一致を静的比較で常設検証する（Issue #386、〜1 秒）。
    "$SCRIPT_DIR/mcp-state-selftest/verify.sh"
    "$SCRIPT_DIR/mcp-dist-gate/verify.sh"
    # 型検査（Issue #360）。vitest も esbuild build も transpile のみで型を見ないため、
    # 型エラーは下の mcp-vitest では検出できない。vitest より前に置くのは
    # mcp-dist-gate → mcp-vitest と同じ理由 — 型が壊れているファイルのテストが偶然
    # 通った状態を「緑」として報告させないため。install 済みで tsc だけ無い場合は
    # fail-closed（単体で〜1 秒）。
    "$SCRIPT_DIR/mcp-typecheck/verify.sh"
    # 上の gate の検出力を隔離クローンへの mutation で実測する（単体で〜5 秒。tsc の
    # lib 解析が cold の初回はさらに伸びる。数字を更新するときは実測してから直すこと）。
    # node_modules は symlink で借りるだけで、実物への書き込みは行わない。検査対象の
    # 直後に置くことを優先し、安価な順の例外として扱う。
    "$SCRIPT_DIR/mcp-typecheck-selftest/verify.sh"
    "$SCRIPT_DIR/mcp-vitest/verify.sh"
    # docs 走査マスクの awk 版（tests/lib/docs-scan.sh）と TS 版（mcp/src/utils.ts）の
    # 出力を共有 fixture で機械照合する（Issue #528）。TS 側は mcp/node_modules の
    # esbuild で一時領域へ束ねて走らせるため、同じ依存を借りる mcp 系の並びに置く。
    # node / node_modules / 一時領域が無ければ ○ skip（単体で〜1 秒）。
    "$SCRIPT_DIR/docs-scan-mirror/verify.sh"
    # docs-template/scripts/ace の型検査（Issue #358）。vitest は esbuild の transpile
    # のみで型を見ないため、型エラーは下の ace-scripts-vitest では検出できない。
    # vitest より前に置くのは mcp-dist-gate → mcp-vitest と同じ理由 — 型が壊れている
    # ファイルのテストが偶然通った状態を「緑」として報告させないため。
    # node_modules 不在なら ○ skip、install 済みで tsc だけ無い場合は fail-closed。
    "$SCRIPT_DIR/ace-scripts-typecheck/verify.sh"
    # 上の gate の検出力を隔離クローンへの mutation で実測する（単体で〜9 秒。tsc の lib
    # 解析が cold の初回はさらに伸びる。数字を更新するときは実測してから直すこと）。
    # node_modules は symlink で借りるだけで、実物への書き込みは行わない。検査対象の
    # 直後に置くことを優先し、安価な順の例外として扱う。
    # skip 条件は上の gate と同じ node_modules 不在に加えて perl 不在・一時領域不可
    # （tsc だけ無い場合はこちらも fail-closed）。
    "$SCRIPT_DIR/ace-scripts-typecheck-selftest/verify.sh"
    # ace-refine 契約のうち、同梱シードの旧形式 0 件は
    # check-entry-format の機械可読 CLI へ委譲する（Issue #336）。
    # mcp/node_modules の esbuild を借りるため、同じ依存を使う typecheck / vitest 群に置く。
    "$SCRIPT_DIR/ace-refine/verify.sh"
    # repository root の live docs/08-knowledge に形式・frontmatter の 2 ゲートを適用する。
    # live docs 不在は適用外として ○ skip、存在するのに依存や入力が欠ける場合は fail-closed。
    # 直後の selftest は隔離 fixture への旧形式 / count drift mutation と不在境界を実測する。
    "$SCRIPT_DIR/live-ace-gates/verify.sh"
    "$SCRIPT_DIR/live-ace-gates-selftest/verify.sh"
    # docs-template/scripts/ace の vitest（Playbook 集計スクリプト群 + refine 候補算出）。
    # vitest 本体は mcp/node_modules を再利用するため mcp 系 suite より後に置く
    # （上の型検査 2 本と ace-refine も同じ node_modules を借りるので、この 4 本が同じ並びに入る）。
    "$SCRIPT_DIR/ace-scripts-vitest/verify.sh"
    # 同梱ゲートの runner 解決層（scripts/ace-run-ts.sh）の挙動検査（Issue #879）。
    # bash と一時領域だけで完結し、npx・ネットワークに依存しない。下の
    # ace-curate-fallback-exec と分けてあるのは、あちらの tsx 取得失敗で丸ごと skip
    # されると「runner が無い環境で fail-closed するか」がその環境でだけ消えるため。
    "$SCRIPT_DIR/ace-run-ts/verify.sh"
    # /ace-curate 4-f の未導入 fallback を、scripts/ace/ を持たない一時プロジェクトで
    # 実際に走らせる挙動検査（Issue #614）。SKILL.md が案内する `npx --yes tsx <同梱パス>`
    # をそのまま使うため tsx の取得（初回のみネットワーク。以降は npm cache）に依存し、
    # 4 回の npx 起動で単体〜20 秒かかる。node / npx / 一時領域が無い、または tsx を
    # 解決できない環境では丸ごと ○ skip する。
    "$SCRIPT_DIR/ace-curate-fallback-exec/verify.sh"
    # ff-media-toolkit プラグインの suite（plugins/ff-media-toolkit/tests/run-all.sh）を
    # ラッパー経由で回す（ff-media-toolkit 導入時に追加）。node 20 以上が無い環境では丸ごと ○ skip。
    "$SCRIPT_DIR/ff-media-toolkit/verify.sh"
    # suite ごとの時間予算（Issue `#3005`）。基線の形式・merge-base からの引き上げの検出と、
    # 判定 CLI（tests/time-budget/budget.sh）・本ランナーへの配線を fixture で検査する。
    "$SCRIPT_DIR/time-budget/verify.sh"
    # 部分ゲートの選択 CLI（tests/changed-select/select.sh。Issue `#3006`）の導出・source の逆引き・
    # 依存の宣言の照合を fixture で検査し、実体の宣言が照合を通ることを確かめる。
    "$SCRIPT_DIR/changed-select/verify.sh"
    # 公開リポジトリ単体の checkout を合成して公開 suite セットを回す（ADR-068）。
    # 全件ゲートと同規模（macOS 実測で単体約 19 分・全件ゲート内の並列実行で約 36 分）なので run-all からは
    # 常に ○ skip し、公開同期の直前に scripts/release-dev-toolkit.sh の gate 段が FF_RUN_PUBLIC_LAYOUT=1 で明示起動する。
    "$SCRIPT_DIR/public-layout/verify.sh"
  )
fi

# ── 環境都合で消えてはいけない suite の名簿 ──────────────────────────────────
# skip 契約（部分 skip 禁止・行頭 ○ skip・ランナーは pass と別に数える）は正しいが、
# **強制する主体が居ない**。このリポジトリに CI は無く、run-all.sh が非 0 になるのは
# 「pass が 0 件」のときだけなので、yq や node_modules が無いマシンでは該当 suite が
# 丸ごと skip され、それでも全体は緑になる（実測。Issue #274 / #372）。
#
# ここは **fail-closed を既定**にする。「環境都合の skip を許容する」という既存の
# 設計思想とは正面から衝突するが、衝突しているのは *許容するかどうか* ではなく
# *誰が許容を宣言するか*。黙って消えるのをやめ、**環境側が明示的に宣言**する形にする。
#
# 回せない環境では、理由を添えて明示的に外す:
#   FF_RUN_ALL_ALLOW_SKIP="markdownlint markdownlint-selftest" bash tests/run-all.sh
#   FF_RUN_ALL_ALLOW_SKIP=all   # 全部許す（旧来の挙動。1 行の警告つき）
# **対の本体 suite を持つ `-selftest` をここへ載せても、既定（高速モード）では
# fail-closed 保護は働かない**（ADR-034）。除外された suite は SKIPPED に現れず、下の
# 必須 skip 判定は SKIPPED だけを走査するため。保護が効くのは全件実行（FF_RUN_ALL_FULL=1）
# のときだけで、既定実行では「除外した selftest のうち何件が必須名簿掲載か」をサマリーが
# 名指しする（意図した除外であることは変わらないが、重みが読めるようにする）。
REQUIRED_SUITES=(
  # commit 前の対の実行・失敗判定を消さない。SKIP 文字列は負例 fixture 内のみ。
  precommit-selftest-pairs
  run-all-startup-load
  # Consumer ready の証跡束縛を検証する唯一の suite。
  review-evidence
  # 説明文の有無によらず、レビューが Issue の受け入れ条件を自動投入する契約。
  # 一時領域不足で skip すると、その検出力が黙って消える。
  review-ac-context
  # 秘密情報の検査（Issue `#3432`）を振る舞いで検証する唯一の suite。skip すると、検査が緑へ倒れても気づけない。
  secret-scan
  # 緩めた本文差分述語（チェックボックス + ff-effort ブロックだけを許可）の behavioral
  # 検証を持つ唯一の suite。jq 不在で丸ごと skip されると、安全ゲートが本当に
  # マーカー外の編集を弾くかを誰も見なくなる（Issue #1136）。
  effort-contract
  finish
  # Explicit raw-file consumers keep acquisition failures distinct from valid empty data.
  github-input-precheck
  github-input-knowledge
  github-input-release
  # root契約のnegative controlは一時領域を使う。skipすると旧版誤選択を拒否する
  # 検出力が丸ごと消えるため、明示許可なしのskipを認めない（Issue #838）。
  plugin-root-contract
  # 一時領域を使わない read-only の静的検査（依存: awk・grep・sed・dirname）で
  # skip 経路を持たないが、references 参照の実在は他のどの suite も見ておらず、
  # 将来 skip 経路が生えても黙って消えてはならない検出力なので名簿に載せて宣言する
  # （Issue #889）。
  skill-references-existence
  # 実行環境分離のselftestは、クリーン環境だと退行してもconsumerが緑になり得る。
  # 一時領域不足で検出力ごと消える場合は明示許可を要求する（Issue #439）。
  adapter-env-isolation-selftest
  # yq（Mike Farah v4）が要る。agent-config.yaml の構造検査（単一ドキュメント性・
  # 全 map 横断の重複キー）と「畳んだ対応表が復活していないこと」を見るのはこの suite
  # だけで、yq 不在で丸ごと skip すると代替する検査が無い（Issue #1227。旧
  # agent-config-mirror の掲載を引き継ぐ）。
  cli-registry-completeness
  # mcp/node_modules が無いと repository Markdown lint の検証イベントが消える（#295）
  markdownlint
  markdownlint-selftest
  # shellcheck（外部バイナリ）が要る。抑制ディレクティブの構文エラーは「そのファイルの
  # 静的検査が静かに止まる」形で、他のどの suite も見ていない。黙って skip すると
  # ゲートを入れた意味が丸ごと消えるので明示許可を要求する（Issue `#530`）。
  # 未導入環境では FF_RUN_ALL_ALLOW_SKIP="shellcheck shellcheck-part2" が要る（brew/apt で導入可）。
  shellcheck
  shellcheck-part2
  # mcp/node_modules が要る。型検査ゲート 2 系統ぶんがここに乗っている（#372）
  mcp-dist-gate
  mcp-vitest
  # node + mcp/node_modules が要る。awk 版 / TS 版のマスクが乖離していないことは
  # 他のどの suite も見ておらず、skip すると「2 回起きた片側ドリフト」の検出力が
  # 丸ごと消える（Issue #528）
  docs-scan-mirror
  mcp-typecheck
  mcp-typecheck-selftest
  ace-scripts-typecheck
  ace-scripts-typecheck-selftest
  ace-refine
  # live docs 不在は正当な適用外なので本体は必須にしない。検出力 selftest は代替がなく、
  # 環境都合で消える場合に明示許可を要求する（Issue #441）。
  live-ace-gates-selftest
  # mktemp fixture が要る。収録スキル数ゲートの検出力 selftest は代替がなく、
  # 一時領域不足で消えると count-rot の検出力喪失が黙って通る（Issue #502）。
  skill-count-consistency-selftest
  # mktemp fixture が要る。列挙型 description の drift ゲートの検出力 selftest は
  # 代替がなく、一時領域不足で消えると「片側だけ更新した description」を緑で通す
  # 退行が黙って戻る（Issue #1004）。
  plugin-description-enumeration-selftest
  ace-scripts-vitest
  # node / npx / tsx 解決（初回はネットワーク）が要る。ace-curate-commit は案内パスの
  # 文字列と同梱スクリプトの実在までは見るが、**そのパスで実際に走って exit 0 になるか**を
  # 確かめるのはこの suite だけ。黙って消えると、スクリプトが壊れて未導入プロジェクトの
  # 必須ゲートが再び到達不能になっても緑のままになる（Issue #614）。
  ace-curate-fallback-exec
  # runner 解決層の検出力には代替が無い。一時領域不足で消えると、workspace 環境の
  # 到達不能・runner 不在の fail-closed・終了コード伝播が丸ごと無検査になる（Issue #879）。
  ace-run-ts
  # ミラー検出器・tree-state helper・runner 自身の検出力にも代替がない。
  ace-scripts-mirror-selftest
  mcp-state-selftest
  run-all
  repository-test-contracts
  # 一時領域が無いと、以下が単独で守る実行時契約が丸ごと消える。単体 suite は
  # 環境都合を ○ skip として区別するが、run-all では明示許可なしの skip を通さない
  # （Issue #436 / #440）。「TMPDIR 書込不可でも全体を緑」は目標にしない。
  setup-multi-agent-yq
  docs-gates-runtime
  adapter-model-args
  adapter-sandbox-contract
  adapter-sandbox-contract-selftest
  # build_prompt の実行境界（再帰防止・staging 出力境界・出力モードの排他）と、
  # レビュー指摘の差分スコープ契約。どちらも他の suite が見ていない実行時契約を
  # 単独で守っており、一時領域が無いと丸ごと消える（Issue #564）。公開 checkout でも
  # 実体は同梱されるため、skip 条件は一時領域の有無だけ = 公開側の
  # FF_RUN_ALL_ALLOW_SKIP 案内に追加は要らない。
  adapter-prompt-guard
  # ARG_MAX 超えの diff でレビューが完走することを見るのはこの suite だけで、
  # 一時領域不足で skip すると「大きい PR ほどレビューされない」退行（公開
  # feel-flow/ff-dev-toolkit#55 の実測形）が黙って戻る。skip 条件は 3 つ — 一時領域の
  # 有無、getconf ARG_MAX が数値を答えるか、その値が fixture 上限（16MB）に収まるか。
  adapter-argv-limit
  # プロンプトのロケール非依存性（非 UTF-8 ロケールでも valid UTF-8 で届く / 不正な
  # バイトは CLI 起動前に止まる）を見るのはこの suite だけで、消えると「日本語
  # Windows の既定環境でレビューが 1 件も出ない」退行が黙って戻る。skip 条件は
  # 一時領域の有無と、UTF-8 妥当性を判定する iconv の有無の 2 つ。
  # iconv 未導入環境では FF_RUN_ALL_ALLOW_SKIP=adapter-prompt-utf8 が要る
  # （glibc / macOS には同梱。最小コンテナでは apk add gnu-libiconv 等で導入可）。
  adapter-prompt-utf8
  # close-issue の merge コマンド生成がロケール非依存であることを見るのはこの suite
  # だけで、消えると「日本語の PR 件名・本文で貼って実行する手順が壊れる」退行が
  # 黙って戻る。skip 条件は一時領域の有無だけ（iconv 不在は該当検査だけを名指しで
  # skip し、round-trip と形の pin は残す）。
  close-issue-shell-quote
  # 「確実に失敗すると分かっている実行に時間を払わない」契約はこの suite だけが
  # 見ており、一時領域不足で skip すると、観点数ぶんの無駄な待ち時間の再発と、
  # スキップを通常の失敗として案内する退行が黙って戻る（Issue #1143）。
  multi-agent-skip-poisoned-cli
  # 起動前のレーン確認と --resume の記憶を見るのはこの suite だけで、一時領域不足で skip すると
  # 「尽きたレーンを毎回起動して待つ」退行と「確かめられない状態で止める」退行が黙って戻る（Issue `#2044`）。
  multi-agent-lane-precheck
  # 4KB 抜粋の外へ落ちた停止理由の表示を見るのはこの suite だけ（Issue `#2140`）。skip 条件は一時領域の有無だけ。
  stop-reason-evidence
  # ホスト委譲の契約を見るのはこの suite だけ。一時領域不足で skip すると、
  # (a) 委譲指定なのに CLI を起動する (b) 委譲待ちを成功として返す (c) 別入力への応答を
  # 今回の結果として受理する、のどれが退行しても緑で通る。skip 条件は一時領域の有無だけ。
  multi-agent-host-delegation
  native-self-review-docs
  review-diff-scope
  # base 解決が「古くないほうの ref」を採る契約はこの suite だけが見ており、一時領域
  # 不足で消えると、stale なローカル base 経由で他ブランチの差分がレビュー対象へ混入
  # する退行が黙って戻る。skip 条件は一時領域の有無だけ。
  adapter-base-ref-freshness
  # レビュー本文を含まない捕捉結果を complete にしない fail-loud 契約（Issue #893）。
  # 判定関数・4 アダプタのゲート常在・INCOMPLETE 降格はこの suite しか見ておらず、
  # 一時領域が無い環境で mktemp skip すると「空振り結果が完了として並ぶ」退行が
  # 黙って通る。skip 条件は adapter-prompt-guard と同じく一時領域の有無だけ。
  # 成果物書き込みの fail-loud 契約も同じくここだけの持ち場 — write_output が
  # 書き込み失敗を rc へ載せること、publish が一時ファイル + rename であること、
  # 125（CLI ではなくこちら側の失敗）の分類、4 アダプタの受け止めの行順。
  # skip すると「rc=0 + saved と名乗って成果物が無い」退行が黙って戻る。
  review-capture-fail-loud
  # 受理ゲートと集約 Critical 検出が同一の行分類を参照することの積集合契約
  # （Issue #908）。片側だけが独自実装へ戻る drift はこの suite しか行単位で
  # 見ておらず、一時領域不足で mktemp skip すると「受理される Critical 指摘行を
  # 集約が素通りする」fail-open の再発が黙って通る。
  severity-parser-intersection
  # 一時領域 + git が要る。マージ直前の鮮度ゲートの検出力（不一致で止まる / 一致で
  # 黙る / 判定不能を素通りさせない）を見るのはこの suite だけで、消えるとゲートの
  # 退行が squash merge に畳み込まれる形で表に出る（Issue #880）。
  merge-freshness
  # 手順書の凍結契約は、機械検査の無いサブエージェント経路で唯一の防御（Issue #818）。
  # この suite は静的検査だけで skip 経路を持たないが、掲載は空振りではない —
  # check_suite_registration が名簿の各名の実在を検査するため、この 1 行が
  # ディレクトリ名の改名・削除を今日すでに pin している。加えて将来 skip 経路が
  # 入ったときに「環境都合で契約検査が消えた」を黙って通さない。
  review-freeze-contract
  # toolkit 変更 PR の制約明示と worktree 実行オプト不採用（Issue #915 / ADR-043）も
  # 文言だけが防御（オプト不在の実体 pin を含む）。review-freeze-contract と同じ理由で
  # 名簿に載せ、suite の改名・削除と将来の skip 経路を黙って通さない。
  review-worktree-scripts-decision
  # テンプレート本体の重大度スコープ契約（Issue #713 / #714）も文言だけが防御 —
  # 注入層の [OUT-OF-DIFF] 契約（review-diff-scope）はテンプレートの severity 定義まで
  # 見ない。静的検査で skip 経路を持たないが、review-freeze-contract と同じ理由で
  # 名簿に載せ、suite の改名・削除と将来の skip 経路を黙って通さない。
  review-severity-scope
  # 長時間タスク委譲の「こまめコミット」契約（Issue #913）も文言だけが防御。
  # review-freeze-contract と同じ理由で名簿に載せ、suite の改名・削除と将来の
  # skip 経路を黙って通さない。
  long-task-commit-contract
  # Markdown 文字列パッチ規律の「正本 1 本 + 参照 N 本」（Issue `#1753` / bundle `#1759`）も
  # 文言だけが防御。参照が 1 本消えると、そのスキルの作業中だけ規律へ到達できない状態
  # （公開 ff-dev-toolkit `#110` が報告した、適用範囲が 2 スキルに閉じていた状態）へ戻る。
  # 静的検査で skip 経路を持たないが、review-freeze-contract と同じ理由で名簿に載せ、
  # 改名・削除と将来の skip 経路を黙って通さない。
  markdown-patch-discipline-refs
  # worktree 委譲の依存プリフライト契約（Issue #1444）も文言だけが防御。委譲プロンプトへ
  # 常置する文言が消えると、対策は文書に在るのに委譲先へ届かない状態（OBS-013 が 5 回
  # 再発した状態）へ戻る。同じ理由で名簿に載せ、改名・削除と将来の skip 経路を通さない。
  worktree-preflight-contract
  # 委譲先の完了後に残る background 子プロセスの回収契約も文言だけが防御。検出コマンドが
  # 消えると、エージェントの子プロセスが何時間も走り続ける状態（OBS-112 が 3 回再発した
  # 状態）へ戻る。同じ理由で名簿に載せ、改名・削除と将来の skip 経路を通さない。
  background-child-reclaim-contract
  review-wrapper-shim
  sweep-merged-branches
  sweep-orphan-transcripts
  multi-agent-timeout
  # 実行中のリビジョン変化を検出する契約は、この suite 以外どこも守っていない。
  multi-agent-revision-guard
  # そのガードのパス除外（FF_MULTI_AGENT_IGNORE_PATHS / 既定 .superpowers/**）の
  # 契約も、この suite 以外どこも守っていない（除外が緩むと監視が黙って縮む側、
  # 効かないと正常な実行が毎回破棄される側の両方）。
  multi-agent-ignore-paths
  # 前回結果の退避契約（Issue #537 / #654）。他の suite は「今回のプランの結果が
  # 揃うか」しか見ないため、退避が丸ごと外れても緑のまま通る。加えて、この suite だけが
  # 「<cli> が外向き symlink のとき外部を消さない・書かない」を実測する（#722 で残りを
  # 塞ぐまでの唯一の実行時検査）。一時領域不足で消える場合は明示許可を要求する。
  multi-agent-stale-outputs
  # 公開 CHANGELOG 参照ゲートの検出力 selftest。本体は実 CHANGELOG が clean な限り
  # 緑のままなので、検出パターンが弱っても本体だけでは分からない。perl・一時領域の
  # 都合で消えると「参照検出の退行が黙って通る」状態になる（Issue #610）。
  changelog-contract-selftest
  # 一時領域 + git fixture が無いと、通常 PR が共有 CHANGELOG を編集しないことで
  # 競合を除去する契約と materialize の冪等性が丸ごと未検証になる（Issue #764）。
  changelog-fragments
  # 一時領域 + bare remote + 2 clone が無いと、fresh read だけでは閉じない同時採番を
  # non-fast-forward 後の再生成で収束させる検出力が丸ごと消える（Issue #764）。
  shared-version-convergence
  # 自動振り返りのランタイム検出力は mutation self-test 以外に代替がない（#583）。
  retrospective-stop-hook-selftest
  # スキル実体ドリフト検査は、この suite 以外に代替がない。一時領域不足で消えると
  # 未登録スキル / 古い cache 併存の検出が黙って通る（Issue #656）。
  skill-drift-check
  # docs-template 構造契約ゲートの検出力 selftest。代替の検査が無く、perl・
  # 一時領域の都合で消えると Frontmatter 欠落回帰の検出力喪失が黙って通る（#509）。
  docs-template-frontmatter-selftest
  # /validate-docs §4 プレースホルダー免除ゲートの検出力 selftest。代替の検査が
  # 無く、perl・一時領域の都合で消えるとフェンス / コメント境界の退行が黙って通る
  # （#518）。
  validate-docs-placeholders-selftest
  # 自リポジトリ docs/ の Frontmatter 規則ゲートと件数ドリフトゲートの検出力 selftest。
  # 代替の検査が無く、perl・jq・一時領域の都合で消えると「規則と実体の drift を
  # 検出できない状態」が黙って通る（#513 / #519）。
  #
  # **公開 checkout では root に docs/ が無いため両方 ○ skip する。** fixture は
  # 「実リポジトリの docs/ をそのまま写す」設計で、baseline が実体と乖離しないことを
  # 優先している（同梱 fixture にすると baseline 自体が腐る）。したがって公開側では
  # sync-forbidden-patterns / release-required-selftest / weekly-health-contract /
  # docs-version-changelog（とその selftest）、root script を持たない changelog-fragments / github-input-release と
  # 合わせて 9 件の明示許可が要る:
  #   FF_RUN_ALL_FULL=1 FF_RUN_ALL_ALLOW_SKIP="sync-forbidden-patterns release-required-selftest changelog-fragments \
  #     weekly-health-contract docs-frontmatter-repo-selftest docs-fact-drift-selftest \
  #     docs-version-changelog docs-version-changelog-selftest github-input-release" bash tests/run-all.sh
  # 必須 skip で落ちたときは、この行と同じ内容をランナーが実際の skip 一覧から
  # 組み立てて表示する（下の REQUIRED_SKIPPED の案内）。
  #
  # **既定（高速モード）では docs-frontmatter-repo-selftest / docs-fact-drift-selftest は
  # 除外される**（対の本体 suite が実在するため）。除外は SKIPPED に現れないので明示許可も
  # 要らないが、**検証もされない**。上の 9 件を明示許可で通す形が成立するのは全件実行のとき
  # だけで、既定では組み立てられるのも残り 6 件になる（ADR-034）。
  docs-frontmatter-repo-selftest
  docs-fact-drift-selftest
  # frontmatter version ↔ 自 Changelog 最大版の一致は、PLAYBOOK.md（ACE 側ゲートが
  # 先頭一致の別仕様で検査）以外では他のどのゲートも見ていない（Issue #884）。外部コマンド不要で、
  # skip 経路は「docs/ を持たない checkout」だけ。名簿に載せるのは、SSOT 側で docs/ の
  # パス変更などにより suite が黙って適用外へ落ちる事故を fail-closed にするため。
  # docs/ を持たない公開 checkout では sync-forbidden-patterns と同様に
  # FF_RUN_ALL_ALLOW_SKIP=docs-version-changelog の明示許可が要る
  # （既定実行でも走る本体 suite なので、全件実行に限らない）。
  docs-version-changelog
  # 上の gate の検出力 selftest。fixture は実 docs/ を写す設計（baseline を腐らせない）
  # なので docs-frontmatter-repo-selftest と同様、公開 checkout では ○ skip し
  # 全件実行時に明示許可が要る。既定（高速モード）では対の本体があるため除外される。
  docs-version-changelog-selftest
  # ROADMAP のリリース表ゲートの検出力 selftest（#841）。一時領域が作れないと
  # ○ skip する経路を持ち、本ゲートの検出力を測る手段は他に無い。上の 2 件と違い
  # fixture は自前で組む（実 docs/ を写さない）ので、**公開 checkout でも走る**
  # — 明示許可が要るのは一時領域を作れない環境だけ。
  roadmap-release-facts-selftest
  # 公開対象の禁止パターン検査。同期時以外に発火するゲートが他に無い（#476）。
  # 公開 checkout はスクリプト不在で ○ skip、一時領域不足でも ○ skip する。
  # そちらでは FF_RUN_ALL_ALLOW_SKIP=sync-forbidden-patterns が要る。
  sync-forbidden-patterns
  # 毎 sync リリース運用ゲートの検出力 selftest（#552）。代替の検査が無く、
  # 消えると「リリース漏れ・CHANGELOG 記載漏れを sync 前に止める」検出力の喪失が
  # 黙って通る。公開 checkout は root スクリプト不在で ○ skip するため、そちらでは
  # FF_RUN_ALL_ALLOW_SKIP=release-required-selftest が要る（上の 9 件の列挙参照）。
  release-required-selftest
  # 公開側の週次 CI の健全性判定（ADR-086）と、開発元の週 1 回の通しの赤で公開を止める判定
  # （ADR-106）の挙動検査。どちらも判定する唯一の口で、
  # 判定を緩める変異（既定ブランチ外の受理・cron 異常の
  # 握り潰し・判定不能の healthy への転落）を測る手段は他に無い。公開 checkout は root
  # スクリプト不在で ○ skip するため、そちらでは
  # FF_RUN_ALL_ALLOW_SKIP=weekly-health-contract が要る（上の 9 件の列挙参照）。
  weekly-health-contract
  # /retrospective の台帳 base 先行ガードのフェンスを実際に走らせる唯一の層（Issue `#1570`）。
  # git / 一時領域が無いと suite 全体が ○ skip し、引数の向き・cwd 依存の pathspec・
  # 停止点の fail-open を測る手段が他に無くなる。contract 側は文言しか見ない。
  retrospective-ledger-freshness
  # ACE Playbook と観測台帳の統合読み出し器の振る舞い（Issue `#1778`）。promoted / mitigated を
  # 未対策として返さない状態切り分けと、store 不在・読めない・見出し書式変更の既定を見る唯一の
  # 層で、一時領域不足で skip すると「対策済みの観測を未対策として実装判断へ混ぜる」退行が黙って戻る。
  knowledge-lookup
  ace-pending
  # L4 宣言の名簿（scripts/lib/l4-declarations.tsv）と、実装・公開文書・試験の隔離の一致を見る唯一の
  # suite（ADR-087）。skip 経路は持たないが、生えても黙って消えないよう yes を宣言して載せる。
  l4-declarations
)

# ── 「空振り検出」宣言を免除する既存 suite の名簿（縮める方向にしか動かさない）────
# 検査の針が当たらない入力（対象の不在・読めない・0 件一致・書式変更・名前だけ残って
# 中身が変わる・集合が空）に対して既定が緑へ倒れる形が、Epic `#1652` の 6 PR で 13 件
# 同型に出た（Issue `#1665`）。新設 suite には「その入力で赤になる」実測を verify.sh の
# ヘッダへ `# 空振り検出:` として宣言させ、登録照合が宣言の実在を要求する。
#
# 既存 suite への遡及は `#1665` のスコープ外なので、その時点の suite をここへ列挙して
# 免除する。**この名簿には追加しない** — 新設 suite は宣言を書く。宣言を後から足した
# suite はここから外す（載ったままだと赤: 名簿が「未実測」を主張し続ける形を残さない）。
# 実在しない名前も赤（改名・削除に追従できていない行は何も免除していない）。
MISS_PROBE_BASELINE=(
  ace-line-budget-docs
  ace-scripts-mirror-selftest
  ace-scripts-mirror
  ace-scripts-typecheck-selftest
  ace-scripts-typecheck
  adapter-base-ref-freshness
  adapter-prompt-utf8
  agent-config-doc-sync
  background-child-reclaim-contract
  changelog-contract-selftest
  changelog-contract
  changelog-digest
  changelog-public-tags-selftest
  cli-registry-completeness
  docs-frontmatter-repo-selftest
  docs-frontmatter-repo
  docs-scan-mirror
  docs-template-frontmatter-selftest
  docs-version-changelog-selftest
  docs-version-changelog
  github-labels-setup
  guard-checkout-restore
  init-docs-placeholder-list
  issue-label-supply
  link-sub-issues
  long-task-commit-contract
  markdownlint
  mbcs-guard-failclosed
  mcp-dist-gate
  mcp-state-selftest
  mcp-typecheck
  multi-agent-revision-guard
  multi-agent-skip-poisoned-cli
  no-hardcoded-model
  plugin-description-enumeration-selftest
  plugin-version-check
  public-dependabot-health
  release-required-selftest
  removal-sweep
  retrospective-ledger-freshness
  review-diff-scope
  reviewer-pair
  roadmap-release-facts-selftest
  roadmap-release-facts
  severity-parser-intersection
  shellcheck
  sweep-orphan-transcripts
  update-check
  validate-docs-placeholders-selftest
  validate-docs-placeholders
  worktree-preflight-contract
)

# 渡された verify.sh を走査し、1 行 1 suite で `<名前>:<skip>:<yes>:<no>:<bad>:<probe>` を返す。
#
# `<skip>` は **suite 全体の** skip 経路の有無。ランナーの実行時判定（出力の列 0 に
# `○ skip` が現れた行）と同じ境界を静的側でも取る:
#   - 出力文（`echo` / `printf`）が、**開き引用符の直後**＝出力行の列 0 に `○ skip` を
#     置く形。引用符の種別は問わない（`"○ skip` / `'○ skip` / printf の書式文字列）。
#     ここを二重引用符だけに絞ると、単一引用符や printf で skip を出す suite が導出から
#     落ち、名簿に載っていなくても緑のまま通る（静的側だけが緩い非対称になる）。
#   - heredoc 本文で列 0 から `○ skip` を出す形（引用符を伴わない行頭一致）。
#   - **出力文でない行は拾わない** — アサートや期待値照合の中の `"○ skip"` は skip 経路
#     ではないので、それを材料にすると必須へ誤って引き上げる。
#   - インデント付きの部分 skip（`"  ○ skip`）も拾わない — 部分 skip しか持たない suite を
#     「環境都合で丸ごと消えうる」と誤って必須へ引き上げないため。
#
# `<yes>` / `<no>` は宣言コメントの有無で、両方 1 なら矛盾。`<bad>` は `run-all-required:`
# を名乗りながら理由（yes / no の直後の非空白）を欠く宣言、または `空振り検出:` を名乗り
# ながら本文を欠く宣言の有無。理由なしの `no` を素通りさせると、判断の記録なしに必須から
# 外れてしまう。`<probe>` は本文を持つ `# 空振り検出:` 宣言の有無（MISS_PROBE_BASELINE
# に無い suite はこれが 1 でないと赤）。**宣言はヘッダ限定** — 最初の非コメント・非空行
# より後ろ（heredoc 本文・fixture の生成文・ファイル末尾）に現れた同形は probe に数えず
# bad で印を付ける。run-all-required と違い任意の位置を許さないのは、fixture を heredoc で
# 書く suite が本文中の `# 空振り検出:` で宣言済みに見えてしまう（名前だけ残って中身が
# 無い形）のを閉じるため。
#
# ファイルごとに awk を起動する形は suite 数ぶんのプロセス生成で実測 3 秒近く伸びた
# （run-all は毎回この照合を通る）。FILENAME を使った 1 パスにまとめる。
suite_declaration_scan() {
  awk '
    function emit() {
      if (name != "") { printf "%s:%d:%d:%d:%d:%d\n", name, skip, yes, no, bad, probe }
    }
    FNR == 1 {
      emit()
      path = FILENAME
      sub(/\/verify\.sh$/, "", path)
      sub(/^.*\//, "", path)
      name = path
      skip = 0; yes = 0; no = 0; bad = 0; probe = 0
      header = 1
    }
    # 宣言は「yes / no + 理由」で 1 つの形。理由を欠く宣言は読み飛ばさず bad で印を付ける。
    /^[[:space:]]*#[[:space:]]*run-all-required:/ {
      decl = $0
      sub(/^[[:space:]]*#[[:space:]]*run-all-required:[[:space:]]*/, "", decl)
      if (decl ~ /^yes[[:space:]]+[^[:space:]]/) { yes = 1 }
      else if (decl ~ /^no[[:space:]]+[^[:space:]]/) { no = 1 }
      else { bad = 1 }
      next
    }
    # 空振り検出の宣言。本文（針が当たらない入力と赤になる検査）を同じ行に持たない宣言、
    # ヘッダの外（最初の非コメント・非空行より後ろ）に置かれた宣言は bad。
    /^[[:space:]]*#[[:space:]]*空振り検出:/ {
      decl = $0
      sub(/^[[:space:]]*#[[:space:]]*空振り検出:[[:space:]]*/, "", decl)
      if (!header) { bad = 1 }
      else if (decl ~ /[^[:space:]]/) { probe = 1 }
      else { bad = 1 }
      next
    }
    /^[[:space:]]*$/ { next }
    /^[[:space:]]*#/ { next }
    # コメントでも空行でもない最初の行でヘッダが終わる（以降の宣言は数えない）
    { header = 0 }
    # heredoc 本文（引用符を伴わず列 0 から始まる skip 行）
    /^○ skip/ { skip = 1; next }
    # 出力文が、開き引用符の直後＝出力行の列 0 に `○ skip` を置く形（引用符種別を問わない）
    /(^|[^[:alnum:]_.-])(echo|printf)([[:space:]]|$)/ {
      if (index($0, "\"○ skip") || index($0, "'\''○ skip")) { skip = 1 }
    }
    END { emit() }
  ' "$@"
}

# ── 既定 suite 一覧の登録漏れ検査 ──────────────────────────────────────────────
# SCRIPTS 配列は手で維持されており、**一覧から 1 行消しても誰も気づかない**。
# 消した suite は走らず、残り全部が緑のまま「All ... passed」を出す。
# 自己テスト（tests/run-all/verify.sh）は擬似 suite を明示引数で渡してランナーの集計を
# 検査する作りなので、既定の配列を一度も読まない — つまり登録の正しさは規律だけで
# 保たれていた。ここで実体（tests/<name>/verify.sh）と突き合わせる。
#
# 走査は tests/ の直下 1 階層だけ。run-all 自身の fixture は tests/run-all/fixtures/
# の下にあり、この深さには現れないので誤検出しない。
#
# ── 必須名簿の逆向き導出 ─────────────────────────────────────────────────────
# 上の 2 つの照合はどちらも「名簿に書かれた名前が実在するか」の向きしか見ない。
# **REQUIRED_SUITES から 1 行消しても、その suite は走り続けるので全体は緑のまま**で、
# 消えたのは「環境都合の skip を赤にする保護」だけ — 最も気づきにくい形で検出力が減る。
# そこで実体側から「必須であるべき suite」を導出し、名簿と双方向で突き合わせる。
#
# 導出規則（実体 = tests/<name>/verify.sh を読む）:
#   必須 = { suite 全体の skip 経路を持つ } ∪ { yes 宣言 } − { no 宣言 }
#
#   - **suite 全体の skip 経路**: 出力文（echo / printf / heredoc 本文）が出力行の列 0 へ
#     `○ skip` を置く形。引用符の種別は問わず、インデント付きの部分 skip とアサート行の
#     文字列は含めない（ランナー自身の集計と同じ境界。詳細は suite_declaration_scan）。
#     suite ごと消えうる = 環境都合で検証が丸ごと落ちうる、が必須判定の既定の材料。
#   - **宣言コメント**: verify.sh の任意のコメント行に置く。**理由は必須**（理由なしの
#     宣言は赤。判断の記録なしに必須から外れる形を残さない）
#       # run-all-required: yes — <理由>   … skip 経路が無くても名簿へ載せる
#       # run-all-required: no  — <理由>   … skip 経路はあるが環境都合の skip を許容する
#     判断そのもの（代替の検査があるか／その skip で何が消えるか）は導出できないので、
#     **判断は suite 側に宣言として置き、名簿はその集約**という関係にする。skip 経路の
#     隣に宣言があるので、skip を足す人・外す人の目に入る位置に判断が残る。
#
# この形は「新しく skip 経路を足した suite は既定で必須」= fail-closed でもある。
# 名簿にも宣言にも無い skip 経路は赤になり、追加者に yes / no の明示を要求する。
check_suite_registration() {
  local disk_names=() registered=() missing=() name script
  for script in "$SCRIPT_DIR"/*/verify.sh; do
    [[ -f "$script" ]] || continue
    name="${script%/*}"
    disk_names+=("${name##*/}")
  done
  # 既定一覧そのものを読む（別配列に写すと写し忘れで乖離する）。この関数は
  # 既定一覧で走るときにしか呼ばれないので SCRIPTS が既定一覧に等しい。
  for script in "${SCRIPTS[@]}"; do
    name="${script%/*}"
    registered+=("${name##*/}")
  done
  # 走査が空なら「漏れなし」ではなく「検査が成立していない」
  if [[ "${#disk_names[@]}" -eq 0 ]]; then
    echo "✗ tests/ 直下に verify.sh が 1 件も見つかりません（登録検査が成立していません）" >&2
    return 1
  fi
  local d r found
  for d in "${disk_names[@]}"; do
    found=0
    for r in "${registered[@]}"; do
      [[ "$d" == "$r" ]] && { found=1; break; }
    done
    [[ "$found" -eq 1 ]] || missing+=("$d")
  done
  if [[ "${#missing[@]}" -gt 0 ]]; then
    echo "✗ run-all.sh の既定 suite 一覧に未登録の suite があります:" >&2
    printf '    %s\n' "${missing[@]}" >&2
    echo "  tests/<name>/verify.sh を追加したら SCRIPTS 配列にも 1 行足してください。" >&2
    echo "  他の追随先（REQUIRED_SUITES 宣言・docs の suite 数・npm ci 一覧など）は docs/04-quality/TESTING.md §新規 suite 追加の随伴先 を参照してください。" >&2
    return 1
  fi
  # 名簿に実在しない suite 名が残ると、その行は永久に何も守らない（改名・削除に
  # 追従できていない状態）。登録検査のついでに実在を確かめる。
  local req unknown=()
  for req in "${REQUIRED_SUITES[@]}"; do
    found=0
    for d in "${disk_names[@]}"; do
      [[ "$req" == "$d" ]] && { found=1; break; }
    done
    [[ "$found" -eq 1 ]] || unknown+=("$req")
  done
  if [[ "${#unknown[@]}" -gt 0 ]]; then
    echo "✗ REQUIRED_SUITES に実在しない suite 名があります:" >&2
    printf '    %s\n' "${unknown[@]}" >&2
    echo "  改名・削除に追従できていません（その行は何も守っていません）。" >&2
    return 1
  fi
  # ── 逆向き導出: 実体から必須集合を組み立て、名簿と双方向で突き合わせる ──────
  # 走査は awk 1 プロセス。**終了コードを捨てない** — BSD awk は開けないファイルを警告
  # して次へ進み最後に非 0 を返すので、`for entry in $(...)` の形だと 1 本だけ読めない
  # verify.sh がその suite を黙って導出から落とす（名簿にも無ければ緑のまま）。
  local entry sname flags probe scan_out derived=() conflicts=() dead_optout=() malformed=()
  local probed=() unprobed=() stale_baseline=() dead_baseline=() in_baseline
  if ! scan_out="$(suite_declaration_scan "$SCRIPT_DIR"/*/verify.sh)"; then
    echo "✗ verify.sh の走査が失敗しました（読めない verify.sh がある可能性。逆向き照合が成立していません）" >&2
    return 1
  fi
  for entry in $scan_out; do
    sname="${entry%%:*}"
    flags="${entry#*:}"
    # 末尾の <probe> を先に切り出す（空振り検出の宣言の有無。判定は下の名簿照合で行う）
    probe="${flags##*:}"
    flags="${flags%:*}"
    [[ "$probe" == "1" ]] && probed+=("$sname")
    case "$flags" in
      *:1)
        # 本文を欠く宣言（run-all-required の理由なし / 空振り検出の本文なし）。
        # yes / no の判定より前に落とす
        malformed+=("$sname")
        continue
        ;;
    esac
    flags="${flags%:*}"
    case "$flags" in
      *:1:1)
        conflicts+=("$sname")
        ;;
      1:*:0)
        # skip 経路がある（yes 宣言の有無に関わらず必須）
        derived+=("$sname")
        ;;
      1:*:1)
        # skip 経路はあるが no 宣言で明示的に許容されている
        ;;
      0:1:0)
        derived+=("$sname")
        ;;
      0:0:1)
        # skip 経路が無いのに no 宣言だけが残っている = 何も許可していない死んだ宣言。
        # 「その行は何も守っていない」を上の unknown 検査と同じ理由で赤にする。
        dead_optout+=("$sname")
        ;;
    esac
  done
  if [[ "${#malformed[@]}" -gt 0 ]]; then
    echo "✗ 理由の無い run-all-required 宣言、または本文の無い 空振り検出 宣言があります:" >&2
    printf '    %s\n' "${malformed[@]}" >&2
    echo "  '# run-all-required: yes — 理由' / '# run-all-required: no — 理由' の形で理由を書いてください（理由なしの no は判断の記録なしに必須から外れます）。" >&2
    echo "  '# 空振り検出: <針が当たらない入力> を与えると (検査番号) が赤になる。' の形で本文を書いてください（本文の無い宣言は実測の記録になりません）。" >&2
    echo "  空振り検出 宣言は verify.sh のヘッダ（最初の非コメント行より前）に置き、本文は同じ行に書いてください（継続行・heredoc 内・ファイル末尾の同形は数えません）。" >&2
    return 1
  fi
  if [[ "${#conflicts[@]}" -gt 0 ]]; then
    echo "✗ run-all-required の yes / no を同時に宣言している suite があります:" >&2
    printf '    %s\n' "${conflicts[@]}" >&2
    echo "  どちらか一方だけを残してください（必須名簿への昇格判断は 1 つに決まります）。" >&2
    return 1
  fi
  if [[ "${#dead_optout[@]}" -gt 0 ]]; then
    echo "✗ suite 全体の skip 経路が無いのに run-all-required: no が残っています:" >&2
    printf '    %s\n' "${dead_optout[@]}" >&2
    echo "  許可する対象の skip が消えています（その宣言は何も守っていません）。宣言を削除するか、必須なら yes へ変えて REQUIRED_SUITES へ載せてください。" >&2
    return 1
  fi
  # 導出が空なら「必須なし」ではなく「逆向き照合が成立していない」（skip 経路の
  # 検出そのものが壊れた形。走査が空のときと同じ理由で fail-closed にする）。
  if [[ "${#derived[@]}" -eq 0 ]]; then
    echo "✗ 実体から必須 suite を 1 件も導出できませんでした（逆向き照合が成立していません）" >&2
    return 1
  fi
  local unlisted=() unbacked=()
  for d in "${derived[@]}"; do
    found=0
    for req in "${REQUIRED_SUITES[@]}"; do
      [[ "$d" == "$req" ]] && { found=1; break; }
    done
    [[ "$found" -eq 1 ]] || unlisted+=("$d")
  done
  if [[ "${#unlisted[@]}" -gt 0 ]]; then
    echo "✗ REQUIRED_SUITES に載っていない必須 suite があります:" >&2
    printf '    %s\n' "${unlisted[@]}" >&2
    echo "  suite 全体の skip 経路を持つ suite と 'run-all-required: yes' を宣言した suite は必須です。名簿へ 1 行足すか、環境都合の skip を許容するなら verify.sh へ '# run-all-required: no — 理由' を書いてください（yes 宣言側は宣言の削除でも解けます）。" >&2
    echo "  他の追随先（docs の suite 数・npm ci 一覧など）は docs/04-quality/TESTING.md §新規 suite 追加の随伴先 を参照してください。" >&2
    return 1
  fi
  for req in "${REQUIRED_SUITES[@]}"; do
    found=0
    for d in "${derived[@]}"; do
      [[ "$req" == "$d" ]] && { found=1; break; }
    done
    [[ "$found" -eq 1 ]] || unbacked+=("$req")
  done
  if [[ "${#unbacked[@]}" -gt 0 ]]; then
    echo "✗ REQUIRED_SUITES の掲載に実体側の根拠がない suite 名があります:" >&2
    printf '    %s\n' "${unbacked[@]}" >&2
    echo "  suite 全体の skip 経路も yes 宣言も無い（または no 宣言と同居しています）。skip 経路が無いまま名簿へ残すなら verify.sh へ '# run-all-required: yes — 理由' を書いてください。" >&2
    return 1
  fi
  # ── 空振り検出の宣言: 名簿（MISS_PROBE_BASELINE）に無い suite は宣言が必須 ─────
  # 名簿は「`#1665` 以前に新設され、遡及していない suite」の列挙で、縮める方向にしか
  # 動かさない。実在しない名前（改名・削除に未追従）と、宣言を持つのに載ったままの名前
  # （名簿が「未実測」を主張し続ける）はどちらも赤にする。
  # 名簿が空（全 suite が遡及済みの終端状態）でも bash 3.2 の set -u で落ちない展開で回す
  for req in ${MISS_PROBE_BASELINE[@]+"${MISS_PROBE_BASELINE[@]}"}; do
    found=0
    for d in "${disk_names[@]}"; do
      [[ "$req" == "$d" ]] && { found=1; break; }
    done
    [[ "$found" -eq 1 ]] || stale_baseline+=("$req")
    # bash 3.2 の set -u は空配列の "${arr[@]}" を unbound にするので、空許容の展開で回す
    for d in ${probed[@]+"${probed[@]}"}; do
      [[ "$req" == "$d" ]] && { dead_baseline+=("$req"); break; }
    done
  done
  if [[ "${#stale_baseline[@]}" -gt 0 ]]; then
    echo "✗ MISS_PROBE_BASELINE に実在しない suite 名があります:" >&2
    printf '    %s\n' "${stale_baseline[@]}" >&2
    echo "  改名・削除に追従できていません（その行は何も免除していません）。名簿から外してください。" >&2
    return 1
  fi
  if [[ "${#dead_baseline[@]}" -gt 0 ]]; then
    echo "✗ 空振り検出を宣言した suite が MISS_PROBE_BASELINE に残っています:" >&2
    printf '    %s\n' "${dead_baseline[@]}" >&2
    echo "  宣言を足した suite は名簿から外してください（名簿は縮める方向にしか動かしません）。" >&2
    return 1
  fi
  for d in "${disk_names[@]}"; do
    in_baseline=0
    for req in ${MISS_PROBE_BASELINE[@]+"${MISS_PROBE_BASELINE[@]}"}; do
      [[ "$d" == "$req" ]] && { in_baseline=1; break; }
    done
    [[ "$in_baseline" -eq 1 ]] && continue
    found=0
    for req in ${probed[@]+"${probed[@]}"}; do
      [[ "$d" == "$req" ]] && { found=1; break; }
    done
    [[ "$found" -eq 1 ]] || unprobed+=("$d")
  done
  if [[ "${#unprobed[@]}" -gt 0 ]]; then
    echo "✗ 空振り検出の宣言が無い suite があります（MISS_PROBE_BASELINE に無い suite は宣言が必須です）:" >&2
    printf '    %s\n' "${unprobed[@]}" >&2
    echo "  検査の針が当たらない入力（対象の不在・読めない・0 件一致・書式変更・名前だけ残って中身が変わる・集合が空）を最低 1 つ与えて赤になることを実測し、verify.sh のヘッダへ '# 空振り検出: <針が当たらない入力> を与えると (検査番号) が赤になる。' と書いてください。名簿へ追加して免除する形は採りません。" >&2
    echo "  規定の正本は docs/04-quality/TESTING.md §針が当たらない入力の既定 を参照してください。" >&2
    return 1
  fi
  ff_stdout_write "ℹ️  既定 suite 一覧の登録漏れなし（実体 ${#disk_names[@]} 件 / 必須 ${#REQUIRED_SUITES[@]} 件 — 実体からの導出と一致 / 空振り検出の免除名簿 ${#MISS_PROBE_BASELINE[@]} 件）"
  return 0
}

# --dump-declarations: 実体から読んだ導出材料（`<名前>:<skip>:<yes>:<no>:<bad>:<probe>`）を
# そのまま出して終わる。tests/run-all/verify.sh は既定一覧の統合検査（case 26）のために
# 実在 suite を写した複製木を作るが、そこで判定述語を書き写すと「述語を変えるときは
# 2 箇所同時」の結合が生まれ、片方だけ直すと複製木の導出集合がずれて原因の読めない赤に
# なる。導出述語の単一定義を保つため、材料はランナー自身に出させる。
if [[ "${FF_RUN_ALL_DUMP_DECLARATIONS:-0}" == "1" ]]; then
  suite_declaration_scan "$SCRIPT_DIR"/*/verify.sh || exit 1
  exit 0
fi

# --check-registration: 登録照合だけを行って終わる。全 suite を走らせずに
# この検査だけを回せるようにしておく（自己テストから安価に叩くため）。
if [[ "${FF_RUN_ALL_CHECK_REGISTRATION:-0}" == "1" ]]; then
  if [[ "$USING_DEFAULT_SCRIPTS" != "1" ]]; then
    echo "✗ FF_RUN_ALL_CHECK_REGISTRATION は既定一覧に対してのみ意味を持ちます（引数なしで実行してください）" >&2
    exit 2
  fi
  check_suite_registration
  exit $?
fi

# >>> root-handoff-preflight
# root 固定は resource 単体の契約。全件・明示 suite へ継承すると隔離 fixture が親の実体を読む。
if [[ -n "${FF_DEV_TOOLKIT_ROOT:-}" ]]; then
  echo "✗ 起動環境: FF_DEV_TOOLKIT_ROOT が継承されています（suite は1つも実行していません）" >&2
  echo "  resource 単体への root 固定を suite 全体へ継承しないでください。値は表示しません。" >&2
  printf '  解除して再実行: env -u FF_DEV_TOOLKIT_ROOT bash %q\n' "$SCRIPT_DIR/run-all.sh" >&2
  echo "  明示 suite 引数があれば、同じ引数を末尾へ追加してください。" >&2
  ff_wait_cleanup_state
  exit 3
fi
# <<< root-handoff-preflight

# ── 起動ガード: リポジトリルートが一時領域配下の回は即停止する（Issue `#3070` / OBS-507）─
# システム一時領域（TMPDIR / /tmp / /private/tmp / /var/tmp / /private/var/tmp）配下に作った
# worktree から既定一覧（FF_RUN_ALL_CHANGED を含む通常起動）を回すと、13〜25 分走行した末に
# サンドボックス境界や隔離 fixture を検査する suite（adapter-sandbox-contract / adapter-argv-limit 等）が
# 一斉に失敗し、ゲート 1 周を浪費する。起動直後（suite 実行前・dirty ガード前）に物理パス解決後の
# リポジトリルートを検査し、該当時は rc=3 で即停止して一時領域外への作成手順を案内する。
# 明示引数の実行と検査専用モード（宣言ダンプ・登録照合・試算モード FF_RUN_ALL_SELECT_ONLY=1）は対象外。
# 隔離テスト（tests/run-all/verify.sh 等の fixture）や意図した実行は FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 で
# 明示オプトアウトする（1 のみ有効。0 / 空は quiet で無効、それ以外は 1 行警告のうえガード有効）。
ALLOW_TMPDIR_ROOT=0
case "${FF_RUN_ALL_ALLOW_TMPDIR_ROOT:-}" in
  1) ALLOW_TMPDIR_ROOT=1 ;;
  ""|0) ;;
  *)
    echo "⚠️  FF_RUN_ALL_ALLOW_TMPDIR_ROOT=\"${FF_RUN_ALL_ALLOW_TMPDIR_ROOT}\" は解釈できない値です（オプトアウトになるのは 1 のときだけ）。fail-closed 側のガード有効で続行します" >&2
    ;;
esac

ff_tmpdir_is_msys() {
  declare -F ff_host_is_msys >/dev/null 2>&1 && ff_host_is_msys "${OSTYPE:-}"
}

# $1（物理パス）が $2 と同一または配下なら 0（末尾 / 正規化・MSYS 小文字化・-ef 祖先同一性を含む）。
ff_tmpdir_path_is_same_or_under() { # <phys_path> <base>
  local p="$1" b="$2" p_cmp="" b_cmp="" probe=""
  [[ -n "$p" && -n "$b" ]] || return 1
  while [[ "$b" != "/" && "${b%/}" != "$b" ]]; do
    b="${b%/}"
  done
  p_cmp="$p"
  b_cmp="$b"
  if ff_tmpdir_is_msys; then
    p_cmp="$(printf '%s' "$p_cmp" | tr '[:upper:]' '[:lower:]')"
    b_cmp="$(printf '%s' "$b_cmp" | tr '[:upper:]' '[:lower:]')"
  fi
  if [[ "$b_cmp" == "/" ]]; then
    case "$p_cmp" in /*) return 0 ;; esac
    return 1
  fi
  [[ "$p_cmp" == "$b_cmp" ]] && return 0
  case "$p_cmp" in
    "${b_cmp}/"*) return 0 ;;
  esac
  # macOS APFS の大文字小文字非区別パス（/PRIVATE/TMP 等）や bind mount を device/inode 同一性で検出する
  if [[ -e "$b" ]]; then
    probe="$p"
    while [[ -n "$probe" ]]; do
      if [[ -e "$probe" && "$probe" -ef "$b" ]]; then
        return 0
      fi
      case "$probe" in
        /|//|?:|?:/) break ;;
        */*)
          probe="${probe%/*}"
          [[ -n "$probe" ]] || probe="/"
          ;;
        *) break ;;
      esac
    done
  fi
  return 1
}

# リポジトリルート（未所属時は ${SCRIPT_DIR}）の物理パスが一時領域配下なら 0 を返し、
# _tmpdir_guard_root / _tmpdir_guard_match / _tmpdir_guard_err を設定する。
# 物理パス解決に失敗した場合は fail-closed として 0 を返し _tmpdir_guard_err へ理由を書く。
_tmpdir_guard_root=""
_tmpdir_guard_match=""
_tmpdir_guard_err=""
ff_tmpdir_root_check() { # <script_dir>
  local sdir="$1" repo_top="" target="" phys_root="" cand="" ban="" phys_cand=""
  local -a candidates=("/tmp" "/private/tmp" "/var/tmp" "/private/var/tmp")
  _tmpdir_guard_root=""
  _tmpdir_guard_match=""
  _tmpdir_guard_err=""

  # 継承した GIT_* で別リポジトリを誤認させない
  repo_top="$(env \
    -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR \
    -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES -u GIT_PREFIX \
    git -C "$sdir" rev-parse --show-toplevel 2>/dev/null || true)"
  if [[ -n "$repo_top" ]]; then
    target="$repo_top"
  else
    target="$sdir"
  fi
  if ! phys_root="$(CDPATH='' cd -P -- "$target" 2>/dev/null && pwd -P)" || [[ -z "$phys_root" ]]; then
    _tmpdir_guard_root="$target"
    _tmpdir_guard_err="リポジトリルートを物理パスへ解決できません: ${target}"
    return 0
  fi
  _tmpdir_guard_root="$phys_root"

  if [[ -n "${TMPDIR:-}" ]]; then
    candidates+=("${TMPDIR}")
  fi
  if ff_tmpdir_is_msys; then
    [[ -n "${TEMP:-}" ]] && candidates+=("${TEMP}")
    [[ -n "${TMP:-}" ]] && candidates+=("${TMP}")
  fi

  for cand in "${candidates[@]}"; do
    [[ -n "$cand" ]] || continue
    ban="$cand"
    if ff_tmpdir_is_msys; then
      case "$ban" in
        *\\*|[A-Za-z]:/*)
          if command -v cygpath >/dev/null 2>&1; then
            ban="$(cygpath -u -- "$ban" 2>/dev/null || printf '%s' "$ban")"
          else
            ban="${ban//\\//}"
          fi
          ;;
      esac
    fi
    if ff_tmpdir_path_is_same_or_under "$phys_root" "$ban"; then
      _tmpdir_guard_match="$cand"
      return 0
    fi
    if [[ -d "$ban" ]] && phys_cand="$(CDPATH='' cd -P -- "$ban" 2>/dev/null && pwd -P)" && [[ -n "$phys_cand" ]]; then
      if ff_tmpdir_path_is_same_or_under "$phys_root" "$phys_cand"; then
        if [[ "$phys_cand" == "$cand" ]]; then
          _tmpdir_guard_match="$cand"
        else
          _tmpdir_guard_match="${cand} -> ${phys_cand}"
        fi
        return 0
      fi
    fi
  done
  return 1
}

if [[ "$USING_DEFAULT_SCRIPTS" == "1" && "$ALLOW_TMPDIR_ROOT" != "1" && "${FF_RUN_ALL_SELECT_ONLY:-0}" != "1" ]]; then
  if ff_tmpdir_root_check "$SCRIPT_DIR"; then
    _tg_sdir_phys="$(CDPATH='' cd -P -- "$SCRIPT_DIR" 2>/dev/null && pwd -P || true)"
    _tg_plugin_phys=""
    if [[ -n "$_tg_sdir_phys" ]]; then
      _tg_plugin_phys="$(CDPATH='' cd -P -- "${_tg_sdir_phys}/.." 2>/dev/null && pwd -P || true)"
    fi
    _tg_plugin_rel="plugins/ff-dev-toolkit/"
    if [[ -n "$_tg_plugin_phys" && -n "$_tmpdir_guard_root" && -z "$_tmpdir_guard_err" ]]; then
      if [[ "$_tg_plugin_phys" == "$_tmpdir_guard_root" ]]; then
        _tg_plugin_rel=""
      elif [[ "$_tg_plugin_phys" == "${_tmpdir_guard_root}/"* ]]; then
        _tg_plugin_rel="${_tg_plugin_phys#"${_tmpdir_guard_root}/"}/"
      elif [[ -f "${_tg_plugin_phys}/scripts/finish.sh" && ! -d "${_tmpdir_guard_root}/plugins/ff-dev-toolkit" ]]; then
        _tg_plugin_rel=""
      fi
    elif [[ -n "$_tg_plugin_phys" && -f "${_tg_plugin_phys}/scripts/finish.sh" \
      && ! -f "${_tmpdir_guard_root}/plugins/ff-dev-toolkit/scripts/finish.sh" ]]; then
      _tg_plugin_rel=""
    fi
    _tg_finish_rel="${_tg_plugin_rel}scripts/finish.sh"
    _tg_mcp_rel="${_tg_plugin_rel}mcp"
    _tg_runner_rel="${_tg_plugin_rel}tests/run-all.sh"

    _tg_mode_prefix=""
    if [[ "${FF_RUN_ALL_FULL:-0}" == "1" ]]; then
      _tg_mode_prefix="FF_RUN_ALL_FULL=1 "
    elif [[ -n "${FF_RUN_ALL_CHANGED:-}" && "${FF_RUN_ALL_CHANGED}" != "0" ]]; then
      _tg_changed_q="$(printf '%q' "${FF_RUN_ALL_CHANGED}")"
      _tg_mode_prefix="FF_RUN_ALL_CHANGED=${_tg_changed_q} "
    elif [[ "${FF_RUN_ALL_FAST:-}" == "0" ]]; then
      _tg_mode_prefix="FF_RUN_ALL_FAST=0 "
    fi

    if [[ -n "$_tmpdir_guard_err" ]]; then
      echo "✗ 環境が未整備です: ${_tmpdir_guard_err}（suite は 1 つも実行していません）" >&2
    else
      echo "✗ 環境が未整備です: リポジトリルートが一時領域（${_tmpdir_guard_match}）の配下にあるため既定一覧のゲートを実行しません（suite は 1 つも実行していません）" >&2
      echo "    リポジトリルート: ${_tmpdir_guard_root}" >&2
    fi
    echo "  一時領域配下ではサンドボックスの書き込み禁止境界を測れず、隔離 fixture / sandbox 契約の suite が長時間走行の末に失敗します。" >&2
    echo "  一時領域（\$TMPDIR / /tmp / /private/tmp）の外へ worktree を作成して実行してください:" >&2
    echo "    (推奨) 1 コマンド入口: ${_tg_mode_prefix}bash ${_tg_finish_rel} clean-gate" >&2
    echo "    (手動) 例:" >&2
    echo '      git worktree add --detach "$HOME/.config/ff-dev-toolkit/worktrees/gate-$(git rev-parse --short HEAD)" HEAD' >&2
    echo "      npm ci --prefix <worktree>/${_tg_mcp_rel}" >&2
    echo "      ${_tg_mode_prefix}bash <worktree>/${_tg_runner_rel}" >&2
    echo "    ※ 作成先の worktree と gate-record は、finish.sh precheck <PR番号> --gate-record <gate-record パス> とマージ完了まで削除せず保持してください。" >&2
    echo "  テスト fixture の隔離実行など、承知のうえで一時領域配下のまま回す場合のみ FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 を付けて再実行してください。" >&2
    ff_wait_cleanup_state
    exit 3
  fi
fi


# ── 作業ツリーの汚れで既定一覧の起動を止める（fail-closed）───────────────────
# 既定一覧の実行は「このコミットを実測した」という記録（scripts/record-gate-head.sh）を
# 残すためのゲートである。未コミットの編集が残った木で回した結果は**どのコミットに対する
# 実測でもない**ので、記録は `DIRTY=yes` で書かれ、マージ直前の鮮度照合は「判定不能」に
# なる。つまり数分〜十数分かけた実行がまるごと証拠にならない。記録側は実行の**後**に
# しか汚れを知らせないため、無駄が確定してから分かる — その無駄を起動時点で止める。
#
# 散文の規定（docs-template の git-workflow「重い検証ゲートは fix commit へ束ねてから
# 1 回だけ回す」「新規ファイルを追加した回は commit してからゲートを回す」）は既に在るが、
# 発動しない規定は無い規定と同じで、規定の追加後も同型の再発が観測台帳に積まれ続けた。
#
# **判定は記録側と同じ述語で行う**（`git status --porcelain` の stdout が非空 = 汚れ。
# 未追跡ファイルも数える）。ガードと記録で述語がずれると「ガードは通ったのに DIRTY=yes」
# という、いちばん避けたい形が残る。stderr を畳み込まないのも記録側と同じ理由で、
# clean な木でも git が警告を出す環境（submodule の rmdir 警告など。いずれも exit 0）を
# 汚れと誤診断させない。
#
# 対象は**引数なしの既定一覧だけ**。明示引数の実行は元から `partial` として記録されて
# 全件緑へ昇格しないうえ、名指しの部分実行はレビュー対応中の正当な用途である
# （tests/run-all/verify.sh が疑似 suite を渡す口もここに含まれる）。
#
# 置き場所は「suite を 1 つも実行せず、記録も書かない」ことが構造的に成り立つ位置 —
# 登録照合より前で、かつ suite を走らせない検査専用モード（宣言ダンプ・登録照合のみ）の
# 早期 exit より後。検査専用モードは実行も記録もしないので、汚れた木で止める理由が無い。
# `FF_GATE_RECORD=0`（記録を止める指定。後述）の回にもこのガードは掛ける — 記録の
# 有無に関わらず、汚れた木での全件実行はレビュー規定違反で証拠にならない。記録を
# 捨てる試し実行は下の `FF_RUN_ALL_ALLOW_DIRTY=1` を明示すること。
#
# このガードが「起動時点で clean だった」と断定できた回だけ 1 を立てる。終了時の再評価
# （後述）はこの旗が立った回にしか意味を持たない — 起動時から汚れていた回（オプトアウト）で
# 「走行中に汚れた」と言うと嘘になる。
STARTED_CLEAN=0
ALLOW_DIRTY=0
case "${FF_RUN_ALL_ALLOW_DIRTY:-}" in
  1) ALLOW_DIRTY=1 ;;
  ""|0) ;;
  *)
    echo "⚠️  FF_RUN_ALL_ALLOW_DIRTY=\"${FF_RUN_ALL_ALLOW_DIRTY}\" は解釈できない値です（オプトアウトになるのは 1 のときだけ）。fail-closed 側のガード有効で続行します" >&2
    ;;
esac

# 未追跡の計画書（.claude/plans/<名>.md）だけかを判定し、該当する一覧を stdout へ返す（Issue `#3034`）。
# NUL 区切り（-z）と 2>&1 で取得することで、core.quotePath の値や空白を含むファイル名に依存せず、
# かつ git status の失敗や stderr 警告（走査不完全）も fail-closed に従来案内へ倒す。
# 空・非未追跡・.claude/plans/ 直下の *.md 以外（サブディレクトリ・拡張子違い・.md 単体・
# 制御文字含むファイル名）が 1 件でもあれば非 0。一時ファイル・here-doc・here-string 不使用。
ff_collect_untracked_plans_only() {
  local repo_dir="${1:?repo_dir required}"
  (
    git -C "$repo_dir" status --porcelain -z --untracked-files=all 2>&1 \
      && printf '__FF_STATUS_OK__\0'
  ) | {
    local ok=1 found=0 saw_ok=0 list="" rec="" rel="" nl=$'\n'
    while IFS= read -r -d '' rec || [[ -n "$rec" ]]; do
      if [[ "$saw_ok" -eq 1 ]]; then
        ok=0
        continue
      fi
      if [[ "$rec" == "__FF_STATUS_OK__" ]]; then
        saw_ok=1
        continue
      fi
      case "$rec" in
        '?? .claude/plans/'?*.md)
          rel="${rec#'?? .claude/plans/'}"
          if [[ "$rel" == */* || "$rel" == *[[:cntrl:]]* ]]; then
            ok=0
          else
            found=1
            if [[ -n "$list" ]]; then
              list="${list}${nl}${rec}"
            else
              list="$rec"
            fi
          fi
          ;;
        *) ok=0 ;;
      esac
    done
    [[ "$saw_ok" -eq 1 && "$ok" -eq 1 && "$found" -eq 1 ]] || exit 1
    printf '%s\n' "$list"
  }
}

# 未追跡ファイルの除外指定（FF_GATE_RECORD_IGNORE_UNTRACKED。Issue `#3211`）がある回の汚れを、
# 記録器（scripts/record-gate-head.sh --print-dirty）に問い合わせて判定する。起動時の問い合わせ・
# 待機明けの再確認・終了時の再評価・記録が同じ述語で判定するため、除外の規則（追跡ファイルの変更は外さない・
# 未追跡ファイルを 1 ファイルずつ名指す・不正なパターンを止める）をここへ複製しない。
# 指定が無い回は呼ばない（従来の述語 1 回のまま。記録器を持たない fixture 複製でも動く）。
#   成功（rc 0）: GATE_DIRTY_REMAIN … 汚れとして残った porcelain 行（clean なら空）
#                 GATE_DIRTY_IGNORED_N / GATE_DIRTY_IGNORED … 除外した未追跡ファイルの件数 / パス（改行区切り）
#   rc 3: 記録器が無い / rc 1: 判定できない（記録器が stderr へ理由を出す）
ff_gate_dirty_with_ignore() {
  local recorder="$SCRIPT_DIR/../scripts/record-gate-head.sh" q="" d=""
  GATE_DIRTY_REMAIN=""
  GATE_DIRTY_IGNORED_N=0
  GATE_DIRTY_IGNORED=""
  [[ -f "$recorder" ]] || return 3
  q="$(cd "$SCRIPT_DIR" && bash "$recorder" --print-dirty)" || return 1
  d="$(printf '%s\n' "$q" | sed -n 's/^DIRTY=//p' | head -n 1)"
  GATE_DIRTY_IGNORED_N="$(printf '%s\n' "$q" | sed -n 's/^IGNORED_UNTRACKED_COUNT=//p' | head -n 1)"
  case "$GATE_DIRTY_IGNORED_N" in ''|*[!0-9]*) return 1 ;; esac
  GATE_DIRTY_IGNORED="$(printf '%s\n' "$q" | sed -n 's/^IGNORED_UNTRACKED_ENTRY=//p')"
  case "$d" in
    no) ;;
    yes)
      GATE_DIRTY_REMAIN="$(printf '%s\n' "$q" | sed -n 's/^DIRTY_ENTRY=//p')"
      # 汚れと言いながら行が無い出力は解釈できない（clean へ倒さない）
      [[ -n "$GATE_DIRTY_REMAIN" ]] || return 1
      ;;
    *) return 1 ;;
  esac
  return 0
}

# 汚れで止まった回に、未追跡ファイルの除外指定という逃げ道を名指しする。止まった理由が
# 本人の置いている未追跡ファイル（プレビュー設定・素材・別作業の計画書）だけのとき、
# clean な worktree で回し直す（数十分）より安い。
ff_emit_ignore_untracked_hint() {
  echo "  本人が意図して置いている未追跡ファイルなら、FF_GATE_RECORD_IGNORE_UNTRACKED（':' 区切り・リポジトリルート基準の glob）で汚れの判定から外して回せます（除外したパスは鮮度記録と finish.sh precheck の報告に残ります。追跡ファイルの変更は外せません）。" >&2
}

ff_emit_untracked_plans_gate_guidance() {
  echo "  未コミット変更は未追跡の計画書（.claude/plans/*.md）だけです。計画書はリポジトリの方針で版管理の対象であり、.gitignore へは追加しません。" >&2
  echo "  次のどちらかを選んでください:" >&2
  echo "    (1) この作業の計画書なら、commit に含めてから再実行する" >&2
  echo "    (2) 別の作業の計画書なら触れずに、\$TMPDIR の外へ同じ commit の clean な detached worktree を作ってゲートを回し、finish.sh precheck <PR番号> --gate-record <worktree の gate-record パス> で照合する（照合・マージ完了まで worktree と gate-record を消さない）" >&2
  echo "  記録を捨ててよい試し実行なら FF_RUN_ALL_ALLOW_DIRTY=1 を付けて再実行できます。" >&2
}

# 除外指定つきの判定（ff_gate_dirty_with_ignore）を問い合わせ、判定できなければ suite を回さずに
# 止める。起動時の問い合わせと、起動ガードの問い合わせ直しが共有する（止め方と案内を 1 か所に置く）。
ff_gate_dirty_with_ignore_or_exit() {
  local rc=0
  ff_gate_dirty_with_ignore || rc=$?
  [[ "$rc" -ne 0 ]] || return 0
  if [[ "$rc" -eq 3 ]]; then
    echo "✗ FF_GATE_RECORD_IGNORE_UNTRACKED を指定していますが、記録器（scripts/record-gate-head.sh）が見つからないため除外を適用できません（suite は 1 つも実行していません）" >&2
  else
    echo "✗ FF_GATE_RECORD_IGNORE_UNTRACKED を適用した汚れの判定ができません（理由は上の record-gate-head の出力。suite は 1 つも実行していません）" >&2
  fi
  echo "  指定を直すか外してから再実行してください。指定のまま回しても鮮度記録は書けず、前回の記録がそのまま残ります。" >&2
  ff_wait_cleanup_state
  exit 1
}

# 除外指定がある回の「未追跡の計画書だけか」の判定（Issue `#3211`）。状態を読み直さず、記録器が
# 返した残りの行（1 ファイル 1 行）だけを見る — 読み直すと、外したと名指した計画書が停止理由の
# 一覧へ戻る。基準は ff_collect_untracked_plans_only と同じ（.claude/plans/ 直下の <名>.md だけで
# 1 件以上）。記録器の行は core.quotePath=false の porcelain なので、空白などを含むパスは引用符付きに
# なる。その行は計画書と断定せず従来の案内へ倒す（判定を緩めない側）。該当すれば一覧を stdout へ返す。
ff_plans_only_in_lines() {
  printf '%s\n' "${1-}" | {
    local line="" rel="" found=0
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      case "$line" in
        '?? .claude/plans/'?*.md)
          rel="${line#'?? .claude/plans/'}"
          if [[ "$rel" == */* || "$rel" == *[[:cntrl:]]* ]]; then
            exit 1
          fi
          found=1
          ;;
        *) exit 1 ;;
      esac
    done
    [[ "$found" -eq 1 ]]
  } || return 1
  printf '%s\n' "$1"
}

# 未追跡ファイルの除外指定（FF_GATE_RECORD_IGNORE_UNTRACKED。Issue `#3211`）がある回は、既定一覧か・
# FF_RUN_ALL_ALLOW_DIRTY=1 かに関係なく、suite を回す前に記録器へ 1 回問い合わせる。不正なパターンは
# 記録器の parse が拒むので、ここで聞かないと suite を回し終えた後の記録の段で初めて失敗する。
# 記録が書けないと赤い実行でも同じコミットの前回の記録（pass）が残り、マージ前の照合がそれを読む。
# clean な木でも問い合わせる（ここでは指定の検査が目的。起動ガードは自分の status の後に問い合わせ直す）。
GATE_IGNORE_QUERIED=0
if [[ -n "${FF_GATE_RECORD_IGNORE_UNTRACKED:-}" ]]; then
  ff_gate_dirty_with_ignore_or_exit
  GATE_IGNORE_QUERIED=1
fi

if [[ "$USING_DEFAULT_SCRIPTS" == "1" && "$ALLOW_DIRTY" != "1" ]]; then
  # 汚れの判定は**このランナーが在るリポジトリ**へ掛ける（記録側の基準と同じ。呼び出し元の
  # cwd を基準にすると、別リポジトリから起動した回に無関係な木の状態で自分の実行を止める）。
  # --untracked-files=normal を明示して利用者の status.showUntrackedFiles=no に依存させない
  # （scripts/record-gate-head.sh と同じ述語）。
  DIRTY_RC=0
  DIRTY_OUT="$(git -C "$SCRIPT_DIR" status --porcelain --untracked-files=normal 2>/dev/null)" || DIRTY_RC=$?
  if [[ "$DIRTY_RC" -ne 0 ]]; then
    # 失敗した回だけ理由を取りにもう一度呼ぶ（成功経路に余計な実行を足さない）。
    DIRTY_ERR="$(git -C "$SCRIPT_DIR" status --porcelain --untracked-files=normal 2>&1 >/dev/null || true)"
    echo "✗ 作業ツリーが clean かどうかを確認できません（git が無い、またはリポジトリの外）" >&2
    [[ -z "$DIRTY_ERR" ]] || printf '%s\n' "$DIRTY_ERR" | sed 's/^/    /' >&2
    echo "  確認できない木での実行は、鮮度記録が何を実測したのかを言えません。clean と断定せずに停止します。" >&2
    echo "  意図した実行なら FF_RUN_ALL_ALLOW_DIRTY=1 を付けて再実行してください（記録は判定不能になります）。" >&2
    ff_wait_cleanup_state
    exit 1
  fi
  # 未追跡ファイルの除外指定がある回は、記録器と同じ述語の残りで判定し直す（Issue `#3211`）。
  # ここで外さないと「記録なら DIRTY=no になる木」をガードが止め、除外の指定が働かない。
  # 起動時の問い合わせの結果は流用しない: その後この status までの間に木が変わると、古い結果で
  # 直近の変更（追跡ファイルの変更を含む）を捨てる。この status が汚れを返した回だけ問い合わせ直す
  # （clean なら外すものも無い）。
  if [[ "$GATE_IGNORE_QUERIED" -eq 1 && -n "$DIRTY_OUT" ]]; then
    ff_gate_dirty_with_ignore_or_exit
    DIRTY_OUT="$GATE_DIRTY_REMAIN"
    if [[ "$GATE_DIRTY_IGNORED_N" -gt 0 ]]; then
      echo "○ FF_GATE_RECORD_IGNORE_UNTRACKED に一致した未追跡ファイル ${GATE_DIRTY_IGNORED_N} 件を汚れの判定から外しました（鮮度記録と finish.sh precheck の報告に残ります）" >&2
      printf '%s\n' "$GATE_DIRTY_IGNORED" | sed -n '1,20p' | sed 's/^/    /' >&2
      if [[ "$GATE_DIRTY_IGNORED_N" -gt 20 ]]; then
        echo "    … 他 $(( GATE_DIRTY_IGNORED_N - 20 )) 件" >&2
      fi
    fi
  fi
  if [[ -n "$DIRTY_OUT" ]]; then
    echo "✗ 未コミットの変更がある作業ツリーでは既定一覧のゲートを実行しません（suite は 1 つも実行していません）" >&2
    # 未追跡ディレクトリの畳み込み（?? .claude/plans/）と空白・非 ASCII クォートを避けてファイル単位で判定する。
    DIRTY_ALL_OUT=""
    DIRTY_PLANS_ONLY=0
    # 除外指定がある回は、記録器が返した残りだけで計画書かを判定する（ff_plans_only_in_lines の注記）
    if [[ "$GATE_IGNORE_QUERIED" -eq 1 ]]; then
      if DIRTY_ALL_OUT="$(ff_plans_only_in_lines "$DIRTY_OUT")"; then
        DIRTY_PLANS_ONLY=1
        DIRTY_SHOW="$DIRTY_ALL_OUT"
      else
        DIRTY_SHOW="$DIRTY_OUT"
      fi
    elif DIRTY_ALL_OUT="$(ff_collect_untracked_plans_only "$SCRIPT_DIR")"; then
      DIRTY_PLANS_ONLY=1
      DIRTY_SHOW="$DIRTY_ALL_OUT"
    else
      DIRTY_SHOW="$DIRTY_OUT"
    fi
    # 一覧は先頭 20 行で打ち切る。数百件の未追跡ファイルで案内文が流れると、
    # 「なぜ止まったか」より「何が汚れているか」の羅列だけが残る。
    printf '%s\n' "$DIRTY_SHOW" | sed -n '1,20p' | sed 's/^/    /' >&2
    DIRTY_N="$(printf '%s\n' "$DIRTY_SHOW" | sed -n '$=')"
    if [[ "${DIRTY_N:-0}" -gt 20 ]]; then
      echo "    … 他 $(( DIRTY_N - 20 )) 件" >&2
    fi
    echo "  汚れた木で測った結果はどのコミットに対する実測でもなく、鮮度記録は DIRTY=yes で書かれます（マージ直前の照合は「判定不能」）。" >&2
    if [[ "$DIRTY_PLANS_ONLY" -eq 1 ]]; then
      ff_emit_untracked_plans_gate_guidance
    else
      echo "  変更をコミットしてから再実行してください。" >&2
      echo "  記録を捨ててよい試し実行なら FF_RUN_ALL_ALLOW_DIRTY=1 を付けて再実行できます。" >&2
    fi
    ff_emit_ignore_untracked_hint
    ff_wait_cleanup_state
    exit 1
  fi
  STARTED_CLEAN=1
fi

# 既定一覧で走らせるときだけ照合する（明示引数の実行は部分実行が正当な用途）。
if [[ "$USING_DEFAULT_SCRIPTS" == "1" ]]; then
  check_suite_registration || { ff_wait_cleanup_state; exit 1; }
fi

# ── 起動ガード: 同梱 MCP の依存が無い回は「環境の未整備」として止める ──────────────
# 置き場所は登録照合の**後ろ**。登録漏れ検査は環境に依存しない変更起因の赤なので、依存が
# 揃っていないというだけで見えなくなると「環境の赤と変更起因の赤を分ける」という趣旨と
# 逆向きの副作用になる。照合は suite を 1 つも実行せず記録も書かないので、後ろへ置いても
# 「止まった回は何も実行していない」は保たれる。
# 判定対象は mcp パッケージのディレクトリ 1 点から導く。ここで一度だけ解決して末尾の案内行と
# 共有する（二重に解決すると、片方だけ上書きが効く回が生まれる）。
#
# **node_modules のパスを受け取って親を `${var%/*}` で導出する形は採らない**。あれは文字列手術
# であって親ディレクトリの導出ではなく、末尾スラッシュ（シェル補完が付ける）やスラッシュを含まない
# 相対名では「親 = 自分」になって package.json が見つからず、ガードが**無音で外れる**。事故で
# 成立するうえ、倒れる向きが「黙って通す」なので気づけない。
MCP_DIR="${FF_RUN_ALL_MCP_DIR:-$SCRIPT_DIR/../mcp}"
MCP_NODE_MODULES="$MCP_DIR/node_modules"
# 末尾の簡易案内で使うセンチネル。起動可否は下の npm ls で直接依存全体を検査する。
MCP_ESBUILD="$MCP_NODE_MODULES/.bin/esbuild"
# npm ls は package.json の要求範囲と展開済み直接依存を照合する（lock の完全一致検査ではない）。
# lock 不在は npm ci で復元できないので判定不能として止める。
# ACE-1327-2: production / omit / package-lock-only / global の設定による検査対象の変化を防ぐ。
mcp_dependency_preflight() {
  if ! command -v npm >/dev/null 2>&1; then
    echo "npm が PATH にありません（依存の判定不能）"
    return 1
  fi
  if [[ ! -r "$MCP_DIR/package-lock.json" ]]; then
    echo "package-lock.json が無いか読めません: $MCP_DIR/package-lock.json（依存の判定不能）"
    return 1
  fi
  npm ls --prefix "$MCP_DIR" --depth=0 --include=dev --include=optional --include=peer \
    --package-lock-only=false --global=false \
    --json=false --parseable=false --long=false --color=false 2>&1
}
# 上書きは検査専用の口である。この PR 以前は末尾の案内 1 行しか動かさなかったが、いまは
# **既定一覧を起動するかどうか**を決める。黙って効かせると無音の迂回路になるので 1 行名乗る
# （suite は実パスを読み続けるため、上書きした回の赤 / skip はそのまま出る）。
if [[ -n "${FF_RUN_ALL_MCP_DIR:-}" ]]; then
  echo "⚠️  FF_RUN_ALL_MCP_DIR で依存判定の対象を上書きしています: ${MCP_DIR}（起動ガードと末尾の案内だけが動きます。suite は実パスを読みます）" >&2
fi
ALLOW_MISSING_MCP_DEPS=0
case "${FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS:-}" in
  1) ALLOW_MISSING_MCP_DEPS=1 ;;
  ""|0) ;;
  *)
    echo "⚠️  FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=\"${FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS}\" は解釈できない値です（オプトアウトになるのは 1 のときだけ）。fail-closed 側のガード有効で続行します" >&2
    ;;
esac

if [[ "$USING_DEFAULT_SCRIPTS" == "1" && "$ALLOW_MISSING_MCP_DEPS" != "1" \
      && -f "$MCP_DIR/package.json" ]] && ! MCP_DEPS_DIAGNOSTIC="$(mcp_dependency_preflight)"; then
  echo "✗ 環境が未整備です: 同梱 MCP の依存が揃っていないため既定一覧を実行しません（suite は 1 つも実行していません）" >&2
  if [[ -d "$MCP_NODE_MODULES" ]]; then
    echo "    依存は展開されていますが依存照合に失敗しました: $MCP_NODE_MODULES" >&2
  else
    echo "    見つからないパス: $MCP_NODE_MODULES" >&2
  fi
  printf '%s\n' "$MCP_DEPS_DIAGNOSTIC" >&2
  echo "  次を実行してから回し直してください: npm ci --prefix plugins/ff-dev-toolkit/mcp" >&2
  echo "  依存を入れずに回す意図なら FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=1 を付けて再実行してください（従来どおり赤 / skip のまま進みます）。" >&2
  # 終了コードは suite の失敗（1）と分ける。この Epic の主題は「環境の赤と変更起因の赤を
  # 区別できる形にする」ことなので、機械が読む唯一の信号を同値にしたままでは、判定コストを
  # 人間から機械読者へ移すだけになる。3 = 前提が整っていないため実行しなかった。
  # （dirty tree ガードの 1 は既存互換のため据え置き。鮮度の分類とまとめて扱う）
  ff_wait_cleanup_state
  exit 3
fi

# ── 実行モードの解決（既定は高速モード。ADR-034）──────────────────────────────
# `-selftest` サフィックスを持ち、かつ対になる本体 suite が実在する suite を実行対象から
# 除外する（背景・トレードオフはヘッダー参照）。登録漏れ検査（check_suite_registration）は
# 既定一覧そのものへ掛ける必要があるため、この除外は照合の**後**に行う。除外した suite は
# SKIPPED に一切現れないので、REQUIRED_SUITES の必須 skip 判定（SKIPPED だけを走査する）
# とは構造的に競合しない。
FAST_MODE=1
FAST_EXCLUDED=()
FAST_KEPT_SELFTEST=()

# 値の解釈は両変数とも「1 との完全一致でのみ有効」。`0` と空値は **quiet**（警告を出さない）で、
# それ以外の非空値（`true` / `2` など）だけ「利用者の意図と挙動の乖離」として 1 行警告し、
# 挙動を fail-safe 側（全 suite 実行）へ倒す。
#
# ※ **quiet であることと「既定へ落ちる」ことは別軸**。FF_RUN_ALL_FAST=0 は quiet だが全件実行を
#    能動的に選ぶし、FF_RUN_ALL_FULL=0 は quiet で既定（高速モード）のままになる。
#
# 状態は 3 つに分ける。「不正値だから全件へ倒した」を「FF_RUN_ALL_FULL=1 の明示」と同じ変数へ
# 畳むと、矛盾警告が利用者の設定していない `FULL=1` を事実として述べてしまう。
FULL_EXPLICIT=0        # FF_RUN_ALL_FULL=1 の明示。矛盾警告の発火条件にだけ使う
FAST_EXPLICIT=0        # FF_RUN_ALL_FAST=1 の明示。明示引数への除外適用の可否にも使う
FULL_RUN_REQUESTED=0   # 全件実行の要求。入口は上の 2 変数の値ごとに複数ある
case "${FF_RUN_ALL_FULL:-}" in
  1) FULL_EXPLICIT=1; FULL_RUN_REQUESTED=1 ;;
  ""|0) ;;
  *)
    echo "⚠️  FF_RUN_ALL_FULL=\"${FF_RUN_ALL_FULL}\" は解釈できない値です（全件実行になるのは 1 のときだけ）。fail-safe 側の全 suite 実行で続行します" >&2
    FULL_RUN_REQUESTED=1
    ;;
esac

# FF_RUN_ALL_FAST は既定反転（ADR-034）後も後方互換の入口として残す。`0` は「明示的に高速
# モードでない」= 全件実行として扱う（空値と等価に扱わない理由はヘッダー）。
case "${FF_RUN_ALL_FAST:-}" in
  1) FAST_EXPLICIT=1 ;;
  "") ;;
  0) FULL_RUN_REQUESTED=1 ;;
  *)
    echo "⚠️  FF_RUN_ALL_FAST=\"${FF_RUN_ALL_FAST}\" は解釈できない値です（高速モードになるのは 1 のときだけ）。fail-safe 側の全 suite 実行で続行します" >&2
    FULL_RUN_REQUESTED=1
    ;;
esac

# 矛盾する指定は黙って一方を採らない。挙動は fail-safe 側（全 suite 実行）。
# **両方が明示的な `1` のときだけ**鳴らす — 不正値経由で立った全件要求をここで拾うと、
# 利用者が書いていない `FULL=1` を事実として述べる警告になる。
if [[ "$FULL_EXPLICIT" == "1" && "$FAST_EXPLICIT" == "1" ]]; then
  echo "⚠️  FF_RUN_ALL_FULL=1 と FF_RUN_ALL_FAST=1 が同時に指定されています（矛盾）。fail-safe 側の全 suite 実行を採ります" >&2
fi

# ── 変更ベースの部分ゲート（FF_RUN_ALL_CHANGED。ADR-062。背景はヘッダー）──────────
# 契約面の名簿は 2 種類ある。**名簿の正本はここ**（docs/04-quality/TESTING.md は配列名を参照し、
# 中身を書き写さない）。末尾が `/` の要素はその配下すべて、それ以外は完全一致で照合する。
# 共通の前提は「ここを変えると、字面の交差だけでは影響先を言い切れない」こと。言い切れない
# 理由が違うので、倒す先を分ける（ADR-095）。
#
# 1) 実行基盤の契約面 → 全件へ倒す。hook 登録は多数の suite が間接的に読み、CI 定義と共有依存は
#    全 suite の実行条件になる。影響先は suite の集合全体で、絞れない。
#    ランナー（この run-all.sh）と共有 lib（tests/lib のシェル）はここに載せない（Issue `#3006`。ADR-096）:
#    - ランナーはブラックボックスとして扱う。変更ではランナー自身の suite（run-all。1,000 件超の自己検証）と、
#      run-all.sh を参照する suite を選ぶ。ランナーが名指す lib の変更も同じ扱い。ここにある名簿と選択の
#      規則の変更も、ランナー自身の変更として自己検証（case 47）が名簿の中身と規則を固定する
#    - 共有 lib の変更は、その lib の名前に触れるファイルへ（推移的に）広げてから字面の照合・依存の宣言に
#      当てる（tests/changed-select/select.sh の users）。利用側をすべて選び、公開関数の指紋では絞らない
#    - tests/lib のシェル以外の共有ファイル（git-isolated.gitconfig は全 suite の GIT_CONFIG_GLOBAL。awk・tsv は
#      lib が読む）は名前の辺で利用側をたどれないので、CHANGED_FULL_PLUGIN_NONSHELL_DIRS で全件へ倒す
#    選択の仕組み自身（tests/changed-select/）の変更は全件で測る（選択の誤りを、その変更を含む PR の
#    部分ゲートでは観測できない）。
#
# プラグインルート（tests/ の親）からの相対パス:
# 要素は引用符で囲む（行頭の素の `tests/run-all.sh` はゲート起動の静的検査〔tests/lib/exit-code-guard.sh〕
# から起動行に見える）。
CHANGED_FULL_PLUGIN_PATHS=(
  "tests/changed-select/"
  "hooks/hooks.json"
  "hooks/guard-credential-output.sh"
  "hooks/guard-checkout-restore.sh"
  "mcp/package.json"
  "mcp/package-lock.json"
  # 時間予算（Issue `#3005`）の基線と判定 CLI は、全 suite の判定に効く。基線だけを縮める変更を
  # 部分ゲートで通すと、縮めた suite を測らないまま通り、後の全件ゲートで初めて赤になる
  "tests/time-budget/"
)
# 配下の .sh / .bash 以外を全件へ倒すディレクトリ（プラグインルートからの相対パス。末尾 `/`）。配下のシェルは
# 利用側の逆引きで選ぶ:
CHANGED_FULL_PLUGIN_NONSHELL_DIRS=(
  "tests/lib/"
)
# リポジトリルートからの相対パス:
CHANGED_FULL_REPO_PATHS=(
  "scripts/release-dev-toolkit.sh"
  "scripts/sync-dev-toolkit-to-public.sh"
  ".github/workflows/"
  ".github/actions/"
)
# 2) 文書契約面 → 字面の交差 + 文書横断 suite の束。docs-template の文書と root の 2 入口は契約文の
#    正本として節単位・文言単位で横断参照される。影響先は「その文書を名指す suite」（字面の交差が
#    拾う）と「文書の集合そのものを入力に取る検査」（下の束）で、実装を実行する suite までは及ばない。
#
# プラグインルートからの相対パス:
CHANGED_DOC_PLUGIN_PATHS=(
  "docs-template/"
)
# 上のディレクトリ要素（末尾 `/`）の配下で、文書として扱う拡張子。配布テンプレートは文書のほかに
# 実行コード（scripts/ の TypeScript・シェル）と設定も同梱していて、それらは他の suite が import・
# 実行する（例: scripts/ace の履歴解析を別ディレクトリのスクリプトが import する）。字面の交差と
# 束だけでは影響先を言い切れないので、配下でも文書でないファイルは実行基盤の契約面として全件へ倒す。
# この名簿が空なら、配下のファイルはすべて全件へ倒れる。
CHANGED_DOC_FILE_SUFFIXES=(
  ".md"
)
# リポジトリルートからの相対パス:
CHANGED_DOC_REPO_PATHS=(
  "AGENTS.md"
)
# 文書契約面の変更で必ず選ぶ suite（suite のディレクトリ名）。入れる基準は「検査の入力が、名指しの
# ファイルではなく文書の集合である」こと — 追跡下の Markdown 全体・入口の対・節参照の飛び先・版の
# claim と変更一覧の突き合わせ・公開同期対象の走査。字面の交差で既に選ばれる suite も入れてある
# （交差は suite が token を書き換えると黙って外れるので、文書契約面では名指しで下限を固定する）。
# 名前は登録一覧に実在しなければならない: 改名・削除で 1 つでも欠けた回は全件へ倒す（少なく回す
# 側へ倒さない）。束の全要素が登録一覧に在ることは tests/run-all/cases/changed-selection-live.sh が固定する。
CHANGED_DOC_SUITES=(
  "repository-test-contracts"
  "docs-gates"
  "section-ref-existence"
  "host-route-parity"
  "markdownlint"
  "sync-forbidden-patterns"
  "skill-count-consistency"
  "shared-version-convergence"
  "changelog-fragments"
  "docs-version-changelog"
  "docs-template-frontmatter"
  "docs-template-portability"
  "docs-fact-drift"
)
# 3) 変更ベースの選択に入れない suite（suite のディレクトリ名）。入れる基準は「このランナーからは、
#    環境に関係なく常に suite ごと skip する」こと。選んでも検査は 1 件も走らず、skip が 1 件でも
#    混じった部分実行は COVERS_DIFF を残さない（fail-closed）ので、選択に残すと、その suite と字面が
#    交差する変更は何度回しても「差分を覆った」と記録できない（公開検査はプラグインルートそのものを
#    参照するので、プラグイン配下のすべての変更と交差する）。全件ゲートでもその suite は回らない
#    （公開同期の gate 段が明示起動で回す）ので、外しても全件に対して覆う範囲は減らない。
#    依存の不在など環境都合で skip する suite は入れない — 回せる環境では回るので、skip の
#    fail-closed を保つ。明示起動の指定がある回は、suite が回りうるので外さない（判定は
#    ff_changed_never_runs。CI などで suite が別の理由で skip した回は、従来どおり印が付かない）。
#    名簿と suite 側の分岐の対応は tests/run-all/cases/changed-selection-live.sh（47-P）が固定する。
CHANGED_NEVER_RUN_SUITES=(
  "public-layout"
)

CHANGED_MODE=0              # 1 = 変更ベースの選択で SCRIPTS を絞った
CHANGED_REQUESTED=0         # 1 = 変更ベースの選択を試みた（全件へ倒した回も含む）。回し直しの案内の前置に使う
PRE_CHANGED_SCRIPTS=()      # ff_changed_select 実行前の SCRIPTS 退避（待機明け再選択用）
CHANGED_FALLBACK_REASON=""  # 空でなければ全件へ倒した理由
CHANGED_BASE_LABEL=""
CHANGED_BASE_SHA=""         # 解決済みの base コミット SHA（40 桁小文字 16 進。全件フォールバック時は空）
CHANGED_FILE_COUNT=0
CHANGED_REGISTERED=0
CHANGED_EVIDENCE=()
CHANGED_DOC_HIT=""          # 文書契約面に触れた最初の変更パス（空なら非該当。全件フォールバック時も空）
CHANGED_DOC_ADDED=0         # 字面の交差では選ばれず、束として足した suite の件数
CHANGED_NEVER_RUN_DROPPED=() # 字面の交差では選ばれたが、CHANGED_NEVER_RUN_SUITES により選択から外した suite
CHANGED_USERS=()            # source の逆引きで足したパス（`<利用側のパス>\t<元の変更パス>`。Issue `#3006`）

ff_changed_fallback() { # <理由>
  CHANGED_FALLBACK_REASON="$1"
  CHANGED_BASE_SHA=""
  CHANGED_DOC_HIT=""
  CHANGED_DOC_ADDED=0
  CHANGED_NEVER_RUN_DROPPED=()
  CHANGED_USERS=()
  FULL_RUN_REQUESTED=1
}

# このランナーからは常に suite ごと skip する suite か（0 = そうなので、変更ベースの選択に入れない）。
# 名簿に名前があるだけでは外さない: 「常に skip する」条件を下に書いた名前だけを外し、条件を
# 書いていない名前・明示起動の指定がある回は選択に残す（多く回す側）。
ff_changed_never_runs() { # <suite 名>
  local n
  for n in ${CHANGED_NEVER_RUN_SUITES[@]+"${CHANGED_NEVER_RUN_SUITES[@]}"}; do
    [[ "$n" == "$1" ]] || continue
    case "$n" in
      public-layout)
        # tests/public-layout/verify.sh の先頭の分岐と同じ条件。どちらかの明示起動の指定が
        # ある回は suite が回りうるので、選択に残す。
        if [[ "${FF_RUN_PUBLIC_LAYOUT:-}" != "1" && -z "${FF_PUBLIC_LAYOUT_SUITES:-}" ]]; then
          return 0
        fi
        return 1
        ;;
    esac
    return 1
  done
  return 1
}

# 参照パスの導出は tests/changed-select/select.sh の derive が受け持つ（Issue `#3006`。導出規則・依存の宣言の
# 書式の正本は同ファイルのヘッダ）。出力は走査した suite ごとに 1 行 `S<TAB>名前<TAB>根拠` / `R<TAB>名前`。
# 環境変数で入力を渡す: FF_CHG_FILES（改行区切りの変更パス。リポジトリルート相対）/ FF_CHG_TESTS_PREFIX
# （tests/ のリポジトリルート相対接頭辞）/ FF_CHG_TESTS_DIR（tests/ の実パス）/ FF_CHG_PLUGIN_PREFIX
# （プラグインルートのリポジトリルート相対接頭辞）。CLI が無い・読めない回は非 0 で返り、呼び出し側が
# 全件へ倒す（少なく回す側へ倒さない）。
ff_changed_derive() { # <走査するファイル>...
  [[ -r "$SCRIPT_DIR/changed-select/select.sh" ]] || return 2
  bash "$SCRIPT_DIR/changed-select/select.sh" derive "$@"
}

# 文書契約面のディレクトリ要素の配下で、文書として扱うファイルか（拡張子の名簿との後方一致）。
ff_changed_is_doc_file() { # <変更パス>
  local s
  for s in ${CHANGED_DOC_FILE_SUFFIXES[@]+"${CHANGED_DOC_FILE_SUFFIXES[@]}"}; do
    if [[ -n "$s" && "$1" == *"$s" ]]; then
      return 0
    fi
  done
  return 1
}

ff_changed_surface_hit() { # <変更パス> <名簿の要素（リポジトリルート相対に解決済み）>
  if [[ "$2" == */ ]]; then
    [[ "$1" == "$2"* ]]
  else
    [[ "$1" == "$2" ]]
  fi
}

# 変更ベースの選択を行う。成功すれば CHANGED_MODE=1 と SCRIPTS の絞り込み、解決できなければ
# ff_changed_fallback で全件実行へ倒す（理由付き）。
ff_changed_select() { # <FF_RUN_ALL_CHANGED の値>
  local req="$1" top top_abs plugin_abs plugin_rel base_ref base_sha mb files extra p e
  local derive_files alias_entry alias_from="" entry_changed=0 users_out runner_rel runner_hit
  local script name found line derive_out
  local doc_hit="" doc_elem="" doc_e="" doc_name doc_matched=0 doc_added=0 doc_missing=""
  local -a scan_files=() selected=() derived_names=() derived_evs=()
  if [[ "$req" == -* ]]; then
    ff_changed_fallback "base の指定を解釈できない（先頭が -）: ${req}"
    return 0
  fi
  top="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)" || top=""
  if [[ -z "$top" ]] || ! top_abs="$(cd "$top" 2>/dev/null && pwd -P)"; then
    ff_changed_fallback "ランナーが在る git リポジトリを解決できない"
    return 0
  fi
  plugin_abs="$(cd "$SCRIPT_DIR/.." && pwd -P)"
  if [[ "$plugin_abs" == "$top_abs" ]]; then
    plugin_rel=""
  elif [[ "$plugin_abs" == "$top_abs"/* ]]; then
    plugin_rel="${plugin_abs#"$top_abs"/}/"
  else
    ff_changed_fallback "プラグインルートがリポジトリの外にある: ${plugin_abs}"
    return 0
  fi
  # 試算モード（FF_RUN_ALL_SELECT_ONLY=1 と FF_RUN_ALL_CHANGED_FILES_FROM=<ファイル>。Issue `#3006`）は、変更一覧を
  # git の差分ではなくファイルから読む。過去の PR の変更一覧へ今の選択を当てて、回す秒数を見積もるための口
  # （tests/changed-select/simulate.sh が使う）。base は解決せず、印（COVERS_DIFF）も残らない。ゲートの選択には
  # 使わない — 試算モードでない回に指定されたら、注入を無視せず全件へ倒す（少なく回す側へ倒さない）。
  if [[ -n "${FF_RUN_ALL_CHANGED_FILES_FROM:-}" ]]; then
    if [[ "${FF_RUN_ALL_SELECT_ONLY:-}" != "1" ]]; then
      ff_changed_fallback "FF_RUN_ALL_CHANGED_FILES_FROM は試算モード（FF_RUN_ALL_SELECT_ONLY=1）でだけ使える"
      return 0
    fi
    if ! files="$(cat -- "$FF_RUN_ALL_CHANGED_FILES_FROM" 2>/dev/null)"; then
      ff_changed_fallback "注入した変更一覧を読めない: ${FF_RUN_ALL_CHANGED_FILES_FROM}"
      return 0
    fi
    CHANGED_BASE_LABEL="注入した変更一覧（試算モード）"
    base_sha=""
  else
    if [[ "$req" == "1" ]]; then
      base_ref="$(git -C "$top_abs" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" || base_ref=""
      if [[ -z "$base_ref" ]]; then
        ff_changed_fallback "base の略記 1 が指す origin/HEAD が未設定（git remote set-head origin --auto で置ける。base を直接渡してもよい）"
        return 0
      fi
    else
      base_ref="$req"
    fi
    base_sha="$(git -C "$top_abs" rev-parse --verify --quiet "${base_ref}^{commit}" 2>/dev/null)" || base_sha=""
    if [[ -z "$base_sha" ]]; then
      ff_changed_fallback "base をコミットへ解決できない: ${base_ref}"
      return 0
    fi
    mb="$(git -C "$top_abs" merge-base "$base_sha" HEAD 2>/dev/null)" || mb=""
    if [[ -z "$mb" ]]; then
      ff_changed_fallback "base と HEAD の merge-base を取れない（浅い clone では履歴が要る）: ${base_ref}"
      return 0
    fi
    CHANGED_BASE_LABEL="${base_ref}（merge-base ${mb:0:12}）"
    # 作業ツリーとの差分（未コミットの追跡済み変更も含む）+ 未追跡ファイル。既定一覧は dirty
    # ガードで clean を要求するので通常は committed 差分に等しいが、FF_RUN_ALL_ALLOW_DIRTY=1 の
    # 回に未コミット分を選択から落とさないため作業ツリーと比べる。改名は旧パスも選択に効くよう
    # 削除 + 追加に分ける（--no-renames）。
    if ! files="$(git -C "$top_abs" -c core.quotePath=false diff --name-only --no-renames "$mb" -- 2>/dev/null)"; then
      ff_changed_fallback "変更ファイル一覧を取得できない（git diff が失敗）"
      return 0
    fi
    if ! extra="$(git -C "$top_abs" -c core.quotePath=false ls-files --others --exclude-standard 2>/dev/null)"; then
      ff_changed_fallback "未追跡ファイル一覧を取得できない（git ls-files が失敗）"
      return 0
    fi
    if [[ -n "$extra" ]]; then
      files="${files:+${files}$'\n'}${extra}"
    fi
  fi
  CHANGED_FILE_COUNT=0
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    CHANGED_FILE_COUNT=$((CHANGED_FILE_COUNT + 1))
    for e in "${CHANGED_FULL_PLUGIN_PATHS[@]}"; do
      if ff_changed_surface_hit "$p" "${plugin_rel}${e}"; then
        ff_changed_fallback "実行基盤の契約面に触れる変更: ${p}（CHANGED_FULL_PLUGIN_PATHS の ${e}）"
        return 0
      fi
    done
    for e in ${CHANGED_FULL_PLUGIN_NONSHELL_DIRS[@]+"${CHANGED_FULL_PLUGIN_NONSHELL_DIRS[@]}"}; do
      if ff_changed_surface_hit "$p" "${plugin_rel}${e}" && [[ "$p" != *.sh && "$p" != *.bash ]]; then
        ff_changed_fallback "実行基盤の契約面に触れる変更: ${p}（CHANGED_FULL_PLUGIN_NONSHELL_DIRS の ${e}。シェル以外の共有ファイルは利用側をたどれない）"
        return 0
      fi
    done
    for e in "${CHANGED_FULL_REPO_PATHS[@]}"; do
      if ff_changed_surface_hit "$p" "$e"; then
        ff_changed_fallback "実行基盤の契約面に触れる変更: ${p}（CHANGED_FULL_REPO_PATHS の ${e}）"
        return 0
      fi
    done
    # 文書契約面は覚えるだけで return しない。後ろの変更が実行基盤の契約面なら、上の 2 つの
    # 照合が全件へ倒す（文書と実行基盤を同時に変えた回を、並び順で文書側へ倒さない）。
    # 照合は変更ごとに行う — ディレクトリ要素の配下にある文書でないファイルは、文書契約面を
    # 既に見つけた後でも全件へ倒す。
    doc_elem=""
    doc_e=""
    for e in ${CHANGED_DOC_PLUGIN_PATHS[@]+"${CHANGED_DOC_PLUGIN_PATHS[@]}"}; do
      if ff_changed_surface_hit "$p" "${plugin_rel}${e}"; then
        doc_elem="CHANGED_DOC_PLUGIN_PATHS の ${e}"
        doc_e="$e"
        break
      fi
    done
    if [[ -z "$doc_elem" ]]; then
      for e in ${CHANGED_DOC_REPO_PATHS[@]+"${CHANGED_DOC_REPO_PATHS[@]}"}; do
        if ff_changed_surface_hit "$p" "$e"; then
          doc_elem="CHANGED_DOC_REPO_PATHS の ${e}"
          doc_e="$e"
          break
        fi
      done
    fi
    if [[ -n "$doc_elem" ]]; then
      if [[ "$doc_e" == */ ]] && ! ff_changed_is_doc_file "$p"; then
        ff_changed_fallback "実行基盤の契約面に触れる変更: ${p}（${doc_elem} の配下だが、CHANGED_DOC_FILE_SUFFIXES の文書ではない）"
        return 0
      fi
      [[ -n "$doc_hit" ]] || doc_hit="${p}（${doc_elem}）"
    fi
  done < <(printf '%s\n' "$files")
  # 文書契約面に触れたのに束が空なら、字面の交差だけで通すことになる。束の書式変更（配列を
  # 読めない・全要素を消した）を「足すものが無い」へ倒さず、全件へ倒す。
  if [[ -n "$doc_hit" && "${#CHANGED_DOC_SUITES[@]}" -eq 0 ]]; then
    ff_changed_fallback "文書契約面に触れる変更だが、文書横断 suite の束（CHANGED_DOC_SUITES）が空: ${doc_hit}"
    return 0
  fi

  # multi-agent.sh の構成ファイル（scripts/lib/multi-agent-*.sh。入口が開始時に source する本体。
  # ADR-075）の変更は、入口 scripts/multi-agent.sh の変更としても交差させる。入口を名指して実走し
  # 本文を読む suite は構成ファイルの path を持たないので、そのままでは選ばれない。根拠の行には
  # 実際に変わった構成ファイルを出す。
  derive_files="$files"
  alias_entry="${plugin_rel}scripts/multi-agent.sh"
  while IFS= read -r p; do
    case "$p" in
      "$alias_entry") entry_changed=1 ;;
      "${plugin_rel}scripts/lib/multi-agent-"*.sh) [[ -n "$alias_from" ]] || alias_from="$p" ;;
    esac
  done < <(printf '%s\n' "$files")
  if [[ -n "$alias_from" && "$entry_changed" -eq 0 ]]; then
    derive_files="${derive_files}"$'\n'"${alias_entry}"
  else
    alias_from=""
  fi

  # 共有 lib・hook・スクリプト（.sh / .bash）の変更は、その名前に（推移的に）触れるファイルへ広げてから
  # 導出へ渡す（Issue `#3006`。select.sh の users）。全件へ倒すかの判定（上の名簿）には広げた分を使わない。
  # ランナーが名指す lib の変更では run-all.sh が利用側に入り、下のランナーの規則へつながる。
  # 根拠の行には、広げた先のパスに「<元の変更> を名指す」を添える。
  if [[ "$CHANGED_FILE_COUNT" -gt 0 ]]; then
    if ! users_out="$(printf '%s\n' "$files" | bash "$SCRIPT_DIR/changed-select/select.sh" users --root "$top_abs" --plugin-prefix "$plugin_rel")"; then
      ff_changed_fallback "利用側の逆引き（tests/changed-select/select.sh users）に失敗した"
      return 0
    fi
    while IFS=$'\t' read -r p e; do
      [[ -n "$p" && -n "$e" ]] || continue
      derive_files="${derive_files}"$'\n'"${p}"
      CHANGED_USERS+=("${p}"$'\t'"${e}")
    done < <(printf '%s\n' "$users_out")
  fi
  # ランナー（この run-all.sh）はブラックボックスとして扱う。直接の変更か、ランナーが source する lib の
  # 変更で利用側に run-all.sh が入った回は、ランナー自身の suite（run-all）を必ず選ぶ。
  runner_rel="${plugin_rel}tests/run-all.sh"
  runner_hit=""
  while IFS= read -r p; do
    [[ "$p" == "$runner_rel" ]] && { runner_hit="$p"; break; }
  done < <(printf '%s\n' "$derive_files")

  CHANGED_REGISTERED="${#SCRIPTS[@]}"
  if [[ "$CHANGED_FILE_COUNT" -gt 0 ]]; then
    while IFS= read -r p; do
      [[ -n "$p" ]] && scan_files+=("$p")
    done < <(bash "$SCRIPT_DIR/changed-select/select.sh" scan "$SCRIPT_DIR" 2>/dev/null)
    # 走査する集合は select.sh の scan が決める（宣言の照合 check と同じ集合を読む）
    if [[ "${#scan_files[@]}" -eq 0 ]]; then
      ff_changed_fallback "参照パスを導出する走査対象が 0 件（tests/ か選択の CLI を読めない）"
      return 0
    fi
    if ! derive_out="$(FF_CHG_FILES="$derive_files" FF_CHG_TESTS_PREFIX="${plugin_rel}tests/" FF_CHG_TESTS_DIR="$SCRIPT_DIR" \
      FF_CHG_PLUGIN_PREFIX="$plugin_rel" ff_changed_derive "${scan_files[@]}")"; then
      ff_changed_fallback "参照パスの導出に失敗した（読めないファイルがある可能性）"
      return 0
    fi
    # 導出の出力は走査した suite ごとに 1 行: `S<TAB>名前<TAB>根拠`（選ぶ）/ `R<TAB>名前`
    # （走査したが交差しなかった）。どちらにも現れない suite は走査に 1 本も現れなかった
    # = 導出が成立していないので、空振りとして選ぶ（「関係なし」へ倒さない）。
    while IFS= read -r line; do
      case "$line" in
        S$'\t'*)
          line="${line#S$'\t'}"
          derived_names+=("${line%%$'\t'*}")
          derived_evs+=("${line#*$'\t'}")
          ;;
        R$'\t'*)
          derived_names+=("${line#R$'\t'}")
          derived_evs+=("")
          ;;
      esac
    done < <(printf '%s\n' "$derive_out")
    for script in "${SCRIPTS[@]}"; do
      if [[ "$USING_DEFAULT_SCRIPTS" == "1" ]]; then
        name="${script%/*}"; name="${name##*/}"
      else
        name="$(basename "$(dirname "$script")")"
      fi
      found="走査対象のスクリプトが見つからない（fail-safe で常に選ぶ）"
      for ((e = 0; e < ${#derived_names[@]}; e++)); do
        if [[ "${derived_names[$e]}" == "$name" ]]; then
          found="${derived_evs[$e]}"
          break
        fi
      done
      if [[ -n "$alias_from" && "$found" == "${alias_entry} ← "* ]]; then
        found="${alias_from}（multi-agent.sh の構成ファイル。入口の変更として交差） ← ${found#"${alias_entry} ← "}"
      fi
      # 利用側の逆引きで足したパスで選ばれた回は、元の変更を根拠に添える
      if [[ -n "$found" && "${#CHANGED_USERS[@]}" -gt 0 ]]; then
        for line in "${CHANGED_USERS[@]}"; do
          if [[ "$found" == "${line%%$'\t'*} ← "* ]]; then
            found="${line#*$'\t'} を名指す ${found}"
            break
          fi
        done
      fi
      # ランナーはブラックボックス: ランナーの変更ではランナー自身の suite を必ず選ぶ
      if [[ -n "$runner_hit" && "$name" == "run-all" && -z "$found" ]]; then
        found="${runner_hit} ← ランナー自身の suite（ランナーはブラックボックスとして扱う）"
      fi
      # 選択の条件に当たっても（字面の交差。走査対象が見つからない回の fail-safe も含む）、この
      # ランナーからは常に skip する suite は選択に入れない（名簿の基準は CHANGED_NEVER_RUN_SUITES）。
      # 束の照合より前に外す — 束の suite がここで外れた回は、下の件数照合が不一致になって全件へ
      # 倒れる（束を欠いたまま通さない）。条件に当たらなかった束の suite はここを通らず、束として
      # 選択に入る（その suite は回らないので、差分を覆った印は付かない）。
      if [[ -n "$found" ]] && ff_changed_never_runs "$name"; then
        CHANGED_NEVER_RUN_DROPPED+=("$name")
        continue
      fi
      # 文書契約面の回は、束に名前のある suite を交差の有無に関係なく選ぶ。交差で既に選ばれた
      # suite は根拠をそのまま残し、束として足した suite だけ根拠に束を名乗らせる。
      if [[ -n "$doc_hit" ]]; then
        for doc_name in "${CHANGED_DOC_SUITES[@]}"; do
          if [[ "$doc_name" == "$name" ]]; then
            doc_matched=$((doc_matched + 1))
            if [[ -z "$found" ]]; then
              found="${doc_hit} ← 文書横断 suite の束（CHANGED_DOC_SUITES）"
              doc_added=$((doc_added + 1))
            fi
            break
          fi
        done
      fi
      if [[ -n "$found" ]]; then
        selected+=("$script")
        CHANGED_EVIDENCE+=("${name} ← ${found}")
      fi
    done
    # 束の全要素が登録一覧で見つかったことを件数で確かめる。1 つでも欠けた回（suite の改名・
    # 削除・束の重複や誤記）は、見つかった分だけで通さず全件へ倒す。
    if [[ -n "$doc_hit" && "$doc_matched" -ne "${#CHANGED_DOC_SUITES[@]}" ]]; then
      for doc_name in "${CHANGED_DOC_SUITES[@]}"; do
        found=0
        for script in "${SCRIPTS[@]}"; do
          name="${script%/*}"; name="${name##*/}"
          if [[ "$name" == "$doc_name" ]]; then found=$((found + 1)); fi
        done
        if [[ "$found" -ne 1 ]]; then
          doc_missing="${doc_missing:+${doc_missing} }${doc_name}"
        fi
      done
      ff_changed_fallback "文書横断 suite の束（CHANGED_DOC_SUITES）が登録一覧と 1 対 1 に対応しない: ${doc_missing:-（件数の不一致）} — 文書契約面に触れる変更: ${doc_hit}"
      return 0
    fi
  fi
  CHANGED_MODE=1
  CHANGED_BASE_SHA="$base_sha"
  CHANGED_DOC_HIT="$doc_hit"
  CHANGED_DOC_ADDED="$doc_added"
  SCRIPTS=(${selected[@]+"${selected[@]}"})
}

if [[ -n "${FF_RUN_ALL_CHANGED:-}" && "${FF_RUN_ALL_CHANGED}" != "0" ]]; then
  if [[ "$USING_DEFAULT_SCRIPTS" != "1" ]]; then
    echo "⚠️  FF_RUN_ALL_CHANGED は既定一覧にだけ効きます。明示引数で名指しした suite をそのまま実行します" >&2
  elif [[ "$FULL_EXPLICIT" == "1" ]]; then
    echo "⚠️  FF_RUN_ALL_FULL=1 と FF_RUN_ALL_CHANGED が同時に指定されています（矛盾）。fail-safe 側の全 suite 実行を採ります" >&2
  elif [[ "${FF_RUN_ALL_FAST:-}" == "0" ]]; then
    echo "⚠️  FF_RUN_ALL_FAST=0 と FF_RUN_ALL_CHANGED が同時に指定されています（矛盾）。fail-safe 側の全 suite 実行を採ります" >&2
  elif [[ "$FULL_RUN_REQUESTED" == "1" ]]; then
    # 不正値による全件要求。不正値の警告は出ているので、設定していない値を事実として述べる
    # 矛盾警告は出さない（FULL / FAST の矛盾警告と同じ扱い）。
    :
  elif [[ "$FAST_EXPLICIT" == "1" ]]; then
    echo "⚠️  FF_RUN_ALL_FAST=1 と FF_RUN_ALL_CHANGED が同時に指定されています（矛盾）。除外の少ない側の高速モードを採ります" >&2
  else
    CHANGED_REQUESTED=1
    PRE_CHANGED_SCRIPTS=("${SCRIPTS[@]}")
    ff_changed_select "$FF_RUN_ALL_CHANGED"
  fi
fi

# 選択はこの実行で使い終えたので、suite へ継承させない。suite の中には run-all.sh を複製木や
# 明示引数で呼び直すもの（tests/run-all/verify.sh の case 26 など）があり、継承すると外側の選択が
# 内側の既定一覧へ漏れて、測りたいモードが別物になる（全件ゲートを FF_RUN_ALL_CHANGED 経由で
# 回した回に実測）。
unset FF_RUN_ALL_CHANGED

# 赤の回し直しは、1 回の通しと同じ判定（必須 skip・時間の予算・未コミットの変更）と、回数の記録の
# 両方が要る。どちらかが働かない指定とは併用しない（Issue `#3394`）。
if [[ "$RERUN_RED" == "1" ]]; then
  if [[ "$USING_DEFAULT_SCRIPTS" != "1" || "${FF_RUN_ALL_SELECT_ONLY:-}" == "1" || "${FF_GATE_RECORD:-1}" == "0" \
    || "$ALLOW_DIRTY" == "1" || "${FF_RUN_ALL_TIME_BUDGET:-}" == "off" ]]; then
    echo "✗ FF_RUN_ALL_RERUN_RED=1 は、明示引数・FF_RUN_ALL_SELECT_ONLY=1・FF_GATE_RECORD=0・FF_RUN_ALL_ALLOW_DIRTY=1・FF_RUN_ALL_TIME_BUDGET=off と併用できない" >&2
    ff_wait_cleanup_state
    exit 2
  fi
fi

# 試算モード（FF_RUN_ALL_SELECT_ONLY=1。Issue `#3006`）: 変更ベースの選択の結果だけを出して終わる。suite は
# 回さず、記録（gate-record・経過秒・走行中の印）も書かない。tests/changed-select/simulate.sh が、過去の PR の
# 変更一覧（FF_RUN_ALL_CHANGED_FILES_FROM）へ今の選択を当てて回す秒数を見積もるのに使う。
if [[ "${FF_RUN_ALL_SELECT_ONLY:-}" == "1" ]]; then
  if [[ "$USING_DEFAULT_SCRIPTS" != "1" || "$CHANGED_REQUESTED" != "1" ]]; then
    echo "✗ FF_RUN_ALL_SELECT_ONLY=1 は、既定一覧を FF_RUN_ALL_CHANGED で選ぶ回でだけ使える（明示引数・全件の指定・矛盾する指定とは併用しない）" >&2
    ff_wait_cleanup_state
    exit 2
  fi
  if [[ "$CHANGED_MODE" == "1" ]]; then
    echo "select-only: mode=changed selected=${#SCRIPTS[@]} registered=${CHANGED_REGISTERED}"
    for _so_script in ${SCRIPTS[@]+"${SCRIPTS[@]}"}; do
      _so_name="${_so_script%/*}"
      echo "select-only: suite=${_so_name##*/}"
    done
    for _so_ev in ${CHANGED_EVIDENCE[@]+"${CHANGED_EVIDENCE[@]}"}; do
      echo "select-only: why=${_so_ev}"
    done
  else
    echo "select-only: mode=full reason=${CHANGED_FALLBACK_REASON:-（理由なし）}"
  fi
  ff_wait_cleanup_state
  exit 0
fi

if [[ "$FULL_RUN_REQUESTED" == "1" || "$CHANGED_MODE" == "1" ]]; then
  FAST_MODE=0
fi

# 明示引数は「名指ししたものを走らせる」を既定にする（ADR-034）。FF_RUN_ALL_FAST=1 を
# **明示**したときだけ、従来どおり明示引数にも除外を適用する — その口が「除外で実行対象が
# 0 件 → exit 1」の fail-closed 経路を実測する唯一の手段だから（理由はヘッダー）。
if [[ "$USING_DEFAULT_SCRIPTS" != "1" && "$FAST_EXPLICIT" != "1" ]]; then
  FAST_MODE=0
fi

if [[ "$FAST_MODE" == "1" ]]; then
  FAST_KEPT=()
  for script in "${SCRIPTS[@]}"; do
    if [[ "$USING_DEFAULT_SCRIPTS" == "1" ]]; then
      suite_dir="${script%/*}"
      name="${suite_dir##*/}"
      suite_parent="${suite_dir%/*}"
    else
      suite_dir="$(dirname "$script")"
      name="$(basename "$suite_dir")"
      suite_parent="$(dirname "$suite_dir")"
    fi
    if [[ "$name" == *-selftest ]]; then
      # 対になる本体 suite が実在するときだけ除外する。対が無い `-selftest` は live な
      # 検査を単独で担っており、除外するとその検査対象が無検査で通る（ADR-031）。
      if [[ -f "$suite_parent/${name%-selftest}/verify.sh" ]]; then
        FAST_EXCLUDED+=("$name")
        continue
      fi
      FAST_KEPT_SELFTEST+=("$name")
    fi
    FAST_KEPT+=("$script")
  done
  # 名指しした suite が黙って消えるのを防ぐ。明示引数への除外適用は FF_RUN_ALL_FAST=1 を
  # 明示したときだけ（ADR-034。理由はヘッダー）なので、ここへ来るのは「除外を要求しつつ
  # 除外対象を名指しした」回に限られる。矛盾はここで 1 行だけ報告する。**0 件判定より前に出す** — 名指しが
  # 全件除外された回はこの警告が最も要る場面なのに、後段へ置くと直前の exit 1 で到達せず、
  # API.md の「名指しした suite が除外されたときは stderr へ 1 行警告する」（この分岐へ
  # 入ったら 0 件判定の有無に関わらず必ず出す契約）
  # を破る。
  if [[ ${#FAST_EXCLUDED[@]} -gt 0 && "$USING_DEFAULT_SCRIPTS" != "1" ]]; then
    echo "⚠️  明示引数で名指しした suite のうち ${#FAST_EXCLUDED[@]} 件を高速モードが除外しました（名指しの意図と矛盾。実行するには FF_RUN_ALL_FAST を外すか、外せない場合は FF_RUN_ALL_FAST=0 か FF_RUN_ALL_FULL=1 を与えてください）: ${FAST_EXCLUDED[*]}" >&2
  fi
  # 除外で実行対象が 0 件になったら成功として扱わない（検査 0 件を緑にしない）
  if [[ ${#FAST_KEPT[@]} -eq 0 ]]; then
    echo "✗ 高速モードの除外で実行対象が 0 件になりました（selftest ${#FAST_EXCLUDED[@]} 件を除外）。検査 0 件を成功として記録しません" >&2
    ff_wait_cleanup_state
    exit 1
  fi
  SCRIPTS=("${FAST_KEPT[@]}")
fi

ff_scripts_include_run_all_verify() {
  local target_dir="" target="" s="" s_dir=""
  [[ ${#SCRIPTS[@]} -gt 0 ]] || return 1
  target_dir="$(CDPATH='' cd -P -- "$SCRIPT_DIR/run-all" 2>/dev/null && pwd -P)" || target_dir=""
  target="${target_dir:-$SCRIPT_DIR/run-all}/verify.sh"
  for s in "${SCRIPTS[@]}"; do
    case "$s" in
      */run-all/verify.sh | run-all/verify.sh | */verify.sh | verify.sh)
        s_dir="$(CDPATH='' cd -P -- "$(dirname -- "$s")" 2>/dev/null && pwd -P)" || s_dir=""
        if [[ -n "$s_dir" && "${s_dir}/verify.sh" == "$target" ]] || [[ "$s" == "$SCRIPT_DIR/run-all/verify.sh" ]]; then
          return 0
        fi
        ;;
    esac
  done
  return 1
}

# 鮮度検査 suite の名簿（origin/<default> の先行で `✗ 鮮度:` を出して落ちる suite）。
# 待機明けの base 鮮度停止（ff_post_wait_check_base_freshness。Issue `#3041`）が対象判定に、
# 並列実行の起動順（ff_launch_priority_first。Issue `#3342`）が先頭へ動かす対象に使う。
# 実体（tests/lib/stale-base.sh を読み込む suite 集合）との一致は tests/run-all/cases/wait-base-freshness.sh が固定する。
FRESHNESS_SUITES=(
  "changelog-fragments"
  "shared-version-convergence"
)

# リポジトリの外の状態（origin の既定ブランチ・公開リポジトリのタグ）で、実リポジトリに対する結果が変わる
# 検査の名簿（ADR-106 規則 C。Issue `#3394`）。コミットが同じでも前の合格を使えないので、赤の回し直しで必ず
# 一緒に回す。入れる基準は docs/04-quality/TESTING.md。名前の実在は tests/run-all-rerun-red が固定する。
EXTERNAL_STATE_SUITES=(
  "changelog-fragments"
  "shared-version-convergence"
  "changelog-public-tags"
  "docs-frontmatter-repo"
  "sync-forbidden-patterns"
  "time-budget"
)

# 並列実行で、鮮度検査の次に、残りより先に起動する速い検査の名簿（Issue `#3389`）。赤になることが多い
# 速い検査の結果をゲートの始めのうちに出すためのもの。書いた順に起動するので、所要の短い順に並べる。
# 変えるのは起動順だけで、選ばれていない検査は足さない。選び方の基準と根拠は docs/04-quality/TESTING.md。
# 名前が登録一覧に実在することは tests/run-all/cases/early-fail.sh が固定する。
EARLY_LAUNCH_SUITES=(
  "docs-fact-drift"
  "skill-count-consistency"
  "comsub-cr-escape"
  "skill-references-existence"
  "git-fixture-isolation"
  "skip-line-contract"
  "sync-forbidden-patterns"
  "changed-select"
)

ff_scripts_include_freshness_suite() {
  local script_dir_phys="" target_dir="" target="" s="" s_dir="" s_base="" f=""
  [[ ${#SCRIPTS[@]} -gt 0 ]] || return 1
  script_dir_phys="$(CDPATH='' cd -P -- "$SCRIPT_DIR" 2>/dev/null && pwd -P)" || script_dir_phys="$SCRIPT_DIR"
  for s in "${SCRIPTS[@]}"; do
    s_base="${s##*/}"
    [[ "$s_base" == "verify.sh" ]] || continue
    s_dir="$(CDPATH='' cd -P -- "$(dirname -- "$s")" 2>/dev/null && pwd -P)" || s_dir=""
    for f in "${FRESHNESS_SUITES[@]}"; do
      if [[ "$s" == "$SCRIPT_DIR/${f}/verify.sh" ]]; then
        return 0
      fi
      target_dir="$(CDPATH='' cd -P -- "$SCRIPT_DIR/${f}" 2>/dev/null && pwd -P)" || target_dir="${script_dir_phys}/${f}"
      target="${target_dir}/verify.sh"
      if [[ -n "$s_dir" && "${s_dir}/verify.sh" == "$target" ]]; then
        return 0
      fi
    done
  done
  return 1
}

# 起動ガード・記録・必須 skip の指定の前置（末尾に空白）
ff_run_guard_prefix() {
  [[ "${ALLOW_TMPDIR_ROOT:-0}" != "1" ]] || printf 'FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1 '
  [[ "${ALLOW_MISSING_MCP_DEPS:-0}" != "1" ]] || printf 'FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=1 '
  [[ -z "${FF_GATE_RECORD_FILE:-}" ]] || printf 'FF_GATE_RECORD_FILE=%q ' "$FF_GATE_RECORD_FILE"
  [[ -z "${FF_GATE_RECORD_IGNORE_UNTRACKED:-}" ]] || printf 'FF_GATE_RECORD_IGNORE_UNTRACKED=%q ' "$FF_GATE_RECORD_IGNORE_UNTRACKED"
  [[ -z "${FF_RUN_ALL_ALLOW_SKIP:-}" ]] || printf 'FF_RUN_ALL_ALLOW_SKIP=%q ' "$FF_RUN_ALL_ALLOW_SKIP"
}

# 実行モードの前置（末尾に空白。既定の高速モードは空）
ff_run_mode_prefix() {
  if [[ "$CHANGED_REQUESTED" == "1" ]]; then
    printf 'FF_RUN_ALL_CHANGED=%q ' "$_ff_orig_changed"
  elif [[ "$FULL_EXPLICIT" == "1" ]]; then
    printf 'FF_RUN_ALL_FULL=1 '
  elif [[ "${FF_RUN_ALL_FAST:-}" == "0" ]]; then
    printf 'FF_RUN_ALL_FAST=0 '
  fi
}

ff_post_wait_build_rerun_cmd() {
  local prefix="" cmd="" a=""
  prefix="$(ff_run_guard_prefix)FF_RUN_ALL_WAIT=1 $(ff_run_mode_prefix)"
  cmd="${prefix}bash $(printf '%q' "$SELF_PATH")"
  if [[ "$USING_DEFAULT_SCRIPTS" != "1" && ${#_ff_orig_args[@]} -gt 0 ]]; then
    for a in "${_ff_orig_args[@]}"; do
      cmd="${cmd} $(printf '%q' "$a")"
    done
  fi
  printf '%s' "$cmd"
}

# 呼び出し元から継承した GIT_DIR / GIT_WORK_TREE 等に引きずられずに対象リポジトリの git を実行する。
ff_pw_git() { # <repo_dir> <git-args...>
  local _pw_dir="$1"
  shift
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR \
    -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES -u GIT_PREFIX \
    git -C "$_pw_dir" "$@"
}

# 比較対象 ref を remote 追跡参照またはローカル参照へ分解する。
# 出力変数: PW_REMOTE / PW_REMOTE_BRANCH / PW_DISPLAY_REF / PW_VERIFY_REF
ff_post_wait_resolve_remote_ref() { # <repo_root> <raw_ref>
  local repo_root="$1" raw="$2" full="" sym="" rest="" cand_remote="" cand_branch=""
  PW_REMOTE=""
  PW_REMOTE_BRANCH=""
  PW_DISPLAY_REF=""
  PW_VERIFY_REF=""
  [[ -n "$raw" && "$raw" != -* ]] || return 1

  case "$raw" in
    refs/remotes/*/HEAD)
      sym="$(ff_pw_git "$repo_root" symbolic-ref --quiet "$raw" 2>/dev/null)" || return 1
      raw="$sym"
      ;;
    */HEAD)
      if sym="$(ff_pw_git "$repo_root" symbolic-ref --quiet "refs/remotes/${raw}" 2>/dev/null)" && [[ -n "$sym" ]]; then
        raw="$sym"
      fi
      ;;
  esac

  case "$raw" in
    refs/remotes/*/*)
      rest="${raw#refs/remotes/}"
      ;;
    refs/*)
      ;;
    */*)
      cand_remote="${raw%%/*}"
      cand_branch="${raw#*/}"
      if [[ -n "$cand_remote" && -n "$cand_branch" && "$cand_branch" != "HEAD" && "$cand_branch" != -* ]] \
        && ff_pw_git "$repo_root" check-ref-format "refs/heads/${cand_branch}" >/dev/null 2>&1 \
        && ! ff_pw_git "$repo_root" show-ref --verify --quiet "refs/heads/${raw}" 2>/dev/null \
        && ff_pw_git "$repo_root" config --get "remote.${cand_remote}.url" >/dev/null 2>&1; then
        rest="$raw"
      else
        full="$(ff_pw_git "$repo_root" rev-parse --symbolic-full-name --verify --quiet "$raw" 2>/dev/null)" || full=""
        case "$full" in
          refs/remotes/*/*) rest="${full#refs/remotes/}" ;;
        esac
      fi
      ;;
    *)
      full="$(ff_pw_git "$repo_root" rev-parse --symbolic-full-name --verify --quiet "$raw" 2>/dev/null)" || full=""
      case "$full" in
        refs/remotes/*/*) rest="${full#refs/remotes/}" ;;
      esac
      ;;
  esac

  if [[ -n "$rest" && "$rest" == */* ]]; then
    cand_remote="${rest%%/*}"
    cand_branch="${rest#*/}"
    if [[ -n "$cand_remote" && -n "$cand_branch" && "$cand_branch" != "HEAD" && "$cand_branch" != -* ]] \
      && ff_pw_git "$repo_root" check-ref-format "refs/heads/${cand_branch}" >/dev/null 2>&1 \
      && ff_pw_git "$repo_root" config --get "remote.${cand_remote}.url" >/dev/null 2>&1; then
      PW_REMOTE="$cand_remote"
      PW_REMOTE_BRANCH="$cand_branch"
      PW_DISPLAY_REF="${cand_remote}/${cand_branch}"
      PW_VERIFY_REF="refs/remotes/${cand_remote}/${cand_branch}"
      return 0
    fi
  fi

  PW_DISPLAY_REF="$raw"
  PW_VERIFY_REF="${full:-$raw}"
  return 0
}

# remote.<remote>.fetch の refspec 設定から、追跡先 verify_ref に対応するリモート側ソース refspec を逆引きする。
# 別名追跡（例: +refs/heads/release:refs/remotes/origin/integration）環境で別ブランチを誤上書きしないための解決器。
# 出力変数: PW_FETCH_SPEC（0=解決済み / 1=remote.<remote>.fetch が設定済みだが verify_ref への対応なし）
ff_post_wait_resolve_fetch_spec() { # <repo_root> <remote> <verify_ref> <remote_branch>
  local repo_root="$1" remote="$2" verify_ref="$3" remote_branch="$4"
  local line="" spec="" lhs="" rhs="" lhs_pre="" lhs_suf="" rhs_pre="" rhs_suf="" mid="" cand_src=""
  local has_any=0 exact_spec="" wild_spec=""
  PW_FETCH_SPEC=""

  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    has_any=1
    case "$line" in
      ^*) continue ;;
      *:*) ;;
      *) continue ;;
    esac
    spec="${line#+}"
    lhs="${spec%%:*}"
    rhs="${spec#*:}"
    [[ -n "$lhs" && -n "$rhs" ]] || continue
    case "$lhs" in *'*'*'*'*) continue ;; esac
    case "$rhs" in *'*'*'*'*) continue ;; esac

    if [[ "$rhs" == "$verify_ref" && "$lhs" != *'*'* ]]; then
      cand_src="$lhs"
      case "$cand_src" in
        refs/*) ;;
        *) cand_src="refs/heads/${cand_src}" ;;
      esac
      if ff_pw_git "$repo_root" check-ref-format "$cand_src" >/dev/null 2>&1; then
        exact_spec="+${cand_src}:${verify_ref}"
        break
      fi
    elif [[ "$rhs" == *'*'* && "$lhs" == *'*'* && -z "$wild_spec" ]]; then
      rhs_pre="${rhs%%\**}"
      rhs_suf="${rhs#*\*}"
      lhs_pre="${lhs%%\**}"
      lhs_suf="${lhs#*\*}"
      if [[ "$verify_ref" == "${rhs_pre}"*"${rhs_suf}" ]]; then
        mid="${verify_ref#"$rhs_pre"}"
        mid="${mid%"$rhs_suf"}"
        if [[ -n "$mid" ]]; then
          cand_src="${lhs_pre}${mid}${lhs_suf}"
          case "$cand_src" in
            refs/*) ;;
            *) cand_src="refs/heads/${cand_src}" ;;
          esac
          if ff_pw_git "$repo_root" check-ref-format "$cand_src" >/dev/null 2>&1; then
            wild_spec="+${cand_src}:${verify_ref}"
          fi
        fi
      fi
    fi
  done < <(ff_pw_git "$repo_root" config --get-all "remote.${remote}.fetch" 2>/dev/null || true)

  if [[ -n "$exact_spec" ]]; then
    PW_FETCH_SPEC="$exact_spec"
    return 0
  fi
  if [[ -n "$wild_spec" ]]; then
    PW_FETCH_SPEC="$wild_spec"
    return 0
  fi
  if [[ "$has_any" -eq 0 ]]; then
    PW_FETCH_SPEC="+refs/heads/${remote_branch}:${verify_ref}"
    return 0
  fi
  return 1
}

# 待機明け（GATE_DID_WAIT=1）に比較対象 base の先行を照合し、先行していれば suite 開始前に
# 鮮度停止する（Issue `#3041` / OBS-635）。
# 戻り値: 0 = 続行可（非先行 / 対象外 / CI・オフラインで未確定は後段へ委ねる）/ 1 = 先行確定
# 出力変数: POST_WAIT_BASE_MOVED=1 ... CHANGED_MODE=1 の base SHA が進んだ（HEAD の祖先のため停止はせず再評価する）
POST_WAIT_BASE_MOVED=0
ff_post_wait_eval_single_ref() { # <repo_root> <head_sha> <raw_ref> <src:changed|freshness>
  local repo_root="$1" head_sha="$2" raw="$3" src="$4"
  local already=0 existing="" false_bin="" fetch_err="" base_sha="" anc_rc=0 cmd_ref=""
  local sha_re='^[0-9a-fA-F]{7,64}$'
  local -a fetch_env=()

  if ! ff_post_wait_resolve_remote_ref "$repo_root" "$raw"; then
    return 0
  fi

  # 移動し得ない固定コミット SHA 指定（ref へ解決されない 16 進 SHA）は待機中に先行し得ないため
  # changed 基準自身の鮮度停止対象から外す（別ブランチの固定 SHA を待機なしと同様に扱う）。
  if [[ "$src" == "changed" && -z "$PW_REMOTE" && "$PW_VERIFY_REF" == "$raw" && "$raw" =~ $sha_re ]]; then
    return 0
  fi

  # 解決後の実参照（PW_VERIFY_REF）で重複排除する（ローカル同名ブランチとリモート追跡参照は別扱い、
  # remotes/origin/<default> と refs/remotes/origin/<default> の別名表現は 1 回に畳む）。
  for existing in ${_pw_seen_verify_refs[@]+"${_pw_seen_verify_refs[@]}"}; do
    if [[ "$existing" == "$PW_VERIFY_REF" ]]; then
      already=1
      break
    fi
  done
  if [[ "$already" -eq 1 ]]; then
    return 0
  fi
  _pw_seen_verify_refs+=("$PW_VERIFY_REF")

  if [[ -n "$PW_REMOTE" ]]; then
    if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
      # CI（GITHUB_ACTIONS=true）は fetch せず、job 開始時点の remote-tracking ref のみで照合する
      # （check-version-claims.sh / changelog-fragments と同方針）。
      :
    elif ! ff_post_wait_resolve_fetch_spec "$repo_root" "$PW_REMOTE" "$PW_VERIFY_REF" "$PW_REMOTE_BRANCH"; then
      echo "⚠️  待機明けの base 鮮度確認: remote.${PW_REMOTE}.fetch に ${PW_DISPLAY_REF} の対応 refspec が無いため fetch を省略し、ローカル参照で照合します" >&2
    else
      false_bin="$(command -v false 2>/dev/null || echo /bin/false)"
      fetch_env=(
        -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR
        -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES -u GIT_PREFIX
        GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never GIT_ASKPASS=""
        "SSH_ASKPASS=${false_bin}" SSH_ASKPASS_REQUIRE=force
      )
      if [[ -z "${GIT_SSH_COMMAND:-}" && -z "${GIT_SSH:-}" ]] \
        && ! ff_pw_git "$repo_root" config --get core.sshCommand >/dev/null 2>&1; then
        fetch_env+=("GIT_SSH_COMMAND=ssh -o BatchMode=yes")
      fi
      if ! fetch_err="$(env "${fetch_env[@]}" git -C "$repo_root" -c core.askPass= -c gc.auto=0 fetch --no-tags --no-write-fetch-head "$PW_REMOTE" "$PW_FETCH_SPEC" </dev/null 2>&1 >/dev/null)"; then
        fetch_err="$(printf '%s\n' "${fetch_err:-}" \
          | LC_ALL=C sed -E 's#(://)[^/[:space:]]*@#\1***@#g' \
          | LC_ALL=C tr '\r\n' '  ' \
          | LC_ALL=C tr -d '\000-\010\013\014\016-\037\177' \
          | LC_ALL=C sed -E 's/[[:space:]]+/ /g; s/^ //; s/ $//')"
        if [[ -z "$fetch_err" ]]; then
          fetch_err="（原因は出力されませんでした）"
        fi
        echo "⚠️  待機明けの base 鮮度確認: ${PW_DISPLAY_REF} を fetch できませんでした（${fetch_err}）。ローカル参照で照合し、最新の鮮度検証は後段の suite に委ねて続行します" >&2
      fi
    fi
  fi

  base_sha="$(ff_pw_git "$repo_root" rev-parse --verify --quiet "${PW_VERIFY_REF}^{commit}" 2>/dev/null)" || base_sha=""
  if [[ -z "$base_sha" ]]; then
    echo "⚠️  待機明けの base 鮮度確認: ${PW_DISPLAY_REF} のコミットを解決できないため後段の suite に委ねて続行します" >&2
    return 0
  fi

  anc_rc=0
  ff_pw_git "$repo_root" merge-base --is-ancestor "$base_sha" "$head_sha" 2>/dev/null || anc_rc=$?
  if [[ "$anc_rc" -eq 0 ]]; then
    if [[ "$src" == "changed" && "$CHANGED_MODE" == "1" && -n "${CHANGED_BASE_SHA:-}" && "$base_sha" != "$CHANGED_BASE_SHA" ]]; then
      POST_WAIT_BASE_MOVED=1
    fi
  elif [[ "$anc_rc" -eq 1 ]]; then
    cmd_ref="$PW_DISPLAY_REF"
    if [[ -n "$PW_REMOTE" ]] && {
      ff_pw_git "$repo_root" show-ref --verify --quiet "refs/heads/${PW_DISPLAY_REF}" 2>/dev/null \
      || ff_pw_git "$repo_root" show-ref --verify --quiet "refs/tags/${PW_DISPLAY_REF}" 2>/dev/null
    }; then
      cmd_ref="$PW_VERIFY_REF"
    fi
    _pw_stale_refs+=("$PW_DISPLAY_REF")
    _pw_stale_cmd_refs+=("$cmd_ref")
    _pw_stale_lines+=("  待機明けの比較: base=${PW_DISPLAY_REF} (${base_sha:0:12}) / HEAD=${head_sha:0:12}")
  else
    echo "⚠️  待機明けの base 鮮度確認: ${PW_DISPLAY_REF} と HEAD の祖先照合に失敗したため（rc=${anc_rc}）後段の suite に委ねて続行します" >&2
  fi
  return 0
}

ff_post_wait_check_base_freshness() {
  local has_freshness=0 repo_root="" head_sha="" default_ref=""
  local -a _pw_seen_verify_refs=() _pw_stale_lines=() _pw_stale_refs=() _pw_stale_cmd_refs=()
  local idx=0 rerun_cmd="" first_ref="" first_cmd_q="" extra_cmd_q="" merge_hint=""

  POST_WAIT_BASE_MOVED=0

  # FF_RELEASE_GATE_HEAD 指定時は固定 release HEAD を基準にするため、live origin/<default> 鮮度停止の対象外
  # （check-version-claims.sh / changelog-fragments の判定条件と揃える）。
  if [[ -n "${FF_RELEASE_GATE_HEAD:-}" ]]; then
    return 0
  fi

  if ff_scripts_include_freshness_suite; then
    has_freshness=1
  fi
  if [[ "$CHANGED_REQUESTED" != "1" && "$has_freshness" != "1" ]]; then
    return 0
  fi

  repo_root="$(ff_pw_git "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)" || repo_root=""
  if [[ -z "$repo_root" ]]; then
    echo "⚠️  待機明けの base 鮮度確認: git リポジトリを解決できないため待機明け照合をスキップして続行します" >&2
    return 0
  fi
  head_sha="$(ff_pw_git "$repo_root" rev-parse --verify --quiet "HEAD^{commit}" 2>/dev/null)" || head_sha=""
  if [[ -z "$head_sha" ]]; then
    echo "⚠️  待機明けの base 鮮度確認: HEAD コミットを解決できないため待機明け照合をスキップして続行します" >&2
    return 0
  fi

  # 1) 変更ベースの比較対象を先に照合する。
  if [[ "$CHANGED_REQUESTED" == "1" ]]; then
    if [[ "$_ff_orig_changed" == "1" ]]; then
      default_ref="$(ff_pw_git "$repo_root" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null)" || default_ref=""
      if [[ -n "$default_ref" && "$default_ref" == refs/remotes/origin/* ]]; then
        ff_post_wait_eval_single_ref "$repo_root" "$head_sha" "$default_ref" "changed"
      else
        echo "⚠️  待機明けの base 鮮度確認: origin/HEAD を解決できないため待機明け照合をスキップして続行します" >&2
      fi
    elif [[ "$CHANGED_MODE" == "1" || ( -n "$_ff_orig_changed" && "$_ff_orig_changed" != -* ) ]]; then
      if [[ "$CHANGED_MODE" == "1" ]] || ff_pw_git "$repo_root" rev-parse --verify --quiet "${_ff_orig_changed}^{commit}" >/dev/null 2>&1; then
        ff_post_wait_eval_single_ref "$repo_root" "$head_sha" "$_ff_orig_changed" "changed"
      fi
    fi
  fi

  # 2) 変更ベースが祖先のまま前進したか HEAD が進み、changed 側で先行停止していない場合は、
  #    新しい base / HEAD で suite 一覧を再選択してから鮮度 suite の有無を再判定する
  #    （古い SCRIPTS のみに基づく誤停止を防ぐ）。
  if [[ ${#_pw_stale_refs[@]} -eq 0 && "$CHANGED_REQUESTED" == "1" && ${#PRE_CHANGED_SCRIPTS[@]} -gt 0 ]]; then
    if [[ "$POST_WAIT_BASE_MOVED" -eq 1 ]] || [[ -n "${FF_GATE_START_HEAD:-}" && "$head_sha" != "$FF_GATE_START_HEAD" ]]; then
      SCRIPTS=("${PRE_CHANGED_SCRIPTS[@]}")
      CHANGED_MODE=0
      CHANGED_FALLBACK_REASON=""
      CHANGED_EVIDENCE=()
      CHANGED_NEVER_RUN_DROPPED=()
      ff_changed_select "$_ff_orig_changed"
      has_freshness=0
      if ff_scripts_include_freshness_suite; then
        has_freshness=1
      fi
    fi
  fi

  # 3) 実行対象に鮮度 suite が含まれる場合は origin/<default> を照合する。
  if [[ "$has_freshness" == "1" ]]; then
    if [[ -z "$default_ref" ]]; then
      default_ref="$(ff_pw_git "$repo_root" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null)" || default_ref=""
    fi
    if [[ -n "$default_ref" && "$default_ref" == refs/remotes/origin/* ]]; then
      ff_post_wait_eval_single_ref "$repo_root" "$head_sha" "$default_ref" "freshness"
    elif [[ "$CHANGED_REQUESTED" != "1" || "$_ff_orig_changed" != "1" ]]; then
      echo "⚠️  待機明けの base 鮮度確認: origin/HEAD を解決できないため待機明け照合をスキップして続行します（後段の鮮度 suite で検証します）" >&2
    fi
  fi

  if [[ ${#_pw_stale_refs[@]} -gt 0 ]]; then
    first_ref="${_pw_stale_refs[0]}"
    first_cmd_q="$(printf '%q' "${_pw_stale_cmd_refs[0]}")"
    rerun_cmd="$(ff_post_wait_build_rerun_cmd)"
    if [[ ${#_pw_stale_refs[@]} -eq 1 ]]; then
      echo "✗ 鮮度: 待機中に base（${first_ref}）が HEAD より先行したため停止しました（suite は 1 つも実行していません。変更起因の赤ではありません）" >&2
    else
      echo "✗ 鮮度: 待機中に base（${_pw_stale_refs[*]}）が HEAD より先行したため停止しました（suite は 1 つも実行していません。変更起因の赤ではありません）" >&2
    fi
    for merge_hint in "${_pw_stale_lines[@]}"; do
      echo "$merge_hint" >&2
    done
    echo "  取り込んでから再実行してください: git merge ${first_cmd_q}（履歴を畳んでよいなら git rebase ${first_cmd_q}）" >&2
    if [[ ${#_pw_stale_refs[@]} -gt 1 ]]; then
      for ((idx = 1; idx < ${#_pw_stale_refs[@]}; idx++)); do
        extra_cmd_q="$(printf '%q' "${_pw_stale_cmd_refs[$idx]}")"
        echo "  併せて先行している base: git merge ${extra_cmd_q}（履歴を畳んでよいなら git rebase ${extra_cmd_q}）" >&2
      done
    fi
    echo "  取り込み後の再実行コマンド:" >&2
    echo "    ${rerun_cmd}" >&2
    return 1
  fi
  return 0
}

ff_startup_stop_if_concurrent() {
  local wait_rc=0 _post_dirty_rc=0 _post_dirty_out="" _post_all_out="" _post_plans_only=0 _post_n=0
  local _rest="" line="" pid="" known_pids=" " combined="" has_other=0 has_unknown=0 unknown_markers=""

  if declare -F ff_gate_parse_wait_config >/dev/null 2>&1; then
    if ! ff_gate_parse_wait_config; then
      ff_wait_cleanup_state
      exit 2
    fi
    if [[ "${GATE_WAIT_ENABLED:-0}" -eq 1 ]]; then
      if [[ -n "${GATE_ACTIVE_MARKER_FILE:-}" && -f "$GATE_ACTIVE_MARKER_FILE" ]]; then
        return 0
      fi
      trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup INT "${GATE_MARKER_FILE:-}"; else ff_wait_cleanup_state; trap - INT; kill -s INT "$$" 2>/dev/null || exit 1; fi' INT
      trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup TERM "${GATE_MARKER_FILE:-}"; else ff_wait_cleanup_state; trap - TERM; kill -s TERM "$$" 2>/dev/null || exit 1; fi' TERM
      wait_rc=0
      ff_gate_wait_for_slot "$SCRIPT_DIR" "tests/run-all.sh" ff_startup_other_gates || wait_rc=$?
      if [[ "$wait_rc" -ne 0 ]]; then
        if [[ -n "${GATE_WAIT_TIMEOUT_BLOCKERS:-}" ]]; then
          echo "✗ 判定不能: 待機上限（${GATE_WAIT_MAX_SECONDS} 秒）に達したため停止しました（別の全件ゲート／公開検査／リリースが継続中）。待機対象:" >&2
          printf '%s\n' "$GATE_WAIT_TIMEOUT_BLOCKERS" >&2
          echo "  復帰: 上の実行が終わってから再実行するか、FF_RUN_ALL_WAIT_MAX_SECONDS で上限を調整してください" >&2
        else
          echo "✗ 判定不能: 待機制御または並走判定を継続できないため停止しました（実行集合に tests/run-all/verify.sh を含むか、待機起動が要求されました）" >&2
          if [[ -n "${GATE_BLOCKER_UNKNOWN:-}" ]]; then
            echo "  取得できた候補:" >&2
            printf '%s\n' "$GATE_BLOCKER_UNKNOWN" >&2
          fi
          echo "  復帰: プロセス一覧とマーカー／待機領域が正常な状態で、このゲートを回し直してください" >&2
        fi
        ff_wait_cleanup_state
        exit 2
      fi
      if [[ "${GATE_DID_WAIT:-0}" -eq 1 ]]; then
        echo "▶ 先行処理の終了を確認しました（待機 ${GATE_WAIT_ELAPSED} 秒）。ゲートを開始します" >&2
        if [[ "$STARTED_CLEAN" == "1" ]]; then
          _post_dirty_rc=0
          _post_dirty_out="$(git -C "$SCRIPT_DIR" status --porcelain --untracked-files=normal 2>/dev/null)" || _post_dirty_rc=$?
          # 未追跡ファイルの除外指定がある回は、起動ガードと同じく記録器の述語で残りを判定し直す
          # （Issue `#3211`）。外さないと、起動時から置いてある除外対象を「待機中の変更」と誤って止める。
          # 判定できなかった回は「状態を確認できません」へ倒す（clean と断定しない）
          _post_ignore_applied=0
          if [[ "$_post_dirty_rc" -eq 0 && -n "$_post_dirty_out" && -n "${FF_GATE_RECORD_IGNORE_UNTRACKED:-}" ]]; then
            if ff_gate_dirty_with_ignore; then
              _post_dirty_out="$GATE_DIRTY_REMAIN"
              _post_ignore_applied=1
            else
              _post_dirty_rc=1
            fi
          fi
          if [[ "$_post_dirty_rc" -ne 0 ]] || [[ -n "$_post_dirty_out" ]]; then
            echo "✗ 待機中に作業ツリーが変更されたか状態を確認できません（suite は 1 つも実行していません）" >&2
            _post_all_out=""
            _post_plans_only=0
            # 除外を適用した回は残りの行だけで計画書かを判定する（読み直すと外した計画書が一覧へ戻る）
            if [[ "$_post_dirty_rc" -eq 0 && "$_post_ignore_applied" -eq 1 ]]; then
              if _post_all_out="$(ff_plans_only_in_lines "$_post_dirty_out")"; then
                _post_plans_only=1
              fi
            elif [[ "$_post_dirty_rc" -eq 0 ]] && _post_all_out="$(ff_collect_untracked_plans_only "$SCRIPT_DIR")"; then
              _post_plans_only=1
            fi
            if [[ "$_post_plans_only" -eq 1 ]]; then
              printf '%s\n' "$_post_all_out" | sed -n '1,20p' | sed 's/^/    /' >&2
              _post_n="$(printf '%s\n' "$_post_all_out" | sed -n '$=')"
              if [[ "${_post_n:-0}" -gt 20 ]]; then
                echo "    … 他 $(( _post_n - 20 )) 件" >&2
              fi
              ff_emit_untracked_plans_gate_guidance
            else
              [[ -z "$_post_dirty_out" ]] || printf '%s\n' "$_post_dirty_out" | sed -n '1,20p' | sed 's/^/    /' >&2
              echo "  変更をコミットしてから再実行してください。" >&2
            fi
            ff_wait_cleanup_state
            exit 1
          fi
        fi
        if ! ff_post_wait_check_base_freshness; then
          ff_wait_cleanup_state
          exit 1
        fi
        local _post_head="" _post_fp=""
        _post_head="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
        _post_fp="$(ff_self_fingerprint 2>/dev/null || true)"
        if [[ -n "$_post_head" && "$_post_head" != "$FF_GATE_START_HEAD" ]] || [[ -n "$_post_fp" && "$_post_fp" != "$FF_SELF_FINGERPRINT_START" ]] || [[ "${POST_WAIT_BASE_MOVED:-0}" -eq 1 ]]; then
          if [[ ! -r "$SELF_PATH" ]]; then
            echo "✗ 待機中にランナーが更新されましたが最新版を読み込めません（suite は 1 つも実行していません）" >&2
            ff_wait_cleanup_state
            exit 1
          fi
          if [[ "${POST_WAIT_BASE_MOVED:-0}" -eq 1 && "$_post_head" == "$FF_GATE_START_HEAD" && "$_post_fp" == "$FF_SELF_FINGERPRINT_START" ]]; then
            echo "ℹ️  待機中に比較対象 base が更新されたため、最新 base で再評価して開始します" >&2
          else
            echo "ℹ️  待機中にリビジョンまたはランナーが更新されたため、最新 HEAD で再評価して開始します" >&2
          fi
          if [[ "$FF_ENTERED_NESTED" == "0" ]]; then
            unset FF_RUN_ALL_NESTED
          fi
          if [[ "$_ff_orig_changed_set" == "1" ]]; then
            export FF_RUN_ALL_CHANGED="$_ff_orig_changed"
          fi
          [[ "$RERUN_RED" != "1" ]] || export FF_RUN_ALL_RERUN_RED=1
          exec bash "$SELF_PATH" ${_ff_orig_args[@]+"${_ff_orig_args[@]}"} || { ff_wait_cleanup_state; exit 1; }
        fi
        FF_GATE_START_HEAD="${_post_head:-$FF_GATE_START_HEAD}"
        FF_GATE_START_EPOCH="$(date +%s 2>/dev/null || true)"
        FF_GATE_START_BRANCH="$(git -C "$SCRIPT_DIR" symbolic-ref --short -q HEAD 2>/dev/null || true)"
        FF_DEFER_STARTUP_LOAD_WARN=1
        ff_capture_startup_load
        FF_DEFER_STARTUP_LOAD_WARN=0
      fi
      return 0
    fi
    if ! ff_scripts_include_run_all_verify; then
      return 0
    fi
    ff_gate_collect_blockers "$SCRIPT_DIR" "${FF_STARTUP_OTHER_GATES_RAW:-}" "${FF_STARTUP_OTHER_GATES_RC:-0}"
    if [[ "${GATE_HAS_BLOCKER:-0}" -eq 1 ]]; then
      echo "✗ 判定不能: 別の全件ゲートが動いています（または公開検査・リリースが進行中です。実行集合に tests/run-all/verify.sh を含むため、suite を実行せず停止しました）。並走:" >&2
      printf '%s\n' "$GATE_BLOCKERS" >&2
      case "$GATE_BLOCKERS" in
        *release:*)
          echo "  復帰: 先行処理の終了後に再実行してください（自動で待ってから始めるには FF_RUN_ALL_WAIT=1 を指定。期限切れの担当を前の実行の停止確認後に引き継ぐ場合は scripts/release-dev-toolkit.sh --take-over、または実態確認後に ff-release-in-flight を確認。pgrep -f は自身のシェルにも一致するため、上の PID を kill -0 <PID> で確認してください）" >&2
          ;;
        *)
          echo "  復帰: 並走中の tests/run-all.sh（または public-layout）が終わってから、このゲートを回し直してください（自動で待ってから始めるには FF_RUN_ALL_WAIT=1 を指定。pgrep -f は自身のシェルにも一致するため、上の PID を kill -0 <PID> で確認してください）" >&2
          ;;
      esac
      ff_wait_cleanup_state
      exit 2
    fi
    if [[ "${GATE_HAS_UNKNOWN:-0}" -eq 1 ]]; then
      if [[ "${FF_STARTUP_OTHER_GATES_RC:-0}" -ne 0 ]]; then
        echo "✗ 判定不能: プロセス一覧を取得できないため並走を判定できません（実行集合に tests/run-all/verify.sh を含むため、suite を実行せず停止しました）" >&2
      else
        echo "✗ 判定不能: ゲート状態マーカーを判定できないため並走を判定できません（実行集合に tests/run-all/verify.sh を含むため、suite を実行せず停止しました）" >&2
      fi
      if [[ -n "${GATE_BLOCKER_UNKNOWN:-}" ]]; then
        echo "  取得できた候補:" >&2
        printf '%s\n' "$GATE_BLOCKER_UNKNOWN" >&2
      fi
      echo "  復帰: プロセス一覧とマーカー領域が正常な状態で、このゲートを回し直してください" >&2
      ff_wait_cleanup_state
      exit 2
    fi
    return 0
  fi

  if [[ -n "${FF_RUN_ALL_WAIT:-}" && "${FF_RUN_ALL_WAIT}" != "0" ]]; then
    echo "✗ 判定不能: 待機ライブラリ tests/lib/gate-in-flight.sh を読み込めないか FF_RUN_ALL_WAIT=\"${FF_RUN_ALL_WAIT}\" を検証できないため停止しました" >&2
    ff_wait_cleanup_state
    exit 2
  fi
  if ! ff_scripts_include_run_all_verify; then
    return 0
  fi
  if [[ "${FF_STARTUP_OTHER_GATES_RC:-0}" -ne 0 ]]; then
    has_unknown=1
  fi
  _rest="${FF_STARTUP_OTHER_GATES_RAW:-}"
  while [[ -n "$_rest" ]]; do
    case "$_rest" in
      *$'\n'*) line="${_rest%%$'\n'*}"; _rest="${_rest#*$'\n'}" ;;
      *) line="$_rest"; _rest="" ;;
    esac
    [[ -n "$line" ]] || continue
    has_other=1
    combined="${combined:+${combined}
}${line}"
    pid="${line%%:*}"
    known_pids="${known_pids}${pid} "
  done
  if declare -F ff_gate_scan_repo_worktree_markers >/dev/null 2>&1 && [[ "${FF_STARTUP_OTHER_GATES_RC:-0}" -eq 0 ]]; then
    ff_gate_scan_repo_worktree_markers "$SCRIPT_DIR" 1
    if [[ -n "${GATE_UNKNOWN_LINES:-}" || "${GATE_DIR_UNSAFE:-0}" -eq 1 ]]; then
      has_unknown=1
      unknown_markers="$GATE_UNKNOWN_LINES"
    fi
    _rest="${GATE_LIVE_LINES:-}"
    while [[ -n "$_rest" ]]; do
      case "$_rest" in
        *$'\n'*) line="${_rest%%$'\n'*}"; _rest="${_rest#*$'\n'}" ;;
        *) line="$_rest"; _rest="" ;;
      esac
      [[ -n "$line" ]] || continue
      pid="${line%%:*}"
      case "$known_pids" in
        *" ${pid} "*) continue ;;
      esac
      has_other=1
      combined="${combined:+${combined}
}${line}"
      known_pids="${known_pids}${pid} "
    done
  fi
  if [[ "$has_other" -eq 1 ]]; then
    echo "✗ 判定不能: 別の全件ゲートが動いています（実行集合に tests/run-all/verify.sh を含むため、suite を実行せず停止しました）。並走:" >&2
    printf '%s\n' "$combined" >&2
    echo "  復帰: 並走中の tests/run-all.sh が終わってから、このゲートを回し直してください（pgrep -f は自身のシェルにも一致するため、上の PID を kill -0 <PID> で確認してください）" >&2
    ff_wait_cleanup_state
    exit 2
  fi
  if [[ "$has_unknown" -eq 1 ]]; then
    if [[ "${FF_STARTUP_OTHER_GATES_RC:-0}" -ne 0 ]]; then
      echo "✗ 判定不能: プロセス一覧を取得できないため並走を判定できません（実行集合に tests/run-all/verify.sh を含むため、suite を実行せず停止しました）" >&2
    else
      echo "✗ 判定不能: ゲート状態マーカーを判定できないため並走を判定できません（実行集合に tests/run-all/verify.sh を含むため、suite を実行せず停止しました）" >&2
    fi
    if [[ -n "$unknown_markers" ]]; then
      echo "  取得できた候補:" >&2
      printf '%s\n' "$unknown_markers" >&2
    fi
    echo "  復帰: プロセス一覧とマーカー領域が正常な状態で、このゲートを回し直してください" >&2
    ff_wait_cleanup_state
    exit 2
  fi
}

if ff_scripts_include_run_all_verify || [[ -n "${FF_RUN_ALL_WAIT:-}" ]] || [[ -n "${FF_RUN_ALL_WAIT_MAX_SECONDS:-}" ]]; then
  ff_startup_stop_if_concurrent
fi

if [[ -n "${FF_STARTUP_OTHER_GATES_RAW:-}" ]] && declare -F ff_gate_pid_is_waiting >/dev/null 2>&1; then
  _f_rest="$FF_STARTUP_OTHER_GATES_RAW"
  _f_kept=""
  _f_changed=0
  while [[ -n "$_f_rest" ]]; do
    case "$_f_rest" in
      *$'\n'*) _f_line="${_f_rest%%$'\n'*}"; _f_rest="${_f_rest#*$'\n'}" ;;
      *) _f_line="$_f_rest"; _f_rest="" ;;
    esac
    [[ -n "$_f_line" ]] || continue
    _f_pid="${_f_line%%:*}"
    if ff_gate_pid_is_waiting "$_f_pid"; then
      _f_changed=1
      continue
    fi
    _f_kept="${_f_kept:+${_f_kept}
}$_f_line"
  done
  if [[ "$_f_changed" -eq 1 ]]; then
    FF_STARTUP_OTHER_GATES_RAW="$_f_kept"
    if [[ -n "$_f_kept" ]]; then
      FF_STARTUP_OTHER_GATES="${_f_kept//$'\n'/,}"
      [[ "${FF_STARTUP_OTHER_GATES_RC:-0}" == 0 ]] || FF_STARTUP_OTHER_GATES="${FF_STARTUP_OTHER_GATES},unknown"
    elif [[ "${FF_STARTUP_OTHER_GATES_RC:-0}" == 0 ]]; then
      FF_STARTUP_OTHER_GATES=none
      FF_STARTUP_PRESSURE=0
      if [[ "$FF_STARTUP_LOAD" != unknown && "$FF_STARTUP_THRESHOLD" != unknown ]]; then
        if awk -v l="$FF_STARTUP_LOAD" -v t="$FF_STARTUP_THRESHOLD" 'BEGIN { exit !(l > t) }' 2>/dev/null; then
          FF_STARTUP_PRESSURE=1
        fi
      fi
      FF_STARTUP_REPORT=0
      if [[ "$FF_STARTUP_PRESSURE" == 1 || "$FF_STARTUP_LOAD" == unknown || \
            "$FF_STARTUP_CORES" == unknown || "$FF_STARTUP_OTHER_GATES" == unknown ]]; then
        FF_STARTUP_REPORT=1
      fi
    fi
  fi
fi

if [[ "$FF_STARTUP_PRESSURE" == 1 ]]; then
  echo "⚠️  起動時の負荷: load average ${FF_STARTUP_LOAD}; 閾値 ${FF_STARTUP_THRESHOLD}（${FF_STARTUP_CORES} コア × ${FF_STARTUP_LOAD_PER_CORE}）; 他ゲート ${FF_STARTUP_OTHER_GATES} — ゲートを続行します" >&2
fi

if [[ "$FAST_MODE" == "1" && ${#FAST_EXCLUDED[@]} -gt 0 ]]; then
  ff_stdout_write "⚡ 高速モード: selftest ${#FAST_EXCLUDED[@]} 件を実行対象から除外します（内訳はサマリー。全件実行は FF_RUN_ALL_FULL=1）"
  ff_stdout_write
fi

# 全件モードの用途の注意（Issue `#3004`）。FF_RUN_ALL_FULL=1 はリリース・公開同期の前に回すもの（ADR-086 の
# gate 段が毎回回す）。通常 PR は変更ベースの部分ゲート（ADR-094）で足りるので、明示の FULL=1 で既定一覧を
# 回した回だけ 1 行で知らせ、実行は止めない（GitHub Actions の全件でも出るが、害はない）。gate 段は FF_RELEASE_GATE_HEAD を渡して起動するので、それが
# 空でない回は出さない（黙らせる目的でこの変数を設定させない — 鮮度系 suite の判定基準も変わる）。
# FULL_EXPLICIT だけを見る: FAST=0・不正値・契約面に触れた変更ベースの自動全件は、通常 PR の正当な経路。
# モード指定なしの既定一覧にも変更ベースの入口を示す。自動全件や赤の回し直しには出さない。
_default_notice_cmd=""
if [[ "$USING_DEFAULT_SCRIPTS" == 1 && "$RERUN_RED" == 0 && -z "${FF_RELEASE_GATE_HEAD:-}" &&
      -z "${FF_RUN_ALL_FULL:-}${FF_RUN_ALL_FAST:-}${_ff_orig_changed}" ]]; then
  _default_notice_cmd="FF_RUN_ALL_CHANGED=1 bash $(printf '%q' "$SELF_PATH")"
  echo "ℹ️  通常 PR のマージ前は ${_default_notice_cmd} で変更範囲を検査できます。このまま既定の検査を続けます" >&2
elif [[ "$FULL_EXPLICIT" == "1" && "$USING_DEFAULT_SCRIPTS" == "1" && -z "${FF_RELEASE_GATE_HEAD:-}" ]]; then
  _full_notice_cmd="FF_RUN_ALL_CHANGED=1 bash $(printf '%q' "$SELF_PATH")"
  echo "ℹ️  FF_RUN_ALL_FULL=1 の全件実行はリリース・公開同期の前に回すものです（ADR-086 / ADR-094）。通常 PR のマージ前ゲートは ${_full_notice_cmd} で足ります。このまま全件で続行します" >&2
fi

# 全件実行であることを肯定的に 1 行で出す。「⚡ が出ていない」ことでしか全件を判別できないと、
# 公開同期の定期実行点（毎回全件。ADR-086）や GitHub Actions で全件を回したという報告が目視頼みになる。
# 明示引数の実行も FAST_MODE=0 だが「全件」ではないので、既定一覧に限って出す。
if [[ "$USING_DEFAULT_SCRIPTS" == "1" && "$FAST_MODE" == "0" && "$CHANGED_MODE" != "1" && "$RERUN_RED" != "1" ]]; then
  ff_stdout_write "🔎 全件実行: 登録されている ${#SCRIPTS[@]} suite をすべて実行対象にします（高速モードの除外なし）"
  if [[ -n "$CHANGED_FALLBACK_REASON" ]]; then
    ff_stdout_write "↪ 変更ベースの選択（FF_RUN_ALL_CHANGED）から全件実行へ倒しました: ${CHANGED_FALLBACK_REASON}"
  fi
  ff_stdout_write
fi
# 変更ベースの選択（ADR-062）は、何を根拠に何件へ絞ったかを実行前にも 1 行で出す（根拠の
# 一覧はサマリー側）。「部分実行である」ことを実行の入口で肯定的に名乗る — 全件マーカーの
# 不在でしか部分実行を判別できない形にしない。
if [[ "$CHANGED_MODE" == "1" ]]; then
  ff_stdout_write "🎯 変更ベースの選択: base=${CHANGED_BASE_LABEL} / 変更 ${CHANGED_FILE_COUNT} 件 → 登録 ${CHANGED_REGISTERED} suite 中 ${#SCRIPTS[@]} suite を実行対象にします（全件実行は FF_RUN_ALL_FULL=1）"
  # 文書契約面の回は「全件へ倒さなかった」ことと、その代わりに何を足したかを入口で名乗る。
  if [[ -n "$CHANGED_DOC_HIT" ]]; then
    ff_stdout_write "🎯 文書契約面に触れる変更: ${CHANGED_DOC_HIT} — 全件へは倒さず、文書横断 suite の束 ${#CHANGED_DOC_SUITES[@]} 件を選択へ含めます（うち ${CHANGED_DOC_ADDED} 件は字面の交差に無く、束として追加）"
  fi
  # 選択から外した suite は黙って消さない。「選択の条件に当たったが回さない」ことと理由を入口で名乗る。
  if [[ "${#CHANGED_NEVER_RUN_DROPPED[@]}" -gt 0 ]]; then
    ff_stdout_write "🎯 選択に入れない suite: ${CHANGED_NEVER_RUN_DROPPED[*]} — 選択の条件には当たるが、このランナーからは常に suite ごと skip する（CHANGED_NEVER_RUN_SUITES。全件ゲートでも回らず、公開同期の gate 段が明示起動で回す）"
  fi
  ff_stdout_write
fi

PASSED=()
FAILED=()
# FAILED と同じ並びの verify.sh のパス。落ちた suite だけを回し直すコマンドの材料（名指し実行は
# suite 名を受けず verify.sh のパスしか受けないため。OBS-282）。
FAILED_SCRIPTS=()
SKIPPED=()
NOT_RUN=()
# 鮮度由来の赤（base 先行）。FAILED の部分集合で、終了コードには影響しない（分類のみ）。
STALE=()
CHECKS_SKIPPED_TOTAL=0
CHECKS_SKIPPED=()
# 実行した suite の経過秒。要素は `名前=整数秒`。未実行と時計不能は載せない。
# bash 3.2 に連想配列が無いので登録順の 1 配列に畳む。
ELAPSED_ENTRIES=()
# 実行した suite の CPU 時間（Issue `#3005`）。要素は `名前<TAB>times の子プロセス行`
# （例 `0m1.234s 0m0.567s` = 回収した子孫すべての user / sys）。読み方と時間予算の判定は
# tests/time-budget/budget.sh に閉じ、ここは集めて渡すだけ（末尾の ff_time_budget）。
CPU_TIMES=()
# 逐次実行の経路で、suite の出力の後ろへ `times` を足すときの区切り（一時ファイルを使わないため）
RUN_ALL_CPU_SENTINEL="__ff_run_all_cpu_times_$$__"

# ── 実行経路の共有部（Issue #595）────────────────────────────────────────────
# 「何を走らせ、どう数えるか」は逐次・並列で 1 か所へ集約する。並列化で変わるのは
# 起動のタイミングだけで、集計・skip 判定・終了コードの意味は同じコードを通す。
# suite 本文は $FF_SUITE_OUTPUT で渡す（引数に載せると skip-large のような 64KB 超の
# 出力を呼び出しのたびに複製することになる）。
FF_SUITE_OUTPUT=""

ff_suite_kind() { # <script> -> run|missing|notexec
  if [[ ! -f "$1" ]]; then
    printf 'missing\n'
  elif [[ ! -x "$1" ]]; then
    printf 'notexec\n'
  else
    printf 'run\n'
  fi
}

# 整数 Unix 秒。取れなければ非 0（計測行を出さない側へ倒す。終了コードは変えない）。
ff_epoch() {
  local n
  n="$(date +%s 2>/dev/null)" || return 1
  case "$n" in
    ''|*[!0-9]*) return 1 ;;
  esac
  printf '%s\n' "$n"
}

ff_elapsed_between() { # <t0> <t1> -> stdout 秒。いずれかが非整数なら非 0
  local t0="$1" t1="$2" d
  case "$t0" in ''|*[!0-9]*) return 1 ;; esac
  case "$t1" in ''|*[!0-9]*) return 1 ;; esac
  d=$((t1 - t0))
  if [[ "$d" -lt 0 ]]; then
    d=0
  fi
  printf '%s\n' "$d"
}

ff_record_elapsed() { # <name> <seconds>
  ELAPSED_ENTRIES+=("$1=$2")
}

# 指紋ブロックの外で呼ぶ。here-doc / head は使わない（read-only 制約と SIGPIPE 反転）。
ff_emit_elapsed() {
  local slowest
  [[ ${#ELAPSED_ENTRIES[@]} -gt 0 ]] || return 0
  ff_stdout_retry_cmd echo "elapsed-sec: ${ELAPSED_ENTRIES[*]}"
  slowest="$(printf '%s\n' "${ELAPSED_ENTRIES[@]}" | awk -F= '
    $2+0 >= 1 {
      n++
      sec[n] = $2 + 0
      ent[n] = $0
    }
    END {
      for (i = 1; i <= n; i++) {
        for (j = i + 1; j <= n; j++) {
          if (sec[j] > sec[i]) {
            ts = sec[i]; te = ent[i]
            sec[i] = sec[j]; ent[i] = ent[j]
            sec[j] = ts; ent[j] = te
          }
        }
      }
      lim = (n < 8) ? n : 8
      out = ""
      for (i = 1; i <= lim; i++) {
        out = out (i == 1 ? "" : " ") ent[i]
      }
      if (out != "") print out
    }
  ')"
  [[ -n "$slowest" ]] || return 0
  ff_stdout_retry_cmd echo "slowest: ${slowest}"
}

# verify.sh case 45-F 専用。合成の name=sec を渡してソート・上限・0 秒除外を壁時計なしで
# 実測する。本番の既定実行では未設定のまま。
if [[ -n "${FF_RUN_ALL_ELAPSED_FIXTURE:-}" ]]; then
  ELAPSED_ENTRIES=()
  set -f
  for _e in ${FF_RUN_ALL_ELAPSED_FIXTURE}; do
    case "$_e" in
      *=*) ELAPSED_ENTRIES+=("$_e") ;;
    esac
  done
  set +f
  ff_emit_elapsed
  ff_wait_cleanup_state
  exit 0
fi

ff_consume() { # <name> <kind: run|missing|notexec|gone> <script> <rc>。本文は $FF_SUITE_OUTPUT
  local name="$1" kind="$2" script="$3" suite_rc="$4"
  local checks_skipped

  if [[ "$TIMEOUT_RERUNNING" == "1" ]]; then
    case "${kind}:${suite_rc}" in
      run:0) TIMEOUT_RERUNS+=("${name}=ok") ;;
      run:124) TIMEOUT_RERUNS+=("${name}=timeout") ;;
      run:*) TIMEOUT_RERUNS+=("${name}=fail") ;;
      *) TIMEOUT_RERUNS+=("${name}=not-run") ;;
    esac
  fi

  ff_stdout_write "== $name =="

  # 起動できない suite は「未実行」として記録し、実行は続ける（ここで exit すると
  # 裏口から fail-fast が戻る）。最後に非 0 終了へ寄与させることで fail-closed を保つ。
  if [[ "$kind" == "missing" ]]; then
    echo "✗ verify script is missing: $script" >&2
    NOT_RUN+=("$name (missing)")
    ff_stdout_write
    return 0
  fi
  if [[ "$kind" == "notexec" ]]; then
    echo "✗ verify script is not executable: $script" >&2
    NOT_RUN+=("$name (not executable)")
    ff_stdout_write
    return 0
  fi
  # 並列実行の子が終了コードを残さずに消えた場合（kill -9・OOM など）。pass にも
  # fail にも倒さず「未実行」として数える — 走ったかどうかが分からない実行を
  # 成功側へ寄せないのが本ランナーの fail-closed の要（Issue #146）。
  if [[ "$kind" == "gone" ]]; then
    echo "✗ suite プロセスが終了コードを残さずに消えました: $script" >&2
    NOT_RUN+=("$name (process gone)")
    ff_stdout_write
    return 0
  fi
  # 並列実行の spool を読み出せなかった場合（一時領域の枯渇・削除など）。ここで
  # ランナーごと落とすと**残りの suite が未起動のまま消える** = 裏口からの fail-fast に
  # なるので、当該 suite だけを未実行として記録し、実行は続ける。
  if [[ "$kind" == "unreadable" ]]; then
    echo "✗ suite の出力・終了コードを spool から読み出せませんでした: $script" >&2
    NOT_RUN+=("$name (spool unreadable)")
    ff_stdout_write
    return 0
  fi

  ff_stdout_write "$FF_SUITE_OUTPUT"

  # インデント付き `○ skip` は、suite 内の一部検査だけを環境都合で飛ばしたマーカー。
  # 行頭マーカー（suite 全体の skip）とは別勘定にし、終了コードや REQUIRED_SUITES の
  # fail-closed 判定を変えない。awk は入力を最後まで読むため、大量出力でも grep -q の
  # SIGPIPE 反転を持ち込まない。
  checks_skipped=0
  # 必要な文字列が無い出力は一致が 0 件と確定する。数え方は元の正規表現を保つ。
  if [[ "$FF_SUITE_OUTPUT" == *'○ skip'* ]]; then
    checks_skipped="$(printf '%s\n' "$FF_SUITE_OUTPUT" \
      | awk '/^[[:space:]]+○ skip(:|$)/ { n++ } END { print n + 0 }')"
  fi
  if [[ "$checks_skipped" -gt 0 ]]; then
    CHECKS_SKIPPED_TOTAL=$((CHECKS_SKIPPED_TOTAL + checks_skipped))
    CHECKS_SKIPPED+=("${name}=${checks_skipped}")
  fi

  # base の鮮度が原因の赤は、変更起因の赤と**同じ形**で出ると読み手が毎回切り分ける羽目になる。
  # 並行して default branch が進む環境では、ブランチが古くなった瞬間に「base が HEAD の祖先」を
  # 要求する検査（shared-version-convergence / changelog-fragments）が落ちるため頻度が高い。
  # 切り分けを誤る方向は 2 つあり、どちらも損失が出る — 鮮度を自分のせいと読んで無駄に調査する／
  # 本物の赤を「どうせ鮮度だろう」と読んで見逃す。
  #
  # **赤であることは変えない**。古い base で「断片が揃っている」「版が収束している」と判定するのは
  # 誤りなので、skip へ倒すのは fail-open になる。変えるのは分類と、サマリーに出す次の一手だけ。
  # 判定は行頭マーカー（`○ skip` と同じ仕組み）で、パイプを使わない理由も同じ（SIGPIPE 反転）。
  if [[ $'\n'"$FF_SUITE_OUTPUT" == *$'\n✗ 鮮度:'* ]]; then
    if [[ "$suite_rc" -ne 0 ]]; then
      STALE+=("$name")
    else
      # 鮮度マーカーを出しながら緑で終わった suite は、判定を諦めて素通ししている（fail-open）。
      # 分類は「赤の読み方」を変えるものであって、赤を消す口ではない。黙って passed に数えると、
      # この PR が塞いだはずの経路が呼び出し側の書き忘れ 1 つで復活する。終了コードは変えない
      # （suite の結果は suite が決める）が、1 行言い切る。
      echo "⚠️  $name は鮮度マーカーを出しながら緑で終わりました。鮮度は分類であって skip 経路ではありません（判定を諦めていないか確認してください）" >&2
    fi
  fi

  if [[ "$suite_rc" -eq 0 ]]; then
    # 判定はシェル内の文字列マッチで行い、パイプを使わない。`printf | grep -q` だと
    # grep がマッチ時点で終了して上流の printf が SIGPIPE (141) で死に、pipefail の
    # もとでパイプライン全体が失敗扱いになる = マッチが「不一致」へ反転する。出力が
    # パイプ容量（64KB 程度）を超える suite で skip が pass に化ける fail-silent で、
    # 本 Issue が潰そうとしている masking と同じ種類の事故になる。
    # 左辺に改行を前置するのは、1 行目の `○ skip` も行頭マッチさせるため。
    if [[ $'\n'"$FF_SUITE_OUTPUT" == *$'\n○ skip'* ]]; then
      # RETRY_USED は、前の回の赤と、それより前の回し直しで合格した検査。通しの回では空
      if [[ " $RETRY_USED " == *" $name "* ]]; then
        echo "✗ 赤だった ${name} が、回し直しでは skip で終わりました（赤だった検査は合格だけを受けます）" >&2
        FAILED+=("$name")
        FAILED_SCRIPTS+=("$script")
      else
        SKIPPED+=("$name")
      fi
    else
      PASSED+=("$name")
    fi
  else
    FAILED+=("$name")
    FAILED_SCRIPTS+=("$script")
  fi
  ff_stdout_write
}

# suite へ継承させない環境変数を外し、開発者のグローバル／システム git 設定と作者環境変数を
# 隔離する。**必ず suite を起動するサブシェルの中で呼ぶ** — 本体の環境は変えない（終了時の
# ff_record_gate_head や親の dirty 判定は本体に残した値で動く）。
#   FF_GATE_RECORD_FILE … 最終記録の出力先。別 checkout の fixture が記録器を --record なしで呼ぶと、
#                         自分の git dir ではなく親の指定先へ書いて偽赤になる（OBS-414。tests/finish の GR0〜GR2）
#   FF_GATE_RECORD=0    … 最終記録を止める指定。suite が入れ子で回すランナーの記録まで止まり、記録を
#                         実測する検査（tests/merge-freshness の抽出した記録ブロック・case 39-C）が赤になる
#   FF_GATE_RECORD_IGNORE_UNTRACKED … 未追跡ファイルの除外指定（Issue `#3211`）。fixture の記録器が
#                         開発者の指定を拾うと、未追跡ファイルで DIRTY=yes を期待する検査が赤になる
#   GIT_CONFIG_GLOBAL / GIT_CONFIG_NOSYSTEM / GIT_AUTHOR_* / GIT_COMMITTER_* / EMAIL …
#                         開発者の ~/.gitconfig（user.name / user.email / core.excludesFile 等）や
#                         システム設定、既定の $XDG_CONFIG_HOME/git/ignore、OS アカウントからの自動推測を
#                         断つ（ACE-2667-1）。隔離設定ファイル（user.useConfigOnly=true と
#                         core.excludesFile=/dev/null）を使うことで、作者情報を持たない fixture の
#                         git commit が手元でも WSL・CI と同じく赤になり、core.excludesFile（*~ 等）の
#                         git check-ignore への漏れも防ぐ。tests/lib/git-fixture.sh は GIT_CONFIG_GLOBAL /
#                         GIT_CONFIG_NOSYSTEM を保持するため衝突しない。本リポジトリの実 origin へ fetch
#                         する live 検査が元の認証設定を復元できるよう、初回のみ元の値を FF_ORIG_GIT_CONFIG_SAVED 等
#                         の内部変数へ控える。lib を持たない fixture 複製時のみ /dev/null へフォールバックする
#                         （この複製経路では user.useConfigOnly / core.excludesFile=/dev/null は掛からない）。
# suite が内部で明示した指定はそのまま効く。
ff_suite_env_isolate() {
  unset FF_GATE_RECORD_FILE FF_GATE_RECORD FF_GATE_RECORD_IGNORE_UNTRACKED FF_RUN_ALL_WAIT FF_RUN_ALL_WAIT_MAX_SECONDS FF_RUN_ALL_WAIT_DIR FF_RUN_ALL_WAIT_POLL_INTERVAL FF_RUN_ALL_ALLOW_TMPDIR_ROOT
  if [[ "${FF_ORIG_GIT_CONFIG_SAVED:-0}" != "1" ]]; then
    export FF_ORIG_GIT_CONFIG_SAVED=1
    if [[ -n "${GIT_CONFIG_GLOBAL+x}" ]]; then
      export FF_ORIG_GIT_CONFIG_GLOBAL_SET=1
      export FF_ORIG_GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL"
    else
      export FF_ORIG_GIT_CONFIG_GLOBAL_SET=0
      unset FF_ORIG_GIT_CONFIG_GLOBAL
    fi
    if [[ -n "${GIT_CONFIG_NOSYSTEM+x}" ]]; then
      export FF_ORIG_GIT_CONFIG_NOSYSTEM_SET=1
      export FF_ORIG_GIT_CONFIG_NOSYSTEM="$GIT_CONFIG_NOSYSTEM"
    else
      export FF_ORIG_GIT_CONFIG_NOSYSTEM_SET=0
      unset FF_ORIG_GIT_CONFIG_NOSYSTEM
    fi
  fi
  unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
  unset GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
  local _v
  for _v in $(compgen -v GIT_CONFIG_ 2>/dev/null || true); do
    case "$_v" in
      GIT_CONFIG_KEY_*|GIT_CONFIG_VALUE_*) unset "$_v" ;;
    esac
  done
  export GIT_CONFIG_NOSYSTEM=1
  if [[ -r "$SCRIPT_DIR/lib/git-isolated.gitconfig" ]]; then
    export GIT_CONFIG_GLOBAL="$SCRIPT_DIR/lib/git-isolated.gitconfig"
  else
    export GIT_CONFIG_GLOBAL=/dev/null
  fi
}

# 逐次実行の suite を走らせたコマンド置換のサブシェルの中で呼ぶ（Issue `#3005`）。区切り行と、
# そのサブシェルの `times`（2 行目 = 回収した子 = suite のプロセス木の CPU）を出力の後ろへ足し、
# suite の終了コードをそのまま返す。関数は同じサブシェルで走るので `times` の対象は変わらない。
ff_seq_cpu_trailer() { # <suite の終了コード>
  printf '\n%s\n' "$RUN_ALL_CPU_SENTINEL"
  times
  return "$1"
}

# 監視する親だけが alarm を受け、子は bash を起動する前に専用グループを作る（ACE-2608-1）。
# 子が先に終了して孫が出力を開いたままでも、逐次のコマンド置換が EOF を待ち続けないよう、
# 出力の読み切りも監視区間に入れる。waitpid までは子の PID が再利用されない。
SUITE_DEFAULT_SECONDS=1800
SUITE_LIMITS=()
# 終了コード 124 は上限で止めた回だけ（子の失敗は 1 にまとめるので、suite 自身の `exit 124` とは混ざらない）。
ff_run_bounded() { # <登録添字> <表示名>
  local i="$1"
  # shellcheck disable=SC2016
  perl -e '
    use strict;
    use POSIX qw(WNOHANG);
    my ($limit, $script, $name) = @ARGV;
    pipe(my $in, my $out) or die "pipe: $!";
    my $pid = fork;
    defined $pid or die "fork: $!";
    if (!$pid) {
      setpgrp(0, 0) or die "setpgrp: $!";
      close $in;
      open STDOUT, ">&", $out or die "stdout: $!";
      open STDERR, ">&", $out or die "stderr: $!";
      close $out;
      exec "bash", $script or die "bash: $!";
    }
    close $out;
    $| = 1;
    my $signal;
    eval {
      # 外側のランナーがこの監視親を止めたときも、分離した内側の検査を回収する。
      local @SIG{qw(TERM INT HUP PIPE)} = (sub { $signal = shift; die "signal\n" }) x 4;
      local $SIG{ALRM} = sub { die "timeout\n" };
      alarm $limit;
      while (1) {
        my $n = sysread $in, my $buf, 65536;
        defined $n or die "read: $!";
        last unless $n;
        print $buf or die "write: $!";
      }
      waitpid($pid, 0) == $pid or die "waitpid: $!";
      alarm 0;
      exit($? == 0 ? 0 : 1);
    };
    my $reason = $@;
    @SIG{qw(TERM INT HUP PIPE ALRM)} = ("IGNORE") x 5;
    alarm 0;
    # 停止処理に入った監視親だけ外側のグループを離れる。同時に期限を迎えても、
    # 外側の KILL に内側の後始末を中断させない。分離に失敗した場合は猶予を置かない。
    my $isolated = setpgrp(0, 0);
    # 回収後に alarm が届いたとき、再利用された PID へ送らない。
    # 子が終了済みでも、出力を保持する孫が残っていればグループは存続する。
    my $state = waitpid($pid, WNOHANG);
    if ($state >= 0) {
      # 入れ子の監視親が自分の子へ停止を伝える猶予を置く。TERM を無視する子も最後に止める。
      if (kill("TERM", -$pid) && $isolated) {
        select undef, undef, undef, ($signal ? 0.1 : 0.5);
      }
      my $sent = kill "KILL", -$pid;
      kill "KILL", $pid if !$sent && $state == 0;
      waitpid($pid, 0) if $state == 0;
    }
    if ($signal) {
      $SIG{$signal} = "DEFAULT";
      kill $signal, $$;
      exit 1;
    }
    die $reason unless $reason eq "timeout\n";
    print "\nsuite timeout: $name (${limit}s)\n";
    exit 124;
  ' "${SUITE_LIMITS[$i]:-$SUITE_DEFAULT_SECONDS}" "${SCRIPTS[$i]}" "$2"
}

# ── 上限で止めた suite の回し直し（Issue `#3386`）──────────────────────────────
# 1 回目に上限で止めた suite の登録添字と、回し直した結果（`名前=ok|fail|timeout|not-run`）。
TIMEOUT_DEFERRED=()
TIMEOUT_RERUNS=()
TIMEOUT_RERUNNING=0
# 赤の回し直し（ff_rerun_red_prepare が入れる）。どれも空白区切りで、普通の回は空のまま。
RERUN_TARGETS=""    # 1 回目に赤だった検査
RERUN_CARRIED=""    # 回さずに前の合格を使う検査（名前:状態）
RERUN_REGISTERED=0  # 1 回目に選ばれていた検査の数
# 赤の 1 回の回し直しをもう使った検査（予算の測り直しと、前の回までの回し直し）
RETRY_USED=""
# 記録器へ渡した検査ごとの結果（ff_record_gate_head が入れ、赤の案内が記録と照合する）
SENT_SUITE_RESULTS=""

# 1 回目に上限で止めた suite なら、途中までの出力だけを出して保留し、0 を返す。呼び出し側は経過秒・
# CPU 時間を記録する前に呼び、0 が返ったら集計（ff_consume）へも渡さない。途中で止めた回の値や
# マーカー（`○ skip`・`✗ 鮮度:`）が残ると、回し直しの結果と混ざる。
ff_defer_timeout() { # <登録添字> <表示名> <ff_run_bounded の終了コード>。本文は $FF_SUITE_OUTPUT
  [[ "$3" -eq 124 && "$TIMEOUT_RERUNNING" == "0" && "$RERUN_RED" != "1" ]] || return 1
  TIMEOUT_DEFERRED+=("$1")
  ff_stdout_write "== $2 =="
  ff_stdout_write "$FF_SUITE_OUTPUT"
  ff_stdout_write "↻ 上限で止めたので、ほかの suite がすべて終わった後に、この suite だけを 1 回回し直して判定します"
  ff_stdout_write
}

# ほかの suite がすべて終わった後に呼ぶ。並列のゲートでは、同じ並列経路を同時 1 本で使う。`&` と `wait`
# で待つので、INT / TERM の trap が suite の終了を待たずに動く（逐次経路はコマンド置換で待つので遅れる）。
ff_rerun_timeouts() {
  [[ ${#TIMEOUT_DEFERRED[@]} -gt 0 ]] || return 0
  TIMEOUT_RERUNNING=1
  ff_stdout_write "↻ 上限で止めた ${#TIMEOUT_DEFERRED[@]} 件を、1 本ずつ 1 回だけ回し直します"
  ff_stdout_write
  # どちらの経路でも標準入力を閉じる。標準入力を読む suite が、回し直しでだけ待ち続けないようにするため。
  if [[ -n "$SPOOL" ]]; then
    local JOBS=1
    ff_run_parallel </dev/null
  else
    ff_run_sequential "${TIMEOUT_DEFERRED[@]}" </dev/null
  fi
}

ff_emit_timeout_reruns() {
  [[ ${#TIMEOUT_RERUNS[@]} -gt 0 ]] || return 0
  ff_stdout_write "timeout-rerun: ${TIMEOUT_RERUNS[*]}（上限で止め、最後に 1 本ずつ回し直した結果。timeout は 2 回目も上限を超えた suite）"
}

# 渡された登録添字の suite を、その順に 1 本ずつ実行する。一時領域を要求しない経路で、read-only
# 環境の退避先でもある。
ff_run_sequential() { # <登録添字>...
  local i script name kind suite_rc _t0 _t1 _elapsed _cpu_raw _cpu_line
  for i in "$@"; do
    script="${SCRIPTS[$i]}"
    if [[ "$USING_DEFAULT_SCRIPTS" == "1" ]]; then
      name="${script%/*}"; name="${name##*/}"
    else
      name="$(basename "$(dirname "$script")")"
    fi
    kind="$(ff_suite_kind "$script")"
    FF_SUITE_OUTPUT=""
    suite_rc=0
    if [[ "$kind" == "run" ]]; then
      # 出力を変数へ受けるのは skip マーカー判定のため。command substitution は
      # パイプで完結し一時ファイルを作らないので read-only 環境でも動く。判定後に
      # そのまま全量を出力するので、診断情報は失敗時も成功時も欠けない。
      _t0="$(ff_epoch)" || _t0=""
      # suite の出力の後ろへ区切り行とこのサブシェルの `times`（2 行目 = suite のプロセス木の
      # CPU）を足し、受け取った後で外す（Issue `#3005`。ff_seq_cpu_trailer）。
      if FF_SUITE_OUTPUT="$(ff_suite_env_isolate; ff_run_bounded "$i" "$name" 2>&1; ff_seq_cpu_trailer "$?")"; then
        suite_rc=0
      else
        suite_rc=$?
      fi
      _cpu_raw="$FF_SUITE_OUTPUT"
      _cpu_line=""
      FF_SUITE_OUTPUT="${_cpu_raw%$'\n'"$RUN_ALL_CPU_SENTINEL"*}"
      if [[ "$FF_SUITE_OUTPUT" != "$_cpu_raw" ]]; then
        _cpu_line="${_cpu_raw##*$'\n'}"
        # コマンド置換が落としていた末尾の改行を、区切りを足す前と同じく落とす
        while [[ "$FF_SUITE_OUTPUT" == *$'\n' ]]; do
          FF_SUITE_OUTPUT="${FF_SUITE_OUTPUT%$'\n'}"
        done
      fi
      _t1="$(ff_epoch)" || _t1=""
      if ff_defer_timeout "$i" "$name" "$suite_rc"; then
        continue
      fi
      if [[ -n "$_cpu_line" ]]; then
        CPU_TIMES+=("${name}"$'\t'"${_cpu_line}")
      fi
      if _elapsed="$(ff_elapsed_between "$_t0" "$_t1")"; then
        ff_record_elapsed "$name" "$_elapsed"
      fi
    fi
    ff_consume "$name" "$kind" "$script" "$suite_rc"
  done
}

# ── 起動順の記録（ヘッダー「起動順: 前回の経過秒の長い順」）────────────────────
# ELAPSED_RECORD が空なら登録順・既定の上限で走らせ、記録も書かない。
ELAPSED_RECORD=""
LAUNCH_ORDER=()
LAUNCH_ORDER_NOTE=""

ff_resolve_elapsed_record() {
  local d
  ELAPSED_RECORD=""
  [[ "$FF_ENTERED_NESTED" == "0" ]] || return 0
  if [[ -n "${FF_RUN_ALL_ELAPSED_RECORD:-}" ]]; then
    ELAPSED_RECORD="$FF_RUN_ALL_ELAPSED_RECORD"
    return 0
  fi
  # 明示引数の実行は上書きが無ければ記録を使わない。if 形で書くのは、merge-freshness が
  # 「明示引数なら鮮度記録を飛ばす」縮退の復活を同じ字面の 1 行で見張っているため（別の関数）。
  if [[ "$USING_DEFAULT_SCRIPTS" != "1" ]]; then
    return 0
  fi
  # git は common dir をサブディレクトリから引くと相対パスで返すので、実在するディレクトリへ
  # 移って絶対パスへ直す（案内に出すパスを読める形にする）。
  d="$(cd "$SCRIPT_DIR" 2>/dev/null && d="$(git rev-parse --git-common-dir 2>/dev/null)" && [[ -n "$d" ]] && cd "$d" 2>/dev/null && pwd -P)" || return 0
  [[ -n "$d" ]] || return 0
  ELAPSED_RECORD="$d/ff-dev-toolkit/run-all-elapsed.tsv"
}

# suite の表示名。出力・elapsed-sec と同じ導き方にする（記録の読み書きで名前がずれないように）。
ff_suite_name() { # <script>
  local n
  if [[ "$USING_DEFAULT_SCRIPTS" == "1" ]]; then
    n="${1%/*}"; n="${n##*/}"
  else
    n="$(basename "$(dirname "$1")")"
  fi
  printf '%s\n' "$n"
}

# 記録の形式検査。1 行でも `<suite 名>\t<秒>` でなければ非 0（部分的に読んで並べ替えると、
# 崩れた行の suite だけが「記録なし」として先頭へ動き、崩れが順序の差として紛れる）。空も非 0。
ff_elapsed_record_valid() { # <file>
  awk -F '\t' '
    NF != 2 || $1 !~ /^[A-Za-z0-9._-]+$/ || $2 !~ /^[0-9]+$/ { bad = 1 }
    { n++ }
    END { exit (bad || n == 0) ? 1 : 0 }
  ' "$1" 2>/dev/null
}

# LAUNCH_ORDER に起動する添字の順を置く。並べ替えられない回は登録順を置き、その理由を
# LAUNCH_ORDER_NOTE へ残す（記録を使わない回 = ELAPSED_RECORD が空の回は何も残さない）。
ff_plan_launch_order() {
  local total="${#SCRIPTS[@]}" i name names="" planned counts
  local -a order
  LAUNCH_ORDER=()
  LAUNCH_ORDER_NOTE=""
  for ((i = 0; i < total; i++)); do
    LAUNCH_ORDER+=("$i")
  done
  [[ -n "$ELAPSED_RECORD" ]] || return 0
  if [[ ! -e "$ELAPSED_RECORD" ]]; then
    LAUNCH_ORDER_NOTE="登録順（前回の経過秒の記録がありません: ${ELAPSED_RECORD}）"
    return 0
  fi
  if [[ ! -f "$ELAPSED_RECORD" || ! -r "$ELAPSED_RECORD" ]] || ! ff_elapsed_record_valid "$ELAPSED_RECORD"; then
    LAUNCH_ORDER_NOTE="登録順（前回の経過秒の記録を読めないか、形式が崩れています: ${ELAPSED_RECORD}）"
    return 0
  fi
  for ((i = 0; i < total; i++)); do
    name="$(ff_suite_name "${SCRIPTS[$i]}")"
    names="${names}${name}"$'\n'
  done
  # 1 行目は「記録あり 記録なし」の件数、2 行目は登録順の上限秒、3 行目は起動する添字。並べ替えは
  # awk の中で完結させる（パイプで sort へ渡すと上流の失敗が終了コードから消える）。
  # 名前は環境変数で渡す（-v は値のエスケープを解釈し、改行入りの値を受けない awk がある）。
  if ! planned="$(FF_RUN_ALL_LAUNCH_NAMES="$names" awk -v fallback="$SUITE_DEFAULT_SECONDS" -F '\t' '
    { sec[$1] = $2 + 0 }
    END {
      n = split(ENVIRON["FF_RUN_ALL_LAUNCH_NAMES"], nm, "\n")
      for (i = 1; i <= n; i++) {
        if (i == n && nm[i] == "") continue
        m++
        idx[m] = i - 1
        known[m] = (nm[i] in sec) ? 1 : 0
        s[m] = known[m] ? sec[nm[i]] : 0
        # 負荷の変動に前回の 5 倍を取り、短い検査にも 5 分を確保する。異常値でも 1 時間で止める。
        limit = known[m] ? s[m] * 5 : fallback
        if (known[m] && limit < 300) limit = 300
        if (limit > 3600) limit = 3600
        limits = limits (m == 1 ? "" : " ") limit
        if (known[m]) nk++; else nu++
      }
      # 挿入ソート（安定）: 記録なしを先に、記録ありは秒の降順。同順位は登録順を保つ
      for (i = 2; i <= m; i++) {
        ti = idx[i]; tk = known[i]; ts = s[i]
        j = i - 1
        while (j >= 1 && (known[j] > tk || (known[j] == tk && tk == 1 && s[j] < ts))) {
          idx[j + 1] = idx[j]; known[j + 1] = known[j]; s[j + 1] = s[j]
          j--
        }
        idx[j + 1] = ti; known[j + 1] = tk; s[j + 1] = ts
      }
      print (nk + 0) " " (nu + 0)
      print limits
      out = ""
      for (i = 1; i <= m; i++) out = out (i == 1 ? "" : " ") idx[i]
      print out
    }
  ' "$ELAPSED_RECORD" 2>/dev/null)"; then
    LAUNCH_ORDER_NOTE="登録順（前回の経過秒の記録を読めないか、形式が崩れています: ${ELAPSED_RECORD}）"
    return 0
  fi
  counts="${planned%%$'\n'*}"
  planned="${planned#*$'\n'}"
  # 添字の並びは数字と空白だけで、件数が登録数と一致する場合だけ採る（それ以外は登録順のまま）。
  # here-string は一時ファイルを要求するので使わない（冒頭の read-only 制約）。
  set -f
  # shellcheck disable=SC2206
  SUITE_LIMITS=(${planned%%$'\n'*})
  # shellcheck disable=SC2206 # 数字と空白だけの並びを単語分割で配列にする（直後で検査する）
  order=(${planned#*$'\n'})
  set +f
  if [[ "${#order[@]}" -ne "$total" ]]; then
    LAUNCH_ORDER_NOTE="登録順（前回の経過秒から起動順を組み立てられませんでした: ${ELAPSED_RECORD}）"
    return 0
  fi
  # 0〜total-1 をちょうど 1 回ずつ含む並びだけを採る（重複や範囲外は、起動されない suite や
  # set -u での途中死になる）。
  local seen=" "
  for i in "${order[@]}"; do
    case "$i" in
      ''|*[!0-9]*) seen="" ; break ;;
    esac
    if [[ "$i" -ge "$total" || "$seen" == *" $i "* ]]; then
      seen=""
      break
    fi
    seen="${seen}${i} "
  done
  if [[ -z "$seen" ]]; then
    LAUNCH_ORDER_NOTE="登録順（前回の経過秒から起動順を組み立てられませんでした: ${ELAPSED_RECORD}）"
    return 0
  fi
  LAUNCH_ORDER=("${order[@]}")
  LAUNCH_ORDER_NOTE="前回の経過秒の長い順（記録なし ${counts##* } 件を先に、記録あり ${counts%% *} 件を秒の降順で起動）"
}

# 鮮度検査（FRESHNESS_SUITES。Issue `#3342`）を先頭へ、速い検査（EARLY_LAUNCH_SUITES。Issue `#3389`）を
# その次へ、所要の記録の有無に関係なく動かす。残りの並びは変えない。記録を使わない回（明示引数・入れ子）は
# 対象外。照合は記録と同じ suite 名で行う — 起動順しか変えないので、別の場所にある同名の suite に
# 当たっても結果は変わらない。この回の一覧に無い名前は何もしない（足さない）。
ff_launch_priority_first() {
  local i name want head_names="" early_names="" early_hits=""
  local -a head early rest
  [[ -n "$ELAPSED_RECORD" && ${#LAUNCH_ORDER[@]} -gt 0 ]] || return 0
  head=()
  early=()
  rest=()
  for i in "${LAUNCH_ORDER[@]}"; do
    name="$(ff_suite_name "${SCRIPTS[$i]}")"
    case " ${FRESHNESS_SUITES[*]} " in
      *" $name "*) head+=("$i"); head_names="${head_names:+$head_names }$name"; continue ;;
    esac
    case " ${EARLY_LAUNCH_SUITES[*]-} " in
      *" $name "*) early_hits="${early_hits}${name}=${i} " ;;
      *) rest+=("$i") ;;
    esac
  done
  # 名簿に書いた順に並べる（所要の長い順のままだと、数秒で終わる検査が長い検査の後ろへ回る）。
  if [[ -n "$early_hits" ]]; then
    for want in "${EARLY_LAUNCH_SUITES[@]}"; do
      for i in $early_hits; do
        [[ "${i%=*}" == "$want" ]] || continue
        early+=("${i##*=}")
        early_names="${early_names:+$early_names }$want"
      done
    done
  fi
  [[ $((${#head[@]} + ${#early[@]})) -gt 0 ]] || return 0
  LAUNCH_ORDER=()
  # bash 3.2 の set -u は空配列の展開を未定義として落とすので、中身がある組だけ足す。
  if [[ ${#head[@]} -gt 0 ]]; then
    LAUNCH_ORDER+=("${head[@]}")
    LAUNCH_ORDER_NOTE="${LAUNCH_ORDER_NOTE}。鮮度検査 ${#head[@]} 件（${head_names}）を先頭で起動"
  fi
  if [[ ${#early[@]} -gt 0 ]]; then
    LAUNCH_ORDER+=("${early[@]}")
    LAUNCH_ORDER_NOTE="${LAUNCH_ORDER_NOTE}。速い検査 ${#early[@]} 件（${early_names}）を残りより先に起動"
  fi
  if [[ ${#rest[@]} -gt 0 ]]; then LAUNCH_ORDER+=("${rest[@]}"); fi
}

# 今回 pass した suite の経過秒で記録を更新する（赤・skip の短い秒数を載せると、直った次の回に
# その suite が最後に起動されて、この節が減らしたい末尾の待ちを作る）。前回の記録が形式どおりに
# 読めた回は、今回更新しなかった suite の行を残す（崩れた記録は捨てて今回の分だけで書き直す）。
# 書けない回は黙って戻る（終了コードは変えない）。一時ファイルは記録と同じディレクトリに置き、
# rename で置き換える（並行するゲートが書き途中の記録を読まないように）。
ff_write_elapsed_record() {
  local dir tmp prev=/dev/null entry name sec passed=" " lines=""
  [[ -n "$ELAPSED_RECORD" && ${#ELAPSED_ENTRIES[@]} -gt 0 && ${#PASSED[@]} -gt 0 ]] || return 0
  # 記録の場所に通常ファイル以外（ディレクトリなど）が在れば書かない（rename がその中へ入る）。
  if [[ -e "$ELAPSED_RECORD" && ! -f "$ELAPSED_RECORD" ]]; then
    return 0
  fi
  for name in "${PASSED[@]}"; do
    passed="${passed}${name} "
  done
  for entry in "${ELAPSED_ENTRIES[@]}"; do
    name="${entry%=*}"; sec="${entry##*=}"
    [[ "$passed" == *" ${name} "* ]] || continue
    lines="${lines}${name}"$'\t'"${sec}"$'\n'
  done
  [[ -n "$lines" ]] || return 0
  dir="${ELAPSED_RECORD%/*}"
  [[ "$dir" != "$ELAPSED_RECORD" ]] || dir="."
  mkdir -p "$dir" 2>/dev/null || return 0
  if [[ -f "$ELAPSED_RECORD" ]] && ff_elapsed_record_valid "$ELAPSED_RECORD"; then
    prev="$ELAPSED_RECORD"
  fi
  # 同じ common dir を別の PID 名前空間（コンテナ等）と共有しても名前が衝突しにくいようにする。
  tmp="${ELAPSED_RECORD}.tmp.$$.${RANDOM}"
  # 2>/dev/null を先に置く: 一時ファイルを作れない回（書けないディレクトリ）のシェルの
  # エラー文も捨てる（後に置くと、リダイレクトの失敗はその前の stderr へ出る）。
  # 回し直した suite の秒は 1 本だけで走らせた値で短い。前の記録を下げると次の回の上限も下がるので、
  # 前の記録より長いときだけ採る。
  if FF_RUN_ALL_ELAPSED_NEW="$lines" FF_RUN_ALL_ELAPSED_RERUNS=" ${TIMEOUT_RERUNS[*]-}" awk -F '\t' '
    BEGIN {
      n = split(ENVIRON["FF_RUN_ALL_ELAPSED_NEW"], a, "\n")
      for (i = 1; i <= n; i++) {
        if (split(a[i], kv, "\t") != 2) continue
        if (kv[1] ~ /^[A-Za-z0-9._-]+$/ && kv[2] ~ /^[0-9]+$/ && !(kv[1] in cur_sec)) { cur_sec[kv[1]] = kv[2]; order[++m] = kv[1] }
      }
    }
    !($1 in cur_sec) { print; next }
    index(ENVIRON["FF_RUN_ALL_ELAPSED_RERUNS"], " " $1 "=") && $2 + 0 > cur_sec[$1] + 0 { cur_sec[$1] = $2 }
    END { for (i = 1; i <= m; i++) printf "%s\t%s\n", order[i], cur_sec[order[i]] }
  ' "$prev" 2>/dev/null >"$tmp"; then
    mv -f "$tmp" "$ELAPSED_RECORD" 2>/dev/null || rm -f "$tmp" 2>/dev/null || true
  else
    rm -f "$tmp" 2>/dev/null || true
  fi
  return 0
}

# 並列実行で suite が赤で終わったことを見つけた時点に、1 行で知らせる（形と出さない場合は冒頭の
# 「赤が決まった時点の知らせ」）。結果には関わらないので、読めない・数字でない回は黙って戻る。
ff_emit_early_fail() { # <登録添字>
  local rc sec
  rc="$(cat "$SPOOL/$1.rc" 2>/dev/null)" || return 0
  case "$rc" in
    ''|*[!0-9]*|0|124) return 0 ;;
  esac
  sec="$(cat "$SPOOL/$1.elapsed" 2>/dev/null)" || sec=""
  ff_stdout_write "early-fail: suite=$(ff_suite_name "${SCRIPTS[$1]}") rc=${rc} sec=${sec:-unknown} log=$SPOOL/$1.out"
}

# 並列実行。${SPOOL}（mktemp -d 済み）を要求する。起動順は LAUNCH_ORDER、出力は登録順。
# 回し直し（TIMEOUT_RERUNNING=1）では、保留した suite だけを起動して出力する。
ff_run_parallel() {
  local total="${#SCRIPTS[@]}"
  local i k=0 next_print=0 running=0 suite_rc _elapsed name _cpu_line
  # 配列名の DONE / PIDS を避けるのは shellcheck 対策。`DONE[$i]=1` が文頭に来ると
  # `done` キーワードの大文字違い（SC1081）+ `[` の前のスペース欠落（SC1069）と読まれる。
  local -a SUITE_KIND SUITE_PID SUITE_DONE SUITE_LAUNCHED

  # 起動できない suite はスロットを使わないので、最初から完了扱いにする（出力は登録順で
  # その位置に来たときに出す）。
  for ((i = 0; i < total; i++)); do
    if [[ "$TIMEOUT_RERUNNING" == "1" && " ${TIMEOUT_DEFERRED[*]} " != *" $i "* ]]; then
      SUITE_KIND[$i]=settled
    else
      SUITE_KIND[$i]="$(ff_suite_kind "${SCRIPTS[$i]}")"
    fi
    SUITE_PID[$i]=0
    SUITE_LAUNCHED[$i]=0
    if [[ "${SUITE_KIND[$i]}" == "run" ]]; then
      SUITE_DONE[$i]=0
    else
      SUITE_DONE[$i]=1
    fi
  done
  if [[ "${#LAUNCH_ORDER[@]}" -ne "$total" ]]; then
    LAUNCH_ORDER=()
    for ((i = 0; i < total; i++)); do
      LAUNCH_ORDER+=("$i")
    done
  fi

  while [[ "$next_print" -lt "$total" ]]; do
    # 空きスロットへ LAUNCH_ORDER の順に投入する
    while [[ "$k" -lt "$total" && "$running" -lt "$JOBS" ]]; do
      i="${LAUNCH_ORDER[$k]}"
      k=$((k + 1))
      if [[ "${SUITE_KIND[$i]}" != "run" ]]; then
        continue
      fi
      SUITE_LAUNCHED[$i]=1
      # 出力はファイルへ落とし、終了コードは**本文を書き終えた後に** rename で置く。
      # 「rc ファイルの実在 = その suite の出力が完成している」を、親が追加の同期
      # なしに読めるようにするため（部分的に書かれた出力を完成品として読まない）。
      (
        set +e
        ff_suite_env_isolate
        _t0="$(ff_epoch)"
        ff_run_bounded "$i" "$(ff_suite_name "${SCRIPTS[$i]}")" >"$SPOOL/$i.out" 2>&1
        _rc=$?
        # 子の失敗は監視親が 1 にまとめる。監視親そのものの SIGKILL は rc を残せない（gone）。
        if [[ "$_rc" == 137 ]]; then exit 137; fi
        # このサブシェルの `times` の 2 行目 = 回収した子（suite のプロセス木）の CPU（Issue `#3005`）。
        # rc より先に置くので「rc の実在 ⟹ times も書き終えている」が成り立つ
        times >"$SPOOL/$i.times" 2>/dev/null || :
        _t1="$(ff_epoch)"
        if _elapsed="$(ff_elapsed_between "$_t0" "$_t1")"; then
          printf '%s\n' "$_elapsed" >"$SPOOL/$i.elapsed.part"
          mv -f "$SPOOL/$i.elapsed.part" "$SPOOL/$i.elapsed"
        fi
        printf '%s\n' "$_rc" >"$SPOOL/$i.rc.part"
        mv -f "$SPOOL/$i.rc.part" "$SPOOL/$i.rc"
      ) &
      SUITE_PID[$i]=$!
      running=$((running + 1))
    done

    # 完了を回収してスロットを空ける（起動済みで未完了のものだけ）
    for ((i = next_print; i < total; i++)); do
      [[ "${SUITE_LAUNCHED[$i]}" == "1" && "${SUITE_DONE[$i]}" == "0" ]] || continue
      if [[ -f "$SPOOL/$i.rc" ]]; then
        SUITE_DONE[$i]=1
        running=$((running - 1))
        ff_emit_early_fail "$i"
        continue
      fi
      # rc を残さず子が消えた実行を「未実行」へ倒す。判定は必ず
      # 「rc 不在 → pid 消滅 → なお rc 不在」の順で行う — 先に pid を見ると、
      # rename 直後に終了した子（正常完了）を gone と取り違える。
      if ! kill -0 "${SUITE_PID[$i]}" 2>/dev/null && [[ ! -f "$SPOOL/$i.rc" ]]; then
        SUITE_KIND[$i]=gone
        SUITE_DONE[$i]=1
        running=$((running - 1))
      fi
    done

    # 出力は完了順ではなく**登録順**に、suite 単位でまとめて出す。完了順に出すと
    # 同じ suite 一覧でも実行のたびに並びが変わり、前回との差分が読めなくなる。
    while [[ "$next_print" -lt "$total" ]] && [[ "${SUITE_DONE[$next_print]}" == "1" ]]; do
      i="$next_print"
      if [[ "$USING_DEFAULT_SCRIPTS" == "1" ]]; then
        name="${SCRIPTS[$i]%/*}"; name="${name##*/}"
      else
        name="$(basename "$(dirname "${SCRIPTS[$i]}")")"
      fi
      next_print=$((next_print + 1))
      [[ "${SUITE_KIND[$i]}" != "settled" ]] || continue
      FF_SUITE_OUTPUT=""
      suite_rc=0
      if [[ "${SUITE_KIND[$i]}" == "run" ]]; then
        # 読み出しの失敗で set -e に落ちない。落ちるとサマリーも出ないまま
        # 残りの suite が未起動で消える（ff_consume の unreadable 分岐の理由）。
        if suite_rc="$(cat "$SPOOL/$i.rc" 2>/dev/null)" \
          && FF_SUITE_OUTPUT="$(cat "$SPOOL/$i.out" 2>/dev/null)"; then
          if ff_defer_timeout "$i" "$name" "$suite_rc"; then
            # 1 回目の rc が残ると、回し直しが始まった時点で終わったものと読まれる。
            rm -f "$SPOOL/$i".* 2>/dev/null || true
            continue
          fi
          if _elapsed="$(cat "$SPOOL/$i.elapsed" 2>/dev/null)"; then
            case "$_elapsed" in
              ''|*[!0-9]*) ;;
              *) ff_record_elapsed "$name" "$_elapsed" ;;
            esac
          fi
          _cpu_line=""
          if [[ -f "$SPOOL/$i.times" ]] && { read -r _ && read -r _cpu_line; } <"$SPOOL/$i.times" 2>/dev/null \
            && [[ -n "$_cpu_line" ]]; then
            CPU_TIMES+=("${name}"$'\t'"${_cpu_line}")
          fi
          rm -f "$SPOOL/$i.out" "$SPOOL/$i.rc" "$SPOOL/$i.elapsed" "$SPOOL/$i.times" 2>/dev/null || true
        else
          SUITE_KIND[$i]=unreadable
          suite_rc=0
          FF_SUITE_OUTPUT=""
        fi
      fi
      ff_consume "$name" "${SUITE_KIND[$i]}" "${SCRIPTS[$i]}" "$suite_rc"
    done

    if [[ "$next_print" -lt "$total" ]]; then
      # 投入すべき suite が残っておらず、先頭 suite だけが未完了の局面では、
      # ポーリングではなくその子を直接 wait する。登録順にしか出力できない以上
      # ここで待つのは無駄にならず、**PID 再利用で kill -0 が生き続ける形**も
      # ここで解ける（wait は自分の子でない PID には即座に返るため、戻った時点で
      # rc が無ければ gone と確定してよい）。ほかの suite がまだ走っている間（running > 1）は
      # wait しない。wait の間は回収が止まり、ほかの suite の赤を先頭が終わるまで
      # 知らせられないため（Issue `#3389`）。
      #
      # 残余リスク: 投入待ちが残っている局面（k < total）で子が rc を
      # 残さず死に、かつその PID が別プロセスへ再利用されると、スロットが空かず
      # ポーリングが続く（全件を投入し終えた後は、ほかが終わった時点で下の wait が解く。
      # 同時に 2 本以上がこの形になった回だけが残る）。この場合ランナーはサマリー行を出さないので
      # 「サマリー行が出ていない実行は緑ではない」（docs/04-quality/TESTING.md）で
      # fail-closed に落ちる — 偽の緑にはならない。全件を投入し終えていて走っているのが
      # 1 本だけなら、それは未完了の先頭 suite なので、その PID を待ってよい。
      if [[ "$k" -ge "$total" && "$running" -eq 1 ]] \
        && [[ "${SUITE_DONE[$next_print]}" == "0" ]] \
        && [[ "${SUITE_KIND[$next_print]}" == "run" ]]; then
        wait "${SUITE_PID[$next_print]}" 2>/dev/null || true
        if [[ ! -f "$SPOOL/$next_print.rc" ]]; then
          SUITE_KIND[$next_print]=gone
          SUITE_DONE[$next_print]=1
          running=$((running - 1))
        fi
      else
        sleep "$FF_POLL_INTERVAL"
      fi
    fi
  done

  wait 2>/dev/null || true
}

# ── 同時実行数と実行経路の解決（Issue #595）──────────────────────────────────
FF_POLL_INTERVAL=0.1
if ! sleep "$FF_POLL_INTERVAL" 2>/dev/null; then
  # 小数秒を受けない sleep（POSIX 準拠の実装）では 1 秒刻みへ落とす。刻みが粗いと
  # スロットの再充填が遅れるだけで、結果は変わらない。
  FF_POLL_INTERVAL=1
fi

ff_detect_cpus() {
  local n
  n="$(getconf _NPROCESSORS_ONLN 2>/dev/null || true)"
  if [[ ! "$n" =~ ^[1-9][0-9]*$ ]]; then
    n="$(sysctl -n hw.ncpu 2>/dev/null || true)"
  fi
  if [[ ! "$n" =~ ^[1-9][0-9]*$ ]]; then
    n=4
  fi
  printf '%s\n' "$n"
}

FF_JOBS_CAP=5
# 明示指定として受け付ける上限。桁数を先に見るのは、正規表現を通る巨大値をそのまま
# 算術比較へ渡すと bash の整数が符号あり 64bit で折り返し、`-gt 1` が偽になって
# **警告なしに逐次へ化ける**ため（同時に、桁数を見ないと 100000 並列の投入も通る）。
FF_JOBS_LIMIT=256
ff_resolve_jobs() {
  local raw cpus
  raw="${FF_RUN_ALL_JOBS:-}"
  if [[ -n "$raw" ]]; then
    if [[ "$raw" =~ ^[1-9][0-9]*$ ]]; then
      if [[ "${#raw}" -le 3 && "$raw" -le "$FF_JOBS_LIMIT" ]]; then
        printf '%s\n' "$raw"
        return 0
      fi
      echo "⚠️  FF_RUN_ALL_JOBS が上限 ${FF_JOBS_LIMIT} を超えています: ${raw} — 既定の同時実行数で続行します" >&2
    else
      echo "⚠️  FF_RUN_ALL_JOBS を解釈できません（1 以上の整数のみ）: ${raw} — 既定の同時実行数で続行します" >&2
    fi
  fi
  # 入れ子の実行（外側の run-all.sh から suite として呼ばれた回）は、明示指定が
  # 無ければ逐次で走らせる。外側の同時実行数と掛け算になり、実時間の上限を見る
  # suite の幅を負荷経由で食うため。
  if [[ "$FF_ENTERED_NESTED" == "1" ]]; then
    printf '1\n'
    return 0
  fi
  cpus="$(ff_detect_cpus)"
  if [[ "$cpus" -gt "$FF_JOBS_CAP" ]]; then
    printf '%s\n' "$FF_JOBS_CAP"
  else
    printf '%s\n' "$cpus"
  fi
}

# 赤の回し直し（FF_RUN_ALL_RERUN_RED=1。ADR-106 規則 A・C。Issue `#3394`）の準備。直前の記録が使えることを
# 確かめ、回す検査へ SCRIPTS を絞る。使えない回は suite を回さず、記録も変えずに 1 で終わる。
ff_rerun_red_refuse() { # <理由>
  echo "✗ 赤の検査だけの回し直しはできない: $1" >&2
  echo "  検査は 1 つも回していません（記録も変えていません）。通しで最初から回してください:" >&2
  echo "    $(ff_run_guard_prefix)$(ff_run_mode_prefix)bash $(printf '%q' "$SELF_PATH")" >&2
  ff_wait_cleanup_state
  exit 1
}

ff_rerun_red_prepare() {
  local recorder="$SCRIPT_DIR/../scripts/record-gate-head.sh" record="" results="" prefix="" entry name state script
  local names=" " external=" ${EXTERNAL_STATE_SUITES[*]} "
  local -a entries=() kept=()
  record="$(cd "$SCRIPT_DIR" && bash "$recorder" --print-path 2>/dev/null)" || record=""
  [[ -n "$record" && -f "$record" && -r "$record" ]] || ff_rerun_red_refuse "前の回の記録を読めない"
  [[ "$(ff_rerun_red_field RECORD_VERSION)" == "1" ]] || ff_rerun_red_refuse "前の回の記録の版を解釈できない"
  [[ "$(ff_rerun_red_field STATUS)" == "fail" ]] || ff_rerun_red_refuse "直前の記録が赤の回ではない"
  [[ -n "$FF_GATE_START_HEAD" && "$(ff_rerun_red_field COMMIT)" == "$FF_GATE_START_HEAD" ]] \
    || ff_rerun_red_refuse "前の回と今のコミットが違う"
  [[ "$(ff_rerun_red_field BRANCH)" == "$(git -C "$SCRIPT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null)" ]] \
    || ff_rerun_red_refuse "前の回と今のブランチが違う"
  [[ "$(ff_rerun_red_field DIRTY)" == "no" ]] || ff_rerun_red_refuse "前の回の作業ツリーに変更が残っていた"
  results="$(ff_rerun_red_field SUITE_RESULTS)"
  [[ -n "$results" ]] || ff_rerun_red_refuse "前の回の記録に、引き継げる検査ごとの結果が無い（回し直しは 1 回だけ）"
  prefix="$(ff_run_mode_prefix)"
  [[ "$(ff_rerun_red_field RUN_PREFIX)" == "${prefix% }" ]] || ff_rerun_red_refuse "前の回と実行モードの前置が違う"

  IFS=' ' read -r -a entries < <(printf '%s\n' "$results") || true
  for entry in ${entries[@]+"${entries[@]}"}; do
    name="${entry%%:*}"
    state="${entry#*:}"
    case "$state" in pass | pass-used | skip | red) ;; *) ff_rerun_red_refuse "検査ごとの結果の形が違う（${entry}）" ;; esac
    [[ "$names" != *" $name "* ]] || ff_rerun_red_refuse "検査ごとの結果に同じ名前が 2 つある（${name}）"
    names="${names}${name} "
    [[ "$state" != "red" ]] || RERUN_TARGETS="${RERUN_TARGETS:+$RERUN_TARGETS }$name"
    case "$state" in red | pass-used) RETRY_USED="$RETRY_USED $name" ;; esac
  done
  [[ -n "$RERUN_TARGETS" ]] || ff_rerun_red_refuse "前の回の記録に赤の検査が無い"
  [[ ${#entries[@]} -eq ${#SCRIPTS[@]} ]] || ff_rerun_red_refuse "前の回と今回で、選ばれた検査が違う"
  for script in "${SCRIPTS[@]}"; do
    name="${script%/*}"; name="${name##*/}"
    [[ "$names" == *" $name "* ]] || ff_rerun_red_refuse "前の回と今回で、選ばれた検査が違う（${name}）"
    state=" $results "; state="${state#*" $name:"}"; state="${state%% *}"
    if [[ "$state" == pass* && "$external" != *" $name "* ]]; then
      RERUN_CARRIED="${RERUN_CARRIED:+$RERUN_CARRIED }$name:$state"
    else
      kept+=("$script")
    fi
  done

  ff_rerun_red_spend rerun-red "赤の検査だけの回し直しを開始: ${RERUN_TARGETS}" \
    || ff_rerun_red_refuse "回し直しを始めた記録を書けない"
  RERUN_REGISTERED=${#SCRIPTS[@]}
  SCRIPTS=("${kept[@]}")
  ff_stdout_write "↻ 赤の検査だけの回し直し: 前の回の ${RERUN_REGISTERED} 件中 ${#SCRIPTS[@]} 件を回します（赤だった検査: ${RERUN_TARGETS}）"
  ff_stdout_write
}

ff_rerun_red_field() { # <キー>。record は呼び出し元の変数
  sed -n "s/^$1=//p" "$record" 2>/dev/null | head -n 1
}

# 検査を回し始める前に、前の回の結果を使い切る。途中で止めた回の後に残っていると、止めるまでに出た赤を
# 捨てて、前の回の赤だけで合格にできる。
ff_rerun_red_spend() { # <記録の MODE> <記録の RESULT>
  ( cd "$SCRIPT_DIR" && bash "$SCRIPT_DIR/../scripts/record-gate-head.sh" --gate "tests/run-all.sh" \
      --status fail --mode "$1" --expect-head "$FF_GATE_START_HEAD" --result "$2" )
}

# 通しの回の側。最後に記録を書かない回（ff_record_gate_head の早期 return）は、前の回の記録に触れない。
ff_rerun_red_expire() {
  local record=""
  [[ "$USING_DEFAULT_SCRIPTS" == "1" && "${FF_GATE_RECORD:-1}" != "0" && ${#SCRIPTS[@]} -gt 0 ]] || return 0
  record="$(cd "$SCRIPT_DIR" && bash "$SCRIPT_DIR/../scripts/record-gate-head.sh" --print-path 2>/dev/null)" || return 0
  [[ -n "$(ff_rerun_red_field SUITE_RESULTS)" ]] || return 0
  ff_rerun_red_spend started "通しの回を開始" && return 0
  # 続けると、この回を途中で止めたときに、出た赤を捨てて前の回の結果で合格にできる
  echo "✗ 前の赤の回の記録を無効にできない: ${record}" >&2
  echo "  検査は 1 つも回していません。記録に書けるようにするか、記録を消してから回してください" >&2
  ff_wait_cleanup_state
  exit 1
}

JOBS="$(ff_resolve_jobs)"

if [[ ${#SCRIPTS[@]} -gt 0 ]] && ! command -v perl >/dev/null 2>&1; then
  echo "✗ suite の経過時間の監視には Perl が必要です。perl を PATH に追加して再実行してください。" >&2
  exit 2
fi

if [[ "$RERUN_RED" == "1" ]]; then
  ff_rerun_red_prepare
  JOBS=1
else
  ff_rerun_red_expire
fi

# 並列実行は spool ディレクトリを要求する。確保できない環境では逐次へ退避する
# （skip も失敗もしない。実行対象と結果は同じで、所要時間だけが伸びる）。
SPOOL=""
if [[ "$JOBS" -gt 1 && ${#SCRIPTS[@]} -gt 1 ]]; then
  # spool の後片付けに EXIT トラップは**置かない**。`trap 'rm -rf ...' EXIT` は
  # トラップ最終コマンドの成功が終了ステータスを上書きし、途中死を rc=0 に化けさせる
  # （tests/run-all/verify.sh case 12 が suite 側で実測した形。23 本中 20 本）。rc を
  # 保存する版でも直らない — `set -u` による死ではトラップ突入時の $? が 0 になるため、
  # 保存した「0」で exit してしまう。**ランナーの終了コードを守る方を採る**：後片付けは
  # 正常完了時に明示的に行い、途中で死んだ回は $TMPDIR に ff-run-all-spool.* を
  # 残す（OS の一時領域の掃除に委ねる。名前で識別できる）。
  if SPOOL="$(mktemp -d "${TMPDIR:-/tmp}/ff-run-all-spool.XXXXXX" 2>/dev/null)"; then
    :
  else
    SPOOL=""
    echo "⚠️  一時領域を確保できないため逐次実行へ退避します（実行対象と結果は同じで、所要時間だけが伸びます）" >&2
  fi
fi

# 走行中マーカー（ゲート分の記録から入れ子の実行を除くための実体）。env を隔離して本ランナーを
# 再起動する suite（`env -u FF_RUN_ALL_NESTED` / `env -i`）では FF_ENTERED_NESTED が届かず、
# 入れ子の回が 1 回ずつ「ゲート」として gate.tsv へ積まれる（実測: 全件ゲート 1 周で explicit
# 60〜70 行）。環境変数は隔離で落ちるが、プロセスの親子関係は落ちない。そこで suite を走らせる
# 直前に、このリポジトリの git dir（鮮度記録 gate-record と同じ ff-dev-toolkit/ 配下。worktree
# ごと）へ自分の PID 名のファイルを置き、中身に自分の開始時刻（ps -o lstart=）を書く。記録側
# （ff_gate_marker_nested）は「祖先プロセスのマーカーが在る」回を入れ子として記録しない。
#
# 後片付けは記録ブロックの直後で明示的に行う（EXIT トラップは置かない — spool と同じ理由で
# 途中死の rc を 0 に化けさせる）。途中で死んだ回の残骸は次の回がここで掃く（PID が生きて
# いないもの）。PID の再利用で残骸が別プロセスを指しても、開始時刻が一致しないので入れ子に
# 誤判定しない。git dir が無い・書けない・ps が無い回は何もしない（従来の環境変数の判定だけ
# が残る。ゲートは止めない）。入れ子（FF_ENTERED_NESTED=1）の回は置かない。
#
# 開始時刻は `LC_ALL=C TZ=UTC0` で取る（読む側 ff_gate_marker_nested も同じ）。lstart の表記は
# ロケールと TZ で変わり、外側（利用者の ja_JP.UTF-8）と env を隔離した子（C.UTF-8 へ固定される）
# で同じプロセスの開始時刻が別の文字列になる。LC_TIME だけでは LC_ALL に負ける。開始時刻を
# 取れない回はマーカーを置かない（空のマーカーは空同士で一致して入れ子に誤判定しうる）。
GATE_MARKER_FILE=""
# >>> ff-gate-marker-block（tests/effort-contract/verify.sh 14j がこの関数定義を抽出して、
# 親プロセスで置いたマーカーを子の記録ブロックが入れ子と判定することを実測する。範囲は関数定義だけ）
ff_gate_marker_set() {
  local dir f p start root_phys=""
  [[ "${FF_ENTERED_NESTED:-0}" == "0" ]] || return 0
  dir="$(git -C "$SCRIPT_DIR" rev-parse --absolute-git-dir 2>/dev/null)" || return 0
  [[ -n "$dir" ]] || return 0
  if declare -F ff_gate_marker_write >/dev/null 2>&1; then
    root_phys="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
    [[ -z "$root_phys" ]] || root_phys="$(ff_gate_phys_dir "$root_phys" 2>/dev/null || printf '%s' "$root_phys")"
    GATE_MARKER_FILE="$(ff_gate_marker_write "$dir" "tests/run-all.sh" "$root_phys" 2>/dev/null || true)"
    return 0
  fi
  dir="$dir/ff-dev-toolkit/run-all-in-flight"
  mkdir -p "$dir" 2>/dev/null || return 0
  for f in "$dir"/*; do
    p="${f##*/}"
    case "$p" in '' | *[!0-9]*) continue ;; esac
    kill -0 "$p" 2>/dev/null || rm -f "$f" "${f}.meta" 2>/dev/null || true
  done
  start="$(LC_ALL=C TZ=UTC0 ps -o lstart= -p "$$" 2>/dev/null)" || return 0
  [[ -n "$start" ]] || return 0
  printf '%s\n' "$start" > "$dir/$$" 2>/dev/null || return 0
  GATE_MARKER_FILE="$dir/$$"
}
# <<< ff-gate-marker-block
ff_gate_marker_set

# INT / TERM 中断時だけ走行中マーカーを即時回収する（EXIT trap は置かない — case 12 維持）。
if [[ -n "$GATE_MARKER_FILE" || -n "$GATE_ACTIVE_MARKER_FILE" || -n "$GATE_WAIT_MARKER_FILE" ]]; then
  trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup INT "$GATE_MARKER_FILE"; else rm -f "$GATE_MARKER_FILE" "${GATE_MARKER_FILE}.meta" 2>/dev/null || true; trap - INT; kill -s INT "$$" 2>/dev/null || exit 1; fi' INT
  trap 'if declare -F ff_gate_signal_cleanup >/dev/null 2>&1; then ff_gate_signal_cleanup TERM "$GATE_MARKER_FILE"; else rm -f "$GATE_MARKER_FILE" "${GATE_MARKER_FILE}.meta" 2>/dev/null || true; trap - TERM; kill -s TERM "$$" 2>/dev/null || exit 1; fi' TERM
fi

# >>> ff-security-record-notice-block
# セキュリティ確認の記録が古いか無いときに、最初の suite が始まる前に 1 行で知らせる（Issue `#3388`）。
# 記録の不足で止めるのはマージ前の確認（finish.sh precheck）で、ここはゲートに時間を使う前の知らせだけ。
# 合否・終了コード・選ばれる suite は変えない。判定は finish.sh security-record に任せ、新しい判定を作らない。
#
# 要否は PR の比較元との差分で決まる。比較元は既定ブランチとは限らないので、先に PR を探す。PR が無い回
# （既定ブランチの先端・公開リリースのゲートなど）と、remote がローカルのパスの一時リポジトリでは何も出さない。
SECURITY_NOTICE_SECONDS=20
# 子をプロセスグループごと KILL する。`alarm` を掛けて exec する形では止まらない — gh は Go 製で、
# Go のランタイムは SIGALRM を受けても終了しない（実測: 2 秒の指定で 8 秒たっても終わらなかった）。
ff_security_notice_bounded() { # <秒> <cmd...>
  # shellcheck disable=SC2016
  perl -e '
    use strict;
    my $limit = shift;
    my $pid = fork;
    defined $pid or exit 125;
    if (!$pid) { setpgrp(0, 0); exec @ARGV; exit 127 }
    $SIG{$_} = sub { kill "KILL", -$pid; waitpid $pid, 0; exit 124 } for qw(ALRM INT TERM HUP);
    alarm $limit;
    waitpid $pid, 0;
    exit($? & 127 ? 125 : $? >> 8);
  ' "$@"
}
# 知らせることが無い回は何も出さない。<作業用ディレクトリ> の後片付けは呼び出し側が行う。
ff_security_notice_line() { # <作業用ディレクトリ>
  local tmp="$1" finish="" root="" url="" branch="" head_sha="" gate="" filter="" meta="" number="" base_name="" base="" state=""
  local unverified="security-record: 未確認 — セキュリティ確認の記録が最新か分かりません。"
  finish="$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd -P)/scripts/finish.sh"
  [[ -f "$finish" ]] || return 0
  root="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)" || return 0
  head_sha="$(git -C "$root" rev-parse --verify --quiet HEAD 2>/dev/null)" || return 0
  # PR を持てない remote（未設定・ローカルのパス）には問い合わせない
  url="$(git -C "$root" remote get-url origin 2>/dev/null)" || url=""
  case "$url" in '' | /* | ./* | ../* | file:*) return 0 ;; esac
  # ブランチ名で引く。detached の回（finish.sh clean-gate など）は、先端が HEAD と同じ PR を探す
  branch="$(git -C "$root" symbolic-ref --quiet --short HEAD 2>/dev/null)" || branch=""
  filter='map(select(.isCrossRepository | not)) | if length > 1 then "multiple" else first | select(.) | ([.number, .baseRefName, .baseRefOid] | @tsv), .body end'
  if [[ -n "$branch" ]]; then
    set -- --head "$branch"
  else
    set -- --limit 200
    filter="map(select(.headRefOid == \"$head_sha\")) | $filter"
  fi
  if ! (cd "$root" && GH_PROMPT_DISABLED=1 ff_security_notice_bounded "$SECURITY_NOTICE_SECONDS" \
    gh pr list --state open "$@" --json number,baseRefName,baseRefOid,headRefOid,isCrossRepository,body \
    --jq "$filter") > "$tmp/pr" 2>/dev/null < /dev/null; then
    printf '%s\n' "${unverified}PR を読めないためです（gh が無い・未ログイン・通信の失敗・${SECURITY_NOTICE_SECONDS} 秒の上限）。ゲートは続けます"
    return 0
  fi
  [[ -s "$tmp/pr" ]] || return 0
  IFS= read -r meta < "$tmp/pr" || return 0
  if [[ "$meta" == multiple ]]; then
    printf '%s\n' "${unverified}このブランチの開いている PR が 2 件以上あり、どの記録を見るか決められないためです。ゲートは続けます"
    return 0
  fi
  IFS=$'\t' read -r number base_name base <<< "$meta"
  tail -n +2 "$tmp/pr" > "$tmp/body"
  # GitHub が返す比較元のコミットが手元に無ければ、追跡しているブランチで代える（同じ名前のタグとまぎれない形で
  # 渡す）。照合に使うのは HEAD との共通祖先なので、比較元が先へ進んだだけなら結果は変わらない。
  git -C "$root" cat-file -e "${base}^{commit}" 2>/dev/null || base="refs/remotes/origin/${base_name}"
  # rc 1（未完了・判定不能）でも判定行は出るので、rc は見ない
  (cd "$root" && FF_DEV_TOOLKIT_ROOT="${finish%/scripts/finish.sh}" \
    bash "$finish" security-record --body-file "$tmp/body" --base "$base") > "$tmp/result" 2>/dev/null || true
  gate="$(awk 'sub(/^SECURITY_REVIEW_GATE=/, "") { v = $0 } END { print v }' "$tmp/result" 2>/dev/null)" || gate=""
  case "$gate" in
    not-required | off | dedicated | alternative) return 0 ;;
    incomplete)
      state="ありません"
      ! grep -q '^SECURITY_RECORD_GATE=recorded$' "$tmp/result" || state="古いか、書きかけです"
      printf '%s\n' "security-record: 要確認 — PR ${number} のセキュリティ確認は、今のコミット ${head_sha:0:7} に対する記録が${state}。このまま緑になってもマージ前の確認で止まり、確認のやり直しで直しが入ると、このゲートの結果は使えません。ゲートは続けます"
      ;;
    *) printf '%s\n' "${unverified}PR ${number} の記録を判定できないためです（finish.sh security-record で理由が出ます）。ゲートは続けます" ;;
  esac
}
ff_security_record_notice() {
  local tmp="" line=""
  [[ "$USING_DEFAULT_SCRIPTS" == "1" ]] || return 0
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/ff-security-notice.XXXXXX" 2>/dev/null)" || return 0
  # コマンド置換で受けると、GitHub を待つ間は INT / TERM の trap が動かない。`&` と `wait` で待つ。
  # partial clone で足りないものを git が取りに行くと、上限の外で通信を待つので、取りに行かせない。
  (export GIT_NO_LAZY_FETCH=1; ff_security_notice_line "$tmp") > "$tmp/line" &
  wait "$!" || :
  line="$(cat "$tmp/line" 2>/dev/null)" || line=""
  rm -rf "$tmp" 2>/dev/null || :
  [[ -z "$line" ]] || ff_stdout_write "$line"
}
# <<< ff-security-record-notice-block

[[ ${#SCRIPTS[@]} -eq 0 ]] || ff_security_record_notice

if [[ ${#SCRIPTS[@]} -eq 0 ]]; then
  # 変更ベースの選択で交差が 0 件だった回だけがここへ来る（それ以外の 0 件は上流で止まる）。
  # 実行したのは登録照合（メタ検査）だけであることをサマリーで名乗る。
  :
elif [[ -n "$SPOOL" ]]; then
  ff_stdout_write "🧵 並列実行: 同時実行数 ${JOBS}（逐次に戻すには FF_RUN_ALL_JOBS=1）"
  ff_resolve_elapsed_record
  ff_plan_launch_order
  ff_launch_priority_first
  if [[ -n "$LAUNCH_ORDER_NOTE" ]]; then
    ff_stdout_write "🧵 起動順: ${LAUNCH_ORDER_NOTE}"
  fi
  ff_stdout_write
  ff_run_parallel
  ff_rerun_timeouts
  ff_write_elapsed_record
  # 正常完了時だけ後片付けする（EXIT トラップを置かない理由は spool 確保側のコメント）。
  rm -rf "$SPOOL"
  SPOOL=""
else
  ff_resolve_elapsed_record
  ff_plan_launch_order
  ff_run_sequential "${!SCRIPTS[@]}"
  ff_rerun_timeouts
fi

# ---- サマリー --------------------------------------------------------------
# 「実行した suite 数」と「失敗/スキップ/未実行の suite 名」を必ず出す。総数と
# 実行数が食い違ったまま success を名乗らないことが、本 Issue の masking 対策の本体。
ff_emit_summary_head
ff_emit_elapsed
ff_emit_timeout_reruns
ff_emit_startup_load
# 変更ベースの選択（ADR-062）: 選んだ件数と根拠（suite 名 ← 変更パス ← token）を出す。
# `suites: selected=` は部分実行であることを機械が読む行で、交差 0 件の回も 0 を明示する
# （空集合を「全部通った」と読ませない）。全件へ倒した回は理由を出す。
# 赤の回し直しの回も部分実行なので、どのモードでも同じ行を出す（registered は 1 回目に選ばれた数）。
if [[ "$RERUN_RED" == "1" ]]; then
  ff_stdout_write "suites: selected=${#SCRIPTS[@]} registered=${RERUN_REGISTERED}"
elif [[ "$CHANGED_MODE" == "1" ]]; then
  ff_stdout_write "suites: selected=${#SCRIPTS[@]} registered=${CHANGED_REGISTERED}"
  if [[ ${#SCRIPTS[@]} -eq 0 ]]; then
    ff_stdout_write "🎯 変更ベースの選択: 変更 ${CHANGED_FILE_COUNT} 件と交差する suite は 0 件 — suite は 1 つも実行しておらず、実行したのは登録照合（メタ検査）だけ（base=${CHANGED_BASE_LABEL}）"
  else
    ff_stdout_write "🎯 変更ベースの選択: base=${CHANGED_BASE_LABEL} / 変更 ${CHANGED_FILE_COUNT} 件 → ${#SCRIPTS[@]} / ${CHANGED_REGISTERED} suite（根拠: suite ← 変更パス ← 参照 token）"
    for _ce in "${CHANGED_EVIDENCE[@]}"; do
      ff_stdout_write "🎯   ${_ce}"
    done
  fi
  if [[ -n "$CHANGED_DOC_HIT" ]]; then
    ff_stdout_write "doc-contract: bundle=${#CHANGED_DOC_SUITES[@]} added=${CHANGED_DOC_ADDED}"
  fi
  if [[ "${#CHANGED_NEVER_RUN_DROPPED[@]}" -gt 0 ]]; then
    ff_stdout_write "never-run: excluded=${#CHANGED_NEVER_RUN_DROPPED[@]} (${CHANGED_NEVER_RUN_DROPPED[*]})"
  fi
elif [[ -n "$CHANGED_FALLBACK_REASON" ]]; then
  ff_stdout_write "🎯 変更ベースの選択は全件実行へ倒れた（理由: ${CHANGED_FALLBACK_REASON}）"
fi
if [[ ${#CHECKS_SKIPPED[@]} -gt 0 ]]; then
  ff_stdout_write "○ checks skipped (suite内の部分skip。suite-level skippedとは別勘定): ${CHECKS_SKIPPED[*]}"
fi

# 高速モードの除外は「何を検証していないか」ごとサマリーへ明示する。除外は total にも
# skipped にも数えない — 環境都合の skip（検証したかったが出来なかった）と、意図的な
# 除外（検証しないと決めた）を混ぜると、必須 skip 判定の意味が壊れるため。
if [[ "$FAST_MODE" == "1" ]]; then
  if [[ ${#FAST_EXCLUDED[@]} -gt 0 ]]; then
    # 除外のうち REQUIRED_SUITES 掲載が何件かを出す。名簿は持たず 2 つの配列の積を取るだけ
    # （導出のみ。ADR-031 の方針）。件数を出さないと、読み手が「環境都合で消えたら赤にすると
    # 宣言した suite」が意図的に落ちていることに気づけない（ADR-034 §影響）。
    _fast_excl_required=0
    for _fe in "${FAST_EXCLUDED[@]}"; do
      for _r in "${REQUIRED_SUITES[@]}"; do
        if [[ "$_fe" == "$_r" ]]; then
          _fast_excl_required=$((_fast_excl_required + 1))
          break
        fi
      done
    done
    ff_stdout_write "⚡ 高速モードで selftest ${#FAST_EXCLUDED[@]} 件を除外した（うち REQUIRED_SUITES 掲載 ${_fast_excl_required} 件 — 既定では必須 skip の fail-closed 保護がこれらへ及ばない。これらが担う検査〔対の本体 suite に対するゲート検出力。対の実在を代理指標にしているため、除外側に live な照合が残ることもある〕は未実施。全件実行は FF_RUN_ALL_FULL=1）: ${FAST_EXCLUDED[*]}"
  else
    ff_stdout_write "⚡ 高速モード: 除外対象の selftest は 0 件だった（除外は行っていない）"
  fi
  # 対を持たない selftest は除外しない。「-selftest なのに走っている」を読み手が
  # 例外や漏れと誤読しないよう、件数と理由を明示する（ADR-031）。
  if [[ ${#FAST_KEPT_SELFTEST[@]} -gt 0 ]]; then
    ff_stdout_write "⚡ 対になる本体 suite を持たない selftest ${#FAST_KEPT_SELFTEST[@]} 件は除外しなかった（その検査対象を見る suite が他に無いため。必須 skip の許可時はこの中に skip も含まれうる）: ${FAST_KEPT_SELFTEST[*]}"
  fi
fi

if [[ ${#SKIPPED[@]} -gt 0 ]]; then
  ff_stdout_write "○ skipped (環境都合で検証本体が未実行): ${SKIPPED[*]}"
fi

# 必須名簿の suite が skip したら失敗として扱う（既定）。環境都合で回せない場合は
# FF_RUN_ALL_ALLOW_SKIP で**明示的に宣言**する。黙って消えることを無くすのが目的で、
# 許容そのものを禁じているわけではない。
REQUIRED_SKIPPED=()
if [[ "$USING_DEFAULT_SCRIPTS" == "1" && ${#SKIPPED[@]} -gt 0 ]]; then
  _allow="${FF_RUN_ALL_ALLOW_SKIP:-}"
  if [[ "$_allow" == "all" ]]; then
    echo "⚠️  FF_RUN_ALL_ALLOW_SKIP=all — 必須 suite の skip を許容しています（検証されていない不変条件があります）" >&2
  else
    # カンマ区切りも受ける
    _allow="${_allow//,/ }"
    for _s in "${SKIPPED[@]}"; do
      for _r in "${REQUIRED_SUITES[@]}"; do
        [[ "$_s" == "$_r" ]] || continue
        _declared=0
        for _a in $_allow; do [[ "$_a" == "$_s" ]] && { _declared=1; break; }; done
        [[ "$_declared" -eq 1 ]] || REQUIRED_SKIPPED+=("$_s")
      done
    done
  fi
fi
if [[ ${#REQUIRED_SKIPPED[@]} -gt 0 ]]; then
  echo "✗ 環境都合で消してはいけない suite が skip しました: ${REQUIRED_SKIPPED[*]}" >&2
  echo "  これらが守る不変条件には代替の検査がありません（必要な実行環境は各 suite のコメントを参照）。" >&2
  echo "  回せない環境なら、理由を承知のうえで明示的に外してください:" >&2
  # 案内は**実行中のモードを保つ形**で出す。高速モードは既定なので前置は要らないが、
  # 全件実行中に前置を落とした案内を出すと、コピペした利用者が気づかないまま既定（高速）へ
  # 落ちる — 既定反転（ADR-034）で前置が要る側が入れ替わった。
  #
  # 同じ理由で、依存ガードをオプトアウトして走った回は再現コマンドにも前置を残す。この案内へ
  # 到達しているのは「依存が無いまま必須 suite が skip した」回なので、前置を落とした行をコピペ
  # すると起動ガードに止められて、案内どおりに再実行できない（案内が自分で自分を無効化する）。
  MODE_PREFIX=""
  [[ "$FAST_MODE" == "1" ]] || MODE_PREFIX="FF_RUN_ALL_FULL=1 "
  # 変更ベースの部分ゲートの回は、同じ指定（FF_RUN_ALL_CHANGED）を写す。全件の前置へ化けさせると、
  # 通常 PR の再実行が全件モードへ上がる（Issue `#3004`。全件へ倒れた回も同じ指定で再び倒れる）。
  [[ "$CHANGED_REQUESTED" != "1" ]] || MODE_PREFIX="FF_RUN_ALL_CHANGED=$(printf '%q' "$_ff_orig_changed") "
  [[ "$ALLOW_MISSING_MCP_DEPS" != "1" ]] || MODE_PREFIX="${MODE_PREFIX}FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=1 "
  REQUIRED_SKIP_RERUN="${MODE_PREFIX}FF_RUN_ALL_ALLOW_SKIP=\"${REQUIRED_SKIPPED[*]}\" bash tests/run-all.sh"
  echo "    ${REQUIRED_SKIP_RERUN}" >&2
fi
if [[ ${#NOT_RUN[@]} -gt 0 ]]; then
  echo "✗ not run (suite を起動できなかった): ${NOT_RUN[*]}" >&2
fi
ff_emit_stale_guidance() {
  local _stale_ref
  echo "✗ stale (base が先行しているための赤を含む): ${STALE[*]}" >&2
  _stale_ref="$(git -C "$SCRIPT_DIR" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" || _stale_ref="origin/<default-branch>"
  echo "  取り込んでから回し直してください: git merge ${_stale_ref}（履歴を畳んでよいなら git rebase ${_stale_ref}）" >&2
  echo "  取り込んでも同じ suite が赤いままなら、それは変更起因の赤です。" >&2
}
if [[ ${#FAILED[@]} -gt 0 ]]; then
  echo "✗ failed: ${FAILED[*]}" >&2
  # 直した後に通しを丸ごと回し直す前に、落ちた suite だけを緑にできるようにする（Issue `#2533`）。
  # パスは絶対パスにして %q で引用する（suite 名・ディレクトリを渡すと名指し実行は 1 本も走らない —
  # OBS-282。プラグインの配置先は空白を含みうる）。部分実行なので記録は STATUS=partial になり、
  # マージ直前の照合で合格の証拠にはならない — 通しの 1 回は省かない。
  # 実行モードの前置は保つ（全件モードでだけ赤になる suite が、前置を落とした再実行で緑に化けない
  # ように。上の必須 skip の再現コマンドと同じ理由）。明示引数の実行は FF_RUN_ALL_FULL=1 だけを写す。
  # 変更ベースの部分ゲートの回（CHANGED_REQUESTED）は FAST_MODE=0 でも全件の前置を付けない。suite は
  # FF_RUN_ALL_FULL 無しの環境で走っており、前置を付けると回し直しの環境が元の実行と変わる（Issue `#3004`）。
  _rerun_prefix=""
  if [[ "${FF_RUN_ALL_FULL:-}" == "1" ]] || [[ "$USING_DEFAULT_SCRIPTS" == "1" && "$FAST_MODE" != "1" && "$CHANGED_REQUESTED" != "1" ]]; then
    _rerun_prefix="FF_RUN_ALL_FULL=1 "
  fi
  _rerun_cmd="${_rerun_prefix}bash $(printf '%q' "$SELF_PATH")"
  for _fs in "${FAILED_SCRIPTS[@]}"; do
    case "$_fs" in
      /*) ;;
      *) _fs="$PWD/$_fs" ;;
    esac
    _rerun_cmd="${_rerun_cmd} $(printf '%q' "$_fs")"
  done
  _stale_only=0
  if [[ ${#NOT_RUN[@]} -eq 0 && -z "${REQUIRED_SKIPPED[*]:-}" && -n "${STALE[*]:-}" ]]; then
    _stale_only=1
    for _sf in "${FAILED[@]}"; do
      _sf_hit=0
      for _ss in "${STALE[@]}"; do
        [[ "$_sf" == "$_ss" ]] && { _sf_hit=1; break; }
      done
      [[ "$_sf_hit" -eq 1 ]] || { _stale_only=0; break; }
    done
  fi
  if [[ "$_stale_only" -eq 1 ]]; then
    ff_emit_stale_guidance
    # 通しの前置は実行モードを保つ。変更ベースの部分ゲートの回は同じ FF_RUN_ALL_CHANGED の指定で
    # 回し直す（全件モードへ上げない。Issue `#3004`）。ただし base をコミット SHA で固定した指定は、
    # 取り込んだ後も古い base を測り、印（COVERS_DIFF）が PR の base と一致しない。上の案内が取り込む先
    # （origin/HEAD）と同じ `1` へ戻す。ref 名の指定（origin/develop など）は実行時に解決し直すので写す。
    _full_rerun_prefix="$_rerun_prefix"
    if [[ "$CHANGED_REQUESTED" == "1" ]]; then
      _full_rerun_changed="$_ff_orig_changed"
      _full_rerun_sha_re='^[0-9a-fA-F]{7,64}$'
      if [[ "$_full_rerun_changed" =~ $_full_rerun_sha_re ]]; then
        _full_rerun_changed=1
      fi
      _full_rerun_prefix="FF_RUN_ALL_CHANGED=$(printf '%q' "$_full_rerun_changed") "
    fi
    _full_rerun_cmd="${_full_rerun_prefix}bash $(printf '%q' "$SELF_PATH")"
    echo "  base を取り込んで通しで 1 回回し直す（マージの根拠になる）:" >&2
    echo "    ${_full_rerun_cmd}" >&2
    echo "  落ちた suite だけを回し直す（確認用・部分実行。マージの根拠にならない）:" >&2
    echo "    ${_rerun_cmd}" >&2
  else
    echo "  落ちた suite だけを回し直す（部分実行。合格の証拠には通しの 1 回が別に要る）:" >&2
    echo "    ${_rerun_cmd}" >&2
  fi
fi
# 鮮度由来の赤は failed の内訳として**別行で**名指しする（failed からは外さない — 赤は赤のまま）。
# 次の一手が変更起因の赤とは違う（コードを直すのではなく base を取り込む）ので、行を分けないと
# 読み手は failed 一覧の中からそれを毎回自分で切り分けることになる。
if [[ ${#STALE[@]} -gt 0 && "${_stale_only:-0}" -ne 1 ]]; then
  # 分類は suite 粒度で、鮮度と変更起因は**同じ suite で同時に立ちうる**（shared-version-convergence は
  # 100 件超の検査を持つ）。「変更起因ではない」と言い切ると、この節が自分で名指しした 2 番目の
  # 誤読方向（本物の赤を鮮度で片付ける）をランナー自身が助長する。「含む」に留める。
  ff_emit_stale_guidance
fi

# node_modules 不在に起因する必須 skip / FULL での fail は、markdownlint 系 / mcp-* 系 /
# ace-* 系 / docs-scan-mirror / live-ace-gates 系にまたがる（各 suite のコメント参照）。
# 個々の skip/fail 理由を suite ごとに読み解かなくても、原因は
# 「plugins/ff-dev-toolkit/mcp/node_modules の実在」1点に単純化できるため、判定はそこだけを
# 見る（既存の ○ skip 行に埋もれないための可視化。検査の新設ではない）。
#
# 既定一覧のうち**ガードが発火する回**はこの行まで来ないが、ここへ届く経路は 3 つ残る:
# （1）明示引数の実行（ガードの対象外）（2）FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=1 のオプトアウト
# （3）mcp/package.json を持たない checkout（公開配布物・fixture 複製。入れる先が無いので
# ガードは掛からないが、node_modules を要る suite は skip する）。どれも案内が最後の手掛かりに
# なるので消さない。判定対象は起動ガードで解決済み（末尾は esbuild の簡易案内だけを維持する。
# 起動ガードは npm ls の診断で esbuild 以外の欠落も名指しする）。
if [[ ! -x "$MCP_ESBUILD" && ( ${#SKIPPED[@]} -gt 0 || ${#FAILED[@]} -gt 0 ) ]]; then
  ff_stdout_write "○ 案内: 同梱 MCP の依存が揃っていないため一部 suite が skip / fail した可能性があります（未検出: ${MCP_ESBUILD}）。全件ゲート前に次を実行してください: npm ci --prefix plugins/ff-dev-toolkit/mcp"
fi

# ── 走行中に汚れなかったかを終了時に再評価する（fail-loud。終了コードは変えない）─────
# 起動ガード（上流）が見るのは**起動時点**の汚れだけである。clean で起動した後、走行中
# （数分〜十数分）にレビュー指摘の編集を当てた回は最後まで回りきり、鮮度記録が `DIRTY=yes`
# になって、マージ直前の照合（scripts/check-merge-freshness.sh）が「判定不能」を返して初めて
# 「その実行は証拠にならなかった」と分かる。記録側は実行の後にしか汚れを知らせないので、
# 気づくのはいつも手遅れの側である（OBS-005）。ここで記録を書く**前**に 1 行言い切る。
#
# **終了コードは suite の結果だけで決める**。汚れは検証結果の失敗ではないし、実行結果その
# ものは捨てない（どの suite が緑だったかはサマリーに残る）。記録も従来どおり `DIRTY=yes`
# で書かれ、照合側が判定不能として報告する — 黙って緑にはならない。
#
# 述語は起動ガード・記録側と同じ（`git status --porcelain` の stdout が非空。未追跡も数える）。
# 除外指定（FF_GATE_RECORD_IGNORE_UNTRACKED）が無い回はここで最小の再評価に留める（起動ガードの
# 述語も同じ理由でこのファイルに直書きされている。記録器を持たない fixture 複製でも動くように）。
# 指定がある回だけ、記録器の `--print-dirty` に同じ述語で問い合わせる（ff_gate_dirty_with_ignore）。
#
# 旗が立つのは「起動ガードが clean と断定できた既定一覧の回」だけ。明示引数の実行と
# `FF_RUN_ALL_ALLOW_DIRTY=1` の回は元から証拠にならず、後者で「走行中に汚れた」と言うのは
# 端的に嘘になる。
if [[ "$STARTED_CLEAN" == "1" ]]; then
  END_DIRTY_RC=0
  END_DIRTY_OUT="$(git -C "$SCRIPT_DIR" status --porcelain --untracked-files=normal 2>/dev/null)" || END_DIRTY_RC=$?
  # 未追跡ファイルの除外指定がある回は、起動ガードと同じく記録器の述語で残りを判定し直す
  # （Issue `#3211`）。判定できなかった回は「確認できませんでした」へ倒す（clean と断定しない）。
  if [[ "$END_DIRTY_RC" -eq 0 && -n "$END_DIRTY_OUT" && -n "${FF_GATE_RECORD_IGNORE_UNTRACKED:-}" ]]; then
    if ff_gate_dirty_with_ignore; then
      END_DIRTY_OUT="$GATE_DIRTY_REMAIN"
    else
      END_DIRTY_RC=1
    fi
  fi
  if [[ "$END_DIRTY_RC" -ne 0 ]]; then
    # 起動時は読めた木が終了時に読めない（リポジトリごと消えた等）。clean と断定できない
    # 以上、無言で済ませない。
    echo "⚠️  終了時に作業ツリーの状態を確認できませんでした（起動時は clean でした）。この実行が鮮度記録の証拠になるかは判定できません。" >&2
  elif [[ -n "$END_DIRTY_OUT" ]]; then
    echo "⚠️  作業ツリーが走行中に汚れたため、この実行は鮮度記録の証拠になりません（鮮度記録が書かれる回は DIRTY=yes になり、マージ直前の照合は「判定不能」になります）" >&2
    # 一覧の打ち切りは起動ガードと同じ 20 行（案内文が羅列で流れないように）。
    printf '%s\n' "$END_DIRTY_OUT" | sed -n '1,20p' | sed 's/^/    /' >&2
    END_DIRTY_N="$(printf '%s\n' "$END_DIRTY_OUT" | sed -n '$=')"
    if [[ "${END_DIRTY_N:-0}" -gt 20 ]]; then
      echo "    … 他 $(( END_DIRTY_N - 20 )) 件" >&2
    fi
    echo "  この実行の結果自体は上のサマリーのとおりです（終了コードは suite の結果だけで決まります）。証拠が要るなら変更をコミットしてから回し直してください。" >&2
  fi
fi

# >>> ff-gate-record-block（tests/merge-freshness/verify.sh がこの関数定義を抽出して
# 隔離環境で実行し、記録が実際に書かれることを実測する。マーカーを消すとその検査が
# 「抽出 0 行」で赤くなる。範囲は**関数定義だけ**にすること — 呼び出し側まで含めると
# 抽出したコードが exit を持ち込む）
#
# 通過した実行が**どのコミットを測ったのか**を記録し、マージ直前の鮮度照合
# （scripts/check-merge-freshness.sh）が「リモート先端 == 実測対象」を機械で言える
# ようにする（Issue #880）。
#
# 明示引数の実行も記録する。ただし**全件緑へ昇格しない形**で記録する — 名指しした
# suite しか回っていない結果が「ゲートが通った」としてマージの根拠になると fail-open
# になるため、緑は `--status partial` として書く（照合側は一致していても「判定不能」
# として報告し、何を検証したのかを `--suites` の中身から名指しする）。
#
# 記録そのものを飛ばしていた頃は、名指し実行しか走らない収束経路（CHANGELOG footer
# 追従など）を通った PR には「最後の全件記録 = 別コミット」だけが残り、鮮度照合が
# 必ず赤くなった。毎回無視するゲートは、そのうち本当の赤も無視される（Issue #892）。
#
# 緑の記録は PASSED > 0 も自分で確かめる（後段の件数ガードは呼び出し位置より下に
# あるので当てにしない）。この帰結として `SUITES=` が空 ⟺ 部分実行ではない、が成り立つ。
#
# **赤い実行も記録する（--status fail）。** 書かずに済ませると、同じコミットで前回
# 通った記録が残り、照合は無出力の exit 0 を返す — 「一度通ったコミット」が「いま
# 通るコミット」に化ける。明示引数の赤も同じ理由で `fail` のまま記録する（`partial`
# へ落とすと、赤い実行が前回の緑を無効化しそこねる）。
#
# `FF_GATE_RECORD=0` は明示引数の経路にも掛ける。記録を止める逃げ道を経路ごとに
# 差別化すると、「どちらの経路なら止まるのか」を読み手が別途覚えることになる。
#
# 記録の失敗は**検証結果の失敗ではない**。1 行警告して終了コードは変えない
# （記録が無ければ照合側が「判定不能」として報告する。黙って緑にはならない）。
# 赤の原因が**すべて**鮮度分類（base の先行）の suite だけで説明できるとき、その suite 名を
# 空白区切りで出す（そうでなければ何も出さない）。起動できなかった suite・必須 skip が 1 件でも
# あれば鮮度では説明できないので出さない。記録は「取り込んで名指しで回し直す」を照合側が
# 案内するための材料で、赤を緑へ読み替える口ではない（Issue `#1893`）。STALE / REQUIRED_SKIPPED は
# 記録ブロックを単独で抽出して走らせる検査では未定義でありうるので、未定義 = 空として読む。
ff_stale_only_failed() {
  local f s hit
  [[ ${#FAILED[@]} -gt 0 && ${#NOT_RUN[@]} -eq 0 ]] || return 0
  # bash 3.2 の set -u 下では空配列の "${arr[@]}" が unbound になるので、`:-` で要素の有無を見て
  # から展開する
  [[ -z "${REQUIRED_SKIPPED[*]:-}" ]] || return 0
  # 時間予算の赤（Issue `#3005`）を含む回は鮮度赤だけではない。名指しの再実行は予算を判定しない
  # ので、ここで鮮度赤だけと記録すると予算の赤が案内ごと素通りになる。`:-0` は記録ブロックを単独で
  # 抽出して走らせる検査（tests/merge-freshness）のため
  [[ "${TIME_BUDGET_FAILED:-0}" != "1" ]] || return 0
  [[ -n "${STALE[*]:-}" ]] || return 0
  for f in "${FAILED[@]}"; do
    hit=0
    for s in "${STALE[@]}"; do
      [[ "$f" == "$s" ]] && { hit=1; break; }
    done
    [[ "$hit" -eq 1 ]] || return 0
  done
  printf '%s' "${FAILED[*]}"
}

# 実行モード（記録の MODE=）。fast / full は既定一覧の丸ごと、changed / explicit は部分実行。
# 変更ベースの選択（ADR-062）は既定一覧から絞った部分実行なので、明示引数と同じ側へ写す。
# `:-0` は記録ブロックを単独で抽出して走らせる検査のため。
ff_gate_mode() {
  if [[ "${USING_DEFAULT_SCRIPTS:-0}" == "1" && "${CHANGED_MODE:-0}" != "1" ]]; then
    if [[ "${FAST_MODE:-0}" == "1" ]]; then printf 'fast'; else printf 'full'; fi
  else
    if [[ "${CHANGED_MODE:-0}" == "1" ]]; then printf 'changed'; else printf 'explicit'; fi
  fi
}

# 赤の回が、検査だけの回し直し（FF_RUN_ALL_RERUN_RED=1。Issue `#3394`）へ引き継ぐ検査ごとの結果
# （`名前:状態` の空白区切り）。回し直しで合格にしてはいけない回は何も出さない: 必須 skip・予算・未コミットの
# 変更のどれかを判定していない回と、赤か skip の検査が、もう 1 回の回し直しを使っている回。
# `:-` は記録ブロックを単独で抽出して走らせる検査のため。
ff_suite_results() {
  local script name entry state out="${RERUN_CARRIED:-}" red used="${RETRY_USED:-} "
  [[ "${USING_DEFAULT_SCRIPTS:-0}" == "1" && "${ALLOW_DIRTY:-0}" != "1" ]] || return 0
  [[ "${TIME_BUDGET_JUDGED:-0}" == "1" && "${TIME_BUDGET_FAILED:-0}" != "1" ]] || return 0
  red=" ${FAILED[*]:-} ${REQUIRED_SKIPPED[*]:-} "
  for entry in ${NOT_RUN[@]+"${NOT_RUN[@]}"}; do red="${red}${entry%% (*} "; done
  for entry in ${TIMEOUT_RERUNS[@]+"${TIMEOUT_RERUNS[@]}"}; do used="${used} ${entry%%=*} "; done
  for script in ${SCRIPTS[@]+"${SCRIPTS[@]}"}; do
    name="${script%/*}"; name="${name##*/}"
    state=pass
    [[ "$used" != *" $name "* ]] || state=pass-used
    if [[ "$red" == *" $name "* ]]; then
      [[ "$state" == "pass" ]] || return 0
      state=red
    elif [[ " ${SKIPPED[*]:-} " == *" $name "* ]]; then
      # skip と書くと、使ったことが次の回へ伝わらない
      [[ "$state" == "pass" ]] || return 0
      state=skip
    fi
    out="${out:+$out }$name:$state"
  done
  printf '%s' "$out"
}

ff_record_gate_head() { # <pass|fail>
  local status="$1" recorder mode suites stale_only="" covers_diff="" suite_results="" run_prefix="" rerun_suites="" entry
  # 所要秒の記録（ff-effort のゲート分）は鮮度記録とは独立 — 鮮度記録の可否
  # （FF_GATE_RECORD=0 / 緑 0 件 / 記録器不在）に左右されないよう、その判定より先に呼ぶ
  ff_record_gate_minutes "$status" "$(ff_gate_mode)"
  if [[ "${FF_GATE_RECORD:-1}" == "0" ]]; then
    echo "○ FF_GATE_RECORD=0 のためゲート実測対象を記録しません（マージ前の鮮度照合は「判定不能」になります）" >&2
    return 0
  fi
  [[ "$status" != "pass" || ${#PASSED[@]} -gt 0 ]] || return 0
  recorder="$SCRIPT_DIR/../scripts/record-gate-head.sh"
  if [[ ! -f "$recorder" ]]; then
    echo "⚠️  記録器が見つかりません: ${recorder}（マージ前の鮮度照合は「判定不能」になります）" >&2
    return 0
  fi
  # 呼び出し側の 2 行（`ff_record_gate_head fail` / `pass`）はバイトのまま固定されて
  # いる（tests/merge-freshness/verify.sh の針）。既定一覧かどうかによる写像はここで行う。
  suites=""
  # 変更ベースの選択（ADR-062）は既定一覧から絞った部分実行なので、明示引数と同じく partial へ
  # 写す（MODE=changed）。`:-0` は記録ブロックを単独で抽出して走らせる検査のため。
  mode="$(ff_gate_mode)"
  # 時間予算の判定を FF_RUN_ALL_TIME_BUDGET=off で外した既定一覧の回（Issue `#3005`）も、検証が
  # 欠けているので partial へ写す。`:-0` は記録ブロックを単独で抽出して走らせる検査のため
  # 赤の回し直しも、この回に回したのは一部だけなので partial にする。全部の合格がそろったことは
  # RERUN_SUITES で伝える（それを知らない旧版の照合器は判定不能にする）
  if [[ "$mode" != "fast" && "$mode" != "full" ]] || [[ "${TIME_BUDGET_OPTED_OUT:-0}" == "1" || "${RERUN_RED:-0}" == "1" ]]; then
    if [[ "$status" == "pass" ]]; then
      status="partial"
      # suite 名は**実際に緑で通ったものだけ**を挙げる。skip した suite を混ぜると
      # 「検証済み」の一覧が検証していないものを含む。bash 3.2 では空配列の
      # `${PASSED[*]}` が set -u で unbound になるので件数で囲む（上の PASSED > 0
      # ガードを通っているが、条件の一方が動いたときに黙って壊れないようにする）。
      [[ ${#PASSED[@]} -eq 0 ]] || suites="${PASSED[*]}"
      if [[ "${RERUN_RED:-0}" == "1" && "${TIME_BUDGET_JUDGED:-0}" == "1" ]]; then
        rerun_suites="${RETRY_USED# }"
        for entry in $RERUN_CARRIED; do suites="${suites} ${entry%%:*}"; done
      fi
      # 変更ベース選択（ADR-094）で選択 suite が skip / 未実行 0 件のまま pass した回だけ、
      # 解決済みの base SHA（40 桁小文字 16 進）を COVERS_DIFF として残す（fail-closed）。
      if [[ "$mode" == "changed" && "${ALLOW_DIRTY:-0}" != "1" && "${#SKIPPED[@]}" -eq 0 && "${#NOT_RUN[@]}" -eq 0 && "${#PASSED[@]}" -gt 0 ]]; then
        case "${CHANGED_BASE_SHA:-}" in
          *[!0-9a-f]*) ;;
          ????????????????????????????????????????) covers_diff="${CHANGED_BASE_SHA}" ;;
        esac
      fi
    fi
  fi
  if [[ "$status" == "fail" ]]; then
    stale_only="$(ff_stale_only_failed)"
    suite_results="$(ff_suite_results)"
    [[ -z "$suite_results" ]] || run_prefix="$(ff_run_mode_prefix)"
  fi
  SENT_SUITE_RESULTS="$suite_results"
  # 記録するのは**このランナーが在るリポジトリ**の HEAD。呼び出し元の cwd を基準に
  # すると、別のリポジトリから起動した回に無関係な HEAD を実測対象として記録する。
  ( cd "$SCRIPT_DIR" && bash "$recorder" \
      --gate "tests/run-all.sh" \
      --status "$status" \
      --mode "$mode" \
      --suites "$suites" \
      ${covers_diff:+--covers-diff "$covers_diff"} \
      ${stale_only:+--stale-only "$stale_only"} \
      ${suite_results:+--suite-results "$suite_results"} \
      ${run_prefix:+--run-prefix "${run_prefix% }"} \
      ${rerun_suites:+--rerun-suites "$rerun_suites"} \
      --expect-head "${FF_GATE_START_HEAD:-}" \
      --result "passed=${#PASSED[@]} failed=${#FAILED[@]} skipped=${#SKIPPED[@]} not-run=${#NOT_RUN[@]} excluded=${#FAST_EXCLUDED[@]}${RERUN_CARRIED:+ carried=$((RERUN_REGISTERED - ${#SCRIPTS[@]}))}" ) \
    || echo "⚠️  ゲート実測対象を記録できませんでした（マージ前の鮮度照合は「判定不能」になります）" >&2
}

# ゲート 1 回の所要秒を Issue 番号キーで記録する（ff-effort の「ゲート分」の供給源。
# 読み手は scripts/effort-report.sh --issue-metrics）。鮮度記録（ff_record_gate_head の
# 本体）とは独立で、鮮度記録が書かれない回（FF_GATE_RECORD=0 等）にも書く。記録できない
# 回は黙って何もしない — 所要時間の記録は検証結果ではなく、欠けた回は読み手が
# (unmeasured) として 0 と区別する。開始時刻・開始ブランチが取れていない回（記録ブロックを
# 単独で抽出して走らせる検査を含む）、記録器が無い回、時計が戻った回はここで抜ける
# （0 秒の偽の実測を書かない）。帰属先は開始時のブランチ（走行中の checkout に引きずられない）。
# 部分実行（changed / explicit / 赤の回し直し）の緑は鮮度記録と同じく partial として書く。
# 入れ子の実行（suite が検証のために本ランナーを明示引数で再起動した回。FF_ENTERED_NESTED=1）は
# 記録しない — 外側の 1 回に含まれる時間で、回数として数えると全件ゲート 1 周が 140 回の
# 「ゲート」に化ける（実測: 1 周で explicit 141 行が積まれた）。env を隔離して再起動された回は
# FF_ENTERED_NESTED が届かないので、祖先の走行中マーカー（ff_gate_marker_set）でも判定する。
ff_record_gate_minutes() { # <pass|fail> <mode>
  local recorder="$SCRIPT_DIR/../scripts/record-gate-minutes.sh" t0 t1 sec status="$1" mode="$2"
  [[ "${FF_ENTERED_NESTED:-0}" == "0" ]] || return 0
  ! ff_gate_marker_nested || return 0
  t0="${FF_GATE_START_EPOCH:-}"
  [[ -n "$t0" && -n "${FF_GATE_START_BRANCH:-}" && -f "$recorder" ]] || return 0
  t1="$(date +%s 2>/dev/null)" || return 0
  case "$t0$t1" in *[!0-9]*) return 0 ;; esac
  [[ "$t1" -ge "$t0" ]] || return 0
  sec=$((t1 - t0))
  if [[ "$status" == "pass" ]] && [[ "$mode" != "fast" && "$mode" != "full" || "${RERUN_RED:-0}" == "1" ]]; then status="partial"; fi
  bash "$recorder" --seconds "$sec" --status "$status" --mode "$mode" \
    --branch "$FF_GATE_START_BRANCH" --repo-dir "$SCRIPT_DIR" >/dev/null 2>&1 || return 0
}

# 祖先プロセスのどれかが、このリポジトリの git dir に走行中マーカーを置いているか（置いたのが
# 外側の run-all.sh = 自分は入れ子）。マーカーの名前は PID、中身はその開始時刻（ps -o lstart=）で、
# PID が一致しても開始時刻が違えば PID の再利用とみなして一致させない。自分自身のマーカーは
# 祖先ではないので数えない（辿り始めは親）。判定できない回（git dir・マーカー置き場・ps が
# 無い）は「入れ子ではない」を返す — 記録を落とすより従来どおり 1 行書く側へ倒す。
ff_gate_marker_nested() {
  local dir pid="$PPID" i=0 want have
  dir="$(git -C "$SCRIPT_DIR" rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  dir="$dir/ff-dev-toolkit/run-all-in-flight"
  [[ -d "$dir" ]] || return 1
  while [[ "$i" -lt 64 ]]; do
    case "$pid" in '' | *[!0-9]*) return 1 ;; esac
    [[ "$pid" -gt 1 ]] || return 1
    if [[ -f "$dir/$pid" ]]; then
      want="$(< "$dir/$pid")" 2>/dev/null || want=""
      # 書く側（ff_gate_marker_set）と同じ LC_ALL=C TZ=UTC0 で取る。空同士は一致とみなさない
      have="$(LC_ALL=C TZ=UTC0 ps -o lstart= -p "$pid" 2>/dev/null)" || have=""
      [[ -z "$want" || "$want" != "$have" ]] || return 0
    fi
    pid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')" || return 1
    i=$((i + 1))
  done
  return 1
}
# <<< ff-gate-record-block

# ── 時間予算（Issue `#3005`。判定の正本は tests/time-budget/budget.sh の先頭コメント）──────
# 既定一覧を利用者が起動した回（入れ子でない）だけを判定する。通過した suite の CPU 時間を
# 較正で正規化し、基線 tests/time-budget/baseline.tsv の上限（基線に無い suite は
# @default-limit）と比べる。超過・判定不能（基線が読めない・計測値が無い suite がある等）は
# ゲートを赤にする。明示引数の実行・入れ子の実行は判定の対象外で、CPU 秒の観測行だけを出す。
# 対象かどうかは判定 CLI tests/time-budget/budget.sh の実在でも決める（runner を写した fixture の木、
# suite の雛形だけを並べた木は対象外）。本物の木で CLI が消えたときは、CLI を使う time-budget suite が
# 赤になるので、ここで緑へ倒れても素通りにはならない。
# 走行中マーカーを外す前に回す（較正は数秒かかる。その間も作業ツリー編集ガードを効かせておく）。
# FF_RUN_ALL_TIME_BUDGET=off は判定を外す明示の宣言（基線を測っていない環境で回す CI 用。値が off の
# ときだけ有効、空と on は無効、それ以外は 1 行警告して判定する）。外した回は警告を出し、鮮度記録を
# partial にする（マージ前の照合の証拠にしない。手元のゲートで予算を素通りさせない）。
TIME_BUDGET_FAILED=0
TIME_BUDGET_OPTED_OUT=0
# 予算を実際に判定した回だけ 1。「失敗していない」だけでは、判定を外した回と入れ子の回を区別できない。
TIME_BUDGET_JUDGED=0
ff_time_budget() {
  local dir="$SCRIPT_DIR/time-budget" cli entry n p found out rc judge=1
  local -a lines=() remeasure=(--tests-dir "$SCRIPT_DIR")
  cli="$dir/budget.sh"
  if [[ "$USING_DEFAULT_SCRIPTS" != "1" || "${FF_ENTERED_NESTED:-0}" != "0" || ! -f "$cli" ]] \
    || ff_gate_marker_nested; then
    judge=0
  fi
  case "${FF_RUN_ALL_TIME_BUDGET:-}" in
    ''|on) ;;
    off)
      if [[ "$judge" == "1" ]]; then
        judge=0
        TIME_BUDGET_OPTED_OUT=1
        echo "⚠️  FF_RUN_ALL_TIME_BUDGET=off — 時間予算の判定を外しています（この回の記録は partial になり、マージ前の照合の証拠になりません）" >&2
      fi
      ;;
    *) echo "⚠️  FF_RUN_ALL_TIME_BUDGET の値を解釈できません（off だけが有効）: ${FF_RUN_ALL_TIME_BUDGET} — 判定は外しません" >&2 ;;
  esac
  if [[ "$judge" == "1" && ${#PASSED[@]} -eq 0 ]]; then
    ff_stdout_write "time-budget: judged=0（通過した suite が無いので判定の対象なし）"
    return 0
  fi
  # 判定するのは通過した suite だけ（3 列目 pass。落ちた suite は途中で止まって安く見えるので判定に
  # 使わない）。それ以外の計測値は 3 列目 other で渡し、観測行 cpu-sec-other にだけ載せる。
  # 計測値の無い通過 suite は計測値を `-` で渡し、budget.sh が判定不能（赤）にする（空欄にしない —
  # 読み手が TAB で列を切るとき、空の列は畳まれて列がずれる）。
  # bash 3.2 の set -u では空配列の "${a[@]}" が unbound になるので `${a[@]+…}` で展開する
  for n in ${PASSED[@]+"${PASSED[@]}"}; do
    found=""
    for entry in ${CPU_TIMES[@]+"${CPU_TIMES[@]}"}; do
      p="${entry%%$'\t'*}"
      if [[ "$p" == "$n" ]]; then
        found="$entry"
        break
      fi
    done
    if [[ -n "$found" ]]; then
      lines+=("${found}"$'\tpass')
    else
      lines+=("${n}"$'\t-\tpass')
    fi
  done
  for entry in ${CPU_TIMES[@]+"${CPU_TIMES[@]}"}; do
    p="${entry%%$'\t'*}"
    found=""
    for n in ${PASSED[@]+"${PASSED[@]}"}; do
      if [[ "$p" == "$n" ]]; then
        found=1
        break
      fi
    done
    [[ -n "$found" ]] || lines+=("${entry}"$'\tother')
  done
  if [[ "$judge" != "1" ]]; then
    [[ ${#lines[@]} -gt 0 && -f "$cli" ]] || return 0
    out="$(bash "$cli" report < <(printf '%s\n' "${lines[@]}"))" || out=""
    [[ -z "$out" ]] || ff_stdout_write "$out"
    return 0
  fi
  # 較正値の差し込み口（fixture 用）は落としてから呼ぶ。export したままのシェルで、ゲートの
  # 判定が測っていない較正値で正規化され、予算を素通りするのを防ぐ。
  # --tests-dir を渡し、超過した suite だけを単独で測り直した最小値で判定する（Issue `#3026`）。
  # 測り直しは赤の 1 回の回し直しに数えるので、赤の回し直しの回では渡さない（ADR-106 規則 A）。
  [[ "$RERUN_RED" != "1" ]] || remeasure=()
  rc=0
  out="$(env -u FF_TIME_BUDGET_CALIBRATION_MS bash "$cli" judge --baseline "$dir/baseline.tsv" ${remeasure[@]+"${remeasure[@]}"} \
    < <(printf '%s\n' "${lines[@]}"))" || rc=$?
  TIME_BUDGET_JUDGED=1
  [[ -z "$out" ]] || ff_stdout_write "$out"
  while IFS= read -r entry; do
    [[ "$entry" == "time-budget-remeasure: "* ]] || continue
    entry="${entry#time-budget-remeasure: }"
    RETRY_USED="$RETRY_USED ${entry%% *}"
  done < <(printf '%s\n' "$out")
  if [[ "$rc" -ne 0 ]]; then
    TIME_BUDGET_FAILED=1
    # CLI が想定外の形（使い方の誤り・awk の異常終了など）で落ちても、`✗ 時間予算:` の行を必ず残す。
    # リリースの鮮度回復（scripts/lib/release-gate-advance-functions.sh）はこの行で予算の赤を見分ける
    echo "✗ 時間予算: 判定が赤でした（tests/time-budget/budget.sh judge rc=${rc}）" >&2
  fi
}
ff_time_budget

# 赤の回の最後に、次に打つコマンドを 1 つ出す。回し直せるのは、いま書いた記録に検査ごとの結果が
# 残っている回だけ（記録器は、作業ツリーに変更が残る回と HEAD が動いた回の結果を空にする）。
ff_emit_rerun_red_guidance() {
  local record=""
  # 鮮度の赤は、同じコミットでは回し直しても赤のまま（案内は上の base の取り込み）。公開の検査の段は、
  # 分けて回した合格をまだ受けない
  [[ "$USING_DEFAULT_SCRIPTS" == "1" && -z "${STALE[*]:-}" && -z "${FF_RELEASE_GATE_HEAD:-}" ]] || return 0
  if [[ -n "$SENT_SUITE_RESULTS" ]]; then
    record="$(cd "$SCRIPT_DIR" && bash "$SCRIPT_DIR/../scripts/record-gate-head.sh" --print-path 2>/dev/null)" || record=""
  fi
  if [[ -z "$record" || "$(sed -n 's/^SUITE_RESULTS=//p' "$record" 2>/dev/null | head -n 1)" != "$SENT_SUITE_RESULTS" ]]; then
    echo "↻ この回の赤は、赤の検査だけの回し直しでは合格にできません。直してコミットするか、通しで最初から回してください${_default_notice_cmd:+。通常 PR のマージ前は ${_default_notice_cmd} でも検査できます}" >&2
    return 0
  fi
  echo "↻ 同じコミットのまま、赤の検査だけを 1 回だけ回し直して合格にできます（先に検査を名指しで回すと使えなくなります）:" >&2
  echo "    $(ff_run_guard_prefix)$(ff_run_mode_prefix)FF_RUN_ALL_RERUN_RED=1 bash $(printf '%q' "$SELF_PATH")" >&2
}

# 走行中マーカーの後片付け（置いた回だけ）。祖先判定は自分のマーカーを見ないので、
# 自分の記録より先に消してよい — 下の 2 つの exit 経路の両方を 1 箇所で覆える
if [[ -n "$GATE_MARKER_FILE" ]]; then
  if declare -F ff_gate_marker_remove >/dev/null 2>&1; then
    ff_gate_marker_remove "$GATE_MARKER_FILE"
  else
    rm -f "$GATE_MARKER_FILE" "${GATE_MARKER_FILE}.meta" 2>/dev/null || true
  fi
  GATE_MARKER_FILE=""
  if [[ -z "${GATE_ACTIVE_MARKER_FILE:-}" && -z "${GATE_WAIT_MARKER_FILE:-}" ]]; then
    trap - INT TERM
  fi
fi

if [[ ${#FAILED[@]} -gt 0 || ${#NOT_RUN[@]} -gt 0 || ${#REQUIRED_SKIPPED[@]} -gt 0 || "$TIME_BUDGET_FAILED" == "1" ]]; then
  ff_record_gate_head fail
  ff_emit_rerun_red_guidance
  ff_wait_cleanup_state
  # 必須 suite の skip で止まる回は、出力の最後を停止文の共通形の 3 行で終える（方針 / required-suite-skipped。
  # scripts/lib/stop-block.sh / Issue `#2712`）。上の「✗ 環境都合で…」と再現コマンドの行は残したまま、
  # 次の一手に同じ再現コマンドを載せる。読めないときは stop-block-unavailable の 3 行で止める（rc は 1 のまま）。
  if [[ ${#REQUIRED_SKIPPED[@]} -gt 0 ]]; then
    _sb_lib="$SCRIPT_DIR/../scripts/lib/stop-block.sh"
    _sb_reason="必須名簿の suite が環境都合で skip した: ${REQUIRED_SKIPPED[*]}"
    _sb_next="回せる環境で再実行する。回せない環境なら理由を承知のうえで ${REQUIRED_SKIP_RERUN:-FF_RUN_ALL_ALLOW_SKIP=<suite> bash tests/run-all.sh}"
    # lib はサブシェルの中でだけ読む（hook と同じ形）。本体で読むと、lib の先頭の exit が rc 0 で run-all を
    # 終わらせ、summary の failed=0 だけが残る。何も出さずに終わった回は下の stop-block-unavailable へ落ちる。
    # shellcheck source=../scripts/lib/stop-block.sh
    _sb_text="$([[ -f "$_sb_lib" && -r "$_sb_lib" ]] && . "$_sb_lib" 2>/dev/null \
      && declare -F ff_stop_block >/dev/null 2>&1 \
      && ff_stop_block 方針 required-suite-skipped tests/run-all.sh "$_sb_reason" "$_sb_next")" || :
    if [[ -n "$_sb_text" ]]; then
      printf '%s\n' "$_sb_text" >&2
    else
      printf '%s\n' '止めた層: 方針' \
        '止めた規則: stop-block-unavailable（scripts/lib/stop-block.sh）— 停止文の共通形を読み込めません（元の規則: required-suite-skipped）' \
        "次の一手: ${_sb_next}" >&2
    fi
  fi
  exit 1
fi

# ここから下は全て exit 0（唯一の例外は「pass 0 件で skip だけ」= 検証が成立して
# いない場合で、下の PASSED 件数ガードがそれを弾く）。通過した実行が**どのコミットを
# 測ったのか**を記録し、マージ直前の鮮度照合（scripts/check-merge-freshness.sh）が
# 「リモート先端 == 実測対象」を機械で言えるようにする（Issue #880）。
#
# 明示引数の実行も記録するが、`--status partial` として書く（照合側は一致していても
# 判定不能として報告し、全件緑へ昇格しない）。写像は ff_record_gate_head の中。
#
# 記録の失敗は**検証結果の失敗ではない**。1 行警告して終了コードは変えない
# （記録が無ければ照合側が「判定不能」として報告する。黙って緑にはならない）。
ff_record_gate_head pass
ff_wait_cleanup_state

# 赤の回し直しは部分実行なので、全体 pass を名乗らない。回し直した検査の名前を必ず残す（ADR-106 規則 A）。
if [[ "$RERUN_RED" == "1" ]]; then
  ff_stdout_write "1 回だけ回し直して合格: ${RETRY_USED# }（回した ${#PASSED[@]} suite は全て通過、${#SKIPPED[@]} suite は環境都合でスキップ。残り $((RERUN_REGISTERED - ${#SCRIPTS[@]})) 件は前の回の合格を使用）"
  exit 0
fi

if [[ ${#SKIPPED[@]} -gt 0 ]]; then
  # skip だけで pass が 0 = 検証が 1 件も成立していない。文言だけ出して 0 で終わると、
  # 終了コードしか見ない CI では「全部通った」と区別が付かないので非 0 で落とす。
  if [[ ${#PASSED[@]} -eq 0 ]]; then
    echo "✗ 検証できた suite がありません（全 ${#SKIPPED[@]} suite が環境都合でスキップ）。書き込み可能な環境で再実行してください" >&2
    exit 1
  fi
  # 高速モードでは「書き込み可能な環境で回す」だけでは全件検証にならない
  # （FF_RUN_ALL_FULL=1 も要る）ので、最終行の案内を分ける。
  if [[ "$FAST_MODE" == "1" ]]; then
    ff_stdout_write "実行した ${#PASSED[@]} suite は全て通過（${#SKIPPED[@]} suite は環境都合でスキップ、selftest ${#FAST_EXCLUDED[@]} 件は高速モードで未実行。全件検証は FF_RUN_ALL_FULL=1 を書き込み可能な環境で行うこと）"
  else
    ff_stdout_write "実行した ${#PASSED[@]} suite は全て通過（${#SKIPPED[@]} suite は環境都合でスキップ。全 suite の検証は書き込み可能な環境で行うこと）"
  fi
  exit 0
fi

# 変更ベースの選択（ADR-062）は部分実行なので、全体 pass を名乗らない。交差 0 件の回は
# 登録照合（メタ検査）だけが通ったことをそのまま言う。
if [[ "$CHANGED_MODE" == "1" ]]; then
  if [[ ${#SCRIPTS[@]} -eq 0 ]]; then
    ff_stdout_write "変更ベースの選択: 交差する suite は 0 件（suites: selected=0）。登録照合（メタ検査）だけを実行して通過。suite の検証は行っていない（全件検証は FF_RUN_ALL_FULL=1）"
  else
    ff_stdout_write "実行した ${#PASSED[@]} suite は全て通過（変更ベースの選択: 登録 ${CHANGED_REGISTERED} 件中 ${#SCRIPTS[@]} 件。全件検証は FF_RUN_ALL_FULL=1 で行うこと）"
  fi
  exit 0
fi

# 高速モード（既定）では selftest が未実行なので、全体 pass（All ... passed）を名乗らない。
if [[ "$FAST_MODE" == "1" ]]; then
  ff_stdout_write "実行した ${#PASSED[@]} suite は全て通過（高速モード: selftest ${#FAST_EXCLUDED[@]} 件は未実行。全件検証は FF_RUN_ALL_FULL=1 で行うこと）"
  exit 0
fi

ff_stdout_write "All ff-dev-toolkit fixture checks passed."
exit 0
