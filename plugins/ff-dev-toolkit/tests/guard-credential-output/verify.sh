#!/usr/bin/env bash
# Credential display guard: all inputs are literal commands; none are executed.
# 空振り検出: hook/scanner/hooks.json 不在は suite が赤。scanner の不在・空・固定 clear 化・不正構文・env_file/has_secret_prefix 無効化と登録削除をコピーで実測し、候補の拒否または陽性照合の赤を要求する。
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$ROOT/hooks/guard-credential-output.sh"
. "$SCRIPT_DIR/../lib/adapter-env-isolation.sh"
isolate_hook_env "FF_DEV_TOOLKIT_SKIP" "$TARGET"
unset FF_CREDENTIAL_OUTPUT_ACK
command -v jq >/dev/null || { echo 'jq required' >&2; exit 1; }
for file in "$TARGET" "$ROOT/tests/lib/credential-output-scan.awk" "$ROOT/hooks/hooks.json"; do
  [ -s "$file" ] || { echo 'required guard resource missing' >&2; exit 1; }
done
tmp="$(mktemp -d "${TMPDIR:-/tmp}/credential-guard.XXXXXX")"
REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$tmp"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then rc=1; fi
  exit "$rc"
}
trap cleanup EXIT
PASS=0
payload() { jq -nc --arg c "$1" --arg cwd "$tmp" '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$c},cwd:$cwd}'; }
run() { OUT="$(payload "$1" | bash "${2:-$TARGET}")"; }
deny_expected() {
  run "$1" "${2:-$TARGET}"
  if ! printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null 2>&1; then
    echo "expected deny but got: [$OUT] for command: $1" >&2
    exit 1
  fi
  PASS=$((PASS+1))
}
allow_expected() {
  run "$1"
  if [ -n "$OUT" ]; then
    echo "expected allow but got: [$OUT] for command: $1" >&2
    exit 1
  fi
  PASS=$((PASS+1))
}

# --- Known credential files ---
for file in '~/.npmrc' '~/.netrc' '~/.pypirc' '~/.aws/credentials' '~/.docker/config.json' '~/.config/gh/hosts.yml' '~/.pnpmrc' '~/.config/pnpm/rc' '$PNPM_HOME/rc' '$XDG_CONFIG_HOME/pnpm/rc' '~/.git-credentials' '~/.NPMRC'; do
  deny_expected "cat $file"
done
for cmd in \
  'cat ~/.npmrc | grep -v token' \
  'grep -vi token ~/.npmrc' \
  'grep -vf ~/.npmrc README.md' \
  'grep -n registry ~/.npmrc' \
  'rg -n registry ~/.npmrc' \
  'grep -e registry "$HOME/.npmrc"' \
  'grep -f ~/.npmrc README.md' \
  'grep --file=$HOME/.npmrc README.md' \
  'sed -n "1,20p" ${HOME}/.npmrc' \
  'awk "{print}" /tmp/example/.netrc' \
  'less -- ~/.npmrc' \
  'head -n 3 ~/.npmrc' \
  'tail -10 ~/.npmrc' \
  'cut -d= -f1 ~/.npmrc' \
  'cat ~/.npmrc | cut -d= -f1' \
  "sed 's/=.*//' ~/.netrc" \
  'jq . ~/.docker/config.json' \
  'jq -Rs --args . foo < ~/.npmrc' \
  'jq --args . < ~/.docker/config.json' \
  "jq --args -n --rawfile x ~/.npmrc '\$x'" \
  "jq --args -n --slurpfile x ~/.docker/config.json '\$x'" \
  'jq --args -f ~/.npmrc -n' \
  'grep -l registry ~/.npmrc' \
  'rg -l registry ~/.npmrc' \
  'grep README.md --file=~/.npmrc' \
  'rg README.md -f~/.npmrc' \
  'sed -ne1,20p ~/.npmrc' \
  'command /bin/cat "$HOME"/.npmrc' \
  'env LC_ALL=C cat ~/.npmrc' \
  'sudo -u example cat ~/.npmrc' \
  'cat < ~/.npmrc' \
  'cat "/tmp/日本語/.npmrc"' \
  'cat /tmp/日本語/.npmrc' \
  '< ~/.npmrc' \
  '< ~/.npmrc | grep token' \
  '2>/dev/null cat ~/.npmrc' \
  '2>&1 cat ~/.npmrc' \
  'cat <<< "$(< ~/.npmrc)"' \
  'cat ~/.n"p"mrc' \
  "cat ~/.n'p'mrc" \
  'cat ~/.np\mrc' \
  'timeout 5 cat ~/.npmrc' \
  'timeout --signal TERM --kill-after 3s 5s cat ~/.npmrc' \
  '< ~/.npmrc cat' \
  'cat ~/.aws//credentials' \
  'cat ~/.aws/./credentials' \
  'echo `cat ~/.npmrc`' \
  'grep registry < ~/.npmrc' \
  'cat /tmp/.npmrc > /tmp/redacted' \
  "bash -lc 'cat ~/.npmrc'" \
  'printf "%s" "$(cat ~/.npmrc)"' \
  'if true; then cat ~/.npmrc; fi' \
  'FF_CREDENTIAL_OUTPUT_ACK=0 cat ~/.npmrc' \
  'echo FF_CREDENTIAL_OUTPUT_ACK=1; cat ~/.npmrc'; do
  deny_expected "$cmd"
  case "$OUT" in *判定不能*) echo "positive case was not scanned: $cmd" >&2; exit 1 ;; esac
