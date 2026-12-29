#!/usr/bin/env bash

#
# zsh で必ず NOMATCH になる未引用 glob（`--flag=<glob>` 形・URL のクエリ文字列の形）を実行前に止めるガード
# （PreToolUse / Bash、Issue `#1774` / 公開 https://github.com/feel-flow/ff-dev-toolkit/issues/118。導入先の観測台帳
# hearing-realtime OBS-135 — Count 21 / jbta-hp OBS-028）。
#
# ## なぜ呼び出し面に置くのか
#
# zsh は既定で `NOMATCH` が有効なので、マッチ 0 件の未引用 glob を含むコマンドは
# **実行されない**（実測: `zsh -fc 'echo --a=*; echo after'` は rc=1 で after も出ない。
# Claude Code の Bash ツールと同じ `eval` 経由でも、その呼び出しの残りは走らない）。`grep -rn x docs --include=*.md` の `--include=*.md` は語全体が
# 1 つの glob として評価され、「`--include=` で始まるファイル名」を探しにいくので、
# cwd に `.md` があってもなくても 0 件になる（`--include=` で始まる名前のファイルが実在しない限り
# **必ず**。そういう名前のファイルは通常の作業ツリーに無い）（bash は 0 件の glob を語のまま
# 残すので通る）。手前のコマンドだけが走った状態で中断されるので、走査が静かに欠ける。
#
# 導入先は追跡ファイルの静的検査を実測して「入れない」と決着している（真陽性 0）—
# この壊れ方は zsh で実行される Bash ツール呼び出しに固有で、追跡下の shell スクリプトは
# bash / sh で書かれているからである。届くのは Bash ツールへ渡す文字列そのもので、
# そこは PreToolUse の担当範囲になる。文言（CLAUDE.md の規律）での対策は導入先で 6 回以上
# 再発しており上限に達している。
#
# ## 判定規則はこの hook に置かない
#
# どの語を NOMATCH と断定するかの述語・glob として評価されない文脈（引用・展開結果・
# `case` パターン・`[[ ]]`・`noglob`・コメント）の扱いは、共有ヘルパ
# `tests/lib/zsh-glob-nomatch.sh` が正本（OBS-225: 判定本体を最初から共有ライブラリへ
# 置く）。この hook が持つのは入力の取り出し・ホスト判定・抜け道・deny 文だけである。
# 述語は `-` で始まる語の `=` より右に未引用の `*` / `?` / `[` がある形だけに絞っており、
# cwd の状態に依存しないので呼び出し文字列だけで真陽性と断定できる。加えて URL のクエリ文字列の形
# （未引用の `?` の直後に `key=` が続く語。`gh api repos/o/r/contents/a.md?ref=main`。Issue `#2138`）も、
# その名前のファイルが実在しない限り必ず 0 件になるので対象に入れる。一般のパス glob
# （`ls *.md` / `ls a?.md`）は cwd 次第でマッチするので対象に入れない。
# 例外は `rm -f`（`-rf` / `--force` を含む）のオペランドの未引用 glob（公開
# https://github.com/feel-flow/ff-dev-toolkit/issues/165）。`-f` は「対象が無くても成功する」指定なので、書いた時点で
# 0 件の回を想定している。一致するかどうかは呼び出し文字列から分からなくても、0 件の回には書いた意図と zsh の挙動
# （NOMATCH で rm を実行せず非 0）が必ず食い違う。`=` を含まない形なので glob の前置フィルタとは別の候補（rm_candidate）で入れ、書き換え案は語の
# 引用ではなく zsh の glob 修飾子 `(N)`・`(setopt null_glob; …)`・`find … -delete` にする（引用した glob は rm の
# 対象を名前どおりのファイルへ変え、何も消さずに成功する）。ただし Claude Code の Bash は `nobareglobqual` 設定の zsh で動くため
# （2026-12-19 実測。Issue `#3292`）、Claude Code では案内から `(N)` を外し、`(setopt null_glob; …)` と `find … -delete` のみを案内する
# （素の zsh ホストは従来どおり `(N)` を含む）。この検出がある呼び出しは入力の書き換え（try_rewrite）
# へ進めずに deny する。判定は tests/lib/zsh-glob-nomatch.sh の ff_zsh_rm_force_scan。実測（2026-11-25 zsh 5.9）:
# `rm -f dir/x-*.json && echo ok` は 0 件のとき `no matches found` の rc=1 で `&&` の後段が走らない
# （rm は外部コマンドなので `;` で続く文は走る）。`(N)`（nobareglobqual 無効時）・サブシェルの `setopt null_glob` は 0 件でも成功し、`find -delete` は
# 探すディレクトリが既にあるときだけ 0 件でも成功する（無いと find が非 0。中身のあるディレクトリに一致しても非 0）。
#
# ## 発火条件（zsh ホストだけ）
#
# Bash ツールを動かすシェルが zsh のときだけ発火する。判定は Claude Code がシェルを
# 選ぶのと同じ入力 — `CLAUDE_CODE_SHELL`（明示の上書き）、無ければ `SHELL` — の basename。
# bash ホスト（Linux の既定・Windows の Git Bash）では同じ記法が正しく動くので発火させない。
# どちらも未設定・zsh / bash 以外のときも発火させない（ホストのシェルを知らないまま
# 止めると、正しく動くコマンドを止める側へ倒れる）。
#
# ## 針が当たらない入力の既定（TESTING.md の同名節）
#
# fail-open（無音 exit 0）にする面 — 判定の対象外であることが入力から確定している:
#   - Bash 以外のツール / 空のコマンド / JSON でない入力（jq の rc=5）
#   - zsh ホストでない / `jq` 不在（コマンド本文を取り出せず、候補かどうかも決められない）
#   - 生の入力に `=` と glob 文字（`*` `?` `[`）が 1 つも無い、またはコマンドに `-…=` の右の glob 文字も
#     `?` の直後の `key=` も無い（候補でない）
#   - 修飾子の候補（`$name:X`。Issue `#2756`）だけの呼び出し。書き換えを出せない回は、ヘルパの不在・走査の
#     失敗・jq の取り出しの失敗を含めて無出力で通す（従来の素通しを悪化させない。止める根拠を持たない）
#
# fail-closed（理由付き deny）にする面 — **glob / equals の候補コマンドに限る**。判定を完了できないのに
# 通すと、守ろうとしている失敗（コマンド全体が走らない）をそのまま通す:
#   - ASDD ゲートが検証不能を返す（`.asdd/config.json` があるのに node が無い等。無効の rc 3 は素通し）
#   - 引用・展開が閉じないまま入力が終わる（判定ヘルパの rc 4。走査が途中で止まっている）
#   - 判定ヘルパ・heredoc 除去ヘルパのファイルが無い / 読めない / source に失敗する /
#     関数が無い
#   - どちらかの awk が非 0 で終わる（不在 127・破損）
#   - jq のフィルタ実行が parse 以外で失敗する
# 候補に限るのは、ヘルパが壊れた瞬間に**すべての** Bash 呼び出しが止まって復旧作業が
# できなくなるのを避けるため（guard-exit-code.sh と同じ面の切り方）。
#
# 止めない通知の頻度（Issue `#2616`。notice_first）は、session_id が無い・記録のキーに使えない・
# 記録を作れないとき毎回出す側へ倒す（出し済みと判定できないまま黙らせない）。
#
# heredoc 本文はデータとして走査対象から落とす（`tests/lib/heredoc-strip.sh`。未終端の
# rc 3 は `<<` の誤検出とみなし、本文除去前の生コマンドを走査する）。
#
# ## 出力チャネルと抜け道
#
# glob / equals と同じ呼び出しの直前代入が示す一覧scalarは deny。値不明scalarは利用者の画面に出さない
# （Issue `#3279`。実値を見ないと対応の要否を決められず、`for d in a b; do grep x $d; done` のような
# 正常な呼び出しでも、新しいセッション（とサブエージェント）の初回ごとに利用者が作業を止めて警告の意味を
# 調べることになっていた）。エージェントへは、
# 同じ hook を PostToolUse（Bash）にも登録し、scalar だけを `hookSpecificOutput.additionalContext` で
# 実行後に返す（止めない）。
# 追加検出の契約は tests/lib/zsh-expansion-guard.sh。deny の JSON を組み立てる jq が失敗したら黙って許可に
# 落とさず、exit 2 + stderr のブロック経路へ落とす。
# 入力書き換えに対応した Claude hook 環境では、nomatch の書き換え案が
# 一意に決まる呼び出しに限り、deny の代わりに updatedInput（引用した語）と additionalContext を
# 1 つの JSON で返す（Issue `#2255`。条件は try_rewrite の注記、契約は guard-exit-code.sh の Issue `#2182` と同じ。公開 https://github.com/feel-flow/ff-dev-toolkit/issues/142）。
# Claude Code の Bash は `noequals` 設定の zsh で動くため（2026-12-19 実測。Issue `#3292`）、Claude Code では `=` 始まりの語（equals）を
# 拒否も書き換えもせず素通しする（素の zsh ホストでは従来どおり拒否する）。
# 同じ環境で、hook 入力の permission_mode が bypassPermissions のときだけ、未引用の名前付き変数（scalar。一覧値の
# scalar-list を含む）を含む呼び出しの先頭へ `setopt SH_WORD_SPLIT; ` を付けて bash と同じ単語分割規則にそろえる
# （Issue `#2491`。他の権限モードでは、書き換え後の入力の各文に権限ルールが当たり、read-only の一覧に無い setopt が
# 承認待ち・拒否を増やすので付けない）。位置引数（`$1`）だけの呼び出しは既存の scalar 検出が数えないので付かない。書き換えた呼び出しの scalar は
# 警告せず、PostToolUse も scalar を返さない（最初の文が setopt SH_WORD_SPLIT の呼び出しは zsh-expansion-guard.sh が
# scalar の対象から外す）。入力書き換えに対応しない環境（Codex / grok / 対応前の Claude Code）と他の権限モードは、
# 値不明 scalar を PostToolUse の additionalContext で返すだけで、一覧値の scalar は deny のまま。返した文脈が
# エージェントへ届くかはホストごとに違い、届かないホストでは値不明 scalar の通知はどこにも出ない
# （docs/06-reference/HOST-PARITY.md §3 の zsh-expansion-guard 行。Codex は未実測、grok は発火しない）。
# 同じ環境で、zsh が履歴修飾子として値を書き換える `$name:X`（`"$db:refs"` の `:r` など。引用の内外を問わない）を
# `${name}:X` へ書き換える（Issue `#2756`。文を足さず語の綴りだけを変え、bash では同じ値になるので、権限判定の
# 対象になる文が増える単語分割の前置と違い権限モードを問わない）。判定は
# tests/lib/zsh-glob-nomatch.sh の ff_zsh_modifier_fix_scan。glob と修飾子の置換は出現数の照合を通す。
# = だけの語は素の zsh ホスト向けの検出（tests/lib/zsh-expansion-guard.sh が呼ぶ ff_zsh_expansion_scan）で扱う。
# ff_zsh_equals_apply は素の zsh 向け位置引用の共有ヘルパで、Claude Code は `noequals` のため書き換え経路では `=` 始まりの語を扱わない（Issue `#3292`）。
# 書き換え案が一意に決まらない呼び出し（glob で同じ綴りが引用の中にもある・heredoc）は従来どおり
# deny し、どの語がどの条件で一意でないかを理由に出す。修飾子だけで一意に決まらない呼び出しと未対応の環境は、
# 従来どおり無出力で通す（修飾子だけでは deny しない）。zsh-expansion の ACK・無効化で止まる。
# `bash <<'EOF'` へ包み直す案（Issue `#2491` の案 B）は採らない — 包んだ本文はホストの権限判定・安全確認が中身を
# 読めない形になり、同じ集約入口の終了コードガードの bash -c 書き換えがホストの安全確認で拒否された実測がある。
# 止めない通知（PostToolUse の未引用 scalar の additionalContext・書き換えの通知）は、
# 種類ごとに同じセッション（hook 入力の session_id）・同じエージェント（agent_id、親は main）で最初の 1 回だけ出し、
# 記録を ${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/notices/<session_id>/<agent_id|main>/ に置く（Issue `#2616`。deny と updatedInput は毎回同じ）。
# permission_mode=bypassPermissions の Claude Code 環境では、未引用 scalar をそのまま通す代わりに先頭へ `setopt SH_WORD_SPLIT; ` を付けた updatedInput を返す（別ガードの ACK が先頭にある呼び出しは除く）。
#   - この呼び出しだけ通す: Bash ツールへ渡すコマンドの**先頭の語**を環境代入 `FF_ZSH_GLOB_ACK=1`（equals / scalar のみは `FF_ZSH_EXPANSION_ACK=1`）
#     にする（前に別の環境代入・文があると無効。引用値の中や途中の文に現れるだけでも無効）。
#     効く単位は Bash ツールの 1 呼び出しで、先頭に置けば改行で続く文にも効く（guard-exit-code.sh
#     の ACK と同じ単位。意図の表明であって文単位の許可ではない）。
#     `setopt nonomatch` 済みのシェルや、その名前のファイルが実在する場合の誤検知用
#   - ガードごと止める: 環境変数 `FF_DEV_TOOLKIT_SKIP=zsh-glob`（covers で zsh-expansion も止まる）
#
# ## 既知の限界（素通しする形）
#
#   - 一般のパス glob（`ls *.md` / `ls a*.ts b*.mts`）— 述語の対象外（上記）
#   - rm -f の形のうち、`sudo rm` / `xargs rm` / `find … -exec rm` のように rm がコマンド名でない呼び出し、`-i` /
#     `--interactive`（`=never` などを除く）を併せて書いた rm、同じシェルの前の文で `setopt null_glob` などを立てた
#     後の rm（立てたサブシェル・置換を閉じた後の rm は数える）、`-` で始まる glob のオペランド（`rm -f -*.bak`。
#     オプションと読む）、語の終わりに NULL_GLOB の `N` を含む glob 修飾子を付けた語（`x*(N)`。修飾子は語に続けて
#     書いた空白・括弧を含まない `(…)` だけを読み、並べ替えの `oN` / `ON` と否定の `^N` の `N` は数えない）
#   - 書き換え案 `(N)` を採った呼び出しは、git 書き込み連鎖の判定（tests/lib/git-write-chain-scan.sh）が語に続く
#     `(N)` をサブシェルの括弧と読むので、同じ呼び出しの git の連鎖をその判定が見ない（判定の既存の挙動）
#   - `$name:修飾子` のうち書き換え案が一意に決まらない呼び出し（上記）、`${…}` の直下（入れ子の二重引用・
#     `$(…)` の外）の `$name:修飾子`、位置引数・特殊引数の修飾子（`$1:t` / `"$@:r"`）、`:&`（直前の置換の繰り返し）。
#     未引用 scalar と equals は zsh-expansion-guard.sh へ委ねる。
#   - 変数やコマンド置換の結果として組み立てられる語（`$flag` の中身は見えない）
#   - `nonomatch` / `null_glob` を設定済みのシェル（誤検知側。ACK で 1 手で通る）
#   - 区切り語を引用しない heredoc（`<<EOF`）の本文に書いた `$(…)` の中のコマンド。zsh は
#     その中身を実行時に glob するが、heredoc 本文はデータとして丸ごと落としている
#     （`tests/lib/heredoc-strip.sh` は区切り語の引用の有無を返さない）
#
# 互換性: bash 3.2（stock macOS）。連想配列・readarray を使わない。
# 環境変数:
#   FF_DEV_TOOLKIT_SKIP=zsh-glob       追加の equals/scalar 検出も含む全体を無効化する（鍵の名簿は
#                                      scripts/lib/l4-declarations.tsv）
#   FF_DEV_TOOLKIT_SKIP=zsh-expansion  equals/scalar の検出だけを無効化する

