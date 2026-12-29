#!/usr/bin/env bash
# 空振り検出: 応答確認の CLI を空の一時フォルダから探す 1 行を外しても、見つけた CLI を絶対パスへ直すのを移動の後へ回しても、作業フォルダに置いた同名プログラムの検査 1 件だけが赤（2026-12-28 WSL 実測）。
# 空振り検出: 見出し「初回」と「初回セットアップ」の対照で旧判定は前者を誤検知し 1 件失敗（2026-12-18 macOS）。
# 空振り検出: 長いフェンス・コメント・巡の表記違い・表と併記・重複日付・時刻 0・認証期限切れの対照追加で修正前は 9 件失敗（2026-12-18 macOS）。
# workflow-doctor（導入先の入口規範とスキルの判定順の矛盾検査）の回帰テスト。
#
# 2 層で固定する（assess-impact の形に倣う）:
#   (A) 生成器規則のドリフト — SKILL.md の検査表に 16 項目が在り、--fix を持たない契約が書かれていること
# 空振り検出: 検査 14〜16 の追加前は 19 件が赤。宣言が見本だけの回、巡回記録の不在・破損、正常終了で固定応答の無い回も個別に検査（2026-12-18 macOS）。
#   (B) fixture — 「issue化必須」を含む CLAUDE.md で FAIL 1 が該当行を名指しし rc=1、直した fixture で rc=0。
#       節の欠落は WARN、必須語の欠落は FAIL、Stop hook の旧 reminder は FAIL、grep 失敗は FAIL。
#       --offline で gh を使わない（ネットワークに出ない）。
#
# 空振り検出: 強制起票の言い換えや別名のスコープ外節を入力し、検出しない旧実装では fixture 2d / 3b が赤。別のスコープ外節だけに必須語がある負対照も固定する。
# 空振り検出: 検査12の source不在・既定available・WARNのFAIL化・空入口の許容・Terminal語だけでの除外を各1変異で赤と実測（2026-10-24）。正例12/負例14と不在・空・検索失敗のfixtureを要求する。入口不在はSUMMARYまで完走し、Bash 3.2の空配列abortを成功にしない。
# 空振り検出: grep の再照合・必須語・除外語へ rc2 を注入すると旧 helper は3件赤、修正後は初期検索と合わせ4経路すべて FAIL12（2026-10-24 実測）。
# 空振り検出（Issue `#2089`）: 契約表の行が当たらない入力でも緑に倒さない — Draft / 特定 CLI の常時必須の旧文言は FAIL 8 / 9 を名指しで要求し（検査が無い旧実装では fixture 7 / 8 が赤）、否定・条件付きの文は OK を要求する。提案の根拠が 0 件の入力では「提案なし」の 1 行を要求し（空の提案節は 10c が赤）、gh が失敗した Draft 一覧は SKIP 11 を要求する（0 件の OK に畳む実装は 11 が赤）。
# 空振り検出（Issue `#2111`）: 検査 9 の除外は 1 つずつ効きを固定する — 8b は 1 行が新しい除外 1 つだけに当たり、除外を 1 つ外した変異（exempt の在れば / 有れば、strip の `@` 必須）はそれぞれ対応する行だけが FAIL 9 になって 8b が赤（実測）。逆に除外を広げた変異（素の「のみ」/ `@` 単体を exempt へ / `@` 注記を strip ではなく exempt へ）は 8c が赤（実測）。
# 空振り検出（Issue `#2101`）: strip のリダイレクト注記（`</dev/null` が必須）を外した変異は 8d の 1 本目が FAIL 9 になって赤、先頭文字の制限を外して英字始まりの code span まで消す変異（「`codex` 必須」を消す）は 8c と 8d の 2 本目が赤、助詞の `(が|は|を)?` を素の `が?` へ戻す変異は 8d の 1 本目の助詞の無い行と「は必須」の行が LC_ALL=C で strip されず赤、span の空白禁止を外す変異（`[^`[:space:]]*` を `[^`]*` へ）は 8d の 2 本目 3 行目（「`< /dev/null codex exec review` 必須」）が赤、半角スペースだけの禁止へ狭める変異（`[^` ]*`）は 8d のタブ区切りの行が赤（実測）。
# 空振り検出: 重複レビューの禁止文（「を追加の必須レビューとして重ねない」）は strip で句だけを消す — strip から句を外す変異は 8e の 1 本目が FAIL 9 になって赤、句の代わりに「重ねない」を exempt へ足す変異は 8e の 2 本目（「Codex レビューは必須（他の CLI は重ねない）」と禁止文と同じ行の常時必須）が OK 9 に倒れて赤（2026-11-03 実測）。
# 空振り検出（検査 13。2026-11-21 WSL 実測。1 変異ずつ注入し、赤転しなかった変異は無し）: w/crlf の判定を外すと 13a・13c など 7 件が赤、eol=crlf / -text の除外を外すと 13b・13d の 3 件が赤、eol=lf の分類を外すと 13c の 3 件が赤、.gitattributes の CR を落とさないと 13c の 1 件が赤。SKIP の分岐（rev-parse の失敗・下位ディレクトリ・ls-files の失敗・追跡 0 件・解釈できない行の混在・読めない .gitattributes）は 1 つ外すごとに 13e の対応する 1 件が赤。fixture が狙った状態（w/ 欄と attr 欄）でなければ doctor の前に赤にし、git の stub は素通しの対照で WARN 13 を要求する。
#
# 空振り検出（検査 10 一本化・隠蔽。ADR-099 / Issue `#3176`）: AGENTS.md 単一入口で OK 10 / 提案なし、CLAUDE.md・.claude/CLAUDE.md・CLAUDE.local.md の隠蔽残存で WARN 10 + SUGGEST 10、独立行 `@AGENTS.md` import のみ互換除外（本文中の言及は除外しない）、CLAUDE.md のみで WARN 10 + `/init-agents-md` 提案を固定する。
#
# 変異検出: workflow-doctor.sh の Stop hook のパス判定を `/` 始まりだけへ戻すと 5c2 の MSYS ケースが赤（C:/… を --root へ連結して SKIP 3。130/1）。実機の MSYS / Cygwin では 5c2 を部分 skip にする（2026-10-26 WSL 実測。Issue `#2367`）。
# 変異検出（2026-09-16 実測。赤転しなかった変異は無し）:
#   OLD_PATTERN から `|口にした時点で.*起票` を落とす → fixture 2b（第 3 選択肢だけの旧文言）が赤
#   hook 検査の `! grep -q 'YAGNI'` を外す → fixture 4b（即起票の語を残しつつ YAGNI を持つ reminder）が誤って FAIL になり赤
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$PLUGIN_ROOT/scripts/workflow-doctor.sh"
SKILL="$PLUGIN_ROOT/skills/workflow-doctor/SKILL.md"
EOL_DOC_FILE="$PLUGIN_ROOT/docs-template/05-operations/deployment/markdown-patch-discipline.md"
# fixture の git リポジトリは隔離初期化を通す（GIT_DIR が export された環境で外側の index へ add しない）
# shellcheck source=../lib/git-fixture.sh
. "$PLUGIN_ROOT/tests/lib/git-fixture.sh"

PASS=0; FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
# 実行できない検査は成功に数えない。部分 skip は字下げ 2 つの skip 行だけ。
part_skip() { echo "  ○ skip: $1"; }

[ -f "$TARGET" ] || { echo "✗ workflow-doctor.sh が見つかりません: $TARGET" >&2; exit 1; }
[ -f "$SKILL" ] || { echo "✗ SKILL.md が見つかりません: $SKILL" >&2; exit 1; }

if _t="$(mktemp -d "${TMPDIR:-/tmp}/ff-workflow-doctor.XXXXXX" 2>&1)" && [ -d "$_t" ]; then
  TEST_TMP="$_t"
else
  echo "✗ 一時ディレクトリを作成できません: $_t" >&2; exit 1
fi
REACHED_END=0
cleanup() {
  local rc=$?
  rm -rf "$TEST_TMP"
  if [ "$REACHED_END" -ne 1 ] && [ "$rc" -eq 0 ]; then
    echo "✗ workflow-doctor: 最後まで到達しませんでした" >&2; rc=1
  fi
  exit "$rc"
}
trap cleanup EXIT

# ---- (A) SKILL.md の生成器規則 ---------------------------------------------------
for needle in "| 1 | 判定順の矛盾" "| 2 | 節の必須語" "| 3 | hook の文言" "| 4 | 起票の受け皿" "| 5 | ラベルの実在" "| 6 | 親無し Issue" "| 7 | 環境変数" "| 8 | Draft PR" "| 9 | レビュー担当" "| 10 | 入口の一本化・隠蔽" "| 11 | Draft の実態" "| 12 | 長時間ゲートの表示" "| 13 | 作業ツリーの行末" "| 14 | レビューの決まり" "| 15 | 巡回の実績" "| 16 | 担当の応答"; do
  if grep -qF "$needle" "$SKILL"; then ok "SKILL.md の検査表に「${needle#| }」がある"; else bad "SKILL.md の検査表に「${needle#| }」が無い"; fi
done
# shellcheck disable=SC2016  # バッククォートを含む固定文字列（展開しないのが正）
if grep -qF -- '`--fix` は**意図的に持たない**' "$SKILL"; then ok "SKILL.md が --fix を持たない契約を書いている"; else bad "SKILL.md に --fix を持たない契約が無い"; fi
if grep -qF 'scripts/workflow-doctor.sh' "$SKILL"; then ok "SKILL.md が同梱スクリプトを名指ししている"; else bad "SKILL.md が同梱スクリプトを名指ししていない"; fi

# ---- (B) fixture ------------------------------------------------------------------
GOOD_CLAUDE='# CLAUDE.md

## Git Workflow

1. 着手前

## スコープ外の発見

1. YAGNI: 追跡しない
2. 同 PR インライン
3. 既存 bundle へ追記
4. 新規は bundle 単位のみ

## 次の節

無関係な本文'

make_root() { # $1 name, $2 CLAUDE.md body, $3 (optional) AGENTS.md body
  local dir="$TEST_TMP/$1"
  mkdir -p "$dir/.claude"
  printf '%s\n' "$2" > "$dir/CLAUDE.md"
  [ -n "${3:-}" ] && printf '%s\n' "$3" > "$dir/AGENTS.md"
  printf '{}\n' > "$dir/.claude/settings.json"
  echo "$dir"
}
NOGLOBAL="$TEST_TMP/no-global-CLAUDE.md"   # 存在しないパスを渡し、実機のグローバル CLAUDE.md を読まない

# handoff env（FF_DEV_TOOLKIT_ROOT 等）は中和して呼ぶ。継承したままだと、消えた root を指す handoff で
# script 側 root ガードが先に exit 2 を返し、引数解決の rc=2 検査がガード経由で「成立」する（レビューで実測）。
DOCTOR=(env -u FF_DEV_TOOLKIT_ROOT -u CLAUDE_PLUGIN_ROOT -u GROK_PLUGIN_ROOT -u FF_DEV_TOOLKIT_SKILL_FILE bash "$TARGET")
run_doctor() { # $1 root, rest: extra args
  local root="$1"; shift
  "${DOCTOR[@]}" --root "$root" --global-claude "$NOGLOBAL" --settings "$root/.claude/settings.json" --offline "$@" 2>&1
}

# 1. 良い状態 → rc=0、SUMMARY fail=0
d="$(make_root good "$GOOD_CLAUDE")"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q '^SUMMARY fail=0 ' <<<"$out"; then ok "良い状態 → rc=0 / fail=0"; else bad "良い状態で rc=${rc}: $(printf '%s' "$out" | tail -2 | tr '\n' ' ')"; fi

