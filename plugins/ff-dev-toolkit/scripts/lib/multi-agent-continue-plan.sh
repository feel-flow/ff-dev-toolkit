#!/usr/bin/env bash
# multi-agent.sh の構成ファイル: --continue-review の証跡からの担当 CLI 引き継ぎ計画（Issue `#3012`）。
#
# scripts/multi-agent.sh が開始時に 1 回だけ source する（直接実行しない）。読み込む順・
# 読めないときの停止・--resume の入力 identity への算入は multi-agent.sh の
# MULTI_AGENT_PARTS が正本。ここへ set / trap / source を足さない。
# 末尾の _ma_part_loaded の行は読み込み完了の印（途中で切れたファイルを読み込み部が
# 見分ける）。bash 3.2 互換。分割の判断は ADR-075。
# pipefail-inherited: multi-agent.sh が set -euo pipefail の下で source する

# --continue-review の計画で、引き継ぐ証跡の「観点 → 担当 CLI」を既定の担当にする条件。
#   - review タスクで --continue-review が指定されている
#   - --cli が明示されていない（明示された --cli は常に優先する）
#   - --mode pair / --mode cross-model が明示されていない（設定由来の既定モードより証跡を優先する）
should_inherit_continued_review_plan() {
  [[ "$TASK_TYPE" == "review" ]] || return 1
  [[ -n "$REVIEW_EVIDENCE_PARENT" ]] || return 1
  [[ -z "$CLI_FILTER" ]] || return 1
  if [[ "$MODE_EXPLICIT" == "true" && ( "$MODE" == "pair" || "$MODE" == "cross-model" ) ]]; then
    return 1
  fi
  return 0
}

# プラン構築前のモード確定。main() から detect_available_clis より前に 1 回だけ呼ぶ。
# 引き継ぎ経路は MODE="distributed" に揃える（MODE の 3 値契約を守り、設定済みの
# REVIEW_MAIN / REVIEW_SUB が後段の pair 判定やレポートへ混入するのを防ぐ）。
prepare_execution_mode_before_plan() {
  CONTINUED_PLAN_FROM_EVIDENCE=false
  CONTINUED_PRECHECK_CACHE=""
  CONTINUED_EVIDENCE_SHA256=""

  if should_inherit_continued_review_plan; then
    MODE="distributed"
    CONTINUED_PLAN_FROM_EVIDENCE=true
    return 0
  fi

  # --cli は分散モード用のフィルタ（所有レジストリを絞る）で、pair モードには
  # 対応する概念が無い。review の既定が pair になったことで、従来 --cli で回して
  # いた指定が**黙って無視される**状態になっていた（効かないつまみ）。
  # 明示的に --mode pair を要求されている場合だけ矛盾としてエラーにし、それ以外は
  # 分散モードへ落として通知する（従来の使い方をそのまま通す）。
  if [[ "$MODE" == "pair" && -n "$CLI_FILTER" ]]; then
    if [[ "$MODE_EXPLICIT" == "true" ]]; then
      echo "ERROR: --cli cannot be combined with --mode pair." >&2
      echo "       In pair mode the reviewers are the main/sub pair, not a filter." >&2
      echo "       Override them for one run with MULTI_AGENT_REVIEW_MAIN / _SUB." >&2
      exit 1
    fi
    echo "ℹ️  --cli given — using the distributed plan (it is a distributed-mode filter)." >&2
    echo "   To pick reviewers for one run instead: MULTI_AGENT_REVIEW_MAIN=<cli> MULTI_AGENT_REVIEW_SUB=<cli>" >&2
    MODE="distributed"
  fi

  # review で主が決まっていない場合の縮退。CI を止めないため、対話は試みず
  # 従来の分散プランへ落とす（今日までと同じ挙動）。
  if [[ "$MODE" == "pair" && -z "$REVIEW_MAIN" ]]; then
    echo "ℹ️  No reviewers configured — falling back to the distributed plan." >&2
    echo "   Set them once with: bash $(shell_quote "${SCRIPT_DIR}/multi-agent.sh") --task review --set-reviewers main=<cli>,sub=<cli>" >&2
    MODE="distributed"
  fi
}

