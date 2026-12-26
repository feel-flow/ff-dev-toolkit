#!/usr/bin/env bash
#
# check-merge-freshness.sh — 「リモート先端 == ゲート実測対象」をマージ直前に照合する
#
# 使い方:
# --- usage:start ---
#   check-merge-freshness.sh --remote-head <SHA40> [--measured <SHA40>] [--base <SHA40>]
#                            [--record <パス> [--record-from-other-checkout]]
#                            [--checks passed|none] [--fetch] [--remote <名前>]
#   check-merge-freshness.sh --print-record [--record <パス>]
#
#   --remote-head  マージ対象 PR の先端（`gh pr view --json headRefOid --jq .headRefOid`）
#   --measured     実測対象のコミット。省略時は record-gate-head.sh が書いた記録から読む。
#                  **これは自己申告であり、記録経路の汚れ検査を通らない。** 判定不能に
#                  当たったからといって、この引数で緑に付け替えないこと（実在しない SHA は
#                  一致経路で弾くが、「汚れた木で測ったのに clean と申告する」は防げない）
#   --record       記録ファイルのパス（既定は record-gate-head.sh --print-path と同じ）
#   --record-from-other-checkout
#                  --record の記録は別の checkout（WSL の clone など）で測ったものだと宣言する。
#                  記録の BRANCH と現在のブランチの照合だけを外し、一致は「COMMIT == --remote-head・
#                  STATUS=pass（か、赤の回し直しで合格がそろった記録）・DIRTY=no・そのコミットが
#                  手元に実在」のときだけ。記録が読めなければ
#                  検査不成立（exit 3）。--record を伴わない宣言・--measured / --print-record との併用も検査不成立
#   --fetch        関係の分類前に `git fetch <remote>` を行う（リモートのコミットが
#                  手元に無いと ancestor / divergent を区別できないため）
#   --remote       fetch 先のリモート名（既定 origin）
#   --base         現在の PR の base（`baseRefOid`）。省略した回は被覆の印を一致と扱わない。
#                  40 桁の小文字 16 進でない値は検査不成立（exit 3）。`COVERS_DIFF` がこの値と
#                  同じ 40 桁のときだけ、部分実行の理由に「導入先の判定で差分を覆っている」
#                  を添え、`DIFF_COVERED=yes` を出す。終了コードは 2 のまま（全件緑へ昇格しない）
#   --checks       PR の checks 状態（`passed` または `none`）。鮮度赤だけの回の `ACTION` 分岐に使う。
#                  `none` のときは部分再実行ではマージの根拠にならないため、通常 PR と同じモードで
#                  通しを 1 回回し直す案内を返す。省略時は `passed` 相当（従来互換）。未知の値は exit 3
#   --print-record 照合せず、記録の中身（ゲート名・モード・結果・時刻）を出力する。
#                  一致時の無出力を崩さずに、報告へ実測の素性を載せるための入口
# --- usage:end ---
#
# 記録の **MODE で合否を分けない**（高速モードの記録でも一致なら exit 0）。全件実行が
# 要るのは公開同期の定期実行点（毎回全件。ADR-086）であって、マージのたびではない。ここで
# モードを合否に混ぜると、この検査が実行モードの方針を二重に持つことになる。代わりに
# `--print-record` でモードを報告へ回し、「93/93」と過大に述べない材料にする。
#
# **部分実行の判別も MODE ではなく `STATUS=partial` で行う**（同上の契約をそのまま維持
# する）。MODE は自由文字列で allowlist を持たないため、`MODE=explicit` を判定に使うと
# 「未知の MODE は全件扱い」という fail-open が入口として残る。加えて記録先は checkout の
# git dir 配下だが照合器はインストール済みプラグイン側でありうる（記録器 = 新 /
# 照合器 = 旧 が常態）ので、`STATUS=pass` のまま新キーで部分性を表すと、旧照合器は
# その行を読み飛ばして部分記録を全件緑として通す。`partial` は旧照合器の STATUS
# allowlist の `*)` に落ちるので、知らない版に食わせても判定不能にしかならない。
# **「MODE で判定すれば単純」と後から畳まないこと。** 単純になるのと引き換えに、
# この検査が塞いでいる false green の入口が 2 つ開く。
#
# MODE を見るのは 1 か所だけ。赤の検査だけを回し直して全部の合格がそろった記録（`STATUS=partial` と
# `RERUN_SUITES`。Issue `#3394`）は、`MODE` が `fast` か `full` のときだけ pass と同じに扱う。変更ベースの
# 回し直しは従来どおり部分実行として `COVERS_DIFF` で読む — exit 0 にすると、1 回で緑だった
# 変更ベースより強い扱いになる。`MODE` の未知の値は部分実行のまま（fail-closed）。
#
# 守っている窓:
#   ローカルで回したゲートの結果は**特定コミットに対する実測**である。実測とマージの
#   あいだにリモートが進んでいると、squash merge は未実測のコミットまで畳み込み、
#   ゲートを回した意味が消える。実測では、cloud セッションが作った PR をローカルで
#   引き取って作業しているあいだに、同じセッションが同じブランチへ別方向の修正を
#   push していた（気付いたのは push が non-fast-forward で拒否されたとき）。
#
#   `gh pr merge --match-head-commit` が守るのは **AC 照合の後に追加 push された内容**で、
#   照合より前にリモートが進んでいた場合は守らない（`headRefOid` はそのドリフトの
#   後に読まれるため、既に進んだ先端がそのまま「照合済み」として通る）。本検査は
#   その手前、**実測とリモート先端のあいだ**を見る。両者は別の窓を塞ぐ。
#
# 比較の材料をどこから取るか:
#   リモート先端は **API の値（`gh pr view --json headRefOid`）を渡すこと**。
#   `git fetch` + `git rev-parse origin/<branch>` を比較の材料にしてはいけない —
#   remote-tracking ref は前回 fetch 時点のスナップショットで、fetch を忘れた回や
#   fetch が失敗した回に「古い先端 == 古い実測対象」で一致してしまい、この検査が
#   いちばん守りたい経路で fail-open する。fetch はあくまで**関係の分類**に使う。
#
# 終了コード（呼び出し側の扱いを分けるため 判定不能 と 検査不成立 を区別する）:
#   0 = 一致（実測対象 == リモート先端）。**無出力**でマージへ進む
#   1 = 不一致。マージを止め、取り込んで測り直す
#   2 = 判定不能（記録が無い / 別ブランチの記録 / 汚れた木で測った / **部分実行の記録である** /
#       記録の内容を信頼できない）。マージは止めないが、「実測対象を特定できないため
#       マージ前の再実行を推奨」と **完了報告へ明示する**。静かに素通りさせないことが
#       この終了コードの役割。`--record-from-other-checkout` で明示した記録だけは
#       「別ブランチの記録」をこの理由に数えない（それ以外の理由は同じ）
#
#       部分実行（`STATUS=partial`。赤の回し直しで全部の合格がそろった記録を除く）は
#       「リモート先端 == 実測対象」が成り立っていても判定不能へ倒す。名指しした suite しか
#       回っていない記録を全件緑へ昇格させないためであって、その記録が信用できないという
#       意味ではない。だから REASON は
#       **何を検証したのか**（`SUITES=` の中身・ゲート名・実測時刻）を名指しし、
#       ACTION は「その範囲で差分の意味を検査できているならマージしてよい」と述べる
#       — 毎回同じ黄色い警告を出すだけのゲートは、そのうち読まれなくなる。
#       `COVERS_DIFF` が `--base` と一致する回も exit 2 のまま、REASON に
#       「導入先の判定で差分を覆っている」を足して `DIFF_COVERED=yes` を出す。
#       印が無い、`--base` を渡さない、base が違う、のいずれも従来の部分実行の文言のまま。
#
#       `STATUS=unverified` は環境起因で未確認の記録。head が一致するときは exit 2 で
#       REASON を「環境起因で未確認: <ステップ>」にし、ACTION は環境を直すか PR 本文に
#       記録して判断する、と述べる（「再実行」は案内しない）。head が違うときは
#       pass の不一致と同じく exit 1 で止まる。全件緑へは昇格しない。
#
#       旧版のインストールへ `STATUS=partial` の記録を食わせると、STATUS allowlist の
#       `*)` に落ちて「記録のゲート結果を解釈できません」という文言で exit 2 を返す。
#       **判定（判定不能）は正しく、文言だけが不正確**である（バグ報告として立てる前に
#       照合器の版を確認すること）。判別子を STATUS へ置いたのは、まさにこの
#       「知らない版でも構造的に昇格できない」性質を取るためである
#   3 = 検査不成立（使い方の誤り・git 不在・SHA 形式不正・`--record-from-other-checkout` で
#       渡した記録を読めない）。停止する
#
#   2 で止めないのは、記録の仕組みを持たないプロジェクトでは判定不能が常態であり、
#   そこで無条件にマージを止めると検査ごと迂回されるため。見逃しのコストが高い窓
#   なので、**黙って緑を返さない**ことを最低線として守る。
#
# 出力（照合モード。`--print-record` は下記のとおり別の契約を持つ）:
#   exit 0 … 無出力（常時ノイズにしない。一致は「何も言わない」で表す）
#   exit 1/2/3 … stdout へ `KEY=値` の機械可読行
#     FRESHNESS=MISMATCH|UNDETERMINED|ERROR
#     MEASURED=<SHA>      （分かる場合）
#     REMOTE=<SHA>        （分かる場合）
#     RELATION=ancestor|unpushed|divergent|unknown  （MISMATCH のとき）
#     REASON=<日本語>
#     ACTION=<日本語>
#
#   `--print-record` の契約:
#     exit 0 … 既知のキー（RECORD_VERSION / STATUS / COMMIT / BRANCH / DIRTY /
#              IGNORE_UNTRACKED_PATTERNS / IGNORED_UNTRACKED_COUNT / IGNORED_UNTRACKED / GATE / MODE /
#              SUITES / RESULT / RECORDED_AT / COVERS_DIFF / UNVERIFIED_STEPS / RERUN_SUITES）を
#              `KEY=値` で出力する。RERUN_SUITES は、1 回だけ回し直して合格した suite 名。
#              IGNORE_UNTRACKED_PATTERNS / IGNORED_UNTRACKED_COUNT / IGNORED_UNTRACKED は、汚れの
#              判定から外した未追跡ファイルのパターン・件数・パス（record-gate-head.sh の
#              FF_GATE_RECORD_IGNORE_UNTRACKED）で、照合には使わない
#     exit 2 … 記録が無い / 版を解釈できない / 既知のキーが 1 つも無い。
#              FRESHNESS=UNDETERMINED + REASON + ACTION を出す
#
# 実装上の制約:
#   - macOS 標準の bash 3.2 で動くこと（連想配列・`${var,,}` を使わない）
#   - `sed` の BRE で交替（バックスラッシュ + 縦棒）を使わない。BSD sed は交替として
#     解釈せず、一致 0 件のまま exit 0 になる（無音の破損）。分岐が要る走査は awk を使う
#   - 記録の読み取りに eval を使わない（記録ファイルは書き換え可能な入力である）

