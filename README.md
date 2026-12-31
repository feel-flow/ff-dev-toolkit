# ff-dev-toolkit

AI仕様駆動開発（AI-SDD）の公式実装となる Claude Code / Codex プラグイン。ドキュメント初期化から開発進行のゲート管理・影響度評価・クロスモデルレビュー・ナレッジ蓄積までを、Skills / MCP サーバーの組み合わせで統制します。

書籍『AI仕様駆動開発 公式ガイド』第3部（公式実装リファレンス）の対象実装です。方法論そのもの（コア7文書スキーマ・原則）は [ai-spec-driven-development](https://github.com/feel-flow/ai-spec-driven-development) を参照してください。

## AI仕様駆動開発2.0の入口

`asdd-init` で目的・完成条件・市民開発／開発者向けの進め方を合意する。必要な文書だけを生成し、共通MASTERへの薄い入口としてAGENTS.mdを置く。日常作業は `asdd-work`、再設定や整合確認は `asdd-init` を使う。

`.asdd/config.json` を正本とし、新規構成はACE・自動振り返りを初期無効にする。複数AIレビュー・Hook・CIも個別に選ぶ。設定のない既存プロジェクトは従来動作を維持する。ただし、`.asdd/config.json` がなく生成管理情報（`.asdd/managed.json` または `.asdd/apply.lock`）だけが残る状態は設定なしではない。v0.155.0 以降は移行の中断か取り消し漏れとして不正設定に扱い、`asdd-init --check` は非0で終了して復旧方法を示し、任意Hookは診断を出して停止する（旧版との違いと復旧は[移行ガイド §4](https://github.com/feel-flow/ai-spec-driven-development/blob/develop/docs/ASDD_2_0_MIGRATION.md#4-日常利用再設定復旧)）。

無効な機能は催促せず、「初期構築が完了」「実装可能」「利用・公開可能」「配布・公開完了」を区別して報告する。配布しない構成では「配布・公開完了」を判定しない。

## インストール

```bash
# マーケットプレイスを登録
claude plugin marketplace add feel-flow/ff-dev-toolkit

# プラグインをインストール
claude plugin install ff-dev-toolkit@ff-dev-toolkit
```

### 公式の一覧から入れる（掲載後）

Claude の一覧と、ChatGPT / Codex の一覧への掲載を準備しています。掲載後は、marketplace を登録しなくても、一覧で「ff-dev-toolkit」を探して入れられます。掲載されるまでは、この節の上と下にある marketplace の手順を使ってください。

| 入れ方 | スキル | フック | 文書検索の MCP（spec-docs） |
| --- | --- | --- | --- |
| marketplace（Claude Code） | あり | あり | あり |
| marketplace（Codex CLI） | あり | `ff-dev-hooks` も入れるとあり | あり |
| Claude の一覧 | あり | あり | あり |
| ChatGPT / Codex の一覧 | あり | なし | なし |

- **ChatGPT / Codex の一覧の版はスキルだけです。** 自動で動くものは無く、危ないコマンドを止めるガードも、マージ後の振り返りの催促も付きません。全部入りで使うときは、次の「Codex CLI での導入」の手順で入れてください
- **すでに marketplace から入れている人は、一覧から入れ直す必要はありません。** 同じプラグインは片方だけにしてください。Claude の一覧から入れた分は、Claude Code には `ff-dev-toolkit@synced` という名前で届きます。ターミナルでは marketplace の分が読み込まれ、`@synced` の分は「読み込んでいない」と報告されます。`@synced` の分を止めるには `claude plugin disable ff-dev-toolkit@synced` を実行します
- Codex では、一覧の版と marketplace の版を同時に入れたときの動きを確かめていません。切り替えるときは、先に入っている方を外してください

### Codex CLI での導入（`ff-dev-hooks` 分離構成）

Codex CLI 0.179.0 はフック承認時にプラグイン同梱内容のハッシュを照合するため、本体（`ff-dev-toolkit`）のスキル・文書だけの更新で再承認が発生しないよう、Codex 向けフックと実行時依存一式は独立プラグイン `ff-dev-hooks` へ分離しています（本体側の `hooks/hooks.codex.json` は自動フォールバック防止の空定義です）。

```bash
# マーケットプレイスを登録
codex plugin marketplace add feel-flow/ff-dev-toolkit

# 本体とフックプラグインを導入（初回起動時に ff-dev-hooks を標準の承認手順で承認）
codex plugin add ff-dev-toolkit@ff-dev-toolkit
codex plugin add ff-dev-hooks@ff-dev-toolkit

# 構成診断（read-only）
bash <ff-dev-toolkit のパス>/scripts/check-codex-hooks-setup.sh
```

`ff-dev-hooks` 1.0.x と組み合わせて使えるのは、フックを分離した `ff-dev-toolkit` です。公開版では 4.4.0 以降・5.0.0 未満が該当します。それより前の公開版はフックを分離する前の版です。たとえば 2.8.1〜4.2.1 は Codex 向けのフック定義を本体に持つので、`ff-dev-hooks` と一緒に入れるとフックが二重に登録されます。診断が照合する範囲（`>=4.2.1 <5.0.0`）の説明と、旧版からの移行・切り戻しの手順は `plugins/ff-dev-hooks/README.md` を参照してください。

### Google Antigravity での導入

Google Antigravity（`AGENTS.md` / `.agents/skills/` / stdio MCP）では、同梱スクリプト（要 `jq`）で `~/.gemini/config/plugins/ff-dev-toolkit/` へネイティブ構成（対応メタデータのみの `plugin.json`・`skills` symlink・バンドル済み `plugins/ff-dev-toolkit/mcp/dist/index.js` を実体物理パスで指し `ff-dev-toolkit-spec-docs` へ名前空間化した `mcp_config.json`）と `hooks.json`（双方向シム `plugins/ff-dev-toolkit/scripts/antigravity/hook-shim.sh` 経由および Antigravity `transcript.jsonl` 振り返り対応）を展開します。詳細ガイド（アンインストール手順含む）は [USING_WITH_ANTIGRAVITY.md](USING_WITH_ANTIGRAVITY.md) を参照してください。

```bash
# 推奨: GitHub 管理クローンから展開（以後の自動更新対象に登録）
bash plugins/ff-dev-toolkit/scripts/antigravity/sync-plugins.sh \
  --repo feel-flow/ff-dev-toolkit \
  --project-root <対象プロジェクト>

# hooks.json を展開（管理クローン上のスクリプトから実行して自動更新を有効化）
bash "${HOME}/.config/ff-dev-toolkit/antigravity/repos/feel-flow__ff-dev-toolkit/plugins/ff-dev-toolkit/scripts/antigravity/sync-hooks.sh"

# 整合確認のみ（差分・リンク切れがあれば終了コード 1）
bash "${HOME}/.config/ff-dev-toolkit/antigravity/repos/feel-flow__ff-dev-toolkit/plugins/ff-dev-toolkit/scripts/antigravity/sync-plugins.sh" \
  --repo feel-flow/ff-dev-toolkit --project-root <対象プロジェクト> --check
bash "${HOME}/.config/ff-dev-toolkit/antigravity/repos/feel-flow__ff-dev-toolkit/plugins/ff-dev-toolkit/scripts/antigravity/sync-hooks.sh" --check
```

`SessionStart` の `auto-update-marketplace.sh` は `hook-shim.sh --async` 経由で `plugins/ff-dev-toolkit/scripts/antigravity/auto-update.sh --hook` を切り離し実行し、クリーンな既定ブランチの管理クローンを 1 日 1 回 `--ff-only` 更新してプラグインと既存の `hooks.json` を再同期します。`SubagentStart` / `SubagentStop` / `PermissionDenied` と `SessionStart` 以外の `async: true` ハンドラは Antigravity `hooks.json` スキーマ未対応のためスキップされます。`sync-hooks.sh` 未展開の場合は `/retrospective` を明示起動してください。

### 組織のプラグインディレクトリ（GitHubから同期）で配布する場合

Claude（Web / デスクトップ）の管理画面にある「GitHubから同期」は、**Private / Internal リポジトリのみ**が同期対象です（2026年7月時点。最新の挙動は同ダイアログの注意書きを確認してください）。本リポジトリは Public のため、組織のプラグインディレクトリの同期元として登録できません。

- **個人利用**: 上記の CLI インストールをそのまま使ってください（Public リポジトリのため認証は不要です）
- **組織配布**: 本リポジトリを組織の Private リポジトリとして複製（ミラー）し、そのリポジトリを「GitHubから同期」に指定してください。GitHub では Public リポジトリを Private にフォークできないため、フォークではなく [Import repository](https://github.com/new/import) や `git clone --bare` + `git push --mirror` で複製します。複製後は、本リポジトリの更新を随時ミラーへ反映してください

## 収録内容

### Skills（31）

| スキル | 用途 |
|---|---|
| `spec-driven` | 仕様駆動開発のゲート管理。5ゲート（G0〜G4: 要件→仕様→計画→実装→検証）の通過条件を管理し、ドキュメント先・コード後の開発順序を統制する |
| `harness-review` | エージェントハーネス設計のレビュー。アンチパターンカタログと観点チェックリストに基づく設計評価 |
| `out-of-scope-issue` | スコープ外の発見を `YAGNI（対応も Issue 化もしない）→ 軽微ならインライン修正 → Issue 化` の順で判定。Issue 化前に類似 Issue を検索し、同じ完了条件ならコメントで集約。本文 AC は明示許可と競合確認がある場合だけ最小追記し、独立する場合だけ関連 Issue を作成 |
| `check-plugin-versions` | GitHub・Claude Code 登録・Desktop セッションの版を読み取り専用で照合。更新ありと確認不可を区別する |
| `gh-auth-doctor` | gh の 401 / 未ログインに当たったとき、文脈ごと（Windows ではこのシェル・PowerShell・WSL、Mac / Linux では 1 つ）に `gh api user` で認証を測り、壊れている文脈にだけ復旧手順を出す。このシェルは device flow でコードを提示して直す。作業に要る権限（OAuth スコープ）を渡すと、足りているかも診断し、承認を取って足す。ログアウトは案内しない |
| `workflow-doctor` | 導入先の入口規範（CLAUDE.md / AGENTS.md / .cursor / グローバル CLAUDE.md / Stop hook）が out-of-scope-issue の判定順（YAGNI → インライン → 既存 bundle へ追記 → bundle 単位で新規）を上書きしていないかを read-only で検査。旧文言・節の必須語・bundle の受け皿・ラベル・親無し Issue・作業ツリーに残る CRLF を重大度付きで報告し、置換案を印字する（--fix は持たない） |
| `removal-sweep` | 撤去（機能・設定・UI 要素の削除）PR の残存参照を 3 系統（識別子 / 表示文言 / 構造セレクタ・モック応答）で走査するチェックリスト。E2E がデプロイ済み成果物を指す構成の警告を含む |

以下のワークフロースキルのうち 14 件は v0.15.0 で旧 Commands から Agent Skills 標準へ移行したもので、残りはその後に追加しました（`/ace-refine` は v0.18.0）。Claude Code では `/ff-dev-toolkit:<name>`、Codex では `$ff-dev-toolkit:<name>`、両方で自然文による自動発火を利用できます。

| ワークフロースキル | 用途 |
|---|---|
| `/asdd-init` | AI仕様駆動開発2.0の対話型セットアップ。市民開発／開発者向け、文書・AI設定・任意機能を合意し、差分再設定と `--check` に対応 |
| `/asdd-work` | 依頼・再開・状況確認を業務の言葉で進め、合意したIssue・成果物の履歴を記録 |
| `/init-docs` | AI仕様駆動開発のコア7文書 + 拡張フォルダ構造を初期化 |
| `/validate-docs` | ドキュメント構造の検証（必須3文書、残る4文書は未作成なら N/A） |
| `/assess-impact` | 変更の影響度評価 |
| `/create-issue` | 仕様バリデーション付き Issue 作成（種別・優先度ラベルは実在確認のうえ付与） |
| `/refine-issue` | 既存 Issue の仕様精緻化 |
| `/pre-commit-check` | コミット前チェック（秘密情報の混入の検査を含む） |
| `/verify-gate` | 「品質ゲートを回して」で、差分に秘密情報が無いことを確かめてから、対応プロジェクトの `pnpm verify:gate` に読み込んだ toolkit のパスを渡し、HEAD の記録を確認 |
| `/close-issue` | マージ直前の AC 照合ゲート（チェックボックス更新 + 完了報告コメント） |
| `/merge-cleanup` | PR マージ後のクリーンアップ一括実行（base ブランチ復帰・[gone] ブランチ / worktree 削除・リモート取り残しのガード付き自動削除） |
| `/sweep-orphan-transcripts` | 既存の孤児 Claude Code トランスクリプトの一覧・アーカイブ回収（既定 dry-run、`--apply` で実行） |
| `/setup-github-labels` | 推奨ラベル構成の冪等セットアップ（不足分だけ作成・既存ラベルは変更しない・照会を信用できなければ 1 件も作成せず停止） |
| `/ace-setup` | ACE（Agentic Context Engineering）フレームワークのセットアップ |
| `/ace-curate` | マージ済み PR から原則から推論で導けない知見（A〜D の B / C）がある回だけ抽出・プレイブック追記 |
| `/ace-refine` | ACE Playbook の定期整理（stale アーカイブ・長大エントリ圧縮・重複統合）。dry-run → 承認 → 適用の 3 フェーズで原文を保全する |
| `/retrospective` | ワークフローチェーン末尾（既定: `/merge-cleanup` → `/retrospective`。B / C 知見がある PR だけ前に `/ace-curate`）のセッション振り返り。対応ホストでは UserPromptSubmit で応答前に注入し、Stop hook は実行漏れ時だけ継続する（`RETROSPECTIVE_MODE=ask\|off` で制御）。実測した手戻り・無駄時間・Keep・過剰動作を作業中リポジトリの観測台帳（無ければテンプレートから作成）へ記録し（ツールキット自体の観測は、開発元のリポジトリへ書き込める環境でだけ開発元の台帳へ）、閾値に到達した再発からプロセス/ツール改善を最大 3 件提案（該当なしなら 1 行報告）。起票は同一 private 確認済み repo では既定で自動実行する（`RETROSPECTIVE_FILING=ask` で承認待ち式）。外部・公開・未確認の送り先は完成本文・送信先・公開範囲の承認後に書き込む（外部公開の承認境界） |
| `/knowledge-lookup` | ACE Playbook と観測台帳（`docs/08-knowledge/OBSERVATIONS.md`）を同じキーワードで 1 回引き、状態（ACE の active / deprecated / archived、台帳の active / promoted / mitigated / archived）で切り分けて返す読み出し器。着手前の参照と `/retrospective` の promoted × open 突き合わせ（`--promoted-open`）に使う。書き込みはしない |
| `/observation-refine` | 観測台帳の定期整理（既存 Issue への紐付け・同じ主張の統合・stale の archive・定着済み Keep の `mitigated` 化）。dry-run → 承認 → 適用の 3 フェーズで、観測履歴は消さず状態移行として追記する |
| `/init-agents-md` | 共通入口 `AGENTS.md` の作成・整備（必要時 Copilot / Multi-CLI 設定含む） |
| `/long-run` | 複数の Issue を先にまとめて決め、寝ている間に続けて進める（Claude Code だけ）。関連する Issue を PR 単位に束ね、質問を推奨案つきで一度に聞き、`/goal` に渡す文を作る。任せる範囲の既定は「PR まで」で、朝に結果と質問を一覧で返す |
| `/multi-explore` | マルチAI CLI による並列探索 |
| `/multi-implement` | マルチAI CLI による並列実装 |
| `/multi-review` | マルチAI CLI による並列レビュー |

> **スキル未解決時のフォールバック**: チェーンのスキルが `Unknown skill` で解決できない場合、まず名前を疑う — セッションの利用可能スキル一覧をキーワードで検索して実名を確認し、プレフィックス付き（`<プラグイン名>:<スキル名>`）と無しの両方を試す（両者は別名として共存しうる）。`ListSkills` が返すのは claude.ai 側の別レジストリであり、その空振りを不在の根拠にしない。一覧にも無い場合（インストール済みプラグインが該当スキルの追加より古い）は、プラグインを更新するか、インストール済みプラグインの `skills/<スキル名>/SKILL.md` を直接 Read して手順に従う。それでも解決しない場合は、リポジトリ内の実体（`plugins/<プラグイン名>/skills/<スキル名>/SKILL.md`）とインストール済みプラグインディレクトリの中身を突き合わせる — プラグインが複数ディレクトリへ分割インストールされ、一部スキルが当該セッションのレジストリに載っていないことがある。その場合はリポジトリ側の SKILL.md を読んで手順に従う（スキルが存在しないと結論しない）。

### MCP サーバー（spec-docs）

対象プロジェクトの `docs/` ツリーを検索・参照する 6 ツール: `search` / `extract_section` / `glossary_lookup` / `list_docs` / `spec_lookup` / `spec_search`

Codex CLI で文書検索を使うには、対象プロジェクトのルートで `SPEC_DOCS_PROJECT_ROOT="$PWD" codex` を実行します。`codex exec` でも同じ環境変数を設定します。

### その他

- `docs-template/` — コア7文書 + 拡張フォルダのテンプレート一式
- `scripts/` — マルチAI CLI オーケストレーション用スクリプト
- `hooks/` — 更新通知・スキル実体ドリフト検査・自動振り返り・工数の実測記録・決定木（経路判定と葉の到達記録）・Bash ガードのフック（下記）

### プラグインバージョン検査（読み取り専用）

`/ff-dev-toolkit:check-plugin-versions` で、GitHub の `plugin.json` と Claude Code の登録・Claude Desktop の保存済みセッションを比較する。bash 3.2 以降、jq、gh が必要。参照先は `known_marketplaces.json` から解決し、明示 ref/sha は尊重する（固定 ref は default branch の最新を意味しない）。版宣言がない場合は commit の祖先関係で判断し、アクセスできない対象は「確認不可」として残す。更新は実行しない。

Desktop の旧版はローカルの自動更新では解消しないため、Desktop でプラグインを再登録し、新しいセッションで再検査する。保存されたセッションと現在実行中のセッションは区別する。**自己言及の限界**: 古い検査器は自分自身の最新性を保証できない。最新の検査器を使える外部 CLI セッションから Desktop スナップショットを調べる必要がある。既存のリリースタグ更新通知とは独立した検査である。

直接実行する場合は、読み込んだプラグインの `scripts/check-plugin-versions.sh --json` を bash で実行する。終了コード 0 は更新ありを含む検査完了、2 は確認不可を含む部分結果、1 は起動エラー。Codex からも実行できるが、検査対象は Claude の登録形式であり Codex の登録は含まない。

### hook を止める宣言と 1 回だけ通す承認

下の各 hook のガード・通知・記録は、利用者が書く 2 種類の宣言で止めたり通したりできます。

**止める宣言（SKIP）** — 1 つの環境変数 `FF_DEV_TOOLKIT_SKIP` に、下の表の鍵をカンマで並べて書きます。ホストの env 設定（Claude Code なら settings.json の `env`）・shell の rc・CI の環境に置き、そのセッションの間ずっと効きます。

```bash
export FF_DEV_TOOLKIT_SKIP=update-check,wsl-notice
```

- 値は小文字・数字・`-` の鍵をカンマで区切った形だけを受け付けます。空白区切り・大文字・空の要素（`a,,b`）・前後のカンマを含む値は、値全体を未設定として扱います（ガードは効いたまま）
- 表に無い鍵（打ち間違い）は何も止めません。すべてを止める鍵（`all`）はありません
- 「包含」の列の鍵は、その行の鍵で併せて止まります（例: `zsh-glob` は `zsh-expansion` も止める）

| 鍵 | 止めるもの | 包含 |
| --- | --- | --- |
| `agents-md` | 共通入口 `AGENTS.md` 不在・`CLAUDE.md` 隠蔽の起動時案内（`hooks/check-agents-md.sh`） | - |
| `auto-update` | マーケットプレイス自動更新（`hooks/auto-update-marketplace.sh`） | - |
| `background-cwd` | cwd ガード（`hooks/guard-background-cwd.sh`） | - |
| `branch-name` | ブランチ命名規約ガード（`hooks/guard-branch-name.sh`） | - |
| `checkout` | 未コミット変更ガード（`hooks/guard-checkout-restore.sh`） | `discard-uncommitted` |
| `codex-auto-update` | `/multi-*` の dispatch 前の codex-cli の自動更新（`scripts/lib/multi-agent-codex-update.sh`） | - |
| `commit-identity` | 定型コミットを作るスクリプトの、検査用の合成 git identity の検査（`scripts/lib/commit-identity-functions.sh`） | - |
| `credential-output` | 認証設定の表示ガード（`hooks/guard-credential-output.sh`） | - |
| `decision-tree` | 決定木の経路判定と葉の到達記録（`hooks/decision-tree.sh`） | - |
| `default-branch-commit` | 既定ブランチ上の git commit ガード（`hooks/guard-default-branch-commit.sh`） | - |
| `effort-actual` | 工数実績未記入マージガード（`hooks/guard-effort-actual.sh`） | - |
| `effort-metrics` | 工数の実測記録（`hooks/record-effort-wallclock.sh`・`hooks/record-instruction-bytes.sh`・`scripts/record-gate-minutes.sh`） | - |
| `exit-code` | 終了コード誤読ガード（`hooks/guard-exit-code.sh`） | `timeout`・`unbounded-wait`・`rg-stdin` |
| `gate-in-flight` | 全件ゲート走行中の作業ツリーへの書き込みガード（`hooks/guard-gate-in-flight.sh`） | - |
| `issue-assign` | 着手時の自己アサインガード（`hooks/guard-issue-assign.sh`） | - |
| `issue-collision` | 同じ番号のブランチ作成と PR 作成のガード（`hooks/guard-issue-collision.sh`） | - |
| `issue-label` | 起票ラベル契約ガード（`hooks/guard-issue-labels.sh`） | - |
| `literal-write` | literal-write ガード（`hooks/guard-literal-write.sh`） | - |
| `long-gate-background` | 委譲先の background ガード（`hooks/guard-long-gate-background.sh`） | - |
| `merge-closing` | squash closing keyword ガード（`hooks/guard-merge-closing-keyword.sh`） | - |
| `merge-wrapper` | マージラッパー強制ガード（`hooks/guard-merge-wrapper.sh`） | - |
| `pr-followup` | PR フォローアップ宣言ガードと Draft PR の検出（`hooks/guard-pr-followup.sh`） | `pr-draft` |
| `review-in-flight` | レビュー走行中の編集の凍結（`hooks/guard-review-in-flight.sh`） | `review-lock`・`review-round` |
| `review-roster-check` | レビュアー名簿ドリフト検査（`hooks/check-review-roster-drift.sh`） | - |
| `skill-drift-check` | スキル実体ドリフト検査（`hooks/check-skill-drift.sh`） | - |
| `sub-issue-id` | sub-issues integer フィールドガード（`hooks/guard-sub-issue-id.sh`） | - |
| `update-check` | 更新通知（`hooks/check-update.sh`） | - |
| `wsl-notice` | Windows（Git Bash）での WSL 案内（`hooks/check-update.sh`） | - |
| `wsl-pathconv` | WSL への POSIX パス引数変換ガード（`hooks/guard-wsl-shell.sh` の `/` 始まり引数検出） | - |
| `wsl-shell` | WSL シェル本文ガード（`hooks/guard-wsl-shell.sh` 全体） | `wsl-pathconv` |
| `zsh-expansion` | zsh 展開ガード（`hooks/guard-zsh-glob.sh` の追加検出） | - |
| `zsh-glob` | zsh 未引用 glob ガード（`hooks/guard-zsh-glob.sh` 全体） | `zsh-expansion` |

包含は表の hook の中だけで効きます。`review-in-flight` は `scripts/multi-agent.sh` のレビュー巡回の上限を止めません。

**1 回だけ通す承認（ACK）** — `FF_` + 鍵を大文字・`_` 区切りにしたもの + `_ACK` の名前を `=1` で書き、その呼び出しだけを通します（例 `FF_ZSH_GLOB_ACK=1`）。置き場所（コマンドの先頭・区間の先頭・hook のプロセス環境）は ACK ごとに決まっていて、各 hook の説明と停止文が示します。

- `FF_DISCARD_UNCOMMITTED_ACK=1` — 未コミット変更ガードで、意図して変更を破棄する `git checkout` / `git restore` の先頭に付けます
- `FF_GATE_IN_FLIGHT_ACK=1` — 全件ゲート走行中の凍結で、その書き込みだけを通します。Bash では書き込みを含む区間の先頭に付け、Bash 以外のツールでは hook のプロセス環境で渡します
- `FF_ISSUE_LABEL_ACK=1` — 起票ラベル契約ガードで、ラベルの欠けた `gh issue create` の先頭に付けます
- `FF_REVIEW_LOCK_ACK=1` — レビュー走行中の凍結で、その書き込みだけを通します。Bash では書き込みを含む区間の先頭に付け、Bash 以外のツールでは hook のプロセス環境で渡します
- 名前の変わらない ACK: `FF_BRANCH_NAME_ACK` / `FF_CREDENTIAL_OUTPUT_ACK` / `FF_DEFAULT_BRANCH_COMMIT_ACK` / `FF_EFFORT_ACTUAL_ACK` / `FF_EXIT_CODE_ACK` / `FF_ISSUE_ASSIGN_ACK` / `FF_ISSUE_COLLISION_ACK` / `FF_LITERAL_WRITE_ACK` / `FF_LONG_GATE_BACKGROUND_ACK` / `FF_MERGE_CLOSING_ACK` / `FF_MERGE_WRAPPER_ACK` / `FF_PR_DRAFT_ACK` / `FF_REVIEW_ROUND_ACK` / `FF_RG_STDIN_ACK` / `FF_SHELL_SAVE_ACK` / `FF_SUB_ISSUE_ID_ACK` / `FF_TIMEOUT_ACK` / `FF_UNBOUNDED_WAIT_ACK` / `FF_WSL_PATHCONV_ACK` / `FF_WSL_SHELL_ACK` / `FF_ZSH_EXPANSION_ACK` / `FF_ZSH_GLOB_ACK`

この形にまとめる前の個別の名前（旧名）は、もう読みません。ガードと通知を止めていた旧名は効かず、そのガードと通知は動きます。副作用のある 4 つの鍵（`auto-update` / `codex-auto-update` / `effort-metrics` / `decision-tree`）だけは、旧名の値が空でなければ（`0` でも）その処理を止めたままにします（旧名で止めていた更新や記録が黙って動き出さないため）。hooks が発火するホスト（Claude Code など）では、旧名が環境に残っているとセッション開始時に毎回、置き換えを通知します。旧名と新しい書き方の対応表は、同梱の `PUBLIC-SURFACE.md` の「破壊的変更の記録」と CHANGELOG にあります。

### 更新通知

セッション開始時に本リポジトリの最新リリースタグを確認し、新しいバージョンが公開されていれば通知します（更新コマンドは通知に表示されます）。同じ組み合わせ（使っている版 × 公開されている版）についての通知は 1 日に一度までで、**更新するまで日をまたぐたびに届きます**。更新すれば止まり、さらに新しい版が出れば間隔を待たずに通知します。

- チェック成功の結果は 24 時間キャッシュされます。オフライン時や取得失敗時は何もせず黙ってスキップし（セッション起動を妨げません）、1 時間後に再試行します
- 通知の間隔は環境変数 `FF_DEV_TOOLKIT_UPDATE_TTL_NOTIFIED`（秒・既定 86400）で変更できます。0 を指定すると毎セッション通知します
- 通知を止めたい場合は環境変数 `FF_DEV_TOOLKIT_SKIP=update-check` を設定してください

### Windows（Git Bash）での WSL 案内

Windows の Git Bash 上で Claude Code を使っていると、セッション開始時に WSL での利用をすすめる案内を 1 日 1 回表示します。Git Bash ではプロセスの起動が遅く hook の所要時間が長くなり、symlink やパス表記の違いで一部の検査が成立しないためです。WSL（Ubuntu など）の中で `claude` を起動し、リポジトリを WSL のファイルシステムへ clone して使うと、Linux / macOS と同じ条件で動きます。

- Linux / macOS / WSL の中では何も表示せず、判定のために外部プロセスを起動しません
- WSL の PATH には既定で Windows 側の PATH が足されるため、Windows 版の CLI が見えて判定が揺れることがあります。`/etc/wsl.conf` の `[interop]` に `appendWindowsPath=false` を書くと外せます
- 案内を止めたい場合は環境変数 `FF_DEV_TOOLKIT_SKIP=wsl-notice` を設定してください

### マーケットプレイス自動更新

セッション開始時に、登録済みマーケットプレイスの更新（`claude plugin marketplace update` 引数なし）と、`ff-dev-toolkit` と同じマーケットプレイスに属する導入済みプラグイン全体の本体更新を、バックグラウンド（async）で自動実行します。サードパーティマーケットプレイスは既定では自動更新されないため、この hook を含む版へ一度更新すれば、以降は各自の `autoUpdate` 設定に依存せず同じマーケットプレイスのプラグイン一式が最新へ追従します。

- 更新対象は、導入済みの `ff-dev-toolkit@<marketplace>` に現れるマーケットプレイス名の集合に属する導入済みプラグイン全体です。別のマーケットプレイスのプラグインおよび claude.ai 同期（`scope=synced` / `@synced`）・ビルトイン（`@builtin`）のプラグインは本体更新の対象外です
- 実行は 1 日 1 回に間引かれます。`claude` CLI が無い環境・オフライン・途中のプラグイン更新失敗でもセッション起動を妨げません（fail-silent）
- Google Antigravity で `--repo` 指定の `sync-plugins.sh` と `sync-hooks.sh` を展開している場合も、`SessionStart` の `--async` シム経由で `scripts/antigravity/auto-update.sh --hook` が 1 日 1 回管理クローンを `--ff-only` 更新し、プラグインと既存の `hooks.json` を自動再同期します（次回セッションから反映）
- 本体更新の登録 ID（`プラグイン名@marketplace名` 形式）と scope は `claude plugin list --json` から解決するため、導入経路によるマーケットプレイス登録名の違いを吸収します（`jq` 不在時は plain 出力から同じマーケットプレイスの ID を拾い既定 scope で更新します）
- 反映は次回以降のセッション起動時です（Claude Code の仕様）
- 止めたい場合は環境変数 `FF_DEV_TOOLKIT_SKIP=auto-update` を設定してください

### スキル実体ドリフト検査

`plugins/<plugin>/skills/` を持つチェックアウト（開発元の marketplace モノレポ）でセッションを開始すると、インストール済みの実体とリポジトリのスキル集合を照合します。配布リポジトリのルート直下 `skills/` レイアウトでは照合対象外として無音です。

- リポジトリにあるスキルがどのインストール実体にも無い場合、またはユニーク version が 2 以上の cache が併存している場合に通知します
- スキル集合が一致し version が 1 種類なら無音です。同一 version の cache と marketplace checkout が並ぶのは通常構成です。version 差だけの 1 実体は上の更新通知に任せます
- インストール実体を 1 つも見つけられないときは「検出不能」と報告し、セッションは止めません
- 古い cache は自動削除しません。`claude plugin marketplace update`（引数なし）→ `claude plugin list` で登録 ID（`プラグイン名@marketplace名` 形式）を確認 → `claude plugin update <確認した ID>` → Claude Code の再起動、の順で追従し、**再起動の後に**通知の古い version ディレクトリだけを手動で削除してください（素の名前を渡すと `Plugin not found` で失敗します）。hook はセッション中ずっと起動時に読み込んだディスク実体を参照するため、再起動より前に削除すると稼働中セッションの hook が壊れます。稼働中の別セッションがロードしている version も削除しないでください。再起動しても既存の会話を再開すると古いスナップショットへ再接続されるため、新しい会話を開始してください。marketplace checkout は消さないでください
- 通知を止めたい場合は環境変数 `FF_DEV_TOOLKIT_SKIP=skill-drift-check` を設定してください

### レビュアー名簿ドリフト検査

レビュー走行中の編集を凍結する hook は、レーンを取るレビュアーの種別を**列挙**で持っています（`FF_REVIEW_SUBAGENT_LOCK_TYPES` の既定値）。列挙先の実体は別プラグインのレビュアー群なので、そちらにレビュアーが増えても列挙は自動では追随しません。セッション開始時に、その列挙とホストに在るレビュアー実体を突き合わせます。

- 名簿に足すべきレビュアー・実体から消えたレビュアーがあるときに通知します。名簿から落ちたレビュアーはレーンを取らないため、そのレビュアーが動いている間は編集の凍結が効きません
- レビュアー実体を 1 つも見つけられない環境（当該プラグイン未導入）と、名簿が実体と一致している場合は無音です
- 突き合わせが成立しない場合（ディレクトリを列挙できない・実体が 0 件・名簿を抽出できない等）は「一致」ではなく**判定不能**として報告します
- 同じプラグインの版違いの写しが併存する環境では、最新版（版を読み取れないときは写し全体の和集合）を 1 つの判定へ畳みます。写しを独立に突き合わせると、名簿を正しく直したあとも古い写しが通知を出し続けるためです
- 本検査が読むのは**同梱の既定値だけ**です。`FF_REVIEW_SUBAGENT_LOCK_TYPES` で名簿を上書きして実行時の取りこぼしを直しても判定は変わらないため、その場合は下の環境変数も併せて設定してください
- 通知を止めたい場合は環境変数 `FF_DEV_TOOLKIT_SKIP=review-roster-check` を設定してください

### 自動振り返り

対応ホストでは、`UserPromptSubmit` hook が `/retrospective` の実行契約を応答前に注入し、通常時は最初の応答内で振り返りを完了する。応答終了時の `Stop` hook は結果が無い実行漏れ時だけ 1 回継続する。継続後はホストの `stop_hook_active` と最終応答の振り返り結果で再入を止めるため、永続 marker は作らない。

- ASDD 2.0では `hooks` と `retrospective` の両方がtrueの場合だけ動く。設定なしの従来環境では既定は自動実行。`RETROSPECTIVE_MODE=ask` で実施前確認へ切り替える
- `RETROSPECTIVE_MODE=off` で自動発火を無効にする。`0` / `false` / `no` / `none` / `disabled` も大文字小文字と空白を無視して受け付ける
- Node.js 22 以上が見つからない場合は応答をブロックせず、手動実行と復旧方法を通知する
- 改善提案の Issue 書き込みは、同一 private 確認済み repo では既定で自動実行し、`RETROSPECTIVE_FILING=ask` で承認待ち式にする（`RETROSPECTIVE_MODE` とは独立）。外部公開の承認境界は全モード共通で、hook・明示呼び出しのどちらでもスキルの正本に従う。

### 工数の実測記録（wall-clock・指示の読み込みバイト）

Issue の工数ブロック（`ff-effort`。単位は人時 `h`）の自己申告値と並べるための実測を、リポジトリ外の `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/metrics/` へ追記専用の TSV として記録する。`hooks/record-effort-wallclock.sh`（PreToolUse・`Bash`）はブランチ作成（`git checkout -b` / `git switch -c`）と `gh pr merge` を検出し、ブランチ名 `<type>/#<Issue番号>-<slug>` の番号とリポジトリをキーに開始 / 終了時刻を残す（ブランチ名を変数で組む形は記録されず、読み手がブランチの reflog から開始を補う）。`hooks/record-instruction-bytes.sh`（PreToolUse・`Read` / `Skill`）は `SKILL.md`・`references/*.md`・`docs/**/*.md` の読み込みバイトを残す。`/close-issue` がこれを `scripts/effort-report.sh --issue-metrics <Issue番号>` で読んで `effort_wallclock_actual` / `effort_instruction_bytes` として書き戻し、`scripts/effort-report.sh --format kv` が変更クラス（docs-only / 10 行以下 / それ以外）別の中央値・p75 を出す。どちらの hook もコマンドを止めず何も出力しない。記録できないとき（置き場を作れない・書けない）は黙って通り、書き戻しが `(unmeasured)` になる（0 とは区別する）。`FF_DEV_TOOLKIT_SKIP=effort-metrics` で両方を無効化できる。
### 決定木 v0（経路の判定と葉の到達記録）

「いつ何が走るか」を散文ではなく 1 ファイルの決定木データ `scripts/decision-tree/tree.tsv` で持つ。葉は同梱の全スキル（`skills/<名>/SKILL.md`）と全 hook（`hooks/<名>.sh`）で、各ノードは「問い 1 つ + 閉じた答えの集合 + `none`（ホスト判定へ）」を持つ。根だけが機械判定で、依頼の経路 **fast / full / none** を返す。葉の中身はこの版では書き直していない。

- 判定は `bash scripts/decision-tree/route.sh`（bash + awk。LLM を経由せずミリ秒で返る）。引数なしは cwd の差分（base は `origin/HEAD` → `origin/develop`、`--base` / `WORKFLOW_TIER_BASE` で指定）、`--files <path>...` / `--files-from <file|->` は path 一覧で判定する。stdout の `DT_ROUTE=fast|full|none` 行が契約で、`DT_REASON=` / `DT_SOURCE=` / `DT_FILES=` / `DT_LINES=` / `DT_TARGET=` が続く。判定不能は `DT_ROUTE=none` + exit 2
- 規則（既定の `FF_JEV_MODE=off`。`tree.tsv` の `rule root` 行が値を持つ）: 契約 path（`hooks/hooks.json` / `PUBLIC-SURFACE.md` / plugin manifest / `SKILL.md` など）を含めば full → 全 path が docs（`*.md` / `docs/` / `changelog.d/` / `.version-claims/`）なら fast → 変更行数が 10 以下なら fast → それ以外は full。変更ファイルが 0 件なら none。off では Jev を呼ばず、既存の発火（`SKILL.md` の description / hook の matcher）に何も足さない
- `FF_JEV_MODE=on` かつ `FF_JEV_POINTS` に `route` を含めると、根（choice 型ノード）は先に `scripts/jev/jev-decide.sh` へ criteria（`scripts/jev/questions/root.json`）を渡し、confidence が閾値（Choice の共通既定 0.99。判定点別の上書きは `scripts/jev/jev-decide.sh` のヘッダのとおり）以上のときだけ採用する。閾値未満と Jev の失敗は none（ホスト判定へ）、名簿に無ければ規則判定へ落ちる二段構え
- `route.sh --check` が木の静的検査（実在しない葉・到達不能なノード・木に載っていないスキル / hook・深さ 5 以上・葉 66 以上・`none` の欠落・同じ規則キーの重複を赤にする）、`--leaves` が葉の一覧、`--walk <答え>...` が根からの辿りを出す
- hook `hooks/decision-tree.sh` は `UserPromptSubmit` でルータを cwd に当てて根の答えをセッション記録へ置き（stdout 無出力）、`Stop` で到達した葉（根の答え・transcript に残る Skill 起動・自身）を Issue 番号と repo（cwd の `git rev-parse --path-format=absolute --git-common-dir`。工数の実測記録と同じ列）付きで `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/metrics/leaves.tsv` へ追記する（1 行 1 レコード・追記専用・同じセッションの同じ葉は 1 行）。Skill 起動として採るのは Skill ツールの `tool_use`（`"name":"Skill"` + `"input":{"skill":"…"}`）とスラッシュコマンド（`<command-name>/ff-dev-toolkit:<名></command-name>`）の 2 形だけで、本文に `"skill":"…"` の文字列があるだけでは採らない。どちらの痕跡も無い transcript は 0 件ではなく `(unmeasured)`。Issue 番号はブランチ名 `<type>/#<番号>-<slug>` から取る。記録が書けない・読めない・repo を引けないときは止めず、stderr に `(unmeasured)` を残す
- 読み手は `bash scripts/effort-report.sh --unreached-leaves [--days N] [--metrics-dir DIR] [--repo-dir DIR]`（既定 14 日・カレントのリポジトリ）。repo 列が一致する行だけを採り、期間内に記録の無い葉を列挙する。記録が無い・読めないときは `(unmeasured)` と出す（0 件の到達にしない）。**既知の残差（v0）**: 列挙できるのは skill の葉と根の答えだけで、各 hook の発火と doc の葉の参照は記録の供給源が未配線のため、到達 0 ではなく `(unavailable)` 件数で出る（0 と区別する）
- 止めたい場合は環境変数 `FF_DEV_TOOLKIT_SKIP=decision-tree` を設定してください。plugin hooks が発火しないホストでは `route.sh` を手で呼ぶ

### Bash ガード（PreToolUse）

プラグインをインストールすると、Bash ツールの実行前に 18 つのガードが自動で有効になる（追加の有効化手順は不要。実体は `hooks/guard-checkout-restore.sh` / `hooks/guard-pr-followup.sh` / `hooks/guard-background-cwd.sh` / `hooks/guard-long-gate-background.sh` / `hooks/guard-effort-actual.sh` / `hooks/guard-merge-closing-keyword.sh` / `hooks/guard-issue-labels.sh` / `hooks/guard-sub-issue-id.sh` / `hooks/guard-exit-code.sh` / `hooks/guard-zsh-glob.sh` / `hooks/guard-literal-write.sh` / `hooks/guard-credential-output.sh` / `hooks/guard-wsl-shell.sh` / `hooks/guard-default-branch-commit.sh` / `hooks/guard-branch-name.sh` / `hooks/guard-issue-collision.sh` / `hooks/guard-issue-assign.sh` / `hooks/guard-merge-wrapper.sh`、登録は `hooks/hooks.json` の `PreToolUse`・`Bash` matcher）。実行を止めたいものは**抜け道付きの deny（= その場で対処して再実行できる警告）**として、ブロックするほどではないものは**警告のみ（コマンドは止めない）**として実装している（通常は `systemMessage` のみとし、実例ゼロで非ブロック化した `guard-sub-issue-id.sh` などエージェントへの対処案内が必要な稀発ケースに限り `systemMessage` + `additionalContext` を併用する）。いずれも自身の不具合・解析できないコマンド形では黙って許可に倒れる（fail-open）。**例外は `guard-exit-code.sh` と `guard-zsh-glob.sh` と `guard-literal-write.sh` と `guard-credential-output.sh` と `guard-wsl-shell.sh` と `guard-default-branch-commit.sh` で、判定を完了できないときは候補コマンドに限り停止する**（fail-closed。下記）。ブランチ命名規約ガード、同じ番号のブランチと PR のガード、着手時の自己アサインガード、およびマージラッパー強制ガードは、宣言の不正・照会失敗や字句解析を完了できないときは止めずに理由を出します（マージラッパー強制ガードは期限切れ `required` キャッシュがあれば停止を維持）。

**認証設定の表示ガード（`guard-credential-output.sh`）** は、既知の認証設定（`.npmrc` / `.netrc` /
`.pypirc` / `.aws/credentials` / `.docker/config.json` / `.config/gh/hosts.yml` /
`.pnpmrc` / `.git-credentials` / pnpm の `rc`）と環境ファイル（`.env` / `.env.*` / `.dev.vars` / `.dev.vars.*`。
末尾が `.example` / `.sample` / `.template` の見本ファイルは除く）を cat・less・head・tail・grep・rg・git grep・sed・awk・cut 等の
入力に指定した Bash 呼び出し、および鍵の接頭辞（`sk-proj-` / `sk_live_` / `sk_test_` / `whsec_` など）を検索語に含み
一致行を表示する `grep` / `rg` / `git grep`（`-l` / `-c` / `-q` なし）を実行前に止める。
`grep -v` の除外やキー名抽出による免除は設けない。
認証設定は `npm config get registry` のような非秘密キーの個別照会へ、環境ファイルや鍵接頭辞の検索は
`git grep -l` / `grep -l` / `grep -c` / `grep -q` やキー名と値の長さだけを出す形へ書き換える
（環境ファイルへの `grep -l` / `grep -c` / `grep -q` と `.env.example` 等の表示は通す）。
設定本文は読まず、拒否文に元コマンド・パス・検索語を再掲しない。
静的判定のため、動的パス・別名・symlink・任意プログラムによる読取りは対象外。
誤検知時だけ先頭の `FF_CREDENTIAL_OUTPUT_ACK=1` で免除でき、
環境変数 `FF_DEV_TOOLKIT_SKIP=credential-output` で無効化できる。
候補コマンドで scanner 不在・失敗・未完了なら判定不能として停止する。
不正 JSON・jq 不在・ASDD hooks 無効・ホストでの未登録は保護できない。
Claude Code の Bash 登録と grok の global hook 同期経路へ同じ実体を配布する。
Codex の Bash 相当ツールでの実発火は未実測。

**WSL シェル本文ガード（`guard-wsl-shell.sh`）** は Windows の Git Bash でだけ動き、`wsl` / `wsl.exe` について次の 2 つを実行前に止める:
1. `wsl` / `wsl.exe` から `bash` / `sh` を `-c`（`-lc` など）で起動して本文に `$` が残る呼び出し（`--exec` / `-e` / `--shell-type none` を付けない限り WSL 側の既定シェルが単一引用符の中の `$変数` や `$?` も展開して壊れる）。`wsl.exe --exec sh -c '<スクリプト>' sh <引数>` か、スクリプトファイルを `MSYS_NO_PATHCONV=1 wsl.exe -- bash /mnt/c/…/script.sh` で起動する形へ書き換える（ただし Git Bash 側の展開結果に `$` が含まれる場合、例: `bash -c "$(cat s.sh)"` は静的に検出できない）。
2. `wsl` / `wsl.exe` の引数に `/` 始まりの POSIX パス（または `--flag=/…` / `VAR=/…`。`//*` と多語 `-c` 本文は除く）を含み、`MSYS_NO_PATHCONV=1`（`wsl` 区間先頭への前置または先行の非条件・非 subshell `export`）も対象を覆う `MSYS2_ARG_CONV_EXCL` も無い呼び出し（`--exec` を付けても MSYS が Windows 側のパスへ書き換えて WSL 側で rc 127 になる）。`wsl` 区間先頭へ `MSYS_NO_PATHCONV=1` を前置する（例: `MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu --exec bash /mnt/c/…/script.sh`）。

誤検知時だけ、全体の免除は `wsl` 区間先頭の `FF_WSL_SHELL_ACK=1`（無効化は `FF_DEV_TOOLKIT_SKIP=wsl-shell`、どちらもパス変換検出を含む）、POSIX パス変換のみの免除は `wsl` 区間先頭の `FF_WSL_PATHCONV_ACK=1`（無効化は `FF_DEV_TOOLKIT_SKIP=wsl-pathconv`）を使える。
候補コマンドで判定 lib の不在・失敗・引用符の未終端なら判定不能として停止する（理由文の末尾 3 行は停止文の共通形）。
`$(…)` の中の wsl・別名経由の起動・Codex の Bash 相当ツールでの実発火は対象外（未実測）。

**既定ブランチ上の commit ガード（`guard-default-branch-commit.sh`）** は、現在ブランチが `origin/HEAD` の指す既定ブランチと一致するときの `git commit` を実行前に止める。件名の先頭（空白を除いた 1 行目）が `knowledge:` または `release:` のときだけ通す。HEAD が detached のとき、既定ブランチを確定できないとき、現在ブランチが違うときは止めない。件名を確定できない commit は既定ブランチ上では止める。作業ディレクトリはホストが渡す cwd に、同じ呼び出しの `cd` / `pushd` / `popd`・括弧のサブシェル・前の区間で字面の値を代入した変数（`R=/path; cd "$R"`）を当てて決める（サブシェルの `cd` は外へ漏れず、存在しない行き先への `cd` は失敗して元の場所に留まるものとして扱う）。行き先が字面で決まらない `cd` の後と `git -C` は、どのリポジトリか確定できないので止めない。同じ呼び出しで `git switch` / `git checkout` によりブランチを切り替えたときは、切り替え後のブランチで判定する（既定ブランチから離れる切り替えは、条件分岐の外で commit まで `&&` だけで繋がるときだけ）。件名が `$(…)` で始まるときは、置換の中の heredoc が呼び出しで唯一の heredoc のときだけその本文で読む。候補コマンドで判定を完了できないときは判定不能として停止する。誤検知のときはその区間の先頭へ `FF_DEFAULT_BRANCH_COMMIT_ACK=1` を付ける。プロセス環境の同じ変数は通さない。無効化は `FF_DEV_TOOLKIT_SKIP=default-branch-commit`。

**ブランチ命名規約ガード（`guard-branch-name.sh`）** は、規約外のブランチ作成・改名（`git switch -c` / `-C` / `--create` / `--force-create` / `--orphan`、`git checkout -b` / `-B` / `--orphan`、`git worktree add -b` / `-B`、`git branch -m` / `-M` / `--move` / `-c` / `-C` / `--copy`）および規約外ブランチからの `git push` を実行前に止め、正しい命名形式の例（および修正候補）と改名時の注意（最初の push 前なら `git branch -m` で改名可能、PR 作成後に改名すると PR が自動で閉じるため新しいブランチで出し直す）を案内する。既定では標準作業ブランチ（`feature|fix|hotfix|chore|docs|test/#<番号>[-<slug>]`・`release/<version>`）・知見ブランチ（`chore/ace-from-*`・`chore/retro-from-*`・`chore/ace-refine-*`・`chore/ace-domain-*`・`knowledge/staging`・`knowledge/flush-*`）・ホスト自動生成ブランチ（`codex/*`・`claude/*`・`grok/*`）・保護ブランチ（`main` / `master` / `develop` および `origin/HEAD`）を許可し、削除 push（`-d` / `--delete` / `:dst`）・タグ push（`--tags` / `refs/tags/*` / タグ専用 ref）・`--dry-run` / `-n`・`--help` / `-h`・既存ブランチへの切替・ブランチ削除・文字列/コメント/heredoc は対象外とする。リポジトリ固有のルールは `.github/ff-branch-name.json`（4096 B 以内、`origin/HEAD` を優先し不在時は作業ツリーの同パス（`<toplevel>/.github/ff-branch-name.json`）を参照）で上書きできる: `{"version":1,"allow_patterns":["..."],"deny_patterns":["..."],"include_default_exemptions":true,"protected_branches":["main","develop"],"hint":"...","doc":"..."}`（`deny_patterns` が最優先）。宣言ファイルの構文・スキーマ・正規表現不正や symlink は止めずに理由を `systemMessage` + `additionalContext` で知らせる（fail-open）。1 回だけ通すときは対象区間先頭へ `FF_BRANCH_NAME_ACK=1` を付ける（プロセス環境は無視）。無効化は `FF_DEV_TOOLKIT_SKIP=branch-name`。

**同じ番号のブランチと PR のガード（`guard-issue-collision.sh`）** は、`git switch -c` / `git checkout -b` / `git worktree add -b`（`-C` / `--create` / `-B` を含む）で作る名前と、`gh pr create`（別名 `gh pr new`）の件名または本文（`--body "$(cat <<'EOF' … EOF)"` の heredoc と `--body-file` を含む）が閉じる番号について、open PR がその番号を閉じているか、リモートに `*/#番号-*` のブランチがあるかを照会して止める。どちらも見つからなければ止めない。照会が失敗したとき、取得が 50 件で打ち切られて一致が無いとき、本文を読めないとき（`--fill` を含む）、コマンドを読み切れないときは止めずに理由を出す。片方の実在を確認できていれば、もう片方が失敗しても止める。PR 作成では、自分のブランチ（`--head` の値、無ければ PR を作る場所の現在ブランチ）のリモートと、自分のブランチを head に持つ open PR は衝突に数えない（push した自分のブランチから PR を作る手順）。PR を作る場所はホストの cwd に同じ呼び出しの `cd` を当てて決め、決まらないときはリモートブランチを照会せずに理由を出す。`--repo` で別のリポジトリを指すときも、リモートブランチは照会しない。ブランチ作成は、一致が現在ブランチだけでも止める。停止文には衝突した番号だけと、見つかったリモートブランチの最後のコミット作成者・そのブランチを checkout している worktree の有無、および止めたコマンドの直前へ `FF_ISSUE_COLLISION_ACK=1` を付けた書き換え案（実値）を出す（作成者や worktree を取得できない場合は `不明`）。誤検知や意図して別ブランチを切る場合は、その書き換え案のとおり止めたコマンドの直前（区間先頭）へ `FF_ISSUE_COLLISION_ACK=1` を付ける。プロセス環境の同じ変数は通さない。無効化は `FF_DEV_TOOLKIT_SKIP=issue-collision`。`$(…)` の中で起動する `git` / `gh` は見ない。

**着手時の自己アサインガード（`guard-issue-assign.sh`）** は、`git switch -c` / `git checkout -b` / `git worktree add -b`（`-C` / `--create` / `--force-create` / `--orphan` / `-B` を含む）で作るブランチ名から `scripts/lib/branch-issue.sh` で Issue 番号を抽出し、`gh api user --jq .login`（GHES URL のときは `--hostname` 付きで再照会）と `gh issue view <N> --json state,assignees,url` を並列照会（1 回 4 秒・全体 8 秒の上限つき）して、対象が open かつ現在の認証ユーザーが担当者一覧に無い場合に実行前に止める（同一呼び出しの `&&` 連鎖前段で `!`・失敗分岐 `||`・`if` 等の外にある `gh issue edit ... --add-assignee @me|<自分>` または `gh api -X POST repos/<owner>/<repo>/issues/<N>/assignees` により明確に自己アサインしている場合のみ免除し、展開不能な動的担当者指定は免除せず、異なる作業ディレクトリ間では `${GH_HOST:-github.com}` とのホスト一致も要求する。停止時は追加専用 API を案内）。照会に失敗した・`gh` が無い・JSON 異常（`assignees` 要素の `login` 欠落を含む）・タイムアウト・認証ユーザー不明・コマンドを読み切れない・`--git-dir` / `--work-tree` / `GIT_DIR` / `GIT_WORK_TREE` 等により作業ディレクトリを確定できないときは止めずに理由を出す（fail-open）。誤検知や意図して未アサインのまま進める場合はその区間の先頭へ `FF_ISSUE_ASSIGN_ACK=1` を付ける。プロセス環境の同じ変数は通さない。無効化は `FF_DEV_TOOLKIT_SKIP=issue-assign`。`$(…)` の中で起動する `git` / `gh`・引用符内の文字列・未解決変数だけで組んだブランチ名は見ない。

**未コミット変更ガード（`guard-checkout-restore.sh`）** — 未コミット変更のあるファイルへの `git checkout [--] <path>` / `git restore <path>` を検出し、変更消失の前に警告する。警告文は代替手段（`cp` バックアップ / `git stash push -- <file>` → `pop`）を案内する。ブランチ切り替え（`git checkout <branch>` / `git switch`）、clean・untracked なファイルへの復元、`git restore --staged`（worktree 非破壊）では発火しない。

- 意図的に変更を破棄する場合はコマンド先頭に `FF_DISCARD_UNCOMMITTED_ACK=1` を付けて再実行する
- 既知の限界: 複合コマンドで `cd` した先の相対パス・空白入りパス・`--pathspec-from-file` は判定できず素通しする（誤ブロックには倒れない）
- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=checkout`

**PR フォローアップ宣言ガード（`guard-pr-followup.sh`）** — `gh pr create` / `gh pr edit` の PR 本文に「スコープ外」「別Issue」「別対応」「後で対応」「別途」「follow-up」「out of scope」の宣言マーカーがあるのに、Issue 参照（`#<数字>` または GitHub Issue URL）が無い場合に警告する。宣言だけ残して起票しない手戻りを機械的に検出するのが目的で、判定は共起ベースのため誤検出はありうる（だからブロックではなく抜け道付きの警告）。

- 通し方: 先に `gh issue create` で起票して番号を本文へ書く／起票不要の正当な判断は本文に `<!-- no-followup: 理由 -->` を書く
- 判定対象: コマンド文字列全体（heredoc・`--body "..."` を含む）と、hook 実行時点で読める `--body-file <path>` / `-F <path>` の内容
- 既知の限界（判定できず素通しする渡し方）: `--body-file -`（stdin）・プロセス置換・同一コマンド内で生成する一時ファイル・`--fill`・インタラクティブ / web での本文入力
- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=pr-followup`

**cwd ガード（`guard-background-cwd.sh`）** — linked worktree があるリポジトリで、先頭が相対パスの `cd` で始まる Bash を止める（どのツリーで走るかが直前の呼び出し次第で変わるため）。止めた理由文で、先頭を絶対パスの `cd` へ書き換えて再実行するよう案内する。それ以外の呼び出しには何も表示しない。

- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=background-cwd`
- 絶対パス・コマンド置換（`cd "$(git rev-parse --show-toplevel)"`）・変数展開・チルダの `cd`、引数なしの `cd`、`cd -`、オプション付きの `cd` は止めない

**工数実績未記入マージガード（`guard-effort-actual.sh`）** — `gh pr merge` が閉じようとしている Issue の本文に `ff-effort` ブロックが存在するのに `effort_ai_actual` が未記入のまま残っている場合、マージ前に停止する。`ff-effort` ブロック自体が無い Issue では発火しない。本文が Refs だけで閉じる集合が空のときは、対象 Issue のコメントにその pull request の完了報告（`<!-- close-issue-report:PR-N -->` の N がその pull request 番号と一致する印）がある場合だけ未記入でも止めない。報告が無ければ止め、Issue は閉じない前提で案内する。closing keyword で閉じる Issue は報告があっても実績の記入を求める。マージコマンドの subject・body・読める通常ファイルの body-file（8 KiB 上限）および GitHub MCP の commit_title / commit_message に closing keyword があるときも同じ。`gh` の応答が上限（1 回 4 秒・全体 8 秒。Git Bash の Bash 経路は全体 16 秒）までに返らないときは、照会を子プロセスごと止め、確認していないことを通知して通す（上限より前に未記入を見つけていれば止める）。

- 通し方: `/close-issue` で実績を書き戻してからマージする（Refs だけのときは完了報告コメントを残す。継続中の Issue は実績を未記入のまま残してよい）、またはコマンド先頭に環境代入 `FF_EFFORT_ACTUAL_ACK=1` を付けて再実行する
- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=effort-actual`
- 既知の限界（判定できず素通しする形）: heredoc・クォートや置換が閉じていないコマンド・変数展開やコマンド置換で組み立てる `gh pr merge`・引数中の未展開 `${var:-…}` や `$'…'` の 16 進 / 8 進エスケープ、`--body-file -`（stdin）・読めない / 8 KiB 超 / 通常ファイル以外の `body-file`、および `gh` の認証切れ・オフラインなど（fail-open）
- 既定ブランチ以外の扱い: ベースブランチと既定ブランチの比較はせず、closing keyword が閉じる側に入ればマージ先を問わず実績の記入を求める

**squash closing keyword ガード（`guard-merge-closing-keyword.sh`）** — 通常の `gh pr merge --squash` が `Refs` 対象の Issue を閉じる実効件名・本文を持つ場合、共有 checker で検出して停止する。非空の subject と明示 body（空文字も有効）を項目ごとに優先し、省略値は GitHub の SQUASH メッセージプレビューを読む。空 subject は gh が送信せず既定へ戻るため、安全な明示値としては扱わない。`finish.sh precheck` でも空 subject は拒否する。

- 復旧は検査済みの非空 subject / body と同じ repo・PR・head を固定したコマンドで案内する。前段を含む呼び出し全体が未実行である点に注意する。
- その merge だけを通すには直前へ `FF_MERGE_CLOSING_ACK=1`、全体の無効化は `FF_DEV_TOOLKIT_SKIP=merge-closing`。工数ガードの ACK とは独立する。
- 依存は gh / jq / awk と、gh の照会に上限を掛ける Perl（無ければ GNU 版の `timeout`）。上限は各照会 1 秒（gh の起動だけで約 1 秒かかる Windows の Git Bash では各照会 3 秒・最初の照会から 8 秒まで）。不在時は自動インストールせず、`systemMessage` と `additionalContext` で未検査を知らせて通す。照会は1呼び出し4回まで・全体の時間枠の中までで、以後の merge は未検査と通知する。 command / 実効message / body-file は8KiB、照会応答は64KiB、Refsは32件まで。復旧の置換は4巡までで、既知の抵触は停止を保ち、復旧できなければ手動precheckを案内する。各上限超過も理由付きで知らせる。
- プレビューは取得時点の snapshot。queue（admin bypassなし）は message 指定を無視し、遅延 auto merge は将来の既定を保証できないため、いずれも理由付きで通す。`--disable-auto` / `--merge` / `--rebase` は対象外。取得不能（gh の失敗・時間枠・上限を掛ける手段の不在・不完全な応答）、queue、遅延 auto、stdin や先行生成の body-file は推測せず理由を知らせて通す。実行される gh pr merge で、先行する cwd の変更・未解決の変数・wrapper・global flag のために件名を検査できないときは停止する。説明文字列、heredoc、コメントの中の同じ綴りは実行ではないので止めない。書き直しは、先行の cd や未解決の値を含めない単独の gh pr merge。通す場合は同じ merge の直前の FF_MERGE_CLOSING_ACK=1。MCP merge は対象外。全ホストの実セッション発火を保証するものではない。

**マージラッパー強制ガード（`guard-merge-wrapper.sh`）** — 対象リポジトリの既定ブランチ直下にある宣言 `.github/ff-merge-wrapper.json`（またはユーザーローカル台帳 `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/merge-wrappers.json`）に基づき、リポジトリ外のセッション（親オーケストレータ等）からの直接 `gh pr merge` と GitHub MCP `merge_pull_request` を実行前に止めてラッパー（例: `scripts/merge-pr.sh`）の正規手順を案内する。対象 `(host, owner/repo)` は `--repo` / `-R`・PR URL・`GH_REPO` / `GH_HOST`・cwd と先行 `cd` の git remote（`origin` 優先、無ければ先頭リモート）から解決し、次の 4 段で判定する: (1) ユーザーローカル台帳 → (2) ローカル checkout の `origin/HEAD:.github/ff-merge-wrapper.json`（読み取り専用高速経路。PR ブランチの作業ツリーは読まない）→ (3) `${FF_DEV_TOOLKIT_STATE_DIR}/cache/merge-wrapper/` キャッシュ（`required` は 24h、`none` は 1h、`umask 077`）→ (4) `gh api -i` による REST 取得（404 時は `GET /repos/<owner>/<repo>` でリポジトリ可視性を二段判別し、200 以外の応答では `none` としてキャッシュしない）。期限切れの `required` キャッシュが残っている間に API 失敗・タイムアウト・認証不一致が起きた場合は stale キャッシュで停止を維持し、キャッシュが無い照会不能時は止めずに理由を `systemMessage` + `additionalContext` で知らせる。

- 宣言スキーマ（`.github/ff-merge-wrapper.json`、4096 B 以内）: `{"version":1,"wrapper":"scripts/merge-pr.sh","worktree_required":true,"usage":"...","doc":"...","reason":"..."}`（`version` は整数 `1`、`wrapper` はリポジトリ内相対パスで `..` やシェル特殊文字不可、`worktree_required` / `usage` / `doc` / `reason` は任意）
- 1 回だけ通すときは、Bash 経路では対象 `gh pr merge` 区間の先頭へ `FF_MERGE_WRAPPER_ACK=1` を付ける（プロセス環境の値は無視）。GitHub MCP 経路では hook のプロセス環境へ `FF_MERGE_WRAPPER_ACK=1` を設定する（通過時は通知を出す）。ガード全体の無効化は `FF_DEV_TOOLKIT_SKIP=merge-wrapper`
- 既知の限界: `--help` / `-h` / `--disable-auto`・文字列参照・コメント・heredoc 本文は対象外。`gh api` 直叩きや Web UI マージ、`$(...)` 内の実行（通知のみ）、`bash <任意ファイル>`、変数展開だけで組んだ `gh pr merge`、未同期ホストは対象外

**起票ラベル契約ガード（`guard-issue-labels.sh`）** — 素の `gh issue create` に種別・優先度のいずれかのラベルが付いていない場合に停止する。起票スキルの verify-then-skip 契約（実在確認のうえラベルを付与する手順）を直接の `gh issue create` で迂回するのを機械的に捕まえるのが目的。`follow-up` ラベルの欠落は起票が PR レビュー由来かどうかを機械的に判定できないため、停止せず案内も出さない（派生 Issue のラベル付けは `out-of-scope-issue` スキルの手順が担う）。ラベル一覧の応答が 5 秒の上限までに返らないときは、照会を子プロセスごと止め、照合していないことを通知して通す。

- 1 回だけ通すときは対象コマンドの先頭に環境代入 `FF_ISSUE_LABEL_ACK=1` を付ける。無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=issue-label`
- 既知の限界: `--label` を変数展開・コマンド置換で組み立てる形、`gh issue create` を経ない起票（API 直叩き・Web UI）では判定できず素通しする（fail-open）

**委譲先の background ガード（`guard-long-gate-background.sh`）** — 委譲先のサブエージェントが `run_in_background: true` を**明示**したとき（コマンドを問わない）、および名簿の長時間ゲート（`run-all.sh` / `run-mutations.sh`）を Bash ツールの `timeout` 未指定・foreground 上限（既定 600000 ミリ秒）未満で起こしてホストに自動 background 化されるときに停止する。**名簿に縛られるのは後者だけ**である — 前者は構造化フィールド 1 つで判定でき所要時間の予測が要らないのに対し、後者は「このコマンドは上限を超えるか」の予測が要り、一般化すると `timeout` を書かない短いコマンドが全部止まるため。background へ回された委譲先は「完了通知を待つ」と言って停止し、親がナッジするまで再開しないため、待ち時間だけが失われる。**発火するのは委譲先（サブエージェント）の呼び出しだけ**で、オーケストレータ自身が意図的に background でゲートを回す運用は対象外（hook 入力の `agent_type` の有無で判別する）。発火と抜け道通過は `${TMPDIR}` 配下の session_id 別ログへ追記され、どの子が起こしたかの追跡と発生回数の計測に使える。

- 通し方: `run_in_background` を外して Bash ツールの `timeout` に `600000` を明示し foreground で待つ、またはゲートを foreground 上限に収まる粒度へ分割する。それでも background で起こす必要がある場合は `FF_LONG_GATE_BACKGROUND_ACK=1` を付ける。**置き場はトリガごとに違う** — 名簿の自動 background 化は**ゲートを実行するセグメントの先頭**（`cd /repo && bash …/run-all.sh` なら `cd /repo && FF_LONG_GATE_BACKGROUND_ACK=1 bash …/run-all.sh`）、明示 `run_in_background` は**コマンドの先頭**（そちらには「ゲートのセグメント」に相当するものが無く、近似的なコマンド分割に抜け道の到達性を預けないため）
- 要求する最小 timeout は環境変数 `FF_LONG_GATE_FOREGROUND_TIMEOUT_MS`（既定 600000）で変えられる
- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=long-gate-background`

**sub-issues integer フィールドガード（`guard-sub-issue-id.sh`）** — `gh api` が `-f sub_issue_id=`（または同じ API の `-f after_id=` / `-f before_id=`）で integer フィールドを送ろうとしたときに、コマンドを止めず**警告のみ**（`systemMessage` + `additionalContext`）で `-F` / ヘルパを案内する（実測で発火実例が無く、API の 422 で即座に気づける可逆エラーのため非ブロック化）。`-f` は値を常に文字列で送るため、GitHub の sub-issues API は 422 で弾き、ループで回すと全件が同じエラーで落ちる。対象を `gh api -f` 全般へは広げない（GraphQL の `-f query=` や REST の `-f base=<branch>`、`per_page` は文字列として正しい）。

- 対処・警告抑止の方法: `-F sub_issue_id=` に直す、または同梱の `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/link-sub-issues.sh" --repo OWNER/REPO <parent> <child>...` を使う。意図的に文字列で送る場合は対象コマンドの先頭に `FF_SUB_ISSUE_ID_ACK=1` を付けて警告を抑止する
- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=sub-issue-id`
- 既知の限界: コマンド位置に無い gh（echo の文字列）、変数展開で組み立てるフラグ名、heredoc 本文では判定できず素通しする（fail-open）

**終了コード誤読ガード（`guard-exit-code.sh`）** — 実行しようとしている Bash コマンドが、測りたい処理の終了コードを運ばない形になっているときに停止する。検出する形は 5 つで、終了コードの判定は同梱の静的検出器 `tests/lib/exit-code-guard.sh` をそのまま再利用する。背景実行の待ちの上限と、command -v で見つからない timeout / gtimeout の分類は `tests/lib/wait-bounds.sh` に置く（この hook は判定規則を複製しない）。

- `gate-exit-swallowed`: 全件ゲートの起動を含む行が診断・出力整形で終端している（`bash …/run-all.sh > log 2>&1; echo "rc=$?"` / `… | tail -20` / `… || true` / `…; exit 0`）。プロセス全体の終了コードが末尾コマンドのものになり、バックグラウンド実行の完了通知や CI ステップが「赤いゲートを緑」と断定する。ゲートの直後を `… || exit 1` のように 0 以外の数字（256 の倍数を除く）で抜けるだけの平坦な行は、失敗が非 0 のまま外へ出る fail-fast の形なので止めない（`|| exit 0`、パイプの手前の段のゲート、ゲートと `||` の間の別の区間（`a && b || exit 1`）、同じ本文の中でその行かそれより前にサブシェル・グループ・制御構文・関数定義（`time` / `coproc` と、終了コードを反転する先頭の `!` を含む）や、終了コードを書き換えうる `trap` が出た行（パイプや `&` に繋ぐと exit がその段だけを終えるため、ブロックが一度出た後の行は例外にしない）、`|| env exit 1` のようなラッパ越しは止める）
- `gate-exit-dropped`: 全件ゲートの起動の**後続の行**が終了コードを伝播させずに終端している（`bash …/run-all.sh > log 2>&1` ⏎ `rc=$?` ⏎ `echo "EXIT=$rc"` のように、推奨形から末尾の `exit $rc` だけを落とした形。`rc=$?` で受けた変数を `exit` / 制御構文 / 他コマンドの引数が参照すれば消費とみなし、`echo` / `printf` だけの参照は診断として数えない）
- `pipe-exit-read`: `head` / `tail` / `less` / `more` / `cat` / `tee` / `wc` で終わるパイプラインの直後で `$?` を読んでいる（読めるのはフィルタの終了コード）
- `pipestatus`: `PIPESTATUS` を参照している（zsh では空へ展開されて機能しない）
- `pipe-and-chain`: `&&` の左辺が `tail` / `tee` で終わるパイプラインになっている（`check --strict 2>&1 | tail -4 && push` は tail の終了コードで短絡するので、検査が失敗しても push へ進む。`|&` の綴りも同じ）。同じ入力・スクリプト・フェンスの中で先に `set -o pipefail` を宣言した形は止めない。`head` / `less` / `more` / `cat` / `wc` で終わる読むだけの確認、`||`、grep / jq の終端は対象外。停止メッセージは検出した実コマンドへ `set -o pipefail; ` を前置した案を出す（同じ行に `head` / `less` / `more` / `grep -q` の段があるときは、SIGPIPE で落ちるのでファイルへ受ける形を出す）
- なぜ hook が要るか: 静的検出器の入口は 3 つとも**ファイルを入力に取る**ため、エージェントがその場で組み立てた Bash ツール呼び出しには原理的に届かない。同じ形が実行時に再発するのはこの走査面の穴による
- 通し方: 診断を出したうえで `rc=$?` → `exit $rc` まで書いて伝播させる。停止メッセージは、切り出しが一意に決まる形では**検出した実コマンドを書き換えた案**を出す（決まらない形では一般形だけを出し、誤った案内をしない）。どうしてもその形で実行する場合はコマンドの**先頭**に `FF_EXIT_CODE_ACK=1` を付ける
- 背景実行では、名簿に無いコマンドが診断の echo で終わり、失敗が 0 として報告される形も止める。前景の同じ形は止めない。通し方は診断の後に終了コードを保存して `exit $rc` まで書く。1 行目が変数の代入・`cd`（`cd <dir> || exit 2` を含む）や heredoc でスクリプトを書く行・`mkdir` などの準備の行でも、末尾で `exit $rc` まで伝播していれば止めない（代入と `cd` は起動に数えず、heredoc で書く `cat` / `tee` と `mkdir` / `chmod` / `touch` / `cp` / `mv` / `ln` / `rm` の行の終了コードだけは次の行の起動が引き継ぐ）。検査などそれ以外のコマンドの終了コードを後続の行が上書きする形と、コマンド置換の代入（`result=$(npm test)`）の終了コードを落とす形は止める。ただし、出力をファイルへ向けたゲートの終了コードを直後の `rc=$?` で受け、書き換えずに末尾の `exit $rc` で返している本文では、その前後にあるほかのコマンド（`date` / `node -v` など）と、ゲートより前で待つだけの 1 行の繰り返し（`until` / `while` / `for` の条件と本体が `[` / `sleep` / `grep` などだけのもの）を理由に止めない。検査も同じ扱いになるので、前後に並べた検査の失敗も止めたいときは、`|| exit 1` で終えるか、出力をファイルへ向けて終了コードを受けるか、`FF_EXIT_CODE_GUARD_GATES` で宣言する。`exit $rc` を欠いたときは、検出した形としてゲートの起動行を示す。`git checkout -- <file> || exit 1` / `[ -d "$ROOT" ] || exit 9` のような fail-fast の行（上の `gate-exit-swallowed` の例外）は終了コードを次の行へ持ち越さない。`git status` や出力整形（`tail` / `head` / `cat` / `wc` など。ファイルへ書く `cat a b > c` や heredoc、`tee` は除く。`2>/dev/null` / `2>&1` は書き込みに数えない）だけの表示の行と、`set` / `shopt` / `unset` / `umask` / `trap` も主体に数えない。`mkdir` などの準備の行と次の起動の間に `cd <dir> || exit 2` や `git status` のような起動の無い行を挟んでも引き継ぐ（その間に `$?` を読むと、準備ではない行の終了コードを読む形として止める）
- 背景実行の `until` / `while true` / `while !` が `sleep` だけで終わる待ちは止める。回数で抜ける繰り返しへ案内する。`timeout` / `gtimeout` を上限として数えるのは `command -v` で見つかるときだけ。このコマンドに限って通すときは直前の文として `FF_UNBOUNDED_WAIT_ACK=1;` を置く（until / while の直前へ空白だけで付けると構文エラーになる）
- `command -v` で見つからない `timeout` / `gtimeout` は実行前に止める。案内は、上限の秒（1 以上の整数）を過ぎたらコマンドを子ごと止める perl の 1 行（`alarm` を掛けて `exec` する形は、`gh` のように SIGALRM で終わらないコマンドを止められない）。端末の入力を読むコマンドには使えない。このコマンドに限って通すときは先頭に `FF_TIMEOUT_ACK=1` を付ける
- パターンはあるのに検索パスの無い `rg`（`rg -n 'pat' -g '!node_modules'`）は実行前に止める（パターンの無い `rg` は使い方の誤りで即座に終わり、`command -v rg` は起動ではないので止めない）。ripgrep は検索パスを省くと、標準入力が端末でないとき cwd ではなく標準入力を検索するので、Bash ツール（標準入力が端末でなく EOF も来ない）では出力の無いまま timeout まで待ち続ける。案内は検索パスの明示（`rg … .`）か `</dev/null`。パイプの受け側（`cmd | rg …`）・標準入力のリダイレクト・`--files` / `--type-list` / `--version` は止めない。`$(…)` の中の `rg` も外の標準入力を受け継ぐので走査する。判定の正本は `tests/lib/rg-stdin-scan.sh`。このコマンドに限って通すときは先頭に並ぶ代入として `FF_RG_STDIN_ACK=1` を付ける。`rg` の起動語を含む呼び出しに限り、判定ヘルパの不在・走査の失敗は判定不能として止める
- セミコロンで繋いだ一意なパイプの並びは、区間のどれかが非 0 なら非 0 で終わる書き換え候補にする。一意でない区間、関数、サブシェル、背景起動は書き換えず止める
- 単一の `producer | tail -N && next` は、パイプの出力をシェル変数へ受け、左側と `tail` が成功したときだけ後続を実行する候補にする。先頭の `cd <絶対パス> &&` 1 段はそのまま残す（相対パスの `cd`・`cd` 以外の前置・複数の連鎖は書き換えずに止める）。対応する Claude Code 経路で、全ガードの再検査が完了し候補が拒否されなかった場合に採用する
- 1 回の Bash 呼び出しで fail-fast でない git 書き込み（`git add` / `git commit` / `git push` / `git merge` と事前の比較コマンド `cmp`）を `;` や改行等で繋ぐ連鎖も実行前に止める（`git add` 失敗後に既 stage 分だけ `git commit` する形・`cmp` 不一致後に `git commit` する形・`commit-msg` 拒否後に空ブランチへ `git push -u` する形の 3 形を含む。判定の正本は `tests/lib/git-write-chain-scan.sh`）。`&&`・`set -e`（`&&` 左辺など `errexit` が抑止される文脈を除く）・`if`・`$?` の終了コード分岐で守られた形は素通しする。入力書き換えに対応した Claude Code 環境で一意なトップレベル連鎖は先頭へ `set -e; ` を付けた `updatedInput` で通し、書換不能な形（コマンド置換・`bash -c`・パイプマスク・既設 `set -e` / `set +e` の逆効果など）や非対応ホストは `deny` に留める。免除はコマンド先頭の `FF_EXIT_CODE_ACK=1`（括弧や複合文が先頭なら `FF_EXIT_CODE_ACK=1;`）、無効化は `FF_DEV_TOOLKIT_SKIP=exit-code`。`git` と書きサブコマンド語を含む候補コマンドに限り、ヘルパの不在・走査失敗・未終端構文は判定不能として止める（fail-closed）
- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=exit-code`
- **このガードだけは判定を完了できないとき fail-closed**（判定不能である旨を出して止める）。対象は検出器の欠落・破損、heredoc 除去ヘルパの欠落・破損、走査 `awk` の失敗、`jq` フィルタの実行失敗、検出器出力の解釈不能、ASDD ゲートの検証不能（`.asdd/config.json` があるのに node が無い・設定を読めない。機能を無効にした場合は従来どおり無音で通る）。ただしその面は `$?` / `PIPESTATUS` / ゲート綴りを含む**候補コマンドに限る**ので、検出器が壊れても無関係な Bash 呼び出しは止まらない
- 引用符の扱い: 検出器は**単一引用符**とコメントを散文として伏せる。二重引用符の中も区切り子・コマンド名は伏せるが、`$?` と `PIPESTATUS` は実際に展開されるため判定対象に残る（散文として書くなら単一引用符を使う）
- 意図して赤にする形（正しく動く書き方でも止める。設計判断）: (1) ゲート直後の**引数なしの `exit` / `return`**（`bash …/run-all.sh > log 2>&1; exit` / 改行で分けた `exit` や `return` / `… || exit`）は伝播と見ない — ゲートがパイプ段や `&` の背後に在ると「直前のコマンド」がゲートでなくなり、伝播扱いにすると別の 5 形が無音になるため。(2) **`set -e` の到達は静的に追わない** — `set -e` 下の `bash …/run-all.sh > log 2>&1` ⏎ `後片付け`（`rm -f tmp` 等）は errexit で正しく止まる形だが赤にする（`pipefail` と同じ判断で、読み手が `set -e` の到達を追わなければ正しさが分からない形へは寄せない）。回避はどちらも同じで、ゲート直後で `rc=$?` と受け、後片付けや診断を挟んでから `exit $rc` で明示的に伝播させる（`FF_EXIT_CODE_ACK=1` の前置は、この書き換えができないときの最後の手段）
- 既知の限界（素通しする形）: 末尾が裸の `&` で終わる background 起動の後続行（終了コードは `wait` が運ぶため追わない）・変数展開やコマンド置換で組み立てた綴り・heredoc 本文（データとして落とす）。改行で区切った 2 行目以降は `gate-exit-dropped` が行をまたいで判定する（`pipe-exit-read` も同様）

**zsh 展開ガード（`guard-zsh-glob.sh` の追加検出）** — zsh ホスト（`CLAUDE_CODE_SHELL`、無ければ `SHELL`）で未引用の `$VAR` / `${VAR}` を検出し、値の分からない変数は実行後にエージェントの文脈（`PostToolUse` の `additionalContext`）へ知らせる。実値・配列型・シェル設定を推測しないため、値の分からない変数では停止せず、利用者の画面（`systemMessage`）へも出さない（引用の要らない正常な呼び出しでも出てしまうため）。同じ呼び出しの直前で空白を含む値やコマンド置換を代入した変数（`A="x y"; echo $A`）を未引用で渡す形は、下記の書き換えで通せない限り deny する。複数引数は配列と `"${args[@]}"`、単一引数は `"$VAR"` を使う。未引用の `=` 始まりの語（`echo ===` / `[ a == b ]`）はコマンドパス展開になるため素の zsh ホストでは deny し、語を引用する案を示す（Claude Code の Bash は `noequals` 設定の zsh で動くため拒否も書き換えもせず素通しする）。止めない通知（エージェントへ返すこの通知・下記の書き換えの通知）は、種類ごとに同じセッション・同じエージェント（サブエージェントは別に数える）で最初の 1 回だけ出す（書き換えの通知は Claude Code の CLI と Remote Control の画面を呼び出しごとに埋めないため、エージェントへ返す通知は同じ注意を呼び出しごとに重ねないため）。deny・書き換えそのもの・判定不能の通知は毎回同じで、通知を載せた結果が deny になった回は出し済みに数えない。hook 入力に `session_id` が無い、または記録（`${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/notices/`）を作れない環境では毎回出す。

- 入力書き換えに対応した Claude Code 環境で、**権限モードが bypassPermissions のときだけ**、未引用の名前付き変数（`$NAME` / `${NAME}`。一覧値を代入した変数の形を含む）を含む呼び出しの先頭へ `setopt SH_WORD_SPLIT; ` を付けた書き換え候補を返し、bash と同じ単語分割規則にそろえる（`for t in "a b" "c d"; do set -- $t; …` の `set -- $t` や `$(…)` の中の `$NAME` など）。書き換えた呼び出しには scalar の警告を出さない。ほかの権限モード（default / plan / acceptEdits / auto / dontAsk と、hook 入力に権限モードが無い場合）では前置しない — Claude Code は書き換え後の入力に権限ルールを当て、`;` で区切った各文に許可を求めるので、read-only の一覧に無い `setopt` を前置すると、承認なしで通っていた呼び出し（`ls -la $TMPDIR` など）が毎回の承認待ち（dontAsk / `claude -p` では拒否）に変わるため。判定は権限モードだけを見るので、許可ルールを足しても他のモードでは前置されない。位置引数（`$1`）だけを含む呼び出し（`f() { for w in $1; do …; done; }; f "a b c"`）は既存の scalar 検出が数えないので前置されない。別のガードの抜け道（`FF_*_ACK=1`）を先頭に持つ呼び出しは、前置すると抜け道が先頭の語でなくなるので前置しない（glob の引用の書き換えは続ける）。入力書き換えに対応しないホスト（Codex / grok）も前置しない。外すときは先頭の `FF_ZSH_EXPANSION_ACK=1`

- 引用・エスケープ・代入値・`[[ ]]`・case パターン・コメント・heredoc 本文は除外。`$(…)` / バッククォートのコマンドは走査する。`noglob` は equals 展開を止めないので除外しない
- bash ホストでは発火しない。先頭の `FF_ZSH_EXPANSION_ACK=1` は呼び出し単位の免除、`FF_DEV_TOOLKIT_SKIP=zsh-expansion` は無効化。意図的な `=cmd` や `NO_EQUALS` 設定には免除を使う。`FF_DEV_TOOLKIT_SKIP=zsh-glob` は追加検出も含む hook 全体を無効化する（鍵 `zsh-glob` は `zsh-expansion` を包含する）
- jq 不在・非 JSON は素通し。ヘルパ不在・走査失敗は判定不能を通知し、素の zsh ホストで生のコマンドにも equals 候補がある場合だけ停止する（Claude Code は noequals のため equals 候補でも停止しない）。scalar-only は失敗時も止めない
- 制約: 変数の型と値は不明で誤警告を含む。`echo X=$VAR` のような通常引数でも `名前=値` の語は代入と同様に除外する。`${=VAR}`・`${args[@]}`・`${VAR:h}` のような明示的な展開は警告対象外。引用された子シェルのプログラムと heredoc 内部は解析しない。deny への昇格は導入先の実測後に別途判断する

**zsh 未引用 glob ガード（`guard-zsh-glob.sh`）** — Bash ツールを動かすシェルが zsh のとき、`-` で始まる語の `=` より右に未引用の glob 文字（`*` / `?` / `[`）がある形（`grep -rn x docs --include=*.md`）を実行前に停止する。zsh は既定で `NOMATCH` が有効で、この語全体を「`--include=` で始まるファイル名」を探す glob として評価するので、**cwd に `.md` があっても 0 件**になり（`--include=` で始まる名前のファイルが実在しない限り必ず）、`no matches found` でコマンドが実行されない（bash では同じ文字列が通るので、bash 前提で書いたコマンドが zsh のホストでだけ落ちる）。停止文は検出した語と引用した書き換え案（`--include="*.md"`）を出す。

- 判定の正本は同梱の共有ヘルパ `tests/lib/zsh-glob-nomatch.sh`（この hook は走査面だけを持つ）。引用・エスケープした glob、`$(…)` などの展開結果、`case` のパターン、`[[ ]]` の中、`noglob` 前置、コメント、heredoc 本文は glob として評価されないので止めない。`$(…)` とバッククォートの中のコマンドは実行時に glob されるので走査する
- 発火するのは zsh ホストだけ（`CLAUDE_CODE_SHELL`、無ければ `SHELL` の basename が `zsh`）。bash ホスト（Linux の既定・Windows の Git Bash）では同じ記法が正しく動くので止めない
- 一般のパス glob（`ls *.md`）は cwd の中身次第でマッチするので対象外（呼び出し文字列だけでは真陽性と断定できない）。`rm -f` の未引用 glob は 0 件の回に意図と食い違うため停止し、素の zsh ホストでは `(N)`・`(setopt null_glob; rm -f <glob>)`・`find` を案内するが、Claude Code の Bash は `nobareglobqual` 設定の zsh で動くため案内から `(N)` を外す
- 通し方: `=` の右側を引用する、または bash 前提の手順を `bash <<'EOF' … EOF` で bash に渡す。`nonomatch` を設定済みのシェルなど誤検知の場合は、コマンドの**先頭**へ環境代入 `FF_ZSH_GLOB_ACK=1` を付けて再実行する
- 無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=zsh-glob`
- `jq` 不在・JSON でない入力は素通しする。候補コマンド（`=` の右に glob 文字を含む）でヘルパを読めない・走査が失敗する・引用や展開が閉じないまま終わる・ASDD 設定を検証できないときは理由付きで停止する（fail-closed。面は候補コマンドに限る）
- 既知の限界: 未引用 `$VAR` が単語分割されない形・語頭の `=word`・`$name:修飾子` など、glob 以外の zsh 固有の展開は対象外。変数やコマンド置換で組み立てた語の中身は見えない。区切り語を引用しない heredoc（`<<EOF`）の本文に書いた `$(…)` の中のコマンドも、heredoc 本文をデータとして落とすため見えない

**literal-write ガード（`guard-literal-write.sh`）** — シェルの値が別言語のプログラムへ届かず、ファイル本文が**無音で**変わる Bash 呼び出しを実行前に停止する。止めるのは 5 形: `perl -i` の単一引用符プログラムに入ったシェル変数の綴り（`perl -pi -e 's/x/"$REPO"/' f` の `$REPO` は Perl 変数として展開され、空文字になる）、perl / node が `$ENV{NAME}` / `process.env.NAME` で読む名前を同じ呼び出しが `export` せずに代入している形（`ROW=…; perl -i -pe 'BEGIN{$r=$ENV{ROW}} …'` は空行を挿入する）、インタプリタ（python / node / perl / ruby）へ引用付き heredoc（`python3 - <<'PY'`。`/dev/stdin` の起動と、引数なしの `cat` の heredoc をパイプで受ける起動を含む）で渡すプログラムの二重バックスラッシュの escape（この形は Claude Code 上だけで止める。Claude Code の Bash ツールは 2 本のバックスラッシュを bash へ渡す前に 1 本へ解釈するので、文字列リテラルの中で実際の改行・NUL になって書き込まれる。python は escape として解釈される文字だけを対象にする）、`pwsh` / `powershell` の `-Command` の本文の二重引用符の文字列（`"…"` / `@"…"@`。部分式 `$( … )` の中の文字列を含む）の中のバッククォート + エスケープ文字（`0 a b e f n r t u v`。Markdown のインラインコードを含む置換文字列で `` `b `` がバックスペースになり、照合も書き込みも黙って変わる）、コマンド行の引数（ヒアドキュメントの本文の外）の二重バックスラッシュのうち、1 本へ縮むと bash の値が変わる形（この形も Claude Code 上だけで止める。単一引用符の中はすべて、引用の外は縮んでも同じ値になる末尾と 3 本の連なりを除いてすべて、二重引用符の中は次が `$` / バッククォート / `"` / `\` / 改行のとき、`$'…'` の中は次が値を変えるエスケープ文字のとき。`grep -E "x|\\\\r"` のパターンや `case` の照合の値が黙って変わる。`"D:\\data"` のように縮んでも同じ値になる形は止めない）。停止文は Write / Edit ツールか引用付き heredoc（`cat > <file> <<'EOF'`）への書き換えを案内する（コマンド行の二重バックスラッシュでは、Write ツールで書いたスクリプトファイルを bash で実行する形と、パターンをファイルから `grep -f` で渡す形）。

- 判定の正本は同梱の共有ヘルパ `tests/lib/literal-write-scan.sh`。エスケープ済みの `\$NAME`、二重引用符のプログラム（シェルが先に展開する）、Perl 組み込み変数、`export` / 前置代入 / `set -a` 済みの名前、引数・PR 本文・コメントの中の perl / node / pwsh の綴りは止めない。`bash -c '…'` と `bash <<'EOF'` の中は入れ子として走査する（コマンド行の二重バックスラッシュだけは最上位のコマンドだけを読む）
- バッククォート・バックスラッシュ・非 ASCII で構文エラーになる型は対象外（書き込み前に大きな音で落ちる。導入先の実測で誤検知を抑えられなかった）。ただしコマンド行の二重バックスラッシュは bash の値が変わることだけで止め、変わった値が後段で構文エラーになるか無音で誤った結果になるかは区別しない
- 二重バックスラッシュの escape は、引用付き heredoc でインタプリタへ渡すプログラムの中と、コマンド行の引数（`-c` / `-e` の引数や `--body` の PR 本文も含む）に限って止める。バッククォートは PowerShell の二重引用符の中に限って止める。引用しない heredoc（bash 自身も 2 本を 1 本に畳む）・データ行きの heredoc（`cat > f <<'EOF'`）の本文・PowerShell の単一引用符の文字列と `@'…'@`・`-File` / `-EncodedCommand` は止めない
- 通し方: 誤検知の場合（大文字始まりの Perl 変数を意図して書いた等）は、コマンドの**先頭**へ環境代入 `FF_LITERAL_WRITE_ACK=1` を付けて再実行する。無効化は環境変数 `FF_DEV_TOOLKIT_SKIP=literal-write`
- `jq` 不在・JSON でない入力は素通しする。候補コマンドでヘルパを読めない・走査が失敗する・引用や heredoc が閉じないまま終わるときは理由付きで停止する（fail-closed。面は候補コマンドに限る）
- 既知の限界: `$(…)` の中・`xargs` / `find -exec` の引数として起動する perl / node、ファイルや変数から読むプログラム、python（`os.environ[...]` は未定義なら `KeyError` で落ちる）は走査しない。コマンド行の二重バックスラッシュは最上位のコマンドだけを読み、ヒアドキュメントの本文・入れ子の `bash -c` / `bash <<'EOF'` の本文は読まない。`bash -c '…'` の本文の中の二重引用符や正規表現の括弧式（`[^"\\]`）のように、縮んでも結果が変わらない形も止めることがある（そのときは `FF_LITERAL_WRITE_ACK=1` で通す）

### shell 保存時ガード（PreToolUse / Write・Edit）

**shell 保存時ガード（`guard-shell-save.sh`）** — Write / Edit ツールで `.sh` ファイルを保存する直前に、同梱の 3 つの静的検出器を保存後の内容へ当て、保存前には無かった違反が入るときに保存を止める（登録は `hooks/hooks.json` の `PreToolUse`・`Write|Edit` matcher）。検出器は全件ゲートの横断メタ検査と同じもので、この hook は判定規則を持たず**走査面だけを足す**。

- `$VAR` の直後にマルチバイト文字が続く展開（`tests/lib/mbcs-guard.sh`）: bash 3.2 などは先頭バイトを変数名に取り込み、`set -u` 下では unbound variable で落ちる。`${VAR}` 形で書く
- `pipefail` 配下でパイプの下流に置いた `grep -q`（`tests/lib/pipefail-grep-q.sh`）: 一致が不一致へ反転しうる。here-string / `case` / ファイルを直接渡す形へ書き換える（原理的に小さい payload だけ行末の `# pipefail-safe: <根拠>` で除外できる）
- 終了コードの誤読・握り潰し（`tests/lib/exit-code-guard.sh`）: `| tail` の直後の `$?`、`PIPESTATUS`、ゲート起動の握り潰し。出力をファイルへ受けて `rc=$?` → `exit $rc` まで書く
- 走査するのは保存後のファイル全体で、Edit は現在のファイルへ置換を当てた結果を組み立てる（`pipefail` の設定行が編集箇所の外にあっても判定できる）。既存の違反の持ち越しでは止めない
- `.sh` 以外・JSON でない入力・`jq` 不在では素通しする。`.sh` なのに検出器を読めない・走査が失敗する・Edit 対象の中身を検証できない（NUL を含む・上限超過など）など**判定を完了できないときは理由付きで止める**（fail-closed。面は `.sh` の保存に限る）
- 作業ディレクトリの project の外や、祖先の ACL を検証できない場所（Windows の `%TEMP%` の下の scratchpad など）の `.sh` は、保存前の内容を読み取り境界で読めない。Edit はそこで止めず、**ファイルを読まずに** `old_string` → `new_string` の断片だけを同じ検出器で検査する（`pipefail` は設定ありと仮定）。違反なしは「縮退検査」の 1 行（`systemMessage`。利用者向けの表示で、エージェントには届かない）を残して通し、違反は縮退の旨を本文に添えて deny する。`new_string` の末尾が行継続（`\` / `|` / `&&` / `||`）で終わるときと、境界が場所以外の理由（NUL を含む・開けない権限・ACL を照合できない等）で拒否したときは判定不能で止める。断片の外の綴りと繋がってできる違反は見えないので、追跡対象の `.sh` はコミット前検査と全件ゲートが引き続き見る。作業ディレクトリ自体が `%TEMP%` の下にあると、その中の Edit もすべて縮退検査になる。Write は保存前を空として全文を検査する
- 抜け道: Write / Edit にはコマンド先頭の環境代入が無いため、hook のプロセス環境（ホストの env 設定・起動時の export）へ `FF_SHELL_SAVE_ACK=1` を渡す
- 既知の限界: Bash 経由の書き込み（heredoc・スクリプトからの文字列置換・`sed -i`）は Write / Edit ではないので届かない。その経路はコミット前検査と全件ゲートが受け持つ。パスが `.sh` で終わらない shell スクリプト（拡張子なし・`.bash`）と MultiEdit は対象外。Edit の `old_string` が現在の内容にバイト一致しない（改行コードの差を除いても一致しない）ときは判定不能として止まるので、ファイルの現在の内容から写し直す（保存前を読めない縮退検査では照合しない）

### 全件ゲート走行中ガード（PreToolUse / Edit・Write・MultiEdit・NotebookEdit・Bash）

**全件ゲート走行中ガード（`guard-gate-in-flight.sh`）** — `tests/run-all.sh`（または単体起動の `tests/public-layout/verify.sh`）が走行している間、同じ作業ツリーへのファイル書き込み（`Edit` / `Write` / `MultiEdit` / `NotebookEdit`、および Bash 経由のシェル出力・テキスト置換・ファイル操作・`git add` / `commit` / `checkout` / `reset` 等の git 書き込み）を PreToolUse 境界で停止する。走行中の作業ツリーを途中で書き換えると、実行中 bash スクリプトのオフセットずれや途中変更によりゲート結果が無効になるため。

- **生存判定の共有**: `tests/run-all.sh` と共通のライブラリ `tests/lib/gate-in-flight.sh`（`ff_gate_marker_status`）が `<git-dir>/ff-dev-toolkit/run-all-in-flight/<PID>` を調べ、プロセス不在または開始時刻不一致（PID 再利用）の残骸マーカーは自動回収して通す
- **止めない操作**: ツリー外（scratchpad / `mktemp -d` 等）・`.review-results/`・gitignore 済みのファイル・マーカーの無い別 worktree・読み取り専用の `git status` / `git diff` / `git log` 等は止めない
- **抜け道と解除**: 先に該当ゲートの完了を待つか `TaskStop` / `kill` で止めるのが正規手順。やむを得ず 1 回だけ通す場合は Bash 区間先頭に `FF_GATE_IN_FLIGHT_ACK=1` を付ける（Edit 等は hook のプロセス環境）。セッション全体での無効化は `FF_DEV_TOOLKIT_SKIP=gate-in-flight`
- **fail-closed 境界**: `jq` / `git` 不在・リポジトリ外・マーカー無しは素通し。候補呼び出しで `tests/lib/gate-in-flight.sh` が読めない・壊れている場合、および走行中マーカーが存在する作業ツリーで `tests/lib/review-write-scan.sh` 等の走査不能や `FF_GATE_IN_FLIGHT_ACK=1` の安全検査を行えない書き込みは deny 側へ倒す（`hooks/hooks.json` では `timeout: 30`、`onFailure: "block"` を設定）

## 前提

- [Claude Code](https://docs.claude.com/en/docs/claude-code)（プラグインの第一ターゲット。Codex CLI / Claude Cowork / grok CLI / GitHub Copilot CLI も Claude 形式 marketplace 互換で利用可。詳細は下記「他のツールで使う」）
- [gitleaks](https://github.com/gitleaks/gitleaks) 8.19 以降（`/pre-commit-check`・`/verify-gate`・`/asdd-work` の履歴保存が、秘密情報の検査に使う。無い環境では合格にせず、入れ方を出して止まる）
- Perl（共有版 claim と CHANGELOG の不可視 Unicode 検査・exact-path hard link に必要。フック（更新の確認を除く）が `gh` や `git ls-remote` へ照会するときに時間の上限を掛けるためにも使い、不在時は GNU 版の `timeout`（`gnutimeout`・`gtimeout` の名前も探す）で代える。どちらも無ければ照会を省き、操作を止めうるガードはその旨を通知する。macOS/多くの Linux に同梱）
- Node.js >= 22（MCP サーバー spec-docs の実行に必要。18/20 は EOL のためサポート外）
- マルチAI CLI オーケストレーション（`/multi-*`）を使う場合のみ: Codex CLI / Grok CLI / Copilot CLI のいずれか（オプション。Copilot CLI は `/multi-review` では従量課金のためオプトイン）

## 他のツールで使う

| 環境 | 利用方法 |
|------|----------|
| Claude Code | 上記「インストール」（第一ターゲット） |
| Codex CLI / Claude Cowork | Claude 形式 marketplace を登録して install（CLI / UI は各製品の手順に読み替え） |
| grok CLI | Claude 形式 marketplace を登録して install（v0.2.118 で導入実測。スキルと spec-docs の実行実測は 1.0.0 / 1.0.13。Claude Code 併用時は inspect が Claude 側コピーを優先しうる）:<br>`grok plugin marketplace add feel-flow/ff-dev-toolkit`<br>`grok plugin install ff-dev-toolkit@feel-flow/ff-dev-toolkit` |
| GitHub Copilot CLI | Claude 形式 marketplace を登録して install（v1.0.75 で実機検証済み）:<br>`copilot plugin marketplace add feel-flow/ff-dev-toolkit`<br>`copilot plugin install ff-dev-toolkit@ff-dev-toolkit`<br>導入したスキルは `copilot skill list` の Plugin skills に並ぶ |
| **VS Code + GitHub Copilot** | marketplace の plugin install は不可（IDE 拡張。上記 Copilot **CLI** とは別経路）。`.github/copilot-instructions.md` と `docs/` で方法論を効かせる → **[USING_WITH_VSCODE_COPILOT.md](./USING_WITH_VSCODE_COPILOT.md)** |

grok CLI は marketplace 登録 → インストールに加え、スキルの実行と spec-docs MCP の応答まで確認済み（1.0.0 / 1.0.13）。plugin hooks は認識するが発火しない。Claude Code も同じマシンにあると、Grok の実行時 discovery が Claude 互換スキャンのコピーを優先して `grok plugin install` 実体を影にすることがある。確認は `grok plugin details` と `grok inspect` の path を突き合わせる。ワークフロースキルは SKILL.md（`/pre-commit-check` など）であり、Grok の Rhai `/workflow` ではない。

Copilot CLI で確認したのは marketplace 登録 → インストール → コンポーネントの認識まで（2026-08-02 実測。上記コマンドのとおり本リポジトリ `feel-flow/ff-dev-toolkit` から直接導入して確認）。スキルの明示発火と spec-docs は後続の実行再検証で確認し、自然文は条件付き。

## バージョンと書籍からの参照

書籍からの参照はリリースタグで固定されます。最新の安定版は [Releases](https://github.com/feel-flow/ff-dev-toolkit/releases) を参照してください。

バージョンごとの変更内容は [CHANGELOG.md](./CHANGELOG.md) を参照してください。

### 1.0.0 で約束したもの

1.0.0 から、次の 4 系統のうち「契約」に分類した要素を、互換性を約束する対象にしました。

- skill の起動名（`/ff-dev-toolkit:<name>` など）
- hooks（`hooks/hooks.json` が登録する入口）
- 環境変数（`FF_*` と、`FF_` で始まらない一部の変数）
- 導入先へ配置されるパス

それぞれの何が契約で何が実装詳細（予告なく変えてよい内部）かは、同梱の [PUBLIC-SURFACE.md](./plugins/ff-dev-toolkit/PUBLIC-SURFACE.md) の一覧が正本です。契約側を壊す変更は CHANGELOG の `### 破壊的変更` 節に、復旧の手順と一緒に記録されます。

### 版の上げ方（1.0.0 以降）

版の幅は、その版の CHANGELOG にある分類で決まります。

| CHANGELOG の分類 | 版 |
| --- | --- |
| 「破壊的変更」がある（契約の削除・改名・意味の変更） | major（例 1.2.3 → 2.0.0） |
| 「修正」だけ | patch（例 1.2.3 → 1.2.4） |
| それ以外（追加・変更・削除・ドキュメント・セキュリティ。「修正」と他の分類が混ざる版を含む） | minor（例 1.2.3 → 1.3.0） |

- 内部の変更は、どれだけ大きくても major を上げません。CHANGELOG の「削除」節は内部の要素の削除などを書く節で、契約の要素の削除は「破壊的変更」として扱います
- 契約の要素を削除する（改名で古い名前を消す場合を含む）ときは、最低 1 つ前のマイナー版で、CHANGELOG の `### 変更` 節に「次の major で削除予定」と予告します。予告した版では、古い名前もまだ受け付けます。予告なしには削除しません
- 0.x の版では「破壊的変更」は記録の規約で、破壊的変更を含む版も minor で上げていました

## 0.x からの移行

### 0.x から 1.x への更新

v0.7.0 以降の版（プラグイン名が `ff-dev-toolkit` のもの）を使っている場合は、次の順に更新して Claude Code を再起動します。

```bash
claude plugin marketplace update
claude plugin update ff-dev-toolkit@ff-dev-toolkit
```

- `ff-dev-toolkit@ff-dev-toolkit` は「プラグイン名@marketplace 名」の登録 ID です。別の名前で marketplace を登録している場合は、`claude plugin list` で確認した ID を渡してください（素の名前を渡すと `Plugin not found` で失敗します）
- 更新は Claude Code を再起動してから効きます。既存の会話を再開すると古い版に再接続されるため、新しい会話を始めてください
- Codex CLI では `codex plugin marketplace upgrade ff-dev-toolkit` の後に `codex plugin add ff-dev-toolkit@ff-dev-toolkit` を実行します

### 古い宣言の名前の書き換え

hook を止める宣言と 1 回だけ通す承認は、1.0.0 の前に「`FF_DEV_TOOLKIT_SKIP` に鍵を並べる形」と「`FF_` + 鍵 + `_ACK` の形」へまとめました。まとめる前の個別の名前（旧名）は、v1.1.0 から読みません。旧名で止めていたガードと通知はふたたび動きます（副作用のある 4 つの鍵だけは、旧名が残っていると処理を止めたままにします）。

- 書き換え先の鍵と書き方: 「[hook を止める宣言と 1 回だけ通す承認](#hook-を止める宣言と-1-回だけ通す承認)」
- 旧名と新しい書き方の対応表: 同梱の PUBLIC-SURFACE.md の「[破壊的変更の記録](./plugins/ff-dev-toolkit/PUBLIC-SURFACE.md#破壊的変更の記録)」

hooks が発火するホスト（Claude Code など）では、旧名が環境に残っているとセッション開始時に置き換えを通知します。

### v0.7.0 より前の版（旧名 `dev-toolkit`）から

v0.7.0 でリポジトリ・marketplace・プラグイン名をすべて `ff-dev-toolkit` に改名しました。旧 `dev-toolkit` は更新では移れないため、削除してから入れ直します。

```bash
claude plugin uninstall dev-toolkit@dev-toolkit
claude plugin marketplace remove dev-toolkit
claude plugin marketplace add feel-flow/ff-dev-toolkit
claude plugin install ff-dev-toolkit@ff-dev-toolkit
```

Codex CLI / Cowork で利用している場合も同様に、旧プラグインの削除と marketplace の再登録が必要です（手順は各プラットフォームのプラグイン管理 UI / CLI に読み替え）。

### 旧 Codex standalone copy から

過去の手順で `~/.codex/skills/out-of-scope-issue` をフルコピーしている場合、先に marketplace と plugin を更新し、Codex の新規セッションで `/skills` に `ff-dev-toolkit:out-of-scope-issue` が出ることを確認してください。確認後、旧 standalone copy は drift と重複発火を避けるため削除できます。プラグイン側からユーザー領域を自動削除はしません。

```bash
codex plugin marketplace upgrade ff-dev-toolkit
codex plugin add ff-dev-toolkit@ff-dev-toolkit
```

## 開発とフィードバック

本リポジトリは FeelFlow 内部リポジトリ（SSOT）からの一方向同期で更新されます。バグ報告・改善要望は本リポジトリの Issue で受け付けます。

## ライセンス

[Apache License 2.0](./LICENSE)

Copyright 2026 FeelFlow Inc.