# fail-open の面を持つため set -e / set -u は使わない。

# stdin は bash 組み込みの read で読み切る（外部コマンドに依存しない）。opt-out や
# 早期終了の経路でも読み切ってから抜け、書き手（ホスト）に EPIPE / SIGPIPE を返さない。
input=""
IFS= read -r -d '' input || true

# ASDD ゲートは drain より後に置く（ゲートの早期終了で stdin 未読のまま抜けないため）。
if ! source "${BASH_SOURCE[0]%/*}/asdd-hook-gate.sh"; then
  echo 'ff-dev-toolkit: ASDD Hook helper is unavailable; optional hook skipped' >&2
  exit 0
fi
# rc を読む（`|| exit 0` にしない）。共有ヘルパの契約は 0=有効 / 3=無効 / それ以外=検証不能。
# 無効は無音で通し、検証不能は候補コマンドに限り下で fail-closed へ倒す（guard-exit-code.sh と
# 同じ扱い。Issue `#1684`）。
asdd_hook_enabled hooks
asdd_rc=$?
asdd_unverifiable=0
case "$asdd_rc" in
  0) : ;;
  3) exit 0 ;;
  *) asdd_unverifiable=1 ;;
esac

# 宣言の判定は共通関数 scripts/lib/l4-declarations.sh（ADR-087）。読めないときは止めない側に倒す。
# zsh-glob の宣言は covers で zsh-expansion も止める（名簿 scripts/lib/l4-declarations.tsv）。
# shellcheck source=../scripts/lib/l4-declarations.sh
{ [ -r "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh" ] && . "${BASH_SOURCE[0]%/*}/../scripts/lib/l4-declarations.sh"; } 2>/dev/null || ff_l4_skipped() { return 1; }
if ff_l4_skipped 'zsh-glob'; then exit 0; fi
# equals / scalar の検出（zsh-expansion）の宣言は 3 か所（PostToolUse・PreToolUse・書き換え）で使うので 1 回だけ判定する
ff_zsh_exp_skipped=0
if ff_l4_skipped 'zsh-expansion'; then ff_zsh_exp_skipped=1; fi

