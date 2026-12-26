#!/usr/bin/env bash
# 空振り検出: 実体の無い github エントリを下限ガードから外す分岐（Issue `#3033`）は、実体の有無を見ずに外さない形へ戻すと、実物の marketplace の該当エントリ（配布専用の別リポジトリから配るもの）が「skills/ がありません」で rc=1（2026-11-26 実測。正常 272 件 pass）。外すのは名簿（scripts/marketplace-external-github.tsv）に宣言した名前だけなので、ff-work-toolkit の生成元を消した写しでは「skills/ がありません」で rc=1（レビュー対応の後に実測）。
# 空振り検出: 固定表と一括判定器の写しの双方向照合（Issue `#3027`）は、表に行 J を足す（表だけにある組で 1 件失敗）・写しから skill-references-existence を消す（1 件）・写しの suite 名を置換する（1 件）・写しの種別 E の判定関数を消す（判定の無い種別で 1 件）・表から種別 I の行を消す（行数・pin 2 件・判定器だけにある組の 4 件）の 5 変異と、ラベルに「種別」を含む行 J（「新しい検査（種別 C への条件付き追加）」）を表だけに足す変異（見出し行は見出しセルの完全一致で判定するので読み飛ばさない。1 件失敗）の計 6 変異がすべて rc=1（測定時は J が未使用の英字だった。2026-12-10 の Issue `#3228` 以降 J は実在の種別なので、同じ変異は未使用の英字で測る）。既存の種別 D の行を条件だけ変えて重複させる変異（組の照合では集約されて見えない）も種別の重複照合で rc=1（1 件失敗）。無害なコメント追記 1 件は rc=0（正常 272 件 pass、2026-11-26 実測）。
# 空振り検出: 断片内容の条件行Eを消すと208件中2件、条件付き実行例の注記を消すと1件が赤。正常対照と無害なhelperコメントの追加は緑（2026-10-23、変異ハーネス実測）。
# 空振り検出: 読み直しWARNの規定だけ/最終報告だけを別内容へ変える各変異もrc1で検出（2026-10-24実測、正常210件pass）。
# 空振り検出: 種別 G の固定表行削除（3 件失敗）・docs-fact-drift 除去（1 件）・adapter-env-isolation-selftest 除去（1 件）・非実在 suite 名置換（2 件、実在照合含む）・既存 M/D 非追加規定削除（1 件）・diff-filter=A を ACMR へ弱める変異（1 件）・実行手順 G コメント削除（1 件）の 7 変異がすべて rc=1、無害追記 1 件のみ rc=0（SURVIVED=0 / FALSE-POSITIVE=0 / NOT-APPLIED=0、正常 227 件 pass、2026-11-14 mutation-harness 実測）。
# 空振り検出: 種別 H の固定表行削除（3 件失敗）・skip-line-contract の非実在 suite 名置換（2 件、実在照合含む）・既存仕様への非追加規定削除（1 件）・実行手順 H コメント削除（1 件）・手順 6 の削除対象規定除去（1 件）・判定器呼出除去（1 件）・対象なし規定行削除（1 件）・未検査規定行削除（1 件）・出力テンプレート節削除（1 件）の 9 変異がすべて rc=1、無害追記 1 件のみ rc=0（10 件 / detected 9 / green-ok 1 / SURVIVED 0 / FALSE-POSITIVE 0 / NOT-APPLIED 0、正常 238 件 pass、2026-11-18 mutation-harness 実測）。
# 空振り検出: 一律に 1 分未満とする文を戻す・複数 suite の起動 1 行を消す・種別 C が数分かかる文を消す、の 3 変異がすべて rc=1（各 1 件失敗）。無害なコメント追記 1 件は rc=0（245 件 pass、2026-11-21 実測）。
# 空振り検出: 種別 J（Issue `#3228`）は、固定表から J の行を消す（4 件失敗）・J の行を消して run-all を C の行へ戻す（5 件）・staged がすべてプラグインの外にある回に回さない理由の箇条を消す（3 件）・実行例の「# J が当たった回だけ」行を消す（1 件）・J の行の ACDMRT を ACDMR へ戻す（1 件）・回す側の箇条から種別変更を消す（1 件）の 6 変異がすべて rc=1、無害な末尾追記 1 件は rc=0（284 件 pass、2026-12-10 macOS 実測）。
# 空振り検出: suite コマンドの worktree 絶対パス文を相対パスへ戻す・600 秒を安全な上限にできない文を「600 秒で十分」へ変える、の 2 変異がすべて rc=1（各 1 件失敗）。無害なコメント追記 1 件は rc=0（249 件 pass、2026-11-21 実測）。
# 空振り検出: run-all を親が background で起動する文だけを foreground へ変える・起動 1 行の引用符を外す、の 2 変異がすべて rc=1（各 1 件失敗）。無害なコメント追記 1 件は rc=0（250 件 pass、2026-11-22 実測）。
# 空振り検出: shellcheck の「foreground で完了を待つ」を「background で起動する」へ変える変異が rc=1（1 件失敗）。無変異は 251 件 pass（2026-11-23 実測）。
# 空振り検出: shellcheck の実行主体を親とサブエージェントで入れ替える・まとめスクリプトの「1 つでも非 0 なら非 0」を「最後の終了コード」へ変える・既定 timeout を超えるときの timeout 明示を消す、の 3 変異がすべて rc=1（各 1 件失敗）。無変異は 253 件 pass（2026-11-23 実測）。
# 空振り検出: 種別 A 固定表から skill-references-existence を外す旧版・実行手順から skill-references-existence の起動行を消す旧版・実行手順の起動行を `# ` でコメントアウトする変異・種別 A を非実在 suite 名へ置換する変異（針＋実在照合の 2 件失敗）、の 4 変異がすべて rc=1。無害なコメント追記は rc=0（正常 256 件 pass、2026-11-24 実測）。
#
# Skill frontmatter と単一正本のポリシー検査（Issue #141 / #145 / #996 / ACE-147-1）。
#
# `disable-model-invocation: true` はモデルからの呼び出しを塞ぐ。
# しかし実体を同梱スクリプトへ抽出した skill（SKILL.md が
# `bash "${FF_DEV_TOOLKIT_ROOT}/scripts/x.sh" $ARGUMENTS` の 1 行）では、モデルは
# 同じスクリプトを Bash から直接叩けるため、破壊的操作は防げない。塞げるのは
# ラッパーの発見性だけである。一方 docs-template の
# `05-operations/deployment/workflow-principles.md` はフルオート運用のチェーンに
# `/merge-cleanup` を置いており、フラグは必須ステップの可用性だけを削る。
#
# 本 suite は **リポジトリ全プラグイン**の全 skill が Agent Skills 標準の
# frontmatter 構造（name = ディレクトリ名、description の存在と安全性、標準外キー
# の不在、disable-model-invocation の既定 false）を持つことを fail-closed で検証する
# （Issue #996。旧版は `plugins/ff-dev-toolkit/skills/` のみを走査しており、他 8
# プラグイン・108 スキルが無検査だった）。
#
# description に未クォートの「: 」（コロン+半角スペース）を含めると frontmatter が
# 実行時に全欠落する事故クラスも同じ理由で全プラグイン対象にする（ACE-57-1。
# story-spine-abt の実例で `claude plugin validate` が検出したが、本 suite にはこの
# 検査自体が無く、grep 系の機械照合をすり抜けていた）。
#
# description の文字数上限（1024）も全プラグイン対象にする（Issue `#1989`）。claude.ai の
# マーケットプレイス同期は skill の description を 1024 文字で打ち切って警告を出すが、
# Claude Code はファイルの全文を読むためローカルでは何も赤くならず、配布面だけが静かに
# 劣化する（out-of-scope-issue が 1046 文字で実測）。数え方はコードポイント単位
# （jq の `length`。claude.ai 側の単位は未公開で、バイト数で数えると日本語を含む
# description は上限の 1/3 で赤になり、UTF-16 単位との差は BMP 外文字を含まない限り
# 出ない）。囲みクォートは値に含めない。
#
# 一方、次の 5 検査は ff-dev-toolkit 固有のアーキテクチャ判断（他ホスト（Codex CLI 等）
# からもスクリプト実体を直接叩ける形にする移植性方針、Issue #141 の
# commands/*.md → skills/*/SKILL.md 単一正本移行、観測台帳 OBS-042 発の
# pre-commit-check 新節 pin）に紐づくポリシーであり、他プラグイン（純粋なコンテンツ・
# スキルパック）には適用しない。適用すると frontmatter とは無関係な本文の書き換えを
# 強制することになる（scope 外）:
#   - Issue #141 移行対象 14 skill の欠落検査（MIGRATED_SKILLS）
#   - legacy `commands/*.md` の再追加検査
#   - バージョン固定 cache パスの検査
#   - AskUserQuestion 等ホスト固有ツール名の必須手順使用検査
#   - 観測台帳 OBS-042 / OBS-133 発: pre-commit-check の commit 前チェック節（手順 6 の
#     staged 内容と作業ツリーの一致確認 / 手順 7 の shell 単体チェック / 手順 8 の静的
#     suite プリフライト / 手順 9 の出力テンプレート）の固定文言 pin と、手順 8 の固定表が
#     名指しする suite 名の実在照合
# これら 5 検査は ${PLUGIN_ROOT}（ff-dev-toolkit）のスキルにのみ適用する。
#
# 一時ディレクトリも jq 以外の外部コマンドも要らない純粋なファイル検査なので、
# 書き込み不可の環境でも完走する（marketplace.json の名簿照合にのみ jq を使う）。
# `run-all.sh` では最も安価な本 suite を先頭に置く（Issue #146 でランナーは
# 全 suite を実行する集約方式になったので、並び順は報告の読みやすさの問題）。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"
PLUGINS_DIR="$REPO_ROOT/plugins"
MARKET="$REPO_ROOT/.claude-plugin/marketplace.json"
FF_SKILLS_DIR="$PLUGIN_ROOT/skills"
# claude.ai のマーケットプレイス同期が skill description に課す上限（文字数。ヘッダー参照）
SKILL_DESC_MAX=1024

