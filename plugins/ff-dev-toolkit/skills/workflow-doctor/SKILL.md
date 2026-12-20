---
name: workflow-doctor
description: Use when checking that a consumer project's entry-point rules (AGENTS.md / CLAUDE.md / .cursor rules / global CLAUDE.md / Stop hooks) do not override the contracts the toolkit skills implement — the out-of-scope decision order (YAGNI → inline fix → append to an open bundle → file per bundle), "create PRs as regular, not draft", and "the host itself is the primary self-reviewer; add another CLI only when available". 導入先の入口規範がスキルの契約と矛盾していないかを read-only で検査し、ずれを重大度付きで報告したうえで、そのリポジトリで実測した事実を根拠にした提案まで出す（「発見 = 起票」の旧文言、節の必須語、Stop hook の reminder、bundle の受け皿、ラベルの実在、親無し Issue、RETROSPECTIVE_FILING、Draft PR の指示と残存、特定 CLI のレビュー常時必須、実在しないレビュー用 npm script、AGENTS.md 単一入口と CLAUDE.md 隠蔽・パリティ、作業ツリーが CRLF のまま残る追跡ファイル）。「ワークフローを診断して」「スキルが効いているか確認」「workflow doctor」「Issue が増え続ける原因を調べて」「Draft PR のままになる」「レビューが別の CLI で動く」「置換が改行で空振りする」と言われたとき、/ace-setup・/init-agents-md の末尾、/retrospective の冒頭で使用する。
---

# /workflow-doctor — 導入先の入口規範とスキルの契約の矛盾検査

`/out-of-scope-issue` は **YAGNI → 同 PR インライン → 既存 `bundle` へ追記 → `bundle` 単位で新規** の順で発見を仕分ける設計だが、導入先の入口文書（CLAUDE.md / AGENTS.md / `.cursor/rules` / グローバル CLAUDE.md）や Stop hook が「発見 = 起票」を要求していると、スキルの判定順は入口で上書きされ、細かい Issue が増え続ける。実測（導入先の 1 つ）: 入口文書に `YAGNI` の語が 0 件で「別 Issue 化を口にした時点で必ず起票」「issue化必須」が残り、open Issue 95 件・直近 2 日で 28 件起票・親無し 32 件まで膨らんだ。**スキル側からはこの上書きが見えない**ので、導入先で検査する。

同じ型の上書きは判定順以外でも起きる。グローバル CLAUDE.md が「Codex レビューを常に必須」と書き、そのリポジトリに存在しない `npm run code-review:codex` を指示していた（Issue `#2089`。正本は「主担当 = 作業しているホストがセルフレビューし、別 CLI があるときだけクロスレビューを 1 本足す」）。PR を Draft で作る旧規定が残り、Draft のままマージまでのフローが止まる事象もあった（正本は「通常 PR として作る」）。検査 1・8・9 は入口文書の旧文言を**契約表**（`scripts/workflow-doctor.sh` の `scan_contract` の 1 行 = 1 契約）で見る。契約を足すときは行を足す。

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

- 導入先の git リポジトリで作業中であること（`--root` で明示してもよい）
- 4〜6・11 の検査は認証済み `gh` を使う。無い環境・使いたくない回は `--offline` で SKIP にする（SKIP は緑ではない）
- 13 の検査は `git` で index と属性を読むだけで `gh` を使わない。`--offline` でも回る。`git` を読めない回は SKIP になる
- **read-only**。ファイルを書かず、Issue も作らない。`--fix` は**意図的に持たない** — CLAUDE.md の節を定型文へ自動置換すると導入先の文脈（節の前後・他節からの参照）を壊しうるため、置換案を `FIXTEXT` 行で印字し、適用は人（またはこのスキルを呼んだホスト）が差分を見て行う

<!--6bc48b3ac4a02f60-->
MCP: 取得値: MCP で同じ repo の labels / bundle / open Issues と parent、自分の Draft PR を取得。形式: doctor fixture の operation / scope / raw と全 page を index に保存。渡し先: workflow-doctor.sh --github-input /absolute/index.json へ渡す（repo 省略は origin）。表の旧文言は実行しない。不足時: 任意取得の不足は SKIP で継続。@me の実主体を照合し、403 を parent=null にしない。--offline は file も読まない。

