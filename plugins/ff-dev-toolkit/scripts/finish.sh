#!/usr/bin/env bash
#
# finish.sh — PR の尾（/close-issue → マージ → /merge-cleanup → /retrospective、B/C 知見がある PR だけ前に /ace-curate）の
# 固定手順を 1 本の script へ寄せる。判断（AC の達成判定・知見の抽出・件名規約の確認）は
# skill 本文に残し、機械で決まる部分だけをここで実行して `KEY=値` で報告する。
#
# 使い方:
#   finish.sh precheck <PR番号> [--subject <件名> --body <本文>] [--gate-record <記録のパス>] [--merge-method squash|merge] [--ack-unchecked <owner/repo#N>] [--ack-post-merge <owner/repo#N> --ack-post-merge-reason <理由>]
#   finish.sh security-record --body-file <パス> [--base <ref>]
#   finish.sh clean-gate [--worktree-root <DIR>] [--gate-record <絶対パス>] [--pr <PR番号>] [--gate-cmd <コマンド>] [-- <ゲート引数...>]
#   finish.sh cleanup [--dry-run] [--detach-base-worktree] [--verbose] <PR番号>
#   finish.sh cleanup --sweep [--dry-run | --apply] [--fetch] [--base <ブランチ>] [--prune-worktrees] [--remove-worktrees] [--recovery-log <パス>] [--verbose]
#   finish.sh knowledge-commit add    [--claim <文書>] [--ace-playbook <PLAYBOOK>] [--pr <PR番号> | --issue <Issue番号>] <knowledge-commit.sh add の引数>
#   finish.sh knowledge-commit commit [--pr <PR番号> | --issue <Issue番号>] [--type <type>] [--force]
#   finish.sh knowledge-commit status | discard
#   finish.sh knowledge-commit probe
#   finish.sh knowledge-commit push
#   finish.sh knowledge-commit pr --branch <名> --title <件名> [--body <本文>]
#   finish.sh knowledge-commit target
#   finish.sh knowledge-commit flush [--type <type>] [--pr | --branch knowledge/flush-<名>] [--dry-run]
#   finish.sh toolkit-ledger open | close [--discard] <ROOT>
#
# precheck（/close-issue 手順 2 と手順 7 の機械部分。マージ直前にもう一度実行する）:
#   1. PR を読む（gh）。対象 Issue を Closes 群（closingIssuesReferences ∪ 本文の closing
#      keyword）と Refs 群（本文の Ref / Refs のうち Closes に無いもの）へ分ける。両群とも空なら、
#      本文・タイトル・コミット件名の裸の Issue 番号は対象に足さず、参照行の追記を案内して止める
#      （PRECHECK=blocked、rc 1）。候補も無ければ PRECHECK=no-target（rc 0）。どちらも後続の検査はしない
#   2. Refs 群があれば closing keyword 抵触検査（scripts/check-closing-keywords.sh）を
#      供給源（PR タイトル + 全コミットの件名と本文）へ当て、`--subject` / `--body` が
#      渡された回は実際に渡す squash メッセージにも当てる（これがマージの条件）。
#      `--merge-method merge`（merge commit 方式。develop の履歴を残す main への release など）では
#      各コミットがそのまま base へ載るため、コミット由来の抵触（conflict-commit）は 2b で解消できず
#      止める。--subject / --body は merge commit の件名・本文として同じく検査する。
#      本文の Issue 参照が Refs だけ・squash・conflict-commit・--subject / --body 省略の回は、既定値
#      （件名 = PR タイトル + ` (#<PR番号>)`、本文 = PR 本文の可視行のうち Refs 参照を含む行）を組み立てて
#      同じ検査を当て、MERGE_MESSAGE_SOURCE=default を出す（Issue `#3225`）
#   2c. 専用セキュリティゲートが必要なときは同じ差分の専用または代替レビューの完了を求める。
#      要否・対象差分が判定不能なら停止する（明示的な off を除く）。
#   2d. PR 本文に cross-model 未実施の記録（`REVIEW_INFRA_FAILURE` / 「cross-model 未実施」等）が
#      ある回は、PR の head コミットより新しい再プローブの記録行
#      （例: `再プローブ: PREFLIGHT=<verdict>（<タイムゾーン付き ISO 8601 時刻>）`）があることを
#      確かめ、欠落・書式/時刻不正・古い・head 時刻不明なら止める（Issue `#2893`）。未実施の
#      記録が無い PR では 1 行も出さず従来どおり進む
#   3. Closes 群と、Refs 群のうち OPEN で ff-effort ブロックを持つ同じリポジトリの Issue（Issue `#3424`）
#      について hook の実測記録（scripts/effort-report.sh --issue-metrics）を
#      読み、書き戻し用の値（wall-clock / 読み込みバイト / レビュー巡回数 / ゲート分 / 変更クラス）を出す
#   4. checks の有無で分岐する: statusCheckRollup が非空なら `gh pr checks --watch --fail-fast`
#      で完了と成功を待つ。watch の非 0 後は checks の実値を読み直し、失敗があれば rc 1、
#      未完了なら上限付きで再待機、判定不能なら rc 2。空なら待たず、報告文言だけを出す
#   4b. PR のレビュースレッド（inline コメント。自動レビュー bot の指摘を含む）を GraphQL
#      `reviewThreads` で全件読み、**返信の無いスレッド**（未 resolve で、起点の author 以外の投稿が
#      無く、起点が PR 作者でないもの）を列挙する。1 件でもあれば手順 7 で止める（`PRECHECK=blocked`。
#      判定は「返信があるか」だけで内容は見ない — 指摘への判定は人 / エージェントが返信で残す）。
#      取得できない・応答を解釈できない回はスレッド 0 件へ倒さず rc 2（未返信の有無は未確定）。
#      bot の指摘は PR 作成から十数分後に届くので、この読み取りは checks の待機の後（マージ直前）に置く
#   5. 照合直前に PR を読み直し、判定に使った全フィールド（先端・本文・タイトル・コミット・
#      closingIssuesReferences・ファイル・checks の有無ほか）を初回と比べる。差があれば rc 1 で
#      止め、precheck を最初から再実行させる。一致すればリモート先端（headRefOid）をゲート実測の
#      記録と照合する
#      （scripts/check-merge-freshness.sh --fetch）。0 = 一致 / 1 = 不一致（止める）/
#      2 = 判定不能（止めないが REASON / ACTION を報告へ載せる）/ 3 = 検査不成立（止める）。
#      `--gate-record <パス>` を渡した回は、別 checkout（WSL の clone など）で回したゲートの記録を
#      `--record <パス> --record-from-other-checkout` で照合する（記録のブランチ名だけを照合から外し、
#      一致の報告に記録のパスとブランチを添える）。パスが読めなければ gh を呼ぶ前に rc 2 で
#      名指しして止まり、既定の記録へは戻さない
#   6. 判定不能のとき全件ゲートを回し直すべきかを出す（RERUN_FULL_GATE）。記録が部分実行で
#      checks が全件成功した回、または部分実行が `COVERS_DIFF` で PR の base と一致し
#      導入先の判定で差分を覆っている回は `no`（リリース前・実行基盤の契約面の変更時は除く。
#      script は rc 0 を返すので、その除外は skill 側の判断）。印が無い・base が違う部分実行は
#      checks の裏付けが無いとき `yes`（checks が全件成功した印なしの部分実行は `no`）。
#      「汚れた木で測った」「記録が無い」は checks が成功していても `yes`。head が一致し
#      clean で同一ブランチの `STATUS=unverified` は `see-action` で、再実行は案内しない
#      （汚れた木・別ブランチは、その前の判定不能のまま）。それ以外の理由も
#      `see-action`（ACTION に従う）
#   6b. 読み直した PR の `mergeable` / `mergeStateStatus` を確認する（`MERGEABLE` かつ `DIRTY` で
#      なければ従来と同じ出力。`UNKNOWN` のときは `--github-input` 以外かつ未停止なら数秒おきに
#      最大 3 回読み直し、なお決まらなければ `PRECHECK=undetermined` と理由を出して rc 2 で止める。
#      `CONFLICTING` / `DIRTY` は `PRECHECK=blocked` と競合解消・ゲート再実行の次の一手を出し rc 1）
#   7. merge コマンドを生成する（2 / 4b / 6b の抵触・競合や 6b の未確定で止める回・worktree の一覧が取れない回は生成しない）。
#      方式は `--merge-method`（squash / merge。省略時は squash）で、`--squash` / `--merge` の
#      どちらかだけを載せる。不正値・空値・2 回目の指定は gh を呼ぶ前に rc 2 で拒否する。
#      base ブランチまたは head ブランチが別の worktree に保持されていれば `--delete-branch` を
#      付けず、取得済みの完全な repository URL を --repo に固定した `gh pr merge` の 1 コマンドだけを
#      生成する（`DELETE_BRANCH_MODE=separate-cleanup`。同一リポジトリの非保護 head は
#      `HEAD_DELETE=merge-cleanup` と `DELETE_BRANCH_NOTE` でマージ後の `/merge-cleanup <PR>` を案内し、
#      fork の PR は `HEAD_DELETE=skipped-fork`）。リモート head の削除とローカル後始末は、
#      マージ後の `/merge-cleanup` が同じ安全条件（MERGED・same-repo・head OID 照合・保護ブランチ・
#      lease）で担当する。
#      `FF_MERGE_DELETE_SEPARATE=1` の回は worktree の保持を見ず、非保持時も含めて MERGE_COMMAND を
#      `gh pr merge` だけにする（`DELETE_BRANCH_MODE=separate-consumer`）。0 と 1 以外は PR を読む前に rc 2。
#      merge 対象は取得済みの完全な repository URL を --repo へ固定する。gh v2.102.0 は明示した
#      --repo の下でローカルの切替・削除を行わないため、後始末は /merge-cleanup へ委譲する。
#      件名・本文は単引用で包み、`printf '%q'` は使わない（非 UTF-8 ロケールで日本語を壊す）
#
# precheck の出力（stdout、`KEY=値` は行頭一致。複数値のキーは行を繰り返す）:
#   PR_NUMBER= PR_STATE= PR_IS_DRAFT= PR_HEAD_REF= PR_HEAD_OID= PR_BASE_REF= PR_TITLE=
#   PR_HEAD_SYNC=mismatch  REMOTE_REF_OID=<SHA40>（push 直後の head 不一致が待機上限で解消しなかったとき）
#   TARGET_REPO=owner/repo  MERGE_METHOD=squash|merge
#   CLOSES=owner/repo#N（繰り返し） REFS=owner/repo#N（繰り返し）
#   CLOSES_TEXT_ONLY=owner/repo#N（繰り返し） CLOSES_TEXT_ONLY_KIND=none|quoted|prose|both
#   AUTO_CLOSE_UNRELIABLE=0|1
#   AC_UNCHECKED=owner/repo#N<TAB>行（Closes 対象の本文にある未チェック。繰り返し）
#   AC_UNCHECKED_COUNT=<件数>（Closes 対象があるとき） AC_ACKED=owner/repo#N（--ack-unchecked を渡したとき）
#   EFFORT_ACTUAL_MISSING=owner/repo#N（Closes 対象で、整った ff-effort ブロックの
#     effort_ai_actual が空・欠落・(未記入) のとき。繰り返し。ブロック不在・書式不正・記入済みは出さない）
#   EFFORT_ACTUAL_MISSING_COUNT=<件数>（Closes 対象があるとき。0 も含む。この行だけでは止めない）
#   EFFORT_REPORT_MISSING=owner/repo#N（closingIssuesReferences が空で Refs 対象がある回
#     ［Refs だけの PR、および非デフォルト base 向けの Refs 併用 PR］で、OPEN かつ整った
#     ff-effort ブロックの effort_ai_actual が未記入で、対象 PR の
#     <!-- close-issue-report:PR-N --> コメントが無いとき。繰り返し）
#   EFFORT_REPORT_MISSING_COUNT=<件数>（上記の Refs 検査対象があるとき。0 も含む。1 件以上なら PRECHECK=blocked / rc 1）
#   POST_MERGE_ACKED=owner/repo#N<TAB>理由（--ack-post-merge を渡したとき。繰り返し）
#   以下は FF_POST_MERGE_TERMS と FF_POST_MERGE_PATHS を設定した導入先だけ（未設定なら 1 行も出ない）:
#   POST_MERGE_PATH=<パス>（FF_POST_MERGE_PATHS に一致した変更ファイル。繰り返し）
#   POST_MERGE_HIT=owner/repo#N<TAB>body|report<TAB>行（語に一致した行。ack しても消えない。繰り返し）
#   POST_MERGE_EXCLUDED=owner/repo#N<TAB>body|report<TAB>行（閉じた ff-effort ブロックの
#     effort_evidence / effort_basis で、語に当たったので判定から外した行。当たった行が無ければ出ない。繰り返し）
#   POST_MERGE_HIT_COUNT=<件数>（パスが一致して判定した回。EXCLUDED は件数に入れない）
#   POST_MERGE_GATE=no-closes|no-path|clear|acked|blocked
#   以下は専用セキュリティゲートの記録（PR の変更ファイルを review-route.sh --files-from で分類する。
#   baseRefOid と headRefOid を固定し、共通祖先から先端までの差分を常に Git で読む）:
#   SECURITY_SENSITIVE=yes|no|unknown  SECURITY_EVIDENCE=<path>（yes の根拠。繰り返し）
#   SECURITY_UNKNOWN_REASON=<理由>（分類できなかった回。明示的な off 以外は停止）
#   SECURITY_RECORD_GATE=not-required|off|recorded|missing  SECURITY_RECORD=<一致した本文の行>（recorded のとき）
#   SECURITY_REVIEW_GATE=dedicated|alternative|incomplete|unknown|not-required|off
#     recorded は記録の存在だけを示す。incomplete / unknown ならマージ不可。Git で空を確定したら SECURITY_DIFF=empty。
#   以下は PR 本文に cross-model 未実施の記録がある回だけ（未実施の記録が無い PR では 1 行も出ない）:
#   CROSS_MODEL_SKIP_RECORD=<一致した未実施の記録行>
#   CROSS_MODEL_REPROBE_GATE=fresh|missing|stale|invalid|unknown
#   CROSS_MODEL_REPROBE_RECORD=<採用した再プローブ行>（fresh / stale / invalid / unknown のとき）
#   PR_COMMITS_SOURCE=git|api|unavailable  PR_COMMITS=<短縮 hash> <件名>（繰り返し。`git log --format='%h %s'
#     origin/<base>..<head>` と同じ行・同じ順。/close-issue 完了報告の「主要コミット」欄へ貼る。自分で書かない）
#   OTHER_OPEN_PRS_STATUS=none|found|unverified  OTHER_OPEN_PRS_COUNT=<件数>（none / found / 一部検出時）
#   OTHER_OPEN_PR=#<PR番号>\t<参照Issue,...>\t<headRefName>\t<件名>（同じ Issue を参照する別の open PR ごとに繰り返し）
#   OTHER_OPEN_PRS_REASON=<理由>（unverified のとき）  OTHER_OPEN_PRS_REPORT=<報告行>（found / unverified のとき。失敗・打ち切りは「未確認」を明示）
#   KEYWORD_GATE=none|ok|conflict-title|conflict-commit  KEYWORD_INSPECTED=<行数>
#   KEYWORD_CONFLICT=<origin>\t<issue>\t<text> / KEYWORD_SUGGEST=…（抵触があるとき）
#   MERGE_MESSAGE_SOURCE=default（--subject / --body を省略し、既定値を組み立てて 2b を当てたときだけ）
#   MERGE_MESSAGE_GATE=not-required|required|ok|conflict
#   EFFORT_<N>_<key>=<値>（effort-report.sh --issue-metrics の kv をそのまま。Closes 群の Issue と、
#     Refs 群のうち OPEN で ff-effort ブロックを持つ Issue。Refs 群の行の有無では止めない）
#   EFFORT_<N>_measured_on=<M>（PR のブランチの Issue M が Closes にあり、N に自分の実測が 1 つも無いとき。
#     Refs 群の N では、M が上の対象の Refs にあるときも出す。
#     N の実測 5 指標は出さない。N に実測があれば従来どおり EFFORT_<N>_<key> を出す）
#   EFFORT_<N>_change_class=docs-only|small|other（決定木の根の判定から導く）
#   EFFORT_SKIPPED=owner/repo#N（理由）（別リポジトリの Issue、または本文と状態を読めない Refs の Issue。この行では止めない）
#   CHECKS=none|passed|failed|unavailable  CHECKS_REPORT=<報告へ貼る文言>
#   PRECHECK_GITHUB_SOURCE=ccr-rest / PR_BASE_OID=<SHA> / PR_METADATA_SHA256=<タイトルと本文の SHA-256>（REST 経路）
#   REVIEW_THREADS_SOURCE=graphql|ccr-rest|unavailable  REVIEW_THREADS=<総数>
#     graphql: REVIEW_THREADS_UNANSWERED=<返信のない件数>。ccr-rest: REVIEW_THREADS_UNRESOLVED=<未解決件数>。
#     取得・ページング・照合が成立しない回は SOURCE=unavailable + rc 2。
#   REVIEW_THREAD=<id>\t<path>:<line>\t<起点の author>\t<current|outdated>\t<本文の先頭 60 字>（未返信ごとに繰り返し。
#     id は GraphQL の PullRequestReviewThread ノード ID で、返信は addPullRequestReviewThreadReply へ渡す）
#   PR_SNAPSHOT=unchanged|changed  PR_SNAPSHOT_DIFF=<差のあったフィールド名,…>（changed のとき）
#   FRESH_STATUS=0|2  FRESH_REPORT=<報告へ貼る文言>  FRESH_REASON= FRESH_ACTION=（2 のとき）
#   FRESH_IGNORED_UNTRACKED_COUNT=<件数>（記録が汚れの判定から未追跡ファイルを除外していたときだけ。
#     除外したパターンとパスは FRESH_REPORT に添える。record-gate-head.sh の FF_GATE_RECORD_IGNORE_UNTRACKED）
#   RERUN_FULL_GATE=no|yes|see-action  RERUN_REASON=
#   BASE_HELD_BY=<path> HEAD_HELD_BY=<path>（別 worktree が保持しているとき）
#   DELETE_BRANCH_MODE=delete-branch|separate-cleanup|separate-consumer
#     保護 head では delete-branch でも --delete-branch を付けない（モード名は保持の有無だけを表す）
#   HEAD_DELETE=merge-cleanup|skipped-fork|skipped-protected
#     merge-cleanup は separate-cleanup で同一リポジトリの非保護 head（マージ後の /merge-cleanup で lease 削除）。
#     skipped-fork は separate-cleanup の fork / 判定不能。
#     skipped-protected は同一リポジトリの保護 head（保持の有無を問わない。--delete-branch を付けず削除案内も出さない）。
#     fork / 判定不能の delete-branch 経路も、保護名なら --delete-branch を外す（HEAD_DELETE 行は出さない）
#   HEAD_DELETE_RESULT=skipped-protected（同一リポジトリの保護 head のとき。削除 script も同じ名前を照会せず rc 0 で同じ結果を出す）
#   DELETE_BRANCH_NOTE=（separate-consumer、または HEAD_DELETE=merge-cleanup のとき。削除を付けない理由と案内）
#   MERGE_COMMAND_BEGIN … MERGE_COMMAND_END（そのまま実行できる 1 コマンドの形。書き写さずに貼る）
#   PRECHECK=ready|undetermined|blocked|no-target
#
# 終了コード（precheck）:
#   0  マージへ進める（FRESH_STATUS=0、または 2 でも RERUN_FULL_GATE=no）
#   0  対象 Issue が無い（PRECHECK=no-target。以降の判定を行わない）
#   1  止める（Issue 番号の候補はあるが Closes 群・Refs 群とも空 / 散文・引用ブロックに
#      CLOSES_TEXT_ONLY がある / checks 失敗 /
#      判定の途中で PR が変わった / 鮮度不一致 / 改題で消せる抵触 / 実際に
#      渡す squash メッセージ（既定値を含む）の抵触 / Refs 群があるのに --subject と --body が無く既定値も組み立てない / merge commit 方式で
#      コミットが Refs 運用の Issue を閉じる / 返信の無いレビュースレッドがある / Closes 対象の本文に
#      未チェックの受け入れ条件が残り、その Issue が --ack-unchecked されていない
#      （同時に実績が未記入なら次の一手は 1 回の本文編集。実績だけの未記入は止めない） / 設定したパスを含む PR の
#      Closes 対象の本文か完了報告に設定した語の行があり、その Issue が --ack-post-merge されていない /
#      セキュリティに関わる変更（判定不能を含む）なのに PR 本文に専用セキュリティゲートの記録行が無い /
#      cross-model 未実施の記録があるのに PR の head より新しい再プローブ記録行が無い（欠落・書式不正・古い・head 時刻不明） /
#      6b: PR が base ブランチと競合している（CONFLICTING または mergeStateStatus=DIRTY））。理由と次の一手を stderr へ
#   2  判定不能・検査不成立（`--merge-method` の不正値・空値・重複（PR を読む前）/ PR 不在 / gh 不通（checks の取得を含む）/
#      jq 不在 / 鮮度照合の検査不成立 /
#      FRESH_STATUS=2 で RERUN_FULL_GATE が no でない回 /
#      6b: mergeable が再計算中または未確定のまま決まらない（PRECHECK=undetermined、MERGE_COMMAND 無し））。
#      判定できなかった項目を名指しし、復帰手段（何を直して再実行するか）を stderr へ出す。
#      FRESH_STATUS=2 かつ RERUN_FULL_GATE が no 以外なら、CCR REST 経路は候補を出す前に rc 2 で停止する。
#      GraphQL / file 入力ではこの場合も MERGE_COMMAND を出し、記録の仕組みが無い場合は skill 側で判断する。
#
# security-record（PR 作成前の単体入口。Issue `#2875`）:
#   PR 番号も GitHub（gh）も使わず、`--body-file <パス>` の本文と `--base <ref>`（省略時は
#   WORKFLOW_TIER_BASE → origin/HEAD → origin/develop）からの git 差分（`<base>...HEAD`）に対して
#   precheck と同じ関数（scripts/lib/finish-precheck-security-record.sh）で記録の有無（SECURITY_RECORD_GATE）と完了（SECURITY_REVIEW_GATE）を判定する。
#   終了コード: 0 = dedicated / alternative / not-required / off、1 = incomplete / unknown（理由と書き方の案内を stderr へ）、
#   2 = 判定不能・引数の誤り（ファイル不在・git 外など）。
#
# clean-gate（clean な detached worktree でゲートを実行し gate-record を返す 1 コマンド入口。Issue `#3074`）:
#   元作業ツリーに触れず、$TMPDIR 外の永続領域（既定 ${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/worktrees/clean-gate）
#   へ HEAD の detached worktree を作り、同梱 MCP（mcp/package.json があるとき）を npm ci で整備してゲートを実行する。
#   gate-record は worktree 外のセッションディレクトリへ保持し、finish.sh precheck <PR> --gate-record <パス> へ
#   そのまま渡せるパスと安全な後始末コマンドを出力する。本体は lib/finish-clean-gate.sh。
#   終了コード: ゲート起動後の終了コードをそのまま伝搬（0 成功 / 非 0 ゲート失敗）、
#   2 = 前提崩れ・異常系（$TMPDIR 配下・リポジトリ内指定の拒否、worktree 作成失敗、npm ci 失敗、引数不正）。
#
# cleanup: PR の実在と gh の到達を確かめてから scripts/merge-cleanup.sh へ委譲する（終了コードは
#   委譲先のまま: 0 完了 / 1 中断 / 2 PARTIAL）。未コミット変更ガードの除外指定
#   FF_MERGE_CLEANUP_IGNORE_PATHS ほか同じ接頭辞の変数は環境変数のまま委譲先へ届く。
#   委譲先の全文は作業ツリーの外（FF_DEV_TOOLKIT_STATE_DIR、未設定なら ~/.config/ff-dev-toolkit。
#   HOME も未設定なら ${TMPDIR:-/tmp}/ff-dev-toolkit）のログへ書き、stdout には
#   「## マージ後 Cleanup 結果」以降と CLEANUP_LOG / CLEANUP_RC を出す。
#   その見出しが無い回は全文を素通しする。--verbose は全文も出す。ログを置けなければ委譲前に rc 1。
#
# knowledge-commit: 共通の書き込み口 scripts/knowledge-commit.sh（add / commit / status / discard。
#   fixture identity ガード内蔵）を呼ぶ。`add --claim <文書>` は `.version-claims/` を持つリポジトリで
#   claim を再生成し、記録パスへ claim を足してから検証（scripts/check-version-claims.sh）する。
#   `add --ace-playbook <PLAYBOOK>` は /ace-curate の記録パス（PLAYBOOK・選択した Changelog・playbook/ の
#   変更（stage 済みを含む）と未追跡・PENDING_CANDIDATES.md）を列挙し、PLAYBOOK が HEAD から変わっていれば --claim を足す
#   （スキル本文で bash 専用 lib を source させないため。Issue `#2454`）。
#   probe は default branch の保護判定（`protection=protected|unprotected|unknown`。gh が無ければ API を
#   呼ばず unknown。classic の保護は PR 必須・必須チェック・push 制限・署名必須・読み取り専用のどれかが
#   あるときだけ protected、force push の禁止だけなら `classic=protected-no-pr` で rulesets の判定へ）、push は直 push の
#   固定手順（push 前の保護判定で protected なら push を試さず exit 3 + KNOWLEDGE_PUSH=protected、detached HEAD なら
#   `HEAD:<default>`、push 出力の `-> <default>` 照合、push 試行後に保護ルールで拒否されたら exit 3 + KNOWLEDGE_PUSH=protected）、pr は PR 経由（ブランチ作成 → origin/<branch> の SHA が HEAD と一致済みなら push 省略・upstream のみ設定、不在・不一致・push 先乖離・照合失敗時は push → gh pr
#   create → default 開始時だけ local default を origin へ戻す。既存知見ブランチ開始時は default を変更しない）。
#   KNOWLEDGE_DEFAULT_RESTORE は成功時 ok|skipped、復帰失敗時 failed。push と pr はどちらも、ブランチ作成・push より前に
#   origin/<default>..HEAD が knowledge コミット 1 つだけであることを確かめる（送信範囲ガード）。
#   add は `--` より後だけを pathspec として扱い、`--claim` の検証で stage するのは文書・claim・
#   明示 pathspec に限る（オプションの値を path と取り違えない）。add は default branch（または detached
#   HEAD）上なら副作用の前に origin/<default> を fetch して祖先確認を行い、ローカルが遅れていれば
#   復帰手段（git rebase --autostash origin/<default>）つきで止まる（fetch できなければ判定不能で止まる）。
#   反映のモード（ADR-083）: base にコミットした docs/08-knowledge/knowledge-delivery.conf が
#   `mode=batch` のとき、知見は知見専用ブランチ（既定 knowledge/staging）へ書く。target（probe も先に
#   同じ処理）は起点へ detached で移って記録を残し、push は `HEAD:<staging>` へ送って元のブランチへ
#   戻る。マージごとの push / pr はこの設定のとき止まる。flush は staging を merge commit で base へ
#   取り込む（--pr は knowledge/flush-<日時> から PR）。本体は lib/finish-knowledge-batch-functions.sh。
#
# toolkit-ledger: ツールキット自体の観測を、書き込める人だけが開発元の台帳へ記録するための置き場
#   （使い捨てクローン）を開く・片付ける。open は TOOLKIT_LEDGER=toolkit（TOOLKIT_LEDGER_ROOT を cwd にして
#   knowledge-commit を実行する）/ self（作業中のリポジトリが開発元）/ local（TOOLKIT_LEDGER_REASON の理由で
#   従来どおり作業中のリポジトリの台帳へ）のどれかを出して rc 0。close は送信済みのクローンを消し、
#   未送信の記録が残る回は消さずに rc 1（--discard で捨てる）。前提崩れは 2。
#   本体は lib/finish-toolkit-ledger.sh（ADR-105）。
#
# 終了コード（cleanup / knowledge-commit）:
#   委譲先の終了コードをそのまま返す。cleanup の委譲前の前提崩れ（PR 不在 / gh 不通 / 委譲先の
#   不在）は 1（委譲先の PARTIAL = 2 と重ねない）。knowledge-commit の前提崩れは 2。
#   knowledge-commit push は 0 成功 / 1 拒否（non-fast-forward・保護以外の拒否・未到達）/
#   2 送信範囲が knowledge コミット単独でない（`KNOWLEDGE_PUSH=scope-mismatch`。無関係な未 push
#   コミットを一緒に送らない）/ 3 保護済み（事前判定で push 未実行）または保護ルールによる拒否。pr も送信範囲が単独でなければ 2
#   （`KNOWLEDGE_PR=scope-mismatch`。ブランチを作らず push しない）。pr は default 開始時の復帰が
#   失敗した回を 1 にし、残存 ref と復帰手順を出す。
#
# 実装上の制約: macOS 標準の bash 3.2 で動くこと（連想配列・readarray を使わない）。
# 抽出に grep を使わない（別実装ではエラーでも 1 を返し `rc<=1 なら正常` が fail-open へ反転する）。
# awk は不一致でも 0 を返すので rc!=0 が本物の失敗だけを意味する。

