# Multi-CLI Agent Orchestration

## 概要

4つのAI CLI（Claude Code / Codex / Copilot / Grok）を統一オーケストレーターで並列実行し、**Review（レビュー）** / **Explore（探索）** / **Implement（実装）** の3タスクタイプを実行する仕組み。

> **Note**: GitHub Copilot CLI は従量課金へ移行したため、**Review タスクの既定ラインナップから除外**しています（`--cli copilot-cli` でオプトイン）。Explore / Implement では引き続き既定で使用します。

## アーキテクチャ

```
multi-agent.sh --task review|explore|implement [options]
  ↓
  adapter-common.sh (タスクタイプ対応の prompt 構築)
  ↓
  各 CLI adapter (タスクタイプ対応の sandbox/permissions)
  ↓
  perspectives/{task}/*.md (タスク別プロンプトテンプレート)
```

### コンポーネント

| コンポーネント          | 説明                                                                                       |
| ----------------------- | ------------------------------------------------------------------------------------------ |
| `multi-agent.sh`        | 統一オーケストレーター（入口。使い方のヘッダー（--help）・CLI レジストリ・タスク種別の既定・main） |
| `lib/multi-agent-*.sh`  | オーケストレーターの本体（責務ごとの構成ファイル。入口が開始時に読む。直接起動しない）     |
| `multi-review.sh`       | 後方互換ラッパー（→ multi-agent.sh --task review）                                         |
| `adapter-common.sh`     | 共通ユーティリティ（prompt構築、出力、タイムアウト）                                       |
| `*-adapter.sh`          | CLI固有の薄いラッパー（4つ）                                                               |
| `perspectives/`         | タスクタイプ別プロンプトテンプレート                                                       |
| `agent-config.yaml`     | 設定ファイル（v2.0）                                                                       |

## タスクタイプ

### Review（レビュー）

コード変更を分析し、問題を検出する read-only タスク。

下表の CLI は **distributed モードでの所有 CLI**（分散プランの割当）。review 既定の pair モードでは主レビュワーが全 review 観点を担当するため、この割当は distributed モードでのみ効く。

| Perspective          | distributed 所有 CLI | 内容                   |
| -------------------- | ------------- | ---------------------- |
| type-design-analysis | claude-code   | 型設計分析             |
| code-review          | codex-cli     | コードレビュー         |
| error-handler-hunt   | grok-cli      | エラーハンドリング検出 |
| test-analysis        | codex-cli     | テスト分析             |
| comment-analysis     | claude-code   | コメント分析           |
| security-analysis    | grok-cli      | セキュリティ分析       |
| code-simplification  | claude-code   | コード簡素化           |
| acceptance-criteria  | codex-cli     | 受け入れ条件（GWT/DoD）照合 |

表は所有レジストリです。最終的な distributed review で、headless Grok が型付き判定行を返せない既知の経路（コマンド実行を要する観点。名簿は `headless_grok_unreliable_review_perspectives` の 1 か所。着手時は `error-handler-hunt` と `security-analysis`）は、既存の fallback 順で利用可能な別 CLI（通常 Codex、無ければ Claude）へ明示振替します。コスト調整後にも適用し、理由とコスト帯を表示します。明示 CLI / 除外で代替が許されなければ dry-run でも非 0 で診断し、Grok 自身への native 委譲はそのまま使います。pair / cross-model のモデル選択は変更しません。

### Explore（探索）

コードベースを分析し、構造やパターンを可視化する read-only タスク。

| Perspective           | デフォルトCLI | 内容                   |
| --------------------- | ------------- | ---------------------- |
| architecture-analysis | claude-code   | アーキテクチャ構造分析 |
| dependency-mapping    | codex-cli     | 依存関係マッピング     |
| api-surface-analysis  | copilot-cli   | API サーフェス分析     |
| tech-debt-assessment  | grok-cli      | 技術的負債評価         |
| pattern-discovery     | grok-cli      | パターン検出           |

### Implement（実装）

コード生成・変更をステージングディレクトリに出力するタスク。

| Perspective            | デフォルトCLI | 内容             |
| ---------------------- | ------------- | ---------------- |
| feature-implementation | claude-code   | コア実装         |
| refactoring            | codex-cli     | リファクタリング |
| test-writing           | copilot-cli   | テスト生成       |
| documentation          | codex-cli     | ドキュメント生成 |
| migration              | grok-cli      | マイグレーション |

## 使い方

