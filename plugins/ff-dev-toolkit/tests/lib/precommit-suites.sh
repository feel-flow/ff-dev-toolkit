#!/usr/bin/env bash
# /pre-commit-check 手順 8 の固定表を staged の集合から決め、当たった suite を一覧にする（--run で直列に回す）。
# あわせて、通しの検査の終わりで初めて赤になっていた 2 つを commit の前に見る（Issue `#3411`。判定は通しの検査が
# 使う CLI へ委ね、ここに写しを持たない）:
#   依存の宣言  : tests/changed-select/select.sh check。どの呼び出しでも見る
#   時間予算    : tests/time-budget/budget.sh judge。変えた suite を単独で回して測るので、--light と --run だけ
# precommit_suites_scan REPO [--light | --run]
#   一覧    : 0=判定済み（`precommit-suites: run N` / `precommit-suites: none`）、1=違反（SKILL 本線の容量超過・依存の
#             宣言の食い違い）、2=未検査（判定器の失敗・一致確認の不一致・staged の一覧を取れない）
#   --light : 一覧に時間予算の測定だけを足す（固定表の suite は回さない。軽量手順が使う）。0=違反なし、1=違反・時間予算の
#             超過がある、2=未検査がある・軽量手順で扱えない種別がある
#   --run   : 0=全件 PASS または対象なし、1=赤（FAIL・違反・時間予算の超過）がある、2=赤は無いが実行できなかった suite か
#             未検査がある
# 固定表の正本は skills/pre-commit-check/SKILL.md の「種別 → 単体で回す静的 suite（固定表）」。下の
# precommit_suites_table はその写しで、tests/skill-frontmatter が表と双方向に照合する（表に行を足したのに
# ここが拾わない回を赤にする）。種別ごとの条件は _precommit_kind_hit_<種別> が持つ。
# 種別 J（run-all）は種別 C に当たり、かつ staged（ACDMRT）に plugins/ff-dev-toolkit/ 配下のパスがある回だけに当てる。
# tests/run-all/verify.sh の依存の宣言（run-all-depends）はプラグイン内のパスだけで、staged がすべてプラグインの外に
# ある回に拾える違反が無い。プラグイン内は *.sh 以外（設定・fixture）・削除（外への移動の D 側）・種別変更（T）も数える。
# 判定器（種別 F・H・対の selftest・SKILL 本線の容量）は各 lib を subshell で読んで呼ぶ（判定を複製しない）。
# 種別 I（公開配置）は staged の tests/<suite>/ のうちコメント以外の行が変わり、公開 workflow の
# EXCLUDED_SSOT_SUITES に載っていない suite を public-layout へ渡す。public-layout は HEAD を展開するので、
# --run は index を一時 commit（ref は動かさない）に固め、その detached worktree から回す。
# コメント行の判定は *.sh / *.bash だけで行い（行頭（字下げを除く）が # の行と空行を除いて比べる。1 行目の #! と
# heredoc の本文は残す）、それ以外のファイル・種別変更は変更があれば対象にする（回す側へ倒す）。
# bash 3.2 対応（連想配列・mapfile を使わない）。

_PRECOMMIT_TESTS_REL='plugins/ff-dev-toolkit/tests'
_PRECOMMIT_PUBLIC_WORKFLOW='oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml'
# 変えた suite の時間予算を測るのは、上限（tests/time-budget/baseline.tsv の行。無ければ @default-limit）がこの秒数以下の
# suite だけ。重い suite を commit のたびに回さない（超えるものは名前を出し、判定は通しの検査に残す）
_PRECOMMIT_BUDGET_MAX_LIMIT=60

# 種別 → suite（固定表の写し）。1 行 1 組で「種別 suite」。
precommit_suites_table() {
  printf '%s\n' \
    'A docs-gates' 'A plugin-root-contract' 'A skill-references-existence' \
    'B sync-forbidden-patterns' 'B skill-count-consistency' \
    'C repository-test-contracts' 'C shellcheck' 'C shellcheck-part2' \
    'J run-all' \
    'D docs-version-changelog' 'D docs-frontmatter-repo' \
    'E changelog-fragments' \
    'F git-fixture-isolation' \
    'G docs-fact-drift' 'G adapter-env-isolation-selftest' \
    'H skip-line-contract' \
    'I public-layout'
}

# ---- パス条件（固定表の 2 列目） ------------------------------------------------
_pc_is_A() {
  case "$1" in plugins/ff-dev-toolkit/docs-template/*.md | plugins/ff-dev-toolkit/skills/*.md) return 0 ;; esac
  return 1
}
_pc_is_B() {
  case "$1" in
    plugins/ff-dev-toolkit/*) return 0 ;;
    changelog.d/*.md) case "${1#changelog.d/}" in */*) return 1 ;; esac; return 0 ;;
  esac
  return 1
}
_pc_is_C() { case "$1" in *.sh) return 0 ;; esac; return 1; }
# プラグイン ff-dev-toolkit の中のパス（接頭辞は先頭から末尾の / まで比べ、ff-dev-toolkit-x/ などを含めない）
_pc_is_J() { case "$1" in plugins/ff-dev-toolkit/*) return 0 ;; esac; return 1; }
_pc_is_D() { case "$1" in docs/*.md | .version-claims/*) return 0 ;; esac; return 1; }
_pc_is_E() {
  case "$1" in
    changelog.d/README.md) return 1 ;;
    changelog.d/*.md) case "${1#changelog.d/}" in */*) return 1 ;; esac; return 0 ;;
  esac
  return 1
}
_pc_is_G() {
  local n
  case "$1" in
    plugins/ff-dev-toolkit/tests/*/verify.sh)
      n="${1#plugins/ff-dev-toolkit/tests/}"; n="${n%/verify.sh}"
      case "$n" in '' | */*) return 1 ;; esac
      return 0 ;;
  esac
  return 1
}

# _precommit_any_path FILE FUNC: FILE（1 行 1 パス）のどれかが FUNC に当たれば 0
_precommit_any_path() {
  local p
  while IFS= read -r p || [ -n "$p" ]; do
    "$2" "$p" && return 0
  done <"$1"
  return 1
}

# ---- 種別ごとの判定（0=当たり、1=当たらない、2=判定できない） ------------------------
_precommit_kind_hit_A() { _precommit_any_path "$1/acmr" _pc_is_A; }
_precommit_kind_hit_B() { _precommit_any_path "$1/acmr" _pc_is_B; }
_precommit_kind_hit_C() { _precommit_any_path "$1/acmr" _pc_is_C; }
_precommit_kind_hit_J() { _precommit_kind_hit_C "$1" && _precommit_any_path "$1/acdmrt" _pc_is_J; }
_precommit_kind_hit_D() { _precommit_any_path "$1/acdmr" _pc_is_D; }
_precommit_kind_hit_E() { _precommit_any_path "$1/acmr" _pc_is_E; }
_precommit_kind_hit_G() { _precommit_any_path "$1/added" _pc_is_G; }
_precommit_kind_hit_F() { _precommit_judge_verdict "$1" F 'git-fixture-isolation'; }
_precommit_kind_hit_H() { _precommit_judge_verdict "$1" H 'skip-line-contract'; }
_precommit_kind_hit_I() {
  local rc
  rc="$(cat "$1/I.rc" 2>/dev/null)" || return 2
  case "$rc" in 0 | 1) return "$rc" ;; esac
  return 2
}

# _precommit_judge_verdict TMP KEY SUITE: 判定器の stdout に `<SUITE>: run N` があれば 0、
# `<SUITE>: none` だけなら 1、判定器が非 0・どちらの行も無いなら 2
_precommit_judge_verdict() {
  local rc
  rc="$(cat "$1/$2.rc" 2>/dev/null)" || return 2
  [ "$rc" = 0 ] || return 2
  awk -v run="$3: run " -v none="$3: none" '
    index($0, run) == 1 { r = 1 }
    $0 == none { n = 1 }
    END { if (r) exit 0; if (n) exit 1; exit 2 }
  ' "$1/$2.out"
}

