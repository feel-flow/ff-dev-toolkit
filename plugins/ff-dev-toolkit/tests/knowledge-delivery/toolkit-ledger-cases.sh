#!/usr/bin/env bash
# verify.sh から呼ぶ。`finish.sh toolkit-ledger` が選ぶ記録先（Issue `#3384`・ADR-105）。
# 通信はしない: remote は実際の登録と同じ https://github.com の URL にし、よくある設定（insteadOf）で ssh へ書き換え、
# ssh（core.sshCommand）を一時の bare へつなぐ stub にする。実際の push 先の照合を試すので、一時の bare の URL へ
# 直接書き換えることはしない。gh と npm も stub。
#
# いちばん重い失敗は、観測を公開の場所へ送ること。開発元の管理者は公開ミラーにも書き込めるので、
# 「権限はあるが送ってはいけない相手」を必ず 1 つ置く（TL5 のミラー。非公開へ切り替わった期間も
# 含めて外れるよう PRIVATE + ADMIN + 台帳ありで置き、目印の不在だけで外れることを見る）。

_ff_toolkit_ledger_cases() {
  local fin="$PLUGIN/scripts/finish.sh" t="$TMP/tl" name root before head LEDGER="docs/08-knowledge/OBSERVATIONS.md"
  local src_url="https://github.com/acme/toolkit-src.git" mirror_url="git@github.com:acme/toolkit.git"

  echo
  echo "== ツールキット自体の観測の記録先（finish.sh toolkit-ledger） =="
  if ! command -v jq >/dev/null 2>&1; then
    bad "TL0: jq が無いため記録先の判定を検査できません"
    return 0
  fi

  mkdir -p "$t/bin" "$t/gh" "$t/home" "$t/claude/plugins" "$t/codex" "$t/state"
  t="$(cd "$t" && pwd -P)"
  # gh stub: 開発元の照会（repo view github.com/<owner>/<repo>）だけに答える。ほかは失敗させる
  cat >"$t/bin/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$TL_FIX/gh.log"
[ "${1:-} ${2:-}" = "repo view" ] || exit 1
case "${3:-}" in github.com/*/*) ;; *) exit 1 ;; esac
f="$TL_FIX/gh/${3##*/}.json"
# 本物と同じく、--json で求められた項目だけを返す
[ "${4:-}" = "--json" ] && [ -f "$f" ] && jq --arg k "${5:-}" '. as $o | $k | split(",") | map({key: ., value: $o[.]}) | from_entries' "$f"
GH
  # npm stub: `npm ci --prefix <mcp>` で lint の実行ファイルを置く。呼ばれた対象を記録する
  cat >"$t/bin/npm" <<'NPM'
#!/usr/bin/env bash
[ ! -e "$TL_FIX/npm-fails" ] || exit 1
[ "${1:-} ${2:-}" = "ci --prefix" ] && [ -f "$3/package.json" ] || exit 1
mkdir -p "$3/node_modules/.bin"
cat >"$3/node_modules/.bin/markdownlint-cli2" <<'LINT'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$TL_FIX/lint.log"
printf 'Linting: %s file\nSummary: 0 issues in 0 files\n' "$(( $# - 2 ))"
LINT
chmod +x "$3/node_modules/.bin/markdownlint-cli2"
NPM
  # ssh stub: git@github.com:acme/<名>.git を一時の <名>.git へつなぐ。no-<操作> があればその操作を拒む
  cat >"$t/bin/ssh-stub" <<'SSH'