set -uo pipefail

# ff-dev-toolkit-script-root-guard:start
# plugin root 固定ガード（script 側）。同じ停止を skill 本文の契約節も述べているが、
# ホストが実行部だけを解決済み絶対 path として注入し契約節が本文から落ちた経路では、
# 散文のガードはちょうどそのとき手元に無い（防御が守ろうとしている失敗と、防御が
# 失われる条件が同じ）。実行部と同じファイルへ置くことで、契約を読んでいない consumer
# でも止まる。**候補は探しに行かない** — cache / marketplace / 旧インストール領域の
# 走査も version 名の並べ替えによる選び直しもしない。それが本ガードの防ごうとしている
# 失敗そのもので、探索を足すと防御が防御対象を踏む。渡された handoff を canonical 化
# して自分の実体位置と比べるだけにする。handoff が 1 つも無い直接起動（端末・テスト・
# CI の pin 実行）は止めない — 比較対象が無い状態を不一致とみなすと、正規の直接起動が
# 全部止まる。
#
# 到達性は呼び出し側とセットで成り立つ。host は plugin root を Bash tool の環境へ
# export せず、実行部テキストへ解決済みの値を差し込むだけなので、handoff を運ぶのが
# skill 本文の resolver だけだと「本文が落ちた」ちょうどそのときに handoff も消え、
# ガードは比較対象なしで素通しになる。そこで固定 root 経由の実行部は
# `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/<名>"`
# の形にして handoff を**同じ 1 行へ**載せる。実行するスクリプトの path だけを別領域へ
# 書き換える事故は、この 1 行の中の不一致として検出できる。
#
# 判定不能は素通しではなく停止に倒す（fail-closed）。更新中の部分的な消失では、
# 判定材料（別 plugin かどうかを言う manifest）そのものが壊れた領域の内側にある。
#
# 外部コマンドを使わない。PATH が壊れた環境はこのガードが最後の砦になる場面そのもので、
# dirname / grep / sed に依存すると「自分の位置を判定できないまま素通し」になる。
# その代わり builtin 側の環境依存を自分で閉じる: path の canonical 化はすべて
# `CDPATH= cd -P --` で行う。`cd` は CDPATH が効くと**別のdirectoryへ移動したうえで
# 移動先を stdout へ出す**ので、export された CDPATH に同名の subdirectory があると
# 相対起動（`bash scripts/<名>`）で自分の位置を取り違え、コマンド置換も 2 行になる。
# 「止めない」と明文で約束している端末・テスト・CI の直接起動が、正規の handoff 付き
# でも止まっていた。各 script の複製は byte 一致で、tests/plugin-root-contract が固定する。
ff_script_root_guard_manifest_field() { # <plugin.json> <キー> → 値をstdoutへ / 読めなければ非0
  # JSON を「文字列の外 / 中」に分けて走査し、**root object 直下（ネスト深さ 1）のキー**
  # だけを返す。行単位に最初の `"<キー>"` を拾う形だと、`author` のような入れ子 object が
  # top-level の `name` より前にある manifest で `author.name` を掴み、別 plugin と誤読して
  # 照合ごと飛ばす（= fail-open）。同じ判定を docs-template の resolver fence の awk も
  # 「`{` 直後の name marker」として要求しており、厳しさを揃える。fence と違って version も
  # 読むので「最初のキー」ではなく「深さ 1 のキー」に寄せる。
  local file="$1" key="$2" line="" rest="" seg="" tmp="" acc=""
  local depth=0 instr=0 expect=0 last="" bs=0
  # symlink・非通常ファイル・読めないものは「確認できない」に倒す（除外の根拠にしない）。
  [ -f "$file" ] && [ ! -L "$file" ] && [ -r "$file" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    rest="$line"
    while [ -n "$rest" ]; do
      if [ "$instr" -eq 1 ]; then
        case "$rest" in
          *'"'*) seg="${rest%%'"'*}"; rest="${rest#*'"'}" ;;
          *) acc="${acc}${rest}"; rest=""; continue ;;
        esac
        # 直前が奇数個の backslash なら、その `"` は escape されていて文字列は続く。
        tmp="$seg"; bs=0
        while [ "${tmp%\\}" != "$tmp" ]; do bs=$((bs + 1)); tmp="${tmp%\\}"; done
        acc="${acc}${seg}"
        if [ $((bs % 2)) -eq 1 ]; then acc="${acc}\""; continue; fi
        instr=0
        if [ "$expect" -eq 1 ]; then printf '%s' "$acc"; return 0; fi
        last="$acc"; acc=""
        continue
      fi
      case "$rest" in
        *'"'*) seg="${rest%%'"'*}"; rest="${rest#*'"'}"; instr=1; acc="" ;;
        *) seg="$rest"; rest="" ;;
      esac
      # 深さは文字列の外に出た構造文字だけで数える（値の中の括弧に釣られない）。
      tmp="$seg"
      while [ "${tmp#*'{'}" != "$tmp" ]; do depth=$((depth + 1)); tmp="${tmp#*'{'}"; done
      tmp="$seg"
      while [ "${tmp#*'['}" != "$tmp" ]; do depth=$((depth + 1)); tmp="${tmp#*'['}"; done
      tmp="$seg"
      while [ "${tmp#*'}'}" != "$tmp" ]; do depth=$((depth - 1)); tmp="${tmp#*'}'}"; done
      tmp="$seg"
      while [ "${tmp#*']'}" != "$tmp" ]; do depth=$((depth - 1)); tmp="${tmp#*']'}"; done
      case "$seg" in
        *:*) if [ "$depth" -eq 1 ] && [ -n "$last" ] && [ "$last" = "$key" ]; then expect=1; fi ;;
      esac
      # 値が object / array なら、次に閉じる文字列はその中身であって値ではない。
      case "$seg" in
        *'{'*|*'['*|*,*) expect=0 ;;
      esac
      last=""
    done
  done < "$file"
  return 1
}
ff_assert_script_plugin_root() {
  local self="${1:-}" dir="" root="" var="" value="" canonical="" used="" skipped="" other="" version="" quiet=0
  [ -n "$self" ] || { echo "❌ 起動したスクリプトの実体位置を取得できません" >&2; return 1; }
  case "$self" in */*) dir="${self%/*}" ;; *) dir="." ;; esac
  dir="$(CDPATH= cd -P -- "$dir" 2>/dev/null && pwd -P)" || dir=""
  [ -n "$dir" ] || { echo "❌ 起動したスクリプトのdirectoryを解決できません: ${self}" >&2; return 1; }
  root="$(CDPATH= cd -P -- "${dir}/.." 2>/dev/null && pwd -P)" || root=""
  [ -n "$root" ] || { echo "❌ 自分のplugin rootを解決できません: ${dir}" >&2; return 1; }
  self="${dir}/${self##*/}"
  # スクリプト自身がsymlinkなら止める。親directoryしかcanonical化しないと、期待root内の
  # symlinkから別checkoutの実体を実行でき、「実体位置とhandoffの照合」の前提が崩れる。
  if [ -L "$self" ]; then
    {
      echo "❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（起動したスクリプトがsymlinkです）"
      echo "   起動したスクリプト: ${self}"
      echo "   symlinkは期待rootの内側から別領域の実体を指せるため、実体位置の照合が成立しません。"
      echo "   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。"
      echo "   cacheや別checkoutを探さず、実体のパスで起動してください。"
    } >&2
    return 1
  fi
  for var in FF_DEV_TOOLKIT_ROOT CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT; do
    eval "value=\${${var}:-}"
    [ -n "$value" ] || continue
    canonical="$(CDPATH= cd -P -- "$value" 2>/dev/null && pwd -P)" || canonical=""
    # 正規形は plugin root だが、scripts/ を直接指す綴りも正規に受理されている
    # （templates/codex-review.sh の canonical_toolkit_root が両方を受ける）。同じ実体を
    # 指している限り一致として扱う。
    if [ -n "$canonical" ] && { [ "$canonical" = "$root" ] || [ "$canonical" = "$dir" ]; }; then
      [ -n "$used" ] || used="$var"
      continue
    fi
    # 実在する別 plugin の root は我々への handoff ではない（別 plugin 経由の正規呼び出し
    # まで殺さない）。ただし除外できるのは「manifestが通常ファイルとして読めて、名前が別だと
    # 確認できた」ときだけにする。消えているroot も、読めないmanifest も、誰のものか判定
    # できない点は同じ。
    other=""
    if [ -n "$canonical" ]; then
      other="$(ff_script_root_guard_manifest_field "${canonical}/.claude-plugin/plugin.json" name)" || other=""
    fi
    if [ -n "$other" ] && [ "$other" != "ff-dev-toolkit" ]; then
      skipped="${skipped:+${skipped} }${var}=別plugin(${other})"
      continue
    fi
    {
      echo "❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（plugin rootが固定値と一致しません）"
      echo "   起動したスクリプト: ${self}"
      echo "   このスクリプトのplugin root: ${root}"
      echo "   hostが渡したroot（${var}）: ${value}"
      if [ -z "$canonical" ]; then
        echo "   不一致の内容: 指しているdirectoryが実在しません（plugin rootが消えています）"
      elif [ -z "$other" ]; then
        echo "   不一致の内容: 指す先のplugin manifestを読めず、誰のrootか判定できません（判定不能は停止に倒します）"
      else
        echo "   不一致の内容: このスクリプトは別のインストール領域の実体です"
      fi
      echo "   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。"
      echo "   cacheや別checkoutを探さず、pluginを再導入してからskillを呼び直してください。"
    } >&2
    return 1
  done
  # provenance（実体 path と version の 1 行）は「想定外の場所から起動された」ことを
  # agent にもログを読む人にも見せて診断コストを下げる。照合を飛ばした handoff も理由付きで
  # 出す — 渡っていた事実を「なし・直接起動」と報告すると、診断価値を損ない事実とも食い違う。
  # 出力そのものが契約になっている script（成功時は無出力・stderr を混ぜない等）では情報行が
  # 契約違反になるので、その basename だけを**この block 内の allowlist**で抑止する。
  # 外から env で抑止できる形にすると allowlist が実効的な制約にならないので、環境変数では
  # 抑止できない。抑止できるのは provenance だけで、停止の判定と案内は抑止できない。
  case "${self##*/}" in
    check-merge-freshness.sh|check-plugin-versions.sh) quiet=1 ;;
  esac
  if [ "$quiet" -ne 1 ]; then
    version="$(ff_script_root_guard_manifest_field "${root}/.claude-plugin/plugin.json" version)" || version=""
    echo "ℹ️  ff-dev-toolkit ${version:-version不明} — 実行実体: ${self}（handoff: ${used:-なし・直接起動}${skipped:+ / 照合対象外: ${skipped}}）" >&2
  fi
  return 0
}
ff_assert_script_plugin_root "${BASH_SOURCE[0]}" || exit 2
# ff-dev-toolkit-script-root-guard:end

