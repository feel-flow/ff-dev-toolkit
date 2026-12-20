# ACE サイクル運用手順（Generate → Reflect → Curate ＋ 定期 Refine）

> **Parent**: `docs/05-operations/DEPLOYMENT.md`（コピー元は「関連リソース」を参照） | **Workflow Step**: 10
> **関連**: [PLAYBOOK.md](../../08-knowledge/PLAYBOOK.md) | [ACE フレームワーク概念](https://github.com/feel-flow/ai-spec-driven-development/blob/HEAD/docs/ACE_FRAMEWORK.md)

## ドメイン知識と指定資料

domainは通常curateの標準収集対象です。PRからの自動収集でも毎回評価し、`--source`は不要です。domain確認は評価済み（候補N件）と未実施（理由）を区別して報告します。

[ACE ドメイン知識契約](./ace-domain.md)が読取許可範囲内にあればGenerate前に読む。未配置・範囲外の場合は、プラグインのcurateは同梱契約、自律収集はace-captureの「domain保存契約」を適用し、補足文書の不在だけでは停止しない。読取範囲は広げない。PR経路と `--source` / `--issue` の資料単独経路は同じ7観点を使う。資料の取得失敗は未確認と報告する。業務知識はdomainで根拠・確認状態・反映先を保持し、設計書変更案はace-refineの別PRへ分離する。

## ブロック上限で止まった候補

上限で追記できない候補は、解決済みPLAYBOOKと同階層の `PENDING_CANDIDATES.md` へ保存し、同じknowledge commitに含める。`playbook/` と観測台帳へは混ぜず、採用済みの知見・Helpful・live件数として数えない。通常の追記は停止と報告し、保存成功は「保留 N 件（置き場）」として別に示す。検査不成立を容量不足と読み替えない。一つのカテゴリで実行全体が止まった回は、停止カテゴリの件数と追加予定総数を根拠に、他カテゴリも含む全未処理候補を保存する。全カテゴリが容量内なら候補storeへ書かない。

承認された `/ace-refine` の後、次の `/ace-curate` は新規PR候補が0件でも保留を新規性ゲートへ掛け直す。追記・既存ACEのHelpful +1・棄却が確定した候補だけを外し、ACE変更と同じcommitへ含める。再び容量不足なら保持する。`/knowledge-lookup` は保留を専用のpending状態で本文検索し、不在なら従来出力を保つ。実行コマンドと書式の正本はプラグインの `skills/ace-curate/references/pending.md`。

## 反映の時期（マージごと / まとめて）

知見（ACE Playbook と観測台帳）は、既定では PR のマージごとに `<default-branch>` へ反映する。開発 PR が多いリポジトリでは base の前進の多くが知見の反映になり、長いゲートが base の前進で捨てられ、並行セッションの知見が `version`・Changelog・OBS 番号を取り合う。そういうリポジトリは反映を「まとめて」へ切り替えられる。

### 選び方

| 状況 | 選ぶ形 |
| --- | --- |
| 開発 PR が少ない・全件ゲートが短い・知見をすぐ base で読ませたい | マージごと（既定） |
| 開発 PR が多い・知見の反映で base が頻繁に進み、長いゲートが捨てられる／並行セッションの知見が衝突して採り直しになる | **まとめて（推奨: 週 1 回の flush）** |

開発 PR が多い導入先の推奨形は、**「まとめて」（`mode=batch`）＋週 1 回の `finish.sh knowledge-commit flush`（保護された base では `flush --pr`）**である。未反映の最古が `warn_after_days`（推奨 `7`）に達したときに `target` / `probe` が出す既存の警告を flush の合図にする。全件ゲートが長く並行セッションが多いなら 1 日 1 回、release 前に base を固める運用なら release ごとへ調整してよい。自動の反映（cron・workflow）は使わない。無人の遅延処理は止まっても表に出ない。そのかわり、未反映の件数と経過日数が毎回表示され、最古が閾値に達すると警告が出る。

### 切り替え方

`docs/08-knowledge/knowledge-delivery.conf` を `<default-branch>` にコミットする（無ければマージごと）。環境変数では切り替えない。セッションごとにモードが違うと、base へ直接書くセッションと知見専用ブランチへ書くセッションが混ざってしまう。

```text
mode=batch
staging_branch=knowledge/staging
warn_after_days=7
```

- `staging_branch` は直接 push できるブランチにする（保護しない）。`<default-branch>` と同じ名前、`chore/ace-from-*`、`knowledge/flush-*` などは使えない（理由は止まったときの `knowledge-delivery:` 行に出る）
- まとめるモードは `git merge-tree --write-tree` を使うので、git 2.38 以上が要る
- staging に載せてよいのは、知見の置き場（`docs/08-knowledge/` と、その version claim の `.version-claims/docs/08-knowledge/`）の変更だけ。それ以外の変更（置き場の中のシンボリックリンクを含む）があると、target・push・flush は checkout も merge もせずに止まる。base 側で台帳や Playbook を置き場の外へ移すと、未反映の知見が移動先へ運ばれるので、同じく止まる（移す前に flush する）。保護しないブランチから、レビューを経ないコードが base や書き手の手元へ入るのを防ぐためで、まとめるモードの Playbook と台帳は `docs/08-knowledge/` に置く
- マージごとへ戻すときは、先に反映（flush）してから `mode=per-merge` にする。`staging_branch` を既定のままにしていればファイルを消してもよいが、既定以外にしていた場合はファイルを消さずに残す（消すと、残った未反映を target も flush も見なくなる）

### まとめるモードの流れ

- `/ace-curate` と `/retrospective` の手順は変わらない。`finish.sh knowledge-commit probe`（または `target`）が書き込みの起点（最新の base + 未反映の知見）へ detached で移る。照合・`Count`・OBS の採番・`version` の更新はこのツリーで行い、push は `staging_branch` へ送って元の場所へ戻る。base は進まない。追記が 0 件で終わる回も push を呼ぶ（何も送らずに元の場所へ戻る）
- 並行セッションの衝突は staging 上で今と同じ形（先行されたら止まり、取り込んで作り直す）で処理する
- `/knowledge-lookup` は未反映の知見も「未反映」のグループで返す。手元の追跡 ref（staging と base）が古い・remote を確かめていないときは、RECORD 行にその旨を書く
- 反映は `finish.sh knowledge-commit flush` で行う。staging を取り込む merge commit を作業ツリーに触れずに作り、base へ送る（hook も起動しない）。直接 push できない・方針で直接 push しない base は `flush --pr` を使う。使い捨てのブランチ `knowledge/flush-<日時>` から PR が作られるので、**「Create a merge commit」でマージする**（squash / rebase すると祖先関係が切れて、反映済みの知見も未反映として数え続ける）。`--dry-run` で反映する件数を先に見られる
- `/ace-refine` は flush の直後（未反映 0 件）に行う。base 側で知見ファイルを直接変えると、次の書き込みか flush が衝突で止まる。止まったら、staging に base を取り込んで衝突を解き（`version` / `ace_entry_count` / Changelog は merged tree から再生成）、staging へ push してからやり直す（force push はしない）

### 導入先で外れる点の書き方

導入先の運用が上の既定から外れるときは、この節の直後に「導入先での運用」として次の項目を書く（書かない項目は既定どおり）。

| 項目 | 書く内容の例 |
| --- | --- |
| モードと理由 | 「まとめて。develop へのマージが 1 日 40 本を超え、全件ゲートが 24 分かかるため」 |
| 反映の頻度と担当 | 「毎日、その日の最後のマージの後に最初にセッションを閉じる人が flush する」 |
| 反映の経路 | 「develop へは直接 push しない方針なので、flush は常に `--pr`。flush PR だけは merge commit でマージする（通常の PR は squash）」 |
| ゲートとの関係 | 「staging の push では CI を走らせない。flush PR の CI で知見ファイルの検査を通す」 |
| staging の名前 | 既定（`knowledge/staging`）以外を使うときだけ |

## 概要

ACE (Agentic Context Engineering) サイクルは、マージ後・cleanup 後に、**原則から推論で導けない知見（A〜D の B / C）がある PR だけ** AIツールと協力して知見を抽出・評価・記録する運用手順です（既定チェーンは `/merge-cleanup` → `/retrospective` で、毎 PR は回さない）。

**目的**: 開発で得た知見のうち、原則から推論で導けない固有の事実や取り返しのつかない罠を構造化し、AIツールが次回タスクで自動参照できる Playbook エントリとして永続化する

**実行タイミング**: マージ後・cleanup 後（`<default-branch>`、または最新 `origin/<default-branch>` の detached HEAD で実行）、A〜D の B / C の候補がある PR だけ

### 運用パターン

ACE 知見コミットのマージ方針は **git-workflow.md ステップ10 §運用パターン（マージ方針）** を SSOT とする（`/ace-setup` の配置対象外・`${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/git-workflow.md` からコピー）。要約：

- **保護判定（必須）**: 直 push を試す前に `<default-branch>` の保護有無を確認する（branch protection API → rulesets API → 判定不能なら既定を試して拒否メッセージで切替）。判定は Playbook への最初の編集より前に行い、保護時は知見ブランチ、判定不能時は detached HEAD へ移ってから書く（`/ace-curate` 手順1）。
- **既定（推奨）**: 直 push を止める保護の無い `<default-branch>` にのみ適用（force push の禁止だけの classic 保護は `classic=protected-no-pr` で、rulesets にも `pull_request` type が無ければ直 push。判定は git-workflow.md の保護判定）。`<default-branch>` に直接 commit + push（PLAYBOOK.md は append-only ＋ PRスコープ式 ID で衝突しない）。
- **chore PR 経路**: 大人数チーム / 知見レビューを残したい場合は任意エスカレーション、**`<default-branch>` に直 push を止める保護（classic の PR 必須・必須チェック・push 制限・署名必須・読み取り専用、または rulesets の `pull_request` type）がある場合は必須経路**。`chore/ace-from-pr-<PR番号>` の小 PR（commit type は commitlint の許容リストにより `chore` 等へ置換されうる）。
- ここでの `<default-branch>` 直 push は `knowledge:`（または置換後の type）付き knowledge 単独コミット（PLAYBOOK・観測台帳の追記だけ。`/ace-curate` と `/retrospective` の両方が書いた回は共通の書き込み口 `scripts/knowledge-commit.sh` が 1 コミットに畳む）に限った意図的フローであり、ACE-012（うっかり `<default-branch>` 直 push の事故防止）とは別物。保護判定は `/ace-curate` 手順1、commit type 置換の詳細は手順5。

**まとめて反映（任意）**: 知見を知見専用ブランチへ書き、`finish.sh knowledge-commit flush` で base へまとめて反映する。上の「反映の時期（マージごと / まとめて）」を参照。

**autonomous（任意）**: subagent と専用 worktree で ACE キャプチャを非同期化するパターン。導入は ace-autonomous.md（`/ace-setup` の配置対象外・`${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/ace-autonomous.md` からコピー）と ff-dev-toolkit プラグイン同梱の `docs-template/scripts/ace/` テンプレートを参照（Issue [#367](https://github.com/feel-flow/ai-spec-driven-development/issues/367)）。

**所要時間**: 5〜15分（AIツール支援あり）

---

## Phase 1: Generate（知見抽出）

### 対象データ

| データソース     | 取得方法                                              | 主な知見                                                                                                                                         |
| ---------------- | ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| PR diff          | `gh pr diff ${PR_NUMBER}`                             | コード変更のパターン、設計判断                                                                                                                   |
| PR description   | `gh pr view ${PR_NUMBER} --json body`                 | spec にない判断 / spec から変更した点 / 捨てた選択肢（implementation-notes 転記済み、ACE-034） |
| Issue 内容       | `gh issue view ${ISSUE_NUM}`                          | 元々の課題、要件                                                                                                                                 |
| レビューコメント | `gh api repos/OWNER/REPO/pulls/${PR_NUMBER}/comments` | 指摘事項、改善点                                                                                                                                 |
| CI/CD ログ       | GitHub Actions の結果                                 | ビルド・テストの教訓                                                                                                                             |

### AIプロンプトテンプレート

```
以下のPR情報または明示指定資料（資料単独ならIssue必須）を分析し、将来の開発で役立つ知見を抽出してください。

## PR情報
- PR: #${PR_NUMBER}
- Issue: #${ISSUE_NUM}
- タイトル: ${PR_TITLE}

## 分析観点
1. **コーディングパターン**: 採用した設計判断とその理由
2. **テスト戦略**: テストの書き方で得た教訓
3. **セキュリティ**: 脆弱性対策の知見
4. **パフォーマンス**: 最適化のヒント
5. **アーキテクチャ**: 構造上の決定事項
6. **プロセス**: ワークフロー・ツール活用の改善点
7. **ドメイン**: 業務用語・主体別の制約・状態遷移・データ整合条件・仕様の理由。Evidence / Verification / Distill-Toを返し、実装観測だけはunverified、矛盾はconflicting、根拠なしは登録しない。

補助の**判断ログ**: spec にない判断 / spec から変更した点 / 捨てた選択肢（#1「採用した判断」を補完するレイヤ。データソースは上記表「PR description」行、ACE-034。カテゴリは `process` または `architecture` を推奨。試行中: [Issue #421](https://github.com/feel-flow/ai-spec-driven-development/issues/421)、5 PR で評価）

## 出力形式
各知見について以下を出力してください:
- タイトル（簡潔で検索しやすい）
- カテゴリ（正準一覧は [PLAYBOOK.md §カテゴリ一覧](../../08-knowledge/PLAYBOOK.md#カテゴリ一覧) を参照し、ここへ重複列挙しない）
- Insight（知見の本質 1-2文）
- Context（発見した状況）
- Action（推奨アクション）
- 汎用性（汎用的 / プロジェクト固有）
- 再現性（高 / 中 / 低）
- 影響度（高 / 中 / 低）
```

### 出力例

```
## 知見候補 1
- タイトル: Prisma の findMany で関連を eager loading しないと N+1 になる
- カテゴリ: performance
- Insight: ユーザー一覧取得時に関連テーブルを include しないと N+1 クエリが発生
- Context: PR #42 でユーザー一覧APIのレスポンスが3秒超に
- Action: findMany 使用時は include オプションを必ず検討する
- 汎用性: プロジェクト固有（Prisma使用時）
- 再現性: 高
- 影響度: 高
```

---

## Phase 2: Reflect（評価・分類）

<a id="ace-ad-classification"></a>

### A〜D の 4 区分判定（入口フィルタ）

各知見候補について、再現性・新規性の照合より先に「原則から推論で導けるか」で 4 区分に分類する。**A / D の候補は破棄理由つきで落とす**（一般論・原則から導ける手順・手続きの感想は Playbook へ積まない）。

| 区分 | 判定 | ACE での扱い |
| --- | --- | --- |
| A | 原則から推論で導ける | 記録しない（破棄理由つきで落とす） |
| B | 導けない固有の事実（ツールの癖・環境の事実・実測された罠） | 記録する |
| C | 導けても 1 回の失敗が取り返せない | 仕組み（hook・script・テスト）で強制し、記録は 1 行 |
| D | 手続きのための手続き | 記録しない（破棄理由つきで落とす） |

### 評価チェックリスト

各知見候補について、以下を確認する：

```
□ A〜D の区分が B または C か？
  → A（原則から推論で導ける）・D（手続きのための手続き）は破棄理由つきで落とす
  → C（1 回の失敗が取り返せない）は仕組み（hook・script・テスト）で強制し、記録は 1 行に留める

□ 再現性が「中」以上か？
  → 「低」の場合は記録しない（一度きりの事象）

□ 影響度が「中」以上か？
  → 「低」の場合は記録しない（些末な知見）

□ 既存 Playbook エントリと重複しないか？
  → 重複する場合は既存エントリの Helpful +1

□ domainは既存仕様を先に確認し、記載済みなら正本へ案内する。矛盾は根拠を両側残しconflictingとして扱い、既存仕様を上書きしない。

□ 非domainの既存 Playbook エントリと矛盾しないか？
  → 矛盾する場合は既存エントリを deprecated → 新エントリ作成

□ プロジェクト固有の文脈が十分に記述されているか？
  → 汎用的すぎる知見（「テストを書こう」等）は価値が低い

□ 一回性のインシデント叙述になっていないか？
  → 特定障害のタイムライン・復旧ログは TROUBLESHOOTING.md / runbook へ。
    Playbook に残すのは「次に同型の状況で使える主張」だけ
```

### 既存エントリとの照合

```bash
# Playbook 内の既存エントリを確認
# /knowledge-lookup で live 本文をカテゴリ横断で探す
# 索引を運用している場合は PLAYBOOK.md のエントリ一覧も参照

# AIツールに照合を依頼する場合:
「PLAYBOOK.md の既存エントリを読み、以下の知見候補と重複・矛盾がないか確認してください:
[知見候補のリスト]」
```

### 照合結果と対応アクション

| 照合結果   | アクション                         | 例                                                            |
| ---------- | ---------------------------------- | ------------------------------------------------------------- |
| **A / D**  | 破棄理由つきで落とす               | 「原則から推論で導ける（A）／手続きのための手続き（D）→ 破棄」 |
| **重複**   | 既存エントリの Helpful +1          | 「ACE-003 と同じ内容 → Helpful を 2 → 3 に更新」              |
| **矛盾**   | 既存を deprecated → 新エントリ作成 | 「ACE-005 の推奨が古い → deprecated、ACE-012 として新規追記」 |
| **新規（B / C）** | Phase 3 へ進む（C は仕組みで強制し記録は 1 行） | 「既存に該当なし → 該当カテゴリのサブファイルへ追記」         |
| **低価値** | 記録しない                         | 「再現性低・影響度低 → スキップ」                             |

---

## Phase 3: Curate（増分更新）

### 手順

#### 1. エントリID の採番

ID は **PRスコープ式**（`ACE-<PR番号>-<連番>`）。採番ルールの SSOT は [PLAYBOOK.md §エントリID規則](../../08-knowledge/PLAYBOOK.md#エントリid規則)。

```bash
# 対象 PR の既存エントリ ACE-<PR番号>-* を確認し、最大連番 +1（既存が無ければ連番 1 = ACE-<PR番号>-1）
# 例: PR #438 で初回 → ACE-438-1、2 件目 → ACE-438-2
# 非PR由来は ACE-i<Issue番号>-<連番>（例: ACE-i425-1）
```

**採番前ガード（自己修復）**: 採番の前に、対象 PLAYBOOK.md に「エントリID規則」セクションが存在するか確認する。存在しない場合（旧形式 PLAYBOOK、または plugin 非経由でセットアップされたプロジェクト）は、利用中 plugin 同梱の `docs-template/08-knowledge/PLAYBOOK.md`、または上流の [ai-spec-driven-development リポジトリの同ファイル](https://github.com/feel-flow/ai-spec-driven-development/blob/HEAD/docs-template/08-knowledge/PLAYBOOK.md#エントリid規則) から「エントリID規則」セクションをコピーして追加してから採番する（この状況では自プロジェクトの PLAYBOOK にセクション自体が無いため、自分自身はコピー元にできない。挿入位置は「運用ルール」セクションの直後、無ければ先頭見出し直後）。既存の ID なしエントリ・旧連番エントリ（3 桁・4 桁以上とも）は改名・書き換えせず共存させる。旧形式のローカル ACE コマンド（ID なし採番の `.claude/commands/ace.md` 等）を検出した場合は、PRスコープ式コマンドへの一本化をユーザーに提案する。

#### 2. カテゴリ別サブファイルへの追記

該当カテゴリファイルの末尾に、コンパクト正準フォーマットで追記（SSOT は [PLAYBOOK.md §エントリテンプレート](../../08-knowledge/PLAYBOOK.md#エントリテンプレート)）：

```markdown
<a id="ace-438-1"></a>

### ACE-438-1: [検索可能な主張 1 文のタイトル]

| Category | [カテゴリ] | Origin | PR #${PR_NUMBER} |
| Date | YYYY-MM-DD |
| Helpful | 0 | Harmful | 0 |
| Status | active |

[本文 2〜4 文。知見の本質 → 非自明な適用条件 → 推奨アクション]

---
```

- 1 エントリの行数バジェットは **15 行**（anchor 行〜終端 `---`）。例外は `<!-- ace-line-budget-exception: 理由 -->` を添えて 30 行まで
- 旧テーブル形式（`| フィールド | 値 |` + Insight/Context/Action）は読み取り互換として共存させる。新規追記には使わない
- `playbook/<category>.md` が無ければ [PLAYBOOK.md §新規カテゴリファイルのテンプレート](../../08-knowledge/PLAYBOOK.md#新規カテゴリファイルのテンプレート) で作成する
- エントリ本体はカテゴリファイルへ追記する。通常は `PLAYBOOK.md` の §エントリ一覧にも索引行を追加する。[索引の省略](../../08-knowledge/PLAYBOOK.md#索引の省略)を宣言した Playbook では本文で照合し、新規索引行の追加を省く。件数・版・Changelog は引き続き更新する

**anchor 命名規則**: 見出し直前に `<a id="ace-XXX"></a>` を 1 行付与（エントリ ID を小文字化、例 `ace-438-1`）。詳細・根拠は SSOT である [PLAYBOOK.md 記述ガイドライン](../../08-knowledge/PLAYBOOK.md#記述ガイドライン) を参照。

#### 3. Frontmatter の更新

`version` / `ace_entry_count` / Changelog を確定する直前に、clean な tree で `origin/<default-branch>` を明示 refspec により fetch する。remote が先行していれば追記前に取り込み、取得不能・diverge は stale 値へ fallback せず停止する。fresh read は同時 read を防がない。直 push は non-fast-forward を境界とする。`.version-claims` contract がある場合は**直 push / PR のどちらでも**、PLAYBOOK.md と同じ commit で `.version-claims/docs/08-knowledge/PLAYBOOK.md.claim` の `document` / `version` / `change` を3行だけで更新する。version 不変のカウンター更新でも `change` を更新する。`change` は ff-dev-toolkit 同梱の `scripts/update-version-claim.sh` が最新 base/current の blob ID から Git 設定非依存で生成する。同じ文書の直 push と PR が交差しても claim の content conflict で停止し、最新 tree から再生成する。claim の片寄せ・削除で競合を回避しない。

`version` の上げ方（semver）:

| 変更内容                         | `version` の操作                          | 例                  |
| -------------------------------- | ----------------------------------------- | ------------------- |
| **新規エントリ追加**（1 件以上） | **minor +1**し、patch は **0 にリセット** | `1.59.1` → `1.60.0` |
| **カウンター更新のみ**           | **変更しない**                            | `1.60.0` のまま     |
| **パッチ上げは使わない**         | ACE curate では patch を上げない          | —                   |

```yaml
# version: 新規エントリ時のみ minor +1（patch は 0）
# changeImpact: minor 上げ = medium（欠落時は --write が自動追記）
# ace_entry_count: merged tree の live 実数（archive 除外）。ローカル値へ +N しない
# （管理フィールドの行内コメントは sync-playbook-frontmatter が拒否するため独立行に書く）
version: "1.X.0"
updated: "YYYY-MM-DD"
changeImpact: medium
ace_entry_count: N
```

#### 3b. Changelog の更新

`PLAYBOOK.md` の `## Changelog` セクション先頭へ当該版を追記する（**version と最新 `### [x.y.z]` の一致が必須**。`ace:check-playbook-frontmatter` が検証）。

```markdown
### [1.X.0] - YYYY-MM-DD

#### 追加

- ACE-XXX: [タイトル要約]（Issue #N / PR #N）

#### カウンター更新

- ACE-YYY: Helpful +1（[理由]）
- ACE-ZZZ: Helpful +1 ×2（[理由]）
- ACE-WWW: Helpful +1 — [理由]
```

- カウンター更新が無ければ `#### カウンター更新` は省略
- カウンター更新のみの curate では新版を作らず、最新版ブロックへ追記する
- `#### カウンター更新` 配下は **1 行 1 ID**（上の 3 形のいずれか）。複数 ID を `- Helpful +1: ACE-A / ACE-B（理由）` のように 1 行へ束ねない — Jev の評価セット生成器（ff-dev-toolkit 同梱 `scripts/jev/build-ace-eval-sets.ts`）がその行を読めず exit 2 で止まり、「4. コミット」の `finish.sh knowledge-commit add` も同じ判定で行を名指しして止まる（`#### 変更` など他の見出しの配下は読まない）

#### 4. コミット

コミットは `/ace-curate` 手順 5 が共通の書き込み口（同梱 `scripts/finish.sh knowledge-commit` の `add` → `commit`）で作る。**素の `git commit` を手で打たない** — 書き込み口は commit の直前に検査用の合成 identity（`user.name=fixture` / `user.email=*@example.invalid`）を止め、コミット対象を記録したパスへ固定する。この停止はホストの hook に依存しないので、どのホスト（Claude Code / Codex / grok）でも同じように働く — 裏返せば、素の `git commit` にはどのホストでもこの停止が掛からない。合成 identity で止まったら、表示される復旧手順（`git config --local --unset user.name` / `user.email` で漏れた値を消す）に従う。

書き込み口が作るコミットメッセージ（件名は短く、カテゴリは body に置く — commitlint の header-max-length 対策）:

```text
knowledge: ACE-438-1 Prisma findMany の N+1 防止

Categories: performance
```

複数エントリの場合、件名は `knowledge: ACE-438-1 / ACE-438-2` のように ID を並べ、各要約を本文へ 1 行ずつ置く。

push が non-fast-forward なら、remote のエントリと版ブロックを保全して rebase し、version / `ace_entry_count` / Changelog を最新 tree から再生成する。全ゲートを再実行して通常 push を最大 3 回再試行し、収束しなければ直列化を求めて停止する。force push は使わない。

---

## 定期 Refine（grow-and-refine）

domainはHelpfulに依存せず5状態に分類し、未反映は自動archiveしない。別PRへの反映とDistilled-To記録は[ドメイン知識契約](./ace-domain.md)に従う。

Generate → Reflect → Curate は「増やす」一方向のサイクルであり、放置すると Playbook は肥大化して検索面が劣化する。**`/ace-refine`** が「整える」側を担う：

| 操作 | 対象 | 結果 |
| --- | --- | --- |
| アーカイブ | helpful=0 かつ stale（既定 30 日。作成からの経過と最終参照からの経過の両方に適用） | `playbook/archive/<category>.md` へ verbatim 移動 |
| 圧縮 | 行数バジェット超過エントリ | 原文をアーカイブへ保全 → live 側をコンパクト正準形式へ意味保存要約 |
| 統合 | 近似重複ペア | カウンター合算で 1 本化、敗者はアーカイブ + ポインタ |
| 昇格（非domain） | Helpful >= 5 | `docs/03-implementation/PATTERNS.md` へ蒸留追記（元エントリは残す） |

- **実行タイミング**: 月次、または `check-category-size` の件数ゲートがブロックしたとき・refine 目安（既定 130 件）の警告・エントリ密度の警告（導出上限超過）が出たとき
- **安全設計**: dry-run レポート（`scripts/ace/ace-refine-report.ts`）→ ユーザー承認 → 適用。承認前にファイルを書き換えない。原文は必ずアーカイブへ保全する
- 手順の SSOT は `/ace-refine` スキル本体（plugin 同梱）

---

## 手動実行チェックリスト

マージ後・cleanup 後に以下のチェックリストで ACE サイクルを実行：

```
## ACE サイクル チェックリスト（PR #___ / Issue #___）

### Phase 1: Generate
- [ ] PR diff を確認
- [ ] レビューコメントを確認
- [ ] AIツールで知見候補を抽出

### Phase 2: Reflect
- [ ] 各候補を A〜D で判定し、A / D は破棄理由つきで落とす（C は仕組みで強制し記録は 1 行）
- [ ] 各候補の再現性・影響度を評価
- [ ] 既存 Playbook エントリとの照合
- [ ] 重複エントリの Helpful カウンター更新
- [ ] 矛盾エントリの deprecated 処理

### Phase 3: Curate
- [ ] 新規エントリをコンパクト正準フォーマットで該当カテゴリファイル末尾に追記
- [ ] 各エントリが行数バジェット内（15 行以内。例外宣言付きでも 30 行以内）
- [ ] push 直前に remote を最新化し、Frontmatter 更新（version=minor+1 on 新規 / updated / changeImpact=medium / ace_entry_count=live 実数）
- [ ] Changelog 更新（当該版の `#### 追加` / `#### カウンター更新`。version と最新見出し一致）
- [ ] 同期検証が exit 0（count + version↔Changelog + changeImpact）— npm script 登録済みなら `npm run ace:check-playbook-frontmatter`、未登録で `scripts/ace/sync-playbook-frontmatter.ts` が存在するなら `npx --yes tsx scripts/ace/sync-playbook-frontmatter.ts docs/08-knowledge/PLAYBOOK.md --check`、未導入なら `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace/sync-playbook-frontmatter.ts" docs/08-knowledge/PLAYBOOK.md --check`（3 択から 1 本だけ実行）
- [ ] コミット（件名 `knowledge: ACE-XXX <要約>`、カテゴリは body の `Categories:` 行）

### 並行作業（任意）
- [ ] 重要な知見は GitHub Discussions にも投稿
- [ ] Discussion 内に ACE-XXX ID を記載

### 定期 Refine（月次 or ゲート発火時）
- [ ] dry-run レポートを確認 — `scripts/ace/ace-refine-report.ts` が存在するなら `npx --yes tsx scripts/ace/ace-refine-report.ts docs/08-knowledge/PLAYBOOK.md`、未導入なら `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace/ace-refine-report.ts" docs/08-knowledge/PLAYBOOK.md`（2 択から 1 本だけ実行）
- [ ] 承認のうえ `/ace-refine` で アーカイブ / 圧縮 / 統合 / 昇格 を適用
```

> チェックリスト内の `FF_DEV_TOOLKIT_ROOT` は ff-dev-toolkit プラグインのインストール先ルート（Claude Code では `${CLAUDE_PLUGIN_ROOT}` が渡る。他ホストでは読み込んだ SKILL.md の位置から解決する — 各 SKILL.md 冒頭の「プラグインルートの固定」契約を参照）。未導入プロジェクト向けの fallback 行を実行する前に、この変数を実パスへ解決しておくこと。

---

## GitHub Discussions との併用ガイド

### 使い分け表

| 観点             | ACE Playbook                | GitHub Discussions         |
| ---------------- | --------------------------- | -------------------------- |
| **いつ使う**     | B / C 知見がある PR のマージ・cleanup 後 | 重要な知見のみ（選択的）   |
| **何を書く**     | 構造化された短い知見        | 詳細な解説・コード例・議論 |
| **誰が読む**     | AIツール（+ 人間）          | チームメンバー（人間）     |
| **更新頻度**     | B / C 知見がある PR のみ（開発 PR が多い導入先はまとめて＋週 1 回 flush を推奨） | 低（重要な知見のみ）       |
| **フォーマット** | テーブル + 短文（固定形式） | 自由記述                   |

### 推奨フロー（マージ後・cleanup 後）

```
1. ACE サイクルを実行 → Playbook にエントリ追記
2. 重要な知見は GitHub Discussions にも投稿（任意）
3. 相互参照を記録:
   - Playbook エントリの Context に「詳細は Discussion #XX を参照」
   - Discussion 本文に「ACE Playbook (ACE-XXX) にも構造化記録済み」
```

### 両方に記録すべきケース

- レビューで大きな設計変更があった場合
- チーム全体に共有すべき重要な教訓
- 新技術・ライブラリの導入判断
- セキュリティに関する知見

### Playbook のみで十分なケース

- 小さなコーディングパターン
- テストの書き方のコツ
- ツール設定の微調整
- 軽微なパフォーマンス改善

---

## トラブルシューティング

### 知見が抽出されない

**原因**: PR の変更が軽微（typo修正、依存関係更新等）
**対応**: 全ての PR で ACE サイクルを実行する必要はない。以下に該当する場合はスキップ可能：

- typo 修正のみ
- 依存関係のバージョン更新のみ
- ドキュメント修正のみ（内容変更なし）
- 自動生成ファイルの更新のみ

### 既存エントリとの照合が難しい

**原因**: Playbook のエントリ数が増えて全体把握が困難
**対応**: AIツールに照合を依頼する。カテゴリでフィルタリングすると効率的：

```
「PLAYBOOK.md の Category: performance のエントリを列挙し、
以下の知見候補と重複がないか確認してください」
```

### エントリ密度の警告が出た（行数が導出上限を超えた）

導出上限は `ヘッダ行数 + 件数 × 16`（16 = 行数バジェット 15 + ブロック間の空行 1）。超過は「ファイルが大きい」ではなく「**1 エントリが太い**」の意味である。

**対応**: (1) 旧テーブル形式のエントリを `/ace-refine` でコンパクト正準へ正準化する（原文は `playbook/archive/` へ verbatim 保全）。(2) それでも再超過が常態化するなら [PLAYBOOK.md のファイル分割ルール](../../08-knowledge/PLAYBOOK.md#ファイル分割ルール) に従って、検索語彙が分岐するときだけカテゴリ分割する。総量そのものは件数ゲート（refine 目安 130 件・警告 / ブロック上限 380 件・exit 1）が担当する

### 知見が「効いているか」わからない（再利用計測）

**対応**: 再利用計測レポートを実行し、Helpful カウンター（手動更新）と実際の参照実績（git log / 相互参照）の乖離を確認する。

```bash
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace/ace-reuse-report.ts" docs/08-knowledge/PLAYBOOK.md
# 閾値の上書き（既定 30 日）
ACE_REUSE_STALE_DAYS=120 FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/ace-run-ts.sh" "${FF_DEV_TOOLKIT_ROOT}/docs-template/scripts/ace/ace-reuse-report.ts" docs/08-knowledge/PLAYBOOK.md
```

- **git参照**: `knowledge:` キュレーションコミットを除くコミットの件名・本文中の ACE ID 言及数
- **相互参照**: PLAYBOOK 内で他エントリから参照されている数
- **Archive 候補**: 作成から閾値以上経過し、git 参照が閾値以内にないアクティブエントリ（候補の列挙のみ。アーカイブの実施は別途設計）
- **推奨頻度**: 月次、または Playbook の行数警告が出たタイミング

### コミットメッセージの規則を忘れた

形式の正本は本書「[4. コミット](#4-コミット)」で、ここへ複製しない。コミットは手で組み立てず、`/ace-curate` 手順 5 の共通の書き込み口に作らせる。

---

## 関連リソース

- **概念説明**: [ACE フレームワーク](https://github.com/feel-flow/ai-spec-driven-development/blob/HEAD/docs/ACE_FRAMEWORK.md) - ACE の理論的背景
- **Playbook テンプレート**: [PLAYBOOK.md](../../08-knowledge/PLAYBOOK.md) - 運用ルールと索引の SSOT
- **ナレッジ管理**: knowledge-management.md - GitHub Discussions ベースの管理（`/ace-setup` の配置対象外・`${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/knowledge-management.md` からコピー）
- **autonomous 化**: ace-autonomous.md - subagent + worktree（任意。`/ace-setup` の配置対象外・`${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/ace-autonomous.md` からコピー）
- **Git ワークフロー**: git-workflow.md - ワークフロー全体の中での位置づけ（`/ace-setup` の配置対象外・`${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/deployment/git-workflow.md` からコピー）
- **親ドキュメント**: `docs/05-operations/DEPLOYMENT.md` - 運用ガイド索引（未配置なら `${FF_DEV_TOOLKIT_ROOT}/docs-template/05-operations/DEPLOYMENT.md` からコピー）

---

## Changelog

### [1.12.1] - 2026-12-18

#### 修正

- `/ace-setup` 単独での導入に合わせて、運用ガイド索引のコピー元と同梱スクリプトによる再利用計測の手順を示した

### [1.12.0] - 2026-11-23

#### 変更

- 既定チェーンを `/merge-cleanup` → `/retrospective` に改め、`/ace-curate` は原則から推論で導けない知見（A〜D の B / C）がある PR だけ実行する運用とした
- Phase 2（Reflect）に A〜D の 4 区分判定を追加し、A / D の候補は破棄理由つきで落とし、C は仕組み（hook・script・テスト）で強制して記録は 1 行に留める規則を明記した
- 「反映の時期」に、開発 PR が多い導入先向けの推奨形として「まとめて（`mode=batch`）＋週 1 回の flush（`warn_after_days` の既存警告を合図にする）」を明示した

### [1.11.0] - 2026-11-18

#### 変更

- 件数ゲートのブロック上限の既定値の記載を、`check-category-size` の既定値の更新（380 件）に合わせて更新した

### [1.10.0] - 2026-11-07

#### 追加

- 反映の時期（マージごと / まとめて）の選び方・切り替え方・まとめるモードの流れ・導入先で外れる点の書き方を追加した

### [1.9.0] - 2026-11-06

#### 追加

- 索引を省略する Playbook の照合と追記手順を追加した

### [1.8.0] - 2026-10-11

#### 変更

- 「3b. Changelog の更新」へ `#### カウンター更新` の 1 行 1 ID の契約形（3 形）を明記し、複数 ID を 1 行へ束ねた行は Jev の評価セット生成器と `finish.sh knowledge-commit add` が止めることを書いた（束ね形がリリースの全件ゲートまで届いて赤になった）

### [1.7.0] - 2026-09-29

#### 変更

- トラブルシューティング「コミットメッセージの規則を忘れた」を「4. コミット」への参照へ置き換えた（件名にカテゴリ（`[category]`）を置く旧形式の例が残り、同じ文書の中で正本と矛盾していた）
- `/ace-setup` が配置しない文書（knowledge-management.md / git-workflow.md / ace-autonomous.md）への角括弧リンクを、コピー元を示す案内テキストへ置き換えた（配置直後の導入先でリンク切れになっていた）

### [1.6.0] - 2026-09-29

#### 変更

- 「4. コミット」を素の `git commit` の例から共通の書き込み口（`finish.sh knowledge-commit`）の手順へ置き換えた。合成 identity の停止は書き込み口の中にあり（ホストの hook には無い）、手で `git commit` を打つとどのホストでも素通りするため

### [1.5.0] - 2026-09-24

#### 変更

- 直 push の対象を knowledge 単独コミット（PLAYBOOK・観測台帳の追記）とし、`/ace-curate` と `/retrospective` の両方が書いた回は共通の書き込み口が 1 コミットに畳むことを明記した

### [1.4.0] - 2026-08-31

#### 変更

- 件数ゲートのブロック上限の既定値を更新した

### [1.3.0] - 2026-08-30

#### 変更

- Phase 1 のカテゴリ列挙を PLAYBOOK.md のカテゴリ一覧参照へ置換し、分類 SSOT を一本化した
- Phase 3 の追記先を `playbook/<category>.md` に明記し、PLAYBOOK.md へは索引行だけを追加する手順に統一した
- 配布ツリー外の ACE フレームワーク参照を公開リポジトリの `HEAD` 絶対 URL に変更した

### [1.2.0] - 2026-07-17

#### 追加

- 採番前ガード（自己修復）を追加: 「エントリID規則」セクション欠落時に plugin 同梱テンプレ / 上流リポジトリからコピーして復元し、旧形式ローカル ACE コマンド検出時は移行を提案する

### [1.1.0] - 2026-05-20

#### 追加

- Phase 1 分析観点に「7. 判断ログ」を追加（試行中、5 PR で評価）。詳細は §Phase 1 観点 7（Issue [#421](https://github.com/feel-flow/ai-spec-driven-development/issues/421)、ACE-034 連動）

### [1.0.0] - YYYY-MM-DD

#### 追加

- 初版作成：ACE サイクル（Generate → Reflect → Curate）の運用手順を文書化
