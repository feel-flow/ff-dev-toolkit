#!/usr/bin/env bash
# ff-dev-toolkit-script-root-guard:start
# plugin root 固定ガード（script 側）。同じ停止を skill 本文の契約節も述べているが、
# ホストが実行部だけを解決済み絶対 path として注入し契約節が本文から落ちた経路では、
# 散文のガードはちょうどそのとき手元に無い（防御が守ろうとしている失敗と、防御が
# 失われる条件が同じ）。実行部と同じファイルへ置くことで、契約を読んでいない consumer
# でも止まる。**候補は探しに行かない** — cache / marketplace / 旧インストール領域の
# 走査も version 名の並べ替えによる選び直しもしない。それが本ガードの防ごうとしている
# 失敗そのもので、探索を足すと防御が防御対象を踏む。渡された handoff を canonical 化
# して自分の実体位置と比べるだけにする。handoff が 1 つも無い直接起動（端末・テスト・
# CI の pin 実行）は止めない — 比較対象が無い状態を不一致とみなすと、正規の直接起動が
# 全部止まる。
#
# 到達性は呼び出し側とセットで成り立つ。host は plugin root を Bash tool の環境へ
# export せず、実行部テキストへ解決済みの値を差し込むだけなので、handoff を運ぶのが
# skill 本文の resolver だけだと「本文が落ちた」ちょうどそのときに handoff も消え、
# ガードは比較対象なしで素通しになる。そこで固定 root 経由の実行部は
# `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/<名>"`
# の形にして handoff を**同じ 1 行へ**載せる。実行するスクリプトの path だけを別領域へ
# 書き換える事故は、この 1 行の中の不一致として検出できる。
#
# 判定不能は素通しではなく停止に倒す（fail-closed）。更新中の部分的な消失では、
# 判定材料（別 plugin かどうかを言う manifest）そのものが壊れた領域の内側にある。
#
# 外部コマンドを使わない。PATH が壊れた環境はこのガードが最後の砦になる場面そのもので、
# dirname / grep / sed に依存すると「自分の位置を判定できないまま素通し」になる。
# その代わり builtin 側の環境依存を自分で閉じる: path の canonical 化はすべて
# `CDPATH= cd -P --` で行う。`cd` は CDPATH が効くと**別のdirectoryへ移動したうえで
# 移動先を stdout へ出す**ので、export された CDPATH に同名の subdirectory があると
# 相対起動（`bash scripts/<名>`）で自分の位置を取り違え、コマンド置換も 2 行になる。
# 「止めない」と明文で約束している端末・テスト・CI の直接起動が、正規の handoff 付き
# でも止まっていた。各 script の複製は byte 一致で、tests/plugin-root-contract が固定する。
ff_script_root_guard_manifest_field() { # <plugin.json> <キー> → 値をstdoutへ / 読めなければ非0
  # JSON を「文字列の外 / 中」に分けて走査し、**root object 直下（ネスト深さ 1）のキー**
  # だけを返す。行単位に最初の `"<キー>"` を拾う形だと、`author` のような入れ子 object が
  # top-level の `name` より前にある manifest で `author.name` を掴み、別 plugin と誤読して
  # 照合ごと飛ばす（= fail-open）。同じ判定を docs-template の resolver fence の awk も
  # 「`{` 直後の name marker」として要求しており、厳しさを揃える。fence と違って version も
  # 読むので「最初のキー」ではなく「深さ 1 のキー」に寄せる。
  local file="$1" key="$2" line="" rest="" seg="" tmp="" acc=""
  local depth=0 instr=0 expect=0 last="" bs=0
  # symlink・非通常ファイル・読めないものは「確認できない」に倒す（除外の根拠にしない）。
  [ -f "$file" ] && [ ! -L "$file" ] && [ -r "$file" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    rest="$line"
    while [ -n "$rest" ]; do
      if [ "$instr" -eq 1 ]; then
        case "$rest" in
          *'"'*) seg="${rest%%'"'*}"; rest="${rest#*'"'}" ;;
          *) acc="${acc}${rest}"; rest=""; continue ;;
        esac
        # 直前が奇数個の backslash なら、その `"` は escape されていて文字列は続く。
        tmp="$seg"; bs=0
        while [ "${tmp%\\}" != "$tmp" ]; do bs=$((bs + 1)); tmp="${tmp%\\}"; done
        acc="${acc}${seg}"
        if [ $((bs % 2)) -eq 1 ]; then acc="${acc}\""; continue; fi
        instr=0
        if [ "$expect" -eq 1 ]; then printf '%s' "$acc"; return 0; fi
        last="$acc"; acc=""
        continue
      fi
      case "$rest" in
        *'"'*) seg="${rest%%'"'*}"; rest="${rest#*'"'}"; instr=1; acc="" ;;
        *) seg="$rest"; rest="" ;;
      esac
      # 深さは文字列の外に出た構造文字だけで数える（値の中の括弧に釣られない）。
      tmp="$seg"
      while [ "${tmp#*'{'}" != "$tmp" ]; do depth=$((depth + 1)); tmp="${tmp#*'{'}"; done
      tmp="$seg"
      while [ "${tmp#*'['}" != "$tmp" ]; do depth=$((depth + 1)); tmp="${tmp#*'['}"; done
      tmp="$seg"
      while [ "${tmp#*'}'}" != "$tmp" ]; do depth=$((depth - 1)); tmp="${tmp#*'}'}"; done
      tmp="$seg"
      while [ "${tmp#*']'}" != "$tmp" ]; do depth=$((depth - 1)); tmp="${tmp#*']'}"; done
      case "$seg" in
        *:*) if [ "$depth" -eq 1 ] && [ -n "$last" ] && [ "$last" = "$key" ]; then expect=1; fi ;;
      esac
      # 値が object / array なら、次に閉じる文字列はその中身であって値ではない。
      case "$seg" in
        *'{'*|*'['*|*,*) expect=0 ;;
      esac
      last=""
    done
  done < "$file"
  return 1
}
ff_assert_script_plugin_root() {
  local self="${1:-}" dir="" root="" var="" value="" canonical="" used="" skipped="" other="" version="" quiet=0
  [ -n "$self" ] || { echo "❌ 起動したスクリプトの実体位置を取得できません" >&2; return 1; }
  case "$self" in */*) dir="${self%/*}" ;; *) dir="." ;; esac
  dir="$(CDPATH= cd -P -- "$dir" 2>/dev/null && pwd -P)" || dir=""
  [ -n "$dir" ] || { echo "❌ 起動したスクリプトのdirectoryを解決できません: ${self}" >&2; return 1; }
  root="$(CDPATH= cd -P -- "${dir}/.." 2>/dev/null && pwd -P)" || root=""
  [ -n "$root" ] || { echo "❌ 自分のplugin rootを解決できません: ${dir}" >&2; return 1; }
  self="${dir}/${self##*/}"
  # スクリプト自身がsymlinkなら止める。親directoryしかcanonical化しないと、期待root内の
  # symlinkから別checkoutの実体を実行でき、「実体位置とhandoffの照合」の前提が崩れる。
  if [ -L "$self" ]; then
    {
      echo "❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（起動したスクリプトがsymlinkです）"
      echo "   起動したスクリプト: ${self}"
      echo "   symlinkは期待rootの内側から別領域の実体を指せるため、実体位置の照合が成立しません。"
      echo "   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。"
      echo "   cacheや別checkoutを探さず、実体のパスで起動してください。"
    } >&2
    return 1
  fi
  for var in FF_DEV_TOOLKIT_ROOT CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT; do
    eval "value=\${${var}:-}"
    [ -n "$value" ] || continue
    canonical="$(CDPATH= cd -P -- "$value" 2>/dev/null && pwd -P)" || canonical=""
    # 正規形は plugin root だが、scripts/ を直接指す綴りも正規に受理されている
    # （templates/codex-review.sh の canonical_toolkit_root が両方を受ける）。同じ実体を
    # 指している限り一致として扱う。
    if [ -n "$canonical" ] && { [ "$canonical" = "$root" ] || [ "$canonical" = "$dir" ]; }; then
      [ -n "$used" ] || used="$var"
      continue
    fi
    # 実在する別 plugin の root は我々への handoff ではない（別 plugin 経由の正規呼び出し
    # まで殺さない）。ただし除外できるのは「manifestが通常ファイルとして読めて、名前が別だと
    # 確認できた」ときだけにする。消えているroot も、読めないmanifest も、誰のものか判定
    # できない点は同じ。
    other=""
    if [ -n "$canonical" ]; then
      other="$(ff_script_root_guard_manifest_field "${canonical}/.claude-plugin/plugin.json" name)" || other=""
    fi
    if [ -n "$other" ] && [ "$other" != "ff-dev-toolkit" ]; then
      skipped="${skipped:+${skipped} }${var}=別plugin(${other})"
      continue
    fi
    {
      echo "❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（plugin rootが固定値と一致しません）"
      echo "   起動したスクリプト: ${self}"
      echo "   このスクリプトのplugin root: ${root}"
      echo "   hostが渡したroot（${var}）: ${value}"
      if [ -z "$canonical" ]; then
        echo "   不一致の内容: 指しているdirectoryが実在しません（plugin rootが消えています）"
      elif [ -z "$other" ]; then
        echo "   不一致の内容: 指す先のplugin manifestを読めず、誰のrootか判定できません（判定不能は停止に倒します）"
      else
        echo "   不一致の内容: このスクリプトは別のインストール領域の実体です"
      fi
      echo "   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。"
      echo "   cacheや別checkoutを探さず、pluginを再導入してからskillを呼び直してください。"
    } >&2
    return 1
  done
  # provenance（実体 path と version の 1 行）は「想定外の場所から起動された」ことを
  # agent にもログを読む人にも見せて診断コストを下げる。照合を飛ばした handoff も理由付きで
  # 出す — 渡っていた事実を「なし・直接起動」と報告すると、診断価値を損ない事実とも食い違う。
  # 出力そのものが契約になっている script（成功時は無出力・stderr を混ぜない等）では情報行が
  # 契約違反になるので、その basename だけを**この block 内の allowlist**で抑止する。
  # 外から env で抑止できる形にすると allowlist が実効的な制約にならないので、環境変数では
  # 抑止できない。抑止できるのは provenance だけで、停止の判定と案内は抑止できない。
  case "${self##*/}" in
    check-merge-freshness.sh|check-plugin-versions.sh) quiet=1 ;;
  esac
  if [ "$quiet" -ne 1 ]; then
    version="$(ff_script_root_guard_manifest_field "${root}/.claude-plugin/plugin.json" version)" || version=""
    echo "ℹ️  ff-dev-toolkit ${version:-version不明} — 実行実体: ${self}（handoff: ${used:-なし・直接起動}${skipped:+ / 照合対象外: ${skipped}}）" >&2
  fi
  return 0
}
ff_assert_script_plugin_root "${BASH_SOURCE[0]}" || exit 2
# ff-dev-toolkit-script-root-guard:end

