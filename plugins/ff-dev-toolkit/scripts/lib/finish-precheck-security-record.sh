#!/usr/bin/env bash
# finish.sh の precheck / security-record 構成ファイル（専用セキュリティゲートの記録の判定。Issue `#2684` / `#2875`）。
# finish-precheck.sh と同じく入口が検査して source する。関数の定義だけを置き、読み込み完了は末尾の sentinel で確認する。bash 3.2 互換。
# pipefail-inherited: finish.sh が set -uo pipefail の下で source する

if [[ "${_finish_precheck_loading:-}" != "1" ]]; then
  echo "finish-precheck-security-record.sh は finish.sh precheck から読み込んでください" >&2
  exit 2
fi

# 作成前とマージ直前で同じコミット対から変更を列挙する。GitHub の files は
# リネーム元を含まないので、件数を問わず Git で両側を確認する。
ff_security_diff() { # <base OID> <head OID> → 呼び出し元の merge_base / files
  # CR と LF はコマンド置換の外で作る。Git for Windows の bash はコマンド置換の本文に直接書いた
  # CR の ANSI-C 引用を空へ展開し、判定がすべてのパスに一致してしまう（Issue `#3300`）。
  local oid path cr=$'\r' nl=$'\n'
  for oid in "$1" "$2"; do
    [[ "$oid" =~ ^[0-9a-f]{40}$ ]] || return 1
  done
  merge_base="$(git -C "$repo_root" merge-base --all "$1" "$2" 2>/dev/null)" || return 1
  [[ "$merge_base" =~ ^[0-9a-f]{40}$ ]] || return 1
  # 行単位のルータへ渡せないパスは判定不能。diff 失敗と空の成功を区別する。
  files="$(git -C "$repo_root" -c diff.relative=false diff -z --name-only --no-renames --ignore-submodules=none "$merge_base" "$2" -- 2>/dev/null |
    while IFS= read -r -d '' path; do
      [[ "$path" != *"$nl"* && "$path" != *"$cr"* ]] || exit 1
      printf '%s\n' "$path"
    done)" || return 1
}