# ---- ホスト判定（zsh のときだけ） -----------------------------------------------
host_shell="${CLAUDE_CODE_SHELL:-${SHELL:-}}"
case "${host_shell##*/}" in
  zsh | zsh-*) : ;;
  *) exit 0 ;;
esac

# Claude Code の Bash は noequals / nobareglobqual 設定の zsh で動く（2026-12-19 実測。Issue `#3292`）。
# CLAUDECODE=1 だけでは決めない（Claude Code から起動した codex / grok / Antigravity を除外）。
# codex との見分けは入力の形で行う。Claude Code v2.1.345 以降は PreToolUse の入力にも model を載せるので、model の
# 有無だけでは決まらない（Issue `#3323`）。同じ版から一緒に載る context_window があり、Codex だけが持つ turn_id が
# 無い入力を Claude Code と読む。model だけの入力など、どちらとも決められない形は素の zsh と読む（止める側）。
# 同じ式を tests/lib/zsh-expansion-guard.sh も持つ（片方だけ直すと = 始まりの語の判定が食い違う）。
claude_code_checked=0
is_claude_code=0
is_claude_code_host() {
  if [ "$claude_code_checked" -eq 0 ]; then
    claude_code_checked=1
    if [ "${CLAUDECODE:-}" = 1 ] && [ -z "${GROK_PLUGIN_ROOT:-}" ] && [ -z "${FF_DEV_TOOLKIT_AGY_HOOK_EVENT:-}" ]; then
      if command -v jq >/dev/null 2>&1 \
        && printf '%s' "$input" | jq -e 'type == "object" and ((has("model") | not) or ((.context_window | type) == "object" and (has("turn_id") | not)))' >/dev/null 2>&1; then
        is_claude_code=1
      fi
    fi
  fi
  [ "$is_claude_code" -eq 1 ]
}

# ---- 止めない通知の頻度（Issue `#2616`） --------------------------------------------
# 止めない通知（PostToolUse の未引用 scalar の文脈・書き換えの通知）は、通知の種類ごとに同じセッション（hook 入力の
# session_id）で最初の 1 回だけ出す。書き換えの通知（PreToolUse の systemMessage と additionalContext）は
# Claude Code の CLI と Remote Control の画面に出るので、呼び出しごとに出すと画面を埋めて読み飛ばされる
# （ACE-2615-1）。PostToolUse の scalar の文脈は、同じ注意をエージェントの文脈へ呼び出しごとに重ねないために
# 絞る（画面に出るかは未実測）。
# deny と updatedInput（書き換えそのもの）は頻度を絞らない。判定不能・helper 不在の通知（どれも
# 「zsh 展開ガード:」で始まる）は壊れていることを隠さないよう毎回出す。
# 出した記録は ${FF_DEV_TOOLKIT_STATE_DIR:-$HOME/.config/ff-dev-toolkit}/notices/<session_id>/<agent_id|main>/<種類>
# のディレクトリで、mkdir の成否で初回を決める（並行した呼び出しでも初回は 1 つに決まる。uutils の mkdir では、まれに 2 つとも出す）。サブエージェントは
# 親と session_id を共有するが文脈は別なので、hook 入力の agent_id ごとに数える。
# session_id が無い・記録のキーに使えない・記録を作れないときは、従来どおり毎回出す（黙らせる側へ倒さない）。
# 集約入口（run-bash-hooks.sh）から呼ばれた回は、作った記録を FF_BASH_HOOKS_NOTICE_LOG へ 1 行ずつ渡す。
# 集約入口は、通知を載せた JSON を deny 以外で出せなかった回（別のガードの deny・書き換えの競合・
# 再検査の失敗・打ち切り）にその記録を消し、次の呼び出しで改めて出させる。
# 同じプロセスで同じ種類をもう一度判定したときは同じ答えを返す（1 回目に作った記録で 2 回目を黙らせない）。
notice_key=""
notice_key_read=0
notice_decided=" "
notice_first() { # <種類> — 0: 出す / 1: このセッション（とエージェント）で出し済み
  local base dir ids sid aid
  case "$notice_decided" in *" $1 "*) return 0 ;; esac
  if [ "$notice_key_read" -eq 0 ]; then
    notice_key_read=1
    ids="$(printf '%s' "$input" | jq -r '[(.session_id | strings) // "", (.agent_id | strings) // ""] | join("/")' 2>/dev/null)" || ids=""
    ids="${ids//$'\r'/}"  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
    sid="${ids%%/*}"
    aid="${ids#*/}"
    [ -n "$aid" ] || aid=main
    case "$sid" in '' | .* | *[!A-Za-z0-9._-]*) sid="" ;; esac
    case "$aid" in .* | *[!A-Za-z0-9._-]*) sid="" ;; esac
    [ -z "$sid" ] || notice_key="$sid/$aid"
  fi
  [ -n "$notice_key" ] || return 0
  if [ -n "${FF_DEV_TOOLKIT_STATE_DIR:-}" ]; then
    base="$FF_DEV_TOOLKIT_STATE_DIR"
  elif [ -n "${HOME:-}" ]; then
    base="$HOME/.config/ff-dev-toolkit"
  else
    return 0
  fi
  dir="$base/notices/$notice_key"
  mkdir -p "$dir" 2>/dev/null || return 0
  if mkdir "$dir/$1" 2>/dev/null; then
    # 集約入口へ渡せない記録は残さない（届かなかった回に取り消せないまま黙らせる側へ倒れる）
    if [ -n "${FF_BASH_HOOKS_NOTICE_LOG:-}" ] && ! printf '%s\n' "$dir/$1" >> "$FF_BASH_HOOKS_NOTICE_LOG" 2>/dev/null; then
      rmdir "$dir/$1" 2>/dev/null
    fi
    notice_decided="$notice_decided$1 "
    return 0
  fi
  [ -d "$dir/$1" ] && return 1
  return 0
}

# 同じホスト入口で equals/scalar も検出する。判定不能の通知は既存 glob の deny と JSON を分断しない。
# equals の deny は入力書き換え（下の try_rewrite）を試すまで保留する（Issue `#2255`）。
expansion_warning=""
expansion_deny=""
# try_rewrite が一意でないと判定したとき、deny の理由へ足す文（関数の local にしない）。
rewrite_block_reason=""
expansion_helper="${BASH_SOURCE[0]%/*}/../tests/lib/zsh-expansion-guard.sh"

