#!/usr/bin/env bash
#
# knowledge コミットの共通書き込み口（/ace-curate の Playbook 追記と /retrospective の
# 観測台帳追記が使う）。同じセッションで両方が書いた回は 1 つのコミットへ畳み、片方だけの
# 回は従来と同じ件名の単独コミットを作る。
#
# 使い方:
#   knowledge-commit.sh add [--pr <PR番号> | --issue <Issue番号>] --source ace|obs --id <ID>（繰り返し可） --summary <要約> [--category <c>] [--type <commit type>] -- <path>...
#   knowledge-commit.sh commit [--github-input INDEX_ABS] [--pr <PR番号> | --issue <Issue番号>] [--type <commit type>] [--force]
#   knowledge-commit.sh status
#   knowledge-commit.sh discard
#   knowledge-commit.sh freshness
#
#   add     書いたファイルを stage し、エントリ（ID・要約・カテゴリ・パス）を保留記録へ足す。
#           コミットはしない。同じ source と ID の再 add は記録を増やさない（冪等）。default branch
#           （または detached HEAD）上では先頭で origin/<default> を fetch し、ローカルが遅れていれば
#           stage せずに復帰手段つきで止まる（fetch できなければ判定不能として止まる）。
#   commit  保留記録を 1 コミットへまとめる（`--force` で上の鮮度検査を省く）。件名はエントリ 1 件なら
#           `<type>: <ID> <要約>`（従来形）、2 件以上なら `<type>: <ID> / <ID> …` で、
#           要約は本文へ 1 行ずつ置く。カテゴリは本文の `Categories:` 行へ置く（件名には並べない。
#           重複を除き、100 字を超えるときは次の行へ折り返す）。件名が 100 字（commitlint と同じく UTF-16 の
#           コード単位で数える）を超えるときだけ短縮する: 1 件は ID だけにして要約を本文の `- <ID> <要約>` 行へ
#           移し、それでも超えて ID が複数なら先頭の ID ほか N 件。複数件は先頭の ID ほか N 件。本文の
#           `- <ID> <要約>` 行は 100 字を超えるときだけ折り返す（続きの行は 2 文字下げ）。
#           commit は保留記録のパスへ固定する（`git commit -- <path>…`。索引に載った無関係な
#           変更を巻き込まない）。できたコミットを読み戻し、記録外のパスが入っていたら（commit 前
#           フックが一時索引へ足した場合など）`KNOWLEDGE_COMMIT=scope-mismatch` を出し、そのコミットを
#           取り消して（HEAD を commit 前へ戻す）保留記録を残し、exit 1 で止まる。push はしない — push と保護ブランチの扱いは呼び出し側の手順が持つ。
#           保留記録が無ければ何もせず `KNOWLEDGE_COMMIT=none` を出して 0 で終わる。
#           全件ゲートで markdownlint を回すリポジトリ（suite とルートの設定を持つ、このプラグインのソース
#           リポジトリ）では、記録した *.md を同じ設定・同じ実行ファイル（lib/markdownlint-functions.sh）で
#           commit の前に検査する。違反は `ファイル:行 規則` を名指して exit 1、検査できない回（依存の不在など）は
#           未検査として復帰手段を名指して exit 2。どちらも commit せず保留記録を残す。それ以外のリポジトリ
#           （導入先・公開リポジトリ）では検査しない。
#   status  保留記録を表示する（`KNOWLEDGE_PENDING=<件数>`・記録したブランチと基点・各エントリ）。
#   discard 保留記録を捨てる（stage 済みの変更は残すので、要らなければ `git restore --staged` で外す）。
#   freshness add の先頭と同じ default branch の鮮度検査だけを行う（`KNOWLEDGE_FRESHNESS=ok`。add の前に
#           別のファイルを stage する呼び出し側が、副作用より前に確かめる）。
#
# 保留記録は最初の add のときのブランチ・HEAD（基点）・時刻を持つ。commit はブランチが違う・基点が
# 今の HEAD の祖先でない・12 時間を超えた保留を拒否する（中断した別セッションの古い追記を今回の
# 追記と 1 コミットへ誤って畳まない）。`add` も既存の保留が同じ条件で古ければ足さずに止まる（古い
# 保留へ今回の追記を混ぜない）。`status` で確かめ、今回のものなら `commit --force`、古いものなら
# `discard` する。セッションを識別する token は持たない — ブランチ・基点・時刻の 3 点で中断した別
# セッションの保留を区別でき、token はホストごとに受け渡す経路が無いため。
#
# 内容の固定: `add` は stage した時点の各パスの blob hash を記録し、`commit` は作業ツリーの内容が
# 記録と一致するときだけ commit する（`git commit -- <path>` は作業ツリーの内容を commit するので、
# `add` の後に同じファイルへ入った別の編集を吸い込まない）。変わっていれば `add` し直す。
# commit type: `add --type` で記録した type を `commit` が引き継ぐ（`/ace-curate` が commitlint に
# 合わせて決めた type を、合流先の `/retrospective` が既定の knowledge で上書きしない）。
# `commit --type` の明示が最優先。
#
# commit-msg hook のドライラン: 件名を組み立てたら、stage・保留記録・commit より前にリポジトリの
# prepare-commit-msg → commit-msg hook（`git rev-parse --git-path hooks/<名>` が指す実行可能ファイル。
# core.hooksPath を反映するので husky の `.husky/_` も同じ経路で見つかる）へ `git commit -m` と同じ順で
# 件名ファイルを渡して exit code を見る。元の件名が通れば変更しない。拒否された既定 knowledge は
# chore → docs も同じ hook で検証する（type だけの制約なら Issue を足さない）。Issue が必要なら
# ace-from-pr-N の PR、そうでなければ --pr、どちらも無く default branch または detached HEAD で
# --github-input が無いときだけ、updatedAt が新しいマージ済み PR から mergedAt が最大の 1 件、
# その後に branch 自身の #N を解決する。出典の PR を照会した回は、照会できて番号が返らなかったときだけ branch の
# #N へ進み、照会に失敗した回（gh の非 0・gh が無い・--github-input の index や応答を読めない / 形が壊れている・
# HTTP status が 200 でない・jq が無い、など）は `KNOWLEDGE_COMMIT=subject-query-failed` を出して exit 2 で止まる。
# --github-input の index にその PR の応答が無い回は照会していないので branch の #N へ進む（ライブラリが無くても
# 同じ）。default / detached で直近マージ PR の一覧を取れない回は、従来どおり出典の PR が無いものとして扱う。
# PR の番号は closing Issue → 本文の Ref / Refs → title の最初の番号。候補は type を内側に、
# 裸の `<type>: #<issue> <残り>`、末尾の `(#<issue>)`、末尾の `(Refs #<issue>)` の順。
# 候補ごとに上の上限で測り、超えれば形を保って短縮する（Issue の前置で初めて超える 1 件も要約を本文へ残す）。
# エラー文や commitlint 設定は独自解釈しない。解決した type/Issue は保留へ保存する。
# 解決元が無い・どの候補も拒否された回は従来どおり hook の出力を示して exit 4。
# `add` は stage も保留記録も作らない（finish.sh の `--claim` 経由では文書と claim の stage は残る）。
# `commit` の拒否では保留記録を残す。hook が無い・実行可能でないリポジトリは従来どおり。
# 通らない場合だけ `--type` で再実行するか、書いたパスへ固定した手コミットへ移れる。
#
# 保留記録は作業ツリーの git ディレクトリ配下（`ff-knowledge-pending`）に置く。作業ツリーの
# 内容ではないのでコミットにも公開にも出ない。worktree ごとに別の記録になる。
#
# commit の直前に、実効の git identity が検査用の合成 identity（user.name=fixture /
# user.email=*@example.invalid）でないことを確かめる（lib/commit-identity-functions.sh）。
# Claude Code の PreToolUse ガードは script の内側の commit と他ホストの経路には届かないため。
#
# 出力（stdout、`KEY=値` は行頭一致）:
#   add:    KNOWLEDGE_PENDING=<件数>（hook でドライランした回は KNOWLEDGE_SUBJECT=<hook 通過後の件名> も）
#   commit: KNOWLEDGE_COMMIT=<sha>|none|scope-mismatch / KNOWLEDGE_SUBJECT=<commit された件名> / KNOWLEDGE_ENTRIES=<件数>
#   add / commit の hook 拒否: KNOWLEDGE_COMMIT=hook-rejected / KNOWLEDGE_SUBJECT=<件名> / KNOWLEDGE_HOOK=<hook のパス>
#   add / commit の出典 PR 照会の失敗: KNOWLEDGE_COMMIT=subject-query-failed
#   status: KNOWLEDGE_PENDING=<件数> / KNOWLEDGE_PENDING_BRANCH= / KNOWLEDGE_PENDING_BASE= と `  <source> <ID> <要約>` 行
#   discard: KNOWLEDGE_DISCARDED=<件数>
#
# 終了コード:
#   0  成功（保留記録が無い commit を含む）
#   1  止めるべき状態（合成 identity・commit の失敗・保留記録の破損・default branch が origin より遅れて
#      いる add・記録した Markdown の markdownlint 違反）。保留記録は残す
#   2  使い方の誤り・環境不備（git 管理外・パスがリポジトリ外 / 不在・lib 不在・origin/<default> を
#      fetch / 解決できない add・記録した Markdown を markdownlint で検査できない commit・件名に要る Issue を
#      出典 PR から照会できない add / commit。add は stage も保留記録も作らず、commit は保留記録を残す）
#   4  commit-msg hook が組み立てた件名を拒否した（add は stage も保留記録も作らない。commit は保留記録を残す）
#
# 実装上の制約: macOS 標準の bash 3.2 で動くこと（連想配列・readarray を使わない）。

set -uo pipefail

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

usage() {
  cat >&2 <<'USAGE'
Usage: knowledge-commit.sh add [--github-input INDEX_ABS] [--pr <PR> | --issue <Issue>] --source ace|obs --id <ID> --summary <summary> [--category <c>] [--type <commit type>] -- <path>...
       knowledge-commit.sh status
       knowledge-commit.sh commit [--github-input INDEX_ABS] [--pr <PR> | --issue <Issue>] [--type <commit type>] [--force]
       knowledge-commit.sh discard
       knowledge-commit.sh freshness
USAGE
  exit 2
}