# gh の JSON と子プロセスの機械出力へ ANSI を混ぜない。NO_COLOR は保持する。
# このプロセスでだけ外すので、呼び出し元の色設定は変えない。
unset FORCE_COLOR CLICOLOR_FORCE CLICOLOR

usage() {
  cat >&2 <<'USAGE'
Usage: finish.sh precheck <PR番号> [--subject <件名> --body <本文>] [--gate-record <記録のパス>] [--merge-method squash|merge] [--ack-unchecked <owner/repo#N>] [--ack-post-merge <owner/repo#N> --ack-post-merge-reason <理由>]
       finish.sh security-record --body-file <パス> [--base <ref>]
       finish.sh clean-gate [--worktree-root <DIR>] [--gate-record <絶対パス>] [--pr <PR番号>] [--gate-cmd <コマンド>] [-- <ゲート引数...>]
       finish.sh cleanup [--dry-run] [--detach-base-worktree] [--verbose] <PR番号>
       finish.sh cleanup --sweep [--dry-run | --apply] [--fetch] [--base <ブランチ>] [--prune-worktrees] [--remove-worktrees] [--recovery-log <パス>] [--verbose]
       finish.sh knowledge-commit add [--claim <文書>] [--ace-playbook <PLAYBOOK>] [--pr <PR番号> | --issue <Issue番号>] --source ace|obs --id <ID> --summary <要約> [--category <c>] [--type <t>] -- <path>...
       finish.sh knowledge-commit commit [--pr <PR番号> | --issue <Issue番号>] [--type <t>] [--force]
       finish.sh knowledge-commit status | discard | probe | push
       finish.sh knowledge-commit pr --branch <名> --title <件名> [--body <本文>]
       finish.sh knowledge-commit target
       finish.sh knowledge-commit flush [--type <t>] [--pr | --branch knowledge/flush-<名>] [--dry-run]
       finish.sh toolkit-ledger open | close [--discard] <ROOT>
File input: precheck / cleanup / knowledge-commit accept --github-input <absolute index.json>
USAGE
  exit 2
}

# 判定不能・前提崩れ: 何を判定できなかったかを名指しし、復帰手段を添えて止める。rc は 2
# （cleanup だけは委譲先の PARTIAL = 2 と重ねないため DIE_ENV_RC=1 にする）
DIE_ENV_RC=2
die_env() { # <名指し> <復帰手段>
  {
    echo "✗ 判定不能: $1"
    echo "  復帰: $2"
  } >&2
  exit "$DIE_ENV_RC"
}
# 止める判定（検査は成立し、結果がマージを許さない）
die_stop() { # <理由> <次の一手>
  {
    echo "✗ 止める: $1"
    echo "  次の一手: $2"
  } >&2
  exit 1
}

self_dir="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || die_env "script の配置を解決できません" "実体のパスで起動し直す"
plugin_root="$(CDPATH='' cd -P -- "$self_dir/.." && pwd -P)" || die_env "plugin root を解決できません" "実体のパスで起動し直す"

need_cmd() { # <コマンド> <復帰手段>
  command -v "$1" >/dev/null 2>&1 || die_env "$1 が見つかりません（PATH: ${PATH}）" "$2"
}
need_repo() {
  repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || die_env "git リポジトリの外です（cwd: ${PWD}）" "対象リポジトリの作業ツリーへ移動して再実行する"
  repo_root="$(CDPATH='' cd -P -- "$repo_root" && pwd -P)" || die_env "リポジトリルートを解決できません" "作業ツリーの実体パスで再実行する"
}
need_bundled() { # <scripts/ からの相対パス>
  [[ -f "$plugin_root/scripts/$1" && ! -L "$plugin_root/scripts/$1" ]] \
    || die_env "同梱 script が無いか symlink です: ${plugin_root}/scripts/$1" "ff-dev-toolkit を再導入してから skill を呼び直す（cache や別 checkout を探さない）"
}
# 同梱スクリプトを exec する直前に、shebang 行だけを読む。検査を別ファイルへ委譲しない
# （委譲先自身が CRLF だと、止める前に壊れる）。対象は起動せず、ファイルも書き換えない。
# 呼び出しは現在のシェルに置く（パイプラインやコマンド置換の中だと exit が親に届かない）。
# knowledge-commit.sh の同名関数と本文を揃える。
assert_bundled_shebang_lf() {
  local target="${1:-}" shown="${1:-}" shebang_line=""
  if [ -z "$shown" ]; then
    shown="（パスが無い）"
  fi
  if [ -z "$target" ] || [ ! -f "$target" ] || [ ! -r "$target" ]; then
    printf '%s\n' "check-shebang-cr: ${shown} を読めません。shebang 行の検査が成立しません" >&2
    exit 2
  fi
  IFS= read -r shebang_line <"$target" || true
  case "$shebang_line" in
    *$'\r'*)
      printf '%s\n' "check-shebang-cr: ${target} の shebang 行に CR があります。index から LF で checkout し直すか、autocrlf の効かない worktree で実行してください" >&2
      exit 2
      ;;
  esac
}
is_pr_number() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; return 0; }

