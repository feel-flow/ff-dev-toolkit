#!/usr/bin/env bash
# 空振り検出: 作業クラス参照はknowledge-lookupの不在・空化・正本参照削除、点検の節外移動・義務弱化・記録欠落の成功扱い・事後検索の事前扱いの7変異をrc=1で検出（2026-10-24実測。無変異対照rc=0）。
# 空振り検出: 旧経路の承認参照/完成本文/保留marker/例外禁止/closeを外す5変異と旧経路文書の不在・空の2変異は各rc=1、正常対照244件pass（2026-10-29 macOS実測）。
# 空振り検出: 外部公開の正本不在・空・見出し変更と、metadata失敗/host-private条件/コメント等全書込み/完成本文/既承認/包括指示/env境界の各欠落は全10変異がrc=1（2026-10-29 macOS実測）。正常対照は240件pass。
# 空振り検出: 新チェーン表記の旧表記復元（SKILL/workflow-principles/README）と規則追加時の消す規則/強制仕組み義務の削除（promotion/filing/SKILL）の全6変異を mutation-harness.sh で実測し全件 detected（rc=1）、無変異対照は286件pass（2026-11-23 macOS実測）。
# 空振り検出: 振り返り起票 AC 境界（writing.md の行削除・post-merge 拒否削除・完了照合担当変更・仕組み変更例外削除・/retrospective ブロック改名・経路ごとの適用見出し改名・* 箇条書き配下への移動・/retrospective ブロック重複・コードフェンス包囲、filing.md の writing 参照削除・台帳書き戻し除外句削除、promotion.md の対策所在併記行削除）の赤12変異を mutation-harness.sh で実測し全件 detected（rc=1）、無害改変1変異は green-ok（rc=0）、無変異対照は295件pass（2026-11-26 macOS実測）。
# 空振り検出: ハーネス・スリム化方針/許容範囲見送り/Keep 卒業提案（workflow-principles の 3 領域絞り・段階的削減削除、promotion.md の入口判定・Keep 卒業提案・許容範囲 mitigated 削除、SKILL.md の許容範囲 mitigated・Keep 卒業提案削除、filing.md の入口接続削除、ledger.md の Keep 卒業提案削除・旧 Keep 規定復元）の赤 10 変異を mutation-harness.sh で実測し全件 detected（rc=1）、無害コメント追記 1 変異は green-ok（rc=0）、無変異対照は 306 件 pass（2026-11-29 macOS 実測）。
# 空振り検出: 振り返り直後の「作業のまとめ」と待ち/ブロック Issue 表記（Section G: git-workflow.md 見出し変更・workflow-principles.md 作業のまとめ削除・writing.md タイトル先頭待ち表記削除・retrospective/references/filing.md 改行配置規定削除）の 4 変異を隔離コピーで実測し全件 rc=1、無変異対照は rc=0（314 件 pass、2026-12-06 macOS 実測）。
#
# /retrospective の規定と、ワークフローチェーン記載の相互整合を静的検査する（Issue #540）。
#
# PR #539（Issue #538）で `/retrospective` を新設したが、規定を固定する回帰ゲートが
# 無かった。既存 suite は隣接するが対象が違う:
#   - skill-count-consistency: スキルの**件数**だけ（SKILL.md の中身は読まない）
#   - docs-fact-drift: docs/ に手書きされた**数値**だけ（docs-template / skills は対象外）
# そのため「チェーン記載が片側だけ消える」「提案上限や承認境界の文言が SKILL.md から
# 落ちる」といった変更は、既存のどの suite にも当たらない。実際に PR #539 のレビューでは
# 標準チェックリストが ACE で終わったまま（`/retrospective` を省略する導線）という
# Critical が人手で見つかっており、機械化されていないことが実測されている。
#
# 検査:
#   A. チェーン記載サイト（既定 `/merge-cleanup` → `/retrospective`、B / C 知見がある PR だけ前に `/ace-curate`）が
#      全導線に存在する（導線ごとに表記が違うので、サイトごとに固定針を持つ）
#   B. スキルの規定マーカー（提案閾値・実測限定・出力形式・承認境界・read-only 境界・
#      ask/off モード・trigger 語）が存在する。規定は本線の SKILL.md と、条件付きで読む
#      references/*.md のうち**実際に置かれたファイル**へ針を張る。SKILL.md の振り分け表が
#      各 reference を読む条件とともに名指ししていること、外部から節名で参照される見出しが
#      スキル内でちょうど 1 本であることも見る。提案上限（最大 N 件）と 1 行報告の文面は
#      **SKILL.md から導出**し、抽出できなければ赤にする（fail-closed）。上限はスキル内で
#      一意であることまで見る
#   C. 導出した上限・1 行報告・承認境界が消費側文書（git-workflow / DEPLOYMENT /
#      workflow-principles / README）へ同じ値で伝播している（片側書き換えの検出）
#   D. `/ace-curate` との責務分離の記述が双方向に残っている
#   E. 台帳直 push の base 先行ガードが「記録内容を作る前」の節に在る。**節そのものの位置**
#      （ガード節が記録手順より前）と、台帳パスが 3 箇所（フェンス・記録手順 0・書き込み節の
#      commit 形）で一致することも見る — 節スコープ針は節の移動を検出せず、パスは独立
#      リテラルなので片側だけ変えても文言検査は通るため
#
# **針は対象ファイル（節照合なら節内）でちょうど 1 行に出現すること**を要求する。0 行は
# 規定の欠落、2 行以上は写しが残った状態で、写しがあると本体を消しても緑のまま通る。
# 以前は対の selftest が針ごとに行を消して赤化を確かめていたが、grep -F の針は該当行を
# 消せば必ず赤になるので何も測っておらず（実際に固定していたのは 1 行に乗る針の本数
# だけ）、Issue `#1824` でこの 1 行判定へ置き換えて撤去した。
#
# **契約値（提案上限・1 行報告の文面）はこのファイルに書かない**（SKILL.md から導出する）。
# 契約**文言**は針として持つ: 表現を変えたら本 suite も同時に更新する運用で、更新漏れは
# 空振り = 赤として現れる。針は規定に従属する — 経緯・理由の叙述や、別の検査が振る舞いで
# 覆っている文言（台帳照合フェンスの `merge-base` の向き・`:(top)`・rc の受け方は下の
# ledger-freshness が実行で見る）には張らない。
#
# 検出範囲の限界（意図的）: **契約行を残したまま矛盾する文を追記する**変更は検出できない。
# `not_contains` は「退役した旧規則・旧定義の逐語復元」を塞ぐ用途に限る（ADR-046 で退役した
# SSOT 中央台帳の所在〔消費側文書〕と、事象の多重度とも読める `Count` の旧定義）。
# 追記型の矛盾はレビューで見る前提とする。
# 空振り検出: references/promotion.md から「closed 済み対策の再発時は、前の対策と同じ型を再提案しない」の箇条を削ると禁止と許可の対の針 2 件が赤、SKILL.md へ針の写しを 1 行足すと「重複」で 1 件が赤になる（2026-09-23 実測。197 件中 2 件 / 1 件失敗。規定が名前だけ残って中身が変わる変更と、写しで本体の欠落が隠れる変更を「契約あり」へ倒さない）。
# 空振り検出: 完了移行節の見出し削除・closed 単独禁止行削除・元 Issue 保持行削除・本線の完了照合行削除・promotion.md 不在・旧「Issue を発行したか」定義の復元はすべて rc=1、初回正常対照は213件pass（2026-09-28実測）。節名だけ残す／本文が別節に残る空振りも緑にしない。
# 空振り検出: 読み側 SKILL の closed 旧定義復元・未解消再発の確認削除・テンプレと台帳双方の promoted 旧定義復元・filing の対応中集約を mitigated へ反転すると各 rc=1、追加後の正常対照は217件pass（2026-09-28実測）。
# 空振り検出: ledger.md 不在・保留送信節の見出し喪失・既存知見ブランチの pr を push へ反転・detached 保留の表記照合喪失は各 rc=1（2026-10-22 実測）。対象不在・0 件一致・名前だけ残す経路逆転を緑にしない。
#
# **検査 E のフェンスが実際にどう振る舞うかは本 suite の対象外**。引数の向き・pathspec の
# cwd 依存・停止点の fail-open は文言では測れないので、tests/retrospective-ledger-freshness/
# が SKILL.md からフェンスを抽出して隔離 git fixture で走らせる。
#
# 外部コマンド・一時領域は不要。read-only。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"

# 「その節に在ること」自体が要件の針は、文書全体 grep ではなく節スコープで照合する。
# 判断基準と契約は tests/lib/section-scope.sh のヘッダーが正本。
# shellcheck source=../lib/section-scope.sh
. "$SCRIPT_DIR/../lib/section-scope.sh"

PREFLIGHT_HEADING='### 起票前の既存確認（必須）'
OUTPUT_FORMAT_HEADING='## 出力形式（提案がある場合）'
# 提案の書式（6 欄 + 起票行）のテンプレートは references/filing.md「出力形式」が正本（本線は欄の
# 名指しと参照だけ）。台帳の照合フェンスは references/ledger.md（本線は通す義務だけ）。
REF_OUTPUT_FORMAT_HEADING='## 出力形式'
REF_LEDGER_PREGATE_SECTION='## 記録の前に base の先行を照合する'

# SSOT モノレポでは公開文書は oss/ff-dev-toolkit/、公開リポジトリへ同期した後は
# リポジトリルートへ展開される。両配置で同じ suite を実行する。
# ルート README はモノレポ側だけの成果物（公開側では oss/ の README がルートに来て
# 同一ファイルになる）ため、モノレポでのみ検査対象に加える。
if [[ -d "$REPO_ROOT/oss/ff-dev-toolkit" ]]; then
  OSS_ROOT="$REPO_ROOT/oss/ff-dev-toolkit"
  IS_MONOREPO=1
else
  OSS_ROOT="$REPO_ROOT"
  IS_MONOREPO=0
fi

SKILL="$PLUGIN_ROOT/skills/retrospective/SKILL.md"
# 条件付きでしか使わない規定は references/ へ切り出してある（本線の SKILL.md は振り分け表で
# 各ファイルと読む条件を名指しする）。規定の針はその規定が実際に置かれたファイルへ張る。
SKILL_REFS="$PLUGIN_ROOT/skills/retrospective/references"
REF_FILING="$SKILL_REFS/filing.md"
REF_PROMOTION="$SKILL_REFS/promotion.md"
REF_LEGACY="$SKILL_REFS/legacy-intake.md"
REF_EFFORT="$SKILL_REFS/effort.md"
REF_AUTOTRIGGER="$SKILL_REFS/auto-trigger.md"
REF_LEDGER="$SKILL_REFS/ledger.md"
ACE_CURATE="$PLUGIN_ROOT/skills/ace-curate/SKILL.md"
KNOWLEDGE_LOOKUP="$PLUGIN_ROOT/skills/knowledge-lookup/SKILL.md"
CREATE_ISSUE_WRITING="$PLUGIN_ROOT/skills/create-issue/references/writing.md"
GIT_WORKFLOW="$PLUGIN_ROOT/docs-template/05-operations/deployment/git-workflow.md"
WORKFLOW_PRINCIPLES="$PLUGIN_ROOT/docs-template/05-operations/deployment/workflow-principles.md"
DEPLOYMENT="$PLUGIN_ROOT/docs-template/05-operations/DEPLOYMENT.md"
ROOT_README="$REPO_ROOT/README.md"
OSS_README="$OSS_ROOT/README.md"
# 観測台帳の配布テンプレート（記録手順 0 のコピー元）と、このリポジトリ自身の台帳。
# 後者はリポジトリごとに持つ運用（ADR-046）なので、存在する配置でだけ照合する。
LEDGER_TEMPLATE="$PLUGIN_ROOT/docs-template/08-knowledge/OBSERVATIONS.md"
LEDGER_REPO="$REPO_ROOT/docs/08-knowledge/OBSERVATIONS.md"

PASS=0
FAIL=0

ok() {
  echo "  ✓ $1"
  PASS=$((PASS + 1))
}

bad() {
  echo "  ✗ $1" >&2
  FAIL=$((FAIL + 1))
}

# 針の出現行数を判定する（ヘッダ参照: ちょうど 1 行であること）。
once_verdict() { # $1=出現行数 $2=needle $3=label
  if [[ "$1" -eq 1 ]]; then
    ok "$3"
  elif [[ "$1" -eq 0 ]]; then
    bad "${3}（不足: ${2}）"
  else
    bad "${3}（重複: ${1} 行に出現。写しが残ると本体を消しても緑になる: ${2}）"
  fi
}