# 差分に混ざった秘密情報を push の前に止める検査。
#
# 使い方:
#   bash scripts/secret-scan.sh                 push の前: まだ既定ブランチに無いコミットと、未コミットの変更（未追跡を含む）
#   bash scripts/secret-scan.sh --base <ref>    比べる相手を指定する
#   bash scripts/secret-scan.sh --staged        コミットの前: ステージ済みの変更だけ
#   bash scripts/secret-scan.sh --commits       まだ既定ブランチに無いコミットだけ（--base も使える）
#
# 終了コード: 0 = 検出なし / 1 = 検出あり / 2 = 検査を実行できなかった（合格ではない）
#
# 判定は gitleaks の既定の規則に任せ、ここでは「何を渡すか」と「本当に検査されたか」を受け持つ。
# - gitleaks 自身の git 読み取り（gitleaks git）は使わない。内部の git が失敗しても、途中までの結果で
#   終了コード 0 を返すことがある。差分は git の終了コードを確かめながら自分で取り出し、stdin で渡す。
# - 渡す本文の先頭と末尾に、必ず検出されるはずのおとりを置く。両方が期待した行で検出されなければ、
#   道具の不調・読み取りの打ち切り・行番号のずれのどれかなので、検出 0 件でも合格にしない。
# - 拡張子が条件の規則（YAML の Secret など）は、stdin だと動かない。該当するファイルの追加行だけを、
#   拡張子を残した一時フォルダへ書き、もう 1 回検査する。こちらにもファイルごとにおとりを置く。
# - 空の一時フォルダで動かし、設定の環境変数も渡さない。検査される差分に含まれる .gitleaks.toml や
#   .gitleaksignore が、自分への検査を弱めないようにするため。許可は行内の印（gitleaks:allow）だけにする。
# - gitleaks は、パスを見てロックファイルを除外する。stdin ではその除外が働かず、go.sum のハッシュなどが
#   汎用の規則に当たる。行内の印も書けないので、ハッシュの部分だけを消して検査し（同じ行の鍵は残る）、その行を一覧に出す。
# - 出力するのは規則名と位置だけ。秘密の値は、伏せ字にしたものも含めて出さない。
set -uo pipefail
umask 077