# ---- PostToolUse（Bash）: 未引用 scalar の警告をエージェントの文脈へ届ける ----------------
# 値不明の scalar は PreToolUse では何も出さない（利用者の画面へ出さない。Issue `#3279`）。同じ判定
# （zsh-expansion-guard.sh。判定本体は二重化しない）を実行後に当て、scalar だけを
# hookSpecificOutput.additionalContext で返す。glob / equals の停止は PreToolUse の担当なので
# ここでは走らせない。実行は既に終わっているので、どの失敗経路でも止めない（fail-soft）:
# jq 不在・JSON でない入力・helper の異常終了は無音、helper 不在は `$` を含むコマンドに限り
# 未検査である旨を additionalContext で知らせる。scalar の検出はセッションで 1 回だけ返す（Issue `#2616`）。
case "$input" in
  *'"PostToolUse"'*)
    if command -v jq >/dev/null 2>&1 \
      && [ "$(printf '%s' "$input" | jq -r '.hook_event_name // empty' 2>/dev/null)" = PostToolUse ]; then
      [ "$ff_zsh_exp_skipped" = 1 ] && exit 0
      if [ -r "$expansion_helper" ]; then
        post_out="$(printf '%s' "$input" | bash "$expansion_helper" 2>/dev/null)" || true
        if [ -n "$post_out" ]; then
          post_context="$(printf '%s' "$post_out" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)" || post_context=""
          case "$post_context" in
            '' | 'zsh 展開ガード:'*) : ;;
            *) notice_first zsh-scalar-agent || post_out="" ;;
          esac
          [ -z "$post_out" ] || printf '%s\n' "$post_out"
        fi
      else
        post_cmd="$(printf '%s' "$input" | jq -r 'select(.tool_name == "Bash") | .tool_input.command | select(type == "string")' 2>/dev/null)"
        ff_drop_cr post_cmd  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
        case "$post_cmd" in
          *'$'*) jq -n '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: "zsh 展開ガード: helper が不在で直前の Bash 呼び出しの未引用変数を未検査です。ff-dev-toolkit を更新・復旧してください。"}}' ;;
        esac
      fi
      exit 0
    fi
    ;;
esac
if [ "$ff_zsh_exp_skipped" = 1 ]; then
  :
elif [ -r "$expansion_helper" ]; then
  expansion_rc=0
  expansion_out="$(printf '%s' "$input" | bash "$expansion_helper")" || expansion_rc=$?
  [ "$expansion_rc" -eq 0 ] || exit "$expansion_rc"
  if [ -n "$expansion_out" ]; then
    if printf '%s' "$expansion_out" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null 2>&1; then
      expansion_deny="$expansion_out"
    else
      expansion_warning="$(printf '%s' "$expansion_out" | jq -r '.systemMessage // empty' 2>/dev/null)"
      expansion_warning="${expansion_warning//$'\r'/}"  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
    fi
  fi
else
  # helper 不在を検出0と混同しない。scalar-only と noequals の Claude Code は停止しない。
  missing_cmd="$(printf '%s' "$input" | jq -r 'select(.tool_name == "Bash") | .tool_input.command | select(type == "string")' 2>/dev/null)"
  ff_drop_cr missing_cmd  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
  if ! is_claude_code_host; then
    case "$missing_cmd" in
      =?* | *' ='?* | *$'\t='?* | *$'\n='?*)
        missing_reason='zsh 展開ガード: 判定不能（helper 不在）。ff-dev-toolkit を更新・復旧するか FF_DEV_TOOLKIT_SKIP=zsh-expansion で無効化してください。'
        jq -n --arg m "$missing_reason" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $m}}' || { printf '%s\n' "$missing_reason" >&2; exit 2; }
        exit 0 ;;
    esac
  fi
  case "$missing_cmd" in *'$'*) expansion_warning='zsh 展開ガード: helper が不在で未検査です。ff-dev-toolkit を更新・復旧してください。' ;; esac
fi
# 未引用 scalar の検出（判定不能の通知ではない systemMessage）は利用者の画面へ出さない（Issue `#3279`）。
# 値不明の変数は実値を見ないと対応の要否を決められず、引用の要らない正常な呼び出しでも毎回の初回に
# 出ていた。エージェントへは PostToolUse の additionalContext が届ける。判定不能・helper 不在の通知
# （「zsh 展開ガード:」で始まる）は、壊れていることを隠さないよう残す。
# 呼ぶのは出力の直前だけにする — expansion_warning は単語分割の書き換えを試すかの合図も兼ねている。
drop_scalar_warning() {
  case "$expansion_warning" in
    '' | 'zsh 展開ガード:'*) : ;;
    *) expansion_warning="" ;;
  esac
}
emit_expansion_warning() {
  # 保留した equals の deny が未出力のまま抜ける経路があっても、無音の許可にしない。
  if [ -n "$expansion_deny" ]; then
    printf '%s\n' "$expansion_deny"
    return
  fi
  drop_scalar_warning
  if [ -n "$expansion_warning" ]; then
    jq -n --arg m "$expansion_warning" '{systemMessage: $m}' || printf '%s\n' "$expansion_warning" >&2
  fi
}
trap emit_expansion_warning EXIT

# ---- 安価な前置フィルタ（候補でなければ何も読まずに抜ける） -------------------------
# equals の deny を保留している回は抜けない（`echo ====` は glob 文字を持たないので、ここで
# 抜けると書き換えを試さないまま deny も返さずに終わる）。glob の走査だけを飛ばす。
glob_candidate=1
case "$input" in
  *=*) : ;;
  *) glob_candidate=0 ;;
esac
case "$input" in
  *'*'* | *'?'* | *'['*) : ;;
  *) glob_candidate=0 ;;
esac
# `rm -f` のオペランドの未引用 glob（公開 https://github.com/feel-flow/ff-dev-toolkit/issues/165）の候補。
# `=` を含まない形なので glob の候補とは別に数え、判定不能の deny（fail-closed）の面には同じく入れる。
# 語としての `rm`（前後が英数字・`_`・`-` でない）で見る — 生の入力（JSON）の `"permission_mode"` などの綴りを
# 候補に数えない（数えると jq が失敗した回に glob 文字を含むすべての呼び出しが判定不能の deny になる）。
# 生の入力では改行・タブ・CR が `\n` / `\t` / `\r` の 2 文字で現れるので、その直後の rm も語の始まりとして数える
# （数えないと、行頭の rm を持つ複数行の呼び出しが候補から落ちて素通しになる）。
rm_word_re='(^|[^A-Za-z0-9_-])rm([^A-Za-z0-9_-]|$)'
rm_raw_re='(^|[^A-Za-z0-9_-]|\\[ntr])rm([^A-Za-z0-9_-]|$)'
rm_candidate=0
if [[ $input =~ $rm_raw_re ]]; then
  case "$input" in
    *'*'* | *'?'* | *'['*) rm_candidate=1 ;;
  esac
fi
# zsh の履歴修飾子（`$name:r` など。Issue `#2756`）の候補。判定は書き換え（try_rewrite）の走査が持ち、
# ここは安価な前置フィルタ。equals / scalar の検出（zsh-expansion）を止めている回は扱わない。
mod_candidate=0
if [ "$ff_zsh_exp_skipped" != 1 ]; then
  case "$input" in
    *'$'[A-Za-z_]*:[aAcefFghlpPqQrstuwWx]*) mod_candidate=1 ;;
  esac
fi
[ "$glob_candidate" -eq 1 ] || [ "$rm_candidate" -eq 1 ] || [ "$mod_candidate" -eq 1 ] || [ -n "$expansion_deny" ] || [ -n "$expansion_warning" ] || exit 0

command -v jq >/dev/null 2>&1 || exit 0

HELPER_DIR="${BASH_SOURCE[0]%/*}/../tests/lib"
HELPER_DIR_SHOWN="$HELPER_DIR"
case "$HELPER_DIR_SHOWN" in
  hooks/../*) HELPER_DIR_SHOWN="${HELPER_DIR_SHOWN#hooks/../}" ;;
  */hooks/../*) HELPER_DIR_SHOWN="${HELPER_DIR_SHOWN%%/hooks/../*}/${HELPER_DIR_SHOWN#*/hooks/../}" ;;
esac

deny() { # <reason>
  local out rc
  drop_scalar_warning
  out="$(jq -n --arg reason "$1" --arg warning "$expansion_warning" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}} + (if $warning != "" then {systemMessage: $warning} else {} end)' 2>/dev/null)"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
    printf '%s\n' "$1" >&2
    printf 'ff-dev-toolkit guard-zsh-glob: deny の JSON を組み立てられませんでした（jq rc=%s）。exit 2 でブロックします。\n' "$rc" >&2
    exit 2
  fi
  expansion_warning=""
  expansion_deny=""
  printf '%s\n' "$out"
  exit 0
}

