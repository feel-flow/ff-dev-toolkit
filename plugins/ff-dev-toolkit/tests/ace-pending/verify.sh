#!/usr/bin/env bash
# ACE候補の保存・再評価・lookup統合（Issue `#2040`）。
# run-all-required: yes 候補の保全・解決・検索が未検証のまま完了させない
# 空振り検出: CLI不在/空、候補台帳の空ファイル/不正schema、件数report不在/0件一致/重複/書式変更を赤とする。認識済schemaの候補0件・容量内の無書込は正常として実測する。
# 空振り検出: --playbook のドライブ文字の形（Issue `#2367`。2026-10-26 に WSL で実測、変異なしは 116 件緑）。MSYS でも置き場を \ で切らない → 1 件赤、ace-pending.sh を `/` 始まりだけの判定へ戻す → MSYS の 3 件赤。ドライブ直下（C:/PLAYBOOK.md）の置き場を C:/ へ補う処理は、Linux の再現では「C:」が普通のディレクトリ名で `cd` が通るため外しても赤にならない（Windows の Git Bash で `cd C:` が失敗し `cd C:/` が通ることを実測して補正を入れた）。
# 変異検出: 空の引用行（Issue `#2372`。2026-10-26 に WSL で実測、変異なしは 128 件緑）。書き込みを `> ` へ戻す → 行末空白と冪等の 8 件赤、検証を `^> ` だけへ戻す → 保存の 2 件赤、再送の比較から旧版の正規化を外す → 4 件赤、正規化を空白だけ（`^> *$`）に狭める → tab の 2 件赤。
# 変異検出: --ace-playbook の playbook/ 列挙（Issue `#3154`。2026-12-03 に macOS で実測、変異なしは 144 件緑。件数は前のケースの保留記録・stage 残りが後のケースへ連鎖した分を含む）。lib を修正前へ戻す、または `diff --cached` 側を外す → stage 済み（変更・新規）の P 行・commit のパス集合・stage 残り・削除・rename・索引だけ・fixture 復元の 8 件赤（未 stage と未追跡の P 行は緑のまま）、`--no-renames` を外す → rename ほか 3 件赤、`--diff-filter=d` → 削除・rename ほか 4 件赤、`--diff-filter=MD`（新規を落とす）→ 新規の P 行ほか 4 件赤、`ls-files` の `-m` を外す → 未 stage の P 行ほかが赤のうえ fixture 準備で中断（rc=128）、作業ツリーに無いパスの停止を外す → 削除・rename・索引だけほか 4 件赤、停止を書き込み口任せ（claim の再生成の後）へ戻す → 3 ケースが文言・claim・索引の不一致で赤ほか 4 件赤、テスト側で最初の add と discard を外す（空振り）→ fixture 前提の 2 件赤、戻し方の案内から索引に残っているパス向けの `git restore --worktree` を外す → 3 ケース赤、名指しの重複除去を外す → 索引だけの 1 件赤。
set -euo pipefail
HERE="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PLUGIN="$(CDPATH='' cd -P -- "$HERE/../.." && pwd -P)"
# shellcheck source=../lib/git-fixture.sh
. "$PLUGIN/tests/lib/git-fixture.sh"
# shellcheck source=../lib/blind-mkdir.sh
. "$PLUGIN/tests/lib/blind-mkdir.sh"
CLI="$PLUGIN/scripts/ace-pending.sh"
LOOKUP="$PLUGIN/scripts/knowledge-lookup.sh"
for file in "$CLI" "$LOOKUP" "$PLUGIN/scripts/lib/ace-pending-functions.sh"; do
  if [ ! -f "$file" ] || [ ! -s "$file" ] || [ ! -r "$file" ]; then
    printf '✗ ace-pending: 対象を読めません: %s\n' "$file" >&2; exit 1
  fi