SCAN_FOUND=1
SCAN_NOT_RUN=2
LEAK_EXIT=42
LIST_LIMIT=20

INSTALL_HELP='
  入れ方（8.19 以降）:
    macOS:   brew install gitleaks
    Windows: winget install --id Gitleaks.Gitleaks
    その他:  https://github.com/gitleaks/gitleaks#installing
  入れたあと、新しいシェルで同じ検証をやり直してください。'

not_run() {
  printf '✗ 秘密情報の検査を実行できませんでした（合格ではありません）: %s\n' "$1" >&2
  exit "$SCAN_NOT_RUN"
}

mode=push
base=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --staged) mode=staged; shift ;;
    --commits) mode=commits; shift ;;
    --base)
      [ "$#" -ge 2 ] && [ -n "$2" ] || not_run '--base には比べる相手の ref が必要です'
      base="$2"; shift 2 ;;
    *) not_run "知らない引数です: $1" ;;
  esac
done
[ "$mode" != staged ] || [ -z "$base" ] || not_run '--staged と --base は同時に指定できません'

for tool in git perl; do
  command -v "$tool" >/dev/null 2>&1 || not_run "${tool} が見つかりません"
done
if ! command -v gitleaks >/dev/null 2>&1; then
  not_run "gitleaks が見つかりません${INSTALL_HELP}"
