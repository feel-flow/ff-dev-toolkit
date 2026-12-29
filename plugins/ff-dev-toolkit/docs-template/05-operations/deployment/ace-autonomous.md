# ACE ナレッジキャプチャの autonomous 化（subagent + worktree）

> **Parent**: [DEPLOYMENT.md](../DEPLOYMENT.md) | **関連**: [ace-cycle.md](./ace-cycle.md) | [knowledge-management.md](./knowledge-management.md) | [ACE フレームワーク概念](https://github.com/feel-flow/ai-spec-driven-development/blob/develop/docs/ACE_FRAMEWORK.md)

## 概要

従来は PR マージ後に開発者が `/ace-curate` 等を手動実行し、セッション内で LLM が Playbook を直接編集する運用でした。Playbook が肥大化するほど **ユーザー拘束** と **編集 drift リスク** が増えます。

**autonomous パターン**では、マージ完了後に **別プロセス**（例: `claude -p` + `nohup` + `disown`）で **専用 subagent** を起動し、**独立した git worktree** 上で Generate → Reflect → Curate → draft PR までを完結させます。条件を満たす場合のみ **squash マージを自動化** し、親の Claude Code セッションから切り離します。

## 推奨セットアップ（テンプレート）

以下をプロジェクトにコピーし、パス・環境変数を調整してください。

| 種別                        | テンプレートパス（本リポジトリ）                                                                       | 配置先の例                             |
| --------------------------- | ------------------------------------------------------------------------------------------------------ | -------------------------------------- |
| Subagent 定義               | [`docs-template/.claude/agents/ace-capture.md`](../../.claude/agents/ace-capture.md)                   | `.claude/agents/ace-capture.md`        |
| 起動オーケストレータ        | [`docs-template/scripts/ace/run-subagent.sh`](../../scripts/ace/run-subagent.sh)                       | `scripts/ace/run-subagent.sh`          |
| カテゴリ肥大化検知          | [`docs-template/scripts/ace/check-category-size.ts`](../../scripts/ace/check-category-size.ts)         | `scripts/ace/check-category-size.ts`   |
| post-merge からの呼び出し例 | [`docs-template/.claude/hooks/post-merge.ace.sample.sh`](../../.claude/hooks/post-merge.ace.sample.sh) | 既存の post-merge に追記または参考実装 |
| 導入手順                    | [`docs-template/scripts/ace/README.md`](../../scripts/ace/README.md)                                   | （参照のみ）                           |

詳細なインストール手順は [scripts/ace/README.md](../../scripts/ace/README.md) を参照してください。

## 実行モデル（全体像）

```text
post-merge hook（任意）
  → feature flag ON のときのみ
  → scripts/ace/run-subagent.sh
       → 排他ロック（mkdir ベース等）
       → git worktree add（専用ディレクトリ）
       → claude -p --agent ace-capture --permission-mode bypassPermissions（例。隔離した環境だけで使う。下の注記）
       → draft PR / 条件付き squash merge
       → worktree 削除・ロック解放
```

- **親セッションからの分離**: `nohup` / `disown` 等でシェルジョブを切り離し、マージ直後にターミナルを閉じても継続可能にします。
- **`bypassPermissions` は隔離した環境だけで使う**: 上の例は、確認をすべて省く全権限のモードを指定している。worktree はファイルの作業場所を分けるだけで、認証情報やネットワークからは隔離しない。この指定は、認証情報を置いていない使い捨てのコンテナ・VM の中だけで使い、`.claude/settings.json` の既定にしない。普段の端末で動かすなら、`--permission-mode` を付けず、必要な操作だけを `permissions.allow` に入れる。`/asdd-init` が `ask` に入れた操作（`git push` や `gh pr create`）は、承認する人がいない `claude -p` では実行されないので、自動で進めると決めた操作だけを `allow` へ移す。
- **`ACE_CLAUDE_CMD`**: 信頼できる固定コマンドのみを設定し、未検証の外部入力を連結しないこと（シェルインジェクション対策）。
- **garden wall**: 変更を許可するパスを **環境変数 `ACE_GARDEN_WALL_PATHS`**（カンマ区切り）でホワイトリスト化し、自動マージ時の blast radius を限定します（プロジェクトごとに必ず設定）。
- **Git の使い分け**: リポジトリルートや ref の解決には `git rev-parse` 等の **スクリプト向けコマンド** を使い、worktree のライフサイクルは `git worktree` に任せます（低レベル API での再実装は非推奨）。

### Git hook と環境変数

GUI の Git クライアントや一部の CI では、マージ実行時に **`ACE_GARDEN_WALL_PATHS` が空のまま** `post-merge` が動き、`run-subagent.sh` が exit 2 になることがあります。対策として次を推奨します。

1. リポジトリに **`.ace-capture/hook-env.sh`**（git 管理するかしないかはチーム方針で決定）を置き、`export ACE_GARDEN_WALL_PATHS=...` など必要な変数を記述する。
2. `post-merge.ace.sample.sh` と同様に、hook の先頭で `source "${REPO_ROOT}/.ace-capture/hook-env.sh"` を実行する（サンプルは既にこの source を含む）。

### 排他ロックの腐敗（mkdir ロック）

異常終了で `.ace-capture/instance.lock` が残ると、以降の実行が常にスキップされます。手動で **`rmdir .ace-capture/instance.lock`**（空ディレクトリであることを確認）して解除してください。長期運用では mtime に基づく stale 解除を独自に足す選択肢もあります。

## 4 ガード（自動マージ前の最低限）

1. **Path whitelist**: `ACE_GARDEN_WALL_PATHS` 外への変更がないこと（PR diff で検証）。
2. **検証コマンド通過**: プロジェクトで定めた `ace:check` / `ace:verify` 等が成功すること。
3. **ブランチ・PR タイトル規約**: 自動 PR がチームの命名規則に従うこと。
4. **削除・追加比**: 意図しない大規模削除がないこと（閾値はプロジェクトで定数化）。

## Feature flags（デフォルト無効）

**デフォルトは無効**とし、`.claude/settings.local.json` の env や CI のシークレットで **明示 opt-in** してください。

| 変数                           | 意味                                                  | 推奨初期値                                                                                   |
| ------------------------------ | ----------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| `ACE_SUBAGENT_ENABLED`         | post-merge 等から subagent 起動を行うか               | `0`（無効）                                                                                  |
| `ACE_SUBAGENT_AUTO_MERGE`      | ガード通過後に squash マージまで自動で行うか          | `0`（無効）                                                                                  |
| `ACE_GARDEN_WALL_PATHS`        | 編集を許可するパス（カンマ区切り）                    | プロジェクト固有（必須で設定）                                                               |
| `ACE_PLAYBOOK_PATH`            | `check-category-size.ts` が読む Playbook ファイル     | 例: `docs/08-knowledge/PLAYBOOK.md`                                                          |
| `ACE_MAX_ENTRIES_PER_CATEGORY` | カテゴリあたりのブロック上限（exit 1）                 | 省略時は `380`。**非数値や 0 以下は無効**として既定値にフォールバックし、stderr に警告を出す |
| `ACE_WARN_ENTRIES_PER_CATEGORY` | カテゴリあたりの refine 目安（警告のみ）              | 省略時は `130`。ブロック上限以上なら警告段は出さない |
| `ACE_MAX_ENTRY_LINES`          | 1 エントリの行数バジェット（行数上限の導出元）         | 省略時は `15`。**非数値や 0 以下は無効**として既定値にフォールバックし、stderr に警告を出す   |
| `ACE_MAX_PLAYBOOK_LINES`       | 行数上限を固定値で上書きする（**警告のみ・非ブロック**） | 省略時は**件数から導出**（`ヘッダ + 件数 × (ACE_MAX_ENTRY_LINES + 1)`）。明示指定時のみ固定上限。**非数値や 0 以下は無効**として既定値 `800` にフォールバックし、stderr に警告を出す |

## Shadow 運用（段階導入）

1. `ACE_SUBAGENT_ENABLED=1` かつ `ACE_SUBAGENT_AUTO_MERGE=0` で **draft PR のみ**自動生成し、人間がレビュー。
2. 3〜5 PR 程度で成功率・ロールバック有無を記録（[CASE_STUDIES.md](https://github.com/feel-flow/ai-spec-driven-development/blob/develop/docs/CASE_STUDIES.md) へ追記可能）。
3. 問題なければ `ACE_SUBAGENT_AUTO_MERGE=1` を限定メンバーまたは特定ブランチのみで有効化。

## Playbook 肥大化とスコープ外発見のルーティング

カテゴリあたりのエントリ数が閾値を超えた場合、**subagent 内で分割作業を続けない**方針を推奨します。`check-category-size.ts` が検知したら、[workflow-principles.md 原則2](./workflow-principles.md) で YAGNI / インライン / Issue 化を判定します。Issue 化する場合は類似 Issue を先に検索し、同じ完了条件なら既定は既存 Issue へのコメントで集約します。本文 AC は明示許可と競合確認がある場合だけ最小追記し、独立する場合だけ関連 Issue を作成します。

あわせて `check-category-size.ts` は Playbook の**総行数**も報告し、**件数から導出した上限**（`ヘッダ行数 + 件数 × (ACE_MAX_ENTRY_LINES + 1)`）を超えると**警告のみ**（exit code は変えない）を出す。件数ゲート（exit 1）とは独立しており、超過は ACE の追記を止めない。導出上限の超過は「ファイルが大きい」ではなく「**1 エントリが太い**（行数バジェット違反）」の意味なので、第一対応は旧テーブル形式の正準化であり、分割・アーカイブの必要性は上記ルールで判断する。

PLAYBOOK.md と同階層に `playbook/*.md`（カテゴリ別分割ファイル）がある場合、`check-category-size.ts` は自動検出して集計対象に含める（索引ファイル + 全サブファイルの合算で件数ゲート・行数警告を判定し、ファイルごとの行数も個別に報告する）。分割済みレイアウトの詳細は [PLAYBOOK.md §ファイル分割ルール](../../08-knowledge/PLAYBOOK.md#ファイル分割ルール) を参照。

実行例:

```bash
npx --yes tsx scripts/ace/check-category-size.ts path/to/PLAYBOOK.md
```

## レビュー戦略（任意）

docs-only の自動 PR で、構造検証（例: `ace:verify`）が CI で保証できる場合、**Copilot 等の API クォータを人間の PR に温存**する目的で、自動 PR のレビューをスキップする判断をチームで取ることがあります。セキュリティ・コンプライアンス要件に合わせて必ず合意してください。

## 関連 Issue・実装参照

- 本フレームワークへのテンプレ追加: [GitHub #367](https://github.com/feel-flow/ai-spec-driven-development/issues/367)

## Changelog

### [1.2.0] - 2026-11-18

#### 変更

- 件数ゲートのブロック上限の既定値の記載を、`check-category-size` の既定値の更新（380 件）に合わせて更新した

### [1.1.0] - 2026-08-31

#### 変更

- `ACE_MAX_ENTRIES_PER_CATEGORY` の省略時の値を、`check-category-size` の既定値の更新に合わせて更新した

### [1.0.1] - 2026-04-27

#### 変更

- PR レビュー反映: hook 用 `hook-env.sh`、`ACE_MAX_ENTRIES_PER_CATEGORY` 無効時の警告、ロック腐敗の手順、エントリ ID 正規表現を 3 桁以上に拡張

### [1.0.0] - 2026-04-27

#### 追加

- autonomous 化パターンの推奨ドキュメントとテンプレート一式（Issue #367）