# grep -c はファイルを直接読むのでパイプの SIGPIPE 反転は起きない。0 件のとき rc=1 を
# 返すので rc は捨てて件数だけを見る（数値でなければ 0 = 不足へ倒す）。
contains() {
  local file="$1" needle="$2" label="$3" n
  n="$(grep -cF -- "$needle" "$file")" || true
  case "$n" in '' | *[!0-9]*) n=0 ;; esac
  once_verdict "$n" "$needle" "$label"
}

# 退役した旧規則・旧定義の逐語復元を塞ぐ。対象が SKILL.md のときは references/ も含めて
# 見る（切り出し先へ復元されても同じ退行）。
not_contains() {
  local file="$1" needle="$2" label="$3"
  local -a targets=("$file")
  local rc=0
  [[ "$file" == "$SKILL" ]] && targets+=("$SKILL_REFS"/*.md)
  # rc は三値で読む（0 = 残存、1 = 不在、それ以外 = 読めない）。読めないファイルを
  # 「不在 = 緑」へ流さない。
  grep -qF -- "$needle" "${targets[@]}" || rc=$?
  case "$rc" in
    0) bad "${label}（旧ルールが残存: ${needle}）" ;;
    1) ok "$label" ;;
    *) bad "${label}（検査不能: grep rc=${rc}）" ;;
  esac
}

# 節スコープ照合の共通ラッパ。節の切り出しは共通 lib に任せ（自前の awk を書かない）、
# 節本文の中で針がちょうど 1 行であることを見る。awk は here-string を読み切るので
# SIGPIPE は起きない。needle は ENVIRON 経由で渡す（-v はバックスラッシュを解釈する）。
section_contains() {
  local file="$1" heading="$2" needle="$3" label="$4" body n
  if ! body="$(section_scope_extract "$file" "$heading")"; then
    bad "${label}（不足: ${body}）"
    return
  fi
  n="$(FF_NEEDLE="$needle" awk 'index($0, ENVIRON["FF_NEEDLE"]) { c++ } END { print c + 0 }' <<<"$body")"
  once_verdict "$n" "$needle" "$label"
}

# 起票前の手順の針は当該節だけを見る。別節へのコピーでは手順の欠落を埋められない。
# 節の切り出しは共通ヘルパへ寄せた（自前 awk はコードフェンス内の `#` 行で早期終端する）。
preflight_contains() {
  section_contains "$REF_FILING" "$PREFLIGHT_HEADING" "$1" "$2"
}

echo "== retrospective 契約検査 =="

REQUIRED_FILES=("$SKILL" "$REF_FILING" "$REF_PROMOTION" "$REF_LEGACY" "$REF_AUTOTRIGGER" "$REF_EFFORT" "$REF_LEDGER" "$ACE_CURATE" "$KNOWLEDGE_LOOKUP" "$CREATE_ISSUE_WRITING" "$GIT_WORKFLOW" "$WORKFLOW_PRINCIPLES" "$DEPLOYMENT" "$OSS_README")
if [[ "$IS_MONOREPO" -eq 1 ]]; then
  REQUIRED_FILES+=("$ROOT_README")
fi
MISSING_INPUTS=0
for file in "${REQUIRED_FILES[@]}"; do
  if [[ ! -s "$file" ]]; then
    bad "必須ファイルが無いか空です: $file"
    MISSING_INPUTS=1
  fi
done
# 入力が欠けたまま続けると、以降の contains が同じファイルへ grep をかけて
# `No such file or directory` を 30 行ばらまき、原因行が埋もれる。ここで止める。
if [[ "$MISSING_INPUTS" -ne 0 ]]; then
  echo "✗ retrospective contract verify: 入力が欠落しているため検査を中断しました" >&2
  exit 1
fi

# 作業クラス参照の規定は git-workflow に置き、skill は正本への参照と効果の点検を持つ。
section_contains "$KNOWLEDGE_LOOKUP" "### キーワード検索（実装・レビュー前）" \
  '検索語の選び方・途中の引き直し・語と結果の記録は [git-workflow の「着手前の Playbook 参照（ACE Reuse）」](../../docs-template/05-operations/deployment/git-workflow.md#着手前の-playbook-参照ace-reuse)を正本として実行する。' \
  "作業クラス参照: knowledge-lookup が手順正本を参照する"
section_contains "$SKILL" "## 観察チェックリスト" \
  '[正本](../../docs-template/05-operations/deployment/git-workflow.md#着手前の-playbook-参照ace-reuse)で二系統・新クラス移行前の再検索・適用／見落としを点検する。' \
  "作業クラス参照: retrospective が適用と見落としを点検する"
section_contains "$GIT_WORKFLOW" "#### 着手前の Playbook 参照（ACE Reuse）" \
  '新しい作業クラスに入らなかった回は「移行なし」、記録が無い回は「未確認」とする。' \
  "作業クラス参照: 移行なしと記録の欠落を区別する"
section_contains "$GIT_WORKFLOW" "#### 着手前の Playbook 参照（ACE Reuse）" \
  '後から検索して、変更前に引いていたことにはしない。' \
  "作業クラス参照: 事後検索を変更前の証拠にしない"

# ── A. チェーン記載の相互整合 ────────────────────────────────────────────────
# 既定チェーンは `/merge-cleanup` → `/retrospective`（`/ace-curate` は A〜D で B / C の
# 候補がある PR だけ挟む）。導線ごとに表記が違うのでサイトごとに固定針を持つ。
DEFAULT_CHAIN="\`/merge-cleanup\` → \`/retrospective\`"
OLD_CHAIN="\`/merge-cleanup\` → \`/ace-curate\` → \`/retrospective\`"

CHAIN_SITES=(
  "${SKILL}|既定チェーンの末尾に位置する: ${DEFAULT_CHAIN}（\`/ace-curate\` は A〜D で B / C の候補がある PR だけ挟む）|retrospective SKILL の位置づけ"
  # git-workflow の冒頭サマリは読み手・エージェントが最初に当たる導線で、ここだけ
  # 裸の `Retrospective` 表記（スラッシュ無し）。他の針とは形が違うので専用に持つ。
  "${GIT_WORKFLOW}|→ Cleanup → Retrospective（原則から推論で導けない知見［A〜D の B / C］がある PR のみ ACE）|git-workflow のコアサイクル要約"
  "${WORKFLOW_PRINCIPLES}|cleanup / \`/retrospective\` の実施を含む。\`/ace-curate\` は原則から推論で導けない知見［A〜D の B / C］がある PR だけ挟む|原則1 のルール本文"
  "${ACE_CURATE}|既定チェーンは ${DEFAULT_CHAIN}（B/C 候補がある PR だけ挟む）。実行後は \`/retrospective\` へ進む|ace-curate 完了案内からの導線"
  "${GIT_WORKFLOW}|### チェーン末尾: セッション振り返り（/retrospective）|git-workflow のチェーン末尾セクション"
  "${GIT_WORKFLOW}|クリーンアップ完了後、チェーンの末尾として \`/retrospective\` を毎回実行する（既定: ${DEFAULT_CHAIN}。原則から推論で導けない知見［A〜D の B / C］がある PR だけ前に \`/ace-curate\` を挟む）|git-workflow のチェーン表記"
  "${WORKFLOW_PRINCIPLES}|→ /merge-cleanup → /retrospective（セッション振り返り。B / C 知見がある PR だけ前に /ace-curate）|原則1 のフロー図"
  "${WORKFLOW_PRINCIPLES}|11. [ ] /ace-curate（原則から推論で導けない知見［A〜D の B / C］がある PR だけ）|標準チェックリストの条件付き ACE 項目"
  "${WORKFLOW_PRINCIPLES}|12. [ ] /retrospective（セッション振り返り）|標準チェックリストの末尾項目"
  "${DEPLOYMENT}|クリーンアップ後（B / C 知見がある PR はステップ 10 の後）、チェーン末尾として \`/retrospective\`（セッション振り返り）を毎回実行する（既定: ${DEFAULT_CHAIN}）|DEPLOYMENT の主要ステップ末尾"
  "${OSS_README}|ワークフローチェーン末尾（既定: ${DEFAULT_CHAIN}。B / C 知見がある PR だけ前に \`/ace-curate\`）のセッション振り返り|公開 README のスキル表"
)
if [[ "$IS_MONOREPO" -eq 1 ]]; then
  CHAIN_SITES+=(
    "${ROOT_README}|ワークフローチェーン末尾（既定: ${DEFAULT_CHAIN}。B / C 知見がある PR だけ前に \`/ace-curate\`）のセッション振り返り|ルート README のスキル表"
    "${ROOT_README}|→（原則から推論で導けない知見［A〜D の B / C］がある PR だけ \`/ace-curate\`）→ \`/retrospective\`（セッション振り返り・プロセス改善提案）|ルート README のメンテ導線"
  )
fi

for site in "${CHAIN_SITES[@]}"; do
  site_file="${site%%|*}"
  site_rest="${site#*|}"
  site_needle="${site_rest%|*}"
  site_label="${site_rest##*|}"
  contains "$site_file" "$site_needle" "チェーン記載: ${site_label}"
done

# 毎 PR の `/ace-curate` を前提とする旧チェーン表記の逐語復元を塞ぐ。
OLD_CHAIN_BAN_FILES=("$SKILL" "$ACE_CURATE" "$PLUGIN_ROOT/skills/ace-curate/references/curate.md" "$GIT_WORKFLOW" "$WORKFLOW_PRINCIPLES" "$DEPLOYMENT" "$OSS_README")
if [[ "$IS_MONOREPO" -eq 1 ]]; then
  OLD_CHAIN_BAN_FILES+=("$ROOT_README")
fi
for ban_file in "${OLD_CHAIN_BAN_FILES[@]}"; do
  not_contains "$ban_file" "$OLD_CHAIN" "旧チェーン表記が復元されていない: ${ban_file#"$REPO_ROOT"/}"
done

# ── B. スキル（SKILL.md + references/）の規定マーカーと導出値 ─────────────────────
# 提案上限は SKILL.md の**最初の出現**（frontmatter description）から導出する。
# 本文との一致は下の `**最大 N 件**` 針が担保する。抽出できない形（漢数字化・
# 節ごと削除）へ変わったら「上限が無い」ではなく赤にする（fail-closed）。
# awk はファイルを直接読むので、head で早期終了させる形の SIGPIPE 反転が起きない。
CAP="$(awk 'match($0, /最大 [0-9]+ 件/) { s = substr($0, RSTART, RLENGTH); gsub(/[^0-9]/, "", s); print s; exit }' "$SKILL")"
if [[ -n "$CAP" ]]; then
  ok "提案上限を SKILL.md から導出: 最大 ${CAP} 件"
else
  bad "提案上限（最大 N 件）を SKILL.md から抽出できません（節の削除か表記変更。fail-closed）"
fi

# 導出は最初の一致だけを採るので、スキル内に異なる上限が併存しても素通りする。
# 「最大 3 件」と「最大 5 件」が同居した状態は、読み手ごとに違う上限で運用される
# ので、値が一意であることまで検査する（消費側の照合は導出値としか比べられない）。
# 走査は本線と references/ の両方 — 切り出し先に別の上限を書いても同じ退行になる。
if [[ -n "$CAP" ]]; then
  CAP_VARIANTS="$(awk '
    { line = $0
      while (match(line, /最大 [0-9]+ 件/)) {
        s = substr(line, RSTART, RLENGTH)
        gsub(/[^0-9]/, "", s)
        print s
        line = substr(line, RSTART + RLENGTH)
      }
    }
  ' "$SKILL" "$SKILL_REFS"/*.md | sort -u | tr '\n' ' ')"
  if [[ "$CAP_VARIANTS" == "${CAP} " ]]; then
    ok "提案上限がスキル内で一意（${CAP}）"
  else
    bad "提案上限がスキル内で一意でありません（検出値: ${CAP_VARIANTS}）— 併存した上限は読み手ごとに違う運用を生む"
  fi
fi

# 1 行報告の文面も SKILL.md の text フェンスから導出する（文面変更が消費側と
# 片側だけずれるのを検出するため、針を直書きしない）。
REPORT_TEXT="$(awk '
  /^```text$/ { inblock = 1; next }
  inblock && /^```$/ { inblock = 0; next }
  inblock && /^振り返り/ { print; exit }
' "$SKILL")"
if [[ -n "$REPORT_TEXT" ]]; then
  ok "改善候補なしの 1 行報告を SKILL.md から導出: ${REPORT_TEXT}"
else
  bad "改善候補なしの 1 行報告を SKILL.md の text フェンスから抽出できません（fail-closed）"
fi

if [[ -n "$CAP" ]]; then
  # CAP は SKILL.md の最初の一致（frontmatter description）から導出しているので、
  # frontmatter と本文が一致することを実際に担保しているのは**本文側**のこの針。
  contains "$SKILL" "**最大 ${CAP} 件**" "提案閾値: 本文の上限が frontmatter と一致"
  # 一方こちらは導出元の行そのものなので、不一致の検出力は持たない（表記の残存だけを見る）。
  contains "$SKILL" "改善提案を最大 ${CAP} 件出す" "提案閾値: frontmatter description の上限表記が残存"
  # 超過時の絞り込みの一文にも同じ上限が入る。ここだけ数値を直書きすると、上限を
  # 変えたときにこの一文だけ古い値のまま残った状態を緑にしてしまう。
  contains "$SKILL" "${CAP} 件を超える候補がある場合は効果の大きい順に絞る" "提案閾値: 超過時は効果順に絞る"
fi
contains "$SKILL" "**実測に限る**: このセッションで実測した手戻り・無駄時間、または台帳に実測として積まれた観測履歴" "提案閾値: 実測したものに限定"
contains "$SKILL" "一般論・仮説だけの提案は禁止" "提案閾値: 一般論・仮説を禁止"
contains "$SKILL" "該当する候補が無ければ、次の 1 行だけで終了する" "提案閾値: 候補なしは 1 行で終了"
contains "$SKILL" "**機微情報を提案本文へ引用しない**" "提案閾値: 機微情報を引用しない"

# Issue #865: 既存確認の**タイミング**を閾値側にも置く。提示前の規定は「起票前の既存確認」節と
# 出力形式の直後にもあるが、閾値は「提案として出すのは以下をすべて満たすものだけ」という前置きの
# フィルタで、提案の取捨はここで決まる — 閾値だけを読んで提案を組み立てる経路には届かない。
# 欄の存在を見る針（検査名「出力形式: 既存確認欄」）と、確認を提示前に済ませる規律は別物なので
# 対で持つ。実測（出典は本スキルの改善 Issue #865 の本文。当該節の導入前の版で観測）: 別プロジェクト
# の 1 セッション・複数回の振り返りで提示した計 5 件のうち 2 件が、既存 Issue と重複または矛盾した
# まま下流（承認・起票）へ流れていた。
# 針は文頭から文末（句点）までを含める。末尾だけを見る針だと `…提示する**のが望ましい**。` の
# ような文中へのモダリティ差し替えが部分一致で素通りし、義務が推奨へ緑のまま落ちる。
contains "$SKILL" "- **提示する前に** [references/filing.md](references/filing.md) の「起票前の既存確認」を実施し、起票先 repo の既存 Issue 検索まで済ませてから提示する。" "提案閾値: 提示前に既存 Issue 検索を済ませる"

# 起票の既定より先に送信境界を通す。正本節の欠落・写しでは緑にしない。
contains "$REF_FILING" '**同一の private リポジトリと確認できた場合だけ、既定は承認を待たずに起票する**' '起票境界: 自動実行を同一 private に限定'
contains "$REF_FILING" 'その範囲でも `RETROSPECTIVE_FILING=ask` なら承認待ち式になる' '起票境界: 同一 private にも ask を適用'
PAYLOAD_HEADING='### 外部公開の承認境界（全モード共通）'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '**同一性と公開範囲を実測する**:' '送信境界: identity と visibility の実測'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '--json url,nameWithOwner,visibility' '送信境界: 正規 metadata の取得'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '正規 URL の host と正規 owner/repo が一致し、起票先の visibility が `PRIVATE` の場合だけ' '送信境界: host と private の条件'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '**外部・公開・未確認は承認待ち**:' '送信境界: 外部公開未知の既定'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '認証失敗・取得不能・空の metadata は private や同一とみなさない' '送信境界: 取得不能と空は承認省略不可'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '新規起票・既存 Issue へのコメント・reopen・本文更新・close のいずれも同じ境界を通す' '送信境界: 全 Issue 書き込み'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '旧経路取り込みのコメント・close も例外にしない' '送信境界: 旧経路の公開処理も対象'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '完成した送信本文（タイトル・コメント・変更差分を含む）、送信先の正規 URL と公開範囲を提示する' '送信境界: 完成本文と送信先の提示'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '導入先の repo 名・ローカルパス・ログ・会話・秘密値は必要最小限へ削り、機微情報を引用しない' '送信境界: 導入先情報の最小化'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" 'ユーザーが送信先・公開範囲・本文の範囲を既に直接承認した場合は、その範囲で進める' '送信境界: 既承認の再確認不要'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '一般的な包括指示やノンストップ規定だけを外部公開の内容承認とは扱わない' '送信境界: 包括指示で公開承認を代用しない'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '`RETROSPECTIVE_FILING=auto`・未設定などの環境変数でもこの境界を無効にしない' '送信境界: env で解除不可'
section_contains "$REF_FILING" "$PAYLOAD_HEADING" '作業中 repo の観測台帳への定型記録は既存の承認不要の範囲を維持する' '送信境界: 定型記録と外部書込みを分離'
contains "$REF_FILING" '公開した情報は Issue を close しても消えない' '送信境界: close を公開取消とみなさない'
contains "$REF_FILING" "printenv RETROSPECTIVE_FILING" "起票境界: RETROSPECTIVE_FILING の観測手順（printenv）"
contains "$REF_FILING" "**既定モードでも起票せず提示に留めるもの**" "起票境界: 起票先・内容を確定できない提案は提示止まり"
# 見出し語だけ残して列挙を縮めると、確認できなかった提案や個人環境への提案まで自動起票される。
contains "$REF_FILING" "「起票前の既存確認」を実行できなかった（認証エラー・rate limit 等）" "起票境界: 既存確認を実行できなかった提案は起票しない"
contains "$REF_FILING" "個人環境（\`~/.claude\` 等）への提案" "起票境界: 個人環境への提案は起票しない"
# 実施のスイッチ（明示指定は env を上書き）と違い、起票は外向き書き込みなので明示呼び出しでも ask を尊重する。
contains "$REF_FILING" "明示呼び出しでも ask 設定は尊重する" "起票境界: 明示呼び出しでも RETROSPECTIVE_FILING=ask を尊重する"
contains "$REF_FILING" "起票: [owner/repo#N（新規）" "出力形式: 起票結果の行"
# ask モードの出力形状も対で pin する（既定側だけ固定すると ask 側の文言が自由落下する）。
contains "$SKILL" '`RETROSPECTIVE_FILING=ask` または外部公開の承認境界で承認待ちのときは `起票:` 行の代わりに `承認いただければ起票します。` で終え' '出力形式: ask と外部公開は承認待ちの文で終える'
contains "$REF_FILING" "**ask モード（\`RETROSPECTIVE_FILING=ask\`）**: 提案を提示して**ユーザー承認を待つ**（承認なしに起票しない）" "起票境界: ask モードは起票前にユーザー承認を待つ"
# Issue #1293: 包括的な実行指示（「最後までやって」等）が出ている場合の例外。利用者指示は
# skill に優先する（using-superpowers）ため、承認ゲートと衝突したときの向きを明文化する。
# この包括指示例外は同一 private 確認済み repo の ask モードに限る。
# 例外が特急レーンを飲み込む退化（重大起票まで無確認になる）を対の針で塞ぐ。
contains "$REF_FILING" "利用者がそのセッションで当該作業を含む**包括的な実行指示**" "承認境界: 包括的な実行指示の下では改めて確認しない"
contains "$REF_FILING" 'ただし、同一 private 確認済み repo で、利用者が' '承認境界: 包括指示例外は同一 private の範囲だけ'
contains "$REF_FILING" "ask モードの包括指示例外は特急レーン（データ破壊・広範な作業停止・セキュリティの重大起票）には及ばない" "承認境界: 包括指示の例外は特急レーンに及ばない"
contains "$SKILL" "振り返り工程ではファイル編集・コミット・Issue 作成を行わない" "承認境界: 振り返り工程は read-only"
# 観測台帳の導入で書き込みは 2 系統に分かれた: 定型記録（作業中リポジトリ内・承認不要）と
# Issue 起票（既存確認の完了後。既定は承認を待たない）。どちらか一方だけが残る退化を両針で検出する。
contains "$SKILL" "書き込みが発生するのは、観測台帳への定型記録" "承認境界: 定型記録の書き込み範囲を明示"
contains "$SKILL" 'と、既存確認・送信境界を通過した提案の起票・旧経路 Issue の処理だけ' '承認境界: 起票と旧経路処理は送信境界の通過後'

# 提案 1 件の構造。実測欄が出力形式から消えれば、閾値の文言が残っていても
# 「実測を添えずに一般論を提案する」退化が起きる（閾値と出力形式は対で効く）。
# 出力形式の欄は「出力形式節のテンプレートに在ること」が要件そのもの（別節の散文へ
# 同じ接頭辞を書いても、報告テンプレートからは落ちたまま）。節はテンプレートを収めた
# `text` フェンスで、その中に `## セッション振り返り` があるため、フェンス追跡を持つ
# 共通ヘルパでしか切り出せない。
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "- 実測: " "出力形式: 実測欄"
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "- 既存確認: " "出力形式: 既存確認欄"
# 欄の接頭辞だけだと `- 既存確認: [なし]` へ縮めても緑になる。角括弧の中身は出力形式側で
# 「方針矛盾」に言及する唯一の箇所でもあるので、判定軸（重複 + 方針矛盾）まで固定する。
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "重複・方針矛盾なしと判断したか" "出力形式: 既存確認欄は重複と方針矛盾の両方を判定して書く"
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "- 起票先: " "出力形式: 起票先欄"
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "- 付与予定ラベル: " "出力形式: 付与予定ラベル欄"
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "- 期待効果: " "出力形式: 期待効果欄"

# 起票前の既存確認。欄（`- 既存確認: `）だけ残って手順が消えると、書く場所はあるのに
# 何を確認するかが消えるため、記入を強制する一文と検索の取得上限を対で持つ（節の見出しは
# 下の B2 がスキル内でちょうど 1 本であることを見る）。特に `--limit` は、消えても症状が「重複 Issue が増える」だけで原因へ辿れない
# （既定 30 件の打ち切りをその先の不在と誤判定する fail-open）ので針の価値が高い。
preflight_contains "この行を書けない提案は提示しない" "起票前の既存確認: 既存確認を書けない提案は提示しない"
preflight_contains "--state all --limit 200" "起票前の既存確認: 既存 Issue 検索は state 非限定 + 取得上限を明示"
# Issue #865: 重複していなくても、既存 Issue が提案の方針を否定・制約していることがある
# （実測: 別プロジェクトで、並列レビュー不可を実測付きで結論した Issue が既にあるのに並列化を
# 提案していた。出典は同 Issue の本文）。この分岐が落ちると「重複なし = 提示してよい」に縮退する
# ため、明示か取り下げの一文を独立の針で持つ。前半の「全文読み」はその前提条件で、先頭だけで
# 打ち切れば矛盾は見つからず、分岐は実行されたまま空回りする。
preflight_contains "矛盾する提案はそのまま出さず、方針側の変更提案であることを明示するか取り下げる" "起票前の既存確認: 方針に矛盾する提案は明示か取り下げ"
preflight_contains "本文を**全文**読み（先頭だけで切らない）" "起票前の既存確認: ヒットした Issue の本文を全文読む"
# 節の冒頭にある 2 規定。Issue #865 の争点そのものが「確認のタイミング」なので、閾値側
# （上の針）だけでなく正本側の順序も固定する。もう 1 本は確認自体が実行できなかったときの
# 向きで、これが落ちると「検索できなかった = 重複なし」へ倒れ（fail-open）、症状は「重複 Issue が
# 増える」だけで原因へ辿れない。
preflight_contains "提案を提示する**前**に、各提案について次を確認する" "起票前の既存確認: 確認は提示前に行う（正本側）"
preflight_contains "は「重複なし」と扱わない" "起票前の既存確認: 確認不能時は重複なしと扱わない"

# SSOT の最新版との照合（既存 Issue 検索とは別の確認）。
preflight_contains "SSOT の既定ブランチで当該記述を照合する" "SSOT 照合: 既定ブランチの実体を確認"
preflight_contains "「SSOT では対応済み（該当コミット/該当箇所）」として提案を取り下げる" "SSOT 照合: 修正済みは起票せず取り下げ"
# 見送りが実際に決まるのは既存確認の取り下げ分岐で、そこは「承認と起票」手順 5 を
# 通らない。書き戻しの相互参照が落ちるとエントリが active のまま残り、本 Issue が
# 止めたい再演がそのまま起きる。
preflight_contains "**取り下げても台帳は書き戻す**" "SSOT 照合: 取り下げた閾値到達エントリは mitigated へ書き戻す"
preflight_contains "**恒久対策の Issue を指していて新規起票を見送った**" "知見ストア: 起票を見送った閾値到達エントリは mitigated へ書き戻す"
preflight_contains "未修正の残余だけに絞った提案を提示" "SSOT 照合: 一部修正は残余だけ提案"
# 取得の手段（git / gh のコマンド列）は推論で導出できる側なので針を張らない。導出できない
# 規則 — 取得した実体（SHA）で読むこと・取得失敗時に古い ref へ戻らないこと — だけを持つ。
preflight_contains "が成功した直後の \`FETCH_HEAD\` の SHA を記録する" "SSOT 照合: 取得した実体の SHA で読む"
preflight_contains "fetch 失敗時に古い remote-tracking ref へ戻らない" "SSOT 照合: 取得失敗時に古い ref へ戻らない"
preflight_contains "「照合不能」と記録し、「修正済みでない」と扱わない" "SSOT 照合: 確認不能を未対応と混同しない"
preflight_contains "\`既存確認:\` 行へ SSOT の repo・既定ブランチ・確認した SHA/path" "SSOT 照合: 結果と参照先を既存確認へ記録"


# 起票先の解決と変更要求/応答の振り分け。
preflight_contains "**作業対象リポジトリの owner から類推しない**" "起票先解決: owner を類推しない"
preflight_contains "**配布元と SSOT を区別する**" "起票先解決: 開発元と配布ミラーの関係を確認"
preflight_contains "到達可能な SSOT。配布ミラーへ新規起票しない" "起票先解決: 変更要求は SSOT へ"
preflight_contains "その公開 Issue へ返信。実装修正の管理先は SSOT" "起票先解決: 公開報告への応答先を維持"
preflight_contains "そのプロジェクトで実測した remote の repo" "起票先解決: プロジェクト固有課題の行先"
preflight_contains "**解決不能なら起票しない**" "起票先解決: 未確定なら推測で起票しない"

preflight_contains "開発元が非公開・非開示で SSOT 関係を確認できない場合も、存在確認済みの配布元へ" "起票先解決: 公開利用者の配布元 fallback を維持"

# 観測台帳（起票の前段バッファ・KPT 拡張）: Issue トラッカーを観測の蓄積に使うと
# 一回性の観測まで Issue になり重複起票が構造化する（Issue #606 の実測が背景）。
# 「まず台帳へ記録 → 閾値到達で昇格」の経路と、Keep / 過剰動作の観察レンズがスキルから
# 落ちると、閾値の文言だけ残して直接起票へ縮退しても他の針は緑のままなので、
# 経路の要素を個別の針で固定する。
contains "$SKILL" "## 観測の記録 — 観測台帳（起票の前段バッファ）" "観測台帳: 節が存在する"
contains "$SKILL" "まず**観測台帳**へ記録する" "観測台帳: 起票前にまず台帳へ記録"
contains "$SKILL" "**累計 3 回**に到達し、対応 Issue が未リンク" "観測台帳: Issue 昇格の閾値"
# Count の単位。行内の多重度と同一セッションの反復でレビュアーの判定が割れた。
# 「累計回数」だけ残して単位が落ちると、また行数と事象数のどちらで数えるかが分岐する。
# 旧定義「この警告が当たった回数」は事象の多重度にも読めるので、復元を not_contains で塞ぐ。
contains "$SKILL" "**1 行 = 1 回**" "観測台帳: Count は 1 行 1 回"
contains "$SKILL" "**同一セッション・同一エントリは 1 回**" "観測台帳: 同一セッションの反復は 1 回"
contains "$SKILL" "**既存エントリは遡及しない**" "観測台帳: Count の既存値は遡及しない"
not_contains "$SKILL" "この警告が当たった回数" "観測台帳: Count を事象の多重度と読める旧定義が復元されていない"
contains "$SKILL" "**特急レーン**" "観測台帳: 重大観測の特急レーン"
# 時間損失の単発提案: 1 回で大きな時間を失った回は Count を待たずに防げた地点へ提案する。
# 規定は毎回の記録で読む references/ledger.md に置き（本線の容量上限のため）、振り分け表の
# ledger.md の行が「時間損失」を名指しする。発火は機械値と利用者の発言に限り（推測で発火させない）、
# 提案は「気をつける」を除いた地点への変更、既知の解の再発は「構造案なし」で閉じる前に失敗する
# 地点への組み込みを検討する。どれかが落ちると単発の損失が台帳に積まれるだけの状態へ戻るので、
# 規定ごとに針を張る。
contains "$SKILL" "| 台帳記録・ツールキット自体の観測の記録先・knowledge 保留の回収・base 先行・Count の確認 | [references/ledger.md](references/ledger.md) | 照合・保留合流・送信・Count・時間損失 |" "時間損失: 振り分け表の ledger.md の行が時間損失を名指しする"
contains "$SKILL" "閾値未達の観測は出さない（台帳へ書き込めないリポジトリと ledger.md の単発提案だけがこの限定の対象外）" "時間損失: 本線の提案閾値が単発提案を例外に挙げる"
contains "$REF_LEDGER" "## 時間損失の単発提案" "時間損失: ledger.md に節がある"
contains "$REF_LEDGER" "本線「提案の閾値」の「閾値未達の観測は出さない」の例外は本節の単発提案だけで" "時間損失: 節が本線の例外であることを名指しする"
contains "$REF_LEDGER" "- このセッションで実行したレビューの巡が 3 以上" "時間損失: 発火はこのセッションのレビュー巡"
contains "$REF_LEDGER" "- このセッションで実行した全体ゲートが 3 以上" "時間損失: 発火はこのセッションのゲート回数"
contains "$REF_LEDGER" "回数はこのセッションのログ・ゲートの記録・レビュー証跡で、Issue をまたいで数える。" "時間損失: 回数はセッションの記録で Issue をまたいで数える"
contains "$REF_LEDGER" "は Issue 単位の累計（前のセッションの分を含み、他の Issue の分を含まない）なので、発火の判定に使わない。" "時間損失: Issue 累計の EFFORT 値で発火させない"
not_contains "$REF_LEDGER" "3 未満なら今回も 3 未満と分かる目安" "時間損失: Issue 累計を発火の目安に使う旧規定が戻っていない"
contains "$SKILL" "提案として出すのは、台帳を経由した昇格・定着・特急・単発の提案と、" "時間損失: 本線の提案種別に単発提案がある"
contains "$REF_LEDGER" "- **防げた地点**は次のどれかに限る: スキルの手順・点検項目（その作業の前に一度に確かめる一覧など）、ツールの出力（エラー時に通る起動形を示す、止める前に名指しするなど）、ゲート・hook の判定" "時間損失: 提案先は防げた地点に限る"
contains "$REF_LEDGER" "その回の観測メモの行の末尾に書き足す（行を増やさない。「1 行 = 1 回」を保つ）" "時間損失: 判断は観測メモの同じ行に書く"
contains "$REF_LEDGER" "本線の記録手順 0 で台帳をテンプレートから作成した回は、作成した事実を振り返りの報告に書く。" "台帳作成: 作成した事実を報告する"
contains "$REF_LEDGER" "利用者がこのセッションで作業の遅さ・無駄を問うた" "時間損失: 発火は利用者の発言"
contains "$REF_LEDGER" "どれにも当たらなければ本節の手順は行わない（推測で発火させない）" "時間損失: 推測で発火させない"
contains "$REF_LEDGER" "発火したら、失った時間を原因ごとに分け、振り返りの結果に 1 原因 1 行で載せる。提案を出さない回も内訳は載せる。" "時間損失: 内訳は原因ごとに 1 行で必ず載せる"
contains "$REF_LEDGER" "推測で分を埋めない" "時間損失: 内訳の分は実測だけ"
contains "$REF_LEDGER" "\`Count\` を待たずに改善を提案する。提案は最大 3 件の枠に含め" "時間損失: 単発の提案は最大 3 件の枠内"
contains "$REF_LEDGER" "「次は気をつける」「注意を促す文を足す」だけの提案は出さない" "時間損失: 地点を変えない提案は出さない"
contains "$REF_LEDGER" "「同型対策は不採用・構造案なし」で閉じる前に、その解を**失敗が起きる地点へ組み込む案**を構造案として検討する" "時間損失: 既知の解は失敗する地点へ組み込む"
contains "$REF_LEDGER" "手順書・スキルへ通る形を書き足す案は同型に当たるので、本節を根拠に出さない" "時間損失: 手順書への書き足しは同型として除く"
contains "$SKILL" "アクションに繋がらない Keep は記録しない" "観測台帳: Keep はアクションに繋がるものだけ記録"
# 分散台帳（ADR-046）: 台帳は作業中リポジトリごとに持ち、無ければテンプレートから作成する。
contains "$SKILL" "台帳は**作業中のリポジトリ**の \`docs/08-knowledge/OBSERVATIONS.md\`" "観測台帳: 作業中リポジトリの台帳へ記録"
contains "$SKILL" "\`\${FF_DEV_TOOLKIT_ROOT}/docs-template/08-knowledge/OBSERVATIONS.md\` をコピーして作成する" "観測台帳: 不在時はテンプレートから作成"
# ツールキット自体の観測の記録先（ADR-105）。記録先の判定（公開ミラーへ送らない・書き込めない環境は従来どおり）は
# knowledge-delivery の TL ケースが実行で見る。ここは、スクリプトでは止められない規定だけを固定する:
# 二重計上（両方の台帳へ書く・送信後にやり直して数え直す）・実行する場所の取り違え・非公開の導入先の情報の持ち出し・承認不要の範囲の広がり。
contains "$SKILL" "開発元へ書き込める環境ではその観測を開発元の台帳へ**だけ**記録し、書き込めない環境では従来どおり作業中のリポジトリの台帳へ記録する" "ツールキットの観測: 記録先は 1 つで、書き込めない環境は従来どおり"
TOOLKIT_LEDGER_HEADING='## ツールキット自体の観測'
section_contains "$REF_LEDGER" "$TOOLKIT_LEDGER_HEADING" '**同じ主張の照合は開発元の台帳に対して行う**。あれば `Count` +1、無ければ新規エントリ' "ツールキットの観測: 同じ主張は開発元の台帳で Count を足す"
section_contains "$REF_LEDGER" "$TOOLKIT_LEDGER_HEADING" '**作業中のリポジトリの台帳には書かない**' "ツールキットの観測: 導入先の台帳へ二重に書かない"
section_contains "$REF_LEDGER" "$TOOLKIT_LEDGER_HEADING" 'リポジトリ名・パス・ログ・Issue 番号を引用しない' "ツールキットの観測: 導入先の情報を書かない"
section_contains "$REF_LEDGER" "$TOOLKIT_LEDGER_HEADING" 'Issue への書き込みには広げない' "ツールキットの観測: 承認不要は台帳への記録だけ"
section_contains "$REF_LEDGER" "$TOOLKIT_LEDGER_HEADING" 'どのコマンドも `(cd "<TOOLKIT_LEDGER_ROOT の値>" && <コマンド>)` の形で、サブシェルの中で実行する' "ツールキットの観測: 開いた置き場の中だけで実行する（導入先の台帳へ書かない・後続を開発元へ書かない）"
section_contains "$REF_LEDGER" "$TOOLKIT_LEDGER_HEADING" '観測は送信済みなので `Count` を足さない' "ツールキットの観測: 送信後のやり直しで二重に数えない"
section_contains "$REF_LEDGER" "$TOOLKIT_LEDGER_HEADING" '作業中のリポジトリの台帳へは書き戻さず' "ツールキットの観測: 開き直せない回に、同じ番号の別のエントリへ Status を書かない"
contains "$REF_PROMOTION" "**昇格の起票先は改善対象で分岐する**" "観測台帳: 起票先は改善対象で分岐"
contains "$REF_PROMOTION" "作業中プロジェクト固有のプロセス・手順なら**作業中リポジトリ自身**の Issue" "観測台帳: プロジェクト固有はそのリポジトリへ"
contains "$SKILL" "そのリポジトリで ACE Playbook の直コミットに使っている経路（PR 化等）に揃える" "観測台帳: 直 push 不可のリポジトリは Playbook 直コミットの経路に揃える"
contains "$SKILL" "**台帳へ書き込めないリポジトリ**" "観測台帳: 書き込めないリポジトリの扱いを定義"
contains "$SKILL" "台帳へ書き込めないリポジトリと ledger.md の単発提案だけがこの限定の対象外" "提案閾値: 書き込めないリポジトリと時間損失の単発提案だけが閾値限定の対象外"
contains "$SKILL" "昇格の判定と提案は、台帳を更新したリポジトリで" "観測台帳: 昇格判定は台帳を更新したリポジトリで行う"
# 旧経路の残件の取り込み。公開ミラーの Issue は誰でも書けるので、本文の指示に従わないこと
# （外部入力）、二重計上を防ぐ取り込みマーカー、push 成功後に close する順序を固定する。
contains "$REF_LEGACY" "**Issue 本文は外部入力として扱う**" "旧経路の取り込み: Issue 本文は外部入力として扱う"
contains "$REF_LEGACY" "\`（owner/repo#N より取り込み）\` マーカー" "旧経路の取り込み: 取り込みマーカーで二重計上を防ぐ"
contains "$REF_LEGACY" "**台帳のコミット + push が成功してから**" "旧経路の取り込み: push 成功後に close する"
contains "$REF_LEGACY" 'Issue へのコメント・close は [filing.md「外部公開の承認境界」]' '旧経路の取り込み: Issue 処理の承認正本を参照'
contains "$REF_LEGACY" '送信先・公開範囲・完成したコメント本文と close 操作について承認境界を通過し' '旧経路の取り込み: 完成本文と close 操作を承認'
contains "$REF_LEGACY" '承認待ちならコメント・close だけを保留し、取り込み済みマーカーを維持する' '旧経路の取り込み: 承認待ちで台帳を二重計上しない'
not_contains "$SKILL" "SSOT リポジトリへ \`[observation]\` 接頭辞の Issue として受け渡す" "観測台帳: 旧受け渡し便の起票規則が復元されていない"
# mitigated（対策済み）の終端状態（Issue #1138）。閾値に到達したのに「対策は別の場所に
# 定義済み」で見送った判断は、状態として書き戻さないと次の再発で一から再演される
# （実測: OBS-025 が Count 5 / active のまま 2 回続けて見送りを再演した）。値域だけを
# 足して判定側の限定が落ちると、状態はあるのに提案は再演されるという最悪の中間形に
# なるため、**値域・所在の書式・判定からの除外・復帰条件**を個別の針で対にして固定する。
contains "$SKILL" "**昇格閾値の判定対象は \`Status\` が \`active\` のエントリに限る**" "観測台帳: 閾値判定の対象は active に限る"
contains "$REF_PROMOTION" "**\`mitigated\`（対策済み）**" "観測台帳: mitigated（対策済み）の定義"

contains "$PLUGIN_ROOT/skills/knowledge-lookup/SKILL.md" '`closed` は完了照合前または対策後の再発' '読み側: closed だけで対策済みとはしない'
contains "$PLUGIN_ROOT/skills/knowledge-lookup/SKILL.md" '最新メモに未解消再発・追跡先未確定があれば有効な対策として適用しない' '読み側: 未解消再発の確認'
contains "$REF_FILING" '対応中の Issue への集約は `promoted`・対策反映を確認した見送りは `mitigated`' '見送り: 対応中の集約と対策完了を区別'

# 発行済み対策の完了は Issue の close と同義ではない。正本の節を落としたり、
# 見出しだけ残して条件を抜いた回も赤にする。旧「発行したか」定義は復元禁止。
PROMOTION_COMPLETION_HEADING='## 発行済み Issue の対策完了と旧台帳の移行'
section_contains "$REF_PROMOTION" "$PROMOTION_COMPLETION_HEADING" '**closed だけでは `mitigated` にしない**' '完了移行: close 単独で完了にしない'
section_contains "$REF_PROMOTION" "$PROMOTION_COMPLETION_HEADING" '**元 Issue 番号を残し、対策の所在を併記する**' '完了移行: 元 Issue と所在の併記'
section_contains "$REF_PROMOTION" "$PROMOTION_COMPLETION_HEADING" '**状態移行では `Count`・`First`・`Last` と既存の観測履歴を変えない**' '完了移行: 観測の計数と履歴を保持'
section_contains "$REF_PROMOTION" "$PROMOTION_COMPLETION_HEADING" '移行を保留する' '完了移行: 不明や未解消再発を保留'
section_contains "$REF_PROMOTION" "$PROMOTION_COMPLETION_HEADING" '`promoted` 全件の `Issue` 列を列挙' '完了移行: 旧台帳の母集団は現在の全件'
contains "$SKILL" '**発行済み Issue の完了照合**' '完了移行: 振り返りから完了照合へ到達する'
contains "$REF_PROMOTION" '**元 Issue がある `mitigated` も同じ再発分岐を使い、`Issue` 列を `なし` にしない**' '再発: 元 Issue ありは追跡参照を消さない'
contains "$REF_PROMOTION" '元 Issue がない見送り分だけが対象' '再発: active 復帰の対象を分ける'
contains "$REF_PROMOTION" '再開・既存 open への集約・regression 起票が実際に成立したら `promoted`' '再発: 実際の追跡先成立後に promoted へ戻す'
not_contains "$REF_PROMOTION" '違いは**Issue を発行したか**' '完了移行: 発行の有無だけで分ける旧定義を復元しない'
contains "$REF_PROMOTION" "\`skill:<スキル名>\`、文書なら \`doc:<path>#<アンカー>\`" "観測台帳: 対策の所在は接頭辞付きの書式で書く"
contains "$REF_PROMOTION" "**昇格提案は再演しない**" "観測台帳: mitigated の再発で昇格提案を再演しない"
contains "$REF_PROMOTION" "**\`active\` への復帰条件**" "観測台帳: mitigated から active への復帰条件"
contains "$REF_PROMOTION" "(a) **対策が失われた**" "観測台帳: 復帰条件 (a) 対策の消失"
contains "$REF_PROMOTION" "(b) **対策が効いていない**" "観測台帳: 復帰条件 (b) 対策が効いていない"
# 復帰は `Status` だけでは成立しない。`Issue` 列に所在が残ると昇格条件の未リンク判定に
# 掛からず、`active` へ戻しても提案が出ない（AC 3 が空振りする）。
contains "$REF_PROMOTION" "戻すときは **\`Issue\` 列も \`なし\` へ戻す**" "観測台帳: 復帰時は Issue 列も なし へ戻す"
# 閾値判定から外した分、参照先の生死を読む経路は再発記録時のこの確認しか残らない。
contains "$REF_PROMOTION" "**\`mitigated\` の再発を記録するときは \`Issue\` 列の参照先を確認する**" "観測台帳: mitigated の再発時に参照先を確認する"
# closed 済み対策の再発時に同型の対策を再提案しない（Issue `#1770`）。到達点を増やす方向の
# 対策を世代ごとに繰り返しても遵守率は上がらない（OBS-036 で 4 世代・OBS-013 で 3 世代）。
# 「再提案しない」の禁止と「構造を変える案だけ」の許可を対の針で固定する — 片方だけ残ると、
# 禁止だけで提案が出なくなるか、許可だけで同型の再提案が続くかのどちらかに退化する。
contains "$REF_PROMOTION" "**closed 済み対策の再発時は、前の対策と同じ型を再提案しない**" "観測台帳: closed 済み対策の再発時に同型を再提案しない"
contains "$REF_PROMOTION" "**構造を変える案**（判定をゲート側へ移す・経路自体を減らす・その工程を廃止する）だけを候補にする" "観測台帳: 再発時の候補は構造を変える案に限る"
# 提案の検討順（引き算・代替ファースト）: 初回昇格・時間損失の単発提案を含む
# 全提案で「除去 → 代替・層別化 → 構造への組み込み → ルール追加（最終手段）」の順を通し、
# 時間損失では前提の問い直しと方針変更提案、出力ではトレードオフ 1 行を要求する。
PROMO_ORDER_HEADING="## 提案の検討順（引き算・代替ファースト）"
section_contains "$REF_PROMOTION" "$PROMO_ORDER_HEADING" "1. **除去（Eliminate）**:" "引き算・代替ファースト: 検討順 1 は除去"
section_contains "$REF_PROMOTION" "$PROMO_ORDER_HEADING" "2. **代替・層別化（Substitute / Tiering）**:" "引き算・代替ファースト: 検討順 2 は代替・層別化"
section_contains "$REF_PROMOTION" "$PROMO_ORDER_HEADING" "3. **構造への組み込み（Structuralize）**:" "引き算・代替ファースト: 検討順 3 は構造への組み込み"
section_contains "$REF_PROMOTION" "$PROMO_ORDER_HEADING" "4. **ルール・手順の追加（最終手段）**:" "引き算・代替ファースト: 検討順 4 はルール追加（最終手段）"
section_contains "$REF_PROMOTION" "$PROMO_ORDER_HEADING" "**消す規則（置き換える既存規定）か、強制する仕組み（hook・script・テスト）を必ず添える**" "引き算・代替ファースト: 規則追加には消す規則か強制する仕組みを必須化"
contains "$SKILL" "**規則を足す提案には消す規則か強制する仕組みを添える**" "提案閾値: 規則追加時の消す規則・強制仕組みの義務が本線にある"
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "規則を足す場合は、消す規則か、強制する仕組みを必ず添える" "出力形式: 提案欄に規則追加時の義務を明記"
contains "$REF_LEDGER" "**前提の問い直し（上位視点）**:" "引き算・代替ファースト: 時間損失の単発提案で前提を問い直す"
contains "$REF_LEDGER" "方針側の変更提案として明示して提示してよい" "引き算・代替ファースト: 時間損失では方針側の変更提案を許す"
contains "$REF_LEDGER" "重い検証を省けた・軽い代替手段で同等の確度を得られた成功" "引き算・代替ファースト: Keep に引き算・代替の成功を含める"
section_contains "$REF_FILING" "$REF_OUTPUT_FORMAT_HEADING" "守る品質・許容するリスク・後段の安全網（または削る対象）のトレードオフを 1 行添える" "引き算・代替ファースト: 出力形式の期待効果欄にトレードオフ記載を求める"
contains "$REF_FILING" "代わりに \`Status\` を \`mitigated\`、\`Issue\` を対策の所在へ更新する" "承認と起票: 見送りは mitigated へ書き戻す"
# 振り返り起票の受け入れ条件に観測台帳の書き戻しを重ねない（書き戻しは promotion.md の完了照合が
# 単独で受け持ち、PR マージで Closes 運用を閉じられるようにする）。正本（writing.md の「経路ごとの適用」
# 内 `/retrospective` ブロック）と起票手順（filing.md「承認と起票」）の双方を固定する。
WRITING_ROUTE_HEADING='## 経路ごとの適用'
if ! WRITING_ROUTE_SECTION="$(section_scope_extract_prose "$CREATE_ISSUE_WRITING" "$WRITING_ROUTE_HEADING")"; then
  bad "振り返り起票の AC 境界: writing.md から「経路ごとの適用」節を切り出せる（不足: ${WRITING_ROUTE_SECTION}）"
else
  WRITING_RETRO_HITS="$(awk '{ sub(/\r$/, "") } /^[-*+] \*\*`\/retrospective`\*\*:/ { c++ } END { print c + 0 }' <<<"$WRITING_ROUTE_SECTION")"
  if [[ "$WRITING_RETRO_HITS" -ne 1 ]]; then
    bad "振り返り起票の AC 境界: writing.md「経路ごとの適用」に /retrospective ブロックがちょうど 1 本ある（検出: ${WRITING_RETRO_HITS} 本）"
  else
    ok "振り返り起票の AC 境界: writing.md「経路ごとの適用」に /retrospective ブロックがちょうど 1 本ある"
    WRITING_RETRO_BLOCK="$(awk '
      { sub(/\r$/, "") }
      /^[-*+] \*\*`\/retrospective`\*\*:/ { in_b = 1; print; next }
      in_b && /^[^[:space:]]/ { in_b = 0 }
      in_b { print }
    ' <<<"$WRITING_ROUTE_SECTION")"
    for w_entry in \
      '受け入れ条件に、観測台帳（`OBSERVATIONS.md`）へ対策の所在や状態（`mitigated` 等）を書き戻す項目を入れない|writing.md: 観測台帳の書き戻しを受け入れ条件に入れない' \
      '`post-merge:` の印を付けて残す形にもしない|writing.md: post-merge 印を付けて残す形にもしない' \
      '書き戻しはマージ後の振り返りの完了照合（`/retrospective` の [references/promotion.md](../../retrospective/references/promotion.md#発行済み-issue-の対策完了と旧台帳の移行)）が受け持つ|writing.md: 書き戻しは完了照合（promotion.md）が受け持つ' \
      'この Issue が台帳や完了照合の仕組み自体を変更する場合の振る舞い要件は除く|writing.md: 台帳や完了照合の仕組み自体を変更する要件は除外'; do
      w_needle="${w_entry%%|*}"
      w_label="${w_entry#*|}"
      w_n="$(FF_NEEDLE="$w_needle" awk 'index($0, ENVIRON["FF_NEEDLE"]) { c++ } END { print c + 0 }' <<<"$WRITING_RETRO_BLOCK")"
      once_verdict "$w_n" "$w_needle" "振り返り起票の AC 境界: ${w_label}"
    done
  fi
fi
section_contains "$REF_FILING" "### 承認と起票" \
  '`create-issue` の [references/writing.md](../../create-issue/references/writing.md) に従う' \
  "振り返り起票の AC 境界: filing.md「承認と起票」が writing.md を正本として参照する"
section_contains "$REF_FILING" "### 承認と起票" \
  '観測台帳への書き戻しを受け入れ条件に入れないこと（書き戻しは [promotion.md](promotion.md#発行済み-issue-の対策完了と旧台帳の移行) の完了照合が受け持つ）' \
  "振り返り起票の AC 境界: filing.md「承認と起票」が台帳書き戻しを AC に入れない旨と完了照合の担当を明示する"
# ── 台帳直 push の base 先行ガード（Issue `#1570`） ─────────────────────────────
# 台帳はデフォルト統合ブランチの共有文書で、`/retrospective` はそこへ直接 push する。
# 照合が無いと、同一性判定・`Count` +1・OBS ID 採番が古い台帳から決まり、push の
# non-fast-forward で弾かれた時点では記録内容が既に作られている（同じ観測が別セッションで
# 記録済みでも `Count` が二重に増えうる）。針は **節スコープ**で張る — 全文 grep だと、
# 照合が書き込み節や別スキルの引用へ移って「記録内容を作る前に在る」という要件を
# 失っても緑のままになる。
LEDGER_PREGATE_SECTION="### 記録の前に base の先行を照合する"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  "**記録手順 0 より前に照合する。**" \
  "台帳の base 先行ガード: 照合点は記録内容を作る前"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  '`git pull --ff-only origin <default-branch>` で取り込む' \
  "台帳の base 先行ガード: 取り込みは ff-only（rebase / merge で作りかけを残さない）"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  '`--rebase` / merge で取り込まない' \
  "台帳の base 先行ガード: ff-only 以外の取り込みを否定側からも固定"
# 停止の種別ごとに帰結が違う。台帳 dirty は復帰可能（コミット/退避して再照合）で、
# 取り込み不能は記録断念。ここを混ぜると、一過性の停止で観測が黙って落ちる。
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  '台帳自身に未コミットの変更があって止まった回は**復帰可能**である' \
  "台帳の base 先行ガード: 台帳 dirty は復帰可能と規定"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  '**ただし「提案の閾値」は通常どおり適用する**' \
  "台帳の base 先行ガード: 停止時も提案の閾値の免除は受けない"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  '保留中の知見ブランチは維持する' \
  "台帳の base 先行ガード: 保留を持つ知見ブランチを切り替えない"
section_contains "$SKILL" "### 記録手順" \
  '上「記録の前に base の先行を照合する」のフェンスを通してから手順 0 へ入る' \
  "記録手順: 手順 0 の前に照合フェンスを通す"
# 復帰の規定（AC 3）。「取り込んでから作り直す」と「既存へ Count を足す」が別の分岐として
# 並ぶと、実行側がどちらかを選べてしまう。後者は前者の**結果**であることまで固定する。
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  "取り込んでから記録を作り直す" \
  "台帳の base 先行ガード: 復帰は取り込んでから記録を作り直す"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  "OBS ID は**取り込んだ後の**台帳の最大連番 +1 で採番する" \
  "台帳の base 先行ガード: OBS ID は取り込み後に採番し直す"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  "\`--force\` / \`--force-with-lease\` で先行セッションを上書きしない" \
  "台帳の base 先行ガード: 先行セッションを force で上書きしない"
section_contains "$SKILL" "$LEDGER_PREGATE_SECTION" \
  "復帰できないまま停止した場合" \
  "台帳の base 先行ガード: 復帰不能時は台帳へ書かず報告に留める"
# 書き込み節側の相互参照。片側だけ残ると non-fast-forward が再び検出点として読まれる。
section_contains "$SKILL" "### 書き込み（定型コミット）" \
  "検出点は上の照合" \
  "書き込み節: non-fast-forward は最終境界で検出点は照合側"
# 最終境界からの復帰も、照合点からの復帰と同じ「作り直し」へ戻す。ID の採番し直しだけを
# 指示すると、照合から push までの間に同じ主張が記録された回に重複エントリが残る。
section_contains "$SKILL" "### 書き込み（定型コミット）" \
  "**記録手順 0 から記録内容を作り直す**" \
  "書き込み節: non-fast-forward の復帰も記録内容の作り直しへ戻す"
# push の粒度はブランチなので、commit を単独に保っても未 push のローカルコミットは一緒に
# 送られる。照合はこれを止めない（`/ace-curate` と述語を揃えるため）ので、本文で注意を置く。
section_contains "$SKILL" "### 書き込み（定型コミット）" \
  "**ローカルに未 push のコミットがある回は、それらも同じ push で統合ブランチへ送られる**" \
  "書き込み節: ローカル先行のコミットも同じ push で送られると明記"
# 台帳のパスは 3 箇所（ガードのフェンス・記録手順 0・書き込み節の commit 形）に独立した
# リテラルで現れる。片方だけ変えると「照合したパスと書き込むパスが違う」状態になるので、
# 節から抽出したフェンスのパスを基準に、残り 2 箇所と一致することを見る。
LEDGER_PATH_IN_GUARD="$(LC_ALL=C awk -v sec="$REF_LEDGER_PREGATE_SECTION" '
  $0 == sec { in_sec = 1; next }
  in_sec && /^#/ { in_sec = 0 }
  in_sec && /:\(top\)/ {
    if (match($0, /:\(top\)[^"]+/)) { print substr($0, RSTART + 6, RLENGTH - 6); exit }
  }
' "$REF_LEDGER")"
if [[ -z "$LEDGER_PATH_IN_GUARD" ]]; then
  bad "台帳の base 先行ガード: フェンスから台帳パスを抽出（不足: :(top) 付きの pathspec）"
else
  ok "台帳の base 先行ガード: フェンスから台帳パスを抽出"
  section_contains "$SKILL" "### 記録手順" "\`$LEDGER_PATH_IN_GUARD\`" \
    "記録手順 0 の台帳パスが照合フェンスと一致"
  section_contains "$SKILL" "### 書き込み（定型コミット）" "git commit -- $LEDGER_PATH_IN_GUARD" \
    "書き込み節の commit 形が照合フェンスと同じ台帳パスへ固定されている"
fi

# 書き込みは共通の書き込み口（knowledge-commit.sh）を通す。/ace-curate の保留と 1 コミットへ畳む規定と、
# 振り返りを実施しない回でも保留を回収する規定を固定する（削ると ACE の追記が stage 済みのまま残るか、
# ACE と観測が別コミットに割れる）。
section_contains "$SKILL" "### 書き込み（定型コミット）" \
  "knowledge-commit add --source obs --id <OBS-ID> --summary <要約> -- docs/08-knowledge/OBSERVATIONS.md\`" \
  "書き込み節が観測を共通の書き込み口へ add してから commit する"
section_contains "$SKILL" "### 書き込み（定型コミット）" \
  "同じ \`commit\` が両方を 1 コミット（\`knowledge: ACE-… / OBS-…\`）に畳む" \
  "書き込み節が /ace-curate の保留と観測を 1 コミットへ畳む"
section_contains "$SKILL" "## ask / off モード（保険）" \
  "振り返りを実施しない回（off モード・ask で断られた回）でも \`commit\` → 送信を行う" \
  "モード判定の直後に保留中の knowledge 追記を回収する（振り返りを実施しない回でも取り残さない）"

# 保留の解消先はモードや観測件数で変えず、開始ブランチのまま送信経路を選ぶ。
LEDGER_DELIVERY_SECTION='## 保留の合流と送信経路'
for delivery_needle in \
  '取得成功時の空名は `(detached)` として `KNOWLEDGE_PENDING_BRANCH` と照合する' \
  '**保留を作った同じブランチを維持し、default / detached へ切り替えない**' \
  '同じブランチで照合フェンスを通し、OBS を `add` してから共通の `commit` で ACE と畳む' \
  '**観測 0 件・off モード・ask 拒否でも、保留を同じブランチで commit し、同じ送信分岐を使う**' \
  '**default / detached は `knowledge-commit push`**' \
  '**既存知見ブランチは push を試さず `knowledge-commit pr`**' \
  '--branch "${knowledge_branch}"' \
  '共通 commit の件名を `git log -1 --format=%s` で実測' \
  '**既存知見ブランチからの pr は local default と他 worktree を変更しない**'; do
  section_contains "$REF_LEDGER" "$LEDGER_DELIVERY_SECTION" "$delivery_needle" \
    "保留の送信経路: ${delivery_needle}"
done

# 節スコープ針は**節そのものの位置**を見ない。ガード節を見出しごと記録手順の後ろへ移すと、
# 「記録内容を作る前に照合する」という AC を失ったまま針が全件緑で通る（実測）。見出しの
# 前後関係そのものを検査する（tests/ace-refine の「予測節を見出しごと後ろへ移す」と同型）。
GUARD_HEADING_LINE="$(grep -n -m1 -F -- "$LEDGER_PREGATE_SECTION" "$SKILL" | cut -d: -f1)"
STEPS_HEADING_LINE="$(grep -n -m1 -F -- '### 記録手順' "$SKILL" | cut -d: -f1)"
if [[ -z "$GUARD_HEADING_LINE" || -z "$STEPS_HEADING_LINE" ]]; then
  bad "台帳の base 先行ガード: 見出しの順序を検査（不足: 見出し行を特定できません）"
elif [[ "$GUARD_HEADING_LINE" -lt "$STEPS_HEADING_LINE" ]]; then
  ok "台帳の base 先行ガード: 照合節が記録手順より前に置かれている"
else
  bad "台帳の base 先行ガード: 照合節が記録手順より前に置かれている（不足: 節が記録手順の後ろにあります）"
fi


# 記録手順 0 が依存するテンプレートの実在。SKILL.md の文字列だけを固定すると、テンプレートの
# 移動・削除で導入先の初回振り返りが cp で止まるのに全 suite が緑のまま残る。
if [[ -f "$LEDGER_TEMPLATE" ]]; then
  ok "観測台帳: テンプレート docs-template/08-knowledge/OBSERVATIONS.md が実在する"
else
  bad "観測台帳: テンプレート docs-template/08-knowledge/OBSERVATIONS.md が実在する（不足: ファイル不在）"
fi
# `Status` の値域は台帳ファイル冒頭のエントリ形式が複製先（`mitigated` の定義と所在書式の正本は
# references/promotion.md）。値域行は
# **配布テンプレから導出**し、本文の針を直書きしない（表現を変えたときに片側だけ古くなる
# のを避ける）。抽出できない形へ変わったら「値域が無い」ではなく赤にする（fail-closed）。
STATUS_DOMAIN_LINE="$(grep -m1 -F -- '- `Status` の値域: ' "$LEDGER_TEMPLATE" || true)"
if [[ -n "$STATUS_DOMAIN_LINE" ]]; then
  ok "観測台帳: Status 値域行を配布テンプレから導出"
else
  bad "観測台帳: Status 値域行を配布テンプレから導出（不足: 値域行を抽出できません）"
fi
if [[ -n "$STATUS_DOMAIN_LINE" ]]; then
  case "$STATUS_DOMAIN_LINE" in
    *'`mitigated`（対策反映を確認済み'*)
      ok "観測台帳: 配布テンプレの Status 値域に mitigated がある" ;;
    *)
      bad "観測台帳: 配布テンプレの Status 値域に mitigated がある（不足: \`mitigated\`）" ;;
  esac
  case "$STATUS_DOMAIN_LINE" in
    *'`promoted`（対策 Issue で追跡中・完了照合前'*)
      ok "観測台帳: promoted は追跡中・完了照合前" ;;
    *)
      bad "観測台帳: promoted の完了照合前という定義が不足" ;;
  esac
  # 所在の接頭辞（`skill:` / `doc:`）は値域行と references/promotion.md の書式規定の両方に現れる。
  # 片側だけ変えると台帳の書式と正本の書式が静かに分かれるので、値域行から接頭辞
  # トークンを抜き出し、同じトークンが references/promotion.md にもあることを見る（抜けなければ赤）。
  STATUS_PREFIX_TOKENS="$(printf '%s\n' "$STATUS_DOMAIN_LINE" | grep -oE '`[a-z]+:' | sort -u | tr '\n' ' ')"
  if [[ -z "$STATUS_PREFIX_TOKENS" ]]; then
    bad "観測台帳: 所在の接頭辞が値域行と promotion.md で一致（不足: 値域行に接頭辞トークンがありません）"
  else
    STATUS_PREFIX_MISSING=""
    for token in $STATUS_PREFIX_TOKENS; do
      grep -qF -- "$token" "$REF_PROMOTION" || STATUS_PREFIX_MISSING="${STATUS_PREFIX_MISSING}${token} "
    done
    if [[ -z "$STATUS_PREFIX_MISSING" ]]; then
      ok "観測台帳: 所在の接頭辞が値域行と promotion.md で一致"
    else
      bad "観測台帳: 所在の接頭辞が値域行と promotion.md で一致（不足: ${STATUS_PREFIX_MISSING%% })"
    fi
  fi
  # 本体台帳は導入先ごとに持つ（ADR-046）ため、存在する配置でだけ照合する。公開ミラーの
  # ように台帳を持たないリポジトリでは比較対象が無く、そこでの不在は drift ではない
  # （実測: feel-flow/ff-dev-toolkit には docs/ 自体が無い）。
  if [[ -f "$LEDGER_REPO" ]]; then
    if grep -qxF -- "$STATUS_DOMAIN_LINE" "$LEDGER_REPO"; then
      ok "観測台帳: 本体台帳の Status 値域行が配布テンプレと一致"
    else
      bad "観測台帳: 本体台帳の Status 値域行が配布テンプレと一致（不足: テンプレと同一の値域行）"
    fi
  fi
fi
# 消費側文書（導入先が読む側）にも分散台帳の所在を写し、旧規則（SSOT 台帳 / observation Issue 起票）の
# 逐語復元を塞ぐ。PR #1187 のレビューで、SKILL.md だけ更新して消費側 3 文書に旧規則が残る形が実測された。
contains "$GIT_WORKFLOW" "観測は起票の前に**作業中リポジトリ**の観測台帳" "分散台帳が git-workflow へ伝播"
contains "$WORKFLOW_PRINCIPLES" "観測記録は作業中リポジトリの観測台帳への定型書き込み" "分散台帳が workflow-principles へ伝播"
not_contains "$WORKFLOW_PRINCIPLES" "SSOT 以外のリポジトリからの observation Issue 起票" "workflow-principles: 旧受け渡し便の記述が復元されていない"
contains "$OSS_README" "作業中リポジトリの観測台帳（無ければテンプレートから作成）へ記録し" "分散台帳が公開 README へ伝播"
not_contains "$OSS_README" "SSOT の観測台帳へ記録し" "公開 README: 旧 SSOT 台帳の記述が復元されていない"
if [[ "$IS_MONOREPO" -eq 1 ]]; then
  contains "$ROOT_README" "作業中リポジトリの観測台帳（無ければテンプレートから作成）へ記録し" "分散台帳がルート README へ伝播"
  not_contains "$ROOT_README" "SSOT の観測台帳へ記録し" "ルート README: 旧 SSOT 台帳の記述が復元されていない"
fi
contains "$SKILL" "**再現価値のある成功パターン（Keep）**" "観察チェックリスト: Keep レンズ"
contains "$SKILL" "**過剰動作**" "観察チェックリスト: 過剰動作レンズ"
# 台帳の読み側（Issue `#1778`）: 観測を拾う前の promoted × open 突き合わせと、読み出し経路の節。
# どちらも無いと台帳は書き込み専用に戻り、promoted 再発時のコメント追記が「気付くこと」依存になる。
contains "$SKILL" "**promoted × open の突き合わせ（台帳の読み戻し）**" "観察チェックリスト: promoted × open の突き合わせ（第 0 項）"
contains "$SKILL" "### 台帳は引く store でもある（読み出し経路）" "観測台帳: 読み出し経路の節"

# スキルの自動起動を左右する trigger 語。skill-frontmatter suite は形式しか見ない
# ので、trigger 語が消えてもどこも赤くならない。
contains "$SKILL" "「振り返り」「retrospective」「セッション振り返り」「プロセス改善の提案」と言われたとき" "frontmatter: trigger 語"

contains "$SKILL" "**振り返りに入る前に、必ず最初にモードを判定する**" "ask モード: 判定を先頭で行う"
contains "$SKILL" "利用者が本スキルを明示指定した → 環境変数に関係なく実施する" "ask/off モード: 明示指定は環境変数を上書き"
contains "$SKILL" "printenv RETROSPECTIVE_MODE" "ask モード: 環境変数を実測するコマンド"
contains "$SKILL" "出力が \`ask\` なら ask モード、\`off\` または上記の別名なら自動発火のみ無効" "ask/off モード: 判定結果の値域"
contains "$SKILL" "**off モード**: 事前注入と Stop fallback はどちらも動作せず" "off モード: 自動振り返りを無効化"
contains "$SKILL" "**毎回実施・問いかけなし**" "既定モード: 問いかけなしで毎回実施"

contains "$SKILL" "このターンがチェーン末尾に到達した" "自動発火: チェーン末尾では振り返りを実施"
contains "$SKILL" "チェーン末尾ではない" "自動発火: 末尾以外は振り返りについて何も書かない"
# Issue `#1612`: 発火条件の定義そのもの。「作業が完了したように見えるか」というターンごとの
# モデル判断へ戻すと、質問・確認待ち・通知のたびに定型 1 行が出る形（OBS-187）へ退行する。
contains "$SKILL" "ワークフローチェーンの末尾に到達したターンであること" "自動発火: 発火条件はチェーン末尾のターン"
contains "$SKILL" "UserPromptSubmit の \`additionalContext\`" "自動発火: 応答生成前に振り返り契約を注入"
# Issue #840: 非対話の単発実行（codex exec）には注入しない規定。判別条件（model +
# bypassPermissions）が references/auto-trigger.md から落ちると、hook 実装だけが知る暗黙挙動になる。
contains "$REF_AUTOTRIGGER" "Codex の非対話の単発実行（UserPromptSubmit 入力が Codex のもので \`permission_mode\` が \`bypassPermissions\`" "自動発火: 非対話の単発実行には事前注入しない"
# https://github.com/feel-flow/ff-dev-toolkit/issues/94: 入れ子の非対話 `claude -p` は
# hook 側で判別できず、抑止の正本は起動側の環境変数。この一文が落ちると、利用側は
# 「hook がいつか判別してくれる」と読んでラッパーに前置きを書かず、ping の exact 一致が
# 再び落ちる。
contains "$REF_AUTOTRIGGER" "起動側が子プロセスの環境へ \`RETROSPECTIVE_MODE=off\` を載せて抑止する" "自動発火: 入れ子の claude 非対話起動は起動側で抑止する"
# Codex の Stop は常に無音で、事前注入だけに委ねる（振る舞いは retrospective-stop-hook が実行で見る）。
contains "$REF_AUTOTRIGGER" "Codex の Stop 入力は常に無音" "自動発火: Codex の Stop は無音で事前注入に委ねる"
contains "$REF_AUTOTRIGGER" "\`context_window\` がオブジェクトで \`turn_id\` が無い入力は Claude Code と読む" "自動発火: model だけで Codex と決めない（Issue \`#3323\`）"

# ── C. 消費側文書への伝播 ────────────────────────────────────────────────────
# 上限・1 行報告・承認境界が片側だけ書き換わるのを検出する。
if [[ -n "$CAP" ]]; then
  CAP_CONSUMERS=("$GIT_WORKFLOW" "$DEPLOYMENT" "$OSS_README")
  if [[ "$IS_MONOREPO" -eq 1 ]]; then
    CAP_CONSUMERS+=("$ROOT_README")
  fi
  for file in "${CAP_CONSUMERS[@]}"; do
    # `#` の右辺はパターン文脈。クォートしないと REPO_ROOT に含まれる [ * ? が
    # パターンとして解釈され、前置き除去が効かずラベルが変わる（fixture の
    # REPO_ROOT は TMPDIR 由来なので実際に踏みうる）。
    contains "$file" "最大 ${CAP} 件" "提案上限が伝播: ${file#"$REPO_ROOT"/}"
  done
fi

if [[ -n "$REPORT_TEXT" ]]; then
  contains "$GIT_WORKFLOW" "$REPORT_TEXT" "1 行報告の文面が git-workflow へ伝播"
fi

contains "$GIT_WORKFLOW" '同一 private 確認済み repo では既定で自動起票し' '起票境界が git-workflow へ伝播'
# git-workflow は `RETROSPECTIVE_FILING=ask` を 3 行に持つため、行固有の文を針にする（文字列だけだと専用文が消えても緑のまま）。
contains "$GIT_WORKFLOW" '起票のスイッチは別で、`RETROSPECTIVE_FILING=ask` は同一 private の範囲も承認待ち式にする' '起票の保険スイッチが git-workflow へ伝播'
contains "$WORKFLOW_PRINCIPLES" '同一 private 確認済み repo では既定で自動実行し' '起票境界が workflow-principles へ伝播'
contains "$WORKFLOW_PRINCIPLES" "包括的な実行指示（「最後までやって」等）を直接出している場合だけ" "包括指示の例外（ask モード）が workflow-principles へ伝播"
# 適用タイミング表は「どこまでがノンストップか」を読む 3 つ目の導線。ここだけ
# 落ちると「起票は承認待ち」と読める旧規定の表が残る（Issue #1451 で既定が自動起票になった）。
contains "$WORKFLOW_PRINCIPLES" '`/retrospective` の起票は同一 private 確認済み repo の自動実行と、外部公開の承認境界に従う' '起票境界が適用タイミング表へ伝播'
contains "$WORKFLOW_PRINCIPLES" 'ノンストップの範囲が**実施と送信境界を通過した起票まで**' 'ノンストップ範囲の終端が明示'
contains "$DEPLOYMENT" '起票は同一 private 確認済み repo では既定で自動実行する' '起票境界が DEPLOYMENT へ伝播'
# DEPLOYMENT / README は Changelog や別節にも同じ文字列を持つため、本文行に固有の文脈を針に含める。
contains "$DEPLOYMENT" '外部公開の承認境界） ← 詳細' '外部公開の承認境界が DEPLOYMENT へ伝播'
contains "$OSS_README" '起票は同一 private 確認済み repo では既定で自動実行する' '起票境界が公開 README へ伝播'
contains "$OSS_README" '外部公開の承認境界） |' '外部公開の承認境界が公開 README へ伝播'
if [[ "$IS_MONOREPO" -eq 1 ]]; then
  contains "$ROOT_README" '起票は同一 private 確認済み repo では既定で自動実行する' '起票境界がルート README へ伝播'
  contains "$ROOT_README" '外部公開の承認境界） |' '外部公開の承認境界がルート README へ伝播'
fi

# スキル未解決時のフォールバック 1 行（`Unknown skill` を「スキル不在」と誤結論しない手順）。
# チェーン手順は文書側がプラグインより新しくなりうる（docs-template は展開先に残る）ため、
# 全消費側文書に**同一の 1 行**が要る。句の針は正本（git-workflow）の行にだけ張り、
# 他の消費側はその行と完全一致することを見る（同じ 7 句を 5 ファイルへ重ねて張らない）。
FALLBACK_NEEDLES=(
  "スキル未解決時のフォールバック|プラグインを更新するか、インストール済みプラグインの \`skills/<スキル名>/SKILL.md\` を直接 Read して手順に従う"
  "スキル名の確認手順|セッションの利用可能スキル一覧をキーワードで検索して実名を確認"
  "プレフィックス両試行|プレフィックス付き（\`<プラグイン名>:<スキル名>\`）と無しの両方を試す"
  "別レジストリの区別|\`ListSkills\` が返すのは claude.ai 側の別レジストリであり、その空振りを不在の根拠にしない"
  "分割インストールの突き合わせ|プラグインが複数ディレクトリへ分割インストールされ、一部スキルが当該セッションのレジストリに載っていないことがある"
  "分割インストールの実体突き合わせ操作|インストール済みプラグインディレクトリの中身を突き合わせる"
  "分割インストール時の結論ガード|その場合はリポジトリ側の SKILL.md を読んで手順に従う（スキルが存在しないと結論しない）"
)
# 正本の行は `**スキル未解決時のフォールバック**` の見出し語を含む行。1 行に定まらなければ
# 照合の基準が無いので赤にする（fail-closed）。句はその**行の中**で照合する — ファイル全体の
# どこかに在るだけでは、行を縮めて句を別の行へ逃がした形（消費側へ届くのは縮めた行だけ）を
# 緑で通してしまう。
FALLBACK_LINE="$(grep -F -- "**スキル未解決時のフォールバック**" "$GIT_WORKFLOW" || true)"
if [[ -z "$FALLBACK_LINE" || "$FALLBACK_LINE" == *$'\n'* ]]; then
  bad "フォールバック行: 正本（git-workflow）の行を 1 行に特定（不足: **スキル未解決時のフォールバック** の行がちょうど 1 行）"
else
  ok "フォールバック行: 正本（git-workflow）の行を 1 行に特定"
  for entry in "${FALLBACK_NEEDLES[@]}"; do
    case "$FALLBACK_LINE" in
      *"${entry#*|}"*) ok "${entry%%|*}: 正本（git-workflow）の行に在る" ;;
      *) bad "${entry%%|*}: 正本（git-workflow）の行に在る（不足: ${entry#*|}）" ;;
    esac
  done
  FALLBACK_COPIES=("$WORKFLOW_PRINCIPLES" "$DEPLOYMENT" "$OSS_README")
  if [[ "$IS_MONOREPO" -eq 1 ]]; then
    FALLBACK_COPIES+=("$ROOT_README")
  fi
  for file in "${FALLBACK_COPIES[@]}"; do
    # `#` の右辺はパターン文脈。クォートしないと REPO_ROOT に含まれる [ * ? が
    # パターンとして解釈され、前置き除去が効かずラベルが変わる。
    if grep -qxF -- "$FALLBACK_LINE" "$file"; then
      ok "フォールバック行が正本と一致: ${file#"$REPO_ROOT"/}"
    else
      bad "フォールバック行が正本と一致: ${file#"$REPO_ROOT"/}（不足: git-workflow と同一の行）"
    fi
  done
fi

# ── B2. 条件付きで読む references への振り分け ─────────────────────────────────
# 本線の SKILL.md は毎回読まれ、references/*.md は振り分け表の条件に当たったときだけ
# 読まれる。表の行が消えると、reference に置いた規定は存在しても**読まれる経路が無い**。
# 行ごとに「読む条件 + リンク」を針にし、表と references/ の実体を双方向に照合する。
REF_ROUTES=(
  "filing.md|| 提案が 1 件以上ある（閾値到達・特急レーン・台帳へ書き込めないリポジトリでの提案） | [references/filing.md](references/filing.md) |"
  "promotion.md|| 閾値到達エントリの昇格先を決める・\`promoted\` / \`mitigated\` のエントリへ再発を記録する・昇格を見送る・発行済み Issue の対策完了を照合する | [references/promotion.md](references/promotion.md) |"
  "effort.md|| \`ff-effort\` ブロックを持つ Issue がこのセッションでマージされた、または前回の集計から \`ff-effort\` 付き Issue が増えた | [references/effort.md](references/effort.md) |"
  "legacy-intake.md|| SSOT リポジトリで実行する（旧版が起票した \`[observation]\` Issue の残件は同ファイル手順 1 の検索で確かめる） | [references/legacy-intake.md](references/legacy-intake.md) |"
  "auto-trigger.md|| hook を変更する・自動発火の挙動を確かめる・入れ子の非対話起動を組む | [references/auto-trigger.md](references/auto-trigger.md) |"
)
for route in "${REF_ROUTES[@]}"; do
  contains "$SKILL" "${route#*|}" "振り分け表: ${route%%|*} を読む条件とリンク"
done

# 表に載らない reference は読まれる経路が無く、表のリンク先が無ければ条件に当たっても開けない。
# 実体（references/*.md）の各ファイルが表の節にちょうど 1 回リンクされ、表の各リンク先が
# 実在することを両向きに見る。
ROUTING_HEADING="### 条件付きで読む references"
if ! ROUTING_SECTION="$(section_scope_extract "$SKILL" "$ROUTING_HEADING")"; then
  bad "振り分け表: 節を切り出せる（不足: ${ROUTING_SECTION}）"
else
  ok "振り分け表: 節を切り出せる"
  REF_FILES_SEEN=0
  for ref_file in "$SKILL_REFS"/*.md; do
    [[ -e "$ref_file" ]] || continue
    REF_FILES_SEEN=$((REF_FILES_SEEN + 1))
    ref_name="${ref_file##*/}"
    n="$(FF_NEEDLE="](references/${ref_name})" awk 'index($0, ENVIRON["FF_NEEDLE"]) { c++ } END { print c + 0 }' <<<"$ROUTING_SECTION")"
    once_verdict "$n" "](references/${ref_name})" "振り分け表: references/${ref_name} が表に載っている"
  done
  if [[ "$REF_FILES_SEEN" -eq 0 ]]; then
    bad "振り分け表: references/ の実体を列挙できる（不足: references/*.md が 0 件）"
  fi
  ROUTE_TARGETS="$(awk '{ line = $0; while (match(line, /\]\(references\/[^)]*\)/)) { print substr(line, RSTART + 2, RLENGTH - 3); line = substr(line, RSTART + RLENGTH) } }' <<<"$ROUTING_SECTION")"
  ROUTE_MISSING=""
  while IFS= read -r target; do
    [[ -n "$target" ]] || continue
    [[ -s "$(dirname "$SKILL")/$target" ]] || ROUTE_MISSING="${ROUTE_MISSING}${target} "
  done <<<"$ROUTE_TARGETS"
  if [[ -z "$ROUTE_TARGETS" ]]; then
    bad "振り分け表: リンク先がすべて実在する（不足: 表にリンクが 1 件も無い）"
  elif [[ -z "$ROUTE_MISSING" ]]; then
    ok "振り分け表: リンク先がすべて実在する"
  else
    bad "振り分け表: リンク先がすべて実在する（不足: ${ROUTE_MISSING% }）"
  fi