[ -d "$PLUGINS_DIR" ] || { echo "✗ plugins ディレクトリが見つかりません: $PLUGINS_DIR" >&2; exit 1; }
[ -d "$FF_SKILLS_DIR" ] || { echo "✗ ff-dev-toolkit の skills ディレクトリが見つかりません: $FF_SKILLS_DIR" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "✗ jq is required" >&2; exit 1; }
[ -f "$MARKET" ] || { echo "✗ marketplace.json が見つかりません: $MARKET" >&2; exit 1; }

# Issue #141 で移行した14手順。将来 skill が増えてもよいが、この14件の欠落は
# Codex 対応範囲の後退なので fail-closed で拒否する（ff-dev-toolkit 固有）。
MIGRATED_SKILLS=(
  ace-curate ace-setup assess-impact close-issue create-issue init-docs
  merge-cleanup multi-explore multi-implement multi-review pre-commit-check
  refine-issue init-agents-md validate-docs
)
for migrated in "${MIGRATED_SKILLS[@]}"; do
  [ -s "$FF_SKILLS_DIR/$migrated/SKILL.md" ] || {
    echo "✗ Issue #141 の移行対象 skill が見つからないか空です: $migrated" >&2
    exit 1
  }
done

# Issue #141 で commands/*.md は同名 skills/*/SKILL.md へ正本移行した。
# legacy command を再追加すると Codex から見えない第2正本が復活するため拒否する
# （ff-dev-toolkit 固有）。
if [ -d "$PLUGIN_ROOT/commands" ] && find "$PLUGIN_ROOT/commands" -type f -name '*.md' -print -quit | grep . >/dev/null; then
  echo "✗ legacy commands/*.md が残っています。skills/<name>/SKILL.md を単一正本にしてください" >&2
  exit 1
fi

# `disable-model-invocation` を意図的に許容する skill 名（"<plugin>/<skill>" 形式）。
# 追加するときは必ず理由をコメントで残す（例: 人間が発火タイミングを決めるべき
# 対話専用コマンドで、ワークフロー正本が自動実行を要求していない）。
ALLOWLIST=()

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

is_allowlisted() {
  local name="$1" entry
  for entry in ${ALLOWLIST[@]+"${ALLOWLIST[@]}"}; do
    [ "$entry" = "$name" ] && return 0
  done
  return 1
}

# 観測台帳 OBS-042 / OBS-133 発: pre-commit-check の手順 6「staged 内容と作業ツリーの
# 一致確認」・手順 7「staged shell ファイルの単体チェック」・手順 8「staged ファイル種別
# ごとの静的 suite プリフライト」・手順 9 の出力テンプレートの各節が消えないことを pin
# する（節を変更したのに固定文言検査が無い状態を作らない規定。ff-dev-toolkit 固有）。
# 手順 6 は手順 7・8 の前提ゲートである。手順 7・8 は staged パスから検査対象を選ぶのに
# 実体は作業ツリーを読むので、両者が食い違うと staged 側の違反を「違反なし」と報告した
# まま commit を通す。一致確認の手順そのもの（index と作業ツリーの差分を取るコマンド）と、
# 不一致を「違反なし」ではなく判定不能へ倒す文言の双方を pin する（片方だけ残ると、
# 手順が消えても「判定不能」の語だけが散文に残って緑で通る）。
# 手順 8 の固定表は「種別 → 単体で回す静的 suite」を名指しする。名指しした suite 名が
# 実在の tests/<name>/verify.sh と一致することは下の照合が機械的に確かめる（表だけ直して
# suite を消す・改名する drift は、プリフライトの実行手順を静かに空振りさせるため）。
# shellcheck source=../lib/section-scope.sh
. "$SCRIPT_DIR/../lib/section-scope.sh"

PRE_COMMIT_SKILL="$PLUGIN_ROOT/skills/pre-commit-check/SKILL.md"
[ -s "$PRE_COMMIT_SKILL" ] || { echo "✗ pre-commit-check/SKILL.md が見つかりません: $PRE_COMMIT_SKILL" >&2; exit 1; }

check_pre_commit_shell_step() {
  local heading="$1" needle="$2" label="$3" reason
  if reason="$(section_scope_contains "$PRE_COMMIT_SKILL" "$heading" "$needle")"; then
    ok "pre-commit-check — $label"
  else
    bad "pre-commit-check — ${label}（${reason}）"
  fi
}

PRE_COMMIT_CONSISTENCY_HEADING='### 6. staged 内容と作業ツリーの一致確認'
PRE_COMMIT_SHELL_HEADING='### 7. staged shell ファイルの単体チェック'
PRE_COMMIT_OUTPUT_HEADING='### 9. 結果の出力'

# 手順 6（手順 7・8 の前提ゲート）。針はコード行・判定規則そのものを指す — 同じ語が
# 散文にも現れる針だと、実体を消しても散文が残って緑で通る。
check_pre_commit_shell_step "$PRE_COMMIT_CONSISTENCY_HEADING" 'git diff --name-only --' \
  'index と作業ツリーの差分を取る一致確認コマンド'
check_pre_commit_shell_step "$PRE_COMMIT_CONSISTENCY_HEADING" '不一致のため判定不能' \
  '不一致を「判定不能」として報告する規定'
check_pre_commit_shell_step "$PRE_COMMIT_CONSISTENCY_HEADING" '「違反なし」とは書かない' \
  '判定不能を「違反なし」と書かない（緑扱いにしない）規定'
check_pre_commit_shell_step "$PRE_COMMIT_CONSISTENCY_HEADING" 'git add <名指ししたファイル>' \
  '不一致時に利用者が取る次の一手（stage し直して回し直す）の案内'

check_pre_commit_shell_step "$PRE_COMMIT_SHELL_HEADING" 'mbcs_scan' 'mbcs_scan の呼び出し記述'
check_pre_commit_shell_step "$PRE_COMMIT_SHELL_HEADING" 'exit_code_scan' 'exit_code_scan の呼び出し記述'
check_pre_commit_shell_step "$PRE_COMMIT_SHELL_HEADING" '1 ファイルずつ' 'mbcs_scan/exit_code_scan を 1 ファイルずつ呼ぶ規定（バッチ呼び出しはファイル境界をまたいで行番号・内容が破損する）'
check_pre_commit_shell_step "$PRE_COMMIT_SHELL_HEADING" '検査不能' '検査不能→commit へ進まない fail-closed の記述'
check_pre_commit_shell_step "$PRE_COMMIT_SHELL_HEADING" '手順 6 の一致確認' \
  '手順 6 が不一致だったファイルを判定不能として扱う委譲'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" 'shell 単体チェック' '出力テンプレートの shell 単体チェック節'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '✅ 違反なし' '出力テンプレート4状態: 違反なし'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '❌ 違反あり' '出力テンプレート4状態: 違反あり'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '○ 対象なし' '出力テンプレート4状態: 対象なし'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '❌ 検査不能' '出力テンプレート4状態: 検査不能'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '### staged 内容と作業ツリーの一致確認' \
  '出力テンプレートの一致確認節'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '❌ 不一致のため判定不能' \
  '出力テンプレート: 不一致のため判定不能の状態'