die_env() { echo "✗ $1" >&2; exit 2; }
die_stop() { echo "✗ $1" >&2; exit 1; }

# 同梱スクリプトを source する直前に、shebang 行だけを読む。検査を別ファイルへ委譲しない
# （委譲先自身が CRLF だと、止める前に壊れる）。対象は起動せず、ファイルも書き換えない。
# 呼び出しは現在のシェルに置く（パイプラインやコマンド置換の中だと exit が親に届かない）。
# finish.sh の同名関数と本文を揃える。
assert_bundled_shebang_lf() {
  local target="${1:-}" shown="${1:-}" shebang_line=""
  if [ -z "$shown" ]; then
    shown="（パスが無い）"
  fi
  if [ -z "$target" ] || [ ! -f "$target" ] || [ ! -r "$target" ]; then
    printf '%s\n' "check-shebang-cr: ${shown} を読めません。shebang 行の検査が成立しません" >&2
    exit 2
  fi
  IFS= read -r shebang_line <"$target" || true
  case "$shebang_line" in
    *$'\r'*)
      printf '%s\n' "check-shebang-cr: ${target} の shebang 行に CR があります。index から LF で checkout し直すか、autocrlf の効かない worktree で実行してください" >&2
      exit 2
      ;;
  esac
}

self_dir="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || die_env "script の配置を解決できません"
identity_lib="$self_dir/lib/commit-identity-functions.sh"
[[ -f "$identity_lib" && ! -L "$identity_lib" ]] || die_env "identity 判定 lib が無いか symlink です: $identity_lib"
assert_bundled_shebang_lf "$identity_lib"
# shellcheck source=lib/commit-identity-functions.sh
. "$identity_lib"
playbook_lib="$self_dir/lib/playbook-changelog-functions.sh"
[[ -f "$playbook_lib" && ! -L "$playbook_lib" ]] || die_env "PLAYBOOK Changelog 判定 lib が無いか symlink です: $playbook_lib"
assert_bundled_shebang_lf "$playbook_lib"
# shellcheck source=lib/playbook-changelog-functions.sh
. "$playbook_lib"
abs_lib="$self_dir/lib/abs-path.sh"
[[ -f "$abs_lib" && ! -L "$abs_lib" ]] || die_env "絶対パスの判定 lib が無いか symlink です: $abs_lib"
assert_bundled_shebang_lf "$abs_lib"
# shellcheck source=lib/abs-path.sh
. "$abs_lib"
literal_lib="$self_dir/lib/git-literal-pathspec.sh"
[[ -f "$literal_lib" && ! -L "$literal_lib" ]] || die_env "literal Git lib が無いか symlink です: $literal_lib"
assert_bundled_shebang_lf "$literal_lib"
# shellcheck source=lib/git-literal-pathspec.sh
. "$literal_lib"
mdl_lib="$self_dir/lib/markdownlint-functions.sh"
[[ -f "$mdl_lib" && ! -L "$mdl_lib" ]] || die_env "markdownlint の判定 lib が無いか symlink です: $mdl_lib"
assert_bundled_shebang_lf "$mdl_lib"
# shellcheck source=lib/markdownlint-functions.sh
. "$mdl_lib"
kd_lib="$self_dir/lib/knowledge-delivery-functions.sh"
[[ -f "$kd_lib" && ! -L "$kd_lib" ]] || die_env "反映先の判定 lib が無いか symlink です: $kd_lib"
assert_bundled_shebang_lf "$kd_lib"
# shellcheck source=lib/knowledge-delivery-functions.sh
. "$kd_lib"
sa_lib="$self_dir/lib/session-ace-functions.sh"
[[ -f "$sa_lib" && ! -L "$sa_lib" ]] || die_env "セッション ACE 記録 lib が無いか symlink です: $sa_lib"
assert_bundled_shebang_lf "$sa_lib"
# shellcheck source=lib/session-ace-functions.sh
. "$sa_lib"

repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || die_env "git リポジトリの中で実行してください（cwd: ${PWD}）"
# git が返した綴りのまま控える。渡されたパスがリポジトリ内かは、同じく git の出力どうしで比べる（add）
repo_top="$repo_root"
repo_root="$(CDPATH='' cd -P -- "$repo_root" && pwd -P)" || die_env "リポジトリルートを解決できません"
git_dir="$(git rev-parse --absolute-git-dir 2>/dev/null)" || die_env "git ディレクトリを解決できません"
pending="$git_dir/ff-knowledge-pending"

# 保留記録の 1 行は `M<TAB>branch<TAB>base HEAD<TAB>epoch`（先頭 1 行）・`E<TAB>source<TAB>id<TAB>summary<TAB>categories`・
# `P<TAB>path<TAB>blob hash`・`T<TAB>commit type`・`I<TAB>解決した Issue 番号`（後方互換の任意行）。
# 値にタブ・改行を許さないので、分割はタブだけで決まる。
has_bad_chars() { case "$1" in *$'\t'*|*$'\n'*|*$'\r'*) return 0 ;; esac; return 1; }
entry_count() { awk -F '\t' '$1=="E" {n++} END {print n+0}' "$pending"; }
meta_field() { awk -F '\t' -v i="$1" '$1=="M" { print $i; exit }' "$pending"; }
current_branch() { git -C "$repo_root" symbolic-ref -q --short HEAD || echo "(detached)"; }
PENDING_MAX_AGE=43200
# commitlint の footer-max-line-length の既定値。`Categories:` 行をこの幅で折り返す
KC_FOOTER_MAX_LINE=100
# 保留の鮮度（別ブランチ・別の基点・古い保留）。問題があれば理由を stdout へ出す（無ければ空）
pending_stale_reason() {
  local m_branch m_base m_epoch
  m_branch="$(meta_field 2)"; m_base="$(meta_field 3)"; m_epoch="$(meta_field 4)"
  if [[ -z "$m_branch" || -z "$m_base" || -z "$m_epoch" ]]; then
    echo "保留記録にブランチ・基点・時刻の記録が無い"
  elif [[ "$m_branch" != "$(current_branch)" ]]; then
    echo "保留はブランチ ${m_branch} で記録された（今は $(current_branch)）"
  elif ! git -C "$repo_root" merge-base --is-ancestor "$m_base" HEAD 2>/dev/null; then
    echo "保留の基点 ${m_base:0:12} が今の HEAD の祖先でない"
  elif [[ ! "$m_epoch" =~ ^[0-9]+$ ]] || [[ $(( $(date +%s) - m_epoch )) -gt "$PENDING_MAX_AGE" ]]; then
    echo "保留が $(( PENDING_MAX_AGE / 3600 )) 時間より前に記録された"
  fi
}
# default branch の鮮度（add の先頭）。knowledge コミットは default branch へ直 push する（保護されていれば
# そこから PR ブランチを切る）ので、ローカルが origin/<default> より遅れたまま add すると、commit まで進んで
# から push が non-fast-forward で拒否される（PR を続けて curate する回に毎回起きた）。default branch 上
# （merge-cleanup が退避した detached HEAD を含む）の add だけを対象に、fetch と祖先確認を行う。origin
# remote の無いリポジトリ（ローカル専用・検査用の一時 repo）は直 push の経路が無いので確かめない。
# fetch できない回は遅れを判定できないので、黙って進まず名指しで止める。
# 反映のモード（ADR-083）が batch のときは、target の記録（detached の起点）がある回以外は、どの
# ブランチの上でも add しない（base へ直接書くセッションと staging へ書くセッションが混ざると、直列化点が
# 2 つに割れる）。設定は origin/<default> の追跡 ref から読む（default 上の回は直前に fetch 済み。それ以外の
# ブランチは fetch しないので、古い追跡 ref では見落としうる — PR を作る pr と push が fetch 後にもう一度止める）。
assert_not_batch_mode() { # <default branch>
  local rc=0
  ff_kd_load "$repo_root" "$1" || rc=$?
  [[ "$rc" -eq 0 ]] || die_env "反映の設定（${KD_CONF_REL}）を読めないか不正です（上の knowledge-delivery: 行）— origin/$1 の設定を直してから add し直す"
  [[ "$KD_MODE" != batch ]] || die_stop "反映の設定がまとめるモード（${KD_SOURCE}）なので $(current_branch) の上では add しない — 追記を退避し、finish.sh knowledge-commit target で書き込み先（${KD_STAGING}）の起点へ移ってから書き直す（照合・Count・採番は起点のツリーで引き直す）"
}
# git の出力の 1 行目を、remote URL の資格情報部（`https://user:token@host/`）だけ伏せて返す
redact_first_line() { printf '%s' "${1%%$'\n'*}" | sed -E 's#(://)[^/[:space:]]*@#\1***@#g'; }
# まとめるモードの書き込み中（target の記録がある）の鮮度: origin/<staging> が先行していないか
assert_batch_target_fresh() {
  local staging="$KD_ST_STAGING" out rc=0 tip
  [[ "$(current_branch)" == "(detached)" ]] \
    || die_env "まとめるモードの書き込みは target が移した detached HEAD で行う（今は $(current_branch)）— knowledge-commit.sh discard で記録を消し、元のブランチへ戻ってから target をやり直す"
  git -C "$repo_root" merge-base --is-ancestor "$KD_ST_START" HEAD 2>/dev/null \
    || die_env "HEAD が書き込み先の起点（${KD_ST_START:0:12}）から外れている — knowledge-commit.sh discard で記録を消し、元のブランチへ戻ってから target をやり直す"
  out="$(git -C "$repo_root" ls-remote --exit-code origin "refs/heads/${staging}" 2>&1)" || rc=$?
  case "$rc" in
    0)
      out="$(git -C "$repo_root" fetch -q origin "+refs/heads/${staging}:refs/remotes/origin/${staging}" 2>&1)" \
        || die_env "origin/${staging} を取得できず、先行していないか判定できない（$(redact_first_line "$out")）— 通信・認証を直してから add し直す"
      tip="$(git -C "$repo_root" rev-parse --verify --quiet "refs/remotes/origin/${staging}^{commit}")" \
        || die_env "origin/${staging} を解決できない — git fetch origin ${staging} を確かめてから add し直す"
      git -C "$repo_root" merge-base --is-ancestor "$tip" HEAD \
        || die_stop "origin/${staging} が先行している（別のセッションが知見を書いた）— $(ff_kd_redo_hint "$repo_root" "$KD_ST_START" "$(if [[ -n "$KD_ST_RESTORE" ]]; then printf 'git switch %s' "$KD_ST_RESTORE"; else printf 'git switch --detach %s' "$KD_ST_ORIGIN"; fi)")" ;;
    2) ;;
    *) die_env "origin の ${staging} の有無を確かめられない（$(redact_first_line "$out")）— 通信・認証を直してから add し直す" ;;
  esac
}
assert_default_branch_fresh() {
  local default branch fetch_err behind st_rc=0
  ff_kd_state_read "$repo_root" || st_rc=$?
  case "$st_rc" in
    0) assert_batch_target_fresh; return 0 ;;
    1) ;;
    *) die_env "書き込み先の記録（$(ff_kd_state_path "$repo_root")）を読めない — knowledge-commit.sh discard で記録を消し、元のブランチへ戻ってから target をやり直す" ;;
  esac
  git -C "$repo_root" remote get-url origin >/dev/null 2>&1 || return 0
  default="$(default_branch_name)"
  [[ -n "$default" ]] \
    || die_env "origin/HEAD を解決できず（remote の HEAD も問い合わせられない）、default branch が遅れていないか確かめられない — git remote set-head origin --auto を実行してから add し直す"
  branch="$(current_branch)"
  [[ "$branch" == "$default" || "$branch" == "(detached)" ]] || { assert_not_batch_mode "$default"; return 0; }
  fetch_err="$(git -C "$repo_root" fetch -q origin "+refs/heads/${default}:refs/remotes/origin/${default}" 2>&1)" \
    || die_env "origin/${default} を取得できず、ローカルが遅れていないか判定できない（${fetch_err%%$'\n'*}）— 通信・認証を直してから add し直す（遅れを確かめないまま stage しない）"
  if ! git -C "$repo_root" merge-base --is-ancestor "refs/remotes/origin/${default}" HEAD; then
    behind="$(git -C "$repo_root" rev-list --count "HEAD..refs/remotes/origin/${default}" 2>/dev/null)" || behind="?"
    die_stop "ローカルの ${branch} が origin/${default} より ${behind} コミット遅れている — このまま add → commit → push すると push が non-fast-forward で拒否される。git rebase --autostash origin/${default} で取り込んでから add し直す（書いた知見の編集は autostash が退避して戻す。衝突したら解消してから）"
  fi
  assert_not_batch_mode "$default"
}