done
TMP="$(mktemp -d "${TMPDIR:-/tmp}/ace-pending-test.XXXXXX")"
cleanup() {
  local rc=$?
  if [ "$rc" -ne 0 ] && [ -f "$TMP/count-err" ]; then cat "$TMP/count-err" >&2; fi
  rm -rf -- "$TMP"
}
trap cleanup EXIT
PASS=0; FAIL=0
ok() { PASS=$((PASS + 1)); printf '✓ %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '✗ %s\n' "$1"; }
expect_rc() {
  local label="$1" expected="$2" rc=0; shift 2
  "$@" >"$TMP/out" 2>"$TMP/err" || rc=$?
  if [ "$rc" -eq "$expected" ]; then ok "$label (rc=$rc)"; else bad "$label: expected=$expected actual=$rc"; cat "$TMP/out" "$TMP/err"; fi
}
contains() { if grep -Fq -- "$2" "$1"; then ok "$3"; else bad "$3"; cat "$1"; fi; }
same() { if cmp -s "$1" "$2"; then ok "$3"; else bad "$3"; fi; }
absent() { if [ ! -e "$1" ]; then ok "$2"; else bad "$2"; fi; }
BOOK="$TMP/project/custom docs/PLAYBOOK.md"
PENDING="${BOOK%/*}/PENDING_CANDIDATES.md"
mkdir -p -- "${BOOK%/*}"
cat >"$BOOK" <<'BOOK'
---
title: ACE Playbook
version: 1.0.0
status: draft
owner: fixture
created: 2026-10-23
updated: 2026-10-23
changeImpact: medium
ace_entry_count: 1
---

# ACE Playbook

## エントリ一覧

### ACE-1-1: existing needle

| Category | testing | Origin | fixture PR 1 |
| Date | 2026-10-23 |
| Helpful | 0 | Harmful | 0 |
| Status | active |

existing needle body.

---

## Changelog

### [1.0.0] - 2026-10-23

#### 追加

- ACE-1-1: seed
BOOK
BODY="$TMP/body.md"; REPORT="$TMP/capacity.txt"
printf 'needle body\n\n### ACE-999: quoted heading\n| Category | architecture |\n---\n' >"$BODY"
printf 'testing: 1\nブロック上限: 1 件/カテゴリ\n' >"$REPORT"
defer() {
  bash "$CLI" defer --playbook "$BOOK" --id PENDING-PR-900-1 --category testing \
    --origin 'fixture PR 900' --title 'needle pending' --body-file "$BODY" \
    --capacity-report "$REPORT" --capacity-rc 0 --proposed 1 "$@"
}
lookup() { bash "$LOOKUP" --root "$TMP/project" --playbook "$BOOK" --offline "$@"; }

expect_rc '初期statusは不在を0件として返す' 0 bash "$CLI" status --playbook "$BOOK"
contains "$TMP/out" 'PENDING_COUNT=0' '初期0件'
absent "$PENDING" 'statusはstoreを作らない'
lookup needle >"$TMP/baseline-text"
lookup --format tsv --all needle body >"$TMP/baseline-tsv"
same "$HERE/fixtures/lookup-without-pending.txt" "$TMP/baseline-text" '不在のtextは変更前の固定出力と一致'
same "$HERE/fixtures/lookup-without-pending.tsv" "$TMP/baseline-tsv" '不在のTSVは変更前の固定出力と一致'
printf 'testing: 0\nブロック上限: 1 件/カテゴリ\n' >"$REPORT"
expect_rc '容量内は従来の追記へ戻す' 0 defer
contains "$TMP/out" 'PENDING_REASON=capacity-available' '容量内の明示'
absent "$PENDING" '容量内はstoreへ書かない'
lookup needle >"$TMP/after-text"
lookup --format tsv --all needle body >"$TMP/after-tsv"
same "$TMP/baseline-text" "$TMP/after-text" '不在のtext出力は同一'
same "$TMP/baseline-tsv" "$TMP/after-tsv" '不在のTSV出力は同一'

printf 'testing: 1\nブロック上限: 1 件/カテゴリ\n' >"$REPORT"
expect_rc '上限で候補を保存' 0 defer
contains "$TMP/out" 'PENDING_COUNT=1' '保存後1件'
cp "$PENDING" "$TMP/saved"
expect_rc '同ID同内容の再送は冪等' 0 defer
same "$PENDING" "$TMP/saved" '再送で重複しない'
expect_rc '同ID異内容は拒否' 1 defer --title changed
same "$PENDING" "$TMP/saved" '拒否後に元候補を保全'
# 空の引用行（Issue `#2372`）: 本文の空行は行末に空白の無い `>` で保存する。`> ` は markdownlint の MD009 に
# 当たり、整形で空白だけ消されると検証が全体を不正と読んでいた。旧版の `> ` も読み、同じ内容の再送は冪等のまま
if grep -qx '>' "$PENDING" && ! grep -q ' $' "$PENDING"; then ok '空行は行末空白の無い > で保存'; else bad '空行が > で保存されない / 行末空白が残る'; fi
sed 's/^>$/> /' "$TMP/saved" >"$PENDING"
expect_rc '旧版の > （行末空白付き）のストアも読む' 0 bash "$CLI" status --playbook "$BOOK"
expect_rc '旧版の > のストアも lookup が読む' 0 lookup needle
contains "$TMP/out" 'PENDING-PR-900-1' '旧版のストアの候補を lookup が返す'
expect_rc '旧版の > で保存済みの同ID同内容の再送は冪等' 0 defer
contains "$TMP/out" 'PENDING_REASON=already-present' '旧版の空の引用行は同じ内容として比べる'
awk '!done && /^> needle body$/ { print "needle body"; done = 1; next } { print }' "$TMP/saved" >"$PENDING"
expect_rc '引用でない本文行は従来どおり拒否' 2 bash "$CLI" status --playbook "$BOOK"
contains "$TMP/err" '本文は引用行で保存してください' '引用でない本文行の拒否理由'
# 空白だけ・tab だけの本文行も `>` に寄せ、旧版の `>   ` / `> <tab>` からの再送も冪等
cp "$TMP/saved" "$PENDING"
WSBODY="$TMP/ws-body.md"
printf 'ws body\n  \n\t\nend\n' >"$WSBODY"
expect_rc '空白・tab だけの本文行を含む候補を保存' 0 defer --id PENDING-PR-900-7 --body-file "$WSBODY"
ws_quotes="$(awk '/^### PENDING-PR-900-7:/ { e = 1 } e && $0 == ">" { n++ } e && $0 == "---" { e = 0 } END { print n + 0 }' "$PENDING")"
if [ "$ws_quotes" -eq 2 ] && ! grep -q '[[:blank:]]$' "$PENDING"; then ok '空白・tab だけの行は行末空白の無い > で保存'; else bad "空白・tab だけの行の保存が違う（> の行 ${ws_quotes} 件）"; fi
awk '/^### PENDING-PR-900-7:/ { e = 1 } e && $0 == ">" { n++; print (n == 1 ? ">   " : "> \t"); next } e && $0 == "---" { e = 0 } { print }' "$PENDING" >"$TMP/ws-legacy"
cp "$TMP/ws-legacy" "$PENDING"
expect_rc '旧版の空白・tab の引用行からの同内容の再送は冪等' 0 defer --id PENDING-PR-900-7 --body-file "$WSBODY"
contains "$TMP/out" 'PENDING_REASON=already-present' '旧版の空白・tab の引用行は同じ内容として比べる'
cp "$TMP/saved" "$PENDING"
printf 'testing: 1\ncoding: 0\nブロック上限: 1 件/カテゴリ\n' >"$REPORT"
expect_rc '混在: 停止根拠なしの容量内カテゴリは保存しない' 0 defer --id PENDING-PR-900-2 --category coding
same "$PENDING" "$TMP/saved" '停止根拠なしでは元候補だけ'
expect_rc '混在: testingの停止を根拠にcoding候補も保存' 0 defer --id PENDING-PR-900-2 --category coding --capacity-category testing
contains "$TMP/out" 'PENDING_COUNT=2' '混在する全2候補を保全'
expect_rc '混在: codingもpendingとして引ける' 0 lookup needle
contains "$TMP/out" 'PENDING-PR-900-2' '容量内カテゴリの候補も失わない'
expect_rc '混在: 停止カテゴリがreportに無ければ赤' 2 defer --capacity-category missing
printf 'testing: 2\ncoding: 0\nブロック上限: 1 件/カテゴリ\n' >"$REPORT"
expect_rc '既に超過: 原因カテゴリの追加予定0でも他候補を保全' 0 defer --id PENDING-PR-900-3 --category coding --capacity-category testing --capacity-rc 1 --proposed 0
contains "$TMP/out" 'PENDING_COUNT=3' '既存超過で全3候補を保持'
expect_rc '既存超過fixtureの候補を解決' 0 bash "$CLI" resolve --playbook "$BOOK" --id PENDING-PR-900-3 --decision rejected --result fixture-cleanup
expect_rc '混在fixtureのcoding候補を解決' 0 bash "$CLI" resolve --playbook "$BOOK" --id PENDING-PR-900-2 --decision rejected --result fixture-cleanup
same "$PENDING" "$TMP/saved" '他カテゴリの除去後も元候補を保全'
printf 'testing: 1\nブロック上限: 1 件/カテゴリ\n' >"$REPORT"
expect_rc '独自配置から保留を本文検索' 0 lookup 'quoted heading'
contains "$TMP/out" 'PENDING-PR-900-1' '本文にだけある語もヒット'
contains "$TMP/out" '保留（pending。採用前の候補' '採用前の状態を明示'
expect_rc 'AND検索/TSV' 0 lookup --format tsv --all needle body
contains "$TMP/out" $'pending\tPENDING-PR-900-1\tpending\tCategory=testing Origin=fixture PR 900' 'TSVは専用store/status'
awk -F '\t' '$1=="pending" { n++; if (NF != 6 || $3 != "pending" || $4 != "Category=testing Origin=fixture PR 900" || $5 != "needle pending" || $6 !~ /PENDING_CANDIDATES.md#/) exit 1 } END { if(n!=1) exit 1 }' "$TMP/out" && ok 'TSV6列' || bad 'TSV6列'
expect_rc 'AND不一致は0件' 0 lookup --all needle absentword
contains "$TMP/out" 'pending=0' '候補の空一致を明示'
expect_rc '再評価しても容量不足なら保持' 0 defer
same "$PENDING" "$TMP/saved" '再満杯の候補を保全'
expect_rc 'promoted-openへ混ぜない' 2 bash "$LOOKUP" --root "$TMP/project" --playbook "$BOOK" --promoted-open --offline
if grep -Fq 'PENDING-PR-900-1' "$TMP/out"; then bad 'promoted-openは候補を出さない'; else ok 'promoted-openは観測台帳だけ'; fi

expect_rc '件数検査rc2を容量不足に置換しない' 2 defer --capacity-rc 2
same "$PENDING" "$TMP/saved" '検査不成立は保全'
expect_rc 'report不在は赤' 2 defer --capacity-report "$TMP/missing"
for fixture in empty no-limit no-category duplicate changed no-unit huge; do
  case "$fixture" in
    empty) : >"$REPORT" ;;
    no-limit) printf 'testing: 1\n' >"$REPORT" ;;
    no-category) printf 'coding: 1\nブロック上限: 1 件/カテゴリ\n' >"$REPORT" ;;
    duplicate) printf 'testing: 1\ntesting: 1\nブロック上限: 1 件/カテゴリ\n' >"$REPORT" ;;
    no-unit) printf 'testing: 1\nブロック上限: 1\n' >"$REPORT" ;;
    changed) printf 'testing = 1\nブロック上限: 1 件/カテゴリ\n' >"$REPORT" ;;
    huge) printf 'testing: 999999999999999999999999\nブロック上限: 1 件/カテゴリ\n' >"$REPORT" ;;
  esac
  expect_rc "不正report: $fixture" 2 defer
  same "$PENDING" "$TMP/saved" "不正reportの保全: $fixture"
