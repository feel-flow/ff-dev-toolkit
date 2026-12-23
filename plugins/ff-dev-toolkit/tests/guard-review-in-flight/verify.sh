#!/usr/bin/env bash
# 空振り検出: 名簿型の不正な終了 ID が汎用委譲の ID と衝突する入力で、型の分離前は (o6d) の 4 件が赤（2026-12-18 macOS）。
# 空振り検出: (o6d) 追加時に修正前の hook では登録、起動中、部分完了、全完了の 4 件が赤（2026-12-18 実測）。
# 空振り検出: (o6d) 部分回収で全レーンを消す元の処理では Edit 拒否が 1 件赤。末尾改行の ID と未終端時の寿命も修正前に赤（2026-12-18 実測）。
# 空振り検出: 修正前の判定で (n22) の converged / verify-warning 委譲がともに deny で赤、非委譲・破損・symlink は緑（2026-12-18 実測）。
# 空振り検出: 上限の案内で「質問せず進め」を「都度質問して進め」に反転すると hook (n4) と本体 (n16) が赤（916/2、2026-12-17 実測）。
# 空振り検出（Issue `#3081`）: `(n22)` の収束済み `--continue-review` 免除・`.cont` 1 HEAD 制限・バイパス拒否に対し、`review-evidence.py` の親再帰・`CRITICAL_NONBLOCK`・base 鮮度・`--cli/--mode/--route` 観点省略・値オプション消費の 5 独立変異がすべて赤、無変異対照は全件緑（2026-11-30 macOS 実測）。
# 空振り検出: 算術展開判定（ws_extract_substs の arith_end 分岐）無効化で (k-arith) が rc=1→0 赤転、OUTPUT_DIR_NAMES から .review-results-precheck 除去で (p-precheck) が deny→素通し赤転、WS_TOOLKIT_SAFE_SEGMENT=1 無効化で (o6c) 動的変数連続抽出が rc=1→0 赤転することを 3 独立変異で実測（2026-11-29 macOS / Bash 3.2）。
# 空振り検出: Bash 書き込み判定の touch 分岐を外すと、直接判定へ移した 3 件を含む 10 件が赤になる（対象 244 件の無変異対照は全件緑、2026-11-29 macOS）。
# 空振り検出: review 本体の exit 4 を exit 0 へ変えると (n16) の経由・直接と (n21) の証跡取り直し・Critical 残存の 4 件が赤になる（682/4）。無変異は全 686/0（2026-10-30 実測）。
# 空振り検出: archive-onlyの2形を巡の対象外から外す独立変異で(n16 archive)4件赤（580/4）、そのcase集合を空にすると下限照合が1件赤（577/1）。無変異は全584/0、通常reviewの3巡目denyを対照として維持（2026-10-22実測）。
# Runtime contract for the review in-flight / dirty guard hook.
# 空振り検出: 採用前oldbodyをcat返却直前で止めるlocal/foreign追加2件を含む対照44/0。pathだけのcacheへ戻すとforeignが43/1、stale/done削除のcurrentbody再照合を外すとlocalが43/1へ赤転し、いずれも採用済みbytesと後続denyを照合する。claim列挙・TTL・私有親・空集合を含む独立6変異は全検出（同期timeout無し、2026-10-28実測、Issue `#2429`）。
# 空振り検出: claim対応readerのfocused対照は42/0。claim列挙除去はlocal/foreignの実Edit凍結・standalone・移動競合が赤（26/6）、claimをpending TTLへ戻すと41/1、私有親検査を外すと41/1、claim case呼出の空化も42件の下限照合が赤（24/1）。両方向のopen直前barrier、期限切れ保持・exact-path点検案内、必要scopeの不在/inert/途中切れも実測（2026-10-28、Issue `#2429`）。
# 空振り検出: 世代別promptの隣接requestからoutput-fileを読む代入を空にすると、o6 subsetの無変異6/0から4/2へ赤転（laneの出力先欠落・B応答後の解放失敗。2026-10-22 実測）。未応答/遅いA応答のdeny対照は緑のまま。
# 空振り検出: h-privateの14件は無変異14/0。取得・採用の一時leafをそれぞれ旧予測可能tmpへ戻す独立変異でcanary不変照合が赤（各rc=1）、case呼出を除去した空集合も下限照合で赤（rc=1）。hook先行の所有root・旧非空root保持と並列採用を正常対照に持つ（2026-10-28実測、Issue `#2429`）。
#
# 配布物 hooks/guard-review-in-flight.sh を stdin JSON で直接駆動し、受け入れ条件を
# 固定する。
#   A) 走行中ロック: `.review-results/.review-in-flight` があり PID 生存中は編集系ツールと
#      git 書き込みコマンドを deny / FF_REVIEW_LOCK_ACK=1 で通る / ロック無しは無音 /
#      stale PID は警告のみ（deny しない）/ 上限より古いロックは PID 生存でも警告のみ /
#      heredoc 本文・別リポジトリの `git -C`・read-only な git は誤爆しない
#   K) Bash 経由の作業ツリー書き込み（Issue `#1710`。判定は tests/lib/review-write-scan.sh）:
#      走行中はリダイレクト / `tee` / `sed -i` / `cp` `mv` `rm` 等 / 書き込みマーカーを含む
#      インタプリタのプログラム（heredoc・-c・script ファイル・`$(…)` の本文・`source`）を deny し、
#      ツリー外（scratchpad / mktemp）・`.review-results/`・読み取り専用の形・ロック無しは無音。
#      書き込み先を判定できない形（変数展開・読めないスクリプト・未終端 heredoc・cd 先不明の
#      相対パス・走査ライブラリ不在）は走行中に限り deny 側。区間分割は引用符・`$(…)` を保ち、
#      単独の `&` で割る。サブシェル・子シェルの `cd` は親へ漏れない。override は区間ごと
#   B) 起動時 dirty: `Agent`（`Task`）+ `subagent_type` が `pr-review-toolkit:` + dirty で
#      permissionDecision "ask" / clean は無音 / gitignore 済み成果物だけなら無音
#   C) サブエージェント経路の走行中レーン: レビュー用サブエージェントの起動ごとに
#      `.review-results/.review-in-flight.d/` へレーンが 1 本開き、生きている間は A と同じ
#      deny が出る / **1 本の SubagentStop では解けず、全レーンが終端して初めて解ける** /
#      解放は `SubagentStart` で書き込んだ `agent_id` で対応づけ、同じ `agent_id` の
#      2 回目以降は no-op / 取得は `tool_use_id` に対して冪等 / isolation=worktree・名簿外の
#      subagent はレーンを取らない / PermissionDenied はレーンをその場で閉じる /
#      上限を過ぎたレーンは走査で自動回収され、**回収したことを必ず出力する** /
#      レーン置き場が symlink のときは何も触らない / レーンの記帳が B の dirty 判定を
#      誤爆させない / 名簿の型で動いているレビュアー自身の編集は deny しない
#   N) 巡回カウンタ（tests/lib/review-round-counter.sh）: 同じブランチで異なる HEAD に対する
#      レビュー起動を巡として数え、上限（既定 2）を超える巡の起動（Agent の名簿型・隔離起動・
#      委譲レビュー / Bash の multi-review.sh・codex-review.sh・multi-agent.sh --task review）を
#      deny してレーンを取らない / 同じ HEAD の起動は同じ巡 / --dry-run・--staged・コマンド位置に
#      無い言及は数えない / 1 回限りの通過口（Bash の区間先頭・Agent の prompt 行頭の
#      FF_REVIEW_ROUND_ACK=1。セッション環境は読まない）は素通しせず利用者への確認（ask）へ回し、
#      巡を記録しない（凍結の deny が優先）/ 記録が無い・読めない・detached HEAD・
#      ライブラリ不在は判定不能 = 通す + 警告 / 残件数は FF_JEV_MODE=on のときだけ畳み込み後を読む /
#      統合ブランチ上は数えない / 記録は git common dir 配下で --fresh の実際の退避を経ても残る /
#      ask の出口では記録しない / 配布文書の起動形（if ! ・行継続・timeout / nice・--task 無し）も数える /
#      multi-agent.sh の review 本体（multi-review.sh 経由・直接起動）も同じ記録で 3 巡目を exit 4 で止める /
#      ask の出口は仮記録して PermissionDenied で取り消す / linked worktree 間で記録を共有する /
#      ライブラリ不在は Bash の起動にも警告する / 現在の HEAD の祖先でない記録（rebase などで作り直す前の
#      系列の巡）は数えず、祖先判定に失敗した記録は数える側へ倒す（Issue `#2094`）
#   O) 書き込み走査の偽陽性の是正（bundle `#1760` / `#1792` / `#1868`）: スクリプト本文・コマンド行の
#      コメントを実行コードとして読まない（引用符の中の `#`・`${x#y}`・語中の `#` はコメントではない）/
#      引用された 1 引数（`sed -i '' 's/a b/c d/'`）を割らない / バイナリの直接実行を本文として
#      読まない / deny 文の復旧手順（rm -- ロック / rm -rf -- レーン / override 前置）がそのまま通る /
#      委譲レーンは output-file の出現で解放 / レーンの対象ツリー（prompt が名指す worktree）の外への
#      書き込み・cwd の git 書き込みは止めない / 既存ファイル本文の判定不能は止めず、リテラルの
#      ツリー内書き込みは止める / 針が当たらない入力（本文が空・コメントだけ・字句解析の失敗・
#      字句解析器の不在・バイナリ判別の失敗）は止める / override は入れ子の走査で消えない /
#      `command -p` / `timeout N` / `env -u X` の後ろも走査する
# あわせて hooks.json への登録を静的照合する。
#
# 変異検出（2026-09-12 実測。変異 → suite 実行 → 復元の 1 検査 1 変異。全 14 件赤）:
#   - acquire_lane の書き出しを no-op にする                      → 赤（(h) の deny / レーン数）
#   - guard の判定から LANE_LIVE を落とす                         → 赤（(h) の deny）
#   - scan_lanes の寿命判定（自動回収）を落とす                   → 赤（(h4)）
#   - B の dirty 判定から出力先の pathspec 除外を落とす           → 赤（(h6)）
#   - 解放を「同型の最も古い 1 本」へ戻す（agent_id 対応づけを外す）→ 赤（(h7)）
#   - フォールバックを対応づけ済みレーンにも広げる                → 赤（(h7)）
#   - 回収時の systemMessage を消す                               → 赤（(h4) / (h11)）
#   - 既定の寿命上限 14400 を 7200 / 28800 へ変える               → 赤（(h11) の境界・両向き）
#   - 未対応づけレーンの短い上限（1800）を外す                    → 赤（(h12)）
#   - acquire_lane の冪等判定を外す                               → 赤（(h8)）
#   - lane_dir_is_safe の symlink / 物理パス判定を外す            → 赤（(h9)）
#   - 解放の rename claim を「選んでから rm」に戻す               → 赤（(h10) 同時終端 4/8 回）
#   - acquire_lane の atomic publish（tmp → rename）を外す         → 赤（(h10) 同時取得）
#   - 名簿一致の呼び出し元の素通しを外す                          → 赤（(h13)）
#
# 変異検出（(h14) 名簿の追随 / (h15) 委譲レビュー経路。2026-09-13 実測）:
#   委譲レビューの識別を無効化 → 3 件赤。委譲レーンを汎用型で記帳する → 1 件赤。
#   委譲プロンプトの実在検査を外す → 1 件赤。出力先の条件を落とす → 1 件赤。
#   行頭アンカーを case と抽出の両方で緩める → 1 件赤。マーカーの綴りを hook 側だけ変える → 6 件赤。
#   agent_id / lane_key の正規化から衝突回避を外す → 各 1 件赤。名簿を 1 本減らす → 1 件赤。
#   名簿の 1 本を同数のまま別名へ差し替える → 1 件赤。除外リストを空にする → 1 件赤。
#   実体 0 件を一致へ倒す → 1 件赤。改行入りファイル名の検査を外す → 1 件赤。
#   名簿分割の glob 抑止を外す → 1 件赤。出力先への書き込み免除を外す → 2 件赤。
#   相対パスの正規化を外す → 1 件赤。免除の錨（このリポジトリの出力先）を緩める → 1 件赤。
#   回収時の委譲レーン解放を無効化 → 1 件赤。同じ解放を全レーンへ広げる → 1 件赤。
#
#   **赤転しなかった変異を 2 つ記録する（どちらも二重防御の片側で、単独では観測できない）**:
#   (1) `SubagentStart` の名簿ゲートを外す → 緑。委譲レーンを専用型で記帳しているので、
#       ゲートを外しても同型フォールバックが掴まない。記帳型そのものを見る針が別に在る。
#   (2) 行頭アンカーを `case` だけ緩める → 緑。抽出（`${line#マーカー: }`）が行頭でない行を
#       弾くので、`case` は前段の絞りにすぎない。両方を緩めると赤になる。
#   二重防御では「片方を外す変異が緑」は検出力の欠如ではない。**どちらの層を観測しているか**を
#   針ごとに決め、どちらでもない層は単独変異で測れないことを記録しておく。
#
# 変異検出（(k) Bash 書き込み走査 = tests/lib/review-write-scan.sh。2026-09-17 実測。ライブラリの
# コピーへ変異 → suite 実行 → 復元。数字は赤になった (k) の針の件数）:
#   ws_scan_code を常に非 hit へ倒す → 96。`.review-results/` の免除を外す → 2。
#   判定不能（resolve 失敗）を素通しへ → 4。インタプリタ本文から heredoc を外す → 8。
#   script ファイルの読み込みを外す → 5。`mv` を移動先だけに → 1。`sed` の `-i` 判定を外す → 2。
#   `cd` 追跡を外す → 4。マーカー `write_text` を消す → 6。マーカー行のリテラル抽出を外す
#   （一致で即 deny）→ 2。単独 `&` の区切りを外す → 1。引用符を無視して区切る → 5。
#   子シェル（bash -c / $(…)）の状態復元を外す → 1。サブシェル `( )` の状態復元を外す → 1。
#   override を区間先頭で確定しない → 2。mktemp テンプレートの配置先を見ない → 1。
#   出力リダイレクト語を引数から除かない → 4。grep 失敗をマーカー無しに畳む → 2。
#   $(…) の本文を走査しない → 3。制御語（do / then）を剥がさない → 2。
#   引用符付きの密着リダイレクト（`>"f"`）を判定しない → 1。最初のマーカーだけで判定する → 2。
#   override 区間で走査を打ち切る → 2。パイプ・条件付き区間の cd を親へ漏らす → 4。
#   background 区間の cd を親へ漏らす → 1。
#   ライブラリ不在 / heredoc ヘルパ不在は変異ではなく直接検査（コピーへ置かない）。
#   lane_dir_is_safe の (h9) は「symlink 検査（-L）」と「物理パス包含（path_within）」の二重で、
#   phys_dir / path_within へ括り出した後も両方を外すと赤（3 件）のまま。
#
#   名簿の崩壊床は件数ではなく**名前の並び**で持つ: (h14) の突き合わせは実体側の fixture を
#   hook の名簿から作るので、名簿が縮んでも差し替わっても fixture が追随して一致する
#   （実測: 件数だけの床では同数の名前置換が緑で通った）。派生させない並びを別に置く。
#   実測で分かった 3 つの取りこぼし:
#   1. 最初の設計では (h2) の 2 本が別々の観点だったため「同型を全部閉じる」への退化が
#      現れなかった。同型 2 本のケースを足して初めて赤になる。
#   2. (h10) の走査側を**回数で打ち切る**と、負荷次第で書き手より先に走り終えて競合が
#      起きず、atomic publish の変異が 3 回中 2 回すり抜けた。走査は書き手が全員終わるまで
#      回し続ける（終了合図はファイル）。
#   3. atomic publish の変異は「最終パスへ追記で書く」形だと**赤にならない** — 走査に
#      消されても後続の `>>` がファイルを作り直し、started_epoch を含む形で復活するため。
#      実装が本当に失う形（走査に消されたら以後の書き込みが落ちる）で模さないと測れない。
#   レーン取得を `git status` の**あと**へ戻す順序変更は (h16) が赤にする。時間ではなく
#   因果で測る — `git status` を解放の合図まで返らないシムにすると、順序が正しければ
#   レーンは status へ入る前に存在し、逆なら status から返れないので永久に現れない。
#   「10 秒かかる status」を再現する形は機械の速さに依存して flaky になり、赤が
#   「またフレーキーか」と読まれて検出力を失う。シムが呼ばれたことも併せて確かめる
#   （呼ばれないまま緑になる形を残さない）。
#
# hook ごとに suite を分ける既存慣行（guard-checkout-restore / guard-pr-followup /
# guard-background-cwd）に合わせて 1 本立てる。
#
# run-all-required: no — jq / git 不在での skip を許容する（一時領域依存 suite の必須判断で名簿へ載せなかった側。既存の Bash ガード suite と同じ扱い）
# 空振り検出: 検査対象 hooks/guard-review-in-flight.sh を「exit 0 だけ」の空ファイルへ差し替えると (a)〜(m) の 188 件が赤になる（2026-09-18 実測。先頭は (a)「Edit が deny される」。対象の不在・無出力を「発火しないのが正しい」へ倒さないことの実測）。
# 空振り検出: 入口の「ファイルが無い」分岐を外した写しを与えると、(k)「判定ライブラリ不在の理由が違う」の 1 件だけが赤になる（2026-10-21 実測。成功 574。判定は deny のまま、針「ファイルがありません」が外れる。許可側へは倒さない）。
# 空振り検出: ignored 判定の rc 分岐で 127 を ignored 側へ畳む変異（tests/lib/review-write-scan.sh の `0) return 0` へ `127) return 0` を足す）を入れると (m)「check-ignore を起動できない回は ignored と読まずに deny」と (m)「Bash 経路でも check-ignore 不能なら deny」の 2 件が赤になる（2026-09-18 実測。判定の口が失敗した回を「ignored」へ畳むと許可側へ緩むため、起動不能を deny 側で固定している）。
# 変異検出（(n) 巡回カウンタ。2026-09-24 実測。scripts/mutation-harness.sh で 1 件ずつ作業ツリーの写しへ
# 適用 → 内容ハッシュで適用確認 → 本 suite。15 件すべて赤、誤検知確認 1 件は緑。数字は赤になった針の件数）:
#   lib: deny を pass へ倒す → 20。記録不在の警告を消す → 2。読めない記録を 0 巡として続行 → 2。
#   異なる HEAD でなく行数で数える → 1。prompt 中の ACK を部分一致で拾う → 1。セッション環境の ACK を
#   読む → 2。既定上限 2 を 3 へ → 18。off で畳み込み後の件数を読む → 1。コマンド位置を見ず末尾の語で
#   起動を判定 → 7。--dry-run を数える → 1。
#   hook: 隔離起動を数えない → 赤（記録が作られず (n8) で suite が止まる）。Bash 経路の配線を外す → 6。
#   ask の出口で警告を落とす → 1。無音の出口で警告を落とす（EXIT trap を外す）→ 15。レーン取得の後に
#   判定する → 6。
#   誤検知確認: deny 文の説明句（「<上限> 巡目の fix の後にレビューを重ねない」）を消す → 緑（文面の針は
#   案内の要所 = 巡目・bundle 統合・通過口だけに置いている）。
# 変異検出（(n13)〜(n16)。2026-09-24 実測。scripts/mutation-harness.sh、11 件すべて赤。数字は赤の針の件数）:
#   統合ブランチを除外しない → 2。記録を出力先（.review-in-flight.d/rounds）へ戻す → 赤（(n7) 以降で
#   suite が止まる）。ask の出口で記録する → 1。multi-agent.sh を --task review 明示時だけ数える → 13。
#   timeout / gtimeout を剥がさない → 2。制御の接頭辞を剥がさない → 2。行継続をつながない → 1。
#   --print-toolkit-root を数える → 1。multi-review.sh の巡回検査を外す → 3。multi-review.sh が
#   FF_REVIEW_ROUND_ACK を読まない → 2。
# 変異検出（停止文の差分の規模。Issue `#3254`。2026-12-16 macOS 実測。(n1)〜(n11) だけを残した写しで 3 件すべて赤、無変異は緑）:
#   停止文へ規模を添えない → 1、確認文へ規模を添えない → 1、差分が空でも規模の行を出す → 1。
# 変異検出（上限超過の確認。Issue `#3254`。2026-12-15 macOS 実測。scripts/mutation-harness.sh、2 件すべて赤、無変異は緑）:
#   通過口付きの起動を素通しする / 確認の時点で巡を記録する。
# 変異検出（2 巡目の fix。2026-09-24 実測。scripts/mutation-harness.sh、7 件すべて赤）: ask の出口で仮記録しない
#   → 1。PermissionDenied で仮記録を取り消さない → 1。ライブラリ不在の Bash 起動を無警告にする → 1。
#   multi-agent.sh の review 本体の巡回検査を外す → 4。記録を worktree ごとの git dir へ置く → 1（(n17)）。
#   環境代入を剥がさない → 3。
# 変異検出（(n19)。Issue `#2094`。2026-10-20 実測。1 件ずつ作業ツリーへ適用して本 suite、2 件すべて赤）:
#   rr_judge から rr_filter_lineage の呼び出しを外す → 3。祖先判定の失敗（rc 1 以外）も数えない側へ倒す → 1。
# 空振り検出: 巡回の記録が無い回を「0 巡」と見なして警告なしで通す変異（記録不在の rr_warn を消す）を入れると (n1) と (n11) の 2 件が赤になる（2026-09-24 実測。記録不在・読めない記録は判定不能 = 通す + 警告で固定し、黙って 0 巡から数えない）。
# 変異検出（(o) 節。2026-09-27 実測。scripts/mutation-harness.sh、26 件すべて赤。数字は赤の針の件数）:
#   字句解析: `#` を文脈なしでコメントにする（素朴な `#` 以降の除去）→ 4。コメント除去を外す → 4。
#   語分割で引用符を保たない → 11。走査: バイナリ判別を外す → 1。判定不能を常に止める → 3。
#   ファイル本文の判定不能を止める → 1。別ツリーのレビュー中の判定不能を止める → 2。本文が空・
#   コメントだけを通す → 3。本文全体の字句解析の失敗を通す → 1。`[[ ]]` / `(( ))` の比較を
#   リダイレクトと読む → 2。行コメントをマーカー走査から落とさない → 1。`$(…)` の切り出しで
#   本文の引用符を見ない → 1。`bash -n` を本文として読む → 2。override を入れ子の走査で上書き
#   させる → 1。ラッパのオプションを剥がさない → 2。
#   hook: 対象ツリーの推定を外す → 11。対象ツリーを常に cwd のツリーにする → 10。委譲レーンの
#   output-file による解放を外す → 1。git 走査で先行区間の cd を追わない → 1。
#   セルフレビュー後の追加 4 件（同日）: `$(…)` の閉じ括弧の直後を語頭とみなす → 2。関数定義の
#   名前と括弧を剥がさない → 1。レーンより古い結果でも委譲レーンを解放する → 2。行き先が不明な
#   cd を cwd と読む → 1。
#   Issue `#1935`（別 worktree に置かれたレーンの照合）: 別 worktree の置き場を読まない → 3。
#   置き場のレーンを対象ツリーと照合せずに数える → 2。対象ツリーの集合を cwd のツリーに戻す → 13。
# 空振り検出: 走査の針が当たらない入力（本文が空・コメントだけ / 本文全体の字句解析の失敗）を「書き込み無し」として通す変異（tests/lib/review-write-scan.sh の ws_judge_file_program の ws_fail の前に return 1 を置く）を入れると (o3) の「コメントだけの本文」「空の本文」「引用符が閉じない本文」が赤になる（2026-09-27 実測。字句解析の取りこぼしと区別できない入力を緑へ倒さない）。
# 空振り検出: ホスト環境へ解除変数（走行中ロックの ACK と hook 全体の SKIP。この実測は改名前の名前で行った）を置いたまま先頭の isolate_hook_env を外すと 238 件が赤、分離ライブラリの unset を外しても 238 件が赤（2026-09-28 実測、bundle `#1808`）。同じホスト環境でガード本体の最終 emit_deny の前に exit 0 を置く変異は 228 件赤 — 分離が本物の deny 退行を隠さない。
# 空振り検出: (p) 節と (n20)（Issue `#2271`。2026-10-26 に WSL で実測、変異なしは 599 件緑）。hooks.json の PreToolUse から onFailure: block を消す → 1 件赤。PreToolUse の timeout を 10 へ戻す → 1 件赤。SubagentStop へ onFailure を足す → 1 件赤。hook の `trap ff_on_exit EXIT` を外す → (p) の exit 2 / exit 3 と (n) 節の巡回の記録が赤になり suite が (n) 節で止まる（計 24 件）。巡回の後始末の配線（ROUND_FINISH_ARMED=1）を外す → (n) 節で 20 件赤のうえ停止。差し込みの錨（ASDD ゲートの注記行）を書き換える → 2 件赤（錨が見つからない回を緑へ倒さない）。異常終了の告知（判定不能の systemMessage）を消す → 3 件赤（黙って通す形を緑へ倒さない）。異常終了の回の巡の記録（trap 内の review_round_commit）を外す → (n20) の 1 件赤。
# 空振り検出: (o6c) の --agent-id 形の取り出し（Issue `#3293`）。2026-12-20 に WSL で実測、変異なしは 938 件緑。tests/lib/review-write-scan.sh の ws_judge_toolkit_extract から --agent-id / --agent-id= の 2 分岐を外す（--agent-id が `-` 始まりの判定不能へ落ちる）→ 「--agent-id <id> / --agent-id=<id> の取り出しを委譲レーン残存中でも通す」の 1 件赤（937/1）。ツリー内出力・値欠け・位置違いの deny 3 件は同じ変異でも緑のまま — 分岐を足しても許可側へ緩まないことの対照。
# 空振り検出: (n23) 読むだけのコマンドを巡に数えない（Issue `#3305`）。2026-12-21 に WSL で scripts/mutation-harness.sh により実測、変異なしは 1113 件緑、64 件すべて赤（数字は赤の件数）。tests/lib/review-round-counter.sh の区間分割を引用符を見ない素朴な分割へ戻す → 70。`--extract-subagent-response` を除外から外す → 10。`bash -n` の構文検査を数える → 7。閉じない入力で素朴な分割へ戻さない → 1。heredoc の opener を数えない → 46。heredoc の本文を落とす → 1。二重引用符の中の `$(` をコードへ戻さない → 1。引用符の中の改行で区間を分ける → 25。二重引用符と `$'…'` の中の `\` を見ない → 48。単一引用符を追わない → 46。二重引用符の中のバッククォートをコードへ戻さない → 1。語頭の `#` をコメントとして読まない → 38。語頭でない `#` もコメントとして読む → 1。`)` の直後の `#` で素朴な分割へ戻さない → 1。heredoc の終端を前後の空白を落として比べる → 26。`<<-` の終端で行頭のタブを除かない → 42。`$((…))` の中の `<<` を heredoc と読む → 42。二重引用符の中の `$((…))` の `<<` を heredoc と読む → 40。語頭の `((…))` の中の `<<` を heredoc と読む → 39。算術の閉じ方の先読みで括弧の深さを見ない → 38。閉じ方を確かめずに `$((` / `((` を算術とみなす → 29。行末の `\` で次の行とつながない → 28。読む前に行末の `\` でつなぐ（コメントの中も継続と読む） → 1。引用符の中から始まる引数の語もオプションとして読む → 20。引用符の外の `$(…)` / `${…}` / バッククォートの中の語をオプションとして読まない → 11。引用符・コメントの中身を出さない → 25。単一引用符の中身を出さない → 16。二重引用符と `$'…'` の中身を出さない → 5。コメントの中身を出さない → 4。引用符・コメントの最初の区切りより前も判定する → 52。`$(…)` とバッククォートの後で二重引用符へ戻った部分を、区切りの後ろとして判定する → 33。バッククォートの後で二重引用符へ戻った部分だけを、区切りの後ろとして判定する → 18。中身をバックスラッシュ 1 つの `\|` でも分ける → 19。中身の `|` の直前のバックスラッシュの数を見ない（`\\\|` でも分けない） → 2。中身をエスケープした `;` / `&` でも分けない → 1。素朴な分割（旧実装）が起動と読まない入力も数える → 30。中身の行で読んだ ACK を、素朴な分割での判定へ持ち越す → 1。中身の素の名前（パスもシェルも無い）も起動と読む → 25。中身の行をコードの区間として判定する → 33。中身のシェル経由の素の名前を起動と読まない → 1。引数の `$'…'` を単一引用符として読む → 1。引数の `$'…'` の中の `\` を見ない → 1。引数の `$(` の中の引用符を追う → 12。引数の `(`（`<(…)`）の中の引用符を追う → 3。引数のバッククォートの中の引用符を追う → 1。引数の閉じない `${` の中の引用符を追う → 1。引数の `$(…)` / `(…)` の中の `(` で深さを増やさない → 1。引数の `$(…)` / `(…)` の `)` で深さを減らさない（閉じても値の中のままとする） → 10。引数の閉じない `${` の中の `(` でも深さを増やす → 1。引数の `$(…)` / `(…)` の中の `{` でも深さを増やす → 1。引数の `$(…)` / `(…)` の中の `}` でも深さを減らす → 1。引数の `$(…)` などの中の引用符を追わない（引用符の中の括弧も数える） → 3。引数の `$(…)` などの中の単一引用符を閉じない → 1。引数の `$(…)` などの中の二重引用符を閉じない → 5。引数の `$(…)` などの中の二重引用符の中の `\` を見ない → 1。引数の `$(…)` が閉じた後、入る前の二重引用符へ戻らない → 6。引数のバッククォートが閉じても値の中のままとする → 1。起動と読んだ区間の値が閉じなくても読み直さない → 12。値が最後まで閉じない印を立てない → 12。起動と読んだ区間の値が閉じない印を読み直しへ渡さない → 12。読み直しを引用符を保つ区間で行う（素朴な分割を使わない） → 18。読み直しでも引数の引用符を追う → 12。読み直しの前の ACK を持ち越す → 1。読み直しでどの語もオプションとして読まない → 12。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: hooks/guard-review-in-flight.sh hooks/check-review-roster-drift.sh hooks/hooks.json
# run-all-depends: hooks/asdd-hook-gate.sh hooks/asdd-feature.mjs scripts/asdd/config.mjs
# run-all-depends: scripts/check-review-roster-drift.sh
# run-all-depends: scripts/multi-review.sh scripts/multi-agent.sh scripts/lib/multi-agent-*.sh scripts/review-evidence.py
# run-all-depends: scripts/adapters/ scripts/agent-config.yaml scripts/perspectives/
# run-all-depends: scripts/lib/stop-block*.sh scripts/lib/l4-declarations.tsv
# run-all-depends: tests/lib/review-*.sh tests/lib/heredoc-strip*.sh tests/lib/git-isolated.gitconfig
# run-all-depends: tests/lib/adapter-env-isolation.sh tests/lib/asdd-gate-drain.sh tests/lib/crlf-jq-shim.sh
# run-all-depends: tests/lib/multi-agent-sources.sh tests/lib/git-fixture.sh
# run-all-depends: tests/lib/suite-cases.sh
# run-all-depends: scripts/lib/knowledge-read-acl.ps1
# run-all-depends: scripts/lib/wsl-notice.sh
# run-all-not-depends: scripts/templates/codex-review.sh hook に判定させるコマンド文字列の中の名前（シムは実行しない）
# run-all-not-depends: scripts/mutation-harness.sh 説明の言及（変異の実測に使った道具）
# run-all-not-depends: /README.md fixture のリポジトリ内のファイル名（hook に判定させるコマンドの対象）
# run-all-not-depends: docs-template/README.md fixture のリポジトリ内の README.md の名前（プラグインの README は読まない）
# run-all-not-depends: tests/github-input-release/fixtures/log.txt hook に判定させるコマンド文字列の中の名前
# run-all-not-depends: mcp/.gitignore fixture のリポジトリに作る .gitignore の名前
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$PLUGIN_ROOT/hooks/guard-review-in-flight.sh"
# ホスト環境の解除変数・テストシーム（hook 実装とその参照先が読む FF_* / CLAUDE_*）を
# 先頭で 1 回落とす。ケース固有の `NAME=v bash "$TARGET"` はこの後に代入として届く（Issue `#1808`）。
# shellcheck source=../lib/adapter-env-isolation.sh
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
isolate_hook_env "FF_DEV_TOOLKIT_SKIP FF_REVIEW_LOCK_ACK" "$TARGET"
# ASDD ゲートが早期終了する経路でも stdin を読み切ることを測る共有ヘルパー
# shellcheck source=../lib/asdd-gate-drain.sh
. "$SCRIPT_DIR/../lib/asdd-gate-drain.sh"
# shellcheck source=../lib/crlf-jq-shim.sh
. "$SCRIPT_DIR/../lib/crlf-jq-shim.sh"
HOOKS_JSON="$PLUGIN_ROOT/hooks/hooks.json"
MULTI_AGENT="$PLUGIN_ROOT/scripts/multi-agent.sh"

