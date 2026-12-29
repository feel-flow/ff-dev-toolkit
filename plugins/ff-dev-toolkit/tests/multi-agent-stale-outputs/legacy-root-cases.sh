#!/usr/bin/env bash
# Issue `#2514`: a pre-boundary (`#2429`) unmarked default root, and sticky shared temp ancestors.
run_legacy_root_cases() {
  local before area got legacy_count

  # Sticky bit: BSD stat %Lp dropped it, so macOS refused every /private/tmp/... output.
  mkdir -p "$TMP/sticky-probe"
  chmod 1777 "$TMP/sticky-probe"
  if [[ "$(ff_review_output_stat "$TMP/sticky-probe" mode)" == 1777 \
        && "$(ff_review_output_stat "$REPO" mode)" != 0* ]]; then
    ok 'mode stat keeps the sticky bit and one spelling on GNU and BSD stat'
  else
    bad "mode stat lost the sticky bit or kept a leading zero: $(ff_review_output_stat "$TMP/sticky-probe" mode)"
  fi
  chmod 700 "$TMP/sticky-probe"

  # The reported case on the real host temp root (/tmp is sticky on Linux and macOS).
  if [[ ! -d /tmp || ! -k /tmp || ! -w /tmp ]]; then
    ok 'host /tmp is not a writable sticky directory; real-host sticky case not applicable'
    ok 'host /tmp is not a writable sticky directory; non-sticky control not applicable'
  elif area="$(mktemp -d /tmp/ff-sticky-output.XXXXXX 2>/dev/null)" && [[ -d "$area" && -O "$area" ]]; then
    if got="$(ff_review_output_prepare "$REPO" "$area/output" true review 2>"$TMP/sticky-host.err")" \
       && [[ -f "$got/.multi-agent-output-owner" ]]; then
      ok 'explicit output under a private dir in sticky /tmp is accepted'
    else
      bad "explicit output under sticky /tmp was refused: $(cat "$TMP/sticky-host.err")"
    fi
    # Control: the same chain without the sticky bit must still be refused.
    if (
      ff_review_output_stat() {
        local result gnu bsd
        case "$2" in mode) gnu=%a; bsd=%Lp ;; uid) gnu=%u; bsd=%u ;; *) return 1 ;; esac
        result="$(stat -c "$gnu" "$1" 2>/dev/null)" || result="$(stat -f "$bsd" "$1" 2>/dev/null)" || return 1
        case "$result" in ''|*[!0-9]*) return 1 ;; esac
        [[ "$2" != mode ]] || result="$(printf '%o' "$((8#$result & 8#777))")"
        printf '%s\n' "$result"
      }
      ff_review_output_prepare "$REPO" "$area/control" true review
    ) >"$TMP/sticky-control.log" 2>&1 || [[ -e "$area/control" ]] \
       || ! grep -q 'ancestor is writable by another user' "$TMP/sticky-control.log"; then
      bad 'writable shared ancestor without the sticky bit was accepted'
    else
      ok 'writable shared ancestor without the sticky bit is still refused'
    fi
    rm -rf -- "$area"
  else
    bad 'sticky /tmp fixture allocation failed'
  fi

  # Pre-boundary default root: unmarked, mode 755, holding an old result.
  rm -rf "$OUT" "$REPO"/.review-results.legacy-*
  mkdir "$OUT"; chmod 755 "$OUT"
  printf 'LEGACY-RESULT\n' > "$OUT/legacy.md"
  if ff_review_output_prepare "$REPO" "$OUT" false review >"$TMP/legacy-hook.log" 2>&1 \
     || [[ "$(cat "$OUT/legacy.md")" != LEGACY-RESULT || -e "$OUT/.multi-agent-output-owner" ]] \
     || ! grep -q 'mv -- ' "$TMP/legacy-hook.log" || ! grep -q -- '--output-dir "$(mktemp -d)/output"' "$TMP/legacy-hook.log"; then
    bad 'standalone prepare (hook path) moved a legacy root or gave no pasteable next step'
  else
    ok 'standalone prepare still refuses a legacy root in place and prints pasteable next steps'
  fi

  if ff_review_output_prepare "$REPO" "$OUT" true review >"$TMP/legacy-hook-explicit.log" 2>&1 \
     || [[ "$(cat "$OUT/legacy.md")" != LEGACY-RESULT || -e "$OUT/.multi-agent-output-owner" ]]; then
    bad 'standalone prepare (explicit=true) moved a legacy root'
  else
    ok 'standalone prepare (explicit=true) still refuses a legacy root in place'
  fi

  # Explicit --output-dir pointing to the exact built-in default path (canonical,
  # trailing slash, or relative from repo root) recovers safely like the implicit default.
  before="$(count_invocations)"
  if run_review "$TMP/legacy-explicit-default.log" --output-dir "$OUT" \
     && [[ "$(count_invocations)" != "$before" ]] \
     && [[ "$(ff_review_output_stat "$OUT" mode)" == 700 && -f "$OUT/.multi-agent-output-owner" ]] \
     && got="$(find "$OUT" -maxdepth 1 -name '.prev-*-legacy' -type d)" && [[ -n "$got" ]] \
     && [[ "$(cat "$got/legacy.md")" == LEGACY-RESULT && ! -e "$got/.multi-agent-run.lock" ]] \
     && [[ -z "$(find "$REPO" -maxdepth 1 -name '.review-results.legacy-*')" ]] \
     && grep -q 'moved it unread' "$TMP/legacy-explicit-default.log"; then
    ok 'explicit --output-dir matching the built-in default recovers a legacy root unread'
  else
    bad "explicit --output-dir matching the built-in default was not recovered: $(tail -5 "$TMP/legacy-explicit-default.log")"
  fi

  rm -rf "$OUT" "$REPO"/.review-results.legacy-*
  mkdir "$OUT"; chmod 755 "$OUT"; printf 'LEGACY-SLASH\n' > "$OUT/legacy.md"
  if run_review "$TMP/legacy-explicit-slash.log" --output-dir "${OUT}/" \
     && [[ "$(ff_review_output_stat "$OUT" mode)" == 700 && -f "$OUT/.multi-agent-output-owner" ]] \
     && got="$(find "$OUT" -maxdepth 1 -name '.prev-*-legacy' -type d)" && [[ -n "$got" ]] \
     && [[ "$(cat "$got/legacy.md")" == LEGACY-SLASH ]]; then
    ok 'explicit --output-dir with trailing slash on built-in default recovers a legacy root'
  else
    bad "explicit --output-dir with trailing slash was not recovered: $(tail -5 "$TMP/legacy-explicit-slash.log")"
  fi

  rm -rf "$OUT" "$REPO"/.review-results.legacy-*
  mkdir "$OUT"; chmod 755 "$OUT"; printf 'LEGACY-REL\n' > "$OUT/legacy.md"
  if run_review "$TMP/legacy-explicit-rel.log" --output-dir ".review-results" \
     && [[ "$(ff_review_output_stat "$OUT" mode)" == 700 && -f "$OUT/.multi-agent-output-owner" ]] \
     && got="$(find "$OUT" -maxdepth 1 -name '.prev-*-legacy' -type d)" && [[ -n "$got" ]] \
     && [[ "$(cat "$got/legacy.md")" == LEGACY-REL ]]; then
    ok 'explicit relative --output-dir .review-results from repo root recovers a legacy root'
  else
    bad "explicit relative --output-dir .review-results was not recovered: $(tail -5 "$TMP/legacy-explicit-rel.log")"
  fi

  # Non-default explicit --output-dir (custom name or another task's default) is still refused in place.
  rm -rf "$REPO/custom-legacy" "$REPO/custom-legacy.legacy-"*
  mkdir "$REPO/custom-legacy"; chmod 755 "$REPO/custom-legacy"
  printf 'CUSTOM-LEGACY\n' > "$REPO/custom-legacy/legacy.md"
  if run_review "$TMP/legacy-explicit-custom.log" --output-dir "$REPO/custom-legacy" \
     || [[ "$(cat "$REPO/custom-legacy/legacy.md")" != CUSTOM-LEGACY || -e "$REPO/custom-legacy/.multi-agent-output-owner" ]] \
     || [[ -n "$(find "$REPO" -maxdepth 1 -name 'custom-legacy.legacy-*')" ]] \
     || ! grep -q -- '--output-dir "$(mktemp -d)/output"' "$TMP/legacy-explicit-custom.log"; then
    bad 'explicit --output-dir at a non-default legacy root was moved or adopted'
  else
    ok 'explicit --output-dir at a non-default legacy root is still refused without moving it'
  fi
  rm -rf "$REPO/custom-legacy"

  rm -rf "$REPO/.explore-results" "$REPO/.explore-results.legacy-"*
  mkdir "$REPO/.explore-results"; chmod 755 "$REPO/.explore-results"
  printf 'EXPLORE-LEGACY\n' > "$REPO/.explore-results/legacy.md"
  if run_review "$TMP/legacy-explicit-other-default.log" --output-dir "$REPO/.explore-results" \
     || [[ "$(cat "$REPO/.explore-results/legacy.md")" != EXPLORE-LEGACY || -e "$REPO/.explore-results/.multi-agent-output-owner" ]] \
     || [[ -n "$(find "$REPO" -maxdepth 1 -name '.explore-results.legacy-*')" ]]; then
    bad 'explicit --output-dir at another task default was moved during review'
  else
    ok 'explicit --output-dir at another task default is refused in place during review'
  fi
  rm -rf "$REPO/.explore-results"

  # Symlink ancestor pointing to the repo must NOT trigger set-aside (not even a
  # temporary move+restore) or pass prepare.
  rm -rf "$OUT" "$REPO"/.review-results.legacy-* "$REPO/link-to-repo"
  mkdir "$OUT"; chmod 755 "$OUT"; printf 'LEGACY-RESULT\n' > "$OUT/legacy.md"
  ln -s . "$REPO/link-to-repo"
  if run_review "$TMP/legacy-explicit-symlink.log" --output-dir "$REPO/link-to-repo/.review-results" \
     || [[ "$(cat "$OUT/legacy.md")" != LEGACY-RESULT || -e "$OUT/.multi-agent-output-owner" ]] \
     || [[ -n "$(find "$REPO" -maxdepth 1 -name '.review-results.legacy-*')" ]] \
     || grep -Fq 'put back unread' "$TMP/legacy-explicit-symlink.log"; then
    bad 'explicit --output-dir via symlink ancestor moved or adopted the default legacy root'
  else
    ok 'explicit --output-dir via symlink ancestor is refused without moving the default root'
  fi
  rm -f "$REPO/link-to-repo"

  # Explicit --output-dir pointing to a separate valid directory must leave a
  # legacy built-in default root untouched (never adopt it into the other output dir).
  rm -rf "$TMP/separate-valid-out"
  if run_review "$TMP/legacy-explicit-separate.log" --output-dir "$TMP/separate-valid-out" \
     && [[ "$(cat "$OUT/legacy.md")" == LEGACY-RESULT && ! -e "$OUT/.multi-agent-output-owner" ]] \
     && [[ -z "$(find "$TMP/separate-valid-out" -maxdepth 1 -name '.prev-*-legacy')" ]] \
     && [[ -z "$(find "$REPO" -maxdepth 1 -name '.review-results.legacy-*')" ]]; then
    ok 'explicit --output-dir at a separate valid path leaves a legacy default root untouched'
  else
    bad 'explicit --output-dir at a separate valid path disturbed the legacy default root'
  fi
  rm -rf "$TMP/separate-valid-out"

  before="$(count_invocations)"
  if run_review "$TMP/legacy-default.log" \
     && [[ "$(count_invocations)" != "$before" ]] \
     && [[ "$(ff_review_output_stat "$OUT" mode)" == 700 && -f "$OUT/.multi-agent-output-owner" ]] \
     && got="$(find "$OUT" -maxdepth 1 -name '.prev-*-legacy' -type d)" && [[ -n "$got" ]] \
     && [[ "$(cat "$got/legacy.md")" == LEGACY-RESULT && ! -e "$got/.multi-agent-run.lock" ]] \
     && grep -q 'moved it unread' "$TMP/legacy-default.log"; then
    ok 'implicit default legacy root is moved unread under the new private root and the run proceeds'
  else
    bad "implicit default legacy root was not recovered: $(tail -5 "$TMP/legacy-default.log")"
  fi
  legacy_count="$(find "$REPO" -maxdepth 1 -name '.review-results.legacy-*' | wc -l | tr -d ' ')"
  if [[ "$legacy_count" == 0 ]]; then ok 'no set-aside sibling is left beside the default root'
  else bad "set-aside sibling left beside the default root: ${legacy_count}"; fi

  # A marked root that later lost its private mode is not legacy: keep refusing in place.
  chmod 755 "$OUT"
  before="$(count_invocations)"
  if run_review "$TMP/legacy-marked.log" || [[ "$(count_invocations)" != "$before" ]] \
     || [[ ! -f "$OUT/.multi-agent-output-owner" ]] || ! grep -q 'chmod 700 ' "$TMP/legacy-marked.log" \
     || [[ -n "$(find "$REPO" -maxdepth 1 -name '.review-results.legacy-*')" ]]; then
    bad 'marked root with a widened mode was moved or accepted'
  else
    ok 'marked root with a widened mode is refused in place (no recovery)'
  fi
  chmod 700 "$OUT"

  # Exclusions, driven through the orchestrator entry (prepare_output_namespace).
  legacy_ns() { # <log> <output>
    ( REPO_ROOT="$REPO"; TASK_TYPE=review; OUTPUT_DIR_EXPLICIT=false; OUTPUT_DIR="$2"
      get_default_output_dir() { echo "${REPO_ROOT}/.review-results"; }
      prepare_output_namespace ) >"$1" 2>&1
  }
  legacy_plant() { rm -rf "$1"; mkdir "$1"; chmod 755 "$1"; printf 'LEGACY-RESULT\n' > "$1/legacy.md"; }
  no_sibling() { [[ -z "$(find "$REPO" -maxdepth 1 -name "${1##*/}.legacy-*")" ]]; }

  # A project-config output_dir is implicit too, but it is not the built-in default.
  if legacy_ns "$TMP/legacy-git.log" "$REPO/.git" || [[ ! -f "$REPO/.git/HEAD" ]] || ! no_sibling "$REPO/.git"; then
    bad 'config output_dir .git was moved before Git-admin authorization'
  else ok 'config output_dir .git is refused in place (never set aside)'; fi
  legacy_plant "$REPO/reviews"
  if [[ -n "$(ff_review_output_set_aside_legacy "$REPO" "$REPO/reviews" 2>/dev/null)" ]] \
     || [[ "$(cat "$REPO/reviews/legacy.md")" != LEGACY-RESULT ]] || ! no_sibling "$REPO/reviews"; then
    bad 'set-aside accepted a name outside the built-in defaults'
  else ok 'set-aside itself only accepts the built-in default names'; fi
  rm -rf "$REPO/reviews"
  # A config output_dir that happens to use another task's default name is still config.
  legacy_plant "$REPO/.explore-results"
  if legacy_ns "$TMP/legacy-config.log" "$REPO/.explore-results" \
     || [[ "$(cat "$REPO/.explore-results/legacy.md")" != LEGACY-RESULT ]] \
     || [[ -e "$REPO/.explore-results/.multi-agent-output-owner" ]] || ! no_sibling "$REPO/.explore-results"; then
    bad 'project-config output_dir was set aside like the built-in default'
  else ok 'project-config output_dir is refused in place, not set aside'; fi
  rm -rf "$REPO/.explore-results"
  # A project config naming the default path itself is still a project value.
  legacy_plant "$OUT"
  if ( REPO_ROOT="$REPO"; TASK_TYPE=review; OUTPUT_DIR_EXPLICIT=false; OUTPUT_DIR="$OUT"; OUTPUT_DIR_SOURCE="project override"
       get_default_output_dir() { echo "${REPO_ROOT}/.review-results"; }
       prepare_output_namespace ) >"$TMP/legacy-config-default.log" 2>&1 \
     || [[ "$(cat "$OUT/legacy.md")" != LEGACY-RESULT || -e "$OUT/.multi-agent-output-owner" ]] || ! no_sibling "$OUT"; then
    bad 'project config naming the default path was set aside'
  else ok 'project config naming the default path is refused in place'; fi

  # An older run may still be writing: its lock name blocks the move.
  legacy_plant "$OUT"; mkdir "$OUT/.multi-agent-run.lock"
  if legacy_ns "$TMP/legacy-lock.log" "$OUT" || [[ ! -d "$OUT/.multi-agent-run.lock" ]] || ! no_sibling "$OUT"; then
    bad 'legacy root with a live-run lock name was moved'
  else ok 'legacy root holding an older run lock is refused in place'; fi
  # The lock appears between the first checks and the claim, and mkdir reports success anyway (uutils after a
  # race, Issue `#3438`). The date stand-in plants it only when asked for the sibling's name, right before the claim.
  legacy_plant "$OUT"
  ff_blind_mkdir_write "$TMP/late-lock" || bad 'cannot write the mkdir stand-in'
  # shellcheck disable=SC2016 # expanded inside the stand-in
  printf '%s\n' '#!/bin/sh' 'case "$*" in *%Y%m%dT%H%M%SZ) /bin/mkdir "$LATE_LOCK" 2>/dev/null && echo planted >> "$LATE_LOCK_LOG" ;; esac' 'exec /bin/date "$@"' > "$TMP/late-lock/date"
  chmod +x "$TMP/late-lock/date"
  : > "$TMP/late-lock.log"
  if ( export LATE_LOCK="$OUT/.multi-agent-run.lock" LATE_LOCK_LOG="$TMP/late-lock.log" PATH="$TMP/late-lock:$PATH"
       legacy_ns "$TMP/legacy-late-lock.log" "$OUT" ) || [[ ! -d "$OUT/.multi-agent-run.lock" || ! -s "$TMP/late-lock.log" ]] || ! no_sibling "$OUT"; then
    bad 'legacy root was moved although another run took the lock right before the claim'
  else ok 'legacy root is refused in place when another run takes the lock right before the claim'; fi

  # prepare failing after the set-aside puts the root back under its original (ignored) name.
  legacy_plant "$OUT"
  if ( REPO_ROOT="$REPO"; TASK_TYPE=review; OUTPUT_DIR_EXPLICIT=false; OUTPUT_DIR="$OUT"
       get_default_output_dir() { echo "${REPO_ROOT}/.review-results"; }
       ff_review_output_prepare() { return 1; }
       prepare_output_namespace ) >"$TMP/legacy-restore.log" 2>&1 \
     || [[ "$(cat "$OUT/legacy.md")" != LEGACY-RESULT ]] || ! no_sibling "$OUT" \
     || ! grep -q 'put back unread' "$TMP/legacy-restore.log" || [[ -e "$OUT/.multi-agent-run.lock" ]]; then
    bad 'failed prepare left the legacy root under the set-aside sibling'
  else ok 'failed prepare restores the legacy root to its original name'; fi

  # Tracked content stays where Git expects it.
  legacy_plant "$OUT"
  git -C "$REPO" add -f .review-results/legacy.md
  if legacy_ns "$TMP/legacy-tracked.log" "$OUT" || [[ "$(cat "$OUT/legacy.md")" != LEGACY-RESULT ]] || ! no_sibling "$OUT" \
     || [[ -n "$(grep -F 'put back unread' "$TMP/legacy-tracked.log")" ]]; then
    bad 'legacy root with tracked content was moved'
  else ok 'legacy root with tracked content is refused in place'; fi
  git -C "$REPO" rm -q --cached .review-results/legacy.md

  # On a case-insensitive filesystem, tracked content stored under another case
  # spelling (including non-ASCII filenames quoted by core.quotePath) must block set-aside.
  if ff_review_output_fs_folds_case "$REPO"; then
    rm -rf "$OUT" "$REPO/.REVIEW-RESULTS" "$REPO"/.review-results.legacy-*
    mkdir "$REPO/.REVIEW-RESULTS"; chmod 755 "$REPO/.REVIEW-RESULTS"
    printf 'TRACKED-UPPER\n' > "$REPO/.REVIEW-RESULTS/メモ.md"
    git -C "$REPO" add -f ".REVIEW-RESULTS/メモ.md"
    if run_review "$TMP/legacy-tracked-icase.log" --output-dir "$REPO/.REVIEW-RESULTS" \
       || [[ "$(cat "$REPO/.REVIEW-RESULTS/メモ.md")" != TRACKED-UPPER ]] \
       || [[ -e "$REPO/.REVIEW-RESULTS/.multi-agent-output-owner" ]] \
       || ! no_sibling "$OUT" \
       || grep -Fq 'put back unread' "$TMP/legacy-tracked-icase.log"; then
      bad 'case-folded tracked legacy root (.REVIEW-RESULTS with non-ASCII file) was moved or adopted'
    else
      ok 'case-folded tracked legacy root (.REVIEW-RESULTS with non-ASCII file) is refused in place without moving'
    fi
    git -C "$REPO" rm -q --cached ".REVIEW-RESULTS/メモ.md"
    rm -rf "$REPO/.REVIEW-RESULTS"
  else
    ok 'filesystem is case-sensitive; case-folded tracked legacy root case not applicable'
  fi
}
