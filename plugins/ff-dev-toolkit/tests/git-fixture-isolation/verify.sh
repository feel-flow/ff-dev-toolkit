#!/usr/bin/env bash
#
# fixture 用 Git リポジトリの隔離初期化（tests/lib/git-fixture.sh）の回帰（Issue #1348 / #1368）。
#
# suite が `git init` した fixture へ `git -C "$dir" config user.*` で合成 identity
# を書く形は identity の値に依らず、GIT_DIR が export された環境や
# fixture が自前の .git を持たない状況で**呼び出し元リポジトリの .git/config** へ漏れ、
# 以後のコミット全部が合成名義になる（develop の knowledge 直 push 41 件で実測）。
# 本 suite は次を固定する:
#   1. lib を source すると GIT_DIR 系の環境変数が現在のシェルから消え、
#      GIT_CONFIG_GLOBAL / GIT_CONFIG_NOSYSTEM は残る
#   2. GIT_DIR が外側リポジトリを指していても、ヘルパーは fixture 自身へ identity を書き、
#      外側の設定・履歴を汚さない。NAME / EMAIL 引数で identity を差し替えられ、symlink を含む
#      DIR でも物理パス照合で通る
#   3. fixture の git dir が自分自身へ解決されないとき（外側の作業ツリー内で .git 不在、
#      linked worktree の gitfile）、ヘルパーは identity を書かずに非 0
#   4. tests/ 配下で user.name / user.email を直接 `git config` する箇所は lib と本 suite と
#      未移行 allowlist 以外に無く、allowlist の stale entry は赤。ヘルパー利用箇所は lib を
#      source している（-f ガードは verify.sh だけをコピーする selftest に限る）。
#      consumer 名簿との不一致は、名簿へ足す名前と名簿から消す名前を分けて名指しする。
#      既定 identity 文字列は lib と本 suite 以外に無い（静的照合）
#   5. shell・実行可能ファイル・fixtures 内の通常ファイルにシステム git 直書きが無い。
#      コメント行・Markdown・.probe 報告は除外。対象不在・空集合・読取器異常は赤。
#   6. 新規 fixture の初期ブランチは、利用者の init.defaultBranch が develop でも master。
#      ローカルへ init.defaultBranch は書かない。commit のあと develop を追加できる。
#      再初期化は既存の HEAD を変えず、ignored --initial-branch を出さない。
#      親シェルの GIT_CONFIG_GLOBAL は残す。
#   7. ヘルパーは新規・再初期化とも gc.auto=0 / maintenance.auto=false をローカルへ書く。
#      .git/objects/17 に object が 3 個ある状態で commit しても自動整理が始まらず、pack が
#      作られない。同じ手順で 2 つの設定だけを外した対照は pack が作られる（対照が作られない回は、
#      整理が起きる条件を作れていないので赤）。
#   （経路 1 の再現有無は git 版依存のため info 表示のみで、判定に含めない）
#
# 一時領域を使うが実 CLI・ネットワーク・課金は伴わない。
#
# 変異検出: 2026-09-28。実 tree の shell fixture へシステム git 直書きを注入すると
# 一時的に置いた git-path-mutant.sh:1 を名指しして rc=1、復元後 24/24 pass。scanner を return 0 へ変異すると
# 再導入 3 種・対象不在・空集合・読取器異常の 6 件が赤。PATH の実 git dir 除去変異は対象外:
# CLI 不在検査を守るため固定 PATH 維持を選択し、DEVELOPER_DIR 前置で検証する。
# 空振り検出: 対象不在・空集合・awk 読取器異常は rc=2。scanner を no-op にする変異でも赤（上記実測）。
# 空振り検出: 整理が起きる条件を作れない入力（しきい値を下げない設定・objects/17 が 2 個・2 設定を外さない対照）を与えると、3b の対照が赤になる（各 rc=1。2026-12-24 Linux / git 2.47.3 実測）。
# 変異検出（3b）: 2026-12-24 Linux / git 2.47.3。lib の gc.auto の行・maintenance.auto の行・その両方を外す変異、
# 値を 1 / true にする変異、それぞれの --replace-all を外す変異・--add に替える変異、commit のある既存リポジトリを飛ばす変異、解決先の確認より前に
# 書く変異は、いずれも rc=1。無変異は git 2.47.3 と 2.54.0 の両方で 40/40 pass。
#
# run-all-required: no — 一時領域が無い環境の skip を許容する（一時領域依存 suite の必須判断で名簿へ載せなかった側。必須へ昇格するなら REQUIRED_SUITES へ移す）

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
TESTS_DIR="$(cd "$SCRIPT_DIR/.." && pwd -P)"
LIB="$TESTS_DIR/lib/git-fixture.sh"
REAL_GIT="$(command -v git)"

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

echo "== fixture Git リポジトリの隔離初期化の回帰 =="

if [ ! -f "$LIB" ]; then
  echo "✗ lib が見つかりません: $LIB" >&2
  exit 1
fi

# mktemp の stderr を捨てない（理由は mbcs-guard-failclosed と同じ）。
if _ff_mktemp_out="$(mktemp -d 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TMP="$(cd "$_ff_mktemp_out" && pwd -P)"
else
  echo "○ skip: 一時ディレクトリを作成できない環境のためスキップ"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  FF_REACHED_END=1
  exit 0
fi
FF_REACHED_END=0
_ff_exit_guard() {
  _ff_rc=$?
  rm -rf "$TMP"
  if [ "$_ff_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ git-fixture-isolation: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_ff_rc"
}
trap _ff_exit_guard EXIT

# suite 自身が継承した GIT_DIR 等に無防備だと、最初の git init が呼び出し元を再初期化しうる。
# 各ケースは自分のサブシェルで export し直すので、親シェルはここで先に中和しておく。
# shellcheck source=../lib/git-fixture.sh
. "$LIB"

# 外側リポジトリ（汚染されてはいけない側）。identity は一切持たせない。
OUTER="$TMP/outer"
mkdir -p "$OUTER"
"$REAL_GIT" -C "$OUTER" init -q
# ヘルパーが書く設定（identity と自動整理の停止）の外側での読み取り。「キーが無い」(rc=1) だけを空として扱い、リポジトリを読めない
# (rc=128 等) は PROBE-ERROR を返して「無傷」判定を通さない（読めない外側を clean と誤読しない）。
outer_leaks() {
  local k rc out
  for k in user.email user.name gc.auto maintenance.auto; do
    rc=0
    out="$("$REAL_GIT" -C "$OUTER" config --local --get-all "$k" 2>&1)" || rc=$?
    case "$rc" in
      0) printf '%s\n' "$out" ;;
      1) ;;
      *) printf 'PROBE-ERROR(%s): %s\n' "$rc" "$out" ;;
    esac
  done
}

# ---- 1. source 時に GIT_DIR 系が現在のシェルから消える -------------------------
leftover="$(
  export GIT_DIR="$OUTER/.git" GIT_WORK_TREE="$OUTER" GIT_INDEX_FILE="$OUTER/.git/index" \
    GIT_COMMON_DIR="$OUTER/.git" GIT_OBJECT_DIRECTORY="$OUTER/.git/objects" \
    GIT_ALTERNATE_OBJECT_DIRECTORIES="$OUTER/.git/objects" GIT_CONFIG="$OUTER/.git/config" \
    GIT_CONFIG_PARAMETERS="'user.name=fixture'" GIT_CONFIG_COUNT=1 \
    GIT_CONFIG_KEY_0=user.email GIT_CONFIG_VALUE_0=fixture@example.invalid
  # shellcheck source=../lib/git-fixture.sh
  . "$LIB"
  printf '%s' "${GIT_DIR:-}${GIT_WORK_TREE:-}${GIT_INDEX_FILE:-}${GIT_COMMON_DIR:-}${GIT_OBJECT_DIRECTORY:-}${GIT_ALTERNATE_OBJECT_DIRECTORIES:-}${GIT_CONFIG:-}${GIT_CONFIG_PARAMETERS:-}${GIT_CONFIG_COUNT:-}${GIT_CONFIG_KEY_0:-}${GIT_CONFIG_VALUE_0:-}"
)"
if [ -z "$leftover" ]; then
  ok "lib の source で GIT_DIR / GIT_WORK_TREE / GIT_INDEX_FILE / GIT_COMMON_DIR / GIT_OBJECT_DIRECTORY / GIT_ALTERNATE_OBJECT_DIRECTORIES / GIT_CONFIG / GIT_CONFIG_PARAMETERS / GIT_CONFIG_COUNT / GIT_CONFIG_KEY_* / GIT_CONFIG_VALUE_* が現在のシェルから消える"
