# マージ直前のゲート — checks の分岐とゲート実測鮮度（`finish.sh precheck` の出力の読み方）

`/close-issue` 手順 7 の詳細。判定そのものは `scripts/finish.sh precheck` が行い（実体は `scripts/check-merge-freshness.sh` と `gh pr checks`）、本文は `FRESH_STATUS` / `RERUN_FULL_GATE` で分岐するだけを持つ。`FRESH_STATUS=2`（判定不能）が出た回、または分岐の根拠を確かめたい回に読む。

<!--1d51d61fe9bb3156-->
MCP: 取得値: MCP の同じ PR の title/body/全 commits/closingIssuesReferences/statusCheckRollup と全 threads。形式: 完全 raw JSON と checks-retry attempt / after-checks cursor / 別取得 after-threads。渡し先: finish.sh precheck --github-input /absolute/index.json の同じ実行へ渡す。checks 取得不能を [] にしない。不足時: MCP 必須不足は operation / field / page を示して停止。

### 1b. PR 本文中の closing keyword 参照の扱い（`CLOSES_TEXT_ONLY=`）

- コード span・コードブロック・HTML コメント内の closing keyword 引用（`CLOSES_TEXT_ONLY_KIND=quoted`）は `CLOSES=` や `AC_UNCHECKED=` へ混ぜず、案内用の info を出してそのまま継続する。
- 散文や引用ブロック（`blockquote`）内の意図しない closing keyword 参照（`CLOSES_TEXT_ONLY_KIND=prose` / `both`）も `CLOSES=` や `AC_UNCHECKED=` へ混ぜない一方、書き誤りまたは独立行宣言の書き漏れとして `PRECHECK=blocked`（rc 1）で止める。閉じる対象なら独立行の `Closes #N` へ移し、非対象なら closing keyword を外すか `Refs` 形式へ直してから再実行する。

### 1c. 同じ Issue を参照する別の open PR の一覧出力（`OTHER_OPEN_PRS_STATUS=`）

同じ Issue に対して別 PR に一本化済み・並行作業中の PR が残っている状態を見落とさないため、precheck は対象 Issue（`CLOSES` ∪ `REFS`）を参照する**自分以外の open PR** を照会して一覧出力する（実体: `scripts/lib/finish-precheck-other-open-prs.sh`）。

| 出力 | 意味 |
| --- | --- |
| `OTHER_OPEN_PRS_STATUS=none / found / unverified` | 照会結果。`none` は 0 件確認済み、`found` は 1 件以上検出、`unverified` は照会失敗・不正応答・上限 100 件到達・`--github-input` 側の未提供または未完（`last:false` / 非 200） |
| `OTHER_OPEN_PRS_COUNT=<件数>` | 検出件数（`none` / `found` / 上限到達や `last:false` で一部検出できた回） |
| `OTHER_OPEN_PR=#<PR番号>\t<参照Issue,...>\t<headRefName>\t<件名>` | 検出した別 open PR ごとに 1 行（PR 番号昇順） |
| `OTHER_OPEN_PRS_REASON=<理由>` / `OTHER_OPEN_PRS_REPORT=<報告行>` | `found` / `unverified` の要約。`unverified` は stdout・stderr の両方に「未確認」を明示し、0 件として黙って通さない |

`gh pr list` が GraphQL 利用不可（HTTP 403）で失敗した回は REST API の open PR 一覧へフォールバックし、本文・タイトル・ブランチ名から検出できた PR を出しつつ、サイドバー手動リンク（`closingIssuesReferences`）が取得できないため `OTHER_OPEN_PRS_STATUS=unverified`（「未確認」）にする（REST も失敗した回、および一覧に不正要素が含まれる回も `unverified`）。

<!--8ccb441a4c83640d-->
MCP: 取得値: MCPのopen PR配列（number/title/body/headRefName/closingIssuesReferences）。形式: `finish.precheck.open-prs`（`state:"open"`）raw JSON。渡し先: `finish.sh precheck --github-input /absolute/index.json`。不足時: 未提供・未完は `OTHER_OPEN_PRS_STATUS=unverified`（「未確認」）として 0 件へ倒さない。

なお、閉じられた PR を開き直す直前にも、`hooks/guard-issue-collision.sh` が最後の close コメントの要約と同じ Issue を参照する別の open PR を止めずに通知する（区間先頭の `FF_ISSUE_COLLISION_ACK=1` で抑止可能。照会失敗・解析不能・上限到達時は「未確認」と出す）。

### 2. closing keyword 抵触検査の分岐（Refs 運用の Issue がある場合）

`gh pr view --json closingIssuesReferences` は PR 本文しか見ない（コミットメッセージは見ない）ため、`Refs #N` を本文に書いた PR でもコミット件名の `fix: #N` でマージ時に Issue が閉じる。検出されるのは **closing keyword と Issue 参照が隣接している場合のみ**（「どこかに keyword、どこかに番号」で判定すると、ほぼ全ての PR で発火してゲートが無視されるようになる）。2a と 2b の両方が要るのは、コミット件名・本文は**書き換えられない**からで、2a だけを条件にするとコミット由来の抵触は改題では解消できず永久に赤になる。

<!--f18ccdd463e3c0b5-->
MCP: 取得値: MCP の同じ PR の title/body/全 commits/closingIssuesReferences/statusCheckRollup と全 threads。形式: 完全 raw JSON と checks-retry attempt / after-checks cursor / 別取得 after-threads。渡し先: finish.sh precheck --github-input /absolute/index.json の同じ実行へ渡す。checks 取得不能を [] にしない。不足時: MCP 必須不足は operation / field / page を示して停止。

#### 2a. 供給源のスキャン

**抵触があった場合、既定のマージ経路（`--subject` / `--body` を省略する形）は安全ではない。** origin ごとの対応:

| origin | 対応 |
| --- | --- |
| `title` のみ（`KEYWORD_GATE=conflict-title`） | `gh pr edit "${PR_NUMBER}" --title "<Issue 参照を含まない件名>"` で改題し、**手順 1 から再実行する**（script は rc 1 で止まる） |
| `commit:<sha>` / `commit-body:<sha>` を含む（`conflict-commit`） | コミットは書き換えられない。2a では止めず、マージ時の件名・本文を 2b で検査し、2b の結果をマージの条件にする。`--subject` / `--body` を省略した回は、本文の Issue 参照が Refs だけなら script が既定値を組み立てる（2b の「既定値の組み立て」）。`KEYWORD_SUGGEST` は改題案または本文の書き換え案。**`--merge-method merge` の回だけは 2a で止める**（下の「マージ方式の明示」） |

<!--4ba6c6a7db37429b-->
MCP: 取得値: MCP のPR title/headRefOid。形式: 新 title 原文の構造化引数。渡し先: update_pull_request.title → fresh GET → precheck。不足時: MCP 必須不足は operation / field / page を示して停止。

**2a の抵触で無条件に停止しない**のはこのためで、script は `NON_TITLE_CONFLICTS`（title 以外の抵触数）で分岐する。`KEYWORD_INSPECTED` は実際に検査した行数で、完了報告へ転記する（上流の commits が切り詰められていれば script が検査不成立で止まる）。

#### 2b. 実際に渡す squash メッセージの検査（マージの条件）

`--subject` と `--body` を両方明示した squash merge のメッセージは**その 2 つだけで決まる**（コミットメッセージは畳み込まれない。実測で確認済み）。片方でも省略すると、リポジトリ設定（`squash_merge_commit_title` / `squash_merge_commit_message`）に応じて PR タイトルやコミットメッセージが供給源になる。だから Refs 運用では両方を渡す（明示するか、下の既定値を script に組み立てさせる）ことが既定で、どちらにも当たらない回の script は `MERGE_MESSAGE_GATE=required` で止まる。

**既定値の組み立て**: 次をすべて満たす回は、`--subject` / `--body` を省略しても止めず、script が既定値を組み立てて 2b を当てる。

- PR 本文の Issue 参照が Refs だけ（Closes 群が空で、散文の closing keyword も無い）
- 2a が `KEYWORD_GATE=conflict-commit`（コミット由来の抵触。PR タイトル自体の抵触は含まない）
- マージ方式が squash（既定）

