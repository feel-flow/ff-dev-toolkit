#!/usr/bin/env bash
#
# 実行環境の MULTI_AGENT_* からのテスト分離（Issue #374 / #378）。
#
# MULTI_AGENT_MODEL_* / MULTI_AGENT_CODEX_PROFILE などは利用者が設定する正規の
# 設定つまみなので、export 済みの環境で suite を走らせると「env 未設定」前提の
# アサーションが崩れて恒常赤になる。orchestrator / アダプタの起動時に env -u で
# 明示的に取り除き、前提を仮定するのではなく作る（初出は adapter-model-args、
# PR #379）。
#
# 公開関数:
#   build_isolate_env "SENTINEL..." FILE...
#     FILE... から _?(MULTI_AGENT|FF_TIMEOUT)_[A-Z0-9_]+ を動的抽出し、グローバル配列
#     ISOLATE_ENV に env(1) 用の「-u VAR」列を組み立てる。第 1 引数は空白区切りの
#     センチネル列（後述）。
#   run_isolated [NAME=VALUE ...] COMMAND...
#     ISOLATE_ENV の除去を適用してコマンドを起動する。env は -u の除去を先に、
#     NAME=VALUE の代入を後に適用するため、ケース固有の env 上書きはそのまま効く。
#   unset_isolated_vars
#     **現在のシェル**で同じ変数を unset する。suite が `( source ... ; f )` の形で
#     関数を直接呼ぶ経路は env -u が構造的に届かないため、この入口で落とす。
#     抽出結果（ISOLATE_ENV）を再利用するので、名簿は 1 つのまま。
#
#     **呼ぶ場所は「suite の先頭で 1 回」。** subshell の内側で呼んではいけない。
#     内側から見ると、ホスト由来の値と `VAR=v f ...` というケース固有の前置代入は
#     区別がつかず、後者まで消える。そうなるとテストシームが既定値へ戻り、
#     **シーム自体が壊れても検査が通る**（実測: FF_TIMEOUT_KILL_GRACE=2 を渡した
#     ケースが既定 10 秒で走り、経過が 4 行 → 12 行へ伸びたまま pass した）。
#     先頭で 1 回落としておけば前置代入は代入として subshell へ届くので、
#     run_isolated と同じ意味論（ホストの値は除く / ケース固有の上書きは通す）になる。
#   unset_prompt_env_vars
#     build_prompt をサブシェルで直呼びする suite 向けに、プレフィックスを持たない
#     名簿（DIFF_FILE / STAGED_DIFF / INCLUDE_DIFF / CHANGED_FILES）を現在のシェル
#     （通常は gen_prompt のサブシェル内）で unset する。名簿は本 lib のこの関数
#     だけが持つ（Issue #769）。上の unset_isolated_vars と違い ISOLATE_ENV に依存
#     せず、呼ぶ場所も gen_prompt サブシェルの内側でよい（固定名簿の unset だけで、
#     ケース固有の前置代入を消す副作用は無い）。
#   isolate_hook_env "SENTINEL..." HOOK
#     guard 系 suite（hook を stdin JSON で駆動する suite）向けの入口（Issue `#1808`）。
#     HOOK と、HOOK から辿れる同梱ファイル（本文に `/x.sh` の形で現れ、`hooks/` /
#     `tests/lib/` / `scripts/`（と multi-agent.sh の構成ファイル `scripts/lib/multi-agent-*.sh`）の
#     どこかに実在するものを推移的に閉じた集合。変数経由の
#     `"$HELPER_DIR/x.sh"` もファイル名で辿る）から
#     _?(FF|CLAUDE)_[A-Z0-9_]+ を動的抽出して ISOLATE_ENV を組み、**現在のシェルで
#     unset する**（build + unset_isolated_vars を 1 回で行う）。hook は解除変数
#     （FF_DEV_TOOLKIT_SKIP / FF_*_ACK と、FF_DEV_TOOLKIT_SKIP_ で始まる撤去した旧名）と
#     テストシーム（FF_HEREDOC_AWK / FF_LEX_AWK / FF_WRITE_SCAN_* 等）を環境から読む
#     ので、ホストに 1 つでも残っていると「deny される」前提の針が黙って崩れる
#     （実測: 走行中ロックの ACK（改名前の名前）を 1 にすると guard-review-in-flight が 229 件赤）。
#     **呼ぶ場所は suite の先頭で 1 回**（unset_isolated_vars と同じ理由。ケース固有の
#     `NAME=v bash "$TARGET"` / `env NAME=v ...` はその後に代入として届く）。
#     SENTINEL は HOOK 自身の解除変数を渡す（抽出が空振りしたら fail-closed で止まる）。
#     allowlist（env -i）にしない理由: 起動経路が run_hook 以外にも直書き・コピー先の
#     hook・ff_asdd_drain_probe と多数あり、呼び出し点ごとの env -i は 1 箇所の書き漏れで
#     穴が開く。PATH / HOME / TMPDIR / LANG を落とすと git / jq / node / awk の前提も
#     崩れる（ACE-1818-4 の LC_ALL と同じ種類の非決定）。hook 実装が読む名前を実装から
#     抽出する方式なら、hook へ新しいつまみを足しても名簿が黙って漏れない。
#
# 保証の境界（ここに書いていない保護は無い）:
#   - **プレフィックスを持たない build_prompt の入力は unset_prompt_env_vars が落とす。**
#     build_prompt をサブシェルで直呼びする suite（adapter-prompt-guard /
#     review-diff-scope / review-capture-fail-loud）は、各自の gen_prompt からこの
#     関数を呼ぶ。名簿は本 lib の 1 箇所だけにあり、suite ごとには手書きしない
#     （Issue #769 で一元化。以前は各 suite の手書き名簿で、ずれても本 lib は
#     何も言えなかった）。
#   - 対象は MULTI_AGENT_* / FF_MULTI_AGENT_* / FF_TIMEOUT_* の 3 プレフィックスで、**先頭の
#     アンダースコア 1 つを含む形**（_FF_TIMEOUT_* / _MULTI_AGENT_*）まで。後者は
#     adapter-common.sh の Test seam（FF_TIMEOUT_KILL_GRACE / FF_TIMEOUT_REASON_FILE /
#     _FF_TIMEOUT_REASON_EXIT_TRAP）で、ホストが export していると timeout 判定が
#     反転する（実測: FF_TIMEOUT_KILL_GRACE=1 で multi-agent-timeout が rc=1）。Issue #381。
#
#     先頭アンダースコアを取りこぼさないこと。grep -o は左に語境界を持たないので、
#     `_?` を付けないと `_FF_TIMEOUT_REASON_EXIT_TRAP` から **実在しない**
#     `FF_TIMEOUT_REASON_EXIT_TRAP` を切り出し、名簿には載るのに実体は素通りする。
#     この取りこぼしはセンチネル検査にも掛からない（載っている名前は存在するため）。
#     実測: `_FF_TIMEOUT_REASON_EXIT_TRAP=1` を export すると、アダプタが
#     clear_timeout_reason の EXIT トラップを張らず、suite が「成功パスで reason
#     ファイルが残留（#266 の退行）」として赤くなる — env 汚染が製品退行として
#     誤報告される、本ライブラリが潰そうとしている形そのもの。
#   - **保護されるのは「渡した FILE... の中に現れる名前」だけ。** プレフィックスに
#     合致しても、抽出源に出てこない変数は名簿に載らない。呼び出し側が
#     orchestrator しか渡していなければ FF_TIMEOUT_* の分離は**空振りする**
#     （実測: multi-agent.sh に FF_TIMEOUT の出現は 0 件。したがって
#     `build_isolate_env "MULTI_AGENT_CONFIG" "$MULTI_AGENT"` だけを呼ぶ suite は
#     MULTI_AGENT_* しか分離していない）。名簿は suite ごとに非対称であり、
#     アダプタを起動する suite は抽出源にアダプタ実装も渡すこと。
#     渡したファイルの basename が adapter-common.sh のときは、入口の
#     ADAPTER_COMMON_PARTS も同じ抽出に含める。FF_TIMEOUT_* は構成ファイル側に
#     あり、入口だけを見ると分離が空になる（ADR-075）。
#   - isolate_hook_env は例外で、HOOK の参照閉包に現れる FF_* / CLAUDE_* を全部落とす
#     （hook の読む名前だけが抽出源なので、suite 自身の前提変数は通常現れない）。ただし
#     FF_RUN_ALL_* と FF_REACHED_END は抽出されても名簿から外す（run-all の入れ子ガードと
#     途中死センチネル。hook の注釈が綴りを引用するだけで名簿へ入るのを防ぐ）。参照先の
#     ファイルが実在しない参照（hook が走査対象として名指しする利用者側のパス等）は
#     辿らない。プレフィックスを持たない HOME / SHELL / TMPDIR は isolate_hook_env でも
#     落とさない（suite が必要な値を各ケースで明示する）。
#   - **FF_ 全体は対象にしない。** FF_RUN_ALL_NESTED（入れ子ガード）・
#     FF_DEV_TOOLKIT_ROOT（シムの探索先）・FF_REACHED_END（途中死センチネル）など、
#     取り除くと suite 自身の前提が壊れる変数が同じプレフィックスに同居している。
#     広げるときは「取り除いて安全か」を変数ごとに確かめること。
#   - **プレフィックスを持たない実行環境つまみは対象外。** REVIEW_TIMEOUT
#     （adapter-common.sh の `TIMEOUT="${REVIEW_TIMEOUT:-900}"`）は現存し、
#     依然として分離されていない。この節は「守られていないもの」を数える場所でも
#     あるので、対象外を消さないこと。
#   - run_isolated はサブプロセス起動にしか効かない。suite がプロセス内で
#     source して関数を直接呼ぶ経路には届かない（構造的に env -u が届かない）。
#     呼び出し側がその経路を持つなら unset_isolated_vars を使う。置く場所は
#     **suite の先頭で 1 回**であって「source の直前」ではない — 詳細は上の
#     unset_isolated_vars の項を参照。
#
# 設計メモ（PR #379 のレビュー済み設計を踏襲）:
#   - 一覧は実装から動的に抽出する — 変数が増えてもここが黙って漏れない。この
#     保証は実装が変数名をリテラルで書いている限りにおいて成立する（間接展開で
#     変数名を組むと抽出を逃れる）。コメント中の例示名も拾うが、未設定変数への
#     -u は無害なので過剰包含で安全側に倒す。
#   - grep はファイルの一部が読めなくても残りを部分出力して非 0(>1) で終わる。
#     「該当なし(rc=1)」だけを許容し、rc>=2 は分離リストの黙った欠落として
#     fail-closed で止める。
#   - 抽出後の整形は builtin のみで行い、一時ファイル・heredoc・追加プロセスを
#     使わない。bash 3.2 以前は heredoc/here-string が一時ファイルを要求するため、
#     read-only 環境で suite の skip 判定に到達する前に lib が落ちる（run-all.sh
#     の read-only friendliness 方針と同じ理由）。パイプ整形（sort 等）を挟まない
#     のも同様で、リダイレクト内のコマンド置換の失敗 rc は set -e / pipefail の
#     どちらにも伝播しない。
#   - 抽出が空振りすると分離が静かに消えて設定済み環境で恒常赤へ戻るため、
#     既知の変数名 SENTINEL の存在を fail-closed で検査する（変数名リテラルは
#     実装との突き合わせを兼ねる。実装側で改名したら呼び出し側の SENTINEL も
#     更新する）。センチネルは抽出対象のソース群ごとに 1 つずつ渡す — 複数の
#     ソースを混ぜて抽出する場合、片方のソースだけ引数から落ちても他方由来の
#     単一センチネルでは検出できない（orchestrator + アダプタを混ぜる suite は
#     orchestrator 専用変数とアダプタ変数の 2 本を渡す）。
#
# 運用注記: 本ファイルは source される前提（実行ビット不要）。呼び出し側は
# `# shellcheck source=` directive で本ファイルを指す。