done
printf 'testing: 1\nブロック上限: 1 件/カテゴリ\n' >"$REPORT"
expect_rc '本文不在は赤' 2 defer --body-file "$TMP/missing"
: >"$TMP/empty-body"
expect_rc '空の通常ファイルの本文は赤' 2 defer --body-file "$TMP/empty-body"
same "$PENDING" "$TMP/saved" '本文不成立でも保全'
chmod 000 "$REPORT"
if [ ! -r "$REPORT" ]; then expect_rc '読めないreportは赤' 2 defer; else printf '  ○ skip: このfilesystem/権限ではreportの読取拒否を再現できません\n'; fi
chmod 600 "$REPORT"
chmod 000 "$PENDING"
if [ ! -r "$PENDING" ]; then expect_rc '読めない候補storeは赤' 2 lookup needle; else printf '  ○ skip: このfilesystem/権限ではstoreの読取拒否を再現できません\n'; fi
chmod 600 "$PENDING"
mkdir "$PENDING.lock"
expect_rc '同じstoreの更新中は拒否' 2 defer
# 競合した mkdir が rc 0 で終わる環境（uutils。Issue `#3438`）でも、取られているロックを取れたことにしない
ff_blind_mkdir_write "$TMP/blind-mkdir" || bad 'mkdir の代役を作れない'
blind_mkdir() { PATH="$TMP/blind-mkdir:$PATH" "$@"; }
expect_rc 'mkdir が rc 0 を返しても、更新中のstoreは拒否' 2 blind_mkdir defer
contains "$TMP/err" '別の候補更新が進行中' '拒否の理由はロック'
if [ -d "$PENDING.lock" ]; then ok '相手のロックを消さない'; else bad '相手のロックを消した'; mkdir "$PENDING.lock"; fi
rmdir "$PENDING.lock"
same "$PENDING" "$TMP/saved" '並走の候補を壊さない'