else
  bad "lib の source 後も GIT_DIR 系が残る: $leftover"
fi
# 意図して隔離に使う変数は触らない
kept="$(
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  # shellcheck source=../lib/git-fixture.sh
  . "$LIB"
  printf '%s|%s' "${GIT_CONFIG_GLOBAL:-}" "${GIT_CONFIG_NOSYSTEM:-}"
)"
if [ "$kept" = "/dev/null|1" ]; then
  ok "GIT_CONFIG_GLOBAL / GIT_CONFIG_NOSYSTEM（suite 側の隔離つまみ）は unset しない"
else
  bad "GIT_CONFIG_GLOBAL / GIT_CONFIG_NOSYSTEM まで消している: $kept"
fi

# ---- 2. GIT_DIR が外側を指していても外側を汚さない ----------------------------
# 経路の実在確認（情報）: lib 無しで同じ手順を踏むと外側へ漏れる git かどうか。
probe_outer="$TMP/probe-outer"
mkdir -p "$probe_outer"
"$REAL_GIT" -C "$probe_outer" init -q
(
  export GIT_DIR="$probe_outer/.git"
  cd "$probe_outer"
  "$REAL_GIT" init -q "$TMP/probe-fx" 2>/dev/null || true
  "$REAL_GIT" -C "$TMP/probe-fx" config user.email fixture@example.invalid 2>/dev/null || true
)
if [ "$("$REAL_GIT" -C "$probe_outer" config --local --get user.email 2>/dev/null || true)" = fixture@example.invalid ]; then
  echo "  ○ info: この git（$("$REAL_GIT" --version)）では GIT_DIR export 下の init+config が外側へ漏れる（Issue #1348 の経路 1 を再現）"
else
  echo "  ○ info: この git（$("$REAL_GIT" --version)）では GIT_DIR export 下の init+config が外側へ漏れない（経路 1 は再現せず。ヘルパーの保証は経路 2 と fail-closed で見る）"
fi

FX="$TMP/fx"
rc=0
(
  export GIT_DIR="$OUTER/.git" GIT_WORK_TREE="$OUTER"
  cd "$OUTER"
  # shellcheck source=../lib/git-fixture.sh
  . "$LIB"
  ff_git_fixture_init "$FX"
  "$REAL_GIT" -C "$FX" commit -q --allow-empty -m fixture
) >"$TMP/case2.log" 2>&1 || rc=$?
# 外側に HEAD が無いことは rc=1（unborn）で見る。128（リポジトリを読めない）を「無傷」に数えない
rc_head=0
"$REAL_GIT" -C "$OUTER" rev-parse --verify -q HEAD >/dev/null 2>&1 || rc_head=$?
if [ "$rc" -eq 0 ] && [ -d "$FX/.git" ] \
  && [ "$("$REAL_GIT" -C "$FX" config --local --get user.email)" = fixture@example.invalid ] \
  && [ "$("$REAL_GIT" -C "$FX" config --local --get user.name)" = fixture ] \
  && [ "$("$REAL_GIT" -C "$FX" log -1 --format='%ae')" = fixture@example.invalid ] \
  && [ -z "$(outer_leaks)" ] \
  && [ -d "$OUTER/.git" ] && [ "$rc_head" -eq 1 ]; then
  ok "GIT_DIR / GIT_WORK_TREE が外側を指していても、identity とコミットは fixture 自身へ入り、外側の設定・履歴は無傷"
else
  bad "GIT_DIR export 下で外側が汚れた、または fixture が作れない (rc=$rc, outer 設定='$(outer_leaks | tr '\n' ' ')')"
  sed 's/^/    | /' "$TMP/case2.log" >&2
fi

# 任意の identity を渡せる
FX2="$TMP/fx2"
rc=0
# shellcheck source=../lib/git-fixture.sh
( . "$LIB"; ff_git_fixture_init "$FX2" someone "someone@example.com" ) >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 0 ] \
  && [ "$("$REAL_GIT" -C "$FX2" config --local --get user.name)" = someone ] \
  && [ "$("$REAL_GIT" -C "$FX2" config --local --get user.email)" = someone@example.com ]; then
  ok "NAME / EMAIL 引数で identity を差し替えられる（既定は fixture / fixture@example.invalid）"
else
  bad "NAME / EMAIL 引数が効かない (rc=$rc)"
fi

# clone 済み work tree でも init し直して identity を書き、remote / HEAD は残す（#1368 の移行形）
SEED="$TMP/clone-seed"
CLONE="$TMP/clone-work"
rc=0
# shellcheck source=../lib/git-fixture.sh
( . "$LIB"; ff_git_fixture_init "$SEED" seed "seed@example.invalid" ) >/dev/null 2>&1 || rc=$?
"$REAL_GIT" -C "$SEED" commit -q --allow-empty -m seed
"$REAL_GIT" clone -q "$SEED" "$CLONE" 2>/dev/null
SEED_HEAD="$("$REAL_GIT" -C "$SEED" rev-parse HEAD)"
rc=0
# shellcheck source=../lib/git-fixture.sh
( . "$LIB"; ff_git_fixture_init "$CLONE" someone "someone@example.com" ) >"$TMP/case-clone.log" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] \
  && [ "$("$REAL_GIT" -C "$CLONE" config --local --get user.email)" = someone@example.com ] \
  && [ "$("$REAL_GIT" -C "$CLONE" config --local --get user.name)" = someone ] \
  && [ "$("$REAL_GIT" -C "$CLONE" rev-parse HEAD)" = "$SEED_HEAD" ] \
  && [ "$("$REAL_GIT" -C "$CLONE" remote get-url origin)" = "$SEED" ] \
  && [ -z "$(outer_leaks)" ]; then
  ok "clone 済み work tree でも identity を書き、remote と HEAD は残る"
else
  bad "clone 済み work tree で identity が入らない、または remote/HEAD が消えた (rc=$rc)"
  sed 's/^/    | /' "$TMP/case-clone.log" >&2
fi

# symlink を含む DIR（macOS の /tmp → /private/tmp、/var/folders → /private/var が既定）でも
# 物理パス同士の照合で通る。`pwd -P` を落とす退行は「正しい fixture を拒む」側に出る。
mkdir -p "$TMP/real"
ln -s "$TMP/real" "$TMP/link"
rc=0
# shellcheck source=../lib/git-fixture.sh
( . "$LIB"; ff_git_fixture_init "$TMP/link/fx" ) >"$TMP/case-symlink.log" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] && [ -d "$TMP/real/fx/.git" ] \
  && [ "$("$REAL_GIT" -C "$TMP/link/fx" config --local --get user.email)" = fixture@example.invalid ]; then
  ok "symlink を含む DIR でも fixture 自身へ解決され identity が入る（物理パス同士の照合）"