[ -f "$TARGET" ] || { echo "✗ guard-review-in-flight.sh が見つかりません: $TARGET" >&2; exit 1; }
[ -f "$HOOKS_JSON" ] || { echo "✗ hooks.json が見つかりません: $HOOKS_JSON" >&2; exit 1; }
[ -f "$MULTI_AGENT" ] || { echo "✗ multi-agent.sh が見つかりません: $MULTI_AGENT" >&2; exit 1; }
# 本文の針（関数の有無・切り出し）は入口と構成ファイル（scripts/lib/multi-agent-*.sh）の
# 全部へ掛ける。multi-agent.sh は本体を構成ファイルへ分けて開始時に source する（ADR-075）ので、
# 入口だけを読むと関数が見つからない。
# shellcheck source=../lib/multi-agent-sources.sh
. "$PLUGIN_ROOT/tests/lib/multi-agent-sources.sh"
ma_sources_load "${MULTI_AGENT%/*}"
# 巡回カウンタ（(n) 節）の入力をホストの環境から隔離する。(a)〜(m) は巡回上限と直交する契約
# （凍結・dirty・レーン）を測るので上限を 0（無効）へ固定し、(n) だけが区間ごとに外して
# 既定値で測る。有効のままだと、レーンを消すたびに「記録が無い」警告が無音の針へ混ざる。
unset FF_REVIEW_ROUND_ACK FF_JEV_MODE
export FF_REVIEW_ROUND_LIMIT=0
if ! command -v jq >/dev/null 2>&1; then
  echo "○ skip: jq が見つからないためスキップ（guard-review-in-flight は未検査のままです）"
  exit 0