fi
root="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -n "$root" ] || not_run 'Git リポジトリの中で実行してください'
cd -- "$root" || not_run 'リポジトリのルートへ移動できません'
unmerged="$(git ls-files --unmerged)" || not_run 'Git の索引を読めません'
[ -z "$unmerged" ] || not_run '衝突が解決されていないファイルがあります。解決してからやり直してください'

now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
started="$(now)"
work="$(mktemp -d "${TMPDIR:-/tmp}/ff-secret-scan.XXXXXX")" || not_run '一時フォルダを作れません'
trap 'rm -rf -- "$work"' EXIT
trap 'exit 130' HUP INT TERM
mkdir "$work/run" "$work/tree" || not_run '一時フォルダを作れません'
# エラー文にはファイル名が入りうる。名前が秘密の形でも出さないように、長い英数字の並びは伏せる。
last_line() { tail -n 1 "$1" | sed -E 's/[A-Za-z0-9_-]{16,}/…/g'; }
git_failed() { not_run "$1: $(last_line "$work/git.err")"; }

# 利用者の設定（色・外部 diff・接頭辞・改名の検出など）で書式が変わらないように固定する。
diff_format=(--no-color --no-ext-diff --no-textconv --text --no-renames --submodule=short --unified=0
  --inter-hunk-context=0 --src-prefix=a/ --dst-prefix=b/)
git_plain() { git -c core.quotePath=false -c log.showSignature=false -c log.showRoot=true "$@" 2> "$work/git.err"; }