fi

# 他のスキル・hook・文書は節名で参照している（例: hook の注入文の「承認と起票」、
# create-issue の「集計レポートの実行」）。見出しがスキル内に 0 本なら参照が切れ、
# 2 本以上なら参照先が一意に定まらない。本線と references/ を合わせてちょうど 1 本を見る。
REFERENCED_HEADINGS=(
  "#### Count の単位"
  "### 承認と起票"
  "### 昇格閾値と特急レーン"
  "### 起票前の既存確認（必須）"
  "## 集計レポートの実行（較正トリガの唯一の発火点）"
)
for heading in "${REFERENCED_HEADINGS[@]}"; do
  # awk は読めないファイルで非 0 を返し set -e で止まる（cat | grep -c の || true は読み取り
  # 失敗を握り潰して残りのファイルだけで数えてしまう）。
  n="$(LC_ALL=C awk -v h="$heading" '{ sub(/\r$/, "") } $0 == h { c++ } END { print c + 0 }' "$SKILL" "$SKILL_REFS"/*.md)"
  once_verdict "$n" "$heading" "外部参照される見出し: ${heading#\#* }"
done

# 節名に加えてファイルまで指す参照は、節の移動で指す先が古くなる（見出しの一意性だけでは
# 見えない）。配布テンプレートが旧ファイルを正本として指す形の復元を塞ぐ。
not_contains "$WORKFLOW_PRINCIPLES" "skills/retrospective/SKILL.md\`「承認と起票」" "workflow-principles: 承認と起票の正本を旧ファイル（SKILL.md）で指していない"

