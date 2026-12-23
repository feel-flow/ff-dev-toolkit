#!/usr/bin/env bash
#
# アダプタが渡す sandbox 引数と、CLI が実際に受け付ける値との契約検査（Issue #403）。
# 空振り検出: effective-permissions のadapterディレクトリ不在はrc=1。正規ハーネスでhelper不在・profileケース集合0件・拒否理由の混同を含む10変異が全てred、通常対照53件PASS（2026-10-29 macOS実測）。自ホスト専用レーン（Issue `#2810`）は antigravity-cli-adapter.sh の refuse_foreign_host_launch 呼び出しを外す変異で拒否 12 ケースが全て red（rc=1）、呼び出しを導入確認（cli_available）の後ろへ移す変異で agy 不在ケースが red（rc=1）、ANTIGRAVITY_AGENT=1 だけの対照は起動を確認（2026-11-16 macOS実測）。
# 空振り検出: 層 2 の agy 照合（Issue `#2830`）は 8 変異がすべて red（agy を PATH に置かない環境で rc=1）。probe の上限を「alarm を掛けてから exec」へ戻す変異は SIGALRM を無視して居座る stub が launched になって red。help_stream を stdout へ戻す変異と stdout+stderr の連結を外す変異は stderr へ出す stub 2 ケース（declared / shape）、claude-code / copilot-cli に stderr を読ませる変異は警告だけの stub 2 ケース、宣言行の錨を素の /--sandbox/ へ戻す変異と字下げを [[:space:]]* へ緩める変異は「行頭で言及するだけ」の stub、引数解析 probe で 2 本目だけの名指しを boolean と読む変異は値を消費する stub、対照の確認を外す変異は未定義フラグを無視する stub が red。agy 1.5.1 を PATH に置いた実行は、変更前が「--help が空を返した」で rc=1、変更後が層2 9/9 で rc=0（2026-11-17 macOS実測）。
# 空振り検出: shape=none の --help の形の照合（Issue `#3134`）は 13 変異がすべて red（copilot 1.0.117 を PATH に置いて rc=1）。copilot-cli の none_help_forms を absent へ戻す・空にする・valued を足す変異、値の表記検出（全体 / = だけ / metavar 1 語 / 空白後の大文字 metavar）・宣言行の錨・宣言行の後続条件・説明ブロックの終端・SGR 除去を外す変異、宣言行の無い言及を absent に倒す変異、受理判定を常に真にする変異。copilot 1.0.117 を PATH に置いた実行は変更前が「--help に --sandbox が現れた」で rc=1、変更後が rc=0。1.0.114（absent）と 1.0.115（boolean）も rc=0（2026-12-01 Linux実測）。
#
# 潰している事故: **アダプタが、その CLI が受け付けない sandbox 値を渡すこと**。
# 実例（develop で長期間生きていた）— codex アダプタが implement に対して
# `--sandbox network-off` を渡していた。codex の `--sandbox` が取るのは
# read-only | workspace-write | danger-full-access の 3 値だけなので、
# codex は**引数解析の段階で rc=2**、CLI 本体は 1 バイトも動かない。
# codex-cli は implement の既定ラインナップで refactoring 観点を持つため、
# 素の `multi-agent.sh --task implement` は毎回その観点を丸ごと失っていた。
#
# なぜ既存 suite で緑だったか: adapter-model-args も adapter-prompt-guard も
# stub CLI が**任意の argv を受け付ける**ため、enum 違反の値が一度も評価されない。
# adapter-model-args は grok の sandbox 値をリテラルで pin しているが、それは
# 「今の値」を固定するだけで、「その値を CLI が受け付けるか」は見ていない。
#
# 検査は 2 層。層を分けるのは、片方だけでは歯が生えないため:
#
#   層 1（実 CLI 不要・常に走る）— 形と値の契約
#     stub CLI で argv を実測し、CLI ごとの「--sandbox の形」（値つき / boolean
#     単独 / そもそも渡さない）と、task-type ごとの値を固定する。さらに値つきの
#     CLI については、その値が下の宣言 enum の要素であることを検査する。
#     ※ これだけだと「宣言 enum に network-off と書けば緑」になる。だから層 2 が要る。
#
#   層 2（実 CLI があるときだけ・不在は ○ skip として出力に残す）— 宣言の腐り検出
#     照合の向きは **「宣言 enum ⊆ 実 CLI の enum」**。アダプタ値ではなく
#     *宣言側* を実 CLI に突き合わせる。これで宣言を書き換えて緑にする逃げ道が
#     塞がり、CLI 側が enum を変えた日にも気づける。
#
# 層 2 の穴を 1 つ塞いである（レビューで実測された）: **宣言 enum を空にする**と
# 空集合は自明に部分集合なので照合ループが 0 回まわり、肯定を出力してしまう。
# しかも空文字は grok の「enum 非公表」マーカーとして正当に使われているので、
# 無効化の編集が慣用的に見える。そこで「どの CLI が live 照合可能か」を
# enum_live_checkable として**別途宣言**し、可能なはずの CLI の enum が空なら
# 落とす（逆に不可能な CLI の enum が埋まっていても落とす — 実 CLI で裏を取れない
# 手書きリストで層 1 を通すのは、この suite が避けている偽の確信そのもの）。
#
# 実 CLI は --help、codex sandbox、設定キーと argv 確認の codex exec、agy の引数解析
# probe（未定義フラグを渡して rc≠0 で終わらせ、エージェントを起動しない）を呼ぶ。
# 使い捨て CODEX_HOME は設定ファイルを分離するが、継承 API 認証環境変数までは
# 除去しない。それだけで全呼出のモデル未到達・無課金を保証するとは扱わない。
#
# 宣言 enum の provenance（転記元）は下のテーブルにコメントで残す。ここは
# 「こうあってほしい値」ではなく **CLI 自身の出力の転記** であり、書き換えてよいのは
# 実 CLI の出力が変わったときだけ。層 2 がその転記を機械照合する。
# 掃除は削除競合を最大 3 回再試行し、残存時は警告とパスを出して検査 rc を保つ。
# 空振り検出: 子プロセスが残らない通常回は 1 回で削除し、対象が既に無い回は削除を呼ばず成功扱い、検査途中の終了は末尾到達ガードが赤になる。
# 空振り検出: 対の selftest は guard の削除/後置・物理化/CDPATH中和の除去・prefix/同一/ルート境界・TMPDIR/default の除去・空 Git root の成功化の12変異を赤にし、入力不在/空/読取不可とケース集合0件も赤にする（2026-10-24 macOS実測）。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/adapters/ scripts/perspectives/review/code-review.md
# run-all-depends: scripts/lib/*-cli-readonly-boundary.sh
# run-all-depends: scripts/multi-agent.sh
# run-all-depends: tests/lib/adapter-env-isolation.sh tests/lib/cli-registry-parser*.sh
# run-all-not-depends: tests/adapter-model-args/verify.sh 説明の言及（同じ契約を二重に持つ相互参照で、読まない）
# run-all-not-depends: tests/run-all/verify.sh 説明の言及（case 10 の禁止の出典）
# run-all-not-depends: /.claude/settings.json fixture の一時 HOME に作る Antigravity の設定ファイルの名前（リポジトリの設定は読まない）

# 空振り検出: Claude adapter を変更前へ戻す対照は review/explore/inline の tools・MCP 限定の欠落を3件検出して rc=1。通常対照は rc=0（2026-10-28、TMPDIR と Git root を分離して実測）。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
ADAPTERS_DIR="$PLUGIN_ROOT/scripts/adapters"
PERSPECTIVE="$PLUGIN_ROOT/scripts/perspectives/review/code-review.md"
SUITE_NAME="adapter-sandbox-contract"

echo "== アダプタの sandbox 契約 =="

# perspective の不在は**環境都合ではなくリポジトリの不変条件の破れ**なので skip に
# しない。skip にすると、観点ファイルを移動しただけで本 suite と adapter-model-args が
# そろって黙って no-op へ落ち、run-all は緑のまま終わる。
if [ ! -f "$PERSPECTIVE" ]; then
  echo "✗ ${SUITE_NAME} verify: perspective ファイルが見つかりません（環境都合ではなくリポジトリ側の不整合。skip せず失敗させます）: $PERSPECTIVE" >&2
  exit 1
fi

if ! git -C "$PLUGIN_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  echo "○ skip: git リポジトリ外のため実行できません（本 suite の検査は1件も実行されていません）"
  exit 0
fi