commits=0
scope='ステージ済みの変更'
: > "$work/log"
: > "$work/unstaged"
: > "$work/untracked"
: > "$work/staged"
if [ "$mode" != staged ]; then
  scope='未コミットの変更（ステージ済み・未ステージ・未追跡）'
  if [ -n "$base" ]; then
    git rev-parse --verify --quiet "$base^{commit}" >/dev/null || not_run "比べる相手を読めません: $base"
  else
    base="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" || base=''
    if [ -n "$base" ] && ! git rev-parse --verify --quiet "$base^{commit}" >/dev/null; then base=''; fi
  fi
  if git rev-parse --verify --quiet HEAD >/dev/null; then
    # 既定ブランチが分からないときは、origin に無いコミットを対象にする（origin が無ければ、どのリモートにも無いもの）。
    if [ -n "$base" ]; then
      range=(HEAD --not "$base"); label="$base に無いコミット"
    elif [ -n "$(git for-each-ref --count=1 refs/remotes/origin)" ]; then
      range=(HEAD --not --remotes=origin); label='origin に無いコミット'
    else
      range=(HEAD --not --remotes); label='どのリモートにも無いコミット'
    fi
    commits="$(git_plain rev-list --count "${range[@]}")" || git_failed 'コミットの範囲を読めません'
    merges="$(git_plain rev-list --count --merges "${range[@]}")" || git_failed 'コミットの範囲を読めません'
    merge_format=()
    if [ "$merges" -gt 0 ]; then
      # マージコミットは、衝突の解消で書き足した行だけを見る。古い git と、3 本以上をまとめるマージ
      # （remerge では差分が出ない）では、取り込んだ側の行も含めて見る。
      octopus="$(git_plain rev-list --count --min-parents=3 "${range[@]}")" || git_failed 'コミットの範囲を読めません'
      merge_format=(--diff-merges=remerge)
      if [ "$octopus" -gt 0 ] || ! git log -1 --diff-merges=remerge --format= HEAD >/dev/null 2>&1; then
        merge_format=(--diff-merges=first-parent)
      fi
    fi
    if [ "$commits" -gt 0 ]; then
      # メッセージも push されるので検査する。1 字下げて、差分の書式と取り違えないようにする。
      git_plain log --format='commit %H%n%w(0,1,1)%B' -p "${diff_format[@]}" ${merge_format[@]+"${merge_format[@]}"} "${range[@]}" -- \
        > "$work/log" || git_failed 'コミットの差分を取り出せません'
    fi
    scope="${label} ${commits} 件$([ "$mode" = commits ] || printf 'と、%s' "$scope")"
  fi
fi
if [ "$mode" = push ]; then
  git_plain diff "${diff_format[@]}" -- > "$work/unstaged" || git_failed '未ステージの差分を取り出せません'
  git_plain ls-files --others --exclude-standard -z > "$work/untracked" || git_failed '未追跡のファイルを一覧できません'
fi
if [ "$mode" != commits ]; then
  git_plain diff --cached "${diff_format[@]}" -- > "$work/staged" || git_failed 'ステージ済みの差分を取り出せません'
fi