for fixture in empty malformed duplicate; do
  case "$fixture" in
    empty) : >"$PENDING" ;;
    malformed) printf '# wrong schema\n' >"$PENDING" ;;
    duplicate) cat "$TMP/saved" >"$PENDING"; awk '/^### / { keep=1 } keep {print}' "$TMP/saved" >>"$PENDING" ;;
  esac
  cp "$PENDING" "$TMP/broken"
  expect_rc "不正storeを0件にしない: $fixture" 2 lookup needle
  expect_rc "不正storeを上書きしない: $fixture" 2 defer
  same "$PENDING" "$TMP/broken" "不正storeの保全: $fixture"
done
cp "$TMP/saved" "$PENDING"
expect_rc '解決対象ID不在は拒否' 1 bash "$CLI" resolve --playbook "$BOOK" --id PENDING-PR-901-1 --decision rejected --result reason
same "$PENDING" "$TMP/saved" '不在IDで他の候補を削除しない'
expect_rc '実在しないACEへ解決しない' 1 bash "$CLI" resolve --playbook "$BOOK" --id PENDING-PR-900-1 --decision added --result ACE-9999-1
same "$PENDING" "$TMP/saved" '解決先不在は保留を保持'
for decision in added reused rejected; do
  if [ "$decision" = rejected ]; then result='novelty rejected'; else result=ACE-1-1; fi
  expect_rc "解決: $decision" 0 bash "$CLI" resolve --playbook "$BOOK" --id PENDING-PR-900-1 --decision "$decision" --result "$result"
  contains "$TMP/out" 'PENDING_COUNT=0' "$decision: 空storeを認識"
  expect_rc "$decision: lookupは有効な空候補storeを検索" 0 lookup needle
  contains "$TMP/out" 'pending=0' "$decision: 0候補"
  if [ "$decision" != rejected ]; then defer >"$TMP/out"; fi
done

cp "$BOOK" "$TMP/book-before-id-cases"
awk '/^## Changelog/ { exit } { print }' "$BOOK" >"$TMP/book-with-ids"
for target in ACE-1-2-3 ACE-i425-1-2; do
  printf '### %s: nested canonical ID\n\n| Category | testing | Origin | fixture PR 1 |\n| Helpful | 0 | Harmful | 0 |\n| Status | active |\n\nbody.\n\n---\n\n' "$target" >>"$TMP/book-with-ids"
done
awk '/^## Changelog/ { emit=1 } emit { print }' "$BOOK" >>"$TMP/book-with-ids"
cp "$TMP/book-with-ids" "$BOOK"
for target in ACE-1-2-3 ACE-i425-1-2; do
  for decision in added reused; do
    defer >"$TMP/out"
    expect_rc "多段ID: $target / $decision" 0 bash "$CLI" resolve --playbook "$BOOK" --id PENDING-PR-900-1 --decision "$decision" --result "$target"
    contains "$TMP/out" 'PENDING_COUNT=0' '多段IDへの解決で保留を除去'
  done
done
cp "$TMP/book-before-id-cases" "$BOOK"

