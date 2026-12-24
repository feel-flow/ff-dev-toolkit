

## スクリプトがやること

GitHub MCP等のraw fileは `finish.sh cleanup <PR> --github-input /absolute/index.json` で渡す（[入力契約](../../close-issue/references/merge-gate.md#github-file-input)）。必須不足はoperation/field付きrc2、OID等の削除guard不足は既存skip/PARTIAL。fileでもGit/lease/worktree判断は同じで、取得不能を成功へ補わない。

1. **未コミット変更ガード** — あれば中断してユーザーに分類判断を仰ぐ（`git restore` / `git clean` は実行しない）。常駐ツールが書き続けるパスは `FF_MERGE_CLEANUP_IGNORE_PATHS` で対象外にできる（下記）
2. **対象 PR の情報取得** — state / head / base / headRefOid / fork 判定。**MERGED でなければ破壊的処理の前に中断**（番号の打ち間違い対策）
3. **base ブランチ復帰 + 最新化** — `baseRefName` へ `git switch` し `fetch --prune` + `pull --ff-only`。PR のブランチか detached HEAD にあるメインのチェックアウトから起動し、別の clean な worktree が base を保持していれば、その worktree には触れず、自分を `origin/<base>` の detached HEAD へ切り替えて switch なし掃除モードで続ける（サマリーに、detach した事実と base へ戻すコマンドを出す）。自分か保持側が dirty なら何も変えずに中断する。`--detach-base-worktree` を付けた回だけ、保持側を同じ HEAD の detached へ退避して自分が base へ戻る（worktree と ignored ファイルは残る）
4. **対象 PR のリモートブランチ削除** — same-repo かつ open PR で head 再利用されていない場合に `--force-with-lease=<ref>:<期待OID>` で削除（照合と削除の間の push はサーバー側で原子的に拒否 = TOCTOU 対策）。push の前に `--dry-run` と同じ判定（`git ls-remote --exit-code`）で ref の実在と OID 一致を確かめ、ref が無い・OID が違う・照合できないときは削除 push を行わない（消えた ref への削除 push も pre-push hook を起動し、空の stdin のため consumer の「削除だけならスキップ」判定が効かずフルゲートが走る）。削除 push は `SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0` 付き（simple-git-hooks / husky の consumer のフルゲートを起動しない）。`FF_DELETE_PUSH_SKIP_HOOKS=0` のときだけこの代入を外し hook を残す（未設定と `1` は従来どおり。それ以外は削除の前に rc 1）。push が失敗したら、理由を問わず、push 先を `git ls-remote` で測り直す。無いと確かめた回だけ「既に存在しない」として続け、残っている回と測れない回は失敗（PARTIAL）にする（push を拒否され、別の OID へ進んでいた回は、競合としてスキップする）
5. **`[gone]` ローカルブランチ + 関連 worktree の削除** — worktree は既定で対象 PR の same-repo head ブランチと OID に限定し、同じマージ済み head・open PR での未使用・clean を確認する。範囲外の worktree はブランチとともに保全し、個別の cleanup で対象 PR を指定できる。端末から `merge-cleanup.sh --worktree-branch ブランチ名 PR番号` を直接実行すると、指定した `[gone]` worktree を追加候補にできる（完全一致・繰り返し可。マージ済み head の OID、open PR、ロック、作業状態のガードは適用する）。`--dry-run` にも同じ引数を渡す。削除コマンドが失敗した場合は worktree の登録と削除前にあったパスの状態を確認し、消失を検出したら報告する。worktree が保持していないブランチの `-D` は、(名前, ローカル OID) が same-repo MERGED PR の head と一致する場合、または同名 MERGED PR が一覧上で一意（same-repo・非 null OID）でローカル OID がその PR head の祖先であると確認できた場合のみ（PR head が手元になければ ref/FETCH_HEAD を変えずに OID 指定で取得して判定し、取得不能・複数 PR・fork PR・非祖先は保全）。マージ済みと機械確認できたエージェント worktree（`claude agent` ロック + 使い捨てパス `.review-results/` の untracked だけ）は unlock → 個別除去 → force なしの `git worktree remove` で片付ける
6. **削除した worktree のトランスクリプト回収** — jsonl の `cwd` 照合を通ったものだけを検証済み `tar.gz` へアーカイブしてから元を消す（既存の孤児は `/sweep-orphan-transcripts`）
7. **リモート取り残しのガード付き自動削除** — (名前, OID) が MERGED PR の head と一致 / fork 由来でない / 保護ブランチでない / open PR で未使用 の全ガードを通過したものだけ lease 付きで削除。ガード情報の取得に 1 つでも失敗したら削除しない（fail-closed）
8. **最終検証 + 結果サマリー** — 削除 / スキップ / 失敗を分類して報告

## 環境変数

| 変数 | 既定 | 用途 |
| --- | --- | --- |
| `FF_MERGE_CLEANUP_IGNORE_PATHS` | （空） | 未コミット変更ガードの対象外にするパス。`:` 区切りの git pathspec glob（`videos/**:.cache/**`）。効くのは「中断しても何も消えない」ガード（Step 1 / Step 3）だけで、worktree 削除前の clean 確認（Step 5）には効かない。空パターン・前後の空白は中断（fail-closed）。恒常的に dirty なリポジトリでは `.claude/settings.json` の `env` に書く |
| `FF_MERGE_CLEANUP_PROTECT_BRANCHES` | `release/*` | 追加の保護パターン（`:` 区切り glob。`none` で追加なし）。`develop` / `main` / `master` / `staging/*` はハードコードで設定でも外せない。空パターン・前後や途中の空白・文字クラス `[...]` は中断（fail-closed）。`,` はブランチ名に使えるので拒まず、`--dry-run` がどのブランチにも一致しないパターンを名指しする。残したいブランチは今の指定に `:` で足す（例: `release/*:feature/keep`） |
| `FF_MERGE_CLEANUP_MERGED_PR_LIMIT` | 1000 | Step 7 の照合上限。上限到達は「これより古い MERGED PR は照合対象外」とログに出る |
| `GIT_HTTP_LOW_SPEED_TIME` | 60 | git の通信（push / fetch / pull / ls-remote）で、応答が無いまま待つ秒数の上限（git 自身の環境変数。1〜99999。ほかの値は警告して 60。git の設定の `http.lowSpeedTime` より優先する）。通信 1 回ごとの上限で、続く通信もすべて止まれば、その回数ぶん待つ。通信がほぼ止まっている時間（1 秒に 1 バイト未満）だけを数えるので、pre-push hook の実行時間は含まない。SSH では、接続が途切れたときに同じ秒数（4 で割り切れない値は次の 4 の倍数）で終わる（接続が生きたまま相手の git だけが止まったとき、`ControlMaster` で接続を使い回しているとき、ssh のコマンドを自分で決めている場合は対象外）。接続の確立は、TCP は OS の時間切れ、HTTPS の TLS は最長 300 秒まで待つ。GitHub CLI には効かない |
| `FF_MERGE_CLEANUP_TRANSCRIPTS` | `archive` | `off` で回収を無効化。それ以外の値はエラーとして報告（黙って無効化しない） |
| `FF_MERGE_CLEANUP_PROJECTS_DIR` / `FF_MERGE_CLEANUP_TRANSCRIPT_ARCHIVE_DIR` | `<config>/projects` / `<config>/transcript-archives` | 走査対象・アーカイブ先の上書き（`<config>` は `CLAUDE_CONFIG_DIR`、未設定なら `~/.claude`） |