# 変異試験は本ファイルだけを一時ディレクトリへ写す。隣に helper が無い写しでは
# source しない（adapter-common.sh を渡したときだけ fail-closed で止める）。
_ff_ac_sources_lib="${BASH_SOURCE[0]%/*}/adapter-common-sources.sh"
if [ -f "$_ff_ac_sources_lib" ]; then
  # shellcheck source=adapter-common-sources.sh
  . "$_ff_ac_sources_lib"
fi
unset _ff_ac_sources_lib

build_isolate_env() {
  local sentinels="$1"; shift
  local IFS=$' \t\n'
  local raw var s seen grep_rc=0
  local arg base scan_i part
  local scan_files=()
  # 入口 adapter-common.sh を渡した呼び出しは、構成ファイルを渡し忘れても
  # FF_TIMEOUT_* の分離が空にならない。basename が adapter-common.sh のときだけ辿る
  # （selftest の fixture など別名のファイルは対象外）。
  for arg in "$@"; do
    scan_files+=("$arg")
    base="${arg##*/}"
    if [ "$base" = "adapter-common.sh" ]; then
      if ! declare -F ac_sources_load >/dev/null 2>&1; then
        echo "✗ build_isolate_env: adapter-common.sh の構成ファイルを辿る helper がありません（分離が入口だけで空になる）" >&2
        exit 1
      fi
      ac_sources_load "$arg"
      scan_i=0
      for part in "${AC_SOURCES[@]}"; do
        if [ "$scan_i" -eq 0 ]; then
          scan_i=1
          continue
        fi
        scan_files+=("$part")
      done
    fi
  done
  # FF_MULTI_AGENT を独立の選択肢として先に並べる。MULTI_AGENT だけだと
  # FF_MULTI_AGENT_IGNORE_PATHS から `_MULTI_AGENT_IGNORE_PATHS`（実在しない名前）を
  # 切り出し、名簿には載るのに実体（FF_ 付き）が素通りする — ホストがこの変数を
  # export していると revision-guard 系 suite の判定が変わり、env 汚染が製品退行として
  # 誤報告される（Issue #747。_FF_TIMEOUT_* の取りこぼしと同じ形）。
  raw="$(grep -hoE '_?(FF_MULTI_AGENT|MULTI_AGENT|FF_TIMEOUT)_[A-Z0-9_]+' "${scan_files[@]}")" || grep_rc=$?
  if [ "$grep_rc" -gt 1 ]; then
    echo "✗ 実装からの MULTI_AGENT_* / FF_MULTI_AGENT_* / FF_TIMEOUT_* 抽出が失敗しました（grep rc=${grep_rc}）。部分的な読み取り失敗は分離リストの黙った欠落になるため続行しない" >&2
    exit 1
  fi
  # 重複除去は builtin のみで行う（設計メモ参照）。$raw の値は抽出パターン上
  # [A-Z0-9_]+ に限られるため、無クォート展開でも語分割・glob の危険はない。
  ISOLATE_ENV=()
  seen=" "
  for var in $raw; do
    case "$seen" in *" $var "*) continue ;; esac
    seen="${seen}${var} "
    ISOLATE_ENV+=(-u "$var")
  done
  # L4 宣言（ADR-087）の撤去した旧名（FF_DEV_TOOLKIT_SKIP_ で始まる名前）も、いまシェルにあるものを
  # 全部落とす。codex-auto-update の旧名は値が空でなければ codex の自動更新を止めるので、ホストに残って
  # いると更新を期待するケースが赤になる。ケースが run_isolated の引数で渡す値は env が -u の後に足すので残る。
  for var in ${!FF_DEV_TOOLKIT_SKIP_@}; do
    case "$seen" in *" $var "*) continue ;; esac
    seen="${seen}${var} "
    ISOLATE_ENV+=(-u "$var")
  done
  # 主担当ホストの印も落とす（Issue `#2810`）。自ホスト専用のレーン（antigravity-cli）のアダプタは、
  # 他ホストの印（CLAUDECODE=1 / CODEX_THREAD_ID / GROK_AGENT）が立つと CLI を起動しないので、
  # suite を Claude Code / Codex / grok の中から回すと継承された印で結果が変わる。名前は
  # review-route.sh の主担当判定と adapter-common-cli.sh の adapter_foreign_host_marks と同じ。
  # 印を前提にするケースは run_isolated の引数（CLAUDECODE=1 等）で明示する — env は -u の後に足す。
  for var in CLAUDECODE CODEX_THREAD_ID GROK_AGENT ANTIGRAVITY_AGENT; do
    case "$seen" in *" $var "*) continue ;; esac
    seen="${seen}${var} "
    ISOLATE_ENV+=(-u "$var")
  done
  for s in $sentinels; do
    # センチネル名自体の検査: 抽出パターン外の名前（typo・glob メタ文字）は
    # 原理的に一致しえず、case パターンでの無クォート展開も安全でなくなる。
    case "$s" in
      MULTI_AGENT_*|FF_MULTI_AGENT_*|FF_TIMEOUT_*|_MULTI_AGENT_*|_FF_MULTI_AGENT_*|_FF_TIMEOUT_*) : ;;
      *)
        echo "✗ センチネル名 '${s}' が MULTI_AGENT_* / FF_MULTI_AGENT_* / FF_TIMEOUT_*（先頭 _ 可）の形ではありません（呼び出し側の指定ミス）" >&2
        exit 1 ;;
    esac
    case "$s" in
      *[!A-Z0-9_]*)
        echo "✗ センチネル名 '${s}' に変数名として不正な文字が含まれています（呼び出し側の指定ミス）" >&2
        exit 1 ;;
    esac
    case " ${ISOLATE_ENV[*]-} " in
      *" $s "*) : ;;
      *)
        echo "✗ 分離リストにセンチネル ${s} がありません。抽出対象のソース指定が欠けたか、抽出が空振りしたか、実装側でこの変数名が改名された（改名時は呼び出し側のセンチネル参照も更新する）。いずれでも実行環境からの分離を保証できないため続行しない" >&2
        exit 1 ;;
    esac
  done
}