# _precommit_collect_selftest_pairs TMP: P.rc / P.out（selftest_pairs_list の出力）を検証し、
# 対の suite 名を TMP/P.suites（1 行 1 名）へ書く。0=対あり、1=対なし、2=判定不能・出力不正
_precommit_collect_selftest_pairs() {
  local tmp="$1" rc
  : >"$tmp/P.suites"
  rc="$(cat "$tmp/P.rc" 2>/dev/null)" || return 2
  [ "$rc" = 0 ] || return 2
  awk '
    $0 == "selftest-pairs: none" { none_seen++; next }
    /^selftest-pairs: run [0-9]+$/ {
      run_seen++
      run_n = substr($0, 21) + 0
      next
    }
    index($0, "selftest-pair: ") == 1 {
      name = substr($0, 16)
      if (name == "" || name == "." || name == ".." || index(name, "/") > 0 || index(name, "\t") > 0) bad = 1
      else { print name; pairs++ }
      next
    }
    { bad = 1 }
    END {
      if (bad) exit 2
      if (none_seen == 1 && run_seen == 0 && pairs == 0) exit 1
      if (run_seen == 1 && none_seen == 0 && run_n >= 1 && pairs == run_n) exit 0
      exit 2
    }
  ' "$tmp/P.out" >"$tmp/P.suites"
}

# _precommit_run_judge REPO TMP KEY LIB FUNC: 判定器を subshell で呼び、KEY.out / KEY.err / KEY.rc へ残す
_precommit_run_judge() {
  local repo="$1" tmp="$2" key="$3" lib="$4" fn="$5" rc=0
  : >"$tmp/$key.out"; : >"$tmp/$key.err"
  if [ ! -s "$repo/$lib" ] || [ ! -r "$repo/$lib" ]; then
    printf 'precommit-suites 未検査: 判定器 %s がありません/空です\n' "$lib" >"$tmp/$key.err"
    echo 2 >"$tmp/$key.rc"; return 0
  fi
  (
    # shellcheck disable=SC1090
    . "$repo/$lib" || exit 2
    declare -F "$fn" >/dev/null || { printf 'precommit-suites 未検査: %s に %s がありません\n' "$lib" "$fn" >&2; exit 2; }
    "$fn" "$repo"
  ) >"$tmp/$key.out" 2>"$tmp/$key.err" || rc=$?
  echo "$rc" >"$tmp/$key.rc"
}

# ---- staged の集合 --------------------------------------------------------------
# _precommit_collect REPO TMP: all（状態<TAB>パス。ACDMRT）と、そこから acmr / acmrt / acdmr / acdmrt / added を作る
_precommit_collect() {
  local repo="$1" tmp="$2" status path rc=0 tab nl
  tab="$(printf '\t')"; nl='
'
  : >"$tmp/all"; : >"$tmp/acmr"; : >"$tmp/acmrt"; : >"$tmp/acdmr"; : >"$tmp/acdmrt"; : >"$tmp/added"
  # pathspec を渡さない（GIT_GLOB_PATHSPECS / GIT_LITERAL_PATHSPECS で 0 件になり「対象なし」へ倒れる）
  git -C "$repo" diff --cached --name-status -z --no-renames --no-relative \
    --diff-filter=ACDMRTU >"$tmp/ns" 2>"$tmp/ns.err" || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf 'precommit-suites 未検査: staged の一覧を取得できません: %s\n' "$(cat "$tmp/ns.err")" >&2
    return 2
  fi
  while IFS= read -r -d '' status; do
    if ! IFS= read -r -d '' path || [ -z "$path" ]; then
      echo 'precommit-suites 未検査: staged のパス終端が不正です' >&2; return 2
    fi
    case "$path" in *"$tab"* | *"$nl"*)
      printf 'precommit-suites 未検査: タブ・改行を含む staged パスは判定できません: %s\n' "$path" >&2; return 2 ;;
    esac
    case "$status" in
      U) printf 'precommit-suites 未検査: 未解決の衝突があります: %s\n' "$path" >&2; return 2 ;;
      A | C | D | M | R | T) ;;
      *) printf 'precommit-suites 未検査: staged の書式が不正です: %s\n' "$status" >&2; return 2 ;;
    esac
    printf '%s\t%s\n' "$status" "$path" >>"$tmp/all"
    case "$status" in A | C | M | R) printf '%s\n' "$path" >>"$tmp/acmr" ;; esac
    case "$status" in A | C | M | R | T) printf '%s\n' "$path" >>"$tmp/acmrt" ;; esac
    case "$status" in A | C | D | M | R) printf '%s\n' "$path" >>"$tmp/acdmr" ;; esac
    printf '%s\n' "$path" >>"$tmp/acdmrt"
    case "$status" in A) printf '%s\n' "$path" >>"$tmp/added" ;; esac
  done <"$tmp/ns"
  return 0
}

# _precommit_check_worktree_quiet REPO TMP [LIST_NAME]: staged（既定 acmr、対の selftest は acmrt）のうち
# 作業ツリーと index が食い違うパスがあるかを静かに検査する。0=一致、1=不一致あり、2=取得・照合失敗
_precommit_check_worktree_quiet() {
  local repo="$1" tmp="$2" list_name="${3:-acmr}" rc=0
  [ -s "$tmp/$list_name" ] || return 0
  git -C "$repo" diff --name-only -z --no-relative >"$tmp/wt.chk" 2>/dev/null || rc=$?
  [ "$rc" -eq 0 ] || return 2
  tr '\0' '\n' <"$tmp/wt.chk" >"$tmp/wt.chk.lines" || return 2
  awk 'NR == FNR { s[$0] = 1; next } ($0 in s) { f = 1 } END { exit f ? 1 : 0 }' "$tmp/$list_name" "$tmp/wt.chk.lines"
}

# _precommit_check_worktree REPO TMP: staged（ACMR）のうち作業ツリーと index が食い違うパスを名指しする（手順 6）。
# suite は作業ツリーを読むので、食い違いがあると commit される内容を判定したことにならない。0=一致、2=不一致・取得不能
_precommit_check_worktree() {
  local repo="$1" tmp="$2" rc=0 path
  [ -s "$tmp/acmr" ] || return 0
  git -C "$repo" diff --name-only -z --no-relative >"$tmp/wt" 2>"$tmp/wt.err" || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf 'precommit-suites 未検査: index と作業ツリーの差分を取得できません: %s\n' "$(cat "$tmp/wt.err")" >&2
    return 2
  fi
  tr '\0' '\n' <"$tmp/wt" >"$tmp/wt.lines" || { echo 'precommit-suites 未検査: 差分の一覧を読めません' >&2; return 2; }
  awk 'NR == FNR { s[$0] = 1; next } ($0 in s)' "$tmp/acmr" "$tmp/wt.lines" >"$tmp/mismatch" \
    || { echo 'precommit-suites 未検査: 差分の一覧を照合できません' >&2; return 2; }
  [ -s "$tmp/mismatch" ] || return 0
  while IFS= read -r path || [ -n "$path" ]; do
    printf 'precommit-suites 不一致のため判定不能: %s（git add で作業ツリーの内容を staged へ揃えて回し直す）\n' "$path" >&2
  done <"$tmp/mismatch"
  return 2
}