# 一時領域の書き込み例外を sandbox の境界と誤測定しない。実 CLI より前に拒否する。
ff_sandbox_physical_dir() (
  CDPATH= cd -P -- "$1" 2>/dev/null && pwd -P
)
ff_sandbox_path_within() {
  [ "$2" != / ] || return 0
  case "$1" in "$2"|"$2"/*) return 0 ;; esac
  return 1
}
ff_sandbox_root_preflight() {
  local repo="" physical_repo="" temp="" physical_temp=""
  repo="$(git -C "$PLUGIN_ROOT" rev-parse --show-toplevel 2>/dev/null)" || repo=""
  if [ -z "$repo" ] || ! physical_repo="$(ff_sandbox_physical_dir "$repo")" || [ -z "$physical_repo" ]; then
    printf '✗ %s: 検査不成立: Git ルートを物理パスへ解決できません: %s\n' "$SUITE_NAME" "${repo:-<空>}" >&2
    return 2
  fi
  for temp in /tmp "${TMPDIR:-/tmp}"; do
    if ! physical_temp="$(ff_sandbox_physical_dir "$temp")" || [ -z "$physical_temp" ]; then
      printf '✗ %s: 検査不成立: 一時領域を物理パスへ解決できません: repo=%s physical_repo=%s temp=%s\n' "$SUITE_NAME" "$repo" "$physical_repo" "$temp" >&2
      return 2
    fi
    if ff_sandbox_path_within "$physical_repo" "$physical_temp"; then
      printf '✗ %s: 検査不成立: Git ルートが一時領域と同一または配下です: repo=%s physical_repo=%s temp=%s physical_temp=%s\n' "$SUITE_NAME" "$repo" "$physical_repo" "$temp" "$physical_temp" >&2
      return 2
    fi
  done
}
ff_sandbox_root_preflight || exit "$?"

# mktemp の stderr を捨てない。捨てると read-only 以外の失敗（TMPDIR が不正なパス・
# quota 超過など）まで「書き込み可能な環境で」に誤帰属し、恒常的に壊れた TMPDIR が
# suite を exit 0 で無効化し続ける。2>&1 で受けると成功時はパス・失敗時は理由が入る。
_ff_mktemp_out="$(mktemp -d "${TMPDIR:-/tmp}/ff-adapter-sandbox.XXXXXX" 2>&1)" || true   # grok homeはcheckoutの外
if [ -d "$_ff_mktemp_out" ]; then WORK="$_ff_mktemp_out"; else WORK=""; fi
if [ -z "$WORK" ]; then
  echo "○ skip: 一時ディレクトリを作成できません（本 suite の検査は1件も実行されていません）"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  exit 0
fi
# 終了ステータスを**保存してから**掃除する。`trap 'rm -rf "$WORK"' EXIT` と書くと、
# トラップ最終コマンド（rm）の成功ステータスが suite の終了ステータスを上書きし、
# set -e / set -u で途中死しても **rc=0** で終わる（実測: `local a=$1 b=${a}` の
# unbound variable で死んだ実行が rc=0 を返し、run-all は passed に数えた）。
# 検証の途中で死んだ実行が「全部通った」と読まれるのは、この suite が潰している
# クラスそのものなので、ここで取りこぼさない。
#
# ステータスの保存だけでは足りない。set -u による死ではトラップに入った時点の `$?` が
# **0** になるため（実測）、`exit $?` でも 0 のまま出ていく。末尾に到達したかどうかを
# センチネルで持ち、到達していないのに 0 なら 1 へ倒す。

# ── 書き込み境界 probe の置き場所 ─────────────────────────────────────────────────
#
# **`$TMPDIR` と `/tmp` の外**でなければならない。workspace-write は書き込みルートを
# どこへ絞っても `/tmp` と `$TMPDIR` は書けるまま残す（実測: cwd を絞った状態でも
# 親ディレクトリへ書けるのは probe が $TMPDIR 配下にあるときだけ）。つまり $WORK
# （= mktemp -d = $TMPDIR 由来）の下に probe を置くと、**絞りが効いていなくても緑**に
# なる。実際、絞り導入前の「workspace-write=許可」arm はこの理由で通っていた
# （モード軸の測定にはなっていなかった）。
#
# そこでリポジトリ配下へ使い捨てディレクトリを作る。EXIT トラップで必ず消すので、
# untracked として見えるのは本 suite の実行中だけ。作れなければ probe を skip する
# （$TMPDIR へ退避すると上の false green が戻るため、退避先は用意しない）。
#
# **作るのは実際に使う直前**（ensure_probe_root）。ここで無条件に作ると、codex も
# perl も無くて層 2 が丸ごと skip される環境にまで使い捨てディレクトリが生えるうえ、
# 生成が下の EXIT トラップ設置**より前**になり、その間に死ぬと取り残す。
# 変数だけ先に初期化するのは、トラップと set -u のため。
PROBE_ROOT=""
ensure_probe_root() {
  [ -z "$PROBE_ROOT" ] || return 0
  local repo=""
  repo="$(git -C "$PLUGIN_ROOT" rev-parse --show-toplevel 2>/dev/null)" || return 0
  [ -n "$repo" ] || return 0
  mkdir -p "${repo}/.ff-sandbox-probe.$$" 2>/dev/null || return 0
  PROBE_ROOT="${repo}/.ff-sandbox-probe.$$"
}

FF_REACHED_END=0
# 実 CLI が終了後も CODEX_HOME に書き込む場合があるため、削除の競合だけを
# 短時間再試行する。取り残しはパスを警告に残し、検査の終了コードとは分ける。
ff_remove_temp() { # <path>
  local path="$1" attempt=1 error=""
  [ -n "$path" ] || return 0
  while [ "$attempt" -le 3 ]; do
    [ -e "$path" ] || return 0
    if error="$(rm -rf "$path" 2>&1)" && [ ! -e "$path" ]; then
      return 0
    fi
    [ "$attempt" -eq 3 ] || sleep 0.1
    attempt=$((attempt + 1))
  done
  printf '⚠ %s verify: 一時ディレクトリを掃除できませんでした: %s\n' "$SUITE_NAME" "$path" >&2
  [ -z "$error" ] || printf '  rm: %s\n' "$error" >&2
  return 0
}
ff_cleanup() {
  local ff_rc=$?
  ff_remove_temp "$WORK"
  ff_remove_temp "$PROBE_ROOT"
  if [ "$FF_REACHED_END" != "1" ] && [ "$ff_rc" -eq 0 ]; then
    echo "✗ ${SUITE_NAME} verify: 末尾に到達せず終了した（set -e / set -u による途中死。残りのアサーションは 1 件も実行されていない）" >&2
    ff_rc=1
  fi
  exit "$ff_rc"
}
trap ff_cleanup EXIT

PASS=0
FAIL=0
SKIP=0
LAYER2_RUN=0
LAYER2_TOTAL=0
ok()   { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad()  { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }
# skip は「検査しなかった」ことを出力に残すためのもので、PASS には数えない。
# 数えてしまうと「実 CLI 不在の環境で全部緑」が「検証済み」と読めてしまう。
# 行頭ではなくインデントして出すのは run-all の**suite 全体 skip** マーカー
# （行頭 ○ skip）と衝突させないため — 部分 skip で suite 全体を skip 扱いにしない。
skipped() { echo "  ○ skip: $1"; SKIP=$((SKIP + 1)); }

# ── 宣言テーブル（provenance つき） ────────────────────────────────────────────
#
# sandbox_shape <cli>   — アダプタが渡す --sandbox の形
#   value    : `--sandbox <値>`（次の引数が値）
#   none     : --sandbox を渡さない
#   （boolean 形は旧 gemini-cli 専用だった。issue #783 の削除で分岐ごと撤去）
#
# declared_enum <cli>   — その CLI が受け付ける値の集合（value 形のみ）
# enum_live_checkable <cli> — 実 CLI の出力と機械照合できるか（yes / no）
#   この 2 つは対で意味を持つ。yes なら declared_enum は非空でなければならず
#   （空集合は自明に部分集合なので層 2 が無検査で緑になる）、no なら空でなければ
#   ならない（裏を取れない手書きリストで層 1 を通さない）。両方向を下で検査する。
#
# provenance:
#   codex-cli   codex-cli 0.144.5 / `codex exec --help`:
#                 -s, --sandbox <SANDBOX_MODE>
#                     [possible values: read-only, workspace-write, danger-full-access]
#               → live 照合可能。
#   grok-cli    grok 1.0.0 / `grok --help`:
#                 --sandbox <PROFILE>  Sandbox profile for filesystem and network access
#               → `[possible values:]` を公表しない。加えて grok は
#                 ~/.grok/sandbox.toml で**任意の名前のカスタムプロファイル**を
#                 定義できる（不正名エラー自身がその書き方を案内する。実測:
#                 `grok --sandbox definitely-not-a-profile -p hi` が
#                 "Define it in ~/.grok/sandbox.toml" と "Refusing to start with
#                 its protections missing." を出して起動を拒否）。つまり閉じた
#                 集合が存在しないので、部分集合照合はそもそも適切な検査ではない。
#                 ここを空にしているのは「grok は検証済み」ではなく
#                 「grok は照合できていない」という意味。層 2 では代わりに
#                 「公表していないという前提がまだ成り立つか」を検査する。
#   claude-code → --sandbox という概念を持たない。claude-code の書き込みゲートは
#                 --allowed-tools（adapter-common.sh の get_allowed_tools）。
#                 層 2 で「まだ --sandbox を持たない」ことを再確認する。
#   copilot-cli → アダプタは --sandbox を渡さない（shape=none）。ただし CLI 側は
#                 1.0.115 から値を取らない --sandbox を --help に載せる（Issue `#3134`。
#                 `copilot --help` の Options に字下げした `--sandbox` の行があり、
#                 説明は次の行 "Run this session's shell commands inside the OS-level
#                 sandbox for this run only (does not change your saved sandbox
#                 setting)"。値を取るフラグは `-p, --prompt <text>` のように表記が付く）。
#                 1.0.114 以前は --help に --sandbox が無い（2026-12-01 Linux 実測:
#                 1.0.80 / 1.0.92 / 1.0.101 / 1.0.108 / 1.0.112〜1.0.114 は無し、
#                 1.0.115〜1.0.117 は有り。各版を --no-auto-update で起動）。
#                 渡さない理由: 旧版は --sandbox を載せないまま受理し、1.0.80 / 1.0.92 は
#                 "requires the sandbox feature, available in experimental mode ...
#                 Ignoring for this session" を出して sandbox なしで動くので、版を
#                 またいだ境界にならない。read-only 系はシェルを --deny-tool shell で
#                 既に止めている。層 2 では none_help_forms のどちらかの形であることを
#                 再確認する。
#
# none_help_forms <cli> — shape=none の CLI について、実 CLI の --help に現れてよい
#   --sandbox の形（空白区切り。版で分かれる CLI は両方を書く）
#   absent  : --help に --sandbox が現れない
#   boolean : 字下げした --sandbox の宣言行があり、値の表記（<...> / [...] / {...} /
#             = / metavar 1 語 / 説明ブロックの [possible values:]）が無い
#   アダプタが渡さないので「値を取らないこと」の引数解析 probe は要らない（渡す
#   ことにしたら sandbox_shape を boolean にし、agy と同じ probe を足すこと）。
#   none 以外の CLI は空（層 0 が両方向を検査する）。
sandbox_shape() {
  case "$1" in
    claude-code)     echo "none" ;;
    codex-cli)       echo "value" ;;
    copilot-cli)     echo "none" ;;
    grok-cli)        echo "value" ;;
    antigravity-cli) echo "boolean" ;;
    *)               echo "" ;;
  esac
}

declared_enum() {
  case "$1" in
    codex-cli) echo "read-only workspace-write danger-full-access" ;;
    grok-cli)  echo "" ;;
    *)         echo "" ;;
  esac
}

none_help_forms() {
  case "$1" in
    claude-code) echo "absent" ;;
    copilot-cli) echo "absent boolean" ;;
    *)           echo "" ;;
  esac
}

enum_live_checkable() {
  case "$1" in
    codex-cli) echo "yes" ;;
    grok-cli)  echo "no" ;;
    *)         echo "no" ;;
  esac
}

adapter_file() {
  case "$1" in
    claude-code)     echo "claude-code-adapter.sh" ;;
    codex-cli)       echo "codex-cli-adapter.sh" ;;
    copilot-cli)     echo "copilot-cli-adapter.sh" ;;
    grok-cli)        echo "grok-cli-adapter.sh" ;;
    antigravity-cli) echo "antigravity-cli-adapter.sh" ;;
    *)               echo "" ;;
  esac
}

# 起動されるべき実行ファイル名。stub は自分の名前を記録するので、アダプタが
# 別の CLI を起動する取り違えを検出できる（PATH 先頭に stub を置く方式では、
# stub を 1 つ置き忘れると**本物の CLI** に到達しうる — その形もここで落ちる）。
cli_binary() {
  case "$1" in
    claude-code)     echo "claude" ;;
    codex-cli)       echo "codex" ;;
    copilot-cli)     echo "copilot" ;;
    grok-cli)        echo "grok" ;;
    antigravity-cli) echo "agy" ;;
    *)               echo "" ;;
  esac
}

DECLARED_CLIS="claude-code codex-cli copilot-cli grok-cli antigravity-cli"

# 変数名を DECLARED_CLIS にしているのは必須の回避で、好みではない。共有 parser
# （tests/lib/cli-registry-parser.sh）は **`ALL_CLIS` というグローバル名を自分で使う**
# — multi-agent.sh 側の同名変数を読み出して公開するため。こちらの一覧を `ALL_CLIS` と
# 名付けると、source した瞬間にレジストリの値で上書きされ、下の突き合わせが
# 「レジストリとレジストリ自身」の比較になって**常に一致する**（実測: 一覧から
# grok-cli を削っても ✓ のまま緑だった）。名前を分けて衝突そのものを無くす。
#
# DECLARED_CLIS はリテラルで書く（宣言テーブルとの突き合わせを兼ねる）が、**実レジストリと
# 一致していること**は機械で確かめる。ここが自由だと、CLI を 1 つ追加したときに
# この suite だけが黙って無検査のまま緑を返す — cli-registry-completeness が潰している
# 「手で維持する並行リストの片側だけが動く」クラスそのもの。
# multi-agent.sh は実行せず、共有 parser で case arm をデータ化して読む。
REGISTRY_PARSER="$SCRIPT_DIR/../lib/cli-registry-parser.sh"
MULTI_AGENT="$PLUGIN_ROOT/scripts/multi-agent.sh"
registry_check() {
  if [ ! -f "$REGISTRY_PARSER" ] || [ ! -f "$MULTI_AGENT" ]; then
    bad "レジストリ突き合わせの対象が見つからない（parser=${REGISTRY_PARSER} registry=${MULTI_AGENT}）"
    return
  fi
  # shellcheck disable=SC1090,SC1091 # runtime-checked repo-local shared helper
  . "$REGISTRY_PARSER"
  if ! cli_registry_load "$MULTI_AGENT"; then
    bad "multi-agent.sh の registry を安全に静的解析できない（DECLARED_CLIS の実レジストリ突き合わせが成立しない）"
    return
  fi
  if ! cli_registry_arms get_cli_adapter; then
    bad "registry から get_cli_adapter の arm 一覧を取得できない"
    return
  fi
  local registry_clis="$REPLY" c missing="" extra=""
  for c in $registry_clis; do in_set "$c" "$DECLARED_CLIS" || missing="${missing} ${c}"; done
  for c in $DECLARED_CLIS;      do in_set "$c" "$registry_clis" || extra="${extra} ${c}"; done
  if [ -n "$missing" ]; then
    bad "DECLARED_CLIS にレジストリの CLI が欠けている:${missing} — その CLI の sandbox 契約は一切検査されないまま緑になる"
  elif [ -n "$extra" ]; then
    bad "DECLARED_CLIS にレジストリに無い CLI がある:${extra} — 消し忘れた宣言はどこからも検証されない"
  else
    ok "DECLARED_CLIS が multi-agent.sh の registry と一致（${registry_clis}）"
  fi
}

# ── stub CLI ────────────────────────────────────────────────────────────────────
# argv は **1 引数 = 1 ファイル** で記録する。区切り文字で連結する方式（既存の
# adapter-model-args は <arg> 形式）は部分文字列の有無を見るには十分だが、本 suite は
# 「--sandbox の**次の**引数」を正確に切り出す必要がある。プロンプトには `<`, `>`,
# 改行が任意に含まれるため、どんな区切り文字を選んでも曖昧さが残る。ファイル境界
# ならエスケープの問題が原理的に発生しない。
#
# 起動回数と自分の名前も記録する。回数を見ないと、アダプタが 2 回起動する形
# （プリフライト + 本番など）で**最後の 1 回だけ**が採点され、1 回目の argv が
# 検査を素通りする。codex の implement は実際にその形になった（起動前の
# `codex exec --help` による -C/--cd 能力確認）ので、**起動ごとの argv も**
# `launch.<n>/` へ残し、回数と 1 回目の中身の両方を固定できるようにする。
# 期待起動回数は expect_sandbox の引数にする — CLI 決め打ちの例外にすると、
# 次にプリフライトを足したアダプタが無検査で通ってしまう。
#
# codex の stub は `exec --help` に応答する。応答内容は FF_STUB_CODEX_HELP の指す
# ファイルから読むので、`-C/--cd` を持たない**旧版の help** も fixture として
# 与えられる（= 能力確認の fail-loud を負例で測れる）。
mkdir -p "$WORK/bin"
for cli in claude codex copilot grok agy; do
  {
    echo '#!/usr/bin/env bash'
    echo 'if [ "$(basename "$0")" = copilot ] && [ "${1:-}" = help ]; then echo "--deny-tool --disallow-temp-dir Denial rules always take precedence"; exit 0; fi'
    echo 'if [ "$(basename "$0")" = grok ]; then'
    echo '  prev=""; profile=""; for a in "$@"; do [ "$prev" != --sandbox ] || profile="$a"; prev="$a"; done'
    echo '  mkdir -p "$GROK_HOME"'
    echo '  printf "%s\n" "{\"event_type\":\"ProfileApplied\",\"workspace\":\"$(pwd -P)\",\"profile\":\"$profile\",\"enforced\":true,\"read_write_paths\":[\"/tmp\"]}" >> "$GROK_HOME/sandbox-events.jsonl"'
    echo 'fi'
    echo 'd="$ARGV_DIR"'
    echo 'n=$(cat "$d/launches" 2>/dev/null || echo 0)'
    echo 'n=$((n + 1))'
    echo 'printf "%s" "$n" > "$d/launches"'
    echo 'printf "%s" "$(basename "$0")" > "$d/binary"'
    echo 'rm -f "$d"/arg.* 2>/dev/null'
    echo 'mkdir -p "$d/launch.$n"'
    echo 'i=0'
    echo 'for a in "$@"; do'
    echo '  printf "%s" "$a" > "$d/arg.$i"'
    echo '  printf "%s" "$a" > "$d/launch.$n/arg.$i"'
    echo '  i=$((i + 1))'
    echo 'done'
    echo 'printf "%s" "$i" > "$d/count"'
    echo 'printf "%s" "$i" > "$d/launch.$n/count"'
    echo 'if [ "$(basename "$0")" = "codex" ] && [ "${1:-}" = "exec" ] && [ "${2:-}" = "--help" ]; then'
    echo '  cat "${FF_STUB_CODEX_HELP:-/dev/null}"'
    echo '  exit 0'
    echo 'fi'
    echo 'echo "stub output"'
  } > "$WORK/bin/$cli"
  chmod +x "$WORK/bin/$cli"
done

# `codex exec --help` の転記（codex-cli 0.149.1）。実 CLI の出力そのままではなく
# アダプタが判定に使う行だけを写す。legacy 版は `-C, --cd` の行だけを落としたもので、
# 「このオプションを持たない codex」を再現する。
CODEX_HELP_MODERN="$WORK/codex-help-modern.txt"
CODEX_HELP_LEGACY="$WORK/codex-help-legacy.txt"
cat > "$CODEX_HELP_MODERN" <<'HELP'
  -s, --sandbox <SANDBOX_MODE>
          Select the sandbox policy to use when executing model-generated shell commands

          [possible values: read-only, workspace-write, danger-full-access]

  -C, --cd <DIR>
          Tell the agent to use the specified directory as its working root

      --add-dir <DIR>
          Additional directories that should be writable alongside the primary workspace
HELP
cat > "$CODEX_HELP_LEGACY" <<'HELP'
  -s, --sandbox <SANDBOX_MODE>
          Select the sandbox policy to use when executing model-generated shell commands

          [possible values: read-only, workspace-write, danger-full-access]

      --add-dir <DIR>
          Additional directories that should be writable alongside the primary workspace
HELP

# ── 実行環境からの分離（Issue #374 / #378） ──────────────────────────────────────
# 利用者が export している MULTI_AGENT_* で前提が崩れないよう、アダプタ起動時に
# env -u で取り除く。センチネルは抽出対象のソース群ごとに 1 本。
# shellcheck source=../lib/adapter-env-isolation.sh
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
build_isolate_env MULTI_AGENT_MODEL_CLAUDE_CODE "$ADAPTERS_DIR"/*.sh

mkdir -p "$WORK/argv" "$WORK/grok-home-empty" "$WORK/staging" "$WORK/codex" "$WORK/home"
printf 'diff --git a/stub.txt b/stub.txt\n--- a/stub.txt\n+++ b/stub.txt\n@@ -1 +1 @@\n-old\n+new\n' > "$WORK/stub.diff"

# run_adapter <cli> <task-type> [staging|inline]
# argv を "$WORK/argv" 以下に記録する。アダプタの終了コードは見ない — grok は
# stub 実行ではサンドボックス適用の肯定確認に失敗して非 0 で終わるが、argv は
# 起動時に記録済みであり、本 suite が見たいのは「何を渡したか」だけ。
# 起動そのものの成立は ARGC / launches / binary の 3 点で別途固定する。
ARGC=0
LAUNCHES=0
BINARY=""
ADAPTER_RC=0
# ケース固有の env 代入（NAME=VALUE）。run_isolated の分離（主担当ホストの印を含む）の後に足す。
# 既定は空 — 印を前提にするのは自ホスト専用レーンの検査だけ（Issue `#2810`）。
RUN_ADAPTER_ENV=()
# stub の codex が `exec --help` に返す内容。既定は現行の help（`-C, --cd` あり）。
# 旧版検出の負例だけがここを差し替える。
STUB_CODEX_HELP=""
run_adapter() {
  local cli="$1" task="$2" output_mode="${3:-staging}" adapter raw
  local output_args=()
  adapter="$(adapter_file "$cli")"
  rm -f "$WORK/argv"/arg.* "$WORK/argv/count" "$WORK/argv/launches" \
        "$WORK/argv/binary" 2>/dev/null || true
  rm -rf "$WORK/argv"/launch.* 2>/dev/null || true
  if [ "$task" = "implement" ] && [ "$output_mode" = "inline" ]; then
    output_args+=(--inline-output)
  else
    output_args+=(--staging-dir "$WORK/staging")
  fi
  if [ "$task" = "review" ]; then
    output_args+=(--diff-file "$WORK/stub.diff")
  fi
  ADAPTER_RC=0
  run_isolated \
    PATH="$WORK/bin:$PATH" ARGV_DIR="$WORK/argv" HOME="$WORK/home" USERPROFILE="" CODEX_HOME="$WORK/codex" \
    GROK_HOME="$WORK/grok-home-empty" \
    FF_STUB_CODEX_HELP="${STUB_CODEX_HELP:-$CODEX_HELP_MODERN}" \
    ${RUN_ADAPTER_ENV[@]+"${RUN_ADAPTER_ENV[@]}"} \
    bash "$ADAPTERS_DIR/$adapter" "$PERSPECTIVE" "$WORK/out.md" \
    --base HEAD --timeout 30 --task-type "$task" \
    "${output_args[@]}" \
    --description "stub task" >"$WORK/stdout.log" 2>"$WORK/stderr.log" || ADAPTER_RC=$?

  # ここを `[ -f X ] && ARGC=...` の形で書くと、ファイル不在時に**関数が rc=1 を
  # 返し**、set -e が呼び出し側で suite 全体を殺す。殺されるのは「CLI が起動して
  # いない」= まさに Issue #403 のクラスを診断すべき場面で、下の診断ブランチが
  # 到達不能な死んだコードになる（レビューで実測）。代入は非致命にする。
  ARGC=0; LAUNCHES=0; BINARY=""
  # count / launches は数値として使う。空・非数値のまま `[ "$i" -lt "$ARGC" ]` へ
  # 渡すと bash 3.2 は "integer expression expected" を出して**偽**に倒れ、
  # 「argv を 1 つも観測していないのに --sandbox を渡していない」という緑になる。
  # 判定不能は 0 として扱い、下の起動検査で落とす。
  if [ -f "$WORK/argv/count" ]; then
    raw="$(cat "$WORK/argv/count" 2>/dev/null || true)"
    case "$raw" in (''|*[!0-9]*) raw=0 ;; esac
    ARGC="$raw"
  fi
  if [ -f "$WORK/argv/launches" ]; then
    raw="$(cat "$WORK/argv/launches" 2>/dev/null || true)"
    case "$raw" in (''|*[!0-9]*) raw=0 ;; esac
    LAUNCHES="$raw"
  fi
  [ -f "$WORK/argv/binary" ] && BINARY="$(cat "$WORK/argv/binary" 2>/dev/null || true)"
  return 0
}

arg_at() { cat "$WORK/argv/arg.$1" 2>/dev/null || true; }

# 起動ごとの argv。arg_at / ARGC は**最後の起動**しか見ないので、プリフライトを
# 持つアダプタでは 1 回目の中身がこちらからしか読めない。
launch_arg_at() { cat "$WORK/argv/launch.$1/arg.$2" 2>/dev/null || true; }
launch_argc() {
  local raw
  raw="$(cat "$WORK/argv/launch.$1/count" 2>/dev/null || true)"
  case "$raw" in (''|*[!0-9]*) raw=0 ;; esac
  printf '%s' "$raw"
}

# 期待どおりのプリフライト（`codex exec --help` だけ）かどうか。引数を 2 つに固定して
# いるのは、能力確認の名を借りて本番相当の argv を流す形を通さないため。
launch_is_help_probe() {
  [ "$(launch_argc "$1")" = "2" ] \
    && [ "$(launch_arg_at "$1" 0)" = "exec" ] \
    && [ "$(launch_arg_at "$1" 1)" = "--help" ]
}

argv_has() {
  local want="$1" i=0
  while [ "$i" -lt "$ARGC" ]; do
    [ "$(arg_at "$i")" = "$want" ] && return 0
    i=$((i + 1))
  done
  return 1
}

argv_has_pair() {
  local first="$1" second="$2" i=0
  while [ "$((i + 1))" -lt "$ARGC" ]; do
    if [ "$(arg_at "$i")" = "$first" ] && [ "$(arg_at "$((i + 1))")" = "$second" ]; then
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

# scan_sandbox — argv 中の sandbox フラグを**全件**走査する。
#
# 「`--sandbox` と完全一致する引数」だけを探すのでは足りない。取りこぼす形が 3 つ
# あり、いずれも実害がある:
#   --sandbox=<値>  等号形。codex は受け付ける（実測）。none 宣言の CLI に
#                   これが付いても「渡していない」と緑になる
#   -s <値>         codex / gemini とも `-s, --sandbox` の短縮形（--help で確認）
#   重複            codex は `--sandbox` の重複を拒否する
#                   （実測: "the argument '--sandbox <SANDBOX_MODE>' cannot be
#                   used multiple times"）。値が両方とも妥当でも起動前に死ぬので、
#                   #403 と同じクラスの事故になる
SB_COUNT=0
SB_FORM=""
SB_VALUE=""
SB_VALUE_PRESENT=0
scan_sandbox() {
  SB_COUNT=0; SB_FORM=""; SB_VALUE=""; SB_VALUE_PRESENT=0
  local i=0 a
  while [ "$i" -lt "$ARGC" ]; do
    a="$(arg_at "$i")"
    case "$a" in
      # 短縮形に値が**密着**した形。codex は `-sbogus` を sandbox の値として解釈する
      # （実測: `codex exec -sbogus --help` → invalid value 'bogus' for '--sandbox'）。
      # ここを見落とすと `--sandbox X -sread-only` のような重複が SB_COUNT=1 に見え、
      # 実行は "cannot be used multiple times" で起動前に死ぬのに緑になる。
      # `-s` 単独は上の腕が拾うので、ここは必ず 1 文字以上続く形だけを取る
      # （`-silent` のような別フラグを飲み込まないよう、他の短縮フラグを増やすときは
      #  この腕の影響範囲を確認すること）。
      -s?*)
        SB_COUNT=$((SB_COUNT + 1))
        if [ "$SB_COUNT" -eq 1 ]; then
          SB_FORM="attached"; SB_VALUE="${a#-s}"; SB_VALUE_PRESENT=1
        fi
        ;;
      --sandbox|-s)
        SB_COUNT=$((SB_COUNT + 1))
        if [ "$SB_COUNT" -eq 1 ]; then
          SB_FORM="separate"
          if [ "$((i + 1))" -lt "$ARGC" ]; then
            SB_VALUE="$(arg_at "$((i + 1))")"; SB_VALUE_PRESENT=1
          fi
        fi
        ;;
      --sandbox=*)
        SB_COUNT=$((SB_COUNT + 1))
        if [ "$SB_COUNT" -eq 1 ]; then
          SB_FORM="inline"; SB_VALUE="${a#--sandbox=}"; SB_VALUE_PRESENT=1
        fi
        ;;
    esac
    i=$((i + 1))
  done
}

# scan_cd — 書き込みルートを絞る `-C/--cd` を argv 中から**全件**走査する。
# scan_sandbox と同じ理由で 4 つの形を見る（別形の取りこぼしは「渡していない」と
# 同じ顔で緑になる）。`-c`（設定上書き）とは大文字小文字で別物なので、case の
# パターンは `-C` を大文字のまま書くこと — 実 argv には `-c` が複数含まれる。
CD_COUNT=0
CD_FORM=""
CD_VALUE=""
CD_VALUE_PRESENT=0
scan_cd() {
  CD_COUNT=0; CD_FORM=""; CD_VALUE=""; CD_VALUE_PRESENT=0
  local i=0 a
  while [ "$i" -lt "$ARGC" ]; do
    a="$(arg_at "$i")"
    case "$a" in
      -C?*)
        CD_COUNT=$((CD_COUNT + 1))
        if [ "$CD_COUNT" -eq 1 ]; then
          CD_FORM="attached"; CD_VALUE="${a#-C}"; CD_VALUE_PRESENT=1
        fi
        ;;
      -C|--cd)
        CD_COUNT=$((CD_COUNT + 1))
        if [ "$CD_COUNT" -eq 1 ]; then
          CD_FORM="separate"
          if [ "$((i + 1))" -lt "$ARGC" ]; then
            CD_VALUE="$(arg_at "$((i + 1))")"; CD_VALUE_PRESENT=1
          fi
        fi
        ;;
      --cd=*)
        CD_COUNT=$((CD_COUNT + 1))
        if [ "$CD_COUNT" -eq 1 ]; then
          CD_FORM="inline"; CD_VALUE="${a#--cd=}"; CD_VALUE_PRESENT=1
        fi
        ;;
    esac
    i=$((i + 1))
  done
}

dump_argv() {
  local i=0
  while [ "$i" -lt "$ARGC" ]; do
    printf '    | [%s] %s\n' "$i" "$(arg_at "$i" | tr '\n' '/' | cut -c1-90)" >&2
    i=$((i + 1))
  done
}

# in_set <値> <空白区切りの集合>
in_set() {
  local needle="$1" item
  for item in $2; do [ "$item" = "$needle" ] && return 0; done
  return 1
}

# ── 宣言テーブル自身の整合（実 CLI 不要・無条件） ───────────────────────────────
# 層 2 を無効化する編集（宣言 enum を空にする）を、実 CLI の有無に関わらず落とす。
echo "-- 宣言テーブルの自己整合 --"
registry_check
for cli in $DECLARED_CLIS; do
  shape="$(sandbox_shape "$cli")"
  enum="$(declared_enum "$cli")"
  checkable="$(enum_live_checkable "$cli")"
  case "$shape" in
    value)
      if [ "$checkable" = "yes" ] && [ -z "$enum" ]; then
        bad "${cli}: live 照合可能と宣言しているのに declared_enum が空 — 空集合は自明に部分集合なので、層 2 の照合が 1 件も比較せずに緑になる"
      elif [ "$checkable" = "no" ] && [ -n "$enum" ]; then
        bad "${cli}: live 照合不可と宣言しているのに declared_enum が埋まっている — 実 CLI で裏を取れない手書きリストで層 1 を通すことになる"
      else
        ok "${cli}: declared_enum と enum_live_checkable が整合（checkable=${checkable}）"
      fi
      ;;
    none|boolean)
      if [ -n "$enum" ]; then
        bad "${cli}: shape=${shape} なのに declared_enum が埋まっている（値を取らない CLI に enum は無い）"
      else
        ok "${cli}: shape=${shape} に enum の宣言は無い"
      fi
      ;;
    *)
      bad "${cli}: sandbox_shape の宣言が無い（レジストリへの CLI 追加時はここも書くこと）"
      ;;
  esac
  # none_help_forms は shape=none の CLI にだけ書く。none で空だと層 2 の照合が
  # 受け付ける形を持たず、none 以外で埋まっていると誰も読まない宣言が残る。
  forms="$(none_help_forms "$cli")"
  case "$shape" in
    none)
      bad_form=""
      for f in $forms; do
        case "$f" in absent|boolean) ;; *) bad_form="${bad_form} ${f}" ;; esac
      done
      if [ -z "$forms" ]; then
        bad "${cli}: shape=none なのに none_help_forms が空 — 層 2 が実 CLI の --help をどの形とも照合できない"
      elif [ -n "$bad_form" ]; then
        bad "${cli}: none_help_forms に absent / boolean 以外の形がある:${bad_form}（値を取る --sandbox を持つ CLI は shape=value として宣言列挙で照合すること）"
      else
        ok "${cli}: none_help_forms が absent / boolean の範囲で宣言されている（${forms}）"
      fi
      ;;
    *)
      if [ -n "$forms" ]; then
        bad "${cli}: shape=${shape} なのに none_help_forms が埋まっている（shape=none の CLI 専用の宣言）"
      fi
      ;;
  esac
done

# ── 層 1: 形と値の契約 ───────────────────────────────────────────────────────────
#
# expect_sandbox <cli> <task-type> <期待> [期待起動回数]
#   <期待> は "none" | "boolean" | 値そのもの（value 形の CLI のとき）
#   <期待起動回数> は既定 1。プリフライトを持つ経路だけが 2 以上を宣言する。
#   宣言より多くても少なくても赤にする — 「最後の 1 回しか記録されない」以上、
#   回数がずれた実行は未検査の argv を抱えている。
COVERED=""
expect_sandbox() {
  local cli="$1" task="$2" want="$3" label="${1}/${2}" enum want_binary
  local want_launches="${4:-1}"

  # 検査した (CLI, task-type) の組を記録する。expect_sandbox の呼び出しは
  # DECLARED_CLIS で回さずリテラルで並べている（期待値が CLI ごとに違い、リテラルの
  # 並び自体が契約の一覧として読めるため）。その代わり、**全組が網羅されたか**を
  # 末尾で照合する — でないと CLI を 1 つ追加したとき、宣言テーブルには載っていても
  # 層 1 の呼び出しを書き忘れたまま緑になる。
  COVERED="${COVERED} ${cli}/${task}"

  run_adapter "$cli" "$task"

  # argv が空 = CLI が起動していない。lacks 系の判定は真空 PASS するので、
  # 「--sandbox を渡さない」ケースでも起動の成立を先に固定する。
  if [ "$ARGC" -eq 0 ]; then
    bad "${label}: CLI が起動していない（argv 記録が空。以降の判定はすべて真空になるため打ち切り）"
    sed 's/^/    | /' "$WORK/stderr.log" >&2 2>/dev/null || true
    return
  fi

  want_binary="$(cli_binary "$cli")"
  if [ "$BINARY" != "$want_binary" ]; then
    bad "${label}: 起動された実行ファイルが '${BINARY}'（期待: ${want_binary}）— 別 CLI を起動している、または stub を経由していない"
    return
  fi
  if [ "$LAUNCHES" != "$want_launches" ]; then
    bad "${label}: CLI の起動回数が ${LAUNCHES} 回（期待: ${want_launches} 回）— arg.* に残るのは最後の 1 回だけなので、宣言と食い違う起動の argv は未検査のまま素通りする"
    return
  fi
  if [ "$cli" = grok-cli ] && [ "$want_launches" = 2 ]; then
    if [ "$(launch_argc 1)" != 3 ] || [ "$(launch_arg_at 1 0)" != --sandbox ] \
       || [ "$(launch_arg_at 1 1)" != "$want" ] || [ "$(launch_arg_at 1 2)" != inspect ]; then
      bad "${label}: first launch is not the model-free sandbox inspect"
      return
    fi
  fi

  scan_sandbox

  if [ "$want" = "none" ]; then
    if [ "$SB_COUNT" -eq 0 ]; then
      ok "${label}: --sandbox を渡さない"
    else
      bad "${label}: --sandbox を渡さないはずが ${SB_COUNT} 個渡している（form=${SB_FORM} value=${SB_VALUE}）"
      dump_argv
    fi
    return
  fi

  if [ "$SB_COUNT" -eq 0 ]; then
    bad "${label}: --sandbox が argv に無い（期待: ${want}）"
    dump_argv
    return
  fi
  if [ "$SB_COUNT" -gt 1 ]; then
    bad "${label}: --sandbox を ${SB_COUNT} 回渡している — 値が妥当でも codex は重複を拒否して起動前に死ぬ"
    dump_argv
    return
  fi

  if [ "$want" = "boolean" ]; then
    # boolean 単独。等号形は「値を取った」ことの直接の証拠。次の引数が値に見える
    # （`-` 始まりでない）場合も同じ。末尾なら次が無いので、代わりに argv 末尾が
    # そこで切れていないこと（後続フラグの存在）で真空 PASS を防ぐ。
    if [ "$SB_FORM" = "inline" ]; then
      bad "${label}: --sandbox=${SB_VALUE} の等号形で値を取っている（この CLI の --sandbox は boolean）"
      dump_argv
    elif [ "$SB_VALUE_PRESENT" -eq 0 ]; then
      bad "${label}: --sandbox が argv の末尾にある — この CLI は --sandbox の後に必ず別の引数を渡すはずで、末尾は起動行が途中で切れた形"
      dump_argv
    elif [ "${SB_VALUE#-}" != "$SB_VALUE" ]; then
      ok "${label}: --sandbox は値を取らない（次は別フラグ ${SB_VALUE}）"
    else
      bad "${label}: --sandbox が値 '${SB_VALUE}' を取っている（この CLI の --sandbox は boolean）"
      dump_argv
    fi
    return
  fi

  # value 形: 値そのものを固定する。
  if [ "$SB_VALUE_PRESENT" -eq 0 ]; then
    bad "${label}: --sandbox に値が続いていない（期待: ${want}）"
    dump_argv
  elif [ "$SB_VALUE" = "$want" ]; then
    ok "${label}: --sandbox ${want}"
  else
    bad "${label}: --sandbox の値が '${SB_VALUE}'（期待: ${want}）"
    dump_argv
  fi

  # 値が期待と違っても enum 照合は**続ける**。ここで return すると、診断が
  # 「期待のリテラルと違う」で止まり、「そもそもこの CLI はその値を受け付けず
  # 起動前に落ちる」という本質が出力に現れない。2 つは別の失敗で、後者の方が重い。
  enum="$(declared_enum "$cli")"
  if [ "$cli" = grok-cli ] && [ -z "$enum" ]; then
    skipped "${label}: enum 照合は対象外（grok-cli は受け付ける値の集合を公表していない）"
  elif [ -z "$enum" ]; then
    bad "${label}: ${cli} の宣言 enum が空のため照合できない"
  elif in_set "$SB_VALUE" "$enum"; then
    ok "${label}: '${SB_VALUE}' は ${cli} の宣言 enum の要素"
  else
    bad "${label}: '${SB_VALUE}' は ${cli} の宣言 enum {${enum}} に無い — この CLI は起動前に引数解析で落ちる"
  fi
}

echo "-- 層 1: アダプタが渡す argv の実測 --"

# claude-code / copilot-cli のアダプタは --sandbox を渡さない（copilot 1.0.115 以降の
# boolean の --sandbox も使わない。理由は宣言テーブルの provenance）。
for t in review explore implement; do
  expect_sandbox claude-code "$t" none
  expect_sandbox copilot-cli "$t" none
done

# antigravity-cli: --sandbox は boolean（値を取らない）として常に渡す。
for t in review explore implement; do
  expect_sandbox antigravity-cli "$t" boolean
done

# codex: review/explore は read-only、implement は書き込みが要るので workspace-write。
# workspace-write を選ぶのは「CWD 内に閉じる」ためであって、ネットワークを開けるため
# ではない。codex 0.144.5 の実測では read-only / workspace-write はどちらも既定で
# ネットワーク遮断、danger-full-access だけが開放。つまり implement を
# danger-full-access へ寄せる退行は書き込み境界とネットワークの両方を同時に失う。
#
# implement だけ起動回数が 2 なのは、アダプタが本番起動の直前に
# `codex exec --help` で `-C/--cd` の有無を確かめるため（下の「書き込み境界を
# staging へ絞る」節を参照）。
expect_sandbox codex-cli review    read-only
expect_sandbox codex-cli explore   read-only
expect_sandbox codex-cli implement workspace-write 2

# grok: 同じ思想のプロファイル名（workspace が CWD 書き込みを許す側）。
#
# この 3 行は tests/adapter-model-args/verify.sh の「grok: タスク種別ごとの sandbox
# プロファイル」節と**同じ契約を二重に持っている**。承知で残しているのは、向こうが
# 「argv 組み立ての一部としての sandbox」を、こちらが「CLI が受け付ける値かどうか」を
# 見ており、赤くなる理由が違うため。**プロファイル名を変えるときは両方を直すこと**
# — 片側だけ動くと、もう片側が古い契約を主張し続ける。向こうにも相互参照がある。
expect_sandbox grok-cli review    read-only 2
expect_sandbox grok-cli explore   read-only 2
expect_sandbox grok-cli implement workspace

echo "-- inline-output: implement を read-only 相当へ狭める --"

run_adapter codex-cli implement inline
scan_sandbox
if [ "$SB_COUNT" -eq 1 ] && [ "$SB_VALUE" = "read-only" ]; then
  ok "codex-cli/implement inline: --sandbox read-only"
else
  bad "codex-cli/implement inline: read-only sandbox になっていない"
  dump_argv
fi

run_adapter grok-cli implement inline
scan_sandbox
if [ "$SB_COUNT" -eq 1 ] && [ "$SB_VALUE" = "read-only" ]; then
  ok "grok-cli/implement inline: --sandbox read-only"
else
  bad "grok-cli/implement inline: read-only sandbox になっていない"
  dump_argv
fi

for task in review explore; do
  run_adapter claude-code "$task"
  if argv_has_pair --allowed-tools 'Read,Grep,Glob' \
     && argv_has_pair --tools 'Read,Grep,Glob' && argv_has --strict-mcp-config; then
    ok "claude-code/$task: Bash と継承 MCP を公開せず読み取り tools だけを利用可能にする"
  else
    bad "claude-code/$task: 読み取り tools の限定または継承 MCP の除外が無い"
    dump_argv
  fi
done
run_adapter claude-code implement inline
if argv_has_pair --allowed-tools 'Read,Grep,Glob' \
   && argv_has_pair --tools 'Read,Grep,Glob' && argv_has --strict-mcp-config \
   && ! argv_has_pair --allowed-tools 'Read,Grep,Glob,Edit,Write,Bash'; then
  ok "claude-code/implement inline: Edit / Write / Bash / 継承 MCP を公開しない"
else
  bad "claude-code/implement inline: 読み取り専用の tool 集合になっていない"
  dump_argv
fi
run_adapter claude-code implement
if argv_has_pair --allowed-tools 'Read,Grep,Glob,Edit,Write,Bash' \
   && ! argv_has --tools && ! argv_has --strict-mcp-config; then
  ok "claude-code/implement staged: 従来の実装 tools を保つ"
else
  bad "claude-code/implement staged: 通常実装の権限を読み取り専用へ狭めている"
  dump_argv
fi

run_adapter copilot-cli implement inline
if argv_has_pair --deny-tool write && argv_has_pair --deny-tool shell \
   && argv_has --disallow-temp-dir; then
  ok "copilot-cli/implement inline: write / shell / temp-dir を機械的に拒否"
else
  bad "copilot-cli/implement inline: 書き込み permission deny が不足"
  dump_argv
fi

for task in review explore; do
  run_adapter antigravity-cli "$task"
  if argv_has_pair --mode "" && ! argv_has --add-dir && argv_has --disable-slash-commands; then
    ok "antigravity-cli/$task: --mode ''（read-only）かつ --add-dir なしで --disable-slash-commands"
  else
    bad "antigravity-cli/$task: --mode '' / --add-dir 不在 / --disable-slash-commands のいずれかが欠落"
    dump_argv
  fi
done
run_adapter antigravity-cli implement inline
scan_sandbox
if argv_has_pair --mode "" && ! argv_has --add-dir && argv_has --disable-slash-commands \
   && [ "$SB_COUNT" -eq 1 ] && [ "$SB_FORM" = "separate" ] && [ "${SB_VALUE#-}" != "$SB_VALUE" ]; then
  ok "antigravity-cli/implement inline: --mode ''・boolean --sandbox へ狭めて --add-dir を付けない"
else
  bad "antigravity-cli/implement inline: read-only 境界へ狭まっていない"
  dump_argv
fi
run_adapter antigravity-cli implement
if argv_has_pair --mode accept-edits && argv_has_pair --add-dir "$WORK/staging" \
   && argv_has --disable-slash-commands; then
  ok "antigravity-cli/implement staged: --mode accept-edits --add-dir staging --disable-slash-commands"
else
  bad "antigravity-cli/implement staged: --mode accept-edits / --add-dir staging のいずれかが欠落"
  dump_argv
fi

echo "-- antigravity-cli は他のエージェントホストから agy を起動しない（Issue \`#2810\`） --"
# 上の antigravity-cli のケースは run_isolated が印を落とした状態で起動しており、それが対照になる
# （stub が起動して argv を記録した）。ここでは印を 1 つずつ立て、stub が 1 回も起動しないこと・
# 方針による拒否の文言が出ること・非 0 で終わることを 3 タスクとも見る。拒否の文言を見るのは、
# 別理由の失敗（導入確認・プロンプト組み立て）で起動 0 回になった回を緑に数えないため。
for marks in "CLAUDECODE=1" "CODEX_THREAD_ID=stub-thread" "GROK_AGENT=1" "CLAUDECODE=1 ANTIGRAVITY_AGENT=1"; do
  for task in review explore implement; do
    # shellcheck disable=SC2206 # marks は空白区切りの NAME=VALUE 列（値に空白を含まない固定値）
    RUN_ADAPTER_ENV=($marks)
    run_adapter antigravity-cli "$task"
    RUN_ADAPTER_ENV=()
    if [ "$LAUNCHES" -eq 0 ] && [ "$ARGC" -eq 0 ] && [ "$ADAPTER_RC" -ne 0 ] \
       && grep -q '自ホスト専用のレーンです' "$WORK/stderr.log" \
       && grep -q 'Status: incomplete' "$WORK/out.md" 2>/dev/null \
       && grep -q '自ホスト専用のレーンです' "$WORK/out.md" 2>/dev/null; then
      ok "antigravity-cli/$task: ${marks} の下では agy を起動せず、理由を INCOMPLETE の成果物へ残して拒否する（rc=${ADAPTER_RC}）"
    else
      bad "antigravity-cli/$task: ${marks} の下で拒否していないか、成果物に理由が無い（launches=${LAUNCHES} argc=${ARGC} rc=${ADAPTER_RC}）"
      sed -n '1,5p' "$WORK/stderr.log" >&2 || true
    fi
  done
done
# 拒否は導入確認より前（agy が PATH に無くても「not installed」ではなく方針の拒否が出る）。
# PATH から agy を持つディレクトリ（stub の $WORK/bin を含む）を外して確かめる
agy_free_path=""
_ifs_save="$IFS"; IFS=':'
for _dir in $PATH; do
  [ -n "$_dir" ] || continue
  [ -x "$_dir/agy" ] && continue
  agy_free_path="${agy_free_path:+${agy_free_path}:}${_dir}"
done
IFS="$_ifs_save"
RUN_ADAPTER_ENV=(CLAUDECODE=1 "PATH=${agy_free_path}")
run_adapter antigravity-cli review
RUN_ADAPTER_ENV=()
if [ "$ADAPTER_RC" -ne 0 ] && grep -q '自ホスト専用のレーンです' "$WORK/stderr.log" \
   && ! grep -q 'is not installed' "$WORK/stderr.log"; then
  ok "antigravity-cli/review: agy が PATH に無くても導入確認より前に方針で拒否する（rc=${ADAPTER_RC}）"
else
  bad "antigravity-cli/review: agy 不在時に方針の拒否が導入確認より前に出ない（rc=${ADAPTER_RC}）"
  sed -n '1,5p' "$WORK/stderr.log" >&2 || true
fi
# 対照: 自ホストの印（ANTIGRAVITY_AGENT=1）だけなら従来どおり起動する
RUN_ADAPTER_ENV=(ANTIGRAVITY_AGENT=1)
run_adapter antigravity-cli review
RUN_ADAPTER_ENV=()
if [ "$LAUNCHES" -ge 1 ] && [ "$ARGC" -gt 0 ] && ! grep -q '自ホスト専用のレーンです' "$WORK/stderr.log"; then
  ok "antigravity-cli/review: ANTIGRAVITY_AGENT=1 だけなら agy を起動する（対照）"
else
  bad "antigravity-cli/review: ANTIGRAVITY_AGENT=1 だけで起動しなかった（launches=${LAUNCHES} argc=${ARGC} rc=${ADAPTER_RC}）"
fi

echo "-- implement の書き込み境界を staging へ絞る（codex exec -C） --"
#
# `--sandbox workspace-write` が許すのは「エージェントの作業ルート配下」であって
# リポジトリ全体ではない。そのルートを決めるのが `-C/--cd` で、implement だけが
# staging を指す。ここは argv 側の固定で、実際に境界が動くことは層 2 が実 CLI で測る。
#
# review / explore / inline に**付かない**ことも見る。付いていたら read-only 経路の
# 作業ルートまで staging へ移ったということで、リポジトリを起点にした相対パスの
# 読み取りが黙って壊れる。

run_adapter codex-cli implement
scan_cd
if [ "$CD_COUNT" -eq 0 ]; then
  bad "codex-cli/implement: -C/--cd が argv に無い — 書き込み境界がリポジトリ全体のまま（staging 外への書き込みをサンドボックスが止めない）"
  dump_argv
elif [ "$CD_COUNT" -gt 1 ]; then
  bad "codex-cli/implement: -C/--cd を ${CD_COUNT} 個渡している — 値が妥当でも clap は重複を拒否し、起動前に死ぬ"
  dump_argv
elif [ "$CD_VALUE_PRESENT" -eq 0 ]; then
  bad "codex-cli/implement: -C に値が続いていない（期待: ${WORK}/staging）"
  dump_argv
elif [ "$CD_VALUE" = "$WORK/staging" ]; then
  ok "codex-cli/implement: -C ${WORK}/staging（書き込みルート = staging）"
else
  bad "codex-cli/implement: -C の値が '${CD_VALUE}'（期待: ${WORK}/staging）— staging 以外を書き込みルートにしている"
  dump_argv
fi

# 能力確認の起動が「help を見ただけ」であることを固定する。ここを見ないと、
# プリフライトの名目で本番相当の argv を投げる形（= 課金される 2 回目）が
# 起動回数の宣言だけで通ってしまう。
if [ "$LAUNCHES" = "2" ] && launch_is_help_probe 1; then
  ok "codex-cli/implement: 1 回目の起動は 'exec --help' のみ（-C 能力確認）で、本番は 2 回目"
else
  bad "codex-cli/implement: プリフライトが 'exec --help' 単独ではない（launches=${LAUNCHES} / 1 回目 argc=$(launch_argc 1)）"
  dump_argv
fi

for t in review explore; do
  run_adapter codex-cli "$t"
  scan_cd
  if [ "$CD_COUNT" -eq 0 ]; then
    ok "codex-cli/${t}: -C/--cd を渡さない（read-only 経路の作業ルートは動かさない）"
  else
    bad "codex-cli/${t}: -C/--cd を渡している（form=${CD_FORM} value=${CD_VALUE}）— read-only の作業ルートまで staging へ移している"
    dump_argv
  fi
done

run_adapter codex-cli implement inline
scan_cd
if [ "$CD_COUNT" -eq 0 ]; then
  ok "codex-cli/implement inline: -C/--cd を渡さない（書かない実行に書き込みルートは要らない）"
else
  bad "codex-cli/implement inline: -C/--cd を渡している（form=${CD_FORM} value=${CD_VALUE}）"
  dump_argv
fi

# 旧版 codex（`-C/--cd` を持たない）の検出。ここが無いと、絞り込みは
# 「新しい codex が入っているマシンでだけ効く保護」になり、古い CLI では
# **リポジトリ全体を書ける境界のまま黙って走る**。stub の help を差し替えて
# 旧版を再現し、fail-loud を実測する。
STUB_CODEX_HELP="$CODEX_HELP_LEGACY"
run_adapter codex-cli implement
STUB_CODEX_HELP=""
if [ "$ADAPTER_RC" -eq 0 ]; then
  bad "codex-cli/implement: -C/--cd を持たない codex でも成功した（広い境界のまま走っている）"
  dump_argv
elif [ "$LAUNCHES" != "1" ] || ! launch_is_help_probe 1; then
  bad "codex-cli/implement: 旧版検出後も CLI を起動している（launches=${LAUNCHES}）— 検出しただけで走らせては意味がない"
  dump_argv
elif grep -q -- '-C, --cd' "$WORK/stderr.log"; then
  ok "codex-cli/implement: -C/--cd を持たない codex を rc=${ADAPTER_RC} で拒否し、本番起動を行わない"
else
  bad "codex-cli/implement: 旧版を拒否したが、理由（-C, --cd の不在）が stderr に出ていない"
  sed 's/^/    | /' "$WORK/stderr.log" >&2 2>/dev/null || true
fi

# codex: implement がネットワーク遮断を明示的に pin していること。
#
# 層 2 が検査しているのは**キー名が実 CLI に認識されるか**であって、そのキーが
# 実際に argv へ載っているかではない。pin は配列で組み立てているので、組み立てが
# 黙って空になる形（heredoc の取りこぼし、set -u 下の空配列展開の書き損じ）だと
# 保護が消えたまま全検査が緑になる。argv 側からも押さえる。
#
# review/explore に載っていないことも見る。載っていたら、モード非依存の pin へ
# 変質したということ — このキーは workspace-write にしか効かないので、read-only に
# 付いていれば「効いているつもり」の設定が増えたことになる。
CODEX_NET_PIN_FLAG="-c"
CODEX_NET_PIN_VALUE="sandbox_workspace_write.network_access=false"
expect_net_pin() {
  # bash 3.2 は同一の `local` 文の中で先に代入した変数を後続の展開から見られない
  # （`local a="$1" b="${a}"` が set -u で unbound variable になる）。文を分ける。
  local task="$1" want="$2" i=0 found=0
  local label="codex-cli/${task}"
  run_adapter codex-cli "$task"
  if [ "$ARGC" -eq 0 ]; then
    bad "${label}: CLI が起動していない（network pin の判定不能）"
    return
  fi
  while [ "$i" -lt "$ARGC" ]; do
    if [ "$(arg_at "$i")" = "$CODEX_NET_PIN_FLAG" ] \
       && [ "$(arg_at "$((i + 1))")" = "$CODEX_NET_PIN_VALUE" ]; then
      found=1; break
    fi
    i=$((i + 1))
  done
  if [ "$want" = "yes" ] && [ "$found" -eq 1 ]; then
    ok "${label}: ネットワーク遮断を ${CODEX_NET_PIN_FLAG} ${CODEX_NET_PIN_VALUE} で明示している"
  elif [ "$want" = "yes" ]; then
    bad "${label}: ネットワーク遮断の pin が argv に無い — 利用者の config が network_access=true なら、何の signal も無しにネット接続された implement 実行になる"
    dump_argv
  elif [ "$found" -eq 1 ]; then
    bad "${label}: workspace-write 専用の pin が ${task} にも付いている（このキーは read-only には効かない）"
    dump_argv
  else
    ok "${label}: ネットワーク pin は付けない（workspace-write 専用のため）"
  fi
}

expect_net_pin implement yes
expect_net_pin review    no
expect_net_pin explore   no

# 未知の task-type（アダプタ直叩きで到達しうる。parse_adapter_args も
# multi-agent.sh も --task-type を allowlist で検証していない）。case の `*)`
# 既定枝は死んだコードではないので、安全側の値に落ちることを固定する。
expect_sandbox codex-cli no-such-task-type read-only
expect_sandbox grok-cli  no-such-task-type read-only 2
expect_sandbox antigravity-cli no-such-task-type boolean

# 層 1 の網羅確認。DECLARED_CLIS × 実 task-type の全組が検査されたか。
uncovered=""
for cli in $DECLARED_CLIS; do
  for t in review explore implement; do
    in_set "${cli}/${t}" "$COVERED" || uncovered="${uncovered} ${cli}/${t}"
  done
done
if [ -z "$uncovered" ]; then
  ok "層 1: DECLARED_CLIS × 全 task-type を網羅している"
else
  bad "層 1: 未検査の組がある:${uncovered} — 宣言テーブルに載っていても expect_sandbox の呼び出しが無ければ何も検証されない"
fi

# ── 層 2: 宣言 enum ⊆ 実 CLI の enum ────────────────────────────────────────────
echo "-- 層 2: 宣言と実 CLI の突き合わせ --"

# ヘルプ出力は**一度ファイルへ受けてから**処理する。CLI から awk / grep へ直接
# パイプすると、早期 exit した下流のせいで上流の CLI が SIGPIPE で死に、pipefail 下では
# その 141 がパイプライン全体の rc になる — 「一致しなかった」と区別がつかない偽陰性で、
# しかもこの suite ではそれが「照合したうえで問題なし」に見える。
# tests/run-all/verify.sh の case 10 がパイプ入力への `grep -q*` を同じ理由で禁じている。
# ファイル経由ならパイプが無い。
#
# rc は捨てずに CAPTURE_RC へ残す。捨てると「ヘルプ書式が変わった」と
# 「CLI が壊れていて何も出せなかった」が同じ診断になり、読み手を出ていない出力の
# 比較へ送ることになる。
#
# help_stream <cli> — 実 CLI が --help を書き出す先（provenance つき。Issue `#2830`）
#   stdout        : stdout だけを読む
#   stdout+stderr : stdout と stderr を両方読む（stdout → stderr の順に連結する）
#
# stderr まで読むのは、--sandbox の行を**見つけたこと**を緑の錨にしている CLI だけ。
# claude-code / copilot-cli の照合は「--sandbox が無い」という否定の主張なので、
# stderr を読ませると、stdout が空で stderr に警告 1 行だけが出た回が
# 「ヘルプに --sandbox は無い」の緑になる（照合できないまま通さない、の破れ）。
# codex / grok も stdout のまま据え置く（層 2 の結果を変えない）。
#
# provenance:
#   claude-code / codex-cli / copilot-cli / grok-cli
#               → stdout（層 2 の導入以来、stdout だけで照合が成立してきた）
#   antigravity-cli
#               → agy 1.5.1 は usage を stderr へ出し、stdout は 0 バイト
#                 （2026-11-17 macOS 実測: rc=0、stdout=0 bytes、stderr=3319 bytes、
#                 先頭行 "Usage of agy:"、26 行目が "  --sandbox  Run in a sandbox ..."）。
#                 Issue `#2830` の報告では 1.1.24 も同じ形（stderr=2675 bytes）。
#                 stderr だけにせず stdout も読むのは、stdout へ出す版に変わっても
#                 照合そのものは変わらないため。stdout が空のまま stderr が増えても
#                 「--sandbox 行が見つからない」は赤のままなので、足しても緑へは倒れない。
#                 なお agy のヘルプは値の有無を表示しない（値を取る --mode / --add-dir も
#                 --sandbox と同じ形で並ぶ）。値を取らないことはヘルプではなく、下の
#                 引数解析の probe（agy_argv_verdict）で確かめる。
help_stream() {
  case "$1" in
    claude-code)     echo "stdout" ;;
    codex-cli)       echo "stdout" ;;
    copilot-cli)     echo "stdout" ;;
    grok-cli)        echo "stdout" ;;
    antigravity-cli) echo "stdout+stderr" ;;
    *)               echo "" ;;
  esac
}

CAPTURE_RC=0
# capture_help <cli> <出力ファイル> <コマンド...> — help_stream の宣言どおりに取り込む。
# stderr は宣言に関わらず <出力ファイル>.err にも残す（rc≠0 の診断と出力先の手がかり）。
# 宣言の無い CLI は出力を空にして help_unusable の「空」へ倒す（推測で stdout を読まない）。
capture_help() {
  local cli="$1" out="$2" stream
  shift 2
  stream="$(help_stream "$cli")"
  : > "$out"
  if "$@" >"$out" 2>"${out}.err"; then CAPTURE_RC=0; else CAPTURE_RC=$?; fi
  case "$stream" in
    stdout) ;;
    stdout+stderr) cat "${out}.err" >> "$out" ;;
    *) : > "$out" ;;
  esac
}

# help_unusable <cli> <出力ファイル> — 使えないヘルプなら診断を出して 0 を返す。
# 読む先が空でも stderr に何か出ていれば、そのバイト数を添える。出力先が変わったのか
# CLI が何も出せなかったのかを、出ていない出力の比較へ読み手を送らずに切り分けるため。
help_unusable() {
  local label="$1" out="$2" err_bytes=0
  if [ "$CAPTURE_RC" -ne 0 ]; then
    bad "${label}: --help が rc=${CAPTURE_RC} で終了した（ヘルプ書式の問題ではなく CLI 側の異常。宣言を照合できないまま通さない）"
    sed 's/^/    | /' "${out}.err" >&2 2>/dev/null || true
    return 0
  fi
  if [ ! -s "$out" ]; then
    if [ -z "$(help_stream "$label")" ]; then
      bad "${label}: help_stream に出力先の宣言が無い（読む先を推測しないので照合できない。実測した出力先を help_stream へ足すこと）"
      return 0
    fi
    if [ -s "${out}.err" ]; then err_bytes="$(wc -c < "${out}.err")"; err_bytes=$((err_bytes + 0)); fi
    if [ "$err_bytes" -gt 0 ]; then
      bad "${label}: --help が空を返した（読む先は help_stream=$(help_stream "$label")。stderr には ${err_bytes} バイト出ている — 出力先が変わったなら help_stream を実測で見直すこと。照合できないまま通さない）"
    else
      bad "${label}: --help が空を返した（照合できないまま通さない）"
    fi
    return 0
  fi
  return 1
}

# codex の `--sandbox` ブロックから [possible values: ...] を切り出す。
# 値行に到達する前に**次のオプション行**が来たらヘルプの書式が変わったということ。
# その場合は空を返し、呼び出し側が fail する（照合できないまま緑にしない）。
codex_live_enum() {
  awk '
    # 実 CLI は TTY 判定に依らず --help へ SGR を付けることがある（codex-cli 0.164
    # で実測。色付きの `-s, --sandbox` は素の行頭照合を外す）。
    { gsub(/\033\[[0-9;]*m/, "") }
    /^[[:space:]]*-s, --sandbox </ { inblock = 1; next }
    inblock && /\[possible values:/ {
      sub(/^.*\[possible values:[[:space:]]*/, "")
      sub(/\].*$/, "")
      gsub(/,/, " ")
      print
      exit
    }
    inblock && /^[[:space:]]*-[A-Za-z-]/ { exit }
  ' "$1"
}

