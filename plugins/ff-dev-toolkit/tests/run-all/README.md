# run-all ランナー回帰テスト

テストランナー `plugins/ff-dev-toolkit/tests/run-all.sh` 自身の挙動を検証する suite です（Issue #146）。

## なぜランナー自体をテストするか

#146 以前の `run-all.sh` は `set -euo pipefail` のもとで各 suite を `bash "$script"` と素に呼ぶだけで、
**最初に失敗した suite でランナー全体が停止**していました。その結果、PR #144 が入れた
`changelog-version` の red が 2 日間、後続 4 suite（破壊的操作を扱う `merge-cleanup` を含む）の実行を
止めており、その隙間で別の回帰（docs-template の `changeImpact` 大文字化）が誰にも検出されずに残りました。

「テストが落ちている」という表示自体は出ていたため、red の原因が 1 件だけだと読めてしまい、
**後続が未実行であること自体は出力から分からなかった**のが本質的な問題です。

fail-fast は「red は即座に直される」前提でのみ成立します。放置され得る現実では fail-closed ではなく
fail-silent に反転するため、ランナーを集約実行へ変えました。この修正は
`bash "$script"` の素直なループへ戻すだけで巻き戻るので、挙動を実測で縛っておきます。

## run-all.sh と suite の契約

契約の正本は `run-all.sh` 冒頭のヘッダーコメントです（実装と一体でリバートされるため）。
ここでは要点だけを示します。詳細な理由付けはヘッダーを参照してください。

| 事象 | suite 側 | ランナー側の扱い |
|---|---|---|
| 成功 | exit 0（`○ skip` 行なし） | passed |
| 経過時間の上限超過 | 検査用のプロセスグループを停止 | `suite timeout` と検査名・上限秒を出して続行し、ほかの suite の後に 1 本ずつ 1 回だけ回し直した結果で数える。2 回目も超過なら failed（case 61） |
| 失敗 | 非 0 | failed（全体は非 0 終了）。**マーカーの有無に関わらず failed** |
| 環境都合で検証本体をまるごと実行できない | exit 0 + 行頭 `○ skip` の行 | skipped（失敗として数えないが、サマリーで名指しする） |
| ファイルが無い / 実行ビットが無い | — | not-run（ループは継続し、全体は非 0 終了） |

終了コードは「failed か not-run が 1 件でもあれば 1、それ以外は 0」です。
ただし **passed が 0 で skipped だけの場合も 1** にします（検証が 1 件も成立していない状態を、
終了コードしか見ない CI で「全部通った」と区別できなくなるため）。
高速モード（`-selftest` 終端 **かつ**対になる本体 suite が実在する suite を実行対象から除外する。
ADR-031）で **除外により実行対象が 0 件になった場合も 1** です（検査 0 件を成功として記録しない）。
対になる本体 suite を持たない `-selftest` は、その検査対象を見る suite が他に無いため除外されず、
除外しなかった件数と suite 名はサマリーに出ます。

**引数なしの既定一覧は高速モードで走ります（ADR-034）。** 全件実行は `FF_RUN_ALL_FULL=1` で明示
指定します（公開同期の定期実行点〈`scripts/release-dev-toolkit.sh` の gate 段〉は毎回全件で回し、
週次 CI の健全性判定で高速モードへ切り替えない — ADR-086）。`FF_RUN_ALL_FAST` は後方互換の入口として
残り、`1` は高速モード（既定と同じ）、`0` は「明示的に高速モードでない」= 全件実行として扱います。
どちらの変数も `1` / `0` / 空値以外の値のときは 1 行警告のうえ全件実行（fail-safe 側）で続行し、
`FF_RUN_ALL_FULL=1` と `FF_RUN_ALL_FAST=1` の同時指定も 1 行警告して全件実行を採ります。

**明示引数の実行は名指ししたものを走らせます**（ADR-034 で ADR-031 決定 4 を変更）。例外は
`FF_RUN_ALL_FAST=1` を明示したときだけで、そのときは従来どおり除外が掛かり、名指しした suite が
除外されたら 1 行警告します（終了コードは変えません）。この口を残しているのは、「除外で実行対象が
0 件 → exit 1」の fail-closed 経路を実測できる唯一の手段だからです（case 19）。

`All ff-dev-toolkit fixture checks passed.` は **除外が掛かっていない実行**（全件実行、および明示引数の実行）で対象がすべて passed のときだけ出力されます
（skip が 1 件でもあれば「実行した N suite は全て通過」に切り替わり、本体が走っていない suite の存在を
隠しません。高速モードでは除外分が未実行のため、全 pass でもこの行を名乗らず専用の完了文言になります。
変更ベースの選択 `FF_RUN_ALL_CHANGED`〔ADR-062〕も部分実行なので同じく名乗りません）。

赤の回の後に、赤の検査だけを 1 回回し直して合格にする `FF_RUN_ALL_RERUN_RED=1`（ADR-106）は、
所要を分けるため別の suite `tests/run-all-rerun-red` で検証します。

## 検証ケース（verify.sh）