# ---- 種別 I（公開配置） ----------------------------------------------------------
# _precommit_strip_comments IN OUT: 行頭（字下げを除く）が # の行と空行を除く。1 行目の #! と heredoc の本文
# （<<WORD / <<-WORD から区切り語の行まで。<<< は here-string なので数えない）は除かずに残す — heredoc の
# # 行は fixture のデータ（見出しやパス）でありうる。区切り語の取り違えは残す行が増える側（回す側）へ倒れる
_precommit_strip_comments() {
  awk -v sq="'" '
    indoc {
      print
      t = $0
      if (dash) sub(/^\t+/, "", t)
      if (t == delim) indoc = 0
      next
    }
    NR == 1 && /^#!/ { print; next }
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    {
      print
      s = $0
      gsub(/<<</, "", s)
      gsub(sq, "", s); gsub(/["\\]/, "", s)
      if (match(s, /<<-?[ \t]*[A-Za-z0-9_]+/)) {
        tok = substr(s, RSTART + 2, RLENGTH - 2)
        dash = 0
        if (substr(tok, 1, 1) == "-") { dash = 1; tok = substr(tok, 2) }
        sub(/^[ \t]+/, "", tok)
        delim = tok; indoc = 1
      }
    }
  ' "$1" >"$2"
}

# _precommit_blob REPO OBJECT OUT: blob を OUT へ。0=読めた、2=読めない
_precommit_blob() {
  git -C "$1" cat-file blob "$2" >"$3" 2>/dev/null || return 2
}

# _precommit_suite_changed REPO TMP NAME: tests/NAME/ の staged 変更にコメント以外の行の変更があれば 0、
# コメント・空行だけなら 1、blob を読めなければ 2
_precommit_suite_changed() {
  local repo="$1" tmp="$2" name="$3" status path head_ok=0
  git -C "$repo" rev-parse -q --verify HEAD >/dev/null 2>&1 && head_ok=1
  while IFS="$(printf '\t')" read -r status path || [ -n "$path" ]; do
    case "$path" in "${_PRECOMMIT_TESTS_REL}/${name}/"*) ;; *) continue ;; esac
    [ "$status" = T ] && return 0
    case "$path" in *.sh | *.bash) ;; *) return 0 ;; esac
    : >"$tmp/I.old"; : >"$tmp/I.new"
    if [ "$status" != A ] && [ "$head_ok" -eq 1 ]; then
      _precommit_blob "$repo" "HEAD:${path}" "$tmp/I.old" || return 2
    fi
    if [ "$status" != D ]; then
      _precommit_blob "$repo" ":${path}" "$tmp/I.new" || return 2
    fi
    _precommit_strip_comments "$tmp/I.old" "$tmp/I.old.s" || return 2
    _precommit_strip_comments "$tmp/I.new" "$tmp/I.new.s" || return 2
    cmp -s "$tmp/I.old.s" "$tmp/I.new.s" || return 0
  done <"$tmp/all"
  return 1
}

# _precommit_prepare_suites REPO TMP: staged（ACDMRT）の tests/<suite>/（lib/ を除く 1 階層）を suite ごとにまとめ、
# TMP/suites へ `<suite><TAB><状態>` を書く。状態は changed（コメント・空行以外が変わった）・comment（コメント・空行だけ）・
# gone（index に verify.sh が無い）・error（blob を読めない）。種別 I と時間予算の対象選びが読む。0=書けた、2=候補を作れない
_precommit_prepare_suites() {
  local repo="$1" tmp="$2" name rc state
  : >"$tmp/suites"
  awk -F'\t' -v pre="${_PRECOMMIT_TESTS_REL}/" '
    substr($2, 1, length(pre)) == pre {
      r = substr($2, length(pre) + 1); i = index(r, "/")
      if (i > 1) { n = substr(r, 1, i - 1); if (n != "lib") print n }
    }
  ' "$tmp/all" >"$tmp/suites.raw" || return 2
  LC_ALL=C sort -u "$tmp/suites.raw" >"$tmp/suites.names" || return 2
  while IFS= read -r name || [ -n "$name" ]; do
    if ! git -C "$repo" cat-file -e ":${_PRECOMMIT_TESTS_REL}/${name}/verify.sh" 2>/dev/null; then
      state=gone
    else
      rc=0; _precommit_suite_changed "$repo" "$tmp" "$name" || rc=$?
      case "$rc" in 0) state=changed ;; 1) state=comment ;; *) state=error ;; esac
    fi
    printf '%s\t%s\n' "$name" "$state" >>"$tmp/suites"
  done <"$tmp/suites.names"
  return 0
}

# _precommit_excluded_suites REPO TMP: 公開 workflow の EXCLUDED_SSOT_SUITES を index の blob から読み、
# TMP/excluded（1 行 1 名）へ。0=読めた、2=読めない・0 件・未閉の引用符・複数定義
_precommit_excluded_suites() {
  local repo="$1" tmp="$2"
  if ! _precommit_blob "$repo" ":${_PRECOMMIT_PUBLIC_WORKFLOW}" "$tmp/wf"; then
    printf 'precommit-suites 未検査: 公開 workflow の除外名簿（EXCLUDED_SSOT_SUITES）を index から読めません: %s\n' "$_PRECOMMIT_PUBLIC_WORKFLOW" >&2
    return 2
  fi
  if ! awk '
    !inlist && /^[[:space:]]*EXCLUDED_SSOT_SUITES="/ { inlist = 1; seen++; sub(/^[[:space:]]*EXCLUDED_SSOT_SUITES="/, "") }
    inlist {
      line = $0; closed = 0
      q = index(line, "\"")
      if (q) { closed = 1; line = substr(line, 1, q - 1) }
      n = split(line, t, /[[:space:]]+/)
      for (i = 1; i <= n; i++) if (t[i] != "") { if (t[i] !~ /^[A-Za-z0-9._-]+$/) bad = 1; print t[i]; c++ }
      if (closed) { inlist = 0; done = 1 }
    }
    END { if (seen != 1 || !done || c == 0 || bad) exit 2 }
  ' "$tmp/wf" >"$tmp/excluded"; then
    printf 'precommit-suites 未検査: 公開 workflow の除外名簿（EXCLUDED_SSOT_SUITES）を読めません（0 件・未閉の引用符・複数定義・名前の書式）: %s\n' "$_PRECOMMIT_PUBLIC_WORKFLOW" >&2
    return 2
  fi
  return 0
}

# _precommit_layout REPO: public-layout 自身と同じ適用判定。0=開発元、1=公開 checkout（同期スクリプトも docs/ も無い）、
# 2=docs/ があるのに同期スクリプトが無い（前提の破損）、3=index を読めない。作業ツリーではなく index で見る
# （sparse checkout の開発元を公開 checkout と取り違えない。public-layout は一時 commit の全展開で回る）
_precommit_layout() {
  local docs_in_index
  docs_in_index="$(git --literal-pathspecs -C "$1" ls-files -- docs 2>/dev/null)" || return 3
  git -C "$1" cat-file -e ":scripts/sync-dev-toolkit-to-public.sh" 2>/dev/null && return 0
  [ -z "$docs_in_index" ] || return 2
  return 1
}