# 追加された行だけを stream へ、その出どころ（種別・行・パス）を同じ行番号で map へ書く。
# hunk の行数を数えて読むので、本文が "+++ b/..." や "commit ..." で始まっていても取り違えない。
if ! perl - "$work" "$commits" > "$work/counts" 2> "$work/build.err" <<'PERL'
use strict; use warnings;
my ($work, $expected) = @ARGV;
open(my $stream, '>:raw', "$work/stream") or die "stream: $!\n";
open(my $map, '>:raw', "$work/map") or die "map: $!\n";
my ($files, $lines, $seen, $trees) = (0, 0, 0, 0);
my $message = 'コミットメッセージ';
my (%unscanned, %allowed, %paths);
# gitleaks の既定の設定が、パスで除外しているロックファイルと、そこに書かれるハッシュの形。
my $lockfile = qr{(?:^|/)(?:go\.(?:mod|sum|work(?:\.sum)?)|gradle\.lockfile|deno\.lock|npm-shrinkwrap\.json|package-lock\.json|pnpm-lock\.yaml|yarn\.lock|Pipfile\.lock|poetry\.lock)$};
my $digest = qr{(?:\bh1:[A-Za-z0-9+/]{43}=|\bsha1-[A-Za-z0-9+/]{27}=|\bsha256-[A-Za-z0-9+/]{43}=|\bsha384-[A-Za-z0-9+/]{64}|\bsha512-[A-Za-z0-9+/]{86}==|\bsha(?:1:[0-9a-f]{40}|256:[0-9a-f]{64}|384:[0-9a-f]{96}|512:[0-9a-f]{128})|#[0-9a-f]{40})(?![A-Za-z0-9+/=])};
my %digests;
sub emit { my ($text, @origin) = @_; print {$stream} "$text\n"; print {$map} join("\t", @origin), "\n"; }
# おとりは実行時に組み立てる（このファイル自体が秘密の形を含まないようにするため）。
sub canary { my $n = shift; return 'gh' . 'p_' . join('', map { substr('R7kQ2xVb9LmZ4tHc8WnJ5sYd3GfA6pEuKq1T', ($_ * $n) % 36, 1) } 1 .. 36); }
sub flush_file {
  my ($label, $path, $rows) = @_;
  return unless defined $path && @$rows;
  if ($path ne $message) { $files++; $lines += @$rows; $paths{$path} = 1; }
  # Git LFS の差分は目印だけで、push で送られる本体は含まない。
  $unscanned{"${path}（Git LFS の本体）"} = 1 if grep { $_->[0] == 2 && $_->[1] =~ /^oid sha256:[0-9a-f]{64}\r?$/ } @$rows;
  # UTF-16 の文字列やバイナリに埋まった文字列も当てられるように、NUL を取り除いて渡す。
  $_->[1] =~ tr/\0//d for @$rows;
  if ($path =~ $lockfile) { $_->[1] =~ s/$digest//g and $digests{"$path:$_->[0]"} = 1 for @$rows; }
  # 中身が暗号化されていて、行内の印も書けない。名前だけを出す。
  $unscanned{"${path}（暗号化された鍵ファイルの形）"} = 1 if $path =~ /\.p(?:12|fx)$/i;
  write_tree($label, $path, $rows) if $path =~ /(?:\.(?:php|tf|hcl|ya?ml)|nuget\.config)$/i;
  my $previous;
  for my $row (@$rows) {
    emit('', '-') if defined $previous && $row->[0] != $previous + 1;
    emit($row->[1], $label, $row->[0], $path);
    $allowed{"$path:$row->[0]"} = 1 if index($row->[1], 'gitleaks:allow') >= 0;
    $previous = $row->[0];
  }
  emit('', '-');
}
sub write_tree {
  my ($label, $path, $rows) = @_;
  my $name = $path =~ /(nuget\.config)$/i ? 'nuget.config' : 'x' . lc(($path =~ /(\.\w+)$/)[0]);
  my $n = ++$trees;
  mkdir "$work/tree/$n" or die "tree: $!\n";
  open(my $copy, '>:raw', "$work/tree/$n/$name") or die "tree: $!\n";
  open(my $origin, '>:raw', "$work/map.$n") or die "map: $!\n";
  print {$copy} canary(5), "\n\n"; print {$origin} "canary\n-\n";
  my $previous;
  for my $row (@$rows) {
    if (defined $previous && $row->[0] != $previous + 1) { print {$copy} "\n"; print {$origin} "-\n"; }
    print {$copy} "$row->[1]\n"; print {$origin} join("\t", $label, $row->[0], $path), "\n";
    $previous = $row->[0];
  }
  print {$copy} "\n", canary(7), "\n"; print {$origin} "-\ncanary\n";
  close($copy) or die "tree: $!\n"; close($origin) or die "map: $!\n";
}
sub plain_path {
  my $path = shift;
  $path =~ s/\t$//;
  if ($path =~ s/^"(.*)"$/$1/) { $path =~ s/\\(?:([0-7]{3})|([a-z])|(.))/defined $1 ? chr(oct($1)) : defined $2 ? '?' : $3/ge; }
  $path =~ s{^b/}{};
  return $path;
}
sub read_patch {
  my ($file, $label) = @_;
  open(my $in, '<:raw', $file) or die "$file: $!\n";
  my ($path, $header, @rows, $next); my ($added, $removed) = (0, 0);
  while (my $line = <$in>) {
    chomp $line;
    if ($added > 0 || $removed > 0) {
      if ($added > 0 && $line =~ /^\+/) { push @rows, [$next++, substr($line, 1)]; $added--; next; }
      if ($removed > 0 && $line =~ /^-/) { $removed--; next; }
      next if $line =~ /^\\/;
      die "差分の書式を読めません（${label}）\n";
    }
    if ($line =~ /^@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/) { ($removed, $next, $added) = ($1 // 1, $2, $3 // 1); next; }
    die "差分の書式を読めません（${label}）\n" if $line =~ /^@@/;
    if ($line =~ /^(?:commit ([0-9a-f]{40,64})$|diff )/) {
      my $commit = $1;
      flush_file($label, $path, \@rows); undef $path; @rows = ();
      # 空のファイルには「+++」の行が無いので、名前は「diff --git a/X b/X」の後ろ半分から取る。
      $header = $line =~ /^diff --git (.*)$/ ? substr($1, (length($1) + 1) / 2) : undef;
      if (defined $commit) { $label = 'コミット ' . substr($commit, 0, 10); $seen++; $path = $message; $next = 1; }
      next;
    }
    if (defined $path && $path eq $message) { push @rows, [$next++, $line]; next; }
    $paths{plain_path($header)} = 1 if defined $header && $line =~ /^new file mode /;
    $path = plain_path($1) if $line =~ /^\+\+\+ (.*)$/;
  }
  die "差分が途中で終わっています（${label}）\n" if $added > 0 || $removed > 0;
  flush_file($label, $path, \@rows);
}
emit(canary(5), 'canary');
emit('', '-');
read_patch("$work/log", 'コミット');
die "コミットの数が合いません（期待 $expected 件、読めたのは $seen 件）\n" if $seen != $expected;
read_patch("$work/staged", 'ステージ済み');
read_patch("$work/unstaged", '未ステージ');
{
  open(my $in, '<:raw', "$work/untracked") or die "untracked: $!\n";
  my @untracked = do { local $/ = "\0"; map { chomp; $_ } <$in> };
  for my $path (@untracked) {
    (my $name = $path) =~ s/[\x00-\x1f\x7f]/?/g;   # 改行やタブを残すと、行と出どころの対応が崩れる
    $paths{$name} = 1;
    if (-l $path || -d $path) { $unscanned{"${name}（シンボリックリンクか入れ子のリポジトリ）"} = 1; next; }
    open(my $file, '<:raw', $path) or die "未追跡のファイルを読めません（名前は表示しません。読み取りの権限を確かめてください）\n";
    my $n = 0;
    flush_file('未追跡', $name, [map { chomp; [++$n, $_] } <$file>]);
  }
}
# ファイル名そのものに秘密が入っていれば、そのパスは報告に出さない。
emit($_, 'path', 0, $_) for sort keys %paths;
emit('', '-');
emit(canary(7), 'canary');
close($stream) or die "stream: $!\n"; close($map) or die "map: $!\n";
for my $item (['unscanned', \%unscanned], ['allowed', \%allowed], ['skipped', \%digests]) {
  open(my $list, '>:raw', "$work/$item->[0]") or die "$item->[0]: $!\n";
  for (sort keys %{ $item->[1] }) { (my $shown = $_) =~ s/[\x00-\x1f\x7f]/?/g; print {$list} "$shown\n"; }
  close($list) or die "$item->[0]: $!\n";
}
open(my $count, '>', "$work/trees") or die "trees: $!\n"; print {$count} $trees; close($count) or die "trees: $!\n";
print "追加 $lines 行 / $files ファイル";
PERL
then
  not_run "差分を読み取れません: $(last_line "$work/build.err")"
fi

run_gitleaks() { # <報告のファイル> <gitleaks の引数...>
  local report="$1" rc=0
  shift
  (
    unset GITLEAKS_CONFIG GITLEAKS_CONFIG_TOML
    cd -- "$work/run" && gitleaks "$@" --no-banner --log-level error --redact --exit-code "$LEAK_EXIT" \
      --report-format json --report-path "$report" > /dev/null 2> "$work/tool.err"
  ) || rc=$?
  # おとりを入れてあるので、正しく動いた回は必ず「検出あり」の終了コードになる。
  if [ "$rc" -ne "$LEAK_EXIT" ] || [ ! -s "$work/run/$report" ]; then
    not_run "gitleaks が正しく動きませんでした（終了コード ${rc}）。8.19 以降の版か確かめてください: $(last_line "$work/tool.err")${INSTALL_HELP}"
  fi
}
run_gitleaks report.json stdin < "$work/stream"
trees="$(cat "$work/trees")"
[ "$trees" -eq 0 ] || run_gitleaks tree.json dir ../tree < /dev/null

if ! perl -MJSON::PP - "$work" "$trees" > "$work/findings" 2> "$work/judge.err" <<'PERL'
use strict; use warnings;
my ($work, $trees) = @ARGV;
my (%hidden, @rows, %done);
sub read_report {
  my $name = shift;
  open(my $in, '<:raw', "$work/run/$name") or die "報告を読めません\n";
  my $report = eval { decode_json(do { local $/; <$in> }) };
  die "報告の書式を読めません\n" unless ref($report) eq 'ARRAY' && @$report;
  my @found = map { ref($_) eq 'HASH' ? [$_->{StartLine}, $_->{RuleID}, $_->{File}] : [] } @$report;
  die "報告に行番号か規則名がありません\n" if grep { !defined $_->[0] || $_->[0] !~ /^\d+$/ || !defined $_->[1] } @found;
  return @found;
}
sub locate {
  my ($file, @found) = @_;
  open(my $list, '<:raw', $file) or die "map: $!\n";
  my @map = map { chomp; [split /\t/, $_, 3] } <$list>;
  # 行番号の数え始めは版で違いうるので、先頭のおとりの位置から割り出し、末尾のおとりで確かめる。
  my ($first) = sort { $a <=> $b } map { $_->[0] } @found;
  my %at; push @{ $at{$_->[0] - $first} }, $_->[1] for @found;
  die "おとりが検出されません（最後まで検査されていないか、行番号がずれています）\n" unless $at{$#map};
  for my $index (sort { $a <=> $b } keys %at) {
    my $origin = $map[$index] or die "報告の行番号が範囲外です\n";
    next if $origin->[0] eq 'canary';
    die "報告の行番号が本文と対応しません\n" if $origin->[0] eq '-';
    $hidden{$origin->[2]} = 1 if $origin->[0] eq 'path';
    push @rows, [$_, @$origin] for @{ $at{$index} };
  }
}
locate("$work/map", read_report('report.json'));
if ($trees > 0) {
  my %by;
  for my $finding (read_report('tree.json')) {
    my ($n) = ($finding->[2] // '') =~ m{(\d+)[/\\][^/\\]+$} or die "報告にファイル名がありません\n";
    push @{ $by{$n} }, $finding;
  }
  locate("$work/map.$_", @{ $by{$_} // [] }) for 1 .. $trees;
}
for my $row (@rows) {
  my ($rule, $label, $line, $path) = @$row;
  s/[\x00-\x1f\x7f]/?/g for $rule, $path;
  my $shown = $hidden{$row->[3]} ? '（ファイル名に秘密の形が含まれるため、パスを表示しません）' : $path;
  my $text = $label eq 'path' ? "  - $shown  規則: ${rule}（ファイル名）" : "  - $shown:$line  規則: ${rule}（${label}）";
  print "$text\n" unless $done{$text}++;
}
PERL
then
  not_run "gitleaks の結果を確かめられません: $(last_line "$work/judge.err")${INSTALL_HELP}"
fi

show_list() { # <見出し> <一覧のファイル>
  local total
  total="$(grep -c '' "$2")" || return 0
  printf '  %s: %s 件\n' "$1" "$total"
  sed -n "1,${LIST_LIMIT}s/^/    - /p" "$2"
}
elapsed="$(perl -e 'printf "%.2f", $ARGV[1] - $ARGV[0]' "$started" "$(now)")"
printf '秘密情報の検査: %s。%s、所要時間 %s 秒\n' "$scope" "$(cat "$work/counts")" "$elapsed"
if [ ! -s "$work/findings" ]; then
  show_list '検査していないもの' "$work/unscanned"
  show_list 'ハッシュの部分だけを外して検査した、ロックファイルの行' "$work/skipped"
  show_list '行内の印（gitleaks:allow）で許可した行' "$work/allowed"
  printf '✓ 秘密の形の文字列は見つかりませんでした\n'
  exit 0
fi
{
  printf '✗ 秘密の形の文字列が %s 件あります（値は表示しません）\n' "$(grep -c '' "$work/findings")"
  cat "$work/findings"
  cat <<'MSG'

本物の秘密なら、次の順で対応してください。
  1. 発行元の管理画面で、先に失効させて再発行する（差分から消しても、漏れた値は使われうる）
  2. 失効と再発行を、キー一覧（外部連携のキーの管理表）の「状態」と「最終確認日」に記録する。値は書かない
     書き方: docs/05-operations/deployment/key-inventory.md（無ければ ff-dev-toolkit の docs-template にある同名の文書）
  3. 差分から値を消し、環境変数やシークレットの保管庫から読む形に直す。コミット済みなら、push の前にそのコミットを作り直す
テスト用のダミー値なら、その行の末尾のコメントに gitleaks:allow と理由を書いてください（許可した箇所が差分に残ります）。
  - コミット済みなら、印の無い行が履歴に残っているので、そのコミットも作り直してください（git commit --amend や git rebase -i）
  - コメントを書けない形式（JSON など）なら、同じ行の別の項目に印と理由を書くか、値を実行時に組み立ててください
MSG
} >&2
exit "$SCAN_FOUND"