# commitlint の header-max-length 既定。件名（1 件も複数件も）がこれを超えるときだけ短縮する。
KC_SUBJECT_MAX=100
# commitlint の body-max-line-length 既定。本文の `- ID 要約` 行がこれを超えるときだけ折り返す。
KC_BODY_MAX_LINE=100
# 長さは commitlint と同じ単位（JavaScript の文字列長 = UTF-16 のコード単位）で数える。日本語は 1 文字
# 3 バイトなので、バイト数で測ると 100 字以内の件名まで短縮してしまう（Issue `#2812`）。awk は LC_ALL=C で
# 1 バイトずつ読み、UTF-8 の継続バイト（0x80〜0xBF）を数えず、4 バイト文字の先頭（0xF0〜0xF7）を 2 と数える。
# awk -v はバックスラッシュを壊すので、文字列は標準入力で渡す。
KC_UTF8_AWK='BEGIN { for (i = 128; i < 192; i++) cont = cont sprintf("%c", i); for (i = 240; i < 248; i++) four = four sprintf("%c", i) }
function units(s,   n, i, c, u) { n = length(s); u = 0; for (i = 1; i <= n; i++) { c = substr(s, i, 1); if (index(cont, c)) continue; u += index(four, c) ? 2 : 1 } return u }'
subject_len() {
  printf '%s' "$1" | LC_ALL=C awk "$KC_UTF8_AWK"'
    { u += units($0) } END { print u + 0 }'
}
# 標準入力の各行を KC_BODY_MAX_LINE 以内へ折り返す。収まる行はバイトを変えない。空白で切れる所は空白で、
# 1 行に収まらない語（空白の無い日本語の要約）は文字の境目で切る。続きの行は 2 文字下げる。行の途中の
# 連続した空白はそのまま残す（split を 1 文字の空白で区切るので、連続した空白は空の語として数え、つなぐ
# ときに空白へ戻る）。切った位置にかかる空白は改行に替わり、連続していた分も行末に残るか消える（語は欠けない。
# 行末の空白は commit の stripspace でも消える）。
wrap_body_lines() {
  LC_ALL=C awk -v max="$KC_BODY_MAX_LINE" "$KC_UTF8_AWK"'
    function put_long(s,   n, i, j, cw) {
      n = length(s); i = 1
      while (i <= n) {
        j = i + 1
        while (j <= n && index(cont, substr(s, j, 1))) j++
        cw = index(four, substr(s, i, 1)) ? 2 : 1
        if (lw + cw > max) { print line; line = "  "; lw = 2 }
        line = line substr(s, i, j - i); lw += cw; i = j
      }
    }
    {
      if (units($0) <= max) { print; next }
      n = split($0, tok, / /); line = ""; lw = 0
      for (k = 1; k <= n; k++) {
        tw = units(tok[k])
        sep = (line == "" || line == "  ") ? 0 : 1
        if (lw + sep + tw <= max) { line = line (sep ? " " : "") tok[k]; lw += sep + tw; continue }
        if (tw > max - 2) {
          # 続けて置くと空白の後に 1 文字も入らない行は、空白を残さずに折り返す
          fw = index(four, substr(tok[k], 1, 1)) ? 2 : 1
          if (sep && lw + 1 + fw <= max) { line = line " "; lw += 1 } else if (sep) { print line; line = "  "; lw = 2 }
          put_long(tok[k]); continue
        }
        print line; line = "  " tok[k]; lw = 2 + tw
      }
      if (line != "" && line != "  ") print line
    }'
}
# 件名の候補を KC_SUBJECT_MAX 以内へ収める。収まる候補はバイトを変えない。選んだ形（裸 / 末尾の括弧）は保つ。
# 1 件: ID だけ（要約は本文の `- ID 要約` 行へ移る）→ ID が複数（` / ` か `,` 区切り）なら先頭の ID ほか N 件。
# 複数件: 先頭エントリの ID ほか N 件（全 ID は本文の `- ID 要約` 行に残る）。
fit_subject() { # <candidate> <form> <type> <issue or empty>
  local candidate="$1" form="$2" t="$3" issue="$4" short
  if [[ "$(subject_len "$candidate")" -le "$KC_SUBJECT_MAX" ]]; then
    printf '%s' "$candidate"
    return 0
  fi
  if [[ "${msg_count:-0}" -eq 1 && -n "${msg_ids:-}" ]]; then
    short="$(issue_form_subject "$form" "$t" "$issue" "$msg_ids")"
    if [[ "${msg_ids_n:-1}" -le 1 || "$(subject_len "$short")" -le "$KC_SUBJECT_MAX" ]]; then
      printf '%s' "$short"
      return 0
    fi
    issue_form_subject "$form" "$t" "$issue" "${msg_ids_first} ほか $((msg_ids_n - 1)) 件"
  elif [[ "${msg_count:-0}" -gt 1 && -n "${msg_first_id:-}" ]]; then
    issue_form_subject "$form" "$t" "$issue" "${msg_first_id} ほか $((msg_count - 1)) 件"
  else
    printf '%s' "$candidate"
  fi
}

# 件名と本文を E 行（`E<TAB>source<TAB>id<TAB>summary<TAB>categories`）から組み立てる。add のドライランと
# commit が同じ関数を通るので、ドライランで確かめた件名と commit する件名がずれない。
# 引数: <E 行（改行区切り）> <commit type> [解決した Issue]。結果は msg_subject / msg_body / msg_count へ入れる。
# 候補を組み直す commit_msg_dry_run のために、短縮前の残り文（msg_rest）と、件名が短縮されないときの本文
# （msg_body_full）・短縮されたときの本文（msg_body_short。1 件の要約を `- ID 要約` 行で本文へ残す）も入れる
compose_message() {
  local lines="$1" t="$2" issue="${3:-}" ordered categories items unfitted
  # ace → obs の順、同じ source の中は与えた順
  ordered="$(printf '%s\n' "$lines" | awk -F '\t' '$1=="E" && $2=="ace"'; printf '%s\n' "$lines" | awk -F '\t' '$1=="E" && $2=="obs"')"
  msg_count="$(printf '%s\n' "$ordered" | awk -F '\t' '$1=="E" {n++} END {print n+0}')"
  # カテゴリは重複を除き、commitlint の footer-max-line-length に収まる幅で折り返す（Issue `#2213`）。
  # 1 行目は `Categories: ` で始める（ace-reuse-report.ts がキュレーションの目印として読む）
  categories="$(printf '%s\n' "$ordered" | awk -F '\t' -v max="$KC_FOOTER_MAX_LINE" '
    $5 != "" {
      n = split($5, c, ",")
      for (i = 1; i <= n; i++) {
        x = c[i]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", x)
        if (x != "" && !(x in seen)) { seen[x] = 1; o[++k] = x }
      }
    }
    END {
      line = "Categories:"; head = 1
      for (i = 1; i <= k; i++) {
        w = o[i] (i < k ? "," : "")
        if (!head && length(line) + 1 + length(w) > max) { print line; line = " " w } else { line = line " " w }
        head = 0
      }
      if (k) print line
    }')"
  # 要約の行は 1 件でも複数件でも同じ形。commitlint の body-max-line-length を超える行だけ折り返す
  items="$(printf '%s\n' "$ordered" | awk -F '\t' '{print "- " $3 " " $4}' | wrap_body_lines)"
  msg_ids="" msg_ids_n=0 msg_ids_first=""
  if [[ "$msg_count" -eq 1 ]]; then
    msg_rest="$(printf '%s\n' "$ordered" | awk -F '\t' '{print $3 " " $4}')"
    msg_ids="$(printf '%s\n' "$ordered" | awk -F '\t' '{print $3}')"
    # `--id` の繰り返し（` / ` 区切り）と 1 つの `--id` に並べた ID（`,` 区切り）の両方を数える
    IFS=$'\t' read -r msg_ids_n msg_ids_first <<<"$(printf '%s\n' "$msg_ids" | awk '{ gsub(/ \/ /, ","); n = split($0, a, / *, */); print n "\t" a[1] }')"
    msg_body_full=""
  else
    msg_rest="$(printf '%s\n' "$ordered" | awk -F '\t' '{ s = s (NR > 1 ? " / " : "") $3 } END { print s }')"
    msg_body_full="$items"
  fi
  msg_body_short="$items"
  msg_first_id="$(printf '%s\n' "$ordered" | awk -F '\t' 'NR==1 { print $3 }')"
  if [[ -n "$categories" ]]; then
    msg_body_full="${msg_body_full:+$msg_body_full$'\n\n'}${categories}"
    msg_body_short="${msg_body_short}"$'\n\n'"${categories}"
  fi
  # 長さは Issue 前置の後に測る。収まる件名はここで文字列を触らない
  unfitted="$(issue_form_subject bare "$t" "$issue" "$msg_rest")"
  msg_subject="$(fit_subject "$unfitted" bare "$t" "$issue")"
  msg_body="$(subject_body "$unfitted" "$msg_subject")"
}

