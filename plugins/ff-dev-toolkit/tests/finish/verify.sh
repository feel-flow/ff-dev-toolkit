#!/usr/bin/env bash
# 空振り検出: Refs 群の工数の実測の行（Issue `#3424`、RM1〜RM5）。finish-precheck.sh / finish-precheck-refs-and-head.sh の単独変異 17 種がすべて赤 — Refs 群の収集の呼び出しを消すと RM の 10 件すべて、CLOSED の除外・ブロック有無の除外を外すとそれぞれ RM4 と RM1e、別リポジトリを捨てる・取りに行くとそれぞれ RM3 だけ、未記入だけに絞ると RM1b と RM1e、読めない Issue で止める・黙って落とすとそれぞれ RM5 だけ、Refs の計上先を導かない・Closes にも計上先を広げるとそれぞれ RM2b だけ、change_class の行を消すと 8 件、CR を落とさない・マーカーを部分一致で読む・終了マーカーも求める・state を OPEN の一致で見る・state の大文字化を外す・リポジトリ名を小文字にしないとそれぞれ RM1e だけ（2026-12-27 WSL Ubuntu、準備のケースと RE / RM の節だけを切り出して実測、対照は 53/0、変異の bash 構文検査は全件 rc 0）。
# 空振り検出: 赤の検査だけを回し直した記録の報告（Issue `#3394`、D1r / D3r）。finish-precheck.sh の FRESH_REPORT への検査名の追記を no-op にする単独変異で、一致の D1r と変更ベースの D3r だけが赤（鮮度の節だけを切り出して実測。2026-12-25 macOS / bash 3.2）。
# 空振り検出: 行単位のルータへ渡せないパスの判定不能（Issue `#3300`、security-record-cases.sh の R12e / R12f / 対照 R12g）。対照は 711/0。scripts/lib/finish-precheck-security-record.sh の ff_security_diff から CR の判定を外すと R12e だけ、LF の判定を外すと R12f だけが赤（いずれも 710/1）、CR の判定を Git for Windows の bash が置換の本文で CR を落とした形（`*"$cr"*` → `**`）に変えると R12g を含む赤 301 行（C1 / C4 ほか git の差分を読む全ケース）。CR・LF のパスは mktree と commit-tree でコミットだけを作るので作業ツリーへ書き出さない（2026-12-20 WSL Ubuntu の bash で実測）。
# 空振り検出: R6c は差分取得不能でも理由だけの行がある場合を blocked、R7 は API 0 件でも Git の対象パスを検出。R10 は比較元欠落・旧 HEAD・矛盾が両入口で rc 1、マージコマンドなしと実測。
# 空振り検出: Refs だけの PR の既定の件名・本文の組み立て（Issue `#3225`、F1 / F1b / F3 / F6a〜F6g、T10 / RE6 は抵触の無いコミット件名で明示要求の先着停止を保つ、対照 685/0）。finish-precheck.sh の単独変異 8 種は、組み立て全体を if false に外す 680/5（F1 / F1b / F6b / F6e / F6f）、Closes 群が空の条件を外す 683/2（U1n / F6c）、conflict-commit の条件を外す 682/3（T10 / F6a / RE6）、Refs 行の絞り込みを外す 684/1（F6e）、squash の条件を外す 684/1（F6d）、散文の closing keyword の条件を外す 684/1（F6g）、PR タイトル空・Refs 行 0 件の除外を外す 684/1（F6f。空タイトルで既定値へ倒れ rc 0）、既定値の 2b 抵触の停止理由を明示時と同じ文へ戻す 684/1（F6b）で全件赤（SURVIVED 0、2026-12-14 Linux 実測、GNU bash 5.2.37 / gawk 5.2.1、全変異の bash 構文 rc 0）。針が当たらない入力（PR タイトルが空）は F6f で既定値を組み立てず MERGE_MESSAGE_GATE=required で止まることを実測した。
# 空振り検出: 未追跡ファイルの除外の報告（Issue `#3211`、D1i / D1j / D1k、一覧の打ち切りの D1l / D1m は下の行、対照 676/0）。finish-precheck.sh の FRESH_REPORT への除外の追記を no-op にする単独変異で 674/2（D1i 一致・D1j 判定不能）が赤（2026-12-08 macOS / bash 3.2 実測、変異の bash 構文 rc 0）。S6 の起動件数は記録を読み直す --print-record の 1 件を足して 16。
# 空振り検出: 除外した一覧の打ち切りの報告（D1l / D1m、対照 678/0）。finish-precheck.sh の打ち切り判定を `-ge` から `-gt` へ変える単独変異で 677/1（D1m の「ほか 0 件」）が赤（2026-12-09 macOS / bash 3.2 実測、変異の bash 構文 rc 0）。
# 空振り検出: knowledge-commit pr の push 済み SHA 一致時 push 省略（Issue `#3207`、H14d-1a/1b/1c/2a/2b/2c/3a/3b×5/3c/3d 計 14 件、対照 673/0）。scripts/lib/finish-knowledge-commit-functions.sh の _kc_pr_remote_matches_head / _kc_pr_set_upstream / kc_pr への単独変異 8 種は、一致判定を if false に外す 667/5（H14d-1a/1b/1c/3c/3d が赤）、ls-remote 失敗を return 0（一致扱い）へ倒す 671/1（H14d-3a が赤）、ls-remote 失敗の警告出力を消す 671/1（H14d-3a が赤）、remote_sha == head_sha 比較を非空のみへ緩める 671/1（H14d-2b が赤）、追跡 ref 不在時の fetch 補完を if false に外す 670/2（H14d-1b/3c が赤）、fetch/push URL 乖離検査を無効化する 671/1（H14d-2c が赤）、awk の不正行 bad 判定を外す 669/3（H14d-3b の malformed 3 件が赤。後続で malformed-ref を追加し 4 件）、upstream 失敗時の default 復帰失敗 rc 1 終了を外す 671/1（H14d-3d が赤）で全件赤（SURVIVED 0、2026-12-08 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: knowledge-commit push の事前保護判定（Issue `#3198`、H7c-1a/1b/3a/3b/2 と origin 固定・信頼済みホスト・insteadOf 追従 H7c-4a/4b/4c/4d/4e/4f 計 11 件、対照 659/0）。scripts/lib/finish-knowledge-commit-functions.sh の kc_push / kc_push_probe_origin への単独変異 4 種は、事前保護判定を if false に外す 656/3（H7c-1a / H7c-1b / H7c-4c が rc=1 で赤）、信頼済みホスト検査（_kc_is_trusted_gh_host）を if false に外す 653/6（H7c-4e が未信頼ホストへ gh api を呼んで rc=3 で止まり後続 H7c-4a〜H8 計 6 件赤）、git remote get-url --push --all origin を生設定値へ戻す 656/3（H7c-4f が insteadOf 前の upstream を見て rc=3 で止まり後続 H7c-4b / H8 計 3 件赤）、gh api の --hostname 指定を外す 655/4（H7c-4c / H7c-4a / H7c-4d / H7c-4f の 4 件のみ赤）で全件赤（SURVIVED 0、2026-12-07 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: GR4c は REST で確認したコメントを CCR が返さない入力、GR4d はゲート記録が存在しない入力、GR4e は check runs の取得上限を超える入力。すべて rc 2・候補コマンドなし、解決済みの GR4a は rc 0・候補ありを確認。
# 空振り検出: Refs 継続報告・push 直後の head 待機・checks 無し鮮度赤案内（refs-effort-head-sync-cases.sh の RE1〜RE8 / HS1〜HS6 / SF1〜SF2 計 23 件、レビュー反映後対照 636/0。初回対照 627/0 にて単独変異 4 種［drop-refs-report 617/10、drop-refs-closed 626/1、drop-head-sync 625/2、drop-fresh-checks 626/1、現在は refs/head 関数を finish-precheck-refs-and-head.sh へ分離］は全件赤、SURVIVED 0、2026-11-30 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: 同じ Issue を参照する別の open PR の一覧出力（other-open-prs-cases.sh の OP0〜OP9 計 13 件、対照 612/0）。finish-precheck-other-open-prs.sh の単独変異 4 種（fail-as-none / drop-self-exclude / drop-fence-skip / drop-trunc-unverified）は全件赤（SURVIVED 0、2026-11-30 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: 別 worktree 保持時の MERGE_COMMAND 1 コマンド化と /merge-cleanup 案内（Issue `#3025`、U6b/E1/E1a/E2/E4/E4c/E4d/M10/P1/P2/P3）。初回対照 583/0 での構文妥当な単独変異 6 種（keep-delete-branch-when-held 541/4、embed-bash-c-tail 539/6、drop-merge-cleanup-note 541/4、emit-note-on-protected 580/3、empty-e4-matrix 561/1 の red 5 件全 detected + benign-comment-control 583/0 の green-ok 1 件）に加え、レビュー反映後の対照 597/0 で追加 3 種（drop-skip-hooks-validation 596/1、drop-cleanup-lease-flag 594/3、drop-direct-lease-flag 596/1）も全 detected（計 9 種: detected 8 / green-ok 1 / SURVIVED 0 / FALSE-POSITIVE 0 / NOT-APPLIED 0、2026-11-26 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: PR 作成前の専用セキュリティゲート記録確認（Issue `#2875`、security-record-cases.sh の R9〜R14 20 件）とクロスモデル未実施時の再プローブ記録検査（Issue `#2893`、cross-model-reprobe-cases.sh の CM 43 件）を足した対照は 588/0。単独変異 7 種は、security-record の missing を rc 0 へ倒す 579/9（R9/R10×5/R11/R12a/R12c）、usage から security-record を消す 587/1（R14）、再プローブ鮮度比較を -ge へ緩める 586/2（CM4 の UTC/JST 同一秒）、複数再プローブ行で最大時刻でなく先頭行のみを採る 587/1（CM6a）、head 時刻不明を fresh で通す 587/1（CM7a）、REVIEW_INFRA_FAILURE の識別子境界を外す 587/1（CM1）、先着停止理由を上書きする 587/1（CM8）で全件赤（SURVIVED 0、2026-11-22 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: 未チェックと未記入の同時案内（Issue `#2874`）。対照は 511/0。同時案内の分岐を `if false` にすると 508/3、`EFFORT_ACTUAL_MISSING_COUNT` の出力行を消すと 503/8、close-issue の「未チェックなら precheck は 1 回で止まる」を別の文へ変えると 510/1（2026-11-21 Linux 実測、Bash 5.2.37、gawk 5.3.2。変異表は mutation-harness、対照の bash 構文は通り、3 件とも赤）。
# 空振り検出: PR 本文中の Closes 引用と散文の分離（F2820-1..10、基準 513 件緑）。merge-message.sh で CLOSES_RAW に P / Q を戻す変異は 4 件赤、finish-precheck.sh の CLOSES_TEXT_ONLY_PROSE 停止分岐を外す変異は 2 件赤（F2820-2 / F2820-4）、ff_merge_strip_quoted のキーワード引数を外す変異は 1 件赤（512/1、F2820-9、rc=1）になる（2026-11-21 macOS 実測）。
# 空振り検出: マージ用本文を旧構文に戻すと、生成済みのコマンドを実フックへ渡す E4 guard が git-write-chain-unavailable で赤になる。生成できない入力は E4 fixture、ガードを無効化して空出力にすると E4 guard liveness が赤になる（macOS / Bash 3.2）。
# 空振り検出: MG7 の時刻による揺れ（Issue `#2845`）。対照は 500/0、修正後は 501/0。修正前の比較のまま時計だけを 1 時間進めると 496/4（MG7 の 4 状態。不一致は EFFORT_7_wallclock_actual_h の 1 行）、修正後に値を伏せる処理を外すと 497/4（同じ 4 件。不一致の行が出る）、時計の差し替えを実時計へ素通しにすると 500/1（MG7-clock。5 回とも同じ値）、MERGEABLE のとき mergeStateStatus が CLEAN 以外なら stdout へ 1 行足す変異（finish-precheck.sh）は 497/4（MG7 の 4 状態）で赤（2026-11-18 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: 参照行の書き忘れ判定（Issue `#2823`）を旧 no-target 分岐へ戻す変異で、本文・件名・タイトルの候補（B6a〜c）と件名が読めない入力（B6d）がすべて rc 0 となり赤。候補なし（B6）は緑のまま（2026-11-17 macOS 実測）。
# 空振り検出: 同じ Issue のレビュー対応前へ実装だけ戻すと、数字だけの CSS 色を含む候補なし（B6）と、複数候補で番号を選ばない案内（B6e）が赤（B まで 55/2、修正後 57/0、2026-11-17 macOS 実測）。
# 空振り検出: CSS 除外で行末も許すと、背景 Issue の参照を見逃し B6a2 が赤（B まで 57/1、修正後 58/0、2026-11-17 macOS 実測）。
# 空振り検出: PR の mergeable / mergeStateStatus 判定（Issue `#2788`、mergeable-cases.sh の MG 15 件）は対照 493/0。PR_FIELDS から mergeable,mergeStateStatus を落とす変異（gh pr view --json 射影ラッパで検出）は 483/10、conflict 条件を外す変異は 487/6、DIRTY 分岐を外す変異は 492/1、UNKNOWN 再読込を外す変異は 488/5、再読込回数を 1 回へ減らす変異は 491/2、!= MERGEABLE 停止を外す変異は 492/1、pr_snapshot に mergeable を足す変異は 492/1、初回・再読込側の CR 除去を外す変異（MG10）は各 492/1 で各赤（SURVIVED 0）、無害コメント対照は 493/0（2026-11-15 macOS 実測、bash 構文 rc 0）。
# 空振り検出: 保護パターンの途中の空白の拒否（P7g / P7h）は通常 713/0。拒否の無い修正前の版では P7g が rc 0 で merge コマンドまで進み、P7h は対象の ref を実際に消して、どちらも赤（成功 711 / 失敗 2。2026-12-23 macOS 実測、/bin/bash 3.2）。
# 空振り検出: 専用セキュリティゲートの記録（Issue `#2684`、security-record-cases.sh の R subset 34 件）を足した通常は421/0。scripts/lib/finish-precheck-security-record.sh と finish-precheck.sh（ff_precheck_pr_files）への単独変異 20 種は、欠落でも止めない 19件（R1/R3×12/R3b/R6/R6b/R6e/R7/R8）、最初の一致で読むのをやめる 1件（R2b。本文 112979 B で SIGPIPE）、値のどこかの語で認める 5件（R3）、行頭の検査を外す 1件（R3 の地の文の記入例）、引用（>）を行頭に許す 1件（R3d。引用の中のフェンスの記入例）、「未実施」を認める 1件（R3）、括弧で値の頭を切らない 8件（R2×5/R2b/R3c/R6c）、可視行の絞り込みを外す 1件（R3b）、コロン必須を外す 1件（R3）、判定不能を該当なしへ倒す 4件（R6/R6b/R6c/R6e）、off を無視する 17件（R5/R5b/R6d と P 系）、変更 0 件を判定できたことにする 1件（R6e）、fetch の案内を外す 1件（R6b）、先着の理由を上書きする 1件（R8）、停止理由を blocked_reason へ置かない 19件（欠落でも止めないと同じ）、off の回に理由を出さない 1件（R6d）、読めない回に review-route.sh を呼ばない 2件（R6d/P6c）、変更ファイルの CR を残す 1件（P2d3）、100件の一覧を信じる 8件（R6b/R6c/R6d/R7 と P 系）、常に git で読む 55件（R7b ほか）で赤（2026-11-07 macOS実測、全変異のbash構文rc0）。初版（R 23 件）は主担当の印なし・CLAUDECODE・CODEX_THREAD_ID・GROK_AGENT の 4 通りで 410/0 を確認した。針が当たらない入力の既定: 変更 0 件は R6e（unknown・記録要求）、ルータ不在は scripts/review-route.sh を判定行を出さないスタブ（rc 0 と rc 3）へ差し替えた複製で 75 件赤（precheck の全呼び出しが SECURITY_SENSITIVE=unknown・SECURITY_UNKNOWN_REASON=review-route.sh の判定行…がありません（rc=N: stderr）・missing になり、R4 / R5 の off も通らない）、本文を読めない回は PR の JSON を読めない回なのでこの検査より前に rc 2（B1 / B2 / B2b）。既存の P 系は fixture の migrations/*.sql が分類に当たるので MULTI_AGENT_SECURITY_REVIEW=off で隔離している。
# 空振り検出: missing の次の一手へ出す /security-review の委譲の形（R1b / R1c。gate=security-review の回だけ出す）は通常599/0。委譲の文を出す条件を偽に固定する変異は R1b が赤、真に固定して他ホストにも出す変異は R1c が赤（どちらも成功 598 / 失敗 1。2026-11-27 macOS実測、/bin/bash 3.2）。
# 空振り検出: 工数根拠の除外（Issue `#2647`）で、end が begin より前でも broken にしない変異は P1k が赤（成功 476 / 失敗 1。根拠 2 行が POST_MERGE_EXCLUDED になり POST_MERGE_GATE=clear）。開いた HTML コメントの中の begin をマーカーにする変異は P1y2 が赤（成功 476 / 失敗 1。根拠行が POST_MERGE_EXCLUDED になり POST_MERGE_GATE=clear）。正しい実装は 477/0（2026-11-11 Linux、gawk 5.2.1。両変異とも bash 構文は通り、赤は狙った 1 件だけ）。
# 空振り検出: マージ後工程の判定（Issue `#2636`、post-merge-cases.sh の P subset）は通常362/0（P68件）。修正前は同じ入力で52件赤（P1はrc2のままMERGE_COMMANDまで通過）。scripts/lib/finish-precheck-post-merge.sh と finish-precheck.sh への単独変異は、停止の設定行を消す15件、ackの照合を外す2件、ackを無視する6件、パス条件を外す1件（P2）、コメント取得失敗を0件へ倒す1件（P7b）、100件の一覧を信じる3件（P2d/P2f/P2i）、空の一覧を信じる1件（P2d2）、markerを番号なしへ緩める1件（P1c）、全コメントを対象にする1件（P1c）、理由の制御文字検査を外す3件（P5b）、片方だけの設定を未設定へ倒す2件（P8）、空要素を読み飛ばす7件（P8）、大文字小文字を区別する1件（P1d）、可視行の絞り込みを外す1件（P1e）、インライン三連をフェンスへ戻す1件（P1e2）、未チェックの走査へ例外を広げる1件（P1e4）、報告を連結して走査する1件（P1e3）、停止理由の併記を消す1件（P1g）、gitの出力を引用付きで読む1件（P2i）、当たらない要素の検査を外す4件（P2h）、追跡一覧をcwd基準で読む1件（P2h2）、gitの差分の設定固定を外す1件（P2h3）、CRを残す1件（P2d3）、設定なしで変更ファイルを読む67件で赤（2026-11-05 macOS実測、全変異のbash構文rc0。bash 3.2でも全件緑）。macOSで G6c は TMPDIR を物理パスにしないと赤（`/var` の symlink と `/private/var` の表記差。変更と無関係）、環境に FF_MERGE_DELETE_SEPARATE=1 があると C4 / E / M の13件が赤（suite が隔離していない。変更と無関係）。
# 空振り検出: 復帰案内の引用（F1c）を足した通常は272/0。finish-precheck.sh を base / head のブランチ名を裸で埋め込む旧形の案内へ戻すと271/1（F1c）で赤（2026-10-28 WSL実測）。
# 空振り検出: マージ方式（--merge-method、Issue `#2313`）の M subset を足した通常は271/0。emitter へ方式の第9引数を渡さないと267/4（M1/M8/M9/M10）、merge方式のコミット由来抵触の停止を外すと269/2（件名M5・本文M5b）、重複拒否を外すと268/3（M4）、不正値を受理すると267/4（M3）、emitter の方式検証を外すと270/1（M11）、不正値の集合を空にすると267/1（件数照合のM3）で赤（2026-10-28 macOS実測、全変異のbash構文rc0）。
# 空振り検出: round1の絶対path/basename Usage subsetは2/0。旧helper path解決へ戻すと1/1、finish.sh同名空は0/2、helper不在は0/2で赤（2026-10-22 macOS実測、構文rc0。Usage到達の検査でありmerge実行の測定ではない）。
# 変異検出: 空subjectの早期拒否だけを外すと、通常251/0から250/1（B5bのみ赤）になる。後段emitterも空subjectを拒否するが、その別理由のrc2を早期拒否の成立へ数えない（2026-10-22 macOS実測、構文rc0）。
# 空振り検出: D4のghログだけを別ファイルへ振り向ける単独変異は、未修正250/0から修正後249/1（D4のみ赤）になる。実watchは別ログに1件、共有ログは先行COLOR由来4件から0件へ変わり、COLOR15検査は両側で緑（2026-10-22 macOS実測。構文rc0。watch実行自体を消した実測ではない）。
# 空振り検出: suite入口の3色変数の隔離を外すと、ambient全3変数=1とNO_COLOR=1の入力でCOLOR3の子環境集合3件が赤（12/3）。隔離後はambient有無ともsubset15/0で、下記8変異も同じ検出数になる（2026-10-22 macOS実測。Bash3.2のlocal/unset後の外側export残留を検出）。
# 空振り検出: COLOR subset は15/0。finish.sh の3変数除去から FORCE_COLOR / CLICOLOR_FORCE / CLICOLOR を各1つ残すと13/2・11/4・13/2、除去全体を無効にすると9/6で赤。ケース集合を空にすると1/2、同名関数を空にすると0/1、helper の空・不在はrc1になる（2026-10-22 macOS実測。全変異のbash構文rc0、環境・JSON境界の期待失敗を確認）。
# 空振り検出: ホスト付きrepo URL固定後の S11/U1/E4/E4c subset は82/0。subject/bodyあり・なしの各formatでhostだけを落とす単独変異は各81/1、--repo全体を外す既存変異は78/4・60/22で赤になる（2026-10-22 実測。全変異のbash構文rc0。同じowner/repo・PR番号・OIDの別host B成功marker、A未merge、A側zero OID削除受信とref不在を照合する）。
# 空振り検出: hostの組だけを外すと76/2（旧cwd/envの4組が緑でもhost0/2と全体4/6は赤）、URL集合を空にすると74/1。不正URLを固定URLで補完する変異は75/7で赤になる（2026-10-22 実測。URL missing/empty/null/type/host/path/queryの7入力は、正常実装ではGH_HOSTで補完せずBEGIN前rc2になる）。
# 空振り検出: ホスト固定の拡張前の S11/E4/E4c subset は69/0。subject/body ありの --repo format と対応引数を一緒に外すと67/2、なしの分岐で同じ論理faultを入れると49/20、E4c のケース集合を空にすると60/1で赤になる（2026-10-22 実測。両変異は bash 構文rc0で、cwd/env各2組の B成功marker・A未merge・A側のzero OID削除受信とref不在を照合する）。
# 空振り検出: repository 固定の拡張前は、precheck の生成 MERGE_COMMAND を bare origin で実走する S11/E4 subset は 50/0。不在 ref を失敗へ戻すと49/1、lease を外すと47/3、OID 照合を外すと43/7、照会失敗を不在へ倒すと49/1、削除拒否を成功へ倒すと49/1、同名 helper の本文を exit 0 だけへ変えると28/22になる（2026-10-22 実測。lease 解除は照会後・push 広告前に再利用した別 OID の実削除で検出する）。
# 空振り検出: repository 固定の拡張前は、precheck 読込みの sentinel 検査を外すと S11/E4 subset は48/2、E4 のケース集合を空にすると5/1、S11 の異常集合を空にすると46/1で赤。旧 finish.sh を元 consumer cwd で実走すると自動削除後の E4/already-missing はrc1となる（2026-10-22 実測。生成後の plugin 消失・引用付きパス/branch・別 checkout origin の保全も現行で実走する）。
#
# tests/finish: PR の尾の固定手順を機械化した scripts/finish.sh の振る舞い契約。
#
# 対象は 3 サブコマンドと、尾の 4 スキル本線のバイト上限:
#   precheck  — /close-issue 手順 2（closing keyword 抵触検査）・手順 2c（返信の無いレビュー
#               スレッド。GraphQL reviewThreads を stub で返す）と手順 7（checks の有無分岐・
#               ゲート実測鮮度・merge コマンド生成）。gh は stub、鮮度の記録は同梱の
#               record-gate-head.sh で本物を書く
#   cleanup   — PR の実在と gh の到達を確かめてから scripts/merge-cleanup.sh へ委譲する
#               （委譲先は argv と環境を記録する stub に差し替え、FF_MERGE_CLEANUP_IGNORE_PATHS が
#               そのまま届くこと・終了コードが素通りすることを見る）
#   knowledge-commit — 共通の書き込み口 scripts/knowledge-commit.sh（本物）を経由し、fixture
#               identity ガードに到達すること。直 push の固定手順（refspec・出力照合・保護
#               ルールによる拒否の切り分け）は bare origin と pre-receive hook で実測する
#   SKILL 本線バイト上限 — 本線を 20,000 バイト以下へ畳んだスキルの名簿（尾の 4 本 close-issue /
#               merge-cleanup / ace-curate / retrospective と、先行して畳んだ validate-docs /
#               out-of-scope-issue / spec-driven / init-agents-md / create-issue / refine-issue）の
#               SKILL.md が上限内であること。
#               汎用の検査は本 suite の 1 箇所だけが持つ（各 suite へ複製しない。個別の検査が残る
#               suite はそのまま）
#   shebang CR — scripts/check-shebang-cr.sh は finish.sh を実行する前に shebang 行だけを見る。
#               CR なら rc 2、LF と後続行だけの CR は通過、読めない対象は rc 2（S）
#               finish.sh と knowledge-commit.sh は、同梱スクリプトを exec または source する直前に
#               同じ検査を現在のシェルで行う。SKILL.md の呼び出し行は増やさない（S5c / S6-S10）
#
# 前提崩れ（PR 不在・gh 不通・記録不在）は黙って 0 で終わらず、判定不能を名指しした
# 非 0 と復帰手段を出す — これを空振り検出の針にする。
#
# 変異検出: knowledge-commit.sh の add から default branch の鮮度検査の呼び出しを外すと (H18 / H18b / H19) が赤、fetch 失敗を素通しへ倒すと (H19) が赤（2026-09-24 実測）。
#
# 空振り検出: レビュースレッドの取得失敗・解釈不能を「0 件」へ倒す（4b の die_env を `rt_nodes="[]"; break` に）と (T4 / T5) が赤、未返信の判定から作者除外・resolve 除外を外すと (T2)、「起点以外の投稿なし」を `totalCount == 1` へ戻すと (T2 の T_botself)、outdated を除外すると (T3)、blocked の設定行を消すと (T2 / T3 / T10) が赤になる。ページ送りを `hasNextPage // false` へ戻すと (T8b)、after= を渡さないと (T7)、cursor 空の die_env を外すと (T8)、4b を手順 4 の前へ動かすと (T9 / T9b)、鮮度不一致の分岐から併発の併記を消すと (D2c)、totalCount の照合を外すと (T12) が赤になる（2026-09-29 実測。針が当たらない入力 = 取得できない回を緑にしない）。
# 空振り検出: scripts/finish.sh の写しで precheck の「PR 不在」「gh 不通」「実測の記録が無い」を rc 0 の緑へ倒す（die_env / undetermined の exit 2 を return 0 に）と (B1 / B2 / C1) が赤になる。全スキルが上限内の合成名簿で 1 本だけを 20,001 バイトにすると (L2)、1 本だけを消すと (L3) が赤になる（2026-09-24 実測。針が当たらない入力を緑にしない）。finish.sh の写しで PR_COMMITS の出力行を消すと (A5 / C8 / C9 / F9)、`head -n 1` で 1 行に切ると (F9)、API 代替の `reverse` を外すと (F10)、fetch 失敗・git log 0 件・両方空の分岐を消すと (C11 / C10 / C12)、close-issue 手順 6 の主要コミット欄を `<hash> <件名>` の手書きへ戻すと (A6) が赤になる（2026-09-27 実測）。
# 空振り検出: precheck --gate-record の照合から --record-from-other-checkout の宣言を外すと (GR2 / GR3 / GR4)、gh より前のパス確認を外すと (GR5)、それに加えて読めないパスを黙って既定の記録へ戻すと (GR5。rc 0 の緑になる) が赤になる（2026-10-16 実測）。
# 空振り検出: watch 非 0 後の失敗 check の抽出を空にすると (D5 / D6c)、再待機上限を 1 回へ下げると (D6 / D6b) が赤になる（2026-09-29 実測）。
# 空振り検出: watch 非 0 後の全成功を通す分岐を消すと (D6a)、checks 再取得不能時の再取得呼び出しを消すと (D7) が赤になる（2026-09-29 実測）。
# 空振り検出: knowledge-commit push の rc 3 判定から `Protected branch update failed`（署名必須の拒否）・`Required status check`・`not authorized to push` の針を 1 つずつ外すと、それぞれ対応する H7b が rc=1 で赤になる（2026-09-30 実測）。
# 空振り検出: check-shebang-cr.sh の読めない対象の exit 2 を exit 0 にすると (S4) が赤になる（2026-10-19 実測。欠落パスが rc 0 の緑になる）。
# 空振り検出: finish.sh の gh_pr_view_or_die から未知の JSON field の分岐を消すと (B2b) が赤になる（2026-10-20 実測。gh 不通の汎用文へ落ちてパスと版が出ない）。
# 変異検出: shebang 行の CR で止まる exit 2 を exit 0 にすると (S1) が赤、成功時の exit 0 を exit 2 にすると LF の写しを止めて (S2) が赤になる（2026-10-19 実測）。
# 空振り検出: finish.sh と knowledge-commit.sh の assert_bundled_shebang_lf で、shebang 行の CR の exit 2 を return 0 にすると (S7 / S8) が赤になる（2026-10-21 実測。S7 は rc 2 のまま exec まで進み、stderr に /usr/bin/env の ‘bash\r’（バックスラッシュと r）と「version claim を再生成できません」が出る。S8 は source して syntax error を出し rc 0 になる）。
# 空振り検出: knowledge-commit 構成ファイル（scripts/lib/finish-knowledge-commit-functions.sh）を S6 の走査から外すと件数 6 で赤になる（2026-10-30 実測。移した 5 起動が見えず、残る 6 件に欠落行は無い）。A4 の走査を finish.sh だけに戻すとマーカー不在で赤になる（同日実測。マーカーは構成ファイルの 72 行と 123 行）。
# 空振り検出: kc_restore_default の開始 branch ガードを外すと H14（別 worktree 保持）と H14b/chore の成功・push 失敗・upstream 不一致・PR 作成失敗の4件が赤、復帰処理を return 0 で無効化すると H8 と H14b/default の3失敗経路および H14c が赤になる。H14b の行列を空にすると7件の実行数照合が赤になる（2026-10-22 実測。各 fault の到達・PR 呼出数・remote ref も照合し、針が当たらない stub を緑にしない）。
# 変異検出: knowledge-commit.sh の commit で混入コミットの自動の取り消しを外すと H12b が赤（混入したコミットが HEAD に残り、続く push が origin へ送る）（2026-10-29 実測。Issue `#2494`）。
# 空振り検出: default 開始の branch -f を実 Git の develop.lock で失敗させる H14c は、kc_restore_default の失敗時 return 1 を return 0 へ倒すと赤になる（2026-10-22 実測。PR 作成後の rc 1・failed・残存 ref・復帰案内と local/remote の知見 SHA を照合する）。
# 空振り検出: 計上先の分岐を外すと C8a が、Closes の照合を外すと C8d が、自分の実測の確認を外すと C8e が、ff_precheck_change_class の初期値を docs-only にすると C7g が赤になる（2026-11-05 実測）。
#
# 実 gh・ネットワーク・課金は伴わない。一時ディレクトリを作れない環境は skip ではなく
# 赤（この suite の検査は 1 件も成立していない）。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/finish.sh scripts/check-closing-keywords.sh scripts/check-merge-freshness.sh scripts/record-gate-head.sh scripts/effort-report.sh
# run-all-depends: scripts/knowledge-commit.sh scripts/merge-cleanup.sh scripts/review-route.sh scripts/update-version-claim.sh scripts/check-version-claims.sh scripts/check-shebang-cr.sh
# run-all-indirect: scripts/lib/ skills/**/SKILL.md
# run-all-depends: scripts/lib/finish-*.sh scripts/decision-tree/route.sh scripts/decision-tree/tree.tsv .claude-plugin/plugin.json
# run-all-depends: skills/close-issue/SKILL.md skills/close-issue/references/merge-gate.md
# run-all-depends: hooks/guard-exit-code.sh hooks/guard-effort-actual.sh hooks/asdd-hook-gate.sh tests/lib/git-fixture.sh tests/lib/adapter-env-isolation.sh
# run-all-not-depends: tests/run-all.sh record-gate-head.sh へ渡す gate 名（fixture の中の名前）
# run-all-not-depends: hooks/hooks.json 変更分類へ渡すパスの文字列（読まない）
# run-all-not-depends: /docs/08-knowledge/OBSERVATIONS.md fixture リポジトリの中のパス
# run-all-not-depends: /docs/08-knowledge/PLAYBOOK.md fixture リポジトリの中のパス
# run-all-not-depends: tests/lib/review-round-counter.sh fixture の plugin root 写しへコピーするのみ（直接 source せず effort-report.sh 経由で推移依存）

# run-all-required: yes — finish.sh の前提崩れ（PR 不在 / gh 不通 / 記録不在）が非 0 で名指しされる契約と、本線バイト上限の名簿を見る唯一の層。環境都合の skip 経路を持たない（一時領域・git・jq の不在は赤）

set -euo pipefail

# Bash 3.2 は local 変数の unset 後も外側の export 値を子へ渡しうる。
# suite の入口で隔離し、色設定は COLOR ケースごとに明示して注入する。
unset FORCE_COLOR CLICOLOR_FORCE CLICOLOR
# マージ後工程の判定は導入先の設定で動く。開発者の環境に値があると既存ケースの出力が変わる
unset FF_POST_MERGE_TERMS FF_POST_MERGE_PATHS FF_MERGE_DELETE_SEPARATE FF_DELETE_PUSH_SKIP_HOOKS
# 保護ブランチ・cleanup の設定は導入先・開発者環境で動く。継承値で既存ケース・実 cleanup 検証が変わらないよう隔離する
unset FF_MERGE_CLEANUP_PROTECT_BRANCHES FF_MERGE_CLEANUP_IGNORE_PATHS FF_MERGE_CLEANUP_MERGED_PR_LIMIT \
  FF_MERGE_CLEANUP_TRANSCRIPTS FF_MERGE_CLEANUP_PROJECTS_DIR FF_MERGE_CLEANUP_TRANSCRIPT_ARCHIVE_DIR CLAUDE_CONFIG_DIR
# 専用セキュリティゲートの記録（Issue `#2684` / `#2875`）も同じく導入先の設定で動く。分類・base 解決の設定を隔離する
unset MULTI_AGENT_SECURITY_GLOB MULTI_AGENT_SECURITY_GLOB_EXTRA MULTI_AGENT_SECURITY_REVIEW MULTI_AGENT_CONFIG WORKFLOW_TIER_BASE
# push 直後の head 待機設定も開発者環境から隔離する
unset FF_PRECHECK_HEAD_WAIT_ATTEMPTS FF_PRECHECK_HEAD_WAIT_INTERVAL

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
TARGET="$PLUGIN_ROOT/scripts/finish.sh"
PRECHECK_TARGET="$PLUGIN_ROOT/scripts/lib/finish-precheck.sh"
SECURITY_RECORD_LIB="$PLUGIN_ROOT/scripts/lib/finish-precheck-security-record.sh"
KC_LIB="$PLUGIN_ROOT/scripts/lib/finish-knowledge-commit-functions.sh"
SKILLS_DIR="$PLUGIN_ROOT/skills"

# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"

[ -f "$TARGET" ] || { echo "✗ finish.sh が見つかりません: $TARGET" >&2; exit 1; }
for dep in jq awk sed git; do
  command -v "$dep" >/dev/null 2>&1 || { echo "✗ ${dep} が無いため finish.sh の実測ができません（skip ではなく赤）" >&2; exit 1; }
done

if _ff_mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-finish.XXXXXX" 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  # finish reports physical paths. Compare the fixture paths in that same form.
  TMP="$(CDPATH='' cd -P -- "$_ff_mktemp_out" && pwd -P)"
else
  echo "✗ 一時ディレクトリを作成できません: $_ff_mktemp_out" >&2
  exit 1
fi
REACHED_END=0
cleanup() {
  local rc=$?
  git -C "$TMP/work" worktree remove --force "$TMP/wt-develop" >/dev/null 2>&1 || true
  git -C "$TMP/kw" worktree remove --force "$TMP/kw-dev" >/dev/null 2>&1 || true
  rm -rf "$TMP"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ finish: 最後まで到達しませんでした" >&2
    rc=1
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

# gh 不在の fixture: GitHub Actions ランナーは gh を /usr/bin/gh に同梱するため、PATH の先頭に
# 空 dir を置いて /usr/bin:/bin へ逃がす形では「不在」にならない（実測 2026-09-24: PATH="$TMP/nogh:
# /usr/bin:/bin" でも gh が見つかり、GH_TOKEN 未設定の gh 自身のエラーへ落ちて B3 の想定文言と
# 食い違う）。必要な実体だけを symlink した専用 dir へ絞り、gh を含めない。
NOGH_BIN="$TMP/nogh-bin"
mkdir -p "$NOGH_BIN"
NOGH_MISSING=""
for tool in bash sh env git jq grep sed head cut tr cat dirname basename mktemp rm wc sort awk uname date tee; do
  if _nogh_p="$(command -v "$tool" 2>/dev/null)" && [ -n "$_nogh_p" ]; then
    ln -sf "$_nogh_p" "$NOGH_BIN/$tool"
  else
    NOGH_MISSING="${NOGH_MISSING} ${tool}"
  fi
done
[ -z "$NOGH_MISSING" ] || { echo "✗ finish: gh 不在 fixture に必要な実体が PATH に無い（${NOGH_MISSING}）" >&2; exit 1; }
if PATH="$NOGH_BIN" command -v gh >/dev/null 2>&1; then
  echo "✗ finish: 絞った PATH でも gh が見つかる（fixture が成立しない）" >&2
  exit 1
fi

PASS=0
FAIL=0
ok() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

has_line() { # <text> <行頭一致の針>
  awk -v n="$2" 'index($0, n) == 1 { f = 1 } END { exit f ? 0 : 1 }' <<<"$1"
}
has_text() { # <text> <部分一致の針>
  awk -v n="$2" 'index($0, n) { f = 1 } END { exit f ? 0 : 1 }' <<<"$1"
}
# カーネル / env は shebang の CR を CR バイトではなく ‘bash\r’（バックスラッシュと r の 2 文字）と書く。
# awk -v は \r を CR バイトへ解釈するので、その針は当たらない。針はプログラム文字列に置く。
# パイプ先が途中で閉じると上流が SIGPIPE になるため、awk は入力を最後まで読む。
denies_kernel_noise() { # <text> → syntax error も bash\r も無ければ 0
  local blob="$1"
  if has_text "$blob" "syntax error"; then return 1; fi
  if printf '%s' "$blob" | awk 'BEGIN { f = 1 } index($0, "bash\\r") || index($0, "bash\r") { f = 0 } END { exit f }'; then
    return 1
  fi
  return 0
}

# ── S. shebang 行の CR を、対象を実行する前に止める ───────────────────────────
echo
echo "== S. shebang 行の CR（実行前） =="
SHEBANG_CHECK="$PLUGIN_ROOT/scripts/check-shebang-cr.sh"
if [ ! -f "$SHEBANG_CHECK" ]; then
  bad "S0: check-shebang-cr.sh がありません（不在を skip にしない）"
else
  if syntax_err="$(bash -n "$SHEBANG_CHECK" 2>&1)"; then
    ok "S0: check-shebang-cr.sh が bash -n を通る"
  else
    bad "S0: check-shebang-cr.sh が bash -n を通らない"
    printf '%s\n' "$syntax_err" | sed 's/^/    | /' >&2
  fi
  SHEBANG_TMP="$TMP/shebang"
  mkdir -p "$SHEBANG_TMP"
  run_shebang_check() {
    RC=0
    OUT="$(env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT bash "$SHEBANG_CHECK" "$@" 2>"$SHEBANG_TMP/err")" || RC=$?
    ERR="$(cat "$SHEBANG_TMP/err" 2>/dev/null || true)"
  }
  shebang_blob() { printf '%s%s' "$OUT" "$ERR"; }

  printf '#!/usr/bin/env bash\r\n' >"$SHEBANG_TMP/cr.sh"
  IFS= read -r shebang_first <"$SHEBANG_TMP/cr.sh" || true
  case "$shebang_first" in
    *$'\r'*) ok "S1 fixture: shebang 行に CR がある" ;;
    *) bad "S1 fixture: shebang 行に CR が無い（検査が成立しない）" ;;
  esac
  run_shebang_check "$SHEBANG_TMP/cr.sh"
  if [ "$RC" -eq 2 ] \
    && has_text "$ERR" "$SHEBANG_TMP/cr.sh" \
    && has_text "$ERR" "index から LF で checkout" \
    && has_text "$ERR" "autocrlf の効かない worktree" \
    && denies_kernel_noise "$(shebang_blob)"; then
    ok "S1: shebang 行の CR は対象を実行せず rc 2 でパスと checkout を名指しする"
  else
    bad "S1: CR の写しを rc 2 で止めていない（rc=${RC}）: ${ERR}"
  fi

  printf '#!/usr/bin/env bash\nprintf "ARGHANDLING\\n"\nexit 2\n' >"$SHEBANG_TMP/lf.sh"
  rc=0
  basename_out="$(CDPATH='' cd -- "$PLUGIN_ROOT/scripts" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u FF_DEV_TOOLKIT_SKILL_FILE bash finish.sh 2>&1)" || rc=$?
  if [ "$rc" -eq 2 ] && has_text "$basename_out" "Usage: finish.sh precheck"; then ok "S2f: scripts cwdからbasename起動もUsageへ進む"; else bad "S2f: basename起動がhelper解決で退行（rc=${rc}）: ${basename_out}"; fi
  run_shebang_check "$SHEBANG_TMP/lf.sh"
  if [ "$RC" -eq 0 ] && denies_kernel_noise "$(shebang_blob)"; then
    ok "S2: LF の shebang ではこの検査は止まらない"
  else
    bad "S2: LF の写しを止めた（rc=${RC}）: ${ERR}"
  fi
  rc=0
  lf_out="$(bash "$SHEBANG_TMP/lf.sh" 2>&1)" || rc=$?
  if [ "$rc" -eq 2 ] && has_text "$lf_out" "ARGHANDLING"; then
    ok "S2b: 検査のあと LF の写しの引数処理（ARGHANDLING / rc 2）へ進む"
  else
    bad "S2b: LF の写しの引数処理へ進んでいない（rc=${rc}）: ${lf_out}"
  fi
  run_shebang_check
  if [ "$RC" -eq 0 ]; then
    ok "S2c: 引数なしは兄弟の finish.sh を止めない"
  else
    bad "S2c: 引数なしが兄弟の finish.sh を止めた（rc=${RC}）: ${ERR}"
  fi
  run_shebang_check "$TARGET"
  if [ "$RC" -eq 0 ]; then
    ok "S2d: 実体の finish.sh をパスで渡しても止まらない"
  else
    bad "S2d: 実体の finish.sh を止めた（rc=${RC}）: ${ERR}"
  fi
  rc=0
  fin_out="$(env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT bash "$TARGET" 2>&1)" || rc=$?
  if [ "$rc" -eq 2 ] && has_text "$fin_out" "Usage:"; then
    ok "S2e: 検査のあと finish.sh の引数処理（Usage / rc 2）へ進む"
  else
    bad "S2e: finish.sh の引数処理へ進んでいない（rc=${rc}）: ${fin_out}"
  fi

  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "has\rinside"\n' >"$SHEBANG_TMP/later.sh"
  later_all="$(cat "$SHEBANG_TMP/later.sh")"
  IFS= read -r shebang_first <"$SHEBANG_TMP/later.sh" || true
  case "$later_all" in
    *$'\r'*) later_has_cr=1 ;;
    *) later_has_cr=0 ;;
  esac
  case "$shebang_first" in
    *$'\r'*) later_shebang_cr=1 ;;
    *) later_shebang_cr=0 ;;
  esac
  if [ "$later_has_cr" -eq 1 ] && [ "$later_shebang_cr" -eq 0 ]; then
    ok "S3 fixture: CR は shebang 行より後だけにある"
  else
    bad "S3 fixture: CR の位置が shebang 行より後だけになっていない"
  fi
  run_shebang_check "$SHEBANG_TMP/later.sh"
  if [ "$RC" -eq 0 ]; then
    ok "S3: shebang より後の文字列の中だけの CR では止まらない"
  else
    bad "S3: 後続行だけの CR で止めた（rc=${RC}）: ${ERR}"
  fi

  run_shebang_check "$SHEBANG_TMP/missing-shebang-target"
  if [ "$RC" -eq 2 ] \
    && has_text "$ERR" "$SHEBANG_TMP/missing-shebang-target" \
    && has_text "$ERR" "読めません" \
    && has_text "$ERR" "検査が成立しません" \
    && ! has_text "$ERR" "index から LF で checkout"; then
    ok "S4: 欠落パスは rc 2 で読めなかったことを名指しする（checkout 案内にしない）"
  else
    bad "S4: 欠落パスが検査不成立になっていない（rc=${RC}）: ${ERR}"
  fi
  mkdir -p "$SHEBANG_TMP/not-a-file"
  run_shebang_check "$SHEBANG_TMP/not-a-file"
  if [ "$RC" -eq 2 ] && has_text "$ERR" "読めません" && ! has_text "$ERR" "index から LF で checkout"; then
    ok "S4b: ディレクトリは通常ファイルとして読めたことにしない"
  else
    bad "S4b: ディレクトリを通した（rc=${RC}）: ${ERR}"
  fi
  printf '#!/usr/bin/env bash\n' >"$SHEBANG_TMP/noread.sh"
  chmod a-r "$SHEBANG_TMP/noread.sh" || true
  if [ ! -r "$SHEBANG_TMP/noread.sh" ]; then
    run_shebang_check "$SHEBANG_TMP/noread.sh"
    if [ "$RC" -eq 2 ] && has_text "$ERR" "読めません"; then
      ok "S4c: 読めないファイルは rc 2（成立したことにしない）"
    else
      bad "S4c: 読めないファイルを通した（rc=${RC}）: ${ERR}"
    fi
    chmod u+r "$SHEBANG_TMP/noread.sh" || true
  else
    ok "S4c: この環境では chmod a-r が読めなくならない（欠落パスの S4 が針）"
  fi
  run_shebang_check ""
  if [ "$RC" -eq 2 ] && has_text "$ERR" "（パスが無い）" && has_text "$ERR" "読めません"; then
    ok "S4d: 空のパスは読めなかったことを名指しする"
  else
    bad "S4d: 空のパスを通した（rc=${RC}）: ${ERR}"
  fi

  : >"$SHEBANG_TMP/empty.sh"
  run_shebang_check "$SHEBANG_TMP/empty.sh"
  if [ "$RC" -eq 0 ]; then
    ok "S3b: 空ファイルの shebang 行には CR が無く、止まらない"
  else
    bad "S3b: 空ファイルで止めた（rc=${RC}）: ${ERR}"
  fi

  check_line='FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/check-shebang-cr.sh" || exit $?'
  : >"$SHEBANG_TMP/skill-list"
  find "$SKILLS_DIR" -name SKILL.md -type f | sort >"$SHEBANG_TMP/skill-list"
  skill_hits=0
  while IFS= read -r skill; do
    [ -n "$skill" ] || continue
    if ! grep -qF 'scripts/finish.sh' "$skill"; then
      continue
    fi
    skill_hits=$((skill_hits + 1))
    skill_name="${skill#"$SKILLS_DIR"/}"
    line_n="$(grep -cFx "$check_line" "$skill" || true)"
    if [ "$line_n" -ne 1 ]; then
      bad "S5: ${skill_name} の検査行が ${line_n} 件（1 件であること）"
      continue
    fi
    check_ln="$(grep -nFx "$check_line" "$skill" | head -n 1 | cut -d: -f1)"
    launch_n="$(grep -cF 'bash "${FF_DEV_TOOLKIT_ROOT}/scripts/finish.sh"' "$skill" || true)"
    if [ "$launch_n" -lt 1 ]; then
      bad "S5: ${skill_name} に finish.sh の起動行が無い"
      continue
    fi
    grep -nF 'bash "${FF_DEV_TOOLKIT_ROOT}/scripts/finish.sh"' "$skill" >"$SHEBANG_TMP/launch-lines"
    order_bad=0
    while IFS= read -r launch_line; do
      [ -n "$launch_line" ] || continue
      launch_ln="${launch_line%%:*}"
      if [ "$launch_ln" -le "$check_ln" ]; then
        order_bad=1
      fi
    done <"$SHEBANG_TMP/launch-lines"
    if [ "$order_bad" -eq 0 ]; then
      ok "S5: ${skill_name} は finish.sh の起動より前に検査行が 1 件ある"
    else
      bad "S5: ${skill_name} の検査行が finish.sh の起動より前に無い"
    fi
  done <"$SHEBANG_TMP/skill-list"
  if [ "$skill_hits" -ge 4 ]; then
    ok "S5b: finish.sh に触れる SKILL.md は ${skill_hits} 件（4 件未満を緑にしない）"
  else
    bad "S5b: finish.sh に触れる SKILL.md が ${skill_hits} 件（検査対象が縮んでいる）"
  fi
  got_skills=""
  got_n=0
  while IFS= read -r skill; do
    [ -n "$skill" ] || continue
    if grep -qFx "$check_line" "$skill"; then
      rel="${skill#"$SKILLS_DIR"/}"
      rel="${rel%/SKILL.md}"
      got_skills="${got_skills}${rel}"$'\n'
      got_n=$((got_n + 1))
    fi
  done <"$SHEBANG_TMP/skill-list"
  got_sorted="$(printf '%s' "$got_skills" | awk 'NF { print }' | sort | tr '\n' ' ')"
  if [ "$got_n" -eq 4 ] && [ "$got_sorted" = "ace-curate close-issue merge-cleanup retrospective " ]; then
    ok "S5c: check-shebang-cr.sh の呼び出しは ace-curate / close-issue / merge-cleanup / retrospective の 4 ファイル各 1 行のまま"
  else
    bad "S5c: 呼び出しが 4 ファイル各 1 行のままではない（${got_n}: ${got_sorted})"
  fi

  # 起動行の直前に検査が無いと、CRLF の同梱スクリプトを exec / source してから死ぬ。
  KC_SCRIPT="$PLUGIN_ROOT/scripts/knowledge-commit.sh"
  launch_gaps="$(awk '
    index($0, "FF_DEV_TOOLKIT_ROOT=\"${plugin_root}\"") {
      found = 0
      for (i = 1; i <= 4; i++) {
        if (NR - i >= 1 && index(line[NR - i], "assert_bundled_shebang_lf")) found = 1
      }
      if (!found) print NR
      launches++
    }
    { line[NR] = $0 }
    END { printf "%d\n", launches + 0 }
  ' "$TARGET" "$PRECHECK_TARGET" "$SECURITY_RECORD_LIB" "$KC_LIB")"
  launch_n="${launch_gaps%%$'\n'*}"
  launch_rest="${launch_gaps#*$'\n'}"
  # 16 件目は precheck が除外の報告のために記録を読み直す --print-record（Issue `#3211`）。
  if [ "$launch_n" -eq 16 ] && [ "$launch_rest" = "$launch_n" ]; then
    ok "S6: finish.sh と knowledge-commit 構成ファイルの同梱スクリプト起動 16 件は、直前 4 行以内に shebang 検査がある"
  else
    bad "S6: finish.sh の起動が検査の直前に無い、または件数が 16 でない（件数=${launch_n} 欠落行=${launch_rest})"
  fi
  source_gaps="$(awk '
    index($0, ". \"$identity_lib\"") || index($0, ". \"$playbook_lib\"") {
      found = 0
      for (i = 1; i <= 4; i++) {
        if (NR - i >= 1 && index(line[NR - i], "assert_bundled_shebang_lf")) found = 1
      }
      if (!found) print NR
      launches++
    }
    { line[NR] = $0 }
    END { printf "%d\n", launches + 0 }
  ' "$KC_SCRIPT")"
  source_n="${source_gaps%%$'\n'*}"
  source_rest="${source_gaps#*$'\n'}"
  if [ "$source_n" -eq 2 ] && [ "$source_rest" = "$source_n" ]; then
    ok "S6b: knowledge-commit.sh の source 2 件は、直前 4 行以内に shebang 検査がある"
  else
    bad "S6b: knowledge-commit.sh の source が検査の直前に無い、または件数が 2 でない（件数=${source_n} 欠落行=${source_rest})"
  fi
  extract_shebang_fn() {
    awk '/^assert_bundled_shebang_lf\(\) \{/,/^}$/' "$1"
  }
  fn_finish="$(extract_shebang_fn "$TARGET")"
  fn_kc="$(extract_shebang_fn "$KC_SCRIPT")"
  if [ -n "$fn_finish" ] && [ "$fn_finish" = "$fn_kc" ]; then
    ok "S6c: 実行側の shebang 検査関数は finish.sh と knowledge-commit.sh で同じ本文"
  else
    bad "S6c: shebang 検査関数が無い、または 2 ファイルで本文が違う"
  fi
fi

# ── A. 静的契約 ───────────────────────────────────────────────────────────────
echo "== A. 静的契約 =="
if syntax_err="$(bash -n "$TARGET" 2>&1)"; then
  ok "A1: finish.sh が bash として構文的に妥当"
else
  bad "A1: finish.sh が bash -n を通らない"; printf '%s\n' "$syntax_err" | sed 's/^/    | /' >&2
fi
if awk '/^q\(\) \{/ { f = 1 } END { exit f ? 0 : 1 }' "$TARGET"; then
  ok "A2: 引用関数 q() が行頭で定義されている（tests/close-issue-shell-quote が抽出する形）"
else
  bad "A2: 引用関数 q() の定義行（^q() {）が無い"
fi
if awk '/ff-dev-toolkit-script-root-guard:start/ { s = 1 } /ff-dev-toolkit-script-root-guard:end/ { e = 1 } END { exit (s && e) ? 0 : 1 }' "$TARGET"; then
  ok "A3: plugin root 固定ガードの block を持つ"
else
  bad "A3: plugin root 固定ガードの block が無い"
fi
if awk '/ff-ace-protection-probe:start/ { s = 1 } /ff-ace-protection-probe:end/ { e = 1 } END { exit (s && e) ? 0 : 1 }' "$TARGET" "$KC_LIB"; then
  ok "A4: 保護判定 block（ff-ace-protection-probe マーカー）を持つ（tests/ace-curate-commit が抽出する）"
else
  bad "A4: 保護判定 block のマーカーが無い"
fi

# 完了報告の「主要コミット」欄は precheck の PR_COMMITS を貼る欄（記憶から hash を書かせない）
CLOSE_SKILL="$SKILLS_DIR/close-issue/SKILL.md"
if has_text "$(cat "$TARGET")" "PR_COMMITS=<短縮 hash> <件名>" && has_text "$(cat "$PRECHECK_TARGET")" "printf 'PR_COMMITS=%s"; then
  ok "A5: finish.sh が PR_COMMITS の出力契約（ヘッダ）と出力行を持つ"
else
  bad "A5: finish.sh に PR_COMMITS の出力契約または出力行が無い"
fi
CLOSE_SKILL_TEXT="$(cat "$CLOSE_SKILL" 2>/dev/null || true)"
if has_text "$CLOSE_SKILL_TEXT" "主要コミット: <手順 1 の PR_COMMITS をそのまま貼る>" \
  && has_text "$CLOSE_SKILL_TEXT" "主要コミット: <手順 7 の PR_COMMITS をそのまま貼る>" \
  && has_text "$CLOSE_SKILL_TEXT" '主要コミット欄は `PR_COMMITS` の行を貼り、**自分で hash を書かない**（`KEYWORD_INSPECTED` と同じ' \
  && ! has_text "$CLOSE_SKILL_TEXT" "主要コミット: <hash>"; then
  ok "A6: close-issue の完了報告（手順 6・8）の主要コミット欄は PR_COMMITS の転記で、自分で hash を書かない（KEYWORD_INSPECTED と同じ型）"
else
  bad "A6: close-issue の主要コミット欄が PR_COMMITS の転記になっていない（手書きの <hash> 欄が残る、または規定が無い）"
fi

# ── fixture: plugin root の写し（委譲先を stub に差し替えられるように） ─────────
ROOT="$TMP/root"
mkdir -p "$ROOT/.claude-plugin" "$ROOT/scripts/lib" "$ROOT/tests/lib"
ROOT_P="$(cd "$ROOT" && pwd -P)"
cp "$PLUGIN_ROOT/.claude-plugin/plugin.json" "$ROOT/.claude-plugin/plugin.json"
for f in "$PLUGIN_ROOT"/scripts/*.sh; do cp "$f" "$ROOT/scripts/"; done
for f in "$PLUGIN_ROOT"/scripts/lib/*; do cp "$f" "$ROOT/scripts/lib/"; done
cp "$PLUGIN_ROOT/tests/lib/review-round-counter.sh" "$ROOT/tests/lib/"
mkdir -p "$ROOT/scripts/decision-tree"
cp "$PLUGIN_ROOT/scripts/decision-tree/route.sh" "$PLUGIN_ROOT/scripts/decision-tree/tree.tsv" "$ROOT/scripts/decision-tree/"
FINISH="$ROOT/scripts/finish.sh"
chmod +x "$FINISH"

# ── fixture: stub gh ───────────────────────────────────────────────────────────
BIN="$TMP/bin"
mkdir -p "$BIN"
cat >"$BIN/gh" <<'STUB'
#!/usr/bin/env bash
# テスト用 stub gh。環境で応答を切り替える:
#   STUB_GH_DOWN=1     … すべて「接続できない」で失敗（gh 不通）
#   STUB_PR_MISSING=1  … pr view が PullRequest 不在で失敗
#   STUB_PR_CREATE_FAIL=1 … pr create だけ失敗（未知の値は非 0）
#   STUB_PR_UNKNOWN_FIELD=1 … pr view が未知の JSON field で失敗（古い gh）
#   --version              … 常に stub の版を出す（STUB_GH_DOWN=1 ではこの前に失敗する）
#   STUB_PR_JSON=<path>… pr view が返す JSON（--jq があればそれで引く）
#   STUB_MERGEABLE_SEQ_DIR=<dir> … pr view --json mergeable,mergeStateStatus の呼び出しごとに count+1 番目の <n>.json を返す
#   STUB_CHECKS_FAIL=1 … pr checks --watch が失敗（実値は PR JSON に従う）
#   STUB_CHECKS_DOWN=1 … pr checks と checks の再取得が失敗（取得不能）
#   STUB_CHECKS_TIMEOUT=1 … watch が通信エラーで失敗（実値は PR JSON に従う）
#   STUB_CHECKS_TIMEOUT_ONCE=<path> … 最初の watch だけ通信エラーで失敗
#   STUB_PR_JSON_AFTER=<path> … pr checks の待機中に PR が編集された体で、STUB_PR_JSON を差し替える
#   STUB_ISSUE_MISSING_NUMBERS=" 10 " … 空白で挟んだ番号の issue view が失敗（--json comments は通る。Closes の番号に使うと rc 2）
#   STUB_ISSUE_COMMENTS_FILE=<path> … issue view --json comments が返す JSON（未設定は 0 件）
#   STUB_ISSUE_COMMENTS_MISSING=1   … issue view --json comments だけ失敗（本文の取得は通る）
#   STUB_CLASSIC=200|true|false|404|500 / STUB_RULESETS=true|false|500 … api の保護判定
#   STUB_THREADS_JSON=<path> … api graphql（reviewThreads）が返す JSON（未設定ならスレッド 0 件）
#   STUB_THREADS_DOWN=1     … api graphql だけ「接続できない」で失敗（他は到達できる）
#   STUB_THREADS_BROKEN=1   … api graphql が nodes を持たない応答を返す（解釈不能）
#   STUB_THREADS_JSON_PAGE2=<path> … 引数に after= が付いた 2 ページ目の呼び出しで返す JSON
printf '%s\n' "$*" >>"${STUB_LOG:?}"
if [ "${STUB_GH_DOWN:-0}" = "1" ]; then
  echo "error connecting to api.github.com" >&2
  exit 1
fi
if [ "${1:-}" = "--version" ]; then
  echo "gh version 2.45.0-stub (2024-01-01)"
  exit 0
fi
case "$1 $2" in
  "pr view")
    if [ "${STUB_GRAPHQL_403:-0}" = "1" ]; then
      echo "HTTP 403: GitHub GraphQL is not available from Claude Code sessions; use the REST API (gh api repos/{owner}/{repo}/...)" >&2
      exit 1
    fi
    if [ "${STUB_PR_UNKNOWN_FIELD:-0}" = "1" ]; then
      printf 'Unknown JSON field: "closingIssuesReferences"\nAvailable fields:\n  number\n  state\n' >&2
      exit 1
    fi
    if [ "${STUB_CHECKS_DOWN:-0}" = "1" ] && [ "$5" = "statusCheckRollup" ]; then
      echo "error connecting to api.github.com" >&2; exit 1
    fi
    if [ "${STUB_PR_MISSING:-0}" = "1" ]; then
      echo "GraphQL: Could not resolve to a PullRequest with the number of $3. (repository.pullRequest)" >&2
      exit 1
    fi
    if [ -n "${STUB_MERGEABLE_SEQ_DIR:-}" ] && [ "${5:-}" = "mergeable,mergeStateStatus" ]; then
      seq_n=0
      [ -f "$STUB_MERGEABLE_SEQ_DIR/count" ] && seq_n="$(cat "$STUB_MERGEABLE_SEQ_DIR/count")"
      seq_n=$((seq_n + 1))
      printf '%s\n' "$seq_n" >"$STUB_MERGEABLE_SEQ_DIR/count"
      if [ -f "$STUB_MERGEABLE_SEQ_DIR/${seq_n}.fail" ]; then
        cat "$STUB_MERGEABLE_SEQ_DIR/${seq_n}.fail" >&2
        exit 1
      fi
      cat "$STUB_MERGEABLE_SEQ_DIR/${seq_n}.json"
      exit 0
    fi
    if [ -n "${STUB_PR_SEQ_DIR:-}" ] && [ "${5:-}" != "statusCheckRollup" ] && [ "${5:-}" != "mergeable,mergeStateStatus" ]; then
      seq_n=0
      [ -f "$STUB_PR_SEQ_DIR/count" ] && seq_n="$(cat "$STUB_PR_SEQ_DIR/count")"
      seq_n=$((seq_n + 1))
      printf '%s\n' "$seq_n" >"$STUB_PR_SEQ_DIR/count"
      if [ -f "$STUB_PR_SEQ_DIR/${seq_n}.fail" ]; then
        cat "$STUB_PR_SEQ_DIR/${seq_n}.fail" >&2
        exit 1
      fi
      if [ -f "$STUB_PR_SEQ_DIR/${seq_n}.hook" ]; then
        bash "$STUB_PR_SEQ_DIR/${seq_n}.hook" >/dev/null 2>&1 || true
      fi
      if [ -f "$STUB_PR_SEQ_DIR/${seq_n}.json" ]; then
        cat "$STUB_PR_SEQ_DIR/${seq_n}.json"
        exit 0
      fi
    fi
    jq_expr=""
    while [ $# -gt 0 ]; do
      case "$1" in --jq) jq_expr="$2"; shift 2 ;; *) shift ;; esac
    done
    if [ -n "$jq_expr" ]; then jq -r "$jq_expr" "${STUB_PR_JSON:?}"; else cat "${STUB_PR_JSON:?}"; fi
    ;;
  "issue view")
    case "$*" in
      *"--json comments"*)
        if [ "${STUB_ISSUE_COMMENTS_GRAPHQL_403:-0}" = "1" ]; then
          echo "HTTP 403: GitHub GraphQL is not available from Claude Code sessions; use the REST API (gh api repos/{owner}/{repo}/...)" >&2
          exit 1
        fi
        if [ "${STUB_ISSUE_COMMENTS_MISSING:-0}" = "1" ]; then echo "stub: comments unavailable" >&2; exit 1; fi
        if [ -n "${STUB_ISSUE_COMMENTS_DIR:-}" ] && [ -f "${STUB_ISSUE_COMMENTS_DIR}/${3##*/}.json" ]; then
          cat "${STUB_ISSUE_COMMENTS_DIR}/${3##*/}.json"
        elif [ -n "${STUB_ISSUE_COMMENTS_FILE:-}" ]; then
          cat "$STUB_ISSUE_COMMENTS_FILE"
        else
          echo '{"comments":[]}'
        fi
        exit 0 ;;
    esac
    if [ "${STUB_ISSUE_GRAPHQL_403:-0}" = "1" ]; then
      echo "HTTP 403: GitHub GraphQL is not available from Claude Code sessions; use the REST API (gh api repos/{owner}/{repo}/...)" >&2
      exit 1
    fi
    if [ "${STUB_ISSUE_MISSING:-0}" = "1" ]; then
      echo "Could not resolve to an issue" >&2
      exit 1
    fi
    case "${STUB_ISSUE_MISSING_NUMBERS:-}" in
      *" ${3##*/} "*) echo "Could not resolve to an issue" >&2; exit 1 ;;
    esac
    stub_issue_state="${STUB_ISSUE_STATE:-OPEN}"
    if [ -n "${STUB_ISSUE_STATE_DIR:-}" ] && [ -f "${STUB_ISSUE_STATE_DIR}/${3##*/}.state" ]; then
      stub_issue_state="$(cat "${STUB_ISSUE_STATE_DIR}/${3##*/}.state" | tr -d '\r\n')"
    fi
    if [ -n "${STUB_ISSUE_BODY_DIR:-}" ] && [ -f "${STUB_ISSUE_BODY_DIR}/${3##*/}.md" ]; then
      jq -n --rawfile body "${STUB_ISSUE_BODY_DIR}/${3##*/}.md" --arg state "$stub_issue_state" '{body:$body, state:$state}'
    elif [ -n "${STUB_ISSUE_BODY_FILE:-}" ]; then
      jq -n --rawfile body "$STUB_ISSUE_BODY_FILE" --arg state "$stub_issue_state" '{body:$body, state:$state}'
    else
      jq -n --arg body "${STUB_ISSUE_BODY-}" --arg state "$stub_issue_state" '{body:$body, state:$state}'
    fi
    ;;
  "repo view")
    if [ "${4:-}" = nameWithOwner,url ]; then
      if [ -n "${STUB_REPO_JSON:-}" ]; then cat "$STUB_REPO_JSON"; else echo '{"nameWithOwner":"owner/repo","url":"https://github.com/owner/repo"}'; fi
    else
      echo "owner/repo"
    fi ;;

  "pr checks")
    if [ -n "${STUB_PR_JSON_AFTER:-}" ]; then cp "$STUB_PR_JSON_AFTER" "${STUB_PR_JSON:?}"; fi
    if [ "${STUB_CHECKS_DOWN:-0}" = "1" ]; then echo "error connecting to api.github.com" >&2; exit 1; fi
    if [ "${STUB_CHECKS_TIMEOUT_ONCE:-}" != "" ] && [ ! -f "$STUB_CHECKS_TIMEOUT_ONCE" ]; then
      : >"$STUB_CHECKS_TIMEOUT_ONCE"; echo 'Post "https://api.github.com/graphql": operation timed out' >&2; exit 1
    fi
    if [ "${STUB_CHECKS_TIMEOUT:-0}" = "1" ]; then echo 'Post "https://api.github.com/graphql": operation timed out' >&2; exit 1; fi
    if [ "${STUB_CHECKS_FAIL:-0}" = "1" ]; then echo "X  lint  fail  1m" >&2; exit 1; fi
    echo "✓  lint  pass  1m"
    ;;
  "pr list")
    if [ "${STUB_OPEN_PRS_GRAPHQL_403:-0}" = "1" ]; then
      echo "HTTP 403: GitHub GraphQL is not available from Claude Code sessions; use the REST API (gh api repos/{owner}/{repo}/...)" >&2
      exit 1
    fi
    if [ "${STUB_OPEN_PRS_FAIL:-0}" = "1" ]; then
      echo "stub: open PR list unavailable" >&2
      exit 1
    fi
    if [ -n "${STUB_OPEN_PRS_JSON:-}" ]; then cat "$STUB_OPEN_PRS_JSON"; else echo '[]'; fi
    ;;
  "pr create")
    case "${STUB_PR_CREATE_FAIL:-0}" in
      0) echo "https://github.com/owner/repo/pull/99" ;;
      1) echo "stub: PR create failure" >&2; exit 1 ;;
      *) echo "stub: unknown STUB_PR_CREATE_FAIL" >&2; exit 97 ;;
    esac ;;
  "run list") echo '[]' ;;
  "api "*)
    path="$2"
    if [ "$path" = --hostname ] && [ -n "${STUB_CCR_DIR:-}" ]; then
      case "${!#}" in
        */ccr/review_threads\?*)
          if [ -f "$STUB_CCR_DIR/status-after-threads.json" ]; then
            cp "$STUB_CCR_DIR/status-after-threads.json" "$STUB_CCR_DIR/status.json" || exit 1
          fi
          cat "$STUB_CCR_DIR/threads.json" || exit 1
          if [ -f "$STUB_CCR_DIR/reopened.json" ]; then
            mv "$STUB_CCR_DIR/reopened.json" "$STUB_CCR_DIR/threads.json" || exit 1
          fi ;;
        */check-suites\?*)        cat "$STUB_CCR_DIR/suites.json" ;;
        */check-runs\?*)          cat "$STUB_CCR_DIR/checks.json" ;;
        */status\?*)              cat "$STUB_CCR_DIR/status.json" ;;
        */commits\?*)             cat "$STUB_CCR_DIR/commits.json" ;;
        */files\?*)               echo '[[{"filename":"x.txt"}]]' ;;
        */timeline\?*)            cat "$STUB_CCR_DIR/timeline.json" ;;
        */comments\?*)            cat "$STUB_CCR_DIR/comments.json" ;;
        */pulls/*)                 cat "$STUB_CCR_DIR/pr.json" ;;
        repos/OWNER/REPO/issues/*) cat "$STUB_CCR_DIR/linked.json" ;;
        repos/owner/repo)          echo '{"full_name":"owner/repo","html_url":"https://github.com/owner/repo"}' ;;
        *) exit 1 ;;
      esac
      exit $?
    fi
    if [ "$path" = --hostname ]; then
      path="${4:-}"
    fi
    case "$path" in
      graphql)
        if [ "${STUB_THREADS_DOWN:-0}" = "1" ]; then echo "error connecting to api.github.com" >&2; exit 1; fi
        if [ "${STUB_THREADS_BROKEN:-0}" = "1" ]; then echo '{"data":{"repository":{"pullRequest":null}}}'; exit 0; fi
        case "$*" in *after=*) if [ -n "${STUB_THREADS_JSON_PAGE2:-}" ]; then cat "$STUB_THREADS_JSON_PAGE2"; exit 0; fi ;; esac
        if [ -n "${STUB_THREADS_JSON:-}" ]; then cat "$STUB_THREADS_JSON"; exit 0; fi
        echo '{"data":{"repository":{"pullRequest":{"author":{"login":"alice"},"reviewThreads":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}}' ;;
      rate_limit)
        if [ "${STUB_CHECKS_DOWN:-0}" = "1" ]; then echo "error connecting to api.github.com" >&2; exit 1; fi
        echo 5000 ;;
      */branches/*/protection)
        if [ -n "${STUB_PROTECTED_REPO:-}" ]; then
          case "$path" in
            "repos/${STUB_PROTECTED_REPO}/"*) echo 'true'; exit 0 ;;
            *) echo 'false'; exit 0 ;;
          esac
        fi
        case "${STUB_CLASSIC:-404}" in
          200) echo '{}'; exit 0 ;;
          true) echo 'true'; exit 0 ;;
          false) echo 'false'; exit 0 ;;
          500) echo "gh: HTTP 500: internal server error" >&2; exit 1 ;;
          *) echo "gh: HTTP 404: not found" >&2; exit 1 ;;
        esac ;;
      */rules/branches/*)
        case "${STUB_RULESETS:-false}" in
          500) echo "gh: HTTP 500: internal server error" >&2; exit 1 ;;
          *) echo "${STUB_RULESETS:-false}" ;;
        esac ;;
      repos/*/pulls\?state=open*)
        if [ "${STUB_REST_FAIL:-0}" = "1" ]; then echo "gh: HTTP 500: rest unavailable" >&2; exit 1; fi
        if [ -n "${STUB_REST_OPEN_PRS_JSON:-}" ]; then cat "$STUB_REST_OPEN_PRS_JSON"; exit 0; fi
        echo '[]'; exit 0 ;;
      repos/*/pulls/[0-9]*)
        if [ "${STUB_REST_FAIL:-0}" = "1" ]; then echo "gh: HTTP 500: rest unavailable" >&2; exit 1; fi
        if [ -n "${STUB_REST_PR_JSON:-}" ]; then cat "$STUB_REST_PR_JSON"; exit 0; fi
        echo "gh: HTTP 404: Not Found" >&2; exit 1 ;;
      repos/*/issues/[0-9]*/comments*)
        if [ "${STUB_REST_FAIL:-0}" = "1" ]; then echo "gh: HTTP 500: rest unavailable" >&2; exit 1; fi
        if [ "${STUB_REST_COMMENTS_OVERFLOW:-0}" = "1" ]; then
          jq -n '[range(0; 100) | {body: ("comment-" + tostring)}]'
          exit 0
        fi
        if [ -n "${STUB_REST_COMMENTS_JSON:-}" ]; then cat "$STUB_REST_COMMENTS_JSON"; exit 0; fi
        echo '[]'; exit 0 ;;
      repos/*/issues/[0-9]*)
        if [ "${STUB_REST_FAIL:-0}" = "1" ]; then echo "gh: HTTP 500: rest unavailable" >&2; exit 1; fi
        if [ -n "${STUB_REST_ISSUE_JSON:-}" ]; then cat "$STUB_REST_ISSUE_JSON"; exit 0; fi
        echo "gh: HTTP 404: Not Found" >&2; exit 1 ;;
      *) echo "unhandled gh api path: $path" >&2; exit 1 ;;
    esac
    ;;
  *) echo "unhandled gh invocation: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$BIN/gh"
export STUB_LOG="$TMP/gh-calls.log"
: >"$STUB_LOG"

# ── fixture: bare origin + clone（develop が default、feature/#7-x に 1 コミット） ──
# 番号は変数で持つ（公開ミラーへ同期される test の追加行に bare な Issue / PR 参照を書かない）
PRN=7; REFN=9; MISSN=999
g() { git -c commit.gpgsign=false -c user.email=t@example.com -c user.name=T -c init.defaultBranch=develop "$@"; }
WORK="$TMP/work"
setup_failed=0
g init -q --bare "$TMP/origin.git" >/dev/null 2>&1 || setup_failed=1
g clone -q "$TMP/origin.git" "$WORK" >/dev/null 2>&1 || setup_failed=1
( cd "$WORK" \
  && printf 'seed\n' >seed.txt && mkdir -p docs/08-knowledge \
  && printf '# obs\n' >docs/08-knowledge/OBSERVATIONS.md && printf '# pb\n' >docs/08-knowledge/PLAYBOOK.md \
  && g add -A >/dev/null 2>&1 && g commit -qm seed >/dev/null 2>&1 \
  && g push -q origin develop >/dev/null 2>&1 \
  && g checkout -q -b 'feature/#7-x' >/dev/null 2>&1 \
  && printf 'x\n' >x.txt && g add x.txt >/dev/null 2>&1 \
  && g commit -qm "fix: #${REFN} x" -m 'body' >/dev/null 2>&1 \
  && g push -q -u origin 'feature/#7-x' >/dev/null 2>&1 ) || setup_failed=1
g -C "$WORK" remote set-head origin develop >/dev/null 2>&1 || setup_failed=1
if [ "$setup_failed" -ne 0 ]; then
  echo "✗ git fixture を構築できません（振る舞いの実測が 1 件も成立していません）" >&2
  exit 1
fi
HEAD_OID="$(g -C "$WORK" rev-parse HEAD)"
BASE_OID="$(g -C "$WORK" rev-parse origin/develop)"

# PR JSON を組み立てる: <body> <statusCheckRollup JSON>
write_pr_json() {
  local files_json='[{"path":"x.txt"}]' closing_refs_json='null'
  [ -z "${PR_FILES_JSON:-}" ] || files_json="$PR_FILES_JSON"
  [ -z "${PR_CLOSING_REFS_JSON:-}" ] || closing_refs_json="$PR_CLOSING_REFS_JSON"
  jq -n --arg body "$1" --arg head "$HEAD_OID" --arg base "$BASE_OID" --argjson rollup "$2" --argjson number "$PRN" --argjson cross "${PR_CROSS:-false}" \
    --argjson files "$files_json" --argjson closing_override "$closing_refs_json" \
    --arg title "${PR_TITLE:-feat(#${PRN}): x}" --arg headline "${PR_HEADLINE:-fix: #${REFN} x}" --arg cbody "${PR_COMMIT_BODY:-body}" \
    --arg head_ref "${PR_HEAD_REF:-feature/#7-x}" --arg base_ref "${PR_BASE_REF:-develop}" \
    --arg mergeable "${PR_MERGEABLE:-MERGEABLE}" --arg merge_state "${PR_MERGE_STATE_STATUS:-CLEAN}" '{
    number: $number, state: "OPEN", isDraft: false, headRefName: $head_ref, headRefOid: $head, baseRefOid: $base, isCrossRepository: $cross,
    baseRefName: $base_ref, title: $title, body: $body,
    closingIssuesReferences: (if $closing_override != null then $closing_override elif ($body | test("Closes")) then [{url: ("https://github.com/owner/repo/issues/" + ($number | tostring))}] else [] end),
    commits: [{oid: $head, messageHeadline: $headline, messageBody: $cbody}],
    statusCheckRollup: $rollup, additions: 20, deletions: 3, files: $files,
    mergeable: $mergeable, mergeStateStatus: $merge_state
  }' >"$TMP/pr.json"
}
export STUB_PR_JSON="$TMP/pr.json"

RC=0; OUT=""; ERR=""
run_finish() { # <cwd> <args...>
  local cwd="$1"; shift
  RC=0
  OUT="$( cd "$cwd" && PATH="$BIN:$PATH" bash "$FINISH" "$@" 2>"$TMP/err" )" || RC=$?
  ERR="$(cat "$TMP/err")"
}

# shellcheck source=merge-delete-cases.sh
. "$SCRIPT_DIR/merge-delete-cases.sh"
# shellcheck source=protected-head-cases.sh
. "$SCRIPT_DIR/protected-head-cases.sh"
# shellcheck source=post-merge-cases.sh
. "$SCRIPT_DIR/post-merge-cases.sh"
# shellcheck source=security-record-cases.sh
. "$SCRIPT_DIR/security-record-cases.sh"
# shellcheck source=cross-model-reprobe-cases.sh
. "$SCRIPT_DIR/cross-model-reprobe-cases.sh"
# shellcheck source=mergeable-cases.sh
. "$SCRIPT_DIR/mergeable-cases.sh"
# shellcheck source=other-open-prs-cases.sh
. "$SCRIPT_DIR/other-open-prs-cases.sh"
# shellcheck source=refs-effort-head-sync-cases.sh
. "$SCRIPT_DIR/refs-effort-head-sync-cases.sh"
_ff_finish_precheck_guards
_ff_finish_repository_url_guards

# ── B. precheck の前提崩れ（判定不能を名指しした非 0 と復帰手段） ─────────────
echo
echo "== B. precheck の前提崩れ =="
write_pr_json "Closes #${PRN}" '[]'
STUB_PR_MISSING=1 run_finish "$WORK" precheck "$MISSN"
if [ "$RC" -eq 2 ] && has_text "$ERR" "判定不能: PR #${MISSN} が見つかりません" && has_text "$ERR" "復帰:"; then
  ok "B1: PR 不在は rc 2 で PR を名指しし、復帰手段を出す"
else
  bad "B1: PR 不在の扱いが違う（rc=${RC}）: ${ERR}"
fi
STUB_GH_DOWN=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_text "$ERR" "gh 不通" && has_text "$ERR" "復帰:"; then
  ok "B2: gh 不通は rc 2 で gh を名指しし、復帰手段を出す"
else
  bad "B2: gh 不通の扱いが違う（rc=${RC}）: ${ERR}"
fi
STUB_PR_UNKNOWN_FIELD=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_text "$ERR" "Unknown JSON field" && has_text "$ERR" "使った gh: ${BIN}/gh" \
  && has_text "$ERR" "gh version 2.45.0-stub" && has_text "$ERR" "復帰:" && ! has_text "$OUT" "PR_STATE="; then
  ok "B2b: 未知の JSON field で落ちた gh は rc 2 で、使った gh のパスと gh --version を名指しし、PR_STATE= を出さない"
else
  bad "B2b: 未知の JSON field の扱いが違う（rc=${RC}）: err=${ERR} out=${OUT}"
fi
if has_text "$ERR" "Program Files"; then
  bad "B2b: 復帰文が Program Files の gh を PATH の先頭へ置く回避を次の一手にしている: ${ERR}"
else
  ok "B2b: 復帰文は Program Files の gh を PATH の先頭へ置く回避を次の一手にしない"
fi
RC=0; ERR="$( cd "$WORK" && PATH="$NOGH_BIN" bash "$FINISH" precheck 7 2>&1 >/dev/null )" || RC=$?
if [ "$RC" -eq 2 ] && has_text "$ERR" "gh が見つかりません"; then
  ok "B3: gh が PATH に無ければ rc 2 で名指しする"
else
  bad "B3: gh 不在の扱いが違う（rc=${RC}）: ${ERR}"
fi
run_finish "$WORK" precheck abc
if [ "$RC" -eq 2 ] && has_text "$ERR" "PR 番号が数字ではありません"; then
  ok "B4: PR 番号でない引数は rc 2"
else
  bad "B4: 不正な PR 番号の扱いが違う（rc=${RC}）"
fi
run_finish "$WORK" precheck 7 --subject only
if [ "$RC" -eq 2 ] && has_text "$ERR" "--subject と --body は両方渡す"; then
  ok "B5: --subject だけ渡すと rc 2（片方だけだと供給源がリポジトリ設定へ戻る）"
else
  bad "B5: --subject 片方だけの扱いが違う（rc=${RC}）"
fi

B5B_ISSUE_NO=42
run_finish "$WORK" precheck 7 --subject "" --body "Refs #${B5B_ISSUE_NO}"
if [ "$RC" -eq 2 ] && has_text "$ERR" "--subject が空" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "B5b: 空subjectはghの既定へ戻るため明示safeとして受理しない"
else
  bad "B5b: 空subjectの拒否が不成立（rc=${RC}）"
fi

# 対象 Issue が無い（Closes 群・Refs 群とも空）: checks 登録があっても待たず、以降を実行しない
PR_TITLE="chore: update # heading" PR_HEADLINE="chore: trim heading" \
  write_pr_json "color: #${MISSN}; background-color: #${MISSN}${MISSN}; CSS: #${MISSN}abc; section: guide.md#${MISSN}" \
    '[{"name":"lint","conclusion":"SUCCESS"}]'
: >"$STUB_LOG"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=no-target" && ! has_line "$OUT" "CLOSES=" && ! has_line "$OUT" "REFS=" \
  && ! has_line "$OUT" "CHECKS=" && ! has_line "$OUT" "FRESH_STATUS=" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" \
  && ! awk 'index($0, "pr checks") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "B6: 対象 Issue が無ければ PRECHECK=no-target で rc 0、checks の待機・鮮度照合・merge コマンド生成へ進まない"
else
  bad "B6: 対象なしの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

assert_missing_issue_link() { # <case> <expected number>
  local case_id="$1" issue_no="$2"
  : >"$STUB_LOG"
  run_finish "$WORK" precheck "$PRN"
  if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && ! has_line "$OUT" "PRECHECK=no-target" \
    && has_text "$ERR" "候補があります（#${issue_no}）" \
    && has_text "$ERR" "Refs #${issue_no} または Closes #${issue_no}" \
    && ! has_line "$OUT" "CLOSES=" && ! has_line "$OUT" "REFS=" && ! has_line "$OUT" "AC_UNCHECKED=" \
    && ! has_line "$OUT" "CHECKS=" && ! has_line "$OUT" "REVIEW_THREADS=" && ! has_line "$OUT" "FRESH_STATUS=" \
    && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" && ! awk '/^(pr checks|issue |api )/{f=1} END{exit f ? 0 : 1}' "$STUB_LOG"; then
    ok "${case_id}: 候補を対象に入れず、参照行の追記を案内して止まる"
  else
    bad "${case_id}: 参照行の不足を止められない（rc=${RC}）: ${OUT} / ${ERR}"
  fi
}

PR_TITLE="chore: update heading" PR_HEADLINE="chore: trim heading" \
  write_pr_json "#${REFN}の AC を一部対応。補足は #${REFN} を参照。" '[{"name":"lint","conclusion":"SUCCESS"}]'
assert_missing_issue_link B6a "$REFN"
PR_TITLE="chore: update heading" PR_HEADLINE="chore: trim heading" \
  write_pr_json "Background: #${MISSN}" '[]'
assert_missing_issue_link B6a2 "$MISSN"
PR_TITLE="chore: update heading" PR_HEADLINE="fix: trim heading (Refs #${REFN})" \
  write_pr_json "no issue reference" '[]'
assert_missing_issue_link B6b "$REFN"
PR_TITLE="docs: #${MISSN} の補足" PR_HEADLINE="docs: trim heading" \
  write_pr_json "no issue reference" '[]'
assert_missing_issue_link B6c "$MISSN"

# 複数候補のうちどの番号が対象かは担当が確認する。先頭番号を追記例へ差し込まない。
PR_TITLE="docs: #${MISSN} の補足" PR_HEADLINE="docs: trim heading" \
  write_pr_json "#${REFN} の AC を一部対応" '[]'
run_finish "$WORK" precheck "$PRN"
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" \
  && has_text "$ERR" "候補があります（#${REFN}, #${MISSN}）" \
  && has_text "$ERR" "Refs #N または Closes #N" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "B6e: 複数の番号を表示し、どれも追記例には採用しない"
else
  bad "B6e: 複数候補の案内が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 走査できない応答を「候補なし」へ倒さない（gh 経路）。
jq '.title = "docs: update heading" | .body = "" | .commits[0].messageHeadline = null' "$TMP/pr.json" >"$TMP/pr-bad-headline.json"
STUB_PR_JSON="$TMP/pr-bad-headline.json" run_finish "$WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && has_text "$ERR" "Issue 参照を確認できません" \
  && ! has_line "$OUT" "PRECHECK=no-target" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "B6d: コミット件名が読めない応答は検査不成立"
else
  bad "B6d: コミット件名が読めない応答の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[]'
: >"$STUB_LOG"

# ── C. precheck: Closes 運用・記録不在 ────────────────────────────────────────
echo
echo "== C. precheck: Closes 運用 =="
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=yes" \
  && has_text "$OUT" "FRESH_REASON=実測対象の記録がありません" && has_text "$ERR" "判定不能: ゲート実測鮮度を確定できません" \
  && has_line "$OUT" "PRECHECK=undetermined"; then
  ok "C1: 実測の記録が無い回は rc 2・RERUN_FULL_GATE=yes で判定不能を名指しし、MERGE_COMMAND も出す"
else
  bad "C1: 記録不在の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
if has_text "$OUT" "FRESH_ACTION=別の checkout で既にゲートを回している場合は、再実行せずに先に finish.sh precheck <PR番号> --gate-record <記録のパス>" \
  && has_text "$ERR" "別の checkout に有効な記録がある場合は再実行せずに先に上の FRESH_ACTION（--gate-record）で照合する"; then
  ok "C1b: 記録不在の FRESH_ACTION と stderr 復帰案内が再実行より先に --gate-record 照合を案内する"
else
  bad "C1b: 記録不在の別 checkout 案内が違う: ${OUT} / ${ERR}"
fi
if has_line "$OUT" "CLOSES=owner/repo#7" && ! has_line "$OUT" "REFS=" && has_line "$OUT" "AUTO_CLOSE_UNRELIABLE=0" \
  && has_line "$OUT" "KEYWORD_GATE=none" && has_line "$OUT" "MERGE_MESSAGE_GATE=not-required"; then
  ok "C2: 対象 Issue を Closes 群へ分類し（API ∪ 本文）、Refs 群が無ければ抵触検査を行わない"
else
  bad "C2: Issue の分類が違う: ${OUT}"
fi
if has_line "$OUT" "CHECKS=none" && has_line "$OUT" "CHECKS_REPORT=この PR に登録された checks は無い。マージ可否はローカル全件ゲート + 鮮度照合で判定する" \
  && ! awk 'index($0, "pr checks") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "C3: statusCheckRollup が空なら checks を待たず（gh pr checks を呼ばず）報告文言だけを出す"
else
  bad "C3: checks 無しの分岐が違う: ${OUT}"
fi
if has_line "$OUT" "DELETE_BRANCH_MODE=delete-branch" && has_text "$OUT" "gh pr merge 7 --repo 'https://github.com/owner/repo' --squash --match-head-commit ${HEAD_OID} --delete-branch" \
  && ! has_text "$OUT" "git push origin --delete"; then
  ok "C4: base / head を別 worktree が保持していなければ --delete-branch 付きの merge コマンド"
else
  bad "C4: merge コマンドが違う: ${OUT}"
fi
# 未チェックの受け入れ条件。既定の stub 本文は空（0 件）なので、ここだけ本文を差し替える。
printf '%s\n' '- [x] done' >"$TMP/u0-body.md"
printf '%s\n' '```' '- [ ] fenced' '```' '- [x] also' >>"$TMP/u0-body.md"
STUB_ISSUE_BODY_FILE="$TMP/u0-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "AC_UNCHECKED_COUNT=0" && has_line "$OUT" "PRECHECK=undetermined" \
  && has_text "$OUT" "MERGE_COMMAND_BEGIN" \
  && ! awk 'index($0, "AC_UNCHECKED=") == 1 && index($0, "AC_UNCHECKED_COUNT=") != 1 { f = 1 } END { exit f ? 0 : 1 }' <<<"$OUT"; then
  ok "U0: 未チェック 0 件（チェック済みとフェンス内）は止めず、記録不在の MERGE_COMMAND を出す"
else
  bad "U0: 未チェック 0 件の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1-body.md" <<'BODY'
- [x] done
* [ ] star
<!--
- [ ] in comment
-->
```
- [ ] fenced
```
- [ ] real one
BODY
: >"$STUB_LOG"
STUB_ISSUE_BODY_FILE="$TMP/u1-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_UNCHECKED_COUNT=1" \
  && has_line "$OUT" "AC_UNCHECKED=owner/repo#7	- [ ] real one" \
  && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=0" && ! has_text "$ERR" "あわせて" \
  && has_text "$ERR" "チェック" && has_text "$ERR" "Refs" && has_text "$ERR" "--ack-unchecked"; then
  ok "U1: Closes 対象の未チェックは rc 1 で止め、フェンスとコメントは数えず、次の一手を出す"
else
  bad "U1: 未チェックの停止が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
if awk '
  /未チェックなら precheck は 1 回で止まる/ && /EFFORT 行でチェックと実績を 1 回編集し再実行/ { seen = NR }
  /^### 1\. 固定手順の実行/ { if (seen && seen < NR) ok = 1 }
  END { exit ok ? 0 : 1 }
' "$CLOSE_SKILL" && has_text "$CLOSE_SKILL_TEXT" "本文は**この 1 回にまとめる**（例外は 5b）"; then
  ok "U1-order: 停止時の EFFORT 行でチェックと実績を 1 回編集する案内が手順 1 の見出しより前にあり、1 回にまとめる文は残る"
else
  bad "U1-order: 手順の案内か、1 回にまとめる文が違う"
fi
cat >"$TMP/u1d-body.md" <<'BODY'
- [ ] real one
<!-- ff-effort:begin -->
- effort_unit: h
- effort_human_planned: 8.0h
- effort_ai_planned: 2.5h
- effort_ai_actual: (未記入)
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1d-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_UNCHECKED_COUNT=1" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=1" \
  && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" \
  && has_text "$ERR" "effort_ai_actual" && has_text "$ERR" "チェック" && has_text "$ERR" "1 回の本文編集"; then
  ok "U1d: 未チェックと未記入の実績は 1 回の停止で両方を案内する"
else
  bad "U1d: 同時案内が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1e-body.md" <<'BODY'
- [x] done
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: (未記入)
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1e-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "AC_UNCHECKED_COUNT=0" && has_line "$OUT" "PRECHECK=undetermined" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=1" \
  && has_text "$OUT" "MERGE_COMMAND_BEGIN" && ! has_text "$ERR" "あわせて"; then
  ok "U1e: 実績だけの未記入は止めず、行は出して MERGE_COMMAND を残す"
else
  bad "U1e: 実績だけの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1f-body.md" <<'BODY'
- [ ] real one
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: 1.2h
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1f-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=0" \
  && ! awk 'index($0, "EFFORT_ACTUAL_MISSING=") == 1 && index($0, "EFFORT_ACTUAL_MISSING_COUNT=") != 1 { f = 1 } END { exit f ? 0 : 1 }' <<<"$OUT" \
  && ! has_text "$ERR" "あわせて" && has_text "$ERR" "チェック" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1f: 記入済みの実績は未チェックの案内に混ぜない"
else
  bad "U1f: 記入済みの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1g-body.md" <<'BODY'
- [ ] real one
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: (未記入)
- effort_ai_actual: (未記入)
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1g-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=0" \
  && ! awk 'index($0, "EFFORT_ACTUAL_MISSING=") == 1 && index($0, "EFFORT_ACTUAL_MISSING_COUNT=") != 1 { f = 1 } END { exit f ? 0 : 1 }' <<<"$OUT" \
  && ! has_text "$ERR" "あわせて"; then
  ok "U1g: キーが重複したブロックは未記入に数えない"
else
  bad "U1g: 書式不正を未記入に数えている（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1h-body.md" <<'BODY'
- [ ] real one
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: （未記入）
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1h-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=0" \
  && ! awk 'index($0, "EFFORT_ACTUAL_MISSING=") == 1 && index($0, "EFFORT_ACTUAL_MISSING_COUNT=") != 1 { f = 1 } END { exit f ? 0 : 1 }' <<<"$OUT" \
  && ! has_text "$ERR" "あわせて"; then
  ok "U1h: 全角括弧の未記入は書式不正で、未記入の案内にしない"
else
  bad "U1h: 全角括弧を未記入に数えている（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1i-body.md" <<'BODY'
- [ ] real one
<!-- ff-effort:begin -->
- effort_unit: h
- effort_human_planned: 8.0h
- effort_ai_planned: 2.5h
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1i-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_UNCHECKED_COUNT=1" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=1" \
  && has_text "$ERR" "effort_ai_actual" && has_text "$ERR" "1 回の本文編集" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1i: キーが欠落した整ったブロックは未記入として同時案内する"
else
  bad "U1i: キー欠落の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1j-body.md" <<'BODY'
- [ ] real one
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual:
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1j-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=1" \
  && has_text "$ERR" "各対象 Issue" && has_text "$ERR" "1 回の本文編集" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1j: 空の実績は未記入として同時案内する"
else
  bad "U1j: 空の実績の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
mkdir -p "$TMP/u1-multi"
cat >"$TMP/u1-multi/7.md" <<'BODY'
- [ ] item 7
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: (未記入)
<!-- ff-effort:end -->
BODY
cat >"$TMP/u1-multi/8.md" <<'BODY'
- [ ] item 8
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual:
<!-- ff-effort:end -->
BODY
N8=8
write_pr_json "Closes #${PRN}
Closes #${N8}" '[]'
STUB_ISSUE_BODY_DIR="$TMP/u1-multi" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_UNCHECKED_COUNT=2" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#8" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=2" \
  && has_text "$ERR" "各対象 Issue" && has_text "$ERR" "全対象" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1k: 複数 Closes 対象で両方が未記入のとき、全件を EFFORT_ACTUAL_MISSING に出し全対象の編集を案内する"
else
  bad "U1k: 複数 Closes 対象の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1-multi/7.md" <<'BODY'
- [ ] item 7
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: 1.5h
<!-- ff-effort:end -->
BODY
cat >"$TMP/u1-multi/8.md" <<'BODY'
- [x] item 8 done
<!-- ff-effort:begin -->
- effort_unit: h
- effort_ai_actual: (未記入)
<!-- ff-effort:end -->
BODY
STUB_ISSUE_BODY_DIR="$TMP/u1-multi" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_UNCHECKED_COUNT=1" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#8" && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=1" \
  && ! has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" \
  && has_text "$ERR" "effort_ai_actual" && has_text "$ERR" "全対象" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1l: 複数 Closes 対象で片方が未チェック・もう片方が実績未記入でも同時案内する"
else
  bad "U1l: 複数 Closes 対象の混在扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[]'
STUB_ISSUE_BODY_FILE="$TMP/u1d-body.md" run_finish "$WORK" precheck 7 --ack-unchecked 'owner/repo#7'
if [ "$RC" -eq 2 ] && has_line "$OUT" "AC_ACKED=owner/repo#7" && has_line "$OUT" "PRECHECK=undetermined" \
  && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" && has_line "$OUT" "EFFORT_ACTUAL_MISSING_COUNT=1" \
  && has_text "$OUT" "MERGE_COMMAND_BEGIN" && ! has_text "$ERR" "あわせて"; then
  ok "U1m: 未チェックを --ack-unchecked した回は EFFORT_ACTUAL_MISSING を出しつつ実績未記入だけでは止めない"
else
  bad "U1m: ack 併用時の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}
Refs #${REFN}" '[]'
STUB_ISSUE_BODY_FILE="$TMP/u1d-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" \
  && has_line "$OUT" "AC_UNCHECKED_COUNT=1" && has_line "$OUT" "EFFORT_ACTUAL_MISSING=owner/repo#7" \
  && has_text "$ERR" "--subject / --body が無い" && has_text "$ERR" "／さらにCloses 対象の Issue 本文に未チェック" \
  && has_text "$ERR" "effort_ai_actual" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1n: 先行停止（Refs 併用）がある回も未チェックと実績未記入の同時案内を上書きせず併記する"
else
  bad "U1n: 先行停止との併記が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[]'
cat >"$TMP/u1b-body.md" <<'BODY'
```html
<!-- example
```
`<!--` marker
- [ ] after fence
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1b-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_UNCHECKED_COUNT=1" \
  && has_line "$OUT" "AC_UNCHECKED=owner/repo#7	- [ ] after fence" \
  && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1b: フェンス内の未閉鎖コメントとインラインの開始記号は、後続の未チェックを消さない"
else
  bad "U1b: フェンスとコメントの組み合わせが未チェックを消している（rc=${RC}）: ${OUT} / ${ERR}"
fi
cat >"$TMP/u1c-body.md" <<'BODY'
````
```
- [ ] inside longer fence
````
- [ ] after longer fence
BODY
STUB_ISSUE_BODY_FILE="$TMP/u1c-body.md" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_UNCHECKED_COUNT=1" \
  && has_line "$OUT" "AC_UNCHECKED=owner/repo#7	- [ ] after longer fence" \
  && ! has_text "$OUT" "inside longer fence" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U1c: 開始より短いフェンスはコードブロックを閉じず、中の未チェックは数えない"
else
  bad "U1c: 短い終了フェンスがコードブロックを閉じている（rc=${RC}）: ${OUT} / ${ERR}"
fi
printf '%s\n' '- [ ] should-not-fetch' >"$TMP/u2-body.md"
write_pr_json "Refs #${REFN}" '[]'
: >"$STUB_LOG"
STUB_ISSUE_BODY_FILE="$TMP/u2-body.md" run_finish "$WORK" precheck 7
if ! has_line "$OUT" "AC_UNCHECKED" && ! has_line "$OUT" "AC_UNCHECKED_COUNT=" \
  && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=0" \
  && ! awk 'index($0, "--json comments") { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "U2: Refs だけの PR は AC 未チェック検査を行わず、ff-effort 不在ならコメントも取得しない"
else
  bad "U2: Refs だけの PR で未チェック検査または不要なコメント取得が走っている: ${OUT} / $(cat "$STUB_LOG")"
fi
write_pr_json "Closes #${PRN}" '[]'
STUB_ISSUE_BODY_FILE="$TMP/u1-body.md" run_finish "$WORK" precheck 7 --ack-unchecked 'owner/repo#7'
if [ "$RC" -eq 2 ] && has_line "$OUT" "AC_ACKED=owner/repo#7" && has_line "$OUT" "AC_UNCHECKED=owner/repo#7	- [ ] real one" \
  && has_line "$OUT" "PRECHECK=undetermined" && has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U3: --ack-unchecked は未チェック行を残したまま止めず、MERGE_COMMAND を出す"
else
  bad "U3: ack の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
STUB_ISSUE_BODY_FILE="$TMP/u1-body.md" run_finish "$WORK" precheck 7 --ack-unchecked 'owner/repo#8'
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && has_line "$OUT" "AC_ACKED=owner/repo#8" \
  && has_line "$OUT" "AC_UNCHECKED=owner/repo#7	- [ ] real one" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U4: 別 Issue の ack は対象の未チェックを消さない"
else
  bad "U4: 別 Issue の ack が対象を消している（rc=${RC}）: ${OUT} / ${ERR}"
fi
: >"$STUB_LOG"
STUB_ISSUE_MISSING=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_text "$ERR" "取得失敗を未チェック 0 件とは読まない" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U5: Issue 本文の取得失敗は rc 2 で、未チェック 0 件にも MERGE_COMMAND にもしない"
else
  bad "U5: 本文取得失敗の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
_ff_finish_post_merge_cases
_ff_finish_security_record_cases
_ff_finish_cross_model_reprobe_cases
write_pr_json "Closes #${PRN}" '[]'
: >"$STUB_LOG"
FF_MERGE_DELETE_SEPARATE=yes run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && [ ! -s "$STUB_LOG" ] && has_text "$ERR" "FF_MERGE_DELETE_SEPARATE" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U6: FF_MERGE_DELETE_SEPARATE の不正値は gh を呼ぶ前に rc 2"
else
  bad "U6: 不正な FF_MERGE_DELETE_SEPARATE の扱いが違う（rc=${RC} log=$(cat "$STUB_LOG")）: ${ERR}"
fi
: >"$STUB_LOG"
FF_DELETE_PUSH_SKIP_HOOKS=yes run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && [ ! -s "$STUB_LOG" ] && has_text "$ERR" "FF_DELETE_PUSH_SKIP_HOOKS" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "U6b: FF_DELETE_PUSH_SKIP_HOOKS の不正値は gh を呼ぶ前に rc 2（マージ後の /merge-cleanup 失敗を防ぐ）"
else
  bad "U6b: 不正な FF_DELETE_PUSH_SKIP_HOOKS の扱いが違う（rc=${RC} log=$(cat "$STUB_LOG")）: ${ERR}"
fi
FF_MERGE_DELETE_SEPARATE=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "DELETE_BRANCH_MODE=separate-consumer" && has_line "$OUT" "DELETE_BRANCH_NOTE=" \
  && has_text "$OUT" "gh pr merge 7 --repo 'https://github.com/owner/repo' --squash --match-head-commit ${HEAD_OID}" \
  && ! has_text "$OUT" "--delete-branch" && ! has_text "$OUT" "ff-delete-merged-head" \
  && ! has_text "$OUT" "SKIP_SIMPLE_GIT_HOOKS" && ! has_text "$OUT" "HUSKY"; then
  ok "U7: FF_MERGE_DELETE_SEPARATE=1 は gh pr merge だけで、削除とフック回避を付けない"
else
  bad "U7: マージと削除を分ける生成が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[]'
if has_line "$OUT" "EFFORT_7_wallclock_source=reflog" && has_line "$OUT" "EFFORT_7_instruction_bytes=(unmeasured)" \
  && has_line "$OUT" "EFFORT_7_change_class=other"; then
  ok "C5: hook の記録が無い Issue はブランチの reflog で開始を補い、読み込みバイトは (unmeasured)（0 と書かない）・変更クラスを出す"
else
  bad "C5: 工数の出力が違う: ${OUT}"
fi
if has_line "$OUT" "PR_HEAD_OID=${HEAD_OID}" && has_line "$OUT" "PR_BASE_REF=develop" && has_line "$OUT" "TARGET_REPO=owner/repo"; then
  ok "C6: PR の素性（head / base / repo）を出す"
else
  bad "C6: PR の素性が違う: ${OUT}"
fi

# 完了報告の「主要コミット」欄へ貼る PR_COMMITS: git log <base>..<head> と同じ行・同じ順・同じ件数
EXPECT_COMMITS="$(g -C "$WORK" log --format='PR_COMMITS=%h %s' "origin/develop..${HEAD_OID}")"
GOT_COMMITS="$(printf '%s\n' "$OUT" | awk 'index($0, "PR_COMMITS=") == 1')"
EXPECT_COUNT="$(g -C "$WORK" rev-list --count "origin/develop..${HEAD_OID}")"
GOT_COUNT="$(printf '%s\n' "$GOT_COMMITS" | awk 'NF { c++ } END { print c + 0 }')"
if [ -n "$EXPECT_COMMITS" ] && [ "$GOT_COMMITS" = "$EXPECT_COMMITS" ] && [ "$GOT_COUNT" -eq "$EXPECT_COUNT" ] \
  && has_line "$OUT" "PR_COMMITS_SOURCE=git" && has_line "$OUT" "PR_COMMITS=${HEAD_OID:0:7}"; then
  ok "C8: PR_COMMITS は git log origin/<base>..<head> の %h %s と行・順・件数（${EXPECT_COUNT}）まで一致し、出所 git を名指しする"
else
  bad "C8: PR_COMMITS が git log と一致しない（期待 ${EXPECT_COUNT} 行 / 取得 ${GOT_COUNT} 行）: expect=[${EXPECT_COMMITS}] got=[${GOT_COMMITS}]"
fi
# 手元の git log が解決できない回は API の commits で代替し、出所を api と名指しする（空で黙って通さない）
mkdir -p "$TMP/gitlogstub"
REAL_GIT_FOR_LOG="$(command -v git)"
printf '#!/usr/bin/env bash\nif [ "${1:-}" = log ]; then echo "fatal: stub log" >&2; exit 128; fi\nexec "%s" "$@"\n' "$REAL_GIT_FOR_LOG" >"$TMP/gitlogstub/git"
chmod +x "$TMP/gitlogstub/git"
RC=0; OUT="$( cd "$WORK" && PATH="$TMP/gitlogstub:$BIN:$PATH" bash "$FINISH" precheck 7 2>"$TMP/err" )" || RC=$?
ERR="$(cat "$TMP/err")"
if has_line "$OUT" "PR_COMMITS_SOURCE=api" && has_line "$OUT" "PR_COMMITS=${HEAD_OID:0:7} fix: #${REFN} x" \
  && has_text "$ERR" "PR_COMMITS は API の commits から出します"; then
  ok "C9: git log が解決できない回は API の commits で PR_COMMITS を出し、PR_COMMITS_SOURCE=api と stderr で名指しする"
else
  bad "C9: git log 失敗時の PR_COMMITS が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# git log が 0 件で成功した回も git を正本にせず API へ回す
printf '#!/usr/bin/env bash\nif [ "${1:-}" = log ]; then exit 0; fi\nexec "%s" "$@"\n' "$REAL_GIT_FOR_LOG" >"$TMP/gitlogstub/git"
RC=0; OUT="$( cd "$WORK" && PATH="$TMP/gitlogstub:$BIN:$PATH" bash "$FINISH" precheck 7 2>"$TMP/err" )" || RC=$?
ERR="$(cat "$TMP/err")"
if has_line "$OUT" "PR_COMMITS_SOURCE=api" && has_line "$OUT" "PR_COMMITS=${HEAD_OID:0:7} fix: #${REFN} x" && has_text "$ERR" "が 0 件である"; then
  ok "C10: git log が 0 件で成功した回も API で代替し、理由（0 件）を名指しする"
else
  bad "C10: git log 0 件の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# fetch に失敗した回は手元の base が古い可能性があるので git を正本にしない
printf '#!/usr/bin/env bash\nif [ "${1:-}" = fetch ]; then echo "fatal: stub fetch" >&2; exit 128; fi\nexec "%s" "$@"\n' "$REAL_GIT_FOR_LOG" >"$TMP/gitlogstub/git"
RC=0; OUT="$( cd "$WORK" && PATH="$TMP/gitlogstub:$BIN:$PATH" bash "$FINISH" precheck 7 2>"$TMP/err" )" || RC=$?
ERR="$(cat "$TMP/err")"
if has_line "$OUT" "PR_COMMITS_SOURCE=api" && has_text "$ERR" "手元の base が古い可能性がある"; then
  ok "C11: fetch に失敗した回は古い base での git log を正本にせず API で代替する"
else
  bad "C11: fetch 失敗時の PR_COMMITS が git のまま（rc=${RC}）: ${OUT} / ${ERR}"
fi
# git も API も空なら unavailable（PR_COMMITS 行を 0 件で出し、黙って空を正本にしない）
printf '#!/usr/bin/env bash\nif [ "${1:-}" = log ]; then echo "fatal: stub log" >&2; exit 128; fi\nexec "%s" "$@"\n' "$REAL_GIT_FOR_LOG" >"$TMP/gitlogstub/git"
cp "$TMP/pr.json" "$TMP/pr-keep.json"
jq '.commits = []' "$TMP/pr-keep.json" >"$TMP/pr.json"
RC=0; OUT="$( cd "$WORK" && PATH="$TMP/gitlogstub:$BIN:$PATH" bash "$FINISH" precheck 7 2>"$TMP/err" )" || RC=$?
ERR="$(cat "$TMP/err")"
mv "$TMP/pr-keep.json" "$TMP/pr.json"
if has_line "$OUT" "PR_COMMITS_SOURCE=unavailable" && ! has_line "$OUT" "PR_COMMITS=" && has_text "$ERR" "PR_COMMITS を出せません"; then
  ok "C12: git log も API の commits も空なら PR_COMMITS_SOURCE=unavailable で PR_COMMITS を出さず、理由を名指しする"
else
  bad "C12: 取得不能の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 工数の実測記録（hook が書く TSV）があれば読む
STATE="$TMP/state"
mkdir -p "$STATE/metrics"
REPO_KEY="$(git -C "$WORK" rev-parse --path-format=absolute --git-common-dir)"
printf '7\tstart\t1000\t1970-01-01T00:16:40Z\tsess\t-\t%s\n7\tend\t8200\t1970-01-01T02:16:40Z\tsess\t-\t%s\n' "$REPO_KEY" "$REPO_KEY" >"$STATE/metrics/wallclock.tsv"
FF_DEV_TOOLKIT_STATE_DIR="$STATE" run_finish "$WORK" precheck 7
if has_line "$OUT" "EFFORT_7_wallclock_actual_h=2.0" && has_line "$OUT" "EFFORT_7_wallclock_source=hook"; then
  ok "C7: hook の実測記録があれば wall-clock を読む（effort-report.sh --issue-metrics 経由）"
else
  bad "C7: 実測記録の読み出しが違う: ${OUT}"
fi

# ── C'. precheck: 返信の無いレビュースレッド（自動レビュー bot の inline） ─────
echo
echo "== C'. precheck: 未返信レビュースレッド（記録不在の状態で判定順を見る） =="
write_pr_json "Closes #${PRN}" '[]'
# スレッド JSON を組み立てる: 引数は "id|resolved|outdated|authors(カンマ区切り。null は author 無し)|path|line|body" の列。
# 環境 THREADS_NEXT=<cursor> で hasNextPage:true、THREADS_PR_AUTHOR で PR 作者（既定 alice。null で author 無し）
write_threads_json() { # <out> <spec...>
  local out="$1"; shift
  local spec nodes="[]"
  for spec in "$@"; do
    nodes="$(jq -c --argjson acc "$nodes" --arg s "$spec" '
      ($s | split("|")) as $f
      | ($f[3] | split(",")) as $authors
      | $acc + [{ id: $f[0], isResolved: ($f[1] == "true"), isOutdated: ($f[2] == "true"),
                  comments: { totalCount: ($authors | length),
                              nodes: [ $authors[] as $a | { author: (if $a == "null" then null else { login: $a } end), path: $f[4], line: (if $f[5] == "null" then null else ($f[5] | tonumber) end), originalLine: 3, body: $f[6] } ] } }]' -n)"
  done
  jq -n --argjson nodes "$nodes" --arg next "${THREADS_NEXT:-}" --arg pa "${THREADS_PR_AUTHOR:-alice}" \
    '{data:{repository:{pullRequest:{author:(if $pa == "null" then null else {login:$pa} end), reviewThreads:{pageInfo:{hasNextPage:($next != ""), endCursor:(if $next == "" then null else $next end)}, nodes:$nodes}}}}}' >"$out"
}
# T1: スレッド 0 件（stub 既定）→ 総数 0 / 未返信 0 で止めない（記録不在の undetermined はそのまま）
run_finish "$WORK" precheck 7
if has_line "$OUT" "REVIEW_THREADS_SOURCE=graphql" && has_line "$OUT" "REVIEW_THREADS=0" && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=0" \
  && ! has_line "$OUT" "REVIEW_THREAD=" && ! has_line "$OUT" "PRECHECK=blocked" && has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "T1: レビュースレッド 0 件は REVIEW_THREADS=0 / UNANSWERED=0 で止めず、merge コマンドを出す"
else
  bad "T1: スレッド 0 件の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# T2: bot の未返信 1 件 + 返信済み 1 件 + resolve 済み 1 件 + 作者自身のメモ 1 件 → 未返信は 1 件だけ、blocked rc 1、merge コマンド無し
write_threads_json "$TMP/threads.json" \
  "T_bot|false|false|codex-bot|src/a.sh|12|P1: 末尾の発話が無言で失われる" \
  "T_replied|false|false|codex-bot,alice|src/b.sh|3|P2: 名前が長い" \
  "T_resolved|true|false|codex-bot|src/c.sh|8|P2: nit" \
  "T_self|false|false|alice|src/d.sh|1|自分のメモ" \
  "T_botself|false|false|codex-bot,codex-bot|src/f.sh|5|P1: bot 自身の追記だけ" \
  "T_other|false|false|codex-bot,other-bot|src/g.sh|6|P2: 別 bot が続けただけ"
STUB_THREADS_JSON="$TMP/threads.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "REVIEW_THREADS=6" && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=2" \
  && has_text "$OUT" "REVIEW_THREAD=T_bot	src/a.sh:12	codex-bot	current	P1: 末尾の発話が無言で失われる" \
  && has_text "$OUT" "REVIEW_THREAD=T_botself	src/f.sh:5	codex-bot	current	P1: bot 自身の追記だけ" \
  && ! has_text "$OUT" "REVIEW_THREAD=T_replied" && ! has_text "$OUT" "REVIEW_THREAD=T_resolved" && ! has_text "$OUT" "REVIEW_THREAD=T_self" && ! has_text "$OUT" "REVIEW_THREAD=T_other" \
  && has_line "$OUT" "PRECHECK=blocked" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" \
  && has_text "$ERR" "返信の無いレビュースレッドが 2 件" && has_text "$ERR" "次の一手:" && has_text "$ERR" "addPullRequestReviewThreadReply"; then
  ok "T2: 返信・resolve・作者自身のメモ・別 author の続きは除き、bot の未返信（自身の追記だけの形を含む）2 件を REVIEW_THREAD= で名指しして rc 1（PRECHECK=blocked、merge コマンド無し、返信は mutation を案内）"
else
  bad "T2: 未返信スレッドの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# T3: outdated（コードが変わった）スレッドも返信が無ければ未返信に数え、行に outdated と originalLine を出す
write_threads_json "$TMP/threads-outdated.json" "T_old|false|true|codex-bot|src/e.sh|null|古い行への指摘"
STUB_THREADS_JSON="$TMP/threads-outdated.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_text "$OUT" "REVIEW_THREAD=T_old	src/e.sh:3	codex-bot	outdated	古い行への指摘" && has_line "$OUT" "PRECHECK=blocked"; then
  ok "T3: outdated のスレッドも未返信なら止め、行に outdated と originalLine を出す（コードが変わっても指摘は消えない）"
else
  bad "T3: outdated スレッドの扱いが違う（rc=${RC}）: ${OUT}"
fi
# T4: 取得失敗はスレッド 0 件へ倒さず rc 2 で名指し（他の API には到達できる回）
STUB_THREADS_DOWN=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "REVIEW_THREADS_SOURCE=unavailable" && ! has_line "$OUT" "REVIEW_THREADS=" \
  && has_text "$ERR" "レビュースレッドを取得できません" && has_text "$ERR" "復帰:" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "T4: graphql の取得失敗は rc 2 で名指しし、スレッド 0 件として通さない（merge コマンドも出さない）"
else
  bad "T4: 取得失敗の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# T5: 応答を解釈できない（nodes が無い）も同じく rc 2
STUB_THREADS_BROKEN=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "REVIEW_THREADS_SOURCE=unavailable" && has_text "$ERR" "レビュースレッドの応答を解釈できません"; then
  ok "T5: 解釈できない応答は rc 2（0 件へ倒さない）"
else
  bad "T5: 解釈不能の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# T6: 対象 Issue が無い PR ではスレッドを読まない（no-target は早期終了）
PR_TITLE="chore: update heading" PR_HEADLINE="chore: trim heading" write_pr_json "no issue reference" '[]'
: >"$STUB_LOG"
STUB_THREADS_JSON="$TMP/threads.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=no-target" && ! has_line "$OUT" "REVIEW_THREADS=" \
  && ! awk 'index($0, "api graphql") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "T6: 対象 Issue が無い PR では graphql を呼ばず no-target で終わる"
else
  bad "T6: no-target でスレッドを読んだ（rc=${RC}）: ${OUT}"
fi
write_pr_json "Closes #${PRN}" '[]'
: >"$STUB_LOG"
# T7: 2 ページ（1 ページ目 hasNextPage:true / endCursor C1 → after=C1 で 2 ページ目）を畳み、2 ページ目の未返信で止まる
THREADS_NEXT=C1 write_threads_json "$TMP/threads-p1.json" "T_p1|false|false|codex-bot,alice|src/h.sh|1|返信済み"
write_threads_json "$TMP/threads-p2.json" "T_p2|false|false|codex-bot|src/i.sh|2|2 ページ目の未返信"
: >"$STUB_LOG"
STUB_THREADS_JSON="$TMP/threads-p1.json" STUB_THREADS_JSON_PAGE2="$TMP/threads-p2.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "REVIEW_THREADS=2" && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=1" && has_text "$OUT" "REVIEW_THREAD=T_p2" \
  && awk 'index($0, "after=C1") > 0 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "T7: hasNextPage:true は endCursor を after= に渡して次ページを読み、全ページを畳んで判定する"
else
  bad "T7: ページ送りが違う（rc=${RC}）: ${OUT} / $(cat "$STUB_LOG")"
fi
# T7b: スレッド本文が積もって 140KB を超えても畳み込みで落ちない。jq の引数（--argjson）で畳むと、Linux の
# 引数 1 つの上限（128KB）や Windows のコマンドライン全体の上限（約 32KB。Git Bash から起動する jq では UTF-8 のバイト数で効く）を超えて判定不能（rc 2）へ倒れる。
# 大きな本文はファイルから足す（write_threads_json の --arg に載せると fixture の側が同じ上限で落ちる）
head -c 150000 /dev/zero | tr '\0' 'x' >"$TMP/big.txt"
jq --rawfile big "$TMP/big.txt" '.data.repository.pullRequest.reviewThreads.nodes[0].comments.nodes[0].body += $big' \
  "$TMP/threads-p1.json" >"$TMP/threads-big-p1.json"
jq --rawfile big "$TMP/big.txt" '.data.repository.pullRequest.reviewThreads.nodes[0].comments.nodes[0].body += $big' \
  "$TMP/threads-p2.json" >"$TMP/threads-big-p2.json"
big_bytes="$(wc -c <"$TMP/threads-big-p1.json" | tr -d ' ')"
if [ "${big_bytes:-0}" -gt 140000 ]; then
  STUB_THREADS_JSON="$TMP/threads-big-p1.json" STUB_THREADS_JSON_PAGE2="$TMP/threads-big-p2.json" run_finish "$WORK" precheck 7
  if [ "$RC" -eq 1 ] && has_line "$OUT" "REVIEW_THREADS=2" && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=1" && has_text "$OUT" "REVIEW_THREAD=T_p2"; then
    ok "T7b: 140KB を超えるスレッド本文（1 ページ ${big_bytes} バイト）でも全ページを畳んで判定する"
  else
    bad "T7b: 大きなスレッド本文で畳み込みが成立しない（rc=${RC}）: ${OUT} / ${ERR}"
  fi
else
  bad "T7b: 大きなスレッドの fixture を作れていない（${big_bytes:-0} バイト。この検査は何も測っていない）"
fi
# T7c: PR 本文が 140KB を超えても、読み直しの比較（PR_SNAPSHOT）で落ちない（同じ上限。導入先で 10KB 超の本文から実測）
jq --rawfile big "$TMP/big.txt" '.body += "\n" + $big' "$TMP/pr.json" >"$TMP/pr-big.json" && cp "$TMP/pr-big.json" "$TMP/pr.json"
pr_bytes="$(wc -c <"$TMP/pr.json" | tr -d ' ')"
if [ "${pr_bytes:-0}" -gt 140000 ]; then
  run_finish "$WORK" precheck 7
  if has_line "$OUT" "PR_SNAPSHOT=unchanged" && has_text "$OUT" "MERGE_COMMAND_BEGIN" && ! has_text "$ERR" "初回と比べられません"; then
    ok "T7c: 140KB を超える PR 本文（${pr_bytes} バイト）でも読み直しの比較が成立し、merge コマンドを出す"
  else
    bad "T7c: 大きな PR 本文で読み直しの比較が成立しない（rc=${RC}）: ${OUT} / ${ERR}"
  fi
else
  bad "T7c: 大きな PR 本文の fixture を作れていない（${pr_bytes:-0} バイト。この検査は何も測っていない）"
fi
write_pr_json "Closes #${PRN}" '[]'
# T8: hasNextPage:true なのに endCursor が空 → rc 2（0 件へ倒さない）。hasNextPage が boolean でない応答も rc 2
jq '.data.repository.pullRequest.reviewThreads.pageInfo.endCursor = null' "$TMP/threads-p1.json" >"$TMP/threads-nocursor.json"
STUB_THREADS_JSON="$TMP/threads-nocursor.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "REVIEW_THREADS_SOURCE=unavailable" && has_text "$ERR" "cursor が空" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "T8: 次ページがあるのに cursor が空なら rc 2（1 ページ目だけで判定しない）"
else
  bad "T8: cursor 空の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
jq 'del(.data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage)' "$TMP/threads.json" >"$TMP/threads-nonext.json"
STUB_THREADS_JSON="$TMP/threads-nonext.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "REVIEW_THREADS_SOURCE=unavailable" && has_text "$ERR" "hasNextPage を読めません"; then
  ok "T8b: hasNextPage が欠落した応答は「次ページ無し」へ倒さず rc 2"
else
  bad "T8b: hasNextPage 欠落の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# T9: checks があれば待機の後にスレッドを読む（順序）。checks が失敗した回は graphql を呼ばない
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"SUCCESS"}]'
: >"$STUB_LOG"
STUB_THREADS_JSON="$TMP/threads.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "CHECKS=passed" && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=2" \
  && awk 'index($0, "pr checks") == 1 { c = NR } index($0, "api graphql") == 1 && !g { g = NR } END { exit (c && g && c < g) ? 0 : 1 }' "$STUB_LOG"; then
  ok "T9: checks の待機（pr checks）の後に reviewThreads（api graphql）を読む（順序を STUB_LOG で固定）"
else
  bad "T9: 読む順序が違う（rc=${RC}）: $(cat "$STUB_LOG")"
fi
: >"$STUB_LOG"
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"FAILURE"}]'
STUB_CHECKS_FAIL=1 STUB_THREADS_JSON="$TMP/threads.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "CHECKS=failed" && ! has_line "$OUT" "REVIEW_THREADS=" \
  && ! awk 'index($0, "api graphql") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "T9b: checks が失敗した回はそこで止まり、スレッドを読まない"
else
  bad "T9b: checks 失敗時にスレッドを読んだ（rc=${RC}）: ${OUT}"
fi
write_pr_json "Closes #${PRN}" '[]'
# T10: 先着の停止理由（Refs 運用で --subject / --body 無し）と未返信が併発しても、両方を stderr に併記し REVIEW_THREAD= 行も出す。
# コミット由来の抵触は既定値の組み立て（Issue `#3225`）で止まらないので、抵触の無いコミット件名（KEYWORD_GATE=ok）で先着停止を作る
PR_HEADLINE="chore: x" write_pr_json "Refs #${REFN}" '[]'
STUB_THREADS_JSON="$TMP/threads.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=ok" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=2" && has_text "$OUT" "REVIEW_THREAD=T_bot" \
  && has_line "$OUT" "PRECHECK=blocked" && has_text "$ERR" "--subject / --body が無い" && has_text "$ERR" "さらに返信の無いレビュースレッドが 2 件"; then
  ok "T10: squash メッセージ側の停止理由と未返信スレッドが併発した回は両方を併記して止める（片方だけ直して 2 段停止にならない）"
else
  bad "T10: 併発時の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[]'
# T11: PR 作者を読めない（author null）回は作者除外を行わず、author の無いコメントも未返信に数える
THREADS_PR_AUTHOR=null write_threads_json "$TMP/threads-noauthor.json" "T_ghost|false|false|null|src/j.sh|4|削除済みアカウントの指摘" "T_alice|false|false|alice|src/k.sh|9|作者のメモ"
STUB_THREADS_JSON="$TMP/threads-noauthor.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=2" && has_text "$OUT" "REVIEW_THREAD=T_ghost	src/j.sh:4	(unknown)	current	削除済みアカウントの指摘" && has_text "$OUT" "REVIEW_THREAD=T_alice"; then
  ok "T11: PR 作者を読めない回は作者除外を行わず（作者不明を「作者のメモ」と同一視しない）、author の無いコメントは (unknown) として数える"
else
  bad "T11: author 不明の扱いが違う（rc=${RC}）: ${OUT}"
fi
# T12: comments(first: 100) を超えるスレッド（totalCount > 取得件数）は、読めていない側に返信がありうるので未返信に数えない
jq '(.data.repository.pullRequest.reviewThreads.nodes[] | select(.id == "T_bot") | .comments.totalCount) = 101' "$TMP/threads.json" >"$TMP/threads-long.json"
STUB_THREADS_JSON="$TMP/threads-long.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=1" && ! has_text "$OUT" "REVIEW_THREAD=T_bot	src/a.sh" && has_text "$OUT" "REVIEW_THREAD=T_botself"; then
  ok "T12: totalCount が取得件数を超えるスレッドは未返信に数えない（101 件目の返信を見落として止めない）"
else
  bad "T12: 100 件超スレッドの扱いが違う（rc=${RC}）: ${OUT}"
fi
: >"$STUB_LOG"

# ── D. precheck: 記録あり（一致 / 不一致 / 部分実行） ──────────────────────────
echo
echo "== D. precheck: ゲート実測鮮度 =="
record() { # <status> [extra args]
  ( cd "$WORK" && bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status "$1" --mode fast "${@:2}" >/dev/null 2>&1 )
}
record pass
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=0" && has_text "$OUT" "FRESH_REPORT=✅ 一致（tests/run-all.sh / モード fast" \
  && has_line "$OUT" "PRECHECK=ready" && ! has_line "$OUT" "RERUN_FULL_GATE=" && has_line "$OUT" "PR_SNAPSHOT=unchanged"; then
  ok "D1: 記録がリモート先端と一致すれば rc 0・PRECHECK=ready（報告に実測の素性を載せる。読み直した PR は初回と同一）"
else
  bad "D1: 一致の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# ── COLOR. 色設定は finish の子プロセスだけで外す ─────────────────────────
COLOR_CASE_TARGET="$SCRIPT_DIR/color-env-cases.sh"
[ -s "$COLOR_CASE_TARGET" ] || { echo "✗ COLOR: 回帰ケースが無いか空です: ${COLOR_CASE_TARGET}" >&2; exit 1; }
color_checks_before=$((PASS + FAIL))
# shellcheck source=color-env-cases.sh
. "$COLOR_CASE_TARGET"
_ff_finish_color_cases
color_checks_after=$((PASS + FAIL))
if [ $((color_checks_after - color_checks_before)) -eq 14 ]; then
  ok "COLOR5: 色設定の回帰14検査が実行された（関数名だけの空実装を緑にしない）"
else
  bad "COLOR5: 色設定の回帰が空か不足（期待14 / 実行$((color_checks_after - color_checks_before))）"
fi
# ── COLOR end ────────────────────────────────────────────────────────────────

# D1b: 記録が一致していれば、PR 本文が 140KB を超えても rc 0・PRECHECK=ready（読み直しの比較で判定不能へ倒れない）
cp "$TMP/pr.json" "$TMP/pr-saved.json"
jq --rawfile big "$TMP/big.txt" '.body += "\n" + $big' "$TMP/pr-saved.json" >"$TMP/pr.json"
pr_bytes="$(wc -c <"$TMP/pr.json" | tr -d ' ')"
if [ "${pr_bytes:-0}" -gt 140000 ]; then
  run_finish "$WORK" precheck 7
  if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=ready" && has_line "$OUT" "PR_SNAPSHOT=unchanged"; then
    ok "D1b: 140KB を超える PR 本文（${pr_bytes} バイト）でも、記録が一致すれば rc 0・PRECHECK=ready"
  else
    bad "D1b: 大きな PR 本文で判定が成立しない（rc=${RC}）: ${OUT} / ${ERR}"
  fi
else
  bad "D1b: 大きな PR 本文の fixture を作れていない（${pr_bytes:-0} バイト。この検査は何も測っていない）"
fi
cp "$TMP/pr-saved.json" "$TMP/pr.json"
# D1r: 赤の検査だけを回し直して合格にした記録（Issue `#3394`）は、通しの合格と同じ rc 0 で、検査の名前を報告に残す
record fail
record partial --suites "alpha beta" --rerun-suites beta
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=0" && has_line "$OUT" "PRECHECK=ready" \
  && has_text "$OUT" "FRESH_REPORT=✅ 一致（tests/run-all.sh / モード fast" \
  && has_text "$OUT" "） — 1 回だけ回し直して合格: beta"; then
  ok "D1r: 赤だけを回し直した合格は一致として通し、回し直した検査の名前を鮮度の報告に出す"
else
  bad "D1r: 赤だけを回し直した合格の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# D1i / D1j: 汚れの判定から未追跡ファイルを除外した記録（FF_GATE_RECORD_IGNORE_UNTRACKED。Issue `#3211` の AC4）。
# 一致（rc 0）でも判定不能（rc 2）でも、除外したパターンとパスを FRESH_REPORT に載せる。
record_ign() { # <status> [extra args]
  ( cd "$WORK" && FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**' bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status "$1" --mode fast "${@:2}" >/dev/null 2>&1 )
}
mkdir -p "$WORK/marks"
: >"$WORK/marks/logo.png"
record_ign pass
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=0" && has_line "$OUT" "PRECHECK=ready" \
  && has_text "$OUT" "FRESH_REPORT=✅ 一致（tests/run-all.sh / モード fast" \
  && has_text "$OUT" "汚れの判定から除外した未追跡ファイル 1 件（FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**'）: marks/logo.png" \
  && has_line "$OUT" "FRESH_IGNORED_UNTRACKED_COUNT=1"; then
  ok "D1i: 除外した未追跡ファイルを持つ一致の記録は、除外したパターンとパスを鮮度の報告に出す（AC4）"
else
  bad "D1i: 一致の報告に除外したパスが出ない（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 同じ COMMIT の pass は partial で潰せない（記録器の規則）ので、判定不能の経路は unverified で作る。
record_ign unverified --unverified-steps sandbox
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_text "$OUT" "FRESH_REPORT=⚠️ 判定不能 — " \
  && has_text "$OUT" "汚れの判定から除外した未追跡ファイル 1 件（FF_GATE_RECORD_IGNORE_UNTRACKED='marks/**'）: marks/logo.png" \
  && has_line "$OUT" "FRESH_IGNORED_UNTRACKED_COUNT=1"; then
  ok "D1j: 判定不能の報告にも除外したパターンとパスを出す（AC4）"
else
  bad "D1j: 判定不能の報告に除外したパスが出ない（rc=${RC}）: ${OUT} / ${ERR}"
fi
# D1l / D1m: 記録の一覧は先頭 50 件で打ち切られる（record-gate-head.sh）。報告は読点で並べ、
# 打ち切った分を「ほか N 件」で足す。ちょうど 50 件の回は打ち切りが無いので足さない（境界）。
rm -f "$WORK/marks/logo.png"
d1_i=1
while [ "$d1_i" -le 51 ]; do
  : >"$WORK/marks/f$(printf '%02d' "$d1_i").png"
  d1_i=$((d1_i + 1))
done
record_ign pass
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_text "$OUT" "除外した未追跡ファイル 51 件" \
  && has_text "$OUT" ": marks/f01.png、marks/f02.png、" \
  && has_text "$OUT" "marks/f49.png、marks/f50.png ほか 1 件" \
  && ! has_text "$OUT" "marks/f51.png" \
  && has_line "$OUT" "FRESH_IGNORED_UNTRACKED_COUNT=51"; then
  ok "D1l: 一覧の上限（50 件）を超えた分は「ほか N 件」で足し、パスは読点で並べる"
else
  bad "D1l: 打ち切られた一覧の報告が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
rm -f "$WORK/marks/f51.png"
record_ign pass
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_text "$OUT" "除外した未追跡ファイル 50 件" \
  && has_text "$OUT" "marks/f49.png、marks/f50.png" \
  && ! has_text "$OUT" "ほか" \
  && has_line "$OUT" "FRESH_IGNORED_UNTRACKED_COUNT=50"; then
  ok "D1m: ちょうど 50 件の一覧は打ち切りが無いので「ほか」を足さない（境界）"
else
  bad "D1m: 50 件ちょうどの報告が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
rm -rf "$WORK/marks"
record pass
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && ! has_text "$OUT" "汚れの判定から除外した" && ! has_text "$OUT" "FRESH_IGNORED_UNTRACKED_COUNT="; then
  ok "D1k: 除外の無い記録の報告には除外の文言を足さない"
else
  bad "D1k: 除外の無い記録に除外の文言が出た（rc=${RC}）: ${OUT}"
fi
# 不一致: 記録を base（先端の祖先）で書く
( cd "$WORK" && g checkout -q --detach "$BASE_OID" ) && record pass && ( cd "$WORK" && g checkout -q 'feature/#7-x' )
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "FRESH_STATUS=1" && has_text "$ERR" "止める: リモート先端がゲート実測対象と一致しません"; then
  ok "D2: 記録がリモート先端と一致しなければ rc 1 で止める（merge コマンドを出さない）"
else
  bad "D2: 不一致の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
if ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "D2b: 不一致では MERGE_COMMAND を出さない"
else
  bad "D2b: 不一致なのに MERGE_COMMAND を出した"
fi
# 鮮度不一致と未返信スレッドの併発: 鮮度で止まる回にも未返信の停止理由と次の一手を併記する（2 段停止にしない）
STUB_THREADS_JSON="$TMP/threads.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "FRESH_STATUS=1" && has_line "$OUT" "REVIEW_THREADS_UNANSWERED=2" && has_line "$OUT" "PRECHECK=blocked" \
  && has_text "$ERR" "併発: 返信の無いレビュースレッドが 2 件" && has_text "$ERR" "併発の次の一手:"; then
  ok "D2c: 鮮度不一致で止まる回も未返信スレッドの停止理由と次の一手を併記し PRECHECK=blocked を出す"
else
  bad "D2c: 併発時に未返信の理由が出ない（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 部分実行の記録 + checks 無し → 回し直し / + checks 成功 → 回し直さない
record partial --suites alpha
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=yes" && has_text "$OUT" "FRESH_REASON=記録は部分実行です"; then
  ok "D3: 部分実行の記録で checks が無ければ判定不能・回し直し（rc 2）"
else
  bad "D3: 部分実行 + checks 無しの扱いが違う（rc=${RC}）: ${OUT}"
fi
# D3 の記録は印が無い部分実行なので、PR JSON に baseRefOid があっても被覆にはしない。ここから先は印と base の組み合わせを付け直す。
write_pr_json "Closes #${PRN}" '[]'
record partial --suites alpha --covers-diff "$BASE_OID"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=no" && has_line "$OUT" "PRECHECK=ready" \
  && has_text "$OUT" "導入先の判定で差分を覆っている" && has_text "$OUT" "FRESH_REASON=記録は部分実行です" \
  && awk 'index($0, "pr view") == 1 && index($0, "headRefOid") > 0 { seen = 1; if (index($0, "baseRefOid") == 0) bad = 1 } END { exit (seen && !bad) ? 0 : 1 }' "$STUB_LOG"; then
  ok "D3b: 印が PR の base と一致する部分実行は checks が無くても回し直さない（rc 0）。gh の --json は baseRefOid を要求する"
else
  bad "D3b: 被覆の印の扱いが違う（rc=${RC}）: ${OUT} / ${ERR} / $(cat "$STUB_LOG")"
fi
# 印を受理する回の除外は「実行基盤の契約面」に限る。文書契約面だけの変更は、文書横断検査の束を
# 足した部分実行の印で覆える（契約面を一括りに除外する文言へ戻すと、文書だけの PR に全件の
# 再実行を案内することになる）。印の付け分けは検証スイート側の責務で、precheck は path を見ない。
if has_line "$OUT" "RERUN_REASON=導入先の判定で差分を覆っている（リリース前・実行基盤の契約面の変更時は除く）"; then
  ok "D3b2: 印を受理した理由の除外は「実行基盤の契約面の変更時」に限る（文書契約面を除外に含めない）"
else
  bad "D3b2: 印を受理した理由の文言が違う: ${OUT}"
fi
# D3r: 変更ベースの回で赤だけを回し直した合格も、1 回で通った回と同じ rc 0 で、検査の名前を報告に残す
record partial --mode changed --suites "alpha beta" --covers-diff "$BASE_OID" --rerun-suites beta
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=no" && has_line "$OUT" "PRECHECK=ready" \
  && has_text "$OUT" " — 1 回だけ回し直して合格: beta"; then
  ok "D3r: 変更ベースの回し直しも回し直さずに通し、回し直した検査の名前を鮮度の報告に出す"
else
  bad "D3r: 変更ベースの回し直しの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
record partial --suites alpha --covers-diff "$HEAD_OID"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "RERUN_FULL_GATE=yes" && has_text "$OUT" "FRESH_REASON=記録は部分実行です" \
  && ! has_text "$OUT" "導入先の判定で差分を覆っている"; then
  ok "D3c: 印の base が PR の base と違う部分実行は回し直す"
else
  bad "D3c: base が違う印の扱いが違う（rc=${RC}）: ${OUT}"
fi
if [ "$HEAD_OID" != "$BASE_OID" ]; then
  ok "D3c-fixture: head と base は別の SHA"
else
  bad "D3c-fixture: head と base が同じでは印の不一致を測れていない"
fi
# D3d/g/h は鮮度だけを測る。base 不明を止める専用レビュー検査は R 系で独立に検証する。
jq 'del(.baseRefOid)' "$TMP/pr.json" >"$TMP/pr-no-base.json"
cp "$TMP/pr-no-base.json" "$TMP/pr.json"
record partial --suites alpha --covers-diff "$BASE_OID"
MULTI_AGENT_SECURITY_REVIEW=off run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "RERUN_FULL_GATE=yes" && ! has_text "$OUT" "導入先の判定で差分を覆っている"; then
  ok "D3d: baseRefOid が無い PR は印があっても被覆と扱わない"
else
  bad "D3d: base 欠落の扱いが違う（rc=${RC}）: ${OUT}"
fi
# 大文字・短い baseRefOid は --base の使い方エラー（exit 3）にせず、印を被覆と扱わない。
write_pr_json "Closes #${PRN}" '[]'
_d3_upper="$(printf '%s' "$BASE_OID" | tr '[:lower:]' '[:upper:]')"
if [ "$_d3_upper" = "$BASE_OID" ]; then
  bad "D3g-fixture: base に英字が無く、大文字の baseRefOid を測れていない"
else
  jq --arg b "$_d3_upper" '.baseRefOid = $b' "$TMP/pr.json" >"$TMP/pr-upper.json"
  cp "$TMP/pr-upper.json" "$TMP/pr.json"
  record partial --suites alpha --covers-diff "$BASE_OID"
  MULTI_AGENT_SECURITY_REVIEW=off run_finish "$WORK" precheck 7
  if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=yes" \
    && ! has_text "$OUT" "導入先の判定で差分を覆っている" && ! has_text "$ERR" "使い方"; then
    ok "D3g: 大文字の baseRefOid は被覆と扱わず、検査不成立（exit 3）にもしない"
  else
    bad "D3g: 大文字の baseRefOid の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
  fi
fi
write_pr_json "Closes #${PRN}" '[]'
jq --arg b "${BASE_OID%?}" '.baseRefOid = $b' "$TMP/pr.json" >"$TMP/pr-short.json"
cp "$TMP/pr-short.json" "$TMP/pr.json"
record partial --suites alpha --covers-diff "$BASE_OID"
MULTI_AGENT_SECURITY_REVIEW=off run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=yes" \
  && ! has_text "$OUT" "導入先の判定で差分を覆っている"; then
  ok "D3h: 39 桁の baseRefOid は被覆と扱わない（FRESH_STATUS=2）"
else
  bad "D3h: 短い baseRefOid の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[]'
record unverified --unverified-steps "test:review-cli-config"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=see-action" \
  && has_text "$OUT" "環境起因で未確認: test:review-cli-config" && has_text "$ERR" "環境を直す（例: toolkit の更新）か、未確認のステップを PR 本文に記録して判断する" \
  && ! has_text "$OUT$ERR" "再実行"; then
  ok "D3e: head が一致する未確認は see-action で、再実行を案内しない"
else
  bad "D3e: 未確認の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
( cd "$WORK" && g checkout -q --detach "$BASE_OID" ) && record unverified --unverified-steps "test:review-cli-config" && ( cd "$WORK" && g checkout -q 'feature/#7-x' )
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "FRESH_STATUS=1" && has_text "$ERR" "止める: リモート先端がゲート実測対象と一致しません"; then
  ok "D3f: 未確認の記録でも head が違えば不一致で止める"
else
  bad "D3f: 未確認 × 不一致の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
record partial --suites alpha
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"SUCCESS"}]'
: >"$STUB_LOG"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "CHECKS=passed" && has_line "$OUT" "RERUN_FULL_GATE=no" && has_line "$OUT" "PRECHECK=ready" \
  && awk 'index($0, "pr checks 7 --watch --fail-fast") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "D4: checks が在れば --watch --fail-fast で待ち、部分実行の記録 + checks 全成功は回し直さない（rc 0）"
else
  bad "D4: 部分実行 + checks 成功の扱いが違う（rc=${RC}）: ${OUT}"
fi
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"FAILURE"}]'
STUB_CHECKS_FAIL=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "CHECKS=failed" && has_text "$ERR" "失敗した check: lint"; then
  ok "D5: 実値に失敗 check があれば名前を出して rc 1 で止める"
else
  bad "D5: checks 失敗の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"PENDING"}]'
: >"$STUB_LOG"
STUB_CHECKS_TIMEOUT_ONCE="$TMP/watch-once" run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "CHECKS=passed" \
  && [ "$(awk 'index($0, "pr checks 7 --watch --fail-fast") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 2 ]; then
  ok "D6: 通信エラー後も実値が pending なら watch をやり直す"
else
  bad "D6: pending の再待機ができない（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"SUCCESS"}]'
: >"$STUB_LOG"
STUB_CHECKS_TIMEOUT=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "CHECKS=passed" \
  && [ "$(awk 'index($0, "pr checks 7 --watch --fail-fast") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 1 ] \
  && [ "$(awk 'index($0, "pr view 7 --json statusCheckRollup") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 1 ]; then
  ok "D6a: watch が通信エラーでも再取得した checks が全成功なら再待機せず通る"
else
  bad "D6a: 全成功の再取得を使えていない（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"PENDING"}]'
: >"$STUB_LOG"
STUB_CHECKS_TIMEOUT=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "CHECKS=unavailable" && ! has_text "$ERR" "赤い check" \
  && [ "$(awk 'index($0, "pr checks 7 --watch --fail-fast") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 3 ]; then
  ok "D6b: 通信エラーが続けば上限で rc 2・成否未確定にする"
else
  bad "D6b: 再試行上限の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"STALE"}]'
STUB_CHECKS_FAIL=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "CHECKS=failed" && has_text "$ERR" "失敗した check: lint"; then
  ok "D6c: terminal な STALE も失敗 check として名前を出す"
else
  bad "D6c: STALE の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"PENDING"}]'
# checks の取得が通信・認証で失敗した回は check の失敗と区別し、gh 不通を名指しする
: >"$STUB_LOG"
STUB_CHECKS_DOWN=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "CHECKS=unavailable" && ! has_line "$OUT" "CHECKS=failed" && has_text "$ERR" "成否は未確定" && has_text "$ERR" "復帰:" \
  && [ "$(awk 'index($0, "pr view 7 --json statusCheckRollup") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 3 ]; then
  ok "D7: checks 再取得も失敗すれば rc 2・CHECKS=unavailable にする"
else
  bad "D7: checks 取得不能の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# checks の待機中に PR の本文が変わった: 初回の判定は古いので止め、最初からやり直させる
cp "$TMP/pr.json" "$TMP/pr-before.json"
write_pr_json "$(printf 'Closes #%s\nRefs #%s' "$PRN" "$REFN")" '[{"name":"lint","conclusion":"SUCCESS"}]'
mv "$TMP/pr.json" "$TMP/pr-after.json"; mv "$TMP/pr-before.json" "$TMP/pr.json"
STUB_PR_JSON_AFTER="$TMP/pr-after.json" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PR_SNAPSHOT=changed" && has_text "$OUT" "PR_SNAPSHOT_DIFF=body" \
  && has_text "$ERR" "最初から再実行" && ! has_line "$OUT" "FRESH_STATUS=" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "D8: マージ直前に読み直した PR が初回と違えば（本文の変更）rc 1 で差のあるフィールドを名指しし、precheck を最初から再実行させる"
else
  bad "D8: 判定途中の PR 変更が素通りしている（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"SUCCESS"}]'
# 汚れた木の記録は checks が成功していても回し直す
write_pr_json "Closes #${PRN}" '[{"name":"lint","conclusion":"SUCCESS"}]'
printf 'dirty\n' >"$WORK/dirty.txt"
record pass
rm -f "$WORK/dirty.txt"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "RERUN_FULL_GATE=yes" && has_text "$OUT" "汚れていました"; then
  ok "D6: 汚れた木で測った記録は checks が成功していても回し直す"
else
  bad "D6: 汚れた木の扱いが違う（rc=${RC}）: ${OUT}"
fi
record pass

# ── D'. precheck --gate-record: 別 checkout（WSL の clone など）の記録 ────────────
echo
echo "== D'. precheck --gate-record: 別 checkout の記録 =="
write_pr_json "Closes #${PRN}" '[]'
OTHER_CO="$TMP/other-clone"
g clone -q "$TMP/origin.git" "$OTHER_CO" >/dev/null 2>&1 \
  && g -C "$OTHER_CO" checkout -q -b wt-elsewhere "$HEAD_OID" >/dev/null 2>&1 \
  || bad "GR0: 別 checkout の fixture を作れません（以下の検査は何も測っていない）"
other_record() { # <status> [extra args]
  ( cd "$OTHER_CO" && bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status "$1" --mode full "${@:2}" >/dev/null 2>&1 )
}
other_record pass
GATE_REC="$(g -C "$OTHER_CO" rev-parse --absolute-git-dir)/ff-dev-toolkit/gate-record"
if [ -f "$GATE_REC" ] && has_line "$(cat "$GATE_REC")" "BRANCH=wt-elsewhere" && has_line "$(cat "$GATE_REC")" "COMMIT=${HEAD_OID}"; then
  ok "GR0: 別名のブランチの別 checkout で、PR の先端に対する clean な pass の記録を書けた"
else
  bad "GR0: 別 checkout の記録が想定と違う: ${GATE_REC}"
fi
# 明示指定なし（FF_GATE_RECORD_FILE）で同じ記録を読むと従来どおり別ブランチで判定不能
FF_GATE_RECORD_FILE="$GATE_REC" run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_text "$OUT" "FRESH_REASON=記録は別ブランチのものです（記録: wt-elsewhere"; then
  ok "GR1: FF_GATE_RECORD_FILE で渡した別 checkout の記録は従来どおり別ブランチで判定不能（ブランチ照合を外さない）"
else
  bad "GR1: FF_GATE_RECORD_FILE 経由の扱いが違う（rc=${RC}）: ${OUT}"
fi
run_finish "$WORK" precheck 7 --gate-record "$GATE_REC"
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=0" && has_line "$OUT" "PRECHECK=ready" \
  && has_text "$OUT" "FRESH_REPORT=✅ 一致（tests/run-all.sh / モード full" \
  && has_text "$OUT" "別 checkout の記録: ${GATE_REC}" && has_text "$OUT" "BRANCH=wt-elsewhere"; then
  ok "GR2: --gate-record の別 checkout の記録が先端と一致すれば FRESH_STATUS=0（報告に記録の出所・パス・ブランチを載せる）"
else
  bad "GR2: --gate-record の一致の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 記録の COMMIT が PR の先端と食い違えば不一致で止まる
g -C "$OTHER_CO" checkout -q -B wt-elsewhere "$BASE_OID" >/dev/null 2>&1 && other_record pass
run_finish "$WORK" precheck 7 --gate-record "$GATE_REC"
if [ "$RC" -eq 1 ] && has_line "$OUT" "FRESH_STATUS=1" && has_text "$ERR" "止める: リモート先端がゲート実測対象と一致しません" \
  && has_text "$ERR" "別 checkout の記録: ${GATE_REC}" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "GR3: --gate-record の記録が先端と食い違えば FRESH_STATUS=1 で止める（判定不能へ緩めない）"
else
  bad "GR3: --gate-record の不一致の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 汚れた木で測った記録は判定不能のまま（回し直す）
g -C "$OTHER_CO" checkout -q -B wt-elsewhere "$HEAD_OID" >/dev/null 2>&1
printf 'dirty\n' >"$OTHER_CO/dirty.txt"
other_record pass
rm -f "$OTHER_CO/dirty.txt"
run_finish "$WORK" precheck 7 --gate-record "$GATE_REC"
if [ "$RC" -eq 2 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=yes" && has_text "$OUT" "汚れていました" \
  && has_text "$OUT" "別 checkout の記録: ${GATE_REC}"; then
  ok "GR4: --gate-record でも汚れた木の記録は判定不能・回し直し（理由に記録の出所を添える）"
else
  bad "GR4: --gate-record × 汚れた木の扱いが違う（rc=${RC}）: ${OUT}"
fi
# 存在しないパス: 名指しで止まり、既定の記録（WORK には先端と一致する pass がある）へ戻さない。
# gh へ到達する前に止める（checks の待機を挟まない）
: >"$STUB_LOG"
run_finish "$WORK" precheck 7 --gate-record "$TMP/no-such/gate-record"
if [ "$RC" -eq 2 ] && has_text "$ERR" "$TMP/no-such/gate-record" && has_text "$ERR" "復帰:" \
  && ! has_line "$OUT" "FRESH_STATUS=" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" && [ ! -s "$STUB_LOG" ]; then
  ok "GR5: --gate-record のパスが無ければ rc 2 で名指しして止まる（既定の記録へ戻さない・gh を呼ばない）"
else
  bad "GR5: 存在しない --gate-record の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
run_finish "$WORK" precheck 7 --gate-record
if [ "$RC" -eq 2 ] && has_text "$ERR" "Usage: finish.sh precheck"; then
  ok "GR6: --gate-record に値が無ければ使い方を出して rc 2"
else
  bad "GR6: 値の無い --gate-record の扱いが違う（rc=${RC}）: ${ERR}"
fi
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=0" && ! has_text "$OUT" "別 checkout"; then
  ok "GR7: --gate-record を渡さなければ従来どおり手元の記録で照合する（報告に別 checkout の文言を足さない）"
else
  bad "GR7: --gate-record なしの挙動が変わった（rc=${RC}）: ${OUT}"
fi
# 印が付いていても、汚れと別ブランチは被覆より先に止まる。--gate-record の印付き部分実行は D3b と同じ。
WORK_REC="$(g -C "$WORK" rev-parse --absolute-git-dir)/ff-dev-toolkit/gate-record"
write_pr_json "Closes #${PRN}" '[]'
record partial --suites alpha --covers-diff "$BASE_OID"
sed 's/^DIRTY=no$/DIRTY=yes/' "$WORK_REC" >"$TMP/rec-dirty" && cp "$TMP/rec-dirty" "$WORK_REC"
run_finish "$WORK" precheck 7
d3i_recovery="$(printf '%s\n' "$ERR" | grep '^  復帰:' || true)"
if [ "$RC" -eq 2 ] && has_line "$OUT" "RERUN_FULL_GATE=yes" && has_text "$OUT" "汚れていました" \
  && ! has_text "$OUT" "導入先の判定で差分を覆っている" && ! has_text "$OUT" "DIFF_COVERED=yes" \
  && [ -n "$d3i_recovery" ] && ! has_text "$d3i_recovery" "--gate-record"; then
  ok "D3i: 汚れた木の印付き部分実行は回し直す（被覆にせず --gate-record 案内も混ぜない）"
else
  bad "D3i: 汚れた木 × 印の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
record partial --suites alpha --covers-diff "$BASE_OID"
sed -e 's/^DIRTY=.*/DIRTY=no/' -e 's/^BRANCH=.*/BRANCH=wt-elsewhere/' "$WORK_REC" >"$TMP/rec-other" && cp "$TMP/rec-other" "$WORK_REC"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "RERUN_FULL_GATE=see-action" && has_text "$OUT" "記録は別ブランチのものです" \
  && ! has_text "$OUT" "導入先の判定で差分を覆っている" && ! has_text "$OUT" "DIFF_COVERED=yes" \
  && has_text "$ERR" "別の checkout に有効な記録がある場合は再実行せずに先に上の FRESH_ACTION（--gate-record）で照合する"; then
  ok "D3j: 別ブランチの印付き部分実行は被覆にせず see-action で --gate-record 優先案内を出す"
else
  bad "D3j: 別ブランチ × 印の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
record unverified --unverified-steps "test:review-cli-config"
sed 's/^DIRTY=no$/DIRTY=yes/' "$WORK_REC" >"$TMP/rec-unv-dirty" && cp "$TMP/rec-unv-dirty" "$WORK_REC"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "RERUN_FULL_GATE=yes" && has_text "$OUT" "汚れていました" \
  && ! has_text "$OUT" "環境起因で未確認"; then
  ok "D3k: 汚れた木の未確認は回し直す（環境起因の案内に進まない）"
else
  bad "D3k: 汚れた木 × 未確認の扱いが違う（rc=${RC}）: ${OUT}"
fi
record unverified --unverified-steps "test:review-cli-config"
sed 's/^BRANCH=.*/BRANCH=wt-elsewhere/' "$WORK_REC" >"$TMP/rec-unv-other" && cp "$TMP/rec-unv-other" "$WORK_REC"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "RERUN_FULL_GATE=see-action" && has_text "$OUT" "記録は別ブランチのものです" \
  && ! has_text "$OUT" "環境起因で未確認"; then
  ok "D3l: 別ブランチの未確認は環境起因の案内に進まない"
else
  bad "D3l: 別ブランチ × 未確認の扱いが違う（rc=${RC}）: ${OUT}"
fi
g -C "$OTHER_CO" checkout -q -B wt-elsewhere "$HEAD_OID" >/dev/null 2>&1
rm -f "$OTHER_CO/dirty.txt" "$GATE_REC"
other_record partial --suites alpha --covers-diff "$BASE_OID"
run_finish "$WORK" precheck 7 --gate-record "$GATE_REC"
if [ "$RC" -eq 0 ] && has_line "$OUT" "FRESH_STATUS=2" && has_line "$OUT" "RERUN_FULL_GATE=no" && has_line "$OUT" "PRECHECK=ready" \
  && has_text "$OUT" "導入先の判定で差分を覆っている" && has_text "$OUT" "FRESH_REASON=記録は部分実行です"; then
  ok "GR8: --gate-record の印が base と一致する部分実行は checks が無くても回し直さない"
else
  bad "GR8: --gate-record × 印の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
record pass

# ── E. precheck: base / head を別 worktree が保持 ──────────────────────────────
echo
echo "== E. precheck: base / head ブランチを別 worktree が保持 =="
write_pr_json "Closes #${PRN}" '[]'
g -C "$WORK" worktree add -q "$TMP/wt-develop" develop >/dev/null 2>&1 || bad "E0: worktree fixture を作れません"
run_finish "$WORK" precheck 7
E1_CMD="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c=1; next } /^MERGE_COMMAND_END$/ { c=0 } c')"
E1_EXPECTED="gh pr merge 7 --repo 'https://github.com/owner/repo' --squash --match-head-commit ${HEAD_OID}"
if [ "$RC" -eq 0 ] && has_line "$OUT" "DELETE_BRANCH_MODE=separate-cleanup" && has_line "$OUT" "BASE_HELD_BY=" \
  && has_line "$OUT" "HEAD_DELETE=merge-cleanup" \
  && has_line "$OUT" "DELETE_BRANCH_NOTE=" && has_text "$OUT" "/merge-cleanup 7" \
  && [ "$E1_CMD" = "$E1_EXPECTED" ] \
  && ! has_text "$OUT" "--delete-branch" && ! has_text "$OUT" "bash -c" \
  && ! has_text "$OUT" "ff-delete-merged-head" && ! has_text "$OUT" "DELETE_PUSH_HOOKS=" \
  && ! has_text "$OUT" "SKIP_SIMPLE_GIT_HOOKS" && ! has_text "$OUT" "HUSKY"; then
  ok "E1: base を別 worktree が保持していれば MERGE_COMMAND は gh pr merge 1 コマンドだけで /merge-cleanup を案内する"
else
  bad "E1: base 保持時の merge コマンドが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$WORK" worktree remove --force "$TMP/wt-develop" >/dev/null 2>&1 || true
# PR の head 自体を別 worktree が保持する回（AC 1 の直接の形）
g -C "$WORK" checkout -q --detach "$HEAD_OID" >/dev/null 2>&1 || bad "E1a0: detach できません"
record pass
g -C "$WORK" worktree add -q "$TMP/wt-head" 'feature/#7-x' >/dev/null 2>&1 || bad "E1a0: head worktree を作れません"
run_finish "$WORK" precheck 7
E1A_CMD="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c=1; next } /^MERGE_COMMAND_END$/ { c=0 } c')"
if [ "$RC" -eq 0 ] && has_line "$OUT" "DELETE_BRANCH_MODE=separate-cleanup" && has_line "$OUT" "HEAD_HELD_BY=" \
  && has_line "$OUT" "HEAD_DELETE=merge-cleanup" \
  && has_line "$OUT" "DELETE_BRANCH_NOTE=" && has_text "$OUT" "/merge-cleanup 7" \
  && [ "$E1A_CMD" = "$E1_EXPECTED" ] \
  && ! has_text "$OUT" "--delete-branch" && ! has_text "$OUT" "bash -c" \
  && ! has_text "$OUT" "ff-delete-merged-head"; then
  ok "E1a: head を別 worktree が保持していれば MERGE_COMMAND は gh pr merge 1 コマンドだけで /merge-cleanup を案内する"
else
  bad "E1a: head 保持時の merge コマンドが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$WORK" worktree remove --force "$TMP/wt-head" >/dev/null 2>&1 || true
g -C "$WORK" checkout -q 'feature/#7-x' >/dev/null 2>&1 || true
record pass
g -C "$WORK" worktree add -q "$TMP/wt-develop" develop >/dev/null 2>&1 || bad "E1c0: worktree fixture を作れません"
FF_MERGE_DELETE_SEPARATE=1 run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "DELETE_BRANCH_MODE=separate-consumer" && has_line "$OUT" "DELETE_BRANCH_NOTE=" \
  && ! has_text "$OUT" "HEAD_DELETE=" && ! has_text "$OUT" "bash -c" && ! has_text "$OUT" "ff-delete-merged-head" \
  && ! has_text "$OUT" "--delete-branch" && ! has_text "$OUT" "SKIP_SIMPLE_GIT_HOOKS" && ! has_text "$OUT" "HUSKY"; then
  ok "E1c: 保持 worktree があっても FF_MERGE_DELETE_SEPARATE=1 は separate-consumer で gh pr merge だけを出す"
else
  bad "E1c: 保持中の separate-consumer が違う（rc=${RC}）: ${OUT}"
fi
# 生成物を改変せず bare origin で実走し、マージ後の /merge-cleanup が lease 削除・別 OID 保全を行うことを測る。
_ff_finish_merge_delete_cases
# fork の PR: origin の同名ブランチは別物なので削除案内を出さない
PR_CROSS=true write_pr_json "Closes #${PRN}" '[]'
run_finish "$WORK" precheck 7
if has_line "$OUT" "DELETE_BRANCH_MODE=separate-cleanup" && has_line "$OUT" "HEAD_DELETE=skipped-fork" \
  && ! has_text "$OUT" "DELETE_BRANCH_NOTE=" && ! has_text "$OUT" "bash -c" \
  && ! has_text "$OUT" "git push origin" && has_text "$ERR" "fork の PR"; then
  ok "E2: fork の PR（isCrossRepository=true）では head 削除案内を出さず理由を出す"
else
  bad "E2: fork の PR の扱いが違う: ${OUT} / ${ERR}"
fi
PR_CROSS=false write_pr_json "Closes #${PRN}" '[]'
# worktree の一覧が取れない回は保持者 0 とみなさず、merge コマンドを生成しない
mkdir -p "$TMP/gitstub"
REAL_GIT="$(command -v git)"
printf '#!/usr/bin/env bash\nif [ "${1:-}" = worktree ] && [ "${2:-}" = list ]; then echo "fatal: stub worktree list" >&2; exit 128; fi\nexec "%s" "$@"\n' "$REAL_GIT" >"$TMP/gitstub/git"
chmod +x "$TMP/gitstub/git"
RC=0; OUT="$( cd "$WORK" && PATH="$TMP/gitstub:$BIN:$PATH" bash "$FINISH" precheck 7 2>"$TMP/err" )" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 2 ] && has_text "$ERR" "worktree の一覧を取得できません" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN" && ! has_text "$OUT" "--delete-branch"; then
  ok "E3: git worktree list が失敗したら rc 2 で名指しし、merge コマンド（--delete-branch 付き）を生成しない"
else
  bad "E3: worktree 一覧の失敗が fail-open（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$WORK" worktree remove --force "$TMP/wt-develop" >/dev/null 2>&1 || true

_ff_finish_protected_head_cases

# ── F. precheck: Refs 運用（closing keyword 抵触） ─────────────────────────────
echo
echo "== F. precheck: Refs 運用 =="
# F1: Refs だけの本文 + コミット件名の fix: #N（conflict-commit）+ --subject / --body 無しは、止めずに既定値
# （件名 = PR タイトル + (#PR)、本文 = PR 本文の Refs 行）を組み立て、2b を当ててから MERGE_COMMAND へ載せる（Issue `#3225`）
write_pr_json "Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "REFS=owner/repo#9" && has_line "$OUT" "KEYWORD_GATE=conflict-commit" \
  && has_text "$OUT" "KEYWORD_CONFLICT=commit:" && has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" && has_line "$OUT" "MERGE_MESSAGE_GATE=ok" \
  && has_line "$OUT" "PRECHECK=ready" && has_text "$ERR" "既定値（件名 = PR タイトル + (#${PRN})、本文 = PR 本文の Refs 行）" \
  && ! has_text "$ERR" "--subject / --body が無い"; then
  ok "F1: コミット件名の closing keyword（fix: + Refs 運用の Issue）は抵触として拾い、--subject / --body 無しなら既定値を組み立てて 2b を通し rc 0 にする"
else
  bad "F1: Refs だけの PR の既定値の組み立てが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
F1_CMD="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c = 1; next } /^MERGE_COMMAND_END$/ { c = 0 } c')"
mkdir -p "$TMP/f1-evalbin"
cat >"$TMP/f1-evalbin/gh" <<'GH'
#!/usr/bin/env bash
while [ "$#" -gt 0 ]; do
  case "$1" in
    --subject) printf '%s' "$2" >"$EVAL_SUBJECT"; shift 2 ;;
    --body) printf '%s' "$2" >"$EVAL_BODY"; shift 2 ;;
    *) shift ;;
  esac
done
GH
chmod +x "$TMP/f1-evalbin/gh"
rm -f "$TMP/f1-subj.got" "$TMP/f1-body.got"
[ -z "$F1_CMD" ] || ( EVAL_SUBJECT="$TMP/f1-subj.got" EVAL_BODY="$TMP/f1-body.got" PATH="$TMP/f1-evalbin:$PATH" LC_ALL=C bash -c "$F1_CMD" ) || true
if [ -n "$F1_CMD" ] && has_text "$F1_CMD" "--squash" && [ "$(cat "$TMP/f1-subj.got" 2>/dev/null)" = "feat(#${PRN}): x (#${PRN})" ] \
  && [ "$(cat "$TMP/f1-body.got" 2>/dev/null)" = "Refs #${REFN}" ]; then
  ok "F1b: 既定値で生成した merge コマンドを評価すると、gh が受け取る件名は PR タイトル + (#PR)、本文は Refs 行になる"
else
  bad "F1b: 既定値の merge コマンドが違う（subject=$(cat "$TMP/f1-subj.got" 2>/dev/null) body=$(cat "$TMP/f1-body.got" 2>/dev/null)）: ${F1_CMD}"
fi
# F1c: コミット数を照合できない回の復帰手段は、PR 由来の base / head のブランチ名を 1 語ずつ引用した
# fetch コマンドで案内する。git の ref 名は ' ` $ ; を含められるので、案内を貼り付けた人のシェルで
# 構文として働かないこと（git を argv の記録だけにするスタブの下で実行し、sentinel が無いこと）を見る
# shellcheck disable=SC2016 # $(...) と `...` は名前の一部（展開しない）
F1C_BASE='q/base-'"'"'$(touch${IFS}f1c-sent)'"'"'`true`;x'
# shellcheck disable=SC2016
F1C_HEAD='q/head-'"'"'$(touch${IFS}f1c-sent)'"'"'`true`;x'
PR_BASE_REF="$F1C_BASE" PR_HEAD_REF="$F1C_HEAD" write_pr_json "Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7
write_pr_json "Refs #${REFN}" '[]'
F1C_CMD="$(awk 'index($0, "次を実行してから再実行する: ") { sub(/.*次を実行してから再実行する: /, ""); print; exit }' <<<"$ERR")"
mkdir -p "$TMP/f1c/bin" "$TMP/f1c/cwd"
cat > "$TMP/f1c/bin/git" <<'STUB'
#!/usr/bin/env bash
printf '%s\0' "$@" > "$F1C_ARGV"
STUB
chmod +x "$TMP/f1c/bin/git"
if [ -n "$F1C_CMD" ]; then
  (cd "$TMP/f1c/cwd" && F1C_ARGV="$TMP/f1c/argv" PATH="$TMP/f1c/bin:$PATH" bash -c "$F1C_CMD") >/dev/null 2>&1 || true
fi
if [ "$RC" -eq 2 ] && has_text "$ERR" "コミット数を照合できません" && [ -n "$F1C_CMD" ] \
  && [ ! -e "$TMP/f1c/cwd/f1c-sent" ] && [ -f "$TMP/f1c/argv" ] \
  && cmp -s "$TMP/f1c/argv" <(printf '%s\0' fetch origin "$F1C_BASE" "$F1C_HEAD"); then
  ok "F1c: コミット数を照合できない回の fetch の案内は、base / head のブランチ名を 1 語のリテラルとして渡す"
else
  bad "F1c: fetch の案内の引用が違う（rc=${RC} cmd=${F1C_CMD} sentinel=$([ -e "$TMP/f1c/cwd/f1c-sent" ] && echo 作成 || echo なし)）: ${ERR}"
fi
run_finish "$WORK" precheck 7 --subject "fix: #${REFN} y" --body "Refs #${REFN}"
if [ "$RC" -eq 1 ] && has_line "$OUT" "MERGE_MESSAGE_GATE=conflict" && has_text "$ERR" "実際に渡す squash メッセージ"; then
  ok "F2: 実際に渡す件名が Issue を閉じるなら rc 1 で止める"
else
  bad "F2: squash メッセージの抵触が止まらない（rc=${RC}）: ${OUT} / ${ERR}"
fi
SUBJ="chore: It's 引用 \$HOME \`whoami\` \"q\" (#${PRN})"
BODY="$(printf 'Refs #%s\n\npost-merge 検証が残るため open のまま維持する。' "$REFN")"
run_finish "$WORK" precheck 7 --subject "$SUBJ" --body "$BODY"
if [ "$RC" -eq 0 ] && has_line "$OUT" "MERGE_MESSAGE_GATE=ok" && has_line "$OUT" "KEYWORD_INSPECTED=" && has_text "$OUT" "--subject '" && has_text "$OUT" "--body '" \
  && ! has_line "$OUT" "MERGE_MESSAGE_SOURCE=" && ! has_text "$ERR" "既定値（件名"; then
  ok "F3: 検査を通った --subject / --body は既定値に置き換えず merge コマンドへ引用して載る（rc 0）"
else
  bad "F3: Refs 運用の merge コマンドが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 生成した merge コマンドを実際に評価し、gh が受け取る件名・本文が元の文字列とバイト同一であること
CMD="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c = 1; next } /^MERGE_COMMAND_END$/ { c = 0 } c')"
mkdir -p "$TMP/evalbin"
cat >"$TMP/evalbin/gh" <<'GH'
#!/usr/bin/env bash
while [ "$#" -gt 0 ]; do
  case "$1" in
    --subject) printf '%s' "$2" >"$EVAL_SUBJECT"; shift 2 ;;
    --body) printf '%s' "$2" >"$EVAL_BODY"; shift 2 ;;
    *) shift ;;
  esac
done
GH
chmod +x "$TMP/evalbin/gh"
printf '%s' "$SUBJ" >"$TMP/subj.src"; printf '%s' "$BODY" >"$TMP/body.src"
( EVAL_SUBJECT="$TMP/subj.got" EVAL_BODY="$TMP/body.got" PATH="$TMP/evalbin:$PATH" LC_ALL=C bash -c "$CMD" ) || true
if cmp -s "$TMP/subj.src" "$TMP/subj.got" && cmp -s "$TMP/body.src" "$TMP/body.got"; then
  ok "F4: 生成した merge コマンドを評価すると gh が受け取る --subject / --body が元の文字列とバイト同一"
else
  bad "F4: 生成した merge コマンドの引用が壊れている: ${CMD}"
fi
if has_line "$OUT" "MERGE_MESSAGE_GATE=ok" && has_line "$OUT" "KEYWORD_GATE=conflict-commit"; then
  ok "F5: コミット由来の抵触は 2a では止めず、2b（実際に渡す文字列）をマージの条件にする"
else
  bad "F5: 2a / 2b の分担が違う: ${OUT}"
fi

# F6: 既定値の組み立ての範囲（Issue `#3225`）。PR タイトルが抵触する・本文に Closes がある・merge commit 方式の回は
# 既定値を組み立てず従来どおり止める。本文の既定値は引用領域を除いた可視行のうち Refs 参照を含む行だけ
PR_TITLE="fix: #${REFN} x" PR_HEADLINE="chore: x" write_pr_json "Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=conflict-title" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" \
  && has_line "$OUT" "PRECHECK=blocked" && has_text "$ERR" "改題で消せる抵触" && ! has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" \
  && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F6a: PR タイトルだけが抵触する（conflict-title）回は既定値を組み立てず、改題を案内して止める"
else
  bad "F6a: conflict-title で既定値を組み立てた（rc=${RC}）: ${OUT} / ${ERR}"
fi
PR_TITLE="fix: #${REFN} x" write_pr_json "Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=conflict-commit" && has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" \
  && has_line "$OUT" "MERGE_MESSAGE_GATE=conflict" && has_line "$OUT" "PRECHECK=blocked" && has_text "$ERR" "既定の squash メッセージ" \
  && has_text "$ERR" "--subject / --body で明示して" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F6b: タイトルとコミットの両方が抵触する回は、既定の件名（タイトル由来）が 2b に抵触して止まり、merge コマンドを出さない"
else
  bad "F6b: 既定値の 2b 抵触が止まらない（rc=${RC}）: ${OUT} / ${ERR}"
fi
PR_CLOSING_REFS_JSON='[{"url":"https://github.com/owner/repo/issues/7"}]' write_pr_json "Closes #${PRN}
Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=conflict-commit" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" \
  && has_line "$OUT" "PRECHECK=blocked" && has_text "$ERR" "--subject / --body が無い" && ! has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" \
  && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F6c: 本文に Closes がある（Closes + Refs 併用）回は既定値を組み立てず、--subject / --body を求めて止める"
else
  bad "F6c: Closes 併用で既定値を組み立てた（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7 --merge-method merge
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=conflict-commit" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" \
  && has_text "$ERR" "merge commit 方式" && ! has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F6d: merge commit 方式のコミット由来抵触は既定値を組み立てず従来どおり止める"
else
  bad "F6d: merge 方式で既定値を組み立てた（rc=${RC}）: ${OUT} / ${ERR}"
fi
F6E_BODY="$(printf '## 概要\n\n本番公開後に URL を記録するため open のまま残す。\n\n  Refs #%s（マージ後の本番確認が残る）  \n- Refs owner/other#3\n\n```\nRefs #%s 例\n```\n\n<!-- Refs #%s -->' "$REFN" "$REFN" "$REFN")"
write_pr_json "$F6E_BODY" '[]'
run_finish "$WORK" precheck 7
F6E_CMD="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c = 1; next } /^MERGE_COMMAND_END$/ { c = 0 } c')"
rm -f "$TMP/f1-subj.got" "$TMP/f1-body.got"
[ -z "$F6E_CMD" ] || ( EVAL_SUBJECT="$TMP/f1-subj.got" EVAL_BODY="$TMP/f1-body.got" PATH="$TMP/f1-evalbin:$PATH" LC_ALL=C bash -c "$F6E_CMD" ) || true
if [ "$RC" -eq 0 ] && has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" && has_line "$OUT" "MERGE_MESSAGE_GATE=ok" \
  && [ "$(cat "$TMP/f1-body.got" 2>/dev/null)" = "$(printf 'Refs #%s（マージ後の本番確認が残る）\n- Refs owner/other#3' "$REFN")" ]; then
  ok "F6e: 既定の本文は PR 本文の Refs 行だけを出現順に改行で連ねる（前後の空白を除き、行頭の記号は残し、散文・コードブロック・HTML コメントを含めない）"
else
  bad "F6e: 既定の本文の抜き出しが違う（rc=${RC} body=$(cat "$TMP/f1-body.got" 2>/dev/null)）: ${OUT} / ${ERR}"
fi
# F6f: 組み立てる値が無い（PR タイトルが空）回は既定値へ倒さず、理由を 1 行で名指しして明示を求める（針が当たらない入力を緑にしない）
write_pr_json "Refs #${REFN}" '[]'
jq '.title = ""' "$TMP/pr.json" >"$TMP/pr-notitle.json" && cp "$TMP/pr-notitle.json" "$TMP/pr.json"
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=conflict-commit" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" \
  && has_text "$ERR" "既定値を組み立てられません（PR タイトルが空）" && ! has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" \
  && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F6f: PR タイトルが空の回は既定値を組み立てず、理由を名指しして --subject / --body を求めて止める"
else
  bad "F6f: 空タイトルで既定値へ倒れた（rc=${RC}）: ${OUT} / ${ERR}"
fi
# F6g: 散文に closing keyword がある（CLOSES_TEXT_ONLY_PROSE）回は既定値を組み立てない（本文が Refs だけではない）
PR_CLOSING_REFS_JSON='[]' write_pr_json "$(printf 'Refs #%s\n\nこの変更は fixes #%s の続き。' "$REFN" "$PRN")" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=prose" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" \
  && ! has_line "$OUT" "MERGE_MESSAGE_SOURCE=default" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F6g: 散文に closing keyword 付き参照がある回は既定値を組み立てず止める"
else
  bad "F6g: 散文の closing keyword があるのに既定値を組み立てた（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Refs #${REFN}" '[]'

# ── M. precheck: マージ方式の明示（--merge-method squash|merge。Issue `#2313`） ────────
echo
echo "== M. precheck: マージ方式の明示 =="
write_pr_json "Closes #${PRN}" '[]'
run_finish "$WORK" precheck 7 --merge-method merge
if [ "$RC" -eq 0 ] && has_line "$OUT" "MERGE_METHOD=merge" \
  && has_text "$OUT" "gh pr merge 7 --repo 'https://github.com/owner/repo' --merge --match-head-commit ${HEAD_OID} --delete-branch" \
  && ! has_text "$OUT" "--squash"; then
  ok "M1: --merge-method merge は --merge だけを載せ、match-head と --delete-branch を保つ（--squash を併記しない）"
else
  bad "M1: merge 方式の merge コマンドが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
for m2_args in "" "--merge-method squash"; do
  # shellcheck disable=SC2086 # 空と 2 語の引数集合を分割して渡す
  run_finish "$WORK" precheck 7 $m2_args
  if [ "$RC" -eq 0 ] && has_line "$OUT" "MERGE_METHOD=squash" \
    && has_text "$OUT" "gh pr merge 7 --repo 'https://github.com/owner/repo' --squash --match-head-commit ${HEAD_OID} --delete-branch" \
    && ! has_text "$OUT" " --merge "; then
    ok "M2: 方式指定（${m2_args:-省略}）は従来どおり --squash を生成する"
  else
    bad "M2: ${m2_args:-省略}の方式が squash でない（rc=${RC}）: ${OUT}"
  fi
done
# 不正値・空値・値の欠落・2 回目の指定は gh を呼ぶ前（PR_STATE= より前）に rc 2 で拒否する
: >"$TMP/m3-cases"
printf '%s\n' "rebase" "squash-merge" "MERGE" "" >"$TMP/m3-cases"
m3_n=0
while IFS= read -r m3_val; do
  m3_n=$((m3_n + 1))
  run_finish "$WORK" precheck 7 --merge-method "$m3_val"
  if [ "$RC" -eq 2 ] && has_text "$ERR" "--merge-method の値が不正です" && ! has_line "$OUT" "PR_STATE=" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
    ok "M3: 不正値「${m3_val:-（空）}」は gh を呼ぶ前に rc 2 で拒否し、merge コマンドを出さない"
  else
    bad "M3: 不正値「${m3_val:-（空）}」が拒否されない（rc=${RC}）: ${OUT} / ${ERR}"
  fi
done <"$TMP/m3-cases"
[ "$m3_n" -eq 4 ] || bad "M3: 不正値の集合が 4 件でない（${m3_n} 件。空振りで緑にしない）"
run_finish "$WORK" precheck 7 --merge-method
if [ "$RC" -eq 2 ] && ! has_line "$OUT" "PR_STATE=" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "M3b: 値の無い --merge-method は rc 2（Usage）で止まる"
else
  bad "M3b: 値の無い --merge-method の扱いが違う（rc=${RC}）: ${OUT}"
fi
for m4_pair in "merge squash" "squash merge" "merge merge"; do
  # shellcheck disable=SC2086 # 2 語を 2 引数へ分ける
  set -- $m4_pair
  run_finish "$WORK" precheck 7 --merge-method "$1" --merge-method "$2"
  if [ "$RC" -eq 2 ] && has_text "$ERR" "--merge-method が複数回指定されています" && ! has_line "$OUT" "PR_STATE=" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
    ok "M4: --merge-method の重複（${1} → ${2}）は競合として gh を呼ぶ前に rc 2 で拒否する"
  else
    bad "M4: --merge-method の重複（${1} → ${2}）が拒否されない（rc=${RC}）: ${OUT} / ${ERR}"
  fi
done
set --
# Refs 運用: コミット由来の抵触は merge commit 方式では --subject / --body で消せない（squash の F3 は rc 0）
write_pr_json "Refs #${REFN}" '[]'
M_SUBJ="release: develop を main へ (#${PRN})"
M_BODY="$(printf 'Refs #%s\n\nmerge commit で develop の履歴を保持する。' "$REFN")"
run_finish "$WORK" precheck 7 --merge-method merge --subject "$M_SUBJ" --body "$M_BODY"
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=conflict-commit" && has_line "$OUT" "MERGE_MESSAGE_GATE=ok" \
  && has_line "$OUT" "PRECHECK=blocked" && has_text "$ERR" "merge commit 方式" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "M5: Refs 運用 + merge 方式でコミットが Issue を閉じるなら、2b が通っても rc 1 で止めコマンドを出さない"
else
  bad "M5: merge 方式のコミット由来抵触が止まらない（rc=${RC}）: ${OUT} / ${ERR}"
fi
# コミット本文側（commit-body:）の closing keyword も同じく merge 方式では止める
PR_HEADLINE="chore: release prep" PR_COMMIT_BODY="fixes #${REFN}" write_pr_json "Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7 --merge-method merge --subject "$M_SUBJ" --body "$M_BODY"
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=conflict-commit" && has_text "$OUT" "KEYWORD_CONFLICT=commit-body:" \
  && has_line "$OUT" "PRECHECK=blocked" && has_text "$ERR" "merge commit 方式" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "M5b: コミット本文の closing keyword でも merge 方式は rc 1 で止める"
else
  bad "M5b: merge 方式のコミット本文由来抵触が止まらない（rc=${RC}）: ${OUT} / ${ERR}"
fi
PR_HEADLINE="chore: release prep" write_pr_json "Refs #${REFN}" '[]'
run_finish "$WORK" precheck 7 --merge-method merge
if [ "$RC" -eq 1 ] && has_line "$OUT" "KEYWORD_GATE=ok" && has_line "$OUT" "MERGE_MESSAGE_GATE=required" && has_text "$ERR" "--subject / --body が無い" \
  && has_text "$ERR" "merge commit の件名・本文" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "M6: Refs 運用 + merge 方式でも --subject / --body の明示は必須のまま（省略は rc 1）"
else
  bad "M6: merge 方式で Refs の明示要求が外れた（rc=${RC}）: ${OUT} / ${ERR}"
fi
run_finish "$WORK" precheck 7 --merge-method merge --subject "fix: #${REFN} release" --body "Refs #${REFN}"
if [ "$RC" -eq 1 ] && has_line "$OUT" "MERGE_MESSAGE_GATE=conflict" && has_text "$ERR" "実際に渡す merge メッセージ" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "M7: merge 方式でも実際に渡す件名が Issue を閉じるなら 2b で rc 1 に止める"
else
  bad "M7: merge 方式の 2b が働かない（rc=${RC}）: ${OUT} / ${ERR}"
fi
run_finish "$WORK" precheck 7 --merge-method merge --subject "$M_SUBJ" --body "$M_BODY"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KEYWORD_GATE=ok" && has_line "$OUT" "MERGE_MESSAGE_GATE=ok" && has_line "$OUT" "MERGE_METHOD=merge" \
  && has_text "$OUT" "--merge --match-head-commit ${HEAD_OID} --delete-branch" && ! has_text "$OUT" "--squash"; then
  ok "M8: 抵触の無い Refs 運用 + merge 方式は検査済み subject / body 付きの --merge コマンドを出す"
else
  bad "M8: merge 方式の Refs 運用コマンドが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 生成物を評価し、gh が受け取る方式・match-head・subject / body を実値で照合する
M_CMD="$(printf '%s\n' "$OUT" | awk '/^MERGE_COMMAND_BEGIN$/ { c = 1; next } /^MERGE_COMMAND_END$/ { c = 0 } c')"
mkdir -p "$TMP/m-evalbin"
cat >"$TMP/m-evalbin/gh" <<'GH'
#!/usr/bin/env bash
: >"$EVAL_FLAGS"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --subject) printf '%s' "$2" >"$EVAL_SUBJECT"; shift 2 ;;
    --body) printf '%s' "$2" >"$EVAL_BODY"; shift 2 ;;
    --match-head-commit) printf 'head=%s\n' "$2" >>"$EVAL_FLAGS"; shift 2 ;;
    --squash|--merge|--rebase|--delete-branch) printf '%s\n' "$1" >>"$EVAL_FLAGS"; shift ;;
    *) shift ;;
  esac
done
GH
chmod +x "$TMP/m-evalbin/gh"
printf '%s' "$M_SUBJ" >"$TMP/m-subj.src"; printf '%s' "$M_BODY" >"$TMP/m-body.src"
rm -f "$TMP/m-subj.got" "$TMP/m-body.got" "$TMP/m-flags.got"
( EVAL_SUBJECT="$TMP/m-subj.got" EVAL_BODY="$TMP/m-body.got" EVAL_FLAGS="$TMP/m-flags.got" PATH="$TMP/m-evalbin:$PATH" LC_ALL=C bash -c "$M_CMD" ) || true
M_FLAGS_EXPECT="$(printf -- '--merge\nhead=%s\n--delete-branch' "$HEAD_OID")"
if [ -n "$M_CMD" ] && cmp -s "$TMP/m-subj.src" "$TMP/m-subj.got" && cmp -s "$TMP/m-body.src" "$TMP/m-body.got" \
  && [ "$(cat "$TMP/m-flags.got" 2>/dev/null)" = "$M_FLAGS_EXPECT" ]; then
  ok "M9: 評価した merge コマンドで gh が受け取るのは --merge・照合済み head・バイト同一の subject / body"
else
  bad "M9: 評価した merge 方式コマンドの引数が違う: flags=[$(cat "$TMP/m-flags.got" 2>/dev/null)] cmd=${M_CMD}"
fi
# 別 worktree が base を保持する回: 方式を変えても separate-cleanup と /merge-cleanup 案内を保つ
g -C "$WORK" worktree add -q "$TMP/wt-develop-m" develop >/dev/null 2>&1 || bad "M10: worktree fixture を作れません"
run_finish "$WORK" precheck 7 --merge-method merge --subject "$M_SUBJ" --body "$M_BODY"
if [ "$RC" -eq 0 ] && has_line "$OUT" "DELETE_BRANCH_MODE=separate-cleanup" && has_line "$OUT" "BASE_HELD_BY=" \
  && has_line "$OUT" "HEAD_DELETE=merge-cleanup" && has_line "$OUT" "DELETE_BRANCH_NOTE=" && has_text "$OUT" "/merge-cleanup 7" \
  && has_text "$OUT" "--merge --match-head-commit ${HEAD_OID} \\" && ! has_text "$OUT" "--delete-branch" \
  && ! has_text "$OUT" "&& bash -c" && ! has_text "$OUT" "ff-delete-merged-head"; then
  ok "M10: base を別 worktree が保持する回は merge 方式でも --delete-branch と埋め込み削除を外し、/merge-cleanup を案内する"
else
  bad "M10: merge 方式の worktree 保持時コマンドが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$WORK" worktree remove --force "$TMP/wt-develop-m" >/dev/null 2>&1 || true
# 共有 emitter 単体: 方式の第 9 引数は squash / merge 以外を rc 2 で拒否し、何も出さない（hook の復旧経路も同じ emitter）
M_EMIT_RC=0
M_EMIT_OUT="$( . "$PLUGIN_ROOT/scripts/lib/merge-message.sh" && ff_merge_emit 7 'https://github.com/owner/repo' "$HEAD_OID" 0 "" "" "" "" rebase )" || M_EMIT_RC=$?
M_EMIT_DEFAULT="$( . "$PLUGIN_ROOT/scripts/lib/merge-message.sh" && ff_merge_emit 7 'https://github.com/owner/repo' "$HEAD_OID" 0 "" "" " --delete-branch" )"
if [ "$M_EMIT_RC" -eq 2 ] && [ -z "$M_EMIT_OUT" ] && has_text "$M_EMIT_DEFAULT" "--squash --match-head-commit ${HEAD_OID} --delete-branch"; then
  ok "M11: ff_merge_emit は不正な方式を出力 0 行の rc 2 で拒否し、第 9 引数の省略（hook の 7 引数呼び出し）は squash のまま"
else
  bad "M11: ff_merge_emit の方式引数の扱いが違う（rc=${M_EMIT_RC}）: [${M_EMIT_OUT}] / [${M_EMIT_DEFAULT}]"
fi

# ── F''. precheck: PR 本文中の Closes 引用と散文の分離 ────
OTHERN=88
# 1) Closes + コード span / フェンス内 citation: CLOSES_TEXT_ONLY に分離、AC 対象外、info のみで継続
: >"$STUB_LOG"
PR_CLOSING_REFS_JSON="[{\"url\":\"https://github.com/owner/repo/issues/${PRN}\"}]" \
  write_pr_json "$(printf 'Closes #%s\n\n補足で `Closes #%s` と\n```\nFixes #%s\n```\nを引用。' "$PRN" "$OTHERN" "$OTHERN")" '[]'
STUB_ISSUE_BODY="" run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "CLOSES=owner/repo#${PRN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=quoted" \
  && ! has_text "$STUB_LOG" "issues/${OTHERN}" \
  && has_text "$ERR" "受け入れ条件の照合対象には含めません" \
  && has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F2820-1: コード span・フェンス内の Closes 引用は CLOSES_TEXT_ONLY(quoted) に分け、AC 照合へ混ぜず info のみで通す"
else
  bad "F2820-1: quoted Closes の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 2) Closes + 散文内 closing keyword: AC 照合に混ぜず PRECHECK=blocked(rc 1) で言い換え案内
: >"$STUB_LOG"
PR_CLOSING_REFS_JSON="[{\"url\":\"https://github.com/owner/repo/issues/${PRN}\"}]" \
  write_pr_json "$(printf 'Closes #%s\n\n背景の Closes #%s を確認済み。' "$PRN" "$OTHERN")" '[]'
STUB_ISSUE_BODY="- [ ] remaining-ac" run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" \
  && has_line "$OUT" "CLOSES=owner/repo#${PRN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=prose" \
  && ! has_text "$OUT" "AC_UNCHECKED=owner/repo#${OTHERN}" \
  && ! has_text "$STUB_LOG" "issues/${OTHERN}" \
  && has_text "$ERR" "CLOSES_TEXT_ONLY=" && ! has_text "$OUT" "MERGE_COMMAND_BEGIN"; then
  ok "F2820-2: 散文中の意図しない Closes は AC 照合に混ぜず PRECHECK=blocked で止め、言い換えを案内する"
else
  bad "F2820-2: prose Closes の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 3) Refs + コード span 内 Closes 引用: Closes 運用へ誤分類せず AC 照合なしで通す
: >"$STUB_LOG"
PR_CLOSING_REFS_JSON='[]' \
  write_pr_json "$(printf 'Refs #%s（open 維持）\n\n経緯: `Closes #%s` を `Refs #%s` へ変更。' "$REFN" "$REFN" "$REFN")" '[]'
run_finish "$WORK" precheck 7 --subject "chore: update notes" --body "Refs #${REFN}"
if [ "$RC" -eq 0 ] && has_line "$OUT" "REFS=owner/repo#${REFN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${REFN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY=owner/repo#${REFN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=quoted" \
  && ! has_line "$OUT" "AC_UNCHECKED_COUNT=" \
  && has_line "$OUT" "EFFORT_REPORT_MISSING_COUNT=0"; then
  ok "F2820-3: Refs PR のコード span 引用 Closes は Closes 運用に倒さず AC 照合なしで通す"
else
  bad "F2820-3: Refs + quoted Closes の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 4) Refs + 散文内 closing keyword: Closes へ混ぜず OTHERN の issue view なしで PRECHECK=blocked(rc 1) で止める
: >"$STUB_LOG"
PR_CLOSING_REFS_JSON='[]' \
  write_pr_json "$(printf 'Refs #%s（open 維持）\n\n経緯: Closes #%s は別件。' "$REFN" "$OTHERN")" '[]'
run_finish "$WORK" precheck 7 --subject "chore: update notes" --body "Refs #${REFN}"
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" \
  && has_line "$OUT" "REFS=owner/repo#${REFN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=prose" \
  && ! has_line "$OUT" "AC_UNCHECKED_COUNT=" \
  && ! awk -v n="issue view ${OTHERN} " 'index($0, n) { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "F2820-4: Refs + 散文 Closes は CLOSES に混ぜず散文側 Issue の issue view なしで PRECHECK=blocked で止める"
else
  bad "F2820-4: Refs + prose Closes の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 5) 非デフォルト base 救済 (ACE-1037-1): 独立行 Closes は API 空でも CLOSES= に入り AUTO_CLOSE_UNRELIABLE=1
PR_CLOSING_REFS_JSON='[]' write_pr_json "Closes #${PRN}" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "CLOSES=owner/repo#${PRN}" \
  && has_line "$OUT" "AUTO_CLOSE_UNRELIABLE=1" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=none"; then
  ok "F2820-5: 独立行 Closes は API 空（非デフォルト base）でも CLOSES= と AUTO_CLOSE_UNRELIABLE=1 で救済される"
else
  bad "F2820-5: 非デフォルト base 救済が壊れている（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 6) 対象空（CLOSES/REFS とも空）+ 散文 owner/repo#N: PRECHECK=no-target で抜けず PRECHECK=blocked(rc 1) で止める
PR_CLOSING_REFS_JSON='[]' PR_TITLE="chore: clean" PR_HEADLINE="chore: clean" \
  write_pr_json "背景の Closes owner/repo#${OTHERN} を確認済み。" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && ! has_line "$OUT" "PRECHECK=no-target" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=prose" \
  && has_text "$ERR" "CLOSES_TEXT_ONLY="; then
  ok "F2820-6: 対象空 + 散文 owner/repo#N は no-target で抜けず dedicated CLOSES_TEXT_ONLY で PRECHECK=blocked"
else
  bad "F2820-6: 対象空 + 散文 owner/repo#N の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 7) 対象空 + コード引用のみ: PRECHECK=no-target(rc 0) となり引用先の Closes 追記を誤案内しない
PR_CLOSING_REFS_JSON='[]' PR_TITLE="chore: clean" PR_HEADLINE="chore: clean" \
  write_pr_json "Example: \`Closes #${OTHERN}\` was removed." '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "PRECHECK=no-target" && ! has_line "$OUT" "PRECHECK=blocked" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=quoted" \
  && ! has_text "$ERR" "Refs #${OTHERN} または Closes #${OTHERN}"; then
  ok "F2820-7: 対象空 + コード引用のみの Closes は PRECHECK=no-target になり不要な追記案内で止めない"
else
  bad "F2820-7: 対象空 + quoted Closes の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 8) Refs PR + 4 スペース字下げコード / 複数行インラインコード span 内 Closes: REFS_ONLY を維持し通る
PR_CLOSING_REFS_JSON='[]' \
  write_pr_json "$(printf 'Refs #%s（open 維持）\n\n    Closes #%s\n\n例: `see\nCloses #%s\nend` 終了。' "$REFN" "$REFN" "$OTHERN")" '[]'
run_finish "$WORK" precheck 7 --subject "chore: update notes" --body "Refs #${REFN}"
if [ "$RC" -eq 0 ] && has_line "$OUT" "REFS=owner/repo#${REFN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${REFN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=quoted"; then
  ok "F2820-8: 4スペース字下げコード・複数行インラインコード span 内の Closes は Refs を打ち消さず quoted 分類になる"
else
  bad "F2820-8: 字下げ・複数行コード span の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 9) 対象空 + コードスパン内の単独 #N 言及: 書き忘れ候補として PRECHECK=blocked(rc 1) で止める
PR_CLOSING_REFS_JSON='[]' PR_TITLE="chore: update note" PR_HEADLINE="chore: update note" \
  write_pr_json "対応対象は \`#${REFN}\` です" '[]'
run_finish "$WORK" precheck 7
if [ "$RC" -eq 1 ] && has_line "$OUT" "PRECHECK=blocked" && ! has_line "$OUT" "PRECHECK=no-target" \
  && has_text "$ERR" "候補があります（#${REFN}）"; then
  ok "F2820-9: コード表記の単独 #N は書き忘れ候補に残り PRECHECK=blocked で止める"
else
  bad "F2820-9: コード表記の単独 #N の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# 10) Refs PR + フェンス内 4 スペース ``` の次行 Closes + 複数段落 HTML コメント直後のフェンス内 Closes: REFS_ONLY を維持
PR_CLOSING_REFS_JSON='[]' \
  write_pr_json "$(printf 'Refs #%s（open 維持）\n\n```md\n    ```\nCloses #%s\n```\n\n<!-- p1\n\np2 -->\n~~~bash\nCloses #%s\n~~~' "$REFN" "$REFN" "$OTHERN")" '[]'
run_finish "$WORK" precheck 7 --subject "chore: update notes" --body "Refs #${REFN}"
if [ "$RC" -eq 0 ] && has_line "$OUT" "REFS=owner/repo#${REFN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${REFN}" \
  && ! has_line "$OUT" "CLOSES=owner/repo#${OTHERN}" \
  && has_line "$OUT" "CLOSES_TEXT_ONLY_KIND=quoted"; then
  ok "F2820-10: フェンス内4スペース三連バッククォート次行と複数段落コメント直後のフェンス内 Closes を誤昇格させず Refs を維持する"
else
  bad "F2820-10: フェンス終端・複数段落コメント直後の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

write_pr_json "Closes #${PRN}" '[]'

# PR_COMMITS は head のコミット数ぶん出る（先頭 1 行だけを出す退行を 1 コミットの fixture では拾えないため、
# ここで 2 コミット目を積んで行・順・件数を見る。以降の cleanup / knowledge-commit はコミット数に依存しない）
echo
echo "== F'. precheck: 複数コミットの PR_COMMITS =="
( cd "$WORK" && printf 'y\n' >y.txt && g add y.txt >/dev/null 2>&1 && g commit -qm "docs: second commit" >/dev/null 2>&1 \
  && g push -q origin 'feature/#7-x' >/dev/null 2>&1 ) || bad "F9: 2 コミット目の fixture を作れません"
HEAD_OID="$(g -C "$WORK" rev-parse HEAD)"
write_pr_json "Closes #${PRN}" '[]'
run_finish "$WORK" precheck 7
EXPECT_COMMITS="$(g -C "$WORK" log --format='PR_COMMITS=%h %s' "origin/develop..${HEAD_OID}")"
GOT_COMMITS="$(printf '%s\n' "$OUT" | awk 'index($0, "PR_COMMITS=") == 1')"
GOT_COUNT="$(printf '%s\n' "$GOT_COMMITS" | awk 'NF { c++ } END { print c + 0 }')"
if [ "$GOT_COUNT" -eq 2 ] && [ "$GOT_COMMITS" = "$EXPECT_COMMITS" ] && has_line "$OUT" "PR_COMMITS=${HEAD_OID:0:7} docs: second commit"; then
  ok "F9: 2 コミットの PR では PR_COMMITS が 2 行、git log と同じ順（新しい順）で出る"
else
  bad "F9: 複数コミットの PR_COMMITS が git log と一致しない（取得 ${GOT_COUNT} 行）: expect=[${EXPECT_COMMITS}] got=[${GOT_COMMITS}]"
fi
# API 代替も git log と同じ順（新しい順）で出る。gh の commits は古い順で返るので、fixture もその順にする
FIRST_OID="$(g -C "$WORK" rev-parse HEAD~1)"
cp "$TMP/pr.json" "$TMP/pr-keep.json"
jq --arg a "$FIRST_OID" --arg b "$HEAD_OID" --arg ha "fix: #${REFN} x" '.commits = [{oid: $a, messageHeadline: $ha, messageBody: "body"}, {oid: $b, messageHeadline: "docs: second commit", messageBody: ""}]' "$TMP/pr-keep.json" >"$TMP/pr.json"
RC=0; OUT="$( cd "$WORK" && PATH="$TMP/gitlogstub:$BIN:$PATH" bash "$FINISH" precheck 7 2>"$TMP/err" )" || RC=$?
mv "$TMP/pr-keep.json" "$TMP/pr.json"
GOT_API="$(printf '%s\n' "$OUT" | awk 'index($0, "PR_COMMITS=") == 1')"
EXPECT_API="$(printf 'PR_COMMITS=%s docs: second commit\nPR_COMMITS=%s fix: #%s x' "${HEAD_OID:0:7}" "${FIRST_OID:0:7}" "$REFN")"
if has_line "$OUT" "PR_COMMITS_SOURCE=api" && [ "$GOT_API" = "$EXPECT_API" ]; then
  ok "F10: API 代替の PR_COMMITS も git log と同じ新しい順で 2 行出る（gh の古い順をそのまま出さない）"
else
  bad "F10: API 代替の順序が git log と違う（rc=${RC}）: expect=[${EXPECT_API}] got=[${GOT_API}]"
fi

# ── C''. 変更クラスと実測の計上先 ─────────────────────────────────────────────
echo
echo "== C''. precheck: 変更クラスと実測の計上先 =="
set_pr_shape() { # <行数> <path>...（write_pr_json の files と行数を差し替える）
  local lines="$1"; shift
  jq --argjson lines "$lines" '.additions = $lines | .deletions = 0 | .files = ($ARGS.positional | map({path: .}))' \
    "$TMP/pr.json" --args "$@" >"$TMP/pr-shape.json" && cp "$TMP/pr-shape.json" "$TMP/pr.json"
}
expect_change_class() { # <期待> <説明> <行数> <path>...
  local want="$1" label="$2"; shift 2
  write_pr_json "Closes #${PRN}" '[]'
  set_pr_shape "$@"
  run_finish "$WORK" precheck 7
  if has_line "$OUT" "EFFORT_7_change_class=${want}"; then
    ok "$label"
  else
    bad "${label}（rc=${RC}）: ${OUT} / ${ERR}"
  fi
}
expect_change_class docs-only "C7a: 契約 path を含まない .md だけの変更は docs-only" 3 "docs/guide.md"
expect_change_class other "C7b: docs-template の .md だけでも契約変更は docs-only にしない" 1 "plugins/ff-dev-toolkit/docs-template/05-operations/deployment/x.md"
expect_change_class other "C7c: skills の references の .md だけでも契約変更は docs-only にしない" 1 "plugins/ff-dev-toolkit/skills/x/references/y.md"
expect_change_class small "C7d: 契約 path を含まない 3 行の実装変更は small" 3 "src/app.ts"
expect_change_class other "C7e: 契約 path を含まない 300 行の実装変更は other" 300 "src/app.ts"
expect_change_class other "C7f: hooks.json の 1 行変更は small にしない" 1 "plugins/ff-dev-toolkit/hooks/hooks.json"
cp "$ROOT/scripts/decision-tree/tree.tsv" "$TMP/tree.bak"
: >"$ROOT/scripts/decision-tree/tree.tsv"
expect_change_class other "C7g: 決定木が判定できない回は docs-only へ倒さない" 3 "docs/guide.md"
cp "$TMP/tree.bak" "$ROOT/scripts/decision-tree/tree.tsv"

CHILDN=8
write_two_closes() { # <head_ref> — PRN と CHILDN の 2 件を閉じる PR
  PR_HEAD_REF="$1" write_pr_json "Closes #${PRN}
Closes #${CHILDN}" '[]'
  jq --arg url "https://github.com/owner/repo/issues/${CHILDN}" '.closingIssuesReferences += [{url: $url}]' "$TMP/pr.json" >"$TMP/pr-two.json" \
    && cp "$TMP/pr-two.json" "$TMP/pr.json"
}
write_two_closes 'feature/#7-x'
run_finish "$WORK" precheck 7
if has_line "$OUT" "EFFORT_8_measured_on=7" && ! has_text "$OUT" "EFFORT_8_wallclock" && ! has_text "$OUT" "EFFORT_8_review_rounds" \
  && has_text "$OUT" "EFFORT_7_wallclock" && ! has_text "$OUT" "EFFORT_7_measured_on" && has_text "$OUT" "EFFORT_8_change_class="; then
  ok "C8a: ブランチと別番号の Issue は計上先だけを出し、ブランチの Issue の値を複写しない"
else
  bad "C8a: 計上先の出力が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 子のブランチに自分の実測が残っている回は、累積の実測を捨てない
g -C "$WORK" branch "feature/#${CHILDN}-own" >/dev/null 2>&1
write_two_closes 'feature/#7-x'
run_finish "$WORK" precheck 7
if ! has_text "$OUT" "measured_on" && has_line "$OUT" "EFFORT_${CHILDN}_wallclock_source=reflog"; then
  ok "C8e: 自分のブランチの実測がある Issue は計上先へ置き換えず、実測を出す"
else
  bad "C8e: 自分の実測がある Issue の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$WORK" branch -D "feature/#${CHILDN}-own" >/dev/null 2>&1
# 子に旧 4 指標の実測が無く、実施した巡（ff-review-conducted）だけが残る回も計上先へ潰さない
_c8f_dir="$(g -C "$WORK" rev-parse --path-format=absolute --git-common-dir)/ff-review-conducted"
mkdir -p "$_c8f_dir"
printf '# ff-review-conducted v1\n# issue=%s\n1234567890abcdef1234567890abcdef12345678\tcodex-cli\t1700000000\n' "$CHILDN" > "${_c8f_dir}/feature${CHILDN}-own.tsv"
write_two_closes 'feature/#7-x'
run_finish "$WORK" precheck 7
if ! has_text "$OUT" "EFFORT_${CHILDN}_measured_on=" && has_line "$OUT" "EFFORT_${CHILDN}_review_rounds_reported=1"; then
  ok "C8f: 子に実施した巡だけが残る回は計上先へ置き換えず、review_rounds_reported を出す"
else
  bad "C8f: 子の実施した巡が計上先へ潰された（rc=${RC}）: ${OUT} / ${ERR}"
fi
rm -rf "$_c8f_dir"
write_two_closes 'codex/7-x'
run_finish "$WORK" precheck 7
if has_line "$OUT" "EFFORT_8_measured_on=7"; then
  ok "C8b: ホストが作るブランチでも計上先を読む"
else
  bad "C8b: ホストのブランチの計上先が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_two_closes 'chore/no-number'
run_finish "$WORK" precheck 7
if ! has_text "$OUT" "measured_on" && has_text "$OUT" "EFFORT_8_wallclock" && has_text "$OUT" "EFFORT_7_wallclock"; then
  ok "C8c: ブランチから Issue 番号を読めない回は計上先を出さず、従来どおり各 Issue を読む"
else
  bad "C8c: 番号の無いブランチの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_two_closes 'feature/#9-x'
run_finish "$WORK" precheck 7
if ! has_text "$OUT" "measured_on" && has_text "$OUT" "EFFORT_8_wallclock"; then
  ok "C8d: ブランチの Issue が Closes に無い回は計上先を出さない（書き戻されない番号を指さない）"
else
  bad "C8d: Closes に無いブランチの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
write_pr_json "Closes #${PRN}" '[]'

# ── G. cleanup ────────────────────────────────────────────────────────────────
echo
echo "== G. cleanup =="
export FF_DEV_TOOLKIT_STATE_DIR="$TMP/ff-state"
write_pr_json "Closes #${PRN}" '[]'
run_finish "$WORK" cleanup abc
[ "$RC" -eq 1 ] && ok "G1: PR 番号でない引数は rc 1（委譲先の PARTIAL = 2 と重ねない）" || bad "G1: 不正な PR 番号の扱いが違う（rc=${RC}）"
STUB_GH_DOWN=1 run_finish "$WORK" cleanup 7
if [ "$RC" -eq 1 ] && has_text "$ERR" "gh 不通"; then ok "G2: gh 不通は委譲前に rc 1 で名指しする（未実行を PARTIAL と区別する）"; else bad "G2: gh 不通の扱いが違う（rc=${RC}）: ${ERR}"; fi
STUB_PR_MISSING=1 run_finish "$WORK" cleanup 7
if [ "$RC" -eq 1 ] && has_text "$ERR" "PR #${PRN} が見つかりません"; then ok "G3: PR 不在は委譲前に rc 1 で名指しする"; else bad "G3: PR 不在の扱いが違う（rc=${RC}）: ${ERR}"; fi
# 委譲先を stub に差し替え: argv と環境を記録し rc 2（PARTIAL）で終わる
cat >"$ROOT/scripts/merge-cleanup.sh" <<'STUB'
#!/usr/bin/env bash
printf 'argv=%s\n' "$*"
printf 'root=%s\n' "${FF_DEV_TOOLKIT_ROOT:-}"
printf 'ignore=%s\n' "${FF_MERGE_CLEANUP_IGNORE_PATHS:-}"
exit 2
STUB
FF_MERGE_CLEANUP_IGNORE_PATHS='videos/**' run_finish "$WORK" cleanup --dry-run 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "argv=--dry-run 7" && has_line "$OUT" "root=${ROOT_P}" && has_line "$OUT" "ignore=videos/**" && has_line "$OUT" "CLEANUP_RC=2" \
  && has_line "$OUT" "CLEANUP_LOG="; then
  ok "G4: merge-cleanup.sh へ同一行 handoff で委譲し、--dry-run と PR 番号・FF_MERGE_CLEANUP_IGNORE_PATHS をそのまま渡し、終了コードを素通しする"
else
  bad "G4: 委譲が違う（rc=${RC}）: ${OUT}"
fi
# 別の worktree を退避するオプトイン（Issue `#3244`）も、渡した回だけ委譲先へ届く
run_finish "$WORK" cleanup --detach-base-worktree --dry-run 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "argv=--dry-run --detach-base-worktree 7"; then
  ok "G4b: --detach-base-worktree を merge-cleanup.sh へ渡す"
else
  bad "G4b: --detach-base-worktree の受け渡しが違う（rc=${RC}）: ${OUT}"
fi
cat >"$ROOT/scripts/merge-cleanup.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' 'preamble-should-not-show'
printf '%s\n' '## マージ後 Cleanup 結果'
printf '%s\n' 'summary-line'
exit 0
STUB
run_finish "$WORK" cleanup 7
G6_LOG="$(awk 'index($0, "CLEANUP_LOG=") == 1 { print substr($0, 13); exit }' <<<"$OUT")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "summary-line" && has_line "$OUT" "CLEANUP_RC=0" && has_line "$OUT" "CLEANUP_LOG=" \
  && ! has_text "$OUT" "preamble-should-not-show" && [ -n "$G6_LOG" ] && [ -f "$G6_LOG" ] \
  && awk 'index($0, "preamble-should-not-show") { f = 1 } END { exit f ? 0 : 1 }' "$G6_LOG"; then
  case "$G6_LOG" in
    "$WORK"|"$WORK"/*) G6_INSIDE=1 ;;
    *) G6_INSIDE=0 ;;
  esac
  if [ "$G6_INSIDE" -eq 0 ]; then
    ok "G6: cleanup の stdout は要約と CLEANUP_RC と CLEANUP_LOG で、全文は作業ツリーの外のログ"
  else
    bad "G6: CLEANUP_LOG が作業ツリーの中: ${G6_LOG}"
  fi
else
  bad "G6: 要約出力が違う（rc=${RC} log=${G6_LOG}）: ${OUT}"
fi
run_finish "$WORK" cleanup --verbose 7
if [ "$RC" -eq 0 ] && has_text "$OUT" "preamble-should-not-show" && has_line "$OUT" "summary-line" && has_line "$OUT" "CLEANUP_LOG="; then
  ok "G6b: --verbose は全文も stdout に出す"
else
  bad "G6b: --verbose の出力が違う（rc=${RC}）: ${OUT}"
fi
cat >"$ROOT/scripts/merge-cleanup.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' 'warning-before-heading'
printf '%s\n' '## マージ後 Cleanup 結果'
printf '%s\n' '上の警告を参照'
exit 2
STUB
run_finish "$WORK" cleanup 7
if [ "$RC" -eq 2 ] && has_line "$OUT" "warning-before-heading" && has_line "$OUT" "上の警告を参照" \
  && has_line "$OUT" "CLEANUP_RC=2" && has_line "$OUT" "CLEANUP_LOG="; then
  ok "G6d: 終了コードが 0 でない回は見出しより前の警告も stdout に出す"
else
  bad "G6d: 失敗時の全文出力が違う（rc=${RC}）: ${OUT}"
fi
cat >"$ROOT/scripts/merge-cleanup.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' 'warning-before-heading'
printf '%s\n' '## マージ後 Cleanup 結果'
printf '%s\n' '削除していない（保護。上の警告を参照）'
exit 0
STUB
run_finish "$WORK" cleanup 7
if [ "$RC" -eq 0 ] && has_line "$OUT" "warning-before-heading" && has_text "$OUT" "上の警告を参照" \
  && has_line "$OUT" "CLEANUP_RC=0" && has_line "$OUT" "CLEANUP_LOG="; then
  ok "G6e: 成功でも要約が上の警告を参照する回は全文を出す"
else
  bad "G6e: 警告参照の全文出力が違う（rc=${RC}）: ${OUT}"
fi
cat >"$ROOT/scripts/merge-cleanup.sh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' 'preamble-should-not-show'
printf '%s\n' '## マージ後 Cleanup 結果'
printf '%s\n' 'summary-line'
exit 0
STUB
mkdir -p "$TMP/no-home"
g6c_home_set=0; g6c_home="${HOME-}"; [ -n "${HOME+x}" ] && g6c_home_set=1
g6c_state="${FF_DEV_TOOLKIT_STATE_DIR-}"
g6c_tmpdir_set=0; g6c_tmpdir="${TMPDIR-}"; [ -n "${TMPDIR+x}" ] && g6c_tmpdir_set=1
unset HOME
unset FF_DEV_TOOLKIT_STATE_DIR
export TMPDIR="$TMP/no-home"
run_finish "$WORK" cleanup 7
if [ "$g6c_home_set" -eq 1 ]; then HOME="$g6c_home"; export HOME; else unset HOME; fi
export FF_DEV_TOOLKIT_STATE_DIR="$g6c_state"
if [ "$g6c_tmpdir_set" -eq 1 ]; then TMPDIR="$g6c_tmpdir"; export TMPDIR; else unset TMPDIR; fi
G6C_LOG="$(awk 'index($0, "CLEANUP_LOG=") == 1 { print substr($0, 13); exit }' <<<"$OUT")"
# macOS の TMPDIR は /var → /private/var のシンボリックリンクを含むので、物理パスでも照合する
G6C_TMP_P="$(cd "$TMP" && pwd -P)"
case "$G6C_LOG" in
  "$TMP/no-home/ff-dev-toolkit/logs"/* | "$G6C_TMP_P/no-home/ff-dev-toolkit/logs"/*) G6C_PLACE=1 ;;
  *) G6C_PLACE=0 ;;
esac
if [ "$RC" -eq 0 ] && [ "$G6C_PLACE" -eq 1 ] && has_line "$OUT" "summary-line" && has_line "$OUT" "CLEANUP_RC=0" \
  && ! has_text "$ERR" "unbound variable"; then
  ok "G6c: HOME も状態ディレクトリも無いときは TMPDIR へログを置き、委譲する"
else
  bad "G6c: HOME 未設定のログ先が違う（rc=${RC} log=${G6C_LOG}）: ${OUT} / ${ERR}"
fi
FF_DEV_TOOLKIT_STATE_DIR="$WORK/inside-log" run_finish "$WORK" cleanup 7
if [ "$RC" -eq 1 ] && has_text "$ERR" "リポジトリ内" && ! has_text "$OUT" "argv=" && ! has_text "$OUT" "summary-line"; then
  ok "G7: ログ先がリポジトリ内なら委譲前に rc 1"
else
  bad "G7: リポジトリ内ログの扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
rm -rf "$WORK/inside-log"
export FF_DEV_TOOLKIT_STATE_DIR="$TMP/ff-state"
rm -f "$ROOT/scripts/merge-cleanup.sh"
run_finish "$WORK" cleanup 7
if [ "$RC" -eq 1 ] && has_text "$ERR" "同梱 script が無いか symlink です"; then
  ok "G5: 委譲先が無ければ rc 1 で名指しする（黙って 0 で終わらない）"
else
  bad "G5: 委譲先不在の扱いが違う（rc=${RC}）: ${ERR}"
fi
cp "$PLUGIN_ROOT/scripts/merge-cleanup.sh" "$ROOT/scripts/merge-cleanup.sh"

# ── H. knowledge-commit ───────────────────────────────────────────────────────
echo
echo "== H. knowledge-commit =="
KW="$TMP/kw"
g clone -q "$TMP/origin.git" "$KW" >/dev/null 2>&1
g -C "$KW" remote set-head origin develop >/dev/null 2>&1
# 実 identity 相当（合成 identity ではない）を fixture lib で書く（外側の git 設定へ漏らさない）
ff_git_fixture_init "$KW" "Knowledge Test" "knowledge-test@example.com" >/dev/null 2>&1 || bad "H0: clone 済み fixture へ identity を書けません"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
run_finish "$KW" knowledge-commit status
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PENDING=0"; then ok "H1: status は書き込み口へ素通しする"; else bad "H1: status が違う（rc=${RC}）: ${OUT} / ${ERR}"; fi
printf -- '- obs\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --claim docs/08-knowledge/OBSERVATIONS.md --source obs --id OBS-1 --summary "要約" -- docs/08-knowledge/OBSERVATIONS.md
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PENDING=1"; then
  ok "H2: add は書き込み口へ渡る（.version-claims が無いリポジトリでは --claim は何もしない）"
else
  bad "H2: add が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
run_finish "$KW" knowledge-commit commit
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_SUBJECT=knowledge: OBS-1 要約" && [ "$(git -C "$KW" log -1 --format=%s)" = "knowledge: OBS-1 要約" ]; then
  ok "H3: commit は書き込み口が作る（件名 knowledge: <ID> <要約>）"
else
  bad "H3: commit が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" && has_line "$OUT" "KNOWLEDGE_PUSHED_SHA=$(git -C "$KW" rev-parse HEAD)" \
  && [ "$(git -C "$TMP/origin.git" rev-parse develop)" = "$(git -C "$KW" rev-parse HEAD)" ]; then
  ok "H4: push は default branch へ届き、push 出力の -> <default> を照合して KNOWLEDGE_PUSHED_SHA を出す"
else
  bad "H4: push が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# detached HEAD からは HEAD:<default> で送る
printf -- '- obs2\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-2 --summary "要約2" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
g -C "$KW" checkout -q --detach HEAD
run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" && has_text "$ERR" "HEAD:develop"; then
  ok "H5: detached HEAD では refspec を HEAD:<default> にして送る"
else
  bad "H5: detached HEAD の push が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$KW" checkout -q develop
# 別ブランチからの直 push は前提不一致で rc 2
g -C "$KW" checkout -q -b other >/dev/null 2>&1
run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 2 ] && has_text "$ERR" "直 push の前提と不一致"; then ok "H6: default branch 以外からの push は rc 2 で止める"; else bad "H6: 別ブランチ push の扱いが違う（rc=${RC}）: ${ERR}"; fi
g -C "$KW" checkout -q develop
# 保護ルールによる拒否: pre-receive hook で再現
mkdir -p "$TMP/origin.git/hooks"
printf '#!/usr/bin/env bash\necho "remote: error: GH006: Protected branch update failed" >&2\necho "remote: error: Changes must be made through a pull request." >&2\nexit 1\n' >"$TMP/origin.git/hooks/pre-receive"
chmod +x "$TMP/origin.git/hooks/pre-receive"
printf -- '- obs3\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-3 --summary "要約3" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 3 ] && has_line "$OUT" "KNOWLEDGE_PUSH=protected" && has_text "$ERR" "PR 経由へ切り替える"; then
  ok "H7: 保護ルールで拒否されたら rc 3・KNOWLEDGE_PUSH=protected で PR 経由を案内する（commit は残す）"
else
  bad "H7: 保護拒否の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# classic 保護の拒否全般（GH006）・必須チェック・push 制限による拒否も PR 経由（rc 3）へ寄せる（probe の
# 判定が外れた回の安全網）。各針を単独で当てるため、GH006 行は署名必須のケースにだけ付ける。
# 必須チェックの文言は GitHub Docs「Troubleshooting required status checks」の例、push 制限の文言は推定
for _h7_msg in 'Required status check \"ci\" is expected.' "You're not authorized to push to this branch." \
  'GH006: Protected branch update failed for refs/heads/develop.|Commits must have verified signatures.'; do
  {
    printf '#!/usr/bin/env bash\n'
    _h7_rest="$_h7_msg"
    while :; do
      printf 'echo "remote: error: %s" >&2\n' "${_h7_rest%%|*}"
      [[ "$_h7_rest" == *"|"* ]] || break
      _h7_rest="${_h7_rest#*|}"
    done
    printf 'exit 1\n'
  } >"$TMP/origin.git/hooks/pre-receive"
  run_finish "$KW" knowledge-commit push
  if [ "$RC" -eq 3 ] && has_line "$OUT" "KNOWLEDGE_PUSH=protected"; then
    ok "H7b: 「${_h7_msg}」の拒否も rc 3・KNOWLEDGE_PUSH=protected で PR 経由へ"
  else
    bad "H7b: 「${_h7_msg}」の拒否が rc 3 にならない（rc=${RC}）: ${OUT} / ${ERR}"
  fi
done
rm -f "$TMP/origin.git/hooks/pre-receive"
# H7c: push 前の保護判定（protected → git push を実行せず rc 3 / unprotected → push / unknown → push を試して拒否文言で分岐）
# GIT_SSH_COMMAND でネットワークへ出ずにローカル bare repo（$TMP/origin.git）へ繋ぎ、
# git remote get-url --push --all origin が本物の SSH GitHub URL を返す状態で実測する
H7C_SSH="$TMP/h7c-fake-ssh.sh"
cat >"$H7C_SSH" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  case "\$arg" in
    *git-upload-pack*) exec git-upload-pack "$TMP/origin.git" ;;
    *git-receive-pack*) exec git-receive-pack "$TMP/origin.git" ;;
  esac
done
exit 99
EOF
chmod +x "$H7C_SSH"
H7C_GH_CFG="$TMP/h7c-gh-cfg"
mkdir -p "$H7C_GH_CFG"
printf 'ghe.example.com:\n    user: tester\n    git_protocol: ssh\n' >"$H7C_GH_CFG/hosts.yml"
g -C "$KW" config remote.origin.url "git@github.com:owner/repo.git" >/dev/null 2>&1
H7C_PREPUSH_HOOK="$(git -C "$KW" rev-parse --absolute-git-dir)/hooks/pre-push"
H7C_PREPUSH_MARK="$TMP/h7c-prepush-ran"
mkdir -p "${H7C_PREPUSH_HOOK%/*}"
printf '#!/usr/bin/env bash\nprintf "ran\\n" >"%s"\necho "local pre-push hook blocked direct push" >&2\nexit 1\n' "$H7C_PREPUSH_MARK" >"$H7C_PREPUSH_HOOK"
chmod +x "$H7C_PREPUSH_HOOK"
H7C_ORIGIN_BEFORE="$(git -C "$TMP/origin.git" rev-parse develop)"
H7C_HEAD_BEFORE="$(git -C "$KW" rev-parse HEAD)"
# H7c-1a: classic protection=protected は pre-push hook（git push）を実行せずに rc 3・KNOWLEDGE_PUSH=protected
rm -f "$H7C_PREPUSH_MARK"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_CLASSIC=true STUB_RULESETS=false run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 3 ] && has_line "$OUT" "KNOWLEDGE_PUSH=protected" && has_text "$ERR" "PR 経由へ切り替える" \
  && [ ! -e "$H7C_PREPUSH_MARK" ] \
  && [ "$(git -C "$TMP/origin.git" rev-parse develop)" = "$H7C_ORIGIN_BEFORE" ] \
  && [ "$(git -C "$KW" rev-parse HEAD)" = "$H7C_HEAD_BEFORE" ]; then
  ok "H7c-1a: classic 保護で protected のときは git push（pre-push hook）を実行せず rc 3・KNOWLEDGE_PUSH=protected で PR 経由を案内する"
else
  bad "H7c-1a: classic 保護の事前判定が違う（rc=${RC} prepush=$([ -e "$H7C_PREPUSH_MARK" ] && echo ran || echo none)）: ${OUT} / ${ERR}"
fi
# H7c-1b: rulesets protection=protected も同じく git push を実行せずに rc 3・KNOWLEDGE_PUSH=protected
rm -f "$H7C_PREPUSH_MARK"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_CLASSIC=404 STUB_RULESETS=true run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 3 ] && has_line "$OUT" "KNOWLEDGE_PUSH=protected" && has_text "$ERR" "PR 経由へ切り替える" \
  && [ ! -e "$H7C_PREPUSH_MARK" ] \
  && [ "$(git -C "$TMP/origin.git" rev-parse develop)" = "$H7C_ORIGIN_BEFORE" ]; then
  ok "H7c-1b: rulesets 保護で protected のときも git push を実行せず rc 3・KNOWLEDGE_PUSH=protected で PR 経由を案内する"
else
  bad "H7c-1b: rulesets 保護の事前判定が違う（rc=${RC} prepush=$([ -e "$H7C_PREPUSH_MARK" ] && echo ran || echo none)）: ${OUT} / ${ERR}"
fi
# H7c-4c: hosts.yml に登録された信頼済み GHE ホストでは --hostname <ghe-host> を明示して保護判定する
rm -f "$H7C_PREPUSH_MARK"
: >"$STUB_LOG"
g -C "$KW" config remote.origin.url "git@ghe.example.com:org/repo.git" >/dev/null 2>&1
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_CLASSIC=true STUB_RULESETS=false run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 3 ] && has_line "$OUT" "KNOWLEDGE_PUSH=protected" && [ ! -e "$H7C_PREPUSH_MARK" ] \
  && awk 'index($0, "api --hostname ghe.example.com repos/org/repo/branches/develop/protection ") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H7c-4c: hosts.yml に登録済みの GHE ホストでは --hostname に origin のホストを渡して保護判定し push 前に止める"
else
  bad "H7c-4c: GHE ホストの事前保護判定が違う（rc=${RC}）: ${OUT} / ${ERR} / log=$(cat "$STUB_LOG")"
fi
g -C "$KW" config remote.origin.url "git@github.com:owner/repo.git" >/dev/null 2>&1
rm -f "$H7C_PREPUSH_HOOK" "$H7C_PREPUSH_MARK"
# H7c-3: 保護判定ができない（API 失敗 → unknown）ときは push を試し、拒否メッセージで分岐する
H7C_PRERECV_MARK="$TMP/h7c-prerecv-ran"
rm -f "$H7C_PRERECV_MARK"
printf '#!/usr/bin/env bash\nprintf "ran\\n" >"%s"\necho "remote: error: Changes must be made through a pull request." >&2\nexit 1\n' "$H7C_PRERECV_MARK" >"$TMP/origin.git/hooks/pre-receive"
chmod +x "$TMP/origin.git/hooks/pre-receive"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_CLASSIC=500 STUB_RULESETS=500 run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 3 ] && has_line "$OUT" "KNOWLEDGE_PUSH=protected" && [ -f "$H7C_PRERECV_MARK" ]; then
  ok "H7c-3a: 保護判定が API 失敗（unknown）のときは push を試し、保護拒否文言で rc 3・KNOWLEDGE_PUSH=protected に分岐する"
else
  bad "H7c-3a: unknown 時の保護拒否分岐が違う（rc=${RC} prerecv=$([ -e "$H7C_PRERECV_MARK" ] && echo ran || echo none)）: ${OUT} / ${ERR}"
fi
rm -f "$H7C_PRERECV_MARK"
printf '#!/usr/bin/env bash\nprintf "ran\\n" >"%s"\necho "remote: error: custom rejection message" >&2\nexit 1\n' "$H7C_PRERECV_MARK" >"$TMP/origin.git/hooks/pre-receive"
chmod +x "$TMP/origin.git/hooks/pre-receive"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_CLASSIC=500 STUB_RULESETS=500 run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 1 ] && has_line "$OUT" "KNOWLEDGE_PUSH=rejected" && [ -f "$H7C_PRERECV_MARK" ]; then
  ok "H7c-3b: 保護判定が API 失敗（unknown）で保護以外の拒否文言のときは push を試して rc 1・KNOWLEDGE_PUSH=rejected に分岐する"
else
  bad "H7c-3b: unknown 時の非保護拒否分岐が違う（rc=${RC} prerecv=$([ -e "$H7C_PRERECV_MARK" ] && echo ran || echo none)）: ${OUT} / ${ERR}"
fi
rm -f "$TMP/origin.git/hooks/pre-receive" "$H7C_PRERECV_MARK"
# H7c-2: 保護判定が保護なし（classic=false [protected-no-pr] かつ rulesets=false → unprotected）のときは通常どおり push する
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_CLASSIC=false STUB_RULESETS=false run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" \
  && [ "$(git -C "$TMP/origin.git" rev-parse develop)" = "$H7C_HEAD_BEFORE" ]; then
  ok "H7c-2: 保護判定が unprotected（classic=protected-no-pr + rulesets=none）のときは通常どおり push して rc 0"
else
  bad "H7c-2: unprotected 時の push が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# H7c-4e: 未信頼ホスト（例: GitLab）は GH_ENTERPRISE_TOKEN があっても gh api を一切呼ばず unknown で push を試す
printf -- '- obs3-untrusted\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
GIT_SSH_COMMAND="$H7C_SSH" run_finish "$KW" knowledge-commit add --source obs --id OBS-3 --summary "要約3untrusted" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
g -C "$KW" config remote.origin.url "git@gitlab.example.com:org/repo.git" >/dev/null 2>&1
: >"$STUB_LOG"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" GH_HOST=ghe.example.com GH_ENTERPRISE_TOKEN=secret-token STUB_CLASSIC=true STUB_RULESETS=true run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" \
  && ! awk 'index($0, "api ") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H7c-4e: 未信頼ホスト（gitlab.example.com）は GH_ENTERPRISE_TOKEN 存在下でも gh api を呼ばずトークン送出せずに push を試す"
else
  bad "H7c-4e: 未信頼ホストへ gh api が呼ばれたか push が止まった（rc=${RC}）: ${OUT} / ${ERR} / log=$(cat "$STUB_LOG")"
fi
# H7c-4a: fork（origin=保護なし）で GH_REPO / GH_HOST / gh-resolved=base が保護済み upstream を指しても origin 側を照会して直 push する
printf -- '- obs3-fork\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
GIT_SSH_COMMAND="$H7C_SSH" run_finish "$KW" knowledge-commit add --source obs --id OBS-3 --summary "要約3fork" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
g -C "$KW" config remote.origin.url "git@github.com:fork-owner/repo.git" >/dev/null 2>&1
g -C "$KW" remote add upstream "https://ghe.example.com/upstream/repo.git" >/dev/null 2>&1
g -C "$KW" config remote.upstream.gh-resolved base >/dev/null 2>&1
: >"$STUB_LOG"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" GH_REPO=upstream/repo GH_HOST=ghe.example.com STUB_PROTECTED_REPO=upstream/repo STUB_RULESETS=false run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" \
  && awk 'index($0, "api --hostname github.com repos/fork-owner/repo/branches/develop/protection ") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG" \
  && ! awk 'index($0, "repos/upstream/repo/") { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H7c-4a: GH_REPO / GH_HOST / upstream の gh-resolved=base が保護済み別リポジトリを指しても origin のホストとリポジトリを照会し直 push する"
else
  bad "H7c-4a: 別リポジトリの保護判定で誤停止したか照会先が違う（rc=${RC}）: ${OUT} / ${ERR} / log=$(cat "$STUB_LOG")"
fi
g -C "$KW" remote remove upstream >/dev/null 2>&1
# H7c-4d: remote.origin.pushurl が remote.origin.url と異なるときは pushurl 側を照会する
printf -- '- obs3-pushurl\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
GIT_SSH_COMMAND="$H7C_SSH" run_finish "$KW" knowledge-commit add --source obs --id OBS-3 --summary "要約3pushurl" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
g -C "$KW" config remote.origin.url "git@github.com:upstream/repo.git" >/dev/null 2>&1
g -C "$KW" config remote.origin.pushurl "git@github.com:fork-owner/repo.git" >/dev/null 2>&1
: >"$STUB_LOG"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_PROTECTED_REPO=upstream/repo STUB_RULESETS=false run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" \
  && awk 'index($0, "api --hostname github.com repos/fork-owner/repo/branches/develop/protection ") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H7c-4d: remote.origin.pushurl が設定されていれば fetch URL でなく pushurl 側の保護を照会する"
else
  bad "H7c-4d: pushurl の優先照会が違う（rc=${RC}）: ${OUT} / ${ERR} / log=$(cat "$STUB_LOG")"
fi
# H7c-4f: url.*.insteadOf が pushurl を別リポジトリへ書き換えるときは Git 解決後の実送信先を照会する
printf -- '- obs3-insteadof\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
GIT_SSH_COMMAND="$H7C_SSH" run_finish "$KW" knowledge-commit add --source obs --id OBS-3 --summary "要約3insteadof" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
g -C "$KW" config remote.origin.url "git@github.com:upstream/repo.git" >/dev/null 2>&1
g -C "$KW" config remote.origin.pushurl "git@github.com:upstream/repo.git" >/dev/null 2>&1
g -C "$KW" config "url.git@github.com:fork-owner/repo.git.insteadOf" "git@github.com:upstream/repo.git" >/dev/null 2>&1
: >"$STUB_LOG"
GIT_SSH_COMMAND="$H7C_SSH" GH_CONFIG_DIR="$H7C_GH_CFG" STUB_PROTECTED_REPO=upstream/repo STUB_RULESETS=false run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" \
  && awk 'index($0, "api --hostname github.com repos/fork-owner/repo/branches/develop/protection ") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG" \
  && ! awk 'index($0, "repos/upstream/repo/") { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H7c-4f: url.*.insteadOf で push 先が別リポジトリへ書き換わるときは Git 解決後の送信先を照会する"
else
  bad "H7c-4f: insteadOf 書き換え後の照会先が違う（rc=${RC}）: ${OUT} / ${ERR} / log=$(cat "$STUB_LOG")"
fi
g -C "$KW" config --unset-all remote.origin.pushurl >/dev/null 2>&1 || true
g -C "$KW" config --unset-all "url.git@github.com:fork-owner/repo.git.insteadOf" >/dev/null 2>&1 || true
g -C "$KW" config remote.origin.url "$TMP/origin.git" >/dev/null 2>&1
rm -rf "$H7C_SSH" "$H7C_GH_CFG"
# H7c-4b: origin がローカルパス等で送信先 GitHub リポジトリを特定できないときは GH_REPO が保護済みでも API を呼ばず push を試す
printf -- '- obs3-local\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-3 --summary "要約3local" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
: >"$STUB_LOG"
GH_REPO=upstream/repo STUB_CLASSIC=true STUB_RULESETS=true run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PUSH=ok" \
  && ! awk 'index($0, "api ") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H7c-4b: origin がローカルパス等で特定不能なら GH_REPO が保護済みでも保護 API を呼ばず push を試す"
else
  bad "H7c-4b: 特定不能 origin でのフォールバックが違う（rc=${RC}）: ${OUT} / ${ERR} / log=$(cat "$STUB_LOG")"
fi
# H8 用に OBS-3b コミットを 1 件積む（H8 は default branch 上に未 push の knowledge コミット 1 件を前提とする）
printf -- '- obs3b\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-3 --summary "要約3" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
# PR 経由: default branch 上の commit をブランチへ移し、push → gh pr create → local default を origin へ戻す
run_finish "$KW" knowledge-commit pr --branch chore/ace-from-pr-7 --title "knowledge: OBS-3 要約3"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && has_line "$OUT" "KNOWLEDGE_DEFAULT_RESTORE=ok" \
  && [ "$(git -C "$TMP/origin.git" rev-parse chore/ace-from-pr-7)" = "$(git -C "$KW" rev-parse HEAD)" ] \
  && [ "$(git -C "$KW" rev-parse develop)" = "$(git -C "$TMP/origin.git" rev-parse develop)" ] \
  && awk 'index($0, "pr create --base develop --title knowledge: OBS-3 要約3") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H8: pr は PR ブランチへ push して gh pr create し、ローカル default branch を origin へ戻す"
else
  bad "H8: PR 経由が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# 送信範囲: default branch が ahead（無関係な未 push コミットがある）なら push しない
g -C "$KW" checkout -q develop >/dev/null 2>&1
printf 'u\n' >"$KW/u.txt"; g -C "$KW" add u.txt >/dev/null 2>&1; g -C "$KW" commit -qm 'chore: unrelated' >/dev/null 2>&1
printf -- '- obs4\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-4 --summary "要約4" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
ORIGIN_DEV_BEFORE="$(git -C "$TMP/origin.git" rev-parse develop)"
run_finish "$KW" knowledge-commit push
if [ "$RC" -eq 2 ] && has_line "$OUT" "KNOWLEDGE_PUSH=scope-mismatch" && has_text "$ERR" "knowledge コミット単独ではありません" && has_text "$ERR" "復帰:" \
  && [ "$(git -C "$TMP/origin.git" rev-parse develop)" = "$ORIGIN_DEV_BEFORE" ]; then
  ok "H12: 送信範囲が knowledge コミット単独でなければ rc 2 で止め、無関係なコミットを一緒に送らない"
else
  bad "H12: 送信範囲の検査が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# PR 経由も同じ送信範囲ガードを通る: 無関係なコミット + knowledge コミットならブランチを作らず push しない
: >"$STUB_LOG"
run_finish "$KW" knowledge-commit pr --branch chore/ace-scope --title "knowledge: OBS-4 要約4"
if [ "$RC" -eq 2 ] && has_line "$OUT" "KNOWLEDGE_PR=scope-mismatch" && has_text "$ERR" "knowledge コミット単独ではありません" \
  && [ "$(git -C "$KW" symbolic-ref -q --short HEAD)" = "develop" ] \
  && ! git -C "$KW" rev-parse --verify --quiet refs/heads/chore/ace-scope >/dev/null \
  && ! git -C "$TMP/origin.git" rev-parse --verify --quiet refs/heads/chore/ace-scope >/dev/null \
  && ! awk 'index($0, "pr create") == 1 { f = 1 } END { exit f ? 0 : 1 }' "$STUB_LOG"; then
  ok "H16: pr も送信範囲が knowledge コミット単独でなければ rc 2 で止め、ブランチ作成・push・PR 作成をしない"
else
  bad "H16: PR 経由の送信範囲ガードが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$KW" reset -q --hard origin/develop >/dev/null 2>&1
# H12b: commit 前フックが記録外のファイルを足すと、commit はそのコミットを取り消して scope-mismatch で止まる。
# 混入したコミットはブランチに残らないので、続けて push を呼んでも送るものが無く、origin は動かない（Issue `#2494`）
H12B_HOOK="$(git -C "$KW" rev-parse --absolute-git-dir)/hooks/pre-commit"
mkdir -p "${H12B_HOOK%/*}" && printf '%s\n' '#!/bin/sh' 'git add -- leak.txt' >"$H12B_HOOK" && chmod +x "$H12B_HOOK"
printf 'secret\n' >"$KW/leak.txt"
printf -- '- obs4b\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
H12B_HEAD="$(git -C "$KW" rev-parse HEAD)"
run_finish "$KW" knowledge-commit add --source obs --id OBS-4b --summary "要約4b" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
H12B_COMMIT_RC="$RC" H12B_COMMIT_OUT="$OUT"
ORIGIN_DEV_BEFORE="$(git -C "$TMP/origin.git" rev-parse develop)"
run_finish "$KW" knowledge-commit push
if [ "$H12B_COMMIT_RC" -eq 1 ] && has_line "$H12B_COMMIT_OUT" "KNOWLEDGE_COMMIT=scope-mismatch" \
  && [ "$(git -C "$KW" rev-parse HEAD)" = "$H12B_HEAD" ] \
  && [ "$RC" -ne 0 ] && ! has_line "$OUT" "KNOWLEDGE_PUSH=ok" \
  && [ "$(git -C "$TMP/origin.git" rev-parse develop)" = "$ORIGIN_DEV_BEFORE" ] \
  && [[ $'\n'"$(git -C "$TMP/origin.git" log --format= --name-only develop)"$'\n' != *$'\n'leak.txt$'\n'* ]]; then
  ok "H12b: 記録外のパスが入ったコミットは commit が取り消すので、続けて push しても混入したコミットは origin へ届かない"
else
  bad "H12b: 混入したコミットが残るか push される（commit rc=${H12B_COMMIT_RC} push rc=${RC}）: ${H12B_COMMIT_OUT} / ${OUT} / ${ERR}"
fi
rm -f "$H12B_HOOK" "$KW/leak.txt"
run_finish "$KW" knowledge-commit discard
g -C "$KW" reset -q --hard origin/develop >/dev/null 2>&1
# probe は gh を任意依存にする（無ければ API を呼ばず unknown。既定を試して拒否時に PR 経由へ）
RC=0; OUT="$( cd "$KW" && PATH="$NOGH_BIN" bash "$FINISH" knowledge-commit probe 2>"$TMP/err" )" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_text "$OUT" "protection=unknown"; then
  ok "H13: gh が無ければ probe は rc 0・protection=unknown（止めない）"
else
  bad "H13: gh 不在の probe が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi
# pr: chore から始めた回は、別 worktree の未 push default ref・HEAD・branch・未追跡ファイルを触らない
printf 'unrelated\n' >"$KW/unrelated.txt"
g -C "$KW" add unrelated.txt >/dev/null 2>&1
g -C "$KW" commit -qm 'chore: unrelated local default' >/dev/null 2>&1
H14_DEFAULT="$(git -C "$KW" rev-parse develop)"
g -C "$KW" checkout -q -b chore/ace-restore origin/develop >/dev/null 2>&1
printf -- '- obs5\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-5 --summary "要約5" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KW" knowledge-commit commit
H14_CALLER="$(git -C "$KW" rev-parse HEAD)"
g -C "$KW" worktree add -q "$TMP/kw-dev" develop >/dev/null 2>&1 || bad "H14-0: develop を保持する worktree を作れません"
printf 'preserve\n' >"$TMP/kw-dev/keep.txt"
run_finish "$KW" knowledge-commit pr --branch chore/ace-restore --title "knowledge: OBS-5 要約5"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && has_line "$OUT" "KNOWLEDGE_DEFAULT_RESTORE=skipped" \
  && [ "$H14_DEFAULT" != "$(git -C "$KW" rev-parse origin/develop)" ] \
  && [ "$(git -C "$KW" rev-parse develop)" = "$H14_DEFAULT" ] \
  && [ "$(git -C "$KW" rev-parse HEAD)" = "$H14_CALLER" ] \
  && [ "$(git -C "$KW" symbolic-ref --short HEAD)" = "chore/ace-restore" ] \
  && [ "$(git -C "$TMP/kw-dev" rev-parse HEAD)" = "$H14_DEFAULT" ] \
  && [ "$(git -C "$TMP/kw-dev" symbolic-ref --short HEAD)" = "develop" ] \
  && [ "$(cat "$TMP/kw-dev/keep.txt")" = "preserve" ] \
  && ! has_text "$ERR" "残存: refs/heads/develop"; then
  ok "H14: chore 起動なら別 worktree の未 push default ref・HEAD・branch・未追跡ファイルを守り、PR 作成を成功とする"
else
  bad "H14: chore 起動で別 worktree の default を変更したか、PR 作成後に失敗した（rc=${RC}）: ${OUT} / ${ERR}"
fi
g -C "$KW" worktree remove --force "$TMP/kw-dev" >/dev/null 2>&1 || true
g -C "$KW" checkout -q develop >/dev/null 2>&1; g -C "$KW" reset -q --hard origin/develop >/dev/null 2>&1

# H14b: chore 起動の4経路と、default 起動の3失敗経路。ref が origin と異なる fixture で
# 復帰責務の有無を測る。gh 以外は実 Git（upstream 応答1件だけ wrapper で差し替える）。
KC_BIN="$TMP/kc-bin"
mkdir -p "$KC_BIN"
KC_REAL_GIT="$(command -v git)"
export KC_REAL_GIT
cat >"$KC_BIN/git" <<'KC_GIT'
#!/usr/bin/env bash
if [ "$*" = 'rev-parse --abbrev-ref --symbolic-full-name @{u}' ]; then
  case "${STUB_KC_UPSTREAM:-normal}" in
    normal) ;;
    mismatch)
      printf 'upstream-mismatch\n' >>"${STUB_KC_FAULT_LOG:?}"
      echo origin/fixture-mismatch; exit 0 ;;
    *) echo "stub: unknown STUB_KC_UPSTREAM" >&2; exit 97 ;;
  esac
fi
exec "${KC_REAL_GIT:?}" "$@"
KC_GIT
chmod +x "$KC_BIN/git"
run_pr_restore_case() { # <chore|default> <success|push|upstream|pr>
  local start="$1" mode="$2" label="$1-$2" fixture origin work branch
  local base before caller expected rc_expected upstream_mode=normal pr_fail=0 gh_count fault_count remote_head
  case "$start:$mode" in
    chore:success|chore:push|chore:upstream|chore:pr|default:push|default:upstream|default:pr) ;;
    *) bad "H14b: 未知の行列入力 $start:$mode"; return 1 ;;
  esac
  fixture="$TMP/kc-$label"; origin="$fixture/origin.git"; work="$fixture/work"; branch="chore/kc-$label"
  mkdir -p "$fixture" || return 1
  g clone -q --bare "$TMP/origin.git" "$origin" >/dev/null 2>&1 || return 1
  g clone -q "$origin" "$work" >/dev/null 2>&1 || return 1
  ff_git_fixture_init "$work" "Knowledge Matrix" "knowledge-matrix@example.com" >/dev/null 2>&1 || return 1
  g -C "$work" remote set-head origin develop >/dev/null 2>&1 || return 1
  base="$(git -C "$work" rev-parse origin/develop)" || return 1
  if [ "$start" = "chore" ]; then
    printf 'unrelated\n' >"$work/local.txt"
    g -C "$work" add local.txt >/dev/null 2>&1 || return 1
    g -C "$work" commit -qm 'chore: unrelated local default' >/dev/null 2>&1 || return 1
    g -C "$work" checkout -q -b "$branch" origin/develop >/dev/null 2>&1 || return 1
  fi
  printf -- '- matrix\n' >>"$work/docs/08-knowledge/OBSERVATIONS.md"
  g -C "$work" add docs/08-knowledge/OBSERVATIONS.md >/dev/null 2>&1 || return 1
  g -C "$work" commit -qm 'knowledge: matrix observation' >/dev/null 2>&1 || return 1
  before="$(git -C "$work" rev-parse develop)" || return 1
  caller="$(git -C "$work" rev-parse HEAD)" || return 1
  if [ "$before" = "$base" ] || [ "$(git -C "$work" rev-list --count origin/develop..HEAD)" != 1 ]; then
    bad "H14b/$label: origin と異なる default ref・送信1コミットの fixture が成立していません"
    return 1
  fi
  expected="$before"; [ "$start" != "default" ] || expected="$base"
  rc_expected=2
  case "$mode" in
    success) rc_expected=0 ;;
    push)
      printf '#!/usr/bin/env bash\necho KC_PR_PUSH_REJECT >&2\nexit 1\n' >"$origin/hooks/pre-receive"
      chmod +x "$origin/hooks/pre-receive" ;;
    upstream) upstream_mode=mismatch ;;
    pr) pr_fail=1 ;;
  esac
  : >"$STUB_LOG"; : >"$fixture/fault.log"
  RC=0
  OUT="$(cd "$work" && PATH="$KC_BIN:$BIN:$PATH" STUB_KC_UPSTREAM="$upstream_mode" \
    STUB_KC_FAULT_LOG="$fixture/fault.log" STUB_PR_CREATE_FAIL="$pr_fail" \
    bash "$FINISH" knowledge-commit pr --branch "$branch" --title "knowledge: matrix" 2>"$TMP/err")" || RC=$?
  ERR="$(cat "$TMP/err")"
  gh_count="$(awk 'index($0, "pr create ") == 1 { n++ } END { print n+0 }' "$STUB_LOG")"
  fault_count="$(awk '$0 == "upstream-mismatch" { n++ } END { print n+0 }' "$fixture/fault.log")"
  remote_head="$(git -C "$origin" rev-parse --verify --quiet "refs/heads/$branch")" || remote_head=""
  if [ "$RC" -ne "$rc_expected" ] \
    || [ "$(git -C "$work" rev-parse develop)" != "$expected" ] \
    || [ "$(git -C "$origin" rev-parse develop)" != "$base" ] \
    || [ "$(git -C "$work" rev-parse HEAD)" != "$caller" ] \
    || [ "$(git -C "$work" symbolic-ref --short HEAD)" != "$branch" ]; then
    bad "H14b/$label: default 復帰責務か PR branch/HEAD を破った（rc=${RC}）: ${OUT} / ${ERR}"
    return 0
  fi
  case "$mode" in
    success)
      if [ "$gh_count" -eq 1 ] && [ "$fault_count" -eq 0 ] && [ "$remote_head" = "$caller" ] \
        && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
        && has_line "$OUT" "KNOWLEDGE_DEFAULT_RESTORE=skipped"; then
        ok "H14b/$label: PR 作成成功時も未 push default ref を保持する"
      else bad "H14b/$label: 成功経路に到達していません: ${OUT} / ${ERR}"; fi ;;
    push)
      if [ "$gh_count" -eq 0 ] && [ "$fault_count" -eq 0 ] && [ -z "$remote_head" ] \
        && has_text "$ERR" "KC_PR_PUSH_REJECT" && has_text "$ERR" "PR 経由ブランチの push に失敗"; then
        ok "H14b/$label: push 失敗を維持し、開始 branch に応じて default ref を扱う"
      else bad "H14b/$label: push 失敗経路に到達していません: ${OUT} / ${ERR}"; fi ;;
    upstream)
      if [ "$gh_count" -eq 0 ] && [ "$fault_count" -eq 1 ] && [ "$remote_head" = "$caller" ] \
        && has_text "$ERR" "upstream が想定と異なります" && has_text "$ERR" "origin/fixture-mismatch"; then
        ok "H14b/$label: upstream 不一致を維持し、開始 branch に応じて default ref を扱う"
      else bad "H14b/$label: upstream 不一致経路に到達していません: ${OUT} / ${ERR}"; fi ;;
    pr)
      if [ "$gh_count" -eq 1 ] && [ "$fault_count" -eq 0 ] && [ "$remote_head" = "$caller" ] \
        && has_text "$ERR" "stub: PR create failure" && has_text "$ERR" "PR 作成に失敗"; then
        ok "H14b/$label: PR 作成失敗を維持し、開始 branch に応じて default ref を扱う"
      else bad "H14b/$label: PR 作成失敗経路に到達していません: ${OUT} / ${ERR}"; fi ;;
  esac
}
KC_MATRIX_COUNT=0
for _kc_case in chore:success chore:push chore:upstream chore:pr default:push default:upstream default:pr; do
  KC_MATRIX_COUNT=$((KC_MATRIX_COUNT + 1))
  if ! run_pr_restore_case "${_kc_case%:*}" "${_kc_case#*:}"; then
    bad "H14b/${_kc_case}: fixture または stub の構築が失敗しました（skip にしない）"
  fi
done
if [ "$KC_MATRIX_COUNT" -eq 7 ]; then
  ok "H14b: 復帰責務の実 Git 行列7件をすべて実行した"
else
  bad "H14b: 復帰責務の実 Git 行列が空か欠落しています（${KC_MATRIX_COUNT}件）"
fi

# H14c: default 開始の復帰操作そのものが失敗した回。実 Git の ref lock で branch -f だけを
# 止め、PR 作成後の非 0 と残存知見・復帰案内を確認する（H14b の7件行列とは独立）。
H14C_BASE="$(git -C "$KW" rev-parse origin/develop)"
printf -- '- restore-failure\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-50 --summary "復帰失敗" -- docs/08-knowledge/OBSERVATIONS.md
H14C_ADD_RC="$RC"
run_finish "$KW" knowledge-commit commit
H14C_COMMIT_RC="$RC"
H14C_HEAD="$(git -C "$KW" rev-parse HEAD)"
H14C_LOCK="$(git -C "$KW" rev-parse --absolute-git-dir)/refs/heads/develop.lock"
if [ "$H14C_ADD_RC" -eq 0 ] && [ "$H14C_COMMIT_RC" -eq 0 ] \
  && [ "$H14C_HEAD" != "$H14C_BASE" ] && [ "$(git -C "$KW" symbolic-ref --short HEAD)" = "develop" ] \
  && printf 'fixture-lock\n' >"$H14C_LOCK"; then
  : >"$STUB_LOG"
  run_finish "$KW" knowledge-commit pr --branch chore/ace-restore-failed --title "knowledge: OBS-50 復帰失敗"
  if [ "$RC" -eq 1 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
    && has_line "$OUT" "KNOWLEDGE_DEFAULT_RESTORE=failed" \
    && has_text "$ERR" "refs/heads/develop.lock" \
    && has_text "$ERR" "残存: refs/heads/develop = ${H14C_HEAD}" && has_text "$ERR" "復帰:" \
    && [ "$(git -C "$KW" rev-parse develop)" = "$H14C_HEAD" ] \
    && [ "$(git -C "$KW" rev-parse chore/ace-restore-failed)" = "$H14C_HEAD" ] \
    && [ "$(git -C "$KW" rev-parse HEAD)" = "$H14C_HEAD" ] \
    && [ "$(git -C "$KW" symbolic-ref --short HEAD)" = "chore/ace-restore-failed" ] \
    && [ "$(git -C "$TMP/origin.git" rev-parse chore/ace-restore-failed)" = "$H14C_HEAD" ] \
    && [ "$(git -C "$TMP/origin.git" rev-parse develop)" = "$H14C_BASE" ] \
    && [ "$(cat "$H14C_LOCK")" = "fixture-lock" ] \
    && [ "$(awk 'index($0, "pr create ") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 1 ]; then
    ok "H14c: default の復帰操作が失敗すれば、PR 作成済みでも rc 1・failed・残存 ref・復帰案内を出して知見を保持する"
  else
    bad "H14c: PR 作成後の default 復帰失敗を握り潰したか、知見を失った（rc=${RC}）: ${OUT} / ${ERR}"
  fi
else
  bad "H14c: default 開始の知見1件と ref lock の fixture を構築できません（skip にしない）"
fi
rm -f "$H14C_LOCK"
g -C "$KW" checkout -q develop >/dev/null 2>&1
g -C "$KW" reset -q --hard origin/develop >/dev/null 2>&1

# H14d: knowledge-commit pr の push 省略（Issue `#3207`）
# 既にリモート origin/<branch> の SHA が HEAD と一致するなら git push を実行せず
# （pre-push フックを起動しない）upstream だけ origin/<branch> に揃えて PR 作成へ進む。
# リモート不在・SHA 不一致・push 先乖離・ls-remote 失敗/出力不正時は一致とみなさず従来どおり push する。
H14D_BIN="$TMP/h14d-bin"
mkdir -p "$H14D_BIN"
cat >"$H14D_BIN/git" <<'H14D_GIT'
#!/usr/bin/env bash
case "${1:-}" in
  push)
    if [ -n "${STUB_H14D_PUSH_LOG:-}" ]; then
      printf '%s\n' "$*" >>"$STUB_H14D_PUSH_LOG"
    fi ;;
  ls-remote)
    case "${STUB_H14D_LS_REMOTE:-normal}" in
      normal) ;;
      fail-secret)
        printf 'fatal: remote error https://u:s3cr3t-pass@example.invalid/repo?token=tok123\nAuthorization: Bearer secret-hdr\n' >&2
        exit 128 ;;
      malformed-sha)
        printf 'not-a-valid-sha\trefs/heads/%s\n' "${STUB_H14D_BRANCH:?}"
        exit 0 ;;
      malformed-notab)
        printf '%s refs/heads/%s\n' "${STUB_H14D_SHA:?}" "${STUB_H14D_BRANCH:?}"
        exit 0 ;;
      malformed-mixed)
        printf '%s\trefs/heads/%s\nGARBAGE LINE\n' "${STUB_H14D_SHA:?}" "${STUB_H14D_BRANCH:?}"
        exit 0 ;;
      malformed-ref)
        printf '%s\trefs/heads/%s\n%s\trefs/heads/invalid ref name\n' "${STUB_H14D_SHA:?}" "${STUB_H14D_BRANCH:?}" "${STUB_H14D_SHA:?}"
        exit 0 ;;
      suffix-other)
        printf '%s\trefs/heads/mirror/refs/heads/%s\n' "${STUB_H14D_SHA:?}" "${STUB_H14D_BRANCH:?}"
        exit 0 ;;
      *) echo "stub: unknown STUB_H14D_LS_REMOTE" >&2; exit 97 ;;
    esac ;;
  fetch)
    if [ "${STUB_H14D_FAIL_BRANCH_FETCH:-0}" = "1" ] && [[ "$*" == *"refs/heads/${STUB_H14D_BRANCH:-__none__}:refs/remotes/origin/${STUB_H14D_BRANCH:-__none__}"* ]]; then
      printf 'fatal: stub branch fetch failure\nAuthorization: Bearer fetch-secret-hdr\n' >&2
      exit 128
    fi ;;
esac
exec "${KC_REAL_GIT:?}" "$@"
H14D_GIT
chmod +x "$H14D_BIN/git"

h14d_setup_fixture() { # <name> <branch>
  local name="$1" branch="$2" dir="$TMP/h14d-$1"
  mkdir -p "$dir" || return 1
  g clone -q --bare "$TMP/origin.git" "$dir/origin.git" >/dev/null 2>&1 || return 1
  g clone -q "$dir/origin.git" "$dir/work" >/dev/null 2>&1 || return 1
  ff_git_fixture_init "$dir/work" "Knowledge H14d" "knowledge-h14d@example.com" >/dev/null 2>&1 || return 1
  g -C "$dir/work" remote set-head origin develop >/dev/null 2>&1 || return 1
  g -C "$dir/work" checkout -q -b "$branch" origin/develop >/dev/null 2>&1 || return 1
  printf -- '- h14d-%s\n' "$name" >>"$dir/work/docs/08-knowledge/OBSERVATIONS.md"
  g -C "$dir/work" add docs/08-knowledge/OBSERVATIONS.md >/dev/null 2>&1 || return 1
  g -C "$dir/work" commit -qm "knowledge: h14d ${name}" >/dev/null 2>&1 || return 1
}

h14d_install_prepush_hook() { # <work> <log> <exit_rc>
  local work="$1" log="$2" hook_rc="$3" hook
  hook="$(git -C "$work" rev-parse --absolute-git-dir)/hooks/pre-push"
  mkdir -p "${hook%/*}"
  printf '#!/usr/bin/env bash\necho PRE_PUSH_FIRED >> %q\nexit %s\n' "$log" "$hook_rc" >"$hook"
  chmod +x "$hook"
}

h14d_push_count() { # <log>
  if [ -f "$1" ]; then awk 'END { print NR + 0 }' "$1"; else echo 0; fi
}

# H14d-1a: push -u 済み（SHA 一致）→ git push 0 回・pre-push 不発・upstream 維持・PR 作成
h14d_setup_fixture "1a" "chore/h14d-1a"
g -C "$TMP/h14d-1a/work" push -qu origin HEAD >/dev/null 2>&1
h14d_install_prepush_hook "$TMP/h14d-1a/work" "$TMP/h14d-1a/prepush.log" 1
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-1a/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-1a/push.log" \
  bash "$FINISH" knowledge-commit pr --branch chore/h14d-1a --title "knowledge: H14d-1a" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && ! has_text "$OUT" "push を省略" && has_text "$ERR" "push を省略" \
  && [ "$(h14d_push_count "$TMP/h14d-1a/push.log")" -eq 0 ] \
  && [ ! -e "$TMP/h14d-1a/prepush.log" ] \
  && [ "$(git -C "$TMP/h14d-1a/work" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)" = "origin/chore/h14d-1a" ] \
  && [ "$(awk 'index($0, "pr create ") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 1 ]; then
  ok "H14d-1a: push -u 済み（SHA 一致）の pr は git push を 0 回で省略し pre-push を起動せず PR を作成する"
else
  bad "H14d-1a: push 済み SHA 一致の pr が期待と違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-1b: -u なし push 済み＋ローカル追跡 ref 欠落（SHA 一致）→ git push 0 回・fetch 補完で upstream 設定・PR 作成
h14d_setup_fixture "1b" "chore/h14d-1b"
g -C "$TMP/h14d-1b/work" push -q origin HEAD:refs/heads/chore/h14d-1b >/dev/null 2>&1
g -C "$TMP/h14d-1b/work" update-ref -d refs/remotes/origin/chore/h14d-1b >/dev/null 2>&1 || true
h14d_install_prepush_hook "$TMP/h14d-1b/work" "$TMP/h14d-1b/prepush.log" 1
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-1b/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-1b/push.log" \
  bash "$FINISH" knowledge-commit pr --branch chore/h14d-1b --title "knowledge: H14d-1b" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && [ "$(h14d_push_count "$TMP/h14d-1b/push.log")" -eq 0 ] \
  && [ ! -e "$TMP/h14d-1b/prepush.log" ] \
  && [ "$(git -C "$TMP/h14d-1b/work" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)" = "origin/chore/h14d-1b" ] \
  && [ "$(git -C "$TMP/h14d-1b/work" rev-parse refs/remotes/origin/chore/h14d-1b)" = "$(git -C "$TMP/h14d-1b/work" rev-parse HEAD)" ] \
  && [ "$(awk 'index($0, "pr create ") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 1 ]; then
  ok "H14d-1b: 追跡 ref 不在でもリモート SHA 一致なら push を省略し upstream を origin/<branch> に設定する"
else
  bad "H14d-1b: 追跡 ref 不在時の push 省略が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-1c: default 開始でリモートに既に同 SHA の <branch> がある → git push 0 回・upstream 設定・default 復帰
mkdir -p "$TMP/h14d-1c"
g clone -q --bare "$TMP/origin.git" "$TMP/h14d-1c/origin.git" >/dev/null 2>&1
g clone -q "$TMP/h14d-1c/origin.git" "$TMP/h14d-1c/work" >/dev/null 2>&1
ff_git_fixture_init "$TMP/h14d-1c/work" "Knowledge H14d" "knowledge-h14d@example.com" >/dev/null 2>&1
g -C "$TMP/h14d-1c/work" remote set-head origin develop >/dev/null 2>&1
printf -- '- h14d-1c\n' >>"$TMP/h14d-1c/work/docs/08-knowledge/OBSERVATIONS.md"
g -C "$TMP/h14d-1c/work" add docs/08-knowledge/OBSERVATIONS.md >/dev/null 2>&1
g -C "$TMP/h14d-1c/work" commit -qm "knowledge: h14d 1c" >/dev/null 2>&1
g -C "$TMP/h14d-1c/work" push -q origin HEAD:refs/heads/chore/h14d-1c >/dev/null 2>&1
h14d_install_prepush_hook "$TMP/h14d-1c/work" "$TMP/h14d-1c/prepush.log" 1
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-1c/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-1c/push.log" \
  bash "$FINISH" knowledge-commit pr --branch chore/h14d-1c --title "knowledge: H14d-1c" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && has_line "$OUT" "KNOWLEDGE_DEFAULT_RESTORE=ok" \
  && [ "$(h14d_push_count "$TMP/h14d-1c/push.log")" -eq 0 ] \
  && [ ! -e "$TMP/h14d-1c/prepush.log" ] \
  && [ "$(git -C "$TMP/h14d-1c/work" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)" = "origin/chore/h14d-1c" ] \
  && [ "$(git -C "$TMP/h14d-1c/work" rev-parse develop)" = "$(git -C "$TMP/h14d-1c/origin.git" rev-parse develop)" ]; then
  ok "H14d-1c: default 開始でリモート同 SHA 済みでも push を省略し upstream 設定と default 復帰を完了する"
else
  bad "H14d-1c: default 開始の push 省略が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-2a: リモートにブランチが無い → 従来どおり git push -u origin HEAD（1 回・pre-push 起動）
h14d_setup_fixture "2a" "chore/h14d-2a"
h14d_install_prepush_hook "$TMP/h14d-2a/work" "$TMP/h14d-2a/prepush.log" 0
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-2a/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-2a/push.log" \
  bash "$FINISH" knowledge-commit pr --branch chore/h14d-2a --title "knowledge: H14d-2a" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && [ "$(h14d_push_count "$TMP/h14d-2a/push.log")" -eq 1 ] \
  && [ "$(cat "$TMP/h14d-2a/push.log")" = "push -u origin HEAD" ] \
  && [ -f "$TMP/h14d-2a/prepush.log" ] \
  && [ "$(awk '$0 == "PRE_PUSH_FIRED" { n++ } END { print n+0 }' "$TMP/h14d-2a/prepush.log")" -eq 1 ] \
  && [ "$(git -C "$TMP/h14d-2a/origin.git" rev-parse refs/heads/chore/h14d-2a)" = "$(git -C "$TMP/h14d-2a/work" rev-parse HEAD)" ] \
  && [ "$(git -C "$TMP/h14d-2a/work" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)" = "origin/chore/h14d-2a" ]; then
  ok "H14d-2a: リモートにブランチが無いときは従来どおり git push -u origin HEAD を 1 回実行する"
else
  bad "H14d-2a: リモート不在時の push 経路が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-2b: リモートの SHA が HEAD と異なる → 従来どおり git push -u origin HEAD で更新する
h14d_setup_fixture "2b" "chore/h14d-2b"
g -C "$TMP/h14d-2b/work" push -q origin origin/develop:refs/heads/chore/h14d-2b >/dev/null 2>&1
H14D_2B_OLD_REMOTE="$(git -C "$TMP/h14d-2b/origin.git" rev-parse refs/heads/chore/h14d-2b)"
H14D_2B_HEAD="$(git -C "$TMP/h14d-2b/work" rev-parse HEAD)"
h14d_install_prepush_hook "$TMP/h14d-2b/work" "$TMP/h14d-2b/prepush.log" 0
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-2b/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-2b/push.log" \
  bash "$FINISH" knowledge-commit pr --branch chore/h14d-2b --title "knowledge: H14d-2b" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && [ "$H14D_2B_OLD_REMOTE" != "$H14D_2B_HEAD" ] \
  && [ "$(h14d_push_count "$TMP/h14d-2b/push.log")" -eq 1 ] \
  && [ "$(cat "$TMP/h14d-2b/push.log")" = "push -u origin HEAD" ] \
  && [ -f "$TMP/h14d-2b/prepush.log" ] \
  && [ "$(awk '$0 == "PRE_PUSH_FIRED" { n++ } END { print n+0 }' "$TMP/h14d-2b/prepush.log")" -eq 1 ] \
  && [ "$(git -C "$TMP/h14d-2b/origin.git" rev-parse refs/heads/chore/h14d-2b)" = "$H14D_2B_HEAD" ]; then
  ok "H14d-2b: リモートの SHA が HEAD と異なるときは従来どおり git push -u origin HEAD を 1 回実行する"
else
  bad "H14d-2b: リモート SHA 不一致時の push 経路が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-2c: remote.origin.pushurl で push 先が fetch 先と異なる → fetch 先に同 SHA があっても push を省略しない
h14d_setup_fixture "2c" "chore/h14d-2c"
g clone -q --bare "$TMP/origin.git" "$TMP/h14d-2c/push-dest.git" >/dev/null 2>&1
g -C "$TMP/h14d-2c/work" push -qu origin HEAD >/dev/null 2>&1
g -C "$TMP/h14d-2c/work" remote set-url --push origin "$TMP/h14d-2c/push-dest.git" >/dev/null 2>&1
h14d_install_prepush_hook "$TMP/h14d-2c/work" "$TMP/h14d-2c/prepush.log" 0
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-2c/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-2c/push.log" \
  bash "$FINISH" knowledge-commit pr --branch chore/h14d-2c --title "knowledge: H14d-2c" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && [ "$(h14d_push_count "$TMP/h14d-2c/push.log")" -eq 1 ] \
  && [ "$(cat "$TMP/h14d-2c/push.log")" = "push -u origin HEAD" ] \
  && [ "$(git -C "$TMP/h14d-2c/push-dest.git" rev-parse refs/heads/chore/h14d-2c)" = "$(git -C "$TMP/h14d-2c/work" rev-parse HEAD)" ]; then
  ok "H14d-2c: pushurl で実効 push 先が fetch 先と異なるときは fetch 先の同 SHA で push を省略せず push 先へ送る"
else
  bad "H14d-2c: pushurl 乖離時のフォールバックが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-3a: git ls-remote が失敗 → push 済みでも一致とみなさず push し、認証情報を漏らさず照合失敗を stderr へ出力する
h14d_setup_fixture "3a" "chore/h14d-3a"
g -C "$TMP/h14d-3a/work" push -qu origin HEAD >/dev/null 2>&1
h14d_install_prepush_hook "$TMP/h14d-3a/work" "$TMP/h14d-3a/prepush.log" 0
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-3a/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-3a/push.log" \
  STUB_H14D_LS_REMOTE=fail-secret bash "$FINISH" knowledge-commit pr --branch chore/h14d-3a --title "knowledge: H14d-3a" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
  && ! has_text "$OUT" "git ls-remote" \
  && [ "$(h14d_push_count "$TMP/h14d-3a/push.log")" -eq 1 ] \
  && [ "$(cat "$TMP/h14d-3a/push.log")" = "push -u origin HEAD" ] \
  && [ -f "$TMP/h14d-3a/prepush.log" ] \
  && [ "$(awk '$0 == "PRE_PUSH_FIRED" { n++ } END { print n+0 }' "$TMP/h14d-3a/prepush.log")" -eq 1 ] \
  && has_text "$ERR" "git ls-remote" && has_text "$ERR" "rc=128" \
  && ! has_text "$ERR" "s3cr3t-pass" && ! has_text "$ERR" "tok123" && ! has_text "$ERR" "secret-hdr"; then
  ok "H14d-3a: git ls-remote 失敗時は一致とみなさず従来どおり push し、認証情報を漏らさず照合失敗を stderr へ出力する"
else
  bad "H14d-3a: ls-remote 失敗時のフォールバックが違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-3b: git ls-remote が rc 0 でも出力不正（不正 SHA / 非タブ / 一致行+破損行混在 / 不正 ref 名混在）は警告付きで push、末尾一致別 ref は無警告で push
for _h14d_mode in malformed-sha malformed-notab malformed-mixed malformed-ref suffix-other; do
  h14d_setup_fixture "3b-${_h14d_mode}" "chore/h14d-3b-${_h14d_mode}"
  H14D_3B_SHA="$(git -C "$TMP/h14d-3b-${_h14d_mode}/work" rev-parse HEAD)"
  h14d_install_prepush_hook "$TMP/h14d-3b-${_h14d_mode}/work" "$TMP/h14d-3b-${_h14d_mode}/prepush.log" 0
  : >"$STUB_LOG"
  RC=0
  OUT="$(cd "$TMP/h14d-3b-${_h14d_mode}/work" && PATH="$H14D_BIN:$BIN:$PATH" \
    STUB_H14D_PUSH_LOG="$TMP/h14d-3b-${_h14d_mode}/push.log" STUB_H14D_LS_REMOTE="${_h14d_mode}" \
    STUB_H14D_BRANCH="chore/h14d-3b-${_h14d_mode}" STUB_H14D_SHA="$H14D_3B_SHA" \
    bash "$FINISH" knowledge-commit pr --branch "chore/h14d-3b-${_h14d_mode}" --title "knowledge: H14d-3b-${_h14d_mode}" 2>"$TMP/err")" || RC=$?
  ERR="$(cat "$TMP/err")"
  if [ "$_h14d_mode" = "suffix-other" ]; then
    if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
      && [ "$(h14d_push_count "$TMP/h14d-3b-${_h14d_mode}/push.log")" -eq 1 ] \
      && ! has_text "$ERR" "解釈できません"; then
      ok "H14d-3b/${_h14d_mode}: 末尾のみ一致する別 ref は対象不在として無警告で従来どおり push する"
    else
      bad "H14d-3b/${_h14d_mode}: 末尾一致別 ref の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
    fi
  else
    if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PR=https://github.com/owner/repo/pull/99" \
      && [ "$(h14d_push_count "$TMP/h14d-3b-${_h14d_mode}/push.log")" -eq 1 ] \
      && has_text "$ERR" "git ls-remote" && has_text "$ERR" "解釈できません"; then
      ok "H14d-3b/${_h14d_mode}: ls-remote の不正出力は一致とみなさず警告を出して従来どおり push する"
    else
      bad "H14d-3b/${_h14d_mode}: ls-remote 不正出力の扱いが違う（rc=${RC}）: ${OUT} / ${ERR}"
    fi
  fi
done

# H14d-3c: push 省略経路の追跡 ref fetch が失敗 → git push 0 回・rc 2・引用付き復旧案内・default 復帰
mkdir -p "$TMP/h14d-3c"
g clone -q --bare "$TMP/origin.git" "$TMP/h14d-3c/origin.git" >/dev/null 2>&1
g clone -q "$TMP/h14d-3c/origin.git" "$TMP/h14d-3c/work" >/dev/null 2>&1
ff_git_fixture_init "$TMP/h14d-3c/work" "Knowledge H14d" "knowledge-h14d@example.com" >/dev/null 2>&1
g -C "$TMP/h14d-3c/work" remote set-head origin develop >/dev/null 2>&1
printf -- '- h14d-3c\n' >>"$TMP/h14d-3c/work/docs/08-knowledge/OBSERVATIONS.md"
g -C "$TMP/h14d-3c/work" add docs/08-knowledge/OBSERVATIONS.md >/dev/null 2>&1
g -C "$TMP/h14d-3c/work" commit -qm "knowledge: h14d 3c" >/dev/null 2>&1
g -C "$TMP/h14d-3c/work" push -q origin "HEAD:refs/heads/chore/h14d(3c)" >/dev/null 2>&1
g -C "$TMP/h14d-3c/work" update-ref -d "refs/remotes/origin/chore/h14d(3c)" >/dev/null 2>&1 || true
h14d_install_prepush_hook "$TMP/h14d-3c/work" "$TMP/h14d-3c/prepush.log" 1
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-3c/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-3c/push.log" \
  STUB_H14D_FAIL_BRANCH_FETCH=1 STUB_H14D_BRANCH="chore/h14d(3c)" \
  bash "$FINISH" knowledge-commit pr --branch "chore/h14d(3c)" --title "knowledge: H14d-3c" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 2 ] && [ "$(h14d_push_count "$TMP/h14d-3c/push.log")" -eq 0 ] && [ ! -e "$TMP/h14d-3c/prepush.log" ] \
  && has_text "$ERR" "git fetch" && has_text "$ERR" "rc=128" \
  && ! has_text "$ERR" "fetch-secret-hdr" \
  && has_text "$ERR" "push 省略後の upstream 設定に失敗しました" \
  && has_text "$ERR" "'+refs/heads/chore/h14d(3c):refs/remotes/origin/chore/h14d(3c)'" \
  && has_text "$ERR" "remote.origin.fetch" \
  && [ "$(git -C "$TMP/h14d-3c/work" rev-parse develop)" = "$(git -C "$TMP/h14d-3c/origin.git" rev-parse develop)" ] \
  && [ "$(awk 'index($0, "pr create ") == 1 { n++ } END { print n+0 }' "$STUB_LOG")" -eq 0 ]; then
  ok "H14d-3c: push 省略後の追跡 ref 補完が失敗すれば push せず rc 2・引用付き案内を出して default を復帰する"
else
  bad "H14d-3c: push 省略時の upstream 設定失敗処理が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# H14d-3d: push 省略後の upstream 設定失敗と default 復帰失敗（develop.lock）が重なると rc 1 + KNOWLEDGE_DEFAULT_RESTORE=failed
mkdir -p "$TMP/h14d-3d"
g clone -q --bare "$TMP/origin.git" "$TMP/h14d-3d/origin.git" >/dev/null 2>&1
g clone -q "$TMP/h14d-3d/origin.git" "$TMP/h14d-3d/work" >/dev/null 2>&1
ff_git_fixture_init "$TMP/h14d-3d/work" "Knowledge H14d" "knowledge-h14d@example.com" >/dev/null 2>&1
g -C "$TMP/h14d-3d/work" remote set-head origin develop >/dev/null 2>&1
printf -- '- h14d-3d\n' >>"$TMP/h14d-3d/work/docs/08-knowledge/OBSERVATIONS.md"
g -C "$TMP/h14d-3d/work" add docs/08-knowledge/OBSERVATIONS.md >/dev/null 2>&1
g -C "$TMP/h14d-3d/work" commit -qm "knowledge: h14d 3d" >/dev/null 2>&1
g -C "$TMP/h14d-3d/work" push -q origin HEAD:refs/heads/chore/h14d-3d >/dev/null 2>&1
g -C "$TMP/h14d-3d/work" update-ref -d refs/remotes/origin/chore/h14d-3d >/dev/null 2>&1 || true
h14d_install_prepush_hook "$TMP/h14d-3d/work" "$TMP/h14d-3d/prepush.log" 1
H14D_3D_LOCK="$(git -C "$TMP/h14d-3d/work" rev-parse --absolute-git-dir)/refs/heads/develop.lock"
printf 'fixture-lock\n' >"$H14D_3D_LOCK"
: >"$STUB_LOG"
RC=0
OUT="$(cd "$TMP/h14d-3d/work" && PATH="$H14D_BIN:$BIN:$PATH" STUB_H14D_PUSH_LOG="$TMP/h14d-3d/push.log" \
  STUB_H14D_FAIL_BRANCH_FETCH=1 STUB_H14D_BRANCH="chore/h14d-3d" \
  bash "$FINISH" knowledge-commit pr --branch chore/h14d-3d --title "knowledge: H14d-3d" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
rm -f "$H14D_3D_LOCK"
if [ "$RC" -eq 1 ] && has_line "$OUT" "KNOWLEDGE_DEFAULT_RESTORE=failed" \
  && [ "$(h14d_push_count "$TMP/h14d-3d/push.log")" -eq 0 ] \
  && has_text "$ERR" "残存: refs/heads/develop ="; then
  ok "H14d-3d: push 省略後の upstream 失敗と default 復帰失敗が重なれば rc 1・KNOWLEDGE_DEFAULT_RESTORE=failed を返す"
else
  bad "H14d-3d: upstream 失敗＋default 復帰失敗の契約が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

# add --claim: claim の検証が赤なら保留にも index にも残さない（検証は登録より前）
mkdir -p "$KW/.version-claims"
cp "$ROOT/scripts/update-version-claim.sh" "$TMP/uvc.bak"; cp "$ROOT/scripts/check-version-claims.sh" "$TMP/cvc.bak"
printf '#!/usr/bin/env bash\nd=""; while [ $# -gt 0 ]; do case "$1" in --document) d="$2"; shift 2 ;; *) shift ;; esac; done\nmkdir -p "$(dirname ".version-claims/$d.claim")"; printf "stub\\n" >".version-claims/$d.claim"\n' >"$ROOT/scripts/update-version-claim.sh"
printf '#!/usr/bin/env bash\necho "stub: claim reject" >&2; exit 1\n' >"$ROOT/scripts/check-version-claims.sh"
chmod +x "$ROOT/scripts/update-version-claim.sh" "$ROOT/scripts/check-version-claims.sh"
printf -- '- obs6\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --claim docs/08-knowledge/OBSERVATIONS.md --source obs --id OBS-6 --summary "要約6" -- docs/08-knowledge/OBSERVATIONS.md
ADD_RC="$RC"
run_finish "$KW" knowledge-commit status
if [ "$ADD_RC" -eq 1 ] && has_line "$OUT" "KNOWLEDGE_PENDING=0" && [ -z "$(git -C "$KW" diff --cached --name-only)" ]; then
  ok "H15: claim の検証が赤なら add は rc 1 で止まり、保留も index も変更しない（検証は登録より前）"
else
  bad "H15: 検証が赤でも保留 / index が変わっている（add rc=${ADD_RC}）: ${OUT} / staged=$(git -C "$KW" diff --cached --name-only | tr '\n' ' ')"
fi
# add --claim: stage するのは文書・claim・`--` 以降の明示 pathspec だけ（オプションの値を path と取り違えない）
# 同じ回で、生成（update-version-claim.sh）と検証（check-version-claims.sh）へ同じ --root が渡ることも見る
# （Issue `#2818`。生成側だけ cwd の repo で決めると、別の checkout の文書を見たまま検証だけが赤になる）
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >"%s"\nd=""; while [ $# -gt 0 ]; do case "$1" in --document) d="$2"; shift 2 ;; *) shift ;; esac; done\nmkdir -p "$(dirname ".version-claims/$d.claim")"; printf "stub\\n" >".version-claims/$d.claim"\n' "$TMP/uvc-args" >"$ROOT/scripts/update-version-claim.sh"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >"%s"\nexit 0\n' "$TMP/cvc-args" >"$ROOT/scripts/check-version-claims.sh"
rm -f "$TMP/uvc-args" "$TMP/cvc-args"
printf 'stray\n' >"$KW/docs/stray.txt"
run_finish "$KW" knowledge-commit add --claim docs/08-knowledge/OBSERVATIONS.md --source obs --id OBS-7 --summary "要約7" --category docs -- docs/08-knowledge/OBSERVATIONS.md
STAGED="$(git -C "$KW" diff --cached --name-only | sort | tr '\n' ' ')"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PENDING=1" \
  && [ "$STAGED" = ".version-claims/docs/08-knowledge/OBSERVATIONS.md.claim docs/08-knowledge/OBSERVATIONS.md " ]; then
  ok "H17: add --claim は文書・claim・明示 pathspec だけを stage する（--category docs の値で docs/ を stage しない）"
else
  bad "H17: stage の範囲が違う（rc=${RC}）: staged=${STAGED} / ${OUT} / ${ERR}"
fi
H17_ROOT="$(cd "$KW" && pwd -P)"
H17_UVC_ROOT="$(awk 'prev == "--root" { print; exit } { prev = $0 }' "$TMP/uvc-args" 2>/dev/null || true)"
H17_CVC_ROOT="$(awk 'prev == "--root" { print; exit } { prev = $0 }' "$TMP/cvc-args" 2>/dev/null || true)"
if [ -n "$H17_UVC_ROOT" ] && [ "$H17_UVC_ROOT" = "$H17_CVC_ROOT" ] && [ "$(cd "$H17_UVC_ROOT" 2>/dev/null && pwd -P)" = "$H17_ROOT" ]; then
  ok "H17b: add --claim は claim の生成と検証へ同じ --root（作業中の repo の最上位）を渡す"
else
  bad "H17b: 生成と検証へ渡す --root が揃っていない（生成=${H17_UVC_ROOT:-なし} 検証=${H17_CVC_ROOT:-なし} 期待=${H17_ROOT}）"
fi
run_finish "$KW" knowledge-commit discard
git -C "$KW" reset -q >/dev/null 2>&1; rm -f "$KW/docs/stray.txt"
cp "$TMP/uvc.bak" "$ROOT/scripts/update-version-claim.sh"; cp "$TMP/cvc.bak" "$ROOT/scripts/check-version-claims.sh"
rm -rf "$KW/.version-claims"; g -C "$KW" checkout -q -- docs >/dev/null 2>&1
# add の鮮度: ローカル default branch が origin より遅れていれば、stage・保留・claim の前に復帰手段つきで止める
KO="$TMP/ko"
g clone -q "$TMP/origin.git" "$KO" >/dev/null 2>&1 \
  && printf 'advance\n' >"$KO/advance.txt" && g -C "$KO" add advance.txt >/dev/null 2>&1 \
  && g -C "$KO" commit -qm 'chore: advance origin' >/dev/null 2>&1 && g -C "$KO" push -q origin develop >/dev/null 2>&1 \
  || bad "H18-0: origin を先へ進める fixture を作れません"
printf -- '- obs8\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-8 --summary "要約8" -- docs/08-knowledge/OBSERVATIONS.md
ADD_RC="$RC"; ADD_ERR="$ERR"
run_finish "$KW" knowledge-commit status
if [ "$ADD_RC" -eq 1 ] && has_text "$ADD_ERR" "origin/develop より 1 コミット遅れている" && has_text "$ADD_ERR" "git rebase --autostash origin/develop" \
  && has_line "$OUT" "KNOWLEDGE_PENDING=0" && [ -z "$(git -C "$KW" diff --cached --name-only)" ]; then
  ok "H18: add は先頭で fetch と祖先確認を行い、default branch が遅れていれば stage も保留もせず rc 1 で復帰手段を出す"
else
  bad "H18: 遅れた default branch の add が止まらない（add rc=${ADD_RC}）: ${ADD_ERR} / ${OUT}"
fi
mkdir -p "$KW/.version-claims"
run_finish "$KW" knowledge-commit add --claim docs/08-knowledge/OBSERVATIONS.md --source obs --id OBS-8 --summary "要約8" -- docs/08-knowledge/OBSERVATIONS.md
if [ "$RC" -eq 1 ] && has_text "$ERR" "コミット遅れている" && [ ! -e "$KW/.version-claims/docs/08-knowledge/OBSERVATIONS.md.claim" ] \
  && [ -z "$(git -C "$KW" diff --cached --name-only)" ]; then
  ok "H18b: add --claim も claim の再生成・stage より前に鮮度で止まる"
else
  bad "H18b: add --claim が鮮度より前に claim を作った（rc=${RC}）: ${ERR}"
fi
rm -rf "$KW/.version-claims"
g -C "$KW" rebase -q --autostash origin/develop >/dev/null 2>&1 || bad "H18c-0: 案内した復帰手段（git rebase --autostash）が通りません"
run_finish "$KW" knowledge-commit add --source obs --id OBS-8 --summary "要約8" -- docs/08-knowledge/OBSERVATIONS.md
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PENDING=1" && grep -q -- '^- obs8$' "$KW/docs/08-knowledge/OBSERVATIONS.md"; then
  ok "H18c: 案内どおり取り込んだ後の add は通り、書いた知見の編集も残っている"
else
  bad "H18c: 復帰後の add が通らない（rc=${RC}）: ${OUT} / ${ERR}"
fi
run_finish "$KW" knowledge-commit discard
g -C "$KW" reset -q >/dev/null 2>&1; g -C "$KW" checkout -q -- docs >/dev/null 2>&1
# オフライン（fetch 失敗）は遅れを判定できない — 黙って進まず名指しで止める
g -C "$KW" remote set-url origin "$TMP/nowhere.git" >/dev/null 2>&1
printf -- '- obs9\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-9 --summary "要約9" -- docs/08-knowledge/OBSERVATIONS.md
ADD_RC="$RC"; ADD_ERR="$ERR"
g -C "$KW" remote set-url origin "$TMP/origin.git" >/dev/null 2>&1
run_finish "$KW" knowledge-commit status
if [ "$ADD_RC" -eq 2 ] && has_text "$ADD_ERR" "判定できない" && has_line "$OUT" "KNOWLEDGE_PENDING=0"; then
  ok "H19: origin/<default> を fetch できない add は判定不能として rc 2 で止まり、保留を作らない"
else
  bad "H19: fetch 失敗の add が止まらない（add rc=${ADD_RC}）: ${ADD_ERR}"
fi
g -C "$KW" checkout -q -- docs >/dev/null 2>&1
# origin/HEAD の無い clone（git init + remote add 等）: remote の HEAD で default branch を補い、PR ブランチの add を止めない
g -C "$KW" remote set-head origin -d >/dev/null 2>&1
g -C "$TMP/origin.git" symbolic-ref HEAD refs/heads/develop >/dev/null 2>&1
g -C "$KW" checkout -q -b fix/pr-branch >/dev/null 2>&1
printf -- '- obs10\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-10 --summary "要約10" -- docs/08-knowledge/OBSERVATIONS.md
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PENDING=1"; then
  ok "H20: origin/HEAD が無くても remote の HEAD で default branch を補い、PR ブランチの add は止めない"
else
  bad "H20: origin/HEAD の無い clone で PR ブランチの add が止まった（rc=${RC}）: ${OUT} / ${ERR}"
fi
run_finish "$KW" knowledge-commit discard
g -C "$KW" reset -q >/dev/null 2>&1; g -C "$KW" checkout -q -- docs >/dev/null 2>&1
g -C "$KW" checkout -q develop >/dev/null 2>&1; g -C "$KW" branch -q -D fix/pr-branch >/dev/null 2>&1
# origin/HEAD も remote の HEAD も解決できない回は、判定できないまま進まず名指しで止める
g -C "$KW" remote set-url origin "$TMP/nowhere.git" >/dev/null 2>&1
printf -- '- obs11\n' >>"$KW/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$KW" knowledge-commit add --source obs --id OBS-11 --summary "要約11" -- docs/08-knowledge/OBSERVATIONS.md
if [ "$RC" -eq 2 ] && has_text "$ERR" "origin/HEAD を解決できず" && has_text "$ERR" "git remote set-head origin --auto"; then
  ok "H20b: origin/HEAD も remote の HEAD も解決できなければ rc 2 で set-head を案内する"
else
  bad "H20b: default branch を解決できないのに止まらない（rc=${RC}）: ${ERR}"
fi
g -C "$KW" remote set-url origin "$TMP/origin.git" >/dev/null 2>&1
g -C "$KW" remote set-head origin develop >/dev/null 2>&1
g -C "$KW" checkout -q -- docs >/dev/null 2>&1
# 保護判定 probe（stub gh）
STUB_CLASSIC=404 STUB_RULESETS=false run_finish "$KW" knowledge-commit probe
if [ "$RC" -eq 0 ] && has_text "$OUT" "protection=unprotected"; then ok "H9: probe は classic 404 + rulesets に pull_request 無し → unprotected"; else bad "H9: probe が違う（rc=${RC}）: ${OUT} / ${ERR}"; fi
STUB_CLASSIC=404 STUB_RULESETS=true run_finish "$KW" knowledge-commit probe
if [ "$RC" -eq 0 ] && has_text "$OUT" "protection=protected"; then ok "H10: probe は rulesets の pull_request で protected"; else bad "H10: probe が違う（rc=${RC}）: ${OUT}"; fi
# 合成 identity では書き込み口が commit を止める（fixture identity ガードは経由するだけで到達する）
KF="$TMP/kf"
ff_git_fixture_init "$KF" >/dev/null 2>&1 || { bad "H11: fixture リポジトリを作れません"; }
( cd "$KF" && mkdir -p docs/08-knowledge && printf '# obs\n' >docs/08-knowledge/OBSERVATIONS.md && g add -A >/dev/null 2>&1 \
  && git -c commit.gpgsign=false commit -qm seed >/dev/null 2>&1 && printf -- '- leak\n' >>docs/08-knowledge/OBSERVATIONS.md ) || true
run_finish "$KF" knowledge-commit add --source obs --id OBS-9 --summary "要約9" -- docs/08-knowledge/OBSERVATIONS.md
run_finish "$KF" knowledge-commit commit
if [ "$RC" -eq 1 ] && has_text "$ERR" "合成 identity"; then
  ok "H11: 合成 identity（fixture / *@example.invalid）では commit せず rc 1（書き込み口のガードへ到達する）"
else
  bad "H11: 合成 identity で止まらない（rc=${RC}）: ${ERR}"
fi
unset GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM

# ── S7-S10. exec / source の直前で shebang 行の CR だけを止める ───────────────
echo
echo "== S7. 実行側の shebang CR =="
CHECKOUT_MSG="index から LF で checkout し直すか、autocrlf の効かない worktree で実行してください"
shebang_noise() { denies_kernel_noise "$1"; }
cp "$ROOT/scripts/update-version-claim.sh" "$TMP/uvc-s.bak"
cp "$ROOT/scripts/check-version-claims.sh" "$TMP/cvc-s.bak"
cp "$ROOT/scripts/lib/commit-identity-functions.sh" "$TMP/idf-s.bak"
SR="$TMP/shebang-run"
if g clone -q "$TMP/origin.git" "$SR" >/dev/null 2>&1 && g -C "$SR" remote set-head origin develop >/dev/null 2>&1; then
  ok "S7-0: shebang 用の clone がある"
else
  bad "S7-0: shebang 用の clone を作れません（S7-S10 は根拠にならない）"
fi
mkdir -p "$SR/.version-claims"
self_shown="$(CDPATH='' cd -P -- "$ROOT/scripts" && pwd -P)"
plugin_shown="$(CDPATH='' cd -P -- "$self_shown/.." && pwd -P)"
uvc_shown="${plugin_shown}/scripts/update-version-claim.sh"
lib_shown="${self_shown}/lib/commit-identity-functions.sh"

printf '#!/usr/bin/env bash\r\n' >"$ROOT/scripts/update-version-claim.sh"
printf 'printf "syntax error\\n"\ntouch "%s/.shebang-ran"\n' "$SR" >>"$ROOT/scripts/update-version-claim.sh"
chmod +x "$ROOT/scripts/update-version-claim.sh"
rm -f "$SR/.shebang-ran"
IFS= read -r shebang_first <"$ROOT/scripts/update-version-claim.sh" || true
case "$shebang_first" in
  *$'\r'*) ok "S7 fixture: update-version-claim.sh の shebang 行に CR がある" ;;
  *) bad "S7 fixture: shebang 行に CR が無い（検査が成立しない）" ;;
esac
printf -- '- s7\n' >>"$SR/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$SR" knowledge-commit add --claim docs/08-knowledge/OBSERVATIONS.md --source obs --id OBS-70 --summary "s7" -- docs/08-knowledge/OBSERVATIONS.md
# 検査を return 0 にすると、案内を出したあとでも exec まで進む。env は CR を
# ‘bash\r’（バックスラッシュと r）と書き、続く die_env が
# 「version claim を再生成できません」で rc 2 を出す。どちらかが stderr にあれば、
# 起動前に止まった回と区別できる。
if [ "$RC" -eq 2 ] \
  && has_text "$ERR" "$uvc_shown" \
  && has_text "$ERR" "$CHECKOUT_MSG" \
  && shebang_noise "${OUT}${ERR}" \
  && ! has_text "$ERR" "version claim を再生成できません" \
  && [ ! -e "$SR/.shebang-ran" ]; then
  ok "S7: knowledge-commit は update-version-claim.sh の shebang CR を起動前に rc 2 で止める"
else
  bad "S7: update-version-claim.sh の shebang CR を起動前に止めていない（rc=${RC}）: ${ERR}"
fi
cp "$TMP/uvc-s.bak" "$ROOT/scripts/update-version-claim.sh"
chmod +x "$ROOT/scripts/update-version-claim.sh"

printf '#!/usr/bin/env bash\r\nf() {\r\n:\r\n}\r\n' >"$ROOT/scripts/lib/commit-identity-functions.sh"
IFS= read -r shebang_first <"$ROOT/scripts/lib/commit-identity-functions.sh" || true
case "$shebang_first" in
  *$'\r'*) ok "S8 fixture: commit-identity-functions.sh の shebang 行に CR がある" ;;
  *) bad "S8 fixture: shebang 行に CR が無い（検査が成立しない）" ;;
esac
RC=0
OUT="$(cd "$SR" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT bash "$ROOT/scripts/knowledge-commit.sh" status 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 2 ] \
  && has_text "$ERR" "$lib_shown" \
  && has_text "$ERR" "$CHECKOUT_MSG" \
  && shebang_noise "${OUT}${ERR}"; then
  ok "S8: knowledge-commit.sh は source 直前に identity lib の shebang CR を rc 2 で止める"
else
  bad "S8: identity lib の shebang CR を source 前に止めていない（rc=${RC}）: ${ERR}"
fi
cp "$TMP/idf-s.bak" "$ROOT/scripts/lib/commit-identity-functions.sh"

printf '#!/usr/bin/env bash\n' >"$ROOT/scripts/update-version-claim.sh"
printf 'printf "%%s\\n" "has\rinside" >/dev/null\n' >>"$ROOT/scripts/update-version-claim.sh"
printf 'touch "%s/.shebang-ran"\n' "$SR" >>"$ROOT/scripts/update-version-claim.sh"
printf '%s\n' 'd=""; while [ $# -gt 0 ]; do case "$1" in --document) d="$2"; shift 2 ;; *) shift ;; esac; done' >>"$ROOT/scripts/update-version-claim.sh"
printf '%s\n' 'mkdir -p "$(dirname ".version-claims/$d.claim")"; printf "stub\n" >".version-claims/$d.claim"' >>"$ROOT/scripts/update-version-claim.sh"
printf '#!/usr/bin/env bash\nexit 0\n' >"$ROOT/scripts/check-version-claims.sh"
chmod +x "$ROOT/scripts/update-version-claim.sh" "$ROOT/scripts/check-version-claims.sh"
later_all="$(cat "$ROOT/scripts/update-version-claim.sh")"
IFS= read -r shebang_first <"$ROOT/scripts/update-version-claim.sh" || true
case "$shebang_first" in *$'\r'*) s9_shebang=1 ;; *) s9_shebang=0 ;; esac
case "$later_all" in *$'\r'*) s9_any=1 ;; *) s9_any=0 ;; esac
if [ "$s9_any" -eq 1 ] && [ "$s9_shebang" -eq 0 ]; then
  ok "S9 fixture: CR は update-version-claim.sh の shebang 行より後だけにある"
else
  bad "S9 fixture: CR の位置が shebang 行より後だけになっていない"
fi
rm -f "$SR/.shebang-ran"
rm -rf "$SR/.version-claims"
mkdir -p "$SR/.version-claims"
printf -- '- s9\n' >>"$SR/docs/08-knowledge/OBSERVATIONS.md"
run_finish "$SR" knowledge-commit add --claim docs/08-knowledge/OBSERVATIONS.md --source obs --id OBS-90 --summary "s9" -- docs/08-knowledge/OBSERVATIONS.md
if [ "$RC" -eq 0 ] && [ -e "$SR/.shebang-ran" ] \
  && ! has_text "$ERR" "shebang 行に CR" \
  && ! has_text "$ERR" "$CHECKOUT_MSG"; then
  ok "S9: shebang より後の文字列だけの CR では update-version-claim.sh を止めない"
else
  bad "S9: 後続行だけの CR で止めた、またはスクリプトが走っていない（rc=${RC}）: ${ERR}"
fi
run_finish "$SR" knowledge-commit discard
git -C "$SR" reset -q >/dev/null 2>&1 || true
cp "$TMP/uvc-s.bak" "$ROOT/scripts/update-version-claim.sh"
cp "$TMP/cvc-s.bak" "$ROOT/scripts/check-version-claims.sh"
chmod +x "$ROOT/scripts/update-version-claim.sh" "$ROOT/scripts/check-version-claims.sh"

cp "$TMP/idf-s.bak" "$ROOT/scripts/lib/commit-identity-functions.sh"
printf ': "has\rinside"\n' >>"$ROOT/scripts/lib/commit-identity-functions.sh"
later_all="$(cat "$ROOT/scripts/lib/commit-identity-functions.sh")"
IFS= read -r shebang_first <"$ROOT/scripts/lib/commit-identity-functions.sh" || true
case "$shebang_first" in *$'\r'*) s10_shebang=1 ;; *) s10_shebang=0 ;; esac
case "$later_all" in *$'\r'*) s10_any=1 ;; *) s10_any=0 ;; esac
if [ "$s10_any" -eq 1 ] && [ "$s10_shebang" -eq 0 ]; then
  ok "S10 fixture: CR は identity lib の shebang 行より後だけにある"
else
  bad "S10 fixture: CR の位置が shebang 行より後だけになっていない"
fi
RC=0
OUT="$(cd "$SR" && env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT bash "$ROOT/scripts/knowledge-commit.sh" status 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && has_line "$OUT" "KNOWLEDGE_PENDING=" \
  && ! has_text "$ERR" "shebang 行に CR" \
  && ! has_text "$ERR" "$CHECKOUT_MSG"; then
  ok "S10: shebang より後の文字列だけの CR では identity lib の source を止めない"
else
  bad "S10: 後続行だけの CR で source を止めた（rc=${RC}）: ${OUT} / ${ERR}"
fi
cp "$TMP/idf-s.bak" "$ROOT/scripts/lib/commit-identity-functions.sh"

# ── L. 尾の 4 スキルの本線バイト上限（名簿は本 suite が持つ） ─────────────────
echo
echo "== L. SKILL.md 本線のバイト上限 =="
SKILL_BYTE_LIMIT=20000
SKILL_ROSTER="close-issue merge-cleanup ace-curate retrospective validate-docs out-of-scope-issue spec-driven init-agents-md create-issue refine-issue"
check_skill_bytes() { # <skills dir> → 違反があれば 1
  local name bytes rc=0
  for name in $SKILL_ROSTER; do
    if [ ! -f "$1/$name/SKILL.md" ]; then echo "    $name: SKILL.md が無い" >&2; rc=1; continue; fi
    bytes="$(wc -c <"$1/$name/SKILL.md" | tr -d ' ')"
    if [ "$bytes" -gt "$SKILL_BYTE_LIMIT" ]; then echo "    $name: ${bytes} B > ${SKILL_BYTE_LIMIT} B" >&2; rc=1; fi
  done
  return "$rc"
}
if check_skill_bytes "$SKILLS_DIR"; then
  ok "L1: 名簿の $(wc -w <<<"$SKILL_ROSTER" | tr -d ' ') スキル（${SKILL_ROSTER}）の SKILL.md が各 ${SKILL_BYTE_LIMIT} B 以下"
else
  bad "L1: 名簿のスキルに ${SKILL_BYTE_LIMIT} B を超える本線がある（判断点だけを残し、固定手順は finish.sh へ）"
fi
# 空振り: live の名簿は流用しない（live 側に超過があると検出力が消える）。全スキルが 100 バイトの
# 合成名簿を作り、まず緑を確かめてから、L2 は 1 本だけ上限 + 1 バイト、L3 は 1 本だけ不在にする
make_synthetic_roster() { # <dir>
  local name
  rm -rf "$1"
  for name in $SKILL_ROSTER; do mkdir -p "$1/$name"; head -c 100 /dev/zero | tr '\0' 'a' >"$1/$name/SKILL.md"; done
}
make_synthetic_roster "$TMP/skills-syn"
if check_skill_bytes "$TMP/skills-syn" 2>/dev/null; then ok "L0: 全スキルが上限内の合成名簿は緑（以降の空振り検出の前提）"; else bad "L0: 合成名簿（各 100 B）が緑で通らない（L2 / L3 は根拠にならない）"; fi
make_synthetic_roster "$TMP/skills-over"
head -c $((SKILL_BYTE_LIMIT + 1)) /dev/zero | tr '\0' 'a' >"$TMP/skills-over/close-issue/SKILL.md"
if ! check_skill_bytes "$TMP/skills-over" 2>/dev/null; then ok "L2: 1 本だけ上限 + 1 バイトの合成名簿は赤になる"; else bad "L2: 上限超過の 1 本が緑で通る"; fi
make_synthetic_roster "$TMP/skills-missing"
rm -rf "$TMP/skills-missing/retrospective"
if ! check_skill_bytes "$TMP/skills-missing" 2>/dev/null; then ok "L3: 1 本だけ不在の合成名簿は赤になる（不在を 0 バイトの緑にしない）"; else bad "L3: 名簿のスキル不在が緑で通る"; fi

# ── MG. PR の mergeable / mergeStateStatus 判定（Obsidian/導入先 OBS-180） ──────
echo
echo "== MG. PR の mergeable / mergeStateStatus 判定 =="
_mg_before=$((PASS + FAIL))
_ff_finish_mergeable_cases
_mg_count=$((PASS + FAIL - _mg_before))
if [ "$_mg_count" -ge 10 ]; then
  ok "MG0: mergeable ケース群を実行した（${_mg_count} 件）"
else
  bad "MG0: mergeable ケース群が空または不足（${_mg_count} 件）"
fi

# ── OP. 同じ Issue を参照する別の open PR の一覧出力 ───────────────────────────
echo
echo "== OP. 同じ Issue を参照する別の open PR の一覧出力 =="
_op_before=$((PASS + FAIL))
_ff_finish_other_open_prs_cases
_op_count=$((PASS + FAIL - _op_before))
if [ "$_op_count" -ge 10 ]; then
  ok "OP0: 別 open PR ケース群を実行した（${_op_count} 件）"
else
  bad "OP0: 別 open PR ケース群が空または不足（${_op_count} 件）"
fi

# ── RE/HS/SF. Refs 継続報告・push 直後の head 待機・鮮度赤の checks 分岐 ─────────
_re_before=$((PASS + FAIL))
_ff_finish_refs_effort_head_sync_cases
_re_count=$((PASS + FAIL - _re_before))
if [ "$_re_count" -ge 29 ]; then
  ok "RE0: Refs 継続報告・head 待機・鮮度赤分岐ケース群を実行した（${_re_count} 件）"
else
  bad "RE0: Refs 継続報告・head 待機・鮮度赤分岐ケース群が空または不足（${_re_count} 件）"
fi

# ── GR. GraphQL 403 時の REST API フォールバックと --github-input 案内 ──────────
echo
echo "== GR. GraphQL 403 時の REST API フォールバック =="
GR_WORK="$TMP/gr-work"
g clone -q "$TMP/origin.git" "$GR_WORK" >/dev/null 2>&1
g -C "$GR_WORK" remote set-url origin "https://github.com/owner/repo.git"
g -C "$GR_WORK" config "url.${TMP}/origin.git.insteadOf" "https://github.com/owner/repo.git"
g -C "$GR_WORK" remote set-head origin develop >/dev/null 2>&1
GR_REST_PR="$TMP/gr-rest-pr.json"
jq -n --arg head "$HEAD_OID" --arg base "$BASE_OID" --argjson n "$PRN" '{
  number: $n, state: "closed", merged: true, merged_at: "2026-11-20T00:00:00Z", draft: false,
  title: "merged pr", body: "", html_url: ("https://github.com/owner/repo/pull/" + ($n | tostring)),
  head: {ref: "feature/#7-x", sha: $head, repo: {id: 1, full_name: "owner/repo"}},
  base: {ref: "develop", sha: $base, repo: {id: 1, full_name: "owner/repo"}}
}' >"$GR_REST_PR"
cp "$ROOT/scripts/merge-cleanup.sh" "$TMP/gr-mc.bak"
cat >"$ROOT/scripts/merge-cleanup.sh" <<'STUB'
#!/usr/bin/env bash
echo "## マージ後 Cleanup 結果"
echo "delegated-rest-ok args=$*"
exit 0
STUB
chmod +x "$ROOT/scripts/merge-cleanup.sh"
: >"$STUB_LOG"
STUB_GRAPHQL_403=1 STUB_REST_PR_JSON="$GR_REST_PR" run_finish "$GR_WORK" cleanup "$PRN"
if [ "$RC" -eq 0 ] && has_line "$OUT" "CLEANUP_PR_STATE=MERGED" && has_line "$OUT" "CLEANUP_RC=0" \
   && grep -q 'api repos/owner/repo/pulls/' "$STUB_LOG"; then
  ok "GR1: finish.sh cleanup が GraphQL 403 でも REST API で MERGED を取得し委譲完走する"
else
  bad "GR1: finish.sh cleanup の GraphQL 403 REST フォールバック失敗（rc=${RC}）: ${OUT} / ${ERR}"
fi

GR_REST_CLOSED="$TMP/gr-rest-closed.json"
jq '.merged = false | .merged_at = null' "$GR_REST_PR" >"$GR_REST_CLOSED"
STUB_GRAPHQL_403=1 STUB_REST_PR_JSON="$GR_REST_CLOSED" run_finish "$GR_WORK" cleanup "$PRN"
if [ "$RC" -eq 0 ] && has_line "$OUT" "CLEANUP_PR_STATE=CLOSED"; then
  ok "GR2: REST で merged=false, state=closed の PR は CLOSED に正規化される（MERGED と誤認しない）"
else
  bad "GR2: REST の未マージ closed 正規化が違う（rc=${RC}）: ${OUT} / ${ERR}"
fi

STUB_GRAPHQL_403=1 STUB_REST_FAIL=1 run_finish "$GR_WORK" cleanup "$PRN"
if [ "$RC" -eq 1 ] && has_text "$ERR" "--github-input" && has_text "$ERR" "finish.cleanup.state"; then
  ok "GR3: cleanup で GraphQL 403 + REST も失敗時は --github-input の最小 index JSON 手順を案内する"
else
  bad "GR3: cleanup の REST 失敗時案内が不足（rc=${RC}）: ${ERR}"
fi
cp "$TMP/gr-mc.bak" "$ROOT/scripts/merge-cleanup.sh"
chmod +x "$ROOT/scripts/merge-cleanup.sh"

STUB_GRAPHQL_403=1 run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && has_text "$ERR" "--github-input" \
   && has_text "$ERR" "finish.precheck.repo" && has_text "$ERR" "nameWithOwner" \
   && has_text "$ERR" "finish.precheck.pr" && has_text "$ERR" "finish.precheck.threads"; then
  ok "GR4: precheck で GraphQL 403 時は --github-input と必須エントリ（repo[nameWithOwner/url]・pr・threads）手順を案内して rc 2 で止まる"
else
  bad "GR4: precheck の GraphQL 403 時案内が不足（rc=${RC}）: ${ERR}"
fi

GR_CCR="$TMP/gr-ccr"
mkdir "$GR_CCR"
jq --arg issue "$REFN" '.state = "open" | .merged = false | .mergeable = true | .mergeable_state = "clean"
    | .title = "fix: x" | .body = ("Closes #" + $issue) | .user = {login:"alice"}
    | .base.repo.html_url = "https://github.com/owner/repo"
    | .commits = 1 | .changed_files = 1 | .additions = 1 | .deletions = 0 | .review_comments = 1' \
  "$GR_REST_PR" >"$GR_CCR/pr.json"
jq -n --arg sha "$HEAD_OID" '[[{sha:$sha,commit:{message:"fix: x"}}]]' >"$GR_CCR/commits.json"
jq -n --arg sha "$HEAD_OID" '[{sha:$sha,total_count:1,statuses:[{context:"Vercel",state:"success"}]}]' >"$GR_CCR/status.json"
printf '%s\n' '[{"total_count":0,"check_runs":[]}]' >"$GR_CCR/checks.json"
printf '%s\n' '{"total_count":1}' >"$GR_CCR/suites.json"
printf '%s\n' '[[]]' >"$GR_CCR/timeline.json"
printf '%s\n' '[[{"id":61}]]' >"$GR_CCR/comments.json"
printf '%s\n' '[[{"comment_ids":[61],"resolved":true}]]' >"$GR_CCR/threads.json"
printf '%s\n' '{"number":9,"state":"open","body":"- [x] 達成済み"}' >"$GR_CCR/issue.json"
g -C "$GR_WORK" checkout -q -B 'feature/#7-x' "$HEAD_OID"
(cd "$GR_WORK" && bash "$PLUGIN_ROOT/scripts/record-gate-head.sh" --gate tests/run-all.sh --status pass --mode full >/dev/null)
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 0 ] && has_line "$OUT" PRECHECK_GITHUB_SOURCE=ccr-rest \
  && has_line "$OUT" "PR_BASE_OID=$BASE_OID" \
  && grep -Eq '^PR_METADATA_SHA256=[a-f0-9]{64}$' <<<"$OUT" \
  && has_line "$OUT" CHECKS=passed && has_line "$OUT" FRESH_STATUS=0 \
  && has_line "$OUT" REVIEW_THREADS_UNRESOLVED=0 && has_line "$OUT" MERGE_COMMAND_BEGIN && has_line "$OUT" PRECHECK=ready; then
  ok "GR4a: GraphQL 403 → REST precheck で解決済みスレッドと他のゲートを照合する"
else
  bad "GR4a: REST precheck が完走しません（rc=${RC}）: $OUT / $ERR"
fi
jq -n --argjson n "$REFN" '{number:$n,html_url:("https://github.com/owner/repo/issues/" + ($n|tostring))}' >"$GR_CCR/linked.json"
jq -n --argjson n "$REFN" '[[{id:1,event:"connected",subject:{repository:{full_name:"owner/repo"},number:$n}}]]' >"$GR_CCR/timeline.json"
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 0 ] && has_line "$OUT" "CLOSES=owner/repo#$REFN" && ! has_line "$OUT" AUTO_CLOSE_UNRELIABLE=1 && has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4h: 手動リンクの Issue URL を照合し既存の Closes 判定へ渡す"
else
  bad "GR4h: 手動リンクを照合できません（rc=${RC}）: $OUT / $ERR"
fi
printf '%s\n' '[[{"id":1,"event":"connected"}]]' >"$GR_CCR/timeline.json"
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && ! has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4i: 手動リンクの対象が欠けたら判定不能"
else
  bad "GR4i: リンク対象欠損で停止しません（rc=${RC}）: $OUT / $ERR"
fi
printf '%s\n' '[[]]' >"$GR_CCR/timeline.json"
FF_GATE_RECORD_FILE="$GR_CCR/missing-record" STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && has_line "$OUT" FRESH_STATUS=2 && ! has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4d: ゲート鮮度が確かめられない場合は候補を出さない"
else
  bad "GR4d: 未確認のゲート鮮度で停止しません（rc=${RC}）: $OUT / $ERR"
fi
printf '%s\n' '[[{"comment_ids":[61],"resolved":false}]]' >"$GR_CCR/reopened.json"
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 1 ] && has_line "$OUT" REVIEW_THREADS_UNRESOLVED=1 && ! has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4j: 確認中に再オープンされたスレッドで候補の表示直前に停止する"
else
  bad "GR4j: 再オープンを検出できません（rc=${RC}）: $OUT / $ERR"
fi
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 1 ] && has_line "$OUT" REVIEW_THREADS_UNRESOLVED=1 && ! has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4b: 未解決スレッドがある回はマージコマンドを出さない"
else
  bad "GR4b: 未解決スレッドの停止が成立しません（rc=${RC}）: $OUT / $ERR"
fi
printf '%s\n' '[[]]' >"$GR_CCR/threads.json"
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && has_text "$ERR" "レビューコメントが一致しません" && ! has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4c: CCR が返さなかったレビューコメントがあれば判定不能で止める"
else
  bad "GR4c: 不完全な応答で判定不能になりません（rc=${RC}）: $OUT / $ERR"
fi
jq '.review_comments = 0' "$GR_CCR/pr.json" >"$GR_CCR/no-comments.json"
mv "$GR_CCR/no-comments.json" "$GR_CCR/pr.json"
printf '%s\n' '[[]]' >"$GR_CCR/comments.json"
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 0 ] && has_line "$OUT" REVIEW_THREADS=0 && has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4f: PR・REST・CCR がすべて 0 件なら候補を出す"
else
  bad "GR4f: 照合済みの空一覧を処理できません（rc=${RC}）: $OUT / $ERR"
fi
jq '.[0].statuses[0].state = "failure"' "$GR_CCR/status.json" >"$GR_CCR/status-after-threads.json"
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" STUB_ISSUE_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_CCR/issue.json" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 1 ] && has_text "$ERR" "checks が変わりました" && ! has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4g: スレッド確認中に成功から失敗へ変わった check で停止する"
else
  bad "GR4g: checks の再照合で停止しません（rc=${RC}）: $OUT / $ERR"
fi
printf '%s\n' '{"total_count":1001}' >"$GR_CCR/suites.json"
STUB_GRAPHQL_403=1 STUB_CCR_DIR="$GR_CCR" run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && has_text "$ERR" "全 check suites" && ! has_line "$OUT" MERGE_COMMAND_BEGIN; then
  ok "GR4e: GitHub が check runs を打ち切る件数なら候補を出さない"
else
  bad "GR4e: checks の取得上限で停止しません（rc=${RC}）: $OUT / $ERR"
fi
g -C "$GR_WORK" checkout -q develop

# ff_precheck_fetch_issue_body の GraphQL 403 → REST フォールバック（precheck の PR 取得は通して Issue 取得だけ 403）
GR_REST_ISSUE="$TMP/gr-rest-issue.json"
jq -n '{number: 9, state: "open", body: "- [x] 達成済み\n"}' >"$GR_REST_ISSUE"
GR_CLOSES_BODY="$(printf 'Closes %s%s' '#' "$REFN")"
PR_CLOSING_REFS_JSON='[]' write_pr_json "$GR_CLOSES_BODY" '[]'
: >"$STUB_LOG"
STUB_ISSUE_GRAPHQL_403=1 STUB_REST_ISSUE_JSON="$GR_REST_ISSUE" \
  run_finish "$GR_WORK" precheck "$PRN"
if has_line "$OUT" "AC_UNCHECKED_COUNT=0" && grep -q "api repos/owner/repo/issues/${REFN}" "$STUB_LOG"; then
  ok "GR5: ff_precheck_fetch_issue_body が GraphQL 403 時に REST API へフォールバックして Issue 本文を取得する"
else
  bad "GR5: ff_precheck_fetch_issue_body の REST フォールバック失敗（rc=${RC}）: ${OUT} / ${ERR}"
fi

GR_REST_ISSUE_UNCHECKED="$TMP/gr-rest-issue-unchecked.json"
jq -n '{number: 9, state: "open", body: "- [ ] 未達成タスク\n"}' >"$GR_REST_ISSUE_UNCHECKED"
STUB_ISSUE_GRAPHQL_403=1 STUB_REST_ISSUE_JSON="$GR_REST_ISSUE_UNCHECKED" \
  run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 1 ] && has_line "$OUT" "AC_UNCHECKED_COUNT=1"; then
  ok "GR5b: REST フォールバックで未チェック AC がある Issue 本文を正しく AC_UNCHECKED_COUNT=1 で止める"
else
  bad "GR5b: REST フォールバックの未チェック AC 検出に失敗（rc=${RC}）: ${OUT} / ${ERR}"
fi

GR_REST_ISSUE_NOBODY="$TMP/gr-rest-issue-nobody.json"
jq -n '{number: 9, state: "open"}' >"$GR_REST_ISSUE_NOBODY"
STUB_ISSUE_GRAPHQL_403=1 STUB_REST_ISSUE_JSON="$GR_REST_ISSUE_NOBODY" \
  run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && ! has_line "$OUT" "AC_UNCHECKED_COUNT=0"; then
  ok "GR5c: REST Issue 応答に body キーが無い場合は空文字へ倒さず fail-closed（rc 2）で止める"
else
  bad "GR5c: REST Issue 応答の body 欠損を fail-closed できなかった（rc=${RC}）: ${OUT} / ${ERR}"
fi

: >"$STUB_LOG"
STUB_PR_UNKNOWN_FIELD=1 run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && ! grep -q '^api repos/' "$STUB_LOG"; then
  ok "GR6: 非回帰: Unknown JSON field では REST API へフォールバックしない"
else
  bad "GR6: Unknown JSON field で不要に REST API を呼んでいる（rc=${RC}）"
fi

# PR 番号 403 不在の GraphQL 404 エラーを GraphQL 403 と誤認しない
GR_403_NUM=403
: >"$STUB_LOG"
STUB_PR_MISSING=1 run_finish "$GR_WORK" precheck "$GR_403_NUM"
if [ "$RC" -eq 2 ] && has_text "$ERR" "が見つかりません" && ! has_text "$ERR" "--github-input" \
   && ! grep -q '^api repos/' "$STUB_LOG"; then
  ok "GR7: 非回帰: 番号 403 の PR 不在（Could not resolve to a PullRequest）を GraphQL 403 と誤認しない"
else
  bad "GR7: PR 番号 403 の不在エラーが GraphQL 403 経路へ誤分岐した（rc=${RC}）: ${ERR}"
fi

# finish-precheck-post-merge.sh のコメント取得も GraphQL 403 時に REST フォールバック + 上限到達 fail-closed
GR_REST_COMMENTS="$TMP/gr-rest-comments.json"
jq -n --arg prn "$PRN" '[{body: ("<!-- close-issue-report:PR-" + $prn + " -->\n手順: deploy を実行")}]' >"$GR_REST_COMMENTS"
: >"$STUB_LOG"
FF_POST_MERGE_TERMS="deploy" FF_POST_MERGE_PATHS="x.txt" \
  STUB_ISSUE_GRAPHQL_403=1 STUB_ISSUE_COMMENTS_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_REST_ISSUE" STUB_REST_COMMENTS_JSON="$GR_REST_COMMENTS" \
  run_finish "$GR_WORK" precheck "$PRN"
if has_text "$OUT" "POST_MERGE_HIT=" && has_text "$OUT" "report" \
   && grep -q "api repos/owner/repo/issues/${REFN}/comments" "$STUB_LOG"; then
  ok "GR8: finish-precheck-post-merge が GraphQL 403 時に REST コメント一覧へフォールバックして完了報告を走査する"
else
  bad "GR8: finish-precheck-post-merge の REST フォールバック失敗（rc=${RC}）: ${OUT} / ${ERR}"
fi

FF_POST_MERGE_TERMS="deploy" FF_POST_MERGE_PATHS="x.txt" \
  STUB_ISSUE_GRAPHQL_403=1 STUB_ISSUE_COMMENTS_GRAPHQL_403=1 \
  STUB_REST_ISSUE_JSON="$GR_REST_ISSUE" STUB_REST_COMMENTS_OVERFLOW=1 \
  run_finish "$GR_WORK" precheck "$PRN"
if [ "$RC" -eq 2 ] && has_text "$ERR" "完全な一覧を確認できません" && has_text "$ERR" "--github-input"; then
  ok "GR8b: REST コメント一覧が 10 ページ上限へ到達したときは fail-closed（rc 2）で --github-input を案内する"
else
  bad "GR8b: REST コメント上限到達の fail-closed に失敗（rc=${RC}）: ${ERR}"
fi

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✗ finish: ${FAIL} 件失敗（成功 ${PASS} 件）" >&2
  REACHED_END=1
  exit 1
fi
echo "✅ finish: all ${PASS} checks passed"
REACHED_END=1
exit 0