# 2. 旧文言（issue化必須）→ rc=1 で FAIL 1 が該当行（path:line）を名指し、FIXTEXT が出る
d="$(make_root old "$GOOD_CLAUDE
- スコープ外の発見はissue化必須")"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t1\t.*CLAUDE\\.md:[0-9]+:.*issue化必須' <<<"$out"; then ok "旧文言 → rc=1 / FAIL 1 が行を名指し"; else bad "旧文言を検知できない（rc=${rc}）"; fi
if grep -q $'^FIXTEXT\t1\t' <<<"$out"; then ok "旧文言の FIXTEXT（置換案）が出る"; else bad "FIXTEXT が出ない"; fi

# 2b. 第 3 選択肢（口にした時点で…起票）だけに当たる旧文言（AGENTS.md 側）→ FAIL 1
d="$(make_root third "$GOOD_CLAUDE" '# AGENTS.md
別 Issue 化を口にした時点で、同じ turn 内で起票し、番号を残す。')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t1\t.*AGENTS\\.md:[0-9]+:' <<<"$out"; then ok "第 3 選択肢だけの旧文言（AGENTS.md）→ FAIL 1"; else bad "第 3 選択肢の旧文言を検知できない（rc=${rc}）"; fi

# 2c. グローバル CLAUDE.md 側の旧文言（デフォルトは即 Issue 起票）→ FAIL 1
d="$(make_root global "$GOOD_CLAUDE")"
printf '%s\n' '# global' '- **スコープ外**: デフォルトは即 Issue 起票' > "$TEST_TMP/global-old.md"
out="$("${DOCTOR[@]}" --root "$d" --global-claude "$TEST_TMP/global-old.md" --settings "$d/.claude/settings.json" --offline 2>&1)"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t1\t.*global-old\\.md:[0-9]+:' <<<"$out"; then ok "グローバル CLAUDE.md の旧文言 → FAIL 1"; else bad "グローバル側の旧文言を検知できない（rc=${rc}）"; fi

# 2d. 実測した旧ルールの言い換えは、対象ファイルと一致行を必ず FAIL 1 へ出す。
for rule in \
  'スコープ外の問題を見つけた場合は、即座に GitHub Issue を作成する。' \
  'スコープ外は即座にGitHub Issueを作成する。' \
  'スコープ外の発見はIssue化して即続行' \
  'スコープ外の発見は Issue 化して即続行' \
  'スコープ外の発見はissue化して即続行' \
  '即座に Issue を作成する' \
  '即座にIssueを作成する' \
  '即座に GitHub Issue を起票する' \
  '即座にGitHub Issueを起票する' \
  '即座に Issue を起票する' \
  '即座にIssueを起票する' \
  '即座にGitHub issueを作成する' \
  '「別Issue」と言ったら即座に `/out-of-scope-issue` で起票する' \
  '別Issue化を口にした/書いた時点で起票する'; do
  d="$(make_root variants "$GOOD_CLAUDE" "$rule")"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t1\t.*AGENTS\\.md:1:' <<<"$out"; then
    ok "旧ルールの言い換え → FAIL 1: $rule"
  else
    bad "旧ルールの言い換えを検知できない（rc=${rc}）: $rule"
  fi
done

# 2e. 正規4段ルールと、その意味を変えないスキル呼出し文は誤検出しない。
d="$(make_root positive "$GOOD_CLAUDE" 'YAGNI → 同 PR インライン → 既存 bundle へ追記 → bundle 単位で新規起票。
判定は /out-of-scope-issue を通し、必要と判断した場合だけ GitHub Issue を作成する。
即座に起票せず、YAGNI → インライン → bundle 追記 → bundle 単位で Issue を起票。
Critical は即座に修正し、前提を覆す指摘は別 Issue を作成して切り出す。')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^OK\t1\t' <<<"$out"; then ok "正規4段と条件付き起票 → OK 1"; else bad "正規4段を旧ルールとして誤検出（rc=${rc}）"; fi

# 3. 節が無い → WARN 2（rc=0）/ 節はあるが YAGNI が無い → FAIL 2（rc=1）
d="$(make_root nosection '# CLAUDE.md

## 別の節

YAGNI bundle')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^WARN\t2\t.*節が無い' <<<"$out"; then ok "節が無い → WARN 2（rc=0）"; else bad "節の欠落が WARN にならない（rc=${rc}）"; fi
d="$(make_root noyagni "$(printf '%s\n' "$GOOD_CLAUDE" | sed 's/YAGNI: 追跡しない/追跡しない/')")"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t2\t.*YAGNI が無い' <<<"$out"; then ok "節から YAGNI が消えた → FAIL 2"; else bad "YAGNI の欠落を検知できない（rc=${rc}）"; fi

# 3b. 別見出しでも必須語を検査し、後続節の語では欠落を埋めない。
for heading in '## スコープ外問題の取り扱い' '## スコープ外の発見と対応'; do
  d="$(make_root aliases "$heading
必須語のない旧節
## 後続節
YAGNI bundle")"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t2\t.*YAGNI が無い' <<<"$out" && grep -q $'^FAIL\t2\t.*bundle が無い' <<<"$out"; then
    ok "別見出しの欠落 → FAIL 2: $heading"
  else
    bad "別見出しを未導入と誤判定、または後続節で補完（rc=${rc}）: $heading"
  fi
  d="$(make_root aliases-good "${GOOD_CLAUDE/## スコープ外の発見/$heading}")"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q $'^OK\t2\t.*bundle あり' <<<"$out"; then ok "別見出しの正規4段 → OK 2: $heading"; else bad "別見出しの正規4段を検査できない（rc=${rc}）"; fi
done

# 3c. 次の節もスコープ外見出しでも、先行節の欠落をその語で埋めない。
d="$(make_root two-sections '## スコープ外の発見
必須語なし
## スコープ外問題の取り扱い
YAGNI bundle')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t2\t.*YAGNI が無い' <<<"$out" && grep -q $'^FAIL\t2\t.*bundle が無い' <<<"$out"; then ok "次のスコープ外節で先行欠落を埋めない → FAIL 2"; else bad "スコープ外の2節を連結して欠落を補完（rc=${rc}）"; fi

# 4. Stop hook の reminder が旧形（即起票だけで YAGNI 無し）→ FAIL 3 / YAGNI を持つ reminder → OK 3
d="$(make_root hook "$GOOD_CLAUDE")"
mkdir -p "$d/hooks"
printf '%s\n' '#!/usr/bin/env python3' 'reason = "STEP3 それ以外 → gh issue create で即起票"' > "$d/hooks/guard.py"
# JSON は jq -n で作る（printf の書式内 `\"` は bash 3.2 で `"` に落ちて JSON が壊れ、「解釈できない」の FAIL 3 で
# テストが空回りする — レビューで実測）。fixture が有効 JSON であることも jq -e で確かめる
hook_settings() { # $1 command string, $2 dest
  jq -n --arg c "$1" '{hooks:{Stop:[{hooks:[{type:"command",command:$c}]}]}}' > "$2" && jq -e . "$2" > /dev/null
}
if command -v jq >/dev/null 2>&1; then
  hook_settings "python3 \"$d/hooks/guard.py\"" "$d/.claude/settings.json" || bad "fixture の settings.json が有効 JSON にならない"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*'"$d/hooks/guard.py" <<<"$out"; then ok "Stop hook の旧 reminder → FAIL 3（解決済みパスを名指し）"; else bad "hook の旧 reminder を検知できない（rc=${rc} / $(printf '%s' "$out" | grep -E $'\t3\t' | head -1)）"; fi
  # 「即起票」の語を STEP4 に残しつつ YAGNI を持つ reminder（4 段の reminder は STEP4 で bundle 単位の即起票を言う）。
  # `! grep -q 'YAGNI'` を外す変異はこの fixture を FAIL 3 に倒す（語の共存で否定条件の有無を固定する）。
  printf '%s\n' '#!/usr/bin/env python3' 'reason = "STEP1 YAGNI → 対応も Issue も作らない / STEP3 既存 bundle へ追記 / STEP4 bundle 単位で即起票"' > "$d/hooks/guard.py"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q $'^OK\t3\t' <<<"$out"; then ok "YAGNI を持つ reminder（即起票の語つき）→ OK 3"; else bad "新しい reminder が誤って FAIL になる（rc=${rc}）"; fi
else
  printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"python3 x.py"}]}]}}' > "$d/.claude/settings.json"
  out="$(run_doctor "$d")"; rc=$?
  if grep -q $'^SKIP\t3\t' <<<"$out"; then ok "jq 不在では hook 検査が SKIP（緑にしない）"; else bad "jq 不在で hook 検査が SKIP にならない"; fi
  part_skip "jq 不在のため hook の正例は未検証"
fi

# 4c. 追加した語族は Stop hook の inline / script のどちらにも届く。
if command -v jq >/dev/null 2>&1; then
  d="$(make_root hook-variants "$GOOD_CLAUDE")"
  mkdir -p "$d/hooks"
  for rule in '即座に GitHub Issue を作成する' 'スコープ外の発見はIssue化して即続行'; do
    hook_settings "echo $rule" "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
    out="$(run_doctor "$d")"; rc=$?
    if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*command 文字列' <<<"$out"; then ok "追加語族の inline hook → FAIL 3: $rule"; else bad "追加語族が inline hook に届かない（rc=${rc}）"; fi
    printf '%s\n' '#!/usr/bin/env bash' "# $rule" > "$d/hooks/guard.sh"
    hook_settings "bash $d/hooks/guard.sh" "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
    out="$(run_doctor "$d")"; rc=$?
    if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*'"$d/hooks/guard.sh" <<<"$out"; then ok "追加語族の script hook → FAIL 3: $rule"; else bad "追加語族が script hook に届かない（rc=${rc}）"; fi
  done
else
  part_skip "jq 不在のため追加語族の hook 検査は未検証"
fi

# 5. --offline の 4〜6・11 は SKIP として数える（緑にしない）。fixture は git の作業ツリーではないので検査 13 も SKIP になる。
#    jq 不在の環境では検査 3 も SKIP になるので期待値を 1 足す。標準の AGENTS.md 単一入口で warn=0 を固定する
d="$TEST_TMP/offline"; mkdir -p "$d/.claude"; printf '{}\n' > "$d/.claude/settings.json"; printf '%s\n' "$GOOD_CLAUDE" > "$d/AGENTS.md"
out="$(run_doctor "$d")"
if command -v jq >/dev/null 2>&1; then want_skip=5; else want_skip=6; fi
if grep -q "^SUMMARY fail=0 warn=0 skip=${want_skip}\$" <<<"$out"; then ok "--offline で 4〜6・11 と git 外の 13 が SKIP ${want_skip} 件として数えられる（AGENTS.md 単一で warn=0）"; else bad "--offline の SKIP 計上が違う: $(printf '%s' "$out" | tail -1)"; fi

# 5b. settings.json が壊れている（末尾カンマ）→ FAIL 3（jq の失敗を「設定は無い」に畳まない）
if command -v jq >/dev/null 2>&1; then
  d="$(make_root badjson "$GOOD_CLAUDE")"
  printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"python3 x.py"},]}]}}' > "$d/.claude/settings.json"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*解釈できない' <<<"$out"; then ok "壊れた settings.json → FAIL 3（fail-closed）"; else bad "壊れた settings.json が FAIL にならない（rc=${rc}）"; fi
else
  part_skip "jq 不在のため settings.json 破損の検査は未検証"
fi