dispatch_execution_plan() {
  if [[ "$CONTINUED_PLAN_FROM_EVIDENCE" == "true" ]]; then
    build_continued_review_plan
  elif [[ "$MODE" == "cross-model" ]]; then
    build_cross_model_plan
  elif [[ "$MODE" == "pair" ]]; then
    build_pair_plan || exit 1
  else
    build_distributed_plan
  fi
}

# CONTINUED_PRECHECK_CACHE（"cli:state:cap" の空白区切り）の読み書き。
# 引き継ぎの可用性検査と show_lane_precheck（dry-run）の間で同じ CLI の
# 起動前確認（codex app-server / claude auth status）を 2 回走らせない。
continued_precheck_cache_get() { # <cli> → "<state> <cap>" | rc1
  local entry rest
  for entry in $CONTINUED_PRECHECK_CACHE; do
    if [[ "${entry%%:*}" == "$1" ]]; then
      rest="${entry#*:}"
      printf '%s %s\n' "${rest%%:*}" "${rest#*:}"
      return 0
    fi
  done
  return 1
}

continued_precheck_cache_set() { # <cli> <state> <cap>
  CONTINUED_PRECHECK_CACHE="${CONTINUED_PRECHECK_CACHE:+$CONTINUED_PRECHECK_CACHE }${1}:${2}:${3}"
}

# 改行区切りの行集合に対する完全リテラル一致判定（未引用 for や case でのグロブ展開を防ぐ）。
continued_lines_contains() { # <newline-list> <needle>
  local line
  [[ -n "$1" ]] || return 1
  while IFS= read -r line; do
    [[ "$line" == "$2" ]] && return 0
  done <<< "$1"
  return 1
}

# 引き継ぐ担当 CLI がいま使えるかを確認し、使えない理由を CONTINUED_CLI_REASON へ置く
# （使えるときは空文字）。サブシェルで呼ばないことで CONTINUED_PRECHECK_CACHE を親シェルに保つ。
# 除外指定（config exclude_clis / --exclude-cli）は detect_available_clis と同じく委譲より優先する。
# 判定は保存済みの REVIEW_MAIN に依らず行う（ホスト委譲レーンは未導入・従量課金・起動前確認を除く）。
resolve_continued_cli_unavailability() { # <cli> → sets CONTINUED_CLI_REASON
  local cli="$1" cmd pre state cap exclusion
  CONTINUED_CLI_REASON=""
  if ! is_safe_token "$cli" || ! list_contains "$ALL_CLIS" "$cli"; then
    CONTINUED_CLI_REASON="unknown CLI in continued review evidence (known: ${ALL_CLIS})"
    return 0
  fi
  exclusion="$(cli_exclusion_source "$cli")"
  if [[ "$exclusion" == "config" ]]; then
    CONTINUED_CLI_REASON="excluded by config exclude_clis (${EXCLUDE_CLIS_CONFIG_SOURCE})"
    return 0
  fi
  if [[ "$exclusion" == "flag" ]]; then
    CONTINUED_CLI_REASON="excluded by --exclude-cli"
    return 0
  fi
  if task_is_delegated "$cli"; then
    return 0
  fi
  if ! list_contains "$AVAILABLE_CLIS" "$cli"; then
    cmd="$(get_cli_command "$cli")"
    CONTINUED_CLI_REASON="not installed (${cmd} not found on PATH / 未導入)"
    return 0
  fi
  if [[ "$(get_cli_cost_tier "$cli")" == "metered" ]]; then
    CONTINUED_CLI_REASON="metered CLI — opt in explicitly with --cli ${cli}"
    return 0
  fi
  if lane_precheck_enabled; then
    if pre="$(continued_precheck_cache_get "$cli")"; then
      state="${pre%% *}"
      cap="${pre#* }"
    else
      pre="$(run_lane_precheck "$cli")"
      state="${pre%% *}"
      cap="${pre#* }"
      continued_precheck_cache_set "$cli" "$state" "$cap"
    fi
    case "$state" in
      exhausted)
        CONTINUED_CLI_REASON="usage / credits exhausted (利用枠切れ)"
        return 0
        ;;
      unauthenticated)
        CONTINUED_CLI_REASON="not logged in (未ログイン)"
        return 0
        ;;
    esac
  fi
  return 0
}