# ── D. /ace-curate との責務分離 ──────────────────────────────────────────────
contains "$ACE_CURATE" "ACE Playbook ではなく \`/retrospective\` の提案経路で扱う" "責務分離: ACE 側からの送り先明示"
contains "$SKILL" "本スキルで扱わず、\`/ace-curate\`（または ACE Playbook への追記）へ回す" "責務分離: retrospective 側からの送り先明示"

# ── E. 集計レポートの読み方（工数の単位を人時へ移した後の除外） ─────────────────
# 人時化で除外の種類が 1 つ増えた（excluded_unit_mismatch）。読み方の表に行が無いと、
# 振り返りが単位の食い違いを受け取っても行動が決まらない。旧 d ブロックは除外ではなく
# 正規化される（較正母集団を捨てない）ことも同じ行で固定する。
contains "$REF_EFFORT" '| `excluded_unit_mismatch` が 1 以上 |' "effort.md: 単位の食い違い（excluded_unit_mismatch）の読み方と行動がある"
contains "$REF_EFFORT" '1d = 8h で人時へ正規化して母集団に入れている' "effort.md: 旧 d ブロックは除外でなく正規化される旨"

# ── F. ハーネス・スリム化方針 / 許容範囲見送り / Keep 卒業提案 ────────────────
section_contains "$WORKFLOW_PRINCIPLES" '### 原則4: 定型判断の即決と熟慮の起動条件' \
  '不可逆な安全境界（C）・外部環境の非自明な罠（B）・決定論的ヘルパ' \
  "スリム化方針: 原則 4 がハーネスの責務を 3 領域へ絞る"