# 5c. settings.local.json（既定対象）にだけ旧 reminder の hook がある → FAIL 3。既定対象を使うため --settings を渡さず、
#     グローバル側は CLAUDE_CONFIG_DIR を空の一時ディレクトリへ向けて読まない
if command -v jq >/dev/null 2>&1; then
  d="$(make_root localjson "$GOOD_CLAUDE")"
  mkdir -p "$d/hooks" "$TEST_TMP/cfg"
  printf '%s\n' '#!/usr/bin/env python3' 'reason = "STEP3 それ以外 → gh issue create で即起票"' > "$d/hooks/guard.py"
  hook_settings 'python3 "$CLAUDE_PROJECT_DIR/hooks/guard.py"' "$d/.claude/settings.local.json" || bad "fixture の settings.local.json が有効 JSON にならない"
  out="$(CLAUDE_CONFIG_DIR="$TEST_TMP/cfg" "${DOCTOR[@]}" --root "$d" --global-claude "$NOGLOBAL" --offline 2>&1)"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*'"$d/hooks/guard.py" <<<"$out"; then ok "settings.local.json の旧 reminder（\$CLAUDE_PROJECT_DIR を root へ展開）→ FAIL 3"; else bad "settings.local.json を既定で見ていない / 展開が違う（rc=${rc} / $(printf '%s' "$out" | grep -E $'\t3\t' | head -1 | cut -c1-120)）"; fi
  # 5c2. Stop hook のスクリプトがドライブ文字の形（C:/…）。MSYS / Cygwin では絶対パスとしてそのまま読み、他の OS では
  #      --root へ連結する（Issue `#2367`）。OSTYPE を差し替え、起動時 cwd にだけ「C:」ディレクトリを置いて結果を分ける
  case "${OSTYPE:-}" in
    msys* | cygwin*) part_skip "実機の MSYS / Cygwin では C:/… が本物のドライブを指すため 5c2 は未検証"; part_skip "実機の MSYS / Cygwin では C:/… を --root へ連結する経路は未検証" ;;
    *)
      d="$(make_root drivehook "$GOOD_CLAUDE")"
      mkdir -p "$TEST_TMP/drive/C:/hooks"
      printf '%s\n' '#!/usr/bin/env python3' 'reason = "STEP3 それ以外 → gh issue create で即起票"' > "$TEST_TMP/drive/C:/hooks/guard.py"
      hook_settings 'python3 "C:/hooks/guard.py"' "$d/.claude/settings.json" || bad "fixture の settings.json が有効 JSON にならない"
      out="$(cd "$TEST_TMP/drive" && OSTYPE=msys run_doctor "$d")"; rc=$?
      if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*: C:/hooks/guard.py$' <<<"$out"; then ok "MSYS: Stop hook の C:/… をそのまま読む → FAIL 3"; else bad "MSYS で C:/… の Stop hook を絶対パスとして読まない（rc=${rc} / $(printf '%s' "$out" | grep -E $'\t3\t' | head -1 | cut -c1-120)）"; fi
      out="$(cd "$TEST_TMP/drive" && OSTYPE=linux-gnu run_doctor "$d")"; rc=$?
      if grep -q $'^SKIP\t3\t.*読めない.*'"$d/C:/hooks/guard.py" <<<"$out"; then ok "他の OS: Stop hook の C:/… を --root へ連結する（読めず SKIP 3）"; else bad "他の OS で C:/… の Stop hook を --root へ連結しない（rc=${rc} / $(printf '%s' "$out" | grep -E $'\t3\t' | head -1 | cut -c1-120)）"; fi
      ;;
  esac
  # 5d. inline の command 文字列に旧文言 → FAIL 3 / YAGNI を持つ inline は OK（スクリプト側と同じ連言）
  d="$(make_root inlinecmd "$GOOD_CLAUDE")"
  hook_settings 'echo 別 Issue 化を口にした時点で必ず起票する' "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*command 文字列' <<<"$out"; then ok "inline command の旧文言 → FAIL 3"; else bad "inline command の旧文言を検知できない（rc=${rc}）"; fi
  hook_settings 'echo STEP1 YAGNI なら起票しない / STEP4 bundle 単位で即起票' "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 0 ] && ! grep -q $'^FAIL\t3\t' <<<"$out"; then ok "YAGNI を持つ inline command → FAIL にしない"; else bad "YAGNI を持つ inline command が誤って FAIL になる（rc=${rc}）"; fi
  # 5f. YAGNI は持つが STEP3 が「gh issue create で即起票」のままで bundle が無い → FAIL 3（スクリプト本文 / inline の両方で同じ判定）
  d="$(make_root elifpath "$GOOD_CLAUDE")"
  mkdir -p "$d/hooks"
  printf '%s\n' '#!/usr/bin/env python3' 'reason = "STEP1 YAGNI 違反 → 黙る / STEP3 それ以外 → gh issue create で即起票"' > "$d/hooks/guard.py"
  hook_settings "python3 \"$d/hooks/guard.py\"" "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*bundle への追記が無い' <<<"$out"; then ok "YAGNI ありでも STEP3 が即起票のまま（bundle 無し）→ FAIL 3（スクリプト）"; else bad "elif 経路（bundle 無し）を検知できない（rc=${rc}）"; fi
  hook_settings 'echo STEP1 YAGNI 違反 → 黙る / STEP3 それ以外 → gh issue create で即起票' "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*bundle への追記が無い' <<<"$out"; then ok "同じ reminder を inline に置いても FAIL 3（配置で判定が変わらない）"; else bad "inline の elif 経路を検知できない（rc=${rc}）"; fi
  # 5g. スクリプト本文に検査 1 と同じ語族（issue化必須）→ FAIL 3（ファイル側の検査語を狭めない）
  printf '%s\n' '#!/usr/bin/env python3' 'reason = "スコープ外の発見はissue化必須"' > "$d/hooks/guard.py"
  hook_settings "python3 \"$d/hooks/guard.py\"" "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*旧文言' <<<"$out"; then ok "スクリプト本文の issue化必須 → FAIL 3（検査 1 と同じ語族）"; else bad "スクリプト側の検査語が狭い（rc=${rc}）"; fi
  # 5e. command に 2 本のスクリプトがあり、2 本目だけ旧 reminder → FAIL 3（先頭 1 本だけを見ない）
  d="$(make_root twopaths "$GOOD_CLAUDE")"
  mkdir -p "$d/hooks"
  printf '%s\n' '#!/usr/bin/env python3' 'reason = "STEP1 YAGNI / STEP4 bundle"' > "$d/hooks/a.py"
  printf '%s\n' '#!/usr/bin/env python3' 'reason = "STEP3 それ以外 → gh issue create で即起票"' > "$d/hooks/b.py"
  hook_settings "python3 \"$d/hooks/a.py\" && python3 \"$d/hooks/b.py\"" "$d/.claude/settings.json" || bad "fixture が有効 JSON にならない"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t3\t.*'"$d/hooks/b.py" <<<"$out"; then ok "command 内の 2 本目のスクリプトの旧 reminder → FAIL 3"; else bad "2 本目のスクリプトを見ていない（rc=${rc}）"; fi
else
  part_skip "jq 不在のため settings.local.json の検査は未検証"
  part_skip "jq 不在のため inline command の検査は未検証"
  part_skip "jq 不在のため YAGNI つき inline の検査は未検証"
  part_skip "jq 不在のため 2 本目のスクリプトの検査は未検証"
  part_skip "jq 不在のため elif 経路のスクリプト検査は未検証"
  part_skip "jq 不在のため elif 経路の inline 検査は未検証"
  part_skip "jq 不在のため issue化必須 の検査は未検証"
fi

# 7. 検査 8（Draft PR の旧文言）: 作る指示は FAIL 8 + FIXTEXT、否定・廃止を述べる行は OK 8
for rule in \
  'PR は Draft PR で作成し、レビュー後に Ready にする' \
  'PR はドラフトPRで作る' \
  'gh pr create --draft --base develop' \
  'gh pr create -d --fill' \
  'gh pr ready 12 --undo' \
  'Push and open it as a draft PR.' \
  'PR はドラフト PR として出す'; do
  d="$(make_root draft "$GOOD_CLAUDE" "$rule")"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t8\t.*AGENTS\\.md:1:' <<<"$out" && grep -q $'^FIXTEXT\t8\t.*gh pr ready' <<<"$out"; then
    ok "Draft の旧文言 → FAIL 8 + FIXTEXT: $rule"
  else
    bad "Draft の旧文言を検知できない（rc=${rc}）: $rule"
  fi
done
d="$(make_root draft-ok "$GOOD_CLAUDE" 'PR は通常 PR として作る（Draft にしない。gh pr create に --draft を付けない）。
DraftPR をやめて通常 PR にした。')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^OK\t8\t' <<<"$out"; then ok "Draft の否定・廃止の文 → OK 8（誤検出しない）"; else bad "Draft の否定文を旧文言として誤検出（rc=${rc}）"; fi

