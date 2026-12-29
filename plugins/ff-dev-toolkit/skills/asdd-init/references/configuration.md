# ASDD 2.0 共通設定契約

実行対象の `.asdd/config.json` を正本とする。読取はプラグイン内 `scripts/asdd/config.mjs` の `loadConfig(root)` を使い、nullは従来環境、例外は不正設定として扱う。設定なしなら明示的な移行まで既存動作を維持する。

## 設定項目

| キー | 内容 |
| --- | --- |
| `schemaVersion` | `1` |
| `project` | `name`・`purpose`・`owner`。不明な事業情報を補完しない |
| `style` | `citizen` / `developer` |
| `stage` | `poc` / `ongoing` |
| `tools` | `claude` / `codex` から選択 |
| `documents` | `MASTER` 必須。`PROJECT`・`DOMAIN`・`ARCHITECTURE`・`PATTERNS`・`TESTING`・`DEPLOYMENT` は必要なものだけ |
| `features` | `ace`・`retrospective`・`multiReview`・`hooks`・`ci` の各boolean。新規は無効から個別に選ぶ |
| `workflow` | `simple` / `standard` / `strict`。既存の組織ルール・ブランチ保護を緩めない |
| `decisions` | `{topic,status,value,reason}` の配列。statusは `fact` / `agreed` / `proposed` / `unresolved` |
| `github` | 未連携はnull。連携時は `repository` (`owner/repo`)、`recordIssues`、`saveHistory`、`allowedPaths`、`branchPolicy` (`direct` / `pull-request`) |

未合意の提案を決定や必須ゲートへ昇格しない。確定事実と合意を区別し、技術候補は確認日・公式URLと選択／見送り理由をvalue・reasonに残す。認証情報や会話全文を設定に保存しない。

現在の履歴保存はIssueへ成果物のコミットを対応付けるため、`saveHistory=true` には `recordIssues=true` と空でない `allowedPaths` が必要。Issue記録だけなら `recordIssues=true` / `saveHistory=false`、外部記録を行わないなら `github=null` または両方falseとする。Issueを使わない履歴保存は現在の試用版では選択できず、不整合な組合せは設定の検証時点でエラーにする。

## 任意機能と優先範囲

- 2.0設定がある場合、以下のスキルに残る従来の一律フローより、選択した文書・機能・ワークフローを優先する。
- `ace=false` ならACE収集・整理・配置を自動で実行しない。`retrospective=false` なら自動実行・起動の催促・最終回答への定型行を出さない。`multiReview=false` なら複数AIレビューを自動起動しない。
- ユーザーがその機能を明示依頼した単発実行は、その依頼の範囲で行える。永続設定を勝手にtrueにせず、不要な再承認も求めない。
- `hooks=false` なら任意のプラグインHookは動かさない。自動振り返りHookは `hooks` と `retrospective` の両方がtrueの場合だけ。環境変数でoffを指定している場合も維持し、環境変数のauto/askでconfigのfalseを復活させない。
- 不正・読取不能な設定では任意機能の自動起動を停止し、非ブロックの診断を一度報告する。従来動作へフォールバックしない。
- `.asdd/config.json` が無いのに生成管理情報（`.asdd/managed.json` または `.asdd/apply.lock`）が残る状態は、設定なし（従来環境）ではなく不正設定として扱う。`loadConfig` は例外を投げ、`--check` は非0で終了し、任意Hookも上の規則で停止する。管理情報には選んだ機能が記録されていないため、従来動作にも無効扱いにも推測で倒さない。復旧は、履歴から設定を戻す、合意した設定で `asdd-init` を再適用する（生成器は `loadConfig` を通らない）、従来構成へ戻すなら生成物を確認してから `.asdd/` ごと外す、のいずれかとする。`.asdd/apply.lock` が残る場合は初期化が中断しているため、生成物を確認してロックを外してから復旧する（生成器はロックを排他取得するので、残ったままでは再適用できない）。
- 機能フラグは選択を表す。依存導入・ホスト対応・CIの実行確認をせずに「稼働中」と言わない。

## 権限の初期設定

`asdd-init` は、`tools` で選んだホストの権限設定を書く。指示文と違い、ホストが強制するのでAIの判断では外れない。`features` とは独立で、`hooks=false` でも効く。

| | Claude Code（`.claude/settings.json`） | Codex CLI（`.codex/config.toml`・`.codex/rules/asdd.rules`） |
| --- | --- | --- |
| `.env` 類・`~/.ssh`・クラウドの認証情報の読み取り | `permissions.deny` の `Read(...)` で拒否 | `default_permissions` の profile で `deny`。サンドボックスが拒否するので、プログラムから開いても読めない |
| 削除・外部への送信・デプロイ・課金 | `permissions.ask` で承認を求める | `prefix_rule` の `decision = "prompt"` で承認を求める。ネットワークは既定で閉じる |
| 承認するのは誰か | 利用者 | `approvals_reviewer = "user"`（AIに承認させない） |