# gh の失敗を「PR 不在」と「gh 不通（認証・通信・その他）」へ分けて名指しする
gh_pr_view_or_die() { # <PR番号> <--json フィールド> → stdout に JSON
  local pr="$1" fields="$2" out err rc
  if [[ -n "${github_input:-}" ]]; then
    local op=finish.precheck.pr phase="${3:-initial}" raw="$github_tmp/pr-$pr-${3:-initial}.json"
    [[ "$fields" != state ]] || op=finish.cleanup.state
    jq -n --arg repository "$github_repository" --argjson pr "$pr" '{repository:$repository,pr:$pr}' >"$github_tmp/scope.json" || exit 2
    github_file_read "$github_input" "$op" "$github_tmp/scope.json" "$phase" "$github_tmp/position.json" >"$raw" || exit 2
    if [[ "$fields" == state ]]; then
      finish_file_require "$raw" "$op" '.state | type == "string" and length > 0' state || exit 2
    else
      finish_file_pr "$raw" "$pr" || exit 2
    fi
    cat "$raw"; return $?
  fi
  err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
  out="$(gh pr view "$pr" --json "$fields" 2>"$err")"; rc=$?
  if [[ "$rc" -ne 0 ]]; then
    local text rest_err rest_text
    text="$(cat "$err")"; rm -f "$err"
    if ff_gh_is_graphql_unavailable "$text"; then
      if [[ "$fields" == state ]]; then
        rest_err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
        if out="$(ff_gh_rest_pr_view "$pr" "" "$PWD" "$rest_err")"; then
          rm -f "$rest_err"
          printf '%s' "$out"
          return 0
        fi
        rest_text="$(cat "$rest_err" 2>/dev/null || true)"; rm -f "$rest_err"
        die_env "PR #${pr} の取得で GraphQL が利用できず、REST API フォールバックも失敗しました（REST: ${rest_text:-不明} / GraphQL: ${text}）" "$(ff_gh_github_input_hint cleanup)"
      fi
      if [[ "${3:-}" == initial ]] && ccr_rest_repository >/dev/null; then
        ccr_rest_read precheck "$(ccr_rest_repository)" "$pr" \
          || die_env "REST で PR #${pr} の precheck に必要な情報を取得できません" "$(ff_gh_github_input_hint precheck)"
        return
      fi
      die_env "gh で PR #${pr} を読めません（GraphQL 利用不可: ${text}）" "$(ff_gh_github_input_hint precheck)"
    fi
    case "$text" in
      *"Unknown JSON field"*)
        # 古い gh が field を知らない回は、どの実行ファイルが答えたかを出す（WSL の PATH 上の古い
        # gh を、利用者が別の gh と取り違えないため。Issue `#2212` / OBS-376）
        local gh_path gh_ver
        gh_path="$(command -v gh 2>/dev/null)" || gh_path=""
        gh_ver="$(gh --version 2>&1 | head -n 1)" || gh_ver=""
        die_env "gh が PR #${pr} の JSON field を知りません（gh: ${text}）。使った gh: ${gh_path:-パスを解決できません}（gh --version: ${gh_ver:-版を読めません}）" "この gh を JSON field に対応する新しい版へ替えるか、新しい版の gh が git を読める作業ツリーで再実行する。実際に選ばれる gh は type -a gh で確かめる（WSL の bash は gh.exe を gh として選ばない）" ;;
      *"Could not resolve to a PullRequest"*|*"no pull requests found"*|*"not found"*|*"Not Found"*)
        die_env "PR #${pr} が見つかりません（gh: ${text})" "番号を確かめて再実行する（PR 番号省略時は現在のブランチの PR を対象にする skill 側の検出を使う）" ;;
      *)
        die_env "gh で PR #${pr} を読めません（gh 不通: ${text})" "gh auth status で認証を確かめ、ネットワーク・GH_HOST を確認してから再実行する" ;;
    esac
  fi
  rm -f "$err"
  printf '%s' "$out"
}