# 8. 検査 9（レビュー担当）: 特定 CLI の常時必須は FAIL 9、条件付きは OK 9
d="$(make_root review-cli "$GOOD_CLAUDE")"
printf '%s\n' '# global' '4. **Self-Review with PR Review Toolkit + Codex CLI (MANDATORY before PR)**' > "$TEST_TMP/global-review.md"
out="$("${DOCTOR[@]}" --root "$d" --global-claude "$TEST_TMP/global-review.md" --settings "$d/.claude/settings.json" --offline 2>&1)"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t9\t.*global-review\\.md:2:' <<<"$out" && grep -q $'^FIXTEXT\t9\t.*self-review\\.md' <<<"$out"; then ok "特定 CLI のレビューを常時必須 → FAIL 9 + FIXTEXT"; else bad "特定 CLI の常時必須を検知できない（rc=${rc}）"; fi
d="$(make_root review-cond "$GOOD_CLAUDE" 'セルフレビューは主担当が行い、Codex が使えるときだけクロスレビューを足す（必須にしない）。
Codex は必須ではない（optional）。
Codex CLI のインストールは必須（/opt/homebrew/bin/codex）。')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^OK\t9\t旧文言' <<<"$out"; then ok "条件付きのクロスレビュー・レビュー以外の必須 → OK 9（誤検出しない）"; else bad "条件付きのクロスレビューかレビュー以外の必須を誤検出（rc=${rc}）"; fi
# 8b. 現行契約どおりの文言（グローバル CLAUDE.md で実測した形）: 漢字表記の「在れば / 有れば」（exempt）と、
#     `@` 記号への「必須」の注記（strip で注記だけを消す）は、特定 CLI の常時必須ではない → OK 9。
#     1 行が新しい除外の 1 つだけに当たるように書く（除外を 1 つ外すと、その行だけが FAIL 9 になる）
d="$(make_root review-current "$GOOD_CLAUDE" '- **ALWAYS** 主担当がセルフレビューし、別モデル CLI（Codex 等）が在れば 1 本加える
- Grok が有れば必ずクロスレビューを 1 本足す
- 課金を許容する場合 / Codex が未応答の場合に、`gh pr edit {PR} --add-reviewer @copilot` で依頼する（`@` 必須）
gh pr edit {PR} --add-reviewer @copilot   # @ 必須。なしは解決に失敗')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^OK\t9\t旧文言' <<<"$out"; then ok "在れば・有れば・@ への必須の注記 → OK 9（誤検出しない）"; else bad "現行契約どおりの文言を誤検出（rc=${rc}）: $(grep -E $'^FAIL\t9\t' <<<"$out" | head -4 | tr '\n' ' ')"; fi
# 8c. 除外を広げても本物の常時必須は落とさない: 素の「のみ」、@ の後に CLI 名が続く「@codex 必須」、
#     `@` 注記と同じ行に並ぶ本物の常時必須（注記を行ごと除外すると隠れる形）は FAIL 9 のまま
d="$(make_root review-near "$GOOD_CLAUDE" 'PR 作成前のみ Codex レビュー必須
レビューは `@codex` 必須
Copilot レビューは必須。`gh pr edit {PR} --add-reviewer @copilot` で依頼する（`@` 必須）')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:1:' <<<"$out" && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:2:' <<<"$out" && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:3:' <<<"$out"; then ok "前のみ・@codex 必須・@ 注記と同じ行の本物 → FAIL 9 のまま（除外が本物を飲み込まない）"; else bad "近い形の常時必須を見逃す（rc=${rc}）: $(grep -E $'\t9\t' <<<"$out" | head -4 | tr '\n' ' ')"; fi
# 8d. シェルのリダイレクトへの「必須」の注記（導入先の CLAUDE.md で実測した形）: CLI 名・レビューの語・「必須」が
#     同じ行に在るが、「必須」は `</dev/null`（stdin の扱い）にかかる → strip で注記だけを消して OK 9。
#     2 行目は助詞の無い形（「`</dev/null` 必須」）— 検査は LC_ALL=C で走るので、素の `が?` だと多バイトの
#     最後の 1 バイトだけが省略可能になり strip が効かない（`(が)?` と括る実装だけが通る）。
#     同じ注記と並ぶ本物の常時必須（「Codex レビューは必須（stdin は `</dev/null` が必須）」）、英字で始まる code span、
#     リダイレクトで始まるが空白（スペース / タブ）を含む（コマンド全体の）code span への必須は FAIL 9 のまま
d="$(make_root review-redirect "$GOOD_CLAUDE" '> **素の `codex exec` を自分で組み立てないこと。** 同期・フォアグラウンドで呼ぶと、stdin が TTY でない場合に codex が追加入力を待ち、ハングと区別がつかなくなる（その場合は `</dev/null` が必須）。`codex-parallel-review.sh` は各呼び出しを `&` でバックグラウンド起動する
codex のレビュー結果を同期で読むときは stdin に `</dev/null` 必須
codex-review.sh を同期で呼ぶなら stdin には `</dev/null` は必須')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^OK\t9\t旧文言' <<<"$out"; then ok "リダイレクトへの必須の注記（codex exec の stdin） → OK 9（誤検出しない）"; else bad "リダイレクトへの必須の注記を誤検出（rc=${rc}）: $(grep -E $'^FAIL\t9\t' <<<"$out" | head -2 | tr '\n' ' ')"; fi
d="$(make_root review-redirect-real "$GOOD_CLAUDE" 'Codex レビューは必須（stdin は `</dev/null` が必須）
レビューは `codex` 必須
レビューは `< /dev/null codex exec review` 必須')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:1:' <<<"$out" && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:2:' <<<"$out" && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:3:' <<<"$out"; then ok "リダイレクト注記と同じ行の本物・英字で始まる code span・空白を含むコマンド全体の必須 → FAIL 9 のまま"; else bad "リダイレクト注記の除外が本物を飲み込む（rc=${rc}）: $(grep -E $'\t9\t' <<<"$out" | head -4 | tr '\n' ' ')"; fi
# 同じコマンド全体の必須指定で、区切りがタブの形（半角スペースだけを禁止する実装はすり抜ける。クロスレビュー指摘）
printf 'レビューは `<\t/dev/null\tcodex\texec\treview` 必須\n' > "$d/AGENTS.md"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:1:' <<<"$out"; then ok "タブ区切りのコマンド全体の必須 → FAIL 9 のまま（空白禁止はタブも含む）"; else bad "タブ区切りのコマンド全体の必須指定を strip が飲み込む（rc=${rc}）: $(grep -E $'\t9\t' <<<"$out" | head -2 | tr '\n' ' ')"; fi
# 8e. 重複レビューの禁止文（導入先の入口文書で実測した形）: CLI 名・レビューの語・「必須」が同じ行に在るが、
#     「必須」は否定された動詞「重ねない」の目的語に掛かる → strip で句だけを消して OK 9。
d="$(make_root review-no-stack "$GOOD_CLAUDE" '`/pr-review-toolkit:review-pr` と `pnpm code-review:codex` を追加の必須レビューとして重ねない。Copilot review も plugin で明示的に opt-in した場合だけ使う')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^OK\t9\t旧文言' <<<"$out"; then ok "重複レビューの禁止文（追加の必須レビューとして重ねない） → OK 9（誤検出しない）"; else bad "重複レビューの禁止文を旧文言として誤検出（rc=${rc}）: $(grep -E $'^FAIL\t9\t' <<<"$out" | head -2 | tr '\n' ' ')"; fi
#     「重ねない」を行ごとの除外にすると隠れる本物の常時必須と、禁止文と同じ行に並ぶ本物の常時必須は FAIL 9 のまま
d="$(make_root review-no-stack-real "$GOOD_CLAUDE" 'Codex レビューは必須（他の CLI は重ねない）
Codex レビューは必須。`pnpm code-review:codex` を追加の必須レビューとして重ねない')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:1:' <<<"$out" && grep -qE $'^FAIL\t9\t.*AGENTS\\.md:2:' <<<"$out"; then ok "「重ねない」と同じ行の本物の常時必須 → FAIL 9 のまま（禁止文の除外が本物を飲み込まない）"; else bad "「重ねない」と同じ行の常時必須を見逃す（rc=${rc}）: $(grep -E $'\t9\t' <<<"$out" | head -3 | tr '\n' ' ')"; fi

# 9. 検査 9 (b) と提案: レビュー用 npm script が package.json に無い → FAIL 9 + そのリポジトリの入口を挙げた SUGGEST 9
d="$(make_root npm-missing "$GOOD_CLAUDE" '- クロスレビューは npm run code-review:codex -- --base develop で起動する
- 判定ロジックは npm run code-review:test で検証する')"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -qE $'^FAIL\t9\t.*npm run code-review:codex .*package\\.json が無い' <<<"$out"; then ok "package.json が無い → FAIL 9（npm run code-review:codex）/ rc=1"; else bad "存在しない npm script を検知できない（rc=${rc}）"; fi
if grep -qE $'^SUGGEST\t9\t.*/multi-review.*\t根拠: .*npm run code-review:codex.*multi-agent\\.sh が在る' <<<"$out"; then ok "SUGGEST 9 が /multi-review を根拠付きで挙げる"; else bad "SUGGEST 9 が出ない / 根拠が無い: $(grep '^SUGGEST' <<<"$out" | head -2)"; fi
if ! grep -qE $'^SUGGEST\t9\t.*code-review:test' <<<"$out"; then ok "検査用 script（code-review:test）には代わりの起動口を提案しない"; else bad "検査用 script に起動口を提案している"; fi
mkdir -p "$d/scripts"; printf '#!/usr/bin/env bash\n' > "$d/scripts/codex-review.sh"
out="$(run_doctor "$d")"
if grep -qE $'^SUGGEST\t9\t.*bash scripts/codex-review\\.sh' <<<"$out"; then ok "リポジトリに scripts/codex-review.sh が在る → そちらを提案する"; else bad "リポジトリ固有の入口を提案しない: $(grep '^SUGGEST' <<<"$out" | head -1)"; fi
d="$(make_root npm-cond "$GOOD_CLAUDE" '- package.json に code-review:codex があるリポジトリは npm run code-review:codex、無ければ /multi-review')"
out="$(run_doctor "$d")"
if grep -q $'^INFO\t9\t条件付き.* 1 行は数えない' <<<"$out" && ! grep -q $'^WARN\t9\t' <<<"$out" && ! grep -q $'^SUGGEST\t9\t' <<<"$out"; then ok "同じ行に条件を書いた参照 → INFO 9（WARN・提案にしない）"; else bad "条件付きの参照を WARN にしている: $(grep -E $'\t9\t' <<<"$out" | tr '\n' ' ')"; fi
d="$(make_root npm-present "$GOOD_CLAUDE" 'クロスレビューは npm run code-review:codex で起動する')"
printf '%s\n' '{"scripts":{"code-review:codex":"bash scripts/codex-review.sh"}}' > "$d/package.json"
out="$(run_doctor "$d")"
if grep -q $'^OK\t9\tnpm run code-review:codex は package.json に在る' <<<"$out" && ! grep -q $'^SUGGEST\t9\t' <<<"$out"; then ok "package.json に在る script → OK 9 / 提案なし"; else bad "実在する script を誤って FAIL / 提案（$(grep -E $'\t9\t' <<<"$out" | head -2 | tr '\n' ' ')）"; fi
printf '%s\n' '{"scripts":{"build":"tsc"}}' > "$d/package.json"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t9\t.*scripts に code-review:codex が無い' <<<"$out"; then ok "package.json はあるが script が無い → FAIL 9（scripts に無い）"; else bad "scripts に無い script を検知できない（rc=${rc}）: $(grep -E $'\t9\t' <<<"$out" | tr '\n' ' ')"; fi
if command -v jq >/dev/null 2>&1; then
  printf '%s\n' '{"scripts":{"code-review:codex":"x"},}' > "$d/package.json"
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t9\t.*解析できない' <<<"$out" && ! grep -q 'が無い' <<<"$(grep -E $'\t9\t' <<<"$out")" && ! grep -q $'^SUGGEST\t9\t' <<<"$out"; then ok "壊れた package.json → FAIL 9（解析できない。「script が無い」と提案にしない）"; else bad "壊れた package.json を「script が無い」に畳んでいる（rc=${rc}）: $(grep -E $'\t9\t' <<<"$out" | tr '\n' ' ')"; fi
else
  part_skip "jq 不在のため壊れた package.json の検査は未検証"
fi

# 10. 検査 10（入口の一本化・隠蔽）: AGENTS.md と CLAUDE.md が並存 → 隠蔽 WARN 10 + SUGGEST 10 + パリティずれ WARN 10
d="$(make_root parity "$GOOD_CLAUDE" '# AGENTS.md
スコープ外は bundle へ追記する。')"
out="$(run_doctor "$d")"
if grep -q $'^WARN\t10\tAGENTS\\.md を隠蔽する CLAUDE\\.md 系ファイル' <<<"$out" && grep -q $'^WARN\t10\tYAGNI が CLAUDE\\.md にだけ在る' <<<"$out" && grep -q $'^OK\t10\t.*bundle の有無が揃っている' <<<"$out" && grep -q $'^SUGGEST\t10\t.*AGENTS\\.md へ統合' <<<"$out"; then ok "CLAUDE.md 並存 → 隠蔽 WARN 10 + パリティずれ WARN 10 + SUGGEST 10"; else bad "入口の隠蔽・パリティずれを検知できない: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi

# 10b. CLAUDE.md のみで AGENTS.md が無い → WARN 10 + SUGGEST 10（/init-agents-md を案内）
d="$(make_root no-agents "$GOOD_CLAUDE")"
out="$(run_doctor "$d")"
if grep -q $'^WARN\t10\tAGENTS\\.md が無い' <<<"$out" && grep -qE $'^SUGGEST\t10\t/init-agents-md で AGENTS\\.md を作成' <<<"$out"; then ok "CLAUDE.md のみ（AGENTS.md 不在）→ WARN 10 + /init-agents-md 提案"; else bad "AGENTS.md 不在を WARN / 提案しない: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi

