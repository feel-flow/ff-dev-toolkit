---
name: pre-commit-check
description: コミット前に MASTER.mdの採用済みルール・定数化方針・frontmatter・ドキュメント影響をチェックする
---

# /pre-commit-check — 仕様準拠の事前チェック

## ASDD 2.0 設定がある場合

最初に[共通設定契約](../asdd-init/references/configuration.md)を読み、`scripts/asdd/config.mjs` の `loadConfig(root)` で対象プロジェクトの `.asdd/config.json` を検証する。以下の従来手順より、合意済みの文書構成・機能スイッチ・ワークフローを優先する。設定なしは従来互換、不正設定は自動処理を止めて診断する。

合意した確認方法だけを適用する。カバレッジ80%、Result pattern、strict、定数化などの推奨を未合意のゲートにしない。ACE・振り返り・複数AIレビューの無効設定を尊重し、チェーン末尾にも追加しない。市民開発のIssue中心運用では、既存の組織ルールを保ちつつ、未採用のPR・7文書を必須化しない。

コミット前に、変更内容が MASTER.md のルールおよびプロジェクト仕様に準拠しているか確認します。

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
- ステージング済み（`git add` 済み）または未コミットの変更があること
- プロジェクトに `docs/` 配下のコア文書（最小構成: MASTER・PROJECT・ARCHITECTURE の3文書）が存在すること（`/init-docs` で初期化可能）

## 手順

### 1. 変更内容の収集

以下を実行して変更内容を把握します:

- `git diff --cached` でステージング済みの変更を取得
- `git diff` で未ステージングの変更も確認
- 変更されたファイルの一覧を取得

#### 秘密情報の検査

ステージ済みの変更に、秘密の形の文字列が無いことを確かめる。ASDD 2.0 の設定で確認方法を絞っているプロジェクトでも省略しない。

```bash
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/secret-scan.sh" --staged
```

- 終了コード0は合格、1は検出、2は検査を実行できなかった回（gitleaks が無い場合を含む）。1と2はブロッカーとして、commit へ進まない
- 値は出力にも報告にも書かない。本物の秘密なら、差分から消す前に、失効と再発行を利用者に依頼する
- テスト用のダミー値の許可は、その行のコメントの `gitleaks:allow` と理由だけで行う

### 2. MASTER.md ルールとの整合性チェック

MASTER.md に記載されたルールと照合します:

- [ ] **命名規則**: 変数名・関数名・ファイル名が規約に準拠しているか
- [ ] **エラーハンドリング**: 指定されたパターン（Result pattern 等）に従っているか
- [ ] **型安全性**: 採用した言語・strict等の方針に合っているか
- [ ] **コーディング規約**: PATTERNS.md の規約に違反していないか

### 3. 採用した定数化方針の確認

変更差分の値が業務上の意味や変更理由を伝えているか確認する。合意した対象だけをゲートにし、自明な数値まで一律に禁止しない:

**検出対象**:

- 業務上の意味や単位が不明な数値がある
- 文字列リテラルが設定値として直接埋め込まれている
- タイムアウト値・リトライ回数等が合意した定数化・設定方針に合っていない

**報告例**:

```
⚠️ マジックナンバー検出

- src/api/handler.ts:42 — `setTimeout(callback, 3000)`
  → 推奨: `const TIMEOUT_MS = 3000` として定数化

- src/service/auth.ts:15 — `if (retryCount > 3)`
  → 推奨: `const MAX_RETRY_COUNT = 3` として定数化
```

### 4. Frontmatter 整合性チェック

変更されたドキュメントファイル（`.md`）に対して Frontmatter を検証します:

- [ ] **必須フィールド**: title, version, status, owner, created, updated が存在するか
- [ ] **status 値**: draft / review / approved / deprecated のいずれかであるか（値域の正本は `skills/validate-docs/SKILL.md` §6。`docs/specs/` の 6 ステータスは別スキーマなので混ぜない）
- [ ] **version 形式**: SemVer 形式（X.Y.Z）であるか
- [ ] **updated 日付**: 今回の変更で updated が更新されているか

### 5. ドキュメント影響チェック

コード変更がドキュメントの更新を必要とするか判定します:

- **API の変更** → ARCHITECTURE.md の更新が必要な可能性
- **ビジネスロジックの変更** → DOMAIN.md の更新が必要な可能性
- **テスト戦略の変更** → TESTING.md の更新が必要な可能性
- **デプロイ設定の変更** → DEPLOYMENT.md の更新が必要な可能性

### 6. staged 内容と作業ツリーの一致確認（手順 7・8 の前提）

手順 7・8 はどちらも **staged パス**から検査対象を選ぶが、実際に読むのは**作業ツリー上のファイル**である（`mbcs_scan` も各 suite も working tree を読む）。両者の内容が食い違うと、staged 側の違反を作業ツリーの直った内容が覆い隠し、「違反なし」と報告したまま違反入りの版が commit される（例: 禁止形を含む版を stage した後、同じ行を作業ツリーだけ直して `git add` し忘れる → 検査は直った側を読んで緑 → commit されるのは禁止形を含む staged 版 → 後続の全件ゲートで落ちる）。

判定対象が commit される内容と一致しないなら、それは「違反なし」ではなく**判定できなかった**である。手順 7・8 を実行する前に、staged パスについて index の内容と作業ツリーの内容が一致することを確認する:

```bash
# 1) staged パスの一覧（手順 7・8 と同じ入力）
git diff --cached --name-only --diff-filter=ACMR

# 2) 1) が 1 件以上のときだけ、その同じパスを渡して index と作業ツリーの差分を取る
#    出力が空なら一致している
git diff --name-only -- <1) で得た staged パス>
```

- 2) が空なら一致している。手順 7・8 をそのまま実行する
- 2) が空でなければ、そこに並ぶファイルについて**プリフライトは判定できない**。ファイル名を名指しして「不一致のため判定不能」と報告し、「違反なし」とは書かない。緑扱いにせず commit へ進まない側の判定にする（fail-closed）
- 次の一手は `git add <名指ししたファイル>` で作業ツリーの内容を staged へ揃え、手順 6 から回し直すこと。staged 側の内容のまま commit したいなら、代わりに `git restore --worktree -- <名指ししたファイル>` で作業ツリーを staged 内容へ戻してから回し直す
- 1) が 0 件なら手順 7・8 はどちらも「対象なし」になる。一致確認も「対象なし」として 1 行で報告し、他の手順の結果は変えない。ただし削除も対象にする手順 8 の「staged SKILL 本線の容量」と「fixture consumer の判定」は 1) が 0 件でも回す（削除だけの commit を「対象なし」にしない）。同じ理由で削除も対象にする「skip 理由行の判定」も 1) が 0 件でも回す（手順 8 の `precommit_suites_scan` は、この 3 つと、削除を数える種別 D・I と、依存の宣言の照合を 1) が 0 件の回にも評価する）

手順 8 が回す suite にはリポジトリ全体を走査するもの（`sync-forbidden-patterns` の live 検査、`plugin-root-contract` の census）があり、staged していないファイルの作業ツリー内容も判定へ入る。本手順が保証するのは「staged パスについて、検査される内容と commit される内容が一致すること」までである。

### 7. staged shell ファイルの単体チェック

`git diff --cached --name-only --diff-filter=ACMR -- '*.sh'` で staged された `*.sh` を対象にする。判定規則（呼び出し形・出力の有無での判定・fail-closed の順序）は `docs/04-quality/TESTING.md` §shell テストのローカル検証導線（commit 前）を正本とし、ここでは複製しない。