## 実行

```bash
FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/workflow-doctor.sh" --root "$(git rev-parse --show-toplevel)"
```

オプション: `--global-claude <path>`（既定 `$CLAUDE_CONFIG_DIR/CLAUDE.md`、無ければ `~/.claude/CLAUDE.md`）/ `--settings <path>`（Stop hook を読む settings.json。繰り返し可。既定は `<root>/.claude/settings.json`・`<root>/.claude/settings.local.json`・`$CLAUDE_CONFIG_DIR/settings.json` の 3 件）/ `--offline` / `--repo OWNER/REPO`。

GitHub MCP などの取得結果を渡す場合は上の呼び出しへ `--github-input /absolute/index.json` を追加する（jq が必要）。file 時も labels / bundle / open Issue・parent / 自分の Draft の取得不能は既存の `SKIP` にする。`@me` の selector を保存した index だけでは取得主体の一致を証明できない。認識済みの実 API 404 だけを parent 無しへ機械写像し、403/400・未取得を空集合や parent=null に補わない。全 page・認証主体・写像の境界は [knowledge fixture の対応表](../../tests/github-input-knowledge/README.md)。`--offline` は file を含む任意 GitHub 検査を飛ばす。

Terminal 能力は [長時間ゲートの進捗表示](../../docs-template/05-operations/deployment/git-workflow.md#長時間ゲートの進捗表示) で確認し、`--terminal-capability available|unavailable|unknown` で渡す（既定 `unknown`）。ホスト名・PATH・画面の存在だけから推測しない。unknown / unavailable は検査 12 が理由付き INFO（未検査）を返し、適合 OK にしない。不正値・値なしは rc2。

能力3条件を確認済みの当該セッションでは、上の実行行の末尾に `--terminal-capability available` を追加して起動する。能力を確認できない自動呼び出しでは既定の `unknown` を保ち、その診断を実施済みとはしない。

巡回の実績を頼まれたら `--review-rounds` を付ける。`*.tsv` の全履歴を読み、ブランチごとに同じ HEAD の最初の記録を 1 巡とする。リベース前の記録を含み、`.cont` と `.converged` は含めない。ブランチ内で隣り合う巡の開始間隔を全ブランチ分まとめて中央値を出す。期間は重複を含む全記録の最初と最後の日付（UTC）。記録時刻が 0 なら期間と間隔を不明とする。集計と応答確認には Python 3.7 以上が必要。

応答確認で分かるのは、その CLI が短い問いに答えられるかどうか。レビュー本番のモデル設定やツール権限までは検証しない。

担当の応答確認を明示されたときだけ `--probe-reviewer claude-code` のように担当を 1 つ指定する（`codex-cli`、`grok-cli`、`antigravity-cli` も指定可能）。空の一時ディレクトリで固定の問いを 1 回送り、30 秒まで待つ。利用枠を消費する可能性がある。`--offline` なら送信しない。応答失敗は WARN で、診断の失敗には数えない。

## 検査項目（16）

| 番号 | 検査 | 見る場所 | ずれの例（導入先で実測） | 重大度 |
| --- | --- | --- | --- | --- |
| 1 | 判定順の矛盾 | AGENTS.md / CLAUDE.md / `.claude/CLAUDE.md` / `CLAUDE.local.md` / `.cursor/**`(.md, .mdc) / `.github/copilot-instructions.md` / グローバル CLAUDE.md | 「issue化必須」「口にした時点で必ず起票」「デフォルトは即 Issue 起票」「即座に GitHub Issue を作成」「Issue化して即続行」 | FAIL |
| 2 | 節の必須語 | AGENTS.md（未移行で不在のときのみ CLAUDE.md）の「## スコープ外」で始まる節（「スコープ外問題の取り扱い」等も対象） | `YAGNI` / `bundle` の欠落（節・入口が無ければ WARN） | FAIL / WARN |
| 3 | hook の文言 | settings.json（3 件の既定対象）の Stop hook の command 文字列と、それが参照するスクリプト（複数可） | reminder が「STEP3 = gh issue create で即起票」で既存 bundle への追記が無い / command 文字列そのものに旧文言 | FAIL |
| 4 | 起票の受け皿 | `gh issue list --label bundle --state open` | open な bundle が 0 件（統合先が無く新規へ落ちる） | WARN |
| 5 | ラベルの実在 | `gh label list --limit 200` | `bundle` / `epic` / `follow-up` の不在、優先度ラベル（`priority:*` または `P<n>-*`）の不在（`/setup-github-labels` を案内） | WARN |
| 6 | 親無し Issue | open Issue の GraphQL `parent` | parent 無し・`epic` / `bundle` でもない Issue の件数（実測 32 件） | WARN |
| 7 | 環境変数 | `RETROSPECTIVE_FILING` | 未設定なら既定（承認を待たない自動起票）を利用者が把握しているか | INFO |
| 8 | Draft PR | 検査 1 と同じ入口文書 | 「Draft PR で作成」「`gh pr create --draft`」「open a draft PR」（「Draft にしない」等の否定・廃止の文は除く） | FAIL |
| 9 | レビュー担当 | 検査 1 と同じ入口文書 + `<root>/package.json` | 特定 CLI のレビューを常に必須にする行（CLI 名・必須の語・レビューの語が同じ行。「使えるときだけ」等の条件付きと、「〜を追加の必須レビューとして重ねない」の禁止文は除く。禁止文は句だけを消して判定し直すので、同じ行の常時必須は FAIL のまま）は FAIL。入口文書が条件なしで指示するレビュー用 `npm run <script>` がルートの package.json に無ければ FAIL（同じ行に「script があるリポジトリでは」等の条件がある参照は INFO で数えない。package.json を解析できなければ FAIL で実在を判定しない。実測: `package.json` の無いリポジトリでグローバル CLAUDE.md が `npm run code-review:codex` を必須にしていた） | FAIL |
| 10 | 入口の一本化・隠蔽 | `<root>/AGENTS.md` と隠蔽候補（`CLAUDE.md` / `.claude/CLAUDE.md` / `CLAUDE.local.md`） | `AGENTS.md` 不在、または `AGENTS.md` を隠蔽する `CLAUDE.md` 系ファイルの残存（独立行の `@AGENTS.md` import は旧環境互換ブリッジとして除外）。`CLAUDE.md` と `AGENTS.md` が並存するときは契約の必須語（`YAGNI` / `bundle`）のパリティずれも WARN | WARN |
| 11 | Draft の実態 | `gh pr list --draft --author @me` | 自分が author の open な Draft PR が残っている（`knowledge:` の ACE PR は自律フローの人の確認待ちなので除外し INFO） | WARN |
| 12 | 長時間ゲートの表示 | 検査 1 と同じ入口文書（available 時だけ） | 長時間・ゲート・suite・push と background の固定規定が同じ行にある。条件付き fallback と background 禁止は除外。行位置と FIXTEXT を示す。文書の欠落・空・読取不能・検索失敗は FAIL | WARN / FAIL |
| 13 | 作業ツリーの行末 | `<root>/.gitattributes` と `git ls-files --eol` | LF 固定の規則（`eol=lf`）が当たっていない `w/crlf` の追跡ファイル、規則は当たっているのに `w/crlf` のまま残った追跡ファイル（取り出し直しが要る。index も CRLF のものは、先に renormalize が要る件数を添える）を件数つきで示す（導入先の実測: `core.autocrlf=true`・`.gitattributes` なしの作業ツリーで script の置換が空振りした）。`eol=crlf` / `-text` を指定したファイルは意図した指定として数えない。規則が無く `w/crlf` も 0 件なら INFO。`git` を読めない・作業ツリーのルートでない・追跡ファイル 0 件は SKIP | WARN / INFO |
| 14 | レビューの決まり | 導入先の正本とグローバル CLAUDE.md | `review-response-policy.md` の宣言があるとき、巡の区別がない「Warnings: 必ず修正」を行番号と正本の場所つきで示す | WARN |
| 15 | 巡回の実績 | `--review-rounds` 指定時の `<git common dir>/ff-review-rounds/*.tsv` | 期間、ブランチ数、巡の合計・平均、2 巡以上と 3 巡以上の割合、開始間隔の中央値。空なら記録なし | INFO / WARN |
| 16 | 担当の応答 | `--probe-reviewer` で指定した CLI | 固定の返答を確認し、応答しなければ理由を示す | OK / WARN / SKIP |

<!--48ea2327dca031b6-->
MCP: 取得値: MCP で同じ repo の labels / bundle / open Issues と parent、自分の Draft PR を取得。形式: doctor fixture の operation / scope / raw と全 page を index に保存。渡し先: workflow-doctor.sh --github-input /absolute/index.json へ渡す（repo 省略は origin）。表の旧文言は実行しない。不足時: 任意取得の不足は SKIP で継続。@me の実主体を照合し、403 を parent=null にしない。--offline は file も読まない。

- 出力は 1 行 1 所見（`<LEVEL>\t<番号>\t<所見>`）。`FIXTEXT` 行は置換案。`SUGGEST` 行は提案（下の「提案」節）で、SUMMARY の直前にまとめて出る。末尾に `SUMMARY fail=<n> warn=<n> skip=<n>`
- 終了コード: **0** = FAIL 0 件 / **1** = FAIL あり / **2** = 対象（`--root`）を解決できない（検査不成立。緑と読まない）
- 検査 2 は最初の該当節を次の `##` 見出しまで読む。後続のスコープ外節の必須語で先行節の欠落を補わない。
- 検査 1 は英字の大文字・小文字を区別しない。「即座に」の直後が Issue / GitHub Issue の実測形を検出し、「即座に修正」等の別述語と後段の Issue 作成を結び付けない。検査語は固定文字列と `.*` だけで書く（多バイトの文字クラスは BSD grep の C ロケールで一致 0 件 = fail-open になる。導入先の実測）。`grep` の rc≥2 は FAIL として報告し「0 件」に畳まない

## 結果の読み方と直し方

- **WARN 13（作業ツリーの行末）**: [まず作業ツリーを LF に固定する](../../docs-template/05-operations/deployment/markdown-patch-discipline.md#まず作業ツリーを-lf-に固定する) の手順に従う（手順はこの節に複製しない）。CRLF を意図して選んだ導入先は、該当ファイルへ `eol=crlf` を指定すれば数えられなくなる。WARN 単独は rc0。検査はファイルを書き換えない。

- **WARN 12（background 固定）**: 同じ行に Terminal 能力による分岐と fallback を示すか、上の「長時間ゲートの進捗表示」を参照する。検査は行単位の候補検出で、文書全体の意味解析ではない。別行にある条件は結び付けない。WARN 単独は rc0。自動修正はしない。

- **FAIL 8（Draft の旧文言）**: 該当行を「通常 PR として作る（Draft にしない）」へ書き換える（正本: `docs-template/05-operations/deployment/git-workflow.md`「ステップ5: Pull Request作成」— ADR-053 / ADR-054）。実行時の再発は同梱の PreToolUse ガード（`hooks/guard-pr-followup.sh`）が `gh pr create --draft` / `gh pr ready --undo` を抜け道付き deny で止める。人の確認待ちという理由がある Draft（ACE の自律フロー等）だけは、コマンド先頭の `FF_PR_DRAFT_ACK=1` で通す
- **WARN 11（Draft の残存）**: `gh pr ready <番号>` で通常 PR へ戻し、作り方の出所（検査 8 の入口文書・手元のスクリプトやエイリアス）を確かめる
- **FAIL 9（特定 CLI の常時必須）**: 「主担当（作業しているホスト）がセルフレビューし、別 CLI が使えるときだけクロスレビューを 1 本足す」へ書き換える — Claude が主担当ならホストのサブエージェント、Codex が主担当なら Codex（正本: `docs-template/05-operations/deployment/self-review.md`「レビュー担当の選択と利用制限時の継続」）
- **FAIL 9（実在しない npm script）**: そのリポジトリで動く入口へ書き換える。グローバル CLAUDE.md なら「script があるリポジトリでは npm run、無ければ `/multi-review`」のように、条件を**同じ行に**書いてリポジトリ差を書き分ける（条件を別の行に書いた参照は数える — 既知の限界）
- **WARN 10（入口の一本化・隠蔽）**: `AGENTS.md` が無ければ `/init-agents-md` で作成する。隠蔽する `CLAUDE.md` / `.claude/CLAUDE.md` / `CLAUDE.local.md` が残っている場合は内容を `AGENTS.md` へ統合して退役するか、旧環境互換が必要な間だけルートの `CLAUDE.md` に独立行で `@AGENTS.md` を書く（自動削除はしない）

<!--c342ca8f7d98cd50-->
MCP: 取得値: MCP で通常へ戻す同じ PR の number / isDraft を取得。形式: PR 番号を構造化 pr_number として保持。渡し先: mark_pull_request_ready_for_review に渡し fresh isDraft=false を後読する。Draft 禁止例は新規起動しない。不足時: 必須の MCP 能力 / 値が欠ければ操作名と項目を示して停止。

- **FAIL 1（旧文言）**: 該当行を、`docs-template/05-operations/deployment/git-workflow.md`「bundle（子を全件 1 PR で束ねる着手単位）」と同じ 4 段（YAGNI → 同 PR インライン → 既存 bundle へ追記 → bundle 単位で新規）へ書き換える。グローバル CLAUDE.md（`$HOME` 配下）はリポジトリ外なので PR ではなく直接編集する。書き換え後は導入先で逆戻り検査を常設する（導入先の例: `scripts/check-out-of-scope-rules.sh` を `ci:local` から呼ぶ）
- **FAIL 3（hook）**: reminder 文を 4 段へ差し替え、最終発話に `YAGNI（理由: …）` があれば 1 サイクル目からブロックしない分岐を足す
- **WARN 4 / 5**: `/setup-github-labels` でラベルを整備し、テーマごとに `create-issue --bundle` で bundle を立てる（棚卸しの手順: テーマごとに bundle を立て、既存の細 Issue を `scripts/link-sub-issues.sh` で子へ付け替え、根拠の無いものは YAGNI コメントで close する）
- **WARN 6**: 親無しの細 Issue を、テーマの bundle の sub-issue へ `scripts/link-sub-issues.sh` で付け替える（`gh api -f sub_issue_id=` を組み立てない）

<!--984512fd8c970ca9-->
分類: 禁止例: 旧ラベルや sub_issue_id 手組みを実行しない規定。MCP でも親子 ID を推測せず既存 link-sub-issues.sh の PLAN / read-back 契約を使う

## 提案（診断の最後に必ず出す）

所見の列挙で終わらせず、**そのリポジトリでどう直すとよいか**まで出す。2 層で作る:

1. **スクリプト層（決定的）**: `workflow-doctor.sh` が、検査中に実測した事実から `SUGGEST\t<番号>\t<提案>\t根拠: <実測>` 行を出す。いまの提案元は次のとおり。根拠となる実測が 1 件も無ければ `SUGGEST\t-\t提案なし（根拠となる実測なし）` を出す（空の提案節を緑に見せない）
   - 検査 9: 実在しないレビュー用 npm script → そのリポジトリに `scripts/codex-review.sh` が在ればそれを、無ければ `/multi-review` を代わりの入口として挙げる（検査用の `*test*` script は対象外）
   - 検査 10: `AGENTS.md` 不在 → `/init-agents-md` で作成。隠蔽する `CLAUDE.md` 系ファイルの残存 → `AGENTS.md` への統合または `@AGENTS.md` import 互換ブリッジを提案
   - 検査 11: 残っている Draft PR → `gh pr ready <番号>`
   - 検査 4・6: open な bundle が 0 件で親無し Issue がある → テーマ別の bundle と `scripts/link-sub-issues.sh`
   - 検査 13: `w/crlf` の追跡ファイルが残っている → 行末を LF に固定して取り出し直す（根拠は件数と `core.autocrlf` の実値。手順は正本の文書を指す）
2. **ホスト層（文脈）**: このスキルを実行したホストは、FAIL / WARN / SUGGEST とリポジトリの文脈（README・既存スクリプト・使える CLI・CLAUDE.md / AGENTS.md の節構成）を合わせて、報告の最後に**提案を最大 3 件**に絞って出す。各提案は次の 3 点を持つ:
   - **根拠**: 実測した事実（SUGGEST の `根拠:` 欄、FAIL / WARN の行、自分で開いたファイルの行）。推測だけの提案は出さない
   - **変更案**: そのリポジトリで動く具体的な書き換え（FIXTEXT を、そのリポジトリの節構成・既存の語に合わせて具体化したもの）
   - **適用先**: 書き換えるファイルのパスと、PR で直すか（リポジトリ内）・直接編集か（`$HOME` 配下のグローバル CLAUDE.md）

<!--02f3e39d70e7a3e4-->
MCP: 取得値: MCP で同じ Draft PR の number / isDraft、Issue の body を取得。形式: JSON の実値から SUGGEST の根拠を保持。渡し先: SUGGEST の提案のみ報告する。明示実行時の ready は既存 MCP ready tool、本文は競合確認後の update_issue へ原文を渡す。不足時: 必須の MCP 能力 / 値が欠ければ操作名と項目を示して停止。

SUGGEST は FAIL / WARN / SKIP に数えず、終了コードも変えない。提案は**適用しない**（read-only は維持。適用は差分を見たうえで人か呼び出し元が行う）。

## 呼び出し元

- `/ace-setup` 手順 7 / `/init-agents-md` 重要ルール末尾（導入直後に入口規範がスキルと揃っているか。いずれも `--offline`）
- `/retrospective` 実行ポリシー（振り返りの冒頭で逆戻りを検知する。`--offline`）
- 単独: 「Issue が増え続ける」「スキルが効いていない気がする」「Draft PR のまま残る」「レビューが想定と別の CLI で動く」と感じたとき（gh を使う 4〜6・11 まで回すのはこの経路）

<!--fc8d01870c2dec6b-->
MCP: 取得値: MCP で同じ repo の labels / bundle / open Issues と parent、自分の Draft PR を取得。形式: doctor fixture の operation / scope / raw と全 page を index に保存。渡し先: workflow-doctor.sh --github-input /absolute/index.json へ渡す（repo 省略は origin）。表の旧文言は実行しない。不足時: 任意取得の不足は SKIP で継続。@me の実主体を照合し、403 を parent=null にしない。--offline は file も読まない。

## 注意事項

- 本スキルは**書かない**（ファイル編集・Issue 作成・ラベル作成をしない）。直すのは呼び出し元
- 検査 1 は「旧文言を廃止した経緯」として逐語引用する文にも当たる（意図した fail-closed）。経緯は `docs/08-knowledge/` の証跡側へ書き、入口文書では逐語引用しない
- 検査 8 / 9 の否定・条件付きの除外は語で判定する。除外語を含む行に旧規定が同居していると見逃す（fail-open 側の既知の限界）。逆に検査 1 と同じく、経緯として旧文言を逐語引用した行には当たる
- 検査 4〜6・11 の SKIP は「問題なし」ではない。`--offline` で回した回は報告に SKIP を残す
- 検査 13 は追跡ファイルだけを見る（未追跡のファイルと、git を通らない書き込みで混ざった改行は対象外）。作業ツリーの改行が混在するファイル（`w/mixed`）は数えない。規則の有無は直下の `.gitattributes` だけで判定し（一部のパスだけに `eol=lf` を当てた規則も「規則あり」と読む）、件数の分類は git が解決した属性（下位の `.gitattributes` を含む）で行う