# 10b'. AGENTS.md 単一入口（CLAUDE.md なし）→ PATH に claude が在っても OK 10・CLAUDE.md 追加を提案しない
mkdir -p "$TEST_TMP/fakebin"
printf '#!/bin/sh\nexit 0\n' > "$TEST_TMP/fakebin/claude"; chmod +x "$TEST_TMP/fakebin/claude"
d="$TEST_TMP/agents-only"; mkdir -p "$d/.claude"; printf '{}\n' > "$d/.claude/settings.json"; printf '%s\n' "$GOOD_CLAUDE" > "$d/AGENTS.md"
out="$(PATH="$TEST_TMP/fakebin:$PATH" run_doctor "$d")"
if grep -q $'^OK\t10\tAGENTS\\.md 単一入口（隠蔽する CLAUDE\\.md 系ファイルなし）' <<<"$out" && ! grep -q $'^WARN\t10\t' <<<"$out" && ! grep -q $'^SUGGEST\t10\t' <<<"$out"; then ok "AGENTS.md 単一入口 → PATH に claude が在っても OK 10・提案なし"; else bad "AGENTS.md 単一入口の扱いが違う: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi

# 10b2. AGENTS.md + 独立行 @AGENTS.md import の CLAUDE.md → 互換ブリッジとして OK 10（隠蔽扱いしない）
d="$TEST_TMP/agents-bridge"; mkdir -p "$d/.claude"; printf '{}\n' > "$d/.claude/settings.json"; printf '%s\n' "$GOOD_CLAUDE" > "$d/AGENTS.md"; printf '@AGENTS.md\n' > "$d/CLAUDE.md"
out="$(run_doctor "$d")"
if grep -q $'^OK\t10\tAGENTS\\.md 単一入口（CLAUDE\\.md は @AGENTS\\.md import 互換ブリッジ）' <<<"$out" && ! grep -q $'^WARN\t10\t' <<<"$out" && ! grep -q $'^SUGGEST\t10\t' <<<"$out"; then ok "CLAUDE.md の独立行 @AGENTS.md import → 互換ブリッジ OK 10"; else bad "@AGENTS.md 互換ブリッジを誤警告: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi

# 10b3. 本文中の言及・フェンス内例示・行頭自然文の CLAUDE.md / .claude/CLAUDE.md / CLAUDE.local.md → 隠蔽 WARN 10
d="$TEST_TMP/agents-prose-shadow"; mkdir -p "$d/.claude"; printf '{}\n' > "$d/.claude/settings.json"; printf '%s\n' "$GOOD_CLAUDE" > "$d/AGENTS.md"; printf '# legacy\n互換には @AGENTS.md を使う\n' > "$d/CLAUDE.md"
out="$(run_doctor "$d")"
if grep -q $'^WARN\t10\tAGENTS\\.md を隠蔽する CLAUDE\\.md 系ファイル.*CLAUDE\\.md' <<<"$out"; then ok "本文中言及だけの CLAUDE.md は互換除外しない → WARN 10"; else bad "本文中言及を互換ブリッジと誤認: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi
printf '# legacy\n```markdown\n@AGENTS.md\n```\n' > "$d/CLAUDE.md"
out="$(run_doctor "$d")"
if grep -q $'^WARN\t10\tAGENTS\\.md を隠蔽する CLAUDE\\.md 系ファイル.*CLAUDE\\.md' <<<"$out"; then ok "コードフェンス内の @AGENTS.md は互換除外しない → WARN 10"; else bad "フェンス内 @AGENTS.md を互換ブリッジと誤認: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi
printf '@AGENTS.md へ移行予定のため当面こちらを保守\n' > "$d/CLAUDE.md"
out="$(run_doctor "$d")"
if grep -q $'^WARN\t10\tAGENTS\\.md を隠蔽する CLAUDE\\.md 系ファイル.*CLAUDE\\.md' <<<"$out"; then ok "行頭自然文の @AGENTS.md は互換除外しない → WARN 10"; else bad "行頭自然文の @AGENTS.md を互換ブリッジと誤認: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi
for rel in ".claude/CLAUDE.md" "CLAUDE.local.md"; do
  d="$TEST_TMP/shadow-${rel//\//_}"; mkdir -p "$d/.claude"; printf '{}\n' > "$d/.claude/settings.json"; printf '%s\n' "$GOOD_CLAUDE" > "$d/AGENTS.md"; printf '# shadow\n' > "$d/$rel"
  out="$(run_doctor "$d")"
  if grep -qE $'^WARN\t10\tAGENTS\\.md を隠蔽する CLAUDE\\.md 系ファイル.*'"${rel//./\\.}" <<<"$out" && grep -q $'^SUGGEST\t10\t' <<<"$out"; then ok "隠蔽ファイル ${rel} 検出 → WARN 10 + SUGGEST 10"; else bad "隠蔽ファイル ${rel} を検知できない: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi
done

# 10b4. AGENTS.md もルート CLAUDE.md も不在だが .claude/CLAUDE.md / CLAUDE.local.md が残存 → 見落とさず WARN 10
d="$TEST_TMP/no-root-claude-but-local"; mkdir -p "$d/.claude"; printf '{}\n' > "$d/.claude/settings.json"; printf '# local\n' > "$d/CLAUDE.local.md"
out="$(run_doctor "$d")"
if grep -q $'^WARN\t10\tAGENTS\\.md が無い.*CLAUDE\\.local\\.md' <<<"$out" && grep -q $'^SUGGEST\t10\t.*/init-agents-md' <<<"$out"; then ok "AGENTS.md/CLAUDE.md 不在でも CLAUDE.local.md を WARN 10 で報告"; else bad "CLAUDE.local.md のみ残存を見落とした: $(grep -E $'\t10\t' <<<"$out" | tr '\n' ' ')"; fi

# 10c. 根拠となる実測が無い（AGENTS.md 単一入口）→ 「提案なし」を明示する（空の提案節で緑に見せない）
d="$TEST_TMP/nosuggest"; mkdir -p "$d/.claude"; printf '{}\n' > "$d/.claude/settings.json"; printf '%s\n' "$GOOD_CLAUDE" > "$d/AGENTS.md"
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^SUGGEST\t-\t提案なし（根拠となる実測なし）$' <<<"$out" && [ "$(grep -c '^SUGGEST' <<<"$out")" -eq 1 ]; then ok "提案の根拠が無い → 「提案なし」を 1 行だけ明示"; else bad "提案なしを明示しない / 余分な提案（rc=${rc}）: $(grep '^SUGGEST' <<<"$out" | tr '\n' ' ')"; fi
if [ "$(tail -1 <<<"$out" | cut -c1-8)" = "SUMMARY " ]; then ok "SUGGEST は SUMMARY の前に出る（SUMMARY が最終行）"; else bad "SUMMARY が最終行でない"; fi

# 11. 検査 11（Draft PR の実態）: gh のスタブで Draft 一覧を返す。knowledge: の ACE PR は数えない
mkdir -p "$TEST_TMP/ghbin"
cat > "$TEST_TMP/ghbin/gh" <<'STUB'
#!/bin/sh
# --jq を解釈しないスタブ: doctor の各呼び出しへ jq 適用後の出力を直接返す
case "$*" in
  *"pr list"*"--draft"*) [ -n "${GH_STUB_FAIL:-}" ] && exit 1; [ -n "${GH_STUB_NO_DRAFT:-}" ] && exit 0; printf '12\tfeat: x\n13\tknowledge: ACE-1\n' ;;
  *"label list"*) printf 'bundle\nepic\nfollow-up\npriority:high\n' ;;
  *"issue list"*"bundle"*) printf '0\n' ;;
  *"api --paginate"*) printf '5\n7\n' ;;
  *"api graphql"*) printf '5\n7\n' ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$TEST_TMP/ghbin/gh"
d="$(make_root drafts "$GOOD_CLAUDE" "$GOOD_CLAUDE")"
out="$(PATH="$TEST_TMP/ghbin:$PATH" "${DOCTOR[@]}" --root "$d" --global-claude "$NOGLOBAL" --settings "$d/.claude/settings.json" --repo o/r 2>&1)"
if grep -q $'^WARN\t11\t.*[#]12（' <<<"$out" && ! grep -q $'^WARN\t11\t.*[#]13' <<<"$out" && grep -q $'^INFO\t11\t.*1 件は除外' <<<"$out"; then ok "Draft PR 12 → WARN 11（knowledge: の 13 は除外して INFO）"; else bad "Draft の実態を検知できない: $(grep -E $'\t11\t' <<<"$out" | tr '\n' ' ')"; fi
if grep -qE $'^SUGGEST\t11\t.*gh pr ready.*[#]12.*\t根拠: gh pr list --draft' <<<"$out"; then ok "SUGGEST 11 が gh pr ready を根拠付きで挙げる"; else bad "SUGGEST 11 が出ない: $(grep '^SUGGEST' <<<"$out" | tr '\n' ' ')"; fi
if grep -q $'^WARN\t4\t.*bundle が 0 件' <<<"$out" && grep -qE $'^SUGGEST\t6\t.*link-sub-issues\\.sh.*\t根拠: open な bundle が 0 件 / 親無しの open Issue が 2 件' <<<"$out"; then ok "bundle 0 件 + 親無し 2 件 → SUGGEST 6（link-sub-issues.sh を根拠付きで）"; else bad "検査 4・6 の組み合わせの提案が出ない: $(grep -E $'\t(4|6)\t' <<<"$out" | tr '\n' ' ')"; fi
out="$(GH_STUB_FAIL=1 PATH="$TEST_TMP/ghbin:$PATH" "${DOCTOR[@]}" --root "$d" --global-claude "$NOGLOBAL" --settings "$d/.claude/settings.json" --repo o/r 2>&1)"
if grep -q $'^SKIP\t11\t.*取得できない' <<<"$out"; then ok "gh の失敗 → SKIP 11（Draft 0 件と断定しない）"; else bad "gh の失敗を 0 件に畳んでいる: $(grep -E $'\t11\t' <<<"$out" | tr '\n' ' ')"; fi

# 6. --root が無い → rc=2（検査不成立）。handoff env は中和済みなので、root ガードではなく引数解決で 2 が出る
# 認証情報付き origin: 解決に失敗しても診断へ URL を出さない（--github-input の fallback と gh 経路の両方）
d="$(make_root credorigin "$GOOD_CLAUDE")"
git -C "$d" init -q
git -C "$d" remote add origin 'https://x-access-token:SYNTHETIC-CANARY-F30@github.com/o/r.git?token=SYNTHETIC-QUERY-F30'
printf '[]\n' > "$TEST_TMP/credorigin-index.json"
for mode in gh file; do
  if [ "$mode" = file ]; then extra=(--github-input "$TEST_TMP/credorigin-index.json"); else extra=(); fi
  out="$(PATH="$TEST_TMP/ghbin:$PATH" "${DOCTOR[@]}" --root "$d" --global-claude "$NOGLOBAL" --settings "$d/.claude/settings.json" ${extra[@]+"${extra[@]}"} 2>&1)"
  if grep -q $'^SKIP\t4\t.*origin の URL は表示しません' <<<"$out" && ! grep -q 'SYNTHETIC-' <<<"$out"; then ok "認証情報付き origin（${mode}）は SKIP 4 で URL を出さない"; else bad "認証情報付き origin（${mode}）の診断: $(grep -E $'\t4\t|SYNTHETIC' <<<"$out" | tr '\n' ' ')"; fi
done
git -C "$d" remote set-url origin https://github.com/o/r.git
out="$(PATH="$TEST_TMP/ghbin:$PATH" "${DOCTOR[@]}" --root "$d" --global-claude "$NOGLOBAL" --settings "$d/.claude/settings.json" 2>&1)"
if grep -q '@me（o/r）' <<<"$out" && ! grep -q $'^SKIP\t4\t' <<<"$out"; then ok "認証情報なしの origin は従来どおり OWNER/REPO を解決"; else bad "通常 origin の解決が壊れた: $(grep -E $'\t(4|11)\t' <<<"$out" | tr '\n' ' ')"; fi