else
  bad "symlink を含む DIR で fixture を拒否した、または identity が入らない (rc=$rc)"
  sed 's/^/    | /' "$TMP/case-symlink.log" >&2
fi

# source 後に GIT_CONFIG / GIT_DIR が再 export されても、関数冒頭の再 unset で fixture 自身へ入る（経路 3）。
FX3="$TMP/fx3"
rc=0
# shellcheck source=../lib/git-fixture.sh
( . "$LIB"; export GIT_CONFIG="$OUTER/.git/config" GIT_DIR="$OUTER/.git"; ff_git_fixture_init "$FX3" ) >"$TMP/case-gitconfig.log" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] && [ -d "$FX3/.git" ] && [ -z "$(outer_leaks)" ] \
  && [ "$("$REAL_GIT" -C "$FX3" config --local --get user.email)" = fixture@example.invalid ]; then
  ok "source 後に GIT_CONFIG / GIT_DIR を再 export しても、関数内の再 unset で fixture 自身へ入り外側は無傷"
else
  bad "GIT_CONFIG / GIT_DIR 再 export 下で外側へ書いた、または fixture が作れない (rc=$rc, outer 設定='$(outer_leaks | tr '\n' ' ')')"
  sed 's/^/    | /' "$TMP/case-gitconfig.log" >&2
fi

# ---- 3. fixture の git dir が自分自身へ解決されなければ identity を書かない ------
# `git init` を握り潰す stub で「<dir> が外側の作業ツリー内で .git を持たない」状況を
# 作る（経路 2）。ヘルパーは非 0 で止まり、外側へは何も書かないこと。
STUB="$TMP/stub"
mkdir -p "$STUB"
cat >"$STUB/git" <<EOF
#!/usr/bin/env bash
# init（-C <dir> 形と素の形の両方）を no-op にし、他は実 git へ委譲する
if [ "\${1:-}" = -C ] && [ "\${3:-}" = init ]; then exit 0; fi
if [ "\${1:-}" = init ]; then exit 0; fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$STUB/git"
SUB="$OUTER/sub"
rc=0
# shellcheck source=../lib/git-fixture.sh
( PATH="$STUB:$PATH"; . "$LIB"; ff_git_fixture_init "$SUB" ) >"$TMP/case3.log" 2>&1 || rc=$?
if [ "$rc" -ne 0 ] && [ ! -e "$SUB/.git" ] && [ -z "$(outer_leaks)" ] \
  && grep -qF "identity は書かない）: $SUB → $OUTER/.git" "$TMP/case3.log"; then
  ok "git dir が外側（$OUTER/.git）へ解決されるとき、identity を書かずに非 0 で止まる（外側は無傷）"
else
  bad "解決先が外側でも identity を書いた、または非 0 にならない (rc=$rc, outer 設定='$(outer_leaks | tr '\n' ' ')')"
  sed 's/^/    | /' "$TMP/case3.log" >&2
fi

# linked worktree（.git が gitfile）を DIR に渡した場合も、config は共有 .git/config へ向くため拒む。
WT="$TMP/wt"
"$REAL_GIT" -C "$OUTER" -c user.name=seed -c user.email=seed@example.invalid commit -q --allow-empty -m seed
"$REAL_GIT" -C "$OUTER" worktree add -q "$WT" >/dev/null 2>&1
rc=0
# shellcheck source=../lib/git-fixture.sh
( . "$LIB"; ff_git_fixture_init "$WT" ) >"$TMP/case-wt.log" 2>&1 || rc=$?
if [ "$rc" -ne 0 ] && [ -z "$(outer_leaks)" ] && grep -q 'identity は書かない' "$TMP/case-wt.log"; then
  ok "linked worktree（gitfile）を DIR に渡すと identity を書かずに非 0（共有 .git/config へ漏らさない）"
else
  bad "linked worktree に identity を書いた、または非 0 にならない (rc=$rc, outer 設定='$(outer_leaks | tr '\n' ' ')')"
  sed 's/^/    | /' "$TMP/case-wt.log" >&2
fi
"$REAL_GIT" -C "$OUTER" worktree remove --force "$WT" >/dev/null 2>&1 || true

# git init 自体が失敗する分岐（stub が init で非 0）でも identity を書かず、分岐固有の文言で止まる。
STUB_FAIL="$TMP/stub-fail"
mkdir -p "$STUB_FAIL"
cat >"$STUB_FAIL/git" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = -C ] && [ "\${3:-}" = init ]; then exit 1; fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$STUB_FAIL/git"
FX4="$TMP/fx4"
rc=0
# shellcheck source=../lib/git-fixture.sh
( PATH="$STUB_FAIL:$PATH"; . "$LIB"; ff_git_fixture_init "$FX4" ) >"$TMP/case-initfail.log" 2>&1 || rc=$?
if [ "$rc" -ne 0 ] && [ ! -e "$FX4/.git" ] && grep -qF 'git init に失敗（identity は書かない）' "$TMP/case-initfail.log"; then
  ok "git init が失敗したときも identity を書かず、分岐固有の文言で非 0"
else
  bad "git init 失敗分岐が識別できない、または identity を書いた (rc=$rc)"
  sed 's/^/    | /' "$TMP/case-initfail.log" >&2
fi

# 利用者の init.defaultBranch=develop でも、新規 fixture は master から始まり、
# commit 後に develop を作れる。設定はサブシェルだけに置き、親へ漏らさない。
DEV_CFG="$TMP/default-branch.gitconfig"
printf '[init]\n\tdefaultBranch = develop\n' >"$DEV_CFG"
parent_global="${GIT_CONFIG_GLOBAL-}"
FXD="$TMP/fx-default-branch"
rc=0
(
  export GIT_CONFIG_GLOBAL="$DEV_CFG" GIT_CONFIG_NOSYSTEM=1
  # shellcheck source=../lib/git-fixture.sh
  . "$LIB"
  ff_git_fixture_init "$FXD"
  "$REAL_GIT" -C "$FXD" commit -q --allow-empty -m init
  "$REAL_GIT" -C "$FXD" branch develop
) >"$TMP/case-default-branch.log" 2>&1 || rc=$?
default_rc=0
if [ -d "$FXD/.git" ]; then
  "$REAL_GIT" -C "$FXD" config --local --get init.defaultBranch >/dev/null 2>&1 || default_rc=$?
fi
if [ "$rc" -eq 0 ] && [ -d "$FXD/.git" ] \
  && [ "$("$REAL_GIT" -C "$FXD" symbolic-ref --short HEAD)" = master ] \
  && [ "$default_rc" -eq 1 ] \
  && "$REAL_GIT" -C "$FXD" show-ref --verify --quiet refs/heads/develop \
  && ! grep -qF 'ignored --initial-branch' "$TMP/case-default-branch.log" \
  && [ "${GIT_CONFIG_GLOBAL-}" = "$parent_global" ] \
  && [ -z "$(outer_leaks)" ]; then
  ok "init.defaultBranch=develop でも新規 fixture は master のまま develop を追加でき、親の GIT_CONFIG_GLOBAL は漏れない"
else
  bad "初期ブランチが利用者設定に従った、または develop を追加できない (rc=${rc}, default_rc=${default_rc})"
  sed 's/^/    | /' "$TMP/case-default-branch.log" >&2
fi

# 再初期化は -b を付けない。develop へ改名した HEAD と、警告の有無を固定する。
FXR="$TMP/fx-reinit-branch"
rc=0
(
  export GIT_CONFIG_GLOBAL="$DEV_CFG" GIT_CONFIG_NOSYSTEM=1
  # shellcheck source=../lib/git-fixture.sh
  . "$LIB"
  ff_git_fixture_init "$FXR" first "first@example.invalid"
  "$REAL_GIT" -C "$FXR" commit -q --allow-empty -m init
  "$REAL_GIT" -C "$FXR" branch -M develop
  ff_git_fixture_init "$FXR" second "second@example.invalid"
) >"$TMP/case-reinit-branch.log" 2>&1 || rc=$?
re_default_rc=0
if [ -d "$FXR/.git" ]; then
  "$REAL_GIT" -C "$FXR" config --local --get init.defaultBranch >/dev/null 2>&1 || re_default_rc=$?
