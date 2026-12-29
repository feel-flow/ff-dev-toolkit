#!/usr/bin/env bash
# finish.sh の precheck 構成ファイル。入口が bundled / shebang を検査して source する。
# 関数の定義だけを置き、読み込み完了は末尾の sentinel で確認する。bash 3.2 互換。
# pipefail-inherited: finish.sh が set -uo pipefail の下で source する

if [[ "${_finish_precheck_loading:-}" != "1" ]]; then
  echo "finish-precheck.sh は finish.sh precheck から読み込んでください" >&2
  exit 2
fi

# Issue 本文・コメントの走査。フェンス（``` / ~~~）と HTML コメントの中は数えない。
# mode=unchecked は行頭の空白のあとの「- [ ]」だけを原文のまま出す（「* [ ]」は対象外）。
# mode=visible はコメントを剥がした後の空でない行を全部出す。
# mode=visible-omit-effort は visible と同じ行を、閉じた ff-effort ブロックの中の
# effort_evidence と effort_basis だけ X、それ以外を K の接頭辞付きで出す。
# マーカーは行全体が <!-- ff-effort:begin --> / <!-- ff-effort:end --> のときだけ。
# フェンスの中、開いたままの HTML コメントの中、字下げ、末尾の空白はマーカーにしない。
# 完全一致しない行は broken にしない。数えた組が閉じていれば、その組の中は除外する。
# 未閉鎖、end が begin より前、begin の入れ子は本文全体を K にする（除外しない）。
# 整形式かどうかは末尾まで見ないと決まらないので、この mode だけ溜めてから出す。
# unchecked と visible はその場で出す（出力は従来どおり）。
# フェンスの中では HTML コメントを開かない。終了フェンスはコメントを剥がす前の行で見る。
# 終了は開始と同じ文字で、開始以上の長さのときだけ閉じる。
# インラインコードの中の開始記号はコメントにしない。
ff_precheck_scan_lines() { # <unchecked|visible|visible-omit-effort>
  awk -v mode="$1" '
    BEGIN { in_fence = 0; fence_ch = ""; fence_len = 0; in_comment = 0; inblock = 0; broken = 0; bufn = 0 }
    function take_visible(raw,    i, n, out, rest, c) {
      out = ""
      i = 1
      n = length(raw)
      while (i <= n) {
        if (in_comment) {
          rest = substr(raw, i)
          if (substr(rest, 1, 3) == "-->") { in_comment = 0; i += 3; continue }
          i++
          continue
        }
        c = substr(raw, i, 1)
        if (c == "`") {
          out = out c
          i++
          while (i <= n && substr(raw, i, 1) != "`") {
            out = out substr(raw, i, 1)
            i++
          }
          if (i <= n) { out = out substr(raw, i, 1); i++ }
          continue
        }
        rest = substr(raw, i)
        if (substr(rest, 1, 4) == "<!--") { in_comment = 1; i += 4; continue }
        out = out c
        i++
      }
      return out
    }
    function skip_key(line,    key, colon) {
      if (line !~ /^-[ ]*[a-z_]+[ ]*:/) return 0
      colon = index(line, ":")
      key = substr(line, 1, colon - 1)
      sub(/^-[ ]*/, "", key)
      sub(/[ ]+$/, "", key)
      return (key == "effort_evidence" || key == "effort_basis")
    }
    {
      raw = $0
      sub(/\r$/, "", raw)
      if (in_fence) {
        rest = raw
        sub(/^[[:space:]]+/, "", rest)
        n = 0
        while (n < length(rest) && substr(rest, n + 1, 1) == fence_ch) n++
        tail = substr(rest, n + 1)
        if (n >= fence_len && tail ~ /^[[:space:]]*$/) in_fence = 0
        next
      }
      if (mode == "visible-omit-effort" && !in_comment && raw == "<!-- ff-effort:begin -->") {
        if (inblock) broken = 1
        inblock = 1
      }
      if (mode == "visible-omit-effort" && !in_comment && raw == "<!-- ff-effort:end -->") {
        if (!inblock) broken = 1
        else inblock = 0
      }
      vis = take_visible(raw)
      rest = vis
      sub(/^[[:space:]]+/, "", rest)
      if (match(rest, /^[`~]/)) {
        fence_ch = substr(rest, 1, 1)
        fence_len = 0
        while (fence_len < length(rest) && substr(rest, fence_len + 1, 1) == fence_ch) fence_len++
        # バッククォートのフェンスの info string にバッククォートは書けない（その行はインラインコード）。
        # unchecked は従来の判定のまま残す。visible-omit-effort は visible と同じ行を出す。
        if (fence_len >= 3 && !((mode == "visible" || mode == "visible-omit-effort") && fence_ch == "`" && index(substr(rest, fence_len + 1), "`"))) {
          in_fence = 1
          next
        }
      }
      if (mode == "unchecked") {
        if (vis ~ /^[[:space:]]*- \[ \]/) print raw
      } else if (vis ~ /[^[:space:]]/) {
        if (mode == "visible-omit-effort") {
          bufn++
          buf[bufn] = vis
          if (inblock && skip_key(vis)) drop[bufn] = 1
        } else {
          print vis
        }
      }
    }
    END {
      if (mode == "visible-omit-effort") {
        if (inblock) broken = 1
        for (i = 1; i <= bufn; i++) {
          if (!broken && drop[i]) print "X\t" buf[i]
          else print "K\t" buf[i]
        }
      }
    }
  '
}

ff_precheck_unchecked_lines() {
  ff_precheck_scan_lines unchecked
}

# scripts/lib/effort-actual-check.sh（hooks/guard-effort-actual.sh と共有）を呼ぶ。
# 終了 0 = 未記入（空・欠落・(未記入)）/ 1 = それ以外（ブロック不在・記入済み・書式不正）/ 2 以上 = 実行失敗。
# Closes 群で未チェックが 0 件の回は、この結果だけでは precheck を止めない。
ff_precheck_effort_actual_missing() {
  ff_effort_actual_is_unfilled
}

# ack の表記を CLOSES= と同じ小文字の owner/repo#N へ揃える。#N は TARGET_REPO で修飾する。
ff_precheck_normalize_ack() {
  local raw="$1" owner repo num
  raw="${raw#"${raw%%[![:space:]]*}"}"
  raw="${raw%"${raw##*[![:space:]]}"}"
  if [[ "$raw" =~ ^https?://[^/]+/([^/]+)/([^/]+)/issues/([0-9]+)$ ]]; then
    owner="$(printf '%s' "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')"
    repo="$(printf '%s' "${BASH_REMATCH[2]}" | tr '[:upper:]' '[:lower:]')"
    printf '%s/%s#%s\n' "$owner" "$repo" "${BASH_REMATCH[3]}"
    return 0
  fi
  if [[ "$raw" =~ ^#([0-9]+)$ || "$raw" =~ ^([0-9]+)$ ]]; then
    num="${BASH_REMATCH[1]}"
    printf '%s#%s\n' "$(printf '%s' "$TARGET_REPO" | tr '[:upper:]' '[:lower:]')" "$num"
    return 0
  fi
  if [[ "$raw" =~ ^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)#([0-9]+)$ ]]; then
    owner="$(printf '%s' "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')"
    repo="$(printf '%s' "${BASH_REMATCH[2]}" | tr '[:upper:]' '[:lower:]')"
    printf '%s/%s#%s\n' "$owner" "$repo" "${BASH_REMATCH[3]}"
    return 0
  fi
  return 1
}

ff_precheck_ack_has() {
  awk -v t="$1" '$0 == t { found = 1 } END { exit found ? 0 : 1 }'
}

# Closes 対象の本文。file 入力は gh を呼ばない。失敗は未チェック 0 件にしない。
ff_precheck_fetch_issue_body() {
  local tok="$1" owner num err text json
  owner="${tok%%#*}"
  num="${tok##*#}"
  [[ "$owner" != "$tok" && "$num" =~ ^[0-9]+$ ]] || die_env "Issue トークンが owner/repo#N ではありません: ${tok}" "CLOSES= の値を確かめて再実行する"
  if [[ -n "$github_input" ]]; then
    jq -n --arg repository "$github_repository" --arg issue "$tok" '{repository:$repository, issue:$issue}' >"$github_tmp/issue-scope.json" || exit 2
    github_file_read "$github_input" finish.precheck.issue-body "$github_tmp/issue-scope.json" initial "$github_tmp/position.json" >"$github_tmp/issue-body.json" || exit 2
    jq -er 'if has("body") and (.body == null or (.body | type == "string")) then (.body // "") else error("body") end' "$github_tmp/issue-body.json" \
      || die_env "Issue ${tok} の本文が文字列ではありません" "file 入力の body を文字列か null にして再実行する"
    return 0
  fi
  err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
  if ! json="$(gh issue view "$num" --repo "$owner" --json body 2>"$err")"; then
    text="$(cat "$err")"
    rm -f "$err"
    if ff_gh_is_graphql_unavailable "$text"; then
      local rest_err rest_text
      rest_err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
      if ! json="$(ff_gh_rest_issue_view "$num" "$owner" "$PWD" "$rest_err")"; then
        rest_text="$(cat "$rest_err" 2>/dev/null || true)"
        rm -f "$rest_err"
        die_env "Issue ${tok} の本文取得で GraphQL が利用できず、REST API フォールバックも失敗しました（REST: ${rest_text:-不明} / GraphQL: ${text}）。取得失敗を未チェック 0 件とは読まない" "$(ff_gh_github_input_hint precheck)"
      fi
      rm -f "$rest_err"
    else
      die_env "Issue ${tok} の本文を取得できません（gh: ${text}）。取得失敗を未チェック 0 件とは読まない" "gh issue view ${num} --repo ${owner} --json body が通る状態で finish.sh precheck を再実行する"
    fi
  else
    rm -f "$err"
  fi
  printf '%s' "$json" | jq -er 'if has("body") and (.body == null or (.body | type == "string")) then (.body // "") else error("body") end' \
    || die_env "Issue ${tok} の本文が文字列ではありません" "gh issue view の JSON を確かめて再実行する"
}

# ── precheck ───────────────────────────────────────────────────────────────────
# 変更クラスは決定木の根の判定から導く。別に判定を持つと契約 path の優先が抜け、経路が full の
# 契約変更を docs-only と記録する（KPI のクラス別比較が崩れる）。判定できない回は軽い側へ倒さず
# other にする。Jev は使わない（FF_JEV_MODE=off）— クラスは集計の区分なので規則だけで決める。
# 呼び出し元の PR_JSON を読み、呼び出し元の change_class へ置く（引数で渡すと長い本文で argv の
# 上限に当たる。$(...) で受けると shebang 検査の停止がサブシェルの中で終わる）。
ff_precheck_change_class() {
  local lines files out
  change_class="other"
  lines="$(printf '%s' "$PR_JSON" | jq -r '(.additions // 0) + (.deletions // 0)' | tr -d '\r')" || return 0
  [[ "$lines" =~ ^[0-9]+$ ]] || return 0
  files="$(printf '%s' "$PR_JSON" | jq -r '(.files // [])[].path' | tr -d '\r')" || return 0
  [[ -n "$files" ]] || return 0
  assert_bundled_shebang_lf "$plugin_root/scripts/decision-tree/route.sh"
  out="$(printf '%s\n' "$files" | FF_JEV_MODE=off FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "$plugin_root/scripts/decision-tree/route.sh" \
    --files-from - --lines "$lines" 2>/dev/null)" || return 0
  case $'\n'"$out"$'\n' in
    *$'\n'DT_ROUTE=fast$'\n'*) : ;;
    *) return 0 ;;
  esac
  case $'\n'"$out"$'\n' in
    *$'\n'DT_REASON=docs-only$'\n'*) change_class="docs-only" ;;
    *$'\n'DT_REASON=small-diff$'\n'*) change_class="small" ;;
  esac
  return 0
}

# PR の変更ファイル（stdout に 1 行 1 パス）。rc 0 = 読めた / 1 = API の files を読めない /
# 2 = git の差分で読み直せない。API の一覧が空か上限に届いた回と file 入力（全 page が揃っている保証が
# 無い）は git の差分で読み直す。base が古くても差分は増える側にしか振れない。git の出力が導入先の設定で
# 変わらないよう固定する: -z はパスの引用を避ける（core.quotePath=false でも `"` や `\` を含むパスは
# 引用され、glob に一致しない）。ルートで diff.relative=false にして読む（true だと cwd の外の変更が
# 一覧から消える）。マージ後工程の検査で使用。専用レビューの判定は両入口で Git から列挙する。
ff_precheck_pr_files() { # <PR JSON> <base> <head OID>
  # gh pr view --json files が返す上限。これ未満なら一覧は全件（changedFiles=659 の PR で 100 件。2026-11-05 実測）
  local count api_limit=100
  # 件数は -j で読む（jq.exe は -r の行末が CRLF になり、数値比較が壊れる。ACE-2025-1）
  count="$(printf '%s' "$1" | jq -ej '.files | if type == "array" then length else error("files") end')" || return 1
  if [[ -z "$github_input" && "$count" -gt 0 && "$count" -lt "$api_limit" ]]; then
    printf '%s' "$1" | jq -r '.files[] | if (.path | type) == "string" then .path else error("path") end' || return 1
    return 0
  fi
  [[ -n "$3" ]] || return 2
  git -C "$repo_root" -c diff.relative=false diff -z --name-only --no-renames "origin/${2}...${3}" 2>/dev/null | LC_ALL=C tr '\0' '\n' \
    || return 2
}

# <Issue 番号> <EFFORT 行> — 実測 5 指標がすべて (unmeasured) なら rc 0。行の形が変わって判定できない回は
# rc 1 にして、計上先へ置き換えず読めた行をそのまま出す（実測を黙って捨てない側へ倒す）。
ff_precheck_metrics_unmeasured() {
  local key
  for key in wallclock_actual_h instruction_bytes review_rounds review_rounds_reported gate_minutes; do
    case $'\n'"$2"$'\n' in
      *$'\n'"EFFORT_${1}_${key}=(unmeasured)"$'\n'*) : ;;
      *) return 1 ;;
    esac
  done
  return 0
}

# <owner/repo#N> <計上先の Issue 番号（無ければ空）> — 1 件分の工数の実測の行を出す。Closes 群と Refs 群で共用する。
# 呼び出し元の repo_l / change_class / plugin_root / repo_root を読む。
ff_precheck_emit_effort() {
  local n="${1#*#}" metrics
  case "$1" in
    "${repo_l}#"*) ;;
    *)
      echo "EFFORT_SKIPPED=${1}（別リポジトリの Issue。記録は作業中のリポジトリの行だけを読む）"
      return 0 ;;
  esac
  assert_bundled_shebang_lf "$plugin_root/scripts/effort-report.sh"
  metrics="$(FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "$plugin_root/scripts/effort-report.sh" --issue-metrics "$n" --repo-dir "$repo_root" 2>/dev/null \
    | awk -v n="$n" -F'=' 'NF >= 2 { key = $1; sub(/^[^=]*=/, ""); print "EFFORT_" n "_" key "=" $0 }')" \
    || metrics="$(printf 'EFFORT_%s_%s=(unmeasured)\n' "$n" wallclock_actual_h "$n" instruction_bytes "$n" review_rounds "$n" review_rounds_reported "$n" gate_minutes)"
  # 自分のブランチで実測が残っている Issue は計上先へ置き換えない（累積の実測を捨てない）
  if [[ -n "$2" && "$n" != "$2" ]] && ff_precheck_metrics_unmeasured "$n" "$metrics"; then
    echo "EFFORT_${n}_measured_on=${2}"
  else
    printf '%s\n' "$metrics"
  fi
  echo "EFFORT_${n}_change_class=${change_class}"
}

cmd_precheck() {
  local PR_NUMBER="" MERGE_SUBJECT="" MERGE_BODY="" have_subject=0 have_body=0 GATE_RECORD="" have_gate_record=0
  local MERGE_METHOD="squash" have_method=0
  local -a ACK_RAW=() PM_ACK_RAW=() PM_ACK_REASON=() pm_paths=()
  local pm_armed=0 pm_count=0 pm_issue_hit=0 pm_ack_norm="" pm_path_hit=0 pm_unacked=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --subject) [[ $# -ge 2 ]] || usage; MERGE_SUBJECT="$2"; have_subject=1; shift 2 ;;
      --body) [[ $# -ge 2 ]] || usage; MERGE_BODY="$2"; have_body=1; shift 2 ;;
      --gate-record) [[ $# -ge 2 ]] || usage; GATE_RECORD="$2"; have_gate_record=1; shift 2 ;;
      --ack-unchecked)
        [[ $# -ge 2 && -n "$2" ]] || usage
        ACK_RAW+=("$2")
        shift 2
        ;;
      --ack-post-merge)
        ff_precheck_post_merge_take_ack "$@"
        shift 4
        ;;
      --ack-post-merge-reason)
        die_env "--ack-post-merge-reason は --ack-post-merge の直後に渡します" "--ack-post-merge <owner/repo#N> --ack-post-merge-reason '<理由>' の形で再実行する"
        ;;
      --merge-method)
        [[ $# -ge 2 ]] || usage
        # 2 回目は値が同じでも受け付けない（値が違えば後勝ち・先勝ちのどちらで読んだかを生成物から判別できず、
        # 同じ値でも指定箇所が 2 つある呼び出しは片方だけ書き換えた時点で競合に化ける）
        [[ "$have_method" -eq 0 ]] || die_env "--merge-method が複数回指定されています（${MERGE_METHOD} と ${2:-（空）}）" "--merge-method を 1 回だけ渡して再実行する"
        case "$2" in
          squash|merge) MERGE_METHOD="$2"; have_method=1 ;;
          *) die_env "--merge-method の値が不正です: ${2:-（空）}（squash または merge）" "squash（既定）か merge を渡して再実行する。rebase は --subject / --body を運べないので受け付けない" ;;
        esac
        shift 2 ;;
      --github-input) [[ $# -ge 2 && -n "$2" ]] || usage; github_input="$2"; shift 2 ;;
      -h|--help) usage ;;
      -*) echo "✗ 不明な引数: $1" >&2; usage ;;
      *) [[ -z "$PR_NUMBER" ]] || usage; PR_NUMBER="$1"; shift ;;
    esac
  done
  # 削除の宣言は PR を読む前に確かめる。未設定と 0/1 以外は、削除する側へ倒さない。
  case "${FF_MERGE_DELETE_SEPARATE-0}" in
    0|1) ;;
    *) die_env "FF_MERGE_DELETE_SEPARATE の値が不正です: ${FF_MERGE_DELETE_SEPARATE}（0 または 1）" "未設定か 0（既定。非保持時は --delete-branch を付ける）または 1（merge だけ）を渡して再実行する" ;;
  esac
  # マージ後に /merge-cleanup へ引き継ぐ削除 push の設定もマージ前に検証し、マージ後に不正値で止まる状態を防ぐ。
  case "${FF_DELETE_PUSH_SKIP_HOOKS-1}" in
    0|1) ;;
    *) die_env "FF_DELETE_PUSH_SKIP_HOOKS の値が不正です: ${FF_DELETE_PUSH_SKIP_HOOKS}（0 または 1）" "未設定か 1（既定。/merge-cleanup の削除 push はフックを起動しない）または 0（フックを残す）を渡して再実行する" ;;
  esac
  ff_precheck_post_merge_config
  is_pr_number "$PR_NUMBER" || die_env "PR 番号が数字ではありません: ${PR_NUMBER:-（空）}" "finish.sh precheck <PR番号> の形で渡す"
  [[ "$have_subject" -eq "$have_body" ]] || die_env "--subject と --body は両方渡す（片方だけだと squash メッセージの供給源がリポジトリ設定へ戻る）" "両方を渡して再実行する"
  if [[ "$have_subject" -eq 1 && -z "$MERGE_SUBJECT" ]]; then
    die_env "--subject が空です（gh は空件名を送信せず既定へ戻す）" "空でない件名と --body を明示して再実行する"
  fi
  # 別 checkout の記録は checks の待機より前に読めることを確かめる。読めないまま進むと、待機の
  # 後で検査不成立になるだけでなく、ここで黙って既定の記録へ戻る実装に化けても気付けない
  if [[ "$have_gate_record" -eq 1 ]]; then
    [[ -n "$GATE_RECORD" && -f "$GATE_RECORD" && -r "$GATE_RECORD" ]] \
      || die_env "--gate-record の記録を読めません（存在しない・ファイルでない・読み取り権限が無い）: ${GATE_RECORD:-（空）}" "別 checkout の記録のパス（WSL の clone なら \`git rev-parse --absolute-git-dir\` の下の ff-dev-toolkit/gate-record を //wsl.localhost/<distro>/… で）を確かめて再実行する。既定の記録へは戻さない"
  fi
  [[ -n "$github_input" ]] || need_cmd gh "gh をインストールして gh auth login を済ませる"
  need_cmd jq "jq をインストールする"
  need_repo
  finish_file_init
  need_bundled check-closing-keywords.sh
  need_bundled check-merge-freshness.sh
  need_bundled effort-report.sh
  need_bundled decision-tree/route.sh
  need_bundled review-route.sh
  need_bundled lib/branch-issue.sh

  local PR_JSON PR_FIELDS="number,state,isDraft,headRefName,headRefOid,baseRefName,baseRefOid,title,body,closingIssuesReferences,commits,statusCheckRollup,additions,deletions,files,isCrossRepository,mergeable,mergeStateStatus"
  PR_JSON="$(gh_pr_view_or_die "$PR_NUMBER" "$PR_FIELDS" initial)" || exit $?
  local ccr_repo=""
  local pr_state head_ref base_ref head_oid pr_title is_draft is_cross
  ff_precheck_parse_pr_meta
  ff_precheck_sync_pr_head
  if [[ -z "$github_input" ]] && jq -e '.ffCcrRest == true' >/dev/null <<<"$PR_JSON"; then
    ccr_repo="$(ccr_rest_repository)" || die_env "CCR の対象 repository を特定できません" "origin と GH_HOST / GH_REPO を確かめる"
    echo "PRECHECK_GITHUB_SOURCE=ccr-rest"
    [[ "$pr_state" == OPEN && "$is_draft" == false ]] || die_stop "CCR REST の対象は open でレビュー可能な PR に限ります" "PR の状態を確かめて再実行する"
  fi

  printf 'PR_NUMBER=%s\nPR_STATE=%s\nPR_IS_DRAFT=%s\nPR_HEAD_REF=%s\nPR_HEAD_OID=%s\nPR_BASE_REF=%s\nPR_TITLE=%s\n' \
    "$PR_NUMBER" "$pr_state" "$is_draft" "$head_ref" "$head_oid" "$base_ref" "$pr_title"
  if [[ -n "$ccr_repo" ]]; then
    jq -er '"PR_BASE_OID=" + .baseRefOid, "PR_METADATA_SHA256=" + .prMetadataSha256' <<<"$PR_JSON" || exit 2
  fi
  [[ "$pr_state" == "OPEN" ]] || echo "⚠️  PR #${PR_NUMBER} は OPEN ではありません（state=${pr_state}）。以降の判定は参考値" >&2

  local TARGET_REPO TARGET_REPO_URL TARGET_REPO_INFO
  if [[ -n "$github_input" ]]; then
    jq -n --arg repository "$github_repository" '{repository:$repository}' >"$github_tmp/scope.json" || exit 2
    github_file_read "$github_input" finish.precheck.repo "$github_tmp/scope.json" initial "$github_tmp/position.json" >"$github_tmp/repo.json" || exit 2
    finish_file_require "$github_tmp/repo.json" finish.precheck.repo '(.nameWithOwner | type == "string") and (.url | type == "string")' nameWithOwner/url || exit 2
    [[ "$(jq -r '.url' "$github_tmp/repo.json")" == "$github_repository" ]] || { _github_input_error finish.precheck.repo 'repository URL mismatch'; exit 2; }
    TARGET_REPO_INFO="$(cat "$github_tmp/repo.json")"
  elif [[ -n "$ccr_repo" ]]; then
    TARGET_REPO_INFO="$(ccr_rest_read repo "$ccr_repo")" \
      || die_env "REST で対象 repository を確認できません" "GitHub の REST 権限と origin を確かめる"
  else
    TARGET_REPO_INFO="$(gh repo view --json nameWithOwner,url 2>/dev/null)" \
      || die_env "リポジトリ情報（owner/repo・URL）を取得できません" "gh repo view が通る cwd（origin が GitHub のリポジトリ）で再実行する"
  fi
  TARGET_REPO="$(printf '%s' "$TARGET_REPO_INFO" | jq -er '.nameWithOwner | select(type == "string" and test("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$"))')" \
    || die_env "リポジトリ名（owner/repo）を解決できません" "gh repo view --json nameWithOwner,url の応答を確かめて再実行する"
  TARGET_REPO_URL="$(printf '%s' "$TARGET_REPO_INFO" | jq -er --arg repo "$TARGET_REPO" '
    .url | select(type == "string")
    | select(test("^https?://[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?/"))
    | select(sub("^https?://[^/]+/"; "") == $repo)
  ')" || die_env "ホストを含むリポジトリ URL を解決できません。merge コマンドを生成しない" "gh repo view --json nameWithOwner,url が同一リポジトリの完全な URL を返す状態に直して再実行する（GH_HOST から補完しない）"
  echo "TARGET_REPO=${TARGET_REPO}"
  echo "MERGE_METHOD=${MERGE_METHOD}"

  # ── 1. 対象 Issue の検出（PR 本文からの抽出は機械で行う。目視で拾わない） ──
  local PR_BODY REFS_RAW CLOSES_RAW CLOSES_PROSE_RAW CLOSES_QUOTED_RAW API_CLOSES_TOKENS CLOSES_UNION CLOSES_TEXT_ONLY_PROSE CLOSES_TEXT_ONLY_QUOTED CLOSES_TEXT_ONLY REFS_ONLY EXTRACT_RC
  PR_BODY="$(printf '%s' "$PR_JSON" | jq -r '.body // ""')"
  local KEYWORD_LIST
  KEYWORD_LIST="$(FF_DEV_TOOLKIT_ROOT="$plugin_root" bash "$plugin_root/scripts/check-closing-keywords.sh" --list-keywords)" \
    || die_env "closing keyword 一覧を取得できません" "ff-dev-toolkit を再導入してから再実行する"
  API_CLOSES_TOKENS="$(printf '%s' "$PR_JSON" | jq -r '
    (.closingIssuesReferences // [])[]
    | (.url | sub("https://github.com/"; "") | sub("/issues/"; "#"))
  ')" || die_env "closingIssuesReferences を正規化できません" "gh pr view の応答を確かめる"
  ff_merge_issue_sets "$TARGET_REPO" "$PR_BODY" "$API_CLOSES_TOKENS" "$KEYWORD_LIST" \
    || die_env "Refs / Closes 参照の抽出に失敗しました" "判定helperとawk/sortの動作を確かめる"

  local tok closes_text_only_kind="none" closes_text_only_list
  while IFS= read -r tok; do [[ -n "$tok" ]] && printf 'CLOSES=%s\n' "$tok"; done <<<"$CLOSES_UNION"
  while IFS= read -r tok; do [[ -n "$tok" ]] && printf 'REFS=%s\n' "$tok"; done <<<"$REFS_ONLY"
  while IFS= read -r tok; do [[ -n "$tok" ]] && printf 'CLOSES_TEXT_ONLY=%s\n' "$tok"; done <<<"$CLOSES_TEXT_ONLY"
  if [[ -n "$CLOSES_TEXT_ONLY_PROSE" && -n "$CLOSES_TEXT_ONLY_QUOTED" ]]; then
    closes_text_only_kind="both"
  elif [[ -n "$CLOSES_TEXT_ONLY_PROSE" ]]; then
    closes_text_only_kind="prose"
  elif [[ -n "$CLOSES_TEXT_ONLY_QUOTED" ]]; then
    closes_text_only_kind="quoted"
  fi
  echo "CLOSES_TEXT_ONLY_KIND=${closes_text_only_kind}"
  if [[ -n "$CLOSES_TEXT_ONLY_QUOTED" && -z "$CLOSES_TEXT_ONLY_PROSE" ]]; then
    closes_text_only_list="$(printf '%s\n' "$CLOSES_TEXT_ONLY_QUOTED" | awk 'NF{s=s (c++ ? ", " : "") $0} END{print s}')"
    echo "ℹ️  PR 本文のコード span / コードブロック / HTML コメント内に closing keyword 付き参照があります（${closes_text_only_list}）。受け入れ条件の照合対象には含めません" >&2
  fi
  local api_close_count body_close_count auto_unreliable=0
  api_close_count="$(printf '%s\n' "${API_CLOSES_TOKENS}" | awk 'NF{c++} END{print c+0}')"
  body_close_count="$(printf '%s\n' "${CLOSES_RAW}" | awk 'NF{c++} END{print c+0}')"
  if [[ "$api_close_count" -eq 0 && "$body_close_count" -gt 0 ]]; then auto_unreliable=1; fi
  echo "AUTO_CLOSE_UNRELIABLE=${auto_unreliable}"
  # 両群とも空のとき: まず散文/blockquote の意図しない closing keyword 参照（owner/repo#N を含む）を
  # 専用案内で止める。それ以外は引用内の closing keyword 付き参照だけを除外して
  # 本文（コード表記の単独 #N を含む）・タイトル・コミット件名から書き忘れ候補を探す。
  if [[ -z "$CLOSES_UNION" && -z "$REFS_ONLY" ]]; then
    if [[ -n "$CLOSES_TEXT_ONLY_PROSE" ]]; then
      local empty_prose_list
      empty_prose_list="$(printf '%s\n' "$CLOSES_TEXT_ONLY_PROSE" | awk 'NF{s=s (c++ ? ", " : "") $0} END{print s}')"
      echo "PRECHECK=blocked"
      die_stop "PR 本文の散文・引用ブロック内に意図しない closing keyword 付き参照（${empty_prose_list}）があります（CLOSES_TEXT_ONLY= / CLOSES_TEXT_ONLY_KIND=${closes_text_only_kind}）" \
        "閉じる意図が無い参照なら closing keyword を外すか Refs 形式に直し、閉じる対象なら独立行の 'Closes #N' へ移してから finish.sh precheck を再実行する"
    fi
    local unq_file issue_ref_hints jq_rc=0
    unq_file="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
    if ! ff_merge_strip_quoted "$PR_BODY" "$KEYWORD_LIST" >"$unq_file"; then
      rm -f "$unq_file"
      die_env "PR 本文から引用内の closing keyword 参照を除外できません" "判定helperとawkの動作を確かめる"
    fi
    issue_ref_hints="$(jq -er --rawfile body_unquoted "$unq_file" '
      if (.title | type) != "string" or (.body | type) != "string" or (.commits | type) != "array"
        or any(.commits[]; (.messageHeadline | type) != "string")
      then error("invalid title, body or commits[].messageHeadline")
      else
        [(.title, $body_unquoted, .commits[].messageHeadline)
          # 宣言の区切りやコード表記が伴う数字色だけを除外する。散文の行末は CSS の証拠にしない。
          | gsub("(?i)\\b(?:[a-z-]*color|background|fill|stroke)[ \\t]*:[ \\t]*#(?:[0-9]{8}|[0-9]{6}|[0-9]{4}|[0-9]{3})(?=[ \\t]*[;}\\x60])"; " ")
          | scan("(?<![A-Za-z0-9_/#])#[1-9][0-9]*(?![A-Za-z0-9_])")]
        | unique | join(", ")
      end
    ' <<<"$PR_JSON")" || jq_rc=$?
    rm -f "$unq_file"
    [ "$jq_rc" -eq 0 ] || die_env "PR 本文・タイトル・コミット件名の Issue 参照を確認できません" "gh pr view ${PR_NUMBER} --json title,body,commits または --github-input の入力を確かめて再実行する"
    if [[ -n "$issue_ref_hints" ]]; then
      local example_ref="$issue_ref_hints"
      [[ "$issue_ref_hints" != *,* ]] || example_ref='#N'
      echo "PRECHECK=blocked"
      printf '❌ PR に Issue 番号の候補があります（%s）が、Closes 群・Refs 群とも空です。対象を確認し、PR 本文に Refs %s または Closes %s の行を追記してから precheck を再実行してください。\n' \
        "$issue_ref_hints" "$example_ref" "$example_ref" >&2
      return 1
    fi
    if [[ -n "$ccr_repo" ]]; then
      ccr_precheck_threads "$ccr_repo" "$PR_NUMBER"
    fi
    echo "PRECHECK=no-target"
    echo "ℹ️  参照から検出できる対象 Issue がありません（Closes 群・Refs 群とも空）。checks の待機・鮮度照合・merge コマンド生成は行いません" >&2
    return 0
  fi

  # 関係の分類（鮮度・コミット数）に使う ref を取り込む。失敗しても止めない — 鮮度照合側の
  # --fetch が同じことを試み、取れなければ RELATION=unknown として報告へ出る
  local fetched=1
  git fetch -q origin "+refs/heads/${base_ref}:refs/remotes/origin/${base_ref}" "+refs/heads/${head_ref}:refs/remotes/origin/${head_ref}" >/dev/null 2>&1 \
    || { fetched=0; echo "⚠️  origin から ${base_ref} / ${head_ref} を取り込めませんでした（関係の分類が unknown になりえます）" >&2; }

  # ── 1b. PR のコミット一覧（完了報告の「主要コミット」欄へ貼る。hash を記憶から書かせない） ──
  # 正本は手元の git log（base..head の実コミット。件名は %s）。git の結果を正本にしない回
  # （先端 OID が空 = 右辺が手元 HEAD に化ける / fetch 失敗 = 古い base で余分なコミットを含みうる /
  # git log の失敗・0 件）は API の commits で代替し、git log と同じ新しい順へ並べ替える。
  # 出所は PR_COMMITS_SOURCE で名指しし、理由は stderr へ出す（空のまま黙って通さない）
  local pr_commits_out="" pr_commits_source="git" pr_commits_why="" c_line jq_err
  if [[ -z "$head_oid" ]]; then
    pr_commits_why="PR の先端 OID（headRefOid）が空である"
  elif [[ "$fetched" -ne 1 ]]; then
    pr_commits_why="origin から ${base_ref} / ${head_ref} を取り込めず、手元の base が古い可能性がある"
  elif ! pr_commits_out="$(git log --format='%h %s' "origin/${base_ref}..${head_oid}" 2>/dev/null)"; then
    pr_commits_why="git log origin/${base_ref}..${head_oid} を手元で解決できない"
  elif [[ -z "$pr_commits_out" ]]; then
    pr_commits_why="git log origin/${base_ref}..${head_oid} が 0 件である"
  fi
  if [[ -n "$pr_commits_why" ]]; then
    pr_commits_source="api"
    jq_err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
    pr_commits_out="$(printf '%s' "$PR_JSON" | jq -r '(.commits // []) | reverse | .[] | (.oid[0:7] + " " + .messageHeadline)' 2>"$jq_err")" \
      || { echo "⚠️  API の commits を読めません（jq: $(cat "$jq_err")）" >&2; pr_commits_out=""; }
    rm -f "$jq_err"
    if [[ -n "$pr_commits_out" ]]; then
      echo "⚠️  ${pr_commits_why}ため、PR_COMMITS は API の commits から出します（件数は API の上限で切り詰められうる）" >&2
    else
      pr_commits_source="unavailable"
      echo "⚠️  ${pr_commits_why}うえ、API の commits も空のため PR_COMMITS を出せません" >&2
    fi
  fi
  echo "PR_COMMITS_SOURCE=${pr_commits_source}"
  while IFS= read -r c_line; do [[ -n "$c_line" ]] && printf 'PR_COMMITS=%s\n' "$c_line"; done <<<"$pr_commits_out"

  # ── 1c. 同じ Issue を参照する別の open PR の一覧出力（マージ前の衝突・一本化確認用） ──
  ff_precheck_other_open_prs "$PR_NUMBER" "$TARGET_REPO" "$CLOSES_UNION" "$REFS_ONLY" "$TARGET_REPO_URL"

  # ── 2. closing keyword 抵触検査（Refs 群があるときだけ） ──
  local GUARD="$plugin_root/scripts/check-closing-keywords.sh"
  local refs_args=() closes_args=() keyword_gate="none" message_gate="not-required" message_source="explicit" blocked_reason="" blocked_next=""
  while IFS= read -r tok; do [[ -n "$tok" ]] && refs_args+=(--refs-issue "$tok"); done <<<"$REFS_ONLY"
  while IFS= read -r tok; do [[ -n "$tok" ]] && closes_args+=(--closes-issue "$tok"); done <<<"$CLOSES_UNION"
  if [[ ${#refs_args[@]} -gt 0 ]]; then
    local SURFACE GATE_OUT gate_status expected_commits actual_commits NON_TITLE_CONFLICTS
    SURFACE="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
    # パイプで直結すると上流の失敗が最終段の終了コードに隠れる（jq は部分出力してから死ぬ）。
    # いったん実体化して確定させる。
    printf '%s' "$PR_JSON" | jq -r '
      ("title\t" + .title),
      ((.commits // [])[] | ("commit:" + .oid[0:7] + "\t" + .messageHeadline)),
      ((.commits // [])[] | select(.messageBody != "")
        | "commit-body:" + .oid[0:7] + "\t" + (.messageBody | gsub("\n"; " ")))
    ' >"$SURFACE" || { rm -f "$SURFACE"; die_env "検査面（PR タイトル + コミット）を組み立てられません" "gh pr view ${PR_NUMBER} --json title,commits の出力を確かめる"; }
    # 取得したコミット数がブランチの実コミット数と一致することを確認する
    # （API 側で切り詰められると、落ちた側の `fix: #N` は検査されないまま緑になる）
    actual_commits="$(printf '%s' "$PR_JSON" | jq -r '(.commits // []) | length')"
    expected_commits="$(git rev-list --count "origin/${base_ref}..${head_oid}" 2>/dev/null)" \
      || { rm -f "$SURFACE"; die_env "コミット数を照合できません（origin/${base_ref}..${head_oid} を手元で解決できない）" "次を実行してから再実行する: $(ff_shell_argv git fetch origin "$base_ref" "$head_ref")"; }
    [[ "$expected_commits" -eq "$actual_commits" ]] \
      || { rm -f "$SURFACE"; die_env "コミット取得が切り詰められています（期待 ${expected_commits} / 取得 ${actual_commits}）" "PR のコミット数を減らす（squash）か、gh の版を上げてから再実行する"; }
    GATE_OUT="$(mktemp)" || { rm -f "$SURFACE"; die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"; }
    assert_bundled_shebang_lf "${GUARD}"
      FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${GUARD}" --repo "${TARGET_REPO}" "${refs_args[@]}" ${closes_args[@]+"${closes_args[@]}"} <"${SURFACE}" >"${GATE_OUT}"
    gate_status=$?
      rm -f "$SURFACE"
    awk -F'\t' '
      $1 == "INSPECTED" { print "KEYWORD_INSPECTED=" $2; next }
      $1 == "CONFLICT" { print "KEYWORD_CONFLICT=" $2 "\t" $3 "\t" $4; next }
      $1 == "SUGGEST" { print "KEYWORD_SUGGEST=" $2 "\t" $3 "\t" $4; next }
    ' "$GATE_OUT"
    NON_TITLE_CONFLICTS="$(awk -F'\t' '$1 == "CONFLICT" && $2 != "title" { count++ } END { print count + 0 }' "$GATE_OUT")"
    rm -f "$GATE_OUT"
    case "$gate_status" in
      0) keyword_gate="ok" ;;
      1)
        if [[ "$NON_TITLE_CONFLICTS" -eq 0 ]]; then
          keyword_gate="conflict-title"
          blocked_reason="PR タイトルが Refs 運用の Issue を閉じる（改題で消せる抵触）"
          blocked_next="gh pr edit ${PR_NUMBER} --title '<Issue 参照を含まない件名>' で改題してから finish.sh precheck を再実行する"
        else
          # コミットの件名・本文は書き換えられない。squash では 2b に渡すメッセージ（明示した --subject / --body、
          # または下の 2a' の既定値）だけが解消手段
          keyword_gate="conflict-commit"
          if [[ "$MERGE_METHOD" == "merge" ]]; then
            # merge commit 方式は各コミットをそのまま base へ載せる。merge commit のメッセージを
            # どう明示してもコミットの closing keyword は残るので、2b では解消できない
            blocked_reason="merge commit 方式（--merge-method merge）ではコミットがそのまま base へ載り、コミットの closing keyword が Refs 運用の Issue を閉じる（--subject / --body では解消できない）"
            blocked_next="--merge-method を外して squash で finish.sh precheck を再実行するか、Issue 参照を含まないコミットへ積み直す"
          fi
        fi ;;
      *) die_env "closing keyword 抵触検査が成立していません（status=${gate_status}）" "scripts/check-closing-keywords.sh を直接実行して原因を確かめる（抵触なしとして扱わない）" ;;
    esac
    echo "KEYWORD_GATE=${keyword_gate}"
    # 2a'. 既定値の組み立て（Issue `#3225`）。本文の Issue 参照が Refs だけ（Closes 群も散文の closing keyword も空）、
    # squash、コミット由来の抵触（conflict-commit）、--subject / --body 未指定がすべて揃う回だけ、
    # 件名 = PR タイトル + ` (#<PR番号>)`、本文 = PR 本文の可視行（引用領域を除く）のうち Refs 参照を含む行、
    # を組み立てて下の 2b へ回す。2b の検査はそのまま当てる（既定値が抵触すれば従来どおり止める）。
    # conflict-title（改題で消せる）・Closes 併用・merge commit 方式・ok（抵触なし）は従来どおり明示を求める
    if [[ "$have_subject" -eq 0 && "$keyword_gate" == "conflict-commit" && "$MERGE_METHOD" == "squash" \
      && -z "$CLOSES_UNION" && -z "$CLOSES_TEXT_ONLY_PROSE" ]]; then
      local default_visible default_body_lines
      # helper の失敗は「組み立てる値が無い」と区別し、1 か所目（参照行の書き忘れ判定）と同じく rc 2 で止める
      default_visible="$(ff_merge_strip_quoted "$PR_BODY")" \
        || die_env "PR 本文から引用領域を除いた可視行を取り出せません（既定の本文を組み立てられない）" "判定helperとawkの動作を確かめるか、--subject / --body を明示して再実行する"
      # Refs 参照の綴りは ff_merge_refs_tokens（merge-message.sh）と同じ正規表現で拾う
      default_body_lines="$(printf '%s\n' "$default_visible" | LC_ALL=C awk '
        /(^|[^A-Za-z])[Rr][Ee][Ff][Ss]?[ \t:]*([A-Za-z0-9._-]+\/[A-Za-z0-9._-]+)?#[0-9]+/ {
          line = $(0); sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line); print line
        }')" || die_env "既定の本文（Refs 行）を抜き出せません" "awk の動作を確かめるか、--subject / --body を明示して再実行する"
      if [[ -z "$pr_title" || -z "$default_body_lines" ]]; then
        # 組み立てる値が無い回は既定値へ倒さず、下の 2b で従来どおり明示を求める（理由は 1 行で名指しする）
        echo "ℹ️  既定値を組み立てられません（$([[ -z "$pr_title" ]] && echo 'PR タイトルが空' || echo 'PR 本文に Refs 行が無い')）。--subject / --body を明示してください" >&2
      else
        MERGE_SUBJECT="${pr_title} (#${PR_NUMBER})"
        MERGE_BODY="$default_body_lines"
        have_subject=1
        have_body=1
        echo "MERGE_MESSAGE_SOURCE=default"
        message_source="default"
        echo "ℹ️  --subject / --body を省略したため、既定値（件名 = PR タイトル + (#${PR_NUMBER})、本文 = PR 本文の Refs 行）を組み立てて検査しました" >&2
      fi
    fi
    # 2b. 実際に渡すマージメッセージ（squash / merge commit）の検査（これがマージの条件）。Refs 運用では両方を渡すのが既定
    # （明示した --subject / --body、または上の 2a' の既定値）
    if [[ "$have_subject" -eq 1 ]]; then
      assert_bundled_shebang_lf "${GUARD}"
          { ff_merge_surface merge-subject "$MERGE_SUBJECT"; ff_merge_surface merge-body "$MERGE_BODY"; } \
        | FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${GUARD}" --repo "${TARGET_REPO}" "${refs_args[@]}" ${closes_args[@]+"${closes_args[@]}"} >/dev/null
      gate_status=$?
          case "$gate_status" in
        0) message_gate="ok" ;;
        1) message_gate="conflict"
           if [[ "$message_source" == "default" ]]; then
             [[ -n "$blocked_reason" ]] || { blocked_reason="既定の ${MERGE_METHOD} メッセージ（PR タイトル + (#${PR_NUMBER}) / 本文の Refs 行）が Refs 運用の Issue を閉じる"; blocked_next="Issue 参照を含まない件名と本文を --subject / --body で明示して finish.sh precheck を再実行する（PR タイトルが抵触するなら改題でもよい）"; }
           else
             [[ -n "$blocked_reason" ]] || { blocked_reason="実際に渡す ${MERGE_METHOD} メッセージ（--subject / --body）が Refs 運用の Issue を閉じる"; blocked_next="件名・本文から Issue 参照を外して finish.sh precheck を再実行する"; }
           fi ;;
        *) die_env "${MERGE_METHOD} メッセージの抵触検査が成立していません（status=${gate_status}）" "scripts/check-closing-keywords.sh を直接実行して原因を確かめる" ;;
      esac
    else
      message_gate="required"
      local required_why="squash メッセージの供給源がリポジトリ設定へ戻り、コミットの fix: #N で閉じうる"
      [[ "$MERGE_METHOD" == "merge" ]] && required_why="merge commit の件名・本文がリポジトリ設定の既定（PR タイトル・本文）へ戻り、Issue 参照を含みうる"
      [[ -n "$blocked_reason" ]] || { blocked_reason="Refs 運用の Issue があるのに --subject / --body が無い（${required_why}）"; blocked_next="finish.sh precheck ${PR_NUMBER} --subject '<件名>' --body '<本文>' で実際に渡す文字列を検査する"; }
    fi
  else
    echo "KEYWORD_GATE=none"
  fi
  echo "MERGE_MESSAGE_GATE=${message_gate}"

  # Closes 対象の本文に未チェックの受け入れ条件が残る回は、先着の停止理由を上書きせず併記する。
  # 取得失敗は 0 件と読まず rc 2。ack は対象 Issue ごとに残り、未チェック行は隠さない。
  local ack_norm="" raw ack_tok tok issue_body_file body line issue_unchecked=0 unacked=0 ac_count=0 effort_missing_toks="" effort_missing_count=0 effort_rc=0
  if [[ ${#ACK_RAW[@]} -gt 0 ]]; then
    for raw in "${ACK_RAW[@]}"; do
      ack_tok="$(ff_precheck_normalize_ack "$raw")" || die_env "--ack-unchecked の値が owner/repo#N ではありません: ${raw}" "owner/repo#N、#N、または Issue の URL を渡して再実行する"
      ack_norm="${ack_norm}${ack_tok}"$'\n'
      printf 'AC_ACKED=%s\n' "$ack_tok"
    done
  fi
  ff_precheck_post_merge_prepare "$PR_JSON" "$base_ref" "$head_oid"
  if [[ -n "$CLOSES_UNION" ]]; then
    while IFS= read -r tok; do
      [[ -n "$tok" ]] || continue
      issue_body_file="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
      ff_precheck_fetch_issue_body "$tok" >"$issue_body_file" \
        || die_env "Issue ${tok} の本文を取得できません。取得失敗を未チェック 0 件とは読まない" "gh issue view が通る状態で finish.sh precheck を再実行する"
      body="$(cat "$issue_body_file")"
      rm -f "$issue_body_file"
      effort_rc=0
      printf '%s\n' "$body" | ff_precheck_effort_actual_missing || effort_rc=$?
      case "$effort_rc" in
        0) effort_missing_toks="${effort_missing_toks}${tok}"$'\n' ;;
        1) ;;
        *) die_env "Issue ${tok} の effort_ai_actual 判定に失敗しました（rc=${effort_rc}）" "awk が通る状態で finish.sh precheck を再実行する" ;;
      esac
      issue_unchecked=0
      while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        printf 'AC_UNCHECKED=%s\t%s\n' "$tok" "$line"
        ac_count=$((ac_count + 1))
        issue_unchecked=1
      done < <(printf '%s\n' "$body" | ff_precheck_unchecked_lines)
      if [[ "$issue_unchecked" -eq 1 ]] && ! printf '%s\n' "$ack_norm" | ff_precheck_ack_has "$tok"; then
        unacked=1
      fi
      if [[ "$pm_path_hit" -eq 1 ]]; then
        ff_precheck_post_merge_scan_issue "$tok" "$body" "$PR_NUMBER"
        if [[ "$pm_issue_hit" -eq 1 ]] && ! printf '%s\n' "$pm_ack_norm" | ff_precheck_ack_has "$tok"; then
          pm_unacked=1
        fi
      fi
    done <<<"$CLOSES_UNION"
    echo "AC_UNCHECKED_COUNT=${ac_count}"
    while IFS= read -r tok; do
      [[ -n "$tok" ]] || continue
      printf 'EFFORT_ACTUAL_MISSING=%s\n' "$tok"
      effort_missing_count=$((effort_missing_count + 1))
    done <<<"${effort_missing_toks}"
    echo "EFFORT_ACTUAL_MISSING_COUNT=${effort_missing_count}"
    if [[ "$unacked" -eq 1 ]]; then
      local ac_reason ac_next
      if [[ "$effort_missing_count" -gt 0 ]]; then
        ac_reason="Closes 対象の Issue 本文に未チェックの受け入れ条件が残っています（AC_UNCHECKED=）。あわせて effort_ai_actual が未記入です（EFFORT_ACTUAL_MISSING=）"
        ac_next="各対象 Issue につき未チェックと effort_ai_actual を 1 回の本文編集でまとめ、全対象を直してから finish.sh precheck を再実行する。マージ後にしか測れない項目は本文を Refs に変えて手順 1 から再実行する。対象外として残す項目は理由を本文に書き、--ack-unchecked <owner/repo#N> を付けて再実行する"
      else
        ac_reason="Closes 対象の Issue 本文に未チェックの受け入れ条件が残っています（AC_UNCHECKED=）"
        ac_next="未チェックを確認してチェックしてから finish.sh precheck を再実行する。マージ後にしか測れない項目は本文を Refs に変えて手順 1 から再実行する。対象外として残す項目は理由を本文に書き、--ack-unchecked <owner/repo#N> を付けて再実行する"
      fi
      if [[ -z "$blocked_reason" ]]; then
        blocked_reason="$ac_reason"
        blocked_next="$ac_next"
      else
        blocked_reason="${blocked_reason}／さらに${ac_reason}"
        blocked_next="${blocked_next}。あわせて${ac_next}"
      fi
    fi
  fi
  ff_precheck_refs_effort_report
  if [[ -n "$CLOSES_TEXT_ONLY_PROSE" ]]; then
    local prose_list prose_reason prose_next
    prose_list="$(printf '%s\n' "$CLOSES_TEXT_ONLY_PROSE" | awk 'NF{s=s (c++ ? ", " : "") $0} END{print s}')"
    prose_reason="PR 本文の散文・引用ブロック内に意図しない closing keyword 付き参照（${prose_list}）があります（CLOSES_TEXT_ONLY= / CLOSES_TEXT_ONLY_KIND=${closes_text_only_kind}）"
    prose_next="閉じる意図が無い参照なら closing keyword を外すか Refs 形式に直し、閉じる対象なら独立行の 'Closes #N' へ移してから finish.sh precheck を再実行する"
    if [[ -z "$blocked_reason" ]]; then
      blocked_reason="$prose_reason"
      blocked_next="$prose_next"
    else
      blocked_reason="${blocked_reason}／さらに${prose_reason}"
      blocked_next="${blocked_next}。あわせて${prose_next}"
    fi
  fi
  ff_precheck_post_merge_verdict
  ff_precheck_security_record "$PR_JSON" "$base_ref" "$head_oid" "$PR_BODY"
  ff_precheck_cross_model_reprobe "$PR_JSON" "$base_ref" "$head_oid" "$PR_BODY" "$head_ref"

  # ── 3. 工数の実測（Closes 群と Refs 群の同一リポジトリ Issue） ──
  local change_class repo_l measured_on=""
  ff_precheck_change_class
  repo_l="$(printf '%s' "$TARGET_REPO" | tr '[:upper:]' '[:lower:]')"
  # 実測はブランチの Issue 番号をキーに 1 本だけ記録される。同じ PR が閉じる他の Issue（bundle の
  # 子など）を読むと必ず (unmeasured) になり、未計測の KPI へ混ざるので、計上先の番号を出す。
  # ブランチの Issue が Closes に無い回は計上先の本文が書き戻されず記録が消えるので、従来どおり読む。
  assert_bundled_shebang_lf "$plugin_root/scripts/lib/branch-issue.sh"
  # shellcheck source=branch-issue.sh
  . "$plugin_root/scripts/lib/branch-issue.sh" \
    || die_env "ブランチ名の解析を読み込めません" "ff-dev-toolkit を再導入してから skill を呼び直す"
  ff_branch_issue_parse "$head_ref"
  case $'\n'"$CLOSES_UNION"$'\n' in
    *$'\n'"${repo_l}#${_branch_issue_value}"$'\n'*) [[ -z "$_branch_issue_value" ]] || measured_on="$_branch_issue_value" ;;
  esac
  while IFS= read -r tok; do
    [[ -n "$tok" ]] || continue
    ff_precheck_emit_effort "$tok" "$measured_on"
  done <<<"$CLOSES_UNION"
  # Refs 群（open のまま残す Issue）にも同じ行を出す（Issue `#3424`）。計上先はブランチの Issue が
  # Refs の対象にある回も指す（継続報告で本文が書き戻される）。Closes 群の行はこの追加で変えない。
  local refs_effort_toks="" refs_measured_on="$measured_on"
  ff_precheck_refs_effort_collect "$repo_l"
  if [[ -z "$refs_measured_on" && -n "$_branch_issue_value" ]]; then
    case $'\n'"$refs_effort_toks" in
      *$'\n'"${repo_l}#${_branch_issue_value}"$'\n'*) refs_measured_on="$_branch_issue_value" ;;
    esac
  fi
  while IFS= read -r tok; do
    [[ -n "$tok" ]] || continue
    ff_precheck_emit_effort "$tok" "$refs_measured_on"
  done <<<"$refs_effort_toks"

  # ── 4. checks の有無で分岐する（待つか、ローカルゲートを根拠にするか） ──
  # PR トリガーの CI を持たないリポジトリでは `gh pr checks --watch` が `no checks reported` で
  # 即終了する。これを CI 通過と早合点しない。既定は PR トリガーの CI がある形で、checks の
  # 完了と成功がマージの根拠になる。取得失敗は「checks 無し」へ倒さず検査不成立。
  local rollup_count checks="none" checks_report checks_out
  rollup_count="$(printf '%s' "$PR_JSON" | jq -r '(.statusCheckRollup // []) | length')"
  if [[ "$rollup_count" == "0" ]]; then
    checks_report="この PR に登録された checks は無い。マージ可否はローカル全件ゲート + 鮮度照合で判定する"
  else
    # watch の非 0 は通信エラーでも起きる。API 到達可否ではなく checks の実値で判定する。
    # 未完了または取得不能が続いても無限に待たない。再待機は --watch 自身が行う。
    local check_attempt=0 max_check_attempts=3 check_json check_total check_failed check_pending
    while (( check_attempt < max_check_attempts )); do
      check_attempt=$((check_attempt + 1))
      if [[ -z "$github_input" && -z "$ccr_repo" ]] && checks_out="$(gh pr checks "${PR_NUMBER}" --watch --fail-fast 2>&1)"; then
        checks="passed"
        checks_report="全 checks の完了と成功を確認済み（${rollup_count} 件）"
        break
      fi
      if [[ -n "$github_input" ]]; then
        jq -n --arg repository "$github_repository" --argjson pr "$PR_NUMBER" '{repository:$repository,pr:$pr}' >"$github_tmp/scope.json" || exit 2
        jq -n --argjson attempt "$check_attempt" '{attempt:$attempt}' >"$github_tmp/check-position.json" || exit 2
        github_file_read "$github_input" finish.precheck.checks-retry "$github_tmp/scope.json" checks-retry "$github_tmp/check-position.json" >"$github_tmp/checks.json" || exit 2
        finish_file_require "$github_tmp/checks.json" finish.precheck.checks-retry '(.statusCheckRollup | type == "array") and all(.statusCheckRollup[]; ((.conclusion | type == "string") or (.state | type == "string")))' statusCheckRollup || exit 2
        check_json="$(cat "$github_tmp/checks.json")"
      elif [[ -n "$ccr_repo" ]]; then
        if (( check_attempt > 1 )); then sleep 2; fi
        check_json="$(ccr_rest_read checks "$ccr_repo" "$head_oid")" \
          || die_env "REST で PR #${PR_NUMBER} の checks を確認できません" "対象 SHA の GitHub checks と REST 権限を確かめる"
      else
        printf '%s\n' "${checks_out}" >&2
        if ! check_json="$(gh pr view "${PR_NUMBER}" --json statusCheckRollup 2>&1)" \
          || ! printf '%s' "$check_json" | jq -e '(.statusCheckRollup | type) == "array"' >/dev/null 2>&1; then
          continue
        fi
      fi
      check_total="$(printf '%s' "$check_json" | jq -r '.statusCheckRollup | length')"
      check_failed="$(printf '%s' "$check_json" | jq -r '[.statusCheckRollup[] | select((.conclusion // .state // "" | ascii_upcase) as $s | ["FAILURE","ERROR","TIMED_OUT","ACTION_REQUIRED","STARTUP_FAILURE","CANCELLED","STALE"] | index($s)) | (.name // .context // "(名称不明)")] | join(", ")')"
      if [[ -n "$check_failed" ]]; then
        echo "CHECKS=failed"
        die_stop "失敗した check: ${check_failed}" "赤い check を直して push し、finish.sh precheck を再実行する（マージへ進まない）"
      fi
      check_pending="$(printf '%s' "$check_json" | jq -r '[.statusCheckRollup[] | select((.conclusion // .state // "" | ascii_upcase) as $s | ["SUCCESS","NEUTRAL","SKIPPED"] | index($s) | not)] | length')"
      if (( check_total > 0 && check_pending == 0 )); then
        checks="passed"
        checks_report="全 checks の完了と成功を確認済み（${check_total} 件）"
        break
      fi
    done
    if [[ "$checks" != "passed" ]]; then
      echo "CHECKS=unavailable"
      die_env "checks の成否は未確定（watch / checks 再取得が ${max_check_attempts} 回で完了せず）" "ネットワーク・認証と GitHub 上の checks の状態を確認してから finish.sh precheck を再実行する（check の失敗として扱わない）"
    fi
  fi
  echo "CHECKS=${checks}"
  echo "CHECKS_REPORT=${checks_report}"

  if [[ -n "$ccr_repo" ]]; then
    ccr_precheck_threads "$ccr_repo" "$PR_NUMBER" initial
  else
    # ── 4b. 返信の無いレビュースレッド（自動レビュー bot の inline を含む） ──
    # /multi-review → /close-issue → merge のチェーンは PR に付いた bot の inline コメントをどこでも
    # 読まない。bot は push の十数分後にレビューを付けるため、マージ直前のここで 1 回だけ全件読む
    # （早すぎる確認の 0 件を「指摘なし」と読まない）。時点検査なので、この読み取りの後に届いた
    # レビューは次の precheck まで見えない — レビューの「完了」を告げる汎用の信号は無く、待つ
    # 機構は置かない（設計上の受容。references/merge-gate.md 2c）。判定は「返信があるか」だけで
    # 内容は見ない。取得失敗・解釈不能はスレッド 0 件へ倒さず検査不成立（未返信の有無は未確定）。
    local rt_query rt_json rt_err rt_after="" rt_page=0 rt_nodes="[]" rt_author="" rt_next rt_total rt_lines rt_unanswered rt_line
    rt_query='query($owner: String!, $name: String!, $number: Int!, $after: String) {
      repository(owner: $owner, name: $name) { pullRequest(number: $number) {
        author { login }
        reviewThreads(first: 100, after: $after) {
          pageInfo { hasNextPage endCursor }
          nodes { id isResolved isOutdated
            comments(first: 100) { totalCount nodes { author { login } body path line originalLine } } } } } } }'
    rt_err="$(mktemp)" || die_env "一時ファイルを作れません" "TMPDIR を書ける場所へ向けて再実行する"
    while :; do
      rt_page=$((rt_page + 1))
      [[ "$rt_page" -le 50 ]] || { rm -f "$rt_err"; echo "REVIEW_THREADS_SOURCE=unavailable"; die_env "レビュースレッドのページ送りが 50 ページを超えました（PR #${PR_NUMBER}）" "スレッドを resolve して減らすか PR を分割してから finish.sh precheck を再実行する（0 件として扱わない）"; }
      # JSON は stdout だけで受ける（stderr を混ぜると gh の警告で jq の型検査が落ち「解釈不能」に化ける）
      if [[ -n "$github_input" ]]; then
        jq -n --arg repository "$github_repository" --argjson pr "$PR_NUMBER" '{repository:$repository,pr:$pr,first:100,comments_first:100}' >"$github_tmp/scope.json" || exit 2
        if [[ -n "$rt_after" ]]; then jq -n --arg cursor "$rt_after" '{cursor:$cursor}' >"$github_tmp/thread-position.json"; else printf '{}\n' >"$github_tmp/thread-position.json"; fi
        github_file_read "$github_input" finish.precheck.threads "$github_tmp/scope.json" after-checks "$github_tmp/thread-position.json" >"$github_tmp/threads.json" || exit 2
        finish_file_require "$github_tmp/threads.json" finish.precheck.threads '
          def actor: . == null or (type == "object" and has("login") and (.login | type == "string"));
          .data.repository.pullRequest as $p | ($p | has("author")) and ($p.author | actor) and
          ($p.reviewThreads.nodes | type == "array") and
          ($p.reviewThreads.pageInfo.hasNextPage | type == "boolean") and
          ($p.reviewThreads.pageInfo | has("endCursor")) and
          ($p.reviewThreads.pageInfo.endCursor == null or ($p.reviewThreads.pageInfo.endCursor | type == "string")) and
          (if $p.reviewThreads.pageInfo.hasNextPage then ($p.reviewThreads.pageInfo.endCursor | type == "string" and length > 0) else true end) and
          all($p.reviewThreads.nodes[]; (.id | type == "string") and (.isResolved | type == "boolean") and (.isOutdated | type == "boolean") and
            (.comments.totalCount | type == "number" and . >= 0) and (.comments.nodes | type == "array") and
            all(.comments.nodes[]; has("author") and (.author | actor) and (.body | type == "string") and
              has("path") and (.path == null or (.path | type == "string")) and
              has("line") and (.line == null or (.line | type == "number")) and
              has("originalLine") and (.originalLine == null or (.originalLine | type == "number"))))
        ' author/reviewThreads.nodes/id/isResolved/isOutdated/comments.totalCount/comments.nodes.author/body/path/line/originalLine/pageInfo/endCursor/cursor || exit 2
        rt_json="$(cat "$github_tmp/threads.json")"
      elif [[ -n "$rt_after" ]]; then
        rt_json="$(gh api graphql -f query="$rt_query" -f owner="${TARGET_REPO%%/*}" -f name="${TARGET_REPO#*/}" -F number="$PR_NUMBER" -f after="$rt_after" 2>"$rt_err")"
      else
        rt_json="$(gh api graphql -f query="$rt_query" -f owner="${TARGET_REPO%%/*}" -f name="${TARGET_REPO#*/}" -F number="$PR_NUMBER" 2>"$rt_err")"
      fi \
        || { echo "REVIEW_THREADS_SOURCE=unavailable"; local rt_e; rt_e="$(cat "$rt_err")"; rm -f "$rt_err"; die_env "レビュースレッドを取得できません（gh api graphql: ${rt_e:-（stderr なし）}）。未返信の有無は未確定" "gh auth status で認証・到達を確かめて finish.sh precheck を再実行する（スレッド 0 件として扱わない）"; }
      printf '%s' "$rt_json" | jq -e '.data.repository.pullRequest.reviewThreads.nodes | type == "array"' >/dev/null 2>&1 \
        || { echo "REVIEW_THREADS_SOURCE=unavailable"; rm -f "$rt_err"; die_env "レビュースレッドの応答を解釈できません（reviewThreads.nodes が配列でない。応答の先頭: $(printf '%s' "$rt_json" | head -c 200 | tr '\n' ' ')）" "gh api graphql の応答（PR #${PR_NUMBER}）を確かめて finish.sh precheck を再実行する（スレッド 0 件として扱わない）"; }
      [[ -n "$rt_author" ]] || rt_author="$(printf '%s' "$rt_json" | jq -r '.data.repository.pullRequest.author.login // ""')"
      # 畳み込んだ配列は標準入力で渡す。jq の引数（--argjson）に載せると、スレッドの本文が積もった配列が
      # Linux の引数 1 つの上限（128KB）や Windows のコマンドライン全体の上限（約 32KB。Git Bash から起動する
      # jq では UTF-8 のバイト数で効く）を超え、jq が起動できずに判定不能へ倒れる（Issue `#2029`）
      rt_nodes="$(printf '%s\n%s\n' "$rt_nodes" "$rt_json" \
        | jq -cs 'if length == 2 and (.[0] | type == "array") then .[0] + .[1].data.repository.pullRequest.reviewThreads.nodes
                  else error("unexpected review thread pages") end')" \
        || { rm -f "$rt_err"; die_env "レビュースレッドを畳み込めません（jq）" "gh api graphql の応答（PR #${PR_NUMBER}）を確かめて finish.sh precheck を再実行する"; }
      # hasNextPage は true / false 以外（欠落・null）を「次ページ無し」へ倒さない（101 件目以降の未返信が消える）
      rt_next="$(printf '%s' "$rt_json" | jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage | if type == "boolean" then tostring else "invalid" end')"
      case "$rt_next" in
        false) break ;;
        true) : ;;
        *) rm -f "$rt_err"; echo "REVIEW_THREADS_SOURCE=unavailable"; die_env "レビュースレッドの pageInfo.hasNextPage を読めません（PR #${PR_NUMBER}）" "gh api graphql の応答を確かめて finish.sh precheck を再実行する（0 件として扱わない）" ;;
      esac
      rt_after="$(printf '%s' "$rt_json" | jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.endCursor // ""')"
      [[ -n "$rt_after" ]] || { rm -f "$rt_err"; echo "REVIEW_THREADS_SOURCE=unavailable"; die_env "レビュースレッドの次ページの cursor が空です（PR #${PR_NUMBER}）" "gh api graphql の応答を確かめて finish.sh precheck を再実行する（0 件として扱わない）"; }
    done
    rm -f "$rt_err"
    rt_total="$(printf '%s' "$rt_nodes" | jq 'length')"
    # 未返信 = 未 resolve で、起点の author 以外の投稿が 1 件も無い（bot 自身の追記だけでは返信にならない）
    # スレッド。起点が PR 作者のもの（作者自身のメモ）は数えない — ただし PR 作者を読めなかった回は
    # 除外しない（作者不明で「作者のメモ」と同一視しない）。comments(first: 100) を超える長いスレッド
    # （totalCount > 取得件数）は読めていない側に返信がありうるので未返信に数えない（totalCount で判定）。
    # 行は id / path:line / 起点 author / current|outdated / 本文先頭 60 字
    rt_lines="$(printf '%s' "$rt_nodes" | jq -r --arg author "$rt_author" '
      .[] | select(.isResolved | not)
      | select(.comments.totalCount <= (.comments.nodes | length))
      | (.comments.nodes[0].author.login // "(unknown)") as $origin
      | select(($author == "") or ($origin != $author))
      | select(([.comments.nodes[] | (.author.login // "(unknown)")] | map(select(. != $origin)) | length) == 0)
      | [ .id,
          ((.comments.nodes[0].path // "-") + ":" + ((.comments.nodes[0].line // .comments.nodes[0].originalLine // 0) | tostring)),
          $origin,
          (if .isOutdated then "outdated" else "current" end),
          ((.comments.nodes[0].body // "") | gsub("[\r\n\t]+"; " ") | .[0:60]) ] | @tsv')" \
      || die_env "レビュースレッドの判定に失敗（jq）" "gh api graphql の応答（PR #${PR_NUMBER}）を確かめて finish.sh precheck を再実行する"
    rt_unanswered="$(printf '%s\n' "$rt_lines" | awk 'NF { c++ } END { print c + 0 }')" || rt_unanswered=""
    case "$rt_unanswered" in ''|*[!0-9]*) die_env "未返信スレッドの件数を数えられません（awk）" "awk が PATH に在ることを確かめて finish.sh precheck を再実行する" ;; esac
    echo "REVIEW_THREADS_SOURCE=graphql"
    echo "REVIEW_THREADS=${rt_total}"
    echo "REVIEW_THREADS_UNANSWERED=${rt_unanswered}"
    while IFS= read -r rt_line; do [[ -n "$rt_line" ]] && printf 'REVIEW_THREAD=%s\n' "$rt_line"; done <<<"$rt_lines"
    # 件数ではなく行の有無で止める（数え損ねを黙って 0 にしない）。先着の停止理由があれば併記する
    if [[ -n "$rt_lines" ]]; then
      if [[ -z "$blocked_reason" ]]; then
        blocked_reason="返信の無いレビュースレッドが ${rt_unanswered} 件あります（REVIEW_THREAD= 行。自動レビュー bot の指摘を含む）"
        blocked_next="各スレッドへ判定（この PR で直す / follow-up Issue の番号 / 退ける理由）を返信するか resolve してから finish.sh precheck を再実行する（返信は GraphQL addPullRequestReviewThreadReply。内容の当否は返信で残す。返信せずにマージへ進まない）"
      else
        blocked_reason="${blocked_reason}／さらに返信の無いレビュースレッドが ${rt_unanswered} 件あります（REVIEW_THREAD= 行）"
        blocked_next="${blocked_next}。あわせて各スレッドへ判定を返信するか resolve する"
      fi
    fi
  fi

  # ── 5. ゲート実測鮮度の照合（マージ直前） ──
  # 照合直前に読み直す — 先端だけでなく PR 全体を（手順 1 からの経過中 — checks の待機を含む — に先端・本文・タイトルが
  # 変わっている可能性がある）。先端だけを読み直すと、待機中に本文へ足された Refs やタイトルの
  # 改題が初回の判定（対象 Issue・抵触検査・工数）をすり抜ける。判定に使った全フィールドを
  # 初回と比べ、差があれば止めて最初からやり直させる（checks の結果は待機で変わるので、
  # 比べるのは checks の有無だけ）。
  # 先端は remote-tracking ref ではなく API の値を使い、ここで得た値を --match-head-commit へそのまま
  # 渡す（照合した先端とマージする先端を同じにする）。remote-tracking ref は前回 fetch 時点の
  # スナップショットなので、fetch を忘れた回に「古い先端 == 古い実測対象」で一致してしまう。
  local PR_JSON_AGAIN snap_before snap_after snap_diff
  if [[ -n "$ccr_repo" ]]; then
    PR_JSON_AGAIN="$(ccr_rest_read precheck "$ccr_repo" "$PR_NUMBER")" \
      || die_env "REST で PR #${PR_NUMBER} を再確認できません" "同じ PR の REST 取得を確かめて precheck をやり直す"
    if ! printf '%s\n' "${check_json:-$PR_JSON}" "$PR_JSON_AGAIN" | jq -es 'map(.statusCheckRollup | sort) | .[0] == .[1]' >/dev/null; then
      die_stop "確認中に対象 SHA の checks が変わりました" "最新の checks で precheck をやり直す"
    fi
  else
    PR_JSON_AGAIN="$(gh_pr_view_or_die "$PR_NUMBER" "$PR_FIELDS" after-threads)" || exit $?
  fi
  # 2 つのスナップショットは標準入力で渡す（PR 本文を含むので、引数に載せると上の畳み込みと同じ上限で
  # jq が起動できない。Issue `#2029`。Windows で 10KB 超の本文から実測）
  snap_before="$(pr_snapshot <<<"$PR_JSON")" && snap_after="$(pr_snapshot <<<"$PR_JSON_AGAIN")" \
    && snap_diff="$(printf '%s\n%s\n' "$snap_before" "$snap_after" \
      | jq -rs 'if length == 2 and (.[0] | type == "object") and (.[1] | type == "object")
                then .[0] as $a | .[1] as $b | [$a | keys[] as $k | select($a[$k] != $b[$k]) | $k] | join(",")
                else error("unexpected snapshots") end')" \
    || die_env "PR の読み直し結果を初回と比べられません（jq）" "gh pr view ${PR_NUMBER} --json ${PR_FIELDS} の出力を確かめる"
  if [[ -n "$snap_diff" ]]; then
    echo "PR_SNAPSHOT=changed"
    echo "PR_SNAPSHOT_DIFF=${snap_diff}"
    die_stop "判定の途中で PR が変わりました（${snap_diff}）。初回の判定（対象 Issue・抵触検査・工数）は変更前の値に基づいています" "finish.sh precheck ${PR_NUMBER} を最初から再実行する（Refs 運用は --subject / --body 付き。途中の出力を流用しない）"
  fi
  echo "PR_SNAPSHOT=unchanged"
  local REMOTE_HEAD FRESHNESS FRESH_OUT FRESH_STATUS FRESH_REPORT FRESH_REASON="" FRESH_ACTION="" FRESH_RECORD
  REMOTE_HEAD="$(printf '%s' "$PR_JSON_AGAIN" | jq -r '.headRefOid // ""')"
  [[ -n "$REMOTE_HEAD" ]] || die_env "リモート先端（headRefOid）が空です" "gh pr view ${PR_NUMBER} --json headRefOid の出力を確かめる"
  FRESHNESS="$plugin_root/scripts/check-merge-freshness.sh"
  # --gate-record は別 checkout（WSL の clone など）で回したゲートの記録。照合も報告もその記録で
  # 行い、ブランチ照合だけを外す宣言を添える（外すのは明示した記録だけ。既定パス・
  # FF_GATE_RECORD_FILE の記録には従来どおり掛かる）
  local -a fresh_record_args=() print_record_args=()
  if [[ "$have_gate_record" -eq 1 ]]; then
    fresh_record_args=(--record "${GATE_RECORD}" --record-from-other-checkout)
    print_record_args=(--record "${GATE_RECORD}")
  fi
  # gh pr view --json は baseRefOid を要求する。file 入力でも専用レビューの判定には必要。
  # 40 桁の小文字 16 進のときだけ --base を渡す。欠ける・形が違う回は印を被覆と扱わない（fail-closed）。
  local base_oid=""
  base_oid="$(printf '%s' "$PR_JSON_AGAIN" | jq -r '.baseRefOid // ""')"
  case "$base_oid" in
    *[!0-9a-f]*) base_oid="" ;;
    ????????????????????????????????????????) ;;
    *) base_oid="" ;;
  esac
  if [[ -n "$base_oid" ]]; then
    fresh_record_args+=(--base "$base_oid")
  fi
  fresh_record_args+=(--checks "$checks")
  assert_bundled_shebang_lf "${FRESHNESS}"
  FRESH_OUT="$(FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${FRESHNESS}" --remote-head "${REMOTE_HEAD}" --fetch ${fresh_record_args[@]+"${fresh_record_args[@]}"})"
  FRESH_STATUS=$?
  case "${FRESH_STATUS}" in
    0)
      # 一致。報告には実測の素性（ゲート名・モード）も載せる — 高速モードの記録を
      # 「全件実行で通した」と読ませないため（モードは合否には使わない）
      assert_bundled_shebang_lf "${FRESHNESS}"
      FRESH_RECORD="$(FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${FRESHNESS}" --print-record ${print_record_args[@]+"${print_record_args[@]}"} 2>/dev/null || true)"
      local fresh_gate fresh_mode fresh_result fresh_branch
      fresh_gate="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^GATE=//p')"
      fresh_mode="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^MODE=//p')"
      fresh_result="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^RESULT=//p')"
      FRESH_REPORT="✅ 一致（${fresh_gate:-ゲート不明} / モード ${fresh_mode:-不明} / ${fresh_result:-結果不明}）"
      if [[ "$have_gate_record" -eq 1 ]]; then
        # 別 checkout の記録で通したことを報告に残す（手元の記録で測ったと読ませない）
        fresh_branch="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^BRANCH=//p' | head -n 1)"
        FRESH_REPORT="${FRESH_REPORT} — 別 checkout の記録: ${GATE_RECORD}（BRANCH=${fresh_branch:-不明}）"
      fi
      ;;
    1)
      printf '%s\n' "${FRESH_OUT}" >&2
      echo "FRESH_STATUS=1"
      echo "✗ 止める: リモート先端がゲート実測対象と一致しません（取り込んで測り直すこと）" >&2
      echo "  次の一手: 上の RELATION / ACTION に従って取り込み（force-push で押し切らない）、ゲートを回し直してから finish.sh precheck を再実行する" >&2
      # 先着の停止理由（抵触・未返信スレッド）があれば併記する — 鮮度だけ直して再実行し、もう一度止まる
      # 2 段停止を作らない
      if [[ -n "$blocked_reason" ]]; then
        echo "PRECHECK=blocked"
        echo "  併発: ${blocked_reason}" >&2
        echo "  併発の次の一手: ${blocked_next}" >&2
      fi
      exit 1
      ;;
    2)
      # 判定不能。止めないが REASON と ACTION を両方そのまま報告へ載せる（黙って素通りさせない）
      FRESH_REASON="$(printf '%s\n' "${FRESH_OUT}" | sed -n 's/^REASON=//p' | head -n 1)"
      FRESH_ACTION="$(printf '%s\n' "${FRESH_OUT}" | sed -n 's/^ACTION=//p' | head -n 1)"
      FRESH_REPORT="⚠️ 判定不能 — ${FRESH_REASON} / 次の一手: ${FRESH_ACTION}"
      ;;
    *)
      printf '%s\n' "${FRESH_OUT}" >&2
      echo "FRESH_STATUS=${FRESH_STATUS}"
      echo "✗ 判定不能: 鮮度照合が成立していません（status=${FRESH_STATUS}）。一致として扱わない" >&2
      echo "  復帰: scripts/check-merge-freshness.sh の使い方エラー・リポジトリの状態を直して再実行する" >&2
      exit 2
      ;;
  esac
  # 汚れの判定から外した未追跡ファイル（record-gate-head.sh の FF_GATE_RECORD_IGNORE_UNTRACKED。
  # Issue `#3211`）を記録から読み、一致・判定不能のどちらの報告にも載せる。DIRTY=no の根拠に
  # 除外があったことを、マージ前の報告から後で追えるようにする。キーを持たない旧版の記録・
  # 除外 0 件の記録では何も足さない。
  local fresh_ignored_count="" fresh_ignored_patterns="" fresh_ignored_list="" fresh_ignored_listed=0
  if [[ "$FRESH_STATUS" -eq 2 ]]; then
    assert_bundled_shebang_lf "${FRESHNESS}"
    FRESH_RECORD="$(FF_DEV_TOOLKIT_ROOT="${plugin_root}" bash "${FRESHNESS}" --print-record ${print_record_args[@]+"${print_record_args[@]}"} 2>/dev/null || true)"
  fi
  # 赤の検査だけを回し直して合格にした回は、その名前をどちらの報告にも残す（ADR-106 規則 A。Issue `#3394`）
  local fresh_rerun=""
  fresh_rerun="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^RERUN_SUITES=//p' | head -n 1)"
  [[ -z "$fresh_rerun" ]] || FRESH_REPORT="${FRESH_REPORT} — 1 回だけ回し直して合格: ${fresh_rerun}"
  fresh_ignored_count="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^IGNORED_UNTRACKED_COUNT=//p' | head -n 1)"
  case "$fresh_ignored_count" in
    ''|0|*[!0-9]*) ;;
    *)
      fresh_ignored_patterns="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^IGNORE_UNTRACKED_PATTERNS=//p' | head -n 1)"
      # 記録は TAB 区切り（パスの TAB は git が引用するので区切りにしか現れない）。報告は 1 行に
      # 貼るので読点で並べる。BSD sed は \t を TAB と解釈しないので awk で区切る。
      fresh_ignored_list="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^IGNORED_UNTRACKED=//p' | head -n 1 \
        | awk -F '\t' '{ out = $1; for (i = 2; i <= NF; i++) out = out "、" $i; print out }')"
      fresh_ignored_listed="$(printf '%s\n' "${FRESH_RECORD}" | sed -n 's/^IGNORED_UNTRACKED=//p' | head -n 1 \
        | awk -F '\t' '{ print ($0 == "" ? 0 : NF) }')"
      [[ "${fresh_ignored_listed:-0}" -ge "$fresh_ignored_count" ]] \
        || fresh_ignored_list="${fresh_ignored_list} ほか $((fresh_ignored_count - fresh_ignored_listed)) 件"
      FRESH_REPORT="${FRESH_REPORT} — 汚れの判定から除外した未追跡ファイル ${fresh_ignored_count} 件（FF_GATE_RECORD_IGNORE_UNTRACKED='${fresh_ignored_patterns}'）: ${fresh_ignored_list}"
      ;;
  esac
  echo "FRESH_STATUS=${FRESH_STATUS}"
  echo "FRESH_REPORT=${FRESH_REPORT}"
  [[ -z "$fresh_ignored_list" ]] || echo "FRESH_IGNORED_UNTRACKED_COUNT=${fresh_ignored_count}"
  # ── 6. 判定不能のとき全件ゲートを回し直すか ──
  local rerun="" rerun_reason="" diff_covered=0
  if [[ "$FRESH_STATUS" -eq 2 ]]; then
    echo "FRESH_REASON=${FRESH_REASON}"
    echo "FRESH_ACTION=${FRESH_ACTION}"
    case "$FRESH_REASON" in
      # 環境起因は「部分実行」より先に見る。ステップ名に「部分実行」が含まれても
      # 再実行へ倒さない。案内文に「再実行」を入れない（環境が直らない限り記録は書けない）。
      *"環境起因で未確認"*)
        rerun="see-action"; rerun_reason="環境起因で未確認（FRESH_ACTION に従う）" ;;
      *"部分実行"*)
        diff_covered=0
        case $'\n'"${FRESH_OUT}"$'\n' in
          *$'\n'DIFF_COVERED=yes$'\n'*) diff_covered=1 ;;
        esac
        if [[ "$diff_covered" -eq 1 ]]; then
          rerun="no"; rerun_reason="導入先の判定で差分を覆っている（リリース前・実行基盤の契約面の変更時は除く）"
        elif [[ "$checks" == "passed" ]]; then
          rerun="no"; rerun_reason="記録が部分実行で checks が全件成功（PR の checks がリモート先端を実測している。リリース前・実行基盤の契約面の変更時は除く）"
        else
          rerun="yes"; rerun_reason="記録が部分実行で checks による裏付けが無い"
        fi ;;
      *"汚れていました"*) rerun="yes"; rerun_reason="汚れた木で測った記録（checks が成功していても回し直す）" ;;
      *"記録がありません"*|*"記録先を解決できません"*) rerun="yes"; rerun_reason="実測の記録が無い（checks が成功していても回し直す）" ;;
      *) rerun="see-action"; rerun_reason="FRESH_ACTION に従う（${FRESH_REASON}）" ;;
    esac
    echo "RERUN_FULL_GATE=${rerun}"
    echo "RERUN_REASON=${rerun_reason}"
  fi

  # ── 6b. PR のマージ可否（mergeable / mergeStateStatus）の確認 ──
  # checks / threads 後の読み直し PR_JSON_AGAIN から取り、正常（MERGEABLE かつ
  # mergeStateStatus != DIRTY）なら追加の gh 呼出しも余分な stdout 出力も行わない。
  # UNKNOWN のときだけ短く再読込し、競合は blocked、未確定残りは undetermined（rc 2）で
  # 止める（Obsidian/導入先の OBS-180）。jq.exe の CRLF 出力対策として \r を除く。
  local pr_mergeable pr_merge_state mergeable_attempt=0 mergeable_json undetermined_next
  pr_mergeable="$(printf '%s' "$PR_JSON_AGAIN" | jq -r '.mergeable // ""' | tr -d '\r')" \
    && pr_merge_state="$(printf '%s' "$PR_JSON_AGAIN" | jq -r '.mergeStateStatus // ""' | tr -d '\r')" \
    || die_env "PR #${PR_NUMBER} の mergeable / mergeStateStatus を読めません（jq）" "gh pr view ${PR_NUMBER} --json mergeable,mergeStateStatus の出力を確かめる"
  if [[ -z "$github_input" && -z "$ccr_repo" && -z "$blocked_reason" && "$pr_merge_state" != "DIRTY" \
    && ( "$pr_mergeable" == "UNKNOWN" || -z "$pr_mergeable" ) ]]; then
    while [[ "$mergeable_attempt" -lt 3 ]]; do
      mergeable_attempt=$((mergeable_attempt + 1))
      sleep 2
      mergeable_json="$(gh_pr_view_or_die "$PR_NUMBER" "mergeable,mergeStateStatus" "mergeable-retry")" || exit $?
      pr_mergeable="$(printf '%s' "$mergeable_json" | jq -r '.mergeable // ""' | tr -d '\r')" \
        && pr_merge_state="$(printf '%s' "$mergeable_json" | jq -r '.mergeStateStatus // ""' | tr -d '\r')" \
        || die_env "PR #${PR_NUMBER} の mergeable / mergeStateStatus を再読込後に読めません（jq）" "gh pr view ${PR_NUMBER} --json mergeable,mergeStateStatus の出力を確かめる"
      if [[ "$pr_merge_state" == "DIRTY" ]] || [[ "$pr_mergeable" != "UNKNOWN" && -n "$pr_mergeable" ]]; then
        break
      fi
    done
  fi
  if [[ "$pr_mergeable" == "CONFLICTING" || "$pr_merge_state" == "DIRTY" ]]; then
    local conflict_reason="PR #${PR_NUMBER} が base ブランチ（${base_ref}）と競合しています（mergeable=${pr_mergeable:-不明}, mergeStateStatus=${pr_merge_state:-不明}）"
    local conflict_next="base（$(ff_shell_quote "$base_ref")）を取り込んで競合を解き、ゲートを回し直してから finish.sh precheck ${PR_NUMBER} を再実行する"
    if [[ -z "$blocked_reason" ]]; then
      blocked_reason="$conflict_reason"
      blocked_next="$conflict_next"
    else
      blocked_reason="${blocked_reason}／さらに${conflict_reason}"
      blocked_next="${blocked_next}。あわせて${conflict_next}"
    fi
  fi

  # ── 7. merge コマンドの生成 ──
  # 2 / 4b / 6b の抵触・競合や 6b の未確定で止める回は、停止判定より先にコマンドを出さない（出した時点で「貼れば通る」形になる）
  if [[ -n "$blocked_reason" ]]; then
    echo "PRECHECK=blocked"
    die_stop "$blocked_reason" "$blocked_next"
  fi
  if [[ "$pr_mergeable" != "MERGEABLE" ]]; then
    echo "PRECHECK=undetermined"
    if [[ -n "$github_input" ]]; then
      undetermined_next="mergeable / mergeStateStatus を含む最新の PR JSON で --github-input を取り直してから finish.sh precheck ${PR_NUMBER} を再実行する"
    else
      undetermined_next="数秒待ってから finish.sh precheck ${PR_NUMBER} を再実行し、mergeable が MERGEABLE または CONFLICTING に決まってから進む"
    fi
    die_env "PR #${PR_NUMBER} のマージ可否（mergeable）が再計算中または未確定のまま決まりませんでした（mergeable=${pr_mergeable:-不明}, mergeStateStatus=${pr_merge_state:-不明}）" \
      "$undetermined_next"
  fi
  if [[ -n "$ccr_repo" && "$pr_merge_state" != CLEAN ]]; then
    die_env "CCR REST で PR #${PR_NUMBER} の mergeStateStatus=CLEAN を確認できません" "GitHub 上の PR の条件を確かめ、precheck をやり直す"
  fi
  if [[ -n "$ccr_repo" && "$FRESH_STATUS" -eq 2 && "$rerun" != no ]]; then
    echo "PRECHECK=undetermined"
    die_env "$FRESH_REASON" "$FRESH_ACTION"
  fi
  # base / head が別 worktree に保持されていれば --delete-branch を付けず、MERGE_COMMAND は
  # gh pr merge の 1 コマンドだけにする（DELETE_BRANCH_MODE=separate-cleanup）。リモート head の
  # 削除はマージ後の /merge-cleanup が同じ安全条件（MERGED・same-repo・head OID 照合・保護ブランチ・
  # lease）で行う。--repo を明示した gh v2.102.0 はローカルブランチを切り替え・削除しない。
  # 一覧が取れない回は保持者 0 とみなさず（fail-open で --delete-branch 付きを出さない）、生成しない。
  # 消費側がマージと削除を分けると宣言した回は一覧を見ず、merge だけを出す。
  local DELETE_FLAG=" --delete-branch" delete_mode="delete-branch" head_delete=""
  if [[ "${FF_MERGE_DELETE_SEPARATE-0}" == "1" ]]; then
    DELETE_FLAG=""
    delete_mode="separate-consumer"
    echo "DELETE_BRANCH_NOTE=マージと削除を分ける設定のため、MERGE_COMMAND は gh pr merge だけで削除は付けない"
  else
    local wt_list wt_path="" wt_phys="" wt_branch="" base_held="" head_held="" line
    wt_list="$(git worktree list --porcelain 2>&1)" \
      || die_env "worktree の一覧を取得できません（git worktree list: ${wt_list}）。保持者を判定できないため merge コマンドを生成しない" "git worktree list --porcelain が通る状態（壊れた worktree は git worktree prune）に直してから finish.sh precheck を再実行する"
    while IFS= read -r line; do
      case "$line" in
        "worktree "*)
          wt_path="${line#worktree }"; wt_branch=""
          # repo_root は pwd -P の物理パス。git はパスを別の綴りで返しうる（Windows の Git Bash では
          # `C:/repo` に対して repo_root が `/c/repo`）ので、同じく物理パスへ揃えてから比べる。揃えないと
          # 自分の worktree を保持者と読み、毎回 --delete-branch を落としていた（Issue `#2018`）。
          # 解決できない（消えた worktree）ときは綴りのまま比べる
          wt_phys="$(CDPATH='' cd -P -- "$wt_path" 2>/dev/null && pwd -P)" || wt_phys="$wt_path" ;;
        "branch refs/heads/"*)
          wt_branch="${line#branch refs/heads/}"
          [[ "$wt_phys" == "$repo_root" ]] && continue
          [[ "$wt_branch" == "$base_ref" ]] && base_held="$wt_path"
          [[ "$wt_branch" == "$head_ref" ]] && head_held="$wt_path" ;;
      esac
    done <<<"$wt_list"
    if [[ -n "$base_held" || -n "$head_held" ]]; then
      DELETE_FLAG=""; delete_mode="separate-cleanup"
      [[ -z "$base_held" ]] || echo "BASE_HELD_BY=${base_held}"
      [[ -z "$head_held" ]] || echo "HEAD_HELD_BY=${head_held}"
      # リモートブランチの削除案内は同一リポジトリの PR に限る（fork の PR の head は相手のリポジトリにあり、
      # origin の同名ブランチは別物）。同一リポジトリの非保護 head はマージ後の /merge-cleanup が
      # head OID 照合の lease 付きで削除する
      if [[ "$is_cross" == "false" ]]; then
        head_delete="merge-cleanup"
      else
        head_delete="skipped-fork"
        echo "⚠️  head ブランチの削除案内は出しません（isCrossRepository=${is_cross}: fork の PR、または判定不能）" >&2
      fi
    fi
  fi
  # head を消しうる経路に、merge-cleanup と同じ名前の保護を掛ける。同一リポジトリの削除経路に加え、
  # fork / 判定不能でも --delete-branch が残る回（delete-branch 経路）は名前で外す。is_cross を
  # 読み違えた回に --delete-branch が統合ブランチを消さないよう、判定不能を削除の側へ倒さない。
  # 判定の実体は同梱 script にあり、ここは source して関数だけ使う。
  # 関数が無い・設定が読めない回は MERGE_COMMAND を出さない。
  if [[ "$delete_mode" != "separate-consumer" ]] && [[ "$is_cross" == "false" || -n "$DELETE_FLAG" ]]; then
    local protect_script="$plugin_root/scripts/lib/finish-delete-merged-head.sh"
    need_bundled lib/finish-delete-merged-head.sh
    assert_bundled_shebang_lf "$protect_script"
    # shellcheck source=finish-delete-merged-head.sh
    . "$protect_script" || die_env "head 削除の同梱 script を読み込めません。merge コマンドを生成しない" "ff-dev-toolkit を再導入してから skill を呼び直す"
    if ! declare -F ff_protect_branch_prepare >/dev/null 2>&1 || ! declare -F ff_is_protected_branch >/dev/null 2>&1; then
      die_env "head 削除の保護判定が同梱 script にありません。merge コマンドを生成しない" "ff-dev-toolkit を再導入してから skill を呼び直す"
    fi
    ff_protect_branch_prepare || die_env "保護ブランチの設定を解釈できません。merge コマンドを生成しない" "FF_MERGE_CLEANUP_PROTECT_BRANCHES の値を直して finish.sh precheck を再実行する（区切りは ':'。空要素・前後や途中の空白・文字クラスは不可。追加の保護を無くす場合は none）"
    if ff_is_protected_branch "$head_ref"; then
      DELETE_FLAG=""
      # HEAD_DELETE の値は同一リポジトリの回だけ変える（fork / 判定不能の HEAD_DELETE 契約は従来どおり）
      [[ "$is_cross" != "false" ]] || head_delete="skipped-protected"
      echo "⚠️  head は保護ブランチのため削除対象にしません（${head_ref}）" >&2
    fi
  fi
  if [[ -n "$head_delete" ]]; then
    echo "HEAD_DELETE=${head_delete}"
    if [[ "$head_delete" == "skipped-protected" ]]; then
      echo "HEAD_DELETE_RESULT=skipped-protected"
    fi
  fi
  echo "DELETE_BRANCH_MODE=${delete_mode}"
  if [[ "$head_delete" == "merge-cleanup" ]]; then
    echo "DELETE_BRANCH_NOTE=別 worktree がブランチを保持しているため、MERGE_COMMAND は gh pr merge だけで削除は付けない。マージ後のリモート head 削除は /merge-cleanup ${PR_NUMBER} で行う（head OID 照合の lease 付き）"
  fi
  if [[ -n "$ccr_repo" ]]; then
    ccr_precheck_threads "$ccr_repo" "$PR_NUMBER"
  fi
  ff_merge_emit "$PR_NUMBER" "$TARGET_REPO_URL" "$REMOTE_HEAD" "$have_subject" "$MERGE_SUBJECT" "$MERGE_BODY" "${DELETE_FLAG:-}" "" "$MERGE_METHOD" \
    || die_env "merge コマンドを生成できません（引用の失敗＝sed が使えない、またはマージ方式 ${MERGE_METHOD} の不正）。merge コマンドを生成しない" "sed を PATH に戻し、--merge-method を squash / merge にして再実行する"

  if [[ "$FRESH_STATUS" -eq 2 && "$rerun" != "no" ]]; then
    echo "PRECHECK=undetermined"
    if [[ "$FRESH_REASON" == *"環境起因で未確認"* || "$FRESH_REASON" == *"鮮度赤だけ"* ]]; then
      # 環境起因および鮮度赤だけは全件モードへの一律案内を出さず、FRESH_ACTION をそのまま復帰手順として出す。
      {
        echo "✗ 判定不能: ゲート実測鮮度を確定できません — ${FRESH_REASON}"
        echo "  復帰: RERUN_FULL_GATE=${rerun}（${rerun_reason}）。${FRESH_ACTION}"
      } >&2
    elif [[ "$FRESH_ACTION" == *"--gate-record"* ]]; then
      {
        echo "✗ 判定不能: ゲート実測鮮度を確定できません — ${FRESH_REASON}"
        echo "  復帰: RERUN_FULL_GATE=${rerun}（${rerun_reason}）。別の checkout に有効な記録がある場合は再実行せずに先に上の FRESH_ACTION（--gate-record）で照合する。使える記録が無い場合、記録の仕組みを持つプロジェクトでは clean な木で全件ゲートを回してから finish.sh precheck を再実行する。持たないプロジェクトでは判定不能が常態なので、上の FRESH_REASON / FRESH_ACTION を完了報告へそのまま載せて MERGE_COMMAND で進む（skill 側の判断）"
      } >&2
    else
      {
        echo "✗ 判定不能: ゲート実測鮮度を確定できません — ${FRESH_REASON}"
        echo "  復帰: RERUN_FULL_GATE=${rerun}（${rerun_reason}）。記録の仕組みを持つプロジェクトでは clean な木で全件ゲートを回してから finish.sh precheck を再実行する。持たないプロジェクトでは判定不能が常態なので、上の FRESH_REASON / FRESH_ACTION を完了報告へそのまま載せて MERGE_COMMAND で進む（skill 側の判断）"
      } >&2
    fi
    exit 2
  fi
  echo "PRECHECK=ready"
  return 0
}

_finish_precheck_loaded=1