既定の件名は PR タイトル + ` (#<PR番号>)`、既定の本文は PR 本文から引用領域（コードブロック・コード span・HTML コメント）を除いた可視行のうち Refs 参照を含む行を、出現順に改行で連ねたもの（前後の空白だけを除き、行頭の `- ` や `> ` は残す。行内のコード span は可視行では消えるので、そのまま写したい本文は明示する）。PR タイトルが空・Refs 行が 0 件の回は組み立てず、理由を 1 行で名指しして明示を求める。使った回は `MERGE_MESSAGE_SOURCE=default` と、既定値を使った旨の 1 行（stderr）が出る。既定値が 2b に抵触する回（PR タイトルとコミットの両方が抵触するなど）は `MERGE_MESSAGE_GATE=conflict` で従来どおり止まり、停止理由は既定のメッセージが抵触したと名指しするので、`--subject` / `--body` を明示して（タイトルが抵触するなら改題でもよい）再実行する。PR タイトルだけが抵触する（`conflict-title`。改題で消せる）回、本文に Closes がある（Closes と Refs の併用、または散文の closing keyword）回、merge commit 方式の回、抵触が無い（`KEYWORD_GATE=ok`）回は組み立てず、従来どおり明示を求める。明示した `--subject` / `--body` は既定値より優先する。

検査を通った文字列は script が `MERGE_COMMAND` へ引用して載せる — **文字列を打ち直さずそのまま手順 7 へ持ち越す**（`--subject` のコピペこそが実際の再発経路。人が打ち直した時点で、そこが検査とマージの間の継ぎ目になり 2b は何も保証しなくなる）。

<a id="merge-method"></a>

#### マージ方式の明示（`--merge-method squash|merge`）

既定は squash で、省略した呼び出しは従来どおり `--squash` を生成する。develop の履歴を残して main へ release するなど、導入先の規約が merge commit を求める回は、**手順 1 と手順 7 の precheck の全実行へ** `--merge-method merge` を足す（途中で方式を変えない）。生成コマンドは `--squash` の代わりに `--merge` を載せ、照合済み先端の `--match-head-commit`、2b が検査した `--subject` / `--body`、`--delete-branch` / separate-cleanup の条件はそのまま保つ。出力の `MERGE_METHOD=squash|merge` で実際の方式を確かめ、生成コマンドの方式だけを手で書き換えない（方式を直すときは precheck から回し直す）。

値は `squash` / `merge` の 2 つだけで、`rebase`（件名・本文を運べない）・大文字・空値・2 回目の指定（同じ値でも）は、PR を読む前に rc 2 で拒否する。

merge commit 方式では各コミットがそのまま base へ載る。Refs 運用の Issue をコミットの closing keyword が閉じる（`KEYWORD_GATE=conflict-commit`）回は、merge commit の件名・本文をどう明示しても閉じる経路が残るため、2b を通っても `PRECHECK=blocked`（rc 1）で止まる。方式を squash へ戻すか、Issue 参照を含まないコミットへ積み直してから再実行する。抵触が無い回も、Refs 運用では `--subject` / `--body` の両方明示（2b）が必須のまま。

### 2c. 返信の無いレビュースレッド（自動レビュー bot の inline を含む）

`/multi-review` → `/close-issue` → `gh pr merge` のチェーンは、PR に付いた自動レビュー bot（GitHub の Codex connector 等）の inline コメントをどこでも読まなかった。bot は PR 作成・push の数分〜十数分後にレビューを付け、`/multi-review` とは別の指摘を出すので、読まずにマージすると P1 が未反映のまま残り、follow-up の 1 サイクル（起票 → PR → レビュー → マージ）が増える（導入先で 3 回実測。気づいたのはいずれもマージ後の `/ace-curate` の報告）。

<!--e3ebf611fcb7a6e4-->
分類: 非操作: 過去のレビュー読込漏れの説明。MCP merge 指示ではなく、次の thread 照合を省略しない理由

script は checks の待機の**後**（マージ直前）に GraphQL `reviewThreads` を全ページ読み、**未返信のスレッド**を列挙する。早すぎる確認の 0 件を「指摘なし」と読まないため、読む時点はここに固定する（PR 作成直後に読み直さない）。

Claude Code クラウドで GitHub GraphQL が 403 の場合は、同じ github.com の PR を REST で取得し、既存の precheck 判定に渡す。
`PRECHECK_GITHUB_SOURCE=ccr-rest`、`PR_BASE_OID`、PR タイトルと本文の `PR_METADATA_SHA256` を出す。
CCR 経路は全レビューコメントとスレッドをマージ候補の表示直前にも照合し、未解決や欠落があれば止まる。手動の Issue リンクはタイムラインの追加・解除を順に適用し、残ったリンクの対象を REST で確認する。リンク先を特定できない履歴やゲート鮮度の判定に必要な情報が欠けた場合も候補を出さない。

| 出力 | 意味 |
| --- | --- |
| `REVIEW_THREADS_SOURCE=graphql / ccr-rest / unavailable` | 取得経路。取得失敗・解釈不能・取得範囲不明なら `unavailable`（rc 2）。総数・件数は出さない |
| `REVIEW_THREADS=<総数>` / `REVIEW_THREADS_UNANSWERED=<件数>` | 総数と未返信の件数 |
| `REVIEW_THREADS_UNRESOLVED=<件数>` | CCR 経路での未解決件数。1 件以上で停止する |
| `REVIEW_THREAD=<id>\t<path>:<line>\t<起点の author>\t<current\|outdated>\t<本文の先頭 60 字>` | 未返信 1 件につき 1 行。`<id>` は GraphQL の `PullRequestReviewThread` ノード ID（`PRRT_…`）で、REST の `pulls/<n>/comments/<id>/replies` には渡せない（そちらはコメントの数値 id） |

**未返信** = 未 resolve で、**起点の author 以外の投稿が 1 件も無く**（bot 自身の追記だけでは返信にならない）、起点が PR 作者でないスレッド。返信済み・resolve 済み・作者自身のメモは数えない（PR 作者を読めなかった回は作者除外を行わない。コメントが 100 件を超えるスレッドは読めていない側に返信がありうるので数えない）。`outdated`（指摘した行のコードがその後変わった）も返信が無ければ数える — コードが変わっても指摘は消えない。判定は「返信があるか」だけで**内容は見ない**: 指摘の当否は人 / エージェントがスレッドへの返信で残す（この PR で直す / follow-up Issue の番号 / 退ける理由）。

1 件でもあれば手順 7 で `PRECHECK=blocked`（rc 1）になり merge コマンドは出ない（squash メッセージの抵触など先着の停止理由があれば併記される。鮮度不一致で先に止まる回も `PRECHECK=blocked` と未返信の次の一手を併記する）。次の一手は各スレッドへ返信するか resolve してから `finish.sh precheck` を再実行する。返信は `REVIEW_THREAD=` の `<id>` をそのまま GraphQL の mutation へ渡す（`docs-template/05-operations/deployment/git-workflow.md` のスレッド返信と同じ形）:

```bash
gh api graphql -f query='mutation($id: ID!, $body: String!) { addPullRequestReviewThreadReply(input: { pullRequestReviewThreadId: $id, body: $body }) { comment { id } } }' \
  -f id='<REVIEW_THREAD の id>' -f body='この PR で直す: <commit> / follow-up: owner/repo#N / 退ける理由: …'
```

<!--ee62232a835b14f7-->
MCP: 取得値: MCP のthread node ID / 判定 body、または実取得した数値 top-level comment ID。形式: GraphQL thread reply の id/body または REST comment_id/body。渡し先: 同じ thread への返信と fresh replies → precheck。ID の推測変換は禁止。不足時: MCP 必須不足は operation / field / page を示して停止。

返信で「この PR で直す」を選んだ回は fix commit を積むので、手順 4 と同じく手順 1 から回し直す（鮮度記録も動く）。