# 既存の導入先でも読める結果行と、差分の起点を示す独立した行を照合する。
# 全行を読み終えてから判定する。旧形式の記録有無は完了と分けて返す。
ff_security_records() { # <body> <merge-base> <head>
  # リストの冒頭にあるフェンスも共通の Markdown 処理に渡す。
  local normalized
  normalized="$(LC_ALL=C awk '
    /^[ ]*([-*+]|[0-9]+[.)])[ \t]+(```|~~~)/ { sub(/^[ ]*([-*+]|[0-9]+[.)])[ \t]+/, "") }
    { print }
  ' <<<"$1")" || return 1
  ff_merge_strip_quoted "$normalized" | LC_ALL=C awk -v base="$2" -v head="$3" '
    function completed(s, alt,   name, result) {
      name = s
      if (!sub(/ *実施（指摘 (0|[1-9][0-9]*) 件、HEAD [0-9a-f]+）$/, "", name)) return 0
      result = substr(s, length(name) + 1)
      sub(/^.*、HEAD /, "", result)
      if (result != head "）") return 0
      if (name == "/security-review") return 1
      if (alt) return name == "読み取り専用サブエージェント"
      return name == "Codex Security security-diff-scan" || name == "security-diff-scan" ||
        name == "grok-cli セッション内レビュー" || name == "antigravity-cli セッション内レビュー"
    }
    { html = tolower($0) }
    html ~ /<(pre|code)([[:space:]]|>)/ { in_code = 1 }
    in_code { if (html ~ /<\/(pre|code)>/) in_code = 0; next }
    /^    |^ *\t/ { next }
    {
      s = $0
      sub(/^ *(([-*+]|[0-9]+[.)])[ \t]+)?(✅[ \t]+)?[*_]*/, "", s)
      if (!match(s, /^(専用セキュリティゲート|代替セキュリティレビュー|セキュリティレビュー比較元)[*_ \t]*(:|：)[*_ \t]*/)) next
      value = substr(s, RLENGTH + 1)
      sub(/[[:space:]]+$/, "", value)
      if (s ~ /^セキュリティレビュー比較元/) { bases++; origin = value; next }
      if (s ~ /^代替セキュリティレビュー/) { alternatives++; alternative = value; next }
      primary++; main = value
      label = value
      sub(/(（|\().*$/, "", label)
      sub(/[[:space:]*_]+$/, "", label)
      if (label ~ /(実施|未確認|未対応)$/ && label !~ /未実施$/ && value !~ /<N>|<HEAD>|<[^>]*理由[^>]*>/) record = $0
    }
    END {
      status = "incomplete"
      if (primary == 1 && bases == 1 && ("oid:" origin) == ("oid:" base) && base != "" && head != "") {
        if (!alternatives && completed(main, 0)) status = "dedicated"
        if (alternatives == 1 && main ~ /^未確認（.+）$/ && main !~ /[<>]/ && completed(alternative, 1)) {
          sub(/^未確認（/, "", main); sub(/）$/, "", main)
          # ff_merge_strip_quoted がインラインコードを置き換えた印は理由にならない。
          gsub(/\[code\]/, "", main)
          gsub(/(　|[[:space:]*_])/, "", main)
          if (main != "" && main != "理由") status = "alternative"
        }
      }
      print status
      if (record != "") print record
    }'
}

# 変更ファイル一覧と本文から SECURITY_RECORD_GATE を判定し、stdout へ出力する共通コア。
# finish.sh precheck と finish.sh security-record の両方がこの関数を呼ぶ（判定を二重に持たない）。
# 停止時は呼び出し元の _ff_sr_reason / _ff_sr_next へ返す。
ff_precheck_security_record_eval() { # <base OID> <head OID> <body> <recheck_cmd> <diff error> [fetch_base]
  local base="$1" head="$2" body_text="$3" recheck_cmd="$4" fetch_base="${6:-}"
  local out="" route_rc=0 route_err="" errf sensitive="unknown" gate="" why="" line record=""
  local evidence="" first="" reason="" next="" files="" merge_base="" parsed="" status=""
  _ff_sr_reason=""
  _ff_sr_next=""
  if ! ff_security_diff "$base" "$head"; then
    why="$5"
    files=""
    merge_base=""
    head=""
  fi
  # 変更ファイルを読めない回も呼ぶ — security_review=off は分類に依らず効く（空の一覧は根が unknown に
  # するので、off でなければ none にはならない）。設定はリポジトリルートの .claude/agent-config.yaml を
  # 読むので、ルートで呼ぶ。終了コード 2（判定不能）でも判定行は出るので、rc ではなく出力の行で読む。
  # 判定行が出ない失敗（plugin root ガード・使い方の誤り）の原因は rc と stderr の末尾で残す
  errf="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
  assert_bundled_shebang_lf "$plugin_root/scripts/review-route.sh"
  out="$(cd "$repo_root" && { [[ -z "$files" ]] || printf '%s\n' "$files"; } | FF_JEV_MODE=off FF_DEV_TOOLKIT_ROOT="${plugin_root}" \
    bash "$plugin_root/scripts/review-route.sh" --files-from - 2>"$errf")" || route_rc=$?
  route_err="$(tail -n 1 "$errf" 2>/dev/null | tr -d '\r')" || route_err=""
  rm -f "$errf"
  sensitive="$(printf '%s\n' "$out" | sed -n 's/^REVIEW_SECURITY_SENSITIVE=//p')"
  gate="$(printf '%s\n' "$out" | sed -n 's/^REVIEW_SECURITY_GATE=//p')"
  evidence="$(printf '%s\n' "$out" | sed -n 's/^REVIEW_SECURITY_EVIDENCE=//p')"
  case "$sensitive" in
    yes|no|unknown) ;;
    *)
      sensitive="unknown"
      [[ -n "$why" ]] || why="review-route.sh の判定行（REVIEW_SECURITY_SENSITIVE）がありません（rc=${route_rc}${route_err:+: ${route_err}}）"
      ;;
  esac
  [[ -n "$gate" || -n "$why" ]] || why="review-route.sh の判定行（REVIEW_SECURITY_GATE）がありません（rc=${route_rc}${route_err:+: ${route_err}}）"
  if [[ -z "$why" && -z "$files" && "$gate" != "off" ]]; then
    gate="none"; sensitive="no"
    echo "SECURITY_DIFF=empty"
  elif [[ -z "$why" && "$gate" != "off" ]]; then
    case "$sensitive:$gate" in
      no:none|yes:security-review|yes:codex-security|yes:grok-session|yes:antigravity-session|yes:unverified|yes:unsupported|unknown:*) ;;
      *) why="review-route.sh の判定行が不整合です" ;;
    esac
    if [[ "$route_rc" -ne 0 && "$sensitive" != "unknown" ]]; then why="review-route.sh の判定に失敗しました（rc=${route_rc}）"; fi
  fi
  [[ -z "$why" ]] || sensitive="unknown"
  # 根が unknown にした理由（設定を読めない等）は報告行の末尾の「判定不能: …）」にある。前半（「… を実行する（」
  # 「未対応（主担当 unknown。」など）は主担当ホストで変わるので取らない
  if [[ "$sensitive" == "unknown" && -z "$why" ]]; then
    why="$(printf '%s\n' "$out" | LC_ALL=C sed -n 's/^REVIEW_SECURITY_REPORT_LINE=.*\(判定不能: .*\)）$/\1/p')"
    [[ -n "$why" ]] || why="review-route.sh が unknown を返しました"
  fi
  echo "SECURITY_SENSITIVE=${sensitive}"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    echo "SECURITY_EVIDENCE=${line}"
  done <<<"$evidence"
  # 出力は行頭一致 KEY=値 契約のため、理由内の改行・CR で後続の KEY= 行を偽造できないよう 1 行へ畳む
  why="${why//$'\r'/ }"
  why="${why//$'\n'/ }"
  [[ -z "$why" ]] || echo "SECURITY_UNKNOWN_REASON=${why}"
  if [[ "$gate" == "off" ]]; then
    echo "SECURITY_RECORD_GATE=off"
    echo "SECURITY_REVIEW_GATE=off"
    return 0
  fi
  if [[ -z "$why" && "$sensitive" == "no" && "$gate" == "none" ]]; then
    echo "SECURITY_RECORD_GATE=not-required"
    echo "SECURITY_REVIEW_GATE=not-required"
    return 0
  fi
  parsed="$(ff_security_records "$body_text" "$merge_base" "$head")" || parsed="incomplete"
  status="${parsed%%$'\n'*}"
  if [[ "$parsed" == *$'\n'* ]]; then
    record="${parsed#*$'\n'}"
    echo "SECURITY_RECORD_GATE=recorded"
    echo "SECURITY_RECORD=${record}"
  else
    echo "SECURITY_RECORD_GATE=missing"
  fi
  first="${evidence%%$'\n'*}"
  if [[ "$sensitive" == "yes" && -z "$why" ]]; then
    echo "SECURITY_REVIEW_GATE=${status}"
    [[ "$status" == "dedicated" || "$status" == "alternative" ]] && return 0
    reason="セキュリティに関わる変更（根拠: ${first:-根拠不明}）です。専用セキュリティゲートの記録行・担当・指摘件数・最新 HEAD・比較元を確認してください"
  else
    echo "SECURITY_REVIEW_GATE=unknown"
    reason="セキュリティに関わる変更かを判定できません（${why}）。設定と Git の履歴を確認してください"
  fi
  next="review-route.sh --git --base <base> で再判定する。該当時は同じ差分で専用ゲートを完走し REVIEW_SECURITY_RECORD_DONE を埋める。開始不能・中断時は「専用セキュリティゲート: 未確認（<理由>）」と「代替セキュリティレビュー: 読み取り専用サブエージェント 実施（指摘 <N> 件、HEAD ${head:-<最新HEAD>}）」を記録する。記録は字下げしない箇条書きで書く。どちらも「セキュリティレビュー比較元: ${merge_base:-<merge-base>}」を添え、古い行・重複を消して ${recheck_cmd} を再実行する"
  # Claude Code の /security-review は最終応答をレポートだけにする指定を持ち、主担当が Skill で直接呼ぶと
  # レポートの時点でターンが閉じて記録と再実行の手前で止まる。委譲の形を出すのはこのゲートの回だけ
  # （他ホストに Claude のサブエージェントを案内しない）
  if [[ "$gate" == "security-review" ]]; then
    next="${next}。/security-review は Skill で直接呼ばず、Agent ツールを使えるサブエージェント（general-purpose など）へ read-only で委譲する（直接呼ぶと、スキルの「最終応答はレポートだけ」の指定でターンが閉じる）。委譲先には worktree の絶対パスと差分（git -C <worktree の絶対パス> diff origin/HEAD...HEAD）を渡し、候補ごとのサブタスクにもファイルをその絶対パスで読ませ、レポートと指摘件数を受け取ったら同じターンで結果の行を本文へ書いて再実行へ進む。/security-review の基点は origin/HEAD に固定なので、base が origin/HEAD と違う PR は review-route.sh --git --base <base> の結果（unverified なら同じ差分の独立した代替レビューが必要）に従う"
  fi
  if [[ -n "$fetch_base" && ( ! "$1" =~ ^[0-9a-f]{40}$ || ! "$2" =~ ^[0-9a-f]{40}$ ) ]]; then
    next="先に baseRefOid と headRefOid を含む最新の PR 情報を取得し、${recheck_cmd} を再実行する。${next}"
  elif [[ -z "$merge_base" && -n "$fetch_base" ]]; then
    next="先に $(ff_shell_argv git fetch origin "$fetch_base" "$2") で PR の差分を取り込み、${recheck_cmd} を再実行する。${next}"
  fi
  _ff_sr_reason="$reason"
  _ff_sr_next="$next"
  return 0
}

ff_precheck_security_record() { # <PR JSON> <base> <head OID> <PR 本文>
  local base="" _ff_sr_reason="" _ff_sr_next=""
  base="$(jq -j '.baseRefOid // ""' <<<"$1")" || base=""
  ff_precheck_security_record_eval "$base" "$3" "$4" "finish.sh precheck" \
    "PR の変更ファイルを読めません（origin/${2}...${3:-（先端不明）}）。baseRefOid と headRefOid と共通祖先が必要です" "$2"
  if [[ -n "$_ff_sr_reason" ]]; then
    if [[ -z "$blocked_reason" ]]; then
      blocked_reason="$_ff_sr_reason"
      blocked_next="$_ff_sr_next"
    else
      blocked_reason="${blocked_reason}／さらに${_ff_sr_reason}"
      blocked_next="${blocked_next}。あわせて、${_ff_sr_next}"
    fi
  fi
  return 0
}

# PR 作成前の単体入口: finish.sh security-record --body-file <path> [--base <ref>]
# PR 番号も GitHub（gh）も要らない。--base からの git 差分と本文ファイルを共通関数へ渡す。
# 終了コード: 0 = dedicated / alternative / not-required / off、1 = 未完了・差分判定不能、2 = 判定不能・引数の誤り。
cmd_security_record() {
  local body_file="" have_body_file=0 base_ref="" have_base=0
  local body_text="" base="" head="" _ff_sr_reason="" _ff_sr_next=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --body-file)
        [[ $# -ge 2 ]] || usage
        [[ "$have_body_file" -eq 0 ]] || die_env "--body-file が複数回指定されています" "--body-file を 1 回だけ渡して再実行する"
        [[ -n "$2" ]] || die_env "--body-file が空です" "PR 本文のファイルパスを渡して再実行する"
        body_file="$2"; have_body_file=1; shift 2 ;;
      --base)
        [[ $# -ge 2 ]] || usage
        [[ "$have_base" -eq 0 ]] || die_env "--base が複数回指定されています" "--base を 1 回だけ渡して再実行する"
        [[ -n "$2" ]] || die_env "--base が空です" "比較元の git ref（例: origin/develop）を渡して再実行する"
        base_ref="$2"; have_base=1; shift 2 ;;
      -h|--help) usage ;;
      -*) echo "✗ 不明な引数: $1" >&2; usage ;;
      *) echo "✗ 予期しない引数: $1" >&2; usage ;;
    esac
  done
  [[ "$have_body_file" -eq 1 ]] || die_env "--body-file が指定されていません" "finish.sh security-record --body-file <パス> [--base <ref>] の形で渡す"
  [[ -f "$body_file" && -r "$body_file" ]] \
    || die_env "--body-file を読めません（存在しない・通常ファイルでない・読み取り権限が無い）: ${body_file}" "PR 本文のファイルパスを確かめて再実行する"
  need_repo
  need_bundled review-route.sh
  # `-` や `-n` というファイル名でもオプションや stdin として解釈されないようリダイレクトで開く
  body_text="$(cat < "$body_file")" || die_env "--body-file を読めません: ${body_file}" "ファイルの読み取り権限を確かめて再実行する"
  if [[ -z "$base_ref" ]]; then
    base_ref="${WORKFLOW_TIER_BASE:-}"
    if [[ -z "$base_ref" ]]; then
      base_ref="$(git -C "$repo_root" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
      [[ -n "$base_ref" ]] || base_ref="origin/develop"
    fi
  fi
  case "$base_ref" in
    -*|*[[:cntrl:]]*|*[[:space:]]*)
      die_env "--base の値が不正です（先頭 '-'・空白・制御文字は指定できません）" "比較元の git ref（例: origin/develop）を渡して再実行する"
      ;;
  esac
  base="$(git -C "$repo_root" rev-parse --verify --quiet "${base_ref}^{commit}")" || base=""
  head="$(git -C "$repo_root" rev-parse --verify --quiet HEAD)" || head=""
  ff_precheck_security_record_eval "$base" "$head" "$body_text" "finish.sh security-record" \
    "変更ファイルを読めません（${base_ref}...HEAD）。比較元と HEAD を fetch し、共通祖先を確認してください"
  [[ -z "$_ff_sr_reason" ]] || die_stop "$_ff_sr_reason" "$_ff_sr_next"
}

_finish_precheck_security_record_loaded=1
