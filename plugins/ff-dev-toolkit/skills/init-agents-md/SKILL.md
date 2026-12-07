---
name: init-agents-md
description: プロジェクトルートに全AIエージェント共通の入口 AGENTS.md を作成・整備する（docs/ が未作成のプロジェクトでも最小構成で単体生成可）。必要に応じて GitHub Copilot 設定や Multi-CLI エージェントもセットアップする。
---

# /init-agents-md — 共通入口 AGENTS.md 作成・AI開発設定セットアップ

## ASDD 2.0 設定がある場合

最初に[共通設定契約](../asdd-init/references/configuration.md)を読み、`scripts/asdd/config.mjs` の `loadConfig(root)` で対象プロジェクトの `.asdd/config.json` を検証する。以下の従来手順より、合意済みの文書構成・機能スイッチ・ワークフローを優先する。設定なしは従来互換、不正設定は自動処理を止めて診断する。

2.0導入済みの場合は [asdd-init「4. 差分を提示して反映する」](../asdd-init/SKILL.md#4-差分を提示して反映する) の経路を使う。合意済みの情報を再質問せず、選択した文書と共通入口 `AGENTS.md` だけを生成する。手順6の Multi-CLI の自動配置は実行しない。Copilotなど設定形式の対象外ツールを明示依頼された場合は、共通MASTERへの薄い入口を別途提案し、対応済みツールと混同しない。

## プラグインルートの固定（必須）

<!-- ff-dev-toolkit-plugin-root-contract:start -->
同梱resourceを参照する前に `FF_DEV_TOOLKIT_ROOT` を**一度だけ**解決し、実行中は変更しない。

- Claude Codeでは、その呼び出しでホストが渡した `${CLAUDE_PLUGIN_ROOT}` を使う
- grok CLIでは、Bash tool 環境の `${GROK_PLUGIN_ROOT}` があればそれを使う（skill 経路では未設定が普通なので、次項の `FF_DEV_TOOLKIT_SKILL_FILE` を渡す）
- Codexなど他ホストでは、実際に読み込んだこの `SKILL.md` の絶対パスを `FF_DEV_TOOLKIT_SKILL_FILE` として固定し、`skills` が symlink でも物理パス（`cd -P` / `pwd -P`）で `../..` を解決する

このskillを実行するAI hostは、Bash tool呼び出しを組み立てるとき、skill loaderが返した実値で `FF_DEV_TOOLKIT_SKILL_FILE="<このSKILL.mdの絶対パス>"; export FF_DEV_TOOLKIT_SKILL_FILE` を実行し、同じshell script bodyでresourceを呼び出す。placeholderのまま実行したり、cache pathを推測して埋めたりしない。
plugin内ドキュメントの正本は、読み込んだこの `SKILL.md` のdirectoryを基準にした [plugin root固定契約](../../docs-template/05-operations/deployment/multi-cli-review-orchestration.md#ff-dev-toolkit-plugin-root-prerequisite) である。consumerへコピーされた `docs/` や物理CWDを基準に解決しない。
review系resource（`setup-multi-agent.sh` / `multi-agent.sh` / `multi-review.sh`）を直接呼ぶhostだけが、同節のresolver + guard fence全体を読み、handoff設定・guard・resource呼び出しを同じshell script bodyで実行する。そのhostはtask workspace repository rootも `FF_DEV_TOOLKIT_PROJECT_ROOT` として同じBash tool呼び出しへ渡し、現在の物理CWDおよび `git rev-parse --show-toplevel` と一致することを実行前に確認する。review以外のresourceはこのreview専用guardを実行せず、固定したroot配下で各skillが指定するresourceだけを呼出直前に検証する。以下のBash例は、同じtool bodyで固定済みrootを使うcommand断片として扱う。

解決後は同じ絶対パスだけを使い、cache / marketplace / 旧インストール領域を走査して選ばない。
version sortによる版の選び直しや、sidecarを使った別実体への切替も行わない。
解決済みrootまたは必要resourceが消失・不整合になった場合は、別versionへfallbackせず
「ff-dev-toolkit更新後にこのskillを再呼び出してください」と案内して停止する。
<!-- ff-dev-toolkit-plugin-root-contract:end -->

## 対象ファイル

| 区分 | 対象ツール | 生成ファイル | 配置場所 |
|------|------------|-------------|---------|
| 標準（必須・既定） | Claude Code（v2.1.277+）/ Codex CLI / grok CLI / Google Antigravity / 汎用エージェント | `AGENTS.md`（[agents.md](https://agents.md) 標準） | プロジェクトルート |
| 任意（明示指定時のみ） | GitHub Copilot | `.github/copilot-instructions.md` | `.github/` |

- **標準の生成物は `AGENTS.md` のみ**とし、`CLAUDE.md` は自動生成しない。
- **Claude Code の読取条件**: [公式仕様](https://code.claude.com/docs/en/memory#agentsmd)では v2.1.277 以降で `AGENTS.md` を直接読める。ただし既定（フォールバック）では、作業ディレクトリまたは祖先の `CLAUDE.md` / `.claude/CLAUDE.md` / `CLAUDE.local.md` が優先され `AGENTS.md` は無視される（ユーザー共通の `~/.claude/CLAUDE.md` は優先判定から除外）。`/config` の Project instructions が `claude-md` / `managed-only` の場合や旧版でも直接読めない。
- **互換性が必要な場合だけ**: `CLAUDE.md` は読めるが `AGENTS.md` を直接読めない旧環境・設定では、同じルートの `CLAUDE.md` に `@AGENTS.md` の import を置く案を示す（自動作成・ユーザー設定の自動変更はしない）。

## 標準への入口（全ツール共通の境界）

生成するファイル（`AGENTS.md` および任意生成時の `.github/copilot-instructions.md`）は、ツールを問わず **同じ意味の「標準への入口」** を必ず含めます。次の5つの境界を**等価に**生成してください。

1. **MASTER 先行参照** — 作業やコード生成の前に、必ず `docs/MASTER.md` を最初に読む（*Read MASTER.md First*）
2. **索引からの到達** — MASTER.md の索引（各 `docs/NN-*` へのリンク）から、着手するタスクに関連する仕様へ到達する（*Use the MASTER.md index to reach the relevant specification*）
3. **確認プロトコル** — 情報が不足している場合は推測で埋めず、必ず確認を求める（*Information Verification Protocol*）
4. **スコープ外発見のルーティング** — `YAGNI → インライン修正 → Issue 化` の順で必要性と変更境界を判定する
5. **Secrets 露出防止** — secret を stdout/stderr に出すコマンドを実行しない（*Secrets Exposure Prevention*）。エージェントの出力は永続化されるため、値が一度でも出たら「露出」になる

> 生成物がこの5境界を等価に含むことは、`plugins/ff-dev-toolkit/tests/init-agents-md/` の期待生成物 fixture と `verify.sh` で検証する。

## 手順

### 1. 既存ドキュメントの確認（`docs/` 未作成でも単体生成可）

以下のファイルを読み取り、プロジェクト情報を抽出します:

- `docs/MASTER.md` — プロジェクト識別、技術スタック、ルール
- `docs/01-context/PROJECT.md` または `docs/01-business/PROJECT.md` — 要件
- `docs/02-design/ARCHITECTURE.md` — アーキテクチャ
- `docs/03-implementation/PATTERNS.md` — コーディング規約
- `docs/03-implementation/ERRORS.md` — エラー型と外部境界の正規化（エラーハンドリング方針の抽出元。`PATTERNS.md` §3 はその索引）

**`docs/` がまだ存在しないプロジェクトの場合**: `docs/` 不在を理由に中断せず、`README.md`・`package.json`・`Makefile` 等からプロジェクト概要・技術スタック・ビルド/テストコマンドを読み取り（不足情報は推測せずユーザー確認）、手順 4 のテンプレートから **最小構成の `AGENTS.md`** を単体生成します（未作成の `docs/MASTER.md` 参照行は「`/init-docs` または `/asdd-init` で整備する」旨の導線として残し、完了報告で文書初期化を案内する）。

### 2. 生成対象と既存ファイルの保護確認

既定は `AGENTS.md` 単一生成です。GitHub Copilot 用の `.github/copilot-instructions.md` も必要な場合のみ、ホストに構造化質問機能があれば使い、なければ通常の対話で確認します。

- **既存 `AGENTS.md` の保護**: 既に `AGENTS.md` がある場合は上書きしない。内容を確認し、5境界や `docs/MASTER.md` 導線の不足分だけ追記差分を提示し、合意を得てから反映する。
- **既存 `CLAUDE.md` 系の保護と注意喚起**: プロジェクトに既存の `CLAUDE.md` / `.claude/CLAUDE.md` / `CLAUDE.local.md` がある場合も**自動で削除・置換しない**。ただし Claude Code の既定フォールバックではこれらが存在すると `AGENTS.md` が無視されるため、その旨を説明して「`AGENTS.md` へ統合して旧 `CLAUDE.md` を退役する」か「旧環境互換が必要な間だけ `CLAUDE.md` に `@AGENTS.md` import を置く」かを提案する。

### 3. 2 ファイル共通ブロック

2つのテンプレートにある差し込み行 `<!-- init-agents-md:common-block -->` は、生成時に次のフェンスの本文で置き換える（差し込み行そのものは生成物に残さない）。境界4・5と「実測の記録先」は2ファイルで同じ文面にする。

```markdown
## 実測の記録先
実体数・版の一覧・時刻表・スコープ差の注記のような**時間で腐る記述**は、このファイルなどの正本へ書き足さず、`docs/08-knowledge/` の日付付き証跡文書（`YYYY-MM-DD-<slug>-evidence.md`）へ置く。
正本に残してよい範囲と証跡文書の追記規律は、`docs/MASTER.md` の「実測の記録先」を参照する（このファイルへ複製しない）。

## Out-of-Scope Finding Routing
- 現 diff の回帰・現 Issue の AC・既存契約・必須品質ゲート・Critical / Warning は分岐前に現 PR で解消する
- 判定順は `YAGNI → インライン修正 → Issue 化`
- 現在の根拠・利用者影響・受け入れ条件がなければ YAGNI とし、対応も Issue 化もしない
- 必要かつ軽微（仕様判断・別モジュール波及・独立検証・実装 10 行超（テスト・fixture は数えない）のいずれにも明確に該当しない。近傍の設定ファイルの小変更も含む）なら現 PR で修正する
- 仕様判断・別モジュール波及・独立検証・実装 10 行超のいずれかに明確に該当するなら Issue 化ルートへ進む（仕様判断・波及の 2 軸は不確かでも Issue 化へ倒す）。同一 PR からの複数発見は既定で 1 Issue に束ねる
- Issue 化の前に類似 Issue を検索し、同じ完了条件なら既定はコメントでまとめる。本文 AC は明示許可と競合確認がある場合だけ最小追記する
- 完了条件が独立する場合だけ、既存 Issue と関連付けた新規 Issue を作成する

## 🚨 Secrets Exposure Prevention
- secret を stdout/stderr に出すコマンドを実行しない（境界5）。エージェントの出力（トランスクリプト・ログ・PR コメント）は永続化され、値が一度でも出たら「露出」としてローテーション判断が必要になる
- env ファイル・プロセス環境の全ダンプを禁止（`cat .env*` / `printenv` / `env` / `console.log(process.env)` 等）。個別キーでも値全体を出さない（`printenv KEY` / `echo $KEY` を含む）
- secret を読み込む CLI に `--debug` / `--verbose` を付ける前に、失敗時に何をダンプするかを確認する。不明なら付けない
- 値の診断・ログ出力は prefix（先頭5字）+ length まで
- 露出した場合は隠さず即報告し、露出したキーと範囲を列挙する
- [プロジェクトの技術スタックから、対象となる secret（接続文字列・署名鍵・API キー等）と、それを出力し得る具体的コマンドを検出して列挙する。例示のコマンドはそのまま転記せず、実際に使うスタックのものへ置き換えること（例示: `supabase --debug` / `vercel env pull /dev/stdout` / `gh auth token` / `stripe config --list`）]
```

<!--ecdecf9b9b508495-->
分類: 禁止例: secret を出し得るコマンドの検出例であり実行指示ではない。MCP で token 取得へ置換せず、禁止対象の記述として残す

### 4. AGENTS.md の生成（標準・全エージェント共通）

`AGENTS.md` は [agents.md](https://agents.md) 標準に沿ったクロスエージェントの共通入口で、プロジェクトルートに生成します:

```markdown
# AGENTS.md

Claude Code / Codex CLI / grok CLI / Google Antigravity / 汎用 AI エージェント共通の開発ガイド（[agents.md](https://agents.md) 標準）。
詳細は複製せず、正本（`docs/MASTER.md` 等）を参照する。

## 🚨 MANDATORY: Read MASTER.md First
作業やコード生成の前に、必ず `docs/MASTER.md` を最初に読む（境界1）。
関連仕様には MASTER.md の索引から到達する
（Use the MASTER.md index to reach the relevant specification）（境界2）。

## Project Overview
[docs/MASTER.md または README から抽出：プロジェクト識別・目的・対象ユーザー]

## Tech Stack
[docs/MASTER.md または package.json 等からの技術スタック]

## Build & Test Commands
[package.json / Makefile 等から検出]

## Coding Style
[docs/03-implementation/PATTERNS.md / ERRORS.md から抽出]
- Never use magic numbers — extract to named constants

## Commit & PR Guidelines
- Issue 起票 → ブランチ → 実装 → テスト → push → PR → セルフレビュー（PR の head SHA を対象に 1 回）→ fix commit → マージ
- コミットは `<type>: #<issue> <subject>`（マージ後の項目が残る Issue は `<type>(#<issue>): <subject>` と `Refs #<issue>`）

<!-- init-agents-md:common-block -->

## 🚨 Information Verification Protocol
情報が不足している場合は推測せず、必ず確認を求める（境界3）。
[MASTER.md の確認プロトコルを含める]
```

### 5. copilot-instructions.md の生成（任意・GitHub Copilot 利用時）

GitHub Copilot 設定も選択された場合のみ、以下の構造で `.github/copilot-instructions.md` を生成します:

```markdown
# GitHub Copilot Instructions

## 🚨 MANDATORY: Read MASTER.md First
Before generating any code suggestions, you MUST read `docs/MASTER.md` first（境界1）.
Use the MASTER.md index to reach the relevant specification for your task（境界2）.

## Project Overview
[PROJECT.md からの要約]

## Technology Stack
[MASTER.md からの技術スタック]

## Coding Standards
[PATTERNS.md からの抽出]

## Key Architecture Decisions
[ARCHITECTURE.md からの要約]

<!-- init-agents-md:common-block -->

## 🚨 Information Verification Protocol
When information is missing, DO NOT make assumptions — always ask for confirmation（境界3）.
[MASTER.md の確認プロトコルを含める]

## Reference Documents
- docs/MASTER.md — Central coordination document (read this first)
- docs/01-context/PROJECT.md — Project vision and requirements
- [その他のドキュメントリンク]
```

### 6. Multi-CLI Agent Orchestrator のセットアップ（任意）

Multi-CLI レビュー構成を使うプロジェクトでは、セットアップスクリプトを実行して Multi-CLI Agent Orchestrator（review / explore / implement の3タスク）を構成します:

```bash
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/setup-multi-agent.sh"
```

処理内容はスクリプトのヘッダ「概要」と実行時の出力を参照する。

セットアップ完了後、以下で利用できます（いずれも本プラグイン同梱）:

- スキル: `/multi-review` / `/multi-explore` / `/multi-implement`
- ターミナル: `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task <review|explore|implement>`

- 設定のカスタマイズ: プロジェクト側に `.claude/agent-config.yaml` を置くとプラグイン同梱のデフォルト設定より優先される。**どのキーが実際に読まれるか**の正本は [Multi-CLI Agent Orchestration の「実際に読まれるキー」](../../docs-template/05-operations/deployment/multi-cli-agent-orchestration.md#実際に読まれるキー)（説明をここへ複製しない）

### 7. 完了報告

生成・更新したファイルの一覧と要約を表示してください。以下も併せて報告します:

- `AGENTS.md` を作成したか、既存のため保持・追記したか（ファイルの作成だけで読み込み済みとは報告せず、Claude Code では次のセッションで `/memory` により確認する旨を案内）
- `docs/` が未作成だった場合は、次のステップとして `/init-docs`（または `/asdd-init`）の実行を案内
- 既存の `CLAUDE.md` / `.claude/CLAUDE.md` / `CLAUDE.local.md` が残存している場合は、Claude Code のフォールバック優先による `AGENTS.md` 無視への注意と移行・`@AGENTS.md` 互換案
- Multi-CLI Agent Orchestrator を実行した場合はその結果

### 8. （任意）ACE autonomous テンプレートの案内

ユーザーが **ACE ナレッジキャプチャの autonomous 化**（post-merge → subagent → worktree）に関心を示した場合、または Multi-CLI / Git 運用の文脈で自動化を聞かれた場合のみ、利用中のホストの質問機能または通常の対話で希望を確認する。

- **オプション例**: 「案内する」/「スキップ」
- **案内する**を選んだ場合: `${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/ace-autonomous.md`、`${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace/`、`${FF_DEV_TOOLKIT_ROOT}/docs-template/.claude/agents/ace-capture.md` テンプレのコピー先、環境変数（`ACE_SUBAGENT_ENABLED` / `ACE_SUBAGENT_AUTO_MERGE` / `ACE_GARDEN_WALL_PATHS`）の **明示 opt-in** を説明する。

## 重要ルール

- 既存ファイルがある場合は上書き前に必ず確認すること
- docs/ やプロジェクト実態の内容を正確に反映すること（推測で情報を追加しない）
- 生成するファイル（`AGENTS.md` および任意生成時の `.github/copilot-instructions.md`）には、ツールを問わず「標準への入口」の5境界を等価に含めること
- 標準生成物は `AGENTS.md` 単一とし、`CLAUDE.md` を自動生成しないこと（既存 `CLAUDE.md` の自動削除もしない）
- 生成後、ファイルの内容をユーザーに確認してもらうこと
- 生成後に `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/workflow-doctor.sh" --root "$(git rev-parse --show-toplevel)" --offline` を実行し、生成した入口が「スコープ外発見の YAGNI・インライン・Issue 化」の判定順（YAGNI → インライン → 既存 bundle へ追記 → bundle 単位で新規）と矛盾しておらず、旧 `CLAUDE.md` による隠蔽が無いか確認する（正本は `/workflow-doctor`）