set -uo pipefail

# provenance の 1 行は、ガード block 内の basename allowlist で抑止している。本スクリプトは
# 「exit 0 は無出力」を契約にしており（一致は何も言わないことで表す）、起動時の情報行はその
# 契約を破る。停止の判定と案内は抑止されない。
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
ff_assert_script_plugin_root "${BASH_SOURCE[0]}" || exit 3
# ff-dev-toolkit-script-root-guard:end
# 中断コードが契約既定の 2 ではなく 3 なのは、本スクリプトの 2 が「判定不能（マージは
# 止めない）」だから。ガードの停止は検査不成立なので、停止を意味する 3 を使う。

REMOTE_HEAD=""
MEASURED=""
BASE_OID=""
RECORD_PATH=""
CHECKS_STATE=""
HAVE_CHECKS=0
DO_FETCH=0
PRINT_RECORD=0
REMOTE_NAME="origin"
# --record の記録が別の checkout で測ったものか（--record-from-other-checkout）。
# 立っているときだけブランチ照合を外す。外すのは明示した記録だけで、既定パスや
# FF_GATE_RECORD_FILE の記録には従来どおり掛ける（同じ checkout の古い記録を区別する
# 手段がブランチ名しか無いのはそちらの経路だから）。
OTHER_CHECKOUT=0
OTHER_CHECKOUT_NOTE=""