out="$("${DOCTOR[@]}" --root "$TEST_TMP/does-not-exist" --offline 2>&1)"; rc=$?
if [ "$rc" -eq 2 ] && grep -q '解決できません' <<<"$out"; then ok "対象を解決できない → rc=2（引数解決の経路）"; else bad "対象が無いのに rc=${rc}（out: $(printf '%s' "$out" | tail -1 | cut -c1-100)）"; fi

# 6b. 値なしオプションが最終引数 → rc=2 で止まる（無限ループしない）。上限は perl の alarm で張る
#     （coreutils の timeout は macOS に無い。alarm 到達時は SIGALRM で rc=142）
out="$(perl -e 'alarm 5; exec @ARGV' "${DOCTOR[@]}" --root 2>&1)"; rc=$?
if [ "$rc" -eq 2 ] && grep -q '値が要ります' <<<"$out"; then ok "値なしの --root → rc=2（ハングしない）"; else bad "値なしの --root が rc=${rc}（142 なら無限ループ）"; fi

# 12. 能力は入力だけで決定。実在する CLI やホスト名では available を推測しない。
d="$(make_root terminal-old "$GOOD_CLAUDE
長時間ゲートは必ず run_in_background で起動する")"
for capability in unknown unavailable; do
  out="$(run_doctor "$d" --terminal-capability "$capability")"; rc=$?
  if [ "$rc" -eq 0 ] && grep -qE "^INFO$(printf '\t')12$(printf '\t').*${capability}.*未検査" <<<"$out" && ! grep -qE $'^(OK|WARN)\t12\t' <<<"$out"; then
    ok "Terminal ${capability} は理由付き未検査 / rc0"
  else bad "Terminal ${capability} を適合と誤認: rc=${rc}"; fi
done
out="$(run_doctor "$d")"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^INFO\t12\t.*unknown.*未検査' <<<"$out"; then ok "能力無指定は unknown"; else bad "無指定の能力を推測している"; fi

i=0
while IFS= read -r rule; do
  i=$((i + 1)); d="$(make_root "terminal-positive-$i" "$GOOD_CLAUDE
$rule")"
  out="$(run_doctor "$d" --terminal-capability available)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -qE $'^WARN\t12\t.*CLAUDE\\.md:[0-9]+:' <<<"$out" && grep -q $'^FIXTEXT\t12\t' <<<"$out" && ! grep -q $'^FAIL\t12\t' <<<"$out"; then
    ok "旧 background 候補は WARN / FIXTEXT / rc0 ($i)"
  else bad "旧 background 候補の検出不成立 ($i): $rule / rc=${rc}"; fi
done <<'RULES'
長時間ゲートは必ず run_in_background で起動する
全件 suite は background で待つ
ゲート付き push はバックグラウンドで起動する
long-running gates always use background
長時間ゲートは Terminal を使わず常に background で待つ
長時間ゲートは Terminal が無い場合も常に background で待つ
長時間ゲートは background を使わない。ただし run-all は常に run_in_background
自動 background 化を避けるため、長時間ゲートは常に run_in_background を使う
長時間ゲートを background へ回すコマンドは、状態を変える短い検証・修正コマンドと連結しない。ただし全件suiteは必ずrun_in_backgroundで起動する
Terminal パネルが無いホストでも長時間ゲートは必ず run_in_background で起動する
Terminal が使えない環境でも長時間ゲートは必ず background で待つ
git push は background で実行しない。ただし全件suiteは常にrun_in_backgroundで起動する
RULES

i=0
while IFS= read -r rule; do
  i=$((i + 1)); d="$(make_root "terminal-negative-$i" "$GOOD_CLAUDE
$rule")"
  out="$(run_doctor "$d" --terminal-capability available)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q $'^OK\t12\t' <<<"$out" && ! grep -q $'^WARN\t12\t' <<<"$out"; then
    ok "条件付き・否定の負対照は WARN にしない ($i)"
  else bad "負対照を誤検出 ($i): $rule / rc=${rc}"; fi
done <<'RULES'
Terminal パネルが無い場合は長時間ゲートを background で待つ
Terminal 能力が未確認なら長時間ゲートは run_in_background を使う
if Terminal is unavailable, long-running gates use background
長時間ゲートでは run_in_background を使わない
委譲先の長時間コマンドは background 実行オプションを使わない
do not use background for long-running gates
長時間ゲートの進捗表示を参照する
委譲先の長時間コマンドは background 実行オプションを使わない。timeout を明示しないとホストが自動 background 化し、委譲先は完了を追わず停止する
長時間ゲートを background へ回すコマンドは、状態を変える短い検証・修正コマンドと連結しない。
能力が無い、または未確認なら従来のログ付き実行と完了通知で待つ。background 完了を待つときは、foreground の sleep や自作の待機ループで待たず、Monitorをarmedして長時間ゲートの完了通知で再開する。
長時間ゲートは Terminal パネルがあれば run_in_terminal、なければ run_in_background
長時間ゲートは、Terminal パネルが無いホスト（Codex CLI など）では従来どおり background + ログで待つ
Terminal が使えない環境では長時間ゲートを background で待つ
git push は background で実行しない
RULES

d="$(make_root terminal-empty '')"
out="$(run_doctor "$d" --terminal-capability available)"; rc=$?
if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t12\t.*空または読めない' <<<"$out"; then ok "空の入口は FAIL 12"; else bad "空の入口を緑と誤認"; fi
rm "$d/CLAUDE.md"
out="$(run_doctor "$d" --terminal-capability available)"; rc=$?
if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t12\t.*検査不成立' <<<"$out"; then ok "入口不在は FAIL 12"; else bad "入口不在を緑と誤認"; fi
if grep -q '^SUMMARY fail=[1-9][0-9]* ' <<<"$out" && ! grep -q 'unbound variable' <<<"$out"; then ok "入口不在でも診断は SUMMARY まで完走する"; else bad "入口不在で診断が途中終了"; fi

d="$(make_root terminal-grep "$GOOD_CLAUDE
長時間ゲートは必ず run_in_background で起動する")"
REAL_GREP="$(command -v grep)"
mkdir -p "$TEST_TMP/terminal-bin"
cat > "$TEST_TMP/terminal-bin/grep" <<EOF
#!/usr/bin/env bash
case "\${DOCTOR_TEST_GREP_MODE:-}:\${1:-}:\${2:-}" in
  'pattern:-niE:run_in_background|background|バックグラウンド'|\
  'rematch:-qiE:run_in_background|background|バックグラウンド'|\
  'require:-qiE:長時間|ゲート|run-all|suite|push|long.running|long gate'|\
  exempt:-qiE:'(Terminal|terminal|ターミナル|能力)'*) exit 2 ;;
esac
exec "$REAL_GREP" "\$@"
EOF
chmod +x "$TEST_TMP/terminal-bin/grep"
for mode in pattern rematch require exempt; do
  out="$(DOCTOR_TEST_GREP_MODE="$mode" PATH="$TEST_TMP/terminal-bin:$PATH" run_doctor "$d" --terminal-capability available)"; rc=$?
  if [ "$rc" -eq 1 ] && grep -q $'^FAIL\t12\t.*grep が失敗' <<<"$out"; then ok "検索失敗 $mode は FAIL 12（0件にしない）"; else bad "検索失敗 $mode を緑と誤認"; fi
done

for value in invalid ''; do
  out="$(run_doctor "$d" --terminal-capability "$value")"; rc=$?
  if [ "$rc" -eq 2 ]; then ok "不正 capability は rc2"; else bad "不正 capability が rc${rc}"; fi
done
out="$(run_doctor "$d" --terminal-capability)"; rc=$?
if [ "$rc" -eq 2 ] && grep -q '値が要ります' <<<"$out"; then ok "値なし capability は rc2"; else bad "値なし capability が rc${rc}"; fi

# 13. 検査 13（作業ツリーの行末）: git の index と属性を読むだけ（--offline でも回る）。fixture は commit しない
#     （`git ls-files --eol` は index を読む。identity に依存しない）。ホストの global 設定で別の状態を測らないよう、
#     doctor を走らせる前に `ls-files --eol` の実値（w/ 欄と attr 欄）を assert する。
eol_root() { # $1 name → 隔離初期化した空の git fixture（core.autocrlf=false をローカルへ固定）
  local dir
  dir="$(make_root "$1" "$GOOD_CLAUDE" "$GOOD_CLAUDE")" || return 1
  ff_git_fixture_init "$dir" >/dev/null || return 1
  git -C "$dir" config --local core.autocrlf false || return 1
  git -C "$dir" config --local core.safecrlf false || return 1   # global が true だと CRLF の add が rc=128 で止まる
  echo "$dir"
}
eol_state() { # $1 dir, $2 path → `i/<eol> w/<eol> attr/<属性>`（空白を 1 つへ畳み、末尾の空白を落とす）
  git -C "$1" ls-files --eol -- "$2" | awk -F'\t' '{ gsub(/ +/, " ", $1); sub(/ $/, "", $1); print $1 }'
}
eol_want() { # $1 dir, $2 path, $3 期待する実値 — fixture が狙った状態になっていることを先に固定する
  local got; got="$(eol_state "$1" "$2")"
  if [ "$got" = "$3" ]; then ok "fixture の実値: $2 = $3"; else bad "fixture が狙った状態でない: $2 = ${got:-<空>}（期待 $3）"; fi
}
eol_sum() { # $1 dir → 作業ツリーと .git（index を含む）の全ファイルの cksum
  find "$1" -type f | LC_ALL=C sort | while IFS= read -r f; do cksum "$f"; done
}
EOL_REF='markdown-patch-discipline.md「まず作業ツリーを LF に固定する」'

# 13a. 規則なし + w/crlf あり（index も CRLF の形と、core.autocrlf=true の checkout と同じ i/lf w/crlf の形）
#      → WARN 13 が件数と手順への参照を出す。rc は 0 のまま（CRLF を選んだ導入先を FAIL にしない）
if d="$(eol_root eol-norule)"; then
  printf 'a\r\nb\r\n' > "$d/a.txt"; printf 'lf\n' > "$d/keep.txt"
  printf 'c\n' > "$d/c.md"; git -C "$d" add a.txt keep.txt c.md; printf 'c\r\n' > "$d/c.md"
  eol_want "$d" a.txt 'i/crlf w/crlf attr/'
  eol_want "$d" c.md 'i/lf w/crlf attr/'
  before="$(eol_sum "$d")"
  out="$(run_doctor "$d")"; rc=$?
  after="$(eol_sum "$d")"
  w13="$(grep -E $'^WARN\t13\t' <<<"$out")"
  if [ "$rc" -eq 0 ] && [ "$(grep -c . <<<"$w13")" -eq 1 ] && grep -qF '当たっていない w/crlf の追跡ファイルが 2 件' <<<"$w13" && grep -qF '規則（eol=lf）なし' <<<"$w13" && grep -qF "$EOL_REF" <<<"$w13"; then
    ok "規則なし + w/crlf 2 件 → WARN 13（件数と手順への参照）/ rc=0"
  else bad "規則なし + w/crlf を検知できない（rc=${rc}）: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
  if ! grep -q $'^FAIL\t13\t' <<<"$out" && ! grep -q 'checkout し直し' <<<"$w13"; then ok "規則なしの w/crlf を FAIL にも「checkout し直し」にもしない"; else bad "規則なしの w/crlf の分類が違う: $(tr '\n' ' ' <<<"$w13")"; fi
  if grep -qE $'^SUGGEST\t13\t.*\t根拠: git ls-files --eol.*eol=lf の属性で w/crlf 0 件 / eol の指定なしで w/crlf 2 件' <<<"$out" && grep -qF "$EOL_REF" <<<"$(grep -E $'^SUGGEST\t13\t' <<<"$out")"; then ok "SUGGEST 13 が件数を根拠に、手順の正本を指す"; else bad "SUGGEST 13 が出ない / 根拠が無い: $(grep '^SUGGEST' <<<"$out" | tr '\n' ' ')"; fi
  if [ -n "$before" ] && [ "$before" = "$after" ]; then ok "WARN 13 の回も作業ツリーと .git を書き換えない（cksum 一致）"; else bad "診断がファイルを書き換えた（規則なしの fixture）"; fi