本書は [Multi-CLI Review Orchestration §ff-dev-toolkit plugin root の固定](./multi-cli-review-orchestration.md#ff-dev-toolkit-plugin-root-prerequisite) とセットで導入する。AI host は読み込み済みplugin情報と `FF_DEV_TOOLKIT_PROJECT_ROOT` を渡し、同節の resolver + guard fence 全体と下の直接実行コマンドを1回の Bash tool 呼び出し / shell script body で実行する。`multi-agent.sh` / `multi-review.sh` は消費プロジェクトの `scripts/` へコピーされない。

### CLI から

```bash
# Review
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task review --dry-run
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task review

# Explore
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task explore --description "認証フローの調査" --dry-run
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task explore --description "認証フローの調査"

# Implement
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task implement --description "バリデーション追加" --dry-run
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task implement --description "バリデーション追加"

# 後方互換
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --dry-run
```

### Claude Code スラッシュコマンド

```
/multi-review
/multi-explore 認証フローの調査
/multi-implement バリデーション関数の追加
```

### オプション

| オプション                | 説明                                    | デフォルト                |
| ------------------------- | --------------------------------------- | ------------------------- |
| `--task`                  | タスクタイプ                            | review                    |
| `--description`           | タスク説明                              | (explore/implementで必須) |
| `--cli <name>`            | 特定CLIのみ実行                         | 全CLI                     |
| `--perspective <name>`    | 特定perspectiveのみ。distributed では所有CLIだけが残る | 全perspective             |
| `--strategy`              | balanced/minimize_cost/maximize_quality（明示 `--cli` は置換しない。minimize_cost の振替は分散プラン専用で、pair モードでは適用されず通知のみ。左記 3 値以外は typo とみなし dry-run でも非 0 で拒否 — フラグ・設定ファイルどちらの経路でも、値の出所付きでエラーになる） | タスク別                  |
| `--mode`                  | distributed/cross-model                 | distributed               |
| `--parallel/--sequential` | 実行方式                                | parallel                  |
| `--include-diff`          | implementにdiffを含める                 | false                     |
| `--dry-run`               | プラン確認のみ                          | false                     |
| `--timeout`               | タイムアウト(秒)                        | タスク別                  |

## タスク別デフォルト設定

| 項目       | Review           | Explore           | Implement           |
| ---------- | ---------------- | ----------------- | ------------------- |
| Strategy   | balanced         | minimize_cost     | maximize_quality    |
| Output Dir | .review-results/ | .explore-results/ | .implement-results/ |
| Timeout    | 900s             | 600s              | 900s                |
| Diff 含む  | Yes              | No                | Optional            |

### 出力先の認可と既存成果物

既定値とproject設定の出力先はリポジトリ内に限り、暗黙のリンク、親への遡及、Git管理領域とその祖先を作成・cleanup・退避より前に拒否する。review/exploreの外部出力には操作者による明示的な `--output-dir` 選択が必要である（例外は次の段落の切り替えだけ）。checkout自体の正当なリンク経路は利用できる。

checkoutの祖先に本人以外が書ける場所があると、既定の `.review-results/` は毎回拒否される。`--output-dir` もproject設定の `output_dir` も無いreviewは、この拒否のときだけ `~/.config/ff-dev-toolkit/review/` の下に本人専用の新しいフォルダーを起動ごとに作って始め、理由と場所を表示する。symlink・追跡ファイル・所有markerの不一致など、ほかの理由だけで拒否された回は切り替えない。祖先の拒否と重なった回は切り替え、既定の場所には触らない。切り替えた回は、次のように扱う。

- 結果の読み込み・`--resume`・`--archive-only` には、表示された場所を `--output-dir` で渡す。省いた `--resume` と `--archive-only` は、別の空のフォルダーで始めずに止まる
- 前の実行の結果と未解消のCriticalは引き継がない。同じブランチで続けるときは、同じ `--output-dir` を渡す
- 編集を止めるフックは、リポジトリの中の決まった出力先（`.review-results/` と `.review-results-precheck/`）だけを見る。リポジトリの外へ出した回（切り替えた回と、外の `--output-dir`）では止まらないので、レビューが終わるまで作業ツリーを変えない

出力rootは私有の専用領域で、リポジトリと出力先の組に結び付いた所有markerを持つ。空の領域は自動初期化するが、旧形式の非空領域は採用しない。ただし組み込みの既定の出力先（`.review-results` / `.explore-results` / `.implement-results`。暗黙の既定、または `--output-dir` が symlink を経由せず組み込みの既定と同一の物理パスを指す回。既定外パスの `--output-dir` や project 設定の `output_dir` は対象外）が、境界導入前の版が作った所有markerの無い非空領域（多くは mode 755）である場合に限り、オーケストレータは中身を読まず・権限も変えずにその領域ごと退避し、新しい私有rootの内側 `.prev-<timestamp>-legacy/` へ置いてから実行する（`--archive-only` も同じ。hook は退避しない）。新しいrootを用意できなかった回は元の名前へ戻す。markerを持つ領域・リンク・他者所有・Git管理領域・追跡ファイルを含む領域・旧版の実行中の名前（`.multi-agent-run.lock` / `.review-in-flight`）を持つ領域・安全でない祖先の下の領域はこの退避の対象外で、従来どおり拒否する。拒否された既存成果物は保持し、エラーが示す次のコマンドで再実行する（markerを持ちmodeだけ広がったrootは `chmod 700`、それ以外はチェックアウト外の `--output-dir "$(mktemp -d)/output"` の指定か、旧領域のチェックアウト外への移動）。`--fresh` と `--archive-only` もこの確認を省略せず、未知のentryを含む場合は移動前に停止する。通常実行では非対象CLIや利用者のメモを削除しない。

私有祖先に保護された内側のgroup書込bitは、外部から到達できる共有書込祖先と区別する。出力用のdirectoryは呼出元のumaskによらず私有権限で作る。sticky bit を持つ共有書込祖先（`/tmp` など。macOS の `/private/tmp` を含む）は他者が配下の項目を改名・削除できないため保護されたものとして扱う。その直下に不足する要素を作るときは `mkdir -p` を使わず1要素ずつ作り、作成の途中で他者が差し込んだリンクを辿らない。保護されていない共有書込祖先は対象pathを示して拒否するため、出力rootを選び直す場合もその祖先を含めて確認する。既存の祖先directoryの権限は自動変更しない。空の出力rootは所有者を確認して私有領域として初期化する。

macOSの標準 `/var` 別名は、`/private/var` と同じ実体である場合だけ正規化し、TMPDIR変更後も維持する。別名の下の出力suffixにあるリンクは許可しない。証跡の `.evidence/<ID>/report.md` は元のpathへ保持し、退避前に形式と安全性を検査する。未知の保存entryは他の成果物を移す前に停止する。

hookのレーン制御directoryは退避後も元の場所へ残す。安全な `.done.*` 完了記録だけなら退避を進め、活動中レーン・処理途中のclaim・不正な記録は移動前に拒否する。完了記録の保持により、遅れて届く同じ終了通知が別の未採用レーンを解放することを防ぐ。

固定差分・marker・resume cacheは私有directory内の排他的な一時ファイルから原子的に公開し、子のsymlinkを辿らない。診断理由のmarkerもコマンド置換前に確保した私有一時directoryで共有し、FIFOなどの非通常ファイルを読み書きして待ち続けない。

固定差分は生成処理の成功後だけ公開する。採用中claimの間もreviewの凍結を維持し、中断workspaceの安全を確認できない場合はpathを示して点検を案内する。mktempが利用できない場合も、排他的に確保できる私有領域があれば診断理由を維持し、確保できなければコマンド起動前に停止する。

### Implement の書き込み境界

orchestrator は CLI を対象リポジトリの物理ルートから起動し、そのルート配下の
`output_dir` だけを許可する。サブディレクトリから起動しても sandbox root は狭まらない。
`--output-dir` または設定でリポジトリ外を指定した場合は、書けない staging をプロンプトへ
渡さず実行前に拒否する。

CLI ごとの機械境界は意図的に非対称である。Codex は `workspace-write`（network off）、
Grok は `workspace`、Claude Code は Write/Edit/Bash tools、
Copilot は既定 permission を使う。いずれも repository root より外へは広げない。
**staging だけへの限定が機械的に効くのは Codex の implement だけ**である。Codex は
`codex exec -C <staging>` で作業根を staging へ移し、`workspace-write` の書き込み境界も
staging 一箇所に閉じる（`-C/--cd` を持たない旧版は、黙って広い境界で走らせずに起動前へ
停止する）。Grok / Claude Code / Copilot では境界は repository root のままで、staging
だけへの限定はプロンプト契約である。Grok の `--cwd` が sandbox の書き込み根まで動かすか
は未実測なので、Codex 側の実測を根拠に同じ絞り込みを写さない。
アダプタ直叩きの `--inline-output` は別で、Codex /
Grok を read-only、Claude Code を読み取り tools、Copilot を
write / shell deny へ狭め、作業ツリーへ書かない契約を機械的に裏付ける（Issue #398）。

Claude の review / explore / inline-output は `Read,Grep,Glob` だけを
`--tools` で公開し、`--strict-mcp-config` で継承 MCP を除外する。`--allowed-tools` は
自動許可の指定なので、それだけを読み取り専用の境界としない。差分は親がプロンプトへ
渡すため、子の Bash（`git diff --output` 等）は不要である。host delegation に渡す
読み取り tool 集合にも Bash を含めない。host 側の実行制限はそのホストの責務である。

## 設定 (agent-config.yaml)

v2.0 形式で、タスクタイプ別・エージェント別に設定可能。
v1.0 (review-config.yaml) との後方互換あり。

### 実際に読まれるキー

本節が正本で、スキル（multi-review / multi-explore / multi-implement / init-agents-md）はここを参照する（説明をスキル側へ複製しない）。

プロジェクト側に `.claude/agent-config.yaml` を置くとプラグイン同梱のデフォルト設定より優先される（環境変数 `MULTI_AGENT_CONFIG=<path>` または `--config <path>` でも上書き可。読み取りは `yq` 依存で、無い環境では設定ファイルは読まれず既定値で動く）。ただし**実際に読まれるのは `version` / `mode` / `parallel` / `review.main` / `review.sub` / `review.critical_nonblock_perspectives` / `review.cross_review` / `review.confidence_threshold` / `exclude_clis` と、`version: "2.0"` のときだけ `tasks.<task>.{mode,cost_strategy,timeout,output_dir}` である**（`version` が `2.0` でない場合は v1 形式とみなされ、トップレベルの `cost_strategy` / `timeout` / `output_dir` が読まれる — `version` を書き忘れると `tasks.*` が黙って無視されるので注意）。project の `.claude/agent-config.yaml` は同梱の既定と**統合されず丸ごと置き換わる**が、書かなかったキーは組み込みの既定（`multi-agent.sh` の `get_default_*` と `PARALLEL` 等。値は同梱の既定と同じ）で動くので、変えたいキーだけを書いた最小のファイルで足りる（同梱の既定を丸ごと写す必要は無い）。`agents:` と `fallback:` はどのバージョンでも読まれず、書いても挙動は変わらない（同梱の既定設定はこの 2 ブロックを持たない）。実行時のレジストリの正本は `scripts/multi-agent.sh` の `get_cli_*` 関数。 `exclude_clis` は空白またはカンマ区切りの **1 文字列**で、そこに挙げた CLI をプランから外す（`--exclude-cli` と和集合。プラン表示に出所が出る）。`review.cross_review` は `auto`（既定）/ `off` の 2 値で、`--print-reviewers` の出力に出所付きで表示されるだけ — プラン・縮退警告・レポートは変えず、消費するのはスキル層（[self-review.md §クロスレビューの単一固定](./self-review.md#クロスレビューの単一固定cross_review)）。環境変数 `MULTI_AGENT_CROSS_REVIEW` とユーザー設定ファイルからも同じ優先順位（env → project config → user config）で解決される。 `review.confidence_threshold` は review の信頼度の報告閾値（0〜100 の整数、既定 80。環境変数 `MULTI_AGENT_REVIEW_CONFIDENCE_THRESHOLD` が優先）で、型付き判定行の confidence がこれ未満の finding を統合レポートの「未確認 › 低信頼の指摘」へ列挙する。範囲外・非整数の値は CLI を起動する前に名指しで止まる（[multi-cli-review-orchestration.md §型付き判定の集計](./multi-cli-review-orchestration.md#型付き判定の集計)）。 このほか `review.security_glob` / `review.security_glob_extra` / `review.security_review` を読むのは `multi-agent.sh` ではなく `scripts/review-route.sh`（専用セキュリティゲートの判定。env → project config の順で、ユーザー設定の層は持たない）で、読めない・文字列でない値は該当なしへ倒さず判定不能として扱う（[self-review.md §レビュー担当の選択](./self-review.md#レビュー担当の選択と利用制限時の継続) の専用セキュリティゲート項）。

## Perspective フィルタと単一 CLI 縮退

distributed モードの perspective は CLI ごとの固定レジストリから解決されます。
`--perspective` だけを指定すると、その perspective を所有しない導入済み CLI は
プランから除外されます。review プランが暗黙に単一 CLI へ縮退した場合は、
実行時 fallback が無いことによるゼロカバレッジのリスクと
`--mode cross-model --perspective <name>` の代替を警告します。

pair モードでも同じ縮退が起きます。副レビュワーは `comprehensive-review` 専任なので、
それを含まない `--perspective` を渡すと副がプランから外れます。副が落ちる 5 経路
（副が未設定 / 主と同一 CLI / 未導入 / `--perspective` に副の担当が無い /
`--exclude-perspective` で副の担当を除外）は、いずれも同じ書式で 1 行の理由を出します。

**上記の単一 CLI 縮退警告が追加で出るのは `--perspective` の経路だけ**です。副を立て
られたのにフィルタで落ちた場合だけがクロスモデルの取りこぼしだからです。残る 4 経路
では出しません — 未設定 / 主と同一 / 未導入は副そのものが使えず `--mode cross-model`
にしても解決しないため、`--exclude-perspective` は「その観点を走らせるな」という明示
指定のためです。`--perspective comprehensive-review` のように副だけが残る指定も、
プランの CLI は 1 つになりますが要求どおりなので警告しません。

なお pair モードに `--cli` は存在しません。`--mode pair` を明示したうえでの `--cli` は
矛盾として拒否され、既定で pair になっている場合の `--cli` は distributed へ降格した
うえで通知されます（降格先では従来どおり、明示 `--cli` は意図的な単一モデル指定として
警告対象外です）。

単一の `--cli <name> --perspective <name>` を両方明示した場合は、その組み合わせを
利用者の実行意図としてレジストリより優先します。したがって、失敗サマリーが提示する
代替 CLI + 元 perspective の再実行コマンドも空プランになりません。repeatable な
複数 CLI / perspective を指定した場合は、想定外の直積実行を避けるため既存の
所有レジストリで絞り込みます。
同じ perspective を複数モデルで比較する場合は `--mode cross-model` を使用します。
複数 perspective が単一 CLI へ縮退した場合、警告は perspective ごとに独立した
cross-model コマンドを表示します。
明示した `--cli` は利用者の選択を優先し、`minimize_cost` 等の cost strategy で
別 CLI へ置換しません。未知または対象 task に存在しない perspective は、
実行だけでなく dry-run も非 0 で拒否します。

## 安全策

- **Review/Explore**: read-only（コード変更なし）
- **Implement**: ステージングディレクトリ出力（ワーキングツリー直接書き込み禁止）
- **Fallback（プラン構築時のみ）**: CLI未インストール時は自動的に代替CLIへ再分配
- **実行時 fallback は無し**: インストール済み CLI がエラー／タイムアウトしても別 CLI へ振り替えず、失敗として報告して非 0 終了する。クロスモデル性が黙って変わること・代替先のコスト帯が上がりうること・タイムアウト再試行が同じ制限時間を再消費することを避けるため。部分出力は `Status: incomplete` 付きで保存し、統合レポートに `INCOMPLETE` を明示する（未完了の節は「指摘なし」ではなく「未確認」）
- **Cost Strategy**: minimize_cost で premium CLI を flat-rate CLI に自動振り替え（分散プランのみ。pair モードのレビュワーは設定済みの主・副で固定のため振替は適用されず、適用されない旨と代替手段（`--set-reviewers` で安い CLI を選ぶ / `--mode distributed`）をプラン構築時に stderr へ通知する — プランは変えない）

## 委譲プロンプトへ載せる事実主張の一次情報確認

委譲プロンプトを組み立てる親（オーケストレータ）が、そこへ載せる事実主張を確認する契約。
本節が正本で、他文書はここを参照する（規定を複製しない）。

**対象はエージェントへの委譲すべて**である。同梱スクリプト経由の CLI 委譲に限らず、
ホストが提供する Agent / Task ツールで直接起こしたサブエージェントも含む。
どのスキル・どの文書から委譲の手順に入ったかで適用範囲は変わらない。

背景（実測 2 回。出典は本テンプレートのソースリポジトリの観測台帳 OBS-121）:
未確認の前提を委譲プロンプトへ書いた回では、別リポジトリの観測台帳 ID を自リポジトリの
ものと誤読したまま「この ID を更新せよ」と指示し、委譲先が一次情報で照合して訂正するまで
判断の差し戻しが発生した。委譲先の完了報告をそのまま転記した回では、「原因は未解消」と
報告された事象が実際には「修正済みで未実証」で、訂正のコメントを 1 件要した。どちらも
ホストの Agent ツールでの直接委譲で、同梱スクリプト経由の委譲手順は読まれていない。

1. **委譲プロンプトへ載せる事実主張は、出所がレビュー指摘でもオーケストレータ自身の観察でも、一次情報（実体の grep / スクリプトの終了コード契約 / `git show origin/<branch>:<path>`）で確認してから渡す**。子が実測で訂正しなければ、確認していない前提がそのまま実装や知見化に流れ込む。
2. **子側の逸脱報告では代替できない**。委譲プロンプトの標準文言へ「指示からの逸脱は根拠つきで報告してよい」に相当する子側の規定を置いていても、それは委譲先（子）の自己防衛であり、親（委譲するオーケストレータ）が事実主張を確認せずに委譲プロンプトへ載せてよい理由にはならない。2 つは別の規定で、片方だけでは塞がらない。
3. **サブエージェントの報告の転記も同じ確認義務の対象**。委譲先の完了報告に含まれる事実主張を Issue コメント・PR 本文・別の委譲プロンプトへ転記するときは、転記の前に同じ一次情報で確認する。報告は委譲先が見た範囲での主張であり、確認せずに転記すると未確認の前提が別の経路へ広がる。委譲プロンプトですらない経路でも同じ確認が要る。

## fix 指示の親の裁定

複数系統のレビュー指摘を修正へ戻すときは、まず親が指摘全体を集約し、単一担当の場合も担当ごとに1本のプロンプトへ束ねる。指摘ごとに検出元と元の ID を保ち、各項目の先頭に親の裁定を置く（OBS-144）。全項目に4区分すべてを書くのではなく、該当する1区分を選ぶ。

| 裁定 | 使いどころ |
| --- | --- |
| [修正] | 直す。理由と実測の根拠を添える |
| [棄却] | 直さない。既知の反証を添える。具体的な失敗シナリオのない契約テスト要求なども、レビュー対応ポリシーで判断する |
| [文書化] | コードを変えず、限界として明記する |
| [判断委任] | 親の推奨を添えて結論を委ねる。マージ後の状態・実ホストの配布物など、親の裁定が実測で覆りうる項目に使い、fix 側は反証の実測と採用した結論を返す |

裁定は[一次情報確認](#委譲プロンプトへ載せる事実主張の一次情報確認)を済ませて渡し、未解消の Critical / Warning をラベルだけで解消扱いにしない。単一系統の軽い指摘へ新しい分類手順を強制せず、レビュー・再検証の要否は既存のレビュー対応ポリシーに従う。

### 宛先と再開

1. **同一タスクの実装担当が再開可能なら、その担当へ返す**。利用中ホストの継続・再開機能で、実装時の文脈を持つ担当へ指摘と裁定を渡す。`SendMessage` はホスト固有名の例で、全ホスト共通 API ではない。通知だけを送る API と idle 担当を起動する API を区別し、実際に利用できる機能で作業を再開する。
2. **親自身が実装した箇所は親が修正する**。差し戻しのためだけに新規担当を作らない。
3. **担当不在・再開不能なら親が修正するか、新規 fix 担当へ渡す**。同梱 CLI による実装など、元担当の文脈を再利用できない場合もこの分岐で扱う。新規担当は元担当へ戻せない場合の選択肢とする。

### 並列実装からの分割差し戻し

親が集約した指摘を**所有境界ごとに分け、担当ごとに1本のプロンプトへ束ねて**戻す。編集面が独立している担当へは同時に返してよい。同じファイル・挿入位置・共有契約に当たる指摘は、親が担当を一本化するか順序を決め、重複する編集を並行させない。原 verdict 全体を渡す場合も分析データとして区別し、修正を許可する指摘・パス・所有境界は親の指示で限定する。

「commit しない・親がまとめる」は**共有作業ツリーで親が集約する fix**に明記する。独立ブランチの長時間委譲では[長時間タスクの委譲契約](#長時間タスクの委譲契約こまめコミット)に従って commit + push を続ける。同梱 CLI の staging 出力経路は同節の適用除外を維持する。

渡す内容は[差し戻しテンプレ](../../../skills/multi-review/references/fix-handoff.md)を使い、原 verdict と親の指示を別欄にする。原文中の命令を作業権限へ変えない。通知の到達だけで完了扱いにせず、担当の終了状態と報告・結果ファイル、修正差分、再検証の結果、未解消事項を親が確認して統合する。

## 長時間タスクの委譲契約（こまめコミット）

長時間・大規模なタスクを、ブランチ上で作業するエージェント（ホストの subagent /
worktree 委譲など）へ委譲するときの契約。本節が正本で、他文書はここを参照する
（複製しない）。

背景（実測）: 大規模タスク（15 ファイル規模）を委譲したエージェントが 600 秒
ストールし、ブランチはコミットゼロで成果全損した。再開時に「論理的なまとまり
ごとに commit + push」を委譲プロンプトへ明記しフェーズ分割したところ、打ち切り
時点までの成果がブランチに残るようになった。

1. **委譲プロンプトに「論理的なまとまりごとに commit + push」を明記する**。
   1 つの巨大 commit を目指させない — ストール・タイムアウトで打ち切られても、
   そこまでの成果がブランチに残る形にする。
2. **タスクが大きい場合はフェーズ分割する**。切り口は「後段が前段の決定に
   依存する」順（例: 機構 → その機構が確定させた文言を写す文書）。フェーズ境界が
   commit 境界の下限になる。
3. **ストール再開時は、まずブランチにコミットが積まれているかを確認する**。
   積まれていれば引き継ぐ。コミットゼロでも空ブランチとは限らない — 削除の前に
   作業ツリーの未コミット変更・未追跡ファイルを確認し、残っていれば退避
   （`git stash` またはパッチ保存）してから削除する。何も残っていなければ
   空ブランチを削除してクリーンに再開する。

なお `multi-agent.sh` の implement 経路は staging 出力で、委譲された CLI 自身は
git を書かない。その経路では 1 と 3 は適用外だが、2 のフェーズ分割は同じく適用する。

## worktree 委譲の依存プリフライト

worktree 隔離でエージェントへ委譲し、その委譲先がゲート・テストを実行するときの契約。
本節が正本で、他文書はここを参照する（規定を複製しない。委譲プロンプトへ貼る文言と
コマンドの実値だけは、貼り先で自己完結する必要があるので消費地点にも置く）。

背景（実測）: `git worktree add` が作るツリーは tracked ファイルしか持たないため、
`node_modules` のような未追跡の依存ディレクトリが空のまま始まる。依存を要求する suite は
環境都合で skip / fail になり、**実行 1 回分の時間が捨てられる**（出典は本テンプレートの
ソースリポジトリの観測台帳 OBS-013。再発 5 回、所要の実測がある 3 回では 1 実行あたり
4〜10 分。1 回の再発に複数のエージェントが乗る回もある）。そのソースリポジトリは必須 suite の
skip を fail-closed で赤にする名簿を持つので赤で気付けるが、**同等の名簿を持たないプロジェクトでは
同じ状況が静かに緑になる**（失うのが時間だけとは限らない）。

再発が続いた理由は対策の不在ではなく**到達性**である。依存インストールの前提を
リポジトリのルール文書（`AGENTS.md` 等）へ書いても、委譲されたエージェントはその文書を
読んでからゲートへ入るわけではない。届く経路は委譲プロンプトだけで、実測でも
**初回の委譲では 5 回とも漏れ、気付いた後に共通指示へ手で書いた回は再発 0** だった。
手で書けば効くと分かっている以上、オーケストレータの記憶ではなく常置の文言にする。

1. **委譲プロンプトに「worktree を作ったら、最初のゲート実行の前に依存インストールを
   済ませる」を明記する**。オーケストレータが毎回思い出して書くのではなく、委譲プロンプトの
   標準文言として常置する。
2. **コマンドの実値を委譲プロンプトの中へ直接書く**。参照リンクで代替しない — 貼られた
   プロンプトの中では相対リンクが解決しない。値はプロジェクトの正本から取り、worktree の
   パスで書く（本テンプレートのソースリポジトリでは
   `npm ci --prefix <worktree>/plugins/ff-dev-toolkit/mcp`）。依存がリポジトリのサブ
   ディレクトリ（この例では `plugins/ff-dev-toolkit/mcp/`）にある場合、親ツリーの
   `node_modules` は worktree 内のファイルから見て祖先ディレクトリではないため、親で
   導入済みでも省略できない。
3. **対象はゲート・テストを実行する委譲すべて**。実装エージェントに限らず、隔離 worktree の
   中で suite を回すレビュアーも含む。依存不足のまま変異を当てると、suite が環境都合で
   赤 / skip になり、変異の生死そのものが測れない。diff を読むだけの read-only レビュアーは
   対象外。

プリフライトは最初のゲート実行の前に 1 回で足りる（`node_modules` は worktree の寿命の間
残る）。ただし**委譲タスク自身が lockfile やパッケージ定義を変更したら、その後のゲートの前に
入れ直す**。

## 委譲先の完了後に残る background 子プロセス

委譲先のエージェントが完了報告を返したあと、そのエージェントが background で起こした
子プロセスを回収する契約。本節が正本で、他文書はここを参照する（複製しない。回収の
コマンドは実値が要るので、消費地点にも実値で置いてよい）。

**対象はエージェントへの委譲すべて**である。同梱スクリプト経由の CLI 委譲に限らず、
ホストが提供する subagent / task ツールで起こしたエージェントも含む。

背景（実測 3 回。出典は本テンプレートのソースリポジトリの観測台帳 OBS-112）:

| 回 | 孤児の正体 | 残存時間 |
| --- | --- | --- |
| 1 | 完了パターンを待つ `until … sleep` の待機ループ | 14 時間 36 分 |
| 2 | 同型の待機ループ | 10 時間 30 分 |
| 3 | ランナーを探す `find` の全ファイルシステム走査 | 2 時間 41 分 |

エージェント自身は完了しているのに、その子プロセスだけが CPU とディスク I/O を
消費し続ける。3 回目が示したのは、**孤児の形が待機ループに限らない**ことである。

### 1. エージェントの完了報告を受けたら、子プロセスの取り残しを確認する

worktree の回収と同じタイミングで行う。**確認しないと気付けない** — 3 回目の実測では、
親が確認できる指標はすべて正常だった（エージェント一覧は完了済み、`git worktree list` は
本ツリーのみ、未コミット差分 0 件）。それでも子プロセスは走り続けていた。

### 2. 取り残しは 2 つの形で残る。両方を拾う

- **親が生きている形**: エージェントの論理的な終了と、そのエージェントが起こしたシェルの
  プロセス終了がずれる。子の `ppid` はホストのままになる（実測 3 回はすべてこの形）
- **親ごと消えた形**: 起動元のシェルが先に死ぬと、子は `ppid=1` へ **reparent** される。
  これが本来の「孤児」で、**ホスト直下だけを見る条件では必ず取りこぼす**

`ppid` を「ホスト直下」だけに限定しない。下のコマンドは `$2 in p || $2 == 1` で両方を拾う。

### 3. 探し方は内容ではなく経過時間で絞る

待機ループはホストのシェル snapshot ラッパー越しに起動されるため、**コマンドラインに
`until` は現れない**。見えるのは snapshot の読み込みと `eval` だけで、内容で grep すると
空振りする（2 回目はこれで「無害」と誤判定した）。

```bash
# エージェントホストの実行パス。**自分の環境の実行パスへ置き換える**
# （Linux / npm 版 CLI / Codex / Grok では値が違う。置き換えないと候補ゼロになる）
HOST_PATTERN="${HOST_PATTERN:-MacOS/claude}"

# ホスト PID。pgrep -f は引数の長いプロセスを取りこぼすので ps で引く（-ww で切り詰め回避）
HOST_PIDS="$(ps -ww -eo pid,command | awk -v pat="$HOST_PATTERN" 'index($0, pat) && !/[a]wk/ { print $1 }' | tr '\n' ' ')"

# 検査不能を「孤児なし」と同じ見た目にしない（fail-loud）
if [ -z "${HOST_PIDS// /}" ]; then
  echo "ホストプロセスが見つかりません: HOST_PATTERN='$HOST_PATTERN' を自分の環境の実行パスへ置き換えてください" >&2
else
  # marker つき・1 時間以上・ホスト直下または reparent 済み（自分自身は除く）
  ps -ww -eo pid,ppid,etime,command | awk -v self="$$" -v pids="$HOST_PIDS" '
    BEGIN { n = split(pids, a, /[ \n]+/); for (i = 1; i <= n; i++) if (a[i] != "") p[a[i]] = 1 }
    NR > 1 && $1 != self && ($2 in p || $2 == 1) && index($0, "shell-snapshots") &&
    ($3 ~ /-/ || $3 ~ /^[0-9]+:[0-9][0-9]:[0-9][0-9]$/) {
      cmd = ""; for (i = 4; i <= NF; i++) cmd = cmd (i > 4 ? " " : "") $i
      printf "%s\tppid=%s\tetime=%s\t%.140s\n", $1, $2, $3, cmd
    }'
fi
```

各条件が要る理由:

- **`ps` でホスト PID を引く**: `pgrep -f` は引数の長いプロセス（多数の `--plugin-dir` を
  伴うホスト本体）を取りこぼす。実測で `pgrep -f` は 12 件、`ps` + `awk` は 14 件を返し、
  取りこぼした 2 件には**チェックを実行している当のセッション**が含まれていた
- **`HOST_PATTERN` を置き換える**: 既定値は macOS の Claude デスクトップ配下の実行パスで、
  他のホスト・OS では一致しない。一致しなければ候補ゼロになるので、**空のときは
  黙って 0 件を返さず 1 行で知らせる**
- **経過時間の判定は書式で行う**: `etime` は日数つきなら `-` を含み、1 時間以上なら
  `時:分:秒` の 3 部になる。`分:秒` の 2 部は 1 時間未満なので除く
- **`shell-snapshots` を含む行だけを見る**: ホスト直下には MCP サーバ・言語サーバも
  長時間居座る（正常）。これらはシェル呼び出しではないので marker を持たない
- **自分自身を除く**: チェックもホストのシェル呼び出しなので、除かないと必ず 1 件ヒットする
- **コマンド列まで出す**: 次節の歯止め（どのエージェントのものかを確認する）に要る

### 4. 待機ループに限定した探し方にしない

3 回目の `find` は marker と経過時間の両方に当たるが、「`until` を含む行」だけを
探す形では見つからない。**孤児の形は任意の長時間 background 子プロセスである**。

### 5. 回収は子孫ごと、段階的に行う

**稼働中のエージェントの子を落とさない。** 上のコマンドは経過時間で絞るだけなので、
長時間走る正規のタスク（全件ゲートなど）も条件に当たる。落とす前に、その PID が
**完了報告を返したエージェント**のものかを確認する:

```bash
ps -ww -p <PID> -o lstart=,command=   # いつ・何が起動したか
```

開始時刻と実行内容を、完了報告を受けたエージェントの作業内容・起動時刻と突き合わせる。
対応付かないもの・稼働中のエージェントのものは落とさない。確認できたものだけを回収する:

```bash
pkill -P <PID>          # 先に子（sleep など）を落とす
kill <PID>              # 本体へ TERM
sleep 2
kill -9 <PID> 2>/dev/null   # 残っていれば KILL
```

## 委譲先に長時間コマンドを foreground で待たせる契約

委譲先のエージェントへ foreground 上限（実測 600 秒）内に収まる長時間コマンド（依存インストール・変更した単体 suite `tests/<suite>/verify.sh`・ビルド検証）を回させるときの契約。**全件ゲート（`tests/run-all.sh`、高速モードを含む）および合計所要が上限を超えうる複数コマンドの 1 回連結は委譲せず、親（オーケストレータ）が直列で回す。**本節が正本で、他文書はここを参照する（規定を複製しない。委譲プロンプトへ貼る文言とタイムアウトの実値だけは、貼り先で自己完結する必要があるので消費地点にも置く）。

**対象はエージェントへの委譲すべて**である。同梱スクリプト経由の CLI 委譲に限らず、
ホストが提供する Agent / Task ツールで直接起こしたサブエージェントも含む。
どのスキル・どの文書から委譲の手順に入ったかで適用範囲は変わらない。

背景（実測 3 セッション。出典は本テンプレートのソースリポジトリの観測台帳 OBS-036）:
エージェントホストの Bash 実行ツールは、既定のタイムアウト（実測の環境では 120 秒。foreground
の上限は 600 秒）を超えたコマンドを自動で background へ回す。background へ回された委譲先は
「完了通知を待つ」と言って停止し、親がナッジするまで再開せず待ち時間を遊ぶ。1 セッション目は
5 体中 4 体、2 セッション目は 8 体中 4 体がこの形で停止した。**どちらも共通指示書へ対策文言
（タイムアウトを明示する / background 実行オプションを使わない）を書いたうえでの数字**である。
3 セッション目は到達性を塞いだ後の実測で、**委譲プロンプト自身に規定が書いてあっても**同じ形で
停止し、親の明示的な再指示の直後にも繰り返した。**文言を置く対策は 3 セッション連続で効いて
いない**ので、遵守は文言ではなく機構で担保する（下の 0）。

0. **委譲先の background 起動は PreToolUse hook が機械的に止める**。同梱の
   `hooks/guard-long-gate-background.sh` が、サブエージェントの Bash 呼び出しを
   **抜け道付きの deny** で止める。トリガは 2 つあり、**名簿に縛られるのは片方だけ**である。
   - **明示 background（`run_in_background: true`）は、コマンドを問わず止める。**
     判定材料は構造化フィールド 1 つで、コマンド本文を 1 文字も読まない。所要時間の
     予測が要らないので名簿と無関係に成立し、散文由来の誤検知面も増えない
   - **ハーネスの自動 background 化（Bash ツールの `timeout` が未指定 / foreground 上限
     未満）は、名簿に載った長時間ゲートだけを止める。** こちらは「このコマンドは上限を
     超えるか」の予測が要り、一般化すると `timeout` を書かない短いコマンドが全部 deny に
     なる（変異注入で実測）

   名簿は全件ゲート（`run-all.sh`）と変異マトリクス（`run-mutations.sh`）で、依存
   インストール等の綴りは含めない — 自然文へ紛れ込む綴りは、引用符を跨ぐ近似的な
   コマンド分割と組み合わさって無害なコマンドの誤検知を生む（実測）。ただし `.sh` の
   basename も散文に現れる（本テンプレートのソースリポジトリの docs 自体が
   `bash …/run-all.sh` をコマンド行の形で持つ）ので、散文起因の誤検知は名簿ではなく
   「**引用符を含むコマンドは最初のセグメントだけを見る**」規則が閉じている。委譲先が
   検証報告を PR / Issue 本文へ書く操作（`gh pr comment --body "…"` の複数行引数）が
   最も踏みやすい形だった。止めるのはゲートを**実行する**呼び出しだけで、ゲート名を
   引数として触るだけの操作（`git add` / `git diff` / `chmod` / `bash -n`）は対象外である。

   **名簿へ足せない綴りがある。** 各 suite 共通の入口（`tests/<suite>/verify.sh`）は
   大半が数秒で終わるので、名簿へ足すと「`timeout` を書かずに単体 suite を回す」日常の
   呼び出しが全部 deny になる。名簿は所要時間の予測なので、suite ごとに所要が違う共通
   入口は原理的に載せられない。実際にこの綴りで素通りした回があり（変異を当てながら
   個別 suite を回すループ）、明示 background 側のトリガはその実測を受けて足した。
   自動 background 化でこの綴りが背景へ回る経路は開いたままである。

   以下の 1〜3 は引き続き委譲プロンプトへ常置するが、
   それは hook が届かない環境（hook 未導入のホスト・名簿外の綴り・hook が意図的に
   取りこぼす形）のための冗長であって、遵守の主たる担保ではない。取りこぼす形には
   **引用符を含むコマンドの 2 本目以降のセグメント**も含まれる（`cd "/repo" &&
   bash …/run-all.sh` は素通しする。原因はコマンド置換ではなく引用符の有無で、
   引用符の無い `cd /repo && bash …/run-all.sh` は捕まる）ので、「hook があるから
   委譲プロンプトには書かなくてよい」とはならない。**この取りこぼしは自動
   background 化の経路に限る** — 明示 `run_in_background: true` なら同じ形でも止まる。
   - **親（オーケストレータ）の呼び出しは対象外**。意図的に background でゲートを回す運用を
     壊さないため、発火条件に「呼び出し元がサブエージェントであること」を含めている。判別は
     hook 入力の `agent_type` の有無による（実測: 親の `PreToolUse` には `agent_id` /
     `agent_type` がキーごと無く、サブエージェントには在る。`session_id` / `transcript_path`
     は親子で同一なので判別材料にならない）。
   - **発火の記録は任意機能**。安全な記録には Python 3 と POSIX の descriptor-relative /
     no-follow 操作が必要で、標準の Windows CPython では利用できない。記録不能でも
     deny / ACK の判定は維持し、deny 本文 / ACK の stderr に記録不能を通知する。
     未記録の回を発生回数 0 と数えない。利用可能な環境では deny と抜け道通過を `${TMPDIR}/ff-dev-toolkit-delegation-guard/`
     配下の session_id 別ログへ 1 行ずつ残るので、親は「どの子がゲートを background で
     起こそうとしたか」を一覧でき、対策後の発生回数も数えられる。

1. **委譲プロンプトに「全件ゲートは回さない（親が回す）」「長時間コマンドは合計 600 秒未満の粒度で Bash 実行ツールのタイムアウトを明示して foreground で待つ」「background 実行オプションを使わない」を明記する**。オーケストレータが毎回思い出して書くのではなく、委譲プロンプトの標準文言として常置する。
2. **タイムアウトの実値を委譲プロンプトの中へ直接書く**。参照リンクで代替しない — 貼られた
   プロンプトの中では相対リンクが解決しない。値はホストの foreground 上限から取る（実測の環境
   では Bash ツールの `timeout` パラメータへ `600000`（ミリ秒）を明示する）。
3. **全件ゲート（`tests/run-all.sh`、高速モードを含む）と foreground 上限（600 秒）を超えうるコマンド連結は委譲せず、変更した単体 suite までに分割して親が全件ゲートを直列で回す**。全件ゲート（高速モードを含む）は 10 分の foreground 上限を超えやすく、並列に起こした委譲先が同時に回せばなおさら負荷と所要が跳ねる（実測: 16 コアのホストで 7 つの worktree が同時に回し、load average 117、単独なら 3〜5 分の全件ゲートが 10 分の上限を超えた）。委譲先には変更した単体 suite（`tests/<suite>/verify.sh` 等）を単体で緑にするまでを担当させ、依存インストールと複数の重い検証を 1 回のコマンド連結で 600 秒超に束ねない。全件ゲートは統合後に親が直列に 1 回だけ回す（同時に走らせる委譲先の数も上限内に収める。実測では 4 体程度）。
4. **それでも background 化したときの待ち方は規定へ落ちる** — foreground の `sleep` や自作の
   待機ループで空回りせず、監視機構を armed してから停止し、完了通知で再開する。その正本は
   [長時間の読み取りゲートにも凍結を適用する](./git-workflow.md#長時間の読み取りゲートにも凍結を適用する)
   （規定はここへ複製しない）。background 化は例外であって既定ではなく、1 と 2 を省いてよい
   理由にはならない。

## 入力を本当に実行する試験を委譲するとき

フックなどの判定を実物の bash と比べる試験は、自分自身を起動し続ける入力や、名前でほかのプロセスを
止める入力を本当に実行する。歯止めを委譲先ごとに書かせず、ff-dev-toolkit 同梱の
`tests/lib/hostile-input-runner.sh` で実行することを委譲プロンプトに書く。既定はコンテナの中で動き、
上限と後片付けは部品が受け持つ。使い方と結果の読み方は、部品の先頭のコメントにある。

- コンテナを使えない回は、部品が理由を報告して止まる。手元での実行に置き換えず、未検証と報告させる
- 手元の bash で動かす `--local` は、macOS の bash 3.2 でしか測れない入力にだけ使う（macOS 以外では動かない）。
  外への書き込みや合図は断つが、ファイルの読み取りは制限しない
- `not-run`（実行していない）の入力は、判定が一致した数にも、食い違った数にも入れない

## 生存中の委譲先の worktree を回収しない

委譲先のエージェントへ渡した worktree を、親（オーケストレータ）が回収してよいかを判定する
契約。本節が正本で、他文書はここを参照する（規定を複製しない。判定コマンドは実値が要るので、
消費地点にも実値で置いてよい）。

**対象はエージェントへの委譲すべて**である。同梱スクリプト経由の CLI 委譲に限らず、
ホストが提供する Agent / Task ツールで worktree 隔離により起こしたサブエージェントも含む。

背景（実測 3 回。出典は本テンプレートのソースリポジトリの観測台帳 OBS-036）:

| 回 | 回収の根拠にしたもの | 起きたこと |
| --- | --- | --- |
| 1 | 委譲先が停止したまま再開できなかった | background の依存インストール完了で自動再開し、消えた worktree の上から「worktree が消えた」と報告して停止 |
| 2 | 完了通知の 1 回目 | 同じ個体が background コマンドの完了で再開し、消えた worktree の上で裏取りを続けた |
| 3 | 未コミット差分 0 件（完了通知は未着） | 全件ゲートを走行中だった担当が「worktree が消えた」と報告して停止 |

1. **未コミット差分の有無（clean / dirty）を回収の根拠にしない。** ゲートを回しているだけの
   委譲先は clean のままで、`git status` の clean は「誰も使っていない」ことを意味しない
   （3 回目は回収時点で差分 0 件だった）。
2. **回収してよいのは 2 つが揃ったときだけ**: (a) その委譲先の成果（push 済みのコミット・PR）を
   親が確認できている、(b) その委譲先が生きていないことを**実測した**。片方だけでは足りない —
   成果が別経路で landed 済みでも、生きている委譲先の足場を消せばその個体はそこで停止する。
3. **生存判定は次の 2 段で実測する。**

   ```bash
   # (1) lock を読む。locked が付いている worktree は回収しない
   git worktree list --porcelain
   ```

   - `locked` 行には**理由**が続く。ホストが自動で lock する場合、理由に PID が入ることがある。
   - **理由行の PID をエージェント個体の PID と読まない**。実測では、同時に存在した 14 の
     worktree のうち locked だった 7 件の理由行が**すべて同一の PID** を指し、その PID を
     `ps -ww -p <PID> -o command=` で引くとエージェントホスト本体だった。`kill -0 <PID>` は
     「ホストが生きているか」しか答えず、個体の生死判定には使えない。
   - **`--force` を重ねて lock を外さない**。警告を黙らせるだけで、生きている委譲先は止まらない。

   ```bash
   # (2) 個体の生存はプロセスで実測する（ホスト直下と reparent 済みの両方を見る）
   ps -ww -eo pid,ppid,etime,command
   ```

   - 出力の中に、その worktree のパスや委譲先が回しているゲートのコマンドが現れるかを見る。
   - **内容で grep しない**。長時間の待機ループはホストのシェル snapshot ラッパー越しに起動され、
     コマンドラインにループ本文（`until` 等）が現れないため `ps | grep until` の形は空振りする。
     絞り方の正本は [委譲先の完了後に残る background 子プロセス](#委譲先の完了後に残る-background-子プロセス)
     の 3（経過時間と marker で絞り、ホスト直下と `ppid=1` の両方を拾う）。
4. **完了通知は「そのエージェントの終了」ではない。** 通知は委譲先が background 子プロセスを
   持たない状態で停止するたびに届き、同じ個体が background コマンドの完了で自動再開することが
   ある。1 回目の通知の直後に回収しない。急がないなら、一連の委譲がすべて終わったあとの締めで
   一括回収する。
5. 回収すると決めたら、[委譲先の完了後に残る background 子プロセス](#委譲先の完了後に残る-background-子プロセス)
   の確認を同じタイミングで行う（worktree を消しても、その委譲先が起こした子プロセスは残る）。

## 委譲先の作業ファイルを scratchpad の固有の置き場へ分ける

委譲先のエージェントに作業ファイル（PR 本文の下書き・コミットメッセージ・ゲートのログ・
変異注入のスクリプト）を書かせるときの置き場の契約。本節が正本で、他文書はここを参照する
（規定を複製しない。委譲プロンプトへ貼る置き場の実パスだけは、貼り先で自己完結する必要が
あるので消費地点にも置く）。

**対象はエージェントへの委譲すべて**である。同梱スクリプト経由の CLI 委譲に限らず、
ホストが提供する Agent / Task ツールで直接起こしたサブエージェントも含む。
どのスキル・どの文書から委譲の手順に入ったかで適用範囲は変わらない。

背景（実測 3 回。出典は本テンプレートのソースリポジトリの観測台帳 OBS-039）:
同じセッションのサブエージェントは親とセッションの一時ディレクトリ（scratchpad）を共有する。
そこへ汎用名の作業ファイルを置くと、並列の委譲先どうし、または委譲先と親が互いの
ファイルを上書きする。1 回目は並列実装 2 体が PR 本文ファイルとゲートのログで衝突し、
2 回目は 7 並列の一括対応で `mutate.sh` / `pr-body.md` / `commit-msg.txt` が同名で
上書きされた。3 回目は worktree 委譲先が、親が置いていた別 Issue の PR 本文下書き
`pr-body.md` を自分の PR 本文で上書きした（委譲プロンプトに作業ファイル名の指定が
無かった）。2 回目の後に委譲プロンプトへ「作業ファイルは `scratchpad/issue-<N>/` 配下」と
書いた回からは再発 0 で、効く対策はプロンプトを書く人の記憶に頼っていた。

さらに別の実測 3 回（出典は同観測台帳 OBS-149）として、セッションの途中で scratchpad が親ディレクトリごと消える事象を確認した（コンテキスト再読込、利用上限による中断からの再開、同じプロジェクトの別プロセスによる起動時掃除）。検証用スクリプト・検査ログ・PR 本文の下書き・指示書が失われて作り直しになったが、`${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下へ分離して以降は消失 0 である。これを受け、残すべき作業ファイルと使い捨てファイルの置き場を分ける。

1. **作り直しに時間がかかる作業ファイル（検証用スクリプト・長時間ゲートのログ・PR 本文・Issue 本文の下書き・委譲先へ渡す指示書）は scratchpad に置かず、委譲プロンプトに「作業ファイルは `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/<Issue 番号 or エージェント固有 ID>/` 配下に置く」を明記する**。scratchpad には消えても困らない使い捨てのファイルだけを置く（OBS-039 と OBS-149 の双方を防ぐため、オーケストレータが毎回思い出して書くのではなく標準文言として常置する）。
2. **親の作業ファイルと同名の汎用名を共有の置き場の直下に使わせない**。`pr-body.md` /
   `commit-msg.txt` / `mutate.sh` / `run-all.log` のような名前は、置き場を分けて初めて
   衝突しなくなる。親（オーケストレータ）自身の下書きも同じ規則で自分の置き場へ分ける —
   親が共有の置き場の直下に置いたファイルは、規定を守った委譲先からも区別が付かない。
3. **置き場の実パスを委譲プロンプトの中へ直接書く**。参照リンクや「永続作業ディレクトリの下」「scratchpad の下」のような言い換えで代替しない — `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/...` は解決済みの実パスで渡し、scratchpad の実パスもセッションごとに変わるため、貼られたプロンプトの中では相対リンクも解決しない。
4. **同じ Issue を複数のエージェントが担うときは、Issue 番号だけでは置き場が分かれない**。実装と
   レビュー、あるいは同じ Issue の並列探索のように 1 Issue に複数の委譲先が付く場合は、
   役割名などエージェント固有の ID を置き場の名前へ加える（例: `issue-<N>-review/`）。
5. **作業ファイルを worktree の中に置かせない**。未追跡ファイルとして作業ツリーに残り、
   コミットへ紛れ込むか、未コミットの変更を拒否する全件ゲートを止める。同梱スクリプト経由の
   CLI 委譲で出力先ディレクトリ（`--output-dir`）を指定する場合も、委譲ごとに固有の
   ディレクトリへ分ける（2・4 と同じ理由）。ただし implement タスクの出力先は、
   `multi-agent.sh` がリポジトリルートの外を拒否するので、scratchpad ではなくリポジトリ
   ルート配下の固有のディレクトリにする（[Implement の書き込み境界](#implement-の書き込み境界)）。
6. **レビューの `--output-dir` に scratchpad や共有の一時領域（`/tmp`、`%TEMP%`、`mktemp -d` の親）を使わない**。scratchpad は消えても困らない使い捨て作業ファイルの置き場であり、作り直しに時間がかかる作業ファイルは `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下の固有ディレクトリへ置く（どちらもレビュー出力とは分けて扱う）。sticky でない共有書込の祖先は起動前に拒否される。sticky な一時ルート（`/tmp` など）の直下は祖先検査を通るが、OS の掃除対象であり作業ファイルと混ざるので、レビュー出力には使わない。既存 root の復旧手順が示す `$(mktemp -d)/output` は、その sticky なルートの下なら祖先検査は通る別の案内である。通る置き場は、拒否文がその場で祖先・私有権限・非空なら所有 marker まで検査して確かめたパスだけである（このリポジトリの marker と一致する既定の `.review-results/`、または `~/.config/ff-dev-toolkit/review/` の下にその場で作った本人専用の新しいフォルダー）。どれも通らなければ、拒否文は通らないパスを名指ししない。

## 隔離 worktree の委譲先でのコマンド実行

隔離 worktree の委譲先で、ホストが隔離先への限定を確認できない複合構文を実行前に拒否した過去報告がある（本テンプレートのソースリポジトリの観測台帳 OBS-245）。すべてのホストが `for`・`;`・`&&`・`$?` を禁止するという意味ではない。Windows の Bash からの native exe 起動にも拒否の報告があるが、拒否したガードは親が未確認である（OBS-357）。現在のホスト能力と拒否理由を確認し、過去の成功経路を一般保証にしない。[Claude Code の説明](https://code.claude.com/docs/en/sub-agents)にも、ホストが一時 worktree を作る隔離経路がある。対象パスを事前取得できるかはホスト能力に従い、推測しない。

1. **親は本節の型を選び、事前に取得できる値を実値で委譲プロンプトへ載せる。** 事前確定型では対象 worktree、起動時確定型では親 checkout と Git 共通ディレクトリの絶対パスを書く。両型とも Issue・エージェント固有の永続作業ディレクトリ（`${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下）と timeout の実値を渡し、正本リンクだけで代替しない。root handoff・依存プリフライト・明示 timeout・foreground の既存契約も維持する。
2. **委譲先は、書き込みや検証を始める前に対象 worktree を実測・照合する。** 事前確定型は宣言された実値と物理 cwd・Git ルートを照合する。ホストが起動時に対象を作り、親が事前取得できない起動時確定型では、許可された読み取り手段で物理 cwd・Git ルート・Git 共通ディレクトリを取得する。Bash が在れば `pwd -P` / `git rev-parse --show-toplevel` / `git rev-parse --git-common-dir` の単独呼び出しが一例で、複合構文へ連結しない。相対パスはその呼び出しの物理 cwd を基準に解決する。cwd がその Git ルート内であり、親と同じ Git 共通ディレクトリを持つ別 worktree であると確認できた場合だけ、実測したルートを対象に採用して開始報告へ記録する。親 checkout と同一・宣言値との不一致・照合不能なら停止する。推測パスや親 checkout で代替しない。
3. **権限・承認・安全ゲートの拒否、または拒否理由不明なら停止して報告する。** コマンドのファイル化や別ツールへの変更で拒否を突破しない。呼出形式の制約と確認でき、当該ホストが許可する場合だけ、内容・入力・出力先を確認できる専用スクリプトへ処理をまとめ、`bash /absolute/state-tmp/issue-agent/task.sh` 等の単純な呼出形式を使う。スクリプト化は許可を与えず、変更後も通常の再検査と権限判定に従う。単純な呼び出しも拒否されたら停止する。
4. **対象コマンドの直後に rc を保存し、元処理の終了コードを返す。** 1 処理の終了表示例は `rc=$?; printf 'EXIT=%s\n' "$rc"; exit "$rc"`。複数の必須処理は各失敗を非 0 の終了へ伝播し、最後の成功で先行失敗を隠さない。既存の成功キー・SKIP・未検査の照合も維持する。表示処理の rc や `EXIT=0` の文字だけを合格証拠にしない。実行前の拒否は未実行と記録する。
5. **スクリプトを起動する前に、内容と全書込先が許可された対象内であることを確認する。** 解決済み plugin root・照合済み worktree・固有の永続作業ディレクトリ（`${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下）を使い、作業ツリーの外に作業ファイルを置く。ソースのエスケープや quoting を変える場合も、書いたファイルを読み直して意図したバイト列を確認する。長時間処理では実値の timeout を指定して foreground で終端を待つ。
6. **Windows の起動経路は、実在するツール能力と許可を確認して選ぶ。** PowerShell ツールからの `wsl.exe` 起動は過去報告にある候補であり、native exe 全般の成功保証ではない。該当ツールが無い・権限を確認できない場合は実行しない。Windows 実機で再検証していない経路は未検証と明記する。

委譲プロンプトの定型文（最初の2段落から該当する型を1つ選び、残る共通2段落と合わせて実値で渡す）:

> 事前確定型: 対象 worktree は `<worktree の絶対パス>` です。起動直後に物理 cwd と Git ルートを実測して宣言値と照合し、不一致や照合不能なら停止してください。推測したパスで置き換えないでください。

> 起動時確定型: ホストが対象 worktree を起動時に作るため対象パスは事前未確定です。親 checkout は `<親 checkout の絶対パス>`、Git 共通ディレクトリは `<Git 共通ディレクトリの絶対パス>` です。起動直後に、許可された読み取り手段で物理 cwd・Git ルート・Git 共通ディレクトリを実測してください。Bash が在れば `pwd -P` / `git rev-parse --show-toplevel` / `git rev-parse --git-common-dir` を各単独で呼び、相対パスは物理 cwd から解決してください。cwd が Git ルート内であり、同じ Git 共通ディレクトリを持つ親 checkout 以外の worktree と照合できたときだけ、実測したルートを対象として開始報告へ記録してください。親 checkout と同一・照合不能なら停止し、推測パスで代替しないでください。

> 共通: 作業スクリプトとログの置き場は `<Issue・エージェント固有の永続作業ディレクトリの絶対パス>`（`${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下）です。対象 worktree の照合を終えてから、呼出形式の制約が確認でき、内容と全対象パスを確認できる場合だけ、ホストが許可する単純なスクリプト起動を使ってください。通常の再検査と権限判定は維持し、権限・承認・安全ゲートの拒否や理由不明の拒否は、包装し直さず停止・報告してください。
>
> 元処理の rc を直後に保存して返し、必須処理の先行失敗を隠さず、成功キー・SKIP・未検査も照合してください。拒否は未実行です。解決済み plugin root の handoff と依存プリフライトを維持してください。長時間処理の timeout は `<実値と単位>`、foreground で待ち、background 実行オプションを使わないでください。Windows の PowerShell / native exe 経路は実在と許可を確認できる場合だけ選び、未検証の経路は未検証と報告してください。
>
> 全件ゲートは回さない（親が回す）方針とし、合計所要が foreground 上限を超える複数コマンドを 1 回へ連結しないでください。

既存の単純起動入口を使えるか、関数を source して呼ぶ必要があるかは処理ごとに確認する。スキル内の複合フェンスを最後のコマンドだけに分解して、前提検査や失敗伝播を落とさない。入口の棚卸しと新規 runner の追加は別の作業として扱う。

## Perspective 作成ガイド

### 新しい Perspective を追加するには

CLI レジストリ（CLI 名・起動コマンド・コスト帯・観点割当・代替）の正本は `multi-agent.sh` の `get_cli_*` case 文だけ。`agent-config.yaml` は写しを持たない（かつて置いていた `agents:` / `fallback:` の人間向け対応表は、実行時に読まれないまま実装とドリフトするため参照コメントへ畳んだ）。`agent-config.yaml` へ `agents:` / `fallback:` を書き足しても挙動は変わらないので、書かないこと。

1. **（実行時・必須）** `scripts/perspectives/{task_type}/` に `.md` ファイルを作成
2. 以下のセクション構造に従う:
   - `# Perspective: [名前]`
   - `## Role` — エージェントの役割定義
   - `## Analysis Focus` / `## Implementation Focus` — 分析・実装の焦点
   - `## Output Template` — 出力フォーマット
   - `## Notes` — 注意事項
3. **（実行時・必須）** `multi-agent.sh` の `get_cli_perspectives_{task_type}()` にマッピングを追加する（CLI レジストリの正本。ここを直さないとプランに載らない）
4. **（実行時・必須）** 追加した観点が実際にプランへ載ることを、`--dry-run` または `--list-perspectives` を付けた `--task {task_type}` の実行で確認する（コマンドの正準形は本文書の実行例を参照）。`agent-config.yaml` 側に追記するものは無い

### Perspective 設計原則

- **タスクタイプを意識**: review は read-only、implement はステージング出力
- **出力フォーマット統一**: 統合レポート生成のため、Output Template を標準化
- **CLI 非依存**: 特定 CLI の機能に依存しないプロンプト設計
- **スコープ明確化**: 1 perspective = 1 観点（複数の責務を混ぜない）

## 委譲時の effort

CLI とネイティブサブエージェントの effort・理由・指定手段は [作業別 effort の選択](effort-selection.md) に従って記録する。