PRE_COMMIT_PREFLIGHT_HEADING='### 8. staged ファイル種別ごとの静的 suite プリフライト'
PRE_COMMIT_TABLE_HEADING='#### 種別 → 単体で回す静的 suite（固定表）'
PRE_COMMIT_STEPS_HEADING='#### プリフライトの実行手順'
PRE_COMMIT_BYTES_HEADING='#### staged SKILL 本線の容量'
check_pre_commit_shell_step "$PRE_COMMIT_BYTES_HEADING" 'skill_byte_scan "$r"' \
  'staged SKILLの軽量容量検査を呼ぶ'
check_pre_commit_shell_step "$PRE_COMMIT_BYTES_HEADING" 'index の blob' \
  '容量はcommitされるindexを測る'
check_pre_commit_shell_step "$PRE_COMMIT_BYTES_HEADING" 'commit へ進まない' \
  '容量超過と未検査ではcommitへ進まない'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| E. 断片内容（Bへの条件付き追加） | `changelog.d/*.md` が staged（ACMR）。README.md と下位ディレクトリは除く | `changelog-fragments` |' \
  '断片suiteは対象断片をstageした回だけ追加'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '# E が当たった回だけ（断片が無い回は B に追加しない）' \
  '断片無しの回にBの判定を変えない実行例'

# 手順 8 の散文が持つべき規定。プリフライトは全件ゲートの絞り込みではないこと（全件ゲートの
# 既定を変更連動選択にする設計を退けた過去の判断との整合）、監視 glob を持たない固定表で
# あること、「対象なし」と「実行できなかった」を「違反なし」へ倒さないことを pin する。
check_pre_commit_shell_step "$PRE_COMMIT_PREFLIGHT_HEADING" '全件ゲートを置き換えない' \
  'プリフライトが全件ゲートを置き換えない規定'
check_pre_commit_shell_step "$PRE_COMMIT_PREFLIGHT_HEADING" '監視 glob ではなく固定表' \
  '監視 glob を持たず固定表で名指しする規定'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| A. 配布 Markdown | `plugins/ff-dev-toolkit/docs-template/**/*.md` または `plugins/ff-dev-toolkit/skills/**/*.md` | `docs-gates` / `plugin-root-contract` / `skill-references-existence` |' \
  '種別 A が skill-references-existence（GitHub 操作案内の署名ずれ検査）を名指しする'
if pre_commit_steps_body="$(section_scope_extract "$PRE_COMMIT_SKILL" "$PRE_COMMIT_STEPS_HEADING")"; then
  case $'\n'"$pre_commit_steps_body"$'\n' in
    *$'\n''bash plugins/ff-dev-toolkit/tests/skill-references-existence/verify.sh'$'\n'*)
      ok "pre-commit-check — 実行手順に skill-references-existence の単体実行コマンドがある（行完全一致）"
      ;;
    *)
      bad "pre-commit-check — 実行手順に skill-references-existence の単体実行コマンドがありません（コメントアウトや改変を検出）"
      ;;
  esac
else
  bad "pre-commit-check — プリフライトの実行手順節を切り出せません（${pre_commit_steps_body}）"
fi
check_pre_commit_shell_step "$PRE_COMMIT_PREFLIGHT_HEADING" '種別 J の `run-all` と種別 C の `shellcheck`・`shellcheck-part2` は単体でも数分かかる' \
  '種別 J の run-all と種別 C の shellcheck・shellcheck-part2 は単体でも数分かかる実測'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '種別 C・J は他の suite と分けて回す' \
  '種別 C・J を他の suite と分けて回す起動'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '1 つでも非 0 なら非 0 で終わる' \
  '種別 C・J 以外をまとめたスクリプトは 1 つでも非 0 なら非 0 で終わる'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '既定 timeout（実測の環境では 120 秒）を超えうるときは、その 1 行に合計を超える timeout を明示するか、呼び出しを分ける' \
  '種別 C・J 以外の合計が既定 timeout を超えるときは timeout を明示するか分ける'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '親が、手順 6 を実行した worktree で、最初から background で起動し' \
  '親が run-all を手順 6 の worktree で最初から background で起動する'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" 'サブエージェントが回すときは、実測の数分を超える timeout をその呼び出しに明示する。foreground で完了を待つ' \
  'shellcheck はサブエージェントが timeout を明示して foreground で待つ'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" 'bash "<script>" > "<log>" 2>&1; rc=$?; echo "EXIT=$rc"; exit $rc' \
  '複数 suite を終了コードガードに止められない 1 行で呼ぶ'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" 'path を変数に入れない' \
  '起動 1 行の path を変数に入れない'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" 'worktree のルート（`git rev-parse --show-toplevel` の絶対パス）' \
  'スクリプト内の suite コマンドを手順 6 の worktree ルートからの絶対パスにする'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '終了コードをそのまま `exit` する' \
  '種別 C・J のスクリプトは suite の終了コードを丸めずに返す'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" 'foreground の上限 600 秒を安全な上限にはできない' \
  'run-all は foreground の上限 600 秒を安全な上限にできない'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '`run-all` はサブエージェントへ委譲しない' \
  '上限を超えうる run-all は親が回しサブエージェントへ委譲しない'
pre_commit_old_claim="$(awk 'index($0, "いずれも単体なら 1 分未満") { c++ } END { print c + 0 }' "$PRE_COMMIT_SKILL")"
case "$pre_commit_old_claim" in
  0) ok "pre-commit-check — 固定表の suite を一律に 1 分未満とする文が無い" ;;
  *) bad "pre-commit-check — 固定表の suite を一律に 1 分未満とする文が ${pre_commit_old_claim} 件残っている" ;;
esac
PRE_COMMIT_SELFTEST_HEADING='#### 変更 suite の対の selftest'
check_pre_commit_shell_step "$PRE_COMMIT_SELFTEST_HEADING" '1 分を超える selftest も foreground で完了を待つ' \
  'selftest は 1 分を超えても foreground で待つ'
check_pre_commit_shell_step "$PRE_COMMIT_SELFTEST_HEADING" '上の判定器 `precommit_suites_scan`（一覧・`--run`）が含む' \
  '対の selftest は判定器 precommit_suites_scan に統合されている'
pre_commit_separate_selftest="$(awk 'index($0, "selftest_pairs_scan") { c++ } END { print c + 0 }' "$PRE_COMMIT_SKILL")"
case "$pre_commit_separate_selftest" in
  0) ok "pre-commit-check — SKILL.md に判定器と別の selftest_pairs_scan 呼び出し手順が残っていない" ;;
  *) bad "pre-commit-check — SKILL.md に判定器と別の selftest_pairs_scan 呼び出しが ${pre_commit_separate_selftest} 件残っている（判定器へ統合済み）" ;;
esac
PRECOMMIT_SELFTEST_LIB="$PLUGIN_ROOT/tests/lib/precommit-selftest-pairs.sh"
# shellcheck disable=SC1090
if [ -s "$PRECOMMIT_SELFTEST_LIB" ] && ( . "$PRECOMMIT_SELFTEST_LIB" && declare -F selftest_pairs_list >/dev/null ); then
  ok "pre-commit-check — 判定器が呼ぶ対の selftest 導出 lib（selftest_pairs_list）が実在する"
else
  bad "pre-commit-check — 判定器が呼ぶ対の selftest 導出 lib（tests/lib/precommit-selftest-pairs.sh の selftest_pairs_list）がありません"
fi
check_pre_commit_shell_step "$PRE_COMMIT_PREFLIGHT_HEADING" '対象なし' \
  '該当種別が無いときは「対象なし」として 1 行で報告する規定'
