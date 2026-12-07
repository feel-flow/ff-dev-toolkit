---
name: ace-setup
description: プロジェクトに ACE (Agentic Context Engineering) フレームワークを対話形式でセットアップする
---

# /ace-setup — ACE フレームワーク セットアップ

## ASDD 2.0 設定がある場合

最初に[共通設定契約](../asdd-init/references/configuration.md)を読み、`scripts/asdd/config.mjs` の `loadConfig(root)` で対象プロジェクトの `.asdd/config.json` を検証する。以下の従来手順より、合意済みの文書構成・機能スイッチ・ワークフローを優先する。設定なしは従来互換、不正設定は自動処理を止めて診断する。

`features.ace=false` のとき、ワークフローからの自動実行・Playbook作成・収集・整理を行わない。ユーザーがACEを明示依頼した場合は依頼範囲で実行するが、永続設定を勝手に変更しない。完了後の振り返りも `features.retrospective` が有効な場合だけ自動実行する。

プロジェクトに ACE (Agentic Context Engineering) フレームワークをセットアップします。
対話形式で配置先やAIツールの設定を確認しながら進めます。テンプレートはすべて本プラグインに同梱されており、ネットワークアクセスは不要です。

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

<!-- ff-dev-toolkit-plugin-root-guard:start -->
固定したrootが消えた状態で手順を先へ進めないため、同梱resourceを呼ぶBash tool呼び出しの本文冒頭で次のguardを実行する。手順書のguardは実行環境の `set -e` を仮定できないので、`||` の右辺で `false` を返す形ではなくifで構造的に停止する。

```bash
if [ -z "${FF_DEV_TOOLKIT_ROOT:-}" ] || [ ! -d "${FF_DEV_TOOLKIT_ROOT}" ]; then
  echo "ff-dev-toolkit更新後にこのskillを再呼び出してください（plugin rootが解決できません）" >&2
  exit 2
fi
```

<!-- ff-dev-toolkit-plugin-root-guard:end -->

## 前提

- git リポジトリで作業中であること
- `docs/` ディレクトリと `docs/MASTER.md` が存在すること（`/init-docs` 済み推奨）
- `/init-docs` は ACE の最小構成（本スキル Step 3 の 3 文書）も配置する。その場合に本スキルが担うのは Step 4 の AI ツール固有の設定と、配置先に無い文書の補完である（`08-knowledge/` の配置手順の正本は本スキル Step 3 で、`/init-docs` はそれを呼ぶ側）

## 手順（対話型セットアップフロー）

### Step 1: 前提確認

以下を自動チェックする:

1. **`docs/` ディレクトリの存在確認** — 存在しない場合: 「`docs/` が見つかりません。先に `/init-docs` を実行してドキュメント構造を初期化してください」と表示し、**セットアップを中止**する
2. **`docs/MASTER.md` の存在確認** — 存在しない場合: 同様に `/init-docs` の実行を推奨し、**セットアップを中止**する
3. **PLAYBOOK.md の既存チェック** — `docs/08-knowledge/PLAYBOOK.md` が既に存在する場合は、まずエントリの有無を確かめる（frontmatter の `ace_entry_count` と `### ACE-` 見出し）:
   - **エントリ 0 件（`/init-docs` が作成した直後の Playbook を含む）**: 選択肢を出さず、**既存の PLAYBOOK.md を上書きせずに不足分だけを追加する**。Step 2 の配置先はその PLAYBOOK.md の実配置から決め、Step 3 は配置先に無いファイル（`ace-cycle.md` / `ace-domain.md`）だけを配置する。Step 4（AI ツール固有の設定）は未設定の分を行う。Step 5 の「状態」列は PLAYBOOK.md を「スキップ（既存を保持）」とする
   - **エントリが 1 件以上ある**: ユーザーに選択肢を提示する
     - **(a) セットアップを中止** — 既存の PLAYBOOK.md を維持する
     - **(c) 既存内容を保持して更新** — 下の「既存環境のdomain更新」へ進む。既存利用者への推奨。
     - **(b) バックアップして続行** — 既存ファイルを `PLAYBOOK.md.bak` にリネームして新規作成する

### Step 2: 配置先の確認

ユーザーに以下のデフォルトパスを提示し、変更するか質問する:

| ファイル     | デフォルトパス                               |
| ------------ | -------------------------------------------- |
| PLAYBOOK.md  | `docs/08-knowledge/PLAYBOOK.md`              |
| ace-cycle.md | `docs/05-operations/deployment/ace-cycle.md` |
| ace-domain.md | ace-cycle.md と同じディレクトリ |

### Step 3: ファイル配置（同梱テンプレートから）

配置先ディレクトリが存在しない場合は自動作成し、以下を配置する:

1. **PLAYBOOK.md** — `${FF_DEV_TOOLKIT_ROOT}/docs-template/08-knowledge/PLAYBOOK.md` をコピーし、以下を調整:
   - エントリ一覧セクション内のサンプルエントリ（`ACE-000-*`）は索引テーブルごと削除し、空の状態にする。**「`ACE-000-*` は書き方の見本」と説明している引用ブロックも併せて削除する**（配置後のプロジェクトには該当エントリが無いため）
   - Frontmatter の `owner` をユーザーのプロジェクト情報で置換する
   - Frontmatter の `created` / `updated` を今日の日付、`ace_entry_count` を `0`、`version` を `1.0.0` にする
   - Changelog セクションは `[1.0.0]` の初版のみ残す
   - エントリ本体のカテゴリ別分割ファイル（`playbook/<category>.md`）は最初のエントリ追記時に `/ace-curate` が作成するため、この時点では作らなくてよい
2. **ace-cycle.md** — `${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/ace-cycle.md` をコピーし、同じディレクトリに `ace-domain.md` も配置する（同梱契約への相対参照を保持）。独自配置ではPLAYBOOKと各文書間の相対リンクを実配置に合わせる。コピー後に以下を調整する:
   - `ace-cycle.md` の Changelog セクションはテンプレート自身の改訂履歴なので削除し、`[1.0.0] - <今日の日付>` の初版 1 件だけにする（`YYYY-MM-DD` のまま残さない）。`ace-domain.md` は Changelog を持たないので調整不要
   - 配置した PLAYBOOK.md に残る `ff-dev-toolkit ADR-NNN` は**本プラグインのソースリポジトリの ADR** を指す出典表記で、導入先の `DECISIONS.md` の採番とは別体系である。導入先の ADR 番号へ読み替えたり、導入先の `DECISIONS.md` へ転記したりしない
   - 配置対象外の文書（`git-workflow.md` / `ace-autonomous.md` / `knowledge-management.md`）への参照は、角括弧リンクではなくコピー元を示す案内テキストになっている。必要になった時点で案内のパスからコピーする（この 3 文書が配置先のリンクを切らないことは `tests/docs-template-portability/` が検証する）

配置後は同梱ゲートで導入を確かめる。エントリ 0 件は frontmatter の `ace_entry_count: 0` の宣言があれば正常として扱われ、3 本とも exit 0 になる（宣言が 1 以上のまま見出しが 0 件なら exit 2 で止まる）:

```bash
ACE_GATES="${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace"
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${ACE_GATES}/sync-playbook-frontmatter.ts" docs/08-knowledge/PLAYBOOK.md --check &&
  FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${ACE_GATES}/check-category-size.ts" docs/08-knowledge/PLAYBOOK.md &&
  FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${ACE_GATES}/check-entry-format.ts" docs/08-knowledge/PLAYBOOK.md
```

### Step 3-b: 形式ゲートの allowlist 初期化（既存プロジェクトのみ）

**新規プロジェクト（Step 3 で同梱テンプレートから PLAYBOOK.md を作成した場合）はこの手順を飛ばす。** エントリが 0 件なので `legacy-format-allowlist.txt` は不要で、「allowlist 不在 = strict」が正しい既定である。

既存の PLAYBOOK.md を引き継ぐプロジェクト（Step 1 で (a) 中止を選び、形式ゲートだけを後から導入する場合を含む）に旧テーブル形式（`| フィールド | 値 |` ヘッダ + Insight/Context/Action ブロック）のエントリが残っているときは、**導入時に 1 回だけ**次を実行して allowlist を初期化する。手作業で ID を抽出して列挙しない:

```bash
# 次の 2 つのうち 1 本だけを実行する
# (1) scripts/ace/check-entry-format.ts を配置済みの場合
npx --yes tsx scripts/ace/check-entry-format.ts --init-allowlist docs/08-knowledge/PLAYBOOK.md
# (2) 配置していない場合はプラグイン同梱のテンプレートを直接叩く（インストール不要）
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace/check-entry-format.ts" --init-allowlist docs/08-knowledge/PLAYBOOK.md
```