fi
if [ "$rc" -eq 0 ] && [ -d "$FXR/.git" ] \
  && [ "$("$REAL_GIT" -C "$FXR" symbolic-ref --short HEAD)" = develop ] \
  && [ "$("$REAL_GIT" -C "$FXR" config --local --get user.email)" = second@example.invalid ] \
  && [ "$("$REAL_GIT" -C "$FXR" config --local --get user.name)" = second ] \
  && [ "$re_default_rc" -eq 1 ] \
  && ! "$REAL_GIT" -C "$FXR" show-ref --verify --quiet refs/heads/master \
  && ! grep -qF 'ignored --initial-branch' "$TMP/case-reinit-branch.log" \
  && [ "${GIT_CONFIG_GLOBAL-}" = "$parent_global" ]; then
  ok "再初期化は develop の HEAD を残し、ignored --initial-branch を出さない"
else
  bad "再初期化が HEAD を変えた、または警告を出した (rc=${rc}, re_default_rc=${re_default_rc})"
  sed 's/^/    | /' "$TMP/case-reinit-branch.log" >&2
fi

# ---- 3b. 自動整理（gc / maintenance）を止める ----------------------------------
# commit などの直後に git が裏で object をまとめ直すと、fixture を写す cp -R / git clone が
# 消えた object を読んで落ちる（Issue `#3382`）。設定の値と、整理が起きる条件での挙動の両方を見る。
maintenance_off() { # <repo>: 2 つの設定がローカルに 1 値ずつ入っているか
  [ "$("$REAL_GIT" -C "$1" config --local --get-all gc.auto 2>/dev/null)" = 0 ] \
    && [ "$("$REAL_GIT" -C "$1" config --local --get-all maintenance.auto 2>/dev/null)" = false ]
}
maintenance_values() { # <repo>: 失敗時の表示用
  printf 'gc.auto=%s maintenance.auto=%s' \
    "$("$REAL_GIT" -C "$1" config --local --get-all gc.auto 2>&1 | tr '\n' ' ')" \
    "$("$REAL_GIT" -C "$1" config --local --get-all maintenance.auto 2>&1 | tr '\n' ' ')"
}
if maintenance_off "$FX"; then
  ok "新規 fixture のローカル設定に gc.auto=0 / maintenance.auto=false が入る"
else
  bad "新規 fixture で自動整理が止まっていない（$(maintenance_values "$FX")）"
fi

# 既に .git があるディレクトリ。先に逆の値を 2 つずつ入れておき、1 値へ置き換わることを見る
# （素の `git config` は複数値の上書きを拒んで非 0 になり、追記は 3 値になる）。
FXM="$TMP/fx-existing"
mkdir -p "$FXM"
"$REAL_GIT" -C "$FXM" init -q
for _ in 1 2; do
  "$REAL_GIT" -C "$FXM" config --local --add gc.auto 1
  "$REAL_GIT" -C "$FXM" config --local --add maintenance.auto true
done
rc=0
# shellcheck source=../lib/git-fixture.sh
( . "$LIB"; ff_git_fixture_init "$FXM" ) >"$TMP/case-existing.log" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] && maintenance_off "$FXM" && maintenance_off "$CLONE"; then
  ok "既に .git があるディレクトリ（逆の値が 2 つずつ入ったもの・clone 済み）でも同じ 2 設定が 1 値で入る"
else
  bad "既に .git があるディレクトリで自動整理が止まっていない (rc=${rc}, 既存: $(maintenance_values "$FXM") / clone: $(maintenance_values "$CLONE"))"
  sed 's/^/    | /' "$TMP/case-existing.log" >&2
fi

# 整理が始まる個数は git の版で違う（2.54 の既定は 2 個、2.47 の既定は 28 個）。どの版でも 3 個で
# 始まるよう利用者側の設定でしきい値を下げ、裏へ回さず commit の中で終わらせて待ち時間を無くす。
GC_CFG="$TMP/low-threshold.gitconfig"
printf '%s\n' '[gc]' '	auto = 1' '	autoDetach = false' \
  '[maintenance]' '	autoDetach = false' '[maintenance "geometric-repack"]' '	auto = 1' >"$GC_CFG"
# blob の SHA-1 が 17 で始まる中身（末尾改行つき）。個数は commit の前に実物で確かめる。
GC_BLOBS="gc-probe-63 gc-probe-560 gc-probe-677"
# auto_maintenance_case <dir> <keep|drop>: ヘルパーで作り、drop なら 2 設定だけを外して commit する。
# <dir>.n17 に commit 前の objects/17 の個数、<dir>.packs に commit 後の pack の個数を書く。
auto_maintenance_case() (
  dir="$1"
  export GIT_CONFIG_GLOBAL="$GC_CFG" GIT_CONFIG_NOSYSTEM=1 GIT_DEFAULT_HASH=sha1
  # shellcheck source=../lib/git-fixture.sh
  . "$LIB"
  ff_git_fixture_init "$dir" || exit 1
  if [ "$2" = drop ]; then
    # 設定が元から無い回（rc=5）も対照としては同じ状態なので通す
    for k in gc.auto maintenance.auto; do
      krc=0
      "$REAL_GIT" -C "$dir" config --local --unset-all "$k" || krc=$?
      case "$krc" in 0|5) ;; *) exit 1 ;; esac
    done
  fi
  for c in $GC_BLOBS; do
    printf '%s\n' "$c" >"$dir/$c" || exit 1
  done
  "$REAL_GIT" -C "$dir" add -A || exit 1
  find "$dir/.git/objects/17" -type f | wc -l | tr -d ' ' >"$dir.n17" || exit 1
  "$REAL_GIT" -C "$dir" commit -q -m probe || exit 1
  find "$dir/.git/objects/pack" -type f -name '*.pack' | wc -l | tr -d ' ' >"$dir.packs" || exit 1
)
gc_ctl_rc=0
auto_maintenance_case "$TMP/gc-control" drop >"$TMP/case-gc-control.log" 2>&1 || gc_ctl_rc=$?
gc_ctl_n17="$(cat "$TMP/gc-control.n17" 2>/dev/null || echo 読取不能)"
gc_ctl_packs="$(cat "$TMP/gc-control.packs" 2>/dev/null || echo 読取不能)"
if [ "$gc_ctl_rc" -eq 0 ] && [ "$gc_ctl_n17" = 3 ] && [ "$gc_ctl_packs" -ge 1 ] 2>/dev/null; then
  ok "対照: 2 設定だけを外すと、objects/17 に 3 個ある commit で自動整理が始まり pack ができる"
else
  bad "対照で自動整理が始まらない（次の検査が空振りになる。rc=${gc_ctl_rc}, objects/17=${gc_ctl_n17}, pack=${gc_ctl_packs}）"
  sed 's/^/    | /' "$TMP/case-gc-control.log" >&2
fi
gc_fx_rc=0
auto_maintenance_case "$TMP/gc-fixture" keep >"$TMP/case-gc-fixture.log" 2>&1 || gc_fx_rc=$?
gc_fx_n17="$(cat "$TMP/gc-fixture.n17" 2>/dev/null || echo 読取不能)"
gc_fx_packs="$(cat "$TMP/gc-fixture.packs" 2>/dev/null || echo 読取不能)"
if [ "$gc_fx_rc" -eq 0 ] && [ "$gc_fx_n17" = 3 ] && [ "$gc_fx_packs" = 0 ]; then
  ok "objects/17 に 3 個ある状態で commit しても自動整理が始まらず、pack が作られない"