# 記録が部分実行（STATUS=partial）だったか。一致判定の**後**に見る（理由は下の
# 部分性の判定を参照）。--measured を明示した経路では記録を読まないので 0 のまま。
RECORD_PARTIAL=0
RECORD_UNVERIFIED=0
RECORD_SUITES=""
RECORD_MODE=""
RECORD_COVERS_DIFF=""
RECORD_UNVERIFIED_STEPS=""
RECORD_RERUN_SUITES=""

SELF="${BASH_SOURCE[0]}"
SCRIPT_DIR="$(cd "$(dirname "$SELF")" && pwd)"

usage_error() {
  printf 'FRESHNESS=ERROR\n'
  printf 'REASON=%s\n' "$*"
  printf 'ACTION=%s\n' "使い方: check-merge-freshness.sh --remote-head <SHA40> [--measured <SHA40>] [--base <SHA40>] [--record <パス> [--record-from-other-checkout]] [--checks passed|none] [--fetch]。検査は成立していないので一致として扱わないこと"
  exit 3
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --remote-head) [[ $# -ge 2 ]] || usage_error "--remote-head に値がありません"; REMOTE_HEAD="$2"; shift 2 ;;
    --measured)    [[ $# -ge 2 ]] || usage_error "--measured に値がありません"; MEASURED="$2"; shift 2 ;;
    --base)        [[ $# -ge 2 ]] || usage_error "--base に値がありません"; BASE_OID="$2"; shift 2 ;;
    --record)      [[ $# -ge 2 ]] || usage_error "--record に値がありません"; RECORD_PATH="$2"; shift 2 ;;
    --checks)
      [[ $# -ge 2 ]] || usage_error "--checks に値がありません"
      [[ "$HAVE_CHECKS" -eq 0 ]] || usage_error "--checks が複数回指定されています（${CHECKS_STATE} と ${2:-（空）}）"
      case "$2" in
        passed|none) CHECKS_STATE="$2"; HAVE_CHECKS=1 ;;
        *) usage_error "--checks は passed または none を指定してください（受領: ${2:-（空）}）" ;;
      esac
      shift 2 ;;
    --remote)      [[ $# -ge 2 ]] || usage_error "--remote に値がありません"; REMOTE_NAME="$2"; shift 2 ;;
    --fetch)       DO_FETCH=1; shift ;;
    --record-from-other-checkout) OTHER_CHECKOUT=1; shift ;;
    --print-record) PRINT_RECORD=1; shift ;;
    -h|--help)     sed -n '/^# --- usage:start/,/^# --- usage:end/p' "$SELF"; exit 0 ;;
    *) usage_error "不明な引数: $1" ;;
  esac
done

is_sha40() {
  case "$1" in
    *[!0-9a-f]*) return 1 ;;
    ????????????????????????????????????????) return 0 ;;
    *) return 1 ;;
  esac
}

