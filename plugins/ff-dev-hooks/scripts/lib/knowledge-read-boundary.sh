#!/usr/bin/env bash
# ADR-078: protected-parent, bounded snapshots; Bash 3.2, no Node/Python.
# Callers supply independent authority and a private job workspace. This library
# never treats a discovered path as a grant and never prints source bytes.
# Process starts cost about 0.1 s each on Git Bash, so the platform is read once
# and per-path tools run once per chain, not once per ancestor.
ff_knowledge_os="$(uname -s 2>/dev/null)" || ff_knowledge_os=""
ff_knowledge_acl_resource="${BASH_SOURCE[0]%/*}/knowledge-read-acl.ps1"
# Windows hosts hand the plugin root over as C:/… or C:\…, which is absolute there (ACE-2027-1, Issue `#2530`).
case "$ff_knowledge_acl_resource" in
  /*) ;;
  [A-Za-z]:[/\\]*) case "$ff_knowledge_os" in MSYS*|MINGW*|CYGWIN*) ;; *) ff_knowledge_acl_resource="$PWD/$ff_knowledge_acl_resource" ;; esac ;;
  *) ff_knowledge_acl_resource="$PWD/$ff_knowledge_acl_resource" ;; # a later cd keeps it
esac

ff_knowledge_refuse() { printf 'knowledge-read: %s\n' "$1" >&2; return 2; }

ff_knowledge_clean_path() {
  local LC_ALL=C
  [[ -n "$1" ]] || return 2
  # Reject framing/control bytes, including controls hidden in link targets.
  case "$1" in *[[:cntrl:]]*) return 2 ;; esac
}

ff_knowledge_canonical_dir() {
  local directory="$1" resolved
  ff_knowledge_clean_path "$directory" || { ff_knowledge_refuse invalid-path; return 2; }
  # Windows names cannot hold : or \, so only a native spelling needs cygpath.
  case "$ff_knowledge_os:$directory" in
    MSYS*:*[:\\]*|MINGW*:*[:\\]*|CYGWIN*:*[:\\]*) directory="$(cygpath -u "$directory" 2>/dev/null)" || { ff_knowledge_refuse read-unverifiable; return 2; } ;;
  esac
  resolved="$(CDPATH= cd -P -- "$directory" 2>/dev/null && pwd -P && printf '.')" || { ff_knowledge_refuse unresolvable-input; return 2; }
  resolved="${resolved%.}"; resolved="${resolved%$'\n'}"
  ff_knowledge_clean_path "$resolved" || { ff_knowledge_refuse invalid-path; return 2; }
  printf '%s\n' "$resolved"
}

ff_knowledge_canonical_file() { # <literal file>
  local file="$1" parent leaf link count=0
  ff_knowledge_clean_path "$file" || { ff_knowledge_refuse invalid-path; return 2; }
  case "$ff_knowledge_os:$file" in
    MSYS*:*[:\\]*|MINGW*:*[:\\]*|CYGWIN*:*[:\\]*) file="$(cygpath -u "$file" 2>/dev/null)" || { ff_knowledge_refuse read-unverifiable; return 2; } ;;
  esac
  case "$file" in /*) ;; *) file="$PWD/$file" ;; esac
  while :; do
    parent="${file%/*}"; [[ -n "$parent" ]] || parent=/
    leaf="${file##*/}"
    parent="$(ff_knowledge_canonical_dir "$parent")" || return 2
    file="${parent%/}/$leaf"
    ff_knowledge_clean_path "$file" || { ff_knowledge_refuse invalid-path; return 2; }
    [[ -L "$file" ]] || break
    count=$((count + 1)); [[ "$count" -le 64 ]] || { ff_knowledge_refuse unresolvable-input; return 2; }
    link="$(readlink "$file" 2>/dev/null && printf '.')" || { ff_knowledge_refuse read-unverifiable; return 2; }
    link="${link%.}"; link="${link%$'\n'}"
    ff_knowledge_clean_path "$link" || { ff_knowledge_refuse invalid-path; return 2; }
    case "$link" in /*) file="$link" ;; *) file="$parent/$link" ;; esac
  done
  printf '%s\n' "$file"
}

# The spelling a native git takes as an argument. Git Bash leaves an argument that
# holds a quote unconverted, so a POSIX spelling can reach git.exe as it is (Issue `#2648`).
ff_knowledge_native_path() { # <absolute path> -> one line
  case "$ff_knowledge_os" in
    MSYS*|MINGW*|CYGWIN*) cygpath -am "$1" 2>/dev/null || return 2 ;;
    *) printf '%s\n' "$1" ;;
  esac
}

ff_knowledge_meta() { # dev:ino:bytes:mtime:ctime:mode:uid:nlink (all numeric)
  local value
  value="$(LC_ALL=C stat -c '%d:%i:%s:%Y:%Z:%a:%u:%h' -- "$1" 2>/dev/null)" \
    || value="$(LC_ALL=C stat -f '%d:%i:%z:%m:%c:%Lp:%u:%l' -- "$1" 2>/dev/null)" \
    || { ff_knowledge_refuse metadata-unavailable; return 2; }
  ff_knowledge_meta_valid "$value" || return 2
  printf '%s\n' "$value"
}

ff_knowledge_meta_chain() { # <paths...>; one stat per chain, else ff_knowledge_meta_count=0
  local output line count=0
  ff_knowledge_meta_count=0; ff_knowledge_metas=()
  # GNU stat -f reads the file system, not the file, so each dialect keeps its own flag.
  if [[ "$ff_knowledge_os" == Darwin ]]; then
    output="$(LC_ALL=C stat -f '%d:%i:%z:%m:%c:%Lp:%u:%l' -- "$@" 2>/dev/null)" || return 0
  else
    output="$(LC_ALL=C stat -c '%d:%i:%s:%Y:%Z:%a:%u:%h' -- "$@" 2>/dev/null)" || return 0
  fi
  while IFS= read -r line; do ff_knowledge_metas[count]="$line"; count=$((count + 1)); done <<< "$output"
  [[ "$count" -ne $# ]] || ff_knowledge_meta_count="$count"
}

ff_knowledge_meta_valid() { # <dev:ino:bytes:mtime:ctime:mode:uid:nlink>
  local value="$1" separators dev inode bytes modified changed mode owner links
  separators="${value//[0-9]/}"
  [[ "$separators" == ':::::::' ]] || { ff_knowledge_refuse metadata-unavailable; return 2; }
  IFS=: read -r dev inode bytes modified changed mode owner links <<< "$value"
  for separators in "$dev" "$inode" "$bytes" "$modified" "$changed" "$mode" "$owner" "$links"; do
    [[ -n "$separators" ]] || { ff_knowledge_refuse metadata-unavailable; return 2; }
  done
  case "$mode" in *[!0-7]*) ff_knowledge_refuse metadata-unavailable; return 2 ;; esac
}

ff_knowledge_darwin_acl() { # <canonical path> -> 0/1 (additional allow)
  local output result rc=0
  output="$(LC_ALL=C LANG=C /bin/ls -ldeb -- "$1" 2>/dev/null)" || { ff_knowledge_refuse read-unverifiable; return 2; }
  result="$(printf '%s\n' "$output" | LC_ALL=C awk '
    NR==1 {
      if ($0 !~ /^[-d][-rwxstST]{9}[+@ ]/) { bad=1; next }
      header=1; plus=(substr($0,11,1)=="+"); next
    }
    {
      if ($0 !~ /^[ ]+[0-9]+: .+ (allow|deny) [a-z_,]+$/) { bad=1; next }
      entries++
      if ($(NF-1)=="allow") {
        allowed=1; n=split($NF,rights,",")
        for(i=1;i<=n;i++) if (rights[i] !~ /^(list|search|read|readattr|readextattr|readsecurity|synchronize|file_inherit|directory_inherit|limit_inherit|only_inherit)$/) bad=1
      }
    }
    END { if (!header || bad || (plus && !entries)) exit 2; print allowed+0 }
  ')" || rc=$?
  [[ "$rc" -eq 0 && ( "$result" == 0 || "$result" == 1 ) ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
  printf '%s\n' "$result"
}

# Locate the helper from the Windows directory itself: Git Bash may pass the
# variable only as SYSTEMROOT, and Bash names are case-sensitive.
ff_knowledge_acl_command() { # sets ff_knowledge_acl_program / ff_knowledge_acl_native
  local system
  [[ -f "$ff_knowledge_acl_resource" && ! -L "$ff_knowledge_acl_resource" ]] || return 2
  [[ "${ff_knowledge_acl_for:-}" != "$ff_knowledge_acl_resource" ]] || return 0
  command -v cygpath >/dev/null 2>&1 || return 2
  system="$(cygpath -W 2>/dev/null)" && [[ "$system" == /* ]] || return 2
  ff_knowledge_acl_program="$system/System32/WindowsPowerShell/v1.0/powershell.exe"
  [[ -f "$ff_knowledge_acl_program" ]] || return 2
  ff_knowledge_acl_native="$(cygpath -am "$ff_knowledge_acl_resource")" || return 2
  ff_knowledge_acl_for="$ff_knowledge_acl_resource"
}

# Starting powershell.exe takes seconds, so one helper per shell answers every
# request; each request still inspects its whole chain afresh. eval keeps coproc
# and {fd} redirections away from the Bash 3.2 parser; the duplicated
# descriptors stay open in subshells, unlike the coproc's own, which are closed.
# disown keeps a caller's bare wait from waiting on the helper.
# A host started from PowerShell 7 exports its own PSModulePath; Windows
# PowerShell 5.1 then loads the 7.x Microsoft.PowerShell.Security and loses
# Get-Acl. Unset in the helper's subshell only, 5.1 rebuilds its default path.
ff_knowledge_acl_service_start() {
  [[ -z "${ff_knowledge_acl_state:-}" ]] || return 0
  ff_knowledge_acl_state=off
  ff_knowledge_acl_command || return 0
  eval 'coproc ff_knowledge_acl_service { unset PSModulePath PSMODULEPATH; MSYS2_ARG_CONV_EXCL="*" exec "$ff_knowledge_acl_program" -NoProfile -NonInteractive -File "$ff_knowledge_acl_native" 2>/dev/null; }' 2>/dev/null || return 0
  eval 'exec {ff_knowledge_acl_in}<&"${ff_knowledge_acl_service[0]}" {ff_knowledge_acl_out}>&"${ff_knowledge_acl_service[1]}"' 2>/dev/null || return 0
  eval 'ff_knowledge_acl_pid="$ff_knowledge_acl_service_PID"'
  case "${ff_knowledge_acl_service[0]:-}:${ff_knowledge_acl_service[1]:-}" in
    *[!0-9:]*|:*|*:) ;; # never let an empty number close the shell's own stdin / stdout
    *) eval "exec ${ff_knowledge_acl_service[0]}<&- ${ff_knowledge_acl_service[1]}>&-" 2>/dev/null ;;
  esac
  disown "$ff_knowledge_acl_pid" 2>/dev/null
  ff_knowledge_acl_state=on
}

# Killing the helper also tells the parent shell, which checks it before writing,
# that a reply abandoned in a subshell will not answer its next request.
ff_knowledge_acl_service_stop() {
  [[ "${ff_knowledge_acl_state:-}" == on ]] || return 0
  kill "${ff_knowledge_acl_pid:-}" 2>/dev/null
  eval 'exec {ff_knowledge_acl_in}<&- {ff_knowledge_acl_out}>&-' 2>/dev/null
  ff_knowledge_acl_state=off
}

ff_knowledge_acl_explain() { # <operation> <refused verdict> <native paths...>; names the place, never file bytes
  local operation="$1" position owned danger owner writer path temporary reason="" granted="書き込める"
  shift
  case "$1" in E\|*) printf 'knowledge-read: 判定できない: %s\n' "${1#E|}" >&2; return 0 ;; esac
  IFS='|' read -r position owned danger owner writer <<< "$1"
  shift
  case "$position" in ''|*[!0-9]*) return 0 ;; esac
  [[ "$position" -lt $# ]] || return 0
  path="${@:$((position + 1)):1}"
  # The strict operations refuse any right at all, a read grant included.
  case "$operation" in private|private-staging) granted="アクセスできる" ;; esac
  [[ "$owned" != 0 ]] || reason="所有者が本人・管理者・SYSTEM のどれでもない（${owner:-SID 不明}）"
  [[ "$danger" != 1 ]] || reason="${reason:+${reason}、}本人・管理者・SYSTEM 以外が${granted}（${writer:-SID 不明}）"
  printf 'knowledge-read: 止めた場所: %s — %s\n' "$path" "${reason:-ACL を照合できない}" >&2
  temporary="$(cygpath -am "${TMPDIR:-/tmp}" 2>/dev/null)" || temporary=""
  case "$temporary/" in
    "${path%/}/"*) printf 'knowledge-read: 作業用の一時フォルダー（TMPDIR）の祖先です。TMPDIR を、祖先の ACL がこの検査を通るフォルダーへ向けると置き場を変えられます（境界は自動では緩めません）\n' >&2 ;;
  esac
}

ff_knowledge_windows_acl() { # <inspect|private|private-staging> <canonical paths...>
  local operation="$1" file converted request="" tag output="" line index=0 count=0 cr=$'\r' answered=0 deadline left
  local native=()
  shift
  [[ $# -gt 0 ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
  ff_knowledge_acl_command || { ff_knowledge_refuse read-unverifiable; return 2; }
  converted="$(cygpath -am "$@")" || { ff_knowledge_refuse read-unverifiable; return 2; }
  while IFS= read -r file; do
    ff_knowledge_clean_path "$file" || { ff_knowledge_refuse invalid-path; return 2; }
    native[count]="$file"; count=$((count + 1)); request="$request$file"$'\n'
  done <<< "$converted"
  [[ "$count" -eq $# ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
  ff_knowledge_acl_serial=$((${ff_knowledge_acl_serial:-0} + 1))
  tag="${BASHPID:-$$}-$ff_knowledge_acl_serial-$RANDOM$RANDOM"
  request="$operation $tag"$'\n'"$request."$'\n'
  # A dead helper sends this call to its own process; the subshell takes the
  # SIGPIPE of one that dies between the check and the write. One deadline
  # bounds the whole reply, as timeout(1) bounds the one-shot process.
  if [[ "${ff_knowledge_acl_state:-}" == on ]] && kill -0 "${ff_knowledge_acl_pid:-}" 2>/dev/null \
    && ( printf '%s' "$request" >&"$ff_knowledge_acl_out" ) 2>/dev/null; then
    # Every reply line carries its request's tag, so lines of an abandoned or a
    # concurrent request are never read as this request's verdicts.
    deadline=$((SECONDS + 10))
    while left=$((deadline - SECONDS)); [[ "$left" -gt 0 ]] && IFS= read -r -t "$left" -u "$ff_knowledge_acl_in" line; do
      line="${line%"$cr"}"
      case "$line" in
        ".$tag") answered=1; break ;;
        "$tag|"*) output="$output${line#"$tag|"}"$'\n' ;;
      esac
    done
    [[ "$answered" -eq 1 ]] || { ff_knowledge_acl_service_stop; ff_knowledge_refuse read-unverifiable; return 2; }
  else
    command -v timeout >/dev/null 2>&1 || { ff_knowledge_refuse read-unverifiable; return 2; }
    converted="$(set -o pipefail; unset PSModulePath PSMODULEPATH; printf '%s' "$request" | MSYS2_ARG_CONV_EXCL='*' timeout --foreground 10 "$ff_knowledge_acl_program" -NoProfile -NonInteractive -File "$ff_knowledge_acl_native" 2>/dev/null)" \
      || { ff_knowledge_refuse read-unverifiable; return 2; }
    while IFS= read -r line; do
      line="${line%"$cr"}"
      case "$answered:$line" in
        "0:.$tag") answered=1 ;;
        "0:$tag|"*) output="$output${line#"$tag|"}"$'\n' ;;
        *) ff_knowledge_refuse read-unverifiable; return 2 ;;
      esac
    done <<< "$converted"
    [[ "$answered" -eq 1 ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
  fi
  output="${output%$'\n'}"
  while IFS= read -r line; do
    if [[ "$line" != "$index|1|0" ]]; then
      printf 'knowledge-read: %s\n' read-unverifiable >&2 # the code line stays first for callers
      ff_knowledge_acl_explain "$operation" "$line" "${native[@]}"
      return 2
    fi
    index=$((index + 1))
  done <<< "$output"
  [[ "$index" -eq $# ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
}

# Each pair is its own chain with its own verdict, but all chains share one stat and
# one ACL request; each of those starts costs about 0.1 s on Git Bash (Issue `#2477`).
# Chains share their ancestors, so each distinct path is stat'ed, sent to the ACL helper
# and judged once; a chain that reaches a judged ancestor reuses that ancestor's facts.
# The verdict of each chain and the order of its checks are unchanged (Issue `#3152`:
# without it, a batch of 116 leaves would send about 1,400 paths, nearly all of them repeats).
ff_knowledge_storage() { # <canonical path> <file|dir> [<canonical path> <file|dir>]...
  local cursor kind first unsafe=0 chain_unsafe meta dev inode bytes modified changed mode owner links bits allow parent platform target=0 index found previous added
  local paths=() parents=() kinds=() starts=() judged=() raises=() clears=()
  platform="$ff_knowledge_os"
  case "$platform" in Darwin|Linux|MSYS*|MINGW*|CYGWIN*) ;; *) ff_knowledge_refuse read-unverifiable; return 2 ;; esac
  [[ $# -ge 2 && $(($# % 2)) -eq 0 ]] || { ff_knowledge_refuse invalid-path; return 2; }
  while [[ $# -gt 0 ]]; do
    cursor="$1"; kinds+=("$2"); shift 2; previous=-1
    while :; do
      found=-1; added=0; index=$((${#paths[@]} - 1))
      while [[ "$index" -ge 0 ]]; do [[ "${paths[index]}" != "$cursor" ]] || { found="$index"; break; }; index=$((index - 1)); done
      if [[ "$found" -lt 0 ]]; then found="${#paths[@]}"; paths+=("$cursor"); parents+=(-1); added=1; fi
      if [[ "$previous" -ge 0 ]]; then parents[previous]="$found"; else starts+=("$found"); fi
      [[ "$added" -eq 1 ]] || break # a known element: the rest of the chain is already linked
      previous="$found"
      [[ "$cursor" != / ]] || break
      parent="${cursor%/*}"; [[ -n "$parent" ]] || parent=/
      [[ "$parent" != "$cursor" ]] || break # a relative spelling never reaches /; refused below
      cursor="$parent"
    done
  done
  ff_knowledge_meta_chain "${paths[@]}"
  while [[ "$target" -lt "${#kinds[@]}" ]]; do
    kind="${kinds[target]}"; first=1; chain_unsafe=0; index="${starts[target]}"
    while :; do
      cursor="${paths[index]}"
      # A leaf read as a file has checks of its own; every other element is a directory
      # whose facts do not depend on the chain, so it is judged once.
      if [[ "$first" -eq 0 || "$kind" != file ]] && [[ -n "${judged[index]:-}" ]]; then
        [[ "${raises[index]}" -eq 0 ]] || chain_unsafe=1
        [[ "${clears[index]}" -eq 0 ]] || chain_unsafe=0
      else
        [[ ! -L "$cursor" ]] || { ff_knowledge_refuse nonregular-input; return 2; }
        if [[ "$first" -eq 1 && "$kind" == file ]]; then
          [[ -f "$cursor" ]] || { ff_knowledge_refuse nonregular-input; return 2; }
        else
          [[ -d "$cursor" ]] || { ff_knowledge_refuse nonregular-input; return 2; }
        fi
        if [[ "$ff_knowledge_meta_count" -gt 0 ]]; then
          meta="${ff_knowledge_metas[index]}"; ff_knowledge_meta_valid "$meta" || return 2
        else
          meta="$(ff_knowledge_meta "$cursor")" || return 2
        fi
        IFS=: read -r dev inode bytes modified changed mode owner links <<< "$meta"
        if [[ "$first" -eq 1 && "$kind" == file && "$links" != 1 ]]; then ff_knowledge_refuse hardlinked-input; return 2; fi
        case "$platform" in Darwin|Linux)
          if [[ "$first" -eq 1 && "$kind" == file && $((8#$mode & 8#444)) -eq 0 ]]; then ff_knowledge_refuse unreadable-input; return 2; fi ;;
        esac
        raises[index]=0; clears[index]=0
        case "$platform" in
          MSYS*|MINGW*|CYGWIN*) ;;
          *)
            [[ "$owner" == 0 || "$owner" == "$EUID" ]] || { ff_knowledge_refuse foreign-owner; return 2; }
            bits=$((8#$mode)); allow=0
            if [[ "$platform" == Darwin ]]; then allow="$(ff_knowledge_darwin_acl "$cursor")" || return 2; fi
            if [[ $((bits & 8#022)) -ne 0 ]]; then
              [[ -d "$cursor" && $((bits & 8#1000)) -ne 0 ]] || raises[index]=1
            fi
            if [[ -d "$cursor" && "$owner" == "$EUID" && $((bits & 8#077)) -eq 0 && "$allow" == 0 ]]; then clears[index]=1; fi
            ;;
        esac
        [[ "${raises[index]}" -eq 0 ]] || chain_unsafe=1
        [[ "${clears[index]}" -eq 0 ]] || chain_unsafe=0
        [[ "$first" -eq 1 && "$kind" == file ]] || judged[index]=1
      fi
      first=0
      [[ "${parents[index]}" -ge 0 ]] || break
      index="${parents[index]}"
    done
    [[ "$cursor" == / ]] || { ff_knowledge_refuse invalid-path; return 2; }
    [[ "$chain_unsafe" -eq 0 ]] || unsafe=1
    target=$((target + 1))
  done
  case "$platform" in MSYS*|MINGW*|CYGWIN*) ff_knowledge_windows_acl inspect "${paths[@]}" || return 2 ;; esac
  [[ "$unsafe" -eq 0 ]] || { ff_knowledge_refuse replaceable-storage; return 2; }
}

# parent-checked: a snapshot stage that mktemp made directly inside the canonical
# workspace the same call has just checked. Walking that chain again would only
# repeat its verdict, and each walk costs about 0.25 s on Git Bash (Issue `#2477`);
# a same-UID change in between is outside ADR-078. The stage itself is still made
# private and checked.
ff_knowledge_private_fresh_directory() { # <new empty owned job/staging directory> [parent-checked]
  local directory="$1" checked="${2:-}" parent platform meta allow dev inode bytes modified changed mode owner links
  [[ -d "$directory" && ! -L "$directory" && -O "$directory" ]] || { ff_knowledge_refuse foreign-workspace; return 2; }
  if [[ "$checked" != parent-checked ]]; then
    directory="$(ff_knowledge_canonical_dir "$directory")" || return 2
    parent="${directory%/*}"; [[ -n "$parent" ]] || parent=/
    ff_knowledge_storage "$parent" dir || return 2
  fi
  platform="$ff_knowledge_os"
  case "$platform" in
    Darwin) /bin/chmod 700 "$directory" && /bin/chmod -N "$directory" || { ff_knowledge_refuse read-unverifiable; return 2; } ;;
    MSYS*|MINGW*|CYGWIN*) ff_knowledge_windows_acl private-staging "$directory" || return 2 ;;
    Linux) chmod 700 "$directory" || { ff_knowledge_refuse read-unverifiable; return 2; } ;;
    *) ff_knowledge_refuse read-unverifiable; return 2 ;;
  esac
  if [[ "$checked" != parent-checked ]]; then
    ff_knowledge_storage "$directory" dir || return 2
  elif [[ "$platform" == Darwin ]]; then # Windows: the private-staging verdict covers the stage
    allow="$(ff_knowledge_darwin_acl "$directory")" || return 2
    [[ "$allow" == 0 ]] || { ff_knowledge_refuse replaceable-storage; return 2; }
  fi
  case "$platform" in
    Darwin|Linux)
      meta="$(ff_knowledge_meta "$directory")" || return 2
      IFS=: read -r dev inode bytes modified changed mode owner links <<< "$meta"
      [[ "$owner" == "$EUID" && $((8#$mode & 8#077)) -eq 0 ]] || { ff_knowledge_refuse foreign-workspace; return 2; }
      ;;
  esac
}

# A caller's job directory, returned in its canonical spelling. On Windows an app
# or sandbox account may hold write access to the ancestors of TMPDIR; only for
# that ACL verdict is the toolkit state directory tried instead, under the same
# checks. The move is announced, and a refusal there names both places.
ff_knowledge_job_directory() { # <label> -> a new private directory
  local base="${TMPDIR:-/tmp}" refusal="" fallback job canonical line
  case "$ff_knowledge_os" in
    MSYS*|MINGW*|CYGWIN*)
      if ! refusal="$( { job="$(ff_knowledge_canonical_dir "$base")" && ff_knowledge_storage "$job" dir; } 2>&1 )"; then
        fallback="${FF_DEV_TOOLKIT_STATE_DIR:-${HOME:-}/.config/ff-dev-toolkit}/tmp"
        case "$refusal" in *'knowledge-read: 止めた場所: '*) ;; *) printf '%s\n' "$refusal" >&2; return 2 ;; esac
        if [[ -n "${HOME:-}${FF_DEV_TOOLKIT_STATE_DIR:-}" && "$fallback" == /* ]] && ( umask 077 && mkdir -p -- "$fallback" ) 2>/dev/null; then
          base="$fallback"
        else printf '%s\n' "$refusal" >&2; return 2
        fi
      else refusal=""
      fi ;;
  esac
  job="$(mktemp -d "$base/$1.XXXXXX")" || { # mktemp names its own cause (full disk, unwritable base)
    [[ -z "$refusal" ]] || printf '%s\n' "$refusal" >&2
    ff_knowledge_refuse workspace-unavailable; return 2
  }
  if ! ff_knowledge_private_fresh_directory "$job"; then
    rm -rf -- "$job"
    [[ -z "$refusal" ]] || printf '%s\n' "$refusal" >&2
    return 2
  fi
  canonical="$(ff_knowledge_canonical_dir "$job")" || { rm -rf -- "$job"; return 2; }
  if [[ -n "$refusal" ]]; then
    printf 'knowledge-read: 作業場所を %s の下へ移しました（TMPDIR の祖先が検査を通らないため）\n' "$base" >&2
    while IFS= read -r line; do
      case "$line" in 'knowledge-read: 止めた場所: '*) printf '%s\n' "$line" >&2 ;; esac
    done <<< "$refusal"
  fi
  printf '%s\n' "$canonical"
}

ff_knowledge_project_context() { # Independent cwd/Git context; preserve controls until rejection.
  local current project
  current="$(ff_knowledge_canonical_dir .)" || return 2
  if project="$(git rev-parse --show-toplevel 2>/dev/null && printf '.')"; then
    project="${project%.}"; project="${project%$'\n'}"
    project="$(ff_knowledge_canonical_dir "$project")" || return 2
    case "$current" in "$project"|"${project%/}"/*) ;; *) project="$current" ;; esac
  else project="$current"
  fi
  ff_knowledge_storage "$project" dir || return 2
  printf '%s\n' "$project"
}

ff_knowledge_lexical_path() { # Normalize operator spelling without following repository links.
  local value="$1" part joined=""; local parts=() components=()
  ff_knowledge_clean_path "$value" || return 2
  case "$ff_knowledge_os:$value" in
    MSYS*:*[:\\]*|MINGW*:*[:\\]*|CYGWIN*:*[:\\]*) value="$(cygpath -u "$value" 2>/dev/null)" || return 2 ;;
  esac
  case "$value" in /*) ;; *) joined="$(ff_knowledge_canonical_dir .)" || return 2; value="$joined/$value"; joined="" ;; esac
  IFS=/ read -r -a parts <<< "$value"
  for part in ${parts[@]+"${parts[@]}"}; do
    case "$part" in
      ''|.) ;;
      ..) if [[ ${#components[@]} -gt 0 ]]; then unset "components[$((${#components[@]} - 1))]"; fi ;;
      *) components+=("$part") ;;
    esac
  done
  for part in ${components[@]+"${components[@]}"}; do joined="$joined/$part"; done
  printf '%s\n' "${joined:-/}"
}

ff_knowledge_project_operand() { # 0 means an operand in the independently selected project.
  local cursor resolved
  cursor="$(ff_knowledge_lexical_path "$1")" || return 2
  while :; do
    [[ "$cursor" != "$2" ]] || return 0
    if resolved="$(ff_knowledge_canonical_dir "$cursor" 2>/dev/null)" && [[ "$resolved" == "$2" ]]; then return 0; fi
    [[ "$cursor" != / ]] || return 1
    cursor="${cursor%/*}"; [[ -n "$cursor" ]] || cursor=/
  done
}

# A canonical workspace given as the fourth argument is checked in the same storage
# pass as the file (a snapshot needs both; Issue `#2477`).
ff_knowledge_authorize() { # <literal file> <operator-selected root/file> [root|file] [canonical workspace]
  local real authority
  real="$(ff_knowledge_canonical_file "$1")" || return 2
  if [[ "${3:-root}" == file ]]; then
    authority="$(ff_knowledge_canonical_file "$2")" || return 2
    [[ "$real" == "$authority" ]] || { ff_knowledge_refuse outside-authority; return 2; }
  else
    ff_knowledge_clean_path "$2" || { ff_knowledge_refuse invalid-path; return 2; }
    authority="$(ff_knowledge_canonical_dir "$2")" || return 2
    case "$real" in "${authority%/}"/*) ;; *) ff_knowledge_refuse outside-authority; return 2 ;; esac
  fi
  if [[ -n "${4:-}" ]]; then ff_knowledge_storage "$real" file "$4" dir || return 2
  else ff_knowledge_storage "$real" file || return 2
  fi
  printf '%s\n' "$real"
}

ff_knowledge_valid_utf8() { # [files...] (stdin without files): bounded accepted bytes; never print them.
  LC_ALL=C awk '
    !/^([\001-\177]|[\302-\337][\200-\277]|\340[\240-\277][\200-\277]|[\341-\354\356-\357][\200-\277][\200-\277]|\355[\200-\237][\200-\277]|\360[\220-\277][\200-\277][\200-\277]|[\361-\363][\200-\277][\200-\277][\200-\277]|\364[\200-\217][\200-\277][\200-\277])*$/ { exit 2 }
  ' "$@"
}

# canonical_file for many leaves without a command substitution per leaf: each literal
# parent is resolved once per call site, kept in ff_knowledge_dirs_from / ff_knowledge_dirs_to
# (the caller empties both to resolve afresh). A fork costs about 0.05 s on Git Bash.
ff_knowledge_resolve_file() { # <literal file> -> ff_knowledge_resolved
  local file="$1" parent leaf link canonical index count=0
  ff_knowledge_resolved=""
  ff_knowledge_clean_path "$file" || { ff_knowledge_refuse invalid-path; return 2; }
  case "$ff_knowledge_os:$file" in
    MSYS*:*[:\\]*|MINGW*:*[:\\]*|CYGWIN*:*[:\\]*) file="$(cygpath -u "$file" 2>/dev/null)" || { ff_knowledge_refuse read-unverifiable; return 2; } ;;
  esac
  case "$file" in /*) ;; *) file="$PWD/$file" ;; esac
  while :; do
    parent="${file%/*}"; [[ -n "$parent" ]] || parent=/
    leaf="${file##*/}"; canonical=""; index=0
    while [[ "$index" -lt "${#ff_knowledge_dirs_from[@]}" ]]; do
      [[ "${ff_knowledge_dirs_from[index]}" != "$parent" ]] || { canonical="${ff_knowledge_dirs_to[index]}"; break; }
      index=$((index + 1))
    done
    if [[ -z "$canonical" ]]; then
      canonical="$(ff_knowledge_canonical_dir "$parent")" || return 2
      ff_knowledge_dirs_from+=("$parent"); ff_knowledge_dirs_to+=("$canonical")
    fi
    file="${canonical%/}/$leaf"
    ff_knowledge_clean_path "$file" || { ff_knowledge_refuse invalid-path; return 2; }
    [[ -L "$file" ]] || break
    count=$((count + 1)); [[ "$count" -le 64 ]] || { ff_knowledge_refuse unresolvable-input; return 2; }
    link="$(readlink "$file" 2>/dev/null && printf '.')" || { ff_knowledge_refuse read-unverifiable; return 2; }
    link="${link%.}"; link="${link%$'\n'}"
    ff_knowledge_clean_path "$link" || { ff_knowledge_refuse invalid-path; return 2; }
    case "$link" in /*) file="$link" ;; *) file="$canonical/$link" ;; esac
  done
  ff_knowledge_resolved="$file"
}
ff_knowledge_dirs_from=(); ff_knowledge_dirs_to=()

# Opens each leaf on a descriptor, confirms the descriptor is a regular file and copies
# it to stdout through one cat per group of 64 descriptors from fd 20 (kept well under
# the descriptor limit of the host). cat reopens /dev/fd/N, which on Linux (/proc magic
# link), macOS (fdesc) and Cygwin refers to the file already opened, not to the path
# again. A refused descriptor writes "descriptor" to the marker file and stops.
ff_knowledge_read_descriptors() { # <marker file> <canonical file>...
  local marker="$1" fd index=0 group=()
  shift
  while [[ "$index" -lt $# ]]; do
    group=(); fd=20
    while [[ "$index" -lt $# && "${#group[@]}" -lt 64 ]]; do
      index=$((index + 1))
      if ! eval "exec $fd<\"\${$index}\"" 2>/dev/null || [[ ! -f "/dev/fd/$fd" ]]; then
        printf 'descriptor\n' >"$marker"; return 3
      fi
      group+=("/dev/fd/$fd"); fd=$((fd + 1))
    done
    cat -- "${group[@]}" || return 4
    fd=20; while [[ "$fd" -lt $((20 + ${#group[@]})) ]]; do eval "exec $fd<&-"; fd=$((fd + 1)); done
  done
}

# Cuts the bounded stream into one copy per leaf by the sizes measured before the open
# (size<TAB>copy per line). The caller has already matched the stream size to their sum,
# so a stream without a final newline leaves only awk's own newline over. BINMODE=3 keeps
# the gawk of Git Bash from dropping the CR of a CRLF; other awks read it as a variable.
ff_knowledge_split_stream() { # <stream> <list>
  LC_ALL=C awk -v BINMODE=3 -v list="$2" '
    function advance() { while (cur <= n && rem == 0) { printf "" > out[cur]; close(out[cur]); cur++; if (cur <= n) rem = size[cur] } }
    BEGIN {
      while ((getline line < list) > 0) { t = index(line, "\t"); n++; size[n] = substr(line, 1, t - 1) + 0; out[n] = substr(line, t + 1) }
      close(list); cur = 1; rem = (n > 0) ? size[1] : 0; advance()
    }
    {
      chunk = $0 "\n"
      while (chunk != "") {
        if (cur > n) { extra = extra chunk; break }
        len = length(chunk)
        if (len <= rem) { printf "%s", chunk > out[cur]; rem -= len; chunk = "" }
        else { printf "%s", substr(chunk, 1, rem) > out[cur]; chunk = substr(chunk, rem + 1); rem = 0 }
        if (rem == 0) { close(out[cur]); cur++; if (cur <= n) rem = size[cur]; advance() }
      }
    }
    END { exit (cur > n && (extra == "" || extra == "\n")) ? 0 : 2 }
  ' "$1"
}

# Literal files read under one authorization (Issue `#3152`: one bounded read per file
# cost about 1.3 s each on Git Bash, 150 s for a Playbook of 116 files). The chains of all
# leaves and the workspace go through one storage call, the copies share one private
# stage, and the bytes of every file come through one stream bounded by the sum of the
# sizes, read from descriptors opened under the protected parents. Each leaf keeps its
# own checks: a regular single-link file within the limit before the open, a regular
# descriptor, metadata equal before and after the read, the same path identity after it,
# no NUL and valid UTF-8; one refused leaf refuses the batch. One file keeps the single
# layout and read (<stage>/input and <stage>/source); several are copied to
# <stage>/input.<i> with <stage>/source.<i>. Prints one copy per input, in input order.
ff_knowledge_snapshot_many() ( # <independent authority> <private workspace> <root|file> <literal file>...
  set -uo pipefail
  export LC_ALL=C
  local authority="$1" workspace="$2" kind="$3" stage="" accepted=0 limit=4194304 total=0 count i=0 rc=0
  local real before current granted bytes meta
  local sources=() reals=() befores=() afters=() sizes=() pairs=() copies=()
  shift 3
  count=$#; sources=("$@")
  [[ "$count" -gt 0 ]] || { ff_knowledge_refuse invalid-path; return 2; }
  trap 'if [[ "$accepted" -eq 0 && -n "$stage" && -d "$stage" && ! -L "$stage" && -O "$stage" ]]; then rm -rf -- "$stage"; fi' EXIT
  ff_knowledge_clean_path "$workspace" || { ff_knowledge_refuse invalid-path; return 2; }
  workspace="$(ff_knowledge_canonical_dir "$workspace")" || return 2
  if [[ "$count" -eq 1 ]]; then
    real="$(ff_knowledge_authorize "$1" "$authority" "$kind" "$workspace")" || return 2
    reals=("$real")
  else
    ff_knowledge_clean_path "$authority" || { ff_knowledge_refuse invalid-path; return 2; }
    if [[ "$kind" == file ]]; then granted="$(ff_knowledge_canonical_file "$authority")" || return 2
    else granted="$(ff_knowledge_canonical_dir "$authority")" || return 2
    fi
    ff_knowledge_dirs_from=(); ff_knowledge_dirs_to=()
    for real in "$@"; do
      ff_knowledge_resolve_file "$real" || return 2
      real="$ff_knowledge_resolved"
      if [[ "$kind" == file ]]; then [[ "$real" == "$granted" ]] || { ff_knowledge_refuse outside-authority; return 2; }
      else case "$real" in "${granted%/}"/*) ;; *) ff_knowledge_refuse outside-authority; return 2 ;; esac
      fi
      reals+=("$real"); pairs+=("$real" file)
    done
    ff_knowledge_storage "${pairs[@]}" "$workspace" dir || return 2
  fi
  [[ -O "$workspace" ]] || { ff_knowledge_refuse foreign-workspace; return 2; }
  stage="$(mktemp -d "$workspace/.ff-knowledge-read.XXXXXX")" || { ff_knowledge_refuse read-unverifiable; return 2; }
  [[ "${stage%/*}" == "$workspace" ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
  ff_knowledge_private_fresh_directory "$stage" parent-checked || return 2
  if [[ "$count" -eq 1 ]]; then
    before="$(ff_knowledge_meta "$real")" || return 2
    befores=("$before")
  else
    ff_knowledge_meta_chain "${reals[@]}" # one stat for every leaf before the open
    [[ "$ff_knowledge_meta_count" -eq "$count" ]] || { ff_knowledge_refuse metadata-unavailable; return 2; }
    befores=("${ff_knowledge_metas[@]}")
  fi
  for before in "${befores[@]}"; do
    ff_knowledge_meta_valid "$before" || return 2
    bytes="${before#*:}"; bytes="${bytes#*:}"; bytes="${bytes%%:*}"
    [[ $((10#$bytes)) -le "$limit" ]] || { ff_knowledge_refuse input-too-large; return 2; }
    sizes+=("$((10#$bytes))"); total=$((total + 10#$bytes))
  done
  if [[ "$count" -eq 1 ]]; then
    exec 3< "$real" || { ff_knowledge_refuse read-unverifiable; return 2; }
    [[ -f /dev/fd/3 ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
    # One bounded copy from the opened descriptor straight into the private stage. The
    # builtin read with -d/-n makes one system call per byte, which was most of a
    # lookup's time on Git Bash (Issue `#2477`). NUL bytes are dropped on the way, so a
    # file that holds one comes out short and is refused as incomplete below.
    ( set -C; head -c "$((limit + 1))" <&3 2> "$stage/read-error" | tr -d '\000' > "$stage/input" ) || rc=$?
    exec 3<&-
    [[ "$rc" -eq 0 && ! -s "$stage/read-error" ]] || { ff_knowledge_refuse incomplete-input; return 2; }
    copies=("$stage/input")
    # One stat for the copy and the source after the read (each start is about 0.1 s on Git Bash).
    ff_knowledge_meta_chain "$stage/input" "$real"
    [[ "$ff_knowledge_meta_count" -eq 2 ]] || { ff_knowledge_refuse metadata-unavailable; return 2; }
    afters=("${ff_knowledge_metas[1]}"); meta="${ff_knowledge_metas[0]}"
  else
    ( set -C; ff_knowledge_read_descriptors "$stage/descriptor" "${reals[@]}" 2> "$stage/read-error" \
        | head -c "$((total + 1))" | tr -d '\000' > "$stage/stream" ) || rc=$?
    [[ ! -s "$stage/descriptor" ]] || { ff_knowledge_refuse read-unverifiable; return 2; }
    [[ "$rc" -eq 0 && ! -s "$stage/read-error" ]] || { ff_knowledge_refuse incomplete-input; return 2; }
    # One stat for the stream and every source after the read. The stream holds exactly
    # the bytes measured before the open: more means a leaf grew, less a leaf shrank or
    # held a NUL. Only then is it cut into the copies, which are measured once more.
    ff_knowledge_meta_chain "$stage/stream" "${reals[@]}"
    [[ "$ff_knowledge_meta_count" -eq $((count + 1)) ]] || { ff_knowledge_refuse metadata-unavailable; return 2; }
    afters=("${ff_knowledge_metas[@]:1}"); meta="${ff_knowledge_metas[0]}"
    ff_knowledge_meta_valid "$meta" || return 2
    bytes="${meta#*:}"; bytes="${bytes#*:}"; bytes="${bytes%%:*}"
    [[ $((10#$bytes)) -eq "$total" ]] || { ff_knowledge_refuse incomplete-input; return 2; }
    while [[ "$i" -lt "$count" ]]; do
      copies+=("$stage/input.$((i + 1))")
      printf '%s\t%s\n' "${sizes[i]}" "$stage/input.$((i + 1))" >>"$stage/sizes" || { ff_knowledge_refuse read-unverifiable; return 2; }
      i=$((i + 1))
    done
    ff_knowledge_split_stream "$stage/stream" "$stage/sizes" || { ff_knowledge_refuse incomplete-input; return 2; }
    ff_knowledge_meta_chain "${copies[@]}"
    [[ "$ff_knowledge_meta_count" -eq "$count" ]] || { ff_knowledge_refuse metadata-unavailable; return 2; }
    i=0
    while [[ "$i" -lt "$count" ]]; do
      meta="${ff_knowledge_metas[i]}"; ff_knowledge_meta_valid "$meta" || return 2
      bytes="${meta#*:}"; bytes="${bytes#*:}"; bytes="${bytes%%:*}"
      [[ $((10#$bytes)) -eq "${sizes[i]}" ]] || { ff_knowledge_refuse incomplete-input; return 2; }
      i=$((i + 1))
    done
    meta="" # the copies are measured; the single path's copy is measured below
  fi
  if [[ -n "$meta" ]]; then
    ff_knowledge_meta_valid "$meta" || return 2
    bytes="${meta#*:}"; bytes="${bytes#*:}"; bytes="${bytes%%:*}"
    [[ $((10#$bytes)) -eq "${sizes[0]}" && $((10#$bytes)) -le "$limit" ]] || { ff_knowledge_refuse incomplete-input; return 2; }
  fi
  # After the read only the path identity is checked again. The authorization before
  # the open proved no other UID can change the chain, and ADR-078 decision 3 leaves
  # same-UID, administrator and remote-filesystem replacement out of scope, so a second
  # walk checks nobody in scope (about 0.4 s on Git Bash, Issue `#2477`). A change to
  # the leaf's own ACL moves its ctime and fails the metadata compare (Windows 11).
  ff_knowledge_dirs_from=(); ff_knowledge_dirs_to=(); i=0
  while [[ "$i" -lt "$count" ]]; do
    ff_knowledge_meta_valid "${afters[i]}" || return 2
    if [[ "$count" -eq 1 ]]; then current="$(ff_knowledge_canonical_file "${sources[i]}")" || return 2
    else ff_knowledge_resolve_file "${sources[i]}" || return 2; current="$ff_knowledge_resolved"
    fi
    [[ "${befores[i]}" == "${afters[i]}" && "$current" == "${reals[i]}" ]] || { ff_knowledge_refuse input-changed; return 2; }
    i=$((i + 1))
  done
  ff_knowledge_valid_utf8 "${copies[@]}" </dev/null || { ff_knowledge_refuse invalid-text; return 2; }
  # The authorized path and the metadata the bytes were read under, for a caller
  # that keys a cache on them without another stat (never source bytes).
  ( set -C; i=0
    while [[ "$i" -lt "$count" ]]; do
      printf '%s\t%s\n' "${reals[i]}" "${befores[i]}" > "${copies[i]%/input*}/source${copies[i]##*/input}" || exit 2
      i=$((i + 1))
    done ) || { ff_knowledge_refuse read-unverifiable; return 2; }
  accepted=1
  printf '%s\n' "${copies[@]}"
)

ff_knowledge_snapshot() { # <literal file> <independent authority> <private workspace> [root|file]
  ff_knowledge_snapshot_many "$2" "$3" "${4:-root}" "$1"
}

# Start the Windows helper in the sourcing shell, so command substitutions share it.
case "$ff_knowledge_os" in MSYS*|MINGW*|CYGWIN*) ff_knowledge_acl_service_start ;; esac