deny_unavailable() { # <理由>
  local rm_unavail_hint
  if is_claude_code_host; then
    rm_unavail_hint='サブシェルで null_glob を立てた形（例: (setopt null_glob; rm -f dir/x-*.json)）'
  else
    rm_unavail_hint='zsh の修飾子 (N) を付けた形（例: rm -f dir/x-*.json(N)）'
  fi
  deny "⚠️ ff-dev-toolkit guard（zsh-nomatch-glob: 未引用 glob の NOMATCH）: **判定不能**のため停止しました（${1}）。
このコマンドは \`-…=\` の右側に glob 文字を含む、URL のクエリ文字列の形（\`…?key=value\`）を含む、または \`rm -f\` のオペランドに未引用の glob を含む可能性がある候補ですが、判定ヘルパ（${HELPER_DIR_SHOWN}/zsh-glob-nomatch.sh / heredoc-strip.sh）で走査を完了できませんでした。判定できないまま通すと、zsh の NOMATCH でコマンドが走らない形を素通しします。
対処:
  1) ff-dev-toolkit を更新・再インストールしてヘルパを復旧する
  2) = の右側を引用した形（例: --include=\"*.md\"）、クエリ文字列の形は語全体を引用した形（例: \"repos/o/r/contents/a.md?ref=main\"）、\`rm -f\` の glob は${rm_unavail_hint}で書き直して再実行する
  3) このコマンドに限って通す: コマンドの**先頭**へ環境代入 FF_ZSH_GLOB_ACK=1 を付けて再実行する
  4) ガードごと止める: 環境変数 FF_DEV_TOOLKIT_SKIP=zsh-glob を設定する"
}

tab='	'

# ---- 入力書き換え（Issue `#2255`。終了コードガードの Issue `#2182` と同じ契約） ----------------
# 書き換え案が一意に決まる形だけ、deny の代わりに updatedInput を返す。どれか 1 つでも
# 満たさなければ return 1 で従来の deny へ戻す（部分的には書き換えない）:
#   - 入力書き換えを確認した Claude hook 環境（is_claude_code_host と CLAUDE_PROJECT_DIR。Issue `#3323`）
#   - ASDD 設定を検証できている / heredoc が無い（本文を落とした文字列と元が一致する）
#   - 元のコマンドに CR が無い（判定用に CR を落とした文字列を実行入力へ戻さない）
#   - 一覧値の未引用 scalar（scalar-list の deny）が無い
#   - 検出した語すべてに書き換え案がある（引用・展開を含む語は案 `-`。
#     このとき rewrite_block_reason に、どの語がどの条件で一意でないかを入れる）
#   - glob と修飾子は、語ごとに出現回数が検出回数と一致する（引用の中・別の語の一部に同じ綴りがあると
#     置換が判定対象外まで書き換えるので、その回は書き換えない）。長い語から置換し、回数は
#     置換途中の文字列で数える（`--include=*.js` は `--include=*.json` の一部だが、長い方を
#     先に引用すると `=` の直後に `"` が入り、短い方の綴りは残らない）
#   - Claude Code の Bash は `noequals` の zsh で動くため（Issue `#3292`）、`=` 始まりの語は書き換えない
#   - 書き換え後を同じ判定で再走査して 0 件になる
# 位置（オフセット）での差し替えはしない。awk と bash で文字数の数え方が揃わない環境が
# あるため（bash 3.2 の MBCS）、語の綴りそのものの置換と出現回数の照合で一意性を担保する。
# allow は返さず、採用・実行は集約入口の全ガード再検査と通常の権限判定に従う。
try_rewrite() {
  # FF_DEV_TOOLKIT_AGY_HOOK_EVENT が立つ Antigravity シム環境も除外する:
  # Antigravity の overwrite は実セッション未実測で、equals 書き換えを外した try_rewrite へ入ると
  # 素の zsh の Antigravity が親環境から CLAUDECODE=1 / CLAUDE_PROJECT_DIR を継承した際に equals 拒否が落ちるため。
  is_claude_code_host && [ -n "${CLAUDE_PROJECT_DIR:-}" ] || return 1
  printf '%s' "$input" | jq -e '.hook_event_name == "PreToolUse"' >/dev/null 2>&1 || return 1
  # cmd は判定用に CR を除去してある。元のコマンドに CR があると、その値を実行入力へ戻すと
  # 引用の中の CR まで消えてデータが変わるので書き換えない。
  printf '%s' "$input" | jq -e '.tool_input.command | contains("\r") | not' >/dev/null 2>&1 || return 1
  [ "$asdd_unverifiable" -eq 0 ] || return 1
  local helper fn stripped eq_on exp_hits fixes glob_fix mod_fix mod_listed mod_rest line word fix total n rest rewritten listed ordered out split_on has_heredoc context permission_mode warning_out found
  # 公式の hook 入力の共通フィールド（default / plan / acceptEdits / auto / dontAsk / bypassPermissions）。
  # 集約入口の再投入は tool_input だけを差し替えるので、再検査の入力にもそのまま残る。
  permission_mode="$(printf '%s' "$input" | jq -r '.permission_mode // empty | select(type == "string")' 2>/dev/null)" || permission_mode=""
  permission_mode="${permission_mode//$'\r'/}"  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
  for helper in heredoc-strip.sh zsh-glob-nomatch.sh; do
    [ -r "$HELPER_DIR/$helper" ] || return 1
    . "$HELPER_DIR/$helper" 2>/dev/null || return 1
  done
  for fn in ff_heredoc_strip ff_zsh_glob_scan ff_zsh_expansion_scan ff_zsh_word_split_prefixed; do
    [ "$(type -t "$fn" 2>/dev/null)" = function ] || return 1
  done
  # heredoc の本文はデータとして落としてから走査する（未終端の rc 3 は書き換えない）。語の置換は本文の
  # 同じ綴りまで書き換えるので heredoc を含む呼び出しでは行わないが、先頭へ文を足すだけの単語分割の
  # 書き換えは本文に触れないので行う。
  stripped="$(ff_heredoc_strip "$cmd")" || return 1
  has_heredoc=0
  [ "$stripped" = "$cmd" ] || has_heredoc=1
  glob_fix="$(ff_zsh_glob_scan "$stripped")" || return 1
  mod_fix=""
  mod_listed=""
  eq_on=0
  split_on=0
  # scalar / 修飾子の検出を止めている回（無効化・ACK）は、単語分割にも修飾子にも触れない。
  if [ "$ff_zsh_exp_skipped" != 1 ] && [ "$ack_probe" = "${ack_probe#FF_ZSH_EXPANSION_ACK=1}" ]; then
    eq_on=1
    exp_hits="$(ff_zsh_expansion_scan "$stripped")" || return 1
    # 未引用の名前付き変数（scalar。一覧値の scalar-list を含む）を含む呼び出しは、先頭へ setopt SH_WORD_SPLIT を
    # 付けて bash と同じ分割規則にそろえる（Issue `#2491`）。ただし付けるのは hook 入力の permission_mode が
    # bypassPermissions のときだけ — Claude Code は書き換え後の入力に権限ルールを当て、`;` で区切った各文に許可を
    # 求めるので、read-only の一覧に無い setopt を前置すると、他のモードでは承認なしで通っていた呼び出し
    # （`ls -la $TMPDIR` など）が毎回の承認待ち（dontAsk / claude -p では拒否）に変わる。欠落・他の値は付けない
    # （値不明 scalar はそのまま通して PostToolUse の文脈だけで知らせ、一覧 scalar は deny。fail-safe）。既に付いている呼び出しと、別のガードの ACK（先頭の語であることが
    # 条件）を持つ呼び出しにも付けない — 前置すると ACK が先頭の語でなくなり、再検査でそのガードが止める。
    # 付けない回も glob の引用の書き換えは続ける。
    case "$exp_hits" in *scalar*) split_on=1 ;; esac
    # 定義が読めない・空のときは前置しない。空文字を前置すると、引用の書き換えと同居した回に
    # 付けていない文を「先頭に付けた」と事実と違う通知が出る。引用の書き換えは続ける（上の「付けない回」）。
    if [ "$split_on" -eq 1 ] && [ -z "${FF_ZSH_WORD_SPLIT_PREFIX-}" ]; then
      split_on=0
    fi
    if [ "$split_on" -eq 1 ]; then
      if ff_zsh_word_split_prefixed "$cmd"; then
        split_on=0
      elif [ "${cmd#"$FF_ZSH_WORD_SPLIT_PREFIX"}" != "$cmd" ]; then
        # この hook が前置した文で始まるのに有効と読めない（後ろで unsetopt する等）呼び出しへ重ねて付けない
        # （再検査のたびに書き換えを求めて集約入口の停止へ落ちるのを防ぐ）
        split_on=0
      elif [ "$permission_mode" != bypassPermissions ]; then
        split_on=0
      else
        case "$cmd" in *FF_*_ACK=*) split_on=0 ;; esac
      fi
    fi
    # 履歴修飾子（`$name:r` → `${name}:r`。Issue `#2756`）。走査関数が無い（古いヘルパ）回は修飾子だけを扱わず、
    # glob / 単語分割の書き換えは続ける。
    if [ "$(type -t ff_zsh_modifier_fix_scan 2>/dev/null)" = function ]; then
      mod_fix="$(ff_zsh_modifier_fix_scan "$stripped")" || return 1
    fi
  fi
  fixes="$glob_fix"
  [ -z "$mod_fix" ] || fixes="${fixes:+$fixes
}$mod_fix"
  [ -n "$fixes" ] || [ "$split_on" -eq 1 ] || return 1
  # heredoc-strip は行継続（行末の \ と改行）も畳む。差があるだけでは heredoc と行継続を分けない。
  # 本文の置換はしない。
  if [ -n "$fixes" ] && [ "$has_heredoc" -ne 0 ]; then
    return 1
  fi
  rewritten="$cmd"
  listed=""
  ordered=""
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    word="${line%%"${tab}"*}"
    fix="${line#*"${tab}"}"
    if [ -z "$word" ] || [ "$fix" = "-" ] || [ "$fix" = "$line" ]; then
      if [ -n "$word" ]; then
        rewrite_block_reason="書き換えは一意に決まりません: 語「${word}」は引用・展開を含むか、安全な引用形を組み立てられないため案を出せません。"
      fi
      return 1
    fi
    ordered="${ordered}${#word}${tab}${line}
