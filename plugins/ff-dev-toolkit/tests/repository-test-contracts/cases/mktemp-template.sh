# shellcheck shell=bash
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する

echo ""
echo "== case 36: テンプレート付き mktemp -d が成功経路で実体を検査しない形の再混入ガード =="

# stdout と stderr を同じ変数へ合流させる形は、mktemp が rc=0 で成功しつつ stderr へ警告を出す
# 環境で変数が「警告文 + 改行 + パス」になる。以後の処理は存在しないパスを掴んで落ちるので、
# 読み手には「一時領域を用意できなかった」ではなく無関係な失敗に見える（実測）。case 15 は
# (a) 失敗理由を捨てる形 と (b) probe のテンプレート明示 しか見ないため、この形は誰も赤にしない。
#
# 判定は 1 行 grep では足りない — 代入の次行以降で実体を見る多行形や、rc を別変数へ退避してから
# 判定する形も「検査済み」に含まれる。同一行に加えて、代入直後 8 行以内の同変数 -d 検査も
# 検査済みと数える。走査対象は tests 直下の verify.sh・cases/*.sh とリポジトリ直下の scripts/*.sh
# （後者には materialize-dev-toolkit-changelog.sh の同型が含まれる）。
_mkchk_repo_root="$(cd "$TESTS_DIR/../../.." && pwd -P)"