fi
if ! command -v git >/dev/null 2>&1; then
  echo "○ skip: git が見つからないためスキップ（guard-review-in-flight は未検査のままです）"
  exit 0
fi

# fixture リポジトリの identity を呼び出し元へ漏らさない
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
# 単体実行時も開発者のグローバル／システム git 設定および既定の $XDG_CONFIG_HOME/git/ignore
# （特に core.excludesFile の *~ が git check-ignore のチルダ検査へ漏れる事象）を遮断する（ACE-2852-1）。
# lib 不在の単独コピー時のみ /dev/null へフォールバックする（その場合は useConfigOnly / excludesFile=/dev/null は掛からない）。
export GIT_CONFIG_NOSYSTEM=1
if [ -r "$SCRIPT_DIR/../lib/git-isolated.gitconfig" ]; then
  export GIT_CONFIG_GLOBAL="$SCRIPT_DIR/../lib/git-isolated.gitconfig"
else
  export GIT_CONFIG_GLOBAL=/dev/null
fi

# rc=0 でも -d を検査する — 2>&1 の合流は「成功 + stderr 警告」の環境で変数へ
# 警告文が混入し、以後の処理が原因不明の失敗に化けるため。
if _ff_mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-guard-rif.XXXXXX" 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  # 物理パスへ正規化する（macOS の $TMPDIR は /var → /private/var の symlink で、
  # git rev-parse --show-toplevel が返す root と文字列比較できなくなる）
  TEST_TMP="$(cd "$_ff_mktemp_out" && pwd -P)"
