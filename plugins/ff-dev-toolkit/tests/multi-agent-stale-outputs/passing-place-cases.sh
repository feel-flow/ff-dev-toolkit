#!/usr/bin/env bash
# 空振り検出: 案内の検査を外して固定文に戻すと、通るパスの再検査か
# 案内不能の文言が赤。祖先を名乗らない拒否に戻すと祖先名の検査が赤。
# 所有 marker の一致を外すと、別リポジトリの marker を案内する。
# 本人側の置き場を固定の名前へ戻すと、印の無い中身がある回で案内できなくなり 14 件中 6 件が赤
# （Issue `#3416`。無変異 14/0。2026-12-26 macOS 実測）。marker の照合を外す / 判定の出なかった回でも
# 切り替える / Windows の原因の行を出さない / 持ち主が違う祖先で案内しない / 退避の前の検査へ task を
# 渡さない / explore でも切り替える / project 設定の出力先でも切り替える、の各変異は 1 件ずつ赤。
# mktemp のパスを物理パスへ戻さないと、symlink の /tmp では祖先検査が無言で落ちる。
# pipefail-inherited: verify.sh が set -euo pipefail の下で source する。
run_passing_place_cases() {
  local work="$TMP/passing-place" bad_dir good_dir repo log suggested prepared
  local foreign_repo kept_repo kept home_base again expected
  rm -rf "$work"
  mkdir -p "$work"
  # mktemp の 700 の下に 777 を置くと、上の本人専用ディレクトリが危険を打ち消す。
  # /tmp 直下の 777 だけが、上に本人専用の祖先を持たない拒否になる。
  # macOS の /tmp は /private/tmp への symlink なので、検査へ渡す前に物理パスへ戻す。
  bad_dir="$(mktemp -d /tmp/ff-boundary-bad.XXXXXX)"
  good_dir="$(mktemp -d /tmp/ff-boundary-good.XXXXXX)"
  bad_dir="$(CDPATH='' cd -P -- "$bad_dir" && pwd -P)"
  good_dir="$(CDPATH='' cd -P -- "$good_dir" && pwd -P)"
  repo="$bad_dir/repo"
  mkdir -p "$repo"
  repo="$(CDPATH='' cd -P -- "$repo" && pwd -P)"
  home_base="$good_dir/.config/ff-dev-toolkit/review"
  # 以前の版が案内していた固定の置き場に、印の無い中身が残っている状態で測る。
  (umask 077; mkdir -p "$good_dir/.config/ff-dev-toolkit/tmp/review-output")
  printf 'old\n' > "$good_dir/.config/ff-dev-toolkit/tmp/review-output/old.md"

  if ff_review_output_windows || [[ ! -d /tmp || ! -k /tmp || ! -w /tmp ]]; then
    ok "POSIX の共有一時領域の案内は、sticky で書ける /tmp があるときだけ測る"
  else
    chmod 777 "$bad_dir"
    log="$work/named.log"
    (
      HOME="$good_dir"
      ff_review_output_ancestors "$bad_dir/repo/out" "$repo"
    ) >"$log" 2>&1 || true
    suggested="$(sed -n 's/^       Next: --output-dir \(.*\) passes the output boundary (checked before this line was printed)\.$/\1/p' "$log")"
    prepared=""
    if [[ -n "$suggested" ]]; then
      prepared="$(IN_GIT_REPO=false ff_review_output_prepare "$repo" "$suggested" true review 2>"$work/prepare.err")" || prepared=""
    fi
    if grep -qF "ancestor is writable by another user: ${bad_dir}" "$log" \
      && [[ "$suggested" == "$home_base/"* ]] \
      && [[ -d "$suggested" && ! -e "$repo/.review-results" ]] \
      && [[ "$prepared" == "$suggested" ]] \
      && FF_REVIEW_OUTPUT_SUGGESTING=true ff_review_output_ancestors "$suggested" >/dev/null 2>&1 \
      && FF_REVIEW_OUTPUT_SUGGESTING=true ff_review_output_private "$suggested" true >/dev/null 2>&1; then
      ok "拒否文は危険な祖先と、検査を通ったディレクトリを名指しする"
    else
      bad "通る置き場の案内が検査と一致しない: ${suggested:-<none>}"
      sed 's/^/    | /' "$log" >&2
      [[ ! -s "$work/prepare.err" ]] || sed 's/^/    prep| /' "$work/prepare.err" >&2
    fi

    log="$work/again.log"
    (
      HOME="$good_dir"
      ff_review_output_ancestors "$bad_dir/repo/out" "$repo"
    ) >"$log" 2>&1 || true
    again="$(sed -n 's/^       Next: --output-dir \(.*\) passes the output boundary (checked before this line was printed)\.$/\1/p' "$log")"
    if [[ -n "$suggested" && "$again" == "$home_base/"* && "$again" != "$suggested" && -d "$again" ]]; then
      ok "使用中の置き場があっても、次の拒否は別の新しいディレクトリを名指しする"
    else
      bad "次の拒否が新しい置き場を名指ししない: ${suggested:-<none>} → ${again:-<none>}"
      sed 's/^/    | /' "$log" >&2
    fi

    log="$work/implement.log"
    (
      HOME="$good_dir"
      ff_review_output_ancestors "$bad_dir/repo/out" "$repo" implement
    ) >"$log" 2>&1 || true
    if grep -qF 'no directory that passes the output boundary could be named' "$log" \
      && ! grep -qF "Next: --output-dir " "$log"; then
      ok "implement はリポジトリの外にある置き場を案内しない"
    else
      bad "implement がリポジトリの外を案内した"
      sed 's/^/    | /' "$log" >&2
    fi

    # 持ち主が違う祖先。ほかの利用者のフォルダーは作れないので、/usr の持ち主の読み取りだけを置き換える。
    log="$work/owner.log"
    if [[ -O /usr ]]; then
      ok "持ち主が違う祖先の案内は、/usr が本人のものでない環境でだけ測る"
    else
      (
        HOME="$good_dir"
        eval "$(declare -f ff_review_output_stat | sed '1s/ff_review_output_stat/passing_place_real_stat/')"
        ff_review_output_stat() {
          if [[ "$1" == /usr && "$2" == uid ]]; then echo 12345; else passing_place_real_stat "$@"; fi
        }
        ff_review_output_ancestors /usr/out "$repo"
      ) >"$log" 2>&1 || true
      suggested="$(sed -n 's/^       Next: --output-dir \(.*\) passes the output boundary (checked before this line was printed)\.$/\1/p' "$log")"
      if grep -qF 'ancestor is owned by another user: /usr' "$log" && [[ "$suggested" == "$home_base/"* && -d "$suggested" ]]; then
        ok "持ち主が違う祖先の拒否も、検査を通ったディレクトリを名指しする"
      else
        bad "持ち主が違う祖先の拒否に案内が無い: ${suggested:-<none>}"
        sed 's/^/    | /' "$log" >&2
      fi
    fi

    # 切り替えるのはレビューの組み込みの既定だけ。explore・implement・project 設定の出力先は止まる。
    # implement は、旧版の結果が残る既定の場所で測る（退避の前の検査も、外の置き場を案内しない）。
    ff_git_fixture_init "$bad_dir/tasks" passing-place test@example.com
    for expected in explore configured implement; do
      log="$work/no-redirect-$expected.log"
      (
        HOME="$good_dir"
        get_default_output_dir() { echo "$REPO_ROOT/.$1-results"; }
        REPO_ROOT="$(CDPATH='' cd -P -- "$bad_dir/tasks" && pwd -P)" TASK_TYPE="$expected" OUTPUT_DIR_SOURCE='plugin default'
        OUTPUT_DIR_EXPLICIT=false RESUME=false ARCHIVE_ONLY=false INVOCATION_DISPLAY='' INVOCATION_ARGV=()
        if [[ "$expected" == configured ]]; then TASK_TYPE=review; OUTPUT_DIR_SOURCE='project config'; fi
        OUTPUT_DIR="$(get_default_output_dir "$TASK_TYPE")"
        if [[ "$expected" == implement ]]; then mkdir "$OUTPUT_DIR"; chmod 755 "$OUTPUT_DIR"; echo old > "$OUTPUT_DIR/old.md"; fi
        no_redirect_rc=0
        prepare_output_namespace || no_redirect_rc=$?
        printf 'result=%s:%s:%s\n' "$no_redirect_rc" "$OUTPUT_DIR_EXPLICIT" "${OUTPUT_DIR##*/}"
      ) >"$log" 2>&1 || true
      case "$expected" in configured) prepared=.review-results ;; *) prepared=".${expected}-results" ;; esac
      if grep -qxF "result=1:false:${prepared}" "$log" \
        && grep -qF "ancestor is writable by another user: ${bad_dir}" "$log" \
        && { [[ "$expected" != implement ]] || ! grep -qF 'Next: --output-dir ' "$log"; }; then
        ok "レビューの組み込みの既定でない回（${expected}）は、切り替えずに止まる"
      else
        bad "レビューの組み込みの既定でない回（${expected}）の扱いが違う"
        sed 's/^/    | /' "$log" >&2
      fi
    done

    # marker の照合は、祖先が通る場所にあるリポジトリの既定の出力先で測る。
    kept_repo="$good_dir/kept"
    foreign_repo="$good_dir/foreign"
    kept="$kept_repo/.review-results"
    (umask 077; mkdir -p "$kept" "$foreign_repo")
    for expected in foreign own; do
      if [[ "$expected" == own ]]; then
        ff_review_output_marker "$kept_repo" "$kept" > "$kept/.multi-agent-output-owner"
      else
        ff_review_output_marker "$foreign_repo" "$kept" > "$kept/.multi-agent-output-owner"
      fi
      chmod 600 "$kept/.multi-agent-output-owner"
      log="$work/marker-$expected.log"
      (
        HOME="$good_dir"
        ff_review_output_ancestors "$bad_dir/repo/out" "$kept_repo"
      ) >"$log" 2>&1 || true
      suggested="$(sed -n 's/^       Next: --output-dir \(.*\) passes the output boundary (checked before this line was printed)\.$/\1/p' "$log")"
      if [[ "$expected" == own && "$suggested" == "$kept" ]]; then
        ok "このリポジトリの所有 marker がある既定の置き場は案内する"
      elif [[ "$expected" == foreign && "$suggested" == "$home_base/"* ]]; then
        ok "別リポジトリの所有 marker がある置き場は案内せず、新しい置き場を案内する"
      else
        bad "所有 marker（${expected}）の置き場の案内が違う: ${suggested:-<none>}"
        sed 's/^/    | /' "$log" >&2
      fi
    done

    # リポジトリ自体を消すと、祖先の検査が危険な親へ届く前に戻る。
    rm -rf "$good_dir/.config" "$repo/.review-results"
    chmod 777 "$good_dir"
    log="$work/unnamed.log"
    (
      HOME="$good_dir"
      ff_review_output_ancestors "$bad_dir/repo/out" "$repo"
    ) >"$log" 2>&1 || true
    if grep -qF 'no directory that passes the output boundary could be named' "$log" \
      && ! grep -qF 'Next: --output-dir ' "$log" \
      && [[ ! -e "$good_dir/.config" && ! -e "$repo/.review-results" ]]; then
      ok "通る置き場が無いときは、通らないパスを案内しない"
    else
      bad "通らない置き場を案内した、または案内不能を言っていない"
      sed 's/^/    | /' "$log" >&2
    fi
  fi

  log="$work/windows.log"
  (
    HOME="$good_dir"
    ff_knowledge_storage() {
      case "$1" in
        "$bad_dir"|"$bad_dir"/*)
          printf 'knowledge-read: 止めた場所: %s — stub\n' "$1" >&2
          return 2 ;;
      esac
      return 0
    }
    ff_knowledge_windows_acl() { return 0; }
    OSTYPE=msys ff_review_output_ancestors "$bad_dir/leaf" "$repo"
  ) >"$log" 2>&1 || true
  suggested="$(sed -n 's/^       Next: --output-dir \(.*\) passes the output boundary (checked before this line was printed)\.$/\1/p' "$log")"
  if grep -qF 'an ancestor is not owned' "$log" \
    && [[ "$suggested" == "$home_base/"* && -d "$suggested" ]]; then
    ok "Windows の祖先拒否は、検査を通った本人の置き場だけを名指しする"
  else
    bad "Windows の祖先拒否が通った置き場を名指ししない: ${suggested:-<none>}"
    sed 's/^/    | /' "$log" >&2
  fi

  log="$work/windows-unnamed.log"
  (
    HOME="$good_dir"
    ff_knowledge_storage() {
      printf 'knowledge-read: 止めた場所: %s — stub\n' "$1" >&2
      return 2
    }
    ff_knowledge_windows_acl() { return 0; }
    OSTYPE=msys ff_review_output_ancestors "$bad_dir/leaf" "$repo"
  ) >"$log" 2>&1 || true
  if grep -qF 'no directory that passes the output boundary could be named' "$log" \
    && ! grep -qF 'Next: --output-dir ' "$log"; then
    ok "Windows で通る置き場が無いときは、通らないパスを案内しない"
  else
    bad "Windows の祖先拒否が通らない置き場を案内した"
    sed 's/^/    | /' "$log" >&2
  fi

  # 既定の出力先からの切り替えは、祖先への判定が出た回だけ。helper が答えなかった回は切り替えない。
  # 出力先を作る処理は置き換えて、切り替えるかどうかの判定だけを測る（実機の Windows は測っていない）。
  for expected in verdict silent; do
    log="$work/windows-redirect-$expected.log"
    (
      HOME="$good_dir"
      OSTYPE=msys
      REPO_ROOT="$repo" TASK_TYPE=review OUTPUT_DIR=.review-results OUTPUT_DIR_EXPLICIT=false
      RESUME=false ARCHIVE_ONLY=false INVOCATION_DISPLAY='' INVOCATION_ARGV=()
      ff_review_output_prepare() { printf '%s\n' "$2"; }
      shell_quote() { printf '%s' "$1"; }
      ff_knowledge_windows_acl() { return 0; }
      ff_knowledge_storage() {
        case "$1" in "$bad_dir"|"$bad_dir"/*) ;; *) return 0 ;; esac
        if [[ "$expected" == verdict ]]; then
          printf 'knowledge-read: 止めた場所: %s — stub\n' "$1" >&2
        else
          printf 'knowledge-read: stub: no answer\n' >&2
        fi
        return 2
      }
      redirect_rc=0
      redirect_refused_default_output .review-results || redirect_rc=$?
      printf 'result=%s:%s:%s\n' "$redirect_rc" "$OUTPUT_DIR_EXPLICIT" "$OUTPUT_DIR"
    ) >"$log" 2>&1 || true
    if [[ "$expected" == verdict ]] && grep -qF "result=0:true:${home_base}/" "$log" \
      && grep -qxF "knowledge-read: 止めた場所: ${repo} — stub" "$log" && grep -qF '(named above)' "$log"; then
      ok "Windows の祖先拒否では、原因の場所を出して、既定の出力先から新しい置き場へ切り替える"
    elif [[ "$expected" == silent ]] && grep -qxF 'result=1:false:.review-results' "$log"; then
      ok "Windows で権限を確かめられなかった回は、既定の出力先から切り替えない"
    else
      bad "Windows の切り替えの判定が違う（${expected}）"
      sed 's/^/    | /' "$log" >&2
    fi
  done
  rm -rf "$bad_dir" "$good_dir"
}