echo '== 同じknowledge commitへ反映と保留削除を含める =='
REPO="$TMP/git-project"; mkdir "$REPO"
ff_git_fixture_init "$REPO" ace-pending-test ace-pending@example.invalid
git -C "$REPO" config core.hooksPath /dev/null
mkdir -p "$REPO/docs/08-knowledge"
cp "$BOOK" "$REPO/docs/08-knowledge/PLAYBOOK.md"
BOOK="$REPO/docs/08-knowledge/PLAYBOOK.md"; PENDING="${BOOK%/*}/PENDING_CANDIDATES.md"
defer >"$TMP/out"
git -C "$REPO" add .
git -C "$REPO" commit -qm seed
git -C "$REPO" branch -M develop
git init --bare -q "$TMP/remote.git"
git -C "$REPO" remote add origin "$TMP/remote.git"
git -C "$REPO" push -q -u origin develop
git -C "$REPO" remote set-head origin develop
seed_sha="$(git -C "$REPO" rev-parse HEAD)"
sed 's/| Helpful | 0 |/| Helpful | 1 |/' "$BOOK" >"$TMP/updated-book"
cp "$TMP/updated-book" "$BOOK"
bash "$CLI" resolve --playbook "$BOOK" --id PENDING-PR-900-1 --decision reused --result ACE-1-1 >"$TMP/out"
(
  CDPATH='' cd -P -- "$REPO" || exit 1
  bash "$PLUGIN/scripts/knowledge-commit.sh" add --source ace --id ACE-900 --summary pending-fixture -- docs/08-knowledge/PLAYBOOK.md docs/08-knowledge/PENDING_CANDIDATES.md || exit $?
  FF_DEV_TOOLKIT_SKIP=commit-identity bash "$PLUGIN/scripts/knowledge-commit.sh" commit --type knowledge || exit $?
) >"$TMP/commit-out" 2>"$TMP/commit-err" || { cat "$TMP/commit-out" "$TMP/commit-err"; bad 'knowledge commit'; }
if [ "$(git -C "$REPO" rev-parse HEAD)" != "$seed_sha" ] && [ -z "$(git -C "$REPO" status --porcelain)" ]; then ok '正式ACE変更と保留除去を実commitした'; else bad 'knowledge commitが未実行か差分が残っている'; fi
git -C "$REPO" show --pretty=format: --name-only HEAD >"$TMP/paths"
contains "$TMP/paths" 'docs/08-knowledge/PLAYBOOK.md' 'Helpful更新が同じcommitに入る'
contains "$TMP/paths" 'docs/08-knowledge/PENDING_CANDIDATES.md' '保留削除が同じcommitに入る'
# 保留だけの保存: 既存claimのある導入先で両経路を実行する。
mkdir -p "$REPO/.version-claims/docs/08-knowledge"
printf '# Version claim fixture\n\nTracks document/version/change using the bundled helper.\n' >"$REPO/.version-claims/README.md"
claim="$REPO/.version-claims/docs/08-knowledge/PLAYBOOK.md.claim"
(
  CDPATH='' cd -P -- "$REPO" || exit 1
  bash "$PLUGIN/scripts/update-version-claim.sh" --base origin/develop --document docs/08-knowledge/PLAYBOOK.md || exit $?
) >"$TMP/claim-seed-out" 2>"$TMP/claim-seed-err" || { cat "$TMP/claim-seed-out" "$TMP/claim-seed-err"; bad '既存claimのseed'; }
[ -s "$claim" ] || { bad 'claim seedが空'; exit 1; }
cp "$claim" "$TMP/original-claim"
git -C "$REPO" add .version-claims
git -C "$REPO" commit -qm claim-seed
# 常時--claimを渡す退行は、更新不要の既存claimを再生成/検証してここを赤にする。
defer >"$TMP/out"
(
  CDPATH='' cd -P -- "$REPO" || exit 1
  # 実際の両経路のadd行をBash 3.2 + nounsetで実行する。Bash ツールの対話シェルが zsh の回と同じ形で
  # zsh -f でも実行する（fence が bash 専用 lib を source していた頃は zsh で止まった。Issue `#2454`）
  for route in "$PLUGIN/skills/ace-curate/SKILL.md" "$PLUGIN/skills/ace-curate/references/curate.md"; do
    awk '
      /knowledge-commit add --ace-playbook / { print; done=1; exit }
      END { if (!done) exit 1 }
    ' "$route" >"$TMP/add-snippet.sh" || exit 1
    FF_DEV_TOOLKIT_ROOT="$PLUGIN" ACE_ID=ACE-pending-PR-900-1 ACE_SUMMARY='保留保存 PENDING-PR-900-1' commit_type=knowledge \
      /bin/bash -u "$TMP/add-snippet.sh" || exit $?
    if command -v zsh >/dev/null 2>&1; then
      FF_DEV_TOOLKIT_ROOT="$PLUGIN" ACE_ID=ACE-pending-PR-900-1 ACE_SUMMARY='保留保存 PENDING-PR-900-1' commit_type=knowledge \
        zsh -f "$TMP/add-snippet.sh" || exit $?
      : >"$TMP/zsh-add-ran"
    fi
  done
  FF_DEV_TOOLKIT_SKIP=commit-identity bash "$PLUGIN/scripts/knowledge-commit.sh" commit --type knowledge || exit $?
) >"$TMP/pending-only-out" 2>"$TMP/pending-only-err" || { cat "$TMP/pending-only-out" "$TMP/pending-only-err"; bad '保留だけのknowledge commit'; }
git -C "$REPO" show --pretty=format: --name-only HEAD >"$TMP/pending-only-paths"
printf 'docs/08-knowledge/PENDING_CANDIDATES.md\n' >"$TMP/expected-paths"
same "$TMP/expected-paths" "$TMP/pending-only-paths" '保留だけのcommitはPLAYBOOK/claimを変更しない'
same "$TMP/original-claim" "$claim" '既存claimのbytesを保全'
if grep -Fq 'CLAIM_UPDATED=' "$TMP/pending-only-out"; then bad '保留だけなのにclaimを再生成した'; else ok '保留だけの回はclaimを再生成しない'; fi
if [ -e "$TMP/zsh-add-ran" ]; then ok '両経路のadd行が zsh -f でも rc=0（lib の source を持たない）'; else echo '  - zsh が無いので zsh 経路の add を省略'; fi
# PLAYBOOK を変えた回: --ace-playbook が claim を再生成し、playbook/ の未追跡ファイルも記録する。
sed 's/| Helpful | 1 |/| Helpful | 2 |/' "$BOOK" >"$TMP/updated-book-2"
cp "$TMP/updated-book-2" "$BOOK"
mkdir -p "${BOOK%/*}/playbook"
printf '# 追加カテゴリ\n' >"${BOOK%/*}/playbook/added.md"
(
  CDPATH='' cd -P -- "$REPO" || exit 1
  ace_shell=/bin/bash; if command -v zsh >/dev/null 2>&1; then ace_shell=zsh; fi
  FF_DEV_TOOLKIT_ROOT="$PLUGIN" ACE_ID=ACE-1-1 ACE_SUMMARY='Helpful 更新' commit_type=knowledge \
    "$ace_shell" "$TMP/add-snippet.sh" || exit $?
  FF_DEV_TOOLKIT_SKIP=commit-identity bash "$PLUGIN/scripts/knowledge-commit.sh" commit --type knowledge || exit $?
) >"$TMP/playbook-change-out" 2>"$TMP/playbook-change-err" || { cat "$TMP/playbook-change-out" "$TMP/playbook-change-err"; bad 'PLAYBOOK変更のknowledge commit'; }
git -C "$REPO" show --pretty=format: --name-only HEAD | sort >"$TMP/playbook-change-paths"
printf '%s\n' .version-claims/docs/08-knowledge/PLAYBOOK.md.claim docs/08-knowledge/PLAYBOOK.md docs/08-knowledge/playbook/added.md | sort >"$TMP/expected-change-paths"
same "$TMP/expected-change-paths" "$TMP/playbook-change-paths" 'PLAYBOOK変更の回は PLAYBOOK・claim・playbook/ の未追跡を同じcommitへ含める'
contains "$TMP/playbook-change-out" 'CLAIM_UPDATED=.version-claims/docs/08-knowledge/PLAYBOOK.md.claim' 'PLAYBOOK変更の回は --ace-playbook が claim を再生成する'
# discard の後に add し直す復帰経路（Issue `#3154`）。最初の add が stage したカテゴリ本文（変更 A・新規 N）は
# discard 後も stage に残り、作業ツリーと索引が一致する。add し直しで A・N が未 stage の変更（B）・未追跡（C）と
# 同じく保留記録の P 行と commit に入ること。`ls-files -m` だけで列挙すると A と N が落ちる
CAT="${BOOK%/*}/playbook"; CAT_REL=docs/08-knowledge/playbook
PENDING_REC="$(git -C "$REPO" rev-parse --absolute-git-dir)/ff-knowledge-pending"
has_p_line() {
  if [ -s "$PENDING_REC" ] && awk -F '\t' -v p="$1" '$1 == "P" && $2 == p { f = 1 } END { exit !f }' "$PENDING_REC"; then ok "$2"
  else bad "$2"; cat "$PENDING_REC" 2>/dev/null || echo '  （保留記録なし）'; fi
}
printf '# 2 つ目のカテゴリ\n' >"$CAT/second.md"
git -C "$REPO" add -- "$CAT_REL/second.md"
git -C "$REPO" commit -qm category-seed
sed 's/| Helpful | 2 |/| Helpful | 3 |/' "$BOOK" >"$TMP/updated-book-3"
cp "$TMP/updated-book-3" "$BOOK"
printf -- '- stage 済みの追記\n' >>"$CAT/added.md"
printf '# 新規のカテゴリ\n' >"$CAT/born.md"
(
  CDPATH='' cd -P -- "$REPO" || exit 1
  ace_shell=/bin/bash; if command -v zsh >/dev/null 2>&1; then ace_shell=zsh; fi
  FF_DEV_TOOLKIT_ROOT="$PLUGIN" ACE_ID=ACE-1-1 ACE_SUMMARY='Helpful 更新' commit_type=knowledge \
    "$ace_shell" "$TMP/add-snippet.sh" || exit $?
  bash "$PLUGIN/scripts/knowledge-commit.sh" discard || exit $?
) >"$TMP/readd-first-out" 2>"$TMP/readd-first-err" || { cat "$TMP/readd-first-out" "$TMP/readd-first-err"; bad 'discard 前の add と discard'; }
for staged in added.md born.md; do
  if git -C "$REPO" diff --quiet -- "$CAT_REL/$staged" && ! git -C "$REPO" diff --cached --quiet -- "$CAT_REL/$staged"; then
    ok "fixture: discard 後の ${staged} は stage 済みで作業ツリーと索引が一致する"
  else bad "fixture: discard 後の ${staged} が「stage 済み・作業ツリーと一致」になっていない"; fi
