#!/usr/bin/env bash
#
# record-gate-head.sh — ゲートが「どのコミットを実測したか」を記録する
#
# 使い方:
# --- usage:start ---
#   record-gate-head.sh --gate <ラベル> [--status pass|fail|partial|unverified] [--mode <文字列>]
#                       [--suites <空白区切りの suite 名>] [--stale-only <空白区切りの suite 名>]
#                       [--covers-diff <SHA40>] [--unverified-steps <空白区切りのステップ名>]
#                       [--suite-results <空白区切りの 名前:状態>] [--run-prefix <前置>]
#                       [--rerun-suites <空白区切りの suite 名>] [--result <文字列>]
#                       [--expect-head <SHA40>] [--record <パス>]
#   record-gate-head.sh --print-path
#   record-gate-head.sh --print-dirty
#
#   --status       pass    … ゲートが定める検査一式が丸ごと通った
#                  partial … 名指しした一部だけを実行して通った。照合側は**一致しても
#                            「判定不能」として報告する**（全件緑へ昇格しない）。
#                            同じ `COMMIT` に `pass` の記録が既にあれば**上書きしない**
#                            （上位互換の証拠を潰さない。詳細は下の「記録先」）
#                  fail    … 通らなかった。前回の緑を無効化する
#                  unverified … 環境起因で未確認のまま終わった。照合側は一致しても
#                            判定不能のままステップ名を名指しし、全件緑へ昇格しない。
#                            同じ `COMMIT` の `pass` は**上書きする**（未確認を緑のまま
#                            残すと、環境が直らない記録が一致の exit 0 に化ける）
#   --suites       partial のときに「**通った** suite」を空白区切りで残す。消費側は
#                  この値を「検証済み」として提示するので、実行はしたが skip / 赤だった
#                  suite を混ぜてはならない（未検証のものが検証済みとして載る）。
#                  `SUITES=` の行は値が無くても常に書く。
#   --stale-only   fail のときだけ受ける。赤の原因が**すべて**鮮度分類（base の先行）の
#                  suite だけで説明できる回に、その suite 名を空白区切りで残す
#                  （`STALE_ONLY_FAILED=`。行は値が無くても常に書く）。照合側は「取り込んで
#                  その suite だけを回し直す」を案内する材料にし、**一致の根拠にはしない**
#                  — 鮮度の分類は suite 粒度の「含む」判定で、同じ suite に変更起因の赤が
#                  混じりうる。判定は回し直した実測に委ねる（Issue `#1893`）
#                  値に混じった CR/LF は空白へ畳んでから書く — 記録は 1 行 1 キーで、
#                  消費側は `head -n 1` で読む。改行を通すと 2 行目以降が別のキーとして
#                  読まれる（あるいは黙って捨てられる）。
#   --covers-diff  partial のときだけ受ける。導入先が「この部分実行は差分を覆っている」
#                  と判断した PR の base（40 桁の SHA）を印として残す（`COVERS_DIFF=`。
#                  行は値が無くても常に書く）。本スクリプトはパスを解釈しない。印が現在の
#                  PR の base と一致するかは照合側が見る。印が無い記録は従来の部分実行のまま。
#   --suite-results / --run-prefix
#                  fail のときだけ受ける。赤の検査だけの回し直し（tests/run-all.sh の
#                  FF_RUN_ALL_RERUN_RED=1。Issue `#3394`）が引き継ぐ、検査ごとの結果と実行モードの
#                  前置（`SUITE_RESULTS=` / `RUN_PREFIX=`。値があるときだけ行を書く）。中身の意味は
#                  ランナーが決め、本スクリプトは解釈しない。`SUITE_RESULTS` の無い赤は回し直せない
#   --rerun-suites partial のときだけ受ける。1 回だけ回し直して合格した suite 名（`RERUN_SUITES=`。
#                  値があるときだけ行を書く）。全部の検査の合格がそろったことの印を兼ねる
#   --unverified-steps
#                  unverified のとき必須。環境起因で未確認のステップ名を空白区切りで残す
#                  （`UNVERIFIED_STEPS=`。行は値が無くても常に書く）。名前にコロンを含んでよい
#                  （`test:review-cli-config`）。CR/LF は `--suites` と同じく空白へ畳む。
#                  畳んだあとに名前が残らなければ記録しない。
#   --result       domain の --local-gate に使う全件ゲートは、検査名の一覧ではなく
#                  "passed=N failed=0 skipped=0 not-run=0 excluded=0" の順で実測件数を渡す。
#                  N は先頭に 0 を付けない正の整数。失敗・省略などがあれば実数を記録し、
#                  その記録は反映確認に使わない。記録器自体は書式を検査しない。
#   --expect-head  ゲート開始時の HEAD。現在の HEAD と違えば**記録しない**。
#                  長時間のゲートは実行中に HEAD が動きうる（別セッションの commit、
#                  自分の commit）。終了時の HEAD をそのまま書くと、suite が一度も
#                  読んでいないツリーが「実測済み」として記録され、照合はリモート先端と
#                  一致して静かに緑になる — この検査が塞ごうとしている false green と
#                  同じ形が、記録側から入り込む。呼び出し側は開始時の HEAD を控えて渡す。
#                  **`fail` 以外のすべての status に掛ける**。`partial` を素通しにすると、
#                  「一度も読んでいないツリーに部分緑が付く」という同じ false green の
#                  入口が、部分記録の側へそっくり移るだけになる。
#   --print-dirty  記録せず、作業ツリーの汚れを下の「作業ツリーが汚れている場合」と同じ述語で
#                  判定して stdout へ出す。ゲートの起動前・終了時に同じ述語で判定したい呼び出し側
#                  （tests/run-all.sh の起動ガード、verify-gate の開始判定）が使う。出力:
#                    DIRTY=yes|no
#                    IGNORE_UNTRACKED_PATTERNS=<FF_GATE_RECORD_IGNORE_UNTRACKED の値>
#                    IGNORED_UNTRACKED_COUNT=<除外した未追跡ファイルの件数>
#                    DIRTY_ENTRY=<汚れとして残った git status --porcelain の行>（1 件ごと）
#                    IGNORED_UNTRACKED_ENTRY=<除外した未追跡ファイルのパス>（1 件ごと）
#                  終了コードは 0 = 判定できた / 2 = 判定できない（git の失敗・除外指定の誤り）。
#
# 環境変数:
#   FF_GATE_RECORD_IGNORE_UNTRACKED
#                  汚れの判定から外す**未追跡ファイル**のパターン。':' 区切りで、各要素は
#                  リポジトリルート基準の glob（FF_MERGE_CLEANUP_IGNORE_PATHS /
#                  FF_MULTI_AGENT_IGNORE_PATHS と同じ書式）。本人が意図して置いている未追跡ファイル
#                  （プレビュー設定・デザイン素材など）だけで記録が DIRTY=yes になり、全件ゲートを
#                  回し直すことになるのを避けるための指定（Issue `#3211`）。
#                  **追跡ファイルの変更は除外しない**。パターンに一致するパスでも、追跡ファイルの
#                  変更・stage 済みの新規ファイルは従来どおり汚れとして数える。除外できるのは
#                  「コミットされた木の外にある」ことが確かな未追跡ファイルだけである。
#                  merge-cleanup の変数を共有しないのは、あちらが追跡ファイルの変更まで無視する
#                  意味で使われており、cleanup のために入れた設定が黙ってゲートの証拠を緩めるため。
#                  除外したパターンと、実際に除外した未追跡ファイルは記録に残す
#                  （IGNORE_UNTRACKED_PATTERNS / IGNORED_UNTRACKED_COUNT / IGNORED_UNTRACKED）。
#                  件数は全件を数え、パスの一覧は先頭 50 件で打ち切る（件数と一覧の件数が
#                  食い違えば打ち切りがある）。
#                  照合器が古い版のときは、記録は一致として通るが除外したパスは報告に出ない
#                  （新しいキーを読み飛ばすため。判定は DIRTY=no / yes のままなので昇格は起きない）。
#                  不正なパターンは記録せずに exit 2。空・前後の空白・'.' / '/' 単体・先頭の '/' は
#                  何にも一致しないか全パスに一致して、設定と実挙動が食い違う。文字クラス [...] は
#                  クラス内の ':' が区切りと衝突しうるので一律に拒否する。'**' と '**/*' は
#                  全未追跡ファイルに一致するので、記録はするが stderr へ警告する。
#                  除外の判定に使う git 呼び出しは、利用者の環境の pathspec 解釈の切り替え
#                  （GIT_LITERAL_PATHSPECS など）を外して実行する（git_status_or_fail を参照）。
#
# 何のための記録か:
#   ローカルで回した検証スイートの結果は、**その時点の特定コミットに対する実測**である。
#   マージ直前にリモート先端がその実測対象と一致していなければ、squash merge は
#   未実測のコミットまで畳み込む。照合する側（check-merge-freshness.sh）が
#   「何を実測したのか」を知るための片割れが本スクリプトで、ゲート側から呼ぶ。
#
#   自己申告（エージェントが「commit X で測った」と述べる）と違い、記録は
#   **ゲートが通った瞬間に機械が書く**。呼び出し側は「通ったときにだけ呼ぶ」ことだけを
#   守ればよい。
#
# 記録先:
#   --record > FF_GATE_RECORD_FILE > `git rev-parse --absolute-git-dir`/ff-dev-toolkit/gate-record
#   git dir 配下に置くのでコミット対象にならず、worktree ごとに独立する
#   （`--absolute-git-dir` は worktree では .git/worktrees/<名> を返す。worktree ごとに
#   HEAD が違う以上、記録も共有してはいけない）。
#
#   記録は 1 スロットで、後の実行が前の実行を上書きする。履歴を持たないのは、
#   **上書きが安全側にしか倒れない**ため — 古い記録が新しい記録に置き換わっても
#   生じるのは「不一致」か「判定不能」であって、偽の一致は作れない。
#
#   ただし**上書きしないこと**は安全側ではない。同じコミットでゲートが赤くなった回に
#   何も書かないと、前回の緑の記録がそのまま残り、照合は無出力の exit 0 を返す
#   （「一度通ったコミット」が「いま通るコミット」に化ける）。赤い回は
#   `--status fail` で記録を**無効化**すること。
#
#   **例外は、同じ `COMMIT` の全部の合格を `partial` で潰さないことだけ。** 対象は `pass` と、赤の
#   回し直しで全部の合格がそろった `partial`（`RERUN_SUITES` があり `MODE` が fast / full）。
#   `pass@X` は「そのツリーで既定一覧が丸ごと通った」という、`partial@X` の上位互換の
#   証拠である。同じ X に対して名指し実行を 1 本足しただけで照合が exit 0 → exit 2 へ
#   変わるのは、安全側への寄与がゼロの情報の純減で、REASON は「同じツリーで全件が
#   通っている」事実を過少申告する。しかも毎回黄色いゲートは読まれなくなる（Issue #163
#   の劣化経路そのもの）。全件ゲートの後にレビュー対応で名指し suite を 1 本回す、は
#   ごく普通の並びなので、放置すると常時発生する。
#
#   **この例外を `fail` と `unverified` へ広げないこと。** 赤が前回の緑を無効化する規定は
#   上のとおり load-bearing で、`fail` まで「上書きしない」に含めると「一度通ったコミット」が
#   「いま通るコミット」に化ける経路がそのまま戻る。`unverified` も同じ向きで上書きする
#   （未確認を緑のまま残さない）。判定材料は**取り込む status が `partial` であること**
#   だけで、既存側は「v1 として解釈できる `pass`（か上の印の付いた `partial`）で `COMMIT` が
#   同じ」を全部満たすときに限って残す（解釈できない記録は残さず上書きする — 読めない記録を
#   温存する理由が無い）。変更ベースの回し直しは残さない — 新しい base で回した `COVERS_DIFF` を
#   書けなくなるため。
#
#   照合側が**無出力の exit 0 で通すのは、`STATUS=pass` と、上の印の付いた `partial` だけ**
#   である。それ以外の `partial` と `unverified` は一致していても「判定不能」として報告され、
#   `fail` と未知の値も同じく通らない。印を知らない旧照合器は `partial` として判定不能にする。
#   `RECORD_VERSION` は 1 のままにする。`unverified` は旧照合器の
#   STATUS allowlist の `*)` に落ちて判定不能になり、新しいキーは旧照合器が読み飛ばす。
#   版を上げると、新しい記録器の記録を旧照合器が丸ごと解釈不能にするだけで、
#   昇格不能性は STATUS の未知値で既に足りている。
#
#   部分実行の判別子を STATUS に置いたのは、**古い照合側でも構造的に昇格できない**
#   ようにするため。記録先は checkout の git dir 配下だが、照合器はインストール済み
#   プラグイン側でありうる（記録器 = 新 / 照合器 = 旧 の組み合わせが常態）。
#   `STATUS=pass` のまま別のキー（`MODE=explicit` のような）で部分性を表すと、その
#   キーを知らない旧照合器は未知行として読み飛ばし、部分実行の記録を全件緑として
#   通してしまう。`partial` は旧照合器の STATUS allowlist の `*)` に落ちるので、
#   知らない版に食わせても「解釈できない」= 判定不能にしかならない。
#
# 作業ツリーが汚れている場合:
#   記録は書くが `DIRTY=yes` を立てる。汚れた木で測った結果は**どのコミットに対する
#   実測でもない**ので、照合側はこれを一致と扱わない（判定不能として報告する）。
#   記録を書かない選択もあり得るが、それだと「一度も測っていない」と区別が付かない。
#   FF_GATE_RECORD_IGNORE_UNTRACKED に一致する未追跡ファイルだけが残っている木は
#   DIRTY=no として記録し、除外したパスを記録に残す（上の「環境変数」）。
#
# 終了コード:
#   0 = 記録した（--print-path / --print-dirty では、出力できた / 判定できた）
#   2 = 記録できない（git work tree の外・HEAD 未解決・書き込み不可・使い方の誤り・
#       FF_GATE_RECORD_IGNORE_UNTRACKED の不正なパターン）
#
#   **呼び出し側は本スクリプトの失敗で自分の終了コードを変えないこと。** 記録の失敗は
#   検証結果の失敗ではない。記録が無ければ照合側が「判定不能」として報告する。
#
# 出力:
#   記録の成功時は無出力（ゲートの出力へノイズを足さない）。例外は '**' / '**/*' の除外指定への
#   stderr の警告だけ。--print-path / --print-dirty は stdout へ結果を出す
#   失敗時は stderr へ理由を出す（git の出力を引用する場合は複数行になりうる）
#
# 実装上の制約:
#   - macOS 標準の bash 3.2 で動くこと（連想配列・`${var,,}` を使わない）
#   - date の書式は `date -u +%Y-%m-%dT%H:%M:%SZ`（GNU/BSD 双方で同じ結果）