check_pre_commit_shell_step "$PRE_COMMIT_PREFLIGHT_HEADING" '手順 6 の一致確認' \
  '手順 6 が不一致なら本手順を緑扱いにしない委譲'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '実行できなかった' \
  '「実行できなかった」と「違反なし」を区別する fail-closed の記述'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '違反なしへ倒さない' \
  'suite 不在・依存不足・skip を違反なしへ倒さない規定'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" 'ff_host_is_msys' \
  'MSYS では字下げした部分 skip も実行できなかったとする判定'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" 'WSL のホームディレクトリ配下へ clone' \
  'MSYS で実行できなかったときの次の一手'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '静的 suite プリフライト' \
  '出力テンプレートの静的 suite プリフライト節'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '❌ 実行できなかった' \
  '出力テンプレート: プリフライトの「実行できなかった」状態'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" 'WSL のホームディレクトリ配下へ clone' \
  '出力テンプレートが WSL の次の一手を名指しする'

# 手順 8 の実行ビット検査（Issue `#1741` / bundle `#1758` / OBS-206）。新規 suite / hook の
# 実行ビット欠落を commit 前に赤にする呼び出し（exec_bit_scan）と、判定材料が取れない回を
# 「違反なし」でも「対象なし」でもない「実行ビット未検査」として報告する規定を pin する。
# exec_bit_scan の振る舞い（rc と出力の対応）は tests/precommit-exec-bit が fixture で固定する。
PRE_COMMIT_EXECBIT_HEADING='#### 実行ビット検査（新規 suite / hook）'
check_pre_commit_shell_step "$PRE_COMMIT_EXECBIT_HEADING" '[ -f "$f" ] || { echo "実行ビット未検査: $f がありません" >&2; exit 2; }; . "$f" || exit 2; exec_bit_scan "$r"' \
  '実行ビット検査の呼び出しコマンド（exec_bit_scan）'
check_pre_commit_shell_step "$PRE_COMMIT_EXECBIT_HEADING" 'git diff --cached --raw' \
  '実行ビットの判定材料が index 側 mode（git diff --cached --raw）である規定'
check_pre_commit_shell_step "$PRE_COMMIT_EXECBIT_HEADING" '| 2 | stderr の `実行ビット未検査: <理由>` |' \
  '判定材料を取得できない回を「実行ビット未検査」として緑にしない規定'
check_pre_commit_shell_step "$PRE_COMMIT_EXECBIT_HEADING" '| 0 | `exec-bit: none` | 対象なし（「違反なし」とは書かない） |' \
  '対象なしを「違反なし」と書かない規定'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '### 実行ビット（新規 suite / hook）' \
  '出力テンプレートの実行ビット節'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '❌ 実行ビット未検査' \
  '出力テンプレート: 実行ビット未検査の状態'

# 手順 8 の種別 D（docs 仕様文書）と version claim / changelog 断片（bundle `#1913` / OBS-259 /
# OBS-190 / OBS-099）。D 行が 2 suite を名指しすること・B 行が skill-count-consistency を名指し
# すること、D が当たらない回を他種別の判定へ波及させない規定、claim validator と
# changelog_fragment_scan の呼び出し・判定不能の状態を pin する。changelog_fragment_scan の
# 振る舞い（rc と出力の対応）は tests/precommit-exec-bit が fixture で固定する。
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| D. docs 仕様文書 | リポジトリ直下の `docs/**/*.md`' \
  '固定表の種別 D（リポジトリ直下の docs 仕様文書）'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| `docs-version-changelog` / `docs-frontmatter-repo` |' \
  '種別 D が docs-version-changelog と docs-frontmatter-repo を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| `sync-forbidden-patterns` / `skill-count-consistency` |' \
  '種別 B が skill-count-consistency（FF_* 等の公開面分類）を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '種別 D だけが当たらない回' \
  '種別 D が当たらない回は「対象なし」と報告し A〜C の判定を変えない規定'
PRE_COMMIT_VERSION_HEADING='#### version claim と changelog 断片'
check_pre_commit_shell_step "$PRE_COMMIT_VERSION_HEADING" 'bash plugins/ff-dev-toolkit/scripts/check-version-claims.sh' \
  'version claim の検査を同梱 claim validator へ委ねる呼び出し'
check_pre_commit_shell_step "$PRE_COMMIT_VERSION_HEADING" '「HEAD より先行しています。rebase 後に再実行してください」なら' \
  'claim validator の鮮度由来の非 0 を判定不能（rebase 後に再実行）として報告する規定'
check_pre_commit_shell_step "$PRE_COMMIT_VERSION_HEADING" 'f="$r/plugins/ff-dev-toolkit/tests/lib/changelog-fragment-guard.sh"; if [ ! -d "$r/plugins/ff-dev-toolkit/tests" ]; then echo "changelog-fragment: none"; exit 0; fi;' \
  'changelog 断片検査の lib の位置と非適用（消費側プロジェクト）の判定'
check_pre_commit_shell_step "$PRE_COMMIT_VERSION_HEADING" '[ -f "$f" ] || { echo "断片未検査: $f がありません" >&2; exit 2; }; . "$f" || { echo "断片未検査: $f を読み込めません" >&2; exit 2; }; changelog_fragment_scan "$r"' \
  'changelog 断片検査の呼び出しコマンド（changelog_fragment_scan）'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '--diff-filter=ACDMR -- docs .version-claims' \
  '種別 D の振り分けに staged の削除も数える規定'
check_pre_commit_shell_step "$PRE_COMMIT_VERSION_HEADING" '| 2 | stderr の `断片未検査: <理由>` |' \
  '判定材料を取得できない回を「断片未検査」として緑にしない規定'
check_pre_commit_shell_step "$PRE_COMMIT_VERSION_HEADING" '| 0 | `changelog-fragment: none` | 対象なし' \
  '断片検査の対象なしを「違反なし」と書かない規定'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '### version 随伴（claim / changelog 断片）' \
  '出力テンプレートの version 随伴節'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '❌ 断片未検査・claim 判定不能' \
  '出力テンプレート: 断片未検査・claim 判定不能の状態'
check_pre_commit_shell_step "$PRE_COMMIT_VERSION_HEADING" 'WARNだけではcommitを止めない' \
  '断片の読み直しWARNはcommitを止めずindex本文を報告する'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '⚠️ 読み直しWARN' \
  '出力テンプレートが読み直しWARNを省略しない'
if [ -f "$PLUGIN_ROOT/scripts/check-version-claims.sh" ]; then
  ok "pre-commit-check — 手順 8 が呼ぶ claim validator が実在する: scripts/check-version-claims.sh"
else
  bad "pre-commit-check — 手順 8 が呼ぶ claim validator がありません: scripts/check-version-claims.sh"
fi
if [ -f "$PLUGIN_ROOT/tests/lib/changelog-fragment-guard.sh" ]; then
  ok "pre-commit-check — 手順 8 が読む断片検査 lib が実在する: tests/lib/changelog-fragment-guard.sh"
else
  bad "pre-commit-check — 手順 8 が読む断片検査 lib がありません: tests/lib/changelog-fragment-guard.sh"
fi

# 手順 8 の種別 F（fixture consumer。OBS-237）。F 行が git-fixture-isolation を名指しすること、
# 判定器の呼び出しと「対象なし」「未検査」の状態を pin する。判定器の振る舞い（追加・利用停止・
# 削除で起動し、使わない *.sh では起動しない）は tests/git-fixture-isolation が fixture で固定する。
PRE_COMMIT_FIXTURE_HEADING='#### fixture consumer の判定'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| F. fixture consumer（判定器で決まる条件付き追加。削除だけの回も判定する） |' \
  '固定表の種別 F（fixture consumer の条件付き追加）'
check_pre_commit_shell_step "$PRE_COMMIT_CONSISTENCY_HEADING" '「fixture consumer の判定」は 1) が 0 件でも回す' \
  '削除だけの commit でも種別 F の判定器を回す規定（ACMR 一覧 0 件の「対象なし」から外す）'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| `git-fixture-isolation` |' \
  '種別 F が git-fixture-isolation を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_FIXTURE_HEADING" '. "$f" || exit 2; git_fixture_consumer_scan "$r"' \
  'fixture consumer 判定器の呼び出しコマンド（git_fixture_consumer_scan）'
check_pre_commit_shell_step "$PRE_COMMIT_FIXTURE_HEADING" '| 0 | `git-fixture-isolation: none` | 対象なし' \
  '判定器が consumer を見つけない回は F の suite を回さない規定'
check_pre_commit_shell_step "$PRE_COMMIT_FIXTURE_HEADING" '| 2 | `git-fixture 未検査: <理由>` |' \
  '判定器が読めない回を「対象なし」へ倒さない規定'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '### fixture consumer（種別 F）' \
  '出力テンプレートの fixture consumer 節'
