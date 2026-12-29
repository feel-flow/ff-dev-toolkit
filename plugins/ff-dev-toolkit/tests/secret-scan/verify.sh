#!/usr/bin/env bash
# scripts/secret-scan.sh（差分に混ざった秘密情報を push の前に止める検査。Issue `#3432`）を隔離 git fixture で叩く。
# gitleaks は、受け取った本文を実際に読んで規則に当て、報告を書く代役に差し替える（道具の不調も代役で起こす）。
# 本物の gitleaks での確認と、既存の配布物全体へ当てた結果は、この検査を入れた PR の本文に記録した。
#
#  S1  コミット済みの秘密: rc=1、パス:行・規則・コミットを出し、値を出さない。失効・再発行の先行と、キー一覧を案内する
#  S2  足した後に消した秘密も、コミットに残るので検出する
#  S3  秘密の無い差分: rc=0、所要時間を出す
#  S4  行内の印で許可した行: rc=0、許可した位置を出す（印は差分に残る）
#  S5  ステージ済み・未ステージ・未追跡の変更も見る / S6 --staged は索引だけを見る
#  S7  追加行が 0 件: 道具を起動して働くことを確かめたうえで rc=0（「0 行」と出す）
#  S8  道具が無い: rc=2、合格と書かず、入れ方を出す
#  S9  道具の不調（失敗・無検出のまま終了・空の報告・壊れた報告・報告を書いたあとの失敗・途中での打ち切り・行番号のずれ）: どれも rc=2
#  S10 対象を読めない（リポジトリの外・無い base・未解決の衝突・読めないファイル・git の途中失敗と欠けた出力・知らない引数）: rc=2
#  S11 検査される差分の中の設定ファイルと、設定の環境変数を道具へ渡さない
#  S12 利用者の diff 設定と、差分の書式に似た本文で、位置を取り違えない
#  S13 マージ: 衝突の解消で足した秘密は検出し、既定ブランチから取り込んだ行は対象にしない
#  S14 ファイル名に秘密の形が入っていれば（空のファイル・リンクでも）、パスを出さない / バイナリと UTF-16 の中も検査する /
#      暗号化された鍵ファイルと Git LFS の本体は「検査していないもの」に出す
#  S18 ロックファイルではハッシュの部分だけを外して検査し、行を一覧に出す。同じ行の鍵と、ほかのファイルでは外さない
#  S19 --commits はコミットだけを見る
#  S16 拡張子が条件の規則も働き、その検査の不調（起動しない・一部だけ）を合格にしない
#  S17 コミットメッセージ・最初のコミット・3 本以上をまとめるマージを読み落とさない
#  S15 既定ブランチが分からなければ origin に無いコミットを、origin も無ければどのリモートにも無いコミットを見る / --base で比べる相手を変えられる
#
# run-all-required: yes — 秘密情報の検査は、検査自体が消えたり丸ごと skip したりしても気づけないため
# run-all-depends: tests/lib/git-fixture.sh scripts/secret-scan.sh docs-template/05-operations/deployment/key-inventory.md
# 空振り検出: 道具の不在・リポジトリの外・読めないファイル・無い base・git の途中失敗・欠けたコミット・無検出のまま終わる道具は、どれも rc=2（S8〜S10）。追加行が 0 件の回は、おとりが検出されたときだけ rc=0（S7）。
# 空振り検出: 終了コードを見ない・末尾のおとりを確かめない・コミットの数を照合しない・未コミットの変更を渡さない・検出しても 0 で終わる など 45 通りの変異は、すべて赤（無変異 57 件 pass、2026-12-28 Ubuntu / WSL2 実測）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
SCAN="$PLUGIN_ROOT/scripts/secret-scan.sh"
[ -s "$SCAN" ] || { echo "✗ 検査対象が見つかりません: $SCAN" >&2; exit 1; }
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"
unset CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT FF_DEV_TOOLKIT_ROOT FF_DEV_TOOLKIT_SKILL_FILE
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

TMP="$(mktemp -d "${TMPDIR:-/tmp}/secret-scan-test.XXXXXX")"
TMP="$(cd "$TMP" && pwd -P)"
trap 'chmod -R u+rwX "$TMP" 2>/dev/null || true; rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