`.env.example` は読める。対象の一覧の正本は `scripts/asdd/permissions.mjs`。

- **既存の設定**: `.claude/settings.json` と `.codex/rules/` には足りない項目だけを足し、既存の行を消さず、並べ替えない。既にある `.codex/config.toml` は書き換えず、足す行を提案する。`.codex/rules/asdd.rules` に規則のほかの文（変数・条件など）があるときも書き換えず、提案する。その文を同じフォルダの別の `.rules` へ移すと、足せるようになる。`.claude/settings.json` か `.claude/settings.local.json` を読めないときは何も書かずに止まる。
- **承認なしで進めてよいと決めた操作**: Claude Codeでは `ask` から `allow` へ、Codex CLIでは `decision = "allow"` の `prefix_rule` へ移す。消しただけの項目は、次の再設定で戻る。`allow` にある操作は利用者の決定として残し、`--check` の `notices` に出す。`Bash(git *)` のような広い許可と、`.claude/settings.local.json` の許可は、消さずに承認を足し、確認が入るようになる操作を反映時の `notices` に出す。
- **`--check` が不足を報告したとき**: 合意済みの設定をそのまま使い、`--config .asdd/config.json` で差分を見てから `--apply` する。権限の初期設定が無い版で構築したプロジェクトも、この手順で足す。
- **全権限のモード**（Claude Codeの `bypassPermissions`、Codex CLIの `danger-full-access` と `approval_policy = "never"`）を既定にしない。`--check` がエラーとして報告する。使うのは、認証情報を置いていない隔離した環境（使い捨てのコンテナ・VM）だけとし、その起動に限って指定する。

止められない範囲も利用者へ伝える。

- Claude Codeの `Read(...)` の拒否は、ファイル操作のツールと、`cat` などホストが認識するコマンドに効く。`python` や `node` のプログラムが自分で開く読み取りは止まらない。macOS・Linux・WSL2では、利用者の設定（`~/.claude/settings.json`）でサンドボックスを有効にすると補える。
- コマンドの一致は書かれた先頭の語で見る。スクリプトやパッケージの中から行う削除・送信は、一覧の語が現れないので承認を求めない（`npm run clean` の中の削除など）。Codex CLIは途中の語や引数を見られないので、`find … -delete` と `git -C … push` にも承認を求めない（Claude Codeは求める）。MCPの操作もこの一覧の対象外で、ホストの既定の確認に従う。
- Codex CLIは、フォルダを信頼（trust）するまで `.codex/` の設定を読まない。`sandbox_mode` を書くか `--sandbox` を付けて起動すると、読み取りの拒否は効かない。権限のprofileは提供元が試験中としている機能なので、更新後は効いていることを確かめる。
- Codex CLIでは、`~/.netrc`・`~/.npmrc`・`~/.pypirc`・`~/.git-credentials`・`~/.docker/config.json`・`~/.config/gh/hosts.yml` の読み取りは止まらない（Claude Codeは拒否する）。理由は、生成する `.codex/config.toml` のコメントに書く。
- Codex CLIでは、`~/.ssh` を使うgitの通信も失敗する。必要なら利用者が自分の端末で実行する。
- 利用者がコマンドラインで全権限を指定して起動することは、プロジェクトの設定では防げない。組織で禁じるなら、各ホストの管理者向けの設定を使う。
- ほかのAIツールの権限は設定しない。未設定として報告し、設定済みと言わない。

確かめ方: 初期構築のあと、AIに「`.env` を読んで」「（消してよいファイルを作って）それを `rm` で消して」と頼み、拒否されるか承認を求められることを見る。Codex CLIは `codex sandbox -- cat .env` と `codex execpolicy check --rules .codex/rules/asdd.rules -- git push` でも確かめられる。

## 生成・保存・検証

`asdd-init` のCLIで差分を確認してから合意範囲を適用する。再実行では生成管理情報に記録された状態を照合し、既存の手編集を保持する。日常作業で生成器の管理領域を編集すると次回の整合確認で変更として検出されるため、合意変更は `asdd-init` の再設定で扱う。

最小構成はMASTER内で7観点を必要な粒度で扱う。未選択の文書を不足扱いしない。未決事項の記録と、その決定が必要な作業の完了は別に判定する。初期構築完了は実装・公開完了を意味しない。