done
printf -- '- 未 stage の追記\n' >>"$CAT/second.md"
printf '# 未追跡のカテゴリ\n' >"$CAT/fresh.md"
(
  CDPATH='' cd -P -- "$REPO" || exit 1
  ace_shell=/bin/bash; if command -v zsh >/dev/null 2>&1; then ace_shell=zsh; fi
  FF_DEV_TOOLKIT_ROOT="$PLUGIN" ACE_ID=ACE-1-1 ACE_SUMMARY='Helpful 更新' commit_type=knowledge \
    "$ace_shell" "$TMP/add-snippet.sh" || exit $?
) >"$TMP/readd-out" 2>"$TMP/readd-err" || { cat "$TMP/readd-out" "$TMP/readd-err"; bad 'discard 後の add し直し'; }
has_p_line "$CAT_REL/added.md" 'add し直しは stage 済みで作業ツリーと一致したカテゴリ本文の変更を保留記録の P 行へ入れる'
has_p_line "$CAT_REL/born.md" 'add し直しは stage 済みで作業ツリーと一致した新規カテゴリ本文を保留記録の P 行へ入れる'
has_p_line "$CAT_REL/second.md" 'add し直しは未 stage のカテゴリ本文を保留記録の P 行へ入れる'
has_p_line "$CAT_REL/fresh.md" 'add し直しは未追跡のカテゴリ本文を保留記録の P 行へ入れる'
(
  CDPATH='' cd -P -- "$REPO" || exit 1
  FF_DEV_TOOLKIT_SKIP=commit-identity bash "$PLUGIN/scripts/knowledge-commit.sh" commit --type knowledge || exit $?
) >"$TMP/readd-commit-out" 2>"$TMP/readd-commit-err" || { cat "$TMP/readd-commit-out" "$TMP/readd-commit-err"; bad 'add し直し後の knowledge commit'; }
git -C "$REPO" show --pretty=format: --name-only HEAD | sort >"$TMP/readd-paths"
printf '%s\n' .version-claims/docs/08-knowledge/PLAYBOOK.md.claim docs/08-knowledge/PLAYBOOK.md \
  "$CAT_REL/added.md" "$CAT_REL/born.md" "$CAT_REL/second.md" "$CAT_REL/fresh.md" | sort >"$TMP/expected-readd-paths"
