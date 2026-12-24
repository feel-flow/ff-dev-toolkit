#!/usr/bin/env bash
#
# fixture 用 Git リポジトリの隔離初期化（Issue #1348 / #1368）。
#
# suite が `git init` した fixture へ `git -C "$dir" config user.*` で合成 identity
# を書く形は identity の値に依らず、次の経路で**呼び出し元リポジトリの .git/config**
# へ漏れる（Issue #1348 で実測。tests/git-fixture-isolation は経路 1 を
# git 版依存の info 表示、経路 2 を init を no-op にする stub で模擬し、ヘルパーの fail-closed を固定する。
# 既定 identity は fixture <fixture@example.invalid>。NAME / EMAIL 引数で差し替えられる）:
#   1. GIT_DIR が export された環境（git hook の内側や、それを継承したサブプロセス）では
#      `git init <dir>` が GIT_DIR の既存リポジトリを再初期化するだけで <dir>/.git を作らず、
#      続く `git -C <dir> config` は GIT_DIR/config = 外側の設定へ書く
#   2. <dir> が外側の作業ツリー内にあって自前の .git を持たない場合、`git -C <dir> config` は
#      上位ディレクトリの .git を発見して外側へ書く
#   3. 旧来の GIT_CONFIG が export されていると、`git config` の書き先がその file になる（git dir の
#      解決は fixture 自身のままなので照合では検出できない）
# 漏れた identity はそのリポジトリの以後の全コミットに載る（develop の knowledge 直 push
# 41 件が fixture 名義になった）。
#
# 公開関数:
#   ff_git_fixture_init DIR [NAME] [EMAIL]
#     DIR を mkdir -p する。DIR/.git が無い新規は `git -C DIR init -q -b master` とし、
#     初期ブランチ名を master に固定する（利用者の init.defaultBranch には依らない。
#     未設定の git 2.x の git init と同じ名前なので、後から develop や main を作る既存 suite の
#     成否は変わらない）。DIR/.git が既にある再初期化は `git -C DIR init -q` のままにする
#     （clone は成功する。linked worktree の gitfile もこの形で init するが、解決先が
#     DIR/.git にならないので後段の照合で fail-closed になる）。再初期化に -b を付けると
#     ignored --initial-branch の警告が出て、HEAD は変わらない。
#     続けて DIR/.git が DIR 自身の git dir として解決されることを
#     `rev-parse --absolute-git-dir` で確認してから、identity（既定
#     fixture / fixture@example.invalid）と、自動整理を止める gc.auto=0 / maintenance.auto=false
#     を DIR のローカル設定へ書く（新規・再初期化とも）。解決先が DIR/.git でなければ
#     **何も書かずに非 0**（fail-closed）。
#   ff_git_fixture_unset_env
#     GIT_DIR 系の環境変数を**現在のシェル**で unset する。source 時に 1 回自動で呼ぶ。
#
# 保証の境界（ここに書いていない保護は無い）:
#   - source 時に GIT_DIR / GIT_WORK_TREE / GIT_INDEX_FILE / GIT_COMMON_DIR /
#     GIT_OBJECT_DIRECTORY / GIT_ALTERNATE_OBJECT_DIRECTORIES / GIT_CONFIG /
#     GIT_CONFIG_PARAMETERS / GIT_CONFIG_COUNT（と GIT_CONFIG_KEY_* / GIT_CONFIG_VALUE_*）を unset する。
#     identity の書き込みは `config --local` で、GIT_CONFIG が残っていても外側へは書けない
#     （`only one config file at a time` で非 0）
#     suite の後続 `git -C DIR add / commit` も外側へ向かなくなる
#   - GIT_CONFIG_GLOBAL / GIT_CONFIG_NOSYSTEM は触らない（suite が意図して隔離に使う）
#   - unset は source 時に加えて ff_git_fixture_init の冒頭（git init の前）でも行う。source 後に
#     suite が GIT_DIR 等を再 export しても、init が外側を再初期化する前に中和される
#   - 新規 fixture の初期ブランチ名は master。ローカルへ init.defaultBranch は書かない。
#     再初期化は既存の HEAD を変えない
#   - ローカルへ書く設定は identity（user.name / user.email）と自動整理の停止（gc.auto=0 /
#     maintenance.auto=false）の 4 つだけ。それ以外（core.hooksPath 等）はここでは書かない
#   - 自動整理を止めるのは、commit などの直後に git が裏で object をまとめ直すと、fixture を写す
#     `cp -R` や `git clone` が消えた object を読んで落ちるため（始まるかは主に .git/objects/17 の
#     個数で、ほかに pack の数や大きさでも決まる。小さい fixture でも起きる）。明示した `git gc` /
#     `git repack` は止めない
#   - 自動整理の停止が届くのは、本ヘルパーを通したリポジトリだけ。`git clone` は写し元の
#     ローカル設定を引き継がないので、clone 先にも要るなら clone 先でも本ヘルパーを呼ぶ。
#     `git init --bare` で直接作るリポジトリにも届かない（要る suite が自分で設定する）
#   - `git -c user.name=… commit` の per-command 形は設定を残さないため対象外だが、
#     経路 1 では `git -C DIR init` が外側を再初期化し続く commit も外側へ入るので、
#     init は必ず本ヘルパーを通す

ff_git_fixture_unset_env() {
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
    GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
  local _v
  for _v in $(compgen -v GIT_CONFIG_ 2>/dev/null || true); do
    case "$_v" in
      GIT_CONFIG_KEY_*|GIT_CONFIG_VALUE_*) unset "$_v" ;;
    esac
  done
}

ff_git_fixture_init() {
  local dir="${1:?ff_git_fixture_init: DIR が必要}"
  local name="${2:-fixture}" email="${3:-fixture@example.invalid}"
  local abs got got_p
  # source 時任せにせず、外側へ副作用が出る git init の前に必ず中和する
  ff_git_fixture_unset_env
  mkdir -p "$dir" || return 1
  abs="$(cd "$dir" && pwd -P)" || return 1
  # 新規だけ -b master。再初期化へ -b を付けると ignored --initial-branch の警告が出るだけで、
  # HEAD は変わらない。gitfile もこの分岐に入るが、解決先が DIR/.git でなければ後段で fail-closed。
  if [ -e "$abs/.git" ]; then
    if ! git -C "$abs" init -q; then
      echo "✗ git-fixture: git init に失敗（identity は書かない）: $abs" >&2
      return 1
    fi
  elif ! git -C "$abs" init -q -b master; then
    echo "✗ git-fixture: git init に失敗（identity は書かない）: $abs" >&2
    return 1
  fi
  got="$(git -C "$abs" rev-parse --absolute-git-dir 2>/dev/null)" || got=""
  got_p=""
  [ -n "$got" ] && [ -d "$got" ] && got_p="$(cd "$got" && pwd -P)"
  if [ "$got_p" != "$abs/.git" ]; then
    echo "✗ git-fixture: fixture の git dir が自分自身へ解決されない（identity は書かない）: $abs → ${got:-<解決不能>}" >&2
    return 1
  fi
  # 既存の .git に同じキーが 2 値以上あると、--replace-all の無い書き込みは上書きを拒んで非 0 になる
  git -C "$abs" config --local user.name "$name" \
    && git -C "$abs" config --local user.email "$email" \
    && git -C "$abs" config --local --replace-all gc.auto 0 \
    && git -C "$abs" config --local --replace-all maintenance.auto false
}

ff_git_fixture_unset_env