# 単引用で包み、内側の単引用だけを '\'' へ逃がす（バイト透過なので日本語が壊れない）。
# printf '%q' は使わない — 現在のロケールで文字境界を解釈するため、非 UTF-8 ロケール
# （コンソール codepage 932 / LC_ALL=C）では日本語が生バイトと $'\NNN' の混在になり、
# 出力全体が不正な UTF-8 になる（実測）。末尾の X は $(...) が落とす末尾改行の保全用。
# sed が使えない環境（PATH 破損など）では `|| return 1` で失敗を伝播する。これが無いと
# 空の '' を返して rc=0 で成功し、件名・本文を失った merge コマンドを黙って出す（実測）。
# shellcheck source=lib/merge-message.sh
. "$self_dir/lib/merge-message.sh" || { echo "merge-message helper を読めません" >&2; exit 2; }
# 復旧コマンドの案内（ブランチ名・refspec）は ff_shell_argv で 1 語ずつ引用してから出す
# shellcheck source=lib/shell-quote.sh
. "$self_dir/lib/shell-quote.sh" || { echo "shell-quote helper を読めません" >&2; exit 2; }
# GraphQL 403 時の REST API フォールバックと --github-input 案内
# shellcheck source=lib/gh-rest-fallback.sh
. "$self_dir/lib/gh-rest-fallback.sh" || { echo "gh-rest-fallback helper を読めません" >&2; exit 2; }