# --print-record は照合を行わない読み出し専用の入口。報告に実測モードやゲート名を
# 載せるために使う（一致時の無出力を崩さずに、記録の中身を報告へ回す手段）。
# 照合しないので別 checkout の宣言は効きようがない。黙って捨てず、組み合わせごと拒否する
# （宣言が効いたと読み違えた呼び出し側を検査不成立で止める）。
if [[ "$PRINT_RECORD" -eq 1 && "$OTHER_CHECKOUT" -eq 1 ]]; then
  usage_error "--print-record と --record-from-other-checkout は併用できません（--print-record は照合せず、宣言は効きません。--print-record --record <パス> で読み出すこと）"
fi
if [[ "$PRINT_RECORD" -eq 1 && "$HAVE_CHECKS" -eq 1 ]]; then
  usage_error "--print-record と --checks は併用できません（--print-record は照合せず、--checks は効きません）"
fi
if [[ "$PRINT_RECORD" -eq 1 ]]; then
  command -v git >/dev/null 2>&1 || usage_error "git が見つかりません"
  if [[ -z "$RECORD_PATH" ]]; then
    RECORD_PATH="$(bash "${SCRIPT_DIR}/record-gate-head.sh" --print-path 2>/dev/null || true)"
  fi
  if [[ -z "$RECORD_PATH" || ! -f "$RECORD_PATH" ]]; then
    printf 'FRESHNESS=UNDETERMINED\n'
    printf 'REASON=%s\n' "実測対象の記録がありません: ${RECORD_PATH:-記録先を解決できません}"
    printf 'ACTION=%s\n' "実測対象を特定できないため、マージ前にゲートを再実行すること"
    exit 2
  fi
  # 読み出し口でも版を検証する。照合本体が v1 しか信じないのに読み出しだけ無検証だと、
  # 解釈できない記録の中身が「実測の素性」として報告へ載る。
  PR_VERSION="$(sed -n 's/^RECORD_VERSION=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  if [[ "$PR_VERSION" != "1" ]]; then
    printf 'FRESHNESS=UNDETERMINED\n'
    printf 'REASON=%s\n' "記録の形式を解釈できません（RECORD_VERSION=${PR_VERSION:-なし}）: ${RECORD_PATH}"
    printf 'ACTION=%s\n' "実測対象を特定できないため、マージ前にゲートを再実行すること"
    exit 2
  fi
  # 既知のキーだけを写す（記録に無関係な行が混ざっても報告へ流し込まない）。
  # `sed` の BRE で交替（バックスラッシュ + 縦棒）を使わない — BSD sed はこれを
  # 交替として解釈せず、**無出力のまま exit 0** になる（macOS が主対象なので致命的）。
  # IGNORE_UNTRACKED_PATTERNS / IGNORED_UNTRACKED_COUNT / IGNORED_UNTRACKED は、汚れの判定から
  # 外した未追跡ファイル（FF_GATE_RECORD_IGNORE_UNTRACKED。Issue `#3211`）。照合には使わず、
  # 報告に「何を外して DIRTY=no にしたか」を載せる材料として写す。
  RECORD_BODY="$(LC_ALL=C awk '/^(RECORD_VERSION|STATUS|COMMIT|BRANCH|DIRTY|IGNORE_UNTRACKED_PATTERNS|IGNORED_UNTRACKED_COUNT|IGNORED_UNTRACKED|GATE|MODE|SUITES|RESULT|RECORDED_AT|COVERS_DIFF|UNVERIFIED_STEPS|RERUN_SUITES)=/ { print }' "$RECORD_PATH")"
  if [[ -z "$RECORD_BODY" ]]; then
    printf 'FRESHNESS=UNDETERMINED\n'
    printf 'REASON=%s\n' "記録に既知のキーがありません: ${RECORD_PATH}"
    printf 'ACTION=%s\n' "実測対象を特定できないため、マージ前にゲートを再実行すること"
    exit 2
  fi
  printf '%s\n' "$RECORD_BODY"
  exit 0
fi

[[ -n "$REMOTE_HEAD" ]] || usage_error "--remote-head は必須です（gh pr view --json headRefOid の値）"
is_sha40 "$REMOTE_HEAD" \
  || usage_error "--remote-head は 40 桁の完全な SHA で渡してください（受領: ${REMOTE_HEAD}）"
if [[ -n "$MEASURED" ]]; then
  is_sha40 "$MEASURED" \
    || usage_error "--measured は 40 桁の完全な SHA で渡してください（受領: ${MEASURED}）"
fi
if [[ -n "$BASE_OID" ]]; then
  is_sha40 "$BASE_OID" \
    || usage_error "--base は 40 桁の完全な SHA で渡してください（受領: ${BASE_OID}）"
fi