else
  bad "fixture で自動整理が始まった、または条件を作れない（rc=${gc_fx_rc}, objects/17=${gc_fx_n17}, pack=${gc_fx_packs}）"
  sed 's/^/    | /' "$TMP/case-gc-fixture.log" >&2
fi

# ---- 4. 静的照合: identity 非依存。未移行は allowlist のみ。stale allowlist は赤 ----
# grep の rc は 0/1 だけを結果として受け、2 以上（走査不能）は fail-closed にする。
# パイプ終端で rc が隠れないよう、走査結果はファイルへ受けて $? を直接読む（除外は後段で行う）。
CFG_RE='git([[:space:]]+-C[[:space:]]+\S+)?[[:space:]]+config([[:space:]]+--local)?[[:space:]]+user\.(name|email)'
# 未移行ファイル（TESTS_DIR 相対、1 行 1 path）。移行したら消す。空が完成形。
# ここに書いてあるのにヒットしない entry は stale として赤（単調縮小の強制）。
allowlist=""

scan_rc=0
grep -rlE "$CFG_RE" "$TESTS_DIR" --include='*.sh' \
  >"$TMP/direct.raw" 2>&1 || scan_rc=$?
if [ "$scan_rc" -ge 2 ]; then
  bad "静的照合の grep が rc=$scan_rc で失敗（走査不能。fail-closed）: $(cat "$TMP/direct.raw")"
else
  grep -v -F "$LIB" "$TMP/direct.raw" | grep -v -F "$SCRIPT_DIR/" | sed "s#^$TESTS_DIR/##" | sed '/^$/d' | LC_ALL=C sort -u >"$TMP/hits.txt" || true
  printf '%s\n' "$allowlist" | sed '/^$/d' | LC_ALL=C sort -u >"$TMP/allow.txt"
  LC_ALL=C comm -23 "$TMP/hits.txt" "$TMP/allow.txt" >"$TMP/unmigrated.txt" || true
  LC_ALL=C comm -13 "$TMP/hits.txt" "$TMP/allow.txt" >"$TMP/stale.txt" || true
  unmigrated="$(cat "$TMP/unmigrated.txt")"
  stale="$(cat "$TMP/stale.txt")"
  allow_n="$(grep -c . "$TMP/allow.txt" || true)"
  if [ -n "$unmigrated" ] || [ -n "$stale" ]; then
    [ -n "$unmigrated" ] && {
      bad "user.name / user.email を直接 git config している（ff_git_fixture_init を使うか allowlist へ）:"
      sed 's/^/      /' "$TMP/unmigrated.txt" >&2
    }
    [ -n "$stale" ] && {
      bad "allowlist にヒットしない stale entry がある（移行済みなら消す）:"
      sed 's/^/      /' "$TMP/stale.txt" >&2
    }
  elif [ "$allow_n" -eq 0 ]; then
    ok "tests/ 配下に user.name / user.email を直接 git config する箇所が lib と本 suite 以外に無い"
  else
    ok "tests/ 配下の直接 git config user.* は allowlist ${allow_n} 件に限る（lib / 本 suite 以外）"
  fi
fi

# 走査契約そのもの（live tree は移行済みなので、temp tree で検出漏れと stale を固定する）
SCAN_TREE="$TMP/scan-tree"
mkdir -p "$SCAN_TREE/lib" "$SCAN_TREE/evil" "$SCAN_TREE/git-fixture-isolation"
printf '%s\n' 'git -C "$abs" config --local user.name "$name"' >"$SCAN_TREE/lib/git-fixture.sh"
printf '%s\n' 'git config user.email test@example.com' >"$SCAN_TREE/evil/verify.sh"
printf '%s\n' '# isolation' >"$SCAN_TREE/git-fixture-isolation/verify.sh"
scan_rc=0
grep -rlE "$CFG_RE" "$SCAN_TREE" --include='*.sh' >"$TMP/scan.raw" 2>&1 || scan_rc=$?
grep -v -F "$SCAN_TREE/lib/git-fixture.sh" "$TMP/scan.raw" | grep -v -F "$SCAN_TREE/git-fixture-isolation/" \
  | sed "s#^$SCAN_TREE/##" | sed '/^$/d' | LC_ALL=C sort -u >"$TMP/scan-hits.txt" || true
if [ "$scan_rc" -lt 2 ] && [ "$(cat "$TMP/scan-hits.txt")" = "evil/verify.sh" ]; then
  ok "静的照合は fixture 以外の identity（test@example.com）も未移行として拾う"
else
  bad "静的照合が fixture 以外の identity を見逃す (rc=$scan_rc, hits='$(tr '\n' ' ' <"$TMP/scan-hits.txt")')"
fi
: >"$TMP/scan-allow-empty.txt"
printf '%s\n' "gone/verify.sh" >"$TMP/scan-allow-stale.txt"
LC_ALL=C comm -13 "$TMP/scan-hits.txt" "$TMP/scan-allow-empty.txt" >"$TMP/scan-stale-empty.txt" || true
LC_ALL=C comm -13 "$TMP/scan-hits.txt" "$TMP/scan-allow-stale.txt" >"$TMP/scan-stale.txt" || true
if [ ! -s "$TMP/scan-stale-empty.txt" ] && [ "$(cat "$TMP/scan-stale.txt")" = "gone/verify.sh" ]; then
  ok "allowlist が空なら stale は出ず、ヒットしない entry は stale として赤になる"
else
  bad "allowlist の stale 判定が空と非空で区別できない"
fi

# consumer 名簿（期待）と実体の差分を、足りない名前と余計な名前に分ける。名簿全体を 2 回
# 並べる出力では、どれが漏れたかを目で探す必要があった（OBS-237）。
# roster_diff <期待> <実体> <prefix>: <prefix>.add（実体にだけある = 名簿へ足す）と
# <prefix>.del（名簿にだけある = 名簿から消す）を書く。一致 0 / 差分あり 1 / 照合不能 2。
roster_diff() {
  printf '%s\n' "$1" | sed '/^$/d' | LC_ALL=C sort >"$3.expected" || return 2
  printf '%s\n' "$2" | sed '/^$/d' | LC_ALL=C sort >"$3.actual" || return 2
  LC_ALL=C comm -13 "$3.expected" "$3.actual" >"$3.add" || return 2
  LC_ALL=C comm -23 "$3.expected" "$3.actual" >"$3.del" || return 2
  if [ -s "$3.add" ] || [ -s "$3.del" ]; then
    return 1
  fi
  return 0
}
report_roster_diff() { # <prefix>
  if [ -s "$1.add" ]; then
    bad "ff_git_fixture_init を使うのに consumer 名簿に無い（本 suite の expected_users へ足す）:"
    sed 's/^/      /' "$1.add" >&2
  fi
  if [ -s "$1.del" ]; then
    bad "consumer 名簿にあるが ff_git_fixture_init を使っていない（expected_users から消す）:"
    sed 's/^/      /' "$1.del" >&2
  fi
}

# 差分の報告形そのもの（live tree は名簿一致なので、temp の名簿で固定する）
rd_rc=0
roster_diff "$(printf '%s\n' a/verify.sh b/verify.sh)" "$(printf '%s\n' c/cases.sh b/verify.sh)" \
  "$TMP/rd-diff" || rd_rc=$?
if [ "$rd_rc" -eq 1 ] && [ "$(cat "$TMP/rd-diff.add")" = "c/cases.sh" ] \
  && [ "$(cat "$TMP/rd-diff.del")" = "a/verify.sh" ]; then
  ok "名簿不一致は足りない名前（c/cases.sh）と余計な名前（a/verify.sh）だけを分けて出す"