else
  echo "○ skip: 一時ディレクトリを作成できません（guard-review-in-flight は未検査のままです）: $_ff_mktemp_out"
  exit 0
fi
REACHED_END=0
# (h16) が背景で起こす hook の PID と、そのシムを解放する合図ファイル。中断
# （SIGINT / SIGTERM / 想定外の set -e 終了）で置き去りにすると、子は消えた合図ファイルを
# 待ち続ける。cleanup から解放 → 短い待ち → kill の順で必ず終わらせる。
SLOW_HOOK_PID=""
SLOW_GIT_RELEASE=""
reap_slow_hook() { # 解放して終わらせる。<期限内に終わったか> を rc で返す
  local w=0
  [ -n "$SLOW_HOOK_PID" ] || return 0
  [ -n "$SLOW_GIT_RELEASE" ] && : > "$SLOW_GIT_RELEASE" 2>/dev/null
  while kill -0 "$SLOW_HOOK_PID" 2>/dev/null && [ "$w" -lt 100 ]; do
    sleep 0.1
    w=$((w + 1))
  done
  if kill -0 "$SLOW_HOOK_PID" 2>/dev/null; then
    kill -TERM "$SLOW_HOOK_PID" 2>/dev/null || true
    wait "$SLOW_HOOK_PID" 2>/dev/null || true
    SLOW_HOOK_PID=""
    return 1
  fi
  SLOW_HOOK_RC=0
  wait "$SLOW_HOOK_PID" 2>/dev/null || SLOW_HOOK_RC=$?
  SLOW_HOOK_PID=""
  return 0
}
SLOW_HOOK_RC=0
cleanup() {
  local rc=$?
  reap_slow_hook >/dev/null 2>&1 || true
  cd /
  rm -rf "$TEST_TMP"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ guard-review-in-flight: 最後まで到達しませんでした" >&2
    rc=1
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM

PASS=0
FAIL=0
ok() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

REPO="$TEST_TMP/repo"
ff_git_fixture_init "$REPO" "guard-review-in-flight-test" "test@example.com" \
  || { echo "○ skip: git fixture を作れません（guard-review-in-flight は未検査のままです）"; REACHED_END=1; exit 0; }
git -C "$REPO" config commit.gpgsign false
mkdir -p "$REPO/src"
printf 'base\n' > "$REPO/src/app.txt"
# 出力先の無視は**アンカー付き**（先頭 `/`）で書く。素の `.review-results/` は任意の
# 深さの同名ディレクトリに当たるので、「出力先だから免除された」のか「gitignore 済み
# だから免除された」のかを区別できなくなる（Issue `#1756` で ignored も免除側へ入った）。
# アンカー付きなら `src/.review-results/` は ignored でないツリー内のパスとして残り、
# (h15) の錨の針が成立する。
printf '/.review-results/\nbuild/\ncache/\n' > "$REPO/.gitignore"
# ignore パターン（`build/`）に当たる **tracked** なファイルを 1 つ置く。`git check-ignore`
# が index を見る（= tracked なら「ignored ではない」と答える）ことに (m) の判定が依存して
# いるので、その依存を fixture で持つ。
# `build/` は**丸ごと ignored のまま**にして、tracked な針は別の ignored ディレクトリ
# （`cache/`）へ置く。`build/` の中に tracked を混ぜると `rm -rf build/` が tracked を
# 巻き込む形になり、「ignored なディレクトリごと消す」の許可検査と主題が混ざる。
#
# **`$REPO/build` はディスク上に実在させる（この mkdir が必要）。** `git check-ignore` は
# 素のディレクトリ名を、それが実在するときだけ ignored と答える。この mkdir を落とすと
# `rm -rf build/` の許可検査が黙って deny 側へ倒れる（fixture と検査の結合点）。
mkdir -p "$REPO/build" "$REPO/cache"
printf 'tracked\n' > "$REPO/cache/keep.txt"
git -C "$REPO" add -A
git -C "$REPO" add -f "$REPO/cache/keep.txt"
git -C "$REPO" commit -qm init

LOCK_DIR="$REPO/.review-results"
LOCK="$LOCK_DIR/.review-in-flight"
# fixtureも空rootを同じhelperで初期化する。未標識の旧成果物を自動採用しない。
# shellcheck source=../../scripts/lib/multi-agent-boundary.sh
. "$PLUGIN_ROOT/scripts/lib/multi-agent-boundary.sh"
ff_review_output_prepare "$REPO" "$LOCK_DIR" false review >/dev/null

# 生存 PID として自分自身を使う（kill -0 が必ず通る）。stale 側は「割り当てられて
# いない PID」を探して使う — 固定値だと環境によっては実在してしまう。
LIVE_PID=$$
DEAD_PID=0
for candidate in 99991 99992 99993 65533 65534; do
  if ! kill -0 "$candidate" 2>/dev/null; then
    DEAD_PID="$candidate"
    break
  fi
done
if [ "$DEAD_PID" -eq 0 ]; then
  echo "○ skip: 生存していない PID を確保できません（guard-review-in-flight は未検査のままです）"
  REACHED_END=1
  exit 0
fi

write_lock() { # <pid> [経過秒（既定 42）]
  printf 'pid=%s\ntask=review\nhead=abcdef1234567890\nstarted=2026-09-10T00:00:00Z\nstarted_epoch=%s\nperspectives=code-review,security\n' \
    "$1" "$(($(date -u +%s) - ${2:-42}))" > "$LOCK"
}
clear_lock() { rm -f "$LOCK"; }

# C（サブエージェント経路のレーン）の操作。hook が置く実体をテスト側から直接触るのは
# 「何本残っているか」を数える 1 点だけで、開け閉めは必ず hook 経由で行う。
LANE_DIR="$LOCK_DIR/.review-in-flight.d"
clear_lanes() { rm -rf "$LANE_DIR"; }
lane_count_for_key() { # <鍵（tool_use_id）> このケースが開いたレーンだけを数える
  local n=0
  n="$(ls -1 "$LANE_DIR/$1".*.lane 2>/dev/null | grep -c . 2>/dev/null)" || n=0
  printf '%s' "${n:-0}" | tr -d '[:space:]'
}
lane_count() {
  # grep -c はパイプを最後まで読むので書き手へ SIGPIPE を投げない（run-all の禁止形を避ける）。
  # 0 件のとき grep -c は rc=1 を返すので、set -e / pipefail 下では明示的に受ける。
  local n=0
  n="$(ls -1 "$LANE_DIR"/*.lane 2>/dev/null | grep -c . 2>/dev/null)" || n=0
  printf '%s' "${n:-0}" | tr -d '[:space:]'
}
age_lanes() { # <何秒前に開いたことにするか>
  local f base
  base="$(($(date -u +%s) - $1))"
  for f in "$LANE_DIR"/*.lane; do
    [ -f "$f" ] || continue
    sed "s/^started_epoch=.*/started_epoch=${base}/" "$f" > "$f.tmp" && mv "$f.tmp" "$f"
  done
}

OUT=""
RC=0
MESSAGE=""
DECISION=""
REASON=""

run_hook() { # <json> [env "NAME=VALUE [NAME2=VALUE2 ...]"]
  local json="$1" extra_env="${2:-}"
  RC=0
  if [ -n "$extra_env" ]; then
    # shellcheck disable=SC2086 # 空白区切りで複数の環境代入を渡す（値に空白は含めない）
    OUT="$(printf '%s' "$json" | env $extra_env bash "$TARGET" 2>/dev/null)" || RC=$?
  else
    OUT="$(printf '%s' "$json" | bash "$TARGET" 2>/dev/null)" || RC=$?
  fi
  MESSAGE="$(printf '%s' "$OUT" | jq -r '.systemMessage // empty' 2>/dev/null || true)"
  DECISION="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)"
  REASON="$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty' 2>/dev/null || true)"
}

edit_json() { jq -n --arg d "$REPO" \
  '{tool_name: "Edit", tool_input: {file_path: "src/app.txt", old_string: "a", new_string: "b"}, cwd: $d, hook_event_name: "PreToolUse"}'; }
bash_json() { jq -n --arg c "$1" --arg d "$REPO" \
  '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d, hook_event_name: "PreToolUse"}'; }
agent_json() { # <subagent_type> [tool_name] [tool_use_id] [isolation]
  jq -n --arg s "$1" --arg d "$REPO" --arg t "${2:-Agent}" --arg u "${3:-}" --arg iso "${4:-}" \
  '{tool_name: $t, tool_input: ({subagent_type: $s, description: "review", prompt: "review the diff"}
      + (if $iso == "" then {} else {isolation: $iso} end)), cwd: $d, hook_event_name: "PreToolUse"}
   + (if $u == "" then {} else {tool_use_id: $u} end)'; }