"
  done <<EOF
$fixes
EOF
  ordered="$(printf '%s' "$ordered" | sort -t "$tab" -k1,1nr)" || return 1
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    line="${line#*"${tab}"}"
    word="${line%%"${tab}"*}"
    fix="${line#*"${tab}"}"
    case "$listed" in *"
${word} → "*) continue ;; esac
    case "$mod_listed" in *"、${word} → "*) continue ;; esac
    total=0
    while IFS= read -r n; do
      [ "${n%%"${tab}"*}" != "$word" ] || total=$((total + 1))
    done <<EOF
$fixes
EOF
    rest="${rewritten//"$word"/}"
    found=$(( (${#rewritten} - ${#rest}) / ${#word} ))
    if [ "$found" -ne "$total" ]; then
      rewrite_block_reason="書き換えは一意に決まりません: 語「${word}」は未引用の検出が ${total} 回ですが、同じ綴りがコマンド中に ${found} 箇所あり、引用の中や別の語の一部まで置換してしまいます。"
      return 1
    fi
    rewritten=${rewritten//"$word"/$fix}
    case "
$mod_fix
" in
      *"
${word}${tab}"*) mod_listed="${mod_listed}、${word} → ${fix}"; continue ;;
    esac
    listed="${listed}
${word} → ${fix}"
  done <<EOF
$ordered
EOF
  [ "$split_on" -eq 0 ] || rewritten="${FF_ZSH_WORD_SPLIT_PREFIX}${rewritten}"
  [ "$rewritten" != "$cmd" ] || return 1
  stripped="$(ff_heredoc_strip "$rewritten")" || return 1
  [ -z "$(ff_zsh_glob_scan "$stripped")" ] || return 1
  if [ "$eq_on" -eq 1 ]; then
    if [ -n "$mod_fix" ]; then
      # 走査の失敗（rc≠0 で stdout が空）を「残り 0 件」と読まない
      mod_rest="$(ff_zsh_modifier_fix_scan "$stripped")" || return 1
      [ -z "$mod_rest" ] || return 1
    fi
    # 単語分割を前置した回は scalar が解消済み（setopt で分割される）。前置していない回に一覧 scalar が残るなら書き換えない
    if ! ff_zsh_word_split_prefixed "$rewritten"; then
      case "$(ff_zsh_expansion_scan "$stripped")" in *scalar-list*) return 1 ;; esac
    fi
  fi
  # 書き換えの通知は種類ごとにセッションで 1 回だけ付ける（Issue `#2616`）。出し済みの回も updatedInput は同じ。
  context=""
  if [ -n "$listed" ] && notice_first zsh-rewrite-quote; then
    listed="${listed#?}"
    listed="${listed//
/、}"
    context="zsh ガード（zsh-nomatch-glob）: zsh で実行されない未引用の語を引用して書き換える候補を作成しました（${listed}）。次の呼び出しからは最初から引用して書いてください。"
  fi
  if [ -n "$mod_listed" ] && notice_first zsh-rewrite-modifier; then
    context="${context}zsh 修飾子ガード: zsh は \`\$name:r\` などの \`:\` + 1 文字を履歴修飾子として値へ当てる（\`\"\$db:refs\"\` は \`:r\` で拡張子を落とす）ため、bash と同じ値になる波括弧の形へ書き換える候補を作成しました（${mod_listed#、}）。次の呼び出しからは \`\${name}:\` の形で書いてください。"
  fi
  # 書き換えを出せたときだけ expansion_warning を消す（jq が失敗して deny へ戻る回は判定不能の通知を残す）
  if [ "$split_on" -eq 1 ]; then
    # 書き換えて入力を変えたことは利用者の画面へ知らせる（セッションで 1 回）
    warning_out=""
    if notice_first zsh-word-split; then
      context="${context}zsh 単語分割ガード: 未引用の名前付き変数（\${NAME} の形）を含む呼び出しを bash と同じ規則で単語分割させるため、呼び出しの先頭に ${FF_ZSH_WORD_SPLIT_PREFIX% } を付ける書き換え候補を作成しました（権限モードが bypassPermissions のときだけ付けます。位置引数の \$1 などだけを含む呼び出しには付きません。外す場合は先頭へ FF_ZSH_EXPANSION_ACK=1）。"
      warning_out="zsh 単語分割ガード: 未引用の変数を bash と同じ規則で単語分割させるため、呼び出しの先頭に ${FF_ZSH_WORD_SPLIT_PREFIX% } を付けました（書き換え候補。採用・実行は再検査と通常の権限判定に従います）。"
    fi
  else
    drop_scalar_warning
    warning_out="$expansion_warning"
  fi
  out="$(printf '%s' "$input" | jq -c --arg command "$rewritten" --arg context "$context" --arg warning "$warning_out" '
    {hookSpecificOutput: ({hookEventName: "PreToolUse", updatedInput: (.tool_input + {command: $command})}
      + (if $context != "" then {additionalContext: ($context + "採用・実行は再検査と通常の権限判定に従います。")} else {} end))}
    + (if $warning != "" then {systemMessage: $warning} else {} end)' 2>/dev/null)" || return 1
  [ -n "$out" ] || return 1
  expansion_warning=""
  expansion_deny=""
  printf '%s\n' "$out"
  exit 0
}

jq_rc=0
cmd="$(printf '%s' "$input" | jq -r 'if (type == "object") and (.tool_name == "Bash") then ((.tool_input // {}) | if type == "object" then (.command // "") else "" end) else "" end | if type == "string" then . else "" end' 2>/dev/null)" || jq_rc=$?
ff_drop_cr cmd  # Windows の jq.exe は改行を \r\n で出す（Issue `#2017`）
if [ "$jq_rc" -ne 0 ]; then
  # rc=5 は入力が JSON でない（対象外として素通し）。それ以外はフィルタ自体の失敗。
  [ "$jq_rc" -eq 5 ] && exit 0
  # 修飾子の候補だけの呼び出し（glob / equals の候補ではない）は止めずに通す（冒頭の fail-open の面）
  [ "$glob_candidate" -eq 0 ] && [ "$rm_candidate" -eq 0 ] && [ -z "$expansion_deny" ] && [ -z "$expansion_warning" ] && exit 0
  deny_unavailable "コマンド本文の取り出し（jq）が失敗しました（rc=${jq_rc}）"
fi
[ -n "$cmd" ] || exit 0

# 候補は `-…=` の右に glob 文字がある形か、`?` の直後に `key=` が続く形（クエリ文字列。Issue `#2138`）。
# 後者を `?` の後ろのどこかの `=` まで広げると `rc=$?; [ "$rc" = 0 ]` も候補になり、ヘルパが
# 壊れた回に判定不能の deny で止まるので、判定ヘルパの述語と同じ並びに絞る。
query_re='[?][A-Za-z_][A-Za-z0-9_-]*='
# `-` → `=` → glob 文字の並びは正規表現で見る。case の `*-*=*'*'*` は、並びが無い入力で bash 3.2 が全部の組を
# 試すため、属性の多い HTML を 64 KB 書くだけで 20 秒かかる（Issue `#3315`）。
option_re='-.*=.*[[*?]'
if ! [[ $cmd =~ $query_re ]] && ! [[ $cmd =~ $option_re ]]; then
  glob_candidate=0
fi
# rm の候補は、語としての `rm`（前後が英数字・`_`・`-` でない。`format` や `git-rm` を数えない）と、`-` の後ろの
# `f`（`-f` / `-rf` / `--force`。オペランドの後ろに書いた回も含む）と、glob 文字の 3 つが揃う呼び出しに絞る
# （判定ヘルパの述語と同じ材料。語の位置と順序は判定ヘルパが見る）
if [ "$rm_candidate" -eq 1 ]; then
  [[ $cmd =~ $rm_word_re ]] || rm_candidate=0
  case "$cmd" in
    *-*f*) : ;;
    *) rm_candidate=0 ;;
  esac
  case "$cmd" in
    *'*'* | *'?'* | *'['*) : ;;
    *) rm_candidate=0 ;;
  esac