done

# --- Environment files (.env / .dev.vars families) ---
for file in \
  '.env' './.env' '.env.local' 'apps/web/.env.production.local' '.ENV.LOCAL' \
  '.env.*' '.env*' '.env?' '.env{,.local}' '.env.example.local' '.dev.vars' 'workers/api/.dev.vars.local' \
  '.DEV.VARS' '.dev.vars.*' '.dev.vars*' '.dev.vars.example.local' '$HOME/.env.local' \
  '/tmp/日本語/.env.local' '/app//./.env.local'; do
  deny_expected "cat $file"
  case "$OUT" in *判定不能*) echo "env positive case was not scanned: cat $file" >&2; exit 1 ;; esac
done
for cmd in \
  'cat .env.local | grep -v SECRET' \
  'grep OPENAI_API_KEY .env.local' \
  'grep -n OPENAI .env.local' \
  'grep -vi secret .env.local' \
  'rg OPENAI .env.local' \
  'git grep OPENAI .env.local' \
  'git grep --no-index OPENAI .env.local' \
  'head -n 5 .env.local' \
  'tail -f .env.local' \
  'less .env.local' \
  "sed -n '1,10p' .env.local" \
  "awk -F= '{print \$1}' .env.local" \
  "awk -F = '{print \$1}' .env.local" \
  'cut -d= -f1 .env.local' \
  'cut -d = -f 1 .env.local' \
  'jq . .env.local' \
  'jq -Rs --args . foo < .env.local' \
  "jq -n --rawfile x .env.local '\$x'" \
  "jq --args -n --rawfile x .env.local '\$x'" \
  "jq --jsonargs -n --rawfile x .env.local '\$x'" \
  "jq -n --args '\$x' --rawfile x .env.local" \
  'jq --args -f .env.local -n' \
  'jq --args --from-file .env.local -n' \
  'jq -rf .env.local' \
  'jq -nf .env.local' \
  'sed -ne1,20p .env.local' \
  'sed -nf .env.local /dev/null' \
  'sed -nf.env.local /dev/null' \
  'awk -f.env.local /dev/null' \
  'base64 .env.local' \
  'grep -lf .env.local README.md' \
  'grep -f.env.local README.md' \
  'grep -lf.env.local README.md' \
  'rg -0f.env.local README.md' \
  'rg -.f.env.local README.md' \
  'grep -l -f 2>/dev/null .env.local README.md' \
  'grep -l README.md -f .env.local' \
  'rg -l README.md -f .env.local' \
  'rg foo README.md --file=.env.local' \
  'rg .env.local -e OPENAI' \
  'grep .env.local -e OPENAI' \
  'rg -L OPENAI .env.local' \
  'rg -l OPENAI .env.local --json' \
  'git grep -O OPENAI .env.local' \
  'grep --context OPENAI .env.local' \
  'grep -c --file=.env.local README.md' \
  'rg -l --json OPENAI .env.local' \
  'git grep -l --no-files-with-matches OPENAI .env.local' \
  'cat .env.local | grep -c OPENAI' \
  'cat < .env.local' \
  '< .env.local' \
  '< .env.local | grep FOO' \
  'grep OPENAI < .env.local' \
  'cat .e"n"v.local' \
  "cat .e'n'v" \
  'cat .en\v.local' \
  'cat .d"e"v.vars' \
  'env LC_ALL=C cat .env.local' \
  'timeout 5 cat .env.local' \
  "bash -c 'cat .env.local'" \
  'printf "%s" "$(cat .env.local)"' \
  'FF_CREDENTIAL_OUTPUT_ACK=0 cat .env.local' \
  'echo FF_CREDENTIAL_OUTPUT_ACK=1; cat .env.local'; do
  deny_expected "$cmd"
  case "$OUT" in *判定不能*) echo "env positive case was not scanned: $cmd" >&2; exit 1 ;; esac
