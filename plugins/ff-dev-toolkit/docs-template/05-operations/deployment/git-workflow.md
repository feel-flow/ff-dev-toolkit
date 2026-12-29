# AI駆動Git Workflow

> **ASDD 2.0**: `.asdd/config.json` がある場合は合意したworkflowとfeaturesを優先する。以下の標準チェーンは従来環境または採用済み機能に適用する。ACE・振り返り・複数AIレビューは無効なら実行・催促せず、Hook・CIも選択したものだけ使う。既存の組織ルールやブランチ保護は維持する。

> **Parent**: [DEPLOYMENT.md](../DEPLOYMENT.md)

## 概要

AI開発ツールに最適化されたGit Flowベースのワークフローです。Issue作成からマージ、ナレッジ体系化までをAIツールと協働で効率的に進めます。

**コアサイクル**: Issue → Branch → Implement → Test → PR → Self-Review → Review → Merge → Cleanup → Retrospective（原則から推論で導けない知見［A〜D の B / C］がある PR のみ ACE）

> **段の正本は [DEPLOYMENT.md](../DEPLOYMENT.md#主要ステップ) §主要ステップ である。** 本書は各ステップの**やり方**を書く場所で、段の一覧と、変更規模による tier（フル / 軽量 / 標準）の判定はそちらが持つ。上の矢印 1 行は**意図的に残した記憶用の要約**であり、段の一覧ではない（番号も件数も持たせない）。本書の「ステップN」は §主要ステップ の番号と同じものを指す。tier は `${CLAUDE_PLUGIN_ROOT}/scripts/workflow-tier.sh` が差分から導出する（自己申告ではない）。

> **運用原則**: 本ワークフローは [ワークフロー運用原則](./workflow-principles.md)（ノンストップフロー（フルオート）・スコープ外発見の YAGNI / インライン / Issue 化・曖昧仕様確認タイミング・定型判断の即決と熟慮の起動条件）に従って運用します。

## 日々の開発フロー（AIにタスクを渡す前）

Issue起点の作業に入る前、書籍第10章「日々の開発フロー」で推奨される**着手前の確認**と、タスクに応じた**参照文書**、**レビュー学習のルール化**を揃えます。ここに書かれた内容を満たしてから「ステップ1: Issue作成」以降（または既存Issueへの実装着手）に進みます。

### AIに渡す前の4確認ポイント

1〜3 は書籍が挙げる 3 点、4 は既存 Issue に着手するときに本ワークフローが足した確認である。

1. **仕様の粒度**  
   受け入れ基準が、検証可能な表現で具体的に書けているか。曖昧なままなら、Issue 本文・コメントで切り分け、必要に応じて [DOMAIN.md](../../02-design/DOMAIN.md) や [PROJECT.md](../../01-context/PROJECT.md) を更新する。

2. **設計の粒度**  
   採用アーキテクチャ・禁止事項・データの流れなど、実装者（人間・AI）と共有できる制約が [ARCHITECTURE.md](../../02-design/ARCHITECTURE.md) / [MASTER.md](../../MASTER.md) レベルで示されているか。分岐点が複数あれば **ADR（設計判断）が必要**かを判定し、必要なら [DECISIONS.md](../../06-reference/DECISIONS.md) へ記録してから手を付ける。新規 ADR の番号は目視 grep で決めず、同ファイルの §新規 ADR の採番に従う（参照リンクが見出しと混ざるため。採番検証スクリプトの出力、無ければ見出し行限定・数値順の最大値 +1 を根拠にする）。

3. **テストの粒度**  
   テストは仕様の「証明」ではなく、受け入れ基準の「確認手段」に留まっているか。テストだけを読むと仕様が補完されてしまっていないか、仕様文書（Issue・DOMAIN 等）と [TESTING.md](../../04-quality/TESTING.md) の役割が混線していないかを見直す。

4. **前提の鮮度**  
   起票から時間が経った Issue（目安: 起票後に関連する PR がマージされている）では、本文が名指しする経路・ファイル・部品・外部の決定を今の実装と照らし、前提が古くなっていないかを確かめる。食い違えば、作り始める前に利用者へ扱い（閉じる・範囲を変える・AC を直す）を確かめる。食い違いが無いことも、着手時のコメントか PR に 1 行残す。分岐後の読み直し（[調査は分岐後に行う](#調査は分岐後に行う)）は編集の根拠を最新化する手順で、この確認はその前に Issue 自体の要否と範囲を見る。

### タスク種別×参照文書

コア7文書を前提に、タスクの種類ごとに「最初に開く文書」の優先度を揃えます。パスはテンプレート内の本リポジトリ相対表記（プロジェクト展開時は自プロジェクトの `docs/` 配下に置き換え）です。

| タスク種別       | 必須参照                                                                                                                                                                          | 推奨参照                                                                                      | 通常不要                                                                              |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| 新機能           | [MASTER.md](../../MASTER.md), [ARCHITECTURE.md](../../02-design/ARCHITECTURE.md), [DOMAIN.md](../../02-design/DOMAIN.md)                                                          | [PATTERNS.md](../../03-implementation/PATTERNS.md), [TESTING.md](../../04-quality/TESTING.md) | [DEPLOYMENT.md](../DEPLOYMENT.md)                                                     |
| バグ修正         | 該当 **バグチケット**（[GitHub Issue](https://docs.github.com/ja/issues) や Jira 等。Issue 相当でよい。再現手順・期待値必須）, [PATTERNS.md](../../03-implementation/PATTERNS.md) | [TESTING.md](../../04-quality/TESTING.md)                                                     | [DOMAIN.md](../../02-design/DOMAIN.md) 全体（修正箇所に紐づく節のみを読む方が効率的） |
| リファクタリング | [ARCHITECTURE.md](../../02-design/ARCHITECTURE.md), [PATTERNS.md](../../03-implementation/PATTERNS.md)                                                                            | [TESTING.md](../../04-quality/TESTING.md)                                                     | [DOMAIN.md](../../02-design/DOMAIN.md)（挙動を変えない作業の場合）                    |
| インフラ         | [MASTER.md](../../MASTER.md), [DEPLOYMENT.md](../DEPLOYMENT.md)                                                                                                                   | [ARCHITECTURE.md](../../02-design/ARCHITECTURE.md)                                            | [DOMAIN.md](../../02-design/DOMAIN.md)（業務ルール非関連の範囲）                      |
| ドキュメント     | [MASTER.md](../../MASTER.md)（構造・表記のSSOT）                                                                                                                                  | 今回更新する対象文書のみ                                                                      | 他のコア7文書の全文精読（今回の編集範囲外なら不要）                                   |

> **表の読み方**: 「必須」は実装前に目を通すこと。「通常不要」は、タスクがその領域に手を入れない限り、最初から全文を読まなくてよいという意味合いです。ドキュメント作業では「必須」に [MASTER.md](../../MASTER.md) を入れているため、**更新しないコア7文書を上から下まで読む**ことは原則不要（必要な章だけ差分でよい）です。

### レビュー指摘から PATTERNS.md へのルール化

同じ指摘・同テーマの学びが繰り返されたとき、段階的に文書化の深さを上げます。閾値は目安（チームで [PATTERNS.md](../../03-implementation/PATTERNS.md) の方針に合わせて調整可）。

1. **1回目**  
   レビュー指摘内容と対応方針を、該当 **Issue / PR コメント**にメモとして残す（次の実装者が検索できる形で）。

2. **2回目**  
   同種の学びが再発したら、[LESSONS_LEARNED.md](../../08-knowledge/LESSONS_LEARNED.md) に**再現条件・正しい扱い・例**を追記する（ナラティブな教訓として保持）。

3. **3回目**  
   同じ系統の指摘が3回目に到達したら、再発防止の**ルール**として [PATTERNS.md](../../03-implementation/PATTERNS.md) に追記する。ここまで来たら **Lint ルール、テンプレート、チェックリストへの組み込み**（＝可能な限りの自動化）を検討するタイミングとする。

## ブランチ戦略

### ブランチ構造（Git Flow準拠）

```
main/master    ← 本番リリース用（常時デプロイ可能な状態）
  ↑
develop       ← 開発統合ブランチ（次期リリース候補）
  ↑
feature/*     ← 機能開発ブランチ（Issueベース）
hotfix/*      ← 緊急修正ブランチ（mainから分岐）
release/*     ← リリース準備ブランチ（developから分岐）
```

### ブランチ命名規則

- `feature/#{issue-number}-{short-description}` 例: `feature/#123-user-auth`
- `hotfix/#{issue-number}-{short-description}` 例: `hotfix/#456-security-patch`
- `release/{version}` 例: `release/1.2.0`

`#` は省かない。hook はブランチ名から Issue 番号を読み、経過時間などの実測をその Issue へ紐づける。`#` の無い形は読まない（`404-page` のような slug の番号を Issue と記録しないため）ので、実測がどの Issue にも残らない。ホストが自動で付ける `codex/123-x`・`claude/issue-123-x`・`grok/123-x` は例外として読む。規則の正本は `${CLAUDE_PLUGIN_ROOT}/scripts/lib/branch-issue.sh`。

ff-dev-toolkit の hook が有効なホストでは、`PreToolUse` の `hooks/guard-branch-name.sh` が規約外のブランチ作成・改名（`git switch -c|-C|--create|--force-create|--orphan`・`git checkout -b|-B|--orphan`・`git worktree add -b|-B`・`git branch -m|-M|--move|-c|-C|--copy`）および規約外ブランチからの `git push` を実行前に止め、正しい形式と改名時の注意（最初の push 前なら `git branch -m` で改名可能、PR 作成後は改名すると PR が自動で閉じるため新しいブランチで出し直す）を案内する。リポジトリ固有の許可・禁止パターン（例: `feature|fix|chore|docs|test` のみ許可・`release/*` 不許可）を定める場合は、既定ブランチに `.github/ff-branch-name.json`（`version: 1`、`allow_patterns` / `deny_patterns` / `include_default_exemptions` / `protected_branches` / `hint` / `doc`）を置く。1 回限りの例外通過は区間先頭の `FF_BRANCH_NAME_ACK=1`（プロセス環境は無効）、ガード全体の無効化は `FF_DEV_TOOLKIT_SKIP=branch-name`。

## ワークフローステップ

### ステップ1: Issue作成

**原則**: 全ての作業は必ずIssueから開始する

**着手の指定単位は `bundle`**（下「bundle（子を全件 1 PR で束ねる着手単位）」）。指定された Issue のラベルが `bundle` なら sub-issues を全件 `gh issue view <子> --comments` で読み、**1 ブランチ・1 PR** で対応し、PR 本文に `Closes #子… Closes #bundle` を列挙する（コミット subject は `fix(#bundle):` 形 — 子番号を closing keyword の直後に置かない）。`epic`（カテゴリの入れ物）を指定されたら配下の bundle を提示して止める。子を単独で着手しない（bundle 本文が「子ごとに PR 可」と明記している場合のみ例外）。

起票は **body-file + 単純コマンド分割**で行う（`/create-issue` スキルと同じ契約。Issue #715 / #1079）。1 つの複合 bash ブロック（配列でラベル引数を組み立て、照会と起票を同じフェンスで分岐させる形）は使わない — worktree 隔離セッションの複合コマンド拒否ガードに当たり、起票そのものが止まる。

raw `gh issue create` を直接使う前に、`.github/ISSUE_TEMPLATE/<種別>.md` があれば `cat` して節見出しを本文の骨子へ写す（`/create-issue` はこの確認を起票手順 `references/filing.md` の pre-flight として自動化している）。タイトルと本文の書き方（タイトルには結果か効果を書き、台帳の番号は本文へ回す。本文の冒頭に背景と目的と期待効果を置く）は、raw で起票するときも `/create-issue` の `references/writing.md` に従う。

**1. 本文を一時ファイルへ書く。** Write ツール（無ければエディタ）で作業ツリー**外**の永続作業ディレクトリ（`${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/<Issue 番号 or 識別子>/`。消えても困らない使い捨ての小片だけならセッションの scratchpad も可）へ本文を書く。ファイル名は Issue ごとに一意にする（`mktemp` か Issue の slug を含める — 共有一時領域の汎用名は並列セッションが相互上書きし、別 Issue の本文で起票する）。Bash の `mktemp` で作ったパスを Write ツールへ渡すときは、[一時ファイルの置き場所](./markdown-patch-discipline.md#一時ファイルの置き場所)のとおり `cygpath -m`（Windows の Git Bash だけに在る）で変換した値を Write ツールと `gh` の両方へ渡す — `/tmp/…` のまま渡すと Write ツールは別の場所へ書き、`gh` は `mktemp` が作った空のファイルを送る。heredoc でシェル変数へ組み立てない。空のファイルを渡さない（空の本文は「作成済みだが中身の無い」Issue を黙って生む）。

```markdown
## 概要
[実装内容の説明]

## 受入基準
- [ ] [基準1]
- [ ] [基準2]
```

**2. ラベルの実在確認（単独コマンド）。** 存在しないラベル名を `--label` に直書きすると `gh issue create` 自体が失敗するため、付与候補は実在するものだけに絞る（verify-then-skip）。

```bash
# 対象リポジトリは起票対象から確定する（GH_REPO や cwd の暗黙値に任せない）。
# --limit 200 は必須（既定 30 件では作成順で 31 個目以降のラベルが「不在」に見える）。
expected_repo="OWNER/REPO"
gh label list --repo "$expected_repo" --limit 200 --json name --jq '.[].name'
```

出力の行と候補名（種別 `enhancement` / `bug` 等、優先度 `priority:high` 等）を**行単位の完全一致**で照合し、一致したものだけを付与する（部分一致・前方一致で判定しない）。終了コードが非 0・出力が空・出力が 200 行に達している、のいずれかなら**「照会失敗」**として候補を全件省略し、ラベル無しで起票を続ける（起票自体は止めない）。

**3. 起票（単独コマンド）。** bash フェンスは呼び出しごとに別のシェルで走るので、`expected_repo` は使うフェンスごとに宣言し直す（前のフェンスの値は残っていない）。

```bash
expected_repo="OWNER/REPO"
ISSUE_URL="$(gh issue create \
  --repo "$expected_repo" \
  --label "{実在を確認したラベル}" \
  --title "feat: ユーザー認証機能を実装" \
  --body-file "{本文ファイルのパス}")"
[[ -n "$ISSUE_URL" ]] || { echo "gh issue create が Issue URL を返しませんでした" >&2; exit 1; }
# Issue番号を抽出（番号は手で決めず URL から取る）
ISSUE_NUM="$(printf '%s\n' "$ISSUE_URL" | grep -oE '[0-9]+$')"
printf 'ISSUE_URL=%s ISSUE_NUM=%s\n' "$ISSUE_URL" "$ISSUE_NUM"
```

`--label` は手順 2 の照合を通った候補の数だけ繰り返す（0 件なら行ごと削る。候補名を直書きしない）。`{本文ファイルのパス}` は手順 1 で書いたファイル。`gh issue create` の終了コードが 0 で Issue URL を取得できた場合だけ成功として扱う。

担当者の指定がなければ未アサインで起票する。続けて作業する場合も、[着手時の自己アサイン](#着手時の自己アサイン)で担当を記録する。

**ポイント**:

- Issue番号は自動抽出（競合回避）
- 受入基準を明確にする
- ラベルは実在確認後にだけ付与する（verify-then-skip）。**「不在」と「照会失敗」を書き分ける** — 照合を通らなかった候補は、`gh label list` が正常に返した一覧に無ければ「不在」、手順 2 の照会失敗条件に当たれば「確認できなかった」と報告し、後者を「存在しない」と断定しない（断定すると運用者が実在するラベルを再作成して重複ラベルが生える）。不在のラベルは `/setup-github-labels` で整備できる旨を添え、照会失敗のときは添えない
- スキル経由の起票（`/create-issue`）は同じ契約を持つ。本例はワークフロー正本の直接コマンド向け
- `tests/issue-label-contract` は起票・refine スキル間で複製された契約テキストの同期（ラベル付与手順・粒度チェック項目リスト）を照合するものであり、本テンプレート例は fixture 対象外（消費者が貼る参考例であり、スキル間ドリフト検出の対象ではない）

### ステップ2: ブランチ作成

**原則**: 必ずdevelopの最新から分岐する

#### 着手時の自己アサイン

対応する Issue が確定したら、新規・既存を問わず作業開始時に自己アサインし、紐づく GitHub Project の Status を更新する。作業ブランチを作る場合は分岐前に行う。対象は実際の着手単位とし、`bundle` では親 Issue を使う。バックログへの起票・追記や着手判断のための調査は未着手のまま扱う。利用者や導入先が担当者・Status の運用を明示していれば、その指定を優先する。

```bash
gh issue view "<Issue番号>" --repo "<host>/<owner>/<repo>" --json state,assignees
```

対象が open のとき、同じホスト（GitHub.com なら `github.com`）の認証ユーザーの login を取得する。その login が担当者一覧に無ければ、担当者の追加専用 API で自分を追加する。先に割り当てられている担当者は維持する。

```bash
gh api --hostname "<host>" user --jq .login
```

```bash
gh api --hostname "<host>" --method POST "repos/<owner>/<repo>/issues/<Issue番号>/assignees" --field "assignees[]=<取得したlogin>"
```

同じ Issue を再取得し、取得した login が担当者一覧にあることを確認する。担当者を取得できない場合は空と扱わない。権限やツールの制約で自己アサインを完了できなければ、理由を伝えて作業を続ける。

GitHub MCP 経路では、認証ユーザーの login と同じ Issue の state・assignees を取得し、上の条件で `add_issue_assignees` 相当の追加操作に owner/repo・番号・login を渡す。追加後は同じ Issue の担当者一覧で login を確認する。追加専用の操作が使えなければ、利用可能な CLI で同じ追加 API を呼ぶ。担当者一覧の置換は並行して追加された担当者を消すおそれがある。

また、ff-dev-toolkit の hook が有効なホスト（Claude Code / grok CLI / Google Antigravity）では、`PreToolUse`・Bash ガードの `hooks/guard-issue-assign.sh` が `git switch -c` / `git checkout -b` / `git worktree add -b` のブランチ名に含まれる Issue 番号について未アサインの open Issue を実行前に止める（同一呼び出しの `&&` 連鎖前段で自己アサインしている場合は通過。例外通過は区間先頭 `FF_ISSUE_ASSIGN_ACK=1`、ガード全体の無効化は `FF_DEV_TOOLKIT_SKIP=issue-assign`）。

##### GitHub Project の Status を更新する

担当者を確認した後、同じ open Issue に紐づく Project 項目をすべて取得する。導入先が Projects を使わないと明示している場合は、この手順を省略する。アーカイブ済みの項目と閉じた Project は対象から外す。

```bash
gh api graphql --hostname "<host>" --paginate --slurp \
  -f owner="<owner>" -f repo="<repo>" -F number="<Issue番号>" -f query='
query($owner: String!, $repo: String!, $number: Int!, $endCursor: String) {
  repository(owner: $owner, name: $repo) {
    issue(number: $number) {
      state
      projectItems(first: 100, after: $endCursor, includeArchived: false) {
        pageInfo { hasNextPage endCursor }
        nodes {
          id
          project {
            id url closed
            field(name: "Status") {
              ... on ProjectV2SingleSelectField { id options { id name } }
            }
          }
          fieldValueByName(name: "Status") {
            ... on ProjectV2ItemFieldSingleSelectValue { optionId name }
          }
        }
      }
    }
  }
}'
```

全ページの取得が成功し、`projectItems.nodes` に対象項目がなければそのまま着手する。`projectItems` が `null` の場合は照会不能とする。

各 Project の単一選択フィールド `Status` について、導入先が指定した着手中の選択肢を使う。指定がなければ `In Progress` または同じ意味と一意に判断できる実在の選択肢を使う。現在値が空、または Project 上の着手前の状態（例: `Todo`）なら更新する。すでに着手中・レビュー中・完了などの場合は状態を維持する。選択肢や現在値の意味を確定できなければ、その Project の URL と理由を伝える。

更新直前に同じ照会をやり直し、Issue が open、Project が開いていて同じ項目が存在し、現在値が空または着手前であることを再確認する。すでに同じ選択肢の ID が設定されていれば更新済みと扱う。再取得した Project・項目・Status フィールド・選択肢の ID を渡し、そのフィールドだけを更新する。

```bash
GH_HOST="<host>" gh project item-edit --project-id "<project.id>" --id "<item.id>" \
  --field-id "<project.field.id>" --single-select-option-id "<option.id>"
```

同じ Issue の Project 項目を再取得し、対象項目の `optionId` が選んだ ID と一致することを確認する。Project との紐づけは既存の項目を使う。GitHub MCP を使う場合も同じ項目と選択肢を確認し、Status だけを書き換える操作と再取得を行う。Project 操作が使えない MCP では CLI を使う。

GitHub CLI の OAuth 認証では照会に `read:project` または `project`、更新に `project` のスコープが要る。更新するには対象 Project の編集権限も必要になる。取得エラーや未完のページがあれば照会不能として扱い、権限・ツールの制約や再取得の不一致で更新を確認できなければ、自己アサインの結果と区別して理由を短く伝えて作業を続ける。

#### 工数の確認とブランチ作成

既存 Issue への着手時は、分岐前に本文の `<!-- ff-effort:begin -->` ブロックの有無を確認する。無ければ `/create-issue` の工数ブロック契約（SKILL.md 手順 3・6 と `references/estimation.md`）に従って見積もりを Issue 本文へ追記し、あれば作り直さず着手を続ける。ブロックがあり、本文・コメントで起票後に足された AC・作業（`追記分の予定（目安）` のコメントを含む）が加算予定行（`effort_ai_planned_added`）に写っていなければ、実装を始める前に足す（bundle 以外の Issue も同じ。書式と見積もり方は `create-issue` の references/estimation.md「起票後に範囲を足すときの加算予定」）。bundle では本体と子を確認し、既存の予定値を上書きしない。ブランチ名に Issue 番号がある `git switch -c` / `git checkout -b` / `git branch -m` / `git worktree add -b` の後にも、hook（`hooks/warn-missing-ff-effort.sh`）が同じ確認を注意として返すと同時に、`/knowledge-lookup`（`--impl` / `--class`）の案内と同一セッションで `knowledge-commit.sh` が記録した確定 ACE 知見 ID（記録がある場合）を追加文脈へ返す（止めない）。

工数ブロックの単位は人時（`- effort_unit: h` を宣言し、値は `N.Nh`）。宣言の無い既存ブロックの人日（`N.Nd`）は書き換えない — 集計器が 1d = 8h で人時へ正規化する。ブランチ作成（`git checkout -b` / `git switch -c`）と `gh pr merge` は ff-dev-toolkit の hook（`hooks/record-effort-wallclock.sh`）がブランチ名の Issue 番号をキーに wall-clock の開始 / 終了として記録し、`/close-issue` が `effort_wallclock_actual` として書き戻す（記録先はリポジトリ外の `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/metrics/`。書けなくてもワークフローは止まらず、書き戻しが `(unmeasured)` になる）。ブランチ名から Issue 番号を読めないと開始が記録されない（読める形は上の[ブランチ命名規則](#ブランチ命名規則)）。
hook に届くのは展開前のコマンド文字列なので、ブランチ名を変数で組む形（`git checkout -b "feature/#${ISSUE_NUM}-x"`）・`git worktree add -b`・`git branch -m` は記録されない（`/close-issue` の読み手はそのときブランチの reflog の最古エントリから開始を補い、引けなければ `(unmeasured)`）。下の例のようにブランチ名をリテラルで書く。残る 2 指標もブランチ名から辿る — レビュー巡回数はレビュー起動ごとの巡回カウンタ（`<git common dir>/ff-review-rounds/`。鍵はブランチ名で、読み手が Issue 番号からブランチを引く）から、ゲート分は `tests/run-all.sh` が終了時に `scripts/record-gate-minutes.sh` で残す所要秒（鍵は開始時のブランチ名の Issue 番号）からで、`/close-issue` が `effort_review_rounds:` / `effort_gate_minutes:` として書き戻す。統合ブランチ・番号の無いブランチで回したレビューとゲートはどの Issue にも数えない。Toolkit 以外の巡（Codex CLI だけ、読み取り専用の通し読み・反証役だけ）は、その HEAD ごとに `scripts/record-conducted-review.sh` が `<git common dir>/ff-review-conducted/` へ 1 回記録し、`/close-issue` が `effort_review_rounds_reported:` として書き戻す。`effort_review_rounds:` は巡回カウンタ（上限の対象）のまま変えず、記録の無い既存 Issue へ hook の値を写して埋めない。

```bash
# ブランチ作成
git checkout develop
git pull origin develop
git checkout -b "feature/#123-user-auth"   # Issue 番号をリテラルで書く（123 は ISSUE_NUM の値）
```

**ポイント**:

- ブランチ名にIssue番号を含める
- 必ずdevelopの最新から分岐

#### 別セッション由来のブランチを引き取る場合（`claude/*` など）

<!-- ff-dev-toolkit-inherited-branch-contract:start -->
cloud セッションなど**別のセッションが作ったブランチ**を引き取って作業する場合、**そのセッションはまだ動いている可能性がある**。実測では、引き取ってレビュー結果に基づく方針転換を実装しているあいだに、生成元のセッションが同じブランチへ別方向の修正を push していた（気付いたのは push が non-fast-forward で拒否されたときで、`--force` を付けていれば相手の作業を破棄していた）。

- **生成元は識別できる**: cloud セッション由来の PR は本文と各コミットに `Claude-Session:` フッタを持つ。ブランチ名の `claude/` 接頭辞と併せて、引き取り対象かどうかを判定する
- **共有中の履歴は merge と通常の push で保つ**（`--force` を使わない）。`--force-with-lease` は単独利用を確認した未マージ PR のリベース後だけに限定する。非 fast-forward の拒否は事故ではなく、並行作業の検出そのもの
- **方針が競合したら force-push で押し切らない**。相手のコミットの上に自分の変更を積む（履歴に両方が残り、判断の経緯が追える）
- **マージ直前に鮮度を照合する**。ローカルのゲート結果は特定コミットに対する実測なので、リモートが先行していれば squash merge は未実測のコミットまで畳み込む
<!-- ff-dev-toolkit-inherited-branch-contract:end -->

照合の手順はステップ8「マージ直前の鮮度ゲート」を参照。

### ステップ3: AI駆動実装とコミット（Implement）

**原則**: MASTER.md、PATTERNS.md、TESTING.mdの仕様に従いAIツールで実装

escape を値として含む本文・生成 script を作成/再編集する前に、[リテラル書き込みの既定経路](./markdown-patch-discipline.md#リテラル書き込みの既定経路)を読む。行末や複数行を含む一致を script で当てる前に、[改行をまたぐ一致](./markdown-patch-discipline.md#改行をまたぐ一致)を読む。

#### 調査は分岐後に行う

**編集の根拠にするコードと仕様の読み取りは、最新 base から分岐した後に行う。** Issue の受領や要件確認は先に行ってよいが、分岐前の読み取りをそのまま一括置換の根拠にしない。長命ブランチから移った場合は、分岐前の ref を使って対象範囲の乖離を測る:

```bash
git diff --stat <前のブランチ> <base ブランチ> -- <対象ディレクトリ>
```

新規モジュールや構造変更があれば、対象ファイルを分岐後の作業ツリーで読み直してから編集する。比較できない場合も古い読み取りが有効とはみなさず、現在のファイルを読む。仕様の前提まで変わっていたら `/spec-driven` の G1 へ戻る。

#### 着手前の Playbook 参照（ACE Reuse）

業務変更では索引を業務用語・主体・状態でも検索し、domain本文のEvidence / Verification / Distill-Toを読む。unverifiedやconflictingを正式仕様として実装しない。Distilled-Toがある場合は反映先の現行仕様も照合する。

実装に入る前に [PLAYBOOK.md](../../08-knowledge/PLAYBOOK.md) の索引（エントリ一覧）を変更対象領域のキーワードで検索し、関連する ACE エントリを読む。Issue 本文の「関連」に ACE エントリがあれば（`/create-issue` が添える）それを起点にする。参照して役立ったエントリは ACE ID で記録する。**コミット件名・本文**への記録は再利用計測 `ace-reuse-report` の入力になる（計測対象は git log の件名・本文だけなので、squash merge 後のコミットにも ACE ID が残るようにする）。**`implementation-notes.md`** への記録は PR description へ転記され、`/ace-curate` の `Helpful` カウンター更新の入力になる。

この節が手順の正本である。記録の契約: 検索結果は必ず記録し（ヒットした ACE ID / `0 件` / `Playbook なし` / `読み取り失敗（理由）` の 4 種。いずれも「検索を実施した」記録）、空欄のまま先へ進まない。Playbook 不在・読み取り失敗は該当を記録して標準手順を続行する（探索の失敗でタスクを止めない）。`/spec-driven` を使う場合は Step 1（tier 判定の直後）が本節の起動点となり、結果をゲート進行表のタスクサマリー「参照 ACE エントリ」欄へ記録する。スキル側は別手順を定義せず、本節を実行して結果を記録するだけとする。

**実装語と作業クラス語は別々に検索し、系統ごとに結果を記録する。** 実装語は触るファイル・機能・コマンド・症状の語。作業クラス語は「この PR は何をする作業か」を1文で書き、その名詞から選ぶ（例: 「コマンド文字列を解釈するガードを作る」→ `コマンド文字列` / `ガード`、「gh 不在の fixture を作る」→ `gh` / `不在` / `fixture`）。既知の ID だけを引いた結果で二系統の検索を代替しない。スクリプトには `knowledge-lookup.sh --impl <実装語>... --class <作業クラス語>...` の形式で両系統を分けて渡し、系統ごとの検索結果と `RECORD impl` / `RECORD class` を記録する。片軸が未指定のまま呼んだときは標準エラーの警告と `RECORD` 行の `class=未指定` / `impl=未指定`、ならびに Playbook が読めた回に text 形式の標準出力（`RECORD` 直前）へ出る Playbook タイトル由来の作業クラス語候補を確認して不足側の系統を補って引き直す。

- **絞り込み**: 既定の OR でタイトルと本文の適用条件を確認する。多すぎるときは作業の1文から短い語の組へ分けて再検索する。実装語と作業クラス語を全語 AND にまとめて先例を落とさない。`--all` を使った回も実際の語と条件を記録し、ヒット件数だけで必要な知見を確認済みとしない。
- **途中の引き直し**: 新しい作業クラスの変更を書き始める前に、その作業を1文で書き、作業クラス語で引き直す。fixture の新設、静的検査の追加、hook の新経路、想定外のゲートの赤を同じ PR で修正する前も対象とする。知見記録（knowledge-commit / claim / stage）へ移る前、同じセッションで別 Issue へ入る前も対象とする。着手前に本体の実装語で引いたことを、副作業の参照の代わりにしない。
- **語と結果の対応**: 着手前・途中の各検索について、時点、系統（実装語／作業クラス語）、作業の1文、実際の検索語、OR/AND、結果を `implementation-notes.md` またはゲート進行表へ記録する。結果にはその呼び出しの `RECORD` 行（または不在・読み取り失敗の理由）を添え、参照した本文の適用／不適用理由も残す。完了報告とコミット本文にも系統・検索語・ヒットの対応を残し、PR 本文への判断ログ転記と ACE ID 記録は本節の既存契約に従う。

効果は [retrospective の観察チェックリスト](../../../skills/retrospective/SKILL.md#観察チェックリスト)で、引き直した知見の適用と見落としを点検する。位置引数の従来形式では検索器の `RECORD` / TSV / `SUMMARY` の形式を変更しない。`--impl` / `--class` を指定する型付き形式では `SUMMARY` に系統別語数（両軸指定時は系統別ヒット件数も）を添え、Playbook が読めた回に text 形式の標準出力（`RECORD` 直前）へ作業クラス語候補を出し、両軸指定時は `RECORD impl` / `RECORD class` へ分離、片軸未指定時のみ `RECORD` へ `impl=未指定` / `class=未指定` を添えて、語・時点は判断ログで結果と対応付ける。

点検では、着手前の二系統の検索記録と、途中の作業クラス移行の有無・変更前の引き直し・検索語とヒット・適用／不適用理由・レビューで初めて見つかった既存知見を照合する。新しい作業クラスに入らなかった回は「移行なし」、記録が無い回は「未確認」とする。検索を実施しただけで効果ありとせず、役立った適用は Keep、引き当て漏れや未適用による手戻りは problem の既存基準で扱う。後から検索して、変更前に引いていたことにはしない。

**観測台帳も同じ導線で引く。** `/retrospective` が育てる観測台帳（[OBSERVATIONS.md](../../08-knowledge/OBSERVATIONS.md)）は書く store であると同時に引く store である。本節の実行手段は `/knowledge-lookup`（ff-dev-toolkit）で、PLAYBOOK と台帳を同じキーワードで 1 回引き、store ごと・状態ごとに切り分けて返す。記録の契約は台帳側にも同形で適用する（ヒットした OBS ID / `0 件` / `台帳なし` / `読み取り失敗（理由）`。スクリプト末尾の `RECORD` 行がこの形になっている）。台帳の `promoted` / `mitigated` は「対策あり」として読み、`active` だけを未対策の落とし穴として扱う（読み方の正本は `/knowledge-lookup` の SKILL.md）。台帳を参照しても `Count` は動かさない。

#### 作業中の判断ログ: `implementation-notes.md` を並走させる

実装着手と同時に **作業ブランチ直下** に `implementation-notes.md` を作成し、コミットと一緒に追記する。コミット diff には残らない「なぜこの選択をしたか / spec から変えた点 / 捨てた選択肢」を保持することで、ステップ6（Self-Review）の精度とステップ10（ACE Generate）の入力品質が上がる。詳細根拠は ACE-034。

最小ひな形（コピペして使う）:

```markdown
# Implementation Notes - #<ISSUE_NUM>

## Decisions not in spec

-

## Changes from spec

-

## Tradeoffs

-

## Open questions / TODO

-
```

**運用ルール**:

- **書くタイミングは「気付いた瞬間」**: 後で書こうとすると確実に忘れる（ACE-032 の発見経緯と同じ構造）
- **粒度は 1〜3 行**: 「なぜ A ではなく B を選んだか」を短文で残す
- **スコープ外発見は本ファイルへ溜めず三分岐**: [ワークフロー運用原則 原則2](./workflow-principles.md) に従い、YAGNI なら記録対象にせず、必要かつ軽微なら現 PR で修正する。独立対応が必要なら類似 Issue を先に検索し、同じ完了条件へ吸収できれば既定は既存 Issue へのコメントで集約する。本文 AC は明示許可と競合確認がある場合だけ最小追記し、独立するなら関連 Issue を作成する。implementation-notes は「現 PR の判断ログ」であり、将来タスクの代替 backlog にはしない
- **PR 作成時に PR description に転記**: ステップ5 でレビュアーが「なぜ」を読みやすくなる
- **マージ前にファイルを削除する（推奨）**: squash merge を標準とするチームでは、ファイルを残すと次 PR がルート直下で衝突する。ステップ7 の fix commit（マージ前の最後の push）で PR description へ転記し、同じ commit で `git rm implementation-notes.md` する。長期保存したい場合は `notes/<issue-num>.md` の per-PR ファイルにする代替もある（衝突しないが notes/ が累積する）

#### 決定事項コメント: Issue に「なぜ」を残す

作業中の Issue で待ち・ブロック条件が判明・変更・解消されたら、その時点で `/refine-issue` に待ち条件の更新を依頼する。タイトル先頭へ `【xxx待ち】`（開始可能日が確定していれば `【YYYY-MM-DD以降: xxx】`、日付は `YYYY-MM-DD` 統一）と `blocked` ラベル（実在確認のうえ付与）を反映し、待つ要因と解除条件を本文に記録する（要因解消時は先頭表記と `blocked` ラベルを外す。開始可能日だけが未確定へ戻った場合は先頭表記を `【xxx待ち】` へ戻し、`blocked` は維持する。接頭辞直後にある旧書式の `【…】` も同様に置換・除去する）。起点が未確定の間もタイトル先頭に `【xxx待ち】` を付け、本文に条件と要因を残す。

実装中に **方針決定・仕様の確認結果・スコープ変更・AC 解釈の確定** が発生したら、その時点で Issue にコメントとして記録する。AI 駆動開発では意思決定の文脈がチャットセッション終了とともに失われるため、Issue コメントが後続セッション（AI・人間の両方）の文脈再取得の起点になる。

テンプレート（4 行、コピペして使う）:

```markdown
📌 決定: <採用した方針を 1 行で>
理由: <なぜその方針か>
検討した代案: <採らなかった案と却下理由。無ければ「なし」>
影響するAC: <関連する AC 項目。無ければ「なし」>
```

**運用ルール**:

- **イベント駆動で投稿する**: 「一定時間ごと」ではなく「決定が発生したら」。目安は 1 Issue あたり 0〜3 件。決定がなければ 0 件が正常（進捗ログにしない — 途中経過の逐次ログは形骸化・ノイズ化する）
- **報告型に徹する**: 「〜で進めます（理由: …）」の事後報告として書き、承認待ち（確認ループ）を発生させない（ノンストップフローと両立）。ユーザー判断なしに進められない致命的仕様不明は本コメントの対象外で、着手前確認・スコープ外発見の三分岐（[ワークフロー運用原則](./workflow-principles.md)）に従う
- **確認項目チェックボックスは決定時点で更新する**: Issue 本文の確認項目・AC のチェックボックスが作業中に解消したら、クローズ時ではなく決定時点で `- [ ]` → `- [x]` に更新する。ステップ8 の `/close-issue` はマージ直前の最終照合で、決定時点の更新と矛盾しない。決定が後で覆ったら、当該チェックボックスを手で `- [ ]` へ戻す（`/close-issue` はチェックを付ける方向にしか更新しない）
- **`implementation-notes.md` との住み分け**: 実装レベルの判断（spec から変えた点・捨てた選択肢の詳細）は `implementation-notes.md`（PR description へ転記）、Issue 読者に必要な仕様レベルの決定は決定事項コメント。同じ決定が両方に関わる場合、Issue コメント側は 4 行テンプレの要約に留め、詳細は PR を参照させる

**記録先の役割分担**:

| 記録先                     | 書くもの                                            | 寿命・行き先                                             |
| -------------------------- | --------------------------------------------------- | -------------------------------------------------------- |
| TodoWrite                  | セッション内の進捗                                  | セッション終了で揮発してよい                             |
| Issue コメント（決定事項） | 方針決定・仕様の確認結果・スコープ変更の「なぜ」    | Issue に永続。後続セッションの文脈再取得・監査証跡       |
| `implementation-notes.md`  | 現 PR の実装判断ログ（spec との差分・トレードオフ） | PR description へ転記後に削除（推奨・ACE-034・上記参照） |
| PR 本文                    | 何をどう変えたか（実装の what / how）               | PR に永続。レビュー・`/close-issue` の入力               |
| ACE Playbook               | プロジェクト横断で再利用可能な知見                  | ステップ10 で恒久蓄積                                    |

#### RED を観測する前に: 実プロセスを起動するテストの宛先確認

ガードを**未実装・スタブ化した状態を RED として観測する**場合、その瞬間はガードが存在しない — テストが**実プロセス・実バイナリ・外部サービスを起動する**なら、破壊的なテストデータが宛先へ素通しで到達する（実測: 読み取り専用ガードの RED 観測中に、破壊的な `DELETE` が本番 DB へ届いた）。RED を観測する前に、**宛先（接続先フラグ・環境変数・エンドポイント）が本番既定でないこと**を名指しで確認し、ローカルへ明示してからテストを実行する。確認項目の詳細は [test-patterns スキル](../../.github/skills/test-patterns/SKILL.md) §8 を参照。注入した偽の依存だけで完結するユニットテストは対象外。

- [ ] 実プロセスを起動するテストの宛先が本番既定でないことを確認した（RED 観測時に副作用が出ない）
- [ ] 宛先をローカル/テスト環境へ向けた理由をテストの doc コメントに残した

#### 先行タスクの interface を後続タスクへ渡すとき

1 つの Issue を複数タスクへ分割し、サブエージェントへ順に渡して実装する進め方（サブエージェント駆動開発。`/spec-driven` の仕様駆動ゲートとは別）では、後続タスクへの指示文に、先行タスクが作った関数・型の interface を書き写すことになる。計画時点の brief は先行タスクのレビュー対応で変わった API を知らないので、実コードから採る。

**`export` 行だけでなく `return` 文まで読む**: 型シグネチャは返す形しか語らず、意味は語らない（`Promise<string>` は md5 でもファイルパスでも ID でも同じ形）。汎用型に意味の注釈（「md5 を返す」等）を添えるなら、実際の `return` 文まで辿って確認する。`grep` は候補出しであって確認ではない — `return` が複数あるなら各分岐を、別関数へ委譲しているならその先まで読む。

```bash
# 形（シグネチャ）
grep -n "^export" src/render.ts

# 意味（何を返しているか）— 注釈を添えるなら、ヒットした行の周辺まで読む
grep -n "return " src/render.ts
```

**確認していないなら注釈を付けない**: シグネチャだけを書き写して意味の注釈を省くのは正しい dispatch であり、推測した注釈を添えるのが誤りである。戻り値が下流で使われていなければ実害は訂正注記 1 つで済むが、戻り値を消費する API で同じことが起きれば、下流の実装が誤った前提のまま書かれる。

同じ原則は起票側にもある（AC に書く具体値の扱いは `/create-issue` の AC 粒度チェックに従う。条件はここに複製しない）。**型・数値は形しか語らないので、既存の実装を指す値は実物（`return` 文 / `exit()` 呼び出し）を確認してから引用する。確認も根拠も示せないなら書かない。**

#### 削除・改名系 sweep の grep は case-insensitive を既定にする

識別子・プロダクト名・ツール名の削除や改名で言及の全数 sweep を行うときは、**`grep -ri`（case-insensitive）を既定**にし、消し込みに入る前に表記ゆれ — 大文字・小文字（`gemini` / `Gemini`）、kebab-case / snake_case / CamelCase、別綴り、別プロダクト名との衝突 — を列挙する。列挙した表記ゆれごとにヒット 0 件（意図した残置を除く）を確認してから、削除完了を主張する。

#### コミット

**`git add` の後・`git commit` の前に staged 由来の単体チェックを通す**: 下のステップ6「セルフレビュー」の `/pr-review-toolkit:review-pr` や Codex CLI クロスレビューは commit 済みの diff を対象にするため、commit 前の staged 状態でしか見えない違反（例: 日本語コメント中の `$VAR` 直付けマルチバイト展開）を検出する経路がステップ6には無い。ここで `/pre-commit-check`（ff-dev-toolkit スキル。**AI エージェントへのスラッシュコマンドで、シェルコマンドではない点に注意**。または同等の staged 単体チェック）を実行してから commit する。対象は 3 系統ある:

1. staged された `*.sh` に対する mbcs-guard / exit-code-guard の単体チェック
2. staged ファイルの**種別**（配布 Markdown / 公開同期対象 / shell / docs 仕様文書）から**固定表**で決まる静的 suite のプリフライト。通常の局所変更は `/pre-commit-check` 手順 8 の軽量手順を優先し、staged 固有の確認と、変更したシェルの構文・静的解析と、依存の宣言・時間予算の確認を行う。固定表を実行する場合、本テンプレートのソースリポジトリでは `docs-gates` / `plugin-root-contract` / `skill-references-existence` / `sync-forbidden-patterns` / `skill-count-consistency` / `run-all` / `shellcheck` / `shellcheck-part2` / `docs-version-changelog` / `docs-frontmatter-repo` を単体で回す。断片をstageした回だけ `changelog-fragments` も回す。名簿のSKILL本線は既存suiteの上限/名簿定義を読む軽量検査でindexのバイト数を測り、上限超過・判定不能ではcommitへ進まない。あわせて version claim の再生成漏れと、公開対象を変えたのに `changelog.d/` 断片が無い状態を見る

3. staged の `tests/<名>/verify.sh` に対する `<名>-selftest/verify.sh` の単体実行（手順 8 の判定器 `precommit_suites_scan` があわせて導出・実行する）。高速モードと同じ接尾辞・consumer の実在から導出し、名簿や `tests/lib` の依存推測は持たない。selftest 名・単体コマンド・緑/赤の結果を報告に残すまで違反なしとしない。対が無い回は対象なし、未実行・SKIP・取得失敗・内容不一致は未検査として commit へ進まない。詳細は `/pre-commit-check` の「変更 suite の対の selftest」を参照する。

**秘密情報の検査は、コミットの前と push の前の 2 回行う**。コミットの前は `/pre-commit-check` がステージ済みの変更を、push の前は `/verify-gate` が、まだ既定ブランチに無いコミットと未コミットの変更を検査する。`/verify-gate` を使わないプロジェクトでは、AI エージェントが push の前に下のコマンドを実行する（`FF_DEV_TOOLKIT_ROOT` は [plugin root 固定契約](./multi-cli-review-orchestration.md#ff-dev-toolkit-plugin-root-prerequisite) で解決する）。

```bash
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/secret-scan.sh"
```

- 判定には [gitleaks](https://github.com/gitleaks/gitleaks) を使う。入っていない環境では合格にせず、入れ方を出して止まる
- 見つかったら、差分から消す前に失効と再発行を行い、[キー一覧](./key-inventory.md) に記録する。漏れた値は、差分から消しても使われうる
- テスト用のダミー値は、その行のコメントに `gitleaks:allow` と理由を書いて許可する。コミット済みなら、印の無い行が履歴に残るので、push の前にそのコミットを作り直す。許可した箇所は差分に残るので、レビューで確かめる。リポジトリの `.gitleaks.toml` と `.gitleaksignore` は、この検査では読まない
- この検査は、AI エージェントがスキルを使ったときに動く。人が直接 push する経路も止めるには、ホスティング側の push 保護や CI でのスキャンを併用する

**プリフライトは全件ゲートを置き換えない**。公開前の全件検証を運用する場合、通常 PR の完了条件には変更ベースの差分ゲート（`COVERS_DIFF` 記録または PR CI）を指定し、全件検証は公開前に残す。安全境界の変更も、影響する検査を決められれば差分ゲートでよい（全件にする条件は [workflow-principles.md](./workflow-principles.md)「検証強度のリスク層別化（3 層モデル）」）。

```bash
# AIツール（Claude Code等）で実装後、コミット
git add .

# commit 前に staged shell の単体チェックと静的 suite プリフライト（ブロッカーがあればここで止めて修正する）
# 次の行は AI エージェントへのスラッシュコマンドで、シェルコマンドではない
# （ff-dev-toolkit プラグイン提供。シェルに渡しても実行できない）
/pre-commit-check

git commit -m "feat: ユーザー認証機能を実装

- JWTベースの認証ミドルウェアを追加
- ログイン/ログアウトエンドポイントを実装
- 認証関連の単体テストを追加（カバレッジ85%）

参照:
- docs/MASTER.md:29 (認証方式)
- docs/03-implementation/ERRORS.md (エラーハンドリング)

Closes #${ISSUE_NUM}

🤖 Generated with [Claude Code](https://claude.com/claude-code)

Co-Authored-By: Claude <noreply@anthropic.com>"
```

**コミットメッセージの原則**:

- 変更内容を簡潔に記載
- 参照したドキュメントの場所を明記
- Issue番号を含める（`Closes #123`。マージ後の項目が残る Issue は、ステップ5「PR タイトルと Issue 参照の規約」の判定どおり `fix(#123):` の形の件名と `Refs #123` にする）
- AIツールの記載を含める

### ステップ4: テスト・検証（Test）

**目的**: 実装の品質を客観的な指標で確認する

#### 検証・レビュー前の base 追随確認

**検証スイートを回す前とレビュー起動前に、最新の base と HEAD の乖離を測る。** PR ブランチの upstream は通常その PR ブランチなので、`git status -sb` だけでは base への遅れを判定できない。`<base>` は PR の統合先ブランチ名へ置き換え、次を1回実行する（ローカルの base へ checkout する必要はない）:

```bash
(
  base='<base>'
  if git fetch origin "+refs/heads/${base}:refs/remotes/origin/${base}" &&
     behind="$(git rev-list --count "HEAD..refs/remotes/origin/${base}")"; then
    printf 'BASE_BEHIND=%s\n' "$behind"
  else
    printf 'BASE_FRESHNESS=UNKNOWN（fetch または比較に失敗）\n' >&2
  fi
)
```

`BASE_BEHIND=0` なら追加操作なしで進む。正数なら下の選択指針で base を取り込み、取り込み後のコード・仕様を読み直してからゲートを回す。これにより、base 側で進んだ公開タグなどに古いブランチの検査が反応する手戻りを減らす。`UNKNOWN` は追随済みとは数えず、確認できなかった理由を記録する。この事前確認だけでは進行を止めない（fail-open）が、必須ゲートや送信時の安全確認を免除するものではない。

**版付き文書・契約面に触れる PR は、ステップ6でレビューを起動した後の取り込みを、レビュー終了後の本番の 1 回に揃える。** レビュー起動前の確認は従来どおりだが、起動後は `BASE_BEHIND` が正数なだけでは途中で取り込まない。取り込む時機と例外は [凍結解除後、レビュー結果へ着手する前に base を取り直す](#凍結解除後レビュー結果へ着手する前に-base-を取り直す) の「版付き文書・契約面に触れる PR の取り込みの時機」に従う。

#### base の取り込みとリベース後の送信

- **未 push のブランチ**: `git rebase origin/<base>` で追随し、通常の push を行う。
- **共有中・別セッション由来・他者が使う可能性のあるブランチ**: `git merge origin/<base>` と通常の push を選び、公開済み履歴を保つ。
- **自分だけが使う未マージ PR ブランチ**: 履歴を保つなら merge、履歴を整える必要があるなら rebase を選べる。rebase 前に「自分が直前に push したコミット」の SHA を固定し、以下の確認を満たす場合だけ明示 lease 付きで送信する。
- **共有文書の version / claim を再調整する場合**: `/spec-driven` G4 の収束規則を優先する。push 済みなら reconciliation commit を追加して通常 push し、amend / rebase / force-with-lease で公開済み commit を上書きしない。
- **版の衝突（同じ文書の版番号を develop が先に使った）**: develop 側の版番号とその版の内容をそのまま残し、自分の変更を次の版へ付け直してから claim を再生成する。自分の版で develop の版を上書きしない。

```bash
(
  branch='<自分だけが使う未マージPRブランチ>'
  expected='<自分が直前にpushしたコミットSHA>'
  [ "$(git branch --show-current)" = "$branch" ] || exit 1
  # rebase 前から固定した expected を、fetch で得た最新値へ置き換えない。
  git fetch origin "+refs/heads/${branch}:refs/remotes/origin/${branch}" || exit 1
  remote_tip="$(git rev-parse --verify "refs/remotes/origin/${branch}")" || exit 1
  [ "$remote_tip" = "$expected" ] || {
    printf '他の push を検出: 上書きせず変更内容を確認してください\n' >&2
    exit 1
  }
  git push --force-with-lease="refs/heads/${branch}:${expected}" \
    origin "HEAD:refs/heads/${branch}"
)
```

確認後に別の push が入っても、明示した SHA と違えばサーバー側で拒否される。拒否時は expected を更新して押し切らず、相手の変更を確認する。**lease は所有権を証明しない**ため、単独利用・未マージ・直前の自分の push を確認できない場合はこの経路を使わない。上の条件を満たす base 追随の送信はフルオートの通常手順で、無条件の `--force` とは区別する。`--force`・`reset --hard`・本番破壊は引き続き停止して確認する。

**base を取り込んだ回は、version 付き文書・version claim・changelog 断片の状態をゲートの前に確かめ直す。** コミット前の確認は取り込み前の状態しか見ていない。取り込みでこれらの差分が変わったら、通しのゲートの前に同じ確認を直接回し直す（`/pre-commit-check` は staged のファイルから対象を選ぶので、取り込み後の staged が空の木では「対象なし」になる。ソースリポジトリでは `bash plugins/ff-dev-toolkit/scripts/check-version-claims.sh` と `bash plugins/ff-dev-toolkit/tests/changelog-fragments/verify.sh`）。base の前進で赤になる `shared-version-convergence` / `changelog-fragments` は、通しで気付くと 1 周分を失う。

重いゲートを起動するときは（起動時点はステップ6の規定）、ステップ6の「長時間の読み取りゲートにも凍結を適用する」を確認する。ステップ4で全件・ビルドゲートを前倒ししない。

#### 自動テストの実行

**通常 PR のゲートは「変更対象の単体検証（ステップ4）→ PR 作成（ステップ5）→ レビュー収束（ステップ6）→ 最終ゲート 1 回（ステップ6 の重い検証ゲート）」の順に回す。** レビュー前に回した重いゲートは、指摘の修正で HEAD が動くと証拠にならず、回し直しになる。最終ゲートの強度は [3 層モデル](./workflow-principles.md#検証強度のリスク層別化3-層モデル)で決める。全件モードを明示する指定（ff-dev-toolkit の `FF_RUN_ALL_FULL=1`）は Tier 3（リリース・公開同期の前）の道具で、通常 PR の最終ゲートには付けない。実行基盤の契約面に触れた変更（Tier 2b）は変更ベースのゲートが自動で全件へ倒し、定期全件の安全網を持たないプロジェクトは同モデルの fail-closed 境界に従って全件で回す。

ステップ4で回すのは既定の短いテストだけ（下記の lint / 型チェック / 単体テスト相当。プロジェクトに短い検証の統合エイリアスがあるならそれ）。全件テスト・最終ゲート・変異テスト・長時間ビルドなど重いゲートはステップ6へ送る。

```bash
# Linter（静的解析）
npm run lint

# 型チェック
npm run type-check

# テスト実行+カバレッジ
npm run test -- --coverage

# セキュリティスキャン
npm audit --audit-level=moderate
```

> **注**: 上記は汎用例です。プロジェクトに短い検証の統合エイリアスがある場合は、個別コマンドの代わりにそれを実行してください。全件・ビルドを含む統合ゲートはステップ4では回さず、ステップ6の重い検証ゲートに回す。

**frontmatter に `version` を持つ文書を `docs/` 配下へ追加した回・その `version` を変えた回・PLAYBOOK / PATTERNS を変更した回は、短い検証に claim 照合を含める。** 次の 2 コマンドは固定 root を使うので、ステップ6と同じ [plugin root固定契約](./multi-cli-review-orchestration.md#ff-dev-toolkit-plugin-root-prerequisite) で host の読み込み済み実体から root を解決してから回す（配置先の推測や `${CLAUDE_PLUGIN_ROOT}` の手動コピーでは作らない）。

`.version-claims/` を持つプロジェクトでは、まず `git fetch origin "+refs/heads/<default branch>:refs/remotes/origin/<default branch>"` と `git merge-base --is-ancestor origin/<default branch> HEAD` を通す — helper は fetch せずローカルの `origin/<default branch>` をそのまま `--base` に使うので、ref が stale なまま生成した claim は、自分で fetch して最新 commit を pin する validator から byte 不一致（exit 1）で弾かれ、遅れではなく stale claim に見える（契約の正は `.version-claims/README.md`）。そのうえで claim を要求される文書ごとに（frontmatter `version` を持つ文書の新規追加・その `version` の変更・PLAYBOOK / PATTERNS の版不変の内容更新。frontmatter に `version` が無い文書は対象外で、要求条件の正は `.version-claims/README.md`）`FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/update-version-claim.sh" --base "origin/<default branch>" --document <文書 path>` で claim を再生成し、`docs/` 配下の変更と claim を**まとめて** stage してから `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/check-version-claims.sh"` を回す。validator はこれらの文書に限らず、`docs/**/*.md` と `.version-claims/**/*.claim` に未 stage / 未追跡が 1 件でも残っていれば拒否するので、stage が部分的だと claim 自体は正しくても赤になる。helper は `--root` を取らず CWD の `git rev-parse --show-toplevel` で対象を解決するので、作業ツリー内ならどこで実行してもよいが、別リポジトリの CWD から起動すると文書不在・base 解決不能・`.version-claims/` 不在のいずれかで非 0 になる。**validator が通ったら claim を同じ commit へ含める**（stage したまま次へ進まない — push は HEAD しか送らないので、claim の入らない PR になる）。

この照合は数秒で終わる（`origin/<default branch>` の fetch を含むのでネットワークに依存する。実測 1.3〜2.2 秒）。非 0 は 2 種類に分かれ、**exit 1 が contract 違反**（claim の不足・stale・orphan に加え、対象 path の未 stage / 未追跡も含む）、**exit 2 は検査不能**（主に `origin/HEAD` を解決できない / default branch を fetch できない / HEAD が default branch の子孫でない）で、後者は claim の不整合ではない。`.version-claims/` を持たないプロジェクトでは「未導入」として exit 0 で明示 skip するが、`origin` remote があるときは skip 判定より先に default branch の解決を通るため、オフラインなどでは exit 2 になりうる。

`/spec-driven` の G4（`skills/spec-driven/references/version-convergence.md` の手順 5）・`/ace-curate`・`/ace-refine` を通った回は、同じ 2 コマンドがそれらの手順の中で既に走っている。ステップ4 の照合は、それらを経由しない編集（手動の `version` bump など）向けの案内である。

再生成漏れは重い検証ゲート側でも検出できるが、そちらは分オーダーである。ステップ6で赤を受けてから fix commit → 重いゲート再実行へ戻ると、数秒で済む照合の代わりに、分オーダーの追加コストを 1 周ぶん払うことになる（実測例がある）。ステップ4に置く理由はこの差だけであり、新しい検査を足すものではない。

**新規ファイルを追加した回は、これから回すゲートの直前に commit する。** `git ls-files` / `git ls-tree` を走査面に持つ静的ガードは untracked なファイルを見ない。`git add` だけでは `git ls-tree HEAD` には現れない。commit 前の緑は「新規ファイルを検査していない緑」であり、しかも未実施ではなく緑として現れる。既存ファイルの変更のみなら、この追加コミットは不要。この規則は短いテストにも重いゲートにも適用する。ステップ4で重いゲートを前倒しするものではない。

#### 合格基準

| 項目             | 基準                    |
| ---------------- | ----------------------- |
| Linter           | エラー0件               |
| 型チェック       | エラー0件               |
| テストカバレッジ | 数値目標を採用した場合のみ合意値を確認 |
| セキュリティ     | moderate以上の脆弱性0件 |

**ポイント**: 既定の短いテストはステップ4で回してから push・PR 作成（ステップ5）を経てセルフレビュー（ステップ6）へ進む。

### 外部サービスでの実確認は全件ゲートの前に行う

実アカウントでの同意・投稿・権限の確認など、PR の中で利用者が行える実確認は、全件ゲートの前（遅くとも PR 作成の前）に行う。資格情報が切れているとき、または利用者の操作が要るときは、その場で利用者に操作を頼む。マージ後へ回す理由にしない。

修正を生みうる最終確認も同じ位置に置く。対象は、アドバイザー、受け入れ条件ごとの反証検証、実データでの dry-run、別ホストの実機セッションでの確認（Codex や grok の中でゲートを通す確認）である。

post-merge 検証（本ファイルの「PR タイトルと Issue 参照の規約」の Refs 運用）へ回してよいのは、マージしないと測れないものだけである。例は staging への反映、本番の cron、他リポジトリの build。回すときは、完了報告になぜマージ前に測れないかを書く。マージ前に測れる受け入れ条件を post-merge 検証待ちに分類しない。本節が正本であり、他の文書はここを参照する。

### ステップ5: Pull Request作成

**原則**: PRは自己完結型（レビュワーが全体像を把握できる情報を含める）

テスト（ステップ4）を通した commit を push し、その場で通常 PR として作る（Draft にしない — 本テンプレートのソースリポジトリの ADR-053 / ADR-054）。セルフレビュー（ステップ6）は PR 作成の**後**に、PR の head SHA を対象として 1 回行う — レビュー対象の固定点と記録の置き場が PR に揃い、`/close-issue`（ステップ8。PR 作成後・マージ直前）と段の並びが一致する（並びの判断は同 ADR-054）。

**`Closes` と `Refs` は最初の `gh pr create` で選ぶ**。対象 Issue ごとに下の「PR タイトルと Issue 参照の規約」の判定を実行し、`Refs` と出たら本文の 1 行目を `Refs #N（open を維持する理由）` にして、件名を `fix(#N):` の形にする。`Closes` と出たら下の例のとおりに作る。`/close-issue` で見つけてから切り替えると、改題と `--subject` / `--body` の明示と precheck のやり直しが要るうえ、一度 `Closes` を書いた PR は切り替えても閉じることがある。

**契約針の差し替え・文言更新が中心の PR（検査の針を足した・変えた PR）は、変異表を回してから PR を作る**。変異ハーネスを `gh pr create` より**前**に回し、結果表を PR 本文ファイルへ組み込んでから `--body-file` で作る（変異表の書式・判定・終了コードはスクリプトのヘッダ。作法の正本は [TESTING.md「変異注入の適用確認」](../../04-quality/TESTING.md#変異注入の適用確認) と [「変異注入の結果の読み方と書き戻し先」](../../04-quality/TESTING.md#変異注入の結果の読み方と書き戻し先)）。1 件ごとに作業ツリーの写しを作り直し、適用を内容ハッシュで確かめてから suite を回すので、当たらなかった変異は `NOT-APPLIED` として赤で止まる。レビュアーはこの表の外の回避形だけを指摘し、レビューが報告した「緑のまま通る回避形」は同じ表へ 1 行足して再実行する（修正の検証と本文の証拠表が同時に揃う）:

```bash
# 変異表を回す（非 0 なら PR を作らず、変異表か検査を直して回し直す）
# 検証ログや PR 本文の下書きは scratchpad ではなく永続作業ディレクトリへ保存する
body_dir="${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/<Issue 番号 or エージェント固有 ID>"
mkdir -p "$body_dir"
if ! FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/mutation-harness.sh" \
  --table <変異表.tsv> --suite '<対象 suite の実行コマンド>' --out "$body_dir/mutation.md"; then
  echo "変異表が期待どおりではありません（SURVIVED / FALSE-POSITIVE / NOT-APPLIED / 対照の赤）" >&2
  exit 1
fi
# 結果表を本文へ組み込んでから push して PR を作る
git push -u origin "<ブランチ名>"
{ cat "$body_dir/pr-body-draft.md"; printf '\n## 変異注入の結果\n\n'; cat "$body_dir/mutation.md"; } > "$body_dir/body.md"
gh pr create --base develop --title "<タイトル>" --body-file "$body_dir/body.md"
```

それ以外の PR の例:

```bash
# ブランチをプッシュ
git push -u origin "feature/#123-user-auth"

# PRを作成
gh pr create \
  --base develop \
  --title "feat: ユーザー認証機能を実装" \
  --body "## 概要
ユーザー認証機能をJWTベースで実装しました。

## 変更内容
- 認証ミドルウェアの追加 (src/middleware/auth.ts:1-85)
- ログイン/ログアウトAPI実装 (src/routes/auth.ts:12-156)
- リフレッシュトークン機構 (src/services/token.ts:45-120)

## テスト結果
- 単体テスト: 42件 全てパス
- カバレッジ: 85.3%

## テストで確かめられない変更
- 何を変えたか: ログイン失敗時の案内文
- なぜ変えたか: 次に何をすればよいかが伝わらないため
- 影響する範囲: ログイン画面を使う全員
- 戻し方: この PR を revert する（データの移行は無い）

## セルフレビュー結果
（ステップ6 の完了後に gh pr edit --body-file で追記）

## チェックリスト
- [x] MASTER.mdのコード生成ルールに準拠
- [x] 合意した対象の定数化ルールを遵守
- [x] 型安全性を確保
- [x] 合意した検証対象の確認完了

## 関連Issue
Closes #${ISSUE_NUM}

🤖 Generated with [Claude Code](https://claude.com/claude-code)"
# Refs 運用の Issue は、本文の 1 行目を Refs #N（open を維持する理由）にし、この例の Closes 行を書かない。
# 人間レビュアーの指定（--reviewer / gh pr edit --add-reviewer）はここでは行わない。
# 単純な指摘をセルフレビュー（ステップ6）で潰してから、ステップ7 の fix push 後に依頼する。
# PR ラベルも Issue 同様、存在しない名前を直書きすると失敗する。
# 付ける場合はステップ1と同じ verify-then-skip（gh label list → 実在するものだけ --label）を使う。
```

**PRの原則**:

- タイトルは変更内容を端的に表現
- 1 つの PR は 1 つの機能に集中する。変更ファイル数は 10 以内を推奨し、大きな変更は複数の Issue / PR に分ける
- 変更ファイルと行番号を明記
- テスト結果を含める
- 「テストで確かめられない変更」の節に、何を変えたか・なぜか・影響する範囲・戻し方を書く。無ければ「該当なし」と書き、空欄にしない（空欄だと、無いのか書き忘れたのかをレビュアーが区別できない）
- セルフレビュー結果を含める（ステップ6 の完了後に追記する。PR 作成時点では枠だけでよい）
- 契約針の差し替え・文言更新が中心の PR は、上の「変異表を回してから PR を作る」の手順で結果表を本文に含めて作る
- **PR 本文にフォローアップ Issue の番号を書くなら、その起票を PR 作成より前に済ませる**。GitHub は Issue と PR で採番列を共有するため、「次に発行されるはずの番号」を推測して書くと PR 自身がその番号を取る。後で起票する場合は番号を書かず `<!-- follow-up issue: TBD -->` のプレースホルダを置き、起票直後に `gh pr edit --body-file` で埋める（順序制約の詳細は `skills/out-of-scope-issue/references/filing.md` §3.3）

#### PR タイトルと Issue 参照の規約【重要】

**post-merge 検証（staging 実機確認・外部 ops など）が受け入れ条件に残る Issue では、PR タイトルにもコミット件名・本文にも closing keyword と `#N` を隣接させない**。件名は `fix(#N):` の形にするか `#N` を書かない。本文の参照も `Closes #N` ではなく `Refs #N` にする。

理由: GitHub の closing keyword は PR 本文だけでなく **squash commit のメッセージ**も走査する。`fix: #123 …` という Conventional Commits の自然な件名がそのまま `fix #123` として解釈され、本文を `Refs #123` にしても Issue が閉じる。squash メッセージの供給源はリポジトリ設定で決まり（`squash_merge_commit_title` / `squash_merge_commit_message`）、既定では **PR タイトルまたは単一コミットの件名**が件名に、**全コミットのメッセージ**が本文に入る。

さらに、`gh pr view --json closingIssuesReferences` は **PR 本文しか見ない**（コミットメッセージは見ない）。コミット件名に `fix: #N` があっても空配列を返し、それでもマージで Issue は閉じる。**検出系が「この PR は Issue を閉じません」と報告しながら閉じる**のが、マージ時点の注意喚起では止まらない理由である。

| Issue の性質                             | 本文の参照   | タイトル・コミットメッセージ       | マージ後の Issue |
| ---------------------------------------- | ------------ | ---------------------------------- | ---------------- |
| マージ前に全 AC を検証できる             | `Closes #N`  | `#N` を書いてよい                  | 自動クローズ     |
| post-merge 検証が AC に残る（Refs 運用） | `Refs #N`    | **closing keyword と `#N` を隣接させない**（`fix(#N):` と `(#PR番号)` は可） | open のまま維持  |

`(#PR番号)` の形（GitHub が squash 時に末尾へ付ける PR 番号）が安全なのは、PR 番号と Issue 番号が同じ名前空間を共有していて、末尾の PR 番号がその PR 自身を指すためである。抵触するのは `fix: #N …` のように **closing keyword と Issue 参照が隣接**する形だけで、検出語は `close` / `closes` / `closed` / `fix` / `fixes` / `fixed` / `resolve` / `resolves` / `resolved` の 9 語（`fix:` のようにコロンが挟まる形も一致する）。`chore: 検査を追加する。fixes は 9 語ある（#123 参照）` のように keyword と番号が同居しているだけの件名は抵触ではない。`fix(#123): …` も抵触ではない。keyword の直後が `(` で番号と隣接しないので、既定ブランチへ squash しても Issue は open のまま残る（実測済み）。

**Refs 運用の判定（`post-merge:` の印）**: `/create-issue` と `/refine-issue` は、マージ後にしか達成できないまま DoD に残す項目を `- [ ] post-merge: <項目>` の形で書く。コミット件名を決める前（遅くともステップ5 の `gh pr create` の前）に、対象 Issue ごとに次の判定を実行する（bundle の子も 1 件ずつ判定する）:

```bash
# Issue の本文を読めない回を「印なし」と読まない（Closes で閉じる側へ倒れるため）
if ! target_issue_text="$(gh issue view "${ISSUE_NUM}" --json body --jq .body)"; then
  echo "❌ Issue 本文を取得できません（判定は成立していない）" >&2
  exit 2
fi
# grep -q へパイプで渡さない（pipefail の呼び出し元では、大きな本文で一致が不一致へ反転する）
if grep -Eq '^[[:space:]]*- \[ \] post-merge:' <<<"${target_issue_text}"; then
  echo "Refs"
else
  echo "Closes"
fi
```

- `Refs`: PR 本文の 1 行目を `Refs #N（open を維持する理由）` にし、`Closes #N` は独立行の宣言としても本文の散文としても書かない。`Refs` が複数なら 1 件ずつ行を分けて本文の先頭に並べる（`Refs #A #B` の 2 件目は `/close-issue` に読まれない）。理由の文に closing keyword と別の Issue 番号を並べない（散文中の参照として `/close-issue` の precheck でブロックされる。コード span 内の引用は `CLOSES=` に入らない）。PR の件名とブランチ上のコミット件名は `fix(#N):` の形にする
- `Closes`: 印の無い Issue は従来どおりで、ステップ5 の例のまま `Closes #N` で作る。チェック済みの `- [x] post-merge:` は測り終えた項目なので数えない
- bundle: 子に `Refs` が出たら、その子と bundle 自身を `Refs` にする。ほかの子は `Closes` のままでよい。bundle は `Refs` の子を閉じるときに閉じる
- 印は起票時の見立てで、実測の代わりにならない。マージ前に測れる項目に印が付いていたら、測ってチェックしてから判定する（本ファイルの「外部サービスでの実確認は全件ゲートの前に行う」）。逆に、印の無い Issue でもマージ後の項目が残ると分かっているなら `Refs` で作り、Issue に印を足す
- 判定は行の形だけを見る。`- [ ]` 以外の箇条書き（`* [ ]` など）は印と見なさない。Issue 本文のコードフェンスの中の例には反応するが、`Refs` 側へ倒れるだけで誤クローズにはならない
- `gh` が無いホストでは、MCP で Issue の本文を読んで同じ行の形を探す。本文を読めなければ判定は成立していないので、`Closes` で作らない

この規約はステップ8 の `/close-issue` が機械的に検査する（PR タイトル + ブランチ上の全コミットの件名と本文が対象）。手作業で確認する場合は同じ検査を直接呼べる:

```bash
TARGET_REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
[[ -n "${TARGET_REPO}" ]] || { echo "❌ リポジトリ名を解決できません" >&2; exit 2; }

# パイプで直結すると上流の失敗が最終段の終了コードに隠れる（jq は部分出力して
# から死ぬので、途中まで検査して緑、が成立する）。いったん実体化して確定させる。
SURFACE="$(mktemp)"
gh pr view "${PR_NUMBER}" --json title,commits --jq '
  ("title\t" + .title),
  (.commits[] | ("commit:" + .oid[0:7] + "\t" + .messageHeadline)),
  (.commits[] | select(.messageBody != "")
    | "commit-body:" + .oid[0:7] + "\t" + (.messageBody | gsub("\n"; " ")))
' > "${SURFACE}" || { echo "❌ 検査面の取得に失敗（検査は成立していない）" >&2; exit 2; }

ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/check-closing-keywords.sh" \
  --repo "${TARGET_REPO}" --refs-issue "${ISSUE_NUM}" < "${SURFACE}"
# 終了コード 0=抵触なし / 1=抵触あり / 2=検査が成立しない。0 と 1 以外はすべて停止側へ倒す
rm -f "${SURFACE}"
```

`${FF_DEV_TOOLKIT_ROOT}` は、ステップ6と同じ [plugin root固定契約](./multi-cli-review-orchestration.md#ff-dev-toolkit-plugin-root-prerequisite) で host の読み込み済み実体から解決する。配置先の推測や `${CLAUDE_PLUGIN_ROOT}` の手動コピーでは作らない。プラグイン未導入の環境ではこの手動確認は行えないため、ステップ8 のマージ直後 read-back を必ず実施すること。

コミット件名・本文はマージ時に書き換えられないため、そこに closing keyword と隣接した `#N` が残ってしまった場合はステップ8 で `--subject` と `--body` を**両方明示**して squash メッセージを差し替える。両方明示した squash メッセージはその 2 つだけで決まり、コミットメッセージは畳み込まれない。

### ステップ6: セルフレビュー（PR作成後）【重要】

**目的**: PR 上のレビュー（人間・自動）で単純な指摘を受ける前に潰し、レビュー品質を向上させる

レビュー対象は push 済みの PR head SHA に固定する（レビュー結果の記録先も同じ PR に揃う。後述の worktree 隔離起動が要求する「対象を含む commit 済みの状態で起動する」前提とも一致する）。Toolkit エージェントも cross-model CLI もローカルの `git diff <base>...HEAD` を読むため、PR の有無で動作は変わらない。

レビュー起動前にも、[検証・レビュー前の base 追随確認](#検証レビュー前の-base-追随確認) を行う。遅れていれば取り込んでから検証・レビューし、既に追随済みならそのまま進む。

#### セルフレビューの5つの観点

観点は次の 5 つ。各観点のチェック項目は [self-review.md の「セルフレビューチェックリスト」](./self-review.md#セルフレビューチェックリスト) が正本。

1. コーディング規約の遵守
2. 仕様との整合性確認（要件は PROJECT.md、アーキテクチャは ARCHITECTURE.md、ビジネスロジックは DOMAIN.md、セキュリティ要件は MASTER.md と照らす）
3. テストの充実度確認
4. パフォーマンスとセキュリティの確認
5. ドキュメントの更新確認

実行経路を変える変更だけは、5 つの観点とは別に、初回レビューの前に [6. 実行経路を変える変更の自己点検](./self-review.md#6-実行経路を変える変更の自己点検初回レビューの前) を当てる。

5 では次も確認する:

- 配布物・公開物を変更したなら、通常 PR では `changelog.d/<Issue番号>.<種別>.<branch-slug>.md` に利用者から見える変更が書かれているか（リリース準備で断片を CHANGELOG の `[Unreleased]` へ集約する。比較リンク footer-only 更新だけは共有 CHANGELOG を直接更新する。tier と独立に課される要求。[DEPLOYMENT.md](../DEPLOYMENT.md#変更規模による-tier) §変更規模による tier）

この 1 件を**この段（PR 作成後・マージ前）で確認する**のが要点。記載漏れは実装にも検査にも現れないため PR をそのまま通り抜け、見つかるのはリリース準備や公開同期の直前 — その時点では PR のスコープ外になっている。判定を機械化できるプロジェクトでは、公開物の変更に対する有効な `changelog.d` 断片（リリース準備では集約済み `[Unreleased]`）の有無をこの段で一度だけ問い合わせ、**警告として扱う**（マージを止めない）。ゲートにしてはいけない: 通常開発では「公開物の変更 + 有効な断片 + version 据え置き」が正常で、リリース準備では「集約済み `[Unreleased]` + version bump」が正常であるため、単一の中間状態だけを常時ゲートにすると開発経路が恒常的に赤くなる。

#### レビュー担当

レビュー担当の規定（基準線・環境チェック・別 CLI の扱い・失敗時の継続・記録・セキュリティに関わる変更の専用セキュリティゲート）は [レビュー担当の選択と利用制限時の継続](./self-review.md#レビュー担当の選択と利用制限時の継続)（正本）に従う。本書は要約を再掲しない。以下の Toolkit / Codex は実行例であり固定の必須ペアではない。レビューの実行はこのステップで 1 回だけ行い、fix commit（ステップ7）の後に担当の選択をやり直して全体を再実行しない。

#### セルフレビューの実行方法

Claude Code / Codex / grok / Google Antigravity は [主担当ホストのネイティブセルフレビュー](./self-review.md#主担当ホストのネイティブセルフレビュー)で起動経路を選ぶ。固定した比較元・対象 SHA・diff・観点・read-only 制約を別のネイティブサブエージェントへ渡し、親が対象 SHA と完了状態を照合する。外部 CLI の実行例を主担当側レビューの起動前提にしない。

**レビュー用サブエージェントは read-only で起動する（必須）**: 起動プロンプトに、編集・ファイル作成・ビルド・テスト実行・git 書き込み（checkout / commit / push / reset / stash）の禁止を明示的に列挙する（「気をつけて」ではなく禁止事項を列挙する）。理由: (1) 複数エージェントが同じ worktree でビルドすると成果物ディレクトリを奪い合い、失敗するファイルが実行ごとに変わる形で壊れる、(2) read-only 指示の無いレビューエージェントは working tree・ブランチを書き換えうる（変異テストによる巻き戻し・checkout でのブランチ切り替えの実測あり）。read-only にしても指摘の質は落ちない。ビルドを伴う検証（変異テスト等）はオーケストレータが 1 つだけ実行する — 並列化するのは読解であって実行ではない。

**レビュー起動から全エージェントが終端に達するまで作業ツリーを凍結する（必須）**: 上の read-only 規定が縛るのは**エージェント側**だけで、**オーケストレータ（親）が読解中の作業ツリーを書き換える**経路は塞がっていない。レビューエージェントを起動したら、**起動した全エージェントが終端に達するまで**、上と同じ禁止事項（編集・ファイル作成・ビルド・テスト実行・git 書き込み）を**親も守る**。禁止の内容は同じで、縛る相手だけが違う。上に書いた「ビルドを伴う検証はオーケストレータが 1 つだけ実行する」は、レビューを起動していない時間帯の話であり、**凍結が明けてから実行する**。指摘対応は全エージェントの終端後にまとめて行い、1 つの fix commit へ束ねる（束ね方は [ワークフロー運用原則](./workflow-principles.md) の「1 fix commit に束ねる」と同じ。同所と本書の「即座に修正」は**着手の速さ**を指しており、凍結中の着手を許すものではない — 開始時点は本規定が上書きする）。本規定が縛るのは、レビュアーと**同じ作業ツリーを共有して**起動した場合である。worktree 隔離で起動したレビュアーとの並走には適用されない（後述の「worktree 隔離を既定として起動する」段を参照）。

**親側の読み取り検査の例外**: [multi-review の「レビュー待ち時間の使い方」](../../../skills/multi-review/SKILL.md#レビュー待ち時間の使い方)が定める baseline ゲートだけは、その条件を満たす場合に凍結中も並走できる。レビュー担当側のビルド・テスト禁止は維持する。

**PR 作成直後に、同じ head SHA に対する baseline ゲートをレビューと並走させてもよい（任意）。** 既定の順序はステップ4の「レビュー収束 → 最終ゲート 1 回」で、baseline はそれを置き換えない。効くのは指摘 0 件の見込みが高い回で、HEAD が動かないまま緑なら終端後の 1 回を兼ねる（下の手順 5）。並走が効くのは、差分（2 巡目なら前の巡の fix）が検査に掛からない文言だけの小さな修正のときである。指摘が出て HEAD が動けば、baseline は証拠にならず CPU を使っただけになる。実装・検査・手順を変えた PR の初回のレビューと、既存ロジックを組み替えた fix の後の確認の巡は、指摘が出る見込みの高い巡に数えて並走させない（既存ロジックを組み替えた fix の後の確認の巡と並走させたゲートは、実測した 2 回ともその巡の指摘で途中で止めた。本テンプレートのソースリポジトリの観測台帳 OBS-613）。回す場合も、baseline の結果を待ってからレビューを起動しない（1 周分の待ちがレビューの前に直列に積まれる）。並走させるのは既定（高速）モードのゲートだけで、`FF_RUN_ALL_FULL=1` の全件モードは並走させない（CPU を奪い合ってレビューレーンが上限時間に当たる。出典は本テンプレートのソースリポジトリの観測台帳 OBS-215）。定期全件の安全網と差分被覆（`COVERS_DIFF` または PR CI）を持つプロジェクトの Tier 1 局所変更では、baseline および終端後の最終ゲートも変更ベースの部分ゲートを既定にでき、実行基盤の契約面の変更は自動で全件へ倒す（[workflow-principles.md](./workflow-principles.md)「検証強度のリスク層別化（3 層モデル）」）。

baseline を回す場合は、元の作業ツリーを離れて **PR HEAD へ detach した一時 worktree** で回す（`guard-gate-in-flight` は worktree 単位でロックするため、元の作業ツリーは baseline 完走を待たず、全レビュー終端後すぐ修正に着手でき、非 `.sh` 変更の `/pre-commit-check` と commit も即座に進められる。ff-dev-toolkit を含む `.sh` の修正で `/pre-commit-check` の固定表（種別 J）が呼ぶ `bash plugins/ff-dev-toolkit/tests/run-all/verify.sh` も、baseline の完走を待たずに回して commit へ進める — ランナーの自己検証は観測を自分の系譜へ閉じ、ゲート間の排他へ参加しない。同じマシンで 1 本に限るのは全件ゲート・公開検査・リリースのあいだで、ランナーの自己検証は数えない）:

1. **作成先**: ignore 済みまたはリポジトリ外（既定は `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/<Issue番号>/baseline-wt`）へ `git worktree add --detach <path> HEAD` で一時 worktree を作る
2. **依存**: 当該プロジェクトに依存導入（このリポジトリでは `mcp/package.json` がある場合 `npm ci --prefix <path>/plugins/ff-dev-toolkit/mcp`）が要るため、起動前に一時 worktree 側で済ませる
3. **起動**: 他セッションのゲート・`public-layout`・リリースと重なっても手作業で待たず、`FF_RUN_ALL_WAIT=1 bash <path>/plugins/ff-dev-toolkit/tests/run-all.sh`（上限は `FF_RUN_ALL_WAIT_MAX_SECONDS`、既定 3600 秒）で自動待機付き起動にする
4. **合流と最終ゲート**: 両方が終端したら、baseline の赤とレビュー指摘を **1 つの fix commit に束ね**（非 `.sh` の指摘を先行 commit 済みのあとに baseline の赤が見つかった場合は、未 push ならその commit へまとめるか追加の fix commit で回収する）、その後に下の「重い検証ゲート」を 1 回回す。fix commit や base の取り込みで HEAD が動いたら、baseline が緑でも**最終ゲートは省かない** — baseline は動く前のツリーの実測で、最終ゲートを代替しない
5. **指摘 0 件かつ HEAD 不変の再利用と後始末**: 指摘 0 件で HEAD が baseline の時点から動いておらず、baseline が緑なら、`BASELINE_GD="$(git -C <path> rev-parse --absolute-git-dir)"` の配下 `"$BASELINE_GD/ff-dev-toolkit/gate-record"` を退避または直接 `finish.sh precheck <PR> --gate-record <path>` へ渡してから、下の「指摘 0 件でも終端後に 1 回」を兼ねる（同一スナップショットの重複実行はしない）。後始末は、baseline 終了後に `git worktree remove <path>`（未追跡の依存ディレクトリが残る場合は `--force`）と一時ディレクトリの削除で行う

ここでの baseline はレビューと並走させるゲートを指し、下の段落の「実装直後のベースライン計測」（変更前後の比較）とは別である。baseline を回している作業ツリー自身には走行中に入力編集や commit を混ぜない（「長時間の読み取りゲートにも凍結を適用する」）。レビューを同じ作業ツリーで回している間の制限と抜け道は、上の段落および [multi-review の「レビュー待ち時間の使い方」](../../../skills/multi-review/SKILL.md#レビュー待ち時間の使い方) に従う。

**凍結中にやる準備作業はレビュー起動の前に列挙し、起動と同じターンで着手する**: 起動コマンドを出す前に、作業ツリーを触らない準備作業（PR 本文・完了報告の下書きを `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下の固有ディレクトリへ、`/close-issue` の材料として `gh issue view` で Issue 本文と AC を取得、参照文書の確認）を書き出し、起動と同じメッセージの並列 tool call で始める。起動してから次のターンで考え始めると、完了通知を待つだけの状況報告ターンが残る（導入先の観測台帳で 12 回の再発を実測）。列挙した作業が尽きたら、状況報告だけのターンを重ねずに Monitor を armed して停止し、完了通知で再開する（`sleep` や自作の待機ループは代わりにならない）。この手当ては空転の中身を減らすもので、待ちのターンを 0 にはしない。凍結中に許される作業の範囲と通る書き込み先は [multi-review の「レビュー待ち時間の使い方」](../../../skills/multi-review/SKILL.md#レビュー待ち時間の使い方) を正本とする。

**終端とは応答・失敗・タイムアウトのいずれかに達すること**であり、「そろそろ終わっただろう」という体感ではない。応答しないエージェントを無期限に待って凍結が明けない状態を避けるため、打ち切る判断はしてよい。ただし打ち切ったエージェントは**「指摘なし」ではなく「未確認」として数える**。レビューエージェントの応答は遅れて届くことがあり、終端が揃う前に直し始めると次が起きる（本ツールキットの開発時に実測した 1 回の事故で、以下 3 つが同時に起きた）:

1. **行番号の基準がエージェントごとにずれる** — 起動した 4 エージェント全員が「レビュー中にファイルが変わった」と報告し、どのスナップショット基準の行番号かを断り書きする状態になった
2. **解消済みの指摘が返る** — うち 3 本が「レビュー中に既に解消された指摘」を明示的に列挙し、オーケストレータは届いた指摘ごとに「これは既に直したものか」を突き合わせるコストを払った
3. **編集の中間状態がレビュー対象になる** — 一時的にしか存在しない壊れた状態（`set -u` 下の未定義変数）が読まれ、実在しない欠陥として報告された

**凍結の対象は追跡ファイルと未追跡ファイル**。ただしレビュー結果の出力先（`--output-dir` 配下。既定は `.review-results/`）へ成果物が書かれることは凍結違反にあたらない — レビューの実行そのものがそこへ書くため、含めると正常な実行が毎回違反になる。機械側も同じ出力先を pathspec で監視から外している（**`.gitignore` 済みかどうかとは別の除外**であり、利用者のリポジトリが出力先を ignore しているとは限らない）。

**機械的強制の有無は経路で違う**: `multi-review`（`multi-agent.sh` 経由）は起動時にレビュー対象 diff を固定したうえで、実行の**前後のスナップショット差**でリポジトリの変化を検知し、動いていれば結果を DISCARDED にして統合レポートを生成しない。ただし前後の差で見る以上、**途中で変更して元へ戻した場合と `.gitignore` 済みパスへの書き込みは見えない**（機構は凍結の代わりにはならない）。一方**ホストのサブエージェント（Review Toolkit 等）にはこの検査自体が無く、この手順だけが防御になる**（worktree 隔離を使わずに起動した場合。隔離起動の既定は後述）。上の実測はサブエージェント経路で起きている。ただし ff-dev-toolkit を導入した環境では、**非隔離で起動したレビュー用サブエージェントに対して機械側の層が 1 枚入る** — 起動ごとに走行中レーンが 1 本開き、**起動した全レーンが終端するまで**、親の編集系ツールと git の書き込みコマンドが抜け道付き deny で止まる（1 本のレビュアーが返ってきただけでは解けない）。これは結果を DISCARDED にする検査の代わりではなく、この手順を機械的にも支える層である。レーンを取らない範囲 — 隔離起動・ガードの名簿に無い subagent・hook を opt-out している間 — では、従来どおり手順だけが防御になる。

**どうしても並行したい場合**は、レビュー対象を起動時の commit SHA へ固定し、作業ツリーではなく `git diff <SHA>` / `git show <SHA>:<path>` を読ませる形にする。ただしこれは緩和であって凍結の代替ではない — エージェントがパス指定でファイルを読む限り作業ツリーの実体を見るため、プロンプトの diff を固定しても「エージェントが読んだファイル」までは守れない（`multi-agent.sh` が diff 固定とは別にリビジョン検証を持つのはこのため）。

**ホストの `Agent` 呼び出しが worktree 隔離を提供する場合、レビュー用サブエージェントは `isolation: "worktree"` を既定として起動する（pr-review-toolkit 系レビュアーの起動も同じ）**: 隔離したレビュアーはリポジトリの隔離チェックアウト（起動時点のコミット済みリビジョンの clean checkout。**親の未コミット編集・未追跡ファイルは含まれない** — `git worktree add` の実測: 元ツリーの追跡ファイルへの未コミット変更は新しい worktree の同ファイルに現れない）を読むため、親と作業ツリーを共有しない。したがって**レビュー対象は隔離起動の前に commit しておく**（対象 SHA を含む状態で起動する。未コミットのまま起動すると、レビュアーは対象を含まない古いスナップショットを黙って読み、指摘の基準がずれる）。**隔離して起動したレビュアーに対しては、上の凍結（並走中は編集しない）は適用されない** — 凍結は同じ作業ツリーを共有していることが前提の規定であり、隔離すればレビュー並走中も実装を継続できる。並走中に編集した場合は、終端後に指摘と現在の実装を突き合わせ、指摘対象の箇所が既に変わっていれば読み直してから対応する（必要なら該当観点のみ再レビュー）。隔離のコストは worktree 作成の 200〜500ms とディスク消費で、1 レビューあたり数分〜十数分の待機（実測 8 分）と釣り合う。とりわけ変異注入を設計に持つレビュアー（pr-review-toolkit の code-reviewer / silent-failure-hunter / pr-test-analyzer）は「変異注入 → 実行 → `git checkout --` で復元」を繰り返すため、read-only 指示が効かなかった場合、同じ作業ツリーで起動すると未コミットの編集ごと巻き戻される — 隔離はこの巻き戻しを構造的に防ぐ。隔離したレビュアーに suite・ゲートを実走させる場合は、起動プロンプトへ [worktree 委譲の依存プリフライト](./multi-cli-agent-orchestration.md#worktree-委譲の依存プリフライト) の一文（依存インストールのコマンドを実値で）も載せる — 隔離チェックアウトは tracked ファイルしか持たず、依存を要求する suite が環境都合で崩れるため。隔離は read-only 起動規定の代替ではなく重ね掛けである（read-only 指示が守られなかったとき — 変異注入の復元漏れ等 — に親のツリーが被害を受けない独立の防御線になる）。なおこれは実行前後のリビジョン検証（検出側の対策）とは別の対策であり矛盾しない — 検出は並走編集を fail-loud にするだけで、レビュー中に編集できない待ち時間は解消しない。隔離を提供しないホスト・経路（`multi-review` が外部 CLI を同一ツリーで実行する経路を含む）では、従来どおり上の凍結を全エージェントの終端まで守る。

**レビュー / fix のレーンを起動する前にホストの load average を実測し、閾値（論理コア数 × 10）を超えていれば 1 本ずつ起こすか起動を待つ**: 高負荷のまま並列に起こすと子が無進捗で stall して失敗する（負荷源は並行セッションのゲートでもよい）。`multi-review` / `multi-agent.sh` 経由の外部 CLI レーンはスクリプトが起動直前に自分で判定して逐次へ倒すので、ホストが実測するのは Agent / Task ツールでサブエージェントを直接起こす経路（pr-review-toolkit 系レビュアー・fix レーン）である。閾値の根拠・実測方法・係数の変更は [レーン起動前の負荷判定](./multi-cli-review-orchestration.md#lane-load-gate) が正本（ここへ複製しない）。

凍結が明けたことはオーケストレータが検証を実行してよい下限であり、全件・ビルドの重いゲートを fix commit の前に回す許可ではない。開始時点は次の段落。

**重い検証ゲート（全件テスト・ビルドを伴う検証）は、全レビュー終端のあと、指摘があれば 1 つの fix commit へ束ねてから 1 回回す。指摘 0 件でも終端後に 1 回回す（fix commit が無いことは免除ではない。ただし同じ head へ並走させた baseline が緑のまま HEAD が動いていなければ、それが終端後の 1 回を兼ねる — 上の段落）。** レビュー前に回しても、指摘対応で同じファイルが書き換わるので結果は無効になる。実装直後のベースライン計測（変更前後の比較が必要な場合）はレビュー前で正しい — 結果は後から無効化されない。同一スナップショットでの重複実行はしない。「1 回」は失敗後の再実行を禁じる意味ではない。ゲートが失敗してツリーを直したら、直したスナップショットで再実行し、最新の成功だけを合格証拠にする。

**ゲートが赤で終わったら、通しを回し直す前に、落ちた suite だけを緑にする。** 順は「直す → 落ちた suite だけを名指しで回して緑を確かめる → コミット → 通しを 1 回」。直しきれていないまま通しを回し直すと、赤の確認のためにもう 1 周（十数分）を払う。ff-dev-toolkit の `run-all.sh` は、赤の回のサマリーで `✗ failed:` の後に、落ちた suite の verify.sh を絶対パスで並べた再実行コマンドを出すので、それをそのまま使う（名指し実行は suite 名を受けない）。名指しの実行は部分実行として記録され、マージ直前の照合では合格の証拠にならない — 通しの 1 回は省かない。

**赤が鮮度（base の先行）だけで説明できた回は、全件モードへ上げて回し直さない。** 走行中に base が進み、鮮度を見る suite だけが赤になった回である。ff-dev-toolkit では、ゲートの記録の `STALE_ONLY_FAILED` にその suite 名が入り、`run-all.sh` のサマリーと `finish.sh precheck` の `FRESH_REASON` もそう名指す。base を取り込み、赤だった suite だけを名指しで回し直して緑を確かめる。その先はプロジェクトで分かれる。

- **PR の checks がマージ前のゲートを担うプロジェクト**: 取り込んだ HEAD を push し、その SHA の checks が全件成功したらマージへ進める（`FRESH_ACTION` の案内）。取り込む前の HEAD の checks の成功は根拠にしない。リリース前の PR と実行基盤の契約面を変えた PR は、checks があってもこの省略を使わず、取り込んだ HEAD で通しのゲートを 1 回回す（`/close-issue` の鮮度照合が部分実行の記録を受けない条件と同じ）
- **PR に checks の無いプロジェクト**: 名指しの再実行は部分実行の記録になり、precheck が `RERUN_FULL_GATE=yes` を返す。取り込んだ HEAD で、通常 PR と同じ指定のゲートを 1 回回す（ff-dev-toolkit では変更ベースの部分ゲート `FF_RUN_ALL_CHANGED=1`。`run-all.sh` のサマリーもこの指定で案内する）。`FF_RUN_ALL_FULL=1` は足さない。実行基盤の契約面に触れた PR は、同じ指定でランナーが自動で全件へ倒す

時間予算の赤など、鮮度以外の赤が混ざった回は鮮度だけに数えない。

本段落と、ステップ4の「新規ファイルを追加した回は、これから回すゲートの直前に commit する」には機械ガードがある: `run-all.sh` は未コミットの変更がある作業ツリーでは suite を回さずに止まる。判定の詳細・確認不能時の扱い・オプトアウトは `docs/04-quality/TESTING.md` の起動ガード節を正本とする（散文と二重に書かない）。

#### 自動レビューbotの完了確認

**PRで自動レビューbotが有効な場合は、fix commitと最終の重いゲートの前に完了を確認する。** セルフレビュー開始時に、push済みの対象PR・head SHA・bot名・確認開始時刻を記録する。無効・禁止と確認できたrepoは待機しない。確認根拠には、repoの入口規範での明示的な禁止や、取得できた連携設定の無効状態を使う。過去PRでbotの投稿が見つからないことだけでは無効と判定しない。有効性を取得できない回は無効と推測せず、未確認として下記の上限・記録へ進む。この手順はbotを新たに起動する許可ではなく、`@codex review`等の依頼を要求しない。

- **完了は、検証済みのbot固有の完了シグナルと対象head SHAの一致を確認した場合だけとする。** 例えばCodex connectorのbot自身のサマリーでは、`codex-review-state:v1`の`code_review.status=completed`と`code_review.commit_sha`を対象の完全なSHAへ照合できる。対象レビュー種別を先に固定し、複数種別が必須なら全ての完了と対象SHAを確認する。code_reviewの完了をsecurity_reviewの完了へ読み替えない。これは観測できた形式の例であり、汎用APIや将来の形式を保証しない。bot以外が引用した同じ文面、未知の形式、必要項目不足、古いHEADは完了の根拠にしない。スレッド1件・スレッド0件・👍単独を完了や指摘なしへ読み替えない。
- **総待機上限は確認開始から10分とし、再取得やfix pushで延長しない。** セルフレビューと並行して確認でき、セルフレビュー終了時に上限を過ぎていればその時点で打ち切る。通信・認証・必要項目の取得不能も未確認として打ち切る。完了を確認できた回は到着済みの指摘を読み、上限超過・取得不能の回も取得できた指摘を読む。上限超過を指摘なしへ変換しない。
- **完了確認または打ち切り後に、到着済み指摘を同じfix commitへ集約し、必要な部分再検証の後に最終ゲートを回す。** 指摘0件でも最終ゲートは省かない。最初の対象HEADについての集約待機をfix pushごとに繰り返す無限連鎖は作らない。待機・再取得はホストの通知や上限付きの読取機能を使い、長いblocking sleepや無限pollを作らない。
- **未確認のまま進む場合は、対象PR・head SHA・bot名・確認時刻・経過時間・理由をPRへ記録する。** 状態は「未確認（上限超過／取得不能／形式未対応／対象不一致／有効性不明）」とし、「レビュー完了」「指摘なし」と報告しない。ghまたは必要な能力を持つGitHub MCPで読み書きし、PR記録は原文の構造化引数またはbody-fileで反映してfresh後読する。
- **早期の完了確認はマージ直前のprecheckを代替しない。** `finish.sh precheck`のchecks待機後の全レビュースレッド取得・未返信停止・鮮度照合は維持し、取得不能は従来どおり停止する。後から届いた指摘で追加修正した場合も、必要な再検証を免除しない。precheck自体へbot待機器を追加する手順ではない。

#### 長時間の読み取りゲートにも凍結を適用する

ここでの「読み取り」はゲートが作業ツリーを入力として読むことであり、レビュー待ちにテストを回してよいという意味ではない。

レビューエージェントを起動していなくても、作業ツリーを読む長時間ゲート（`run-all.sh` などのテストランナー、静的解析、ビルド検証）の開始からプロセスの終了確認まで、親・別セッションとも入力を編集しない。バックグラウンド実行中も同じで、ファイル作成・別のビルドやテスト・checkout / commit / rebase など、入力を変えうる操作を並走させない。ゲート自身が所定のログ・一時領域・ビルド出力へ書くことは対象外だが、その出力を別処理が書き換えることや、入力ソースの自動修正は免除しない。タイムアウトや中断後も、子プロセスを含む終了を確認してから凍結を解除する。

**実行中に入力が変わった結果は、緑でも証拠に使わず破棄し、変更を終えてから再実行する。** レビュー指摘の修正が走行中の全件ゲートに届いたときは、ゲートが終わるまで編集を下書きのまま保つか、編集の前にゲートを止める。途中で元へ戻した場合も同じで、開始・終了時の SHA 一致だけでは無変更を証明できない。長時間ゲートを background へ回すコマンドは、状態を変える短い検証・修正コマンドと連結しない。**状態を変える複数行の手順は `bash -e <<'EOF' … EOF` の形で Bash ツールへ渡し、プロンプト等の特殊文字（バッククォート・`$VAR`・条件展開）を含む文字列はヒアドキュメントで一時ファイルに書いてから渡す。** 対話シェルが zsh だと複数行スクリプト中の `$VAR` 展開や `set -e` の停止が bash と異なる挙動になり、無言に欠落・空振りする（出典は本テンプレートのソースリポジトリの観測台帳 OBS-092）。

待ち方は次の「長時間ゲートの進捗表示」で選ぶ。

#### 長時間ゲートの進捗表示

親が push・全件 suite・ビルド等を待つときは、ホスト名ではなく当該セッションのツール能力を確認する。**利用者へ生出力を表示する起動手段・同じ実行を再観測する手段・対象処理の終了状態と終了コードを取得する手段**の 3 つが確認できれば、Terminal パネルでの実行を既定にする。実際に提供されている場合の `run_in_terminal` / `read_terminal` が一例である。画面があるだけでは足りない。未確認の引数や別種の session ID の互換性、毎回新規タブになることを仮定しない。タブ命名機能も確認できる場合だけ PR 番号・ゲート名を付ける。

**対象コマンドはパイプ無しで起動し、生出力を表示する。** 全出力をファイルへリダイレクトしただけではパネルが無音になる。`read_terminal` 等では元の実行を最後まで追い、対象処理の終了コードを確認する。ログ閲覧・`tail -F`・viewer・ラッパー自身の終了コードや、ログの `To https://github.com`・段開始行はゲート成功の証拠にしない。終了コード不明は未確認と記録する。

能力が無い、または未確認なら従来のログ付き実行と完了通知で待つ。background 完了を待つときは、foreground の `sleep` や自作の待機ループで待たず、Monitor（無ければ `until` ループの background bash）を armed してから停止し、完了通知で再開する。通知も対象処理の rc を返す実行から受け、表示処理の成功と取り違えない。

**既存の background 実行を見せるときは、その実行のログを Terminal で閲覧するだけにし、ゲートを二重起動しない。** 元の handle / PID / ログを引き継いで観測する。Ctrl-C・タブを閉じる操作・観測 timeout は終了の証明ではなく、中断後も子を含む終了確認まで入力凍結を維持する。この表示分岐は委譲先の明示 timeout・foreground 契約を上書きしない。レビュー中の baseline 例外と最終ゲートの開始順序も変えない。

入口文書の旧 background 固定規定は `/workflow-doctor` の検査 12 で点検できる。呼出側が上の能力を確認した場合だけ `--terminal-capability available` を渡す。`unavailable` と既定の `unknown` は理由付き未検査であり、適合 OK ではない。

#### 長時間ゲートの開始前に並行マージの静止を確認する

最終ゲート（変更ベースの部分ゲートでも全件でも 10 分規模）や公開同期 1 周（`.claude/skills/sync-dev-toolkit` の手順 0b 以降、1〜3 時間）を開始する直前に、`gh pr list --state open` と直近マージ間隔（`gh pr list --state merged --limit 5 --json mergedAt`）で並行マージが静止しているかを確認する。**静止**とは、直近マージからの経過時間がこれから回すゲートの所要時間（全件ゲートなら 10 分規模、公開同期 1 周なら 1〜3 時間）以上あり、かつ open PR に CI green + MERGEABLE で即マージ待ちのものが無い状態を指す。ゲート実行中に develop が前進すると、入力が変わった時点で上の凍結違反になり、`changelog-fragments` の base 追随チェックや `shared-version-convergence` が赤化して rebase + 再ゲートの 1 巡を払う。**並行マージ主体が複数のとき（自セッション以外にもマージしているセッションがいるとき）だけ収束しない**ため、静止していなければマージを逐次化するよう先に依頼する（自セッションのみが直列にマージしている場合は、都度 rebase すれば収束するため逐次化の依頼は不要）。ただし rebase はゲートの終了（結果破棄を含む）後に行う。実行中には行わない — 同じステップの凍結規定（[長時間の読み取りゲートにも凍結を適用する](#長時間の読み取りゲートにも凍結を適用する)：ゲート中は checkout / commit / rebase を並走させず、実行中に入力が変わった結果は破棄する）と衝突するため。

**並行マージの静止確認と並べて、同じ作業ツリーで動く並行セッションの実測も行う**（出典は本テンプレートのソースリポジトリの観測台帳 OBS-014）: `git status --porcelain --untracked-files=all`（未追跡ファイルを含む）と `git worktree list --porcelain`、`git branch --show-current` で、別セッションが同じ作業ツリーへ untracked ファイルを書き込んでいないか・別ブランチへ checkout していないかを確認する。並行マージの静止（develop の前進）とは別軸の実測で、`gh pr list` は同じ作業ツリーを共有する他セッションの存在を教えない。検出したら削除せず、パス・clean/dirty・最終更新を報告して着手を見送る（処分はユーザー判断。手順の詳細は `.claude/skills/sync-dev-toolkit/SKILL.md` 手順 0a）。

並行 SubAgent 運用（親が直列マージし、SubAgent が実装・単体検証を分担する構成）では、全件ゲートは親が直列で回し、SubAgent 側の検証（単体 suite・ビルド確認等）は**親のマージ完了後**、または**親がマージを止めている窓**で回す。親がマージを進めながら SubAgent に単体検証やゲートを回させると、入力が実行中に前進し続けて上記の赤化を繰り返す。

それでも赤化した場合は、rebase 後に影響範囲で対処を決める。取り込んだ base の変更が自 PR の検査対象と無関係な docs / claim だけなら、staleness 系の影響 suite（`changelog-fragments` / `shared-version-convergence` 等）と claim の再実測で足りる。ただし、それがマージの根拠になるのは PR の checks で裏付けられるプロジェクトに限る。checks の無いプロジェクトは、[セルフレビューの実行方法](#セルフレビューの実行方法)の「赤が鮮度だけで説明できた回」のとおり、通常 PR と同じモードのゲートを 1 回回す。自 PR の検査対象に影響する変更（同じファイル・同じ suite の対象範囲）を取り込んだなら、全件再実行が要る。

この段は「いつ長時間ゲートを始めるか」の前提条件であり、上の「重い検証ゲートは終端後に 1 回」という回数規定を変えるものではない。なお同じマシンで先行の全件ゲート・`public-layout/verify.sh`・リリース（`scripts/release-dev-toolkit.sh` によるゲート後の `develop` 追従 push まで）が動いているときは、`FF_RUN_ALL_WAIT=1`（上限は `FF_RUN_ALL_WAIT_MAX_SECONDS`、既定 3600 秒）で自動待機でき、待機中のプロセス同士は互いに並走へ数えない。

#### 凍結解除後、レビュー結果へ着手する前に base を取り直す

**全レビューの終了を確認（既に動いているベースラインや残りゲートがあればそれも終了） → [自動レビューbotの完了確認](#自動レビューbotの完了確認)または上限で打ち切り → 最新 base を fetch して比較 → 必要なら rebase / merge → 指摘対象を読み直す → 指摘があれば修正を1つの fix commit へ束ねる → その後に全件/ビルドの重いゲートを 1 回（指摘 0 件でも終端後に 1 回。同じ head へ並走させた baseline が緑のまま HEAD が動いていなければ、それが終端後の 1 回を兼ねる — ステップ6「PR 作成直後に、同じ head SHA に対する baseline ゲートを…（任意）」の手順 5）**、の順に行う。具体的な fetch・乖離測定と取り込み方法は [検証・レビュー前の base 追随確認](#検証レビュー前の-base-追随確認) と [base の取り込みとリベース後の送信](#base-の取り込みとリベース後の送信) を使う。worktree 隔離でレビュアーを起動した場合も、指摘対応の開始トリガーは同じく全レビュアーの終端である（隔離で外れるのは並走中の編集禁止であって、この着手手順ではない）。

レビュー待ちの間に、同一アカウントの別セッションが同じ指摘を解消している場合がある。取り込み後にまだ残る指摘だけを修正し、変更したスナップショットに必要な検証を行う。マージ後に回したレビューの follow-up も同様に、最新 base から新しい作業ブランチを作り直してから着手する（マージ済みブランチや統合ブランチを直接書き換えない）。

**版付き文書・契約面に触れる PR の取り込みの時機**（出典は本テンプレートのソースリポジトリの観測台帳 OBS-277 / OBS-083）: 版付き文書は frontmatter に `version` を持ち `.version-claims/` の claim を要求される `docs/**/*.md`、契約面は導入先へ届く入口と登録面（`AGENTS.md` / `CLAUDE.md`、全件ゲートの suite 登録、公開面の一覧など）を指す。こうした PR は全件ゲートとレビューの窓が長く、その間に develop が進むたびに「取り込み → claim 再生成 → 鮮度系 suite と全件ゲートの再実行」を繰り返しやすい。そこで、**この節の取り直しを develop 取り込みの本番の 1 回にする**。マージ直前ではなくここに置くのは、指摘の修正・claim の再生成・マージ前の最後の全件ゲートを同じ HEAD に揃えるため。

- 途中で取り込むのは次の 3 つに限る: (a) 衝突（GitHub 上の CONFLICTING を含む）の解消、(b) 取り込まないと作業を進められない base 側の変更の取得、(c) 版付き文書を含むコミットを作るとき。(c) は claim validator（`check-version-claims.sh`）が、base が HEAD より先行していると rc=2 の判定不能を返し、commit 前の確認（ff-dev-toolkit のソースリポジトリでは `/pre-commit-check`）がそこで commit へ進ませないため。
- 鮮度系の検査（ff-dev-toolkit のソースリポジトリでは `changelog-fragments` / `shared-version-convergence`）が「base が先行しているため…が成立しません（変更起因の赤ではありません）」で赤になっただけなら、途中では取り込まない。走行中のゲートとレビューは今の HEAD のまま終端まで進め、その赤は変更起因の赤と分けて報告する。
- (c) の回数を減らすため、版付き文書の編集はできるだけ少ないコミットにまとめる。
- この節の取り直しの後は、レビュー指摘の修正・claim の再生成（[ステップ4の claim 照合](#自動テストの実行) の手順）・最終ゲートを、取り込み後の同じ HEAD に揃える。その最終ゲートの走行中にまた develop が進んでも、衝突が無く鮮度系の赤だけなら、ゲートを終端まで走らせてから追加で 1 回だけ取り込み、再実行の範囲は [長時間ゲートの開始前に並行マージの静止を確認する](#長時間ゲートの開始前に並行マージの静止を確認する) の末段の影響範囲判定で決める。その再実行中にもまた進むなら、取り込みを重ねず、同じ節の規定どおり並行マージの逐次化を依頼して静止を待つ。

**AIツールによる対話的レビュー（推奨）**:

```
プロンプト例:
「以下の観点で、今回のコミット内容をレビューしてください：

【制約】read-only で実行します: 編集・ファイル作成・ビルド・テスト実行・
git 書き込み（checkout / commit / push / reset / stash）を禁止します。

1. コーディング規約（docs/MASTER.md、docs/PATTERNS.md）
2. 仕様との整合性（docs/PROJECT.md、docs/ARCHITECTURE.md、docs/DOMAIN.md）
3. テスト充実度（docs/TESTING.md）
4. パフォーマンスとセキュリティ
5. ドキュメント更新の必要性

各観点について、問題点と改善提案を具体的に指摘してください。」
```

#### Review Toolkit（Claude Code サブエージェント）

Claude Codeのpr-review-toolkitサブエージェントを活用した包括的なセルフレビューが可能です：

| サブエージェント        | 役割                       | 主な検出対象                       |
| ----------------------- | -------------------------- | ---------------------------------- |
| `code-reviewer`         | コード品質の包括的レビュー | 設計問題、命名規則違反、コード重複 |
| `silent-failure-hunter` | エラーハンドリング漏れ検出 | 未処理例外、空catch、暗黙的失敗    |
| `type-design-analyzer`  | 型設計の妥当性分析         | any型使用、型の粒度不足            |
| `pr-test-analyzer`      | テスト品質の分析           | カバレッジ不足、エッジケース欠落   |
| `comment-analyzer`      | コメント・ドキュメント品質 | 不正確なコメント、JSDoc欠落        |
| `code-simplifier`       | 複雑度の削減提案           | 長関数、深いネスト                 |

**テスト suite を追加・強化する PR の起動プロンプト定型文（変異実測）**: 対象 PR がテスト suite を追加・強化するものであれば、`pr-test-analyzer`（および `silent-failure-hunter`）の起動プロンプトへ次を定型で含める — 「隔離 worktree（`isolation: "worktree"`）の中で、まず最初の suite 実行の前に依存インストール（プロジェクトの正本のコマンドを実値で書く。例: `npm ci --prefix <worktree>/<パッケージ定義のあるディレクトリ>`）を済ませ、追加・強化した suite に対して自作の変異を 2〜3 種当て（例: アサートの条件を反転 / fixture を単一要素に退化 / 検査対象の 1 行を削除）、suite が赤になるかを実測する。生き残った変異（緑のままだったもの）を指摘として報告する。親の作業ツリーと repo ファイルは編集しない（変異は worktree 内で当てて `git checkout --` で戻す）」。diff を読むだけのクロスモデルレビューは空振りアサート・退化 fixture を 0〜1 件しか拾わないが、変異実測を指示すると毎回複数の生存変異が出た（導入元で 3 PR 連続）。依存インストールをリンクではなくコマンドの実値で書くのは、貼られたプロンプトの中では相対リンクが解決しないためで、規定の正本は [worktree 委譲の依存プリフライト](./multi-cli-agent-orchestration.md#worktree-委譲の依存プリフライト)。依存不足のまま変異を当てると suite が環境都合で赤 / skip になり、変異の生死そのものが測れない。この定型文は上の[セルフレビューの実行方法](#セルフレビューの実行方法)の read-only 起動規定・worktree 隔離規定と矛盾しない — 変異は**隔離 worktree 内でのみ**当てる前提を明記している。この定型文は read-only 起動規定に対する例外を**隔離 worktree の内側に限って**与えるものであり、親の作業ツリー・共有ツリーでは従来どおり read-only を維持する。隔離を提供しないホスト・経路ではこの定型文を使わない（変異実測を省く）。

**主担当以外によるクロスレビュー**（正本の選択ルールで別 CLI を加える回）:

下は Claude が主担当で Codex を選んだ場合の例です。
詳細は [Multi-CLI Review Orchestration](./multi-cli-review-orchestration.md#クロスモデルレビュー推奨パターン) を参照してください。

本書は [同文書の plugin root 前提](./multi-cli-review-orchestration.md#ff-dev-toolkit-plugin-root-prerequisite) とセットで導入します。AI host は読み込み済みplugin情報と `FF_DEV_TOOLKIT_PROJECT_ROOT` を渡し、同節の resolver + guard fence 全体と下のコマンドを1回の Bash tool 呼び出し / shell script body で実行します。

```bash
# Toolkit セルフレビュー後に実行（同梱の multi-review 経由で Codex 観点）
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --mode cross-model --cli codex-cli
```

> **レビュー結果の対応**: 全てのレビュー結果は [PRレビュー対応ポリシー](./review-response-policy.md) に従って対応します。Critical/Warning は確認不要で即対応。失敗シナリオのない「ガード追加」要求は同ポリシーの重大度インフレ抑止により Suggestion 扱い。レビュー→修正ループの上限と停止条件は [fix ループの収束判定と打ち切り](./multi-cli-review-orchestration.md#fix-ループの収束判定と打ち切り) を正とする。
>
> **スクリプトの出自**: `scripts/multi-review.sh` / `scripts/multi-agent.sh` / `scripts/adapters/*` はプラグイン同梱。`scripts/codex-review.sh` は **`multi-agent.sh` へ委譲する薄いシムとして同梱**され、`setup-multi-agent.sh` が消費プロジェクトへ配置する（Issue #406）。`review-common.sh` / `review-prompts.sh` / `claude-review.sh` などの自前ラッパー一式は引き続き**同梱されない**。

**Claude Code + Husky 自動レビュー**:

コミット時に自動でAIレビューを実行するシステムを導入できます。
詳細は [自動コードレビュー](./automated-code-review.md) を参照してください。

**Multi-CLI 分散レビュー**:

複数のAI CLI（レビュー既定は Claude / Codex / Grok の3 CLI。Copilot はオプトイン）を統一的にオーケストレーションする包括的レビューも利用可能です。
詳細は [Multi-CLI Review Orchestration](./multi-cli-review-orchestration.md) を参照してください。

**ベストプラクティス**:

- セルフレビューは15-30分程度で完了させる
- 指摘事項は [Review Response Policy](./review-response-policy.md) に従い、全エージェントの終端後に即座に修正（凍結中は着手しない）
- 問題点は全て記録（ナレッジ蓄積のため）

#### セルフレビュー結果の記録

PR 本文（`gh pr edit --body-file`）にセルフレビュー結果を追記し、レビュワーへ品質保証の証跡を残す。書式は [self-review.md の「セルフレビュー結果の記録」](./self-review.md#セルフレビュー結果の記録) の記録テンプレートに従う。

### ステップ7: レビュー対応（Review）

fix commitと最終ゲートの前に、ステップ6の[自動レビューbotの完了確認](#自動レビューbotの完了確認)を行う。待機対象・上限・未確認時の記録・最終precheckの扱いは同節を正本とする。

レビューの実行は[ステップ6](#ステップ6-セルフレビューpr作成後重要)（PR 作成後）で 1 回だけ行う — 対象は PR の head SHA、担当の選択は正本の[選択ルール](./self-review.md#レビュー担当の選択と利用制限時の継続)に従う。PR 作成前に別途レビューを走らせて PR 作成後にやり直す二重払いはしない（旧 7a の廃止は本テンプレートのソースリポジトリの ADR-053、段の並びは同 ADR-054）。本ステップは、ステップ6 の指摘と届いたレビュー指摘（人間レビュー・PR 上の自動レビュー）への対応（1 つの fix commit へ束ねて push）と、対応後の再確認を扱う。fix commit で差分が動いた範囲の再確認は、下の「統合レポートの確認」末尾の**部分再検証**（修正が影響する観点だけの限定再実行）に従い、担当の選択からやり直す全体再実行はしない。

> 部分再検証でレビュー用サブエージェントを再起動する場合の起動時規定（read-only 起動の禁止事項列挙と、全エージェントが終端に達するまでの作業ツリー凍結）は、ステップ6「セルフレビューの実行方法」を参照。ここで起動するレビューにも同じ規定が適用される。ホストが worktree 隔離を提供する場合のレビュアー起動既定（`isolation: "worktree"`。隔離したレビュアーには凍結が適用されない）も同節が正本。

> **レビュー深度**: 外部 CLI のレーン数は、`${CLAUDE_PLUGIN_ROOT}/scripts/review-route.sh` が決定木の根の答え（`fast` / `full` / `none`）から決め、`multi-review.sh --route` へ渡す（[変更クラス別のレーン数](./multi-cli-review-orchestration.md#モード)）。ネイティブレビューは `review-route.sh` をレーンの起動条件にせず、ホストが経路と根拠を記録する（専用セキュリティゲートの判定には同じスクリプトを 1 回使う。[主担当ホストのネイティブセルフレビュー](./self-review.md#主担当ホストのネイティブセルフレビュー)）。**これは [DEPLOYMENT.md](../DEPLOYMENT.md#主要ステップ) の tier とは別の軸である** — tier が決めるのは段の重さで、こちらが決めるのはレビューの深さ。tier はレビューの本数を減らさない。担当の選び方は[選択ルール](./self-review.md#レビュー担当の選択と利用制限時の継続)（正本）に従う。
>
> **`/assess-impact` との関係**: `/assess-impact` は変更量ではなく波及範囲で影響度（LOW / MEDIUM / HIGH）を評価する。経路の判定とは独立なので、経路が `fast` でも影響度は HIGH になりうる。
>
> **Note**: 旧構成では GitHub Copilot の `@review-router` エージェント（VS Code Copilot Chat）を標準としていたが、Copilot の従量課金化に伴い既定構成から除外した。課金を許容する場合のオプトインとしては引き続き利用可能（[COPILOT_AGENTS.md](../../06-reference/COPILOT_AGENTS.md) 参照）。

#### 統合レポートの確認

レビューは1つの統合レポートに集約されます。判定は 2 層あり、混同しないでください。

**各エージェントの Verdict**（各観点セクション末尾の判定語。出力契約は [REVIEW_AGENT_CREATION_GUIDE.md](../../06-reference/REVIEW_AGENT_CREATION_GUIDE.md)）：

| 判定             | 意味               | 対応               |
| ---------------- | ------------------ | ------------------ |
| `PASS`           | 問題なし           | マージ可能         |
| `NEEDS_WORK`     | 改善推奨の問題あり | 修正後に再レビュー |
| `CRITICAL_BLOCK` | 重大な問題あり     | 必ず修正が必要     |

**統合レポートのマーカー**（オーケストレータがレポート末尾に付与する HTML コメント。エージェントは出力しない。push ゲートはこの**マーカー全文**を固定文字列一致で判定する — [multi-cli-review-orchestration.md](./multi-cli-review-orchestration.md) のゲート例参照）：

| マーカー                    | 意味                                                       | 対応                                             |
| --------------------------- | ---------------------------------------------------------- | ------------------------------------------------ |
| `<!-- CRITICAL_BLOCK -->`   | ブロック観点（セキュリティ・正当性系）の重大な問題あり     | 必ず修正が必要（push ゲートが再発火する）        |
| `<!-- CRITICAL_NONBLOCK -->` | 非ブロック観点（文言・テスト・型設計・簡素化系）の重大な問題あり | 必ず修正が必要（単独ではフルゲート再実行は不要） |

fix 後の再検証を修正が影響する観点だけに限定できる条件（**部分再検証**）と、そのときの統合レポート・マーカーの整合ルールは [multi-cli-review-orchestration.md](./multi-cli-review-orchestration.md#fix-ループの部分再検証--reviewers-限定再実行) を参照。

#### AI支援レビュー対応

編集を始める前に、ステップ6の [凍結解除後、レビュー結果へ着手する前に base を取り直す](#凍結解除後レビュー結果へ着手する前に-base-を取り直す) を実施する。先に fetch と必要な rebase / merge を済ませ、取り込み後も残る指摘を修正する。

**原則**: レビュー指摘には**必ずスレッド形式で返信**し、修正内容を明確にする

#### 重要：レビュワーへのコメント必須

**レビュー指摘を修正したら、必ずレビュワーに対してコメントを残すこと**

レビュワーへのコメントには以下を含める：

1. **感謝の言葉** - 指摘してくれたことへの感謝
2. **修正内容の説明** - 何をどう修正したか
3. **変更箇所の明示** - ファイル名と行番号
4. **再レビュー依頼** - AIレビューツールの場合はコマンドを含める

#### レビュー指摘への対応フロー

```bash
# 1. PR上の指摘コメントを確認
gh pr view ${PR_NUMBER} --comments

# 2. 未解決スレッドを取得
gh api graphql -f query='
query {
  repository(owner: "OWNER", name: "REPO") {
    pullRequest(number: PR_NUMBER) {
      reviewThreads(first: 20) {
        nodes {
          id
          isResolved
          comments(first: 3) {
            nodes {
              author { login }
              body
            }
          }
        }
      }
    }
  }
}'

# 3. 修正実装
# (AIツールで修正)

# 4. コミット＆Push
git add .
git commit -m "fix: レビュー指摘対応 - [具体的な修正内容]

レビュワー: @[reviewer-name]
指摘内容: [指摘の要約]

参照: [ファイル名:行番号]"
git push

# 5. 【重要】スレッドに返信（レビュワー向けコメント）
THREAD_ID="PRRT_xxxxx"
gh api graphql -F body="@[reviewer-name] 様

ご指摘ありがとうございます。修正いたしました。

## 修正内容
- [具体的な修正内容を詳しく説明]
- [なぜその修正方法を選んだかの理由]

## 変更箇所
- [ファイル名:行番号]

## 確認方法
\`\`\`bash
# 修正内容を確認するコマンド（あれば）
\`\`\`

ご確認のほど、よろしくお願いいたします。

/gemini review

🤖 Claude Code" -f query='
mutation($body: String!) {
  addPullRequestReviewThreadReply(input: {
    pullRequestReviewThreadId: "'"$THREAD_ID"'"
    body: $body
  }) {
    comment { id }
  }
}'
```

**AIツール別の再レビューコマンド**:

| AIツール           | コマンド         | 場所             |
| ------------------ | ---------------- | ---------------- |
| Gemini Code Assist | `/gemini review` | 返信の最後に記載 |

> **Note**: GitHub Copilot review（`@githubcopilot review`）は従量課金のため既定構成から除外。オプトイン利用時のみ再レビューを依頼する。

**レビュー対応の原則**:

- 必ずスレッド形式で返信（一般コメントではない）
- レビューが長期化したら、base の変更を定期的に取り込み、PR コメントで状況を報告する
- 修正内容を明確に記載
- ファイル名・行番号を含める
- 再レビューコマンドを忘れずに
- fix commit で実装が Issue の AC の前提を超えた／変えた場合は、その場で Issue 本文の該当 AC を実装に合わせて更新する（変わった理由を 1 行添える）。`/close-issue` は Issue 本文に書かれた AC の文言を基準に照合するため、後回しにすると達成しているのに未達と誤検知される。**ただしこの AC 更新は、下の「レビュー指摘のスコープ判定」で分離が不可能だった場合の事後処理であり、既定の反応ではない** — 前提（設計判断）を変える対応は、そもそも fix commit に入れる前に別 Issue へ分離するのが既定

#### レビュー指摘のスコープ判定（欠陥か前提変更か）

**重大度とスコープ判定は別軸である。** 指摘の重大度（Critical / Warning）は「どれだけ重要か」を表すもので、「**この PR に属するか**」を決めない。[PRレビュー対応ポリシー](./review-response-policy.md) の「Critical / Warning は必ず修正」を適用する前に、その対応が PR のスコープに属するかを判定する。判定基準 — **その PR は今のままで**:

| その PR は今のままで | 判定 | 対応 |
| --- | --- | --- |
| **間違ったものを出荷する** | 欠陥（defect） | PR 内の fix commit で修正（現行どおり） |
| **誰かが望むより狭いものを出荷する** | 前提（design decision）の変更 | **重大度に関わらず別 Issue に切り出し、現行 PR は元のスコープで収束させる** |

後者は本質的に設計判断であり、両論が立つ。PR の fix commit の中で片方の論に決めてしまうと、独立した判断の機会が失われる（実測: PR が宣言した前提を「Warning は必ず修正」に従った fix commit が覆し、その前提を根拠に「訂正不要」と判定されていた記述が偽になった）。

- **PR が明示的に狭めた宣言をしているなら、GWT が全称条件でも覆すのは別 Issue**。Issue の GWT に限定が無いことを「スコープの完遂であって拡大ではない」と読む反論は成り立ちうるが、PR 自身が「広げない」を設計判断として宣言している場合、その判断を覆すこと自体が独立した設計判断になる
- **上の「fix commit で AC の前提を超えた／変えた場合は AC を更新する」との関係**: あちらは「実装が先に進んでしまった後の帳尻合わせ」（事後処理）、こちらは「そうなる前の分岐」。**分離（別 Issue 化）が既定**で、AC 更新による吸収は分離が不可能だった場合の例外として位置づける
- **フォールバック（前提変更が避けられない場合）**: 「間違ったものを出荷する」に該当し、かつ前提の変更が避けられない場合は PR 内で対応してよい。そのときは **この commit で前提を変えたレビュー判定を一巡する** — レビューが「訂正不要」「真のまま」と判定した項目は修正リストに載らないので、判定の根拠文に使われている実装をこの commit で触ったかを確認する。これは既定の反応ではなくフォールバックである
- 切り出した別 Issue は [ワークフロー運用原則 原則2](./workflow-principles.md)（スコープ外発見の三分岐）の Issue 化ルートに乗せる（レビュー指摘だけが重大度ラベルを経由してこの判定を迂回しない、という位置づけ）

#### レビュー対応のベストプラクティス

返信の書式は、上の「レビュー指摘への対応フロー」の手順 5 のひな形を使う。

**悪いコメントの例**: 「修正しました。」「指摘された箇所を直しました。」→ 具体性がなく、レビュワーが再度コードを読む必要がある

**コメント作成のチェックリスト**:

- [ ] 修正内容を具体的に説明
- [ ] 変更ファイルと行番号を明記
- [ ] 修正理由を説明
- [ ] 再レビュー依頼のコマンドを含める
- [ ] 対応が PR の宣言した前提（設計判断）を覆す指摘は、重大度に関わらず別 Issue へ切り出した（§レビュー指摘のスコープ判定）

### ステップ8: マージ（Merge）

**原則**: マージ前に AC 照合ゲートを通し、Squash merge でコミット履歴を整理

マージの前に、AI エージェントへのスラッシュコマンド **`/close-issue <PR番号>`**（ff-dev-toolkit プラグイン提供。シェルコマンドではない点に注意。PR 番号省略時は現在のブランチの PR を自動検出）で AC 照合ゲートを実施する:

- PR の `Closes` 参照と `Refs` 参照から対象 Issue を自動検出し、受け入れ条件（GWT + DoD）を照合
- `Refs` 運用の Issue がある場合、PR タイトル + ブランチ上の全コミットの件名と本文を closing keyword × Issue 参照で検査し、抵触があればマージへ進まずに改題を促す（ステップ5 のタイトル規約の機械チェック）。さらに、実際に渡す `--subject` / `--body` そのものを検査してからマージへ進む
- 達成項目のチェックボックスを `- [x]` に更新 + 完了報告コメントを投稿してからマージへ進む
- 未達 AC は fix commit → 再照合の自動修正ループで解消。実装で解消できない場合（仕様変更の判断が必要など）は停止してユーザーに確認する
- 完了報告に照合時の head SHA（`headRefOid`）が含まれるので、マージ時に `--match-head-commit` へ渡す
- 固定手順（対象 Issue の検出・closing keyword 抵触検査・工数の実測・checks の有無分岐・返信の無いレビュースレッドの列挙・鮮度照合・merge コマンド生成）は同梱の `scripts/finish.sh precheck <PR番号>` が実行し、`MERGE_COMMAND_BEGIN` 〜 `MERGE_COMMAND_END` に出す merge コマンドは gh 経路では書き写さずそのまま実行する（MCP は下の6引数への直接対応）。前提崩れ（PR 不在・`gh` 不通・ゲート実測の記録不在）は非 0 で判定不能を名指しし、復帰手段を出す
- マージ直前に「リモート先端 == ゲート実測対象」を機械照合する（下の鮮度ゲート）。`--match-head-commit` とは守る窓が違う
- プラグイン未導入の環境では同等の手順を `gh` コマンドで手動実施する
- リポジトリが独自のマージラッパー（review state 検証等）を必須とする場合は、既定ブランチ直下へ `.github/ff-merge-wrapper.json`（`{"version":1,"wrapper":"<相対パス>","worktree_required":true,"usage":"...","doc":"..."}`）を置く。ff-dev-toolkit の hook が有効なホストでは、`PreToolUse` の `hooks/guard-merge-wrapper.sh` がリポジトリ外のセッションを含む直接 `gh pr merge`（Claude Code / grok CLI / Google Antigravity の同期済み Bash 経路）および GitHub MCP `merge_pull_request`（Claude Code 経路。Codex / grok / Antigravity の MCP 経路は未実測・対象外で Bash 経路で保護）を実行前に止めてラッパー利用を案内する（Bash の 1 回免除は対象区間先頭の `FF_MERGE_WRAPPER_ACK=1`、MCP は hook プロセス環境の `FF_MERGE_WRAPPER_ACK=1`、全体無効化は `FF_DEV_TOOLKIT_SKIP=merge-wrapper`）

#### マージ前のゲート: PR トリガーの CI がある場合（既定）

既定の形は **PR トリガーの CI（open / synchronize で走る checks）がマージ前のゲートを担う**ことで、
checks の完了と成功がマージの根拠になる（`/close-issue` の手順 7 が `statusCheckRollup` の非空を
確かめてから `gh pr checks --watch --fail-fast` で待つ）。ローカルでは変更に関係する範囲だけを回す
部分ゲートで足り、**全件ゲートを回すのはリリース前（タグ / Release の作成前）と実行基盤の契約面の変更時に
限る**。全件をマージ前の既定にすると、ローカルで数十分の待ちが PR ごとに発生し、しかも実行環境の
差（Linux 限定の方言差など）は手元の全件でも見えない — その差は PR の checks が CI ランナー上で拾う。

`--watch` が非 0 で終わったときは、checks の実値を読み直す。失敗した check があれば名前を示して
止める。失敗がなく未完了なら上限付きで待機をやり直し、通信エラーなどで判定できないまま上限に
達したら「checks の成否は未確定」（rc 2）として止める。通信エラーだけを赤い check と扱わない。

- 部分ゲートの選択が漏れうる依存（字面に現れない参照）は、定期の全件実行（週次 CI など）が拾う
- 実行基盤の契約面（ランナー自身・共有ライブラリ・hook 登録・共有依存・CI 定義など、全検査の
  実行条件になる変更）は部分ゲートでも全件へ倒す。ランナー自身と共有ライブラリは、検証スイートが
  ランナーの自己検証の必須選択と、共有ライブラリの読み込み元の推移的な選択を持つなら外せる（差分から
  検査を選ぶ仕組みそのものの変更は外さない）。文書契約面（入口規範・配布テンプレート・運用仕様
  などの契約文書）だけの変更は全件へ倒さず、部分ゲートへ文書横断検査の束を必ず足して覆う。束が
  検証スイートの登録と 1 つでも食い違う回と、実行基盤の契約面を同時に変えた回は全件へ倒す。何を
  どちらの契約面とし、どの検査を束に入れるかはプロジェクトの検証スイートが定める（境界の正本は
  [workflow-principles.md](./workflow-principles.md)「検証強度のリスク層別化（3 層モデル）」）
- 鮮度照合（下記）が部分ゲートの記録で判定不能（exit 2）を返すのは想定どおりで、checks が全件成功
  していれば全件ゲートの再実行は要らない（報告の `REASON` / `ACTION` は従来どおり残す）。判定不能の
  理由が「汚れた木で測った」「記録が無い」なら、checks が成功していても全件ゲートを回し直す

#### PR トリガーの CI を持たないリポジトリでの checks 待機

PR トリガーの CI を設定していないリポジトリでは、`gh pr checks --watch`
は checks が 1 件も登録されないまま `no checks reported` を返して即終了する。これを **CI 通過とは
みなさない**——checks が 0 件なのは「まだ実行中」ではなく「そもそも実行されていない」状態であり、
`--watch` の即終了は成功でも失敗でもない。同様に `statusCheckRollup` の登録を `until` ループなどで
待つ自作の待機処理も、checks が存在しない repo では対象が現れないため終わらない。

**待機とマージを 1 つのコマンドチェーンに繋がない**。`gh pr checks --watch && gh pr merge ...`
のように直結すると、`no checks reported` で `--watch` が正常終了した瞬間にマージへ進んでしまう。
`/close-issue` の手順 7 が行う `statusCheckRollup` の空配列判定を先に独立したステップとして実行し、
checks が無いと判った場合はローカル全件ゲート + 鮮度照合（下記）だけをマージ根拠にする（定期全件の安全網があり `COVERS_DIFF` が PR の base と一致する変更ベースの部分ゲートを運用しているプロジェクトでは、Tier 1 局所変更と、文書横断検査の束を足して通過した Tier 2a 文書契約面の変更に限り `finish.sh precheck` の `DIFF_COVERED=yes` / `RERUN_FULL_GATE=no` 経路をマージ根拠に含めてよい。Tier 2b 実行基盤の契約面の変更は含めない。境界の正本は [workflow-principles.md](./workflow-principles.md)「検証強度のリスク層別化（3 層モデル）」）。checks が
登録されている場合のみ、その完了と成功を確認してからマージへ進む（Monitor 規定が扱うのは終了条件が
必ず訪れる待機で、ここは待機自体を張らないのが正解）。

#### マージ直前の鮮度ゲート（リモート先端 == ゲート実測対象）

<!-- ff-dev-toolkit-merge-freshness-contract:start -->
ローカルで回した検証スイートの結果は、**その時点の特定コミットに対する実測**である。実測とマージのあいだにリモートが進んでいると、squash merge は**未実測のコミットまで畳み込む**ため、ゲートを回した意味が消える（別セッションが同じブランチへ push している場合のほか、実測対象がマージ済み・削除済みのブランチ上にある場合も起きる。ステップ2 の引き取りの注意を参照）。

`--match-head-commit` が守るのは **AC 照合の後**に追加 push された内容で、**照合より前にリモートが進んでいた場合は守らない**（`headRefOid` はそのドリフトの後に読まれるため、既に進んだ先端がそのまま「照合済み」として通る）。両者は別の窓を塞ぐ。

```bash
# 実測対象は自己申告ではなく記録から取る。記録はゲートの通過時に書かれる
# （プロジェクトの検証スイートから scripts/record-gate-head.sh を呼ぶ）
# 消費側の hook / スイートが record-gate-head.sh を解決するときは sidecar を直接読まず、
# 配置済みシムの `bash scripts/codex-review.sh --print-toolkit-root` を使う
# （multi-cli-review-orchestration.md「消費側の hook / ゲートから toolkit のスクリプトを解決する」）。
# 直下の check-merge-freshness.sh は root 照合ガードの対象なので、こちらは従来どおり
# FF_DEV_TOOLKIT_ROOT の同一行 handoff で呼ぶ（別経路であって置き換えではない）
# 別の checkout（WSL の clone など）で回したゲートの記録を使う回は、--fetch の後へ
# `--record <その記録のパス> --record-from-other-checkout` を足す（下の「別 checkout の記録」を参照）
FRESH_OUT="$(FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/check-merge-freshness.sh" \
  --remote-head "$(gh pr view "${PR_NUMBER}" --json headRefOid --jq .headRefOid)" \
  --fetch)"
FRESH_STATUS=$?

# **終了コードを必ず見る。** 一致は無出力・不一致は stdout へ出るだけなので、
# 出力の有無だけを見ていると不一致のままマージへ進む
case "${FRESH_STATUS}" in
  0) : ;;                                   # 一致。マージへ進む
  1) printf '%s\n' "${FRESH_OUT}" >&2; echo "❌ 取り込んで測り直すこと" >&2; exit 1 ;;
  2) printf '%s\n' "${FRESH_OUT}" ;;        # 判定不能。止めないが報告へ残す
  *) printf '%s\n' "${FRESH_OUT}" >&2; echo "❌ 鮮度照合が成立していない" >&2; exit 2 ;;
esac
```

終了コードの意味: **0 = 一致（無出力）** / **1 = 不一致（マージを止める）** / **2 = 判定不能（止めないが「実測対象を特定できないためマージ前の再実行を推奨」と報告する）** / **3 = 検査不成立（停止する）**。

判定不能には**部分実行の記録**も含まれる。検証スイートを名指し引数で回した回は `STATUS=partial` として記録され、全件緑へは昇格しない — つまり**部分記録は一致していても exit 2** になる。差分を覆う印（`COVERS_DIFF`）が PR の base と一致する部分実行も exit 2 のままである。`finish.sh precheck` だけが、その印を「導入先の判定で差分を覆っている」として全件の再実行を要求しない（リリース前・実行基盤の契約面の変更時は除く。文書契約面だけの変更は、文書横断検査の束を足した部分実行の印で覆える）。マージは止まらないので、報告の `REASON`（何を検証したのか。通った suite 名・ゲート名・実測時刻）と `ACTION`（その範囲で足りるか）を**両方**そのまま完了報告へ載せる。head が一致する `STATUS=unverified` も exit 2 で、理由は「環境起因で未確認」とステップ名、次の一手は環境を直すか PR 本文に記録して判断することで、再実行は案内しない。head が違えば従来どおり exit 1 で止める。

ただし**同じコミットに全件緑の記録が既にあれば、部分実行で上書きされない**（`pass@X` は `partial@X` の上位互換の証拠であり、置き換えは安全側への寄与がゼロの情報の純減になるため。差分を覆う印を付けても同じ）。同一ブランチで全件ゲートを回した後にレビュー対応で名指し suite を 1 本回した、という並びは exit 0 のままである。赤い実行と、環境起因で未確認の記録は同じコミットでも従来どおり前回の緑を無効化する。

部分実行でも、**赤の検査だけを 1 回回し直して全部の合格がそろった記録**（`STATUS=partial` と、回し直した検査名の `RERUN_SUITES`。`MODE` が `fast` か `full`）は一致（exit 0）として扱う。変更ベースの回し直しは `COVERS_DIFF` で読む。ff-dev-toolkit の検査スイートでは、赤の回の最後に出るコマンドで回し直す。検査名は `FRESH_REPORT` に出るので、完了報告に残す。

マージ対象 PR のブランチを checkout して照合する。記録の `BRANCH` が現在の名前付きブランチと異なる場合は、SHA が同一でも別ブランチの記録として `UNDETERMINED` / exit 2 を返す。記録側のブランチ名を含む `REASON` と現在のブランチでの再実測を勧める `ACTION` を報告する。同一ブランチの分岐は従来どおり exit 1 で止める。ブランチ情報不明時と `--measured` 明示時の扱いを含む詳細は `skills/close-issue/SKILL.md` 手順7を参照する。

例外は**別 checkout の記録**（Windows の作業機で全件ゲートを WSL の clone で回した、など）として明示した記録だけで、ブランチ名では判定不能にしない。渡し方は `finish.sh precheck <PR番号> --gate-record <記録のパス>`、直接呼ぶなら `check-merge-freshness.sh --record <記録のパス> --record-from-other-checkout`。ブランチ名の代わりに、記録の `COMMIT` が PR の先端（`headRefOid`）と同じ・`STATUS=pass`（または上の、赤の検査だけを回し直して合格がそろった記録）・`DIRTY=no`・そのコミットが手元に実在することをすべて求め、`COMMIT` が食い違えば exit 1 で止める。読めないパスは検査不成立（exit 3）で、既定の記録へは戻らない。既定の記録先（環境変数で差し替えた記録先を含む）の記録には、従来どおりブランチ名の照合を掛ける。

比較の材料には **API の値（`headRefOid`）を使う**。`git rev-parse origin/<branch>` は前回 fetch 時点のスナップショットなので、fetch を忘れた回・失敗した回に「古い先端 == 古い実測対象」で一致してしまい、いちばん守りたい経路で fail-open する。`--fetch` は関係の分類（祖先か / 未 push か / 分岐か）にだけ使う。

判定不能（exit 2）でマージを止めないのは、記録の仕組みを持たないプロジェクトでは判定不能が常態であり、そこで無条件に止めると検査ごと迂回されるため。**この窓は静かに外れると squash merge に畳み込まれるので、ノイズより見逃しのコストが高い** — 黙って緑を返さないことを最低線として守る。
<!-- ff-dev-toolkit-merge-freshness-contract:end -->

ゲート通過後にマージする。**Issue を閉じてよいか（`Closes` 運用）／open のまま維持するか（`Refs` 運用）でテンプレートを使い分ける**:

**マージ前に `git worktree list` で base / head ブランチの保持を確認する**。`finish.sh precheck` は保持を `git worktree list --porcelain` で実測し、保持されていれば `--delete-branch` を付けず head 削除の本文も埋め込まない `gh pr merge` の 1 コマンドだけを生成する（`DELETE_BRANCH_MODE=separate-cleanup`）。同一リポジトリの非保護 head では `HEAD_DELETE=merge-cleanup` と `DELETE_BRANCH_NOTE` でマージ後の `/merge-cleanup <PR番号>` を案内し、リモート head の削除は `/merge-cleanup` が同じ安全条件（MERGED・same-repo・head OID 照合の `--force-with-lease`・保護ブランチ除外）で実行する。生成コマンドは `--repo` を明示するため、gh v2.102.0 はローカルブランチの切替・削除を行わず、その後始末も `/merge-cleanup` が担当する。**gh 経路は `MERGE_COMMAND_BEGIN` 〜 `MERGE_COMMAND_END` の出力をそのまま実行する**。MCP 経路は下の条件付き例外に従う。他セッションの worktree は削除せず、保持者のパスと状態を報告して処分はユーザー判断に委ねる。

merge 対象は取得済みのホストを含むリポジトリ URL を引用した `--repo` へ固定する。実行時の cwd・`GH_REPO`・`GH_HOST`・gh の既定ホストへ選び直さない。fork / 判定不能の PR は、`separate-cleanup` の回は `HEAD_DELETE=skipped-fork` で削除案内を出さない。head 名が merge-cleanup と同じ保護（`develop` / `main` / `master` / `staging/*` は設定でも外れない。追加分は `FF_MERGE_CLEANUP_PROTECT_BRANCHES` で、未設定時は `release/*`、`none` は追加なし）に当たる回は、worktree の保持に関わらず `--delete-branch` も削除案内も付けない。同一リポジトリの PR では出力が `HEAD_DELETE=skipped-protected` と `HEAD_DELETE_RESULT=skipped-protected` になり、MCP merge 用の削除 script（`scripts/lib/finish-delete-merged-head.sh`）も照会せず同じ結果を rc 0 で返す。fork / 判定不能の PR は `HEAD_DELETE` を変えず（`separate-cleanup` は `skipped-fork`、`delete-branch` 経路は行なし）、`--delete-branch` だけを外す。保護設定が不正な回は precheck が rc 2 で止まり、MERGE_COMMAND を出さない。

| `HEAD_DELETE_RESULT` | MCP merge 用削除 script / 保護 head 判定の結果（いずれも exit 0） |
| --- | --- |
| `deleted` | 期待 OID の ref を lease 付きで削除した |
| `already-missing` | ref は既に存在しない（GitHub の自動削除を含む） |
| `preserved-different-oid` | 同名 ref が別 OID のため削除せず保全した |
| `skipped-protected` | 保護ブランチのため削除していない（ref はそのまま） |

`FF_MERGE_DELETE_SEPARATE=1` の回は worktree の保持を見ず、非保持時も含めて生成コマンドを `gh pr merge` だけにする（`DELETE_BRANCH_MODE=separate-consumer`）。`/merge-cleanup` の削除 push には既定で `SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0` が付き、`FF_DELETE_PUSH_SKIP_HOOKS=0` の回だけこの代入を外す。完了報告には「リモートブランチを削除したか」を merge の成否とは**別項目**で明示する（`/merge-cleanup` のサマリーも同じ項目を出す）。

#### gh 不在時の MCP merge

Closes / Refs とも最初から subject / body 原文を両方保持し、`finish.sh precheck <PR> --subject "$MERGE_SUBJECT" --body "$MERGE_BODY" --github-input /absolute/index.json` に渡す（件名は空不可、本文の明示空文字は可）。gh 経路の生成 block 原文要求は維持する。MCP 経路だけは、同じ最終 precheck の `TARGET_REPO` / 入力 PR / `headRefOid` と元の subject / body を、既存 `merge_pull_request` の `repository_full_name` / `pr_number` / `expected_head_sha` / `commit_title` / `commit_message` に直接渡し、`merge_method` は同じ最終 precheck の `MERGE_METHOD`（`--merge-method` 省略時は `"squash"`）を明示する。origin の完全 URL の host・port と MCP 接続先の一致が確認できなければ停止する（owner/repo だけでは host を表せない）。生成 shell の parse/eval/unquote と tool default/null からの再構成は禁止。Closes の原文が未指定なら、最初の precheck より前に fresh PR title と番号から `<title> (#<PR>)` を件名、fresh PR body 全文を本文として一度だけ確定する。既に明示した原文は変更せず、Refs は2a/2bを通す意図した原文を両方指定する。body が null / 欠落なら空文字へ補わず、明示原文が無ければ停止する。以後は同じ原文を保持し、再取得した PR title/body や tool default/null から merge 引数を作り直さない。Refs の 2a/2b・snapshot・鮮度を迂回しない。checks → 全 thread pages → 別取得 after-threads PR の最終 head を freshness の `--remote-head` と expected SHA に揃える。必須 raw / 能力不足は operation / field / page を示して停止する。

merge 後の fresh PR で `merged=true` と結果 SHA、Issue の Closes=CLOSED / Refs=OPEN を後読し、不一致は復旧・再後読する。MCP merge に削除引数は無い。**merge 成功と fresh merged read-back 後だけ**、同一 repository の head と確認して、merge 前に実体を固定した canonical `scripts/lib/finish-delete-merged-head.sh` を consumer root / head branch / expected OID の3引数で呼ぶ（helper 自身は fork / merge 状態を判定しない）。fork / 不明 / 別 OID は保全し、一致だけ lease 削除、不在は成功とする。一般 ref-delete API で lease を置換しない。helper / Git 不足なら削除未実施とし、merge / delete / cleanup は別状態で報告する。値の取得形・write / read-back は plugin 正本の `/close-issue` と [MCP merge 契約](../../../skills/close-issue/references/merge-gate.md#mcp-merge)を読む。MCP-only live 完走を未実施のまま成功と報告しない。

#### `--delete-branch` の部分失敗の読み方とリモート個別削除

過去の `--repo` を明示しない経路では、**削除対象の head ブランチ自体**が別の worktree（サブエージェント用など）でチェックアウトされている場合に、`gh pr merge --squash --delete-branch` の部分失敗が観測された。その回の出力に残ったのは `failed to delete local branch ... used by worktree at ...` の 1 行だけで、これだけを見るとマージそのものが失敗したように読めるが、**マージとリモートブランチ削除は成功していることがある**（失敗しているのはローカルブランチの削除だけで、マージ・リモート削除は別工程のため影響を受けない）。現在の生成コマンドは `--repo` を明示し、gh v2.102.0 のローカル後処理を行わない。

判定は出力の文言ではなく実測で行う:

1. `gh pr view ${PR_NUMBER} --json state --jq .state` が `MERGED` であること
2. `git ls-remote --exit-code --heads origin '<head ブランチ>'` の**終了コード**を見ること。`2` = ref なし（リモートは削除済み）、`0` = ref あり（残存）。**それ以外の終了コードは「判定不能」で、削除済みと読んではいけない**（通信・認証の失敗でも出力は空になるため、行数だけで判定すると残っているブランチを削除済みと誤認する）

1 と 2 の終了コード `2` を満たせば、この失敗は「マージが失敗した」ことも「リモートにブランチが残っている」ことも意味しない。ローカルブランチ・保持している worktree の後始末は `/merge-cleanup` に任せてよい。

終了コード `0`（残存）のときも `/merge-cleanup <PR番号>` を使う。対象 PR の head OID と一致する ref だけを lease 付きで削除し、同名ブランチの再利用は保全する。照合不能・削除未完了を成功扱いにせず、サマリーの理由から復旧する。

```bash
# /close-issue 完了報告の「照合時の head SHA」を転記する
VERIFIED_HEAD_SHA="<照合時のheadSHA>"

# --- Closes 運用: マージで Issue を閉じてよい場合 ---
# レビュー承認後、Squash mergeでマージ
# --match-head-commit で「AC 照合後に追加 push された未照合内容」の混入を防ぐ
gh pr merge ${PR_NUMBER} \
  --squash \
  --delete-branch \
  --match-head-commit "${VERIFIED_HEAD_SHA}" \
  --body "All checks passed. Merging to develop."
```

```bash
# --- Refs 運用: post-merge 検証が残るため Issue を open のまま維持する場合 ---
# --subject と --body を必ず両方明示する。両方明示した squash メッセージはその 2 つだけで
# 決まり、コミットメッセージは畳み込まれない。片方でも省略すると供給源がリポジトリ設定へ
# 戻り、そこに `fix: #N` が残っていると Issue が閉じる
gh pr merge ${PR_NUMBER} \
  --squash \
  --delete-branch \
  --match-head-commit "${VERIFIED_HEAD_SHA}" \
  --subject "fix: 誤クローズを防ぐ検査を追加する (#${PR_NUMBER})" \
  --body "Refs #${ISSUE_NUM}

All checks passed. post-merge 検証が残るため Issue は open のまま維持する。"
```

**マージ直後の read-back（必須）**: 検査を追加しても実測は省略しない。`/close-issue` の検査は既知の形（closing keyword × Issue 参照）しか見ないため、実際の state だけが最終的な証拠になる。

```bash
# Closes 運用なら CLOSED、Refs 運用なら OPEN であることを実測する
gh issue view "${ISSUE_NUM}" --json state

# 期待と違っていたら即座に復旧する（Refs 運用で閉じてしまった場合）
# gh issue reopen "${ISSUE_NUM}" --comment "post-merge 検証が残るため再 open"
```

**マージの原則**:

- Squash merge推奨（履歴を整理）。develop の履歴を保つ main への release など merge commit が規約の回は、`finish.sh precheck` の全実行へ `--merge-method merge` を足し、生成コマンドの方式を手で書き換えない
- `--delete-branch` でリモートブランチを自動削除
- `Refs` 運用では `--subject` を明示し、`gh issue view --json state` で結果を実測する

### ステップ9: クリーンアップ（Cleanup）

**原則**: ブランチは速やかに削除し、developを最新に更新

**マージ後は必ず `/merge-cleanup <PR番号>` を実行する**（[workflow-principles.md](./workflow-principles.md) のフルオート運用のチェーンに含まれる）。ff-dev-toolkit が提供するコマンドで、下記の手動手順に加えて `[gone]` ブランチ・関連 worktree の削除、リモート取り残しのガード付き自動削除、最終検証までを 1 プロセスで実施する。

```bash
/merge-cleanup 1234
```

`/merge-cleanup` の実体は同梱の `scripts/finish.sh cleanup <PR番号>` で、PR の実在と `gh` の到達を確かめてから `scripts/merge-cleanup.sh` へ委譲する（`--dry-run` で削除対象の一覧だけを見られる。未コミット変更ガードの除外指定 `FF_MERGE_CLEANUP_IGNORE_PATHS` はそのまま届く）。base を別の clean な worktree が保持しているときは、どこから起動してもその worktree の HEAD を動かさない。PR のブランチか detached HEAD にあるメインのチェックアウトから起動した回は、自分を `origin/<base>` の detached HEAD へ切り替えて続ける。保持側を退避するのは `--detach-base-worktree` を付けた回だけ。

**PR 番号は必須**。`delete_branch_on_merge = false` のリポジトリでは `--delete-branch` を付けてもリモートブランチが残るため、PR 番号から head ref を引いて明示削除する。

コマンドが使えない環境（プラグイン未導入など）では以下を手動で実施する。

```bash
# developブランチに戻る
git checkout develop
git pull --ff-only origin develop

# ローカルブランチ削除（リモートは自動削除済み）
git branch -d "feature/${ISSUE_NUM}-user-auth"

# リモートで削除済みの追跡ブランチをローカルから一括削除
git fetch --prune origin

# マージ済みブランチの remote-tracking が残っていないことを確認（出力が空なら完了）
git branch -r --list "origin/feature/${ISSUE_NUM}-user-auth"
```

**ポイント**:

- ブランチは必ず削除（リモート・ローカル両方）。長期間放置されたブランチは定期的に片付け、develop は常にデプロイ可能な状態に保つ
- developを最新に更新してから次の作業へ（`--ff-only` で意図しないマージコミットを防止）
- `--delete-branch` の成功だけで完了扱いにせず、`git branch -r --list` の出力が空であることを確認してから完了報告する
- `/merge-cleanup` が「スキップした削除候補」を報告した場合は、警告文だけで判断せず `git ls-remote --heads origin <branch>` と `git branch --list` の実測で現物を確認する（`gh pr merge --delete-branch` を併用していると、削除済みブランチに対する lease 拒否が偽陽性として出る）
- 未コミット変更が残っている場合、コマンドは中断して分類判断を仰ぐ。`git restore` / `git clean` で勝手に消さない

### ステップ10: ACE ナレッジ体系化（マージ後・条件付き）

**目的**: 開発プロセスで得た知見のうち、原則から推論で導けない固有の事実や取り返しのつかない罠を体系的に整理し、チーム全体で共有可能な資産として蓄積する

**実行タイミング**: マージ後・cleanup 後（`<default-branch>`、または最新 `origin/<default-branch>` の detached HEAD で実行）。**既定チェーン（`/merge-cleanup` → `/retrospective`）では毎 PR 回さず、原則から推論で導けない知見（A〜D で B / C の候補）がある PR だけ**実行する（判定基準の正本は [ace-cycle.md](./ace-cycle.md)）。

ナレッジとして記録する対象・分類体系・記録の書き方・GitHub Discussions への登録手順は [knowledge-management.md](./knowledge-management.md) が正本。あわせて ACE Playbook への構造化した記録を推奨する。手順（Generate → Reflect → Curate）は [ace-cycle.md](./ace-cycle.md) にある。GitHub Discussions は人間向けの物語的な記録、ACE Playbook は AI ツール向けの構造化した知見として使い分ける。

<a id="ace-merge-policy"></a>

#### 運用パターン（マージ方針）

> このセクションが ACE 知見コミットのマージ方針の **SSOT**。ace-cycle.md / `/ace-curate` 手順5 はここを参照する。

**保護判定（必須・直 push を試す前に行う）**: `<default-branch>` に直 push を止める保護があるかを確認する（branch protection API → rulesets API → いずれも判定不能なら既定を試して拒否メッセージで PR 経路へ切替。`/ace-curate` は手順1で最初の編集より前に判定し、保護時は知見ブランチ・判定不能時は detached HEAD へ移ってから書く。判定の規則は `/ace-curate` の references/curate.md の「コミット（手順 5）の規則」）。直 push を止める保護の中身 — classic の PR 必須・必須チェック・push 制限・署名必須・読み取り専用、または rulesets の `pull_request` type — があるときだけ下の既定（直 push）を試みず、chore PR 経路（必須）を使う。force push の禁止だけの classic 保護は `finish.sh knowledge-commit probe` が `classic=protected-no-pr` と出し、rulesets にも `pull_request` type が無ければ `protection=unprotected`（直 push）になる。

**既定（推奨）— `<default-branch>` 直マージ**: 直 push を止める保護の無い `<default-branch>` にのみ適用（force push の禁止だけの保護は対象に含む）。マージ・cleanup 後の `<default-branch>`（または最新 `origin/<default-branch>` の detached HEAD）で `/ace-curate <PR番号>` を実行し、PLAYBOOK.md 追記を **`<default-branch>` に直接 commit + push** する。PLAYBOOK.md は append-only で構造化されており、ID も PRスコープ式（[エントリID規則](../../08-knowledge/PLAYBOOK.md#エントリid規則)）で衝突しないため、ACE 1 サイクル分の小さな知見追加を毎回 PR 化するのは過剰なオーバーヘッド。

**knowledge コミットの書き込み口（共通）**: `/ace-curate` の PLAYBOOK 追記と `/retrospective` の観測台帳（`OBSERVATIONS.md`）追記は、同梱の `scripts/finish.sh knowledge-commit`（`add` → `commit` → `push`。実体は `scripts/knowledge-commit.sh` で、claim の再生成 `add --claim`・保護判定 `probe`・直 push・PR 経由 `pr` も同じ入口が持つ）で commit を作る。同じセッションで両方が書いた回は 1 コミット（`knowledge: ACE-… / OBS-…`）に畳み、片方だけなら従来どおりの件名の単独コミットになる。commit は記録したパス（PLAYBOOK・台帳と各 claim）へ固定し、コードの変更を含めない。commit の直前に検査用の合成 identity（`fixture` / `*@example.invalid`）を止める。`/ace-curate` は既定ではその場で commit し、同じターンで `/retrospective` へ合流したいときに `ACE_DEFER_TO_RETRO=1` を明示した回だけ `add` までで止める（事前注入 hook は毎 PR の `/ace-curate` や `ACE_DEFER_TO_RETRO=1` を前提にしない）。`/retrospective` はモード判定の直後に保留を確かめ、振り返りを実施しない回でも回収する。

**chore PR 経路**: 大人数チーム、または知見内容自体をレビューに残したい場合は任意エスカレーション、**`<default-branch>` に直 push を止める保護がある場合は必須経路**。`<default-branch>` から `chore/ace-from-pr-<PR番号>` ブランチを切り、PLAYBOOK.md 追記を小さい chore PR として PR レビュー → squash merge する（保護判定は `/ace-curate` 手順1、commitlint type 置換の詳細は手順5）。

**まとめて反映する（任意）**: base の前進の多くが知見の反映になるリポジトリは、`docs/08-knowledge/knowledge-delivery.conf` の `mode=batch` で、知見を知見専用ブランチへ書き、`finish.sh knowledge-commit flush` でまとめて反映する形へ切り替えられる。この設定のあいだは上の直 push と chore PR 経路を使わない（書き込み口が base への知見の直接 push と知見 PR を止める）。選び方・流れ・導入先で外れる点の書き方は ace-cycle.md の「反映の時期（マージごと / まとめて）」。

> **ACE-012 との関係（混同しないこと）**: ACE-012 は _うっかり_ feature 作業を `<default-branch>` に直接 push してしまう事故（ブランチ切り替わりの見落とし）を防ぐルール。一方、本セクションの「`<default-branch>` 直マージ」は `knowledge:`（または commitlint type 許容リストにより置換された type）プレフィックス付きの **knowledge 単独コミット**（PLAYBOOK・観測台帳の追記だけを含む。両方を書いた回は上の書き込み口が 1 コミットに畳む）に限定した _意図的・承認済み_ のフローであり、両者は別物。ACE-012 は引き続き有効（deprecated にしない）。

### チェーン末尾: セッション振り返り（/retrospective）

クリーンアップ完了後、チェーンの末尾として `/retrospective` を毎回実行する（既定: `/merge-cleanup` → `/retrospective`。原則から推論で導けない知見［A〜D の B / C］がある PR だけ前に `/ace-curate` を挟む）。ACE がコード・設計のプロジェクト知見を Playbook へ蓄積するのに対し、`/retrospective` はプロセス/ツール/スキルのメタ知見（そのセッションで**実測した**手戻り・無駄時間）から改善提案を最大 3 件出す（該当なしなら「振り返り: 改善候補なし」の 1 行で終了）。起票は既存確認 → 提案 → 対象 repo へ Issue 作成の順で、同一 private 確認済み repo では既定で自動起票し、発行番号を振り返り結果で報告する（`RETROSPECTIVE_FILING=ask` で承認待ち式）。外部・公開・未確認の送り先への書き込みは、完成本文・送信先・公開範囲の承認を得る（正本はスキルの「承認と起票」「外部公開の承認境界」）。提案の提示前に既存知見・既存 Issue との重複を確認し、重複していた提案は新規起票ではなく既存への追記へ切り替える（確認手順の詳細はスキルの「起票前の既存確認」。手順そのものはここへ複製せず参照する）。

観測は起票の前に**作業中リポジトリ**の観測台帳（`docs/08-knowledge/OBSERVATIONS.md`。無ければスキルがテンプレートから作成する）へ蓄積し、同じ観測の再発はエントリの Count +1 に畳む（ツールキット自体の観測は、開発元のリポジトリへ書き込める環境でだけ開発元の台帳へ直接記録し、作業中のリポジトリには書かない）。Issue 起票を提案するのは原則として Count が累計 3 回に到達した再発（または一回でも重大な特急レーン）だけで、起票先は改善対象で分岐する — ツール群（スキル・hook・スクリプト）の改善は到達可能な SSOT（不能なら配布元）、プロジェクト固有のプロセス改善はこのリポジトリ自身。台帳の作成・定型記録は承認不要。Issue の新規起票・既存への追記等は送信境界を先に判定する（詳細はスキルの「観測の記録」「承認と起票」「外部公開の承認境界」。手順そのものはここへ複製せず参照する）。

対応ホストでは UserPromptSubmit で応答前に注入し、Stop hook は実行漏れ時だけ自動継続する。`RETROSPECTIVE_MODE=ask` で実施前確認、`off` で自動発火を無効にできる。起票のスイッチは別で、`RETROSPECTIVE_FILING=ask` は同一 private の範囲も承認待ち式にする。外部公開の承認境界は環境変数で無効にしない。

### 最終出力: 作業のまとめ（振り返りの直後に常時出力）

振り返りブロック（上の 1 行報告または `## セッション振り返り`）の**さらに直後**へ改行し、毎回簡潔な `## 作業のまとめ` を出力する。`RETROSPECTIVE_MODE=off`・ASDD 2.0 の `features.retrospective=false`・例外停止で振り返りを出さないターンでも、`## 作業のまとめ` 自体は省略せず出力する（振り返り検出 hook の行頭一致を壊さないよう、振り返り出力と混ぜず必ず振り返りブロックの後ろに置く）。

必須 3 項目（各項目は箇条書きで簡潔にまとめる）:

1. **完了したこと**: マージ済み PR 番号・主な変更内容を 1〜3 行
2. **Issue の状態**: 今回関わった全 Issue の `CLOSED` / `OPEN` を一覧。`OPEN` のまま残っている Issue がある場合は、**残っている要因**と、**`blocked` ラベル付与およびタイトル先頭 `【xxx待ち】`（日付は `YYYY-MM-DD`）反映の有無**を必ず明記する
3. **次のアクション**: 不要なら「なし」。判断・選択が必要な場合は選択肢を列挙し、**推奨選択肢と理由**を明示する

> **スキル未解決時のフォールバック**: チェーンのスキルが `Unknown skill` で解決できない場合、まず名前を疑う — セッションの利用可能スキル一覧をキーワードで検索して実名を確認し、プレフィックス付き（`<プラグイン名>:<スキル名>`）と無しの両方を試す（両者は別名として共存しうる）。`ListSkills` が返すのは claude.ai 側の別レジストリであり、その空振りを不在の根拠にしない。一覧にも無い場合（インストール済みプラグインが該当スキルの追加より古い）は、プラグインを更新するか、インストール済みプラグインの `skills/<スキル名>/SKILL.md` を直接 Read して手順に従う。それでも解決しない場合は、リポジトリ内の実体（`plugins/<プラグイン名>/skills/<スキル名>/SKILL.md`）とインストール済みプラグインディレクトリの中身を突き合わせる — プラグインが複数ディレクトリへ分割インストールされ、一部スキルが当該セッションのレジストリに載っていないことがある。その場合はリポジトリ側の SKILL.md を読んで手順に従う（スキルが存在しないと結論しない）。

## タスク管理（Task Tracking）

ワークフローの進捗は TodoWrite で管理します。詳細は [ワークフロー運用原則](./workflow-principles.md#タスク管理-todowrite) を参照してください。

**標準チェックリスト**（番号は TodoWrite の項番であって、上の「ステップN」ではない — 1 つの段が複数の項に割れる）:

```
1. [ ] GitHub Issue 作成
2. [ ] feature ブランチ作成
3. [ ] 実装
4. [ ] テスト実行・合格確認
5. [ ] Push + PR 作成
6. [ ] セルフレビュー（PR の head SHA を対象に 1 回。担当は [選択ルール](./self-review.md#レビュー担当の選択と利用制限時の継続) の正本に従う）
7. [ ] レビュー指摘修正・コミット・push（1 fix commit）
8. [ ] 検証ゲート（指摘 0 件でもレビュー終端後に 1 回。リスク層別: 局所変更は差分を覆う部分ゲート、文書契約面は部分ゲート + 文書横断検査の束、実行基盤の契約面・安全網なしは全件）
9. [ ] /close-issue（AC 照合ゲート: チェックボックス - [x] 更新 + 完了報告コメント）
10. [ ] マージ（Squash merge、--match-head-commit 付き）
```

チェックリストの 9（`/close-issue`）を飛ばして 10（マージ）へ進もうとした場合、閉じる Issue の `ff-effort` ブロックに `effort_ai_actual` が未記入なら PreToolUse ガード（ff-dev-toolkit の `hooks/guard-effort-actual.sh`）が `gh pr merge` の実行前に停止する。ブロックが無い Issue と、既に閉じている Issue は対象外。closing keyword で閉じる Issue が取れる PR では本文の `Refs` を見ないので、長命の tracking / Epic Issue を `Refs` で参照する sub-PR は止まらない。本文が `Refs` だけで閉じる集合が空のときは、対象 Issue のコメントにその PR の完了報告（`<!-- close-issue-report:PR-N -->` の N がその PR 番号と一致する印）がある場合だけ、実績が未記入でも止めない。報告が無ければ止め、Issue は閉じない前提で `/close-issue` の実行を案内する。実行する gh pr merge の subject・body・読める body-file（8 KiB 上限）、および GitHub MCP の commit_title / commit_message に closing keyword がある Issue は、報告印があっても閉じる側として実績を求める。実績を書き戻さずに進める判断をしたときは案内どおり対象コマンドの先頭へ `FF_EFFORT_ACTUAL_ACK=1` を付けて再実行する。

## Epic の一括対応（バッチ分割・worktree 並列・直列マージ）

tracking Issue / Epic 配下に多数の sub-issue がぶら下がっていて 1 セッションでまとめて消化するときは、Issue 単位のコアサイクルをそのまま並列に走らせず、次の 4 点で束ねる。実測 4 回（19 / 15 / 24 / 5 sub-issue をいずれも 1 セッションで完遂、意味的競合ゼロ。出典は本テンプレートのソースリポジトリの観測台帳 OBS-038）に基づく手順で、衝突は「起きたら解消する」ではなく**構造的に起こさない**側へ倒す。

1. **バッチは対象ファイル集合が互いに素になるように組む。** 着手前に sub-issue ごとの対象ファイルを列挙し、同一ファイルを触る Issue は同一バッチに入れず、依存として先行バッチのマージ後に開始する。対象が重なる Issue 同士を並列 PR に割ると、rebase で解消できる textual conflict ではなく、同じ節を別々に書き換えた意味的競合になる
2. **実装は worktree 隔離のサブエージェントで並列に行い、レビュー・マージは親が直列に行う。** 全件ゲートも親が直列に回し、委譲先には変更した単体 suite の検証までを担当させる。並列側が触るのは自分の worktree だけなので、マージ順を親が制御すれば衝突が構造的に起きない。親は PR ごとに PR 作成（ステップ5）→ セルフレビュー（ステップ6）→ 全件ゲート → `/close-issue` → マージ（ステップ8）を 1 本ずつ進め、次の PR は直前のマージ後の base へ rebase してから同じ手順に入れる。委譲先の作法は [Multi-CLI Agent Orchestration の「長時間タスクの委譲契約（こまめコミット）」](./multi-cli-agent-orchestration.md#長時間タスクの委譲契約こまめコミット) に従う。worktree の中で単体 suite を回させるなら、起動プロンプトへ [依存プリフライトの一文](./multi-cli-agent-orchestration.md#worktree-委譲の依存プリフライト) も常置する（親が毎回思い出して書く形にしない。省くと最初のテスト実行 1 回分が環境都合の skip / fail で捨てられる）。各サブエージェントの完了報告を受けたら、[委譲先の完了後に残る background 子プロセス](./multi-cli-agent-orchestration.md#委譲先の完了後に残る-background-子プロセス) に従って取り残しを確認して回収する（worktree の回収と同じタイミング。確認しないと気付けない — エージェント一覧・worktree 一覧・未コミット差分はすべて正常に見える）。起動プロンプトへ事実主張を書くときと、受け取った完了報告を Issue コメント・PR 本文・別の委譲プロンプトへ転記するときは、[委譲プロンプトへ載せる事実主張の一次情報確認](./multi-cli-agent-orchestration.md#委譲プロンプトへ載せる事実主張の一次情報確認) に従って渡す前に一次情報で確認する（ホストの Agent / Task ツールで直接起こすサブエージェントも対象。規定はここへ複製しない）。起動プロンプトには [委譲先に長時間コマンドを foreground で待たせる契約](./multi-cli-agent-orchestration.md#委譲先に長時間コマンドを-foreground-で待たせる契約) の文言を実値ごと常置する（「全件ゲートは回さない（親が回す） / 許可された長時間コマンドは合計 600 秒未満の粒度に保ち、Bash ツールの `timeout` へ `600000`（ミリ秒）を明示して foreground で待つ / background 実行オプションを使わない」。全件ゲート（高速モードを含む）および 600 秒を超えうるコマンド連結を委譲先で叩かせるとホストが自動 background 化し、委譲先は完了を追わずに停止する。実値はリンクで代替しない — 貼られたプロンプトの中では相対リンクが解決しない）。worktree の回収は [生存中の委譲先の worktree を回収しない](./multi-cli-agent-orchestration.md#生存中の委譲先の-worktree-を回収しない) に従い、成果の確認と生存判定の実測が揃ってから行う（未コミット差分 0 件を根拠にしない。規定と判定手順はここへ複製しない）。作業ファイルの置き場は [委譲先の作業ファイルを scratchpad の固有の置き場へ分ける](./multi-cli-agent-orchestration.md#委譲先の作業ファイルを-scratchpad-の固有の置き場へ分ける) に従い、作り直しに時間がかかる検証ログ・下書き・指示書は `${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/tmp/` 配下の固有ディレクトリへ分けて直接渡す
3. **Issue 本文が順序制約を持つ場合（Epic の「順序制約」節、「A の完了が B の前提」等）は、それをバッチ境界として採用する。** 制約を無視して並列化すると、同じ節を触る PR 同士が意味的に競合する。順序制約が書かれていない Epic では、1 の列挙で見つけた重なりを Epic 本文へ制約として追記しておくとよい（次に同じ Epic を扱うセッションが同じ列挙をやり直さずに済む）
4. **changelog は fragment 方式（`changelog.d/` への 1 断片追加）にする。** 本体ファイルを直接編集する方式だと、並列マージのたびに同じ箇所で衝突する。断片の集約はリリース準備の側で 1 回だけ行う

**並列マージで残る定型作業**: 先行 PR のマージ後に後続 PR を rebase すると、frontmatter `version` を持つ文書の claim（`.version-claims/`）が stale になり再生成が要る（記録のある 3 回で合計 5 回発生。意味的競合を除けばこれが手戻りのほぼ全部）。**並列側は frontmatter `version` と suite 数の確定値を書かない。** 同じ文書を触る PR 同士が同じ次番号・同じ件数を先取りし、後着側が必ず振り直しになるためで、**仕上げ側が rebase 後に version を `origin/develop` の現在値 +1、suite 数を `tests/run-all.sh` の登録実体から数え直して作り直し、両側の Changelog エントリを保持したうえで claim を再生成する。** 再生成はステップ4の [自動テストの実行](#自動テストの実行) にある claim 照合の手順そのもので、rebase 直後・重いゲートの前に回す。`.version-claims/` を持たないプロジェクトではこの作業は無い。この振り直しは Epic のバッチ運用に限らず、**同じ文書を触る単発 PR が同時に開いているとき**（suite を 1 本足す PR は必ず docs 側の version を触る）にも同じ手順で適用する。

**役割分担の要約**:

| 役割 | 並列 / 直列 | 触るもの |
| ---- | ----------- | -------- |
| 実装（サブエージェント） | 並列（同一バッチ内） | 自分の worktree のみ（単体 suite 検証まで。全件ゲートは回さない） |
| レビュー・AC 照合・マージ（親） | 直列 | 全件ゲートは親が直列に 1 回ずつ回す。PR を 1 本ずつ。次の PR は直前のマージ後の base へ rebase してから。PR ブランチは `git switch --detach origin/<branch>` で扱い（並列側の worktree が同名ブランチを保持していて `git checkout` / `git checkout -B` が失敗する）、push は `HEAD:<branch>` を使う。マージは `--delete-branch` を使わず `gh pr merge <PR番号> --squash` と `git push origin --delete <head>` に分割する（detached HEAD では `--delete-branch` のローカル branch 解決も、PR 番号を省略したときの PR 解決も失敗する。`--match-head-commit` の渡し方を含む全文はステップ8の「base が他 worktree に保持されている場合の分割手順」と同じで、保持されているのが base ではなく PR の head ブランチという違いだけ） |
| バッチ間 | 直列 | 先行バッチのマージ完了を後続バッチの開始条件にする |
| マージ後の ACE ナレッジ体系化（親） | 直列 | PR ごとの `/ace-curate` は PLAYBOOK の frontmatter / claim を共有するため並列にしない（4 回目の実測で直列化） |

### bundle（子を全件 1 PR で束ねる着手単位）

「発見 = 起票」で細かい Issue が増え続けると、レビュー・テスト・マージの固定費が Issue の件数分になり、クローズの速度を細分化の速度が上回る（実測: 導入先の 1 つで open 95 件・直近 2 日で 28 件起票・親無し 32 件）。`bundle` はこれを **1 PR = 1 レビュー・1 テスト** へ戻す着手単位で、`epic` とはラベルで区別する:

| 種別 | ラベル | 意味 | 番号を指定したとき |
| --- | --- | --- | --- |
| カテゴリ Epic | `epic` | 入れ物。配下の bundle が全部閉じたら手で close（従来どおり） | 配下の bundle を提示して止める |
| bundle | `bundle` | 着手単位。1 ブランチ・1 PR・レビュー 1 回 | 子を全件読んで 1 PR |
| 子 | 従来どおり | 証跡（症状・再現コマンド）を持つ細かい Issue。起票時に close せず bundle の sub-issue として残す | 単独では着手しない（bundle 経由） |

- **スコープ外の発見は起票の前に判定する**（`out-of-scope-issue` §1.2〜§3.1）: YAGNI → 同 PR インライン → 既存 bundle へコメント追記 → bundle 単位で新規。親無し・ラベル無しの単独 Issue を作らない
- **起票**: `create-issue --bundle`（+ カテゴリ Epic があれば `--parent <n>`）。子の追加は `--parent <bundle>` で sub-issue にする（紐付けは `scripts/link-sub-issues.sh`）
- **着手**: bundle 番号を指定する。子を全件 `--comments` で読み、1 ブランチで実装し、PR 本文に `Closes #子… Closes #bundle` を列挙する。マージで子と bundle が同時に閉じる（`post-merge:` の印がある子を含む回は、その子と bundle を `Refs` にする。ステップ5「PR タイトルと Issue 参照の規約」）
- **起票後に足された範囲**: 読んだ本文・コメントに、工数ブロックの加算予定行（`effort_ai_planned_added`）へ写っていない AC・作業の追記（`追記分の予定（目安）` のコメントを含む）があれば、実装を始める前に加算予定行を足す。足す先は AC・作業を足した Issue のブロックで、子にブロックがあり子の範囲が増えたなら子へ、そうでなければ bundle 本文へ足す。起票時の予定は書き換えない。作業を部分 PR に分け直す・部分 PR を足すときも、その時点で足す。書式と見積もり方の正本は `create-issue` の references/estimation.md「起票後に範囲を足すときの加算予定」
- **完了**: `/close-issue` は bundle + 子の全件で AC を照合し、`Closes` の欠けを検査する。`/merge-cleanup` と `/ace-curate` へ渡す番号は PR 1 本だけ
- **上の「Epic の一括対応」との違い**: あちらは多数の sub-issue を **PR は 1 子 1 本のまま**並列に消化する手順。bundle は子を **1 本の PR に束ねる**。並列化が要るほど大きいなら Epic の一括対応、レビューを 1 回で済ませたいなら bundle

### Epic と子 Issue の sub-issues 紐付け

棚卸しで GitHub の sub-issues API に親子を載せるときは、`gh api` をその場で組み立てない。`-f sub_issue_id=` は値を常に文字列で送り、integer スキーマで全件 422 になる（本テンプレートのソースリポジトリの観測台帳 OBS-052）。同梱の `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/link-sub-issues.sh" --repo OWNER/REPO <parent> <child>...` を使う。ヘルパは Issue 番号から database ID を解決して `-F` で送り、失敗時は HTTP 本文を出し、1 件目の失敗で止まる。Claude Code では PreToolUse ガード `hooks/guard-sub-issue-id.sh` が `-f sub_issue_id=` / `-f after_id=` / `-f before_id=` に対して実行前に警告（非ブロック）で `-F` とヘルパを案内する。