# 秘密の形の値は、このファイルに書かず実行時に組み立てる（公開先の push 保護と、自分自身への検査に掛けないため）。
SECRET="gh""p_$(printf 'Z%sq' 1 2 3 4 5 6 7 8 9 0 1 2)"
OTHER="gh""p_$(printf 'y%sK' 0 9 8 7 6 5 4 3 2 1 0 9)"

mkdir "$TMP/bin"
cat > "$TMP/bin/gitleaks" <<'STUB'
#!/usr/bin/env perl
use strict; use warnings;
my (%option, $target); my $command = shift @ARGV // '';
while (@ARGV) { my $name = shift @ARGV; if ($name !~ /^--/) { $target = $name; next; } $option{$name} = ($name eq '--redact' || $name eq '--no-banner') ? 1 : shift @ARGV; }
my $mode = $ENV{STUB_MODE} // 'normal';
open(my $log, '>>', $ENV{STUB_LOG}) or die; opendir(my $dir, '.') or die;
print {$log} join(' ', 'call', $command, 'files=' . scalar(grep { !/^\.\.?$/ } readdir $dir),
  'config=' . (($ENV{GITLEAKS_CONFIG} // '') . ($ENV{GITLEAKS_CONFIG_TOML} // '')), 'redact=' . ($option{'--redact'} // 0)), "\n"; close($log);
exit 1 if $mode eq 'fail' || $command !~ /^(?:stdin|dir)$/ || !$option{'--redact'};
if ($command eq 'dir') {
  exit 0 if $mode eq 'dir-silent';
  my @found;
  for my $file (glob("$target/*/*")) {
    next if $mode eq 'dir-skipped' && $file =~ m{/2/};
    open(my $in, '<', $file) or die; my $n = 0;
    while (my $line = <$in>) {
      $n++; next if index($line, 'gitleaks:allow') >= 0;
      push @found, qq({"RuleID":"github-pat","StartLine":$n,"File":"$file"}) while $line =~ /ghp_[A-Za-z0-9]{36}/g;
      push @found, qq({"RuleID":"kubernetes-secret-yaml","StartLine":$n,"File":"$file"}) if $line =~ /^kind: Secret/ && $file =~ /\.ya?ml$/;
      push @found, qq({"RuleID":"nuget-config-password","StartLine":$n,"File":"$file"}) if $line =~ /ClearTextPassword/ && $file =~ /nuget\.config$/;
    }
  }
  open(my $report, '>', $option{'--report-path'}) or die; print {$report} '[' . join(',', @found) . ']'; close($report);
  exit(@found ? $option{'--exit-code'} : 0);
}
exit 0 if $mode eq 'silent';
my @lines = <STDIN>; my @rows; my $number = 0;
@lines = @lines[0 .. 1] if $mode eq 'truncated';
for my $line (@lines) {
  $number++; $number++ if $mode eq 'shifted' && $number == 2;
  next if index($line, 'gitleaks:allow') >= 0;
  # 本物は伏せ字にするが、代役は生の値を報告に入れて、呼び出し側が値を出さないことを確かめる。
  push @rows, qq({"RuleID":"github-pat","StartLine":$number,"Match":"$1","Secret":"$1"}) while $line =~ /(ghp_[A-Za-z0-9]{36})/g;
  push @rows, qq({"RuleID":"generic-api-key","StartLine":$number}) if $line =~ /auth.* h1:|token=/;
}
@rows = () if $mode eq 'empty';
open(my $report, '>', $option{'--report-path'}) or die;
print {$report} $mode eq 'broken' ? '[{"RuleID":' : '[' . join(',', @rows) . ']'; close($report);
exit 1 if $mode eq 'partial';
exit(@rows || $mode eq 'empty' ? $option{'--exit-code'} : 0);
STUB
chmod +x "$TMP/bin/gitleaks"
export STUB_LOG="$TMP/stub.log"

# <名前> — origin（既定ブランチ main）と、そこから分かれた作業ブランチを持つ fixture を作る
new_repo() {
  local dir="$TMP/$1"
  ff_git_fixture_init "$dir"
  git -C "$dir" symbolic-ref HEAD refs/heads/main
  printf 'base\n' > "$dir/base.txt"
  git -C "$dir" add base.txt
  git -C "$dir" commit -q -m base
  git -C "$dir" update-ref refs/remotes/origin/main HEAD
  git -C "$dir" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  git -C "$dir" checkout -q -b feature/x
  REPO="$dir"
}
commit_all() { git -C "$REPO" add -A && git -C "$REPO" commit -q -m "${1:-change}"; }
# scan [引数...] — OUT（標準出力と標準エラー）と RC を残す
scan() {
  RC=0
  : > "$STUB_LOG"
  OUT="$(cd "$REPO" && PATH="$TMP/bin:$PATH" bash "$SCAN" "$@" 2>&1)" || RC=$?
}
# expect <説明> <rc> [含む文字列...]。値の非表示は、すべての回で確かめる。
expect() {
  local label="$1" rc="$2" needle
  shift 2
  if [ "$RC" -ne "$rc" ]; then bad "${label}: rc=${RC}（期待 ${rc}）"; printf '%s\n' "$OUT" | sed 's/^/      /' >&2; return 0; fi
  for needle in "$@"; do
    if [[ "$OUT" != *"$needle"* ]]; then bad "${label}: 出力に「${needle}」がありません"; printf '%s\n' "$OUT" | sed 's/^/      /' >&2; return 0; fi
  done
  if [[ "$OUT" == *"$SECRET"* || "$OUT" == *"$OTHER"* ]]; then bad "${label}: 秘密の値が出力に出ています"; return 0; fi
  if [ "$rc" -ne 0 ] && [[ "$OUT" == *'見つかりませんでした'* ]]; then bad "${label}: 不合格なのに合格の文が出ています"; return 0; fi
  ok "$label"
}
refute() { # <説明> <含まない文字列>
  if [[ "$OUT" == *"$2"* ]]; then bad "$1: 出力に「$2」が出ています"; else ok "$1"; fi
}

echo '== 検出と合格 =='
new_repo detect
printf 'one\ntwo\ntoken = "%s"\n' "$SECRET" > "$REPO/app.ts"
commit_all
head="$(git -C "$REPO" rev-parse HEAD)"
scan
expect 'S1 コミット済みの秘密を、位置・規則・コミットつきで止める' 1 "app.ts:3  規則: github-pat（コミット ${head:0:10}）" '1 件あります' 'origin/main に無いコミット 1 件'
expect 'S1 失効と再発行を先に行うことと、キー一覧への記録を案内する' 1 '先に失効させて再発行する' 'キー一覧' 'key-inventory.md'
printf 'one\ntwo\ntoken = env.TOKEN\n' > "$REPO/app.ts"
commit_all remove
scan
expect 'S2 後のコミットで消した秘密も検出する' 1 "app.ts:3  規則: github-pat（コミット ${head:0:10}）" 'コミット 2 件'

new_repo clean
printf 'one\ntwo\n' > "$REPO/app.ts"
commit_all
scan
expect 'S3 秘密の無い差分は合格し、所要時間を出す' 0 '追加 2 行 / 1 ファイル、所要時間 ' '見つかりませんでした'
if [[ "$OUT" =~ 所要時間\ [0-9]+\.[0-9]+\ 秒 ]]; then ok 'S3 所要時間は秒の数値'; else bad 'S3 所要時間が数値ではありません'; fi
printf 'token = "%s" # gitleaks:allow テスト用のダミー値\n' "$SECRET" > "$REPO/fixture.ts"
commit_all
scan
expect 'S4 行内の印で許可した行は合格し、位置が出る' 0 '許可した行: 1 件' 'fixture.ts:1'

echo '== 未コミットの変更 =='
new_repo worktree
printf '%s\n' "$SECRET" > "$REPO/staged.txt"
git -C "$REPO" add staged.txt
printf 'base\n%s\n' "$SECRET" > "$REPO/base.txt"
printf 'x\n%s\n' "$SECRET" > "$REPO/日本語 名.txt"
scan
expect 'S5 ステージ済み・未ステージ・未追跡の秘密を検出する' 1 'staged.txt:1  規則: github-pat（ステージ済み）' 'base.txt:2  規則: github-pat（未ステージ）' '日本語 名.txt:2  規則: github-pat（未追跡）' '3 件あります'
printf 'clean\n' > "$REPO/staged.txt"
scan --staged
expect 'S6 --staged は索引の内容で判定する' 1 'staged.txt:1' '1 件あります'
git -C "$REPO" add staged.txt
scan --staged
expect 'S6 --staged は索引に無い変更を見ない' 0 '追加 1 行 / 1 ファイル'

new_repo empty
scan
expect 'S7 追加行が無い回は 0 行と出して合格する' 0 'コミット 0 件' '追加 0 行 / 0 ファイル'
if [ "$(grep -c '^call stdin' "$STUB_LOG")" -eq 1 ]; then ok 'S7 追加行が無い回も道具を起動して確かめる'; else bad 'S7 道具を起動せずに合格しています'; fi
unborn="$TMP/unborn"
ff_git_fixture_init "$unborn"
REPO="$unborn"
printf '%s\n' "$SECRET" > "$REPO/first.txt"
scan
expect 'S7 コミットが 1 つも無いリポジトリでも、未追跡のファイルを見る' 1 'first.txt:1'

echo '== 実行できない回は合格にしない =='
REPO="$TMP/clean"
bare_path=''
while IFS= read -r entry; do
  [ -n "$entry" ] && [ ! -e "$entry/gitleaks" ] && [ ! -e "$entry/gitleaks.exe" ] || continue
  bare_path="${bare_path:+${bare_path}:}$entry"
done < <(printf '%s\n' "$PATH" | tr ':' '\n')
if ! PATH="$bare_path" command -v git >/dev/null || ! PATH="$bare_path" command -v perl >/dev/null; then
  # gitleaks が git と同じフォルダにある環境。必要な道具だけを並べたフォルダへ置き換える。
  mkdir "$TMP/tools"
  for tool in bash git perl mktemp rm mkdir tail head cat sed grep dirname basename readlink tr env; do
    ln -s "$(command -v "$tool")" "$TMP/tools/$tool"
  done
  bare_path="$TMP/tools"
fi
RC=0
OUT="$(cd "$REPO" && PATH="$bare_path" bash "$SCAN" 2>&1)" || RC=$?
expect 'S8 道具が無ければ合格にせず、入れ方を出す' 2 '合格ではありません' 'gitleaks が見つかりません' 'brew install gitleaks' 'winget install'
for mode in fail silent empty broken partial truncated shifted; do
  export STUB_MODE="$mode"
  scan
  expect "S9 道具の不調（${mode}）を合格にせず、入れ方を出す" 2 '合格ではありません' 'brew install gitleaks'
done
unset STUB_MODE

mkdir "$TMP/outside"
REPO="$TMP/outside"
RC=0
OUT="$(cd "$REPO" && GIT_CEILING_DIRECTORIES="$TMP" PATH="$TMP/bin:$PATH" bash "$SCAN" 2>&1)" || RC=$?
expect 'S10 リポジトリの外' 2 'Git リポジトリの中で実行してください'
REPO="$TMP/clean"
scan --base refs/heads/none
expect 'S10 比べる相手が無い' 2 '比べる相手を読めません'
scan --base
expect 'S10 --base の値が無い' 2 'ref が必要'
scan --unknown
expect 'S10 知らない引数' 2 '知らない引数'
mkdir "$TMP/badgit"
cat > "$TMP/badgit/git" <<STUB
#!/usr/bin/env bash
case " \$* " in *" log "*" -p "*)
  [ "\${STUB_GIT:-}" = dropped ] && exit 0
  printf 'commit %040d\n' 0; echo 'fatal: broken object' >&2; exit 128 ;;
esac
exec "$(command -v git)" "\$@"
STUB
chmod +x "$TMP/badgit/git"
RC=0
OUT="$(cd "$REPO" && PATH="$TMP/badgit:$TMP/bin:$PATH" bash "$SCAN" 2>&1)" || RC=$?
expect 'S10 git が途中で失敗した' 2 'コミットの差分を取り出せません' 'broken object'
RC=0
OUT="$(cd "$REPO" && STUB_GIT=dropped PATH="$TMP/badgit:$TMP/bin:$PATH" bash "$SCAN" 2>&1)" || RC=$?
expect 'S10 git が成功と答えたのに、コミットが欠けている' 2 'コミットの数が合いません'
new_repo unreadable
printf 'x\n' > "$REPO/locked.txt"
chmod 000 "$REPO/locked.txt"
if [ -r "$REPO/locked.txt" ]; then
  echo '  ℹ️ S10 読めないファイル: この環境では権限を外しても読めるので、測れません'
else
  scan
  expect 'S10 読めない未追跡ファイル' 2 '未追跡のファイルを読めません（名前は表示しません'
  mv "$REPO/locked.txt" "$REPO/${SECRET}.txt"
  scan
  expect 'S10 読めない未追跡ファイルの名前が秘密の形でも、値を出さない' 2 '未追跡のファイルを読めません（名前は表示しません'
fi
new_repo conflict
printf 'ours\n' > "$REPO/base.txt"
commit_all ours
git -C "$REPO" checkout -q -b other main
printf 'theirs\n' > "$REPO/base.txt"
commit_all theirs
git -C "$REPO" checkout -q feature/x
git -C "$REPO" merge -q other >/dev/null 2>&1 || true
scan
expect 'S10 衝突が未解決' 2 '衝突が解決されていない'
scan --staged
expect 'S10 衝突が未解決（--staged）' 2 '衝突が解決されていない'

echo '== 渡し方と読み方 =='
new_repo config
printf '[allowlist]\npaths = [".*"]\n' > "$REPO/.gitleaks.toml"
printf 'app.ts:github-pat:1\n' > "$REPO/.gitleaksignore"
printf '%s\n' "$SECRET" > "$REPO/app.ts"
commit_all
export GITLEAKS_CONFIG="$REPO/.gitleaks.toml" GITLEAKS_CONFIG_TOML='[allowlist]'
scan
unset GITLEAKS_CONFIG GITLEAKS_CONFIG_TOML
expect 'S11 差分の中の設定ファイルがあっても検出する' 1 'app.ts:1'
if grep -Fxq 'call stdin files=0 config= redact=1' "$STUB_LOG"; then ok 'S11 道具は空のフォルダで動き、設定の環境変数を受け取らず、伏せ字を求められる'; else bad "S11 道具の起動条件が違います: $(cat "$STUB_LOG")"; fi

new_repo format
for setting in diff.noprefix=true diff.mnemonicPrefix=true color.ui=always diff.external=false diff.renames=copies \
  diff.interHunkContext=9 log.showSignature=true log.diffMerges=combined; do
  git -C "$REPO" config "${setting%%=*}" "${setting#*=}"
done
{
  printf '%s\n' '++ b/evil.ts' '@@ -1 +1 @@' 'commit 0123456789012345678901234567890123456789' 'diff --git a/x b/x' ''
  printf '%s' "$SECRET"
} > "$REPO/正しい 名前.ts"
mkdir "$REPO/b"
printf '1\n2\n3\n4\n' > "$REPO/b/hunks.txt"
commit_all
printf '1\n2a\n3\n4\n%s\n' "$SECRET" > "$REPO/b/hunks.txt"
commit_all
scan
expect 'S12 書式に似た本文と利用者の diff 設定で、位置を取り違えない' 1 '正しい 名前.ts:6' '- b/hunks.txt:5' '2 件あります'

new_repo merge
printf 'ours\n' > "$REPO/base.txt"
commit_all ours
git -C "$REPO" checkout -q main
printf 'theirs\n' > "$REPO/base.txt"
printf '%s\n' "$OTHER" > "$REPO/upstream.txt"
commit_all upstream
git -C "$REPO" update-ref refs/remotes/origin/main HEAD
git -C "$REPO" checkout -q feature/x
git -C "$REPO" merge -q main >/dev/null 2>&1 || true
printf 'ours\n%s\n' "$SECRET" > "$REPO/base.txt"
commit_all merge
scan
expect 'S13 衝突の解消で足した秘密を検出する' 1 'base.txt:2'
if git -C "$REPO" log -1 --diff-merges=remerge --format= >/dev/null 2>&1; then
  refute 'S13 既定ブランチから取り込んだ行を対象にしない' 'upstream.txt'
else
  echo '  ℹ️ S13 この git は remerge に対応していないので、取り込んだ側の行も検査します'
fi

new_repo names
printf 'x\n' > "$REPO/${SECRET}.txt"
scan
expect 'S14 ファイル名に入った秘密の形を検出し、パスを出さない' 1 'パスを表示しません' '（ファイル名）' '1 件あります'
rm "$REPO/${SECRET}.txt"
: > "$REPO/${SECRET}.txt"
scan
expect 'S14 空のファイルの名前も検査する（未追跡）' 1 'パスを表示しません' '1 件あります'
git -C "$REPO" add -A
scan --staged
expect 'S14 空のファイルの名前も検査する（ステージ済み）' 1 'パスを表示しません' '1 件あります'
git -C "$REPO" rm -q --cached "${SECRET}.txt"
rm "$REPO/${SECRET}.txt"
if ln -s base.txt "$REPO/${SECRET}.link" 2>/dev/null && [ -L "$REPO/${SECRET}.link" ]; then
  scan
  expect 'S14 検査しないリンクの名前も検査する' 1 'パスを表示しません' '1 件あります'
else
  echo '  ℹ️ S14 リンクの名前: この環境ではリンクを作れないので、測れません'
fi
rm -f "$REPO/${SECRET}.link"
newline=$'x\n'
if : 2>/dev/null > "$REPO/${newline}$SECRET.txt" && [ "$(git -C "$REPO" ls-files --others -z | tr -cd '\n' | wc -c)" -eq 1 ]; then
  scan
  expect 'S14 名前に改行があっても、出どころを取り違えず、値を出さない' 1 'パスを表示しません' '1 件あります'
  rm -f "$REPO/${newline}$SECRET.txt"
  : > "$REPO/${newline}canary"$'\t'"$SECRET"
  scan
  expect 'S14 名前の中の改行とタブで、おとりに見せかけても検出する' 1 'パスを表示しません' '1 件あります'
  rm "$REPO/${newline}canary"$'\t'"$SECRET"
else
  echo '  ℹ️ S14 名前の中の改行: この環境では作れないので、測れません'
  rm -f "$REPO/${newline}$SECRET.txt"
fi
printf 'a\0b\n%s\n' "$SECRET" > "$REPO/image.bin"
printf 'one\ntoken = %s\n' "$SECRET" | perl -pe 's/(.)/$1\0/gs' > "$REPO/utf16.txt"
scan
expect 'S14 バイナリと UTF-16 の中の秘密を検出する' 1 'image.bin:2' 'utf16.txt:2' '2 件あります'
rm "$REPO/image.bin" "$REPO/utf16.txt"
printf 'x\n' > "$REPO/client.p12"
scan
expect 'S14 暗号化された鍵ファイルは、検査していないものとして名前を出す' 0 '検査していないもの: 1 件' 'client.p12（暗号化された鍵ファイルの形）'
rm "$REPO/client.p12"
printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%064d\nsize 12\n' 1 > "$REPO/dump.json"
commit_all
scan
expect 'S14 Git LFS の本体は、検査していないものとして名前を出す' 0 '検査していないもの: 1 件' 'dump.json（Git LFS の本体）'

echo '== ロックファイル =='
new_repo locks
mkdir "$REPO/sub"
digest="$(printf '%043d' 7)"
printf 'example.com/auth v1.0.0 h1:%s=\n' "$digest" > "$REPO/sub/go.sum"
commit_all
scan
expect 'S18 ロックファイルのハッシュは外して検査し、行を一覧に出す' 0 'ロックファイルの行: 1 件' 'sub/go.sum:1'
printf 'auth %s h1:%s=\n' "$SECRET" "$digest" >> "$REPO/sub/go.sum"
printf 'example.com/x?token=abc h1:%s=\n' "$digest" >> "$REPO/sub/go.sum"
printf 'auth h1:%s=\n' "$digest" > "$REPO/notgo.sum"
printf 'auth key h1:short\n' > "$REPO/yarn.lock"
commit_all
scan
expect 'S18 ハッシュと同じ行の鍵と、ハッシュの形でない行は止め、ほかのファイルのハッシュは外さない' 1 'sub/go.sum:2  規則: github-pat' 'sub/go.sum:3  規則: generic-api-key' 'notgo.sum:1  規則: generic-api-key' 'yarn.lock:1  規則: generic-api-key' '4 件あります'

echo '== コミットだけ =='
new_repo commits
printf 'x\n' > "$REPO/a.txt"
commit_all
printf '%s\n' "$SECRET" > "$REPO/draft.txt"
scan --commits
expect 'S19 --commits は未コミットの変更を見ない' 0 'origin/main に無いコミット 1 件。追加 1 行 / 1 ファイル'
commit_all
scan --commits --base HEAD~1
expect 'S19 --commits はコミットの秘密を検出する' 1 'draft.txt:1' '1 件あります'

echo '== 拡張子が条件の規則 =='
new_repo paths
printf 'a\nb\n' > "$REPO/first.yaml"
printf 'a\nkind: Secret\n' > "$REPO/deploy.YML"
printf 'kind: Secret\n' > "$REPO/notes.md"
printf 'ClearTextPassword\n' > "$REPO/NuGet.Config"
commit_all
scan
expect 'S16 拡張子が条件の規則も働き、元の位置で報告する' 1 'deploy.YML:2  規則: kubernetes-secret-yaml' 'NuGet.Config:1  規則: nuget-config-password' '2 件あります'
for mode in dir-silent dir-skipped; do
  export STUB_MODE="$mode"
  scan
  expect "S16 拡張子つきの検査の不調（${mode}）を合格にしない" 2 '合格ではありません'
done
unset STUB_MODE

echo '== コミットの読み落とし =='
new_repo message
printf 'x\n' > "$REPO/a.txt"
git -C "$REPO" add a.txt
git -C "$REPO" commit -q -m 'subject' -m "diff --git a/x b/x
token $SECRET"
scan
expect 'S17 コミットメッセージの秘密を検出する' 1 'コミットメッセージ:4' '1 件あります'

rooted="$TMP/rooted"
ff_git_fixture_init "$rooted"
REPO="$rooted"
printf '%s\n' "$SECRET" > "$REPO/first.txt"
commit_all
git -C "$REPO" config log.showRoot false
scan
expect 'S17 log.showRoot=false でも、最初のコミットを検査する' 1 'first.txt:1'

new_repo octopus
for side in one two; do
  git -C "$REPO" checkout -q -b "$side" main
  printf '%s\n' "$side" > "$REPO/$side.txt"
  commit_all "$side"
done
git -C "$REPO" checkout -q feature/x
printf 'x\n' > "$REPO/x.txt"
commit_all
git -C "$REPO" merge -q --no-commit one two >/dev/null 2>&1
printf '%s\n' "$SECRET" > "$REPO/evil.txt"
git -C "$REPO" add -A
git -C "$REPO" commit -q -m octopus
if [ "$(git -C "$REPO" rev-list --count --min-parents=3 HEAD)" -eq 1 ]; then
  scan
  expect 'S17 3 本以上をまとめるマージで足した秘密を検出する' 1 'evil.txt:1'
else
  bad 'S17 3 本以上をまとめるマージを作れませんでした'
fi

new_repo remote
printf '%s\n' "$SECRET" > "$REPO/first.txt"
commit_all
printf 'y\n' > "$REPO/second.txt"
commit_all
scan --base HEAD~1
expect 'S15 --base より前のコミットは対象にしない' 0 'HEAD~1 に無いコミット 1 件'
git -C "$REPO" symbolic-ref --delete refs/remotes/origin/HEAD
scan
git -C "$REPO" update-ref refs/remotes/fork/x HEAD
scan
expect 'S15 既定ブランチが分からなければ、ほかのリモートにあっても origin に無いコミットを見る' 1 'origin に無いコミット 2 件' 'first.txt:1'
git -C "$REPO" update-ref -d refs/remotes/fork/x
git -C "$REPO" update-ref -d refs/remotes/origin/main
scan
expect 'S15 origin も無ければ、どのリモートにも無いコミットを見る' 1 'どのリモートにも無いコミット 3 件' 'first.txt:1'

echo ""
if [ "$FAIL" -gt 0 ]; then
  echo "✗ secret-scan verify: $FAIL 件失敗（$PASS 件 pass）" >&2
  exit 1
fi
echo "✓ secret-scan verify: 全 $PASS 件 pass"