# 件名の候補と、上限へ収めた後の件名から、その件名に合う本文を返す。短縮した 1 件だけが要約を本文へ移す
subject_body() { # <短縮前の件名> <収めた件名>
  if [[ "$1" != "$2" ]]; then printf '%s' "$msg_body_short"; else printf '%s' "$msg_body_full"; fi
}

HOOK_REJECTED_RC=4
dry_run_subject=""
# リポジトリの hook（git が commit で実際に呼ぶもの）の絶対パス。無い・実行可能でなければ空。
# `--git-path hooks/<名>` は core.hooksPath（相対なら作業ツリーのルート基準）と linked worktree の
# 共通 git ディレクトリを git 自身の規則で解決する。git は実行可能でない hook を呼ばないので同じ条件で見る
# 引数: <hook 名>
repo_hook() {
  local p
  p="$(git -C "$repo_root" rev-parse --git-path "hooks/$1" 2>/dev/null)" || return 0
  # linked worktree では git が Windows 形の絶対パス（C:/…）を返す（Issue `#2367`）
  ff_path_is_absolute "$p" || p="$repo_root/$p"
  if [[ -f "$p" && -x "$p" ]]; then printf '%s\n' "$p"; fi
  return 0
}
# PR の応答 1 件を「1 行目 = closing Issue の番号（無ければ空）/ 2 行目 = 1 行へ畳んだ title / 3 行目以降 = body」へ
# 写す jq 式。gh の --jq と --github-input の raw の両方へ同じ式を掛け、解決順を 1 か所で決める。
SUBJECT_ISSUE_FILTER='(.closingIssuesReferences[0].number // ""), ((.title // "") | gsub("[\r\n]"; " ")), (.body // "")'
# 上の 3 部を stdin から読み、closing Issue → 本文の Ref / Refs → title の最初の #N の順で 1 件を返す（Issue `#2681`）。
# 本文の Refs は precheck の REFS 群と同じ抽出規則（lib/merge-message.sh）で、出現順の最初の同一リポジトリ参照
# （裸の `#N`）だけを採る。`owner/repo#N` は別リポジトリの番号なので数えない。本文の closing keyword はここでは
# 読まない（API が返さなかった closing を本文から推測しない）。title は `#` の直前が英数字か `_` の形を数えない。
subject_issue_from_pr() {
  local closing="" title="" body="" token lib="$self_dir/lib/merge-message.sh"
  IFS= read -r closing || true
  IFS= read -r title || true
  body="$(cat)" || body=""
  closing="${closing%$'\r'}"
  if [[ "$closing" =~ ^[1-9][0-9]*$ ]]; then printf '%s\n' "$closing"; return 0; fi
  if [[ -n "$body" && -r "$lib" ]]; then
    # shellcheck source=lib/merge-message.sh
    . "$lib"
    while IFS= read -r token; do
      if [[ "$token" =~ ^\#([1-9][0-9]*)$ ]]; then printf '%s\n' "${BASH_REMATCH[1]}"; return 0; fi
    done < <(ff_merge_refs_tokens "$body" 2>/dev/null)
  fi
  if [[ "$title" =~ (^|[^A-Za-z0-9_])\#([1-9][0-9]*)([^0-9]|$) ]]; then printf '%s\n' "${BASH_REMATCH[2]}"; fi
  return 0
}

# origin/HEAD の短い名前。未設定では origin の HEAD を問い合わせ、解決できなければ空を返す。
default_branch_name() {
  local ref
  if ref="$(git -C "$repo_root" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)" && [[ "$ref" == origin/* ]]; then
    printf '%s\n' "${ref#origin/}"
    return 0
  fi
  ref="$(git -C "$repo_root" ls-remote --symref origin HEAD 2>/dev/null)" || return 0
  printf '%s\n' "$ref" \
    | awk '!done && $1 == "ref:" && $3 == "HEAD" && $2 ~ /^refs\/heads\// { sub(/^refs\/heads\//, "", $2); print $2; done = 1 }'
}

# PR 番号 1 件から Issue を 1 件返す。github-input があれば knowledge.subject-issue、無ければ gh pr view。
# 戻り値 0: 照会できた。番号が無ければ何も出さない（呼び出し側が branch の #N へ進む）。github-input の index に
#   その PR の応答が無い回も、照会していない（任意の取得が無い）として番号無しの 0 にする。
# 戻り値 3: 照会に失敗した（gh の非 0・gh が無い・index や応答を読めない・形が壊れている・HTTP status が 200 で
#   ない・jq が無い・応答があるのに github-input のライブラリが無い、など）。理由を stderr へ出す。呼び出し側は
#   branch の #N へ落とさず止める（Issue `#2911`）。
issue_from_pr_number() {
  local pr="$1" issue="" raw="" n="" rc=0 err="" err_file="" gi_tmp="" gi_repository="" lib="$self_dir/lib/github-input.sh"
  [[ "$pr" =~ ^[1-9][0-9]*$ ]] || return 0
  if [[ -n "$github_input" ]]; then
    command -v jq >/dev/null 2>&1 || { echo "✗ 出典 PR #${pr} を照会できません: --github-input の応答を読むには jq が要ります" >&2; return 3; }
    # index にこの PR の応答が無い回は照会していない（任意の取得が無い）。origin の解決とライブラリより前に、
    # index の形と PR 番号だけで確かめる。形が壊れた index（`{}`・responses が配列でない等）を「応答なし」と
    # 読まない — 読めない・合わない回は失敗にする
    n="$(jq -r --argjson pr "$pr" \
      'if type == "object" and .version == 1 and (.responses | type) == "array"
       then [.responses[] | select(type == "object" and .operation == "knowledge.subject-issue" and .phase == "subject" and .scope.pr == $pr)] | length
       else "invalid" end' \
      "$github_input" 2>/dev/null)" || n=""
    n="${n%$'\r'}"
    [[ "$n" =~ ^[0-9]+$ ]] || { echo "✗ 出典 PR #${pr} を照会できません: --github-input の index を読めないか、形が version 1 の index ではありません（${github_input}）" >&2; return 3; }
    [[ "$n" != 0 ]] || return 0
    [[ -r "$lib" ]] || { echo "✗ 出典 PR #${pr} を照会できません: github-input のライブラリを読めません（${lib}）" >&2; return 3; }
    # shellcheck source=lib/github-input.sh
    . "$lib"
    # The private helper reads Git's configured origin, preserving the host.
    gi_repository="$( (cd "$repo_root" && _github_input_repository) 2>/dev/null)" || gi_repository=""
    [[ -n "$gi_repository" ]] || { echo "✗ 出典 PR #${pr} を照会できません: origin から GitHub のリポジトリを解決できません" >&2; return 3; }
    gi_tmp="$(mktemp -d)" || { echo "✗ 出典 PR #${pr} を照会できません: 一時ディレクトリを作れません" >&2; return 3; }
    if ! jq -n --arg repository "$gi_repository" --argjson pr "$pr" '{repository:$repository,pr:$pr}' >"$gi_tmp/scope" \
      || ! printf '{}\n' >"$gi_tmp/position"; then
      rm -rf "$gi_tmp"; echo "✗ 出典 PR #${pr} を照会できません: 照会条件を書けません" >&2; return 3
    fi
    rc=0
    github_file_read "$github_input" knowledge.subject-issue "$gi_tmp/scope" subject "$gi_tmp/position" >"$gi_tmp/raw" 2>"$gi_tmp/err" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
      err="$(cat "$gi_tmp/err" 2>/dev/null)"; rm -rf "$gi_tmp"
      err="${err%%$'\n'*}"
      echo "✗ 出典 PR #${pr} の応答を --github-input から読めません（${err:-index を読めません}）" >&2
      return 3
    fi
    if [[ -n "${GITHUB_INPUT_HTTP_STATUS:-}" && "$GITHUB_INPUT_HTTP_STATUS" != 200 ]]; then
      rm -rf "$gi_tmp"
      echo "✗ 出典 PR #${pr} の照会が HTTP ${GITHUB_INPUT_HTTP_STATUS} で失敗しています（--github-input の応答）" >&2
      return 3
    fi
    raw="$(jq -r "$SUBJECT_ISSUE_FILTER" "$gi_tmp/raw" 2>/dev/null)" || rc=$?
    rm -rf "$gi_tmp"
    [[ "$rc" -eq 0 ]] || { echo "✗ 出典 PR #${pr} の応答を解釈できません（--github-input の応答が PR の形でない）" >&2; return 3; }
  else
    command -v gh >/dev/null 2>&1 || { echo "✗ 出典 PR #${pr} を照会できません: gh が見つかりません" >&2; return 3; }
    err_file="$(mktemp "${git_dir}/ff-knowledge-gh.XXXXXX")" || { echo "✗ 出典 PR #${pr} を照会できません: gh の出力を受ける一時ファイルを作れません" >&2; return 3; }
    rc=0
    raw="$(cd "$repo_root" && gh pr view "$pr" --json closingIssuesReferences,title,body --jq "$SUBJECT_ISSUE_FILTER" 2>"$err_file")" || rc=$?
    err="$(cat "$err_file" 2>/dev/null)"; rm -f "$err_file"
    if [[ "$rc" -ne 0 ]]; then
      echo "✗ 出典 PR #${pr} の照会に失敗しました（gh pr view rc=${rc}: $(redact_first_line "${err:-出力なし}")）" >&2
      return 3
    fi
  fi
  issue="$(printf '%s\n' "$raw" | subject_issue_from_pr)"
  [[ "$issue" =~ ^[1-9][0-9]*$ ]] || return 0
  printf '%s\n' "$issue"
  return 0
}

# default branch または detached HEAD で、--github-input が無いときだけ PR 番号を 1 件返す。
# gh pr list の既定は作成日時の降順なので、--search sort:updated-desc で updatedAt が新しい
# マージ済み 30 件を取り、その中で mergedAt が最大の番号を採る。番号でなければ何も出さない。
# PR を問い合わせないのは、github-input がある、gh が無い、jq が無い、default branch を解決できない、
# default / detached 以外、のとき。
subject_pr_from_head() {
  local branch default raw="" pr=""
  [[ -z "$github_input" ]] || return 0
  command -v gh >/dev/null 2>&1 || return 0
  command -v jq >/dev/null 2>&1 || return 0
  default="$(default_branch_name)"
  [[ -n "$default" ]] || return 0
  branch="$(current_branch)"
  [[ "$branch" == "(detached)" || "$branch" == "$default" ]] || return 0
  raw="$(cd "$repo_root" && gh pr list --base "$default" --state merged --limit 30 --search "sort:updated-desc" --json number,mergedAt 2>/dev/null)" || raw=""
  [[ -n "$raw" ]] || return 0
  pr="$(jq -r 'if type == "array" then [ .[] | select((.number | type) == "number" and (.mergedAt | type) == "string" and .mergedAt != "") ] | max_by(.mergedAt) | .number // empty else empty end' <<<"$raw" 2>/dev/null)" || pr=""
  pr="${pr//$'\r'/}"
  pr="${pr%%$'\n'*}"
  [[ "$pr" =~ ^[1-9][0-9]*$ ]] || return 0
  printf '%s\n' "$pr"
}

# 出典は明示の --issue、そうでなければ ace-from-pr-N の PR（失敗しても別の PR へ進まない）、明示の --pr、
# どちらも無く default / detached なら updatedAt が新しいマージ済みから mergedAt 最大の PR、
# その後に branch 自身の #N。branch の #N へ進むのは、PR を照会できて番号が返らなかったときだけ。
# PR の照会に失敗したら 3 を返す（branch の #N を出さない。呼び出し側が止める）。
# version claim は blob/version の記録で PR origin を持たない。ACE-ID・summary の数字は使わない。
resolve_subject_issue() {
  local branch pr="" issue=""
  if [[ -n "$origin_issue" ]]; then
    printf '%s\n' "$origin_issue"
    return 0
  fi
  branch="$(current_branch)"
  if [[ "$branch" =~ (^|/)ace-from-pr-([1-9][0-9]*)(-|$) ]]; then
    issue="$(issue_from_pr_number "${BASH_REMATCH[2]}")" || return 3
    [[ ! "$issue" =~ ^[1-9][0-9]*$ ]] || { printf '%s\n' "$issue"; return 0; }
  elif [[ -n "$origin_pr" ]]; then
    issue="$(issue_from_pr_number "$origin_pr")" || return 3
    [[ ! "$issue" =~ ^[1-9][0-9]*$ ]] || { printf '%s\n' "$issue"; return 0; }
  else
    pr="$(subject_pr_from_head)"
    if [[ -n "$pr" ]]; then
      issue="$(issue_from_pr_number "$pr")" || return 3
      [[ ! "$issue" =~ ^[1-9][0-9]*$ ]] || { printf '%s\n' "$issue"; return 0; }
    fi
  fi
  if [[ "$branch" =~ \#([1-9][0-9]*)([^0-9]|$) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  fi
  return 0
}

# 同じ残り文に対する 3 形。裸が先、次に末尾の括弧、その次に Refs の括弧。裸の形は Issue が空なら番号を付けない
# （括弧の形は Issue があるときだけ組み立てる）。
issue_form_subject() { # <form> <type> <issue or empty> <rest>
  local form="$1" t="$2" issue="$3" rest="$4"
  case "$form" in
    paren) printf '%s' "${t}: ${rest} (#${issue})" ;;
    refs) printf '%s' "${t}: ${rest} (Refs #${issue})" ;;
    *) if [[ -z "$issue" ]]; then printf '%s' "${t}: ${rest}"; else printf '%s' "${t}: #${issue} ${rest}"; fi ;;
  esac
}

# 1 つの候補（形・type・Issue）を短縮前の残り文から組み立て、上限へ収めて、その件名に合う本文と一緒に hook へ通す。
# 通れば msg_subject / msg_body をその組へ替える。Issue の前置や括弧で初めて上限を超える 1 件も、要約を本文へ残す
try_subject_candidate() { # <form> <type> <issue or empty>
  local unfitted candidate body
  unfitted="$(issue_form_subject "$1" "$2" "$3" "$msg_rest")"
  candidate="$(fit_subject "$unfitted" "$1" "$2" "$3")"
  body="$(subject_body "$unfitted" "$candidate")"
  try_subject_hook "$candidate" "$body" || return 1
  msg_subject="$candidate" msg_body="$body"
}

# 件名に要る Issue を出典 PR から照会できなかった。branch 名の番号へ落とさず止める（Issue `#2911`）。
# 照会の失敗の理由は issue_from_pr_number が stderr へ出している。照会へ進んだきっかけ（元の件名を hook が
# 拒否した理由）も併せて出す — Issue 以外の規則で拒否されていると、照会を直しても次は rc 4 で止まるため
# 引数: <元の件名を拒否した hook> <その出力>
subject_query_failed() {
  local hook="${1:-}" hook_out="${2:-}" kept
  if [[ "$cmd" == add ]]; then
    kept="stage も保留記録も作っていません（finish.sh の --claim 経由では文書と claim の stage は残る）"
  else
    kept="保留記録は残してあります"
  fi
  echo "KNOWLEDGE_COMMIT=subject-query-failed"
  if [[ -n "$hook" ]]; then
    {
      echo "  照会へ進んだきっかけ: ${hook##*/} hook が元の件名を拒否しました（hook: ${hook}）"
      echo "  hook の出力:"
      printf '%s\n' "$hook_out" | sed 's/^/    /'
    } >&2
  fi
  die_env "件名の Issue を出典 PR から照会できなかったため、branch 名の番号を使わずに止めました（${kept}）。通信・認証を直して再実行するか、出典の Issue を --issue <番号> で明示してください"
}

# hook そのものを許容判定として使う。自由形式のエラーメッセージや JS 設定を解釈しない。
# 元の件名が通る回は同じ出力。拒否された既定 knowledge だけ chore/docs も検証する。
# prepare-commit-msg の失敗は件名候補で直ると仮定せず停止する。
hook_rejected_path="" hook_rejected_out="" hook_rejected_rc=0
hook_prepare_failed=0
subject_type="" subject_issue=""
try_subject_hook() {
  local subject="$1" body="$2" prepare hook msg_file out="" rc=0
  dry_run_subject="" hook_prepare_failed=0
  prepare="$(repo_hook prepare-commit-msg)"
  hook="$(repo_hook commit-msg)"
  [[ -n "$prepare" || -n "$hook" ]] || return 0
  msg_file="$(mktemp "${git_dir}/ff-knowledge-msg.XXXXXX")" || die_env "commit-msg hook へ渡す件名ファイルを作れません（${git_dir}）"
  { printf '%s\n' "$subject"; [[ -z "$body" ]] || printf '\n%s\n' "$body"; } >"$msg_file" \
    || { rm -f "$msg_file"; die_env "commit-msg hook へ渡す件名ファイルへ書けません: ${msg_file}"; }
  if [[ -n "$prepare" ]]; then
    out="$(cd "$repo_root" && "$prepare" "$msg_file" message </dev/null 2>&1)" || { rc=$?; hook="$prepare"; hook_prepare_failed=1; }
  fi
  if [[ "$rc" -eq 0 && -n "$hook" ]]; then
    out="$(cd "$repo_root" && "$hook" "$msg_file" </dev/null 2>&1)" || rc=$?
  fi
  dry_run_subject="$(awk 'NR == 1 { print; exit }' "$msg_file" 2>/dev/null)" || dry_run_subject=""
  dry_run_subject="${dry_run_subject:-$subject}"
  rm -f "$msg_file"
  [[ "$rc" -ne 0 ]] || return 0
  hook_rejected_path="$hook" hook_rejected_out="$out" hook_rejected_rc="$rc"
  return 1
}

# 引数: <件名> <本文> <止まった後の案内> [記録済み Issue]。件名と本文は直前の compose_message の結果。
# 通過した候補の raw 件名と本文を msg_subject / msg_body へ返す（prepare の書換えを commit に二重適用しない）。
# 候補は compose_message が残した短縮前の残り文（msg_rest）から組み立て、形ごとに上限へ収める。
commit_msg_dry_run() {
  local subject="$1" body="$2" hint="$3" issue="${4:-}" t form
  local original_subject original_hook original_out original_rc
  local types=()
  subject_type="${subject%%:*}" subject_issue="$issue"
  if try_subject_hook "$subject" "$body"; then return 0; fi
  original_subject="$dry_run_subject" original_hook="$hook_rejected_path"
  original_out="$hook_rejected_out" original_rc="$hook_rejected_rc"
  types=("$subject_type")
  [[ "$subject_type" != knowledge ]] || types+=(chore docs)
  if [[ "$hook_prepare_failed" -eq 0 ]]; then
    # type だけの制約なら Issue を足さない。明示された非 knowledge type は置換しない。
    for t in "${types[@]}"; do
      [[ "$t" != "$subject_type" ]] || continue
      if try_subject_candidate bare "$t" "$issue"; then
        subject_type="$t"
        return 0
      fi
      [[ "$hook_prepare_failed" -eq 0 ]] || break
    done
    # 出典 PR の照会に失敗した回は、branch の #N へ落とさずここで止める（照会の成功で番号が無い回だけが #N へ進む）
    if [[ "$hook_prepare_failed" -eq 0 && -z "$issue" ]]; then
      issue="$(resolve_subject_issue)" || subject_query_failed "$original_hook" "$original_out"
    fi
    # 形は外側、type は内側。裸の #N が通るリポジトリは括弧付きへ進まない。
    # 上限を超える候補は形を保って短縮する（括弧付きの短縮形も括弧を残す）。
    if [[ "$hook_prepare_failed" -eq 0 && -n "$issue" ]]; then
      for form in bare paren refs; do
        for t in "${types[@]}"; do
          if try_subject_candidate "$form" "$t" "$issue"; then
            subject_type="$t" subject_issue="$issue"
            return 0
          fi
          [[ "$hook_prepare_failed" -eq 0 ]] || break 2
        done
      done
    fi
  fi
  # 全候補が拒否された回は従来の件名・hook 出力・rc4 を維持する。
  dry_run_subject="$original_subject"
  echo "KNOWLEDGE_COMMIT=hook-rejected"
  echo "KNOWLEDGE_SUBJECT=${original_subject}"
  echo "KNOWLEDGE_HOOK=${original_hook}"
  {
    echo "✗ ${original_hook##*/} hook が件名を拒否しました（rc=${original_rc}）: ${original_subject}"
    echo "  hook: ${original_hook}"
    echo "  hook の出力:"
    printf '%s\n' "$original_out" | sed 's/^/    /'
    echo "  ${hint}"
  } >&2
  exit "$HOOK_REJECTED_RC"
}

github_input=""
origin_pr=""
origin_issue=""

cmd="${1:-}"
[[ -n "$cmd" ]] || usage
shift

case "$cmd" in
  add)
    source="" id="" summary="" category="" add_type=""
    paths=() ids=()
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --github-input) [[ $# -ge 2 ]] || usage; [[ -n "$2" ]] || die_env "--github-input requires a non-empty index path"; github_input="$2"; shift 2 ;;
        --source) [[ $# -ge 2 ]] || usage; source="$2"; shift 2 ;;
        --id) [[ $# -ge 2 ]] || usage; ids+=("$2"); shift 2 ;;
        --summary) [[ $# -ge 2 ]] || usage; summary="$2"; shift 2 ;;
        --category) [[ $# -ge 2 ]] || usage; category="${category:+$category, }$2"; shift 2 ;;
        --type) [[ $# -ge 2 ]] || usage; add_type="$2"; shift 2 ;;
        --pr) [[ $# -ge 2 ]] || usage; [[ "$2" =~ ^[1-9][0-9]*$ ]] || die_env "--pr は 1 以上の PR 番号です: $2"; origin_pr="$2"; shift 2 ;;
        --issue) [[ $# -ge 2 ]] || usage; [[ "$2" =~ ^[1-9][0-9]*$ ]] || die_env "--issue は 1 以上の Issue 番号です: $2"; origin_issue="$2"; shift 2 ;;
        --) shift; while [[ $# -gt 0 ]]; do paths+=("$1"); shift; done ;;
        *) echo "✗ 不明な引数: $1" >&2; usage ;;
      esac
    done
    # --id は繰り返し指定で累積する（複数エントリを 1 コミットへ畳む回に後勝ちで落とさない）
    for v in ${ids[@]+"${ids[@]}"}; do id="${id:+$id / }$v"; done
    case "$source" in
      ace) [[ "$id" == ACE-?* ]] || die_env "--source ace の --id は ACE- で始めてください: ${id:-（空）}" ;;
      obs) [[ "$id" == OBS-?* ]] || die_env "--source obs の --id は OBS- で始めてください: ${id:-（空）}" ;;
      *) die_env "--source は ace か obs です: ${source:-（空）}" ;;
    esac
    for v in ${ids[@]+"${ids[@]}"}; do [[ "$v" == "${id%%-*}"-?* ]] || die_env "--id の接頭辞が揃っていません: $v"; done
    [[ -n "$summary" ]] || die_env "--summary が空です"
    [[ -z "$add_type" || "$add_type" =~ ^[a-z][a-z-]*$ ]] || die_env "--type は英小文字の commit type です: $add_type"
    [[ -z "$origin_pr" || -z "$origin_issue" ]] || die_env "--pr と --issue は併用できません"
    # default branch の鮮度（直 push の前提）を stage より前に確かめる
    assert_default_branch_fresh
    # 既存の保留が古ければ（中断した別セッションの残り）今回の追記を足さない
    if [[ -s "$pending" ]]; then
      stale="$(pending_stale_reason)"
      [[ -z "$stale" ]] || die_stop "${stale} — 古い保留へ今回の追記を混ぜないため add しない。knowledge-commit.sh status で確かめ、今回のものなら commit --force で先に確定、古いものなら discard してから add し直す"
    fi
    for v in "$id" "$summary" "$category"; do
      ! has_bad_chars "$v" || die_env "ID・要約・カテゴリにタブ・改行は使えません"
    done
    [[ ${#paths[@]} -gt 0 ]] || die_env "-- の後に書いたファイルのパスを 1 つ以上渡してください"
    rel_paths=()
    for p in "${paths[@]}"; do
      ! has_bad_chars "$p" || die_env "パスにタブ・改行は使えません"
      [[ -e "$p" ]] || die_env "パスが存在しません: $p"
      # リポジトリ内かどうかと相対位置は git に出させる。cwd を起点に cd -P + pwd -P した文字列を
      # リポジトリのルートと前方一致で比べると、Windows の Git Bash（MSYS）の mount 配下（%TEMP% は
      # /tmp）では同じ場所が 2 つの名前を持ち、入ってきた経路によって「外」と判定された（Issue `#2032`）
      p_dir="$(dirname -- "$p")"
      # 1 回の起動で 3 行を取る（Windows はプロセス起動が遅い）。--is-inside-work-tree も見るのは、GIT_DIR と
      # GIT_WORK_TREE を export した環境では、作業ツリーの外でも --show-toplevel が GIT_WORK_TREE を返すため
      p_info="$(git -C "$p_dir" rev-parse --is-inside-work-tree --show-toplevel --show-prefix 2>/dev/null)" \
        || die_env "パスがリポジトリの外です（git の作業ツリーに無い）: ${p}"
      # ルート直下では prefix 行が空で、$() が末尾の空行を落とす。here-string は末尾に改行を足すので 3 回 read で受ける
      p_inside="" p_top="" p_prefix=""
      { IFS= read -r p_inside; IFS= read -r p_top; IFS= read -r p_prefix || :; } <<<"$p_info"
      # linked worktree・submodule・入れ子のリポジトリは、物理的にはこの checkout の中にあっても別の作業ツリー
      [[ "$p_inside" == true && "$p_top" == "$repo_top" ]] \
        || die_env "パスがリポジトリの外です: ${p}（パスの作業ツリー: ${p_top:-なし} / このリポジトリ: ${repo_top}）"
      rel_paths+=("${p_prefix}$(basename -- "$p")")
    done
    # stage と保留記録より前に、stage 対象の PLAYBOOK.md の Changelog「#### カウンター更新」配下の Helpful +1 行が
    # Jev の契約の形（1 行 1 ID。lib/playbook-changelog-functions.sh）かを見る。契約外の行はここで止めないと、
    # 全件ゲート（tests/jev-adapter H22）まで届かず、リリースの 1 周（約 10 分 + 再実行）を払う（Issue `#2107`）。
    # 判定不能（## Changelog が無い・行が 1 件も読めない）も素通しにしない — parseChangelog が exit 2 にする入力
    # Expand explicitly requested directories with a checked NUL-delimited Git listing.
    history_paths=()
    for p in "${rel_paths[@]}"; do
      if [[ -d "$repo_root/$p" ]]; then
        history_list="$(mktemp "${TMPDIR:-/tmp}/ff-knowledge-paths.XXXXXX")" || die_env "履歴の対象一覧を作れません"
        if ! ff_git_literal "$repo_root" ls-files -c -o --exclude-standard -z -- "$p" >"$history_list"; then
          rm -f -- "$history_list"
          die_env "履歴の対象一覧を取得できません: $p"
        fi
        history_bad=0
        while IFS= read -r -d '' history_item; do
          if [[ ! -e "$repo_root/$history_item" ]]; then
            rm -f -- "$history_list"
            die_env "展開した対象パスが存在しません: $history_item"
          fi
          if has_bad_chars "$history_item"; then history_bad=1; break; fi
          history_paths+=("$history_item")
        done <"$history_list"
        rm -f -- "$history_list" || die_env "履歴の対象一覧を回収できません"
        [[ "$history_bad" -eq 0 ]] || die_env "履歴の対象パスに制御文字があります"
      else
        history_paths+=("$p")
      fi
    done
    [[ -n "${history_paths[0]+set}" ]] || die_env "明示対象からファイルを取得できません"
    history_books=()
    for p in ${history_paths[@]+"${history_paths[@]}"}; do
      history_book=""
      case "${p##*/}" in
        PLAYBOOK.md) history_book="$repo_root/$p" ;;
        CHANGELOG.md)
          if ! history_book="$(ff_playbook_changelog_book "$repo_root/$p")"; then die_env "$history_book"; fi ;;
      esac
      [[ -n "$history_book" ]] || continue
      history_seen=0
      for history_prior in ${history_books[@]+"${history_books[@]}"}; do
        [[ "$history_prior" != "$history_book" ]] || history_seen=1
      done
      [[ "$history_seen" -eq 0 ]] || continue
      history_books+=("$history_book")
      if ! history_selected="$(ff_playbook_changelog_select "$history_book" "$repo_root")"; then die_env "$history_selected"; fi
      history_prefix="$(git -C "${history_selected%/*}" rev-parse --show-prefix)" || die_env "履歴のリポジトリ位置を確認できません"
      history_rel="${history_prefix}${history_selected##*/}"
      history_changed=0; history_rc=0
      ff_git_literal "$repo_root" diff --quiet HEAD -- "$history_rel" || history_rc=$?
      case "$history_rc" in 0) ;; 1) history_changed=1 ;; *) die_env "履歴の差分を確認できません: $history_rel" ;; esac
      history_rc=0; ff_git_literal "$repo_root" ls-files --error-unmatch -- "$history_rel" >/dev/null 2>&1 || history_rc=$?
      case "$history_rc" in 0) ;; 1) history_changed=1 ;; *) die_env "履歴の追跡状態を確認できません: $history_rel" ;; esac
      if [[ "$history_changed" -eq 1 ]]; then
        history_explicit=0
        for history_arg in "${history_paths[@]}"; do
          if [[ "$history_arg" == "$history_rel" ]]; then history_explicit=1; fi
        done
        [[ "$history_explicit" -eq 1 ]] || die_env "変更済み Changelog を明示対象へ追加してください: ${history_rel}（探索だけではstageしません）"
      fi
      playbook_rc=0
      playbook_out="$(ff_playbook_changelog_helpful_check "$history_book" "$repo_root")" || playbook_rc=$?
      if [[ "$playbook_rc" -eq 0 ]]; then continue; fi
      if [[ "$playbook_rc" -eq 1 ]]; then
        echo "✗ Changelog に Helpful +1 を含むのに契約の形で読めない行があります（stage も保留記録も作っていません）:" >&2
        echo "$playbook_out" >&2
        echo "  1 行 1 ID・増分・理由の契約を確認してから add し直してください。" >&2
        exit 1
      fi
      die_env "Changelog を判定できません: ${playbook_out}（stage も保留記録も作っていません）"
    done
    # Use the checked expansion for staging and blob records as well as validation.
    rel_paths=("${history_paths[@]}")
    # stage と保留記録より前に、この add の後で commit が作る件名を commit-msg hook へ通す（通らない件名の
    # 保留を作らない）。既存の保留（同じ source と ID は 1 件）と、add で記録済みの commit type を合わせる
    prospective="$( { [[ ! -s "$pending" ]] || awk -F '\t' '$1=="E"' "$pending"; printf 'E\t%s\t%s\t%s\t%s\n' "$source" "$id" "$summary" "$category"; } \
      | awk -F '\t' '!seen[$2 FS $3]++')"
    prospective_type="$add_type"
    [[ -n "$prospective_type" || ! -s "$pending" ]] || prospective_type="$(awk -F '\t' '$1=="T" { t = $2 } END { print t }' "$pending")"
    prospective_issue=""
    [[ ! -s "$pending" ]] || prospective_issue="$(awk -F '\t' '$1=="I" { print $2; exit }' "$pending")"
    [[ -z "$origin_issue" || -z "$prospective_issue" || "$origin_issue" == "$prospective_issue" ]] \
      || die_stop "--issue が保留中の Issue #${prospective_issue} と一致しません"
    compose_message "$prospective" "${prospective_type:-knowledge}" "$prospective_issue"
    commit_msg_dry_run "$msg_subject" "$msg_body" \
      "件名の Issue/type を解決できないか、候補を hook が拒否しました。保留記録は作っていません（discard は不要。finish.sh の --claim 経由では文書と claim の stage は残る）。規約を確認し add --type <type> で再実行するか、書いたパスへ固定した git commit -m <規約どおりの件名> -- <書いたパス> で手でコミットしてください" "$prospective_issue"
    ff_git_literal "$repo_root" add -- "${rel_paths[@]}" || die_stop "stage できません: ${rel_paths[*]}"
    if [[ ! -s "$pending" ]]; then
      printf 'M\t%s\t%s\t%s\n' "$(current_branch)" "$(git -C "$repo_root" rev-parse HEAD)" "$(date +%s)" >"$pending" \
        || die_stop "保留記録へ書けません: $pending"
    fi
    if [[ -f "$pending" ]] && LC_ALL=C awk -F '\t' -v s="$source" -v i="$id" '$1=="E" && $2==s && $3==i {f=1} END{exit !f}' "$pending"; then
      echo "ℹ 同じエントリは記録済みです（${source} ${id}）。未記録のパスだけを足します"
    else
      printf 'E\t%s\t%s\t%s\t%s\n' "$source" "$id" "$summary" "$category" >>"$pending" \
        || die_stop "保留記録へ書けません: $pending"
    fi
    for p in "${rel_paths[@]}"; do
      h="$(git -C "$repo_root" hash-object -- "$p")" || die_stop "内容の hash を取れません: $p"
      # 同じパスの再 add は hash を今の内容へ更新する（最後に add した内容を commit する）
      LC_ALL=C awk -F '\t' -v p="$p" 'BEGIN { OFS = FS } !($1 == "P" && $2 == p)' "$pending" >"$pending.tmp" && mv "$pending.tmp" "$pending" \
        || die_stop "保留記録へ書けません: $pending"
      printf 'P\t%s\t%s\n' "$p" "$h" >>"$pending" || die_stop "保留記録へ書けません: $pending"
    done
    # 自動解決した type/Issue も保存し、合流・gh 障害時の commit で失わない。
    [[ "$subject_type" == "${prospective_type:-knowledge}" ]] || add_type="$subject_type"
    if [[ -n "$subject_issue" ]]; then
      awk -F '\t' '$1 != "I"' "$pending" >"$pending.tmp" && mv "$pending.tmp" "$pending" && printf 'I\t%s\n' "$subject_issue" >>"$pending" \
        || die_stop "保留記録へ書けません: $pending"
    fi
    if [[ -n "$add_type" ]]; then
      awk -F '\t' '$1 != "T"' "$pending" >"$pending.tmp" && mv "$pending.tmp" "$pending" && printf 'T\t%s\n' "$add_type" >>"$pending" \
        || die_stop "保留記録へ書けません: $pending"
    fi
    echo "KNOWLEDGE_PENDING=$(entry_count)"
    # hook でドライランした回だけ、hook 通過後の件名（commit が作る件名の見込み）を出す（hook の無い回の出力は従来どおり）
    [[ -z "$dry_run_subject" ]] || echo "KNOWLEDGE_SUBJECT=${dry_run_subject}"
    ;;

  freshness)
    # add の先頭と同じ鮮度検査だけを行う（add の前に claim 等を stage する呼び出し側が、副作用の前に確かめる）
    [[ $# -eq 0 ]] || usage
    assert_default_branch_fresh
    echo "KNOWLEDGE_FRESHNESS=ok"
    ;;

  status)
    [[ $# -eq 0 ]] || usage
    if [[ ! -s "$pending" ]]; then
      echo "KNOWLEDGE_PENDING=0"
    else
      echo "KNOWLEDGE_PENDING=$(entry_count)"
      echo "KNOWLEDGE_PENDING_BRANCH=$(meta_field 2)"
      echo "KNOWLEDGE_PENDING_BASE=$(meta_field 3)"
      awk -F '\t' '$1=="E" { print "  " $2 " " $3 " " $4 }' "$pending"
    fi
    # まとめるモードの書き込み中（target の記録がある）回だけ、書き込み先を足す（記録が無ければ出力は従来どおり）
    st_rc=0; ff_kd_state_read "$repo_root" || st_rc=$?
    case "$st_rc" in
      0) echo "KNOWLEDGE_DELIVERY=batch"
         echo "KNOWLEDGE_TARGET=${KD_ST_STAGING}"
         echo "KNOWLEDGE_START=${KD_ST_START}"
         echo "KNOWLEDGE_RESTORE=${KD_ST_RESTORE:-${KD_ST_ORIGIN}}" ;;
      1) ;;
      *) die_env "書き込み先の記録（$(ff_kd_state_path "$repo_root")）を読めない — discard で消してから target をやり直す" ;;
    esac
    ;;

  discard)
    [[ $# -eq 0 ]] || usage
    n=0
    [[ ! -s "$pending" ]] || n="$(entry_count)"
    if [[ -s "$pending" ]]; then
      echo "捨てる保留のパス（stage は残る。要らなければ git restore --staged -- <path> で外す）:"
      awk -F '\t' '$1=="P" { print "  " $2 }' "$pending"
    fi
    rm -f "$pending" || die_stop "保留記録を消せません: $pending"
    echo "KNOWLEDGE_DISCARDED=$n"
    # まとめるモードの書き込み先の記録も消す（HEAD は動かさない。元のブランチへ戻るのは呼び出し側）
    st_rc=0; ff_kd_state_read "$repo_root" || st_rc=$?
    if [[ "$st_rc" -ne 1 ]]; then
      ff_kd_state_clear "$repo_root" || die_stop "書き込み先の記録を消せません: $(ff_kd_state_path "$repo_root")"
      echo "KNOWLEDGE_TARGET_CLEARED=1"
      if [[ -n "${KD_ST_RESTORE:-}" ]]; then
        echo "元のブランチへ戻る: git switch ${KD_ST_RESTORE}（stage 済みの追記があれば先に退避する）"
      elif [[ -n "${KD_ST_ORIGIN:-}" ]]; then
        echo "元の HEAD へ戻る: git switch --detach ${KD_ST_ORIGIN}（stage 済みの追記があれば先に退避する）"
      fi
    fi
    ;;

  commit)
    type=""
    force=0
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --github-input) [[ $# -ge 2 ]] || usage; [[ -n "$2" ]] || die_env "--github-input requires a non-empty index path"; github_input="$2"; shift 2 ;;
        --type) [[ $# -ge 2 ]] || usage; type="$2"; shift 2 ;;
        --pr) [[ $# -ge 2 ]] || usage; [[ "$2" =~ ^[1-9][0-9]*$ ]] || die_env "--pr は 1 以上の PR 番号です: $2"; origin_pr="$2"; shift 2 ;;
        --issue) [[ $# -ge 2 ]] || usage; [[ "$2" =~ ^[1-9][0-9]*$ ]] || die_env "--issue は 1 以上の Issue 番号です: $2"; origin_issue="$2"; shift 2 ;;
        --force) force=1; shift ;;
        *) echo "✗ 不明な引数: $1" >&2; usage ;;
      esac
    done
    [[ -z "$type" || "$type" =~ ^[a-z][a-z-]*$ ]] || die_env "--type は英小文字の commit type です: $type"
    [[ -z "$origin_pr" || -z "$origin_issue" ]] || die_env "--pr と --issue は併用できません"
    if [[ ! -s "$pending" ]]; then
      echo "KNOWLEDGE_COMMIT=none"
      echo "KNOWLEDGE_ENTRIES=0"
      exit 0
    fi
    # 保留記録の破損（不明な行種別・欠けた列）は黙って読み飛ばさない。
    bad="$(awk -F '\t' '!(($1=="M" && NR==1 && NF==4) || ($1=="E" && NF==5) || ($1=="P" && NF==3) || ($1=="T" && NF==2) || ($1=="I" && NF==2 && $2 ~ /^[1-9][0-9]*$/)) {print NR}' "$pending")"
    [[ -z "$bad" ]] || die_stop "保留記録に解釈できない行があります（行: $(printf '%s' "$bad" | tr '\n' ' ')）: $pending"
    # エントリは ace → obs の順、同じ source の中は add の順に並べる。
    entries="$(awk -F '\t' '$1=="E" && $2=="ace"' "$pending"; awk -F '\t' '$1=="E" && $2=="obs"' "$pending")"
    count="$(entry_count)"
    [[ "$count" -gt 0 ]] || die_stop "保留記録にエントリが無くパスだけがあります: $pending"
    # 鮮度: 別ブランチ・別の基点・古い保留を今回の追記と誤って 1 コミットへ畳まない
    if [[ "$force" -eq 0 ]]; then
      stale="$(pending_stale_reason)"
      [[ -z "$stale" ]] || die_stop "${stale} — 中断した別セッションの追記を混ぜないため commit しない。knowledge-commit.sh status で内容を確かめ、今回のものなら commit --force、古いものなら discard する（保留記録は残してある）"
    fi
    commit_paths=()
    while IFS= read -r p; do
      [[ -n "$p" ]] && commit_paths+=("$p")
    done < <(awk -F '\t' '$1=="P" {print $2}' "$pending")
    [[ ${#commit_paths[@]} -gt 0 ]] || die_stop "保留記録にパスがありません: $pending"
    # add の後に同じファイルへ入った別の編集を吸い込まない（作業ツリーの内容が add 時の hash と一致すること）
    while IFS=$'\t' read -r _ p h; do
      [[ -n "$p" ]] || continue
      [[ -f "$repo_root/$p" && "$(git -C "$repo_root" hash-object -- "$p")" == "$h" ]] \
        || die_stop "add の後に ${p} の内容が変わった — 別の編集を commit へ混ぜないため止める。git diff で確かめ、含めるなら同じ add をやり直す（保留記録は残してある）"
    done < <(awk -F '\t' '$1=="P"' "$pending")
    # knowledge の直 push は全件ゲートを通らない（ADR-063）。記録した Markdown を、全件ゲートの
    # markdownlint suite と同じ設定・同じ実行ファイルで commit の前に検査し、書式違反を統合ブランチへ
    # 送らない（Issue `#2671`）。全件ゲートで markdownlint を回さないリポジトリ（導入先・公開リポジトリ）は
    # 対象外で、振る舞いも出力も従来どおり
    lint_rc=0
    ff_markdownlint_check_paths "$repo_root" "${commit_paths[@]}" || lint_rc=$?
    case "$lint_rc" in
      0) ;;
      1) die_stop "記録した Markdown に markdownlint の違反がある — 直してから同じ add をやり直し、commit を再実行する（保留記録は残してある）" ;;
      *) die_env "記録した Markdown を markdownlint で検査できない（未検査）— 違反なしとは扱わず commit しない。上の復帰手段を済ませてから commit を再実行する（保留記録は残してある）" ;;
    esac
    if [[ -z "$type" ]]; then
      type="$(awk -F '\t' '$1=="T" { t = $2 } END { print t }' "$pending")"
      type="${type:-knowledge}"
    fi
    issue="$(awk -F '\t' '$1=="I" { print $2; exit }' "$pending")"
    [[ -z "$origin_issue" || -z "$issue" || "$origin_issue" == "$issue" ]] \
      || die_stop "--issue が保留中の Issue #${issue} と一致しません"
    compose_message "$entries" "$type" "$issue"
    subject="$msg_subject" body="$msg_body"
    commit_msg_dry_run "$subject" "$body" \
      "件名の Issue/type を解決できないか、候補を hook が拒否しました。保留記録は残してあります。規約を確認し commit --type <type> で再実行するか、discard してから記録したパスへ固定した git commit -m <規約どおりの件名> -- <記録したパス> で手でコミットしてください" "$issue"
    # 候補の件名を短縮した回は、要約を残した本文も一緒に替わる
    subject="$msg_subject" body="$msg_body"
    ff_commit_identity_check "$repo_root" || exit 1
    msg_args=(-m "$subject")
    [[ -z "$body" ]] || msg_args+=(-m "$body")
    before_head="$(git -C "$repo_root" rev-parse -q --verify HEAD)" || before_head=""
    if ! ff_git_literal "$repo_root" commit "${msg_args[@]}" -- "${commit_paths[@]}"; then
      die_stop "commit に失敗しました（保留記録は残してあります。原因を直して commit を再実行してください）"
    fi
    sha="$(git -C "$repo_root" rev-parse HEAD)" || die_stop "commit 後の HEAD を解決できません。push しないでください"
    # post-commit フックが別のコミットを積むと HEAD は knowledge コミットではない。commit 前の HEAD を
    # 親に持つコミット（ancestry-path の先頭）を knowledge コミットとして照合する
    if [[ -n "$before_head" && "$(git -C "$repo_root" rev-parse -q --verify "${sha}^")" != "$before_head" ]]; then
      sha="$(git -C "$repo_root" rev-list --reverse --ancestry-path "${before_head}..${sha}" | awk 'NR == 1')"
      [[ -n "$sha" ]] || die_stop "commit 後の HEAD が commit 前の HEAD（${before_head}）の子孫ではありません。push しないでください。git log ${before_head}..HEAD で確かめてください（保留記録は残してあります）"
    fi
    # できたコミットに記録したパス以外が入っていないかを読み戻す。commit 前フックが一時索引へ
    # 別のファイルを足す導入先がある（Issue `#2494`）。入っていたら（照合できないときも）この
    # コミットを取り消して止める。混入したコミットがブランチに残らないので、後から push / pr を
    # 呼んでも送られない。`git commit -- <path>` のフックが足すのは一時索引だけなので、HEAD を
    # commit 前へ戻しても索引と作業ツリーは変わらない。取り消すのは HEAD がまだこのコミットで、
    # 親が commit 前の HEAD のときだけ（post-commit フックが積んだ等は手で確かめさせる）
    undo_commit() { # <理由> <再実行の前にすること>
      if [[ -n "$before_head" && "$(git -C "$repo_root" rev-parse -q --verify HEAD)" == "$sha" \
        && "$(git -C "$repo_root" rev-parse -q --verify "${sha}^")" == "$before_head" ]] \
        && git -C "$repo_root" reset -q --soft "$before_head"; then
        die_stop "$1 — コミット ${sha} は取り消しました（HEAD を commit 前へ戻した。索引と作業ツリーは変えていない。保留記録は残してあります）。$2"
      fi
      die_stop "$1 — コミット ${sha} を自動では取り消せませんでした。push しないでください。git log と git show --stat ${sha} で確かめ、手で取り消してから $2"
    }
    tree_list="$(mktemp "${git_dir}/ff-knowledge-tree.XXXXXX")" || undo_commit "コミット ${sha} の中身を照合できません（一時ファイルを作れない）" "原因を直して commit を再実行してください"
    if ! git -C "$repo_root" diff-tree --no-commit-id --name-only -r --root -z "$sha" >"$tree_list"; then
      rm -f "$tree_list"
      undo_commit "コミット ${sha} の中身を照合できません" "原因を直して commit を再実行してください"
    fi
    extra=()
    while IFS= read -r -d '' f; do
      in_record=0
      for p in "${commit_paths[@]}"; do [[ "$f" != "$p" ]] || { in_record=1; break; }; done
      [[ "$in_record" -eq 1 ]] || extra+=("$f")
    done <"$tree_list"
    rm -f "$tree_list"
    if [[ ${#extra[@]} -gt 0 ]]; then
      echo "KNOWLEDGE_COMMIT=scope-mismatch"
      undo_commit "コミットに記録外のパスが入りました: ${extra[*]}（commit 前フック — lint-staged など — が索引へ足した可能性が高い）" \
        "フックの設定を直すか、記録外のパスを退避してから（例: git stash push --include-untracked -- <記録外のパス>。未追跡のファイルも退避できる）commit を再実行してください。フックが記録したパスを書き換えていたら、add からやり直してください"
    fi
    rm -f "$pending" || die_stop "commit は完了しましたが保留記録を消せません（二重コミットを防ぐため手で消してください）: $pending"
    ff_session_ace_record_commit "$repo_root" "$sha" "$entries" || true
    # hook（prepare-commit-msg 等）が書き換えた後の、実際に commit された件名を出す
    committed_subject="$(git -C "$repo_root" log -1 --format=%s "$sha" 2>/dev/null)" || committed_subject=""
    echo "KNOWLEDGE_COMMIT=$sha"
    echo "KNOWLEDGE_SUBJECT=${committed_subject:-$subject}"
    echo "KNOWLEDGE_ENTRIES=$count"
    ;;

  -h|--help) usage ;;
  *) echo "✗ 不明なサブコマンド: $cmd" >&2; usage ;;
esac