if [ -f "$PLUGIN_ROOT/tests/lib/precommit-git-fixture.sh" ]; then
  ok "pre-commit-check — 手順 8 が読む fixture consumer 判定器が実在する: tests/lib/precommit-git-fixture.sh"
else
  bad "pre-commit-check — 手順 8 が読む fixture consumer 判定器がありません: tests/lib/precommit-git-fixture.sh"
fi

# 手順 8 の種別 G（新規 suite の追加。OBS-041）。G 行が docs-fact-drift /
# adapter-env-isolation-selftest を名指しすること、M/D だけの回に非追加であること、
# --no-renames --diff-filter=A の判定条件と手順コードの条件コメントを pin する。
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| G. 新規 suite の追加（Cへの条件付き追加） |' \
  '固定表の種別 G（新規 suite 追加の条件付き追加）'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| `docs-fact-drift` / `adapter-env-isolation-selftest` |' \
  '種別 G が docs-fact-drift と adapter-env-isolation-selftest を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '既存 suite の修正（`M`）や削除（`D`）だけの回はこの 2 本を追加せず' \
  '種別 G が既存 suite の M/D だけの回に追加しない規定'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '`git diff --cached --name-only --no-renames --diff-filter=A`' \
  '種別 G の追加判定コマンド（--no-renames --diff-filter=A）'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '# G が当たった回だけ（新規の tests/<名>/verify.sh が A で無い回は C に追加しない）' \
  '新規 suite で無い回に C へ追加しない実行例'

# 手順 8 の種別 J（ff-dev-toolkit を含む shell の回。Issue `#3228`）。run-all を種別 C から J へ移し、staged が
# すべてプラグインの外にある回に回さない。行・名指し・回さない理由・条件を依存の宣言から導かない規定・実行例の条件コメントを pin する。
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| C. shell | `*.sh`（リポジトリ内の位置は問わない） | `repository-test-contracts` / `shellcheck` / `shellcheck-part2` |' \
  '固定表の種別 C がリポジトリ全体の shell に repository-test-contracts・shellcheck・shellcheck-part2 を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| J. ff-dev-toolkit を含む shell の回（Cへの条件付き追加） | 種別 C に当たり、かつ staged（ACDMRT）に `plugins/ff-dev-toolkit/**` のパスがある回' \
  '固定表の種別 J（ff-dev-toolkit を含む shell の回の条件付き追加）'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| `run-all` |' \
  '種別 J が run-all を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" 'staged がすべてプラグインの外にある回（他のプラグインのスクリプトだけを変えた回など）には拾える違反が無いので回さない' \
  '種別 J が staged がすべてプラグインの外にある回に run-all を回さない理由'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '（`*.sh` でなくても、外へ移した削除側でも、symlink への置き換えのような種別変更でも）回す' \
  '種別 J がプラグインの中の *.sh 以外・外へ移した削除側・種別変更も数える規定'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '条件は依存の宣言から導かず、固定の接頭辞で決める（監視 glob にしない）' \
  '種別 J の条件を依存の宣言（監視 glob）から導かない規定'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '# J が当たった回だけ（staged がすべてプラグイン ff-dev-toolkit の外にある回は回さない）' \
  'staged がすべてプラグインの外にある回に run-all を回さない実行例'

# 手順 8 の種別 H（skip 理由行・許容表の変更、OBS-550）。
PRE_COMMIT_SKIPLINE_HEADING='#### skip 理由行の判定'
check_pre_commit_shell_step "$PRE_COMMIT_CONSISTENCY_HEADING" '「skip 理由行の判定」も 1) が 0 件でも回す' \
  '削除だけの commit でも種別 H の判定器を回す規定'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| H. skip 理由行・許容表（判定器で決まる条件付き追加。削除だけの回も判定する） |' \
  '固定表の種別 H（skip 理由行・許容表の条件付き追加）'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| `skip-line-contract` |' \
  '種別 H が skip-line-contract を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" 'skip の理由行に触れない変更では追加せず' \
  '種別 H が skip 理由行に触れない変更へ追加しない規定'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '# H が当たった回だけ（判定器が skip-line-contract: none の回は C に追加しない）' \
  'skip 理由行に触れない回に C へ追加しない実行例'
check_pre_commit_shell_step "$PRE_COMMIT_SKIPLINE_HEADING" '. "$f" || exit 2; skip_line_precommit_scan "$r"' \
  'skip 理由行判定器の呼び出しコマンド（skip_line_precommit_scan）'
check_pre_commit_shell_step "$PRE_COMMIT_SKIPLINE_HEADING" '| 0 | `skip-line-contract: none` | 対象なし' \
  '判定器が対象なしを返した回に H の suite を回さない規定'
check_pre_commit_shell_step "$PRE_COMMIT_SKIPLINE_HEADING" '| 2 | `skip-line 未検査: <理由>` |' \
  '判定器が読めない回を「対象なし」へ倒さない規定'
check_pre_commit_shell_step "$PRE_COMMIT_OUTPUT_HEADING" '### skip 理由行（種別 H）' \
  '出力テンプレートの skip 理由行節'
if [ -f "$PLUGIN_ROOT/tests/lib/precommit-skip-line.sh" ]; then
  ok "pre-commit-check — 手順 8 が読む skip 理由行判定器が実在する: tests/lib/precommit-skip-line.sh"
else
  bad "pre-commit-check — 手順 8 が読む skip 理由行判定器がありません: tests/lib/precommit-skip-line.sh"
fi

# 固定表（| 種別 | staged パスの条件 | 単体で回す suite |）の 3 列目が名指しする suite 名を
# 実体（tests/<name>/verify.sh）と機械照合する。表が空・行が減った・suite 名を 1 つも
# 持たない行があるときは「照合対象ゼロで緑」にならないよう fail-closed で赤にする。
# 外部コマンドは awk だけを使う（本 suite は一時領域も jq 以外の外部コマンドも要らない
# 純粋なファイル検査である。here-doc / here-string は一時ファイルを要求するので使わない）。
# 種別 A〜J（断片内容・fixture consumer・新規 suite・skip 理由行・公開配置の判定・ff-dev-toolkit の shell）。
PRE_COMMIT_TABLE_MIN_ROWS=10

# want=rows: データ行数 / want=empty: suite 名を 1 つも持たない行番号 / want=names:
# 重複除去した suite 名（空白区切り）。いずれも 1 行だけを返す。
pre_commit_table_field() {
  printf '%s\n' "$2" | awk -F'|' -v want="$1" '
    /^[[:space:]]*\|/ {
      if ($0 ~ /^[[:space:]]*\|[[:space:]]*[-:][-:[:space:]|]*$/) next
      h = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", h)
      if (h == "種別") next
      rows++
      n = split($4, parts, "`")
      hits = 0
      for (i = 2; i <= n; i += 2) {
        if (parts[i] == "") continue
        hits++
        if (!(parts[i] in seen)) { seen[parts[i]] = 1; names = names (names == "" ? "" : " ") parts[i] }
      }
      if (hits == 0) empty = empty (empty == "" ? "" : " ") rows
    }
    END {
      if (want == "rows") print rows + 0
      else if (want == "empty") print empty
      else print names
    }
  '
}

if ! pre_commit_table="$(section_scope_extract "$PRE_COMMIT_SKILL" "$PRE_COMMIT_TABLE_HEADING")"; then
  bad "pre-commit-check — 種別→suite 固定表を切り出せません（${pre_commit_table}）"
else
  pre_commit_rows="$(pre_commit_table_field rows "$pre_commit_table")"
  pre_commit_empty="$(pre_commit_table_field empty "$pre_commit_table")"
  pre_commit_suites="$(pre_commit_table_field names "$pre_commit_table")"

  case "$pre_commit_rows" in
    ''|*[!0-9]*)
      bad "pre-commit-check — 種別→suite 固定表の行数を数えられません（表の形が変わっています）"
      ;;
    *)
      if [ "$pre_commit_rows" -lt "$PRE_COMMIT_TABLE_MIN_ROWS" ]; then
        bad "pre-commit-check — 種別→suite 固定表の行が ${pre_commit_rows} 件です（${PRE_COMMIT_TABLE_MIN_ROWS} 系統以上であること）"
      else
        ok "pre-commit-check — 種別→suite 固定表が ${pre_commit_rows} 系統ある"
      fi
      ;;
  esac

  if [ -n "$pre_commit_empty" ]; then
    bad "pre-commit-check — 種別→suite 固定表に suite 名を 1 つも名指ししない行があります（行: ${pre_commit_empty}）"
  fi

  if [ -z "$pre_commit_suites" ]; then
    bad "pre-commit-check — 種別→suite 固定表から suite 名を 1 件も抽出できません（照合が空振りします）"
  else
    # suite 名に空白は入らない前提で単語分割して回す（分割は意図的）。
    # shellcheck disable=SC2086
    for pre_commit_suite in $pre_commit_suites; do
      case "$pre_commit_suite" in
        *[!A-Za-z0-9._-]*)
          bad "pre-commit-check — 固定表の suite 名に使えない文字があります: ${pre_commit_suite}"
          continue
          ;;
      esac
      if [ -f "$PLUGIN_ROOT/tests/$pre_commit_suite/verify.sh" ]; then
        ok "pre-commit-check — 固定表の suite 名が実在する: tests/${pre_commit_suite}/verify.sh"
      else
        bad "pre-commit-check — 固定表の suite 名に対応する実体がありません: tests/${pre_commit_suite}/verify.sh"
      fi
    done
  fi