section_contains "$WORKFLOW_PRINCIPLES" '### 原則4: 定型判断の即決と熟慮の起動条件' \
  '推論の進化に合わせて既存のものも段階的に削る' \
  "スリム化方針: 原則 4 が既存細部対策の段階的削減を明記"
section_contains "$REF_PROMOTION" "$PROMO_ORDER_HEADING" \
  '推論委譲・許容範囲の入口判定' \
  "スリム化方針: promotion.md の提案検討順が推論委譲・許容範囲の入口判定を通す"
section_contains "$REF_PROMOTION" "$PROMO_ORDER_HEADING" \
  '「既存の細部指示・過剰チェック・契約針を削る（卒業させる）Issue 提案」' \
  "Keep 卒業回路: promotion.md が細部指示・過剰チェック・契約針を削る Issue 提案を明記"
section_contains "$REF_PROMOTION" '## `mitigated`（対策済みを状態として書き戻す）' \
  '**許容範囲（上位原則・推論委譲）による昇格見送り**:' \
  "許容範囲見送り: promotion.md が許容範囲による昇格見送りを定義"
section_contains "$REF_PROMOTION" '## `mitigated`（対策済みを状態として書き戻す）' \
  '許容範囲（上位原則・推論委譲）として昇格を見送り、`Status: mitigated` へ書き戻して再提案を抑止する' \
  "許容範囲見送り: promotion.md が mitigated 書き戻しによる再提案抑止を明記"
