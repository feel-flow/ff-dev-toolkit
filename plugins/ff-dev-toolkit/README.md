# ff-dev-toolkit

[English](#english) / [日本語](#日本語)

## English

ff-dev-toolkit helps a team build software from written specifications, with an AI agent doing the work and people making the decisions. It covers the whole path: setting up project documents, writing GitHub issues with testable acceptance criteria, checking and reviewing changes, cleaning up after a merge, and recording what the team learned. The skill instructions are written in Japanese, and the agent answers in the language you use.

### What is included

- **Skills** for project documents, issues, checks before commit and merge, reviews, clean-up and team knowledge
- **Hooks** that stop risky or mistaken commands, and remind the agent to look back after a merge
- **An MCP server (`spec-docs`)** that searches the documents in your project

### Install from the marketplace

In Claude Code 2.1.275 or later, one line is enough:

```text
/plugin install ff-dev-toolkit --marketplace feel-flow/ff-dev-toolkit
```

For older versions and for Codex, see the [installation guide](https://github.com/feel-flow/ff-dev-toolkit#readme).

### How to start

Ask for what you want in your own words, for example:

- "Set up spec-driven development for this project."
- "Write a GitHub issue for the feature we just discussed."
- "Check my changes before I commit them."

### What it needs

Git, Bash, jq, Perl and Node.js. Skills that work with GitHub also need the GitHub CLI (`gh`), signed in to your account. The check before a commit and the quality gate also need [gitleaks](https://github.com/gitleaks/gitleaks), which looks for secrets in your changes.

### What it runs, sends and downloads

The plugin has no server of its own and collects no usage data for FeelFlow.

- **Hooks run on your computer.** They run when a session starts, when you send a message, before and after some tool calls (commands, file edits, file reads, skills, sub-agents, and GitHub tools), and when the agent stops. Hooks that check GitHub actions read issues and pull requests through `gh`.
- **Update check.** When a session starts, a hook asks the public GitHub repository for its version tags. To turn it off, set `FF_DEV_TOOLKIT_SKIP=update-check`.
- **Automatic update.** At most once a day, a hook runs Claude Code's own update commands. They refresh every marketplace you have registered, and then update this plugin and the other plugins you installed from the same marketplace. A copy installed from the Claude directory is updated by Claude, not by this hook. To turn it off, set `FF_DEV_TOOLKIT_SKIP=auto-update`.
- **GitHub.** Skills read and write issues, pull requests and branches in the repository you are working in, with your `gh` account.
- **Reviews by other AI tools.** When you ask for a review, your changes and the text of the related issue or pull request are also passed to another AI command-line tool if one is installed (Claude Code, Codex or Grok, or GitHub Copilot if you have allowed its paid use). To keep the review in the tool you are using, set `MULTI_AGENT_CROSS_REVIEW=off`. If your Codex command-line tool is out of date, it is updated first with npm or Homebrew. To turn the update off, set `FF_DEV_TOOLKIT_SKIP=codex-auto-update`.
- **Missing tools.** Some skills download a tool they need: `tsx` through `npx` when your project does not have it, `yq` when you run the multi-AI setup (with `sudo` if it finds no folder it can write to), and npm packages listed in your project's lock file when a check runs in a clean copy.
- **Google Antigravity (only if you set it up).** The setup script you run clones the plugin's repository. If you also set up the hooks there, one of them keeps that copy up to date.
- **Maintainers of this plugin only.** If you registered the plugin's private source repository as a marketplace and can write to it, the look-back skill clones that repository, installs its npm packages, and pushes a record of what was learned.
- **Jev (off by default).** An optional judgment service receives data only after you turn it on and give it your own API key.
- **The MCP server** reads documents in your project and makes no network calls.
- **Local records.** Timing and usage records stay in `~/.config/ff-dev-toolkit/`. Change the place with `FF_DEV_TOOLKIT_STATE_DIR`.

### If you already installed it from a marketplace

Keep one of the two. When both are present, Claude Code in a terminal loads the marketplace copy and reports the other as not loaded. To stop the copy from the Claude directory in Claude Code, run:

```bash
claude plugin disable ff-dev-toolkit@synced
```

### Support and license

Questions and bug reports: [GitHub issues](https://github.com/feel-flow/ff-dev-toolkit/issues). License: Apache-2.0.

## 日本語

ff-dev-toolkit は、書いた仕様をもとに、人が決めて AI エージェントが作る開発を進めるためのプラグインです。プロジェクトの文書の用意、確かめられる受け入れ条件のある GitHub Issue の作成、変更の確認とレビュー、マージ後の片付け、学んだことの記録までを扱います。

### 入っているもの

- **スキル**: 文書、Issue、コミット前とマージ前の確認、レビュー、片付け、知見の記録
- **フック**: 危ないコマンドや間違えやすいコマンドを止め、マージ後の振り返りを促す
- **MCP サーバー（`spec-docs`）**: プロジェクトの文書を検索する

### marketplace から入れる

Claude Code 2.1.275 以降なら、上の英語の節にある 1 行で入ります。それより前の版と Codex での入れ方は、[公開リポジトリの説明](https://github.com/feel-flow/ff-dev-toolkit#readme)を見てください。

### 始め方

ふだんの言葉で、やりたいことを頼んでください。

- 「このプロジェクトで仕様駆動開発を始めたい」
- 「いま話した機能の Issue を作って」
- 「コミットの前に変更を確認して」

### 必要なもの

Git・Bash・jq・Perl・Node.js。GitHub を扱うスキルには、ログイン済みの GitHub CLI（`gh`）も要ります。コミット前の確認と品質ゲートには、変更の中の秘密情報を探す [gitleaks](https://github.com/gitleaks/gitleaks) も要ります。

### 実行・送信・取得すること

このプラグイン専用のサーバーはなく、FeelFlow が利用状況を集めることもありません。

- **フックは手元のパソコンで動きます。** セッションの開始時、メッセージの送信時、一部のツール（コマンド、ファイルの編集と読み取り、スキル、サブエージェント、GitHub の操作）の前後、エージェントの停止時に動きます。GitHub の操作を確かめるフックは、`gh` で Issue と PR を読みます。
- **更新の確認**: セッションの開始時に、公開リポジトリの版のタグを GitHub に問い合わせます。止めるときは `FF_DEV_TOOLKIT_SKIP=update-check` を設定します。
- **自動更新**: 1 日に 1 回まで、Claude Code の更新コマンドを動かします。登録済みのすべての marketplace を更新し、続けて、このプラグインと、同じ marketplace から入れたほかのプラグインを更新します。Claude の一覧から入れた分は、このフックではなく Claude が更新します。止めるときは `FF_DEV_TOOLKIT_SKIP=auto-update` を設定します。
- **GitHub**: 利用者の `gh` のアカウントで、作業中のリポジトリの Issue・PR・ブランチを読み書きします。
- **ほかの AI によるレビュー**: レビューを頼むと、別の AI の CLI が入っていれば、変更内容と、関係する Issue や PR の文章をその CLI にも渡します（Claude Code・Codex・Grok。GitHub Copilot は、有料の利用を認めているときだけ）。使っている AI だけでレビューするときは `MULTI_AGENT_CROSS_REVIEW=off` を設定します。Codex の CLI が古いときは、先に npm か Homebrew で更新します。更新を止めるときは `FF_DEV_TOOLKIT_SKIP=codex-auto-update` を設定します。
- **足りない道具の取得**: 一部のスキルは、必要な道具を取得します。プロジェクトに `tsx` が無いときは `npx` で、`yq` は複数の AI の設定をするときに（書き込めるフォルダーが無ければ `sudo` を使います）、npm のパッケージはまっさらな写しで検査するときに、プロジェクトのロックファイルのとおりに取得します。
- **Google Antigravity（設定したときだけ）**: 利用者が動かす設定スクリプトがプラグインのリポジトリを `git clone` します。フックも設定したときは、その写しをフックが更新します。
- **このプラグインの開発者だけ**: 開発元の非公開リポジトリを marketplace に登録していて、書き込みの権限があるときは、振り返りのスキルがそのリポジトリを `git clone` し、npm のパッケージを入れて、学んだことの記録を push します。
- **Jev（既定では使いません）**: 任意の判定サービスです。利用者が有効にし、自分の API キーを設定したときだけデータを送ります。
- **MCP サーバー**: プロジェクトの文書を読むだけで、通信はしません。
- **手元の記録**: 時間と利用の記録は `~/.config/ff-dev-toolkit/` に残ります。場所は `FF_DEV_TOOLKIT_STATE_DIR` で変えられます。

### すでに marketplace から入れている場合

どちらか片方だけを使ってください。両方あるとき、ターミナルの Claude Code は marketplace の分を読み込み、もう片方を「読み込んでいない」と報告します。Claude の一覧から入れた分を Claude Code で止めるには、上の英語の節にあるコマンドを実行します。

### 問い合わせとライセンス

質問と不具合の報告は [GitHub の Issue](https://github.com/feel-flow/ff-dev-toolkit/issues) へ。ライセンスは Apache-2.0 です。