# _precommit_prepare_I REPO TMP: I.rc（0=対象あり、1=対象なし、2=判定不能）・I.suites・I.note・I.err を作る
_precommit_prepare_I() {
  local repo="$1" tmp="$2" name state comment_only=0 layout=0
  : >"$tmp/I.suites"; : >"$tmp/I.note"; : >"$tmp/I.err"
  _precommit_layout "$repo" || layout=$?
  case "$layout" in
    0) ;;
    1) echo 'public-layout: none（公開 checkout では適用外）' >"$tmp/I.note"; echo 1 >"$tmp/I.rc"; return 0 ;;
    2) echo 'precommit-suites 未検査: docs/ があるのに同期スクリプト scripts/sync-dev-toolkit-to-public.sh がありません（種別 I を判定できません）' >"$tmp/I.err"
       echo 2 >"$tmp/I.rc"; return 0 ;;
    *) echo 'precommit-suites 未検査: index の docs/ を読めません（種別 I を判定できません）' >"$tmp/I.err"
       echo 2 >"$tmp/I.rc"; return 0 ;;
  esac
  if [ "$(cat "$tmp/suites.rc" 2>/dev/null)" != 0 ]; then
    echo 'precommit-suites 未検査: 変えた suite の一覧を作れません（種別 I を判定できません）' >"$tmp/I.err"
    echo 2 >"$tmp/I.rc"; return 0
  fi
  if [ ! -s "$tmp/suites" ]; then
    echo 'public-layout: none' >"$tmp/I.note"; echo 1 >"$tmp/I.rc"; return 0
  fi
  if ! _precommit_excluded_suites "$repo" "$tmp" 2>"$tmp/I.err"; then
    echo 2 >"$tmp/I.rc"; return 0
  fi
  while IFS="$(printf '\t')" read -r name state || [ -n "$name" ]; do
    if awk -v n="$name" '$0 == n { f = 1 } END { exit f ? 0 : 1 }' "$tmp/excluded"; then
      printf 'public-layout excluded: %s（公開 workflow の除外名簿に載っている）\n' "$name" >>"$tmp/I.note"
      continue
    fi
    case "$state" in
      gone) printf 'public-layout skipped: %s（index に verify.sh が無い）\n' "$name" >>"$tmp/I.note" ;;
      changed) printf '%s\n' "$name" >>"$tmp/I.suites"; printf 'public-layout target: %s\n' "$name" >>"$tmp/I.note" ;;
      comment) comment_only=$((comment_only + 1)) ;;
      *) printf 'precommit-suites 未検査: 種別 I の blob を読めません: %s\n' "$name" >"$tmp/I.err"; echo 2 >"$tmp/I.rc"; return 0 ;;
    esac
  done <"$tmp/suites"
  [ "$comment_only" -eq 0 ] || printf 'public-layout comment-only: %s suite（コメント・空行だけの変更は対象にしない）\n' "$comment_only" >>"$tmp/I.note"
  if [ -s "$tmp/I.suites" ]; then echo 0 >"$tmp/I.rc"; else echo 1 >"$tmp/I.rc"; fi
  return 0
}

# ---- 依存の宣言（Issue `#3411`） ---------------------------------------------------
# _precommit_depends_scan REPO TMP TREE: suite の依存の宣言（run-all-depends）と実際の参照の食い違いを、部分ゲートと同じ
# tests/changed-select/select.sh check で見る。照合の入力は追跡下のファイル名の集合と suite のスクリプトなので、tests/ 配下に
# 触れた回と、ファイルの追加・削除がある回（改名は --no-renames で D と A）にだけ回す。コメントに書いたファイル名も参照に
# 数えるので、コメントだけの変更でも回す。照合するのは commit される内容で、一覧の前に index を固めた TREE の
# tests/ を一時領域へ展開し、ファイル名も TREE から引く（check が本文を読むのは tests/ だけ。一時 index を通すので sparse checkout の
# 展開対象外のファイルも入る。作業ツリーで照合すると、add し忘れた宣言やファイルで緑になり、書きかけの別の suite で赤になる）。
# 公開 checkout は、開発元のルートのファイルを指す宣言が実体に当たらないので適用外。0=合う・対象なし、1=食い違い、2=照合できない
_precommit_depends_scan() {
  local repo="$1" tmp="$2" tree="$3" cli="${_PRECOMMIT_TESTS_REL}/changed-select/select.sh" snap="$2/index" idx="$2/dep.index" git_dir rc=0 declared
  awk -F'\t' -v pre="${_PRECOMMIT_TESTS_REL}/" '
    ($1 != "M" && $1 != "T") || index($2, pre) == 1 { f = 1 }
    END { exit f ? 0 : 1 }
  ' "$tmp/all" || rc=$?
  case "$rc" in
    0) ;;
    1) echo 'run-all-depends: none（tests/ の変更もファイルの追加・削除も無い）'; return 0 ;;
    *) echo 'precommit-suites 未検査: 依存の宣言を照合する回かを判定できません' >&2; return 2 ;;
  esac
  rc=0; _precommit_layout "$repo" || rc=$?
  if [ "$rc" -eq 1 ]; then echo 'run-all-depends: none（公開 checkout では適用外）'; return 0; fi
  if ! git_dir="$(git -C "$repo" rev-parse --absolute-git-dir 2>/dev/null)" || ! mkdir "$snap" \
    || [ -z "$tree" ] || ! GIT_INDEX_FILE="$idx" git -C "$repo" read-tree "$tree" \
    || ! GIT_INDEX_FILE="$idx" git --literal-pathspecs -C "$repo" ls-files -z -- "$_PRECOMMIT_TESTS_REL" >"$tmp/dep.files" \
    || ! GIT_INDEX_FILE="$idx" git -C "$repo" checkout-index -z --stdin --prefix="$snap/" <"$tmp/dep.files"; then
    echo 'precommit-suites 未検査: index の tests/ を展開できないので依存の宣言を照合できません' >&2; return 2
  fi
  if [ ! -s "$snap/$cli" ]; then
    printf 'precommit-suites 未検査: 依存の宣言の照合 %s が index にありません/空です\n' "$cli" >&2; return 2
  fi
  rc=0
  GIT_INDEX_FILE="$idx" GIT_DIR="$git_dir" GIT_WORK_TREE="$snap" bash "$snap/$cli" check --root "$snap" \
    --tests-dir "$snap/$_PRECOMMIT_TESTS_REL" --plugin-prefix plugins/ff-dev-toolkit/ \
    >"$tmp/dep.out" 2>"$tmp/dep.err" </dev/null || rc=$?
  cat "$tmp/dep.out"; cat "$tmp/dep.err" >&2
  # 要約の行が無い・宣言が 0 件・終了コードと件数が合わない回は、照合が成立していない
  declared="$(awk -v rc="$rc" '
    /^changed-select check: declared=[0-9]+ violations=[0-9]+$/ {
      n++; d = $3; v = $4; sub(/^declared=/, "", d); sub(/^violations=/, "", v)
    }
    END { if (n == 1 && d + 0 > 0 && ((rc == 0 && v + 0 == 0) || (rc == 1 && v + 0 > 0))) print d }
  ' "$tmp/dep.out")" || declared=''
  if [ -z "$declared" ]; then
    printf 'precommit-suites 未検査: 依存の宣言を照合できません（select.sh check rc=%s）\n' "$rc" >&2; return 2
  fi
  if [ "$rc" -eq 1 ]; then
    echo 'run-all-depends: violation（名指しされた suite の宣言を直す。使うファイルなら run-all-depends へ足し、名前が出るだけなら run-all-not-depends へ理由つきで書く）'
    return 1
  fi
  printf 'run-all-depends: ok %s\n' "$declared"
}