# 別 checkout の宣言は「明示した記録ファイル」にだけ付く。--record が無いと、照合は既定パスか
# FF_GATE_RECORD_FILE の記録を読み、ブランチ照合を外してはいけない記録の照合を外すことになる。
# 存在しない・読めない記録は判定不能（exit 2）ではなく検査不成立にする — 明示した記録が
# 読めないのは入力の誤りで、判定不能の「記録が無い」は呼び出し側でマージコマンドの生成へ進む。
if [[ "$OTHER_CHECKOUT" -eq 1 ]]; then
  [[ -n "$RECORD_PATH" ]] \
    || usage_error "--record-from-other-checkout は --record <パス> と併せて渡してください（既定パス・FF_GATE_RECORD_FILE の記録にはブランチ照合を掛けたままにする）"
  [[ -z "$MEASURED" ]] \
    || usage_error "--record-from-other-checkout と --measured は併用できません（--measured は記録を読みません）"
  [[ -f "$RECORD_PATH" && -r "$RECORD_PATH" ]] \
    || usage_error "別 checkout の記録を読めません（存在しない・ファイルでない・読み取り権限が無い）: ${RECORD_PATH}"
  OTHER_CHECKOUT_NOTE="（別 checkout の記録: ${RECORD_PATH}）"
fi

command -v git >/dev/null 2>&1 || usage_error "git が見つかりません"

undetermined() { # <reason> <action>
  printf 'FRESHNESS=UNDETERMINED\n'
  # 実測対象が分かっている段階で落ちた場合は、それも報告へ残す（何を測ったのかが
  # 操作者の手元に残らないと、次の一手が「とりあえず再実行」しか無くなる）。
  [[ -z "$MEASURED" ]] || printf 'MEASURED=%s\n' "$MEASURED"
  printf 'REMOTE=%s\n' "$REMOTE_HEAD"
  # 別 checkout の記録なら、その出所を理由に添える（報告を読む人が、どの記録で
  # 判定不能になったのかを手元の記録と取り違えないため）。
  printf 'REASON=%s%s\n' "$1" "$OTHER_CHECKOUT_NOTE"
  printf 'ACTION=%s\n' "$2"
  exit 2
}