# 汎用 `subagent_type` + 任意の prompt（委譲レビューの識別を測るため）。
generic_agent_json() { # <prompt> [tool_use_id] [subagent_type]
  jq -n --arg d "$REPO" --arg p "$1" --arg u "${2:-}" --arg s "${3:-general-purpose}" \
  '{tool_name: "Agent", tool_input: {subagent_type: $s, description: "delegated", prompt: $p},
    cwd: $d, hook_event_name: "PreToolUse"}
   + (if $u == "" then {} else {tool_use_id: $u} end)'; }
subagent_start_json() { # <agent_type> [agent_id]
  jq -n --arg d "$REPO" --arg t "$1" --arg a "${2:-agent-1}" \
  '{hook_event_name: "SubagentStart", cwd: $d, agent_id: $a, agent_type: $t}'; }
subagent_stop_json() { # <agent_type> [agent_id]
  jq -n --arg d "$REPO" --arg t "$1" --arg a "${2:-agent-1}" \
  '{hook_event_name: "SubagentStop", cwd: $d, agent_id: $a, agent_type: $t, stop_hook_active: false}'; }
# 呼び出し元（そのツールを実行しているエージェント）の agent_type を載せた Edit。
# PreToolUse の共通部は「これから起動する側」ではなく「呼んでいる側」の id / type を持つ。
edit_json_as() { # <呼び出し元の agent_type>
  jq -n --arg d "$REPO" --arg a "$1" \
  '{tool_name: "Edit", tool_input: {file_path: "src/app.txt", old_string: "a", new_string: "b"},
    cwd: $d, hook_event_name: "PreToolUse", agent_id: "caller-1", agent_type: $a}'; }