else
  bad "名簿差分の切り分けが崩れている (rc=${rd_rc}, add='$(tr '\n' ' ' <"$TMP/rd-diff.add")', del='$(tr '\n' ' ' <"$TMP/rd-diff.del")')"
fi
rd_rc=0
roster_diff "$(printf '%s\n' b/verify.sh a/verify.sh)" "$(printf '%s\n' a/verify.sh b/verify.sh)" \
  "$TMP/rd-same" || rd_rc=$?
if [ "$rd_rc" -eq 0 ] && [ ! -s "$TMP/rd-same.add" ] && [ ! -s "$TMP/rd-same.del" ]; then
  ok "名簿と実体の並び順だけが違うときは一致として扱う"
else
  bad "並び順だけの違いを名簿不一致にした (rc=${rd_rc})"
fi

# 移行済みの利用箇所（ヘルパーは既定 identity を持つため、fixture 文字列ではなく呼び出しで数える）
users="$(grep -rlF 'ff_git_fixture_init' "$TESTS_DIR" --include='*.sh' 2>/dev/null \
  | grep -v -F "$LIB" | grep -v -F "$SCRIPT_DIR/" | grep -v -F "$TESTS_DIR/run-all.sh" || true)"
if [ -z "$users" ]; then
  bad "ff_git_fixture_init を使う suite が 1 件も見つからない（走査の空振り。fail-closed）"
else
  missing=""
  src_re='^[[:space:]]*(\.|source)[[:space:]]+.*lib/git-fixture\.sh'
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    # lib の source は同ファイルか、同ディレクトリの verify.sh（cases ファイルを source する親）
    # lint 用の source= 指示コメント行では満たさない（実際の . / source 行だけ）。cases ファイルは
    # 同階層または 1 つ上の verify.sh（cases を source する親）でよい
    if ! grep -qE "$src_re" "$f" && ! grep -qE "$src_re" "$(dirname "$f")/verify.sh" 2>/dev/null \
      && ! grep -qE "$src_re" "$(dirname "$(dirname "$f")")/verify.sh" 2>/dev/null; then
      missing="$missing $f"
    fi
  done <<EOF
$users
EOF
  # consumer 名簿を件数 + ファイル名で pin する（1 件でも raw init + config へ戻れば赤。
  # 移行を増やしたらこの名簿も更新する）
  expected_users="ace-curate-commit/verify.sh
ace-pending/verify.sh
adapter-argv-limit/verify.sh
adapter-base-ref-freshness/verify.sh
adapter-model-args/verify.sh
adapter-prompt-guard/verify.sh
adapter-prompt-utf8/verify.sh
antigravity-hooks-sync/verify.sh
antigravity-plugins-sync/verify.sh
changelog-fragments/cases/attribution.sh
changelog-fragments/cases/footer.sh
changelog-fragments/cases/identity.sh
changelog-fragments/cases/parallel-branches.sh
changelog-public-tags-selftest/verify.sh
check-agents-md/verify.sh
claude-hooks-path/verify.sh
clean-gate/verify.sh
codex-hooks-manifest/verify.sh
decision-tree/verify.sh
docs-gates-runtime/ci-example-cases.sh
effort-contract/verify.sh
env-branch-contract/verify.sh
finish/merge-delete-cases.sh
finish/verify.sh
github-input-precheck/verify.sh
grok-hooks-sync/verify.sh
guard-branch-name/verify.sh
guard-checkout-restore/verify.sh
guard-default-branch-commit/verify.sh
guard-exit-code/git-write-chain.sh
guard-gate-in-flight/verify.sh
guard-issue-collision/verify.sh
guard-merge-wrapper/hook-gh-stall-cases.sh
guard-merge-wrapper/verify.sh
guard-review-in-flight/cases/lock-and-lanes.sh
guard-review-in-flight/lane-private-cases.sh
guard-review-in-flight/verify.sh
knowledge-delivery/verify.sh
knowledge-lookup/root-stop-guide.sh
knowledge-lookup/scale.sh
knowledge-lookup/verify.sh
l4-declarations/fixtures/lib.sh
markdownlint-selftest/verify.sh
mbcs-guard-failclosed/verify.sh
merge-cleanup/agent-branches.sh
merge-cleanup/cases/cwd-and-dry-run.sh
merge-cleanup/cases/fixtures.sh
merge-cleanup/cases/uncommitted-guard.sh
merge-cleanup/detached-caller.sh
merge-cleanup/main-caller.sh
merge-cleanup/gone-ancestor.sh
merge-cleanup/long-paths.sh
merge-cleanup/network-stall.sh
merge-cleanup/verify.sh
merge-cleanup/windows-junctions.sh
multi-agent-critical-marker/merged-shelve-cases.sh
multi-agent-critical-marker/verify.sh
multi-agent-host-delegation/completed-lane-cases.sh
multi-agent-host-delegation/entity-guard-cases.sh
multi-agent-host-delegation/verify.sh
multi-agent-ignore-paths/verify.sh
multi-agent-lane-precheck/verify.sh
multi-agent-load-gate/verify.sh
multi-agent-plan/verify.sh
multi-agent-resume/verify.sh
multi-agent-review-banner/verify.sh
multi-agent-revision-guard/verify.sh
multi-agent-serialization/verify.sh
multi-agent-skip-poisoned-cli/verify.sh
multi-agent-stale-outputs/passing-place-cases.sh
multi-agent-stale-outputs/review-lane-cases.sh
multi-agent-stale-outputs/verify.sh
multi-agent-timeout/verify.sh
mutation-harness/verify.sh
precommit-exec-bit/verify.sh
precommit-selftest-pairs/verify.sh
precommit-suites/verify.sh
release-required-selftest/verify.sh
review-ac-context/verify.sh
review-capture-fail-loud/verify.sh
review-diff-scope/verify.sh
review-wrapper-shim/base-ref-diff-guard-cases.sh
review-wrapper-shim/codex-absent-real-orchestrator-cases.sh
review-wrapper-shim/recovery-mode-cases.sh
reviewer-pair/verify.sh
run-all-rerun-red/verify.sh
run-all-startup-load/verify.sh
secret-scan/verify.sh
security-review-gate/verify.sh
shared-version-convergence/cases/adr-collision.sh
shared-version-convergence/cases/base-guard-fetch-stderr.sh
shared-version-convergence/cases/claim-helper-failures.sh
shared-version-convergence/cases/claim-root.sh
shared-version-convergence/cases/curate-plans-guard.sh
shared-version-convergence/cases/merge-races.sh
shared-version-convergence/verify.sh
stop-block-contract/verify.sh
stop-reason-evidence/verify.sh
sweep-merged-branches/verify.sh
sync-forbidden-patterns/verify.sh
sync-sha-contract/changelog-fragment-runtime.sh
sync-sha-contract/footer-reuse-runtime.sh
sync-sha-contract/in-flight-runtime.sh
sync-sha-contract/release-runtime.sh
sync-sha-contract/reuse-runtime.sh
sync-sha-contract/src-sha-runtime.sh
update-check/verify.sh
warn-missing-ff-effort/verify.sh
workflow-doctor/verify.sh"
  actual_users="$(printf '%s\n' "$users" | sed "s#^$TESTS_DIR/##")"
  expected_count="$(printf '%s\n' "$expected_users" | grep -c .)"
  roster_rc=0
  roster_diff "$expected_users" "$actual_users" "$TMP/roster" || roster_rc=$?
  if [ "$roster_rc" -eq 1 ]; then
    report_roster_diff "$TMP/roster"
  elif [ "$roster_rc" -ne 0 ]; then
    bad "consumer 名簿と実体を照合できない（rc=${roster_rc}。fail-closed）"
  fi
  if [ -n "$missing" ]; then
    bad "ff_git_fixture_init を使うが lib を source していない:$missing"
  elif [ "$roster_rc" -eq 0 ]; then
    ok "ff_git_fixture_init を使う ${expected_count} ファイル（名簿一致）すべてが lib を source している"
  fi
  # -f ガードは verify.sh だけをコピーする selftest に限る。必須 suite が optional source
  # だと GIT_DIR 継承下で raw git init が外側を汚してから command not found になる。
  guarded="$(grep -rlE 'if \[ -f .*lib/git-fixture\.sh' "$TESTS_DIR" --include='*.sh' 2>/dev/null \
    | grep -v -F "$LIB" | grep -v -F "$SCRIPT_DIR/" || true)"
  expected_guard="release-required-selftest/verify.sh