fi
[ "$glob_candidate" -eq 1 ] || [ "$rm_candidate" -eq 1 ] || [ "$mod_candidate" -eq 1 ] || [ -n "$expansion_deny" ] || [ -n "$expansion_warning" ] || exit 0

# ---- 抜け道: コマンドの先頭（先頭の空白・タブ・改行だけを剥がす）の FF_ZSH_GLOB_ACK=1 --------
# 先頭の語そのものに限る（guard-exit-code.sh の ACK と同じリテラル判定）。先頭に連なる環境代入を
# 語単位で読み進める形は、`;` を含む語・引用値の中・改行で区切った前の文まで受理してしまう
# （セルフレビューで `X=1; FF_ZSH_GLOB_ACK=1 true; grep …` が通ることを実測した）。
ack_probe="$cmd"
while :; do
  case "$ack_probe" in
    " "* | "	"* | "
"*) ack_probe="${ack_probe#?}" ;;
    *) break ;;
  esac
done
case "$ack_probe" in
  'FF_ZSH_GLOB_ACK=1 '* | 'FF_ZSH_GLOB_ACK=1	'*) exit 0 ;;
esac

# ASDD ゲートが検証不能を返した回は、候補コマンドに限りここで止める（ACK の判定より後 —
# deny 文が案内する「先頭へ FF_ZSH_GLOB_ACK=1」が効く位置）。
# equals だけの候補（`echo ====`。glob の前置フィルタに当たらない）は、ヘルパが返した equals の
# deny（ASDD 検証不能の理由付き）を保留から出す。glob の判定不能 deny には置き換えない。
if [ "$asdd_unverifiable" -eq 1 ] && [ "$glob_candidate" -eq 0 ] && [ "$rm_candidate" -eq 0 ]; then
  exit 0
fi
if [ "$asdd_unverifiable" -eq 1 ]; then
  deny_unavailable "ASDD 設定を検証できません（asdd_hook_enabled rc=${asdd_rc}。.asdd/config.json があるのに node が無い・設定を読めない等）"
fi

hits=""
rm_hits=""
if [ "$glob_candidate" -eq 1 ] || [ "$rm_candidate" -eq 1 ]; then
# ---- heredoc 本文を落とす -----------------------------------------------------
HEREDOC_HELPER="$HELPER_DIR/heredoc-strip.sh"
[ -f "$HEREDOC_HELPER" ] && [ -r "$HEREDOC_HELPER" ] || deny_unavailable "heredoc 除去ヘルパのファイルが無いか読めません（${HELPER_DIR_SHOWN}/heredoc-strip.sh）"
# shellcheck source=../tests/lib/heredoc-strip.sh
. "$HEREDOC_HELPER" 2>/dev/null || deny_unavailable "heredoc 除去ヘルパの読み込みに失敗しました"
[ "$(type -t ff_heredoc_strip 2>/dev/null)" = "function" ] || deny_unavailable "heredoc 除去ヘルパに ff_heredoc_strip がありません"
strip_rc=0
code_only="$(ff_heredoc_strip "$cmd")" || strip_rc=$?
case "$strip_rc" in
  0 | 3) : ;;
  *) deny_unavailable "heredoc 除去（awk）が失敗しました（rc=${strip_rc}）" ;;
esac

# ---- 判定（共有ヘルパへ委ねる） ------------------------------------------------
SCAN_HELPER="$HELPER_DIR/zsh-glob-nomatch.sh"
[ -f "$SCAN_HELPER" ] && [ -r "$SCAN_HELPER" ] || deny_unavailable "判定ヘルパのファイルが無いか読めません（${HELPER_DIR_SHOWN}/zsh-glob-nomatch.sh）"
# shellcheck source=../tests/lib/zsh-glob-nomatch.sh
. "$SCAN_HELPER" 2>/dev/null || deny_unavailable "判定ヘルパの読み込みに失敗しました"
[ "$(type -t ff_zsh_glob_scan 2>/dev/null)" = "function" ] || deny_unavailable "判定ヘルパに ff_zsh_glob_scan がありません"
if [ "$glob_candidate" -eq 1 ]; then
  scan_rc=0
  hits="$(ff_zsh_glob_scan "$code_only")" || scan_rc=$?
  case "$scan_rc" in
    0) : ;;
    4) deny_unavailable "引用・展開（'…' / \"…\" / \${…} / \$(…) / バッククォート）が閉じないまま入力が終わったため、走査を完了できません" ;;
    *) deny_unavailable "判定ヘルパの走査（awk）が失敗しました（rc=${scan_rc}）" ;;
  esac
fi
if [ "$rm_candidate" -eq 1 ]; then
  [ "$(type -t ff_zsh_rm_force_scan 2>/dev/null)" = "function" ] || deny_unavailable "判定ヘルパに ff_zsh_rm_force_scan がありません"
  rm_rc=0
  rm_hits="$(ff_zsh_rm_force_scan "$code_only")" || rm_rc=$?
  case "$rm_rc" in
    0) : ;;
    4) deny_unavailable "引用・展開（'…' / \"…\" / \${…} / \$(…) / バッククォート）が閉じないまま入力が終わったため、走査を完了できません" ;;
    *) deny_unavailable "判定ヘルパの走査（awk）が失敗しました（rc=${rm_rc}）" ;;
  esac
fi
fi
# 未引用 scalar の検出だけの呼び出しも、単語分割の書き換え（Issue `#2491`）を試すために先へ進める。
# 修飾子の候補だけの呼び出しも、`${name}:` への書き換え（Issue `#2756`）を試すために進める（書き換えられなければ従来どおり無出力）。
[ -n "$hits" ] || [ -n "$rm_hits" ] || [ "$mod_candidate" -eq 1 ] || [ -n "$expansion_deny" ] || [ -n "$expansion_warning" ] || exit 0

# ---- rm -f の未引用 glob（公開 https://github.com/feel-flow/ff-dev-toolkit/issues/165） ------------------------
# 入力の書き換え（try_rewrite）へは進めない。try_rewrite と下の deny 文の書き換え案は語を引用する形で、
# 引用した glob は rm -f の対象を「その名前どおりのファイル」へ変え、何も消さずに成功する（Issue が報告した
# 無音の失敗と同じ形になる）。書き換え案は、素の zsh ホストでは zsh の glob 修飾子 (N) か 0 件の glob を許す
# サブシェル・find、Claude Code（nobareglobqual）では (N) を出さずサブシェル・find のみ案内する（Issue `#3292`）。
if [ -n "$rm_hits" ]; then
  rm_is_claude=0
  if is_claude_code_host; then rm_is_claude=1; fi
  rm_listed=""
  rm_n=0
  while IFS= read -r hit_line; do
    [ -n "$hit_line" ] || continue
    rm_n=$((rm_n + 1))
    [ "$rm_n" -le 5 ] || continue
    hit_word="${hit_line%%"${tab}"*}"
    hit_fix="${hit_line#*"${tab}"}"
    if [ "$rm_is_claude" -eq 1 ]; then
      rm_listed="${rm_listed}
  ${hit_word}"
    elif [ "$hit_fix" = "-" ] || [ "$hit_fix" = "$hit_line" ]; then
      rm_listed="${rm_listed}
  ${hit_word}  →  （引用・展開・brace・括弧を含む語、語に続けて ( を書いた語（glob 修飾子・交替・グループ）、末尾が / の語、語頭が = の語のいずれかなので、修飾子を付けた案は出していません。glob 修飾子を書いた語は、その修飾子へ N を足してください（例: x*(.) → x*(.N)）。それ以外は下の 2) か 3) で書き直してください）"
    else
      rm_listed="${rm_listed}
  ${hit_word}  →  ${hit_fix}"
    fi
  done <<EOF