ccr_rest_repository() {
  [[ -z "${GH_REPO:-}" && ( -z "${GH_HOST:-}" || "$GH_HOST" == github.com ) ]] || return 1
  ff_gh_resolve_repo "" "$PWD" || return 1
  [[ -z "$_ff_gh_resolved_host" || "$_ff_gh_resolved_host" == github.com ]] || return 1
  printf '%s\n' "$_ff_gh_resolved_repo"
}

ccr_rest_read() {
  need_cmd python3 "Claude Code クラウドの REST 照合には Python 3 が必要です"
  need_bundled lib/ccr-precheck.py
  PYTHONUTF8=1 python3 "$self_dir/lib/ccr-precheck.py" "$@"
}
ccr_precheck_threads() {
  local report total unresolved
  if ! report="$(ccr_rest_read threads "$1" "$2")"; then
    echo "REVIEW_THREADS_SOURCE=unavailable"
    die_env "CCR REST でレビュースレッドを確認できません" "クラウドセッションから対象リポジトリを読めるか確かめる。取得できなければ GraphQL が使える環境へ引き継ぐ"
  fi
  total="$(jq -er '.total' <<<"$report")" || exit 2
  unresolved="$(jq -er '.unresolved' <<<"$report")" || exit 2
  [[ "${3:-}" == initial && "$unresolved" == 0 ]] && return 0
  printf 'REVIEW_THREADS_SOURCE=ccr-rest\nREVIEW_THREADS=%s\nREVIEW_THREADS_UNRESOLVED=%s\n' "$total" "$unresolved"
  if [[ "$unresolved" != 0 ]]; then
    echo "PRECHECK=blocked"
    die_stop "未解決のレビュースレッドが ${unresolved} 件あります" "すべてのスレッドを確認・解決して precheck を再実行する"
  fi
}

q() { ff_merge_quote "$@"; }

# Explicit file acquisition is separate from the unchanged gh calls below.
github_input=""; github_tmp=""; github_repository=""
finish_file_init() {
  [[ -n "$github_input" ]] || return 0
  need_bundled lib/abs-path.sh
  assert_bundled_shebang_lf "$self_dir/lib/abs-path.sh"
  need_bundled lib/github-input.sh
  assert_bundled_shebang_lf "$self_dir/lib/github-input.sh"
  # shellcheck source=lib/github-input.sh
  . "$self_dir/lib/github-input.sh" || exit 2
  github_input_is_absolute "$github_input" || { _github_input_error index '--github-input must be absolute'; exit 2; }
  if [[ "${1:-required}" == optional ]]; then
    github_repository="$(_github_input_repository 2>/dev/null)" || github_repository=""
  else
    github_repository="$(_github_input_repository)" || exit 2
  fi
  github_tmp="$(mktemp -d)" || exit 2
  trap 'rm -rf "$github_tmp"' EXIT
  printf '{}\n' >"$github_tmp/position.json"
}
finish_file_require() { # raw / operation / predicate / field
  if ! jq -e "$3" "$1" >/dev/null; then
    _github_input_error "$2" "required field/page: $4"; return 2
  fi
}
finish_file_pr() {
  local raw="$1" pr="$2" field
  for field in number state isDraft headRefName headRefOid baseRefName title body closingIssuesReferences commits statusCheckRollup additions deletions files isCrossRepository; do
    finish_file_require "$raw" finish.precheck.pr "has(\"$field\")" "$field" || return 2
  done
  finish_file_require "$raw" finish.precheck.pr ".number == $pr" number || return 2
  for field in state headRefName headRefOid baseRefName title body; do
    finish_file_require "$raw" finish.precheck.pr ".$field | type == \"string\"" "$field" || return 2
  done
  for field in state headRefName baseRefName; do
    finish_file_require "$raw" finish.precheck.pr ".$field | length > 0" "$field" || return 2
  done
  finish_file_require "$raw" finish.precheck.pr '.headRefOid | test("^[0-9a-fA-F]{40}$")' headRefOid || return 2
  finish_file_require "$raw" finish.precheck.pr '(.isDraft | type == "boolean") and (.isCrossRepository | type == "boolean")' isDraft/isCrossRepository || return 2
  finish_file_require "$raw" finish.precheck.pr '(.closingIssuesReferences | type == "array") and all(.closingIssuesReferences[]; .url | type == "string")' closingIssuesReferences || return 2
  finish_file_require "$raw" finish.precheck.pr '(.commits | type == "array") and all(.commits[]; (.oid | type == "string") and (.messageHeadline | type == "string") and (.messageBody | type == "string"))' commits || return 2
  finish_file_require "$raw" finish.precheck.pr '(.files | type == "array") and all(.files[]; .path | type == "string")' files || return 2
  finish_file_require "$raw" finish.precheck.pr '(.statusCheckRollup | type == "array") and (.additions | type == "number") and (.deletions | type == "number")' statusCheckRollup/additions/deletions || return 2
}

