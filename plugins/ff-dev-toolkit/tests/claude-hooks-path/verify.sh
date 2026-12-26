#!/usr/bin/env bash
#
# claude-hooks-path: .claude/settings.json の hook 起動コマンドのパス解決（Issue #273）。
#
# 背景: 旧コマンドは `bash "$CLAUDE_PROJECT_DIR"/.claude/hooks/...` で、env が
# 未設定・空の環境ではルート直下の `/.claude/hooks/...` を叩き
# `No such file or directory` になっていた。修正後のコマンドは
#   env → git rev-parse --show-toplevel の順で「hook ファイルが実在する」候補を選び、
#   どちらも解決できなければ additionalContext JSON（stdout）+ stderr の診断を出して
#   fail-open（exit 0）する。exit 0 + stderr だけでは Claude Code の hook 出力仕様上
#   ユーザーに届かないため、可視化は stdout の JSON が担う（hook 本体の notify() /
#   ACE-72-2 と同じ規律）。
#   設計意図: env は権威ではなく**候補**（hook ファイルの実在ゲートで降格する）。
#   env が hook を持たない別ルートを指していても、cwd 側の repo で hook が見つかれば
#   そちらを実行する — settings.json は JSON コメントを持てないため、この意図は
#   本 suite のヘッダが規範として保持し、挙動はケース 3b が固定する。
# 本 suite は settings.json から**実物のコマンド文字列**を抽出してそのまま実行し、
# env あり / git fallback / 解決不能 / 空白入りパス の各経路を固定する。
#
# あわせて起動チェーンの下流も固定する（Issue #474）: hook 本体が参照するルート、
# linked worktree での解決、gh の実行 cwd（GitHub 側の照会先）、hook から起動される
# scripts/check-dev-toolkit-sync-drift.sh 自身のルート解決、および解決不能時に
# スキップが可視化されること。
#
# guard-commit-identity.sh（PreToolUse / Bash。Issue `#1784`）も同じ resolver 形で登録するため
# 同じ 4 経路を固定する。合成 identity の deny / allow 判定そのものは末尾の
# 「guard-commit-identity.sh 本体の deny / allow」節で実物の hook に stdin JSON を当てて固定する。
#
# 対象は SSOT リポジトリの .claude/settings.json（公開配布物ではない）。skip の判定軸は
# settings.json の存在と対象 hook の定義数のみ（公開リポジトリ等では ○ skip）。定義が
# あるのに hook 実体や drift checker が無いのは SSOT 側の事故なので fail-closed で名指しする。
#
# 空振り検出: settings.json・4 本すべての起動コマンド定義・jq のどれかが無い checkout は ○ skip（run-all-required: no で許容）、定義の一部・hook 実体・marker の欠落は名指しの赤、stdin を読み切らずに抜けた読み手は残りバイト数で赤（ケース 3c / 7b / 11b。読み手の速さに依らない）。
# 変異検出: 起動コマンド 4 本から drain を外すと 3c の 8 件、そのうえ git を 0.3 秒遅くしても同じ 8 件、session-start の hook 2 本から外すと 7b / 11b の 4 件、sync-drift の drain をルート解決の早期 exit より下へ動かすと 11b の 1 件が赤（2026-10-22 実測。4 本すべての定義を消した写しは ○ skip）。
# 変異検出: guard-commit-identity.sh の理由文が `-c` で渡した値にも設定ファイルのパスを示す形（直す前）では、「理由文」の最初に置いた 6 件のうち 4 件が赤（2026-12-25 macOS 実測。Issue `#3408`）。理由文から出どころを読めない回も赤。
#
# run-all-required: no — SSOT リポジトリ専用の検査で、.claude/settings.json を持たない配布先 checkout での skip は正当な適用外

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
# shellcheck source=../lib/msys-case.sh
if [ -f "$SCRIPT_DIR/../lib/msys-case.sh" ]; then
  . "$SCRIPT_DIR/../lib/msys-case.sh"
  ff_msys_case_selftest || exit 1
fi
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
SETTINGS="${REPO_ROOT:+$REPO_ROOT/.claude/settings.json}"

if [ -z "$REPO_ROOT" ] || [ ! -f "$SETTINGS" ]; then
  echo "○ skip: .claude/settings.json が無いチェックアウトのためスキップ（本 suite は SSOT リポジトリ専用の検査です）"
  FF_REACHED_END=1
  exit 0
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "○ skip: jq が見つからないためスキップ（.claude/settings.json の hook 起動コマンドは未検査のままです）"
  FF_REACHED_END=1
  exit 0
fi

HOOK_NAMES="post-merge-dev-toolkit-sync.sh session-start-sync-drift.sh session-start-dependabot-health.sh guard-commit-identity.sh"
# Issue `#474` の「hook 本体が参照するルート」検査の対象。下流スクリプト（scripts/*.sh）を
# 呼ぶ hook だけが対象で、guard-commit-identity.sh は cwd のリポジトリの identity だけを読み
# 下流を持たないため入れない（resolver 層の 4 経路は上の HOOK_NAMES で見る）。
BODY_HOOK_NAMES="post-merge-dev-toolkit-sync.sh session-start-sync-drift.sh session-start-dependabot-health.sh"

# settings.json が valid JSON であること自体を独立に固定する — 壊れていると
# Claude Code は hook を全停止するため、これは沈黙の全無効化ゲートでもある。
if command -v jq >/dev/null 2>&1 && ! jq empty "$SETTINGS" 2>/dev/null; then
  echo "✗ .claude/settings.json が valid JSON ではありません（壊れていると Claude Code は hook を全停止します）" >&2
  exit 1
fi

# 対象 hook はイベント種別ごとの正確な JSON パスから数える。**両方とも 0 件**なら
# このチェックアウトは対象外（公開リポジトリ等）として skip。片方だけ消えている・
# 複数あるのは SSOT 側の設定事故なので fail-closed で名指しする（ファイル名の
# 全文 grep だと、対象 hook の削除が「対象外」として静かに成功してしまう）。
PM_COUNT="$(jq -r '[.hooks.PostToolUse[]?.hooks[]?.command // empty | select(contains("post-merge-dev-toolkit-sync.sh"))] | length' "$SETTINGS")"
SS_COUNT="$(jq -r '[.hooks.SessionStart[]?.hooks[]?.command // empty | select(contains("session-start-sync-drift.sh"))] | length' "$SETTINGS")"
DH_COUNT="$(jq -r '[.hooks.SessionStart[]?.hooks[]?.command // empty | select(contains("session-start-dependabot-health.sh"))] | length' "$SETTINGS")"
GI_COUNT="$(jq -r '[.hooks.PreToolUse[]?.hooks[]?.command // empty | select(contains("guard-commit-identity.sh"))] | length' "$SETTINGS")"
if [ "$PM_COUNT" = 0 ] && [ "$SS_COUNT" = 0 ] && [ "$DH_COUNT" = 0 ] && [ "$GI_COUNT" = 0 ]; then
  echo "○ skip: 対象 hook の定義が settings.json に無いためスキップ（SSOT リポジトリ以外の構成）"
  FF_REACHED_END=1
  exit 0
fi
if [ "$PM_COUNT" != 1 ] || [ "$SS_COUNT" != 1 ] || [ "$DH_COUNT" != 1 ] || [ "$GI_COUNT" != 1 ]; then
  echo "✗ 対象 hook の定義数が想定と違う（post-merge=${PM_COUNT} / session-start=${SS_COUNT} / dependabot-health=${DH_COUNT} / commit-identity=${GI_COUNT}。片方だけの削除・重複は設定事故）" >&2
  exit 1
fi
# 抽出も正確な JSON パスで行う（改行を含むコマンドでも全文が 1 要素として取れる —
# 変数を grep/head に流す形は、コマンドが将来複数行に整形されたとき**断片**を
# 実行する事故と、下流早期終了の SIGPIPE 事故を同居させる）。
PM_CMD="$(jq -r '[.hooks.PostToolUse[]?.hooks[]?.command // empty | select(contains("post-merge-dev-toolkit-sync.sh"))][0]' "$SETTINGS")"
SS_CMD="$(jq -r '[.hooks.SessionStart[]?.hooks[]?.command // empty | select(contains("session-start-sync-drift.sh"))][0]' "$SETTINGS")"
DH_CMD="$(jq -r '[.hooks.SessionStart[]?.hooks[]?.command // empty | select(contains("session-start-dependabot-health.sh"))][0]' "$SETTINGS")"
GI_CMD="$(jq -r '[.hooks.PreToolUse[]?.hooks[]?.command // empty | select(contains("guard-commit-identity.sh"))][0]' "$SETTINGS")"

# mktemp の stderr を捨てない。捨てると read-only 以外の失敗（TMPDIR が不正な
# パス・quota 超過など）まで「書き込み可能な環境で再実行してください」に誤帰属し、
# 恒常的に壊れた TMPDIR が suite を exit 0 で無効化し続ける。2>&1 で受けると
# 成功時はパス・失敗時は理由が同じ変数に入る。
# rc=0 でも -d を検査する — 2>&1 の合流は「成功 + stderr 警告」の環境で変数へ
# 警告文が混入し、以後の処理が原因不明の失敗に化けるため。
if _ff_mktemp_out="$(mktemp -d 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TMP="$_ff_mktemp_out"
else
  echo "○ skip: 一時ディレクトリを作成できない環境のためスキップ"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  FF_REACHED_END=1
  exit 0