- 記録されるのは**導入時点で旧形式だったエントリの ID だけ**（正準フォーマットのエントリは記録しない）。旧形式が 0 件ならファイル自体を作らない
- 既存 allowlist は上書きしない。ID 集合が一致すれば書き込まず成功し（冪等 — 再実行の差分はゼロ）、一致しなければ差分を表示して exit 1 で止まる
- **初期化後に足した旧形式の新規追記は自動追加されない**（形式ゲートが exit 1 で拒否する）。allowlist は既存エントリの読み取り互換のためのものであり、新規追記の抜け道ではない
- exit 2（未閉コードフェンス・エントリ見出しとして認識されない `### ACE-` 行）は**何も書き込まずに**止まる。ID 集合がずれるためで、指摘された箇所を直してから再実行する
- 初期化後は形式ゲート本体（`--init-allowlist` なしの実行）が exit 0 になることを確認する

### Step 4: AIツール固有の設定

ユーザーに対象 AI ツールを確認する（複数選択可）:

- **(a) 全AIエージェント共通（Claude Code v2.1.277+ / Codex CLI / grok CLI / Google Antigravity）** — `/ace-curate` コマンドは**本プラグインが提供するため追加設定は不要**（プロジェクトへのコマンドコピーも不要）。PLAYBOOK.md の配置先を Step 2 でデフォルトから変更した場合のみ、その旨を `AGENTS.md` に記録するよう案内する。**読み側の配線は必須**: `AGENTS.md` へ「着手前に `/knowledge-lookup` で ACE Playbook と観測台帳（`docs/08-knowledge/OBSERVATIONS.md`。`/retrospective` が作成する）の両方を引く。`promoted` / `mitigated` は対策あり、`active` だけが未対策」を 1 行書き、台帳の配置パスを併記する（Claude Code v2.1.277 以降も `AGENTS.md` を直接読むため共通入口は `AGENTS.md` 1 本とする — ADR-099。既存の `CLAUDE.md` を残している導入先では `CLAUDE.md` が優先され `AGENTS.md` が無視されるため、移行・統合するか同じ行を `CLAUDE.md` へも書く／`@AGENTS.md` import を案内する）。書き側（`/retrospective`）は自動で台帳を作るが、読む導線は入口文書に書かないと届かない（実測: 導入先で Playbook の参照は 12 ファイル以上から辿れたのに、台帳を参照するファイルは 0 だった）。repo-local の ACE lookup スキルを既に持つ導入先は、その探索対象へ台帳を加えるか `/knowledge-lookup` へ寄せ、引く動作を 2 つ並べない
- **(b) GitHub Copilot** — `.github/copilot-instructions.md` に ACE 運用ルールを追記

(a)〜(b) の指示ファイルへ追記する ACE 運用ルールは、配置済みの `docs/05-operations/deployment/ace-cycle.md`（3フェーズ手順）と PLAYBOOK.md の「運用ルール」「エントリID規則」セクションを要約して生成する。最低限含めるもの:

- PLAYBOOK.md の配置場所（Step 2 で確定したパス）
- 着手前の参照経路: `/knowledge-lookup` で PLAYBOOK と観測台帳（`docs/08-knowledge/OBSERVATIONS.md`）の両方を引くこと。台帳の `promoted` / `mitigated` は対策あり、`active` だけが未対策
- PRマージ後、または明示指定資料とIssueから Generate（知見抽出）→ Reflect（評価・分類・既存照合）→ Curate（増分追記）を実行すること。PRからの通常収集でもdomainを標準対象とし、資料指定や追加opt-inは不要。domainはace-domain.mdの根拠・確認状態・反映先契約に従い、設計書反映はace-refineの別PRとする
- 採番はPR由来なら **PRスコープ式**（`ACE-<PR番号>-<連番>`）、資料単独ならIssueスコープ式（`ACE-i<Issue番号>-<連番>`）。末尾追記のみ・既存本文の書き換え禁止、カウンターはインクリメントのみ
- 詳細手順は `docs/05-operations/deployment/ace-cycle.md` を参照すること

既存ファイルの場合は追記前に内容を確認し、`## ACE` 等の ACE 関連セクションが既に存在する場合は**スキップ**する。ファイルが存在しない場合は新規作成する。