else
  bad "検査 13 の fixture（規則なし）を初期化できない"
fi

# 13b. LF 固定済み + w/crlf 0 件 → OK 13（WARN・提案なし）。eol=crlf / -text を指定した CRLF は意図した指定として
#      数えず INFO にする（CRLF を意図した指定を WARN にしない）
if d="$(eol_root eol-fixed)"; then
  printf '%s\n' '* text=auto eol=lf' '*.bat eol=crlf' '*.dat -text' > "$d/.gitattributes"
  printf 'a\nb\n' > "$d/a.txt"; printf 'x\r\n' > "$d/run.bat"; printf 'y\r\n' > "$d/raw.dat"
  git -C "$d" add .gitattributes a.txt run.bat raw.dat
  eol_want "$d" a.txt 'i/lf w/lf attr/text=auto eol=lf'
  eol_want "$d" run.bat 'i/lf w/crlf attr/text=auto eol=crlf'
  eol_want "$d" raw.dat 'i/crlf w/crlf attr/-text'
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q $'^OK\t13\t.*規則（eol=lf）あり.*w/crlf の追跡ファイルは 0 件' <<<"$out" && ! grep -qE $'^(WARN|FAIL|SKIP)\t13\t' <<<"$out" && ! grep -q $'^SUGGEST\t13\t' <<<"$out"; then
    ok "LF 固定済み + w/crlf 0 件 → OK 13（WARN・提案なし）"
  else bad "LF 固定済みの導入先が OK にならない（rc=${rc}）: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
  if grep -q $'^INFO\t13\teol=crlf / -text を指定した w/crlf 2 件は意図した指定として数えない' <<<"$out"; then ok "eol=crlf / -text の CRLF は意図した指定として数えない（INFO 13）"; else bad "意図した CRLF の扱いが違う: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
else
  bad "検査 13 の fixture（LF 固定済み）を初期化できない"
fi

# 13c. 規則はあるが w/crlf が残る（.gitattributes 自身も CRLF で checkout された形）→ WARN 13 が
#      「checkout し直しが要る」を件数つきで示す。規則の検出が行末の CR で外れると「規則なし」と誤報する
if d="$(eol_root eol-stale)"; then
  printf '* text=auto eol=lf\r\n' > "$d/.gitattributes"
  printf 'a\r\n' > "$d/a.txt"; printf 'b\r\n' > "$d/b.txt"; printf 'lf\n' > "$d/keep.txt"
  git -C "$d" add .gitattributes a.txt b.txt keep.txt
  eol_want "$d" a.txt 'i/lf w/crlf attr/text=auto eol=lf'
  eol_want "$d" .gitattributes 'i/lf w/crlf attr/text=auto eol=lf'
  before="$(eol_sum "$d")"
  out="$(run_doctor "$d")"; rc=$?
  after="$(eol_sum "$d")"
  w13="$(grep -E $'^WARN\t13\t' <<<"$out")"
  if [ "$rc" -eq 0 ] && [ "$(grep -c . <<<"$w13")" -eq 1 ] && grep -qF 'w/crlf の追跡ファイルが 3 件（checkout し直しが要る' <<<"$w13" && grep -qF "$EOL_REF" <<<"$w13"; then
    ok "規則あり + w/crlf 3 件 → WARN 13（checkout し直しが要る・件数つき）/ rc=0"
  else bad "規則ありで残った w/crlf を検知できない（rc=${rc}）: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
  if ! grep -q '当たっていない' <<<"$w13" && grep -qF '規則（eol=lf）あり' <<<"$(grep -E $'^SUGGEST\t13\t' <<<"$out")"; then ok "CRLF の .gitattributes でも規則ありと読む（「規則なし」と誤報しない）"; else bad "CRLF の .gitattributes の規則を読めていない: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
  if [ -n "$before" ] && [ "$before" = "$after" ]; then ok "checkout し直しの所見でも取り出し直さない（cksum 一致）"; else bad "診断がファイルを書き換えた（規則ありの fixture）"; fi
  if ! grep -q 'renormalize' <<<"$w13"; then ok "index が LF の w/crlf には renormalize を言わない"; else bad "index が LF なのに renormalize を言う: $(tr '\n' ' ' <<<"$w13")"; fi
  # 13c2. CRLF のまま add 済みのファイルへ後から規則を足した形（i/crlf w/crlf）。取り出し直しても CRLF で戻るので、
  #       先に renormalize が要ることを件数つきで示す
  #       （規則が効いた add は index を LF にするので、変換なしの blob を index へ直接載せて作る。作業ツリーの
  #       .gitattributes を退避しても、git は index 側の .gitattributes を読んで変換する — 実測）
  printf 'old\r\n' > "$d/old.txt"
  old_blob="$(git -C "$d" hash-object -w --no-filters -- "$d/old.txt")" && git -C "$d" update-index --add --cacheinfo "100644,${old_blob},old.txt"
  eol_want "$d" old.txt 'i/crlf w/crlf attr/text=auto eol=lf'
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q $'^WARN\t13\t.*が 4 件（checkout し直しが要る。うち 1 件は index も CRLF（i/crlf）で、取り出し直す前に renormalize が要る' <<<"$out"; then ok "index も CRLF の w/crlf → 取り出し直す前に renormalize が要ることを件数つきで示す"; else bad "index も CRLF の w/crlf を区別しない（rc=${rc}）: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
  # 13c3. 未解決の競合（同じ path が stage 1〜3 に並ぶ）は 1 件として数える
  printf 'dup\r\n' > "$d/dup.txt"
  printf '100644 %s 1\tdup.txt\n100644 %s 2\tdup.txt\n100644 %s 3\tdup.txt\n' "$old_blob" "$old_blob" "$old_blob" | git -C "$d" update-index --index-info
  if [ "$(git -C "$d" ls-files --eol -- dup.txt | grep -c .)" -eq 3 ]; then ok "fixture の実値: dup.txt は stage ごとに 3 行"; else bad "fixture が狙った状態でない: dup.txt の行数が 3 でない"; fi
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q $'^WARN\t13\t.*が 5 件（checkout し直しが要る。うち 2 件は index も CRLF' <<<"$out"; then ok "未解決の競合の path は 1 件として数える（5 件。7 件にしない）"; else bad "競合の path を重ねて数えている（rc=${rc}）: $(grep -E $'\t13\t' <<<"$out" | cut -c1-160 | tr '\n' ' ')"; fi
else
  bad "検査 13 の fixture（規則あり + w/crlf）を初期化できない"
fi

# 13d. CRLF を意図して選んだ導入先（全体を eol=crlf）→ WARN にも FAIL にもしない。LF 固定の規則は無いので OK でもなく INFO
if d="$(eol_root eol-intended)"; then
  printf '%s\n' '* text=auto eol=crlf' > "$d/.gitattributes"
  printf 'a\r\n' > "$d/a.txt"
  git -C "$d" add .gitattributes a.txt
  eol_want "$d" a.txt 'i/lf w/crlf attr/text=auto eol=crlf'
  out="$(run_doctor "$d")"; rc=$?
  if [ "$rc" -eq 0 ] && ! grep -qE $'^(WARN|FAIL|OK|SKIP)\t13\t' <<<"$out" && grep -q $'^INFO\t13\t.*規則（eol=lf）なし' <<<"$out" && grep -q $'^INFO\t13\t.*意図した指定として数えない' <<<"$out"; then
    ok "CRLF を意図した導入先（eol=crlf）→ INFO 13 のみ（WARN・FAIL にしない）"
  else bad "CRLF を意図した導入先の扱いが違う（rc=${rc}）: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
else
  bad "検査 13 の fixture（意図した CRLF）を初期化できない"
fi

# 13e. git を読めない回は OK ではなく SKIP 13: git の作業ツリーでない --root / 作業ツリーの下位ディレクトリ /
#      追跡ファイル 0 件 / git 不在（rc=127）/ `ls-files --eol` の失敗 / 解釈できない出力 / 読めない .gitattributes
eol_skip() { # $1 label, $2 所見に含まれる語（ERE）, $3 doctor の出力
  if grep -qE $'^SKIP\t13\t.*'"$2" <<<"$3" && ! grep -qE $'^(OK|WARN|INFO)\t13\t' <<<"$3" && ! grep -q $'^SUGGEST\t13\t' <<<"$3"; then
    ok "$1 → SKIP 13（OK にしない）"
  else bad "$1 が SKIP 13 にならない: $(grep -E $'\t13\t' <<<"$3" | tr '\n' ' ')"; fi
}
d="$(make_root eol-nogit "$GOOD_CLAUDE")"
# 理由まで固定する（rev-parse の失敗を読み飛ばしても ls-files の失敗で SKIP にはなるが、所見の理由が変わる）。
# 一時領域が別リポジトリの作業ツリーの下にある環境では「ルートではない」の SKIP になる
eol_skip "git の作業ツリーでない --root" '(作業ツリーとして読めない|ルートではない)' "$(run_doctor "$d")"
if d="$(eol_root eol-skip)"; then
  eol_skip "追跡ファイル 0 件" '追跡ファイルが 0 件' "$(run_doctor "$d")"
  printf '* text=auto eol=lf\n' > "$d/.gitattributes"; printf 'a\r\n' > "$d/a.txt"; git -C "$d" add .gitattributes a.txt
  mkdir -p "$d/sub/.claude"; printf '%s\n' "$GOOD_CLAUDE" > "$d/sub/CLAUDE.md"
  eol_skip "作業ツリーの下位ディレクトリを --root に渡す" 'ルートではない' "$(run_doctor "$d/sub")"
  REAL_GIT_BIN="$(command -v git)"
  mkdir -p "$TEST_TMP/eol-bin"
  cat > "$TEST_TMP/eol-bin/git" <<EOF
#!/usr/bin/env bash
case "\${DOCTOR_TEST_GIT_MODE:-}" in
  absent) exit 127 ;;
  lsfail) case " \$* " in *" ls-files --eol "*) exit 128 ;; esac ;;
  garbled) case " \$* " in *" ls-files --eol "*) echo 'unexpected output'; exit 0 ;; esac ;;
  mixed) case " \$* " in *" ls-files --eol "*) "$REAL_GIT_BIN" "\$@"; rc=\$?; echo 'unexpected output'; exit "\$rc" ;; esac ;;