$rm_hits
EOF
  [ "$rm_n" -le 5 ] || rm_listed="${rm_listed}
  （ほか $((rm_n - 5)) 語）"
  rm_also=""
  if [ -n "$hits" ]; then
    rm_also_words=""
    while IFS= read -r hit_line; do
      [ -n "$hit_line" ] || continue
      rm_also_words="${rm_also_words} ${hit_line%%"${tab}"*}"
    done <<EOF
$hits
EOF
    rm_also="
同じ呼び出しには、zsh では必ず 0 件になる未引用 glob（\`-\` で始まる語の \`=\` の右側、または URL のクエリ文字列の形）もあります:${rm_also_words}  →  = の右側を引用してください（例: --include=\"*.md\"。クエリ文字列の形は語全体を引用する: \"repos/o/r/contents/a.md?ref=main\"）。"
  fi
  if [ "$rm_is_claude" -eq 1 ]; then
    rm_detected_label="検出した語"
    rm_choices="  1) サブシェルで 0 件の glob を許してから消す: (setopt null_glob; rm -f <glob>)
  2) 探すディレクトリが既にあるなら find で消す: find <ディレクトリ> -mindepth 1 -maxdepth 1 -name '<glob>' -delete（ディレクトリが無いと find は非 0 で終わるので、初回に無いことがある置き場や zsh 固有の交替パターンには 1) を使います。中身のあるディレクトリに一致すると消せずに非 0 で終わるので、-r 付きの rm の代わりにはなりません）"
  else
    rm_detected_label="検出した語（実値 → 書き換え案）"
    rm_choices="  1) glob に zsh の修飾子 (N) を付ける（上の書き換え案。0 件なら語ごと消え、rm -f はオペランドが無くても成功します）
  2) サブシェルで 0 件の glob を許してから消す: (setopt null_glob; rm -f <glob>)
  3) 探すディレクトリが既にあるなら find で消す: find <ディレクトリ> -maxdepth 1 -name '<glob>' -delete（ディレクトリが無いと find は非 0 で終わるので、初回に無いことがある置き場には 1) か 2) を使います。中身のあるディレクトリに一致すると消せずに非 0 で終わるので、-r 付きの rm の代わりにはなりません）"
  fi
  deny "⚠️ ff-dev-toolkit guard（zsh-nomatch-glob: rm -f の未引用 glob）: このホストの Bash ツールは zsh で動きます（${host_shell}）。\`rm -f\` は「消す対象が無くても成功する」ための指定ですが、zsh は既定（NOMATCH）で 0 件の未引用 glob を \`no matches found\` のエラーにし、\`rm\` を実行しないまま非 0 で終わらせます。初回などで対象がまだ無いと、\`&&\` で続く処理が走りません（\`;\` や改行で続く処理は走るので、結果が一部だけ欠けた形になります）。bash では同じ文字列が通るので、bash 前提で書いたコマンドがここでだけ落ちます。
${rm_detected_label}:${rm_listed}${rm_also}
次のいずれかで書き直してください:
${rm_choices}
glob を引用すると（zsh で noglob を前置しても同じ）glob が展開されず、その名前どおりのファイルだけが対象になります（消したいファイルは消えません）。
誤検知の場合（nonomatch を設定済みのシェル等）は、コマンドの**先頭**へ環境代入を付けて再実行します: FF_ZSH_GLOB_ACK=1 <コマンド>
このガードを止める場合は環境変数 FF_DEV_TOOLKIT_SKIP=zsh-glob を設定します。判定の正本は ${HELPER_DIR_SHOWN}/zsh-glob-nomatch.sh です。"
fi

try_rewrite || true
# 書き換えられなかった保留 expansion_deny（素の zsh の equals、または非 bypassPermissions の scalar-list）はそのまま返す。
# 一意でないと判定した回は、どの語がどの条件かを理由へ足す（Issue `#2817`）。
if [ -n "$expansion_deny" ]; then
  if [ -n "$rewrite_block_reason" ]; then
    expansion_deny_new="$(printf '%s' "$expansion_deny" | jq -c --arg extra "$rewrite_block_reason" '.hookSpecificOutput.permissionDecisionReason = ((.hookSpecificOutput.permissionDecisionReason // "") + " " + $extra)' 2>/dev/null)" || expansion_deny_new=""
    [ -n "$expansion_deny_new" ] && expansion_deny="$expansion_deny_new"
  fi
  expansion_warning=""
  exit 0  # EXIT trap が保留した deny を出す
fi
# glob の検出が無い（scalar の検出だけの）呼び出しは、書き換えられなかったら EXIT trap に任せる
# （値不明 scalar は画面へ出さないので、出るのは判定不能の通知だけ。Issue `#3279`）。
[ -n "$hits" ] || exit 0  # EXIT trap が保留した deny・判定不能の通知を出す

# ---- deny 文（検出した実値と書き換え案。最大 5 語） ---------------------------------
listed=""
hit_n=0
while IFS= read -r hit_line; do
  [ -n "$hit_line" ] || continue
  hit_n=$((hit_n + 1))
  [ "$hit_n" -le 5 ] || continue
  hit_word="${hit_line%%"${tab}"*}"
  hit_fix="${hit_line#*"${tab}"}"
  if [ "$hit_fix" = "-" ] || [ "$hit_fix" = "$hit_line" ]; then
    listed="${listed}
  ${hit_word}  →  = の右側（クエリ文字列の形は語全体）を引用する（引用・展開・brace を含む語、クエリ文字列の形では語頭の ~ / = や直後の & を含む語のいずれかなので、書き換え案は出していません）"
  else
    listed="${listed}
  ${hit_word}  →  ${hit_fix}"
  fi
done <<EOF
$hits
EOF
[ "$hit_n" -le 5 ] || listed="${listed}
  （ほか $((hit_n - 5)) 語）"

deny "⚠️ ff-dev-toolkit guard（zsh-nomatch-glob: 未引用 glob の NOMATCH）: このホストの Bash ツールは zsh で動きます（${host_shell}）。\`-\` で始まる語の \`=\` より右に未引用の glob 文字（\`*\` \`?\` \`[\`）があると、zsh は語全体を「その名前で始まるファイル」を探す glob として評価し、**cwd に \`.md\` などがあっても 0 件**になり（\`--include=\` で始まる名前のファイルが実在しない限り必ず）、\`no matches found\` でその位置から呼び出しが中断されます（その語を含むコマンドと、\`;\` / \`&&\` で続くそれ以降のコマンドは走りません。手前のコマンドは既に走っているので、結果が一部だけ欠けた形になります。\`2>/dev/null\` を付けてもエラーは消えません）。URL のクエリ文字列の形（\`gh api repos/o/r/contents/a.md?ref=main\` のように未引用の \`?\` の直後に \`key=\` が続く語）も同じで、\`?\` が 1 文字の glob になり、その名前のファイルが実在しない限り必ず 0 件になります。bash では同じ文字列が通るので、bash 前提で書いたコマンドがここでだけ落ちます。
検出した語（実値 → 書き換え案）:${listed}
次のいずれかで再実行してください:
  1) = の右側を引用する（上の書き換え案。例: --include=\"*.md\"。クエリ文字列の形は語全体を引用する: \"repos/o/r/contents/a.md?ref=main\"）
  2) bash 前提の複数行の手順は、bash <<'EOF' … EOF で bash に渡す
  3) 誤検知の場合（nonomatch を設定済み・その名前のファイルが実在する等）は、コマンドの**先頭**へ環境代入を付けて再実行する: FF_ZSH_GLOB_ACK=1 <コマンド>
このガードを止める場合は環境変数 FF_DEV_TOOLKIT_SKIP=zsh-glob を設定します。判定の正本は ${HELPER_DIR_SHOWN}/zsh-glob-nomatch.sh です。${rewrite_block_reason:+ ${rewrite_block_reason}}"