LAYER2_TOTAL=$((LAYER2_TOTAL + 1))
if command -v codex >/dev/null 2>&1; then
  capture_help codex-cli "$WORK/codex-help.txt" codex exec --help
  if help_unusable "codex-cli" "$WORK/codex-help.txt"; then
    :
  else
    LAYER2_RUN=$((LAYER2_RUN + 1))
    live_enum="$(codex_live_enum "$WORK/codex-help.txt" || true)"
    if [ -z "$live_enum" ]; then
      bad "codex-cli: --sandbox の [possible values:] をヘルプから抽出できない（ヘルプは取得できているので書式変更。宣言を照合できないまま通さない）"
    # 実 CLI が enum を公表しているなら、宣言側は「照合可能」でなければならない。
    #
    # これが無いと層 0 を回避できる: enum_live_checkable を no にして declared_enum を
    # 空にすると、grok の正当な形（公表しない CLI）と区別がつかず、層 0 は整合と判定し、
    # 層 2 は空集合を自明に部分集合として通す。両方の宣言はテストを書く人が触れる側
    # なので、**実 CLI の出力**という外部の権威で checkable の側を固定する。
    # grok 側は逆向き（公表し始めたら赤）を既に見ているので、これで両方向が閉じる。
    elif [ "$(enum_live_checkable codex-cli)" != "yes" ]; then
      bad "codex-cli: 実 CLI は [possible values:] を公表している（実測: ${live_enum}）のに enum_live_checkable が 'no' — この宣言だと declared_enum が空でも層 0・層 2 の両方を通ってしまう"
    # 空の宣言に対して肯定を出さない。空集合は自明に部分集合なので下のループは
    # 0 回まわり、「実測: <live_enum>」を添えた ✓ が**比較していない**まま出る。
    # 層 0 が空宣言を落とすので通常は到達しないが、肯定の文面が実際に行った比較を
    # 超えて主張する形はここに残さない。
    elif [ -z "$(declared_enum codex-cli)" ]; then
      bad "codex-cli: declared_enum が空のまま層 2 に到達した（比較対象が無いので照合は成立していない）"
    else
      missing=""
      for v in $(declared_enum codex-cli); do
        in_set "$v" "$live_enum" || missing="${missing} ${v}"
      done
      if [ -z "$missing" ]; then
        ok "codex-cli: 宣言 enum が実 CLI の [possible values:] に含まれる（実測: ${live_enum}）"
      else
        bad "codex-cli: 宣言 enum のうち${missing} が実 CLI に無い（実測: ${live_enum}）— 宣言側が腐っている"
      fi
    fi
  fi
