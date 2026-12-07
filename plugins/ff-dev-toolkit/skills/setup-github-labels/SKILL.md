---
name: setup-github-labels
description: Use when setting up recommended GitHub labels for a repository. 推奨ラベル構成（GitHub デフォルト + バージョニング・緊急度・優先度・分類の補完からなるカスタムラベル 16 件）のうち不足分だけを冪等に作成する。「ラベルを整備して」「ラベルをセットアップして」「推奨ラベルを作って」「set up labels」「create the recommended labels」と言われたとき、および create-issue や Git Workflow の実在確認（verify-then-skip）がラベル不在を報告したときに使用する。起票時にラベルを付けるのは create-issue（あちらはラベルを作らない）。本スキルはリポジトリ設定を変更する側で、既存ラベルには触れない。
---

# /setup-github-labels — 推奨ラベル構成の冪等セットアップ

対象リポジトリに、AI Spec-Driven Development の推奨カスタムラベル 16 件のうち**存在しないものだけ**を作成します。既存ラベルの色・説明は変更しません。

| 軸 | ラベル |
|------|--------|
| バージョニング | `major` / `minor` / `patch` |
| 緊急度 | `hotfix` / `urgent` |
| 優先度 | `priority:critical` / `priority:high` / `priority:medium` / `priority:low` |
| 分類の補完 | `follow-up` / `refactor` / `chore` / `testing` / `epic` / `bundle` / `blocked` |

`priority:*`・`follow-up`・`blocked`（待ち・ブロック要因がある場合）は `create-issue` / `out-of-scope-issue` / `refine-issue` / `close-issue` が付与を試みるラベルで、未整備のリポジトリでは起票・更新が成功したままラベルだけ省略されます。本スキルはその不足を埋める側です。

推奨ラベル構成の定義と背景は `docs-template/05-operations/deployment/github-setup.md`（導入済みプロジェクトでは `docs/05-operations/deployment/github-setup.md`）を参照してください。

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

- 認証済み GitHub CLI（`gh`）、または必要な読取・ラベル作成能力を持つ GitHub MCP が使えること
- 対象リポジトリへのラベル作成権限があること

<!--0bba040e67402369-->
MCP: 取得値: MCP で固定 origin と一致する full_name / html_url、対象 repo の全 label name / color / description を取得。形式: LABEL_DEFS のうち承認済み不足分だけを name / color / description 引数として保持。渡し先: label list/create 能力のある MCP なら手動で不足分のみ作成し fresh 一覧で後読する。setup-github-labels.sh に file flag は無いので raw を渡さない。不足時: 必須の MCP 能力 / 値が欠ければ操作名と項目を示して停止。

## 手順

### 1. 対象リポジトリの確認と epic / bundle の要否

本スキルは**リポジトリ設定を変更する**（ラベルを作成する）。起票と違って Issue 単位で取り消せる操作ではないため、対象リポジトリ（`OWNER/REPO`）をユーザーの意図と突き合わせてから実行する。ユーザーが対象を明示していない場合はカレントリポジトリ（`gh repo view`）を候補として提示し、確認を取る。確認を挟まない自律フローから呼ばれた場合も、作業対象として文脈上確定しているリポジトリ以外へは適用しない。

<!--88c6545efdc753c3-->
MCP: 取得値: MCP で固定 origin と一致する full_name / html_url、対象 repo の全 label name / color / description を取得。形式: LABEL_DEFS のうち承認済み不足分だけを name / color / description 引数として保持。渡し先: label list/create 能力のある MCP なら手動で不足分のみ作成し fresh 一覧で後読する。setup-github-labels.sh に file flag は無いので raw を渡さない。不足時: 必須の MCP 能力 / 値が欠ければ操作名と項目を示して停止。

あわせて `epic` / `bundle` の要否を確認する。**この 2 件は作ると他スキルの挙動が変わる**: `out-of-scope-issue` が `epic` の実在を「Epic 相当で大枠 Issue を管理しているか」の判定に使い、実在すれば open Epic を照会して、該当領域だと確信できる場合に限り follow-up Issue 本文へ Epic 番号を記載する（Epic 側のチェックリストへ追記する場合は既存 Issue 本文の全置換を伴う）。残る 14 件は分類が増えるだけで、他スキルの分岐を開かない。

`bundle` は `epic` と対のラベル（`epic` = カテゴリの入れ物 / `bundle` = 子を全件 1 PR で束ねる着手単位。`create-issue --bundle` と `out-of-scope-issue` の統合先探索が読む）で、要否も `epic` と一緒に確認する。`epic` / `bundle` が不要と確認できた場合、**手順 2 のスクリプトは使えない**。スクリプトは 16 件固定で除外オプションを持たず、余剰引数を fail-closed で拒否する（同梱の `LABEL_DEFS` を編集する回避も不可 — 定義と文書の 3 箇所照合が赤になる）。この場合は `github-setup.md` の「手動セットアップ」から `epic` / `bundle` の行（不要と確認できた側）を除いて `gh label create` を実行し、手順 3 ではその実行結果を報告する。