| ケース | 渡す疑似 suite | 主な期待 |
|---|---|---|
| case 1 | fail, pass, skip, not-executable, missing | 落ちた suite の**後続が実行される**（fail-fast 回帰の本体）／終了コード非 0／サマリーの内訳が完全一致／未実行の理由が出る／全体 pass を名乗らない |
| case 2b | partial-skip | suite 内の一部検査だけを skip した場合、rc=0・suite は passed のまま `checks-skipped` へ別集計され（suite-level skipped へ混ぜない）、`All ff-dev-toolkit fixture checks passed.` も従来どおり出す |
| case 4 | pass, skip-large | skip は失敗として数えない（rc=0）が無条件の全体 pass も名乗らない。出力がパイプ容量を超えても skip 判定が反転しない（下記 SIGPIPE 反転） |
| case 5 | pass, missing | **not-run 単独**でも非 0 で終わる（failed=0 でもゲートが効く） |
| case 6 | skip | **skip だけで pass が 0** なら非 0 で終わる |
| case 7 | pass, fail-skip-marker | 非 0 終了の suite は、`○ skip` を出していても failed に計上される |
| case 8 | （引数なし・入れ子） | 入れ子での引数なし実行を非 0 で拒否し、suite を 1 つも実行しない |
| case 9 | （疑似 suite なし） | `merge-cleanup/verify.sh` が行頭 `○ skip` マーカーを今も出力する（契約の両端の drift 検出） |
| case 10 | （全 `tests/**/*.sh` の静的監査） | 非コメント行のパイプ入力に `grep -q*` が再混入していないこと |
| case 11 | （tracked shell の静的監査 + `tests/lib/mbcs-guard.sh`） | `$VAR` 直後マルチバイト展開の再混入が無いこと。検出器 self-test 付き。fail-closed 経路の自動回帰は別 suite `mbcs-guard-failclosed`（Issue #312）。SKILL.md bash ブロック側の MBCS は `skill-bash-blocks`（Issue #311） |
| case 12 | （`tests/*/verify.sh` の `trap ... EXIT` 静的監査 + `tests/repository-test-contracts/fixtures/exit-guard/bare-trap.sh`） | 途中死した suite を素の `trap 'rm -rf ...' EXIT` で握り潰す形が無いこと。検出器自体が fixture へ効くことも確認する |
| case 13 | （run-all.sh の登録照合。一時複製 tree で実測） | 既定 suite 一覧に登録漏れが無いこと。登録照合が必須名簿の件数も報告すること。高速モード指定下でも照合は除外前の全一覧へ掛かること。未登録 suite を 1 本足すと非 0 で名指しされ（AC3）、随伴先文書 `docs/04-quality/TESTING.md` のパス・節名「新規 suite 追加の随伴先」も案内に含む |
| case 14 | （run-all.sh の登録照合を `FF_RUN_ALL_CHECK_REGISTRATION=1` で実行 + `REQUIRED_SUITES` 配線の静的監査） | 必須名簿が定義され、**実体（各 verify.sh の suite 全体 skip 経路と `run-all-required:` 宣言）から導出した必須集合と双方向で一致**すること。両方向の失敗経路が実装に在ること。skip が終了コード判定（`REQUIRED_SKIPPED`）へ配線されていること。走査の失敗と理由を欠く宣言が fail-closed であること。導出述語の正負の対照（単一引用符・`printf` の行頭 skip は拾い、アサート行の期待値文字列とインデント付き部分 skip は拾わない。理由なしの宣言は `bad` として印が付く。本文付きの `# 空振り検出:` は `probe`、本文なしは `bad`）を `FF_RUN_ALL_DUMP_DECLARATIONS=1` の probe tree で実測する。名簿の 17 名ハードコード・ミラーは逆向き導出の導入で削除した |
| case 14b | （宣言ダンプから起こした複製木 + 合成した犠牲 suite `miss-probe-victim` の名簿・stub を崩して登録照合） | 空振り検出の宣言（`MISS_PROBE_BASELINE` に無い suite は本文付きの `# 空振り検出:` がヘッダに必須）: 名簿外で宣言なしは赤で名指し + 正本（`docs/04-quality/TESTING.md`「針が当たらない入力の既定」）の案内、ヘッダに宣言を足せば通り免除名簿の件数が 1 減る、ヘッダの外の宣言は数えず置き場所を案内、宣言済み suite の名簿残留は赤、名簿の実在しない名前は赤、本文なしの宣言は赤、名簿を空にしても宣言の無い suite は**全件**名指しされる（集合が空で緑へ倒れない。先頭 1 件で打ち切る退行も赤）、名簿が空で全 suite 宣言済みの終端状態は通り 1 本落とすとその suite だけ名指し。犠牲 suite は複製木内で合成するので実体の名簿が空でも成立する |
| case 15 | （`tests/*/verify.sh` の `mktemp` 呼び出し静的監査） | `mktemp -d ... 2>/dev/null` で失敗理由を握り潰す形が無いこと。主要 suite の一時領域 probe が `TMPDIR` を明示していること |
| case 16 | pass, pass-selftest ／ pass, skip, pass-selftest（`FF_RUN_ALL_FAST=1`） | 対を持つ `-selftest` は高速モードで除外される。除外件数・除外 suite 名・高速モード専用の完了文言がサマリーに出る。全体 pass は名乗らない。明示引数で名指しした suite が除外されたら警告する。除外と環境都合の skip は別勘定で報告され、必須 skip 判定（`REQUIRED_SKIPPED`）は `SKIPPED` だけを走査して除外（`FAST_EXCLUDED`）と合流しない |
| case 18 | pass, pass-selftest（明示引数・環境変数なし／`FF_RUN_ALL_FULL=1`） | 明示引数は名指しした `-selftest` も実行する（ADR-034）。除外が掛かっていない全 pass 実行は全体 pass を名乗り、部分 skip が無い実行は `checks-skipped: total=0 suites=0` を明示する。明示引数の `FF_RUN_ALL_FULL=1` では全件モードの用途の注意を出さない（Issue `#3004`） |
| case 19 | pass-selftest 単独（`FF_RUN_ALL_FAST=1`） | 高速モードの除外で実行対象が 0 件になったら非 0。名指しが全件除外された旨の警告も出る |
| case 22 | pass-selftest-extra, pass-selftest（`FF_RUN_ALL_FAST=1`） | 除外は `-selftest` の**終端一致のみ**。名前の途中に含むだけの suite は除外されない |
| case 26 | （run-all.sh を一時複製 tree へコピーし引数なしで実行。stub の導出材料は `FF_RUN_ALL_DUMP_DECLARATIONS=1` から受け取る。26-A〜26-H） | 既定一覧の統合動作とモード行列（既定＝高速モード除外／`FF_RUN_ALL_FULL=1`／`FF_RUN_ALL_FAST=0`／矛盾する同時指定／不正値／必須 suite の skip が fail-closed のまま）を実測する。`FF_RUN_ALL_FULL=1` の明示だけが全件モードの用途の注意を 1 行出し（26-B）、公開同期の gate 段（`FF_RELEASE_GATE_HEAD` あり）では出さない（26-B2。Issue `#3004`） |
| case 27 | pass, pass-selftest, orphan-selftest（`FF_RUN_ALL_FAST=1`） | 対になる本体 suite を持たない `-selftest` は高速モードでも実行される。単独実行でも「0 件実行」の経路には落ちず、除外 0 件のサマリー文言が出て、名指しが 1 件も除外されなければ警告しない |
| case 29 | （run-all.sh を一時複製し、走行中に末尾を書き換える疑似 suite） | 走行中にランナー自身が書き換えられた実行はサマリー行を出さず非 0 で終わる（証拠に使えない旨も報告）。指紋照合とサマリー出力が同一関数に同居することも静的に固定する |
| case 30 | fail, pass, skip, not-executable, missing（`FF_RUN_ALL_JOBS=1` と `4` を比較）／slow-a〜d（`FF_RUN_ALL_JOBS=2`、同時実行数より多い 4 本） | 並列実行でも終了コードと出力（並列告知・赤を知らせる行（`early-fail:`）・計測・既知の負荷診断3形・空行を除く全文）が逐次実行と一致する。合成対照で他の警告・suite出力・集計の保持も確認する。出力は suite 単位でまとまり、見出しは完了順ではなく登録順に並び、最大同時実行数が上限の 2 に届き、3 以上にならない（fixture の probe ログから数える。保証するのは「2 本が実際に重なる」と「上限を超えない」までで、後半の組が重なることや、空いたスロットへすぐ投入する速さは測らない。所要時間の比較は負荷と壁時計の巻き戻しで揺れるので使わない。Issue `#2062`）。スロット再充填の経路も通す |
| case 32 | pass, skip（`FF_RUN_ALL_JOBS=` 1 / zero / 未指定 / 上限超過値） | `FF_RUN_ALL_JOBS` の解決を実測する。`1` は逐次へ復帰、解釈できない値は 1 行警告して継続。未指定時は CPU 由来の値へ解決される（上限 8）。入れ子実行は明示指定が無ければ逐次。上限を超える値は警告のうえ既定へ倒す |
| case 34 | pass, kill-wrapper, skip（`FF_RUN_ALL_JOBS=2`） | rc を残さず子プロセスが消えた suite は passed でも failed でもなく **not-run** に数えられる。後続 suite の実行も止まらない |
| case 36 | （tests 直下の verify.sh とリポジトリ直下の scripts/*.sh の静的監査 + 変異 fixture） | テンプレート付き `mktemp -d ... 2>&1` が成功経路で実体（`-d`）を検査しない形の再混入ガード。同一行・代入直後 8 行以内の多行形も検査済みに含める。走査 30 件未満はこの検査自体が不成立。成功経路の `-d` 検査を落とした複製を未検査として検出することも実測する |
| case 37 | pass, skip, fail（`FF_RUN_ALL_MCP_NODE_MODULES` でテスト専用に差し替え） | `mcp/node_modules` 不在の案内は実在有無だけの単純な述語（AC2）で出し分ける。skip 混在・fail 単独どちらも案内条件（`SKIPPED` または `FAILED` が 1 件以上）を満たす。実在する回・pass のみの回は案内を出さない |
| case 38 | normal-probe, unlisted-required-probe（`SCRIPTS` へ登録済み・`REQUIRED_SUITES` は normal-probe のみ掲載の一時複製 run-all.sh） | SCRIPTS へ登録済みだが他の随伴先（`REQUIRED_SUITES`）に触れていない suite を逆向き導出で名指しし、随伴先文書 `docs/04-quality/TESTING.md` のパス・節名も案内する（AC2）。名指しと案内文言の3点だけでは登録漏れ分岐（case 13）と見分けが付かないため、未掲載分岐固有の文言 `REQUIRED_SUITES に載っていない必須 suite` を含み、登録漏れ分岐固有の文言 `未登録の suite があります` を含まないことまで縛る |
| case 41 | mcp-guard-probe, mcp-guard-required-probe（隔離した一時 git リポジトリ内の複製ランナー + `FF_RUN_ALL_MCP_DIR` で差し替えた判定対象） | 同梱 MCP の依存が揃っていない既定一覧を「環境の未整備」として起動前に止める。停止は終了コード **3**（suite 失敗の 1 と区別できる）で、suite を 1 つも実行せず鮮度記録も書かない。述語は `mcp/package.json` が在るのに `node_modules/.bin/esbuild` が実行可能でないこと — 入れる先が無い checkout では止めず、`node_modules` が在るだけの不完全な install では止める。オプトアウト `FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=1` は従来どおり走らせ、末尾の案内行と必須 skip の再現コマンド前置を残す。解釈できない値は 1 行警告のうえガード有効。判定対象を上書きした回は 1 行名乗る |
| case 42 | stale, stale-indented, stale-green, fail, pass, partial-skip | base の鮮度が原因の赤を `✗ failed:` とは別行（`✗ stale`）で名指しし、復旧手段（merge / rebase）と「取り込んでも赤なら変更起因」を出す。**赤であることと終了コードは変えない**（skip へ倒すのは fail-open）。行頭マーカーだけを拾い、インデント付き引用・鮮度と無関係な赤・緑では出さない。緑 + マーカー（判定を諦めた形）は passed に数えつつ fail-loud する。並列経路（`RUN_JOBS=2`）でも同じ分類が効く |
| case 35 | （tracked shell・SKILL.md・docs-template の静的監査 + `tests/lib/exit-code-guard.sh`。`../repository-test-contracts/cases/exit-code-guard.sh`） | 出力整形フィルタ（head / tail / less / more / cat / tee / wc、`sudo` / `command` / `env` / `VAR=` の前置き 1 段を含む）で終わるパイプラインの直後で `$?` を読む形（代入・`echo` のほか `if [ $? -ne 0 ]` などの制御構文、コメント行を跨いだ次の行も）と、zsh では機能しない `PIPESTATUS` 参照が無いこと、ゲート起動（`run-all.sh`）の終了コードを運ばない終端（セミコロン・`\|\|`・単独 `&`・パイプ。`{ }` / `( )` のグループ実行と環境代入・ラッパ前置きの終端も含む）が無いこと。論理行をまたぐ持ち越し（`gate-exit-dropped`）は同じ行の「上書き → 参照」を区間の実行順に判定し、閉じない引用符が単位の終端まで続いても末尾の行を個別に解析する。検出器 self-test 付き（誤検出しない形・Markdown フェンスの走査境界も含む） |
| case 47 | chg-docs-probe, chg-script-probe, chg-required-probe, chg-tree-probe（隔離した一時リポジトリの `plugins/ff` に置いた複製ランナー。`cases/changed-selection.sh`） | 変更ベースの選択（`FF_RUN_ALL_CHANGED`。ADR-062 / ADR-094）: 参照されたファイルの変更でそれを参照する suite だけを選んで根拠を出す／交差 0 件は登録照合だけで `suites: selected=0`／suite 自身のディレクトリ・改名元でも選ぶ／プラグインルートを参照する suite は配下のすべての変更で選ぶ／契約面の名簿（run-all.sh の 2 配列）の全要素と解決できない base は全件へ倒して理由を出す／FULL・FAST・明示引数との同時指定は矛盾警告、`0` と空値は未設定と同じ／参照を削った suite は選ばれず、参照 0 本の suite は常に選ぶ／選択の指定を suite へ継承しない／記録は `STATUS=partial` / `MODE=changed` で、実行基盤の契約面に非該当かつ skip 0 件の pass 時のみ解決済み base SHA を `COVERS_DIFF` に残し（skip 混入・全件フォールバック時は空）、`check-merge-freshness.sh --base` 一致時のみ `DIFF_COVERED=yes` となる。文書契約面（配布テンプレート配下の文書・root の 2 入口）だけの変更は全件へ倒さず、字面の交差に文書横断 suite の束を足して `COVERS_DIFF` を残す（47-M。束の suite が交差でも選ばれる回と束が 2 要素以上の回は 47-Q）。実行基盤の契約面との同時変更（47-N）、配布テンプレート配下の文書でないファイル（47-R）、束が登録一覧と 1 対 1 に対応しない回（47-O）は全件へ倒す。実物の束の登録と 2 種類の名簿の所属は 47-P が固定する。このランナーからは常に suite ごと skip する suite（公開検査）は、選択の条件に当たっても選択に入れず、外したことを名乗る（47-S。fixture は実行ビットを付けない `public-layout` で、明示起動の指定がある回は選択に残る。名簿と suite 側の分岐の対応は 47-P）（ADR-095）／契約面に触れて自動で全件へ倒れた回は全件モードの用途の注意を出さない（47-N）／鮮度だけの赤・必須 suite の skip で終わった回の回し直しの案内は、全件の前置ではなく同じ `FF_RUN_ALL_CHANGED` の指定を写す（47-T / 47-U。Issue `#3004`）／依存を宣言した suite は宣言のパターンに一致する変更でだけ選ばれ、字面の照合をやめる（47-V）／ランナー自身の変更は全件へ倒さず、自己検証 suite（fixture の `run-all`）を必ず選ぶ（47-W）／共有 lib の変更は、その名前に推移的に触れる suite を選び、根拠に `を名指す` を出す（47-X。推移の 2 段目は利用側の suite 自身の変更として出る）／`tests/lib/` のシェル以外のファイルの変更は全件へ倒し、`CHANGED_FULL_PLUGIN_NONSHELL_DIRS` を名指す（47-Z）／試算モード（`FF_RUN_ALL_SELECT_ONLY=1` と `FF_RUN_ALL_CHANGED_FILES_FROM`）は選択だけを `select-only:` 行で出して suite を回さず記録もしない。変更一覧の注入だけの回は全件へ倒す（47-Y）。導出は `tests/changed-select/select.sh` へ委譲し、実行基盤の契約面からランナー自身と `tests/lib/` を外して `tests/changed-select/` を足した（47-P。ADR-096 / Issue `#3006`） |
| case 49 | （複製ランナーと起動 sentinel、実体の検査専用モード・resource） | 非空の `FF_DEV_TOOLKIT_ROOT` を継承した既定・明示実行は rc 3 で suite 未起動。値を表示せず変数名と解除方法を案内し、未設定・空値・検査専用モード・resource 単体は維持する。診断を除去した変異で停止検査が赤になる |
| case 50 | slow-a〜d（`FF_RUN_ALL_JOBS=2` と probe の rendezvous、`FF_RUN_ALL_ELAPSED_RECORD` で記録を与える）／slow-a + fail（50-K）／複製ランナーの一時リポジトリとその worktree（50-J）／鮮度検査と同名の疑似 suite 2 本 + 4 本（50-L） | 並列実行は前回の経過秒の長い順（数値で比べ、同順位は登録順）に起動し、記録に無い suite を先に起動する。見出し・elapsed-sec は登録順のまま。実行後は今回 pass した suite の経過秒で記録を書き直し、前回の記録が読めた回は走らなかった suite の行を残す（赤の suite の秒数は載せない）。記録が無い・空・1 行でも崩れている・ディレクトリの回は登録順と理由を出す（崩れた記録は捨てて今回の分だけで書き直し、ディレクトリの中へは書かない）。記録を与えない明示引数・逐次・入れ子の実行は並べ替えず、記録も書き換えない。記録を書けない回（塞がれた置き場・書けない既存ディレクトリ）も rc=0 で、シェルのエラー文を出さない。既定一覧は `<git common dir>/ff-dev-toolkit/run-all-elapsed.tsv` を絶対パスで名指しし、別 worktree からも同じ記録で並べ替える。起動順は probe ログの最初の 2 本の集合で読む（同時に起動した 2 本の前後は比べない）。鮮度検査（`FRESHNESS_SUITES`）は、記録の有無・形式に関係なく最初に起動し、残りの並びは変えない。逐次・入れ子・記録を渡さない明示引数では鮮度検査も登録順のまま（50-L。1 本が 1 スロットを塞ぎ、残りの開始を 1 本ずつにして並びを丸ごと比べる。Issue `#3342`） |
| case 51 | pass, fail, stale, not-executable（明示引数。fail は相対パスでも渡す。51-E は `FF_RUN_ALL_JOBS=2`、51-F は全件モード、51-G〜51-K は `stale` 単独 / `stale` + `fail` / `stale` + `not-executable` / 隔離複製ランナーでの `stale` + 必須 skip） | 赤の回は `✗ failed:` の後に、赤の suite だけを絶対パスで並べた再実行コマンドを出す（緑の suite は混ぜない）。赤が複数なら `✗ failed:` と同じ集合・同じ並び。全件モードの回は `FF_RUN_ALL_FULL=1` を前置する。出したコマンドは形を確かめてから入れ子の印付きで別の cwd から実行し、赤の 1 本だけが走る（not-run 0）。相対パスで渡した suite も絶対パスで出す。緑の回は案内を出さない。失敗した suite がすべて `stale` に含まれ、かつ `NOT_RUN`・必須 skip が 0 件である単独の回は、通しの再実行コマンドを先・確認用（根拠外）の部分再実行を後に出し、`✗ stale (` を重複出力せず、全件モードでは通し側にも `FF_RUN_ALL_FULL=1` を保つ（非鮮度の赤・`NOT_RUN`・必須 skip が 1 件でも混ざる回は従来順を維持する） |
| case 53 | 一時 git リポジトリの fixture と疑似 suite 2 本（`cases/gate-record-scope.sh`。明示引数で `FF_RUN_ALL_JOBS=1` と `=2`） | 親へ渡した `FF_GATE_RECORD_FILE` / `FF_GATE_RECORD` は suite の環境に届かない（未設定と空文字を区別する）。suite が `--record` なしで呼んだ記録器は fixture の git dir の既定の記録先へ書き、suite が内部で明示した `FF_GATE_RECORD_FILE` はそのまま効く。fixture が記録した直後に親の指定先はまだ無く、走行後は親の最終記録がある。逐次・並列の両経路で測る |
| case 56 | 一時 git 設定（`user.*` + `*~` を含む `core.excludesfile`）と疑似 suite 3 本（`cases/git-env-isolation.sh`。明示引数で `FF_RUN_ALL_JOBS=1` と `=2`） | `tests/lib/git-isolated.gitconfig`（`user.useConfigOnly=true`）による suite 環境隔離: グローバル作者情報と `GIT_AUTHOR_*` がある環境でも無い環境でも、作者無し fixture の `git commit` が同じ赤になり、作者あり fixture は緑、`core.excludesfile`（`*~`）が `git check-ignore "~/app.txt"` へ漏れないことを逐次・並列で実測する。隔離を外す変異で作者無し commit の緑化と excludesfile 漏れが観測されることも実測する |
| case 57 | （run-all.sh から取り出した並走検出の関数 + 合成したプロセス一覧を返す ps の stub、実プロセスの孤児と子。`cases/unit-isolation.sh`） | 自己検証とゲート間の排他の境界（ADR-095）: 自己検証（`tests/run-all/verify.sh`）が fixture へ起動した run-all.sh は並走に数えず、自己検証を suite として抱えるゲート自身は数える。作業ディレクトリからの起動や `-c` の文字列など、自己検証として読めない形の子は従来どおり数える。この suite が使う ps は、系譜の外のプロセス（孤児）を全列挙へ出さず、子は出す。ランナーと待機 lib が全プロセスを列挙する起動形が、その ps の絞る形から外れていないことも実装から拾って突き合わせる（57-F） |
| case 58 | tg-probe, tg-required-probe（一時領域内・`/tmp`・一時領域外の隔離リポジトリと symlink。`cases/tmpdir-root-guard.sh`） | リポジトリルートが一時領域（`$TMPDIR`・`/tmp`・`/private/tmp`・`/var/tmp`・`/private/var/tmp`、symlink 経由の物理パス・末尾 `/`・APFS 大文字小文字非区別 `-ef` 同一性を含む）の配下にある既定一覧・`FF_RUN_ALL_CHANGED`・`FF_RUN_ALL_FULL=1` 起動を起動直後に **rc=3** で停止し、suite 未実行・`gate-record` 非生成・理由と配置/モード/変更ベースを反映した一時領域外 worktree 作成手順（`finish.sh clean-gate`・手動例・`precheck --gate-record` 保持注意）を案内する（Issue `#3070`）。一時領域外の通常リポジトリ・兄弟接頭辞ディレクトリ・明示引数・検査専用モード（試算モード `FF_RUN_ALL_SELECT_ONLY=1` 含む）・オプトアウト `FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1` は正常通過し、不正値は警告のうえ fail-closed、dirty ガードより先に停止し、子 suite へ `FF_RUN_ALL_ALLOW_TMPDIR_ROOT` を継承しない。判定無効化・物理パス/同一性外し・unset 外しの 3 変異対照を常時実測 |
| case 59 | ok-probe, req-probe, changelog-fragments, shared-version-convergence（隔離 bare origin + work/writer クローン + 待機ログ同期待機。`cases/wait-base-freshness.sh`） | `FF_RUN_ALL_WAIT=1` で先行処理を待機して明けた（`GATE_DID_WAIT=1`）時点で、`FF_RUN_ALL_CHANGED` 指定時または鮮度検査 suite（`FRESHNESS_SUITES`）を含む場合に比較対象 base を `remote.<remote>.fetch` 逆引き refspec で非対話 fetch（`--no-tags --no-write-fetch-head`）して `git merge-base --is-ancestor` を照合し、base が `HEAD` より先行していれば suite を 1 つも実行せず・既存 `gate-record` と `FETCH_HEAD` を汚さず・待機マーカーを掃除して **rc=1** で鮮度停止し、クォート済み `git merge` / `git rebase` と元モード維持の再実行コマンドを案内する（Issue `#3041`）。非先行通過（59-C / C2）、`GATE_DID_WAIT=0` の無通信・既存経路維持（59-D1 / D2）、CI（`GITHUB_ACTIONS=true`）の非 fetch 照合（59-E1 / E2）、オフライン fetch 失敗の userinfo 秘匿警告と既存ローカル参照フォールバック（59-F1 / F2）、非鮮度明示引数 / `FF_RELEASE_GATE_HEAD` 除外・祖先 base 前進再評価・非既定 base ref（59-G1〜G4）、同名別パス非誤判定・解決後重複排除と完全修飾案内・カスタム refspec 逆引き・シェルメタ文字クォートと revspec 非 fetch・複数 base 同時先行・固定 SHA 保持・祖先 base 前進後の再選択判定（59-H1〜H7）、および実体集合照合（59-0）と 3 変異対照（59-M1〜M3）を常時実測 |
| case 60 | malloc-probe-a, malloc-probe-b, スタブ `time-budget/budget.sh`（実ランナー明示引数 + 既定一覧レプリカ。`cases/malloc-env-isolation.sh`） | 親環境から継承された `MallocSpaceEfficient=1` を `run-all.sh` 起動時に解除し、逐次・並列の子 suite（60-A / 60-B）および `budget.sh judge` 入口プロセス（60-B）のいずれにも継承されないことを固定する（Issue `#3107`）。`unset MallocSpaceEfficient` を除去した変異版レプリカでは両方に `MallocSpaceEfficient=1` が継承されること（60-M1）を常時実測 |
| case 61 | stuck, neighbor, pass ／ once-a, once-b, long, pass ／ once-fail, self124, pass（一時領域に作る。上限を 2〜4 秒へ縮めた複製ランナー。`cases/suite-timeout.sh`） | 上限を超えた suite を子孫ごと止め、残りは続ける（61-A〜61-F・61-I）。上限は前回の経過秒から決める（61-G・61-H）。止めた suite はほかの suite の終了後に 1 本ずつ 1 回だけ回し直し、その結果・経過秒・CPU 時間だけを数える。次の回の上限に使う記録は、回し直しの短い秒で下げない（61-J）。並列のゲートは、回し直し中の TERM でも suite の終了を待たずに止まる（case 54-K）。2 回目も超過した suite（61-C）と、回し直しが別の理由で落ちた suite（61-K）は赤。上限以外の赤は、自分で 124 を返した suite も含めて回し直さない（61-K）。上限を超えた suite が無い回は、回し直しの行を出さない（61-G。Issue `#3270` / `#3386`） |
| case 62 | probe-a, probe-b（一時リポジトリの既定一覧。`finish.sh` は本物、`gh` はスタブ。`cases/security-notice.sh`） | セキュリティ確認の記録が無い（62-A）・古い（62-B）PR では、最初の suite の前に `security-record: 要確認` が 1 行だけ出る。記録が最新（62-C。代替レビューの記録も）・PR が無い（62-F）回は何も出さない。PR を読めない（62-D）・応答しない（62-E）回は `未確認` の 1 行を出して先へ進み、`gh` の子も残さない。PR の差分に確認が要らなければ何も出さず、名指しの実行では問い合わせもしない。PR を読めない回は、既定ブランチとの差分に確認が要らなくても `未確認` を出す（62-G）。ブランチ名の無い回は、先端が同じ PR を探す（62-H）。比較元のコミットが手元に無い回は `origin/<ブランチ>` で判定し、同じ名前のタグとまぎれない（62-I）。remote がローカルのパスなら問い合わせない（62-J）。比較元が既定ブランチと違う PR も、PR の比較元で判定する（62-K）。記録を判定できない回（62-L）と、同じブランチの PR が 2 件ある回（62-N）は `未確認` を出す。応答を待つ間に TERM を受けたら、上限を待たずに終わり、`gh` の子も残さない（62-M）。TERM の回を除き、どの回も集計と終了コードは変わらない（Issue `#3388`） |
| case 63 | changelog-fragments, ef-rest-a, 名簿の 2 本, ef-required, ef-red（名簿の 2 本は `EARLY_LAUNCH_SUITES` の先頭から名前を借りる。一時 git リポジトリの既定一覧レプリカ。`cases/early-fail.sh`） | 並列実行で suite が赤で終わったら、ほかの suite が走っている間に `early-fail:` の行を 1 行出し、`log=` のファイルを読める（63-B。登録順の先頭の suite が、走行中のログにその行が現れるのを待って記録する）。残りは最後まで走り、その行のほかは逐次の回と全文・終了コードが同じ（63-A / 63-B）。起動順は鮮度検査 → 速い検査の名簿（書いた順）→ 残り（63-C）。全部緑なら出さず、全文が逐次の回と同じ（63-D）。変更範囲で選ばれていない名簿の suite は足さない（63-E）。名簿の名前は登録一覧に実在し、鮮度検査と重ならない（63-0）。上限で止めた回（終了コード 124）で出さないことと、回し直しで決まった赤で出すことは case 61-B / 61-J / 61-K が縛る（Issue `#3389`） |

ケース番号には欠番があります。Issue #1022 でランナー契約の核心 4 領域（集計 / skip 判定 / fail-closed 経路 /
選択モード）へ絞り、同じ検出対象を別の疑似 suite で二重に踏んでいたケースを**検出力単位で統合**したためです。

横断走査の case 10・11・12・15・35・36・43・44・46 と集約 hook の実登録検査は、
`tests/repository-test-contracts/verify.sh` で実行します。case 番号は維持しています。
削除したケースの検出対象はすべて残るケースが引き継いでいます（対応表は PR #1219（Issue #1022）の本文）。番号は履歴の
追跡性のため振り直していません。

case 2b の `fixtures/partial-skip` は suite 内の**一部の検査だけ**を skip する形（外部 AI CLI 不在などを模す）で、
suite 自体は passed のまま `checks-skipped` という別の会計で件数を報告します。suite 単位の `skipped` へ混ぜると
`REQUIRED_SUITES` の意味（環境都合で本体ごと skip した suite の名簿）が変わってしまうため、両者を同時に固定します。

case 5 が独立して必要なのは、case 1 が not-run と同時に fail も渡しているためです。終了コード判定から
`|| ${#NOT_RUN[@]} -gt 0` を落としても `FAILED` 経路で非 0 が保たれてしまい、その削除を検出できません
（アサーションが通っていても、その値が結果に効いているかは別問題）。

case 4 は「skip があっても失敗として数えないが全体 pass も名乗らない」形（read-only 環境の形）と
**SIGPIPE 反転**の回帰テストを兼ねます。詳細は `run-all.sh` のヘッダーコメントにありますが、要は
`printf ... | grep -q` だと `grep` の早期終了で上流の `printf` が SIGPIPE (141) で死に、`pipefail` の
もとで**マッチが「不一致」へ反転**します。ランナーは判定をシェル内の文字列マッチで行い、本 suite の
照合ヘルパー `out_matches` は入力を読み切る `grep -c` を使うことでこれを避けています。

case 7 は判定の**順序**を固定します。exit code を先に見ず「マーカーを先に見て後から rc を確かめる」形へ
簡略化すると、失敗した suite が skip として計上され緑に化けます（本 Issue と同種の exit-code masking）。

case 9 が要るのは、skip マーカーの文言が変わると skip が pass として数えられ、
「全部通った」表示に戻ってしまうためです。

case 10 は Issue #150 の再混入ガードです。ファイルを直接読む `grep -q*` は上流プロセスが
無いため許容し、`| grep -q*` だけを fail-closed で検出します。パイプ入力の照合は
`grep ... >/dev/null` のように入力を最後まで読むか、パイプを介さないシェル内マッチを使います。
同一行だけでなく、バックスラッシュ継続や行末 `|` で分割された論理行も監査対象です。

case 12 は振る舞いでなく**構造**で固定します。`trap 'rm -rf ...' EXIT` は途中死の終了コードを握り潰しますが、
その挙動は Bash の版で揺れるため実行結果では回帰ガードになりません（実測では 23 suite 中 20 本が偽の緑）。
検出器自体が効くことは `tests/repository-test-contracts/fixtures/exit-guard/bare-trap.sh` を同じ静的条件へ通して別途確かめています。

case 29 は Issue #885 の再現です。bash はスクリプトを一括で読まず実行しながら読み進めるため、走行中の
自己書き換えはサマリー行を一切出さないまま exit 0 で終わり、「静かに終わった緑」として観測されました。
指紋照合をサマリー出力と同一関数に同居させているのは、両者が分離すると照合が効いていてもサマリー側の
迂回で偽の緑が復活し得るためです。

## ディレクトリ構成

```
tests/run-all/
├── README.md                        # このファイル
├── verify.sh                        # ランナーの挙動検証の入口（環境分離・共有ヘルパ・case 52・cases の
│                                    #   読み込み一覧。case 番号は欠番ありで、履歴の追跡性のため振り直さない）
├── cases/                           # 検査本体（Issue `#2696` で機能別に分割。tests/lib/suite-cases.sh で読む）
│   ├── accounting.sh                # case 1〜9: 集計・skip 判定
│   ├── registration.sh              # case 13・14・14b: 既定 suite 一覧の登録照合と必須名簿
│   ├── fast-mode.sh                 # case 16〜29: 高速モードの除外と既定一覧
│   ├── parallel.sh                  # case 30・32・34・36: 並列実行と一時領域の検査
│   ├── startup-guards.sh            # case 37・38・39・41: 起動ガード
│   ├── startup-staleness-and-concurrency.sh # case 42・54: 鮮度の分類と並走の早期停止
│   ├── startup-wait*.sh             # case 55: 自動待機と待機明けの再評価
│   ├── wait-base-freshness.sh       # case 59: 待機明け base 先行の鮮度停止と変異実測
│   ├── startup-output-and-root.sh   # case 56・58: 出力と配置の起動契約
│   ├── unit-isolation.sh            # case 57: 自己検証とゲート間の排他の境界
│   ├── suite-timeout.sh             # case 61: suite ごとの時間上限と、止めた suite の回し直し
│   ├── security-notice.sh           # case 62: セキュリティ確認の記録が古いか無い回の知らせ
│   ├── early-fail.sh                # case 63: 速い検査の先行起動と、赤が決まった時点の 1 行
│   ├── elapsed-and-selection.sh     # case 45・47: 経過秒と変更ベースの部分ゲート
│   ├── execution-contracts.sh       # case 48〜51・53: 境界の継承・起動順・再実行コマンド
│   └── その他の cases              # 上の cases の中から読む（case 47・53・56・58）
└── fixtures/
    ├── pass/verify.sh               # 常に成功（後続実行の目印を出力）
    ├── fail/verify.sh               # 常に失敗（stderr へ診断を出力）
    ├── fail-skip-marker/verify.sh   # 非 0 終了 + 行頭 `○ skip`（判定順序の固定用）
    ├── skip/verify.sh               # exit 0 + 行頭 `○ skip`
    ├── skip-large/verify.sh         # 行頭 `○ skip` + パイプ容量超の出力（SIGPIPE 反転の検出用）
    ├── partial-skip/verify.sh       # suite 自体は passed のまま検査 2 件だけを `checks-skipped` として skip
    ├── stale/verify.sh               # 非 0 終了 + 行頭 `✗ 鮮度:`（鮮度バケットの分類用。復旧手段は
    │                                 #   **書かない** — 書くとランナーの案内を測るアサーションが
    │                                 #   fixture 自身の出力に一致して変異を吸収する）
    ├── stale-indented/verify.sh      # 非 0 終了 + **インデント付き**の鮮度マーカー引用（行頭アンカーの境界。
    │                                 #   標準ダンプ書式が他 suite の出力を引用するため、部分一致へ緩むと
    │                                 #   変更起因の赤が鮮度として報告される）
    ├── stale-green/verify.sh         # exit 0 + 行頭 `✗ 鮮度:`（判定を諦めた fail-open の形。ランナーは
    │                                 #   passed に数えつつ fail-loud する）
    ├── pass-selftest/verify.sh      # `-selftest` 終端名の成功 suite（対 = pass があるので除外側）
    ├── pass-selftest-extra/verify.sh # `-selftest` を途中に含む成功 suite（終端一致の境界固定用）
    ├── orphan-selftest/verify.sh    # 対になる本体 suite を持たない `-selftest`（除外しない側。
    │                                #   `fixtures/orphan/` を作ると検査が裏返るので作らないこと）
    ├── not-executable/verify.sh     # mode 644（実行ビットなしでコミット）
    ├── kill-wrapper/verify.sh       # 並列の監視親を SIGKILL し、rc を残さず消える経路を作る
    └── slow-a/ … slow-d/verify.sh   # 2 秒かけて HEAD/TAIL 2 行を出す（並列実行の隣接・同時実行数・経過秒の検証用）
```

`fixtures/missing/verify.sh` は**意図的に存在しません**。`verify.sh` がそのパスを渡すことで、
起動できない suite が not-run として記録されループが止まらないことを検証します。

## 実行方法

```bash
bash plugins/ff-dev-toolkit/tests/run-all/verify.sh
```

登録 suite をまとめて実行する場合（**既定は高速モード**で、対を持つ `-selftest` は除外される）:

```bash
bash plugins/ff-dev-toolkit/tests/run-all.sh
```

除外なしの全件実行:

```bash
FF_RUN_ALL_FULL=1 bash plugins/ff-dev-toolkit/tests/run-all.sh
```

本 suite は `run-all.sh` の既定の suite 一覧にも含まれますが、ここから呼ぶランナーは常に
**疑似 suite を明示引数で渡す実行**なので再帰しません。ランナー側にも入れ子での引数なし実行を
拒否する歯止め（`FF_RUN_ALL_NESTED`）があり、case 8 がそれを縛っています。

`verify.sh` は read-only 環境でも動作します（疑似 suite は静的な fixture、`mktemp` / heredoc / here-string 不使用。ACE-86-2）。
`TMPDIR=/nonexistent bash plugins/ff-dev-toolkit/tests/run-all/verify.sh` でも実行できます。

## メンテナンス

- サマリーの文言（`suites: total=… run=…` / `✗ failed:` / `○ skipped (…)` / `✗ not run (…)` /
  `✗ 検証できた suite がありません…` / `elapsed-sec:` / `slowest:`）を変えたら、`verify.sh` の
  完全一致パターンも追随させること。数の内訳を完全一致で固定しているのは、「未実行があるのに
  success に見える」状態を再び通さないため。`elapsed-sec:` は実行した suite だけを登録順で出し、
  未実行には秒を付けない。`slowest:` は 1 秒以上の suite があるときだけ、大きい順・最大 8 件。
  両行は `ff_emit_summary_head` の外（指紋ブロックの後）に置く。
- 検査総数ガード（末尾の `EXPECTED_CHECKS` 会計）は Issue #873 で廃止した。ケースを増減しても
  期待値の更新は不要になった（針の黙った消失の検出は全件実行〈公開同期の gate 段は毎回全件〉での selftest 実行とレビューが担う。
  再導入はしない — TESTING.md §「検査総数ガードは廃止した」）。
- 疑似 suite の目印文字列（`FIXTURE-PASS-EXECUTED` など）は `verify.sh` が探すので変えないこと。
  `not-executable/verify.sh` の mode を誤って 755 に戻すと、目印が出力に現れて FAIL する。
  `skip-large/verify.sh` の出力量を減らすとパイプ容量を下回り、case 4 が意味を失う。
- suite の出力を照合するときは `grep -q` を使わないこと（上記 SIGPIPE 反転）。本 suite では
  `out_matches`（`grep -c`）を経由し、ランナー側はパイプを介さないシェル内マッチで判定する。
- パイプ入力の `grep -q*` を追加すると case 10 が red になる。ファイルを直接読む
  `grep -q*` は対象外なので、意味を変えずに一律置換しないこと。
- 修正が「本物」か確かめる負例テスト。どのケースが落ちるかを見る（失敗**件数**は
  アサーションの増減やパイプのタイミングで変わるので、件数ではなくケースで判断すること）:

  | 変異 | red になるケース |
  |---|---|
  | `FAILED+=(...)` の直後に `exit 1` を足す（fail-fast へ戻す） | case 1 の後続実行・サマリー内訳 |
  | skip 判定を潰して skip を pass に数えさせる | case 4 / case 6 |
  | skip 判定を `printf \| grep -q` へ戻す | case 4 |
  | `out_matches` を `grep -q` へ戻す | case 4（照合が反転。件数はタイミング依存で 1〜2 件に揺れる） |
  | 終了コード判定から `\|\| ${#NOT_RUN[@]} -gt 0` を落とす | case 5 |
  | `passed -eq 0` の下限ガードを外す | case 6 |
  | exit code より先に skip マーカーを見る（判定順序の入れ替え） | case 7 |
  | 入れ子の引数なし実行ガードを外す | case 8（※ ガードを完全に削ると無限再帰するので、`exit 1` を `exit 0` にする形で試すこと） |
  | 任意の非コメント行へ `printf ... \| grep -q` を再追加する | case 10 |
  | 走行中の自己書き換え検査（起動時の指紋照合）を外す・サマリー行の出力と別の関数へ分ける | case 29 |
  | elapsed-sec を出さない / 未実行を混ぜる | case 45-A |
  | 合成入力の降順・0 秒除外・上限 8 を外す | case 45-F |
  | 計測行を指紋ブロックの内側へ移す | case 45-E |
  | `ff_record_elapsed` を no-op にする | case 45-A / 45-B / 45-C |
  | 記録する秒を常に 0 にする（2 秒かかる suite を 0 秒で出す） | case 45-B / 45-C |
  | 起動順の並べ替えを外す（常に登録順） | case 50-A / 50-C |
  | 記録なしの suite を記録ありより後ろへ回す | case 50-C |
  | 記録の形式検査を外し、崩れた行を部分的に使う | case 50-E |
  | 入れ子の実行を起動順の対象から外さない | case 50-G |
  | 実行後に記録を書かない | case 50-B / 50-D / 50-E |
  | 赤の suite の再実行コマンドを出さない | case 51-A / 51-B / 51-C |
  | 再実行コマンドへ verify.sh のパスではなく suite 名を並べる | case 51-A / 51-B / 51-C |
  | 相対パスの suite を絶対パスへ直さない | case 51-C |
  | 赤の suite のパスを集めない | case 51-A / 51-C / 51-E（51-B は実行しない） |
  | 赤の suite のパスを追記ではなく上書きで集める | case 51-E |
  | 再実行コマンドから全件モードの前置を落とす | case 51-F |
  | 秒を文字列で比べる / 同順位の並びを逆にする | case 50-A / case 50-I |
  | 鮮度検査を先頭へ動かさない / 記録が無い・崩れた回だけ動かさない / 記録を使わない回でも動かす | case 50-L（1 つ目と 2 つ目は 50-J も） |
  | 空の記録を有効として扱う | case 50-E2 |
  | 赤の suite の秒数も記録する | case 50-K |
  | 記録の場所がディレクトリでも書く / 一時ファイルのエラー文を stderr へ出す | case 50-H2 / case 50-H3 |
  | 既定一覧の記録の場所（common dir・ファイル名）を変える | case 50-J |
  | 逐次 / 並列の起動箇所から `ff_suite_env_isolate` の呼び出しを外す | case 53-B / 53-C / 53-E（自己変異は 53-M1 / 53-M2） |
  | 並列経路の起動直後に `wait $!` を挟んで逐次化する | case 30（最大同時実行数 1） |
  | `tests/lib/exit-code-guard.sh` の `is_pipe` を常に 0 へ倒す（パイプ終端を認識しなくする） | case 35 |
  | 同梱 MCP 依存ガードの発火条件を常に偽へ倒す | case 41-A |
  | ガードの述語から `mcp/package.json` の実在を落とす | 既定一覧を回す case 26 / 39 / 40 と case 41（fixture 複製は mcp を持たないため巻き添えで止まる） |
  | ガードの実在検査を `.bin/esbuild` からディレクトリの実在へ戻す | case 41-H |
  | 末尾の `○ 案内` 行の述語をディレクトリの実在へ戻す | case 37（partial-mcp の回） |
  | 停止の終了コードを suite 失敗と同じ `1` へ戻す | case 41-A / 41-E / 41-H |
  | オプトアウトの値解釈を「任意の非空値で有効」へ緩める | case 41-E |
  | 実行後の `○ 案内` 行の配線を外す | case 41-F / case 37 |
  | 必須 skip の再現コマンドからオプトアウト前置を落とす | case 41-G |
  | 判定対象の上書き（`FF_RUN_ALL_MCP_DIR`）の告知を落とす | case 41-I |
  | 上書き告知の条件を無条件（`if true`）にする | case 39-A（上書きしていない回の不在を測る側） |
  | ガードを `check_suite_registration` の**前**へ戻す | case 41-J |
  | ガードを dirty tree ガードの**前**へ移す | case 41-J / 41-K |
  | ガードの発火条件から `USING_DEFAULT_SCRIPTS` を落とす（明示引数にも効かせる） | case 37（partial-mcp の回） |
  | 鮮度マーカーの実体（`tests/lib/stale-base.sh` の `FF_STALE_MARKER`）を改名する | suite 冒頭のマーカー契約検査（fail-closed。fixture は照合側しか固定できない） |
  | 鮮度分類の行頭アンカーを部分一致へ緩める | case 42（stale-indented の回） |
  | 鮮度分類を逐次実行の経路だけに置く | case 42（`RUN_JOBS=2` の回。既定は並列なので実運用で分類が出なくなる） |
  | 鮮度を skip へ倒す（終了コードを 0 にする） | case 42（「非 0 で終わる」「failed からも外さない」） |
  | 緑 + 鮮度マーカーの fail-loud を外す | case 42（stale-green の回） |
  | サマリーの復旧手段（merge / rebase）を落とす | case 42 |
  | 一時領域ルートガードの判定を無効化する / 物理パス解決と `-ef` 照合を外す / `ff_suite_env_isolate` から `FF_RUN_ALL_ALLOW_TMPDIR_ROOT` の `unset` を外す | case 58-A / 58-C1 / 58-H2（自己変異は 58-I1 / 58-I2 / 58-I3） |
  | 待機明け base 鮮度停止の判定を無効化する / ローカル経路の `git fetch` を外す / `ff_scripts_include_freshness_suite` を常時偽にする | case 59-A / 59-B（自己変異は 59-M1 / 59-M2 / 59-M3） |
  | `run-all.sh` 起動時の `unset MallocSpaceEfficient` を外す | case 60-A / 60-B（自己変異は 60-M1） |
  | 上限で止めた suite の回し直しを呼ばない / 2 回目の超過も保留する / 回し直しに上限を掛けない | case 61-A / 61-C |
  | 上限以外の赤も回し直す / 1 回目の CPU 時間も渡す | case 61-K |
  | ほかの suite の終了を待たずに回し直す / 1 回目の経過秒やマーカーも数える / 1 回目の終了コードを消さない / 記録を回し直しの秒で常に上書きする | case 61-J |
  | 並列でも逐次経路で回し直す（TERM が suite の終了まで効かない） | case 54-K |
  | セキュリティ確認の記録の知らせを呼ばない / 知らせたら止める / 読めない回を黙る / `gh` に上限を掛けない / `gh` の子だけを止める / 比較元を同じ名前のタグで代える / PR を探す前に既定ブランチとの差分で抜ける / 判定できない回を黙る / コマンド置換で待つ | case 62-A / 62-D / 62-E / 62-I / 62-K / 62-L / 62-M |
  | 赤を知らせる行（`early-fail:`）を出さない / 緑でも出す / 本文を出す時点まで遅らせる / 先頭の suite だけを `wait` する元の条件へ戻す / `log=` の先を違える | case 63-B |
  | 最初の赤で、残りの suite を起動しない | case 63-B / 63-C |
  | 速い検査の名簿を並べ替えに使わない / 名簿の中を前回の秒の順にする / 鮮度検査より先に起動する | case 63-C |
  | 変更範囲で選ばれていない名簿の suite を足す | case 63-E |
  | 名簿を空にする / 登録一覧に無い名前か、鮮度検査の名前を載せる | case 63-0 |
  | 上限で止めた回（124）でも赤を知らせる行を出す | case 61-B / 61-J |
  | 回し直しで決まった赤では、知らせる行を出さない | case 61-K |