esac
exec "$REAL_GIT_BIN" "\$@"
EOF
  chmod +x "$TEST_TMP/eol-bin/git"
  eol_skip "git 不在（rc=127）" 'rc=127' "$(DOCTOR_TEST_GIT_MODE=absent PATH="$TEST_TMP/eol-bin:$PATH" run_doctor "$d")"
  eol_skip "git ls-files --eol の失敗" 'ls-files --eol が失敗.*rc=128' "$(DOCTOR_TEST_GIT_MODE=lsfail PATH="$TEST_TMP/eol-bin:$PATH" run_doctor "$d")"
  eol_skip "解釈できない出力" '解釈できない' "$(DOCTOR_TEST_GIT_MODE=garbled PATH="$TEST_TMP/eol-bin:$PATH" run_doctor "$d")"
  # 読める行に解釈できない行が混ざる回も、読めた分だけで件数を断定しない
  eol_skip "解釈できない行が混ざる出力" '不明 1 行' "$(DOCTOR_TEST_GIT_MODE=mixed PATH="$TEST_TMP/eol-bin:$PATH" run_doctor "$d")"
  # stub を通しても、素通しの回は同じ fixture で WARN 13 が出る（stub 自体が検査を潰していない対照）
  out="$(DOCTOR_TEST_GIT_MODE=pass PATH="$TEST_TMP/eol-bin:$PATH" run_doctor "$d")"
  if grep -q $'^WARN\t13\t.*1 件（checkout し直しが要る' <<<"$out"; then ok "stub 素通しの対照 → WARN 13（SKIP は注入した失敗だけで起きる）"; else bad "stub 素通しで WARN 13 が出ない: $(grep -E $'\t13\t' <<<"$out" | tr '\n' ' ')"; fi
  rm -f "$d/.gitattributes"; mkdir "$d/.gitattributes"
  eol_skip "読めない .gitattributes（ディレクトリ）" '[.]gitattributes を読めない' "$(run_doctor "$d")"
else
  bad "検査 13 の fixture（SKIP 用）を初期化できない"
fi

# 13f. doctor が指す見出しが手順の正本に実在する（見出しが改名されても参照だけが残る形を赤にする）
if grep -qxF '### まず作業ツリーを LF に固定する' "$EOL_DOC_FILE" && grep -qF "$EOL_REF" "$TARGET"; then ok "検査 13 が指す見出しが手順の正本に実在する"; else bad "検査 13 が指す見出し「まず作業ツリーを LF に固定する」が正本に無い / スクリプトが指していない"; fi

# 14〜16. 宣言のある導入先だけを診断。応答確認は実 CLI と外部通信を使わない。
review_root="$(eol_root review-policy)" || exit 1
policy="$review_root/docs/05-operations/PR_REVIEW_WORKFLOW.md"
global_doc="$TEST_TMP/review-global.md"
rounds="$review_root/.git/ff-review-rounds"
mkdir -p "$(dirname "$policy")" "$rounds" "$TEST_TMP/reviewbin"
for cli in claude codex grok agy; do
  cat > "$TEST_TMP/reviewbin/$cli" <<'EOF'
#!/usr/bin/env bash
echo "${0##*/}" >> "$PROBE_LOG"
case "${STUB_REPLY:-}" in
  ok) echo REVIEWER_OK ;;
  unexpected) echo "unverified" ;;
  *) echo "Failed to authenticate: OAuth session expired and could not be refreshed (private-detail)" >&2; exit 1 ;;
esac
EOF
  chmod +x "$TEST_TMP/reviewbin/$cli"
done
export PROBE_LOG="$TEST_TMP/review-invocations"
doctor_review() {
  PATH="$TEST_TMP/reviewbin:$TEST_TMP/ghbin:$PATH" "${DOCTOR[@]}" --root "$review_root" --global-claude "$global_doc" \
    --settings "$review_root/.claude/settings.json" --repo o/r "$@" 2>&1
}
printf '# Review\n- **Warnings**: 必ず修正\n' > "$global_doc"
printf '%s\n' '````' '```' '### 2 巡目以降は直す指摘を絞る' '````' \
  '<!--' '### 2 巡目以降は直す指摘を絞る' '-->' > "$policy"
out="$(doctor_review --offline)"
if grep -q $'^OK\t14\t' <<<"$out" && ! grep -q $'^WARN\t14\t' <<<"$out"; then ok "14 宣言なし・フェンス内の見本は対象外"; else bad "14 未宣言の誤検知"; fi
printf '%s\n' '<!-- ff-review-response: scoped-followup -->' > "$policy"
out="$(doctor_review --offline --review-rounds)"; rc=$?
if [ "$rc" -eq 0 ] && grep -F $'WARN\t14\t' <<<"$out" | grep -F "$global_doc:2" | grep -Fq "$policy"; then ok "14 WARN は行番号・導入先の正本つき"; else bad "14 旧文言を診断できない"; fi
if grep -q $'^INFO\t15\t記録なし$' <<<"$out"; then ok "15 記録なしをゼロ扱いしない"; else bad "15 空の実績"; fi
printf '%s\n' '### 2 巡目以降は直す指摘を絞る' > "$policy"
out="$(doctor_review --offline)"
if grep -q $'^WARN\t14\t' <<<"$out"; then ok "14 既存の宣言見出し"; else bad "14 既存の見出しで未検出"; fi
printf '%s\n' '## 初回セットアップ' '| Warnings | 必ず修正 |' 'Critical / Warnings: 必ず修正' > "$global_doc"
out="$(doctor_review --offline)"
if [ "$(grep -c $'^WARN\t14\t' <<<"$out")" = 2 ]; then ok "14 無関係な見出し直下の表と併記"; else bad "14 表と併記の見逃し"; fi
for example in 'Warnings: 必ず修正しない' '> Warnings: 必ず修正' '「Warnings: 必ず修正」' \
  $'<!--\nWarnings: 必ず修正\n-->' $'## 第1回レビュー\nWarnings: 必ず修正' $'## 1回目\nWarnings: 必ず修正' \
  $'## 初回\nWarnings: 必ず修正\n## fix commit の後\n新しい指摘のみ' \
  $'- 1 巡目:\n  - **Warnings**: 必ず修正\n- fix commit の後: 4 種類だけ' \
  '`Warnings: 必ず修正`' '1 巡目の Warnings: 必ず修正。2 巡目以降は限定' \
  $'## 1 巡目\nWarnings: 必ず修正\n## fix commit の後\n4 種類に限定' '指摘は記録する'; do
  printf '%s\n' "$example" > "$global_doc"
  out="$(doctor_review --offline)"
  if grep -q $'^OK\t14\t' <<<"$out" && ! grep -q $'^WARN\t14\t' <<<"$out"; then ok "14 否定・引用・巡の区別・記載なし"; else bad "14 誤検知: $example"; fi
done
printf '# ff-review-rounds v1\n1\t1111111\t1704067200\n2\t2222222\t1704067260\n3\t3333333\t1704067380\n' > "$rounds/a.tsv"
printf '# ff-review-rounds v1\n1\t4444444\t1704153600\n1\t4444444\t1704240000\n' > "$rounds/b.tsv"
before_rounds="$(eol_sum "$rounds")"
out="$(doctor_review --offline --review-rounds)"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^INFO\t15\t.*2024-01-01.*2024-01-03.*ブランチ=2 合計=4 平均=2.00 2巡以上=50.0% 3巡以上=50.0% 間隔の中央値=90秒' <<<"$out" &&
   [ -n "$before_rounds" ] && [ "$before_rounds" = "$(eol_sum "$rounds")" ]; then ok "15 同一 HEAD をまとめブランチ内だけの間隔を集計・記録不変"; else bad "15 集計値かバイト列: $(grep $'\t15\t' <<<"$out")"; fi
printf '# ff-review-rounds v1\n1\t5555555\t0\n' > "$rounds/c.tsv"
out="$(doctor_review --offline --review-rounds)"
if grep -q $'^INFO\t15\t期間不明.*ブランチ=3 合計=5 .*間隔の中央値=不明' <<<"$out"; then ok "15 時刻の欠落で巡数を捨てない"; else bad "15 時刻 0 を誤集計"; fi
printf 'broken\n' > "$rounds/c.tsv"
out="$(doctor_review --offline --review-rounds)"
if grep -q $'^WARN\t15\t' <<<"$out" && ! grep -q $'^INFO\t15\t' <<<"$out"; then ok "15 破損時に実績を捏造しない"; else bad "15 破損の扱い"; fi
out="$(doctor_review)"
if [ ! -e "$PROBE_LOG" ] && ! grep -qE $'^[A-Z]+\t(15|16)\t' <<<"$out"; then ok "16 通常診断はレビュー CLI も任意集計も起動しない"; else bad "16 既定で起動"; fi
out="$(doctor_review --offline --probe-reviewer claude-code)"
if [ ! -e "$PROBE_LOG" ] && grep -q $'^SKIP\t16\t' <<<"$out"; then ok "16 offline なら明示指定でも送信しない"; else bad "16 offline で起動"; fi
out="$(doctor_review --probe-reviewer claude-code)"; rc=$?
if [ "$rc" -eq 0 ] && grep -q $'^WARN\t16\tclaude-code.*応答しない.*認証' <<<"$out" && ! grep -q private-detail <<<"$out" &&
   [ "$(cat "$PROBE_LOG")" = claude ]; then ok "16 認証切れは理由つき WARN で rc=0、出力を転記しない"; else bad "16 認証切れの扱い rc=$rc"; fi
out="$(STUB_REPLY=ok doctor_review --probe-reviewer codex-cli)"
if grep -q $'^OK\t16\tcodex-cli' <<<"$out"; then ok "16 固定応答を確認"; else bad "16 正常な応答を認識できない"; fi
out="$(STUB_REPLY=unexpected doctor_review --probe-reviewer grok-cli)"
if grep -q $'^WARN\t16\tgrok-cli' <<<"$out"; then ok "16 終了コードだけで応答とみなさない"; else bad "16 空振りを成功扱い"; fi
out="$(STUB_REPLY=ok doctor_review --probe-reviewer antigravity-cli)"
if grep -q $'^OK\t16\tantigravity-cli' <<<"$out" && [ "$(cat "$PROBE_LOG")" = $'claude\ncodex\ngrok\nagy' ]; then ok "16 指定ごとにその担当だけを 1 回起動"; else bad "16 担当が違うか起動回数が違う"; fi
# Windows は作業フォルダを PATH より先に探す。どの OS でも測れるよう、PATH の相対の項目で同じ状況を作る。
# `..` は一時フォルダから見た本物に当たる。見つけた後に移動してから絶対パスへ直すと、作業フォルダの偽物を指す。
mkdir -p "$TEST_TMP/planted/planted-bin" "$TEST_TMP/planted/tmp"
cp "$TEST_TMP/reviewbin/codex" "$TEST_TMP/planted/tmp/codex"
printf '#!/usr/bin/env bash\n: > "%s"\n' "$TEST_TMP/planted-ran" > "$TEST_TMP/planted/planted-bin/codex"
chmod +x "$TEST_TMP/planted/planted-bin/codex"
cp "$TEST_TMP/planted/planted-bin/codex" "$TEST_TMP/planted/codex"
out="$(cd "$TEST_TMP/planted" && TMPDIR="$TEST_TMP/planted/tmp" PATH="planted-bin:..:$TEST_TMP/reviewbin:$TEST_TMP/ghbin:$PATH" STUB_REPLY=ok "${DOCTOR[@]}" \
  --root "$review_root" --global-claude "$global_doc" --settings "$review_root/.claude/settings.json" --repo o/r --probe-reviewer codex-cli 2>&1)"
if grep -q $'^OK\t16\tcodex-cli' <<<"$out" && [ ! -e "$TEST_TMP/planted-ran" ]; then ok "16 作業フォルダに置かれた同名のプログラムを起動しない"; else bad "16 作業フォルダのプログラムを起動した: $(grep $'\t16\t' <<<"$out")"; fi

echo ""
echo "workflow-doctor: ${PASS} 件成功 / ${FAIL} 件失敗"
REACHED_END=1
[ "$FAIL" -eq 0 ]