# ---- 時間予算（Issue `#3411`） -----------------------------------------------------
# _precommit_prepare_budget REPO TMP: コメント・空行以外が変わった suite を、上限が _PRECOMMIT_BUDGET_MAX_LIMIT 以下の
# 測る対象（TMP/budget.targets へ 1 行 1 名）と、測らない重い suite に分け、TMP/budget.note へ名前を書く。上限は commit
# される内容（index の baseline.tsv）から引く。行の無い suite（新設・丸ごと skip するもの）は @default-limit で見るので
# 重い側に入る。0=分けた、2=判定できない
_precommit_prepare_budget() {
  local repo="$1" tmp="$2" baseline="${_PRECOMMIT_TESTS_REL}/time-budget/baseline.tsv" comment_only
  : >"$tmp/budget.targets"; : >"$tmp/budget.note"
  if [ "$(cat "$tmp/suites.rc" 2>/dev/null)" != 0 ] || awk -F'\t' '$2 == "error" { f = 1 } END { exit f ? 0 : 1 }' "$tmp/suites"; then
    echo 'precommit-suites 未検査: 変えた suite の一覧を作れません（時間予算を判定できません）' >&2; return 2
  fi
  awk -F'\t' '$2 == "changed" { print $1 }' "$tmp/suites" >"$tmp/budget.names" || return 2
  comment_only="$(awk -F'\t' '$2 == "comment" { n++ } END { print n + 0 }' "$tmp/suites")" || return 2
  [ "$comment_only" = 0 ] || printf 'time-budget comment-only: %s suite（コメント・空行だけの変更は測らない）\n' "$comment_only" >>"$tmp/budget.note"
  if [ ! -s "$tmp/budget.names" ]; then
    echo 'time-budget: none（コメント以外を変えた suite が無い）' >>"$tmp/budget.note"; return 0
  fi
  if ! _precommit_blob "$repo" ":${baseline}" "$tmp/baseline" || [ ! -s "$tmp/baseline" ]; then
    printf 'precommit-suites 未検査: 時間予算の基線を index から読めません: %s\n' "$baseline" >&2; return 2
  fi
  if ! awk -F'\t' -v max="$_PRECOMMIT_BUDGET_MAX_LIMIT" -v targets="$tmp/budget.targets" '
    NR == FNR {
      sub(/\r$/, "")
      if ($0 !~ /^#/ && NF == 2 && $2 ~ /^[0-9]+$/) lim[$1] = $2 + 0
      next
    }
    !("@default-limit" in lim) { bad = 1; exit }
    {
      own = ($1 in lim); l = own ? lim[$1] : lim["@default-limit"]
      if (l <= max) { print $1 >targets; printf "time-budget target: %s（上限 %d 秒）\n", $1, l }
      else printf "time-budget not measured: %s（%s %d 秒が、commit 前に測る %d 秒を超える。通しの検査で判定する）\n", $1, (own ? "上限" : "上限の行が無く、既定の"), l, max
    }
    END { if (bad) exit 2 }
  ' "$tmp/baseline" "$tmp/budget.names" >>"$tmp/budget.note"; then
    printf 'precommit-suites 未検査: 時間予算の基線に @default-limit がありません: %s\n' "$baseline" >&2; return 2
  fi
}

# _precommit_run_budget REPO TMP LOGDIR: 測る対象を 1 本ずつ単独で回し、CPU 時間を budget.sh judge へまとめて渡す。
# 超えた suite は judge が通しの検査と同じ形（隔離した環境での単独の測り直しの最小値）で判定する。通しの直後の負荷が
# 引くのを待つ 120 秒は、ここでは要らないので外す（予算は緩まない）。字下げした部分 skip は、どの環境でも judge と同じく
# 測れたものとして扱う。0=上限内・対象なし、1=超過、2=測れなかった
_precommit_run_budget() {
  local repo="$1" tmp="$2" logdir="$3" cli="${_PRECOMMIT_TESTS_REL}/time-budget/budget.sh"
  local name path log line dirty rc skip_rc reason result=0 measured=0 judged tests_dir
  [ -s "$tmp/budget.targets" ] || return 0
  if [ ! -s "$repo/$cli" ] || ! tests_dir="$(cd "$repo/${_PRECOMMIT_TESTS_REL}" 2>/dev/null && pwd -P)"; then
    printf 'precommit-suites 未検査: 時間予算の判定 %s がありません/空です\n' "$cli" >&2; return 2
  fi
  # 判定も作業ツリーの版で行うので、stage していない変更があると commit される版の判定にならない
  dirty="$(git --literal-pathspecs -C "$repo" ls-files -m -o --exclude-standard -- "$cli")" || dirty='（一覧を取れない）'
  if [ -n "$dirty" ]; then
    printf 'precommit-suites 未検査: 時間予算の判定 %s に stage していない変更があるので測れません\n' "$cli" >&2; return 2
  fi
  : >"$tmp/budget.in"
  while IFS= read -r name || [ -n "$name" ]; do
    path="${_PRECOMMIT_TESTS_REL}/${name}/verify.sh"; log="$logdir/budget-${name}.log"; reason=''; rc=0
    # 回すのは作業ツリーの suite なので、stage していない変更が suite の中にあると、commit される内容の時間にならない
    dirty="$(git --literal-pathspecs -C "$repo" ls-files -m -o --exclude-standard -- "${_PRECOMMIT_TESTS_REL}/${name}")" || dirty='（一覧を取れない）'
    if [ -n "$dirty" ]; then
      printf 'precommit-suites 未検査: %s の時間予算を測れません（suite の中に stage していない変更がある: %s）\n' "$name" "${dirty%%$'\n'*}" >&2
      result=2; continue
    fi
    printf 'time-budget command: bash %q\n' "$path"
    : >"$tmp/budget.times"
    # times はパイプ・コマンド置換を挟むと別のサブシェルの値（0）になるので、suite を回したサブシェルからファイルへ書く。
    # MallocSpaceEfficient は macOS の awk の CPU 時間を数倍にするので、run-all.sh と同じく落とす
    (
      cd "$repo" || exit 2
      suite_rc=0
      env -u MallocSpaceEfficient bash "$repo/$path" >"$log" 2>&1 </dev/null || suite_rc=$?
      times >"$tmp/budget.times"
      exit "$suite_rc"
    ) || rc=$?
    line="$(sed -n '2p' "$tmp/budget.times" 2>/dev/null)" || line=''
    skip_rc=0; _precommit_log_has_skip "$log" 0 || skip_rc=$?
    if [ "$rc" -ne 0 ]; then reason="rc=${rc} で失敗した"
    elif [ "$skip_rc" -eq 0 ]; then reason='suite 全体が skip した'
    elif [ "$skip_rc" -ne 1 ]; then reason="ログの skip を判定できない（rc=${skip_rc}）"
    elif [ -z "$line" ]; then reason='CPU 時間を読めない'
    fi
    if [ -n "$reason" ]; then
      printf 'precommit-suites 未検査: %s の時間予算を測れません（%s）\n' "$name" "$reason" >&2
      _precommit_report_tail "$log"; result=2; continue
    fi
    printf '%s\t%s\tpass\n' "$name" "$line" >>"$tmp/budget.in"; measured=$((measured + 1))
  done <"$tmp/budget.targets"
  [ "$measured" -gt 0 ] || return "$result"
  rc=0
  env -u MallocSpaceEfficient -u FF_TIME_BUDGET_CALIBRATION_MS FF_TIME_BUDGET_REMEASURE_WAIT_SEC=0 \
    bash "$repo/$cli" judge --baseline "$tmp/baseline" --tests-dir "$tests_dir" <"$tmp/budget.in" >"$tmp/budget.out" 2>&1 || rc=$?
  cat "$tmp/budget.out"
  judged="$(awk '/^time-budget: judged=[0-9]+ / { v = $2; sub(/^judged=/, "", v); n++ } END { if (n == 1) print v }' "$tmp/budget.out")" || judged=''
  if [ "$judged" != "$measured" ] || { [ "$rc" -ne 0 ] && [ "$rc" -ne 1 ]; }; then
    printf 'precommit-suites 未検査: 時間予算を判定できません（budget.sh judge rc=%s、測った %s 本のうち判定 %s 本）\n' "$rc" "$measured" "${judged:-0}" >&2
    return 2
  fi
  [ "$rc" -eq 0 ] || return 1
  [ "$result" -ne 0 ] || printf 'time-budget: ok %s\n' "$measured"
  return "$result"
}

# ---- --run --------------------------------------------------------------------
# _precommit_log_has_skip LOG MSYS: suite 全体の skip（行頭の ○ skip。MSYS・selftest では字下げも）があれば 0
_precommit_log_has_skip() {
  local circle
  circle="$(printf '\342\227\213')"
  LC_ALL=C awk -v c="$circle" -v msys="$2" '
    { l = $0; sub(/\r$/, "", l); if (msys == 1) sub(/^[ \t]+/, "", l)
      if (index(l, c) == 1) { rest = substr(l, length(c) + 1); if (rest ~ /^[ \t]+skip([ \t:]|$)/) f = 1 } }
    END { exit f ? 0 : 1 }
  ' "$1"
}

# _precommit_report_tail LOG: 赤・実行できなかった suite の出力の末尾を字下げして出す
_precommit_report_tail() {
  tail -n 30 "$1" 2>/dev/null | sed 's/^/    | /'
}

# _precommit_drop_worktree REPO WT: この実行が作った一時 worktree だけを外す。リポジトリ全体の
# `git worktree prune` はしない（取り外したボリューム上の別の worktree の登録まで消しうる）
_precommit_drop_worktree() {
  if git -C "$1" worktree remove --force "$2/tree" >/dev/null 2>&1; then
    rm -rf "$2"
  else
    printf 'precommit-suites: 一時 worktree を外せませんでした（git -C %s worktree remove --force %s を手で実行する）\n' "$1" "$2/tree" >&2
  fi
}

# _precommit_log_line LOG PREFIX [NEEDLE]: PREFIX で始まり（NEEDLE があればそれも含む）行があれば 0
_precommit_log_line() {
  LC_ALL=C awk -v p="$2" -v n="${3:-}" 'index($0, p) == 1 && (n == "" || index($0, n)) { f = 1 } END { exit f ? 0 : 1 }' "$1"
}

# _precommit_run_public_layout REPO TMP LOGDIR SUITES TREE: 一覧を決めた時点の index（TREE）を一時 commit に
# 固めた detached worktree で public-layout を回す。結果を TMP/pl.result（PASS / FAIL rc=N / NOT-RUN <理由>）へ。
# 合成配置の run-all は対象 suite の出力もそのまま流すので、判定は public-layout 自身の行（行頭 `✗ public-layout: ` /
# `✓ public-layout: `）と内側の要約行（`suites: … skipped=N …`）だけで行い、対象 suite が出した文言には反応しない
_precommit_run_public_layout() {
  local repo="$1" tmp="$2" logdir="$3" suites="$4" tree="$5" commit base wt rc=0 log skipped
  log="$logdir/public-layout.log"
  : >"$log"
  printf 'precommit-suite command: FF_PUBLIC_LAYOUT_SUITES=%q bash <staged を固めた一時 worktree>/%s/public-layout/verify.sh\n' "$suites" "$_PRECOMMIT_TESTS_REL"
  if [ ! -d "$repo/plugins/ff-dev-toolkit/mcp/node_modules" ]; then
    echo "NOT-RUN mcp/node_modules がありません（npm ci --prefix ${repo}/plugins/ff-dev-toolkit/mcp を先に実行）" >"$tmp/pl.result"; return 0
  fi
  if [ -z "$tree" ]; then
    echo 'NOT-RUN index を tree に固められません（git write-tree）' >"$tmp/pl.result"; return 0
  fi
  if git -C "$repo" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    commit="$(GIT_AUTHOR_NAME=precommit-suites GIT_AUTHOR_EMAIL=precommit-suites@localhost \
      GIT_COMMITTER_NAME=precommit-suites GIT_COMMITTER_EMAIL=precommit-suites@localhost \
      git -C "$repo" commit-tree --no-gpg-sign "$tree" -p HEAD -m 'precommit-suites: staged snapshot (no ref)' 2>>"$log")" || commit=''
  else
    commit="$(GIT_AUTHOR_NAME=precommit-suites GIT_AUTHOR_EMAIL=precommit-suites@localhost \
      GIT_COMMITTER_NAME=precommit-suites GIT_COMMITTER_EMAIL=precommit-suites@localhost \
      git -C "$repo" commit-tree --no-gpg-sign "$tree" -m 'precommit-suites: staged snapshot (no ref)' 2>>"$log")" || commit=''
  fi
  if [ -z "$commit" ]; then
    echo 'NOT-RUN 一時 commit を作れません（git commit-tree）' >"$tmp/pl.result"; return 0
  fi
  # public-layout の合成先と同じ置き場（TMPDIR と /tmp の外）に置く
  base="${XDG_CACHE_HOME:-$HOME/.cache}/ff-dev-toolkit"
  if ! mkdir -p "$base" 2>>"$log" || ! wt="$(mktemp -d "$base/precommit-snapshot.XXXXXX" 2>>"$log")"; then
    echo "NOT-RUN 一時 worktree の置き場を作れません: ${base}" >"$tmp/pl.result"; return 0
  fi
  if ! git -C "$repo" -c core.hooksPath=/dev/null worktree add -q --detach "$wt/tree" "$commit" >>"$log" 2>&1; then
    rm -rf "$wt"
    echo 'NOT-RUN 一時 commit の worktree を作れません（git worktree add）' >"$tmp/pl.result"; return 0
  fi
  if ! mkdir -p "$wt/tree/plugins/ff-dev-toolkit/mcp" \
    || ! cp -R "$repo/plugins/ff-dev-toolkit/mcp/node_modules" "$wt/tree/plugins/ff-dev-toolkit/mcp/node_modules" 2>>"$log"; then
    _precommit_drop_worktree "$repo" "$wt"
    echo 'NOT-RUN 一時 worktree へ mcp/node_modules をコピーできません' >"$tmp/pl.result"; return 0
  fi
  ( cd "$wt/tree" && FF_PUBLIC_LAYOUT_SUITES="$suites" bash "$wt/tree/${_PRECOMMIT_TESTS_REL}/public-layout/verify.sh" ) >>"$log" 2>&1 </dev/null || rc=$?
  _precommit_drop_worktree "$repo" "$wt"
  skipped="$(LC_ALL=C awk '/^suites: total=[0-9]+ / { v = $0 } END { if (v != "" && match(v, /skipped=[0-9]+/)) print substr(v, RSTART + 8, RLENGTH - 8) }' "$log")"
  if [ "$rc" -eq 2 ]; then
    echo 'NOT-RUN 並走中の全件ゲートなどで合成配置の run-all.sh が止まった（rc=2）' >"$tmp/pl.result"
  elif [ "$rc" -ne 0 ]; then
    if _precommit_log_line "$log" '✗ public-layout: 合成した公開配置で'; then
      echo "FAIL rc=${rc}" >"$tmp/pl.result"
    elif _precommit_log_line "$log" '✗ public-layout: ' '（検査不成立）'; then
      echo "NOT-RUN public-layout の検査不成立（rc=${rc}）" >"$tmp/pl.result"
    else
      echo "FAIL rc=${rc}" >"$tmp/pl.result"
    fi
  elif [ -n "$skipped" ] && [ "$skipped" != 0 ]; then
    echo "NOT-RUN 合成配置で suite 全体が skip した（skipped=${skipped}）" >"$tmp/pl.result"
  elif _precommit_log_line "$log" '✓ public-layout: 合成した公開配置で緑'; then
    echo PASS >"$tmp/pl.result"
  else
    echo 'NOT-RUN public-layout の完了行が無い（skip など）' >"$tmp/pl.result"
  fi
  return 0
}

# _precommit_check_tree REPO START_TREE MODE: 一覧を集める前に固めた tree と今の index を比べる。0=同じ、2=変わった・固められない
_precommit_check_tree() {
  local now
  now="$(git -C "$1" write-tree 2>/dev/null)" || now=''
  [ -z "$2" ] || [ "$2" != "$now" ] || return 0
  printf 'precommit-suites 未検査: 実行中に index が変わったか tree に固められない（一覧・回した内容と commit される内容が一致しない。stage し直したら %s を回し直す）\n' "$3" >&2
  return 2
}

# _precommit_list_summary RESULT TOTAL: 一覧の要約行。未検査・違反の回に「対象なし」「run N」だけを出さない
_precommit_list_summary() {
  case "$1" in
    0) if [ "$2" -eq 0 ]; then echo 'precommit-suites: none（対象なし）'; else printf 'precommit-suites: run %s\n' "$2"; fi ;;
    1) printf 'precommit-suites: violation run %s（SKILL 本線の容量超過か、依存の宣言の食い違いがある。commit へ進まない）\n' "$2" ;;
    *) printf 'precommit-suites: undetermined run %s（判定できなかった種別・判定器・一致確認がある。対象なし・違反なしとは書かない）\n' "$2" ;;
  esac
}