fi
# 途中死を沈黙させない。`set -u` 等で死んだとき、トラップ突入時の $? は **0** になるため、
# 終了ステータスを保存し直すだけでは足りない（実測）。「rc=0 なのに最後まで到達して
# いない」を中断として扱う。明示的な非 0 終了はそのまま通す。
FF_REACHED_END=0
_ff_exit_guard() {
  _ff_rc=$?
  rm -rf "$TMP"
  if [ "$_ff_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ claude-hooks-path: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_ff_rc"
}
trap _ff_exit_guard EXIT

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

# fixture ルートを作る: .claude/hooks/<name> は実行されたら "$0.ran" を作り、
# stdin を "$0.stdin" へ保全する stub — resolver という間接層が stdin を消費する
# 退行（hook 本体は stdin の hook JSON を読む契約）をここで検出する。
make_root() { # $1: ルートパス
  mkdir -p "$1/.claude/hooks"
  local n
  for n in $HOOK_NAMES; do
    printf '%s\n' '#!/usr/bin/env bash' 'cat > "$0.stdin"' ': > "$0.ran"' > "$1/.claude/hooks/$n"
    chmod +x "$1/.claude/hooks/$n"
  done
}

get_command() { # $1: hook 名 / stdout: settings.json の実コマンド文字列
  case "$1" in
    post-merge-dev-toolkit-sync.sh)     printf '%s\n' "$PM_CMD" ;;
    session-start-sync-drift.sh)        printf '%s\n' "$SS_CMD" ;;
    session-start-dependabot-health.sh) printf '%s\n' "$DH_CMD" ;;
    guard-commit-identity.sh)           printf '%s\n' "$GI_CMD" ;;
  esac
}

# run_cmd <コマンド> <cwd> <env指定: unset|パス>
# GIT_DIR / GIT_WORK_TREE の環境 leak は cwd 基準の rev-parse を狂わせるため常に除去。
# GIT_CEILING_DIRECTORIES で $TMP より上への遡上も禁止する — TMPDIR が何かの
# リポジトリ配下にある環境で、非 git のはずの fixture が外側の実リポジトリへ
# 解決して**実 hook を起動する**事故を防ぐ。
# 実行は sh -c — hook コマンドの実行契約に合わせる（resolver は POSIX sh の範囲で
# 書かれており、bash 拡張に依存しないことの検査を兼ねる）。stdin には既知の
# hook JSON を流し、hook 本体への素通し（stdin 契約）を検査可能にする。
# stdin はファイルから渡す（経路と素通しの検査を、読み手と書き手の順序に左右させない）。
# stdin を読み切ってから抜けるか（drain 契約）は run_cmd_drain が見る。
HOOK_STDIN='{"tool_input":{"command":"claude-hooks-path fixture"}}'
printf '%s' "$HOOK_STDIN" > "$TMP/hook-stdin.json"
run_cmd() {
  local cmd="$1" dir="$2" envmode="$3"
  if [ "$envmode" = "unset" ]; then
    (cd "$dir" && env -u CLAUDE_PROJECT_DIR -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" sh -c "$cmd" < "$TMP/hook-stdin.json") >"$TMP/out.log" 2>"$TMP/err.log"
  else
    (cd "$dir" && env -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" CLAUDE_PROJECT_DIR="$envmode" sh -c "$cmd" < "$TMP/hook-stdin.json") >"$TMP/out.log" 2>"$TMP/err.log"
  fi
}

# run_cmd_drain <コマンド> <cwd> <env指定: unset|パス>
# stdin を受ける側はどの早期 exit でも先に EOF まで読み切る契約（ACE-1331-1）を、読み手が抜けた
# 後に stdin がどれだけ残ったかで直接測る。stdin は suite が開いたファイル記述子（fd 8）を読み手と
# 共有させるので、読み手が読んだぶんだけ共有のオフセットが進み、抜けた後の残り（DRAIN_LEFT バイト）が
# 0 なら読み切っている。実運用の pipe では読まずに抜けると書き手が SIGPIPE で死ぬが、それは読み手と
# 書き手の順序次第でしか表に出ない（素の pipe では低頻度、書き手を遅らせても読み手がその遅延より
# 遅ければ緑へ倒れる）ので、契約そのものを順序に依らない形で見る（Issue `#2261`）。
DRAIN_LEFT=""
run_cmd_drain() {
  local cmd="$1" dir="$2" envmode="$3" rc=0
  exec 8<"$TMP/hook-stdin.json"
  if [ "$envmode" = "unset" ]; then
    (cd "$dir" && env -u CLAUDE_PROJECT_DIR -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" sh -c "$cmd" <&8) >"$TMP/out.log" 2>"$TMP/err.log" || rc=$?
  else
    (cd "$dir" && env -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" CLAUDE_PROJECT_DIR="$envmode" sh -c "$cmd" <&8) >"$TMP/out.log" 2>"$TMP/err.log" || rc=$?
  fi
  # wc はファイル記述子ではなく pipe から数えさせる（通常ファイルの stdin だと st_size から数える実装がある）
  DRAIN_LEFT="$(cat <&8 | wc -c | tr -d ' ')"
  exec 8<&-
  return "$rc"
}

NONGIT="$TMP/nongit"
mkdir -p "$NONGIT"

echo "== hook 起動コマンドのパス解決（Issue #273） =="

for name in $HOOK_NAMES; do
  CMD="$(get_command "$name")"
  if [ -z "$CMD" ] || [ "$CMD" = "null" ]; then
    bad "${name}: settings.json にコマンド定義が無い"
    continue
  fi

  # 静的契約 2 件: git fallback を持つこと / 旧形（bare 直付け。env 未設定で
  # /.claude を叩く形）が残っていないこと — 存在検査だけだと新旧連結で緑になる。
  case "$CMD" in
    *'rev-parse --show-toplevel'*) ok "${name}: git fallback を持つ" ;;
    *) bad "${name}: git fallback（rev-parse --show-toplevel）が無い" ;;
  esac
  case "$CMD" in
    *'"$CLAUDE_PROJECT_DIR"/.claude'*) bad "${name}: 旧形（bare \$CLAUDE_PROJECT_DIR 直付け）が残っている" ;;
    *) ok "${name}: 旧形の直付け参照が残っていない" ;;
  esac

  # 1. env が有効なルートを指す → そのルートの hook が実行される
  ROOT_A="$TMP/rootA-$name"
  make_root "$ROOT_A"
  rc=0; run_cmd "$CMD" "$NONGIT" "$ROOT_A" || rc=$?
  if [ "$rc" -eq 0 ] && [ -f "$ROOT_A/.claude/hooks/$name.ran" ]; then
    ok "${name}: CLAUDE_PROJECT_DIR 指定ルートの hook を実行する"
  else
    bad "${name}: env 指定ルートの hook が実行されない (rc=$rc)"
    cat "$TMP/err.log" | sed 's/^/    | /' >&2
  fi
  # stdin 契約: resolver 層が hook JSON を消費せず hook 本体へ素通しすること
  if [ "$(cat "$ROOT_A/.claude/hooks/$name.stdin" 2>/dev/null)" = "$HOOK_STDIN" ]; then
    ok "${name}: stdin の hook JSON が本体へ素通しされる"
  else
    bad "${name}: stdin が hook 本体に届いていない（resolver 層が消費している疑い）"
  fi

  # 2. env 未設定 + git リポジトリ内の cwd → git fallback で実行される
  ROOT_B="$TMP/rootB-$name"
  make_root "$ROOT_B"
  git init -q "$ROOT_B"
  mkdir -p "$ROOT_B/sub/dir"
  rc=0; run_cmd "$CMD" "$ROOT_B/sub/dir" unset || rc=$?
  if [ "$rc" -eq 0 ] && [ -f "$ROOT_B/.claude/hooks/$name.ran" ]; then
    ok "${name}: env 未設定でも git toplevel から hook を解決する"
  else
    bad "${name}: git fallback で hook が実行されない (rc=$rc)"
    cat "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 3. env 未設定 + 非 git cwd → ブロックせず（exit 0）、原因を**ユーザーに届く形**で
  #    診断して、旧症状（/.claude への No such file）を出さない。
  #    exit 0 + stderr は Claude Code の hook 出力仕様では通常 UI に出ないため、
  #    診断は additionalContext JSON として stdout に無ければならない（hook 本体の
  #    notify() / ACE-72-2 と同じ規律）。stderr 版は --debug 用の補助。
  rc=0; run_cmd "$CMD" "$NONGIT" unset || rc=$?
  if [ "$rc" -ne 0 ]; then
    bad "${name}: 解決不能時にメイン処理をブロックした (rc=$rc)"
  elif [ "$(/usr/bin/grep -c '\[ff-hook\] skip' "$TMP/out.log")" != 1 ] || ! /usr/bin/grep -q 'additionalContext' "$TMP/out.log"; then
    bad "${name}: 解決不能の診断が stdout の additionalContext にちょうど 1 回出ていない（exit 0 + stderr は UI に届かない）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  elif /usr/bin/grep -q 'No such file' "$TMP/err.log"; then
    bad "${name}: 旧症状（No such file）が再現している"
  elif ! /usr/bin/grep -q 'root unresolved' "$TMP/out.log"; then
    bad "${name}: 解決不能の診断がルート未解決を名指ししていない"
  else
    ok "${name}: 解決不能時は fail-open + ユーザーに届く診断が起動ごとに 1 回（No such file なし）"
  fi

  # 3b. ルートは解決できるが hook ファイルが無い → 「root unresolved」と誤診せず
  #     hook 不在を名指しする（対処の案内が嘘にならない）
  ROOT_M="$TMP/rootM-$name"
  mkdir -p "$ROOT_M"
  rc=0; run_cmd "$CMD" "$NONGIT" "$ROOT_M" || rc=$?
  if [ "$rc" -eq 0 ] && /usr/bin/grep -q 'hook file missing' "$TMP/out.log"; then
    ok "${name}: hook 不在はルート未解決と区別して名指しされる"
  else
    bad "${name}: hook 不在の診断が区別されない (rc=$rc)"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 3c. 3 / 3b の skip 経路は stdin を EOF まで読み切ってから抜ける（drain 契約。run_cmd_drain を参照）。
  #     診断は 3 / 3b と同じく stdout の additionalContext と stderr の両方へ出ること
  rc=0; run_cmd_drain "$CMD" "$NONGIT" unset || rc=$?
  if [ "$rc" -eq 0 ] && [ "$DRAIN_LEFT" = 0 ] \
    && /usr/bin/grep -q 'root unresolved' "$TMP/out.log" && /usr/bin/grep -q 'root unresolved' "$TMP/err.log"; then
    ok "${name}: 解決不能の経路は stdin を読み切ってから抜ける（残り 0 バイト）"
  else
    bad "${name}: 解決不能の経路が stdin を読み切らずに抜ける（残り ${DRAIN_LEFT:-不明} バイト / rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi
  rc=0; run_cmd_drain "$CMD" "$NONGIT" "$ROOT_M" || rc=$?
  if [ "$rc" -eq 0 ] && [ "$DRAIN_LEFT" = 0 ] \
    && /usr/bin/grep -q 'hook file missing' "$TMP/out.log" && /usr/bin/grep -q 'hook file missing' "$TMP/err.log"; then
    ok "${name}: hook 不在の経路は stdin を読み切ってから抜ける（残り 0 バイト）"
  else
    bad "${name}: hook 不在の経路が stdin を読み切らずに抜ける（残り ${DRAIN_LEFT:-不明} バイト / rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 4. 空白・シェルメタ文字（$ ; *）を含むプロジェクトパス → 分割・再解釈せず
  #    正しい hook を実行する
  ROOT_S="$TMP/root with \$meta;and star-$name"
  make_root "$ROOT_S"
  rc=0; run_cmd "$CMD" "$NONGIT" "$ROOT_S" || rc=$?
  if [ "$rc" -eq 0 ] && [ -f "$ROOT_S/.claude/hooks/$name.ran" ]; then
    ok "${name}: 空白・メタ文字入りパスでも正しい hook を実行する"
  else
    bad "${name}: 空白・メタ文字入りパスで hook が実行されない (rc=$rc)"
    cat "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 5. env と git の両候補が有効 → env が優先される（git 側は実行されない）
  ROOT_E="$TMP/rootE-$name"
  make_root "$ROOT_E"
  ROOT_G="$TMP/rootG-$name"
  make_root "$ROOT_G"
  git init -q "$ROOT_G"
  rc=0; run_cmd "$CMD" "$ROOT_G" "$ROOT_E" || rc=$?
  if [ "$rc" -eq 0 ] && [ -f "$ROOT_E/.claude/hooks/$name.ran" ] && [ ! -f "$ROOT_G/.claude/hooks/$name.ran" ]; then
    ok "${name}: 両候補が有効なら env を優先する（git 側は実行されない）"
  else
    bad "${name}: 候補の優先順位が期待と違う (rc=$rc env-ran=$([ -f "$ROOT_E/.claude/hooks/$name.ran" ] && echo y || echo n) git-ran=$([ -f "$ROOT_G/.claude/hooks/$name.ran" ] && echo y || echo n))"
  fi

  # 6. env が hook を持たないルートを指す + cwd の repo は hook を持つ →
  #    git 候補へ**継続**して実行される（env で打ち切る退行の検出）
  ROOT_N="$TMP/rootN-$name"
  mkdir -p "$ROOT_N"
  ROOT_G2="$TMP/rootG2-$name"
  make_root "$ROOT_G2"
  git init -q "$ROOT_G2"
  rc=0; run_cmd "$CMD" "$ROOT_G2" "$ROOT_N" || rc=$?
  if [ "$rc" -eq 0 ] && [ -f "$ROOT_G2/.claude/hooks/$name.ran" ]; then
    ok "${name}: env 候補に hook が無ければ git 候補へ継続する"
  else
    bad "${name}: env 候補で打ち切られ git 候補へ継続しない (rc=$rc)"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi
done

# ---- hook 本体が参照するルート（Issue #474） ----
# 上のループは hook を stub へ差し替えるため、**hook 本体**がどのルートを見るかは
# 本 suite では未検査だった（3 hook のうち session-start-dependabot-health.sh のみ
# public-dependabot-health suite のケース 12 が別途固定している）。ラッパーが解決したルート `$d` を hook 本体が受け取らず、自分で
# cwd 基準の rev-parse をやり直す退行がここを素通りする（cwd が非 git なら無音
# 終了し検査が黙って無効化、cwd が別リポジトリならそちら側のスクリプトを実行）。
# ここでは**実物の hook** を fixture ルートへ複製し、そこから呼ばれる checker /
# 同期スクリプトを marker 付き stub にして、どちら側が実行されたかを観測する。

REAL_HOOK_DIR="$REPO_ROOT/.claude/hooks"

# hook 本体から呼ばれるスクリプトの stub。実行されたら "$0.ran" を作り、
# KEY=値 プロトコルの最小応答を返す（本文は別ファイルに置き、stub 生成時に
# シェル解釈を挟まない）。
make_stub() { # $1: スクリプトパス / $2: stdout に出す本文
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "$2" > "$1.payload"
  printf '%s\n' '#!/usr/bin/env bash' ': > "$0.ran"' 'cat "$0.payload"' > "$1"
  chmod +x "$1"
}

# 実 hook を持つ fixture リポジトリ。`git init` は必須 — hook 本体は自身の配置
# から rev-parse するため、非 git のルートに置くと修正後も解決できず「marker が
# 無い」だけの、バグと区別できない赤になる。
make_real_root() { # $1: ルートパス
  local root="$1" n
  mkdir -p "$root/.claude/hooks"
  for n in $BODY_HOOK_NAMES; do
    cp "$REAL_HOOK_DIR/$n" "$root/.claude/hooks/$n"
    chmod +x "$root/.claude/hooks/$n"
  done
  make_stub "$root/scripts/release-dev-toolkit.sh" ""
  mkdir -p "$root/scripts/lib"
  cp "$REPO_ROOT/scripts/lib/release-hook-functions.sh" "$REPO_ROOT/scripts/lib/release-hook-launch.mjs" "$root/scripts/lib/"
  make_stub "$root/scripts/check-public-dependabot-health.sh" "GRAPH_MANIFESTS=1
OPEN_ALERTS=0
GHOST_ALERTS=0"
  make_stub "$root/scripts/sync-dev-toolkit-to-public.sh" "plugins/ff-dev-toolkit"
  git init -q "$root"
}

# 実 `gh` へ出さないための stub。PATH 差し込みが効かないと hook は gh 失敗経路
# へ落ちて marker が立たず、ルート解決の失敗と区別できなくなるため、stub 自身の
# 実行も marker で固定する。
# 実行時の cwd も記録する: gh は `git -C` 相当を持たず **cwd の git remote** から
# 対象リポジトリを決めるため、ローカルのスクリプト解決だけ直しても GitHub 側の
# 照会先が cwd 側リポジトリに残る。どのディレクトリで呼ばれたかが唯一の観測点。
STUB_BIN="$TMP/stub-bin"
mkdir -p "$STUB_BIN"
cat > "$STUB_BIN/gh" <<'FF_GH_STUB'
#!/usr/bin/env bash
: > "$0.ran"
pwd -P >> "$0.pwd"
case "$*" in
  *"pr view"*) printf '%s' '{"state":"MERGED","number":999}' ;;
  *"pr diff"*) printf '%s\n' 'plugins/ff-dev-toolkit/skills/example/SKILL.md' ;;
  *) exit 1 ;;
esac
FF_GH_STUB
chmod +x "$STUB_BIN/gh"

# hook 名 → その hook が実行されたときに marker が立つスクリプトの相対パス群。
# post-merge は解決済みルートを**消費する箇所**を 2 つ持つ（公開対象パターンの
# 構築と drift 検査）。片方だけ cwd 側へ漏れる部分故障を見逃さないよう両方を
# 固定する（解決そのものは修正後 1 箇所に寄せてある）。
markers_for() { # $1: hook 名
  case "$1" in
    session-start-sync-drift.sh)
      printf '%s\n' 'scripts/release-dev-toolkit.sh' ;;
    session-start-dependabot-health.sh)
      printf '%s\n' 'scripts/check-public-dependabot-health.sh' ;;
    post-merge-dev-toolkit-sync.sh)
      printf '%s\n' 'scripts/sync-dev-toolkit-to-public.sh' 'scripts/release-dev-toolkit.sh' ;;
  esac
}

# 未実行の marker を空白区切りで返す（空 = 全て実行された）
missing_markers() { # $1: ルート / $2: hook 名
  local m attempt out=""
  for m in $(markers_for "$2"); do
    if [ "$m" = scripts/release-dev-toolkit.sh ]; then
      # The worker can create the execution marker after the hook returns.
      for ((attempt = 0; attempt < 50; attempt++)); do
        [ ! -f "$1/$m.ran" ] || break
        sleep 0.1
      done
    fi
    [ -f "$1/$m.ran" ] || out="${out} $m"
  done
  printf '%s' "$out"
}