same "$TMP/expected-readd-paths" "$TMP/readd-paths" 'add し直しの commit は stage 済み（変更・新規）・未 stage・未追跡のカテゴリ本文をすべて含める'
if [ -z "$(git -C "$REPO" status --porcelain)" ]; then ok 'add し直しの commit 後に stage 残りが無い'; else bad 'add し直しの commit 後に stage 残りがある'; git -C "$REPO" status --short; fi
# 作業ツリーに無いパス（stage 済みの削除・rename の元・stage 後に作業ツリーから消した新規）は、PLAYBOOK を変えた
# 回（claim の再生成と stage を伴う経路）でもその前に名指しして止まり、索引・保留記録・claim の中身を変えない
# （列挙から外すと、そのパスだけがコミットから黙って漏れる）
sed 's/| Helpful | 3 |/| Helpful | 4 |/' "$BOOK" >"$TMP/updated-book-4"
cp "$TMP/updated-book-4" "$BOOK"
CLAIM_FILE="$REPO/.version-claims/docs/08-knowledge/PLAYBOOK.md.claim"
expect_gone_stop() { # <ラベル> <消えたパス>
  local index_before rc=0
  index_before="$(git -C "$REPO" write-tree)"
  cp "$CLAIM_FILE" "$TMP/claim-before-gone"
  (
    CDPATH='' cd -P -- "$REPO" || exit 1
    FF_DEV_TOOLKIT_ROOT="$PLUGIN" bash "$PLUGIN/scripts/finish.sh" knowledge-commit add --ace-playbook docs/08-knowledge/PLAYBOOK.md \
      --source ace --id ACE-1-1 --summary 'Helpful 更新'
  ) >"$TMP/gone-out" 2>"$TMP/gone-err" || rc=$?
  # 名指しはパスごとに 1 回（索引にだけ在るパスは列挙の両側に出る）。戻し方は索引に残っているパス向けの
  # `restore --worktree` を含める（`restore --staged` だけを案内すると stage した内容が HEAD へ戻って消える）
  if [ "$rc" -eq 2 ] && grep -Fq -- '--ace-playbook は playbook/ の削除・rename を記録できません' "$TMP/gone-err" \
    && awk -v p="$2" '/判定不能/ { s = $0; while ((i = index(s, p)) > 0) { n++; s = substr(s, i + length(p)) } } END { exit !(n == 1) }' "$TMP/gone-err" \
    && grep -Fq -- 'git restore --worktree -- <path>' "$TMP/gone-err" \
    && [ ! -s "$PENDING_REC" ] && [ "$(git -C "$REPO" write-tree)" = "$index_before" ] \
    && cmp -s "$TMP/claim-before-gone" "$CLAIM_FILE"; then ok "$1"
  else bad "$1 (rc=${rc})"; cat "$TMP/gone-out" "$TMP/gone-err"; fi
}
git -C "$REPO" rm -q -- "$CAT_REL/fresh.md"
expect_gone_stop 'stage 済みの削除は claim の再生成・stage より前に名指しして rc=2 で止まる' "$CAT_REL/fresh.md"
git -C "$REPO" reset -q HEAD -- "$CAT_REL/fresh.md"
git -C "$REPO" checkout -q HEAD -- "$CAT_REL/fresh.md"
git -C "$REPO" mv -- "$CAT_REL/fresh.md" "$CAT_REL/renamed.md"
expect_gone_stop 'stage 済みの rename は元のパスを名指しして claim の再生成・stage より前に rc=2 で止まる' "$CAT_REL/fresh.md"
git -C "$REPO" mv -- "$CAT_REL/renamed.md" "$CAT_REL/fresh.md"
printf '# stage 後に作業ツリーから消す新規\n' >"$CAT/ghost.md"
git -C "$REPO" add -- "$CAT_REL/ghost.md"
rm -f -- "$CAT/ghost.md"
expect_gone_stop '索引にだけ在る新規（stage 後に作業ツリーから削除）は名指しして claim の再生成・stage より前に rc=2 で止まる' "$CAT_REL/ghost.md"
git -C "$REPO" rm -q --cached -- "$CAT_REL/ghost.md"
git -C "$REPO" checkout -q HEAD -- docs/08-knowledge/PLAYBOOK.md
if [ -z "$(git -C "$REPO" status --porcelain)" ]; then ok '削除・rename・索引だけのケースの後に fixture を戻した'; else bad '削除・rename・索引だけのケースの後に fixture が戻っていない'; git -C "$REPO" status --short; fi