### Step 5: 完了確認

以下の形式で配置結果を表示する（「状態」列は実際の結果に応じて 新規作成 / スキップ / バックアップ後作成 / 追記 などを記載）:

```markdown
## ACE セットアップ完了

以下のファイルを配置しました:

| ファイル                   | パス                                                       | 状態     |
| -------------------------- | ---------------------------------------------------------- | -------- |
| PLAYBOOK.md                | docs/08-knowledge/PLAYBOOK.md                              | 新規作成 |
| ace-cycle.md               | docs/05-operations/deployment/ace-cycle.md                 | 新規作成 |
| ace-domain.md              | docs/05-operations/deployment/ace-domain.md                | 新規作成 |
| 指示ファイル（選択ツール） | .github/copilot-instructions.md / AGENTS.md | 追記     |

## 次のステップ

1. PRマージ・cleanup 後に ACE サイクルを実行してみましょう:
   - Claude Code: `/ace-curate` コマンドを実行
   - Copilot / Codex 等: 指示ファイルの ACE 運用ルールに従い「ACEサイクルを実行してください」と指示
```

### （任意）ACE autonomous テンプレートの案内

ユーザーが **マージ後の ACE を subagent + worktree で自動化**したい場合のみ、`${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/ace-autonomous.md` と `${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace/` をコピー先の目安とともに案内する。feature flag（`ACE_SUBAGENT_ENABLED` 等）は**デフォルト無効**で開始することを必ず伝える。

## 参考（任意参照）

- ACE フレームワークの理論的背景・詳細ガイド: <https://github.com/feel-flow/ai-spec-driven-development/blob/develop/docs/ACE_FRAMEWORK.md> / <https://github.com/feel-flow/ai-spec-driven-development/blob/develop/docs/ACE_SETUP.md>（本コマンドは同梱テンプレートのみで完結するため、参照は必須ではない）

## 注意事項

- 既存ファイルがある場合は上書きせず、ユーザーに確認すること
- 配置先ディレクトリが存在しない場合は自動作成すること
- `/ace-curate` は本プラグインが提供するため、コマンドのコピーは不要（Playbook はプロジェクトの `docs/08-knowledge/PLAYBOOK.md` に配置する）

## 既存環境のdomain更新

1. AGENTS.md / CLAUDE.md / docs索引から既存PLAYBOOKとace-cycleの実配置を確認する。`docs/08-knowledge`に固定しない。候補が複数なら選択理由を提示する。
2. `.claude/commands/ace*`、`.github/prompts/ace*`、既存指示のACE節を確認し、pluginのace-curateと独自入口の競合・差分・使用する入口を報告する。独自入口や本文を勝手に削除しない。古い手順が優先される場合、domain収集が有効になったと報告しない。
3. 実配置へace-domain.mdを追加し、既存PLAYBOOKのカテゴリ・形式規則とace-cycleに契約参照を追加する。既存本文・ID・索引・カウンターは保持し、新しいdomain本文は最初の収集まで作らない。スキルのコピーは作らない。
4. プロジェクトにscripts/aceがある場合、同梱スクリプト群と比較し、形式検査・refine・domain共有module・反映チェッカーと依存の差分を更新する。独自改変は保全し、競合箇所を解決する。未配置なら同梱runnerを使う運用を記録する。古いcheck-entry-formatのままdomain対応済みとしない。
5. 旧形式がある場合のみStep 3-bのallowlist初期化を行う。既存allowlistの手動拡張やdomainへの一括再分類をしない。形式検査と既存プロジェクトの検証を実行する。既存の不整合は検出結果を報告し、修復と更新を混同しない。
6. 再実行時は同一契約・参照・カテゴリを重複追加しない。既存指示にACE節がある場合も全体スキップせず、domain契約への参照差分だけ確認する。更新結果、使用入口、未適用差分、検証結果を報告する。
7. 最後に `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/workflow-doctor.sh" --root "$(git rev-parse --show-toplevel)" --offline` を実行し、導入先の入口規範（CLAUDE.md / AGENTS.md / hook）がスキルの判定順（YAGNI → インライン → 既存 bundle へ追記 → bundle 単位で新規）と矛盾していないかを報告する（正本は `/workflow-doctor`。FAIL は導入先で直してもらう）。