# marker が 1 つでも実行されていれば 0。「一部だけ誤実行された」を見逃さないため、
# 参照してはいけない側の判定は missing の有無ではなくこちらで行う（解決箇所を
# 複数持つ hook では、片方だけ cwd 側へ漏れる部分故障がありうる）。
ran_any() { # $1: ルート / $2: hook 名
  local m
  for m in $(markers_for "$2"); do
    if [ -f "$1/$m.ran" ]; then return 0; fi
  done
  return 1
}

# run_real <コマンド> <cwd> <env指定: unset|パス>
# 実 hook を起動する版。PATH に stub bin を前置して実ネットワークへ出さない。
# stdin は post-merge の入口条件（`gh pr merge` を含む Bash コマンド）を満たす形。
# run_cmd と同じくファイルから渡す。hook 本体の drain 契約は run_real_drain が見る。
REAL_STDIN='{"tool_input":{"command":"gh pr merge 999 --squash"}}'
printf '%s' "$REAL_STDIN" > "$TMP/real-stdin.json"
run_real() {
  local cmd="$1" dir="$2" envmode="$3"
  rm -f "$STUB_BIN/gh.ran" "$STUB_BIN/gh.pwd"
  if [ "$envmode" = "unset" ]; then
    (cd "$dir" && env -u CLAUDE_PROJECT_DIR -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" PATH="$STUB_BIN:$PATH" sh -c "$cmd" < "$TMP/real-stdin.json") >"$TMP/out.log" 2>"$TMP/err.log"
  else
    (cd "$dir" && env -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" CLAUDE_PROJECT_DIR="$envmode" PATH="$STUB_BIN:$PATH" sh -c "$cmd" < "$TMP/real-stdin.json") >"$TMP/out.log" 2>"$TMP/err.log"
  fi
}

# run_real_drain <コマンド> <cwd> <パス>
# run_real と同じ環境で起動し、抜けた後の stdin の残りを DRAIN_LEFT に入れる（run_cmd_drain と同じ測り方）。
run_real_drain() {
  local cmd="$1" dir="$2" envmode="$3" rc=0
  rm -f "$STUB_BIN/gh.ran" "$STUB_BIN/gh.pwd"
  exec 8<"$TMP/real-stdin.json"
  (cd "$dir" && env -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" CLAUDE_PROJECT_DIR="$envmode" PATH="$STUB_BIN:$PATH" sh -c "$cmd" <&8) >"$TMP/out.log" 2>"$TMP/err.log" || rc=$?
  DRAIN_LEFT="$(cat <&8 | wc -c | tr -d ' ')"
  exec 8<&-
  return "$rc"
}

echo
echo "== hook 本体が参照するルート（Issue #474） =="

for name in $BODY_HOOK_NAMES; do
  CMD="$(get_command "$name")"
  if [ -z "$CMD" ] || [ "$CMD" = "null" ]; then
    bad "${name}: settings.json にコマンド定義が無い"
    continue
  fi
  # settings.json に登録があるのに実体が無いのは SSOT 側の事故。skip にしない
  if [ ! -f "$REAL_HOOK_DIR/$name" ]; then
    bad "${name}: hook 実体が ${REAL_HOOK_DIR} に無い（settings.json には登録済み）"
    continue
  fi
  # marker 未登録のまま進むと以降のケースが空ループで真空 pass する。suite 全体は
  # 別ケースで赤くなるが、原因が「cwd 側を参照している」と誤って報告される
  if [ -z "$(markers_for "$name")" ]; then
    bad "${name}: markers_for に marker が登録されていない（HOOK_NAMES へ足したら登録も要る）"
    continue
  fi

  # 7. env が正しいリポジトリを指し cwd が非 git → env 側のスクリプトが動く。
  #    修正前の壊れ方は hook ごとに違った（SessionStart 側は無音終了、post-merge は
  #    「公開対象パターンの構築に失敗」という誤った理由の通知）が、いずれも
  #    指定ルート側の検査は実行されなかった。判定は機構ではなく marker で行う
  RA="$TMP/realA-$name"
  make_real_root "$RA"
  rc=0; run_real "$CMD" "$NONGIT" "$RA" || rc=$?
  miss="$(missing_markers "$RA" "$name")"
  if [ "$rc" -eq 0 ] && [ -z "$miss" ]; then
    ok "${name}: cwd が非 git でも CLAUDE_PROJECT_DIR 側のスクリプトを実行する"
  else
    bad "${name}: cwd が非 git のとき指定ルート側のスクリプトが実行されない（未実行:${miss:- なし} rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 7b. hook 本体も stdin を EOF まで読み切る（drain 契約。run_cmd_drain を参照）。ケース 7 と同じ
  #     配置（処理を最後まで通す経路）で、処理が同じく完了することも見る。早期 exit の側はケース 11b
  rm -f "$RA/scripts"/*.ran
  rc=0; run_real_drain "$CMD" "$NONGIT" "$RA" || rc=$?
  miss="$(missing_markers "$RA" "$name")"
  if [ "$rc" -eq 0 ] && [ "$DRAIN_LEFT" = 0 ] && [ -z "$miss" ]; then
    ok "${name}: hook 本体は stdin を読み切ってから処理を終える（残り 0 バイト）"
  else
    bad "${name}: hook 本体が stdin を読み切らずに抜ける、または処理が完了しない（残り ${DRAIN_LEFT:-不明} バイト / 未実行:${miss:- なし} / rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 8. env がリポジトリ A・cwd がリポジトリ B → 参照されるのは A 側だけ
  #    （B 側の marker が立つ = cwd 基準で解決している退行の陽性検出）
  RB="$TMP/realB-$name"
  make_real_root "$RB"
  rm -f "$RA/scripts"/*.ran   # ケース 7 の marker を持ち越すと本ケースが常に緑になる
  rc=0; run_real "$CMD" "$RB" "$RA" || rc=$?
  miss="$(missing_markers "$RA" "$name")"
  # cwd 側は 1 つも動いてはいけない。「未実行が 1 つでもあれば合格」にすると、
  # 解決箇所が複数ある hook で片方だけ cwd 側へ漏れる部分故障を見逃す
  if [ "$rc" -eq 0 ] && [ -z "$miss" ] && ! ran_any "$RB" "$name"; then
    ok "${name}: cwd が別リポジトリでも env 側のスクリプトだけを実行する"
  else
    bad "${name}: cwd 側リポジトリのスクリプトを参照している（env 側未実行:${miss:- なし} / cwd 側実行:$(ran_any "$RB" "$name" && echo あり || echo なし) rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 8b. gh はローカルのファイル解決とは別に、**cwd の git remote** から対象
  #     リポジトリを決める。ケース 8 と同じ配置で、gh が env 側ルートで
  #     呼ばれていることを実行時 cwd の記録から固定する（cwd 側で呼ばれると
  #     別リポジトリの PR の変更ファイルを同期判定の根拠にしてしまう）。
  if [ "$name" = "post-merge-dev-toolkit-sync.sh" ]; then
    # gh は pr view と pr diff で 2 回呼ばれる。1 回目だけを見ると、片方の
    # 呼び出しだけ cwd 側へ漏れる部分退行が緑のまま通る（ran_any と同じ理由）。
    # 記録**全体**が env 側ルート 1 種類に揃っていることを要求し、あわせて
    # 呼び出し回数の下限も置く — 回数を見ないと、将来 call site が減ったときに
    # 検査が静かに縮小する。
    gh_calls="$(/usr/bin/grep -c . "$STUB_BIN/gh.pwd" 2>/dev/null)" || gh_calls=0
    gh_dirs="$(sort -u "$STUB_BIN/gh.pwd" 2>/dev/null)" || gh_dirs=""
    want_pwd="$(cd "$RA" && pwd -P)"
    if [ "$gh_calls" -ge 2 ] && [ "$gh_dirs" = "$want_pwd" ]; then
      ok "${name}: gh の全呼び出しを env 側ルートで実行する（GitHub 側の照会先も cwd に残らない）"
    elif [ "$gh_calls" -lt 2 ]; then
      bad "${name}: gh の呼び出しが ${gh_calls} 回しか記録されていない（pr view と pr diff の双方を検査できていない）"
    else
      bad "${name}: gh の実行 cwd が env 側ルートに揃っていない（記録=$(printf '%s' "$gh_dirs" | tr '\n' ' ')/ 期待=${want_pwd}）"
    fi
  fi

  # 8c. env 候補が hook を持たない（ラッパーはケース 6 で cwd 候補へ降格する）→
  #     起動された hook は cwd 側リポジトリを見る。ここを env 優先にすると、
  #     「env は権威ではなく候補」というラッパーの判断を本体が覆すことになり、
  #     降格経路で #474 と同じ食い違いが復活する。解決に CLAUDE_PROJECT_DIR を
  #     混ぜる形（例: git -C "${CLAUDE_PROJECT_DIR:-$script_dir}"）は他の全ケースを
  #     通過するため、この配置だけが検出できる。
  RE="$TMP/envnohook-$name"
  mkdir -p "$RE"
  make_stub "$RE/scripts/check-dev-toolkit-sync-drift.sh" "DRIFT_COUNT=0"
  make_stub "$RE/scripts/check-public-dependabot-health.sh" "GRAPH_MANIFESTS=1
OPEN_ALERTS=0
GHOST_ALERTS=0"
  make_stub "$RE/scripts/sync-dev-toolkit-to-public.sh" "plugins/ff-dev-toolkit"
  git init -q "$RE"
  RG="$TMP/gitside-$name"
  make_real_root "$RG"
  rc=0; run_real "$CMD" "$RG" "$RE" || rc=$?
  miss="$(missing_markers "$RG" "$name")"
  if [ "$rc" -eq 0 ] && [ -z "$miss" ] && ! ran_any "$RE" "$name"; then
    ok "${name}: 降格された env 候補ではなく起動元リポジトリのスクリプトを使う"
  else
    bad "${name}: 降格された env 候補のスクリプトを参照している（起動元未実行:${miss:- なし} rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 9. env 未設定 + cwd がリポジトリ内 → 従来どおり cwd のリポジトリを使う（回帰なし）
  RC="$TMP/realC-$name"
  make_real_root "$RC"
  mkdir -p "$RC/sub/dir"
  rc=0; run_real "$CMD" "$RC/sub/dir" unset || rc=$?
  miss="$(missing_markers "$RC" "$name")"
  if [ "$rc" -eq 0 ] && [ -z "$miss" ]; then
    ok "${name}: env 未設定なら従来どおり cwd のリポジトリを使う"
  else
    bad "${name}: env 未設定時に cwd のリポジトリを解決できない（未実行:${miss:- なし} rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 10. linked worktree: hook 自身の配置から解決するなら、参照先は親 checkout では
  #     なく worktree 自身になる。`--git-common-dir` や親 checkout 基準への退行は
  #     通常の git init だけの fixture では観測できないため、専用のケースを持つ。
  RW="$TMP/wtmain-$name"
  make_real_root "$RW"
  git -C "$RW" add -A
  git -C "$RW" -c user.name=ff -c user.email=ff@example.invalid commit -q -m init
  WT="$TMP/wtlinked-$name"
  git -C "$RW" worktree add -q --detach "$WT" HEAD
  rm -f "$RW/scripts"/*.ran   # 親 checkout 側の marker を持ち越さない
  rc=0; run_real "$CMD" "$NONGIT" "$WT" || rc=$?
  miss="$(missing_markers "$WT" "$name")"
  if [ "$rc" -eq 0 ] && [ -z "$miss" ] && ! ran_any "$RW" "$name"; then
    ok "${name}: linked worktree では worktree 自身のスクリプトを実行する"
  else
    bad "${name}: linked worktree で親 checkout 側を参照している（worktree 側未実行:${miss:- なし} rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # post-merge のみ: 直前のケース 10 が gh stub 経由で走っていたことを固定する
  # （run_real は毎回 marker を消すため、これが見ているのは最後の 1 回だけ）。
  # PATH 差し込みが効かないと gh 失敗経路へ落ち、marker 不在がルート解決の
  # 失敗と見分けられなくなる。実 gh がネットワークへ出る事故の検出も兼ねる。
  if [ "$name" = "post-merge-dev-toolkit-sync.sh" ]; then
    if [ -f "$STUB_BIN/gh.ran" ]; then
      ok "${name}: 直前のケースで gh は stub 経由で呼ばれている（実ネットワークへ出ていない）"
    else
      bad "${name}: gh stub が呼ばれていない（PATH 差し込みが効いていない疑い）"
    fi
  fi

  # 11. hook 自身がリポジトリ外に置かれた → 無音で落ちず、ユーザーに届く形で
  #     スキップを可視化する（ACE-72-2）。判定対象が cwd から hook 自身の配置へ
  #     変わったことで、この分岐に落ちる理由も変わった: ラッパーは既にこの
  #     ファイルの実在を確認して起動しているので、残るのは git が PATH に無い・
  #     safe.directory の所有権拒否（rev-parse は exit 128）といった**恒久的な**
  #     環境異常だけ。無音にすると検査が永久に無効化されたまま誰も気づけない。
  RN="$TMP/nogit-$name"
  mkdir -p "$RN/.claude/hooks"
  cp "$REAL_HOOK_DIR/$name" "$RN/.claude/hooks/$name"
  chmod +x "$RN/.claude/hooks/$name"
  rc=0; run_real "$CMD" "$NONGIT" "$RN" || rc=$?
  if [ "$rc" -eq 0 ] \
    && /usr/bin/grep -q 'additionalContext' "$TMP/out.log" \
    && /usr/bin/grep -q 'リポジトリルートを解決できなかった' "$TMP/out.log"; then
    ok "${name}: hook がリポジトリ外にあるときはスキップを可視化する（無音にしない）"
  else
    bad "${name}: リポジトリ外配置のスキップが可視化されない (rc=${rc})"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 11b. 本体で最も早く到達できる早期 exit（hook の配置からルートを解決できない）でも stdin を
  #      読み切ってから抜ける。7b は処理を最後まで通す経路しか通らないので、drain をこの exit より
  #      下へ動かす退行はここでしか赤にならない（drain 契約。run_cmd_drain を参照）
  rc=0; run_real_drain "$CMD" "$NONGIT" "$RN" || rc=$?
  if [ "$rc" -eq 0 ] && [ "$DRAIN_LEFT" = 0 ] \
    && /usr/bin/grep -q 'リポジトリルートを解決できなかった' "$TMP/out.log"; then
    ok "${name}: ルート解決不能の早期 exit でも stdin を読み切ってから抜ける（残り 0 バイト）"
  else
    bad "${name}: ルート解決不能の早期 exit が stdin を読み切らずに抜ける（残り ${DRAIN_LEFT:-不明} バイト / rc=${rc}）"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi
done

# ---- hook から起動される checker のルート解決（Issue #474） ----
# hook が正しいルートの checker「ファイル」を起動しても、checker 自身が cwd 基準で
# rev-parse していれば同じ食い違いが 1 階層下で再発する。しかも症状は無音終了より
# 悪い: checker は解決したルートへ cd してから全ての git 操作を行うため、cwd 側
# リポジトリの drift 件数を、依頼したリポジトリの答えとして返してしまう。

# drift checker の fixture リポジトリ。HEAD を develop に向けるのは必須 —
# git init の既定ブランチは develop ではないため、明示しないと checker は
# 「develop が見つからない」で skip し、修正前後で同じ結果になってルート解決を
# 検査したことにならない。コミットは global の git identity に依存させない。
make_drift_root() { # $1: ルートパス
  local root="$1"
  mkdir -p "$root"
  git init -q "$root"
  git -C "$root" symbolic-ref HEAD refs/heads/develop
  make_stub "$root/scripts/sync-dev-toolkit-to-public.sh" "plugins/ff-dev-toolkit"
  cp "$DRIFT_CHECKER" "$root/scripts/"
  git -C "$root" -c user.name=ff -c user.email=ff@example.invalid commit -q --allow-empty -m init
}

# run_drift <cwd> <checker を置いたルート>
# remote 未設定なので checker 内の fetch は即失敗する（STALE_TIP=1 で継続）。
# PATH に stub bin を前置するのは、実ネットワークを SYNC_DRIFT_BASE_OVERRIDE
# 一枚に依存させないため（override の扱いが変われば実 gh api へ出てしまう）。
run_drift() {
  (cd "$1" && env -u CLAUDE_PROJECT_DIR -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" \
    PATH="$STUB_BIN:$PATH" SYNC_DRIFT_BASE_OVERRIDE="$(git -C "$2" rev-parse HEAD)" \
    bash "$2/scripts/check-dev-toolkit-sync-drift.sh") >"$TMP/out.log" 2>"$TMP/err.log"
}

DRIFT_CHECKER="$REPO_ROOT/scripts/check-dev-toolkit-sync-drift.sh"
if [ ! -x "$DRIFT_CHECKER" ]; then
  bad "check-dev-toolkit-sync-drift.sh が無いか実行権限がない（hook から起動される契約）"
else
  RD="$TMP/driftroot"
  make_drift_root "$RD"

  # 12. cwd が非 git → 自身の配置から解決して判定を返す（旧: SKIP_REASON で無効化）
  rc=0; run_drift "$NONGIT" "$RD" || rc=$?
  if [ "$rc" -eq 0 ] && /usr/bin/grep -q '^DRIFT_COUNT=' "$TMP/out.log"; then
    ok "check-dev-toolkit-sync-drift.sh: cwd が非 git でも自身の配置から解決する"
  else
    bad "check-dev-toolkit-sync-drift.sh: cwd が非 git だと判定できない (rc=$rc)"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 13. cwd が別リポジトリ → cwd 側ではなく自身のリポジトリの公開対象一覧を使う。
  #     marker が cwd 側に立つ = 別リポジトリの答えを返している（無音より悪い誤答）。
  #     この fixture は cwd 側にも sync スクリプトと到達可能な基点コミットを
  #     用意している — 誤答経路が成立するのはその条件下だけで、無関係な
  #     リポジトリを cwd にすると sync スクリプト不在で可視 SKIP に落ちるため、
  #     そちらでは退行を観測できない。
  RD2="$TMP/driftroot-cwd"
  make_drift_root "$RD2"
  rm -f "$RD/scripts"/*.ran "$RD2/scripts"/*.ran
  rc=0; run_drift "$RD2" "$RD" || rc=$?
  if [ "$rc" -eq 0 ] \
    && [ -f "$RD/scripts/sync-dev-toolkit-to-public.sh.ran" ] \
    && [ ! -f "$RD2/scripts/sync-dev-toolkit-to-public.sh.ran" ]; then
    ok "check-dev-toolkit-sync-drift.sh: cwd が別リポジトリでも自身のリポジトリを判定する"
  else
    bad "check-dev-toolkit-sync-drift.sh: cwd 側リポジトリの答えを返している (rc=$rc)"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 14. checker が linked worktree にある → 親 checkout ではなく worktree 自身を
  #     見る。checker は解決したルートへ cd してから全 git 操作を行うため、ここが
  #     親を向くと **marker は正しく見えたまま件数だけが親の答え**になりうる。
  #     公開対象一覧を親と worktree で食い違わせ、DRIFT_COUNT の値まで固定する
  #     （ref は worktree 間で共有されるので、差を作れるのは一覧の側）。
  RD4="$TMP/driftroot-wt"
  mkdir -p "$RD4"
  git init -q "$RD4"
  git -C "$RD4" symbolic-ref HEAD refs/heads/develop
  make_stub "$RD4/scripts/sync-dev-toolkit-to-public.sh" "plugins/ff-dev-toolkit"
  cp "$DRIFT_CHECKER" "$RD4/scripts/"
  git -C "$RD4" add -A
  git -C "$RD4" -c user.name=ff -c user.email=ff@example.invalid commit -q -m init
  BASE_WT="$(git -C "$RD4" rev-parse HEAD)"
  mkdir -p "$RD4/plugins/ff-dev-toolkit"
  printf '%s\n' 'x' > "$RD4/plugins/ff-dev-toolkit/x.md"
  git -C "$RD4" add -A
  git -C "$RD4" -c user.name=ff -c user.email=ff@example.invalid commit -q -m 'touch public target'
  WTD="$TMP/driftroot-wtlinked"
  git -C "$RD4" worktree add -q --detach "$WTD" HEAD
  # 親側の一覧からだけ当該パスを外す → 親を見れば 0 件、worktree を見れば 1 件
  printf '%s\n' 'oss/ff-dev-toolkit' > "$RD4/scripts/sync-dev-toolkit-to-public.sh.payload"
  rm -f "$RD4/scripts"/*.ran "$WTD/scripts"/*.ran
  rc=0
  (cd "$NONGIT" && env -u CLAUDE_PROJECT_DIR -u GIT_DIR -u GIT_WORK_TREE \
    GIT_CEILING_DIRECTORIES="$TMP" PATH="$STUB_BIN:$PATH" SYNC_DRIFT_BASE_OVERRIDE="$BASE_WT" \
    bash "$WTD/scripts/check-dev-toolkit-sync-drift.sh") >"$TMP/out.log" 2>"$TMP/err.log" || rc=$?
  if [ "$rc" -eq 0 ] \
    && /usr/bin/grep -q '^DRIFT_COUNT=1$' "$TMP/out.log" \
    && [ -f "$WTD/scripts/sync-dev-toolkit-to-public.sh.ran" ] \
    && [ ! -f "$RD4/scripts/sync-dev-toolkit-to-public.sh.ran" ]; then
    ok "check-dev-toolkit-sync-drift.sh: linked worktree では worktree 自身の一覧で数える"
  else
    bad "check-dev-toolkit-sync-drift.sh: linked worktree で親 checkout の答えを返している (rc=$rc)"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi

  # 15. checker 自身がリポジトリ外 → 非 0 + SKIP_REASON で可視化する。呼び出し元
  #     hook はこの出力を診断へ埋め込むため、無音になると原因が消える
  RD3="$TMP/driftroot-nogit"
  mkdir -p "$RD3/scripts"
  cp "$DRIFT_CHECKER" "$RD3/scripts/"
  rc=0
  (cd "$NONGIT" && env -u CLAUDE_PROJECT_DIR -u GIT_DIR -u GIT_WORK_TREE \
    GIT_CEILING_DIRECTORIES="$TMP" bash "$RD3/scripts/check-dev-toolkit-sync-drift.sh") \
    >"$TMP/out.log" 2>"$TMP/err.log" || rc=$?
  if [ "$rc" -ne 0 ] && /usr/bin/grep -q '^SKIP_REASON=' "$TMP/out.log"; then
    ok "check-dev-toolkit-sync-drift.sh: リポジトリ外配置は SKIP_REASON と非 0 で可視化する"
  else
    bad "check-dev-toolkit-sync-drift.sh: リポジトリ外配置の失敗が可視化されない (rc=$rc)"
    cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
  fi
fi

# 16. gh 不在（Claude Code cloud の実測: GH_TOKEN はあるが gh CLI が PATH に無い）→ 両 SessionStart
#     hook は実物の checker を通して「gh 不在のため検査をスキップ」を通知に載せ、exit 0 で
#     セッション開始を止めない（gh 不在は環境都合で、hook はそれを理由に止めない契約）。
#     `gh: command not found` を通知へ漏らさない。
#     PATH は必要最小限の実体（bash / git / jq / coreutils 等）だけを symlink した dir に絞り、
#     gh を意図的に含めない（stub の前置では「不在」を作れない）。
echo
echo "== gh 不在時の SessionStart hook =="
NOGH_BIN="$TMP/nogh-bin"
mkdir -p "$NOGH_BIN"
NOGH_MISSING=""
for tool in bash sh env git jq grep sed head cut tr cat dirname basename mktemp rm wc sort awk uname date; do
  if p="$(command -v "$tool" 2>/dev/null)" && [ -n "$p" ]; then
    ln -sf "$p" "$NOGH_BIN/$tool"
  else
    NOGH_MISSING="${NOGH_MISSING} ${tool}"
  fi
done
if [ -n "$NOGH_MISSING" ]; then
  bad "gh 不在 fixture: 必要な実体が PATH に無い（${NOGH_MISSING}）"
elif PATH="$NOGH_BIN" command -v gh >/dev/null 2>&1; then
  bad "gh 不在 fixture: 絞った PATH でも gh が見つかる（fixture が成立しない）"
else
  RG="$TMP/real-nogh"
  mkdir -p "$RG/.claude/hooks" "$RG/scripts"
  for n in session-start-sync-drift.sh session-start-dependabot-health.sh; do
    cp "$REAL_HOOK_DIR/$n" "$RG/.claude/hooks/$n"
    chmod +x "$RG/.claude/hooks/$n"
  done
  # checker は実物を置く（gh 不在の分岐は checker 側にある）。sync-drift の checker は
  # sync スクリプトの実在を先に見るので stub を置く
  cp "$REPO_ROOT/scripts/check-dev-toolkit-sync-drift.sh" "$RG/scripts/"
  cp "$REPO_ROOT/scripts/check-public-dependabot-health.sh" "$RG/scripts/"
  mkdir -p "$RG/scripts/lib"
  cp "$REPO_ROOT/scripts/lib/release-hook-functions.sh" "$RG/scripts/lib/"
  make_stub "$RG/scripts/sync-dev-toolkit-to-public.sh" "plugins/ff-dev-toolkit"
  git init -q "$RG"
  for n in session-start-sync-drift.sh session-start-dependabot-health.sh; do
    if declare -F ff_skip_msys_case >/dev/null 2>&1 && ff_skip_msys_case "${OSTYPE:-}" "最小 PATH の ${n} は実行ファイルのコピーが DLL を読めず rc=127 になる"; then
      continue
    fi
    # hook は stdin を EOF まで読み切るので、ホストと同じく閉じる stdin を渡す（開いたままだと終わらない）
    rc=0
    (cd "$RG" && env -u CLAUDE_PROJECT_DIR -u GIT_DIR -u GIT_WORK_TREE -u SYNC_DRIFT_BASE_OVERRIDE -u DEPENDABOT_HEALTH_GH \
      GIT_CEILING_DIRECTORIES="$TMP" PATH="$NOGH_BIN" bash "$RG/.claude/hooks/$n" < "$TMP/hook-stdin.json") \
      >"$TMP/out.log" 2>"$TMP/err.log" || rc=$?
    ctx="$(jq -r '.hookSpecificOutput.additionalContext // empty' "$TMP/out.log" 2>/dev/null || true)"
    if [ "$rc" -eq 0 ] && /usr/bin/grep -q 'gh 不在のため検査をスキップ' <<<"$ctx" \
      && ! /usr/bin/grep -q 'command not found' <<<"$ctx"; then
      ok "${n}: gh 不在では「gh 不在のため検査をスキップ」を通知に載せ exit 0 で継続する"
    else
      bad "${n}: gh 不在の通知が契約と違う（rc=${rc} ctx=${ctx:-<empty>}）"
      cat "$TMP/out.log" "$TMP/err.log" | sed 's/^/    | /' >&2
    fi
  done
fi

# ---- guard-commit-identity.sh 本体の deny / allow（Issue `#1784`） ----
# resolver の 4 経路だけでは hook 本体を `exit 0` にしても緑のまま（2 回転のクロスモデル
# レビューで指摘）。合成 identity の一時リポジトリへ実物の hook を stdin JSON で当て、
# (a) 素の commit は deny、(b) git オプション区間の `-c user.*=` は allow、(c) `-m` 本文中の
# 同じ文字列は deny、(d) 本文中の `; FF_DEV_TOOLKIT_SKIP=commit-identity` は deny、(e) heredoc 本文に deny の案内文を
# 引用した `commit -F -` は deny、(f) 先頭の環境代入は allow、(g) 先行する別コマンドの文字列
# では免除しない、(h) `git -C dir commit` / `git -c k=v commit` も検出する、(i) 引数全体を引用した
# `-c "user.email=…"` も上書きとして読む（cwd が実 identity でも合成値なら deny）、(j) 単独 `&` と
# バックスラッシュ継続行も区切り / 結合として扱う、を固定する。
# 検出と免除を同じ単純コマンドの中で判定する構造がここで実測される。
echo
echo "== guard-commit-identity.sh 本体の deny / allow（Issue \`#1784\`） =="
GI_HOOK="$REAL_HOOK_DIR/guard-commit-identity.sh"
if [ ! -f "$GI_HOOK" ]; then
  bad "guard-commit-identity.sh: hook 実体が ${REAL_HOOK_DIR} に無い"
else
  # fixture の identity は隔離ヘルパーの既定値（合成 identity）をそのまま使う — この既定値こそ
  # 本 hook が捕まえる対象で、値を直書きすると git-fixture-isolation の直書き検査に当たる
  # shellcheck source=../lib/git-fixture.sh
  . "$SCRIPT_DIR/../lib/git-fixture.sh"
  GI_FX="$TMP/gi-fixture"
  ff_git_fixture_init "$GI_FX" || bad "guard-commit-identity: fixture の初期化に失敗"
  GI_OK="$TMP/gi-real"
  ff_git_fixture_init "$GI_OK" "Real Person" "real@example.com" || bad "guard-commit-identity: 実 identity fixture の初期化に失敗"
  # L4 宣言（ADR-087）をホストから引き継がない: 素の FF_DEV_TOOLKIT_SKIP は gi_decide が落とし、
  # FF_DEV_TOOLKIT_SKIP_ で始まる撤去した旧名（`#2735`）はここで全部落とす（旧名のケースは
  # tests/l4-declarations が持つ）
  for _l4_v in "${!FF_DEV_TOOLKIT_SKIP_@}"; do unset "$_l4_v"; done
  # $1: コマンド文字列 / $2: hook JSON の cwd（既定は合成 identity の fixture）
  # → stdout に deny / allow（deny 以外の出力形は判定不能として "other"）
  gi_decide() {
    local out
    out="$(jq -nc --arg c "$1" --arg w "${2:-$GI_FX}" '{tool_name:"Bash",tool_input:{command:$c},cwd:$w}' \
      | env -u FF_DEV_TOOLKIT_SKIP -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" bash "$GI_HOOK" 2>/dev/null)"
    if [ -z "$out" ]; then printf 'allow'; return 0; fi
    printf '%s' "$out" | jq -r 'if .hookSpecificOutput.permissionDecision == "deny" then "deny" else "other" end' 2>/dev/null || printf 'other'
  }
  gi_case() { # $1: 期待 / $2: ラベル / $3: コマンド / $4: cwd（省略時 fixture）
    local got; got="$(gi_decide "$3" "${4:-}")"
    if [ "$got" = "$1" ]; then ok "guard-commit-identity: ${2}（${1}）"; else bad "guard-commit-identity: ${2} — 期待 ${1} / 実測 ${got}"; fi
  }
  gi_case deny  "合成 identity の素の commit は止める" 'git commit -m "feat: x"'
  gi_case deny  "合成 identity の push は止める" 'git push origin develop'
  gi_case allow "git オプション区間の -c user.*= は意図した上書きとして通す" 'git -c user.name=A -c user.email=a@b.c commit -m x'
  gi_case allow "先頭の環境代入 FF_DEV_TOOLKIT_SKIP=commit-identity は通す" 'FF_DEV_TOOLKIT_SKIP=commit-identity git commit -m x'
  gi_case allow "鍵を並べた先頭の環境代入（引用付き）も通す" "FF_DEV_TOOLKIT_SKIP='update-check,commit-identity' git commit -m x"
  gi_case deny  "鍵の打ち間違い（commit-identiy）では通さない" 'FF_DEV_TOOLKIT_SKIP=commit-identiy git commit -m x'
  gi_case deny  "値の文法違反（大文字・_ 区切り）は未設定として扱い通さない" 'FF_DEV_TOOLKIT_SKIP=COMMIT_IDENTITY git commit -m x'
  gi_case deny  "空白入り引用値の先頭の環境代入が付いても止める（値を空白で割ってサブコマンドを見失わない）" "FOO='a b' git commit -m x"
  gi_case deny  "空白入り引用値の SKIP（文法違反）が付いても止める" "FF_DEV_TOOLKIT_SKIP='x y' git commit -m x"
  gi_case deny  "二重引用の空白入り値の先頭の環境代入が付いても止める" 'FOO="a b" BAR=1 git commit -m x'
  gi_case allow "空白入り引用値の環境代入の後ろの SKIP も同じ単純コマンドの宣言として通す" "FOO='a b' FF_DEV_TOOLKIT_SKIP=commit-identity git commit -m x"
  gi_case deny  "エスケープした単引用符を含む値の先頭の環境代入が付いても止める" "MSG=don\\'t git commit -m x"
  gi_case deny  "二重引用の中のエスケープした二重引用符を含む値が付いても止める" "A=\"x\\\"y\" git commit -m \"a b\""
  gi_case deny  "\$'…' の値（中にエスケープした単引用符）が付いても止める" "A=\$'it\\'s' git commit -m x"
  gi_case deny  "エスケープした単引用符を含む値が付いた push も止める" "MSG=don\\'t git push"
  gi_case allow "エスケープした引用符を含む値の後ろの SKIP も同じ単純コマンドの宣言として通す" "MSG=don\\'t FF_DEV_TOOLKIT_SKIP=commit-identity git commit -m x"
  gi_case deny  "-c の値にエスケープした単引用符があっても止める（名前だけの上書き）" "git -c user.name=O\\'Brien commit -m x"
  gi_case deny  "-c の値にエスケープした単引用符がある push も止める" "git -c core.x=it\\'s push"
  gi_case deny  "-c の二重引用の値にエスケープした二重引用符があっても止める" "git -c user.name=\"O\\\"B\" commit -m x"
  gi_case deny  "-c の \$'…' の値があっても止める" "git -c core.x=\$'a\\'b' commit -m x"
  gi_case deny  "-c の値のバックスラッシュ空白も 1 語として読み、名前だけの上書きは止める" "git -c user.name=Jane\\ Doe commit -m x"
  gi_case allow "-c の値にエスケープした単引用符があっても、名前と email の両方の上書きは通す" "git -c user.name=O\\'Brien -c user.email=real@corp.example commit -m x"
  # `$` を単独の文字として読むと、最長一致が `$` + `'…'` の読み方を選び、後ろの `'` まで代入が伸びて git を飲み込む
  gi_case deny  "\$'…' の値の後ろに引用付きの -m があっても止める（代入が後ろの引用符まで伸びない）" "MSG=\$'it\\'s' git commit -m 'fix x'"
  gi_case deny  "\$'\\'' の値の後ろに -c と引用付きの -m があっても止める" "A=\$'\\'' git -c core.x=1 commit -m 'msg x' --allow-empty"
  gi_case deny  "-c の \$'\\'' の値の後ろに引用付きの -m があっても止める" "git -c core.x=\$'\\'' commit -m 'a b'"
  gi_case deny  "\$\"…\" の値の後ろに引用付きの -m があっても止める" "A=\$\"loc\" git commit -m 'a b'"
  gi_case deny  "\$HOME の値の後ろに引用付きの -m があっても止める" "A=\$HOME git commit -m 'a b'"
  gi_case allow "\$'…' の値の後ろの SKIP も同じ単純コマンドの宣言として通す" "MSG=\$'it\\'s' FF_DEV_TOOLKIT_SKIP=commit-identity git commit -m 'a b'"
  # `$` の後のエスケープ（`$\x`）を読まないと、照合が途中で止まって区間ごと判定から漏れる
  gi_case deny  "\$ の後にエスケープが続く値（\$\\x）が付いても止める" "A=\$\\x git commit -m x"
  gi_case deny  "\$ の後にエスケープした単引用符が続く値が付いても止める" "A=\$\\' git commit -m x"
  gi_case deny  "-c の値の \$ の後にエスケープが続いても止める" "git -c core.x=\$\\x commit -m x"
  # 文法の外の値（値の中の空白で語が切れる \$(…) / \${…}）でも、区間の中の語 git から読んで止める側に倒す
  gi_case deny  "\$(…) の値の中に空白があっても止める" "A=\$(echo a b) git commit -m x"
  gi_case deny  "\${…} の値の中に空白があっても止める" "A=\${x:-a b} git commit -m x"
  gi_case allow "文法の外の値の後ろの git が commit / push でなければ通す" "A=\$(echo a b) git status"
  gi_case deny  "-m 本文中の -c user.email= では免除しない" 'git commit -m "docs: explain -c user.email= override"'
  gi_case deny  "-m 本文中の ; FF_DEV_TOOLKIT_SKIP=commit-identity では免除しない" 'git commit -m "docs: explain ; FF_DEV_TOOLKIT_SKIP=commit-identity bypass"'
  gi_case deny  "heredoc 本文に deny の案内文を引用しても免除しない" 'git commit -F - <<EOF
knowledge: x

2) 今回だけ意図した identity を明示する: git -c user.name=A -c user.email=a@b.c commit …
EOF'
  gi_case allow "実 identity のリポジトリ（cwd）では止めない" 'git commit -m x' "$GI_OK"
  # 3 回転目（codex-cli）: 検出と免除の区間不一致。先行する別コマンドの文字列で免除が成立しない /
  # `git -C dir commit` `git -c k=v commit` の形も検出する / `-c user.*=` 免除はその単純コマンド自身にだけ効く
  gi_case deny  "先行する別コマンド中の -c user.email= では免除しない" 'echo " -c user.email=a@b.c"; git commit -m x'
  gi_case deny  "先行する別コマンドの環境代入では免除しない" 'FF_DEV_TOOLKIT_SKIP=commit-identity true; git commit -m x'
  gi_case deny  "git -C <dir> commit の形も検出する" "$(printf 'git -C %q commit -m x' "$GI_FX")"
  gi_case deny  "git -c 別キー commit は免除にならない" 'git -c commit.gpgsign=false commit -m x'
  gi_case allow "&& で繋いだ 2 本目の git -c user.*= commit は通す" 'git add -A && git -c user.name=A -c user.email=a@b.c commit -m x'
  # 4 回転目: `-c user.*=` は免除ではなく上書き（片側・合成値は止める）/ サブコマンドは最初の非オプション語
  gi_case deny  "-c user.name= だけの上書きは残る email が合成値なので止める" 'git -c user.name=A commit -m x'
  gi_case deny  "-c user.email= だけの上書きは残る name が fixture なので止める" 'git -c user.email=a@b.c commit -m x'
  # 合成値は fixture の config から読んで組み立てる（値の直書きは git-fixture-isolation の直書き検査に当たる）
  gi_case deny  "-c で合成 identity そのものを渡しても止める" "git -c user.name=$(git -C "$GI_FX" config --get user.name) -c user.email=$(git -C "$GI_FX" config --get user.email) commit -m x"
  gi_case allow "引用符付きの -c user.*= 両方指定は通す" "git -c user.name='A B' -c user.email='a@b.c' commit -m x"
  gi_case allow "git log --grep commit は commit サブコマンドではない" 'git log --oneline --grep commit'
  gi_case allow "git stash push は push サブコマンドではない" 'git stash push -m x'
  gi_case deny  "git -C <dir> -c core.pager=cat commit は検出する" "$(printf 'git -C %q -c core.pager=cat commit -m x' "$GI_FX")"
  # 5 回転目: 引用符付き値で単語分割がサブコマンドを見失う / 最初の一致で止めると後続の commit が通る
  gi_case deny  "空白入り引用値の -c user.name= だけの上書きは止める（サブコマンドを見失わない）" "git -c user.name='A B' commit -m x"
  gi_case deny  "空白入り引用値 + 合成 email の -c 指定は止める" "git -c user.name='A B' -c user.email=$(git -C "$GI_FX" config --get user.email) commit -m x"
  gi_case allow "空白入り引用値の -c user.*= 両方指定（二重引用符）は通す" 'git -c user.name="Jane Doe" -c user.email=j@d.e commit -m x'
  gi_case deny  "上書き付き commit の後ろに繋いだ素の git commit は止める" 'git -c user.name=A -c user.email=a@b.c commit -m x; git commit -m y'
  gi_case deny  "上書き付き commit && git commit --amend は止める" 'git -c user.name=A -c user.email=a@b.c commit -m x && git commit --amend --no-edit'
  gi_case allow "上書き付き commit を 2 本繋いだ形は通す" 'git -c user.name=A -c user.email=a@b.c commit -m x && git -c user.name=A -c user.email=a@b.c push origin HEAD'
  # 6 回転目: 引数全体を引用した `-c "user.email=…"` は引用が語の中に残ったまま判定されて上書きにならず、
  # cwd が実 identity なら合成 email のまま通った（codex-cli が `git var GIT_AUTHOR_IDENT` で実証）/
  # 単独 `&` とバックスラッシュ継続行が区切りの近似から漏れていた（claude-code）。引用符は切り出し直後に
  # 1 箇所で外す構造へ変えたので、値だけの引用・引数全体の引用のどちらも同じ語として読める
  gi_case deny  '実 identity の cwd でも -c "user.email=<合成>" は止める（引数全体の引用）' "git -c user.name=A -c \"user.email=$(git -C "$GI_FX" config --get user.email)\" commit -m x" "$GI_OK"
  gi_case allow "引数全体を引用した -c 'user.name=A B' -c 'user.email=…' の両方指定は通す" "git -c 'user.name=A B' -c 'user.email=a@b.c' commit -m x"
  gi_case deny  "単独 & の後ろの git commit は止める" 'true & git commit -m x'
  if declare -F ff_skip_msys_case >/dev/null 2>&1 && ff_skip_msys_case "${OSTYPE:-}" "バックスラッシュ継続行は jq が改行に CR を足すため commit として結合できない"; then
    :
  else
    gi_case deny  "バックスラッシュ継続行で分かれた git / commit は止める" 'git \
commit -m x'
  fi
  gi_case allow "2>&1 付きの上書き commit は & で割れても通す" 'git -c user.name=A -c user.email=a@b.c commit -m x 2>&1'
  gi_case deny  "2>&1 付きの素の commit は止める" 'git commit -m x 2>&1'
  # 分担（Issue `#1789`）: knowledge の書き込み口（finish.sh knowledge-commit）は script の内側で commit し、
  # 合成 identity は lib/commit-identity-functions.sh が止める（hook の無い Codex / grok でも働く側）。
  # hook がこの呼び出しまで deny すると同じ停止が二重になるので、先頭語が git でない書き込み口は通し、
  # 同じ行に繋いだ素の git だけを止める
  gi_case allow "knowledge の書き込み口（finish.sh knowledge-commit commit）は lib 側の停止に任せて通す" 'FF_DEV_TOOLKIT_ROOT="$R" bash "$R/scripts/finish.sh" knowledge-commit commit'
  gi_case deny  "書き込み口の後ろに繋いだ素の git push は止める" 'bash "$R/scripts/finish.sh" knowledge-commit commit && git push origin develop'
  # 理由文の出どころ（Issue `#3408`）: `-c` で渡した値を設定ファイルの値として案内しない。直し方も出どころに合わせる
  gi_reason() { # $1: 期待 / $2: ラベル / $3: コマンド / $4: cwd。期待 = name の出どころ:email の出どころ（cmd = コマンドの -c / file = 設定ファイル）
    local out line got="" unset_line fix
    out="$(jq -nc --arg c "$3" --arg w "$4" '{tool_name:"Bash",tool_input:{command:$c},cwd:$w}' \
      | env -u FF_DEV_TOOLKIT_SKIP -u GIT_DIR -u GIT_WORK_TREE GIT_CEILING_DIRECTORIES="$TMP" bash "$GI_HOOK" 2>/dev/null \
      | jq -r '.hookSpecificOutput.permissionDecisionReason // ""' 2>/dev/null)" || out=""
    line="$(printf '%s\n' "$out" | sed -n 's/.*user\.name=[^（]*（\([^）]*\)） \/ user\.email=[^（]*（\([^）]*\)）.*/\1|\2/p' | head -n 1)"
    for fix in "${line%%|*}" "${line#*|}"; do
      case "$fix" in
        *'コマンドの -c'*) got="$got:cmd" ;;
        file:*) got="$got:file" ;;
        *) got="$got:?" ;;
      esac
    done
    got="${got#:}"
    if [ "$got" != "$1" ]; then bad "guard-commit-identity: ${2} — 出どころの期待 ${1} / 実測 ${got}（${line}）"; return; fi
    # 設定ファイルの合成値を消す案内と「書き手は未特定」は、設定ファイルに合成値がある回にだけ当てはまる
    if [ "${5:-}" = no-unset ]; then unset_line=0; else unset_line=1; fi
    case "$unset_line:$out" in
      1:*'config --local --unset user.name'*'書き手は未特定'*) : ;;
      1:*) bad "guard-commit-identity: ${2} — 設定ファイルの値を消す案内が無い"; return ;;
      0:*'--unset'* | 0:*'書き手は未特定'*) bad "guard-commit-identity: ${2} — -c だけが原因なのに設定ファイルの値を消す案内がある"; return ;;
    esac
    # $6: 直し方の 1) に出るはずの文言（渡した回だけ見る）
    case "$out" in
      *"${6:-}"*) : ;;
      *) bad "guard-commit-identity: ${2} — 直し方に「${6}」が無い"; return ;;
    esac
    ok "guard-commit-identity: ${2}（出どころ ${1}）"
  }
  gi_n="$(git -C "$GI_FX" config --get user.name)" gi_e="$(git -C "$GI_FX" config --get user.email)"
  gi_reason file:file "理由文: 素の commit は設定ファイルを出どころに示す" 'git commit -m x' "$GI_FX"
  gi_reason cmd:cmd   "理由文: name と email を -c で渡した回はコマンドの -c を示す" "git -c user.name='$gi_n' -c user.email='$gi_e' commit -m x" "$GI_OK" no-unset '設定ファイルの identity は合成値ではない'
  gi_reason cmd:cmd   "理由文: 設定ファイルも -c も合成値の回は、両方を直させる" "git -c user.name='$gi_n' -c user.email='$gi_e' commit -m x" "$GI_FX" "" 'の合成値も外す'
  mkdir -p "$TMP/gi-none" && git init -q "$TMP/gi-none" || bad "guard-commit-identity: 名義の無い fixture の初期化に失敗"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    gi_reason cmd:cmd "理由文: 設定ファイルに名義が無い回は、-c を外すだけの案内にしない" "git -c user.name='$gi_n' -c user.email='$gi_e' commit -m x" "$TMP/gi-none" no-unset '外すだけでは commit できない'
  gi_reason file:cmd  "理由文: 合成 email だけを -c で渡した回は email だけがコマンドの -c" "git -c user.email='$gi_e' commit -m x" "$GI_OK" no-unset
  gi_reason cmd:file  "理由文: 合成 name だけを -c で渡した回は name だけがコマンドの -c" "git -c user.name='$gi_n' commit -m x" "$GI_OK" no-unset
  gi_reason cmd:file  "理由文: 実在の name を -c で渡しても設定ファイルの合成 email で止まる回は、消す案内を残す" 'git -c user.name=A commit -m x' "$GI_FX"
  gi_reason file:file "理由文: 前の区間の -c は後ろの素の commit の出どころにしない" 'git -c user.name=A -c user.email=a@b.c commit -m x; git commit -m y' "$GI_FX"
fi

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✗ claude-hooks-path verify: $FAIL 件失敗" >&2
  exit 1
fi
echo "✓ claude-hooks-path verify: 全 $PASS 件 pass"
FF_REACHED_END=1