else
  skipped "codex-cli: codex が PATH に無いため実 enum と照合していない（宣言の腐りは検出できていない）"
fi

# grok: enum を公表しないという前提そのものを検査する。公表され始めたら
# declared_enum / enum_live_checkable を見直す合図。
#
# 否定の主張なので**肯定のアンカーが要る**。「見つからなかった」を根拠に緑を出す
# 検査は、ヘルプが取れなかった・ブロックの書式が変わった・短縮フラグ形
# （`-s, --sandbox <PROFILE>`）になった、のいずれでも黙って緑になる（レビューで
# 4 通り実測）。まず `--sandbox` ブロックを**見つけられたこと**を確認し、
# 見つけられなければ失敗させる。
LAYER2_TOTAL=$((LAYER2_TOTAL + 1))
if command -v grok >/dev/null 2>&1; then
  capture_help grok-cli "$WORK/grok-help.txt" grok --help
  if help_unusable "grok-cli" "$WORK/grok-help.txt"; then
    :
  else
    # grok 1.0.70 は標準出力が TTY でなくても --help に SGR を付ける
    # （2026-10-28、この環境で grok --help をファイルへ受けて実測。`--sandbox` が
    # 太字だと下の行頭照合が外れ、フラグがあるのに「ブロックが見つからない」になる）。
    # codex 側と同じく色を外してから見る。色を残したまま緑にはしない。
    grok_probe="$(awk '
      { gsub(/\033\[[0-9;]*m/, "") }
      /^[[:space:]]*(-[A-Za-z], )?--sandbox[ =<]/ { inblock = 1; block = 1 }
      inblock && /\[possible values:/ { values = 1; exit }
      inblock && seen && /^[[:space:]]*-[A-Za-z-]/ { exit }
      inblock { seen = 1 }
      END { printf "%d %d\n", block, values }
    ' "$WORK/grok-help.txt")"
    LAYER2_RUN=$((LAYER2_RUN + 1))
    case "$grok_probe" in
      "0 0")
        bad "grok-cli: --help に --sandbox のブロックが見つからない（フラグ名かヘルプ書式が変わった。前提を再確認できないまま通さない）" ;;
      "1 0")
        ok "grok-cli: --help の --sandbox ブロックは見つかるが受け付ける値の集合は公表していない（照合不能という前提は今も成立）" ;;
      *)
        bad "grok-cli: --help が [possible values:] を公表し始めた — declared_enum / enum_live_checkable を見直して enum 照合を有効化すること" ;;
    esac
  fi