# リポジトリ直下の scripts/ は SSOT にしか無い（同期対象の正本
# scripts/sync-dev-toolkit-to-public.sh の PUBLIC_TARGETS は plugins/ 配下の同梱プラグインと
# oss/ff-dev-toolkit で、root scripts/ を含まない）。glob をそのまま渡すと、配布先 checkout では展開されず
# リテラル `…/scripts/*.sh` が awk へ渡り fatal で suite ごと abort する
# （Issue `#1695`。2026-09-16 に公開 CI で実測）。
#
# 配置の判別は review-freeze-contract と同じ独立 2 標識の論理積で行い、**食い違いは赤にする**。
# 単一の存在確認で分岐すると、SSOT 側で scripts/ が改名・移動された回に黙って「配布先扱い」へ
# 落ち、materialize-dev-toolkit-changelog.sh の同型を走査しないまま緑になる（fail-open）。
#   標識 1: root に oss/ff-dev-toolkit がある。oss/ 配下は公開同期時に staging root へ展開
#           される（同期スクリプトの `oss/*` 分岐が tar --strip-components を付ける）ため、
#           配布先にこの path は残らない。
#   標識 2: plugins/ に、公開物へ同梱するプラグイン（_mkchk_bundled_plugins）以外の
#           **プラグイン実体**（.claude-plugin/plugin.json を持つディレクトリ）がある。配布物が
#           収録するのは同梱プラグインだけで、それ以外のプラグインを収録するのはマーケット
#           プレイス型モノレポだけ。同梱プラグインを数えると、公開 checkout も兄弟プラグイン
#           ありになって標識 1 と食い違う（ff-dev-hooks を公開対象へ加えた直後のリリース gate
#           で実測。Issue `#3337`）。素のディレクトリ名で数えると、ツール生成物やスクラッチ
#           ディレクトリが 1 つ増えただけで「改名・移動された可能性」という的外れな
#           診断で赤くなる（レビュー実測）。
#
# 同梱プラグインの名簿は review-freeze-contract と同じ値を持つ。2 つの名簿どうしは比べず、
# SSOT 配置で各 suite がそれぞれ同期スクリプトの --list-targets と照合し、挙がった plugins/<名> が
# すべて自分の名簿に載っていることを確かめる。公開対象へプラグインを足して名簿を直し忘れた回を、
# 公開配置を合成するリリース gate ではなく PR の時点で赤にするため。
#
# **両標識が 0 でも配布先と断定しない。** XOR だけを赤にすると、SSOT 側で oss/ が改名され、かつ
# 同梱外のプラグインが無くなった状態が「標識 0/0 = 配布先」へ黙って落ちる。そこで root scripts/ の
# 実在を配布先方向の反証に使い、配布先の標識なのに scripts/ が在る回も赤にする。
#
# 判定を関数へ切り出しているのは、下の「配置判定の回帰ケース」で合成ツリーに対する判定を
# 固定するため。インラインのままだと、ここで足した分岐を自動で踏む手段が無い（Codex 指摘）。
#   ssot              = SSOT 配置（root scripts/ も走査する）
#   dist              = 配布先 checkout（tests 側だけ走査する）
#   mismatch          = 標識が食い違う
#   ssot-no-scripts   = SSOT 配置なのに scripts/ が無い
#   dist-with-scripts = 配布先の標識なのに root scripts/ が在る
_mkchk_bundled_plugins="ff-dev-toolkit ff-dev-hooks"
_mkchk_layout() {
  local _root="$1" _mark_oss=0 _mark_sibling=0 _d
  if [ -d "$_root/oss/ff-dev-toolkit" ]; then _mark_oss=1; fi
  for _d in "$_root"/plugins/*/; do
    [ -f "${_d}.claude-plugin/plugin.json" ] || continue
    case " $_mkchk_bundled_plugins " in
      *" $(basename "$_d") "*) continue ;;
    esac
    _mark_sibling=1
    break
  done
  if [ "$_mark_oss" -ne "$_mark_sibling" ]; then
    printf 'mismatch\n'
  elif [ "$_mark_oss" -eq 1 ]; then
    if [ -d "$_root/scripts" ]; then printf 'ssot\n'; else printf 'ssot-no-scripts\n'; fi
  else
    if [ -d "$_root/scripts" ]; then printf 'dist-with-scripts\n'; else printf 'dist\n'; fi
  fi
}

_mkchk_verdict="$(_mkchk_layout "$_mkchk_repo_root")"
_mkchk_root_scripts=""
case "$_mkchk_verdict" in
  ssot) _mkchk_root_scripts=1 ;;
  dist) ;;
  mismatch)
    bad "case 36: 配置の判別が食い違います（oss/ff-dev-toolkit の有無と、同梱外のプラグインの有無が別の配置を示す）— どちらかの標識が改名・移動されたか、公開対象に同梱プラグインの名簿（_mkchk_bundled_plugins）に無いプラグインが加わった・plugins/ 直下に想定外のプラグインが増えた可能性。配布先扱いへ倒さず赤にする" ;;
  ssot-no-scripts)
    bad "case 36: ソースリポジトリの配置なのに scripts/ がありません（改名・移動なら本 suite の走査対象も直すこと）" ;;
  dist-with-scripts)
    bad "case 36: 配布先の標識なのに root に scripts/ が在ります（標識側が改名・移動された可能性。走査対象を黙って落とさない）" ;;
  *)
    bad "case 36: 配置の判定結果を解釈できません（${_mkchk_verdict:-空}）" ;;
esac

# 公開対象の一覧（同期スクリプトの --list-targets の出力）を同梱プラグインの名簿と照合する。
# stdout に 1 行で返す: ok <plugins/ の件数> / none（plugins/ の対象が 0 件）/ unlisted <名簿に無い対象…>。
# 0 件を ok にしないのは、一覧の書式が変わった（字下げ・./ 付きなど）回に照合が空振りしたまま
# 緑になるのを防ぐため。判定を関数へ切り出しているのは、下の回帰ケースで合成入力に対する
# 判定を固定するため（実ツリーでは緑の分岐しか踏まない）。
_mkchk_bundled_check() {
  local _targets="$1" _t _n=0 _unlisted=""
  while IFS= read -r _t; do
    case "$_t" in
      plugins/*) ;;
      *) continue ;;
    esac
    _n=$((_n + 1))
    case " $_mkchk_bundled_plugins " in
      *" ${_t#plugins/} "*) ;;
      *) _unlisted="${_unlisted} ${_t}" ;;
    esac
  done <<< "$_targets"
  if [ "$_n" -eq 0 ]; then
    printf 'none\n'
  elif [ -n "$_unlisted" ]; then
    printf 'unlisted%s\n' "$_unlisted"
  else
    printf 'ok %s\n' "$_n"
  fi
}

# SSOT 配置では、公開対象の plugins/<名> がすべて同梱プラグインの名簿に載っていることを確かめる。
# 一覧を取れない・plugins/ の対象が 0 件の回も赤にする（名簿の照合が空振りしたまま緑にしない）。
# 同期プロファイルは ff-dev-toolkit に固定する。環境に FF_SYNC_PLUGIN が残っていると別の plugin の
# 公開対象が返り、誤検知のうえ「名簿へ足す」という誤った直し方を案内してしまうため。
if [ "$_mkchk_verdict" = "ssot" ]; then
  if _mkchk_targets="$(FF_SYNC_PLUGIN=ff-dev-toolkit bash "$_mkchk_repo_root/scripts/sync-dev-toolkit-to-public.sh" --list-targets)"; then
    _mkchk_bundled_verdict="$(_mkchk_bundled_check "$_mkchk_targets")"
    case "$_mkchk_bundled_verdict" in
      "ok "*)
        ok "case 36: 公開対象の plugins/ 配下 ${_mkchk_bundled_verdict#ok } 件がすべて同梱プラグインの名簿に載っている" ;;
      none)
        bad "case 36: 同期スクリプトの公開対象に plugins/ 配下が 1 件もありません（一覧の書式が変わった可能性。名簿の照合を空振りさせない）" ;;
      "unlisted "*)
        bad "case 36: 公開対象のプラグインが同梱プラグインの名簿（_mkchk_bundled_plugins）にありません:${_mkchk_bundled_verdict#unlisted} — 名簿へ足さないと公開 checkout で配置の判別が食い違い、リリース gate の public-layout が赤になる（review-freeze-contract の名簿も同じ値へ直すこと）" ;;
      *)
        bad "case 36: 名簿照合の結果を解釈できません（${_mkchk_bundled_verdict:-空}）" ;;
    esac
  else
    bad "case 36: 同期スクリプトの --list-targets を実行できません（公開対象と同梱プラグインの名簿を照合できない）"
  fi
fi

# 走査本体。引数のファイルを読み、未検査を「UNCHECKED <path>:<行>」、総数を「TOTAL <n>」で出す。
_mkchk_scan() {
  awk '
    function report(  i, j, line, var, checked) {
      for (i = 1; i <= n; i++) {
        line = L[i]
        if (line ~ /^[[:space:]]*#/) continue
        if (line !~ /mktemp -d "/) continue
        if (line !~ /2>&1/) continue
        total++
        if (line ~ /\[[[:space:]]*!?[[:space:]]*-d[[:space:]]/) continue
        var = ""
        if (match(line, /[A-Za-z_][A-Za-z_0-9]*="\$\(mktemp -d/)) {
          var = substr(line, RSTART, RLENGTH)
          sub(/="\$\(mktemp -d$/, "", var)
        }
        checked = 0
        if (var != "") {
          for (j = i + 1; j <= i + 8 && j <= n; j++) {
            if (index(L[j], "-d \"$" var "\"") > 0 || index(L[j], "-d \"${" var "}\"") > 0) {
              checked = 1
              break
            }
          }
        }
        if (checked == 0) printf "UNCHECKED %s:%d\n", fname, i
      }
    }
    FNR == 1 { if (n > 0) report(); n = 0; fname = FILENAME }
    { L[++n] = $0 }
    END { if (n > 0) report(); printf "TOTAL %d\n", total }
  ' "$@"
}
# 件数だけを取り出す（grep -c は 0 件で rc=1 になり set -e に触れるので awk で数える）。
_mkchk_count() { printf '%s\n' "$1" | awk '$1 == "UNCHECKED" { n++ } END { print n + 0 }'; }

# **glob は必ず nullglob 下で配列へ展開し、0 件を明示的に赤にする。** 一致 0 件の glob を
# そのまま awk へ渡すと、リテラル文字列をファイル名として開こうとして fatal で suite ごと
# abort する — Issue `#1695` の実体がこれで、下限判定には**到達しない**（0 件は下限では捕まらない）。
# 下限が守るのは「1 件以上残ったまま縮退した」回だけである。tests 側の glob も同じ形なので
# 併せて塞ぐ（片方だけ直すと、次に TESTS_DIR の解決が壊れた回に同じ読み違いを再演する）。
# 公開ワークフローの suite 集合の組み立ても同じ nullglob + 0 件ガードの形を採っている。
# shopt -p は当該オプションが off のとき非 0 を返す。set -e 下では代入ごと落ちるので
# 明示的に握る（保存の失敗は復元の失敗であって検査の失敗ではない）。
_mkchk_saved_nullglob="$(shopt -p nullglob || true)"
shopt -s nullglob
# cases/ は verify.sh から分けた検査本体（Issue `#2692`）。ここを外すと移した mktemp が走査から落ちる。
_mkchk_targets=("$TESTS_DIR"/*/verify.sh "$TESTS_DIR"/*/cases/*.sh)
if [ -n "$_mkchk_root_scripts" ]; then
  _mkchk_targets+=("$_mkchk_repo_root"/scripts/*.sh)
fi
eval "$_mkchk_saved_nullglob"

if [ "${#_mkchk_targets[@]}" -eq 0 ]; then
  bad "case 36: 走査対象が 0 件（glob が 1 件も一致しない）— この検査は成立していない"
  _mkchk_out="TOTAL 0"
else
  _mkchk_out="$(_mkchk_scan "${_mkchk_targets[@]}")"
fi
_mkchk_total="$(printf '%s\n' "$_mkchk_out" | awk '$1 == "TOTAL" { print $2 + 0 }')"
_mkchk_bad="$(_mkchk_count "$_mkchk_out")"
# 下限は配置によらず 1 本にする。母集団の差は実測で 1 件だけ（SSOT 51 / 配布先 50。root
# scripts/ 側の寄与が 1 件）なので、配置別に緩い下限を置くと「配布先だけ半分の欠落を許す」
# ことになり、最も守りたい退行の回に最も緩くなる（レビュー実測）。
if [ "${_mkchk_total:-0}" -lt 30 ]; then
  bad "テンプレート付き mktemp -d を ${_mkchk_total:-0} 件しか走査できなかった（下限 30。この検査は成立していない）"
elif [ "$_mkchk_bad" -eq 0 ]; then
  ok "成功経路で実体を検査しない mktemp -d が無い（${_mkchk_total} 件走査）"
else
  bad "成功経路で実体（-d）を検査しない mktemp -d が再混入した"
  printf '%s\n' "$_mkchk_out" | awk '$1 == "UNCHECKED" { print "    | " $2 }' >&2
fi

# 配置判定の回帰ケース。上の分岐は通常の checkout では 1 つしか踏まれないため、合成ツリーで
# 5 通りすべての判定を固定する。これが無いと、配布先での未展開 glob による中断や、標識が
# 片方だけ立った回の誤った成功判定が再発しても検出できない（Codex 指摘）。
_mkchk_lx="$RUN_WORK/ff-mkchk-layout"
rm -rf "$_mkchk_lx"
# 合成ツリーを 1 つ作る。$1 = 名前 / $2 = oss を置くか / $3 = 兄弟プラグインを置くか /
# $4 = root scripts/ を置くか。プラグイン実体は .claude-plugin/plugin.json の実在で数えるので、
# 兄弟側にもそれを置く（素のディレクトリでは標識にならないことも下で対照にする）。
_mkchk_mktree() {
  local _name="$1" _oss="$2" _sib="$3" _scr="$4" _r="$_mkchk_lx/$1"
  mkdir -p "$_r/plugins/ff-dev-toolkit/.claude-plugin"
  printf '{}\n' > "$_r/plugins/ff-dev-toolkit/.claude-plugin/plugin.json"
  [ "$_oss" = "yes" ] && mkdir -p "$_r/oss/ff-dev-toolkit"
  if [ "$_sib" = "yes" ]; then
    mkdir -p "$_r/plugins/other-plugin/.claude-plugin"
    printf '{}\n' > "$_r/plugins/other-plugin/.claude-plugin/plugin.json"
  fi
  [ "$_scr" = "yes" ] && mkdir -p "$_r/scripts"
  printf '%s\n' "$_r"
}
_mkchk_expect_layout() {
  local _label="$1" _root="$2" _want="$3" _got
  _got="$(_mkchk_layout "$_root")"
  if [ "$_got" = "$_want" ]; then
    ok "配置判定: ${_label} → ${_want}"
  else
    bad "配置判定: ${_label} は ${_want} を期待したが ${_got} だった"
  fi
}
_mkchk_expect_layout "SSOT（oss + 兄弟プラグイン + scripts）" \
  "$(_mkchk_mktree ssot yes yes yes)" ssot
_mkchk_expect_layout "配布先（oss なし + 同梱外のプラグインなし + scripts なし）" \
  "$(_mkchk_mktree dist no no no)" dist
_mkchk_expect_layout "標識の食い違い（oss だけ）" \
  "$(_mkchk_mktree mismatch-oss yes no no)" mismatch
_mkchk_expect_layout "標識の食い違い（兄弟プラグインだけ）" \
  "$(_mkchk_mktree mismatch-sib no yes no)" mismatch
_mkchk_expect_layout "SSOT 配置なのに scripts/ が無い" \
  "$(_mkchk_mktree ssot-no-scripts yes yes no)" ssot-no-scripts
_mkchk_expect_layout "配布先の標識なのに root scripts/ が在る" \
  "$(_mkchk_mktree dist-with-scripts no no yes)" dist-with-scripts
# 標識 2 が「プラグイン実体」を数えていることの負の対照。plugin.json を持たない素の
# ディレクトリは標識にならない（ツール生成物で誤って mismatch にしない）。
_mkchk_lx_bare="$(_mkchk_mktree bare-dir no no no)"
mkdir -p "$_mkchk_lx_bare/plugins/tmp-artifact"
_mkchk_expect_layout "配布先 + plugins/ 直下の素のディレクトリ" "$_mkchk_lx_bare" dist
# 同梱プラグイン（ff-dev-hooks）は標識 2 に数えない。公開 checkout は ff-dev-toolkit と
# ff-dev-hooks を収録するので、これを兄弟と数えると配布先が mismatch になる（Issue `#3337`）。
_mkchk_lx_hooks="$(_mkchk_mktree dist-bundled no no no)"
mkdir -p "$_mkchk_lx_hooks/plugins/ff-dev-hooks/.claude-plugin"
printf '{}\n' > "$_mkchk_lx_hooks/plugins/ff-dev-hooks/.claude-plugin/plugin.json"
_mkchk_expect_layout "配布先（oss なし + 同梱の ff-dev-hooks + scripts なし）" "$_mkchk_lx_hooks" dist
# 同梱プラグインだけでは SSOT の標識にならない。oss だけが立つ配置は従来どおり mismatch。
_mkchk_lx_oss_hooks="$(_mkchk_mktree oss-bundled-only yes no yes)"
mkdir -p "$_mkchk_lx_oss_hooks/plugins/ff-dev-hooks/.claude-plugin"
printf '{}\n' > "$_mkchk_lx_oss_hooks/plugins/ff-dev-hooks/.claude-plugin/plugin.json"
_mkchk_expect_layout "oss + 同梱の ff-dev-hooks だけ（同梱外の兄弟なし）" "$_mkchk_lx_oss_hooks" mismatch
# 同梱プラグインと並んで同梱外の兄弟が立てば、oss が無い配置は mismatch のまま。
_mkchk_lx_hooks_sib="$(_mkchk_mktree dist-bundled-and-sibling no yes no)"
mkdir -p "$_mkchk_lx_hooks_sib/plugins/ff-dev-hooks/.claude-plugin"
printf '{}\n' > "$_mkchk_lx_hooks_sib/plugins/ff-dev-hooks/.claude-plugin/plugin.json"
_mkchk_expect_layout "oss なし + 同梱の ff-dev-hooks + 同梱外の兄弟" "$_mkchk_lx_hooks_sib" mismatch

# 名簿照合の回帰ケース。実ツリーでは緑の分岐しか踏まないため、合成した一覧で赤の分岐
# （名簿に無い対象・plugins/ の対象 0 件・書式の変化）を固定する。
_mkchk_expect_bundled() {
  local _label="$1" _input="$2" _want="$3" _got
  _got="$(_mkchk_bundled_check "$_input")"
  if [ "$_got" = "$_want" ]; then
    ok "名簿照合: ${_label} → ${_want}"
  else
    bad "名簿照合: ${_label} は ${_want} を期待したが ${_got} だった"
  fi
}
_mkchk_expect_bundled "現在の公開対象（ff-dev-toolkit / oss / ff-dev-hooks）" \
  $'plugins/ff-dev-toolkit\noss/ff-dev-toolkit\nplugins/ff-dev-hooks' "ok 2"
_mkchk_expect_bundled "名簿に無いプラグインが公開対象に加わる" \
  $'plugins/ff-dev-toolkit\noss/ff-dev-toolkit\nplugins/ff-dev-hooks\nplugins/new-plugin' "unlisted plugins/new-plugin"
_mkchk_expect_bundled "plugins/ の対象が無い" "oss/ff-dev-toolkit" none
_mkchk_expect_bundled "./ 付きに書式が変わる" $'./plugins/ff-dev-toolkit\n./plugins/ff-dev-hooks' none
_mkchk_expect_bundled "空の一覧" "" none
rm -rf "$_mkchk_lx"

# 検出器そのものが効くことを変異 fixture で実測する（構造検査が空振りしていないこと）。この
# verify.sh の複製から成功経路の -d 検査だけを落とし、複製を走査して赤くなることを見る。
_mkchk_fx="$RUN_WORK/ff-mktemp-template-check"
rm -rf "$_mkchk_fx"
mkdir -p "$_mkchk_fx"
cp "$TESTS_DIR/run-all/verify.sh" "$_mkchk_fx/control.sh"
sed -E 's/ && \[ -d "\$[A-Za-z_][A-Za-z_0-9]*" \]//' "$_mkchk_fx/control.sh" > "$_mkchk_fx/mutated.sh"
if cmp -s "$_mkchk_fx/control.sh" "$_mkchk_fx/mutated.sh"; then
  bad "変異 fixture を生成できなかった（検出力を測れていないので 0 件は主張できない）"
else
  _mkchk_ctl_bad="$(_mkchk_count "$(_mkchk_scan "$_mkchk_fx/control.sh")")"
  _mkchk_mut_bad="$(_mkchk_count "$(_mkchk_scan "$_mkchk_fx/mutated.sh")")"
  if [ "$_mkchk_ctl_bad" -eq 0 ]; then
    ok "変異前の複製は 0 件（赤くなる理由が変異そのものであることの対照）"
  else
    bad "変異前の複製が既に ${_mkchk_ctl_bad} 件（対照が成立していない）"
  fi
  if [ "$_mkchk_mut_bad" -gt 0 ]; then
    ok "成功経路の -d 検査を落とした複製を未検査として検出する（検出力の実測）"
  else
    bad "-d 検査を落としても検出できない（この検査は空振りする）"
  fi
fi
rm -rf "$_mkchk_fx"

# suite-cases-end: mktemp-template.sh