<!--4ae3d13e7066cf7c-->
MCP: 取得値: MCP で固定 origin と一致する full_name / html_url、対象 repo の全 label name / color / description を取得。形式: LABEL_DEFS のうち承認済み不足分だけを name / color / description 引数として保持。渡し先: label list/create 能力のある MCP なら手動で不足分のみ作成し fresh 一覧で後読する。setup-github-labels.sh に file flag は無いので raw を渡さない。不足時: 必須の MCP 能力 / 値が欠ければ操作名と項目を示して停止。

### 2. セットアップスクリプトの実行

同梱スクリプトを実行する。ラベル定義の正本（SSOT）はスクリプト内の `LABEL_DEFS` ブロックで、`github-setup.md` の推奨ラベル表との一致は `tests/github-labels-setup/verify.sh` が検査している。

```bash
bash "${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/setup-github-labels.sh" --repo "OWNER/REPO"
```

消費プロジェクトが `scripts/setup-github-labels.sh` として同スクリプトをコピー済みの場合（`github-setup.md` の「自動セットアップ」手順)は、そちらを実行してもよい（コピー時点では同一内容。ただしコピーは toolkit 更新後に drift しうるので、差分がある場合は同梱実体を優先する）。プロジェクトに常備したい場合は `${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/setup-github-labels.sh` をプロジェクトの `scripts/` へコピーする。

スクリプトの動作:

- `gh label list` で実在を確認し、**不足しているラベルだけ**を作成する（既存ラベルの色・説明には触れない。再実行しても安全な冪等動作）
- ラベル一覧を信用できない場合（照会失敗・空の一覧・取得上限到達）は、**1 件も作成せず**非 0 で終了する（fail-closed）。「存在しない」と誤断定したまま作成に進むと、実在するラベルへの作成失敗や重複整備が起きるため

<!--2ac9af76ad1b1af2-->
MCP: 取得値: MCP で固定 origin と一致する full_name / html_url、対象 repo の全 label name / color / description を取得。形式: LABEL_DEFS のうち承認済み不足分だけを name / color / description 引数として保持。渡し先: label list/create 能力のある MCP なら手動で不足分のみ作成し fresh 一覧で後読する。setup-github-labels.sh に file flag は無いので raw を渡さない。不足時: 必須の MCP 能力 / 値が欠ければ操作名と項目を示して停止。

### 3. 完了報告

スクリプトが標準出力へ書き出す `CREATED=` / `SKIPPED_EXISTING=` / `FAILED=` の行を**そのまま読んで**報告する（記憶からは書かない）。あわせて:

- 非 0 終了で 1 件も作成されなかった場合は、「ラベルが存在しない」ではなく「**実在を確認できなかった**」として理由（照会失敗・空の一覧・上限到達のいずれか）を報告し、理由に対応する次のアクションを提案する: 照会失敗なら `gh auth status` の確認、空の一覧や対象の取り違えの疑いなら `--repo` の明示指定、上限到達（ラベルが 200 件以上あるリポジトリ）なら `github-setup.md` の「手動セットアップ」での個別作成またはラベル体系の整理
- `FAILED=` が非空の場合は、権限不足（ラベル作成には write 権限が必要）の可能性を添える

<!--04111f66eba90e33-->
分類: CLI固有: gh 認証の原因切り分けで MCP 成功は gh 復旧の代替ではない。MCP 手動経路の失敗は当該 tool の照会 / 作成エラーを報告する

## 重要ルール

- 既存ラベルを変更・削除しないこと（`gh label create --force` や `gh label edit` を使わない。消費プロジェクトが意図的に変えた色・説明を上書きしない）
- 対象リポジトリを確認せずに実行しないこと（リポジトリ設定の変更であり、暗黙の `GH_REPO` / cwd 任せにしない）
- ラベル定義を変えるときは 5 系統を同時に変えること: スクリプトの `LABEL_DEFS`・`github-setup.md` の推奨ラベル表・同ページの手動セットアップ例・本 SKILL の軸別表・`tests/github-labels-setup/verify.sh` の名前の正本 `EXPECTED_LABEL_NAMES`（+ `gh` stub の `allexist` 一覧）。件数と `CREATED=` / `SKIPPED_EXISTING=` / `FAILED=` の期待列挙は正本から導出されるため手動更新は不要。一部だけ直すと `tests/github-labels-setup` が red になる
- ラベル名に `priority:` のような名前空間を足す場合は、`verify.sh` の SSOT 抽出正規表現がその文字を通すかを先に確かめること。通らないとスクリプト側だけ抽出から落ち、「件数が合わない」という原因の読めない赤になる
- 報告はスクリプトの出力を写すこと。付与系スキル（create-issue）との棲み分け: あちらは起票時に**既存ラベルを付けるだけ**（作らない）、こちらは**ラベルを作るだけ**（Issue には触れない）

<!--1094e00f35be5fdf-->
分類: 禁止例: 既存ラベルの上書き・削除を禁じる例であり MCP update / delete へ置換してよい指示ではない。定義変更時の照合も維持する