echo '== 実件数ゲートと同じ容量で保留を分離する =='
BOOK="$TMP/live-count/PLAYBOOK.md"; mkdir -p "${BOOK%/*}"
printf '# ACE Playbook\n\n## エントリ一覧\n\n' >"$BOOK"
printf '### ACE-901-1: seed\n\n| Category | testing | Origin | fixture PR 901 |\n| Date | 2026-10-23 |\n| Helpful | 0 | Harmful | 0 |\n| Status | active |\n\nbody.\n\n---\n\n' >>"$BOOK"
GATE="$PLUGIN/docs-template/scripts/ace/check-category-size.ts"
bash "$PLUGIN/scripts/ace-run-ts.sh" "$GATE" "$BOOK" >"$TMP/initial-report" 2>"$TMP/count-err"
LIMIT="$(awk '/^ブロック上限: / { print $2 }' "$TMP/initial-report")"
[[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || { echo '✗ real gate limit missing'; exit 1; }
i=2
while [ "$i" -le "$LIMIT" ]; do
  printf '### ACE-901-%s: count fixture\n\n| Category | testing | Origin | fixture PR 901 |\n| Date | 2026-10-23 |\n| Helpful | 0 | Harmful | 0 |\n| Status | active |\n\nbody.\n\n---\n\n' "$i" >>"$BOOK"
  i=$((i + 1))
done
bash "$PLUGIN/scripts/ace-run-ts.sh" "$GATE" "$BOOK" >"$REPORT" 2>"$TMP/count-err"
expect_rc '実reportで上限到達候補を保存' 0 defer
contains "$TMP/out" 'PENDING_COUNT=1' '実上限で1候補'
bash "$PLUGIN/scripts/ace-run-ts.sh" "$GATE" "$BOOK" >"$TMP/count-after" 2>"$TMP/count-err"
same "$REPORT" "$TMP/count-after" '保留ファイルはlive件数へ入らない'

echo '== --playbook の絶対パス判定（Windows の Git Bash のドライブ文字の形。Issue `#2367`） =='
# Linux の bash は環境の OSTYPE を受け継ぐので、OSTYPE=msys の子プロセスで MSYS の分岐を通す。ドライブ文字の
# パスは cwd（$TMP/drive）の下に「C:」という名前のディレクトリと、名前に \ を含むディレクトリ・ファイルで
# 再現する。実ホストが MSYS / Cygwin だと同じ名前が実の C:\ を指すので、この節は飛ばす。
case "${OSTYPE:-}" in
  msys* | cygwin*) printf '  ○ skip: ドライブ文字の再現は POSIX のファイルシステムが要る（実ホストが %s）\n' "$OSTYPE" ;;
  *)
    DRV="$TMP/drive"
    mkdir -p -- "$DRV/C:/d" "$DRV/C:\\d"
    cp -- "$BOOK" "$DRV/C:/d/PLAYBOOK.md"
    cp -- "$BOOK" "$DRV/C:/PLAYBOOK.md"
    cp -- "$BOOK" "$DRV/C:\\d\\PLAYBOOK.md"
    msys_status() { (cd -- "$DRV" && OSTYPE="$1" bash "$CLI" status --playbook "$2"); }
    expect_rc 'MSYS ではドライブ文字の --playbook（C:/…）を受け付ける' 0 msys_status msys 'C:/d/PLAYBOOK.md'
    expect_rc 'MSYS ではドライブ直下の --playbook（C:/PLAYBOOK.md）の置き場を C:/ にする' 0 msys_status msys 'C:/PLAYBOOK.md'
    expect_rc 'MSYS では \ 区切りの --playbook（C:\…）も受け付け、置き場を最後の \ で切る' 0 msys_status msys 'C:\d\PLAYBOOK.md'
    expect_rc 'MSYS 以外では C:/… を相対パスとして拒否する' 1 msys_status linux-gnu 'C:/d/PLAYBOOK.md'
    contains "$TMP/err" '--playbookは絶対pathで指定してください' 'MSYS 以外の拒否は絶対パスの案内を出す'
    ;;
esac

echo '== run-subagent.sh の二重起動の抑止 =='
# 写しは docs-template と、このリポジトリの scripts/ace の 2 つ。公開側（同期スクリプトが無い）には前者だけがある
subagent_scripts=("$PLUGIN/docs-template/scripts/ace/run-subagent.sh")
[ ! -f "$PLUGIN/../../scripts/sync-dev-toolkit-to-public.sh" ] || subagent_scripts+=("$PLUGIN/../../scripts/ace/run-subagent.sh")
mkdir -p "$TMP/subagent"
ff_git_fixture_init "$TMP/subagent"
SUBAGENT_LOCK="$TMP/subagent/.ace-capture/instance.lock"
subagent() { (cd -- "$TMP/subagent" && PATH="$TMP/blind-mkdir:$PATH" ACE_GARDEN_WALL_PATHS=docs ACE_CLAUDE_CMD=true bash "$1"); }
for script in "${subagent_scripts[@]}"; do
  if [ ! -f "$script" ]; then bad "対象がありません: $script"; continue; fi
  mkdir -p "$SUBAGENT_LOCK"
  expect_rc 'mkdir が rc 0 を返しても、別のプロセスのロックがあれば起動しない' 0 subagent "$script"
  contains "$TMP/err" '別プロセスが実行中のためスキップします' '起動しなかった理由を出す'
  if [ -d "$SUBAGENT_LOCK" ]; then ok '別のプロセスのロックを消さない'; else bad '別のプロセスのロックを消した'; fi
  rm -rf "$TMP/subagent/.ace-capture"
  # 対照: ロックが無ければ取って先へ進む（ブランチ develop の無いリポジトリなので、worktree を作る段で止まる）
  subagent "$script" >"$TMP/out" 2>"$TMP/err" || true
  if ! grep -q '別プロセスが実行中' "$TMP/err" && [ -d "$TMP/subagent/.ace-capture/worktrees" ]; then
    ok '対照: ロックが無ければ先へ進む'
  else
    bad '対照: ロックが無いのに止まった'; cat "$TMP/err"
  fi
done

echo '== スキルの保存/再評価/同一commit導線 =='
contains "$PLUGIN/skills/ace-curate/SKILL.md" '新規PRの候補が0件でも保留を同じ新規性ゲートへ掛け直す' '候補0でもPhase 2が再評価する'
contains "$PLUGIN/skills/ace-curate/SKILL.md" '通常の追記を止めたまま[保留候補の保存]' '容量停止後に保存経路へ進む'
for route in "$PLUGIN/skills/ace-curate/SKILL.md" "$PLUGIN/skills/ace-curate/references/curate.md"; do
  contains "$route" 'knowledge-commit add --ace-playbook docs/08-knowledge/PLAYBOOK.md --source ace' '両commit経路が --ace-playbook で記録パスを helper に決めさせる'
done
contains "$PLUGIN/scripts/lib/finish-knowledge-commit-functions.sh" '[[ ! -f "$book_dir/PENDING_CANDIDATES.md" ]] || pathspecs+=("$repo_root/${book_prefix}PENDING_CANDIDATES.md")' '--ace-playbook が保留を同梱する'
contains "$PLUGIN/skills/ace-curate/references/pending.md" '正式ACEの変更・Helpful更新と候補の除去を同じknowledge commitへ含める' '再評価結果と保留除去のcommit境界'

printf 'ace-pending: passed=%s failed=%s\n' "$PASS" "$FAIL"
[ "$PASS" -gt 0 ] && [ "$FAIL" -eq 0 ]