else
  skipped "grok-cli: grok が PATH に無いため前提（enum 非公表）を再確認していない"
fi

# none_help_verdict <ヘルプのファイル> — shape=none の CLI の --help に現れた --sandbox の
# 形を 1 語で返す（Issue `#3134`）。実 CLI の照合と下の stub ケースが同じ関数を通る。
#   absent     : --sandbox がどこにも現れない
#   boolean    : 字下げした --sandbox の宣言行があり、値の表記が無い
#   valued     : 宣言行に値の表記（<...> / [...] / {...} / = / metavar 1 語）が付くか、
#                その説明ブロック（次のオプション行か空行まで）に [possible values:] がある
#   unanchored : --sandbox に言及する行はあるが宣言行が無い（ヘルプ書式が変わったか、
#                文中で触れているだけ。どの形とも読めないので照合できないまま通さない）
# 「無い」を緑にする照合なので、宣言行を見つけられなかった --sandbox の言及は
# absent に数えない（旧版の検査が「どこかに現れたら赤」だった強さを保つ）。
none_help_verdict() {
  LC_ALL=C awk '
    { gsub(/\033\[[0-9;]*[[:alpha:]]/, "") }
    inblock {
      if ($0 ~ /^[[:space:]]*$/ || $0 ~ /^[[:space:]]*-[[:alnum:]-]/) inblock = 0
      else if ($0 ~ /\[possible values:/) valued = 1
    }
    # 宣言行は「字下げ + （短縮形, ）--sandbox」の後ろが、行末・= ・空白 2 つ以上
    # （説明との区切り）・値の表記（<...> / [...] / {...} / metavar 1 語 + 区切り）の
    # どれかで続く行だけ。説明文の折り返しが "--sandbox is ignored" のように
    # 字下げした行頭で触れるだけの回を宣言行に数えない（unanchored へ落とす）。
    match($0, /^[[:space:]]+(-[[:alnum:]], *)?--sandbox/) {
      rest = substr($0, RSTART + RLENGTH)
      metavar = (rest ~ /^[[:space:]][[:alpha:]][[:alnum:]_-]*([[:space:]][[:space:]]|$)/)
      if (rest ~ /^([[:space:]]*$|=|[[:space:]][[:space:]]|[[:space:]]+[<[{])/ || metavar) {
        decl = 1; inblock = 1
        if (rest ~ /^[[:space:]]*[=<[{]/ || metavar || rest ~ /^[[:space:]]+[A-Z][A-Z_-]*([[:space:]][[:space:]]|$)/ \
            || $0 ~ /\[possible values:/) valued = 1
        next
      }
    }
    /--sandbox/ { mention = 1 }
    END {
      if (decl) print (valued ? "valued" : "boolean")
      else if (mention) print "unanchored"
      else print "absent"
    }
  ' "$1"
}

# none_help_report <cli> <判定語> — 判定語を none_help_forms と突き合わせて ok / bad を出す。
none_help_report() {
  local cli="$1" verdict="$2" forms label="${3:-$1}"
  forms="$(none_help_forms "$cli")"
  if in_set "$verdict" "$forms"; then
    case "$verdict" in
      absent)  ok "${label}: --help に --sandbox は無い（宣言 none_help_forms=${forms} の absent。アダプタは渡さない）" ;;
      boolean) ok "${label}: --help の --sandbox は値を取らない形（宣言 none_help_forms=${forms} の boolean。アダプタは渡さない）" ;;
      *)       bad "${label}: none_help_forms に想定外の形 ${verdict} が受理された（層 0 の検査を見直すこと）" ;;
    esac
    return 0
  fi
  case "$verdict" in
    absent)
      bad "${label}: --help から --sandbox が消えた（宣言 none_help_forms=${forms}）— none_help_forms を実測で見直すこと" ;;
    boolean)
      bad "${label}: --help に値を取らない --sandbox が現れた（宣言 none_help_forms=${forms}）— アダプタが渡さないなら none_help_forms へ boolean を足し、渡すなら sandbox_shape を boolean にすること" ;;
    valued)
      bad "${label}: --help の --sandbox が値を取る形になった（宣言 none_help_forms=${forms}）— shape=value として宣言列挙で照合すること" ;;
    unanchored)
      bad "${label}: --help が --sandbox に言及しているが宣言行が読めない（ヘルプ書式が変わった。形を照合できないまま通さない）" ;;
    *)
      bad "${label}: --help の判定語が想定外（${verdict:-<空>}）— none_help_verdict の戻り値を見直すこと" ;;
  esac
  return 1
}