done

# --- Secret-prefix searches without -l / -c / -q ---
# Synthesize prefixes that appear in public-sync forbidden patterns at runtime.
p_ant="$(printf '%s%s' 'sk-ant' '-')"
p_glpat="$(printf '%s%s' 'glpat' '-')"
p_xoxb="$(printf '%s%s' 'xoxb' '-')"
for cmd in \
  "grep 'sk-proj-' src/" \
  "git grep 'sk-proj-'" \
  "git grep 'sk_live_'" \
  "grep -rn 'sk_test_' ." \
  "rg 'whsec_' src/" \
  "egrep 'sk-proj-|sk_live_' ." \
  "fgrep 'whsec_' src/" \
  "git grep 'sk-proj-' | grep -v '\\.env'" \
  "git -C /tmp/repo --no-pager grep 'sk_live_'" \
  "git -c color.ui=never grep 'whsec_'" \
  "grep -e foo -e 'sk-proj-' src/" \
  'grep -esk-proj-l src/' \
  'grep -iesk_live_c src/' \
  "grep --regexp='whsec_' src/" \
  "grep -E 'sk-(proj|live)-' src/" \
  "grep -E 'sk-(or-v1|test)-' src/" \
  "grep -E 'sk_(live|test)_' src/" \
  "grep -E '(sk|rk)_(live|test)_' src/" \
  "grep 'sk\\-proj\\-' src/" \
  "grep 'sk-\\(proj\\|live\\)-' src/" \
  "grep -rn -- 'sk-proj-' -l" \
  "grep 'sk-proj-' src/ -l" \
  "git grep 'sk-proj-' -l" \
  "rg -L 'sk-proj-' src/" \
  "rg -rl 'sk-proj-' src/" \
  "rg -r l 'sk-proj-' src/" \
  "rg -l --json 'sk-proj-' src/" \
  "rg -c --json 'sk-proj-' src/" \
  "rg -l 'sk-proj-' src/ --json" \
  "rg src/ -e 'sk-proj-'" \
  "rg 'foo' src/ -e 'sk-proj-'" \
  "grep -r src/ -e 'sk-proj-'" \
  "grep -e 2>/dev/null 'sk-proj-' src/" \
  "grep -A 2>/dev/null 2 'sk-proj-' src/" \
  "git grep -O 'sk-proj-'" \
  "git grep -Oless 'sk-proj-'" \
  "git grep -Ocat 'sk-proj-'" \
  "git grep --open-files-in-pager 'sk-proj-'" \
  "grep --context 'sk-proj-' src/" \
  "grep --context 2 'sk-proj-' src/" \
  "rg --context-separator ':' 'sk-proj-' src/" \
  "rg --dfa-size-limit 10M 'sk-proj-' src/" \
  "rg --regex-size-limit 10M 'sk-proj-' src/" \
  "git grep -l --no-files-with-matches 'sk-proj-'" \
  "git grep -c --no-count 'sk-proj-'" \
  "git grep -q --no-quiet 'sk-proj-'" \
  "git grep --name-only --no-name-only 'sk-proj-'" \
  "grep --color 'sk-proj-' src/" \
  "rg --color never 'sk-proj-' src/" \
  "git grep --color 'sk-proj-'" \
  "grep -A 2 'sk-proj-' src/" \
  "rg -t ts 'sk_live_' src/" \
  "grep -m 5 'whsec_' src/" \
  "grep -v 'sk-proj-' src/" \
  "git grep -e foo --or -e 'sk-proj-'" \
  "grep 'AKIA' src/" \
  "git grep '\\bAKIA' src/" \
  'rg "\bAKIA" src/' \
  "rg '\\WAKIA' src/" \
  "grep 'AIza' src/" \
  "grep 'ghp_' src/" \
  'rg "\bghp_" src/' \
  "rg '\\sghp_' src/" \
  "grep 'github_pat_' src/" \
  "grep 'sb_secret_' src/" \
  "grep 'sntrys_' src/" \
  "grep '${p_ant}' src/" \
  "grep '${p_glpat}' src/" \
  "grep '${p_xoxb}' src/" \
  "bash -c \"git grep 'sk-proj-'\"" \
  'echo "$(git grep sk_live_)"' \
  "timeout 5 git grep 'whsec_'" \
  "FF_CREDENTIAL_OUTPUT_ACK=0 git grep 'sk-proj-'" \
  "echo FF_CREDENTIAL_OUTPUT_ACK=1; git grep 'sk-proj-'"; do
  deny_expected "$cmd"
  case "$OUT" in *判定不能*) echo "search positive case was not scanned: $cmd" >&2; exit 1 ;; esac