# ---- 実測対象の特定 ---------------------------------------------------------
# --measured が明示されていればそれを使う。無ければ記録から読む。
if [[ -z "$MEASURED" ]]; then
  if [[ -z "$RECORD_PATH" ]]; then
    # 失敗理由を捨てない。記録器の欠落・git リポジトリ外・bash の失敗がすべて空文字へ
    # 潰れると、REASON が原因を取り違えたまま「判定不能」を返し続ける。
    RESOLVE_ERR="$(bash "${SCRIPT_DIR}/record-gate-head.sh" --print-path 2>&1)" && RECORD_PATH="$RESOLVE_ERR" || RECORD_PATH=""
  fi
  [[ -n "$RECORD_PATH" ]] \
    || undetermined "実測対象の記録先を解決できません（${RESOLVE_ERR:-理由なし}）" \
                    "リポジトリ内でゲートを再実行するか、--measured で実測対象を明示すること"
  [[ -f "$RECORD_PATH" ]] \
    || undetermined "実測対象の記録がありません: ${RECORD_PATH}" \
                    "別の checkout で既にゲートを回している場合は、再実行せずに先に finish.sh precheck <PR番号> --gate-record <記録のパス>（直接呼ぶなら --record <パス> --record-from-other-checkout）で記録を渡して照合すること。使える記録が無い場合は実測対象を特定できないため、マージ前にゲートを再実行すること（記録はゲートの通過時に書かれる）"

  RECORD_VERSION="$(sed -n 's/^RECORD_VERSION=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  [[ "$RECORD_VERSION" == "1" ]] \
    || undetermined "記録の形式を解釈できません（RECORD_VERSION=${RECORD_VERSION:-なし}）: ${RECORD_PATH}" \
                    "実測対象を特定できないため、マージ前にゲートを再実行すること"

  RECORD_STATUS="$(sed -n 's/^STATUS=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_DIRTY="$(sed -n 's/^DIRTY=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_COMMIT="$(sed -n 's/^COMMIT=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_BRANCH="$(sed -n 's/^BRANCH=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_GATE="$(sed -n 's/^GATE=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_AT="$(sed -n 's/^RECORDED_AT=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  # 部分実行の報告材料。MODE を判定に使うのは、赤の回し直しの記録だけ（ヘッダ参照）。
  RECORD_SUITES="$(sed -n 's/^SUITES=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_MODE="$(sed -n 's/^MODE=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  # 行が無い旧記録は空。空と「印が無い」は同じ（被覆にも未確認の名指しにもしない）。
  RECORD_COVERS_DIFF="$(sed -n 's/^COVERS_DIFF=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_UNVERIFIED_STEPS="$(sed -n 's/^UNVERIFIED_STEPS=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  RECORD_RERUN_SUITES="$(sed -n 's/^RERUN_SUITES=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  # 赤が鮮度分類の suite だけで説明できた回の suite 名（run-all が書く。旧記録には行が無い）。
  # 案内の材料であって判定の根拠ではない — 一致・不一致の判定には使わない。
  RECORD_STALE_ONLY="$(sed -n 's/^STALE_ONLY_FAILED=//p' "$RECORD_PATH" 2>/dev/null | head -n 1)"
  if [[ "$OTHER_CHECKOUT" -eq 1 ]]; then
    OTHER_CHECKOUT_NOTE="（別 checkout の記録: ${RECORD_PATH} / 記録の BRANCH: ${RECORD_BRANCH:-なし}）"
  fi

  is_sha40 "${RECORD_COMMIT:-}" \
    || undetermined "記録のコミットが読めません（COMMIT=${RECORD_COMMIT:-なし}）: ${RECORD_PATH}" \
                    "実測対象を特定できないため、マージ前にゲートを再実行すること"

  # 汚れた木での実測は「どのコミットに対する実測でもない」。記録されたコミットと
  # リモート先端が一致していても、実際に測った内容はそのコミットではない。
  #
  # 判定は **`no` だけを許容**する allowlist にする。「`yes` でなければ clean」と書くと、
  # 欠落・空・未知の値を持つ壊れた記録が clean として通り、未実測のコミットが一致に
  # なる（この検査でいちばん避けたい false green）。
  # 赤い回のゲートは実測対象を**無効化**する。書かずに済ませると、同じコミットで
  # 前回通った記録がそのまま残り、照合は無出力の exit 0 を返す（「一度通った
  # コミット」が「いま通るコミット」に化ける）。ここも allowlist で受ける。
  #
  # `partial` は「通ったが名指しした一部だけ」。ここでは pass 相当に受けてフラグだけ
  # 立て、**コミット比較を通した後**で判定不能へ落とす（理由は下の部分性の判定）。
  case "$RECORD_STATUS" in
    pass) : ;;
    partial) RECORD_PARTIAL=1 ;;
    # unverified は pass と同じくコミット比較まで進める。ここで *) へ落とすと、
    # head が違う記録まで「解釈できません」（exit 2）になり、止めるべき不一致が
    # 判定不能へ格下げされる。
    unverified) RECORD_UNVERIFIED=1 ;;
    fail)
      # 赤がすべて base の先行（鮮度）で説明できた回は、ゲート全体を回し直さなくても
      # 取り込み後にその suite だけを名指しで回し直せば足りる（緑なら部分実行の記録になり、
      # 下の部分実行の判定と PR の checks で進める）。案内を分けないと、並行マージが続く間は
      # 全件ゲートを回し直すたびに同じ鮮度赤を踏み続ける（Issue `#1893` / OBS-083）。
      # 値は suite 名の文字集合だけを受ける — 読めない値・旧記録の空は従来の案内へ倒す
      # （鮮度扱いへ倒さない）。案内を出すのは、記録がリモート先端そのものを clean な木で
      # 測った回だけ。別コミット・汚れた木の赤から部分実行の経路へ誘導すると、そのコミット
      # 固有の変更が全件ゲートを一度も通らないまま進む。
      # 正規表現は変数に置く（`[[ =~ ]]` に空白を含む式を直書きすると bash の版で解釈が割れる）
      stale_only_re='^[A-Za-z0-9._-]+( [A-Za-z0-9._-]+)*$'
      if [[ "$RECORD_STALE_ONLY" =~ $stale_only_re \
            && "$RECORD_COMMIT" == "$REMOTE_HEAD" && "$RECORD_DIRTY" == "no" ]]; then
        if [[ "$CHECKS_STATE" == "none" ]]; then
          undetermined "直近のゲートの赤は base の先行による鮮度赤だけです（${RECORD_STALE_ONLY} / ${RECORD_GATE:-gate} / ${RECORD_AT:-時刻不明}）" \
                       "base を取り込み、この PR に checks は無いため取り込んだ HEAD で通常 PR と同じモードのゲート（${RECORD_GATE:-gate}、ff-dev-toolkit では FF_RUN_ALL_CHANGED=1）を通しで 1 回回し直すこと（全件モードへ上げない。赤だった suite の確認先: ${RECORD_STALE_ONLY}）。取り込んでも赤いままなら変更起因の赤"
        fi
        undetermined "直近のゲートの赤は base の先行による鮮度赤だけです（${RECORD_STALE_ONLY} / ${RECORD_GATE:-gate} / ${RECORD_AT:-時刻不明}）" \
                     "base を取り込み、赤だった suite だけを ${RECORD_GATE:-gate} へ verify.sh のパスで名指しして回し直すこと（${RECORD_STALE_ONLY}）。緑なら部分実行の記録になり、PR の checks が全件成功していればゲート全体を回し直さずに進める。取り込んでも赤いままなら変更起因の赤"
      fi
      undetermined "直近のゲートが失敗しています（${RECORD_GATE:-gate} / ${RECORD_AT:-時刻不明}）" \
                   "ゲートを通してから記録を更新すること"
      ;;
    *)
      undetermined "記録のゲート結果を解釈できません（STATUS=${RECORD_STATUS:-なし}）: ${RECORD_PATH}" \
                   "実測対象を特定できないため、マージ前にゲートを再実行すること"
      ;;
  esac

  case "$RECORD_DIRTY" in
    no) : ;;
    yes)
      undetermined "実測時に作業ツリーが汚れていました（${RECORD_GATE:-gate} / ${RECORD_AT:-時刻不明}）。記録されたコミットは実測対象を表しません" \
                   "コミットを確定させてからゲートを再実行すること"
      ;;
    *)
      undetermined "記録の作業ツリー状態を解釈できません（DIRTY=${RECORD_DIRTY:-なし}）: ${RECORD_PATH}" \
                   "実測対象を特定できないため、マージ前にゲートを再実行すること"
      ;;
  esac

  MEASURED="$RECORD_COMMIT"

  # 別ブランチの古い記録は「同じブランチへの実測後の push」の証拠ではない。
  # SHA の一致・関係分類より前に分離する（同じ SHA でも別ブランチなら判定不能）。
  # 記録の HEAD / (unknown) や detached checkout は別ブランチと断定できないので、
  # 従来のコミット照合を維持する。--measured 明示時はこの記録経路を通らない。
  #
  # 例外は --record-from-other-checkout で明示した記録だけ。別の checkout（WSL の clone など）の
  # ブランチ名は実測対象の同一性と無関係で（別名の worktree で回すのは普通）、照合を掛けると
  # 正しい記録が常に判定不能になる。この照合が区別していた「同じ checkout に残った別ブランチの
  # 古い記録」は、明示した記録では問題にならない — 何を渡したかは呼び出し側が名指ししており、
  # 一致は COMMIT == API の先端・STATUS=pass・DIRTY=no・手元に実在、の全部が揃ったときだけ。
  # 不一致はこのモードでも下の分類へ進み exit 1 で止まる（判定不能へ緩めない）。
  CURRENT_BRANCH="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  if [[ "$OTHER_CHECKOUT" -ne 1 && -n "$CURRENT_BRANCH" && -n "$RECORD_BRANCH" \
    && "$RECORD_BRANCH" != "HEAD" && "$RECORD_BRANCH" != "(unknown)" \
    && "$RECORD_BRANCH" != "$CURRENT_BRANCH" ]]; then
    undetermined "記録は別ブランチのものです（記録: ${RECORD_BRANCH} / 現在: ${CURRENT_BRANCH}）" \
                 "別の checkout で既にゲートを回している場合は、再実行せずに先に finish.sh precheck <PR番号> --gate-record <記録のパス>（直接呼ぶなら --record <パス> --record-from-other-checkout）で記録を渡して照合すること。使える記録が無い場合は現在のブランチでゲートを再実行して記録を更新すること。別ブランチの記録だけでは実測後の push を判定できないため、マージは止めないが判定不能として報告すること"
  fi