# ── Build Execution Plan (inherited from --continue-review evidence) ──
# 引き継ぐ証跡に記録された「観点 → 担当 CLI」を既定の担当にする。
# - 所有表に載っていない観点（例: comprehensive-review）も、証跡に記録されていれば引き継げる。
# - 証跡の担当 CLI が利用枠切れ・未ログイン・未導入・config 除外・従量課金未オプトイン・
#   headless Grok 非対応観点（委譲なし）のときは黙って別 CLI へ振らず、担当と理由を名指しして
#   exit 2 で止め、--cli の明示（headless Grok 非対応観点は委譲または別 CLI の明示）を促す。
# - コマンドラインの明示 --exclude-cli で外された CLI だけは利用者の明示的な除外指定（失敗案内
#   からの再実行を含む）として resolve_available_fallback へ移し、移した先の可用性も確かめる。
build_continued_review_plan() {
  EXECUTION_PLAN=""
  CONTINUED_EVIDENCE_SHA256=""
  local raw_out="" owners_out="" owners_rc=0 tab=$'\t' first_line="" cr=$'\r'
  # Windows の Python が出す CRLF は行末の CR だけを落としてから照合する。
  raw_out="$(run_review_evidence owners --file "$REVIEW_EVIDENCE_PARENT" --print-sha256 | sed "s/${cr}\$//")" || owners_rc=$?
  if [[ "$owners_rc" -eq 0 && -n "$raw_out" ]]; then
    first_line="${raw_out%%$'\n'*}"
    if [[ "$first_line" =~ ^sha256:[0-9a-f]{64}$ && "$raw_out" == *$'\n'* ]]; then
      CONTINUED_EVIDENCE_SHA256="${first_line#sha256:}"
      owners_out="${raw_out#*$'\n'}"
    else
      owners_rc=1
    fi
  fi
  if [[ "$owners_rc" -ne 0 || -z "$owners_out" ]]; then
    echo "ERROR: cannot read reviewer assignments from continued review evidence: ${REVIEW_EVIDENCE_PARENT}" >&2
    echo "       Pass a valid --continue-review <evidence.json>, or drop --continue-review to run a normal review." >&2
    exit 2
  fi

  local target_perspectives="" p entry entry_cli entry_persp
  if [[ -n "$PERSPECTIVE_FILTER" ]]; then
    for p in $PERSPECTIVE_FILTER; do
      perspective_excluded "$p" && continue
      list_contains "$target_perspectives" "$p" && continue
      target_perspectives="${target_perspectives:+$target_perspectives }$p"
    done
  else
    while IFS= read -r entry; do
      [[ -n "$entry" ]] || continue
      entry_persp="${entry#*:}"
      if ! is_safe_token "$entry_persp"; then
        echo "ERROR: perspective '${entry_persp}' from continued review evidence (${REVIEW_EVIDENCE_PARENT}) is invalid or missing for task '${TASK_TYPE}'." >&2
        exit 2
      fi
      perspective_excluded "$entry_persp" && continue
      list_contains "$target_perspectives" "$entry_persp" && continue
      target_perspectives="${target_perspectives:+$target_perspectives }$entry_persp"
    done <<< "$owners_out"
  fi

  # --perspective 未指定で証跡から拾った観点名も実在を検証する（dry-run 通過を防ぐ）。
  for p in $target_perspectives; do
    if ! is_safe_token "$p" || [[ -z "$(resolve_perspective_file "$p")" ]]; then
      echo "ERROR: perspective '${p}' from continued review evidence (${REVIEW_EVIDENCE_PARENT}) is invalid or missing for task '${TASK_TYPE}'." >&2
      exit 2
    fi
  done

  # --perspective で指定された観点が証跡に無い場合は、所有表へ勝手に振らず名指しで止める
  # （review-evidence.py の verify も親証跡外の観点を拒否するため、--continue-review 外しを案内する）。
  if [[ -n "$PERSPECTIVE_FILTER" && -n "$target_perspectives" ]]; then
    local missing_from_evidence="" found_in_evidence
    for p in $target_perspectives; do
      found_in_evidence=false
      while IFS= read -r entry; do
        [[ -n "$entry" ]] || continue
        if [[ "${entry#*:}" == "$p" ]]; then
          found_in_evidence=true
          break
        fi
      done <<< "$owners_out"
      if [[ "$found_in_evidence" != "true" ]]; then
        missing_from_evidence="${missing_from_evidence:+$missing_from_evidence }$p"
      fi
    done
    if [[ -n "$missing_from_evidence" ]]; then
      echo "ERROR: requested perspective(s) are not recorded in the continued review evidence (${REVIEW_EVIDENCE_PARENT}): ${missing_from_evidence}" >&2
      echo "       Partial revalidation inherits reviewer assignments only for perspectives present in the prior evidence." >&2
      echo "       Drop --continue-review and run a full review to cover these perspectives, or restrict --perspective to perspectives present in the prior evidence." >&2
      exit 2
    fi
  fi

  local resolved_pairs="" unavailable_groups="" unavailable_entries="" announced_fallbacks=""
  local orig_cli effective_cli fallback_target reason checked_clis="" cli_reasons=""
  local cached_reason found_cached rec group_key CONTINUED_CLI_REASON=""
  for p in $target_perspectives; do
    while IFS= read -r entry; do
      [[ -n "$entry" ]] || continue
      entry_cli="${entry%%:*}"
      entry_persp="${entry#*:}"
      [[ "$entry_persp" == "$p" ]] || continue

      orig_cli="$entry_cli"
      effective_cli="$orig_cli"
      reason=""

      if is_safe_token "$orig_cli" && list_contains "$ALL_CLIS" "$orig_cli" \
        && [[ "$(cli_exclusion_source "$orig_cli")" == "flag" ]]; then
        fallback_target="$(resolve_available_fallback "$orig_cli")"
        if [[ -z "$fallback_target" ]]; then
          reason="excluded by --exclude-cli and no installed fallback is available"
        else
          if ! list_contains "$announced_fallbacks" "$orig_cli"; then
            announced_fallbacks="${announced_fallbacks:+$announced_fallbacks }$orig_cli"
            echo "  ↪ ${orig_cli} → ${fallback_target} (fallback — ${orig_cli} excluded by --exclude-cli)" >&2
          fi
          effective_cli="$fallback_target"
        fi
      fi

      if [[ -z "$reason" ]]; then
        found_cached=false
        cached_reason=""
        if continued_lines_contains "$checked_clis" "$effective_cli"; then
          found_cached=true
          while IFS= read -r rec; do
            [[ -n "$rec" ]] || continue
            if [[ "${rec%%"$tab"*}" == "$effective_cli" ]]; then
              cached_reason="${rec#*"$tab"}"
              break
            fi
          done <<< "$cli_reasons"
        fi
        if [[ "$found_cached" == "true" ]]; then
          reason="$cached_reason"
        else
          resolve_continued_cli_unavailability "$effective_cli"
          reason="$CONTINUED_CLI_REASON"
          checked_clis="${checked_clis:+$checked_clis
}${effective_cli}"
          if [[ -n "$reason" ]]; then
            cli_reasons="${cli_reasons:+$cli_reasons
}${effective_cli}${tab}${reason}"
          fi
        fi
      fi

      # 委譲で完了した観点を委譲なしで引き継いだときも、distributed 計画と同じ
      # headless Grok 非対応観点の制約を適用し、黙って振り替えず委譲または別 CLI を案内する。
      if [[ -z "$reason" && "$effective_cli" == "grok-cli" ]] \
        && ! task_is_delegated "grok-cli" \
        && is_headless_grok_unreliable_review_perspective "$p"; then
        reason="headless grok-cli cannot reliably return this review — use --cli grok-cli --delegate-to-host=grok-cli or select another CLI with --cli <CLI>"
      fi

      if [[ -n "$reason" ]]; then
        group_key="${effective_cli}${tab}${reason}"
        if ! continued_lines_contains "$unavailable_groups" "$group_key"; then
          unavailable_groups="${unavailable_groups:+$unavailable_groups
}${group_key}"
        fi
        unavailable_entries="${unavailable_entries:+$unavailable_entries
}${effective_cli}${tab}${p}${tab}${reason}"
      else
        if ! list_contains "$resolved_pairs" "${effective_cli}:${p}"; then
          resolved_pairs="${resolved_pairs:+$resolved_pairs }${effective_cli}:${p}"
        fi
      fi
    done <<< "$owners_out"
  done

  if [[ -n "$unavailable_groups" ]]; then
    local bad_cli bad_persps bad_reason rec_cli rec_persp rec_reason suggest_persps=""
    echo "ERROR: CLI assigned in the continued review evidence is unavailable — refusing to reassign to another CLI:" >&2
    while IFS= read -r group_key; do
      [[ -n "$group_key" ]] || continue
      bad_cli="${group_key%%"$tab"*}"
      bad_reason="${group_key#*"$tab"}"
      bad_persps=""
      while IFS= read -r rec; do
        [[ -n "$rec" ]] || continue
        rec_cli="${rec%%"$tab"*}"
        rec="${rec#*"$tab"}"
        rec_persp="${rec%%"$tab"*}"
        rec_reason="${rec#*"$tab"}"
        [[ "$rec_cli" == "$bad_cli" && "$rec_reason" == "$bad_reason" ]] || continue
        list_contains "$bad_persps" "$rec_persp" || bad_persps="${bad_persps:+$bad_persps }$rec_persp"
        list_contains "$suggest_persps" "$rec_persp" || suggest_persps="${suggest_persps:+$suggest_persps }$rec_persp"
      done <<< "$unavailable_entries"
      echo "       - ${bad_cli} (perspectives: ${bad_persps}): ${bad_reason}" >&2
    done <<< "$unavailable_groups"
    echo "       Pass --cli <CLI> explicitly to run these perspectives on another CLI (e.g. --cli <CLI> --perspective ${suggest_persps// /,})." >&2
    exit 2
  fi

  # show_plan は同一 CLI の行が連続している前提でブロック見出し・起動前確認を出す。
  # 初出 CLI 順でグルーピングし、同一 CLI 内は観点順を保つ。
  local ordered_clis="" pair cli_item persp_item
  for pair in $resolved_pairs; do
    cli_item="${pair%%:*}"
    list_contains "$ordered_clis" "$cli_item" || ordered_clis="${ordered_clis:+$ordered_clis }$cli_item"
  done
  for cli_item in $ordered_clis; do
    for pair in $resolved_pairs; do
      [[ "${pair%%:*}" == "$cli_item" ]] || continue
      persp_item="${pair#*:}"
      perspective_excluded "$persp_item" && continue
      add_to_plan "$cli_item" "$persp_item"
    done
  done

  if [[ -n "$EXECUTION_PLAN" ]]; then
    echo "  📎 Inherited reviewer assignments from continued evidence: ${REVIEW_EVIDENCE_PARENT}" >&2
  fi
}

# 読み込み完了の印（multi-agent.sh の読み込み部が照合する。最後の行に置く）
_ma_part_loaded="multi-agent-continue-plan.sh"