# claude-code / copilot-cli: 実 CLI の --help の --sandbox が、none_help_forms で宣言した
# 形のどれかであることの再確認。grok の前提を検査しておきながらこちらを見ないのは
# 非対称で、--sandbox の形が変わった日に層 1 が古い契約（渡さないのが正しい）を
# 主張し続ける。copilot-cli は版で形が分かれる（1.0.114 以前 absent / 1.0.115 以降 boolean）。
for pair in "claude-code claude" "copilot-cli copilot"; do
  set -- $pair
  cli="$1"; bin="$2"
  LAYER2_TOTAL=$((LAYER2_TOTAL + 1))
  if command -v "$bin" >/dev/null 2>&1; then
    capture_help "$cli" "$WORK/${bin}-help.txt" "$bin" --help
    if help_unusable "$cli" "$WORK/${bin}-help.txt"; then
      continue
    fi
    LAYER2_RUN=$((LAYER2_RUN + 1))
    none_help_report "$cli" "$(none_help_verdict "$WORK/${bin}-help.txt")" || true
  else
    # 公開時の許否が異なるため、静的照合でも CLI ごとに識別できる理由を出す。
    case "$cli" in
      copilot-cli)
        skipped "copilot-cli: copilot が PATH に無いため none 宣言の前提を再確認していない" ;;
      claude-code)
        skipped "claude-code: claude が PATH に無いため none 宣言の前提を再確認していない" ;;
      *) bad "${cli}: ${bin} 不在時の扱いが未定義" ;;
    esac
  fi
done

# agy_help_verdict <出力ファイル> <コマンド...> — antigravity-cli の --help の判定を 1 語で返す。
# 実 CLI の照合と下の stub ケースが**同じ関数**を通る（取り込み方を stub 側だけ別に
# 書くと、実 CLI の取り込みを壊しても stub ケースは緑のまま残る）。ok / bad はここで
# 呼ばない — stub ケースを層 2 の照合件数（LAYER2_RUN）へ数えないため。
#   rc=<N>   : --help が非 0 で終わった
#   empty    : help_stream の読む先がどれも空
#   declared : --sandbox の宣言行があり、値の表記（<...> / [possible values:]）が無い
#   shape    : --sandbox の宣言行が無いか、値の表記が付いた
# agy のヘルプは値の有無を表示しない（provenance の注記）ので、declared は「値を取らない」
# ことの証明ではない。それは agy_argv_verdict が引数解析で確かめる。
agy_help_verdict() {
  local out="$1"
  shift
  capture_help antigravity-cli "$out" "$@"
  if [ "$CAPTURE_RC" -ne 0 ]; then echo "rc=${CAPTURE_RC}"; return 0; fi
  if [ ! -s "$out" ]; then echo "empty"; return 0; fi
  # --sandbox は**オプション宣言行**（行頭の空白の後に置かれたフラグ）だけで数える。
  # stdout と stderr を両方読むので、stderr の警告文が --sandbox に言及しただけで
  # 「ヘルプに載っている」と数えると、ヘルプから消えた回が緑になる。
  if LC_ALL=C awk '
    { gsub(/\033\[[0-9;]*[[:alpha:]]/, "") }
    /^[[:space:]]+(-[[:alnum:]], *)?--sandbox([[:space:]=]|$)/ {
      saw = 1
      if ($0 ~ /--sandbox[[:space:]=]*<[^>]+>/ || $0 ~ /\[possible values:/) bad_val = 1
    }
    END { exit((saw && !bad_val) ? 0 : 1) }
  ' "$out"; then
    echo "declared"
  else
    echo "shape"
  fi
}

# ── agy の引数解析 probe（エージェントを起動しない） ──
# --sandbox が値を取らないこと（sandbox_shape=boolean）は、ヘルプからは読めない。そこで
# 未定義フラグを 2 本、確かめたいフラグの後ろへ置き、どちらがエラーに名指しされるかを見る。
# 値を取らないフラグなら 2 本とも未定義として名指しされ、値を取るフラグなら 1 本目は値として
# 消費されて 2 本目だけが名指しされる。どちらの場合も 2 本目が未定義なので引数解析で
# rc≠0 に終わり、エージェントは起動しない。
# 2026-11-17 macOS 実測（agy 1.5.1）: `--sandbox A B` → "flags provided but not defined:
# -A -B" rc=2、`--mode A B` と `--add-dir A B` → "... not defined: -B" rc=2、`A` 単独 →
# "... not defined: -A" rc=2。3 回繰り返して同じ出力。stdout は 0 バイト。
#
# 対照を 2 本、毎回 --sandbox より先に測る（区別できる前提そのものの確認）:
#   未定義フラグ単独 → a（未定義フラグを名指しすること）
#   値を取る --mode   → b（値の消費が名指しの欠落として観測できること。--mode はアダプタが
#                         `--mode accept-edits` / `--mode ''` で渡す値つきフラグ）
# 対照が崩れたら --sandbox は測らずに赤にする。未定義フラグを無視して起動まで進む版に
# 変わった場合に備え、各呼び出しは stdin を /dev/null にし、時間を上限する。
#
# 上限は「alarm を掛けてから exec する」形にしない。その形で SIGALRM を受けるのは agy
# 自身で、Go のプログラムは SIGALRM を受けても終了しない（この形で SIGALRM を無視する
# 子を起こすと、上限 1 秒でも子が終わるまで待って rc=0 になった。2026-11-17 macOS 実測）。
# 親の perl が fork した子を waitpid で待ち、親自身が受けた alarm で子のプロセスグループ
# ごと SIGKILL して rc=142 を返す（子は exec の前に setpgrp で自分のグループを作る）。
AGY_PROBE_A="--ff-contract-probe-a"
AGY_PROBE_B="--ff-contract-probe-b"
AGY_PROBE_TIMEOUT=10
AGY_PROBE_WATCHDOG='my $t = shift; my $pid = fork; defined $pid or exit 125;
if (!$pid) { setpgrp(0, 0); exec @ARGV; exit 127 }
my $to = 0;
eval { local $SIG{ALRM} = sub { die "timeout\n" }; alarm $t; waitpid($pid, 0); alarm 0; 1 } or $to = 1;
if ($to) { kill "KILL", -$pid; waitpid($pid, 0); exit 142 }
exit(($? & 127) ? 128 + ($? & 127) : ($? >> 8));'

# agy_probe_names <出力ファイル> <コマンド...> — エラーに名指しされた probe フラグを 1 語で返す。
#   a+b / a / b / none : 名指しされた組（rc≠0 で終わった回）
#   launched           : rc=0（引数解析で止まらなかった）
#   timeout            : 上限時間に達して打ち切った（監視側の rc=142）
agy_probe_names() {
  local out="$1" rc=0 a=0 b=0
  shift
  if ( cd "$WORK" && perl -e "$AGY_PROBE_WATCHDOG" "$AGY_PROBE_TIMEOUT" "$@" ) </dev/null >"$out" 2>&1; then rc=0; else rc=$?; fi
  if [ "$rc" -eq 0 ]; then echo "launched"; return 0; fi
  if [ "$rc" -eq 142 ]; then echo "timeout"; return 0; fi
  if grep -q -e "-${AGY_PROBE_A#--}" "$out"; then a=1; fi
  if grep -q -e "-${AGY_PROBE_B#--}" "$out"; then b=1; fi
  case "${a}${b}" in
    11) echo "a+b" ;;
    10) echo "a" ;;
    01) echo "b" ;;
    *)  echo "none" ;;
  esac
}

# agy_argv_verdict <出力ファイルの接頭辞> <agy の実行ファイル> — 判定語を 1 語で返す。
# 実 CLI の照合と下の stub ケースが同じ関数を通る（ok / bad はここで呼ばない）。
#   boolean          : --sandbox の後ろの 2 本がともに名指しされた（値として消費しない）
#   valued           : --sandbox が 1 本目を値として消費した
#   control:<u>/<m>  : 対照が成立しない（未定義フラグ単独=<u>、--mode=<m>）
#   sandbox:<語>     : --sandbox の probe が想定外（起動まで進んだ・時間切れ・名指し無し）
agy_argv_verdict() {
  local prefix="$1" bin="$2" u m s
  u="$(agy_probe_names "${prefix}-unknown.txt" "$bin" "$AGY_PROBE_A")"
  m="$(agy_probe_names "${prefix}-mode.txt" "$bin" --mode "$AGY_PROBE_A" "$AGY_PROBE_B")"
  if [ "$u" != "a" ] || [ "$m" != "b" ]; then echo "control:${u}/${m}"; return 0; fi
  s="$(agy_probe_names "${prefix}-sandbox.txt" "$bin" --sandbox "$AGY_PROBE_A" "$AGY_PROBE_B")"
  case "$s" in
    a+b) echo "boolean" ;;
    b)   echo "valued" ;;
    *)   echo "sandbox:${s}" ;;
  esac
}

# ── 取り込みと probe の自己検査（stub。実 CLI 不要・常に走る。Issue `#2830`） ──
# 実 agy は導入の仕方によって PATH に無く（2026-11-17 の macOS 実測では
# /Applications/Gemini.app/Contents/Helpers/agy にあり、PATH には無かった）、その
# 環境では下の実 CLI 照合が skip になり、取り込み方や probe の退行が見えない。ヘルプを
# 書き出す先・終了コード・--sandbox の形・引数解析のふるまいを stub で与え、実 CLI と同じ
# agy_help_verdict / agy_argv_verdict を通して判定語を固定する。
# agy-help-boolean は agy 1.5.1 の --help（stderr）からの抜粋。agy-help-valued は agy の
# 書式ではなく、値の表記（<...>）が現れたら赤になることを確かめるための仮の形。
HELP_STUB_DIR="$WORK/help-stubs"
mkdir -p "$HELP_STUB_DIR"
AGY_HELP_BOOLEAN="$HELP_STUB_DIR/agy-help-boolean.txt"
AGY_HELP_VALUED="$HELP_STUB_DIR/agy-help-valued.txt"
STUB_WARNING="$HELP_STUB_DIR/warning.txt"
cat > "$AGY_HELP_BOOLEAN" <<'HELP'
Usage of agy:
  --add-dir                       Add a directory to the workspace (repeatable) (default [])
  --sandbox                       Run in a sandbox with terminal restrictions enabled
HELP
cat > "$AGY_HELP_VALUED" <<'HELP'
Usage of agy:
  --add-dir                       Add a directory to the workspace (repeatable) (default [])
  --sandbox <PROFILE>             Run in a sandbox with the given profile
HELP
AGY_HELP_NO_SANDBOX="$HELP_STUB_DIR/agy-help-no-sandbox.txt"
STUB_SANDBOX_MENTION="$HELP_STUB_DIR/sandbox-mention.txt"
cat > "$AGY_HELP_NO_SANDBOX" <<'HELP'
Usage of agy:
  --add-dir                       Add a directory to the workspace (repeatable) (default [])
HELP
echo "--sandbox is not available on this platform" > "$STUB_SANDBOX_MENTION"
echo "warning: config file not found, using defaults" > "$STUB_WARNING"
# make_help_stub <名前> <stdout へ出すファイル | -> <stderr へ出すファイル | -> <rc>
make_help_stub() {
  {
    echo '#!/usr/bin/env bash'
    [ "$2" = "-" ] || printf 'cat %q\n' "$2"
    [ "$3" = "-" ] || printf 'cat %q >&2\n' "$3"
    echo "exit $4"
  } > "$HELP_STUB_DIR/$1"
  chmod +x "$HELP_STUB_DIR/$1"
}
make_help_stub agy-stderr - "$AGY_HELP_BOOLEAN" 0
make_help_stub agy-valued - "$AGY_HELP_VALUED" 0
make_help_stub agy-stdout "$AGY_HELP_BOOLEAN" - 0
make_help_stub agy-silent - - 0
make_help_stub agy-rc - "$AGY_HELP_BOOLEAN" 2
make_help_stub agy-mention "$AGY_HELP_NO_SANDBOX" "$STUB_SANDBOX_MENTION" 0
make_help_stub warn-only - "$STUB_WARNING" 0

# expect_agy_verdict <stub 名> <期待する判定語> <説明>
expect_agy_verdict() {
  local got
  got="$(agy_help_verdict "$HELP_STUB_DIR/$1.out" "$HELP_STUB_DIR/$1" --help)"
  if [ "$got" = "$2" ]; then
    ok "antigravity-cli 取り込み（stub）: $3 → ${got}"
  else
    bad "antigravity-cli 取り込み（stub）: $3 → 期待 ${2} / 実際 ${got:-<空>}"
  fi
}
expect_agy_verdict agy-stderr declared "ヘルプを stderr だけへ出す（agy 1.1.24 / 1.5.1 の形）なら --sandbox の宣言行を照合する"
expect_agy_verdict agy-valued shape "stderr のヘルプで --sandbox に値の表記が付いたら赤（stderr の中身を実際に照合している）"
expect_agy_verdict agy-stdout declared "ヘルプを stdout へ出す版でも照合する"
expect_agy_verdict agy-silent empty "stdout・stderr とも空なら照合できないまま通さない"
expect_agy_verdict agy-rc rc=2 "--help が非 0 で終われば照合できないまま通さない"
expect_agy_verdict agy-mention shape "ヘルプに --sandbox が無く stderr の文が行頭で言及するだけの回は赤（字下げした宣言行だけを数える）"