fi

# ---- 一致判定 ---------------------------------------------------------------
if [[ "$MEASURED" == "$REMOTE_HEAD" ]]; then
  # 一致を返す**手前でだけ**、実測対象が手元に実在するコミットかを確かめる。
  # 存在しない SHA を `--measured` で渡せば、リモート先端と同じ文字列を自己申告する
  # だけでゲートを通せてしまう（記録経路では起きないが、明示指定は人の入力である）。
  #
  # この検査を比較より**前**に置いてはいけない。不一致（= 止めるべき状態）まで
  # 「手元に無いから判定不能」へ格下げされ、証拠がより弱いケースがより弱い判定を
  # 返す逆転が起きる。リポジトリの外から呼ばれた場合は確認しようがないので行わない。
  # ただし別 checkout の記録では、手元での実在が一致の条件そのもの（ブランチ照合を外した
  # 代わりの鍵）なので、確認できなければ一致にしない。
  if git rev-parse --git-dir >/dev/null 2>&1; then
    if ! git cat-file -e "${MEASURED}^{commit}" 2>/dev/null; then
      undetermined "実測対象のコミットが手元にありません（MEASURED=${MEASURED}）" \
                   "実測対象を特定できないため、マージ前にゲートを再実行すること"
    fi
  elif [[ "$OTHER_CHECKOUT" -eq 1 ]]; then
    undetermined "git リポジトリの外では、別 checkout の記録のコミットが手元に実在するかを確かめられません" \
                 "マージ対象のリポジトリの作業ツリーで再実行すること"
  fi

  # 部分実行の記録は、リモート先端と一致していても全件緑へ**昇格しない**。
  #
  # この判定を比較より**前**へ置いてはいけない。前に置くと「部分記録 × 分岐した先端」
  # （= 止めるべき状態）まで判定不能へ格下げされ、証拠がより強いケースがより弱い判定を
  # 返す逆転が起きる。実在確認を一致経路の内側に置いているのと同じ理由である。
  #
  # REASON は**何を検証したのか**を名指しする。毎回同じ黄色い警告を出すだけのゲートは
  # 読まれなくなり、赤で止まるゲートを黄色へ替えただけの劣化になる。
  if [[ "$RECORD_UNVERIFIED" -eq 1 ]]; then
    # 「再実行」は案内しない。環境が直らない限り同じ記録しか書けず、案内がループになる。
    undetermined "環境起因で未確認: ${RECORD_UNVERIFIED_STEPS:-（ステップ名の記録なし）}" \
                 "環境を直す（例: toolkit の更新）か、未確認のステップを PR 本文に記録して判断する"
  fi

  # >>> ff-rerun-red-complete（tests/merge-freshness がこの範囲を抜いた複製で、旧版の照合器が
  # 判定不能のままにすることを実測する。Issue `#3394`）
  # 赤の検査だけの回し直しで、選ばれた検査の合格がそろった記録。汚れ・コミット・ブランチの照合は pass と
  # 同じものを上で通している。
  if [[ "$RECORD_PARTIAL" -eq 1 && -n "$RECORD_RERUN_SUITES" ]]; then
    case "$RECORD_MODE" in fast | full) RECORD_PARTIAL=0 ;; esac
  fi
  # <<< ff-rerun-red-complete

  if [[ "$RECORD_PARTIAL" -eq 1 ]]; then
    # 印の一致は全件緑へ昇格させない。REASON は従来の「記録は部分実行です」を残したまま、
    # 被覆できたことだけを足す。印が無い・--base を渡さない・base が違う回は文言を変えない
    # （「導入先の判定で差分を覆っている」を不一致や印なしへ出さない）。
    if is_sha40 "${RECORD_COVERS_DIFF:-}" && [[ -n "$BASE_OID" && "$BASE_OID" == "$RECORD_COVERS_DIFF" ]]; then
      printf 'DIFF_COVERED=yes\n'
      undetermined "記録は部分実行です（名指しした suite だけを実行した記録で、ゲートの既定一覧は回っていません）。導入先の判定で差分を覆っている。検証済み: ${RECORD_SUITES:-（suite 名の記録なし）} / ゲート: ${RECORD_GATE:-不明} / モード: ${RECORD_MODE:-不明} / 実測: ${RECORD_AT:-時刻不明}" \
                   "導入先の判定で差分を覆っているため、ゲートの既定一覧を回し直さなくてよい（リリース前・実行基盤の契約面の変更時は除く）"
    fi
    undetermined "記録は部分実行です（名指しした suite だけを実行した記録で、ゲートの既定一覧は回っていません）。検証済み: ${RECORD_SUITES:-（suite 名の記録なし）} / ゲート: ${RECORD_GATE:-不明} / モード: ${RECORD_MODE:-不明} / 実測: ${RECORD_AT:-時刻不明}" \
                 "上に名指しした suite で差分の意味を検査できている変更（CHANGELOG footer の追従など）なら、このままマージしてよい。それでは足りない差分なら、ゲートの既定一覧を回して記録を更新すること"
  fi
  exit 0