sync-forbidden-patterns/verify.sh"
  actual_guard="$(printf '%s\n' "$guarded" | sed "s#^$TESTS_DIR/##" | sed '/^$/d' | sort)"
  if [ "$actual_guard" != "$expected_guard" ]; then
    bad "git-fixture.sh の -f source ガードが copy-only selftest 2 件以外にある（期待: $(printf '%s' "$expected_guard" | tr '\n' ' ')/ 実体: $(printf '%s' "$actual_guard" | tr '\n' ' '))"
  else
    ok "git-fixture.sh の -f source ガードは verify.sh だけをコピーする 2 suite に限る"
  fi
fi
# 移行前の形（fixture を自前で git init → config）が残っていないこと。fixture identity の
# 文字列そのものは lib の既定値へ寄せたので、tests/ の他の場所に現れないはず。
scan_rc=0
grep -rlF 'fixture@example.invalid' "$TESTS_DIR" --include='*.sh' >"$TMP/stray.raw" 2>&1 || scan_rc=$?
stray="$(grep -v -F "$LIB" "$TMP/stray.raw" | grep -v -F "$SCRIPT_DIR/" || true)"
if [ "$scan_rc" -ge 2 ]; then
  bad "静的照合の grep が rc=$scan_rc で失敗（走査不能。fail-closed）: $(cat "$TMP/stray.raw")"
elif [ -z "$stray" ]; then
  ok "fixture identity の文字列は lib と本 suite 以外に無い"
else
  bad "fixture identity を lib 以外で直書きしている（ff_git_fixture_init の既定値を使うこと）:"
  printf '      %s\n' "$stray" >&2
fi