**時点検査の限界（設計上の受容）**: script が読むのは precheck 実行時点のスレッドで、その後に届いた bot のレビューは次の precheck まで見えない。レビューの「完了」を告げる汎用の信号は無く（bot は PR 作成・push の数分〜十数分後に非同期で付ける）、precheck自体には待つ機構を置かない。fix前の[自動レビューbotの完了確認](../../../docs-template/05-operations/deployment/git-workflow.md#自動レビューbotの完了確認)は別の早期集約手順で、この検査を代替しない。`/close-issue` は checks の待機の後 = マージ直前に 1 回だけ読む位置に固定し、precheck から merge までの間を空けない（fix commit を積んだら手順 1 へ戻るので、そのたびに読み直す）。

#### CI checks の有無による分岐（待つか、ローカルゲートを根拠にするか）

script は対象 PR に checks が登録されているかを先に確認します。**既定は PR トリガーの CI がある形**で、checks の完了と成功がマージの根拠になります。PR トリガーの CI を持たないリポジトリでは `gh pr checks --watch` が `no checks reported` を返して即終了するため、これを CI 通過と早合点してはいけません。`statusCheckRollup` の登録を待つ自作の待機ループは、checks が存在しない repo では永遠に終わりません。

<!--3ae6c2b42c6221d0-->
MCP: 取得値: MCP の同じ PR の title/body/全 commits/closingIssuesReferences/statusCheckRollup と全 threads。形式: 完全 raw JSON と checks-retry attempt / after-checks cursor / 別取得 after-threads。渡し先: finish.sh precheck --github-input /absolute/index.json の同じ実行へ渡す。checks 取得不能を [] にしない。不足時: MCP 必須不足は operation / field / page を示して停止。

- `statusCheckRollup` が**非空**の場合（PR トリガーの CI がある既定の形）は、全 checks の完了と成功を確認してからマージへ進みます。`--watch --fail-fast` で完了を待ち、非 0 なら checks の実値を読み直します。失敗した check があれば `CHECKS=failed` + rc 1 で止め、名前を示します（マージへ進まない）。**checks の成功がマージの根拠で、ローカルの全件ゲートはリリース前（タグ / Release の作成前）と実行基盤の契約面の変更時に限ります** — 通常の PR のローカル検証は部分ゲート（プロジェクトが変更ベースの選択を持つならその実行）で足ります
- `statusCheckRollup` が**空配列**（`null` も同じ扱い）の場合（PR トリガーの CI を持たないリポジトリ）、checks の完了を待たずに次へ進み、`CHECKS_REPORT` の文言（「この PR に登録された checks は無い。マージ可否はローカル全件ゲート + 鮮度照合で判定する」）をそのまま手順 8 の完了報告へ明記します。マージ可否はローカル全件ゲートの実行結果と鮮度照合だけを根拠にします
- `gh pr view` 自体が失敗した場合は、分岐を決められない＝検査が成立していないため停止します（取得失敗を「checks 無し」へ倒さない）
- `gh pr checks` の非 0 は check の失敗だけでなく通信・認証エラーでも返ります。失敗した check がなく未完了なら上限 3 回まで再待機し、checks の成否を確定できないまま上限に達したら `CHECKS=unavailable` + rc 2 で止めます。通信エラーだけを check の失敗として扱いません
- checks の待機を挟むので、script は照合直前に PR を読み直し、判定に使った全フィールド（先端・本文・タイトル・コミット・`closingIssuesReferences`・ファイル・checks の有無ほか）を初回と比べます。差があれば `PR_SNAPSHOT=changed` と `PR_SNAPSHOT_DIFF`（差のあるフィールド名）を出して rc 1 で止まるので、`finish.sh precheck` を**最初から**再実行します（途中の出力を流用しない — 待機中に足された `Refs` や改題は初回の抵触検査を通っていない）

<!--1d201ec5dc94012e-->
MCP: 取得値: MCP の同じ PR の title/body/全 commits/closingIssuesReferences/statusCheckRollup と全 threads。形式: 完全 raw JSON と checks-retry attempt / after-checks cursor / 別取得 after-threads。渡し先: finish.sh precheck --github-input /absolute/index.json の同じ実行へ渡す。checks 取得不能を [] にしない。不足時: MCP 必須不足は operation / field / page を示して停止。

#### ゲート実測鮮度そのものの照合

ローカルで回した検証スイートの結果は、**その時点の特定コミットに対する実測**です。実測とマージのあいだにリモートが進んでいると、squash merge は**未実測のコミットまで畳み込む**ため、ゲートを回した意味が消えます（実測: cloud セッションが作成した PR をローカルの worktree で引き取って作業しているあいだに、同じセッションが同じブランチへ別方向の修正を push していた）。

| 検査 | 守る窓 |
| --- | --- |
| `--match-head-commit` | **AC 照合の後**に追加 push された内容がマージへ混入すること |
| 本手順の鮮度照合 | **ゲート実測の後**にリモートが先行していたこと。`headRefOid` はそのドリフトの後に読まれるので、`--match-head-commit` からは見えない |

比較の材料には **API の値（`headRefOid`）を照合直前に読み直して使う**。`git fetch` + `git rev-parse origin/<branch>` を比較に使ってはいけない — remote-tracking ref は前回 fetch 時点のスナップショットで、fetch を忘れた回に「古い先端 == 古い実測対象」で一致してしまう。`--fetch` は関係の分類（祖先か / 未 push か / 分岐か）にだけ使う。

実測対象は自己申告ではなく**記録**から取ります。`scripts/record-gate-head.sh` がゲートの通過時に HEAD・作業ツリーの汚れ・モードを書き、`tests/run-all.sh` は既定一覧の実行でも明示引数の実行でもこれを呼びます。ただし**明示引数の実行は `STATUS=partial`（部分実行）として記録されます** — 名指しした suite しか回っていない記録は、リモート先端と一致していても全件緑へは昇格せず、判定不能（exit 2）として報告されます。**例外: 同じコミットに全件緑（`STATUS=pass`）の記録が既にあるときは、部分実行で上書きしません**（`pass@X` は `partial@X` の上位互換の証拠。全件ゲートの後に名指し 1 本を回す並びは一致のまま。差分を覆う印 `COVERS_DIFF` を付けた部分実行も、この例外を広げない）。赤い実行（`STATUS=fail`）と、環境起因で未確認の記録（`STATUS=unverified`）は同じコミットでも前回の緑を無効化します。赤の原因がすべて base の先行による鮮度赤（run-all が stale と分類した suite）だけで説明できる回は、記録にその suite 名が残り（`STALE_ONLY_FAILED`）、照合は判定不能のまま案内を checks の有無で分けます — checks がある回（`--checks passed` または省略時）は「base を取り込み、赤だった suite だけを verify.sh のパスで名指しして回し直す」を案内し（緑なら部分実行の記録になり、PR の checks が全件成功していればゲート全体を回し直さずに進めます）、checks が無い回（`--checks none`）は「base を取り込み、取り込んだ HEAD で通常 PR と同じモードのゲート（ff-dev-toolkit では `FF_RUN_ALL_CHANGED=1`）を通しで 1 回回し直す（全件モードへ上げない）」を案内します（鮮度の分類は suite 単位の「含む」判定なので、取り込み後の実測を省きません）。

終了コード（`FRESH_STATUS`。個別の原因ではなく終了コードで分岐する）:

- **0 = 一致（無出力）**: `FRESH_REPORT`（`--print-record` のゲート名・モード・結果）を報告へ載せる。高速モードの記録を「全件実行で通した」と読ませない（モードは合否には使わない）
- **1 = 不一致（マージを止める）**: `RELATION` で次の一手が変わる — `ancestor`（実測後にリモートが先行）→ 取り込んで再実測 / `unpushed`（未 push のコミットを測っている）→ push して再実測 / `divergent`（同一ブランチの実測対象と先端が分岐）→ **force-push で押し切らず**相手のコミットの上に自分の変更を積んでから再実測 / `unknown` → fetch の成否を確認し `ACTION` に従う
- **2 = 判定不能（止めないが報告する）**: 原因は増えうる（記録が無い / 別ブランチの記録 / 汚れた木で測った / 直近のゲートが赤い / 記録が部分実行である / 環境起因で未確認 / 記録の版や内容を解釈できない / 実測対象のコミットが手元に無い）。**2 で止めないのは意図的**です。記録の仕組みを持たないプロジェクトでは判定不能が常態で、そこで無条件にマージを止めると検査ごと迂回されます。**この窓は静かに外れると squash merge に畳み込まれるので、ノイズより見逃しのコストが高い** — だから「黙って緑を返さない」ことを最低線として守り、判定不能は手順 8 の完了報告に必ず載せる（`REASON` と `ACTION` を**両方**。部分実行なら REASON が「何を検証したのか」を名指しし、ACTION がそれを指して次の一手を述べる）
- **3 = 検査不成立（停止する）**

記録の `BRANCH` が現在の名前付きブランチと異なる場合は、コミット照合より前に **`UNDETERMINED`（exit 2）** を返す（別ブランチの古い記録は同一ブランチへの追加 push の証拠ではない。SHA が同一でも一致へ昇格させない）。`BRANCH` が欠落・空・`HEAD`・`(unknown)`、または現在が detached HEAD なら、別ブランチと断定せず従来のコミット照合を行う。

別の checkout（Windows の作業機なら WSL の clone）で全件ゲートを回した回は、`finish.sh precheck <PR番号> --gate-record <その clone の記録のパス>` で記録を明示する。明示した記録に限ってブランチ照合を外し、一致は「`COMMIT` が `headRefOid` と同じ・`STATUS=pass`・`DIRTY=no`・そのコミットが手元に実在」のときだけになる（`COMMIT` が食い違えば `FRESH_STATUS=1` で止まる。読めないパスは rc 2 で名指しして止まり、既定の記録へは戻らない）。記録は WSL 側の `git rev-parse --absolute-git-dir` の下の `ff-dev-toolkit/gate-record` にあり、Git Bash からは `//wsl.localhost/<distro>/home/...` の形で渡す。

鮮度照合が判定不能（`FRESH_STATUS=2`）で、かつ `FRESH_REASON` が「汚れた木で測った / 記録が無い / 記録が部分実行である」のいずれかなら（`RERUN_FULL_GATE=yes`）、clean な作業ツリーで全件ゲートを再実行してから改めて照合します（記録の仕組みを持たないプロジェクトではこの限りではなく、2 でマージを止めない既存規定も変わりません）。**ただし `FRESH_REASON` が「記録が部分実行である」で、かつ checks が非空で全件成功した回に限り、リリース前と実行基盤の契約面の変更時を除き再実行しません**（`RERUN_FULL_GATE=no`） — PR の checks がリモート先端（base へのマージ結果）を実測しており、部分ゲートの記録で判定不能になるのは想定どおりだからです。印（`COVERS_DIFF`）が現在の PR の base と一致する部分実行も、checks が空でも `RERUN_FULL_GATE=no` にする（理由に「導入先の判定で差分を覆っている」と出る。照合そのものは exit 2 のまま。印が無い、または base が違う回は、checks が空なら従来どおり `yes`）。「汚れた木で測った / 記録が無い」は checks が成功していても従来どおり全件ゲートを再実行します（checks がローカルの検証スイートを回しているとは限らないため）。head が一致する `STATUS=unverified` は `RERUN_FULL_GATE=see-action` で、理由は「環境起因で未確認」とステップ名、案内は環境を直すか未確認のステップを PR 本文に記録して判断することで、再実行は案内しない（汚れた木・別ブランチの記録は、その前に判定不能として止まる）。head が違えば不一致（exit 1）として止める。それ以外の理由は `RERUN_FULL_GATE=see-action`（`FRESH_ACTION` に従う）。ここでの「全件ゲートの再実行」は、通しのゲートを通常 PR と同じ指定で 1 回回すことを指す（ff-dev-toolkit の通常 PR なら `FF_RUN_ALL_CHANGED=1`。印が base と一致すれば上のとおり `RERUN_FULL_GATE=no` になる）。全件モード（`FF_RUN_ALL_FULL=1`）へ上げる指示ではない。ただし、直近の記録がその通常の指定で回したもので、それでも印が残らなかった回（選んだ suite に skip が混じる・交差 0 件など、ランナーが印を付けない条件に当たった回）は、同じ指定を繰り返しても判定は変わらない。その回は全件（`FF_RUN_ALL_FULL=1`）で記録を取り直す。

「汚れた木で測った」の原因が、本人が意図して置いている未追跡ファイル（プレビュー設定や素材など）だけなら、clean な作業ツリーを用意する代わりに `FF_GATE_RECORD_IGNORE_UNTRACKED`（`:` 区切り・リポジトリルート基準の glob）でそれを汚れの判定から外し、同じ作業ツリーでゲートを回し直してよい。追跡ファイルの変更は外れない。外したパスは記録と `FRESH_REPORT` に残る。

未達 AC の修正ループで fix commit を push した場合、修正前の記録とは不一致になる。**ゲートを回し直してから**マージへ進む。

#### merge コマンドの生成

script が `MERGE_COMMAND_BEGIN` 〜 `MERGE_COMMAND_END` に出す。方式は `MERGE_METHOD`（[マージ方式の明示](#merge-method)）。merge 対象は取得済みのホストを含むリポジトリ URL を引用した `--repo` へ固定し、先端は直前に照合した `REMOTE_HEAD`、件名・本文は 2b が検査した文字列を単引用で包む（`printf '%q'` は非 UTF-8 ロケールで日本語を壊すので使わない）。

`--delete-branch` は base / head が別 worktree に保持されていない回だけ付く。保持されている回は `--delete-branch` を付けず、head 削除の本文も埋め込まない単独の merge コマンドだけを生成する（`DELETE_BRANCH_MODE=separate-cleanup`・`BASE_HELD_BY` / `HEAD_HELD_BY`）。同一リポジトリの非保護 head では `HEAD_DELETE=merge-cleanup` と `DELETE_BRANCH_NOTE` を出し、マージ後のリモート head 削除は `/merge-cleanup <PR番号>` が同じ安全条件（MERGED・same-repo・head OID 照合・保護ブランチ・lease）で行う（fork / 判定不能は `HEAD_DELETE=skipped-fork` で削除案内を出さない）。head 名が merge-cleanup と同じ保護（`develop` / `main` / `master` / `staging/*` は設定でも外れない。追加分は `FF_MERGE_CLEANUP_PROTECT_BRANCHES` で、未設定時は `release/*`、`none` は追加なし）に当たる回は、worktree の保持に関わらず `--delete-branch` も削除案内も付けない。同一リポジトリの PR は `HEAD_DELETE=skipped-protected` と `HEAD_DELETE_RESULT=skipped-protected` を出し、MCP merge 用の削除 script も照会せず同じ結果を rc 0 で返す。fork / 判定不能の PR は `HEAD_DELETE` を変えず、`--delete-branch` だけを外す。保護設定が不正なら precheck は rc 2 で MERGE_COMMAND を出さず、MCP merge 用の削除 script も rc 2 で ref を残す。詳細は [Git Workflow](../../../docs-template/05-operations/deployment/git-workflow.md#ステップ8-マージmerge) に従う。

gh 経路の生成コマンドは書き写さず、単独の Bash 呼び出しでそのまま実行する（`cd`・出力のリダイレクト・シェル変数・終了コードの受け・読み戻しを同じ呼び出しに入れず、読み戻しは次の呼び出しで行う）。MCP 経路だけは下の「MCP merge」の6引数への直接対応を使う。取得済み URL の `--repo` により、実行時の cwd・`GH_REPO`・`GH_HOST`・既定ホストから対象を選び直さない。gh v2.102.0 は明示した `--repo` の下でローカルの切替・削除を行わず、その後始末（および別 worktree 保持時のリモート head の lease 削除）は `/merge-cleanup` へ委譲する。

<!--c7dde901684380e5-->
MCP: 取得値: MCP の同じ最終 headRefOid と元 subject/body。形式: 既存 merge_pull_request の6引数。渡し先: TARGET_REPO/PR/head/MERGE_METHOD/元subject/元body を直接渡し fresh merged/state 後読。shell parse 禁止。不足時: MCP 必須不足は operation / field / page を示して停止。

Closes 対象の Issue 本文に未チェックの `- [ ]` が残る回は `PRECHECK=blocked`（rc 1）で merge コマンドを出さない。見るのは行頭の空白のあとの `- [ ]` だけで、`* [ ]`、三連のバッククォートまたは `~~~` のフェンス、HTML コメントの中は数えない。未チェック検査の対象は Closes 群の本文だけ（Refs 群の本文は未チェック検査には使わない）。各行は `AC_UNCHECKED=` に残し、`AC_UNCHECKED_COUNT` を出す。取得失敗は未チェック 0 件と読まず rc 2。`--ack-unchecked` は繰り返し指定でき、`owner/repo#N`、`#N`、数値、Issue の URL を対象リポジトリの小文字 `owner/repo#N` へ揃えて `AC_ACKED=` を出す。ack した対象は止めないが、未チェック行は隠さない。別 Issue の ack は対象を消さない。先に keyword 抵触などで止まっている回は、その停止理由を上書きせず併記する。Closes 対象があれば停止の有無に関わらず `EFFORT_ACTUAL_MISSING_COUNT=`（0 を含む）を出し、整った `ff-effort` ブロックの `effort_ai_actual` が空・欠落・`(未記入)` の対象があれば `EFFORT_ACTUAL_MISSING=` を出す。未チェックで止まる回に未記入対象が 1 件以上あれば、同じ停止で各対象 Issue ごとに未チェックと `effort_ai_actual` を 1 回の本文編集でまとめ全対象を直してから再実行するよう案内する。ブロックが無い対象と書式不正のブロックは未記入に数えず、未チェックが 0 件または全未チェックが ack 済みで実績だけが未記入の回は、この理由では止めない。一方、`closingIssuesReferences` が空で Refs 対象がある回（Refs だけの PR、および非デフォルト base 向けの Refs 併用 PR。`hooks/guard-effort-actual.sh` と同じ対象条件）では、OPEN な各 Refs 対象について共有判定（`scripts/lib/effort-actual-check.sh`）で `ff-effort` 未記入かつ対象 PR の継続報告（`<!-- close-issue-report:PR-<PR番号> -->`）が無い Issue を全件 `EFFORT_REPORT_MISSING=` と `EFFORT_REPORT_MISSING_COUNT=` へ出し、1 件以上あれば `PRECHECK=blocked`（rc 1）で止める（列挙した全 Issue へ継続報告を投稿してから再実行する。CLOSED・ブロック不在・記入済み・書式不正は列挙しない）。また、OPEN かつ同一リポジトリでローカルに `refs/heads/<headRefName>` を持つ checkout では、初回判定の前に PR の `headRefOid` と `git ls-remote --heads origin refs/heads/<headRefName>` を比べ、push 直後で食い違うときは上限付きで PR を読み直して一致を待ち、上限を超えても一致しなければ両方の SHA と次の一手（`PR_HEAD_SYNC=mismatch` / `REMOTE_REF_OID=` / `PRECHECK=blocked`、rc 1）を出して止める（`ls-remote` 失敗・不在・ローカル head ブランチ不在時は従来どおり続行）。

<a id="post-merge-gate"></a>

**マージ後工程の判定（導入先の設定があるときだけ）**: AC に「マージ後に行う」と書いたままチェックを付けると、上の検査を通過して Closes のまま Issue が閉じ、工程が未実施で残る。`FF_POST_MERGE_TERMS` と `FF_POST_MERGE_PATHS` を両方設定した導入先では、この形を `PRECHECK=blocked`（rc 1）で止めて merge コマンドを出さない。どちらも `:` 区切りで、次のように読む。

| 設定 | 読み方 | 例 |
| --- | --- | --- |
| `FF_POST_MERGE_TERMS` | 語。文字どおりの部分一致で、英字の大文字小文字は区別しない | `本番適用:本番への適用:production` |
| `FF_POST_MERGE_PATHS` | リポジトリルート基準の glob。`*` は `/` も跨ぎ、`*` を含まない要素はそのファイルと配下に一致する | `db/migrations/**:db/rollback` |

判定は Closes 対象ごとに行う。

1. 変更ファイルが `FF_POST_MERGE_PATHS` に 1 つも一致しない回は判定せず、コメントも読まない（`POST_MERGE_GATE=no-path`）。Closes 対象が無い回も判定しない（`no-closes`）。一致したファイルは `POST_MERGE_PATH=` に出す
2. 本文と、この PR の完了報告（`<!-- close-issue-report:PR-<PR番号> -->` を含むコメント）から、語を含む行を拾う。本文は可視の全行が対象で、チェック済みの行に限らない（番号付きの AC や背景の文も拾うので、語は工程を指す言い方へ絞る）。フェンスと HTML コメントの中は数えない。別の PR の報告と普通のコメントは見ない。行全体が `<!-- ff-effort:begin -->` と `<!-- ff-effort:end -->` の組で閉じたブロックの中では、行頭が `-` でキー名が `effort_evidence` か `effort_basis` の行だけを語の一致から外す（`-` の直後と `:` の直前の半角スペースはあってもよい。タブは受けない。キー名はこの 2 つだけ）。`effort_deploy`、受け入れ条件、ブロックの外、キーの形に合わない地の文は外さない。マーカーとして数えるのは、フェンスの外かつ開いた HTML コメントの外で、行全体がそれらのコメントと完全一致する行だけである。フェンスの中、開いた HTML コメントの中、字下げ、末尾の空白はマーカーにしない。数えたマーカーが閉じていない、end が begin より前、begin が入れ子のときは、本文全体を除外せず可視の全行を見る。完全一致しない行が間にあっても、数えた組が閉じていればその組の中は除外する
3. 拾った行は `POST_MERGE_HIT=<Issue><TAB>body|report<TAB><行>` と `POST_MERGE_HIT_COUNT` に出す。外した行のうち語に当たったものは `POST_MERGE_EXCLUDED=<Issue><TAB>body|report<TAB><行>` に出し、HIT にも件数にも入れない。外した行が無ければこの行は出ない。HIT が 1 行も無ければ `clear`（EXCLUDED だけでも clear）、ack の無い対象に HIT が 1 行でもあれば `blocked`、全対象が ack 済みなら `acked`

復帰の手段は 2 つ。

- **工程がマージ後に残る（および一般の Refs 維持時）**: 本文の Closes を Refs に変え、`--subject` / `--body` を付けて手順 1 から再実行する。Issue は工程の完了後に閉じる。`FF_POST_MERGE_TERMS` / `FF_POST_MERGE_PATHS` の設定有無に関わらず、Refs によりマージ後も OPEN のまま維持する Issue には、`skills/create-issue/references/writing.md`「作業を始められる日」に従い、タイトル先頭へ待ち要因（`【xxx待ち】` または開始可能日確定時は `【YYYY-MM-DD以降: xxx】`、日付は `YYYY-MM-DD` 統一、接頭辞直後の旧書式 `【…】` も置換）を反映し、`skills/create-issue/references/filing.md` のステップ 2（上限 200 件のラベル一覧照会・verify-then-skip）と「報告の書き分け」に従って実在を確認したうえで `blocked` ラベルを付与し、完了報告および最終の `## 作業のまとめ` に OPEN 維持の要因と反映結果を明記する
- **工程が済んでいる・対象外**: `--ack-post-merge <owner/repo#N> --ack-post-merge-reason '<理由>'` を付けて再実行し、理由を完了報告へ書く。`--ack-post-merge` の値は `--ack-unchecked` と同じ表記を受け、対象ごとに繰り返せる。理由は直後に必須で、空・改行・タブは rc 2（出力は行頭の `KEY=` で読まれるので、改行入りの理由は `PRECHECK=` の行を偽造できる）。`POST_MERGE_ACKED=<Issue><TAB><理由>` に残り、一致行も隠さない。別 Issue の ack は対象を消さない

取得できない回は一致なしと読まず rc 2 にする。本文・コメントの取得失敗と解釈不能、変更ファイルを読めない回が該当する。変更ファイルの API の一覧は 100 件で切れるので、一覧が空か 100 件に届いた回と file 入力では `origin/<base>...<head>` の git の差分で読み直す。読み直せなければ rc 2。

設定の検査は PR を読む前に行う。片方だけの設定、空の要素、前後の空白、制御文字、`/` か `./` で始まるパスは rc 2。Closes 対象がある回は、`FF_POST_MERGE_PATHS` の各要素が追跡中のファイルかこの PR の変更ファイルに 1 つは当たることも確かめ、当たらない要素を名指しして rc 2 にする（誤字や改名で毎回 `no-path` になり、判定が黙って消えるのを防ぐ）。両方とも未設定の導入先は、取得も出力も従来と同じ。

<a id="security-record-gate"></a>

**専用セキュリティゲートの記録**: セキュリティに関わる変更の PR は、本文に専用セキュリティゲートの結果を 1 行残す（規定は [self-review.md](../../../docs-template/05-operations/deployment/self-review.md#レビュー担当の選択と利用制限時の継続) の専用セキュリティゲート項）。散文の規定だけでは記録が落ちるので、precheck が全ホスト共通で確かめる。PR の変更ファイル（読み方は上のマージ後工程の判定と同じで、100 件に届いた回は git の差分で読み直す）を `review-route.sh --files-from -` で分類し、プロジェクト設定 `review.security_*` も同じ解決で効かせる。

| `SECURITY_RECORD_GATE` | 条件 | 止めるか |
| --- | --- | --- |
| `not-required` | 該当なし（`SECURITY_SENSITIVE=no`） | 止めない |
| `off` | `security_review=off`（分類できない回も含む） | 止めない |
| `recorded` | 該当（判定不能を含む）で、本文に記録行がある。一致した行を `SECURITY_RECORD=` に出す | 止めない |
| `missing` | 該当（判定不能を含む）で、本文に記録行が無い | `PRECHECK=blocked`（rc 1） |

記録行として認めるのは、本文の可視行（フェンスと HTML コメントの外）のうち次をすべて満たす行。

- `専用セキュリティゲート` が行頭（字下げ・リスト記号・番号・強調の後）にある。地の文の言及やインラインコードの記入例と、引用（`>`）の中の行は数えない
- その後に `:` か `：` が続く（強調の `**` は挟んでよい）
- 値の頭（最初の括弧 `（` / `(` の前）が「実施」「未確認」「未対応」で終わる。括弧の中（根拠の path・理由）の語は数えない
- 値に `review-route.sh` の書式の置き場所（`<N>` と、`理由` を含む `<…>`）が残っていない。書式を埋めずに貼った行は結果が無いので数えない。置き場所でない `<…>`（指摘の中身として書いた `<script>` など）は数える

「対象外」「未実施」「実施しない」「を実施する」「実施予定」と、`REVIEW_SECURITY_REPORT_LINE` を貼っただけの「… を実行する（…）」は結果の無い行なので数えない。変更ファイルを読めない・変更が 0 件・設定を読めない・ルータが判定行を返さない回は該当なしへ倒さず `SECURITY_SENSITIVE=unknown` と `SECURITY_UNKNOWN_REASON=` を出して記録を求める（`off` の回も理由は出す）。根拠の path は `SECURITY_EVIDENCE=` に出す。先に別の停止理由があれば、記録の欠落は「／さらに」で併記する。

止まったら、主担当の専用セキュリティゲートを実行して結果の行を本文に書き、同じターンで precheck を再実行する。主担当が Claude Code（`REVIEW_SECURITY_GATE=security-review`）の回は `/security-review` を Skill で直接呼ばず、Agent ツールを使えるサブエージェントへ委譲し、worktree の絶対パスと差分を渡してレポートと件数を受け取る（直接呼ぶとスキルの「最終応答はレポートだけ」の指定でターンが閉じ、記録と再実行の手前で止まる。委譲の形は [self-review.md](../../../docs-template/05-operations/deployment/self-review.md#レビュー担当の選択と利用制限時の継続) の専用セキュリティゲート項）。実行できない回と、glob の誤検知と判断した回は「専用セキュリティゲート: 未確認（`<理由>`）」の `<理由>` を埋めて書く（逃げ道の ack は持たない。理由が PR に残ることが記録の目的）。どちらの書式も、ゲートを実行する回の `review-route.sh` が `REVIEW_SECURITY_RECORD_DONE=` / `REVIEW_SECURITY_RECORD_SKIPPED=` として先に出しているので、PR 本文を書く時点でそれを埋めて使える（`<N>` や理由の置き場所を残したまま貼った行は、結果が無いので記録に数えない）。API の一覧が切れていて git の差分も読めなかった回は、案内の `git fetch origin <base> <head>` で取り込めば分類できる。導入先として専用ゲート自体を使わない場合は `review.security_review: "off"` を設定する。設定ファイルを読むには yq が要るので、yq の無い環境では環境変数 `MULTI_AGENT_SECURITY_REVIEW=off` を使う（yq が無いまま設定ファイルに書くと、読めない設定として全 PR が `unknown` で止まる）。

**PR 作成前の事前確認（`finish.sh security-record`）**: PR 番号がまだ無い段階（本文チェックの CI や `pr:check-body` スクリプトなど）でも、同じ判定を呼べる。GitHub への問い合わせも `jq` も要らず、`--base`（省略時は `WORKFLOW_TIER_BASE` → `origin/HEAD` → `origin/develop`）からの git 差分（`<base>...HEAD`）と本文ファイルから precheck と同じ関数で `SECURITY_RECORD_GATE=` を出力する。分類できない回（差分を読めない・変更 0 件・設定を読めない）も precheck と同じく `SECURITY_SENSITIVE=unknown` として記録を求める。

```bash
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/finish.sh" security-record --body-file <PR本文ファイル> [--base <比較元ref>]
```

終了コードは `0`（`recorded` / `not-required` / `off`）、`1`（`missing`。理由と書き方の案内を stderr へ出力）、`2`（引数の誤り・本文ファイル不在・不正な `--base`・git リポジトリ外などの判定不能）。変更ファイルの取得には `precheck` の git 差分経路および `review-route.sh --git` と同じ `git diff --no-renames` を使う（移動元のセキュリティ対象パスを見逃さない安全側。同一の変更ファイル一覧と本文に対して `precheck` と同じ関数で判定するため必ず一致する。なお GitHub API の `files` は移動元パスを返さないため、100 件未満の API 経路とはリネーム元パスの扱いにのみ差がある）。

<a id="cross-model-reprobe-gate"></a>

**クロスモデルレビュー未実施時の再プローブ記録**: PR 本文に cross-model 未実施の記録（可視行の `REVIEW_INFRA_FAILURE`、または `cross-model 未実施` / `cross-model レビュー: 未実施` / `クロスモデルレビュー（…）: 未実施` / `クロスモデル未実施` 等。コードフェンス・HTML コメント・引用行 `>`・リスト内引用 `- >` は数えない）がある PR は、マージ直前の precheck で再プローブの記録行と鮮度を確かめる。未実施の記録が無い PR（対象外）では、stdout にも stderr にも 1 行も出さず従来どおり進む。

| `CROSS_MODEL_REPROBE_GATE` | 条件 | 止めるか |
| --- | --- | --- |
| （出力なし） | PR 本文に cross-model 未実施の記録が無い | 止めない |
| `fresh` | 行頭 `再プローブ:` の有効な記録行があり、最新の記録時刻が PR の head コミット時刻より新しい | 止めない |
| `missing` | 未実施の記録があるが、行頭 `再プローブ:` の記録行が無い | `PRECHECK=blocked`（rc 1） |
| `invalid` | 行頭 `再プローブ:` の行はあるが、`PREFLIGHT=<verdict>` またはタイムゾーン付き時刻を解釈できない | `PRECHECK=blocked`（rc 1） |
| `stale` | 最新の再プローブ時刻が PR の head コミット時刻以下（古い、または同一秒） | `PRECHECK=blocked`（rc 1） |
| `unknown` | 有効な再プローブ行はあるが、PR の head コミット時刻を取得できず鮮度を照合できない | `PRECHECK=blocked`（rc 1） |

一致した未実施行は `CROSS_MODEL_SKIP_RECORD=`、採用した再プローブ行は `CROSS_MODEL_REPROBE_RECORD=` に出す。再プローブの記録行として認めるのは、フェンス・HTML コメント・引用行（`>` / リスト内引用）の外で、行頭（字下げ・リスト記号・番号・強調の後）が `再プローブ:`（または `再プローブ：`、太字内コロン `**再プローブ:**` も可）で始まり、`PREFLIGHT=<verdict>` と括弧内（全角 `（...）` または半角 `(...)`）のタイムゾーン付き ISO 8601 時刻（`Z` / `UTC` / `JST` / `±HH:MM` / `±HHMM` 必須。例: `再プローブ: PREFLIGHT=failed（2026-11-20T12:34:56Z）`）を含む行である。複数行ある場合は最も新しい時刻の行を採用する。タイムゾーン無しの時刻やプレースホルダ（`<verdict>` / `<時刻>`）は認めない。本検査は記録の有無と PR の head コミット（committer 時刻）に対する鮮度のみを機械判定し、verdict 文字列による分岐や SHA 照合は行わない。再プローブの実行コマンド自体は導入先ごとに異なるため、止まったら導入先の文書にある再プローブ手順で最新の head に対して再確認し、ok なら cross-model レビューを実施してからマージ、依然として失敗なら新しい時刻の再プローブ記録行を PR 本文へ追記してから `finish.sh precheck` を再実行する。先に別の停止理由があれば「／さらに」で併記する。

`FF_MERGE_DELETE_SEPARATE` が未設定または `0` のときは上の削除判定のまま（非保持時は `--delete-branch` 付き、別 worktree 保持時は `separate-cleanup` で `gh pr merge` のみ）。`1` のときは worktree の一覧を見ず、非保持時も含めて `DELETE_BRANCH_MODE=separate-consumer` と `DELETE_BRANCH_NOTE` を出し、`MERGE_COMMAND` は `gh pr merge` だけにする（`--delete-branch` を付けない）。それ以外の値（空文字を含む）は PR を読む前に rc 2。

<!--d3d34421c8c31a26-->
MCP: 取得値: MCP の同じ最終 headRefOid と元 subject/body。形式: 既存 merge_pull_request の6引数。渡し先: TARGET_REPO/PR/head/MERGE_METHOD/元subject/元body を直接渡し fresh merged/state 後読。shell parse 禁止。不足時: MCP 必須不足は operation / field / page を示して停止。

`FF_DELETE_PUSH_SKIP_HOOKS` は `/merge-cleanup` の削除 push が参照する（未設定または `1` は `SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0` を付けてフックを起動せず、`0` は consumer の hook を残す。`0` と `1` 以外は PR 番号の検査の後、作業ディレクトリを作る前に rc 1）。`finish.sh precheck` は削除 push を生成しない。

#### 完了報告の定型文

`AUTO_CLOSE_UNRELIABLE=1`（本文に closing keyword があるのに `closingIssuesReferences` が空）のときは、Closes 運用の報告へ次を**必ず**追加する（省略すると AC 照合だけ通して Issue が open のまま残る）。確認済みの事実と推測を書き分け、因果は断定しない:

```markdown
⚠️ この PR のマージでは Issue が自動クローズされない可能性が高い

確認済みの事実:
- PR 本文に closing keyword がある
- `closingIssuesReferences` は空である（この PR はそれらの Issue を閉じる参照として載っていない）

推測（原因の断定ではない）:
- この PR の base がリポジトリのデフォルトブランチでないことが原因である可能性がある

マージ後に手動クローズすること:

    gh issue close <ISSUE_URL>
```

<!--5ab50942cf679243-->
MCP: 取得値: MCP のfresh PR merged/SHA と Issue state。形式: repo/number 固定 JSON。渡し先: 既存 update_issue.state=closed → fresh state 後読。不足時: MCP 必須不足は operation / field / page を示して停止。

`Closes #N` の自動クローズには 2 経路がある。(1) GitHub がクローズリンクを形成している場合（`closingIssuesReferences` が非空）の、デフォルトブランチへのマージ。(2) コミット / squash メッセージ上の closing keyword — API に現れなくても、そのコミットがデフォルトブランチへ入ると閉じる（手順 2 が守る経路）。本文に keyword があっても API が空なら (1) のリンクが無いので、この PR のマージでは閉じない可能性が高い。空 API を「閉じない」と読まないこと — (2) は残る。


<a id="github-file-input"></a>

## gh / GitHub MCP の raw-file 入力

`finish.sh precheck <PR> --github-input <絶対 index.json>` は、ホストが gh または GitHub MCP で取得して保存した応答を読む。省略時は従来の gh 呼び出し・待機・出力・終了コードを使う。index / raw-body の検査は共通 [github-input.sh](../../../scripts/lib/github-input.sh) が行う。新しい環境変数やネットワーククライアントは設けない。同じ文脈を委譲するときだけ明示した argv を渡す。

<!--6c23002b0eb01246-->
MCP: 取得値: MCP のPR/repo/checks/threads の実フィールド。形式: flat PR / GraphQL thread raw と phase/attempt/cursor の index JSON。渡し先: finish.sh precheck --github-input /absolute/index.json。欠損は推測で補わない。不足時: MCP 必須不足は operation / field / page を示して停止。

index は `{ "version": 1, "responses": [...] }`、各 response は `operation` / `scope` / `phase` / `body`（raw file の絶対パス、または index からの相対パス）を持つ。`--github-input` の index と body の絶対パスは `/` 始まりで、Windows の Git Bash ではホストのファイル編集機能や git が返すドライブ文字の形（`C:/…` / `C:\…`）も絶対パスとして受け付ける（他の OS では `C:/…` は相対パスとして扱い、index は `must be absolute` で止まり、body は index のディレクトリからの相対パスとして解決する）。position の `page` / `cursor` / `attempt` と、`last` / `http_status` は必要な取得だけに付ける。省略と null は別の position である。既定 format は JSON、`format:"text"` は text を扱う consumer だけに使う。一致する response はちょうど 1 件必要で、重複・不在・読めない file・壊れた JSON は rc 2。

対象 repository は、Git に設定された origin URL（transport の `insteadOf` 展開前）から決める。scp / ssh 形式は HTTPS URL へ揃え、ホスト・ポート・owner/repo を保持する。応答本文から対象を選ばず、別ホスト・別 PR の応答は受け入れない。body の raw bytes と `[]` / `false` / `null` を保持し、取得できなかった値を空配列や偽へ補わない。consumer の必須フィールドが無い回は、operation とフィールド・page / cursor を示して rc 2 で止まる。

repository raw の決定的写像は REST `full_name` → `nameWithOwner`、`html_url` → `url`。REST `url` は API URL なので使わない。実取得した両値を完全 origin の host・port・owner/repo と照合して保存する。normalized get_repo にこれらが無ければ raw GET 等で取り、取得不能は必須不足として停止する。

| 操作 | scope / phase / position | 必要な応答と不足時 |
| --- | --- | --- |
| `finish.precheck.pr` | repository / pr、`initial` と `after-threads`、`{}` | `number` / state / head・base / title / body / draft / fork / closing refs / commits / rollup / files / additions / deletions。最初と最後を別取得し、最後の head が欠落すれば rc 2、変われば既存の snapshot 検査で停止する |
| `finish.precheck.issue-body` | repository / issue（`owner/repo#N`）、`initial`、`{}` | JSON の `body`（文字列または null。null は空）と、Refs 対象では `state`（`OPEN`/`CLOSED`。省略・null は非 CLOSED 扱い）。Closes 対象がある回、または `closingIssuesReferences` が空で Refs 対象がある回に読む。非文字列・欠落・取得不能は rc 2 で、未チェック 0 件や継続報告ありにしない |
| `finish.precheck.issue-comments` | repository / issue（`owner/repo#N`）、`initial`、`page:1..` | [マージ後工程の判定](#post-merge-gate)を設定しパスが一致した Closes 対象、または `closingIssuesReferences` が空の Refs 対象のうち OPEN かつ `ff-effort` の `effort_ai_actual` が未記入の対象だけ読む。各 page は REST の raw 配列（要素は `body` が文字列または null のオブジェクト）で、非終端は `last:false`、終端は `last:true` の空ページ。欠落・配列でない・`last` なし・`http_status` が 200 以外は rc 2 で、一致なし・継続報告ありにしない |
| `finish.precheck.open-prs` | repository / `state:"open"`、`initial`、`{}` | 同じ Issue を参照する別の open PR 一覧（`number` / `title` / `body` / `headRefName` / `closingIssuesReferences` の配列）。未提供・非 200・`last:false`・100 件上限到達は `OTHER_OPEN_PRS_STATUS=unverified`（「未確認」）とし、0 件へ倒さない |
| `finish.precheck.repo` | repository、`initial`、`{}` | `nameWithOwner` / `url` を Git の対象と照合する |
| `finish.precheck.checks-retry` | repository / pr、`checks-retry`、`attempt: 1..3` | 非空 checks を再検査する各回の raw rollup。file 入力では watch 成功を代用せず、未取得・解釈不能・3 回後も pending は rc 2 |
| `finish.precheck.threads` | repository / pr / first:100 / comments_first:100、`after-checks`、最初 `{}`、以降 `cursor` | GraphQL `author` / reviewThreads の nodes・各 comments・pageInfo。`hasNextPage=true` は非空 cursor と次の raw page が必須。`author:null`、コメントの path / line / originalLine の null は合法のまま判定する |
| `finish.cleanup.state` / `cleanup.pr` | repository / pr、`cleanup-state` / `cleanup-pr`、`{}` | state、cleanup では head / base と fork 等の同定。必須不足は rc 2。head OID だけが欠けた回は従来の削除保留・PARTIAL を維持する |
| `cleanup.merged-list` / `cleanup.open-list` | repository / state / limit（merged は設定値、既定1000。open は1000）、`cleanup-guards`、`{}` | 現行の削除ガードが使う bounded list。取得不能なら削除を保全し PARTIAL。空を推測しない |
| `link.membership` | repository / parent、`before-link` / `after-link-<child>`、`page:1..` | sub-issues の raw 配列。非終端は `last:false`、終端は `last:true` の空ページで完全性を示す。不足は rc 2 |
| `link.child-id` / `link.write` | repository / child、`before-link-child`、`{}` / repository / parent / child | child の数値 id。未反映なら正確な `sub_issue_id` と必要 read-back を `PLAN:` へ出し rc 2。完全な fresh membership に child が含まれるときだけ反映確認済みとする |

index の phase 名は取得時刻の証明にはならない。ホストは checks 後の全 thread pages と、その後の最終 PR head を実際に取得し、その記録を保持する。golden fixture は同じ Git / HEAD / gate での判定・コマンド bytes の一致を示すもので、MCP-only の live 完走や外部 write の証拠ではない。REST の件数だけで GraphQL の closing refs・commits・rollup を作らず、必要なツール能力が無ければその不足を明記して停止する。

Issue 本文・完了コメントや merge の writer は追加しない。外部 write には正確な操作・対象・引数の計画と、実行後の fresh read-back が必要で、未実施は rc 2 のままとする。`/close-issue` 本文の updatedAt 照合・差分検査・コメント同定と、生成済み merge メッセージ・head の固定は同じく守る。任意取得の失敗は既存の SKIP / 不明 / local 継続、必須取得の不足は停止、という区別を gh と GitHub MCP の両方へ適用する。

<!--f948f0f3bb089c7b-->
分類: 非操作: 入力 adapter と既存 write の責務を説明する。MCP write の計画と fresh read-back を省略する指示ではない


<a id="mcp-merge"></a>

## MCP merge

`command -v gh` が不成立で MCP を使う回も、Closes / Refs とも最初から空でない `MERGE_SUBJECT` と、空文字も可の `MERGE_BODY` 原文を保持し、`finish.sh precheck <PR> --subject "$MERGE_SUBJECT" --body "$MERGE_BODY" --github-input /absolute/index.json` に渡す（body は明示した空文字も可）。gh 経路は生成 block 原文実行のまま。MCP は生成 shell の parse/eval/unquote と件数・tool default/null からの再構成を禁止し、同じ最終 precheck の元値を既存 `merge_pull_request` に直接渡す。Closes の原文が未指定なら、最初の precheck より前に fresh PR title と番号から `<title> (#<PR>)` を件名、fresh PR body 全文を本文として一度だけ確定する。既に明示した原文は変更せず、Refs は2a/2bを通す意図した原文を両方指定する。body が null / 欠落なら空文字へ補わず、明示原文が無ければ停止する。以後は同じ原文を保持し、再取得した PR title/body や tool default/null から merge 引数を作り直さない。Refs の 2a/2b、snapshot、鮮度の停止条件は保持する。

<!--c33108ed26604e1a-->
MCP: 取得値: MCP の同じ最終 headRefOid と元 subject/body。形式: 既存 merge_pull_request の6引数。渡し先: TARGET_REPO/PR/head/MERGE_METHOD/元subject/元body を直接渡し fresh merged/state 後読。shell parse 禁止。不足時: MCP 必須不足は operation / field / page を示して停止。

| 既存 tool 引数 | 渡す元値 |
| --- | --- |
| `repository_full_name` | 同じ `TARGET_REPO`。origin の完全 URL の host・port と MCP 接続先の一致を別途確認する。owner/repo だけでは host を表せず、確認不能なら停止 |
| `pr_number` | 同じ入力 PR 番号 |
| `expected_head_sha` | checks → 全 thread pages → 別取得した `after-threads` PR の最終 `headRefOid`。snapshot / freshness の `--remote-head` と同じ実値 |
| `merge_method` | 同じ最終 precheck の `MERGE_METHOD`（`--merge-method` 省略時は `squash`）。tool default に任せない |
| `commit_title` | precheck へ渡した元の `MERGE_SUBJECT` |
| `commit_message` | precheck へ渡した元の `MERGE_BODY`（空文字・引用符・改行・末尾 LF を保持） |

実 write 前に対象と6引数を示し、既存の権限内で実行する。成功応答だけで完了にせず、fresh PR で `merged=true` と結果 SHA、各 Issue で Closes の CLOSED / Refs の OPEN 維持を後読する。`AUTO_CLOSE_UNRELIABLE` の警告・手動復旧・再後読を省略しない。能力 / 必須 raw 不足は operation / field / page を示して停止する。現在の connector の実在 schema 確認は live 完走の証拠ではない。

MCP merge には branch 削除引数が無い。merge 前に固定した canonical `scripts/lib/finish-delete-merged-head.sh` の実体と、consumer root / head branch / expected OID の3引数を使う。**merge 成功と fresh merged read-back 後だけ**、同一 repository の head と確認した対象へ helper を呼ぶ（helper 自身は fork / merge 状態を判定しない）。保護ブランチ（merge-cleanup と同じ名前の判定。`develop` / `main` / `master` / `staging/*` は常に保護し、追加分は `FF_MERGE_CLEANUP_PROTECT_BRANCHES`）は照会も削除もせず、`HEAD_DELETE_RESULT=skipped-protected` で rc 0 になる。fork / 不明は保全し、別 OID は `preserved-different-oid`、不在は `already-missing`、一致だけ lease 削除とする。一般 ref-delete API で lease を置換しない。helper / Git が使えなければ削除未実施を明示し、merge / delete / cleanup を別状態で報告する。

### raw と writer の受け渡し

PR は flat な gh JSON の `number,state,isDraft,headRefName,headRefOid,baseRefName,title,body,closingIssuesReferences,commits,statusCheckRollup,additions,deletions,files,isCrossRepository` が全必須。gh 経路の `gh pr view --json` はこれに加え `baseRefOid` を要求する。file 入力では任意で、40 桁の小文字 16 進のときだけ被覆の印と照合し、欠ける・形が違う回は被覆と扱わない。形は `commits:[{oid,messageHeadline,messageBody}]` / `files:[{path}]` / `closingIssuesReferences:[{url}]` である。normalized `get_pr_info` の counts や generic GraphQL envelope はこの形ではない。欠落を推測の空配列や本文から補わず、実取得でこの形を供給できなければ停止する。checks 非空時は実取得した `checks-retry` attempt、次に全 threads の cursor/page、最後に別取得の `after-threads` PR を同じ index に保存する。同じ raw の phase 改名は fresh 取得にならない。

<!--9b4025bb960766dd-->
MCP: 取得値: MCP のPR/repo/checks/threads の実フィールド。形式: flat PR / GraphQL thread raw と phase/attempt/cursor の index JSON。渡し先: finish.sh precheck --github-input /absolute/index.json。欠損は推測で補わない。不足時: MCP 必須不足は operation / field / page を示して停止。

Issue は同じ repository / number の全文 `body` と `updatedAt`（REST の `updated_at` に対応）を取得して原本保存し、更新直前の fresh 値と照合する。normalized snapshot に時刻が無ければ raw GET 等で取得し、できなければ停止する。許可差分判定後の本文ファイル原文を MCP `update_issue` の body へ渡し、他フィールドは指定しない。全 page のコメントから `<!-- close-issue-report:PR-N -->` を同定し、既存 ID があれば update、無ければ create に報告ファイル原文を渡す。重複 / 不完全一覧は停止し、各 write 後の fresh GET で body 原文一致と対象を確認する。