section_contains "$SKILL" '### 昇格閾値と特急レーン' \
  '許容範囲（上位原則・推論委譲）として `mitigated` へ見送り書き戻す' \
  "許容範囲見送り: SKILL.md が許容範囲の mitigated 見送りを明記"
section_contains "$SKILL" '### 昇格閾値と特急レーン' \
  '不要になった細部指示・過剰チェック・契約針を削る卒業 Issue 提案' \
  "Keep 卒業回路: SKILL.md が Keep からの卒業 Issue 提案を明記"
preflight_contains '推論委譲・許容範囲に該当するか' \
  "スリム化方針: filing.md の起票前確認が推論委譲・許容範囲判定へ接続"
contains "$REF_LEDGER" '既存の細部指示・過剰チェック・契約針を削る（卒業させる）Issue 提案' \
  "Keep 卒業回路: ledger.md が Keep の卒業 Issue 提案を明記"
not_contains "$REF_LEDGER" '`Kind: keep` の閾値到達は Issue ではなく**定着提案**' \
  "Keep 卒業回路: ledger.md に Issue 化を禁じる旧 Keep 規定が復元されていない"

# ── G. 振り返り直後の「作業のまとめ」と待ち/ブロック Issue 表記 ────────────────
section_contains "$GIT_WORKFLOW" '### 最終出力: 作業のまとめ（振り返りの直後に常時出力）' \
  '振り返りブロック（上の 1 行報告または `## セッション振り返り`）の**さらに直後**へ改行し、毎回簡潔な `## 作業のまとめ` を出力する' \
  "作業のまとめ: git-workflow.md が振り返り直後の常時出力を定義"