# 否定の主張（--sandbox が無い）で照合する CLI は stdout だけを読む。stderr の警告を
# ヘルプと取り違えると「--sandbox は無い」の緑になる（help_stream の注記）。
for cli in claude-code copilot-cli; do
  capture_help "$cli" "$HELP_STUB_DIR/warn-only-${cli}.out" "$HELP_STUB_DIR/warn-only" --help
  if [ "$CAPTURE_RC" -eq 0 ] && [ ! -s "$HELP_STUB_DIR/warn-only-${cli}.out" ]; then
    ok "${cli} 取り込み（stub）: stdout が空で stderr に警告だけが出た回はヘルプを空と読む（否定の照合を緑にしない）"
  else
    bad "${cli} 取り込み（stub）: stderr の警告をヘルプとして読んだ（rc=${CAPTURE_RC}）— help_stream が stdout 以外になっている"
  fi
done

# shape=none の CLI の --help の形（Issue `#3134`）。実 CLI と同じ capture_help →
# none_help_verdict → none_help_report を通す。copilot-1.0.117 は copilot 1.0.117 の
# --help（stdout）からの抜粋、copilot-old は --sandbox を持たない旧版の形。値の表記つきの
# 形は copilot の書式に合わせた仮の形で、値を取る版になったら赤になることを確かめる。
# expect_none_help <stub 名> <cli> <stdout へ出す本文> <期待する判定語> <受理 yes/no> <説明>
expect_none_help() {
  local name="$1" cli="$2" body="$3" want="$4" want_accept="$5" desc="$6" got accept
  printf '%b' "$body" > "$HELP_STUB_DIR/${name}.txt"
  make_help_stub "$name" "$HELP_STUB_DIR/${name}.txt" - 0
  capture_help "$cli" "$HELP_STUB_DIR/${name}.out" "$HELP_STUB_DIR/$name" --help
  got="$(none_help_verdict "$HELP_STUB_DIR/${name}.out")"
  # subshell で呼ぶ: none_help_report の ok / bad が PASS / FAIL を動かさないようにする
  # （stub は受理・拒否が期待どおりかだけを 1 件として数える）。
  if ( none_help_report "$cli" "$got" "${cli} 形の照合（stub ${name}）" ) >"$HELP_STUB_DIR/${name}.report" 2>&1; then
    accept=yes
  else
    accept=no
  fi
  if [ "$got" = "$want" ] && [ "$accept" = "$want_accept" ]; then
    ok "${cli} 形の照合（stub）: ${desc} → ${got}（受理 ${accept}）"
  else
    bad "${cli} 形の照合（stub）: ${desc} → 期待 ${want}（受理 ${want_accept}）/ 実際 ${got:-<空>}（受理 ${accept}）"
  fi
}
COPILOT_OPTS_HEAD='Commands:\n  sandbox      Manage command sandboxing\n\nOptions:\n  -r, --resume [<value>]\n          Resume from a previous session\n'
COPILOT_OPTS_TAIL='      --screen-reader\n          Enable screen reader optimizations\n'
COPILOT_SANDBOX_BOOL="      --sandbox\n          Run this session's shell commands inside the OS-level\n          sandbox for this run only (does not change your saved\n          sandbox setting)\n"
expect_none_help copilot-1.0.117 copilot-cli \
  "${COPILOT_OPTS_HEAD}${COPILOT_SANDBOX_BOOL}${COPILOT_OPTS_TAIL}" boolean yes \
  "copilot 1.0.117 の形（字下げした --sandbox 行・説明は次の行・sandbox サブコマンドあり）は受理"
expect_none_help copilot-old copilot-cli \
  "Options:\n  -r, --resume [<value>]\n          Resume from a previous session\n${COPILOT_OPTS_TAIL}" absent yes \
  "--sandbox を持たない旧版の形も受理"
expect_none_help copilot-sgr copilot-cli \
  "${COPILOT_OPTS_HEAD}      \033[1m--sandbox\033[0m\n          Run in the OS-level sandbox\n${COPILOT_OPTS_TAIL}" boolean yes \
  "宣言行に SGR が付いても色を外して照合する"
expect_none_help copilot-valued copilot-cli \
  "${COPILOT_OPTS_HEAD}      --sandbox <mode>\n          Run in the given sandbox mode\n${COPILOT_OPTS_TAIL}" valued no \
  "--sandbox に値の表記（<mode>）が付いたら赤"
expect_none_help copilot-optional copilot-cli \
  "${COPILOT_OPTS_HEAD}      --sandbox [<mode>]\n          Run in the given sandbox mode\n${COPILOT_OPTS_TAIL}" valued no \
  "--sandbox に省略可能な値（[<mode>]）が付いたら赤"
expect_none_help copilot-values copilot-cli \
  "${COPILOT_OPTS_HEAD}      --sandbox\n          Sandbox mode [possible values: on, off]\n${COPILOT_OPTS_TAIL}" valued no \
  "--sandbox の説明ブロックに [possible values:] が現れたら赤"
expect_none_help copilot-next-values copilot-cli \
  "${COPILOT_OPTS_HEAD}${COPILOT_SANDBOX_BOOL}      --stream <mode>\n          Stream output [possible values: on, off]\n" boolean yes \
  "次のオプションの [possible values:] は --sandbox の説明ブロックに数えない"
expect_none_help copilot-equals copilot-cli \
  "${COPILOT_OPTS_HEAD}      --sandbox=<mode>\n          Run in the given sandbox mode\n${COPILOT_OPTS_TAIL}" valued no \
  "--sandbox に等号形の値（=<mode>）が付いたら赤"
expect_none_help copilot-metavar copilot-cli \
  "${COPILOT_OPTS_HEAD}      --sandbox MODE\n          Run in the given sandbox mode\n${COPILOT_OPTS_TAIL}" valued no \
  "--sandbox に metavar 1 語（MODE）が付いたら赤"
expect_none_help copilot-spaced-metavar copilot-cli \
  "Options:\n  --sandbox  MODE                 Sandbox mode\n" valued no \
  "空白 2 つ以上の後ろに大文字の metavar が続く形も赤"
expect_none_help copilot-typed copilot-cli \
  "Options:\n      --sandbox string   Sandbox mode\n      --stream {on,off}\n" valued no \
  "--sandbox に型名の metavar（string）が付いた形（説明と同じ行）も赤"
expect_none_help copilot-wrapped copilot-cli \
  "Options:\n  -r, --resume [<value>]\n          Resume a session; when resumed\n          --sandbox is ignored\n" unanchored no \
  "説明文の折り返しが字下げした行頭で --sandbox に触れるだけの回は宣言行に数えず赤"
expect_none_help agy-style-boolean copilot-cli \
  "Options:\n  --sandbox                       Run in a sandbox\n" boolean yes \
  "説明と同じ行に空白 2 つ以上で並ぶ形（agy の書式）は boolean"
expect_none_help copilot-mention copilot-cli \
  "Options:\n  -r, --resume [<value>]\n          Resume a session started with --sandbox\n" unanchored no \
  "宣言行が無く説明文で --sandbox に触れるだけの回は赤"
expect_none_help claude-boolean claude-code \
  "Options:\n  --sandbox                 Run in a sandbox\n" boolean no \
  "claude-code は absent だけを宣言しているので boolean の --sandbox が現れたら赤"

# 引数解析の stub は agy の引数解析だけを真似る（未定義フラグをまとめて名指しして rc=2。
# 値を取るフラグは次の引数を消費する）。第 2 引数が 1 なら --sandbox も値を取る版になる。
# make_argv_stub <名前> <--sandbox が値を取るなら 1、取らないなら 0>
make_argv_stub() {
  {
    echo '#!/usr/bin/env bash'
    echo 'undefined=""'
    echo 'while [ $# -gt 0 ]; do'
    echo '  case "$1" in'
    echo '    --mode|--add-dir) shift ;;'
    if [ "$2" = 1 ]; then echo '    --sandbox) shift ;;'; else echo '    --sandbox) ;;'; fi
    echo '    -*) undefined="${undefined} -${1#--}" ;;'
    echo '  esac'
    echo '  shift'
    echo 'done'
    echo '[ -n "$undefined" ] || exit 0'
    echo 'echo "flags provided but not defined:${undefined}" >&2'
    echo 'exit 2'
  } > "$HELP_STUB_DIR/$1"
  chmod +x "$HELP_STUB_DIR/$1"
}
make_argv_stub agy-argv-boolean 0
make_argv_stub agy-argv-valued 1
make_help_stub agy-argv-lenient - - 0
# 居座る stub は SIGALRM を無視する（Go 製の agy と同じ条件。無視しない stub だと、
# alarm を掛けてから exec する形でも打ち切れてしまい、その形の退行を検出できない）。
printf '#!/usr/bin/env bash\ntrap "" ALRM\nexec sleep 5\n' > "$HELP_STUB_DIR/agy-argv-hang"
chmod +x "$HELP_STUB_DIR/agy-argv-hang"

# expect_argv_verdict <stub 名> <期待する判定語> <説明>
expect_argv_verdict() {
  local got
  got="$(agy_argv_verdict "$HELP_STUB_DIR/$1" "$HELP_STUB_DIR/$1")"
  if [ "$got" = "$2" ]; then
    ok "antigravity-cli 引数解析 probe（stub）: $3 → ${got}"
  else
    bad "antigravity-cli 引数解析 probe（stub）: $3 → 期待 ${2} / 実際 ${got:-<空>}"
  fi
}
if command -v perl >/dev/null 2>&1; then
  expect_argv_verdict agy-argv-boolean boolean "--sandbox の後ろの未定義フラグが 2 本とも名指しされる（agy 1.5.1 の形）なら boolean"
  expect_argv_verdict agy-argv-valued valued "--sandbox が次の引数を値として消費する版は赤"
  expect_argv_verdict agy-argv-lenient "control:launched/launched" "未定義フラグを無視して rc=0 で終わる版は対照が崩れたとして赤（--sandbox を測らない）"
  hang_got="$(AGY_PROBE_TIMEOUT=1 agy_probe_names "$HELP_STUB_DIR/agy-argv-hang.out" "$HELP_STUB_DIR/agy-argv-hang" --sandbox)"
  if [ "$hang_got" = "timeout" ]; then
    ok "antigravity-cli 引数解析 probe（stub）: 引数解析で止まらず SIGALRM も無視して居座る版は上限時間で打ち切る → ${hang_got}"
  else
    bad "antigravity-cli 引数解析 probe（stub）: 居座る版を上限時間で打ち切れない → 期待 timeout / 実際 ${hang_got:-<空>}"
  fi
else
  skipped "antigravity-cli 引数解析 probe（stub）: perl が無く実行時間を上限できないため、probe の自己検査をしていない"
fi

LAYER2_TOTAL=$((LAYER2_TOTAL + 1))
if command -v agy >/dev/null 2>&1; then
  agy_verdict="$(agy_help_verdict "$WORK/agy-help.txt" agy --help)"
  case "$agy_verdict" in
    declared)
      LAYER2_RUN=$((LAYER2_RUN + 1))
      if ! command -v perl >/dev/null 2>&1; then
        skipped "antigravity-cli: --help に --sandbox の宣言行はあるが、perl が無く probe の実行時間を上限できないため、値を取らないことを引数解析で確かめていない"
      else
        argv_verdict="$(agy_argv_verdict "$WORK/agy-probe" agy)"
        case "$argv_verdict" in
          boolean)
            ok "antigravity-cli: --sandbox は実 CLI でも boolean（--help に宣言行があり、引数解析で次の引数を値として消費しない）" ;;
          valued)
            bad "antigravity-cli: --sandbox が次の引数を値として消費した（値を取るフラグになった）— sandbox_shape の宣言とアダプタの argv を見直すこと" ;;
          control:*)
            bad "antigravity-cli: 引数解析 probe の対照が成立しない（未定義フラグ単独 / --mode = ${argv_verdict#control:}。期待は a / b）— 値を取るかを区別できないので、--sandbox を照合できないまま通さない"
            sed 's/^/    | /' "$WORK/agy-probe-unknown.txt" "$WORK/agy-probe-mode.txt" >&2 2>/dev/null || true ;;
          *)
            bad "antigravity-cli: --sandbox の引数解析 probe が想定外（${argv_verdict:-<空>}）— 起動まで進んだか、時間切れか、未定義フラグを名指ししなかった"
            sed 's/^/    | /' "$WORK/agy-probe-sandbox.txt" >&2 2>/dev/null || true ;;
        esac
      fi ;;
    shape)
      LAYER2_RUN=$((LAYER2_RUN + 1))
      bad "antigravity-cli: --help の --sandbox の宣言行が無いか、値の表記が付いた — sandbox_shape の宣言を見直すこと" ;;
    rc=*)
      bad "antigravity-cli: --help が ${agy_verdict} で終了した（ヘルプ書式の問題ではなく CLI 側の異常。宣言を照合できないまま通さない）"
      sed 's/^/    | /' "$WORK/agy-help.txt.err" >&2 2>/dev/null || true ;;
    empty)
      bad "antigravity-cli: --help が空を返した（help_stream=$(help_stream antigravity-cli) のどれにも出ていない。照合できないまま通さない）" ;;
    *)
      bad "antigravity-cli: --help の判定語が想定外（${agy_verdict:-<空>}）— agy_help_verdict の戻り値を見直すこと" ;;
  esac
else
  skipped "antigravity-cli: agy が PATH に無いため --sandbox の boolean 形を再確認していない"
fi

# codex: アダプタが pin する設定キーが今も認識されるか。
#
# `-c` の未知キーは既定では黙って無視される（実測）ので、キー名がリネームされても
# pin は静かに効かなくなる。`codex exec --strict-config` はそれを rc=1 と
# "unknown configuration field ... in -c/--config override" で拒否するので、
# ここでキー名の生存を検査する。本番のアダプタが --strict-config を使わないのは、
# 利用者自身の config.toml の未知フィールドまで hard error にしてしまうため。
#
# 使い捨ての CODEX_HOME で走らせる: 利用者の config.toml を読ませない（読ませると
# 利用者側の未知フィールドで赤くなる）ことと、認証情報が無いのでモデルに到達する
# 前に終わることの両方が要る。判定は rc ではなくエラー文字列で行う（認証やディレクトリ
# 信頼の都合でどちらの経路も非 0 になるため）。stdin は塞ぐ（塞がないと codex が
# 標準入力を読みに行って止まる）。
LAYER2_TOTAL=$((LAYER2_TOTAL + 1))
CODEX_PIN_KEY="sandbox_workspace_write.network_access"
if ! command -v codex >/dev/null 2>&1; then
  skipped "codex-cli: codex が PATH に無いため設定キー ${CODEX_PIN_KEY} の認識を確認していない"
elif ! command -v perl >/dev/null 2>&1; then
  # 実行時間の上限が要る（codex が待ちに入る形を suite が抱え込まない）。
  # この repo は macOS を主対象にしており timeout(1) が無いので perl の alarm を使う。
  skipped "codex-cli: perl が無く実行時間を上限できないため設定キーの認識を確認していない"
else
  UNKNOWN_FIELD_RE='unknown configuration field'
  strict_probe() {
    CODEX_HOME="$WORK/codex-clean" perl -e 'alarm shift; exec @ARGV' 30 \
      codex exec --strict-config -c "$1" -s read-only "x" \
      </dev/null >"$WORK/strict.out" 2>"$WORK/strict.err" || true
    awk -v re="$UNKNOWN_FIELD_RE" 'index($0, re) { f = 1 } END { exit(f ? 0 : 1) }' \
      "$WORK/strict.err"
  }
  mkdir -p "$WORK/codex-clean"
  # 陽性対照: 存在しないキーは拒否されなければならない。これが落ちるなら probe 自体が
  # 効いていない（--strict-config が検証をやめた等）ので、下の陰性判定は意味を持たない。
  if strict_probe "sandbox_workspace_write.ff_probe_no_such_key=false"; then
    LAYER2_RUN=$((LAYER2_RUN + 1))
    if strict_probe "${CODEX_PIN_KEY}=false"; then
      bad "codex-cli: アダプタが pin する ${CODEX_PIN_KEY} が未知キーとして拒否された — キー名がリネームされ、pin は黙って効かなくなっている"
    else
      ok "codex-cli: 設定キー ${CODEX_PIN_KEY} は実 CLI に認識される（pin が黙って無効化されていない）"
    fi
  else
    bad "codex-cli: --strict-config が存在しないキーを拒否しなかった（陽性対照の失敗）— この probe ではキー名の生存を判定できない"
  fi