done

# --- Allowed commands (negative cases) ---
for cmd in \
  'npm config get registry' \
  'pnpm config get registry' \
  'git status --short' \
  'cat README.md' \
  '< README.md' \
  'cat docs/npmrc.md' \
  'echo "cat ~/.npmrc"' \
  'echo "設定の例: ~/.npmrc"' \
  'printf "%s" "cat ~/.netrc"' \
  'grep npmrc README.md' \
  'grep -e ~/.npmrc README.md' \
  'sed "s/.npmrc/example/" README.md' \
  'ls -l ~/.npmrc' \
  'test -f ~/.npmrc' \
  'cat README.md > ~/.npmrc' \
  'FF_CREDENTIAL_OUTPUT_ACK=1 cat ~/.npmrc' \
  $'git commit -m "$(cat <<\047EOF\047\nfix: don\047t print config.json\nEOF\n)"' \
  $'gh pr create --body "$(cat <<\047EOF\047\n1) pnpm registry\nEOF\n)"' \
  $'echo "$(cat <<\047EOF\047\n$(cat ~/.npmrc)\nEOF\n)"' \
  '# cat ~/.npmrc' \
  $'cat > /tmp/example <<\047EOF\047\ncat ~/.npmrc\nEOF\n' \
  'cat .env.example' \
  'cat apps/web/.env.example' \
  'cat .env.local.example' \
  'cat .env.sample' \
  'cat .env.template' \
  'cat .dev.vars.example' \
  'cat .dev.vars.sample' \
  'cat .dev.vars.template' \
  'grep API_KEY .env.example' \
  'cat docs/env.md' \
  'cat src/env.ts' \
  'cat local-secret.env' \
  'cat .envrc' \
  'ls -la .env.local' \
  'test -f .env.local' \
  'wc -l .env.local' \
  'cp .env.example .env.local' \
  'cat .env.example > .env.local' \
  "git grep -l 'sk-proj-'" \
  "git grep -l --no-count 'sk-proj-'" \
  "git grep --files-with-matches 'sk-proj-'" \
  "git grep --name-only 'sk-proj-'" \
  "git grep -c 'sk_live_'" \
  "git grep -q 'whsec_'" \
  "git grep -e 'sk-proj-' -l" \
  "git grep -l 'sk-proj-' | grep -v '\\.env'" \
  "grep -l 'sk-proj-' src/" \
  "grep -rl 'sk-proj-' ." \
  "grep -c 'sk_live_' src/" \
  "grep -rc 'sk_test_' ." \
  "grep -q 'whsec_' src/" \
  "grep -Lq 'sk-proj-' src/" \
  "grep --count 'sk-proj-' src/" \
  "grep -e 'sk-proj-' -l src/" \
  "rg -l 'sk-proj-' src/" \
  "rg -c 'sk_live_' src/" \
  "rg --count-matches 'sk_live_' src/" \
  "rg -q 'whsec_' src/" \
  "rg --json -l 'sk-proj-' src/" \
  "grep -l 'sk-proj-' .env.local" \
  "grep -c '^OPENAI_API_KEY=' .env.local" \
  "grep -q '^OPENAI_API_KEY=' .env.local" \
  "rg -l 'OPENAI' .env.local" \
  "git grep --no-index -l OPENAI .env.local" \
  "grep -rn 'OPENAI_API_KEY' src/" \
  "git grep 'process.env.OPENAI_API_KEY'" \
  "grep 'MAKIA' src/" \
  "grep 'aiza' src/" \
  "jq '.env.CLAUDE_PLUGIN_ROOT' out.json" \
  "jq --arg p x '.env.CLAUDE_PLUGIN_ROOT' out.json" \
  "jq --argjson n 1 '.env.FOO' out.json" \
  "jq -n --args '.env.FOO' .env.local" \
  "jq --args -- -f .env.local" \
  "rg docs/whsec_notes.md -e format" \
  "node -e 'console.log(process.env.NODE_ENV)'" \
  $'bash <<\047EOF\047\nnode -e \047console.log(process.env.NODE_ENV)\047\nEOF\n' \
  $'bash <<\047EOF\047\nnode -e \047console.log(self.env.NODE_ENV)\047\nEOF\n' \
  'echo "cat .env.local"' \
  'echo "git grep sk-proj-"' \
  '# cat .env.local' \
  '# git grep sk-proj-' \
  $'cat > /tmp/note <<\047EOF\047\ncat .env.local\ngit grep sk-proj-\nEOF\n' \
  'FF_CREDENTIAL_OUTPUT_ACK=1 cat .env.local' \
  'FF_CREDENTIAL_OUTPUT_ACK=1 cat .dev.vars' \
  "FF_CREDENTIAL_OUTPUT_ACK=1 git grep 'sk-proj-'"; do
  allow_expected "$cmd"