set -euo pipefail

# --help はヘッダの usage マーカー範囲を出す（自分自身のパス）。
SELF="${BASH_SOURCE[0]}"

GATE=""
STATUS="pass"
MODE=""
SUITES=""
STALE_ONLY=""
COVERS_DIFF=""
UNVERIFIED_STEPS=""
SUITE_RESULTS=""
RUN_PREFIX=""
RERUN_SUITES=""
RESULT=""
EXPECT_HEAD=""
RECORD_PATH=""
PRINT_PATH=0
PRINT_DIRTY=0

RECORD_VERSION=1

# 記録へ書く除外済み未追跡ファイルの上限。件数（IGNORED_UNTRACKED_COUNT）は全件を数え、
# 一覧（IGNORED_UNTRACKED）だけを打ち切る。数千件のディレクトリを除外した回に、1 行 1 キーの
# 記録が数百 KB の 1 行になるのを避ける。
IGNORED_LIST_LIMIT=50

fail() {
  echo "record-gate-head: $*" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --gate)   [[ $# -ge 2 ]] || fail "--gate に値がありません"; GATE="$2"; shift 2 ;;
    --mode)   [[ $# -ge 2 ]] || fail "--mode に値がありません"; MODE="$2"; shift 2 ;;
    --status)
      [[ $# -ge 2 ]] || fail "--status に値がありません"
      case "$2" in
        pass|fail|partial|unverified) STATUS="$2" ;;
        *) fail "--status は pass / fail / partial / unverified のいずれかです（受領: $2）" ;;
      esac
      shift 2
      ;;
    --suites)
      [[ $# -ge 2 ]] || fail "--suites に値がありません"
      # CR/LF を空白へ畳む。記録は 1 行 1 キーで消費側は head -n 1 で読むため、
      # 改行を通すと 2 行目以降が別のキーとして読まれる（あるいは黙って捨てられる）。
      # 削除ではなく空白への置換にするのは、suite 名どうしが連結して別名に化けるのを
      # 避けるため（`a\nb` を `ab` にしない）。
      SUITES="$(printf '%s' "$2" | tr '\r\n' '  ')"
      shift 2
      ;;
    --stale-only)
      [[ $# -ge 2 ]] || fail "--stale-only に値がありません"
      # --suites と同じ理由で CR/LF を空白へ畳む（記録は 1 行 1 キー）
      STALE_ONLY="$(printf '%s' "$2" | tr '\r\n' '  ')"
      shift 2
      ;;
    --covers-diff)
      [[ $# -ge 2 ]] || fail "--covers-diff に値がありません"
      COVERS_DIFF="$2"
      shift 2
      ;;
    --unverified-steps)
      [[ $# -ge 2 ]] || fail "--unverified-steps に値がありません"
      # --suites と同じ理由で CR/LF を空白へ畳む（記録は 1 行 1 キー）。
      # コロンはステップ名の一部なので残す（test:review-cli-config）。
      UNVERIFIED_STEPS="$(printf '%s' "$2" | tr '\r\n' '  ')"
      shift 2
      ;;
    # 3 つとも --suites と同じ理由で CR/LF を空白へ畳む（記録は 1 行 1 キー）
    --suite-results)
      [[ $# -ge 2 ]] || fail "--suite-results に値がありません"
      SUITE_RESULTS="$(printf '%s' "$2" | tr '\r\n' '  ')"
      shift 2
      ;;
    --run-prefix)
      [[ $# -ge 2 ]] || fail "--run-prefix に値がありません"
      RUN_PREFIX="$(printf '%s' "$2" | tr '\r\n' '  ')"
      shift 2
      ;;
    --rerun-suites)
      [[ $# -ge 2 ]] || fail "--rerun-suites に値がありません"
      RERUN_SUITES="$(printf '%s' "$2" | tr '\r\n' '  ')"
      shift 2
      ;;
    --result) [[ $# -ge 2 ]] || fail "--result に値がありません"; RESULT="$2"; shift 2 ;;
    --expect-head) [[ $# -ge 2 ]] || fail "--expect-head に値がありません"; EXPECT_HEAD="$2"; shift 2 ;;
    --record) [[ $# -ge 2 ]] || fail "--record に値がありません"; RECORD_PATH="$2"; shift 2 ;;
    --print-path) PRINT_PATH=1; shift ;;
    --print-dirty) PRINT_DIRTY=1; shift ;;
    -h|--help)
      # 行番号で切ると、ヘッダを 1 行足しただけで別の範囲が出る。マーカーで囲む。
      sed -n '/^# --- usage:start/,/^# --- usage:end/p' "$SELF"
      exit 0
      ;;
    *) fail "不明な引数: $1" ;;
  esac
done

command -v git >/dev/null 2>&1 || fail "git が見つかりません"

resolve_record_path() {
  local git_dir
  if [[ -n "$RECORD_PATH" ]]; then
    printf '%s\n' "$RECORD_PATH"
    return 0
  fi
  if [[ -n "${FF_GATE_RECORD_FILE:-}" ]]; then
    printf '%s\n' "$FF_GATE_RECORD_FILE"
    return 0
  fi
  git_dir="$(git rev-parse --absolute-git-dir 2>/dev/null)" || return 1
  printf '%s\n' "${git_dir}/ff-dev-toolkit/gate-record"
}

TARGET="$(resolve_record_path)" || fail "git リポジトリの外では記録先を決められません"
[[ -n "$TARGET" ]] || fail "記録先を解決できません"

if [[ "$PRINT_PATH" -eq 1 ]]; then
  printf '%s\n' "$TARGET"
  exit 0
fi

# ── 未追跡ファイルの除外指定（FF_GATE_RECORD_IGNORE_UNTRACKED）────────────────────
#
# 検証の規則は FF_MULTI_AGENT_IGNORE_PATHS（scripts/lib/multi-agent-prepare.sh の
# parse_ignore_paths）に、先頭の '/' の拒否を足したもの（multi-agent / merge-cleanup 側は
# 先頭の '/' を拒否しない）。設定と実挙動が黙って食い違う形を、記録を書く前に止める:
#   - 空パターン（先頭・末尾・連続する ':'）… 空 pathspec は全パスに一致する。先頭に ':' を
#     持つ pathspec magic の直書き（:(exclude)... など）もここへ落ちる
#   - 前後の空白 … pathspec は空白も含めて照合するので何にも一致しない
#   - 文字クラス [...] … クラス内の ':' が区切り文字と衝突して黙って分断される
#   - '.' / '/' 単体 … glob magic では何にも一致しない（'/' は肯定形が rc=128 で落ちる）
#   - 先頭の '/'（'/marks/**' など。.gitignore の書き方の流用）… 何にも一致しない（git 2.49 実測）
# 全未追跡ファイルに一致する '**' / '**/*' は明示の選択でもありうるので止めずに警告する。
# '*' は glob magic では '/' を跨がずリポジトリ直下にしか一致しないので警告しない
# （FF_MERGE_CLEANUP_IGNORE_PATHS は '*' も警告するが、git 2.49 の実測では直下だけを除外した）。
IGNORE_RAW="${FF_GATE_RECORD_IGNORE_UNTRACKED:-}"
IGNORE_EXCLUDE_PATHSPECS=()

parse_ignore_untracked() {
  local rest item
  [[ -n "$IGNORE_RAW" ]] || return 0
  # 末尾の空要素も検出したいので、終端の ':' を足してから 1 要素ずつ剥がす
  rest="${IGNORE_RAW}:"
  while [[ -n "$rest" ]]; do
    item="${rest%%:*}"
    rest="${rest#*:}"
    [[ -n "$item" ]] \
      || fail "FF_GATE_RECORD_IGNORE_UNTRACKED に空のパターンがあります: '${IGNORE_RAW}' — 空パターンは全パスに一致して汚れの判定を無効化します（先頭・末尾・連続する ':' を確認してください。':' は区切り文字なので pathspec magic は書けません）"
    case "$item" in
      [[:space:]]*|*[[:space:]])
        fail "FF_GATE_RECORD_IGNORE_UNTRACKED のパターンに前後の空白があります: '${item}' — pathspec は空白も含めて照合するため、この指定は何にも一致しません（':' の後に空白を入れていないか確認してください）"
        ;;
      *\[*|*\]*)
        fail "FF_GATE_RECORD_IGNORE_UNTRACKED のパターンに文字クラス（[...]）があります: '${item}' — クラス内の ':' が区切り文字と衝突して黙って分断されるため使えません（'logs/**' のような前方一致の glob を使ってください）"
        ;;
      '.'|'/')
        fail "FF_GATE_RECORD_IGNORE_UNTRACKED のパターン '${item}' は pathspec の glob では何にも一致しません。全未追跡ファイルを除外する意図なら '**' と明示してください"
        ;;
      /*)
        # .gitignore の「ルートに固定する」書き方の流用。pathspec の glob では何にも一致せず
        # （git 2.49 実測）、指定したのに DIRTY=yes のまま理由が見えない
        fail "FF_GATE_RECORD_IGNORE_UNTRACKED のパターン '${item}' は先頭が '/' です。パターンはリポジトリルート基準なので先頭の '/' を外してください（'/' 付きは何にも一致しません）"
        ;;
      '**'|'**/*')
        echo "record-gate-head: ⚠️ FF_GATE_RECORD_IGNORE_UNTRACKED のパターン '${item}' は全未追跡ファイルに一致し、未追跡ファイルによる汚れの判定を事実上無効化します（追跡ファイルの変更は従来どおり汚れとして数えます）" >&2
        ;;
    esac
    IGNORE_EXCLUDE_PATHSPECS+=(":(exclude,glob,top)${item}")
  done
}

# git status を実行し、失敗を空出力と区別する。stdout だけを返す（stderr を畳み込まない理由は
# 下の compute_tree_state を参照）。失敗した回だけ、理由を取りにもう一度呼ぶ。
# 利用者の環境の pathspec 解釈の切り替え（GIT_LITERAL_PATHSPECS / GIT_GLOB_PATHSPECS /
# GIT_NOGLOB_PATHSPECS / GIT_ICASE_PATHSPECS）はコマンド置換のサブシェルの中で外す。
# GIT_LITERAL_PATHSPECS=1 は ':(exclude,glob,top)' の magic ごと文字どおりのパスとして扱い、
# 一致しない未追跡ファイルまで消して DIRTY=no へ倒す。GIT_ICASE_PATHSPECS=1 は 'Marks/**' で
# 'marks/' を外す（いずれも git 2.49 実測）。
# $1: 失敗時の説明に使うラベル / 残り: git の引数
git_status_or_fail() {
  local label="$1" out rc=0 err
  shift
  out="$(unset GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS; git "$@" 2>/dev/null)" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    err="$(unset GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS; git "$@" 2>&1 >/dev/null || true)"
    fail "作業ツリーの状態を確認できません（${label}: ${err}）。clean と断定せずに記録を中止します"
  fi
  printf '%s\n' "$out"
}

# 作業ツリーの汚れを判定し、DIRTY / DIRTY_ENTRIES / IGNORED_ENTRIES / IGNORED_COUNT を設定する。
#
# 未追跡ファイルも汚れとして数える。新規 suite ディレクトリのように、追跡されて
# いなくてもゲートの実行対象になるものがあるため。利用者の status.showUntrackedFiles
# 設定に依存させず、ignored 以外の未追跡ファイルを明示的に表示する。
#
# **status の失敗を空出力と区別する**。`$(git status ... 2>/dev/null)` の空文字は
# 「clean」と「status が失敗した」の両方を意味するので、区別せずに書くと
# 「木の状態を確認できていないのに DIRTY=no」という偽の clean 記録ができる。
# 確認できなかった回は記録せずに止める（直前の記録は残るが、それは実在したコミットに
# 対する実測であって、偽の clean ではない）。
# 判定は **stdout だけ**で行う。stderr を畳み込むと、clean な木でも git が警告を出した
# 回（submodule の rmdir 警告・CRLF 変換警告・fsmonitor 警告など。いずれも exit 0）が
# DIRTY=yes になり、「コミットするものが何も無い木に対して『コミットを確定させてから
# 再実行しろ』」というもっともらしい誤診断でゲートが恒久的に止まる。
#
# 除外指定（FF_GATE_RECORD_IGNORE_UNTRACKED）がある回は、上の status が非空のときだけ
# 残りを 2 つに分けて判定し直す:
#   追跡側   … 上の status（pathspec なし・`--untracked-files=normal`）の `??` 以外の行。除外
#              パターンに一致するパスの追跡ファイルの変更も汚れに残す（除外は未追跡ファイル
#              だけ）。`--untracked-files=no` で取り直さないのは、サブモジュール内の未追跡
#              ファイル（` M vendor/lib`）まで消え、除外と無関係な汚れを見落とすため（git 2.49 実測）
#   未追跡側 … `--untracked-files=all` に除外の pathspec を重ねた結果の `??` 行。汚れの有無は
#              `normal` でも同じだが（git 2.49 実測）、`normal` は残りを `?? .claude/` のように
#              畳み、外したファイルまで含むように読める。`all` なら残った側も外した側も
#              1 ファイルずつ名指せる（外した件数もディレクトリ単位に縮まない）
#   外した側 … pathspec なしの `--untracked-files=all` の `??` 行から、未追跡側に残った行を引いた差。
#              一致の pathspec で別に問い合わせない。core.ignorecase=true（macOS の既定）では
#              一致側 ':(glob,top)Marks/**' だけが 'marks/' に大文字小文字を無視して一致し、除外側は
#              外さないので、汚れとして残ったファイルを「外した」と記録してしまう（git 2.49 実測）。
#              差を取れば、一覧は除外が実際に外したものと必ず一致する
#   問い合わせの順 … 全件を先、除外後を後にする。間に増えたファイルは除外後の問い合わせにだけ現れ、
#              一致しなければ汚れに残る。逆順だと、除外後の問い合わせの後に増えた指定外のファイルが
#              全件の側にだけ現れ、差で「外した」ことになって DIRTY=no へ倒れる（git の応答を
#              差し替えた実測）。間に消えたファイルは外した側に載りうるが、汚れの判定は緩めない
# 除外指定が無い回の判定は、上の status 1 回だけで従来と同じ。
STATUS_RC=0
compute_tree_state() {
  local status_out tracked_out rest_out all_out rest_untracked all_untracked nl=$'\n'
  STATUS_RC=0
  status_out="$(git status --porcelain --untracked-files=normal 2>/dev/null)" || STATUS_RC=$?
  if [[ "$STATUS_RC" -ne 0 ]]; then
    # 失敗した回だけ、理由を取りにもう一度呼ぶ（成功経路に余計な実行を足さない）
    STATUS_ERR="$(git status --porcelain --untracked-files=normal 2>&1 >/dev/null || true)"
    fail "作業ツリーの状態を確認できません（${STATUS_ERR}）。clean と断定せずに記録を中止します"
  fi
  DIRTY_ENTRIES="$status_out"
  IGNORED_ENTRIES=""
  IGNORED_COUNT=0
  if [[ -n "$status_out" && "${#IGNORE_EXCLUDE_PATHSPECS[@]}" -gt 0 ]]; then
    # git_status_or_fail の fail はコマンド置換のサブシェルで exit するので、ここで明示的に伝播させる
    # （set -e に任せると、関数が条件文の中から呼ばれた回に黙って続行する）
    tracked_out="$(printf '%s\n' "$status_out" | sed '/^?? /d')"
    # 全件 → 除外後の順に問い合わせる（入れ替えると汚れの判定が緩む向きの競合になる。上の注記）
    all_out="$(git_status_or_fail "全未追跡ファイル" -c core.quotePath=false status --porcelain --untracked-files=all)" || exit 2
    rest_out="$(git_status_or_fail "除外後の未追跡ファイル" -c core.quotePath=false status --porcelain --untracked-files=all -- ':(top)' "${IGNORE_EXCLUDE_PATHSPECS[@]}")" || exit 2
    rest_untracked="$(printf '%s\n' "$rest_out" | sed -n '/^?? /p')"
    all_untracked="$(printf '%s\n' "$all_out" | sed -n '/^?? /p')"
    # 行はどれも '?? ' で始まるので、区切りの行と取り違えない
    IGNORED_ENTRIES="$({ printf '%s\n' "$rest_untracked"; printf '%s\n' '__FF_SPLIT__'; printf '%s\n' "$all_untracked"; } \
      | awk '$0 == "__FF_SPLIT__" { phase = 1; next }
             phase == 0 { if ($0 != "") seen[$0] = 1; next }
             $0 != "" && !($0 in seen) { print substr($0, 4) }')"
    if [[ -n "$IGNORED_ENTRIES" ]]; then
      IGNORED_COUNT="$(printf '%s\n' "$IGNORED_ENTRIES" | awk 'END { print NR + 0 }')"
    fi
    DIRTY_ENTRIES="$tracked_out"
    if [[ -n "$rest_untracked" ]]; then
      if [[ -n "$DIRTY_ENTRIES" ]]; then
        DIRTY_ENTRIES="${DIRTY_ENTRIES}${nl}${rest_untracked}"
      else
        DIRTY_ENTRIES="$rest_untracked"
      fi
    fi
  fi
  if [[ -n "$DIRTY_ENTRIES" ]]; then
    DIRTY="yes"
  else
    DIRTY="no"
  fi
}

parse_ignore_untracked

if [[ "$PRINT_DIRTY" -eq 1 ]]; then
  compute_tree_state
  printf 'DIRTY=%s\n' "$DIRTY"
  printf 'IGNORE_UNTRACKED_PATTERNS=%s\n' "$(printf '%s' "$IGNORE_RAW" | tr '\r\n' '  ')"
  printf 'IGNORED_UNTRACKED_COUNT=%s\n' "$IGNORED_COUNT"
  [[ -z "$DIRTY_ENTRIES" ]] || printf '%s\n' "$DIRTY_ENTRIES" | sed 's/^/DIRTY_ENTRY=/'
  [[ -z "$IGNORED_ENTRIES" ]] || printf '%s\n' "$IGNORED_ENTRIES" | sed 's/^/IGNORED_UNTRACKED_ENTRY=/'
  exit 0
fi

[[ -n "$GATE" ]] || fail "--gate は必須です（何を実測したかのラベル）"
# 鮮度だけの赤という分類は赤い実行にしか意味を持たない。緑の記録に載せると、照合側が
# 読まない値が「検証済み」の隣に並ぶ
[[ -z "$STALE_ONLY" || "$STATUS" == "fail" ]] \
  || fail "--stale-only は --status fail のときだけ指定できます（受領: status=${STATUS}）"
[[ -z "${SUITE_RESULTS}${RUN_PREFIX}" || "$STATUS" == "fail" ]] \
  || fail "--suite-results / --run-prefix は --status fail のときだけ指定できます（受領: status=${STATUS}）"
[[ -z "$RERUN_SUITES" || "$STATUS" == "partial" ]] \
  || fail "--rerun-suites は --status partial のときだけ指定できます（受領: status=${STATUS}）"

is_sha40() {
  case "$1" in
    *[!0-9a-f]*) return 1 ;;
    ????????????????????????????????????????) return 0 ;;
    *) return 1 ;;
  esac
}

# 印は導入先の判断を運ぶだけで、本スクリプトはパスを解釈しない。partial 以外に付けると、
# 緑の記録に「差分を覆った」という別の主張が並ぶ。
if [[ -n "$COVERS_DIFF" ]]; then
  [[ "$STATUS" == "partial" ]] \
    || fail "--covers-diff は --status partial のときだけ指定できます（受領: status=${STATUS}）"
  is_sha40 "$COVERS_DIFF" \
    || fail "--covers-diff は 40 桁の完全な SHA で渡してください（受領: ${COVERS_DIFF}）"
fi
# 未確認はステップ名が無いと照合側が何を判断すればよいかを述べられない。空の unverified は
# 「記録が無い」と区別が付かないので書かない。unverified 以外の記録に名前を残すと、
# 緑の隣に未確認が並ぶ。
if [[ "$STATUS" == "unverified" ]]; then
  UNVERIFIED_NONEMPTY="$(printf '%s' "$UNVERIFIED_STEPS" | tr -d '[:space:]')"
  [[ -n "$UNVERIFIED_NONEMPTY" ]] \
    || fail "--status unverified には --unverified-steps で未確認のステップ名が必要です"
fi
if [[ -n "$UNVERIFIED_STEPS" && "$STATUS" != "unverified" ]]; then
  fail "--unverified-steps は --status unverified のときだけ指定できます（受領: status=${STATUS}）"
fi

COMMIT="$(git rev-parse HEAD 2>/dev/null)" \
  || fail "HEAD を解決できません（コミットが 1 つも無いか、git work tree の外です）"

# ゲート実行中に HEAD が動いていたら記録しない。終了時の HEAD を書くと、
# 実際には読まれていないツリーが実測対象として記録される。
#
# 条件は `fail` 以外のすべて（`pass` と `partial` と `unverified`）。`pass` だけに掛けると、
# 「一度も読んでいないツリーに部分緑が付く」という同じ false green の入口が
# 部分記録の側へ移る。赤い記録は前回の緑の**無効化**であって実測の主張ではないので、
# HEAD が動いていても書く（書かない方が危険側に倒れる）。
if [[ "$STATUS" != "fail" && -n "$EXPECT_HEAD" && "$EXPECT_HEAD" != "$COMMIT" ]]; then
  fail "ゲート実行中に HEAD が変わりました（開始 ${EXPECT_HEAD} / 現在 ${COMMIT}）。実行したのは開始時のツリーなので記録しません"
fi

# 同じコミットの `pass` を `partial` で潰さない（詳細はヘッダの「記録先」を参照）。
# `pass@X` は `partial@X` の上位互換の証拠なので、置き換えは安全側への寄与ゼロの
# 情報損失にしかならない。
#
# **`fail` には掛けない。** 条件は「取り込む status が partial」で、既存側は v1 として
# 解釈できる `pass`（か、赤の回し直しで全部の合格がそろった印の付いた `partial`）かつ `COMMIT` が
# 同じときだけ残す。読めない記録・別コミットの記録・ほかの `partial` / `fail` の記録は上書きする。
#
# 判定は `git status` の実行より**前**に置く。書かないと決まった回に木の状態を調べる
# 必要はなく、汚れた木での名指し実行が（書かないにもかかわらず）exit 2 で落ちるのも
# 避けたい（呼び出し側は記録の失敗を警告として出す）。
#
# 記録の読み取りに eval を使わない（記録ファイルは書き換え可能な入力である）。
if [[ "$STATUS" == "partial" && -f "$TARGET" ]]; then
  PREV_VERSION="$(sed -n 's/^RECORD_VERSION=//p' "$TARGET" 2>/dev/null | head -n 1)"
  PREV_STATUS="$(sed -n 's/^STATUS=//p' "$TARGET" 2>/dev/null | head -n 1)"
  PREV_COMMIT="$(sed -n 's/^COMMIT=//p' "$TARGET" 2>/dev/null | head -n 1)"
  PREV_FULL="$PREV_STATUS"
  if [[ "$PREV_STATUS" == "partial" && -z "$RERUN_SUITES" && -n "$(sed -n 's/^RERUN_SUITES=//p' "$TARGET" 2>/dev/null | head -n 1)" ]]; then
    case "$(sed -n 's/^MODE=//p' "$TARGET" 2>/dev/null | head -n 1)" in
      fast | full) PREV_FULL="pass" ;;
    esac
  fi
  if [[ "$PREV_VERSION" == "$RECORD_VERSION" && "$PREV_FULL" == "pass" && "$PREV_COMMIT" == "$COMMIT" ]]; then
    # 成功時は無出力の契約を守る（記録の内容は既に正しい。呼び出し側に足す情報が無い）
    exit 0
  fi
fi

BRANCH="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
[[ -n "$BRANCH" ]] || BRANCH="(unknown)"

# 汚れの判定（述語と、status の失敗を clean と区別する理由は compute_tree_state を参照）
compute_tree_state

# 除外した未追跡ファイルの一覧は 1 行 1 キーの記録へ TAB 区切りで書く。git status の
# porcelain（-z なし）は TAB・改行などの制御文字を含むパスを C 形式で引用するので、TAB は
# パスの区切りとしてだけ現れる。上限を超えた分は件数（IGNORED_UNTRACKED_COUNT）にだけ数える。
IGNORED_LIST=""
if [[ -n "$IGNORED_ENTRIES" ]]; then
  IGNORED_LIST="$(printf '%s\n' "$IGNORED_ENTRIES" \
    | awk -v limit="$IGNORED_LIST_LIMIT" 'NR <= limit { printf "%s%s", (NR > 1 ? "\t" : ""), $0 }')"
fi
# パターンの値に混じった CR/LF は --suites と同じく空白へ畳む（記録は 1 行 1 キー）
IGNORE_PATTERNS_REC="$(printf '%s' "$IGNORE_RAW" | tr '\r\n' '  ')"

RECORDED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# 鮮度赤だけという分類は「COMMIT の clean なツリーを測った結果」でなければ意味を持たない。
# 汚れた木・走行中に HEAD が動いた回の赤い記録は無効化としては書くが、分類は空にする —
# 残すと照合側が別のツリーの赤を根拠に「名指しで回し直せば足りる」と案内する。
# 検査ごとの結果と回し直しの印も同じ（別のツリーの合格を引き継がせない）
if [[ "$DIRTY" != "no" || ( -n "$EXPECT_HEAD" && "$EXPECT_HEAD" != "$COMMIT" ) ]]; then
  STALE_ONLY=""
  SUITE_RESULTS=""
  RUN_PREFIX=""
  RERUN_SUITES=""
fi

TARGET_DIR="$(dirname "$TARGET")"
mkdir -p "$TARGET_DIR" 2>/dev/null || fail "記録先ディレクトリを作成できません: ${TARGET_DIR}"

# 一時ファイル経由で置き換える。書き込み途中で落ちた記録を照合側が読むと、
# 「判定不能」ではなく壊れた値での比較になりかねない。
TMP="${TARGET}.tmp.$$"
{
  printf 'RECORD_VERSION=%s\n' "$RECORD_VERSION"
  printf 'STATUS=%s\n' "$STATUS"
  printf 'COMMIT=%s\n' "$COMMIT"
  printf 'BRANCH=%s\n' "$BRANCH"
  printf 'DIRTY=%s\n' "$DIRTY"
  printf 'IGNORE_UNTRACKED_PATTERNS=%s\n' "$IGNORE_PATTERNS_REC"
  printf 'IGNORED_UNTRACKED_COUNT=%s\n' "$IGNORED_COUNT"
  printf 'IGNORED_UNTRACKED=%s\n' "$IGNORED_LIST"
  printf 'GATE=%s\n' "$GATE"
  printf 'MODE=%s\n' "$MODE"
  printf 'SUITES=%s\n' "$SUITES"
  printf 'STALE_ONLY_FAILED=%s\n' "$STALE_ONLY"
  printf 'COVERS_DIFF=%s\n' "$COVERS_DIFF"
  printf 'UNVERIFIED_STEPS=%s\n' "$UNVERIFIED_STEPS"
  [[ -z "$SUITE_RESULTS" ]] || printf 'SUITE_RESULTS=%s\n' "$SUITE_RESULTS"
  [[ -z "$RUN_PREFIX" ]] || printf 'RUN_PREFIX=%s\n' "$RUN_PREFIX"
  [[ -z "$RERUN_SUITES" ]] || printf 'RERUN_SUITES=%s\n' "$RERUN_SUITES"
  printf 'RESULT=%s\n' "$RESULT"
  printf 'RECORDED_AT=%s\n' "$RECORDED_AT"
} > "$TMP" 2>/dev/null || { rm -f "$TMP" 2>/dev/null || true; fail "記録を書き込めません: ${TARGET}"; }

mv -f "$TMP" "$TARGET" 2>/dev/null || { rm -f "$TMP" 2>/dev/null || true; fail "記録を確定できません: ${TARGET}"; }

exit 0