# ---- 5. fixture がシステム git の絶対パスへ戻る退行を止める --------
# 禁止文字列は分割して生成する。検査自身も走査し、自己除外の穴を作らない。
scan_system_git() {
  local root="$1" file count=0 failed=0 rc
  local forbidden='/usr/bin/'
  forbidden="${forbidden}git"
  if [ ! -d "$root" ]; then
    echo "git-path: 対象不在: $root" >&2
    return 2
  fi
  # find の失敗を process substitution や pipeline へ隠さない。
  if ! find "$root" -name .probe -type d -prune -o -type f -print0 >"$TMP/git-path-files"; then
    echo "git-path: 走査不能: $root" >&2
    return 2
  fi
  while IFS= read -r -d '' file; do
    case "$file" in *.md) continue ;; esac
    case "$file" in
      *.sh|*/fixtures/*) ;;
      *) [ -x "$file" ] || continue ;;
    esac
    count=$((count + 1))
    if [ ! -r "$file" ]; then
      echo "git-path: 読み取り不能: $file" >&2
      return 2
    fi
    rc=0
    awk -v needle="$forbidden" '
      /^[[:space:]]*#/ { next }
      index($0, needle) { print FILENAME ":" FNR ": git-path: システム git 直書き"; bad=1 }
      END { if (bad) exit 1 }
    ' "$file" || rc=$?
    case "$rc" in
      0) ;;
      1) failed=1 ;;
      *) echo "git-path: 読み取り検査不能: $file (rc=$rc)" >&2; return 2 ;;
    esac
  done <"$TMP/git-path-files"
  if [ "$count" -eq 0 ]; then
    echo "git-path: 対象集合が空: $root" >&2
    return 2
  fi
  return "$failed"
}
if scan_system_git "$TESTS_DIR" >"$TMP/git-path-live.log" 2>&1; then
  ok "tests/ の実行コードにシステム git 直書きがない"
else
  bad "tests/ のシステム git 直書き検査が失敗"
  cat "$TMP/git-path-live.log" >&2
fi

GIT_SCAN_TREE="$TMP/git-path-tree"
mkdir -p "$GIT_SCAN_TREE/fixtures/bin" "$GIT_SCAN_TREE/.probe"
for kind in shell executable fixture; do
  case "$kind" in
    shell) probe="$GIT_SCAN_TREE/verify.sh" ;;
    executable) probe="$GIT_SCAN_TREE/runner" ;;
    fixture) probe="$GIT_SCAN_TREE/fixtures/bin/git" ;;
  esac
  printf 'exec /usr/bin/%s "$@"\n' git >"$probe"
  [ "$kind" != executable ] || chmod +x "$probe"
  rc=0
  scan_system_git "$GIT_SCAN_TREE" >"$TMP/git-path-mutation.log" 2>&1 || rc=$?
  if [ "$rc" -eq 1 ] && grep -qF "$probe:1: git-path:" "$TMP/git-path-mutation.log"; then
    ok "システム git 再導入変異を検出: $kind"
  else
    bad "システム git 再導入変異を見逃した: $kind (rc=$rc)"
  fi
  rm "$probe"
done
printf '# /usr/bin/%s はコメント\nexec git "$@"\n' git >"$GIT_SCAN_TREE/verify.sh"
printf '/usr/bin/%s\n' git >"$GIT_SCAN_TREE/README.md"
printf 'exec /usr/bin/%s "$@"\n' git >"$GIT_SCAN_TREE/.probe/report.sh"
if scan_system_git "$GIT_SCAN_TREE"; then
  ok "復元後は緑、コメント行・Markdown・.probe 報告文は偽陽性なし"
else
  bad "復元後またはコメント・報告文で偽陽性"
fi
for kind in missing empty; do
  scan_root="$TMP/git-path-$kind"
  [ "$kind" != empty ] || mkdir -p "$scan_root"
  rc=0
  scan_system_git "$scan_root" >"$TMP/git-path-absent.log" 2>&1 || rc=$?
  if [ "$rc" -eq 2 ]; then
    ok "git-path 対象の $kind は検査不能で赤"
  else
    bad "git-path 対象の $kind が赤にならない (rc=$rc)"
  fi
done
# 権限を越える実行者でも決定的に読取器の異常終了を再現する。
rc=0
( awk() { return 2; }; scan_system_git "$GIT_SCAN_TREE" ) >"$TMP/git-path-read.log" 2>&1 || rc=$?
if [ "$rc" -eq 2 ] && grep -q '読み取り検査不能' "$TMP/git-path-read.log"; then
  ok "読取器の異常終了は検査不能で赤"
else
  bad "読取器の異常終了を緑へ倒した (rc=$rc)"
fi

# /pre-commit-check 種別 F の判定器: staged の *.sh が consumer に触れた回だけ本 suite を回す。
# 名簿漏れは全件ゲート 1 周の末尾でしか見つからなかったので、commit 前に起動するかを固定する（OBS-237）。
PCF_LIB="$TESTS_DIR/lib/precommit-git-fixture.sh"
PCF="$TMP/pcf"
PCF_T="plugins/ff-dev-toolkit/tests"
pcf_scan() { # <log> [stub]: rc を返す
  local rc=0
  ( . "$PCF_LIB"
    case "${2:-}" in
      unreadable) git() { if [ "${3:-}" = cat-file ]; then return 128; fi; command git "$@"; } ;;
      head-missing) git() { if [ "${3:-}" = cat-file ] && [ "${4:-}" = -e ]; then return 128; fi; command git "$@"; } ;;
      glob-pathspecs) export GIT_GLOB_PATHSPECS=1 ;;
    esac
    git_fixture_consumer_scan "$PCF" ) >"$1" 2>&1 || rc=$?
  return "$rc"
}
pcf_reset() {
  git -C "$PCF" reset -q --hard HEAD && git -C "$PCF" clean -qfd
}
if [ ! -s "$PCF_LIB" ]; then
  bad "種別 F の判定器がありません: $PCF_LIB"
elif ! ( . "$LIB"; ff_git_fixture_init "$PCF" ) >"$TMP/pcf-init.log" 2>&1; then
  bad "種別 F の fixture を作れない: $(cat "$TMP/pcf-init.log")"
else
  # 利用者の core.autocrlf による改行変換の警告をログへ混ぜない
  git -C "$PCF" config core.autocrlf false
  mkdir -p "$PCF/$PCF_T/old" "$PCF/$PCF_T/plain"
  printf '%s\n' '. "$(dirname "$0")/../lib/git-fixture.sh"' 'ff_git_fixture_init "$1"' >"$PCF/$PCF_T/old/verify.sh"
  printf '%s\n' 'echo plain' >"$PCF/$PCF_T/plain/verify.sh"
  if ! { git -C "$PCF" add -A && git -C "$PCF" commit -qm seed; } >"$TMP/pcf-seed.log" 2>&1; then
    bad "種別 F の fixture へ seed を commit できない: $(cat "$TMP/pcf-seed.log")"
  fi
  # 使わない *.sh だけ → 起動しない（固定表の他の行は判定器の外）
  printf '%s\n' 'echo plain2' >>"$PCF/$PCF_T/plain/verify.sh"
  git -C "$PCF" add -A
  rc=0; pcf_scan "$TMP/pcf-none.log" || rc=$?
  if [ "$rc" -eq 0 ] && [ "$(cat "$TMP/pcf-none.log")" = "git-fixture-isolation: none" ]; then
    ok "種別 F: fixture lib を使わない *.sh だけの staged では起動しない"
  else
    bad "種別 F: 使わない *.sh だけで起動した/判定できない (rc=$rc): $(cat "$TMP/pcf-none.log")"
  fi
  # 新しい consumer → 名指しして起動
  pcf_reset
  mkdir -p "$PCF/$PCF_T/new"
  printf '%s\n' 'ff_git_fixture_init "$1"' >"$PCF/$PCF_T/new/verify.sh"
  git -C "$PCF" add -A
  rc=0; pcf_scan "$TMP/pcf-add.log" || rc=$?
  if [ "$rc" -eq 0 ] && grep -qxF "git-fixture consumer: $PCF_T/new/verify.sh" "$TMP/pcf-add.log" \
    && grep -qxF 'git-fixture-isolation: run 1' "$TMP/pcf-add.log"; then
    ok "種別 F: 新しい consumer を stage すると名指しして起動する"
  else
    bad "種別 F: 新しい consumer で起動しない (rc=$rc): $(tr '\n' ' ' <"$TMP/pcf-add.log")"
  fi
  # 利用者の環境の pathspec 解釈に依らない（GIT_GLOB_PATHSPECS で '*.sh' が下位を外す形を防ぐ）
  rc=0; pcf_scan "$TMP/pcf-glob.log" glob-pathspecs || rc=$?
  if [ "$rc" -eq 0 ] && grep -qxF "git-fixture consumer: $PCF_T/new/verify.sh" "$TMP/pcf-glob.log"; then
    ok "種別 F: GIT_GLOB_PATHSPECS=1 でも下位ディレクトリの consumer を拾う"
  else
    bad "種別 F: GIT_GLOB_PATHSPECS=1 で consumer を見落とした (rc=$rc): $(tr '\n' ' ' <"$TMP/pcf-glob.log")"
  fi
  # 判定器自身の変更は、内容に針が無くてもパスで起動する（判定器のケースは本 suite にある）
  pcf_reset
  mkdir -p "$PCF/$PCF_T/lib"
  printf '%s\n' 'echo detector' >"$PCF/$PCF_T/lib/precommit-git-fixture.sh"
  git -C "$PCF" add -A
  rc=0; pcf_scan "$TMP/pcf-self.log" || rc=$?
  if [ "$rc" -eq 0 ] && grep -qxF "git-fixture consumer: $PCF_T/lib/precommit-git-fixture.sh" "$TMP/pcf-self.log"; then
    ok "種別 F: 判定器だけの変更でも本 suite を起動する"
  else
    bad "種別 F: 判定器の変更で本 suite を起動しない (rc=$rc): $(tr '\n' ' ' <"$TMP/pcf-self.log")"
  fi
  # 利用をやめた・消した consumer も名簿をずらす → HEAD 側で拾う
  pcf_reset
  printf '%s\n' 'echo stopped' >"$PCF/$PCF_T/old/verify.sh"
  git -C "$PCF" add -A
  rc=0; pcf_scan "$TMP/pcf-stop.log" || rc=$?
  if [ "$rc" -eq 0 ] && grep -qxF "git-fixture consumer: $PCF_T/old/verify.sh" "$TMP/pcf-stop.log"; then
    ok "種別 F: consumer が利用をやめる変更でも起動する（HEAD 側の内容）"
  else
    bad "種別 F: 利用をやめる変更で起動しない (rc=$rc): $(tr '\n' ' ' <"$TMP/pcf-stop.log")"
  fi
  pcf_reset
  git -C "$PCF" rm -q "$PCF_T/old/verify.sh"
  rc=0; pcf_scan "$TMP/pcf-del.log" || rc=$?
  if [ "$rc" -eq 0 ] && grep -qxF "git-fixture consumer: $PCF_T/old/verify.sh" "$TMP/pcf-del.log"; then
    ok "種別 F: consumer の削除でも起動する"
  else
    bad "種別 F: consumer の削除で起動しない (rc=$rc): $(tr '\n' ' ' <"$TMP/pcf-del.log")"
  fi
  # blob を読めない回は「起動しない」へ倒さない
  pcf_reset
  printf '%s\n' 'echo plain3' >>"$PCF/$PCF_T/plain/verify.sh"
  git -C "$PCF" add -A
  rc=0; pcf_scan "$TMP/pcf-read.log" unreadable || rc=$?
  if [ "$rc" -eq 2 ] && grep -q '未検査' "$TMP/pcf-read.log"; then
    ok "種別 F: blob を読めない回は未検査（rc=2）で、起動しない側へ倒さない"
  else
    bad "種別 F: blob の読取失敗を判定済みにした (rc=$rc): $(cat "$TMP/pcf-read.log")"
  fi
  # 変更（M）なのに HEAD 側を引けないのは異常。利用停止を見落とす側へ倒さない
  rc=0; pcf_scan "$TMP/pcf-head.log" head-missing || rc=$?
  if [ "$rc" -eq 2 ] && grep -q '未検査' "$TMP/pcf-head.log"; then
    ok "種別 F: 変更で HEAD 側を引けない回は未検査（rc=2）"
  else
    bad "種別 F: 変更で HEAD 側を引けない回を判定済みにした (rc=$rc): $(cat "$TMP/pcf-head.log")"
  fi
fi

echo ""
if [ "$FAIL" -gt 0 ]; then
  echo "✗ git-fixture-isolation verify: $FAIL 件失敗（$PASS 件成功）" >&2
  exit 1
fi
echo "✓ git-fixture-isolation verify: 全 $PASS 件 pass"
FF_REACHED_END=1
exit 0