done

deny_expected $'bash <<\047EOF\047\ncat ~/.npmrc\nEOF\n'
deny_expected $'cat <<EOF\n$(cat ~/.npmrc)\nEOF\n'
deny_expected $'cat <<ONE <<\047TWO\047\n$(cat ~/.npmrc)\nONE\ndata\nTWO\n'
deny_expected $'echo "$(cat <<\047EOF\047\n1) pnpm registry\nEOF\ncat ~/.npmrc\n)"'
allow_expected $'cat <<\047EOF\047\n$(cat ~/.npmrc)\nEOF\n'
deny_expected 'cat "~/.npmrc'
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecisionReason | contains("判定不能")' >/dev/null

# Secrets in a command must not be echoed, including when parsing fails.
deny_expected 'cat ~/.npmrc; echo CANARY_SECRET_2325'
case "$OUT" in *CANARY_SECRET_2325*|*'cat ~/.npmrc'*|*'cut -d='*) exit 1 ;; esac
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecisionReason | contains("npm config get registry")' >/dev/null

# Guidance & non-echo checks for env files and secret-prefix searches.
deny_expected 'cat .env.local; echo CANARY_ENV_3159'
case "$OUT" in *CANARY_ENV_3159*|*'.env.local'*|*'cut -d='*) echo "env guidance leaked command or disallowed advice: $OUT" >&2; exit 1 ;; esac
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecisionReason | (contains("値を出さない形") and contains("grep -l") and contains("grep -c"))' >/dev/null

deny_expected "git grep 'sk-proj-CANARY_SEARCH_3159' src/"
case "$OUT" in *CANARY_SEARCH_3159*|*'sk-proj-'*|*'cut -d='*) echo "search guidance leaked secret or pattern: $OUT" >&2; exit 1 ;; esac
printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecisionReason | (contains("値を出さない形") and contains("git grep -l") and contains("grep -c"))' >/dev/null
PASS=$((PASS+2))