#!/usr/bin/env bash
cmd="${!#}"; verb="${cmd%% *}"; verb="${verb#git-}"; repo="${cmd##*/}"
[ ! -e "$TL_FIX/no-$verb" ] || exit 1
exec git "$verb" "$TL_FIX/${repo%\'}"
SSH
  chmod +x "$t/bin/gh" "$t/bin/npm" "$t/bin/ssh-stub"
  write_gitconfig() { # [<追加行>] : user.email は追加行で空にできる
    printf '[user]\n\tname = T\n\temail = t@example.com\n[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n[core]\n\tsshCommand = %s/bin/ssh-stub\n[ssh]\n\tvariant = ssh\n[url "git@github.com:"]\n\tinsteadOf = https://github.com/\n%s\n' \
      "$t" "${1:-}" >"$t/gitconfig"
  }
  write_gitconfig
  tl_env() { # <コマンド>... : 利用者の登録簿・認証・設定に触れない環境で動かす
    env -i PATH="$t/bin:$PATH" HOME="$t/home" TMPDIR="$TMP" LC_ALL="${LC_ALL:-C}" TL_FIX="$t" \
      GIT_CONFIG_GLOBAL="$t/gitconfig" GIT_CONFIG_NOSYSTEM=1 CLAUDE_CONFIG_DIR="$t/claude" \
      CODEX_HOME="$t/codex" GROK_HOME="$t/grok" FF_DEV_TOOLKIT_STATE_DIR="$t/state" FF_DEV_TOOLKIT_ROOT="$PLUGIN" "$@"
  }
  tl_git() { tl_env git "$@"; }
  gh_says() { # <repo> <visibility> <permission> [<archived>] [<fork>]
    printf '{"visibility":"%s","viewerPermission":"%s","isArchived":%s,"isFork":%s}\n' "$2" "$3" "${4:-false}" "${5:-false}" >"$t/gh/$1.json"
  }
  register() { # <checkout>... : Claude Code の登録簿を、渡した順で作る
    printf '%s\n' "$@" | jq -Rn '[inputs] | to_entries | map({key: "m\(.key)", value: {installLocation: .value}}) | from_entries' \
      >"$t/claude/plugins/known_marketplaces.json"
  }
  # cwd を渡して open を実行し、TL_KIND / TL_ROOT / TL_REASON / TL_REPO / TL_RC へ読む
  tl_open_in() { # <cwd>
    TL_RC=0
    ( cd "$1" && tl_env bash "$fin" toolkit-ledger open ) >"$t/out" 2>"$t/err" || TL_RC=$?
    TL_KIND="$(sed -n 's/^TOOLKIT_LEDGER=//p' "$t/out")"
    TL_ROOT="$(sed -n 's/^TOOLKIT_LEDGER_ROOT=//p' "$t/out")"
    TL_REPO="$(sed -n 's/^TOOLKIT_LEDGER_REPO=//p' "$t/out")"
    TL_REASON="$(sed -n 's/^TOOLKIT_LEDGER_REASON=//p' "$t/out")"
  }
  tl_fin() { ( cd "$1" && shift && tl_env bash "$fin" "$@" ) >"$t/out" 2>"$t/err"; } # <cwd> <引数>...
  no_clones() { [[ -z "$(ls -A "$t/state/toolkit-ledger" 2>/dev/null)" ]]; }
  consumer_state() { tl_git -C "$t/consumer" rev-parse HEAD; tl_git -C "$t/consumer" status --porcelain; ls -A "$t/consumer"; }
  remote_ledger() { tl_git -C "$t/toolkit-src.git" show "main:$LEDGER"; }
  record_again() { # <置き場> : 記録する側が Count +1・観測メモ 1 行と決めた後の編集（同じ主張かの判断は retrospective-contract が文面で見る）
    sed -e 's/| Count | 1 |/| Count | 2 |/' "$1/$LEDGER" >"$t/ledger.new" \
      && printf -- '- 2026-12-24: 導入先（非公開）で再発\n' >>"$t/ledger.new" && cp "$t/ledger.new" "$1/$LEDGER"
  }
  expect_local() { # <ラベル> <理由の針> <cwd>
    tl_open_in "${3:-$t/consumer}"
    if [[ "$TL_RC" -eq 0 && "$TL_KIND" == local && "$TL_REASON" == *"$2"* && -z "$TL_ROOT" ]] && no_clones; then
      ok "$1"
    else
      bad "$1（rc=${TL_RC} / ${TL_KIND:-出力なし} / 理由: ${TL_REASON} / 残った置き場: $(ls "$t/state/toolkit-ledger" 2>/dev/null)）"
      rm -rf "$t/state/toolkit-ledger"
    fi
  }

  # 開発元・公開ミラー・導入先を作る
  mkdir -p "$t/seed/oss/ff-dev-toolkit" "$t/seed/plugins/ff-dev-toolkit/.claude-plugin" "$t/seed/plugins/ff-dev-toolkit/mcp" \
    "$t/seed/plugins/ff-dev-toolkit/tests/markdownlint" "$t/seed/docs/08-knowledge" "$t/consumer"
  printf 'x\n' | tee "$t/seed/oss/ff-dev-toolkit/README.md" >"$t/seed/plugins/ff-dev-toolkit/tests/markdownlint/verify.sh"
  printf '{}\n' | tee "$t/seed/.markdownlint.json" >"$t/seed/plugins/ff-dev-toolkit/mcp/package.json"
  # 開発元の本物と同じ形: ff-dev-toolkit は公開ミラーを、ほかのプラグインは開発元を repository に宣言する
  mkdir -p "$t/seed/plugins/another/.claude-plugin"
  printf '{"repository":"https://github.com/acme/toolkit"}\n' >"$t/seed/plugins/ff-dev-toolkit/.claude-plugin/plugin.json"
  printf '{"repository":"https://github.com/acme/toolkit-src"}\n' >"$t/seed/plugins/another/.claude-plugin/plugin.json"
  printf '/plugins/ff-dev-toolkit/mcp/node_modules/\n' >"$t/seed/.gitignore"
  printf '# 台帳\n\n### OBS-001: 掃除の候補に載らないブランチがある\n\n| Kind | problem | Count | 1 |\n\n- 2026-12-20: 実測（初回）\n' >"$t/seed/$LEDGER"
  printf 'c\n' >"$t/consumer/app.txt"
  if ! { tl_git init -q "$t/seed" && tl_git -C "$t/seed" add -A && tl_git -C "$t/seed" commit -qm seed \
    && tl_git init -q --bare "$t/toolkit-src.git" \
    && tl_git -C "$t/toolkit-src.git" config uploadpack.allowFilter true && tl_git -C "$t/toolkit-src.git" config gc.auto 0 \
    && tl_git -C "$t/toolkit-src.git" config receive.autogc false && tl_git -C "$t/toolkit-src.git" config maintenance.auto false \
    && tl_git -C "$t/seed" push -q "$src_url" main && cp -R "$t/toolkit-src.git" "$t/toolkit.git" && cp -R "$t/toolkit-src.git" "$t/toolkit-copy.git" \
    && tl_git clone -q "$src_url" "$t/mkt-src" \
    && cp -R "$t/seed" "$t/mkt-mirror" && rm -rf "$t/mkt-mirror/oss" \
    && tl_git -C "$t/mkt-mirror" remote add origin "$mirror_url" \
    && tl_git init -q "$t/consumer" && tl_git -C "$t/consumer" add -A && tl_git -C "$t/consumer" commit -qm c; } >"$t/err" 2>&1; then
    bad "TL0: fixture を構築できません（$(tail -n 1 "$t/err")）"
    return 0
  fi
  gh_says toolkit-src PRIVATE ADMIN
  gh_says toolkit PRIVATE ADMIN
  before="$(consumer_state)"

  # ── TL1〜TL3: 書き込める環境 ──────────────────────────────────────────────
  register "$t/mkt-src"
  tl_open_in "$t/consumer"; root="$TL_ROOT"
  if [[ "$TL_RC" -eq 0 && "$TL_KIND" == toolkit && "$TL_REPO" == acme/toolkit-src && "$root" == "$t/state/toolkit-ledger/clone."* && -f "$root/$LEDGER" ]]; then
    ok "TL1: 書き込める環境では開発元の台帳を使い捨ての置き場に開く"
  else
    bad "TL1: 書き込める環境では開発元の台帳を使い捨ての置き場に開く（rc=${TL_RC} / $(cat "$t/out" "$t/err")）"
    return 0
  fi
  if tl_fin "$root" knowledge-commit target && record_again "$root" \
    && tl_fin "$root" knowledge-commit add --source obs --id OBS-001 --summary 再発 -- "$LEDGER" \
    && tl_fin "$root" knowledge-commit commit; then
    ok "TL2: 開いた置き場で target・add・commit が既存の手順のまま通る"
  else
    bad "TL2: 開いた置き場で target・add・commit が既存の手順のまま通る（$(tail -n 3 "$t/err")）"
  fi
  if [[ -s "$t/lint.log" ]]; then ok "TL2b: commit 前の Markdown 検査が置き場でも動く"; else bad "TL2b: commit 前の Markdown 検査が置き場でも動く（疎な取り出しから suite か設定が落ち、黙って省かれています）"; fi
  if ! tl_fin "$t/consumer" toolkit-ledger close "$root" && [[ -d "$root" ]]; then
    ok "TL3: 未送信のコミットが残る置き場は close で消さない"
  else
    bad "TL3: 未送信のコミットが残る置き場は close で消さない（観測が黙って失われます）"
  fi
  if tl_fin "$root" knowledge-commit push && [[ "$(remote_ledger | /usr/bin/grep -c '^### OBS-')" -eq 1 ]] \
    && remote_ledger | /usr/bin/grep -F '| Count | 2 |' >/dev/null \
    && [[ "$(tl_git -C "$t/toolkit-src.git" diff --name-only main~1 main)" == "$LEDGER" ]]; then
    ok "TL3b: Count を足した記録がそのまま開発元の台帳へ届き、項目もほかのファイルも増えない"
  else
    bad "TL3b: Count を足した記録がそのまま開発元の台帳へ届き、項目もほかのファイルも増えない（$(tail -n 3 "$t/err")）"
  fi
  if [[ "$(consumer_state)" == "$before" ]]; then
    ok "TL3c: 導入先の HEAD・作業ツリー・ファイルは変わらない（台帳も作られない）"
  else
    bad "TL3c: 導入先の HEAD・作業ツリー・ファイルは変わらない（台帳も作られない）"
  fi
  if tl_fin "$t/consumer" toolkit-ledger close "$root" && [[ ! -e "$root" ]]; then ok "TL3d: 送信済みの置き場は close で片付く"; else bad "TL3d: 送信済みの置き場は close で片付く（$(tail -n 2 "$t/err")）"; fi

  # ── TL4: 照合後に別セッションが先に書いた回 ─────────────────────────────
  tl_open_in "$t/consumer"; root="$TL_ROOT"
  tl_git -C "$t/seed" pull -q "$src_url" main >/dev/null 2>&1
  printf -- '- 2026-12-25: 並行\n' >>"$t/seed/$LEDGER"
  tl_git -C "$t/seed" commit -qam parallel && tl_git -C "$t/seed" push -q "$src_url" main
  head="$(tl_git -C "$t/toolkit-src.git" rev-parse main)"
  if [[ -n "$root" ]] && printf -- '- 2026-12-26: 後着\n' >>"$root/$LEDGER" \
    && tl_fin "$root" knowledge-commit add --source obs --id OBS-001 --summary 後着 -- "$LEDGER"; then
    bad "TL4: 先に書かれた回は古い台帳のまま記録しない（add が通りました）"
  elif /usr/bin/grep -F 'コミット遅れている' "$t/err" >/dev/null && [[ "$(tl_git -C "$t/toolkit-src.git" rev-parse main)" == "$head" ]] \
    && ! tl_fin "$t/consumer" toolkit-ledger close "$root" && /usr/bin/grep -F '後着' "$root/$LEDGER" >/dev/null \
    && tl_fin "$t/consumer" toolkit-ledger close --discard "$root" && [[ ! -e "$root" ]]; then
    ok "TL4a: 台帳を編集しただけ（未コミット）の置き場は、close では消さず --discard で捨てる"
    tl_open_in "$t/consumer"
    if /usr/bin/grep -F '並行' "$TL_ROOT/$LEDGER" >/dev/null 2>&1; then
      ok "TL4: 先に書かれた回は止まり、捨てて開き直すと先着の記録から始まる"
    else
      bad "TL4: 開き直した置き場に先着の記録がありません"
    fi
  else
    bad "TL4: 先に書かれた回は止まり、未コミットの置き場は --discard でだけ捨てられる（$(tail -n 2 "$t/err")）"
  fi

  # ── TL4b〜TL4d: 既定の枝が clean でも、別の枝に未送信の記録が残る回（保護ブランチのため PR で送る経路） ──
  root="$TL_ROOT"
  if [[ -n "$root" ]] && tl_git -C "$root" switch -qc side && tl_git -C "$root" commit -q --allow-empty -m side \
    && tl_git -C "$root" switch -q main && ! tl_fin "$t/consumer" toolkit-ledger close "$root" && [[ -d "$root" ]]; then
    ok "TL4b: 別の枝にだけ未送信の記録がある置き場も close で消さない"
  else
    bad "TL4b: 別の枝にだけ未送信の記録がある置き場も close で消さない（$(tail -n 2 "$t/err")）"
  fi
  if [[ -d "$root/docs" ]] && ! tl_fin "$t/consumer" toolkit-ledger close --discard "$root/docs" && [[ -d "$root/docs" ]] \
    && mv "$root/.git/HEAD" "$t/HEAD" && ! tl_fin "$t/consumer" toolkit-ledger close "$root" \
    && /usr/bin/grep -F '状態を確認できません' "$t/err" >/dev/null && [[ -d "$root" ]]; then
    ok "TL4c: 置き場の中や、git が状態を答えられない置き場は消さず、未送信とも言い切らない"
  else
    bad "TL4c: 置き場の中や、git が状態を答えられない置き場は消さず、未送信とも言い切らない（$(tail -n 2 "$t/err")）"
  fi
  [[ ! -f "$t/HEAD" ]] || mv "$t/HEAD" "$root/.git/HEAD"
  if tl_git -C "$root" push -q origin side >/dev/null 2>&1 && tl_fin "$t/consumer" toolkit-ledger close "$root" && [[ ! -e "$root" ]]; then
    ok "TL4d: 枝を push し終えた置き場は close で片付く"
  else
    bad "TL4d: 枝を push し終えた置き場は close で片付く（$(tail -n 2 "$t/err")）"
  fi

  # ── TL5: 公開ミラーへは送らない ────────────────────────────────────────
  register "$t/mkt-mirror"
  expect_local "TL5: 公開ミラーだけの登録では、書き込み権限と台帳があっても送らない" "登録されていない"
  for name in "$t/mkt-src $t/mkt-mirror" "$t/mkt-mirror $t/mkt-src"; do
    # shellcheck disable=SC2086 # 2 つのパスへ分ける（fixture のパスに空白は無い）
    register $name
    tl_open_in "$t/consumer"
    if [[ "$TL_REPO" == acme/toolkit-src ]]; then ok "TL5b: 両方の登録では順序によらず開発元を選ぶ"; else bad "TL5b: 両方の登録では順序によらず開発元を選ぶ（${TL_KIND} / ${TL_REPO}）"; fi
    [[ -z "$TL_ROOT" ]] || tl_fin "$t/consumer" toolkit-ledger close "$TL_ROOT" || true
  done
  register "$t/mkt-src"
  gh_says toolkit-src PUBLIC ADMIN
  expect_local "TL5c: 目印を持つ checkout でも、GitHub が公開と答えたら送らない" "条件（非公開"
  gh_says toolkit-src PRIVATE ADMIN false true
  expect_local "TL5d: 非公開で書き込める fork へは送らない（開発元で数えられない）" "条件（非公開"
  gh_says toolkit-src PRIVATE ADMIN
  # 同じ履歴を持ち push も通るリポジトリへ向け直す（公開の fork を pushInsteadOf で指している環境）
  write_gitconfig "$(printf '[url "%s"]\n\tpushInsteadOf = %s' "$mirror_url" "$src_url")"
  expect_local "TL5e: 確認したリポジトリと実際の push 先が違えば、push が通る相手でも送らない" "push 先が確認済み"
  write_gitconfig "$(printf '[remote "origin"]\n\tpushurl = %s\n\tpushurl = %s' "$src_url" "$mirror_url")"
  expect_local "TL5f: push 先が 2 つあれば、片方が開発元でも送らない" "push 先が確認済み"
  write_gitconfig
  cp -R "$t/mkt-src" "$t/mkt-copy" && tl_git -C "$t/mkt-copy" config remote.origin.url https://github.com/acme/toolkit-copy.git
  gh_says toolkit-copy PRIVATE ADMIN
  register "$t/mkt-copy"
  expect_local "TL5g: 開発元を写した非公開リポジトリは、書き込めても開発元とみなさない" "宣言する開発元と違う"
  register "$t/mkt-src"

  # ── TL6: 書き込めない・確かめられない環境は従来どおり ─────────────────
  gh_says toolkit-src PRIVATE READ
  expect_local "TL6: 読み取り権限だけなら導入先の台帳" "条件（非公開"
  gh_says toolkit-src PRIVATE ADMIN true
  expect_local "TL6b: アーカイブ済みなら導入先の台帳" "条件（非公開"
  rm -f "$t/gh/toolkit-src.json"
  expect_local "TL6c: gh が答えられなければ導入先の台帳" "確認できない"
  gh_says toolkit-src PRIVATE WRITE
  rm -f "$t/claude/plugins/known_marketplaces.json"
  expect_local "TL6d: 登録が無ければ導入先の台帳" "登録されていない"
  for name in '{' ''; do
    printf '%s' "$name" >"$t/claude/plugins/known_marketplaces.json"
    expect_local "TL6d2: 登録簿が壊れていれば（中身: '${name}'）、登録が無いとは言わずに導入先の台帳" "登録簿を読めない"
  done
  register "$t/mkt-src"
  : >"$t/npm-fails"
  expect_local "TL6e: 検査の依存を入れられなければ、書き始める前に導入先の台帳へ戻る" "npm"
  register "$t/mkt-src" "$t/mkt-src2"
  cp -R "$t/mkt-src" "$t/mkt-src2"
  : >"$t/gh.log"
  expect_local "TL6e2: 同じ開発元が 2 か所に登録されていても、導入先の台帳へ戻る" "npm"
  if [[ "$(/usr/bin/grep -c '' "$t/gh.log")" -eq 1 ]]; then ok "TL6e3: 結果の変わらない確認とクローンを、登録の数だけ繰り返さない"; else bad "TL6e3: 結果の変わらない確認とクローンを、登録の数だけ繰り返さない（照会 $(/usr/bin/grep -c '' "$t/gh.log") 回）"; fi
  rm -f "$t/npm-fails"
  tl_git -C "$t/mkt-src2" config remote.origin.url git@github.com:acme/toolkit-src.git
  write_gitconfig "$(printf '[url "git@no-access:"]\n\tinsteadOf = https://github.com/acme/')"
  : >"$t/gh.log"
  tl_open_in "$t/consumer"
  if [[ "$TL_KIND" == toolkit && "$(/usr/bin/grep -c '' "$t/gh.log")" -eq 2 ]]; then ok "TL6e4: 同じ開発元でも、https で取得できなければ、ssh の URL で登録された候補を試す"; else bad "TL6e4: 同じ開発元でも、https で取得できなければ、ssh の URL で登録された候補を試す（${TL_KIND} / ${TL_REASON}）"; fi
  rm -rf "$t/state/toolkit-ledger"
  write_gitconfig
  register "$t/mkt-src"
  : >"$t/no-receive-pack"
  expect_local "TL6f: push できなければ、書き始める前に導入先の台帳へ戻る" "push できない"
  mv "$t/no-receive-pack" "$t/no-upload-pack"
  expect_local "TL6f2: gh は通っても git で取得できなければ導入先の台帳" "取得できない"
  rm -f "$t/no-upload-pack"
  write_gitconfig "$(printf '[user]\n\temail =')"
  expect_local "TL6f3: 置き場で commit できない（user.email が無い）なら導入先の台帳" "user.email"
  write_gitconfig
  tl_git -C "$t/mkt-src" config --unset remote.origin.url
  expect_local "TL6f4: 登録された checkout の remote を読めなければ、登録が無いとは言わない" "remote を読めない"
  : >"$t/gh.log"
  for name in acme/toolkit-src.git https://git.example.com/acme/toolkit-src.git; do
    tl_git -C "$t/mkt-src" config remote.origin.url "$name"
    expect_local "TL6g: github.com 以外の remote（${name%%/*}）を github.com の開発元とみなさない" "github.com のリポジトリとして読めない"
  done
  if [[ ! -s "$t/gh.log" ]]; then ok "TL6h: github.com 以外の remote では gh を呼ばない"; else bad "TL6h: github.com 以外の remote では gh を呼ばない（$(cat "$t/gh.log")）"; fi
  cp -R "$t/mkt-src" "$t/mkt-other"
  tl_git -C "$t/mkt-src" config remote.origin.url "$src_url"
  register "$t/mkt-other" "$t/mkt-copy" "$t/mkt-src"
  tl_open_in "$t/consumer"
  if [[ "$TL_KIND" == toolkit && "$TL_REPO" == acme/toolkit-src ]]; then ok "TL6i: 目印を持つ候補が条件を満たさなければ、次の候補を見る"; else bad "TL6i: 目印を持つ候補が条件を満たさなければ、次の候補を見る（${TL_KIND} / ${TL_REASON}）"; fi
  [[ -z "$TL_ROOT" ]] || tl_fin "$t/consumer" toolkit-ledger close "$TL_ROOT" || true

  # ── TL7〜TL9: 開発元での実行・別ホスト・片付けの範囲 ────────────────────
  : >"$t/gh.log"
  tl_open_in "$t/seed/docs"
  if [[ "$TL_RC" -eq 0 && "$TL_KIND" == self && ! -s "$t/gh.log" ]] && no_clones; then
    ok "TL7: 開発元で実行した回は従来の経路（置き場も照会も作らない）"
  else
    bad "TL7: 開発元で実行した回は従来の経路（置き場も照会も作らない）（rc=${TL_RC} / ${TL_KIND}）"
  fi
  # 登録簿が壊れていても、ほかのホストの登録は使う。権限は MAINTAIN で見る（WRITE は TL6d〜TL6i、ADMIN は TL1）
  printf '{' >"$t/claude/plugins/known_marketplaces.json"
  gh_says toolkit-src PRIVATE MAINTAIN
  for name in "Codex:codex/.tmp/marketplaces/toolkit" "grok:grok/marketplace-cache/0123456789abcdef" "Antigravity:state/antigravity/repos/acme__toolkit-src"; do
    head="$t/${name#*:}"; name="${name%%:*}"
    mkdir -p "${head%/*}" && cp -R "$t/mkt-src" "$head"
    tl_open_in "$t/consumer"
    if [[ "$TL_KIND" == toolkit && "$TL_REPO" == acme/toolkit-src ]]; then ok "TL8: ${name} だけに登録した環境でも開発元を見つける"; else bad "TL8: ${name} だけに登録した環境でも開発元を見つける（${TL_KIND} / ${TL_REASON}）"; fi
    [[ -z "$TL_ROOT" ]] || tl_fin "$t/consumer" toolkit-ledger close "$TL_ROOT" || true
    rm -rf "$head"
  done
  if ! tl_fin "$t/consumer" toolkit-ledger close --discard "$t/consumer" && [[ "$(consumer_state)" == "$before" ]]; then
    ok "TL9: close は自分が作った置き場の外を消さない"
  else
    bad "TL9: close は自分が作った置き場の外を消さない"
  fi
}