fi

# ---- 不一致の分類 -----------------------------------------------------------
# 「祖先か（実測のあとに push された）」「未 push か」「分岐か」で次の一手が違う。
# 分岐の**原因**は 1 つに断定しない — 別セッションの push だけでなく、実測対象が
# マージ済み・削除済みのブランチ上にある場合も分岐になる（分類そのものは正しく、
# 原因を名指しした文言だけが誤りうる）。
# 区別にはリモートのコミットが手元に要るので、必要なら fetch する（比較そのものは
# 既に API の値で終わっている。fetch の成否は判定を変えない）。
RELATION="unknown"
FETCH_FAILED=0
if git rev-parse --git-dir >/dev/null 2>&1; then
  if [[ "$DO_FETCH" -eq 1 ]] && ! git cat-file -e "${REMOTE_HEAD}^{commit}" 2>/dev/null; then
    git fetch --quiet "$REMOTE_NAME" >/dev/null 2>&1 || FETCH_FAILED=1
  fi
  if git cat-file -e "${MEASURED}^{commit}" 2>/dev/null \
    && git cat-file -e "${REMOTE_HEAD}^{commit}" 2>/dev/null; then
    if git merge-base --is-ancestor "$MEASURED" "$REMOTE_HEAD" 2>/dev/null; then
      RELATION="ancestor"
    elif git merge-base --is-ancestor "$REMOTE_HEAD" "$MEASURED" 2>/dev/null; then
      RELATION="unpushed"
    else
      RELATION="divergent"
    fi
  fi
fi

case "$RELATION" in
  ancestor)
    REASON="実測対象はリモート先端の祖先です。実測のあとに push された差分がマージへ含まれます"
    ACTION="リモート先端を取り込んでゲートを再実行し、記録を更新してからマージすること"
    ;;
  unpushed)
    REASON="実測対象がリモート先端より先行しています（未 push のコミットを測っています）"
    ACTION="push してからゲートを再実行し、記録を更新してからマージすること"
    ;;
  divergent)
    REASON="実測対象とリモート先端が分岐しています（別セッションが同じブランチへ push した、実測対象がマージ済み・削除済みのブランチ上にある、など原因は複数ありえます）"
    ACTION="force-push で押し切らず、リモートのコミットの上に自分の変更を積んでからゲートを再実行すること"
    ;;
  *)
    REASON="実測対象とリモート先端が一致しません（両者の関係は手元のリポジトリから判定できませんでした）"
    ACTION="git fetch のうえ再実行し、リモート先端を取り込んでゲートを再実行してからマージすること"
    # 直前に fetch が失敗しているなら、その fetch をもう一度勧めない
    if [[ "$FETCH_FAILED" -eq 1 ]]; then
      REASON="${REASON}。${REMOTE_NAME} からの fetch も失敗しました"
      ACTION="fetch が通る状態にしてから再実行すること（認証・ネットワーク・リモート名を確認する）"
    fi
    ;;
esac

printf 'FRESHNESS=MISMATCH\n'
printf 'MEASURED=%s\n' "$MEASURED"
printf 'REMOTE=%s\n' "$REMOTE_HEAD"
printf 'RELATION=%s\n' "$RELATION"
printf 'REASON=%s%s\n' "$REASON" "$OTHER_CHECKOUT_NOTE"
printf 'ACTION=%s\n' "$ACTION"
exit 1