fi

# 手順 8 の一括判定器（Issue `#3027` / OBS-461 / OBS-224 / OBS-304）。固定表の「種別 suite」の組を
# 判定器の写し（tests/lib/precommit-suites.sh の precommit_suites_table）と双方向に照合し、写しの種別ごとに
# 判定（_precommit_kind_hit_<種別>）があることを確かめる。表に行・suite を足したのに判定器が拾わない回、
# 判定器だけが持つ組がある回、判定の無い種別がある回を赤にする。判定器の振る舞い（振り分け・--run の
# 集計・種別 I の一時 commit・依存の宣言と時間予算）は tests/precommit-suites が fixture で固定する。
PRECOMMIT_SUITES_LIB="$PLUGIN_ROOT/tests/lib/precommit-suites.sh"
PRE_COMMIT_PUBLIC_HEADING='#### 公開配置の判定（種別 I）'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| I. 公開配置（判定器で決まる条件付き追加） |' \
  '固定表の種別 I（公開配置の条件付き追加）'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" '| `public-layout` |' \
  '種別 I が public-layout を名指しする'
check_pre_commit_shell_step "$PRE_COMMIT_TABLE_HEADING" 'コメント・空行だけの変更（依存の宣言の追加など）と、除外名簿に載った suite' \
  '種別 I がコメントだけの変更と除外名簿の suite を対象にしない規定'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '. "$f" || exit 2; precommit_suites_scan "$r"'"'" \
  '固定表の一覧を一括判定器で出す呼び出し'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '. "$f" || exit 2; precommit_suites_scan "$r" --run'"'" \
  '固定表の suite を一括判定器で回す呼び出し'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '. "$f" || exit 2; precommit_suites_scan "$r" --light'"'" \
  '軽量手順で依存の宣言と時間予算を一括判定器で確かめる呼び出し'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '| 1 | `precommit-suites: failed … time-budget over' \
  '時間予算の超過を赤として報告する規定'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '当たった suite を手で選ばない' \
  '当たった suite を手で選ばない規定（固定表の一部を落とさない）'
check_pre_commit_shell_step "$PRE_COMMIT_STEPS_HEADING" '| 2 | `precommit-suite result: NOT-RUN <理由> <path>`' \
  '一括判定器の「実行できなかった」を違反なしへ倒さない規定'
check_pre_commit_shell_step "$PRE_COMMIT_PUBLIC_HEADING" '**HEAD** を展開して' \
  'public-layout が HEAD を展開する前提（commit 前にそのまま回すと前の commit を検査する）'
check_pre_commit_shell_step "$PRE_COMMIT_PUBLIC_HEADING" 'index を一時 commit（ref は動かさない）に固め' \
  '--run が staged を一時 commit に固めて public-layout を回す規定'
check_pre_commit_shell_step "$PRE_COMMIT_PUBLIC_HEADING" '`EXCLUDED_SSOT_SUITES` を **index** から読み' \
  '除外名簿を index から読む規定'
check_pre_commit_shell_step "$PRE_COMMIT_PUBLIC_HEADING" '「対象なし」とは書かず' \
  '除外名簿を読めない回を「対象なし」へ倒さない規定'

# 表の「種別 suite」の組を 1 行ずつ出す（種別は表の 1 列目＝awk の $2 の先頭の英大文字 1 字。見出し行は
# 見出しセルが「種別」と完全一致する行だけ — ラベルに「種別」を含むデータ行を読み飛ばさない。書式外の行は ?KIND 行にして赤へ）
pre_commit_table_pairs() {
  printf '%s\n' "$1" | awk -F'|' '
    /^[[:space:]]*\|/ {
      if ($0 ~ /^[[:space:]]*\|[[:space:]]*[-:][-:[:space:]|]*$/) next
      k = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
      if (k == "種別") next
      if (k !~ /^[A-Z]\./) { print "?KIND " k; next }
      k = substr(k, 1, 1)
      n = split($4, parts, "`")
      for (i = 2; i <= n; i += 2) if (parts[i] != "") print k " " parts[i]
    }'
}

if [ ! -s "$PRECOMMIT_SUITES_LIB" ]; then
  bad "pre-commit-check — 手順 8 が呼ぶ一括判定器がありません: tests/lib/precommit-suites.sh"
elif [ -z "${pre_commit_table:-}" ]; then
  bad "pre-commit-check — 固定表を切り出せないので一括判定器の写しと照合できません"
else
  ok "pre-commit-check — 手順 8 が呼ぶ一括判定器が実在する: tests/lib/precommit-suites.sh"
  pre_commit_lib_pairs="$( . "$PRECOMMIT_SUITES_LIB" && precommit_suites_table )" || pre_commit_lib_pairs=''
  pre_commit_md_pairs="$(pre_commit_table_pairs "$pre_commit_table")"
  pre_commit_pair_diff="$(printf '%s\n@@SEP@@\n%s\n' "$pre_commit_md_pairs" "$pre_commit_lib_pairs" | awk '
    $0 == "@@SEP@@" { s = 1; next }
    NF == 0 { next }
    !s { md[$0] = 1; nmd++; next }
    { lib[$0] = 1; nlib++ }
    END {
      if (nmd == 0) out = out "表から組を読めません; "
      if (nlib == 0) out = out "判定器の写しから組を読めません; "
      for (k in md) if (!(k in lib)) out = out "表だけにある: " k "; "
      for (k in lib) if (!(k in md)) out = out "判定器だけにある: " k "; "
      printf "%s", out
    }')"
  if [ -z "$pre_commit_pair_diff" ]; then
    ok "pre-commit-check — 固定表の種別と suite の組が一括判定器の写し（precommit_suites_table）と一致する"
  else
    bad "pre-commit-check — 固定表と一括判定器の写しが食い違います（${pre_commit_pair_diff}）"
  fi
  # 同じ種別の行を足して既存と同じ suite を名指すと、組の照合では集約されて見えない（判定器が新しい条件を
  # 拾わないまま緑になる）。種別は 1 行ずつに限る
  pre_commit_dup_kinds="$(printf '%s\n' "$pre_commit_table" | awk -F'|' '
    /^[[:space:]]*\|/ {
      if ($0 ~ /^[[:space:]]*\|[[:space:]]*[-:][-:[:space:]|]*$/) next
      k = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
      if (k == "種別" || k !~ /^[A-Z]\./) next
      k = substr(k, 1, 1)
      if (seen[k]++ == 1) out = out k " "
    }
    END { printf "%s", out }')"
  if [ -z "$pre_commit_dup_kinds" ]; then
    ok "pre-commit-check — 固定表の種別はそれぞれ 1 行だけ"
  else
    bad "pre-commit-check — 固定表に同じ種別の行が複数あります（判定器の写しとの照合で集約されて見えない）: ${pre_commit_dup_kinds}"
  fi
  pre_commit_missing_kinds="$( . "$PRECOMMIT_SUITES_LIB" || exit 2
    for pre_commit_kind in $(printf '%s\n' "$pre_commit_lib_pairs" | awk 'NF { if (!($1 in s)) { s[$1] = 1; printf "%s ", $1 } }'); do
      declare -F "_precommit_kind_hit_${pre_commit_kind}" >/dev/null || printf '%s ' "$pre_commit_kind"
    done )" || pre_commit_missing_kinds='（判定器を読めません）'
  if [ -z "$pre_commit_lib_pairs" ]; then
    bad "pre-commit-check — 一括判定器の写しが空なので種別ごとの判定を確かめられません"
  elif [ -z "$pre_commit_missing_kinds" ]; then
    ok "pre-commit-check — 一括判定器の写しの種別すべてに判定（_precommit_kind_hit_<種別>）がある"
  else
    bad "pre-commit-check — 一括判定器に判定の無い種別があります: ${pre_commit_missing_kinds}"
  fi