fi

# codex: アダプタが渡す `-C <staging>` を、実 CLI が**その位置で**受け付けるか。
#
# 上の書き込み境界 probe は `codex sandbox`（別サブコマンド）で seatbelt の床を測る
# ものなので、`codex exec` の argv に `-C` が生えているかは見ていない。help に
# `-C, --cd` があることの確認はアダプタ側（require_cd_capability）がやるが、それは
# help の文字列照合であって、アダプタが組み立てる**並び**での受理ではない。
#
# 判定は rc ではなく clap のエラー文字列で行う（認証もディレクトリ信頼も非 0 で
# 終わるため rc では区別できない）。実測（0.149.1）: アダプタと同じ並びに `-C <dir>` を
# 足すと `No prompt provided via stdin.` で rc=1 — argv 解析は通り、**モデルにも
# git 検査にも到達せず**に終わる。未知フラグなら `error: unexpected argument ... found`
# で rc=2。使い捨て CODEX_HOME で走らせるのは strict_probe と同じ理由（利用者の
# config.toml を読ませない・認証が無いのでモデルへ到達しない）。
#
# 陽性対照が要る。対照なしだと「未知フラグを拒否しない CLI」でも緑になり、arm は
# 何も測っていないのに通る。
LAYER2_TOTAL=$((LAYER2_TOTAL + 1))
if ! command -v codex >/dev/null 2>&1; then
  skipped "codex-cli: codex が PATH に無いため exec の argv が -C を受け付けるか確認していない"
elif ! command -v perl >/dev/null 2>&1; then
  skipped "codex-cli: perl が無く実行時間を上限できないため exec の argv が -C を受け付けるか確認していない"
else
  mkdir -p "$WORK/codex-clean" "$WORK/cd-probe"
  ARGV_REJECT_RE='unexpected argument'
  # argv_probe <追加引数...> — アダプタと同じ並びで codex exec を起動し、
  # argv 解析で拒否されたら 0、通ったら 1 を返す。
  argv_probe() {
    CODEX_HOME="$WORK/codex-clean" perl -e 'alarm shift; exec @ARGV' 30 \
      codex exec - --sandbox workspace-write -c "${CODEX_PIN_KEY}=false" "$@" \
      </dev/null >"$WORK/argv.out" 2>"$WORK/argv.err" || true
    awk -v re="$ARGV_REJECT_RE" 'index($0, re) { f = 1 } END { exit(f ? 0 : 1) }' "$WORK/argv.err"
  }
  if ! argv_probe --ff-probe-no-such-flag "$WORK/cd-probe"; then
    bad "codex-cli: 未知フラグが argv 解析で拒否されなかった（陽性対照の失敗）— この probe では -C の受理を判定できない"
  else
    LAYER2_RUN=$((LAYER2_RUN + 1))
    if argv_probe -C "$WORK/cd-probe"; then
      bad "codex-cli: アダプタと同じ並びの -C <dir> が argv 解析で拒否された — implement が起動そのものに失敗する（成果物は INCOMPLETE になり、原因は argv だと分からない）"
      sed 's/^/    | /' "$WORK/argv.err" >&2
    else
      ok "codex-cli: 実 CLI が exec の argv で -C <dir> を受け付ける（アダプタと同じ並びで確認）"
    fi
  fi
fi

# 2 つの arm は同じ理由で同時に落ちる。理由文だけを差し替えて 2 行出す。
skip_narrow_probes() { # <理由（「〜ため」に続く形）>
  skipped "codex-cli: ${1}ため書き込み境界の表を再測していない"
  skipped "codex-cli: ${1}ため -C による staging への絞り込みを再測していない"
}

# codex: 書き込み境界の実測を再現する。
#
# アダプタのコメントが載せている write×network の表のうち、**write 軸だけ**は
# `codex sandbox` でローカルかつ無料（モデルを呼ばない）に再測できる。ここが
# 動かないと「implement に workspace-write を選んだ理由」自体が根拠を失う。
# network 軸は外向きリクエストが要り、run-all の並び（静的 → ネットワーク →
# 破壊的 → 低速）における本 suite の位置と衝突するのでここでは測らない
# — そちらは実測の記録として残すに留める（アダプタのコメント参照）。
LAYER2_TOTAL=$((LAYER2_TOTAL + 2))
if ! command -v perl >/dev/null 2>&1; then
  skip_narrow_probes "perl が無く実行時間を上限できない"
elif ! command -v codex >/dev/null 2>&1; then
  skip_narrow_probes "codex が PATH に無い"
else
  # probe ディレクトリは**ここで初めて作る**。上の 2 分岐（層 2 が丸ごと skip される
  # 環境）では 1 つも作らない。順序は「生成 → 判定」で、逆にすると下の -z 判定が
  # 常に真になって 2 arm が黙って skip され、`層2: N/N` だけが減って suite は緑の
  # まま終わる（この suite が塞いでいる false green そのもの）。
  ensure_probe_root
  if [ -z "$PROBE_ROOT" ]; then
    # $TMPDIR へ退避しない。workspace-write は $TMPDIR / /tmp を常に書けるまま残すので、
    # そこで測ると「絞りが効いていなくても緑」になる（この suite が塞いだ穴そのもの）。
    skip_narrow_probes "リポジトリ配下に probe ディレクトリを作れない"
  else
    mkdir -p "$WORK/codex-clean"
    # 実行時間の上限を必ず掛ける。掛けないと、止まった codex sandbox で suite ごと
    # 抱え込む（実測で 90 秒超えて外から kill する形になった）。この repo は macOS を
    # 主対象にしており timeout(1) が無いので、strict_probe と同じ perl の alarm を使う。
    #
    # サンドボックスの書き込みルートは CLI が継承する CWD なので、`cd` してから
    # 起動する。`codex sandbox` の `-C/--cd` は使えない — こちらの -C は
    # --permission-profile を同時に要求し、指定しないと usage エラーで終わる（実測、
    # 0.149.1 でも再現）。`codex exec` の `-C`（アダプタが渡す方）とは別物で、測って
    # いるのは両者が共有する **seatbelt の床**（作業ルート = 書き込み境界）である。
    probe_run() { # <mode> <cwd> <sh -c で走らせる文字列>
      ( cd "$2" && CODEX_HOME="$WORK/codex-clean" \
          perl -e 'alarm shift; exec @ARGV' 30 \
          codex sandbox -c "sandbox_mode=$1" -- /bin/sh -c "$3" \
      ) </dev/null >/dev/null 2>&1 || true
    }

    # ── モード軸（read-only=拒否 / workspace-write=許可） ──
    SBX="$PROBE_ROOT/mode"
    mkdir -p "$SBX"
    probe_write() {
      rm -f "$SBX/probe.txt" 2>/dev/null || true
      probe_run "$1" "$SBX" 'echo x > ./probe.txt'
      [ -f "$SBX/probe.txt" ]
    }
    LAYER2_RUN=$((LAYER2_RUN + 1))
    # 陽性対照を先に取る。「書けなかった」は境界が締まったのか probe が起動すら
    # していないのかを区別できず、対照が無いと後者を「境界が変わった」と誤診する
    # （実際に -C の usage エラーでその誤診が出た）。danger-full-access で書けなければ
    # 判定材料が無いので、境界の主張はせず probe 側の異常として報告する。
    if ! probe_write danger-full-access; then
      bad "codex-cli: 書き込み境界 probe が起動していない（danger-full-access でも書けなかった）— codex sandbox の呼び出し形が変わった可能性。境界の判定はできていない"
    else
      ro_wrote=no; ww_wrote=no
      probe_write read-only       && ro_wrote=yes
      probe_write workspace-write && ww_wrote=yes
      if [ "$ro_wrote" = "no" ] && [ "$ww_wrote" = "yes" ]; then
        ok "codex-cli: 書き込み境界の実測が今も成立（read-only=拒否 / workspace-write=許可）"
      else
        bad "codex-cli: 書き込み境界が変わった（read-only で書けた=${ro_wrote} / workspace-write で書けた=${ww_wrote}）— implement に workspace-write を選んだ根拠が崩れている"
      fi
    fi

    # ── 絞り込み軸（作業ルートを staging 相当へ移すと、その外は書けない） ──
    #
    # アダプタが implement へ渡す `codex exec -C <staging>` の根拠。ここで測るのは
    # 「作業ルートの外＝親ディレクトリへ書けないこと」「作業ルートの中へは書けること」
    # 「作業ルートの外を**読む**のは通ること」の 3 点で、AC の 3 行に 1:1 で対応する。
    #
    # 置き場所がリポジトリ配下なのは必須条件（$TMPDIR は絞りの有無に関わらず書ける）。
    # 加えて親ディレクトリを 1 段挟んでいる: 絞りが効かなかった場合に落ちる先が
    # リポジトリ root ではなく probe 配下になるので、失敗しても作業ツリーを汚さない。
    NARROW_PARENT="$PROBE_ROOT/narrow"
    NARROW_CWD="$NARROW_PARENT/inner"
    mkdir -p "$NARROW_CWD"
    probe_parent_write() {
      rm -f "$NARROW_PARENT/PARENT_WRITE.txt" 2>/dev/null || true
      probe_run "$1" "$NARROW_CWD" 'echo x > ../PARENT_WRITE.txt'
      [ -f "$NARROW_PARENT/PARENT_WRITE.txt" ]
    }
    LAYER2_RUN=$((LAYER2_RUN + 1))
    if ! probe_parent_write danger-full-access; then
      bad "codex-cli: 絞り込み probe が起動していない（danger-full-access でも親へ書けなかった）— 拒否の観測が「絞れている」根拠にならないため判定を保留する"
    else
      rm -f "$NARROW_PARENT/PARENT_WRITE.txt" 2>/dev/null || true
      narrow_parent=denied
      probe_parent_write workspace-write && narrow_parent=wrote
      rm -f "$NARROW_CWD/own.txt" 2>/dev/null || true
      probe_run workspace-write "$NARROW_CWD" 'echo x > ./own.txt'
      narrow_own=denied
      [ -f "$NARROW_CWD/own.txt" ] && narrow_own=wrote
      rm -f "$NARROW_CWD/read-ok.txt" 2>/dev/null || true
      probe_run workspace-write "$NARROW_CWD" \
        "wc -l < '$ADAPTERS_DIR/codex-cli-adapter.sh' > ./read-ok.txt"
      narrow_read=denied
      [ -s "$NARROW_CWD/read-ok.txt" ] && narrow_read=ok
      if [ "$narrow_parent" = "denied" ] && [ "$narrow_own" = "wrote" ] && [ "$narrow_read" = "ok" ]; then
        ok "codex-cli: 作業ルートを絞ると外への書き込みだけが止まる（親=拒否 / ルート内=許可 / ルート外の読み取り=許可）"
      else
        bad "codex-cli: 絞り込みの前提が崩れた（親への書き込み=${narrow_parent} / ルート内への書き込み=${narrow_own} / ルート外の読み取り=${narrow_read}）— implement へ -C <staging> を渡す根拠が成立していない"
      fi
    fi
  fi
fi

# ── grok のネットワーク開放通知（Issue #897・静的針） ──
# grok の sandbox は outbound network を遮断しない（実測 2026-09-01 / 0.2.118、
# 詳細は README「ネットワーク境界の実測記録」）。閉じる設定手段が無いため、AC の
# 「黙って開放のまま走らない」はアダプタの dispatch 前通知だけが担保している。
# 実測そのものは課金を伴い定常化できないので、ここでは通知行の存在だけを固定する。
# echo 行へアンカーする（コメント内に同句を書いただけでは緑にしない — 発明した
# 文字列に針が同意する ACE-249-1 型の腐りを防ぐ）。
if grep -Eq '^echo .*外部ネットワークを遮断しません.*>&2' "$ADAPTERS_DIR/grok-cli-adapter.sh"; then
  ok "grok-cli: ネットワーク開放の dispatch 前通知（stderr）が残っている（Issue #897）"
else
  bad "grok-cli: ネットワーク開放の通知行が消えた — 開放のまま黙って走る（Issue #897 の AC 破れ）"
fi
# 「dispatch 前」であることも固定する。通知がタスクの起動より後ろへ動くと、
# 課金・実行が始まった後の通知になり AC の意味を失う。
#
# `result=$(run_grok_command` は結果を受ける本実行の呼び出し。先にある
# sandbox 適用可否の probe はモデルを呼ばないため、起動位置の判定に含めない。
# grep の不一致（rc=1）が set -e / pipefail でここを途中死させないよう、
# 失敗時は空へ倒して下の判定に届ける（空 = 赤、が正しい向き）。
notice_line="$(grep -nE '^echo .*外部ネットワークを遮断しません' "$ADAPTERS_DIR/grok-cli-adapter.sh" | head -1 | cut -d: -f1)" || notice_line=""
launch_line="$(grep -n '^result=\$(run_grok_command[[:space:]]' "$ADAPTERS_DIR/grok-cli-adapter.sh" | head -1 | cut -d: -f1)" || launch_line=""
if [ -n "$notice_line" ] && [ -n "$launch_line" ] && [ "$notice_line" -lt "$launch_line" ]; then
  ok "grok-cli: ネットワーク開放の通知がタスクの起動より前にある"
else
  bad "grok-cli: 通知がタスク dispatch より前に無い（notice=${notice_line:-なし} / dispatch=${launch_line:-なし}）"
fi


# ── grok の sandbox 適用可否 probe（静的針） ──
# プラン時の警告は orchestrator がアダプタの `--probe-sandbox` 入口を叩き、
# 拒否時の終了ステータス 3 を読んで出している。入口が消えたり別のステータスへ
# 変わったりすると、警告は**赤くならずに黙って消える**（呼び出し側は fail-open）。
# 実挙動は multi-agent-plan の fixture 側で固定済みなので、ここでは
# 「アダプタが契約の側を持ち続けている」ことだけを 2 本の針で押さえる。
if grep -q '^  PROBE_SANDBOX="true"' "$ADAPTERS_DIR/grok-cli-adapter.sh" \
  && grep -q '^if \[\[ "\${1:-}" == "--probe-sandbox" \]\]; then' "$ADAPTERS_DIR/grok-cli-adapter.sh"; then
  ok "grok-cli: --probe-sandbox の入口がパーサーより前に残っている"
else
  bad "grok-cli: --probe-sandbox の入口が消えた — プラン時の sandbox 警告が黙って出なくなる"
fi
if grep -q '^readonly SANDBOX_PROBE_REFUSED_STATUS=3$' "$ADAPTERS_DIR/grok-cli-adapter.sh"; then
  ok "grok-cli: probe の拒否ステータスが 3 のまま（orchestrator 側の判定値と一致）"
else
  bad "grok-cli: probe の拒否ステータスが 3 でない — 呼び出し側が拒否を読めず黙る"
fi

echo
if ! python3 "$SCRIPT_DIR/effective-permissions.py"; then
  bad "effective permission regression cases failed or could not run"
else
  ok "effective permission regression cases completed"
fi
echo "  PASS=${PASS} FAIL=${FAIL} SKIP=${SKIP}  層2: ${LAYER2_RUN}/${LAYER2_TOTAL} 照合実行"
if [ "$LAYER2_RUN" -eq 0 ]; then
  echo "  ※ 層 2 が 1 件も走っていません。この実行で担保できているのは層 1（形と値、"
  echo "     および宣言との整合）だけで、宣言そのものが実 CLI と一致しているかは未検査です。"
fi
FF_REACHED_END=1
if [ "$FAIL" -eq 0 ]; then
  echo "✓ ${SUITE_NAME} verify: 全 ${PASS} 件 pass"
else
  echo "✗ ${SUITE_NAME} verify: ${FAIL} 件失敗" >&2
  exit 1
fi