- 対象ファイルが 0 件なら「対象なし」として 1 行で報告し、他の手順の結果は変えない
- 対象ファイルがあれば、`tests/lib/mbcs-guard.sh` の `mbcs_scan` と `tests/lib/exit-code-guard.sh` の `exit_code_scan` を**対象ファイルへ 1 ファイルずつ**当てる（TESTING.md の呼び出し例も単一ファイル）。複数ファイルを 1 回の呼び出しにまとめて渡すと、バックスラッシュ継続を連結する内部バッファがファイル境界をまたいで残り、次のファイルの行番号・内容が破損する（実測: `mbcs_scan f1.sh f2.sh` で f2 側の違反が `2:echo "line one" echo "$var（"` のように f1 の内容と混線して誤報告される）
- 判定順序は TESTING.md のとおり: 実行失敗（非 0）を先に **検査不能** として fail-closed（commit へ進まない側）で止め、成功した場合のみ出力の有無で判定する（`mbcs_scan` を実行できない、たとえば awk 不在の場合に「違反なし」へ倒さない）
- 違反があれば、ファイル名を前置して「ファイル名:開始行:論理行」（`exit_code_scan` は「ファイル名:開始行:タグ:論理行」）の形で違反行を列挙し、commit へ進まない側の判定にする（ファイル名は 1 ファイルずつ呼ぶ呼び出し側が付与する）
- 検査するのは作業ツリー上のファイルなので、手順 6 の一致確認で不一致だったファイルは本手順でも「違反なし」とせず「不一致のため判定不能」として報告する（commit へ進まない）

### 8. staged ファイル種別ごとの静的 suite プリフライト

**通常の局所変更（Tier 1）の実行範囲**。公開前に全件を実行し、PR で差分検証を行う環境では、まず下の一覧コマンドを実行する。成功し、対象が A・B・C・J のみ（またはこれらと E）で、変更 suite の対もないときは、次の軽量手順を使う。

- 手順 6・7、staged の容量・断片・実行ビットの判定は維持する。変更したシェルはファイルごとに `bash -n` と `shellcheck --severity=error` も実行する。E があれば `changelog-fragments` を実行する。
- 一括判定を `--light` で実行する。依存の宣言を照合し、変えた suite の時間予算を測る（下の「依存の宣言と時間予算」。固定表の suite は回さない）。測る suite があると数分かかることがあるので、Bash ツールの `timeout` に 600000 を明示する。
- A・B・C・J の広域検査は commit 前の `--run` から外し、直接影響する検査を PR の差分ゲート、残りを公開前の全件ゲートで確認する。報告には「局所変更のため広域検査は後段」と明記し、一覧の取得を suite の合格に数えない。
- 一覧や単体確認の失敗・未検査・実行中の index や対象ファイルの変化があれば commit しない。ほかの種別がある回、公開・安全境界・共有基盤の変更、影響不明の回、全件検証の機会がない環境では下記の固定表を `--run` で実行する。導入先の必須検査は常に優先する。

**固定表を実行する場合**は、staged ファイルの**種別**から**固定表**で決まる静的 suite を単体で回す。固定表の suite の所要は種別で異なる。種別 J の `run-all` と種別 C の `shellcheck`・`shellcheck-part2` は単体でも数分かかる（実測の経過時間の範囲: `run-all` は 364〜593 秒、`shellcheck` は 140〜341 秒、`shellcheck-part2` は 111〜177 秒）。種別 C の `repository-test-contracts` は、macOS の単独実測で約 4 分かかった。種別 C・J 以外は多くの回で 1 分未満で、`plugin-root-contract` は 77 秒、`changelog-fragments` は 72 秒まで伸びた回がある。全件ゲート 1 周が赤になってから初めて違反に気付く手戻りを、この先行検査で先に潰す。

