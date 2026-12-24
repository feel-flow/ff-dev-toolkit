# Changelog

本ファイルは [ff-dev-toolkit](https://github.com/feel-flow/ff-dev-toolkit) のバージョンごとの変更履歴です。

形式は [Keep a Changelog](https://keepachangelog.com/ja/1.1.0/) に沿います。バージョン番号は [Semantic Versioning](https://semver.org/lang/ja/) に従い、正本は `plugins/ff-dev-toolkit/.claude-plugin/plugin.json` の `version` です。

## 運用

- 公開物（Skills / docs-template / scripts / MCP 等）を変えて `plugin.json` の version を bump するとき、**同じ変更で本ファイルの対応節を更新する**
- 未公開の作業中変更は `[Unreleased]` に積み、version bump 時にバージョン節へ移す
- `[Unreleased]` へ項目を追記するとき、編集アンカー（置換の old string 等）に隣接する日付付き版見出し行を含めない。`## [Unreleased]` から次版見出しまでを丸ごと置換すると隣接見出しを誤って消し、既存項目の版帰属が壊れる。誤って消した場合の安全網として `changelog-contract` ゲートが newest dated heading と `plugin.json` の不一致で検出する
- 各 `## [x.y.z]` は **plugin.json の version 境界**を記録する。公開 Git タグは同期タイミングにより一部の版を飛ばすことがあるが、CHANGELOG は plugin version 単位で残す（飛ばされた版の変更は次に付く公開タグに含まれる）
- 0.1.0〜0.4.0 は公開リポジトリ作成前の内部版の要約である
- 公開同期の禁止パターン（private リポジトリ識別子・秘密情報など）を書かない
- 各変更説明は公開読者が単独で理解できる内容にし、SSOT 側の Issue / PR 識別子や番号は記載しない。変更の追跡には公開版の見出しと、文末の公開タグ・比較リンクを使う
- 外部の報告・Issue から動機や背景の文言を借りるときは、公開物（`plugins/ff-dev-toolkit/` / `oss/ff-dev-toolkit/`）の文書を grep して帰属が成立するか確認し、成立しなければ「報告元の運用では…」のように帰属を明示して書く（存在しないガイド記述を読者に探させない。SSOT 側にしか無い手順書へのヒットは公開読者に届かないため帰属成立と数えない）
- 文末の比較リンクは、公開リポジトリに存在するタグ同士のみを記載する
- `[Unreleased]` を次版へ昇格する前に、前の公開タグ tree へ代表マーカーが既に無いかを実測する（出荷済み項目を次版へ誤帰属させない）。`changelog-contract`（版見出しと version の一致）と `changelog-public-tags` の footer リンク検査は項目の帰属を見ない（帰属検査は同 suite の第 2 部で、版節を新設した直後の compare リンクが無い間は走らない）
- 最新の日付付き版節に書いた path-like の backtick（`skills/...` / `scripts/...` 等）は、その節の compare 範囲で実際に追加・変更された path だけにする。未変更 path の誤帰属は `tests/changelog-public-tags/` の帰属検査が検出する（マーカーの無い bullet は対象外）

## [Unreleased]

## [4.5.0] - 2026-12-24

### 追加

- `/long-run` を追加した。関連する Issue を PR 単位の塊に束ね、始める前に決めたいことを推奨案つきの 1 つの一覧で聞き、答えがそろうと実行票の Issue を 1 件と、Claude Code の `/goal` にそのまま貼れる文を作る。「長時間実行」「寝ている間に進めて」で起動する。対象は Claude Code だけで、ほかのホストでは未対応と表示して終える。
- 任せる範囲の既定は「PR まで」。「マージまで」は、始める前にはっきり答えた回だけにする。セキュリティに関わる見込みの塊は、塊ごとに答えを取る。承認していない塊が実装後の差分で当たった回は、マージせず朝の確認へ回す。答えは手元に写しを残し、始めた後に実行票が書き換えられても承認は広がらない。マージすると自動で本番へ反映されるリポジトリでは「PR まで」に固定する。
- 補助スクリプト `scripts/long-run-check.sh` を追加した。実行票の本文を読み、続けるか終えるか（8 時間・4 塊・2 塊続けて失敗のどれかで終える）と、マージしてよいかを、理由と現在時刻つきで出す。実行票を読めない・書式が違う・塊が 0 件の回は「続ける」にならない。
- `/close-issue` の受け入れ条件の照合に、長時間実行で事前の承認がある「決めきれない部分を決定 Issue へ移す」扱いを足した。承認が無い回と、実装が終わらなかった条件には使えない。
- 決定木の葉の上限を 65 に上げた。

### 変更

- 同梱テストの shell 静的検査 `shellcheck` を、対象ファイルを分担する 2 本の suite（`shellcheck` と `shellcheck-part2`）へ分けました。検査する対象と重大度は変わらず、1 本あたりの CPU 時間が時間予算の上限に収まります。別のファイルから読み込む関数の定義も、渡した一覧に関係なく追跡します。shellcheck を導入していない環境で同梱テストを回すときは、`FF_RUN_ALL_ALLOW_SKIP="shellcheck shellcheck-part2"` のように 2 本とも許可してください。
- PR の状態を調べるだけのコマンド（`gh pr view "$PR" --json state,mergedAt` など）で、マージの検査ガードが「検査を省略しました」と知らせないようにしました。マージを実行しないことがコマンドの字面で明らかな操作だけが対象です。字面から明らかでない形で知らせる範囲と、マージの件名を確かめられないときに止める条件は変えていません。
- マージの検査ガードと、同じ Issue のブランチと PR を探すガードが、確認できなかったときに出す通知を詳しくしました。何を確認できなかったか、ガードは操作を止めていないこと、手で確かめる方法が分かります。通知に、本文・ファイルのパス・変数の値は出しません。
- 同梱テスト `scripts-node-tests`（開発元のファイルだけを調べるテスト）が回す node テストを、3 本から 4 本に増やしました。公開側の週次テストでは、これまでどおり対象から外しています。
- 同梱テストのランナー `tests/run-all.sh` が、既定ブランチの前進を見る 2 本（`changelog-fragments` と `shared-version-convergence`）を最初に起動するようにしました。これまでは前回の所要が長い順だったので、この 2 本の開始が走行の後半になり、走行中に別の変更がマージされただけで、ほかの検査がすべて通ったゲートが赤になっていました。変わるのは既定の並列実行の起動順だけで、検査の対象・合否の判定・出力の並びは変わりません。
- 同梱テスト `l4-declarations` が、`decision-tree` フックの時間切れ（起動から 4.3 秒）と、利用者の宣言（`FF_DEV_TOOLKIT_SKIP=decision-tree`）による停止を見分けるようにしました。どちらの回も判定の記録が残らないので、記録の有無だけでは区別できません。区別しないと、混んだ環境では変更と関係なくテストが赤になり、フックが宣言を無視する不具合も時間切れと重なると見逃します。フックの動作は変わりません。
- 同梱テスト `changelog-public-tags` は、公開タグの一覧かタグの中身の取得が、転送の停滞か切断で失敗したときだけ、1 回やり直します。これまでは通信が一度止まるだけで、変更と関係なくテストが赤になりました。2 回とも停滞か切断で失敗した回と、認証の失敗・タグの不在は赤になります。
- 同梱テスト `decision-tree` は、同じセッションの hook が重なる場面の検査（F22）を、hook の時間切れ（起動から 4.3 秒）で記録が残らなかった回に限り、合わせて 3 回まで回します。混んだ環境で、変更と関係なく赤になるのを減らすためです。3 回とも時間切れの回と、記録が壊れた回は赤になります。hook の動作は変わりません。
- 同梱テスト `precommit-exec-bit` は、一時リポジトリの複製中に git の自動整理が裏で始まらないようにしました。これまでは整理と複製が重なった回だけ、変更と関係なく赤になりました。

### 修正

- 公開リポジトリの週次 CI が健全かどうかの判定で、ログの保持期限が切れた数か月前の実行を「最新の結果」と取り違える不具合を直し、同梱テスト `weekly-health-contract` と `github-input-release` をその判定に合わせました。GitHub は期限切れの古い実行の更新時刻も動かすため、直近の試行の開始時刻（`run_started_at`）で最新の実行を選び、鮮度もそこから数えます。古い実行をやり直した結果は、これまでどおり最新として扱います。判定するスクリプトは開発元だけで使うもので、プラグインの使い方は変わりません。
- レビューの巡回上限（既定 2 巡）を数えるフックが Bash のコマンドを読み違え、起動を数え落としたり、読むだけのコマンドを 1 巡に数えたりする不具合を直しました。コマンドの読み方（引用符・置換・コメント・ヒアドキュメント）は、ほかのガードと同じ字句解析（`tests/lib/review-shell-lex.sh`）にそろえました。
- 数えるようになった起動の例は、`&` や `|&` の後ろの起動、二重引用符で囲んだ `$(…)` の中の起動、`FOO="a b"` のように空白を含む値を前に付けた起動、`bash -c '…'` の先頭の起動、`echo` でファイルへ書き出してから `bash` で実行した回、`git submodule foreach` / `git bisect run` / `git rebase --exec` に渡した起動です。
- 数えなくなったコマンドの例は、`git commit -m` や `gh pr create --body` の本文に書いただけの起動、実行しないヒアドキュメントの本文、書き出したスクリプトを `cat` や `bash -n` で読むだけの回、`)` の直後のコメント、`--output-dir "$( (cd /tmp; pwd) )/o"` のような値の後ろに `--dry-run` を付けた回、観点の一覧を出すだけの `codex-review.sh --list-reviewers` です。
- 引用符やヒアドキュメントが閉じていないコマンドは、これまでどおり引用符を見ない読み方で判定します。上限の値は変わりません。
- 1 巡だけ通す `FF_REVIEW_ROUND_ACK=1` は、`FF_REVIEW_ROUND_ACK=1 bash -c '…'` のように外側へ付けた場合も中の起動へ届きます（中で `unset` した場合や、書き出したファイルの中の起動へは届きません）。
- 同梱テスト `guard-effort-actual` が、一時ディレクトリの名前に偶然 `gh` が入った回だけ赤になる揺れを直しました。フックの動作は変わりません。
- 長いコマンドで、終了コードのガードと認証設定の表示ガードの検査が時間切れになる不具合を直しました。macOS 標準の bash 3.2 では、調べる時間がコマンドの長さの 3 乗で伸び、64 KB の HTML をヒアドキュメントで書くと 40 秒たっても終わりませんでした。同じ長さを 1 秒前後で調べ終えます。止める・知らせる・通すの判定は変えていません。
- 長いコマンドで、Bash のフックがまとめて時間切れになる不具合を直しました。すべてのフックが 1 つの一時ファイルから入力を同時に読んでいたため、macOS 標準の bash 3.2 では互いに待たされ、256 KB のコマンドでは半分以上のフックが検査の途中で打ち切られることがありました。長い入力は、フックごとに別のファイルで渡します。
- 長いコマンドが、全件ゲートの走行中に作業ツリーの変更を止めるガードの時間切れで実行できなくなる不具合を直しました。ゲートが走っていないときにも起きていて、macOS 標準の bash 3.2 では 64 KB のコマンドで制限時間の 30 秒を超えていました。zsh の展開ガードは属性の多い HTML で、`gh pr create` や `git checkout` などを調べるほかのガードは改行が CRLF の長いコマンドで、同じように遅くなっていたので直しました。
- フックが時間切れになったときの通知を、番号だけの「hook 12 は時間内に完了しませんでした」から詳しくしました。フックのファイル名、制限時間、そのフックの検査が済んでいないこと、操作を止めたかどうかが分かります。コマンドの中身は通知に出しません。
- `gh pr create --body-file` の本文から、閉じる Issue を見落とす不具合を直しました。これまでは 401 行目より後ろを読まず、ディレクトリを渡したときや、同じコマンドの前の部分で本文ファイルへリダイレクトか `tee` で書き込むときも、確認できたものとして黙って通していました。今後は先頭の 256 KiB まで読み、確かめられない本文は理由を付けて知らせます。本文に FIFO（名前付きパイプ）を渡すと、ガードが時間切れまで止まる不具合も直しました。
- Claude Code v2.1.345 以降で、`echo =====` のような `=` で始まる語を含むコマンドが、zsh の展開ガードに止められる不具合を直しました。この版から Claude Code がフックの入力に `model` を載せるようになり、`model` の有無で Codex と見分けていた判定が、Claude Code を Codex と読み違えていました。入力に `context_window` があり `turn_id` が無いときも Claude Code と読むようにしています。素の zsh で動くホストと、Claude Code から起動した Codex・grok・Google Antigravity では、これまでどおり止まります。
- 同じ読み違えで効かなくなっていた、引用符の無い glob（`grep --include=*.md` など）を引用して実行を続ける動きが、Claude Code で元に戻ります。`rm -f` に引用符の無い glob を渡したときの案内も、Claude Code の zsh で使えない `(N)` の書き方を含まない形へ戻ります。
- 同じ読み違えで、Claude Code v2.1.345 以降では、マージなどの作業の終わりに自動で始まる振り返りが一度も始まらなくなっていた不具合を直しました。始まらないことの通知も無かったため、気付けませんでした。
- 同じ読み違えで効かなくなっていた、次の 2 つも Claude Code で元に戻ります。終了コードを取り違えるコマンドを、止めずに安全な形へ書き換えて実行を続ける動きと、ファイルの本文でバックスラッシュが減る書き方を実行前に止める検査です。
- `/merge-cleanup` が、作業中にネットワークが切り替わったときなどに、リモートブランチを削除する `git push` の応答を待ち続けて終わらない不具合を直しました。`git` の通信は、応答が 60 秒無ければ失敗で終わります。`/merge-cleanup --sweep` の `--fetch` も同じです。秒数は `git` の環境変数 `GIT_HTTP_LOW_SPEED_TIME` で変えられます。数えるのは通信がほぼ止まっている時間だけなので、時間のかかる pre-push フックは打ち切りません。SSH では、接続が途切れたときに同じ秒数で終わります（接続が生きたまま相手の `git` だけが止まったときと、`ControlMaster` で接続を使い回しているときは対象外です。ssh のコマンドを自分で設定している場合は、その設定に従います）。接続の確立で止まった場合（TCP は OS の時間切れまで、HTTPS の TLS は最長 300 秒）と、`gh` の通信には効きません。
- `/merge-cleanup` で削除の `git push` が失敗したとき、リモートの状態を測り直すようにしました。応答だけが届かず実際には消えていた場合は、成功として後片付けを続けます。まだ残っている場合と、状態を測れない場合は、その旨を表示して失敗として報告します。
- バックグラウンド実行の終了コードのガードが、負荷などを待つ繰り返しとゲートを 1 行に書いたコマンドを、終了コードを返していても止めていた不具合を直しました。上限つきの `until`・`while`・`for` で待ち、同じ行でゲートを動かして `rc=$?; exit $rc` で返す形を、もう止めません。繰り返しの条件か本体に検査がある形、末尾の `exit $rc` を落とした形、上限を字面から読み取れない待ちは、従来どおり止めます。フォアグラウンドの実行の判定は変わりません。
- Windows（Git Bash）で、作業経路を判定するフックが時間切れになった後も、子の `route.sh` と git が終わらずに残り、メモリと CPU を使い続ける不具合を直しました。Windows のホストは時間切れのときに起動役の bash しか止められず、フックの本体は最後まで走り続けていました。フック（`hooks/decision-tree.sh`）が自分でホストの制限時間より短い上限を持ち、超えたら子の git ごと止めて、`(unmeasured)` の 1 行を残して抜けるようにしました。フックが先に止められた回も、残った処理は上限の後に消えます。途中で止めても git の index とロックに触れないよう、フックからの判定は index の写しを読みます。Windows で、git がサブモジュールの中で起動した git だけは止まらず、自分の仕事が終わるまで残ります。
- 同じフックが、追跡していないファイルの多いリポジトリで時間切れになりにくくなりました。追跡していないファイルを 1 件ずつ最後まで数えていたのを、変更が小さくないと決まった時点（行数の上限を超えたとき、またはバイナリがあったとき）で数え終えるようにしました。経路の判定とその理由は変わりません。ただし、数え終えた後ろに読めないファイルがある回は、判定不能ではなく経路を返します。`scripts/decision-tree/route.sh` を直接使うときの出力は、これまでと同じです（新しい動きは、オプション `--route-only` と `--scratch` を付けたときだけです）。
- `/merge-cleanup` で残すブランチを指定する `FF_MERGE_CLEANUP_PROTECT_BRANCHES` の区切りを間違えても、保護されないまま片付けが進む不具合を直しました。区切りは `:` です。空白で区切ると、これまでは全体が 1 つのパターンになり、既定の `release/*` の保護まで消えていました。今後は `/merge-cleanup`・`--sweep`・`finish.sh precheck` のどれでも、削除の前にエラーで止まります。空白区切りの値を設定している場合は、`:` 区切りへ直してください。
- `/merge-cleanup` の `--dry-run` と `--sweep` の試し実行で、指定したパターンに一致するブランチが 1 本も無いとき、そのパターンを名指しするようにしました。`,` で区切った間違いなどに、削除の前に気づけます。`--dry-run` でリモートの削除候補があるときは、残したいブランチを候補から外す指定の書き方も 1 行出します。どのブランチにも一致しなかったパターンは、この書き方に引き継ぎません。
- 同梱テストの shell 静的検査（`shellcheck` と `shellcheck-part2`）が、Ubuntu 24.04 標準の shellcheck 0.9.0 と、Debian 13 の 0.10.0 で必ず赤になる不具合を直しました。この 2 つの版が見つけられない指摘は、1 行で知らせます（後で読み込む関数を先に呼ぶ、ファイルをまたぐ誤り。0.11.0 なら見つかります）。確認していない版で同じ指摘が出ないときは、版の問題であることと 0.11.0 の入れ方を示して止まります。
- Windows の Git Bash で `/multi-review` を使うと、PR が閉じる Issue の受け入れ条件とスコープ外が、レビュー担当へ渡らない不具合を直しました。起動時に `section extraction failed` と表示したまま、レビューは受け入れ条件なしで続いていました。macOS と Linux の動作は変わりません。
- 同梱テストが一時リポジトリを作る共有部品 `tests/lib/git-fixture.sh` で、git の自動整理（`gc.auto` と `maintenance.auto`）を止めるようにしました。commit の直後に裏で始まる整理と一時リポジトリの複製が重なり、変更と関係のないテストがまれに赤になる揺れを防ぎます。プラグインの使い方と、導入先のリポジトリの git 設定は変わりません。
- `/retrospective` が、ツールキット自体（スキル・hook・同梱スクリプト・テンプレート）の観測を、導入先ごとの台帳に分けて書いていたため、同じ問題が別々の導入先で起きても再発の回数が合算されず、改善の提案に届かない不具合を直しました。開発元のリポジトリが非公開で、書き込み権限があると確かめられた環境では、その観測を開発元の台帳へ直接記録し、同じ主張があれば回数を 1 増やします。導入先の台帳には、そのプロジェクト固有の観測だけを書きます。書き込めない環境の動作は変わりません（これまでどおり、作業中のリポジトリの台帳へ記録します）。
- `finish.sh` に `toolkit-ledger open` と `toolkit-ledger close` を追加しました。開発元の台帳を使い捨てのクローンとして開き、記録を送り終えたら片付けます。公開リポジトリへは送らず、未送信の記録が残るクローンは消しません。

### セキュリティ

- 同梱 MCP の lockfile で、MCP SDK の runtime 依存の hono を 4.13.18 から 4.13.28 へ上げ、GHSA-fchq-xxfc-3c5m（AWS Lambda アダプターが `Host` ヘッダーを確かめずに URL へ入れる。最初の修正版は 4.13.26）に対応しました。hono は配布用の stdio MCP（`dist/index.js`）には含まれず、再ビルドの結果も変わりません。

## [4.4.0] - 2026-12-23

### 修正

- バックグラウンド実行の終了コードのガードが、ゲートの終了コードを正しく返しているコマンドまで止めていた不具合を直しました。ゲートの前に `date`・`pwd`・`node -v`・`git rev-parse HEAD` などを置いた形と、`rc=$?` と `exit $rc` の間に表示のコマンドを挟んだ形を、もう止めません。ログへ出力したゲートの終了コードを直後の `rc=$?` で受け、書き換えずに末尾の `exit $rc` で返していることをコマンドの字面から確かめられるときだけ通すので、`exit $rc` を落とした形、`exit 0` に替えた形、`rc` を書き換えてから返す形、ゲートと `rc=$?` の間に別のコマンドを挟んだ形、前のゲートの終了コードを受けずに次のゲートへ進む形は、従来どおり止めます。
- 出力をファイルへ向けていない検査（`npm run lint` など）の失敗は、ゲートの前と後のどちらに置いても、ゲートの終了コードを返していれば止めなくなりました。`node -v` のような確認のコマンドと字面で区別できないためです。止めたい検査は、環境変数 `FF_EXIT_CODE_GUARD_GATES` にコマンドの先頭部分を書いて宣言してください。フォアグラウンドの実行の判定は変わりません。
- 公開リポジトリの checkout で、同梱テストの `repository-test-contracts` と `review-freeze-contract` が「配置の判別が食い違います」で失敗する問題を直しました。公開物に `ff-dev-hooks` が加わったことで、公開 checkout も開発元のリポジトリと同じく複数のプラグインを収録するようになり、配置の判別がそれを開発元の標識と読んでいました。判別では公開物に同梱するプラグイン（`ff-dev-toolkit` と `ff-dev-hooks`）を数えないようにし、開発元では、公開対象のプラグインがすべて同梱の名簿に載っていることも確かめるようにしました。プラグインの機能と、導入先での動作は変わりません。

### ドキュメント

- 開発元の公開手順に触れる説明が、今の流れと一致するように直しました。`skills/spec-driven/SKILL.md` は、共有の CHANGELOG に通常の Pull Request では書かないことを先に伝えます。`skills/pre-commit-check/SKILL.md` は、変更点の断片を付け忘れたときに増える作業を、断片を足す Pull Request と dry-run のやり直しとして説明します。`tests/changelog-public-tags/verify.sh`・`tests/lib/changelog-fragment-guard.sh`・`tests/sync-sha-contract/changelog-fragment-runtime.sh` のコメントも同じ流れに合わせました。スキルの手順と検査の動作は変わりません。

## [4.3.0] - 2026-12-22

### 変更

- Codex CLI 向けフック定義と実行時依存ファイルを独立プラグイン `ff-dev-hooks` へ分離しました。本体 `ff-dev-toolkit` 側の `hooks/hooks.codex.json` は自動フォールバックによる二重登録を抑止する空定義になり、スキル・文書だけの更新でフックの再承認が起きなくなります。Codex CLI 利用者は `ff-dev-hooks` を追加導入し、初回フック承認を実施してください。構成診断は `scripts/check-codex-hooks-setup.sh` で確認できます（Claude Code / grok CLI / Google Antigravity は既存のまま変更ありません）。
- `out-of-scope-issue` と `workflow-doctor` のスキル説明文を短くしました。説明文は起動の判断に必要な条件と呼び出し語を中心にし、処理の手順と検査項目の一覧は本文に任せています。呼び出し語は変わりません。

### 修正

- レビュー巡回の上限（既定 2 巡）を数えるカウンタが、レビューを起動していないコマンドまで巡として記録し、上限に達したブランチで止めていた不具合を直しました。`grep -n "A\|B=" …/scripts/multi-agent.sh` のように、引用符（単一・二重・`$'…'`）の中に `|` / `;` / `&&` や改行があり、その後ろの、引用符の外の引数にスクリプトのパスが来る読み取りコマンドを、もう起動とみなしません。検索語の中のエスケープした `\|`（直前のバックスラッシュが 1 つ）の後ろにパスがある読み取り（`grep -rn "scripts/multi-review.sh\|scripts/multi-agent.sh" plugins/`）も数えません。バックスラッシュが 2 つ以上続く `|` と、エスケープした `;` / `&` の後ろは、実行される文字列で本物の区切りになりうるので従来どおり数えます。二重引用符の中の `$(…)` とバッククォートはコードとして扱うので、`out="$(cd "$R" && bash …/multi-review.sh)"` のような起動は従来どおり数えます。語頭の `#` から行末まではコメントとして読み（`)` の直後の `#` は、`$(…)#x` の語の続きとサブシェルの後のコメントを見分けずに、従来の分け方で判定します）、コメントの中の `don't` のようなアポストロフィで後続の起動を見落とすことはありません。行継続は bash と同じく、コメントの中と `\\` で終わる行では続けません。heredoc の終端は bash と同じく行全体の一致で見ます（ハイフン付きの heredoc だけ行頭のタブを除きます）。同じ行で閉じる算術（`$((…))` や `((…))`）の中の左シフト演算子は heredoc として読みません。閉じ方が算術でない形は heredoc として扱い、数える側に倒します。引用符とコメントの中身も、最初の区切りより前（引数そのもの）を除いて別に判定します。そこに起動の形（パス付きか、シェル経由のスクリプト名）があり、引用符を見ない従来の分け方でも起動と読める入力は数えます。このため、`bash -c '…'`・`eval "…"`・`ssh host '…'`・シェルへのパイプや here-string・プロセス置換に渡した文字列の中の起動は、実行する側の名前によらず従来どおり数えます。`git commit -m "…; bash …/multi-review.sh …"` や `grep -nE "foo|/x/scripts/multi-agent.sh"` のように、引用符の中でエスケープしていない区切りの後ろに起動の形がある読み取りは、実行される文字列と構文で見分けられないので、従来どおり数えます。一方、引用符の中の PATH 上の素の名前での起動（`bash -c 'cd /x/scripts && multi-review.sh'`）は、検索語の素の名前と見分けられないので数えなくなりました（このプラグインはスクリプトを PATH に置きません。巡はスクリプト側のゲートが数えます）。引用符・置換・heredoc が閉じていない入力は、従来の分け方で判定します。
- 委譲レビューの応答の取り出し（`multi-agent.sh --extract-subagent-response`。`=` で値を続ける形を含む）と、構文検査（`bash -n` / `sh -n` / `zsh -n`。短いオプションの束に `n` を含む形）も、巡を始めない単独操作として数えなくなりました。引用符の中にある語（`--description "a; --dry-run b"` の `--dry-run` など）は、オプションとして読みません。二重引用符の中の `$(…)`・`${…}`・バッククォートと、プロセス置換の中の語は 1 つの引数の値の続きとして読み、閉じたら値の外へ戻ります（括弧は中の引用符の外でだけ、開いた側の種類だけを数えます）。起動と読んだコマンドの値が最後まで閉じないとき（値の閉じ方を読み違えた印です）は、コマンド全体を従来の読み方で判定し直します。このため、`--output-dir "$(mktemp -d)/output" --task explore` の後ろの `--task explore` のような、値の後ろの単独操作は従来どおり読みます。引用符の外の `$(…)` などの中の語は、展開の結果が語に分かれて引数になりうるので、従来どおりオプションとして読みます。`bash -n X && bash X --base main` の後ろの起動のような本物のレビューの起動は、従来どおり 3 巡目で止めます。上限の値と `FF_REVIEW_ROUND_ACK=1` の運用は変わりません。
- 開発元の公開同期手順にある「別の作業が同期の途中か」の判定を、今のリリース方式で成り立つ材料へ直しました。以前の判定は、今は作られない Pull Request を探していたため、材料の 1 つが常に「該当なし」になっていました。あわせて、判定の手順を実際に動かして、途中と読む入力・読まない入力・材料が取れずに中断する入力を確かめるテストを加えました。プラグインの機能と、導入先での動作は変わりません。
- Git ワークフローのテンプレートで、公開同期 1 周の所要時間の目安が実測より短くなっていたため、「20 分規模」から「1〜3 時間」へ直しました。並行マージの静止を確かめるときに待つ時間の目安です。

### ドキュメント

- レビュー・実装の観点ファイルと導入ガイドで、規約の入口として `AGENTS.md` を先に挙げるようにしました。`AGENTS.md` だけを置いたプロジェクトでも、AI レビュー担当が規約ファイルを見つけられます。`CLAUDE.md` を使っているプロジェクトでは、これまでどおり `CLAUDE.md` も規約の出典になります。
- 開発元の公開手順を説明するコメントに、今は作らない Pull Request を前提にした記述が残っていたため、直接 push するリリースコミットの流れに合わせて直しました。対象は `scripts/check-version-claims.sh` と、CHANGELOG の比較リンクを確かめるテスト（`tests/changelog-public-tags/verify.sh` と `tests/changelog-public-tags-selftest/verify.sh`）のコメントです。検査の動作は変わりません。

## [4.2.1] - 2026-12-21

### 修正

- Windows の Claude Code デスクトップ版で、委譲レビューの応答を取り出す `multi-agent.sh --extract-subagent-response` が `empty transcript` で止まる不具合を直しました。デスクトップ版の Agent ツールが返す出力ファイルは 0 バイトの通常ファイルで、応答の実体を指していません。Claude Code では出力ファイルのパスを渡さず、Agent ツールが返したエージェント ID を `--extract-subagent-response --agent-id ID --output-file PATH` の形で渡してください。スクリプトが今のセッション（`CLAUDE_CODE_SESSION_ID`）の `subagents/agent-ID.jsonl` を自分で探し、別のセッションの ID・存在しない ID・置き場の途中の symlink は何も書かずに止めます。権限などで調べられない置き場があるときも、見つからない扱いにせず理由を示して止めます。
- 委譲時の案内（手順 2、HTML 実体参照で採用を断ったときの再取り出しの案内、統合レポートの未回収・採用拒否の節）も、Claude Code ではこの ID の形だけを示すようになりました。Codex CLI・grok CLI・Google Antigravity は従来どおり transcript のパスを渡します。macOS / Linux で出力ファイルの symlink を渡す従来の形も引き続き動きます。
- Windows の Git Bash で `finish.sh precheck` が変更ファイルを 1 件も読めず、専用セキュリティゲートの要否を判定できずに止まる不具合を直しました。同じ形で CR を外せていなかった knowledge-commit の GH_HOST の照合とマージラッパーガードの PR URL の解析も直し、コマンド置換の中に CR を直接書いた形を止める検査を加えました。
- 同じ直しで、導入先へ配置するレビューシムのテンプレート `scripts/templates/codex-review.sh` の内容も変わりました（診断用の内容 ID で CR を外す書き方だけで、振る舞いは変わりません）。シムの内容を pin している導入先は、toolkit 更新後に setup を再実行してシムを置き直し、pin（シムの内容ハッシュを固定するテストなど）を新しい内容へ更新してください。

## [4.2.0] - 2026-12-20

### 追加

- `/workflow-doctor` で導入先の再レビュー方針とグローバル設定の食い違いを確認できます。`--review-rounds` で巡回の実績を集計し、`--probe-reviewer` で指定した担当の応答を確認できます。

### 変更

- `/merge-cleanup` をメインのチェックアウトから実行したとき、base を別の clean な worktree が保持していても、その worktree を detached HEAD へ移さなくなりました。代わりに自分を `origin` 側の base の detached HEAD へ切り替えて掃除を続け、サマリーに base へ戻すコマンドを出します。`--dry-run` の予定も同じです。従来どおり別の worktree を退避して base へ戻りたいときは `--detach-base-worktree` を付けます。
- 通常 PR の検査を直接関係する範囲に絞り、リリース前は全件を維持します。`/verify-gate` は導入先が定義した `verify:gate:pr` を通常 PR 用に利用できます。
- 専用セキュリティゲートが必要な PR では、作成前とマージ前に担当・指摘件数・最新 HEAD と比較元を照合します。開始不能・中断時は理由と同じ差分の代替レビュー結果が必要です。`SECURITY_RECORD_GATE=recorded` だけで成功とせず、終了コードと `SECURITY_REVIEW_GATE` を確認してください。ファイル入力には `baseRefOid` も含めてください。

### 修正

- Claude Code の非同期レビューで起動結果の ID を照合し、完了した委譲レーンだけを解放します。他の観点が実行中なら作業ツリーの編集は引き続き停止します。
- `--continue-review` でホストの委譲応答を取り込むとき、同じ入力で完了した外部 CLI の結果を検証して引き継ぎ、指摘が再実行で入れ替わるのを防ぎます。`FF_REVIEW_RERUN_EXTERNAL=1` で再実行も選べます。
- 公開前の検査で一時リポジトリの初期化を繰り返す回数を減らしました。検査項目と時間の上限は従来どおりです。
- `/ace-setup` 単独で導入しても初回の知見を索引に追加できるように、見本を消す際に表のヘッダを残します。配置しない文書のコピー元を示し、再利用レポートは導入先に npm スクリプトがなくても実行できるようにしました。
- Claude Code の Bash が `noequals`・`nobareglobqual` の zsh で動く実態に合わせ、`rm -f` の案内から `(N)` を外し、`=` で始まる語を拒否・書き換えせずそのまま通すようにしました。素の zsh で動く他ホストの判定は変わりません。
- Bash で長い説明に `gh pr merge` と書いただけで未検査の警告が出る問題を修正しました。コマンドは 32 KiB まで解析し、実際に squash マージする場合は件名と本文を合わせて 16 KiB まで検査します。`--body-file` の読み込み上限は従来どおり 8 KiB です。
- Google Antigravity 向け双方向 hook シム（hook-shim.sh）で edit_file の Edits 配列形式を要素ごとに Edit へ展開して検査するようにし、複数箇所同時編集でも保存時ガード（guard-shell-save）が効くようにしました。

## [4.1.0] - 2026-12-18

### 変更

- zsh ホストで値の分からない未引用の `$VAR` / `${VAR}` を含む Bash 呼び出しへの警告を、実行前に利用者の画面（`systemMessage`）へ表示しないようにしました。値の分からない変数は対応が要るかを判定できず、固定の一覧を 1 件ずつ検索する `for` のような引用の要らない呼び出しでも、セッションの初回ごとに表示されていたためです。エージェントへは引き続き実行後の `PostToolUse` の `additionalContext` で知らせます。一覧値を代入した変数の未引用展開と、語頭の `=` による equals 展開の停止、判定不能の通知、権限モードが bypassPermissions のときの単語分割の書き換えとその通知（セッションで 1 回）は変わりません。
- 起票ラベル契約ガード（`guard-issue-labels.sh`）は、種別と優先度のラベルが揃った `gh issue create` では、`follow-up` ラベルの有無によらず何も表示しないようにしました。起票が PR レビュー由来かをコマンドから判定できず、着手前の起票にも毎回案内が出ていたためです。種別・優先度の欠落で止める動作と、`follow-up` を種別として数えない判定は変わりません。

### 修正

- ホスト委譲付きの継続レビューで、収束確認のために巡回上限を免除した HEAD の委譲レーンも、追加の承認なしで起動できるようにしました。
- レビュー中に fetch で base が前進しても、差分が同じなら起動時のコミットを使って配布します。HEAD や差分などが変わった場合は配布を止め、変わった項目と前後の値を表示します。

## [4.0.0] - 2026-12-17

### 破壊的変更

- `FF_REVIEW_ROUND_ACK=1` の意味を変えました。これまではレビュー巡回の上限を超える起動をそのまま通していましたが、Claude Code の hook は利用者への確認に回すようになりました。停止文には差分の規模も出ます。**復旧手順**: 対話中は、確認に許可と答えればその 1 巡だけ起動します。確認に答えられない非対話の実行では起動が止まるので、上限を使わない運用では環境変数 `FF_REVIEW_ROUND_LIMIT=0` でゲートを外すか、`FF_REVIEW_ROUND_LIMIT` で上限を上げてください。hook が動かないホストでの `multi-review.sh` / `multi-agent.sh` の挙動は変わりません。

### 追加

- 受け入れ条件の外・信頼境界の外にある Critical を、根拠と承認記録を付けた `dismissals.json` で棄却できるようにしました。`review-evidence.py findings` で指摘の ID を確かめ、`review-evidence.py dismiss` で登録します。棄却した指摘だけが解消扱いになり、ブロック対象の観点に未解消の Critical が残る場合や、理由・承認記録が空の場合、指摘と一致しない場合は従来どおり証跡の検証が失敗します。
- `--continue-review` を付けた 2 巡目以降のレビューは、Critical と Warning の報告を、前回指摘の解消確認・修正が生んだ退行・重大な事実誤認に絞るようになりました（それ以外の新しい指摘は Suggestion 止まり）。比較の起点は、起動する観点が最後に完了したレビューです。観点によって最後に完了した巡が違うときは、見落としを防ぐため PR 全体を見ます。前回の指摘一覧、`--description` に書いた `Trust Boundaries / Non-Goals` 節、前回以降の差分を引き継ぎます。1 巡目のレビューは従来どおり全範囲を見ます。

### 変更

- `finish.sh precheck` は、PR 本文の Issue 参照が Refs だけの squash マージで、コミット件名の `fix: #N` などが Issue を閉じうるとき、`--subject` / `--body` を省略しても止まらなくなりました。PR タイトルに PR 番号を添えた件名と、PR 本文の Refs 行を本文とする既定値を組み立て、Issue を閉じないことを検査してからマージコマンドに載せます（`MERGE_MESSAGE_SOURCE=default` が出ます）。PR タイトル自体が Issue を閉じる場合、本文に Closes がある場合、既定値が Issue を閉じる場合は従来どおり止まり、明示した `--subject` / `--body` は引き続き優先されます。
- `--continue-review` で、親の差分内の修正なら Critical が残る全観点を指定して再検証できるようにしました。通過済みの観点を引き継ぎ、対象漏れや新規ファイルの追加があれば起動前に停止します。
- `multi-review.sh` に空でない `--description` を付けたレビューにも、Issue の受け入れ条件・スコープ外と PR 本文を自動で渡すようになりました（これまでは説明文を付けると取得しませんでした）。プロンプトでは、手書きの説明文と自動取得した文を見出しで分けます。取得できないときは理由を 1 行出し、説明文だけで続けます。自動取得を止めるときは、これまでどおり空の説明文（`--description ""`）を渡します。
- 説明文を付けたレビューを、同じ HEAD で初回と同じ説明文を付けて `--resume` したとき、最初に取得した受け入れ条件をそのまま使うようになりました。途中で Issue が書き換わっていても取得し直しません。説明文を変えた、または付け忘れた再開は、別の入力として取得からやり直します。
- レビューが上限に達したら、AI が受け入れ条件と最新のコメント、各巡の指摘と差分から原因を調べ、解決策と確認方法を示します。合意済みの範囲で修正と検証を進め、仕様の矛盾など判断が残る点だけをまとめて質問します。追加レビューや Critical の棄却には、引き続き利用者の承認が必要です。

### 修正

- 複数 AI レビューで、リポジトリの外にある `.review-results` などの出力先の中の復旧ディレクトリ（`.recovery-` で始まる名前）を出力先にした実行がもう一度失敗したとき、次に案内する復旧先が、その中ではなく親フォルダの直下になる不具合を直しました（`scripts/lib/multi-agent-boundary.sh`）。復旧先を親の直下へ並べるのは、このリポジトリ自身の既定の出力先にある復旧ディレクトリだけになります。
- 出力先の所有マーカーは、ツールが書く 3 行と完全に一致するものだけを受け付けるようになりました。同じ行の重複や空行の追加があるマーカーは、出力先の指定の書き方にかかわらず拒否します。正しいマーカーは、これまでどおり別の書き方で指定しても同じディレクトリとして扱います。
- リポジトリ内に作成した worktree でセッションを開いたとき、親の作業ツリー直下の `CLAUDE.md` が独立行の `@AGENTS.md` で同じ場所の `AGENTS.md` を読み込んでいれば、警告が出ないようにしました。親の `CLAUDE.md` が本文の写しのままの場合は引き続き警告します。
- 同梱の検査 3 本（`plugins/ff-dev-toolkit/tests/gh-auth-doctor/verify.sh`・`plugins/ff-dev-toolkit/tests/github-input/verify.sh`・`plugins/ff-dev-toolkit/tests/github-input-precheck/verify.sh`）が、`rm` の前に独自の確認を挟む環境（Claude Code のシェルなど）で終わらずに止まる不具合を直しました。確認の仕組みは働いたままで、検査は最後まで進みます。
- 同梱のテスト（`plugins/ff-dev-toolkit/tests/sync-sha-contract/release-issue-runtime.sh`・`plugins/ff-dev-toolkit/tests/sync-sha-contract/verify.sh`）へ、公開リリース受付更新における期限切れロック自動引き継ぎ・期限内ロック尊重・同時引き継ぎ排他・公開リリース担当の不変と不正時刻の拒否を検証するケースを追加しました。
- 検査が 1 本終わらないとテスト全体の結果が出ない問題を修正しました。逐次・並列とも、前回の経過時間に応じた上限を超えた検査を名前とともに失敗として報告し、残りの検査を続けます。監視には Perl を使います。

## [3.4.0] - 2026-12-14

### 修正

- Copilot CLI が未導入でも公開前の検査を通過できるようにしました。導入済みの場合は引き続き `--help` でオプションの形式を確認し、検査に失敗すると公開を止めます。
- `/out-of-scope-issue` で構造的対策を起票するときは、規模を問わず `/create-issue` を通すようにしました。規則の追加や全件の判定の一致を求める受け入れ条件は、起票前に検証できる振る舞いに書き換えます。

### ドキュメント

- テスト戦略とワークフローのテンプレートに、検出力を確かめながら検査を絞る方法と、レビュー中のやり直しを減らす手順を実測例とともに追加しました。

## [3.3.0] - 2026-12-13

### 変更

- `/pre-commit-check` のプリフライトで、stage したファイルがすべて ff-dev-toolkit の外にある回（他のプラグインのスクリプトだけを変えた回など）には、`run-all` の自己検証（数分かかる）を回さないようにしました。固定表に種別 J（ff-dev-toolkit を含む shell の回）を足し、`run-all` を種別 C から移しています。`*.sh` を stage した回（種別 C）で ff-dev-toolkit の中の変更が 1 つでも含まれていれば、その変更が `*.sh` 以外でも従来どおり `run-all` を回します。リポジトリ全体の `*.sh` を検査する `repository-test-contracts` と `shellcheck` は、置き場所を問わず回します。

### 修正

- GitHub チェックがないプロジェクトで、domain の反映確認時に `--local-gate` が記録器の追加項目を拒否する問題を修正しました。全件ゲートが検査名の一覧を渡している場合は、`--result` に成功・失敗・スキップ・未実行・除外の実測件数を渡すよう変更し、対象の PR と同じコミットで再実行してください。
- `/merge-cleanup` が worktree を消す前の clean の確認で、git の設定 `status.showUntrackedFiles=no` を上書きして未追跡ファイルも数えるようにしました。これまでは設定が `no` だと未追跡ファイルだけを持つ worktree が clean に見え、`git worktree remove` も同じ設定に従うため、手元にしかないファイルごと消えることがありました。該当する worktree は「未コミット変更あり」として削除をスキップし、PARTIAL で残ります。

## [3.2.1] - 2026-12-10

### 修正

- 全件ゲートの直後に一時的な負荷が続くと、時間予算の単独測り直しが同じ跳ねを拾って赤のまま残り、1 周を回し直すことになる問題に対応しました。`tests/time-budget/budget.sh judge` は、1 回目の測り直しが有効な測定で上限を超えたときだけ、2 回目の前に 120 秒待ちます（1 回の判定で 1 度だけ。待つ前に予告を出します）。待った後は較正も測り直し、その値で正規化するので、上限は緩みません（較正を測り直せなければ判定不能）。待ちの秒数は `FF_TIME_BUDGET_REMEASURE_WAIT_SEC` で差し替えられます（0 は待たない。0〜9999 の整数でなければ判定不能）。`time-budget-remeasure:` 観測行の末尾に、待った秒数（`wait=`）・測り直した較正値（`recal=`）・有効だった測り直しごとの user / sys の秒数（`cpu=`）が出ます。
- `hooks/warn-missing-ff-effort.sh` のブランチ名の案内は、branch-name ガードと同じ走査（作業先の解決と、既定規約・対象リポジトリのブランチ命名の宣言ファイルによる判定）で通る名前だけを勧めるようになった。`release/` で始まり番号から続くブランチへ、ガードが止める「番号の前に `#` を付けた名前」への改名を勧めなくなる。`feature/` など番号の前に `#` を付ける規約の種類には、従来どおり `#` を付けた形を案内する。`cd` の後や `--git-dir` の指定などでは、ガードと同じく移動先のリポジトリの規約で判定する。宣言ファイルを読めない回と、移動先が実行時の変数で作業先を確定できない回は、案内を出さない。

## [3.2.0] - 2026-12-09

### 追加

- 本人が意図して置いている未追跡ファイル（プレビュー設定や素材など）だけでゲートの記録が `DIRTY=yes` になり、全件ゲートを回し直すことになる問題に対応しました。環境変数 `FF_GATE_RECORD_IGNORE_UNTRACKED`（`:` 区切り・リポジトリルート基準の glob）に一致する未追跡ファイルは、`record-gate-head.sh` の汚れの判定から外れます。追跡ファイルの変更は外しません。除外したパターンとパスは記録（`IGNORE_UNTRACKED_PATTERNS` / `IGNORED_UNTRACKED_COUNT` / `IGNORED_UNTRACKED`）と `finish.sh precheck` の鮮度報告に残ります（パスの一覧は先頭 50 件までで、件数は全件を数えます）。全件ゲートの起動ガード・並行ゲートの待機明けの再確認・終了時の再評価、`verify-gate` の開始判定も、記録器の新しい `--print-dirty` で同じ規則に従います。不正なパターン（空・前後の空白・文字クラス・`.` / `/` 単体・先頭の `/`）は理由を出して止まります。

## [3.1.0] - 2026-12-08

### 追加

- `comment-analysis` レビュー観点の検証プロセスに、差分が変える前提（名前・数値・挙動・適用範囲・保証）を列挙して、その前提に頼る差分外の記述をリポジトリ全体から言い換え・列挙・例示の型ごとに探して 1 巡目でまとめて報告する手順（前提を変えない差分では省略可）を追加

### 修正

- リリース取得契約テスト（`tests/github-input-release/verify.py` / `tests/github-input-release/README.md`）の拒否 stub 契約を「dry-run・`--due`・単体入口は `gh` 呼び出し 0 件を厳格拒否、本実行の `--github-input` だけは手元の能力確認（`gh api --help`、非対応時の `gh --version`）のみ許可し GitHub 照会・書き込みは拒否」へ更新し、`--github-input` 本実行で古い `gh` が `preflight` で停止することと dry-run の 0 件対照を追加。あわせて `tests/sync-sha-contract/release-issue-runtime.sh`・`verify.sh` へ、`--github-input` 本実行（全段・`--only release`）と `--update-release-issue`（hook 通知文を含む）が lock ref を push する前に `gh` の能力不足を名指しして止まることの検証と順序検査を追加
- `/pre-commit-check` の一括判定器 `precommit_suites_scan`（`tests/lib/precommit-suites.sh`）に staged consumer に対する対の selftest の導出・実行（`tests/lib/precommit-selftest-pairs.sh` の `selftest_pairs_list` 経由）を統合し、`skills/pre-commit-check/SKILL.md` から別の `selftest_pairs_scan` 呼び出し手順を削除して判定器 1 回で対の selftest の期待件数ずれまで commit 前に検出できるように修正
- ACE Playbook と観測台帳の検索の検査（`tests/knowledge-lookup/verify.sh`）で、出力から値を取り出す helper が一致した行で読むのをやめ、残りの行を書く側が SIGPIPE で止まって、負荷の高い全件ゲートで検査全体が途中終了しうるのを直した。一致の後も出力を読み切り、パイプの容量を超える出力でそれを確かめる
- リリース fixture（`tests/sync-sha-contract/release-runtime.sh` と `tests/sync-sha-contract/release-issue-runtime.sh`）に、準備で固定した版の木そのものが gate で赤のまま止まった走行中のリリース Issue を取り下げ、後から入った修正を新しい版として準備し直す流れの検査を加えた。停止の案内と再開の記録が同じ引数の再実行に続けて取り下げを指すこと、gate の赤の記録は gate へ届く前に止まった再実行では消えず次の判定まで残ること、起動できなかった suite だけの赤や必須 suite の skip では記録しないこと、鮮度の赤だけで止まった回・担当が走行中の回・origin が公開リポジトリでない clone を渡した回・公開側に固定した版のタグがある回は取り下げないことも確かめる。偽の gh（`tests/sync-sha-contract/fixtures/release-issue-gh.py`）は閉じた理由を読み戻せるようにし、手順書の承認文の期待（`tests/sync-sha-contract/verify.sh`）に取り下げの承認を加えた
- 全件ゲート高負荷時に一過性に失敗していた `tests/run-all/cases/startup-wait.sh` の case 55-F（待機上限を 15 秒→60 秒へ延長、先行・後続の待機同期と失敗時の `p1.log` / `p2.log` 末尾出力を追加）と `tests/closing-keyword-guard/merge-hook-cases.sh` の Cygwin / MSYS 照会遅延ケース（MSYS/Cygwin を 1.1 秒・Linux を 1.5 秒へ分離し Linux の 1 秒打ち切り判定を維持しつつ Windows 3 秒上限への余裕を拡大）を安定化
- `finish.sh knowledge-commit push` が既定ブランチへ push する前に送信先 `origin` の保護判定（`knowledge-commit probe` と同じ保護基準）を行い、`protected` と判定された場合は `git push` を実行せずに終了コード 3・`KNOWLEDGE_PUSH=protected` で PR 経路を案内するよう修正（保護なし・判定不能・`origin` 特定不能時は従来どおり push を試み、拒否メッセージで分岐する）
- `set -o pipefail` 下でパイプの読み手 `awk` が一致直後に `exit` して書き手を SIGPIPE（rc=141）で止める箇所（製品スクリプト 6 ファイル・テスト 16 ファイル）を入力読み切り形（`!done && ... { ...; done = 1 }`）へ修正し、`tests/decision-tree/verify.sh` へ 1MiB 超の決定的な再現検査を追加
- `finish.sh knowledge-commit pr` が `git push -u origin HEAD` の前に `git ls-remote --heads` で対象リモートブランチの SHA と `HEAD` を照合し、一致する場合は `git push` を省略して upstream のみ対象ブランチへ設定して PR 作成へ進むよう修正（リモート不在・SHA 不一致・fetch/push 先乖離・`ls-remote` 失敗時は従来どおり push し、失敗時は照合失敗メッセージを出力する）

## [3.0.1] - 2026-12-07

### 修正

- `scripts/check-merge-freshness.sh` で既定の記録先にゲート記録が無い場合および別ブランチの記録が残っている場合の `ACTION` 案内と `scripts/lib/finish-precheck.sh` の復帰案内に、別の checkout で既に回したゲート記録がある場合は再実行せずに先に `finish.sh precheck` の `--gate-record`（直接呼出しでは `--record` と `--record-from-other-checkout`）で照合する優先順を明記しました。判定や終了コード、壊れた記録・汚れた木および `--print-record` の案内は従来どおりです。
- 振り返りの Stop hook の変異 selftest（`tests/retrospective-stop-hook-selftest/verify.sh`）が固定する consumer の検査総数を、「## 作業のまとめ」の出力契約で増えた 3 件を含む 162 件へ更新した。既定（高速）の全件ゲートは対になる本体 suite を持つ selftest を除外するため、PR のゲートでは古い期待件数（159 件）のまま通り、リリースの全件ゲート（`FF_RUN_ALL_FULL=1`）で初めて赤になっていた

## [3.0.0] - 2026-12-07

### 破壊的変更

- プロジェクト入口設定スキル `/setup-ai-config` を `/init-agents-md` へ改名し、標準の生成対象を共通入口 `AGENTS.md` 単一へ一本化しました（`docs/` 未作成のプロジェクトでも単体で最小 `AGENTS.md` を生成可能）。既存の `/setup-ai-config` を呼び出していた手順・スクリプト・メモは `/init-agents-md` へ置き換えてください。
- `asdd-init`・`/ace-setup`・`/validate-docs`・`/workflow-doctor` の標準入口を `AGENTS.md` 単一へ統一し、SessionStart hook `check-agents-md.sh`（opt-out: `FF_DEV_TOOLKIT_SKIP=agents-md`）で `AGENTS.md` 不在と `CLAUDE.md` / `.claude/CLAUDE.md` / `CLAUDE.local.md` による隠蔽を通知します。既存の `CLAUDE.md` は自動削除されません。導入先では内容を `AGENTS.md` へ統合して退役するか、旧 Claude Code 環境との互換が必要な間だけルートの `CLAUDE.md` に独立行で `@AGENTS.md` を記述してください。

### 追加

- 推奨カスタムラベル構成へ `blocked` ラベル（外部待ち・前提条件待ち等で着手またはクローズがブロック中）を追加し（計 16 件）、`/setup-github-labels`・`docs-template/scripts/setup-github-labels.sh`・`github-setup.md` の全系統へ反映しました。
- 待ち/ブロック要因のある Issue のタイトル規約を、接頭辞より前のタイトル先頭へ `【xxx待ち】`（開始可能日確定時は `【YYYY-MM-DD以降: xxx】`）を置き、タイトル内の日付をすべて `YYYY-MM-DD` へ統一する仕様へ更新し、`/refine-issue`（判明・変更・解除時）と `/close-issue`（Refs で OPEN 維持時）へタイトル先頭更新と `blocked` ラベルの verify-then-skip 付与を連携しました。
- セッション末尾の振り返り（`/retrospective`）の直後に簡潔な `## 作業のまとめ`（完了内容・Issue の OPEN/CLOSED 状態と残存要因・次のアクションと選択肢時の推奨指定）を常時出力する契約を追加し（振り返り `off` や例外停止時も対象）、Stop hook の振り返り完了検出を壊さないことを回帰テストで固定しました。

### 修正

- リリース前段の環境確認テスト（`tests/sync-sha-contract/release-environment-runtime.sh`）へ、gh が `gh api --slurp` に対応しない・対応を判定できない回に、準備より前に gh の更新を名指しして止まることの試験を追加。release Issue の読み取りより前に止まることは、本物の読み取りを通す `tests/sync-sha-contract/release-issue-runtime.sh` と、`tests/sync-sha-contract/verify.sh` の順序の検査で確かめる。あわせてリリース fixture の gh stub（`tests/sync-sha-contract/release-runtime.sh`・`tests/github-input-release/verify.py`）を `gh api --help` に応答するよう更新
- リリース fixture の gh stub（`tests/sync-sha-contract/release-runtime.sh`）が出す `gh api --help` の既定の行を、gh 2.106.1 の書式（真偽値フラグを `--slurp[=true|false]` と書く）へ揃えた。これまでの stub は gh 2.83.2 の書式（`--slurp` と空白）だけを写していたため、gh 2.106.1 でもリリースの事前確認が gh を未対応と判定して止まる誤りを試験が見逃していた。gh 2.83.2 の形も対応ありとして残し、`--slurp-pages` のように名前が続く別のフラグだけの help は対応なしとして止まることを `tests/sync-sha-contract/release-environment-runtime.sh` で確かめる

## [2.9.0] - 2026-12-06

### 追加

- 認証設定の表示ガード（`guard-credential-output.sh`）の対象へ、環境ファイル（`.env` / `.env.*` / `.dev.vars` / `.dev.vars.*`。末尾が `.example` / `.sample` / `.template` の見本を除く）の本文表示と、鍵の接頭辞（`sk-proj-` / `sk_live_` / `sk_test_` / `whsec_` など）を検索語に含む一致行表示の `grep` / `rg` / `git grep`（`-l` / `-c` / `-q` なし）を追加し、拒否時に値を出さない検索形を案内するようにした
- 規約外の作業ブランチ作成・改名（`git switch -c` / `git checkout -b` / `git worktree add -b` / `git branch -m` 等）および規約外ブランチからの `git push` を実行前に止め、正しい形式と改名時の注意（push 前は `git branch -m`、PR 作成後は新ブランチで出し直す）を案内する PreToolUse ガード（`hooks/guard-branch-name.sh`）を追加。リポジトリ固有の許可・禁止パターンは `.github/ff-branch-name.json` で上書きでき、抜け道は区間先頭 `FF_BRANCH_NAME_ACK=1`・無効化は `FF_DEV_TOOLKIT_SKIP=branch-name`

### 修正

- `/knowledge-lookup` が、Playbook のファイルが多いリポジトリやまとめるモードのリポジトリで遅くなる問題を直しました。playbook 約 110 ファイル・まとめるモードの構成で語ごとの検索 6 語を引くと、Windows（ARM64）の Git Bash で約 18 分かかっていました。同じ機械の計測で、これが 1 分以内に終わります。読み取り境界はファイルを 1 本ずつではなくまとめて読み、未反映の判定は比べるのに要るファイルだけを書き出し、語ごとの照合は全語を 1 回の走査で済ませます。出力の形と終了コードは変わりません。
- Google Antigravity の Stop フック（`retrospective-chain-tail.mjs`）が、同一ユーザー指示内で `gh pr merge` を実行した後の非同期待機ターンごとに繰り返しブロックされる不具合を修正しました。`last_assistant_message` が空のペイロードでもコードブロック外の公式 1 行報告（`振り返り: 改善候補なし`・`振り返り: 観測記録 …。改善候補なし`、および最新ウェーブ内の `振り返り: 今回は作業完了前のため対象外`）を位置順序付きで認識し、最新ウェーブ内で非同期起動に成功したホスト生成 `GENERIC` ヘッダ（バックグラウンド実行またはサブエージェント起動成功）では完了通知（`SYSTEM_MESSAGE` / システム `USER_INPUT`）前の誤発火を抑止します。起動失敗エラー・完了通知後の通常完了応答・再度の `gh pr merge`・コードブロック例示・散文引用は引き続き検出します。

### ドキュメント

- `knowledge-lookup` の速度の退行検査（K50）の説明を、まとめるモードの未反映の判定が共通の祖先から読むファイルの決まり（staging と default で内容が違うファイルと、staging と内容が違うファイルの和集合）に合わせました。検査の振る舞いは変わりません。

## [2.8.2] - 2026-12-04

### 修正

- Codex CLI から同梱の文書検索 MCP（spec-docs）を起動できるようにしました。検索対象のプロジェクトは `SPEC_DOCS_PROJECT_ROOT` で指定します。

## [2.8.1] - 2026-12-04

### 修正

- Codex CLI 向けに `.codex-plugin/plugin.json` と `hooks/hooks.codex.json` を追加し、`onFailure: "block"` を外した fail-open 構成へ分離した（プラグイン更新後のフック信頼ハッシュ失効や起動失敗で全シェルコマンドが遮断される不具合を修正しつつ、信頼済み状態での通常ガード判定と Claude Code / Antigravity 側の fail-closed 保護は維持する）
- `/create-issue` の Issue 雛形から、Definition of Done の既定行「markdownlint エラーなし（該当する場合）」を削除しました。markdownlint の設定やゲートが無いリポジトリでもこの行が定型のまま残り、`/close-issue` の受け入れ条件照合で未達として止まっていたためです。markdownlint のゲートがあるリポジトリでは、DoD へ名指しで行を追加してください。

## [2.8.0] - 2026-12-04

### 追加

- `/merge-cleanup --sweep`（実体: `scripts/sweep-merged-branches.sh`、`finish.sh cleanup --sweep` 経由）を追加し、PR 番号なしで溜まったマージ済みローカルブランチと残存 worktree を既定 dry-run・`--apply` 明示時のみ削除で安全に棚卸し・整理できるようにした（保護ブランチ除外、`[gone]`、worktree 未使用、OPEN PR なし、MERGED PR OID 一致または既定ベースブランチ祖先確認の 5 条件と、ツリー外 `FF_DEV_TOOLKIT_STATE_DIR` 配下への復帰ログ記録、`--prune-worktrees` / `--remove-worktrees` 明示オプション、`gh` 利用不可時の fail-closed 保護を実装）
- asdd-work の作業記録（`scripts/asdd/work.mjs` に渡す記録 JSON）へ任意の `issue` を追加。記録の印が無い既存 Issue（create-issue や手作業で作ったもの、記録の設定より前に作業を追っていたもの）を番号で指定すると、設定したリポジトリの Issue で PR ではないこと、作成者がログイン中のアカウントまたは所有者・組織メンバー・共同作業者であること、別の作業の印が無いことを確かめてから、本文の末尾へ印を追記して紐付ける。これまでは、印の無い既存 Issue があっても、その作業の最初の記録で別の Issue が新規作成されていた
- 記録 JSON へ任意の `labels` を追加。新しく起票するときは、リポジトリに実在するラベルだけを起票と同時に付ける。実在しない名前と、一覧を確認できなかった回のラベルは、理由付きで省いて結果に返す（起票は止めない）。既存 Issue のラベルは変えない
- `issue` / `labels` を指定しない記録の動作と、記録の識別（再試行時の重複防止に使う値）は変わらない。asdd-init には、初期構築の Issue を設定より前に起票し、設定後の最初の記録で紐付ける手順を追記した。create-issue の完了報告には、作業記録の対象のリポジトリへ起票したとき、最初の記録で `issue` にその番号を指定する案内を足した

### 修正

- `scripts/lib/multi-agent-delegation-state.sh` の `--extract-subagent-response` で `os.fchmod` が存在しない Python 環境（Windows Python 3.12 以下など）でも応答を抽出できるようにし、一時ファイル書き込み中の非 `OSError` 例外でも一時ファイル（`.extract-*.tmp`）を確実に削除するよう修正した
- `hooks/auto-update-marketplace.sh` の `jq` 経路と `plain` フォールバック経路で、claude.ai 同期プラグイン（`scope: "synced"` / `@synced`）およびビルトインプラグイン（`@builtin`、`Built-in plugins:` セクション）を自動更新対象から除外した（`ff-dev-toolkit@synced` が存在する環境で全 `*@synced` プラグインへ不要な `claude plugin update -y --scope synced` が発行される不具合を修正）
- `knowledge-commit add --ace-playbook` が `playbook/` のカテゴリ本文を、stage 済みで作業ツリーと git の索引が一致している回も記録するよう修正した。`knowledge-commit discard` の後に add し直した回などにカテゴリ本文が保留記録とコミットから落ち、PLAYBOOK の索引行だけが入った知見コミットができていた。列挙は HEAD と索引の差・索引と作業ツリーの差・未追跡の和になった
- `knowledge-commit add --ace-playbook` は、`playbook/` 内の削除と rename（元のパスが作業ツリーから消えるもの）を見つけたら、claim の再生成と stage より前に該当パスを名指しして止まり、状態ごとの戻し方（索引に残っているパスは `git restore --worktree`、stage 済みの削除は `git restore --staged --worktree`、rename は `git mv`）を案内するようにした。以前は stage 済みの削除と rename の元が黙ってコミットから外れていた。`playbook/` ディレクトリごと無い回は従来どおり列挙の対象外

## [2.7.0] - 2026-12-01

### 追加

- Claude Code クラウドで GraphQL が使えないとき、`finish.sh precheck` は REST で PR・Issue・checks を取得し、CCR のスレッドとレビューコメントを照合します。未解決スレッドがある場合や必須情報を確認できない場合はマージ候補を出さずに停止します。

### 変更

- 起票時と作業中に待ち条件が分かったとき、Issue のタイトルに「いつから何ができるか」を示し、本文に待つ理由を残すようになりました。開始可能日が未確定の間は本文に条件を記録します。

### 修正

- 終了コードガードの入力書き換えが、Claude Code の実セッションで実行まで届くようになりました。書き換え後のコマンドは一時ファイルと削除コマンドと ANSI-C 引用を使わない 1 行の `bash -c` になり、組み込みの安全確認で承認待ちにならずに実行されます。
- `producer | tail -N && next` の書き換えは、先頭の `cd 絶対パス &&` 1 段をそのまま残して後ろを書き換えるようになりました。相対パスや展開を含む `cd`、`cd` 以外の前置、複数の連鎖は従来どおり書き換えずに止めます。
- `adapter-sandbox-contract` が GitHub Copilot CLI 1.0.115 以降の `--help` に載った値を取らない `--sandbox` を「none 宣言の破れ」として赤にしていた問題を直した。copilot-cli は `--sandbox` を持たない旧版の形と値を取らない形の両方を受け付け、値の表記が付いた形と宣言行の無い言及は引き続き赤にする。
- Copilot CLI アダプタは `--sandbox` を渡さない方針を据え置いた。1.0.114 以前は `--help` に載せないままこのフラグを受け付け、少なくとも 1.0.80 と 1.0.92 は experimental mode でないと無視して sandbox なしで動くため、版をまたいだ境界にならない。read-only 系のタスクは従来どおりシェルと書き込みのツールを拒否する。

### ドキュメント

- Grok レビューのモデル選択ガイドを更新し、CLI の既定モデルに追従する方法と、モデルを個別に指定する方法を明記しました。

## [2.6.0] - 2026-12-01

### 追加

- レビューの巡を、Toolkit の起動回数とは別に、実施した巡として記録できるようにした。導入先は HEAD ごとに 1 回、記録スクリプトへ巡の出どころを渡す。集計は hook の巡回数と実施した巡を別の系列として読む。記録が無い既存の Issue は、hook の巡回数の読み方を変えず、実施した巡の系列には入れない。
- 起票・完了・振り返りで、類似する Claude Code 読み取りタスクの計測区間を根拠付きで参照し、事前に記録した同じ区間の予定との差を確認できます。

### 修正

- `tests/run-all.sh` の起動時に親環境由来の `MallocSpaceEfficient` を解除し、Electron 系ホストから起動した macOS 上での `/usr/bin/awk` の性能劣化と時間予算の誤超過を防止
- リリース前段の環境確認テスト（`tests/sync-sha-contract/release-environment-runtime.sh`）を Python 3.9 互換の UTF-8 LF バイト書き込み往復プローブへ揃え、macOS 標準の Python 3.9 環境で不要な 3.10 固有検査により失敗する問題を修正

## [2.5.0] - 2026-11-30

### 追加

- 時間予算の判定（`tests/time-budget/budget.sh judge --tests-dir` および `tests/run-all.sh` の呼び出し）で、ゲート 1 周の測定で上限を超えた suite だけを単独で最大 2 回測り直し、成功かつ丸ごと skip でない測定の最小値で判定するようにした。測り直しで上限内に収まれば元の値と測り直しの値の両方を `time-budget-remeasure:` 観測行へ出して緑とし、測り直しても超過または失敗/skip/実行不能な場合は従来どおり赤とする
- `tests/run-all.sh` の `FF_RUN_ALL_WAIT=1` 待機明けで、待機中に base ブランチが `HEAD` より先行していれば suite を 1 本も実行せず終了コード 1 で鮮度停止し、`git merge` / `git rebase` による取り込みと再実行コマンドを案内するようにした（`FF_RUN_ALL_CHANGED` 指定時および鮮度 suite 実行時が対象。CI では `git fetch` せず既取得参照で照合し、ローカルの fetch 失敗時は URL 認証情報を伏せた警告を出して既存参照で照合する）。
- `hooks/guard-issue-collision.sh`: `gh pr reopen` の実行前に、PR の最後の close コメント要約と同じ Issue を参照する別の open PR を止めずに通知するよう拡張（区間先頭の `FF_ISSUE_COLLISION_ACK=1` で抑止可能、照会失敗・打ち切り時は「未確認」を明示）
- `scripts/finish.sh precheck`: 同じ Issue を参照する別の open PR の一覧を `OTHER_OPEN_PRS_STATUS` / `OTHER_OPEN_PR` 等で出力し、照会失敗・上限到達・`--github-input` 未提供時は「未確認」を明示して 0 件へ倒さないよう拡張
- `multi-agent` の起動前出力境界（`prepare_output_namespace`）で、`--output-dir` に symlink を経由せず組み込みの既定出力先（`.review-results` 等）と同一の物理パスを明示した場合も、所有 marker の無い旧出力ディレクトリを未読のまま `.prev-タイムスタンプ-legacy` へ安全に退避して起動できるよう拡張（既定外パス・symlink 経由・project 設定の `output_dir`・単独 hook は引き続き拒否）
- `grok-cli-adapter.sh` の `--probe-sandbox` を実行時の read-only 起動前ガード（`verify_readonly_prelaunch`）と同一の判定関数へ統合し、`GROK_HOME` や `read_write_paths` と作業ツリーの重複を `--print-reviewers`（`unavailable sandbox=write-granted`）および `--dry-run` の段階で事前検出、`grants-unknown` は `undetermined` として判定不能表示するよう改善
- ハーネスの責務を「不可逆な安全境界（C）・外部環境の非自明な罠（B）・決定論的ヘルパ」へ絞り、上位原則＋推論で補える細部監視や軽微な遠回り対策は足さず段階的に削る方針を `AGENTS.md` / `CLAUDE.md`・`workflow-principles.md` 原則 4・起票 3 スキル（`/create-issue`・`/out-of-scope-issue`・`/retrospective`）へ組み込み、振り返りの許容範囲 `mitigated` 見送り基準と `Kind: keep` からの卒業（削除）Issue 提案回路を追加した
- `ace-reuse-report.ts` に Playbook Changelog（本体または分割側 `CHANGELOG.md` / `playbook/CHANGELOG.md`）の `Helpful +1` 記録日を含めた最終活動日算出ヘルパを追加し、`ace-refine-report.ts` に長期無活動の休眠在庫アーカイブ候補枠（Helpful 1 以上かつ昇格閾値未満、`ACE_HELPFUL_STALE_DAYS` 既定 90 日、統合先・live 参照・未反映 `domain` は安全除外）を追加。
- `/ace-refine` スキル（`SKILL.md` / `references/operations.md`）と配布テンプレート（`docs-template/08-knowledge/PLAYBOOK.md`・`docs-template/scripts/ace/README.md`）へ、休眠在庫候補の dry-run 提示と A〜D 卒業基準（上位原則＋推論で導出可能になった細部 A・手続き D を `playbook/archive/` へ verbatim 保全）を追加。

### 変更

- 部分ゲートで文書だけを変更したときは、ネイティブセルフレビューの文書照合を独立して実行します。重量テストでは、ランナーと横断走査を分離し、委譲状態と書き込みの判定を本番と同じ関数で直接検査して、入口スクリプトの起動回数を減らします。
- 工数乖離の乗法対称帯（0.50 / 2.00）を 33 リポジトリ合算 2,366 件の実測分布（p25 0.50・中央値 0.75・p75 1.07・帯内率 71%）で再較正して据え置きを確認し、3 箇所の較正記録と次回発火点（合算 4,732 件・単一リポジトリ確認目安 1,010 件および定期確認）を更新した。あわせて `/create-issue` の工数目安表へ、最小値 1.0h の小変更と固定費式の非重複、多件変異実測・並行マージ下再ゲートの除外と別計上、および 4.0〜7.9h 帯の過大点検ルールを追記した
- `merge-cleanup`（`scripts/lib/merge-cleanup-pre.sh` / `merge-cleanup-remote.sh` / `merge-cleanup-local.sh` / `merge-cleanup.sh`）で、マージ済み対象 PR の head を保持する clean な linked worktree から起動したとき、中断して main tree へ案内する代わりに `origin/base` の detached HEAD へ自動で切り替えて switch なし掃除モードで続行するように変更しました（detach した事実と元のブランチ名をサマリーに出力。未コミット変更や `git fetch` 失敗時は破壊処理前に中断し、同じ worktree で detach・再実行するコマンドを案内）。
- `skills/merge-cleanup/SKILL.md` および `skills/merge-cleanup/references/worktree-session.md` の手動使い捨てブランチ手順を、スクリプト自動 detach の記述へ置き換えました。
- レビュー巡回上限（`FF_REVIEW_ROUND_LIMIT` / 決定 A）で、収束済みの親証跡からの `--continue-review` 継続再レビュー（先行証跡・通常証跡の両方）を `review-evidence.py check-continue` で検証のうえ上限カウントから除外し、未解消 Critical や未収束の Warning 連鎖は従来どおり止めるよう改定

### 修正

- 終了コードガード（`guard-exit-code.sh` / `exit-code-guard.sh`）で 1 行の引用符付き `exit "$rc"` / `exit "${rc}"` と診断付き fail-fast グループ `|| { echo ...; exit N; }` / `|| { printf ...; exit N; }` の誤拒否を解消し、別変数・上書き・再捕獲の 1 行握り潰しは引き続き拒否するように修正しました。
- 背景実行での名簿外コマンドに対する過剰な字面検査を縮小し、閉じたトップレベル `if ... fi` ガード後の準備行、ファイル出力を伴う名簿外の heredoc 準備行、および `rc=$?` 保持中のログ要約行の誤拒否を防止しました。
- 全件ゲート走行中ガード（`hooks/guard-gate-in-flight.sh`）で、別 worktree のみでゲートが稼働中かつコマンドの参照候補ツリー（CWD・明示パス・ファイル symlink 解決先）が保護対象ツリー（`PROTECT_TREES`）と交差しない場合は、重い `ff_heredoc_strip` / `ff_worktree_git_write_scan` / `ff_write_scan` を省略して早期通過するように修正しました（別 worktree への直接・相対・symlink 経由の書き込みは引き続き deny）。
- 共有書き込み走査ライブラリ（`tests/lib/review-write-scan.sh`）で同一パスへの `git check-ignore` 結果のキャッシュ、区間先頭 ACK（`FF_GATE_IN_FLIGHT_ACK=1` / `FF_REVIEW_LOCK_ACK=1`）付きの最上位区間での 256 KiB スクリプト本文走査の短絡、および置換・heredoc を含まない入力での不要な `awk` 起動削減を行い、高負荷時の 30 秒タイムアウト（`signal: killed`）を解消しました。
- `tests/run-all/bash-hook-batch.sh` と `tests/markdown-patch-discipline-refs/literal-cases.py` のテスト用ファイル書き出しを `Path.write_text(..., newline=...)` から `Path.write_bytes((...).encode("utf-8"))` へ変更し、Python 3.9 環境でも LF 終端 UTF-8 で書き出されて通過するようにした。
- 専用セキュリティゲートの既定判定で画像・PDF を除外し、名前の途中にある `rbac` を拾って紙版の表紙差し替えを止める誤検知を解消しました。媒体もレビュー対象に含めたい場合は、プロジェクトの `review.security_glob_extra` で指定できます。
- Bash の集約フックで、呼び出し元の ASDD 設定が `features.hooks=false` の場合も、別リポジトリのマージラッパー宣言を適用するよう修正。同一リポジトリとローカル専用フックには引き続き無効化設定が適用されます。
- Windows の Git Bash で、Python が CRLF で出力した証跡の照合値と担当一覧を読み取れるようにし、`--continue-review` で前回の担当 CLI を引き継げるようにした。[報告](https://github.com/feel-flow/ff-dev-toolkit/issues/174)
- Git が表示用に引用するファイル名でも、専用セキュリティゲートのカスタム glob を実ファイル名に照合するよう修正しました。改行を含むファイル名の証跡は 1 行で出力します。
- ホスト委譲レビューの `--extract-subagent-response` と `multi-agent.sh` / `multi-review.sh --resume` の複合呼び出し・動的変数経由の連続抽出を `tests/lib/review-write-scan.sh` で厳格かつ高速に通過させ、`scripts/lib/multi-agent-delegation-state.sh` と `scripts/lib/multi-agent-execute.sh` で先行段出力先を含む完了済み委譲レーンの自動解放を揃えた
- 先行レビュー出力先（`.review-results-precheck/`）を `hooks/guard-review-in-flight.sh`・`tests/lib/review-in-flight-judge.sh`・`tests/lib/review-lane-scope.sh`・`tests/lib/review-write-scan.sh` のロック・レーン探索、稼働出力先に応じた書き込み免除、復旧案内、symlink 検査対象へ追加した
- `tests/lib/review-write-scan.sh` が算術展開内の比較・シフト演算子をリダイレクトと誤読しないようにし、同一呼び出し内のリダイレクト・コマンド置換内のサブシェルリダイレクト・算術展開内の入れ子コマンド置換は従来どおり deny を維持した
- `finish.sh precheck` の Refs 対象判定（`closingIssuesReferences` が空で Refs 対象がある PR）で、`guard-effort-actual.sh` と共有のライブラリ（`scripts/lib/effort-actual-check.sh`）を使い、実績未記入かつ継続報告コメントが無い `ff-effort` 付き OPEN Issue を全件 `EFFORT_REPORT_MISSING=` で列挙して `PRECHECK=blocked`（rc 1）で止めるように修正。
- `finish.sh precheck` の初回判定前に PR の `headRefOid` と `git ls-remote origin refs/heads/headRefName` を照合し、push 直後の反映遅れ時は上限付きで再読込待機、上限超過時は両方の SHA と次の一手を出して停止するように修正（`ls-remote` 失敗・fork PR は従来どおり続行）。
- `check-merge-freshness.sh` に `--checks passed|none` を追加し、PR に checks が無い回の鮮度赤案内（`FRESH_ACTION`）を通常 PR と同じモードでの通し回し直し案内へ揃えるように修正。

## [2.4.0] - 2026-11-28

### 追加

- リポジトリの既定ブランチ宣言（`.github/ff-merge-wrapper.json`）またはユーザーローカル台帳（`${FF_DEV_TOOLKIT_STATE_DIR}/merge-wrappers.json`）に基づき、リポジトリ外のセッションを含む直接 `gh pr merge` および GitHub MCP `merge_pull_request` を実行前に止めてラッパー利用を案内する PreToolUse ガード（`hooks/guard-merge-wrapper.sh`・`tests/lib/merge-wrapper-scan.sh`・L4 鍵 `merge-wrapper` / `FF_MERGE_WRAPPER_ACK`）を追加

### 修正

- `/ace-refine` の適用後、アーカイブへ移したエントリの本文を移動前の原文と照合する。許す差は provenance 行、統合元の状態を merged にした行、ブロック境界の空行だけで、それ以外の不一致は ID と差分で止まる。
- `/ace-refine` の統合案は、承認を求める前に参照数（git 参照と相互参照）と既定の優先規則で残す側を確定する。同数のときは古い ID を残し、live に無い ID は残す側を出さずに止まる。

## [2.3.0] - 2026-11-28

### 追加

- `/pre-commit-check` の手順 8（staged の種別ごとの固定表）を 1 回で判定・実行する `precommit_suites_scan`（`tests/lib/precommit-suites.sh`）を追加した。staged の集合から当たった suite を種別と suite のパスで並べ、`--run` で直列に回して、1 本でも赤・suite 全体の skip・判定できない種別があれば非 0 で名指す。staged が空でも、削除だけの回に回す判定器（SKILL 本線の容量・fixture consumer・skip 理由行）は評価する。急いでいる回に影響 suite だけを選んで固定表の一部を落とし、全件ゲートで初めて赤になる往復を防ぐ
- 固定表に種別 I（公開配置）を足した。staged の `tests/` 配下の suite のうちコメント以外の行が変わり、公開 workflow の除外名簿に載っていない suite を `public-layout` へ渡す。`public-layout` は HEAD を展開するので、`--run` は staged を ref の動かない一時 commit に固めた worktree から回す。開発元にしか無いパスへ依存した suite の変更を、リリースの gate 段より前（commit 前）に拾う
- `finish.sh clean-gate` サブコマンド（本体 `scripts/lib/finish-clean-gate.sh`）を追加した。未追跡の計画書等が残る作業ツリーに触れず、`$TMPDIR` 外の永続領域へ `HEAD` の clean な detached worktree を作成して `mcp/node_modules` を `npm ci` で整備し、ゲートを実行して worktree 外へ保持した `gate-record` のパス（`finish.sh precheck` の `--gate-record` へそのまま渡せる形式）と安全な後始末コマンドを出力する。

### 変更

- `/ace-curate` の Phase 1（知見抽出）で、親が収集対象（PR diff・PR 本文とコメントとレビュー・関連 Issue 本文・明示指定資料）を先に作業ツリー外へ保存し、そのパスだけを read-only サブエージェントへ渡す手順に改めました。テンプレートの禁止列挙へ `git fetch` と `gh` / `git` 実行禁止を明記し、報告の必須欄に「実行したコマンドと書いたファイル」（無ければ「なし」）を追加しています。
- SessionStart 自動更新フック `hooks/auto-update-marketplace.sh` の本体更新対象を、`ff-dev-toolkit` 単体から導入済み `ff-dev-toolkit` が属するマーケットプレイスの導入済みプラグイン全体へ広げました（別マーケットプレイスのプラグインは対象外のまま）。`jq` 経路は各エントリの scope を維持して更新し、`jq` 不在時の plain 出力フォールバックでも同じマーケットプレイスの登録 ID をすべて抽出して更新します。
- marketplace の検査 `plugin-description-enumeration` が、source が github で検査対象のリポジトリに実体（`plugins/` 配下の同名ディレクトリ）を置かないエントリを扱えるようにした。配布専用の別リポジトリのルートが 1 つのプラグインになる形で、リポジトリルートの `scripts/marketplace-external-github.tsv`（1 行に名前と owner/repo をタブ区切りで書く）に宣言した名前だけを外部として集合から外し、宣言の repo と source の一致・同名の実体が無いこと・description の文字数・宣言の腐りを見る。宣言の無い github エントリは今までどおり実体と plugin.json の `repository` を照合するので、生成元を消した形は赤のまま。`skill-frontmatter` は実体の無い github エントリを skills/ の下限ガードから外し、外したことを出力に残す
- 未追跡の計画書（`.claude/plans/*.md`）だけが残っている作業ツリーで全件ゲート・`merge-cleanup`・`/ace-curate` 確定前ガードが停止した際、計画書の版管理方針と 2 択の対処（commit に含める／別作業の計画なら触れずに clean な detached worktree と `--gate-record`、または `FF_MERGE_CLEANUP_IGNORE_PATHS` を使う）を名指しするよう改善
- 同じ Issue のブランチと PR のガード（`hooks/guard-issue-collision.sh` / `tests/lib/issue-collision-scan.sh`）の停止メッセージに、止めたコマンドの直前へ `FF_ISSUE_COLLISION_ACK=1` を付けた書き換え案（実値）と、見つかったリモートブランチごとの最後のコミット作成者・そのブランチを checkout している worktree の有無を出すようにしました（判定条件は変更していません）。
- リテラル書き込みガード（`hooks/guard-literal-write.sh`）の停止文の書き直し案内に、JSON の Unicode エスケープ（`\uXXXX`）を文字として残したい本文や検索パターンは Write / Edit ツールでも直接書かず `chr(92)` や `bytes([92])` などのコードポイントから組み立てるスクリプトで書き出して保存バイトを照合する手順を追加し、D / Q 単独の一意な書き換え先ブロックでは `\uXXXX` を含むコマンドを除外して矛盾しない案内へ切り替えるようにしました。
- 専用セキュリティゲートが `security-review`（主担当 Claude Code）の回は、チェーンの途中で `/security-review` を Skill で直接呼ばず、Agent ツールを使えるサブエージェントへ read-only で委譲してレポートと件数を受け取り、同じターンで PR 本文の記録行を書いて precheck を再実行する形にしました（`self-review.md` の専用セキュリティゲート項・`close-issue` の merge-gate・`finish.sh precheck` の次の一手）。直接呼ぶとスキルの「最終応答はレポートだけ」の指定でターンが閉じ、記録と再実行の手前で止まっていました。ゲートの実行と記録行の判定（`SECURITY_RECORD_GATE`）は変えていません。
- `guard-literal-write` フックの入力 JSON 解析で 3 回起動していた `jq` を 1 回へ統合し、コマンド長の算出を bash 組み込みへ置き換えて不要なプロセス起動を削減した（`plugins/ff-dev-toolkit/hooks/guard-literal-write.sh`）。
- `literal-write-scan.sh` の制御文字定数初期化をモジュール読込時へ移し、`guard-literal-write` テスト suite の純粋判定・スキャナ変異ケースを同一プロセス単体検証へ移行して、検出力と時間予算基線を保ったまま実行 CPU 時間を短縮した（`plugins/ff-dev-toolkit/tests/lib/literal-write-scan.sh`、`plugins/ff-dev-toolkit/tests/guard-literal-write/verify.sh`）。

### 修正

- `/retrospective` の起票本文を組み立てる手順（`plugins/ff-dev-toolkit/skills/create-issue/references/writing.md`・`plugins/ff-dev-toolkit/skills/retrospective/references/filing.md`）で、観測台帳へ対策の所在や状態を書き戻す項目を受け入れ条件に入れないようにしました（`post-merge:` の印を付けて残す形にもしない）。台帳への書き戻しはマージ後の振り返りの完了照合が単独で受け持ち、振り返り起票の Issue を PR のマージでそのまま閉じられるようにします。
- `/multi-review` スキルの frontmatter `description` と手順 0（および関連する配布ドキュメント）のネイティブ自己レビュー既定対象ホストに `Google Antigravity` を追加し、ネイティブ対応ホスト表との欠落を検出する契約テストを強化した。
- `/multi-review`（`scripts/multi-agent.sh`）の `--continue-review` 部分再レビューで、`--cli` や明示的な `--mode pair` / `--mode cross-model` を指定しないときは、引き継ぐ証跡（`parent` 連鎖を含む直近の担当）に記録された観点ごとの担当 CLI を既定の担当として計画し、計画時に読んだ親証跡の digest を `begin` 側で照合する（`scripts/lib/multi-agent-continue-plan.sh`・`scripts/review-evidence.py`）。引き継いだ担当 CLI が計画段階の事前確認で利用枠切れ・未ログイン・未導入・設定除外・従量課金未オプトイン・headless Grok 非対応観点（委譲なし）と判明したときは、黙って別 CLI へ振り替えずに担当と理由を名指しして exit 2 で停止し、`--cli` 等の明示を促す（`--cli` 明示時は従来どおり優先される）。
- `finish.sh precheck` が別 worktree 保持時に `MERGE_COMMAND` へ `bash -c` の head 削除本文を埋め込む形を廃止し、そのまま実行できる `gh pr merge` の 1 コマンドだけを生成して、マージ後のリモート head 削除は `/merge-cleanup` で行う案内（`DELETE_BRANCH_MODE=separate-cleanup`・`HEAD_DELETE=merge-cleanup`・`DELETE_BRANCH_NOTE`）を出すように変更しました。
- レビュー走行中ガードの Python 書き込み走査で、`p = pathlib.Path("...")` / `p = pathlib.Path('...')` の単純代入と `p.write_text(...)` / `p.write_bytes(...)` の変数レシーバをリテラルパスとして解決できるよう修正し、作業ツリー外の絶対パスへの heredoc 書き込みが誤って停止しないようにした。あわせて、インタプリタの書き込み先がリテラルでなく判定不能として停止したときの案内に、絶対パスのリテラル指定または Write ツールによる作業ツリー外への書き込みを明記した。
- 着手時の自己アサインガード（`tests/lib/issue-assign-scan.sh`）が、同一呼び出しの `&&` 連鎖前段にある `VAR=$(gh api [--hostname ...] user --jq '.login')` 形式の変数代入（単一引用・二重引用・`--jq=.login` 等を含む）を追跡し、後続の `gh issue edit --add-assignee "$VAR"` および `gh api ... --field "assignees[]=$VAR"` による自己アサインを認識して誤拒否しないように修正しました。別値での上書き・`unset`・サブシェル外漏れ・`||` / 否定 / 条件分岐配下の代入・ホスト不一致は従来どおり拒否します（`tests/guard-issue-assign/verify.sh` に回帰テストを追加）。
- `tests/run-all.sh` の起動直後（`root-handoff-preflight` の直後・未コミット変更ガードの前）に、物理パス解決後のリポジトリルートが一時領域（`$TMPDIR`・`/tmp`・`/private/tmp`・`/var/tmp`・`/private/var/tmp`、MSYS は `TEMP` / `TMP` も含む）配下にある既定一覧・`FF_RUN_ALL_CHANGED` 起動を suite 未実行のまま終了コード 3 で fail-fast 停止し、一時領域外への worktree 作成手順（`finish.sh clean-gate`・手動例・`precheck --gate-record` 保持注意）を案内する起動ガードを追加した（隔離 fixture 向け明示オプトアウトは `FF_RUN_ALL_ALLOW_TMPDIR_ROOT=1`）。

### ドキュメント

- `/create-issue` の工数見積もり（`plugins/ff-dev-toolkit/skills/create-issue/references/estimation.md`）に、運用文書 1 本と対応するスキルへ分岐や手順を足す小規模な変更の目安を追加しました。目安は最小値の 1.0h で、実装分とレビュー対応分（実装分のおよそ半分）を含みます。決定後に複数文書へ同期する作業とは分けて積みます。挙動を述べる新しい主張の照合面の分は、照合の往復を含む正の実績比が無いときに別項目で足します。その実績比の額で 1.0h もレビュー対応分のおよそ半分も差し替えません。
- `plugins/ff-dev-toolkit/docs-template/05-operations/deployment/multi-cli-review-orchestration.md` の「記録を書き換えた fix の再検証」の対象を、実測値に加えて定義・条件・境界・上限の主張と裏付けた一次資料の `path:line` の一覧へ広げ、委譲せず親が直接書いた fix も同じ一覧を渡す対象に揃えました。あわせて `plugins/ff-dev-toolkit/skills/multi-review/references/fix-handoff.md` の「確認済みの一次情報」欄、`plugins/ff-dev-toolkit/docs-template/05-operations/deployment/self-review.md` の参照表記、および受け手側 `plugins/ff-dev-toolkit/scripts/perspectives/review/comment-analysis.md` の照合例示を同じ形へ統一しました。

## [2.2.0] - 2026-11-26

### 追加

- 工数ブロックに、起票後に足した範囲の予定を表す加算予定行 `effort_ai_planned_added`（`+N.Nh（日付と経路。根拠）`）を足した。AC の追記・コメントでの追記・部分 PR の分け直しで範囲が増えたとき、起票時の予定を書き換えずに 1 行ずつ足す（1 行に値は 1 つ）。集計器 `effort-report.sh` はこの行を合計して、乖離率を `実績 ÷ (予定 + 加算予定)` で出す（`--format kv` に `ai_planned_added_total` / `ai_planned_added_issues` を足した。`ai_planned_total` は乖離率の母集団の起票時の予定の合計で、加算予定を含まない）。読めない加算行（値の後ろに別の値が続く行や、字下げ・全角コロン・ブロックの外に書いた加算行を含む）がある Issue は 0 として足さず、乖離率の母集団からだけ外して `variance_excluded_added_unreadable` に件数を、`variance_excluded_added_unreadable_issues` に番号を出す。これまでは追記のたびに乖離率が積み上がり、範囲の追加が見積もりの外れとして較正の母集団に入っていた
- 加算予定行を書く時機を、追記する側（本文への追記は同じ書き込みで、コメントでの追記は `追記分の予定（目安）` を添える）・着手する側（写っていない追記を実装前に写す。bundle 以外の Issue も同じ）・部分 PR を足す側に書いた（`/create-issue` の見積もり手順、`/out-of-scope-issue` の統合、`/retrospective` の起票、`/close-issue` のスコープ変更、git-workflow の着手）。足すのは起票時の予定に含まれていない分だけで、起票時の範囲を部分 PR に分け直しただけなら増える固定費だけを足す。bundle 本文へ足した範囲は、加算予定も実績も親に置く。`/close-issue` は、今回の PR で実装した追加分の行をマージ直前に後から書き足さない
- zsh で動く Bash ツールの未引用 glob のガード（`guard-zsh-glob.sh`）が、`rm -f`（`-rf` / `--force` を含む）のオペランドの未引用 glob を実行前に止めるようにした。`-f` は「消す対象が無くても成功する」指定ですが、zsh は 0 件の未引用 glob で `rm` を実行しないまま非 0 で終わるので、初回など対象がまだ無い回に `&&` で続く処理が黙って飛ばされていました。停止文は語の引用ではなく、zsh の glob 修飾子 `(N)` を付けた書き換え案、`(setopt null_glob; rm -f …)`、`find … -delete` を示します（引用した glob は名前どおりのファイルだけを対象にし、何も消さずに成功するため）。引用した glob・`noglob` 前置・`-f` の無い rm・一般のパス glob は従来どおり止めません（公開 https://github.com/feel-flow/ff-dev-toolkit/issues/165）
- リテラル書き込みのガード（`guard-literal-write.sh`）が、検出がすべて Bash ツールによるバックスラッシュ 2 本の縮み（引用付き heredoc でインタプリタへ渡すプログラムと、コマンド行の引数）だけの回に、この呼び出しのコマンドを同じバイト列の本文として停止文に載せ、Write ツールでファイルへ書いて bash でそのファイルを実行する手順を示すようにした。ファイルから渡すとバックスラッシュは書いたとおりに届くので、同じデータのまま 1 回で書き直せます。perl / node の変数・引用なし heredoc の展開・PowerShell のバッククォートを含む回、CR を含む回は従来の停止文のままです（公開 https://github.com/feel-flow/ff-dev-toolkit/issues/163）
- 経路判定（`review-route.sh`）が、専用セキュリティゲートを実行する回に、PR 本文へ書く結果の行の書式を 2 つ並べて出すようにした（実行した回の `REVIEW_SECURITY_RECORD_DONE` と、実行しなかった回・誤検知と判断した回の `REVIEW_SECURITY_RECORD_SKIPPED`）。これまでの報告行は「… を実行する（…）」という計画の行だけで、`/close-issue` の precheck が記録として認める書き方は、止まったときに初めて示されていた。指摘の件数や理由を埋めた行は precheck と同じ判定で記録として認められ、書式を埋めずに貼っただけの行（件数や理由の置き場所が残る行）は、ゲートを実行しなくても通ってしまうので認めない。該当なし・未確認・未対応・無効の回は出さない
- `multi-agent.sh --task review --print-reviewers`（レビュー担当の環境チェック）が、`available=` の各 CLI について起動前の確認（利用枠・認証・sandbox の適用可否。モデルは起動しない）を 1 回でまとめ、`lane_precheck.CLI名=` の行に 1 行ずつ出すようにした。値は `unavailable`（理由は同じ行の `usage=` / `sandbox=`）・`available`・`unknown`（確かめられない）・`skipped`（ホスト委譲のレーン）の 4 つ。代替の CLI を選ぶために候補ごとに `--dry-run` を回す必要は無くなった。既存の行（`main=` から `known=` まで）の並びと終了コードは変わらない。`MULTI_AGENT_LANE_PRECHECK=off` では確かめず、`lane_precheck=off` の 1 行だけを出す。
- 環境チェックのたびに grok の sandbox 判定が走り、grok の sandbox イベントログへ 1 行足すようになった（これまでは `--dry-run` のときだけ）。追加行を読まない `asdd-init --check` の multiReview の確認は、この起動前の確認を省いて呼ぶ。
- 全件ゲート（`tests/run-all.sh` の既定一覧）が、通過した suite ごとの CPU 時間を時間予算と比べ、超えたらゲートを赤にするようにした。上限は `tests/time-budget/baseline.tsv` に suite ごとに置き、基線に無い新設 suite は 180 秒まで。基線は縮める方向にしか動かせず、上限の引き上げは `time-budget` suite が赤にする。CPU 時間は機械の速さを較正で揃えてから比べるので、基線を測った機械より遅い機械でも一律に赤にはならない。計測値が取れない・基線が読めない回も赤になる。明示引数の実行と入れ子の実行は判定せず、サマリーの後に suite ごとの CPU 秒の観測行（`cpu-sec:` と、落ちた・skip した suite の `cpu-sec-other:`）だけを出す。
- 基線を測っていない環境（別の OS の CI など）では、`FF_RUN_ALL_TIME_BUDGET=off` で判定を外せる。外した回は警告を出し、マージ前の鮮度照合の証拠にならない記録（partial）になる。

### 変更

- 通常 PR のゲートを回す順序を「変更対象の単体検証 → PR 作成 → レビュー収束 → 最終ゲート 1 回」に揃えた（`docs-template/05-operations/deployment/git-workflow.md` のステップ 4〜6 と `multi-review` スキル）。レビューと並走させる別 worktree の baseline は任意の選択肢になり、指摘 0 件の見込みが高い回だけ使う。HEAD が動いたら最終ゲートは省かない。
- 全件ゲートの赤が鮮度（base の先行）だけで説明できた回の手順を足した。赤だった suite だけを名指しで回し直したうえで、PR の checks がマージ前のゲートを担うプロジェクトは取り込んだ HEAD の checks の全件成功で進める（リリース前の PR と実行基盤の契約面を変えた PR は除き、通しのゲートを 1 回回す）。checks の無いプロジェクトでは、取り込んだ HEAD で通常 PR と同じ指定のゲートを 1 回回す（全件モードの指定は足さない）。
- `tests/run-all.sh` を `FF_RUN_ALL_FULL=1` で起動すると、全件モードはリリース・公開同期の前に回すものであることと、通常 PR のマージ前ゲートの起動方法（`FF_RUN_ALL_CHANGED=1`）を 1 行で出すようにした。実行は止めない。公開同期のリリーススクリプトの gate 段からの起動、明示引数の実行、変更ベースの部分ゲートが自動で全件へ倒れた回では出さない。
- 変更ベースの部分ゲート（`FF_RUN_ALL_CHANGED`）の回が鮮度の赤・必須 suite の skip で終わったとき、`tests/run-all.sh` の回し直しの案内が全件の前置（`FF_RUN_ALL_FULL=1`）を出していたのを、同じ `FF_RUN_ALL_CHANGED` の指定を写すように直した。鮮度だけの赤の通しの案内では、base をコミット SHA で固定した指定を `1`（`origin/HEAD`）へ戻す（取り込んだ後も古い base を測らないように）。
- `FF_RUN_ALL_CHANGED`（変更ベースの部分ゲートの起動）を、公開面の一覧（`PUBLIC-SURFACE.md`）で内部から契約へ移した。通常 PR のゲートの起動方法として手順と上の注意が案内するため。
- 変更ベースの部分ゲート（`FF_RUN_ALL_CHANGED`）で、suite が自分の依存を宣言できるようにした。suite のスクリプトに `# run-all-depends:` の行でパターンを並べると、その suite は字面の照合をやめ、宣言したパターンに一致する変更と自分のディレクトリの変更でだけ選ばれる。ディレクトリ名や `*.md` のような汎用の字面で重い suite が選ばれるのを、suite 側で止められる。字面には出るが依存ではないファイルは `# run-all-not-depends:` の行にパスと理由を書いて外す。宣言の無い suite は従来どおり字面で選ぶ。
- 宣言と実際の参照の食い違い（宣言に無い参照・1 つに決まらない名前の参照・宣言した lib を source していない・実体に当たらない宣言・古い `run-all-not-depends`）は、新設の `changed-select` suite が毎回赤にする。参照の導出・宣言の照合・共有 lib の利用側の逆引きは `tests/changed-select/select.sh` へ移した（契約面の名簿と、ランナー自身の変更での強制選択などの規則は `tests/run-all.sh` に残る）。
- 共有の shell lib（`tests/lib/` など）を変えたときは全件へ倒さず、その lib の名前に（推移的に）触れるファイル（tests・hooks・scripts）を参照する suite をすべて選ぶようにした。`tests/lib/` のシェル以外のファイル（全 suite の git 設定など）は、利用側をたどれないので全件へ倒す。`tests/run-all.sh` 自身を変えたときも全件へ倒さず、ランナーの自己検証 suite（`run-all`）を必ず選ぶ。選択の仕組み（`tests/changed-select/`）を変えたときは全件へ倒す。
- 運用ガイド（`docs-template/05-operations/deployment/workflow-principles.md` の 3 層モデル）に「Tier 2b から外してよいもの」を足した。共有 lib は読み込み元を推移的にたどって利用側の検査をすべて選ぶ仕組み、ランナー自身は自己検証を必ず選ぶ仕組みを検証スイートが持つ回だけ全件へ倒さなくてよい。差分から検査を選ぶ仕組みそのものの変更は全件のまま。`git-workflow.md` と配布テンプレートの `TESTING.md` の契約面の名簿も同じ形へ揃えた。
- 変更一覧を渡して選択だけを出す試算モード（`FF_RUN_ALL_SELECT_ONLY=1` と `FF_RUN_ALL_CHANGED_FILES_FROM`）と、過去の PR の評価集合へ当てて回す秒数の全件比を出す `tests/changed-select/simulate.sh` を足した。
- 変更ベースの部分ゲート（`FF_RUN_ALL_CHANGED`）で、重い suite 55 本に依存の宣言（`# run-all-depends:`）を足した。`*.md` や `*/scripts` のような汎用の字面ではなく、suite が実際に読む・実行する・走査するファイルでだけ選ばれる。過去の 60 本のプルリクエストへ当てた試算で、1 本あたりに回す秒数は全件の平均 83.3% から 47.6% へ、文書だけの変更では約 53% から 12.4% / 6.5% へ下がった。
- `tests/changed-select/simulate.sh` に `--expect`（照合の行を書いたファイルを渡す）を足した。「このファイルが変わったら、この suite は選ばれる」を 1 行ずつ、実際のランナーの選択で照合する（依存の宣言を持つ suite の行だけを照合し、宣言の無い suite の行は飛ばす）。`changed-select` suite が、過去に手書きの対応表で起きた選択の漏れ（`tests/changed-select/data/census-878.tsv`）と、宣言の照合が字面に名前が出る間しか検出できない種類の依存の代表（`tests/changed-select/data/expect-not-relayed.tsv`）を毎回照合する。これらの行に載った変更について、宣言がその入力を覆っていないと赤になる（載っていない依存の宣言漏れは検出しない）。
- `changed-select` suite を公開リポジトリの週次の suite セットから外した。宣言と照合の行が開発元のリポジトリルートのファイルを指すため、公開側では検査の前提が成立しない（公開 checkout で単体起動した回は、開発元の配置に依存する照合を飛ばす）。

### 修正

- git 書き込み連鎖の判定（`tests/lib/git-write-chain-scan.sh`）が、`git commit -m "$(cat …)"` のようにコマンド置換の中で開いた heredoc の本文を、閉じ括弧を探す走査でコードとして読んでいたため、本文に単一引用符や `fix(#N):` の形（`#` をコメントと読む）があると判定不能で止めていたのを直した。コマンド置換の中の heredoc は、次の改行で本文を区切り語まで読み飛ばす。here-string と算術コマンドのシフト演算子は heredoc と読まない
- `skills` ディレクトリ配下が symlink のホスト環境で、`FF_DEV_TOOLKIT_SKILL_FILE` から物理パス（`cd -P` / `pwd -P`）で plugin root を解決するよう契約とガード実装を修正した（`SKILL.md` 自体の symlink 拒否は維持）
- 配置済みシム（`codex-review.sh`）と `setup-multi-agent.sh` が Claude Code のクラウド同期配置（`plugins/synced/*/ff-dev-toolkit`）と `CLAUDE_PLUGIN_ROOT`（`ff-dev-toolkit` 自身のとき優先・別プラグインはスキップ）を解決できるようにした
- GitHub GraphQL が HTTP 403 で利用できない環境向けに、`finish.sh`・`merge-cleanup.sh`・`guard-effort-actual.sh`・`knowledge-lookup.sh` へ `gh api` による REST API フォールバック（PR 状態・fork 判定・open Issue の PR 除外・ページングの等価正規化）と、REST 利用不可時の `--github-input` 手順案内を追加した

### ドキュメント

- `/close-issue` の工数の書き戻しで、補正元の実績比で見積もった Issue（比を減じた Issue を含む）は、帯の内外にかかわらず実績の内訳（実装分とレビュー対応分）と着手後の範囲の変化の有無を `effort_evidence` に書くようにした。減じた見積もりが帯の内側に入ったとき、判断が当たったのか、レビュー対応分の見込み過大と相殺したのか、範囲が縮んだのかを後から読み分けられるようにする。`/create-issue` の見積もり手順の補正元の節からも指した
- `/multi-review` の手順で、スキルの引数のうち `multi-review.sh` へ渡すのはオプションと PR 番号（正の整数 1 つ）だけだと明記した。説明は `--description` で渡し、`--cli` には `codex-cli` のような正式名を使う。コマンド例も、引数がそのまま位置引数として展開されない形に直した（説明の文や `codex` を渡すと、起動前に止まっていた）
- ネイティブ経路のセルフレビューでも、専用セキュリティゲートの判定（`review-route.sh`）は省かずに 1 回実行し、該当なら同じ巡で専用ゲートを実行して結果の行を PR 本文へ書く、とセルフレビューの手順と `/multi-review` の手順 0 に書いた
- セルフレビューの手順に「実行経路を変える変更の自己点検（初回レビューの前）」の一覧を新設した。実行者の権限でコードや外部プロセスを動かす経路を変える変更について、初回のレビューの前に点検する面を並べた。面は、取り出す commit と ref、置き場所と後始末、実行元の信頼区分、git の設定、cwd と PATH、継承する環境変数、入力待ち、副作用で書くファイル、手元に無い object、引数と出力の境界。あわせて、fix のたびに触った面を同じ一覧で確かめ直すことを書いた
- レビューと並走させる baseline ゲートが効く回を、差分（2 巡目なら前の巡の fix）が検査に掛からない文言だけの小さな修正のときに絞った（`docs-template/05-operations/deployment/git-workflow.md` ステップ6 と `multi-review` スキルの待ち時間の手順）。実装・検査・手順を変えた PR の初回のレビューと、既存ロジックを組み替えた fix の後の確認の巡は、指摘が出る見込みの高い巡に数えて並走させない。後者と並走させたゲートは、実測で 2 回ともその巡の指摘で途中で止めた。

## [2.1.1] - 2026-11-24

### 修正

- 知見の書き込み口（`finish.sh knowledge-commit` / `knowledge-commit.sh`）で、件名に要る Issue を出典 PR から照会して失敗したとき（gh の失敗、`--github-input` の index や応答を読めない・形が壊れている・HTTP status が 200 でない、jq の欠落など）に、ブランチ名の番号へ黙って落とさず `KNOWLEDGE_COMMIT=subject-query-failed` を出して rc 2 で止まるようにした。`add` は stage も保留記録も作らず、`commit` は保留記録を残す。止まるときは、元の件名を hook が拒否した理由も併せて表示する。照会できて番号が無かった応答と、`--github-input` の index にその PR の応答が無い回は、従来どおりブランチ名の番号を使う
- 知見 1 件のコミット件名も、100 字（commitlint と同じ数え方で、日本語 1 文字も 1 字）を超えるときだけ短縮するようにした。ID だけの件名にして要約は本文の箇条行へ移し、ID だけでも超えて ID が複数なら先頭の ID と残り件数にする。100 字以内の件名は従来とバイト同一。本文の箇条行も 100 字を超えるときだけ折り返し、commitlint の本文の行長制限で拒否されないようにした
- 振り返りの自動発火契約を検証するテストで、説明文の言い回しによらず本物の判定行とフェンス内の例示を区別できるようにしました。

## [2.1.0] - 2026-11-24

### 変更

- `hooks/hooks.json` の `description` を約 21KB から 1KB 以内の要約へ圧縮し、各 hook の詳細記述を各 `hooks/*.sh` のヘッダと README へ移設した
- 主要 5 スキル（`ace-curate`・`retrospective`・`multi-review`・`close-issue`・`merge-cleanup`）の `SKILL.md` を A〜D 基準（原則から推論で導ける説明・手続きのための手続きを削除）で棚卸しして圧縮した
- 過去セッションの実測で発火実例が無かった `guard-sub-issue-id.sh` を、コマンドを止めない警告のみ（`systemMessage` と `additionalContext` 出力）へ移行した

### 修正

- `/pre-commit-check` の手順 8 で、種別 A（配布 Markdown）の固定表と実行手順に `skill-references-existence` を追加し、GitHub 操作の隣接 MCP 案内の署名ずれをコミット前に検出できるようにした。あわせて `github_routes.py` の `SOURCE_CHANGED` 失敗行に現在の内容から計算した期待署名（`expected=` の 16 桁）を併記し、手動再計算の工程を無くした
- `/pre-commit-check` の手順 8 で、固定表の suite の所要は種別で異なると書き、種別 C の run-all と shellcheck は単体で数分かかることを実測の範囲付きで書いた。run-all は foreground の上限 600 秒を安全な上限にできないので、親が他の suite と分けて最初から background で起動し、完了を待つ。run-all はサブエージェントへ委譲しない。shellcheck は上限内なので、サブエージェントは実測の数分を超える timeout を明示して foreground で待つ
- 複数の suite を 1 回で回すときは、スクリプトをファイルに書き、bash の 1 行（ログへリダイレクトし、終了コードを exit で返す）だけで呼ぶ。script と log の絶対パスは引用符で囲む。スクリプト内の suite コマンドは、手順 6 を実行した worktree のルートからの絶対パスにする。種別 C のスクリプトはその suite の終了コードをそのまま返す。種別 C 以外を 1 本にまとめても、実測の合計が Bash ツールの既定 timeout（実測の環境では 120 秒）を超えうるときは、その 1 行に合計を超える timeout を明示するか、呼び出しを分ける
- 公開 CI の `run-all` 自己検証で待機期限をテスト用の時計で再現し、標準出力を書き込めない状態を読み取り専用のファイル記述子で作るようにしました。

## [2.0.0] - 2026-11-23

### 破壊的変更

- `hooks/retrospective-context.sh` の事前注入から毎 PR の `/ace-curate` と `ACE_DEFER_TO_RETRO` の前提を外したため、`ACE_DEFER_TO_RETRO` を公開契約（5-1）から内部（5-2）へ移しました。既定チェーンは `/merge-cleanup` → `/retrospective` となり、`/ace-curate` は原則から推論で導けない知見（A〜D の B / C）がある PR のみ実行します。同じターンで `/ace-curate` の追記を `/retrospective` のコミットへ合流させたい導入先は、`/ace-curate` 実行時に `ACE_DEFER_TO_RETRO=1` を明示指定してください

### 追加

- `finish.sh security-record --body-file ... [--base ...]` を追加し、PR 作成前でも `finish.sh precheck` と同じ関数で `SECURITY_RECORD_GATE=` を判定できるようにした。
- `finish.sh precheck` にクロスモデルレビュー未実施時の再プローブ記録検査（`CROSS_MODEL_REPROBE_GATE`）を追加し、PR の head コミットより新しい `再プローブ: PREFLIGHT=...（タイムゾーン付き時刻）` が無い場合は `PRECHECK=blocked` で案内するようにした。
- 未アサインの open Issue に対するブランチ作成（`git switch -c` / `git checkout -b` / `git worktree add -b`）を実行前に止める `PreToolUse` ガード（`hooks/guard-issue-assign.sh`）を追加しました。同一呼び出しの前段（失敗分岐を除く）での自己アサインは免除し、GHES の `--hostname` 再照会にも対応します。照会不能・`gh` 不在・コマンド解析不能は止めずに理由を出し、抜け道は区間先頭の `FF_ISSUE_ASSIGN_ACK=1`、無効化は `FF_DEV_TOOLKIT_SKIP=issue-assign` です
- `/retrospective` の提案生成へ「除去 → 代替・層別化 → 構造への組み込み → ルール追加（最終手段）」の引き算・代替ファースト検討順・時間損失時の前提問い直し・トレードオフ記載・Keep 拡張を追加し、ワークフロー正本（`workflow-principles.md` / `git-workflow.md`）へ検証強度のリスク層別化（3 層モデル）を明文化、`tests/run-all.sh` の `FF_RUN_ALL_CHANGED` クリーン通過時に `COVERS_DIFF` を記録するよう接続しました
- 対応プロジェクトで「品質ゲートを回して」と依頼すると、`verify-gate` スキルが読み込んだ toolkit のパスを `pnpm verify:gate` に渡し、検証結果と HEAD の記録を確認します。
- `/create-issue` の AI 工数の目安（`skills/create-issue/references/estimation.md`）に、新規 ADR と移行・互換契約を策定する設計専用（docs-only）の行を追加しました。後続実装を新しい bundle に分ける作業は、この Issue で行うときだけ同じ行に含めます。参照文書と現行コードの照合および執筆に、レビューと再照合を執筆の 1/3 から 1/2 で積みます。決定後の文書同期の行と、実装を含む複数コンポーネント横断の行とは分け、契約の照合と設計上の不変条件の固定にスコープを限ります。

### 変更

- `/close-issue` は、未チェックで precheck が止まったとき、その停止の EFFORT 行を使ってチェックと実績を 1 回の本文編集で直す。未記入の実績も同じ案内に含める。
- `scripts/mutation-harness.sh` が対照（変異なし）の失敗時に失敗行と出力末尾を表示し、既定では plugin root handoff 環境変数を子 suite へ継承せず、`--remap-plugin-root` 指定時のみ写し側へ張り替えるように改善しました
- `tests/lib/skill-byte-guard.sh` が SKILL 本線の容量上限超過時に、テスト suite の針を持たない行をバイト数降順で短縮候補として提示し、針の抽出に失敗した場合は候補を出さず理由のみを表示（fail-closed）するように改善しました
- ワークフローチェーンの既定を `/merge-cleanup` → `/retrospective` とし、`/ace-curate` は原則から推論で導けない知見（A〜D の B / C）がある PR のみ実行する運用へ改めました
- `/ace-curate` の Phase 2（Reflect）に A〜D の 4 区分判定を追加し、A（原則から推論で導ける）/ D（手続きのための手続き）の候補は破棄理由つきで落とし、C（1 回の失敗が取り返せない）は仕組みで強制して記録は 1 行に留める規則を明記しました
- `hooks/retrospective-context.sh` の事前注入文から毎 PR の `/ace-curate` と `ACE_DEFER_TO_RETRO=1` の前提を外しました
- `docs-template/05-operations/deployment/ace-cycle.md` の「反映の時期」に、開発 PR が多い導入先向けの推奨形として「まとめて（`mode=batch`）＋週 1 回の flush（`warn_after_days` の既存警告を合図にする）」を明示しました
- `/retrospective` の改善提案が規則を足す場合は、消す規則か強制する仕組みを必ず添える規則を追加しました
- 検証強度の 3 層モデルで、契約面の変更（Tier 2）を文書契約面（Tier 2a）と実行基盤の契約面（Tier 2b）へ分けました。入口規範や配布テンプレートなど契約文書だけの変更は、全件ゲートの代わりに「差分と交差する検査 + 文書横断検査の束」を通して差分を覆った印を記録でき、`finish.sh precheck` が全件ゲートの再実行を求めません。組み込み方は配布テンプレート `plugins/ff-dev-toolkit/docs-template/04-quality/TESTING.md` の「文書契約面を部分ゲートで覆う」にあります。実行基盤の契約面（ランナー・共有ライブラリ・hook 登録・共有依存・CI）の変更は、これまでどおり全件へ倒れます
- `tests/run-all.sh` の変更ベースの選択（`FF_RUN_ALL_CHANGED`）は、`docs-template/` 配下の Markdown と root の `CLAUDE.md` / `AGENTS.md` だけの変更を全件へ倒さず、文書横断 suite の束を足して実行します。実行基盤の契約面と同時に変えた回、`docs-template/` 配下の Markdown 以外（同梱の実行コード・設定）を変えた回、束が登録一覧と対応しない回は全件へ倒れます
- `tests/run-all.sh` の変更ベースの選択は、公開同期の直前にだけ明示起動する公開検査（run-all からは常に skip する）を、変更と字面が交差しても選択に入れなくなりました。これまでは skip が必ず 1 件混じるため、プラグイン配下の変更は部分ゲートを通しても差分を覆った印が付きませんでした。外した回は `🎯 選択に入れない suite:` 行で名乗ります
- ランナーの自己検証 `tests/run-all/verify.sh` を単体で起動したとき、別セッションの全件ゲート・公開検査・リリースが動いていても止まらず、待たなくなりました（`FF_RUN_ALL_WAIT` の指定も要りません）。`.sh` を変えた回のコミット前検査で、ゲート 1 周ぶん待つ必要が無くなります。全件ゲートどうしの排他は変わりません

### 修正

- 並行レビュー中でも、対応する変数展開や読み取り専用のコマンド置換から出力先を特定できる場合は、作業ツリー外へレビューのログを保存できます。書き込みを止めた場合は、出力先の指定方法や、下書きの退避とレビュー完了後の再適用手順を案内します。 [報告](https://github.com/feel-flow/ff-dev-toolkit/issues/164)
- 全件ゲート（`tests/run-all.sh`）の suite 起動環境を開発者のグローバル／システム git 設定・作者環境変数から隔離し、単体テスト実行由来の `mode=explicit` 記録がゲート回数・時間計測に混入しないようにしました。
- `hooks/guard-gate-in-flight.sh` と `tests/lib/gate-in-flight.sh` で worktree 走査・`jq` 解析・`git rev-parse` 呼び出しを集約し、worktree が多い環境や高負荷下でも走行中ガードの判定が 30 秒タイムアウトへ到達しにくい構造へ改善しました。
- `tests/lib/gate-in-flight.sh` のマーカー生存判定で、走査〜読み取り間の通常ファイル消失および生存確認〜時刻取得間のプロセス終了（TOCTOU）を非生存として扱い、実在する読み取り不可ファイルや symlink・生存 PID の時刻取得不能では引き続き fail-closed を維持します。
- ホスト委譲・外部 CLI レビューの 4 件の不具合を修正しました: Claude Code の Agent ツールが返す transcript 置き場（`~/.claude/projects/.../subagents/*.jsonl` 等）への `output_file` symlink を `--extract-subagent-response` で安全に解決（置き場外・非通常ファイルは引き続き拒否）、抽出成功時に対応する `delegated-review` レーンのみを解放しつつ `guard-review-in-flight` で `--extract-subagent-response` 単独実行を高速・厳格判定、ベースブランチの fast-forward 前進かつ差分不変時に `review-evidence.py finish` と `--resume` なしの委譲再実行でも証跡・前世代を保持、および `run_with_timeout` の `set -m` 起動段のジョブ制御警告を CLI の stderr から分離
- Grok CLI のレビュー中に、その実行のセッションから確認した推論・ツール実行の状態と経過時間を表示します。
- `tests/run-all.sh` の標準出力書き込みをサブシェル隔離の再試行付きヘルパ（`ff_stdout_write` / `ff_stdout_retry_cmd`、最大 3 回試行＝初回 1 回＋再試行 2 回。部分出力後の再試行で stdout 出力が重複する場合あり）へ集約し、PTY への大量出力中に `EINTR` 等の書き込みエラーが起きてもランナーが途中終了せず、全 suite 集計・サマリー・鮮度記録（`gate-record`）・fail-closed の終了コード判定まで完走するよう修正しました。
- `tests/run-all/cases/startup-guards.sh` の case 55 待機テストで固定 `sleep` に依存していたブロッカー解除を待機ログ同期待機（`_c55_wait_for_log`）とシグナルファイルへ置き換え、高負荷時の起動遅延による一過性失敗を防ぎつつ回帰検証（55-R）と標準出力書き込みエラー耐性検証（case 56）を追加しました。

## [1.12.0] - 2026-11-22

### 追加

- 終了コードガードで、`tail` を挟む単純なコマンド連鎖の書き換え候補を出せるようにした。再検査を通過した候補は、左側のコマンドと `tail` の両方が成功した場合に後続を実行する。
- 全件ゲート（`run-all.sh` と単体 `run-all/verify.sh`）に `FF_RUN_ALL_WAIT=1`（上限は `FF_RUN_ALL_WAIT_MAX_SECONDS`、既定 3600 秒）の自動待機モードを追加し、先行する全件ゲート・`public-layout` 検査・リリース（`develop` 追従 push まで）の終了後に自動開始するようにしました（待機同士は相互待ちしない）
- PR 作成直後の baseline ゲートを PR HEAD の別 detach worktree で回して元の作業ツリーでレビュー修正・commit を進められる手順を `git-workflow` ステップ6 と `multi-review` に追加しました
- Issue ブランチの作成・付け替え（`git switch -c` / `git checkout -b` / `git branch -m` / `git worktree add -b`）時に発火する `PostToolUse` hook（`hooks/warn-missing-ff-effort.sh`）へ `/knowledge-lookup`（`--impl` / `--class`）の着手前案内を追加し、同一セッションで `scripts/knowledge-commit.sh` が記録した確定 ACE 知見 ID を合わせて通知するようにしました
- `scripts/knowledge-lookup.sh` に実装語と作業クラス語を分けて受ける `--impl` / `--class` 引数を追加し、両系統指定時は系統ごとの結果と `RECORD impl` / `RECORD class` を分けて出力し、片軸のみ（未指定・空白のみ）のときは標準エラーへの警告と `RECORD` の `impl=未指定` / `class=未指定` 表示を出し、Playbook が読めた回の型付き形式 text 出力（`RECORD` 直前・標準出力）へ Playbook タイトル由来の作業クラス語候補を提示するようにしました（従来の位置引数形式は後方互換を保ちます）
- `knowledge-lookup.sh` に `--each` を追加しました。渡した語を 1 語ずつ別々に引き、1 回の起動で語の数だけ結果の節と `RECORD each ace=… obs=… keyword=語` の行を渡した順に返します。末尾の `SUMMARY` は語をまたいだ重複なしの件数と `each_keywords` を持ちます。従来の位置引数・`--impl` / `--class` の呼び出しと出力は変わりません
- `/ace-curate` の重複照合の手順を、候補語ごとのループ呼び出しから `--each` の 1 回の呼び出しへ改めました。Windows の Git Bash では起動のたびに読み取り境界の検査と store の読み取りに時間がかかり、語の数だけ直列に呼ぶと数分かかって打ち切られていました（実測: 8 語でループ 253 秒に対し `--each` は 52 秒。語ごとの結果は単独で引いた回と一致）
- `/workflow-doctor` に検査 13（作業ツリーの行末）を追加しました。リポジトリ直下の `.gitattributes` に行末を LF に固定する規則（`eol=lf`）があるかと、`git ls-files --eol` で作業ツリーが CRLF（`w/crlf`）のまま残っている追跡ファイルの件数を read-only で示し、LF に固定する手順（文字列パッチ規律の「まず作業ツリーを LF に固定する」）を案内します
- `eol=crlf` / `-text` を指定したファイルは意図した指定として数えません。CRLF を選んだ導入先は FAIL になりません（重大度は WARN / INFO）。git を読めない回は OK ではなく SKIP として報告します
- `finish.sh precheck`: PR 本文のコード span・コードブロック・HTML コメントおよび散文・引用ブロック中の closing keyword 参照を `CLOSES_TEXT_ONLY=` / `CLOSES_TEXT_ONLY_KIND=` として分離し、`CLOSES=` や受け入れ条件の照合対象（`AC_UNCHECKED=`）へ混ぜないよう修正し、散文・引用ブロック内の意図しない参照のみ停止して書き換えを案内する形へ変更。
- `multi-review.sh`: クロスモデルレビューの自動投入コンテキストを拡張し、Issue の AC / DoD に加えて背景・目的・やること・スコープ外・前提/制約の節（`ff-effort` コメントブロックと空節は除外、サイズ上限時は AC / DoD 優先）と、予約区切り文字検査・サイズ上限付きの untrusted PR タイトル/本文を封入し、自己申告を証拠扱いしない・diff 由来の欠陥や回帰を抑制しない・意図せぬスコープ外懸念の報告を継続する 3 ガードを観点契約へ明記。
- レビュー運用文書（`self-review.md`・`multi-cli-review-orchestration.md`）: ネイティブサブエージェントによる主担当セルフレビュー後の修正確認で、同じサブエージェントへ read-only の継続メッセージを送り、元の指摘の解消確認と修正由来の退行確認を既存の 2 巡上限内で依頼する手順を追加。

### 修正

- Windows で、リポジトリのフォルダー（またはその祖先）に本人・管理者・SYSTEM 以外の主体の書き込み権限が付いていると、`/knowledge-lookup`・`/ace-curate`・`/retrospective` の入口が `read-unverifiable` で止まるだけで次の操作が分からない不具合を修正しました。止めたときは、同じ検査を通る置き場（`~/.config/ff-dev-toolkit/wt/`）へ同じ commit の worktree を作る `git worktree add --detach` のコマンドを、停止文の共通形（止めた層 / 止めた規則 / 次の一手）で標準エラーの末尾に出します。その worktree を cwd にすれば、検索も知見の書き込みも同じ手順で続けられます
- 読み取り境界は緩めていません。止めた場所からは読まず、主体を許す設定値も足していません。案内する置き場も同じ検査を通ったときだけ名指しし、通らないときは置き場の条件だけを案内します。前に作った worktree が残っている 2 回目は、その worktree を同じ commit へ合わせるコマンドを出します
- `knowledge-commit add` は、commit-msg hook が裸の Issue 参照を拒否して末尾の括弧付き参照を要求するとき、同じ hook のドライランで `chore` / `docs` と末尾の括弧付き参照を順に試し、通る件名を選ぶ。ブランチ名に出典が無い default branch と detached HEAD では、明示した PR 番号か、そのブランチへ直近にマージされた PR から番号を解決する。従来の `knowledge` 件名と裸の参照を受理するリポジトリの件名は変わらない。
- `finish.sh precheck` が生成するマージと head ブランチの lease 付き削除の連鎖を、終了コードガードが正しく判定できるようにした。
- `scripts/multi-agent.sh` / `scripts/lib/multi-agent-boundary.sh`: `--output-dir`（および設定ファイルの `output_dir`）に既定出力ディレクトリ（`.review-results` / `.explore-results` / `.implement-results`）配下のサブパスを指定した場合、後続の `--archive-only` や `--fresh` が未知エントリとして停止する原因になるため、CLI 起動前・`--dry-run` 前に `exit 2` で拒否するよう修正（オーケストレータ自身が失敗時案内で生成する初期化済み既定ルート直下の `.recovery-*` 復旧出力を除く）。`.review-results` 自身・兄弟ディレクトリ・リポジトリ外の出力先は従来どおり利用可能。あわせて `skills/multi-review/SKILL.md` と `docs-template/05-operations/deployment/multi-cli-review-orchestration.md` に `--output-dir` を `.review-results/` の外に置く運用を明記し、先行レビューの案内も既定ディレクトリ配下ではなく repository 外の出力先へ改めた。大小を区別しないファイルシステムでは既定ディレクトリが未作成でも、空のディレクトリでも、綴りの違うサブパスを拒否し、別名で初期化した既定ルートの所有マーカーは同じディレクトリとして復旧コマンドを通す。正規の復旧出力が残っていても親の退避は停止せずそのディレクトリは動かさない。復旧名の通常ファイルや未初期化ディレクトリは未知エントリのまま停止する。復旧の再案内が親の直下へ上がるのは既定ルート直下の復旧ディレクトリだけで、それ以外の復旧名ではその中に並べる。所有マーカーの照合は同じディレクトリの別綴りも受け、大小比較は C ロケールに固定し、ハードリンクの別名だけでは大小を畳まない。親参照を含む出力先の `--dry-run` は解決エラーを成功に畳まない
- literal-write ガードが、Python・Node.js・Perl・Ruby に渡す引用なし heredoc で意図しないコマンド置換を実行前に検出するようにした。区切り語の引用と、環境変数またはファイルで値を渡す方法を案内する。
- マージ後の cleanup が別セッションのマージ済み worktree を削除候補に含める不具合を修正。既定では指定 PR の head と一致する worktree だけを候補とし、別の worktree を保全した理由や、削除が失敗したときに検出した登録・ファイルの消失を報告する。

### ドキュメント

- 文字列パッチの規律（`markdown-patch-discipline.md`）に「改行をまたぐ一致」の節を追加しました。作業ツリーを `.gitattributes` で LF に固定する手順、改行をバイトで判定する方法、CRLF の対象でもアンカーと置換値の改行を対象に合わせて当てるパッチ例（混在・0 件・複数一致は書き込み前に止める）を載せています
- 同じ規律の「リテラル書き込みの既定経路」に、ファイルへリダイレクトする heredoc とファイル編集機能の入力で保存値が変わる形を追記し、パッチ例に書き込み後の読み戻しを加えました
- レビュー 3 巡目以降を `FF_REVIEW_ROUND_ACK=1` で通す前に「AC・スコープ照合 / 入力境界の現実性 / パッチ連鎖の打ち切り」の 3 問を上位視点で点検する原則を `docs-template/05-operations/deployment/multi-cli-review-orchestration.md`・`docs-template/05-operations/deployment/review-response-policy.md`・`skills/multi-review/SKILL.md` へ明文化し、`tests/lib/review-round-counter.sh` の 3 巡目停止メッセージにも通過前点検と記録付き棄却の案内を追加しました

## [1.11.0] - 2026-11-20

### 変更

- GitHub Issue の着手時に自分を担当者へ追加し、紐づく Project の未着手項目は Status を着手中へ更新して再取得で確認する。

## [1.10.0] - 2026-11-20

### 変更

- GitHub Issue は通常・スコープ外・振り返りのいずれでも既定で未アサインで起票し、実装着手時に未アサインの Issue を自己アサインする。bundle では親 Issue を対象とし、既存の担当者は維持する。

## [1.9.1] - 2026-11-20

### 修正

- セッション開始時の版の併存通知が、Claude Code が不要と判定した古いキャッシュ（`.orphaned_at` の印が付いたもの）を数えなくなった。いまのセッションが読み込んでいる版は、印があっても数える
- 欠けたスキルの通知を伴わない版の併存だけを知らせるとき、画面の表示を版の数と範囲だけの 1 行にした。パスと版の一覧と掃除手順は、AI 向けの文脈に従来どおり残る

## [1.9.0] - 2026-11-20

### 変更

- `/create-issue`・`/out-of-scope-issue`・`/retrospective` が起票する Issue のタイトルと本文の書き方を、`plugins/ff-dev-toolkit/skills/create-issue/references/writing.md` に 1 つの正本としてまとめた。タイトルには仕組みの名前ではなく結果か効果を 40 文字前後で書き、台帳の番号や Count は本文の「関連」へ回す。本文は、ストーリーと背景のあとに「目的と期待効果」（目的・効果・得をする人）と「やること」（対象と方針。代替案とやらないことは、あるときだけ）を置き、末尾に「関連」を置く。7W2H1G は見出しにせず、書いた本文を点検するのに使う
- `/out-of-scope-issue` の本文の雛形に「目的と期待効果」（目的・効果・得をする人）の節を足し、台帳の番号の書き先を「発見元」に決め、タイトルの例を効果を書く形に改めた。`/retrospective` は提案の欄を上の節へ写す。背景には実測の要約だけを書き、台帳の番号・Count・詳しい経緯は「関連」へ回す。AC の材料が足りないときは推測で埋めずに「着手時に決める」と書く。fallback の起票例は本文をファイルで渡す形にした
- `/create-issue`（と、それを通して起票する `/retrospective`）は、リポジトリに Issue テンプレートがあるとき、同じ役割の節（例: 関連Issue と関連、スコープ外とやらないこと）をテンプレートの見出しにそろえて 1 つにし、同じことを 2 か所に書かない。`/out-of-scope-issue` はテンプレートがあっても 4 節のまま起票する
- 配布用の Issue テンプレート（`docs-template/.github/ISSUE_TEMPLATE/` の feature / bug / docs / infra / refactor）に「目的と期待効果」の節を足し、feature と bug には「やること」の節も足した。素の `gh issue create` で起票するときも同じ書き方に従うよう、`plugins/ff-dev-toolkit/docs-template/05-operations/deployment/git-workflow.md` の起票手順に案内を足した

## [1.8.0] - 2026-11-20

### 追加

- `plugins/ff-dev-toolkit/skills/pre-commit-check/SKILL.md`: 手順 8 の固定表へ種別 H（`skip-line-contract`）と `plugins/ff-dev-toolkit/tests/lib/precommit-skip-line.sh`（`skip_line_precommit_scan`）を追加し、テストの skip 理由行や許容表の変更時のみ `skip-line-contract` を commit 前に単体実行するよう更新（`plugins/ff-dev-toolkit/tests/skill-frontmatter/verify.sh` の固定表検証と合わせて反映）
- `plugins/ff-dev-toolkit/skills/retrospective/references/ledger.md`: 「時間損失の単発提案」節を追加。1 回のセッションで大きな時間を失った回（そのセッションで実行したレビューの巡か全体ゲートが 3 以上、または利用者が作業の遅さ・無駄を問うた）に、原因ごとの実測の内訳を報告し、防げた地点（スキルの手順・点検項目・ツールの出力・ゲート）への改善を `Count` の閾値を待たずに提案する。Issue 単位の累計である `EFFORT_*_review_rounds` / `EFFORT_*_gate_runs` はそのまま発火に使わない。台帳に既知の解があったのに失った時間は、「構造案なし」で閉じる前に、その解を失敗が起きる地点へ組み込む案を検討する。`SKILL.md` の「提案の閾値」がこの単発提案を閾値限定の例外に挙げ、振り分け表の ledger.md の行が「時間損失」を名指しする。`tests/retrospective-contract/verify.sh` が各規定に針を張る

### 変更

- 全件ゲート（`tests/run-all.sh` および単体 `tests/public-layout/verify.sh`）走行中の作業ツリー編集・Bash 書込・git 書き込みを PreToolUse で停止する `hooks/guard-gate-in-flight.sh`（抜け道: Bash 区間先頭の `FF_GATE_IN_FLIGHT_ACK=1` / Edit 系のプロセス環境 `FF_GATE_IN_FLIGHT_ACK=1`、無効化: `FF_DEV_TOOLKIT_SKIP=gate-in-flight`）を追加し、共有ライブラリ `tests/lib/gate-in-flight.sh`（`ff_gate_marker_status`）で残骸・再利用 PID マーカーを自動回収するよう統一。あわせて `tests/run-all.sh`（回帰ケース: `tests/run-all/cases/startup-guards.sh`）で run-all 検証を含む実行集合の並走・判定不能時に `rc=2` で早期停止し、委譲先が foreground 上限を超えうる全件ゲートと 600 秒超の連結コマンドを回さず親が直列実行する運用契約を更新

### 修正

- 本文が Refs だけの pull request は、対象 Issue のコメントにその pull request の完了報告があるとき、工数実績が未記入でもマージを止めない。報告が無いときは従来どおり止め、Issue は閉じないことと close-issue の実行を案内する。closing keyword で閉じる Issue と、マージコマンドの subject・body・body-file（8 KiB 上限）および GitHub MCP の commit_title / commit_message が closing keyword で閉じる Issue は、従来どおり実績の記入を求める。
- `check-refine-invariants` の分割 `playbook/CHANGELOG.md` 採用・走査条件に `## Changelog` 見出しの無い版見出し（`### [x.y.z]`）先頭形式を加え、分割先に整理操作行があるのに 0 件しか読めない場合は非 0 で停止するよう修正
- テストランナー自己検証の SIGTERM 回収ケース（`tests/run-all/cases/startup-guards.sh` の 54-I）が、走行中マーカーの出現だけでなく suite の起動まで待ってから TERM を送るよう修正。マーカー作成から INT / TERM の trap 設置までの隙間に TERM が届き、マーカーが残ってまれに偽の赤になる問題を解消した。あわせて 54-I と並列モードの 54-J は、run-all が TERM で終了したこと（終了コード 143）も確かめるようにし、TERM を無視して suite を完走させ、正常終了の後片付けでマーカーが消えた回を緑にしないようにした

### ドキュメント

- `/create-issue` の工数見積もりの AI 工数の目安表に、既存の仕組み（判定・ジョブ・API・設定の置き場所）を踏襲してつなぐ単独 PR の feature の行を足した。実装分 1.0〜1.5h とレビュー対応分 0.5〜1.0h で置く。人間工数の表で上位の行を選んでも、AI 予定をその量に合わせない。レビュー対応分の倍率（同額や、前提・契約を変える変更の 1.5〜2 倍）は当てず、固定費は従来どおり別建てにする。この種の feature に当てる行が無く、契約変更の倍率や画面ごとの積み上げで 6.0〜7.5h を置いた実測 3 件が、すべて過大側（乖離率 0.20〜0.29）に外れていた

## [1.7.0] - 2026-11-18

### 変更

- ACE 件数ゲートのブロック上限の既定値を 280 件から 380 件へ更新した。上限は「詰めてよい容量」ではなく再判断の発火点で、整理 1 回分の追加を賄う余裕を取り直した。refine 目安 130 件の警告は変えていない。従来の値で運用する場合は環境変数 `ACE_MAX_ENTRIES_PER_CATEGORY=280` を指定する

### 修正

- `tests/plugin-root-contract/verify.sh` の入口でロケール固定（`ff_ensure_utf8_locale`）を呼び、`LANG` / `LC_ALL` / `LC_CTYPE` 未設定で単体実行したときにマルチバイト否定文字クラス（`[^。]*`）がバイト評価されて negative control が偽赤になる問題を修正（`tests/cloud-env-setup/verify.sh` の消費側一覧へ追加）
- `merge-cleanup` Step 5 の `[gone]` ローカルブランチ `-D` 判定で、worktree が保持しておらず同名の same-repo MERGED PR が一意に特定できる場合にローカル OID がその PR head の祖先であれば削除対象とするよう拡張（PR head が未取得なら `--no-write-fetch-head` で一時取得、`--dry-run` は一時 object DB を使用。取得失敗・非祖先・複数同名 PR・fork PR・worktree 保持時は従来どおり保全）
- `finish` の検査のうち、PR のマージ状態ごとの出力を比べる箇所が、実行のあいだに経過時間の丸めの境界（0.1 時間刻み）をまたぐと偶発的に赤になる問題を直した。検査の中で時計を毎回進めて経過時間の値を必ず変え、その値だけを伏せて比べる。赤になった回は不一致の行を表示する

## [1.6.0] - 2026-11-18

### 変更

- 既定ブランチ上の git commit を実行前に止めるガードを追加しました。件名の先頭が knowledge: または release: のときだけ通し、HEAD が detached のときと既定ブランチを確定できないときは止めません。作業ディレクトリは、同じ呼び出しの cd・括弧のサブシェル・字面の値の代入を当てて決め、決まらないときは止めません。同じ呼び出しでブランチを切り替えたときは、切り替え後のブランチで判定します。既定ブランチへ直接 commit する運用のリポジトリでも止まるので、その運用を続ける場合は無効化してください。抜け道は区間先頭の FF_DEFAULT_BRANCH_COMMIT_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=default-branch-commit です。
- 同じ番号の open PR がその番号を閉じているとき、またはリモートに同じ番号のブランチがあるとき、git switch -c / git checkout -b / git worktree add -b と gh pr create を実行前に止めます。PR の本文は heredoc で渡す形と本文ファイルも読みます。照会を完了できないときは止めずに理由を出します。PR 作成では、自分のブランチ（--head の値か、PR を作る場所の現在ブランチ）のリモートと、自分のブランチの open PR は衝突に数えません。抜け道は区間先頭の FF_ISSUE_COLLISION_ACK=1、無効化は FF_DEV_TOOLKIT_SKIP=issue-collision です。
- 終了コード誤読ガード（`guard-exit-code.sh`）の背景実行の判定に、準備の行（代入・`cd`・`mkdir` など）や表示だけの行（`tail`・`wc` など）を足しても判定が変わらないことを確かめる検査（`tests/guard-exit-code/prefix-invariance.sh`）を足した。期待値表を持たず、行を足す前後の判定を比べる。ガードの判定そのものは変えていない。

### 修正

- 終了コード誤読ガード（`guard-exit-code.sh`）が、背景実行のゲート起動に置いた fail-fast の準備の行（`git checkout -- .claude/launch.json || exit 1` / `[ -d "$ROOT" ] || exit 9`）や、ゲートの前後に置いた表示だけの行（`git status --short .claude/launch.json` / `tail -n 15 /tmp/build.log`）を名指して止めていた誤検知を直した。末尾で `rc=$?; …; exit $rc` まで終了コードを伝播している本文は止めない。ゲートの直後を `cmd || exit N`（N は 0 以外の数字。256 の倍数を除く）で抜けるだけの平坦な行は、失敗を非 0 のまま外へ出す fail-fast の形として、背景実行・前景・静的走査のどれでも握り潰しと見ない。`|| exit 0`、パイプの手前の段のゲート、ゲートと `||` の間の別の区間（`a && b || exit 1`）、同じ本文の中でその行かそれより前にサブシェル・グループ・制御構文・関数定義（`time` / `coproc` と、終了コードを反転する先頭の `!` を含む）や、終了コードを書き換えうる `trap` が出た行（パイプや末尾の `&` に繋ぐと exit がその段だけを終えるため、ブロックが一度出た後の行は例外にしない）、`|| env exit 1` のようなラッパ越し、末尾の `&` は従来どおり止める。背景実行では `git status` と出力整形（`head` / `tail` / `less` / `more` / `cat` / `wc`。リダイレクトや heredoc でファイルへ書く形と、引数のファイルへ書く `tee` は除く。標準エラー出力の向け先（/dev/null や標準出力への複製）は書き込みに数えない）だけの行と、`set` / `shopt` / `unset` / `umask` / `trap` を終了コードの主体に数えない。`mkdir` などの準備の行の終了コードは、`cd /path || exit 2` や `git status` のような起動の無い行を挟んでも次の起動へ引き継ぐ（その間に `$?` を読む形は止める）。`exit $rc` を欠いた本文は従来どおり止め、検出した形としてゲートの起動行を示す。
- zsh の equals 展開ガードは、`=` だけから成る未引用の語（`echo ======` と `echo =====` のように長さが違う並びを含む）を、パーサが切った位置で二重引用符に入れて実行する。同じ綴りが引用の中にあっても、その引用は残す。`=cmd`、行継続、引用と連結した語のように一意に切れない呼び出しは実行せず、どの語がどの条件で切れないかを停止の理由に書く。二重引用符の中の `|` は、この判定を落としていなかった。
- version claim の生成（`update-version-claim.sh`）は、スクリプトを絶対パスで呼んでも対象の repo を作業ディレクトリ（cwd）から決めていた。そのため cwd が別の checkout に戻っていると、別の checkout の文書を見て `CLAIM_UNCHANGED` を返し、後の検証だけが不一致で止まっていた。これを直した。生成と検証（`check-version-claims.sh`）は同じ規則で対象の repo を決める。`--root`（repository の最上位を渡す）を付けた回はその repo だけを読み、生成側にもこの `--root` を足した。付けない回は従来どおり cwd の repo を対象にする。ただし起動したスクリプトが同じリポジトリの別の worktree にあるときは、どちらを対象にするかを呼び出しの形から決められないので、両方の最上位と `--root` を名指して止める。導入先のプラグインのスナップショットや、別のリポジトリにあるスクリプトからの起動は従来どおりで止めない。`--root` に repo の下位の directory を渡した回は、検証を「contract 未導入」のスキップへ倒さずに止める。両スクリプトは対象にした repo を `CLAIM_ROOT=` 行で出力する。knowledge-commit の `add --claim` は、生成と検証へ同じ repo の最上位を `--root` で渡す。
- `finish.sh precheck` は、対象 Issue が無くても、PR 本文・タイトル・コミット件名に Issue 番号の候補があれば停止するようになった。候補を表示し、PR 本文に `Refs` または `Closes` の行を追記して再実行するよう案内する。候補は受け入れ条件の照合や Issue を閉じる対象には加えない。参照候補も無い PR は従来どおり `PRECHECK=no-target` で終了する。
- 全件ゲートの `adapter-sandbox-contract` が、ヘルプを stderr へ出す Google Antigravity CLI（`agy`）を PATH に置いた環境で「--help が空を返した」と赤になり、全件ゲートとリリース gate が止まっていたのを直した。ヘルプの出力先を CLI ごとに宣言し、`agy` だけ stdout と stderr を両方読む。「`--sandbox` が無い」ことを確かめる CLI は、stderr の警告をヘルプと取り違えないよう stdout だけを読む。`agy` のヘルプは値の有無を表示しないので、`--sandbox` が値を取らないことは、エージェントを起動しない引数解析の確認（未定義フラグを渡して名指しされ方を見る）で確かめる。取り込み方と引数解析の確認は stub で常に検査するので、`agy` が PATH に無い環境でも退行を検出できる。

### ドキュメント

- `/create-issue` の AI 工数見積もりで、承認済みの設計を写すだけの実装は、同じ領域の直近実績を合計の基準にし、作業ごとの既定値は内訳の配分に使うよう明記した。
- ワークフロー運用原則の原則1に、止めてよい例外で確認を取るときの問い方を追加しました。先に設定値・配備の有無・公開範囲・保護の有無などの外部状態を読み取りで確かめ、その実値を示したうえで、方法の選択と、止めた範囲に含まれる後続操作（PR のマージ可否など）の承認を 1 問に束ねます。読めなかった項目は推測で埋めずに確認できないと示し、秘匿値は中身ではなく存否を示します。承認された範囲は再確認せずに最後まで進めます。
- 配布テンプレートの `docs-template/05-operations/deployment/git-workflow.md` を短くした（1,604 行から 1,276 行）。末尾の一般論 3 節を削り、そこにだけあった推奨（PR の大きさ・レビューが長期化したときの対応・ブランチの片付け）は該当する段の箇条書きへ移した。ステップ10 の詳細とセルフレビュー結果の記録のひな形は `knowledge-management.md` と `self-review.md` への参照に置き換え、Discussion 投稿用のナレッジテンプレートと「類似の Discussion があれば新規作成せず更新する」は `docs-template/05-operations/deployment/knowledge-management.md` へ移した。セルフレビューの観点のチェック項目は `self-review.md` を正本にした。長い段落 17 本は、規定を変えずに説明と経緯を削って短くした。

## [1.5.0] - 2026-11-16

### 追加

- **WSL 起動時の MSYS POSIX パス変換ガードと共通停止形式**: Windows の Git Bash から `wsl` / `wsl.exe` へ `MSYS_NO_PATHCONV=1`（先頭前置・先行 `export`）または対象を覆う `MSYS2_ARG_CONV_EXCL` なしで `/` 始まりの POSIX パス引数（`--flag=/…`・`VAR=/…` を含み、`--exec` 付きでも対象）を渡す呼び出しを `guard-wsl-shell.sh`（判定本体 `wsl-shell-scan.sh`）で実行前に停止して `MSYS_NO_PATHCONV=1` の前置を案内し、単一用途免除 `FF_WSL_PATHCONV_ACK` と無効化鍵 `wsl-pathconv`（`wsl-shell` が包含）、`ff_host_is_msys` によるホスト判定、および `ff_stop_block` による共通停止文 3 行を追加しました。
- **ADR 番号のレビュー前衝突検出**: `plugins/ff-dev-toolkit/scripts/check-version-claims.sh`（実装 `plugins/ff-dev-toolkit/scripts/lib/adr-collision-check.sh`）に、index で新しく追加された ADR 見出しおよび決定ログ行の番号を `origin` 既定ブランチと open PR 差分に照らして衝突を検出し、衝突相手・次の空き番号・PR 差分内の参照箇所（ファイル名と行番号）を名指しして停止する検査（open PR 照合不能時は未確認として非 0 停止）を追加しました。
- **ホスト委譲の実体参照ガードと transcript 抽出**: `--delegate-to-host` の再開時に、応答本文へ不等号・アンパサンドの HTML 実体参照が含まれている場合は応答ファイルを退避・削除せずに拒否して観点と応答パス・対処手順（transcript JSONL からの再抽出と意図的な場合の `--allow-html-entities`）を案内するよう変更し、サブエージェントの transcript JSONL（Claude・Antigravity・Grok・Codex）から最終応答をバイト単位で無加工書き出しする `--extract-subagent-response`（`--output-file` 併用）および handoff・統合レポート・手順正本の案内を追加しました
- **fail-fast でない git 書き込み連鎖ガード**: 1 回の Bash 呼び出しで `git add` / `git commit` / `git push` / `git merge` と事前検証 `cmp` を `;` や改行などで繋ぐ fail-fast でない連鎖を `guard-exit-code.sh`（判定本体 `tests/lib/git-write-chain-scan.sh`、OBS-104 Count 3 対策）で検出し、`&&` / `set -e` / `if` / `$?` で守られた形は素通ししつつ、一意な Claude PreToolUse 経路では先頭へ `set -e; ` を付与した `updatedInput`（書換後再検査通過時のみ）、抑止文脈・曖昧形・非対応ホストでは `FF_EXIT_CODE_ACK=1` 抜け道および `FF_DEV_TOOLKIT_SKIP=exit-code` 免除付きの共通 3 行 `deny`（候補コマンドに限り判定不能時は fail-closed）を追加しました。

### 変更

- **antigravity-cli レーンを自ホスト専用に**: 主担当が Claude Code / Codex / grok のセッション（`CLAUDECODE=1` / `CODEX_THREAD_ID` / `GROK_AGENT` が立つ）では、`--cli antigravity-cli` を明示した回でも `antigravity-cli-adapter.sh` が headless の `agy` を起動せず、導入確認より前に拒否して未確認（INCOMPLETE）として記録するようにしました。判定はアダプタの宣言 `ADAPTER_OWN_HOST_ONLY=true` と共通処理 `refuse_foreign_host_launch` で行い、ホスト委譲（`--delegate-dir`）と `--precheck` は従来どおりです。あわせて `self-review.md` のクロスレビュー・代替の候補から、他ホストが主担当の回の `antigravity-cli` を外しました。

### 修正

- **Antigravity Stop フックの誤発火・連続ブロックを抑止**: Antigravity の 0 始まり `executionNum` に対して `Stop` 正規化の既定値と `stop_hook_active` 境界を 0 始まりへ修正し、スキル `SKILL.md` の `read_file` をチェーン終端の実行扱いから分離するとともに、圧縮版トランスクリプト内の JSON 文字列化ツール引数を展開して実コマンド実行を判定するよう改善しました。

## [1.4.0] - 2026-11-15

### 追加

- close-issue スキルの手順 7 に MERGE_COMMAND を単独の Bash 呼び出しで実行して読み戻しを次呼び出しに分ける規律を追記し、PR を伴わない検証完了 close モード（prless-close.md）を追加
- `plugins/ff-dev-toolkit/skills/pre-commit-check/SKILL.md`: 手順 8 の静的 suite プリフライト固定表に種別 G（新規 suite の `verify.sh` が `--diff-filter=A` で追加されたときに `docs-fact-drift` と `adapter-env-isolation-selftest` を単体実行する規定）を追加し、`plugins/ff-dev-toolkit/tests/skill-frontmatter/verify.sh` に種別 G の契約 pin と最低行数 7 の照合を追加
- **precheck の競合・再計算中ガード**: `finish.sh precheck` が `PR_JSON_AGAIN` から `mergeable` / `mergeStateStatus` を確認し、`CONFLICTING` または `DIRTY` は `PRECHECK=blocked`（base 取り込み・競合解消・ゲート再実行を次の一手として出力、終了コード 1）で停止し、`UNKNOWN`（または未取得）はライブ取得時のみ 2 秒おきに最大 3 回再読込して確定しなければ `PRECHECK=undetermined`（終了コード 2、理由を出力し `MERGE_COMMAND` 未生成）で停止、`MERGEABLE` 時は従来と同一の出力を保つよう変更しました
- Google Antigravity 向け利用・運用ガイド `USING_WITH_ANTIGRAVITY.md` を同梱し、`sync-plugins.sh` に管理クローン取得・追従（`--repo` / `--clone-dir`）と同期状態ファイル（`sync-state.json`）への保存を追加
- Google Antigravity 向け自動更新コマンド `scripts/antigravity/auto-update.sh`（クリーンな既定ブランチのみの安全な fast-forward 更新・`hooks.json` オプトイン追従・`--dry-run` / `--force`・日次 `--hook` モード）および `hook-shim.sh --async` による `SessionStart` 非同期自動更新を追加

### 変更

- `plugins/ff-dev-toolkit/tests/run-all.sh`: 失敗した suite がすべて `STALE`（base 先行）に含まれている場合は、部分再実行コマンドより先に「base を取り込んで通しで 1 回回し直す（マージの根拠になる）」と通しコマンドを案内し、部分再実行は同じ行で確認用・マージの根拠にならないことを明示するよう変更（混在・鮮度以外の赤では従来案内を維持）
- `plugins/ff-dev-toolkit/docs-template/05-operations/deployment/multi-cli-agent-orchestration.md`・`plugins/ff-dev-toolkit/docs-template/05-operations/deployment/git-workflow.md`・`plugins/ff-dev-toolkit/docs-template/05-operations/deployment/self-review.md`・`plugins/ff-dev-toolkit/skills/multi-implement/SKILL.md`・`plugins/ff-dev-toolkit/skills/multi-review/SKILL.md`・`plugins/ff-dev-toolkit/skills/multi-review/references/waiting-work.md`・`plugins/ff-dev-toolkit/skills/multi-review/references/fix-handoff.md`・`plugins/ff-dev-toolkit/skills/create-issue/references/filing.md`・`plugins/ff-dev-toolkit/skills/out-of-scope-issue/references/filing.md`・`plugins/ff-dev-toolkit/tests/docs-gates/verify.sh`・`plugins/ff-dev-toolkit/tests/markdown-patch-discipline-refs/verify.sh`: セッション途中で scratchpad が消えても検証用スクリプト・長時間ゲートのログ・PR/Issue 本文の下書き・指示書が失われないよう保存先を `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下へ分離し、scratchpad を消えても困らない使い捨て用途に限定

### 修正

- `/merge-cleanup` の Step 5 において、clean かつ unlocked な `[gone]` linked worktree でもマージ済み PR 一覧の `(名前, OID)` がローカルブランチの HEAD と完全一致する場合のみ削除対象とし、未一致や一覧取得失敗（fail-closed）時は worktree とローカルブランチを保護するよう修正した

### ドキュメント

- `plugins/ff-dev-toolkit/skills/create-issue/references/estimation.md`: AI 工数の目安表に ADR を伴う複数コンポーネント横断の機能追加、記事・レポート（一次ソース確定）、流用可能な Native / UI 変更、一次公式仕様を事前確認済みの新規プラットフォーム・外部仕様統合 bundle の 4 行を追加し、並列サブエージェント実装での畳み込み（0.33〜0.37 倍）と固定費の別建て関係、起票後に範囲が広がった補正元の扱い、および bundle 固定費を全件ゲート回数・レビューの層・専用セキュリティゲート巡回の和で見積もる式を明記
- `plugins/ff-dev-toolkit/skills/close-issue/references/effort.md`: サブエージェントを使った回の `task-notification` の `duration_ms` を担当別合算・統括の「約」分離・上限/中断除外で記録する手順と、起票後に範囲が広がった Issue の記録方法を追記

## [1.3.0] - 2026-11-14

### 追加

- 観測台帳（`docs/08-knowledge/OBSERVATIONS.md`）を定期整理するスキル `observation-refine` を追加しました。昇格閾値に届かないまま溜まったエントリを、既存 Issue への紐付け・同じ主張の統合・再発のないエントリの archive・定着済みの Keep の `mitigated` 化で見直します。dry-run、承認、適用の 3 段で進み、利用者が依頼したときだけ実行します。
- 整理は観測履歴を消しません。状態の移行は観測メモへの 1 行の追記で残し、同梱の `scripts/observation-refine.sh check` が適用の前後を照合して、既存の行の削除や書き換えがあれば違反として報告します。
- `scripts/observation-refine.sh report` が整理の候補を出します。再発のないエントリの基準は既定で「最後の観測から 180 日を超え、かつ回数が 1 以下」で、`--stale-days` と `--stale-max-count` で変えられます。Issue の一覧を渡さなかった回や、一覧が取得の上限に達した回は「未確認」と表示し、「候補なし」とは表示しません。紐付けと統合の候補は語の重なりで絞った補助の信号で、採否は本文を読んで決めます。
- `scripts/knowledge-lookup.sh` に、観測台帳の全エントリをタブ区切りで出力する読み取り専用のモード `--ledger-dump` を追加しました。
- 統合したエントリは `archived` になり、`Issue` 列が台帳内の統合先を指します。同じ主張が再発したときは統合先へ計上します。`/knowledge-lookup` の `archived` の説明と、配布テンプレートの台帳冒頭にある `Status` の値域の行をこの読み方に合わせました。統合できるのは `Kind` が同じエントリ同士だけです。
- 決定木が持てる葉の数の上限を 55 から 60 へ上げました。
- Google Antigravity 向けに、プラグイン・スキル symlink および spec-docs MCP をネイティブ構成へ展開・検査するスクリプト（scripts/antigravity/sync-plugins.sh）を追加
- Google Antigravity CLI（`agy` / `antigravity-cli`）アダプタ、環境変数 `MULTI_AGENT_MODEL_ANTIGRAVITY_CLI`、ホスト検出（`ANTIGRAVITY_AGENT=1`）・専用セキュリティゲート `antigravity-session`・ホスト委譲（`--delegate-to-host=antigravity-cli`）および `AGENTS.md` 24,000 バイト上限の機械検査を追加しました。
- Google Antigravity 向けに `scripts/antigravity/sync-hooks.sh`（`~/.gemini/config/plugins/ff-dev-toolkit/hooks.json` 展開）と双方向変換シム `scripts/antigravity/hook-shim.sh`、`retrospective-chain-tail.mjs` の Antigravity `transcript.jsonl` 対応を追加しました。

### 変更

- `finish.sh precheck` のマージ後工程の判定が、閉じた工数ブロックの中の `effort_evidence` と `effort_basis` の行を語の一致から外すようにした。ブロックの境界は行全体が ff-effort の begin と end の HTML コメントである組。`effort_deploy` と受け入れ条件の行はこれまでどおり一致する。境界が閉じていない、前後が逆、入れ子の本文は除外せず可視の全行を見る。語に当たったのに外した行は `POST_MERGE_EXCLUDED=` に出す。`FF_POST_MERGE_TERMS` と `FF_POST_MERGE_PATHS` を設定していない導入先の出力は変わらない。
- 同梱の sync-sha-contract 検査に、リリース受付 Issue の末尾へ置く更新告知のチェック項目を確かめるケースを追加した。新規作成で 1 回だけ付くこと、受付や担当の更新でチェック状態と投稿 URL がそのまま残ること、告知欄の無い旧 Issue には一度だけ足すこと、行末に CR が入っても重複しないこと、公開完了の close だけが告知を未投稿の作業として残し、not-needed の close は告知を求めないこと、公開後に Issue への記録だけが失敗した回も告知を未投稿として 1 回だけ示すこと、停止と dry-run では告知の行を出さないことを検査する。

### 修正

- cross-model で観点を 2 つ以上渡すと、プランを作る前に捨てられる観点を名指しして止まる。distributed で登録表のどの CLI も持たない観点も、その名前を出して止まる。1 つの CLI を明示した複数観点は従来どおりその CLI のプランに残る。
- 前のブランチの PR が origin と同じ GitHub リポジトリでマージ済み（fork や GH_REPO の別リポジトリは見ない）で、そのリモート ref も無く、手元の commit（削除済みなら、そのブランチから離れたときの reflog）がその PR の head と一致するとき、残っている Critical の系列を自動で退避して新しいレビューを始める。系列 token は commit を含まない。マージ前、リモート ref が残っているとき、commit が一致しないとき、または照会できないときは、従来どおり止まって退避を案内する。
- レビュー出力先の祖先が他者から書けるときの拒否文は、検査して通ったディレクトリだけを案内する。通るディレクトリが無いときは、通らないパスを出さない。レビューの出力先に scratchpad や共有の一時領域を使わない。
- macOS の既定の一時領域（パスの末尾がスラッシュ）で、リリース受付の回帰テストが使う jq の差し替えが自分自身を呼び続け、プロセスを使い切って失敗する問題を直しました。同じ時間に走っていたほかの回帰テストが巻き込まれて失敗することもありました。
- リリース受付 Issue の書き込み後の読み戻しは、本文に含まれる CR だけの差では失敗しない。token の不一致など CR 以外の差はこれまでどおり失敗する。jq の生出力に付く CR は組み立てた本文から除く。呼び出し側がコマンド置換で受け取る本文の末尾改行は、CR が無いときと同じになる。保存されている本文（CR を含む）と描画結果の比較は緩めず、CRLF の本文は一度 LF へ書き直す。同梱の sync-sha-contract 検査に、HEAD が変わったとき本文全体が CRLF でも終端行を見つけて告知欄を残した LF の本文へ更新するケースと、PATH 上の jq が生出力の各行へ CR を付けるケースを追加した。
- 同梱の sync-sha-contract 検査に、リリース受付 Issue の本文が CRLF のときのケースを追加した。最終行だけ改行の無い CRLF の本文を LF と同じ状態として読み、受付の dry-run は書き直しを予定するだけで本文を変えず、本実行で CR の無い本文へ一度だけ書き直して末尾の告知欄を保つこと、担当の照合が CRLF の本文で止まらないこと、jq が CRLF を出すホストでも Issue の作成・更新で送る本文と、更新・読み戻しの URL と出力に使う Issue 番号に CR が入らないことを検査する。
- `finish.sh knowledge-commit add` と `sync-playbook-frontmatter.ts` は、`PLAYBOOK.md` の `## Changelog` が説明文や箇条書きを持つ誘導スタブでも、節内のリンクが固定候補（`CHANGELOG.md` / `playbook/CHANGELOG.md`）を指していれば分割側の Changelog を読む。これまでは空行とリンク単独行だけのスタブしか分割側へ譲らず、説明文つきのスタブでは「Changelog の追加 / カウンター更新の行が 1 件も読めません」（rc 2）と「frontmatter version と Changelog 最新版が一致しません（Changelog 版見出しなし）」で毎回止まっていた。固定候補へのリンクが無い文章と、履歴らしい行（`- ACE-…` / `Helpful +1` など）が残る本体は、従来どおり本体の読めない Changelog として止める。
- 分割側の `CHANGELOG.md` は、`## Changelog` 見出しを持たず `### [x.y.z] - YYYY-MM-DD` から始まる形も読む（最初の版見出しより前にレベル 2 見出しがある場合は読まない）。`PLAYBOOK.md` 本体は従来どおり `## Changelog` 節だけを読む。
- `knowledge-commit add` は、出典 PR に closing Issue が無いとき、同じ PR の本文の `Ref` / `Refs #N`（出現順の最初の同一リポジトリ参照。`owner/repo#N` は数えない）、次に PR タイトルの最初の `#N` から件名の Issue 番号を補う。`Refs` だけで Issue を参照する PR でも、既定のブランチ名（`chore/ace-from-pr-` に PR 番号を続けた形）のまま commit-msg hook を通る（これまではブランチ名の末尾へ Issue 番号を足して付け替える必要があった）。closing Issue がある PR は従来どおりそれを優先し、どれも取れなければブランチ名の `#N` → rc 4 のまま。`--github-input` の `knowledge.subject-issue` も同じ順で、raw に `title` / `body` があれば使う。
- zsh ホストの Bash ツール呼び出しで、zsh が履歴修飾子として値を書き換える `$name:r` などの形（二重引用の中を含む）を、入力書き換えに対応した Claude Code 環境では `${name}:r` へ書き換えて通す。文を足さず語の綴りだけを変え、bash では同じ値になるので、権限モードを問わない。これまでは既知の限界として素通しし、`"+refs/heads/$db:refs/..."` の `:r` で refspec が黙って壊れていた。書き換え案が一意に決まらない呼び出しと未対応の環境は従来どおり無出力で通す。

## [1.2.0] - 2026-11-11

### 追加

- `multi-agent.sh` のレビューは、主担当でもホスト委譲でもないレーンを起動する前に、モデルを起動しない取得だけでそのレーンが使えるかを確かめる。何を確かめられるかはアダプタが宣言する（codex は App Server の `account/rateLimits/read` で残量、claude は `claude auth status --json` で認証だけ、grok と copilot は確かめない）。残量が明示的に尽きている・未ログインのレーンは起動せず、結果ファイル（`Status: incomplete` と理由コード `lane-precheck-billing` / `lane-precheck-auth`）と統合レポートに「未確認（利用枠）」「未確認（認証）」と記録する。主担当が全観点を完走していれば、実行時に利用不可で落ちた回と同じく主担当のみで完了（0 終了）になる。確かめられない・取得に失敗した・期限を過ぎた回は通常どおり起動する。dry-run はプランの各 CLI の下に確認の結果を出す。`MULTI_AGENT_LANE_PRECHECK=off` で無効化、`MULTI_AGENT_LANE_PRECHECK_TIMEOUT` で 1 回の取得の期限（既定 10 秒）を変えられる。
- 同じレビュー入力の `--resume` は、事前の確認で尽きていると分かったレーンと、CLI 自身の失敗（何も出力せずに利用枠・認証・モデル非対応で終了）から利用不可と確定したレーンを再起動しない。記憶は入力ごとの resume キャッシュの中にだけ置くので、別の HEAD・diff・プランでは確かめ直す。`--retry-exhausted` で記憶を捨てて起動し直せる。どのレーンも起動しなかった回は非 0 のまま、ホストが diff を直読するよう案内する（完了は名乗らない）。
- CLI が非 0 で止まった回の結果ファイル先頭に「停止理由の候補」を出す。stderr を末尾 4KB へ切り詰める前に、プロンプトと一致する行を除いたエラー行を拾い、確度（runner の期限は確定、利用枠・認証の語に当たった行は推定、それ以外は不明）を付けて根拠の行と一緒に書く。統合レポートの「未確認 › 未完了の観点」にも同じ候補と根拠を添える。どの CLI のレーンでも（主担当・副担当を問わず）共通層で同じ処理になる。表示専用で、同じ CLI の残りタスクのスキップ・主担当のみの完了・終了コードの判定には使わない。

### 修正

- `finish.sh precheck` は、merge-cleanup と同じ保護判定（develop / main / master / `staging/*` と FF_MERGE_CLEANUP_PROTECT_BRANCHES。未設定時は `release/*`）に当たる head について、MERGE_COMMAND から --delete-branch と head 削除の尾を外す。同一リポジトリの PR は HEAD_DELETE_RESULT=skipped-protected を出し、fork / 判定不能の PR も --delete-branch を外す。削除 script も同じ名前なら照会せず rc 0 で skipped-protected を返す。保護設定が不正な回は precheck が rc 2 で MERGE_COMMAND を出さず、削除 script も rc 2 で ref を残す。通常の feature ブランチは従来どおり lease 付きで削除する。

### ドキュメント

- 公開 README の「バージョンと書籍からの参照」に、1.0.0 で互換性を約束した 4 系統（skill の起動名・hooks・環境変数・導入先へ配置されるパス）と、1.0.0 以降の版の上げ方（「破壊的変更」があれば major、「修正」だけなら patch、それ以外は minor。契約の要素の削除は最低 1 つ前のマイナー版で予告する）を書いた。
- 0.x 期の移行案内（v0.7.0 の改名・旧 Codex standalone copy）をインストールの節と収録内容の節から外し、新しい節「0.x からの移行」へまとめた。同じ節に、0.x から 1.x への更新手順（`claude plugin marketplace update` → `claude plugin update ff-dev-toolkit@ff-dev-toolkit` → Claude Code の再起動）と、v1.1.0 で読まなくなった古い宣言の名前の書き換え先を書いた。

## [1.1.0] - 2026-11-10

### 修正

- 背景でゲートを起動する Bash のうち、単語分割の書き換えが先頭へ `setopt SH_WORD_SPLIT; ` を付け、終了コードを `exit $rc` まで伝播している呼び出しを、終了コードガードが止めなくなりました。終了コードを伝播しない呼び出しは、これまでどおりゲートの起動行を名指して止まります。

### 削除

- L4 宣言をまとめる前の旧名（`FF_DEV_TOOLKIT_SKIP_` で始まる個別の名前 24 個と、`FF_DISCARD_UNCOMMITTED` / `FF_REVIEW_LOCK_OVERRIDE`）を、内部の別名として読むのをやめた。どれも 1.0.0 の前に契約から外した名前で、置き換え先は `FF_DEV_TOOLKIT_SKIP` に鍵をカンマで並べる書き方（例 `FF_DEV_TOOLKIT_SKIP=exit-code`。鍵の一覧は `plugins/ff-dev-toolkit/PUBLIC-SURFACE.md` の 4-3）と、`FF_` + 鍵 + `_ACK=1` の型の承認。ガードと通知を止めていた旧名は効かなくなり、そのガードと通知はふたたび動く。終了コード・リテラル書き込み・レビュー走行中の 3 つのガードが止めたときは、停止文の「次の一手」の行に、その旧名を読まなくなったことと新しい書き方を添える
- 副作用のある 4 つの鍵（`auto-update` / `codex-auto-update` / `effort-metrics` / `decision-tree`）の旧名は、別名として読む代わりに、値が空でなければ（`0` でも）その処理を止めたままにする。旧名で止めていた環境で、更新や記録が黙って動き出さないようにするため。これまで値が `1` のときだけ止めていた 3 つ（`codex-auto-update` / `effort-metrics` / `decision-tree`）は、止まる範囲が広がる。SessionStart の通知は、旧名を見つけるたびに置き換えを案内する
- `FF_DEV_TOOLKIT_SKIP_ISSUE_LABEL_GUARD=1` をコマンドの先頭に置く 1 回分の形も読まなくなった。1 回だけ通すときは `FF_ISSUE_LABEL_ACK=1` を使う

## [1.0.0] - 2026-11-10

### 変更

- 公開面の文書 `plugins/ff-dev-toolkit/PUBLIC-SURFACE.md` の「契約と内部」に、版番号との関係を書き足した。1.0.0 より前（0.x）は破壊的変更を含む版も minor で上げ、1.0.0 以降は契約の破壊的変更を含む版で major を上げる（内部の変更では上げない）。1.0.0 以降に契約の要素を削除するときは、最低 1 つ前のマイナー版で CHANGELOG の「変更」節に「次の major で削除予定」と予告し、予告した版では旧名の受け入れを残す

### 修正

- 公開配置を合成して公開 suite セットを回す同梱テスト `tests/public-layout/verify.sh` が、macOS 標準の `/bin/bash`（3.2）のように常駐 helper の経路を持たない起動 shell で、内容に欠陥が無くても赤になっていた問題を直した。`knowledge-lookup-resident-acl` はその shell では suite ごと skip するが、公開リポジトリの週次 CI（`.github/workflows/weekly-public-run-all.yml`）の skip 許容名簿は `changelog-public-tags` だけなので、同じ step を合成配置で回すと「許容名簿に無い suite が skip した」で止まっていた。public-layout は step の前にこの suite を同じ PATH の bash で単体で回し、suite 自身の skip 理由行（常駐 helper の経路を持たない）を確かめた回だけ、内部の受け渡し値 `FF_PUBLIC_LAYOUT_ALLOWED_SKIP_SUITES` でこの suite を step の許容名簿へ足し、許容した旨を 1 行出す。単体実行が赤なら step へ進まずに止め、別の理由の skip は従来どおり許容しない。週次 CI はこの値を設定しないので、CI の許容名簿は `changelog-public-tags` だけのまま変わらない。
- 判定は新しい `tests/public-layout/resident-skip-allow.sh` に置き、`tests/skip-line-contract/verify.sh` が stub の suite（理由行つきの skip・別の理由の skip・字下げした部分 skip・実際に回った回・赤・不在）と、週次 CI の workflow の許容名簿の既定（未設定・空なら `changelog-public-tags` だけで、workflow 自身はこの値を設定しない）を固定する。

## [0.181.0] - 2026-11-09

### 破壊的変更

- hook のガード・通知・記録を止める宣言（SKIP）を 1 つの変数 `FF_DEV_TOOLKIT_SKIP` にまとめ、次の 25 の名前を契約から外した: `FF_DEV_TOOLKIT_SKIP_AUTO_UPDATE` / `FF_DEV_TOOLKIT_SKIP_BACKGROUND_CWD_GUARD` / `FF_DEV_TOOLKIT_SKIP_CHECKOUT_GUARD` / `FF_DEV_TOOLKIT_SKIP_CODEX_AUTO_UPDATE` / `FF_DEV_TOOLKIT_SKIP_CREDENTIAL_OUTPUT_GUARD` / `FF_DEV_TOOLKIT_SKIP_DECISION_TREE` / `FF_DEV_TOOLKIT_SKIP_EFFORT_ACTUAL_GUARD` / `FF_DEV_TOOLKIT_SKIP_EFFORT_METRICS` / `FF_DEV_TOOLKIT_SKIP_EXIT_CODE_GUARD` / `FF_DEV_TOOLKIT_SKIP_ISSUE_LABEL_GUARD` / `FF_DEV_TOOLKIT_SKIP_LITERAL_WRITE_GUARD` / `FF_DEV_TOOLKIT_SKIP_LONG_GATE_BACKGROUND_GUARD` / `FF_DEV_TOOLKIT_SKIP_MERGE_CLOSING_GUARD` / `FF_DEV_TOOLKIT_SKIP_PR_FOLLOWUP_GUARD` / `FF_DEV_TOOLKIT_SKIP_REVIEW_IN_FLIGHT_GUARD` / `FF_DEV_TOOLKIT_SKIP_REVIEW_ROSTER_CHECK` / `FF_DEV_TOOLKIT_SKIP_SKILL_DRIFT_CHECK` / `FF_DEV_TOOLKIT_SKIP_SUB_ISSUE_ID_GUARD` / `FF_DEV_TOOLKIT_SKIP_UPDATE_CHECK` / `FF_DEV_TOOLKIT_SKIP_WSL_NOTICE` / `FF_DEV_TOOLKIT_SKIP_WSL_SHELL_GUARD` / `FF_DEV_TOOLKIT_SKIP_ZSH_EXPANSION_GUARD` / `FF_DEV_TOOLKIT_SKIP_ZSH_GLOB_GUARD` / `FF_DISCARD_UNCOMMITTED` / `FF_REVIEW_LOCK_OVERRIDE`
- SKIP の置き換えの規則: 旧名から接頭辞 `FF_DEV_TOOLKIT_SKIP_` と末尾の `_GUARD` だけを外し、小文字と `-` にした鍵を書く。`FF_DEV_TOOLKIT_SKIP_X_GUARD=1` は `FF_DEV_TOOLKIT_SKIP=x` へ書き換える（例: `FF_DEV_TOOLKIT_SKIP_ZSH_GLOB_GUARD=1` は `FF_DEV_TOOLKIT_SKIP=zsh-glob`、`FF_DEV_TOOLKIT_SKIP_UPDATE_CHECK=1` は `FF_DEV_TOOLKIT_SKIP=update-check`）。鍵の一覧は配布物の `PUBLIC-SURFACE.md` の 4-3 と README の鍵の表にある。値は小文字の鍵をカンマで区切った形だけを受け付け、それ以外の値は全体を未設定として扱う（ガードは効いたまま）。すべてを止める鍵は置かない
- 1 回だけ通す承認（ACK）は `FF_` + 鍵 + `_ACK` の型に揃え、型から外れていた 3 つを改名した: `FF_REVIEW_LOCK_OVERRIDE=1` は `FF_REVIEW_LOCK_ACK=1` へ
- 同じく `FF_DISCARD_UNCOMMITTED=1` は `FF_DISCARD_UNCOMMITTED_ACK=1` へ
- 同じく、`gh issue create` の先頭へ 1 回分として前置していた `FF_DEV_TOOLKIT_SKIP_ISSUE_LABEL_GUARD=1` は `FF_ISSUE_LABEL_ACK=1` へ（環境に置いてセッションの間ずっと止める形は `FF_DEV_TOOLKIT_SKIP=issue-label`）。ほかの 16 の ACK（`FF_ZSH_GLOB_ACK` など）の名前と置き場所は変えていない
- 意味の違い: `FF_DEV_TOOLKIT_SKIP_AUTO_UPDATE` は値が空でなければ（`0` でも）自動更新を止めていたが、新しい形は `FF_DEV_TOOLKIT_SKIP` に鍵 `auto-update` を書いたときだけ止める。ISSUE_LABEL の 1 回分の前置は SKIP の名前から ACK（`FF_ISSUE_LABEL_ACK`）へ移った
- 復旧手順: ホストの settings.json の `env`、shell の rc（`~/.zshrc` / `~/.bashrc` など）、CI のワークフローの環境から旧名を探し、上の規則で書き換える。探すときは `grep -rnswE 'FF_DEV_TOOLKIT_SKIP_[A-Z0-9_]+|FF_REVIEW_LOCK_OVERRIDE|FF_DISCARD_UNCOMMITTED' ~/.claude/settings.json .claude/settings.json .claude/settings.local.json ~/.zshrc ~/.bashrc .github/workflows` の 1 行を使える
- 複数の宣言は 1 つの変数にカンマで並べる。例: `FF_DEV_TOOLKIT_SKIP_UPDATE_CHECK=1` と `FF_DEV_TOOLKIT_SKIP_WSL_NOTICE=1` を置いていたなら `FF_DEV_TOOLKIT_SKIP=update-check,wsl-notice` の 1 つにする
- 旧名（上の 25 と、以前から内部だった `FF_DEV_TOOLKIT_SKIP_COMMIT_IDENTITY_GUARD`）は内部の別名として 1.1.0 より前の版まで読まれる。hooks が発火するホストでは、旧名で止めると新しい書き方が通知される（SKIP の旧名はセッション開始時、ACK の旧名はその呼び出しのとき。scripts から読む宣言は通知しない）。1.1.0 からは読まれなくなる

### 追加

- hook のガード・通知・記録を止める宣言（SKIP）の鍵と、1 回だけ通す承認（ACK）の名前を 1 つの名簿へまとめ、SKIP の判定を共通の関数へ集めた。名簿と実装・公開文書・試験の隔離が食い違うと、新しい検査 `l4-declarations` が赤にする

## [0.180.0] - 2026-11-09

### 追加

- hook・全件ゲート・部分 skip の判定が止まるときの文を、末尾がちょうど 3 行（`止めた層:` / `止めた規則:` / `次の一手:`）で終わる共通形にそろえた。形は新しい lib `scripts/lib/stop-block.sh` の `ff_stop_block` が組み、層は 環境 / 方針 / ガード / 宣言 のどれか、規則は ASCII の kebab-case の名前と正本ファイルで名指す。採用したのは `hooks/guard-exit-code.sh` / `hooks/guard-literal-write.sh` / `hooks/guard-review-in-flight.sh` の deny（先頭の警告文は変えずに末尾へ足す）、`hooks/run-bash-hooks.sh` が書き換えを拒否する回、`tests/run-all.sh` の必須 suite の skip（次の一手に再現コマンド）、`tests/lib/release-skip-profile.sh --check` の停止（表の `stop:` の案内を次の一手の 1 行へまとめる）。lib を読めないときは各所の中で `stop-block-unavailable` の 3 行を出して止める（黙って通さない）。集約入口 `hooks/run-bash-hooks.sh` は、複数の deny をまとめるとき未実行の注記を理由文の先頭に置き、deny の理由のうち停止文の 3 行で終わるものを最後へ回す（停止文を持たない別のガードの deny が混ざっても、利用者が最後に読む 3 行を停止文にする）。hook は lib をサブシェルの中でだけ読み、lib が途中で抜けても素通しせずに止まる。部分 skip の停止は、表にあるが案内の無い `stop` 行（検査を回せる環境を整える）と表に無い行（表か検査を書き直す）で次の一手を分ける。リリースの gate 段は、全件ゲートが必須 suite の skip で停止文を出して止まった回にその 3 行を包み直さない。新しい検査 suite `tests/stop-block-contract` が形・採用名簿・deny の端から端を見る。
- 新しい静的ゲート `env-branch-contract`（`tests/env-branch-contract/verify.sh`）を追加した。OS 名・MSYS 名・bash 版・coproc による環境分岐（OSTYPE / MSYSTEM / BASH_VERSINFO / BASH_VERSION の参照、uname の -s・-m・-o・-a・-p・-i と長オプション、コマンド位置の素の uname、coproc）を新しく書いてよいのは能力層（パス判定・WSL 案内・読み取り境界の lib と、部分 skip プロファイルの読み手）とセキュリティ境界の lib だけとし、それ以外のファイルへ足した分岐を既定の高速モードで赤にする。コメントと単一引用符の中は数えず、二重引用符の中はパラメータ展開とコマンド置換だけを数え、能力層の関数へ素の値を渡すだけの呼び出しは数えない。既存の分岐は縮める方向にしか動かさない基線 `tests/env-branch-contract/baseline.tsv` で受け、増えた・実在しない・減ったのに未更新のどれも赤にする。基線は `--print-baseline` で今の tree から区分コメントを保ったまま取り直せ、件数が増えたパスがあると `--allow-growth` を付けない限り出さずに止まる。走査根が git でない・tracked 一覧や shell ソースが空・読めないファイル・許可集合や基線の欠落は「違反なし」ではなく検査不成立として赤にする。

### 変更

- bash 4 以上でだけ成立していた検査を、macOS 標準の `/bin/bash`（3.2）でも成立する形へ書き直し、bash 版を理由にする部分 skip を無くした。`retrospective-stop-hook` の壁時計が戻る回の再現は、bash 3.2 が時間切れを EOF と同じ rc 1 で返す差を fixture の `read` の包みで rc 142 へそろえて測る。`skill-drift-check` のサブシェル数は、`BASHPID` の代わりに xtrace の行頭で `sh` の親 PID を読んで数える。Windows ACL の常駐 helper の経路（W6 / W7 と常駐側の W16）は coproc が要るので新しい suite `knowledge-lookup-resident-acl` へ分け、coproc の無い shell では suite ごと skip する。あわせて、bash 4 限定の部分 skip を macOS でだけ許可していた扱い（部分 skip プロファイルの bash 4 限定の行と、macOS 以外を赤にする OS 判定の分岐）は撤回した。
- 開発元リポジトリの週次の全件 run-all を定期実行から手動起動だけにしたのに合わせ、公開同期のゲートは毎回全件（`FF_RUN_ALL_FULL=1`。対を持つ selftest を含む）で回し、週次の健全性判定は公開リポジトリ（https://github.com/feel-flow/ff-dev-toolkit）の `weekly-public-run-all.yml` を見る形へ、`tests/run-all.sh` と `tests/run-all/README.md`、`tests/public-layout/verify.sh`、`tests/mcp-dist-gate/verify.sh`、`scripts/check-merge-freshness.sh` のコメントと説明を書き直した。公開リポジトリの週次は従来どおり定期実行を続ける。
- 公開同期のゲートの契約検査 `tests/sync-sha-contract/`（`verify.sh` / `release-gate-mode-runtime.sh` / `release-runtime.sh`）を新しい挙動へ合わせた。健全性判定の結果によらず全件で 1 回だけ起動し、ゲートの段では判定を呼ばないこと、同じ HEAD の全件の緑の記録だけを再利用し高速モードの記録は再利用しないこと、判定の呼び出しはリリース後の報告の段の 1 回だけで、healthy でなくても同期を止めないことを確かめる。
- 週次の健全性判定の挙動検査 `tests/weekly-health-contract/verify.sh` は、判定対象が公開リポジトリの `weekly-public-run-all.yml` に固定され、`GH_REPO` やカレントの checkout の解決先、別リポジトリを指す origin、同名の環境変数を立てても判定対象が変わらないことを確かめる形へ変えた。判定規則の検査は変えていない。
- 開発元リポジトリ専用の suite `scripts-node-tests`（`tests/scripts-node-tests/verify.sh`）を追加した。開発元の node テスト 3 本を 1 本ずつ `node --test --test-reporter=spec` で回し、node が無い・テストファイルが無い・0 件しか走らない・1 本でも失敗する回を赤にする。公開リポジトリには対象のテストが無いため、公開側の週次の除外名簿（`EXCLUDED_SSOT_SUITES`）に載せた。

### 修正

- macOS 標準の `/bin/bash`（3.2）でリリースの gate 段を回すと、bash 4 以上でしか成立しない検査（`skill-drift-check` のサブシェル数、`knowledge-lookup` の Windows ACL の W6 / W7 / W16）の部分 skip で止まり、Homebrew bash の導入を求めていた。macOS では Bash 4 以上を選び直さず標準の bash 3.2 のままゲートを回す扱いへ戻し、部分 skip プロファイル（`tests/lib/release-skip-profile.tsv`）のこの 4 行を macOS で許可にした。Linux と Windows では従来どおり停止し、bash 4 以上の分岐は週次 CI の Linux で実行される。あわせて、この 2 つの検査は macOS 以外で bash 4 以上の能力が無いと見送りではなく失敗にするようにした（Linux の週次 CI は部分 skip を数えないため、見送りのまま緑になる経路を残さない）。v0.179.0 の項目にある「macOS ではゲートの PATH で Bash 4 以上を選ぶ」はこの変更で改めた。
- `/ace-refine` の候補レポート（`ace-refine-report.ts`）が、いま live の本文から引用・リンクされている知見を Archive 候補に並べ、承認どおりに適用すると使われている知見まで archive へ移っていた問題を直した。統合先を外した残りの候補を git grep で走査し、リポジトリ直下の docs・plugins・scripts ディレクトリと live の PLAYBOOK ファイル群（playbook 配下の archive / _archive ディレクトリを除く追跡ファイル）で、エントリ自身のブロック以外から ID かアンカー（`#ace-…`）で言及されている候補を、新しい節「Archive 候補から除外（live から参照あり、N 件）」へ参照元のパスと行番号付きで移す。ID の定義行（行頭の見出しとアンカー）・PLAYBOOK の索引行・`## Changelog`（`## 変更履歴`）節・CHANGELOG.md という名前のファイル・旧形式エントリの allowlist の記載は参照に数えない。Changelog 節は、フェンスと HTML コメントの中の見出しを除いて判定し、閉じていないフェンスか HTML コメントがある Markdown ではそのファイルの Changelog 節の除外をやめて全部数える。走査が読めないとき（git の失敗・stderr への出力・本文を読めない）と、live のエントリ見出しのうち走査で見えなかったものが 1 件でもあるとき（カテゴリファイルが git で追跡されていない等）は、「参照なし」へ倒さず終了コード 1 でレポートを出さない。Markdown の本文は読取り境界を通して読むので、レポートはリポジトリの中から実行する。走査の実装は新しい `ace-live-references.ts` にあり、ACE のスクリプト一式を導入済みのプロジェクトは同ファイルも配置する。
- 静的ゲート `env-branch-contract`（`tests/env-branch-contract/verify.sh`）が、能力層の関数へ素の OSTYPE を渡す呼び出しを数えないときに前後の区切り（`;` など）まで伏せていたため、同じ行で呼び出しの直後・直前に書いたコマンド位置の素の uname（`ff_host_is_msys "${OSTYPE:-}"; uname | grep -q Darwin` など）を見逃していた。伏せるのを関数名から展開の閉じまでに狭め、後続・先行の分岐を数えるようにした。
- 同じゲートの「読めない tracked shell は検査不成立」の検査が、`chmod 000` の後もファイルを読める Windows の Git Bash では正しい tree でも赤になっていた。ファイルが読めたままで、かつ MSYS / Cygwin のときだけ字下げした部分 skip にし、Linux / macOS では従来どおり実行する。

### ドキュメント

- ff-dev-toolkit が動作を約束する環境を 3 つに固定した: macOS 標準の `/bin/bash`（3.2。Homebrew bash を前提にしない）、Linux の bash 5（WSL を含む）、Windows の Git Bash（MSYS）。必須ツールは bash 3.2 以上・git・POSIX ユーティリティ（GNU / BSD のどちらでもよい）・perl・jq で、hook 全般は jq を前提にする（jq が無いと hook が無音で無効化される現状を名指しして止める形は今後の版で行う）。検査はこの 3 環境のすべてで成立する形に書き、シェルの版だけを理由にする部分 skip は設けない。v0.179.0 の項目にある「macOS ではゲートの PATH で Bash 4 以上を選ぶ」はこの方針で撤回し、macOS のゲートは標準の bash 3.2 のまま回す。

## [0.179.0] - 2026-11-08

### 追加

- レビュー時に説明文を明示しなかった場合、PR が参照する Issue の受け入れ条件と完了条件を各観点へ自動で渡します。gh とホスト取得ファイルに対応し、取得不足は理由を表示して続行します。明示した説明文が優先され、空文字の指定も自動取得をしません。再開時は最初の入力を保持し、長い本文は引数ではなく説明ファイルで渡します。python3 が無い、またはスナップショットを読めないときは、同じ HEAD の再利用を除き理由を出して AC なしで継続します。AC なしで継続した回は再開の入力記録へ review-ac=unavailable と残し、同じ HEAD の再開も AC なしで揃えるので、python3 の無いホストでも委譲の結果を --resume で取り込めます。AC を取得した回の再利用中に読めないときは、元の入力を失わないよう拒否します。
- `/close-issue` のマージ前検査（`finish.sh precheck`）が、専用セキュリティゲートの記録を確かめるようになった。PR の変更ファイルを `review-route.sh` と同じ判定（プロジェクト設定 `review.security_*` を含む）で分類し、セキュリティに関わる変更（判定できない回・変更 0 件を含む）なのに PR 本文に記録行が無ければ `PRECHECK=blocked` で止める。記録行として認めるのは、行頭の「専用セキュリティゲート」の後にコロンが続き、値の頭（最初の括弧の前）が「実施」「未確認」「未対応」で終わる行（例: 「専用セキュリティゲート: /security-review 実施（指摘 0 件）」「専用セキュリティゲート: 未確認（理由）」）。「対象外」「未実施」「を実施する」、報告行を貼っただけの「… を実行する（…）」、地の文やインラインコードの中の記入例、フェンスと HTML コメントの中の行は数えない。変更ファイルの一覧が API の上限（100 件）に届いた回は git の差分で読み直し、読み直せない回は `git fetch` での取り込みを案内する。出力に `SECURITY_SENSITIVE=` / `SECURITY_EVIDENCE=` / `SECURITY_UNKNOWN_REASON=` / `SECURITY_RECORD_GATE=not-required|off|recorded|missing` / `SECURITY_RECORD=` を足した。止まったら主担当の専用セキュリティゲートの結果を本文に書くか、実行できない回・誤検知と判断した回は「専用セキュリティゲート: 未確認（理由）」を書く。専用ゲートを使わない導入先は `.claude/agent-config.yaml` に `review.security_review: "off"` を設定する（読むには yq が要る。無い環境では環境変数 `MULTI_AGENT_SECURITY_REVIEW=off`）。
- 知見（ACE Playbook と観測台帳）の反映を「マージごと」（既定・挙動は従来どおり）と「まとめて」から選べるようにした。`docs/08-knowledge/knowledge-delivery.conf` に `mode=batch` をコミットすると、`/ace-curate` と `/retrospective` は知見専用ブランチ（既定 `knowledge/staging`）へ書き、base は進めない。照合・`Count`・OBS の採番は未反映の知見を含むツリーで行うので、並行セッションでも二重計上や番号の衝突は起きない
- `finish.sh knowledge-commit target` を追加した（書き込み先を決めて起点へ移る。`probe` もまとめるモードでは先に同じ処理を行う）。`finish.sh knowledge-commit flush` は未反映の知見を merge commit 1 つで base へ反映する（`--pr` は使い捨てのブランチから PR、`--dry-run` は件数と変更するパスの確認）。merge commit は `git merge-tree --write-tree` と `git commit-tree` で作業ツリーに触れずに作るので、検査より前に checkout も hook の実行も起きない（git 2.38 以上が要る）。どちらも LLM の API キーや CI 専用の認証情報には依存しない
- 知見専用ブランチに載せてよいのは知見の置き場（`docs/08-knowledge/` と、その version claim）の変更だけにした。それ以外の変更（置き場の中のシンボリックリンクと、反映の設定ファイル自身を含む）があると `target` / `push` / `flush` は checkout も merge もせずに止まる。検査は合わせたツリーそのものに対して行う。起点へ移った後は、push の成功時と追記 0 件の push で元のブランチ（detached から始めた回は元のコミット）へ戻る
- まとめるモードでは、未反映の件数と最古の経過日数を `target` / `probe` / `push` の出力に出し、最古が `warn_after_days`（既定 7 日）に達したら警告する。base への知見の直接 push と知見 PR は止める。`.version-claims` の claim は起点を決めた時点の base を基準に作って検証する（`check-version-claims.sh --base-commit`）
- `/knowledge-lookup` は、まとめるモードのとき未反映の知見も「未反映」（TSV の status は `unreflected`）として返す。staging 側で変わり、まだ base に無いエントリだけを返し（共通の祖先が複数でも、base の先端に同じ本文があれば数えない）、staging か base の追跡 ref が古い・`--offline` のときは、RECORD 行にその旨を書く
- docs-template の ace-cycle.md に、反映の時期の選び方・切り替え方・導入先で外れる点の書き方を追加した

### 変更

- レビュー証跡の検証と継続は、記録した base のコミットが現在の base の祖先で、記録した HEAD に対する差分ハッシュが同じとき、証跡を取り直さずに受け入れます。受け入れ理由は標準エラーへ base advanced, diff unchanged とだけ出し、標準出力の観点一覧と既存の receipt と report は書き換えません。祖先でない移動、オブジェクトの欠落、差分ハッシュが変わる前進は拒否します。レビュー完了時の同一 subject 検査は従来どおりです。
- 先行証跡または継続証跡があるレビューが失敗したとき、再実行案内は --resume を付けたコマンドを出さず、同じ出力先で失敗した観点が別の CLI で終わるコマンドを出します。cross-model と distributed は失敗した CLI を --exclude-cli に指定した元のコマンドです。その CLI を名指ししている --cli と、--exclude-cli と併用できない --route full / fast は案内から外します。pair で主が失敗したときと、副が失敗して総合観点が残るときは、主を --exclude-cli で外さず、MULTI_AGENT_REVIEW_MAIN で別の主をこの実行だけ案内します。副の総合観点は MULTI_AGENT_REVIEW_SUB を空にし、--perspective comprehensive-review でその主へ移します。--set-reviewers は保存して終わるので案内コマンドには入れません。案内に出す MULTI_AGENT_REVIEW_MAIN と MULTI_AGENT_REVIEW_SUB は公開面の契約へ移します。--cli と --exclude-cli の同時指定そのものは拒否したままです。pair の主を --exclude-cli で外す拒否も残します。先行・継続証跡が無い通常の失敗は、これまでどおり --resume を案内します。自動取得した受け入れ条件の本文は失敗案内の --description へ展開せず、再実行は取得をやり直します。明示した説明文だけを案内に残します。キーワード一覧が空または形式外のときも理由を出して AC なしで継続します。取得失敗の診断には取得先の先頭 1 行を添えます。差分ハッシュが変わる resume の拒否でも記録した base の識別子と remote-tracking ref を書き換えない手順を出し、綴りを保てという行は差分が同じ拒否だけにします。失敗した CLI は代替主の候補から外し、フィルタ無しの pair は総合観点だけに縮めません。distributed で --cli を付けた実行は、残った --cli が失敗 CLI の担当観点をプランから落とすため、案内は --cli を全部外し、その実行の観点を --perspective で残してから --exclude-cli を足します。CLI 1 つと観点を明示した distributed は、--cli を外すと担当表に無い観点が消えるため、失敗した CLI の --cli を代替 CLI の --cli へ置き換えます。--mode を省いて --cli だけで distributed になった実行は、案内へ --mode distributed を固定します。案内は新しい起動なので、元の実行が起動時だけの環境変数から得た入力も解決済みの値で固定します。base（MULTI_AGENT_BASE_BRANCH を含む）は --base または --staged、明示した設定ファイル（MULTI_AGENT_CONFIG を含む）は --config、pair の主と副（MULTI_AGENT_REVIEW_MAIN / MULTI_AGENT_REVIEW_SUB を含む）は環境変数の前置で出します。照合も計画の担当も変えない入力（timeout・モデル等）は固定しません。主を差し替える案内に足す観点は、その実行が実際に組んだ観点です（主と副が同じ pair は総合観点を足しません）。値を取るオプションの値は、オプション名に見えても値として残します。--route full / fast は --wrapper-route からも外し、--invocation-display は除外の案内でも主の差し替え案内でも常に外します（残すと委譲のハンドオフが元のコマンドを再実行させ、失敗した CLI へ戻ります）。自動取得の失敗案内は取得元の index も残します。診断行の不正な文字ではレビューを止めません。
- ホスト委譲の --resume は、記録した base のコミットが現在の base の祖先で固定差分のハッシュが同じとき、base のコミット識別子だけが進んだ状態でも同じ世代の委譲結果を採用します。記録した --base の綴りをコミット識別子へ変えた再開も、同じ条件なら base-ref の不一致としては拒否しません。差分ハッシュが変わる、祖先でない、オブジェクトが無い場合は拒否し、記録した base の識別子と、refs/remotes/origin/develop を書き換えない手順を出します。
- PR を作る前に Issue の `- [ ] post-merge:` 行を読み、マージ後の項目が残る Issue は最初から `Refs #N` と `fix(#N):` の形の件名で作るようにした。`/create-issue` と `/refine-issue` がその行を残し、Git Workflow の Refs 運用の件名規定は「`#N` を書かない」から「closing keyword と `#N` を隣接させない」へ改めた（[公開 Issue](https://github.com/feel-flow/ff-dev-toolkit/issues/158)）。
- `knowledge-lookup.sh` の store 解決処理を `scripts/lib/knowledge-lookup-store.sh` へ分け、大きかった検査 suite（`run-all`・`merge-cleanup`・`review-evidence`）を機能別のファイルへ分けました。CLI の引数・出力・終了コードは変わりません。

### 修正

- リリースゲートの部分スキップを Windows・macOS・Linux 別の共通表で扱い、PR の検査で未分類の理由を検出する。macOS ではゲートの PATH で Bash 4 以上を選ぶ。一時領域の拒否テストは、ホストの固定ディレクトリへの書き込み権限を必要としない。
- Claude Code のリテラル書き込みガードは、Bash の版によって値が変わるコマンド末尾の二重バックスラッシュを停止する。
- 知見の記録口 `plugins/ff-dev-toolkit/scripts/knowledge-commit.sh` の `commit` が、全件ゲートで markdownlint を回すリポジトリ（markdownlint suite とルートの設定を持つ本ツールキットのソースリポジトリ）では、記録した Markdown を全件ゲートと同じ設定・同じ実行ファイルで commit の前に検査するようにした。違反はファイル・行・規則を名指して exit 1、markdownlint を実行できない回は未検査として復帰手段を名指して exit 2 で止まり、どちらも commit せず保留記録を残す。PR を経ずに統合ブランチへ直接送る知見の記録が、書式違反のまま次の全件ゲートを赤にすることがなくなる。設定と実行ファイルの置き場は新しい `plugins/ff-dev-toolkit/scripts/lib/markdownlint-functions.sh` が定義し、全件ゲートの markdownlint suite も同じ定義を使う。導入先と、suite だけを受け取る公開リポジトリでは検査せず、振る舞いも出力も変わらない。
- 終了コード誤読ガード（`guard-exit-code.sh`）が、背景実行のゲート起動で 1 行目が変数の代入（`SP=/tmp/x` / `FF_DEV_TOOLKIT_ROOT="/path"`）や `cd /path`・`cd /path || exit 2`、heredoc でスクリプトを書く行になっている本文を、末尾で `rc=$?; …; exit $rc` まで終了コードを伝播していても、その前置きの行を名指して止めていた誤検知を直した。背景実行では代入だけの行と `cd` / `pushd` / `popd` / `export` / `exit` / `return` を起動に数えず、heredoc でスクリプトを書く `cat` / `tee` と `mkdir` / `chmod` / `touch` / `cp` / `mv` / `ln` / `rm` の準備の行の終了コードだけを次の行の起動に引き継がせる。`exit $rc` を欠いた本文は従来どおり止め、検出した形としてゲートの起動行を示す。検査や全件ゲート（`run-all.sh` と導入先の宣言）など準備でないコマンドの終了コードを後続の行が上書きする形と、コマンド置換の代入（`result=$(npm test)`）の終了コードを落とす形も従来どおり止める。
- 終了コードの誤読を止める PreToolUse ガードが、`run_in_background` の呼び出しで `out=$(bash scripts/check.sh) rc=$?` のように代入を並べた 1 文を「準備の代入」とみなして起動から外し、続く `echo "EXIT=$rc"` で終える本文を素通しにしていた。検査が失敗してもプロセスは終了コード 0 で終わり、背景の完了通知が緑と断定していた。判定の正本 `plugins/ff-dev-toolkit/tests/lib/exit-code-guard.sh` で、代入のコマンド置換を、前置きとして剥がす前の区間全体で探すようにした。この 1 文の rc を `exit $rc` まで伝播させる本文は従来どおり止めない。

### ドキュメント

- レビュー収束の手順は、2 巡目を 1 巡目と同じ --base と出力先のクロスモデル 1 本とし、fix の範囲を --description に書きます。別の --base は系列ガードが別の branch、base、scope として止める旨を、手順と打ち切りメッセージへ追記しました。打ち切りの既存文言（unfiltered full review と --fresh）は残しています。

## [0.178.1] - 2026-11-07

### 修正

- リリースゲートが見る部分 skip は、字下げした `  ○ skip:` だけを検査が許す。列 0 の部分 skip、識別子付きの丸印、成功行に紛れた見送りは赤になる。子プロセスの出力を捕捉して末尾 1 行だけを出す検査は、子の skip 行を親の出力へ中継する。一時領域を作れないホストは、リリースの環境確認で suite の前に止まる。
- 全件ゲート `tests/run-all.sh` に記録先の指定 `FF_GATE_RECORD_FILE` や記録を止める指定 `FF_GATE_RECORD=0` を渡しても、各 suite へは継承しないようにした。どちらの値もランナー自身の最終記録だけに効き、suite は逐次・並列のどちらの経路でも各自の既定の記録先を使う。別 checkout の fixture が親の指定先へ記録を書いたり、suite の中で回すランナーの記録が止まったりして、検査が偽の赤になることがなくなる。suite が内部で明示した指定は従来どおり効く。
- リリースのオーケストレータの振る舞いを検査する suite（`plugins/ff-dev-toolkit/tests/sync-sha-contract/release-runtime.sh`）で、別 clone から release Issue を更新するケースが、git が作者情報を推測できない環境（WSL・Windows の Git Bash など）でだけ失敗していた。その clone に作者情報を持たせた。あわせて、検査の git に作者情報を推測させない設定（user.useConfigOnly）を入れ、環境変数で渡された作者も外して、作者情報の抜けが実行環境に左右されず赤になるようにした

## [0.178.0] - 2026-11-06

### 追加

- Playbook に `ace_index_mode: omit` を設定すると、ACE 知見をカテゴリ本文から検索し、新規知見の索引追記を省略できます。

### 変更

- 部分実行の記録に、差分を覆う基準のコミットを印として残せるようにした。印が現在の PR の base と一致するとき、マージ前の照合は全件ゲートの再実行を要求しない（リリース前と契約面の変更は除く）。印が無い、または base が違う記録は、checks の裏付けが無いとき従来どおり再実行を要求する。
- 環境の都合で未確認のまま終わったゲートを記録できるようにした。記録のコミットが PR の先端と一致するときは、未確認のステップを名指しし、再実行ではなく環境を直すか PR 本文へ記録して判断するよう案内する。先端が違えば従来どおり不一致として止める。
- 全件ゲートの自己検査は、別の全件ゲートが動いているとき、またはプロセス一覧を取得できないときに、検査を始めず実行できなかったとして終わる。
- リリースの検査を準備時点のコミットに固定し、その後にマージされた変更を次の版へ回せるようにしました。

### 修正

- 索引を省いた Playbook で、閉じていないコードフェンスや壊れたカテゴリパスを空の Playbook と誤判定せず、アーカイブからは知見 ID で本文を探せるようにします。
- literal-write ガードが、Bash ツールのコマンド行の引数（ヒアドキュメントの本文の外）に書いた二重バックスラッシュも止めるようにした。Claude Code の Bash ツールは `\\` を bash へ渡す前に `\` へ縮めるので、単一引用符の中・引用の外、二重引用符の中で次が `$` / バッククォート / `"` / `\` / 改行の形、`$'…'` の中で次がエスケープ文字の形では、grep のパターン・printf の書式・case の照合などの値が黙って変わっていた。`"D:\\data"` のように縮んでも同じ値になる形は止めない。Claude Code 以外のホストでは止めず、判定の候補にも数えない。停止文は、コマンドを Write ツールでスクリプトファイルに書いて bash で実行する形と、grep のパターンをファイルに書いて `grep -f` で渡す形を案内する

### ドキュメント

- `/close-issue` の手順 5b に、「AC が実装より古い」と手順 4 のスコープ変更で AC の文言を直す回の送り方を書いた。チェックと工数を本文差分の判定器に通して 1 回目に送り、文言の更新はその後の 2 回目に、変わった行が例外の AC 行だけで、残る行のチェックボックスの状態が変わっていないことを差分で確かめてから送る（スコープ変更では AC 行の削除・追加も含む）。2 回目を送る前に、更新した AC と理由を完了報告の下書きへ 1 行で書く。これまでは両方を 1 回の送信にまとめると判定器が止め、送り直しの往復が起きていた
- `/create-issue` の工数見積もりの手順に、bundle の子のレビュー対応分の決め方を書いた。束ねた PR のレビュー対応は、見込む巡回数と 1 巡あたりの指摘の修正量から束ね全体で 1 回分として見積もり、子の実装の比で配る。1 本の PR を前提にした倍率を子ごとに掛けて足さない。子 3 件の例で、配った合計が 1 回分と一致することを数値で示した。これまでは決め方が書かれておらず、導入先では子ごとに倍率を積んで見積もりが大きく外れていた
- `/create-issue` の工数見積もりの手順に、既存の判定に乗る静的検出器・ゲートの積み方を足した。引用・heredoc・コメントの扱いを既存の字句解析・判定ヘルパに任せられるものと、起票時に対象の母集団を実測して対象形を絞れるものは、新設の倍率（偽陽性潰し分を実装分の 1.0〜1.5 倍・回避形 2 巡）を当てない。偽陽性潰し分は母集団の再走査と標本の読み取りの実数で、レビュー対応分は 1 巡分として実装分の 1/3〜1/2 で積む。既存の検出器に状態を足す拡張と、判定を新しい入力経路へ広げる拡張は、新設と同じ行で積む。これまでは新設と同じ倍率で積み、実測 3 件がすべて過大側（乖離率 0.17〜0.42）に外れていた

## [0.177.0] - 2026-11-06

### 破壊的変更

- レビュー走行中ガード（hooks/guard-review-in-flight.sh）の PreToolUse matcher が、Edit、Write、MultiEdit、NotebookEdit、Bash、Agent、Task に TaskStop を加えた形へ変わった。発火イベントは PreToolUse のまま。
- 導入先は設定を書き替えなくてよい。同じ hook が以前のツールを受け、TaskStop は task_id が一致するレーンを閉じるだけで呼び出しを止めない。古い matcher のままでは TaskStop でレーンが閉じないので、この版の hook を使う。

### 追加

- finish.sh precheck に、Closes のままマージ後の工程が残る Issue を止める判定を足した。`FF_POST_MERGE_TERMS`（語）と `FF_POST_MERGE_PATHS`（パス）を両方設定した導入先で、設定したパスを含む PR の Closes 対象の本文と完了報告に語の行があると止まる。Refs へ変えるか、`--ack-post-merge` と `--ack-post-merge-reason` で理由を残して進む。両方未設定の導入先は挙動が変わらない

### 変更

- 着手前の知見参照を実装語と作業クラス語の別検索にし、fixture・静的検査・hook 経路など新しい作業を始める前にも引き直す手順を追加した。知見の記録へ移る前と、同じセッションで別の Issue へ入る前も引き直す。検索語と結果を判断ログへ対応付け、振り返りで知見の適用と見落としを点検する。既存の検索出力形式は維持する。
- multi-review のレビュー diff は削除ファイルの中身を省き、削除したパスと変更行は残します。Codex の入力が 1048576 文字を超えるときは CLI を起動せず、プロンプトが長すぎる旨と、別の基点か変更の分割を案内します。バイト数がその上限以下のときは文字数計測に python3 を使いません。
- Claude をホストにしているとき、claude-code レーンが認証拒否または利用枠切れで落ちると、個別の再実行より先にホスト委譲の手順を案内します。認証拒否の文言を失敗分類に加え、同じ CLI の残りの観点は起動しません。
- finish.sh precheck は、Closes 対象の Issue 本文にある未チェックの `- [ ]` で止まり、Refs 対象は見ない。例外は `--ack-unchecked` で、未チェック行は出力に残る
- `FF_MERGE_DELETE_SEPARATE=1` のとき、マージコマンドは `gh pr merge` だけで、ブランチ削除とフック回避の代入を付けない
- `FF_DELETE_PUSH_SKIP_HOOKS=0` のとき、削除 push は consumer の git hook を起動する。未設定時はコードを運ばない削除なので hook を起動しない
- finish.sh cleanup は委譲先の全文を作業ツリーの外へ残し、成功時の標準出力には要約と `CLEANUP_RC` と `CLEANUP_LOG` を出す。終了コードが 0 でない回、要約が前の警告を参照する回、`--verbose` は全文も出す。HOME も状態ディレクトリも無いときは、ログを TMPDIR（無ければ /tmp）の ff-dev-toolkit へ置く
- ブランチ名の Issue に工数ブロックが無いときの注意（`hooks/warn-missing-ff-effort.sh`）に、`effort_ai_planned` は create-issue の見積もりの目安表に従って最小 1.0h とする旨を足した。bundle では最小値を親・子それぞれではなく束ね全体に当てることも添えた。着手後に追記した予定値が最小値を下回り、予定どおり終わっても見積もりの外れとして記録されるのを防ぐ
- cwd ガード（`guard-background-cwd.sh`）が出していた止めない警告（`systemMessage` の数行）を廃止した。対象は、linked worktree のあるリポジトリで絶対パスの `cd` で始まらない Bash を実行したときの警告と、モノレポ（root 直下の `packages/`、または子ディレクトリの `package.json` 2 つ以上）で `run_in_background` 付きの Bash を実行したときの警告（linked worktree の無いリポジトリを含む）。この警告は利用者の画面にだけ表示されてエージェントには届かず、worktree を常用する環境では画面を埋めていた。`hookSpecificOutput.additionalContext` へ移す形も、Claude Code の CLI と Remote Control の画面に表示されるため採らなかった。
- linked worktree のあるリポジトリで、先頭が相対パスの `cd` で始まる Bash を止める動作（再実行可能な deny）は変わらない。止めたときの案内の最後の 1 文は、意図どおりのツリーで走らせたい場合の通し方を、環境変数の前置（hook はコマンドの前置を読まないので効かない）ではなく repo root から始まる絶対パスの `cd` として示す形へ改めた。`cd` の直後が空白・タブ以外の空白文字（改ページ・全角空白など。シェルはその語を `cd` と読まない）の呼び出しは止めない。
- 相対パスの `cd` で始まらない呼び出しでは git を起動せずに終えるので、Bash 呼び出しごとの hook の負荷も下がる。
- 警告を止めるために `FF_DEV_TOOLKIT_SKIP_BACKGROUND_CWD_GUARD=1` を設定していた場合は、この版へ更新したあと外すと、相対パスの `cd` を止める動作が戻る。
- zsh ホストの Bash ガード（`guard-zsh-glob.sh`）が止めずに出す通知を、種類ごとに同じセッション・同じエージェントで最初の 1 回だけにした。対象は、未引用の変数の警告（実行前の `systemMessage` と実行後の `additionalContext`）、未引用の語を引用する書き換えの通知、権限モードが `bypassPermissions` のときに `setopt SH_WORD_SPLIT; ` を前置した通知。集約入口の「全ガードの再検査を通過した入力書き換えを採用しました」の 1 行は、ガードが書き換えの通知を付けた回だけ添える。これまでは、未引用の `$VAR` を含む Bash を実行するたびに、Claude Code の CLI と Remote Control の画面へ同じ行が出ていた。
- 止める判定（deny）と、書き換えそのもの（引用・前置したコマンド）は毎回同じ。判定不能・helper 不在の通知も、壊れていることを隠さないよう毎回出す。通知を載せた結果が deny になった回（別のガードが止めた回を含む）と、集約入口が結果を出せなかった回は、出し済みに数えない。
- 出した記録は `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/notices/` の下に、セッション ID とエージェント（サブエージェントは hook 入力の agent_id、親は main）ごとのディレクトリとして置く。hook 入力に `session_id` が無い、または記録を作れない環境では、従来どおり毎回出す。
- 専用の docs 検証の検査（`plugins/ff-dev-toolkit/tests/validate-docs/verify.sh`）が走査のエラー出力を fixture の中へ一時ファイルとして書いていたため、全件ゲートで並走する別の検査が消えかけのファイルを拾って失敗することがあった。一時ファイルを作業ツリーの外へ置くようにした。

### 修正

- npm だけの導入先では、lockfile も packageManager も無い pnpm と yarn を ACE の runner 探索で起動しない。証拠がある pnpm は従来どおり依存確認を止めたまま解決する。git root を確認できないときは cwd の証拠だけを見る。packageManager は最初の文字列値だけを読み、オブジェクトは読み飛ばす。
- レビュー走行中の書き込み走査が、引用符の途中でつながったパスをシェルと同じく展開するようになった。trap と eval のコマンド文字列は展開してから走査する。cat と tee が同じコマンドの heredoc を 1 つだけ標準出力のリダイレクト先へ書き、その heredoc が標準入力の最後であるとき、そのスクリプトはまだファイルが無くても本文を走査する。プラグインルート配下で読めるスクリプトも本文を走査し、作業ツリーの外と読み取り専用は通し、作業ツリー内への書き込みは止める。Python の str.replace は書き込みとみなさない。Path のリテラルに対する replace は移動元と移動先を書き込みとみなす。Python の単純代入は、その書き込みより前のものだけを書き込み先に使う。式、連結、for、with で束縛し直した名前は、それまでのパスを使わない。
- TaskStop は task_id がレーンの agent_id または起動時の tool_use_id と一致するレーンだけを閉じる。一致しないレーンは残る。停止の案内は、残ったレーンの意味と、外側のシェルを止めても子プロセスは残ることを書く。
- 複数の知見を 1 件の knowledge コミットへ畳むとき、件名が commitlint の header 上限を超える場合は先頭の ID と残り件数に短縮し、全 ID は本文へ残す。上限内の件名は ID を並べたままにする。
- 終了コード誤読ガード（`guard-exit-code.sh`）と同梱の静的検出器が、`&&` の左辺が `tail` / `tee` で終わるパイプラインを止めていなかった。`check --strict | tail -4 && push` は tail の終了コードで短絡するので、検査が失敗しても push へ進む。新しいタグ `pipe-and-chain` で実行前に止め、検出した実コマンドへ `set -o pipefail; ` を前置した書き換え案を出す（同じ行に `head` などの途中で読むのをやめる段があるときは、ファイルへ受けて終了コードを保つ形を出す）。`|&` の綴りも同じく止める。同じ入力・スクリプト・フェンスの中で先に `set -o pipefail` を宣言した形と、パイプの無い `&&` は従来どおり通す。`head` / `cat` / `wc` などで終わる読むだけの確認、`||`、grep / jq の終端は対象外
- CHANGELOG 断片の検査（`plugins/ff-dev-toolkit/tests/changelog-fragments/verify.sh`）が共有 CHANGELOG の直接編集を見分ける判定を `plugins/ff-dev-toolkit/tests/lib/shared-changelog-judge.sh` へ切り出し、判定表（base と同じ・version を上げた準備・比較リンクの footer 追従だけを許し、version 据え置きの本文編集は直接編集とする）を一時リポジトリで固定した。判定表は変えていないが、作業ツリーの version を読めない回を「版が違う」と読んで許してしまう抜けを塞いだ。リリース手順の模擬検査（`plugins/ff-dev-toolkit/tests/sync-sha-contract/release-runtime.sh`）は、常に通る代用品ではなくこの判定を呼ぶようになり、版を準備した後・タグを打つ前に変更記録の断片が後から届いた回が、準備済みの版をタグの無い中間版として残して新しい版として準備され、判定を通ることと、中間版を挟んだ後にさらに届いた回も準備できて Release の本文と件名に中間版が版ごとに載ることを確かめる
- リリース手順の模擬検査（`plugins/ff-dev-toolkit/tests/sync-sha-contract/release-runtime.sh`）が、承認した後に develop へ入った変更を、版番号が承認時と同じでも公開しないことを確かめるようになった。別の clone から承認後の変更が届く回・変更記録の断片だけが届く回・件名だけリリースコミットを名乗る他人のコミットが届く回・件名に加えて変えたファイルも準備の形に収まる他人のコミット（plugin.json の説明だけを変えるもの）が届く回・リリース機構だけが変わる回・承認後の前進で止まった後に承認の引数無しで再実行する回は止まり、本実行自身のリリースコミットを含む再実行と、公開対象に触れない前進は完了することを固定した
- 配布文書が実在しない `scripts/review-level.sh` をレビュー深度の判定器として案内していたのを、実際にレーン数を決める `review-route.sh` へ直した。文書の手順どおりに実行しても動かない状態を解消した。
- `/spec-driven` の軽量モードへ入る条件を「`.md` のみ」から「`.md` のみで、決定木の契約 path を含まない」へ狭めた。`SKILL.md` や入口の文書の 1 行修正が軽量モードへ入らなくなる。
- 決定木の契約 path に hook のシェルスクリプト・CI 定義・依存の宣言とロックファイルを足した。10 行以下でも `fast` にならない。
- `finish.sh precheck` の変更クラス（`docs-only` / `small` / `other`）を決定木の判定から導くようにした。契約面の `.md` を `docs-only` と記録していた食い違いが消える。
- bundle の子のようにブランチと別番号の Issue で、経過時間などの実測が `(unmeasured)` として未計測の KPI に混ざっていたのを直した。`EFFORT_N_measured_on` を出し、`/close-issue` は `effort_measured_on` を書く。
- ブランチ名から Issue 番号を読む規則を `scripts/lib/branch-issue.sh` へまとめ、ホストが作る `codex/123-x`・`claude/issue-123-x`・`grok/123-x` も読むようにした。`feature/123-x` のように `#` だけが欠けた名前は、作成時に正しい形を案内する。
- 配布テンプレートのブランチ名の例を `#` 付きの形へ揃えた。
- 指示の読み込みバイトの記録に `docs-template/` 配下の `.md` を含めた。

## [0.176.0] - 2026-11-04

### 修正

- リリース手順の模擬検査（`plugins/ff-dev-toolkit/tests/sync-sha-contract/release-runtime.sh`）が、タグを打つ前の準備済み版へ後から届いた変更記録の再集約（版幅が変わらなければ同じ版節へ畳み、上がれば準備し直す）と、Release の後で止まった実行の再開で承認していない新しい版へ進まないことを確かめるようになった。模擬の要否判定も、版を上げた後に未消費の断片が残る状態を準備未完了として扱う実物の判定に揃えた
- `/ace-curate` が保護判定（`finish.sh knowledge-commit probe`）を手順 5 のコミット直前に行っていたため、default branch が保護された導入先では Playbook への最初の編集が default の作業ツリーで始まり、導入先の編集ガードに毎回止められていた。判定を手順 1（Playbook への最初の編集より前）へ移して判定結果を表示し、保護されていれば知見ブランチ、判定できなければ detached HEAD へ移ってから書く。保護されていない default branch での直 push は従来どおり
- 専用セキュリティゲートの検査（`plugins/ff-dev-toolkit/tests/security-review-gate/verify.sh`）のうち、主担当 grok-cli のセッション内レビューが無効なときに Codex Security の diff scan へのフォールバックを判定するケースが、実機の PATH に `codex` があることを前提にしていた。`codex` の無い環境（GitHub Actions の runner など）では 3 ケースが失敗し、security-diff-scan の不在を確かめるケースは `codex` の不在だけで通っていた。検査が `codex` のスタブを PATH の先頭へ置き、スキル不在の理由まで確かめるようにして、実行環境に左右されず同じ判定になるようにした
- Bash の集約 hook の検査（`plugins/ff-dev-toolkit/tests/run-all/bash-hook-batch.sh`）で、時間切れを模す子が CPU を回し続けるループだったため、検査側の打ち切りで集約入口が強制終了されると子が孤児として残り、CPU を使い続けていた。子を CPU を使わない待機に変えたうえで、POSIX では集約入口を専用のプロセスグループで起動して戻る前にグループごと止め、強制終了しても子が残らないことを確かめるケースを足した（killpg の無い Windows の Python ではこのケースを回さず、未検査として skip 行を出す）
- ACE の抽象度レポートの検査（`docs-template/scripts/ace/ace-abstraction-report.test.ts`）のうち、既定の上限（保持 10,000 組）まで統合候補を実際に列挙するケースが、単体では約 0.3 秒で通るのに、全件ゲートの並列実行の下では 5 秒を超えて vitest の既定の時間切れで失敗していた。このケースにだけ 30 秒の上限を付け、上限が効いていることも同じケースで確かめるようにした。あわせて、打ち切りが起きたことだけでなく、その理由（保持件数の上限）と上限値まで確かめるようにした。実装は変えていない

### セキュリティ

- 同梱 MCP の lockfile で、開発用依存の re2js を 2.8.6 から 2.8.7（最初の修正版）へ上げ、GHSA-gg6h-894w-4m9c（lookbehind の照合が二次時間になる）に対応した。markdownlint の最新版も 2.8.6 を固定で要求するため、`package.json` の `overrides` で markdownlint 配下に限って 2.8.7 を指定している。markdownlint が 2.8.7 以上を要求する版を出したら、markdownlint をその版へ上げたうえでこの上書きを削除する。
- MCP SDK の runtime 依存連鎖で、@hono/node-server を 2.0.12 から 2.1.5 へ上げ、GHSA-rmxm-3fg6-px4f（`serveStatic` がパスを二重にデコードし、静的パスのミドルウェアを迂回できる）に対応した（依存元の既存範囲内）。
- どちらも配布用 stdio MCP（`dist/index.js`）には含まれない。clean install 後の再ビルド結果はビルド入力・バイトとも同一（SHA-256 a0965d2f8937c1f00ebb5dea39b1d29739750ab07a1b62d7d3e41241fe6006d7）で、lockfile の audit は 0 件になった。

## [0.175.0] - 2026-11-03

### 追加

- 主担当が grok CLI のときも、セキュリティに関わる変更に専用セキュリティゲートを加える。`review-route.sh` は grok が起動するシェルの `GROK_AGENT` で主担当 `grok-cli` を判定し、サブエージェントが有効なら `REVIEW_SECURITY_GATE=grok-session` を出す。主担当は通常のセルフレビューに加えて、同じセッションの `spawn_subagent` でセキュリティレビューを実行する。headless の `grok -p` には回さない。`GROK_SUBAGENTS` が `0` / `false` / `off` / `no` のときは、PATH の `codex` と Codex Security プラグインの `security-diff-scan` が両方使える回だけ `codex-security` へ回し、無いときは実行せず「未確認（実行できる CLI なし）」と記録する。「指摘なし」には数えない。

### 修正

- `workflow-doctor` の検査 9 が、「〜を追加の必須レビューとして重ねない」という重複レビューの禁止文を、特定 CLI のレビューを常に必須にする旧文言として FAIL にしていた誤検出を直した。禁止の句だけを消して判定し直すので、同じ行の本物の常時必須（「Codex レビューは必須（他の CLI は重ねない）」など）は FAIL のまま残る。
- `setup-multi-agent.sh` は、導入先の `scripts/codex-review.sh` が実行中の toolkit より新しい版の内容なら、シムもサイドカーも書き換えずに非 0 で止め、toolkit の更新と、作業ツリーのシムを変えずに進める `FF_DEV_TOOLKIT_ROOT` の渡し先を案内する。配置先の版は、導入済み toolkit（Codex / Claude の plugin cache・grok の導入実体）のうち template が行末 CR を除いて一致するものの最大版で推定し、一致が無い・実行中の版を読めないときは従来どおり配置する。シムを書き換えたときは追跡ファイルを書き換えたことと単独 PR での同期を告げ、シムの版ずれの失敗文にも同じ注意と `FF_DEV_TOOLKIT_ROOT` の選択肢を足した。

### ドキュメント

- 終了コードガードの入力書き換えの説明は、セミコロンで区切った一意なパイプの並びも対象にします。最初に非 0 になった区間の終了コードで終わり、それより後の区間は実行しません。どの区間も 0 なら 0 で終わります。展開、関数の中、サブシェル、背景起動、一意でない区間は書き換えません。

## [0.174.3] - 2026-11-03

### 修正

- レビュー証跡（`scripts/review-evidence.py`）の `begin` が記録する開始時刻を、読み込んだ prior / parent の終了時刻が 1 秒以内の先にあればそこまで寄せるようにしました。2 回のレビューの間に壁時計が巻き戻る環境（観測した WSL では負荷下で約 0.65 秒戻った）で、正しい順序の証跡を `verify` が `prior review order/subject mismatch` や `partial review has no matching full-review coverage` で拒否していました。1 秒を超えて先の終了時刻は寄せず、`begin` の後に受領書の prior / parent の終了時刻を書き換えた場合とともに、従来どおり `verify` が拒否します。
- Claude Code の計測 PoC（`scripts/measurement/claude-measure.py`）で、1 秒以内の壁時計の巻き戻りや開始記録の書き込みの遅れによって終了 epoch が欠測になる問題を直しました。終了は開始 epoch と同時に読んだ monotonic 時計からの経過で出し、区間が逆転しません。1 秒を超える時計飛びは従来どおり欠測として `interval_missing` に数えます。
- squash merge の closing keyword ガード（`hooks/guard-merge-closing-keyword.sh`）が gh 照会の時間枠を壁時計の経過だけで数えていたため、照会中に壁時計が巻き戻ると枠が 1 秒余分に残り、使い切りの通知が出ないことがありました。時間上限で打ち切った照会はその上限の秒数を必ず経過したものとして数え、壁時計の経過と大きい方で枠を減らします。
- `/multi-review` に PR 番号だけを渡したとき、その番号を未知のオプションとして止めず、`gh pr view` で PR の base ブランチを解決して差分の起点にします。数字以外の未知の引数はこれまでどおりエラーです。

## [0.174.2] - 2026-11-02

### 修正

- Claude Code の Bash ツールの対話シェルが zsh の環境で、`/ace-curate` のコミット手順が `knowledge-read: missing-reader`（rc 2）で止まる問題を直しました。手順の fence が bash 専用の Changelog 判定 lib を source しており、zsh では `BASH_SOURCE` が空になって隣のファイルを探せませんでした。記録パスの列挙（PLAYBOOK・選択した Changelog・`playbook/` 配下の変更と追加・保留候補）と claim の有無の判定を `finish.sh knowledge-commit add --ace-playbook`（値は PLAYBOOK のパス）へ移し、手順は 1 呼び出しになります。スキル本文の bash 系ブロックで同梱 lib を source すると `tests/skill-bash-blocks` が赤になります。
- zsh ホストで未引用の名前付き変数（`$NAME` / `${NAME}`。`for t in $list` の反復・`set -- $t` など）を含む Bash 呼び出しは、Claude Code の権限モードが bypassPermissions のときに限り、先頭へ `setopt SH_WORD_SPLIT; ` を付けた書き換え候補になり、bash と同じ単語分割で実行されるようになりました。ほかの権限モードでは、書き換え後の入力の各文に権限ルールが当たり承認待ち・拒否が増えるので前置せず、従来の警告のままです（判定は権限モードだけを見るので、許可ルールを足しても他のモードでは前置されません）。位置引数（`$1`）だけを含む呼び出し、別のガードの抜け道を先頭に持つ呼び出し、入力書き換えに対応しないホストも前置しません。
- インタプリタ（python / node / perl / ruby）へ引用付き heredoc で渡すプログラムに二重バックスラッシュの escape（`\\n` / `\\0` など）を書いた Bash 呼び出しを、Claude Code 上では literal-write ガードが実行前に止めるようになりました。Claude Code の Bash ツールは 2 本のバックスラッシュを 1 本に解釈するので、書き込む本文に実際の改行・NUL が無音で入っていました。スクリプト引数が `/dev/stdin` の起動と、引数なしの `cat` の heredoc をパイプで受ける起動も見ます。案内は Write / Edit ツールで書いたファイルからの実行です。
- `pwsh` / `powershell` の `-Command` に渡す本文で、二重引用符の文字列（部分式 `$( … )` の中の文字列を含む）の中にバッククォート + エスケープ文字（`` `b `` / `` `n `` / `` `0 `` など）がある Bash 呼び出しを、literal-write ガードが実行前に止めるようになりました。Markdown のインラインコードを含む置換文字列がバックスペースなどに化けて、照合も書き込みも黙って変わっていました。単一引用符の文字列・`@'…'@`・`-File` は止めません。
- パターンはあるのに検索パスの無い `rg`（ripgrep）を、終了コードガードが実行前に止めるようになりました。標準入力が端末でない Bash ツールでは、ripgrep が標準入力を読み続けて timeout まで無言で止まっていました。案内は検索パスの明示（`rg … .`）か、標準入力を `/dev/null` から読ませる指定で、パイプの受け側・標準入力のリダイレクト・`--files`・パターンの無い `rg`・`command -v rg` は止めません。このコマンドに限って通すときは先頭へ `FF_RG_STDIN_ACK=1` を付けます。
- 同梱テスト `knowledge-lookup` の Windows 実機分岐（W9）が、PowerShell 7 の端末から回すと `Get-Acl` を読み込めずに誤って赤になる問題を直しました。テスト自身が ACE を付けるために起動する Windows PowerShell 5.1 からも `PSModulePath` を外します。製品の振る舞いは変わりません。
- `/create-issue` の工数見積もり（`skills/create-issue/references/estimation.md`）で、bundle に束ねるときの「遡及付与しない」を、既存の予定値と effort_basis を書き換えない範囲に限るようにしました。工数ブロックの無い既存 Issue へ着手するときの見積もり追記は、Git Workflow のブランチ作成手順に従います。

## [0.174.1] - 2026-11-01

### 修正

- Windows で PowerShell 7 の端末から Claude Code を起動したとき、既存の `.sh` への Edit / Write が shell 保存時のガードに「判定不能」で止められ、`/knowledge-lookup` と `/ace-curate` が `knowledge-read: read-unverifiable` で止まる問題を直しました。PowerShell 7 が子のプロセスへ渡す `PSModulePath` を、ACL を確かめる Windows PowerShell 5.1 の helper が受け継ぎ、`Get-Acl` を読み込めなくなっていました。helper を起動するときだけ `PSModulePath` を外します。Claude Desktop から起動したセッションと macOS / Linux の振る舞いは変わりません。

## [0.174.0] - 2026-11-01

### 追加

- ブランチ名が Issue 番号を含む作成と改名のあと、その Issue に工数ブロックが無いときだけ注意を返し、コマンドは止めない。git -C で作業先を指定したときは、その作業先の Issue を見る。引用の中はコマンドとして見ない。同じ番号でも作業先が違えばそれぞれ見て、注意に作業先を書く。
- pre-commit-check が、fixture 用 Git リポジトリの初期化ヘルパーを使うテストを追加・変更・削除した staged の shell があるときだけ、その利用箇所の名簿を照合する検査を commit 前に単体で回すようになりました。名簿への載せ忘れが、全件ゲートを 1 周回し終えるまで見つからなかった問題を防ぎます。ヘルパーを使わない shell だけの commit では回らず、遅くなりません。
- 同じ検査の名簿不一致の報告が、名簿へ足す名前と名簿から消す名前だけを分けて出すようになりました。従来は名簿全体を 2 回並べていたので、どれが漏れたかを目で探す必要がありました。

### 変更

- 本番リリースの見積もりは直近の同形リリースを基準にし、本番の前提と全件ゲートの壁時計とマージ後確認を内訳に足し、レビュー対応分は積まない。
- ACE のカテゴリサイズ検査と refine 不変条件の実装を、挙動を変えずに 1200 行以下のモジュールへ分割した。scripts/ace の *.test.ts はファイルサイズ閾値の区分 E として対象外にし、再判断は 4000 行または別契約を検査する 500 行超の塊とする。knowledge-commit の関数は finish の構成ファイルへ移し、入口の振り分けと root guard は残した。

### 修正

- squash merge の前に closing keyword を検査するガードが、先行するディレクトリ変更や未解決の値を含む `gh pr merge` を検査できないとき、警告だけ出して実行を通していた。その形は停止し、先行の変更や未解決の値を含めない単独の `gh pr merge` へ書き直すよう案内する。同じ merge の直前に付けた確認用の環境変数は、これまでどおりその merge だけを通す。説明文、heredoc、コメントの中の同じ綴りは止めない。gh の失敗、時間枠、Perl 不在、queue、遅延 auto merge は理由を知らせて通す。
- Windows の Git Bash で merge-cleanup が worktree を消すとき、gitignore 対象の下（node_modules など）にあるジャンクションを git がたどり、worktree の外の参照先のファイルまで消していた問題を直しました。ignored のリンクだけを先にリンクごと外してから、従来どおり force なしの git worktree remove で消します。参照先は残ります。
- 同じ修正で、pnpm install 済みの worktree が Directory not empty で止まって実体が残る（PARTIAL になる）問題も直りました。macOS と Linux の削除の経路は変わりません。
- Windows では、ignored のリンクを外した後に追跡していないリンク（status.showUntrackedFiles=no の設定で clean の確認に出なかったものなど）が残っている worktree は、git にたどらせないよう削除せずに止め、そのパスを名指しします。リンクを外すか追跡に加えてから再実行してください。
- shell 保存時ガード（guard-shell-save）が、作業ディレクトリの外や Windows の %TEMP% の下（scratchpad など）にある .sh への Edit を「判定不能」で止めていた問題を直しました。読み取り境界が場所を理由に保存前の内容を読めないときは、ファイルを読まずに Edit の断片（old_string → new_string）だけを同じ検出器で検査し、違反が無ければ「縮退検査」の 1 行を残して通します。違反（終了コードの握り潰しなど）は従来どおり止めます。
- 断片の末尾が行継続（行末のバックスラッシュ・パイプ・論理演算子）で終わり論理行が断片の外へ続く Edit と、境界が場所以外の理由（NUL を含む・上限超過・開けない権限・ACL を照合できない等）で拒否した Edit は、従来どおり判定不能として止めます。
- shell 保存時ガードの suite が Windows 以外で出す部分 skip の理由行を、リリースの許容表にある OS 限定の文言へ合わせました。以前の文言のままだと、Mac / Linux で回すリリースの gate 段が未分類の skip として止まっていました。

### ドキュメント

- レビュー巡回の既定は 2 巡の上限のままです。祖先関係にある HEAD の 3 巡目（fix のあとの証跡の取り直しや、前の巡に無かった種類の指摘を探す起動を含む）は、追加上限を宣言して 1 巡ずつ通すまで止まります。上限を外して指摘の解消だけを停止条件にはしません。
- 認可・課金・個人情報・データの整合性に触れる PR では、セルフレビューの後に読み取り専用の検証担当を任意で足せます。主張は起きない形で渡し、ファイルと行および失敗シナリオがある指摘だけを重大として扱います。
- 別モデル同士の一致と、同じモデルの複数観点の一致は確度を上げます。単独レーンの指摘は修正の前に裏取りします。一致しても一次情報の確認は省きません。
- ホスト委譲ではプロンプト本文ではなくファイルのパスだけを渡し、起動時に観点と出力先を結び付ける。戻った最終応答は親が無加工で書く。サブエージェントはファイルを作らない。
- 記録や手順書の主張は、測った対象・回数・機械や、文書に書いたコマンドと実装を一次の根拠と照合します。記録を直した再検証では、その実測値の一覧を担当へ渡します。
- レビュー待ちのあいだは、作業ツリーの外へ修正版を下書きして終端後にコピーするか、別の作業ツリーで次の独立した作業を進められます。書き込み先がリテラルでないパッチは拒否され、迂回は別の作業ツリーだけに使います。
- Git Workflow のコアサイクル要約を、PR を作ったあとにセルフレビューが来る並びに揃えました。Devin の PR 作成前レビューは、共通のセルフレビュー（ステップ6）とは別の、Devin 固有の位置づけです。
- 外部サービスでの実確認と、修正を生みうる最終確認を、全件ゲートより前（遅くとも PR 作成の前）に置く規定を Git Workflow に足しました。マージしないと測れないものだけを post-merge 検証に回し、完了報告にはなぜマージ前に測れないかを書きます。
- 走行中の全件ゲートにレビュー指摘の修正が届いたときは、ゲートが終わるまで編集を下書きのまま保つか、編集の前にゲートを止めます。
- 複数ファイルの Markdown 更新は、全部組み立てて検証してから書く規定をパッチ規律に足しました。終端の無い旧形式エントリの終わりと、frontmatter を本文などの保存後に導出する順序を、ace-curate の更新規則に書きました。
- 決定 Issue は、推奨値付きの選択式で 2 から 4 論点ずつ（既定値が揃えば 1 問）確定する手順を refine-issue に置きました。起票テンプレには各論点の既定値の欄を足しました。
- 決定文やシェルコメントが処理系や CI イメージの版を名指すときは、その変更で測った版だけを書き、名指したまま測っていない版は未実測と書く手順を pre-commit-check に置きました。
- Git Workflow に、版付き文書や契約面に触れる PR の develop 取り込みの時機を追加しました。レビューと全件ゲートの途中では、衝突の解消・必要な変更の取得・版付き文書のコミットのときだけ取り込み、鮮度系の赤だけでは取り込みません。本番の取り込みはレビュー終了後の 1 回に揃えます。あわせて、同じ文書の版番号を develop が先に使ったときの付け直し方を 1 行で示しました。

## [0.173.0] - 2026-10-30

### 追加

- セミコロンで繋いだ一意なパイプの並びを、どれかが非 0 なら非 0 で終わる書き換え候補にする。一意でない区間、関数、サブシェル、背景起動は書き換えず止める。
- 背景実行で、until、while true、while ! が sleep の繰り返しだけで終わる待ちを止め、回数で抜ける繰り返しへ案内する。
- command -v で見つからない timeout / gtimeout を実行前に止め、perl の alarm へ案内する。

### 変更

- `plugin-description-enumeration` と `skill-frontmatter` の検査が、marketplace の `source` が `git-subdir`（別リポジトリの subdirectory から配布する形）のエントリを、本リポジトリに実体を持たない外部配布として扱うようにした。url と path の書式、`plugins/` 配下に同名のディレクトリが残っていないこと、description の文字数は引き続き検査し、スキル名の列挙照合と skills の下限ガードは対象外にする（対象外にしたことは出力に残す）。
- ドライブレター形式の hooks パスでは件名のドライラン結果を出し、作業ツリー内の C:/ 形式のパスはリポジトリ相対の literal pathspec で渡すことを検査で固定した。同じ検査は、他の OS では C:/ を絶対パスにしないことも見る。
- 全件ゲート（`tests/run-all.sh`）の並列実行で、前回の実行で記録した suite 別の経過秒が長い順に起動するようにしました。長い suite が最後に 1 本だけ残って壁時計を引き延ばす形を減らします。実行対象・同時実行数・出力の並びは変わりません。記録は git の common dir に置いて pass した suite の秒数だけを残し、記録に無い suite は先に起動し、記録が無い・崩れている回は登録順へ戻して理由を 1 行出します。
- 全件ゲートが赤で終わったとき、落ちた suite の verify.sh だけを絶対パスで並べた再実行コマンドをサマリーに出すようにしました。全件モードの回は `FF_RUN_ALL_FULL=1` を前置します。名指しの実行は部分実行として記録され、マージ前の合格の証拠には通しの 1 回が別に要ります。

### 修正

- Windows の Git Bash で `/multi-review` が、新しく作った出力先でも「mode 700 にならない」として起動前に必ず止まっていた問題を直した。Windows では出力先の私有を POSIX の mode ではなく ACL で確かめ、新しい出力先は本人・管理者・SYSTEM だけが使える ACL にする。
- Windows で `/merge-cleanup` が、`node_modules` を入れた worktree を 260 文字を超えるパスのせいで消し切れず、登録だけ外して実体を残していた問題を直した。Windows では `git -c core.longpaths=true worktree remove` で消し、要約にその方法を書く。
- Windows の Git Bash で `/knowledge-lookup` の検索に約 70 秒かかっていたのを約 25 秒にした。同じ鎖の検査と `stat` の繰り返しをまとめ、1 バイトずつの読み込みを 1 回のコピーへ替えた。出力は変わらない。読み取り境界は、読む前に鎖全体の所有と ACL を確かめ、読んだ後はパスの同一性と読む前後の metadata を照合する。読んだ後に鎖を検査し直すこと、同じ実行の中で同じファイルを読み直すときに鎖を検査し直すことはやめた（どちらも、読む前の検査で他のユーザーが変えられないと確かめた鎖で、同じユーザーと管理者による差し替えは知識の読み取り境界の保証の範囲外）。
- 背景実行で、名簿に無いコマンドの終了コードを echo で読み、失敗が 0 として報告される形を止めた。前景の同じ形はこれまでどおり通す。
- `/multi-review` の grok-cli レーンが、レビュー中に検証コマンドを実行しようとして headless では承認を求められずに拒否され（`permission required: ... headless run cannot ask for approval`）、型付き判定行の無いまま毎回未完了（INCOMPLETE）になる不具合を直しました。read-only のレーン（review / explore / implement `--inline-output`）では読み取りツール（`read_file` / `grep` / `list_dir`）だけを渡し、シェル・サブエージェント・MCP のメタツールは渡しません。review の検証コマンドはこのレーンでは実行されず `skipped` か `none` として記録され、親担当が裏取りします。引き換えに、headless でも承認なしで動いていた読み取り専用コマンド（`git log` / `rg` など）もこれらのレーンでは使えません。implement（staging への書き込み）のツールは変わりません。
- Windows の Git Bash で、プラグインのルートが `C:/…` の形で渡されると、知識の読み取り境界が同梱の ACL 判定スクリプトのパスを相対パスと見なして現在ディレクトリへ連結し、`/knowledge-lookup` と `/ace-curate` の配置先の解決が `read-unverifiable` で止まっていた問題を直した。MSYS / MINGW / Cygwin ではドライブ付きのパスを絶対パスとして扱う。
- 同梱テストで、Windows の Git Bash でだけ走る「ドライブ付きの綴りで読み込んだ読み取り境界が ACL 判定スクリプトを見つけるか」の検査が、見失ったときに検査の失敗を名指しせず検査一式ごと打ち切られていた問題を直した。見失ったときは終了コードと算出したパスを出して失敗として数える。
- 同梱テストの知識読み取り境界の検査一式が、symlink を作れない Windows の Git Bash（開発者モードなし）で途中で打ち切られ、Windows でだけ走る実 ACL の検査まで届かなかった問題を直した。symlink・`chmod 000`・最小 PATH を前提にする検査はその環境でだけ理由付きで飛ばし、一時フォルダーが `AppData\Local` の下にあるときは、検査用の置き場を読み取り境界と同じ規則で状態ディレクトリ配下へ移す。

### ドキュメント

- Git Workflow に、PR 作成直後はレビューの起動と同じ head への baseline ゲート（既定の高速モード）の背景起動を同じターンで行い、両方の指摘を 1 つの fix commit に束ねる順を書きました。あわせて、ゲートが赤のときは落ちた suite だけを緑にしてから通しを 1 回回す順と、base を取り込んだ回に version 文書・claim・changelog 断片を確かめ直す手順を足しました。

### 削除

- 社内専用プラグイン ff-agent-press の suite を回していたラッパー `tests/ff-agent-press/verify.sh` を削除した。プラグイン本体が別の非公開リポジトリへ移り、同じ suite はそちらの CI が回す。公開 checkout では常に skip していたので、公開側の検査結果は変わらない。
- リリース手順の検査 fixture から、移ったプラグインの差分テストの適用条件 `FF_AGENT_PRESS_LOADER_NODE_MODULES` と実行器 `FF_AGENT_PRESS_NODE` の参照を外した。どちらも内部の名前で、導入先の設定には影響しない。

## [0.172.0] - 2026-10-30

### 追加

- `spec-driven` の G1 仕様ゲートに「条件の組み合わせ表」を追加した。入力・環境・外部応答・読み取り結果・状態で分岐する処理は、実装前に軸と値を列挙して各行の期待結果を受け入れ基準かテストへ対応づけ、G2 の対応表でも全行をカバーする。分岐の無い処理は「分岐なし」と 1 行記録するだけで止まらない

### 変更

- Claude Code・Codex・grok でネイティブサブエージェントを利用できるとき、標準セルフレビューを実装担当とは別のサブエージェントへ既定で委譲する。Windows を含め主担当側のネイティブレビューに Bash・WSL・外部 CLI や手動フラグを要求せず、対象 SHA・観点・完了状態を親が確認する。利用不可や明示 CLI 選択の従来経路、別 CLI の追加クロスレビューは維持する。
- 汎用ネイティブ委譲では親が作業ツリーの凍結とレビューの巡回数を管理する。Bash 不在時も専用セキュリティゲートを省略せず、該当性を判断できなければ対象として扱い、実行できなかった範囲を未確認として記録する。

### 修正

- ACE 抽象度レポートの統合候補の列挙に計算予算と保持の上限を設けました。極大クリークが指数的に増える入力でも予算に達した時点で打ち切り、Markdown と JSON の両方で不完全と明示します。予算は表示の上限とは別に `--max-search-work=N` で変更でき、`--max-groups` や JSON 出力では迂回できません。
- ASDD の履歴保存で、角括弧・アスタリスク・疑問符を名前に含む成果物を Git の pathspec として展開せず、選んだファイルだけを stage します。継承した `GIT_LITERAL_PATHSPECS` と commit hook の環境はそのまま保ち、`GIT_ICASE_PATHSPECS` で対象が別名へ広がる回は Issue への記録と index の変更より前に止めます。記録中に別途 stage された変更は commit せずに残し、それでも想定外のファイルが stage された回は、そのファイルだけを保存前の index へ戻して保存を止めます。
- テスト用に作る Git リポジトリの初期ブランチ名を、利用者の init.defaultBranch に依らず master に固定しました。develop を既定ブランチ名にしている環境でも、検査が後から develop ブランチを作るところで止まらなくなります。
- Windows の Git Bash で、知識の読み取り境界が `knowledge-read: read-unverifiable` だけを返して `/ace-curate` の配置先の解決・`/knowledge-lookup`・`.sh` への Edit / Write のガードが止まる不具合を直しました。ACL を検査する PowerShell の場所を環境変数 `SystemRoot` ではなく Windows のディレクトリそのものから求めるため、Git Bash が `SYSTEMROOT`（大文字）しか渡さない環境でも検査まで進みます。
- 検査で止めたときは、止めた場所・その所有者または書き込める SID・置き場の変え方を stderr に出します。`.sh` への Edit を判定不能で止めるときも、同じ診断を deny の理由へ載せます。作業用の一時フォルダー（`TMPDIR`）の祖先に、アプリやサンドボックスのアカウントが書き込める ACL が付いている Windows では、同じ検査を通る `FF_DEV_TOOLKIT_STATE_DIR`（既定は `~/.config/ff-dev-toolkit`）配下の `tmp` へ作業場所を移し、移したことと理由を stderr に出します。代替先も通らなければ、境界は緩めずに両方の場所を名指して止めます。ACL の判定以外の理由（応答の期限切れなど）では移しません。
- Windows の ACL 検査は、1 つのシェルにつき PowerShell を 1 回だけ起動して全要求に答えるようにし、検査対象の鎖ごとの `stat` と `cygpath` も 1 回にまとめました。検査の範囲と判定は変えていません。応答には要求ごとの印が行ごとに付き、応答全体に 10 秒の期限があります（超えたら PowerShell を止めて拒否します）。判定できなかったパスは理由を名指して拒否し、PowerShell は次の要求に答え続けます。手元の Windows 11（ARM64）では、回避策（`SystemRoot` と `TMPDIR` の指定）を当てても約 240 秒かかっていた `--resolve-playbook` が回避策なしで約 20 秒に、`SystemRoot` を補って約 56 秒かかっていた `.sh` への Edit のガードが約 9 秒になりました。
- ACEスクリプトの実機Darwin ACL検査をDarwinだけで登録し、Linuxで開発元のskip検査が誤って失敗する問題を修正。実行できる通常テストの意図しないskipは、実vitestを使う陰性検査で引き続き拒否します。
- 同梱のknowledge-lookup検査で、Bash 3.2など常駐機能のないshellの部分skip理由を既存のBash版限定表記へ統一。検査の実行条件を保ち、手順表と理由を出すファイル集合の照合も揃える。
- `finish.sh knowledge-commit commit` は、できたコミットを読み戻し、記録したパス以外のファイルが入っていたら `KNOWLEDGE_COMMIT=scope-mismatch` を出し、そのコミットを取り消して（HEAD を commit 前へ戻す）exit 1 で止まるようにしました。コミット前フック（lint-staged など）が別のファイルを足した場合に、書きかけや秘密を含むファイルが push まで進むのを防ぎます。混入したコミットはブランチに残らないので、続けて `knowledge-commit push` / `pr` を呼んでも送られません。取り消しは索引と作業ツリーを変えず、保留記録も残るので、フックの設定を直すか、記録外のパスを退避（`git stash push --include-untracked`）してから commit を再実行できます（フックが記録したパスを書き換えていた場合は add からやり直します）。コミット後のフックが別のコミットを積んでいても、照合するのは知見のコミットそのもので、その場合は自動では取り消さず、push しないよう案内して止まります。
- 書き込み口がコミット本文に置く `Categories:` 行は、重複したカテゴリを除き、commitlint の `footer-max-line-length` の既定値（100 字）に収まる幅で次の行へ折り返すようにしました。カテゴリが 4 つ以上の回に commit-msg hook で `add` が拒否される不具合を直します。1 行目は従来どおり `Categories: ` で始まります。
- Windows の Git Bash で `finish.sh knowledge-commit add --claim` が `fatal: Invalid path '/c'` で止まる不具合を直しました。絶対パスはリポジトリのルートからの相対へ直してから literal pathspec にするので、回避策の `GIT_LITERAL_PATHSPECS=1` は要りません。
- `/multi-review` などのオーケストレータは、出力先の境界を入れる前の版が残した既定の出力先（`.review-results/` など、所有の印が無く多くは mode 755）で毎回止まっていました。`--output-dir` も project 設定の `output_dir` も指定しない組み込みの既定の出力先に限り、その領域を中身を読まず・権限も変えずに丸ごと退避し、新しい所有者専用（mode 700）の出力先の内側 `.prev-（UTC 時刻）-legacy/` へ置いてから実行を続けます。退避したことは stderr に出し、新しい出力先を用意できなかった回は元の名前へ戻します。所有の印を持つ領域・リンク・他者所有・Git 管理領域・追跡ファイルを含む領域・旧版が実行中の印を持つ領域・安全でない祖先の下の領域は従来どおり拒否し、hook は退避しません。
- macOS で、sticky bit を持つ共有の一時領域（`/private/tmp`）の下を `--output-dir` に指定すると「他のユーザーが書き込める祖先」として拒否されていた不具合を直しました。BSD の `stat` で権限を読むときに sticky bit が落ちていたためで、Linux と同じく sticky bit のある祖先は保護されたものとして扱います。sticky bit の無い共有書込の祖先は引き続き拒否します。
- 所有の印が無い、または所有者専用でない既存の出力先を拒否したときは、そのまま貼り付けて使える次のコマンドを表示します（印を持ち権限だけ広がった出力先は `chmod 700`、それ以外はチェックアウトの外の新しい `--output-dir` の指定か、旧領域のチェックアウト外への移動）。
- 同梱の契約検査 `sync-sha-contract` が、macOS の実 ACL でしか成立しない検査の skip 理由文（「Darwin でだけ成立する検査のため未実行」）を出す suite の集合と、その skip を macOS 以外のホストでだけ許す判定の実挙動を固定するようになりました。macOS では同じ検査が実際に走るので、macOS で skip が出た場合は検査が回らなくなった退行として扱います。
- 同梱の検査 `locale-comparison` が、Linux（glibc）でも en_US.UTF-8 / ja_JP.UTF-8 のロケールを見つけて実行するようになりました。glibc の `locale -a` は `en_US.utf8` と綴るため、これまでは入れてあっても未導入として skip していました。

### セキュリティ

- workflow-doctor が対象リポジトリを解決できなかったときの診断へ origin の URL を出さなくなりました。認証情報付きや別ホストの origin から OWNER/REPO を誤って取り出すこともなくなり、その場合は `--repo` の指定を案内します。
- レビュー走行中ガードが書き込み先のパスを判定するとき、ホームや一時ディレクトリなど秘密を持たないパス系の環境変数だけを展開するようにしました。それ以外の継承変数は値を読まずに判定不能として拒否し、拒否理由へ値を出しません。単一引用符の語・`\$`・JavaScript / Python / awk の文字列リテラル・Edit / Write のファイルパスの `$` は文字どおりに扱い、`node --check` は実行しない構文検査として止めません。
- 暗号鍵の確認例は鍵を表示せず、Base64の形式と復号後の長さだけを検証します。Copilotのレビュー起動例も同梱アダプターの書込み・shell拒否に揃えました。配置済みの手順書は対応する例を更新してください。
- 振り返りのIssue送信は、異なるリポジトリ・公開先・公開範囲や同一性が未確認の先では完成本文と送信先を示して承認を求めます。旧経路取り込みのコメントとcloseにも適用します。承認済みの送信内容は再確認せず、同じ非公開リポジトリの自動起票を維持します。環境変数や一般的な自動進行の指示でこの境界は解除できません。
- 回帰テストのレビュー用コピー・Grok用HOME・集約ゲートのfixtureを予測不能な私有一時領域に置き、先取りされた共有一時パスを再利用しないようにしました。
- Windows権限の合成テストは、Bash 3.2のone-shotと常駐対応shellを分けて検証し、常駐機能がない環境を製品の失敗として扱わないようにしました。実WindowsのACL検証とは区別して表示します。

## [0.171.1] - 2026-10-29

### 修正

- Grokのread-onlyレビューがtemp/homeの書込み例外と重なるcheckoutで起動しないよう、実効grantを起動前と実行後に検証します。Codexの改行を含むstagingパスを単一引数へ保ち、Copilotのreview/exploreでも継承済みwrite/shell許可を明示denyします。

## [0.171.0] - 2026-10-29

### 破壊的変更

- 知識検索・triage・shell保存診断・仕様MCPの暗黙外部リンクを読取り許可として扱わず、認可した資料を上限4 MiBのsnapshotから解析します。外部shared-docsはMCP起動環境のSPEC_DOCS_ALLOWED_DOCS_ROOTへ正規化済み実rootを明示し、外部ACE資料は既存の明示選択を使ってください。危険な共有祖先や検査能力不足は自動修復せず拒否し、hook診断にはソース全文行を表示しません。

### 修正

- 決定木の経路とセキュリティ分類が、一時ファイルを作れない環境（Codex CLI の read-only sandbox など）でも変更ファイル一覧を読み切るようにしました。修正前は経路が毎回判定不能になり、静的検査（`--check`）は行を受け取らないまま成功を返していました（`plugins/ff-dev-toolkit/scripts/decision-tree/route.sh`）。
- リリースの定期実行点ゲートで、bwrap の無い macOS では経路判定の sandbox 検査の skip を OS 限定として許可し、Linux では bubblewrap の導入を求めて止まることを、同梱のリリース機構テストで両側とも固定しました。

## [0.170.0] - 2026-10-28

### 変更

- マージ直前の検査（`finish.sh precheck`）に `--merge-method squash|merge` を追加し、merge commit が規約の release でも生成されたマージコマンドを書き換えずに使えるようにしました。省略時は従来どおり squash で、不正値・空値・重複指定は PR を読む前に拒否します。merge commit 方式では Refs 運用の Issue をコミットが閉じる場合に止め、検査済みの件名・本文・先端照合・ブランチ削除の条件は方式によらず保ちます（`plugins/ff-dev-toolkit/scripts/lib/finish-precheck.sh`）。

### 修正

- サンドボックス契約の検査は、`grok --help` の `--sandbox` 行に付く色付き表示を外してからブロックの有無を見る。色が付いたままだと、フラグがあるのにブロックが見つからないと誤って落ちていた。読む手順と、色を外したあとにブロックが無ければ落とす判定は変えていない。

### ドキュメント

- `multi-agent.sh` と `setup-multi-agent.sh` の構成ファイルを読むコメントが、「`source` に `||` を付けると読み込み先のトップレベルで `set -e` が効かなくなる」とだけ書いていたのを、測った版差に直した。bash 3.2 ではその形でも `set -e` が先にシェルを止めて右辺は走らない。bash 5.2 では読み込み先のトップレベルで `set -e` が効かず、右辺は `source` の戻り値が非 0 のときだけ走る。読む手順（素の `source` と、その前後の検査）は変えていない。

### セキュリティ

- Claude の読み取り専用 CLI レーンを Read / Grep / Glob に限定し、Bash と継承 MCP による書き込みを防ぎました（`plugins/ff-dev-toolkit/scripts/adapters/claude-code-adapter.sh`）。
- 知見記録では、hook の環境を保ちながら、選んだファイル名を Git のパターンとして再解釈せず、そのファイルだけを stage / commit するようにしました（`plugins/ff-dev-toolkit/scripts/knowledge-commit.sh`）。
- レビュー・探索・実装の成果物を認可済みの私有保存先に限定し、暗黙の外部リンク・Git管理領域・無関係な退避対象を拒否する。旧形式の非空保存先は保持して停止し、新しい空の出力先または手動退避を案内する。
- 固定差分・走行中marker・resume cacheとreviewレーンの書込を安全な一時保存からの原子的公開へ変更し、リンク先の上書きと理由markerのFIFO待ちを防ぐ。診断と検査suiteの出力も私有一時directory内に置く。
- 保存済み証跡のreport参照と完了レーンの記録を退避後も保持し、標準temp別名・並列採用・診断分類の通常利用を維持する。途中で失敗した差分は公開しない。
- 同梱 tests の knowledge 取得検査（github-input-knowledge）が、`--fixtures` で渡したディレクトリ名や一時領域のパスを生成する gh スタブの bash 本文へそのまま連結していたため、名前に含まれる `$(...)` や `;` がコマンドとして実行され得た問題を直しました。パスは引用してからスタブへ渡します。
- docs の件数ドリフト検査（docs-fact-drift）が、検査対象のルート（`FF_DOCS_REPO_ROOT`）を埋め込んだコマンド文字列を eval で実行していたため、単引用を含むディレクトリ名が引用を閉じてシェルの構文として実行され得た問題を直しました。導出は関数で行い、ルートは引数のデータとして渡します。ファイル数は NUL 区切りで数えるので、改行を含むパスも 1 件として数えます。
- docs 走査の共有ヘルパーが、ルートのパスを sed の置換プログラムへ埋め込んで相対パスを作っていたため、区切り文字や改行を含む名前が GNU sed の e コマンドまで届き得た問題を直しました。相対パスはパラメータ展開で剥がし、列挙は NUL 区切りで行います。
- `finish.sh precheck` と `merge-cleanup.sh` が利用者へ案内する復旧コマンド（`git fetch` / `git branch -D` / `git push --force-with-lease`）に、PR や push に由来するブランチ名をそのまま埋め込んでいたため、単引用・バッククォート・`$` ・`;` を含む ref 名を案内どおり貼り付けると、名前の一部がシェルの構文として実行され得た問題を直しました。ブランチ名と refspec は 1 語ずつ引用し、説明文と分けて実行できるコマンドだけを案内します。普通のブランチ名の案内は、`#` を含む名前が単引用で囲まれる以外は従来と同じです。

## [0.169.0] - 2026-10-28

### 追加

- 主担当が Codex CLI のときも、セキュリティに関わる変更に専用セキュリティゲートを加える。`review-route.sh` は Codex が起動するシェルの `CODEX_THREAD_ID` で主担当 `codex-cli` を判定し、該当すれば `REVIEW_SECURITY_GATE=codex-security` を出す。主担当は通常のセルフレビューに加えて、OpenAI の Codex Security プラグインの `security-diff-scan` を報告行の対象範囲（PR の base から HEAD まで）で実行する。プラグインが `${CODEX_HOME:-~/.codex}` に導入されていない回と、差分の基点を解決できない回は実行せず「未確認」と記録し（報告行に探した場所・解決できない基点を出す）、「指摘なし」には数えない。

### セキュリティ

- ガードのセッションログを所有者とファイル型を検証した descriptor へ追記し、共有一時領域のリンクや特殊ファイルへの誘導を拒否する。Python 3 の安全なファイル操作を使えない場合もガード判定は維持し、記録不能を通知する。
- レビューラッパー配置は consumer の scripts リンクを拒否し、比較・正規化・配置の中間ファイルを私有領域に確保する。Playbook frontmatter 更新も同一 filesystem の私有領域で排他的に準備する。
- Issue 本文・コメント・リリース本文の手順は一度だけ確保した私有領域の実パスを後続呼び出しへ引き継ぐ。診断・テストの共有固定名も廃止する。
- Docker 復旧手順から全ユーザーへソケット書き込みを許可する操作を除き、Linux rootful・Desktop・rootless と権限付与の前提を明示する。

## [0.168.0] - 2026-10-27

### 追加

- Claude Code の新規読み取りタスクを明示起動し、Issue ごとのセッション・CLI 実行区間・利用量・推定コスト・成果リンクをローカルへ記録する最小 PoC を追加。本文を保存せず、欠測と区間の重複を区別して集計し、既存の工数値を維持する。
- セキュリティに関わる変更（認証・認可、セッション・トークン、決済・Webhook、秘密情報、外部 URL の取得、SQL / migration、ファイルアップロード等）を決定木の根が分類し、`review-route.sh` が `REVIEW_SECURITY_SENSITIVE` と根拠の path を出すようにした。パターンは `.claude/agent-config.yaml` の `review.security_glob_extra`（追加）/ `review.security_glob`（置き換え）で変えられ、読めない設定は該当なしへ倒さず判定不能として扱う。
- 主担当ホストで専用セキュリティゲートを分岐する。主担当が Claude Code で該当すれば、通常のセルフレビューに加えて組み込みの `/security-review` を実行し、基点（`origin/HEAD`）が PR の base と食い違う回は実行せず未確認と記録する。Codex / grok が主担当の回は「未対応（主担当 grok-cli）」のように主担当名付きで記録し、黙って省略しない。`review.security_review: "off"` で無効化できる。

### 変更

- 社内制作プラグインを含む環境で、ローカル素材準備の検査が欠落した場合も集約ゲートを失敗にする。公開プラグインだけの環境は従来どおり対象外とする。

### 修正

- adapter-sandbox-contract の live enum 抽出は、実 CLI の --help に含まれる SGR 色を除いてから possible values を読む。
- Headless grok-cli の distributed review で、型付き判定行を返せない既知の経路を security-analysis だけから、コマンド実行を要する観点の名簿 1 か所（error-handler-hunt を含む）へ広げた。Grok ホストへの native 委譲と pair / cross-model の明示モデル選択は変えない。明示 CLI や除外で代替が無いときは dry-run でも非 0 で診断する。
- Bash ガードの集約入口は、子が処理枠を超えて打ち切られたとき、stderr の診断に加えて同じ文面を集約結果の systemMessage と additionalContext へ載せる。他の子の拒否は残り、時間切れだけでは拒否にしない。終了コード 2 の回は stderr の診断行だけを使い、JSON へは重ねない。

## [0.167.0] - 2026-10-27

### 追加

- Windows の Git Bash から `wsl` / `wsl.exe` で `bash` / `sh` を `-c` 付きで起動し、本文に `$` が残る Bash 呼び出しを実行前に止めるガード（`hooks/guard-wsl-shell.sh`）を追加した。`wsl.exe` は `--exec` を付けない限り引数を WSL 側の既定シェルで解釈し直すため、単一引用符の中の `$変数` や `$?` も bash へ届く前に展開され、空文字や誤った値のまま動いていた。止めた呼び出しには `wsl.exe --exec sh -c '…' sh 引数…` か、スクリプトファイル経由の形を案内する。macOS / Linux では何もしない。誤検知時だけ先頭の `FF_WSL_SHELL_ACK=1` で免除でき、`FF_DEV_TOOLKIT_SKIP_WSL_SHELL_GUARD=1` で無効化できる。

### 変更

- zsh で動く Bash ツール向けの未引用 glob ガードが、URL のクエリ文字列の形（`gh api repos/o/r/contents/a.md?ref=main` のように、未引用の `?` の直後に `key=` が続く語）も実行前に止めるようにした。zsh はこの `?` を 1 文字の glob として扱い、その名前のファイルが実在しない限り `no matches found` で呼び出し全体が走らない。止めるときは語全体を引用した書き換え案を出し、入力書き換えに対応したホストではそのまま引用して実行する。`ls a?.md` のような一般の `?` glob は従来どおり止めない。抜け道（コマンド先頭の `FF_ZSH_GLOB_ACK=1`・`FF_DEV_TOOLKIT_SKIP_ZSH_GLOB_GUARD=1`）も従来どおり効く。
- 任意プラグインの集約検査で必須suiteの下限を8へ更新し、必須8本から1本でも欠けた形を成功扱いにしないようにしました。プラグインを含まない公開checkoutは従来どおり対象外です。

### 修正

- レビュー走行中ガード（`guard-review-in-flight`）が Windows の Git Bash で登録の timeout（10 秒）を超え、超えた回は Claude Code が判定を捨てて編集・コミットを通していた問題を直した。登録の timeout を 30 秒へ上げ、PreToolUse の登録に `onFailure: "block"` を付けて、timeout を超えた・起動できない回は呼び出しを止めるようにした（Claude Code v2.1.295 以降。それより前の版と Codex / grok はこのキーを無視し、従来どおり通す）。ガード自身が 0 以外で終わった回は、全呼び出しを止めないよう判定不能として通し、そのことをメッセージで知らせる。hook が起動できずに呼び出しが止まったときは、セッションを再起動すると直る。macOS / Linux の判定と所要時間は変わらない。
- Windows の Git Bash で `--github-input` にドライブ文字から始まるパス（`C:/…` / `C:\…`）を渡すと、`must be absolute` で読む前に止まっていた問題を直した。ホストのファイル編集機能や git が返す形のまま index を渡せる。index の中の body もドライブ文字の形なら、そのまま絶対パスとして読む。判定は共有ライブラリの 1 つの関数にまとめ、`/close-issue` の precheck・`/merge-cleanup`・sub-issue のリンクなど `--github-input` を受けるすべての入口が同じ規則を使う。macOS / Linux では従来どおり `/` 始まりだけを絶対パスとして扱う。
- `.sh` の保存時ガード（`guard-shell-save`）が大きなファイル（21 万字級）への Edit で Windows の Git Bash では 20 秒前後かかり、登録の timeout（10 秒）を超えて Claude Code に判定を捨てられ、`$VAR` 直後のマルチバイトなどの違反がそのまま保存されていた問題を直した。保存後の内容を組み立てる処理が文字列の長さの二乗で遅くなっていたのを、先頭一致の位置を二分探索で求める形に変えて約 7 秒にし、登録の timeout を 30 秒へ上げた。判定の内容は変わらない。
- Windows の Git Bash で、ドライブ文字から始まる絶対パス（`C:/…` / `C:\…`）を一部の同梱スクリプトと hook が相対パスとして扱っていた問題を直した。ACE の保留候補の保存（`--playbook`）が拒否されていたほか、linked worktree での commit hook の検出・ワークフロー診断の Stop hook のスクリプト・マージ前の closing keyword 検査の `--body-file`・委譲先の `--staging-dir`・知識の記録の `--claim` で、拒否されるか別のパスへ連結されていた。これらの箇所の絶対パスの判定を共有ライブラリの 1 つの関数にまとめ、`--github-input` の受け口と同じ規則（Windows の Git Bash だけドライブ文字の形も絶対）にした。macOS / Linux の扱いは変わらない。
- ACE の保留候補の本文の空行を、行末に空白の無い引用記号だけの行で保存するようにした。以前は引用記号の後ろに空白を 1 つ付けて保存しており、markdownlint の行末空白の規則に当たるうえ、整形で空白だけが消されると保留候補のファイル全体が不正と判定され、知見の検索と `/ace-curate` の保留の保存が止まっていた。以前の形で保存済みのファイルもそのまま読め、同じ内容の再保存は従来どおり何も書き換えない。
- Windows の Git Bash で、squash merge の前に closing keyword を検査する Bash ガードが働いていなかった問題を直した。gh の照会が 1 秒の上限で打ち切られて検査を省略するか、ガード全体の処理が Bash ガードの集約入口の子の枠（10 秒）を超えて黙って打ち切られていた。Windows の Git Bash（MSYS / Cygwin）だけ、gh の照会は各 3 秒・最初の照会から 8 秒まで、集約入口の子の枠は 25 秒にし、引用も展開も含まない語の解釈でプロセスを起動しないようにした（単体で約 11 秒から約 8.5 秒）。集約入口の登録の timeout は全 OS で 30 秒（以前は 15 秒）。macOS / Linux の照会（各 1 秒・4 回まで）と子の枠（10 秒）は従来どおり。
- テストランナー自身の回帰検証で、並走時の負荷警告を宣言データへ混ぜて架空のsuiteを生成していた問題を修正した。宣言行だけから確認用のsuiteを生成し、宣言取得失敗と空データの検知は維持する。実際のランナーの出力・実行・合否判定は変更しない。
- 検査ランナーの回帰検査で起動時の負荷診断をsuite宣言として扱わず、診断値の変化だけでは選択モードの比較が失敗しないようにする。宣言が空、または取得処理が失敗した場合は引き続き失敗として扱う。

## [0.166.0] - 2026-10-26

### 変更

- リリース手順の検査（sync-sha-contract / github-input-release / locale-comparison）を、リリーススクリプトの段ごとの処理が lib へ分かれた構成へ追従させました。文字列の針はスクリプト本体と分割先の lib を合わせて照合し、lib が無い・空の差し替え先は失敗として扱います。挙動の変更はありません。

### 修正

- knowledge-commit・Jev・frontmatter同期が分割Changelogの固定2配置と確認済み旧書式を読み、採用先を名指しして検証する。変更済みの分割先は明示対象を要求し、Helpfulの不正行・候補の曖昧さ・読取不能では書き込み前に停止する。
- 従来受理された「ACE-A・ACE-B」のような束ねたHelpful履歴も1行1IDで検査する。停止した場合は同じ理由を各IDの行へ分け、既存エントリのHelpfulカウンター値を増減せず、履歴の形式だけを修正する。
- `/close-issue` の本文書き換え（手順 5a・5b・6）と `/refine-issue` の本文・コメント投稿の一時ファイルを、`/tmp` の直書きから `${TMPDIR:-/tmp}` 配下の Issue ごとの作業ディレクトリへ移し、Windows の Git Bash では `cygpath -m` で `C:/…` 形式にそろえるようにした。作業ディレクトリは各手順のフェンスが Issue 番号から求め直し、求めた実値を出力する。python / node のコードやホストのファイル編集機能が `/tmp` を別の場所（ドライブ直下）と読み、本文の書き換えで `FileNotFoundError` / `ENOENT` になってやり直していた問題を直す。macOS / Linux では従来どおり動く。
- 同梱の `multi-agent-plan` の検査が GNU awk（gawk）の環境で途中終了していたのを直した。awk へ渡す変数名が gawk の組み込み関数名（`log`）と衝突していた。
- `/ace-curate` の追記前の件数予測が、件数の出力を標準出力にも出すようにした。一時ファイルをパスで開き直さずに件数を読める。
- Markdown 文字列パッチ規律に「一時ファイルの置き場所」の節を追加し、ナレッジ記録の手順例の `/tmp` 直書きを本文ファイルのプレースホルダへ置き換えた。`/asdd-init` と `/asdd-work` が node へ渡す一時ファイルのパスも、Windows の Git Bash ではドライブ文字から始まる形で渡すよう明記した。
- `/ace-curate` の手順 5 で、playbook の変更ファイルを集めるループ変数を `kpath` に変えた。zsh では `path` が PATH と連動し、代入のあと続くコマンドが見つからず終了コード 127 で止まっていた。
- スキル本文の bash / sh / shell / zsh ブロックで、zsh の特殊パラメータ名を代入、read、for、local / declare / typeset / export / readonly の対象に使うと、skill-bash-blocks の検査が失敗するようにした。
- その検査は、read と宣言の対象をセミコロン、パイプ、アンパサンドで区切る。区切りの後ろにある別コマンドの引数は、特殊パラメータの代入先と見なさない。引用符の中の同じ文字は区切りにしない。
- ASCII の変数名やコマンドを判定する awk の走査をバイト単位に固定し、macOS の UTF-8 環境で日本語の引用値やパスを処理するときの異常終了を修正。

### ドキュメント

- 隔離 worktree への委譲定型文に、許可された呼出形式・対象と固有作業領域・元処理の終了判定・Windows の能力確認を追加し、両入口から参照。形式変更後も通常の権限判定と既存の検証条件を維持する契約を明記。 転記する定型引用の安全条件と契約行欠落も検査。 起動時生成の対象は実測・照合し、見出しとリンクの改名も検出。

### セキュリティ

- 認証設定ファイルを cat・grep・sed・awk 等で表示する Bash 呼び出しを実行前に止めるガードを追加。除外フィルタやキー名抽出では免除せず、非秘密キーの個別照会を案内する。設定本文を読まず、拒否文にも元コマンドを再掲しない。
- 同梱 MCP の直接依存 zod を 3.25.76 から 4.6.7（`^4.6.6`、メジャー更新）へ更新し、メモリ枯渇の GHSA-mrhx-c7xc-m3w5 に対応した。zod 3.x 系に修正版は無く、自前 schema（`z.string().min/optional`・`z.number().int().min().max().default()`）は zod 4 でそのまま動作し、ソース変更は不要だった（ADR-077）。実行時の受理・拒否は従来と同一で、tool の inputSchema から `additionalProperties: false` が消え、入力検証エラーの文言が zod 4 のものに変わる。
- MCP SDK の runtime 依存連鎖で、fast-uri を 3.1.8 から 3.1.9 へ更新し GHSA-333x-w4r6-6crp / GHSA-wjr9-j795-jxcr / GHSA-xhq7-xmqj-769h / GHSA-w74x-v6f9-j3xg に、body-parser を 2.3.0 から 2.4.0 へ更新し GHSA-27r3-jxmh-p828 に対応した（依存元の既存範囲内。付随して qs 6.16.1、body-parser 配下の content-type 2.1.0 へ更新）。ソースの lockfile audit は 0 件となり、以前の残余 GHSA-vfj7-8cjw-p6xm も今回の lockfile では報告されなかった。
- fast-uri と zod は配布用 stdio MCP に含まれるため `dist/index.js` を clean install 後に再ビルドしてコミットした（762,969 bytes から 1,379,598 bytes へ増加。SHA-256 は dcc917274516b14975920ffbe2e47ac5f9e4d114f9365699fe591dfe9f4ea6d4）。公開配布への反映は次回の承認済み同期で行い、ソースのマージと公開先の alert 確認は別に扱う。

## [0.165.0] - 2026-10-25

### 追加

- /multi-review の修正差し戻しに、元の実装担当を再開する宛先順序と、所有境界ごとに指摘を分ける手順・テンプレを追加。共有ツリーの親によるコミット集約と、独立ブランチの長時間委譲の既存契約を区別する。
- `/ace-curate` が容量上限で止まった候補を `PENDING_CANDIDATES.md` へ保存し、refine後の再評価へ引き継ぐ。候補は通常ACEの件数と分け、`/knowledge-lookup` ではpendingとして本文検索する。候補store不在時の出力は維持する。 容量超過で実行全体が止まる回は他カテゴリの未処理候補も保全し、多段ACE IDへの解決に対応する。保留記録のcommitは再利用数へ混ぜない。
- 全件ゲートは起動時のload averageが論理コア数×10を超える場合、または同じホストで独立した別のrun-allが走行中の場合に警告し、summaryへ測定値と他ゲートを記録する。別worktree・別リポジトリを含み、親子系列は並走に数えない。取得不能は未測定と表示し、通常時の出力・suite選択・同時実行数・合否・終了コードは維持する。高負荷/並走の回でsuiteが失敗した場合だけ単体再実行の案内を添える。
- `skills/pre-commit-check/SKILL.md` が、staged の検査 suite に対の selftest があれば単体で実行し、名前・コマンド・実行結果を報告するようになりました。対がない場合は対象なし、失敗・SKIP・未検査の場合はコミットを止めます。
- 長時間ゲートの進捗表示を実際の Terminal 能力で選ぶ手順を追加し、元処理の終了コード・二重起動防止・中断後の入力凍結を明記。workflow-doctor に能力の明示入力と旧 background 固定規定の読取専用診断を追加。入口不在でも診断を完走し、自然な条件付き fallback・否定文・利用上の制約を固定指定と区別。

### 修正

- ASDDの作業記録はtaskIdで候補を絞り、現在の本文と投稿者を確認して既存記録を再利用する。検索0件の不在確認・保存前の一意性確認とコメント取得はページ単位にし、大量履歴の一括取得による時間・出力量の上限を避ける。検索不完全・外部失敗は未同期として停止し、timeout・認証・通信等と処理段階を安全に区別する。
- commit前にstagedのSKILL本線の容量を既存suiteの上限・名簿と照合し、超過と検査不能を停止する。changelog断片をstageした回だけ内容suiteも実行し、既存の有無・帰属検査を維持する。
- escape を含む本文・生成 script の作成と再編集を、ファイル編集機能による保存と実行前のバイト照合へ統一。TS literal・shell fixture も対象にし、構文や通常出力だけでは見逃す保存値の誤変換を確認する手順を追加。
- レビュー対応などの後続 commit で公開対象だけを変更したとき、ブランチで追加済みの変更記録のパスと帰属照合で保存したindex本文を再利用して読み直しを促す警告を追加。警告だけで commit を止めず、対象外の断片や未 stage の訂正で確認を済ませた扱いにしない。
- sandbox 契約検査は Git ルートが一時領域内にある場合、物理パスを示して実 CLI 起動前に検査不成立で停止します。symlink と隣接名の境界も自己テストで検証します。
- zsh の nomatch glob（`--include=*.md`）と `=` だけの語（`echo ====`）は、書き換え案が一意に決まる場合に deny せず引用した入力への書き換え候補を返すようにした（集約入口が全ガードで再検査し、採用・実行は通常の権限判定に従う）（Claude Code の入力書き換え対応環境のみ。引用・展開を含む語、`=cmd`、未対応ホストは従来どおり deny）。
- distributed review の security-analysis を headless Grok から利用可能な別 CLI へ明示振替し、失敗時の復旧案内を元の結果を保持する新規出力先へ分離した。
- 配布 review シムの自動解決で、配置済みシムと内容一致する導入済み候補を優先し、その中の最大安定版を選びます。一致する旧版を使う場合は新版と setup の案内を出し、一致候補が無ければ全体の最大版を照合して拒否します。明示 root と選択後の同一性・設定版の検査は維持します。
- リリース gate のモードを呼び出し元の環境変数から分離し、部分実行の結果を成功記録や鮮度再検査の根拠として受理しないようにした。

### ドキュメント

- PRの自動レビューが有効な場合、対象commitの完了確認または総上限10分での打ち切り後に、届いた指摘を修正commitへまとめて最終ゲートを回す手順を追加した。取得不能や対象不一致は未確認として記録し、マージ直前のスレッド検査を維持する。

### セキュリティ

- 同梱 MCP の開発依存 Vitest と同梱モジュール群を 4.1.11 から 4.1.12 へ更新し、mocker のコード注入勧告 GHSA-qxg6-89mg-rqv8 と Windows パス検査回避勧告 GHSA-xp26-3454-mjgp に対応した。両勧告の修正版は 4.x 系では 4.1.12、5.x 系では 5.0.3 で、採用した 4.1.12 は両勧告の全影響範囲外である。
- Vitest 更新に伴い、開発依存の rolldown と各プラットフォームの binding を 1.2.15、@oxc-project/types を 0.155.0、chai を 6.3.0、tinyrainbow を 3.2.0 へ既存指定範囲内で更新した。
- MCP SDK の runtime 依存連鎖にある ip-address を 10.7.2 から 10.7.4 へ更新し、IPv6 zone identifier 解析の処理時間に関する GHSA-rxp7-6hxx-x8q5 に対応した。依存元の既存指定範囲内で更新し、新しい override やメジャー更新は加えていない。
- clean install 後の配布用 stdio MCP のビルド入力 214 件に Vitest と ip-address は含まれず、更新前後の入力グラフと配布物 762,969 bytes は同一だった。SHA-256 は cffaa919255a04cb02bc0857de0a20afb2a2f0097df7b6b470676687088032e7。runtime 依存という分類だけでは配布物への包含を意味しない。
- ソースの lockfile audit から上記 3 勧告は消えた。修正版が未公開の braces 3.0.3 の GHSA-vfj7-8cjw-p6xm は開発依存 markdownlint-cli2 → globby → fast-glob → micromatch → braces に残り、audit はこの連鎖を high 5 パッケージとして報告する。警告を抑制したり markdownlint-cli2 を旧版へ戻したりせず、残余として明示する。公開配布への反映は次回の承認済み同期で行い、ソースのマージと公開先の確認は別に扱う。Windows 実機での再現検証は未実施。

## [0.164.0] - 2026-10-23

### 追加

- GitHub の生ファイル入力を扱う内部ヘルパーと、precheck・sub-issue紐付け・cleanup・knowledge系・release系の明示入力を追加した。ghの既定取得を保ち、必須不足を名指し停止、任意不足はSKIP/不明としてlocal継続、削除guard不足は保全し、外部writeのPLANとfresh read-backを分離する。隔離fixtureの一致はMCP-only live完走の証拠とは分ける。
- 明示された部分取得・非200の削除ガードは資産を保全し、任意knowledgeのorigin不明はlocal処理を継続。Releaseの一致read-backでは再実行PLANを出さず、準備段の入力不足と既存停止理由を区別。

### 変更

- 工数見積もりに、前提・契約を変えて下流の前提が動く変更のレビュー対応分（実装分の1.5〜2倍・2巡前提）の目安と、変える主張と外れた場合を1行で確認する入口を加えた。
- follow-up の起票手順に、AC の検証コマンドを起票時に実行し、失敗の全体と AC の対象範囲を照合する確認を追加した。既存の A/B 判定と AC の記載を分離する規定は維持する。
- 全フックに用途が分かる日本語の statusMessage を追加し、Codex の承認画面・設定画面で番号と用途名を表示できるようにした。イベントごとの役割も区別でき、既存の実行条件や処理は変わらない。

### 修正

- ゲート記録は Git の未追跡表示設定にかかわらず未追跡ファイルを汚れとして扱い、同じ HEAD でも未コミットの実測を鮮度一致にしません。
- Codex レビューシムはテンプレートの不在・読取り不能・内容不一致を区別し、内容 ID が取得できなくても確定した不一致を保持します。終了コードとモデル・プロファイル・effort の説明も実際の挙動に合わせます。
- 模擬リリースの検査を外側の全件モードから分離し、全件ゲート中でも健全性に応じて選んだモードで鮮度の再検査を続行できるようにした。既定実行でも外側の全件モードを渡す回帰ケースで分離を検証する。

### ドキュメント

- GitHub 操作を含むスキルへ、CLI が無い場合の MCP 取得値・入力形式・渡し先と、必須不足時の停止／任意不足時の継続を手順ごとに併記しました。マージ時の元メッセージと最終 head の保持、後読、削除の lease 契約も明文化しました。
- スキル参照の検査に MCP 案内の隣接検査と変異自己検証を追加し、案内の移動・一般語への退化・参照先の空振りを検出します。

## [0.163.0] - 2026-10-23

### 追加

- `scripts/jev/build-dedupe-eval-sets.ts` を追加。`/multi-review` の型付きレコード（各レーンの findings.tsv）から、同じレビュー回の別レーンが同じファイルの近い行（行差 5 以内）に挙げた finding の対を集め、Jev の Noul「同じ欠陥か」の offline 評価セットを作る。Jev へ渡す本文は TSV の要約行ではなく、判定行の照合でレビュー結果の Markdown から復元する。質問は `scripts/jev/questions/dedupe.json`
- 判定点 `dedupe` を追加（`FF_JEV_MODE=on` かつ `FF_JEV_POINTS` に `dedupe` を明示したときだけ効く。組み込み閾値 0.8）。`scripts/jev/review-dedupe.sh` が `/multi-review` の結果分析の委譲前に対を判定し、Jev が閾値以上で同じ欠陥と答えた対だけを畳む指示として委譲プロンプトへ足す。off では何も出さず、委譲プロンプトは従来と同一

### 修正

- multi-review に旧ブランチを明示して照合する退避専用操作を追加し、full/fast の復帰案内と同一ブランチの Critical 保全を両立。未回収委譲と取得不能の出力境界は停止し、部分退避では既存 lock を保持する。
- 公開同期の実行順序を検査する隔離 fixture を拡張し、Python の必要能力・型検査用依存・任意の loader 検査の適用条件が整わない場合に、リリース準備や長時間検査を始めないことを確認するようにした。

## [0.162.0] - 2026-10-22

### 追加

- Bashのsquashマージ前に、実効メッセージがRefs対象を閉じるclosing keywordを共有判定器で検査し、同じリポジトリとheadを固定した復旧コマンドを案内するガードを追加した。取得・解析不能は理由付きで通し、既存precheckは空の件名を安全な明示値として受け付けない。

### 修正

- 追加レビューの利用制限時は、復旧待ち・予約の前に代替CLIを確認する手順を明確化。主担当の完了、モデル限定の依頼、既存の課金許可と単一固定を区別し、Claude失敗時のGrok明示実行と結果の記録方法を共通スキルから案内する。

## [0.161.0] - 2026-10-22

### 追加

- `/gh-auth-doctor` スキルと `scripts/gh-auth-doctor.sh` を追加した。gh の HTTP 401（Bad credentials）や未ログインに当たったとき、文脈ごとに `gh api user` を実行して認証の状態を表で出し、壊れている文脈にだけ復旧手順を出す。Windows（Git Bash）ではこのシェル・PowerShell・WSL の 3 文脈、Mac / Linux では 1 文脈を測る。gh・PowerShell・`wsl.exe` の不在、WSL の起動失敗、応答なし（`--probe-timeout`）、ログイン名として読めない出力は「判定不能」として扱い、ok にしない。環境変数のトークン（`GH_TOKEN` / `GITHUB_TOKEN`、GitHub Enterprise Server では `GH_ENTERPRISE_TOKEN` / `GITHUB_ENTERPRISE_TOKEN`）が原因の 401 には、device flow ではなく環境変数を直す案内を出す。どの文脈にもログアウトは案内しない
- 同スクリプトの `login` サブコマンドは、このシェルの gh で device flow を非対話で起動し、one-time code と URL だけを出力して利用者のブラウザ承認を待ち、完了後に `gh api user` で read-back する。トークンは読まず、出力も保存もしない。WSL の gh は PowerShell から打つ `wsl -d` 形式の `gh auth login` と `gh auth setup-git` を案内する
- `/init-docs` の従来経路で、仕様の正本へ案内するルートの `AGENTS.md` を生成する。既存入口を保護し、Claude Code の直接読取条件と必要時の import 互換方法を案内する。

### 修正

- 終了コードガードへ `FF_EXIT_CODE_GUARD_GATES` で改行区切りの導入先ゲートを追加できるようにしました。宣言した `npm run ci:local` なども診断で終了コードを潰す形を停止し、rc を保存して最後に exit する形を案内します。未宣言時の挙動は従来どおりです。
- リリース進行中の印を判定する回帰検査へ、固定時計で負の年齢の許容境界、PIDの生存・死亡、異なるホストと有効期限を確かめるケースを追加した。
- review shim の内容不一致に、行末 CR を正規化した双方の内容識別子と、同じ版番号でも内容差が起こる理由・setup 再実行／正規リリース版選択の対処を表示する。識別子を取得できない場合は値を補わず取得不可と報告する。
- 既存の知見ブランチから knowledge PR を作成するとき、default branch の未 push コミットと別 worktree を変更せず、PR 作成の成功を正しく返す。default branch から開始した場合の復帰処理は維持する。
- ACE の追記を保留した知見ブランチを維持し、振り返りの観測と共通コミットへまとめて同じブランチから PR を作る手順に揃える。
- マージ後の head 削除で ref の実在と OID を照会し、自動削除済みなら成功、別 OID なら保全、一致する ref だけを lease 付きで削除する。削除拒否後も再照会し、通信失敗や削除未完了は非 0 で報告する。
- 生成済みマージコマンドに削除処理を含め、マージ先をホストを含む取得済みリポジトリ URL、削除先を生成元リポジトリへ固定する。実行時の作業ディレクトリ・gh の既定ホストやマージ後のプラグイン更新・除去に左右されずに後処理を行う。gh v2.102.0 が明示的な `--repo` の下で行わないローカル後処理は `/merge-cleanup` が担当する。
- `--resume` は、正規の同梱 config の `toolkit_version` 行だけが違い、ほかの入力が同じ場合に完了済みの結果を再利用する。config の実効キー、アダプタ、観点、オーケストレータと各構成ファイルなどの変更は引き続き古い結果の再利用を止める。明示指定の config は全体を比較する。
- ホスト委譲の同じ HEAD の `--resume` は、初回と入力が違えば応答・handoff・レポート・キャッシュを書き換える前に停止し、`--route` と `--description` を含む初回のコマンドを表示する。元の引数へ戻した次の 1 回で応答を受理できる。
- 新しい HEAD の委譲は世代別の応答先を使い、旧未完了の委譲を未採用として報告する。旧世代の遅延応答と新世代の応答を分け、新しい応答を最初の `--resume` で受理する。初回記録が不明・不正な場合は既存ファイルを変更せず停止する。
- `scripts/review-evidence.py` は証跡 JSON、統合レポート、タスク結果を UTF-8 で読む。既定の encoding が UTF-8 でない Python でも、1 行目に U+2014 を含む統合レポートを持つ先行証跡と継続証跡の検証が、文字コードのエラーで止まらない。`python3 -I` は `PYTHONUTF8` を無視するため、その環境変数だけでは回避できない。
- 同じスクリプトの証跡 JSON の書き込みも UTF-8 を指定する。`ensure_ascii=False` のままロケールの encoding で書くと、読み込み側の UTF-8 と往復しない。
- macOS の英語ロケールでも日本語の見出し・ラベル・未記入値・パスを区別し、集合の異なる要素を潰さないよう比較コマンドの照合順序を固定した（`hooks/guard-issue-labels.sh`、`scripts/effort-report.sh`、`scripts/merge-cleanup.sh`、`tests/locale-comparison/verify.sh`）。
- 開発元リポジトリ（SSOT）専用の `claude-hooks-path` suite（公開チェックアウトでは従来どおり skip）が、高負荷の全件ゲートでまれに rc=141 で赤になっていた原因を直した。開発元側の hook 起動コマンドと SessionStart hook が、早期 exit の前に stdin を読み切らずに抜けていたためで、開発元側でどの経路も読み切ってから抜けるようにした（同梱 hook の挙動は変わらない）。あわせて suite に、読み手が抜けた後の stdin の残りバイト数で読み切りを確かめるケースを足した。読み手と書き手の順序や読み手の速さに依らずに検出でき、経路と素通しの検査は stdin をファイルから渡す形に分けた
- 同じく開発元専用の `claude-hooks-path` と `public-dependabot-health` が、開発元側の SessionStart hook を直接起動する箇所で閉じた stdin を渡すようにした。hook は stdin を読み切ってから処理するので、suite の stdin（端末や開いたままの pipe）を引き継ぐと終わらない
- detached HEAD の linked worktree からマージ後の掃除を実行した場合、ブランチ切り替えを伴わない掃除モードを使い、base を保持する別 worktree の HEAD を変更しない。dry-run も同じ判定を使い、base 復帰の見送りを結果に示す。
- 先行・継続 review evidence とホスト委譲を併用した際、全応答を揃えて元のコマンドを `--resume` なしで再実行する案内を stderr と統合レポートに表示する。一部だけ採用した場合は、新しい空の出力先で全委譲を開始し直す手順を案内する。既存の証跡順序・キャッシュ再利用の拒否は維持する。
- finish の機械出力を色設定から保護し、gh の JSON 読み取り前に FORCE_COLOR・CLICOLOR_FORCE・CLICOLOR を子プロセス内で除去する。
- ACE runner の自動 pnpm 候補で probe と検証実行の暗黙 install を抑止し、依存のない呼び出し元へ空 lockfile と node_modules を残さず既存 workspace の tsx を解決する。

### ドキュメント

- `/gh-auth-doctor` の SKILL.md が、WSL の gh を探す場所として実装に無い linuxbrew の bin を挙げていたのを、実装どおり `~/.local/bin` だけに直した

### セキュリティ

- 同梱 MCP サーバー（spec-docs）の依存を更新し、修正版が公開されている脆弱性 7 件を解消した: vite を 8.2.2 から 8.3.5 へ（GHSA-587h-7wmj-h5pm、high / GHSA-698v-4r3x-3vcv、moderate / GHSA-r825-w8mm-5pxw、moderate。いずれも vite が同梱する launch-editor の勧告で、修正版は 8.2 系が 8.2.4 以上・8.3 系が 8.3.3 以上。採用した 8.3.5 はどの影響範囲にも含まれない）、hono を 4.13.7 から 4.13.13 へ（GHSA-5r4p-p66f-jhc7、moderate、修正版 4.13.11 以上）、markdown-it を 15.0.1 から 15.0.3 へ（GHSA-r7fv-28h4-cvq7、high、修正版 15.0.2 以上 / GHSA-gfr2-rv44-r23c、high / GHSA-vfgh-jcmw-g37q、low、修正版 15.0.3 以上）。更新後の `npm audit --package-lock-only --omit=dev` は 0 件
- vite（vitest 経由）と hono（@modelcontextprotocol/sdk 経由）は依存元の宣言範囲内で更新した。markdown-it は markdownlint-cli2 0.23.3 が脆弱な 15.0.1 を厳密指定していたため、markdown-it 15.0.3 と smol-toml 1.9.1 を厳密指定する markdownlint-cli2 0.24.0 へ上げた。これに伴い markdownlint 本体も 0.41.1 から 0.42.0 へ上がる（MD011 / MD018 / MD020 / MD043 / MD051 / MD055 / MD060 の判定改善と front matter の問題報告を含む）が、既存の Markdown に新しい指摘が出ないことは実測で確認している
- markdownlint-cli2 0.24.0 が smol-toml の修正版を引くようになったため、前回の依存更新で置いた markdownlint-cli2 配下の smol-toml の overrides を撤去した（smol-toml は 1.9.1 のまま）。micromark-extension-math 配下の katex の overrides は残している。markdownlint 0.42.0 も katex 0.16 系だけを宣言する micromark-extension-math 3.1.0 を厳密指定しているためで、micromark-extension-math（または markdownlint が引く版）が katex 0.18.2 以上を許すようになったら外せる
- 今回更新した依存はいずれも同梱 MCP サーバーの配布バンドル（ビルド済みの dist）に含まれず、配布バンドルは変わらない。hono は SDK の Streamable HTTP トランスポートが使う依存で、stdio だけを使う配布物には同梱されない。vite と markdown-it は開発時のみ使う
- 開発依存の braces（markdownlint-cli2 の globbing 経由、GHSA-vfj7-8cjw-p6xm、high）は修正版が今も公開されていない（最新版 3.0.3 が影響範囲に含まれる）ため残している。配布物には含まれず、lint 対象のパスを指定するのはリポジトリの開発者自身である

## [0.160.0] - 2026-10-21

### 変更

- `scripts/adapters/adapter-common.sh` の本体を、責務ごとの構成ファイル `scripts/lib/adapter-common-git.sh`、`scripts/lib/adapter-common-review.sh`、`scripts/lib/adapter-common-output.sh`、`scripts/lib/adapter-common-cli.sh` へ分けた。入口のパス・引数・出力・終了コードは変わらず、入口は開始時に構成ファイルを決まった順で 1 回だけ読む。構成ファイルが読めないときは、CLI を 1 つも起動する前に終了コード 2 で止まる。
- `--resume` の入力 identity は `scripts/lib/multi-agent-outputs.sh` で adapter-common の構成ファイルも数える。構成ファイルだけが変わった回は、古い結果を再利用しない。
- `scripts/merge-cleanup.sh` の削除処理を `scripts/lib/merge-cleanup-pre.sh`、`scripts/lib/merge-cleanup-remote.sh`、`scripts/lib/merge-cleanup-local.sh` へ分けた。入口のパス・引数・出力・終了コードは変わらず、削除を始める前に構成ファイルを読む。読めないときは何も削除せず終了コード 1 で止まる。
- `hooks/guard-review-in-flight.sh` の判定本体を `tests/lib/review-in-flight-judge.sh` へ分けた。hook の拒否 JSON と終了コードは変わらず、判定ファイルが読めないときは許可せず拒否する。
- `scripts/setup-multi-agent.sh` の yq 処理を `scripts/lib/setup-yq.sh` へ分けた。入口のパス・引数・出力・終了コードは変わらず、構成ファイルが読めないときは設定を書き換える前に終了コード 2 で止まる。

## [0.159.0] - 2026-10-21

### 追加

- 社内専用プラグインの suite を回すラッパー `tests/ff-agent-press/verify.sh` を追加した。公開 checkout にはプラグイン本体も marketplace の掲載も無いので常に skip し、公開週次の run-all の除外名簿にも既存の社内専用プラグインのラッパーと並べて載せた。配布物の挙動は変わらない。

### 変更

- `scripts/multi-agent.sh` の本体を、責務ごとの構成ファイル `scripts/lib/multi-agent-*.sh` 12 本へ分けた。入口のパス・引数・出力・終了コードは変わらず、入口は開始時に構成ファイルを決まった順で 1 回だけ読む。CLI の完走後の工程は plugin の root から何も読まない。
- 構成ファイルが読めないとき（置き場の `scripts/lib` が symlink、構成ファイルが無い・symlink・空・読めない・途中で切れている）は、CLI を 1 つも起動する前に、plugin root の固定ガードと同じ案内（plugin を更新してから skill を呼び直す）で終了コード 2 になる。別のインストール領域の版を探して切り替えることはしない。
- `--resume` の入力 identity は構成ファイルも数えるようになった。構成ファイルだけが変わった回も、古い結果を再利用しない。

### 修正

- `finish.sh` と `knowledge-commit.sh` は、同梱スクリプトを exec または source する直前に shebang 行だけを読む。shebang に CR があるファイルは起動せず、終了コード 2 でそのパスを名指しし、index から LF で checkout し直すか、autocrlf の効かない worktree で実行するよう案内して止まる。shebang が LF で、CR が後続行の文字列の中だけにあるファイルは止めない。

## [0.158.1] - 2026-10-20

### 修正

- レビュー巡回の上限ガード（既定 2 巡）は、現在の HEAD の祖先でない記録を巡に数えなくなった。rebase などで履歴を作り直した後、作り直す前の HEAD で回したレビューが残っていても、作り直した系列の 1 回目の fix の再レビューを 3 巡目として止めない。祖先関係にある HEAD の 3 巡目は従来どおり止まり、祖先を判定できない記録（オブジェクトが無いなど）は止める側として数える。止めたときの案内には、数えなかった記録の件数が出る。
- Windows の Git Bash では、公開同期の禁止パターン検査とホスト経路の入口検査のうち symlink と読めないファイルのケース、公開版の footer 再利用検査の mode 差、hook 経路検査の最小 PATH と継続行のケースを、理由付きの部分 skip にする。Linux と WSL では同じケースを従来どおり実行する。コミット前の固定表の suite は、この部分 skip を成功とせず、WSL で同じ suite を回すことを次の一手にする。
- `finish.sh` を起動するスキルは、起動の直前に shebang 行だけを見る `scripts/check-shebang-cr.sh` を実行する。shebang に CR があるファイルは実行せず、終了コード 2 でパスを名指しして止まる。shebang が LF のファイルと、CR が shebang より後の文字列の中だけにあるファイルでは止まらない。
- `multi-review.sh --evidence` は `review-evidence.py` を開始時に 1 回だけ読み、証跡の開始と終了の両方をその内容で実行する。レビュー中にホストが plugin を更新して開始時の版の cache が消えても、全 CLI の完走後に証跡が出る。開始時に読めないときは CLI を 1 つも起動せず、skill の再呼び出しを案内して終了コード 2 で止まる。読んだ内容はメモリにだけ持ち、コピーや他の版の探索はしない。
- 証跡の receipt に、開始時に読んだ producer の sha256 が最上位キー `producer_sha256` として残る。`schema` は 1 のままで、`verify` の引数と出力は変わらない。
- `review-evidence.py finish` は、タスク結果の集合が開始時の plan と一致しない記録を拒否する。`--report-sha256` を渡すと、生成直後の digest と食い違うレポートも拒否する。`begin` に `--producer-sha256` を渡した開始記録は、`finish` が同じ値を渡さないと拒否する（片方だけ渡した場合も拒否する）。2 つの引数は省略でき、`verify` では無視する。
- 実行中に開始時の plugin root が変わると（`multi-agent.sh` の消失、`review-evidence.py` の消失・内容の変化）、そのファイルを名指しし、次のコマンドの前に skill を呼び直すよう案内する。証跡を書けなかったときは、終了コードが 0 でも receipt が無いときを含め、理由・残したファイル・再実行の範囲を示す。
- `finish.sh precheck` などが PR を読む gh が、古い版のため JSON field を知らずに失敗したとき（`Unknown JSON field`）、終了コード 2 の停止文に、実際に使った gh のパスと `gh --version` の 1 行目を出すようにした。復帰文は、その gh を新しい版へ替えるか、新しい版の gh が git を読める作業ツリーで再実行することを案内し、実際に選ばれる gh を `type -a gh` で確かめるよう添える。

## [0.158.0] - 2026-10-19

### 変更

- リリース用オーケストレータの回帰 fixture（`plugins/ff-dev-toolkit/tests/sync-sha-contract/release-runtime.sh`）に、タグを打たなかった中間版を畳み込む GitHub Release の本文・件名（中間版ごとの節と分類件数の合算）と、ゲート走行中に既定ブランチが公開対象・リリース機構・断片の外だけ進んだ回の続行と、それらに触れる前進での停止を検査するケースを足し、`plugins/ff-dev-toolkit/tests/sync-sha-contract/verify.sh` の承認範囲の期待文を更新した（開発元リポジトリ専用の検査で、公開 checkout では従来どおり skip される）

### 修正

- `check-refine-invariants` の compact 照合が、旧メタ表の日本語キー（カテゴリ、ソース、日付、ステータスなど）を正準英語と同じフィールドとして読むようにした。archive に Status 行が無いエントリは live の active または deprecated を一致とみなす。行があるのに値が違う場合は従来どおり違反になる。
- 操作ログが `playbook/CHANGELOG.md` へ分かれているとき、本体に Changelog 節が無い、または版見出しが無い場合はその分割ファイルを走査する。版見出しはフェンスと HTML コメントの外だけを数える。本体に版見出しがあるときは分割側を読まず、索引行の検査は常に PLAYBOOK.md 本体を見る。

## [0.157.0] - 2026-10-19

### 変更

- `asdd-init` が生成するプロジェクト案内（MASTER）の「共通ルール」で、完了状態の列挙を方法論の 4 つの到達点「初期構築が完了」「実装可能」「利用・公開可能」「配布・公開完了」にそろえました。「配布・公開完了」は配布先・公開先で反映を確認したときだけ報告し、配布・公開しない構成では判定対象外とします
- 既存の導入先で `asdd-init` を再設定すると、案内のこの 1 行が更新として差分に出ます。案内を手編集していなければそのまま更新されます。この行とその直前・直後の行から離れた箇所の手編集（共通ルールの末尾や案内の末尾への追記など）は保持されます。この行・直前の行・直後の行を手編集している場合と、この行の直前・直後へ行を挿入している場合は競合として止まり、何も書き換えません。それらの行を生成時の文言へ戻し、手編集した文言は共通ルールの末尾や案内の末尾など離れた位置へ移してから再適用してください
- 既存の案内を引き継いで（`--adopt` で）導入した場合、案内は生成テンプレートで置き換えないため、この行は追加されません。必要なら手で反映してください。手で反映した後の再設定は競合として止まるので、反映後の内容の SHA-256 を `--adopt` へ渡し直してください

## [0.156.0] - 2026-10-19

### 変更

- Claude Code で GitHub MCP のツール（GitHub 公式のリモート MCP / 公式 github プラグイン）を使って PR のマージ・Issue の起票・sub-issue の追加・PR の作成 / 更新をしたときにも、`gh` を使う Bash 経路と同じ PreToolUse ガードが同じ判定で効くようになった。`hooks/hooks.json` に、ガードごとに 1 本の matcher（`mcp__github__` / `mcp__plugin_github_github__` で始まる `merge_pull_request` / `issue_write` / `sub_issue_write` / `create_pull_request` と `update_pull_request`）でガードを登録する
- 止める条件は Bash 経路と同じ（文言もラベルの渡し方と抜け道の案内を除いて同じ）: 工数実績が未記入の Issue を閉じるマージ、種別 / 優先度ラベルの無い起票、`sub_issue_id` などの integer フィールドを文字列で渡す sub-issue の追加、`draft: true` の PR 作成と Draft への戻し、Issue 参照の無いフォローアップ宣言。抜け道は同じ変数名を hook の環境変数として読む（MCP の呼び出しにはコマンド先頭の環境代入を付けられないため、Claude Code を起動するシェルで export して再起動する）。hook の環境の値はその 1 回ではなくセッション全体の GitHub MCP 呼び出しに効くので、抜け道で通したことは毎回表示する
- PR / Issue の本文やラベル一覧を読む判定は引き続き `gh` を使う。GitHub MCP 経路で `gh` が PATH に無い・照会に失敗した・照会結果を信用できない（ラベル一覧が空・上限到達など）・入力を読めない・判定表にないツール名・`jq` が無いときは止めずに、判定を省略したことを systemMessage とエージェントの文脈（additionalContext）の両方へ出す（Bash 経路の同じ状況は従来どおり無音で通す）。サーバー名の名簿と振り分けは `tests/lib/github-mcp-route.sh`、各ガードが受け持つツール名はガード本体と matcher に置く
- MCP 経路のガードは Claude Code だけが対象。Codex / grok は MCP 呼び出しの tool_name と PreToolUse の発火が未実測のため保証しない。server キーを github 以外の名前で登録した GitHub MCP は matcher に当たらない

### 修正

- `/pre-commit-check` の changelog 断片検査（`tests/lib/changelog-fragment-guard.sh`）が、その PR で追加した断片の帰属照合も commit 前に行うようになった。断片の staged 内容が backtick で参照する path が公開側最新タグと同一内容（今回変えていない）なら、断片名と path を名指しして止める。これまでは同じ判定がリリース準備の確認段まで走らず、断片の書き直しのためにリリースが止まっていた
- 変更済みとして扱うのは、staged で変えた path と、HEAD の内容が公開タグと違う path。作業ツリーだけの編集は commit に入らないので変更済みとしない（帰属判定の共通 helper に staged だけを見るモードを足した）
- 最新タグは公開リポジトリ（`FF_RELEASE_CHECK_PUBLIC_URL`、既定は ff-dev-toolkit の公開リポジトリ）の ls-remote で決め、公開側 clone（`FF_RELEASE_CHECK_PUBLIC`）がそのタグを持てば clone で、無ければそのタグだけを一時領域へ取得して照合する。公開リポジトリへ届かない回は clone の最新タグで照合し、どちらも引けない回は「断片未検査」として commit へ進まない側に倒す。断片に path 形の参照が無ければ取得しない
- knowledge-lookup が `ACE_PLAYBOOK_PATH` と記録済み配置（AGENTS.md / CLAUDE.md / docs/MASTER.md に書かれた PLAYBOOK.md のパス）を読むようにした。Playbook の実体を docs-template 配下に置くリポジトリで「Playbook なし」と誤報告しなくなる。`--resolve-playbook` で解決結果だけを出せるようにし、/ace-curate・/ace-refine の「配置先の解決」も同じ関数を使う。
- Grok Build の Stop が、チェーン末尾でないターンでも振り返りの継続を要求しなくなった。`hooks/retrospective-chain-tail.mjs` が updates.jsonl（境界は user_message_chunk、実行痕跡は tool_call の rawInput）と chat_history.jsonl（tool_calls の arguments は JSON 文字列）を、これまでと同じチェーン末尾判定へ正規化する。質問、通知、tool_call_update の出力、引用だけのコマンドは無音で終わる。コマンド位置の pr merge、利用者の /retrospective、ace-curate / merge-cleanup / retrospective の SKILL.md を read_file したターンだけ継続する。隣接する user chunk が末尾コマンドを分けていても、連結して復元できるときは継続する。途中の断片がまだコマンドでなくても、末尾コマンドの接頭辞である間は連結を続ける。接頭辞でない連結は新しい断片だけを境界にする。Codex の model 付き Stop は従来どおり無音のまま。
- ホスト別の補足 `skills/retrospective/references/auto-trigger.md` を、この Stop が Claude 互換入力で走る実測に合わせた。古い grok CLI で plugin hook が discovery のみだった記載は README のプラットフォーム表に残している。

### ドキュメント

- README「AI仕様駆動開発2.0の入口」の「設定のない既存プロジェクトは従来動作を維持する」に、設定ファイルがなく生成管理情報（`.asdd/managed.json` または `.asdd/apply.lock`）だけが残る状態は設定なしではなく、v0.155.0 以降は不正設定として扱う例外を追記しました。完了状態の報告も、方法論と同じ「初期構築が完了」「実装可能」「利用・公開可能」「配布・公開完了」の 4 つにそろえました
- README のスキル表に `asdd-init` と `asdd-work` を追加し、見出しの件数と表の行をそろえました。書籍の部の番号を第3部（公式実装リファレンス）に直しました
- `asdd-init` の完了報告を方法論の 4 つの到達点に分けました。「配布・公開完了」は `--check` では判定せず、対象の版・配布先・実際の利用経路で反映を確認できたときだけ報告し、配布しない構成では判定対象外と明記します
- `validate-docs` の 2.0 の段階判定も同じ呼び名にそろえ、「配布・公開完了」は文書から判定できないため対象外であることを明記しました
- 収録スキル数の整合検査に、README のスキル表に並ぶ名前と実際のスキルの集合を照合する検査を追加しました。表に行を足し忘れたとき、実体の無い名前の行が残ったとき、表を読み取れないときに赤になります

## [0.155.0] - 2026-10-18

### 修正

- Windows の Git Bash でドライブ付きのプラグインパスから ACE ゲートを実行すると、probe を相対パスと誤認して停止する不具合を修正。スクリプトの物理ディレクトリから解決する。
- `knowledge-commit` が件名 hook に拒否された場合、出典 PR / ブランチから Issue 番号を解決し、`knowledge` / `chore` / `docs` の候補を同じ hook で検証するように修正。解決した Issue/type は ACE と観測台帳の合流 commit まで保持し、従来の件名が通る場合の出力と、解決できない場合の rc 4 停止を維持します。
- merge-cleanup が取り残された `worktree-agent-*` ブランチを、worktree 未使用・マージ証拠・同名リモート ref の不存在を確認して削除する。dry-run でも候補と保留理由を表示する。
- PR 本文の Markdown 見出しだけにフォローアップの検出語がある場合、宣言漏れとして拒否しない。本文中の宣言と Issue 参照の照合は維持する。
- zsh の同じ呼び出しで直前に代入した一覧変数を未引用の引数へ渡す形を事前停止し、値不明の scalar 警告は維持する。
- Claude Code 対応経路で一意な単一パイプの終了コードをログ経由へ書き換え、全ガードで再検査する。未対応ホスト・曖昧な形・競合は従来どおり停止する。
- ASDD 2.0 の `.asdd/config.json` だけを削除して生成管理情報（`.asdd/managed.json` / `.asdd/apply.lock`）が残った状態を、`asdd-init --check` が従来環境としてエラーなしで通し、無効にしていた振り返り・ACE などの任意 Hook が従来動作で再び動き出す不具合を修正。この状態は不正設定として扱い、`--check` は非 0 で復旧方法を示し、任意 Hook は診断を出して停止する。復旧は、履歴から設定を戻すか、合意した設定で `asdd-init` を再適用する。従来構成へ戻す場合は生成物を確認してから `.asdd/` ごと外す。

### ドキュメント

- ネイティブ委譲の役割配分・タスク単位レビュー・共有資源のブリーフ契約を追加し、モデル継承と明示指定優先を維持。
- 並列実装の見積もりを担当別の実装・レビュー修正・統合へ分け、壁時計との混同、係数の二重適用、既存成果物の再計上を防ぐ手順を追加。
- アプリの隔離worktreeでPR headから退避し、switchなしcleanupとdetached HEADからの知見記録を進める手順を明記。

## [0.154.1] - 2026-10-17

### 修正

- 全件・明示 suite の起動時に、resource 呼出用の非空の `FF_DEV_TOOLKIT_ROOT` の継承を検出して検査前に停止する。変数名と `env -u` による解除方法を案内し、値は表示しない。隔離 fixture が親の実体を参照して起きる偽の失敗を防ぐ。
- エラー処理の兄弟文書で Winston へ共通 Logger 専用の引数を渡す誤りを直し、構造化した元エラーと requestId を記録する。開始・成功・失敗ログからメールアドレスと未取得 ID を除き、同梱スキルの未知エラー・ログ項目・本番フォールバックの説明も正典に揃える。

## [0.154.0] - 2026-10-17

### 変更

- `docs-template/05-operations/deployment/` に SBOM の運用文書 `sbom.md`（SBOM を依存関係から自動生成する成果物として扱う生成・保存・利用の手順）と、外部連携のキー一覧の運用文書 `key-inventory.md`（人が運用事実を確認して書く管理文書のテンプレートと運用ルール）を追加した。どちらも初期セット・必須ゲートには含めず、`docs-template/MASTER.md` の品質・セキュリティの節から相互に参照する 2 文書を一緒にコピーする案内と、`DEPLOYMENT.md` の構成表・検索クエリマッピングから到達できる
- `docs-template/03-implementation/PATTERNS.md` の §3「エラーハンドリング」の本文を新設の `03-implementation/ERRORS.md`（`AppError` 階層・`ErrorCategory`・`normalizeExternalError()` の正典）へ移し、§3 を索引にした。`/init-docs` の初期セットに `ERRORS.md` を加えて 21 ファイルにし、FALLBACK.md・CONVENTIONS.md・INTEGRATIONS.md・VALIDATION.md・TypeScript 雛形・`.github` のエラーハンドリング skill / agent などの参照を `ERRORS.md` へ張り替えた
- `docs-template/03-implementation/INTEGRATIONS.md` を 800 行以下へ分割した。AI 開発ツール（Claude Code / GitHub Copilot / Cursor）の設定例を新設の `03-implementation/AI_TOOL_INTEGRATION.md`（初期セット外）へ、統合テストのモック注入例を `04-quality/TESTING.md` §3「外部サービス統合テスト（モック注入）」へ移した
- 公開方法論リポジトリ側の `docs-template/` で先行していた `MASTER.md` / `PATTERNS.md` / `TESTING.md` / `DEPLOYMENT.md` の追記を同梱版へ統合した。`MASTER.md` の文書サイズの閾値には、ACE Playbook は件数由来の行数上限を優先して固定の行数では分割しない、という行数の例外を新しく加えた（分割レイアウトでは `playbook/` 配下のカテゴリファイルが対象で、索引は行数監視の対象外）。あわせて Playbook の Frontmatter の例外を、単一ファイル・分割のどちらのレイアウトでも成り立つ書き方に整理した
- `docs-template/03-implementation/FALLBACK.md` のフォールバック禁止カテゴリ「上流の恒久的な拒否」を専用クラスを持たない 4xx（400 / 422 等）に限定し、適用判断ガイドの表へ同じ行を加えて「DB/API通信エラー」行を一時障害（5xx / 429 / ステータス不明）に限定した。`INTEGRATIONS.md` の一括メール送信の例には、宛先が 1 件でも不正だとチャンク全員が 400 で失敗することを明記し、突合キューへチャンク番号と上流のステータスを渡して 400 と 413 を区別できるようにした

### 修正

- エラー処理テンプレートで原因不明の外部エラーをフォールバック禁止にし、AWS SDK v3 / Got の HTTP ステータス判定、元の cause 保持、明示的な本番環境だけのフォールバック、決済テストのモック固定と失敗例を整備。
- 標準タイムアウトと DynamoDB 固有のスロットリングを区別し、同梱スキル・兄弟文書と Logger の unknown 受け取り契約も正典へ揃える。
- 同梱の docs-template/05-operations/DEPLOYMENT.md の変更履歴に残っていた裸の URL をリンク記法に改め、Markdown の bare URL 検査（markdownlint の MD034）で拒否されないようにした

### ドキュメント

- Git Workflow ステップ6 に、レビュー起動前に待ち時間の準備作業（PR 本文・完了報告の下書き、AC の取得、参照文書の確認）を列挙し、起動と同じメッセージで着手する規定を追加しました。準備が尽きた後は状況報告だけのターンを重ねず、完了通知で再開します。`multi-review` スキルの手順 2 にも同じ趣旨の 1 文を置いています。

## [0.153.0] - 2026-10-17

### 修正

- 公開リポジトリの週次 run-all（`weekly-public-run-all`）が ubuntu ランナーへ apt で zsh を入れ、preflight でも zsh の実在を要求するようにした。ランナーイメージは zsh を同梱しないため、`guard-zsh-glob` suite の実 zsh 検証（Z 系の NOMATCH 実測と X 系の equals / scalar の実シェル検証）が検査単位の skip になり、週次 CI では一度も走っていなかった。zsh の導入に失敗した回は suite の skip へ黙って倒れず、その step と preflight の赤になる（報告: https://github.com/feel-flow/ff-dev-toolkit/issues/131 ）

### セキュリティ

- 同梱 MCP サーバー（spec-docs）の依存を更新し、修正版が公開されている脆弱性 5 件を解消した: proxy-addr を 2.0.7 から 2.0.8 へ（GHSA-jqcg-44mw-7w3h、critical、修正版 2.0.8 以上）、source-map-js を 1.2.1 から 1.2.2 へ（GHSA-68fv-2mgg-jv7q、high、修正版 1.2.2 以上）、@modelcontextprotocol/sdk を 1.30.0 から 1.32.1 へ（GHSA-6qxp-vccf-f47h、high、修正版 1.31.0 以上）、smol-toml を 1.8.0 から 1.9.1 へ（GHSA-r4xh-jqrq-34v2、moderate、修正版 1.9.0 以上）、katex を 0.16.47 から 0.18.10 へ（GHSA-238p-pmpm-9mq7、low、修正版 0.18.2 以上）。更新後の `npm audit --package-lock-only --omit=dev` は 0 件
- proxy-addr / source-map-js / @modelcontextprotocol/sdk は依存元の宣言範囲内で更新した。smol-toml は markdownlint-cli2 0.23.3（最新）が脆弱な 1.8.0 を厳密指定し、katex は markdownlint が使う micromark-extension-math 3.1.0（最新）が 0.16 系だけを宣言しているため、どちらも上位版の更新では解決しない。そこで package.json の overrides を原因の依存元配下に限定して置いた（markdownlint-cli2 配下の smol-toml を 1.9.0 以上へ、micromark-extension-math 配下の katex を 0.18.2 以上の 0.18 系へ）。markdownlint の Markdown 解析と TOML 設定の読み込みが更新後も動くことは実測で確認している。上流がそれぞれ修正版を引くようになったら（markdownlint-cli2 が smol-toml 1.9.0 以上を指定する、micromark-extension-math が katex 0.18.2 以上を許す）overrides は外せる
- 今回更新した依存のうち配布バンドル `mcp/dist/index.js` に含まれるのは @modelcontextprotocol/sdk だけである（SDK が使う ajv や zod なども同梱されるが、今回の更新で版は変わっていない）。SDK から同梱されるのはサーバー側と共通部分のモジュールで、勧告の対象である OAuth クライアントのモジュールは配布物に含まれないが、SDK の更新を取り込むため dist を再ビルドして更新した。proxy-addr（stdio-only の配布物では読み込まれない HTTP サーバー経路）と、開発時のみ使う source-map-js / smol-toml / katex は配布物に含まれない
- 開発依存の braces（markdownlint-cli2 の globbing 経由）には高深刻度の勧告 GHSA-vfj7-8cjw-p6xm が出ているが、修正版が公開されていない（最新版 3.0.3 が影響範囲に含まれる）ため残している。配布物には含まれず、lint 対象のパスを指定するのはリポジトリの開発者自身である

## [0.152.0] - 2026-10-16

### 追加

- `finish.sh precheck` に `--gate-record` を追加し、別の checkout（WSL の clone など）で回したゲートの記録ファイルのパスを渡せるようにしました。照合は `check-merge-freshness.sh` の新しい `--record-from-other-checkout` で行い、記録のブランチ名だけを照合から外します。一致は記録の `COMMIT` が PR の先端と同じで、`STATUS=pass`・`DIRTY=no`・そのコミットが手元に実在するときだけで、`COMMIT` が先端と食い違えば従来どおり不一致で止まります。読めないパスは名指しで止まり、既定の記録へは戻りません。既定パスや `FF_GATE_RECORD_FILE` の記録には従来どおりブランチ照合を掛けます。

### 変更

- 週次 public run-all ワークフローが参照する actions/setup-node を v7.1.0 の commit SHA へ更新した
- 同期整合の suite（sync-sha-contract）に、開発元リポジトリの同期提案 hook が、公開対象を変えたのに CHANGELOG 断片を含まない PR のマージをその場で通知し、判定材料が取れない回は「判定不能」と書くことを検証するケースを追加しました。公開 checkout では従来どおり対象外として skip されます。

### 修正

- ACE Playbook 整理の不変条件検査スクリプト（check-refine-invariants）が、PLAYBOOK.md・カテゴリ別ファイル・アーカイブ・PATTERNS.md のいずれかが CRLF 改行のときにエントリ見出しを 1 件も認識できず、全エントリを「見出しが無い」として失敗していた問題を修正した。Git for Windows の既定（core.autocrlf=true）で checkout した導入先で、/ace-refine 適用後の検証が赤になっていた。読み込み時に改行を LF へ正規化するようにし、LF の入力では挙動を変えていない
- `knowledge-lookup.sh` が Windows の Git Bash で極端に遅く、約 350 件の観測台帳に対する `--promoted-open` が `--offline` の有無にかかわらず 6 分を超えていた問題を修正しました。原因は gh の呼び出しではなく、出力ループがエントリごと・メタ値ごとに `awk` / `tr` / `sed` を起動していたことで、Git Bash（MSYS）ではプロセス起動 1 回に 0.1 秒以上かかります。メタ値を awk 1 回でまとめて取り出し、Issue 列の分割と state の照合を bash の組み込みだけで行うようにしたことで、同じ台帳で約 2 秒になりました（WSL では 8 秒から 1 秒未満）。出力は変更前とバイト一致します

## [0.151.0] - 2026-10-14

### 追加

- grok CLI で ff-dev-toolkit の hooks を発火させる生成スクリプト `scripts/grok/sync-hooks.sh` を同梱した。grok は plugin の hooks を認識するだけで実行しないため、プラグインの hook 登録（hooks.json）を global hook ファイル `~/.grok/hooks/ff-dev-toolkit.json` へ展開する。プラグインを更新したら再実行する。`--check` で展開が最新かを確かめられる
- grok が hook 入力に渡すツール名（`run_terminal_command` など）を Claude Code の名前（`Bash` など）へ写すシム `scripts/grok/hook-shim.sh` を同梱した。展開した hook はこのシム経由で起動するので、Bash ガードが grok 上でも発火する
- multi-review のホスト委譲を Codex / grok ホストへ広げた。`--delegate-to-host=codex-cli` / `--delegate-to-host=grok-cli` で、ホスト自身のレーンを CLI 起動ではなくホストのサブエージェント（Codex は spawn_agent、grok は spawn_subagent）で走らせる。引数なしの `--delegate-to-host` は従来どおり claude-code
- `--route full` に `--delegate-to-host=codex-cli` などのホスト指定 を添えると主がホストのレーンになり、副（クロスレビュー）は別モデルのレーンになる
- grok セッション内で grok-cli レーンが失敗したとき、`--delegate-to-host=grok-cli` で再実行するコマンドを案内する
- 配置済みの `scripts/codex-review.sh`（互換シム）が、grok CLI の導入実体（`GROK_HOME`、既定 `~/.grok` の `installed-plugins/ff-dev-toolkit-*`）も解決候補にする。`FF_DEV_TOOLKIT_ROOT` を export しなくても grok だけで導入した環境でオーケストレータが見つかる。Codex / Claude の plugin cache と横断して版の最大を選び、同じ版なら Codex、Claude、grok の順で優先する。サイドカーより先に見る点は従来の cache と同じ
- 導入先の更新手順: シムの内容を pin している導入先は、toolkit 更新後に setup を再実行してシムを置き直し（skill から起動する場合はその実行部、grok だけの環境では `bash "$(ls -d "${GROK_HOME:-$HOME/.grok}"/installed-plugins/ff-dev-toolkit-* | tail -n 1)/scripts/setup-multi-agent.sh"`）、pin（シムの内容ハッシュを固定するテストなど）を新しい内容へ更新する

### 修正

- `workflow-doctor` の検査 9（特定 CLI のレビューを常に必須にする旧文言）が、「素の `codex exec` を自分で組み立てない … stdin が TTY でない場合はリダイレクトが必須」のように、シェルのリダイレクト（stdin を /dev/null へつなぐ code span）への「必須」の注記が CLI 名・レビューの語と同じ行に並ぶ行を FAIL にしていた誤検知を直した。リダイレクト記号・パイプ・アンパサンドで始まり空白を含まない code span への「必須」は注記として行から取り除いてから判定する。同じ行に並ぶ本物の常時必須（「Codex レビューは必須（stdin のリダイレクトが必須）」）や、英字で始まる「`codex` 必須」、リダイレクトで始まるが空白を含むコマンド全体への必須指定は従来どおり FAIL にする
- `workflow-doctor` の検査 9（特定 CLI のレビューを常に必須にする旧文言）が、現行の契約どおりの文言を FAIL にしていた誤検知を直した。漢字表記の「在れば」「有れば」を条件として扱い、`@copilot` の `@` 記号への「必須」の注記は行から取り除いてから判定する。注記と同じ行に書かれた本物の常時必須（「Copilot レビューは必須（`@` 必須）」）や、「`@codex` 必須」、素の「のみ」による限定は、従来どおり FAIL にする
- `multi-review.sh` の `--route fast` / `--route full` が `--cli` / `--perspective` などの併用を拒否するとき（exit 2）、何も実行していないことと、`.review-results/` に残っているのは前の実行の結果であることを併せて表示するようにした。レーン指定を拒否したときは、部分再検証の形（`--route none` に `--cli` と `--perspective` で対象を絞る形）も示す。拒否の直後に残った結果を今回の結果として読み違えるのを防ぐ。部分再検証の手順書にも、`--route fast|full` と併用しない旨を足した
- 決定木の静的検査 `route.sh --check` が、mawk を既定の awk とする環境（Debian / Ubuntu など）で葉を 1 件多く数え、「葉が 51 件で上限 50 を超えています」で失敗していたのを直した。答えの一覧を作る代入が mawk では初回から空の答えを先頭に入れていた。葉の件数と上限は変わらない

## [0.150.0] - 2026-10-13

### 修正

- `guard-zsh-glob` suite が zsh の無いホストで出していた equals / scalar の実シェル検証の skip を、行頭の `○ skip`（suite 全体の skip）からインデント付きの検査単位 skip へ直した。従来は zsh 不在の Linux ランナーで約 200 件の検査が走ったあとに suite 全体が skip と数えられ、公開リポジトリの週次 run-all が許容名簿に無い skip として赤になっていた（報告: https://github.com/feel-flow/ff-dev-toolkit/issues/131 ）。ヘッダの `run-all-required` 宣言にも、suite 全体の skip 経路が jq 不在だけであることを明記した
- `scripts/knowledge-commit.sh add`（`finish.sh knowledge-commit add` 経由を含む）が、stage 対象の `PLAYBOOK.md` の Changelog「`#### カウンター更新`」配下に `Helpful +1` を含むのに 1 行 1 ID の契約形（`- ACE-X: Helpful +1（理由）` / `- ACE-X: Helpful +1 ×N（理由）` / `- ACE-X: Helpful +1 — 理由`）でない行があると、その行番号を名指しして exit 1 で止まり、stage も保留記録も作らない。従来は複数 ID を 1 行へ束ねた行がリリースの全件ゲート（`jev-adapter` の実 PLAYBOOK 検査）まで届いて初めて赤になっていた。`## Changelog` が無い・追加 / カウンター更新の行が 1 件も読めない PLAYBOOK は判定不能として exit 2 で止まる（Jev の評価セット生成器 `build-ace-eval-sets.ts` と同じ判定。判定の shell 再現は `scripts/lib/playbook-changelog-functions.sh`、両者の一致は `tests/jev-adapter` H23 が固定する）
- `/ace-curate` の `SKILL.md` / `references/curate.md` と `plugins/ff-dev-toolkit/docs-template/05-operations/deployment/ace-cycle.md`「3b. Changelog の更新」に、カウンター更新の 1 行 1 ID の契約形を明記した

### ドキュメント

- `docs-template/05-operations/deployment/git-workflow.md` の「AIに渡す前の確認ポイント」に 4 つ目「前提の鮮度」を追加した。起票から時間が経った Issue に着手する前に、本文が名指しする経路・ファイル・部品・外部の決定を今の実装と照らし、食い違えば作り始める前に扱い（閉じる・範囲を変える・AC を直す）を確かめる

## [0.149.2] - 2026-10-11

### 修正

- `/merge-cleanup` の通常実行が、既に消えた head ブランチにも削除 push を試みていた。消えた ref への削除 push も pre-push hook を起動し、git は更新する ref が無いので hook へ空の stdin を渡すため、導入先の「削除だけならスキップ」判定が効かず、pre-push のフルゲート（実測で約 10〜12 分）が走っていた。削除 push の前に `--dry-run` と同じ判定（`git ls-remote --exit-code`）で ref の実在と OID 一致を確かめ、ref が無い・OID が違う・照合できないときは push しないようにした（照合の失敗は「消えた」と推測せず失敗として記録する）。報告: https://github.com/feel-flow/ff-dev-toolkit/issues/137
- 削除 push の環境に `HUSKY=0` を足した（従来は `SKIP_SIMPLE_GIT_HOOKS=1` だけで、husky の導入先では pre-push の本体が走っていた）。`/close-issue` の precheck（`finish.sh precheck`）が生成する merge コマンドの削除 push にも、同じ `SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0` を付けた

## [0.149.1] - 2026-10-10

### 修正

- 同梱レビューシム `scripts/templates/codex-review.sh` のコメントが、上流の ACE エントリを裸の ID（2 箇所）で引いていた。シムは導入先の `scripts/` へ byte identity で配置されるため、導入先の ACE citation gate から「自分の Playbook の未解決引用」に見え、しかも導入先ではコメントを直すと identity 検査が赤になって直せなかった。2 箇所を「ff-dev-toolkit 開発元の ACE Playbook」と明示し、経緯は導入先から辿れる公開リポジトリ（https://github.com/feel-flow/ff-dev-toolkit ）の固定 SHA permalink で指す形へ改め、ID リテラルを本文から外した。導入先は `setup-multi-agent.sh` で shim を更新した後、0.149.0 の shim 用に置いていた凍結例外を外せる。配置後の shim に裸の ACE ID が戻ると `tests/review-wrapper-shim` が赤になる

## [0.149.0] - 2026-10-07

### 追加

- `/workflow-doctor` が見る契約を「スコープ外の判定順」1 つから広げた。入口文書の旧文言は契約表（`scan_contract` の 1 行 = 1 契約）で検査し、検査 8（Draft PR で作る指示。「Draft にしない」等の否定文は除く）・検査 9（特定 CLI のレビューを常に必須にする行と、入口文書が条件なしで指示するレビュー用の `npm run` script がそのリポジトリの package.json に無いこと。同じ行に条件を書いた参照は数えない）・検査 10（CLAUDE.md と AGENTS.md の契約語のパリティ）・検査 11（自分が author の open な Draft PR の残存。`knowledge:` の ACE PR は除外）を足した。既存の検査 1〜7 の判定と出力は変えていない
- 診断の最後に提案を出すようにした。スクリプトは検査中に実測した事実から `SUGGEST` 行（検査番号・提案・実測した根拠の 3 欄）を SUMMARY の直前に出し（例: package.json に無い `npm run code-review:codex` → そのリポジトリに在る `scripts/codex-review.sh` か `/multi-review`）、根拠が無ければ「提案なし」を明示する。SKILL.md はホストがリポジトリの文脈と合わせて提案を最大 3 件（根拠・変更案・適用先）に絞る手順を持つ。SUGGEST は件数にも終了コードにも数えない
- PreToolUse の `hooks/guard-pr-followup.sh` が `gh pr create --draft` / `-d` / `--draft=true` と `gh pr ready --undo` を抜け道付き deny で止めるようになった（契約は「通常 PR として作る」）。人の確認待ちという理由がある Draft（ACE の自律フロー等）はコマンド先頭の `FF_PR_DRAFT_ACK=1` で通す。`FF_DEV_TOOLKIT_SKIP_PR_FOLLOWUP_GUARD=1` はこの検出も含めて止める

### 変更

- 内部検査 `plugin-description-enumeration` の非列挙許容名簿に ff-privacy-check を追加した（単一スキルを「1 コマンド」として説明する書き方を許容する。公開物の挙動は変わらない）。

### 修正

- テストランナー自身の検査（`tests/run-all/verify.sh`）の計時ケースが、全件ゲートの中で揺れて赤になる問題を直した。原因は CPU 負荷ではなく壁時計の巻き戻しで、WSL2 は時刻同期で壁時計を 0.2〜0.7 秒ずつ戻すため、`sleep 1` を挟んだ `date +%s` の整数差が負荷の有無にかかわらず 240 回中 4 回 0 になっていた。経過秒の検査に使う疑似 suite を 2 秒にして、「1 秒以上」の判定を緩めずに余裕を取った。「並列実行の方が逐次より短い」という所要時間の比較は、疑似 suite が書く開始・終了の記録から数えた最大同時実行数（並列 2 本・逐次 1 本）の判定へ置き換えた。2 本目の開始を 1 本目の終了前に揃える待ち合わせを入れたので、負荷で起動が遅れても判定は変わらない。
- macOS（`/bin/bash` 3.2）でリリースの gate 段が止まらないよう、bash 4 以上でしか成立しない検査（`retrospective-stop-hook` の壁時計の巻き戻しの再現、`skill-drift-check` のサブシェル数の検査）の skip 理由文を「bash 4 以上でだけ成立する検査のため未実行」にそろえ、bash 版限定の skip として扱うようにした。bash 4 以上の環境では従来どおり実行される。
- `check-category-size` が旧テーブル形式の Category 行（`| 項目 | 値 |` の表に置く `| **カテゴリ** | … |`）を数えず、その形の Playbook で `/ace-curate` のブロック上限ゲートが rc=2 で毎回止まっていた。Category 行のラベルとして `Category` / `カテゴリ`（どちらも `**` 強調可）を受けるようにし、`ace-abstraction-report` も同じ定義を使うようにした。Category 行を解析できないブロックがあるときは、最初の 1 件で止めずに全件を ACE ID と行番号で名指しする。
- ACE スクリプト共通の HTML コメント空白化（`blankHtmlBlockComments`）が、インラインコードの中に書いたコメント開始記号をコメントの開始と見なし、ずっと後ろのコメント終端（`ACE INSERTION POINT` のマーカー等）と対にして間の行をまとめて空白化していた。巻き込まれたフェンスの閉じ行も消えるため、`check-category-size` は無関係な位置を「閉じていないコードフェンス」と名指しして rc=2 で止まっていた。コメントの検出を左から 1 回の走査（同じ行の同じ長さのバックティック列で閉じるコードスパンを先に飛ばし、エスケープされたバックティックは開始と見なさない）へ置き換え、`ace-refine-report` の例外宣言の判定と PATTERNS.md の収載判定も同じ関数を使うようにした。
- ACE スクリプトが Playbook のカテゴリファイルを探すとき、`playbook/` の直下だけを見ていた。カテゴリをサブディレクトリへ分けた導入先では、そのエントリが件数ゲート（`check-category-size`）・frontmatter 同期・refine / reuse レポートから黙って漏れ、エラーにならず rc=0 の偽の緑になっていた。共通の探索 `discoverPlaybookSubfiles` をサブディレクトリまで辿るようにし、名前が `archive` / `_archive` のディレクトリ（退避先）と `.` 始まりのディレクトリは深さを問わず辿らない。形式ゲート `check-entry-format` は独自の列挙をやめて同じ探索を使い、件数ゲートが数えるのに形式と ID の一意性を誰も検査しないエントリを作らない。`/knowledge-lookup` も同じ範囲で引き、`--include-archived` では `_archive/` も返す。

## [0.148.1] - 2026-10-05

### 修正

- プロセス起動の遅い Windows（Git Bash）で hook が登録 timeout を超えないようにした。`check-skill-drift.sh` は判定と値の抜き出しを bash の組み込みへ移し、外部コマンドの起動がプラグインとスキルの件数に比例しなくなった（実機の Windows で 62.7 秒 → 1.0 秒、出力は同じ）。`check-review-roster-drift.sh` も版の写しごとの判定を組み込みへ移した（3.6 秒 → 2.1 秒）。
- レビューの凍結ガード（`guard-review-in-flight.sh`）は、bash 5 以降では stdin を 1 MiB ずつまとめて読む。Windows で大きな Write（2.5MB）を判定するのに 16 秒かかって登録 timeout を超え、凍結を素通りしていた（修正後 6.8 秒）。
- `retrospective-stop.sh` と `decision-tree.sh` は、入力を上限の秒数内に読み切れず捨て読みした回に、入力を判定に使えていないことを stderr に残すようになった（これまでは黙って素通ししていた）。あわせて `retrospective-context.sh` も含めた 3 本で、上限で切れたかを bash 4 以降の終了コード（128 超）でも判定する。壁時計の秒の差だけで見ていたので、時刻の同期で壁時計が動く WSL2 では 50 回中 2 回、上限で切れたのに捨て読みを飛ばし、書き手が SIGPIPE を受けていた。
- ASDD 設定の有無を確かめる hook 共通の判定（`asdd-hook-gate.sh`）が、git 管理外の cwd からルートまで遡ったときに `//.asdd/config.json` を検査しないようにした。Git Bash は先頭の `//` をネットワーク上の共有（UNC）と読むので、hook のたびに照会が走って遅くなり、ときどき設定ありと誤って判定していた。
- `knowledge-lookup` が観測台帳の Issue 列に含まれる注記を保持したまま各 Issue 参照の状態を解決するよう修正。`--promoted-open` は古い注記に含まれる状態ではなく、取得した状態で絞り込みます。
- テスト共有 fixture `tests/lib/asdd-gate-drain.sh` の `ff_asdd_big_payload` を 200,000 バイトから 100,000 バイトへ下げた。パイプバッファ（64 KiB）を超えている限り「stdin を読まずに抜ける hook」の検出力は変わらず、上限付きで読む hook（`retrospective-stop.sh` / `retrospective-context.sh` / `decision-tree.sh`）の node 不在経路が組み込みの `read -d ''` だけで読み切る時間が約半分（WSL の実測で 1.1〜1.5 秒から 0.55〜0.75 秒）になり、並行実行の負荷で 2 秒の上限を超えて書き手が SIGPIPE を受ける揺れが消える。hook 側を bash 5 の `read -N` へ寄せる案は、`-t` と併用すると 1 バイトずつの読みに戻って 3 倍弱の改善に留まることを実測して見送った。

## [0.148.0] - 2026-10-05

### 追加

- Added: producer-owned review evidence、先行レビュー順序・部分再レビュー系譜の共通検証を追加。consumer はレポートへ刻印せず ready を検証できる。
- Windows の Git Bash 上で動いているときだけ、WSL での利用をすすめる案内を出すようになった。セッション開始時の更新通知 hook が 1 日 1 回、理由と切り替え方を表示し（`FF_DEV_TOOLKIT_SKIP_WSL_NOTICE=1` で止められる）、全件ゲート `run-all.sh` も冒頭で WSL での流し方を案内する（実行は止めない）。Linux / macOS / WSL の中では何も出さず、判定のために外部プロセスを起動しない。

### 変更

- リポジトリの root に `.gitattributes`（`* text=auto eol=lf`）を追加した。`core.autocrlf=true`（Git for Windows の既定）の環境でも、作業ツリーとプラグインのインストール実体のテキストが LF になる。意図して CRLF にしている fixture は、fixtures ディレクトリの `.gitattributes` で `-text` にしている。既存の checkout は、未コミットの変更を commit か stash してから、リポジトリの root で `git rm -r --cached -q .` と `git reset --hard` を実行すると LF で取り直せる（untracked のファイルは残る。`git add --renormalize .` は index だけを直すので、作業ツリーの CRLF は残る）。

### 修正

- レビュー証跡の最終検証で、指定した出力先と証跡のレポート実体が一致することを確認し、別出力先から成功証跡だけを流用する経路を拒否。先行レビュー・部分再レビューの別出力先参照は維持。
- 同梱の spec-docs MCP が、Windows でも `docs/02-design/API.md` の形（`/` 区切り）でパスを返すようになった。従来は `list_docs` / `search` / spec 索引のパスがバックスラッシュ区切りになり、`list_docs` の prefix にツール説明の例どおり `docs/02-design/` を渡すと 0 件になっていた。Windows では、prefix を `docs\02-design\` の形で渡しても同じ結果になる。
- Windows（Git Bash）で native の jq.exe を使っているとき、終了コードの握り潰し・background の cwd・長時間ゲート・`.sh` 保存時の検査の各ガードが、警告も出さずに素通りしていた問題を直した。jq.exe は改行を `\r\n` で出すため、複数の値を改行でつないで取り出すと先頭の値が `Bash\r` になり、判定対象外として扱われていた。hook は取り込んだ値から `\r` を落としてから判定する。
- 同じ原因で、実績未記入の Issue を閉じるマージの停止が複数 Issue のうち最後以外を読み飛ばしていた点、decision-tree が UserPromptSubmit を記録しなかった点、マーケットプレイス自動更新が `--scope` に `\r` 付きの値を渡していた点、`route.sh --check` が誤って赤になっていた点、`triage-candidate.sh` の live PLAYBOOK fallback が常に失敗していた点、レビューの巡回上限の通過口 `FF_REVIEW_ROUND_ACK=1` が prompt の最後の行以外では効かなかった点も直した。
- background の cwd ガードが、Windows のドライブ付き絶対パス（`cd C:/x` / `cd 'C:\x'`）を相対パスの cd と誤判定しないようにした。
- Windows（Git Bash）で、レビュー走行中ガード（guard-review-in-flight）が、本来は許可するリポジトリ外への書き込みと `.review-results\` への書き込みまで止めていた問題を直した。Claude Code は Windows でパスを `C:\repo\x.md` の形で渡すため、相対パスと読まれて作業ツリー内の書き込みとして扱われていた。ドライブ付きのパス（`C:\x` / `C:/x`）を絶対パスとして扱い、区切りを `/` へ寄せてから判定する。
- 同じ原因で、`finish.sh` の precheck が自分の worktree を別の保持者と読み、Windows では毎回 `--delete-branch` を外したマージコマンドを出していた点、指示ファイルの読み込みバイト数の記録（record-instruction-bytes）が何も記録しなかった点、`triage-candidate.sh` の原則 glob が常に空振りしていた点を直した。checkout / restore ガードと PR follow-up ガードも、ドライブ付きのパスを正しく辿るようにした。
- レビュー走行中ガードが、出力先（`.review-results`）の中から `..` でツリー内へ戻るパスへの書き込みを、出力先への書き込みとして通していた点を直した（Windows に限らない）。あわせて Windows では、引用符なしの `C:\x`（bash は `C:x` という相対パスとして扱う）や、大文字小文字だけが違うツリー内のパスを、ツリー外として通さないようにした。
- `/check-plugin-versions` が Windows の Git Bash でも各プラグインの参照版を取得するようになった。従来は Git Bash が jq へ渡す引数の `"/"` を Windows のパスへ書き換えるため、GitHub から取得するファイルのパスの区切りまでエンコードされ、全行が「確認不可」になっていた。
- Windows（Git Bash）で同梱のテストを回したときに、作業機へ副作用を残したり本物の gh を呼んだりしないようにした。`jev-adapter` と `merge-freshness` の「書けない先」を一時領域の中のパスにし（`/dev/null/…` が `C:\dev\null\…` として作られていた。Node へ渡すパスは `cygpath -m` で先に変換する）、`mcp` のテストは null デバイスを `os.devNull` で開く。`jev-adapter` の偽 gh を使う検査は、Node が本物の `gh.exe` を起動してしまう Windows では理由付きで飛ばす。`run-all` の hook 一括実行の検査は、Python を UTF-8 モードで動かし、Git Bash の `bash` を絶対パスで起動するようにした（素の `bash` は WSL の `bash.exe` になっていた）。
- `/pre-commit-check` の実行ビットの案内に、`core.fileMode=false` の Windows では `git update-index --chmod=+x` を使うことを足した。
- `finish.sh precheck`（`/close-issue`）が、PR 本文やレビュースレッドの本文が大きい PR で判定不能（`PRECHECK=undetermined`）にならなくなった。読み直した PR の比較とレビュースレッドの畳み込みで、JSON を jq の引数ではなく標準入力で渡す。Windows の Git Bash では 10KB を超える本文で `Argument list too long` になっていた。
- 同梱の週次 CI 健全性判定の回帰テストに、schedule と workflow_dispatch の両方の実行履歴が 140KB を超えても判定が成立することの検査を足した。大きな fixture はファイルで渡す（環境変数 1 つにも引数と同じ大きさの上限があるため）。
- `/ace-curate` と `/retrospective` の knowledge commit が、Windows の Git Bash で `%TEMP%` 配下の clone から実行したときに「パスがリポジトリの外です」で止まらなくなった。渡されたパスがリポジトリ内かどうかを、cwd の綴りではなく git の出力で判定する。
- 同じ判定で、checkout の中にある別の作業ツリー（linked worktree・submodule・入れ子のリポジトリ）のパスを、knowledge commit の `add` の時点で「パスがリポジトリの外です」として拒否するようになった。エラー文には、パスの作業ツリーとこのリポジトリの両方を出す。
- 同梱の回帰テストのうち Windows の Git Bash でだけ成立する検査が、Linux / macOS で出す skip の理由文を「Windows の Git Bash でだけ成立する検査のため未実行」にそろえた。リリース前のゲートはこの文言を OS 限定の構造的な skip として扱い、環境の不足による skip とは区別して止めない。
- `/check-plugin-versions` が Windows（Git Bash）で Claude Desktop のセッションを既定で検査するようになった。`%APPDATA%\Claude\local-agent-mode-sessions` と、MSIX 版のアプリが使う `%LOCALAPPDATA%\Packages\Claude_*\LocalCache\Roaming\Claude\local-agent-mode-sessions` のうち実在するものを読み、同じ実体の別名は 1 回だけ数える。これまでは macOS の置き場だけを見ていたため、Windows では「Desktop セッション保存先なし（検査対象なし）」の注記で終わっていた。
- Desktop セッションの置き場そのものが symlink（Windows ではジャンクション）のときも、中のセッションを検査するようになった。これまでは注記も出さずに 0 件で終わっていた。

## [0.147.0] - 2026-10-03

### 変更

- プラグイン説明検証で、manifestのrepositoryと一致するGitHub配布元を受け入れ、不一致は引き続き拒否する。

### 修正

- `scripts/workflow-doctor.sh` が「即座に GitHub Issue を作成」「Issue化して即続行」などの強制起票ルールを入口・Stop hookで検出する。CLAUDE.mdのスコープ外節は見出しの言い換えにも必須語を検証し、未導入として見逃さない。

## [0.146.1] - 2026-10-02

### 修正

- Bash ガードの集約入口 `hooks/run-bash-hooks.sh`: いずれかのガードが拒否した（`permissionDecision: deny` を返した、または終了コード 2 で止めた）とき、理由文の末尾に「この呼び出しは 1 つも実行されていない・同じ呼び出しの前段で作るつもりだったファイルや書き込みも存在しない・生成とガードに当たる反映を別の呼び出しに分けて再実行する」旨の 1 行を足すようにした。各ガードの理由文は違反の形と抜け道だけを示すため、前段（ヒアドキュメントや python で本文ファイルを作る部分）は走ったと思い込み、次の呼び出しで存在しないファイルを読みに行く往復が報告元の運用で繰り返し起きていた。確認（ask）・許可・警告だけのときは足さない。各ガードの判定は変わらない

## [0.146.0] - 2026-10-02

### 変更

- 同梱テスト `tests/changelog-fragments` の配線検査: 開発元リポジトリの GitHub Actions が週次だけになり PR トリガーの workflow が無くなったため、「checkout の直後に共有セットアップ action を呼ぶ」の確認対象を週次 workflow だけにした。あわせて、開発元リポジトリの workflow 定義に PR / push で起動するものが無いことを確かめる検査を足した（公開リポジトリと導入先では週次 workflow が無いので走らない）。導入先の挙動は変わらない

### 修正

- `/asdd-init` の `--check`: `features.multiReview=true` の要件から project の `.claude/agent-config.yaml` を外した。`multi-agent.sh` はこのファイルが無くても同梱の既定で動くため、写す必要の無いファイルを要求していた。代わりに `multi-agent.sh --task review --print-reviewers` が成立し、AI CLI を 1 つ以上検出でき、保存済みの主レビュワーがあればそれが導入済みであることを要件にする（CLI が 1 つも無い・主レビュワーが未導入のときは理由付きで errors を返す。設定の誤りやタイムアウトなど CLI 以外の失敗は「probe failed」として原因を名指しする）
- `setup-multi-agent.sh` の完了案内: 同梱の `agent-config.yaml` を丸ごと `cp` する案内をやめた。写すと plugin 内を指すコメントまで導入先へ入り、導入先のレビューで指摘されていた。既定のままならファイルは不要で、変えたいキーがあるときだけ、そのキーだけを書いた最小のファイルを置くよう案内する（project 側のファイルは同梱の既定と統合されず丸ごと置き換わるが、書かなかったキーは同梱の既定と同じ組み込み既定で動く）

## [0.145.0] - 2026-10-02

### 変更

- `/create-issue` の AI 工数の目安表に「ストア配布を伴うビルド番号 bump」の行を追加した。編集・レビュー・PR・マージ 0.3h と配布待ち（ビルド・アップロード・配布先の処理完了待ち）0.5h の 2 成分で内訳を書き、和が最小値 1.0h を下回るときは 1.0h を置く。既存の帯・閾値・最小値は変えていない

### 修正

- `multi-agent.sh` のレビュー失敗案内: `claude-code` レーンが利用枠切れで落ち、ホストが Claude Code（`CLAUDECODE=1`）のときは、同じ CLI の再実行や代替 CLI の案内より先に、`--delegate-to-host` で実行してから `--resume` を足して再実行する 2 段の手順を出すようにした。Claude Code 以外のホストと他のレーンの案内は変わらない
- 利用枠切れの判定語彙に `weekly limit`（claude CLI の `You've hit your weekly limit`）を加えた。同じ告知文が claude CLI の標準出力の最初の行に出た場合も利用枠切れとして扱い、案内と同じ CLI の残りタスクのスキップに使う（「主担当のみで完了」の判定には使わない）
- 利用枠切れの案内文を「the CLI stderr says」から「the CLI output says」に改めた（標準出力側で検出した場合にも出るため）
- `/multi-review` の失敗時の手順から、ホスト委譲の節へ誘導する 1 行を加えた

## [0.144.1] - 2026-10-01

### 修正

- skill の description が 1024 文字、plugin の description が 500 文字を超えると claude.ai のマーケットプレイス同期が警告付きで除外する問題に対応しました。out-of-scope-issue の description を上限内へ短縮し、`skill-frontmatter` と `plugin-description-enumeration` が同じ超過を全件ゲートで赤にします（文字数はコードポイント単位）。

## [0.144.0] - 2026-09-30

### セキュリティ

- MCP サーバの推移的依存 fast-uri を 3.1.8 以上へ更新し、percent-encoded octets によるホスト正規化の不整合の勧告 GHSA-hrr3-gc8f-f4qj（影響範囲 3.0.0 から 3.1.7）を解消しました。

## [0.143.0] - 2026-09-30

### 追加

- `/create-issue` の `ff-effort` ブロックに配備の行 `effort_deploy`（誰がどこで反映し、成否を誰がどう確認するか。反映を伴わない変更は「なし（コードのみ・反映を伴わない）」）を必須項目として追加した。`/close-issue` は `effort-report.sh --deploy-check` で未記入を判定して完了報告へ 1 行で指摘する（マージは止めない）。集計器はこのキーを読まないので、既存 Issue の集計結果は変わらない（報告: https://github.com/feel-flow/ff-dev-toolkit/issues/126）

### 変更

- 工数の乖離率の帯を実測 234 件（5 導入先の合算・中央値 1.00 は帯内）で引き直し、下限 0.71 / 上限 1.40 から下限 0.50 / 上限 2.00 へ変更しました（`/close-issue` と `/retrospective` の references/effort.md、`scripts/effort-report.sh` の 3 箇所）。帯の外は「乖離の原因」の記録を必須にする線、2 倍超（上限超）は見積もりの前提を見直す線として役割を分けて書きました。次の再較正の発火条件（母集団の件数）は 468 件になります。

### 修正

- zsh ホストで未引用の `$VAR` を含む Bash 呼び出しの警告が、利用者の画面にしか出ない `systemMessage` だけでエージェントに届かず、同じ誤りで 1 往復を失っていた問題を直しました。`guard-zsh-glob.sh` を `PostToolUse`（`Bash`）にも登録し、同じ判定の未引用 scalar を実行後に `hookSpecificOutput.additionalContext` でエージェントの文脈へ返します。実行は止めず、未引用 scalar を含まない呼び出しには何も足しません。判定器の不在や走査の失敗でも止めず、`$` を含む呼び出しに限り未検査である旨を同じ経路で知らせます。
- `tests/run-all.sh` のゲート分の記録（`metrics/gate.tsv`）が、環境変数を隔離して本ランナーを再起動する suite の入れ子の回を 1 回ずつ積んでいた（全件ゲート 1 周で `explicit` 行が数十件増え、`gate_runs` が実回数を返さない）のを直しました。外側の実行が git dir に走行中マーカー（PID と開始時刻）を置き、祖先プロセスにマーカーを持つ回を入れ子として記録しません。手で suite を渡した明示実行は従来どおり 1 行記録します。
- `finish.sh knowledge-commit probe` が classic の branch protection の中身を見るようになった。`required_pull_request_reviews` / `required_status_checks` / `restrictions` がどれも未設定で、署名必須・読み取り専用（`required_signatures` / `lock_branch`）も無効な保護（force push の禁止だけ等）は `classic=protected-no-pr` とし、rulesets に `pull_request` type が無ければ `protection=unprotected` と判定して知見コミットを直 push で届ける。これらのどれかが設定されていれば従来どおり `protected`、中身を読めなければ `unknown`。
- `finish.sh knowledge-commit push` が classic 保護の拒否全般（`Protected branch update failed`）、必須チェック（`Required status check`）、push の制限（`not authorized to push`）による拒否も終了コード 3（`KNOWLEDGE_PUSH=protected`）として PR 経由へ切り替えるようになった。
- `/ace-refine` の結果不変条件ゲート `check-refine-invariants.ts` が、live として索引 `PLAYBOOK.md` 本体も走査するようにした（形式ゲート・refine レポートと同じ「索引 + subfile」の規則）。単一ファイル構成の PLAYBOOK で圧縮を `- Compacted:` に記録すると全 ID が「live に見出しが無い」で必ず失敗していた問題と、`- Archived:` / `- Merged:` の統合元が本体に残っていても検出されなかった空振りを解消した。エントリの区切りはレベル 1〜2 見出しでも止まるため、最後のエントリの本文に `## Changelog` 節が混ざらない。
- `finish.sh knowledge-commit` の書き込み口が、件名を組み立てた直後に stage・保留記録・commit より前にリポジトリの commit-msg hook（core.hooksPath / husky を含む）へ件名をドライランで通すようにした。Issue 番号必須などの hook に拒否されると、hook の出力（要求形式）を示して rc 4（`KNOWLEDGE_COMMIT=hook-rejected`）で止まる。`add` の拒否は stage も保留記録も作らないので、`discard` 無しで `--type` の再実行か手でのコミットへ移れる。hook の無いリポジトリの挙動は変わらない（報告: https://github.com/feel-flow/ff-dev-toolkit/issues/125 ）

### ドキュメント

- `/create-issue` の工数見積もり規定（`references/estimation.md`）に 3 件の規定を追加しました。レビュー対応分の補正元は、「設計判断を含むか / 着手時点で確定済みの判断を写すだけか」まで一致するものに限ります。規律・運用文書の PR で補正元が無いときは、「照合面の分」を積みます。実装や外部の挙動を述べる新しい主張を数え、照合で食い違いが出る見込み件数（既定は主張数の 1/3、暫定）に 1 件あたり 0.15〜0.6h を掛けます。その場合は「文言の再置換で済む」の既定を当てません。AI 工数の目安表には、文書同期・決定記録の docs Issue を「文書数 × 2〜5 分 + レビュー 2 系統の反映 20〜40 分」で積む行を足しました。決定 Issue に着手するときは、未決の論点数で AI 予定を見直す手順も加えています。

### セキュリティ

- MCP サーバの推移的依存 ip-address を 10.7.2 へ更新し、NAT64 local-use range を識別しない勧告 GHSA-2vr4-cq9g-pvrc（影響範囲 10.2.0 から 10.5.0）を解消しました。

## [0.142.0] - 2026-09-30

### 追加

- `scripts/finish.sh precheck` が、checks の待機の後（マージ直前）に PR のレビュースレッド（inline コメント。自動レビュー bot の指摘を含む）を GraphQL `reviewThreads` で全件読み、返信の無いスレッド（未 resolve・返信なし・起点が PR 作者でない）を `REVIEW_THREADS_UNANSWERED=` と `REVIEW_THREAD=` 行で列挙する。1 件でもあれば `PRECHECK=blocked`（rc 1）で止め merge コマンドを出さない。取得失敗・解釈不能は 0 件へ倒さず rc 2。`/close-issue` は手順 2c として各スレッドへ判定（この PR で直す / follow-up Issue / 退ける理由）を返信してから再実行する規定を持つ（bot の指摘を読まずにマージして follow-up の 1 サイクルが増える手戻りの対策）。

### 修正

- adapter-sandbox-contract の一時ディレクトリ削除が実 CLI の終了後の書き込みと競合しても、検査結果の終了コードを保ち、掃除できない場合は警告と残存パスを表示します。
- PR checks の待機中に一時的な通信エラーが起きても、checks の実際の状態を読み直して再待機します。失敗した check は名前を示し、状態を確定できない場合は判定不能として止めます。

## [0.141.0] - 2026-09-29

### 変更

- init-docs が初期セット 20 ファイルに続けて ACE の最小構成（PLAYBOOK.md / ace-cycle.md / ace-domain.md）も配置するようにした。初回 PR のマージ後に ace-curate をそのまま実行できる。ASDD 2.0 設定で features.ace が false のときは配置しない
- ace-setup は、エントリ 0 件の既存 Playbook（init-docs が作成したものを含む）を上書きせず、配置先に無い文書と AI ツール固有の設定だけを追加する。配置時に ace-cycle.md の Changelog をテンプレート自身の改訂履歴から初版 1 件へ置き換える手順と、配置後に同梱ゲートで導入を確かめる手順を加えた
- Playbook テンプレートの ADR 参照へ出典リポジトリを前置した（ff-dev-toolkit ADR-047 など）。導入先の ADR と同じ採番体系に見えていた

### 修正

- 導入直後のエントリ 0 件の Playbook が、同梱の同期検証（sync-playbook-frontmatter）と件数ゲート（check-category-size）で exit 2 になり、最初の ace-curate が手順どおりでは止まっていた。frontmatter のトップレベルに ace_entry_count: 0 の宣言があるときは 0 件を正常として扱い、件数ゲートは閾値の行まで出して exit 0 になる。宣言が 1 以上または欠落のまま見出しが 0 件の Playbook は従来どおり exit 2 で止まる
- ace-setup が配置する ace-cycle.md のトラブルシューティングに、件名へカテゴリを置く旧形式のコミットメッセージ例が残り、同じ文書の「4. コミット」と矛盾していた。「4. コミット」への参照へ置き換えた
- ace-setup が配置する文書から、配置されない文書（git-workflow.md / ace-autonomous.md / knowledge-management.md / BEST_PRACTICES.md）への角括弧リンクを、コピー元を示す案内テキストへ置き換えた。配置直後の導入先でリンク切れになっていた

## [0.140.0] - 2026-09-29

### 追加

- `scripts/effort-report.sh` の速度 4 指標のうち未配線だった `review_rounds_*` / `gate_minutes_*` を供給源へ配線した。`--issue-metrics N` はレビュー巡回カウンタの記録（`ff-review-rounds/`）からその Issue のブランチの異なる HEAD の個数を `review_rounds=` として、`tests/run-all.sh` が終了時に新設の `scripts/record-gate-minutes.sh` で記録する `metrics/gate.tsv` からゲート所要分の合算を `gate_minutes=`（回数は `gate_runs=`）として出す。`/close-issue` は `effort_review_rounds:` / `effort_gate_minutes:` として Issue へ書き戻し、`--format kv` は変更クラス別の中央値を実値または `(unmeasured)` で出す（`(unavailable)` は出さなくなった）。

### ドキュメント

- ACE サイクル運用手順の「4. コミット」と観測台帳の記録規則を、素の `git commit` の例から共通の書き込み口（`finish.sh knowledge-commit`）の手順へ改めた。検査用の合成 identity（`fixture` / `*@example.invalid`）の停止は書き込み口の中にありホストの hook には依存しないので、手で `git commit` を打つとどのホストでもこの停止を素通りする

## [0.139.1] - 2026-09-29

### 修正

- レビューの検証コマンドを passed / failed / skipped の機械可読行で記録し、統合レポートの各観点に未実施・未確認を明示する。read-only で実行できない検証を成功と扱わず、親担当の裏取りへつなぐ。

## [0.139.0] - 2026-09-28

### 追加

- Jev の知識候補選別を追加し、既存原則・新しい不変条件・単発実測・ノイズを区別して低確信時は人の判断へ戻すようにしました。

### 変更

- 観測台帳の対策 Issue 完了後に、現行の対策反映を照合して mitigated へ移す手順を追加。元 Issue と対策の所在を保持し、再発時の追跡先、旧台帳の移行と保留、観測回数を変えない扱いを統一。

### 修正

- 変異 selftest で未適用と検出力不足の診断を分け、変異注入の汎用規定を配布 TESTING.md から参照する形へ整理しました。
- PATH 固定テストの CLI 隔離を維持し、macOS のホスト git 障害時に Command Line Tools へ切り替える復旧方法を各テストへ明記。fixture のシステム git 直書きを検出し、走査不能・対象不在も失敗させる。
- bundle の工数見積もりと実績で共通の固定費を一度だけ計上し、子の実装分と分けて記録する規定を追加しました。
- zsh ホストで未引用変数が単語分割されない形を警告し、未引用の `=` 始まりの語を引用案・抜け道付きで停止する。既存 lexer を再利用し、bash ホスト・引用・代入・条件式・heredoc を除外する。

## [0.138.0] - 2026-09-28

### 追加

- シェルの値が別言語のプログラムへ届かずファイル本文が無音で変わる Bash 呼び出しを実行前に止める PreToolUse hook `hooks/guard-literal-write.sh` を追加しました（Bash 集約入口 `run-bash-hooks.sh` 経由）。止めるのは、`perl -i` の単一引用符プログラムに入ったシェル変数の綴り（`"$REPO"` が Perl 変数として空文字に展開される）と、perl / node が `$ENV{NAME}` / `process.env.NAME` で読む名前を同じ呼び出しが `export` せずに代入している形です。停止文は Write / Edit ツールか引用付き heredoc への書き換えを案内します。エスケープ済み・二重引用符のプログラム・export / 前置代入済み・引数や PR 本文の中の綴りは止めません。抜け道はコマンド先頭の `FF_LITERAL_WRITE_ACK=1`、無効化は `FF_DEV_TOOLKIT_SKIP_LITERAL_WRITE_GUARD=1` です。

### 修正

- 終了コード誤読ガードの `gate-exit-dropped` が、ゲートの終了コードを `rc=$?` で受けた後に同じ行で `rc=0; exit $rc` と上書きしてから参照する形を見逃していた問題を修正しました。消費・上書きを区間の実行順に判定するため、上書き後の参照は元の終了コードの消費として扱いません（`rc=${rc:-0}` や算術式の自己参照の再代入は従来どおり上書きとは見ません。`false && rc=0; exit $rc` のように短絡で実行されないことがある代入の後に参照がある形も、従来どおり消費として扱います）
- 閉じない引用符が 20 行に届かないままファイルやフェンスの終端に達したとき、その範囲の行が解析されず違反が見えなかった問題を修正しました。20 行で打ち切る経路と同じく、開いた行だけを 1 論理行として解析し、残りの行を個別に解析し直します
- README の終了コード誤読ガードの節に「意図して赤にする形」（ゲート直後の引数なしの `exit`、`set -e` 下でゲートの後に後片付けを置く形）と、その回避方法（`rc=$?` で受けて `exit $rc` で伝播させる）を追記しました
- guard 系のテスト（`tests/guard-*`）が、実行するシェルの環境にある解除用の環境変数（`FF_REVIEW_LOCK_OVERRIDE=1` / `FF_DEV_TOOLKIT_SKIP_*_GUARD=1` / 確認済みの印 `FF_*_ACK=1`）やテスト用の差し替え変数を引き継ぎ、「止める」はずの検査が黙って通って全件ゲートが誤って赤になっていた問題を修正しました。各テストは開始時に、検査対象の hook とその読み込み先が参照する `FF_*` / `CLAUDE_*` を hook の実装から抽出して取り除きます。ケースごとに明示して渡す値はこれまでどおり届きます
- 共通ライブラリ `tests/lib/adapter-env-isolation.sh` に、hook を検査するテスト向けの入口 `isolate_hook_env` を追加しました。取り除く変数の一覧を hook の実装から毎回組み立てるため、hook へ新しい環境変数を足しても一覧が黙って漏れません。自己テストは、すべての guard 系テストが hook を起動する前にこの入口を呼んでいることも照合します
- ASDD 設定の判定を含む hook を一時領域へ写して検査するときの共有ヘルパー `ff_asdd_copy_gate` / `ff_asdd_gate_rc`（`tests/lib/asdd-gate-drain.sh`）を追加しました。写した hook でも設定の検証本体まで同じ配置で置くので、「ASDD で hook が無効」の検査が判定不能の経路ではなく無効の経路を実際に通ります

## [0.137.0] - 2026-09-28

### 追加

- `/pre-commit-check` の手順 8 に実行ビット検査を追加した。staged された suite の `tests/*/verify.sh` と `hooks/*.sh` の index 側 mode を `git diff --cached --raw` で読み、100644 のまま stage されたファイルを commit 前に名指しで赤にする（全件ゲートの末尾に `not run (not executable)` が出るまで気付かない手戻りを防ぐ）。対象が無い回は「対象なし」、判定材料を取得できない回は「実行ビット未検査」と明示し、どちらも「違反なし」とは報告しない。判定は `tests/lib/exec-bit-guard.sh` の `exec_bit_scan` が担い、回帰 suite `precommit-exec-bit` が隔離 git fixture で固定する。
- 同梱 hook の `guard-exit-code.sh` と `asdd-hook-gate.sh` に実行ビットを付けた（起動は従来どおり `bash` 経由で、挙動は変わらない）。
- Bash ツールを動かすシェルが zsh のとき、`-` で始まる語の `=` より右に未引用の glob 文字（`*` / `?` / `[`）がある形（`grep -rn x docs --include=*.md`）を実行前に止める PreToolUse hook `hooks/guard-zsh-glob.sh` を追加しました（Bash 集約入口 `run-bash-hooks.sh` 経由）。zsh は既定の `NOMATCH` でこの語を必ず 0 件の glob として評価し、コマンドが実行されません。停止文は検出した語と引用した書き換え案（`--include="*.md"`）を出します。引用済みの glob・一般のパス glob（`ls *.md`）・`case` パターン・`[[ ]]`・`noglob`・heredoc 本文・bash ホストでは止めません。抜け道はコマンド先頭の `FF_ZSH_GLOB_ACK=1`、無効化は `FF_DEV_TOOLKIT_SKIP_ZSH_GLOB_GUARD=1` です。
- Write / Edit ツールで `.sh` ファイルを保存する直前に、同梱の静的検出器 3 本（`$VAR` 直後のマルチバイト展開 / `pipefail` 配下の `| grep -q` / 終了コードの誤読・握り潰し）を保存後の内容へ当てる PreToolUse hook `hooks/guard-shell-save.sh` を追加しました（matcher は `Write|Edit`）。保存前には無かった違反だけを抜け道付きで止め、既存の違反の持ち越しでは止めません。`.sh` なのに検出器を読めない・走査が失敗するなど判定できないときは理由付きで止めます。抜け道は hook の環境の `FF_SHELL_SAVE_ACK=1` です。Bash 経由の書き込みには届かないため、コミット前検査と全件ゲートの役割は変わりません。
- GNU / BSD で意味が変わる短オプション（`stat -f` / `date -r`）を `||` の先頭側に置き、後ろの腕で同じコマンドの別方言へ倒す形を、tracked な shell ソース全体で静的に止める回帰 suite `tests/dialect-fallback` を追加しました。これまでの針は changelog 断片ライブラリ 1 ファイルにしか当たっておらず、同じ欠陥が別ファイルで再発していました。引用符の中の文字列（変異プローブ）とコメントは当たらない規則として明文化し、走査対象が 0 件・対象不在のときは「違反なし」ではなく検査不成立の赤にします。あわせて、テスト内の日時ヘルパーが BSD 形の `date -r` を先に試していた箇所を GNU 形先行へ直しました。
- `multi-agent.sh` がレーンを並列に起動する直前に 1 分平均の load average を実測し、論理コア数 × 係数（既定 10）を超えていれば、実測値と判定を 1 行出してその実行を逐次へ倒すようにした。閾値以下では従来どおり何も出さずに並列で起動する。係数は `FF_MULTI_AGENT_LOAD_PER_CORE` で変えられ、`0` で判定を無効化する（整数以外は起動前に止まる）。閾値の根拠（高負荷でレビュー / fix の子が stall した実測）と、ホストが Agent / Task ツールでサブエージェントを直接起こす経路での実測手順は レビュー運用ガイド（`docs-template/05-operations/deployment/multi-cli-review-orchestration.md`）の負荷判定の節に置き、`git-workflow.md` ステップ6 から参照する。
- 委譲の規定（`docs-template/05-operations/deployment/multi-cli-agent-orchestration.md`）へ「委譲先の作業ファイルを scratchpad の固有の置き場へ分ける」節を追加した。同じセッションのサブエージェントは親と一時ディレクトリを共有するため、PR 本文の下書きやコミットメッセージを汎用名で置くと並列の委譲先や親の下書きを上書きする。委譲プロンプトへ Issue 別・エージェント固有の置き場の実パスを常置文言として書き、親と同名の汎用名を共有の置き場の直下に使わせない。`multi-implement` スキルの重要ルールからこの節へ参照を張り、回帰 suite `docs-gates` が節の規定と参照を固定する。implement タスクの出力先はリポジトリルート配下という既存の境界を例外として明記した。
- `/pre-commit-check` 手順 8 の固定表へ種別 D（リポジトリ直下の `docs/**/*.md` と `.version-claims/**`）を追加した。docs 仕様文書を stage した回は `docs-version-changelog`（frontmatter の `version` と Changelog 節の最大版の一致）と `docs-frontmatter-repo`（bump 幅と `changeImpact` の対応）を単体で回し、version bump の随伴漏れを全件ゲートの前に赤にする。種別 D が当たらない回は「対象なし」と 1 行で報告し、他の種別の判定は変えない。
- 同じ手順で、docs 仕様文書を stage した回は同梱の version claim validator で version claim の再生成漏れを見る。既定ブランチが HEAD より先行している回は「違反なし」とせず、rebase 後の再実行を求める。
- 公開対象（`scripts/sync-dev-toolkit-to-public.sh --list-targets` の配下）を stage したのに、既定ブランチとの分岐点以降に `changelog.d/` 断片を 1 つも足していない状態を commit 前に名指しで赤にする検査を追加した（`tests/lib/changelog-fragment-guard.sh` の `changelog_fragment_scan`）。同じ PR の前の commit で足した断片は数え、既定ブランチに既に在る他 PR の断片は数えない。同期手順が断片を要求しない変更（告知不要のメタ変更の allowlist・公開 CHANGELOG の footer 追従）と、断片を集約するリリース準備の回は対象外にする。公開対象一覧や比較 base を取得できない回は「断片未検査」と明示し、緑扱いにしない。
- 固定表の種別 B（公開同期対象）に `skill-count-consistency` を追加し、公開面の正本へ分類していない `FF_*` 環境変数などを commit 前に拾う。

### 変更

- `/create-issue` の AI 工数推定で、補正元が無いときのレビュー対応分の既定値を「レビュー指摘の fix が何を作り直すか」で分ける。契約針の差し替え・要約再掲文書の同期・案内文の更新・コード 0 行の純削除は実装分の 1/3〜1/2、通常の実装は実装分と同額、偽陽性潰し分を積まない検査・ガードの新設は実装分の 1.5 倍以上から積む。並列で進める計画は壁時計の圧縮を根拠欄に明記し、規則の文言を変える変更は同じ規則を再掲する文書の本数を別項目で積む。
- `/create-issue` の AC 粒度チェックに、マージ後にしか達成できない DoD を名指しして Refs 運用への切り替えか DoD からの除外を促す項目（先に `workflow_dispatch` のブランチ実行で AC に対応する処理が走り、マージ前に実測できないかを見る）と、AC が前提にする値・資料・配置を起票時に実測する項目を追加する。`/refine-issue` の観点「検証可能性」と `/close-issue` の post-merge 判定にも同じ前置きを置く。
- `scripts/effort-report.sh` が乖離率の中央値の位置（`variance_median_position=in_band|underestimate|overestimate`、母集団 0 件は `(unmeasured)`）を出力する。`/retrospective` の較正トリガは、中央値が帯の外にある分布では帯を広げず推定手順側を直し、帯を引き直すのは中央値が帯内で裾だけ広い場合に限る。
- `multi-agent.sh` の `--perspective` がカンマ区切り（`--perspective code-review,comment-analysis`）を受理するようにした。これまでは観点名全体が `unsafe perspective name` で拒否され、観点名自体が不正だと読めた。分割後の各語は従来どおり安全検査を通り、繰り返し指定（`--perspective a --perspective b`）とも併用できる。
- `/close-issue` 手順 3（AC 照合）に上位視点の 1 条件「根拠は AC の指す対象を測っているか」を足しました。AC ごとに「根拠が測った対象 = AC が指す対象」を 1 行で書き、測る口が無い AC は他 AC の達成数に隠さず未達に倒します。bug 種別では原因を記録から名指しできなければ達成にせず、「原因未確定。次回読めるようにする計測を入れた / 入れていない」を完了報告に書きます（報告: https://github.com/feel-flow/ff-dev-toolkit/issues/114 、https://github.com/feel-flow/ff-dev-toolkit/issues/116）
- レビュー→修正ループの 2 巡目の規定に条件を追加。1 巡目の fix が既存ロジックの再構成（探索範囲・分岐・検査順序の変更）を含む回は、親の直読と suite の再実行だけで済ませず、fix の差分だけを対象にクロスモデルのレビューを 1 本回す（2 巡上限の内側の 2 巡目として数え、3 巡目を起動しない規定は変えない）。再構成を伴う fix の指示には、隣接する別レコードへ漏れない陰性ケースを同じ fix で足すことを含める。`/multi-review` の収束判定の要約と PR レビュー対応ポリシーも同じ条件へ揃えた。
- `finish.sh precheck` が PR のコミット一覧を `PR_COMMITS=短縮hash 件名` の行（`git log --format='%h %s' origin/base..head` と同じ行・順・件数）と出所 `PR_COMMITS_SOURCE=git|api|unavailable` で出すようになりました。`/close-issue` の完了報告（手順 6・8）の「主要コミット」欄はこの行を貼る欄になり、記憶から hash を書かせません（`KEYWORD_INSPECTED` と同じ型。報告: https://github.com/feel-flow/ff-dev-toolkit/issues/122）
- 公開同期の手順書契約を検査する回帰 suite `sync-sha-contract` に、承認文の作り方の検査を追加した。リリース承認を求める前に全段の `release-dev-toolkit.sh --dry-run` を回し、その `PLAN:` 行と `RELEASE_VERSION=` を承認文へ転記する規定（完走した回だけ承認を求め、途中停止・`stopped`・`unavailable` では承認を求めず理由を報告する規定を含む）を段落の全文一致と位置で固定し、同期を提案する hook の提案文が dry-run の先行を求めることと、dry-run が次の版の `RELEASE_VERSION=` を出すことも固定する。同期手順を持たない公開 checkout ではこれまでどおり skip する。

### 修正

- レビュー走行中ガード（guard-review-in-flight）の Bash 書き込み走査が、書き込みの無い実行を止めていた偽陽性を是正した。スクリプト本文とコマンド行のコメントを実行コードとして読まない（引用符の中の `#` や `${x#y}` はコメントとして扱わない）。`sed -i '' 's/a b/c d/'` のような引用された 1 引数を空白で割らない。`/usr/bin/grep` などバイナリの直接実行を本文として読まない。`bash -n` は構文検査なので本文を読まない。
- 既存スクリプトの本文の中で書き込み先を静的に判定できない形（変数展開で組んだパス）は止めず、本文にリテラルで書かれた作業ツリー内への書き込みだけを止めるようにした。コマンド行そのもので判定できない書き込みは従来どおり止める。本文が空・コメントだけ・字句解析に失敗した回は判定不能として止める。
- サブエージェント経路のレーンにレビュー対象のツリー（依頼文が名指す同じリポジトリの worktree）を記録し、凍結はそのツリーに限るようにした。別 worktree のレビューが走っている間も、手元のツリーでの書き込み・commit・scratchpad への書き込みは止まらない。拒否理由には凍結の対象ツリーを表示する。レビュー対象の worktree で作業するセッションは、別の worktree に置かれたそのレビューのレーンでも従来どおり止まる。
- 委譲レビューのレーンは、handoff が指定した結果ファイルが書かれた時点で解放するようにした（結果の回収コマンドそのものが凍結で止まっていた）。拒否理由が案内する復旧手順（ロック・レーンの削除、`FF_REVIEW_LOCK_OVERRIDE=1` の前置）がそのまま通ることを固定した。区間先頭の `FF_REVIEW_LOCK_OVERRIDE=1` が、起動したスクリプト本文の走査で打ち消されて効かなかった不具合も直した。
- `command -p` / `timeout 秒数` / `env -u 名前` などのラッパの後ろにあるコマンドも走査するようにした（従来は判定を素通りしていた）。
- 公開同期前の番号参照検査を固定する回帰 suite `sync-forbidden-patterns` に、heredoc の中に Markdown のコードフェンス記号を持つシェルスクリプトのケースを追加した。フェンスの許可規則（フェンスの内側はリンク化されないので通す）を Markdown ファイルにだけ掛け、それ以外のファイルではフェンス記号行に挟まれた追加行も file:line で名指しすることと、同じ形の Markdown は従来どおり通すことを対で固定し、拡張子による切り替えを外す変異と走査器側の切り替えを無視させる変異の両方で赤になることを実測する。suite ヘッダに空振り検出の宣言を追加した。
- 回帰スイート `precommit-exec-bit` が、公開リポジトリ単体の checkout（リポジトリ直下の `scripts/` が無い配置）で赤になっていた不具合を直した。changelog 断片検査の節は開発元限定のスクリプトを前提にするため、公開 checkout ではその節だけを理由を明示してスキップし、実行ビット検査の節は従来どおり実行する。開発元の配置で前提のスクリプトが欠けている場合はスキップせず赤にする。

### 削除

- mcp サーバーの `package.json` から `smol-toml` の暫定 `overrides` を撤去した。上流の `markdownlint-cli2` 0.23.3 が `smol-toml` の固定先を修正版 1.8.0 へ上げたため、`markdownlint-cli2` をその版へ更新して解消した（`npm audit --package-lock-only` は 0 vulnerabilities のまま）。

## [0.136.0] - 2026-09-27

### 変更

- Bash 専用の補助フック9本を単一のホスト入口で並行実行し、レビューガードと合わせたホストへの登録を10本から2本へ削減。各ガードの判定・設定を維持し、拒否理由と警告を集約する。

## [0.135.0] - 2026-09-27

### 追加

- 文書が「ファイルパス + 節名」の形（パスの直後の「節名」、または「の「節名」節」）で指す見出しが、解決先のファイルのコードフェンス外に実在するかを検査する回帰 suite `section-ref-existence` を追加した。節を別ファイルへ移したり改名したりしたときに、参照だけが古いファイルを指したまま残る取りこぼしを同じ変更のうちに赤にする。共通ライブラリ `tests/lib/section-scope.sh` には、フェンス外の行を行番号付きで返す `section_scope_fence_free_lines` を追加した。

### 修正

- `docs-template/SETUP_GITHUB_COPILOT.md` の詳細ガイドへの節参照 2 件（STEP 4 / STEP 6）を、参照先の見出しの表記（`STEP`）に揃えた。
- テスト共通ライブラリ `tests/lib/section-scope.sh` のコードフェンス判定が、行頭に置いたインラインコード（3 連バッククォートで開いて同じ行で閉じるもの）をフェンスの開始と取り違え、以降の見出しと本文を検査対象から落としていた問題を直した。
- 全件テストの起動前に同梱 MCP の直接依存を npm ls で確認し、一部の開発用依存が欠けた環境を依存名付きで停止する。npm または lockfile が無い場合も、suite を開始せず復旧コマンドを案内する。

## [0.134.0] - 2026-09-26

### 変更

- Jev の評価テストはロック済みのローカル TypeScript runner を使い、各ケースでの実行環境探索を省略する。テストの実行前に同梱 MCP の依存を npm ci で導入する。
- 検査の自己テストは独立した fixture を維持しつつ準備処理と反復実行を軽量化し、変異の検出と正常系の確認を保ったまま待ち時間を短縮する。
- 日次リリースの footer 追従では、同じ実行内の初回成功と変更内容を証明できる場合だけ公開配置の検査結果を再利用する。週次 CI の確認と通常の検査は再実行する。
- 全件ゲートの既定の同時実行数を最大 5 にし、重い検査を先に投入する。モード切替の自己テストは逐次で回し、並列動作は専用ケースで検証する。

## [0.133.1] - 2026-09-26

### 修正

- docs-template の MASTER が「必要時にコピー」と案内する文書（初心者・新規プロジェクト向けガイド、企画書テンプレート、Quickstart、Copilot Agents / Issue テンプレ設計パターンの参考資料、組織展開ガイド一式、品質・セキュリティの 2 文書）を消費プロジェクトの docs/ へコピーしたとき、コピーされない文書へのリンク・展開前パス（docs-template 配下）・古いディレクトリ名（01-business / 07-quality）が残って解決しなかった問題を修正。コピーされない文書はコピー元パス付きの案内テキストで示し、コピー先の docs/ を基準にした手順へ揃えた。
- `MASTER.md` の「必要時にコピー」の案内を、一緒にコピーしないとリンクが切れる文書の組（コピー単位）で示すよう整理した。組織展開ガイドは索引の `05-operations/ORGANIZATIONAL_ROLLOUT.md` と詳細 4 文書のディレクトリを 1 つの指示でコピーさせ、本文で索引や詳細文書を単体でコピーさせていた箇所も一式を指す形へ揃えた。品質・セキュリティ節の 2 文書も、相互に参照するため一緒にコピーさせる。
- 同梱テスト docs-template-portability が、MASTER の「必要時にコピー」の指示からコピー単位を導き、各単位の文書を「初期セット + 同じ単位」の中で解決できるかを検査するようにした。対象は手書きのリストを持たず MASTER の指示から導くので、箇条へ文書を足すと検査も追随する。「必要時にコピー」節の箇条から指示を読み取れない場合、本文の指示が複数ファイルの単位の一部だけをコピーさせている場合、節が見つからない場合は検査不成立として失敗する。展開前のディレクトリは 「find docs-template docs」のようなコマンド引数の形も検出し、案内テキストに書いたコピー元パスの実在も確かめる。

## [0.133.0] - 2026-09-26

### 追加

- 公開リポジトリ単体の checkout を開発元のツリーで合成し、公開 CI（weekly-public-run-all）と同じ実行ロジックで公開 suite セットを回す同梱テスト public-layout を追加した。開発元のリポジトリ構成を前提にしてしまった suite を、公開同期と週次 CI を待たずに検出する。1 周が全件ゲートと同規模のため run-all からは回さず、開発元の日次リリースが同期の直前に明示起動する（CI では理由付きで skip）。合成に必要な前提が欠けた回は検査不成立として失敗する。公開 CI の除外名簿にも本テストを追加した。
- 公開 CI の除外名簿へ ff-media-toolkit のラッパー suite を追加した。社内専用プラグインを検査する suite で公開 checkout では常に丸ごと skip し、skip 許容名簿の外にあるため、次の公開同期で週次 CI を赤にしていた（上記 public-layout の初回実行で検出）。

### 変更

- 公開面の一覧 `PUBLIC-SURFACE.md` に「公開面 5: 環境変数（`FF_` で始まらないもの）」を新設し、これまで未分類としていた MULTI_AGENT 系・RETROSPECTIVE 系・TYPESAFE 系と、系統外の単独名（ACE_DEFER_TO_RETRO / CODEX_MODEL など）を契約と内部へ分類した。分類は FF 系と同じ判定規則（公開されている ∧ 配布実行物が読む）で機械的に決まり、MULTI_AGENT_CONFIG / MULTI_AGENT_BASE_BRANCH / RETROSPECTIVE_MODE を含む 19 件が契約になった。契約側を削除・改名する変更は、以後は破壊的変更として記録の対象になる。
- 母集団は字句では境界を引けない（スクリプトのローカル変数や出力行のキーが大半を占める）ため、一覧の 5-0 節で接頭辞系統と単独名を宣言し、その宣言から導く。系統の中で名前が増えれば同梱テストが自動で拾う。

### 修正

- docs-template の `SETUP_GITHUB_COPILOT.md` を消費プロジェクトの docs/ へコピーしたとき、GitHub Copilot の詳細ガイド群・新規プロジェクト開始ガイド・Claude Code セットアップガイド・ACE サイクル運用手順へのリンク 16 件がリンク切れになっていた問題を修正。初期セット外の文書はコピー元パス付きの案内テキストで示し、展開前パス（docs-template 配下の MASTER）を指していた記述も消費側の docs 配下へ揃えた。
- 同梱テスト docs-template-portability が、MASTER の「AIツール初期設定ガイド」節に列挙されたガイドをすべてコピー後の配置で検査するようにした。対象は手書きで指定せず節の列挙から導くので、節へガイドを足すと検査も追随する。節を見つけられない回は検査不成立として失敗する。
- ACE スクリプト群の同梱テストを README の案内どおり導入先の scripts/ace/ へ逐語コピーして vitest を実行すると、開発元の配置（プラグインの docs-template 一式）を前提にした 3 ファイルが必ず失敗していた問題を修正（報告: https://github.com/feel-flow/ff-dev-toolkit/issues/121 ）。見本 hook・見本 Playbook・公開文書の記入例が見つからない配置では、失敗ではなく理由付きの skip になる。理由は --reporter=verbose を付けるとテスト名と警告行で確認できる。
- 同梱テスト ace-scripts-vitest が導入先の配置を一時ディレクトリへ合成して実行し、失敗 0 件・skip 理由 3 ファイル分を確かめるようにした。開発元の配置では skip を 0 件に固定し、skip 条件が開発元でも成立して検査が黙って消える退行を検出する。
- sync-sha-contract suite が固定するリリース gate の部分 skip 許容表に、ff-media-toolkit の実レンダリング（`FF_MEDIA_RENDER=1` の明示 opt-in）の既定 skip を構造的 skip として足した。setup 前の型検査の skip は環境 skip のまま許容せず、停止文の次の一手が `ff-media.sh setup` を名指しすることを固定する（ff-media-toolkit は公開対象外で、SSOT のリリースだけが対象）。
- 公開面の一覧 `PUBLIC-SURFACE.md` の「5-2. 内部」に、導入先がコピーして所有するスニペットの中だけで読む値（ACE_GARDEN_WALL_PATHS など）が内部に分類される理由を追記した。「設定してはいけない」ではなく「コピーした時点で導入先の資産になり、こちらの改名がそのコピーを壊さない」という意味で、設定の要否はそのスニペットの README に従う。

## [0.132.0] - 2026-09-25

### 追加

- multi-agent.sh が codex-cli を起動する前に、PATH 上の codex の版と `~/.codex/models_cache.json` の `client_version`（アカウント側のモデル一覧を書いたクライアントの版）を比べ、古ければインストール元の手段（npm なら `npm install -g @openai/codex@latest`、Homebrew なら `brew upgrade codex`）で自動更新してからレビューを回すようにした。実測では codex-cli 0.153.4 が ChatGPT アカウントで gpt-6 系を 400 で拒み、0.157.0 では完走した。
- `--dry-run` では更新せず「更新が必要」を表示するだけにする。インストール元を判定できない回は更新を試みず手動の手順を案内し、更新が失敗した回は古い版で走ることを明示して続行する。版を判定できない回（キャッシュが無い・読めない、`codex --version` が版を返さない）は判定しなかったことを 1 行で示す。
- 新しい環境変数 `FF_DEV_TOOLKIT_SKIP_CODEX_AUTO_UPDATE=1` で自動更新を止められる。

### 変更

- マージ直前の鮮度照合が、直近の全件ゲートの赤がすべて base の先行による鮮度赤（run-all が stale と分類した suite）だけで説明できる回を区別するようにした。これまでは赤い記録を一律に「ゲートを通してから記録を更新すること」と案内していたため、並行マージが続く間は全件ゲートを回し直すたびに同じ鮮度赤を踏み続けていた。該当する回は「base を取り込み、赤だった suite だけを verify.sh のパスで名指しして回し直す」を案内し、緑なら部分実行の記録と PR の checks でゲート全体を回し直さずに進める。
- run-all は、赤の原因がすべて鮮度分類の suite で、起動できなかった suite と必須 skip が無い回に限り、その suite 名をゲート記録（`STALE_ONLY_FAILED`）へ残す。記録器は緑の記録にこの値を受けない。照合器は suite 名の文字集合だけを受け、行の無い旧記録や読めない値は従来の案内へ倒す。鮮度の分類は suite 単位の「含む」判定なので、この値は案内の材料に留め、一致の根拠にはしない（照合は判定不能のまま）。案内を出すのは、記録がリモート先端そのものを clean な木で測った回に限る。記録器も、汚れた木・走行中に HEAD が動いた回の赤い記録では分類を空で書く（別のツリーの赤を根拠に部分実行の経路へ誘導しない）。

### 修正

- multi-agent の `--dry-run` で、grok の sandbox が働いていない環境（Windows 等）を検出できず、grok-cli が警告なしでプランに載ったまま毎回 INCOMPLETE になる問題を修正。sandbox probe は従来、CLI が stderr に出す拒否の目印だけで判定していたため、sandbox の指定をエラーも警告も出さずに受け流す形（rc=0・stderr 空）を拾えなかった。報告: https://github.com/feel-flow/ff-dev-toolkit/issues/111
- probe は rc=0 で拒否の目印が無いとき、起動の前後で sandbox のイベントログ（`GROK_HOME/sessions/sandbox-events.jsonl`（既定は `~/.grok`） と旧置き場 `GROK_HOME/sandbox-events.jsonl`）の ProfileApplied 行数を数え、1 行も増えなければ「不活性」として警告する。過去の記録がログに残っていても、今回の起動が書いたかどうかで判定する。grok-cli はプランに残し（警告を出してもプランから外さない従来の方針のまま）、恒久的に外す設定行 `exclude_clis: "grok-cli"` を案内する。
- イベントログを数えられない場合（置き場が通常ファイルでない・読めない・probe の間に行数が減った・`GROK_HOME` も `HOME` も無い・probe の一時ファイルを作れない）は、「問題なし」として黙らず「sandbox が効くかを起動前に判定できませんでした」と理由付きで表示する。
- sandbox が適用される環境では、probe の起動で ProfileApplied が 1 行増えるため従来どおり何も表示しない（grok 1.0.41 / macOS で実測。Linux は同じ記録を書く前提で未実測）。Windows 実機での確認は報告者へ依頼している。
- multi-agent の失敗理由の記録が拒否された回に、INCOMPLETE 成果物が古い段階の分類（実行開始時の初期値）で原因を断定したまま注記を出さなかった問題を修正。記録が拒否された回だけ、成果物のバナー直下に「失敗理由を更新できなかったため、この分類は古い可能性がある」旨と拒否理由・読み戻した値を 1 行で書く。拒否を知らせる警告はオーケストレーターの標準エラー（複数アダプタの出力が交錯し、保存されない）にしか出ていなかったため、成果物の読み手には誤った原因だけが届いていた。
- 注記の条件は 2 経路で判定する。同じシェルでの記録失敗はフラグで成果物生成まで運び、時間切れの判定のようにサブシェル内で拒否された記録は、成果物を書く直前に理由ファイルの実体を同じ条件で再判定して拾う。記録が正常に行われた回は理由ファイルが自分所有・リンク数 1 のままなので、注記は付かない。再判定だけで分かった回は、記録が実際に試みられたかまでは見えないため「更新されていない可能性がある」と弱めた文面にする。
- 注記に写す読み戻し値は、理由コードの許可値に一致するときだけ表示する。注記が出る回の理由ファイルはハードリンクや他人所有など自分が書いたとは限らない実体であり、中身をそのまま写すと無関係なファイルの内容が成果物へ漏れ、改行を含めば統合レポートが読む理由コード行を偽装できるため。
- リンク数を取得できない環境（`stat` が PATH に無い・壊れている）での拒否理由の文面を、「ファイルのリンク数が不明個ある」から「リンク数を判定できなかった（`stat` は使えるか）」へ改めた。原因がファイルではなく道具の側にあることと、次に確かめるものを示す。実際にハードリンクが複数ある場合は従来どおりリンク数を実数で名指しする。
- multi-agent-timeout の suite に、注記が出る 4 経路（`stat` 不在・サブシェル内の拒否・理由ファイルを消せない回・既存のハードリンク）、ハードリンク先の内容が成果物へ写らないこと、正常な回と理由ファイルが無い回に注記が出ないことの検査を加えた。
- multi-review の 2 本目の CLI が「利用不可」（認証切れ・クレジットや利用枠の上限・モデル非対応）で落ちたとき、統合レポートが Critical ありへ倒して主担当のみで完了できなかった問題を修正。pair モード（`--route full` など）で主担当が全観点を完走した回は、実行全体を 0 終了にし、その観点を INCOMPLETE / Critical ではなく「主担当のみで完了（codex-cli: モデル非対応）」の形で 1 行記録する。主担当そのものが利用不可・途中失敗の回と、単一 CLI の起動は従来どおり非 0 のまま。
- 失敗分類に「モデル非対応」（例: `The 'gpt-6-sol' model is not supported when using Codex with a ChatGPT account.`）を追加し、🚫 の案内で原因の候補（CLI の版・アカウント種別）と対処（CLI の更新・`MULTI_AGENT_MODEL_CODEX_CLI` などによるモデルの一時上書き）を名指しする。認証・残高と同じく同一 CLI の残りタスクはスキップする。クレジット上限の語彙に `spending limit` / `all available credits` を加えた。分類できた失敗には汎用の「時間では直らない失敗」の文を重ねない。
- INCOMPLETE 成果物の CLI stderr 抜粋を、抜粋中の最長のバッククォート列より長いフェンスで囲むようにした。codex は stderr へプロンプトをエコーし、プロンプトに含まれる ``` がフェンスを閉じていたため、型付き判定が「フェンス未閉」として安全側 Critical へ倒れ、失敗分類は末尾の API エラー行に届いていなかった。
- stderr 抜粋がバイト数で UTF-8 の多バイト文字の途中から始まる回に、先頭の切れ端の行を捨てるようにした。不正な UTF-8 が残ると下流の awk が失敗し、判定器の実行失敗として安全側 Critical へ倒れていた。
- 失敗分類は、エコーされたプロンプトの終端行より後ろの stderr だけを読むようにした。レビュー対象の diff に含まれる語（`unauthorized` や `credits` など）を CLI 自身の失敗理由と誤読しない。

## [0.131.0] - 2026-09-25

### 変更

- レビュー本文の受理判定と Critical 検出が、finding ごとの型付き判定行（コードフェンス外の `- verdict: severity=critical|warning|suggestion|info failure_scenario=yes|no confidence=0〜100 [file=パス] [line=行番号]` と、指摘ゼロを宣言する `- verdict: none`）を読むようにした。有効な型付き行が 1 行でもあれば受理し、Critical の有無は型付き行の severity だけで決める。型付き行の無い本文は従来の散文の判定のまま変わらない（レビュープロンプトはまだ型付き行を要求しない段階的な導入）
- 必須項目の欠落・値域外・未知の項目・強調や大文字の verdict など文法を満たさない verdict 行は型付きとして採らず、`typed-verdict: line N: rejected (理由コード)` の診断を stderr へ出すようにした（黙って散文扱いにしない）。コードフェンス内の verdict 行は引用として無視する
- 型付き判定行をタブ区切りのレコードで取り出す `typed_verdicts_extract`（`scripts/adapters/adapter-common.sh`）を追加した。受理判定・Critical 検出と同じコードフェンス追跡を共有し、読めないファイルを「型付き行なし」へ倒さない
- 型付き判定行の候補を広げ、コロン欠落・バッククォート囲み・番号付きリスト・引用の中に書かれた verdict 行も診断の対象にした（等号か none を含まない散文の総評行は対象外）。文法を満たさない verdict 行が severity=critical を含むときは、他の型付き行や散文の判定に関わらず Critical ありとして扱う（fail-safe。受理判定と抽出レコードは変えない）
- レビュープロンプト（review タスクの Execution Boundary と Finding Discipline）が、finding ごとに型付き判定行 `- verdict: severity=critical|warning|suggestion|info failure_scenario=yes|no confidence=0〜100 [file=パス] [line=行番号]` を 1 行ずつ書くこと、指摘ゼロなら `- verdict: none` を書くことを要求するようにした。failure_scenario=yes は再現する入力・状態と観測できる誤動作を示せたときだけ、confidence は 80 が報告閾値で 80 未満は捨てずに未確認として扱う、と明記している。例示行はコードフェンスの内側に置き（実際の出力ではフェンスの外に書くよう明記）、プロンプトを言い直しただけの応答が型付き行として受理されないようにした。重大度見出しと件数行は引き続き出力させる
- 9 つのレビュー観点テンプレートに同一本文の「Verdict Lines（型付き判定行の契約）」節を追加し、各 Output Template の指摘例へ、そのまま有効な値（confidence=95 等）の型付き判定行を足した（プレースホルダを写した行が不採用にならないように）。code-review の「信頼度: XX」行は判定行の confidence へ置き換え、テスト有効性の例外（信頼度 50 以上で報告）の意味は変えていない
- 型付き判定行が 1 行も無く散文の重大度行だけでレビュー本文を受理した回は、`typed-verdict: Claude Code/code-review: prose fallback used (no valid verdict line)` のように CLI と観点（ホスト委譲ではレーンと観点）を名指しした警告を stderr へ 1 行出すようにした（受理の可否と終了コードは変えない。Critical 検出と判定行の抽出では出さない）。CLI 起動の 4 アダプタとホスト委譲経路（`--delegate-to-host`）は同じ受理関数を通るので、どの経路でも同じ警告になる
- multi-review のホスト委譲手順に、サブエージェントの応答は型付き判定行を残したまま結果ファイルへ書くことを追記した
- 統合レビューレポートの Critical 判定が、観点結果に有効な型付き判定行（`- verdict: …`）があるときはその行だけで決まるようにした。`failure_scenario=no` の指摘は 1 段下げて（Critical は Warning、Warning は Suggestion）から数え、`CRITICAL_BLOCK` / `CRITICAL_NONBLOCK` は下げた後の重大度で判定する。書式の崩れた判定行が `severity=critical` を名乗る場合は、下げた後の件数に関わらず Critical ありとして扱い、レポートと stderr で名指しする。判定行の無い観点は従来どおり散文の重大度行で判定し、レポートで名指しする。散文では Critical ありと読めるのに判定行の Critical が 0 件だった観点は、stderr の `typed-verdict: prose Critical finding overridden …` とレポートの 1 行で名指しする（判定行の抽出でもこの診断を出すようにした）
- 統合レポートの末尾（マーカーの直前）に「型付き判定の集計」節を追加した。観点ごとの重大度別件数・下げた件数・低信頼の件数を表で示し、信頼度が閾値未満の指摘を「未確認 › 低信頼の指摘」へ、完了していない観点（委譲待ち・失敗・スキップ・結果なし）を理由つきで「未確認 › 未完了の観点」へ列挙する。低信頼の指摘は報告から落とさず、Critical の判定からも外さない
- 信頼度の報告閾値（既定 80）を環境変数 `MULTI_AGENT_REVIEW_CONFIDENCE_THRESHOLD` または `.claude/agent-config.yaml` の `review.confidence_threshold` で変えられるようにした（環境変数が優先）。0〜100 の整数以外は CLI を起動する前に名指しのエラーで止まる。code-review のテスト有効性の例外は、テンプレートが前置を求める 3 形のタグ（`[TEST-VALIDITY:unreached]` / `[TEST-VALIDITY:coincidental]` / `[TEST-VALIDITY:one-sided]`）を持つ指摘だけを 50 と閾値の小さい方で判定する（素の `[TEST-VALIDITY]` や他の語は通常の閾値。タグは判定行の親の指摘行まで遡って探す）。code-review 観点テンプレートの例外の書き方をこの 3 形のタグへ改めた
- 型付き判定行で判定した観点ごとに、指摘 1 件 1 行の記録（出力先の CLI 名ディレクトリ配下の `観点名.findings.tsv`。列: cli / perspective / severity / failure_scenario / confidence / file / line / summary / demoted_from、1 行目がヘッダのタブ区切り）を書くようにした。毎回の実行と `--resume` で作り直して前回の記録を残さず、観点を絞った実行ではプラン外の観点の記録を結果と一緒に `previous/` へ退避する
- **挙動の変更（導入先に影響）**: クロスモデルレビューの結果は、型付き判定行（`- verdict: severity=… failure_scenario=… confidence=…`、指摘ゼロなら `- verdict: none`）が 1 行以上あるときだけ受理するようにした。判定行の無い結果は、重大度見出し・件数行（`Critical: 0 / Warning: 0 / Suggestion: 0` 等）・散文の指摘が揃っていても受理せず、CLI 起動の 4 アダプタでは INCOMPLETE 成果物（捕捉した本文は保全）、ホスト委譲（`--delegate-to-host`）では応答の退避と handoff のやり直しになる。独自の観点テンプレートやレビュアーを使っていて判定行を書かせていない場合、これまで完了として受理されていた結果が INCOMPLETE へ変わる
- 統合レポートの Critical 判定から散文の重大度行による判定を外した。判定は型付き判定行（と、書式の崩れた `severity=critical` 行を Critical として扱う fail-safe）だけで決まる。判定行の無い結果は、未完了の観点（拒否・失敗・タイムアウト）なら本文から判定せず「未確認 › 未完了の観点」で名指しし、完了扱いの結果（旧版で受理された結果を `--resume` で再利用した場合など）は判定の根拠が無いものとして安全側（Critical あり）へ倒して名指しする。コードフェンスが閉じない結果・判定できなかった結果も、それぞれ別の文で名指しするようにした（これまで「散文の重大度行で判定した観点」と一括で表示していた）
- 散文の重大度行だけの結果を拒否した回は `typed-verdict: CLI名/観点名: prose-only review refused (no valid verdict line)` を stderr へ 1 行出すようにした（前置きだけの応答と区別するため。これまでの `prose fallback used` の警告はこの診断に置き換わった）。拒否・中断した本文の散文に Critical の記述があった観点は、判定には数えずにレポートの 1 行で名指しする
- 型付き判定行を持たず受理されなかった結果でも、書式の崩れた `severity=critical` の判定行（大文字の値・数値でない confidence 等）があれば Critical として `CRITICAL_BLOCK` / `CRITICAL_NONBLOCK` の判定に数え、集計節で名指しするようにした
- 受理されなかった結果の INCOMPLETE 成果物に理由コード（型付き判定行なし / 散文の重大度行だけのレビュー / 出力を解析できない）を 1 行載せ、統合レポートの「未確認 › 未完了の観点」がその理由を名指しするようにした。出力に不正な UTF-8 が含まれて受理判定そのものが失敗した回は、「型付き判定行が無い」ではなく「解析できない」理由で不受理にする
- 不受理の理由の文面を 1 箇所の定義から出すようにし、「型付き判定行が無い」ことを名指しする文面へ改めた（INCOMPLETE 成果物のバナーと本文、アダプタの ERROR 行、ホスト委譲の退避理由が同じ文面になる）
- レビュープロンプトと 9 つの観点テンプレートの型付き判定行の説明を、判定行が 1 行も無い報告は受理されないこと・見出しと件数行は読み手のために残すが受理と判定には使わないことへ改めた。PR レビュー対応ポリシー・マルチ CLI レビュー運用ガイド・multi-review スキルに、型付き判定行の規則（必須・`verdict: none`・`failure_scenario=no` の 1 段降格・信頼度の閾値 80 と設定の出所・「未確認」の 2 節・崩れた Critical 行の扱い・判定行の無い結果は INCOMPLETE）を同じ内容で記載した

### 修正

- 知見コミットの書き込み口（`scripts/knowledge-commit.sh` の add と、finish.sh の knowledge-commit add）が、default branch 上では先頭で origin を fetch して祖先確認を行い、ローカルが遅れていれば stage する前に復帰手段（git rebase --autostash で取り込む）つきで止まるようにした。fetch できない回は判定不能として名指しで止まる（黙って進まない）。同じ検査だけを呼ぶ freshness サブコマンドを追加した
- CHANGELOG の帰属検査の共通 helper（`scripts/lib/changelog-attribution-functions.sh`）へ、前版タグと同一内容の path の参照を見つける走査を移し、断片の段階とリリース時の版節で同じ判定を共有するようにした

## [0.130.0] - 2026-09-24

### 追加

- `/multi-review` のレーン数が変更クラスで決まるようになった。新しい `scripts/review-route.sh` が決定木の根（v0.129.0 で追加した決定木ルータ）の答えを読み、`fast`（docs のみ、または 10 行以下）は親の直読 + Codex 1 レーンで Claude の 4 観点を起動せず、`full` は従来の 5 レーン、`none` はホストが判定する。完了報告用の 1 行（例: `経路: fast（根拠: docs のみ / 12 行）`）を `REVIEW_REPORT_LINE=` で出す。判定は根に任せ、根の `DT_*` 行はそのまま通す。`scripts/multi-review.sh` は `--route fast|full|none` を受け、`fast` では Codex 1 レーンだけ、`full` では 5 レーン（claude-code の 4 観点 + codex-cli の comprehensive-review）の実計画を、既定の pair や利用者設定のレビュアーに依らず組む（レーン構成を決める `--mode` / `--cli` / `--perspective` 等との併用は exit 2）
- レビュー→修正ループの上限を 3 回転から 2 巡へ変え、機械的に止めるようにした。同じブランチで異なる HEAD に対するレビュー起動（レビュー用サブエージェント・隔離起動を含む、`multi-review.sh` / `codex-review.sh` / `multi-agent.sh`〈`--task` が review 以外の起動は除く〉）を巡として数え、3 巡目の起動を `hooks/guard-review-in-flight.sh` が deny し、hook が発火しないホストでも `scripts/multi-agent.sh` の review 本体（`multi-review.sh` 経由も直接起動も）が exit 4 で止めて、残件を `/out-of-scope-issue` の bundle 統合へ流す案内を出す。記録は git common dir 配下（`ff-review-rounds/`）に置くので、worktree 間で共有され、`--fresh` の退避やレーン置き場の削除では消えない。PR 作成前のレビューも巡を消費する。dirty 検査の確認（ask）で起動した回は仮に記録し、起動が拒否されたら取り消す。1 巡だけ通すには Bash は起動コマンドの先頭へ `FF_REVIEW_ROUND_ACK=1`、Agent は prompt の行頭にその 1 行を置く（通した巡も記録され、次の巡でまた止まる）。上限は `FF_REVIEW_ROUND_LIMIT`（既定 2、0 で無効）。記録が無い・読めない・detached HEAD・統合ブランチ（`develop` / `main` / リモートの既定ブランチ）上のときは 0 巡と見なさず、警告を出して通す。2 巡目の fix の確認は親の直読と対象 suite の再実行で行い、レビュアーを再起動しない
- 変異ハーネス `scripts/mutation-harness.sh` を追加した。タブ区切りの変異表を 1 件ずつ作業ツリーの写しへ当て、適用の前後で内容ハッシュが変わったことを確かめてから対象 suite を回し、Markdown の結果表（適用の成否・期待・rc・判定・suite の要約行）を出す。当たらなかった変異は `NOT-APPLIED`、赤にならなかった変異は `SURVIVED` として非 0 で終わり、変異表が空なら緑にしない。写しの中の symlink を辿る変異は当てず、作業領域は `--work-dir` 配下に作った一意な子ディレクトリだけを消し、対照（変異なし）も専用の写しで回す。plugin root の handoff（`FF_DEV_TOOLKIT_ROOT` 等）は写し側へ張り替えて suite へ渡し、`delete-line` は他の行のバイトを変えず、`create` は内容をそのまま書く。Git Workflow ステップ5 が、契約針の差し替え・文言更新が中心の PR でこの表を `gh pr create` の前に回し、本文ファイルへ組み込んでから PR を作る手順を持つ
- knowledge コミットの共通の書き込み口 `scripts/knowledge-commit.sh` を追加した。`/ace-curate` の Playbook 追記と `/retrospective` の観測台帳追記は、書いたファイルを `add`（ID・要約・カテゴリ・パスを保留記録へ足す）してから `commit` で 1 つのコミットにする。同じセッションで両方が書いた回は `knowledge: ACE-… / OBS-…` の 1 コミットに畳み、要約とカテゴリは本文へ置く。片方だけの回は従来と同じ件名（`knowledge:` の後に ID と要約、カテゴリは本文の `Categories:` 行）の単独コミットになる。commit は記録したパスへ固定し（索引に載った無関係な変更を巻き込まない）、push はしない。`--type` で件名の prefix だけを差し替えられる（commitlint が `knowledge` を許さない導入先向け）。保留記録は最初の `add` のときのブランチ・基点の HEAD・時刻を持ち、`commit` はブランチが違う・基点が今の HEAD の祖先でない・12 時間を超えた保留を拒否する（中断した別セッションの古い追記を今回の追記と畳まない）。`add` も既存の保留が古ければ足さずに止まる。`status` で確かめ、今回のものなら `commit --force`、古いものなら `discard` で捨てる。`add` は stage した時点の内容の hash を記録し、`commit` は作業ツリーの内容が一致するときだけ commit する（`add` の後に同じファイルへ入った別の編集を吸い込まない）。
- 書き込み口は commit の直前に、実効の git identity が検査用の合成 identity（`user.name=fixture` / `user.email` が `@example.invalid` で終わる）でないことを確かめ、合成 identity なら commit せず復旧手順を出して止まる（保留記録は残す）。PreToolUse のガードが届かない script の内側の commit や、Claude Code 以外のホストの経路でも同じ条件で止まる。意図的に通すときは `FF_DEV_TOOLKIT_SKIP_COMMIT_IDENTITY_GUARD=1` を付ける。
- `/ace-curate` 手順 5 と `/retrospective` の「書き込み（定型コミット）」節を書き込み口の呼び出しへ置き換えた。`/ace-curate` は既定ではその場で commit と push を行い、チェーンの起動元（振り返りの事前注入 hook の文面）が `ACE_DEFER_TO_RETRO=1` を指示した回だけ `add` までで止めて、`/retrospective` が観測台帳と合わせて 1 回で commit と push を行う（commit type は `add --type` で保留へ記録され、合流先が引き継ぐ）。`/retrospective` はモードを判定した直後に保留を確かめ、振り返りを実施しない回でも回収する。

### 変更

- `scripts/finish.sh` を新設し、PR の尾の固定手順を 3 サブコマンドへ機械化した: `precheck`（PR 番号を受け、closing keyword 抵触検査・工数の実測・checks の有無分岐・ゲート実測鮮度の照合・merge コマンド生成を行う。base / head ブランチを別 worktree が保持していれば `--delete-branch` を付けず、merge の成功時だけ走る lease 付きのリモートブランチ削除を `&&` で繋ぐ。対象 Issue が無ければ `PRECHECK=no-target` で以降を行わず、checks の待機後に PR を読み直して判定に使った全フィールドが変わっていれば止めて最初からやり直させ、checks の取得が通信・認証で失敗した回は check の失敗と区別して `gh` 不通を名指しする）/ `cleanup`（PR の実在と `gh` の到達を確かめてから `merge-cleanup.sh` へ委譲する。未コミット変更ガードの除外指定は従来どおり環境変数で届く）/ `knowledge-commit`（共通の書き込み口 `knowledge-commit.sh` を呼び、claim の再生成・保護判定・直 push・PR 経由を同じ入口で行う。直 push と PR 経由のどちらも、送る範囲が knowledge コミット 1 つだけであることを push より前に確かめ、`--claim` の検証で stage するのは文書・claim・`--` 以降の明示パスだけにする）。前提崩れ（PR 不在・`gh` 不通・実測の記録不在）は黙って 0 で終わらず、判定不能を名指しした非 0 と復帰手段を出す
- `/close-issue` / `/merge-cleanup` / `/ace-curate` / `/retrospective` の本線を判断点と `finish.sh` の呼び出しだけに畳み、各 20,000 バイト以下にした。削った規則（AC 判定・マージ直前のゲート・工数の書き戻し・curate の詳細規則・観測台帳の記録規則）は各スキルの `references/` へ移し、散文に張っていた契約針は `finish.sh` の挙動針へ移した（`tests/finish` を新設）
- 振り返りの事前注入 hook と `git-workflow.md` のマージ・クリーンアップ・マージ後の節が `finish.sh` を指すようにした
- `knowledge-commit.sh add` の `--id` を繰り返し指定で累積するようにした（従来は最後の値だけが残り、複数エントリを 1 コミットへ畳むと件名の ID 部から落ちた）
- `/out-of-scope-issue` の本線（SKILL.md）を 20,134 B から 17,237 B へ畳んだ。判定の上位原則（`workflow-principles.md` 原則2）・fix ループの収束判定（`multi-cli-review-orchestration.md`）・bundle の定義（`git-workflow.md`）と同じ文面は正本へのリンクに置き換え、gh の既定 30 件の打ち切り・fail-closed の検索・切った本文で判定しないこと・10 行閾値の数え方など、推論で導出できない事実だけを本線に残した。見出し・節番号・frontmatter の `description` は変えていない
- bundle を新設してその sub-issue として起票する手順（`/create-issue --bundle`、カテゴリ Epic があれば `--parent`）を、本線の類似度表から `references/filing.md` の「Epic への紐付け」節へ移した。類似度表には振り分けの結論だけを残した
- `out-of-scope-routing` suite に本線のバイト上限（20,000 B）の検査を足した。束ねの分割条件は 1 行の列挙に畳み、同じ行に張っていた針 3 本を 1 本にした
- `setup-ai-config` の SKILL.md を 23,797 B から約 17 KB へ畳んだ。3 つの生成テンプレート（CLAUDE.md / copilot-instructions.md / AGENTS.md）が同じ文面で持っていた「実測の記録先」「Out-of-Scope Finding Routing」「Secrets Exposure Prevention」の 3 節を新設の手順 3「3 ファイル共通ブロック」へ 1 本にまとめ、各テンプレートにはその本文で置き換える差し込み行を 1 行だけ置く。導入先へ書き出される 3 ファイルの文面は変わらない（組み立て前後でバイト同一）。5 境界の再掲・手順 2 の選択肢の重複・`setup-multi-agent.sh` の処理内容の説明は削り、手順番号は 1 つずつ繰り下がった（Multi-CLI のセットアップは手順 7）
- `tests/setup-ai-config/verify.sh` は、SKILL.md の文字列ではなく、差し込み行を共通ブロックで置き換えた組み立て後の生成器出力に対して 5 境界と実測の記録先のアンカーを照合するようになった。差し込み行が 1 行でない、または共通ブロックのフェンスが抽出できない場合は赤になる
- `spec-driven` の本線を約 22.9 KB から約 15 KB へ縮めた。G4 の共有版の再確定手順（最新 default branch からの version・Changelog・claim の再生成と、push 済み commit を上書きしない収束規則）は新設の `references/version-convergence.md` へそのまま移し、本線には読む条件つきの 1 行だけを残した。bundle 判定・Playbook 参照・tier の暫定判定と確定判定・G0 の通過条件・ゲート運用の原則は、正本の節へのリンクに置き換えた
- `spec-driven` の `references/gate-criteria.md` に残っていた「G0 で軽量モードを宣言する」記述を、tier 判定で決まる軽量モードの説明へ直した。references 2 本のプラグインルート表記を本線と同じ `FF_DEV_TOOLKIT_ROOT` に揃え、テンプレート由来文書への `changeImpact` 追記の規定を `references/spec-docs-map.md` へ移した
- `/multi-review` の本線（SKILL.md）を 71,224 B から 19,729 B へ畳んだ。`multi-review.sh --help` と配布ドキュメントの正本節（Perspective の絞り込みと単一 CLI 縮退・クロスレビューの単一固定・結果の退避規則・重要度別対応ルール・部分再検証・fix ループの収束判定・ホスト委譲・grok の docker.sock 回避）と同じ文面は正本へのリンクに置き換え、新ブランチ初回の `--fresh`、既定 900 秒と `--resume --timeout 1800`、Monitor を armed してから止まること、凍結の終端条件と worktree 隔離の適用範囲、待ち時間に通る書き込み先 3 つ、分析用サブエージェントへの委譲プロンプトなど、推論で導出できない事実だけを本線に残した。frontmatter の `description` と手順の見出しは変えていない
- 「モデル選択」節を `skills/multi-review/references/model-selection.md` へ、「ツリー変化判定のパス除外」節を `skills/multi-review/references/ignore-paths.md` へ移した。本線には、モデルを明示指定するとき・常駐ツールの書き込みでリビジョンガードが毎回発火するときにそれぞれを読む 1 行だけを残した
- `review-rejection-discipline` suite に multi-review 本線のバイト上限（20,000 B）と、移した 2 つの reference を読む条件の検査を足した。本線から外した文に張っていた針（凍結の非適用ケースの列挙・上限到達前の原因の問い・追加上限・worktree 実走の説明文など 7 本）は、hook の振る舞い検査・正本側の針・ADR との相互照合が担保するので外した
- `create-issue` の本線 `SKILL.md` を約 52 KB から約 18 KB へ畳んだ。工数推定の目安表・過去実績の 3 層参照・補正手順は `references/estimation.md` へ、ラベルの照合規則・priority の判定基準・報告の書き分け・ISSUE_TEMPLATE の pre-flight・起票 3 ステップは `references/filing.md` へ移し（照合規則と起票コマンドは同じファイル内で隣接させたまま）、本線には手順 1〜7 の骨格と、実行時に読まれる事実（非対話モードの非対称・手順 4 の項目名・手順 5 の系統表・工数ブロックの契約・完了報告の必須項目）だけを残した。記入例・手順の再掲・理由の段落は削り、手順 4 の項目を番号でなく項目名で指す形に直した。
- `issue-label-contract` は起票側の検査と共有 fixture の照合を `create-issue/references/filing.md` へ当て直し、本線と `references/estimation.md` に `gh issue create` / `gh label list` の実行行が無いことを新たに検査する。
- `refine-issue` の本線 `SKILL.md` を約 24 KB から約 19 KB へ畳んだ。手順本文の再掲だった「重要ルール」「使用する gh CLI コマンド一覧」「関連」の節を削り、そこにしか書かれていなかった `--repo` の必須化は手順 1 へ、Bot 識別プレフィックスは手順 7 冒頭へ 1 文ずつ移した。手順 3 の参照文書表は docs-template の `git-workflow.md`「タスク種別×参照文書」へのリンクに置き換え、手順 4・7 の記入例、非継承の理由散文、手順 8 の再掲、範囲外の列挙を短くした。6 観点のチェックリスト、`/create-issue` 手順 4 との対応表、skip 条件（6 観点違反 0 件かつ SubAgent 論点 0 件）、`needs-spec` の冪等作成、SubAgent テンプレートの返却フィールド、`[bot]` の mention スキップは変えていない。
- `refine-issue` の Trivial 手順で、注記コメントは body 用の一時ファイルと別に `mktemp` で作った一時ファイルから投稿すると明記した（body 用ファイルを渡して本文全体をコメントする事故を防ぐ）。`refine-issue-skip-contract` は本線 `SKILL.md` が 20,000 B を超えると赤になり、バイト数が測れない場合も赤にする。
- `ace-refine` の SKILL.md を 64,743 B から約 19 KB へ畳んだ。承認された操作の種類ごとにしか読まない R3-a〜R3-d（アーカイブ・圧縮・統合・昇格）の手順を `references/operations.md` へ、引数が `domain` のときだけ読む反映経路を `references/domain.md` へ、R3-e のゲートが exit 0 になった後に読む claim の最終生成とコミット（PR / 直 push・再試行）を `references/commit.md` へ移した。本線には毎回通る骨格（R1 → R2 → 承認前の base 照合 → R3 開始 → R3-0 → R3-e のゲート）と、推論では導出できない実測事実だけを残す。R3-x のラベルは移設先でも変えない
- 正本と同じ内容の写しを削った: Changelog の ID 列パーサ規則（`scripts/ace/README.md` の「check-refine-invariants.ts の実行」と検査スクリプトが正本）、domain の分類・方針（`ace-domain.md` の「refine と反映」）、Frontmatter の更新規則（`ace-cycle.md` の「3. Frontmatter の更新」）、圧縮ルール（PLAYBOOK.md のエントリテンプレート）、レポート出力の列挙。R3 開始前ガードは承認前の照合フェンスと同じ内容だったので、フェンスを 1 本にして「R3 開始の直前にもう一度実行する」へ置き換えた
- R3-e の Changelog 手順に、統合が 0 組なら `- Merged:` の行ごと書かない（`- Merged: なし` は解析できずゲートが exit 1 になる）を足した
- 契約検査 `tests/ace-refine` は本線のバイト数（上限 20,000 B）を検査するようになり、操作別手順の針は `references/operations.md` の節へ付け替えた。`tests/shared-version-convergence` の ace-refine 側の claim 契約の針は `references/commit.md` へ付け替え、base 先行ガードのフェンス数の期待値を 3 へ下げた。`tests/plugin-root-contract` の handoff 検査は `skills/*/references/*.md` の実行行も対象にする

## [0.129.0] - 2026-09-24

### 追加

- 決定木 v0 を追加した。同梱の 27 スキルと全 hook を葉にした 1 ファイルの木データ `scripts/decision-tree/tree.tsv`（各ノードは問い 1 つ + 閉じた答えの集合 + `none`）と、根の経路分岐（fast / full / none）を bash + awk だけで返すルータ `scripts/decision-tree/route.sh`（stdout の `DT_ROUTE=` 行が契約。既定の `FF_JEV_MODE=off` では規則だけで決まり Jev を呼ばず、`on` では choice 型ノードだけ `jev-decide.sh` へ criteria を渡して閾値以上のときだけ採用する二段構え）、木の静的検査 `route.sh --check`（実在しない葉・到達不能ノード・木に載っていないスキル / hook・深さ 5 以上・葉 51 以上を赤にする）、`UserPromptSubmit` / `Stop` に配線した hook `hooks/decision-tree.sh`（根の答えと到達した葉を Issue 番号・repo 付きで `metrics/leaves.tsv` へ追記。Skill 起動は Skill ツールの `tool_use` とスラッシュコマンドの 2 形だけを採る。fail-soft）、読み手 `effort-report.sh --unreached-leaves`（期間内に到達 0 の葉を列挙。記録の不在は `(unmeasured)`）。原則 4 の「熟慮を起こすトリガ（索引）」を木の「熟慮へ」葉から参照する。葉の中身（SKILL.md）はこの版では書き直していない
- 環境変数 `FF_DEV_TOOLKIT_SKIP_DECISION_TREE`（決定木 hook の無効化）と `FF_DEV_TOOLKIT_STATE_DIR`（記録の置き場の親。既定 `$HOME/.config/ff-dev-toolkit`）を契約へ追加した
- `tests/run-all.sh` に変更ベースの部分ゲート `FF_RUN_ALL_CHANGED` を追加した。base（`1` は origin/HEAD）との差分に関係する suite だけを実行する。suite のスクリプトの字面から参照パスを導出して変更ファイルと交差させ、手書きの対応表は持たない。契約面（ランナー自身・テスト共通ライブラリ・`hooks/hooks.json`・`docs-template/`・root の 2 入口・CI 定義・同梱 MCP の依存）の変更と base を解決できない回は全件へ倒して理由を出す。交差 0 件は登録照合だけを実行して `suites: selected=0` を出す。選んだ suite と根拠はサマリーに出し、鮮度記録は部分実行（`STATUS=partial` / `MODE=changed`）として書く
- `/close-issue` 手順 7 の checks の分岐で、PR トリガーの CI がある形を既定にした。checks の成功をマージの根拠とし、ローカルの全件ゲートはリリース前と契約面の変更時に限る。部分ゲートの記録による鮮度照合の判定不能では、checks が全件成功していれば全件を再実行しない。`docs-template` の git-workflow ステップ8 にも同じ既定を書いた

### 変更

- 工数ブロック（ff-effort）の単位を人日（d）から人時（h）へ移した。新しいブロックは `- effort_unit: h` を宣言して値を `N.Nh` で書き、最小値は 1.0h（旧 0.15d）。`/create-issue` の目安表・記入例と `/close-issue` の書き戻し例を人時へ換算した
- `scripts/effort-report.sh` が `effort_unit` を読むようになった。宣言の無い旧ブロックの `N.Nd` は 1d = 8h で人時へ正規化して同じ母集団に入れ、宣言と食い違う単位の値は `excluded_unit_mismatch` / `excluded_unit_mismatch_issues` として除外件数と Issue 番号を出す。合計値（`human_planned_total` など）は人時になり、`effort_unit=h` を出す。乖離率・圧縮率と閾値 0.71 / 1.40 は比なので変わらない
- `scripts/effort-report.sh --format kv` が変更クラス（docs-only / 10 行以下 / それ以外）別の `wallclock_median_h_*` / `wallclock_p75_h_*` / `instruction_bytes_median_*` / `review_rounds_median_*` / `gate_minutes_median_*` を出すようになった。供給源が未配線の指標は `(unavailable)`、実測が 0 件のクラスは `(unmeasured)` を出し、0 と区別する
- 工数の実測を記録する hook を 2 本追加した。`hooks/record-effort-wallclock.sh`（PreToolUse・Bash）はブランチ作成と `gh pr merge` を Issue 番号キーの開始 / 終了として、`hooks/record-instruction-bytes.sh`（PreToolUse・Read / Skill）は SKILL.md・references・docs の読み込みバイトとして、`${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/metrics/` の追記専用 TSV へ記録する。記録置き場はリポジトリ横断で共有されるので、各行にリポジトリの共通 git dir の列を持たせる。Issue 番号はブランチ名の種別の後ろに `#` 付きで書いた番号だけから取る（日付入りのブランチ名を Issue 番号と読まない）どちらも止めず何も出力せず、書けないときは黙って通る。`FF_DEV_TOOLKIT_SKIP_EFFORT_METRICS=1` で無効化できる
- `scripts/effort-report.sh --issue-metrics N` を追加した。hook の記録からカレント（または `--repo-dir`）のリポジトリの Issue N の wall-clock と読み込みバイトを出す。別リポジトリの同じ番号の行は採らず、start の記録が無ければブランチの reflog の最古エントリから開始を補い、それも無ければ `(unmeasured)` を出す。`/close-issue` 手順 5a はこれを `effort_wallclock_actual` / `effort_instruction_bytes` / `effort_change_class` として自己申告の `effort_ai_actual` と並べて書き戻す
- `/validate-docs` の本線（SKILL.md）を約 23.8 KB から 17.0 KB へ畳んだ。`## 出力形式` の出力例を削って 3 行の出力契約（観点別の結果 / サマリー / 推奨アクション。注意の記号は判定に効かず、判定は ❌ が 1 つも無ければ達成）に置き換え、`## 重要ルール` で §2・§4・§6 の条文を言い直していた 4 行を削った。§1 のコア文書表と補助ドキュメント表は列挙へ、§2 の同義見出しの例は docs-template の各テンプレートの見出しへの参照へ、§3 は 1 段落へ縮めた。判定規則（N/A と兆候、内容の責務での充足判定、§4 のプレースホルダー免除区分、§6 の Frontmatter の値域、スコアと最終判定）は変えていない
- `tests/validate-docs/verify.sh` から、削った出力例と重複行に張っていた条文ピン 12 本を外し、1 本を出力契約のサマリー行へ付け替えた。あわせて SKILL.md 本線が 20,000 B を超えたら FAIL する検査を追加した

### 修正

- 配布用 codex-review.sh の版読み取り失敗を明示的に扱い、壊れた cache 候補は警告してスキップし、明示指定や sidecar の不正な版は停止するようにしました。

## [0.128.0] - 2026-09-23

### 変更

- `/retrospective` の SKILL.md を、毎回通る本線（モード判定・自動発火の実行契約・観察チェックリスト・観測台帳への記録・提案の閾値・出力形式）と、条件に当たったときだけ読む `references/` 5 本（`filing.md` 起票フロー / `promotion.md` 昇格・見送り・再発 / `effort.md` 見積もり乖離と集計 / `legacy-intake.md` 旧経路の取り込み / `auto-trigger.md` hook の判定規則）へ分けた。SKILL.md は 74,550 バイトから 37,256 バイトへ半減し、チェーン末尾で毎回読み込まれる量が減る。規定の意味は変えておらず、SKILL.md 冒頭の振り分け表が各ファイルを読む条件を名指しする。外部から参照される節名（「承認と起票」「起票前の既存確認（必須）」「昇格閾値と特急レーン」「集計レポートの実行」）はそのまま残した。
- 回帰スイートを整理した。`retrospective-contract` は針が対象ファイル（節照合なら節内）で**ちょうど 1 行**に出現することを要求するようになり、写しが残って規定の本体を消しても緑のまま通る形を 1 回の実行で検出する。これで検出情報を持たなかった針ごとの行削除変異の `retrospective-contract-selftest` を撤去した（全件モードで実測約 11 分かかっていた）。共通ライブラリ `tests/lib/section-scope.sh` のフェンス状態機械を直接叩く検査は新しい高速スイート `section-scope-lib` へ移し、既定モードで毎回走る。経緯の叙述や別スイートが振る舞いで覆っている文言への重複した針も外した。`skill-bash-blocks` は `skills/*/references/*.md` の bash ブロックも走査するようになった（切り出した手順が検査から外れないようにするため）。
- `/out-of-scope-issue` の SKILL.md を、発見のたびに通る本線（発火の境界・YAGNI / インライン / Issue 化の判定・インライン修正・類似 Issue の検索と束ね）と、条件に当たったときだけ読む `references/` 3 本（`filing.md` 新規起票のラベル決定から戻り値まで / `consolidation.md` 既存 Issue への統合 / `examples.md` 判定例）へ分けた。SKILL.md は 40,332 バイトから 20,134 バイトへ半減し、YAGNI やインライン修正で終わる発見では起票手順を読み込まなくなる。規定の意味は変えておらず、SKILL.md の振り分け表が各ファイルを読む条件を名指しする。ラベルの実在確認と起票コマンドは `filing.md` の中で隣接させたままにしてあり、互いに分断していない（`create-issue` と意図的に同じ手順を持つ点も変わらない）。
- 回帰スイートを整理した。`out-of-scope-routing` は、スキルの規定の針が置かれたファイルの**ちょうど 1 行**に出現することを要求するようになった。あわせて、本線の針が置かれた節の中でもちょうど 1 行であること、振り分け表と `references/` の実体の双方向一致、スキル内の相対リンクの解決（プラグインの外を指さないこと）、他文書やファイル間で参照される見出しが期待するファイルにだけあることも見る。インラインの上限（実装 10 行）と、束ねたときの種別の優先順位は、値ごと 1 行の針にした。これで、SKILL.md から抽出した値を直書きの期待値と照合していた `out-of-scope-decision` と、針ごとの変異で検出力を測っていた `out-of-scope-routing-selftest` を撤去した。`issue-label-contract` は起票手順の検査を `references/filing.md` へ向け直し、filing.md 以外のファイルに起票コマンドが現れないこと（散文中の素の言及を除くすべての出現を数える）も見るようになった。`issue-label-supply` は本線と `references/` を合わせて参照ラベルを抽出し、`github-labels-setup` は Epic 分岐の参照先を `references/filing.md` へ向け直した。

## [0.127.0] - 2026-09-23

### 追加

- `/assess-impact` の影響度（LOW / MEDIUM / HIGH）と `/close-issue` の AC 判定（達成 / 未達 / 対象外）を Jev の Score / Choice で offline 評価するための評価セット生成器 `scripts/jev/build-judgment-eval-sets.ts` を追加した。assess-impact は同梱 fixture の `input.md` / `expected.md` から Score(3) を、close-issue は閉じた Issue の完了報告コメント（AC 検証結果の表）から Choice(3) を決定的に生成する。`gh` に触るのは `--fetch-closed-issues` だけで cache（Issue ごとに 1 つの JSON）にだけ書き、生成は cache だけを読む。閉じた Issue の判定はほぼ全件「達成」で緩い側を測る負例が無いため、同じ Issue 内で根拠をずらした合成負例（group `shuffled`）を足す。`--summarize` で過剰 / 過少（assess-impact）、厳しい側 / 緩い側（close-issue）を分けて数える。
- `tests/jev-adapter` に生成器の検査（I 節、偽 `gh` を含む 44 件）を足した（検査 106 → 150）。判定不能（期待影響度の欠落・cache 空・判定セルが読めない・全 Issue が読めずセット 0 行・gh 失敗）は exit 2 で止め、セットを小さくして成功にはしない。途中で `gh` が失敗した回は部分 cache を残さない。
- Jev の判定点切替 `FF_JEV_MODE=off|on`（既定 `off`）と共通入口 `scripts/jev/jev-decide.sh` を追加した。`off` は Jev を呼ばず記録も書かず、従来経路と同一。`on` は判定点ごとに Jev を先に 1 回呼び、全質問の confidence が閾値（`FF_JEV_MIN_CONFIDENCE`。共通既定 0.99、Noul の判定点 `novelty` / `retro` は組み込み既定 0.6。判定点別に `FF_JEV_MIN_CONFIDENCE_` に判定点名（大文字）を続けた変数）以上のときだけ判定を採用（exit 0）し、閾値未満（exit 10）と Jev の失敗・記録先へ書けない回（exit 11）はその判定点だけ従来経路へ落ちる二段構え。shadow の二重走行はしない。`FF_JEV_POINTS` で判定点別に外せ（設定済みの空値は 0 件）、`TYPESAFE_MODEL` 未指定なら閾値を較正した `jev-1.13.0` に固定する。採用 / fallback は作業ツリーの外の追記専用 JSONL（既定 `${XDG_STATE_HOME:-~/.local/state}/ff-dev-toolkit/jev-decisions/`。`--status` が実効パスを出す）に残り、`--summarize` で判定点別の採用率・帯別件数・後で人が覆した率（`--overturn`）を表にする。
- `/ace-curate` の新規性判定（読者が取るアクションが既存エントリと同一か）と `/retrospective` の観測同一性判定に、同じ質問 fixture `scripts/jev/questions/same-action.json` で `jev-decide.sh novelty` / `jev-decide.sh retro` を当てる切替節を足した。既定 `off` では手順・出力は従来どおり。state は日本語のまま渡す（英訳 A/B で差が検出されず、英訳コストが節約分を上回った実測に基づく）。
- `tests/jev-adapter` に K 節（切替入口の契約: off は通信も記録もしない・on だけでは課金経路が開かない・閾値未満と失敗は非 0 で従来経路へ・記録先へ書けなければ採用しない・置換されないプレースホルダは送らない・集計は空の記録を表にしない）を足した。
- 「Jev へ渡す判定対象を英語にすると精度が変わるか」を配線も質問文も変えずに測るため、既存の評価セットから「言語だけが違う」対を作る後処理 `scripts/jev/build-lang-ab-sets.ts` を追加した。`--extract`（母集団から決定的に N 件）/ `--template`（英訳対象の列挙）/ `--translate`（翻訳 fixture の適用）/ `--compare`（一致率・group 別・confidence 帯別・不一致 id の差集合）の 4 モード。英訳するのは判定対象の日本語データ（`state` の各フィールドと、state と対で判定される候補文 `questions.*.instructions.candidate`）だけで、識別子（ファイルパス・ASCII の id・質問文と criteria）は訳さない。翻訳 fixture は原文の内容ハッシュをキーにするので、同じ日本語には必ず同じ英訳が当たり、生成元が更新されて原文が変わればキーを引けず「翻訳の無い原文」で止まる（古い英訳を黙って使い続けない）。
- 判定不能を緑へ倒さない: 許可パス外に日本語が残る（混在言語）・翻訳の無い原文・空の訳・訳のコードスパン外に残った日本語・バッククォートが閉じずコードスパンを確定できない・使われない fixture 項目・重複キー・`_meta` に翻訳日 / 翻訳者が無い・母集団が要求件数に足りない・元セットや結果ファイルに重複 id がある・比較する結果の id 集合が違う・同じ id の `group` / `expected` / 質問 id が ja・en で違う・結果行に `match` / `predicted` / `usage.input_tokens` が無い・1 行に質問が 2 件以上ある・`--out` へ書けない・同じフラグを 2 回渡した、はすべて exit 2。
- `tests/jev-adapter` に J 節（39 件）を足した（検査 150 → 189）。

### 修正

- 終了コード誤読ガード（`guard-exit-code.sh`）と静的検出器 `tests/lib/exit-code-guard.sh` に `gate-exit-dropped` タグを追加。全件ゲートの起動行の終了コードを `$?` または変数として論理行をまたいで持ち越し、`exit $rc` で伝播も制御構文などで消費もされないまま終端する形（ログへリダイレクトした `run-all.sh` の起動行の次行に `rc=$?` と `echo` だけを置き、末尾の `exit $rc` を落とした形）を実行前に止め、起動行に `rc=$?; echo "EXIT=$rc"; exit $rc` を足す書き換え案を実値で示す。
- 同検出器の引用符処理を 3 点改善。二重引用符の中の `$(…)` は対応する `)` まで不透明に伏せ（内側の `"` を外側の閉じ引用符と誤認しない）、閉じていない引用符を持つ物理行は閉じるまで（最大 20 行）1 論理行に結合する（複数行の引用文字列の中間行を起動と誤認しない）、heredoc の本文は opener から終端行まで読み飛ばす（本文の対にならない引用符が後続の実行行を伏せない。未終端は誤検出とみなし読み飛ばした行を流し直す）。
- 既知の限界として、引数なしの `exit` / `return` はゲートの終了コードの伝播と見なさない（`run-all.sh` をログへリダイレクトした起動の直後に裸の `exit` を置く形は赤になる。`rc=$?; echo "EXIT=$rc"; exit $rc` へ書き換えると通る）。裸の `exit` が運ぶのは直前のコマンドの終了コードで、ゲートがパイプの手前段や background 起動の背後にあるときそれはゲートのものではないため、伝播として扱うと偽の緑が 5 形開く。
- ブロック境界の判定を先頭語で行う。`fi` / `done` / `esac` / `else` / `elif` / `then` / `do` / `;;` と閉じ括弧で始まる行は、条件やリダイレクトが付いていても構文の境界として扱い、終了コードの追跡をそこで閉じる（`elif` を挟む分岐や、リダイレクトの付いた `done` で閉じるループの最終コマンドがゲートである形を、正しい形として通す）。
- 失敗理由の一時ファイルに対するハードリンク数チェックが GNU coreutils 環境で常に「取得不能」へ倒れ、既存ファイルへの上書きが必ず拒否される問題を修正。GNU の `stat -f` は書式指定ではなくファイルシステム情報の表示であり、書式に見える引数を実在しない対象として扱いながら、実在する対象のファイルシステム情報は標準出力へ出す。そのため 2 つの呼び出しをコマンドとして繋ぐと両者の出力が混ざり、リンク数として読めない文字列になっていた。繋ぐ対象を代入そのものに変え、成功した側の値だけを採る形にした。
- この不具合により Linux 上では multi-agent の失敗分類が実行開始時の初期値のまま固定され、時間切れ・空出力・サンドボックス未確認のいずれもが「CLI が異常終了した」として案内されていた。分類が本来の理由へ更新されるようになり、時間切れに対する再実行案内と、時間を足しても直らない失敗に対する原因確認の案内が正しく出し分けられる。
- 回帰ガードを multi-agent-timeout の suite へ追加した。GNU と BSD の両方の意味論を再現する `stat` を順に PATH の先頭へ置き、どちらでも理由ファイルの再記録が呼び出し側へ届くこと、ハードリンク経由の上書きが拒否されリンク数が実数で名指しされることを検査する。開発環境と週次 CI は一方の方言しか踏めないため、両方を置いて初めて双方の分岐が両環境で測れる。
- 併せて、リンク数を一切取得できない環境（`stat` が無い・壊れている）でも上書きせず既定の文言で拒否理由を名指しすることを検査に加えた。この分岐はこれまでどの検査も踏んでおらず、取得失敗を許可側へ倒す変更が検査を素通りできる状態だった。
- 検査自身の空振りも塞いだ。置いた `stat` が PATH 解決で勝たなければ、検査は宿主の実体を触るだけになり本体が壊れていても緑になる。解決先が置いた実体であることを事前と各検査内の両方で確認し、外れた回は赤にする。
- `check-entry-format` の ID 形状ゲートが、旧 3 桁連番のまま 999 を超えて 4 桁へ到達した導入先の既存エントリ（`ACE-1000`〜）を弾いていた問題を修正（[公開 ff-dev-toolkit の報告](https://github.com/feel-flow/ff-dev-toolkit/issues/120)）。`ACE_ENTRY_ID_SHAPE` の単段を「3 桁ちょうど」から「3 桁ちょうど、または先頭ゼロ無しの 4 桁以上」へ広げた。採番規則は既存 ID の改名を禁じているため、桁数を 3 に固定すると改名以外に通す手段が無かった。
- 先頭ゼロの `ACE-0001`・2 桁以下の `ACE-1` / `ACE-01`・連番の無い Issue 由来 `ACE-i425` は従来どおり拒否する（判定が変わるのは 4 桁以上の旧連番だけ）。形状違反の誘導文と、同梱 PLAYBOOK テンプレート §エントリID規則の「妥当な形状」「既存 ID の扱い」を「旧連番形式（3 桁ちょうどは先頭ゼロ可、4 桁以上は先頭ゼロ不可）」へ揃えた。

## [0.126.0] - 2026-09-21

### 追加

- Jev（TypeSafe AI System One Model）の判定アダプタ `scripts/jev/jev-judge.sh` と offline 評価ハーネス `scripts/jev/jev-eval.sh` を追加した。state + 型付き質問（noul / choice / score）を 1 つの入口で投げ、判定・確率・confidence・usage・レイテンシを 1 行 JSON で返す。有効化は `FF_JEV_ENABLED=1` と API キー（環境変数 / ファイル / 既定パスの順に解決。値は出力と argv に出さない）の両方が要り、既定は Off。キー未設定・無効・HTTP ステータス種別・応答不正はそれぞれ別の終了コードで名乗る。
- 評価ハーネスはラベル付き JSONL を流し、一致率・質問 id 別・group 別・confidence 帯別（0.2 刻み）の精度、p50 / p95 レイテンシ、合計入力トークンと概算コストを表で出す。空セット・空行・読めない行・判定失敗は集計せず非 0 で止める。日英同内容の Choice 質問 5 対を同梱 fixture として置いた。
- 回帰 suite `tests/jev-adapter` を追加した（偽 curl による offline 実測。登録 143 suite）。
- ACE Playbook から `/ace-curate` の新規性判定・抽象度判定を Jev の Noul で offline 評価するための評価セット生成器 `scripts/jev/build-ace-eval-sets.ts` を追加した。Changelog の Helpful 行から正例 / 負例の対、抽象度レポートの候補と精読ラベル、直近版の候補と近傍エントリの組、の 3 セットを決定的に生成し、`--summarize` で候補単位の一致表と precision / recall を出す。Playbook は読むだけで書き換えない。
- 抽象度の精読ラベル fixture `scripts/jev/fixtures/ace-abstraction-labels.json`（機械候補 49 件 + 非候補 20 件）を追加し、`tests/jev-adapter` に生成器の決定性・件数・ラベル欠落・集計の検査（H 節）を足した（検査 82 → 106。合成 Playbook fixture で期待値・時点境界・fail-closed 経路まで固定）。

### ドキュメント

- 既存 Issue への着手時に工数見積もりブロックを確認し、未記入の案件を計測対象へ加える手順を追加。
- 判断確定前の一次情報確認、修正担当への裁定4区分、推奨案付きの方針確認を運用手順へ追加。
- レビュー待ち中に同じコミットへの既定モードの検査を並走できる条件と、全件モードを並走させない制限を明記。

## [0.125.0] - 2026-09-19

### 変更

- `claude-hooks-path` suite が、開発元リポジトリ専用の PreToolUse hook `guard-commit-identity.sh`（実効 git identity が検査用の合成値 `fixture` / `*@example.invalid` のときに `git commit` / `git push` を止める）の登録経路と deny / allow 行列（引用符付き値・引数全体の引用・片側だけの `-c user.*=` 上書き・単独 `&`・バックスラッシュ継続行を含む）を固定するようになった。導入先（`.claude/settings.json` に当該 hook の定義が無い構成）では従来どおり skip する
- `git-fixture-isolation` の consumer 名簿へ `tests/claude-hooks-path/verify.sh` を追加し、合成 identity の値を直書きせず fixture の `git config --get` から組み立てる規約を同 suite にも適用した
- `PUBLIC-SURFACE.md` の内部 `FF_*` 一覧へ `FF_DEV_TOOLKIT_SKIP_COMMIT_IDENTITY_GUARD`（上記 hook の迂回用環境代入。開発元専用）を登録した

## [0.124.0] - 2026-09-19

### 追加

- `knowledge-lookup` スキルと同梱 `scripts/knowledge-lookup.sh` を追加。ACE Playbook と振り返り観測台帳（`docs/08-knowledge/OBSERVATIONS.md`）を同じキーワードで 1 回引き、状態（ACE の active / deprecated / archived、台帳の active / promoted / mitigated / archived）で切り分けて返す。`--promoted-open` は台帳の promoted エントリのうち昇格先 Issue が open のものを列挙し、state を確認できない参照は `未確認` として隠さない
- `/retrospective` の観察チェックリストへ第 0 項「promoted × open の突き合わせ」を追加し、観測台帳の読み出し経路（実装・レビュー前は `/knowledge-lookup`、導入先の配線は `/ace-setup` Step 4）を本文へ明記。git-workflow「着手前の Playbook 参照」は観測台帳も同じ導線で引く規定へ拡張し、`/ace-setup` Step 4 に入口文書への読み側配線を追加

## [0.123.0] - 2026-09-19

### 変更

- Markdown 本文へ script で文字列パッチを当てるときの規律を `docs-template/05-operations/deployment/markdown-patch-discipline.md` へ 1 本化した。heredoc ではなく coding ヘッダー付きの script file にする / 値はシェル変数ではなく `sys.argv` で渡す / パッチと後続コマンドを同じ実行にまとめない、の 3 点を含む
- 本文パッチを行う 6 スキル（`ace-curate` / `close-issue` / `create-issue` / `refine-issue` / `retrospective` / `out-of-scope-issue`）が同規律を参照するようにした。これまで規律は 2 スキルに別々の文面で書かれ、残る 4 スキルには 1 文字も無かった
- 参照が 1 本でも消えると赤になる検査 `tests/markdown-patch-discipline-refs` を追加した

## [0.122.0] - 2026-09-18

### ドキュメント

- `docs-template/05-operations/deployment/workflow-principles.md` に原則4「定型判断の即決と熟慮の起動条件」を追加した。規定は推論で導出できる上位視点で書き、導出できない事実だけを具体に残し、繰り返し外れる判断は機械ゲートへ移す。定型判断は既存の表を機械適用して即決し、熟慮を起こす検知可能なトリガを既存 5 規定への索引として 1 箇所にまとめた（見出し「3つの運用原則」は「運用原則」に改名）
- `/retrospective` の「昇格閾値と特急レーン」に、closed 済み対策が再発したときは前の対策と同じ型（規定文言・参照経路・needle・名簿の追加）を再提案せず、構造を変える案だけを候補にする規定を追加した。`tests/retrospective-contract` が禁止と許可を対の針で固定する

## [0.121.1] - 2026-09-18

### 修正

- レビュー重大度パーサーが、ラベルとコロンをまとめて markdown 強調で囲んだ件数行（`- **Critical:** 0` / `- **Critical:** なし` / `- *Critical:* 0`、全角コロンの `- **Critical：** 0` を含む）をゼロ件として認識せず、Critical 0 件のレビューでも `CRITICAL_BLOCK` マーカーを立てていた問題を修正した。強調記号がコロンの後ろへ来るため、ラベル側の強調許容でも件数値側の強調許容でも吸収できず、該当行が件数行ではなくラベル付き指摘行として分類されていた。強調で囲まれた件数ゼロ（`- Critical: **0**`）の修正では届かない別経路で、レビュー本文の書式は実行ごとに揺れるため、同じ差分・同じ 0 件でもレビューゲートが通ったり落ちたりする状態が残っていた
- コロン形は受理判定（レビュー本文が実体を持つかの判定）と Critical 検出の両方、および critical / warning / suggestion の全ラベルで共有されるため、今回の緩和は両判定・全ラベルへ同時に効く。強調コロン跨ぎの非ゼロ件数（`- **Critical:** 1`）と実際の指摘は従来どおり Critical として検出し、critical 以外のラベル（`- **Warning:** 0` / `- **Suggestion:** 0`）が Critical 検出へ漏れることもない
- あわせて、bullet を持たない強調コロン跨ぎの件数行（`**Critical:** 0`）が受理ゲートで弾かれ、その観点の結果が欠測として扱われる問題も解消した。件数行は値を行内に持つ自己完結行として bullet を必須にしていないため、この形も受理する
- あわせて、ラベルとコロンをまとめて強調した bullet なしの指摘行（`**Critical:** 認証チェックの欠落`）が受理も検出もされなかった問題を修正した。行頭強調の指摘行はラベル直後に強調記号を必須としていたため、強調がコロンの後ろへ回るこの形はどの分類にも該当せず、同じ本文に件数行が 1 行でもあると「本文は受理されたが Critical は 0 件」という無音の見落としになっていた
- critical 見出し配下でゼロ宣言の後ろの箇条書きを実所見に数えない抑止について、抑止のきっかけを**ラベルを見て**判定するようにした。これまでは重大度ラベルを問わずゼロ件数行であれば抑止が掛かっていたため、critical 節に `- Warning: 0`（および強調形の `- **Warning:** 0`、集約形の `- **Suggestion:** 0 / **Critical:** 2`）が置かれていると、その後ろに書かれた本物の Critical 指摘が検出されなかった。ラベルを持たないゼロ件報告行と散文のゼロ宣言は従来どおり抑止のきっかけになる

## [0.121.0] - 2026-09-18

### 変更

- レビュー走行中の編集抑止ガードが、書き込み先ではなくツール経路で止めていたため、レビュー結果の破棄を決めるリビジョン指紋に映らない書き込みまで拒否していた。gitignore 済みのパスと作業ツリーの外への書き込みを、`Edit` / `Write` / `MultiEdit` / `NotebookEdit` でも Bash 経由でも通すようにした。レビュー待ち時間に勧めている GitHub 側の作業（`gh` の出力をファイルへ受ける形）がそのまま実行できる
- 緩めたのは判定できた書き込み先だけで、判定できない形（変数展開・コマンド置換・読めないスクリプト・未終端 heredoc）と `git check-ignore` を起動できない回は従来どおり走行中は拒否する。書き込み先が別の場所を指す記号リンクのときは、リンク先で判定し直す
- あわせて、ノートブックの編集ツールが渡す `notebook_path` を読むようにした。以前は書き込み先を取り出せず、レビュー出力先への書き込みまで拒否していた

### 修正

- レビュー重大度パーサーが、markdown 強調で囲まれた件数ゼロ（`**0**` / `*0*` / `__0__`）をゼロ件として認識せず、Critical 0 件のレビューでも `CRITICAL_BLOCK` マーカーを立てていた問題を修正した。ラベル側の強調は以前から許容していたが、件数値側の強調は許容しておらず、該当行が件数行ではなくラベル付き指摘行として分類されていた。レビュー本文の書式は実行ごとに揺れるため、同じ差分・同じ 0 件でもレビューゲートが通ったり落ちたりする状態になっていた
- ゼロ語（`なし` / `none` / `指摘なし` / `指摘 0 件` など）についても同様に、強調で囲まれた形をゼロ件として扱うようにした。件数値側だけを直すとゼロ語側に同根の非対称が残り、`- **指摘なし**` / `- **なし**` が偽の Critical として発火し続ける。あわせて、本文が強調付きゼロ語だけのレビュー応答が受理ゲートで弾かれる（その観点の結果が欠測として扱われる）問題も解消した
- 強調付きの非ゼロ件数（`**1**` など）と、強調された実際の指摘は従来どおり Critical として検出する。ただし**同一の重大度スコープにゼロ宣言が先行する場合は従来どおり抑止される** — 強調形のゼロ宣言（`- **なし**` 等）もゼロ宣言として扱うようになったため、「ゼロ宣言の後ろに実所見を続けた矛盾レポートは見出しスコープ判定では数えない」という既存の限界が、強調形にも及ぶ。件数行を併記していれば従来どおり件数行の判定で検出される
- 起票ラベル契約ガードが優先度ラベルを `priority:` という綴りでしか判定しておらず、別の命名規則（例 `P1-High`）を採るプロジェクトでは優先度の欠落を検出できないうえ、その優先度ラベル自身が種別として充足していた。優先度の水準語は推奨ラベル構成の正本から、綴りは対象リポジトリのラベル一覧から引くようにして、別命名でも優先度系統を判定する。欠落を伝える文面の例示もそのリポジトリで実在する綴りになる
- 別命名の判定は「正本の綴りの優先度ラベルが対象リポジトリに 1 件も無い」ときにだけ働き、さらに同じ命名のまとまりが推奨ラベル構成の水準の過半を覆う場合に限る。順序を持つ別の軸（見積もり規模など 2 水準だけのもの）を優先度と読み違えて正しい起票を止めないため。既定の `priority:` 命名のプロジェクトでは判定は従来どおり
- あわせてラベル照合の内部実装から 1 件あたり 2 つのプロセス起動を除いた。上限に近い数のラベルを持つリポジトリで、起票 1 回あたりの所要が実測 2281 ミリ秒から 723 ミリ秒へ短くなる

## [0.120.0] - 2026-09-18

### 変更

- 委譲先の background 実行を止める PreToolUse ガードに、名簿（長時間ゲートの綴り）に依らない一般トリガを追加した。サブエージェントが任意のコマンドを `run_in_background: true` で明示的に起動した場合は、コマンド名に関わらず deny する。判定材料は構造化フィールドだけでコマンド本文を解析しないため、散文由来の誤検知面は増えない。親（メインセッション）の意図的な background 運用は従来どおり対象外。
- ハーネスの自動 background 化（Bash ツールの `timeout` 未指定・過少）に対する検出は従来どおり名簿に限定される。名簿の綴りはガード本体の `LONG_GATE_ROSTER` 1 行が正本になり、3 段の前置フィルタと判定がすべてそこから作られる。綴りを 1 つ足せば全段に効くため、一部の段だけが広がって新しい綴りが判定に到達しない状態が起きなくなった。
- 名簿に変異マトリクスの実行スクリプト（`run-mutations.sh`）の綴りを追加した。全件ゲートの既定一覧に載らない設計のため、自分の綴りで起動するしかないスクリプトである（スクリプト自体は本版で変更していない）。
- deny の本文と発火ログが、ラッパ（`bash`）ではなく実際に走るコマンド名を名乗るようになった。
- 委譲オーケストレーションの運用文書を、上記のトリガ 2 系統（名簿に縛られない明示 background / 名簿に縛られる自動 background 化）に追随させた。名簿へ載せられない綴り（suite 共通の入口）が在ることと、その経路が開いたままであることも明記した。
- 同期手順の契約検査 sync-sha-contract に、同期サイクルの in-flight 判定と Release 反映遅れの吸収について 15 件の針を追加した。いずれも SSOT 専用の検査で、公開チェックアウトでは従来どおりスキップされる
- 同 suite のヘッダへ、針が当たらない入力（検査対象の不在・空ファイル）で赤になることの実測と、15 変異それぞれの検出結果を記録した
- 上記の宣言を足したことに伴い、全件ゲートの登録照合が使う免除名簿から sync-sha-contract を外した。宣言を後から足した suite が名簿に残ると「未実測」を主張し続ける形になり登録照合が赤になる

### ドキュメント

- クロスモデルレビューのスキル手順に、新しいブランチでの初回レビューには `--fresh` が要るという前提を明記した。未解消 Critical の系列ガードが持つ「unfiltered full review なら新シリーズを自動開始する」逃げ道は、`--mode cross-model` と `--perspective` を使う標準の起動形では構造的に発火しないため、新ブランチの初回は必ず一度中断していた。前のブランチがすでにマージ済みでも同じで、系列 ID はダイジェストのためガード側に到達可能性を判定する材料が無い。同じブランチの 2 回目以降に `--fresh` を付けるとラウンド間の Critical 持ち越しが失われる点も併記した。
- クロスモデルレビューの運用文書にも同じ前提を追記した。「フルレビューなら手動退避は不要」という既存の記述が成立するのはフルレビューだけで、観点を絞る標準の起動形は自動開始に構造的に入らない。

## [0.119.0] - 2026-09-18

### 変更

- PreToolUse の Bash ガード 5 本（effort-actual / issue-labels / long-gate-background / review-in-flight / exit-code）が個別に持っていた heredoc 本文の除去処理を、共有ヘルパ `tests/lib/heredoc-strip.sh` へ 1 本化した。引用符や算術式の中に現れた heredoc の開始記号を本物の heredoc と誤認して以降の行を捨てていた形は「未終端」として区別され（rc 3 で本文除去前の生コマンドを返す）、awk が使えない環境は 0 / 3 以外の rc で返るので、各ガードが自分の fail-open / fail-closed 契約で分岐できる。ヘルパ自身の回帰 suite（`tests/heredoc-strip/`）を追加した。

### 修正

- 終了コード検出器（`tests/lib/exit-code-guard.sh` の `gate-exit-swallowed`）が、全件ゲートの起動を単独の `&` で background にした形（ログへ出力を向けたゲート起動の直後に `& echo started` が続く形）、波括弧・丸括弧のグループ実行、末尾区間が環境代入やラッパで始まる形（`; FOO=1 echo done` / `; command tail -5 log`）を取りこぼしていた穴を塞いだ。リダイレクト由来の `&`（標準エラーを標準出力へ向ける形など）とゲートを含まない行の `&` は区切り子と見なさない。PreToolUse ガード `guard-exit-code.sh` は同じ検出器を使うので、これらの形も止まるようになった（既知の限界一覧から削除）。
- ASDD ゲート（`hooks/asdd-hook-gate.sh` の `asdd_hook_enabled`）の戻り値契約を明文化した: 0 = 有効、3 = 機能無効、それ以外 = 検証不能（`.asdd/config.json` があるのに Node.js が無い、設定を読めない）。既存の `|| exit 0` 呼び出しは挙動不変。fail-closed 契約を持つ `guard-exit-code.sh` はこの値を読むようになり、検証不能のときは候補コマンド（`$?` / `PIPESTATUS` / 全件ゲートの起動を含む Bash 呼び出し）に限り判定不能として止める。機能を無効にした環境は従来どおり無音で通る。
- レビュー走行中ガード（`guard-review-in-flight.sh`）が、走行中ロックまたはレーンが生きている間、Bash 経由で作業ツリー内のファイルを書き換えるコマンドも止めるようになった。対象は出力リダイレクト（上書き・追記・標準エラー込み）、`tee` / `sed -i` / `perl -i` / `cp` `mv` `rm` `mkdir` `touch` `chmod` / `patch` `dd` `tar` `zip` `gzip` `curl -o` `wget` `sort -o` / `find -delete` / `git rm` `git clean` など（走査ライブラリ `tests/lib/review-write-scan.sh` の head 表が正本）と、書き込みマーカー（`open(…, "w")` / `write_text(` / `writeFileSync(` 等）を含むインタプリタのプログラム（`python3 -` へ heredoc で流す本文、`-c` / `-e` のインライン、script ファイル）。`bash -c` と sh 系の heredoc、`$(…)` とバッククォートの本文、`source` / `.` / `./script` の直接実行は本文を再帰的に判定する。引用符の中の `;` や改行を含むインラインプログラム、単独の `&` で繋いだコマンドも区間として正しく扱う。
- 書き込み先は cwd の物理パス基準で解決する（`cd` の追跡、コマンド内の代入と環境変数の展開、`$(mktemp …)` の代入は一時領域扱い）。作業ツリーの外（scratchpad / `mktemp -d` / `/tmp`）、`/dev/null`、レビュー出力先 `.review-results/`、読み取り専用の形（`sed -n` / `python3 -c 'print(1)'` / マーカーの無いプログラム）は通す。書き込み先を判定できない形（変数展開・コマンド置換・読めないスクリプト・stdin から読むプログラム・未終端 heredoc・`cd` 先が不明な相対パス）は走行中に限り deny 側へ倒す。
- deny の理由文に書き込み先（または判定できない理由）と下書きの退避先を出し、抜け道 `FF_REVIEW_LOCK_OVERRIDE=1` を git 以外のコマンドの区間先頭にも置けるようにした。ロックが無いときの挙動は変わらない。
- `check-version-claims.sh` が既定ブランチの fetch に失敗したとき、git が出した原因（接続・認証・remote 設定など）を停止メッセージの末尾へ載せるようにした。URL に含まれる資格情報は表示前に伏せる
- テスト fixture が委譲する実 git の解決を `/usr/bin/git` の直書きから PATH 経由または呼び出し側からの注入へ改め、ホストの git 障害を PATH 先頭のシムで回避できるようにした（mbcs-guard-failclosed / changelog-fragments）
- adapter-base-ref-freshness のレビュー系列 ID 検査を、関数の部分抽出ではなく orchestrator 全体の読み込みへ改め、未定義関数の呼び出しが `command not found` を漏らしたまま緑になる形をなくした

## [0.118.0] - 2026-09-17

### 変更

- `tests/run-all.sh` の登録照合が、新設 suite の `verify.sh` に `# 空振り検出:` 宣言（検査の針が当たらない入力で赤になる実測の記録。本文必須）を要求するようになった。既存 suite は `MISS_PROBE_BASELINE` で免除し、名簿は縮める方向にしか動かさない（宣言を足した suite が名簿に残る・名簿に実在しない名前がある・本文の無い宣言は、いずれも赤）。宣言ダンプ `FF_RUN_ALL_DUMP_DECLARATIONS=1` の 1 行は末尾に probe 列（本文付き宣言の有無）が増え、`名前:skip:yes:no:bad:probe` の 6 列になる

## [0.117.0] - 2026-09-17

### 追加

- `bundle` ラベル（子 Issue を全件 1 ブランチ・1 PR で束ねて対応する着手単位。`epic` はカテゴリの入れ物のまま）を推奨ラベル構成に追加し、起票・着手・完了・統合の各スキルがラベルで作業単位を判定するようにした。`create-issue` は `--bundle`（ラベル付与 + 表題接頭辞）と `--parent N`（同梱の sub-issue 紐付けヘルパで sub-issue 化）を受け、AC 粒度チェックに「1 Issue = 1 PR で閉じる単位か / 親を付けたか」を足した。`out-of-scope-issue` は主要語検索より先に open な bundle を列挙し、統合先の選択肢を「コメント追記」「bundle の sub-issue として起票」の 2 択にして、親無し・ラベル無しの単独 Issue を作らない。`retrospective` は導入先の規律に関する提案を規律 bundle へのコメント追記へ既定で回す。`spec-driven` は `bundle` を指定されたら子を全件読んで 1 PR の作業単位に、`epic` を指定されたら配下の bundle を提示して止める。`close-issue` は bundle + 子の全件で AC を照合し、PR 本文の `Closes` の欠けを検査する。配布ドキュメントの Git Workflow に「bundle（子を全件 1 PR で束ねる着手単位）」節と挙動表を置き、docs-gates の契約で固定した。
- 新スキル `workflow-doctor` を追加した。導入先の入口規範（CLAUDE.md / AGENTS.md / `.cursor` / `.github/copilot-instructions.md` / グローバル CLAUDE.md / Stop hook）が `out-of-scope-issue` の判定順（YAGNI → 同 PR インライン → 既存 bundle へ追記 → bundle 単位で新規）を上書きしていないかを read-only で検査し、旧文言（該当行）・節の必須語・hook の reminder・bundle の受け皿・ラベルの実在・親無し Issue・`RETROSPECTIVE_FILING` を重大度付きで報告する。`--fix` は意図的に持たず、置換案を `FIXTEXT` 行で印字する。検査語は固定文字列と `.*` だけで書き（BSD grep の C ロケールで多バイトの文字クラスが一致 0 件になる fail-open を避ける）、grep の失敗は「0 件」に畳まず FAIL にする。

### 変更

- `/retrospective` `/ace-curate` `/ace-refine` の base 先行ガードで `git fetch` が失敗したとき、git が出した原因を停止メッセージの末尾へ載せるようにした（4 箇所すべて同じ形。remote URL の資格情報部は表示前に伏せる）

### 修正

- `guard-background-cwd.sh`（Bash の cwd ガード）が `cd -P /abs` のようにオプション付きで絶対パスへ移動する `cd` を誤って警告していたのを修正した。`cd` のオプション（`-L` / `-P` / `-e` / `-@` と結合形）を読み飛ばしてから絶対パス判定するようになり、この形は無音になる。オプションのあとに相対パスが続く形（`cd -P sub` 等）は従来どおり検出する。
- `set -o pipefail` 配下でパイプの下流に `grep -q` を置くと、一致した時点で grep が読むのをやめて上流の `printf` / `echo` / `cat` が EPIPE で死に、パイプライン全体が非 0 になる（一致が「不一致」へ反転し、否定形は偽の緑になる）欠陥を、同梱スクリプトとテストの残存箇所すべてで解消した。対象は merge-cleanup / multi-agent / codex-review テンプレートと、docs-gates / guard-issue-labels / update-check / auto-update-hook / multi-agent-serialization / run-all の各テスト。
- tracked な shell スクリプト全体へこの形の再混入を検出する横断ガードを追加した。走査の実装は `tests/lib/pipefail-grep-q.sh`、実行は run-all の自己検査 suite から行う。git が使えない・走査器が壊れている・tracked 一覧が空のときは「違反 0 件」を主張せず検査不能として非 0 で止まる。
- ガードの案内には禁止形だけでなく代替（here-string の `grep -q` / `case` / `[[ =~ ]]` / ファイルを直接渡す形 / 入力を読み切る `grep -c`）と、payload が原理的に小さい箇所のための行末マーカー `# pipefail-safe:` による除外宣言を明記した。
- 統合レポートの Critical 検出が、Critical 見出しのゼロ件宣言の後ろへ置かれた裏取り・補足の箇条書きを実所見として数え、どの CLI も Critical を報告していないレビューで CRITICAL_BLOCK マーカーが立つ偽陽性を修正した。critical 見出しスコープ内でゼロ宣言（明示ゼロ・ゼロ件報告行・空所見語彙の bullet・bullet 無しの散文ゼロ宣言）を観測したら、そのスコープの残りの bullet を実所見に数えない（抑止は次の見出しで解除）。ゼロ宣言の無い Critical 節の指摘は、位置参照を持たない散文 bullet も含めて従来どおり検出する

### セキュリティ

- 失敗理由を受け渡す一時ファイルへ書くとき、既にそこに在る実体を掴まないようにした。共有 /tmp のようにパスを他ユーザーが先に取れる場所で、シンボリックリンク（リンク先がデバイスや FIFO でも）・ディレクトリ・他人所有のファイル・ハードリンクされたファイルはいずれも掴まず、無関係のファイルを空にしたり書き換えたりすることがなくなる。
- 掴んでよいのは自分がその実行の中で作った通常ファイルだけで、その再記録も一度消してから排他生成で作り直す（下見と書き込みの間にすり替えられる隙を狭める）。
- 掴まなかった回・理由ファイルを消せなかった回は、黙って続けずに stderr へ警告を出す（同じパスの後始末の警告は 1 実行につき 1 回だけ）。理由を運べない回の案内は従来どおり終了ステータス由来の一般文言へ縮退する。
- アダプタのタイムアウト理由とレビュー系列の失敗理由の 2 経路は、同じ関数で書き込む（片方だけ直った状態へずれないようにするため）。

## [0.116.1] - 2026-09-16

### 修正

- 週次の公開 CI が、全スイート通過にもかかわらず赤になっていた問題を修正した。ソースリポジトリ専用のスイート 3 件が除外名簿から漏れていたため、それらが実行対象へ入って環境都合でスキップし、「許容名簿に無いスキップ」の検査で失敗していた。該当スイートを除外名簿へ追加し、除外理由をコメントに明記した。あわせて、ルート直下の指示文書の一致を検査する新しいスイートも同じ理由で除外名簿へ入れた

## [0.116.0] - 2026-09-16

### 追加

- ルート指示文書が複数ある構成（Claude Code が読む `CLAUDE.md` と、他ホストが読む `AGENTS.md`）で、2 文書の記載一致を検査する回帰 suite `tests/root-instructions-parity/` を追加した。対象ファイルはホスト経路の正本表から導出し、ホスト固有の差は文書側へ `host-specific` マーカーで宣言した区間だけを比較から外す。マーカー外の本文は行単位の完全一致を要求し、宣言した区間の中身が 2 文書で同じ場合（マーカーの腐り・一方を verbatim コピーで置き換えた状態）や、一方が symlink / hard link になっている場合も赤にする。外部コマンドに依存せず、正本表を持たないチェックアウトでは suite 全体をスキップする

### 変更

- ホスト経路パリティ検査（`tests/host-route-parity/`）の契約表の読み方を「1 経路につき正本ファイル 1 件」から「経路の届け先 1 つにつき正本ファイル 1 件」へ変えた。1 経路が複数の届け先を持つ場合、従来は片方のファイルに検出語があれば緑になり、もう片方の届け先へ規定が 1 行も届いていない状態が機械的に許容されていた。届け先と正本ファイルの対応づけは並び順ではなく配下関係で決め、同じファイルが 2 つの届け先へ対応づいた場合と、どの届け先にも対応づかない正本ファイルがある場合を名指しで赤にする。複数の届け先を持つ経路を宣言している正本表は、契約行の正本ファイル列を届け先ごとの列挙へ更新する必要がある
- 正本表の 4 表を読む実装（sentinel の切り出し・行と列の分解・経路 ID からの引き当て）を `tests/lib/host-parity-tables.sh` へ切り出し、`host-route-parity` と `root-instructions-parity` で共有するようにした。既存検査の出力は変わらない

## [0.115.2] - 2026-09-16

### 修正

- 配布先 checkout（公開リポジトリ単体）で回帰スイートの `run-all` が awk の fatal で中断していた問題を修正した。走査対象にリポジトリ直下の `scripts/*.sh` を無条件で渡しており、そのディレクトリを持たない配布先では glob が展開されずリテラル文字列が awk へ渡っていた。配置を判定してから走査対象を決める形へ変更し、ソースリポジトリなのに当該ディレクトリが無い場合と、配置の標識が食い違う場合はいずれも失敗として報告する（配布先扱いへ倒さない）。ソースリポジトリ側の走査件数は変更していない

## [0.115.1] - 2026-09-16

### 修正

- 配布先 checkout（公開リポジトリ単体）で回帰スイートの 2 suite が恒常的に失敗していた問題を修正した。`review-freeze-contract` はソースリポジトリかどうかを `plugins/ff-dev-toolkit` という path 形状で判定していたが、公開リポジトリも同じ形状を持つため常にソース扱いになり、存在しない `docs/05-operations/DEPLOYMENT.md` を要求していた。`retrospective-contract-selftest` は fixture を組み立てるとき、ソースリポジトリにしか無い観測台帳（`docs/08-knowledge/OBSERVATIONS.md`）を配置に関わらず置いていたため、fixture だけが実際の checkout より検査 1 件多くなり侵食ガードが赤になっていた。どちらも配置の判別をソースリポジトリ固有の標識へ揃え、fixture が実行中の配置を模写するようにした。ソースリポジトリ側の検査件数は変更していない

## [0.115.0] - 2026-09-16

### 追加

- 委譲先のサブエージェントが全件ゲート（`run-all.sh`）を background で起こして完了を追わずに停止する事故を、PreToolUse ガードで実行前に止めるようになった。対象は run-all.sh だけで、依存インストール等の綴りは含めない（自然文へ紛れ込む綴りは、引用符を跨ぐ近似的なコマンド分割と組み合わさって無害なコマンドの誤検知を生むため）。`run_in_background: true` に加えて、Bash ツールの `timeout` が未指定 / foreground 上限（既定 600000 ミリ秒・`FF_LONG_GATE_FOREGROUND_TIMEOUT_MS` で変更可）未満のためハーネスに自動 background 化される形も同じ抜け道付き deny で止め、foreground での再実行・ゲートの分割・`FF_LONG_GATE_BACKGROUND_ACK=1` の抜け道を案内する。**発火するのは委譲先（サブエージェント）の呼び出しだけ**で、オーケストレータ自身が意図的に background でゲートを回す運用は対象外（hook 入力の `agent_type` の有無で判別する）。発火と抜け道通過は `${TMPDIR}/ff-dev-toolkit-delegation-guard/` 配下の session_id 別ログへ追記され、どの子が起こしたかの追跡と発生回数の計測に使える

## [0.114.0] - 2026-09-16

### 追加

- Bash ツールの実行前に終了コードの誤読・握り潰しを止める PreToolUse ガードを追加した。測りたい処理の終了コードを運ばない 3 つの形（全件ゲートの起動を含む行が診断・出力整形で終端している / head・tail・less・more・cat・tee・wc で終わるパイプラインの直後で終了コード変数を読んでいる / PIPESTATUS を参照している）を実行前に停止する。切り出しが一意に決まる形では、検出した実コマンドを書き換えた案を示す（決まらない形では一般形だけを出し、誤った案内をしない）。
- 判定は同梱の静的検出器 tests/lib/exit-code-guard.sh をそのまま再利用し、ガード側は判定規則を持たない。静的検出器の入口はいずれもファイルを入力に取るため、エージェントがその場で組み立てた Bash 呼び出しには原理的に届かなかった。このガードはその走査面だけを足す。
- 単体起動・短絡する連結・推奨形（終了コードを変数へ取ってから伝播させる形）・単一引用符の内側に同じ綴りが現れるだけのコマンド・heredoc 本文は素通しする。どうしても止まる形で実行したい場合はコマンドの先頭に FF_EXIT_CODE_ACK=1 を付ける。ガードごと無効化する場合は環境変数 FF_DEV_TOOLKIT_SKIP_EXIT_CODE_GUARD=1 を設定する。
- このガードだけは判定を完了できないときに素通しせず、判定不能である旨を出して停止する（検出器の欠落・破損、走査 awk の失敗、jq フィルタの実行失敗、検出器出力の解釈不能）。停止する面は終了コード変数・PIPESTATUS・全件ゲートの綴りを含む候補コマンドに限るため、検出器が壊れても無関係な Bash 呼び出しは止まらない。停止用の JSON を組み立てられない場合も黙って許可へ落ちず、終了コード 2 と標準エラー出力でブロックする。
- run-all のサマリーが、実行した suite の経過秒（elapsed-sec）と 1 秒以上の遅い順（slowest、最大 8 件）を出すようになった。未実行の suite には秒を付けず、時計が取れない環境では計測行を出さずに完走する。

## [0.113.0] - 2026-09-15

### 追加

- GitHub の sub-issues API で親子 Issue を紐付けるとき、`gh api -f sub_issue_id=` が値を文字列で送って全件 422 になる取り違えを、呼び出し口のヘルパと PreToolUse ガードで止めるようになった。ヘルパは Issue 番号から database ID を解決して型付きの `-F` で送り、失敗時は HTTP 本文を出して 1 件目で止まる。ガードは `-f sub_issue_id=` と、同じ API の integer フィールド `after_id` / `before_id` を実行前に抜け道付き deny で止め、`-F` とヘルパを案内する。対象を `gh api -f` 全般へは広げない（GraphQL の query や REST の base、per_page は文字列として正しい）
- レビュー凍結レーンの名簿がホストのレビュアー実体へ追随しているかを、セッション開始時に自動で突き合わせる `SessionStart` hook（`hooks/check-review-roster-drift.sh`）を追加した。名簿から落ちたレビュアーが増えたこと・実体から消えたことを通知する。無音で終わるのはレビュアー実体が 1 つも見つからない環境（当該プラグイン未導入）と一致した場合だけで、走査が成立しない回（ディレクトリを列挙できない・`agents/` が無い・名簿を抽出できない等）は「一致」ではなく「判定不能」として通知する。同じプラグインの版違いの写しが併存する環境では、最新版（版を読めないときは写し全体の和集合）を 1 つの判定へ畳むので、名簿を直したあとに古い写しが通知を出し続けることはない。`FF_DEV_TOOLKIT_SKIP_REVIEW_ROSTER_CHECK=1` で無効化できる
- 公開面の一覧 `plugins/ff-dev-toolkit/PUBLIC-SURFACE.md` を配布物へ同梱した。skill の起動名・hooks・導入先へ配置されるパス・`FF_*` 環境変数について、互換性を約束する「契約」と予告なく変わる「内部」を区別して列挙している。公開 README からも導線を張った
- 配布物に現れる `FF_*` 環境変数をすべて契約と内部のどちらかへ分類した。未分類が残っていないことは回帰ゲートが両方向の集合一致で検査するため、新しい環境変数を足して一覧へ載せ忘れると赤になる
- CHANGELOG へ破壊的変更を記録する規約を決めた。契約側の要素を削除・改名・意味変更したときは、各版の先頭に置かれる `### 破壊的変更` 節へ、何が変わったかと導入先の復旧手順を書く。内部の変更は従来どおり変更・削除の節に書く

### 変更

- ace-curate の索引行の書き方を「索引テーブルのヘッダ行の列順を読んでから値を並べる」手順に変えた。ヘッダは導入先ごとに列順が違うため、固定の列順の雛形を写すとカテゴリ列にタイトルが入った索引行が量産される。ヘッダがタイトル先の Playbook では従来どおりタイトル先で入る
- check-category-size が PLAYBOOK.md のエントリ一覧節の索引テーブルを検査するようになった。ID 列とカテゴリ列の位置をヘッダ行から読み、各行のカテゴリ列をエントリ本文の Category 値と突き合わせて、食い違い・列数不一致・空欄を警告する（終了コードは変えない）
- 索引行のセル区切りを GFM に合わせ、インラインコードスパンの中の素の縦棒も列を増やすものとして扱うようにした。GitHub 上で列がずれて描画される索引行を検出できる

### 修正

- `/ace-refine` の archive リンク検査（`check-archive-links`）が、YAML frontmatter で始まるアーカイブファイルの冒頭注記を認識するようになりました。従来は 1 行目の frontmatter 区切りで冒頭走査が打ち切られ、Parent ブロック内に「保全本文内の相対リンクは live 基準」注記があっても「冒頭注記 なし」と判定して exit 1 になっていました。docs の frontmatter が必須なプロジェクトでは、注記を追加しても refine の完了条件（全ゲート exit 0）を満たせない状態でした。
- Claude Code セットアップ手順書（docs-template/SETUP_CLAUDE_CODE.md）が CLAUDE.md 生成ブロックの外で案内していたパスを、手順書をコピーした先のプロジェクトから解決できる表記へ統一した。配布元にしか無い docs-template/ 起点の参照、階層を落とした実装パターン文書の参照、リンク文言とリンク先の食い違い、実体の無い文書への参照を解消している
- 同手順書で、初期展開の対象外にある文書への Markdown リンクを、コピー元パス付きの案内テキストへ変更した。初期展開の直後にリンク切れにならない
- docs-template-portability の検査を、生成ブロックの中だけでなく外の参照にも広げた。コピー後に解決しないパスや、初期展開の対象外へのリンクが混入した時点で赤くなる
- 週次 public run-all が checkout 直後に `origin/HEAD` を remote の既定ブランチへ向けるようになりました。`actions/checkout` は `git clone` と違い `refs/remotes/origin/HEAD` を置かないため、既定ブランチの解決に `origin/HEAD` を使う ace-curate の保護判定が公開 CI で全シナリオ失敗していました。
- 週次 CI の checkout 直後に置いたランナー特性への対策が開発元側 workflow だけに入る非対称を、既存の changelog-fragments ゲートが step 名の突き合わせで検出するようになりました。
- ホスト経路パリティ検査（`tests/host-route-parity/`）の README の変異表へ、「経路表が届け先として宣言している直下の指示文書を削除する」変異を追加した。検査ロジックは変更していない。同検査は届け先の宣言と実体を集合一致で照合するため、1 経路に複数の届け先を宣言すると「宣言に無い文書の新設を拒否する」向きに加えて「宣言した文書の不在を拒否する」向きにも働く。開発元リポジトリでの実測では、宣言だけを足して実体を置かない状態は失敗 2 件・終了コード 1 になる

## [0.112.1] - 2026-09-15

### 修正

- `/retrospective` が観測台帳へ記録する前に、デフォルト統合ブランチの先行を照合するようになった。台帳は統合ブランチの共有文書で、これまでは並行セッションが先に更新していても押し切って記録内容を作り、直 push が non-fast-forward で弾かれて初めて気づく形だった。弾かれた時点では同一性の判定・`Count` の加算・新規エントリの連番採番がすべて古い台帳から決まっているため、同じ観測が別セッションで既に記録済みでも件数が二重に増えうる
- 先行を検出したときの復帰手順を規定した。取り込んでから記録手順の最初へ戻って作り直すのが正で、並行セッションが同じ主張を既に記録していれば新規エントリではなく既存エントリの件数加算へ落ちる。新規追記になる場合の連番は取り込んだ後の台帳から採り直す。取り込みは fast-forward のみとし、rebase や merge で作りかけの記録内容をローカルに残さない。取り込めないまま停止した場合は台帳へ書かず、観測を振り返り結果の報告に残す。先行セッションを force で上書きすることはしない
- 台帳への書き込みを、台帳のパスを明示したコミットに固定した。従来は索引に載った無関係な変更が知見コミットへ紛れ込み、統合ブランチへ直接反映されうる形だった
- 照合の向きは ACE Playbook の追記が持つ既存ガードと揃えた一方、未コミット変更の検査は台帳のパスへ絞ってある。台帳への書き込みは 1 ファイルの単独コミットなので、作業ツリー全体を対象にすると統合ブランチ上で作業中に単独実行した振り返りが記録できなくなるため。絞り込みによってパス指定が実行ディレクトリ依存になる問題は、リポジトリ先頭からの指定に固定して塞いだ
- 照合フェンスを実際に実行して検証する回帰スイートを追加した。文字列の一致だけでは、比較の向きの反転・実行ディレクトリ依存の見落とし・停止の握り潰しを検出できないため、隔離したリポジトリを組んで通す回と止まる回の双方を実測し、止まる回は停止理由まで照合する
- 自動振り返りの発火判定で、1 つの応答メッセージが「振り返りの結果」と「次のチェーン末尾コマンドの実行」を同時に含む場合の扱いを修正した。判定はメッセージ内の位置で決まるようになり、末尾コマンドが振り返りより後なら振り返りを要求し、振り返りが後なら実施済みとして扱う。従来は先に見つかった方を採用していたため、Epic の一括対応のように「ある PR の振り返りを書いてから次の PR のクリーンアップへ進む」流れで、後続分の振り返りが黙って要求されなくなっていた
- コマンド位置の `gh pr merge` の検出に、バッククォートによるコマンド置換、ブレースグループ、`!` による否定、`if` の条件部、`else` の直後、そして引数なしで行末に来る形を追加した。いずれも従来は実行として数えられず、チェーン末尾に到達したターンが見落とされていた。引用された文字列を実行と誤認しないための判定はそのままで、`sed` の区切り文字に挟まれた同じ語句は引き続き実行として数えない
- 変異試験の前段にある「変異の対象が想定した件数だけ存在するか」を確かめるガードが、対象が 1 件も無いときに限り黙って素通りしていた問題を修正した。対象が消えた変異は空振りするため、検出力の不足と区別できないまま緑で通りうる状態だった

## [0.112.0] - 2026-09-15

### 変更

- 自動振り返りの発火を「ワークフローチェーンの末尾に到達したターン」へ限定した。`/merge-cleanup` か `/ace-curate` を実行したターン、コマンド位置で `gh pr merge` を実行したターン、利用者が `/retrospective` `/merge-cleanup` `/ace-curate` を明示指定したターンだけが対象になる（判定するのは実行であって成否ではない）。判定はセッションの transcript にある実行痕跡を構造的に読み、判定できない場合は従来どおり継続を要求する（fail-closed）
- 質問・設計相談・承認待ち・background task の完了通知のターンで「振り返り: 今回は作業完了前のため対象外」の定型 1 行が出なくなった。Stop hook もこれらのターンでは応答をブロックしない
- UserPromptSubmit の事前注入は、通知形の prompt で始まるターンには入らなくなった。応答生成前に走る hook はチェーン末尾を判定できないため、注入する契約は条件付きになり、判定の正本は Stop hook 側へ移した

## [0.111.0] - 2026-09-15

### ドキュメント

- `/retrospective` の観測台帳 `Count` を「計上する観測メモ 1 行 = 1 回」と定義した。1 行へ複数回を畳んでも乗数にせず、同一セッションの同一原因は 1 回とし、既存の `Count` は遡及しない。昇格閾値の入力が行数と事象の多重度で割れないようにする。
- 開発元リポジトリでスキルを実行するとき、インストール済みプラグインのスナップショットより作業ツリーのスキル本文を正本とする旨を開発入口へ書いた。docs-gates はその一文を開発元 checkout でのみ検査する（公開 checkout では適用外）。

## [0.110.1] - 2026-09-14

### 修正

- レビュー観点の配置規則を検査する `tests/review-severity-scope` が節本文の照合に `printf` とパイプした `grep -q` を使っていたため、grep が一致時点で終了して上流の printf が EPIPE で死に、`pipefail` のもとで一致が「不一致」へ反転していた。実在するリテラルを「消えています」と報告する偽の赤を出す経路なので、パイプを使わないシェル内の文字列マッチへ変更した。同じ禁止イディオムは他の suite が既にコメントで明文化している
- 週次フル run-all の CI が、走行中に既定ブランチが進むと `changelog-fragments` と `shared-version-convergence` を鮮度由来の赤にしていた。判定基準の remote-tracking ref は checkout の時点で正しい commit を指しているのに、workflow 自身がそれを live の先端で上書きしていたのが原因。上書きを条件付きにし、基準 ref がまだ無い回（既定ブランチ以外からの起動）と初回試行でない回（再実行）だけ取得するようにした。どちらも先行ガードを効かせたい回と一致するため、古い checkout を見逃す経路は増えない
- `changelog-fragments` の共有 CHANGELOG 判定に、`check-version-claims.sh` が既に採っている「CI では fetch せず job 開始時点の remote-tracking ref を基準にする」形を揃えた。ローカル実行は従来どおり fetch して最新の base で判定する

## [0.110.0] - 2026-09-14

### 変更

- `multi-agent.sh` の単一 CLI 縮退の扱いを「主担当 1 モデルが基準線」へ揃えた。pair モードで副 CLI が未導入の回は警告ではなく情報行で単一を名乗り、分散モードで導入済み CLI が 1 本だけ・除外なしの回は「zero review coverage」の警告と `--mode cross-model` の案内を出さず情報行に落とす。副が導入済みなのに `--perspective` で落ちた回と、除外で 1 本になった回は従来どおり警告する
- `classify_cli_failure_cause` の `billing` 語彙に `spend limit` / `usage limit` / `monthly limit` を加えた。claude-code の実測文言 `You've hit your individual spend limit` が分類されず一般的な失敗案内に落ちていたが、残高切れ（billing）として切り分けられる（語彙 1 つにつき fixture 1 本で固定）
- `multi-cli-review-orchestration.md` §CLI別インストール状態の確認 の手書き `command -v` 列挙を `multi-agent.sh --task review --print-reviewers` の実行例へ置き換え、出力行のキー一覧と `available=` の定義（PATH 上で実行できる CLI と `--delegate-to-host` で委譲した CLI を含み、`exclude_clis` / `--exclude-cli` の除外を反映済み）を書いた。終了コードの分岐とクロスレビュー可否の判断は `self-review.md` の正本節へのリンクに置き換え、再掲しない
- Git Workflow の段を「push → PR 作成（ステップ5）→ セルフレビュー（ステップ6。対象は PR の head SHA）→ fix commit → `/close-issue` → merge」の一直線に並べ替えた。レビューは PR 作成の後に 1 回だけ置き、PR 作成前に別途走らせてやり直す二重払いをしない。`git-workflow.md` / `workflow-principles.md` / `DEPLOYMENT.md` / `self-review.md` / `multi-cli-review-orchestration.md` / `review-response-policy.md` と `multi-review` スキルの手順 0 を同じ並びへ同期し、ステップ6 のアンカーは `#ステップ6-セルフレビューpr作成後重要` になった
- レビュー担当の規定（基準線・環境チェック・別 CLI の扱い・失敗時の継続・記録）は `self-review.md` §レビュー担当の選択と利用制限時の継続 の 1 節だけが持ち、他の配布文書と `multi-review` スキルは正本へのリンクへ置き換えた（要約再掲を撤去）。`tests/review-freeze-contract` に「正本節の文を他文書が含まない」針を追加し、正本での実在と他文書での不在を対で固定する（要約を戻す変異で赤になることを実測済み）

## [0.109.0] - 2026-09-14

### 変更

- レビュー担当の基準線を「主担当 + 主担当以外の最低 1 つ」から**主担当のセルフレビュー**へ反転した（`self-review.md` §レビュー担当の選択と利用制限時の継続、`multi-review` スキル手順 0）。クロスレビューは `multi-agent.sh --task review --print-reviewers` の環境チェックで別 CLI が `available=` に在るときだけ 1 本加えるものになり、単一 CLI 環境で毎回「クロスレビュー未実施」と候補別の利用不可理由を PR に残す義務は廃止。記録は実施した担当と本数だけ。別 CLI が無く Claude Code で Toolkit が使える場合の `pr-review-toolkit:*` 起動は必須から任意へ
- 走らせた別 CLI が認証・残高・利用枠（失敗サマリーの 🔑 / 💳）で落ちた回は主担当のみで正常に完了し、`exclude_clis` や pair 設定へは書き込まない。判定は毎回の実行ごとなので、利用枠が復活すれば次回から自動で 2 本に戻る
- 単一固定のオプトイン `cross_review: auto | off` を追加。`--set-reviewers cross_review=off` で保存し、環境変数 `MULTI_AGENT_CROSS_REVIEW` → `.claude/agent-config.yaml` の `review.cross_review` → ユーザー設定ファイルの順で解決、`--print-reviewers` に `cross_review=` / `cross_review_source=` 行が加わる。値はスキル層が消費し、プラン・縮退警告・レポートは変わらない。ASDD 2.0 の `features.multiReview=false` は `off` と同義
- `git-workflow.md` ステップ 7a（PR 作成後のクロスレビュー再実行）を廃止し、レビューの実行はステップ 5 で完結させた。指摘対応後の再確認は既存の部分再検証（`--reviewers` 限定再実行）に従う。あわせて Draft PR → `gh pr ready` の運用も廃止（Copilot レビュー並走のための状態だった）— `workflow-principles.md` のフロー・チェックリストと `close-issue` スキルの実行タイミングは「PR 作成 → `/close-issue` → merge」
- `cross_review` の堅牢化: `cross_review: false`（YAML）を未設定に化けさせず名指しで拒否、保存ファイルの未知キー・重複キーを警告、上位層が勝っていても保存値を検証、`yq` 不在時にプロジェクト設定の `review.*` が読まれない旨を通知、`cross_review=` の空値は拒否（解除は `cross_review=auto`）、pair の `main=` 未設定でも `cross_review=off` を保存できる
- 「Claude + Codex の 2 本柱が標準」という固定ペア表現（`multi-cli-review-orchestration.md` / `automated-code-review.md` / `COPILOT_AGENTS.md` / `REVIEW_AGENT_CREATION_GUIDE.md`）を新基準線へ揃え、`codex-review.sh` シムの降格案内本文も同じはしごへ更新した（見出し行と rc=4 は不変）

### 修正

- 週次フル run-all で Linux の awk でだけ赤になっていた setup-multi-agent の Homebrew 導入分岐の静的検査を、case ラベルを行頭に固定した走査へ直した。従来は `brew\)` がヘッダコメントの `(Homebrew)` にも一致し、プラグイン root ガードの `*)` で走査が打ち切られていた（macOS の awk は `\s` を解釈しないため偽緑だった）
- codex-review.sh の --dry-run 案内で「pair 主 reviewer は既定 claude-code」としていた記述を実態へ直した。主 reviewer に既定値は無く、未設定なら委譲先は「No reviewers configured — falling back to the distributed plan.」で分散プランへ縮退して rc=0 でプランを出す（従量課金の copilot だけの環境は既定除外で rc=1）。設定済みの主が未導入のときだけ rc=1 で止まる
- review-wrapper-shim suite が実オーケストレータ経由のケースで利用者設定（XDG_CONFIG_HOME / HOME 配下の reviewers）と cwd のプロジェクト設定をホストから読んでいた環境依存を、fixture 内の空の設定領域と fixture の config へ隔離して解消した。主 reviewer 設定済み / 未設定の 2 構成を明示した fixture で分けて実測する
- codex-review.sh の codex 不在 --dry-run 警告が、シム自身が受け付けない `--set-reviewers` を主 reviewer の差し替え手段として案内していたのを、シム経由で実際に効く `MULTI_AGENT_REVIEW_MAIN=CLI名` / プロジェクト設定の案内へ直した（`--set-reviewers` は multi-agent.sh を直接呼ぶときだけ使えると併記。ヘッダー注記も同じ語で整合）
- codex-review.sh の未対応オプション拒否メッセージが提示する復旧形から固定の `--cli codex-cli` を外した。codex 不在の --dry-run で外そうとしている当の引数で、案内どおり付けると「Execution plan is empty」へ戻る。codex だけに絞る従来形を足す条件は別行で案内する
- codex-review.sh の codex 不在判定（CODEX_REVIEW_CODEX_BIN 由来）と委譲先の codex 検出（PATH の codex を独立に検出）が割れる回に、判定が env 由来であり委譲先から見ると codex は導入済みであることを警告文に NOTE で明示した（プランに codex-cli が載るかは主 reviewer の設定次第なので断定しない）。判定そのものは env に残す（委譲先に揃えるとシームが PATH 操作なしに不在を再現できなくなるため）。PATH にも codex が無い回は NOTE を出さない
- grok-cli の review / explore レーンが、`/var/run/docker.sock` が symlink の macOS（Docker Desktop 既定）で常に未実行になっていた問題に、read-only 相当を保ったまま起動できる道を足した。組み込み `read-only` / `strict` は `restrict_network` に連動してコンテナソケットの deny を張り、その path の symlink を解決できず起動拒否する（grok 1.0.30 で実測。`restrict_network` は macOS では no-op）。`~/.grok/sandbox.toml` に `extends = "read-only"` / `restrict_network = false` のカスタムプロファイルを定義し、環境変数 `MULTI_AGENT_GROK_READONLY_PROFILE` で指すと read-only スロット（review / explore / implement `--inline-output`）だけがその名前で走る。通常の implement の `workspace` は変えない。差し替えで失うのはコンテナランタイムのソケット遮断で（docker.sock へ接続できることを実測。custom の deny では実体パスへの接続を塞げない）、アダプタは dispatch 前に毎回その旨を通知する
- 差し替えは fail-closed: 未設定なら従来どおり `read-only`、`workspace` / `devbox` / `strict` / `off` / `none` やフラグに化ける値は起動前に拒否（dry-run の probe も `refused-to-start` で報告）、カスタム名での実行後は ProfileApplied の `read_write_paths` に作業ツリー・その祖先・その配下・`/` が含まれない（配列が無い・引用として読めない場合も含めて）ことを要求し、満たさなければ「read-only ではない」と名指しして結果を採用しない。書き込み境界は課金走行で確認した（CWD への shell 書き込み・Write ツールとも Operation not permitted、FsViolation 記録）
- grok 1.0.x がサンドボックスイベントを `~/.grok/sessions/sandbox-events.jsonl` に書くようになった版差を吸収した。旧パス（`~/.grok/sandbox-events.jsonl`）だけを見ていたため、1.0.30 では適用できていても全結果が sandbox-refused になっていた。両パスを候補にし、baseline もそれぞれ取る
- dry-run の sandbox 警告に、理由が runtime-socket の symlink なら「外さずに動かす」手順（カスタムプロファイル + 環境変数）を先に示すようにした。`exclude_clis` はクロスモデルを 1 本減らすため、動かせる環境では使わない
- grok-cli アダプタの probe 根拠コメントの実測版を 1.0.30 へ追従した（`inspect` の現存と rc / stderr の形を再測）

## [0.108.0] - 2026-09-13

### 追加

- 配布するテスト方針の文書に「変異注入の結果の読み方と書き戻し先」を追加した。これまでは「変異が実際に当たったかを確かめる」作法だけがあり、**当てた結果をどう読むか**（検出できなかった変異の扱い）と**どこへ残すか**が無かった。この 2 つが欠けている場所で、検出力ゼロの検査が「緑だから守られている」と読まれたまま残る。検査を書いた直後にその場で測ること、検出できなかった変異はそのまま検査追加の宿題であること（緑は守られている証拠ではなく、誰も測っていないことの実測）、どうしても赤にできない変異は、どの形（状態を作れない / 書き換えても振る舞いが変わらない / 別の層が吸収している）に当たるかまで書いて残すこと、結果は当該検査自身の先頭コメントへ書き戻すことを明記し、記述を検査で固定した。

### 変更

- レビュー凍結レーンの適用範囲を 2 方向へ広げた。(1) レビューをホストのセッションへ委譲する経路は、汎用の subagent 種別で起動されるため名簿に載らず、レビューが走っている間も編集が凍結されなかった。名簿へ汎用種別を足すとレビュー以外の委譲まで凍結してしまうので、識別を「何の種別で起動したか」から「何を渡されたか」（委譲プロンプトのパス、または引き渡し文が載せるマーカー）へ移した。識別は「行頭のマーカー行 + 引き渡されたプロンプトが実在すること」をすべて要求する（語がただ含まれるだけでは凍結しない）。(2) 委譲経路のレーンは専用の種別名で記帳する。汎用の種別名のまま記帳すると、無関係な同種のサブエージェントの開始・終了が「同じ種別で対応づいていない最も古いレーン」を引き受ける仕組みに拾われ、レビューが走っている最中に凍結が解ける。この経路のレーンは終了イベントでは閉じない（終了イベントは相関する識別子を持たず、汎用の種別では正しい委譲先を見分けられないため、早く解ける側へ倒さない）。出口は 3 つで、起動が拒否されたときの解放、委譲結果の回収（回収の到達が「委譲したレビューは終わった」の宣言で、正常完了の確定的な出口）、どちらも来なければ寿命上限。あわせて、委譲先が自分の結果ファイル（レビュー出力先の配下）を書くことは凍結の対象外にした — ここを止めると引き渡しの手順そのものが自分のレーンで自分を止める。識別子の正規化が記号を削るだけで別物を同じ形へ潰していたのも直した（潰れた識別子で対応づけると、無関係な終了が別のレーンを閉じる）。
- レーンを取る種別の名簿は別プラグインのレビュアー群を列挙しており、そちらが増えても追随する手段が無かった。実体のディレクトリと名簿を突き合わせる検査を追加し、増えた側・消えた側・意図的な除外・判定不能（ディレクトリ不在・実体 0 件・名簿を抽出できない）を区別して返すようにした。検査は実体を模した入力で全分岐を常時実行するので、当該プラグインが導入されていない環境でも検出力が落ちない。名簿の件数そのものは、実体と同じ源から導かない独立した数として別に固定した（両方を同じ源から導くと、源が縮んだときに一致したまま通る）。
- 未解消 Critical のガードが中断したときの案内を、原因ごとに具体化した。系列の識別に失敗する原因は「プロジェクトルートが消えた・読めない」と「git が HEAD を読めない」に分かれるが、いずれも同じ終了コードへ潰れていたため、案内は「作業ツリーの中で、ルートが在って HEAD が解決できる状態で実行する」という一般化した言い方にせざるを得なかった。後者はさらに「作業ツリーの外で走っている」と「作業ツリーの管理データが壊れている」の 2 つを含むが、これは git の側から区別できない（どちらも同じ終了コードで、作業ツリー判定も同じ値を返す）ので、案内は両方を名乗って両方の直し方を出す。原因ごとに直す場所が違うので、これでは読み手が自分の状況に当てはまるかを判断できない。失敗の理由を別チャネルで運び、原因を名指しする案内に変えた。理由を変数ではなくファイルで運ぶのは、この識別子が常にコマンド置換（サブシェル）の中で計算されるためで、同じ制約をアダプタ側の失敗理由がすでに同じ方法で解いている。
- 理由を読めなかった回（記録に失敗した・別の実行が残した行だった）にも、原因は名乗れないが復帰手段だけは出すようにした。統合レポートを書く側の中断にも同じ案内を出す。あわせて、理由の記録に失敗したことを黙って捨てず警告するようにし、受け付ける理由の値を入口で検証するようにした（綴りを間違えた理由が、どの分岐にも当たらないまま一般案内へ静かに落ちるのを防ぐ）。中断して終わった実行が理由ファイルを残し続けていたのも直した。
- あわせて、説明文書がこのガードの中断を 2 分岐でしか説明しておらず、分岐によって退避オプションが正解だったり有害だったりする実装と食い違っていたのを直した。3 分類（残骸は読める / ファイルを読めない / 系列を作れない）と、退避オプションを一律の復帰手段として使ってはいけないことを明記し、文書側の追随を検査で固定した。原因の名乗り方についても、区別できない 2 つを併記する実装に合わせて書き換えた。
- 委譲経路で「成果物は所定のパスへ書けたが、読み戻した内容が受理した応答と一致しない」失敗に、専用の分類と文言を与えた。従来はこの失敗が汎用の内部エラーへ落ちており、(1) 壊れている対象を名指しせず「ホストへ渡せなかった」という誤った理由が残り、(2) 失敗の記録として同じパスへ未完成の成果物を書き直すため、**内容が違うと分かったばかりの成果物をその場で上書きして食い違いの証拠を消して**いた。書き込み失敗（「そこに成果物は残らなかった」）の文言へ寄せることもしない — 事実と食い違ううえ、調査の向きが逆になる（無い側は空き容量・権限・マウント、在るが違う側はそのファイル自身・別の書き手・部分書き込み）。新しい報告は、**いま何が残っているか**を見てから名乗る — 内容だけが違うのか、空になったのか、読めなくなったのか、通常ファイルでなくなったのか。決め打ちで「在るが内容が違う」と言うと、次の一手（そのファイルの中身を見る）が空振りする回に嘘をつく。あわせて、どちらの側も上書きしていないことと、ホストの応答の在り処を名指しする。なお成果物が丸ごと消えた場合は、書き込み側の publish 後検査が先に捕まえて書き込み失敗として名乗る（この経路へは来ない）。
- レビュー凍結レーンの hook で「レーンの取得が作業ツリーの状態確認より前に来る」ことを検査で固定した。この順序は、状態確認が hook の持ち時間を使い切る遅いリポジトリで「レーンを 1 本も作らないままレビューが起動する」ことを防ぐためにあるが、順序を元へ戻す変更が検査で赤にならず、根拠がコメントだけで守られていた。検査は**時間ではなく因果**で測る — 状態確認を「解放の合図が来るまで返らない」形に差し替えると、順序が正しければレーンは状態確認へ入る前に存在し、逆なら状態確認から返れないので永久に現れない。順序の判定を固定の待ち時間へ依存させないので、赤を「またフレーキーか」と読ませない（プロセスの起動と取得到達には依存するため、そこには上限つきの生存確認を置き、超過は診断として出す）。観測はこの検査が開いた記録だけに限り、開始前に残りが無いことも確かめる。解放したあとは期限つきで刈り取り、終わらない回・異常終了した回を緑にしない。差し替えた側が実際に呼ばれたことも併せて確かめる（呼ばれないまま緑になる形を残さない）。

### 修正

- セットアップ手順が生成する `CLAUDE.md` が、消費プロジェクトには作られないディレクトリを参照していたのを直した。手順書は 1 つのファイルの中でパスの基準が切り替わる構造で、生成ブロックの外では「テンプレート側から見た位置」、中では「生成先から見た位置」で書くのが正しい。外側の書き方が中へ流れ込み、生成された `CLAUDE.md` の冒頭が「存在しないパスの文書を必ず読め」と指示する状態になっていた。セットアップ直後の `CLAUDE.md` はそのプロジェクトで AI が最初に読む文書なので、解決できない参照は初回体験をそのまま壊す。
- 基準を揃えるだけでは足りなかった箇所もある — 元の参照が階層を落としていると、揃えた結果も解決できないままになる。あわせて、生成ブロックの範囲を行番号ではなく開始・終端のマーカーで特定し、その中の参照を**配布物の実体と突き合わせて**解決できなければ落ちる検査を足した。ブロックを特定できない回は「違反 0 件」ではなく検査不成立として落とす。検査そのものが消される退化に備えて、実行された検査の件数も下限で固定した。
- codex が未導入で他の AI CLI が入っている環境で、Codex レビューのシムに `--dry-run` を渡してもプランが表示されなかったのを直した。シムは委譲先へ「この CLI だけを使う」指定を固定で足しており、codex が不在だとその観点の再割り当て先が同じ指定で除外されて実行対象が 0 件になり、プラン確認の経路がエラーで止まっていた。`--dry-run` かつ codex 不在のときだけこの固定指定を外して委譲するようにした。この指定は委譲先では分散モードのフィルタなので、外すとレビューの既定である 2 者モードへ戻り、主レビュアーが観点すべてを担当する形のプランが出る（主レビュアーが未導入の構成では、その旨のエラーで止まる — 帰結が 3 通りに分かれることを警告と終了コード表の両方へ書いた）。実行モードと、codex が導入済みの `--dry-run` は引数も終了コードも従来どおり。AI CLI が 1 本も無い環境の振る舞いも変えていない（委譲先の CLI 検出で止まる）。表示されたプランはシムを実行したときに走るものではない（実行には codex が要る）ため、その食い違いを警告と終了コード表の両方へ明記した。
- この経路は、常に成功する疑似コマンドを使ったテストに対してだけ合格していた。検査を実体の委譲先へ通すよう配線し直し、疑似コマンドへ戻す変異で赤くなることを実測した（合格の根拠が実体にあることの確認）。

## [0.107.0] - 2026-09-13

### 変更

- 公開ミラー対象の文書へ書かれた「公開側から辿れないリポジトリ識別子」の検査に、綴りを変えるだけで抜けられた 3 形を足した。(1) ホスト名を書かず `gh api` の引数としてリポジトリ識別子を渡す形、(2) 末尾ドットの完全修飾ホスト名とパーセントエンコードされた識別子、(3) 生ファイル配信ホスト（ホスト名が既存の入口条件の綴りと一致しないため、走査に一度も乗っていなかった）。(2)(3) は抽出の前段に正規化層を 1 箇所置いて畳んだので、ウェブ形と API 形の両方へ同時に効く。(1) は誤検出を抑えるため `gh` のサブコマンドを含む行に限定した別の検出器にした — 限定しないと公開対象で 39 箇所に当たるところ、限定すると 4 箇所（すべて外部所有者かプレースホルダで、組織スコープの判定が落とす）。入口を広げても既存ツリーの検出は 0 件のまま変わらない（公開対象 612 ファイルで実測）。差分限定の入口でも同じ 3 形が止まる。
- hook が受け取る標準入力の扱いを契約として明文化し、登録済みの全 hook を「読み切る」側へ揃えた。従来の契約文は「ペイロードを持つ hook はゲートより先に読め」としか定めておらず、(1) そもそも読まない hook を許すのか、(2) 上限付きで読んでいる hook が読み切れなかったときどうするのか、が未定義のままだった。セッション開始時に走る 3 本は実際に一度も読んでおらず、パイプバッファ（64KiB）を超える入力を書くと書き手が SIGPIPE を受ける状態だった（実測: 200KB の入力で 3 本とも書き手が異常終了 → 修正後は正常終了）。読まない hook を免除しなかったのは、免除が実質 denylist で、後から追加される hook を無審査で通し、しかも根拠がプラグイン側で制御できないホストのペイロードサイズに乗るため。上限付きで読む hook は上限を維持する（撤廃しても解決しない — 待ち続けた hook はホストに強制終了され、その強制終了が同じ症状を書き手へ渡したうえで hook の持ち時間を使い切る）。かわりに、上限は hook 自身の登録タイムアウトから導出することを契約として要求し、読み切れない入力では症状が残りうることを明記した。
- あわせて、登録された全 hook がこの契約を満たすことを機械的に検査する横断ガードを追加した。検査対象は hook の登録一覧から導出するので、契約に反する hook を新しく足すとゲートが赤くなる（名簿に載せ忘れても素通りしない）。
- 読み切りには上限を付ける。上限のない読み取りは入力の終わりが来るまで戻らないため、対話端末やパイプを開いたまま書かないホストでは hook が固まり、ホスト側の強制終了まで持ち時間を使い切る（実測: 上限なしでは 6 秒経っても戻らず、上限ありでは 0.1 秒台）。上限は各 hook の登録タイムアウトから、その hook 自身の処理時間を引いた残りに収まる値へ置く（1 本は自分の処理だけで持ち時間の 8 割を使うため、他の 2 本より短い上限にしている）。
- 規定の所在を固定する検査を、契約ごとの宣言データとして置ける場所を用意した。従来は 1 つの検査ファイルへ全契約が積み上がっており（1,674 行）、別々の規定を固定する変更どうしが同じファイルの同じ領域を触るため、並行作業のたびに競合解決が要った。回避は「末尾へ追加する」という書き手の注意に依存していて、構造は守っていない。契約ごとにファイルを分ければ、新しい規定を固定する変更は新しいファイルを 1 つ足すだけで済み、既存ファイルを 1 行も編集しないので、別の規定を足す変更とは競合しない。宣言で書ける検査（対象文書・節・固定文字列・ラベル）はデータ側へ、手続きが要る検査（複数文書の突き合わせ、抽出したパスの実測）は従来どおり検査ファイル側へ置く。データが読めない・1 行も解釈できない・種別が未知、はいずれも失敗として扱う（データ駆動の検査は「読めなければ検査 0 件で緑」に倒れやすく、その状態は契約が消えたのと区別できない）。同じ理由で、行の形（種別ごとの欄数・必須欄の非空）とファイル単位の状態（空・コメントだけ・拡張子の付け替え・一覧と実体の食い違い）も実行前に検める — 欄がずれた行は隣の欄を検査パターンとして実行し、空のパターンはどの文書にも一致し、ファイルごと消えた契約は残りのファイルが 1 行でも返す限り件数側の検査に掛からない。いずれも「検査を書いたのに何も検査していない」状態になる。ディレクトリの検分は隠し名・symlink・名前に制御文字を含む要素も拒む（隠し名は走査の展開に載らず、symlink は実体を外へ逃がせ、名前に改行を含むファイルは一覧との突合で 1 ファイルが 2 行に数えられて実在しない契約を在ることにできる）。
- あわせて、参照行の到達点を測る同型の検査が 2 箇所に重複していたのを 1 実装へ寄せた。義務本文の照合は本数が呼び出し側で異なるため可変長で受ける — 固定長にすると「本数が違う側だけ別実装」という今回の重複がそのまま再発する。
- Bash の cwd ガードが出す警告のうち、**linked worktree があり、かつコマンドの先頭が相対パスの `cd`** である場合を、エージェントへ届くチャネル（再実行可能な拒否）へ切り替えた。従来の出力は利用者向けの表示チャネルだけで、行動を変えるべきエージェントのコンテキストには入っていなかった — 実測では、発火条件を満たした呼び出しが相対 `cd` で始まり、続く 2 呼び出しが「そのようなファイルはありません」に化けたが、エージェント側には警告が 1 行も現れなかった。切り替えたのはこの 1 形だけで、`cd` を含まない呼び出しと、モノレポ + background だけに該当する呼び出しは従来どおりブロックしない警告のままなので、誤警告の面は広がらない。拒否の本文には先頭を絶対パスの `cd` へ書き換えて再実行する手順と、ガードを止める環境変数を併記する。あわせて、同じ仕組みを使う 4 本のガードのヘッダーに残っていた「エージェントへ届くチャネルは無い」という記述を、実体（拒否の理由文は届く）に合わせて揃えた。
- 拒否の理由文は、警告用の締め（「そのまま実行して構いません／この警告はブロックしません」）を流用しない。エージェントへ届く唯一のチャネルの中で「止めていない」と自称すると、同じ呼び出しの再実行と抜け道探しを誘発するため、拒否側は「この呼び出しはブロックしました」と効果を名乗り、書き換えて再実行する手順と抜け道を併記する。判定はコマンドの区切り・改行を越えず、オプション付きの絶対 `cd`（`cd -P /abs`）や引数なしの `cd`、直前のディレクトリへ戻る `cd -` は拒否の対象にしない — 誤検知のコストが警告より桁違いに高い側なので、迷う形はすべて警告のまま残す。
- 振り返りスキルの事前注入文へ、スキル本文の絶対パスを実値で載せるようにした。`Skill` ツールを持たないサブエージェントは注入文を受けるたびにスキル本文の所在を自力で探すしかなく、導入先の実測では 5 回とも `find` の探索に 3〜6 回のツール呼び出しを費やしていた（プラグインの配置は深く、かつ版ごとに分かれるため一度で当たらない）。hook は既にプラグインルートを受け取って起動されるので、経路は増やさず値だけを足した。変数名は他ホスト向けに既存の契約が定めているものを使う。パスは JSON 文字列リテラルへ差し込まれるため引用符とバックスラッシュをエスケープし、それで表せない制御文字を含む場合とプラグインルートを解決できない場合は、パスの一節だけを落として注入そのものは従来どおり成立させる（値を足したつもりで注入契約を失う向きへ倒さない）。

## [0.106.0] - 2026-09-13

### 変更

- 変異 self-test（retrospective Stop hook）の変異検査を並列実行にした。隔離された fixture ごとに独立して回せるため、検査の一覧・期待診断・判定条件を一切変えずに実行の仕方だけを変えている。判定は登録順のままなので出力の並びも変わらない。同時実行数は論理 CPU 数（上限 8）で、`FF_RETRO_SELFTEST_JOBS` で上書きでき、`1` で従来どおりの逐次実行に戻る。同時実行数の制限が壊れても検査結果は変わらないため、制限が一度も効かなかった回は実行時に検出して赤にする。
- テストランナー `tests/run-all.sh` は、同梱 MCP の依存（`mcp/node_modules`）が入っていない状態で引数なしの既定一覧を起動したとき、suite を 1 つも実行せずに停止し、「環境が未整備である」ことと復旧コマンド `npm ci --prefix plugins/ff-dev-toolkit/mcp` を案内するようになった。従来はこの状態でも十数分かけて最後まで走り、環境都合の赤が変更起因の赤と同じ形で出ていた。判定は同梱 MCP の package.json が在るのに `node_modules` が無いときだけで、同梱 MCP を含まない checkout では従来どおり停止しない。依存を入れずに回す場合は `FF_RUN_ALL_ALLOW_MISSING_MCP_DEPS=1` を付ける。
- テストランナー `tests/run-all.sh` は、base ブランチが先行しているために落ちた suite を、変更起因の赤とは別行（`✗ stale`）で名指しし、取り込み手段（merge / rebase）と「取り込んでも赤なら変更起因である」ことを案内するようになった。赤であることと終了コードは従来どおりで、判定を skip へ緩めてはいない。あわせて version claim の検査は base 先行を機械可読マーカーで名乗るようになり、`shared-version-convergence` が base の古さを「claim が不足・stale・orphan」という内容の欠陥として報告していた誤りを解消した。
- `node --test` を起動するテストスクリプトへ、reporter の明示（`--test-reporter=spec`）を横断で要求する静的ガードを追加した。既定の reporter は標準出力が端末かどうかと Node の版で変わるため、出力を文字列で照合する検査は手元と CI で結果が食い違い、「手元で緑・CI で赤」と「CI で偽の緑」の両方が起こりうる。出力を照合していない起動も対象にする（照合の有無は静的に決められず、次に照合を足したときに同じ穴が開くため）。同梱テストの未固定だった 1 件もあわせて固定した。
- 知見追記スキルに「追記前にカテゴリ件数の上限超過を予測して停止する」手順を追加した。このスキルは Playbook を増やす操作しか持たないのに、増やした結果がブロックゲートに当たりうる（整理スキルはユーザー承認を必須とするため、自動で呼んで直すこともできない）。超えてから直すのではなく超える前に止め、停止時には先に必要な整理の範囲を名指しして、ユーザーの往復を 1 回で済ませる。あわせて「機械的検証が非 0 を返したまま完了と報告しない」契約を明記した — 非 0 が残る回は完了ではなく停止として報告し、どの検証が赤で、その結果どのゲートが赤になるかを名指しする。
- 件数チェックが判定に使うブロック上限と refine 目安を、件数の状態に関わらず 1 行で出すようにした。従来この値は「目安を超えたカテゴリの警告行」にしか現れず、目安以下のカテゴリへ追記する回は読む対象そのものが存在しなかった — 上の予測手順がその行を読む形だと、読めなかった回が静かに「超過なし」に化ける（fail-open）。予測手順は常に出るこの 1 行だけを読み、終了コードも握り潰さない（既に超過している回・判定が成立していない回は、どちらも追記せず停止する）。
- 予測の停止条件を「上限以上」から「上限を超える」へ直した。件数ゲートは上限ちょうどでは落ちないため、「以上」では 1 件早く止まり、不要な承認の往復を求めたうえで「何件超えるか」の報告が 0 件になる。あわせて件数の取得先を、検証ゲートと同じ順（プロジェクト側の実体があればそれ、無ければ同梱）に揃えた — 同梱固定だと、プロジェクトが環境変数で上限を変えている場合に予測だけが既定値を読んで緑になる。
- 完了報告の契約が挙げる「機械的検証」から行数バジェットを外した。行数の超過は警告として出るだけで終了コードを動かさないため、そこに混ぜると 15 行を超えたエントリが「全ゲート 0」を満たしてしまう。行数バジェットは自分で数える自己チェックとして、完了条件を別に書いた。
- 週次フルゲートの健全性確認に `CRON_NOTE=` を追加した。定期実行（schedule）が発火しているのに結果が赤い回は、総合判定の直後にその事実を 1 行で名乗る。判定そのもの（成功実績を trigger 非依存で測る既存の決定）は変えていない — 実害は「赤い定期実行が出力の 20 行に埋もれて 2 週間気づかれなかった」ことであり、判定の緩さではなく可視性の問題として扱う。
- ACE Playbook 整理スキルに、承認を求める前と承認を受け取った直後の 2 点で base ブランチの先行を照合する規定を追加した。従来の照合は適用の直前 1 点だけで、ユーザーの応答時間だけ開く承認待ちの窓を覆えず、実測では承認を挟んでいる間に並行して入った整理と重なり、適用済みの成果を作り直すことになっていた。照合は適用直前のものと同じ述語を共有する。あわせて、適用後に 2 度目の先行が起きたときの復帰手順（適用済みの成果を捨てず、重なった分を差し引いた集合へ作り直す）も明記した。

### 修正

- 終了コード誤読の静的ガードに `gate-exit-swallowed` を追加した。テストランナーの起動を含む行を診断（`echo` / `printf`）や出力整形フィルタ（`head` / `tail` ほか）で終端すると、起動したプロセス全体の終了コードがその診断のものになり、バックグラウンド実行の完了通知や CI ステップが「赤いゲートを緑」と断定する。判定はゲートをインタプリタ経由または直接起動する形だけを対象にし、ファイルを読むだけの参照は起動と数えない。診断には正しい起動形（終了コードの伝播まで書く形）と、同じ穴になる抜け道を併記する。

## [0.105.0] - 2026-09-13

### 追加

- multi-review に `--delegate-to-host` を追加した。review 実行の `claude-code` レーンだけ CLI を起動せず、プロンプトと書き戻し先をホストへ返す。ホストが自分のセッション内エージェントでそれを実行し、結果を所定のパス（`.review-results/claude-code/` 配下の観点別ファイル）へ書いて同じコマンドを再実行すると、その結果が CLI 起動経路と同じヘッダーで受理され統合レポートが生成される。`claude` CLI がログインしているアカウントの利用枠だけが尽きて、ホストのセッションは別アカウントで動作している状況を想定している（`claude auth` に呼び出し単位のアカウント選択が無く、CLI 側では解決できないため）
- 委譲した結果の受理はプロンプト本文の digest 一致を条件とし、別の入力に対する応答とレビュー本文として成立しない応答は受理しない。受理しなかった応答は削除せず退避先を名指しする。委譲待ちの観点は統合レポートで DELEGATED かつ INCOMPLETE として報告され、実行の終了コードは委譲待ちを表す 3 になる
- 既定の挙動は変えていない。フラグを指定しない実行は従来どおり CLI を起動し、委譲は `claude-code` レーンと review タスクにだけ適用される

### 変更

- 公開ミラー対象の到達不能参照検査が、GitHub REST API のエンドポイント形（API ホスト配下の `/repos/OWNER/REPO`）も見るようになった。これまでホスト判定が Web の GitHub ホストだけに厳密に限られていたため、同じリポジトリ識別子を API の綴りで書くと 1 つのゲートも止まらなかった。判定に使う allowlist は従来と同じ（同期スクリプトの org / リポジトリ定義）で、掲載の無い org 配下のリポジトリを指す API 形 URL は、同期前の全文検査と追加行限定の検査の両方で file:line を名指しして止まる
- ホスト判定そのものは緩めていない。API ホストだけを明示的に扱い、docs / gist / cli などのサブドメインと、ホスト名の末尾が一致するだけの別ホストは従来どおり対象外のままにしている。API 形はパスの文法が違うため、リポジトリ識別子を含む `/repos/OWNER/REPO` だけを見る。`/user` や `/rate_limit` のようなリポジトリを指さないエンドポイントと、allowlist の org 配下でない外部 owner の API URL は 1 件も検出しない
- ホスト名の大小文字違いと明示ポート付きの表記も同じ URL として扱う（綴りを変えるだけの迂回形を作らないため）
- Multi-CLI Agent Orchestration に「委譲先に長時間コマンドを foreground で待たせる契約」と「生存中の委譲先の worktree を回収しない」の 2 節を追加した。前者は委譲プロンプトへタイムアウトの実値と background 実行禁止を常置させる規定、後者は完了通知が来ていない委譲先の worktree を回収しないための規定で、未コミット差分を根拠にしないことと、lock の読み取り・プロセスの実測による生存判定の手順を含む
- 上記 2 節を正本のまま、multi-implement スキルの重要ルールと Git Workflow の並列委譲手順の両方から参照できるようにした。どちらの委譲経路から読んでも同じ規定へ到達する（経路ごとに別の規定を持たない）
- 上記 2 節の到達点検査を、参照側の文書全体ではなく**その手順の節スコープ**で行うようにした。文書全体の grep だと、手順からリンク・実値を外して同じ文書内の無関係な位置へ移すだけで緑のまま通り、手順を読む委譲元には何も届かない。あわせてタイムアウトの実値（Bash ツールの `timeout` に与えるミリ秒）を Git Workflow の並列委譲手順と multi-implement スキルの重要ルールにも実値で置いた（正本を読まない消費地点にはリンクでは届かないため）
- `docs/04-quality/TESTING.md` の「新規 suite 追加の随伴先」の直後に「新規検査を書いた直後の変異注入バッテリー」節を新設した。新規 suite / 新規検査を書いたらコミット前・その場で変異注入バッテリーを回して検出力を実測する手順を明記し、(1) 変異は検査 1 つにつき 1 つの粒度で並べる、(2) 退避・変異・suite 実行・復元を 1 コマンドにまとめて手作業の退避・復元に依存させない、(3) 赤転しなかった変異はそのまま検査追加の TODO にする（緑 = 誰も測っていない）、(4) 結果は当該 suite 自身の `verify.sh` ヘッダの「変異検出:」節へ書き戻す、の 4 点を規範化した。実行がここまで書き手の記憶に依存しており、新規に書いたばかりのゲートが検出力ゼロのまま緑で残る事例が複数回実測されていたことが動機
- 上記の規範を機械検査する `docs-gates` の針を、要求ごとに 1 本の bullet 行へ共起させて当てる形へ強化した（節全体への固定文字列検査だと、要求の一部語句しか見ていない針が条件を削っても生き残る）。併せて、正本の文書が見つからないときに検査群が黙って skip する fail-open を塞ぎ（開発元 checkout では赤、公開 checkout では適用外として 1 行報告）、`docs-gates-runtime` には隔離した偽リポジトリ root で正本を変異させて `docs-gates` の検出器が実際に赤になることを確かめるケースを追加した

### 修正

- 自動振り返りの Stop / UserPromptSubmit hook が、ASDD の任意 Hook ゲートで停止するときに標準入力を読み切らずに終了していた。ペイロードがパイプバッファを超えるとホスト側が EPIPE / SIGPIPE を受けるため、ゲートの前置きを drain の後ろへ移した
- 事前注入 hook は標準入力の読み取りを Node.js に委譲していたため、Node.js が PATH に無い環境ではどの経路でも標準入力が読まれなかった。Node.js 不在時はシェル組み込みの read で読み切るようにし、他の hook と契約を揃えた
- シェル組み込みの read は入力上限（2 秒）で打ち切られると残りを読まないため、約 6 MB を超えるペイロードや、上限を過ぎてから書き始めるホストでは依然として書き手が SIGPIPE を受けていた。上限に達したあとは内容を保持せずに EOF まで捨てて読み切る段を足し、その段にも hook 登録の timeout から導いた上限を置いた
- `RETROSPECTIVE_MODE=off` のとき、事前注入 hook がホスト判別用の Node.js プロセスを毎プロンプト起動していた。kill switch の判定を判別より前へ戻し、無効時はシェル組み込みの read だけで標準入力を読み切るようにした
- 未解消 Critical ガードが中断するすべての分岐で、次に何をすればよいかを stderr に示すようにした。これまでは同ガードの 10 分岐のうち 4 分岐だけが復帰手段を案内しており、残る 6 分岐は中断理由しか出さないため `--help` を読み直すまで次の一手が分からなかった
- 復帰手段は分岐の性質で変える。残骸レポートを読める分岐は従来どおり `--fresh` による退避を案内し、機械状態が壊れていて未解消観点を名指しできない分岐には「先にレポートの Critical セクションを手で読む」を前置きする。レポートファイル自体を読めない分岐と、現在のレビュー系列を特定できない分岐では `--fresh` を提示せず、可読性やリポジトリ状態を先に直すよう案内する（誰も読んでいない Critical 状態を退避させないため）
- 実際に起きる「レポートファイルを読めない」（権限を落とした残骸・I/O エラー）は、機械状態を解釈できない分岐と同じ入口へ落ちて `--fresh` を案内していた。読み取り失敗を専用の戻り値で区別し、可読性を先に直す案内へ振り分けた。この分離で中断分岐は 11 になった
- 前回レポートの Critical マーカー検査は、`grep` 自体のエラーや `grep` / `tail` の不在まで「レポートファイルを読めなかった」と断定していた。戻り値を正規化し、読み取り失敗専用の戻り値と混ざらないようにした
- レビュー系列を特定できない中断の案内が、原因にならない条件（コミットが 1 件以上あるリポジトリであること）を挙げていた。実測した原因（worktree の外・プロジェクトルートの消失・HEAD が解決不能）だけを挙げるようにした
- 中断の条件そのもの（fail-closed の判定）と `--fresh` の実装は変えていない。変更したのは中断時の案内だけ
- multi-review テンプレートの `codex-review.sh` シムで、codex CLI が PATH に無い環境の `--dry-run` 案内を実態に合わせた。従来は「codex が PATH に無くても `--dry-run` はプラン表示を続行する」とだけ告知していたが、このシムは委譲先（`multi-agent.sh`）へ `--cli codex-cli` を固定で足すため、codex 不在の `--dry-run` は他の AI CLI の有無に関わらず委譲先が rc=1 で停止し、プランは表示されない。原因は 2 通りあり、AI CLI が 1 本も PATH に無い場合は委譲先の CLI 検出が `ERROR: No AI CLIs are installed` で止まり、codex だけが不在で他の AI CLI がある場合は codex-cli の fallback 再割り当てが `--cli` フィルタで除外されて実行対象 0 件となり `ERROR: Execution plan is empty` で止まる。警告文と終了コード表の双方をこの読み分けに直した。挙動そのもの（委譲先の CLI 検出・プラン構築・終了コード）は変更していない
- multi-agent の 4 アダプタ共通の成果物書き込み（`adapter-common.sh` の `write_output`）が、書き込みの失敗を戻り値へ載せるようにした。以前は関数の最後のコマンドが表示行だったため、出力先が書き込み不可・容量不足でも戻り値 0 を返し、しかも「Review saved」と成功を名乗っていた。失敗した実行はこれで即座に止まり、成功を名乗る行も出さない
- 書き込みは同じディレクトリの一時ファイルへ行い、全量が書けたことをバイト数で確かめてから所定のパスへ移す方式にした。容量不足が本文の途中で起きた回に、切り詰められた成果物が所定のパスへ残ってオーケストレータの存在検査を通過し、「完成した結果」として resume キャッシュと統合レポートへ INCOMPLETE の印なしで載る経路を塞いだ。同じ場所に前回の完成した成果物が在る場合も、上書きに失敗した実行がそれを壊さない
- 成果物を書けなかったタスクの終了コードはオーケストレータ起因を表す 125 に固定した。CLI 自身は完走しており壊れているのは出力先なので、CLI のクラッシュ・認証切れと同じ番号へ混ぜない。オーケストレータ側の報告もこの番号を「CLI ではなくこちら側の失敗」と読み分けて 1 行で名指しする
- 成果物の宛先に既にディレクトリが在る場合を拒否するようにした。`mv` は一時ファイルをそのディレクトリの**中へ**移して 0 を返すため、所定のパスに成果物が無いまま「Review saved」と名乗る経路がここだけ残っていた。併せて publish の直後に通常ファイルの存在を確かめ、`mv` が 0 を返しても宛先に成果物が無い回は非 0 を返す
- 一時ファイル名は mktemp で作るようにした（使えない環境では従来どおり pid 由来の固定名へ落ち、その場合は書き込み前にそのパスが symlink でないことを確かめる）。予測可能な固定名は、先に置かれた symlink を追跡してその指し先を切り詰める余地を残していた
- ホスト委譲経路で成果物を書けなかった回に、壊れている対象（成果物の出力先）を名指しするようにした。以前は「ホストへ渡せなかった」という誤った理由で報告し、しかも書けない出力先へ失敗の記録を書きに行っていた
- レビュー走行中の作業ツリー編集ガードが、ホストのサブエージェントでレビューする経路でも発火するようになった。これまでは外部 CLI のオーケストレータが走っている間だけロックが置かれていたため、レビュー用サブエージェントを並列起動する経路ではガードが 1 度も発火しなかった。
- レビュー用サブエージェントの起動ごとに `.review-results/.review-in-flight.d/` へレーンが 1 本開く。取得は `tool_use_id` に対して冪等で、`SubagentStart` が来た時点でそのレーンへ `agent_id` を書き込み、`SubagentStop` は **`agent_id` が一致するレーンだけ**を閉じる（同じ `agent_id` の 2 回目以降は何も閉じない）。レーンが 1 本でも残っている間は編集系ツールと git の書き込みコマンドが止まるので、一部のレビュアーが終端しただけでは凍結が解けない。
- レーンを取る subagent の名簿は `FF_REVIEW_SUBAGENT_LOCK_TYPES` で差し替えられる（既定は read-only なレビュアーのみ）。`isolation: "worktree"` の隔離起動は親と作業ツリーを共有しないためレーンを取らない。**名簿の型で動いているレビュアー自身の編集も止めない**（自分の起動で開いたレーンで自分が止まる形を避ける）。
- 取りこぼしたレーンは、対応づいたもので `FF_REVIEW_SUBAGENT_LOCK_MAX_AGE_SECONDS`（既定 14400 秒 = 走行中ロックと同値）、まだ走り始めていないもので `FF_REVIEW_SUBAGENT_LOCK_PENDING_SECONDS`（既定 1800 秒）を過ぎると走査時に自動回収される。**回収したことは systemMessage で必ず通知される**ので、凍結が黙って解けることは無い。手動の回収手順は拒否理由に引用付きの実パスで出る（パスに空白や glob が含まれても安全な形）。
- レーン置き場が外部を指す symlink であるか、物理パスがリポジトリの外へ出る場合は、レーンを書かず・走査せず・削除しない（走査が上限超過レーンを削除するため、リポジトリ外のファイルを消しうる経路を塞いだ）。
- レビューエージェント起動時の dirty 確認が、レビュー結果の出力先を判定から除外するようになった。ガード自身の記帳で作業ツリーが dirty と判定され、以後の起動が毎回確認を出す形を避ける。判定順も「レーン取得 → `git status`」へ変え、`git status` に時間がかかった回でもレーンが必ず立つようにした。

### ドキュメント

- docs-template の CLAUDE.md セットアップ例と、setup-ai-config が生成する 3 ファイル（CLAUDE.md / AGENTS.md / copilot-instructions.md）へ「実測の記録先」節を追加した。実体数・版の一覧・時刻表・スコープ差の注記のような時間で腐る記述は正本へ書き足さず、`docs/08-knowledge/` の日付付き証跡文書（日付・スラッグ・`evidence.md` から成るファイル名）へ置く規範を、本文を複製せず `docs/MASTER.md` の「実測の記録先」を参照する 1 項目として、Claude Code / Codex / Copilot のどの入口からも等しく読めるようにした

## [0.104.0] - 2026-09-12

### 追加

- `merge-cleanup.sh` に `--dry-run` を追加した。1 つも削除せず、「実行した場合に削除されるリモートブランチ・ローカルブランチ・worktree・リモート取り残し」を一覧表示して終わる。保護ブランチ・dirty worktree・ガード情報の取得失敗による fail-closed な縮退の判定は通常実行と同じで、dry-run だけ緩むことはない。見送った `fetch --prune` とリモート削除の連鎖（削除 → prune → 新たに `[gone]` になるローカルブランチ → その worktree）は read-only の `git ls-remote` で予測して一覧へ含めるため、予告が実際の削除より少なくならない。リモートブランチの予告は実行時の `--force-with-lease` と同じ証拠基準（origin 上の ref が実在し、その PR の head と OID 一致）で出す
- `merge-cleanup.sh` に `--help` を追加した。使い方と破壊的処理の一覧を表示して終了し、PR 番号としては解釈しない。解析と早期終了は `mktemp` と `gh` / `jq` の存在確認より前にあるため、依存が入っていない環境でも usage が出る。引数なしの実行も、黙って終わらずに使い方を表示して非 0 で終わるようにした

### 変更

- 公開同期手順の契約検査 `tests/sync-sha-contract` に、定期実行点ゲートが `run-all.sh` のサマリー行 `checks-skipped` を非 0 のまま通すときの許容条件を固定する検査を追加した。手順側は「構造的な部分 skip（設計上の免除・上流仕様により照合が原理的に不可能・データ未到来・同期サイクル内で解消するもの）だけを続行させ、環境都合の部分 skip（外部 CLI や perl / yq / jq / iconv の不在、一時領域不可、root 実行）は 1 件でも名指しして中断する」を、理由文の許容表と実行可能な判定分岐の両方で持つ。全 suite を対象にするゲートでは恒久的な部分 skip が残るため `checks-skipped: total=0` は達成不能であり、達成不能な基準は必ず無視されるようになる。対象を 2 suite に限定した CHANGELOG footer 追従ゲートの側は `total=0` の要求を従来どおり維持し、その非対称が崩れないことも同じ検査で固定する
- 判定コード片の終了コード捕捉を `|| GATE_RC=$?` の形にした。手順書のコード片は `bash -e` で渡す規約に従って set -e 下で走るため、`GATE_RC=$?` を直後に書くと run-all が非 0 の時点でシェルごと落ち、中断理由と次の一手が表示されないまま終わる。一時ファイルは trap で後始末する
- `create-issue` スキルの粒度チェックへ「他リポジトリの台帳 ID を修飾しているか」を追加した。観測台帳・プレイブック・ADR の ID（`OBS-NNN` / `ACE-NNN-N` / `ADR-NNN`）を引用するとき、どのリポジトリの台帳かが文面だけで一意になる形を求める（本リポジトリの台帳を指す場合は修飾不要）。同じ番号の別エントリを掴む誤読を防ぐため
- 改善提案の出力例へ修飾漏れの 1 ブロックを追加し、`refine-issue` スキル手順 4 の対応表へ同名の行（非継承）を追加した
- 委譲プロンプトへ載せる事実主張を一次情報で確認する規定の正本を、multi-implement スキルから Multi-CLI Agent Orchestration の「委譲プロンプトへ載せる事実主張の一次情報確認」節へ移した。同梱スクリプト経由の CLI 委譲だけでなく、ホストが提供する Agent / Task ツールで直接起こしたサブエージェントへの委譲も対象であることを明記している
- 同じ規定へ「サブエージェントの完了報告を Issue コメント・PR 本文・別の委譲プロンプトへ転記する場面も同じ確認義務の対象」を追加した
- multi-implement スキルと Git Workflow の並列委譲手順、およびリポジトリ入口の開発ルールから同じ正本節を参照する形にし、規定の複製を作らずにどの委譲経路からも到達できるようにした
- 公開ミラー前の参照検査が、SSOT の組織配下にありながら公開が明示されていないリポジトリの GitHub URL（clone 用の SSH 形式、ホスト名の大文字小文字違い、明示ポート付きの形を含む）も検出するようになった。外部の公開リポジトリ URL と、リポジトリを指さない GitHub のパスは従来どおり対象外で、誤検出は増えない
- `create-issue` スキルの AI 工数の目安表へ「静的検出器・ゲートの新設」の行を追加した。実装分に加えて、既存資産へ当てて偽陽性クラスを潰す 1 巡とクロスモデルの回避形指摘への対応 1 巡を別項目で積むよう明記する（実装分の 1.0〜1.5 倍）
- 同スキルの「実装分」「レビュー対応分」の分割規定に 1 文を追加し、検出器・ゲートの新設では偽陽性クラスを潰す 1 巡をレビュー対応分とは別項目で積むことを明記した。クロスモデル指摘への対応（レビュー対応分）に畳むと、指摘に基づかない偽陽性潰しの工数が消えてしまうため
- あわせて `effort_ai_planned` の組み立て規定と工数ブロックのテンプレートを更新し、静的検出器・ゲートの新設では「実装分 + 偽陽性潰し分 + レビュー対応分」の 3 項目の和になることと、`effort_basis` の内訳にも 3 項目を書くことを明記した。2 項目固定のままだと、追加した要求が記入できる場所を持たず合計へ入らないため
- `/pre-commit-check` に「staged ファイル種別 → 単体で回す静的 suite」の固定表と実行手順を追加した。配布 Markdown（`docs-template/**/*.md` / `skills/**/*.md`）は `docs-gates` と `plugin-root-contract`、公開同期対象と changelog 断片は `sync-forbidden-patterns`、shell は `run-all` と `shellcheck` を commit 前に単体で回す。表は監視 glob を持たない固定表で、全件ゲートを置き換えない（全件ゲートは従来どおり全件で回し、プリフライトはその手前に置く安い先行検査）。対象種別が無ければ「対象なし」を 1 行で報告し、suite 不在・依存不足・suite 自身の skip は「実行できなかった」として「違反なし」と区別し緑扱いにしない。あわせて、staged パスから対象を選びながら実体は作業ツリーを読む構造で staged 側の違反が「違反なし」と報告される経路を塞ぐため、プリフライトの前提ゲート（staged パスについて index と作業ツリーの内容が一致することの確認）を追加した。不一致なら「違反なし」ではなく「判定不能」として fail-closed で止め、不一致のファイルを名指しして stage し直す案内を出す

### 修正

- `scripts/templates/codex-review.sh` の降格案内の見出しを原因非依存の文言にした。toolkit（`multi-agent.sh`）を解決できない経路でも固定で「Codex 不在のため」と名乗っていたため、codex が導入済みの環境で原因を誤って名指ししていた
- 同じ案内の手順 1 を経路ごとに出し分けるようにした。`multi-agent.sh` が見つからなかった経路では、その `multi-agent.sh` の実行ではなく `setup-multi-agent.sh` の再実行を案内する
- さらに同じ手順 1 を toolkit 解決の結果ごとに分けた。`FF_DEV_TOOLKIT_ROOT` が設定されているのに使えない場合は、`setup-multi-agent.sh` の再実行ではなく環境変数の修正 / 解除を案内する。探索順はこの環境変数が最優先なので、setup がサイドカーを直しても同じ指定が次回も先に勝ち、案内が次の一手にならなかった
- 案内が挙げる代替 CLI 候補を `multi-agent.sh` の CLI registry から導出するようにした。cost tier が metered の CLI は委譲先の既定ラインナップと同じ根拠で候補から外れる（従来は候補名が案内側に直書きされ、metered な CLI を勧めていた）
- codex CLI の実在検査を `--dry-run` 非指定時に限定した。`--dry-run` は CLI を 1 本も起動しないため、codex 不在でも警告に留めてプランを表示する（実行モードでは従来どおり exit 4 で停止する）
- `resolve_base_ref_for_size` が toolkit そのものを解決できなかった経路でも、生の値で diff サイズを測る旨を WARNING に残すようにした。歯止めによる skip は委譲前に exit 0 で終わるため、従来はどの基準で測って skip したかが記録に残らなかった
- 同関数の pipefail コメントの条件反転を修正した。exit code のマスクが起きるのは pipefail が無いときで、pipefail 下では非 0 が保たれる
- multi-agent.sh: 残存レポートの機械状態を読めずレビューを中断したとき、他の中断分岐と同じく `--fresh` での復帰手段を案内するようにした。この分岐だけ案内が無く、`--help` を読み直さないと再開できなかった
- multi-implement の観点プロンプト 5 件（documentation / feature-implementation / migration / refactoring / test-writing）で、出力フォーマット例を囲む外側のコードフェンスが閉じず、以降の節が丸ごとコードブロックとして描画されていた問題を修正した。入れ子の 3 連フェンスを含む例は外側を 4 連フェンスへ引き上げて開閉を揃えた
- 観点プロンプトのコードフェンス開閉を固定する検査を既存のテストスイートへ追加した。閉じフェンスが 1 つでも欠けると検査が失敗する
- PreToolUse ガード 6 本（checkout/restore・PR フォローアップ・background cwd・レビュー走行中・工数実績・起票ラベル）が、ASDD の任意 Hook ゲートで早期終了する経路でも stdin ペイロードを読み切ってから終了するようになった。ゲートの前置きを drain より後ろへ移した修正で、`.asdd` 設定があって Node.js が無い環境や、Hook 機能を無効にしている環境でも、ホストが EPIPE / SIGPIPE を受けなくなる
- 同梱の Node.js エントリ（`scripts/asdd/cli.mjs` / `scripts/asdd/work.mjs`）にも plugin root 固定ガードを追加した。shell スクリプトと同じ判定・同じ案内文言で、plugin root が消失・不整合のまま起動された場合に別のインストール領域へ切り替えず、案内付きで終了コード 2 で停止する。handoff が無い直接起動（端末・テスト・CI の pin 実行）と、ライブラリとして import した経路は従来どおり停止しない。

### ドキュメント

- 公開 README の「Bash ガード（PreToolUse）」節が実体（hooks.json の `PreToolUse`・`Bash` matcher）とずれていたのを直し、本数と各ガードの説明を現在の登録内容に合わせた。README の本数・実体名が実体からずれた場合に赤くなる検査を `tests/skill-count-consistency/verify.sh` へ追加した
- docs-template の MASTER.md 更新ルールに「実測の記録先」を追加し、`08-knowledge/README.md` を新設して日付付き証跡文書（例: `2026-09-12-example-evidence.md`）の置き場を定義した。正本に残すのは判断手順・判断に直結する境界値・測り直しコマンド・証跡へのリンクまでとし、実体数・版の一覧・時刻表のような時間で腐る記述は証跡文書へ置く規範を明文化した。
- `merge-cleanup` スキルと Git Workflow ガイドのマージ手順に、`gh pr merge --delete-branch` がローカルブランチ削除だけ失敗する場合の読み方を追記した。`failed to delete local branch ... used by worktree at ...` はマージやリモートブランチ削除の失敗を意味しないため、`gh pr view --json state` と `git ls-remote --heads` の実測で判定する手順を明示した
- 同じ箇所に、残ったリモートブランチを `gh api -X DELETE` で個別削除するときの注意も追記した。ブランチ名に含まれる `#` をそのまま渡すと URL のフラグメント区切りとして解釈され削除リクエストが失敗するため、URL エンコードしてから渡す必要がある
- あわせてリモート個別削除の手順を fail-closed にした。残存判定は `git ls-remote --exit-code` の終了コードで行い（通信・認証失敗で出力が空になる経路を「削除済み」と読まない）、削除前に残っている ref の OID が対象 PR の head と一致することを確認する（マージ後に同名ブランチが再利用されていると別作業を消すため）

## [0.103.0] - 2026-09-12

### 追加

- 新規 suite `host-route-parity` を追加した。ホスト経路（ルート指示文書 / repo-local スキル入口 / 配布スキル / 配布ドキュメント）と届け先ファイルの対応表を正本として読み、規定が 1 ホスト経路だけに入っている状態を検出する。repo-local スキル入口の集合一致（壊れた symlink も列挙に残す）、リポジトリ直下のホスト固有指示文書の逆向き導出、宣言した契約が経路ごとの正本ファイルに実在するかを双方向で照合する。外部ツールに依存せず、対応表を持たない checkout では suite 全体をスキップする
- `multi-review` スキルの「toolkit 変更 PR の制約」節へ、契約文・スキル・hook を変更した PR のセルフレビューで「その変更が全ホスト経路へ届いているか」を確認する導線を追加した。届け先の 3 系統（ルート指示文書 / 配布スキルの SKILL.md / 配布ドキュメントの正本節）と、非対称の正本表がある場合の参照先を明示する
- 同じ導線を配布ドキュメントの「セルフレビュー（PR作成前）」へも常置した。消費プロジェクト側もホストごとに別のルート指示文書（CLAUDE.md / AGENTS.md / copilot-instructions.md）と 2 つの repo-local スキル入口を持つため、1 経路だけに書いた規定が他ホストへ届かない失敗は同型に起きる
- 配布ドキュメントの「Implement の書き込み境界」節を実装に合わせて訂正した。staging だけへの限定が機械的に効くのは Codex の implement だけで、Grok / Claude Code / Copilot では sandbox の境界は repository root のままプロンプト契約であることを明記した

### 修正

- docs-template の 08-knowledge（TROUBLESHOOTING / LESSONS_LEARNED）に残っていた JWT 検証例を修正: `verifyToken` の戻り値と `validateTokenPayload` の引数が `any` で検証済みペイロードの形を表明していなかった。`sub` / `exp` / `iat` を持つ具体的なインタフェースへ変え、`jwt.verify` の戻り値は実行時の型ガード（`exp` / `iat` は NumericDate として `Number.isFinite` で検証）を通してから返すようにした
- 同じ例の catch 節が `unknown` な error から直接 `.message` を読んでいた点を、JWT 専用のエラーマッパー経由に改めた。HTTP ステータス境界向けの `normalizeExternalError` は通さない — JWT 検証エラーはステータスを持たないため、あの関数を通すと一時障害（再試行・本番フォールバックの対象）に分類され、署名不正や期限切れのトークンが握りつぶされる。専用マッパーは期限・時刻条件を認証エラーへ、署名不一致と不正形式をセキュリティエラーへ写し、いずれもフォールバック禁止カテゴリに倒す

## [0.102.0] - 2026-09-11

### 追加

- `scripts/templates/codex-review.sh`（配置済みシム）に `--print-toolkit-root[=root|kv]` を追加。レビューを実行せず、レビュー時と同じ解決順（`FF_DEV_TOOLKIT_ROOT` → Codex / Claude plugin cache の semantic version 最大 → sidecar）と fail closed で解決した ff-dev-toolkit のプラグインルートを stdout へ 1 行だけ出す（`=kv` は `root=` / `version=` / `source=` の 3 行）。終了コードは 0 = 解決 / 1 = どこにも無い（stdout 空）/ 2 = 解決を拒否（stdout 空。`FF_DEV_TOOLKIT_ROOT` が不正のほか、配置済みシムとの版不整合や plugin version と `agent-config.yaml` の不一致でも 2。どれも別候補へ落ちない）。消費側の hook / ゲートは sidecar（`scripts/.ff-dev-toolkit-root`）を自前で読まずに `root="$(bash scripts/codex-review.sh --print-toolkit-root)"` で toolkit の任意スクリプトを解決でき、plugin 更新のたびに sidecar が消えた版を指したまま記録だけが黙って止まる事象を構造的に避けられる。`docs-template` の Multi-CLI Review Orchestration に消費側向けの手順を追加し、`tests/review-wrapper-shim` が stale sidecar + cache 最大版の同居・不正な明示指定・未解決の 3 経路に加え、`=kv` 形式・未知形式の拒否・レビュー系オプションおよび `--help` との排他・`SKIP_CODEX_REVIEW` 非適用・`--` 透過・版不整合の拒否・明示指定時の `source=explicit` を固定する。

### 修正

- `multi-review` の sandbox 不可警告（dry-run の probe が「起動前に判明」と出す節）と `skills/multi-review/SKILL.md` の同じ箇所が、除外の手段として `--cli` の明示だけを案内していたのを、「今回だけ（`--cli` または `--exclude-cli`。どちらもその 1 回の引数）/ 恒久（プランに表示された設定ファイル、通常はプロジェクトの `.claude/agent-config.yaml` の `exclude_clis`）」の 2 択に改める。probe が「時間で復帰しない」と判定した失敗に対して毎回同じ手動除外を再演していた（導入先の観測台帳で Count 3）のは、既存の恒久策への導線が失敗を検知した当の場所に無かったため。警告は CLI 名を埋めた設定行（`exclude_clis: "grok-cli"`）をそのまま印字し、既に `exclude_clis` がある場合はキーを増やさず同じ 1 文字列へ空白区切りで足すこと、設定由来の除外は `--cli` で 1 回だけ戻せることも併記する。`tests/multi-agent-plan` が両導線・設定行・追記案内の印字を固定する。

## [0.101.0] - 2026-09-11

### 変更

- 公開ミラー同期の自己検査 suite に、文書中のリポジトリ間参照が公開読者から到達できるかを allowlist で判定する検査の契約を追加した。同期スクリプトを持たない公開 checkout ではこれまでどおり skip する

## [0.100.0] - 2026-09-11

### 追加

- 委譲先のエージェントが完了報告を返したあとも、そのエージェントがバックグラウンドで起こした子プロセスだけが走り続けることがある。完了後にその取り残しを確認して回収する契約を Multi-CLI Agent Orchestration の手順へ追加した
- 探し方は待機ループに限定せず、経過時間で絞る形にした。待機ループはシェル snapshot ラッパー越しに起動されるためコマンドラインに待機構文が現れず、内容で検索すると空振りする。実測では検索コマンドの取り残しもあり、孤児の形は任意の長時間バックグラウンド子プロセスである
- 検出コマンドは実値で載せ、回帰スイートがフェンス内の構文検査まで行う。エージェントホストの PID 一覧をプロセス一覧から引くのは、パターン検索では引数の長いプロセス（チェックを実行している当のセッションを含む）を取りこぼすため

### ドキュメント

- レビュー指摘を「箇所」でなく「系統」で分類し、原因を問う step を追加した。`out-of-scope-issue` の判定へ原因の軸（§1.0）を足し、トリガーは「発見の対象ファイル / 行が前巡の fix commit の差分に含まれる」「同型の発見が 2 回目」の 2 つに限定した
- `multi-review` と `multi-cli-review-orchestration.md` の収束判定へ、上限に達する前に原因を問うトリガーと、上限到達後に方針転換で再開する場合は追加の上限を宣言する規定を追加した。追加上限は Critical / Warning の解消義務を免除せず、未対応のまま残せるのは Suggestion 以下だけ
- PR テンプレート雛形の Cross-Model Review Results へ、前巡の fix 由来または同型 2 回目の指摘が出た場合の系統・原因・構造 Issue の要否の記入欄を追加した

## [0.99.0] - 2026-09-11

### 追加

- 公開リポジトリへ同期されるファイルについて、比較対象ブランチとの差分で**新しく追加された行**にだけ、参照先が文面だけでは一意にならない番号短縮形が混ざっていないかを検査するスクリプトを追加しました。既存行の同型はそのまま許容するため、公開前の同期を止めずに新しい混入だけを機械的に弾けます。
- この検査の許可規則は Issue 本文向けの既存走査器をそのまま使います。コードフェンス内・インラインコード内・markdown リンク内の記述と、完全な公開 URL 形式での参照は従来どおり通ります。
- まだ版管理に追加されていない新規ファイルは差分に現れないため、公開対象の配下にあるものはファイル全体を新しい追加として走査します。新しく書き起こしたファイルこそ混入の主な発生源なので、素通しにしません。
- コードフェンスが閉じられていないファイルでも走査を諦めません。このとき無効化するのは閉じられなかった開始行だけで、同じファイル内で正しく閉じているコードフェンスの内側は従来どおり通ります。
- 公開対象ディレクトリを持たないチェックアウトでは「対象 0 件」として正常終了し、比較対象ブランチを解決できない場合は黙って通さず検査不成立として停止します。
- multi-implement スキルの委譲プロンプト標準文言に、事実主張の確認義務をオーケストレータ（委譲する側）の規定として追加した。委譲プロンプトへ載せる事実主張は、レビュー指摘由来かオーケストレータ自身の観察かを問わず、実体の grep やスクリプトの終了コード契約、コミット済みブランチの内容確認といった一次情報で確認してから渡す
- この規定は、既存の「委譲先が指示からの逸脱を根拠つきで報告してよい」という委譲先側の規定とは別のものであると明記した。委譲先が逸脱を報告できることは、オーケストレータが事実確認を省略してよい理由にはならない
- PreToolUse（Bash）へ工数実績の未記入マージガードを追加した。閉じる Issue の本文に `ff-effort` ブロックがあるのに `effort_ai_actual` が未記入のままの `gh pr merge` を実行前に止め、未記入の Issue 番号・PR 番号つきの `/close-issue` を実行する案内・迂回手段を同じメッセージで示す。ブロックが無い Issue は従来どおり対象外で、遡及付与は強制しない
- 迂回は対象コマンドの先頭へ `FF_EFFORT_ACTUAL_ACK=1` を置いた場合のみ有効。ガード自体は `FF_DEV_TOOLKIT_SKIP_EFFORT_ACTUAL_GUARD=1` で無効化できる。`gh` / `jq` が無い環境、`gh` の呼び出しが失敗する環境では停止しない
- 対象は「この PR が閉じる Issue」。GitHub が解決した closing 参照を正本とし、それが取れないとき（closing keyword を書かない `Refs` 運用の PR）だけ本文を走査するので、長命の tracking Issue を `Refs` で参照する sub-PR は止まらない。既に閉じている Issue も対象外
- 未記入の判定は集計器 `effort-report.sh` の分類と同形。マーカー行は完全一致で見て、字下げ・行末空白・未閉鎖・複数ブロック・工数キーの書式不正（単位違い等）は集計器が別扱いする状態なので停止しない。本文が CRLF でも同じ結論になる
- 文字列やヒアドキュメント本文の中に書かれた `gh pr merge` では発火しない
- 起票ラベル契約ガード（PreToolUse / Bash）を追加した。起票スキルを経由せずに `gh issue create` を直接実行したとき、種別ラベルと優先度ラベル（`priority:` 名前空間）の欠落を実行前に止め、同じメッセージで迂回手段（起票スキル経由・不足ラベルの追加・環境変数 `FF_DEV_TOOLKIT_SKIP_ISSUE_LABEL_GUARD=1`）を案内する
- `follow-up` ラベルの欠落は止めない。起票が PR レビュー・実装から派生した発見かどうかはコマンド文字列から機械的に判定できないため、表示のみの案内に留める
- ラベル名の正本は推奨ラベル構成の軸別表（`setup-github-labels` スキル）で、ガード側は名前を持たない。対象リポジトリのラベル一覧を信用できないとき（照会の失敗・空の一覧・取得上限到達）は「不在」と断定せず素通しする
- 判定はコマンド文字列を行継続（行末のバックスラッシュ）と引用符を解いたうえで読む。複数行に分けた起票コマンドや、タイトル・本文にパイプ・セミコロン・アンパサンドを含む起票を誤って止めない。GitHub 既定のラベルのうち種別として使わない名前（`wontfix` や `question` など）は種別の充足として数えない

### 変更

- create-issue の受け入れ条件（AC）粒度チェックに項目を追加した。AC・参照文書・順序制約が既存の文言・アンカー・パス・行番号を引用している場合のみ、起票時点の作業リポジトリで grep（文言・アンカー）/ ls（パス）により実在を確認し、見つからなければ引用せず「新設」または「最近傍の節に置く」と実在に基づいて書くよう求める。改善提案の出力例にも該当パターンを追加した
- create-issue の完了報告に「引用実在確認: 済（対象 N 件）」または「引用実在確認: 対象なし」の1行を残す規定を追加した
- refine-issue の対応表にも同じ項目名の行を追加し、非継承（引用の実在確認は起票時点の責務であって、既に立った Issue の記述の曖昧さを扱う refine の対象外）とした
- Git ワークフローのコミット手順に、コミット前に staged なシェルファイルを単体チェックする案内を追加した。マルチバイト文字の直付け展開など、後段のレビューでは検出できない種類の違反をコミット前に見つけられるようにするための変更

### 修正

- 固定 root 経由で呼ばれる同梱スクリプトが、起動時に自分の実体位置とホストから渡された plugin root（`FF_DEV_TOOLKIT_ROOT` / `CLAUDE_PLUGIN_ROOT` / `GROK_PLUGIN_ROOT`）の整合を確認するようになった。食い違っていれば案内を出して非 0 で中断する。plugin root が消えた状態で、別インストール領域にある同名スクリプトへ切り替えて実行してしまう事故を、skill 本文の契約が届かなかった呼び出し元でも止められる（契約が散文だけにあると、その契約が守ろうとしている失敗と契約が手元から失われる条件が同じになる）
- スキル本文とドキュメントテンプレートの実行部を `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/merge-cleanup.sh"` の形に揃えた。ホストは plugin root を Bash ツールの環境変数として渡さず、実行部のテキストへ解決済みの絶対パスを差し込むだけなので、handoff を運ぶのが本文の resolver だけだと、本文が劣化して届かなかったちょうどそのときに handoff も消えてガードが素通しになる。代入を実行部と同じ 1 行に載せておくと、実行するスクリプトのパスだけを別領域へ書き換える操作がその行の中の不一致として検出される
- 中断の案内には、別インストール領域へ切り替えてはいけない理由（version 混在と未リリース WIP の実行）と、cache や別 checkout を探さずに plugin を再導入してから skill を呼び直す手順を含める
- ガードは候補を探索しない。cache / marketplace / 旧インストール領域の走査も、version 名の並べ替えによる選び直しも行わず、渡された値を正規化して自分の位置と比べるだけで判定する。handoff が 1 つも渡されていない直接起動（端末・テスト・pin した CI 実行）は従来どおり動く
- 判定できない状態は素通しではなく中断へ倒す。渡された root が実在しても、その plugin manifest を通常ファイルとして読めなければ「別 plugin だから自分宛てではない」とは言えないので中断する（更新中の部分的な消失では、判定材料そのものが壊れた領域の内側にある）。起動したスクリプト自身が symlink の場合も、実体位置の照合が成立しないため中断する
- 「別 plugin なので自分宛てではない」の判定に使う名前は、manifest の最上位オブジェクト直下にある `name` だけを読む。最初に現れる `name` 行を採る読み方だと、`author` のような入れ子オブジェクトが最上位の `name` より前にある manifest で作者名を掴んでしまい、同じ plugin の別インストール領域を別 plugin と誤読して照合ごと飛ばすことになる
- ガードは外部コマンドを使わず bash の組み込みだけで判定する。PATH が壊れた環境はこのガードが最後の砦になる場面そのもので、`dirname` / `grep` / `sed` に依存すると自分の位置を判定できないまま素通しになる。その代わり組み込み側の環境依存はガード自身で閉じており、パスの正規化は `CDPATH` を無効化して行う（`CDPATH` が効くと `cd` は別のディレクトリへ移動したうえで移動先を標準出力へ出すため、相対パスでの直接起動が自分の位置を取り違え、止めないと明言している端末・テスト・CI の起動まで中断していた）
- 起動時に、実行しているスクリプトの絶対パスと plugin の version を 1 行出すようにした。照合を飛ばした handoff がある場合はその変数名と理由も同じ行に出す。出力そのものが呼び出し側との契約になっているスクリプトでは、この 1 行だけを抑止する（抑止はスクリプト内部の名前リストに閉じており、環境変数では抑止できない。中断の判定と案内は抑止されない）
- 対象は固定 root 経由で呼ばれる同梱スクリプト 14 本（merge-cleanup / multi-agent / multi-review / setup-multi-agent / sweep-orphan-transcripts / workflow-tier / check-closing-keywords / check-merge-freshness / check-version-claims / check-plugin-versions / update-version-claim / ace-run-ts / check-issue-body-diff / effort-report）。呼び出し側からの名簿の導出は `${VAR:?案内}` のような修飾付きの綴りと brace 無しの綴りも拾う。複製の byte 一致・配置・中断コード・実際の停止は回帰テストが固定する

## [0.98.0] - 2026-09-11

### 追加

- worktree 隔離でエージェントへ委譲するときの依存プリフライト契約を Multi-CLI Agent Orchestration 文書へ正本として追加した。委譲先が worktree の中でゲート・テストを実行するなら、委譲プロンプトへ「worktree を作ったら、最初のゲート実行の前に依存インストールを済ませる」に相当する一文を常置し、コマンドは参照リンクではなく実値で書く（貼られたプロンプトの中では相対リンクが解決しないため）。git worktree が作るツリーは追跡ファイルしか持たず依存ディレクトリが空のまま始まるため、依存を要求する suite が環境都合で skip / fail し、最初のゲート実行 1 回分が捨てられていた。対策そのものはリポジトリのルール文書に書かれていたが、委譲されたエージェントはそのルール文書を読んでからゲートへ入るわけではなく、委譲プロンプトへ載らない限り届かない
- multi-implement スキルの重要ルールと標準文言節、配布 git-workflow のレビュアー隔離起動・worktree 並列実装手順・変異実測の起動プロンプト定型文から、この正本を参照するようにした
- 上記の契約が文言の消失・アンカーの改名・定型文のリンク退化で黙って失われないよう、回帰 suite worktree-preflight-contract を追加した（登録 suite 数 126 から 127 へ）

### 変更

- retrospective スキルの改善提案の起票を、ユーザー承認待ちから既定で自動起票へ変更した。起票前の既存確認（起票先の確定・知見ストア照合・既存 Issue の全文確認）を完了した提案は承認を待たずに起票（または既存 Issue への再発コメント追記）し、発行番号を振り返り結果の `起票:` 行で報告する。ノイズ抑制は観測台帳の閾値と既存確認が担っており、承認ゲートはそれらと重複していた。起票先を確定できない・既存確認を実行できない・既存 Issue の方針と矛盾する提案・個人環境への提案は従来どおり起票せず提示に留まる
- 承認待ち式は保険 `RETROSPECTIVE_FILING=ask` で戻せる（`RETROSPECTIVE_MODE` とは独立した起票側のスイッチ。「最後までやって」等の包括的な実行指示があるときだけ確認を省く従来の例外は ask モードの規定として残る）。スキルは hook 外から暗黙実行するときに `printenv RETROSPECTIVE_FILING` で実測し、UserPromptSubmit / Stop hook は `ask` のときだけ承認文言を注入する（`ask` 以外・未設定のときはスキルの規定を指す文言に変わる。台帳以外のファイル編集を行わない境界はどちらの文言にも残る）
- git-workflow / workflow-principles / DEPLOYMENT / README の「起票はユーザー承認後のみ」記述を新しい既定に合わせて更新した

## [0.97.0] - 2026-09-10

### 変更

- 工数レポート `effort-report.sh` の乖離率に分位点 p10 / p25 / p75 / p90 の出力を追加した（既定の text 形式と kv 形式の両方）。中央値と p90 だけでは、帯の較正に必要な四分位が読めなかった
- 工数乖離率の帯を実測 78 件（3 リポジトリ合算）の分布で較正し、0.77 〜 1.30 から 0.71 〜 1.40 へ変更した。上限は母集団の p75、下限はその逆数で、乗法対称（下限 = 1 ÷ 上限）は維持している。帯の端ちょうどは帯内として扱う
- close-issue スキルに帯の較正手順を追記した。較正母集団の条件（実績と予定がともに単位 d の正の数で、加算更新の途中でないこと）、どの分位点から帯を引くか、p10 〜 p90 を包む案を採らない理由を含む
- retrospective スキルの較正提案の発火条件を「母集団 20 件到達」から、次の再較正の条件（母集団が前回較正時の 2 倍、または帯内率の低下）へ更新した
- create-issue スキルの目安表を較正した。人間工数へ 0.3d の行を追加し、AI 工数側の目安表を新設した（0.1d 級の小変更は検証 2 回分を含めて 0.15d、画面の変更はクロスモデルレビュー 2 系統の反映込み、実機所見の修正は裏取りを実装分の前に置く、1 件で 1.0d 以上になる見積もりは置かずに分割する）

### 修正

- docs-template の 08-knowledge（TROUBLESHOOTING / LESSONS_LEARNED）に残っていた旧形式の再試行例を修正: レスポンスが失敗ステータスのとき何も投げずにループを抜け、宣言と裏腹に `undefined` を返していた。例を FALLBACK.md の再試行ユーティリティ `retryWithBackoff(fn, { operation })` の呼び出しへ置き換え（再試行可否の判定・Jitter・試行ごとのログはユーティリティ側が持つ）、失敗経路では `normalizeExternalError({ status, body })` で正規化したエラーを投げるようにし、バッチ処理例の `any[]` を型引数付きの配列にした
- `effort-report.sh` のマーカー警告が件数だけでなく該当 Issue の番号を列挙するようになりました（`kv` 形式には `suspect_marker_issues` キーを追加）。件数だけの警告では、読み手が直すべき Issue を特定できませんでした
- 同警告の近傍判定を、前後の空白を除いた行全体が 1 個の HTML コメントで `ff-effort` に言及しているものだけに限定しました。ブロックの外で `ff-effort` という語を散文や受け入れ条件で説明しているだけの Issue は疑わしいと数えません（綴りずれ・字下げ・行末空白の検出はこれまでどおり）

### セキュリティ

- 同梱 MCP サーバー（spec-docs）の依存を更新し、`npm audit --package-lock-only --audit-level=moderate` の報告を 0 件にした: nanoid を 3.3.16 から 3.3.18 へ（high 1 件、修正版 3.3.18 以上）、hono を 4.13.1 から 4.13.7 へ（moderate 3 件、修正版 4.13.5 以上）、vitest を 4.1.10 から 4.1.11 へ（同梱 @vitest/mocker の moderate 1 件、修正版 4.1.11 以上）
- smol-toml は依存元の markdownlint-cli2 0.23.2 が脆弱な 1.7.0 を厳密指定しており、修正版を引く上位版が公開されていない。`npm audit fix --force` が提案する markdownlint-cli2 0.21.0 へのダウングレードは markdownlint 本体の版が下がり TOML 設定サポートも失われるため採らず、package.json の overrides で smol-toml を修正版系列（1.7.1 以上）へ固定して 1.8.0 を解決させた。TOML 設定の読み込み経路が更新後も動くことは実測で確認している
- 今回更新した依存はいずれも同梱 MCP サーバーの配布バンドルに含まれない（開発時のみ利用される依存と、stdio-only の配布物では読み込まれない経路）。更新後の依存で再ビルドしても配布バンドルはバイト一致のままなので、配布物の変更は無い

## [0.96.0] - 2026-09-10

### 変更

- rsync が無い環境で同期契約テストが実装の退行と同じ失敗として報告されていたのを、環境都合で検証できなかった部分スキップとして別勘定に計上するよう変更した。何を測っていないかは実行結果の要約に名前で残る
- git のビルドや版により署名検証の出力がコミットフォーマット出力へ混ざらない環境で、署名表示の汚染テストが失敗していたのを部分スキップへ変更した。汚染源を作れているかどうかを検出してから本体を検証する

### 修正

- 同梱テストのうちレビューシムの toolkit 解決経路（サイドカー・キャッシュ・環境変数）を測る検査が、codex CLI を持たないホストでは「レビュー未実施」を表す終了コードにより失敗していた問題を修正した。これらの検査はホストに codex があるかどうかに依存しなくなり、起動口が 1 つに揃っているかを静的検査で守る

## [0.95.0] - 2026-09-10

### 追加

- `tests/run-all.sh`: clean な作業ツリーで起動した既定一覧の実行は、サマリー出力の直後・ゲート実測記録を書く前に作業ツリーの汚れを再評価するようになった。走行中に汚れていれば「この実行は鮮度記録の証拠にならない」旨と汚れたパスを stderr へ出す。終了コードは suite の結果だけで決まり（汚れでは非 0 にしない）、記録は従来どおり `DIRTY=yes` で書かれる。clean のまま完走した実行に追加の出力は無い。
- `tests/run-all.sh` / `tests/docs-gates` / `tests/docs-gates-runtime` が入口で UTF-8 ロケールを固定するようになった（`tests/lib/utf8-locale.sh`）。`LANG` / `LC_ALL` / `LC_CTYPE` が未設定の環境（Claude Code cloud の既定）ではマルチバイト正規表現を持つ検査が docs の内容と無関係に赤になっていた。実効 `LC_CTYPE` が UTF-8 なら何もせず、`locale -a` に `C.UTF-8` / `C.utf8` / `en_US.UTF-8` があればそれを `LC_ALL` に export し、無ければ 1 行警告して続行する
- `scripts/templates/codex-review.sh` は codex CLI が PATH に無いとき、または toolkit（`multi-agent.sh`）を解決できないとき、「Codex 不在のため Claude セルフレビュー（別コンテキストの reviewer サブエージェント）へ降格する」旨と self-review.md の継続手順（別 CLI へ再配分 → reviewer サブエージェントを read-only で起動 → 主担当のみで継続）を stderr に明示して非 0 で終了する（codex 不在は exit 4。レビューは実行していない）。実体名は `CODEX_REVIEW_CODEX_BIN` で差し替えられる
- `tests/mbcs-guard-failclosed` / `tests/review-wrapper-shim` は root 実行（`chmod 000` でも読める環境）で読み取り不能 fixture が成立しない検査を部分 skip として名指しするようになった（従来は fail）
- 新規 suite `tests/cloud-env-setup` を追加した。クラウド環境セットアップスクリプトの「導入不能でも exit 0 / 項目ごとに 1 行報告 / `--dry-run` は導入を実行しない」契約、`utf8-locale.sh` の分岐、環境プローブのロケール行を stub（apt-get / npm / curl / locale）と絞った PATH で実測する

### 変更

- `/pre-commit-check` に、staged した shell ファイル（`*.sh`）へ mbcs-guard / exit-code-guard の単体チェックを当てる手順を追加した。違反があれば commit へ進まない側の判定にし、検出器を実行できない場合も fail-closed で止める
- `.claude/skills/sync-dev-toolkit/SKILL.md` の手順 0a（静止確認）に、`gh pr list` の open PR・マージ間隔に加えて `git status --porcelain --untracked-files=all` / `git worktree list --porcelain` / `git branch --show-current` で同じ作業ツリーで動く並行セッションを実測する手順を追加した。判定は `git branch --show-current` が `develop`、`git worktree list --porcelain` の本ツリー行の `branch` フィールドが develop ブランチを指している、`git status --porcelain --untracked-files=all` が空という期待値との照合で行い、いずれかが異なれば検出とみなす。検出しても削除せず、パス・clean/dirty・最終更新を報告して着手を見送る運用にし、手順 0b / R / 1〜6 の各手順に入る直前にも再測して、変わっていればそのフェーズの結果を破棄して中断することを明記した。同期対象の統合ブランチ（公開側 `main`）への直 push は `-q` を付けず main への反映行が出力に含まれることを実測し、`Everything up-to-date` のみで反映行が無いときは `git rev-parse HEAD` と `git ls-remote origin main` の SHA を照合して不一致なら中断する旨も追記した
- Git Workflow ドキュメントの「長時間ゲートの開始前に並行マージの静止を確認する」節に、同じ作業ツリーで動く並行セッションの実測（未追跡ファイル・別ブランチへの checkout の検出）を並行マージの静止確認と並べて明記した
- PreToolUse の Bash cwd ガードが、linked worktree のあるリポジトリでは foreground の Bash も警告するようになりました。git worktree list が 2 本以上のツリーを返す状態でコマンドが絶対パスの cd で始まらないとき、どのツリーで走るかを固定するよう 1 行で促します。相対パスの編集や npm run が稼働中の別ツリーへ着弾する事故を、実行前に気づける形にするためです。
- 誤警告を減らしました。heredoc で複数行の手順を渡す形は本文の最初の実効行で判定し、本文が絶対パスの cd で始まっていれば鳴りません。echo / ls / cat / jq / grep / sed -n のような読み取り専用のコマンドも鳴りません。ただし allowlist はコマンド全体ではなくセグメント単位で見るため、git status に続けてテストを走らせるような複合コマンドは引き続き警告します。
- 実体の消えた worktree 登録（ディレクトリを消しただけで prune していない状態）は live なツリーとして数えません。判定に使う git の起動もファイルシステムで先に絞るようにして、1 回あたりの所要時間を実測で 74 ms から 8 ms（読み取り専用コマンド）・43 ms から 20 ms（linked worktree の無いリポジトリ）に短縮しました。
- 従来のモノレポ + background の警告は変わりません。警告は引き続き実行をブロックせず、git worktree list が使えない環境では無音のままです。無効化する環境変数名も変更していません。

### ドキュメント

- Git Workflow: 状態を変える複数行の手順は quoted heredoc で bash に渡し、プロンプト等の特殊文字（バッククォート・`$VAR`・条件展開）を含む文字列はヒアドキュメントで一時ファイルに書いてから渡す旨を明記した。対話シェルが zsh だと `$VAR` 展開や `set -e` の停止が bash と異なる挙動になり、無言に欠落・空振りするため。

## [0.94.0] - 2026-09-10

### 追加

- multi-agent review が走行中であることを出力ディレクトリの `.review-in-flight` ファイルで宣言するようにした。対象 HEAD・開始時刻（UTC）・観点一覧・PID を持ち、正常終了・破棄（DISCARDED）・タイムアウト・トラップ可能なシグナル（HUP / INT / TERM）で削除される。SIGKILL やホストのクラッシュではファイルが残るため、hook 側の stale 判定（PID の生存と、既定 4 時間の経過時間上限）が緩和策になる
- 新しい PreToolUse hook `guard-review-in-flight.sh` を追加した。上記のロックが在り、それを書いたプロセスが生存している間は、編集系ツール（Edit / Write / MultiEdit / NotebookEdit）と git の書き込み系コマンド（commit / rebase / checkout / switch / merge / stash / reset / apply など）を、開始 SHA と経過時間を添えて止める。ロックの実体パスを添えた `rm` がツール非依存の復旧手順で、Bash ツールなら対象 git コマンド先頭の `FF_REVIEW_LOCK_OVERRIDE=1` でも解除できる。プロセスが既に終了している残存ロックと、`FF_REVIEW_LOCK_MAX_AGE_SECONDS`（既定 4 時間）より古いロックは警告だけを出して通す。heredoc 本文の中の git、別リポジトリを指す `git -C`、read-only な `git stash list` / `git stash show` / `git restore --staged` では発火しない。走行中の作業ツリー変更でレビュー結果が丸ごと破棄される事故に対する追加の防御層で、既存のリビジョン検査・起動バナーの挙動は変えていない
- 統合レポートの「今回の実行が書いていない結果ファイル」の名指しに、前回の実行が破棄済みと印を付けたファイルの件数を併記するようにした
- multi-agent.sh: モデル側のプロンプト超過で CLI が落ちた場合を新しい失敗分類として切り分け、レビュー対象 diff のバイト数と変更ファイル数を実行ログ・統合レポート・失敗した観点の成果物に添えるようにした。語彙照合は誤診を避けるため 2 段構成（拒否文そのものは CLI stderr なら単独で採り、`context length` / `token limit` のような一般語は API エラーの文脈語との同一行共起を要求。保全された部分出力側は行頭がエラーの体裁である行だけを見る）。この実行が同じ理由で全滅した場合は、個別の再実行コマンドより先に「まず diff を確認せよ。CLI の再実行では直らない」の集約案内を出す（巨大 diff の既知の混入元として、退避済みの過去結果ディレクトリを名指しする）。原因を特定できなかったタスクは全滅判定を阻害せず、タイムアウトしたタスクがあれば全滅とは言わない。実行前の diff サイズ警告は行わない
- `scripts/multi-agent.sh` に `--exclude-cli NAME`（繰り返し可）を追加した。指定した CLI は「未インストール」と同じ扱いになり、担当観点は既存の fallback 経路へ回る。除外したことと出所は実行プランに 1 行出る
- 設定ファイル（同梱既定の `agent-config.yaml` と、それを上書きするプロジェクト側 `.claude/agent-config.yaml`）の新しいキー `exclude_clis`（空白またはカンマ区切りの 1 文字列）で環境ごとの既定除外を置ける。CLI 引数の除外と設定の除外は和集合で、プラン表示にはどちらの由来かが出る。その 1 回だけ戻したいときは `--cli NAME` を明示すると設定の除外より優先される
- 除外の結果 `--mode cross-model` の実行対象が 1 本になった場合、クロスモデルが成立していないことをプランが警告する
- 存在しない CLI 名の `--exclude-cli` 指定、空文字の値、`--cli` と `--exclude-cli` が同じ CLI を名指しする矛盾指定は、プランを組む前に非 0 で拒否する。設定 `exclude_clis` 側の未知名（retire 済み CLI 名など）は実行を止めず、その名前だけを警告つきで読み飛ばす
- `--mode pair` で主・副が除外された場合、「未インストール」ではなく除外と出所を名乗る。副が除外で落ちた回は単一レビューへ縮退したことを警告し、主が除外された回は解除方法（除外を外す / 別の主を選ぶ）を案内して非 0 で止まる
- 委譲シム `codex-review.sh` も `--exclude-cli` を受け取り、委譲先へそのまま渡す

### 修正

- codex-review.sh: diff サイズの歯止め（CODEX_REVIEW_MIN_LINES / CODEX_REVIEW_MAX_DIFF_BYTES）の計測基準を、委譲先 multi-agent.sh がレビューに使う base ref と同じ解決（ローカル base が無い / stale なら origin/BASE）に揃えた。ローカルに base ブランチが無いクローン（clone --branch / CI）でレビューが起動せず終了していた問題と、stale なローカル base で測って新しい基準でレビューしていた不一致を解消する。
- 自動振り返りの UserPromptSubmit 事前注入が、入れ子で起動された非対話の `claude -p` の stdout にも振り返り行を混ぜ、レビューラッパーの exact 一致 ping（`Return exactly: ok`）を落としていた問題に対処した。hook 入力を実測したところ print / headless / `output_format` に相当するフィールドが無く（`permission_mode` は `--permission-mode` の写しで対話セッションと同形）hook 側では判別できないため、フィールドの不在を根拠にした推測判定は入れず fail-open を維持し、抑止の正本を「起動側のスクリプトが子プロセスの環境へ `RETROSPECTIVE_MODE=off` を載せる」と定めて実測結果とともに文書化した
- retrospective スキルの自動発火節・自動コードレビュー運用手順・レビューエージェント作成ガイドに、stdout が成果物になる入れ子起動での `RETROSPECTIVE_MODE=off` 前置きを追記した
- 同梱の Claude Code アダプタ（`scripts/adapters/claude-code-adapter.sh`）が起動する入れ子の非対話 `claude -p` へ `RETROSPECTIVE_MODE=off` を載せるようにした。このアダプタは CLI の stdout をレビュー成果物としてそのまま捕捉するため、前置きが無いと振り返り行がレビュー本文へ混ざる。子プロセスの環境に実際に載ることは argv ではなく環境を実測する検査で固定した
- multi-agent `--fresh` now archives the previous run inside the output directory (`.review-results/.prev-TIMESTAMP/`) instead of the sibling `.review-results.prev-TIMESTAMP/`. The sibling name did not match the `.review-results/` ignore pattern that consuming repositories are told to use, so the archived results showed up as untracked files and were swept into commits (measured: 521 files, about 8MB, which then overflowed the prompt of the next cross-model review). Consumers need no gitignore change. The same fix applies to `.explore-results` and `.implement-results`.
- Because the archive is now ignored along with the output directory, it no longer shows up as an untracked path, so `--fresh` prints the current archive count and total size after each archiving run. Clean them up with `rm -rf .review-results/.prev-*` (and the matching `.explore-results` / `.implement-results` patterns) once you no longer need them.
- Archives left by earlier versions used the sibling name and are not collected automatically: remove those with `rm -rf .review-results.prev-*`.
- レビューエージェント（`pr-review-toolkit` の subagent）を未コミットの変更がある作業ツリーで起動しようとしたとき、起動前に確認を出すようにした。エージェントは base からの差分（コミット済みの内容）を見るため、未コミットの修正は存在しないものとして扱われ、対応済みの指摘が「未解消」と判定される。確認はブロックではなく、コミットしてから起動するか、意図してそのまま続行するかを選べる
- 判定は `git status --porcelain` の出力有無で行うため、gitignore 済みのビルド成果物だけがある状態では発火しない。作業ツリーが clean なら何も表示しない
- multi-review スキルの前提を、cross-model CLI 経路（未コミットでも可）とレビューエージェント経路（コミット済みのみ）で分けて記述した

### ドキュメント

- セルフレビューの「レビュー担当の選択と利用制限時の継続」に、ホストと別モデルによるクロスレビューの完走が 0 本のとき、主担当のみへ落ちる前に Toolkit のレビューエージェントを read-only で並列起動する段を追加した。エージェントはホストと同じモデルで動くためモデル独立性は回復せず、位置づけは「別モデルの代替」ではなく「主担当のみで継続する前に、既存の利用・課金許可の範囲で観点を増やす段」であることと、記録を「クロスレビュー未実施（同一モデルの追加観点で代替）」とすることを明記している。ホスト非対応 / Toolkit 未導入なら理由を記録して従来どおり主担当のみで継続できる
- 同じ規則を要約していた Git Workflow・Multi-CLI Review Orchestration・Workflow Principles の各記述と、multi-review スキルの 2 箇所を同じ順序へ揃えた（片方だけ直すと消費側が新しい段を飛ばす指示を出すため）
- `/multi-review` の SKILL.md に「レビュー待ち時間の使い方」の項を追加し、`gh` 経由の GitHub 側作業（Issue/PR 本文の更新・follow-up の起票・完了報告の下書き）は許可、ファイルの編集を溜めて次の回転を未コミットの作業ツリーで起動することは禁止と、同じ 1 項に対で明記した

## [0.93.0] - 2026-09-08

### ドキュメント

- Git Workflow ドキュメントの「Epic の一括対応」節に、仕上げ担当が PR ブランチを detached HEAD で扱い（並列側の worktree が同名ブランチを保持していると checkout が失敗するため）、マージは PR 番号を明示した squash マージとリモートブランチ削除の 2 手に分割する、という役割表の記述を追加した
- 同節の「並列マージで残る定型作業」に、frontmatter version と suite 数は並列側が確定値を書かず、仕上げ側が rebase 後に既定ブランチの現在値とテストランナーの登録実体から作り直し、双方の変更履歴エントリを保持したまま claim を再生成する、という規則を統合した。この振り直しは Epic のバッチ運用に限らず、同じ文書を触る単発 PR が同時に開いているときにも同じ手順で適用する

## [0.92.0] - 2026-09-08

### 追加

- 対話型の初期構築 asdd-init と日常利用 asdd-work を追加。市民開発・開発者向けの設定、必要な文書、AI入口を合意内容から構築し、再設定では手編集を保持する。
- 合意したGitHub記録先と保存範囲でIssue・成果物履歴を記録し、再開時に既存記録を照合する。記録失敗・push拒否は未同期として報告する。
- 新規ASDD 2.0構成ではACEと自動振り返りを初期無効にし、Hookと既存スキルが共通設定を参照する。設定のない既存プロジェクトは従来動作を維持する。

### 修正

- ASDD 2.0の履歴保存にはIssue記録を必須とし、利用できない設定を初期構築時に検出する。手編集のマージでGitが未導入・実行不能の場合は、文書の競合と区別して案内する。

## [0.91.0] - 2026-09-08

### 変更

- grok CLI を plugin root のホストとして名指しし、Bash tool 環境の `${GROK_PLUGIN_ROOT}` があればそれを使い、未設定なら読み込んだ SKILL.md の `FF_DEV_TOOLKIT_SKILL_FILE` から root を固定するようにした。Claude Code の root と実体が食い違うときは停止する。plugin hooks は grok では発火しないため、振り返りは `/retrospective` の明示起動が必要であることと、Claude Code 併用時に Claude 互換スキャンが同名プラグインを影にしうることを導入文書に書いた

### 修正

- テスト suite が作る fixture Git リポジトリの初期化を共通ヘルパー `tests/lib/git-fixture.sh`（`ff_git_fixture_init`）へ集約。`GIT_DIR` 等が継承された環境や fixture が自前の `.git` を持たない状況で、合成 identity（fixture@example.invalid）が呼び出し元リポジトリの `.git/config` へ漏れて以後のコミットが fixture 名義になる不具合を修正。lib の source 時に `GIT_DIR` 系環境変数を unset して fixture 自身へ書かせ、それでも git dir が fixture 自身へ解決されない場合は identity を書かずに非 0 で止める（fail-closed）。回帰 suite `git-fixture-isolation` を追加
- テスト suite が fixture Git リポジトリへ書く合成 identity を、値に依らず隔離ヘルパー `tests/lib/git-fixture.sh`（`ff_git_fixture_init`）へ集約。残っていた自前の `git init` と `git config user.name` / `user.email` を置き換え、静的照合を identity 非依存の正規表現へ広げて未移行ファイルを allowlist 以外で拒否する

## [0.90.0] - 2026-09-08

### 変更

- レビュー担当を実装主体の Claude / Codex / Grok / Copilot と、それ以外の利用可能な最低1つに統一。他の候補がすべて利用不可なら、主担当のセルフレビューと品質条件を維持し、理由を記録して継続できるようにした。CLI の失敗・INCOMPLETE は未確認のまま保持する。

### 修正

- check-refine-invariants: Changelog 行の対応相手の無い括弧（閉じ忘れ・閉じ括弧の余り）を Compacted / Merged / Promoted / Archived の 4 ラベル共通で違反にした。これまで Merged は括弧を一切見ず、Archived / Promoted は理由部を走査する行でしか見なかったため、`- Archived: なし（未閉じ` のような行が黙って無視されていた。半角の閉じ余りは**全角括弧書きの中に現れる** `（理由: a) 速い）` に限って引き続き受理し、括弧書きの外の `- Compacted: ACE-1-1)` のような形は違反にする

## [0.89.0] - 2026-09-08

### 追加

- `tests/docs-gates/verify.sh` に、テスト戦略ガイドの必須 suite 名簿を既定ランナーの `REQUIRED_SUITES` と双方向で機械照合する検査を追加した。名簿にあって実体に無い名・実体にあって名簿に無い名の両方を名指しで報告する

### 修正

- ACE refine 不変条件ゲートが、Playbook Changelog の操作行（Compacted / Archived / Promoted / Merged）で括弧の対応種の食い違い（`（…)` や `(…）`）を違反として報告するようになりました。開き括弧と閉じ括弧の種類が混ざった行は注記の範囲が書き手の意図とずれたまま受理されていました
- 同ゲートは、操作を宣言しているのに ID が括弧の中の列挙にしか無い行（`- Compacted: 3 件（ACE-1-1, ACE-2-1）をまとめて圧縮`）も違反として報告するようになりました。従来はこの形が「無操作」と同じ扱いになり、宣言された ID がアーカイブ存在・provenance・逐語一致の検査から丸ごと外れていました。括弧の中が散文の注記（`- Archived: なし（ACE-X は次回再評価）`）は従来どおり無視されます
- docs 走査ライブラリ（tests/lib/docs-scan.sh）が CRLF 改行の Markdown で行末 CR を許容するようになった。Frontmatter 判定・本文抽出・Changelog 節の切り出しが CRLF 文書でも LF 文書と同じ結果を返し、同梱 MCP 側の走査（行を `\r?\n` で分割する実装）と判定が一致する
- 通常のACE収集で業務知識を毎回評価し、未評価を候補なしと扱わないようにしました。自律収集は補足文書の未配置だけで停止せず、同梱の保存契約を適用します。

## [0.88.0] - 2026-09-08

### 追加

- ACEに業務知識のdomain分類、指定資料からの収集、根拠と確認状態の検査、設計書への別PR反映と既存環境の更新経路を追加しました。

### 修正

- CLI不在を検証するテストのPATHを隔離し、ホストに導入された実CLIを誤って起動する経路を防ぎました。

## [0.87.0] - 2026-09-08

### 変更

- リリース準備時にも版節のパスを最新公開タグと機械照合し、出荷済みの内容の誤帰属を公開前に検出する。

### 修正

- run-all の全件実行（CI の scheduled run）が走行中の並行操作（default ブランチへの push・公開タグの push）と競合して赤になる問題を修正。`scripts/check-version-claims.sh` は `GITHUB_ACTIONS=true` のとき origin/default を fetch せず job 開始時点の remote-tracking ref を基準にし（ローカルでは従来どおり fetch して先行なら「rebase 後に再実行」で非 0）、`tests/changelog-public-tags/verify.sh` は同じ条件のときだけ checkout 時点の CHANGELOG footer が知る最新版より 1 版新しい公開タグを「照合対象外」のインデント付き部分 skip として報告し、footer が知る範囲の整合（起点不一致・リンク行の不整合・欠落）は従来どおり赤にする（2 版以上新しければ drift として赤。ローカル実行は従来どおり live のタグ列全体と照合する）。selftest に「footer より新しいタグ」の fixture と 8 ケースを追加した

## [0.86.3] - 2026-09-07

### 修正

- PreToolUse hook 3 本（`guard-background-cwd` / `guard-checkout-restore` / `guard-pr-followup`）が stdin を外部コマンド `cat` で読んでいたため、PATH が空・壊れた環境では stdin を読まずに exit し、書き手（ホスト）が EPIPE を受ける問題を修正。bash 組み込みの `read` で読み切ってから fail-open / opt-out するようにし、各 suite にパイプバッファより大きい入力で drain 漏れをどの OS でも決定的に検出するケースを追加した

## [0.86.2] - 2026-09-07

### 修正

- docs-template のエラーハンドリング例を修正: `AppError` に `cause` と分類 `category`（never-fallback / transient / permanent）を追加し、外部境界の正規化 `normalizeExternalError()`、deny-by-default の `fallbackInProdOnly()`、再試行可否判定・Jitter・試行ログ付きの `retryWithBackoff()`、`Logger` / `Metrics` の単一契約を PATTERNS.md / FALLBACK.md に置き、決済・メール・Slack・Webhook・分析の例（サイレント障害・冪等キー・部分送信の記録）と SKILL.md / CONVENTIONS.md / VALIDATION.md をそれに揃えた
- spec-docs MCP サーバーのビルドツール esbuild を ^0.28.0 へ更新し、`package-lock.json` を全依存が整合する状態へ再生成した。従来は vitest 4 が同梱する vite 8 の optional peer（esbuild ^0.27 || ^0.28）と root の esbuild ^0.25 が食い違い、Node 22 同梱の npm 10 系で `npm ci` を実行すると「Missing: esbuild@0.28.2 from lock file」で失敗していた（npm 11 系では再現しない）。`dist/index.js` は更新後の esbuild で再ビルドしてコミットしている
- `mcp-dist-gate` suite に lockfile 整合検査（`npm ls --package-lock-only --all`）を追加し、lockfile が満たさない依存 edge を npm の版に依らず fail-closed で検出する

### ドキュメント

- `/init-docs` の置換ポリシーに、ステップ1の情報で埋まるプレースホルダーの一覧（ファイル別）と、番号を持つ例示（ADR 記述例）を実採番へ書き換えない規則を追加。docs-template の ARCHITECTURE.md の ADR 記述例を非実在番号に変更
- docs-template の初期セット文書（PATTERNS.md / DECISION_TREE.md / TESTING.md）に残っていた初期セット外ファイルへの角括弧リンク（雛形 `.skeleton.ts` / `.sql` を含む）を案内テキストに変更し、`/init-docs` 展開直後のリンク切れを解消。DECISION_TREE.md / CONVENTIONS.md に残っていた展開前のディレクトリ名を展開先の `docs/` に修正。配布物の可搬性検査を .github ディレクトリ配下の文書から初期セット 20 文書へ拡張

## [0.86.1] - 2026-09-06

### 修正

- 変更履歴の既存ゲート記録器への参照を明確化し、新版で変更したファイルとして誤って判定される表記を修正。

## [0.86.0] - 2026-09-06

### 追加

- multi-agent: `--dry-run` の実行プラン表示時に Grok CLI のサンドボックス適用可否を probe し、適用できない環境ではその CLI の行に「sandbox を適用できません」「プランに載っていても未実行になる」と CLI 自身が出した理由つきで表示するようにした。probe はモデルを呼ばないローカルサブコマンドで行うため課金されない。判定は片側で、拒否を確定できたときだけ警告し、確定できなければ黙る（警告が出ないことは実行成功の保証ではない）。検査対象はサンドボックスの適用可否だけで、認証・残高は従来どおり probe しない。警告が出た CLI も実行プランからは外さない
- `tests/run-all.sh` に起動ガードを追加した。引数なしの既定一覧を未コミットの変更（未追跡ファイルを含む）がある作業ツリーで起動すると、suite を 1 つも実行せず、未コミットのパスと「コミットしてから再実行する」旨を stderr へ出して非 0 で終わる。ゲート実測の鮮度記録も作成・更新しない
- 汚れているかを確認できない場合（`git` が無い、リポジトリの外）も clean と断定せずに停止する（fail-closed）。汚れの判定は既存のゲート記録器と同じ述語（`git status --porcelain` の stdout が非空）を使う
- オプトアウトは `FF_RUN_ALL_ALLOW_DIRTY=1`。従来どおり実行されるが、鮮度記録は従来どおり `DIRTY=yes` で書かれる。対象は引数なしの既定一覧だけで、明示引数の実行と検査専用モード（宣言ダンプ・登録照合のみ）には掛からない
- PreToolUse（Bash）に background 実行の cwd ガードを追加した。モノレポ（リポジトリ直下に packages/ がある、または子ディレクトリに package.json が 2 つ以上）で `run_in_background` が真の Bash を、先頭コマンドが絶対パスの `cd` でないまま起動しようとしたとき、`systemMessage` で「background の Bash はセッション cwd（worktree root）から始まる。パッケージ配下で実行するなら先頭で絶対パスの `cd` を書く」旨を警告する。
- この警告は実行をブロックしない（exit 0）。`cd "$(git rev-parse --show-toplevel)"` のようにその場で絶対化するイディオムや変数展開は評価できないため無音側へ倒し、foreground・単一パッケージのリポジトリ・`run_in_background` を渡さないハーネス・git リポジトリ外・jq 不在・壊れた入力も無音で通す（fail-open）。opt-out は環境変数 `FF_DEV_TOOLKIT_SKIP_BACKGROUND_CWD_GUARD=1`。
- Claude の呼び出し単位の effort 指定と起動前検証、Claude/Codex の要求値・継承元の表示を追加。レビュー・調査・実装とネイティブ委譲に共通の作業別選択手順を整備。

### 変更

- `multi-implement` / `multi-explore` / `multi-review` の起動手順と Git Workflow の background 実行の規定に、background 完了を待つ場合は foreground の `sleep` や自作の待機ループで空回りせず Monitor（無ければ `until` ループの background bash）を armed してから停止し、完了通知で再開する旨を明記した
- create-issue の工数見積もり手順で、AI 工数を「実装分」と「レビュー対応分」に分けて積み、レビュー対応分は直前にマージした同種 Issue の乖離実績で補正するよう明文化した（補正元が無い場合の既定値も併記）
- レビュー往復は回数だけでなく作り直しうる中身を書き、読めない部分には不確実性の幅を理由付きで積む手順を追加した

### ドキュメント

- close-issue のマージ直前手順に、PR に登録された checks が無い場合は完了を待たずローカル全件ゲート + 鮮度照合をマージ根拠にする分岐を追加した
- git-workflow のマージ手順に、`no checks reported` を CI 通過とみなさない旨と、待機とマージを 1 つのコマンドチェーンに繋がない旨を明記した

## [0.85.0] - 2026-09-06

### 変更

- ace-curate / close-issue の文字列パッチ手順の既定を、`python3` ヒアドキュメントから、1 行目に `# -*- coding: utf-8 -*-` を置いた script file を書き出して `python3` で実行する形へ変更した。ヒアドキュメント形は環境により `SyntaxError: Non-UTF-8 code starting with '\xe5' ... but no encoding declared` で 1 行も実行されずに落ち、`PYTHONUTF8=1` だけでは不足する実測が https://github.com/feel-flow/ff-dev-toolkit/issues/87 で複数回報告された。

### ドキュメント

- close-issue スキルの Refs 運用ガイドに、`Closes` を一度でも書いた PR はマージ直前に `Refs` へ切り替えてもクローズリンク残存で自動クローズされうる旨と、切替は PR 作成時点までに行う注記を追加した
- テスト suite を追加・強化する PR のセルフレビュー節に、pr-test-analyzer / silent-failure-hunter へ「隔離 worktree 内で自作の変異を 2〜3 種当てて suite が赤になるかを実測し、生存した変異を報告する」定型プロンプトを追加した
- multi-implement スキルの委譲プロンプトへ、指示からの逸脱を根拠つきで報告してよい旨の標準文言を常置した
- git-workflow.md に、全件ゲートや公開同期の長時間ゲートを開始する前に並行マージが静止しているかを確認し、静止していなければ逐次化を依頼する手順を追加した
- 並行 SubAgent 運用では、SubAgent の全件ゲートを親のマージ完了後またはマージを止めている窓で回す旨を明記した
- retrospective スキルの「承認と起票」に、利用者がそのセッションで「最後までやって」等の包括的な実行指示を直接出している場合は、その範囲内の観測 Issue の起票・再発コメント追記・台帳 Count 更新を改めて確認せずに実施して結果を振り返りで報告する例外を追加した（特急レーンの重大起票は従来どおり提示してから実施）。workflow-principles テンプレートにも同じ例外を伝播し、契約テストに針と変異ケースを追加した

## [0.84.0] - 2026-09-06

### 追加

- `docs-gates`: `06-reference/DECISIONS.md` の ADR 番号整合を検査するようになった。見出し `## ADR-N:` と `## 決定ログ` 節の表から番号集合を作り、それぞれの重複と両集合の差分（見出しのみ / 表のみ）を非 0 で名指しする。コードフェンス内の雛形・コマンド例は名簿へ入れず、番号は数値へ正規化して比較する。対象は配布テンプレートと、存在すればリポジトリ側の正本の両方
- 判定本体を `tests/docs-gates/adr-number-scan.sh` に分離したので、導入先のリポジトリからも `bash adr-number-scan.sh DECISIONS.md` の形で単体実行できる（rc=0 整合 / 1 不整合 / 2 抽出不能）
- `validate-docs` スキルに、導入先の `docs/06-reference/DECISIONS.md` が存在する場合は同スクリプトで追加検査する旨の案内を 1 行追記した（docs-gates が当てるのは配布テンプレートとリポジトリ正本だけで、導入先の実文書には届かないため）
- 検出力 fixture を拡充した: 決定ログ節の外にある比較表を走査対象から除外すること、決定ログ表内のコードフェンスも除外対象になること、見出しゼロ埋め表記と表の非ゼロ埋め表記を同一番号として正規化すること、見出しが一切無い文書も fail-closed になることを個別 fixture で固定した

### 変更

- `tests/run-all.sh` のサマリーに、`mcp/node_modules` が無いために suite が skip / fail した場合だけ表示する `npm ci` 実行案内の 1 行を追加した。node_modules が揃っている実行では何も表示しない。
- `tests/run-all.sh` の必須 suite 名簿（`REQUIRED_SUITES`）を実体から逆向きに導出して双方向で照合するようにした。導出は「suite 全体の `○ skip` 経路を持つ」∪「`# run-all-required: yes` 宣言」−「`# run-all-required: no` 宣言」で、名簿から 1 行消すと登録漏れとして赤になる（従来は名簿→実体の一方向だけで、消した側は検出できなかった）。新しく suite 全体の skip 経路を足した suite は既定で必須になり、必須にしない判断は suite 側の `no` 宣言として残る
- 上の照合が検出力を引き継いだため、`tests/run-all/verify.sh` が持っていた一時領域依存の必須 suite 17 名のハードコード・ミラーを削除した。suite を追加・改名するときにこの名簿へ追随する必要は無くなった
- 逆向き導出の skip 述語を、ランナーの実行時判定と同じ境界へ揃えた。二重引用符の直後という形だけでなく単一引用符・`printf` の書式文字列・heredoc 本文の行頭 `○ skip` も拾い、代わりに出力文（`echo` / `printf`）でない行（アサートや期待値照合の中の文字列）は拾わない。二重引用符だけを見ていた形では、単一引用符で skip を出す suite が名簿に無くても緑のまま通った（実測）
- `# run-all-required:` 宣言の理由を機械的に必須にした。理由を欠く宣言は `yes` / `no` のどちらとしても扱わず赤にする（理由なしの `no` が判断の記録なしに必須から外す形を塞いだ）
- 必須集合の導出走査（awk）の終了コードを捨てず fail-closed にした。BSD awk は開けないファイルを警告して次へ進み最後に非 0 を返すため、従来は 1 本だけ読めない `verify.sh` があるとその suite が黙って導出から落ちていた
- `FF_RUN_ALL_DUMP_DECLARATIONS=1` で導出材料（1 行 1 suite の `名前:skip:yes:no:bad`）だけを出力する口を足し、`tests/run-all/verify.sh` の複製木生成がこの出力を使うようにした。導出述語の定義を `run-all.sh` 側 1 箇所へ戻している
- 同梱設定ファイル `scripts/agent-config.yaml` から `agents:` / `fallback:` の 2 ブロックを削除し、`scripts/multi-agent.sh` の該当関数（`get_cli_command` / `get_cli_cost_tier` / `get_cli_perspectives_*` / `get_cli_fallback`）を指す参照コメントへ置き換えた。この 2 ブロックは実行時に一度も読まれない人間向けの対応表で、実装とドリフトしても誰も気づけない位置にあった。CLI 名・起動コマンド・コスト帯・観点割当・代替 CLI の正本はこれまでどおり `multi-agent.sh` 側だけにあり、`--dry-run` が出力する実行プランは変更前後で同一（review / explore / implement × distributed / cross-model / pair、コスト戦略 3 種、CLI 明示 4 種、`--list-perspectives` の全 17 通りで差分なしを実測）。プロジェクト側の `.claude/agent-config.yaml` にこの 2 ブロックを書いていても従来どおり無視されるだけで、挙動は変わらない
- 上記に伴い、対応表と実装の一致を見張っていた回帰 suite 2 本（`agent-config-mirror` とその self-test）を複製ごと削除した。登録 suite 数は 121 から 119 になった。`cli-registry-completeness` には「畳んだ 2 ブロックがデータとして復活していないこと」の検査に加えて、削除 suite が持っていた yq フレーバーのゲート（Mike Farah yq v4 以外は fail-closed、不在は suite 全体のスキップとして run-all の必須名簿で明示許可を要求）と `agent-config.yaml` の構造検査（単一ドキュメント性・全 map 横断の重複キー）を引き継いだ。復活検知はキー位置だけを見る形へ広げ、行内コメント付き・行末空白付き・`{}`・引用キーのいずれでも赤になる
- `setup-multi-agent.sh` の設定確認ステップが表示していた「エージェント定義: N」を、CLI レジストリの正本の場所を案内する行へ差し替えた（設定ファイルから数えると常に 0 になるため）。yq の capability probe が確かめる式も、実際に読まれるネストしたキー（`tasks` 配下のタスク別設定）へ揃えた
- Markdown 契約検査の節スコープ照合ヘルパ `tests/lib/section-scope.sh` がコードフェンスを追跡するようになった。フェンス本文の `# コメント` 行や見出しの例示で節が早期終端しなくなり、テンプレートやコマンド列をフェンスへ収めた節でも針を節スコープで照合できる
- `closing-keyword-guard` / `retrospective-contract` / `review-rejection-discipline` の節スコープ照合を共有ヘルパへ移行した。針を別の節へ書き写しただけの変更が緑で通らなくなる
- 閉じられていないコードフェンスがある文書は、位置に依らず「検査不能」（赤）として扱うようになった。以前は対象見出しより後で開いたままのフェンスがあると節が文書末尾まで伸び、別の節にある針を拾って緑で通っていた
- 節本文そのものを要する検査のために `section_scope_extract` を公開した。`review-rejection-discipline` の番号列の順序検査が自前の awk をやめてこれを通すようになり、同一ファイル内に節の定義が 2 つ並存する状態を解消した
- `docs-gates` に、節スコープ照合の consumer 一覧（テスト戦略ガイドの表）と実体（ヘルパを source する suite）の突き合わせを追加した。移行済み suite を足して一覧を更新し忘れると赤になる

### 修正

- `tests/run-all/verify.sh` の逆向き導出検出テストが、SCRIPTS 配列への登録漏れ分岐と REQUIRED_SUITES 未掲載分岐を区別せずに合否判定しており、登録漏れ側の複製でも偽の緑になっていた不具合を修正した。未掲載分岐固有の案内文言の有無で分岐を縛った
- 同じ未登録検出の案内に、随伴先文書のパス・節名の含有アサートを追加した
- `docs/04-quality/TESTING.md` の「同ファイル内コメント 3 箇所」という記述を実測値の 4 箇所へ訂正した
- `tests/run-all/README.md` の検証ケース表に欠けていた case 13 の AC3・case 36・case 37・case 38 を追記した
- docs 走査の `## Changelog` 見出し判定を awk 版と TS 版で完全に一致させた。以前は awk 側が「空白ちょうど 1 個・末尾空白なし」に固定されていたのに対し、TS 側は `\s+`/`\s*` で複数空白・末尾空白・NBSP まで受理しており、`##  Changelog`（空白 2 個）や末尾空白付きの見出しで判定が割れていた。両側とも ASCII のスペース・タブのみを許す `[ \t]` クラスへ揃え、`##` と `Changelog` の間は 1 個以上・行末は 0 個以上の空白を許す規則で統一した
- 同じ見出し判定を持つ docs-version-changelog（version と Changelog 最大版の照合）と validate-docs-placeholders（本文カット）も同一の正規表現へ揃えた。前者は緩和後の見出しを持つ文書を黙って対象外にしていた
- 上記の一致を tests/docs-scan-mirror の fixture（空白 2 個・末尾空白の陽性ケースと、NBSP 区切りの負ケース）で機械照合する検査を追加した。あわせて、mirror が直接比較しない実消費経路の正規表現がドリフトしないよう、同一リテラルの出現数を awk 側 / TS 側で固定する静的ゲートを同 suite へ追加した
- テンプレートを指定する `mktemp -d` の呼び出しでも、終了コードが 0 のときに一時ディレクトリの実体を検査するようにした。以前は「成功しつつ stderr へ警告を出す」環境で警告文がパスへ混入し、以後の処理が「一時領域を用意できなかった」とは読めない失敗に化けていた
- テストランナーの自己検証に、この形（テンプレート付き `mktemp -d` の成功経路で実体を検査していない呼び出し）の再混入を走査する常設ケースを追加した
- プロンプトや生成物の UTF-8 検査で `iconv -f UTF-8 -t UTF-8` の変換結果を `/dev/null` へ捨てるのをやめ、一時ファイル（取れない環境ではパイプ）へ向けるようにした。macOS 26 の BSD iconv は出力先が `/dev/null` だと、多バイト文字が出力の 1024 バイト境界をまたぐ valid な入力でも rc=1（`Inappropriate ioctl for device`）を返し、レビュー用プロンプトが「不正な UTF-8」として CLI 起動前に止められたり、テストが内容と無関係に赤くなったりしていた。発生はバイト位置に依存するため、同じ内容でもリポジトリの絶対パスの長さで結果が入れ替わる
- `adapter-prompt-utf8` に、境界をまたぐ合成入力の直接判定と、tracked shell で同じ形（`/dev/null` 宛ての UTF-8 再解釈）が再混入していないことの静的検査を追加した

### ドキュメント

- `docs/04-quality/TESTING.md` に「新規 suite 追加の随伴先」節を新設した。`tests/` へ suite を 1 本追加した際に追随が要る箇所（`run-all.sh` の既定一覧・必須宣言・共通ライブラリの consumer 名簿・docs の suite 数記載・npm ci 一覧・公開 checkout 向けの明示許可列挙・週次 CI の導入手順）を、各行がどのゲートで検出されるか（または機械ゲートなしか）を併記した 1 つの一覧にまとめた。並列 PR がある場合の追従は仕上げ側（rebase 後）へ寄せる分岐も明記した
- `tests/run-all.sh` の登録漏れエラー（未登録 suite / 必須宣言が名簿に無い suite の 2 経路）に、追随先一覧を持つ文書へのパス案内を 1 行追加した
- 一覧の内容を固定する検査を `tests/docs-gates/` へ追加した。一覧から 1 行を落とす変異で赤になることを実測している
- `tests/effort-contract/verify.sh` の estimation カテゴリ検査に、恒常 skip が据え置きの決定であり、カテゴリファイル作成時に自動的に有効化される設計であることを明記するコメントを追加した

## [0.83.0] - 2026-09-04

### 追加

- `/create-issue` に起票直前の ISSUE_TEMPLATE 節 pre-flight を追加。対応する `.md` テンプレートの `## ` 見出しを本文と照合し、無い節を「省略した節」として fail-soft で報告するようになりました（一致するテンプレートが無いリポジトリでは何も出力せず、起票も止めません）。
- `multi-agent.sh --task review` now prints a one-line reminder before any review task starts — in both parallel and `--sequential` runs — warning not to touch the working tree (commit / push / checkout / edit) until the run finishes, together with the HEAD short SHA recorded when the run took its baseline.

### 変更

- merge-cleanup: 対象 PR のブランチを保持するリンクされたワークツリーを作業ディレクトリにしたまま実行した場合、破壊的処理へ入る前に中断するようにした。そのままでは掃除対象のワークツリー自身を削除できず、base ブランチを別のワークツリーが保持していれば復帰のためにそれを detached HEAD へ退避することになるため。案内には main worktree のパスと再実行コマンドを出し、bare リポジトリのようにパスを特定できない構成では原因と対処を示す。main worktree からの実行やほかのワークツリーからの実行（切り替えを伴わない掃除モード・detached HEAD・base 保持）は従来どおり完走する

### 修正

- multi-agent のレビュー基準ブランチ解決を「古くないほうの ref」を選ぶように変更した。ローカルブランチがリモート追跡 ref の真の祖先（= pull し忘れ）のときは origin 側を基準にするため、リベースで取り込んだ他ブランチのコミットがレビュー diff へ混入しなくなる。ローカルが一致・先行・分岐している場合は従来どおりローカルを尊重し、選択結果は双方の短縮 SHA 付きで 1 行報告する。祖先関係を判定できなかった場合（浅いクローンなど）はローカルを維持したうえで「判定できなかった」と明示する。リモートへの取得は行わない。解決はオプション解釈の最後に 1 回だけ行うため、`--base` を渡した実行でも使われない既定ブランチの報告は出ない。アダプタを直接起動したときの `--base` も同じ解決を通る。
- multi-agent のレビュー系列 ID と `--resume` の同一性判定が、指定されたブランチ名（解決前）を使うようになった。基準ブランチを pull しただけで同じレビュー文脈が別系列と判定され、未解決 Critical を引き継げずフルレビューへ落ちる誤判定がなくなる。
- レビュー系列タグを持たない旧形式の残存レポートがあるとき、絞り込みのないフルレビューが手動退避なしで新しいレビュー系列を開始するようにした
- レビュー系列をまたぐ残存レポートで絞り込み実行が止まったとき、エラー文にフルレビューの具体コマンドと --fresh による退避の案内を出すようにした
- レビュー CLI へ渡すプロンプトが、呼び出し側のロケール（日本語 Windows の codepage 932 や `LANG` 未設定の C ロケール）に依存して不正な UTF-8 になり、codex-cli が全観点でプロンプトを拒否していた問題を修正しました。オーケストレータが再実行案内を組み立てるときの引用をロケール非依存にし、プロンプトは CLI へ渡す直前に UTF-8 妥当性を検査して、不正なら CLI を起動する前に原因と回避策（`chcp 65001` と `LC_ALL=C.UTF-8`）を示して停止します。
- Windows 運用ドキュメントに、コンソールを UTF-8 へ揃える設定を追記しました。
- close-issue: マージコマンドの生成で `printf '%q'` を使うのをやめ、ロケールに依存しない単引用エスケープへ置き換えた。非 UTF-8 ロケール（コンソール codepage 932 / `LC_ALL=C`）で日本語の PR 件名・本文を通すと、生バイトと `$'\NNN'` が混在した不正な UTF-8 のコマンドが出力されていた

### ドキュメント

- COPILOT_AGENTS.md の code-reviewer 定義に、Claude Code 側の code-review 観点とは同期しない独立定義である旨を明記し、信頼度スコア表と見出し帯域の食い違い（76-90 表記を 80-90 へ修正）を解消しました

## [0.82.0] - 2026-09-04

### 変更

- 週次 public run-all ワークフローが参照する actions/checkout を v7.0.1、actions/setup-node を v7.0.0 の commit SHA へ更新した
- 同ワークフローの SHA ピン説明コメントが固定のメジャー版を名指ししていたのを改め、行末のバージョンコメントが示す版を参照する書き方へ変更した。Dependabot が uses 行と行末コメントだけを更新する仕様のため、説明側に版を直書きすると昇格のたびに説明だけが古くなる。同一行内の相対参照にすることでこのずれが再発しない

## [0.81.1] - 2026-09-04

### セキュリティ

- 同梱 MCP サーバー（spec-docs）の推移的依存を更新した: fast-uri を 3.1.5 から 3.1.7 へ（high 4 件の advisory、修正版 3.1.6 以上）、qs を 6.15.3 から 6.16.0 へ（moderate 2 件の advisory、修正版 6.16.0 以上）。fast-uri は配布バンドル `mcp/dist/index.js` に同梱されるため dist を再ビルドして更新した（qs は stdio-only の配布物に含まれない）。あわせて lockfile から vite 8 の optional peer である入れ子の esbuild 0.28.2 が除かれ、`npm install` を実行しても lockfile に差分が出なくなった

## [0.81.0] - 2026-09-03

### 変更

- 配布リポジトリを Public へ戻した（2026-09-02 に一時 Private 化したが、翌日に Public での公開へ戻した）。CLI からの導入に git の認証は不要になり、README の「Private リポジトリの認証」節を削除し、組織のプラグインディレクトリ配布はミラー複製の案内へ戻した。更新通知 hook の認証失敗時の無音スキップと、同梱テスト（changelog-fragments の footer ケース）が固定する認証ヘルパー対応・`url.*.insteadOf` の送信前検出は維持する

## [0.80.1] - 2026-09-03

### 修正

- 同梱テスト `tests/changelog-fragments/` の footer ケースと fake git fixture を、配布リポジトリが Private になった前提（HTTPS の認証ヘルパーを global 設定から読む・認証不在とアクセス権不足を別々に診断する・global の `url.*.insteadOf` による書き換えを送信前に検出する）へ追従させた。認証ヘルパーを切り離す旧設定へ戻す変更は fixture が非 0 で検出する

## [0.80.0] - 2026-09-03

### 追加

- 開発リポジトリ向けの隔離セルフテスト（`tests/live-ace-gates-selftest/`。ACE スクリプトの mirror を要するため配布物単体では実行対象外）に、圧縮済みエントリを後日アーカイブした形と、統合先が後日アーカイブされて統合元のポインタがアーカイブ内へ着地する形の fixture を追加した。どちらも実際のアーカイブ（追記型・provenance 行を重ねる並び）を写しており、Changelog のアーカイブ記録を消した場合とポインタを live 基準へ戻した場合に、docs-template 同梱のアーカイブリンク検査（check-archive-links）が非 0 で落ちることを併せて実測する
- 検証コマンドの終了コード誤読を静的に検出するガードを追加した。`cmd | head -20; echo "EXIT=$?"` のように出力整形フィルタ（head / tail / less / more / cat / tee / wc。`| sudo tee x` のような前置き 1 段も同じ）で終わるパイプラインの直後で `$?` を読む書き方と、zsh では空へ展開されて機能しない `PIPESTATUS` の参照を、tracked の shell スクリプトと SKILL.md / docs-template の bash フェンス本文から行番号つきで報告する。読む形は代入・`echo` のほか `if [ $? -ne 0 ]` などの制御構文も含み、`$?` を変えない空行・コメント行を跨いだ次の行も追う。パイプを挟まずログをファイルへ落として `$?` を読む形、終端そのものが測定対象の入力供給パイプ、コマンド置換・プロセス置換の内側のパイプ、引用符やコメントの中の記述は検出しない
- 同梱 resource を参照する skill の SKILL.md へ、plugin root が解決できない場合に案内付きで停止する実行時ガードを追加した。ガードは plugin root 固定契約の fence 直後に専用 marker で囲んだ byte 一致の複製で、シェルの `set -e` に依存せず `if` で構造的に停止する（status 2）
- `tests/plugin-root-contract/verify.sh` へ、この実行時ガードの削除と `set -e` 依存形への弱体化をそれぞれ赤にする negative control と、ガードが契約 fence の直後にあり resource 呼び出しより前で走ることを見る配置検査を追加した。review 系 resource を直接呼ぶ skill は root を解決するのが正本の resolver 側なのでガードの対象外とし、理由付き allowlist と対象数の絶対下限で黙って外れないようにした
- docs Frontmatter の回帰ゲート（`tests/docs-frontmatter-repo/`）へ、version の bump 幅（major / minor / patch）と `changeImpact`（high / medium / low）の対応検査を追加した。対応表は開発リポジトリの `docs/MASTER.md` のバージョニングルール節から導出し、suite へ複製しない（同文書が無いチェックアウトでは suite 全体を skip する）。比較 base は既定ブランチと HEAD の merge-base で、base 側に文書が無い初版と version 据え置きは緑、base 側に文書が在るのに blob を読めない場合は検査不能として赤、対応表を導出できないツリーは fail-closed で赤、base ref を解決できないチェックアウトではこの検査だけを部分 skip する

### 変更

- CHANGELOG の公開タグ検査 2 本（footer 比較リンクの追従検査と、最新版節の path-like マーカーの帰属検査）を `tests/changelog-public-tags/` へ統合し、対の selftest も `tests/changelog-public-tags-selftest/` へ 1 本化した。検査内容は統合前と同じで、ネットワーク到達不可による suite 全体の `○ skip` 判定だけを suite 内 1 箇所へ集約している
- 統合にともない、最新版節に compare リンクが無い場合と一時ディレクトリを作れない場合は、suite 全体ではなく帰属検査だけをインデント付きの部分 skip にした。同じ入力で成立する footer リンクの検査結果が、丸ごと skip に巻き込まれて報告から消えることがなくなる
- 検査対象を差し替えるテスト用 env は `FF_CHANGELOG_PUBLIC_TAGS_FILE` / `FF_CHANGELOG_PUBLIC_TAGS_REPO_URL` へ統合した（旧 `FF_CHANGELOG_LINKS_*` / `FF_CHANGELOG_ATTRIBUTION_*` は廃止）
- テストランナーの回帰検証 suite（`tests/run-all/`）をランナー契約の核心 4 領域（集計 / skip 判定 / fail-closed 経路 / 選択モード）へ縮小した。同じ検出対象を別の疑似 suite で二重に踏んでいたケースを検出力単位で統合した（削除したケースの検出対象は残るケースが引き継ぐ）
- `.claude/agent-config.yaml` で実際に読まれるキーの説明を Multi-CLI Agent Orchestration ガイド（`docs-template/05-operations/deployment/multi-cli-agent-orchestration.md`）の「実際に読まれるキー」節へ単一化し、multi-review / multi-explore / multi-implement / setup-ai-config の各スキルは同節への参照だけを持つようにした。同じ説明文を各スキルへ複製する運用をやめたので、複製同士のドリフト検査も不要になり削除した
- `agent-config-doc-sync` の照合を強化した。正本リンクの一致は閉じ括弧まで含む完全な Markdown リンク単位で見るようにし、複製の再検出は改行・連続空白を正規化してから照合するようにした
- 検査総数ガード廃止後に write-only 化していた会計変数（TOTAL / CASES / MAPPING_CASES / REPO_DOCS_CHECKED）と、`ok`/`bad` を素通しするだけのラッパー（`mapping_ok`/`mapping_bad`）を tests 配下の4 suite から除去した
- 配布リポジトリを Public から Private に変更し、feel-flow 組織メンバー（および招待された collaborator）限定の配布へ切り替えた。CLI からの導入には HTTPS の git 認証ヘルパー（`gh auth setup-git`）が前提になる。SSH 鍵だけでは同梱の更新通知 hook が HTTPS URL を固定で照会するため通知が出ない。認証ヘルパーがない環境では hook はハングせず無音でスキップする。README の「組織のプラグインディレクトリ（GitHubから同期）」節を、ミラー複製の案内から本リポジトリの直接登録へ改めた。LICENSE（Apache-2.0）は変えない
- Markdown 契約検査の節スコープ照合を `tests/lib/section-scope.sh` へ切り出した。見出しの一致本数が 1 本でなければ fail-closed とし、見出しから次の見出しまでを切り出してから固定文言を照合する。`ace-refine` suite のローカル実装だった同関数を置き換え、検査内容と結果は据え置き
- `refine-issue-skip-contract` と `issue-label-contract` の SKILL.md 検査のうち、「その節に在ること」自体が要件だった針を節スコープ照合へ移した。規定を別の節へ書き写しただけで手順側から消える退行が、文書全体の固定文言検索では緑のまま通っていた
- どの検査を節スコープへ寄せ、どれを文書全体のままにするかの判断基準を `tests/lib/section-scope.sh` のヘッダーコメントに置いた
- 見出し数を数える awk が失敗し `heading_hits` が空になるケースを検査不能として名指しし、fail-closed で赤くする分岐を追加した
- `skill-frontmatter` テストが全プラグインの SKILL.md を検査するようになった（旧: ff-dev-toolkit 内のスキルのみ）。description への未クォートのコロン+半角スペース混入も新たに検出する

### 修正

- docs 走査マスクの awk 実装と同梱 MCP の TypeScript 実装で、コードフェンス行頭のインデントとして受理する空白を半角空白とタブに統一した。TypeScript 側は正規表現の空白クラスに NBSP（U+00A0）や垂直タブも含めていたため、それらでインデントされたフェンスを片側だけがマスクしていた
- HTML コメントの閉じマーカー探索でもインラインコードスパンを区別するようにした。散文がコードスパンで閉じマーカーを引用しているだけの箇所でコメントが閉じ、本来コメント内の記述が走査対象へ漏れていた（開始マーカー側は既に区別していた非対称の解消）
- 閉じマーカーの探索がフェンスを跨ぐ現挙動は、CommonMark の HTML ブロックと同じ判定として維持することを明示的に選択し、両実装の照合ゲートに fixture を追加して固定した
- テストスイートの一時ディレクトリ確保で、`mktemp -d` が警告を stderr へ出しながら成功する環境でも実体を検査するようにした。以前は警告文がパスへ混入し、以後の処理が原因不明のエラーで落ちて「一時領域を用意できなかった」ことが読み取れなかった
- plugin root 固定契約の検査対象を、root 変数（`FF_DEV_TOOLKIT_ROOT` / `${CLAUDE_PLUGIN_ROOT}`）の出現ではなく同梱 resource への参照から導出するようにした。同梱物を相対パスや散文で参照していた `harness-review` / `create-issue` / `assess-impact` / `out-of-scope-issue` / `pre-commit-check` が契約対象へ入り、5 スキルへ既存と同一の root 固定契約を追加した。sibling スキルの同梱 resource を、別スキル配下の `references/` へ向く相対パスで参照する形も導出できるようにした
- 契約対象外にするスキルは理由付きの明示 allowlist へ登録する形にし、その項目を毎回の検査報告へ出すようにした。検査対象が空振り（母集団 0 件・root 変数 0 件・allowlist による全件除外）した場合と、母集団が絶対下限を下回った場合は fail-closed で失敗する
- Git Workflow が plugin root 経由で起動する `check-merge-freshness.sh` / `update-version-claim.sh` / `check-version-claims.sh` を、Multi-CLI Review Orchestration ガイドの plugin root 固定契約の対象列挙と、同じ fence 内の resource 検証ループへ追加した（列挙だけが増えて検証が追従せず、0 バイト化したスクリプトが guard を通る経路を塞いだ）

### ドキュメント

- `docs-template/04-quality/TESTING.md` の「変異注入の適用確認」節に、変異の復元手順（sed 往復、または変異前にコミットしてから `git checkout`）を追記した。未コミット変更が残る状態での `git checkout --` は対象ファイルの本修正まで巻き戻すため
- `tests/run-all/README.md` の検証ケース表を実装（case 1〜35 + 2b）へ追随させ、fixtures 一覧の乖離を解消した

### セキュリティ

- 週次 public run-all ワークフロー（`weekly-public-run-all.yml`）の外部取得にサプライチェーン検証を追加した。yq バイナリは既存バイナリの有無で分岐せず毎回固定版を取得し、リリース同梱チェックサムの SHA-256 で照合してから実行可能として配置する（不一致時は使用前に止まる）。`actions/checkout` / `actions/setup-node` は可変タグ参照から SHA ピン（+ バージョンコメント）へ変更した。SHA の更新は開発元（SSOT）側の Dependabot が担い、公開同期で本ワークフローへ届く

## [0.79.1] - 2026-09-02

### 修正

- ACE の refine 不変条件ゲートで、Changelog の `- Compacted:` 行だけ ID どうしの区切りが無検証だった問題を修正した。`ACE-1-1 / ACE-2-1` や `ACE-1-1。ACE-2-1` のように `,` / `、` 以外で並べた行は、`- Archived:` / `- Promoted:` と同じく違反として報告する。注記の直後に区切りを置かない `ACE-1-1（18 → 12 行）ACE-2-1` と、閉じ括弧が余る `ACE-1-1）ACE-2-1` は、これまで括弧を詰めた結果 `ACE-1-1ACE-2-1` という実在しない ID を 1 件拾い、実在する 2 件を未検証のまま通していたが、これらも違反として報告する。
- `- Compacted:` に固有の書式は引き続き受理する（前置きの散文、ID ごとの括弧注記、ID 列の後ろに続く補足散文）。ただし前置きにも補足にも ID を**裸で**書けなくなった（列挙の続きと区別できないため。ID に触れるときは括弧の中へ置く）。違反メッセージも、括弧の閉じ忘れだけでなく区切りと裸の ID を原因として名指しするようになった。

## [0.79.0] - 2026-09-02

### 追加

- ACE エントリの抽象度レポート `ace-abstraction-report.ts` を追加した。エントリ本文に残る固有名（Issue / PR 参照・ファイルパス・コードスパン識別子）をスコア化して「抽象度の下限を下回る候補」を挙げ、抽象度を 1 段上げれば同一のアクションへ畳める統合候補の組をカテゴリ横断で提示する。組は極大クリークとして列挙するので、閾値を満たした候補対はすべていずれかの組に含まれる。読み取り専用の dry-run で書き換えオプションを持たず、候補が何件出ても終了コードは 0（非 0 になるのは入力そのものが測れないとき — パス不備・ACE エントリ 0 件・閉じていないコードフェンス・読み込み失敗）。`--json` で機械可読出力も出せる
- ACE Playbook テンプレートへ「追記の抽象度の下限」の運用ルールと「抽象度の下限と棄却基準」の節を追加した。判定は「適用条件が固有名なしで書けるか」で、過度な抽象化は「上位主張から元エントリのアクションが再導出できるか」で棄却する（固有名がアクションの本体である 5 類型を列挙）
- `/ace-curate` の新規性バーへ抽象度の下限のチェック項目を追加し、`/ace-refine` の手順へ抽象度レポートの実行（手順 1b）と、統合手順が候補組を入力に取る運用を追加した。抽象度統合で残す側の本文を上位主張へ書き換えるときは、書き換える前に残す側の原文もアーカイブへ保全し、索引テーブルのタイトルも同時に更新する手順を明記した
- `/retrospective` の観測台帳に `mitigated`（対策済み）という終端状態を追加した。昇格閾値へ到達しても対策が別の場所（Issue・スキル・文書）に定義済みで起票を見送ったエントリをこの状態にすると、以後の再発では観測の記録だけを続け、昇格提案は再演されない
- `mitigated` のエントリは `Issue` 列へ対策の所在を接頭辞付きの書式で書き、参照先の対策が失われた場合と、対策を適用したのに再発した場合には `active` へ戻して昇格閾値の判定対象へ復帰させる
- 観測台帳テンプレートの `Status` 値域の記述を、新しい終端状態に合わせて更新した

### 変更

- `/retrospective` の観測台帳を作業中リポジトリごとの `docs/08-knowledge/OBSERVATIONS.md` へ分散した。台帳が無ければ振り返り時に `docs-template/08-knowledge/OBSERVATIONS.md`（新設）から自動作成し、閾値到達時の起票先は改善対象で分岐する（ツール群の改善は到達可能な開発元、プロジェクト固有の改善はそのリポジトリ自身）。導入先から `[observation]` 接頭辞の Issue で観測を 1 件ずつ受け渡す経路は廃止し、残存分は開発元での実行時に一度だけ台帳へ取り込む

### 修正

- ACE の refine 不変条件ゲートで、Changelog の `- Archived:` / `- Promoted:` 行の ID 列が句点や括弧書きの後ろで別の区切りに続く場合（`ACE-1-1。ACE-2-1`、`ACE-1-1（注記） / ACE-2-1`）に、先頭の ID だけを採用して後続 ID を黙って検証対象から外していた問題を修正した。これらの行は「ID 列が途中で切れている」違反として報告する。括弧の閉じ忘れで後続 ID が落ちる行も同様に違反にする。
- `/ace-curate` のコミット手順に、commitlint の type 許容リスト確認と、default branch が保護されたリポジトリでの PR 経路への分岐を追加しました。従来は `knowledge:` プレフィックスの commitlint 拒否と、保護ブランチへの直 push 拒否（`Changes must be made through a pull request`）が毎回 1 回ずつ起きていました（報告: https://github.com/feel-flow/ff-dev-toolkit/issues/67 ）。commitlint も保護も無いリポジトリでは、従来どおり `knowledge:` プレフィックス単独コミットの直 push がそのまま通ります

## [0.78.0] - 2026-09-02

### 追加

- 週次フル run-all の健全性判定スクリプトの挙動を固定するテスト suite `tests/weekly-health-contract/` を追加した。モックした GitHub CLI で、cron の生存確認と成功実績の判定が別々の出力行に分かれること、既定ブランチ上で完了した手動実行 run が成功実績として受理されること、success 以外の完了 run は採用されたうえで不合格として扱われ古い成功へ遡らないこと、既定ブランチ以外の run と鮮度上限を超えた run が成功実績にならないこと、API 不達や壊れた応答が「健全」へ倒れず判定不能として扱われること、判定を緩める CLI オプションや環境変数が存在しないことを実測する

### 変更

- 同期スクリプトの worktree target ガードを検証する回帰テストに、「ガードが中断した実行は target を一切書き換えない」ことを見るアサーションを追加した。sentinel ファイルの内容ハッシュ・target にしか無いファイルの存続・同期元 SHA 記録・target 配下（`.git` を除く）のファイル一覧とハッシュを実行前後で突き合わせる。書き込みを伴う本実行で上書き・削除・記録破壊を検出し、`--dry-run` では同じ契約をガードの中断が成立した回にかぎって確認する。ガードがミラー処理や記録削除より後ろへ移動する退行を、終了コードと `.git` の存続だけに頼らず検出できるようにした

### 修正

- README「収録内容」の Skills 見出しに書かれた件数が実際の収録スキル数より少ないままだったのを修正しました
- 収録スキル数の整合検査に、README の Skills 見出しの数字を実スキル数と照合する検査を追加しました。見出しの書式が変わって数字を一意に取り出せない場合も検査は赤になります

### ドキュメント

- Git Workflow 手順書のステップ1「Issue作成」の起票参考例を、`/create-issue` スキルと同じ body-file + 単純コマンド分割方式（本文を一時ファイルへ書く、`gh label list --limit 200` の単独実行で実在照合、`gh issue create --label ... --body-file ...` の単独実行）へ差し替えた。旧 1 ブロック方式（`label_args` 配列・bash 3.2 の空配列展開・fail-soft 分岐）は worktree 隔離セッションの複合コマンド拒否ガードに当たるため撤去し、ラベル「不在」と「照会失敗」の書き分け規則は説明に維持した。`tests/docs-gates` が照会と起票が別フェンスにあること・`--body-file` とラベルのプレースホルダ・旧方式の指紋の不在を固定する
- Git Workflow 手順書のステップ4「自動テストの実行」に、claim を要求される文書を触った回の claim 照合を短い検証として明記した。`.version-claims/` を導入したプロジェクトでは、default branch を fetch して祖先検査を通したうえで、frontmatter version を持つ文書の新規追加・その version の変更・PLAYBOOK / PATTERNS の版不変更新について 同梱の `update-version-claim.sh` で claim を再生成し、`docs/` 配下の変更と claim をまとめて stage して 同梱の `check-version-claims.sh` で確認してから、同じ commit へ含める。helper は fetch しないため、この前段を飛ばすと stale base の claim が byte 不一致で弾かれる。非 0 は exit 1（claim の不足・stale・orphan、対象 path の未 stage / 未追跡）と exit 2（default branch を解決・取得できない検査不能）に分かれる。`.version-claims/` を導入していないプロジェクトでは validator が「未導入」として skip するので、この手順自体を省く
- Git Workflow 手順書へ「Epic の一括対応（バッチ分割・worktree 並列・直列マージ）」節を追加した。対象ファイル集合が互いに素になるようバッチを組む、実装は worktree 隔離のサブエージェントで並列・レビューとマージは親が直列、Issue 本文の順序制約をバッチ境界に採用する、changelog は断片方式にする、の 4 点と、並列マージ後の rebase で必要になる version claim 再生成の位置を規定した。契約文は `tests/docs-gates` が固定する

## [0.77.0] - 2026-09-02

### 変更

- 認証切れ・残高切れで失敗した CLI の残タスクを、同じ実行内でスキップするようにした。これらは CLI 単位の状態に由来する失敗なので、残りのタスクもプロンプト構築とタイムアウト待ちを払ったうえで確実に同じ失敗を繰り返していた
- スキップしたタスクは実行ログと統合レポートで理由とともに名指しされ、「失敗」ではなく「未実行」として扱われる。次回の再開実行では通常どおり実行対象になる。切り分けられない失敗ではスキップせず、従来どおり全タスクを実行する
- コードレビュー観点の報告閾値に「テスト有効性」のカテゴリ例外を追加した。テストが対象の機構を通らない・別経路で条件を満たす・片方向しか固定していない、という 3 形の指摘は信頼度 50 以上で報告する。全ゲートが緑のまま無効なテストが merge される経路を閉じるためで、閾値全体は下げないためノイズは増えない

### 修正

- マルチ CLI レビューで CLI が起動できなかった失敗（`Argument list too long` / E2BIG）を、認証切れ・残高切れと同じ形で切り分けて報告するようにした。従来は終了コードだけが出るため、起動前に落ちた実行に対して制限時間の延長という的外れな次の一手へ誘導していた
- レビュー対象の diff が OS の引数リスト上限（`getconf ARG_MAX`）を超える規模でも 4 つの CLI アダプタがすべて完走することを、実寸の上限を跨ぐ回帰テストで固定した

## [0.76.0] - 2026-09-01

### 追加

- multi-CLI 実行でタスクが失敗したとき、CLI の stderr から「資格情報が拒否された」「クレジット・利用残高が尽きた」を切り分けて理由と次の一手を出すようにした。前者はその CLI の再ログインコマンド、後者は再実行しても同じ結果になる旨と代替 CLI の再実行コマンドを案内する。これまではどちらも「時間を足しても直らない失敗」の 1 行に丸められ、再ログインで復帰できるのか別 CLI へ切り替えるべきかが読めなかった
- 切り分けの判定材料は成果物に保全済みの CLI stderr だけで、追加のプロセス・ネットワーク・課金は発生しない。判定できない失敗はこれまでどおりの案内に落ちる

### 修正

- multi-CLI implement の staging クリアが、出力ディレクトリの内側を指す symlink をたどって別 CLI・別観点の生成物を削除しうる問題を修正した。symlink はもう追わず、パス自体がリンクならリンクだけを外して続行し、途中のコンポーネントがリンクなら理由を名指しして中断する（退避先ディレクトリの掃除と同じ方針に揃えた）
- レビューの pair モードで、副レビュワーが居ない既定構成のときに総合観点が誰にも割り当てられない事実を実行ログで名指しするようにした。これまではプランの件数が 1 つ少なくなるだけで理由が残らなかった
- mode の値を pair / distributed / cross-model の範囲で検証し、範囲外の値はコマンドライン・設定ファイルのどちらから来た場合も出所を添えて拒否するようにした。これまでは打ち間違いが分散モードとして黙って実行され、プラン表示には誤った値がそのまま出ていた
- 副レビュワーが立てられず単一レビュワーで走った事実を統合レポートの Reviewers 行として残すようにした。これまでは実行ログにしか出ず、レポートだけを後から読むとクロスモデルで検証済みと誤読できた
- 除外指定した観点に対して「主レビュワーへ回した」と宣言してから捨てる矛盾した出力を修正した

## [0.75.0] - 2026-09-01

### 追加

- review 観点に acceptance-criteria（受け入れ条件照合）を追加（8 → 9 観点）。PR が閉じる Issue の受け入れ条件を GWT と DoD の別基準として個別に照合し（closingIssuesReferences が複数 Issue を返す場合は全件を列挙して Issue 番号付きで個別に判定・報告）、GWT の全称条件（「〜が残っていない」等）は DoD の具体例列挙の充足では代替できないものとして走査コマンドとその出力を根拠に要求、根拠を示せない項目は「未達」または「根拠不足」、走査不能な項目は「未検証」として報告する（証拠なしで達成と判定しない）。AC の取得は呼び出し側がレビュー context へ事前投入した記載を第一ソースとし、無ければ gh で Issue 本文を取得、gh を実行できない・非 0 終了・空またはエラー応答の場合はレビュー context と diff 内の AC 記載への fallback に切り替えて Issue 本文を取得できなかった旨と理由を明記する（未実行コマンドの出力捏造は禁止。Issue 本文との確実な照合はマージ直前の close-issue ゲートが担う役割分担も観点内に明記）。AC を 1 件も取得できない場合も件数行を含む Output Template を維持する。既定レビューセットに含め（pair モードの主はディスク走査で自動的に担当、distributed モードの所有は codex-cli — 実装主体と別モデルで AC を照合するクロスモデル配置）、非ブロック名簿には載せないため Critical の AC 未達はマージをブロックする。review-severity-scope suite が名簿 9 観点への更新とともに上記の各文言を回帰ゲートとして固定する
- Issue 単位の工数 KPI 計測基盤を追加した。起票時に `/create-issue` が Issue 本文へ機械可読な `ff-effort` ブロック（人間予定 / AI 予定 / 根拠）を埋め、マージ直前に `/close-issue` が AI 実績を観測事実つきで書き戻して完了報告コメントへ工数実績を出す。集計は新設の `scripts/effort-report.sh` が Issue 本文から行い、圧縮率（人間予定合計 ÷ AI 実績合計）と乖離率（件ごとの中央値・p90）を別々の集計方法で出す。データは Issue 本文が SSOT で台帳ファイルを持たない。予実データを ACE へ流すと 1 エントリ 15 行・カテゴリ件数の機械ゲートに対して出口の archive が構造的に枯れているため数十 PR で破綻するので、データ（Issue）/ パターン（観測台帳）/ 知見（ACE の新カテゴリ `estimation`）の 3 層へ分け、各層に読み取り経路を対で用意した。乖離は過小・当たり・過大の 3 帯すべてに記録先を持たせている（過小だけを記録すると補正がバッファを積む方向へ一方向に偏り、今度は系統的な過大見積もりになるため）。`/close-issue` の本文更新は「チェックボックスのみ」から「チェックボックス + `ff-effort` ブロック」へ条件を緩めたが、緩めた述語は散文ではなく新設の `scripts/check-issue-body-diff.sh` が機械判定する（マーカー行の【間】だけを許可し、マーカー行自体の変更・削除は拒否する）。`estimation` カテゴリには固有名の禁止・技術非依存の適用条件・件数上限 20 件の抽象度契約を最初から与え、契約ゲート `tests/effort-contract/` で機械検査する。クロスモデルレビュー（Codex + Toolkit 4 観点）で、安全ゲートの逆順マーカー素通り・圧縮率の分母汚染・重複キーの last-wins・検査自身の grep エラー fail-open など実在する欠陥 16 件を検出して修正した（うち 3 件は実測で再現を確認）。契約ゲートは 86 検査、変異テストは 14 種すべてで赤 → 復元で緑を実測している。なお開発途中のコミットで型タグ化を「実在の穴の修正」と記述したが、これは誤りで hardening が正しい位置づけである（同 PR 内で撤回済み）
- multi-review スキルの結果分析サブエージェントへ渡す read-only 委譲プロンプト雛形に、許可の下限を 1 行明記した。作業ツリー・リポジトリのファイルを読み書きしない範囲であれば、システムツールの挙動確認（printf をパイプで awk に渡す、grep --version を実行するといった stdin から stdout への probe）は実行してよく、禁止列挙のビルド・テスト実行には該当しないことを明文化した。従来は禁止列挙のみで、repo に一切触れないツール挙動確認が許可か禁止か読み取れず、レビュアーが立ち止まって検証力が落ちる実測があった
- multi-agent orchestrator の stale 結果対策を implement の staging 階層へ横展開した。前回実行が staging（各 CLI ディレクトリ配下の files/ 以下）へ残した生成物を、ファイルには一切触れずに実行ログ（stderr）と統合レポートの「Not part of this run」節が件数つきで名指しする。名指しの対象は、implement 実行では今回のプランに入らなかったタスクの staging、review / explore 実行では非空の staging すべて（これらの task type は staging を掃除も生成もしないため、観点名がプランに載っていても中身は前回の残骸でしかない）。files/ 直下の生ファイルや非ディレクトリ実体も対象になり、直下に結果ファイルを持つプラン外 CLI ディレクトリでも files/ の残骸は独立に報告される。symlink は files/ 自体・その配下とも追わずにリンクとして名指しし、走査に失敗した staging は 0 件とも「N 件ある」とも言い切らず「走査できなかった」として原因ごと実行ログへ残す（走査失敗が実行本体を落とすことはない）。あわせて、退避（previous/ への移動）が review 以外の task type でも働くことを implement の実走 fixture で固定した
- multi-agent orchestrator のリビジョンガード（実行中にリポジトリが動いたら結果を破棄する検査）に、作業ツリー変化判定からのパス除外を追加した。環境変数 FF_MULTI_AGENT_IGNORE_PATHS（コロン区切り、git pathspec の glob magic として解釈）で常駐ツールが書き続けるパスを判定から外せる。superpowers スキルが作る .superpowers/ は既定で除外され、既定除外が効いた場合は実行ログに 1 行出る。除外が効くのは作業ツリーの判定だけで、HEAD やブランチの変化検出には影響しない。空パターンや前後に空白の付いたパターンは CLI を 1 つも起動する前に中断し（fail-closed）、除外に一致した変化は件数と一覧を実行ログへ出す。1 件も一致しない場合もその旨を出す
- code-review 観点の分析プロセスへ検証ゲート実行の手順を追加: 差分に含まれるファイル種別に対応するプロジェクト検証コマンド（pnpm validate:docs 等）が存在する場合は実行し、その結果（コマンド名と exit code）を根拠とする（目視判定で代替しない）。コマンドは package.json の scripts（無ければ Makefile / justfile のターゲットや tests 配下の verify スクリプト等）から validate / check / verify を含むものを列挙して差分パスに関係するものを選ぶ。レビュー agent は read-only 起動があり得るため、対象は読み取りと検証コマンドの実行に限り、書き込みを伴うコマンド（format / --write / migration 適用）と副作用が読めないコマンドは実行対象外。tool allowlist / サンドボックスで実行できない起動では未実行の旨（拒否されたコマンド名）を明記して当該指摘は目視根拠として Suggestion 止まりとし、実行していないコマンドの exit code を書かない。非 0 の exit code はまず環境起因（サンドボックス拒否・依存未導入）でないか切り分け、切り分けられなければ検証失敗として報告しない。実行結果・未実行理由の記録先として Output Template に Verification 節を追加し、review-severity-scope suite に手順と実行不能分岐の針を追加
- 長時間・大規模タスクをブランチ上で作業するエージェントへ委譲するときの契約「長時間タスクの委譲契約（こまめコミット）」を Multi-CLI Agent Orchestration 文書に正本として明文化した。内容は 3 点 — 委譲プロンプトへ「論理的なまとまりごとに commit + push」を明記して 1 つの巨大 commit を目指させない、大きいタスクは後段が前段の決定に依存する順でフェーズ分割する、ストール再開時はまずブランチのコミット有無を確認してゼロなら空ブランチを削除しクリーンに再開する。multi-implement スキルは正本への参照だけを持つ。背景は、15 ファイル規模の委譲エージェントが 600 秒ストールしブランチがコミットゼロで成果全損した実測
- 上記契約の文言消失を回帰として検出する静的テスト long-task-commit-contract を追加した。正本の契約節を節スコープで切り出して 3 項目と正本宣言を固定し、multi-implement 側の参照リンクの実在も検査する
- レビュー用サブエージェントの起動手順（Git Workflow ステップ5 と multi-review スキル）に、ホストの Agent 呼び出しが worktree 隔離を提供する場合は isolation: "worktree" を既定として起動する規定を追加した。隔離したレビュアーには親側の作業ツリー凍結が適用されず、レビュー並走中も実装を継続できる。変異注入レビュアーが git checkout -- による復元で未コミット編集を巻き戻す事故も、作業ツリーを共有しないため構造的に防がれる。隔離を提供しないホスト・経路（外部 CLI を同一ツリーで実行する multi-review の経路を含む）では従来どおり全エージェントの終端まで凍結を守る。実行前後のリビジョン検証（検出側の対策）とは別の対策であり矛盾しない
- codex-review.sh シムに recovery モード用のフラグを追加した。--all-perspectives は観点を絞る指定（--reviewers / --exclude-reviewers / CODEX_DEFAULT_REVIEWERS）と排他の明示フラグで、観点フィルタ無しの unfiltered full review として multi-agent.sh へ委譲し、前回レビューの Critical state からの復旧（新しい review series の開始）を案内どおりの 1 コマンドで実行できるようにする。--resume は失敗・timeout したタスクだけを再実行する委譲先フラグをそのまま渡す。未知フラグは従来どおり allowlist 方式で非 0 拒否し、その方針をヘルプとコード内コメントに明記した

### 変更

- レビュー観点テンプレート 8 件（scripts/perspectives/review）の Severity Classification へ配置規則（severity スコープ契約）を明文化: Critical / Important / Warning は今回の変更 diff が導入または悪化させた欠陥・ギャップに限り（[OUT-OF-DIFF] ラベル付き指摘は Execution Boundary のラベル契約に従う例外）、既存コードへの改善提案・カバレッジ拡充案・設計代替案・上流ツールへの提案は Suggestion / Edge Case へ置き（観点が差分外を対象外と宣言する場合は報告しない）、レビュー context の settled-design / accepted-residual に帰着する指摘は現在の diff が再導入・悪化させていない限り Suggestion へ格下げできる（Critical 相当・再発退行は格下げせず、証拠のない resolved 自己申告では抑制しない）。test-analysis は Important Gaps を「変更コードが導入または悪化させたテスト欠落」に限定し、既存コードへの網羅提案・現時点で正しい挙動への回帰テスト不足は Edge Case Gaps を上限とするよう較正。Output Template には Suggestion の受け皿節を全観点へ用意し、test-analysis の Gaps 見出しにスコープ注記を付した。消費側の CRITICAL_BLOCK 判定は critical を含む見出しの部分一致・集計行・行頭マーカーのみを読むため互換性影響なし。新設の review-severity-scope suite が 8 ファイル同一の契約ブロックと較正文言を回帰ゲートとして固定する
- レビュー観点テンプレート 8 件（scripts/perspectives/review）の配置規則（severity スコープ契約）へ規約違反指摘の較正を追加: ファイルサイズ・行数・命名などの規約違反を Warning 以上の重大度で指摘できるのは、対象 repo 内の明文規約（CLAUDE.md / docs / lint 設定等）を出典パス付きで引用できる場合のみ。規約が実在する場合は出典パスを添えて観点固有の重大度分類に従ってよい。出典を示せない一般論・自作の閾値は Suggestion 止まりとし、「明示された」「ハードリミット」等の規約の実在を断定する表現を禁止する。実在しない規約を根拠にした偽 Critical 停止・Important ノイズの再発防止で、review-severity-scope suite が 8 ファイル同一の契約文を回帰ゲートとして固定する
- codex-review.sh シムのサイドカー読み取りを read_sidecar_first_line() へ一本化し、サイドカーのパス式の再計算も 1 箇所へ寄せた。環境変数がサイドカーを覆い隠している警告に「記録値はマシン固有。git 管理下なら .gitignore へ」の案内 1 行を追加。覆い隠し判定は「使えるオーケストレータを指しているか」までで据え置き（版の同一性まで見ると開発 clone を指すサイドカーで常時鳴るため）
- テストの重複整理: sweep-orphan-transcripts のサマリーラベル読み取りをヘルパー 2 関数へ、prefix を持たない env 分離名簿（DIFF_FILE ほか 3 変数）を tests/lib/adapter-env-isolation.sh の unset_prompt_env_vars() へ、それぞれ一元化。adapter-prompt-guard の mktemp degraded skip メッセージへ、未回収の一時ディレクトリを手動確認する案内を追加
- code-review 観点のファイルサイズ閾値を固定値からプロジェクト SSOT 優先の解決順に変更: (1) プロジェクト SSOT（CLAUDE.md / AGENTS.md / docs/MASTER.md 等）に閾値定義があればそれを使い、段階定義がある場合は段階と重大度の対応（例: 推奨 = Suggestion、必須 = Important）もプロジェクト側に従う、(2) 定義が無ければ既定の閾値（推奨上限 500 行、既定上限 800 行）を使う、(3) どちらを採用したか（出典パス / 既定値）をレビュー結果に明記する（記録先として Output Template に Verification 節を追加）。SSOT 不在時の既定値経路は出典なき規約違反指摘の較正に従い Suggestion 上限になる — 受け入れ条件の「従来どおり既定値」は閾値の値の話で、重大度側は較正に従う意図的変更。review-severity-scope suite に解決順と Suggestion 上限の針を追加
- multi-review のアダプタ側受理ゲート（adapter-common.sh の review_body_present）と統合レポートの Critical 検出（multi-agent.sh の CRITICAL_BLOCK / CRITICAL_NONBLOCK 判定）が、共有重大度行パーサー（adapter-common.sh の _ff_severity_scan）の**同一の行分類**（CommonMark 準拠のコードフェンス追跡・重大度行文法・数値 0 とゼロ語 5 種のゼロ件文法・参照語 veto）を参照するようになった。従来は両者が独立実装で、片側へ語彙・境界を足すたびに fail-open / 偽 BLOCK の両方向の非対称が再発していた。マーカーの出力形式と integrated-report の構造は不変で、変わるのは検出の**入力文法**のみ。新設の severity-parser-intersection suite が同じ入力表を両側へ流して受理と検出の対応を行単位で固定する
- 検出の入力文法一本化で挙動が変わるケース（従来 fail-open だった形が CRITICAL を検出するようになる側）: 受理ゲートが認める `*` / `+` bullet・行頭 `**Critical**:` 強調・先頭空白付き・件数なし散文のラベル付き Critical 指摘行と、critical 見出しのサブ見出し配下の bullet を、集約側も Critical の実所見として検出する（従来は `-` bullet + 数値 1 以上の集計行・行頭 CRITICAL: マーカー・見出し直下の bullet しか見ておらず素通りしていた）。逆に偽 BLOCK 側の解消として、bullet 付きゼロ語の明示ゼロ行（`- Critical: none` 等）と参照語 veto 行（`- Critical: 詳細は前のターンです` 等）は実所見に数えず、集約側のフェンス追跡も単純トグルから CommonMark 準拠（種別・長さ・インデント・info string 検証）になって閉じた引用の誤判定が減る。受理側は見出しスコープをレベル追跡へ統一し、重大度見出し配下のサブ見出しを跨いだ指摘 bullet も本文として受理する。bullet 無しの行頭 CRITICAL: マーカーの検出は従来どおり維持（受理と検出は別契約のまま）
- 一本化に伴う検出側の実測差はほかに 3 件: 全角コロン（`Critical： 1` 等）の件数・指摘行を検出するようになった（従来の集約側は ASCII コロンのみ）。複数形・修飾つきラベル（`Criticals` / `Critical Issues` / `Critical Vulnerabilities` / `Critical Gaps`、`**` 強調込み）を受理側と同じ語彙で検出するようになった。インデント 4 以上のフェンス様の行はフェンスを開閉しなくなった（CommonMark の indented code 扱い — 従来の集約側は開閉していた）。あわせて CommonMark 較正として、ATX 見出しの字下げをスペース 0〜3 個に限定（indented code 内のテンプレート引用が Critical スコープを開かない）、タブ字下げのフェンス様の行と info string に backtick を含む backtick フェンス行を開始と認めない（実 Critical を引用マスクで隠す fail-open の解消）。判定の終了コードも整理し、未閉フェンス（判定不能・安全側）と判定器自身の実行失敗を別の値で区別、開けない result file を「Critical なし」に倒さず判定不能（安全側）として扱う

### 修正

- setup-multi-agent.sh の install_review_wrappers が、記録する前に multi-agent.sh を usable かまで検証するようになった（0 バイト・読み取り不能・コメントに契約語を含むだけの無関係スクリプトはサイドカーへ記録せず非 0 で落ちる。判定はシム側 usable_orchestrator の語彙に観点フラグの印を加えた上位集合）。シムが同一バイトでスキップされる再実行でもサイドカーは常に検証済みの値で書き直されるため、Temp 清掃などで参照先が消えた stale サイドカーが「最新です」の報告のまま残る形が解消される。配置失敗は main の最終終了コードへも伝播し、「セットアップ完了」のまま rc=0 で終わらない
- setup を一時領域（Temp）配下の toolkit 作業コピーから実行した場合、揮発パスをサイドカーへ記録する前に警告を出すようになった。記録は行うが、Temp 清掃で参照先が消えて codex-review.sh が解決不能になる旨と、正規インストールからの setup 再実行を案内する。実測インシデント（サイドカーが Temp 配下を指したまま清掃され、レビューが解決不能になった）の再発防止。TMPDIR が「/」や末尾スラッシュのみの値でも恒久パスを揮発と誤判定しない
- レビューラッパー（シム）の配置比較を行末正規化して行い、配置時は LF へ正規化して書くようになった。Windows の plugin cache が CRLF テンプレートを持つ環境で、内容が同一の LF 配置済みシムが毎回「変更あり」と判定されて tracked ファイルが CRLF で上書きされ、.bak が実行のたびに増える問題を解消。逆に CRLF で配置済みの壊れたシム（bash が pipefail 指定で落ちる形）は内容同一でも LF へ書き直して自己修復する（.bak は作らない）。正規化は行末の CR だけを対象にし（本文中の CR はデータとして保持）、正規化・比較の前提（テンプレートと既存シムの可読性・正規化の成否）を確認できない場合は「最新です」に倒れず非 0 で落ちる。シム側の版一致検査（verify_toolkit_identity）も同じ行末正規化で行い、CRLF cache と LF 配置済みシムという正規の構成を版不一致として拒否しない
- multi-agent.sh の pair モード（review の既定）で `--strategy minimize_cost` が黙って無視されなくなった。minimize_cost の振替（premium 観点を最安 tier の CLI へ移す）は分散プラン専用で、pair のレビュワーは設定済みの主・副で固定のため適用されない。従来は指定しても何も起きず通知も無かったが、プラン構築時（dry-run でも実行でも）に適用されない旨を値の出所（フラグ / 設定ファイルのキー）付きで stderr へ通知し、コストを下げる代替手段（--set-reviewers で安い CLI を選ぶ / --mode distributed を使う）を案内する。プラン自体は変更しない（主の振替も分散プランへの降格もせず、--strategy 無しの既定実行の出力も従来のまま）
- 併せて strategy の値を balanced / minimize_cost / maximize_quality の whitelist で検証し、未知の値（typo 等）はフラグ・設定ファイルどちらの経路でも dry-run を含め非 0 で拒否するようになった。従来は未知の値が balanced と同じ「何もしない」実行へ黙って落ち、minimize_cost の typo は振替も通知も無い無音になっていた。エラーは値の出所と有効値の一覧を併記する
- multi-agent orchestrator の clear_planned_outputs が、前回結果ファイルを削除する前に CLI 名ディレクトリの解決後の物理パスを検査し、削除も検査済みの物理パスに対して行うようになった。出力ディレクトリ配下の CLI ディレクトリが別の場所を指す symlink の場合、リンクの先にある同名ファイルには触れず、タスクを 1 つも起動せずに fail-loud で中断する
- codex-review.sh シムの「FF_DEV_TOOLKIT_ROOT がサイドカーを覆い隠している」警告判定が、末尾に改行の無いサイドカーの有効値を空へ潰して誤警告していたのを修正した。read が末尾改行なしの入力で値を代入したうえで非 0 を返す挙動を、読み取り失敗と同一視して値を捨てていたため、解決経路では使えると判定される同じファイルが警告判定でだけ使えない扱いになっていた。空ファイル・読み取り不能なサイドカーでは従来どおり警告する
- 自動振り返りの実行契約が、非対話の単発実行（codex exec 相当）にも UserPromptSubmit で注入され、クロスモデルレビュー等のツール的起動の stdout をスキル本文と「振り返り: 改善候補なし」が占有していた問題を修正。Codex の hook 入力は model フィールドを常に含み、codex exec は headless で承認を尋ねられないため permission_mode が bypassPermissions に固定されることを利用し、この組み合わせを構造化 JSON として照合したときだけ事前注入をスキップする。判別できない入力（Claude Code の入力は model を含まない）・Node.js 不在・JSON 不正はすべて従来どおり注入する側に倒す fail-open で、対話セッションの振り返りは変わらない
- grok アダプタのネットワーク境界を実測で確定（2026-09-01 / grok 0.2.118 / macOS）: workspace プロファイルは宣言どおり外部ネットワーク開放、read-only は restrict_network true を記録しながら外部 HTTPS が通る（宣言と実効の乖離）。grok に遮断設定が無いため、アダプタは dispatch のたびに開放の旨を stderr へ提示し、黙って開放のまま走らせない。測定方法と結果は adapter-sandbox-contract の README に再測可能な形で記録

### ドキュメント

- multi-review スキルに、toolkit 自身（orchestrator・アダプタ・観点テンプレート・集約）を変更する PR のセルフレビューの制約を明記した。レビュー基盤はスキルの読み込み元で解決された実体で走るため、通常運用のインストール済み実体から読み込んだ場合、その PR によるレビュー基盤の変更はレビュー実行経路では検証されない。作業ツリー実装へ切り替えるオプトは、plugin root 固定契約の「別実体への切替を行わない」との衝突と、レビュー基盤が未レビューのコードで走る自己参照を理由に実装しない設計判断を採った。担保は「変更対象に対応するテスト suite を PR の作業ツリーで実走する」を必須手順とし、suite 全体の green を任意の変更の包括保証としては扱わない。この文言と切替オプト不在は新設の回帰 suite が固定する

## [0.74.0] - 2026-09-01

### 追加

- ACE エントリ形式ゲート（check-entry-format）に、live 配下（索引 PLAYBOOK と playbook 直下）の HTML アンカー（a 要素の id 属性）を検査する 2 つの規則を追加した。同じアンカー ID が live 内の複数箇所にある場合と、エントリ見出しの直前アンカーの ID が見出しの ID と食い違う場合を、ファイル名と行番号つきで名指しして非ゼロ終了する
- アンカーはエントリ ID をキーにした参照網（索引テーブルのリンク先・旧形式 allowlist・再利用カウンタ）の着地点であり、重複すると索引の 1 行が一方にしか飛ばず、食い違うとリンクがファイル先頭へ落ちる。従来の一意性検査は archive 配下かつ同一ファイル内に限られており、同じ ID を複数のカテゴリファイルへ重複追記した状態は検査を素通りしていた
- アンカーの存在そのものは要求しない。旧テーブル形式のエントリを読み取り互換として残す建て付けと矛盾させないため、検査対象はアンカーを持つエントリに限る。archive 配下は原文を逐語保全する場所なので従来どおり対象外
- 期待値はエントリ ID を小文字化したもので、大文字のままのアンカーも不一致として扱う。URL フラグメントの照合は大文字小文字を区別するため、実際にリンクが着地しない
- spec-driven スキルの Step 1 に、着手前の ACE Playbook 索引検索を tier 判定の直後の手順として追加した。検索結果（ヒットしたエントリ ID / 0 件 / Playbook なし）をゲート進行表のタスクサマリーへ必ず記録するため、検索を実施していない状態と区別できる
- Playbook を持たないリポジトリでも標準手順を止めず、その旨を記録して続行する扱いを明文化した。手順の正本は git-workflow の「着手前の Playbook 参照（ACE Reuse）」側に置き、スキルは起動点として参照するだけとした
- ACE エントリ形式ゲート（check-entry-format）に allowlist 初期化モード `--init-allowlist` を追加した。旧テーブル形式のエントリを抱えた既存プロジェクトへ形式ゲートを導入するとき、形式ゲートと同一の走査範囲（索引 PLAYBOOK と playbook 直下）で旧形式 ID を数え、その集合だけを legacy-format-allowlist.txt へ記録する。これまでは allowlist が無いために既存エントリが全件拒否され、ID 抽出と allowlist 作成を手作業で行う必要があった
- 初期化は fail-closed に寄せてある。旧形式が 0 件ならファイルを作らず（不在は strict の既定）、既存 allowlist は上書きも和集合による追加もしない。ID 集合が一致すれば書き込まず成功（再実行の差分はゼロ）、一致しなければ差分を表示して非ゼロ終了する。初期化後に足した旧形式の新規追記は allowlist へ自動追加されず、形式ゲートが従来どおり拒否する
- 未閉コードフェンス、およびエントリ見出しとして認識されない `### ACE-` 行があるときは、旧形式 ID の集合がずれるため何も書き込まずに停止する
- 既存プロジェクトと新規プロジェクトの扱いを ace-setup の手順（Step 3-b）と ace スクリプト README に記載した

### 変更

- ace-curate スキル 4-f の冒頭に、プロジェクトの ACE 運用文書が検証コマンドを定めている場合はそれを優先する導線を追加した（validator を統合・改名した導入先で、既定コマンドの失敗と実在スクリプト探索の回り道が毎回発生していた実測への対応。手順 5 のマージ方針が既に持つ「プロジェクト文書優先・無ければ既定」と同じ型）

### 修正

- ACE refine 結果の不変条件ゲート（check-refine-invariants）が、整理操作の走査を Playbook の Changelog 節（その見出しから次のレベル 2 見出しの直前まで）に限定するようになった。エントリ本文が refine 運用を解説して同じ形の箇条書きを書いても、操作として採用しない
- Promoted 行は Archived 行と同じく、コロン直後から続く ID 列だけを読む。「なし（ACE-… は収載済み）」のような理由の散文に現れた ID を昇格済みと解釈しなくなった。区切りがカンマでも読点でもない列挙は、後半が黙って無検証になるのを避けるため違反として報告する
- Compacted 行は括弧書きの注記の外だけを ID 列として読む。前置きの散文や ID ごとの行数注記を伴う既存の記法は、これまでどおり全件を拾う
- 同一の Merged 行が重複して記録されていても 1 操作として数える。統合先カウンターの合算下限が、重複した行数の分だけ過大に要求されることがなくなった
- sync-playbook-frontmatter.ts の Changelog 走査が frontmatter を除いた本文に対して、コードフェンスと HTML コメントを空白化してから行われるようになった（frontmatter 内 YAML コメントやフェンス・コメント内の書き方例示を本物の節・版と誤認する穴の解消）
- 管理フィールド（version / updated / changeImpact / ace_entry_count）の行内コメントを fail-loud で拒否するようになった（値が壊れて読まれ、書き込み時にコメントが黙って落ちるため）。ace-cycle.md（配布テンプレート）の frontmatter 雛形も行内コメントを独立行へ移した
- トップレベル判定がクォートキーを扱わない字句照合である旨と非対応の判断理由をコード内に記録した
- ace-curate スキルの直 push 手順に「コミット先ブランチの実測ガード」を追加した。detached HEAD のまま push すると Everything up-to-date で成功に見えたまま知見が届かない実測への対応で、branch を git symbolic-ref で実測して detached なら HEAD:branch 形式へ切替え、push 出力に「矢印 branch 名」が含まれることを照合し、無ければ失敗として停止する
- 直 push 後に CI の結果を確認する手順を追加した（直 push は PR 画面に出ず、赤くなっても誰も気づけないため。CI が無いリポジトリでは一覧が空で返りそのまま進める。赤の場合は revert ではなく前進で直す）。ace-curate 契約 suite に上記 3 点の針を追加
- ACE refine 候補レポート（ace-refine-report）が、アーカイブ済みエントリの Merged into 注記が指す統合先 ID を Archive 候補の本体一覧から外し、除外理由と統合元 ID を添えた別枠として出力するようになった。統合先を live から外すと refine 結果の不変条件ゲート（check-refine-invariants）が違反として拒否するため、候補を承認・適用したあとに巻き戻す手戻りが起きていた
- 除外枠は 0 件でも節ごと出力する。「Archive 候補が無い」状態と「統合先を除外した結果 0 件になった」状態をレポートだけで区別できる
- ace-curate スキル 4-f の検証コマンド分岐条件を「scripts/ace/ ディレクトリの有無」から「当該スクリプトファイルの有無」へ修正した（部分導入プロジェクトで存在しないファイルを叩く偽分岐の解消）。ace-cycle.md（配布テンプレート）のチェックリストと肥大化チェック案内も同じ基準へ揃えた
- sync-playbook-frontmatter.ts の Changelog 探索が、本体に無い場合に分割レイアウトの playbook/CHANGELOG.md を fallback として探索するようになった（エントリ集計は既に分割を合算しており、Changelog だけ本体固定だった非対称の解消）。診断は「どちらにも無い」と「切り出されている」を区別し、分割側で見つけた場合はサマリに出典を表示する

## [0.73.0] - 2026-09-01

### 変更

- 公開同期手順の契約検査 `tests/sync-sha-contract` が固定する順序を変更した。リリース準備の判定を定期実行点ゲートより**前**に置くことを要求し、後ろへ戻る変更を失敗として検出する。判定材料はゲート結果に依存しないため、リリース準備が必要な回でも全件ゲートの実行は同期対象の最終コミット 1 回で足りる

### 修正

- ace-refine スキルの検証ゲート実行例を、scripts/ace/ 未導入プロジェクトでも到達できる分岐形へ修正した。未解決プレースホルダ（path/to/）を排除し、同梱テンプレート経路はすべて scripts/ace-run-ts.sh 経由へ統一（tsx バイナリが無い workspace でも到達可能）。dry-run レポートの未導入向け実行例も同経路へ揃えた
- ace-cycle.md（配布テンプレート）のチェックリスト 2 項目（同期検証・dry-run レポート確認)に、scripts/ace/ 未導入プロジェクト向けの実行分岐を追記した
- ace-refine 検査 suite に到達可能性の針を追加した（プレースホルダ残存・npx 直書き回帰・検証ゲート 5 本の fallback パスと同梱スクリプト実在の照合）

### ドキュメント

- ace-curate スキルの Phase 1 委譲契約に、収集対象の外までリポジトリを辿る探索型 subagent を使わないこと（非探索型が無ければ fallback 収集へ直行）と、応答しない委譲を打ち切った場合は未確認として fallback へ切り替えることを明記した
- ACE スクリプト（scripts/ace/）の実行前提を README に明文化した。tsx などの TypeScript runner 経由が前提で、Node の型ストリップによる直接実行（node --experimental-strip-types 系）は非対応であることと、その理由（拡張子なし相対 import と esbuild 非 bundle transpile 経路の制約）を記載
- sync-playbook-frontmatter.ts の相対 import 指定子 1 箇所（.js 付き）を、他スクリプトと同じ拡張子なしへ統一した（挙動不変）
- workflow-principles.md（配布テンプレート）に、retrospective 起票の承認境界を導入先プロジェクトがローカルで上書きする場合の作法（上書きの事実と範囲をプロジェクト側運用文書へ明記し、テンプレート既定は変更しない）を追記した

## [0.72.0] - 2026-09-01

### 追加

- SessionStart hook `hooks/auto-update-marketplace.sh` を同梱。登録済みマーケットプレイスの更新（引数なしの一括更新）と本プラグイン本体の更新（登録 ID を `claude plugin list` から解決）を async + fail-silent でバックグラウンド自動実行する（1 日 1 回に間引き。CLI 不在・オフラインでもセッション起動を妨げない。無効化は環境変数 `FF_DEV_TOOLKIT_SKIP_AUTO_UPDATE=1`）。サードパーティマーケットプレイスは既定で自動更新されないため、この版へ一度更新すれば以降は各自の autoUpdate 設定に依存せず最新へ追従する。検査スイート auto-update-hook（stub での発行内容・間引き・fail-silent の実測）を同梱

## [0.71.0] - 2026-09-01

### 追加

- バージョン区間の CHANGELOG 要約を出す `scripts/changelog-digest.sh` を同梱。`changelog-digest.sh 0.41.0 0.57.0` のように更新前後の版を渡すと、区間（from 排他・to 包含）の版見出しと bullet 先頭 N 文字（既定 95。`FF_CHANGELOG_DIGEST_WIDTH` で変更可、切り詰めは UTF-8 の文字境界）だけを 1 画面規模で出力する。to 省略時は最新の日付付き版が終端。存在しない版・逆区間は「差分なし」ではなくどちらの引数が解決できなかったかを示して非 0 で落ちる（fail-closed）。回帰テスト changelog-digest を同梱

## [0.70.0] - 2026-09-01

### 追加

- リリース要否判定スクリプトの検査スイート release-required-selftest に、open なリリース準備 PR の検出（照会は fetch 指定時のみ発動し、該当 PR があれば判定不能で中断、照会失敗も素通りさせない fail-closed）の実測ケース 3 件を追加。並行セッションが進めているリリース準備との重複開始を判定段階で直列化する

### 変更

- ACE 件数ゲートのブロック上限の既定値を 180 件から 280 件へ更新した。refine 目安 130 件の警告段は据え置きで、`ACE_MAX_ENTRIES_PER_CATEGORY` による上書きも従来どおり動作する
- ブロック上限は「詰めてよい容量」ではなく「サブカテゴリ分割を再判断する発火点」として運用する。発火したら PLAYBOOK.md のファイル分割ルールの判断手順（正準化、refine、検索語彙の分岐判定、分割または上限の取り直し）を実行する
- `tests/live-ace-gates` が実 `docs/08-knowledge/` に対して `check-category-size` を実行するようになった。従来は他スクリプトの共有 import のために変換されるだけで一度も実行されておらず、カテゴリ件数の上限超過が `run-all.sh` に現れなかった

### 修正

- 公開同期の書き込み先が linked worktree（file 形式 `.git`）の場合、ミラー書き込みへ入る前に中断するガードを同期スクリプト側へ追加し、その実測ケース 2 件（本実行と dry-run）を検査スイート sync-sha-contract に追加。rsync の `--delete` ミラーは `--exclude '.git/'` がディレクトリ形式にしか一致せず、file 形式 `.git` を削除して書き込み先を git から切り離すため、書き込み先は通常 clone のみを受け付ける
- インストール実体の併存を知らせる drift 通知の掃除手順を「marketplace update → plugin update → 再起動 → 再起動後に旧バージョン削除」の順へ改め、稼働中の別セッションがロードしているバージョンを削除対象から除外する注意を加えた。旧手順は削除を先頭に置いており、稼働中セッションの hook 実体（発火のたびに起動時スナップショットのディスク実体を読む）を消して SessionStart / Stop hook がそのセッションの残りの間ずっと壊れる事故が起きていた。公開 README の同手順も同じ順序へ追従した。検査スイート skill-drift-check へ手順の順序（中間手順の plugin list / plugin update を含む）と除外文言を固定する検査を追加

## [0.69.0] - 2026-08-31

### 追加

- PreToolUse（Bash matcher）の未コミット変更ガード hook `hooks/guard-checkout-restore.sh` を追加。未コミット変更のあるファイルへの `git checkout [--] path` / `git restore path` を実行前に検出し、代替手段（cp バックアップ / `git stash push -- path` → `pop`）と意図的破棄のバイパス（コマンド先頭に `FF_DISCARD_UNCOMMITTED=1`）を案内する抜け道付き deny で止める。ブランチ切り替え（`git checkout branch` / `git switch`）、clean・untracked なファイルへの復元、`git restore --staged` 単独では発火しない。解析できないコマンド形や自身の不具合では黙って許可に倒れる（fail-open）。無効化は環境変数 `FF_DEV_TOOLKIT_SKIP_CHECKOUT_GUARD=1`
- merge-cleanup: 呼び出し元が base でも PR head でもないブランチ（他セッションの作業ブランチの可能性）を保持している場合、ブランチを切り替えずに掃除を完遂する「switch なし掃除モード」を追加。base を保持する worktree は detach せず保持者パス・clean/dirty・最終コミット日時を報告し、base の最新化は checkout 不要な `git fetch origin base:base` を試みて拒否されたらスキップとして報告する。dirty な呼び出し元でも中断せず、未実施項目（base 復帰・pull）はサマリーで名指しする
- merge-cleanup: サマリーに「リモートブランチを削除したか」の明示（削除した / 既に存在しない / 削除していない）を追加。あわせてスキル文書に、base ブランチが他 worktree に保持されている場合のマージ手順（`gh pr merge --squash` とリモートブランチ削除の分割、`git switch --detach` での退避）を記載
- PreToolUse（Bash matcher）の PR フォローアップ宣言ガード hook `hooks/guard-pr-followup.sh` を追加。`gh pr create` / `gh pr edit` の PR 本文に「スコープ外」「別Issue」「別対応」「後で対応」「別途」「follow-up」「out of scope」の宣言マーカーがあるのに Issue 参照（Issue 番号または Issue URL）が無い場合、先に起票すべきことを案内する抜け道付き deny で警告する。起票不要の正当な判断は本文の理由付き no-followup コメントマーカーで通せる。判定対象はコマンド文字列全体（heredoc 含む）と読み取り可能な `--body-file` の内容で、stdin・プロセス置換・`--fill` 経由は既知の限界として素通しする（fail-open）。無効化は環境変数 `FF_DEV_TOOLKIT_SKIP_PR_FOLLOWUP_GUARD=1`
- merge-cleanup: マージ済みエージェント worktree の自動処理を追加。「(名前, ローカル OID) が MERGED PR の head と一致 かつ 残置物が既知の使い捨てパス（.review-results）の untracked のみ かつ ロック理由が claude agent」の狭い条件を満たす worktree は unlock と削除を自動で行い、毎回 PARTIAL になっていた手動 3 手（unlock と force remove）を不要にした。条件が 1 つでも欠ける worktree（未知の untracked、OID 照合不成立、claude agent 以外のロック）は従来どおり削除せず保護する
- removal-sweep スキルを追加。撤去（機能・設定・UI 要素の削除）PR の残存参照を 3 系統（識別子 / 表示文言 / 構造セレクタ・モック応答）で走査するチェックリストで、E2E・スナップショット・アクセシビリティテストを名指しの走査対象に含め、E2E がデプロイ済み成果物（埋め込みウィジェット・公開 SDK・CDN 配信バンドル）を指す構成ではブランチ上で破壊を検出できない旨の警告を含む。

### 変更

- merge-cleanup: 保護ブランチのうち release/ 配下のパターンを環境変数 `FF_MERGE_CLEANUP_PROTECT_BRANCHES` で設定可能にした（`:` 区切りの glob、`none` で追加保護なし）。既定は従来どおり release 配下を保護して後方互換。develop / main / master / staging 配下はハードコードのままで、どんな設定でも削除されない。設定パターンに止められた取り残し候補の skip は、ハードコード保護と書き分けて手動削除コマンド（照合済み OID を lease に載せた形）と恒久設定の案内付きで報告し、毎回同じ skip が無言で積み上がる問題を解消した
- create-issue / out-of-scope-issue: 起票手順を「ラベル実在確認から gh issue create までの単一 bash ブロック」から body-file + 単純コマンド分割方式へ簡素化。本文は Write ツールで一時ファイルへ書いて --body-file で渡し、gh label list を単独実行してエージェントが出力を読んで実在照合し、gh issue create へ --label を直書きして単独実行する。シェル変数で状態を運ばないため、heredoc 組み立て・空本文ガード・bash 3.2 の空配列トリック・SIGPIPE 回避の照合ループ・fail-soft 分岐群が不要になり、複合コマンドを拒否する worktree 隔離セッションのコマンドガードとも衝突しない。ラベル「不在」と「照会失敗」の書き分け規則は本文の指示として維持
- tests/issue-label-contract: 契約検査を新方式へ追従。bash ブロックの行列比較・gh stub による振る舞い実測を、起票フェンスが複合構文を含まないことの構造検査と散文契約の照合へ置き換え（create-issue 手順 4 と refine-issue 対応表の同期検査は従来どおり）
- merge-cleanup: マージ済み PR の照合上限（従来 1000 件固定）を環境変数 `FF_MERGE_CLEANUP_MERGED_PR_LIMIT` で設定可能にし、取得の前後に進捗（照合上限・取得件数）を出力するようにした。上限に達した場合は打ち切りをログに明示する。既定は 1000 件のままで後方互換、fail-closed 特性（ガード情報の取得失敗時は削除を一切行わない）も維持。不正値は破壊的処理より前に中断する

### 修正

- merge-cleanup: `[gone]` ローカルブランチの `-D` 照合で、MERGED 一覧側の `headRefOid` が null の場合に「未マージの固有コミットの可能性」と誤帰属していたのを修正。スキップ理由が「一覧側の OID が null で照合材料が無い」ことを名指しするようになり、存在しない未マージコミットを探させない（削除しない安全側の挙動は従来どおり）

### ドキュメント

- git-workflow / review-response-policy / workflow-principles: レビュー指摘の対応が PR の宣言した前提（設計判断）を覆す場合は、重大度に関わらず別 Issue へ切り出し、現行 PR は元のスコープで収束させる判定基準を追加。重大度とスコープ判定は別軸であることを明記し、AC を実装に合わせて更新する既存ルールを「分離が不可能だった場合の事後処理」として位置づけた
- create-issue: 完了報告に「DoD 実在確認: 済（対象 N 件）」または「DoD 実在確認: 対象なし」の 1 行を必須化。DoD が指す既存成果物の実在確認が非対話モードで省略されても、報告面で検出できるようにした
- 新規 ADR の採番根拠を明文化。DECISIONS.md テンプレートの「新規 ADR の採番」を正本とし、assess-impact スキルと git-workflow から参照する。目視 grep を禁止し、採番検証スクリプトの出力、無ければ見出し行限定・数値順の最大値 +1 を根拠にする（数値限定パターンによりフェンス内の雛形を拾わない）
- out-of-scope-issue / git-workflow: follow-up Issue の起票を PR 作成より前に行う順序制約を明記。GitHub は Issue と PR で採番列を共有するため、番号を推測して PR 本文へ書くと PR 自身がその番号を取る。後回しにする場合はプレースホルダを置き、起票直後に gh pr edit で埋める運用も記載
- ace-curate / close-issue: 日本語とバックティックが混在する文字列パッチは python3 を既定にし、パッチ失敗時に commit へ到達させないこと、コミット直前に git status --short の結果とコミットメッセージの主張を突き合わせることを明記
- out-of-scope-issue / close-issue: Issue の統合・AC 照合では本文を全文取得し（head / tail で切った出力を根拠にしない）、統合元をクローズする前に survivor への転記を機械的に実測確認する手順を追加。契約文言ゲートでも固定
- git-workflow: 削除・改名系 sweep の grep を case-insensitive 既定にし、消し込み前に表記ゆれ（大文字・小文字、kebab-case / snake_case / CamelCase、別綴り、別プロダクト名との衝突）を列挙する指針を実装ステップへ追加
- close-issue: マージ前に PR タイトルがプロジェクトの件名規約を満たすか確認する手順を追加。squash コミットの件名はマージ後に変更できないため、違反時は gh pr edit --title で修正してからマージへ進む
- MASTER.md テンプレートの Frontmatter 更新規則へ、.version-claims contract を持つプロジェクトでは version を変更する文書の claim を同じ commit で更新する旨を追記（contract が無いプロジェクトでは不要。生成手順は .version-claims/README.md を参照し複製しない）

## [0.68.0] - 2026-08-31

### ドキュメント

- Git Workflow のセルフレビュー手順で、全件テストやビルドを伴う重い検証ゲートは全レビュー終端のあと（指摘があれば fix commit へ束ねたあと）に同一スナップショットで 1 回回すと明記した。レビュー前の実行は、指摘対応で同じファイルが書き換わるため無効になる。変更前後の比較が必要なベースライン計測はレビュー前でよい。失敗してツリーを直したあとは直したスナップショットで再実行する。
- Git Workflow の検証手順で、新規ファイルを追加した回はこれから回すゲートの直前に commit すると明記した。git 管理下だけを走査する静的ガードは untracked なファイルを見ない。index へ載せただけでは HEAD 走査のガードには現れない。commit 前の緑は新規ファイルを検査していない緑になる。既存ファイルだけの変更では追加コミットを求めない。

## [0.67.6] - 2026-08-31

### 修正

- レビューラッパーの小 diff スキップ検査を一時 Git fixture へ隔離し、develop ブランチが無い公開 checkout でもスキップの終了コード・理由表示を正しく検証する。

## [0.67.5] - 2026-08-31

### 修正

- leftover review results from another branch no longer block the default Codex review entry. A full review (no --perspective / --exclude-perspective / --mode cross-model; --cli is allowed, matching scripts/codex-review.sh) starts a new series without a manual archive. Narrowed reruns still stop with a non-zero status and name --fresh plus the full-review command. --fresh archives leftover files from the output dir into a sibling .prev-timestamp dir (the live lock stays in the original dir) and cannot be combined with --resume.

## [0.67.4] - 2026-08-31

### 追加

- `check-plugin-versions` を追加。GitHub の参照版と Claude Code の登録・Claude Desktop のセッションスナップショットを照合し、更新あり・最新・ローカル先行・確認不可を報告する。版宣言のないプラグインはコミットの祖先関係で比較し、更新操作は行わない。

### 修正

- macOS の一時パスの表記差でレビュー結果の保全案内テストが誤失敗する問題を修正。
- GNU stat の `-f` が filesystem 統計になる環境で、CHANGELOG 断片検査が空き容量の変動を検査中の置換と誤認しない
- yq 不在テストが runner 付属の yq を PATH から除外して成立する
- トランスクリプト回収の変更検出をアーカイブ内容との直接比較へ切り替え、時計補正や未来 mtime による誤検出と同一時刻境界での追記見逃しを防ぎました。

## [0.67.3] - 2026-08-31

### 修正

- `/multi-review` がリポジトリ変更で実行結果を破棄した際、保全した個別結果のパスと再実行前に読み取り・退避が必要なことを表示し、利用ガイドにも同じ注意を追加した（https://github.com/feel-flow/ff-dev-toolkit/issues/46）。

## [0.67.2] - 2026-08-31

### 修正

- マージ直前の鮮度照合で、別ブランチの古いゲート記録を競合 push と誤認して停止する問題を修正。記録側のブランチ名を示して判定不能として報告し、同一ブランチの分岐は従来どおり停止します（https://github.com/feel-flow/ff-dev-toolkit/issues/48）。

## [0.67.1] - 2026-08-31

### 修正

- 振り返りの改善提案で、開発元の既定ブランチの現況を照合し、修正済みなら取り下げ、一部対応なら残余だけを提示する。clone が無い場合の API 照合と照合不能時の報告を明記した。
- 振り返りの起票先を実際の配布元情報と開発元の記載から解決し、開発元・公開報告への応答・プロジェクト固有課題を区別する。owner の推測や未確定の repo への起票を防ぐ。
- 振り返りの契約テストで成功ラベルと変異による失敗ラベルの被覆を検査し、未検証の追加針を診断する。被覆アサートの削除や無条件除外を検出する自己検証も追加した。

## [0.67.0] - 2026-08-31

### 変更

- レビュー共通プロンプトへ Finding Discipline を注入し、失敗シナリオのないガード追加要求を Suggestion として扱う。Warning は必ず修正のまま維持し、独立 Warning のパーキングは採用しない。レビュー修正ループの上限は 3 回転、停止条件は既出 Critical / Warning の全解消かつ新規不在（全指摘ゼロ待ちではない）。code-simplification は非ブロック観点のまま。ACE と retrospective は毎 PR 必須。

### 修正

- `/close-issue` が PR 本文の Closes / Fixes / Resolves を、GitHub API の closingIssuesReferences が空でも受け入れ条件の照合対象にする。照合後に自動クローズされない可能性が高い場合は、確認済みの事実と推測を書き分けた警告と手動クローズ手順を完了報告へ載せる。

### ドキュメント

- Git Workflow に分岐後のコード調査、検証・レビュー前の base 追随確認、長時間ゲート中の作業ツリー凍結、レビュー後の base 再取得を明記しました。
- 単独利用の未マージ PR をリベースした場合の明示 SHA 付き force-with-lease と、共有ブランチ・版管理では merge と通常 push を使う条件を整理しました。

## [0.66.1] - 2026-08-30

### 修正

- `/ace-refine` の結果不変条件ゲート `check-refine-invariants.ts` が Playbook Changelog の `Archived:` 行を解釈するようになった。ゲートは従来この行を読まなかったため、過去に圧縮したエントリを後日アーカイブする正規の遷移が「圧縮済みの ID が live から消えた」として誤検出されていた
- アーカイブ済みとして記録された ID には「archive で見出しがちょうど 1 件」「`Archived:` provenance を持つ」「live 本体と索引テーブルから消えている」を新たに要求する。記録が無いまま live から消えた場合は従来どおり違反として扱う
- 統合先を後日アーカイブする経路を許容し、そのとき統合元の `Merged into` がアーカイブ内の実ブロックへ解決すること、およびカウンター合算の下限がアーカイブ側でも成り立つことを要求する

## [0.66.0] - 2026-08-30

### 追加

- プラグインの `plugin.json` と marketplace の `description` が列挙するスキル名の集合を、全プラグインについて突き合わせる回帰ゲートを追加した。片方だけを更新して配布面の列挙が古いまま残る drift、列挙の取りこぼし、実在しないスキル名の残存、marketplace と plugins 配下のプラグイン集合の食い違い、marketplace エントリの source 欠落や同名重複、skills を持つのに登録されていないプラグイン実体を検出する
- 公開リポジトリに週次の定期 CI（`.github/workflows/weekly-public-run-all.yml`）を追加した。配布物が「公開リポジトリ単体で完結して動く」ことを、SSOT 構造前提の suite を除外名簿で外した明示集合の実行で毎週検証し、失敗時は公開リポジトリの Issue へ自動起票する。実行 0 件・選定件数と実行会計の不一致は成功として記録しない

### 変更

- 開発元リポジトリの定期実行点（リリース準備前・公開同期前）の要求を「全件ローカル実行の充足」から「週次 CI の生存確認 + 既定（高速モード）run-all green」へ置換した（ADR-039）。`sync-sha-contract` suite の検査対象は新方式の手順に追従し、旧 green 再利用機構（`FULL_GATE_SHA` / footer-only 縮退セット）の復活を禁止する検査へ置き換えた
- 全 suite の検査総数ガード（末尾で実行検査数を `EXPECTED_CHECKS` 等の固定期待値と突き合わせる会計）を廃止した。検査を増減するたびの期待値更新が不要になり、針・検査の黙った消失の検出は selftest 層（変異注入）が引き継ぐ。入力側の名簿・針配列の本数照合、selftest が consumer の検査総数を縛る形、入力からの導出値と実行本数の照合の 3 類型は存続する

### 修正

- 配布テンプレートの Multi-CLI 手順を、消費プロジェクトに存在しないローカル scripts ではなく AI host が読み込んだ plugin root から実行するよう修正しました。plugin と consumer repository の handoff、resource 消失・対象 repository 不一致時の fail-closed guard、実行ごとの pre-push レポート、fork を除外した CI の SHA/version pin、消費側設定の優先順位もテスト付きで明記しました。
- 初期プロジェクトへ配布するドキュメントテンプレートについて、GitHub テンプレートのリンク切れ、ACE 追記先とカテゴリ定義の不一致、フォールバック禁止エラーの欠落、型安全でないコード例、未配置スクリプト前提、サンプル ADR の誤読、配布外 ACE 文書への参照を修正し、展開先レイアウトで検証する回帰ゲートを追加した。
- スキル実体のドリフト通知が案内する更新コマンドが、素のプラグイン名では Plugin not found で失敗する形だったのを修正した。登録 ID は プラグイン名@marketplace名 の形式なので、claude plugin list で確認してから渡す手順を案内するようにした

## [0.65.1] - 2026-08-29

### 修正

- Codex で自動振り返りの Stop fallback が内部指示を「フックからのフィードバック」として表示する問題を修正しました。Codex は UserPromptSubmit の事前注入を使い、Claude Code の実行漏れ fallback は維持します。

## [0.65.0] - 2026-08-29

### 変更

- 文書と ACE Playbook の共有版境界を、default branch の最新 tip と文書別 version claim の競合 sentinel で検証し、最新 tree から再計算して安全に収束させる手順へ改めた
- 公開 CHANGELOG の通常変更を Issue 単位の断片へ分散し、並行ブランチが共有の `[Unreleased]` 節で競合しないリリース準備フローを追加した

## [0.64.0] - 2026-08-29

### 変更

- Git Workflow 手順書のセルフレビュー観点（PR 作成前）に、配布物・公開物を変更した PR では CHANGELOG の `[Unreleased]` に利用者から見える変更が書かれているかを確認する項目を追加した。記載漏れは実装にも検査にも現れないまま PR を通り抜け、見つかるのはリリース準備や公開同期の直前になるため、確認する段を PR 作成前へ置いている。判定を機械化できるプロジェクト向けに、**警告として扱う**（PR 作成は止めない）ことと、ゲートにしてはいけない理由（開発中は「公開物の変更 + `[Unreleased]` 非空 + version 据え置き」が正常な状態である）も併記した

## [0.63.0] - 2026-08-28

### 追加

- 全テスト実行のサマリーに、suite 内で部分的にスキップされた検査の件数とsuite別内訳を追加した。suite全体のスキップとは別勘定にし、必須suiteの判定や終了コードは変えない

### 変更

- 全テスト実行のランナーが suite を並列に実行するようになった。実行対象は変わらず、全 suite を必ず実行して結果を集約する設計も、出力を完了順ではなく登録順に suite 単位でまとめて出す並びも保つ。既定の同時実行数は論理 CPU 数（上限 8）で、`FF_RUN_ALL_JOBS` に 1〜256 の整数を与えて上書きできる（`1` で従来どおりの逐次実行に戻る。解釈できない値と上限超過は 1 行警告のうえ既定値で続行する）。外側のランナーから呼ばれた入れ子の実行は、明示指定が無い限り逐次で走る。一時領域を確保できない環境では 1 行警告して逐次実行へ退避するため、実行対象と結果はどの環境でも変わらず、変わるのは所要時間だけである

### 修正

- 文書検査で Frontmatter の閉じ行を探す処理を共有化し、閉じ忘れが本文の水平線で隠れる場合をエラーとして扱うようにした。また、同じ文書に実在する `## Changelog` 節が複数ある場合は、後続節を無視せず文書構造の不正として報告する
- 部分再検証で直前の未解消 Critical 観点を省くと、最新の統合レポートからブロックマーカーが消える問題を修正した。未解消 Critical が残る状態では、その観点を含まない実行と別の branch / base / diff 種別からの絞り込み付き実行を結果へ触る前に拒否する。再実行の失敗・timeout では新レポートへ未解消分類を引き継ぎ、準備中断・リビジョン変更では前回レポート自体を保持する

## [0.62.4] - 2026-08-28

### 修正

- SessionStart のスキル実体ドリフト検査が、**いま読み込まれているコピー**に無いスキルを報告するようにした。従来は全インストール実体の和集合と比較していたため、新しいコピーがキャッシュに在れば古いコピーが読み込まれていても無音で、ワークフローが必須とするスキルの呼び出しが `Unknown skill` で落ちる状況を検出できなかった。呼べるのは読み込まれているコピーのスキルだけなので、そこを別に照合する（一致していれば従来どおり無出力）

### 修正

- `/retrospective` の Stop hook selftest で、定型文の変異が自動発火節の判定リストより前にある散文引用へ当たり、正しい実装を偽の赤として扱う経路を修正した。変異を節内の番号付き判定リスト行へ限定し、リスト前に引用がある状態でも意味を担う行へ届く回帰ケースを追加した

## [0.62.3] - 2026-08-28

### 修正

- `/retrospective` の Stop hook selftest が、意味を担わない散文中の定型文引用まで固定数で数え、無害な説明追加を退行として扱う問題を修正した。定型文の検査は自動発火節の番号付き判定リストへ既に限定されているため、グローバルな出現数ガードを撤回し、意味の錨を持たない3対象の出現数ガードだけを残した

## [0.62.2] - 2026-08-28

### 修正

- CI の浅い checkout や Bash の版、Vitest の ANSI 装飾によって、実装に退行がなくても週次フルゲートが赤くなる問題を修正した。履歴差分の検査を専用 Git fixture へ分離し、Vitest の成功サマリーを無着色へ固定し、終了トラップの違反 fixture は実行環境に依存しない静的検査へ揃えた
- `/retrospective` の Stop hook 契約ゲート（`tests/retrospective-stop-hook/`）が、自動発火の判定リストにある定型文の破壊を見逃す状態になっていたのを直した。定型文（`振り返り: 今回は作業完了前のため対象外`）の照合が「SKILL.md のどこかに 1 つあれば満たす」形だったため、この文字列が散文中にも引用された時点で、**意味を担う判定リスト側を壊しても別の出現で緑**になっていた。照合をフェンス外の `## 自動発火` 節にある番号付き判定リスト行へ固定し、節・判定リストを切り出せない場合も赤へ倒す。selftest は意味を担う出現だけを壊す変異、節内外の良性な散文追加、hook / 事前注入側の drift を分けて実測する

## [0.62.1] - 2026-08-27

### 修正

- 更新通知が「一度出したら二度と出ない」状態になっていたのを修正した。通知の抑止を最新版の番号だけで記録していたため、利用者が更新しなくても、その版については以後まったく通知されなかった（実測では 1 か月以上、古い版のまま無通知だった）。抑止の記録を「使っている版・公開されている版・通知した時刻」の 3 点に変え、既定 1 日で期限切れにした。同じセッション内での重複通知は従来どおり抑えつつ、更新するまで日をまたぐたびに通知が届く。更新すれば止まり、さらに新しい版が出れば期限を待たずに通知する。旧形式の記録や壊れた記録は「未通知」として扱って通知し、新形式へ書き直す（形式を変えた直後に無音へ倒れないため）。抑止の期間は `FF_DEV_TOOLKIT_UPDATE_TTL_NOTIFIED` で変更でき、0 を指定すると毎回通知する
- 更新通知の記録ファイルがディレクトリ化していると、記録が永久に成立せず毎セッション・毎 compact で通知が出続ける問題を修正した。`mv` がディレクトリの中へ潜り込んで成功を返すため、抑止が完全に無効なまま一時ファイルだけが増え続けていた。取得キャッシュ側と同じ自己修復（ディレクトリの除去・孤児の一時ファイルの掃除）を通知記録側にも入れた
- 取得キャッシュに遠い未来の時刻が一度書かれると、以後キャッシュが二度と修復されない問題を修正した。並行実行で新しい結果を守るためのガードが、時計のずれで書かれた壊れた記録まで守り続け、成功も失敗も記録できない状態になっていた。オフラインでも失敗の記録が残らないため、毎回のセッション開始でネットワーク取得を試みて待たされる（本来 1 時間は再試行しない）。守る対象を「わずかに新しい記録」に限り、遠い未来は破損として上書きするようにした
- 更新通知の説明（README）を実態へ更新した。「同じバージョンについての通知は一度だけ」という記述と、素の名前を渡す更新コマンドの案内を直し、通知間隔の環境変数を追記した
- 更新通知が案内していたコマンドが、実行しても `Plugin not found` で失敗する形だったのを修正した。プラグインの登録 ID は プラグイン名@marketplace名 の形式で、素の名前では解決されない。marketplace 名は利用者のローカル登録に依存して固定できないため、`claude plugin list` で登録 ID を確認してからそれを渡す 3 段の手順を案内するようにした。あわせて、更新の適用には Claude Code の再起動が必要で、**既存の会話を再開すると古いプラグインのスナップショットへ再接続されるため新しい会話を開始する必要がある**ことを案内へ加えた（実測で確認した挙動）

## [0.62.0] - 2026-08-27

### 変更

- 回帰スイートのうち、CHANGELOG の版の一致を見る検査と公開 CHANGELOG の参照境界を見る検査を 1 本（`tests/changelog-contract/`）へ統合した。どちらも同じ CHANGELOG を同じ手順で解決し、外部依存を持たず読み取り専用環境で完走するため、可用性条件が一致する。検査の中身は減らしておらず、統合前後で同じ変異が同じ結果になることを実測している（配布物の動作には影響しない）
- `/retrospective` を KPT ベースの観測記録フローへ拡張した（`skills/retrospective/SKILL.md`）。観察チェックリストへ Keep（再現価値のある成功パターン。定着させる価値があるものだけを拾い、プロジェクト固有知見は ACE 側へ回す）と過剰動作（不要なスキル発火・過剰な確認・検証の回しすぎなど「やりすぎ」による無駄時間）の 2 レンズを追加した。観測は Issue へ直接起票せず、まずスキル群の開発元（SSOT）リポジトリの観測台帳へ記録して、同じ観測の再発をエントリの Count +1 に畳む。Issue 起票の提案は原則として Count が累計 3 回に到達した再発（または一回でも重大な特急レーン）だけになり、一回性の観測が Issue として蓄積される形と重複起票を構造的に抑える。SSOT 以外のリポジトリからは `[observation]` 接頭辞の受け渡し Issue（承認後）で SSOT へ送り、SSOT 側での実行が open な observation Issue を台帳へ取り込んで close する。台帳への定型記録は承認不要（SSOT 内の台帳単独コミット）、Issue 系の書き込みは従来どおりユーザー承認後のみで、hook の read-only 文言（`hooks/retrospective-context.sh` / `hooks/retrospective-stop.sh`）と `docs-template/` の git-workflow / workflow-principles、契約ゲート（`tests/retrospective-contract/` とその selftest）も同時に更新した
- `tests/run-all.sh` ヘッダーと `tests/sync-sha-contract/verify.sh` の注記にあった「週次 CI は未導入」という開発元リポジトリの状態記述を、週次全件実行 CI の導入後の実態へ更新した（コメントのみの変更で、検査の内容と配布物の動作に変更はない）

### 修正

- `mcp/package-lock.json` を `package.json` の依存解決の実体と再同期した。従来はロックファイルが部分更新のまま乖離しており、クリーン環境での `npm ci` が同期エラー（EUSAGE）で失敗していた（`npm install` での導入は影響を受けない）。再生成にあたり、optional な依存の一部から `libc` メタデータ（`glibc` / `musl` の別）が出力されなくなっている（生成に用いた npm の版差によるもので、依存の解決結果そのものの変更ではない）。配布物は単一 `dist/index.js` にバンドルされ利用者環境で `npm install` を要求しないため、この差が影響するのは musl 系ディストリビューションで開発用依存を入れる場合に限られる
- `ace-curate` の同梱テンプレート実行を runner 解決層（`scripts/ace-run-ts.sh`）経由に変更した。root package に `tsx` が無い workspace 環境では、これまで案内していた `npx --yes tsx` が `tsx: command not found` で失敗し、ACE の必須 3 ゲート（同期検証・形式ゲート・肥大化チェック）がまとめて到達不能になっていた。新しい解決層は候補を実際に起動して確かめながら、明示指定（`FF_ACE_TS_RUNNER`）→ PATH の `tsx` → 上位ディレクトリを含む `node_modules/.bin/tsx` → `pnpm` / `yarn` の `exec` → `npx --yes tsx` の順に選ぶ。どれも起動できない場合は導入方法を示して停止し（fail-closed）、手作業照合や別 version へのフォールバックへは倒れない。検証スクリプトの終了コードはそのまま伝播する
- 上の runner 解決層が、実際には使えない候補を採用して ACE の必須 3 ゲートを到達不能にする経路を塞いだ。候補の起動確認に `--version` を足していたため、**外側のラッパーがそのフラグを自分で消費する形**を「使える候補」と誤判定していた（実測: yarn 1.22.22 は `yarn exec tsx --version` に yarn 自身の version を出して成功し、続く `yarn exec tsx <script>` は binary 不在で失敗する。この場合フラグ判定で yarn が採用され、確実に動く `npx --yes tsx` へ到達しない）。判定を**本番と同じ `<候補> <script.ts>` の形**へ変え、同梱の probe スクリプト（`scripts/ace-run-ts-probe.ts`）を渡して、それが実際に走った証拠を確認する。フラグを含まないので、どのラッパーを通しても引数はファイルパスとして内側へ渡り、yarn 以外でも同型の誤判定が起きない。証拠には**実行時に環境変数で渡す使い捨てトークン**を使う — 固定文字列だと、渡されたファイルの内容を表示するだけの候補（`cat` のような形）が「実行できた」ことになり、その候補は続く本番実行でもゲートを実行せず内容を表示して exit 0 するため、**ゲートが走らないまま緑になる**。トークンは probe のソースに存在しないので、実行しない候補には出力できない。照合は stdout のみを対象に、トークン行が**独立した 1 行**として現れることを求める（help やエラー文へ文字列を含める候補を証拠として数えない）。probe には型注釈を 1 つ置いてあり、TypeScript を実行できない runner はトークンを出力できず採用されない。probe が隣に無いインストールは「runner 不在」ではなく破損として exit 2 で止める（runner はあるのに tsx の導入を勧める誤診を防ぐ）。候補判定は stdin を閉じて起動する（probe は「フラグの表示」ではなくスクリプトの実行なので、stdin を読む候補に当たると無出力のまま待ち続け、外からハングと区別できない）。probe が読めない場合に加えて**空（0 バイト）**の場合も「runner 不在」ではなく破損として exit 2 で止める（部分同期や中断したダウンロードで起きる形で、読み取り可能性だけを見ていると通過し、runner はあるのに tsx の導入を勧める誤診へ戻る）。fail-closed で止まるときは候補ごとの判定結果（起動できない / 起動したが実行の証拠を出さない）を表示するようにし、runner の導入が必要なのか probe 側の破損なのかを切り分けられるようにした。あわせて `tests/ace-curate-fallback-exec/` の負側検査を、終了コードだけでなく期待する出力まで見る形へ直した — 偽陽性で採用された候補は rc=1 を返すため、**rc=1 を期待する負側検査が「正しい理由でないまま」緑になっていた**（正側 3 件は rc 不一致で赤だった）。負側は違反の具体名まで要求し、同 suite の skip 判定も本番同形（解決層を 1 回走らせ exit 3 のときだけ skip）へ変えた。さらに probe の実行契約（`<sentinel>:<トークン>` を stdout の独立行に出す）を実 runner で実測する検査を追加した — 偽 runner を使う検査は成功行を自前で組み立てるため、probe 側の出力形式が壊れた drift はそちらでは緑のまま通り、本番は全環境で候補が全滅して必須ゲートが到達不能になる
- 走行中に `tests/run-all.sh` 自身が書き換えられた実行が「静かに終わった緑」として観測される経路を塞いだ。bash はスクリプトを一括で読まず**実行しながら読み進める**ため、走行中にランナーが書き換わると読み取りオフセットがずれ、無関係な位置から解釈が再開される。実測では `command not found` を出しながら**サマリー行を一切出さないまま exit 0** で終わり、破棄された実行が緑として観測された。対策は 2 層で、どちらも単独では足りない。最終行まで到達できた回は、ランナーが起動時に自身の指紋（`cksum`、無ければバイト数）を控え、サマリー行を出す直前に照合して、不一致ならサマリーを出さずに非 0 で終える。照合とサマリー冒頭行の出力は同一関数（`ff_emit_summary_head`）へ同居させており、bash が関数定義を読み込み時に本体ごとパースする性質から「サマリー行が出た ⟹ 照合を通った」が構造的に成り立つ（照合を直前の行に置くだけでは位置による保証にとどまり、ずれ先が照合より後だった回に偽の緑が残る）。到達できなかった回はこの検査自体が動かないため、**読み手側の契約**として サマリー行（`suites: total=…`）の不在を未完了として扱う — 終了コード 0 だけを根拠に「通った」と判断してはならない。指紋を取得できない環境では検査を無効化するが、無効化した旨は警告として出す（`tests/run-all/verify.sh` の case 29 が書き換えあり / なしの双方を陰性対照つきで実測する）
- `docs-fact-drift` ゲートの claim 除外列を複数指定（`;` 区切り）にした。従来は 1 claim につき除外文字列を 1 つしか持てず、suite 数の claim では既に別概念の誤検知回避で埋まっていたため、**文書側の表記を変えて正規表現を空振りさせる回避**が起きていた（検出面が suite を触らずに縮み、同型表記が恒久的に無検査になり、回避の意図がゲート側に残らない）。除外を複数持てるようにして文書の表記を戻し、標準マーカーで除外する形へ揃えた。語分割はするがパス名展開はしない。検出力は `tests/docs-fact-drift-selftest/` の変異注入で実測している（検査 56 → 57 件）。あわせて `tests/docs-fact-drift/verify.sh` のコメントが参照する selftest ケース番号の誤り（実際は G33 なのに G32 を指していた。G32 は別の既存ケース）を訂正した
- 同梱テストの変異注入で、**対象が複数箇所に現れる変異が空振りする**経路を塞いだ。単発置換のままだと、後から同じ文字列が増えた時点で「1 か所だけ変異 → 残りが契約を満たすので消費側は緑」となり、selftest が「変異が検出されない」という**逆の理由**で赤くなる（実測: `/retrospective` の `skills/retrospective/SKILL.md` へ定型文の 2 か所目が入った回に、開発元リポジトリの全件ゲートが赤いまま残った）。複数箇所に現れる変異へ `/g` を付け、あわせて**変異の直前で出現数を機械的に固定**して、増減したときは「変異が届いていないかもしれない」と名指しで落とすようにした（ヘッダーのコメントによる棚卸しだけでは、出現が増えたことに誰も気づけない）

## [0.61.0] - 2026-08-26

### 追加

- プロジェクト文書の frontmatter `version` が、その文書自身の `## Changelog` 節にある版エントリ（`### [x.y.z]`）の**最大版**と一致することを検査する回帰ゲート（`tests/docs-version-changelog/`）を追加した。frontmatter だけを bump してエントリを積み忘れた編集も、エントリだけを積んで frontmatter を bump し忘れた編集も、最大版との 1 比較で赤にする。先頭エントリではなく最大版と比較するのは、Changelog の並び順（降順 / 昇順）が文書規約に依存するためで、同梱テンプレートのように昇順で積む文書でも並び順という別の理由で赤にならない。対象は手書きリストではなく実体から導出する（frontmatter と Changelog 節の両方を持つ `docs/**/*.md`。frontmatter を持たない文書は比較する version 自体が無いので対象外。ACE Playbook 本体は `scripts/ace/sync-playbook-frontmatter.ts --check` が先頭エントリ一致の別仕様で検査するため対象外にし、判定条件の異なる検査を同一文書へ重ねない）。対象を 1 件も導出できない・version 行が欠落 / 重複 / 不正形式・Changelog 節の版エントリが 0 件・版エントリとして解析できない `###` 見出しがある・frontmatter が閉じていない・対象文書を読み取れない、はいずれも検証不能として赤にする（fail-closed）。見出しの検出はコードフェンス / コメントをマスクした行で行い、フェンス内の例示を本物のエントリと数えない。`docs/` を持たないチェックアウトではスイート全体を skip する
- 上のゲートの検出力を隔離 fixture への変異注入で実測する `tests/docs-version-changelog-selftest/` を追加した。frontmatter のみの bump・エントリのみの追加・version 行の欠落 / 重複 / 不正形式・版エントリの全除去・解析できない見出し・frontmatter 未閉鎖・対象 0 件・対象文書の読み取り失敗が赤になること、および `docs/` 不在時の skip・フェンス / コメント内の偽エントリの無視・昇順 Changelog の正例・Playbook 本体の対象外・書き込み不可の一時領域での完走が保たれることを固定する
- 全プラグインの SKILL.md が参照する references 相対パス（バッククォート単一トークンおよび Markdown リンクの ../ / references/ 起点）の実在を横断検査する回帰ゲートを追加した。スキルディレクトリ起点で解決し、fragment の除去・末尾スラッシュのディレクトリ判定・プラグイン配布ルート外へ出る参照の検出（ディレクトリは参照先全体、ファイルは親ディレクトリを物理解決してから境界を照合するため、末尾が .. の参照でも素通りしない）まで行う。走査対象は各プラグインの skills 配下の SKILL.md で、配布テンプレート内のスキルやリポジトリローカルのスキルは対象外。コードフェンス内の例示やプレースホルダは対象外にして誤検知を避け、検出力は抽出・非検出・フェンス変種・解決の 4 系統 fixture で毎回実測する

### 変更

- 本リポジトリを更新する一方向同期で、同期元 SHA の受け渡しをシェル変数からファイルへ移した。同期スクリプトは同期が最後まで通った回だけ、実際に展開した内容の commit SHA を同期先 clone の `.git` 配下（`ff-sync-src-sha`）へ記録し、commit を打つ手順はその記録を読む（`sync:` コミットのメッセージに載る SHA の出どころ）。従来は同期と commit を同一シェルで行うことを要求しており、エージェント実行のようにツール呼び出し境界で手順が別プロセスへ割れると値が消え、「同期からやり直す」以外に道が無かった。ところが同期スクリプトは書き込み先が clean であることを要求するため、直前の同期が成功していればやり直しの再実行は必ず「未コミットの変更があります」で止まる — 成功が次の試行を塞ぐ形だった。記録がファイルになったことでこの詰みが解消する。記録は `.git` 配下なのでミラー（`--delete`）の対象外で、本リポジトリの追跡内容にも現れない。あわせて、staging へ展開する commit を実行開始時に固定し、「記録する SHA == 実際に同期した内容」が構造的に成立するようにした（従来は展開が `HEAD` 参照で、同期中に HEAD が動くと記録とずれる余地があった）。記録は書き込みの前に必ず削除するため、中断した同期の記録が「同期済み」として残ることもない
- 上の契約を `tests/sync-sha-contract/` の実 Git fixture で固定した。記録の生成（40 桁の完全 SHA・展開内容との一致・dry-run では作らない・ミラーを跨いで消えない・中断時に残らない・追跡内容に出ない）に加え、手順書の該当コードブロックを切り出してそのまま実行し、別プロセスでも commit まで進むこと・同期後に同期元の HEAD が動いていたら commit しないこと・記録が無ければ commit しないことを実測で固定する。切り出しが空振りした場合は「commit されないこと」を期待するケースが自動的に緑になるため、切り出し結果の非空と要の 1 行の存在を実行前に検査して赤にする。追加した検査は変異注入でそれぞれ検出に効くことを確認している
- 実装タスク（`--task implement`）を Codex CLI で走らせるとき、エージェントが書き込める範囲を staging ディレクトリだけに機械で限定するようにした。従来は sandbox の書き込み境界がリポジトリ全体で、「staging にだけ書く」はプロンプトでのお願いに留まっていた。`scripts/adapters/codex-cli-adapter.sh` が作業ルートを staging へ指定して CLI を起動するようになり、staging の外への書き込みは sandbox が拒否する。読み取りは絞り込みに巻き込まれない（既存実装やリポジトリの規約文書は従来どおり参照できる）ことと、ネットワーク遮断の指定が絞り込み後も効き続けることは実測で確認している。絞り込みに必要なオプションを持たない古い Codex CLI では、広い境界のまま黙って走らせず、起動前に検出して停止する（該当する場合は Codex CLI の更新が要る）。同じ絞り込みを Grok CLI へ広げるかは、モデル呼び出しを伴わないオフラインの計測手段が Grok 側に無いため保留とし、非対称である旨を `scripts/adapters/grok-cli-adapter.sh` に記録した
- 上の境界を `tests/adapter-sandbox-contract/` の実測 probe で固定した。あわせて、既存の「書き込みが許可される」側の probe が一時ディレクトリ配下で走っていた問題を直した — sandbox は書き込みルートをどこへ絞っても一時ディレクトリを書けるまま残すため、そこでの計測は境界が動いても緑のままになる。probe をリポジトリ配下の使い捨てディレクトリへ移し、置き場所を確保できない環境では一時ディレクトリへ退避せず skip する。probe を一時ディレクトリへ戻す変異では絞り込みの検査だけが赤になり、モード判定の検査は緑のままになることを実測しており、旧 probe が別の理由で通っていたことがそのまま出力に残る。この使い捨てディレクトリはリポジトリの直下に作られるため、リポジトリ root の `.gitignore` に `.ff-sandbox-probe.*` を追加した（中断した実行の取り残しを追跡対象にしないため）
- マージ直前の鮮度照合（`scripts/check-merge-freshness.sh`）が、名指しした suite だけを実行した回でも「何を検証したのか」を読み取れるようにした。従来、検証スイートのランナーは既定 suite 一覧の実行だけを記録し、明示引数の実行は記録自体を残さなかった。名指し実行しか走らない収束経路（CHANGELOG の比較リンク行だけを追う変更など）を通ったブランチには「最後の全件記録 = 別のコミット」だけが残り、鮮度照合が必ず不一致（マージを止める）を返す。毎回止まるゲートは、そのうち本当の不一致まで無視されるようになる。明示引数の実行も記録するようにしたうえで、その記録を全件緑と**構造的に区別できる**形にした。記録側（`scripts/record-gate-head.sh`）は `--status partial` と `--suites <通った suite 名>` を受け取り、`SUITES=` の行を値が無くても常に書く（空 ⟺ 部分実行ではない）。照合側は部分実行の記録を、リモート先端と一致していても判定不能（マージは止めず報告する終了コード）として扱い、報告に**何を検証したのか** — 通った suite 名・ゲート名・実行モード・実測時刻 — を載せて、「名指しした範囲で差分の意味を検査できているならこのままマージしてよい / 足りないなら既定一覧のゲートを回して記録を更新すること」を次の一手として示す。判別子を新しいキーではなく `STATUS` の値に置いたのは、**古い照合器へ食わせても全件緑へ昇格できない**ようにするため。記録先は checkout の git ディレクトリ配下だが照合器はインストール済みプラグイン側でありうるので、両者の版が食い違うのが常態である。`STATUS=pass` のまま別のキーで部分性を表すと、そのキーを知らない照合器は未知行として読み飛ばし、部分実行の記録を全件緑として通してしまう。`partial` は STATUS の許容値に無いため、知らない版に食わせても「解釈できない」= 判定不能にしかならない（判定は正しく、文言だけが不正確になる）。あわせて 2 点。部分性の判定はコミット比較の**後**に置いた — 前に置くと「部分実行の記録 × 分岐した先端」という、より止めるべき状態まで判定不能へ格下げされ、証拠がより強いケースがより弱い判定を返す逆転が起きる（分岐は従来どおりマージを止める）。記録側の HEAD ドリフトガード（ゲート実行中に HEAD が動いた回は緑を記録しない）も部分実行へ広げた — 掛けないと「suite が一度も読んでいないツリーに部分緑が付く」という同じ形の false green が、部分記録の側へそっくり移る。記録を止める環境変数は従来どおり両方の経路に掛かる
- 上の契約を `tests/merge-freshness/` の実 Git fixture で固定した（検査総数 140 → 195）。消費側は「部分記録 × 一致 → 判定不能」「部分記録 × 分岐 → 従来どおり停止し関係の分類も出る」「報告が suite 名・ゲート名・モード・実測時刻と次の一手の 2 文を含む」「許容値に無い状態は従来どおり判定不能」を、記録側は「`--suites` の値が記録に残る」「値に混じった CR/LF が記録の 1 行 1 キーを崩さず、かつ suite 名を連結させない」「HEAD ドリフトのガードが部分実行にも掛かる」を実測する。ランナーの配線は、記録ブロックを抜き出した隔離実行と**ランナー本体の起動**の両方で「明示引数の緑が部分実行として、赤が従来どおり無効化として記録される」ことを見る。「明示引数なら記録ごと飛ばす」縮退が復活していないことは行頭完全一致の否定で押さえた。判定が状態の値だけを見て実行モードを見ないことは、`STATUS` と `MODE` を食い違わせた記録の両方向で固定している（変異注入で、モードを判定に使う実装がこの 2 件だけで赤くなることを実測した）。追加した検査はそれぞれ変異注入で検出に効くことを確認している
- 上の記録契約に合わせて、配布する手順書と Issue クローズ支援スキルの完了報告を揃えた。マージ直前の鮮度照合が判定不能を返したとき、完了報告には従来「次の一手」の行だけを載せていた。部分実行のときのその行は「上に名指しした suite で差分の意味を検査できているなら…」と理由の行を指すので、次の一手だけでは報告の中で指す先が消え、**何を検証したのか**が読み手に届かない。理由と次の一手の**両方**を載せるようにした。配布する Git ワークフロー文書にも「部分実行の記録は、リモート先端と一致していても判定不能になる（マージは止まらない）」を加え、終了コードの意味を述べた 3 箇所（照合スクリプトのヘッダ・スキル・配布文書）が食い違わないようにしている。あわせて、実測対象とリモート先端が**分岐**したときの理由文が、原因を「別セッションが同じブランチへ push した可能性があります」と 1 つに断定していたのを直した — 実際には「前回の実測対象が、マージ後に削除されたブランチ上にある」場合も分岐になる（分類そのものは正しく、断定していた文言だけが誤っていた）。文書側の 4 つの主張（記録の説明が明示引数を部分記録と述べていること・判定不能の原因列挙に部分実行が入っていること・配布文書に部分記録の終了コードが書かれていること・完了報告が次の一手だけでなく理由も載せること）は、それぞれ変異注入で検出に効くことを確認したうえで検査へ加えた
- 部分実行の記録が、**同じコミットの全件緑を潰さない**ようにした。記録は 1 スロットで後の実行が前の実行を上書きするが、`pass` の記録は「そのツリーで既定一覧が丸ごと通った」という、部分実行の記録の上位互換の証拠である。同じコミットのまま名指し実行を 1 本足しただけでマージ直前の照合が一致（無出力）から判定不能へ変わるのは、安全側への寄与がゼロの情報の純減で、報告は「同じツリーで全件が通っている」事実を過少申告する。しかも毎回黄色くなるゲートは、そのうち読まれなくなる（このリポジトリが避けようとしている劣化経路そのもの）。全件ゲートを回した後にレビュー対応で名指し suite を 1 本回す、はごく普通の並びなので、放置すると常時発生する。据え置くのは「取り込む記録が部分実行」かつ「既存の記録が解釈できる版の全件緑」かつ「両者のコミットが同じ」を全部満たすときだけで、**赤い実行には掛けない** — 赤が前回の緑を無効化する規定は「一度通ったコミット」が「いま通るコミット」に化けるのを防いでおり、そこを緩めると窓が開く。両方向（据え置く / 無効化する）を検査で同時に固定した。据え置きは記録ファイルの byte 一致で測る（状態の値だけを見る検査では、実測時刻や suite 一覧の書き換えを見逃す）
- 記録の `--suites` が受け取るのは「**通った** suite」であることを、記録スクリプトの `--help` にも明記した。消費側はこの値を「検証済み」として報告に出すため、実行はしたが skip / 赤だった suite を混ぜると、未検証のものが検証済みとして載る。ランナー側の実装は以前から通ったものだけを渡していたが、説明が「実際に何を実行したのか」となっており、説明どおりに値を作った第三の呼び出し側が未検証の suite を検証済みとして記録できる状態だった。あわせて「`SUITES=` が空であることと部分実行でないことが同値」という不変条件を記録形式の性質としては述べないようにした — それはランナーの呼び出し方から従う性質であって記録スクリプトが強制するものではなく、消費側も値が無い場合の表示を持っている
- 検証スイートの fixture 側の欠陥を 2 件直した。作業ツリーの汚れ（`DIRTY`）を解釈できない記録を判定不能にする 3 件の検査は、fixture がゲート結果（`STATUS`）の行を持たないために、`DIRTY` の許容値判定ではなくその手前の `STATUS` の許容値判定で落ちていた（`DIRTY` 側の受け皿を削除しても 3 件とも緑のまま = 検出力ゼロ）。fixture へ全件緑の状態を入れて、ラベルどおりの経路を測るようにし、落ちた理由まで照合するようにした。もう 1 件は、分岐（`divergent`）の fixture の見出しとラベルが原因を「別セッションが push した」と断定していたもので、緑の出力行としてそのまま表示される。分類は正しく原因は複数ありうるので、原因を断定しない文言へ直した（照合スクリプト側のコメントにも同じ断定が残っていたので揃えた）

### 修正

- AC 照合ゲートのスキルにあった関連文書（スコープ外発見の三分岐の原則文書）へのリンクが 1 階層不足で存在しないパスを指していたのを修正した（上記ゲートの導入で検出）
- Multi-CLI レビューで、捕捉結果がレビュー本文を含まないまま完了扱いになる問題を修正した。アダプタは CLI が stdout へ出した最終出力だけを捕捉するため、サブ CLI がレビュー本文をセッション途中のターンへ出力すると、前置き・メタ記述 1 段落だけが `Status: complete` の成果物として保存され、統合レポート上は「指摘ゼロの完了」と読めてしまっていた（Claude Code で観測）。4 アダプタ（Claude Code / Codex / Copilot / Grok）の review タスクは、捕捉結果がレビューの実体行 — 重大度ラベル行（`Critical: 0` 等の件数・明示ゼロ報告と `- Suggestion: …` 等の指摘行）・ゼロ件報告行（「指摘なし」等）・重大度見出し配下の指摘 bullet — を 1 行も含まない場合に、その結果を INCOMPLETE 成果物へ降格して非 0 終了するようになった（捕捉できた出力と拒否理由は成果物に保全する。判定は行単位で、コードフェンス内のテンプレート引用と「前のターンで報告済み」等の参照行は実体行に数えず、見出し行単独・コロン後が空のラベル・bullet を持たないラベル+散文（CLI エラー文の形）も受理しない。件数の数値は直後が行末・`/` 区切り・「件」のときだけ件数と認め、`Warning: 401 <エラー文>` や `Critical: 0-day <散文>` を件数と誤認しない。参照の除外は行単位のみで、弱い参照注記付きのゼロ報告（`Critical: 0 …（前述の観点は確認済み）`）は受理される。フェンスは開始・閉じともインデント 3 以下の行だけを認め、閉じはさらに同種・同長以上・フェンス文字列の後が空白のみの行に限る。フェンスが閉じないまま終わる出力は全文のどこかに件数・ゼロ報告・ラベル付き指摘の行があるときだけ受理する）。あわせて統合レポートの CRITICAL 判定を受理ゲートの語彙と揃えた: 行頭の明示ゼロ行（`Critical: 0`・`Critical: 0 / Warning: 0 / …`・`Critical: 0 件`・`Critical: none` 等のゼロ語形）を Critical 検出から除外し（`CRITICAL: 0-day …` のような 0 始まりの実指摘は検出を維持）、Critical 見出し配下の「指摘なし」「指摘事項なし」箇条書きを空所見として扱うようにした。契約は一本化してある: 唯一件数サマリ節を持たなかった comprehensive-review の観点テンプレートに「指摘ゼロ時も `Critical: 0 / Warning: 0 / Suggestion: 0`（または「指摘なし」）を独立行で必ず出力する」を追記し、review のプロンプト実行境界にも「捕捉されるのは最終メッセージのみ・レビュー全文をそこへ含める（参照・要約で代替しない）・受理には上記いずれかの実体行が必要・レポート全文をコードフェンスで包まない」を明記した。統合レポートの INCOMPLETE 見出しの文言も「失敗・タイムアウト・結果拒否」を区別しない中立な表現に改めた

## [0.60.0] - 2026-08-26

### 追加

- マージ直前に「リモート先端 == ゲート実測対象」を機械照合する仕組みを追加した。ローカルで回した検証スイートの結果はその時点の特定コミットに対する実測であり、実測とマージのあいだにリモートが進んでいると squash merge は未実測のコミットまで畳み込む。`scripts/record-gate-head.sh` がゲートの結果（通過 / 失敗）と実測対象（HEAD・作業ツリーの汚れ・実行モード）を git ディレクトリ配下へ記録し（**記録はプロジェクトの検証スイートから呼び出して有効化する**。呼ばない限り照合は判定不能を返し続ける）、`scripts/check-merge-freshness.sh` がマージ直前にリモート先端と照合する。一致は無出力の exit 0、不一致は exit 1 でマージを止め、関係を「実測後に自分が push した」「未 push を測っている」「別セッションが push した（分岐）」「手元では判定できない」に分類して次の一手を示す。記録が無い・汚れた木で測った・直近のゲートが赤い・記録の内容を信頼できない場合は判定不能（exit 2）として**マージは止めずに報告する** — 記録の仕組みを持たないプロジェクトで無条件に止めると検査ごと迂回されるため、「黙って緑を返さない」ことを最低線にしている。比較の材料には API が返すブランチ先端の値を使い、remote-tracking ref は使わない（前回 fetch 時点のスナップショットなので、fetch を忘れた回に「古い先端 == 古い実測対象」で一致してしまう）。ゲートが赤かった回・ゲート実行中に HEAD が動いた回は、緑の記録を残さない（前者は記録を無効化し、後者は記録しない）
- 上の照合を `/close-issue` の手順へ組み込み、完了報告にゲート実測鮮度の欄を追加した。既存の `--match-head-commit` とは守る窓が違う（あちらは受け入れ条件の照合**後**に追加 push された内容、こちらはゲート実測**後**にリモートが先行していた場合。ブランチ先端はそのドリフトの後に読まれるため後者からは見えない）
- 別のセッションが作ったブランチを引き取って作業する場合の注意を `docs-template/05-operations/deployment/git-workflow.md` に追加した。生成元のセッションがまだ動いている可能性・コミットとPR本文のセッションフッタによる識別・`--force-with-lease` での送信・方針が競合したときに force-push で押し切らず相手のコミットの上に積むこと

## [0.59.0] - 2026-08-25

### 変更

- `/retrospective` の「提案の閾値」に、提案を提示する**前**に起票先リポジトリの既存 Issue 検索まで済ませることを明記した。判断の正本は従来どおり「起票前の既存確認」節にあり、閾値側はそこへ送る記述に留めている。あわせて、同節と出力形式に既にあった 4 つの規定 — 確認は提示前に行うこと、確認自体を実行できなかった場合は「重複なし」と扱わないこと、ヒットした Issue は本文を全文読むこと、提案の方針・制約に矛盾する場合は方針変更提案として明示するか取り下げること — にも静的検査の針を追加した（従来は節の見出しと検索コマンドだけが固定されており、これらは削除しても検査が緑のまま通っていた）。追加した針は変異注入でそれぞれ検出に効くことを実測している

## [0.58.1] - 2026-08-25

### 修正

- 同梱resourceを使うskillは、その呼び出しで読み込んだplugin rootを一度だけ解決して実行中に固定するよう統一した。cacheや旧インストール領域から別versionを選び直すfallbackを禁止し、開始時rootが消失・不整合になった場合はplugin更新後のskill再呼び出しを案内して停止する。live全skillの契約一致に加え、契約marker欠落・cache再探索・別version fallbackのnegative controlを回帰検査へ追加した

## [0.58.0] - 2026-08-25

### 追加

- プロジェクト文書のリリース表が実体からずれることを検出する回帰ゲート（`tests/roadmap-release-facts/`）を追加した。表に載る版と日付が CHANGELOG の実体と一致することを照合し、一致しない版・存在しない版があれば赤にする。版を含むのに「版 + 日付」として解析できない行が 1 行でもあれば、他の行が拾えていても赤にする（解析漏れを未検査のまま通さない）。あわせて、表の中に「いまここ」を指す現在値マーカー（`←` / `<-` / `現行` / `現在` / `最新`）が書かれていれば赤にする — リリースのたびに追従が要る＝必ず腐る書き方であり、現行版の正本は `plugin.json` の `version` と CHANGELOG 先頭の版見出し（両者の一致は既存の changelog-version suite が検査する）。検査域は「リリース表の節にある最初のコードフェンス」に限り、節の終端はフェンス外の任意見出しで判定する。節にフェンスが 2 つ以上あるときは、どれが表か決められないので赤にする。節見出しやフェンスの書式を変えて抽出が 0 件になった場合も、空振りしたまま緑にせず赤にする（fail-closed）。マーカーの検出範囲は表の中に限るため、マーカーを禁止する規定文そのものは赤にならない
- 上のゲートの検出力を隔離 fixture への変異注入で実測する `tests/roadmap-release-facts-selftest/` を追加した。日付のズレ・不在版・現在値マーカーとその言い換え・1 行だけの書式破損・節見出しやフェンスの変更による抽出 0 件・節内の複数フェンス・CHANGELOG 欠落（配布ミラー用のレイアウトで直下の別 CHANGELOG に置き換わる形を含む）が赤になること、および文書不在時の skip・検出範囲外の記述・上位レベル見出しで始まる次章のフェンスが緑のままであることを固定する

### 変更

- 公開同期の収束周回で、直前の全件 green と同一 tree なら再実行を省略し、CHANGELOG footer リンク行だけの差分なら changelog 系 4 suite で充足できる契約を追加した。他ファイル・本文変更・dirty・判定不能は従来どおり全件実行へ倒す。縮退セットは各 `verify.sh` を `&&` で連ねず `run-all.sh` へ名指しで渡し、サマリー行の `failed=0 skipped=0 not-run=0` を要求する — ネットワーク不達や一時領域不可で「検査を 1 件も実行せずに正常終了」する suite があり、連鎖ではそれを成功と区別できないためである。footer リンク行の判定は行末まで固定し、URL の後ろに任意の文字列を積んだ行や、差分ヘッダに化ける本文行（削除行の `-- `・追加行の `++ `）が混じった場合は全件実行へ倒す。全件 green の SHA は作業ツリーがクリーンな時点でだけ記録し、判定へ渡す値は 40 桁の commit SHA に限る（動く ref は tree 比較を自明に真にして、suite を 1 本も実行しないまま再利用判定を通せてしまう）。tree 同一性が担保するのはリポジトリ内の検査入力だけで、公開タグを参照する suite の判定材料は含まない。`tests/sync-sha-contract/` の実 Git fixture が同一 tree・footer-only・fail-closed の境界を固定し、判定器を欺きにいく入力（混在差分・行末の追記・ヘッダに化ける本文行・動く ref）も赤で固定する

## [0.57.0] - 2026-08-25

### 変更

- `/retrospective` の起票フローに、提案を提示する**前**の既存確認を必須ステップとして追加した。まず起票先を確定し（開発元〔SSOT〕リポジトリで作業している場合、ツール群自体の改善は配布ミラーではなくそちらへ。SSOT へ到達できない利用者は手元の配布元リポジトリへ起票してよい）、手戻りを実測した導入先リポジトリの知見ストア（ACE Playbook。既定パスに無ければ実配置を検索して確定し、既定パスの不在だけで「未導入」と結論しない）の grep と、起票先の既存 Issue の検索（state を絞らず、取得上限の打ち切りを避けるため `--limit` を明示）で重複を確認する。重複していた提案は、恒久対策の Issue が既にあれば新規起票ではなくその Issue への再発コメント追記（closed なら reopen か regression Issue の起票）へ切り替え、知見としては既知でも対策 Issue が無ければ既存エントリを参照した新規起票を行う。ヒットした open Issue は本文を全文読み、提案がその Issue の定める方針・制約に矛盾しないことも確認する。確認そのものを実行できなかった場合は「重複なし」と扱わない。提案の出力形式には、確認内容を書く `既存確認:` 行と `付与予定ラベル:` 行を追加し、必須欄の列挙と静的検査もそれに合わせた
- `/retrospective` の起票コマンドは、種別・優先度ラベルの実在確認付き付与を行う `/create-issue` を（推奨ではなく）**既定**とした。素の `gh issue create` は fallback で、そのままではラベルが付かないため、`/create-issue` のラベル決定手順（実在確認 → 存在するものだけ付与 → 省略分は理由付きで報告）を参照して `--label` を明示する形へコマンド例ごと改めた

## [0.56.0] - 2026-08-25

### 追加

- fix ループの**部分再検証**を標準手順として明文化した。同じ PR で全観点のフルレビューを 1 度通過した後の fix commit は、単一観点の指摘に閉じている場合に限り、その観点だけの限定再実行（`multi-review.sh --perspective <観点名>` / シム経由は `codex-review.sh --reviewers <観点名>`）で再検証してよい。ブロック観点の Critical を修正した場合・修正が複数観点にまたがる場合・レビュー対象 diff の土台が変わった場合はフル再実行とし、部分再検証後の統合レポートは再実行観点だけを含むため「全観点の最新判定」として読まないこと、`CRITICAL_BLOCK` / `CRITICAL_NONBLOCK` マーカーを立てた観点は必ず再実行セットに含めて解消を実測することを整合ルールとして定めた。正本は `docs-template/05-operations/deployment/multi-cli-review-orchestration.md` の新設節で、`skills/multi-review/SKILL.md`（手順 3-6）・`docs-template/05-operations/deployment/self-review.md`・`docs-template/05-operations/deployment/git-workflow.md` から導線を張った

## [0.55.0] - 2026-08-24

### 追加

- 自動振り返りの実行契約を応答生成前に渡す `UserPromptSubmit` hook を追加した。hook は `additionalContext` だけを返し、表示用の Feedback / Warning を生成しないため、通常の応答では内部の継続指示全文が会話へ露出しない。`RETROSPECTIVE_MODE=ask` は実施前確認の契約を同じ経路で注入し、`off` とその別名は無音で自動発火を止める

### 変更

- 既存の `Stop` hook を、自動振り返りの主経路から**実行漏れ時だけの fallback**へ変更した。最初の応答に振り返り結果があれば無音で終了し、結果が無い場合だけ従来の継続プロンプトを 1 回返す。これにより自動振り返りを既定の必須動作として維持しながら、通常時の「フックからのフィードバック」表示と追加ターンをなくした。runtime fixture は事前注入の表示用フィールド非存在、ask / off、Stop fallback、再入停止を固定し、mutation self-test は事前注入の登録欠落・表示用 Warning 混入・モードガード破壊を検出する

## [0.54.0] - 2026-08-24

### 追加

- セルフレビューに **「レビュー起動から全応答の到着まで作業ツリーを凍結する」規定**を追加した（`docs-template/05-operations/deployment/git-workflow.md` のステップ5）。従来の read-only 規定が縛るのはレビュー用サブエージェント**側**の書き込みだけで、**オーケストレータ（親）が読解中の作業ツリーを書き換える**経路は塞がっていなかった。実測では、応答が揃う前に修正を始めた結果、起動した全エージェントが「レビュー中にファイルが変わった」と報告し、既に解消済みの指摘が返り、一時的にしか存在しない壊れた状態が欠陥として報告された。凍結を解く条件を「起動した全エージェントが終端（応答・失敗・タイムアウトのいずれか）に達すること」と定め（「そろそろ終わっただろう」という体感で解除しない。打ち切ったエージェントは「指摘なし」ではなく「未確認」として数える）、凍結の対象を追跡ファイルと未追跡（非 ignore）ファイルに限り、オーケストレータ経由のレビュー（`multi-review` は `multi-agent.sh` へ委譲する薄いラッパー）は実行前後のスナップショット差で結果を破棄できるが、途中で戻した変更と `.gitignore` 済みパスへの書き込みは見えず、ホストのサブエージェントにはその機械検査自体が無いこと、並行したい場合は `git diff <SHA>` / `git show <SHA>:<path>` で固定 SHA を読ませること（凍結の緩和であって代替ではない）を併記している
- 消費側の `skills/multi-review/SKILL.md` も同じ終端条件へ揃え、`docs-template/05-operations/deployment/self-review.md` は規定を再掲せず正本へ導線を張った。手順書の契約は新設した `tests/review-freeze-contract/` が固定文言で押さえる — 規定本体は git-workflow.md のステップ5 の節を切り出してから照合する（同じ文が別の節へ散っただけで緑になると、実際に読まれる場所から規定が消えても検出できないため）。同文書内の参照ポインタと消費側 2 文書は、それぞれの節または全文で照合する。一時領域も git も要らない静的検査で skip 経路を持たないため、既存の実行時 suite へ同居させず独立させている（実行時 suite が一時領域不足で skip すると、同居した静的検査の結果までランナーの報告から消える）

### 修正

- リリース要否判定ゲートの検出力 selftest（`tests/release-required-selftest/`）に、判定材料の**鮮度**を守る契約を追加した。(1) 公開側 clone のローカル main が origin/main より遅れていても、`--fetch` 時は origin main + tags を取得したうえで **origin/main の log を基点に** pull 済みと同じ判定を返し、clone 後に origin へ打たれたタグも取得すること（並行作業が push した同期コミットを取りこぼし、1 世代前の基点から「リリースが必要」と誤報する fail-open の防止）。(2) 判定元リポジトリの HEAD が origin/develop より遅れていたら検査不能（exit 2）で中断し、遅れ commit 数を機械可読で報告すること（stale なブランチ上でリリース準備を始めて並行作業と重複させない）。(3) fetch の失敗や、origin remote が在るのに remote-tracking ref を解決できない配置（default branch 改名・single-branch clone 等）は、HEAD へ静かに fallback せず検査不能として中断すること。いずれも意図的に遅らせた clone / ブランチを実入力の fixture として構築し（修正前のスクリプトはこの fixture で誤判定・素通りすることを開発時に実測）、修正後の正判定・中断を suite が固定する

## [0.53.0] - 2026-08-24

### 追加

- ワークフローの段を変更規模で分ける **tier 判定** `scripts/workflow-tier.sh` を追加した。`git diff --name-only` から導出し、**上から順に評価して最初に一致した tier を採る**（1: 配布・リリースへ影響する path を含む = フル / 2: 変更が `.md` のみ = 軽量 / 3: それ以外 = 標準）。判定を機械側へ置くのが要点で、`docs-template/05-operations/DEPLOYMENT.md` §主要ステップ には規則だけを書き、パターンの実効値は `--list-rules` が出す。フルの判定 path は既定でツールキット同梱物の形に合わせてあり、導入先プロジェクトは `WORKFLOW_TIER_FULL_PATTERNS` に自プロジェクトの配布・リリース成果物を与えて置き換える
- `skills/spec-driven/SKILL.md` のモード判定を tier 判定へ接続した。従来は「軽微なタスクは軽量モードを**宣言する**」という自己申告制で、宣言し忘れれば全タスクが標準モードを通っていた。着手時点はまだ差分が無いため予定 path を渡す暫定判定になるが、**PR を出す前の確定判定（引数なし実行）が拘束する**（暫定を追認しない）

### 変更

- **ワークフローの段の正本を `docs-template/05-operations/DEPLOYMENT.md` §主要ステップ に定めた。** `docs-template/MASTER.md` と `docs-template/05-operations/deployment/git-workflow.md` は段を書き写さず参照する。写しはそれぞれ独立に腐るため、同じワークフローが文書ごとに違う段数で書かれる状態になっていた。段の**数**の記載は本文から外し、`docs-template/05-operations/deployment/git-workflow.md` の「ステップN」は段の ID として維持している（多数の文書・スキルが参照するため）。`docs-template/05-operations/deployment/workflow-principles.md` の TodoWrite チェックリストは、段より細かいタスク分解として**意図的に残す**（その番号が段番号ではないことを同ファイルへ明記した）
- tier が他の規則を免除しないことを明記した。配布対象を変更した回の CHANGELOG 記載や、テストを触った回の全件実行のように、完了の定義が tier と独立に課す要求は残る。レビューの**深さ**（どのレビュアーを何本回すか）も別の軸で、導入先プロジェクトがレビュー深度の判定スクリプトを持つならそちらが決める（この種のスクリプトはツールキットには同梱していない）。2 つを同じ表へ混ぜると、同じ変更に対してどちらが支配するのか読めなくなる
- 「フルオート 10 ステップの step 10」という参照を、番号に依存しない表現へ置き換えた（`skills/merge-cleanup/SKILL.md` / `docs-template/05-operations/deployment/git-workflow.md` / `tests/skill-frontmatter/verify.sh`）。参照先 `docs-template/05-operations/deployment/workflow-principles.md` のチェックリストは項番 10 が `/merge-cleanup` で**番号自体は正しかった**が、総数「10 ステップ」が実体と食い違っていた（チェックリストは 12 項目）。総数を書かずに済む表現へ寄せている

### 修正

- `skills/ace-refine/SKILL.md` に **archive へ追記する前の共通規則**（R3-0）を追加し、保全済み ID へ原文を再コピーしない分岐を明文化した。長大エントリの圧縮は原文を archive へ残したまま live に要約を置くため、live と archive の双方に同じエントリ ID が在るのが正常な状態で、そこへ手順どおり verbatim コピーを足すと同一アンカーが 2 つできる。アンカーは先勝ちなので後から足したブロックへは到達できず、着地だけが静かに分裂していた
- 併せてアーカイブ保全の検証を「存在（≥1）」から「一意（=1）」へ変えた（stale のアーカイブ・圧縮・統合・コミット前の一括検証のすべて）。存在だけを見る検証が防げるのは書き込み失敗だけで、重複していても真を返すため分裂した archive を緑のまま通していた。回帰は `tests/ace-refine/` が節スコープの固定文言検査で押さえる（同じ一文をハードルール節へ書き写すと文書全体 grep では検出力が消えるため、節を切り出してから照合する）

## [0.52.0] - 2026-08-24

### 変更

- 回帰テストランナー `tests/run-all.sh` の**既定を高速モードへ変えた**。引数なしで実行すると、`-selftest` で終わり**かつ対になる本体 suite が実在する** suite（ゲート本体の検出力を変異注入で実測するもの）を除外して走る。除外境界は従来の高速モードと同じで、対を持たない `-selftest` は引き続き実行される。1 つの変更でランナーを何度も回す運用では、この待ち時間が変更のたびに積み上がっていた（開発リポジトリでの実測: 登録 88 suite の全件が 600 秒、既定の高速モードが 251 秒。全件を先に測ったぶん、キャッシュ温度の差は高速側に有利へ働いている）
- **全件実行は `FF_RUN_ALL_FULL=1` の明示指定になった。** 除外される suite には、環境都合の skip を fail-closed で赤にする必須名簿掲載のものが含まれる。除外は skip とは別勘定なのでその保護も効かない — したがってリリース前・公開同期前は全件実行を必須とする運用を配布ドキュメントへ明記した
- **明示引数で suite を名指しした実行は、名指ししたものを走らせるようになった。** 従来は高速モードが明示引数にも掛かり、`-selftest` を名指しすると警告だけ出て何も実行されない形だった。除外を掛けたい場合は `FF_RUN_ALL_FAST=1` を明示する
- `FF_RUN_ALL_FAST` は後方互換の入口として残る。`1` は高速モード（既定と同じ）、**`0` は「明示的に高速モードでない」= 全件実行**として扱う（既定変更より前に `0` を設定して全件実行を意図していた呼び出し側の検査が、既定の変更で黙って減らないようにするため）。`FF_RUN_ALL_FULL=1` と `FF_RUN_ALL_FAST=1` の同時指定、および両変数の解釈できない値は 1 行警告のうえ全件実行で続行する（終了コードは変えない）

## [0.51.0] - 2026-08-24

### 変更

- ACE の stale 既定（`ACE_REUSE_STALE_DAYS`）を 90 日から **30 日**へ短縮した。この閾値は「最終 git 参照からの経過」だけでなく「**エントリ作成からの経過**」にも適用されるため、**Playbook の運用開始から閾値日数が経つまでアーカイブ候補が構造的に 0 件**になる。運用を始めて日が浅いプロジェクトでは、旧既定 90 日はアーカイブというレバーそのものを無効化していた。`skills/ace-refine/SKILL.md` の閾値表、`docs-template/05-operations/deployment/ace-cycle.md`、`docs-template/scripts/ace/README.md`、`docs-template/08-knowledge/PLAYBOOK.md` に、この閾値が作成日側にも効くことを明記した（従来は「参照が無い日数」とだけ読める記述だった）
- **候補件数を報告するレポートが 2 つあり述語が違う**点を運用ドキュメントで明示した。`ace-reuse-report` の候補は active・作成日フロア・参照フロアだけで判定するが、実際にアーカイブする `/ace-refine` は**さらに `helpful === 0` の積集合**を取る。**余裕の見積もりに使えるのは後者だけ**で、前者は母数である
- `skills/ace-curate/SKILL.md` の評価ゲートに**新規性バー**を追加した。判定は「**読者が取る実行可能なアクションが既存エントリと同一か**」で行う（`/ace-refine` の統合判定と同じ基準）。同一なら新規追加せず `Helpful` を +1 する。追記件数の上限は設けない。件数を減らせるのはアーカイブと統合の 2 つだが、アーカイブの供給は上記の積集合に限られる一方で流入は curate のたびに発生するため、均衡は入口側でしか作れない

## [0.50.0] - 2026-08-23

### 追加

- テストパターンガイド（`docs-template/.github/skills/test-patterns/`）と Git Workflow テンプレート（`docs-template/05-operations/deployment/git-workflow.md`）へ、「**RED を観測する前に、実プロセスを起動するテストの宛先を確認する**」手順を追加した。TDD の RED 観測は検査対象が機能していない状態でテストを走らせることなので、実プロセス・実バイナリ・外部サービスを起動するテストでは、その瞬間だけガードが存在せず、破壊的なテストデータが**コマンドの既定の宛先**へ素通しで到達する（報告元の運用で実測: 読み取り専用ガードの RED 観測中に、既定宛先が本番のコマンド経由で DELETE が本番 DB へ届いた）。「気をつける」ではなく確認する対象（接続先フラグ・環境変数・エンドポイント）を名指しするチェックリストとして追加し、宛先をローカルへ明示した理由はテストの doc コメントへ残す形にした。注入した偽の依存だけで完結するユニットテストは対象外
- Multi-CLI Agent が、`--base` の裸のブランチ名が指す**ローカル** ref の後退でレビュー diff が汚染される形を、プラン表示の前に混入件数つきで警告するようになった。ブランチを `origin/<branch>` の先端から切ったのにローカル base が古いと、三点比較の merge-base がずれ、他ブランチのマージ済みコミットが diff へ混入して指摘の宛先が「自分の差分に無いファイル」になる（報告元の運用で実測）。判定は behind の数ではなく **merge-base の比較**で行う — 「pull していないローカル base から切った」だけの形は behind でも混入ゼロで、そこへ警告すると最も普通の運用が常時ノイズになる（セルフレビューの実測反証を受けて述語を修正済み）。警告するのは base の diff を実際に使う実行（review / `--include-diff`）だけで、中断はしない（意図的にローカル base を使う運用を壊さない）。`origin/<branch>` が無い・比較が失敗する場合は黙って従来どおり動く。`--help` と運用ドキュメントに「裸のブランチ名はローカル ref を先に見る」ことを明記した

### 削除

- Multi-CLI Agent から gemini-cli サポートを削除した（本プロジェクトでは未使用のため）。登録 CLI は claude-code / codex-cli / copilot-cli / grok-cli の 4 つになる。gemini が持っていた観点は廃止せず再配置した — review の security-analysis と explore の pattern-discovery は grok-cli へ、review の comment-analysis は claude-code へ、implement の documentation は codex-cli へ。`minimize_cost` の振替先は free-tier の消滅に伴い flat-rate（grok-cli）へ移り、振替先へ観点が集中したときの逐次実行とプラン警告も flat-rate を対象に追随する。`scripts/adapters/gemini-cli-adapter.sh` と配布ドキュメント `docs-template/05-operations/deployment/gemini-cli-reviewer.md` は撤去

### 修正

- Multi-CLI Agent（`scripts/multi-agent.sh` のアダプタ群）がレビュー/実装プロンプトを CLI の**引数として**渡していたのを、stdin（または CLI のファイル渡しオプション）経由へ変更した。diff 込みのプロンプトは数百 KB になりうるため、引数渡しは Windows / Git Bash のコマンドライン長上限（CreateProcess 約 32KB）を超えた時点で npm shim の node 起動が「Argument list too long」の exit 126 になり、全 CLI が同時に落ちる（codex-cli / copilot-cli で同一 stderr を実測）。経路は CLI ごとに実測して選定した — codex は `exec -`（stdin から読む）、claude は `-p` + stdin、copilot は `-p ""` + stdin（**非空の `-p` は stdin を無視する**実測があるため空文字固定）、grok は stdin を読まないため専用の `--prompt-file`、gemini は `-p` の「stdin 入力へ追記」というドキュメント仕様に基づき短い固定文 + stdin（この gemini 経路は本リリース内の gemini-cli サポート削除で撤去済み — §削除 参照）。タイムアウトラッパーには stdin ファイル注入の口（`--stdin-file`）を追加した — 有限の通常ファイルは必ず EOF に到達するため、過去に塞いだ「stdin 待ちハング」は再発しない。プロンプト本文が argv へ戻る退行は `tests/adapter-prompt-guard/` の負の検査で固定した
- クローズ前ゲートスキル（`skills/close-issue/`）の手順 1 が提示する Refs 参照抽出の awk が、スキル読み込み時の引数展開で壊れる問題を修正した。ホストはスキル本文中の `$ARGUMENTS` に加えて**裸のドル記号 + 0** も引数値へ置換する（実測で確認）。awk の現在行参照がまさにこの形だったため、読み込まれた手順では走査対象が PR 本文から定数文字列に化け、参照 0 件・終了コード 0 のまま closing keyword 抵触検査が丸ごとスキップされる fail-open になっていた。現在行参照を、意味が同一で置換に拾われない `$(0)` へ退避し、抽出が実際に参照を取り出すことを SKILL.md からの抽出→実行の機能検査（`tests/closing-keyword-guard/`）として固定した
- 同型の混入を止める静的検査を `tests/skill-bash-blocks/` に追加した。全スキル本文とスラッシュコマンド本文（存在する checkout のみ）の**全文**から、裸のドル記号 + 0（braced 形含む）を行番号付きで検出する。置換はコードブロックの内外・言語タグ・コメント行のいずれにも依存しないため、ブロック抽出をせず全行を見る。ドル記号 + 1〜9 は置換されないことを実測したうえで対象外とし、その根拠と検出器の検出力（違反 fixture の期待行一致・変異注入で赤）を検査自身の自己検証として残してある

## [0.49.0] - 2026-08-23

### 追加

- 起票スキル（`skills/create-issue/`）の受け入れ条件の粒度チェックに「具体値の出所が確認されているか」を追加した。受け入れ条件に終了コード・HTTP ステータス・エラーコードなどの**具体値**を書く場合に限り発動し、その値の出所で 3 通りに書き分けることを求める — **既存実装の契約**を指す値はシナリオと値の対応まで確認して引用する、**これから定める新しい契約**は根拠（設計判断・既存の並び・仕様文書）を 1 行添えれば具体値のまま書いてよい、**どちらでもない値**は数値を書かず「拒否されること」のように挙動で書く。報告元の運用では、受け入れ条件が「exit 2 で拒否されること」と書いていたのに対し、対象 CLI の確立された契約は「引数の誤りが 2 / 入力の不正が 1」で、実際の挙動は exit 1 だった — **実装が正しく、受け入れ条件の数字の方が誤り**という形である。これを額面どおり「未達」と判定すると、正しく動いている終了コード契約を書き換える修正に向かい、同じ契約を共有する別の呼び出し側を壊す。確認の水準も項目内で明示した: 終了コードを列挙する検索は候補出しであって確認ではなく（別経路の値を掴む）、既定はその分岐に入ることをコードで読み、読み切れないときだけ実際に実行して終了コードを取るところまでを求める。判定結果の報告例にも、出所が未確認の具体値を 3 通りの書き分けへ誘導する形を足してある
- refine スキル（`skills/refine-issue/`）が起票スキルの項目をどう受けたかを示す対応表に、上の新項目を「非継承」として記載した。どちらも書く値・書く対象の出所を着手前に確定させることを求める項目で、その確定の責務は起票ゲート側にあり、refine は既に立った Issue の記述の曖昧さを扱うためである（非継承の理由は、項目名も件数も書かない形「表で『非継承』としている項目は、いずれも書く値・書く対象の出所を着手前に確定させることを求めるもの」へ書き換えた。項目名を散文へ複製すると、機械照合の外に置かれた複製だけが古くなるため）。両スキルの項目リストの同期は既存のドリフト検査が集合比較で見ており、片方だけを更新すると赤くなる
- Git Workflow のテンプレート文書（`docs-template/05-operations/deployment/git-workflow.md`）の実装ステップへ、「先行タスクの interface を後続タスクへ渡すとき」の運用注意を追加した。1 つの Issue を複数タスクへ分割してサブエージェントへ順に渡す進め方では、後続タスクへの指示文に先行タスクが作った関数・型の interface を書き写すことになるが、計画時点で書いた下書きは先行タスクのレビュー対応で変わった API を知らない。型シグネチャは「何を返すか」という形しか語らず「それが何を意味するか」は語らないため（`Promise<string>` は md5 でもファイルパスでも ID でも同じ形をしている）、汎用型に意味の注釈を添えるなら `export` 行だけでなく `return` 文まで辿って引用し（検索は候補出しであって確認ではない。分岐が複数あれば各分岐、別関数へ委譲していればその先まで読む）、確認していないなら注釈を付けない。報告元の運用では、シグネチャ自体は実コードから採ったうえで型だけを見て「string なので md5 だろう」と推測した注釈を添え、実際は出力パスを返していた（戻り値が下流で使われていなかったため、実害は訂正注記 1 つで済んでいる）

## [0.48.0] - 2026-08-23

### 変更

- 固定文字列の針だけで組んである静的な契約テスト（`tests/closing-keyword-guard/`・`tests/out-of-scope-routing/`・`tests/out-of-scope-decision/`・`tests/issue-label-contract/`・`tests/ace-line-budget-docs/`・`tests/sync-sha-contract/`）に、実行した検査の総数を固定するガードを追加した。この型のテストは、検査行そのものが消える侵食に無防備で、残った検査が全部通れば「全 N 件 pass」と報告して緑のまま素通りする — 針を 1 本削れば、そのファイルが守っていた契約は誰にも見張られなくなるのに、テストは何も言わない。同型のガードは一部のテストには既にあったが、既存の針型テストには無く、どれに要るのかの基準も文書化されていなかった。各テストは冒頭で期待する検査数を宣言し、末尾で実際に実行した数と突き合わせる。比較は**全検査成功ランに限って**行う — 失敗経路が後続の検査を飛ばすテストがあり、無条件に比べると既に赤いランへ理由の違う失敗をもう 1 件積んでしまうため。したがってこのガードが拾うのは検査の削除・スキップで、検査の中身を反転させる（失敗分岐を成功にする）改変は範囲外である。期待値の宣言には、そのテスト固有の増減要因（キーワード一覧の件数・fixture の表の行・針配列の要素）を更新箇所として併記した
- 上のガードは主張ではなく実測で入れてある。対象の各テストについて、針 1 本（`contains` 呼び出し 1 件・行継続を含む）を落とした複製を実行し、いずれも総数の不一致で赤くなることを確認した。適用しなかった型と理由も併せて残してある — 走査対象の集合から件数が決まるテスト（件数は実体から導出すべきで、固定値は放っておくと腐る）、対になるテストが外側から総数を既に縛っているもの、配置や実行環境によって実行検査数が変わるもの。期待値は配置によって変わってはならないため、片方の配置でしか存在しないファイルを見るテストは、実行検査数が配置で変わらないことを確認したうえで入れている。該当する形は 3 つあり、いずれも期待値を配置ごとに分ける必要がない — 検査を 1 件も実行しないままスキップして終わるもの、検査対象が欠けている配置では検査を始める前に中断するもの（その配置では実行対象外）、対象集合の解決が配置の違いを吸収して両方で同数を見るもの
- プロンプト生成ガードの回帰テスト（`tests/adapter-prompt-guard/`）を、実行環境の設定に左右されない形へ強化した。このテストはプロンプト組み立て関数をプロセス内で直接呼ぶ経路を持ち、そこでは利用者が export している diff 関連の環境変数（固定 diff ファイルのパス・staged diff の指定・implement タスクへの diff 同梱指定）をそのまま読んでいた。結果として「そのマシンでだけ赤い」状態が起こりうる — 実測では、既に存在しない diff ファイルのパスが環境に残っているだけで、テスト用リポジトリの diff ではなくそのパスを読みに行ってプロンプト生成そのものが失敗し、無関係な 8 件が同時に落ちる。呼び出し口で該当の変数を落とし、落ちていることを主張ではなく検査で固定した。変数ごとに針を置いた — 固定 diff ファイルのパスと staged 指定は「汚染された環境でもテスト用リポジトリの変更行がプロンプトへ載る」ことを見て、前者は囮の diff ファイルの内容が載らないこととも対にする。implement タスクへの diff 同梱指定は「本来無い diff 節が生えない」不在の側で固定する。囮マーカーの不在だけを見ないのは、漏れ方によっては diff が空になり、マーカーも当然入らないまま緑になるため — 載るべき行の存在の方が実効の針になる。検出力は実測で、変数を落とす 1 行を無効化すると 4 件がすべて赤くなること、無傷では緑であることを確認している
- 同テストのテスト用 git リポジトリが、利用者のグローバル / システムの git 設定（hook パス・テンプレートディレクトリ）を継承しないようにした。継承すると利用者環境の hook がテスト内の commit で実行され、失敗したときにテストの文脈を持たない git エラーで中断する。遮断が効いていること自体も検査で固定する（設定の出自がテスト用リポジトリ自身の設定ファイル以外に無いことを見る）。この遮断は比較的新しい git の環境変数に依るため、古い git では継承したまま緑になるのではなく、理由を名指しして赤くなる
- 同テストのパイプ処理を、パイプが途中で閉じても静かに死なない形へ揃えた。行番号の抽出とプロンプト前半の切り出しは入力を読み切ってから判定する（途中で打ち切ると上流の書き込みがシグナルで死に、失敗の報告も末尾の要約も出ないままテストが終わる）。失敗時の診断出力も一度ファイルへ落としてから読む。あわせて、要約へ到達した失敗と途中中断を区別できるよう、中断時にだけ 1 行の文脈を残すようにした
- 同テストの一時ディレクトリ作成の判定を厳しくした。作成コマンドが成功を返しつつ標準エラーへ警告を出す環境では、受け取った文字列にその警告が混ざり、以後の操作が原因不明の失敗に化ける。ディレクトリとして実在することまで確かめてから使う。スキップ時の文言も、原因を read-only と断定しない形へ改めた（原因は書き込み不可だけではない）
- プロンプト生成ガードと、レビュー指摘の差分スコープ契約のテストを、環境都合で消えてはいけないスイートの名簿（`tests/run-all.sh`）へ登録した。どちらも他のスイートが見ていない実行時契約を単独で守っており、一時領域が無い環境で黙ってスキップされると、検証されない不変条件を抱えたまま全体が緑になる。スキップ条件は一時領域の有無だけなので、公開チェックアウト固有の明示許可は増えない
- 孤児トランスクリプト sweep の回帰テスト（`tests/sweep-orphan-transcripts/`）に、保護ガードの境界を 2 方向から縛る検査を追加した。従来この suite は「保護されるべきものが保護される」正例しか固定しておらず、**保護しすぎ**の方向（掃除機能が静かに無効化される）と、**どちらのガードで保護されたか**（保護の有無しか変わらないため既存の検査では区別できない）が空白のまま残っていた。埋めたのは 3 点。(1) `memory/` があっても中身が空なら保護理由にはならず、従来どおり孤児として回収されること — ここが「`memory/` ディレクトリが在るかどうか」だけの判定へ退行すると、`memory/` を持つだけの真の孤児が永久に残り、掃除そのものが機能しなくなる。(2) `memory/` の中がサブディレクトリだけでファイル等の実体を 1 つも含まない場合も同じ扱いであること（(1) とは「空」の作られ方が違うため別に固定する）。(3) 名前が現存パスへ解決でき、かつ空でない `memory/` も併せ持つ候補は、名前の生存判定が先に発火してその集計に 1 件だけ入り、`memory/` 保護の集計には入らないこと。この先勝ち順序は集計の内訳にしか現れないため、順序が入れ替わっても候補は依然として保護され、保護の有無を見る検査はすべて緑のまま通ってしまう
- 上記の期待値はテスト側に書き写さず、候補を 1 件足す前後の集計値の差分として実体から導く。検出力も実測している。(a) 空判定の結論だけを「常に空でない」へ倒す変異では (1) が赤くなる — テストは fail-fast なので実行はそこで止まり、(2) が単独で赤くなることは (1) のアサートを外した別の試行で確かめた。この変異は同時に自分自身が置いている実装アンカーとも一致しなくなるため、«実装がドリフトした» という理由でも赤くなる（振る舞いの検出器は (1)(2) の側であって変異の側ではない、と読むこと）。(b) 2 つのガードの評価順を入れ替える変異では (3) が赤くなり、その間ほかの保護検査は緑のままであること（＝順序の入れ替わりが従来は検出できなかったことの実証）を確認した。さらに (2) を (1) と別建てにした理由そのもの — 「空」の作られ方の違いを見る述語 — を落とす変異も置き、(2) だけが赤くなることを固定している。(a) の変異はあえて最小にしてある — ガードの入口ごと「`memory/` が在れば保護」へ差し替える形でも (1)(2) は赤くなるが、それは `memory/` を読めない場合の «判定不能» 経路まで同時に潰すため既存の別検査も巻き添えで赤くなり、新しい 2 件が本当に必要かを実測できなくなるため。あわせて、この suite にも実行された検査の総数を固定するガードを入れ、ケースが黙って実行されなくなる侵食を赤にする（`memory/` を読めなくする検査は root では成立しないためスキップされる。総数の期待値は実行ユーザーで分岐させ、固定値ひとつで root 実行が必ず赤くなる形を避けている）
- 同梱レビューラッパー（`scripts/templates/codex-review.sh`）が `multi-agent.sh` を解決できないときの診断に、**期待するパスの形**と**サイドカーに実際に記録されている値**を出すようにした。従来の文言は「サイドカーは在りますが、指す先に multi-agent.sh がありません」までしか言わず、記録値も見せていなかったため、`scripts/` を足すのか外すのかが判らず、新しい clone や worktree での設定ミスの解消に何往復もかかっていた（報告元の運用では、プラグインのバージョンディレクトリを記録した状態でこれを踏んでいる）。診断は `FF_DEV_TOOLKIT_ROOT` = プラグインルート（Skills が使う正規形）、サイドカー = toolkit の `scripts/` ディレクトリ（配置スクリプトが書く形）という**慣習上の正規形**を示したうえで、条件は「`multi-agent.sh` を含むディレクトリ、またはその親」であること、つまり**どちらの入口も両方の形を受け付ける**ことまで併記する。片側だけを案内すると、存在しない設定ミスの修正へ利用者を誘導することになるため、案内は必ず両形を示す。あわせて、**末尾に改行が無いサイドカーを受け付ける**ようにした。`read` は値を読み込んだうえで EOF により非 0 を返すため、その非 0 を「読めなかった」と同一視して空へ倒す実装では、`printf '%s'` や `echo -n`、改行を落とすエディタで手書きしたサイドカーが解決できず、しかも診断が「記録値: (empty)」と表示する — 中身は入っているのに、である。診断が最も要る手設定の場面で嘘をつく形だったので、解決側と診断側の両方で値を保持するようにした。読み取り権限が無い場合は空と書き分ける（`cat` も失敗する状況なので、案内すべき対処が違う）。この対称性は従来どのテストも通っていなかったので、サイドカーへプラグインルートを書いた場合の解決を `tests/review-wrapper-shim/` の常設検査として固定し、片側だけの補完へ戻す変更が赤くなるようにした
- 使えないサイドカーが `FF_DEV_TOOLKIT_ROOT` に**覆い隠される**状態を告知するようにした。この環境変数を export したシェルでは壊れたサイドカーがあっても成功するため、「サイドカーは正しい」と誤って結論し、環境変数の無い次のシェル（= 実際の運用や CI）で初めて失敗する、という誤診が報告されている。環境変数で解決したときにサイドカーが使える toolkit を指していなければ、記録値・期待するパスの形・配置スクリプトの再実行を案内する警告を出す。**告知であって上書きではないので終了コードは変えず、レビューはそのまま走る** — 環境変数がサイドカーに勝つのは、toolkit を移動・更新してサイドカーが古くなったときの正規の上書き手段だからである
- 上の警告は**鳴る条件を意図的に狭めてある**。(1) plugin cache で解決した実行では鳴らさない。環境変数はシェルスコープなので「ここでは在るが次のシェルでは無い」が成立するのに対し、plugin cache はマシンに永続していて同じマシンの次のシェルでも同じように解決するため、そこで「この経路が無い環境では失敗します」と言うのは事実に反する。しかも cache はサイドカーより先に引かれるので、plugin の版が上がって旧 cache ディレクトリが消えた消費プロジェクトでは**毎回**鳴ることになる。(2) サイドカーが「別の toolkit を指しているだけ」でも鳴らさない。開発用 clone と plugin cache を併用する構成では両者が食い違うのが普通である。常時鳴る警告は、同じブロックが運んでいる本物のパス案内ごと読み飛ばされるようにするだけなので、鳴らすのは「環境変数の無い次のシェルで確実に失敗する値」に限っている
- **配置済みのラッパーは更新が必要**。ラッパーは起動時に、解決した toolkit 同梱のテンプレートと自身の内容が一致することを確認する。テンプレートを変えた本変更以降は、消費プロジェクト側で `bash <toolkit>/scripts/setup-multi-agent.sh` を再実行するまで版の不一致として拒否される（拒否の挙動と案内文は従来どおりで、再実行すれば解消する）
- テストランナーの高速モード（`FF_RUN_ALL_FAST=1`）の除外境界を絞り込んだ。除外するのは suite 名が `-selftest` で終わり、**かつ対になる本体 suite（名前から `-selftest` を落としたディレクトリ）が実在する** suite だけになる。名前は selftest でも対を持たない suite は、その検査対象を見る唯一の消費者になっており（リリース要否チェックの唯一の検査、同梱 MCP の配布物状態の byte 一致、実行環境分離の consumer 名簿照合の 3 件）、これらが除外されると検査対象を触った変更が無検査のまま緑で通っていた。判定は従来どおり名簿を持たず実体から導出するため、新規 suite も自動的に追従する。除外しなかった selftest の件数と suite 名はサマリーへ出力する
- `FF_RUN_ALL_FAST` に `1` 以外の非空値（`true` / `2` など）を与えた場合、これまでは黙って既定モードで走っていたのを、解釈できない指定として 1 行警告するようにした。挙動は従来どおり全 suite 実行のままで、終了コードも変えない（`0` と空値は通常の無効指定として警告しない）
- 高速モードのまま suite を明示引数で名指しし、その suite が除外された場合に 1 行警告するようにした。`FF_RUN_ALL_FAST=1` を export したまま個別 suite を再現実行しても走らない、という食い違いを可視化する（除外そのものの挙動は変えていない）

## [0.47.0] - 2026-08-22

### 変更

- retrospective の契約ゲート（`tests/retrospective-contract/`）が持つ「スキル未解決時のフォールバック」の針を表として持たせ、その本数を宣言値で固定した。検出力を実測する selftest 側には、この宣言値と句単位の変異（フォールバック 1 行の中から 1 句だけを消す変異）の実行数を突き合わせる網羅ガードを追加した。従来この照合はワークフローチェーンの針にしか無く、フォールバック行へ針を足したときに対応する変異の追加を強制できていなかった（実際に 2 度、人手で思い出す必要があった）。ゲートの実行検査総数を固定する既存のガードは「件数が動いた」ことしか見ないため、針の追加に変異が伴わない状態は素通りしていた。あわせて、フォールバック本体の針にも句単位の変異を追加し、全 7 針が 1 針ずつ単独で噛むことを実測する。検出力は実測で、(a) 変異表から 1 件を落とすと網羅ガードだけが赤くなること、(b) ゲートへ「針だけ 1 件増やし、宣言値も併せて上げる」（= 変異の追加漏れそのもの）を注入すると網羅ガードが赤くなることを確認している。(b) は注入の片方だけが成立した場合に「間違った理由で赤い」を検出成功と誤認しないよう、注入後の宣言値が期待どおり増えていることを先に確かめ、確かめられなければ実測を中止して失敗として報告する。同じ注入下で件数が揃っていれば緑に戻る green pin を対で置き、判定が常に赤を返す形への退化も塞いだ。網羅ガードは件数しか見ないため、既存の変異を複製して数だけ合わせれば新しい針を実測しないまま緑にできる — 変異が狙う検査名が表の中で一意であることを併せて固定し、その抜け道も塞いだ。この一意性の検査は**先行するワークフローチェーン針の照合にも同じ穴があった**ため、両方へ同型で入れてある。検出力は常設の検査として持ち、複製を注入した合成入力では件数の照合が緑のまま一意性の検査だけが赤くなること、無傷の表では緑であることを毎回実測する（チェーン側も同型で 1 本）
### 追加

- `/create-issue` の受け入れ条件（AC）粒度チェックの項目リストと、それを引き継いでいる `/refine-issue` の記述が食い違ったまま残る形を、常設ゲートで止めるようにした（`tests/issue-label-contract/`）。両スキルは「同じ品質ゲートを使うが、片方が正規ソース」という関係にあり、正規ソース側の項目を増やしたときにもう片方の記述が古いまま残って事実と食い違う事故が過去に 2 度起きている。どちらも当時のテストは 1 本も赤くならず、レビューでの人手検出に頼っていた。対策として `/refine-issue` へ、左列を `/create-issue` の項目名と 1:1 に対応させた派生対応表を明示的に置き（各項目をどの観点で受けたか / どれを統合したか / どれを継承していないか）、この左列の集合と `/create-issue` 側の実際の項目名の集合が一致することを機械照合する。項目名を共有ファイルへ切り出さないのは、この suite が既に採っている方針と同じ理由による — 手順の途中で読まれない参照先を作るより、複製を許したうえで照合で縛るほうが、必須手順の飛ばされ方に強い
- 上のゲートは fail-closed で、どちらかの抽出が 0 件になった場合（対応表そのものの削除・見出しの改名・項目リストの書式変更）を「差分なし」ではなく失敗として報告する。期待値は両ファイルの実体から導出し、項目数をテスト側に置かない（置くと項目を増やすたびにテストも直す必要が生まれ、忘れれば検査対象の増減が緑のまま通る）。検査対象は左列の集合と、その一意性だけ。同じ項目名が 2 行あると集合としては一致したままなので、集合の比較だけでは「ある項目を 2 回対応づけ、別の項目を落とす」形の片割れが素通りする。見ないものは 3 つで、理由はそれぞれ違う — 対応表の右列の文言は「どう引き継いだか」を述べる表現であって正規ソース側の項目名の集合とは別物なので対象にならない（右列だけが古くなる型は別途扱う）、行の並びは対応を名前で取る以上ドリフトではない、`/refine-issue` 自身の観点リストの項目名は refine 側の再編の自由に属し正規ソース側の項目増減で赤くしてはいけない。検出力は変異注入で実測しており、対応表の左列の改名 / 行の削除 / 実体に無い左列の追加 / 同じ左列の重複（集合としては一致したまま一意性だけで赤くなること、および集合差としては報告されないこと）/ 正規ソース側にだけ項目を足して対応表を据え置く形（過去の事故と同型）でそれぞれ食い違った項目名を名指しして赤くなること、対応表の削除と項目リストの書式破壊で fail-closed の失敗になること、そしてセルの余白・右列の文言・行順だけを変えた入力と「項目を足して対応表も追随させた」入力では判定が変わらないことを確認している。`/refine-issue` 自身の観点リストが検査対象から外れていることは、「その観点リストを左列へ 1 件混入させると赤くなる」negative control と対で固定しており、観点の数を文字列として書いた検査は置かない（テスト側に項目数を持つことになるうえ、その文字列に触れない変異では原理的に発火しないため）。緑側の判定は「無出力であること」ではなく「実体同士の照合結果から変化しないこと」で見る — 実体を対照にしたまま無出力を要求すると、本物の食い違いが起きた瞬間に検出力の検査まで «過剰検出» と名乗って赤くなり、本当の原因がノイズに埋もれるため
- あわせて、この suite が検査する範囲がラベル付与契約の同期だけではなくなったため、冒頭の説明・検出範囲の限界の記述・実行時の見出しを更新した。また `/create-issue` 側にも、項目を増減・改名したときは `/refine-issue` の対応表を同時に直す旨の注記を置いた
- 同梱の shell スクリプト全体へ静的検査（ShellCheck）のゲートを追加した（`tests/shellcheck/`）。従来はこれを起動するゲートも hook も CI も無く、**抑制ディレクティブの構文エラー**が誰にも気付かれないまま入っていた。理由を `--` で区切った `# shellcheck disable=SCxxxx -- 理由` はディレクティブとして解釈できずパースエラーになり、**そのファイルの静的検査が丸ごと止まる**。抑制したかった 1 件どころか全チェックが実行されず、しかも「抑制コメントを書いた」という見た目は正しいのでレビューでも読み飛ばされる。同型は行頭が `# shellcheck …` で始まる**散文コメント**でも起き、共有テストライブラリに実際に 1 件残っていたのを本変更で見つけて直した（このファイルは以後ずっと未検査だった）。赤にするのは **error 重大度のみ**で、構文エラーとディレクティブのパース不能がここに入る。warning 以下は現時点では見ていない — `appears unused` は source される前提の共有ライブラリで正しいコードを赤にするなど構造的な偽陽性を含み、「既定で赤いゲートは赤を無視する運用を生む」ためで、線を引いた根拠はゲート先頭の説明に実測値つきで残してある。抑制を撒いて緑にしたのではなく、検出された 1 件は原因ごと直した（抑制の追加は 0 件）
- 上のゲートは検出力を毎回実測する。実ツリーが緑である限り横断走査だけでは「何を検出できるか」が分からないため、不正なディレクティブを含む fixture を毎回かけ、**ファイル名と行番号を名指しして赤くなる**ことを固定する（期待行番号は fixture から導出するので、fixture を編集しても期待値が腐らない）。対で「正しい形のディレクティブ + error 未満の指摘だけを持つ」fixture を置き、error では緑・warning では指摘ありとなることを固定した — 緑が「中身が無いから」ではなく「線引きどおりだから」であることの実証で、これが無いと重大度を上げすぎる方向の退行に気付けない。検査対象は追跡下の `*.sh` と、実行ビット付きで sh 系 shebang を持つファイル（検出力 fixture が横断走査に混ざっていないことも検査する）。走査も fixture 検査も単一の呼び出し口を通すため、横断走査側にだけ除外指定を足す変異は fixture をすり抜けられない。検査総数も固定し、検査そのものが消える侵食を赤にする。ShellCheck が導入されていない環境では理由付きでスキップし、そのスキップを黙認しないよう必須スイート名簿へ登録した

## [0.46.0] - 2026-08-22

### 変更

- merge-cleanup の回帰テスト（`tests/merge-cleanup/`）が持つ静的検査（bash 3.2 で `$VAR` の直後の全角文字が変数名へ取り込まれる書き方の検出）の対象に、テスト自身の `verify.sh` を追加した。従来の対象は merge-cleanup スクリプト本体だけで、テストを編集した本人が単体実行では自分の違反に気付けず、リポジトリ横断ガードまで持ち越されていた。違反が失敗報告の文言に入った場合は静的検査をすり抜けたまま実行時に `unbound variable` でテストが途中死する形にもなる。二重の検査になるが役割は別で、こちらは「書いたその場での即時フィードバック」、横断ガードは「再混入の防止」を担う
- あわせて、この検査が使う検出器を自前実装から共有実装（リポジトリ横断ガードと同じ走査関数の実体）へ寄せた。これにより (1) 走査そのものに失敗した場合を「違反なし」へ倒さず、「このファイルの 0 件は主張できない」という失敗として報告する（従来は検出コマンドの異常終了を握り潰していた）、(2) バックスラッシュ行継続をまたぐ隣接も検出する（従来は物理行単位で、継続行の先頭が全角の形を取り逃していた）、(3) 検出器の自己検証は共有実装の専用テストへ一本化し、重複していたローカルの probe を削除した。検出力は主張ではなく実測で、テスト自身へ 2 形（同一行の隣接 / 行継続をまたぐ隣接）の違反を仕込み、いずれも実行がその行へ到達する前に冒頭の静的検査が違反行番号付きで赤化すること、後者は従来の物理行検出では取り逃していたことを確認している。検査総数の固定値も更新した

- merge-cleanup の回帰テスト（`tests/merge-cleanup/`）へ、リモート取り残しの自動削除が持つ事前照合（マージ済み PR の head と (名前, OID) が完全一致するものだけを削除候補にする）の検出力を実測するケースを追加した。照合を名前一致だけへ退化させたときにテストが赤くなる経路は、従来は削除の再試行シナリオに従属したケース（リモート削除の失敗中にブランチが別 OID へ進む状況）1 本だけで、基本の取り残し経路は緑のままだった — こちらは「マージ後に push が積まれた同名ブランチが削除されずに残る」ことしか見ておらず、候補に混ざったブランチの削除 push が `--force-with-lease` に拒まれて「削除されない」という同じ観測へ落ちるため、二重の防御のうち外側が消えた事実が内側に吸われていた。シナリオ従属の検査はそのケースが差し替われば照合の検出力ごと消えるため、照合そのものを主題にした検査を基本経路へ独立に置いた。追加したケースは実行ログの取り残し候補一覧そのものを読み、(a) OID 不一致のブランチが候補一覧に載らないこと、(b) そのブランチの名前が実行ログに一度も現れない（= lease 拒否のスキップ記録もサマリーの列挙も無く、削除自体を試みていない）ことを別々に固定する。(b) を特定の診断文言の有無ではなく言及 0 件で見るのは、文言が変わったときに検査が黙って通る形を避けるためで、正しい実行ではその branch に一切触れないことを実測して据えている。あわせて、候補一覧を読み出せている green pin（(名前, OID) 一致のブランチが一覧に載る）を対で置き、一覧の見出し文言が変わって読み出しが空振りしたときに「載っていない」が無条件に緑へ倒れる形を塞いだ。さらに、名前を持つ PR と OID を持つ PR が**別々**のクロスペア構成（origin に残るブランチの名前は PR A の head と一致し、その現在の OID は PR B の head と一致するが、どちらのペアとも一致しない）を追加した。上の 2 件の入力では、照合が (名前, OID) のペアなのか「名前の集合 × OID の集合」の独立照合なのかを区別できない（OID 不一致のブランチの現 OID はどのマージ済み head でもないため、集合独立でも一致しない）ためで、この構成は集合独立の退化では削除まで到達する（lease のアンカーがリモートの現 OID になり lease でも止まらない）ので、候補一覧・処理ログ・リモートの残存の 3 点で固定している。検出力は実測で、名前一致のみへの退化 2 形（lease のアンカーをマージ済み一覧側の OID にする形 / リモートの現 OID にする形）と集合独立照合への退化 1 形で、それぞれ狙いどおりのケースが赤化すること、見出し文言を変える変異では green pin だけが赤化することを確認している。検査総数の固定値も更新した

- Markdown の除外区間マスク（閉じたコードフェンス・閉じた HTML コメント）が、**2 つの実装で同じ判断をすること**を常設ゲートで固定した（`tests/docs-scan-mirror/`）。同じマスクは docs 検査の共有 shell ライブラリ（awk）と同梱 MCP サーバーの用語集索引（TypeScript）に重複して存在するが、両者の一致を確かめる検査はどこにも無く、実際に 2 度「片側だけが直る」ドリフトが起きていた（1 度目で MCP 側に「閉じた区間のみ有効 / コメントは該当文字だけ除去 / 単一パス」を確定し、2 度目に共有実装へ**修正前の版**を移植した）。境界ケースを 1 つの fixture ディレクトリに置き（閉じたフェンス / 未閉鎖の opener / 同一行の複数コメント / 行内コメント / `~~~` とバッククォートの混在 / 4 連の中の 3 連 / 行頭インデント / 閉じ記号が先に現れる行 / 同一行にフェンス開始とコメント開始が同居する行 / 末尾行が opener / コメント内のフェンス / コードスパンに包まれた引用マーカー / CRLF）、**両実装が同じファイルを読んで**出力をバイト比較する。さらに fixture ごとに**期待マスク出力**を対で置き、awk 側・TypeScript 側の双方を期待値ともバイト比較する — 相互一致だけでは「両実装が同じ誤りへ同時に変化した共通退化」（共有実装への移植ミスや、同じ勘違いのまま両方を直した場合）を素通しするため、期待値を第三の固定点として持つ。差分は「どの入力のどの行が、どちら側で何になったか」を並べて報告する。正規化は各行の末尾 CR 1 個だけ（TS 側の実消費者が `\r?\n` で行分割するため）で、行末空白の除去や空行の畳み込みはしない
- 上のゲートは「両実装が同時に何もしなくなる」形の縮退にも備える。出力行数が入力と一致すること、閉じた区間を含む fixture では実際にマスクが効いていること、閉じた区間を持たない fixture では逆に出力が入力と一致すること（過剰マスクの検出）、実行した検査本数が fixture 数から導いた期待値と合うことを併せて固定した。検出力は片側だけへの変異 8 種で実測した — 未閉鎖のフェンス opener で走査を打ち切る変異（awk 側 / TypeScript 側それぞれ）、未閉鎖のコメント opener で走査を打ち切る変異（同 2 種）、コードスパンに包まれた引用マーカーの除外を外す変異（同 2 種）、フェンスの閉じ判定から「同記号・同長以上」を落とす変異、未閉鎖のフェンス opener をファイル末尾までマスクする（過剰マスク方向の）変異。いずれも該当 fixture と行番号を名指しして赤になることを確認している。TypeScript 側は同梱 MCP の依存に含まれるバンドラで一時領域へ束ねて実行するため、コミット済みの配布物の鮮度に依存しない。実行環境（Node.js / MCP の依存 / 書き込み可能な一時領域）が無い場合は理由付きでスキップし、その場合にスキップを黙認しないよう必須スイート名簿へ登録した
- あわせて、MCP 側のユニットテストに暫定で置かれていた awk 実装との照合 2 件を削除した（`mcp/tests/utils.test.ts`）。入力コーパスを 2 か所に持つことになり、上記の境界ケースも網羅できないため、実装間の照合は新しいゲートに一本化し、ユニットテスト側は TypeScript 単体の意味論の固定に専念する

### 修正

- ACE のエントリ形式ゲート（`docs-template/scripts/ace/check-entry-format.ts`）に、検査へ到達しないまま素通りする 2 つの迂回経路があったのを塞いだ。(1) `### ACE-1.:` のように**エントリ見出しの認識器の文法から外れた**見出しは、エントリとして数えられないまま本文が直前のエントリへ吸収されるため、ID 形状の検査に届かず、直前のエントリが読み取り互換の allowlist に載っていれば旧テーブル形式のマーカー入りでも正常終了していた。(2) allowlist の照合は ID 単位なので、既に allowlist に載っている ID を**再利用**した旧形式のエントリを新規に追加しても正常終了していた（ID の重複そのものを見る検査が無かった）。前者は `### ACE-` で始まるのに正準の見出し形へ一致しない行をファイル名・行番号・原文つきで、後者は重複した ID を出現箇所つきで、それぞれ非ゼロ終了で名指しする。どちらも他の違反と同じく「全部報告してから終了判定」に合流させ、1 回の実行で全件出す。見出し候補の判定は、ID 文法を 1 文字も含まない 2 つの接頭辞（見出しレベルと ID の共通接頭辞）を、行頭の空白と見出しレベル直後の空白を許容して見る形にしてある — 認識器そのものを広げると件数集計・整理レポート・再利用計測まで一緒に動くため、広げるのは診断だけに閉じる。認識されない見出しがあるときは allowlist の掃除案内（「この ID を削除してください」）を抑制する。吸収された見出しは ID の集合に載らないので、そのまま計算すると実在する ID の削除を促す誤案内になるため（重複 ID の側はこの抑制に**入れない** — 重複しても ID の集合は欠けず、掃除案内は正しいままなので、抑制すると本来出るべき案内が黙って消える）。見出し候補の判定だけは行頭の空白と `###` 直後の空白の省略を許す（`   ### ACE-…` / `###ACE-…` も書き手はエントリ見出しのつもりで、実際に吸収を起こす形なので拾う）。認識器の側は生の行のままにしてある — こちらまで空白に寛容にすると、吸収を起こす形が「正常なエントリ」として通り、件数集計との境界だけが食い違って沈黙する方向へ悪化する。`####` 以上は候補にしない（本文中の小見出しを巻き込むと、正常なエントリを直すべき箇所として名指しする偽陽性になる）。重複の報告は同一ファイル内でも位置を分けられるよう、ファイル名と行番号の組で出す。**検証**: 追加した 2 検査それぞれについて、検出側（不正な見出し・重複 ID を仕込むと赤くなる）と**緑の pin**（正準な見出しだけ・ACE エントリではない `###` 見出し・`####` の小見出し・ID が 1 回ずつ・フェンス内のテンプレート例・整理で保全した原文が同じ ID を持つ形は緑のまま）の両側を固定した。検出を無効化する変異と、判定を広げすぎる変異（見出し候補の接頭辞を `### ` まで広げる / 重複の閾値を 1 件へ下げる）の双方が、狙いどおりのケースだけを赤化することを実測している。あわせて、これまで直接の検証が無かった CLI 境界（このモジュールが直接実行されたときだけ自動実行する判定）のテストも追加した
- あわせて、同ゲートの**検証範囲**をコード先頭の説明・`docs-template/scripts/ace/README.md`・`docs-template/08-knowledge/PLAYBOOK.md` のエントリ ID 規則へ明記した。判定軸は旧テーブル形式マーカーの**不在**であり、コンパクト正準フォーマットの**構造そのもの**（anchor 行・メタ 4 行・終端 `---`）は存在を要求しない。したがってそれらを 1 つも持たない「本文だけ」のエントリはこのゲートを通る。従来の説明は「新規エントリが正準フォーマットで書かれていることを検証する」と読めたが、保証の範囲は「旧テーブル形式の新規追記を止める」までである。ID 規則の側には、ゲートが強制するようになった 2 つの規則（走査対象内での ID の一意性。保全用の書庫は対象外 / 見出し行が正準形であること）と、運用ルールの例外（ID 衝突の修復に限り、見出し・アンカー・索引の参照先の書き換えを許可。本文は無改変で、改番の事実を Playbook の変更履歴に記録する）を追記した
- multi-agent review の出力ディレクトリに、前回実行の観点ファイルが今回の結果と見分けが付かないまま残っていた問題を修正した。実行開始時に消すのは「今回のプランが書く先」だけなので、観点を絞って実行すると前回実行が書いた別観点のファイルが `<出力先>/<cli>/` 直下にそのまま残る。統合レポートはプランを反復するため混ざらないが、ディレクトリを直接 `ls` する消費者（人間・エージェント）には現行結果として見え、別の変更に対する Critical 指摘を今回の差分への指摘として読み始める事故が実運用で 2 度起きかけた（いずれもファイル先頭の `Generated` タイムスタンプに気付いて回避。能動的に確認しないと分からない状態だった）。今回のプランに載る CLI のディレクトリ直下にある「今回のプラン外 × orchestrator が書いた」`*.md` を `<cli>/previous/` へ**退避**する（削除ではないので、既存の「プラン対象以外はディスク上の何にも触れない」宣言と両立する）。退避が起きた実行はその件数と観点名を実行ログで名乗る。動かす対象を自筆の結果ファイル（1 行目が `<!-- Multi-CLI ... Result -->`）に限るのは、退避物が次の実行で捨てられるため — 利用者が同じディレクトリへ置いた `.md` まで動かすと「削除ではない」という上の根拠が 1 実行遅れで嘘になる。退避しないもの（意図的な境界）: 今回の実行プランに載っていない CLI のディレクトリ、自筆でない `.md`、`<cli>/` 直下の `*.md` 以外、サブディレクトリ（implement の staging を含む）。動かさなかった残骸のうち結果ファイルを持つものは実行ログと統合レポートの「Not part of this run」節で名指しし、「今回の結果ではない」と明示する（黙って放置すると `ls` した消費者には今回の結果に見えるため）。`previous/` はその CLI を含む実行のたびに作り直し、捨てた件数も名乗る — 「直前の実行が押し出した結果」の置き場であり、世代を溜めると `previous/` 自体がいつの実行のものか分からない第二の誤読源になるため。判定の基準は**今回のプラン全体**であって「今回実行する分」ではない（`--resume` がキャッシュから書き戻した結果を自分で押し出さないための区別）。安全側の扱いとして、`<cli>/` の解決検査はプランに載る全 CLI ぶんを resume の書き戻しと前回結果の削除より**前**に一括で行い、解決先が自分自身でない（途中に symlink がある）場合は、指し先が出力ディレクトリの内外どちらでも 1 バイトも書かず消さずに中断する。「配下かどうか」ではなく「渡したパスそのものに解決するか」で見るのは、内側を指す別名（`codex-cli -> ./claude-code`）だと 2 つの CLI 名が同じ実ディレクトリを共有し、同じ場所から退避しつつ「今回のプラン外」と名指しする矛盾した実行になるため。検査を退避処理の中に置くと、到達前に削除と resume の書き戻しが済んでしまうので、位置も契約の一部として固定した。`<cli>/previous` が symlink の場合は指し先を追わずリンク自体だけを外す（`[[ -d ]]` は symlink→dir でも真になるため、追うと指し先のディレクトリを丸ごと消す）（`scripts/multi-agent.sh` / `skills/multi-review/SKILL.md` / `docs-template/05-operations/deployment/multi-cli-review-orchestration.md`）。挙動は `tests/multi-agent-stale-outputs/` が stub CLI の実走で固定し（9 回実走・43 検査）、退避処理の除去（11 件赤）・判定基準の取り違え（2 件）・解決一致検査の無効化（7 件）・検査位置の後退（1 件）・symlink 追従（4 件）・自筆判定の除去（6 件）の 6 変異で検出力を実測している

- docs の件数ドリフト検査（`tests/docs-fact-drift/`）が、**件数を装飾して書いた記載を見逃していた**のを修正した。照合は claim ごとの正準表現（例「数字 + 空白 + 単位語」）で行うため、`**68** suite` や `` `68` suite `` のように数値を強調・コードスパンで囲むと一致せず、その記載は照合対象に入らなかった。一致が 1 件も無ければ赤にする空振りガードは持っているが、hits は対象文書すべてで合算されるため、正準形の記載がどこかに 1 件でも残っていれば発火せず、装飾された古い件数だけが静かに腐り続ける。claim 定義から数値リテラルを外してプレースホルダへ置き換え、照合直前に「装飾を任意に許す数値」へ機械展開する形にした。許すのは `*`（強調）と `` ` ``（コードスパン）に限る — 全角空白はブラケット式へ多バイト文字を持ち込むため入れず、`_` は用例が無いぶん別概念を巻き込む面を広げるだけなので入れない。行単位の絞り込み（別概念を除外する語・必須語）は従来どおりで、`後続 N suite` のような別概念や版番号・日付は装飾されていても照合しない。あわせて、一致を単語分割で受けていたループを 1 件ずつ read で受ける形に変えた（装飾を許すと一致文字列に `*` が入り、パス名展開の対象になるため）

- 上記の適用漏れを機械的に塞ぐ自己検証を同ゲートへ追加した。claim 定義がプレースホルダを使わず数値リテラルを直書きしていると、その claim だけ装飾された記載を見逃す形で穴が残るため、全 claim が同じ表現になっていることを検査して外れがあれば赤にする。あわせて展開先の表現そのものを直接プローブし、装飾付き・素の数値の双方に一致することをゲート単体で固定する（claim 側が揃っていても、展開先を装飾なしへ戻せば許容は消えるため）

- 検出範囲の限界は意図的に据え置き、ゲート本体へ明記した。許すのは数値まわりの装飾だけで、(1) 語順や単位表記を変えた記載（「単位語 + 数は N」「N + 別表記の単位語」）と、(2) 装飾のせいで数値と単位語の間の空白が落ちた記載（強調記号を数値に密着させて単位語へ直結した形）は依然として照合しない。(1) まで拾うには単位語だけで走査することになり、同じ単位を使う別概念（移行したスキル数・実行を止めた suite 数など）を巻き込む。(2) は空白を任意にすると「数字 + 単位語」相当まで一致して版番号・箇条書き番号を拾い始める。どちらも claim ごとの除外語で誤検知を潰し続ける運用になるため広げていない

- 検証: 同ゲートの selftest（`tests/docs-fact-drift-selftest/`）へ、正準形の記載を別文書に残したまま 1 文書だけ装飾付きへ書き換えるケース 2 件（強調・コードスパン）、装飾した別概念・版番号・日付を照合しないケース 1 件、全 claim を装飾付きへ書き換えるケース（claim 件数はゲート側から導出し、変異の取りこぼしを赤にする）を追加した。装飾許容を外す変異が、追加したケースだけを狙いどおりに赤化する（正準形が残るケースは「緑のまま通った = 見逃し」、残らないケースは「空振りであって不一致ではない」という別の理由で）ことを実測している。さらに、**実体と一致する値へ装飾だけを足したケース 2 件（緑の pin）**と、**一致文字列に当たる名前のファイルを作業ディレクトリへ置いたケース 1 件**を加えた。前者は「装飾があれば理由を問わず赤」への退行（照合前に数値だけを取り出す処理が装飾を剥がさなくなる形）を、後者は一致をパス名展開に晒す旧実装への差し戻しを、それぞれ単独で赤化させて実測している。あわせて selftest に検査総数ガードを設け、ケースが黙って消える変更を赤にする

## [0.45.0] - 2026-08-22

### 修正

- ace-curate の検証コマンド例が、`scripts/ace/` を導入していないプロジェクトから到達できない書き方になっていた問題を修正した。同期検証の fallback が `path/to/` というプレースホルダのままで、形式ゲートと肥大化チェックはプロジェクト相対パスのみを示していたため、必須と書かれたゲートが実行できず手作業の照合か素通りに落ちていた。3 か所すべてに「プラグイン同梱テンプレートを直接叩く」選択肢を追加し、同梱側のパスは本文冒頭で定義済みのプラグインルート変数から展開する（バージョン別 cache を探索しない既存規約どおり）。分岐の条件軸は箇所ごとに異なる — 同期検証は npm script の登録・`scripts/ace/` の配置・未導入の 3 択、形式ゲートと肥大化チェックは `scripts/ace/` の配置有無の 2 択で、npm script の登録とディレクトリの配置は別条件として扱う。あわせて、同期検証と形式ゲートはそれぞれプロジェクトの状態に合う 1 本だけを実行する（コードブロックを一括実行しない）ことを明記した。未導入プロジェクトではどの行も必ず失敗するため、直後の「exit 0 になるまで直す」判定と噛み合わなくなるため（`skills/ace-curate/SKILL.md`）

- ace-curate の未導入 fallback について、案内どおりのコマンドが実際に通ることを検証する挙動テストを追加した（`tests/ace-curate-fallback-exec/`）。`scripts/ace/` を持たない一時プロジェクト（パスに空白を含む）を作り、プラグインルートを skill 本文の解決手順どおりに導出したうえで同梱スクリプト 3 本を実行し、正常な Playbook では exit 0、旧テーブル形式のエントリを含む Playbook では形式ゲートが非 0 になることを実測する。文字列だけの照合ではスクリプトの移動・改名で到達不能へ戻る退行を捕まえられないため。案内パスの文字列そのものと同梱スクリプトの実在は従来どおり `tests/ace-curate-commit/` が固定する

- pair モード（主 + 副のレビュワー体制）で `--perspective` に `comprehensive-review` を含めずに review を回すと、副レビュワーが何のメッセージも出さずにプランから落ちていたのを修正した。副が落ちる 5 経路（未設定 / 主と同一 CLI / 未導入 / 指定した観点に副の担当が含まれない / `--exclude-perspective` で副の担当を除外した）がすべて同じ書式の 1 行で理由を名乗るようになった。あわせて「プランが単一 CLI に解決された」警告（失敗時にレビュー範囲がゼロになるリスクと `--mode cross-model` の案内）の適用条件が distributed モード限定だったのを、pair モードで副を立てられたのに観点の指定で落ちた場合も含むよう広げた。この追加警告が出るのはその経路だけで、副そのものが使えない 3 経路（`--mode cross-model` にしても解決しない）、明示的な `--exclude-perspective`、副だけが残る `--perspective comprehensive-review` では従来どおり出さない（`scripts/multi-agent.sh` / `skills/multi-review/SKILL.md` / `docs-template/05-operations/deployment/multi-cli-agent-orchestration.md`。振る舞いは `tests/reviewer-pair/` が固定する）

- `scripts/ace/sync-playbook-frontmatter.ts` の `--check` が、ドリフトを抱えたまま成功終了する 2 経路を塞いだ。(1) `## Changelog` セクションが**丸ごと無い**場合に version 検証をスキップしていたため、セクションを消すだけで「frontmatter version と Changelog 最新版の一致」という本来の検証が永久に無効化できた。セクション不在もドリフト扱いにし、「版見出しが無い」（セクションはある）とは別の診断文で復元を促す。緩和はユニットテストの最小 fixture 用オプションに限り、CLI からは設定できない。(2) frontmatter の読み取り・書き込みが行頭の空白を許していたため、`version` / `ace_entry_count` がトップレベルに無くても `metadata:` 配下の同名キーを記録として受理し、`--write` がネスト側を書き換える恐れがあった。読み書きをトップレベルのキーのみに限定し（`changeImpact` だけが持っていた判定を全フィールドへ広げた）、加えてトップレベルの同名キー重複を usage error で拒否する（YAML は後勝ちだが差し替えは最初の 1 行に当たるため、読んだ値と書いた行がずれる）。報告された再現 fixture 2 件と、未検証だった「`--write` がネスト値を書き換えないこと」を `scripts/ace/sync-playbook-frontmatter.test.ts` で固定した。あわせて (3) `--write` の書き戻しを同ディレクトリの一時ファイル + rename に変え、書き込みが途中で失敗しても原本を欠損させないようにした（失敗時は一時ファイルを掃除し「元ファイルは変更していません」と報告する）。トップレベル欠落・更新不能の診断は「本スクリプトが見るのはトップレベルだけ」である旨を文面に含め、`## Changelog` 不在の診断は受理する見出し表記（行頭 `## Changelog`、レベル 2・大文字小文字一致）を示す

- 公開 CHANGELOG の Issue / PR 参照検査（`tests/changelog-public-references/`）が、`owner/repo#N` 形式の完全修飾参照を取り逃していた問題を修正した。短縮参照の検出パターンが `#` の直前に非英数字を要求していたため、リポジトリ名に続く形の参照は「直前が英数字」で素通りしていた（`#` 自体は識別子文字ではないので、この前置制限は短縮参照の検出に何も足していなかった）。前置制限を外し、前に何が付いていても番号付きの `#` を検出する。既知のトレードオフとして数字だけの URL フラグメントも検出対象に入るが、公開 CHANGELOG に該当記載は無い。あわせて fixture を渡すテストシームと `tests/changelog-public-references-selftest/` を追加し、完全修飾参照・短縮参照・`#` を伴わない語形の検出、比較リンク URL と番号付き `#` を持たない Issue URL を誤検知しないこと、数字だけの URL フラグメントは検出対象に入ることを固定した。シーム自体の契約（差し替え時に ⚠ を stderr へ出す・指定パスが無い場合は「参照なし」ではなく失敗する・未設定時の解決経路は従来どおり）も併せて固定している。検出力は主張ではなく実測で、前置制限を元へ戻す変異が完全修飾参照のケースだけを取り逃すことを確認している。この selftest は skip すると検出力の検査が丸ごと消えるため `tests/run-all.sh` の必須 suite に登録した（perl / 一時領域が無い環境では明示許可が要る）

- merge-cleanup で、`gh pr view` が対象 PR の `headRefOid` を返せなかったときの表示と挙動を直した。この値は対象 PR のリモートブランチ削除に使う `--force-with-lease=<ref>:<期待OID>` のアンカーそのもので、未検証のまま渡すと真因（照合すべき OID が無い）を含まない「権限 / ネットワーク / ブランチ保護ルールを確認」という案内だけが出ていた（`jq -r` が JSON null を文字列化した `"null"` は Git が object name として解析できず、「参照が既に無い」「マージ後に push された」のどちらにも分類されない失敗へ落ちる。空文字列は `--force-with-lease=<ref>:` = 「参照は存在しないはず」という別の意味になり lease 拒否として誤報されるが、`jq -r` が空を返す経路は無いため実質到達不能で、保険として同じ扱いにしている）。欠落を PR 情報取得の時点で検出し、リモートブランチ削除だけをスキップして原因を名指しする（サマリー値は `skipped_oid_unavailable`）。削除を諦める前に `git ls-remote --exit-code` で参照の実在を確かめ、既に無ければ `already_missing` として部分失敗を立てない（消すものが無いので、積むと何度実行しても解消しない）。通信・認証の失敗（`--exit-code` の「参照なし」= 2 以外）は「消えている」と断定せず、従来どおり部分失敗として扱う。添える復旧手順は**無条件の削除を案内しない** — 参照が対象 PR の head であることは誰も確認していないため、確認と削除の間に入った push や同名ブランチの再利用ごと消えてしまう。`ls-remote` で得た OID が PR の head だと人間が確認できた場合のみ `git push origin --force-with-lease=refs/heads/<head>:<確認済みOID> :refs/heads/<head>` を、確認できない場合は削除せず PR とコミット履歴の照合を案内する。中断（`die`）にはしない — 名前や base と違い、この値が欠けても止まるのは対象 PR のリモート削除だけで、他ブランチの `[gone]` 掃除・トランスクリプト回収・取り残し検証は成立するため、既存の「ガード情報が構成できないときは削除だけスキップして続行する」扱いへ揃えた（対象 PR 自身のローカルブランチ・worktree は、参照が残るので `[gone]` にならず残置される。これは削除に失敗したブランチの既存の扱いと同じで、手動削除後に merge-cleanup を再実行すれば片付く）。あわせて、取り残し検証（`gh pr list` 側の OID を使う）が同じブランチを処理できた場合は、実際の失敗が 1 度も起きていないため部分失敗を立てないようにした（削除できた / 既に消えていた場合はサマリーを `deleted_by_leftover_retry` / `already_missing_at_leftover_retry` へ更新して補足行に落とし、照合の後に push が入って lease に拒否された場合は `skipped_lease_rejected_at_leftover_retry` としてスキップした削除候補に列挙する。削除しないのは保護であって失敗ではないため）。取り残しが 0 件のときの「取り残しなし」表示にも、スキップした対象を除く旨を添える（`scripts/merge-cleanup.sh` / 判断と理由は `skills/merge-cleanup/SKILL.md`）。表示・終了コード・リモート参照が消えないことは `tests/merge-cleanup/` が固定する

- refine-issue が後段（階層化判定・階層別アクション）を skip してよい条件を、「コードベース探索の論点が 0 件」だけから「**6 観点バリデーションの違反が 0 件 かつ 探索論点が 0 件**」の AND 条件へ修正した。従来は探索が論点 0 件を返しただけで後段ごと飛んでいたため、その手前で検出済みの 6 観点違反（曖昧語・GWT 形式の欠落など）が Issue へ何も反映されないまま「refine の必要なし」と報告される取りこぼしが起きえた。あわせて階層化判定の入口（探索論点 0 件でも 6 観点違反があれば入る）と skip 時の報告見出しも同じ 2 条件で言い換え、3 箇所の整合を `tests/refine-issue-skip-contract/` が固定する（`skills/refine-issue/SKILL.md`）。多段スキルの後段 skip は上流ステップの検出結果まで AND で見る、という一般則の適用

- docs-template の Frontmatter 構造ゲートが**重複キーと SemVer の先頭ゼロを通していた**のを修正した。`version: "2.1.0"` の直後に `version: "invalid"` を足しても、「有効な行が 1 本あれば OK」の判定では緑のまま通る（重複キーは YAML として不正で、実効値はパーサ依存 — 多くは後勝ち。ゲートが保証した値と実際に読まれる値が食い違う）。`01.0.0` / `1.02.3` / `1.0.03` も SemVer 違反だが受理されていた。原因は、対象プロジェクトの `docs/` を検査する同型ゲートと**判定用の awk を二重に持っていた**ことで、片方に入った厳格化がテンプレート側へ伝播しなかった。判定を共有実装 `tests/lib/docs-scan.sh` の 1 関数へ寄せ、テンプレート側ゲート（`tests/docs-template-frontmatter/`）は自前の awk を捨ててそれを呼ぶ形にした。これにより重複キー拒否・先頭ゼロ拒否に加え、`created` / `updated` の日付形式と前後関係（`updated` が `created` より前なら赤）、`## Changelog` が Frontmatter より後ろにあること、`changeImpact` の引用符の片側欠けの検出もテンプレート側へ揃った。テンプレート特有の差（記入前の雛形なので `created` / `updated` が `"YYYY-MM-DD"` のプレースホルダーのまま）は引数 `allow-date-placeholder` として表現し、免除するのは**その綴りの完全一致だけ**にした（`TBD` 等の未記入表現は通さない）。selftest には重複キー 3 件（有効 + 無効 / 無効を先に / 引用符付きキー）・先頭ゼロ 3 件・`"0.0.0"` が緑であること・`status` 値域の全境界（正当 4 値が各々緑 / 仕様ファイル側スキーマの中間状態 2 値が各々赤。`draft` は初期セット全 20 文書の値なので baseline が測る）・`## Changelog` を Frontmatter 内へ移した配置制約の退行検出・プレースホルダー免除の境界 3 件（他表現は通さない / 前後関係は実日付で効く / 片側だけ雛形は緑）を追加し、赤ケースは終了コードだけでなく**理由の文言まで**照合するようにした。ケース数自体も期待値との突き合わせで固定し（ケースの削除や追加時の期待値未更新を赤にする）、重複キー検査を外す変異では該当 2 件のみ、先頭ゼロ拒否を外す変異では該当 3 件のみ、ケースを 1 件消す変異では総数ガードのみが赤化することを実測している

- 上記の理由照合で、テンプレート側ゲートの検査 B（init-docs スキル文書にあるディレクトリ構造ツリーと初期セット一覧の集合一致）が、**ツリーから 1 件も抽出できないときに理由を出さないまま終了していた**のを修正した。抽出が空振りすると `grep` の非 0 終了が `set -e` に捕まり、用意されていた fail-closed の報告分岐に到達する前にスクリプトが死んでいた（終了コードは 1 なので「赤くはなる」が、何が起きたか出力に残らない）

- docs 走査のマスクで、**対になったインラインコードスパンの中に書いた `<!--` をコメント開始として扱わない**ようにした（awk 実装 `tests/lib/docs-scan.sh` の `ff_docs_mask_spans` と、同梱 MCP の `mcp/src/utils.ts` の `maskClosedSpans` の両方）。マーカーそのものを説明する散文で `` `<!--` `` と 1 個書くと、そこから文書内で次に現れる `-->` までが走査対象から無言で消えていた。閉じとして採用されるのは mermaid の矢印（`A --> B`）で足りるため、`<!--` / `-->` を解説する文書と mermaid 図を持つ文書が同居する構成では踏む確率が高い。数値ドリフト検査は claim ごとに全対象文書で合算するため、ある文書の記載が丸ごとマスクされても他の文書に一致行が残れば緑になり、見逃しが誰にも見えなかった。同梱 MCP 側では用語集の散文に同じ 1 個を書くと、そこから次の `-->` までの実在用語が索引から静かに落ちていた。narrowing は開始側だけで、閉じ側 `-->` の探索と未閉鎖 opener の扱い（その行だけ飛ばす）は従来どおり。閉じ側の探索がフェンス span を跨ぐ規則自体は残っている（コードスパン外に裸の `<!--` を閉じないまま置くと、後続のフェンス内の `-->` が閉じとして採用される）ため、既知の制限として両実装のコメントに明記した

- あわせて、awk 実装が **CRLF 改行のファイルでコードフェンスを 1 つも閉じられない**非対称を解消した。awk は行末に `\r` を残すため閉じ判定が空振りして何もマスクせず、`/\r?\n/` で分割する同梱 MCP 側だけが正しくマスクしていた（対象文書はいずれも LF のみで現状の到達経路は無いが、規則としての非対称を残さない）。マスクしない行の `\r` は保持する

- 検証: awk 側は docs 走査の selftest にマスク出力の直接比較 2 件（コードスパン内 `<!--` を挟んだ本文が保持されること / CRLF のフェンスがマスクされること）を追加し、既知の制限として固定していた「散文のマーカーで間の記載が落ちる」pin を「検出する = 赤」へ更新した。TS 側は同梱 MCP の単体テストに同じ判断 5 件と、**両実装へ同一 fixture を食わせて出力が完全一致することの照合** 2 件を追加した（`\r` は比較前に落とす。awk は行末の `\r` を保持し TS は分割時に落とすため、判断ではなく表現の差になる）。開始側 narrowing を外す変異・CRLF 許容を外す変異が、それぞれ狙ったケースだけを赤化することを両実装で実測した

### 変更

- 文書 Frontmatter の `status` 値域について、`docs/specs/` 配下の仕様ファイルが持つ 6 ステータス（中間状態 `implementing` / `done` を含む）は**別スキーマ**であり、コア7文書・拡張文書の 4 値（`draft` / `review` / `approved` / `deprecated`）へ混ぜない旨を判定の正本（`skills/validate-docs/SKILL.md` の Frontmatter スキーマチェック）へ明記した。機械側でも `implementing` を赤とするケースを selftest に追加している。あわせて、値域が 3 値のまま取り残されていた `skills/pre-commit-check/SKILL.md` のチェックリストを 4 値へ揃え、正本の所在を書き添えた

## [0.44.0] - 2026-08-22

### 変更

- multi-review の分析用 subagent への委譲プロンプトに、結果ファイルへ混入した指示文（レビュー対象コード・CLI 出力由来を含む）をすべて分析対象のデータとして扱い従わない契約を明記した（プロンプトインジェクション耐性。ace-curate の同項と同型で、契約文言は `tests/review-rejection-discipline/` が固定する）

- レビュー用サブエージェント / マルチ CLI レビューの read-only 制約を、起動手順が書かれた場所へ明示した。Git Workflow のセルフレビュー実行方法（`docs-template/05-operations/deployment/git-workflow.md`）に「起動プロンプトへ禁止事項（編集・ファイル作成・ビルド・テスト実行・git 書き込み）を列挙する」規定と理由（並行ビルドの成果物競合・read-only 指示なしエージェントによる working tree / ブランチの書き換え実測）を追記し、multi-review のレビュー実行手順（`skills/multi-review/SKILL.md`）に adapter が CLI ごとの機構で read-only 相当へ狭める旨とレビュー中の作業ツリー変更禁止を明記した。設計文書側にのみ規定があり、実行者が読む手順側に無い所在ズレが原因

- ace-curate の知見抽出（Phase 1: Generate）を、read-only の抽出用 subagent への委譲既定に変更した。subagent が PR diff・PR body・レビューコメント・関連 Issue を読解して知見候補（主張・観点・根拠抜粋・再現性/影響度の見立て・固有文脈の 5 項目）と Reuse 記録の ACE ID だけを親コンテキストへ返し、評価・照合・Playbook への追記・commit はメインセッションの責務のまま変えない。subagent が無いホストは従来どおりメイン収集へ fallback し、空・項目/必須欄欠落の応答は成功扱いせず fallback で抽出をやり直す（「候補: 0 件」の明示報告は成功として区別し、0 件でも Reuse 記録欄は必須）。手順 1 の PR 特定も body・comments・reviews を取得しない形へ絞り、委譲プロンプトには PR 由来の指示文をデータとして扱う契約（プロンプトインジェクション耐性）を明記した。マージ後チェーンでは直前の Issue クローズ照合が同じ PR diff 全文を読んでおり、親での再取得が同一セッション内の二重流入になっていたため（`skills/ace-curate/SKILL.md`）。委譲契約の文言は `tests/ace-curate-commit/` が固定する

- multi-review の結果分析（手順 3-1）を、read-only の分析用 subagent への委譲既定に変更した。subagent は結果ファイル（統合レポート・個別結果）を読解・分類・重複排除し、統合レポート形式の要約だけを親コンテキストへ返す（禁止事項の列挙と追加エージェントへの委譲禁止を指示テンプレートに明記）。subagent が無いホストは従来どおりメインで読み込む fallback を維持し、空・形式違反の subagent 応答は成功扱いせず fallback で分析をやり直す。レビュー全文の親コンテキスト流入はチェーン中最大で、後続工程（Issue クローズ照合・知見抽出・スコープ外判定）が汚れたコンテキストで実行される原因になっていたため（`skills/multi-review/SKILL.md`）。委譲契約の文言（禁止事項列挙・再委譲禁止・INCOMPLETE の未確認引き継ぎ・fallback 分岐・異常応答ガード）は `tests/review-rejection-discipline/` が固定する

## [0.43.1] - 2026-08-21

### 修正

- docs-fact-drift ゲートの数値 claim 走査が**コードフェンスの中身を含む**ようにした。フェンスは例示だけでなく図（`` ```text `` の構成図 / `` ```mermaid `` の依存図）の置き場でもあり、そこに手書きした件数がどのゲートからも見えず静かにドリフトしていた（suite 数で 3 箇所の検出漏れを実測。例示として意図的に古い数字を書いたフェンスは全 claim の全数調査で 0 件だった。将来必要になれば claim の除外列で narrowing する）。実装は `tests/lib/docs-scan.sh` に追加した `ff_docs_claim_body` で、`## Changelog` 節の境界判定は従来どおりフェンスを消したマスクで行う（フェンス内に例示した見出しを本物の節と数えると、以降の本文が走査から落ちる）。selftest に「図の中の件数をずらす → 赤」（text 構成図 / mermaid 依存図の両方）と「フェンス内の Changelog 例示で走査が打ち切られないこと」を追加し、フェンス除外の実装へ戻す変異と境界判定をフェンスを残した本文で行う変異が、それぞれ該当ケースだけを赤化することを実測した。同梱 MCP の `maskClosedSpans` は従来規則（閉じたフェンスの中身を消す）のまま変更していない — 新設の keep-fences モードは対応探索と優先順位（先に開いたマーカーが勝つ / 未閉鎖 opener はその行だけ飛ばす）を既定モードと完全に共有し、消すかどうかだけが異なる走査側の拡張で、検索用マスクとしての MCP 側と規則の乖離は生じない

## [0.43.0] - 2026-08-21

### 追加

- `docs-template/05-operations/deployment/review-response-policy.md` の対応フローに「指摘を却下（スキップ）するとき」の検証要件を追加した。却下理由が技術的制約の主張（「提案コードはコンパイルしない」等）であるときは、その制約を 1 変数ずつ切り分けて実測する（「提案コードが落ちた」は原因の特定ではなく、再現時に複数要素を同時に変えていたなら各要素を単独で戻して確かめる）。却下理由をコードコメントに残す場合は実測した範囲だけを書き、将来のレビュアーへの指示形（「提案するな」「使うな」）は書かず事実の記述に留める。指摘の趣旨と添えられた実装の正しさは別物として扱い、提案コードが通らないことを指摘の反証にしない。動機は、複数要素を同時に変えた再現による誤診断が docblock に指示形で固定化され、後続レビューの正しい再提案まで拒否される状態が利用側リポジトリの連続 2 PR で実測されたこと。実測要求の発動条件は技術的制約の主張に絞り、設計方針・スコープ判断による却下は従来どおり理由の記録のみでよい（全却下への一律実測要求へ侵食してレビュー速度を落とさない）。契約は `tests/review-rejection-discipline/` が静的に固定する: 4 要件と発動条件は対象節を抽出した節スコープで検査し（文言が別節へ散った偶然一致では緑にしない）、義務文の針は句点まで含めて「実測することが望ましい」のような義務→推奨の弱体化も赤くし、番号付き要件の個数・順序（1234）、対応フローからの導線、multi-review が Suggestion の採否処理をポリシーへ委譲する行（全文針。ポリシー文書へのファイルリンクの有無までは固定しない）、検査総数（14 件）を縛る。義務→推奨の弱体化・絞り込み句の削除・要件の節外移動・旧フロー行への復元・委譲行の破壊の 5 変異が赤化することを実測した

## [0.42.0] - 2026-08-21

### 追加

- 推奨カスタムラベルに `testing`（テスト整備）を追加し、13 件から 14 件にした（`docs-template/scripts/setup-github-labels.sh` の `LABEL_DEFS`、`docs-template/05-operations/deployment/github-setup.md` の表・手動例、`skills/setup-github-labels/SKILL.md` の件数・軸別表）。out-of-scope-issue の type 系統は従来から `testing` ↔ `test:` の対応を例示していたが、供給側に定義が無く、verify-then-skip（実在するものだけ付ける）の構造上「起票は成功したままラベルだけ黙って落ちる」状態が残っていた
- 推奨ラベル・セットアップの契約検査 `tests/github-labels-setup/` を構造強化した。ラベル名の正本を検査スクリプト内の単一列挙に固定して behavioral 期待と件数を導出化し（正本と `LABEL_DEFS` は位置比較で並べ替えを検出、重複は導出件数と正本の一意性自己検査の組で検出）、`gh label delete` 案内の対象を期待集合との完全一致 + 定義済みラベルとの case-insensitive 交差で照合、手動セットアップ例抽出の節スコープ化（節外・インデント行を拾わない対照付き）、`setup-github-labels` SKILL.md 軸別表を照合の 4 箇所目として追加、途中 1 件だけ作成失敗する stub モードによる CREATED / FAILED 振り分け・継続試行・非 0 終了の実測、報告行照合の行境界アンカー化、導出器の語数自己検証、実行検査数の侵食ガード（全検査成功ラン限定の完全一致）を追加した。正本の片側追加・全写し同時重複・delete 案内の矛盾・節外移動・軸別表の欠落・最初の失敗で試行が止まる変異・検査の無効化の 7 変異が赤化することを実測した
- 起票スキル（create-issue / out-of-scope-issue）が参照するラベル名を機械抽出し、供給側（`LABEL_DEFS` ∪ GitHub デフォルトラベル allowlist）に含まれることを照合するゲート `tests/issue-label-supply/` を追加した。抽出はラベル系統表・シェル代入・`--label` 引数の 3 経路で、`feat:` のような conventional-commit プレフィックス例示や変数渡しは除外する。allowlist は本文の GitHub デフォルトラベル表から導出し（直書きの写しを増やさない）、参照数はファイルごとに固定して抽出の空振り（0 件化）を赤にする。参照側にだけラベル名を足す変異・供給側から 1 件消す変異が赤化することを実測した

## [0.41.0] - 2026-08-21

### 追加

- SessionStart にスキル実体ドリフト検査を追加した。`plugins/<plugin>/skills/` を持つチェックアウトで、リポジトリのスキル集合とインストール実体（`~/.claude/plugins/cache` / `marketplaces` / `CLAUDE_PLUGIN_ROOT`）を照合し、リポジトリに在るがどの実体にも無いスキル名を名指しする。ユニーク version が 2 以上のときは 1 つだけを最新と見なさず全パスと version を列挙する。スキル集合が一致し version が 1 種類なら無音（同一 version の cache と marketplace checkout は通常構成。version 差だけの 1 実体は更新通知 hook の管轄）。インストール実体を 1 つも見つけられない環境は「検出不能」と報告してセッションは止めない（fail-open）。古い cache の削除は通知と手順提示に留め、hook 自身は破壊的操作をしない。オプトアウトは `FF_DEV_TOOLKIT_SKIP_SKILL_DRIFT_CHECK=1`。回帰は `tests/skill-drift-check/` が 4 つの振る舞いと、差分検出を落とす変異 / 併存列挙を 1 件に潰す変異の検出力を固定する

## [0.40.0] - 2026-08-21

### 変更

- `scripts/multi-agent.sh` の統合レポートの `CRITICAL_BLOCK` マーカーを観点別に段階化した。マーカーを立てるのはブロック観点（非ブロック名簿に載っていないすべての観点。同梱観点では code-review / security-analysis / error-handler-hunt / comprehensive-review）の Critical だけとし、非ブロック観点（既定名簿: comment-analysis / test-analysis / type-design-analysis / code-simplification）の Critical は本文に従来どおり Critical として現れたまま、`<!-- CRITICAL_NONBLOCK -->` の注記（修正必須だが単独では push ゲートを再発火させない）へ格下げする。文言指摘だけのためにフルゲート（全観点の再レビュー）を回し直す運用コストを外し、セキュリティ・正当性の Critical は従来どおり fail closed を維持する。名簿は denylist で、未知・未列挙の観点はブロック側へ倒れる（allowlist だと新設のセキュリティ系観点が名簿更新漏れで黙って非ブロックへ落ちる）。上書きは env `MULTI_AGENT_CRITICAL_NONBLOCK_PERSPECTIVES`（空白またはカンマ区切り。空文字の明示指定は全観点ブロック = 旧挙動）> `.claude/agent-config.yaml` の `review.critical_nonblock_perspectives`（1 文字列。YAML リストで書くと警告して既定名簿へ落とす）> 既定の順で、config は既定名簿への追加ではなく置換。判定不能（未閉フェンス・awk 失敗）は従来どおり「Critical あり」へ倒すが、倒した先の重さはその観点の段階に従い、マーカー/注記の本文では実所見（Critical issues detected / Critical findings）と判定不能（Unparseable result treated as critical）を別の行で区別する — 従来はマーカーの有無だけが手掛かりで、判定不能の観測が stderr にしか残らなかった。契約は `tests/multi-agent-critical-marker/` を 9 検査から 49 検査（実 yq が無い環境では 43）へ拡張して固定する: run_case（既定名簿 4 観点の格下げ・非ブロック観点の Critical なしで注記も出ないこと・名簿外観点の fail closed・env 空文字復帰・env 上書きとカンマ / タブ区切り受理・未閉フェンス×非ブロック・config 単独 / 置換 / env との優先順位・awk 失敗の fail closed とその観点別分類・ブロックと非ブロックの混在）+ インライン検査（消費側 grep 非衝突・判定不能文言の区別・YAML リスト警告・混在時の観点名帰属）+ 検査総数アサート。config 層は suite が書く最小 YAML だけを決定的に解釈する yq stub で常時検査し、実 yq が居る環境では代表照合と YAML リスト分岐を実 yq でも走らせて stub との乖離を検出する。既定名簿の縮小・空文字の未設定同一視・マーカー名衝突・membership 反転・判定不能ルーティング退行・タブ正規化の欠落・YAML リスト検知の欠落の 7 変異が赤化することを実測した
- **消費側ゲートの判定式の正**を、裸の `CRITICAL_BLOCK` への部分一致 `grep -q` から**マーカー全文**の固定文字列一致 `grep -qF -- '<!-- CRITICAL_BLOCK -->'` へ変更した（`docs-template/05-operations/deployment/multi-cli-review-orchestration.md` のゲート例と `deployment/git-workflow.md` の判定表）。連結されるレビュー本文は Verdict 語彙やマーカーの引用として同じ文字列を含みうるため、部分一致のままだと非ブロック観点だけの実行でもゲートが誤発火し、観点別段階化がその経路で無効になる（実レビュー成果物で実測）。本文がマーカー行そのものを逐語引用した場合は全文一致でも発火する（誤ブロック側 = 安全側の残余）。既存プロジェクトの pre-push フックを部分一致で書いている場合は判定式の更新を推奨する。`git-workflow.md` の判定表は「各エージェントの Verdict」（PASS / NEEDS_WORK / CRITICAL_BLOCK）と「統合レポートのマーカー」（オーケストレータが付与、エージェントは出力しない）の 2 層に分離し、Verdict 語彙とマーカーの混同 — エージェントに `CRITICAL_NONBLOCK` を出力させる誤読 — を封じた。実測は `tests/docs-gates-runtime/` に「裸の言及 + 非ブロック注記のみはブロックしない」fixture を追加して固定し、部分一致へ戻す変異が赤化することを確認した

- `/validate-docs` の内容チェック（プレースホルダー残存）に免除区分を条文化した。閉じたコードフェンス、閉じた HTML コメント、同一行内で対になった単一バックティックのインラインコードスパンは検査対象外とする。閉じていないフェンス / コメントは除外区間にしない（閉じマーカー探索だけを打ち切り、開始行の本文は残して後続を走査する）。記入雛形は閉じたフェンスまたは閉じた HTML コメントに置く場合に限り残してよい。表セルなどフェンスに入れられない位置の変数スロットは具体例へ置換し、未記入のテンプレート骨組みは実体または「該当なし（理由）」へ置換する。これまではフェンス / コメント内の記入雛形も検出対象になり得た。規則の正本はスキル側であり、消費プロジェクトの MASTER.md へ委譲しない。機械照合は `tests/validate-docs-placeholders/` が fixture のトークン残存数で固定し、除外範囲の拡大 / 縮小は selftest が赤化を実測する。走査は `tests/lib/docs-scan.sh` のマスクを Frontmatter / 件数ドリフト検査と共有する

## [0.39.0] - 2026-08-21

### 追加

- `tests/sync-sha-contract/` を追加した。SSOT モノレポの公開同期手順が commit メッセージへ記録する SSOT SHA を「実際に同期した内容（同期実行時に控えた HEAD）」から採ること・commit 前に HEAD の不動を突合すること・ブランチ ref から採る旧形式が復活しないことを静的に固定する。ブランチ ref は同期実行後に並行マージで進みうるため、そこから SHA を採ると未同期コミットを「反映済み」と記録し、同期 drift 検知が取り残しを 0 件と報告する（fail-open）。検査対象の手順書は SSOT 側専用のため、公開リポジトリの checkout では suite は skip する

- スキル未解決時のフォールバック手順（README / `docs-template/05-operations/DEPLOYMENT.md` / `deployment/git-workflow.md` / `deployment/workflow-principles.md` の同一文言）に、プラグインが複数ディレクトリへ分割インストールされ一部スキルが当該セッションのレジストリに載っていない場合の突き合わせ手順を追加した。名前候補をすべて試しても解決しない場合、リポジトリ内の実体（`plugins/<プラグイン名>/skills/<スキル名>/SKILL.md`）とインストール済みプラグインディレクトリの中身を突き合わせ、リポジトリ側の SKILL.md を読んで手順に従う（スキルが存在しないと結論しない）。全サイトへの伝播は `tests/retrospective-contract/` の針で固定し、句単位の削除変異を `tests/retrospective-contract-selftest/` が常設実測する
- レビュー対応の fix commit で実装が Issue の受け入れ条件（AC）の前提を超えた／変えた場合、その場で Issue 本文の該当 AC を実装に合わせて更新する（変わった理由を 1 行添える）ことを `docs-template/05-operations/deployment/git-workflow.md` の「レビュー対応の原則」、`workflow-principles.md` の原則1（ノンストップフロー）、`review-response-policy.md` の対応手順に明記した。`close-issue` スキルは Issue 本文に書かれた AC の文言を基準に照合するため、更新を後回しにすると達成済みの AC が未達と誤検知される
- `skills/close-issue` の AC 照合（手順 3）に「未達」と「AC が実装より古い」の区別を追加した。後者は実装の手戻りではなく、Issue 本文の該当 AC を実装に合わせて更新（変わった理由を 1 行添える）して再照合すれば解消する。この経路は実装が AC の意図を満たしたまま前提が置き換わった／強化された場合に限り、AC を弱める方向の書き換えには使えない。更新は手順 5 と同じ競合確認手順で行う。チェックボックス更新（手順 5）の「本文を書き換えない」規則には、この経路と手順 4 のユーザー明示によるスコープ変更の 2 経路だけを例外として列挙した。これらの規約文言は `tests/closing-keyword-guard/` が固定する
- `docs-template/04-quality/TESTING.md` §10 に「変異注入の適用確認」節を追加した。変異注入で検出力を測るとき、適用に失敗しても「テストが緑」という出力は検出失敗時と同じになるため、(1) 変異をシェル補間（`python3 -c "..."`）で書かずクォート済みヒアドキュメントでファイル化する、(2) 対象文字列の出現回数を明示の条件分岐で検査し適用失敗を非 0 で即座に落とす（Python の `assert` は `-O` 実行で消えるため使わない）、(3) 報告には「適用の成否」と「検査結果」を併記する、の 3 点を規範化した。節の主要文言・出現回数検査と適用失敗時に後続へ進まないコード行は `tests/docs-gates/` が固定する

## [0.38.0] - 2026-08-20

### 追加

- 推奨カスタムラベルを 5 件から 13 件へ拡張した（`docs-template/scripts/setup-github-labels.sh` の定義と `docs-template/05-operations/deployment/github-setup.md` の推奨ラベル表・手動セットアップ例）。追加したのは優先度の 4 段階（`priority:critical` / `priority:high` / `priority:medium` / `priority:low`）、発生源の印である `follow-up`、GitHub デフォルトに対応が無い種別のうち `refactor` と `chore`、そして親子関係を束ねる `epic`。動機は、`create-issue` が種別ラベルと優先度ラベルを、`out-of-scope-issue` がさらに `follow-up` を付与しようとするのに、セットアップ側がそれらを 1 件も作っていなかったこと。両スキルは実在しないラベル名を渡すと起票そのものが失敗するため verify-then-skip（実在するものだけ付ける）で動いており、**失敗せずラベルだけが落ちる**ため未整備が表面化しにくい。既存 5 件の名前・色・説明は変更していないため、再実行しても既存ラベルには触れない
- `epic` は作ると他スキルの分岐が開くラベルであることを、スクリプト・`github-setup.md`・スキル手順の 3 箇所に明記した。`out-of-scope-issue` はこのラベルの実在を「大枠 Issue を Epic 相当で管理しているか」の判定に使い、実在すれば open な Epic を照会して、該当領域だと確信できる場合に限り follow-up Issue 本文へ Epic 番号を記載する（Epic 側のチェックリストへ追記する場合は既存 Issue 本文の全置換を伴う）。親子関係を運用しないプロジェクトではこの 1 件だけ作成対象から外せる（残る 12 件は分類が増えるだけで分岐を開かない）

### 変更

- `chore` の扱いを「廃止ラベル（削除を案内）」から推奨カスタムラベルへ反転した。`github-setup.md` の保守タスク運用指針は依存更新・ビルド・CI・開発ツールを `chore`、機能変更のないリファクタリングを `refactor` へ振り、削除案内は GitHub デフォルトと役割が重複する `feature` / `fix` / `docs` の 3 件に限定した。従来の指針が保守タスクを「ラベルなし」へ流していた一方で、起票スキルは同じ作業へ `chore` を付けようとしており、文書と実装が正面から食い違っていた。バージョン方針は変えていない — 追加した 8 件はいずれも Release Drafter の `version-resolver` にも `categories` にも載せないため、`default: patch` 相当・リリースノート非掲載のまま

### 修正

- 消費プロジェクトの `scripts/codex-review.sh` が setup 時点の sidecar だけを恒久参照し、Codex に新しい ff-dev-toolkit が入っていても Claude cache の旧版でレビューする問題を修正した。明示指定を最優先に、Codex/Claude cache を横断した semantic version 最大（同版は Codex 優先）、sidecar の順で解決する。実行前に version・source・root を表示し、配置済み shim と解決先テンプレート、plugin version と `agent-config.yaml` の版が食い違う場合はレビューを始めず拒否する。setup は shim が同一でも sidecar を更新し、sidecar 自体も一時ファイルからの rename で原子的に置き換える
- `codex-review.sh --review-context-file` を追加し、前回レビューと通過済みゲートの証拠を review prompt へ引き継げるようにした。コンテキストは命令ではない untrusted data と明示し、解消済み論点の反復を避ける一方、現在差分で再発した問題や証拠の無い主張は抑制しない

### ドキュメント

- スキル未解決時のフォールバック 1 行（README / docs-template の DEPLOYMENT・git-workflow・workflow-principles、全サイト同一文言）を拡張し、`Unknown skill` を「スキル不在」と誤結論しないための手順を追加した。名前候補 1 つの失敗と別レジストリ（claude.ai 側）の空振りだけを根拠に、実在する必須スキル（レビュー等）をスキップしてマージした実測事例が動機。追加したのは (1) 実名をセッションの利用可能スキル一覧から検索して確かめる、(2) プレフィックスの有無それぞれの名前を試す（別名として共存しうる）、(3) `ListSkills` のような claude.ai 側レジストリを返すツールの空振りは不在の証拠にならない、の 3 点。片側 drift は `tests/retrospective-contract/` の伝播針（既存 1 針 + 新 3 針 × 全サイト）が検出し、検出力は selftest の変異注入で実測済み（フォールバック行削除の期待赤化 1→4 件、針ごとの個別空振りも実測）。侵食ガードの期待検査数は 63→78 / 58→70 へ更新

## [0.37.0] - 2026-08-20

### 追加

- テストランナー `tests/run-all.sh` に高速モード（`FF_RUN_ALL_FAST=1`）を追加した。suite 名が `-selftest` で終わる suite を実行対象から除外する。selftest の大半はゲート本体の検出力を変異注入で実測するもので、検査対象を変更しない限り結果が変わらないのに、既定一覧では 76 suite 中 18 suite が所要時間の 53.9% を占めていた（追加時点の実測）。判定は `-selftest` の命名規約のみで除外名簿を持たないため、新規 selftest も自動的に除外対象になる。その代わり、対になる本体 suite を持たず live な検査を単独で担う selftest も除外されるため、除外された suite が担う検査（ゲート検出力と一部の live 検査）はフル実行（環境変数なし）まで未検証になる — この旨はサマリーへ件数・suite 名つきで明示される。既定（環境変数なし）の挙動は従来どおり全 suite 実行のまま変えていない。除外は環境都合の skip とは別勘定で報告され、必須 suite の skip 判定には掛からない。除外で実行対象が 0 件になる場合は成功として記録しない

## [0.36.0] - 2026-08-20

### 追加

- `/create-issue` の受け入れ条件（AC）粒度チェックに、Definition of Done が指す既存成果物の実在確認を追加した。既存のファイル・ゲート・スクリプトの「更新」を含む項目がある場合のみ、対象の実在を作業リポジトリ内で確認し、見つからなければ「更新」ではなく「新設」と書き分ける。実在しない対象の「更新」を約束した項目は、マージ直前の受け入れ条件照合で根拠を示せず、そこで書き直しを迫られる。起票時に 1 度確認しておけば、この手戻りが起きない。新規作成のみで既存成果物を参照しない項目には要求しないため、常時のノイズにはならない
  - あわせて `/refine-issue` の説明が `/create-issue` の粒度チェックを項目数付きで書いていた 2 箇所を、正規ソースへの参照へ改めた。項目が増減するたびに参照側が事実と食い違う形になっていたため

## [0.35.0] - 2026-08-20

### 追加

- 対応ホストの `Stop` hook から `/retrospective` を自動継続するようにした。初回の応答終了時だけ振り返りプロンプトを返し、ホストの `stop_hook_active` または最終応答の振り返り結果がある継続後は終了を許可するため、無限ループと stale marker を作らない。`RETROSPECTIVE_MODE=ask` で実施前確認、`off` と一般的な別名で自動発火を無効化できる。不正な hook 入力は無音で終了し、Node.js 不在は応答をブロックせず復旧方法を通知する。stdin は 2 秒で打ち切る
- 自動振り返り hook の正常系、二重再入防止、ask/off、不正入力、Node.js 不在、stdin 上限、filesystem 無副作用、登録内容を実行する 18 検査の回帰ゲートと、主要契約の 14 変異を赤化する self-test を追加した
- `multi-agent.sh` / `/multi-review` に `--resume` を追加した。同じ task・CLI・base・HEAD・perspective 集合・設定・レビュー入力で一部観点だけ失敗した場合、成功済み結果を内容 hash 付きキャッシュから再利用し、失敗・timeout・欠落・破損した観点だけを再実行する。timeout は延長再試行のため identity から除外し、それ以外の入力変更は新規実行へ倒す。統合レポートは全期待観点を維持し、各節へ `reused` / `executed` を表示する

### ドキュメント

- ワークフローチェーン（`/merge-cleanup` → `/ace-curate` → `/retrospective`）を記述する全文書（README / docs-template の DEPLOYMENT・git-workflow・workflow-principles）に、スキル未解決時のフォールバック 1 行を追加した。チェーン手順は文書側がプラグインより新しくなりうる（docs-template は展開先プロジェクトに残り、README は常に最新が読まれる）ため、少し古いプラグインを導入した利用者が手順書どおりに実行すると `Unknown skill` で必ず止まっていた。文言は全文書で同一: 「プラグインを更新するか、インストール済みプラグインの `skills/<スキル名>/SKILL.md` を直接 Read して手順に従う」。最小プラグイン版の併記ではなくフォールバックを採ったのは、版数はリリースのたびに腐る一方、この 1 行は版に依存せず将来追加されるスキルにも同じように効くため。片側だけ書き換わる drift は `tests/retrospective-contract/` の伝播検査が検出する（検出力は selftest の変異注入で実測済み）

## [0.34.0] - 2026-08-19

### 追加

- `/merge-cleanup`: 未コミット変更ガードの対象外にするパスを `FF_MERGE_CLEANUP_IGNORE_PATHS`（`:` 区切りの glob）で指定できるようにした。常駐ツールが特定ディレクトリを書き続けるリポジトリでは作業ツリーが dirty なのが定常状態で、ガードは「異常の検出」ではなく毎回の中断要因になり、cleanup が一度も完走しないため
  - 除外が効くのは「中断しても何も消えない」ガードだけ（呼び出し元 worktree の確認と、base ブランチを保持する別 worktree の退避判定）。worktree 削除前の clean 確認は対象外で、除外指定があっても未コミット変更のある worktree は削除しない
  - 空のパターンを含む指定（先頭・末尾・連続する `:`）は、pathspec として全パスに一致してガードを無効化するため中断する。前後に空白の付いたパターンも、何にも一致せず「設定したのに効かない」状態になるため中断する
  - 除外を適用した `git status` が失敗した場合は「変更なし」とみなさず中断する。exit 0 でも stderr へ警告が出た場合（作業ツリーを完全には走査できていない可能性がある）、base ブランチを保持する別 worktree の判定では中断する
  - 対象外にした変更は件数と一覧を実行ログへ出す。指定はあるのに 1 件も一致しない場合と、全パスに一致するパターンでガードが事実上無効になる場合も、その旨を出す
  - 恒常的に dirty なリポジトリでは、毎回環境変数を手渡しするのではなく設定ファイルの `env` へ書く運用を推奨（スキル文書に記載）

## [0.33.0] - 2026-08-19

### 変更

- `/merge-cleanup` のリモートブランチ削除が失敗したときの扱いが、Step 4（対象 PR の head）と Step 6（リモート取り残しの掃除）で割れていたのを揃えた。同じ関数の同じ戻り値に対して、Step 4 は即時中断、Step 6 は失敗として記録して続行、と非対称だった。この戻り値には `stale info` 後の ref 再取得失敗（ネットワーク断など、対象ブランチの状態とは無関係な事象）が含まれるため、Step 4 側では一過性の失敗で `[gone]` ブランチ削除・worktree トランスクリプト回収・取り残し掃除・最終検証が丸ごと未実施のまま終わっていた。今回から Step 4 も失敗として記録して続行し、終了コード 2（PARTIAL）とサマリーの失敗項目で報告する。**どの分岐でも「削除していない」点は変わらない**ため、続行しても誤削除は起きない（lease 拒否によるマージ後 push の保護もそのまま）。判断軸は「壊れたとき誰の何が止まるか」で、リモート削除の失敗が止めるべきなのは当該ブランチの削除だけであり、ローカル側の掃除を巻き込む必然性が無い。併せて、Step 4 で失敗した head が Step 6 の (名前, OID) 照合で再試行されて消えた場合に、サマリーの「対象 PR のリモートブランチ」が `failed` のまま同じサマリーの「自動削除したリモート取り残し」と食い違わないよう、再試行の結果でサマリーを更新するようにした（削除できたら `deleted_by_leftover_retry`、その時点で既に消えていたら `already_missing_at_leftover_retry`。1 回失敗した事実は失敗項目に残るので PARTIAL のまま）。Step 4 の失敗中にリモートが別 OID へ進んだ場合は (名前, OID) 完全一致のガードで Step 6 の候補にならないため、更新済みブランチが再試行で消えることはない。あわせて、削除の直後に走る**削除反映の `fetch --prune`** も同じ扱いへ揃えた。ここだけ `die` のままだと、リモート削除失敗の主要因（ネットワーク断）でその 2 行先が中断し、上の判断が成立しないため。prune が飛んでも安全側にしか外れない（ref は Step 3 の `fetch` 時点まで新しく、「消えたはずのブランチが `[gone]` に見えない」＝処理対象が減るだけ）。破壊的処理より前にある Step 3 の `fetch --prune` は従来どおり致命的のまま。失敗項目には失敗の最初の非空白行を添えて、原因（権限 / ネットワーク / ブランチ保護）がサマリーまで届くようにし（`cat ... || echo '詳細不明'` は空ファイルで発火せず、サイズ検査でも足りない — 何も出力せずに失敗した push では改行 1 バイトが書かれるため、中身に非空白行があるかで判定する）、再試行も失敗した場合は 2 行目を「Step 6 の再試行も失敗」と書き分ける（同じ文言が 2 行並ぶと「2 本失敗した」と読めるため）。この版より前に入れた「再取得失敗や期待 OID のまま削除に失敗した場合は fail-closed で停止する」という扱いは、本項目が置き換える。回帰は `tests/merge-cleanup/verify.sh` が固定する（再取得失敗 / 期待 OID のまま残存の 2 経路で終了コードと失敗項目の表示、再取得失敗の経路で後続 Step の到達と `[gone]` ローカルブランチが実際に消えること、Step 6 再試行の成功 / ref 消失 / 別 OID への進行 / 再試行も失敗の 4 分岐でのサマリー整合と保護、削除反映 `fetch --prune` 失敗時の続行と、その後も `[gone]` ローカルブランチが実際に消えること、リモート ref が残る対象のローカルブランチを掃除しないこと、原因が空の場合のフォールバック）

## [0.32.1] - 2026-08-19

### 修正

- review タスクの指摘が対象 diff の外へ漏れる問題を 2 層で修正した。実レビューで、error-handler-hunt 観点だけが差分外ファイルの問題を CRITICAL 込み・無印で報告し、消費側が毎回 diff と照合して「自分の変更への指摘」と「たまたま目に入った既存コードの指摘」を仕分ける必要があった。原因は (a) review の CLI は read-only サンドボックスでリポジトリ全体を読めること、(b) review の 8 観点のうち error-handler-hunt だけが検査範囲（何を対象にするか）への言及を持たなかったこと。対応として `scripts/perspectives/review/error-handler-hunt.md` に他観点と同じ「変更されていない部分の問題は報告しない」スコープ宣言を追加し、`scripts/adapters/adapter-common.sh` の build_prompt(review) の Execution Boundary に「差分外への指摘は `[OUT-OF-DIFF]` を前置する」ラベル契約を全 CLI 共通で追加した。差分外への言及を意図的に許す観点（security-analysis のセキュリティ境界確認など）があるため一律禁止にはせず、無印の指摘 = 差分内という仕分け契約にしている。回帰は `tests/review-diff-scope/` が固定する（全 review 観点のスコープ言及 + ラベル契約がプロンプトへ届くこと。検出力は両修正の変異で実測済み）

## [0.32.0] - 2026-08-19

### 追加

- 公開対象の実変更を常にタグ付きリリースへ含める「毎 sync リリース運用」を機械強制する検査を、開発元リポジトリの同期手順に追加した。前回 sync 以降の公開対象の実変更・CHANGELOG の `[Unreleased]` 項目・`plugin.json` の version と公開側最新タグの関係から判定し、「実変更 + `[Unreleased]` 非空 + version 据え置き」は「リリース準備が必要」、「実変更があるのに `[Unreleased]` が空」は「CHANGELOG 記載漏れの疑い」として sync 前に非 0 で止める（公開 README などの告知不要なメタ変更のみの差分と、CHANGELOG 文末の比較リンク行のみの差分は green — 後者は version 据え置きが正）。判定材料が取得できない場合（公開側 clone 不在・sync 基点の解決失敗・タグ 0 件・version 取得不能など）も fail-closed で止めつつ、「検査不能」を別の終了コード（exit 2）と機械可読なメッセージ行で区別する。検出力は `tests/release-required-selftest/` が隔離した疑似リポジトリ fixture への変異注入（判定表の各分岐 8 種 + 検査不能 6 経路 + 検査総数ガード）で実測する。この suite はライブリポジトリの状態を検査しない — 「実変更 + `[Unreleased]` 非空 + version 据え置き」は開発中の状態としては正常（リリース準備は sync 直前に行う）で、常時ゲートに載るのは検出力の実測だけである。検査スクリプト本体は開発元リポジトリ側にあり、本リポジトリの checkout では当該 suite は skip する

### ドキュメント

- `docs-template/scripts/ace/README.md` の実装境界説明と PLAYBOOK テンプレートの「行数バジェット例外の有効条件」に、エントリブロックの終端 `---` が無い場合のフォールバック規則（原文で最後の非空行までが範囲。HTML コメント行はファイル上非空なので範囲に含まれ、ブロック末尾に置いた例外宣言も有効）を明文化した。v0.31.0 の修正（[報告](https://github.com/feel-flow/ff-dev-toolkit/issues/12)）で確定した挙動だが、利用者向け文書に規則が書かれておらず、同じシナリオに当たった読者が実装を読まないと範囲を確定できなかった

## [0.31.0] - 2026-08-19

### 追加

- `/retrospective` スキルを新設した（`skills/retrospective/`）。ワークフローチェーンの末尾（`/merge-cleanup` → `/ace-curate` → `/retrospective`）で毎回セッション振り返りを実施し、そのセッションで実測した手戻り・無駄時間からプロセス/ツール改善を最大 3 件提案する。`/ace-curate`（コード・設計のプロジェクト知見 → ACE Playbook）とは責務が別で、こちらはプロセス/ツール/スキルのメタ知見をユーザーへの提案（承認後に各リポジトリへ Issue 起票）として出す。改善候補が実測で見つからないセッションでは「振り返り: 改善候補なし」の 1 行で終了し、提案をひねり出さない。毎回実施がノイジーな環境向けに、引数 `ask` または環境変数 `RETROSPECTIVE_MODE=ask` で実施前確認式へ切り替えられる。あわせて `docs-template` の git-workflow / workflow-principles 文書と `skills/ace-curate` の完了案内にチェーン末尾としての位置づけを記載した
- `tests/retrospective-contract/` に、`/retrospective` の規定とワークフローチェーン記載の相互整合を固定するゲートを追加した。チェーン（`/merge-cleanup` → `/ace-curate` → `/retrospective`）は SKILL 2 本・docs-template 3 文書・README（このリポジトリではルート 1 種）へ表記を変えて書かれており（バッククォート付きの 3 コマンド表記・中間を「ACE」と書く原則ブロック・裸の `Retrospective` を使う冒頭サマリ・括弧で説明が挟まる一覧表）、片側だけ消えても既存ゲートは検出できなかった（スキル数の整合ゲートは件数のみ、手書き件数のドリフト検査は `docs/` のみを見る）。提案上限と改善候補なしの 1 行報告は `skills/retrospective/SKILL.md` から導出し、消費側文書へ同じ値が伝播しているかを照合する（抽出できない表記へ変わった場合や、異なる上限が併存する場合は fail-closed で赤）。提案の出力形式（実測・起票先・期待効果の各欄）と frontmatter の trigger 語も固定する。検出力は主張ではなく実測で、`tests/retrospective-contract-selftest/` が変異（チェーン記載の各導線からのコマンド削除・提案閾値 / 承認境界 / read-only 境界 / ask モード / 出力形式 / trigger 語 / 責務分離 / 消費側伝播の契約行削除・上限の片側書き換え・上限の併存・上限と 1 行報告の抽出不能化・ゲート自身の針数ガードの縮み）を隔離 fixture へ注入し、狙った検査が赤化すること、および**赤くなった検査の総数が宣言した期待値と一致する**ことを確認している（同一行に複数の針が乗る箇所では巻き添えが 2〜4 件になるのが正常）。ゲートが実行した検査の総数も縛っているため、検査そのものが削除される侵食も赤くなる。fixture は実行環境の配置を写し、モノレポ側では公開リポジトリ配置を模した第 2 fixture も回すので、公開側でだけ壊れる経路も同じ suite で実測される

### 修正

- `docs-template/scripts/ace/check-category-size.ts` の `countBudgetExceptions()` と `ace-refine-report.ts` の `measureEntryLines()` で、エントリブロックの終端 `---` が無い場合のフォールバック（末尾空行の切り詰め）が、**ブロック末尾に置いた行数バジェット例外の宣言マーカーを自分のブロック外へ押し出す**問題を修正した（[報告](https://github.com/feel-flow/ff-dev-toolkit/issues/12)）。切り詰めの空行判定を HTML コメント空白化後の行で行っていたため、マーカー自身（HTML コメント）が空行として飛び越され、「宣言がブロックの末尾コンテンツ」かつ「エントリ直後に `---` が無い」の 2 条件が揃うと check 側は `declared` に数えず、refine 側は `hasException` が false に落ちていた（最終エントリに限らず発火する。報告元の運用ではマーカーをエントリ本文の末尾に置いており、その形ほど発火していた）。判定を**原文の行**基準へ変更し、ファイル上非空の行（HTML コメント行を含む）で切り詰めを止めるようにした。原文が空行なら空白化後も必ず空行なので、これまで正しく数えられていたケースの挙動は変わらない。なお本修正により、終端 `---` の無いエントリのブロック末尾にある HTML コメント行は（宣言マーカー以外も含めて）今後は行数計測に含まれる — ファイル上の占有行数という計測の意味論どおりで、`---` があるエントリでは元から数えていた行である。あわせて同報告の提案に従い、`countBudgetExceptions()` が同じ見出しに対して 2 回計算していたブロック始点の導出を単一計算へ寄せた（挙動は不変。境界ロジックの将来変更時のズレ防止）

## [0.30.0] - 2026-08-18

### 変更

- `/init-docs` の初期セット 20 ファイルのテンプレートすべてに YAML Frontmatter（必須6フィールド: `title` / `version` / `status` / `owner` / `created` / `updated`）と文書末尾の `## Changelog` セクションを付与した。従来はコア7文書 + 2 文書のみが Frontmatter を持ち、残り 11 文書（`CONSTRAINTS` / `API` / `DATABASE` / `CONVENTIONS` / `INTEGRATIONS` / `VALIDATION` / `GLOSSARY` / `DECISIONS` / `ROADMAP` / `TASKS` / `RISKS`）は Frontmatter が無いため `/validate-docs` の拡張文書チェック（Frontmatter を持つ場合のみ検証するオプトイン設計）の対象に入らず、検証から静かに漏れていた。あわせて「Frontmatter を要求するのは仕様文書のみで、補助文書（`GETTING_STARTED*.md`・`SETUP_*.md`・README・運用ガイド等）には付与しない」という線引き規則を `skills/init-docs` に明文化した。

### 追加

- `tests/docs-template-frontmatter/` に、初期セット 20 文書の構造契約（Frontmatter 必須6フィールド・SemVer / status 値域・changeImpact の小文字値域・文書末尾の `## Changelog`・`skills/init-docs` のディレクトリ構造ツリーとの集合一致）を fail-closed で固定するゲートを追加した。`/validate-docs` の拡張文書チェックはオプトイン設計のため、テンプレートから Frontmatter が欠落する回帰はどの既存 suite も検出できなかった。検出力は主張ではなく実測で、`tests/docs-template-frontmatter-selftest/` が 10 種類の変異（Frontmatter 除去・必須フィールド欠落・SemVer / status / changeImpact の値域違反・Changelog 除去・ファイル削除・Frontmatter 未閉鎖・ツリー片側更新・ツリー抽出の空振り）を fixture へ注入し、狙ったケースだけが赤化することを確認している`changeImpact` は初版では省略し初回変更時に追加する（MASTER テンプレートの文書管理ルール準拠）。あわせて ROADMAP テンプレートのロードマップ変更履歴表から初版以外の例示行を削除した（`/validate-docs` が「更新履歴に初版以外のエントリがある」ことを changeImpact 要求の根拠にするため、初期化直後の文書が誤って未達判定になる）

### 追加

- 対象プロジェクトの `docs/` を検査する 2 つの回帰ゲートを追加した（`tests/docs-frontmatter-repo/`・`tests/docs-fact-drift/` と、それぞれの検出力を測る selftest）。いずれも `docs/MASTER.md` を持たないチェックアウトでは行頭 `○ skip` で終わる。

  - **Frontmatter 付与規則のゲート**: `/validate-docs` の Frontmatter スキーマチェックは「Frontmatter を持つ場合のみ検証する」オプトイン設計なので、Frontmatter が無い文書は「違反ゼロ」ではなく「検証対象外」として静かに緑になる。新設ゲートは `MASTER.md` §文書運用ルール の**付与対象表（§関連ドキュメント の索引 + ACE Playbook 索引行）と付与しない表（除外パターン）から両側を導出し、集合として一致するか**を検査する。一覧を suite 側へ複製しないので、片側だけ更新される drift が構造的に起きない。各文書については必須6フィールド・SemVer・status 値域・`changeImpact` の小文字値域・文末 `## Changelog` を fail-closed で見る
  - **手書き件数のドリフト検査**: 文書に手書きしたプラグイン数・スキル数・suite 数・MCP ツール数・初期セット件数・ACE の各閾値を、**すべて実体から導出した値**と照合する。照合するのは claim ごとに固定した**正準表現に一致する記載**であり、同じ事実を別表現で書いた箇所（装飾付きの数値や語順違い）は対象外である。正準表現に 1 件も一致しなければ赤にする（表現を変えて抽出が空振りしたまま緑になるのを防ぐ）。走査対象は Frontmatter 付与対象の仕様文書に限り、ACE Playbook の分割ファイルと各文書の `## Changelog` 節は除外する（どちらもその時点の事実の記録で、現在の実体と一致する必要がない）
  - 共通処理は `tests/lib/docs-scan.sh` に置き、3 つ目の利用者（プレースホルダー免除区分のゲート）が同じ走査を再実装しなくて済む形にした
  - 共有処理は**閉じたコードフェンスと閉じた HTML コメントをマスクしてから**見出し・数値を判定する（フェンス内に書いた `## Changelog` の例示を本物の節と取り違えると、以降の本文が走査から落ちる）。マスクの規則は同梱 MCP の用語索引と同一で、(1) **単一パスで左から処理する**（先に開いたマーカーが勝ち、コメント内のフェンス開始が外側のフェンスと対にならない）、(2) 閉じていない opener は**その 1 行を読み飛ばすだけ**で走査を続ける（打ち切ると後続の閉じた span が素通りし、例示が実在記述として数えられる）、(3) コメントは**コメントされた文字だけ**を取り除く（`69 suite <!-- 注 -->` の件数記載自体は走査対象に残る）。この 3 点はいずれも selftest のケースとして固定し、規則を外す変異で狙ったケースだけが赤化することを実測している
  - 両ゲートは**書き込み不可の `TMPDIR` でも完走する**。here-document は bash が一時ファイルを作るため、純粋なファイル検査であるこれらのゲートではプロセス置換を使う。read-only 環境での完走は selftest のケースとして固定した
  - Frontmatter の検査は **重複キーを拒否**する（`version: "2.1.0"` と `version: "invalid"` の併記は YAML として不正で、実効値はパーサ依存＝多くは後勝ちになるため、「有効な行が 1 本あれば OK」ではゲートが保証した値と実際に読まれる値が食い違う）。**SemVer の先頭ゼロも拒否**する（`01.0.0` / `1.02.3` は SemVer 違反、`0.0.0` は妥当）。同梱の `tests/docs-template-frontmatter/` は独自 awk を持つため同じ穴が残っており、そちらへの反映と、そちらが本 lib を使う形への統合は別途対応する
  - selftest の赤ケースは**終了コードだけでなく理由も照合する**（`run_case <名> red <理由の ERE>`）。変異が別の検査を偶発的に壊しただけのケースを検出力ありと数えないため。件数ドリフト側は 11 claim すべてに個別の変異ケースを置き、narrowing（`後続 N suite` / `spec-docs` を含まない `N ツール` / `昇格` を含まない `Helpful >= N` を照合しないこと）も固定した
  - Frontmatter の検査はさらに次を見る: `## Changelog` の探索を **Frontmatter の閉じ行より後ろ**に限る（`## Changelog` は `#` 始まりなので YAML コメントとしても成立し、Frontmatter 内に 1 行置くだけで本文の節が無くても通っていた）、`created` / `updated` が **YYYY-MM-DD**（月 01-12 / 日 01-31）であること、`updated` が `created` より前でないこと（ISO 8601 の日付は辞書順比較がそのまま日付順になる）。暦としての妥当性（2 月 30 日など）は見ない — 狙いは誤記と雛形の残りを弾くことなので、暦計算は範囲外とした。`status` は値域の**正常系**（`draft` / `review` / `approved` / `deprecated` のそれぞれが緑）も固定した（従来は値域外の 1 件しか見ておらず、値域が誤って狭まっても気付けなかった）
  - 重複キーの判定は**キー名を正規化**して数える。`version : "x"`（コロン前の空白）と `"version"` / `'version'`（引用符付きキー）はどれも YAML では同じキーなので、完全前置だけで数えると取り逃す。必須6フィールド以外（`reviewers` / `tags` 等の任意フィールド）も対象にする。行頭アンカーなので、インデントされた入れ子キーとコメント行は数えない
  - 件数ドリフト検査は**導出値 0 を導出失敗として扱う**。`find <消えたディレクトリ> | wc -l` は find がエラー終了しても `0` を出すため、導出元の消失が「実体は 0 件」に化け、fail-closed を掲げたゲートが破損を drift として報告していた（対象の 11 claim はいずれも健全なチェックアウトで必ず 1 以上）。終了コードだけでは 0 受理と区別できない（記載 N ≠ 実体 0 でどちらも赤になる）ため、selftest では**赤の理由**が「導出できません」であることまで見る
  - 両ゲートが書き込み不可の `TMPDIR` で完走することは、**両方の selftest**で固定した（従来は Frontmatter 側だけで、件数ドリフト側は説明だけだった）
  - selftest の**緑**ケースは、変異が実際に入ったことを併せて確認する。緑は「検査が正しく無視した」とも「変異が no-op で何も起きなかった」とも読めるため、対象文書の表現が変わって置換が空振りした場合に何も測らないまま通ってしまう。除外規則の緑ケースには挿入文字列の存在検査を、既知の制限の pin には対になる赤ケースを置いた
  - **既知の制限**: コメント開始の探索はインラインコードスパンを区別しないため、散文中の `` `<!--` `` が後続の `-->`（mermaid の矢印を含む）と対になり、間の本文が走査から落ちる。同梱 MCP の `maskCommentAt` も同一挙動で、片側だけ直すと乖離するため両実装をまとめて直す形で別途対応する。現挙動は selftest のケースとして固定し（対になるケースで「マスクされたことによる緑」であることも担保）、修正されたら赤へ変わって気付ける形にした。あわせて両実装の一致を機械で照合する mirror ゲートも別途追加する

### 修正

- `/sweep-orphan-transcripts` が**稼働中プロジェクトの永続メモリ（`memory/`）ごと削除しうる**問題を修正した（[報告](https://github.com/feel-flow/ff-dev-toolkit/issues/13)）。プロジェクトディレクトリ名はセッション開始時の cwd で固定される一方、jsonl の `cwd` はセッション中に変化する。リポジトリルートで起動したあと worktree へ移動して作業し、その worktree を削除すると「名前が指すルートは現存するのに、記録された `cwd` はすべて非現存」という乖離が生じ、生存プロジェクトが孤児と誤判定されてディレクトリ全体（同居する `memory/` を含む）が回収対象になっていた。tar.gz には残るものの、利用者は「孤児を掃除した」としか認識しないため、消えたことに気付く契機が無い。`cwd` 判定の**前**に保護ガードを 2 つ置き、どちらか一方でも当たれば触らないようにした — (1) ディレクトリ名を実ファイルシステムへ辿って現存パスへ解決できる、(2) 空でない `memory/` が同居する。サマリーにはそれぞれ独立したカウンタを表示し、スキップ理由が先勝ちで評価されることを明記した

  - 名前を根拠に使うのは、[トランスクリプト回収を導入した際の設計判断](https://github.com/feel-flow/ff-dev-toolkit/issues/8)で「候補名は削除対象パスから機械的に導出したものなので、名前へのパターン照合は入力の言い換えにすぎない」として名前ベースの**削除**経路を全廃したことと矛盾しない。ここで名前を使うのは**保護**の側で、しかも照合先は名前パターンではなく実ファイルシステムである。名前が指すパスが今この瞬間に現存するかは OS へ問い合わせて初めて分かる事実であり、入力の再表示ではない。削除の根拠は従来どおり `cwd` だけで、名前が削除を後押しすることはない
  - ディレクトリ名のエンコードは非可逆（`/` `.` `-` がいずれも `-` になり得る）なので `tr '-' '/'` では戻せない。実測では `.claude` が `-.claude`（ドット保持）と `--claude`（ドットも `-` 化）の両方の綴りで現れるため、先頭 `-` を `/` 起点にし、残りを `-` 境界で最長優先に区切りながら実ディレクトリを直接確かめて降りる探索で解決する（両綴りに対応）。子ディレクトリの全列挙はしない — 一時ディレクトリ直下のように 4000 を超えるエントリを持つ階層で、非解決名の探索が事実上停止しなくなるため
  - 判定は三値で、「解決できない（＝非現存の証拠）」と「判定できなかった」を分ける。探索の打ち切り（総ステップ予算の超過）と `memory/` の走査失敗（読み取り不可）は後者として扱い、**保護したうえで失敗として報告**する。破壊的な操作では「判定不能」を「非現存」へ降格させた時点で fail-closed の内側に fail-open が生まれる
  - ドット補完は区切りが `--` のときだけ行う。エンコード上ドットの痕跡が無い通常名を無条件に隠しディレクトリへ補完すると、真の孤児が永久に保護されて掃除機能が静かに無効化される。**既知の制限**として、セグメント内部のドット（`Finder.app` → `Finder-app`）は復元しない — この場合も `memory/` ガードと従来の `cwd` 判定へ倒れるだけで、削除方向の誤りにはならない
  - 回帰テストは 5 件から 16 件へ増やした。ドット両綴りの保護・先頭 `-` 付きで実在しないルートを指す孤児の回収（非回帰）・隠しディレクトリによる過剰保護をしないこと・予算超過と `memory/` 読み取り不可での保護と非 0 終了を固定し、各ガードには無効化する変異を対で置いて検出力を実測している

- 同梱 MCP（spec-docs）の**用語索引が、記入雛形として置いた見出しを実在の用語として登録していた**問題を修正した。`GLOSSARY.md` の用語抽出は行頭 `###` を行単位で拾っており、コードフェンスも HTML コメントも区別しないため、「用語を追加するときの形式」を示す雛形の見出しがそのまま `glossary_lookup` の索引に入っていた。閉じたコードフェンス内・閉じた HTML コメント内・`## Changelog` 節以降を走査対象から除外する（`## Changelog` 節を除くのは、リリースノートの `- 何か: 説明` 形式の箇条書きが箇条書き形式の用語定義と同じ形をしているため）。**閉じていないフェンス / コメントは除外区間として扱わない** — 閉じ忘れた 1 個のマーカーが以降の実在用語をすべて無言で消すことを避けるため、ACE の行数バジェット例外と同じ「閉じた span のみ有効」規則に揃えた（閉じ忘れた opener は**その 1 行を読み飛ばすだけ**で走査を続けるので、後続に独立した閉じた span があればそれは正しく除外される）。除外する範囲も必要最小にしており、コメントは**コメントされた文字だけ**を取り除く（`### ACE <!-- 補足 -->` のように行内に注記を付けた用語は残る）。あわせて除外判定自体の境界も固定した — フェンスの閉じ判定は**同じ記号かつ同じ長さ以上**を要求する（4 連バッククォートのブロック内に 3 連の例を書ける）、`## Changelog` の探索はマスク後の行に対して行う（フェンスやコメント内に書いた `## Changelog` の例が以降の実在用語を消さないようにする）。あわせて `docs-template/06-reference/GLOSSARY.md` の「プロジェクト固有用語」節の記入例も、見出し行（`### [プロジェクト固有の用語を追加]`）から散文の説明へ変更した — テンプレートから初期化した直後の文書が、実在しない用語 1 件を索引に持つ状態を避けるため。検出力は `mcp/tests/utils.test.ts` の 20 ケースで固定し、各除外処理を外す変異で狙ったケースだけが赤化することを実測している

- 同梱 MCP の**読み取り境界を 3 経路すべてで同じ強さに揃えた**。`extract_section` は `docs/` 配下に realpath で封じ込めていた一方、索引を作る側（`search` / `spec_search` / `spec_lookup` / `list_docs` / `glossary_lookup`）は `docs/` 内のファイル symlink を追跡するだけで、リンク先が `docs/` の外かを検査していなかった。そのため `docs/` 配下に外部ファイルへの `.md` symlink を置くと、その内容が検索結果や spec 本文として返り得た。追跡自体は意図的な仕様（共有 docs をリンクで取り込む構成のため）なので、追跡は維持したうえで**リンク先の realpath が封じ込めルート配下にあることを検査する**方式にした。`docs/` 自体が symlink である構成は 3 経路すべてで動作する（封じ込めを `docs/` の realpath に対して測る。プロジェクトルートに対して測ると、リンク先が「プロジェクト外」と判定されパス引数のツールだけが落ちる）。封じ込めが見るのは検査時点のリンク先であり、検査と読み取りの間の差し替え（TOCTOU）は対象外である（想定する脅威モデルは利用者自身の docs 構成ミスで、敵対的プロセスではない）。封じ込めが要るのは (1) 走査で追跡したファイル symlink のリンク先、(2) **走査の開始ディレクトリ自体**（`docs/specs` がディレクトリ symlink で外を指すと、その配下の「通常ファイル」は symlink フラグを持たないため各エントリの検査では素通りする）、(3) **走査を経由せずパスで読むファイル**（`GLOSSARY.md`。realpath は経路の全成分を解決するので親ディレクトリが symlink の場合も検出する）の 3 経路である。`mcp/tests/indexer.test.ts` の 12 ケースで固定し、3 経路それぞれの検査を外す変異で狙ったケースだけが赤化することを実測している

## [0.29.0] - 2026-08-14

### 変更

- スコープ外発見のルーティング（`skills/out-of-scope-issue`）の判定既定を軽量側へ反転した。従来は「インライン修正の全条件を証明できなければ Issue 化」だったが、Issue 化の上書き条件（仕様判断・別モジュール波及・独立検証・実装 10 行超）のいずれにも明確に該当すると示せなければインライン修正とする。仕様判断・波及の 2 軸だけは不確かでも Issue 化へ倒す（安全側）。あわせて (1) 触っていない近傍ファイル（`.gitignore`・設定ファイル等）の小変更をインライン許容、(2) 10 行閾値はテスト・fixture を除いた実装/本文行で数える、(3) 同一 PR からの複数発見は既定で 1 つのフォローアップ Issue に束ねる、(4) 受け入れ条件の記載粒度を判定へ逆流させない、を明文化した。複製先（`skills/setup-ai-config` のテンプレート、`docs-template/SETUP_CLAUDE_CODE.md`、`docs-template/05-operations/deployment/workflow-principles.md`）も同じ契約へ更新し、`tests/out-of-scope-routing/` と `tests/setup-ai-config/` のゲートで新契約と旧文言の残骸検出を固定した

- ACE のカテゴリ件数ゲートを二段にした。refine 目安（既定 130 件）は警告のみ、ブロック上限の既定を 180 件（exit 1）へ上げた。検索語彙が分岐しないカテゴリを分割せず追記を止めないため。`ACE_MAX_ENTRIES_PER_CATEGORY=130` で旧挙動に戻せる。対象: `docs-template/scripts/ace/check-category-size.ts`、`docs-template/08-knowledge/PLAYBOOK.md`、`skills/ace-curate`、`skills/ace-refine`

### 追加

- `tests/claude-hooks-path/` に、**hook の起動チェーン全体が同じリポジトリを見ているか**を固定するケースを追加した。検査対象は開発リポジトリ（SSOT）側の hook と検査スクリプトで、いずれも公開配布物ではない。対象 hook の定義が `.claude/settings.json` に無いチェックアウトでは従来どおり行頭 `○ skip`（定義があるのに実体が無いのは SSOT 側の事故として fail-closed）。

  既存ケースは hook をスタブへ差し替えて「起動されたか」だけを見ていた。そのため、起動ラッパーが解決したルートを hook 本体が受け取らず**自分で cwd 基準に解決し直す**食い違いが素通りしていた。壊れ方は cwd の種類で分かれる。cwd が git リポジトリでなければ検査は実行されない（無音で終わるか、実際の原因とは違う理由のスキップ通知になる）。cwd が別のリポジトリなら、解決は成功したうえで**別リポジトリの答えを、依頼したリポジトリの答えとして返す** — 呼び出し側からは正常な判定と区別が付かない。後者は cwd が同じプロジェクトの別 checkout / worktree のときに成立する（無関係なリポジトリなら必要なスクリプトが無く可視のスキップに落ちる）。

  ルートを見るのはローカルのファイル解決だけではない。`gh` は `git -C` に相当する作業ディレクトリ指定を持たず、**カレントディレクトリの git remote** から対象リポジトリを決めるため、ファイル解決だけを直すと GitHub 側の照会先が cwd に残る。新ケースはスタブの実行時 cwd を記録してこれも固定する。

  新ケースは実物の hook を fixture リポジトリへ複製し、そこから呼ばれるスクリプトをマーカー付きスタブに差し替えて、**どちら側が実行されたか**を観測する。固定するのは (1) cwd が非 git でも指定ルート側が動く (2) cwd が別リポジトリでも指定ルート側**だけ**が動く (3) 指定が無ければ従来どおり cwd のリポジトリを使う (4) 起動ラッパーが指定ルートを候補から降格したときは本体もそれに従う (5) linked worktree では親 checkout ではなく worktree 自身を見る (6) `gh` の全呼び出しが指定ルートで実行される (7) ルートを解決できないときはスキップを可視化する（無音にしない）、の 7 点。検査スクリプト側は加えて、linked worktree で数えた件数の**値**まで固定する — ここは解決先を間違えるとマーカーは正しく見えたまま件数だけが親 checkout の答えになる。

  部分的な退行を緑にしないことを重視した。解決済みルートを消費する箇所が複数ある hook は箇所ごとにマーカーを分け、cwd 側が 1 つでも実行されたら失敗にする。`gh` も呼び出しごとの cwd を記録して全件が一致することを要求する。検出力は主張ではなく実測で、修正前の実装に加えて 6 種類の退行（片側だけの巻き戻し、呼び出し 1 箇所だけの漏れ、親 checkout 基準への切り替え、指定ルートの権威化、可視化の無音化）を注入し、狙ったケースだけが赤化することを確認している。

- `tests/sync-forbidden-patterns/` を追加した。**公開対象へ非公開識別子・ローカル絶対パス・秘密情報の痕跡が混入していないかを、公開同期を待たずに run-all から常時検査する**。検査ロジックと禁止パターン一覧は同期スクリプトの配列が単一の真実源で、テスト側へはコピーしない。同期モードは `--target` 必須のため、run-all は `--check-only`（必要なら `--scan-dir`）を使う。`--check-only` は作業ツリーを走査し、同期本体は従来どおり HEAD の staging を走査する。スクリプトや公開対象ディレクトリが無いチェックアウトでは行頭 `○ skip`。検出力は隔離 dir への混入と、配列へ新しいパターンを足した複製スクリプトがそれを検出すること（元スクリプトは検出しないこと）で実測する。代替のゲートが無いため必須 suite 名簿に登録する。公開 checkout では skip が正当なので、そちらで run-all するときは明示許可が要る

- `tests/public-dependabot-health/` を追加した。**開発リポジトリ（SSOT）側にある検知ツールの契約を固定するテストであり、検知ツール自体は公開配布物ではない**。このリポジトリを含む、当該スクリプトと hook を持たないチェックアウトでは行頭 `○ skip` で成功扱いになる。

  検知対象は「**Dependabot alert が、リポジトリに既に存在しない manifest パスへ紐づいたまま新規発行され続ける**」状態である。依存グラフが無効なまま Dependabot alerts だけが有効だと、デフォルトブランチの manifest が再解析されない。その間 alert は Dependabot 側の突合スナップショットだけで発行されるため、改名や移動で消えたパスに紐づく alert が生まれ続け、現行パスの alert は 1 件も生まれない（機序は観測からの推論で、GitHub が文書で保証したものではない）。実際にこの状態が数週間続いた。恒久対処は依存グラフの有効化で、有効化した瞬間に旧パスの alert は一斉に `fixed` へ落ちた（実測）。alert の dismiss は症状対処にしかならず根本原因は残る。

  検知は 2 系統を**別々に**数える: 依存グラフの死活（登録 manifest 数 0 = 無効）と、実在しない manifest パスへ紐づく open alert 数。混ぜると「dismiss すればよい」という症状対処へ誘導してしまうため、通知の文言も分けている。両者は同時に起こりうるので、片方で打ち切らず両方報告する — 実在しないパスの alert が 1 件あるだけで、実データに基づく alert とその確認手順が通知から消えてはいけない。

  死活シグナルには GraphQL の `totalCount` を使う。グラフが完全稼働（SBOM が実データを返す）状態でも `dependenciesCount` は全 manifest で 0 を返す実測があり、依存の有無の判定には使えない。実在確認はファイル一覧（tree）の 1 回取得で行い、パスごとの問い合わせはしない — パスごとだと呼び出し回数が alert 数に比例して時間予算を食ううえ、404 以外のステータス（レート制限・認証切れ・5xx）を「実在する」と誤って素通りさせ、その取りこぼしが出力に残らない。判定不能は 3 状態を混ぜずに扱う: 一覧が完全なら判定は権威的、一覧が切り詰められたら幽霊数は下限値として明示、一覧の取得自体に失敗したら判定不能として中断する。**確認できていないことを確認済みとして報告しない**のが要点で、断定すると「本物だから対処せよ」＝ dismiss へ読者を誘導することになる。

  検査は健全時の無音（かつ検査が空振りしていないことの実証）・グラフ無効の名指し・幽霊 alert の集計とパス名指し・通常 alert との文言の区別・両者の混在・グラフ無効と幽霊の同時発生・判定不能の注意書きが通知本文まで到達すること・API 失敗の診断が通知まで伝播すること・`totalCount` 不在と 0 件の区別・必須キーが非数値のときの中断（算術比較は非数値を変数名として評価し `set -u` 下でシェルごと即死するため、可視化のための処理が真っ先に無音で落ちる）・cwd ではなく自身の配置からのルート解決、の各経路。`gh` はスタブへ差し替えるため実ネットワークには触らない

- `tests/out-of-scope-decision/` を追加した。スコープ外発見のルーティング規則（`skills/out-of-scope-issue`）の**実挙動**を検証する。契約文言の存在/不在照合（`tests/out-of-scope-routing/`）だけでは、規則が実例に対して意図どおりの判定を導くかは見えない。本 suite は判定規則（現 PR 修正 → YAGNI → インライン/Issue 化、バッチ統合・分割条件・混在種別の prefix）を実行可能な参照実装として符号化し、期待ルート付きの判定表（規模のみ不明→インライン、仕様判断不明→Issue 化、10 行ちょうど→インライン、実装 3 行+テスト 20 行→インライン、現 diff の回帰は規模によらず現 PR 修正、など）とバッチ表（近接 2 発見→検索 1 回・起票 1 回、分割条件該当→複数 Issue、混在種別は最も重い prefix）を流して照合する。受け入れ条件の詳細度を変えても判定が変わらないこと（デカップリング）も対検査で固定する。prefix 優先順位は隣接する全ペアを直接比較して固定し（任意の順序改変は最低 1 つの隣接転置を含む）、未知の属性値・不正な行数の fail-closed 拒否と、判定表・バッチ表の行数下限（行削除が黙って通らないこと）も検査する。行数閾値と prefix 優先順位は SKILL.md 本文から抽出して参照実装へ流し込むため、本文側だけを変えると判定表との不一致で red になり、判定表と本文の同時更新が強制される（抽出に失敗した場合は fail-closed）

- `tests/out-of-scope-routing-selftest/` を追加した。out-of-scope 契約ゲート 2 本（文言照合の `tests/out-of-scope-routing/` と実挙動検証の `tests/out-of-scope-decision/`）の検出力を、隔離 fixture への変異注入で実測する。従来は判定既定の反転時に手動変異 2 件を実測しただけで、検出力は規律だけで保たれていた。注入するのは 12 種: 旧規則の言い換え（新契約文の置換）・矛盾文の注入（旧規則断片の追記）・コンシューマーからの新契約節の個別削除（生成 fixture 側 / ワークフロー文書側）・バッチ統合既定の削除・受け入れ条件デカップリング節の削除・行数閾値の改変・prefix 優先順位の入れ替えと隣接転置・参照実装への受け入れ条件詳細度依存の注入・抽出契約行（閾値 / 優先順位）の抽出不能化。各変異で**狙ったゲートの狙った検査だけ**が赤化し、無関係な側のゲートは緑のままであること（2 ゲートの責務分離）まで確認する。実作業ツリーは変更せず、perl / 一時領域が無い環境では丸ごと `○ skip`。検出力に代替が無いため必須 suite 名簿に登録し、環境都合で消える場合は明示許可を要求する

- **実行環境からのテスト分離は、クリーンな環境だけでは検出力を証明できない**ため、隔離fixtureへのmutation self-testを常設した。ライブラリの未設定・空配列・有値、対象prefixと保持する`FF_*`境界、ケース固有の前置代入、不正センチネル拒否、重複除去を直接実測する。さらに共通ライブラリをsourceする現consumerを自動発見して9 suiteの名簿と双方向照合し、レビューラッパーの契約テストを含む追加・削除のどちらも黙って通さない。`run_isolated`除去、センチネル部分欠落、先頭unsetのprobe内移動、レビューシムの素起動追加を隔離コピーへ入れ、変異ごとの診断付き非0終了を要求する。self-testは必須suite名簿にも登録し、一時領域不足でskipする場合はrun-all側で明示許可を要求する。

### 修正

- マーケットプレイス一覧に表示される説明（`.claude-plugin/marketplace.json`）の収録スキル数が 18 のまま据え置かれていたのを 20 へ直した。実体は 20 で、プラグイン側の記載とも食い違っていた

- `/ace-refine` の R3-e step 6 が、圧縮の変種を区別せず「正準化した ID を allowlist から削除する」と書いていたのを、変種別に書き分けた。第 1 変種（本文まで完全正準化）は削除、第 2 変種（メタ表のみ再整形したハイブリッド）は本文の Insight/Context/Action が `insight-block` として残るため allowlist に残す。削除すると形式ゲートが exit 1 でブロックする。手順の正本は `skills/ace-refine/SKILL.md`

- **禁止パターン検査が、実 binary を「検査そのものが壊れた」と報告していた**のを直した。判定の比較に早期終了するコマンドを使うと、書き手側がパイプを失って異常終了するため。

  NUL の有無は「元のバイト数」と「NUL を除いたバイト数」の比較で決める。以前は差分比較を使っていたが、これは最初の差分で終了するので、パイプバッファを超える大きさの binary では書き手が SIGPIPE で死ぬ。その終了コードを「ツールの失敗」と読むと、**PNG や ZIP のような普通の binary がすべて「判定自体が失敗しました」と表示される**。fail-closed ではあるが、この文言は「検査が壊れているから迂回してよい」という読み方を誘う。両側が最後まで読む形にすれば、異常終了は本物の失敗だけを意味する。

  既存のテストがこれを見逃していたのは、fixture 2 つがどちらも**この形を作れない**ものだったから — 一方はパイプバッファに収まる小ささ、もう一方は NUL が末尾にあるため読み手が最後まで読む。1MB 超で NUL を先頭付近に置いた fixture を追加した。

  併せて 3 点。走査のフラグから、binary を除外する短縮指定を落とした（後続の指定に左から右への上書きで打ち消されているだけで、順序を入れ替えると黙って壊れる — 実測）。**ファイル名側の走査にもロケール固定を入れた** — 内容側だけを固定していたため、不正な UTF-8 を含むパスがあると実装ごとに違う壊れ方をしていた（一方は前処理が異常終了して診断が出ない、もう一方は該当パスが報告から消える）。片方だけ直すと不正なバイトがロケール依存の照合へ流れて「一致なし」に化けるため、2 箇所を同時に直す必要がある。検査のクリア表示に**走査したファイル数**を出すようにした（空の走査と本物の通過を見分けられないままだった）。

- **禁止パターン検査が、grep の実装によって大きなファイルの中身を素通りさせていた**のを直した。判定を grep の binary ヒューリスティックとロケールから切り離す。

  検査は 2 つの grep で成り立っていた: 走査できるかを決める側（`-l`）と、パターンを走査する側（`--binary-files=without-match`）。ところが `-l` は**最初に一致した行で読み取りを打ち切る**。行頭に一致するパターンを使う限り先頭バッファしか読まないため、その先に NUL があっても「走査できた」と判定する。走査する側は読み進めて NUL に到達し、そのファイルの結果を捨てる。**読む量が違うので判定が一致しない**。96KiB を超えるテキストの後方に NUL と禁止文字列を置くと、GNU grep 環境では検査が「クリア」を返して禁止文字列が公開へ乗る（Docker の Linux コンテナで実測。同じファイルが BSD grep では検出されるため、片方の環境だけで確かめると気付けない）。

  走査を**バイト指向**（`LC_ALL=C` + `--binary-files=text`）にし、どのファイルも走査から落ちない形にした。そのうえで binary の判定を grep から切り離し、ファイルを読み切って NUL の有無で決める。判定はファイルサイズにも NUL の位置にも grep の実装にも依存しない。パターン走査の結果は終了コードではなく**出力の有無**で判定する — マッチを出したあとで binary を検出すると、実装によってはその出力を捨てて「マッチ無し」の終了コードを返すため。付随して「現ロケールで復号できない行」という区分は消えた（バイト指向の走査では、その行の中の禁止文字列も普通に見つかる）。

  同じ関数に残っていた 2 点も直した。**FIFO が混ざると検査が無言でハングする** — 走査対象にならないうえ、再帰 grep が open した時点で書き手が現れるまで戻らない。symlink と同じく通常ファイル以外は fail-closed で拒否する（拒否を外した複製が実際にタイムアウトすることを実測）。**binary 判定に使うツールの失敗を「binary だった」と混同していた** — 判定の終了コードを見分けて専用の診断で止める。健全なファイルを binary と誤診すると、fail-closed ではあるが原因の特定を奪う。

  検証はテストの実行と変異注入を **BSD grep（macOS）と GNU grep 3.11（Linux コンテナ）の両方**で行った。両環境で全ケース pass し、退行の注入は環境ごとに結果が違うところまで記録している（走査のロケール固定を外す変異は BSD でのみ赤化する — GNU は UTF-8 ロケールでも復号できない行の中の ASCII リテラルに一致するため）。前段の読み切り判定が入力を先に止めるため、その後ろにある出力ベース判定は通常の fixture では赤化しない。実装差そのものを注入して固定した — マッチ行を出しながら「一致なし」の終了コードを返す走査を置き、違反として扱われることと、出力なしの同じ終了コードは通ることを対で見る。

- **公開同期の禁止パターン検査が、NUL を 1 個含むだけでファイルの中身をまるごと見逃していた**のを直した。検査を行うのは開発リポジトリ（SSOT）側の同期スクリプトで、公開配布物ではない。公開されるのはその契約を固定するテスト（`tests/sync-forbidden-patterns/`）の側である。

  検査は「禁止パターンを走査できないファイルが混ざっていたら中断する」fail-closed を意図していた。走査できないファイルの一覧は、grep の**否定リスト**（マッチしなかったファイルを列挙する側）から取っていた。ところがこの一覧の意味はプラットフォームで割れる。macOS の BSD grep は binary を無視する指定を付けると、NUL を含むファイルをマッチ側にも非マッチ側にも出さず**丸ごと落とす**。GNU grep は「マッチ無し」として非マッチ側へ出す。前者では一覧に現れないため guard は素通しし、パターン走査の側も binary を除外するので、禁止文字列は検出されないまま公開へ乗る（隔離 fixture で実測）。同じ穴は現ロケールで復号できない行にもある — その行だけがパターン走査から落ちるため、健全な行と混在しているとファイルごと素通りする。

  判定を否定リストから**肯定リストの補集合**へ変えた。走査できたファイルを列挙し、非空ファイルのうちそこに無いものを走査不能とみなす。復号できない行を含むファイルはファイル単位で加える。空ファイルは従来どおり通す。公開対象の作業ツリーと HEAD の staging はいずれも新方式で誤検知が無いことを事前に実測してから切り替えた。

  **この方式には別の割れ方が残っていた**。肯定リストを作る `grep -l` は最初に一致した行で読み取りを打ち切るため、先頭バッファより後ろにある NUL を見ないまま「走査できた」と判定する。走査する側は読み進めて NUL に到達し打ち切るので、読む量が食い違う。次の版でバイト指向の走査と読み切りの binary 判定へ置き換えた（下記）。

  同じ検査に残っていた fail-open を 2 つ塞いだ。**改行を含むパス**は、行区切りで突き合わせる検査の中で 1 件が複数行へ割れ、どの断片も実在しないため走査不能の判定からも落ちていた（名前を理由に検査を外れる）。NUL 区切りの集合演算は移植性が無いため、対応せず fail-closed で拒否する。**集合演算そのものの失敗**も「クリア」として通っていた。プロセス置換の終了状態は取得できず、途中で潰れた入力に対して差分計算は成功を返すため、一体の式へ畳むと検査の失敗が観測できない。中間リストを個別の代入として materialize し、差分計算の終了状態を明示的に検査する形へ分解した。並び順は照合順序のずれで差分が壊れないよう固定する。

  テスト側の fixture も乱数（64 バイトの乱数列）から決定的な内容へ置き換えた。乱数 fixture は「NUL を含むか」「全行が現ロケールで復号できないか」を毎回引き直しており、同じチェックアウト・同じ環境で結果が約 50% の確率で変わっていた。必須 suite に登録されたゲートが不安定に赤化すると、本物の違反を検出したときも「またあれか」と読み飛ばされる。決定性は 20 回連続実行が同一結果になることで実測している。

  検出力は 12 種類の退行（binary 判定の無効化、guard の除去、復号できない行の項の除去、否定リスト方式への差し戻し、改行パス拒否の除去、差分計算の終了状態検査の無効化、走査可否を決める 2 本の grep それぞれの失敗検査の無効化、空ファイル免除の除去、同期経路側の判定の無力化、同期経路側だけの項の除去、同期経路側だけの改行パス拒否の除去）を注入し、狙ったケースだけが赤化することで実測している。**片方だけが壊れる退行**を重点的に置いた — 判定は経路ごと・grep ごとに配線されているため、作業ツリー側だけ・片方の grep だけを見ていると、公開を実際に止める側が緑のまま通る。走査不能を主張するケースは**理由まで**突き合わせる — ファイル名だけを見る assert は、guard が消えても内容違反として非 0 になる経路で空振りし、退行を緑のまま通す。テストは検査の**両方の経路**へ届かせた。作業ツリーを見る経路だけを見ていると、公開を実際に止める同期経路（HEAD の staging を走査する側）が片方だけ壊れても緑のまま通る。復号できない行の項だけは実行時の変異検出がロケールに依存する（`LC_ALL=C` では復号できない行が存在しなくなり、同じ fixture が内容違反として捕まるため、項を外しても赤くならない）。ここは環境非依存の静的検査で、項が**分岐の数だけ**判定へ結合されていることを固定し、静的検査自体が空振りしていないことも複製への変異で確かめている。

- **マージ後 cleanup のリモートブランチ削除が、consumer リポジトリの simple-git-hooks フルゲートを起動していた**のを直した。`git push` は ref 削除でも pre-push hook を起動する。cleanup 側の削除はこの env を付けていなかったため、呼び出し側が数分の timeout で叩くと、ゲートが終わる前に SIGTERM でスクリプトごと落ち、リモート削除・ローカル削除・トランスクリプト回収が未実施のまま残る。削除 push に新しい lint/test 対象のコミットは無く、削除可否は cleanup 自身の保護ブランチ / lease / open-PR ガードが担う。スキップは simple-git-hooks に限定し、`core.hooksPath` の一時無効化は他の guard まで落とすので使わない。検証は、env が無いと拒否する pre-push fixture が cleanup の削除時に実際に skip したことをログで実測する

- **並列レビューの実行中にブランチ・HEAD・作業ツリーが変わっても、誤った結果が正常完走として返っていた**のを直した。diff はどこにも固定されておらず、各アダプタが**自分の起動時に**取得していた。並列タスクの起動時刻はばらけるため、実行中に `checkout` / `commit` / `stash` が入るとタスクごとに別の瞬間の diff をレビューしうる。実行前後でレビュー対象が動いていないことを確かめる仕組みも無く、いずれもエラーにならずレポートが生成されるため「レビューは通った」ように見えていた。マージ判断の根拠が壊れる形で、実装タスクでは意図しないツリーへ変更が入りうる。

  対処は 2 つで、**どちらか片方では穴が残る**。(1) 実行開始時に diff を 1 度だけ取得してファイルへ固定し、全タスクへ同じバイト列を配る。(2) 実行の前後で HEAD・ブランチ名・作業ツリーのスナップショットを比較し、一致しなければ結果を破棄して非 0 終了する。固定 diff だけでは、CLI エージェントがプロンプト外で直接読む作業ツリーのファイルを守れない。前後比較だけでは「別ブランチへ移って元へ戻す」往復が前後一致ですり抜ける — その区間もプロンプトへ載る diff は固定したバイト列のまま変わらない。基準スナップショットは diff を固定する直前と直後の 2 回取り、一致した方だけを採用する。離れた場所で基準を取ると、基準取得から固定までのあいだに動いて戻った変化が、固定 diff にだけ写り込む。

  破棄は警告ではなく非 0 終了で、統合レポートも生成しない。守っているのはレポートの内容ではなく**それを信じてよいかどうか**であり、信じてよいか分からない結果を成功として返すのは、この修正が塞いでいる silent failure そのものになる。実行後のスナップショットを取得できなかった場合も同じ扱いにする（検証不能を成功に見せない）。レポートを書かないだけでは足りないため、個別結果のヘッダーを `discarded` へ書き換えて先頭に警告を入れる — 個別結果のパスは「結果は後から参照できる」と案内している場所そのもので、破棄を宣言した直後に完成扱いの結果がそこに残る形になっていた。消さずに印を付けるのは、CLI に払ったぶんの出力を証跡として残すため。中断時に前回の統合レポートと固定 diff が残ると、案内先で無関係な過去の結果を読ませることになるため、実行開始時に消す。

  作業ツリーの指紋は状態コードだけでは足りない。`git status` が返すのは状態とパスであって内容ではないので、実行前から変更済みのファイルを実行中にさらに編集しても出力は変わらない。レビュー対象に未コミット変更があるのは通常の使い方なので、この取りこぼしは中心的なケースを直撃する。そこで tracked の内容（作業ツリーと index の両方）と untracked ファイルの内容も指紋へ入れた。index を別に見るのは、作業ツリーを動かさずに stage 内容だけが変わる形が状態コードにも作業ツリー差分にも現れないため。untracked の内容を取るのは通常ファイルで読めるものだけに絞る — 壊れた symlink やディレクトリへの symlink、読めないファイルをハッシュ化しようとすると失敗し、そうしたものが 1 つあるだけでツール全体が起動しなくなる。生成物の作業ツリー流出は「新しいパスの出現」として現れるため、絞っても守りたいケースは失われない。見えないもの（無視対象パスへの書き込み、除外先の変化、往復した変化、内容を読めないエントリの中身）はコードに明示した。

  除外は 4 つの問い合わせすべてに同じものを効かせ、パターンではなくリテラルとして渡す。リテラル指定が無いと、出力先の名前に含まれるメタ文字が無関係なパスまで監視から外す。git コマンドはリポジトリ root で実行する — 除外パスは呼び出し位置に縛られるため、サブディレクトリから起動すると除外がまったく効かず、自分の出力を数えて毎回失敗する。出力先がリポジトリ root である場合と、出力先に追跡対象ファイルが含まれる場合は起動前に拒否する。前者は除外が表現できず、後者は自分の上書きで毎回破棄になるうえ、ソースを含むディレクトリを出力先に指定して監視から外す使い方も同時に塞ぐ。

  base ブランチの検出は共有ユーティリティ側の関数へ一本化した。従来は同じ検出を書き写して人手で同期する形だったが、固定 diff を渡す構造では 2 つの実装のずれが「固定したつもりの diff」と「アダプタが読む diff」の食い違いになり、しかも実行結果からは見えない。アダプタを直接叩く実行は従来どおりで、diff のパスを渡されなければ自分で取得する。渡されたパスが読めない場合は、黙って取り直さず停止する — 取り直すと、この固定機構が塞いでいる不整合へ警告なしで戻るため。

- **レビューシムの AI CLI 直接起動検出器が、文字列や heredoc 本文の使用例まで違反としていた偽陽性を解消した。** shell の字句境界を追う検出器へ分離し、command word と通常の引数、single / double / ANSI-C quote、comment、heredoc / here-string、separator、redirection を区別する。説明文字列は許容する一方、quote された command word、文字列直後の実起動、静的な `eval`、`$()`、legacy backtick、`shell -c` の実行 surface は引き続き検出する。未閉 quote / heredoc は「違反なし」に畳まず解析不成立として停止する。positive / negative / boundary fixture と、command-position 判定・直接起動 report を壊す 2 方向の mutation で検出力を固定した。

- **ACE shell hooks のテストが、配布テンプレート内でしか実行できない配置依存を解消した。** `docs-template/scripts/ace/` とリポジトリ本体の `scripts/ace/` を判別し、前者は隣接するテンプレート資材、後者は本体の mirror スクリプトとプラグイン配下のテンプレート hook を使う。run-all の vitest suite は両配置を実行し、片方だけ壊れる退行を検出する。

- **ACE refine の未閉コードフェンス停止が、実行時ガードの位置だけに依存していた**のを型でも強制した。ファイル群の計測結果を `contaminated` / `ok` の判別 union にまとめ、汚染入力を停止する分岐を通らなければ信頼できる測定 map を取り出せない構造にした。停止分岐を丸ごと削る変異が型検査で赤になることを隔離 self-test で固定している。単に集計関数の引数型だけを狭める案は採らない — 汚染値を `continue` で捨てる実装では、停止分岐を削除しても汚染ファイルが候補一覧から静かに欠落したまま型検査を通るためである。export された集計関数へ汚染値を直接渡した場合の runtime backstop は維持する。

- **レビューラッパー（シム）の契約テストが、実行環境の設定つまみに汚染されて赤くなっていた**のを直した。シムは利用者が設定する環境変数をそのまま解釈する層なので、ホストが export したまま回すと「未設定」前提のアサーションが崩れる。実測（1 変数ずつ設定）: reasoning effort の指定で 44 件、レビューskip の指定で 53 件が赤（後者は委譲そのものが止まるため）。

  **共通の分離ライブラリの保証境界は動かしていない。** ライブラリは対象プレフィックスを 2 つと明文で宣言しており、シム固有のつまみはその外。境界を広げるとライブラリを使う他の 8 つのテストすべての名簿が変わるため、影響範囲をこのテスト 1 本に閉じ、シム固有の名前は**この中で**落とす形にした。名前の一覧は手で書かずシムの実装から動的抽出する — 手書きだと、シムが新しいつまみを足したときに黙って漏れる。抽出が空振りしたら既知の名前で fail-closed に止める（変異試験で、抽出を空にすると該当名を名指しして中断することを実測）。**抽出パターンには左境界を持たせる** — 境界が無いと、シムに実在する長い名前（`MULTI_AGENT_MODEL_CODEX_CLI` など）から実在しない短い名前を切り出す。過剰包含そのものは無害だが、同じ欠陥は逆向き＝「実在する変数を別名として拾い、本体を素通りさせる」形でも成立する。境界を入れたあとの名簿は、シムが実際に読む 9 変数ちょうどに一致することを実測した。

  適用箇所はシムを起動する全経路（ヘルパ経由に加えて、配置済みシムを直接叩く 3 経路）。除去を先・ケース固有の代入を後に適用する順序契約に乗せているため、テストが意図的に渡す設定はそのまま効く。実測: シムが読む 9 つの環境変数を**すべて同時に**設定した状態で全 121 件 pass（適用前は最大 53 件が赤）

- **並列実行テストの失敗名指し検査が、ホストに特定の CLI が入っているかどうかで結果を変えていた**のを直した。検査は `❌` 行を**種類を問わず**「ちょうど 1 件」と要求していたが、この記号はタスク失敗と、プラン構築時の「CLI が未インストール」通知の**両方**に使われる。テストは意図的に grok の stub を置かず「未インストール扱い」を前提にしていた一方、起動 PATH には実行環境の PATH をそのまま残していたため、その前提はホスト次第になっていた。実測: grok 導入済みなら実バイナリが起動して失敗、未導入なら未インストール通知が出て、**どちらでも 2 件**になり期待の 1 件が成立しない。

  起動 PATH を stub と `/usr/bin:/bin` に絞って前提を実際に作り、計数からは未インストール通知の 1 行だけを除いた。**除外側を 1 種に限るのが要点で、逆に「タスク失敗の 1 文言だけを数える」許可リストにしてはいけない** — オーケストレータはタスク失敗を 5 通りの文言で報告する（失敗 / 実行時間超過 / 出力ファイル無し / ワーカーの異常終了 / 状態ファイルの破損）ので、1 形だけを数えると残り 4 形が無検査になる。実測で対比した: 報告文言を実行時間超過の形へ変える変異に対し、許可リスト方式は **0 件**と読んで「失敗が消えた」という誤った診断を出すのに対し、除外リスト方式は 1 件と正しく数えて緑のままだった。

  あわせて **PATH 制限そのものを自己検査**するようにした。ホストを模した CLI をテスト自身の PATH に置き、起動側で一度も呼ばれないことを確かめる。さらにプラン表示側でも未インストール扱いが成立していることを見る — 実行層の検査だけだと、プラン構築（CLI を起動しない経路）の PATH だけを戻す部分退行が全検査を素通りする（実測で確認）。オーケストレータ自身が数えた失敗件数との突き合わせも足し、行の書式に依存しない裏取りを持たせた。

  変異試験は 8 方向で実測し、いずれも意図どおりの結果になった（失敗の名指しを消す / standard tier まで逐次化する / 2 件目のタスクを本当に失敗させる / 起動 PATH を実行環境まかせへ戻す / プラン構築側の PATH だけを戻す / 別タスクを出力なしで終わらせる / 集約件数を狂わせる / 失敗の報告文言を変える）

- **実行環境のつまみが test suite を汚染して恒常赤にする形を、3 系統まとめて塞いだ。** いずれも「利用者が正規に設定する env をホストが export しているだけで suite が落ちる」形で、開発機ごとに再現性が変わる。

  - **分離対象を `FF_TIMEOUT_*` へ広げた。** これまで `MULTI_AGENT_*` だけを取り除いていたが、アダプタの Test seam（kill 猶予・reason ファイル・トラップ）は別プレフィックスで、ホストが設定していると timeout 判定が反転する。実測: `FF_TIMEOUT_KILL_GRACE=1` で該当 suite が rc=1。**`FF_` 全体へは広げない** — 入れ子ガードやシムの探索先など、取り除くと suite 自身の前提が壊れる変数が同じプレフィックスに同居しているため、広げるときは変数ごとに安全性を確かめる方針をヘッダーへ明記した
  - **抽出パターンが先頭アンダースコアを取りこぼしていた**のを直した。`grep -o` は左に語境界を持たないため、実装側の `_FF_TIMEOUT_REASON_EXIT_TRAP` から**実在しない**アンダースコア無しの名前を切り出し、名簿には載るのに実体は素通りしていた。センチネル検査にも掛からない（載っている名前自体は存在するため）。実測: このフラグをホストが export すると、アダプタが reason ファイル掃除の EXIT トラップを張らず、suite が「成功パスで reason ファイルが残留」という**製品退行として誤報告**する（rc=1）— 本ライブラリが潰そうとしている形そのものが、ライブラリ自身の中に残っていた
  - **プロセス内 `source` 経路に届く unset を足した。** `env -u` はサブプロセス起動にしか効かないので、`( source ...; 関数 )` の形で関数を直接呼ぶ検査には構造的に届かない。抽出済みの名簿を再利用して現在のシェルで unset する入口を設けた。**呼ぶ場所は suite の先頭で 1 回**で、subshell の内側ではない — 内側からはホスト由来の値とケース固有の前置代入（`VAR=v 関数 ...`）が区別できず、後者まで消えてテストシームが既定値へ戻る。そうなるとシーム自体が壊れても検査が通る（実測: 猶予 2 秒を渡したケースが既定 10 秒で走り、経過が 4 行 → 12 行へ伸びたまま pass した）
  - **名簿が空のときに分離が静かに消える fail-open を塞いだ。** 起動側は名簿未設定でも `-u` を 1 つも渡さないまま rc=0 で成功していたため、呼び出し側から名簿構築の 1 行を消す変異が汚染されていない環境で生存する。unset 側は同じ状態を fail-closed で弾いており、この非対称がちょうど検出力の穴になっていた。bash 3.2 では未設定配列の要素数参照が `set -u` に先に食われ、意図した診断ではなく `unbound variable` で落ちるため、3 状態（未設定・空・有値）すべてで安全な判定式を実測して選んだ
  - **オーケストレータの config 指定からの分離を 2 suite へ広げた。** `--config` 未指定時はホストの env が最優先で読まれるため、suite が意図した config が実行環境の指定にすり替わる。実測: 存在しない config を指した環境で 20 件 / 17 件が赤。分離の組み立ては**実装ファイルの存在検査より後**に置く — 先に置くと対象が無い環境で「抽出が失敗しました」という分離機構側の診断が先に出て、真因が隠れる
  - **保証の境界の記述を実態へ揃えた。** 保護されるのは「抽出源として渡したファイルに現れる名前」だけで、プレフィックスが合っていても抽出源に出てこなければ名簿に載らない（実測: orchestrator 単体を渡す 2 suite では `FF_TIMEOUT_*` の分離は空振りする）。プレフィックスを持たない `REVIEW_TIMEOUT` が対象外である旨も復活させた — この節は「守られていないもの」を数える場所でもある

  実測（修正前 → 修正後、上記 3 変数を設定した環境）: 46 件中 20 件赤 → 全 46 件 pass / 43 件中 17 件赤 → 全 43 件 pass / 93 件中 1 件赤 → 全 93 件 pass。

- **環境都合の skip が、既に検出済みの失敗を取り消していた**のを直した。skip ゲートは「ここから先を実行しない」ためのもので、**それより手前で走り終えた検査の結果を消す権限は無い**。失敗を数えるだけで停止しない設計（最終判定まで走り切る形）と組み合わさると、素の `exit 0` が本物の退行を「環境都合の skip」へ洗浄する。しかもランナーはそれを failed ではなく skipped に数えるので、他 suite が緑なら全体も緑になる。実測: 静的検査を 1 件失敗させる変異が、書き込み可能な TMPDIR では rc=1、書き込み不可では **rc=0** になっていた（修正後は両方 rc=1）。skip 行を出したまま非 0 で終えてよい — ランナーは非 0 を無条件に failed へ数える

- **`TMPDIR` が書き込み不可の環境で、timeout suite が skip に到達せず部分赤になっていた**のを直した。BSD `mktemp` はテンプレート無しだと `TMPDIR` が書けなくても実 temp へ**黙って fallback する**ため、`mktemp` の成功は「`TMPDIR` が使える」を意味しない。一方この suite が検査するアダプタは reason ファイルを `${TMPDIR:-/tmp}/` へ置くので、書けないと timeout と crash の区別が成立せず、その 5 件だけが落ちる — **ゲートは通ったのに検査対象は動かない**という食い違いになる。ゲートが見るものを、suite が実際に必要とするもの（`TMPDIR` へ書けるか）へ揃えた。実測: 書き込み不可の `TMPDIR` で 5 件赤 → 行頭 `○ skip` + rc=0。skip の文言は「ここから先が成立しない」までに留める — 直前の静的検査は既に走っているので、「1 件も実行していない」と書くと診断が事実と食い違う

- **`mktemp` の失敗理由を捨てる skip ゲートを 24 suite で直した。** `mktemp -d ... 2>/dev/null` は read-only 以外の失敗（TMPDIR が不正なパス・quota 超過など）まで「書き込み可能な環境で再実行してください」に誤帰属する。恒常的に壊れた TMPDIR は suite 群を exit 0 で無効化し続け、skip の連鎖はランナーのサマリーでは正常に見える。`2>&1` で受けると成功時はパス・失敗時は理由が同じ変数に入るので、skip 行へ併記する。実測: `TMPDIR=/nonexistent` で `mktemp: mkdtemp failed on ...: No such file or directory` が skip 行の直後に出る。再混入は `tests/run-all/` の case 15 が固定する

- **`validate-docs` の docs 走査が失敗を空文字へ畳み込んでいた**のを直した。`2>/dev/null` + `|| true` + パイプの三重飲み込みは、`find`/`xargs` が落ちても「入力が空」と同じ結果になり、その入力を対象にした検査が**検査 0 件で pass** へ静かに退化する。「該当なし」と「走査失敗」を分け、後者は名指しで止める

- **`cli-registry-completeness` のレジストリ参照が診断ゼロで途中死する**形を直した。裸の `x="$(get_cli_... "$cli")"` は `set -euo pipefail` 下で失敗すると**直前までの出力を出して rc=1、メッセージ無し**で終わり、どの CLI のどの lookup が落ちたのか読めない。現状この経路は到達不能（parser が default arm を強制するため lookup は必ず値を返す）だが、その不変条件に依存した fail-closed なので、緩めた瞬間に「診断不能な red」へ変わる。参照を `lookup_checked` へ集約して名指しする。**カウントは親シェルで上げる** — 呼び出しは `x="$(lookup_checked ...)"` の形＝サブシェルなので、その中でカウンタを増やしても親には残らず、✗ 行だけ出て pass を名乗れる（実測）

### 追加

- **環境都合で消えてはいけない suite の名簿を `tests/run-all.sh` に持たせた。** skip 契約（部分 skip 禁止・行頭 `○ skip`・ランナーは pass と別に数える）は正しいが、**強制する主体が居なかった** — このリポジトリに CI は無く、ランナーが非 0 になるのは「pass が 0 件」のときだけなので、`yq` や `mcp/node_modules` が無いマシンでは該当 suite が丸ごと skip され、それでも全体は緑になっていた（実測）。名簿の suite が skip したら失敗として扱う。**既定を fail-closed** にし、回せない環境は `FF_RUN_ALL_ALLOW_SKIP="<名前...>"`（`all` も可）で**明示的に宣言**する — 衝突しているのは「環境都合の skip を許容するかどうか」ではなく「**誰が許容を宣言するか**」で、黙って消えるのをやめるのが目的。名簿に実在しない名前が残ると何も守らないため、登録照合が実在も確かめる。実測: `yq` を PATH から外すと 6 suite が名指しされ rc=1、明示宣言すればその指摘は消える

- **`tests/run-all.sh` に既定 suite 一覧の登録漏れ検査を足した。** 一覧（`SCRIPTS` 配列）は手で維持されており、**1 行消しても誰も気づかない** — 消した suite は走らず、残り全部が緑のまま「All ... passed」を出す。自己テストは擬似 suite を明示引数で渡してランナーの集計を検査する作りなので、既定の配列を一度も読まず、登録の正しさは規律だけで保たれていた。実体（`tests/<name>/verify.sh`）と突き合わせ、未登録があれば名指しして非 0 で終わる。走査が 0 件なら「漏れなし」ではなく「検査が成立していない」として落とす。`FF_RUN_ALL_CHECK_REGISTRATION=1` で照合だけを回せるので、全 suite を走らせずに検査できる（自己テストはこの入口を使う）

### 修正

- **途中で死んだ test suite が `rc=0` で「pass」と報告される fail-open を、全 suite で塞いだ。** `set -euo pipefail` + `trap 'rm -rf "$WORK"' EXIT` という定型は、suite が途中死してもトラップ最終コマンド（`rm`）の成功ステータスが終了ステータスを上書きするため 0 で終わる。ランナーはそれを passed に数えるので、**アサーションが 1 件も走らないまま「全部通った」と報告される**。実測: `trap ... EXIT` を持つ 23 suite のうち **20 本**が該当した（各 suite のトラップ直後に未定義変数の参照を注入し、rc を測定）。終了ステータスを保存し直すだけでは直らない — `set -u` による死ではトラップ突入時の `$?` が **0** になるため。「**rc=0 なのに最後まで到達していない**」を中断として扱う形にした（明示的な非 0 終了はそのまま通す）。再混入は `tests/run-all/` の case 12 が構造で固定する。走査件数も主張に含めており、走査対象 0 件を「違反なし」と読まない（初版がまさにそうなっていて、変異が素通りした）。検査の前提（素の `rm -rf` トラップが実際に rc=0 へ潰すこと）は静的 fixture で対照する

### 修正

- **`CODEX_REVIEW_MAX_DIFF_BYTES` の上限超過が `exit 0` だった**のを非 0（3）へ改めた。「小さすぎるからスキップ」（`CODEX_REVIEW_MIN_LINES`、0）と「大きすぎてレビューできない」は別物で、後者を 0 で返すと呼び出し側から**レビュー成功と区別できない** — マージゲートは緑になるのにレビューは行われておらず、しかも**最もレビューが要る大きな差分ほど素通りする**。置き換え対象だった自前ラッパーは上限超過を失敗として扱っており、移行で意味が反転していた。出力には実測値・閾値・回避方法（閾値を上げる / `0` で無効化）を出す。終了コードの意味をファイル冒頭に一覧化した（0 = 完走 or 意図的なスキップ、2 = 入力の誤り、3 = 大きすぎてレビュー不能、その他 = 委譲先の終了コード）

### 修正

- **`scripts/templates/codex-review.sh` の数値正規化が 8 進解釈になっていた**のを直した。先頭ゼロを 10 進へ正規化するつもりで `printf '%d'` を使っていたが、bash はこれを 8 進として解釈する — `010` が 8 になり、`008` は `invalid number` で落ちる（実測）。閾値を `010` と書いた利用者は「10 行未満をスキップ」のつもりで 8 行の歯止めを得る。`$((10#$1))` へ変更した。検査も rc だけを見る形（8 進で解釈されても「落ちなかった」で通る）から、**スキップ通知に出る数値そのものを照合する**形へ直した

- **`--list-reviewers` が逃がし弁と旧 env の判定より後ろにあった**のを直した。一覧はレビューを走らせる操作ではないので、`SKIP_CODEX_REVIEW=1` で止まるのは筋が通らない（実測で一覧が出ずスキップ通知だけが出た）。空の `CODEX_DEFAULT_REVIEWERS` が設定された環境でも一覧の前に拒否されていた。直前のコメントが「skip / 旧 env / diff 閾値のいずれも通さない」と宣言していたので、**コメントが実装より先を行っている**状態でもあった

### 追加

- **`scripts/multi-agent.sh` に `--list-perspectives` と `--exclude-perspective` を足した。** 前者は `--task` に対応する観点の一覧を 1 行 1 件で出して終わる（プランを構築せず CLI も起動しない）。後者はプランから観点を落とす（繰り返し可）。**存在しない観点名は黙って無視せず非 0 で拒否する** — typo が「除外したつもり」で素通りすると、意図せず課金される観点が走る。一覧も検証も観点の実体（`scripts/perspectives/<task>/*.md`）から導出しており、別に配列を持たない（ファイルを足したときに片方だけ古くなる形を作らない）。除外は包含フィルタへ畳み込まず独立に保つ — `--perspective` を埋めると `--cli` との併用で「明示ペアリング」経路（所有レジストリを迂回する）を意図せず踏む

- **`scripts/templates/codex-review.sh` に、置き換え対象の自前ラッパーが持っていた入口を足した。** `--list-reviewers`（委譲先の `--list-perspectives` へ写す）、`--exclude-reviewers a,b`（観点名の写像つきで `--exclude-perspective` へ展開。包含側と写像表を共有するので、片方だけ改称に追従しない形が起きない）、`CODEX_REVIEW_TIMEOUT_S`（`--timeout` へ写して通知）。`--workdir` は委譲先に対応する概念が無いため**明確に拒否**し、cd してからの実行を案内する（黙って無視すると、指定したディレクトリとは別のリポジトリの diff がレビューされ、成果物を見ても取り違えに気づけない）

- diff サイズの歯止めは、**委譲先がレビューする範囲と同じ範囲**を測る（`BASE...HEAD` に加えて作業ツリーの変更）。`BASE...HEAD` だけを測ると、pre-commit（staged 未コミット）で「0 行」と判定してスキップし、レビューされるはずの変更が静かに飛ぶ。バイナリ変更は `--numstat` が `-` を出し加算では 0 に化けるため、**行数では測れない**と判断してスキップ対象から外す（測れないものを「小さい」と読むと 200KB のバイナリ追加が無言で飛ぶ）。閾値は 18 桁を超えると拒否する — 数字だけでも桁があふれると shell の整数比較が `integer expression expected` で失敗し、if の条件としては偽になって**歯止めが黙って効かなくなる**（実測でレビューが全件走った）。先頭ゼロ（`00`）は 10 進へ正規化する（文字列比較で `0` と区別すると、実効値 0 の歯止めが有効化されあらゆる diff がスキップされる）。git が失敗したときはその理由も添える

- **diff サイズによるレビューのスキップ**（`CODEX_REVIEW_MIN_LINES` / `CODEX_REVIEW_MAX_DIFF_BYTES`）。旧ラッパーが持っていたコスト制御で、**既定は無効**。既定で有効にすると、これまで走っていたレビューが黙ってスキップされる側へ倒れ、しかも「走らなかった」ことに気づく手がかりが無い。非数値は非 0 で拒否する（黙って既定へ落とすと、歯止めを設定したつもりで全件走る）。スキップしたときは閾値と実測値を 1 行出す。閾値が設定されているのに比較の基準（`--base`）が無い場合も拒否する — 基準の既定推論をシムに持たせるとオーケストレータと同じ推論の 2 つ目のコピーになるため、守れない歯止めを黙って無視するのではなく明示的に止める

### 修正

- **`scripts/setup-multi-agent.sh` のラッパー配置を原子的にした。** 従来は `cp` で配置先を直接上書きしており、書き込み途中で失敗すると**壊れたラッパーが残る**。しかもエラーは「配置に失敗しました」としか言わないので、既存ファイルが壊れたことも退避先に前の版があることも伝わらなかった。同一ディレクトリの一時ファイルへ書き、実行権限まで付けてから `mv` する形にした（`rename(2)` は同一ファイルシステム内で原子的なので、配置先は「前の内容」か「新しい内容」しか取らず、途中の姿を観測されない）。一時ファイルは `trap ... EXIT INT TERM` で確実に消す — 中断で残ると**実行ビットの立った見慣れないファイル**が消費プロジェクトの git 管理下 `scripts/` に置き去りになり、再実行のたび増える（実測）。失敗経路はいずれも終了時点の状態を伝える。オーケストレータの場所を記録するサイドカーは、**ラッパーの配置が成功してから**書くようにした（先に書くと、配置に失敗したときに「既存ファイルは変更していません」と言いながら、利用者が持っていなかったファイルを作った状態で終わる）

- **同梱ラッパーの検査で使う「AI CLI 直接起動」検出器が、実際の違反を見逃していた**のを直した。コメント除去に `sed 's/#.*$//'` を使っていたため、クォート内の `#` や `${var#pat}` の `#` まで切り、**同じ行の実行部分が走査対象から消えていた**。実測: `base="${1#--base=}"; codex exec ...` は `base="${1` だけが残り、文字列リテラルに `#` を含む行は行ごと消えて、どちらも「clean」と報告された。クォート状態を追う除去器へ置き換え、この 2 つの形を fixture で固定した。**残る限界**（コメントに明記）: ANSI-C クォート `$'...\'...'`、改行をまたぐ文字列、heredoc の本文はモデル化していないため、これらの中に隠された直接起動は依然として見逃す

### ドキュメント

- **Windows 記述の矛盾を解消した。** 「対応プラットフォーム」節が Windows ネイティブ非対応（配布物が端から端まで bash）と宣言している一方で、初学者向けの導入文書は「コマンドプロンプト（Windows）で実行」と書いており、いちばん踏まれやすい経路が矛盾していた。導入文書に WSL2 / Git Bash の明示と相互参照を追加し、コマンドプロンプトでの実行指示を削除。削除防止ハーネス文書の「主対象は Windows 環境」も、**エージェントの破壊的操作を止める話であってツールキット自身が Windows ネイティブで動く意味ではない**と適用範囲を限定した。いずれも `tests/docs-gates/` で退行を固定する（リンク先そのものを要求する形。語だけを見る照合は本文の別箇所に同じ語が残っていると素通りする）

### 変更

- **`scripts/templates/codex-review.sh` が pnpm の透過する `--` を拒否していた**のを直した。pnpm は版によって `pnpm run x -- --opt` の `--` をスクリプトへ**除去せず透過する**（実測: pnpm 9.15.9 で argv[1] が `'--'`。npm は除去する）。各リポジトリの手順書は `pnpm code-review:codex -- --base develop` の形なので、シムがこれを不明な引数として rc=2 で拒否すると**文書どおりのコマンドが動かない**。`--` は利用者が渡した引数ではなくパッケージマネージャが挟むものなので、「黙って捨てない」の対象として不適切だった。位置は版や呼び出し方で変わりうるため、先頭に限定せず読み飛ばす。併せて GNU 慣用の `--base=develop` / `--reviewers=a,b` / `--timeout=300` 形式も受ける（旧ラッパーが受けており手順書やスクリプトに残りうる。`--opt=` と値が空の場合は、黙って既定へ落とさず拒否する）。既存の自前ラッパーはこの挙動を把握して先頭 `--` を読み飛ばしていたが、**シムがそれを引き継がなかった**のが原因

### 変更

- **`scripts/templates/codex-review.sh` が旧 `CODEX_*` 環境変数を拒否ではなく写すようにした。** 0.28.0 では 3 つとも非 0 で拒否していた（黙って無視すると「指定したつもりの設定が効かないまま既定で走る」ため）。判断自体は正しかったが、消費リポジトリを実測すると **7 本すべてがこれらを設定しており**、拒否がそのまま「移行できない」を意味していた。黙殺と拒否の間に**写像 + 1 行通知**を置く。`CODEX_MODEL` → `MULTI_AGENT_MODEL_CODEX_CLI`、`CODEX_DEFAULT_REVIEWERS` → 既定の観点（観点名の写像も適用）。`CODEX_REASONING_EFFORT` は**拒否のまま**で、effort 単体を受ける入口が無くプロファイルへモデルごと束ねる必要があるため 1:1 変換できない（推測で写すと「指定したつもり」が別の意味で通る）。優先順位も固定した — 新旧が同時にあるときは新を優先して旧を無視した旨を通知し、`--reviewers` の明示指定は `CODEX_DEFAULT_REVIEWERS` より強い。「新しい設定」は `MULTI_AGENT_MODEL_CODEX_CLI` **だけではなく** `MULTI_AGENT_CODEX_PROFILE` も含む — codex はモデルとプロファイルが排他で、プロファイルを見ずにモデルを写すと、効かない `CODEX_REASONING_EFFORT` を捨ててプロファイルへ移行した**最も正しく移行した利用者だけ**が、自分では設定していない変数との衝突で落ちる。観点リストは `${VAR//[[:space:]]/}` で空白を除去してから分解する（`a, b` の 2 件目が写像表を通らず、通知も出ないまま存在しない観点として委譲される）。設定済みの空リストは拒否する — モデルの空値は「指定なし」と読めるが、リストの空値は「計算結果が 0 件」であり、読み飛ばすと既定の観点セットが黙って走って課金される（同じ値をコマンドラインから渡した `--reviewers ""` は元から拒否しており、env だけ通すのは不整合）

- `tests/review-wrapper-shim/` を 51 → 70 検査へ拡張した。stub オーケストレータが **argv に加えて env も記録**するようにし、「写したつもりで export していない」実装を捕まえる。委譲先が実際に読む env 名を **`multi-agent.sh` の `get_cli_model_env_vars` から抽出して照合する** — シムが持つ名前はレジストリ・アダプタと独立した 4 つ目の文字列コピーで、レジストリ側で改名するとシムだけが古い名前を export し、全レビューが黙って既定モデルで走る（実測: 改名しても suite は 57/57 緑のままだった）。この照合自身も初版は `codex-cli)   echo "..."` をファイル全体から拾って別 case の `"codex"` に一致し**素通しで緑**だったため、抽出を関数本体へ限定し、取れた値が `MULTI_AGENT_*` の形であることまで確かめる。写像表の 6 件は 1 件ずつ検査し、回った件数そのものも固定する（ループが途中で終わると PASS が減るだけで FAIL は 0 のまま「全 N 件 pass」と表示される）。通知が **stderr** へ出ることも固定した（stdout と合流させて grep すると、通知が stdout へ移っても検査が通る）。拒否経路では委譲先を一度も起動しないことを argv ログの空で確かめる（終了コードだけを見ていると「委譲してから非 0 を返す」退行で課金を伴う実行を見逃す）

## [0.28.0] - 2026-08-11

### 追加

- **`scripts/adapters/adapter-common.sh` が CLI の stdin を明示的に閉じる**ようにした。従来は「非同期リストの stdin は POSIX により /dev/null になる」ことに依拠していたが、その規定が効くのは**ジョブ制御が無効なとき**だけで、直前の `set -m`（ウォッチドッグがプロセスグループを kill するために必要）がそれを有効にしている。実測（bash 3.2 / 5、呼び出し側の stdin が開いたパイプ）: ジョブ制御 off なら fd 0 は /dev/null で即座に返り、`set -m` 後は fd 0 がパイプのままブロックする。今日壊れていなかったのは全アダプタが `result=$(...)` の形で呼んでおり、コマンド置換の中では bash がジョブ制御を無効にするから — つまり**依拠していた理由とは別の理由**で助かっていた。`result=$(...)` を `> file` に書き換えるだけの素直なリファクタで、stdin を読む CLI が制限時間いっぱい無言で待つ状態が復活する。明示的に閉じて、成立理由をリファクタ耐性のあるものにした。5 CLI はいずれもプロンプトを argv で受け取り stdin を使わない

- `scripts/multi-agent.sh` で、**単一 CLI に複数観点を明示指定したときに一部が黙って落ちる**のを直した。CLI と観点の両方が明示されているときは所有権レジストリを迂回する経路があるが、条件が「観点はちょうど 1 つ」に限定されていたため、2 つ以上を渡すと所有権フィルタへ落ちていた。そちらは**所有がゼロのときしか警告しない**ので、一部だけ所有している場合に残りが名指しされないまま消える（実測: 1 つの CLI へ 3 観点を渡すと 1 観点だけが計画された）。迂回側のループは元から複数を回せる形で、条件だけが単数に絞っていた。CLI が 1 つに定まっていれば「この CLI にこれらの観点をやらせる」は曖昧さのない指定なので通す

- **`scripts/templates/codex-review.sh` を同梱**し、`setup-multi-agent.sh` が消費プロジェクトの `<project>/scripts/codex-review.sh` へ配置するようにした。中身は `multi-agent.sh --task review --cli codex-cli` へ委譲する薄いシムで、レビューの実装はオーケストレータ 1 本に収束する。従来この入口は各プロジェクトが自前で持つ 80〜390 行のラッパー（`review-common.sh` / `review-prompts.sh` と 3 本 1 組）で、オーケストレータと同じ仕事を二重に持っていたため実測で 7 リポジトリ・15 ファイルが 13 通りに分岐していた — 依存欠落で起動できないコピー、および下記 stdin の罠を踏むコピーが生まれていた。シムにしたことで依存 2 本が不要になり、分岐の原因そのものが無くなる。**直接 `codex exec` を叩かないことが要点**: codex は stdin が TTY でないと「追加入力」として読みに行き EOF まで待つが、stdout には何も出ないため外からはハングと区別がつかない（実測: `</dev/null` を付ければ完走し、付けずに同期実行すると EOF が来るまで戻らない。なお stderr の `Reading additional input from stdin...` は**成功時にも出る**ため、その行の有無では判別できない — ハングを示すのは stdout が 0 バイトのままという事実の方）。`multi-agent.sh` は `run_with_timeout` 経由で CLI を起動し、そこが stdin を明示的に `/dev/null` へ接続するため、委譲している限りこの罠は起きない（同じ節の adapter-common.sh の項を参照。当初は「非同期実行なので POSIX により /dev/null になる」と考えていたが、直前の `set -m` がその規定を無効にしており成立していなかった）。シムは薄い代わりに、受け取れないオプション（`--exclude-reviewers` 等）と効かない環境変数（`CODEX_MODEL` / `CODEX_REASONING_EFFORT` / `CODEX_DEFAULT_REVIEWERS`）を**黙って捨てず非 0 で拒否し**、正規の経路（`MULTI_AGENT_MODEL_CODEX_CLI` / `MULTI_AGENT_CODEX_PROFILE`）を案内する。`SKIP_CODEX_REVIEW=1` は pre-commit 構成が使う実在の逃がし弁なので尊重する。配置は冪等で、同一内容ならスキップ、利用者が手を入れた既存ファイルは `.bak` へ退避してから置き換え、どちらを行ったかを必ず出力する（黙って上書きしない）。**オーケストレータの実パスはサイドカーファイル（`<project>/scripts/.ff-dev-toolkit-root`）へ記録する** — プラグインの実インストール先はバージョン付きのキャッシュ配下で、固定パスの当て推量は当たらない（実測）。シムへ焼き込まないのは、(1) 配置後のファイルがマシン固有になり、git 管理下の `<project>/scripts/` に入ると他人の環境や CI で壊れる、(2) toolkit 更新のたび内容が変わって冪等比較が毎回不一致になり利用者の退避ファイルが増え続ける、(3) 生成物がシェルコードなのでパスに含まれる `&` や `$` が構文を壊す（実測で `/a&b/` が代入行を破壊した）、の 3 点による。サイドカーは素のデータ 1 行なのでどれも起きない。解決できない場合は推測で走らず、探索順を添えて落とす。候補は存在確認だけでなく**読めて・空でなく・オーケストレータの印を持つ**ことまで見る（0 バイトのファイルを掴むと rc=0・出力ゼロで終わり、元のバグと同じ signature になる）。`FF_DEV_TOOLKIT_ROOT` が設定されているのに使えない場合は、黙って別の toolkit へ落ちずに非 0 で拒否する。旧ラッパーが使っていた観点名（Claude エージェント名）は現行の perspective 名へ写す（文書化されている改称 6 件すべて）。黙って読み替えず 1 行通知する

- `tests/review-wrapper-shim/` を新設した。同梱シムが **AI CLI を直接起動しないこと**を静的に固定し（検出器が効くことを fixture で先に確認してから本体へ適用する。5 CLI すべてを対象にし、コメント中の言及は誤検出しない）、オプションの写し・未対応オプションと環境変数の拒否・逃がし弁の尊重・setup による配置の冪等性を stub オーケストレータで実測する。実 CLI・ネットワーク・課金は伴わない。5 種の変異（直接起動への退行 / 未対応オプションの黙殺 / `--reviewers` の展開漏れ / 既存ファイルの無言上書き / 逃がし弁の無視）すべてで赤になることを実測した。検査は **`FF_DEV_TOOLKIT_ROOT` を設定しない本番経路**も通す — 初期実装はテストが常にこの変数を設定していたため、配置されたシムが自力でオーケストレータへ到達できるかを一度も検証しておらず、固定パスの当て推量が外れることに気づけなかった（cross-model レビューの指摘で判明）

- `docs-template/05-operations/deployment/multi-cli-review-orchestration.md` に「対応プラットフォーム」節を追加した。**Windows はネイティブ非対応**であることと、その理由（配布物のシェルスクリプトが端から端まで bash で、PowerShell / cmd 版は存在しない）を明記し、WSL2 / Git Bash での導入手順と既知の注意点（WSL の場合は AI CLI も WSL 側へ入れる — アダプタは PATH 経由で起動するため）を書いた。いずれも継続検証はしていないことも明記している。あわせて同ファイルの必須 Bash バージョン記述を実態へ修正した（「4.0 以上」→ 実際は stock macOS の 3.2 系互換で書かれている）

- `scripts/multi-agent.sh` の implement タスクで、**staging ディレクトリの実パスをプロンプトへ明示的に渡す**ようにした。従来 `scripts/adapters/adapter-common.sh` の実行境界は「staging にだけ書け・working tree へ直接書くな」と命じる一方で、その staging の実パスはプロンプトのどこにも載っていなかった（orchestrator は統合レポートの本文で言及するだけ）。パスを知らされないまま「ユーザーに聞くな」と併せて指示されたエージェントは推測するしかなく、最も自然な推測は CWD = working tree になる — grok の implement サンドボックスは workspace（CWD 配下は書き込み可）のため、境界宣言が防ぎたかった作業ツリー汚染をむしろ通してしまう形だった。orchestrator が `<output-dir>/<cli>/files/<perspective>/` を解決し、実行前に `mkdir -p` してから `--staging-dir` でアダプタへ渡す。**タスク単位（CLI と観点の組）**にしたのは、同じ CLI に複数の観点が乗るプランでタスクが並列に走るため — CLI 単位だと同名ファイルが後勝ちで黙って消える。これは例外的な構成ではなく、導入済みの CLI が 1 つしかなければ fallback で全観点がその CLI に集まるし、CLI が 1 つ欠けるだけでも fallback 先に 2 観点が乗る（いずれも実測）。レポート本体（`<cli>/<perspective>.md`）と同階層に置かず専用のサブディレクトリへ落とすのは、レポートの書き込みが CLI 完走**後**に走るため、エージェントが同名のファイルを生成すると黙って上書きされるから。ディレクトリを orchestrator 側で先に実在させるのも意図的で、staging が CWD の外に出る構成ではサンドボックス下の親ディレクトリ作成が拒まれることがあり、そこで詰まったエージェントは再び書ける場所を探し始める。プロンプト冒頭の役割文と実行境界は同じ分岐で切り替え、「staging へ書け」と「書くな」が同一プロンプト内で衝突しないようにした（衝突するとエージェントは矛盾を自分で解消して working tree へ向かう）

- **プロンプトが staging について断言する 3 点（絶対パスである・実在する・書き込める）を、断言する層で検証する**ようにした。検証の無い断定は、相対パス・不在パス・read-only パスを渡された直叩き実行でそのまま嘘になる。相対パスが特に危険で、「これは絶対パスだ」と言われたエージェントは自分の CWD 基準で解決するため、書き込み先が作業ツリーになる。orchestrator 側でも出力先を実在させた直後に絶対かつ物理パスへ正規化し、`mkdir -p` が既存ディレクトリに対しては権限に関係なく成功することを踏まえて書き込み可否を別途検査する。書けないと分かった時点で当該タスクを失敗させ、`--output-dir` の権限を確認せよという対処と「そのまま再実行しても同じく失敗する」ことまで出す

- staging が渡されない implement を **fail-loud** にした。ファイルを書かず内容を応答へインライン出力する退避モードは、`--inline-output` の明示的なオプトインでのみ選べる。従来は「パスが空なら退避」だったため、orchestrator 側とアダプタ側に二重化された分岐条件の片方だけが壊れたとき、渡し忘れが警告なしで退避モードへ落ちていた。しかもその場合レポートファイルはインライン内容を含んで正常に書かれるので、「出力ファイルが無い」バックストップにも掛からず、終了コード 0・生成ファイル 0 個・警告なしで終わる

- 実行前の出力クリアが、implement の staging も対象に含むようにした。従来は各実行が自分のレポート `<cli>/<perspective>.md` だけを消しており、生成ファイル本体は前回実行のものがそのまま残っていた。統合レポートが「staging にあるものが今回の成果」と案内する以上、今回何も生成しなかった実行のあとに前回の生成物が残る状態は、レポートについて既に塞いである失敗（出力の無いタスクの結果として、前回の同名ファイルが最新として読まれる）と同型の静かな誤読になる。削除の失敗は握り潰さず、真因を名指しして実行を止める — rc を捨てると、消せなかった前回の生成物が今回の成果として案内されたまま終了コード 0 で終わり、痕跡は `rm` 自身の標準エラー 1 行だけになる（並列実行では他タスクの出力に紛れる）。掃除の範囲は実行プランが持つ (CLI, 観点) の組に閉じており、他 CLI・他観点・無関係なファイルには触れない

- 統合レポートが staging を**実測して**案内するようにした。各セクションに実パスと実際に見つかったファイル数を書き、0 件なら 0 件と明記する。生成ファイル数が 0 でも失敗にはしない（分析だけで生成物が無い結果は正当）が、無条件に「生成物は staging にある」と案内して利用者を空のディレクトリへ送ることはしない。あわせて「掃除されるのは今回の実行プランに含まれるタスクの staging だけ」であることをレポートと `skills/multi-implement/SKILL.md` の双方に明記した — 対象を絞った実行では、プランに入らなかったタスクの出力が前回のまま残る

- staging が CLI のサンドボックス境界（アダプタは `cd` しないため、CLI が継承する CWD）の外に出る場合に警告を出すようにした。判定は両辺とも物理パスで行う。既定の出力先はリポジトリルート（物理パス）由来である一方、シェルの作業ディレクトリは論理パスなので、揃えないと symlink 越しのチェックアウトではリポジトリルートに居ながら毎回誤発火し、「リポジトリルートで実行せよ」という案内をすでにそこに居る利用者へ出すことになる。hard fail にはしていない — サンドボックスを持たない CLI では現に動く経路であり、ラッパー自身のレポート書き込みはそもそもサンドボックス外だから。助言の警告と致命的な失敗はグリフを分けて見分けられるようにした

- `docs-template/scripts/ace/` の 4 スクリプトに、**フェンス内の正準形エントリ見出し**（`### ACE-9-9:` のような実 ID の例示）への統一的な扱いを導入した。従来はフェンスが分割の前処理で空白化されず、正準形の例示が split の境界になって、存在しないエントリと存在しないカテゴリが件数へ入る（形式ゲートのパーサでは幻の 2 エントリ、件数ゲートでは「対になっているのに未閉フェンス」という誤診断のいずれかになる）。扱いは 2 層に分けた: **ゲート**（件数・形式、および refine の CLI）は fail-loud に拒否し、「例示なら ID を ACE-XXX のような非正準形へ / 実エントリのつもりならフェンスの対応を確認」の両対処をファイル・行・ID の名指しで案内する。**パーサ**（形式ゲートの `splitEntries`・reuse の `parsePlaybookEntries`・refine の `measureEntryLines`）は 3 者一致でフェンス内見出しを除外し、除外したことを警告で表面化させる — 読み取り専用ツールは汚れた入力でも走れる方が有用で、状態そのものはゲートが commit 前に止める。除外は見出し境界だけでなく**フィールド抽出と相互参照集計にも**及ぶ: フェンス空白化済みセグメントから抽出することで、実エントリに欠けたフィールド（Helpful 等）がフェンス内の例示値で埋まる流入と、フェンス内の ID 出現・幻の owner 境界による crossRef の過大計上を防ぐ（cross-model レビューで実測した 2 つの Critical）。あわせて reuse の HTML コメント前処理を「除去」から他 3 スクリプトと同じ「同一行数の空白化」へ揃え、警告の行番号が先行コメントの行数ぶんずれる問題も解消した（前処理の単一源は `blankHtmlBlockComments` として export）。判定の源は新設の `findFencedCanonicalHeadings`（フェンス空白化の単一源と同居。空白化が文字数を保つ性質を使い、同一 offset の文字比較でフェンス内外を判別する）。境界をフェンス空白化側へ付け替える案は採らなかった — セグメント跨ぎで偶然対になる閉じ忘れの曖昧形で、実エントリが「引用」として静かに吸収されるため。同曖昧形の診断は従来の「未閉フェンス」から真因（フェンス内の正準形見出し）の名指しへ移し、拒否する入力集合が check と refine で一致することは維持した。PLAYBOOK §エントリID規則にも「フェンス内の見出し例示は ACE-XXX で」の運用規則を追記。形式ゲートの検査は最初の違反で打ち切らず全ファイル分を収集してから一括報告する（未閉フェンスのファイルはスキップとして記録し exit 2、それ以外の違反は exit 1）。既存の live / 同梱シードは全て非正準形の例示のみで影響なし（実測）。修正前の実装に対して、パーサが幻のエントリを数えること・誤診断メッセージが出ることの両方を実測し、検出無効化の変異で統合テスト 2 件が赤化することも確認した

- `docs-template/scripts/ace/check-entry-format.ts` に ACE ID 形状の fail-loud 検査を追加した。エントリ見出しの**認識**（`ACE_ENTRY_ID_SOURCE`。広い）と実 ID としての**妥当性**（新設の `ACE_ENTRY_ID_SHAPE` = `^ACE-(?:\d{3}|i?\d+(?:-\d+)+)$`。狭い — 単段を許すのは旧 3 桁形式だけで、PR 由来・Issue 由来とも連番必須）は二段構えで、不正 ID（二重ハイフン `ACE-337--1`・アンダースコア `ACE-1_9`・英字 suffix `ACE-01a` / `ACE-438-1a`・連番の無い単段 `ACE-1` / `ACE-i425`）はこれまで**静かに通っていた** — どのゲートも「この ID は形式が不正」とは言わなかった。認識側を狭めて対処しないのは意図的で、静かに数えないと「件数ゲートは数えないのに refine/reuse は数える」というスクリプト間の分裂（見出し認識の単一源化が解消した症状）が再発する。認識したうえで形式ゲートが非 0 で名指しし、採番規則に沿った直し方（`-<連番>` を 1 段増やす）まで案内する。英字 suffix は**妥当な形状ではない**と決定した — 採番規則に suffix の定義が無く、許すと参照走査の単語境界の都合で同じエントリが suffix の有無で 2 通りに参照されえて、カウンターと stale 判定が分裂するため。単一源化の際の正準 ID 一覧（CANONICAL_IDS）はこの決定に合わせて「認識される」ことの検査へ役割を狭め、suffix 形は「認識されるが妥当ではない」ことを固定する専用テストへ分離した。既存の live 全エントリ（実測時点 299 件）と同梱見本 3 件はすべて妥当形で、赤にならないことを実測済み。形状の正規表現を suffix 許容へ変異させると 3 テストが赤化することも実測した
- `tests/claude-hooks-path/` を追加した。開発リポジトリ（SSOT）側の `<repo>/.claude/settings.json` が定義する hook 起動コマンドについて、プロジェクトルートの解決が `CLAUDE_PROJECT_DIR` 未設定・空の環境でも安全であることを、実物のコマンド文字列をイベント別の正確な JSON パスから抽出してそのまま実行し固定する。解決は env → `git rev-parse --show-toplevel` の順で「hook ファイルが実在する」候補を選ぶ（env は権威ではなく候補 — 実在ゲートで降格し、両候補が有効なら env が優先される）。どちらも解決できなければ fail-open（exit 0）しつつ、起動ごとに 1 行の診断を `hookSpecificOutput.additionalContext` の JSON として stdout へ出す — exit 0 + stderr だけの診断は hook 出力仕様上ユーザーに届かず、「見える失敗」を「静かな無効化」に変えてしまうため。診断は「ルート未解決」と「候補ルートはあるが hook ファイル不在」を区別して名指しし、対処の案内が嘘にならない形にした。旧コマンドは env 直付けだったため、未設定環境ではルート直下の `/.claude/hooks/...` を叩いて `No such file or directory` になっていた（修正前のコマンドに対して赤化と旧症状 rc=127 の再現を実測）。検査は env あり / git fallback / 解決不能 / hook 不在の区別 / 空白・メタ文字入りパス / 候補の優先順位と継続 / stdin の hook JSON 素通し / 旧形の残存なし、の各経路 × 2 hook（sh -c 実行で POSIX 範囲も固定）。settings.json を持たないチェックアウト（この公開リポジトリを含む）では行頭 `○ skip` で成功扱いになり、対象 hook 定義の片方欠落・重複は設定事故として fail-closed になる

### 修正

- `scripts/adapters/codex-cli-adapter.sh` が implement タスクに対して **codex が受け付けない `--sandbox` 値**（`network-off`）を渡していたのを直した。codex の `--sandbox` は `read-only` / `workspace-write` / `danger-full-access` の閉じた列挙で、それ以外は**引数解析の段階で rc=2** になる — CLI 本体は 1 バイトも動かない。codex-cli は implement の既定ラインナップで refactoring 観点を担当するため、素の implement 実行は毎回その観点を丸ごと失い、レポートには INCOMPLETE 成果物だけが残っていた（「アダプタの設定が壊れている」とは書かれないので、読み手は CLI 側の一時的な失敗を疑うことになる）。implement は staging へ成果物を書く必要があるので `workspace-write` にした。codex はこのモード 1 つに書き込み境界とネットワークの両方を束ねており、「CWD 内に閉じるがネットは切る」を別々に選ぶ値が存在しない — 実測では `read-only` / `workspace-write` はどちらも既定でネットワーク遮断、`danger-full-access` だけが開放なので、`workspace-write` が旧 `network-off` の意図（staging へ書けてネットは切れたまま）を満たす唯一の値である。grok の `workspace` プロファイルとは**書き込み軸での**対応物にあたる（grok の同プロファイル下のネットワーク挙動は未測定なので、全面的な同等性は主張しない）

- implement の codex 実行が `-c sandbox_workspace_write.network_access=false` を明示的に渡すようにした。これはモード既定と同じ値なので通常の環境では何も変えない — 効くのは利用者の設定ファイルが `[sandbox_workspace_write] network_access = true` を書いている場合で、実測ではその設定下の `workspace-write` 実行がネットワークに到達し（curl → 200）、この上書きを足すと再び遮断される（→ 000）。渡さない場合、利用者は**どこにも signal の無いまま**ネットワーク接続された implement 実行を得る（標準出力にも成果物にもレポートにも出ない）。渡すことは弱支配する: キー名が上流でリネームされれば上書きは単に適用されなくなり、挙動は渡さなかった場合とまったく同じところへ戻るだけで、悪化はしない。なおキー名が黙って無効化されることは検出できる — `codex exec --strict-config` は未知の `-c` 上書きを rc=1 と "unknown configuration field ... in -c/--config override" で拒否するので、テスト側が使い捨ての設定ディレクトリでそれを検査する。本番の実行で `--strict-config` を使わないのは、それが**利用者自身の設定ファイル**の未知フィールドまで hard error にしてしまい、この上書きと無関係な理由で他者の環境の実行を壊すため

- あわせて、`scripts/adapters/grok-cli-adapter.sh` と `scripts/multi-agent.sh` に残っていた「codex は network-off を使う」という記述を実態へ合わせ、staging がサンドボックス境界の外に出る場合の警告文にも codex 側のモード名を書いた（この警告は codex については本修正まで到達しない経路だった — 引数解析で落ちていたため staging に触れる所まで行っていなかった）。`scripts/adapters/gemini-cli-adapter.sh` のコメントにあった「`--sandbox`（read-only）」も直した — gemini の `--sandbox` は boolean で、モード名を取らない。フラグが表現できないモード名をコメントが主張している状態は、本項が扱っている事故そのもののクラスにあたる

- 新設の `tests/adapter-sandbox-contract/` が、上記のクラス（アダプタが、その CLI の受け付けない sandbox 値を渡す）を 3 層で固定する。既存の argv 実測 suite は stub CLI が任意の argv を受け付けるため、列挙違反の値が一度も評価されず緑のままだった。**層 1** は stub CLI で argv を実測し、CLI ごとの `--sandbox` の**形**（値つき / boolean 単独 / そもそも渡さない）と task-type ごとの**値**を固定し、値つきの CLI ではその値が宣言した列挙の要素であることまで見る。**層 2** は照合の**向きを逆にして**「宣言した列挙 ⊆ 実 CLI が `--help` で公表する列挙」を突き合わせる — 層 1 だけでは宣言側に不正値を書き足せば緑になり、テスト内で閉じた検査はそれを書く人を止められないため、宣言を外部の権威（CLI 自身の出力）へ突き合わせる。**層 0** は宣言テーブル自身の整合を見る: 列挙を*空にする*と空集合は自明に部分集合なので層 2 の照合が 0 件の比較で緑になり、しかも空文字は「列挙を公表しない CLI」の正当なマーカーとして使われているため、無効化の編集が慣用的に見えてしまう。そこで「どの CLI が live 照合可能か」を別途宣言し、可能なはずなのに列挙が空、または不可能なのに列挙が埋まっている、の両方向を落とす。層 2 は列挙照合だけではなく、アダプタが pin する設定キーが今も認識されること、書き込み境界の実測（`read-only`=拒否 / `workspace-write`=許可）が今も成立すること、boolean な CLI が boolean のままであること、`--sandbox` を持たない CLI が今も持たないこと、も検査する。実 CLI を起動するのは `--help`・`codex sandbox`（モデルを呼ばずローカル完結）・`codex exec --strict-config`（使い捨ての設定ディレクトリで走らせるため認証が無く、モデルに到達する前に終わる）だけで、ネットワーク・課金・エージェント実行のいずれも伴わない。CLI が PATH に無いときはその照合だけを `○ skip` として出力に残し、PASS には数えず、末尾に「層 2 を何件走らせたか」を出して 0 件なら警告する — **どの CLI も無い環境では層 2 が 1 件も走らないまま suite が exit 0 になる**ので、その保証の境界を出力と README の双方に明記した。あわせて、この suite 自身が抱えていた fail-open も塞いだ: `trap 'rm -rf "$WORK"' EXIT` はトラップ最終コマンド（`rm`）の成功ステータスが suite の終了ステータスを上書きするため、`set -e` / `set -u` で検査の**途中で死んでも rc=0** で終わり、ランナーは pass に数える。ステータスを保存し直すだけでは足りない — `set -u` による死ではトラップに入った時点の `$?` が既に 0 になる（実測）ので、末尾到達センチネルを併用して倒す。層 0 は宣言テーブル同士の整合だけでなく、宣言している CLI 一覧が**実レジストリと一致すること**と、層 1 が全 CLI × 全 task-type を網羅していることも見る（一覧が自由だと、CLI を 1 つ追加したときにこの suite だけが黙って無検査のまま緑を返す）。層 0 は単独では破れる — `enum_live_checkable` 自体も宣言なので、「照合不可」と「列挙が空」を同時に書けば、列挙を公表しない CLI の正当な形と区別がつかない。そこで層 2 が逆向きの錨を打つ: 実 CLI が列挙を公表しているなら宣言は「照合可能」でなければならない。修正前の実装に対して赤化すること、および 20 種の変異がすべて赤になることを実測した（別の不正値 / 列挙内だが選択として誤った値 / `--sandbox` の削除 / boolean な CLI への値の誤付与 / 宣言に不正値を足す / アダプタと宣言と期待値をすべてつじつま合わせで戻す / **宣言を空にして戻す** / **`--sandbox` の重複**（値が両方妥当でも CLI は重複を拒否して起動前に死ぬ）/ **等号形 `--sandbox=<値>` の誤付与** / **`case` の既定枝の不正値** / **アダプタが CLI 起動前に死ぬ形** / **ヘルプが短縮フラグ形になり列挙を公表し始める形** / **ヘルプが非 0 で壊れる形**）。後半 7 つは初版の suite を素通りしており、セルフレビューで発見して塞いだ

- `scripts/multi-agent.sh` の並列実行が、free-tier CLI に集中した複数観点を**同時 burst** で叩くのを直した。minimize_cost 戦略は premium の担当観点を最安 tier へ振り替えるが、振替先の free-tier CLI にはレート制限があり、本ツールは実行時 fallback を意図的に持たないため、throttle されたタスクは別 CLI で再実行されず**その観点のカバレッジがゼロ**になる。対策は 2 層: (1) 実行層 — free-tier CLI のタスクは 1 本のワーカーで**逐次**実行する（CLI 間の並列は維持。premium / standard tier もタスク単位の並列のまま — 一律の逐次化は、既定の pair モードで premium が数観点を持つ形の実行時間を観点数倍にする退行になるため、tier で限定する）。タスクごとの終了コードは 1 ファイルずつ記録して回収し、ワーカーが記録前に死んだ形も「沈黙の未実行」ではなく失敗として数える。(2) プラン層 — free-tier CLI に複数観点が乗るプランでは、レート制限リスクと「fallback 無し = throttle された観点はカバレッジゼロ」という帰結を dry-run / 実行前の表示で名指しで警告する。タスク rc の記録は tmp へ書いて mv する原子的保存とし、回収側は数値検証を通す — 書き込み途中の死で空の rc が残ると bash 3.2 では `[[ "" -eq 0 ]]` が真になり、失敗タスクがサルベージ成果物の存在だけで「Done」へ化ける（空・非数値・読めない rc はいずれも判定不能として失敗へ倒す）。status dir は実行ごとに一意にして同一出力先の並行実行が互いの rc を混同しないようにし、逐次ワーカーは各タスクの前に進捗を名乗り、記録失敗も名指ししてから死ぬ。警告は `--sequential` でも表示する（逐次でも連続リクエストの throttle リスクは同じで、対処が「--sequential を使う」から「観点を分散する」へ変わるだけ）。free-tier 側は逐次化により最悪待ち時間が観点数倍（観点数 × timeout）になることを受け入れた — この帰結はプラン警告にも明記し、premium を逐次化しない理由と対にした。新設の `tests/multi-agent-serialization/` が、プラン警告の文言・free-tier CLI の start/end ログの非交差（厳密な交互列。awk の本文 exit が END に上書きされる形を避けたフラグ合成）・**standard tier の並列維持**（tier 限定が一律逐次化へ退行すると赤くなる対称検査）・途中失敗後の継続と失敗の名指し、を固定する — 修正前の実装では警告 2 件と交差検出 1 件の計 3 アサーションが赤化することを実測した

- サブエージェントのレビュー / 探索 / 実装プロンプト（`scripts/adapters/adapter-common.sh` の build_prompt）に実行境界（Execution Boundary）宣言を追加した。サブプロセスの CLI がレビュー対象プロジェクトの AGENTS.md やレビュー用スキルを読み込み、プロジェクト規約に従って**別のレビューラッパーや AI CLI を再帰起動**し、レビュー結果を返さないままタイムアウトする事故が実レビューで起きていた。境界宣言は「この実行は入れ子のサブエージェントであり、**このプロンプトのタスク自体は自分で遂行する**。禁止するのは追加のエージェントへの委譲だけ（レビューラッパー・スキル / slash command・別 AI CLI の起動）」「単一応答で最終レポートを返して止まる」を明記する — 初版の「レビュー手順を起動しない」という文言は、実 CLI レビューで「現在要求されているレビューの実行自体の禁止と解釈でき、モデルがレビューを拒否・省略する余地がある」と指摘され、委譲の禁止に限定し直した（過剰禁止は再帰と逆向きの実害を作る）。ファイル操作の境界は task-type で切り替える（review / explore は read-only + stdout への報告を明示、implement は staging 配下のみ + パス未伝達時はインライン出力へ退避 — staging の実パスは現状プロンプトに載らないため）。宣言は perspective（プロジェクト側指示文の入口）より前に置く — 先に読ませる意図の設計判断で、前置と後置の効果差は未測定（固定するのは位置の一貫性）。新設の `tests/adapter-prompt-guard/` が、宣言の生成・位置・task-type 別のファイル境界・codex アダプタの実 argv への到達を固定する（宣言なしの旧実装では 14 中 13 アサーションが、中断なく全件実行されたうえで赤化することを実測）。ガードの実効性（LLM が従うか）は stub では測れないため、実 CLI での完走確認（2 回、いずれも制限時間内に complete・再帰起動なし）を対応 PR に記録した

- `scripts/multi-agent.sh` の統合レポートが、Critical 0 件のレビューにも `CRITICAL_BLOCK` マーカー（「Critical issues detected」）を付けるのを直した。旧判定式は重大度に関係なく `[ファイル:行]` 形式の箇条書きすべてに発火したため、Important のみのレビューでも Critical と宣言していた。マーカーは pre-push ゲートが push をブロックする根拠なので、誤出力は「Critical が無いのに push が止まる」誤ブロック、出力漏れは「実 Critical の素通り」で、後者の方が悪い（誤ブロックは気づけるが素通りは気づけない）。判定は構造ベースへ置き換え、**連結後の統合レポートではなく各 result file の本文に掛ける** — 連結後に掛けると、1 本の CLI 出力の未閉フェンスが後続セクション全部を不可視にする越境マスクと、レポート組み立て用の節見出しの判定への混入が構造的に生まれる。発火は 3 経路のみ: (a) critical を含む見出し配下の箇条書き（大文字小文字は tolower で吸収し、同梱 perspective テンプレート群の CRITICAL Issues / Critical Vulnerabilities / Critical Gaps 表記を覆う。サブ見出しではスコープを維持し、no critical / non-critical 見出しと「- なし」「- none」等の空所見箇条書きは不算入）、(b) 集計行 `- Critical[ Issues/ Vulnerabilities/ Gaps]: N`（N>=1。行頭アンカー + 語彙固定で散文の言及を拾わない）、(c) 行頭の `CRITICAL:` マーカー。コードフェンス内（先頭空白許容）は引用として数えない — 本ツールが自身のスクリプトや perspective 文書をレビューすると、テンプレートの Critical 見出しごと引用される形が実際に起こる。フェンスが閉じないまま本文が終わる・awk 自体が失敗する、のいずれも「判定不能」として安全側（マーカーあり + stderr 診断）へ倒し、判定不能を Critical なしとして通さない。検出力は新設の `tests/multi-agent-critical-marker/` が stub CLI で orchestrator の実経路を通し、素通り側 4 形（Critical セクション実所見・全大文字テンプレート・未閉フェンスの後ろの実所見・語彙違いの集計行）と誤ブロック側 3 形（Important のみ・フェンス引用・「- なし」箇条書き）+ 本文到達のセンチネル検査で固定する。旧判定式に対して誤ブロック側 2 ケース、構造化の初版に対して素通り側 3 + 誤ブロック側 1 ケースが赤化することを、それぞれ実測した

- `tests/ace-scripts-typecheck/verify.sh` に残っていた、mcp 側の型検査ゲートで先に解消済みの同型弱点 3 つを直した。(1) 抑制ディレクティブ走査の `find -exec grep ... + || true` が「該当なし (rc=1)」と「grep 自体の異常 (rc>=2)」を同一視し、走査できないファイルが黙って合格になっていた — 検査対象集合をファイル単位で回して rc を三分し、走査失敗は名指しの診断付き fail-closed で止める形へ置き換えた。(2) パス解決が論理パス（pwd）だった — 物理パス（pwd -P）へ統一した。なお本ゲートは tsconfig を絶対パスで渡すため、mcp 側で実測された「symlink 配下のチェックアウトで対象集合が空になる red」は本ゲートでは実測で再現しなかった（論理 prefix と論理 listFiles が同源で一致する）が、防御を mcp 側と同型に揃え、symlink 経由起動の green を selftest に常設して固定した。(3) 拡張子の走査が `*.ts` のみで、`foo.mts` は find にも include の glob にも現れず**両側で不可視のまま照合が一致**していた — find を .ts / .mts / .cts / .tsx の列挙に、tsconfig の include をディレクトリ指定に替えた。selftest には方向 1 と方向 3 の退化検出ケース（型エラー入り .mts / .cts / .tsx の検出・正当な追加の件数計上・読めないファイルでの走査失敗）を常設し、修正前の実装に対して赤化することを実測した。方向 2 は上記のとおり本ゲートでは red を再現できないため、symlink 経由起動が green のままであることの固定（互換カナリア）+ pwd -P 使用の静的検査に留めている — 検出できない性質を検出済みとは主張しない

- `tests/mcp-vitest/verify.sh` / `tests/mcp-dist-gate/verify.sh` の read-only 事後条件（dist/ の前後内容ハッシュ比較）が、ハッシュ処理の失敗をすべて `|| true` で飲み込んでいたのを fail-closed にした。従来の実装は shasum（POSIX 標準ではない。Alpine 等は sha256sum のみ）不在の環境で before / after とも空文字になり、**比較は必ず一致 → 事後条件を測っていないのに pass** という空検査へ静かに退化していた。xargs 経由のため空白を含むファイル名では分割も起きる。ハッシュを cksum（POSIX）+ `find -exec ... +` へ替えて可搬性と空白パス安全性を確保し、取得失敗は前後どちらの時点でも、空結果は基準線の時点で、名指しの診断付き非 0 で止める（実行後の空は、この時点で非空が保証済みの基準線との不一致として検出される）— mcp-typecheck suite の tree_state と同じ方針に 3 suite が揃い、両ファイルのコメントに相互参照を残して片側だけ直る drift を防ぐ。pipefail は関数のサブシェル内で自己宣言し、呼び出し文脈のシェルオプションに依存させない。状態はエントリ名の全一覧（種別を問わず、symlink やディレクトリの増減を検出する）+ 通常ファイルの内容ハッシュの 2 部構成とし、検出対象が suite 自身の偶発的書き込み（非敵対モデル）であること、ファイルモードの変更と symlink の張り替え先が対象外であることをコメントに明記した。あわせて vitest 成功サマリー行の抽出 grep を rc 三分（該当なし rc=1 のみ許容、rc>=2 は「一致なし」と読まず停止）に揃えた。実測: ハッシュコマンドを失敗させると両 suite が名指しで赤、dist/ を欠落させると走査不能が非 0 で止まり、空白入りファイル名は状態に正しく乗って比較が成立する

- `tests/adapter-model-args/verify.sh` が、実行環境に export された `MULTI_AGENT_MODEL_*` / `MULTI_AGENT_CODEX_PROFILE` に汚染されて恒常赤になるのを直した。これらはアダプタの正規の設定つまみなので、設定済みの環境で走らせること自体は正しい使い方だが、suite の「既定（env 未設定）」ケースは変数が**未設定であること**を暗黙の前提にアダプタを起動しており、前提が崩れるとアダプタが仕様どおりモデルフラグを渡しているのに red になっていた（実装の回帰ではなくテスト側の分離不足）。恒常赤はランナーのサマリーを常に `failed=1` にし、「1 件だけ赤いのはいつものやつ」という読み方を定着させて本物の回帰を同じ行に紛れさせる。修正はアダプタ起動時に `env -u` で対象変数を明示的に取り除く形 — 前提を仮定するのではなく作る。ケース固有の env 上書きは `env` が `-u` の除去を先に、`NAME=VALUE` の代入を後に適用するためそのまま効く。取り除く一覧は `scripts/adapters/*.sh` の実装から `MULTI_AGENT_[A-Z0-9_]+` の動的抽出で導出し、アダプタや設定つまみが増えたときにリストが黙って漏れないようにした（この保証はアダプタが変数名をリテラルで書いている限りにおいて成立する。コメント中の例示名も拾うが、未設定変数への `-u` は無害なので過剰包含で安全側に倒す）。動的抽出が生む新しい沈黙経路は 2 つあり、両方を塞いだ — **全滅**（抽出の空振り）は既知の変数名 1 つをセンチネルにした存在検査で、**部分欠落**（アダプタファイルの一部だけ読めず、grep が残りを部分出力して非 0 で終わる形。パイプやプロセス置換に直結すると失敗が `set -e` に捕まらない）は grep の終了コードを確定させてから結果を使う形で、いずれも fail-closed に倒す。あわせて、`env` の起動自体が失敗すると argv 記録が空になり「フラグを渡さない」系の検査が**真空 PASS**する穴を、既定ケースへの起動成立検査（`expect_launched`）で塞いだ — 空 argv が正であるケース（プロファイル不在なら CLI を起動しない）があるため一律には掛けない。分離機構そのものの退行（`env -u` の適用がヘルパーから落ちる形）は、ホスト汚染を意図的に再現して除去を固定する自己検証ケースで検出する。`GROK_HOME` も同じクラスの実行環境つまみ（未設定だと grok アダプタがホームディレクトリ配下の実イベントログへ fallback する）なので、常にスクラッチへ向けるようにした。分離の追加で検出力を落としていないことは、アダプタを「env 未設定でもモデルフラグを渡す」実装へ意図的に退行させて suite が赤くなることを実測して確認した
- `tests/multi-agent-timeout/verify.sh` が、実行環境に export された `MULTI_AGENT_CODEX_PROFILE` に汚染されて恒常赤になるのを直した。codex アダプタはプロファイル指定時に設定ファイルの実在を fail-closed で要求する仕様で、suite は HOME / CODEX_HOME を差し替えないため実在検査がホストの実設定に向かう。プロファイル設定が解決できない環境ではこの env を取り除かずに orchestrator / アダプタを起動すると timeout / crash / 空出力の各シナリオが「プロファイル不在エラー」にすり替わって前提が崩れ、シナリオ横断で 19 アサーションが赤くなる（解決できる環境では赤くならないが、stub の記録する argv にプロファイルフラグが混入して被検体の挙動が実行環境依存になる。いずれも実装の回帰ではなくテスト側の分離不足で、`tests/adapter-model-args/verify.sh` で先に塞いだ穴と同型）。修正にあたり、同 suite に初出の分離機構（実装からの `MULTI_AGENT_[A-Z0-9_]+` 動的抽出・grep 部分失敗の fail-closed・センチネルによる空振り検査）を `tests/lib/adapter-env-isolation.sh` へ共通化し、両 suite が同じ実装を source する形にした — 分離の設計は subtle な fail-closed 判断を複数含むため、suite ごとの複製は片側だけ直る形の drift を生む。共通化の際、抽出後の整形は builtin のみへ置き換えた（一時ファイル・heredoc・パイプ整形を使わない。bash 3.2 以前は heredoc が一時ファイルを要求するため、read-only 環境で suite の skip 判定に到達する前に分離処理が落ちるし、リダイレクト内のコマンド置換の失敗 rc は `set -e` / `pipefail` のどちらにも伝播しない）。起動側も `run_isolated` ヘルパーに集約し、各起動点で `env -u` 列を手書き展開する形をやめた。multi-agent-timeout 側の抽出対象はアダプタ実装に加えて orchestrator 本体も含める — orchestrator 自身も設定つまみ（config パスやレビュー担当 CLI の指定）を env から読むため、アダプタだけ抽出すると orchestrator の挙動が汚染されたまま残る。センチネルは orchestrator 専用変数とアダプタ変数の 2 本を渡す — 複数ソースを混ぜて抽出する場合、片方のソースだけ指定から落ちても他方由来の単一センチネルでは検出できない。分離が将来のリファクタで落ちる退行は手動検証ではなく suite 内の自己検証ケースで固定した — ホスト汚染を意図的に再現（存在しないプロファイル名を前置）して正常完了ケースが影響を受けないことを常時検査するため、ラップが 1 箇所落ちるとクリーンな環境でも赤くなる。分離の追加で検出力を落としていないことは、分離を意図的に無効化して汚染環境で suite が赤へ戻ること、および抽出パターンを破壊するとセンチネル検査が測定前に fail-closed で停止することを実測して確認した。なお分離対象は `MULTI_AGENT_*` プレフィックスのみで、同クラスの別プレフィックス（タイムアウト系の Test seam 等）は対象外として残っている

## [0.27.0] - 2026-08-10

### 追加

- `scripts/check-closing-keywords.sh` を追加した。post-merge 検証（staging 実機確認・外部 ops など）が受け入れ条件に残る Issue を `Refs #N` で open のまま維持する運用で、squash commit の**メッセージ**に含まれる closing keyword が Issue を閉じてしまう経路を検査する。GitHub の closing keyword は PR 本文だけでなく squash メッセージも走査するため、`fix: #N …` という Conventional Commits の自然な件名がそのまま `fix #N` として解釈される。しかも `gh pr view --json closingIssuesReferences` が見るのは **PR 本文だけ**で、コミットメッセージは見ない — コミット件名に `fix: #N` があっても空配列を返し、それでもマージで Issue は閉じる（同梱の消費プロジェクトで実測）。**検出系が「この PR は Issue を閉じません」と報告しながら閉じる**のが、マージ時点の注意喚起では止まらない理由である。検出は **closing keyword と Issue 参照が隣接している場合のみ**とした（`chore: 検査を追加する。fixes は 9 語ある（#N 参照）` のように keyword と番号が同居しているだけの件名は抵触ではない）。「どこかに keyword、どこかに番号」で判定すると、ほぼ全ての PR で発火してゲートが無視されるようになる。語中一致（`hotfix:` の `fix`）・番号の前方一致（短い番号が長い番号の先頭に一致する形）・別リポジトリを修飾した同番号参照はいずれも抵触にしない。Issue の指定は**参照された形のまま**受け取り、一致対象は「同じ Issue を指す表記すべて」になる — 完全修飾形で渡しても、それがその PR 自身のリポジトリを指すなら裸の `#N` も一致対象に含める（裸の `#N` も同じ Issue を閉じるため、修飾を必須にすると見逃す）。他リポジトリを指す完全修飾形のときだけ修飾を必須にする（その PR のリポジトリでの裸の `#N` は別の Issue なので抵触ではない）。大文字小文字の吸収は `LC_ALL=C awk` の `tolower()` で行う（macOS 標準の bash 3.2 には `${var,,}` が無く、ロケール依存も避けたいため）。終了コードは 0=抵触なし / 1=抵触あり / 2=検査が成立しない。**検査が成立していない状態を緑にしない**ことを設計の中心に置き、検査対象テキストが空・空白のみ・全行の payload が空（上流で切り詰められた形）・同じ Issue を「閉じる」と「閉じない」の両方に指定・`--repo` が空文字、はいずれも 2 で止める。とくに `--repo` の空文字は、通すと `owner/repo#N` 形式の検査が**無言で**対象外になり、成功マーカーまで出る（守りたい形がそのまま緑になる）。実際に検査した行数は `INSPECTED` 行として stdout に返し、呼び出し側が「検査対象が渡っていない」と「検査して抵触が無い」を区別できるようにした。既知の限界として `GH-N` 形式と Issue の完全 URL は検出しない旨をヘッダに明記している
- `tests/closing-keyword-guard/verify.sh` を追加した。上の検査の振る舞い（抵触あり / 抵触なし / 従来どおりの `Closes` 運用の 3 系統と、語中一致・番号の前方一致・完全修飾参照の両方向・大文字揺れ・複数 Issue の同時指定・fail-closed の分水嶺）を固定し、併せて `skills/close-issue/SKILL.md` と `docs-template/05-operations/deployment/git-workflow.md` 側の規約が検査ロジックから drift していないことを見る。検出語 9 語は `--list-keywords` の出力と文書の列挙を突き合わせて照合し、走査した語数も期待値と比較する（列挙が縮んだときに「全 pass」へ退化しないため）。2 つの文書が同じ検査面（コミットの件名と本文の両方）を記述していることも照合する — 一方が「同じ検査を直接呼べる」と書いている以上、片方だけ本文を落とすと同じ PR で結果が割れる。here-string は使わない（bash 3.2 が一時ファイルを作るため read-only 環境で suite 自体が成立しなくなる）
- `tests/mcp-typecheck/verify.sh` を追加した。同梱 MCP サーバー（`mcp/`）の TypeScript を `tsc --noEmit`（strict）で検査してテストランナーへ配線する。mcp の package.json が持つ `typecheck` スクリプトはこれまでどの suite からも呼ばれておらず、型エラーはランナーからは検出できなかった。vitest は esbuild による transpile のみで型を見ず、配布物 `dist/index.js` を作るビルドも esbuild なので、**型を見る経路が手動実行しか無い**状態だった（同梱 ACE スクリプトについて先に塞いだ穴と同型で、対象ツリーが違うだけ）。検査対象には `tests/**/*.ts` も含める — 着手時点では `src` / `tests` ともエラー 0 件で、いま配線すればコストはゲートの追加だけで済む。実行するコマンドは `package.json` の `typecheck` スクリプトから読み出す（フラグを複製するとスクリプト側の変更に追従できず、ゲートが別物を検査するようになる）。ただし借り方は**許可形との完全一致**で、一致したときだけ `node_modules/.bin/tsc` を argv 配列で直接起動する（シェルを経由しない）。部分一致では閉じないことを実測で確認している — `tsc --noEmit false --project tsconfig.json` は「`--noEmit` を含む」判定を通り、CLI 側の明示 `false` が tsconfig の `noEmit: true` を上書きして、**ゲートが緑を返しながら `src/` と `tests/` の隣に `.js` を書き出した**（`--noCheck` / `--listFilesOnly` も「型検査をせず exit 0」を作れる）。exit 0 は「検査したファイルにエラーが無い」しか意味しないため、`--listFiles` の出力と `mcp/` ツリーの TypeScript ソース（`.ts` / `.mts` / `.cts` / `.tsx`。`node_modules` / `dist` を除く）を**名前の集合**で照合する。期待集合を include の範囲ではなくツリー全体から導出するのは、新しいディレクトリにソースが増えたときの「include に無いので静かに未検査」を照合が是認しないようにするため。拡張子を `.ts` に絞らないのも同じ理由で、`foo.mts` は `*.ts` の glob にも `find -name '*.ts'` にも現れず、両側で不可視のまま照合が一致してしまう。read-only 事後条件は `dist/` ではなく `mcp/` ツリー全体（`node_modules` を除く）の内容ハッシュで見る（`noEmit` が外れたときの出力先はソースの隣で、`dist/` を見張っても捕まらない）。ファイル内部から検査を消す `@ts-nocheck` / `@ts-ignore` も既存の型検査ゲートと同様に禁止する（これらはファイルを `--listFiles` に残したまま検査だけを無効化するので、集合照合をすり抜けて「N ファイル・エラー 0 件」という偽の証明が出る）。`node_modules` 不在（および `node` が PATH に無い環境）は既存 suite と同じ行頭 `○ skip`、install 済みなのに `tsc` が無い場合は fail-closed
- 併せて `tests/mcp-typecheck-selftest/verify.sh` を追加し、上のゲートの検出力を隔離クローンへの mutation で固定した（42 アサーション）。`src` の型エラー・`strict` 依存のエラー・テストファイル内のエラー・include からのテスト除外・include 範囲外に置かれたソース・`@ts-nocheck` / `@ts-ignore` の混入・`typecheck` スクリプトの 5 方向の破壊（型検査をしないコマンドへの差し替え・複合コマンド化・`--noEmit` の除去・`--noEmit false` による無効化・参照 tsconfig の差し替え）・スクリプト自体の削除・skip / fail-closed の分水嶺（`node_modules` 不在は行頭 `○ skip` + exit 0、install 済みで `tsc` 欠落は red）で赤化を実測し、`.ts` / `.mts` を 1 本足した正当な変更が緑のままであることも併せて固定する。健全なクローンが緑であることを control として先に確認し、**それが赤いとき、および baseline の出力契約が崩れているときは以降の mutation を測定せずに打ち切る**（巻き添えで赤くなった実行を「検出できた」と数えないため）。クローンはゲートと同じ走査条件でソースを複製し、`node_modules` は symlink で借りるだけで実物へは書き込まない

### 変更

- `skills/close-issue/SKILL.md` を、`Refs` 運用の PR も検査対象に含める形へ広げた。これまでは `closingIssuesReferences` が空なら「この PR は Issue を閉じません」と報告して終了しており、**いちばん守りたい `Refs` 運用の PR がゲートを素通りしていた**（しかもその報告自体が、本項が否定している推論である）。新しい手順 2 は 2 段階になっている。**2a** が供給源のスキャンで、PR タイトル + 全コミットの件名と本文を検査して「何が危険か」を洗い出す。**2b** が権威ある検査で、実際に `gh pr merge` へ渡す `--subject` と `--body` そのものを検査する。両方が要るのは、コミットの件名・本文は**書き換えられない**からで、2a だけを条件にするとコミット由来の抵触は改題では解消できずゲートが永久に赤のままになる。2b が権威なのは、`--subject` と `--body` を両方明示した squash メッセージが**その 2 つだけで決まり**、コミットメッセージが畳み込まれないため（実測で確認）。呼び出し手順は散文ではなく実行可能な形にした — `Refs` 参照の抽出を機械化し（目視に委ねると拾い漏れがそのまま「検査対象なしで緑」になる）、上流をパイプで直結せずいったん実体化して成否を確定させ（`jq` は部分出力してから死ぬので、直結すると途中まで検査して緑、が成立する）、取得したコミット数がブランチの実コミット数と一致することを確認し、終了コードを `case` で分岐して **0 と 1 以外はすべて停止側へ倒す**。マージ前に検証しきれない受け入れ条件のために判定「post-merge 検証待ち」を追加した — チェックボックスは付けず、Issue は open のまま残し、マージも止めない（原理的にマージ前に達成できない項目を「未達」に落とすと `Refs` 運用そのものが成立しない）。完了報告は `Closes` 運用と `Refs` 運用で別々の merge コマンドを出し、後者では 2b で検査した文字列を**そのまま**載せる。この `--subject` が PR タイトルのコピペになりやすいことが実際の再発経路だったため、コピペ対象そのものを検査済みの安全な文字列にした。あわせて、検査を追加してもマージ直後の read-back（`gh issue view <N> --json state` で実際の state を実測する）は省略しない旨を明記している
- `docs-template/05-operations/deployment/git-workflow.md` のステップ6（Pull Request 作成）に PR タイトルと Issue 参照の規約を追加した。post-merge 検証が受け入れ条件に残る Issue では、本文を `Closes #N` ではなく `Refs #N` にし、**PR タイトルにもコミットの件名・本文にも `#N` を書かない**。GitHub が squash 時に末尾へ付ける `(#PR番号)` が安全なのは、PR 番号と Issue 番号が同じ名前空間を共有していて、末尾の PR 番号がその PR 自身を指すためである。ステップ8（マージ）には `Refs` 運用の merge テンプレート（`--subject` と `--body` の**両方**を明示する）と、マージ直後の read-back・誤クローズ時の復旧手順を追加した。手作業で確認するためのスニペットは `/close-issue` の手順 2a と同じ検査面（件名と本文の両方）を流す — 片方だけ本文を落とすと、同じ PR で「同じ検査」と称する 2 つの手順の結果が割れる
- `mcp/tsconfig.json` の `include` を `["src", "tests"]`（ディレクトリ指定）にしてテストを検査対象へ加え、`outDir` をやめて `noEmit` を既定にした。ディレクトリ指定にするのは `tsc` が対応する拡張子（`.ts` / `.tsx` / `.mts` / `.cts` / `.d.ts`）を取りこぼさないため。このパッケージで `tsc` が担うのは型検査だけで、配布物 `dist/index.js` は esbuild が作る。`outDir` を残したままテストを検査対象に含めると、`--noEmit` を付けずに `tsc -p tsconfig.json` を叩いたときにコミット済みのバンドルが非バンドルの出力で上書きされる。`npm run typecheck` の範囲もこれに合わせて広がる（手元でもテストが検査される）

## [0.26.0] - 2026-08-09

### 追加

- `tests/changelog-attribution/verify.sh` を追加した。最新の日付付き版節に現れる path-like マーカー（backtick 内のリポジトリ path）が、その節の compare リンク範囲（公開タグ tree の blob 比較）で実際に追加・変更されているかを限定検査する。散文 bullet 全体の意味理解や全履歴走査はせず、マーカー強制もしない（書けば検査し、無ければ対象外）。compare リンクが無い最新節・接続不可は skip、意図的な誤帰属は fail。直し方（正しい版節へ移す / path を直す）をヘッダと失敗メッセージに書き、検出力は `tests/changelog-attribution-selftest/` のローカル fixture で固定する
- `tests/ace-scripts-typecheck/verify.sh` を追加した。`docs-template/scripts/ace/` の TypeScript を `tsc --noEmit --strict` で検査してテストランナーへ配線する。同ディレクトリの vitest は esbuild による transpile のみで**型を一切見ない**ため、型エラーはこれまでランナーからは検出できず、エディタを開いた人だけが気づく状態だった。`check-category-size.ts` の「集計へ渡す値の型を限定してあるのでゲートを外すと型検査が落ちる」という設計は、機械が確認しない場所にしか強制が無かったことになる（このリリース時点で型による強制が成立していたのは同ファイルの `BudgetExceptionTally` 側だけで、`ace-refine-report.ts` の同形 union は実行時 backstop のみだった。現在はファイル群を判別 union にまとめることで refine 側も型ゲートを持つ）。検査対象には `*.test.ts` も含める — 実測で見つかった本物のエラー 2 件はどちらもテスト側で、内容は「production の判別 union に存在しない形を fixture が組み立てて汚染入力の検証をしていた」もの、つまりテスト側の型エラーは**アサーションが空振りしている証拠**だった。tsconfig は検査対象ではなく本 suite のディレクトリへ置く — `docs-template/scripts/ace/` は ACE の subagent 自動化を使う場合にディレクトリ単位でのコピーを案内する場所なので、そこへ tsconfig を置くと、コピー先には存在しないパスを指す設定が配られ、エディタ／LSP が対象ファイルについて利用者プロジェクトの設定ではなくそちらを選ぶ。`tsc` は同梱 MCP の `node_modules` から借りるので、未 install 環境では既存 suite と同じ行頭 `○ skip`、install 済みなのに `tsc` が無い場合は fail-closed。exit 0 は「検査したファイルにエラーが無い」しか意味しないため、`--listFiles` の出力と実ディレクトリの `*.ts` を**名前の集合**で照合し、include の glob が静かに一部を取りこぼした状態も赤にする（件数一致では「1 本増えて 1 本落ちた」を見逃す）。ファイル内部から検査を消す `@ts-nocheck` / `@ts-ignore` も禁止する — これらはファイルを `--listFiles` に残したまま検査だけを無効化するので、集合照合をすり抜けて「N ファイル・エラー 0 件」という偽の証明が出る。`@ts-expect-error` は対象外（抑制すべきエラーが実在しないとそれ自体が赤くなるため自己監視が効く）。検査に使う lib は実行系（node）に合わせて `ES2022` に絞り、`isolatedModules` / `verbatimModuleSyntax` で 1 ファイル単位の変換系との差もモデル化する
- 併せて `tests/ace-scripts-typecheck-selftest/verify.sh` を追加し、上のゲートの検出力を隔離クローンへの mutation で固定した。型ガードの除去・`strict` 依存のエラー・テストファイル内のエラー・include の縮小・型定義マッピングの破壊・`@ts-nocheck` の混入の 6 方向で赤化を実測し、`*.ts` を 1 本足した正当な変更が緑のままであることも併せて固定する（対象集合の照合が固定リストへ退化していないことの逆向きの証明）。健全なクローンが緑であることを control として先に確認し、**それが赤いときは以降の mutation を測定せずに打ち切る** — 巻き添えのエラーで赤くなった実行を「検出できた」と数えると、失敗時のレポートが測っていない検出力を主張することになるため。クローンは検査対象ゲートと同じ走査条件（`node_modules` を除いた再帰）で `*.ts` を複製し、`node_modules` 自体は symlink で借りるだけで実物へは書き込まない

### 変更

- `docs-template/08-knowledge/playbook/` に同梱していた ACE エントリ 131 件（3187 行）を削除し、コンパクト正準フォーマットの見本 3 件（`ACE-000-1`〜`ACE-000-3`）へ置き換えた。同梱していたのは別プロジェクトで蓄積された知見で、`/ace-setup` はこれらを配置しないため**正規の導入経路では 1 件も届かない**状態だった。全 10 カテゴリが行数バジェットの既定（1 エントリ 15 行）を超過しており（実測 18.0〜25.5 行/件）、「同梱サンプルが自分の既定を満たしていない」状態でもあった。見本は正準形（12 行）で書き、使い始める前に削除する旨を索引セクションに明記している。なお既定値 15 行は据え置く — 正準形が揃っているカテゴリは実測 12.8〜13.5 行/件で上限に収まっており、閾値ではなく形式の問題だった
- 併せて `docs-template/08-knowledge/legacy-format-allowlist.txt` を削除した。旧テーブル形式のエントリが 0 件になったため、`check-entry-format` の「allowlist 不在なら strict」が正しい既定になる。回帰テストの不変条件も反転させた（旧: 同梱シードが allowlist で網羅されていること → 新: 同梱シードに旧形式が 1 件も無く allowlist も同梱しないこと）

### 修正

- ACE のエントリ見出し（`### ACE-…:`）を認識する正規表現が `docs-template/scripts/ace/` の 4 スクリプトへ独立定義され、2 系統へ分裂していたのを `check-category-size.ts` の単一源へ統合した。狭い側は 3 段以上の ID（`ACE-1-2-3`）・英字を含む ID（`ACE-438-1a`）・`:` の直後にスペースが無い見出しを取りこぼすため、件数ゲートは数えるのに refine の圧縮候補は空という不整合が起こりうる。ID 参照の走査パターンも同じ源から組む（見出しだけを広げると、エントリとして数えられるのに参照が 1 件も見えず誤って stale 判定され、アーカイブ候補として提案される）。ID 文法は末尾が `-` の形を許さない — 参照走査の単語境界は末尾の `-` の後で成立せず手前まで後退するため、許すと見出しは認識されるのにその ID の参照を永久に取り出せなくなる。範囲を書くときは `ACE-318-1〜3` のように非単語文字で区切る（`ACE-318-1-2` は 3 段 ID 1 件として一致する）。タイトルの無い見出し（`### ACE-…:`）は従来一部のスクリプトだけが取りこぼしていたので認識する側へ揃え、空タイトルは警告で表面化させる。同一 fixture を 4 スクリプトへ通す結合テストで固定した
- ACE の `check-category-size.ts` で、エントリ見出しとして認識されないブロックが直前のエントリへ吸収されても検出できず、件数が過少になったまま（そのカテゴリの唯一のエントリなら集計から消えたまま）正常終了していたのを、1 エントリブロック内に Category 行が 2 本以上あるときは usage error で止めるようにした。ID を打ち間違えた見出し（`### ACE-abc-1:` のように正準形を外れた形）は分割の境界にならず直前のセグメントへ吸収されるため、追記者は自分のエントリが集計から消えたことに気づけない。エラーは吸収の可能性・検出した Category 値・認識されなかった見出し候補を名指しし、Category 行の重複という別原因も併せて促す。この検査は `sync-playbook-frontmatter` の件数カウンタにも同じく効く
- 併せて、本文が例示する追記テンプレート（コードフェンス内の `| Category | … |`）を HTML コメントと同様に行数を保ったまま空白化するようにした。値の抽出も本数の計数も同じ空白化後のテキストで行う。従来はフェンス内の例示が走査対象に入っており、実 Category 行より前に例示があるブロックでは**例示の値が静かにカテゴリとして採用**されていた（実 Category 行が無いブロックも例示の値で 1 件計上されていた。いずれも今回から解析エラーになる）。フェンスのインデントは制限しない — CommonMark の「3 まで」に合わせるとリスト項目内のフェンスを取りこぼし、正常なエントリが吸収エラーになる
- 上記に伴い、**閉じていないコードフェンス**を含むエントリブロックも usage error で止めるようにした。閉じないフェンスは以降を末尾まで走査対象から外すため、そこにあるエントリが件数からも Category 集計からも静かに消え、吸収の検出そのものが無効になる（偽陽性ガードが検出器の証拠を消す形になる）。CRLF 改行のファイルでは終端フェンスの判定が `\r` で崩れて全フェンスが閉じない扱いになっていたのも直した（`docs-template` は Windows チェックアウトを含む他プロジェクトへ配布されるため LF は前提にできない）
- ACE の `check-category-size.ts` で、行数バジェットの例外宣言（`<!-- ace-line-budget-exception: 理由 -->`）をファイル全体の**文字列一致**で数えていたため、導出上限が意図せず緩んでいたのを直した。エントリの外（PLAYBOOK の §運用ルールがマーカーの書式を説明している箇所など）でも、HTML コメントですらない散文中の言及でも加算され、同じエントリで理由を書き分けて複数宣言すればその数だけ多重加算されていた。緩む方向の誤りなので、症状は「密度警告が出ない」という形でしか現れず、正常な状態と区別できない。今回から、例外として数えるのは**エントリブロックの内側にある閉じた HTML コメント**だけで、**1 ブロックにつき最大 1 件**とする（`ace-refine-report.ts` が 1 エントリの上限を 2 倍にする条件とそろえた。ブロック範囲も anchor 行〜終端 `---`・`##` 見出しで打ち切り、で一致させてある。代表レイアウトの結合テストで両者が同じ件数を出すことを固定した）。同梱の docs-template の PLAYBOOK.md は運用ルールでこの書式を説明しているため、単一ファイル構成のまま使うと既定で上限が伸びた状態になっていた。採用しなかったマーカーがある場合は `例外マーカー N 件中 M 件を宣言として採用` を出力する（宣言を書いたのに効いていないことを、出力から区別できるようにするため。終了コードは変えない）
- ACE の例外宣言判定で、本文が**コードとして例示している**マーカー（対になったインラインコードスパンの中、閉じたコードフェンスの中）まで宣言 1 件として数えていたのを直した。判定が markdown を解さない素のテキスト一致だったため、運用ルールの書式をエントリ本文で説明しただけでそのエントリの行数バジェットが黙って 2 倍になる。同梱の PLAYBOOK.md §運用ルールが実際にコードスパンでこの書式を書いており、ACE エントリが運用ルールを引用した時点で踏む経路だった。`check-category-size.ts` と `ace-refine-report.ts` の**両方**が同じ関数を通す（片方だけに適用すると、そのエントリの上限が一方では 15 行低いのに他方は 2 倍まで許すことになり、「密度警告は出るのに圧縮候補は空」というノイズが戻る）。コードスパンの対応付けは CommonMark と同じく「同じ長さのバックティック列どうし」で行う（正規表現の後方参照では列の途中で切れないことを保証できず、3 連と 2 連が同じ行にあると片方の一部どうしを組にして間の正当な宣言を落とす）。フェンス・コードスパンの**範囲の検出は HTML コメントを空白化したコピー**に対して行い、空白化は原文へ当てる（原文で検出すると、コメント内のテンプレート説明に置いたフェンス開始行が本文の実フェンスと対になり、間にある正当な宣言をまとめて落とす）。併せて、最初のエントリより前（ヘッダ領域）の閉じていないフェンスも usage error で止めるようにした — 従来の検査は最初のエントリ見出しより後のブロックにしか効かず、ヘッダ側の打ち間違いは素通りしていた。対を判定できない記述（閉じていないフェンス以降・長さの合う相手が無いバックティック列・複数行にまたがるコードスパン・4 スペースのインデントコードブロック）は空白化せず従来どおり数える — ここで空白化に倒すと正当な宣言が消えて偽の密度警告になるため、意図的に緩い側へ倒している
- 併せて、複数ファイルの集計を合算する `mergeAnalyses` が、壊れた集計値（`undefined` / `NaN`）を黙って読み飛ばしていたのを usage error で止めるようにした。読み飛ばすと総エントリ数だけが大きいままカテゴリ件数が過少になり、件数ゲートを静かにすり抜ける。「非数値を `NaN` にしない」という元の意図は比較の常時 false を避けるものだったが、読み飛ばしも同じく超過を見逃す側で、コード上の宣言（silent にすり抜けさせない）と逆向きだった。判定は有限性ではなく**非負の安全整数**で行い（負数・小数は `131 + (-2) = 129` のように閾値を静かに回避できる）、さらに**カテゴリ別件数の合計が総エントリ数と一致すること**を backstop に置く。合計の照合は、値の検査では届かない「キーごと脱落した」形（走査に現れないので値の判定に到達しない）を拾う
- ACE の `ace-refine-report.ts` が、閉じていないコードフェンスを含む PLAYBOOK を黙って測っていたのを fail-loud で止めるようにした。`check-category-size.ts` は同じ入力を usage error で拒否する一方、refine 側はコード領域の空白化が fail-open（閉じないフェンス以降は空白化しない）である事実を握りつぶしてレポートを出しており、「一方が処理を拒否したファイルについて、もう一方だけが誤った上限で候補を出す」非対称になっていた。行数バジェット例外の判定は**両方向**に壊れる — フェンス内で例示しただけのマーカーが宣言として残り、そのエントリの上限が黙って 2 倍になる場合と、閉じ忘れの後ろで最初に現れる記号だけのフェンス行（多くは後続コードブロックの閉じ行）が終端として消費され、間にある正当な宣言がまとめて落ちる場合の両方が実測で再現する。今回から、未閉フェンスを検出したファイルを名指しして実行時エラー（終了コード 1）で中断し、**候補一覧を 1 行も出さない**。判定はファイル内容だけで決まるので、ゲートは git log 取得より前に置いた（git が無い環境で git のエラーが先に出て本当の原因が隠れないように）。なお両スクリプトは走査単位が異なるため（片方はエントリセグメント単位、もう片方はファイル全体）、セグメント境界をまたいで別のフェンス行と対になる閉じ忘れについては当時非対称が残っていた（同じ Unreleased の後続項目で、判定を合成走査へ揃えて解消した）。標準エラーへの警告だけにしないのは、`/ace-refine` がレポートをそのまま承認ゲートへ積むため、標準出力に「超過 0 件」の正常形が並んだ時点で警告が読み飛ばされうるため。既存の「行数計測で見失ったエントリ」クロスチェックは見出しごと失った場合しか拾わず、例外フラグだけが落ちたケースは捕まえていなかった。`/ace-refine` スキルにも、非ゼロ終了で止まったら承認ゲートへ進まないこと・候補 0 件の正常レポートとレポートが出ていない状態を混同しないことを明記した
- ACE の `check-category-size.ts` が、行数バジェット例外の件数を数える `countBudgetExceptions` で「閉じていないコードフェンスを見た」という診断を捨てていたのを、結果に載せて返すようにした。同じファイルが 2 箇所で「この診断は呼び出し側が必ず消費すること」と契約を書いていながら、同一ファイル内で唯一の呼び出し元でありながらその契約を守っていなかった。未閉フェンスがあると件数は**両方向**へ壊れる — フェンス内で例示しただけのマーカーが宣言として残って上限が緩む側と、閉じ忘れの後ろで最初に現れる記号だけのフェンス行が終端として消費され、**閉じ忘れより手前**にある正当な宣言がまとめて空白化されて偽の密度警告になる側の両方が実測で再現する（汚染は「未閉フェンス以降」に閉じない）。空白化の方針（判定できないものは空白化しない）は従来どおりで、件数の値も変えていない（厳しい側へ倒すと `ace-refine-report.ts` の判定と食い違うため）。変えたのは「その値が信用できないことを呼び出し側が知れる」点で、CLI は診断が立ったファイルとフェンス開始行を `path:line` 形式で名指しして usage error で止める（位置まで出すのは、この診断が発火する典型形ではユーザーの目に本文のフェンスが正しく対になって見えるため）。診断を例外送出ではなく戻り値に載せたのは、この CLI が終了コードを戻り値で表現しており、送出すると未捕捉のスタックトレースとして表に出るため。さらに戻り型を「未閉フェンスを見ていない」ことがリテラル型で分かる形にし、集計へ渡す側をその型に限定したので、ゲートを外すと**型検査が通らなくなる**（正しさがガードの位置合わせではなく型で保たれる）
- 上記のゲートは、当時この形を止める唯一の検査だった（同じ Unreleased の後続項目で分割規則を揃えたため、現在は手前の解析チェックが同じ入力を先に拒否する）。エントリ見出しのタイトルが 3 連バックティックで始まる場合（``### ACE-1-1: ```markdown の説明``）、セグメント分割が見出しの接頭辞だけを取り除くため、**セグメント単位の走査とファイル全体走査が別の行集合を見る**。エントリ内の記号だけのフェンス行の本数のパリティで、どちらが未閉と判定するかが入れ替わる。従来はこの形で解析チェックが正常終了し、フェンス内の例示マーカーが宣言 1 件として採用されて導出上限が伸びていた（同じ入力を `ace-refine-report.ts` は実行時エラーで拒否するため、「一方が拒否したファイルをもう一方だけが誤った上限で通す」非対称が、前回直した向きとは逆向きにも存在していた）。なお同じ原因で、実フェンスが 1 本も無いのに未閉と誤判定される偽陽性も起きていた（後続項目で解消）
- ACE の 2 つの CLI で、閉じていないコードフェンスの検出単位が食い違っていたのを単一の合成走査へ揃えた。`check-category-size.ts` はエントリブロック単位（境界で状態がリセットされる）、`ace-refine-report.ts` はファイル全体を通しで走査していたため、**セグメント境界をまたいで対になる閉じ忘れ**（索引のヘッダ領域で開いたフェンスが、エントリ本文の裸の ``` と対になる形）は check が停止するのに refine は「閉じている」と判定して素通ししていた。素通しした refine はそのまま測るので、そのエントリの本物の例外宣言が黙って無効になり、上限が 2 倍ではなく等倍で判定されて**偽の圧縮候補**が出る。今回から両者とも「ファイル全体走査 OR セグメント単位走査」を通し、**未閉フェンスを理由とする拒否について**入力集合が一致する（件数チェック側は Category 行の不備など他の理由でも拒否するため、拒否集合そのものはそちらが広い）。停止時はどちらもフェンス開始行を名指しする（レポート側は `path:line` 形式、件数チェック側はメッセージ内の「N 行目」）
- 併せて、エントリ見出しのタイトルが 3 連バックティックで始まる場合（見出しの `:` の直後にコードフェンス記号が来る形）に、**実際にはフェンスが 1 本も無いファイルが「閉じていないコードフェンス」で停止していた**偽陽性を直した。原因は分割で、見出し行のうち `### ACE-1-1:` の接頭辞だけが取り除かれ、残ったタイトルがブロックの 1 行目としてフェンス開始行に見えていた。同じ物理行をファイル全体走査は `###` 始まりとして見るため、2 つの走査が同じファイルについて**別の行集合**を見ている状態でもあった。分割を「見出し行をブロックに残す」単一の関数へ寄せたので、どちらの走査でも `###` 始まりの行はフェンスにならず、この class（偽陽性と、ブロック内のフェンス行の本数によって 2 つの走査の判定が入れ替わる形）が丸ごと消える。見出しにインラインコードを書くのは日常的な記法なので、影響は限定的だが誰でも踏みうるものだった。フェンス断片を 5 箇所へ差し込む総当たり（7776 通り）で、合成判定が立つ入力は解析チェックも必ず拒否すること・2 つの CLI の診断が全ケースで一致することを回帰テストに固定している
- ACE の `ace-refine-report.test.ts` で、未閉フェンスに汚染された測定値を渡したときの拒否を検証するテストが、**production の型に存在しない形**（「未閉フェンスを見た」を表すのに行番号を持たない値）を fixture として組み立てていたのを直した。判別 union の片側だけを満たす値なので実行経路では作れず、その分アサーションが実在しない入力に対する空振りになっていた。fixture は行番号を渡した呼び出しだけが汚染側になる形に変え、行番号なしで汚染側を組み立てられないようにしてある（拒否メッセージはファイル名だけを載せるため、期待値そのものは変わらない）。同時に追加した型検査ゲートが、この class を今後は機械的に検出する
- `setup-multi-agent.sh` の Linux 向け yq 導入が distro パッケージ（`apt` / `yum` 等）に依存していたのをやめ、Homebrew が無い環境では [mikefarah/yq](https://github.com/mikefarah/yq) の GitHub release から Mike Farah yq v4 の公式バイナリを明示取得するようにした。Ubuntu 等のパッケージ `yq` は別実装であることがあり、導入成功表示のまま capability gate や `yq -r` 呼び出しと非互換になる問題を防ぐ。導入前後で `--version`（名称・major）と本ツールが使う式の capability probe を fail-loud に検証し、PATH 上の別実装や v3 を利用可能と誤認しない。配置先は常に PATH 先頭へ置き、bash の command hash も消す。Homebrew がある場合の `brew install yq` 経路は維持する。回帰テスト suite を追加した

## [0.25.0] - 2026-08-07

### 追加

- 既存の孤児 Claude Code トランスクリプトを回収する `/sweep-orphan-transcripts` スキルと `scripts/sweep-orphan-transcripts.sh` を追加した。`/merge-cleanup` の Step 5.5 は「その実行で削除した worktree の分」だけを対象にするため、過去に溜まった孤児は減らない。本ツールは `<config>/projects/` を走査し、jsonl の `cwd` がすべて現存しないディレクトリだけを候補にする（cwd が無い・1 つでも現存する・走査エラーは触らない）。既定は dry-run で、`--apply` を明示したときだけ tar.gz アーカイブ後に元を削除する。孤児と判定したディレクトリ全体（配下の `subagents/` を含む）を回収し、稼働中プロジェクト内の `subagents/` だけを年齢で消すことはしない（所有証拠が切れるため）。回帰テスト suite を追加した

### 修正

- ACE の `check-category-size.ts` で、Category 表の値が空（`| Category |  |`）のエントリを空文字キーとして静かに集計していたのを、Category 行が無い場合と同様に usage error で止めるようにした。空キー集計は実在カテゴリの件数を過少にし、閾値超過メッセージも読めなくなる
- 同スクリプト群の「直接実行時だけ main を走らせる」判定を、`process.argv[1]` の部分一致（`.includes(".test.")` 除外など）から、モジュール URL と実行パスの完全一致へ揃えた。上位ディレクトリ名に `.test.` が含まれるだけで CLI が何もせず成功する silent no-op（閾値ゲートの黙った無効化）を防ぐ。対象: `check-category-size` / `check-entry-format` / `check-archive-links` / `ace-refine-report` / `ace-reuse-report`（`sync-playbook-frontmatter` は既に同契約）
- `parsePositiveIntEnv` が `Number.MAX_SAFE_INTEGER` を超える巨大整数を閾値として受け入れていたのを、無効値として既定値へフォールバックするようにした（精度喪失でチェックが実質無効になるため）
- MCP サーバーの推移依存を更新し、既知の脆弱性（hono CORS ReDoS、ip-address SSRF/分類誤判定、fast-uri host confusion）を解消した。`npm audit` は 0 件

## [0.24.1] - 2026-08-07

### 追加

- 推奨ラベル構成を冪等に整備する `/setup-github-labels` スキルと、その実体である配布スクリプト `docs-template/scripts/setup-github-labels.sh` を追加した。GitHub 初期設定ガイド（github-setup）は従来から `./scripts/setup-github-labels.sh` の実行を案内していたが、スクリプトの実体はどこにも配布されておらず、参照だけが存在していた。スクリプトは不足しているカスタムラベル（major / minor / patch / hotfix / urgent）だけを作成し、既存ラベルの色・説明には一切触れない（`gh label create --force` を使わない — `--force` は既存ラベルの上書きを兼ね、利用プロジェクトが意図的に変えた色や説明を再実行が黙って戻してしまう）。ラベル一覧の照会を信用できない場合（取得失敗・空の一覧・取得上限到達）は 1 件も作成せず非 0 で終了する。「存在しない」と誤断定したまま作成に進むと、実在するラベルへの作成失敗や重複整備が起きるため。既存判定の照合は GitHub のラベル名一意制約に合わせて大文字小文字を区別しない（`Major` が既存のリポジトリで `major` を作りにいくと already exists で毎回失敗し、冪等が破れる）。未知の引数も黙って無視せず拒否する（`--dry-run` のような存在しないオプションを黙殺すると「dry-run したつもりの本番書き込み」になる）。起票側の verify-then-skip（存在するラベルだけ付ける・作らない）とは責務を分け、リポジトリ設定を変える操作をセットアップ時に集約した
- `/create-issue` の完了報告に、省略理由が「不在」のラベルがあるとき `/setup-github-labels` で整備できる旨の案内を加えた。「照会失敗」のときは案内しない。実在を確認できていないのに整備を促すと、重複ラベルを生やす側へ倒れるため
- ラベル定義の正本はスクリプトの `LABEL_DEFS` ブロックとし、github-setup ガイドの推奨ラベル表・手動セットアップ例との一致を検査する suite を追加した（suite 数 30 → 31）。あわせて stub の `gh` の下でスクリプトを実行し、不足分だけが作成されること・既存ラベルへ一切触れないこと・照会を信用できないときに 1 件も作成せず停止することを実測する
- `/create-issue` が種別ラベルと優先度ラベルを付与した状態で Issue を起票するようになった。ラベル名は消費プロジェクトごとに異なるうえ、**存在しないラベル名を渡すと `gh issue create` 自体が失敗する**ため、名前を直書きで固定できない。そこで `gh label list` で実在を確認し、存在するものだけを付ける（verify-then-skip）。種別は起票時に確定したタスク種別から、優先度は 4 段階（critical / high / medium / low）の共通基準から決める。無ラベルの Issue は backlog 一覧で種別も優先度も読めず、「今どれを拾うべきか」を Issue を 1 件ずつ開かないと判断できなくなる
- 付けられなかったラベルは黙って落とさず、名前と理由を完了報告に残す。理由は「対象リポジトリに存在しない」と「ラベル一覧を信用できなかった」を書き分ける。照会が失敗しただけなのに「存在しない」と断定すると、運用者が実在するラベルを再作成して重複ラベルが生えるため。ラベルが付かなかったこと自体は起票の失敗として扱わず、起票は完了させる。また起票ゲートがラベル体系を勝手に増やさないよう、このスキルはラベルを作成しない
- 「信用できなかった」には、コマンドが失敗した場合だけでなく、**終了コード 0 で不完全な一覧が返る 2 経路**を含める。一覧が空（ラベルが 1 つも無いリポジトリと、絞り込みが機能しなかった場合を出力から区別できない）と、取得上限に達した場合（打ち切られた可能性があり、その先にあるラベルの不在を主張できない）。どちらも黙って通すと「存在しない」と誤断定する — 取得上限の既定値による誤判定は既知の落とし穴として文書化されていたが、上限を明示的に指定した場合の打ち切りは終了コードに現れないぶん静かだった。ラベルが実際に 0 件のリポジトリも「確認できなかった」側に倒れるが、重複ラベルを生やさない方向への意図的な倒し方である。あわせて同じ判定を `out-of-scope-issue` にも入れた
- ラベルの実在確認と `gh issue create` は**同一の bash ブロック**にまとめた。スキルの bash ブロックは呼び出しごとに別のシェルで走るため、ラベルを組み立てるブロックと起票するブロックを分けると、組み立てた引数が失われる。しかもその引数配列は `set -u` 対策として空配列を許容する形（`${arr[@]+"${arr[@]}"}`）で渡す必要があり、この形は**未定義でも空へ展開して正常終了する** — つまり「ラベル 0 個で起票が成功し、報告にはラベル名が並ぶ」という、このスキルが防ごうとしている当の食い違いが無言で起きる。ブロックは実際に付与・省略したラベルと照会状態を標準出力へ書き出し、完了報告はその出力を写す（記憶からは書かない）
- `/create-issue` に非対話モードを追加した。確認を挟まない自律フローから呼ばれた場合は、種別・優先度・参照文書を会話コンテキストから推定して確認なしで起票まで進む。対話の往復を必須にすると、自律フローからは構造的にスキップされて `gh issue create` の直接実行へ流れ、結果としてラベルも受け入れ条件の粒度チェックも一切効かない Issue が量産される — 発動しないゲートは無いゲートと同じである。推定してよいのは種別・優先度・参照文書までで、**受け入れ条件の中身は推測で埋めない**（材料が無ければ非対話モードでも止めて確認する）。推定した項目と根拠は完了報告に残す
- あわせて `/create-issue` の説明文に発動条件と起票を指示する言い回し（日本語・英語）、および事後 refine（`/refine-issue`）・follow-up 起票（`out-of-scope-issue`）との棲み分けを明記した。説明文に発動条件が無いスキルは、消費プロジェクトのワークフローが規定する直接コマンドに負けて呼ばれない
- ラベル付与手順は `out-of-scope-issue` と**意図的に同じ内容を複製**している。組み立てた引数配列を同じブロックの `gh issue create` がそのまま消費するため、参照ファイルへ切り出すと参照先が読まれずに手順ごと飛ばされる経路ができるため。複製のドリフトは共有ではなく照合で防ぐ: 契約テキストの正本を fixture に置き、両スキルがそれを保持していることを検査する suite を追加した（suite 数 29 → 30）
- 照合は 2 層に分けた。bash の実行部分は**連続した行列として**比較する（順序・隣接・インデント込み）。行の存在だけを見る方式では、判定の then/else を入れ替える変更 — 実在するラベルを省略し、存在しないラベルを `gh issue create` に渡す、契約の意味的な反転 — が素通りする。散文と表は順序を固定する意味がないので行単位で照合するが、既定は**行全体の完全一致**にした。部分一致だと片側の行末に文を継ぎ足すだけのドリフトが緑のまま残る。あわせて契約ブロックが bash として構文的に妥当であること（`bash -n`）も見る。行を比較するだけでは、ブロックの閉じが消えるような構文破壊を検出できないため
- 同 suite は両者が**意図的に異なる**部分（候補にする系統、および着手前起票はアサインする／follow-up 起票はアサインしないという非対称）も固定し、「揃えよう」として非対称を潰す変更を検出する。「存在する」ことを主張する検査は、引数行・コマンド行に束縛した — ファイル全体を部分文字列で探すと、方針を説明する散文がその主張を充足してしまい、実際の引数を削除しても緑のままになる。逆向きの「存在しない」検査を行に束縛するのと同じ理由（ルールを書き残すほど赤くなる問題）を、両方向へ適用した
- 検査の検出力は本検査の前に毎回自己検証する: 正の対照（契約テキストの**外**から採る — 契約行を対照にすると本物のドリフトが自己検証を先に赤くして本検査の結果が消える）、負の対照、インデントを剥いだ契約行が一致しないこと（空白差を吸収する実装へ静かに退化した場合に赤くなる）、およびアンカーの無いファイルから契約ブロックを抽出しないこと。開発時には 10 種の変異（then/else の入れ替え、`else` の削除、`--repo` の削除、引数行だけの `--assignee` 削除、インライン `--assignee` の追加、ブロックの閉じの削除、契約行への追記、片側だけの基準変更、存在しない手順番号への参照、説明文からの棲み分け削除）ですべて赤くなることを実測した
- 検出範囲は過大に主張しない: 赤くなるのは fixture に載せた契約テキストを片方だけ書き換えた／削除した場合であり、fixture 未収載の複製文が片方だけ変わっても検出しない。この限界は suite と両スキルの注記に明記した
- あわせて、手順を**実際に走らせて**振る舞いを確かめる検査も加えた。静的な照合は「手順にそう書いてある」までしか言えず、ラベルが実際にコマンドへ渡るか、照会が失敗したときに起票が続くか、省略理由が正しく分岐するかは実行しないと分からない。`gh` の stub を用意し、実在するラベルだけが付くこと・不在のラベルが起票を止めないこと・照会失敗が「不在」と区別されること・取得上限や空一覧を「不在」と誤断定しないこと・URL を返さない起票を成功として扱わないことを実測する。付与したラベルが報告用の文字列だけでなく**実際にコマンドの引数に載っている**ことまで見る（報告と実際の乖離こそが防ぎたい失敗であるため）。実 API を叩く事故を防ぐため `gh` が stub に解決されることを確認してからしか実行せず、一時ファイルも作らないので書き込み不可の環境でも完走する
- ACE playbook frontmatter 検査（`sync-playbook-frontmatter.ts --check`）が `changeImpact` も検証するようになった。変更済み文書（`created` ≠ `updated`、または `## Changelog` に版見出しが 2 件以上）なのに `changeImpact` が未記録、または値が小文字の `low` / `medium` / `high` 以外なら exit 1。値域は `/validate-docs` の Frontmatter スキーマと同一で、「変更済み」判定は同スキーマのうち機械判定できる部分集合を実装する。検証はトップレベルのフィールドだけを読み、ネストされた同名キーを記録と誤認しない。検証をスキップした場合はその旨をログへ出す
- `--write` は、変更済みなのに `changeImpact` が欠落している場合 `medium` を自動追記する（ACE の版上げは常に minor +1 のため）。値域違反（`MEDIUM` 等）は自動修正せず、書き込み後も報告して exit 1 を返し、誤って「すべて最新」と表示しない

### 変更

- `/ace-curate`（Frontmatter の更新・検証ゲート）と `/ace-refine`（PATTERNS.md への昇格、索引・Frontmatter・Changelog の整合）に `changeImpact` の更新責任を明記した。version を minor +1 するとき `changeImpact: medium` を設定・維持する（minor=medium の対応に従う）。`/ace-refine` の PATTERNS.md 昇格手順に、昇格先の Frontmatter（version / updated / changeImpact）と Changelog の更新を追加した
- ACE 運用文書（ace-cycle・scripts/ace README・サンプル PLAYBOOK の運用ルール表）の Frontmatter 更新対象・検証ゲート列挙へ `changeImpact` を追記した

### 修正

- テストハーネス群（verify.sh 10 ファイル・14 箇所）に残っていた `$VAR` 直後のマルチバイト直付けを `${VAR}` 形式へ統一した。bash 3.2（macOS 標準 `/bin/bash`）はこの形を存在しない変数の参照として解釈し、`set -u` 下では**テストが失敗を報告しようとした瞬間にだけ** `unbound variable` で suite ごと落ちる — 全ケースが緑のあいだは誰も気付かない。あわせてテストランナーの回帰検証へ、git 管理下の全 `*.sh` と shebang が bash/sh の tracked スクリプト（拡張子を持たないテスト用 stub 等）を対象とする再混入ガードを別途追加した。発火が bash の版数とロケールに依存する（bash 5 や C ロケールでは再現しない）ため、振る舞いテストではなく違反の形そのものへの静的検査で縛る。検査はバックスラッシュ行継続を連結した論理行に対して行う — 変数名の直後で行を継ぎ、次行の先頭に全角文字を置く形も bash は隣接として解釈するため、物理行の照合では取りこぼす。コメント行の除外も allowlist も持たない — 複数行の二重引用符文字列の継続行は行頭が `#` でも実コードとして展開されるため、除外は取りこぼしの穴になる（コメント内も `${VAR}` 形式に統一する運用）。「無い」と「見えない」はファイル単位でも区別する: 読み取りに失敗したファイルは「違反 0 件」に数えず検査自体の失敗として報告し、作業ツリーに実体が無い index 上のファイルは参考として列挙する。非 ASCII ファイル名が引用エスケープで走査から無言脱落しないよう一覧取得も固定した。検出器の空振りは違反サンプル（単一行・行継続の両形）の自己検証で fail-closed にし、検出力は変異試験（実コード違反・コメント行違反・行継続違反・読み取り不能ファイル・検出器破壊）で実測した
- `setup-github-labels.sh` の fail-closed 経路（照会失敗・空一覧・取得上限到達・件数不確定）の診断メッセージが、bash 3.2（macOS 標準 `/bin/bash`）で `unbound variable` になり出力されなかったのを修正した。bash 3.2 は `$repo` のような変数展開の直後に続くマルチバイト文字（全角括弧など）の先頭バイトを変数名の一部として取り込むため、`set -u` 下では失敗を報告しようとした瞬間にだけシェルエラーで落ちる。該当 4 箇所を `${repo}` の波括弧形式へ改めた。あわせて検査側の出力畳み込み（`tr '\n' '|'`）を `LC_ALL=C` に固定した — この取り込みが生む不正な UTF-8 断片を UTF-8 ロケールの `tr` が "Illegal byte sequence" で拒否し、失敗診断そのものが途中で読めなくなっていたため。再発は suite 内の環境非依存な静的検査で検出する（スクリプト本体と検査ハーネス自身の両方を対象にし、検出器の空振りは違反サンプルの実測で毎回確かめる — 振る舞い検査は実行する bash の版数とロケールに依存し、bash 5 や C ロケールではこの回帰を再現できないため）。畳み込みの `LC_ALL=C` が外れる退化も、不正バイト入りの自己検証で赤くなる
- `out-of-scope-issue` の follow-up 起票を、ラベルの実在確認から `gh issue create` までが 1 つの bash ブロックで完結する構造に改めた。従来はラベルの組み立てと起票が別のブロックに分かれており、スキルの bash ブロックは呼び出しごとに別のシェルで走るため、別々に実行すると組み立てたラベル引数が失われる。しかも空配列許容の展開形（`${arr[@]+"${arr[@]}"}`）は未定義でも空へ展開して正常終了するので、「ラベル 0 個で起票が成功し、報告にはラベル名が並ぶ」という verify-then-skip が防ごうとしている当の食い違いが無言で起きていた（「同じシェルで続けて実行すること」という注記はあったが、注記は実行モデルが保証しない制約を人手に押し付けているだけで根治ではない）。統合したブロックは実際に付与・省略したラベルと照会状態を標準出力へ書き出し、報告はその出力を写す（記憶からは書かない）。ラベルの状態出力は 1 行 1 件とし、空白を含むラベル名（`good first issue` 等）でも境界が失われない形式へ両スキル揃えて変更した。あわせて本文が空のままの起票を両スキルで拒否するようにした（空の `--body` は「作成済みだが中身の無い」Issue を黙って生む）
- あわせて契約検査を拡張した: ラベル決定ループと起票が同一の bash フェンスにあることの構造検査と、状態出力 4 行の散文契約を `out-of-scope-issue` にも適用し（従来は `create-issue` のみ）、統合ブロックを stub の `gh` で実際に走らせて「付与ラベルが出力とコマンド argv の両方に現れる」「不在ラベルが起票を止めず理由付きで省略される」「URL を返さない起票を成功として扱わない」ことを実測する
- docs-template サンプル PLAYBOOK の frontmatter version に対応する Changelog 見出しが欠けており、frontmatter 検査（version ↔ Changelog 一致）が exit 1 になっていたのを修正した。あわせて同サンプルへ `changeImpact` を追記した

### ドキュメント

- `spec-driven` の仕様文書マップで、影響度の概念名（LOW / MEDIUM / HIGH）と frontmatter の `changeImpact` 値（小文字の `low` / `medium` / `high`）を書き分けた。大文字値を frontmatter へ書くと検証ゲートが拒否するため、値を書く場面では小文字である旨を明記した
- docs-template の Multi-CLI オーケストレーション手順で、perspective 追加時に実行時に効く変更（`perspectives/` と `multi-agent.sh` のレジストリ）を必須とし、`agent-config.yaml` の対応表追随は任意・非実行時と明示した
- docs-template の自動レビュー／Copilot 参考構成／Git ワークフロー／セルフレビュー／クロスモデル手順で、プラグイン同梱スクリプト（`setup-multi-agent.sh` / `multi-agent.sh` / `multi-review.sh` / `adapters/*`）と利用側で置く構成例（`setup-automated-review.sh` / `*-review.sh` / `review-common.sh` 等）を書き分けた。同梱されないパスを「セットアップ後に存在する」と読ませない
- docs-template の Git ワークフロー手順1（Issue 起票）からラベル名の直書きをやめ、`gh label list` で実在確認したうえで存在するものだけを付ける verify-then-skip に改めた。照会失敗とラベル不在を報告で書き分け、bash 3.2 の `set -u` 下でも空のラベル配列を安全に展開する形にした

## [0.24.0] - 2026-08-06

### 追加

- `agent-config.yaml` が multi-agent レビュー基盤の CLI レジストリ（`multi-agent.sh` の case 文）の**検証されたミラー**であることを機械検査する suite（`tests/agent-config-mirror/`）と、その検出力を隔離コピーへの mutation で実測する self-test を追加した（suite 数 26 → 28）。この設定ファイルの `agents.*`（起動コマンド / コスト帯 / 3 タスクの担当観点）と代替 CLI 表は、実行時には YAML から一度も読まれない — レジストリの正本はシェルスクリプト側の case 文で、YAML は人が読むための対応表として置かれている。読まれない対応表は食い違っても実行時に何も起きないため、コメントで「正本はスクリプト側」と注記しても誰も嘘に気づけない。この suite は各 CLI について両者の値（起動コマンド / コスト帯 / review・explore・implement の観点を**順序・要素境界込み**で / 代替 CLI）を突き合わせ、実装から消した CLI が対応表に幽霊として残っていないかを逆向きにも確認して、片方だけ直したら red にする。実 CLI は起動せず、レジストリ source も `eval` / `source` せず制限文法 parser でデータ化するため、課金・ネットワーク・source 内の副作用実行を伴わない。`yq` が無い環境では検証本体が成立しないので suite ごとスキップする
- ミラー照合は値だけでなく **YAML の構造**（単一ドキュメント性・重複キー無し・スカラの型とスタイル・観点配列の要素境界・想定外フィールドの検出）まで検査する。値が一致していても構造が非典型なら、食い違いが検査をすり抜けて緑になれるため。観点は**順序も含めて**照合する（プラン出力の並びに出るので、順序は対応表としての意味を持つ）
- 検査の**検出力そのもの**を self-test で固定した。健全な設定で緑になることは、検査が機能している証拠にならない — 比較の途中でデータ境界や外部コマンドの終了コードを落としていても緑になる。self-test は plugin tree の隔離コピーへ異常を注入し、値の食い違い（対応表側だけ／実装側だけ／要素の並べ替え）・非典型な YAML・レジストリ境界の迂回・外部コマンドの異常終了のそれぞれで検査が実際に赤くなることを毎回確かめる。逆向きに、正当な変更（レジストリの並べ替え、コメントでの関数名への言及）が赤くならないことも固定する。実 CLI・ネットワーク・課金は伴わない
- あわせて `agent-config.yaml` のコメントを更新し、対応表が検証されたミラーになったこと（片方だけ変更すると検査が red になること）を明記した
- 4 スキル（multi-review / multi-explore / multi-implement / setup-ai-config）に複製されている `agent-config.yaml` の説明文（「設定のカスタマイズ」）の同期・正確性を検査する suite（`tests/agent-config-doc-sync/`）を追加した（suite 数 28 → 29）。複製された説明文は片方だけ訂正される形で必ずドリフトする — 実際に 1 スキルだけが訂正され、残る 3 スキルに旧文が残っていた。検査は 4 層: ① 4 ファイルの bullet の byte 一致（ドリフト検出） ② 説明が述べるべき内容の anchor 検査（一致検査だけだと「全ファイルまとめて旧文へ戻す」変更が緑になるため） ③ 説明の主張と実装の連動検査 — `multi-agent.sh` の `yq` 読み取り式に、読まれると主張する全キーが実在し、読まれないと主張する `agents` / `fallback` への参照が現れないことを突き合わせる。doc↔doc の一致検査は「全員で同じ嘘をつく」状態を検出できないため、doc↔code をここで縛る ④ ピン外複製の横断スキャン — `skills/*/SKILL.md` 全体から同じ説明文の複製を探し、検査対象に居ない複製が増えたら赤にする（bullet 形式でない段落複製が検査の死角に残っていた実例があり、部分文字列で探す）。anchor 検査の検出力は 2 種の陰性サンプル（訂正前の旧文で全 anchor が個別に欠けること・列挙漏れのあった旧訂正文で検査が赤くなること）で毎回自己検証してから本検査へ進む。開発時には隔離コピーへの 10 種の変異注入（各ファイルの旧文戻し・bullet の削除と重複・ピン外複製の追加・anchor の個別弱体化と全無効化・実装側の `.agents` 読み取り追加とキー改名）ですべて赤くなることを実測した

- `/merge-cleanup` が worktree を削除したとき、その worktree でだけ使われていた Claude Code のトランスクリプト（`~/.claude/projects/` 配下）を `tar.gz` へアーカイブして元ディレクトリを回収するようにした（[報告](https://github.com/feel-flow/ff-dev-toolkit/issues/8)）。worktree を消してもトランスクリプトは残るため、二度と参照されない履歴が無制限に溜まる。Claude Code 標準の期限ベースのクリーンアップは時間でしか消さないので、期限内の孤児は残り続ける。既定を削除ではなくアーカイブにしたのは、履歴を失わずに容量を回収でき、「未コミット変更を握りつぶさない」という本スクリプトの既存原則とも揃うため
- 削除の根拠は名前の一致に置かない。トランスクリプト格納先の名前は作業ディレクトリの絶対パスから機械的に導出されるが、この変換は非英数字を潰すため `/a/b-c` と `/a/b/c` が同じ名前になりうる。しかも候補名は削除した worktree のパスから作ったものなので、名前を見ても「渡されたパスが worktree だった」以上のことは分からず、目の前のディレクトリが誰のものかという肝心の問いには答えていない。そこで jsonl に記録された作業ディレクトリが「今回削除した worktree（またはその配下）」を指すことを照合し、**それを通ったものだけ**を回収する。リモート削除を `--force-with-lease` に、ローカルブランチの強制削除を OID 照合に限定しているのと同じ fail-closed の考え方に揃えた
- 照合は「一致する作業ディレクトリが 1 つでもあるか」で行う。セッションは途中で親リポジトリや別 worktree へ移動でき、その履歴も開始時のディレクトリ名の下に残るため、記録された全てが worktree 配下であることを要求すると正当なものを取りこぼす（実データでは、作業ディレクトリを記録した 71 件中 12 件が親リポジトリ等のものを併せ持っていた）。名前が衝突した別プロジェクトのディレクトリには、この worktree を指す記録が 1 つも無いので、衝突の検出力は保たれる
- 「記録が無い」と「記録を読めなかった」を区別する。走査時の標準エラー出力が空でない場合は、一致する記録が見えていても保護側に倒す。読めた分だけで判断すると、権限などで読めなかったファイルに別プロジェクトの記録があっても気づけない
- アーカイブは作ったあと読み直して検証する。`tar` の終了コードだけでは中身が空でも成功に見える（0 バイトのファイルは「空のアーカイブ」として読めてしまう）ため、元の件数と一致するまで確認してから元ディレクトリを消す。件数の照合は「既存ファイルへの追記」を捉えられないので、アーカイブ中に元が変更されていないことも別に確認する（生きたセッションが書き足している最中に消すと、その分だけ失われる）。**失敗したときは元ディレクトリを残し、書きかけの成果物だけを消す**
- 作業ファイルは名前を予測できない形で作り、検証を通ってから最終名へ変更する。予測できる名前だと、先回りして置かれたシンボリックリンクのリンク先を `tar` が切り詰めうる。同名のアーカイブが既にあれば上書きせず別名で作る（リンク切れのシンボリックリンクも「既にある」とみなす）
- 保護のうえ回収した場合でも、worktree 外を指す作業ディレクトリが混ざっていればその一覧をログに出す。通常はセッションが移動しただけだが、名前が衝突した別プロジェクトと同居している可能性も残るため、黙って進めない
- 対象は「今回の実行で削除に成功した worktree の分」だけで、既存の孤児をまとめて掃除することはしない。未コミット変更などで削除をスキップした worktree のトランスクリプトには触れない。`projects` ディレクトリの外へ解決される候補（シンボリックリンク等）は辿らない。`FF_MERGE_CLEANUP_TRANSCRIPTS=off` で機能ごと無効化でき、値が不正なときは黙って無効化せずエラーとして報告する。格納先・アーカイブ先は環境変数で上書きできる
- 保護して残したものは「失敗」として数えない。作業ディレクトリの記録が無いディレクトリ（プラグインが書く付随データだけが残ったもの等）は常に残るので、これを部分失敗に数えると通常の実行がほぼ毎回 PARTIAL になり、この終了コードが持つ意味が薄れる。サマリーでは残した理由を別枠で列挙する
- 上記の判定・保護経路を覆う回帰テストを追加した（suite 内の検証 17 → 43 項目）。テストは実際の設定ディレクトリを一切触らず、隔離した一時ディレクトリだけで完結する。あわせて、実装へ 22 種の変異（照合の無効化、走査エラー検出の除去、パス保護の除去、アーカイブ検証の除去、アーカイブ中の変更検出の除去、既定パスの綴り違いなど）を入れて、そのすべてがテストで赤くなることを実測した

### 修正

- 日本語のメッセージ中で `$VAR` の直後に全角括弧などのマルチバイト文字を直付けしていた箇所を `${VAR}` 形式へ修正した（`scripts/merge-cleanup.sh` の 3 行 4 箇所）。macOS 標準の bash 3.2 は直後のマルチバイト文字を変数名の一部として取り込むため、`set -u` 下では意図したメッセージの代わりに `unbound variable` で異常終了する。**これが起きるのは失敗を報告しようとした瞬間だけ**なので、正常系が通っている間は表面化しない。該当した 3 行はいずれも致命的エラー時の案内文で、最も説明が要る場面で説明が消えていた。同じ形の再発は suite 内の静的検査で検出する（検出器自体が空振りしていないことを、違反サンプルへの適用で毎回確かめてから本検査へ進む）
- `du` の失敗でクリーンアップ全体が異常終了しうる経路を塞いだ。容量の計測は付随情報だが、`pipefail` と `errexit` の下では代入内のパイプ失敗がそのまま致命傷になり、**何も出力しないまま**、しかも既に回収を終えた分の報告を残さずに終了していた
- multi-agent レビューの codex-cli / claude-code / gemini-cli / copilot-cli の 4 アダプタで、CLI が **exit 0 かつ stdout 空**で終わった場合に stderr ログを表示せず削除し、結果ファイルも書かずに落ちていたのを修正した（[報告された silent failure](https://github.com/feel-flow/ff-dev-toolkit/issues/6) の残件）。レート制限や認証切れの原因は stderr にしか出ないため、この経路は「最も診断が要る状況で診断情報がゼロになる」形だった
- 空出力は grok-cli アダプタと同じ保全経路に揃え、`Status: incomplete` の成果物に stderr 抜粋と「exited successfully but produced no output」の理由を残す。timeout やクラッシュとは区別して報告される。CLI が stderr にも何も書かなかった場合は、存在しない抜粋を案内せず「原因は捕捉できなかった」ことを明示するようバナーを出し分ける
- 回帰テストを追加した: 空出力 stub ケース（検証 9 項目）、stderr も空の亜種ケース（検証 4 項目）、および 5 アダプタすべての保全パターンを行順で固定する静的検査。空出力の behavioral テストは codex-cli アダプタのみを通るため、残りのアダプタが個別に旧実装へ戻る退行は静的検査側が捕まえる
- `multi-explore` / `multi-implement` / `setup-ai-config` のスキル説明に、プロジェクト側の `.claude/agent-config.yaml` が「プラグイン同梱の既定より優先される」とだけ書かれた記述が残っていたのを訂正した。訂正にあたり実装と突き合わせたところ、訂正済みだった `multi-review` の文自体にも「実際に読まれるキー」の列挙漏れが見つかった（`review.main` / `review.sub` はバージョン非依存で読まれ、`version: "2.0"` のときは `tasks.<task>.mode` も読まれる）。4 スキルの説明文を実装と一致する同一文へ揃えた: 実際に読まれるのは `version` / `mode` / `parallel` / `review.main` / `review.sub` と、`version: "2.0"` のときだけ `tasks.<task>.{mode,cost_strategy,timeout,output_dir}`（それ以外は v1 形式としてトップレベルの `cost_strategy` / `timeout` / `output_dir`）。`agents:` と `fallback:` はどのバージョンでも読まれず、書き換えても挙動は変わらない。読み取りは `yq` 依存で、無い環境では設定ファイルごと読まれないことも明記した
- `multi-agent.sh` のヘッダーコメントが、未インストール CLI の観点の代替先を「agent-config.yaml の `fallback:`」と説明していたのを訂正した。代替先の正本はスクリプト内レジストリ（`get_cli_fallback`）で、YAML はこの用途では読まれない — 上記の説明文から駆逐したのと同種の「読まれない設定が読まれると誤読させる」記述が、読者を誘導する先のヘッダーに残っていた

### ドキュメント

- 収録スキル一覧の件数が 17 のままだったのを **18** に修正し、一覧から漏れていた `/ace-refine` を追加した
- 配布先に **grok CLI** と **GitHub Copilot CLI** を追加した。どちらも Claude 形式の marketplace をネイティブに読み込めることを実機で確認している（grok 0.2.118 / Copilot CLI 1.0.75、2026-08-02）。ミラーは作らない
- 確認したのは marketplace 登録 → カタログ解決 → インストール → コンポーネントの認識まで。スキルの実行・hooks の発火・MCP サーバーの起動は未検証で、README にもその範囲を明記した（対応表では ✅ を使わず「認識済み・〜は未検証」と書き分けている）。本リポジトリ `feel-flow/ff-dev-toolkit` から直接導入する経路も両 CLI で実測した
- README の「他のツールで使う」表に、GitHub Copilot **CLI** の導入手順を追加した。従来この表には「VS Code + GitHub Copilot」の行しかなく、そこに書かれた「marketplace の plugin install は不可」が CLI にも当てはまるように読めていた。両者は別製品・別経路であることを明記した（IDE 拡張側は可否を再検証せず、従来の制約をそのまま維持したうえで区別だけを追記している）

## [0.23.0] - 2026-08-02

### 追加

- レビューを「主（メインで使う CLI）に全観点 + 副（もう 1 つの CLI）に総合レビュー 1 本」の 2 段構えにした。従来は観点を全 CLI に割り当てて分散する設計で、**全 CLI が導入されている前提**だった。実際の利用者はほとんどが単一 CLI で、未導入 CLI の観点は代替へ回されるため「誰が何を見たか」が導入状況によって毎回変わっていた。定額サブスクを持つメイン CLI に負荷が寄る形なので、実質的な追加課金なしで観点の担当が安定する。副が無ければ主のみの単一レビューに縮退する
- 総合レビューの観点を新設した。個別観点に分割すると「どの観点にも属さない問題」と「観点をまたぐ相互作用」が構造的に誰にも見られなくなる。副はこの 1 本だけを担当し、個別観点の再実行はしない
- レビュワーの参照・保存コマンドを追加した。`--print-reviewers` は現在の設定と検出済み CLI を機械可読で出力し、未設定なら専用の終了コードを返す。`--set-reviewers` は値を検証してから保存する。**聞く役はスキル側に置いた** — エージェント経由の実行では標準入出力が端末に繋がらないため、シェル側で対話を出す設計だと主要な経路でプロンプトが一度も出ず、全員が黙って単一レビューのまま固定される
- 保存するのは **CLI 名だけ**で、モデル名を渡すと拒否する。どのモデルを使うかは各 CLI 自身の設定に委ねる方針を、設定ファイル経由でも崩せないようにした（モデル名の直書きを静的に禁じる検査はシェルスクリプトしか走査しないため、設定ファイルは素通りしてしまう）

### 変更

- 実行モードをタスク単位でも指定できるようにした（`tasks.<task>.mode`）。従来はグローバル指定のみで、レビューだけ挙動を変えるといった指定ができなかった。コスト戦略・タイムアウト・出力先が既にタスク単位なのと揃えた形。レビューの既定はペアモード、探索と実装は従来の分散のまま。従来の分散レビューは `--mode distributed` で引き続き使える
- レビュワーが未設定のまま非対話で実行した場合は、対話を試みず従来の分散プランで続行する。CI を対話待ちで止めない
- レビュワーの解決を**フィールド単位**の優先順位に統一した。主と副をそれぞれ独立に解決するので、「今回だけ副を変える」といった片側指定ができる。従来は記録全体を上位層で採る形だったため、上位層が主だけを与えると下位層の副が読まれず、しかも「副が未設定です」と報告していた（設定してあるものを設定しろと言われる状態）。出所も主・副それぞれで報告する
- 主だけを保存する指定で、既存の副を黙って消さないようにした。消したい場合は空値を明示する。部分更新に見える指定が全置換として振る舞うのを避けるため

### 修正

- レビュワーの状態出力が、AI CLI を 1 つも導入していない環境で 1 バイトも出力せずに終了していた。CLI 検出は「1 つも無い」時点でインストール案内を出して終了するが、状態の出力をその後ろに置いていたため、案内も状態も届かなかった。しかもこれはレビュー開始時の最初のコマンドで、プラグインを入れてから CLI を入れる利用者が最初に踏む経路だった
- レビュワー設定ファイルの最終行が、末尾の改行を欠くと黙って捨てられていた。手編集を誘う平文の設定ファイルで、落ちる形が「副が黙って消える」——この機能が可視化しようとしている縮退そのものだった
- 保存先が想定外にディレクトリだった場合に、再帰削除していた。キャッシュの自己修復パターンをそのまま持ち込んでいたもので、利用者の設定を消してよいかを判断できるのは利用者だけ。消さずに停止する
- ペアモードをレビュー以外のタスクに指定できてしまい、計画は正常に見えるのに実行時に全件失敗する状態になっていた。事前に拒否する
- 総合観点を明示指定したうえで副が使えない場合に、空の計画で停止していた。「副がいなければ主のみで続行」という縮退の約束に反するため、主へ割り当てる
- 従量課金の CLI をレビュワーとして保存するときに警告を出すようにした。分散モードでは実行ごとの明示指定を要求している CLI が、保存によって毎回課金される状態になるため

## [0.22.0] - 2026-08-02

### 追加

- Grok CLI（`grok`）をマルチ CLI レビューのラインナップに追加した。読み取り専用の保証にはカーネル強制のサンドボックスプロファイルを使う（macOS は Seatbelt、Linux は Landlock）。エージェント自身のファイルツール・シェル経由で起動した子プロセス・MCP サーバーのいずれにも等しく効くため、他 CLI のアダプタと同じ強度の保証が取れている。実測では、書き込みを明示的に指示してもファイル作成ツールとシェル経由の各種手段（`printf` / `echo` / `touch` / `cp` / `dd` / Python / Perl）がすべて拒否された
- サンドボックスが実際に効いたことを、**警告が出ていないことではなく適用イベントが記録されたこと**で確認するようにした。この CLI は成功時に標準エラー出力へ何も出さず、適用結果は構造化イベントログに残る。確認が取れない実行は結果ごと拒否し、未完了として記録する。「サンドボックス無しで走った可能性のあるレビューが指摘なしとして通る」ことを避けるため、判定できない場合は失敗側へ倒す
- Grok CLI 向けのセットアップガイドを配布テンプレートへ追加した。読み取り専用保証の自己検証手順も含む。**検証は一時ディレクトリ以外で行うこと** — 読み取り専用プロファイルは仕様として一時ディレクトリへの書き込みを許可するため、そこで試すと「サンドボックスが効いていない」という誤った結論になる（実際に一度踏んだ）

### 修正

- 未導入 CLI の担当観点を代替 CLI へ再分配する処理が、代替先を 1 段しか辿っていなかった。代替先も未導入だとそこで打ち切られ、担当観点がプランから黙って消えていた。実測では、CLI を 1 つだけ導入した構成でレビュー 7 観点のうち 3 つが失われていた（利用者の多くが単一 CLI 構成であることを踏まえると、これが既定の姿だった）。相互参照を含む対応表でも止まるよう循環検出を入れたうえで、導入済みの CLI が見つかるまで辿るようにした。さらに、対応表の経路が尽きた場合は**対応表に無い CLI でも導入済みのものから選び直す**。対応表のグラフには 2 つの CLI が相互参照するだけの終端があり、そこへ流れ込む CLI しか導入していない構成では経路を辿っても行き止まりになるため（実測で、ある CLI だけを導入した構成でレビュー 7 観点のうち 1 つしか計画されなかった）。この経路で選ばれた場合はプラン出力にその旨とコスト帯を表示する。従量課金の CLI は最後の砦としても選ばない。あわせて「代替が設定されていない」と「設定はあるが連鎖の先まで全部未導入」を区別して表示する（後者はインストールで直る）
- CLI が終了コード 0 のまま何も出力しなかった場合に、標準エラー出力を捨てていた。レート制限のような「なぜ空だったか」を伝える唯一の情報が失われ、統合レポートにも理由が残らなかった。標準エラー出力の抜粋を含む未完了成果物を残すようにした

### 変更

- レビュー観点の担当を再配分した。`error-handler-hunt` と `migration` は最も担当数の多かった CLI から、`tech-debt-assessment` は無料枠 CLI から、それぞれ新しく加わった CLI へ移した。**追加ではなく移設**にしたのは、分散プランが CLI ごとに所有観点を実行するため、既定で有効な 2 つの CLI が同じ観点を共有すると同じ対象を二重にレビューして課金するから。共有が無害なのは片方が既定で除外される場合（従量課金 CLI）だけ
- モデル slug の静的検査で、CLI 識別子がベンダー slug と語幹を共有する場合の誤検出を解消した。新しい CLI の識別子はモデル名ではないが、ベンダー slug の検査パターンに一致してしまい、ファイル名・コメント・インストール URL のすべてが「モデル slug の直書き」として報告されていた。検査パターンを緩めるのではなく識別子を先に退避する形にした（緩めると `<vendor>-v3` 形式の実在する slug を取り逃す）。非検出 fixture に識別子のケースを追加し、退避が壊れたら red になる

## [0.21.0] - 2026-08-02

### 削除

- Cursor（`cursor-agent`）をマルチ CLI レビューのラインナップから外した。実運用で使っておらず、維持コストだけが残っていたため。あわせて Cursor 専用の特例を 2 つ撤去した。(1) 非インタラクティブ実行時のハング対策として持っていた 120 秒のタイムアウト上限 — 上限を持つ CLI がゼロになったので仕組みごと削除し、失敗時に報告される秒数は常に実際に適用された秒数と一致するようになった。(2) コスト最小化戦略の振り替え先 — 最も安い CLI が Gemini（無料枠）に変わったため、そちらへ移した
- Cursor が単独で担当していた 3 観点は**廃止せず移設**した（コード簡素化 → Claude Code、パターン検出 → Gemini、マイグレーション → Codex）。担当 CLI が居ない観点はエラーにならないまま誰も実行しないため、消すとレビューから静かに欠落する
- `setup-ai-config` の生成対象から Cursor 向け設定（`.cursor/rules/*.mdc` と Legacy `.cursorrules`）を外した。生成対象は Claude Code（`CLAUDE.md`）/ Codex CLI・汎用エージェント（`AGENTS.md`）/ GitHub Copilot（`.github/copilot-instructions.md`）の 3 ツールになる。レビューに使わないツールの設定だけ配り続けるのは中途半端なため

### 追加

- CLI レジストリの完全性を検査する suite（`tests/cli-registry-completeness/`）を追加した。レビュー基盤は bash 3.2 互換のため連想配列を使えず、1 CLI につき複数の分岐（起動コマンド / アダプタ / 3 タスクの担当観点 / 代替 CLI / モデル指定の環境変数 / コスト帯）を揃えて書く構造になっている。さらに同じ一覧の写しが設定ファイル・セットアップスクリプト・別 suite の期待値と 3 箇所ある。どの参照も既定が空文字なので、**書き漏らしはエラーにならず、その CLI がプランから静かに消えるだけ**になる。差分には足した分岐が並ぶだけで、無いものはレビューでも見えない。この suite は全分岐が非空の値を返すこと、各分岐に書かれた CLI 名の集合が登録一覧と一致すること（消し忘れの検出）、アダプタの実ファイル集合が登録と一致すること、観点名の集合が登録側と実ファイル側で一致すること（実体の無い観点名・誰も実行しないプロンプト・観点をタスク間で取り違えた場合の検出）、そして 3 箇所の写しが登録一覧とずれていないことを機械的に押さえる
- 退役した CLI 名や存在しない CLI 名を `--cli` に渡した場合、プランを組む前に非 0 で終了するようにした。従来は「フィルタが何にもマッチしなかった」という汎用エラーで終わり、どの CLI が存在しないのかを名指ししなかったため、`--cli` と `--perspective` と `--mode` のどれが原因かを利用者が総当たりで探すことになっていた。退役した名前は綴りとしては正しく見えるので特に辿り着きにくい。あわせて、空のプランになったときの検査を dry-run の早期終了より前へ移した。従来は同じ指定でも実行時は非 0、`--dry-run` は 0 と判定が食い違い、事前検証としての dry-run が空のレビューを通していた
- モデル引数の共通ヘルパーが持つ「ベンダー中立な既定値」（第 3 引数）の挙動を、ヘルパー単体のテストで固定した。この経路を使う唯一のアダプタが Cursor の `auto` だったため、削除と同時に検証も消えるところだった。API 自体は残るので、検査を消すのではなく層を下げている

### 変更

- CLI 別 reviewer ページの検査を、ファイル名の直書きから `*-cli-reviewer.md` のパターン照合へ変えた。対象が 1 件も見つからない場合は検査の空振りとして失敗させる。ファイル名を直書きしていると、CLI を増減するたびに同じ更新漏れを繰り返すため
- Gemini CLI reviewer ページに「実行はアダプタ経由」の節を追加した。オーケストレーション配下では CLI を直接叩かずアダプタを通すこと、そこで引き受けている 3 点（時間切れの扱い・不完全な出力の明示・モデル指定の委譲）が直接呼び出しでは失われることを明記した

## [0.20.0] - 2026-08-02

### 追加

- レビュー用の各 CLI アダプタに、モデルを明示指定するための環境変数を追加した。`MULTI_AGENT_MODEL_CLAUDE_CODE` / `MULTI_AGENT_MODEL_CODEX_CLI` / `MULTI_AGENT_MODEL_COPILOT_CLI` / `MULTI_AGENT_MODEL_GEMINI_CLI` / `MULTI_AGENT_MODEL_CURSOR_CLI` と、Codex 専用の `MULTI_AGENT_CODEX_PROFILE`（`-p/--profile`）。**未設定ならフラグ自体を渡さない**ので、指定しない限り各 CLI 自身の設定（`~/.codex/config.toml` など）がそのまま効く（唯一の例外は Cursor で、従来どおりベンダー中立語 `auto` を既定値として渡す）。既定の挙動は全 CLI で従来と同一で、変わるのは環境変数を設定したときだけ
- Codex のモデル指定に 2 つの安全策を入れた。(1) プロファイル名を指定したのに対応する設定ファイルが無い場合、CLI を起動せず非 0 で終了する — Codex 自身は存在しないプロファイルをエラーにせず既定設定のまま完走するため、打ち間違えると「専用プロファイルでレビューさせたつもり」が成立して成果物からもログからも判別できない。(2) モデルとプロファイルの同時指定を拒否する — 併用するとモデル指定がプロファイルのモデルに勝ち、reasoning effort だけプロファイル由来という不整合な組み合わせになり、プロファイルで束ねる利点がちょうど失われる
- 各アダプタが起動時に、実際に渡すモデル引数を標準エラー出力のバナーへ出すようにした（渡さない場合は「なし — CLI 自身の設定へ委譲」）。委譲した以上どのモデルが使われたかはラッパーには断定できないので、報告するのは渡した引数だけで実使用モデルは名乗らない。それでも環境変数名の打ち間違いや未 export が即座に見えるので、設定したつもりで効いていない事故に気づける
- ラッパースクリプトが具体的なモデル slug を持ち込んでいないことを検査する suite（`tests/no-hardcoded-model/`）を追加した。検査は 3 本立てで、(1) 配布される全シェルスクリプト（`scripts/`・`hooks/`・`docs-template/` 配下の `.sh`）にベンダー固有のモデル slug と、モデル指定フラグへのリテラル直書きが無いこと、(2) 各アダプタがモデル引数を共有ヘルパー経由で組み立て、bash 3.2 でも空配列で落ちない展開形を使っていること、(3) 共有ヘルパーの定義自体が既定値を持たないこと（定義側に既定値が入ると呼び出し側が無傷でも全アダプタが一斉に固定モデルを持つ）。既定値に書いてよいのは「ベンダー中立で世代交代しない語」（`auto`）だけとし、それ以外のリテラルは違反として報告する。リテラル直書きの検査はベンダーの命名規則に依存しないため、名前一覧に載っていない新しいモデルでも捕まる。`docs-template/` を対象に含めるのは、そこが他リポジトリへコピーされて腐敗の種になる場所だから。検出力は違反 fixture / 非検出 fixture による自己検証で毎回実測し、検出器が壊れた状態では横断検査へ進まない
- モデル指定の環境変数が実際に CLI の引数へ届くことを検証する suite（`tests/adapter-model-args/`）を追加した。引数を記録するだけのスタブ CLI を PATH の先頭に置いて全アダプタを起動し、環境変数の未設定時・設定時それぞれの引数列を実測する（実 CLI・ネットワーク・課金は伴わない）。静的検査では環境変数名の打ち間違い、フラグ名の取り違え、組み立てた引数の展開漏れ、空白を含むモデル名の語分割といった「設定したのに届かない」後退を検出できないため対で必要になる。引数は区切り文字付きで記録する — 空白区切りで連結すると語分割が起きても記録が同じに見えてしまう
- 実行に失敗したタスクの再実行コマンドに、設定されているモデル指定の環境変数を前置するようにした。環境変数はコマンド前置で 1 回だけ効かせる形が案内されているため、そのまま再実行コマンドを出すと既定のモデルで走り、失敗した構成の再現にならなかった
- SKILL.md の bash コードブロックに対して「パイプ入力の早期終了 `grep -q*`」を禁止する横断検査 suite（`tests/skill-bash-blocks/`）を追加した。対象はプラグインのスキル（`plugins/*/skills/`）、配布テンプレート内のスキル（`docs-template/.github/skills/`）、リポジトリローカルのスキル（`.claude/skills/`、存在する場合のみ）。SKILL.md の bash ブロックはエージェントがそのまま実行するため、`set -euo pipefail` のもとでパイプの下流に `grep -q*` を置くと、一致した時点で上流 producer が SIGPIPE で落ち「一致したのに失敗」へ反転する。`|&` パイプ、`egrep` / `fgrep`、`command` / `env` / 変数代入プレフィックス、`--quiet` / `--silent` も検出し、閉じ忘れコードフェンス（後続ブロックが静かに未検査になる）は構造違反として報告する。散文中の注意書き・bash 以外のコードブロック・`||` 直後の grep は検出しない。検出力は違反 fixture / 非検出 fixture による自己検証で毎回実測し、検出器が壊れた状態では横断検査へ進まない

### 変更

- マルチ CLI オーケストレーションの設定ファイル（`scripts/agent-config.yaml`）から、実行時に読まれていなかった `agents.*.flags` を削除した。このブロックは CLI の起動フラグを定義しているように見えて実際には一度も参照されず、書き換えても挙動が変わらない状態だった（モデル指定を含んでいたため特に誤解を招いた）。残る `agents.*`（`command` / `cost_tier` / `perspectives`）と `fallback` は人が読むための対応表として維持し、実行時のレジストリの正本が `scripts/multi-agent.sh` 側にあることをファイル内に明記した
- `multi-review` スキルの説明のうち、プロジェクト側の設定ファイルが「プラグイン同梱の既定より優先される」という記述を訂正した。実際に読まれるのは `mode` / `parallel` / `tasks.*` だけで、`agents` と `fallback` は読まれない。あわせて「モデル選択」節を追加し、ラッパーはモデルを選ばず各 CLI 自身の設定へ委譲すること、明示指定は環境変数で行うこと、Codex はプロファイル指定が推奨であること、指定したプロファイルが存在しない場合はエラーで終了する（黙って既定へ落ちない）ことを明記した
- 配布テンプレートのレビューエージェント作成ガイドに「モデル指定は『既定値を持たない』」節を追加した。悪い例（既定値を持ち無条件にフラグを渡す）と良い例（環境変数があるときだけ配列でフラグを組み立てる）を対比し、値に空白を含むモデル名が引数に割れないよう配列を使うこと、bash 3.2 では空配列の展開が `unbound variable` になるため `${ARR[@]+"${ARR[@]}"}` を使うこと、委譲すると実使用モデルを断定できなくなるので表示は観測値か「設定由来」と正直に書くことを記載した。あわせて各 CLI の「安定した間接参照」（最新版を指すエイリアス／プロファイル／`auto`）の対応表を追加し、自動レビュー・CLI 統合・Cursor レビューアの各文書からこの節を参照するようにした

## [0.19.0] - 2026-08-02

### 追加

- `out-of-scope-issue` スキルに、フォローアップ Issue へラベルを付ける手順を追加した。種類（type）・優先度（priority）・派生元の印（follow-up）の 3 系統を対象とし、`gh label list` で対象リポジトリに実在するものだけを付け、存在しないラベルは省略したうえで「何を省略したか・なぜか」を報告する。存在しないラベル名を渡すと Issue 作成自体が失敗するため、ラベル名の直書き固定はできない。あわせて優先度の判定基準（critical / high / medium / low）と、リポジトリが Epic 相当のラベルを使っている場合の紐付け手順を追加した。従来はラベルを一切付けなかったため、起票された Issue が backlog で優先度も発生源も追えなくなっていた

### 修正

- `out-of-scope-issue` スキルの Issue 作成テンプレートから、作成と同時に自分を担当者にする指定（`--assignee`）を削除した。スコープ外発見の起票は backlog 化であって着手ではないため、担当者が付いていると「誰かが対応中の Issue」に見え、並列作業時の担当可視化が壊れる。本スキルは担当者の割り当てについて中立とし、作成時に割り当てるか着手時に割り当てるかは利用プロジェクトのワークフローが決める

- 同梱 MCP サーバー（spec-docs）が、stdin の読み取りエラー（stream の 'error' イベント）を致命的として扱い、原因を stderr に出力して非 0 で終了するようにした。従来は 1 行の報告のみで終了コード 0 のまま終了（または生存継続）し、ホストからは正常終了と区別できなかった。stream エラーは終端イベントのため受信は二度と回復せず、生存し続けても恒久的に応答不能になる。通常のシャットダウン（stdin のクリーン EOF）の終了コード 0 は変わらない
- 同梱 MCP サーバー（spec-docs）が、成功メッセージを 1 件も挟まず 20 回連続で transport エラー（JSON-RPC 行の解析失敗など）を起こした場合、原因を stderr に出力して非 0 で終了するようにした。従来はフレーム同期の喪失・stdin への他プロセス出力の混入・スキーマ非互換クライアントなどで「生存し続けるが恒久的に応答不能」な状態に陥り得た。不正な行が単発の場合の挙動（報告のみ・接続維持）は変わらない。致命的終了の確定後は transport を閉じ、終了処理中に新たなリクエストへ応答しないようにした

## [0.18.2] - 2026-07-31

### 修正

- 分割レイアウトの索引 `PLAYBOOK.md` を行数監視対象外にする条件を厳格化した。`playbook/*.md` があるだけでは不十分で、**索引ファイル自体のエントリ件数が 0** のときだけ除外する（部分移行中に索引側へエントリが残るケースで超過を見逃さない）
- 上記の部分移行ケースを回帰テストに追加した

## [0.18.1] - 2026-07-31

### 変更

- ACE Playbook の行数閾値（`ACE_MAX_PLAYBOOK_LINES`、既定 800）の適用対象を明確化した。分割レイアウトでは索引 `PLAYBOOK.md` を行数警告の対象外とし、`playbook/*.md`（カテゴリ本体）のみを監視する。索引・Changelog はエントリ増加で伸びるため、同じ予算で測ると常時警告になってシグナルが死ぬ
- docs-template の PLAYBOOK 運用ルールを「800 行超過時は先に `/ace-refine`、再超過が常態化したら分割」に更新した

### 追加

- `check-category-size` に、分割レイアウトで索引ファイルを行数監視対象外とする回帰テストを追加した

## [0.18.0] - 2026-07-31

### 追加

- **`/ace-refine` スキル**（ACE Playbook の grow-and-refine）を追加した。Playbook の肥大化（stale エントリの滞留・エントリの冗長化・索引の劣化）に対する定期整理を、dry-run レポート → ユーザー承認 → 適用の 3 フェーズで行う
  - **アーカイブ**: helpful=0 かつ stale（既定 90 日参照なし）のエントリを `playbook/archive/<category>.md` へ verbatim 移動（原文保全・anchor 維持・集計対象外）
  - **圧縮**: 行数バジェット超過エントリを、原文をアーカイブへ保全したうえでコンパクト正準フォーマットへ意味保存要約
  - **統合**: 近似重複ペアをカウンター合算で 1 本化
  - **昇格**: `Helpful >= 5` のエントリを `docs/03-implementation/PATTERNS.md` の「実証済みパターン（ACE 昇格）」節へ蒸留追記（元エントリは残す）
- 候補算出スクリプト `scripts/ace/ace-refine-report.ts` を追加した（読み取り専用の dry-run レポート。環境変数 `ACE_MAX_ENTRY_LINES` / `ACE_PROMOTE_HELPFUL_MIN` / `ACE_REUSE_STALE_DAYS` / `ACE_PATTERNS_PATH` で閾値を調整）
- テストランナーに `ace-refine` suite（refine の安全弁とゲート文言を fail-closed で検証）と `ace-scripts-vitest` suite（Playbook 集計スクリプト群の vitest を配線。従来は手動実行のみだった）を追加した（suite 数 19 → 21）
- テストランナー（`tests/run-all.sh`）に同梱 MCP サーバーの検査 2 本を追加した（suite 数 17 → 19）
  - `mcp-dist-gate`: コミット済み `dist/index.js` が src + 現在の依存からのフレッシュビルドとバイト一致すること、および HTTP transport 系識別子が配布物に混入していないこと（stdio-only 不変条件）を検査する。作業ツリーの `dist/` には書き込まない
  - `mcp-vitest`: MCP の vitest スイート全体をランナーから実行する（従来は手動 `npm test` のみだった）。ビルドを伴わず、コミット済み `dist` を実プロセス起動して検証する
  - どちらも `mcp/node_modules` が無い環境では skip として報告する
- `search` ツールの `limit` 既定値（5）と上限（20）が実際に適用されることを検証するテストを追加した

### 変更

- **Playbook のエントリテンプレートをコンパクト正準フォーマットへ変更した**（docs-template/08-knowledge/PLAYBOOK.md 1.62.0）。行頭パイプのメタ 4 行 + 本文 2〜4 文（約 13 行）で、従来のテーブル形式（約 21 行）より大幅に小さく、集計スクリプト群（`check-category-size` / `ace-reuse-report` / `sync-playbook-frontmatter`）は無改修でパースできる。旧テーブル形式は読み取り互換として共存（新規追記には使わない）
- `/ace-curate` に書き込み時ゲートを追加した: 1 エントリ 15 行の行数バジェット（例外宣言 `<!-- ace-line-budget-exception: 理由 -->` 付きで 30 行）、一回性インシデント叙述の記録先分離（TROUBLESHOOTING/runbook 行き）、索引行タイトルのみルール
- `check-category-size.ts` の行数警告・カテゴリ件数超過メッセージが `/ace-refine` を案内するようにした（ロジック・終了コードは不変）。`playbook/archive/` を集計対象外とする非再帰走査を仕様として明文化した
- `docs-template/03-implementation/PATTERNS.md`（1.3.0）に「実証済みパターン（ACE 昇格）」節を追加し、Playbook の `Helpful >= 5` 昇格先を実体化した
- `ace-cycle.md` に「定期 Refine」節を追加した（Generate → Reflect → Curate ＋ 定期 Refine）

## [0.17.3] - 2026-07-30

### 修正

- 同梱の spec-docs MCP サーバーで、プロトコル層のエラーが記録されないまま捨てられていた問題を修正した（v0.17.2 で修正したトランスポート層と同型の欠陥がひとつ内側のオブジェクトに残っていた）。サーバーが要求していない id への応答、notification ハンドラの未捕捉エラーなどが対象で、`[spec-docs] protocol error: ...` として stderr に出力する。
  - `Protocol._onerror` 自体は接続を閉じず、今回確認した受信系エラーはいずれも接続を維持するため、報告のみとしサーバーは応答可能なまま維持される（応答の送信失敗が起きた場合は、その 1 件のリクエストだけが失われる）
  - トランスポートエラーは SDK 内部でプロトコル層へも転送されるため、二重に出力しない重複排除を入れた
  - 1 件あたりのログ上限（300 文字）はトランスポート層と共通
- なお、どのメッセージ形状にも当てはまらない JSON はメッセージスキーマの時点で拒否されるため、従来どおりトランスポートエラーとして報告される（プロトコル層の「未知のメッセージ型」分岐には wire から到達しない）

## [0.17.2] - 2026-07-30

### 修正

- 同梱の spec-docs MCP サーバーで、stdio トランスポートの実行時エラーが記録されないまま捨てられていた問題を修正した。SDK はこの種のエラーを `onerror` に渡すが、サーバー側でハンドラを設定していなかったため、受信バッファの上限（既定 10 MiB）を超えた場合に接続が黙って閉じ、プロセスは生存したまま以降のリクエストに一切応答しない状態になり得た。
  - トランスポートエラーを `[spec-docs] transport error: ...` として stderr に出力する
  - エラーにより接続が閉じた場合は、原因を stderr に出して終了コード 1 で終了する（無応答のまま常駐しない）
  - 不正な JSON-RPC 行が 1 行混じった場合はエラーを出力するのみで接続を維持する（1 行のために接続を落とさない）
  - stdin が正常に閉じられた場合の終了コード 0 は変わらない
- あわせて、上記の出力自体が失われないよう 2 点を施した。
  - 1 件あたりのログ出力に上限（300 文字）を設けた。スキーマ不正のメッセージは 1 件で 2 KB を超えることがあり、その量が stderr のパイプを埋めて致命的原因の行そのものを押し出す。上限により 1 件あたり約 350 バイトに収まる
  - 致命的原因の行は stderr への書き込みが完了してから終了する。stderr がパイプの場合、環境によっては書き込みが非同期になり、直後に終了すると原因の行が失われるため。読み手が復帰しない場合は 2 秒で強制終了する（原因を失っても常駐はしない）

## [0.17.1] - 2026-07-30

### セキュリティ

- 同梱の spec-docs MCP サーバーの依存関係を更新し、既知の脆弱性 3 件（アドバイザリ単位）を解消した。本リリース時点で `npm audit` の報告が 0 件になることを確認している（`npm audit` の結果は新規アドバイザリの公開により後から変わりうる）。
  - `fast-uri` を 3.1.4 へ（GHSA-v2hh-gcrm-f6hx / CVE-2026-16221、high: authority 部のバックスラッシュを区切りとして扱わず、Node の WHATWG URL パーサーとホストの解釈が食い違うことによるホスト混同。3.1.4 は authority にリテラルのバックスラッシュを含む URI を拒否する）
  - `@hono/node-server` を 2.0.12 へ（GHSA-frvp-7c67-39w9、moderate: Windows 上の `serve-static` でエンコードされたバックスラッシュ `%5C` によるパストラバーサル）
  - 開発依存の `postcss` を 8.5.25 へ（GHSA-r28c-9q8g-f849、high: `sourceMappingURL` の自動読み込み経由の任意 `.map` ファイル開示）
- `@hono/node-server` の修正版 2.0.5 は旧 `@modelcontextprotocol/sdk` の許容レンジ（`^1.19.9`）外だったため、SDK を 1.30.0 へ上げて解決した（1.30.0 のレンジは `^1.19.9 || ^2.0.5`）
- 3 件のうち配布物の実行経路に影響するのは `fast-uri` のみで、同梱の JSON Schema 検証（ajv）経由で到達する。修正は `dist/index.js` に取り込み済みである。配布物はバンドル済みの `dist/index.js` のみで `node_modules` を含まないため、`@hono/node-server` は利用者環境にインストールされることがなく、`postcss` は開発依存のため、いずれも配布物の実行経路には存在しない。それでも依存グラフ上の既知脆弱性を残さない方針で更新した

### 変更

- 上記 SDK 更新に伴い、同梱ビルド成果物の挙動が 2 点変わった。公開 API・MCP ツールのシグネチャ・設定形式に変更はない。
  - stdio 受信バッファに既定 10 MiB の上限が入り、超過時は接続を閉じるようになった（本サーバーへの入力は検索クエリとパスのみのため、通常利用での到達は想定していない）
  - ツール引数がスキーマ不正だった場合のエラー文面が、検証エラーを対象フィールドのパス付きで列挙する形に変わった

## [0.17.0] - 2026-07-30

### 追加

- distributed review が暗黙に単一 CLI へ解決されたとき、実行時 fallback が無いことによるゼロカバレッジのリスクと `--mode cross-model` の代替を stderr に表示する縮退警告を追加した。`--perspective` で除外された導入済み CLI は、CLI 名と所有 perspective を dry-run のプラン構築ログに表示する。意図的な `--cli` 単一指定は警告対象外とした
- 単一の `--cli <name> --perspective <name>` を両方明示した場合、その組み合わせを perspective 所有レジストリより優先するようにした。実行時失敗サマリーが提示する代替 CLI + 元 perspective の再実行コマンドが、元 CLI も導入済みの環境で空プランになる問題を解消した。明示 CLI は cost strategy で別 CLI へ置換せず、repeatable な複数 CLI / perspective は既存の所有レジストリで絞り込み、想定外の全組み合わせや従量課金 CLI のタスクを追加しない。未知または対象 task に存在しない perspective は dry-run 前に非 0 で拒否する
- perspective フィルタの縮退表示、明示ペアの非空プラン、警告抑制、`--help` の契約を実 CLI・ネットワーク・課金なしで検証する `tests/multi-agent-plan/` を追加した

## [0.16.4] - 2026-07-30

### 変更

- 公開 CHANGELOG の変更説明を単独で理解できる内容に統一し、公開側から辿れない SSOT の Issue / PR 番号参照を既存履歴から除去した。今後は公開版の見出しと公開タグ・比較リンクをトレーサビリティに使い、番号参照の再混入を `tests/changelog-public-references/` で検出する

## [0.16.3] - 2026-07-30

### 削除

- `scripts/adapters/adapter-common.sh` から未使用の `get_changed_files()` を削除した。リポジトリ内の呼び出し元はなく、同梱のアダプター作成ガイドでも public surface として案内されていないため、既定方針に従い削除を選んだ。これにより、「staged + unstaged」を取得すると説明しながら実装は `base...HEAD` のコミット済み差分のみを扱うコメント drift と、差分ゼロでも成功する空出力契約を利用者へ明示しないまま残す状態も解消した

## [0.16.2] - 2026-07-29

### 追加

- docs-template の実行可能な品質ゲート例を Markdown の見出しから抽出し、fixture に対して実行する `tests/docs-gates-runtime/` を追加した。`automated-code-review.md` の判定ロジックは正常 / `INCOMPLETE` / 空ファイル / `Important Issues` 見出し drift / 厳格モードの実指摘 / REJECTED 本文中の APPROVED 引用を、`multi-cli-review-orchestration.md` の pre-push 例は正常 / レビュー実行失敗 / 空レポート / `INCOMPLETE` / `CRITICAL_BLOCK` を exit code で検証する。既存 `tests/docs-gates/` は文面 drift、本 suite は実行時の意味を担当し、両方を `tests/run-all.sh` で集約する

## [0.16.1] - 2026-07-29

### 修正

- `tests/**/*.sh` のパイプ入力判定から `grep -q*` を除去し、入力を最後まで読む `grep ... >/dev/null` へ統一した。`set -euo pipefail` 下で大量入力の先頭付近に一致したとき、早期終了した `grep -q*` が上流を SIGPIPE (141) にして一致を不一致へ反転させる false green を防ぐ。64KB 超の動的回帰検証と、非コメント行の `| grep -q*` 再混入を検出する静的ガードを追加し、ファイルを直接読む安全な `grep -q*` は維持した

## [0.16.0] - 2026-07-29

### 追加

- `setup-ai-config` の4種の AI 設定生成テンプレートに境界5「Secrets 露出防止」を追加した。secret を stdout/stderr に出すコマンドの実行禁止、env ファイル・プロセス環境の全ダンプ禁止（個別キーの値全体出力を含む）、secret を読む CLI へ `--debug` / `--verbose` を付ける前の失敗時ダンプ内容確認、値の診断は prefix（先頭5字）+ length まで、露出時の即報告を、生成される CLAUDE.md / AGENTS.md / Cursor ルール / copilot-instructions.md に等価に含める。生成物パリティ検証（`tests/setup-ai-config/verify.sh`）も4境界から5境界へ拡張し、`docs-template/SETUP_CURSOR.md` のコピペ用テンプレート（現行 `.mdc` / Legacy `.cursorrules` の両方）と `oss/ff-dev-toolkit/USING_WITH_VSCODE_COPILOT.md` へも同じ境界を伝播させた。あわせて Legacy `.cursorrules` テンプレートに欠けていた境界4（スコープ外発見のルーティング）も追加し、「現行 `.mdc` 例と同じ境界を含む」という記述を実体と一致させた。生成物の契約が 1 つ増えるため MINOR bump とする。背景は、エージェントが CLI の `--debug` フラグを付けた結果 env ファイル全体が stderr にダンプされ secret が露出した実事故の再発防止

## [0.15.1] - 2026-07-29

### 変更

- スコープ外発見のルーティングを `YAGNI → インライン修正 → Issue 化` の三分岐へ統一した。現在の根拠・利用者影響・検証可能な受け入れ条件がない提案は対応も Issue 化もせず、必要かつ軽微な修正は同じ変更に束ねる。Issue 化の前には類似 Issue を検索し、同じ完了条件なら既定はコメントでまとめる。本文 AC は明示許可と競合確認がある場合だけ最小追記し、独立する場合だけ関連 Issue を作る。`out-of-scope-issue` スキル、Git Workflow 正本、セットアップガイド、4 種の AI 設定生成テンプレートを同じ契約へ揃え、生成物パリティ検証も 3 境界から 4 境界へ拡張した

## [0.15.0] - 2026-07-29

### 変更

- ff-dev-toolkit の旧 `commands/*.md` 14件を、同名の `skills/<name>/SKILL.md` へ移行した。Claude Code の `/ff-dev-toolkit:<name>` を維持しつつ、Codex でも `$ff-dev-toolkit:<name>` または自然文から全17スキルを利用できる。command / wrapper / user領域 copy の二重正本は作らず、各手順を Agent Skills 標準の1ファイルへ統一した
- 同梱ファイルを使う移行対象スキルに、Claude Code の `${CLAUDE_PLUGIN_ROOT}` と Codex が読み込む `SKILL.md` の絶対パスから共通の `FF_DEV_TOOLKIT_ROOT` を解決する規則を追加した。バージョン別 cache を探索・選択しない
- frontmatter 検査を `tests/skill-frontmatter/verify.sh` へ移行し、全skillの `name` / `description`、14件の必須存在、legacy `commands/*.md` 不在、バージョン固定 cache パス不在、`disable-model-invocation` ポリシーを fail-closed で検査する
- README / marketplace metadata / テスト参照を17スキル構成へ更新し、旧 `~/.codex/skills/out-of-scope-issue` フルコピーは namespaced plugin skill の認識後に手動削除する移行手順を追加した

## [0.14.5] - 2026-07-29

### 変更

- `spec-driven` の G4 完了手順を明確化した。監査要約を転記できない場合も、完了報告だけでなくゲート進行表へ `未転記` と必ず記録し、完了報告には転記用要約を含める。fixture の期待値も同じ契約へ引き上げ、規約文書と検証期待値の乖離を解消した

## [0.14.4] - 2026-07-28

### 変更

- `spec-driven` スキルの検証 fixture（`fixtures/sample-feature-request.md`）に、ゲート進行表の永続化方針（v0.14.3 で明記した方針）の期待値を追加した。G0〜G2 シナリオでは「進行表をコミット対象として扱わない・保存先で `spec-driven-gates-*.md` が ignore されていなければ `.gitignore` へのパターン追加を提案する（ignore 済みなら重複提案しない）」ことを、追加シナリオ（G4 完了時）では「監査要約の転記状態の明示（転記先を用意しない本 fixture では『未転記』の明示と転記用要約の同梱が正。転記済みや転記先 URL を捏造しない）」と「G1 の提案通過 → 通過への更新」を検査する。`.gitignore` 提案分岐を決定的に検査するための一時 git リポジトリ実行手順と、Git 追跡下の `sample-docs/` を汚さないための後始末も明記した

## [0.14.3] - 2026-07-28

### 変更

- `spec-driven` スキルのゲート進行表を「作業中の中間成果物」と位置づけ、既定ではリポジトリへコミットしない方針を明記した。監査に必要な要約（ゲート判定・受け入れ基準の検証結果・スコープ外・未解決事項）は完了手順（Step 6）で PR 本文 / Issue コメントへ転記し、転記先または「未転記」を報告に含める。Git リポジトリ内に保存する場合、`spec-driven-gates-*.md` が ignore されていなければ `.gitignore` へのパターン追加を提案する（リポジトリ側にコミットして保存する方針が明示されている場合はそちらに従う）。本リポジトリの `.gitignore` にも同パターンを追加した

## [0.14.2] - 2026-07-27

### 修正

- `/merge-cleanup` が、GitHub 側ですでに削除済みのリモートブランチを「マージ後 push あり（lease 拒否）」と誤表示する問題を修正した。lease 削除が `stale info` / rejected になったときに対象 ref を stdout / stderr を分けて再取得し、ref 不在なら `already removed`、別 OID で存在する場合だけ競合 push と判定する。再取得失敗や期待 OID のまま削除に失敗した場合は推測せず fail-closed で停止する。削除済み / 別 OID / 再取得失敗 / 同一 OID / 成功時 stderr 警告の 5 経路を回帰テストで固定した

## [0.14.1] - 2026-07-27

### 修正

- `/merge-cleanup` が、PR の base ブランチを別 worktree が checkout 済みのときに途中停止し、呼び出し元を base へ戻せない問題を修正した。base 所有 worktree が clean なら同じ HEAD の detached 状態へ安全に退避して worktree と ignored ファイルを維持し、呼び出し元を base へ復帰して最新化する。保持側が dirty なら変更を破棄・stash・強制切替せず、リモートブランチ削除より前に fail-closed で停止する。clean / dirty 両経路の回帰テストを追加した

## [0.14.0] - 2026-07-26

### 追加

- **更新通知フック**を追加した。plugin に `hooks/hooks.json` + `hooks/check-update.sh`（SessionStart hook）を新設し、セッション開始時にインストール済み `plugin.json` の version と公開リポジトリの最新 SemVer タグ（`git ls-remote --tags`。認証不要・API レート制限なし）を比較して、新版があるときだけ通知する。通知は `systemMessage`（ユーザーへ直接表示）と `additionalContext`（Claude へ更新手順を注入。「更新して」と言われたら `claude plugin marketplace update`（引数なし。marketplace 名はユーザーのローカル登録名に依存するため固定しない）→ `claude plugin update ff-dev-toolkit` → 再起動を案内できる）の両経路で出し、最新版なら完全に無出力にする。設計上の要点:
  - **fail-open**: このフックはユーザーの全セッション起動に割り込むため、リポジトリ内のテストゲート群（fail-closed）とは逆に、ネットワーク不達・パース失敗などあらゆる異常は黙って通知をスキップして exit 0 で終える（自分の不具合でユーザーのセッションを壊さない）。stdout は通知 JSON 以外に出さず、stderr も汚さない（キャッシュ・環境変数由来の値は算術式・比較へ渡す前に数字のみ検査 + 基数 10 指定で検証し、先頭ゼロの八進数解釈エラーや余剰フィールドの算術式エラーを封じる）
  - **同一バージョンは一度だけ通知**: 通知済み version を `notified` ファイルに記録し、resume / compact で SessionStart が再発火しても同じ通知を context へ再注入しない（compact 直後の最も苦しいコンテキスト予算に無関係な更新手順が繰り返し入るのを防ぐ）。より新しい版が出たら再通知する
  - **非対称 TTL キャッシュ**: `${XDG_CACHE_HOME:-~/.cache}/ff-dev-toolkit/` に前回結果を保存し、成功 24h / 失敗 1h の TTL でネットワークアクセスを抑制する（オフライン環境での毎セッション再試行を防ぎつつ、復帰後 1h 以内に追従する）。fail マーカーはネットワークへ出る**前**に悲観的に書き、成功時に ok で上書きする — `hooks.json` の timeout がフックごと打ち切るハング型ネットワークでも fail が残り、「最も遅い失敗経路でだけ TTL が効かず毎セッション timeout 秒を払う」逆転を防ぐ。並行セッションが古い取得結果で新しい結果を巻き戻さないよう、書き込み時に自分より新しい既存キャッシュは上書きしない
  - **ハング対策**: `GIT_TERMINAL_PROMPT=0` + `GIT_ASKPASS` 無効化 + SSH BatchMode で認証プロンプト待ちを封じ（`tests/changelog-links` と同じ対策）、`hooks.json` の timeout で低速ネットワーク時もフックごと打ち切る
  - **互換性と安全**: bash 3.2（stock macOS）互換で jq / timeout(1) / sort -V に依存しない。タグ・キャッシュ由来の version 文字列は経路を問わず SemVer 3 要素の厳格検査を通ったものだけを JSON へ埋め込む（細工されたタグ名による JSON 注入の防止）
  - **オプトアウト**: 環境変数 `FF_DEV_TOOLKIT_SKIP_UPDATE_CHECK=1` でキャッシュ読み書き含め全処理を無効化できる
  - **既知の限界**: タグを打たずにリリースされた版（例: v0.13.2）は検出できない。タグ push が更新通知の前提条件になる（同期手順で追跡）
- `tests/update-check/verify.sh` を追加した（38 検査、`run-all.sh` の既定一覧に登録）。ローカルの bare git リポジトリ fixture のみで駆動し実ネットワークに触れない。通知 JSON の構文（単一オブジェクト検証含む）と内容・notified による通知一回性と新版での再通知・SemVer 数値比較の境界（0.9.9 < 0.10.0 の辞書順退行防止）・成功/失敗キャッシュの TTL 動作（到達不能 URL でも通知が出る/正常 URL でも再試行しないことで「ネットワークへ出ていない」を証明する形）・悲観的 fail マーカー（stub git を SIGKILL して取得中断でも fail が残ることを実証）・未来 timestamp（clock skew）の不信・オフライン耐性・到達可能だが SemVer タグ 0 件の経路・オプトアウト・SemVer 3 要素でないタグと peeled ref の除外・壊れたキャッシュ 4 形態（garbage / 余剰フィールド / 先頭ゼロ epoch / `ok - <ts>` ゾンビ形）の自己修復・非数値 TTL の既定値フォールバック・`CLAUDE_PLUGIN_ROOT` 経路（本番で常用される分岐）・hooks.json の静的整合・全経路の exit 0 + stderr 無出力（fail-open 契約）を固定する。登録前に 11 種の変異（辞書順比較化・オフライン exit 1・オプトアウト無効化・TTL 無視×2・SemVer 限定解除・悲観的 fail 書き込み削除・notified 抑制削除・数値検証弱体化・ok 枝の latest 検証削除・CLAUDE_PLUGIN_ROOT 経路破壊）を当てて全て red になることを確認した

### 修正

- CHANGELOG 末尾の比較リンクを実在の公開タグへ追従させた（`[Unreleased]` の compare 起点を v0.13.1 → v0.13.3 へ、`[0.13.3]` のリンク行を追加）。v0.13.2 はタグが飛ばされた版のため見出しのみ（運用ルール通り）。`tests/changelog-links` が検出した drift を解消し、同期手順への恒久組み込みは後続変更で継続した

## [0.13.3] - 2026-07-26

### 追加

- `tests/changelog-links/verify.sh` を追加した。CHANGELOG 末尾の比較リンクが公開タグに追従しているかを機械検査する: (A) `[Unreleased]` の compare 起点が公開リポジトリの実在最新タグと一致すること、(B) 各リンク行をラベル・compare元・compare先の個別レコードとして解析し、compare先（またはreleases/tag形式ならそのタグ）がラベルと一致し、compare元・先の両方が実タグとして実在すること、(C) 実タグを持つ版にリンク行が欠けていないこと。公開前レビューで `[Unreleased]` が 6 リリース分古いタグを指したまま、かつ実在 7 タグ分のリンク行が欠落していた drift を確認したため、再発防止として `run-all.sh` の既定一覧に登録した。公開リポジトリへの到達を試み、DNS・タイムアウト等の接続不可と判定できた場合のみ suite 丸ごと `○ skip`（部分 skip でこのマーカーを出すと run-all.sh の report から実行結果が消えるため）。それ以外（リポジトリ削除・認証失敗・分類不能なエラーを含む）と、到達できたのに SemVer タグが 1 件も取得できない場合は fail にする（未知のエラーを skip 側のデフォルトにすると drift を再導入するため fail 側にデフォルトする設計）
  - 既知の限界: 当時の同期手順はタグ・Release 作成のみを行い CHANGELOG の `[Unreleased]` 起点・リンク行の更新は行わなかったため、新規タグ公開直後は本 suite が必ず red になった。恒久対応前も検査自体は無効化せず、後続変更で同期手順へ追従処理を組み込んだ
  - 既知の限界2: リポジトリの改名（URL変更）は GitHub のリダイレクトが効くため本検査では検出できない
- `tests/changelog-links-selftest/verify.sh` を追加した。`changelog-links/verify.sh` をローカルの bare git リポジトリ fixture（`FF_CHANGELOG_LINKS_REPO_URL`）と CHANGELOG fixture（`FF_CHANGELOG_LINKS_FILE`）で駆動し、実ネットワークに触れずに検査A/B/Cの pass/fail・接続不可時の skip・分類不能エラー時の fail・タグ0件時の fail を固定する（PR レビューで見つかった複数の drift 見逃しパターンの回帰防止）

## [0.13.2] - 2026-07-26

### 削除

- `scripts/adapters/adapter-common.sh` から未使用の `parse_severity_counts()` と `SEVERITY_CRITICAL` / `SEVERITY_WARNING` / `SEVERITY_SUGGESTION` / `SEVERITY_INFO` 定数を削除した。別変更の作業中に見つかり、呼び出し元はリポジトリ内にも同梱ドキュメント（docs-template / README / アダプター作成ガイド）にも存在しなかった。実装も結果ファイル全体への `grep -ci "critical"` 等の**マッチ行数カウント**（`grep -c` は一致した行数で、語の出現回数ではない）だったため、そのまま使えば散文中の一般語を含む行を件数として数える。とくに直前の変更で導入した `Status: incomplete`（打ち切られた部分出力）に当てると、途中までの本文で当該語を含む行数を「検出件数」として報告することになる。重大度集計が必要になった時点で、Output Format Standard の統一出力テンプレートに沿って各重大度セクション配下の項目を数える正しい実装として書き直す方が安全と判断した（集計機能そのものの実装はスコープ外）

## [0.13.1] - 2026-07-26

### 修正

- docs-template のゲート例（pre-push フック / CI / 判定スクリプト）に残っていた **fail-silent（空振りを合格として通す）パターン**を、先行修正で1ファイルを直した際の横断確認に基づいて修正した
  - `ai-tools-integration.md`: commit-msg フック例が commitlint の終了コードを判定に入れていなかった → `if !` + エラーメッセージの明示判定へ。husky のランナーは hook を `sh -e` で実行するため husky 配下では裸呼び出しでも止まるが、それは実行環境の暗黙の性質で、素の `.git/hooks` 直置きでは合否が最後の grep だけで決まる。環境に依存させない形に固定した
  - `automated-code-review.md`: レビュー厳格度の判定例が「否定マーカーが見つからなければ合格」形式で、レビューが未実行・途中死した空の結果も合格として通していた → 結果ファイルの非空 + 未完了マーカー不在（契約形式の行頭アンカー。散文中の "incomplete" で誤ブロックしない）+ 肯定マーカー（行頭 `## Verdict: APPROVED`。部分文字列だと引用でも合格になる）で判定する fail-closed 形へ書き換えた。厳格モードは `REVIEW_STRICT=1` のノブとして分離し、「指摘行が無ければ合格」ではなく「`None found` があれば合格」の肯定マーカー判定にした（見出し改名・フォーマット逸脱・指摘残存のすべてがブロック側に倒れる。`sed | grep -q` の SIGPIPE 反転も変数受けで回避）。出力形式の規約（各セクションは指摘ゼロでも `None found`、判定は行頭 `## Verdict:` 行）も明文化した
  - `automated-code-review.md`: 自動生成ファイル除外スニペットが `git diff --cached` の失敗と「ステージが空」を区別せず、列挙失敗時にレビューを丸ごとスキップしていた → 失敗時は中断する形へ。grep の rc=2（実行失敗）を `|| true` で「全件除外」に丸めない形も併記した
  - `multi-cli-review-orchestration.md`: pre-push 例が統合レポート自体の存在を検査しておらず、レポート未生成の実行では `INCOMPLETE` / `CRITICAL_BLOCK` の両 grep が「不在 = 合格」で素通りしていた → 非空検査を先頭に追加した
  - `REVIEW_AGENT_CREATION_GUIDE.md`: アダプター実装の骨格に失敗・打ち切り時の未完了マーカー出力が無く、この骨格で新規アダプターを作ると消費側ゲートの `INCOMPLETE` 検査が空回りする状態だった → orchestrator の機械判定契約（1 行目 `<!-- Status: incomplete -->`）+ `## INCOMPLETE` バナーを書く失敗経路と、exit 0 + 空出力を「完走」と読まない検査を骨格・チェックリストに追加した。終了コードも `exit 1` へ丸めず CLI のものを維持する
  - `04-quality/TESTING.md`: CI 例のカバレッジ回収に `if: always()` が無く、失敗した回のレポートが出てこなかった → 追加した
  - `DEPENDENCY_LINT.md`: config 例の `forbidden` ルールに `severity` が無く（既定 `warn` は違反検出でも exit 0）、CI 例が常に緑になる状態だった → `severity: "error"` を明記し、`allowedSeverity` は `allowed` ルール群用で forbidden の重大度は変わらない旨を注記した
  - `health-check.md`: 終了コードを持たない診断スクリプト（出力 0 行 = 健全と空振りの区別がつかない）を自動ゲートにコピーしないよう注意書きを追加した
  - `cursor-cli-reviewer.md`: 先行修正で削除済みの `timeout 120 cursor-agent` ラッパー例（stock macOS に timeout(1) が無く空振りの入口になる）が残っていた → アダプタ経由の記述へ揃えた
- 上記の修正が退行しないよう、文面レベルの drift 検査 suite `tests/docs-gates/` を追加した（25 検査。修正パターンの実在 + 退行パターンの不在を検査し、`run-all.sh` の既定一覧に登録）。説明コメントが needle と同じ文字列を含む箇所は行頭アンカーの `must_match` でコード行そのものを特定し（散文が残ってもコードが消えれば red）、負の検査は grep 自体の失敗（rc>=2）を pass と読まない。needle の設計規則と「変異を当てて red を確認してから登録する」運用をヘッダーに記録した。コードフェンス内シェルの合否経路を静的に追う汎用検査は誤検出が多く載せない判断とし、判断理由も同ヘッダーに記録した

## [0.13.0] - 2026-07-26

### 修正

- `run_with_timeout`（`scripts/adapters/adapter-common.sh`）が **早く終わったコマンドでも制限秒数ぶん待たされる**問題を修正した。timeout(1) が無いホスト（stock macOS が該当。timeout(1) があるホストでは発生しない）で使う kill ベース経路は、watchdog サブシェルに呼び出し側の `$(...)` キャプチャパイプを継がせていた。watchdog を `kill` しても実行中の `sleep` は孤児として生き残りパイプを掴み続けるため、2 秒で応答した CLI でも `result=$(run_with_timeout 300 ...)` は 300 秒ブロックしていた。つまり該当ホストではレビュー 1 本あたり常に制限秒数が固定コストで、**timeout 既定値を上げることが実質不可能**だった。子プロセスの stdout を一時ファイルへ逃がし、watchdog 自身もプロセスグループごと停止させて `sleep` の孤児を残さないようにした（`/dev/null` へのリダイレクトは同じ事故に対する二重の防御として維持）
- timeout と異常終了が**区別できない**問題を修正した。旧 kill 経路は素の `1` を返しており、「時間切れで途中まで進んだ」と「起動時に落ちた」が呼び出し側から同じに見えた。期限発火を `124` で返すようにし、SIGTERM を無視するプロセス向けに SIGKILL へのエスカレーション（既定 10 秒後）も追加した
- 打ち切り時に **CLI の子孫プロセスが生き残る**問題を修正した。直接の子にしか TERM/KILL を送っていなかったため、CLI が起動したワーカーが期限後も走り続け、従量課金 CLI では課金も続きうる状態だった（実測: 期限後もログ書き込みが継続）。ジョブ制御で子をプロセスグループリーダーにし、グループ全体へ送るようにした。ジョブ制御が使えないホストでは単一 PID への送信へフォールバックする（timeout が効かなくなるより弱い挙動を選ぶ）
- SIGTERM を**無視する**子孫への SIGKILL 昇格が取り消されていたのを修正した。直接の子が TERM で終了した時点で親が `wait` から復帰し watchdog を停止するため、猶予期間後のグループ SIGKILL が実行されず、TERM を無視するワーカーは期限後も無期限に生き残っていた（実測で再現）。昇格を親側で引き取り、グループが空になるまで上限付きで待ってから SIGKILL する（空なら待ち時間ゼロ）
- **timeout(1) への委譲を廃止し、supervisor を自前実装に一本化した**。timeout(1) の終了コードでは「期限による SIGKILL 昇格」と「外部からの SIGKILL（OOM 等）」を区別できない。GNU coreutils 9.7 で実測すると、SIGTERM を無視する子を `-k` で昇格させた場合は **137** が返り、猶予期間内に終了した場合は 124 が返る。同じ 137 が「OS に kill された」ケースでも返るため、片方に寄せるとどちらかを必ず誤報告する（前者を crash と、後者を timeout と）。自前 supervisor は signal を送る**前**に marker を書くので期限発火は常に 124 になり、素の 137 は外部 kill だけを意味する。分岐が無くなったことで、回帰テストがホストに関わらず本番経路そのものを検査するようにもなった
- 期限発火が **crash として誤報告されうる競合**を修正した。marker を kill の**後**に書いていたため、親が子を回収して watchdog を停止するのが `printf` より先になることがあり、その場合 timeout が「exited with status 143」になっていた（CPU 競合下で 240 回中 8 回＝約 3% を実測）。marker を signal の前に書き、かつ **rc が 0 以外のときだけ** marker を信じるようにした（正常終了を timeout に化けさせないため）
- 終了コード **137 を無条件に timeout（124）へ変換していた**のを修正した。素の 137 は「別の何かに SIGKILL された」＝ OOM や外部 kill を意味する。これを「timed out」と報告すると「時間を延ばせ」と誤誘導し、本当の原因を埋めていた。137 は SIGKILL として別表現で報告し、時間延長の案内も出さない
- ラッパー自身の失敗（一時ファイルが作れない等）が **CLI の失敗として記録される**のを修正した。従来は素の `1` を返すため「CLI が status 1 で終了」と区別できず、起動もされていない CLI について「CLI が結論に到達しなかった」と成果物に書き残していた。専用の終了コード `125` を返し、orchestrator 起因であることを明示する。あわせて、各アダプタが `run_with_timeout` より**先に**行う stderr 用 `mktemp` も明示的に検査するようにした。ここは `set -e` のもとで素の 1 で死ぬため、上記 125 の処理に最も到達しやすい経路から到達できず、成果物も残らなかった
- 失敗の**理由を終了コードとは別の経路で運ぶ**ようにした。`124` / `125` は慣習的に空いているだけで、CLI が自分で返すことは禁じられていない。従来は CLI 自身の `124` を「期限が来た」と解釈して時間延長を案内し、`125` を orchestrator 障害として記録しうる状態だった。`run_with_timeout` は marker を持っているので判定できるが、`result=$(...)` の subshell で設定した変数は失われるため、理由をファイル経由で受け渡す（`$$` は subshell でも呼び出し元シェルの pid なので、双方が同じパスを導出できる）。プロセス境界では終了コードを正規化し、CLI 自身の `124` / `125` が orchestrator 側で timeout や自身の障害として読まれないようにした
- 異常終了時に **stderr を成果物に残していなかった**のを修正した。crash の原因は stdout ではなく stderr にしか出ないことが多い（認証切れなど）。orchestrator のストリームへ echo するだけでは、並列実行では複数アダプタの出力が混ざったうえ永続化されないため、後から原因を読めなかった。末尾 4KB を結果ファイルに含める
- **時間を足しても直らない失敗にまで「時間を足せ」と案内していた**のを修正した。失敗一覧が終了コードを保持していなかったため、認証切れでも `--timeout` を倍にする再実行コマンドを出していた。終了コードごとに案内を出し分ける
- `cursor-cli` の timeout 上限（120 秒）により、**新しい timeout 診断そのものが嘘になる**問題を修正した。上限がアダプタ側だけにあったため、120 秒で打ち切られたタスクが「Timed out after 900s」と記録され、提示される `--timeout 1800` はアダプタが 120 に再クランプするので従っても何も変わらなかった。上限を orchestrator（報告と助言の正本）にも持たせ、実際に適用された値を報告し、上限付き CLI には「`--timeout` では延ばせない」と明示する。2 箇所の値が食い違わないようテストで固定した
- 統合レポートの未完了判定を**ヘッダー範囲に限定**した。ファイル全体を検索していたため、レビュー本文が `Status: incomplete` 行を引用しただけの**完了**結果が未完了として扱われうる（本ツールが自身のスクリプトをレビューする本リポジトリでは十分に起こりうる）。`head | grep -q` ではなく awk で判定する（`grep -q` の早期終了が上流を SIGPIPE で殺し、pipefail のもとで一致が不一致へ反転する事故を避けるため。ACE-149 と同型）
- 失敗時に出力する**再実行コマンドがそのままでは動かなかった**のを修正した。`basename "$0"` を出していたが、本スクリプトは通常インストール済みプラグイン内の絶対パスから、対象プロジェクト側で実行される。プロジェクト root に同名ファイルは無いため提示コマンドは即座に失敗していた。絶対パス（空白を含む場合も `printf %q` で保護）を出し、「何を見るか」を決めるフラグ（`--base` / `--include-diff` / `--output-dir` / `--config` / `--description`）も引き継ぐ。これらが落ちると「失敗した実行の再試行」ではなく別のタスクになる（例: `--include-diff` が落ちた implement の再実行はプロンプトから差分が消える）
- `--sequential` 経路が timeout と一般失敗を区別表示していなかったのを修正した。並列経路は「Timed out after Ns」を出すのに逐次経路は「Failed」だけで、どちらのモードで走らせたかによって診断が変わっていた
- 打ち切り／異常終了時に、**すでに捕まえていた部分出力を捨てていた**のを修正した。5 つのアダプタの失敗経路は `result` を握ったまま `exit 1` しており、Codex の 300 秒ぶんの作業がまるごと消え、結果ファイルが 1 つも生成されないまま統合レポートだけが出る「空振り」になっていた。部分出力を `Status: incomplete` ヘッダー + `INCOMPLETE` バナー付きの結果ファイルとして保存する。fail-loud は維持で、タスクは従来どおり失敗として計上され終了コードも非 0 のまま。バナーは「未完了の節は指摘なしではなく未確認」と明示する
- `docs-template` が示す **pre-push ゲートの例が「空振り」を合格として通す**のを修正した。`multi-review.sh` の終了コードを捨てて `CRITICAL_BLOCK` の有無だけを見ていたため、レビューが 1 件も完走しなかった実行が「Critical なし = 合格」になっていた（同じ失敗モードが一層外側に出た形）。終了コードと `INCOMPLETE` の両方を見る例に差し替え、なぜ両方が必要かを併記した。GitHub Actions の例も `upload-artifact` に `if: always()` を付け、失敗した回の部分出力こそ回収できるようにした
- CLI 別ページ（`cursor-cli-reviewer.md` / `gemini-cli-reviewer.md`）と `REVIEW_AGENT_CREATION_GUIDE.md` にも fallback の区別を反映した。「利用不可の場合フォールバックします」という言い回しが未インストールと実行時失敗を同一視しており、本 PR が他の文書で解消した曖昧さがここに双子で残っていた。Gemini のレート制限（＝実行時失敗）への対応として「`minimize_cost` で他 CLI にフォールバック」と案内していた箇所も、これはプラン構築時の割り当て指定で失敗後の救済ではない旨に直した。この drift クラスは「fallback に触れる文書は未インストール限定であることも書く」というゲートで固定した（言い回しの禁止ではなく必要語の存在を要求する形。表現替えでの迂回を避けるため）
- `docs-template/05-operations/deployment/cursor-cli-reviewer.md` の記述を実装に合わせた。フォールバックの説明が未インストール時と実行時失敗を区別しておらず（本 PR が他の文書で解消した曖昧さがここだけ残っていた）、回避策として存在しないファイル名（`adapter-cursor-cli.sh`）と、現在は使われない `Verdict: SKIPPED` 形式の出力例を載せていた
- `docs-template` のトラブルシューティングが `export REVIEW_TIMEOUT=120` を timeout 変更手段として案内していたのを修正した。`multi-review.sh` / `multi-agent.sh` は常に `--timeout` をアダプタへ明示的に渡すため、この経路では当該環境変数は無視される（アダプタ直叩き時の既定値にしか効かない）。`--timeout` の例に差し替え、効かない理由も併記した

### 変更

- **review の既定 timeout を 300 秒から 900 秒へ引き上げた**。中規模差分（3 files, +881/-14）に対する Codex `exec` のレビューが 300 秒時点でまだ作業中で、打ち切られて成果ゼロになっていた。修正後に同種のレビュー（本 PR 自身の差分。実行ごとに差分は増えている）を 4 回実測すると **299 / 310 / 312 / 373 秒で完走**しており、旧既定 300 秒をまたぐ範囲に分布した（同じ規模の差分でも旧設定では成否が分かれ、差分が育つほど超過する）。900 秒は最長実測値の約 2.4 倍で、implement と同値。上の `run_with_timeout` 修正により、速い CLI が上限に引きずられて遅くなることはない（応答した時点で次へ進む）。既定値の正本は `scripts/multi-agent.sh` の `DEFAULT_TIMEOUT_REVIEW` で、他のすべての写し（`agent-config.yaml`・`--help`・アダプタ単独実行時の既定・アダプタヘッダー・利用者向け文書）との一致を新設テストが検査する
- **実行時 fallback を持たない方針を明文化した**（挙動は従来どおりで、期待値のズレを解消する変更）。設定の `fallback:` はこれまでも「CLI が未インストールでプランを組めないとき」のプラン構築専用だったが、名前からは実行時失敗にも効くと読めた。理由も併記した: ①同じ差分を別のモデルに見せることがこの仕組みの目的なので、黙って差し替えるとレポート上は観点が埋まって見えるのに実際に見たモデルが変わる ②代替先はコスト帯が上がりうる（`codex-cli` → `claude-code` は standard → premium）③タイムアウト後の再試行は同じ制限時間をもう一度消費するだけになりやすい。`--dry-run` のプラン表示、`--help`、`agent-config.yaml`、利用者向け文書に反映した
- 失敗時に**次の一手をコマンドとして出力**するようにした。「fallback しない」を弁護できる既定にするには、ユーザーが裏でやってほしかったはずの操作を手元に示す必要がある。失敗した各タスクについて、終了コードに応じた再実行コマンド（期限切れなら「同じ CLI に時間を足す」、それ以外なら「stderr を確認してから再実行」、上限付き CLI なら「`--timeout` では延ばせない」）と、「設定上の代替 CLI をコスト帯付きで明示実行する」コマンドを出す
- 統合レポートの節生成を 1 実装に統合した（review / explore / implement で完全に同一の 42 行が 3 つ並んでいた）。未完了結果のバナーは全経路に出す必要があり、3 箇所に同じ分岐を増やすと drift するため

### 追加

- 回帰テスト suite `tests/multi-agent-timeout/verify.sh` を新設（70 ケース、単体で約 35 秒）。5 つの CLI コマンド名すべてを stub で覆うので実 CLI を 1 つも起動せず、課金もネットワークも伴わない。
  - `run_with_timeout` の実測: 早期完了が制限秒数を待たない／制限で `124` + 部分出力保全／コマンド自身の終了コード素通し／期限前の外部 SIGKILL が `137` のまま timeout に化けない／孫プロセスがグループごと停止する／**SIGTERM を無視する孫も猶予後に SIGKILL される**（`FF_TIMEOUT_KILL_GRACE` テストシームで猶予を縮めて実測）。supervisor が単一実装である（timeout(1) への分岐が復活していない）ことも検査する
  - orchestrator 側は一時 git リポジトリ + stub CLI で **timeout / 即異常終了 / CLI 自身が 124 を返す / 一時ファイル作成失敗 / 正常完了**の 5 ケースを走らせ、結果ファイルが生成されること・`Status: incomplete` と理由が入ること・部分出力と stderr が残ること・統合レポートで完了レビューと区別できること・timeout と異常終了が別表現になること・時間を足しても直らない失敗に時間延長を案内しないこと・CLI 自身の 124 を timeout と誤認しないこと・orchestrator 起因の失敗が CLI の失敗に化けないこと・提示される再実行コマンドが実在する絶対パスと `--base` / `--include-diff` / `--output-dir` を含むこと・**他 CLI が起動していないこと（実行時 fallback が黙って走らないこと）** を確認する
  - **mutation テストでアサーションの実効性を確認した**（修正を 1 つずつ戻して suite が red になるかを実測）。その過程で空回りしていた検査を実効化: レポート側の未完了バナー照合が `grep -q 'INCOMPLETE'` で結果ファイル側のバナー（レポートは結果を丸ごと取り込む）に自分でマッチしており、レポート側バナーを削除しても緑だった／`cursor-cli` の上限は「値の一致」だけを見ていて、上限の**適用**（打ち切り・実効値の報告・延長不可の案内）が無検査だった（`FF_CURSOR_TIMEOUT_CAP` テストシームを追加して 2 秒で踏む）／期限経過後にコマンドが自力で成功した場合を timeout に化けさせない条件が無検査だった／対象 CLI が実際に起動したことを確認していなかった（stub 未実行でも緑になりうる）／`--sequential` 経路と、完了レビューが本文でマーカー行を引用するケースが無検査だった
  - marker 書き込みが signal より前にあることは**静的**に固定した。この順序の競合は窓が極端に狭く、mutation 版で 160 回試行しても再現しなかったため、実測に基づく試行回数を出せる行動テストが書けない（順序自体は正しさの要件なので静的検査で担保する）
  - 既定 timeout の一致検査は review だけでなく explore / implement も対象にし、`agent-config.yaml`・`--help`・アダプタ単独実行時の既定・4 つのアダプタヘッダー・利用者向け文書、および `cursor-cli` の上限が orchestrator とアダプタで一致することまで見る。置き換えた旧既定値が timeout 文脈に残っていないことも検査する（部分更新の検出）

## [0.12.3] - 2026-07-26

### 修正

- `tests/run-all.sh` を fail-fast から集約実行へ変更した。従来は `set -euo pipefail` のもとで各 suite を素に呼ぶだけだったため、最初に失敗した suite でランナー全体が停止し、後続 suite の検出力がまとめて 0 になっていた。実際に 0.12.1 の配信で `changelog-version` が red のまま 2 日間残り、その間に後続 4 suite（破壊的操作を扱う `merge-cleanup` を含む）が一度も実行されず、別の回帰（docs-template の `changeImpact` 大文字化）が隠れていた。「テストが落ちている」表示自体は出るため、後続が未実行であることは出力から読めなかった
- 全 suite を実行したうえでサマリーに内訳（total / run / passed / failed / skipped / not-run）と、失敗・スキップ・未実行の suite 名を出力するようにした。終了コードは「失敗または未実行が 1 件でもあれば非 0」を維持する。`All ff-dev-toolkit fixture checks passed.` は全 suite が passed のときだけ出し、read-only 環境で `merge-cleanup` がスキップされた場合は「実行した N suite は全て通過」に切り替える（本体が走っていない suite の存在を隠さない）。suite ファイルが無い / 実行ビットが無い場合もループを止めず「未実行」として記録し、最後に非 0 終了へ寄与させる
- スキップ判定を `printf ... | grep -q` ではなくシェル内の文字列マッチで行うようにした。`grep -q` はマッチ時点で終了するため上流の `printf` が SIGPIPE で死に、`pipefail` のもとでマッチが「不一致」へ反転する（詳細は `tests/run-all.sh` のヘッダーコメント）。出力がパイプ容量を超える suite ではスキップが pass として数えられ「全部通った」と表示されるため、本件が潰そうとしている masking と同じ事故になっていた。`tests/run-all/` の照合ヘルパーも入力を読み切る `grep -c` 経由にし、パイプ容量を大きく超える出力を伴うスキップ suite を fixture に加えて回帰を実測する
- スキップした suite しかなく passed が 0 の場合を非 0 終了にした。文言だけ出して 0 で終わると、終了コードしか見ない CI では「全 suite 通過」と「検証が 1 件も成立していない」の区別が付かない
- 失敗（非 0 終了）した suite は、行頭 `○ skip` を出力していても failed として計上する（終了コードを先に判定する順序を回帰テストで固定した）。マーカーを先に見る形へ簡略化すると失敗がスキップに化ける

### 追加

- ランナー自身の回帰検証 suite `tests/run-all/verify.sh` を新設（9 ケース）。静的な疑似 suite（成功 / 失敗 / 失敗+スキップマーカー / スキップ / 大量出力を伴うスキップ / 実行ビットなし / 不存在）をランナーへ明示引数で渡し、失敗 suite の後続が実行されること・全体が非 0 で終わること・スキップを失敗に数えないこと・未実行のみでもゲートが効くこと・サマリーの内訳が一致することを実測する。`merge-cleanup/verify.sh` が出力する行頭 `○ skip` マーカー（ランナーがスキップ判定に使う契約）の実在も検査し、文言 drift でスキップが pass として数えられる fail-silent を防ぐ。一時ディレクトリを使わないため read-only 環境でも完走する
- `tests/run-all.sh` に入れ子での引数なし実行を拒否する歯止め（環境変数 `FF_RUN_ALL_NESTED`）を追加。既定の suite 一覧には自己テスト suite が含まれるため、入れ子から既定一覧を実行すると無限再帰し、`merge-cleanup` の一時 git リポジトリ生成まで巻き込んで暴走する

## [0.12.2] - 2026-07-26

### 変更

- `/merge-cleanup` の frontmatter から `disable-model-invocation: true` を削除し、モデルから呼び出せるようにした。コマンドの実行部は同梱スクリプトを 1 回呼ぶだけなので、同フラグはスクリプト直叩きで迂回でき破壊的操作を防げない（実際の安全装置は MERGED 限定ゲート / `--force-with-lease` / dirty worktree 保護 / 取り残し削除の fail-closed ガードで、いずれも変更していない）。一方 docs-template の `workflow-principles.md` はフルオート 10 ステップの step 10 に `/merge-cleanup` を置いており、フラグは必須ステップの可用性だけを削っていた。同じマージ後フローの `/ace-curate` にフラグが無いのと揃える
- docs-template の `05-operations/deployment/git-workflow.md` ステップ9（クリーンアップ）に `/merge-cleanup <PR番号>` を追記した。同ディレクトリの `workflow-principles.md` が step 10 に同コマンドを置いているのに対し、git-workflow 側は生の git コマンドのみを示していて食い違っていた。手動手順はコマンドが使えない環境向けの fallback として残し、`--delete-branch` 併用時に出る lease 拒否の偽陽性への対処も追記した

### 追加

- コマンド定義 frontmatter のポリシー検査 suite `tests/command-frontmatter/verify.sh` を新設。全コマンドについて `disable-model-invocation` が有効（`false` 以外）でないことを fail-closed に検証する。値は `true` の literal 列挙ではなく「`false` 以外を拒否」で判定し（`True` / `'true'` / `yes` / `on` / 行末コメント付き / 値を次行に置いた形を捕捉）、抽出が空でないこと・既知キーを含むことを先に確認して CRLF / BOM による空虚な pass を防ぐ。意図的に付与したい真に任意のコマンドは同ファイルの `ALLOWLIST` へ理由付きで追加する。一時ディレクトリも外部コマンドも要らないため `tests/run-all.sh` の先頭に配置した

### 修正

- docs-template の `02-design/DOMAIN.md` / `03-implementation/PATTERNS.md` の `changeImpact` を小文字（`medium`）へ戻した。0.12.1 の上流同期の副作用で `"MEDIUM"` になっており、テンプレート自身が定める「`changeImpact` は小文字で記録する」と `/validate-docs` の検証規則に違反していた
- `oss/ff-dev-toolkit/CHANGELOG.md` に欠落していた `## [0.12.1]` 節を backfill した。version bump 時に節を追加しておらず、`plugin.json` version と CHANGELOG 最新見出しの一致を要求する fail-closed ゲートが red のままになっていた

## [0.12.1] - 2026-07-24

### 変更

- `/ace-curate` に Changelog 更新手順（4-d）と version↔Changelog 整合の検証手順（4-e）を追加し、version の上げ方を「新規エントリ追加は minor +1・カウンター更新のみは据え置き・patch は使わない」に明文化した
- docs-template に `scripts/ace/sync-playbook-frontmatter.ts` を新設（`ace_entry_count` の同期 + `version` の minor bump + version↔Changelog 一致の `--check` ゲート）。付随して `scripts/ace/run-subagent.sh` の shell hooks を整理し、テスト 2 本を追加
- docs-template を上流同期（ADR-001）: ace-cycle / git-workflow / PR テンプレート / ARCHITECTURE / DOMAIN / CONVENTIONS / PATTERNS / DECISIONS / PLAYBOOK 索引 / SETUP_CURSOR / `.claude/hooks/post-merge.ace.sample.sh`
- docs-template の ACE Playbook に 3 エントリを追加（上流同期）: 「手順に無いステップは実行されない — 手順修正と機械ゲートはセットで入れる」（process）/ 「write モードの『すべて最新』は check と同じ不変条件を見てから言え」（tooling）/ 「Markdown セクション抽出は次の同レベル見出しまでに区切る」（testing）

## [0.12.0] - 2026-07-24

### 追加

- `out-of-scope-issue` スキルを新設（個人スキルからの移植）。スコープ外の発見を「同 PR でインライン修正」か「Issue 化して後送り」に判定チェックリストでルーティングし、Issue 化と決めたらその場で `gh issue create` を実行する。「別 Issue にする」の宣言倒れを防ぎ、`/create-issue`（詳細起票ゲート）・`/close-issue`（AC 照合ゲート）と接続する

## [0.11.0] - 2026-07-24

### 追加

- `/merge-cleanup` コマンドを新設。PR マージ後のクリーンアップを単一スクリプト（`scripts/merge-cleanup.sh`、`set -Eeuo pipefail`）で一括実行: base ブランチ復帰 / `fetch --prune` / 対象 PR のリモートブランチ削除（OID 一致時のみ）/ `[gone]` ブランチ + worktree 削除（dirty worktree は保護）/ 最終検証。部分失敗は終了コード 2（PARTIAL）で報告
- リモート取り残しブランチ（過去のマージ漏れで累積したマージ済みリモートブランチ）の**ガード付き自動削除**。(名前, OID) が MERGED PR の head と完全一致・fork PR 由来でない・保護ブランチでない・open PR で再利用されていない、の全ガードを通過したもののみ `git push origin --delete` する。ガード情報の取得に失敗した場合は削除せずスキップ（fail-closed）
- 破壊的経路の回帰テスト `tests/merge-cleanup/verify.sh`（一時 git リポジトリ + mock `gh` で OID 不一致・保護ブランチ・open PR 再利用・dirty worktree の各ガードを検証）

## [0.10.5] - 2026-07-22

### 追加

- 公開ガイド `USING_WITH_VSCODE_COPILOT.md`（VS Code + GitHub Copilot で AI-SDD を効かせる手順）
- README に「他のツールで使う」節を追加し、上記ガイドへリンク

## [0.10.4] - 2026-07-22

### 変更

- marketplace / `plugin.json` の説明文を、役割の一文＋収録カテゴリ（スキル / ドキュメント運用 / ナレッジ・設定 / マルチAI CLI / MCP）に分けて読みやすくした

## [0.10.3] - 2026-07-22

### 追加

- 公開リポジトリルート向け `CHANGELOG.md` を新設し、0.1.0 から現行までの変更要約を再構成
- 公開 README の「バージョンと書籍からの参照」から CHANGELOG へリンク
- `plugin.json` の version と CHANGELOG 最新リリース見出しの一致を検証する回帰テスト

## [0.10.2] - 2026-07-22

### 変更

- docs-template / SETUP_CURSOR を Cursor 現行 Project Rules（`.cursor/rules/*.mdc`）前提に整理。Legacy `.cursorrules` は後方互換として降格
- MASTER 系ドキュメントの命名例外・参照パスを現行形式に整合

## [0.10.1] - 2026-07-22

### 修正

- docs-template の ADR 例を標準 4 点要件（背景・決定・結果・結果の理由）へ整合

## [0.10.0] - 2026-07-22

### 追加

- `/validate-docs` に Frontmatter スキーマ検証を追加（必須 6 フィールド、version の SemVer、status 値域、changeImpact の小文字値域）
- Frontmatter 不正を検出する fixture と fail-closed 回帰ガード

### 変更

- docs-template および `/init-docs` の `changeImpact` 表記を小文字（`low` / `medium` / `high`）に統一

## [0.9.5] - 2026-07-22

### 追加

- `/validate-docs`・`/assess-impact` 向けプロンプト fixture 回帰テスト（`tests/` と `tests/run-all.sh`）を整備

## [0.9.4] - 2026-07-18

### 変更

- docs-template を上流 AI-SDD リポジトリと丸ごとコピー方式で同期（ACE Playbook 更新、フルオート運用原則、ブランチ命名方針、Node 24 記述、`/close-issue` チェックリスト項目ほか）
- MASTER テンプレの status enum 終端に `deprecated` を反映
- 公開テンプレート内のリポジトリ固有表記を一般名へ揃え、公開同期時の識別子検査に抵触しないようにした

## [0.9.3] - 2026-07-18

### 修正

- `/ace-curate` の ACE Reuse（Helpful）反映入力を PR 本文（implementation-notes 転記）に限定し、1 PR につき +1 の重複加算防止を明記。コミット件名・本文は reuse-report 入力である経路を分離
- `/create-issue` の anchor 規則をすべての ACE ID 形式に一般化し、Issue スコープ式の例を追加

## [0.9.2] - 2026-07-18

### 修正

- git-workflow ステップ 8 のマージ例に、照合済み HEAD SHA を変数へ転記する代入行を追加（未代入のままコマンド例をそのまま実行すると `gh pr merge` が空文字で失敗する穴の解消）

## [0.9.1] - 2026-07-18

### 変更

- docs-template の git-workflow ステップ 8 に、マージ前 AC 照合ゲート（`/close-issue`）を反映
- マージ例に `--match-head-commit` を追加し、照合後 push の未照合マージを防止
- 標準チェックリストに `/close-issue` ゲートとマージ手順を追記

## [0.9.0] - 2026-07-18

### 追加

- `/close-issue` コマンド（マージ直前の AC 照合ゲート: 対象 Issue 自動検出 → 受け入れ条件照合 → チェックボックス更新 + 完了報告コメント）

### 変更

- 公開 README / marketplace の Commands 表記を 12 → 13 に更新

## [0.8.0] - 2026-07-17

### 追加

- `/ace-curate` に ACE エントリ ID 規則セクション欠落時の自己修復ガード（同梱テンプレからコピー）
- `/create-issue` に関連 ACE エントリの Reuse 検索と blob URL 添付
- git-workflow ステップ 3 に着手前 Playbook 参照ゲート（ACE Reuse）

### 変更

- ACE Reuse 記録を `/ace-curate` の Helpful 更新へ接続し、記録が静かに捨てられる断線を解消

## [0.7.0] - 2026-07-16

### 変更

- プラグイン名・ディレクトリ・公開 marketplace・install 表記を `dev-toolkit` から **`ff-dev-toolkit`** へ改名（vendor prefix 統一）
- 公開 README に旧版からの再インストール手順を記載

> **破壊的変更（インストール手順）**: 旧 marketplace / プラグイン名を使っている場合は再インストールが必要です。手順は README を参照してください。

## [0.6.0] - 2026-07-15

### 変更

- MCP サーバー（spec-docs）の Node.js 要求を **>= 22**（開発時は engines と整合する 22.12.0 系）へ引き上げ。Node 18/20 は EOL のためサポート外
- package engines / esbuild target / 公開 README・docs-template 内の Node 記述を統一

## [0.5.0] - 2026-07-11

### 追加

- OSS 公開準備: Apache-2.0 ライセンス、公開用 README / marketplace アセット
- 非公開参照の除去と、公開抽出時の禁止パターン検査（fail-closed）
- spec-docs MCP サーバー（6 ツール: `search` / `extract_section` / `glossary_lookup` / `list_docs` / `spec_lookup` / `spec_search`）の同梱（内部版 0.5.0 で追加済み。本版が公開初回タグ）

## [0.4.0] - 2026-07-07

### 追加

- マルチ AI CLI オーケストレーション用 scripts（`multi-agent.sh` / `multi-review.sh` / adapters / perspectives）
- `/multi-explore` / `/multi-implement` / `/multi-review` / `/setup-ai-config` コマンド

## [0.3.0] - 2026-07-07

### 追加

- AI 仕様駆動開発向け `docs-template/`（コア 7 文書 + 拡張フォルダ）を一本化して同梱
- doc 系コマンド 8 個: `/init-docs` / `/validate-docs` / `/assess-impact` / `/create-issue` / `/refine-issue` / `/pre-commit-check` / `/ace-setup` / `/ace-curate`

### 変更

- `spec-driven` のテンプレ参照を同梱 `docs-template/` へ付け替え

## [0.2.0] - 2026-07-03

### 追加

- `harness-review` スキル（エージェントハーネス設計の 7 観点レビュー、アンチパターンカタログ、fixture）

## [0.1.0] - 2026-07-03

### 追加

- プラグイン初版（当時名称 `dev-toolkit`）
- `spec-driven` スキル（5 ゲート: G0 要件 → G1 仕様 → G2 計画 → G3 実装 → G4 検証）

<!-- 比較リンクは公開リポジトリに存在するタグ同士のみ。plugin version のうち未タグの版は見出しのみ。 -->

[Unreleased]: https://github.com/feel-flow/ff-dev-toolkit/compare/v4.5.0...HEAD
[4.5.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v4.4.0...v4.5.0
[4.4.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v4.2.1...v4.4.0
[4.2.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v4.2.0...v4.2.1
[4.2.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v4.1.0...v4.2.0
[4.1.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v4.0.0...v4.1.0
[4.0.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v3.4.0...v4.0.0
[3.4.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v3.3.0...v3.4.0
[3.3.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v3.2.0...v3.3.0
[3.2.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v3.1.0...v3.2.0
[3.1.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v3.0.1...v3.1.0
[3.0.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.9.0...v3.0.1
[2.9.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.8.2...v2.9.0
[2.8.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.8.1...v2.8.2
[2.8.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.8.0...v2.8.1
[2.8.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.7.0...v2.8.0
[2.7.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.6.0...v2.7.0
[2.6.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.5.0...v2.6.0
[2.5.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.4.0...v2.5.0
[2.4.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.3.0...v2.4.0
[2.3.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.2.0...v2.3.0
[2.2.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.1.1...v2.2.0
[2.1.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v2.0.0...v2.1.1
[2.0.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.12.0...v2.0.0
[1.12.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.11.0...v1.12.0
[1.11.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.10.0...v1.11.0
[1.10.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.9.1...v1.10.0
[1.9.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.9.0...v1.9.1
[1.9.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.8.0...v1.9.0
[1.8.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.7.0...v1.8.0
[1.7.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.6.0...v1.7.0
[1.6.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.181.0...v1.0.0
[0.181.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.180.0...v0.181.0
[0.180.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.179.0...v0.180.0
[0.179.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.178.1...v0.179.0
[0.178.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.178.0...v0.178.1
[0.178.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.177.0...v0.178.0
[0.177.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.175.0...v0.177.0
[0.175.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.174.3...v0.175.0
[0.174.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.174.2...v0.174.3
[0.174.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.174.1...v0.174.2
[0.174.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.174.0...v0.174.1
[0.174.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.173.0...v0.174.0
[0.173.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.172.0...v0.173.0
[0.172.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.171.1...v0.172.0
[0.171.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.171.0...v0.171.1
[0.171.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.170.0...v0.171.0
[0.170.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.169.0...v0.170.0
[0.169.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.168.0...v0.169.0
[0.168.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.167.0...v0.168.0
[0.167.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.166.0...v0.167.0
[0.166.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.165.0...v0.166.0
[0.165.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.164.0...v0.165.0
[0.164.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.163.0...v0.164.0
[0.163.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.162.0...v0.163.0
[0.162.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.161.0...v0.162.0
[0.161.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.160.0...v0.161.0
[0.160.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.159.0...v0.160.0
[0.159.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.158.1...v0.159.0
[0.158.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.158.0...v0.158.1
[0.158.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.157.0...v0.158.0
[0.157.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.155.0...v0.157.0
[0.155.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.154.1...v0.155.0
[0.154.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.154.0...v0.154.1
[0.154.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.153.0...v0.154.0
[0.153.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.152.0...v0.153.0
[0.152.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.151.0...v0.152.0
[0.151.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.150.0...v0.151.0
[0.150.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.149.2...v0.150.0
[0.149.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.149.1...v0.149.2
[0.149.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.149.0...v0.149.1
[0.149.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.148.1...v0.149.0
[0.148.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.148.0...v0.148.1
[0.148.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.147.0...v0.148.0
[0.147.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.146.1...v0.147.0
[0.146.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.146.0...v0.146.1
[0.146.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.145.0...v0.146.0
[0.145.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.144.1...v0.145.0
[0.144.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.144.0...v0.144.1
[0.144.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.143.0...v0.144.0
[0.143.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.142.0...v0.143.0
[0.142.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.141.0...v0.142.0
[0.141.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.140.0...v0.141.0
[0.140.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.139.1...v0.140.0
[0.139.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.139.0...v0.139.1
[0.139.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.138.0...v0.139.0
[0.138.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.137.0...v0.138.0
[0.137.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.136.0...v0.137.0
[0.136.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.135.0...v0.136.0
[0.135.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.134.0...v0.135.0
[0.134.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.133.1...v0.134.0
[0.133.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.133.0...v0.133.1
[0.133.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.132.0...v0.133.0
[0.132.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.131.0...v0.132.0
[0.131.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.130.0...v0.131.0
[0.130.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.129.0...v0.130.0
[0.129.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.128.0...v0.129.0
[0.128.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.127.0...v0.128.0
[0.127.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.126.0...v0.127.0
[0.126.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.125.0...v0.126.0
[0.125.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.124.0...v0.125.0
[0.124.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.123.0...v0.124.0
[0.123.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.122.0...v0.123.0
[0.122.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.121.1...v0.122.0
[0.121.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.121.0...v0.121.1
[0.121.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.120.0...v0.121.0
[0.120.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.119.0...v0.120.0
[0.119.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.118.0...v0.119.0
[0.118.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.117.0...v0.118.0
[0.117.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.116.1...v0.117.0
[0.116.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.115.2...v0.116.1
[0.115.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.115.1...v0.115.2
[0.115.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.115.0...v0.115.1
[0.115.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.114.0...v0.115.0
[0.114.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.113.0...v0.114.0
[0.113.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.112.1...v0.113.0
[0.112.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.112.0...v0.112.1
[0.112.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.111.0...v0.112.0
[0.111.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.110.1...v0.111.0
[0.110.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.110.0...v0.110.1
[0.110.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.109.0...v0.110.0
[0.109.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.108.0...v0.109.0
[0.108.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.107.0...v0.108.0
[0.107.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.106.0...v0.107.0
[0.106.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.105.0...v0.106.0
[0.105.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.104.0...v0.105.0
[0.104.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.103.0...v0.104.0
[0.103.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.102.0...v0.103.0
[0.102.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.101.0...v0.102.0
[0.101.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.100.0...v0.101.0
[0.100.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.99.0...v0.100.0
[0.99.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.98.0...v0.99.0
[0.98.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.97.0...v0.98.0
[0.97.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.96.0...v0.97.0
[0.96.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.95.0...v0.96.0
[0.95.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.94.0...v0.95.0
[0.94.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.93.0...v0.94.0
[0.93.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.92.0...v0.93.0
[0.92.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.91.0...v0.92.0
[0.91.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.90.0...v0.91.0
[0.90.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.89.0...v0.90.0
[0.89.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.88.0...v0.89.0
[0.88.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.87.0...v0.88.0
[0.87.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.86.3...v0.87.0
[0.86.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.86.2...v0.86.3
[0.86.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.86.1...v0.86.2
[0.86.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.86.0...v0.86.1
[0.86.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.85.0...v0.86.0
[0.85.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.84.0...v0.85.0
[0.84.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.83.0...v0.84.0
[0.83.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.82.0...v0.83.0
[0.82.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.81.1...v0.82.0
[0.81.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.81.0...v0.81.1
[0.81.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.80.1...v0.81.0
[0.80.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.80.0...v0.80.1
[0.80.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.79.1...v0.80.0
[0.79.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.79.0...v0.79.1
[0.79.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.78.0...v0.79.0
[0.78.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.77.0...v0.78.0
[0.77.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.76.0...v0.77.0
[0.76.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.75.0...v0.76.0
[0.75.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.74.0...v0.75.0
[0.74.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.73.0...v0.74.0
[0.73.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.72.0...v0.73.0
[0.72.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.69.0...v0.72.0
[0.69.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.68.0...v0.69.0
[0.68.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.67.6...v0.68.0
[0.67.6]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.67.5...v0.67.6
[0.67.5]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.67.4...v0.67.5
[0.67.4]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.67.2...v0.67.4
[0.67.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.67.1...v0.67.2
[0.67.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.66.1...v0.67.1
[0.66.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.66.0...v0.66.1
[0.66.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.65.1...v0.66.0
[0.65.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.65.0...v0.65.1
[0.65.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.64.0...v0.65.0
[0.64.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.63.0...v0.64.0
[0.63.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.62.4...v0.63.0
[0.62.4]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.62.3...v0.62.4
[0.62.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.62.2...v0.62.3
[0.62.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.62.1...v0.62.2
[0.62.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.62.0...v0.62.1
[0.62.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.61.0...v0.62.0
[0.61.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.60.0...v0.61.0
[0.60.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.59.0...v0.60.0
[0.59.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.58.1...v0.59.0
[0.58.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.58.0...v0.58.1
[0.58.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.57.0...v0.58.0
[0.57.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.56.0...v0.57.0
[0.56.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.55.0...v0.56.0
[0.55.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.54.0...v0.55.0
[0.54.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.53.0...v0.54.0
[0.53.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.52.0...v0.53.0
[0.52.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.51.0...v0.52.0
[0.51.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.50.0...v0.51.0
[0.50.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.49.0...v0.50.0
[0.49.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.48.0...v0.49.0
[0.48.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.47.0...v0.48.0
[0.47.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.46.0...v0.47.0
[0.46.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.45.0...v0.46.0
[0.45.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.44.0...v0.45.0
[0.44.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.43.1...v0.44.0
[0.43.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.43.0...v0.43.1
[0.43.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.42.0...v0.43.0
[0.42.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.41.0...v0.42.0
[0.41.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.40.0...v0.41.0
[0.40.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.39.0...v0.40.0
[0.39.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.38.0...v0.39.0
[0.38.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.37.0...v0.38.0
[0.37.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.36.0...v0.37.0
[0.36.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.35.0...v0.36.0
[0.35.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.34.0...v0.35.0
[0.34.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.33.0...v0.34.0
[0.33.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.32.1...v0.33.0
[0.32.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.32.0...v0.32.1
[0.32.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.31.0...v0.32.0
[0.31.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.30.0...v0.31.0
[0.30.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.29.0...v0.30.0
[0.29.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.28.0...v0.29.0
[0.28.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.27.0...v0.28.0
[0.27.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.26.0...v0.27.0
[0.26.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.25.0...v0.26.0
[0.25.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.24.1...v0.25.0
[0.24.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.24.0...v0.24.1
[0.24.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.23.0...v0.24.0
[0.23.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.20.0...v0.23.0
[0.20.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.19.0...v0.20.0
[0.19.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.18.2...v0.19.0
[0.18.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.18.0...v0.18.2
[0.18.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.17.3...v0.18.0
[0.17.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.17.2...v0.17.3
[0.17.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.17.1...v0.17.2
[0.17.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.17.0...v0.17.1
[0.17.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.16.4...v0.17.0
[0.16.4]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.16.3...v0.16.4
[0.16.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.16.2...v0.16.3
[0.16.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.16.1...v0.16.2
[0.16.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.15.1...v0.16.1
[0.15.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.15.0...v0.15.1
[0.15.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.14.5...v0.15.0
[0.14.5]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.14.4...v0.14.5
[0.14.4]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.14.3...v0.14.4
[0.14.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.14.2...v0.14.3
[0.14.2]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.14.0...v0.14.2
[0.14.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.13.3...v0.14.0
[0.13.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.13.1...v0.13.3
[0.13.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.13.0...v0.13.1
[0.13.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.12.3...v0.13.0
[0.12.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.12.0...v0.12.3
[0.12.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.10.5...v0.12.0
[0.10.5]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.10.4...v0.10.5
[0.10.4]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.10.3...v0.10.4
[0.10.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.10.1...v0.10.3
[0.10.1]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.9.4...v0.10.1
[0.9.4]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.9.3...v0.9.4
[0.9.3]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.8.0...v0.9.3
[0.8.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.6.0...v0.8.0
[0.6.0]: https://github.com/feel-flow/ff-dev-toolkit/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/feel-flow/ff-dev-toolkit/releases/tag/v0.5.0