permission_denied_json() { jq -n --arg d "$REPO" --arg s "$1" --arg u "$2" \
  '{tool_name: "Agent", tool_use_id: $u, hook_event_name: "PermissionDenied", reason: "user declined", cwd: $d,
    tool_input: {subagent_type: $s, description: "review", prompt: "review the diff"}}'; }

assert_deny() { # <label>
  if [ "$RC" -eq 0 ] && [ "$DECISION" = "deny" ]; then ok "$1"; else bad "$1: exit=$RC decision=[$DECISION] out=[$OUT]"; fi
}
assert_ask() { # <label>
  if [ "$RC" -eq 0 ] && [ "$DECISION" = "ask" ]; then ok "$1"; else bad "$1: exit=$RC decision=[$DECISION] out=[$OUT]"; fi
}
assert_silent() { # <label>
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then ok "$1"; else bad "$1: exit=$RC out=[$OUT]"; fi
}
assert_warn_only() { # <label>
  if [ "$RC" -eq 0 ] && [ -n "$MESSAGE" ] && [ -z "$DECISION" ]; then ok "$1"; else bad "$1: exit=$RC decision=[$DECISION] out=[$OUT]"; fi
}

# shellcheck source=../lib/suite-cases.sh
. "$SCRIPT_DIR/../lib/suite-cases.sh"
suite_cases_source "$SCRIPT_DIR/cases" lock-and-lanes.sh
suite_cases_source "$SCRIPT_DIR/cases" host-delegation-and-roster.sh
suite_cases_source "$SCRIPT_DIR/cases" bash-write-scan.sh
suite_cases_source "$SCRIPT_DIR/cases" bash-and-edit-boundaries.sh
suite_cases_source "$SCRIPT_DIR/cases" script-scan-regressions.sh
suite_cases_source "$SCRIPT_DIR/cases" review-rounds.sh
suite_cases_assert_all_sourced "$SCRIPT_DIR/cases"

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✗ guard-review-in-flight: ${FAIL} 件失敗（成功 ${PASS} 件）" >&2
  REACHED_END=1
  exit 1
fi
echo "✅ guard-review-in-flight: all ${PASS} checks passed"
REACHED_END=1
exit 0