# ---- 入口 -----------------------------------------------------------------------
precommit_suites_scan() {
  local repo="${1:-.}" mode="${2:-}" tmp kind suite last_kind='' hit_rc result=0 total=0 failed=0 notrun=0
  local kinds path rc verdict logdir='' wsl_lib pl_suites start_tree='' targets
  local is_selftest=0 skip_msys=0 skip_rc=0 skip_err_rc=0 wt_rc=0 has_selftest=0 budget_rc=0 heavy_kinds
  case "$mode" in '' | --light | --run) ;; *) printf 'precommit-suites: 不明な引数: %s（--light か --run だけを受ける）\n' "$mode" >&2; return 2 ;; esac
  repo="$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null)" || {
    echo 'precommit-suites 未検査: リポジトリルートを取得できません' >&2; return 2;
  }
  if [ ! -d "$repo/${_PRECOMMIT_TESTS_REL}" ]; then
    echo 'precommit-suites: none（plugins/ff-dev-toolkit/tests を持つソースリポジトリではない）'; return 0
  fi
  tmp="$(mktemp -d)" || { echo 'precommit-suites 未検査: 一時領域を作れません' >&2; return 2; }
  # 一覧を集める前の index を tree に固める。種別 I はこの tree を一時 commit にし、--run を回し終えたら index が
  # 変わっていないことを確かめる（一覧の収集・判定器・suite の実行中の stage で、検査した内容と一覧・commit
  # される内容がずれるのを拾う）
  start_tree="$(git -C "$repo" write-tree 2>/dev/null)" || start_tree=''
  if ! _precommit_collect "$repo" "$tmp"; then rm -rf "$tmp"; return 2; fi
  _precommit_check_worktree "$repo" "$tmp" || result=2

  # 判定器（削除だけの回にも回すもの + 対の selftest 導出）。stdout はそのまま並べ、stderr も残す
  _precommit_run_judge "$repo" "$tmp" S "${_PRECOMMIT_TESTS_REL}/lib/skill-byte-guard.sh" skill_byte_scan
  _precommit_run_judge "$repo" "$tmp" F "${_PRECOMMIT_TESTS_REL}/lib/precommit-git-fixture.sh" git_fixture_consumer_scan
  _precommit_run_judge "$repo" "$tmp" H "${_PRECOMMIT_TESTS_REL}/lib/precommit-skip-line.sh" skip_line_precommit_scan
  _precommit_run_judge "$repo" "$tmp" P "${_PRECOMMIT_TESTS_REL}/lib/precommit-selftest-pairs.sh" selftest_pairs_list
  for kind in S F H P; do
    cat "$tmp/$kind.out"; cat "$tmp/$kind.err" >&2
  done
  case "$(cat "$tmp/S.rc")" in
    0) ;;
    1) result=1 ;;
    *) echo 'precommit-suites 未検査: SKILL 本線の容量を測れません' >&2; [ "$result" -eq 1 ] || result=2 ;;
  esac
  rc=0; _precommit_prepare_suites "$repo" "$tmp" || rc=$?
  echo "$rc" >"$tmp/suites.rc"
  _precommit_prepare_I "$repo" "$tmp"
  cat "$tmp/I.note"; cat "$tmp/I.err" >&2
  # 依存の宣言と、時間予算を測る suite（どちらも通しの検査の終わりで赤になっていたもの）
  rc=0; _precommit_depends_scan "$repo" "$tmp" "$start_tree" || rc=$?
  case "$rc" in 0) ;; 1) result=1 ;; *) [ "$result" -eq 1 ] || result=2 ;; esac
  _precommit_prepare_budget "$repo" "$tmp" || { [ "$result" -eq 1 ] || result=2; }
  cat "$tmp/budget.note"

  # 固定表を上から読み、当たった種別の suite を集める（重複は種別をまとめる）
  precommit_suites_table >"$tmp/table"
  : >"$tmp/sel.raw"
  while read -r kind suite || [ -n "$kind" ]; do
    [ -n "$kind" ] || continue
    if ! declare -F "_precommit_kind_hit_${kind}" >/dev/null; then
      [ "$kind" = "$last_kind" ] || printf 'precommit-suites 未検査: 種別 %s の判定がありません\n' "$kind" >&2
      last_kind="$kind"; [ "$result" -eq 1 ] || result=2; continue
    fi
    hit_rc=0; "_precommit_kind_hit_${kind}" "$tmp" || hit_rc=$?
    case "$hit_rc" in
      0) printf '%s\t%s\n' "$suite" "$kind" >>"$tmp/sel.raw" ;;
      1) ;;
      *) [ "$kind" = "$last_kind" ] || printf 'precommit-suites 未検査: 種別 %s を判定できません\n' "$kind" >&2
         [ "$result" -eq 1 ] || result=2 ;;
    esac
    last_kind="$kind"
  done <"$tmp/table"
  # 対の selftest（導出規則は precommit-selftest-pairs.sh の selftest_pairs_list をそのまま使う）
  hit_rc=0; _precommit_collect_selftest_pairs "$tmp" || hit_rc=$?
  case "$hit_rc" in
    0)
      while IFS= read -r suite || [ -n "$suite" ]; do
        [ -n "$suite" ] || continue
        printf '%s\tselftest\n' "$suite" >>"$tmp/sel.raw"
      done <"$tmp/P.suites" ;;
    1) ;;
    *) echo 'precommit-suites 未検査: 対の selftest を判定できません' >&2
       [ "$result" -eq 1 ] || result=2 ;;
  esac
  awk -F'\t' '
    { if (!($1 in k)) { order[++n] = $1; k[$1] = $2 } else if (index("," k[$1] ",", "," $2 ",") == 0) k[$1] = k[$1] "," $2 }
    END { for (i = 1; i <= n; i++) print k[order[i]] "\t" order[i] }
  ' "$tmp/sel.raw" >"$tmp/selected"
  pl_suites="$(tr '\n' ' ' <"$tmp/I.suites")"; pl_suites="${pl_suites% }"
  while IFS="$(printf '\t')" read -r kinds suite || [ -n "$suite" ]; do
    total=$((total + 1))
    printf 'precommit-suite: %s %s/%s/verify.sh\n' "$kinds" "$_PRECOMMIT_TESTS_REL" "$suite"
  done <"$tmp/selected"
  [ -z "$pl_suites" ] || printf 'public-layout suites: %s（staged を固めた一時 commit の worktree で FF_PUBLIC_LAYOUT_SUITES に渡す。手で回すなら commit した後に回す — public-layout は HEAD を展開する）\n' "$pl_suites"

  targets="$(awk 'END { print NR }' "$tmp/budget.targets")"
  if [ -z "$mode" ]; then
    [ "$targets" = 0 ] || printf 'time-budget: pending %s（まだ測っていない。--light か --run で測る）\n' "$targets"
    _precommit_list_summary "$result" "$total"
    rm -rf "$tmp"; return "$result"
  fi

  # ---- --light / --run ----
  if [ "$mode" = --light ]; then
    # 軽量手順は A・B・C・J・E だけの回に使う。それ以外の種別の suite を回さないまま緑を返さない
    heavy_kinds="$(awk -F'\t' '
      { n = split($1, k, ","); for (i = 1; i <= n; i++) if (k[i] !~ /^[ABCJE]$/ && !(k[i] in s)) { s[k[i]] = 1; out = out (out == "" ? "" : "・") k[i] } }
      END { print out }' "$tmp/selected")" || heavy_kinds='（読めない）'
    if [ -n "$heavy_kinds" ]; then
      printf 'precommit-suites 未検査: 軽量手順で扱えない種別がある（%s）。--light ではなく --run で回す\n' "$heavy_kinds" >&2
      rm -rf "$tmp"; [ "$result" -eq 1 ] && return 1; return 2
    fi
  fi
  if [ -s "$tmp/mismatch" ]; then
    echo 'precommit-suites 未検査: index と作業ツリーが食い違うので suite を回しません（手順 6）' >&2
    _precommit_list_summary "$result" "$total"
    rm -rf "$tmp"; return "$result"
  fi
  if [ "$total" -eq 0 ] && [ "$targets" = 0 ]; then
    _precommit_check_tree "$repo" "$start_tree" "$mode" || { [ "$result" -eq 1 ] || result=2; }
    _precommit_list_summary "$result" 0
    rm -rf "$tmp"; return "$result"
  fi
  wsl_lib="$repo/plugins/ff-dev-toolkit/scripts/lib/wsl-notice.sh"
  if [ ! -s "$wsl_lib" ]; then
    printf 'precommit-suites 未検査: skip の判定に使う %s がありません\n' "$wsl_lib" >&2
    rm -rf "$tmp"; [ "$result" -eq 1 ] && return 1; return 2
  fi
  PRECOMMIT_MSYS=0
  # shellcheck source=../../scripts/lib/wsl-notice.sh
  if ( . "$wsl_lib" && ff_host_is_msys "${OSTYPE:-}" ); then PRECOMMIT_MSYS=1; fi
  logdir="$(mktemp -d)" || { echo 'precommit-suites 未検査: ログの置き場を作れません' >&2; rm -rf "$tmp"; return 2; }
  _precommit_run_budget "$repo" "$tmp" "$logdir" || budget_rc=$?
  if [ "$mode" = --light ]; then : >"$tmp/selected"; fi
  while IFS="$(printf '\t')" read -r kinds suite || [ -n "$suite" ]; do
    is_selftest=0; skip_msys="$PRECOMMIT_MSYS"
    case ",$kinds," in *,selftest,*) is_selftest=1; skip_msys=1; has_selftest=1 ;; esac
    path="${_PRECOMMIT_TESTS_REL}/${suite}/verify.sh"
    if [ "$suite" = public-layout ]; then
      _precommit_run_public_layout "$repo" "$tmp" "$logdir" "$pl_suites" "$start_tree"
      verdict="$(cat "$tmp/pl.result")"
    else
      printf 'precommit-suite command: bash %q\n' "$path"
      if [ ! -f "$repo/$path" ]; then
        verdict='NOT-RUN suite がありません'
      elif [ "$is_selftest" -eq 1 ] && { ! git --literal-pathspecs -C "$repo" diff --quiet -- "$path" || ! _precommit_check_worktree_quiet "$repo" "$tmp" acmrt; }; then
        verdict='NOT-RUN 実行前に対または staged 対象が作業ツリーで変更された'
      else
        rc=0
        if [ "$is_selftest" -eq 1 ]; then
          # 対の selftest は stdout 末尾改行なし + stderr SKIP の連結で見落とさないよう別ストリームで検査する
          ( cd "$repo" && bash "$repo/$path" ) >"$logdir/${suite}.out" 2>"$logdir/${suite}.err" </dev/null || rc=$?
          cat "$logdir/${suite}.out" "$logdir/${suite}.err" >"$logdir/${suite}.log" 2>/dev/null || : >"$logdir/${suite}.log"
        else
          ( cd "$repo" && bash "$repo/$path" ) >"$logdir/${suite}.log" 2>&1 </dev/null || rc=$?
        fi
        if [ "$rc" -eq 2 ] && [ "$suite" = run-all ]; then
          verdict='NOT-RUN 観測を隔離できない（rc=2。ログの「復帰:」行に従う）'
        elif [ "$rc" -ne 0 ]; then
          verdict="FAIL rc=${rc}"
        else
          skip_rc=0
          if [ "$is_selftest" -eq 1 ]; then
            _precommit_log_has_skip "$logdir/${suite}.out" 1 || skip_rc=$?
            if [ "$skip_rc" -eq 1 ]; then
              skip_err_rc=0
              _precommit_log_has_skip "$logdir/${suite}.err" 1 || skip_err_rc=$?
              skip_rc="$skip_err_rc"
            fi
          else
            _precommit_log_has_skip "$logdir/${suite}.log" "$skip_msys" || skip_rc=$?
          fi
          if [ "$skip_rc" -eq 0 ]; then
            if [ "$is_selftest" -eq 1 ]; then
              verdict='NOT-RUN selftest に skip が含まれる'
            else
              verdict='NOT-RUN suite 全体の skip'
            fi
          elif [ "$skip_rc" -ne 1 ]; then
            verdict="NOT-RUN ログの skip 判定に失敗（rc=${skip_rc}）"
          elif [ "$is_selftest" -eq 1 ] && { ! git --literal-pathspecs -C "$repo" diff --quiet -- "$path" || ! _precommit_check_worktree_quiet "$repo" "$tmp" acmrt; }; then
            verdict='NOT-RUN 実行中に対または staged 対象が変更された'
          else
            verdict=PASS
          fi
        fi
      fi
    fi
    case "$verdict" in
      PASS) printf 'precommit-suite result: PASS %s\n' "$path" ;;
      FAIL*) failed=$((failed + 1)); printf 'precommit-suite result: %s %s\n' "$verdict" "$path"
             _precommit_report_tail "$logdir/${suite}.log" ;;
      *) notrun=$((notrun + 1)); printf 'precommit-suite result: %s %s\n' "$verdict" "$path"
         _precommit_report_tail "$logdir/${suite}.log" ;;
    esac
  done <"$tmp/selected"
  wt_rc=0
  if [ "$has_selftest" -eq 1 ]; then
    _precommit_check_worktree_quiet "$repo" "$tmp" acmrt || wt_rc=$?
  else
    _precommit_check_worktree_quiet "$repo" "$tmp" acmr || wt_rc=$?
  fi
  rm -rf "$tmp"
  _precommit_check_tree "$repo" "$start_tree" "$mode" || { [ "$result" -eq 1 ] || result=2; }
  if [ "$wt_rc" -ne 0 ]; then
    printf 'precommit-suites 未検査: 実行中に staged 対象の作業ツリーが変わった（一覧・回した内容と commit される内容が一致しない。stage し直したら %s を回し直す）\n' "$mode" >&2
    [ "$result" -eq 1 ] || result=2
  fi
  if [ "$failed" -eq 0 ] && [ "$notrun" -eq 0 ] && [ "$budget_rc" -eq 0 ]; then
    rm -rf "$logdir"
    if [ "$mode" = --light ]; then
      case "$result" in
        0) printf 'precommit-suites: light ok（依存の宣言と時間予算だけ。時間を測った suite は %s 本。固定表の %s suite は回していない）\n' "$targets" "$total" ;;
        1) echo 'precommit-suites: light violation（SKILL 本線の容量超過か、依存の宣言の食い違いがある。commit へ進まない）' ;;
        *) echo 'precommit-suites: light undetermined（判定できなかった種別・判定器がある。違反なしとは書かない）' ;;
      esac
      return "$result"
    fi
    case "$result" in
      0) printf 'precommit-suites: ok %s\n' "$total" ;;
      1) printf 'precommit-suites: violation（回した %s suite は PASS。SKILL 本線の容量超過か、依存の宣言の食い違いがある）\n' "$total" ;;
      *) printf 'precommit-suites: undetermined（回した %s suite は PASS。判定できなかった種別・判定器がある）\n' "$total" ;;
    esac
    return "$result"
  fi
  case "$budget_rc" in
    0) printf 'precommit-suites: failed %s not-run %s（全出力: %s）\n' "$failed" "$notrun" "$logdir" ;;
    1) printf 'precommit-suites: failed %s not-run %s time-budget over（全出力: %s）\n' "$failed" "$notrun" "$logdir"; result=1 ;;
    *) printf 'precommit-suites: failed %s not-run %s time-budget undetermined（全出力: %s）\n' "$failed" "$notrun" "$logdir" ;;
  esac
  [ "$failed" -eq 0 ] || result=1
  [ "$result" -ne 0 ] || result=2
  return "$result"
}