OUT="$(payload 'cat ~/.npmrc' | FF_DEV_TOOLKIT_SKIP=credential-output bash "$TARGET")"
[ -z "$OUT" ]
OUT="$(payload 'cat .env.local' | FF_DEV_TOOLKIT_SKIP=credential-output bash "$TARGET")"
[ -z "$OUT" ]
OUT="$(payload "git grep 'sk-proj-'" | FF_DEV_TOOLKIT_SKIP=credential-output bash "$TARGET")"
[ -z "$OUT" ]
OUT="$(printf 'not JSON .npmrc' | bash "$TARGET")"; [ -z "$OUT" ]
OUT="$(jq -nc '{tool_name:"Read",tool_input:{command:"cat ~/.npmrc"}}' | bash "$TARGET")"; [ -z "$OUT" ]
PASS=$((PASS+5))

# Every early exit drains a payload larger than a pipe buffer.
. "$SCRIPT_DIR/../lib/asdd-gate-drain.sh"
big="$(ff_asdd_big_payload "$(payload 'cat ~/.npmrc')")"
ff_asdd_drain_probe "$TARGET" "$big" "$tmp" FF_DEV_TOOLKIT_SKIP=credential-output
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]
mkdir -p "$tmp/no-jq"
ff_asdd_drain_probe "$TARGET" "$big" "$tmp" PATH="$tmp/no-jq"
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]
ff_asdd_fixture "$tmp/off" false
ff_asdd_gate_rc "$ROOT" "$tmp/off" hooks
[ "$FF_ASDD_GATE_RC" -eq 3 ]
ff_asdd_drain_probe "$TARGET" "$big" "$tmp/off"
[ "$FF_ASDD_DRAIN_RC" -eq 0 ] && [ -z "$FF_ASDD_DRAIN_OUT" ]
PASS=$((PASS+3))

registered() { jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("guard-credential-output.sh"))' "$1" >/dev/null; }
registered "$ROOT/hooks/hooks.json"
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[].command) |= gsub("[^ ]*guard-credential-output.sh[^ ]*"; "")' "$ROOT/hooks/hooks.json" > "$tmp/hooks.json"
if registered "$tmp/hooks.json"; then echo 'registration mutation survived' >&2; exit 1; fi
PASS=$((PASS+2))

mkdir -p "$tmp/plugin/hooks" "$tmp/plugin/tests/lib"
cp "$TARGET" "$ROOT/hooks/asdd-hook-gate.sh" "$tmp/plugin/hooks/"
copy="$tmp/plugin/hooks/guard-credential-output.sh"
scan="$tmp/plugin/tests/lib/credential-output-scan.awk"
deny_expected 'cat ~/.npmrc' "$copy"
deny_expected 'cat .env.local' "$copy"
deny_expected "git grep 'sk-proj-'" "$copy"
: > "$scan"
deny_expected 'cat ~/.npmrc' "$copy"
printf '%s\n' 'BROKEN {' > "$scan"
deny_expected 'cat ~/.npmrc' "$copy"
printf '%s\n' 'END {print "clear"}' > "$scan"
run 'cat ~/.npmrc' "$copy"
if printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null; then
  echo 'clear mutation did not reach detector' >&2; exit 1
fi
# A constant-clear scanner loses the positive oracle, so the contract check is red.
[ -z "$OUT" ]; PASS=$((PASS+1))

# Targeted predicate mutations for env_file and has_secret_prefix must flip positive cases.
sed 's/^function env_file(s) {$/function env_file(s) { return 0/' "$ROOT/tests/lib/credential-output-scan.awk" > "$scan"
run 'cat .env.local' "$copy"
if [ -n "$OUT" ]; then echo 'env_file mutation did not flip detector' >&2; exit 1; fi
sed 's/^function has_secret_prefix(p,    raw, lp) {$/function has_secret_prefix(p,    raw, lp) { return 0/' "$ROOT/tests/lib/credential-output-scan.awk" > "$scan"
run "git grep 'sk-proj-'" "$copy"
if [ -n "$OUT" ]; then echo 'has_secret_prefix mutation did not flip detector' >&2; exit 1; fi
PASS=$((PASS+2))

echo "credential-output: all $PASS checks passed"
REACHED_END=1