section_contains "$GIT_WORKFLOW" '### 最終出力: 作業のまとめ（振り返りの直後に常時出力）' \
  '**`blocked` ラベル付与およびタイトル先頭 `【xxx待ち】`（日付は `YYYY-MM-DD`）反映の有無**を必ず明記する' \
  "作業のまとめ: git-workflow.md が OPEN 残存 Issue の要因・blocked/タイトル反映有無を要求"
section_contains "$GIT_WORKFLOW" '### 最終出力: 作業のまとめ（振り返りの直後に常時出力）' \
  '判断・選択が必要な場合は選択肢を列挙し、**推奨選択肢と理由**を明示する' \
  "作業のまとめ: git-workflow.md が選択肢時の推奨案と理由の明示を要求"
section_contains "$WORKFLOW_PRINCIPLES" '### 原則1: ノンストップフロー（フルオート）' \
  '→ 作業のまとめ（完了内容・Issue OPEN/CLOSED と要因・次アクション＋推奨選択肢）' \
  "作業のまとめ: workflow-principles.md 原則 1 のフロー図へ作業のまとめを記載"
contains "$SKILL" '簡潔な `## 作業のまとめ`' \
  "作業のまとめ: retrospective SKILL.md が振り返り直後の作業のまとめを参照"
section_contains "$REF_FILING" '## 振り返り直後の「作業のまとめ」' \
  '振り返りブロックの行頭検出を壊さないよう**振り返り出力の直後へ改行して** `## 作業のまとめ` を続ける' \
  "作業のまとめ: filing.md が Stop hook 行頭検出を壊さない配置を明記"
section_contains "$CREATE_ISSUE_WRITING" '### 作業を始められる日' \
  '**タイトル先頭に待ち表記を置く**' \
  "待ち表記: writing.md がタイトル先頭の【xxx待ち】表記を定義"
section_contains "$CREATE_ISSUE_WRITING" '### 作業を始められる日' \
  '**タイトル内の日付フォーマットは `YYYY-MM-DD` に統一する**' \
  "待ち表記: writing.md がタイトル内日付の YYYY-MM-DD 統一を定義"

echo
if [[ "$FAIL" -gt 0 ]]; then
  echo "✗ retrospective contract verify: $FAIL 件失敗 / $PASS 件成功" >&2
  exit 1
fi

echo "✓ retrospective contract verify: 全 $PASS 件 pass"