fi

# frontmatter（先頭 `---` から 2 つ目の `---` まで）を stdout へ出す。
# CR は落とす（CRLF ファイルで `/^---$/` が一致せず、抽出が静かに空になるのを防ぐ）。
extract_frontmatter() {
  awk '{ sub(/\r$/, "") } /^---$/{ n++; next } n==1{ print } n==2{ exit }' "$1"
}

echo "== Skill frontmatter・単一正本ポリシー検査（全プラグイン） =="

shopt -s nullglob
SKILL_FILES=("$PLUGINS_DIR"/*/skills/*/SKILL.md)
shopt -u nullglob

if [ "${#SKILL_FILES[@]}" -eq 0 ]; then
  echo "✗ plugins/*/skills/*/SKILL.md が 1 件も見つかりません（検査対象ゼロは異常）" >&2
  exit 1
fi

# 走査対象の下限ガード（固定リテラルではなく marketplace.json の名簿と、実際に
# $SKILL_FILES へ寄与したプラグイン名の集合から導出）。
# marketplace.json に載る各プラグインのうち skills/ を持つものは、$SKILL_FILES に
# 1 件以上寄与していることを要求する。再 glob ではなく $SKILL_FILES の中身そのもの
# から集合を作るので、走査パスが誤って特定プラグイン（過去実績: ff-dev-toolkit
# のみ）へ縮んだ場合も確実に検出できる（fail-closed）。
# source が git-subdir（別リポジトリの subdirectory から配布。社内専用の ff-agent-press は別の非公開
# リポジトリから配る）のエントリは、スキルの実体が本リポジトリに無いので下限ガードの対象外にする。
# 名前は出力に残す（黙って名簿から消えたように見せない）。url / path の書式と同名の実体が plugins/ に
# 無いことは plugin-description-enumeration が見る。
# source が github で plugins/<name> を持たないエントリ（配布専用の別リポジトリのルートから配る。
# Issue `#3033`）も同じく対象外にする。実体を持つ github
# エントリ（ff-work-toolkit の生成元）は今までどおり下限ガードに掛ける。github エントリのうち実体を
# 置かないものはリポジトリルートの scripts/marketplace-external-github.tsv で宣言し、宣言した名前だけを
# 外す。宣言の書式・repo の照合は plugin-description-enumeration が見る。
MARKET_EXTERNAL_NAMES="$(jq -r '.plugins[] | select((.source | type) == "object" and .source.source == "git-subdir") | .name' "$MARKET")"
# 外すのは、リポジトリルートの scripts/marketplace-external-github.tsv に宣言した名前だけ（宣言の無い
# github エントリは実体が消えると下限ガードで赤。ff-work-toolkit の生成元を消した形を外部扱いにしない）。
EXT_GH_FILE="$REPO_ROOT/scripts/marketplace-external-github.tsv"
DECLARED_GH_NAMES=''
if [ -e "$EXT_GH_FILE" ]; then
  if ! DECLARED_GH_NAMES="$(awk -F'\t' '!/^[[:space:]]*(#|$)/ { print $1 }' "$EXT_GH_FILE")"; then
    echo "✗ 外部 github 名簿を読めません: $EXT_GH_FILE" >&2
    exit 1
  fi
fi
MARKET_EXTERNAL_GH_NAMES=''
while IFS= read -r gh_name; do
  [ -n "$gh_name" ] || continue
  [ -e "$PLUGINS_DIR/$gh_name" ] && continue
  case $'\n'"$DECLARED_GH_NAMES"$'\n' in
    *$'\n'"$gh_name"$'\n'*) ;;
    *) continue ;;
  esac
  MARKET_EXTERNAL_GH_NAMES="${MARKET_EXTERNAL_GH_NAMES}${gh_name}"$'\n'
done <<< "$(jq -r '.plugins[] | select((.source | type) == "object" and .source.source == "github") | .name' "$MARKET")"
MARKET_PLUGIN_NAMES="$(comm -23 <(jq -r '.plugins[].name' "$MARKET" | sort -u) <(printf '%s\n%s\n' "$MARKET_EXTERNAL_NAMES" "$MARKET_EXTERNAL_GH_NAMES" | sed '/^$/d' | sort -u))"
if [ -z "$MARKET_PLUGIN_NAMES" ]; then
  echo "✗ marketplace.json の plugins[]（git-subdir・実体の無い github 以外）が空です: $MARKET" >&2
  exit 1
fi
while IFS= read -r external_name; do
  [ -n "$external_name" ] || continue
  echo "  ○ ${external_name}: source が git-subdir（別リポジトリから配布）のため、本リポジトリの skills/ は走査対象外"
done <<< "$MARKET_EXTERNAL_NAMES"
while IFS= read -r external_name; do
  [ -n "$external_name" ] || continue
  echo "  ○ ${external_name}: source が github で plugins/${external_name} を持たない（別リポジトリのルートから配布）ため、本リポジトリの skills/ は走査対象外"
done <<< "$MARKET_EXTERNAL_GH_NAMES"

# skills/ を持たないプラグインの明示除外リスト（"理由" 付きで追加する）。
# ff-dev-hooks は Codex CLI 向けの独立フックプラグイン（skills/ を持たず hooks のみ配布。ADR-102）。
NO_SKILLS_PLUGINS=(
  "ff-dev-hooks"
)

# $SKILL_FILES から実際に走査されたプラグイン名の集合を作る（bash 3.2 に連想配列が
# 無いため、改行区切り文字列 + case 前方一致で「含まれるか」を照合する）。
SCANNED_PLUGIN_NAMES=""
for file in "${SKILL_FILES[@]}"; do
  scanned_plugin="$(basename "$(dirname "$(dirname "$(dirname "$file")")")")"
  case $'\n'"$SCANNED_PLUGIN_NAMES"$'\n' in
    *$'\n'"$scanned_plugin"$'\n'*) ;;
    *) SCANNED_PLUGIN_NAMES="${SCANNED_PLUGIN_NAMES}${SCANNED_PLUGIN_NAMES:+$'\n'}${scanned_plugin}" ;;
  esac
done

while IFS= read -r plugin_name; do
  [ -n "$plugin_name" ] || continue

  is_excluded=0
  for excluded in ${NO_SKILLS_PLUGINS[@]+"${NO_SKILLS_PLUGINS[@]}"}; do
    if [ "$excluded" = "$plugin_name" ]; then
      is_excluded=1
      break
    fi
  done
  if [ "$is_excluded" -eq 1 ]; then
    echo "  ○ ${plugin_name}: NO_SKILLS_PLUGINS により skills/ 不在を許容"
    continue
  fi

  plugin_skills_dir="$PLUGINS_DIR/$plugin_name/skills"
  if [ ! -d "$plugin_skills_dir" ]; then
    echo "✗ ${plugin_name}: marketplace.json に掲載されていますが skills/ がありません（skills/ を持たないなら理由付きで NO_SKILLS_PLUGINS へ追加してください）" >&2
    exit 1
  fi

  case $'\n'"$SCANNED_PLUGIN_NAMES"$'\n' in
    *$'\n'"$plugin_name"$'\n'*) ;;
    *)
      echo "✗ ${plugin_name}: skills/ はあるのに走査対象（変数 SKILL_FILES）に含まれていません（走査範囲が縮んでいる可能性）" >&2
      exit 1
      ;;
  esac
done <<< "$MARKET_PLUGIN_NAMES"
echo "  ○ marketplace.json の全プラグイン（git-subdir・実体の無い github を除く）が走査対象に 1 件以上寄与（下限ガード）"