**全件ゲートを置き換えない。** プリフライトは staged の先行検査。通常 PR の最終検証は変更ベースの部分ゲート、公開前は全件ゲートとする。安全境界の変更も、影響する検査を決められれば部分ゲートでよい（全件にする条件は [3 層モデル](../../docs-template/05-operations/deployment/workflow-principles.md#検証強度のリスク層別化3-層モデル)。配布先ではプロジェクトの必須検査と検証強度の規定を優先する）。

**対象の分類は監視 glob ではなく固定表を使う。** 一覧の取得は軽量手順でも行う。表の suite 名が実在することは `tests/skill-frontmatter/verify.sh` が `tests/<name>/verify.sh` と機械照合する。

手順 6 の一致確認で不一致だったファイルがあるなら、本手順を実行しても commit される内容を判定したことにならない。不一致のファイルを名指しして「不一致のため判定不能」と報告し、緑扱いにしない。

本手順が成立するのは、作業ツリーに `plugins/ff-dev-toolkit/tests/` を持つ**このプラグインのソースリポジトリ**だけである。tests ディレクトリごと持たない消費側プロジェクトでは本手順は非適用で、「対象なし」として 1 行で報告する。

#### 種別 → 単体で回す静的 suite（固定表）

| 種別 | staged パスの条件 | 単体で回す suite |
|---|---|---|
| A. 配布 Markdown | `plugins/ff-dev-toolkit/docs-template/**/*.md` または `plugins/ff-dev-toolkit/skills/**/*.md` | `docs-gates` / `plugin-root-contract` / `skill-references-existence` |
| B. 公開同期対象 | `plugins/ff-dev-toolkit/**`（種別 A も含む公開同期対象の全体）または `changelog.d/*.md` | `sync-forbidden-patterns` / `skill-count-consistency` |
| C. shell | `*.sh`（リポジトリ内の位置は問わない） | `repository-test-contracts` / `shellcheck` / `shellcheck-part2` |
| J. ff-dev-toolkit を含む shell の回（Cへの条件付き追加） | 種別 C に当たり、かつ staged（ACDMRT）に `plugins/ff-dev-toolkit/**` のパスがある回（`*.sh` 以外・削除・種別変更も数える）。staged がすべて他のプラグイン・`oss/`・リポジトリ直下にある回は当てない | `run-all` |
| D. docs 仕様文書 | リポジトリ直下の `docs/**/*.md`（`plugins/ff-dev-toolkit/docs-template/` は含まない）または `.version-claims/**`。staged（ACDMR）で判定し、削除だけの回も判定する | `docs-version-changelog` / `docs-frontmatter-repo` |
| E. 断片内容（Bへの条件付き追加） | `changelog.d/*.md` が staged（ACMR）。README.md と下位ディレクトリは除く | `changelog-fragments` |
| F. fixture consumer（判定器で決まる条件付き追加。削除だけの回も判定する） | staged（ACDMRT）の `*.sh` のうち、index か HEAD の内容が fixture lib（`tests/lib/git-fixture.sh`）の consumer であるもの、または判定器自身。判定は下の「fixture consumer の判定」 | `git-fixture-isolation` |
| G. 新規 suite の追加（Cへの条件付き追加） | `plugins/ff-dev-toolkit/tests/<名>/verify.sh` が新規追加（`--no-renames --diff-filter=A`、1 階層のみ。既存の `M` や削除の `D` は含まない） | `docs-fact-drift` / `adapter-env-isolation-selftest` |
| H. skip 理由行・許容表（判定器で決まる条件付き追加。削除だけの回も判定する） | staged（ACDMRT）の `plugins/*/tests/**`（`*.sh` / `*.bash` / `*.py` / `*.mjs`）のうち index か HEAD の skip 理由・書式判定が変化したもの、または許容表（`tests/lib/release-skip-profile.tsv`）と skip 検査自身。判定は下の「skip 理由行の判定」 | `skip-line-contract` |
| I. 公開配置（判定器で決まる条件付き追加） | staged（ACDMRT）の `plugins/ff-dev-toolkit/tests/<suite>/`（`lib/` を除く 1 階層）のうち、コメント以外の行が変わった suite で、公開 workflow の除外名簿 `EXCLUDED_SSOT_SUITES` に載っていないもの。判定は下の「公開配置の判定（種別 I）」 | `public-layout` |

- 種別 A の `skill-references-existence` は、`SKILL.md` の参照実在と、`ff-dev-toolkit` のスキル本文・参照文書（`references/**/*.md`）にある GitHub 操作の隣接 MCP 案内の署名一致を単体（数秒以内）で検査し、署名ずれ（`SOURCE_CHANGED`）を commit 前に拾う（OBS-406 / OBS-483）
- 種別 B の `skill-count-consistency` は、公開面の正本 `PUBLIC-SURFACE.md` が列挙する skills / hooks / `FF_*` 環境変数と実体の一致を見る。新しい `FF_*` 名を足して公開面へ分類し忘れた状態を commit 前に拾う
- 種別 D は frontmatter の `version` を bump したときの随伴漏れ（Changelog 節の `### [x.y.z]` 欠落 = `docs-version-changelog`、bump 幅と `changeImpact` の不一致 = `docs-frontmatter-repo`）を拾う（OBS-259 / OBS-142）。version claim の再生成漏れは suite ではなく下の「version claim と changelog 断片」で見る
- 種別 G は、新規 suite を追加した回に発生する docs の登録 suite 数記載のずれ（`docs-fact-drift`）と試験隔離ヘルパーの callsite 名簿漏れ（`adapter-env-isolation-selftest`）を commit 前に拾う（OBS-041）。既存 suite の修正（`M`）や削除（`D`）だけの回はこの 2 本を追加せず、A〜F の判定も変えない
- 種別 H は、テストや selftest に部分 skip の理由行（`` `  ○ skip:` `` や同ファイル内の skip ヘルパー呼び出し）を足した回・削除した回や許容表を変えた回に、`release-skip-profile.tsv` への未登録や固定発生元の欠落を commit 前に拾う（OBS-550。`skip-line-contract` 単体の実測は 34.65 秒で 1 分未満）。skip の理由行に触れない変更では追加せず、A〜G の判定も変えない
- 種別 I は、開発元にしか無いパスへ依存した suite の変更を commit 前に公開配置で回す（OBS-304。開発元の全件ゲートと CI が緑でも、リリースの gate 段の `public-layout` で初めて赤になっていた）。`public-layout` の suite 指定（内部の差し替え口）へ対象の suite 名だけを渡して 1 回回す。コメント・空行だけの変更（依存の宣言の追加など）と、除外名簿に載った suite（渡すと公開配置に無いファイルで赤になる。OBS-576）は対象にせず、A〜H の判定も変えない
- 種別 J の `run-all`（`tests/run-all/verify.sh`）は `run-all.sh` 自身の回帰検証で、依存の宣言（`# run-all-depends:`）はプラグイン ff-dev-toolkit の中のパスだけを持つ（`*.sh` 以外の設定・fixture も含む）。staged がすべてプラグインの外にある回（他のプラグインのスクリプトだけを変えた回など）には拾える違反が無いので回さない。種別 C に当たった回でも、プラグインの中のパスが 1 つでも staged にあれば（`*.sh` でなくても、外へ移した削除側でも、symlink への置き換えのような種別変更でも）回す。リポジトリ全体の `*.sh` を検査する `repository-test-contracts`・`shellcheck`・`shellcheck-part2` は種別 C に残す。条件は依存の宣言から導かず、固定の接頭辞で決める（監視 glob にしない）。A〜I の判定は変えない

#### プリフライトの実行手順

種別の振り分けと実行は、同梱の判定器 `precommit_suites_scan`（`tests/lib/precommit-suites.sh`）が 1 回で行う。固定表を実行する場合、当たった suite を手で選ばない — レビュー指摘の fix のように急いでいる回に影響 suite だけを選ぶと、固定表の一部が落ちて全件ゲートで初めて赤になる（OBS-461 / OBS-224）。判定器は staged の一覧（`git diff --cached --name-status --no-renames`）を上表の 10 種別へ振り分け、あわせて staged の consumer（`tests/<名>/verify.sh`）に対する対の selftest（`tests/<名>-selftest/verify.sh`）も自動導出して同じ一覧・実行対象へ含める（下の「変更 suite の対の selftest」）。A・B・C・E は手順 7 と同じ ACMR、D は削除も含む ACDMR で判定し、J は C に当たった回に ACDMRT のパスで判定し、F・H・I は一覧のパスではなく各判定器の結果で振り分け、G は `git diff --cached --name-only --no-renames --diff-filter=A` のうち `plugins/ff-dev-toolkit/tests/<名>/verify.sh`（`<名>` は `/` を含まない 1 階層）に一致するものがある回だけ当てる。1 ファイルが複数種別に該当してよい（`plugins/ff-dev-toolkit/skills/<名>/SKILL.md` は A と B、`plugins/ff-dev-toolkit/tests/<名>/verify.sh` は B・C・J に該当する）。当たった suite は重複を除いて `precommit-suite: <種別> <suite のパス>`（対の selftest は種別 `selftest`）で並ぶ（パスはリポジトリルートからの相対なので、そのまま WSL の clone で回せる）。staged が空でも「対象なし」と出したうえで、削除だけの回に回す判定器（SKILL 本線の容量・fixture consumer・skip 理由行・依存の宣言）は評価する。手順 6 の一致確認も内蔵し、食い違うパスを名指しして suite を回さない。

```bash
# 一覧だけ（suite は回さない）
bash -c 'r="$(git rev-parse --show-toplevel)" || exit 2; f="$r/plugins/ff-dev-toolkit/tests/lib/precommit-suites.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "precommit-suites: none"; exit 0; fi; [ -s "$f" ] || { echo "precommit-suites 未検査: $f がありません/空です" >&2; exit 2; }; . "$f" || exit 2; precommit_suites_scan "$r"'
# 軽量手順の場合に、依存の宣言と時間予算だけを確かめる（固定表の suite は回さない）
bash -c 'r="$(git rev-parse --show-toplevel)" || exit 2; f="$r/plugins/ff-dev-toolkit/tests/lib/precommit-suites.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "precommit-suites: none"; exit 0; fi; [ -s "$f" ] || { echo "precommit-suites 未検査: $f がありません/空です" >&2; exit 2; }; . "$f" || exit 2; precommit_suites_scan "$r" --light'
# 固定表を実行する場合に一覧の suite を直列に回す
bash -c 'r="$(git rev-parse --show-toplevel)" || exit 2; f="$r/plugins/ff-dev-toolkit/tests/lib/precommit-suites.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "precommit-suites: none"; exit 0; fi; [ -s "$f" ] || { echo "precommit-suites 未検査: $f がありません/空です" >&2; exit 2; }; . "$f" || exit 2; precommit_suites_scan "$r" --run'
```

`--run` は当たった suite を直列に回す。種別 C を含む回は `repository-test-contracts`・`shellcheck`・`shellcheck-part2` の 3 本だけで実測の和が 491〜758 秒になり、foreground の上限 600 秒を超えうるので、親が手順 6 を実行した worktree で最初から background で起動し、完了を待つ（サブエージェントへ委譲しない。下の `run-all` の規定と同じ理由）。

| 終了コード | 出力 | 報告 |
|---|---|---|
| 0 | 各 `precommit-suite result: PASS <path>` と `precommit-suites: ok N` | 違反なし（回した suite を列挙） |
| 0 | `precommit-suites: none（対象なし）` | 対象なし |
| 0 | `precommit-suites: light ok …` | `--light` だけ。依存の宣言と時間予算に違反なし。固定表の suite の合格には数えない |
| 1 | `precommit-suite result: FAIL rc=N <path>` と出力の末尾、要約 `precommit-suites: failed N not-run M（全出力: <dir>）` | 赤。suite が名指しした違反箇所（`ファイル:行`）を列挙し、commit へ進まない |
| 1 | `precommit-suites: failed … time-budget over（全出力: <dir>）` と `✗ 時間予算: <suite> が上限 N 秒…` | 変えた suite が時間予算を超えた。suite 名・上限・実測を書き、commit へ進まない |
| 1 | `precommit-suites: violation …`・`precommit-suites: light violation …` | SKILL 本線の容量超過（下の「staged SKILL 本線の容量」の行を名指しする）か、依存の宣言の食い違い（`✗ <suite>: …` の行を名指しする）。commit へ進まない |
| 2 | `precommit-suite result: NOT-RUN <理由> <path>`・`precommit-suites 未検査: <理由>`・`precommit-suites: undetermined …`・`precommit-suites: light undetermined …`・`… time-budget undetermined …` | 実行できなかった・判定できなかった。「違反なし」とも「対象なし」とも書かず、commit へ進まない |

一覧だけの呼び出し（引数なし）は 0 = 判定済み（`run N` / `none`）、1 = SKILL 本線の容量超過か依存の宣言の食い違い、2 = 未検査を返す。固定表は本節が正本のまま残し、判定器が持つ写し（`precommit_suites_table`）との一致は `tests/skill-frontmatter` が双方向に照合する（表に行を足したのに判定器が拾わない回を赤にする）。

判定器が赤・実行できなかったと名指した suite を直したら、直したことの確認にはその suite だけを単体で回してよい。ただし直すために staged を変えたら、commit の前に一覧を取り直し、同じ手順（軽量手順なら `--light`、固定表なら `--run`）で回し直す — 直した変更が別の種別の suite を新たに当てることがあり（例: 直すために足した `FF_*` 名で種別 B の `skill-count-consistency` が赤になる）、単体の回し直しだけでは拾えない。`--light` と `--run` は、実行中に index が変わった回も未検査（2）にする。単体のコマンドは次のとおりで、判定器が出すパスと同じである（種別 I は単体で回さない）:

```bash
bash plugins/ff-dev-toolkit/tests/docs-gates/verify.sh
bash plugins/ff-dev-toolkit/tests/plugin-root-contract/verify.sh
bash plugins/ff-dev-toolkit/tests/skill-references-existence/verify.sh
bash plugins/ff-dev-toolkit/tests/sync-forbidden-patterns/verify.sh
bash plugins/ff-dev-toolkit/tests/skill-count-consistency/verify.sh
bash plugins/ff-dev-toolkit/tests/repository-test-contracts/verify.sh
bash plugins/ff-dev-toolkit/tests/shellcheck/verify.sh
bash plugins/ff-dev-toolkit/tests/shellcheck-part2/verify.sh
bash plugins/ff-dev-toolkit/tests/docs-version-changelog/verify.sh
bash plugins/ff-dev-toolkit/tests/docs-frontmatter-repo/verify.sh
# E が当たった回だけ（断片が無い回は B に追加しない）
bash plugins/ff-dev-toolkit/tests/changelog-fragments/verify.sh
# F が当たった回だけ（判定器が git-fixture-isolation: none の回は C に追加しない）
bash plugins/ff-dev-toolkit/tests/git-fixture-isolation/verify.sh
# G が当たった回だけ（新規の tests/<名>/verify.sh が A で無い回は C に追加しない）
bash plugins/ff-dev-toolkit/tests/docs-fact-drift/verify.sh
bash plugins/ff-dev-toolkit/tests/adapter-env-isolation-selftest/verify.sh
# H が当たった回だけ（判定器が skip-line-contract: none の回は C に追加しない）
bash plugins/ff-dev-toolkit/tests/skip-line-contract/verify.sh
# J が当たった回だけ（staged がすべてプラグイン ff-dev-toolkit の外にある回は回さない）
bash plugins/ff-dev-toolkit/tests/run-all/verify.sh
# I は単体で回さない（public-layout は HEAD を展開する。判定器の --run が staged を一時 commit に固めて回す）
```

以下は判定器を使わず手で回すときの規定である。上の一覧は、当たった suite を 1 回ずつ単体で実行するコマンドである。1 回の呼び出しにループや代入を連ねない。複数の suite を回すときは、スクリプトをファイルに書いてから、次の 1 行だけで呼ぶ。`<script>` と `<log>` は、手順 6 を実行した worktree の外の絶対パスにする。path を変数に入れない。置き場の正本は `plugins/ff-dev-toolkit/docs-template/05-operations/deployment/multi-cli-agent-orchestration.md` の「委譲先の作業ファイルを scratchpad の固有の置き場へ分ける」節で、規定はここへ複製しない。スクリプトに書く suite コマンドは、手順 6 を実行した worktree のルート（`git rev-parse --show-toplevel` の絶対パス）を基準にした絶対パスにする。相対パスのままにすると、起動元の作業ディレクトリが別の checkout やリポジトリのサブディレクトリのとき、別の木を検査するか、コマンドが見つからず終了コード 127 になる。呼び出し側は保存した終了コードを `exit` で返す。

```bash
bash "<script>" > "<log>" 2>&1; rc=$?; echo "EXIT=$rc"; exit $rc
```

`<script>` と `<log>` は引用符で囲む。空白を含む絶対パスを素のまま置くと、ログの途中までが出力先になり、残りがスクリプトの引数になる。呼び出し側は、終了コードで緑赤を分ける前に `<log>` を読む。suite が名指しした違反箇所はログ側に残る。

種別 C・J は他の suite と分けて回す（判定器の `--run` は種別 C・J も同じ呼び出しで直列に回すが、suite ごとの終了コードを丸めずに `FAIL` / `NOT-RUN` へ分けて報告し、呼び出し全体を親が最初から background で起動するので、この規定と同じ目的を満たす）。`run-all`、`repository-test-contracts`、`shellcheck`、`shellcheck-part2` は、それぞれ別のスクリプトにする。種別 C・J のスクリプトは、その suite の終了コードをそのまま `exit` する（実行できなかったときの 2 を 1 に丸めない）。種別 C・J 以外は 1 本のスクリプトにまとめてよい。まとめたスクリプトは各終了コードを残し、1 つでも非 0 なら非 0 で終わる。まとめた実測の合計が Bash ツールの既定 timeout（実測の環境では 120 秒）を超えうるときは、その 1 行に合計を超える timeout を明示するか、呼び出しを分ける。timeout を書かないと、完了前に自動で background へ移る。同じ検証回の `plugin-root-contract`（77 秒）と `changelog-fragments`（72 秒）を直列にすると 149 秒になる。種別 C・J を他の suite と同じスクリプトへ連結しない。

`run-all` は負荷下で 593 秒まで伸びる。foreground の上限 600 秒を安全な上限にはできない。親が、手順 6 を実行した worktree で、最初から background で起動し、完了を待つ。明示 background を止める hook はサブエージェントの Bash が対象で、親の起動は対象外である。正本は `plugins/ff-dev-toolkit/docs-template/05-operations/deployment/multi-cli-agent-orchestration.md` の「委譲先に長時間コマンドを foreground で待たせる契約」節。`run-all` はサブエージェントへ委譲しない。

`shellcheck` の実測の経過時間は 140〜341 秒、`shellcheck-part2` は 111〜177 秒で、foreground の上限には収まる。サブエージェントが回すときは、実測の数分を超える timeout をその呼び出しに明示する。foreground で完了を待つ。親が回すときは `run-all` と同じく最初から background で起動し、完了を待つ。

判定順序は手順 7 と同じで、**実行できなかった**を先に切り分ける。suite ファイルが存在しない・依存コマンドが無い・suite 自身が「skip」と報告した場合は、終了コードが 0 でも**違反なしへ倒さない**。「実行できなかった」と「違反なし」を別の状態として報告し、緑扱いにせず commit へ進まない側の判定にする（fail-closed）。実行できた suite だけを終了コードで緑赤に分ける。`tests/run-all/verify.sh` の単体の起動は、別セッションの全件ゲート・`public-layout`・リリースが動いていても止まらず、待たない（観測を自分の系譜へ閉じ、ゲート間の排他へ参加しない）。終了コード 2 で観測を隔離できないこと（`ps` が無い・プロセス一覧を取得できない・隔離した後も系譜の外のゲートが見える）を名指しした回は「実行できなかった」とする。製品の違反でも緑でもない。次の一手は stderr の `復帰:` 行に従う。

Windows の Git Bash（MSYS / Cygwin。判定は `scripts/lib/wsl-notice.sh` の `ff_host_is_msys`）では、固定表の suite が行頭の `○ skip` または字下げした `  ○ skip` を出したら、終了コードが 0 でも「実行できなかった」とし、違反なしへ倒さない。600 秒以内に戻らない回も同じ。次の一手は WSL である。(1) リポジトリを WSL のホームディレクトリ配下へ clone する（`/mnt/c` 配下では回さない）(2) `npm ci --prefix plugins/ff-dev-toolkit/mcp` (3) 同じ suite を `bash plugins/ff-dev-toolkit/tests/<suite>/verify.sh` で回す。Linux / macOS / WSL では、字下げした部分 skip は終了コードで緑赤を分け、行頭の suite 全体の skip だけを「実行できなかった」とする。

報告は次のとおり:

- 実行できなかった suite があれば、suite 名と理由（不在 / 依存不足 / skip）を名指しする。この場合「違反なし」とは書かない
- 赤い suite があれば、suite 名と、その suite が名指しした違反箇所（`ファイル:行`）を列挙し、commit へ進まない
- 該当する種別が 1 つも無ければ「対象なし」として 1 行で報告し、他の手順の結果は変えない
- 種別 D だけが当たらない回（staged に docs 仕様文書が無い）は、D の suite を回さず、下の「version claim」も「対象なし」と 1 行で報告する。A〜C の判定は変えない
- 種別 D の振り分けに限り、staged の**削除**も数える（`git diff --cached --name-only --no-renames --diff-filter=ACDMR -- docs .version-claims`）。version 文書や claim だけを削除した回も claim validator の対象になる

#### staged SKILL 本線の容量

名簿の `skills/<名>/SKILL.md` の staged 追加・変更・種別変更・削除（ACDMRT）に、以下の軽量検査も実行する。削除も対象に含め、名簿に残る必須本線の不在を対象なしにしない。上限と名簿は `finish`、`multi-review` の上限は `review-rejection-discipline` の **index上のリテラル定義**から読む（値を複製しない）。定義の未stage編集は今回の判定へ混ぜず、空staged・非名簿変更を止めない。suite 全体は実行しない。測定対象は **index の blob** で、作業ツリーだけの修正は採用しない。手順6の一致確認も維持する。

```bash
bash -c 'r="$(git rev-parse --show-toplevel)" || exit 2; f="$r/plugins/ff-dev-toolkit/tests/lib/skill-byte-guard.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "skill-byte: none"; exit 0; fi; [ -s "$f" ] && [ -r "$f" ] || { echo "SKILL容量未検査: $f を読めません" >&2; exit 2; }; . "$f" || exit 2; skill_byte_scan "$r"'
```

| 終了コード | 報告 |
|---|---|
| 0 | `skill-byte: ok N` はN件が上限以内。`skill-byte: none` は対象なしで、既存Aの判定を変えない |
| 1 | `<path>: <実測> B > <上限> B` を名指しし、commit へ進まない |
| 2 | 定義/名簿の不在・空・書式変更・重複、index取得/測定失敗・未解決衝突・空blobは「SKILL容量未検査」。違反なしとは書かずcommit へ進まない |

種別 E は断片の**内容**（raw HTML・箇条書き等）を単体suiteで検査する。ファイル名・行を含む診断を報告し、赤ならcommit へ進まない。対象断片をstageしていない回はEを回さずBの判定を変えない。suiteは全作業ツリーの断片とbase鮮度も見るため、内容違反と鮮度/実行不能を区別する。下の有無・帰属検査は引き続き実行し、Eの成功で置き換えない。

#### fixture consumer の判定

種別 F は、`ff_git_fixture_init` を呼ぶか fixture lib を source するテストの追加・利用開始・利用停止・削除を拾う。`git-fixture-isolation` は consumer 名簿を完全一致で照合するので、名簿の書き忘れは全件ゲート 1 周の末尾でしか赤にならなかった（OBS-237）。判定器は staged の `*.sh` について index の blob と HEAD の blob を読み、suite は実行しない。削除も見るので、ACMR の一覧が 0 件の回（consumer を消すだけの commit）も回す:

```bash
bash -c 'r="$(git rev-parse --show-toplevel)" || exit 2; f="$r/plugins/ff-dev-toolkit/tests/lib/precommit-git-fixture.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "git-fixture-isolation: none"; exit 0; fi; [ -s "$f" ] || { echo "git-fixture 未検査: $f がありません/空です" >&2; exit 2; }; . "$f" || exit 2; git_fixture_consumer_scan "$r"'
```

| 終了コード | 出力 | 報告 |
|---|---|---|
| 0 | `git-fixture consumer: <path>` と `git-fixture-isolation: run N` | 名指しされたパスを記録し、`git-fixture-isolation` を単体で回す。名簿不一致は suite が名簿へ足す名前・名簿から消す名前に分けて名指しする |
| 0 | `git-fixture-isolation: none` | 対象なし。F の suite は回さず、A〜E の判定は変えない |
| 2 | `git-fixture 未検査: <理由>` | 一覧・blob の取得失敗、未解決の衝突。「違反なし」とも「対象なし」とも書かず、commit へ進まない |

#### skip 理由行の判定

種別 H は、テストや selftest に部分 skip の理由行・呼び出しを足した回や削除した回、許容表（`tests/lib/release-skip-profile.tsv`）と関連検査を変えた回に、`skip-line-contract` を単体で実行する（OBS-550）。判定器は `plugins/*/tests/` 配下の staged（ACDMRT）な `*.sh` / `*.bash` / `*.py` / `*.mjs` について index の blob と HEAD の blob に対する `ff_skip_line_scan_files --reasons` の結果（行番号差を正規化して比較）および全件 skip 行の増減を読み、skip 理由行に触れていない変更では追加しない。削除も見るので、ACMR の一覧が 0 件の回（skip を含むテストを消すだけの commit）も回す:

```bash
bash -c 'r="$(git rev-parse --show-toplevel)" || exit 2; f="$r/plugins/ff-dev-toolkit/tests/lib/precommit-skip-line.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "skip-line-contract: none"; exit 0; fi; [ -s "$f" ] || { echo "skip-line 未検査: $f がありません/空です" >&2; exit 2; }; . "$f" || exit 2; skip_line_precommit_scan "$r"'
```

| 終了コード | 出力 | 報告 |
|---|---|---|
| 0 | `skip-line target: <path>` と `skip-line-contract: run N` | 名指しされたパスを記録し、`skip-line-contract` を単体で回す。未登録の理由は suite が「ファイル:行: 未分類の部分 skip: <理由>」で名指しし、commit へ進まない |
| 0 | `skip-line-contract: none` | 対象なし。H の suite は回さず、A〜G の判定は変えない |
| 2 | `skip-line 未検査: <理由>` | 一覧・blob の取得失敗、走査不能、未解決の衝突。「違反なし」とも「対象なし」とも書かず、commit へ進まない |

#### 公開配置の判定（種別 I）

種別 I は `precommit_suites_scan` の中で判定する。staged（ACDMRT）の `plugins/ff-dev-toolkit/tests/<suite>/`（`lib/` を除く 1 階層）を suite ごとにまとめ、index の blob と HEAD の blob を比べる。`*.sh` / `*.bash` は行頭（字下げを除く）が `#` の行と空行を除いて比べ（1 行目の `#!` と heredoc の本文は残す — heredoc の `#` 行は fixture のデータでありうる）、それ以外のファイルと種別変更は変更があれば対象にする。除外名簿は公開 workflow（`oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml`）の `EXCLUDED_SSOT_SUITES` を **index** から読み、載っている suite と、index に `verify.sh` が無い（削除した）suite は渡さない。同期スクリプトも `docs/` も無い公開 checkout では適用外とする（`public-layout` 自身と同じ判定）。

`public-layout` は作業ツリーでも index でもなく **HEAD** を展開して公開配置を合成する。commit 前にそのまま回すと、staged の変更を含まない前の commit を検査して緑になる。そこで `--run` は index を一時 commit（ref は動かさない）に固め、その detached worktree（`${XDG_CACHE_HOME:-$HOME/.cache}/ff-dev-toolkit/` の下。`mcp/node_modules` はコピーする）から対象の suite 名だけを渡して回し、終わったら worktree を外す。判定器を通さず手で回すなら、commit した後に回す。

| 出力 | 報告 |
|---|---|
| `public-layout target: <suite>` と `public-layout suites: <名…>` | 対象。`--run` が一時 commit の worktree で回す |
| `public-layout excluded: <suite>`・`public-layout comment-only: N suite`・`public-layout skipped: <suite>` | 除外名簿に載った・コメントと空行だけ・削除した suite。渡さない |
| `public-layout: none` | 対象なし（公開 checkout の適用外を含む） |
| `precommit-suites 未検査: …除外名簿（EXCLUDED_SSOT_SUITES）…` | 除外名簿を index から読めない・0 件・引用符が閉じていない・複数定義・名前の書式外。「対象なし」とは書かず、commit へ進まない |
| `FAIL rc=N`（`public-layout` の行） | 合成した公開配置で対象 suite が赤。出力の末尾で対象 suite が名指しした違反を列挙し、commit へ進まない |
| `NOT-RUN public-layout の検査不成立`・`NOT-RUN mcp/node_modules がありません` | 実行できなかった（`public-layout` 自身の前提の破損）。違反なしとは書かず、`npm ci --prefix plugins/ff-dev-toolkit/mcp` などの前提を整えて回し直す |
| `NOT-RUN 合成配置で suite 全体が skip した`・`NOT-RUN public-layout の完了行が無い` | 実行できなかった。公開配置で検査していないので違反なしとは書かず、skip した suite と理由を名指しする |

判定は `public-layout` 自身の行（行頭の `✗ public-layout: ` / `✓ public-layout: `）と、合成配置の run-all の要約行だけで行う。合成配置の run-all は対象 suite の出力もそのまま流すので、対象 suite が出した「検査不成立」などの文言では分類しない。

#### 依存の宣言と時間予算

どちらも、通しの検査の終わりで初めて赤になっていたものである（OBS-631 / OBS-640）。一括判定が、通しの検査と同じ判定器で commit の前に見る。上限と判定の規則は判定器の側だけに置き、ここへ複製しない。

- **依存の宣言**: `tests/changed-select/select.sh check` で、suite の `# run-all-depends:` と実際の参照を照合する。`tests/` に触れた回か、ファイルの追加・削除がある回に、一覧だけの呼び出しを含むすべての呼び出しで行う。コメントに書いたファイル名も参照に数えるので、コメントだけの変更でも行う。照合の相手は commit される内容（index）なので、stage していない変更や未追跡のファイルは結果に影響しない。公開 checkout では適用外とする（宣言が開発元のファイルを指すため）。
- **時間予算**: 変えた suite を 1 本ずつ単独で回し、CPU 時間を `tests/time-budget/budget.sh judge` で判定する。`--light` と `--run` だけが測る。測るのは、コメント・空行以外が変わり、上限が 60 秒以下の suite である。60 秒を超えるものと上限の行が無いもの（新しい suite など）は測らずに名前を出し、通しの検査に判定を残す。作業ツリーの suite と `budget.sh` を使って測るので、どちらかに stage していない変更がある回は未検査にする。suite の中身を変えた回の多くは種別 I にも当たるので、`--run` の中で測る。`--light` で測るのは、公開 workflow の除外名簿に載った suite を変えた回である。

| 出力 | 報告 |
|---|---|
| `run-all-depends: ok N` / `run-all-depends: none（…）` | 違反なし / 対象なし |
| `✗ <suite>: 宣言に無い参照: <path>…` などと `run-all-depends: violation` | 名指しの suite の宣言を直して `git add` し直す。使うファイルなら `run-all-depends` へ足し、名前が出るだけなら `run-all-not-depends` へ理由つきで書く |
| `time-budget: ok N` / `time-budget: none（…）` | 違反なし（測った N 本）/ 対象なし |
| `time-budget: pending N` | 一覧だけの呼び出しでは測っていない。`--light` か `--run` で測るまで commit へ進まない |
| `time-budget not measured: <suite>（…）` | 測っていない suite。名前と「通しの検査で判定する」を報告に残す（commit は止めない） |
| `✗ 時間予算: <suite> が上限 N 秒…を超えました: 実測 …` | suite を軽くするか、ケースを別の suite へ分ける。上限は上げない |
| `precommit-suites 未検査: <suite> の時間予算を測れません（…）` など | 失敗した・丸ごと skip した・時間を読めない。違反なしとは書かず、commit へ進まない |

#### version claim と changelog 断片

固定表と同じ「ソースリポジトリだけで成立する先行検査」として、suite では拾えない 2 つの随伴漏れを commit 前に見る。どちらも全件ゲートか同期手順まで進んでから初めて赤になっていたもので、単体なら数秒で終わる。

**version claim（種別 D が当たった回だけ）。** version 付き文書の frontmatter を bump したのに `update-version-claim.sh` を回し忘れると、frontmatter 系 suite は緑のまま全件ゲートの `shared-version-convergence` だけが赤になる（OBS-190）。判定は同梱の claim validator へ委ね、ここに複製しない。validator は最新の既定ブランチ（`origin/HEAD`）と index の差分を読み、version 文書と claim の未 stage・未追跡の変更も拒否する:

```bash
bash plugins/ff-dev-toolkit/scripts/check-version-claims.sh
```

| 終了コード | 報告 |
|---|---|
| 0 | 違反なし（`✓ version claim は …一致しています`）。`○ version claim contract 未導入` は「対象なし」として報告する |
| 1 | 違反あり。stderr の `✗` 行（claim の欠落・byte 不一致・未 stage）を名指しし、`bash plugins/ff-dev-toolkit/scripts/update-version-claim.sh --base origin/<既定ブランチ> --document <docs/文書.md>` で再生成して `git add` し直す。commit へ進まない |
| 2 | 判定不能。stderr が「HEAD より先行しています。rebase 後に再実行してください」なら既定ブランチが進んでいるので rebase してから回し直す。それ以外（fetch 失敗・`origin/HEAD` 未解決）も「違反なし」とは書かず、commit へ進まない |

**公開対象の changelog 断片（常に）。** 公開対象（`scripts/sync-dev-toolkit-to-public.sh --list-targets` の prefix 配下）を変更した PR は、同梱 tests の fixture だけの修正でも `changelog.d/` 断片を 1 つ足す。付け忘れは、ほかの断片がある回はリリースの判定で見つからず、記載の無いまま公開されうる。無い回は同期手順 R の `CHANGELOG_MISSING` で止まり、断片を足す PR と dry-run のやり直しが増える（OBS-099）。

```bash
bash -c 'r="$(git rev-parse --show-toplevel)" || { echo "断片未検査: git リポジトリのルートを解決できません" >&2; exit 2; }; f="$r/plugins/ff-dev-toolkit/tests/lib/changelog-fragment-guard.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "changelog-fragment: none"; exit 0; fi; [ -f "$f" ] || { echo "断片未検査: $f がありません" >&2; exit 2; }; . "$f" || { echo "断片未検査: $f を読み込めません" >&2; exit 2; }; changelog_fragment_scan "$r"'
```

数えた断片はその場で**帰属照合**もする（OBS-221）。断片の staged 内容が backtick で参照する path を公開側最新タグと照合し、今回変えていない（タグと同一内容の）path を参照していれば違反にする — リリース時の `ATTRIBUTION_DRIFT` と同じ判定（`plugins/ff-dev-toolkit/scripts/lib/changelog-attribution-functions.sh`）を commit 前へ移したもの。staged で変えた path と、HEAD の内容が公開タグと違う path（同じ PR の前の commit や未リリースの他 PR で変えたもの）は変更済みとして扱う。作業ツリーだけの編集は commit に入らないので変更済みとしない。最新タグは公開リポジトリ（`FF_RELEASE_CHECK_PUBLIC_URL`）の ls-remote で決め、公開側 clone（`FF_RELEASE_CHECK_PUBLIC`、既定 `~/GitHub/FEEL-FLOW/ff-dev-toolkit`）がそのタグを持てば clone で、無ければそのタグだけを一時領域へ depth 1 で取得して照合する。公開リポジトリへ届かない回だけ clone の最新タグで照合する。断片に path 形の参照が無ければ取得しない。

断片として数えるのは、merge-base（`origin/HEAD` の指す既定ブランチ, HEAD）から index までに**追加**された `changelog.d/<名>.md`（`README.md` を除く）である。同じ PR の前の commit で足した断片も数えるので、レビュー対応の 2 コミット目以降を赤にしない。既定ブランチの先端に既に在る断片（他 PR の未消費断片）は数えない。公開対象の変更として数えないのは、同期手順 R が断片を要求しないもの — `scripts/check-release-required.sh` の `META_ALLOWLIST`（告知不要のメタ変更）と、リリース準備・footer 追従だけが書く公開 CHANGELOG — で、どちらも各スクリプトの定義を読み、ここへ複製しない。公開ファイルの削除も公開面の変更として数える。

| 終了コード | 出力 | 報告 |
|---|---|---|
| 0 | `changelog-fragment: ok <N>` | 違反なし（断片 N 件。照合した相手、または照合不要の旨は stderr の `帰属検査:` 行） |
| 0 | `changelog-fragment: ok <N>` と stderr の `WARN changelog-fragment:` | 読み直しWARN。表示した断片のパス・index本文を今回の変更と照合し、最終報告にも残す。WARNだけではcommitを止めない |
| 0 | `changelog-fragment: none` | 対象なし（staged に公開対象の変更が無い。「違反なし」とは書かない） |
| 0 | `changelog-fragment: consumed <N>` | 対象外（断片の削除・公開 CHANGELOG・`scripts/release-dev-toolkit.sh` の準備対象だけを stage した、断片を集約するリリース準備の回。準備対象外の公開変更が混ざれば消費と扱わない） |
| 1 | `公開対象を変更したのに changelog.d/ 断片がありません: <先頭パス>（公開対象 <M> 件）` | 違反あり。`changelog.d/README.md` の書式で断片を足して `git add` する。commit へ進まない |
| 1 | `ATTRIBUTION_PATH=<token> -> <公開 path> …` と `✗ <断片>: 前版 v<tag> と同一内容の path を backtick で参照している（…）` | 帰属違反。名指しの path はこの PR が（staged でも先行 commit でも）変えていない。本当に変えたファイルを指すつもりならそのファイルの path へ直し、そうでなければ backtick を外して役割名で書き、`git add` し直す。commit へ進まない |
| 2 | stderr の `断片未検査: <理由>` | 断片未検査。公開対象一覧を取得できない・比較 base を解決できず staged にも断片が無い・git が失敗した・帰属照合の helper を読めない・公開側最新タグを clone からも公開リポジトリからも引けない。緑とも違反なしとも報告せず、commit へ進まない |

同branchで追加した断片がHEADにある後続commitで、公開対象をstageし、確定断片集合とstaged変更との共通断片が0件なら、libが全断片のパス・index本文と読み直し案内をstderrへ出す。共通断片を1件以上stageした回、初回commit、非公開変更、断片の消費ではWARNしない。README・他PRの既存断片・作業ツリーだけの修正はWARNを抑止しない。既存stdoutとrc=0/1/2を維持し、新しい一覧・本文の取得失敗も「断片未検査」rc=2とする。

#### 実行ビット検査（新規 suite / hook）

固定表と同じ「ソースリポジトリだけで成立する先行検査」として、staged された suite の `verify.sh` と hook の実行ビットを見る。Write ツール・リダイレクト・ファイル全体の再構成で作った `.sh` は mode 100644 になり、`tests/run-all.sh` は `-x` を suite の起動条件にしているので、欠落は全件ゲート 1 周の末尾に `not run (not executable)` として出るまで分からない（OBS-206）。随伴先としての位置づけは `docs/04-quality/TESTING.md` の「新規 suite 追加の随伴先」項目 10 が正本。

- 対象は staged（ACMR）の `plugins/ff-dev-toolkit/tests/<suite>/verify.sh` と `plugins/ff-dev-toolkit/hooks/*.sh`。`tests/lib/*.sh` は source 前提なので対象外
- 見るのは作業ツリーではなく **index 側の mode**（commit される mode）で、判定材料は `git diff --cached --raw`（`--summary` の `create mode` / `mode change` 行と同じ mode を、mode を変えていない修正も含めて全 staged エントリについて出す）

```bash
bash -c 'r="$(git rev-parse --show-toplevel)" || exit 2; f="$r/plugins/ff-dev-toolkit/tests/lib/exec-bit-guard.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "exec-bit: none"; exit 0; fi; [ -f "$f" ] || { echo "実行ビット未検査: $f がありません" >&2; exit 2; }; . "$f" || exit 2; exec_bit_scan "$r"'
```

リポジトリルートを解決してから lib を読むので、サブディレクトリから呼んでもよい。`plugins/ff-dev-toolkit/tests/` を持たない消費側プロジェクトでは `exec-bit: none`（対象なし）を返し、tests はあるのに lib が無い回は「実行ビット未検査」（rc=2）にする — lib を読めなかった失敗を rc=1（違反あり）と取り違えない。

| 終了コード | 出力 | 報告 |
|---|---|---|
| 0 | `exec-bit: ok <N>` | 違反なし（N 件すべて 100755） |
| 0 | `exec-bit: none` | 対象なし（「違反なし」とは書かない） |
| 1 | `<path>: <mode>（実行ビットなし）` | 違反あり。名指しされたファイルを `chmod +x` して `git add` し直す（`core.fileMode=false` の Windows では `chmod` が index に届かないので `git update-index --chmod=+x <path>`）。commit へ進まない |
| 2 | stderr の `実行ビット未検査: <理由>` | 実行ビット未検査。判定材料を取得できない・書式を読めない。緑とも違反なしとも報告せず、commit へ進まない |

#### 変更 suite の対の selftest

対の selftest の導出と実行は、上の判定器 `precommit_suites_scan`（一覧・`--run`）が含む。判定器と別に呼び出す手順は持たない（Issue `#3194` / OBS-207）。

- **導出規則**: staged（ACMRTU）の `plugins/ff-dev-toolkit/tests/<名>/verify.sh` に対し、同じ階層の `<名>-selftest/verify.sh` が実在すれば `precommit-suite: selftest plugins/ff-dev-toolkit/tests/<名>-selftest/verify.sh` として一覧と `--run` の対象に入る。導出は `tests/lib/precommit-selftest-pairs.sh`（`selftest_pairs_list`）が `run-all.sh` の高速除外と同じ `-selftest` 接尾辞と consumer の実在確認から行い、名簿や `tests/lib` からの依存推測は持たない（selftest 自身の変更も、その先の対が実在すれば同じ規約で扱う）。
- **判定と fail-closed**: 他の suite と同じ `PASS` / `FAIL` / `NOT-RUN` 書式と終了コード（0 / 1 / 2）で報告する。対の selftest についてはインデント付きの部分 SKIP も未検査（`NOT-RUN` / rc=2）として止め、対の未追跡・未 stage 編集・未 stage 削除・一覧取得失敗・書式不正・未解決の衝突も「対象なし」へ倒さず未検査（rc=2）とする。対が無い回は `selftest-pairs: none` で、既存の種別 A〜J の判定は変わらない。
- **待機方針**: 単体で回す場合も 1 分を超える selftest も foreground で完了を待つ（種別 C・J を含む判定器全体の `--run` は上の実行手順に従い、親が background で直列に回し完了を待つ）。

### 9. 結果の出力

以下の形式で結果を出力してください:

```markdown
## 仕様準拠チェック結果

### 変更ファイル
- [ファイル一覧]

### 秘密情報の検査
- ✅ 検出なし（所要時間 N 秒。行内の印で許可した行があれば位置を並べる）
  または
- ❌ 検出あり（`パス:行` と規則名だけを列挙。値は書かない、commit へ進まない）
  または
- ❌ 実行できなかった（理由と入れ方。「検出なし」とは書かない、commit へ進まない）

### MASTER.md ルール準拠
- ✅ 命名規則 — 準拠
- ❌ エラーハンドリング — 合意した失敗時の応答がない (src/api/handler.ts:28)
- ...

### マジックナンバー
- ✅ 検出なし
  または
- ⚠️ 2件検出（詳細は上記）

### Frontmatter（ドキュメント変更時のみ）
- ✅ 全フィールド有効
  または
- ❌ updated 未更新 (docs/02-design/ARCHITECTURE.md)

### ドキュメント影響
- ⚠️ API 変更を検出 — ARCHITECTURE.md の更新を検討してください

### staged 内容と作業ツリーの一致確認
- ✅ 一致（N ファイル）
  または
- ❌ 不一致のため判定不能（不一致のファイルを列挙。手順 7・8 を緑扱いにせず commit へ進まない。`git add` で作業ツリーの内容を staged へ揃えてから回し直す）
  または
- ○ 対象なし（staged ファイルなし）

### shell 単体チェック
- ✅ 違反なし（N ファイル走査）
  または
- ❌ 違反あり（`ファイル名:開始行:論理行` の形でファイル名を前置して列挙、commit へ進まない）
  または
- ○ 対象なし（staged に `*.sh` なし）
  または
- ❌ 検査不能（mbcs_scan / exit_code_scan を実行できない、commit へ進まない）
  または
- ❌ 判定不能（手順 6 の一致確認が不一致。「違反なし」とは書かない、commit へ進まない）

### 静的 suite プリフライト
- ✅ 違反なし（`precommit-suites: ok N`。実行した suite 名を列挙: docs-gates / plugin-root-contract / public-layout（対象の suite 名） ...）
  または
- ❌ 違反あり（`suite 名` が名指しした `ファイル:行` を列挙、commit へ進まない）
  または
- ○ 後段（軽量手順の回。「局所変更のため広域検査は後段」と書き、`precommit-suites: light ok` を suite の合格に数えない）
  または
- ○ 対象なし（staged に固定表のどの種別も無い／ソースリポジトリではない）
  または
- ❌ 実行できなかった（`suite 名` — 不在 / 依存不足 / skip。「違反なし」とは書かない、commit へ進まない。Windows の Git Bash で skip または 600 秒以内に戻らないときは、WSL のホームディレクトリ配下へ clone し、`npm ci --prefix plugins/ff-dev-toolkit/mcp` の後に同じ suite を回す）
  または
- ❌ 判定不能（手順 6 の一致確認が不一致。「違反なし」とは書かない、commit へ進まない）

### 依存の宣言と時間予算
- ✅ 違反なし（`run-all-depends: ok N` / `time-budget: ok N`。測っていない suite があれば名前と「通しの検査で判定する」を添える）
- ○ 対象なし（`run-all-depends: none` / `time-budget: none`）
- ○ 測定なし（変えた suite がすべて `time-budget not measured:`。suite 名と「通しの検査で判定する」を書き、「違反なし」とは書かない）
- ❌ 赤（食い違った suite とパス、または超えた suite・上限・実測を列挙、commit へ進まない）
- ❌ 未検査（`precommit-suites 未検査:` の理由、または `time-budget: pending`。「違反なし」とは書かず、commit へ進まない）

### version 随伴（claim / changelog 断片）
- ✅ 違反なし（`check-version-claims.sh` rc=0 / `changelog-fragment: ok N`）
  または
- ⚠️ 読み直しWARN（`WARN changelog-fragment:` の断片パス・index本文を今回の変更と照合、commit継続可）
  または
- ❌ 違反あり（claim validator の `✗` 行、または断片欠落の先頭パスを名指し。再生成・断片追加して `git add` し直すまで commit へ進まない）
  または
- ○ 対象なし（種別 D が当たらない回の claim / `changelog-fragment: none` / `consumed N`）
  または
- ❌ 断片未検査・claim 判定不能（`断片未検査: <理由>` / claim validator rc=2。既定ブランチが先行しているなら rebase 後に再実行。「違反なし」とは書かない、commit へ進まない）

### SKILL容量と断片内容
- ✅ 容量は `skill-byte: ok N`、断片は種別Eのsuite成功
- ○ 対象なし（容量は `skill-byte: none`、断片をstageしていない回はEを未実行）
- ❌ 容量超過はpath・実測B・上限B、断片違反はファイル名・行を列挙。判定不能/鮮度も違反なしとせず、commit へ進まない

### fixture consumer（種別 F）
- ✅ 違反なし（`git-fixture consumer:` で名指ししたパスと `git-fixture-isolation` の成功）
- ○ 対象なし（`git-fixture-isolation: none`）
- ❌ 赤（suite が名指しした名簿へ足す名前・消す名前などを列挙、commit へ進まない）
- ❌ 未検査（判定器 rc=2、または suite の skip。「違反なし」とは書かず、commit へ進まない）

### skip 理由行（種別 H）
- ✅ 違反なし（`skip-line target:` で名指ししたパスと `skip-line-contract` の成功）
- ○ 対象なし（`skip-line-contract: none`）
- ❌ 赤（suite が名指しした `ファイル:行` の未分類部分 skip・固定発生元欠落などを列挙、commit へ進まない）
- ❌ 未検査（判定器 rc=2、または suite の skip。「違反なし」とは書かず、commit へ進まない）

### 実行ビット（新規 suite / hook）
- ✅ 違反なし（`exec-bit: ok N`）
  または
- ❌ 違反あり（`exec_bit_scan` が名指しした `<path>: <mode>` を列挙、`chmod +x` → `git add` し直すまで commit へ進まない。`core.fileMode=false` の Windows では `git update-index --chmod=+x <path>`）
  または
- ○ 対象なし（staged に `tests/*/verify.sh` も `hooks/*.sh` も無い／ソースリポジトリではない）
  または
- ❌ 実行ビット未検査（`git diff --cached --raw` を取得できない・読めない。「違反なし」とは書かない、commit へ進まない）

### 変更 suite の対の selftest
- ✅ 違反なし（判定器 `precommit_suites_scan` が出力した `precommit-suite: selftest ...`［固定表と重なるときは `G,selftest` 等］の各 `PASS`）
- ○ 対象なし（`selftest-pairs: none`）
- ❌ 赤（`precommit-suite result: FAIL` の selftest 名と rc、commit へ進まない）
- ❌ 未検査（`precommit-suite result: NOT-RUN` / `selftest 未検査` / SKIP / 取得失敗 / 内容不一致。「違反なし」とは書かず、commit へ進まない）

### サマリー
- チェック項目: X/Y ✅
- ブロッカー: [あり/なし]
- 推奨: [コミット可 / 修正後にコミット]
```

### 処理系と CI イメージの版

変更が決定文またはシェルコメントで処理系や CI イメージの版を名指すとき、この変更で測った版だけを書く。名指したまま測っていない版は「未実測」と書く。測った版を、測っていない実行条件の版と同じだと書かない。

## 重要ルール

- ブロッカー（❌）がある場合はコミットを推奨しないこと
- 警告（⚠️）はブロッカーではないが、対応を推奨すること
- マジックナンバーの検出では、0, 1, -1, テストコード内の値は許容すること
- ドキュメントファイルでない場合は Frontmatter チェックをスキップすること
- チェック結果に基づいた具体的な修正アクションを必ず提示すること