# PR の判定に使うフィールドだけを正規化した 1 行 JSON（初回と読み直しの比較用）。checks は待機で
# 結果が変わるので「有無」だけを載せる。
pr_snapshot() { # stdin: gh pr view の JSON → stdout: 正規化した JSON
  jq -cS '{
    state, isDraft, headRefName, headRefOid, baseRefName, baseRefOid, isCrossRepository, title, body, additions, deletions,
    closing: ([(.closingIssuesReferences // [])[].url] | sort),
    commits: [(.commits // [])[] | {oid, messageHeadline, messageBody}],
    files: ([(.files // [])[].path] | sort),
    has_checks: ((.statusCheckRollup // []) != [])
  }'
}

# ── cleanup ────────────────────────────────────────────────────────────────────
cmd_cleanup() {
  local dry=() detach_base=() PR_NUMBER="" verbose=0 sweep_mode=0 sweep_args=() arg=""
  # 委譲前の前提崩れ（未実行）を委譲先の PARTIAL（一部実行済み。rc 2）と重ねない
  DIE_ENV_RC=1
  for arg in ${1+"$@"}; do
    if [[ "$arg" == "--sweep" ]]; then
      sweep_mode=1
      break
    fi
  done
  if [[ "$sweep_mode" -eq 1 ]]; then
    local sweep_help=0
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --sweep) shift ;;
        --verbose) verbose=1; shift ;;
        --help|-h) sweep_help=1; shift ;;
        --base|--recovery-log|--github-input)
          if [[ $# -lt 2 ]]; then
            sweep_args+=("$1")
            shift
          else
            sweep_args+=("$1" "$2")
            shift 2
          fi
          ;;
        *) sweep_args+=("$1"); shift ;;
      esac
    done
    need_bundled sweep-merged-branches.sh
    if [[ "$sweep_help" -eq 1 ]]; then
      assert_bundled_shebang_lf "${plugin_root}/scripts/sweep-merged-branches.sh"
      FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${plugin_root}/scripts/sweep-merged-branches.sh" --help
      return $?
    fi
    need_repo
    local state_dir=""
    if [[ -n ${FF_DEV_TOOLKIT_STATE_DIR:-} ]]; then
      state_dir="${FF_DEV_TOOLKIT_STATE_DIR}"
    elif [[ -n ${HOME:-} ]]; then
      state_dir="${HOME}/.config/ff-dev-toolkit"
    else
      state_dir="${TMPDIR:-/tmp}/ff-dev-toolkit"
    fi
    local log_dir="${state_dir}/logs" log_phys="" log_file=""
    if ! mkdir -p -- "$log_dir"; then
      die_env "cleanup --sweep のログディレクトリを作成できません: ${log_dir}" "FF_DEV_TOOLKIT_STATE_DIR を書ける場所へ向けて再実行する"
    fi
    log_phys="$(CDPATH='' cd -P -- "$log_dir" && pwd -P)" || die_env "cleanup --sweep のログディレクトリを解決できません: ${log_dir}" "FF_DEV_TOOLKIT_STATE_DIR を実在するディレクトリへ向けて再実行する"
    case "$log_phys" in
      "$repo_root"|"$repo_root"/*)
        die_env "cleanup --sweep のログがリポジトリ内です: ${log_phys}" "FF_DEV_TOOLKIT_STATE_DIR をリポジトリの外へ向けて再実行する"
        ;;
    esac
    log_file="$(mktemp "${log_phys}/finish-cleanup-sweep.XXXXXX")" || die_env "cleanup --sweep のログファイルを作成できません: ${log_phys}" "FF_DEV_TOOLKIT_STATE_DIR を書ける場所へ向けて再実行する"
    assert_bundled_shebang_lf "${plugin_root}/scripts/sweep-merged-branches.sh"
    local rc=0
    FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${plugin_root}/scripts/sweep-merged-branches.sh" ${sweep_args[@]+"${sweep_args[@]}"} >"$log_file" 2>&1 || rc=$?
    local summary_file="${log_file}.summary" show_full=0
    if [[ "$verbose" -eq 1 || "$rc" -ne 0 ]]; then
      show_full=1
    elif ! awk 'index($0, "## ローカルブランチ・worktree 棚卸し結果") == 1 { found = 1 } found { print } END { exit found ? 0 : 1 }' "$log_file" >"$summary_file"; then
      show_full=1
    fi
    if [[ "$show_full" -eq 1 ]]; then
      cat "$log_file"
    else
      cat "$summary_file"
    fi
    rm -f -- "$summary_file"
    echo "CLEANUP_LOG=${log_file}"
    echo "CLEANUP_RC=${rc}"
    return "$rc"
  fi
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) dry=(--dry-run); shift ;;
      --detach-base-worktree) detach_base=(--detach-base-worktree); shift ;;
      --verbose) verbose=1; shift ;;
      --github-input) [[ $# -ge 2 && -n "$2" ]] || usage; github_input="$2"; shift 2 ;;
      -h|--help) usage ;;
      -*) echo "✗ 不明な引数: $1" >&2; usage ;;
      *) [[ -z "$PR_NUMBER" ]] || usage; PR_NUMBER="$1"; shift ;;
    esac
  done
  is_pr_number "$PR_NUMBER" || die_env "PR 番号が数字ではありません: ${PR_NUMBER:-（空）}" "finish.sh cleanup <マージ済み PR 番号> の形で渡す"
  [[ -n "$github_input" ]] || need_cmd gh "gh をインストールして gh auth login を済ませる"
  need_cmd jq "jq をインストールする"
  need_repo
  finish_file_init
  need_bundled merge-cleanup.sh
  local pr_json pr_state
  pr_json="$(gh_pr_view_or_die "$PR_NUMBER" state cleanup-state)" || exit $?
  pr_state="$(printf '%s' "$pr_json" | jq -r '.state // ""')"
  echo "CLEANUP_PR=${PR_NUMBER}"
  echo "CLEANUP_PR_STATE=${pr_state}"
  # 全文は作業ツリーの外へ残す。置けないまま委譲すると、失敗の本文がどこにも残らない。
  # set -u でも HOME 未設定を unbound にしない。既定は XDG。HOME も無い最小環境は TMPDIR。
  local state_dir=""
  if [[ -n ${FF_DEV_TOOLKIT_STATE_DIR:-} ]]; then
    state_dir="${FF_DEV_TOOLKIT_STATE_DIR}"
  elif [[ -n ${HOME:-} ]]; then
    state_dir="${HOME}/.config/ff-dev-toolkit"
  else
    state_dir="${TMPDIR:-/tmp}/ff-dev-toolkit"
  fi
  local log_dir="${state_dir}/logs" log_phys="" log_file=""
  if ! mkdir -p -- "$log_dir"; then
    die_env "cleanup のログディレクトリを作成できません: ${log_dir}" "FF_DEV_TOOLKIT_STATE_DIR を書ける場所へ向けて再実行する"
  fi
  log_phys="$(CDPATH='' cd -P -- "$log_dir" && pwd -P)" || die_env "cleanup のログディレクトリを解決できません: ${log_dir}" "FF_DEV_TOOLKIT_STATE_DIR を実在するディレクトリへ向けて再実行する"
  case "$log_phys" in
    "$repo_root"|"$repo_root"/*)
      die_env "cleanup のログがリポジトリ内です: ${log_phys}" "FF_DEV_TOOLKIT_STATE_DIR をリポジトリの外へ向けて再実行する"
      ;;
  esac
  log_file="$(mktemp "${log_phys}/finish-cleanup.XXXXXX")" || die_env "cleanup のログファイルを作成できません: ${log_phys}" "FF_DEV_TOOLKIT_STATE_DIR を書ける場所へ向けて再実行する"
  # MERGED でない PR は委譲先が破壊的処理の前に中断する（番号の打ち間違い対策。判定は 1 箇所に置く）
  assert_bundled_shebang_lf "${plugin_root}/scripts/merge-cleanup.sh"
  local file_args=() rc=0
  [[ -z "$github_input" ]] || file_args=(--github-input "$github_input")
  FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${plugin_root}/scripts/merge-cleanup.sh" ${dry[@]+"${dry[@]}"} ${detach_base[@]+"${detach_base[@]}"} ${file_args[@]+"${file_args[@]}"} "$PR_NUMBER" >"$log_file" 2>&1 || rc=$?
  # 成功時だけ要約する。失敗の回と、要約が見出しより前の警告を参照する回は全文を出す。
  local summary_file="${log_file}.summary" show_full=0
  if [[ "$verbose" -eq 1 || "$rc" -ne 0 ]]; then
    show_full=1
  elif ! awk 'index($0, "## マージ後 Cleanup 結果") == 1 { found = 1 } found { print } END { exit found ? 0 : 1 }' "$log_file" >"$summary_file"; then
    show_full=1
  elif awk 'index($0, "上の警告") { found = 1 } END { exit found ? 0 : 1 }' "$summary_file"; then
    show_full=1
  fi
  if [[ "$show_full" -eq 1 ]]; then
    cat "$log_file"
  else
    cat "$summary_file"
  fi
  rm -f -- "$summary_file"
  echo "CLEANUP_LOG=${log_file}"
  echo "CLEANUP_RC=${rc}"
  return "$rc"
}


cmd="${1:-}"
[[ -n "$cmd" ]] || usage
shift
case "$cmd" in
  precheck)
    precheck_lib="$plugin_root/scripts/lib/finish-precheck.sh"
    need_bundled lib/finish-precheck.sh
    assert_bundled_shebang_lf "$precheck_lib"
    _finish_precheck_loading=1; _finish_precheck_loaded=0
    # shellcheck source=lib/finish-precheck.sh
    . "$precheck_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    post_merge_lib="$plugin_root/scripts/lib/finish-precheck-post-merge.sh"
    need_bundled lib/finish-precheck-post-merge.sh
    assert_bundled_shebang_lf "$post_merge_lib"
    _finish_precheck_post_merge_loaded=0
    # shellcheck source=lib/finish-precheck-post-merge.sh
    . "$post_merge_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_post_merge_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    security_record_lib="$plugin_root/scripts/lib/finish-precheck-security-record.sh"
    need_bundled lib/finish-precheck-security-record.sh
    assert_bundled_shebang_lf "$security_record_lib"
    _finish_precheck_security_record_loaded=0
    # shellcheck source=lib/finish-precheck-security-record.sh
    . "$security_record_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_security_record_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    cross_model_reprobe_lib="$plugin_root/scripts/lib/finish-precheck-cross-model-reprobe.sh"
    need_bundled lib/finish-precheck-cross-model-reprobe.sh
    assert_bundled_shebang_lf "$cross_model_reprobe_lib"
    _finish_precheck_cross_model_reprobe_loaded=0
    # shellcheck source=lib/finish-precheck-cross-model-reprobe.sh
    . "$cross_model_reprobe_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_cross_model_reprobe_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    other_open_prs_lib="$plugin_root/scripts/lib/finish-precheck-other-open-prs.sh"
    need_bundled lib/finish-precheck-other-open-prs.sh
    assert_bundled_shebang_lf "$other_open_prs_lib"
    _finish_precheck_other_open_prs_loaded=0
    # shellcheck source=lib/finish-precheck-other-open-prs.sh
    . "$other_open_prs_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_other_open_prs_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    effort_check_lib="$plugin_root/scripts/lib/effort-actual-check.sh"
    need_bundled lib/effort-actual-check.sh
    assert_bundled_shebang_lf "$effort_check_lib"
    _ff_effort_actual_check_loaded=0
    # shellcheck source=lib/effort-actual-check.sh
    . "$effort_check_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_ff_effort_actual_check_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    refs_and_head_lib="$plugin_root/scripts/lib/finish-precheck-refs-and-head.sh"
    need_bundled lib/finish-precheck-refs-and-head.sh
    assert_bundled_shebang_lf "$refs_and_head_lib"
    _finish_precheck_refs_and_head_loaded=0
    # shellcheck source=lib/finish-precheck-refs-and-head.sh
    . "$refs_and_head_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_refs_and_head_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    unset _finish_precheck_loading _finish_precheck_loaded _finish_precheck_post_merge_loaded _finish_precheck_security_record_loaded _finish_precheck_cross_model_reprobe_loaded _finish_precheck_other_open_prs_loaded _ff_effort_actual_check_loaded _finish_precheck_refs_and_head_loaded
    cmd_precheck "$@" ;;
  security-record)
    precheck_lib="$plugin_root/scripts/lib/finish-precheck.sh"
    need_bundled lib/finish-precheck.sh
    assert_bundled_shebang_lf "$precheck_lib"
    _finish_precheck_loading=1; _finish_precheck_loaded=0
    # shellcheck source=lib/finish-precheck.sh
    . "$precheck_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    security_record_lib="$plugin_root/scripts/lib/finish-precheck-security-record.sh"
    need_bundled lib/finish-precheck-security-record.sh
    assert_bundled_shebang_lf "$security_record_lib"
    _finish_precheck_security_record_loaded=0
    # shellcheck source=lib/finish-precheck-security-record.sh
    . "$security_record_lib" || die_env "precheck 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_precheck_security_record_loaded" == "1" ]] || die_env "precheck 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    unset _finish_precheck_loading _finish_precheck_loaded _finish_precheck_security_record_loaded
    cmd_security_record "$@" ;;
  cleanup) cmd_cleanup "$@" ;;
  clean-gate)
    need_bundled lib/abs-path.sh
    assert_bundled_shebang_lf "$plugin_root/scripts/lib/abs-path.sh"
    # shellcheck source=lib/abs-path.sh
    . "$plugin_root/scripts/lib/abs-path.sh" || die_env "abs-path helper を読めません" "ff-dev-toolkit を再導入してから呼び直す"
    need_bundled lib/wsl-notice.sh
    assert_bundled_shebang_lf "$plugin_root/scripts/lib/wsl-notice.sh"
    # shellcheck source=lib/wsl-notice.sh
    . "$plugin_root/scripts/lib/wsl-notice.sh" || die_env "wsl-notice helper を読めません" "ff-dev-toolkit を再導入してから呼び直す"
    cg_lib="$plugin_root/scripts/lib/finish-clean-gate.sh"
    need_bundled lib/finish-clean-gate.sh
    assert_bundled_shebang_lf "$cg_lib"
    _finish_clean_gate_loading=1; _finish_clean_gate_loaded=0
    # shellcheck source=lib/finish-clean-gate.sh
    . "$cg_lib" || die_env "clean-gate 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから呼び直す"
    [[ "$_finish_clean_gate_loaded" == "1" ]] || die_env "clean-gate 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから呼び直す"
    unset _finish_clean_gate_loading _finish_clean_gate_loaded
    cmd_clean_gate "$@" ;;
  knowledge-commit)
    kc_lib="$plugin_root/scripts/lib/finish-knowledge-commit-functions.sh"
    need_bundled lib/finish-knowledge-commit-functions.sh
    assert_bundled_shebang_lf "$kc_lib"
    kc_dir="$(CDPATH='' cd -P -- "$(dirname -- "$kc_lib")" && pwd -P)" || die_env "knowledge-commit 構成ファイルの配置を解決できません" "実体のパスで起動し直す"
    kc_real="${kc_dir}/$(basename -- "$kc_lib")"
    [[ -f "$kc_real" && ! -L "$kc_real" ]] || die_env "knowledge-commit 構成ファイルが無いか symlink です: ${kc_real}" "ff-dev-toolkit を再導入してから skill を呼び直す"
    _finish_kc_loading=1; _finish_kc_loaded=0
    # shellcheck source=lib/finish-knowledge-commit-functions.sh
    . "$kc_real" || die_env "knowledge-commit 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_kc_loaded" == "1" ]] || die_env "knowledge-commit 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    unset _finish_kc_loading _finish_kc_loaded
    cmd_knowledge_commit "$@" ;;
  toolkit-ledger)
    for tl_lib in lib/git-network-limits.sh lib/finish-toolkit-ledger.sh; do
      need_bundled "$tl_lib"
      assert_bundled_shebang_lf "$plugin_root/scripts/$tl_lib"
    done
    # shellcheck source=lib/git-network-limits.sh
    . "$plugin_root/scripts/lib/git-network-limits.sh" || die_env "通信の上限 helper を読めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    _finish_tl_loading=1; _finish_tl_loaded=0
    # shellcheck source=lib/finish-toolkit-ledger.sh
    . "$plugin_root/scripts/lib/finish-toolkit-ledger.sh" || die_env "toolkit-ledger 構成ファイルを読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    [[ "$_finish_tl_loaded" == "1" ]] || die_env "toolkit-ledger 構成ファイルの読み込みが完了していません" "ff-dev-toolkit を再導入してから skill を呼び直す"
    unset _finish_tl_loading _finish_tl_loaded
    cmd_toolkit_ledger "$@" ;;
  -h|--help) usage ;;
  *) echo "✗ 不明なサブコマンド: $cmd" >&2; usage ;;
esac