for file in "${SKILL_FILES[@]}"; do
  skill_dir_name="$(basename "$(dirname "$file")")"
  plugin_name="$(basename "$(dirname "$(dirname "$(dirname "$file")")")")"
  name="${plugin_name}/${skill_dir_name}"
  case "$file" in
    "$PLUGIN_ROOT"/*) is_ff_dev_toolkit=1 ;;
    *) is_ff_dev_toolkit=0 ;;
  esac

  # 先頭行が正確に `---` であることを要求する。BOM 付き・先頭空行・別形式のときは
  # frontmatter を特定できないので、黙って pass させず loud に落とす
  # （負の主張の検査は「本当に見たのか」を先に確かめないと自己無効化する）。
  if ! first_line="$(head -n 1 "$file")"; then
    bad "$name — 先頭行を読み取れませんでした"
    continue
  fi
  first_line="${first_line%$'\r'}"
  if [ "$first_line" != "---" ]; then
    bad "$name — 先頭行が '---' ではありません（BOM / 先頭空行 / frontmatter 無し）: $(printf '%q' "$first_line")"
    continue
  fi

  # 抽出そのものの失敗を pass に埋もらせない（pipefail 下でも command substitution の
  # 終了ステータスを明示的に見る）。
  if ! frontmatter="$(extract_frontmatter "$file")"; then
    bad "$name — frontmatter の抽出に失敗しました"
    continue
  fi

  # 正の主張: 抽出結果が空でなく、既知キーを含む。これが無いと「0 行を検査して ✓」
  # という空虚な pass を許してしまう。
  if [ -z "$frontmatter" ]; then
    bad "$name — frontmatter が空です（抽出範囲を特定できていない可能性）"
    continue
  fi
  description_line="$(printf '%s\n' "$frontmatter" | grep -E '^[[:space:]]*description:' | head -n 1 || true)"
  if [ -z "$description_line" ]; then
    bad "$name — frontmatter に description: がありません（抽出範囲が誤っている可能性）"
    continue
  fi
  if ! declared_name="$(printf '%s\n' "$frontmatter" | awk -F: '!done && /^[[:space:]]*name:/{ sub(/^[^:]*:[[:space:]]*/, ""); print; done = 1 }')"; then
    bad "$name — frontmatter の name 抽出に失敗しました"
    continue
  fi
  declared_name="$(printf '%s' "$declared_name" | tr -d "\"'[:space:]")"
  if [ "$declared_name" != "$skill_dir_name" ]; then
    bad "$name — frontmatter name がディレクトリ名と一致しません: $(printf '%q' "$declared_name")"
    continue
  fi

  # description の値が未クォートで「: 」（コロン+半角スペース）を含むと、YAML
  # frontmatter の解析が壊れて name/description ごと実行時に全欠落する（ACE-57-1）。
  # ダブル/シングルクォートで囲われた値はエスケープされるため対象外にする。
  description_value="$(printf '%s' "$description_line" | sed -E 's/^[[:space:]]*description:[[:space:]]*//')"
  first_char="${description_value:0:1}"
  if [ "$first_char" != '"' ] && [ "$first_char" != "'" ]; then
    case "$description_value" in
      *": "*)
        bad "$name — description の値が未クォートで「: 」(コロン+半角スペース) を含みます（frontmatter 全欠落の実害。ACE-57-1）"
        continue
        ;;
    esac
  fi

  # description の文字数上限（claude.ai 同期の 1024。ヘッダー参照）。囲みクォートは
  # 値に含めない（末尾が同じ引用符のときだけ剥がす）。ブロックスカラー（`>` / `|`。
  # chomping 指示子付きを含む）は値が次行以降に続くので、字下げされた継続行を集めて
  # 数える — 1 行目だけを数えると「1 文字」になり、上限検査が fail-open になる。
  # 空行は段落区切りとして値の一部なので、空行で集計を打ち切らない（空行で止めると
  # 2 段落目以降が数から落ち、同じく fail-open になる）。空行自体は数に入れない。
  # 超過は `continue` で以降の検査（標準外キー等）を飛ばす（他の違反と同じ扱い）。
  # jq の length はコードポイント単位で数える。
  desc_unquoted="$description_value"
  case "$desc_unquoted" in
    '>'*|'|'*)
      desc_unquoted="$(printf '%s\n' "$frontmatter" | awk '
        !done && /^[[:space:]]*description:/ { f = 1; next }
        f && /^[[:space:]]+[^[:space:]]/ { sub(/^[[:space:]]+/, ""); printf "%s%s", (n++ ? " " : ""), $0; next }
        f && /^[[:space:]]*$/ { next }
        f { f = 0; done = 1 }
      ')"
      ;;
    *)
      if [ "$first_char" = '"' ] || [ "$first_char" = "'" ]; then
        last_char="${desc_unquoted: -1}"
        desc_unquoted="${desc_unquoted#?}"
        if [ "$last_char" = "$first_char" ]; then desc_unquoted="${desc_unquoted%?}"; fi
      fi
      ;;
  esac
  if ! desc_len="$(jq -rn --arg s "$desc_unquoted" '$s | length')"; then
    bad "$name — description の文字数を数えられませんでした（jq）"
    continue
  fi
  if [ "$desc_len" -gt "$SKILL_DESC_MAX" ]; then
    bad "$name — description が ${SKILL_DESC_MAX} 文字を超えています（実測 ${desc_len} 文字。claude.ai のマーケットプレイス同期が ${SKILL_DESC_MAX} 文字で打ち切る）"
    continue
  fi

  unsupported_keys="$(printf '%s\n' "$frontmatter" | awk -F: '
    /^[A-Za-z0-9_-]+:/ {
      key=$1
      if (key != "name" && key != "description" && key != "license" &&
          key != "allowed-tools" && key != "metadata") print key
    }
  ')"
  if [ -n "$unsupported_keys" ]; then
    bad "$name — Agent Skills 標準外の frontmatter key があります: $(printf '%s' "$unsupported_keys" | paste -sd, -)"
    continue
  fi

  # 以下 2 検査は ff-dev-toolkit 固有の移植性ポリシー（ヘッダー参照）。他プラグインは
  # 対象外（frontmatter とは無関係な本文の書き換えを強制しないため）。
  if [ "$is_ff_dev_toolkit" -eq 1 ]; then
    if grep -Eq '(/cache/|plugins/cache)[^`[:space:]]*/[0-9]+\.[0-9]+' "$file"; then
      bad "$name — バージョン固定 cache パスが含まれています"
      continue
    fi
    if grep -Eq 'AskUserQuestion|`(Task|Write|Edit)` ツール' "$file"; then
      bad "$name — 特定ホスト固有のツール名を必須手順に使用しています"
      continue
    fi
  fi

  # フラグ行を集める。grep の終了コード 1（不一致）は正常、2 以上は検査自体の失敗。
  set +e
  flag_lines="$(printf '%s\n' "$frontmatter" | grep -E '^[[:space:]]*disable-model-invocation:')"
  grep_status=$?
  set -e
  if [ "$grep_status" -ge 2 ]; then
    bad "$name — frontmatter の検査自体が失敗しました（grep exit ${grep_status}）"
    continue
  fi

  if [ "$grep_status" -eq 1 ]; then
    ok "$name — name/description 正常、disable-model-invocation なし"
    continue
  fi

  # 値を正規化して `false` 以外を拒否する。true / True / TRUE / 'true' / "true" /
  # yes / on / 行末コメント付き / 値を次行に書いた形（値が空になる）をまとめて捕まえる。
  offending=""
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    value="${line#*:}"
    value="${value%%#*}"
    value="$(printf '%s' "$value" | tr -d '"'"'"'[:space:]' | tr '[:upper:]' '[:lower:]')"
    if [ "$value" != "false" ]; then
      offending="$line"
      break
    fi
  done <<EOF
$flag_lines
EOF

  if [ -z "$offending" ]; then
    ok "$name — disable-model-invocation は明示 false（既定値と同じなので実害なし）"
    continue
  fi

  if is_allowlisted "$name"; then
    ok "$name — disable-model-invocation あり（ALLOWLIST 記載）"
    continue
  fi

  bad "$name — disable-model-invocation が有効になっています: $(printf '%q' "$offending")"
  echo "    このフラグは実体をスクリプトへ抽出した skill では破壊的操作を防げず" >&2
  echo "    （同じスクリプトを Bash から直接叩ける）、ワークフロー正本" >&2
  echo "    （docs-template の 05-operations/deployment/workflow-principles.md）が" >&2
  echo "    チェーンに置く必須ステップの可用性だけを削ります。詳細は ACE-147-1。" >&2
  echo "    真に任意の skill なら本ファイルの ALLOWLIST へ理由付きで追加してください。" >&2
done

echo ""
if [ "$FAIL" -gt 0 ]; then
  echo "✗ skill-frontmatter verify: $FAIL 件失敗" >&2
  exit 1
fi
echo "✓ skill-frontmatter verify: 全 $PASS 件 pass"