# 名簿が無い状態を fail-open で通さない。`env ${ISOLATE_ENV[@]+...}` と書くと
# 未設定時に -u が 1 つも渡らず、**分離が静かに消えたまま rc=0 で成功する**（実測:
# build_isolate_env を呼ばずに run_isolated すると MULTI_AGENT_CONFIG が素通りし、
# 診断も出ない）。これは呼び出し側から build_isolate_env の 1 行を消す変異が
# クリーンな環境で生存することを意味する。unset_isolated_vars 側は同じ状態を
# fail-closed で弾いており、その非対称がちょうど検出力の穴になっていた。
#
# 空を先に弾いてから素の "${ISOLATE_ENV[@]}" を展開する。bash 3.2 は **空配列**でも
# `ISOLATE_ENV[@]: unbound variable` で落ちるため素の展開は単体では使えないが、
# 空を除外した後なら安全（実測）。
run_isolated() {
  if [ -z "${ISOLATE_ENV[*]+x}" ]; then
    echo "✗ run_isolated: 分離リストが空です（build_isolate_env を呼んでいない、または抽出結果が空）" >&2
    exit 1
  fi
  # FF_MULTI_AGENT_LOAD_PER_CORE=0: multi-agent.sh の起動前負荷判定（ホストの load
  # average が閾値を超えると並列を逐次へ倒す）を止める。全件ゲート自体がホストの負荷を
  # 上げるので、判定を生かしたままだと「並列で起動する」「待機行の直前にバナー」等を
  # 固定する suite が負荷次第で赤になる。判定そのものは multi-agent-load-gate suite が
  # 注入値で固定する。代入は "$@" より前に置く — env は後の代入が勝つので、ケース固有の
  # FF_MULTI_AGENT_LOAD_PER_CORE=<n> はそのまま効く。ただし呼び出し側の先頭の `-u NAME`
  # は env のオプションなので代入より前へ残す（代入の後ろに置くと env はそれをコマンド名と
  # 読み、rc=127 で落ちる）。
  local _ri_opts=()
  while [ $# -ge 2 ] && [ "$1" = "-u" ]; do
    _ri_opts+=("$1" "$2")
    shift 2
  done
  # MULTI_AGENT_LANE_PRECHECK=off も同じ理由の既定。起動前のレーン確認（Issue `#2044`）は副担当の
  # CLI を `codex app-server` / `claude auth status` で 1 回起動するので、stub の起動回数や引数を
  # 数える suite がそれを数えてしまう。確認の契約は multi-agent-lane-precheck suite が
  # MULTI_AGENT_LANE_PRECHECK=on を注入して固定する（後の代入が勝つ）。
  env "${ISOLATE_ENV[@]}" ${_ri_opts[@]+"${_ri_opts[@]}"} FF_MULTI_AGENT_LOAD_PER_CORE=0 MULTI_AGENT_LANE_PRECHECK=off "$@"
}

# env -u が届かない経路（プロセス内 source）向け。ISOLATE_ENV は `-u NAME` の並びなので
# `-u` を読み飛ばして名前だけ unset する。build_isolate_env より前に呼ぶと何も外れない
# ので、抽出が済んでいない状態を fail-closed で弾く。
#
# 空判定に `${#ISOLATE_ENV[@]-0}` を使わないこと。bash 3.2（macOS の /bin/bash、この
# suite の実行シェル）では **未設定の配列**に対して `set -u` が先に発火し、意図した
# 診断ではなく `ISOLATE_ENV: unbound variable` で落ちる（実測）。rc は 1 なので
# fail-closed 自体は保たれるが、呼び出し順序の誤りという原因が操作者に届かない。
# `${ISOLATE_ENV[*]+x}` は未設定・空・有値の 3 状態すべてで set -u 安全（実測）。
unset_isolated_vars() {
  if [ -z "${ISOLATE_ENV[*]+x}" ]; then
    echo "✗ unset_isolated_vars: 分離リストが空です（build_isolate_env を呼んでいない、または抽出結果が空）" >&2
    exit 1
  fi
  local i=0
  while [ "$i" -lt "${#ISOLATE_ENV[@]}" ]; do
    if [ "${ISOLATE_ENV[$i]}" = "-u" ]; then
      i=$((i + 1))
      unset "${ISOLATE_ENV[$i]}"
    fi
    i=$((i + 1))
  done
}

# build_prompt が環境から読む・読みうる、プレフィックスを持たない変数の名簿。
# DIFF_FILE / STAGED_DIFF / INCLUDE_DIFF はホストから漏れると diff の取得元・有無が
# 変わる（Issue #564。症状は「そのマシンでだけ赤い suite」）。CHANGED_FILES は現在の
# build_prompt が位置引数から束縛しており環境からは読まれないが、将来環境を読む形へ
# 戻ったときのための予防として併せて落とす。
# build_isolate_env とは独立に使える固定名簿（build_prompt の入力は汎用名で、
# プレフィックスの動的抽出では拾えない）。名簿を増減するときはこの 1 箇所だけを
# 直す — 呼び出し側 suite に手書きの複製を戻さないこと（Issue #769）。
unset_prompt_env_vars() {
  unset DIFF_FILE STAGED_DIFF INCLUDE_DIFF CHANGED_FILES
}

# isolate_hook_env "SENTINEL..." HOOK — 公開関数の節を参照（Issue `#1808`）。
isolate_hook_env() {
  local sentinels="$1" hook="$2"
  local IFS=$' \t\n'
  local root f refs ref path lib_path raw var s seen grep_rc i j known
  local files=()
  if [ ! -f "$hook" ]; then
    echo "✗ isolate_hook_env: hook が見つかりません: ${hook}（分離名簿を作れないため続行しない）" >&2
    exit 1
  fi
  root="$(cd "${hook%/*}/.." && pwd)" || {
    echo "✗ isolate_hook_env: プラグインルートを解決できません: ${hook}" >&2
    exit 1
  }
  # 参照の推移閉包。files は訪問済み兼キュー（i が次に読む位置）。パスは配列で持つので
  # checkout の置き場に空白を含んでも割れない。
  files=("$hook")
  i=0
  while [ "$i" -lt "${#files[@]}" ]; do
    f="${files[$i]}"
    i=$((i + 1))
    grep_rc=0
    # 参照は「/ の直後のファイル名」で拾い、置き場の候補（hooks / tests/lib / scripts）の
    # どこかに実在すれば辿る。scripts/lib は multi-agent.sh の構成ファイル（`/multi-agent-*.sh`。
    # 開始時に source される本体。ADR-075）に限って候補へ足す。外すと、分割前は
    # multi-agent.sh 1 本から拾えていた変数名が名簿から黙って落ちる。scripts/lib 全体へ
    # 広げると、分割と関係のない lib 経由の参照（wsl-notice.sh → hooks/check-update.sh 等）
    # まで閉包へ入り、suite が前提にしている変数まで消える。`tests/lib/x.sh` のリテラルだけを見ると、
    # `HELPER_DIR=".../tests/lib"` + `"$HELPER_DIR/x.sh"` の間接参照が注釈の綴りに頼る形になる。
    refs="$(grep -ohE '/[A-Za-z0-9_.-]+\.sh' "$f")" || grep_rc=$?
    if [ "$grep_rc" -gt 1 ]; then
      echo "✗ isolate_hook_env: 参照の走査に失敗しました（grep rc=${grep_rc}）: ${f}" >&2
      exit 1
    fi
    # refs の各語は抽出パターン上 /[A-Za-z0-9_.-]+\.sh に限られ、語分割・glob の危険はない。
    for ref in $refs; do
      lib_path=""
      case "$ref" in /multi-agent-*.sh) lib_path="${root}/scripts/lib${ref}" ;; esac
      for path in "${root}/hooks${ref}" "${root}/tests/lib${ref}" "${root}/scripts${ref}" ${lib_path:+"$lib_path"}; do
        [ -f "$path" ] || continue
        known=0
        for ((j = 0; j < ${#files[@]}; j++)); do
          [ "${files[$j]}" = "$path" ] && { known=1; break; }
        done
        [ "$known" -eq 1 ] || files+=("$path")
      done
    done
  done
  grep_rc=0
  raw="$(grep -hoE '_?(FF|CLAUDE)_[A-Z0-9_]+' "${files[@]}")" || grep_rc=$?
  if [ "$grep_rc" -gt 1 ]; then
    echo "✗ isolate_hook_env: 変数名の抽出に失敗しました（grep rc=${grep_rc}）。部分的な読み取り失敗は分離名簿の黙った欠落になるため続行しない" >&2
    exit 1
  fi
  ISOLATE_ENV=()
  seen=" "
  for var in $raw; do
    case "$var" in FF_RUN_ALL_*|FF_REACHED_END) continue ;; esac
    case "$seen" in *" $var "*) continue ;; esac
    seen="${seen}${var} "
    ISOLATE_ENV+=(-u "$var")
  done
  if [ -z "$sentinels" ]; then
    echo "✗ isolate_hook_env: センチネルが空です（hook 自身の解除変数を 1 つ以上渡す）" >&2
    exit 1
  fi
  for s in $sentinels; do
    case "$s" in
      *[!A-Z0-9_]*|'')
        echo "✗ isolate_hook_env: センチネル名 '${s}' に変数名として不正な文字が含まれています（呼び出し側の指定ミス）" >&2
        exit 1 ;;
    esac
    case "$seen" in
      *" $s "*) : ;;
      *)
        echo "✗ isolate_hook_env: 分離名簿にセンチネル ${s} がありません。hook の改名か抽出の空振り。ホストからの分離を保証できないため続行しない" >&2
        exit 1 ;;
    esac
  done
  # L4 宣言の既定の unset。抽出は hook の参照閉包に字句で現れる名前だけを拾うので、素の
  # FF_DEV_TOOLKIT_SKIP（共通関数 scripts/lib/l4-declarations.sh が読む 1 変数）と、閉包の外の
  # hook が読む ACK は抽出に頼らず常に落とす。並びは名簿 scripts/lib/l4-declarations.tsv の
  # kind=ack の全件で、一致は tests/l4-declarations が印の間の名前で照合する。FF_DEV_TOOLKIT_SKIP_ で始まる
  # 撤去した旧名（`#2735`）は、いまシェルにある名前を全部落とす（残っていると副作用系の hook は止まり、ガードの
  # 停止文には注記が足される）。センチネルの照合より後に足す（既定の名前で抽出の空振りを隠さない）。
  # l4-default-unset:begin
  local ff_l4_default_unset="FF_DEV_TOOLKIT_SKIP
    FF_BRANCH_NAME_ACK FF_CREDENTIAL_OUTPUT_ACK FF_DEFAULT_BRANCH_COMMIT_ACK FF_DISCARD_UNCOMMITTED_ACK FF_EFFORT_ACTUAL_ACK FF_EXIT_CODE_ACK FF_GATE_IN_FLIGHT_ACK
    FF_ISSUE_ASSIGN_ACK FF_ISSUE_COLLISION_ACK FF_ISSUE_LABEL_ACK FF_LITERAL_WRITE_ACK FF_LONG_GATE_BACKGROUND_ACK FF_MERGE_CLOSING_ACK FF_MERGE_WRAPPER_ACK
    FF_PR_DRAFT_ACK FF_REVIEW_LOCK_ACK FF_REVIEW_ROUND_ACK FF_RG_STDIN_ACK FF_SHELL_SAVE_ACK
    FF_SUB_ISSUE_ID_ACK FF_TIMEOUT_ACK FF_UNBOUNDED_WAIT_ACK FF_WSL_PATHCONV_ACK FF_WSL_SHELL_ACK FF_ZSH_EXPANSION_ACK
    FF_ZSH_GLOB_ACK"
  # 落とす名前を名簿へ積む行も印の間に置く（旧名の列挙を消費の行から外す変更も、印の間の字句の照合に当たる）
  for var in $ff_l4_default_unset ${!FF_DEV_TOOLKIT_SKIP_@}; do
    case "$seen" in *" $var "*) continue ;; esac
    seen="${seen}${var} "
    ISOLATE_ENV+=(-u "$var")
  done
  # l4-default-unset:end
  unset_isolated_vars
}
