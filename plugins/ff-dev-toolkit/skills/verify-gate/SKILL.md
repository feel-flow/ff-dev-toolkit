---
name: verify-gate
description: プロジェクトで「品質ゲートを回して」「pnpm verify:gate を実行して」と頼まれたときに使う。読み込んだ ff-dev-toolkit の実体を検証コマンドへ渡し、ゲートの結果と保存された HEAD 記録を確認する。
---

# プロジェクトの品質ゲートを実行する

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

pnpm と toolkit の標準依存である Perl が使えるシェルで、対象プロジェクトの `package.json` に `verify:gate` スクリプトがあることを確認する。そのパッケージのディレクトリを作業ディレクトリに指定する。Codex では、今回読み込んだ **この** `SKILL.md` の絶対パスを使う。スキルと同じディレクトリの [実行スクリプト](scripts/run.sh) に、同じ呼び出しでそのパスを渡す。パスには読み込み元の実値を入れる。

```bash
FF_DEV_TOOLKIT_SKILL_FILE="<このSKILL.mdの絶対パス>" bash "<このSKILL.mdのディレクトリ>/scripts/run.sh"
```

ホストが `CLAUDE_PLUGIN_ROOT` または `GROK_PLUGIN_ROOT` を渡す場合は、その配下の `skills/verify-gate/scripts/run.sh` を使える。

通常 PR の検証では、導入先がリリース前全件と差分検証を運用し、必須検査を含む `verify:gate:pr` を定義していれば、実行スクリプトに `--toolkit-pr` だけを渡す。安全境界の変更で渡すのは、`verify:gate:pr` が変更から検査を選び、選べない変更を全件に切り替える導入先だけにする。専用スクリプトが未定義なら従来の入口を使う。リリース、影響範囲が不明な場合、`--toolkit-pr` を渡せない安全境界の変更は、プロジェクトの全件手順を使う（条件の正本は [3 層モデル](../../docs-template/05-operations/deployment/workflow-principles.md#検証強度のリスク層別化3-層モデル)）。ユーザー指定のコマンドや引数は優先し、このオプションを足さない。部分実行の終了コードだけでマージ可と判断せず、対象差分の記録または必須 CI を照合する。

既定はプロジェクトの `pnpm verify:gate`。依頼に `--scope workspace` や `--suite diff` などの指定があれば、同じ引数を実行スクリプトの末尾へ渡す。実行スクリプトは一時 Git リポジトリで記録器の書き込みと書式を検査し、そのリポジトリを片付けてからゲートを起動する。実行スクリプト自体が見つからない場合は、toolkit を更新してスキルを再呼び出すよう案内する。

終了コードと実行した範囲を確認する。実行スクリプトが標準エラーに出す `GATE_RECORD_PATH` のファイルを読む。`record_path` にその出力の実値を入れ、次の出力を `GATE_RECORD_BEFORE` と照合する。ファイルの変更時刻には秒未満の値も含まれる。

実行スクリプトは、ゲートの前に秘密情報の検査（`scripts/secret-scan.sh`）を行う。対象は、まだ既定ブランチに無いコミットと未コミットの変更である。秘密の形の文字列が見つかった回（終了コード1）と、検査を実行できなかった回（終了コード2。gitleaks が無い場合を含む）は、ゲートを起動せずに止まる。

- 見つかった場合は、出力された `パス:行` と規則名を伝える。値は読み上げず、記録にも残さない。本物の秘密なら、差分から消す前に、失効と再発行を利用者に依頼する。失効と再発行はエージェントが代行しない
- 実行できなかった場合は、合格と報告しない。出力された入れ方を伝え、gitleaks を入れるかどうかは利用者に決めてもらう。`pnpm verify:gate` を直接実行して検査を避けない
- テスト用のダミー値なら、その行のコメントに `gitleaks:allow` と理由を書く。コミット済みなら、印の無い行が履歴に残るので、push の前にそのコミットを作り直す。許可した行は、合格した回の出力にも並ぶ

導入先で `FF_GATE_RECORD_FILE` を設定している場合は、ゲートの記録先と照合にもその指定を使う。

```bash
record_metadata="$(LC_ALL=C TZ=UTC stat -c '%i %y %z' -- "$record_path" 2>/dev/null ||
                   LC_ALL=C TZ=UTC stat -f '%i %.9Fm %.9Fc' -- "$record_path" 2>/dev/null)" &&
  record_checksum="$(cksum < "$record_path")" &&
  printf '%s | %s\n' "$record_metadata" "$record_checksum"
```

終了コードが0で、`GATE_RECORD_START_DIRTY=no`、記録の `COMMIT` が `GATE_HEAD` と一致し、`DIRTY=no` かつ `STATUS` が `partial` または `pass` であることを確認する。`GATE_DIRTY_AT_START`、`GATE_STATUS`、`GATE_SUITES` が出る場合はそれらとも照合する。実行前は記録がなかった（`missing`）か、前後とも照合値を取得できて値が変わっていれば、検証後に同じ HEAD と範囲の記録を確認できたと報告する。共有の記録先では、前後差があっても書き込み元は特定できない。

同じ HEAD の既存記録が保持された場合は、今回の検証結果と記録が保持されたことを伝える。それ以外で変更を確認できなければ、記録の更新を確認できなかったと伝える。開始時の変更、`DIRTY=yes`、記録の読み取りや書き込みの失敗などがあれば、検証結果と確認できた記録の状態を伝える。

本人が意図して置いている未追跡ファイル（プレビュー設定や素材など）だけで汚れ扱いになる場合は、`FF_GATE_RECORD_IGNORE_UNTRACKED`（`:` 区切り・リポジトリルート基準の glob）で汚れの判定から外せる。追跡ファイルの変更は外せない。指定した回のうち開始時の状態を読めた回は、実行スクリプトが標準エラーに `GATE_RECORD_START_IGNORED_UNTRACKED`（除外した件数）を出す。記録の `IGNORED_UNTRACKED` に除外したパスが残るので、報告にそのパスを添える。一覧は先頭 50 件で打ち切られ、全件の数は `IGNORED_UNTRACKED_COUNT` にある。両者が食い違う回は、打ち切りがあったことも報告に添える。
