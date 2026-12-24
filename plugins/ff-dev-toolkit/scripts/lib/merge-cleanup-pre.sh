#!/usr/bin/env bash
# merge-cleanup.sh の構成ファイル: Step 0.6 から Step 2.7（保護パターン、PR 情報、呼び出し元、pre hook）。
#
# scripts/merge-cleanup.sh が、削除より前（Step 0.5 の直後）に 1 回 source する。
# 読めないときの停止は入口が行う。本文は分割前の連続した行。
# ここへ set / trap / source を足さない（本文中の set +e / set -e は分割前からある）。
# 末尾の _mc_part_loaded の行は読み込み完了の印。bash 3.2 互換。
# pipefail-inherited: merge-cleanup.sh が set -Eeuo pipefail の下で source する

# 以後の git の通信（fetch / pull / ls-remote / push）に、応答を待つ時間の上限を付ける
ff_git_network_limits

# ---- Step 0.6: 設定可能な保護ブランチパターン（`Issue #1056`） -------------------
#
# release/* は運用によって「長命な統合ブランチ」（保護が正しい）と「リリース単位の
# 作業ブランチ」（マージ後は用済み）に二分する。名前だけで前者と決めつけると、
# 後者の運用ではマージ済み release/* が永久に取り残される。既定は従来どおり
# release/* を保護し（後方互換）、FF_MERGE_CLEANUP_PROTECT_BRANCHES で変更できる:
#
#   FF_MERGE_CLEANUP_PROTECT_BRANCHES='release/*:lts/*'  ← ':' 区切りの glob
#   FF_MERGE_CLEANUP_PROTECT_BRANCHES='none'             ← 追加の保護なし
#
# develop / main / master / staging/* はハードコードのまま（設定でも外せない。
# Step 4 / 5 / 6 すべての最終防壁のため）。空文字列は未設定と同じ（既定を使う）。

PROTECT_EXTRA_PATTERNS=()
PROTECT_RAW="${FF_MERGE_CLEANUP_PROTECT_BRANCHES:-}"
if [ -z "$PROTECT_RAW" ]; then
  PROTECT_EXTRA_PATTERNS=('release/*')
elif [ "$PROTECT_RAW" = "none" ]; then
  : # 追加の保護なし（ハードコード分だけが残る）
else
  PROTECT_REST="${PROTECT_RAW}:"
  while [ -n "$PROTECT_REST" ]; do
    PROTECT_ITEM="${PROTECT_REST%%:*}"
    PROTECT_REST="${PROTECT_REST#*:}"
    if [ -z "$PROTECT_ITEM" ]; then
      # 空パターンを黙って落とすと「書いたのに保護されない」が起き、方向は逆でも
      # IGNORE_PATHS と同じ「指定と実挙動の乖離」なので同じく中断する（fail-closed）
      die "FF_MERGE_CLEANUP_PROTECT_BRANCHES に空のパターンがあります: '${PROTECT_RAW}'（先頭・末尾・連続する ':' を確認。追加の保護を無くす場合は 'none' を指定）"
    fi
    case "$PROTECT_ITEM" in
      [[:space:]]*|*[[:space:]])
        die "FF_MERGE_CLEANUP_PROTECT_BRANCHES のパターンに前後の空白があります: '${PROTECT_ITEM}' — ブランチ名は空白も含めて照合されるため、この指定は意図どおり保護しません"
        ;;
      *[$' \t\n\r\v\f']*)
        # ブランチ名に使えない ASCII の空白だけを拒む（全角の空白は使えるので [[:space:]] にしない）
        die "FF_MERGE_CLEANUP_PROTECT_BRANCHES のパターンの途中に空白があります: '${PROTECT_ITEM}' — 区切りは ':' です（例: 'release/*:lts/*'）。空白で区切ると全体が 1 つのパターンになり、release/* も含めて何も保護しません"
        ;;
      *\[*|*\]*)
        # release/[[:digit:]]* のような文字クラスは、クラス内の ':' が区切り文字と
        # 衝突して黙って分断される（エラーにならないまま保護が消える fail-open）。
        # 分断後の破片は往々にして「何にも一致しない」正当そうな見た目になるため、
        # 検出できるここで明示的に拒否する。
        die "FF_MERGE_CLEANUP_PROTECT_BRANCHES に文字クラス（[...]）を含むパターンがあります: '${PROTECT_ITEM}' — 文字クラスは ':' 区切りと衝突して黙って分断されるため未対応です。プレフィックス glob（release/* など）を使ってください"
        ;;
    esac
    PROTECT_EXTRA_PATTERNS+=("$PROTECT_ITEM")
  done
fi

# dry-run のサマリーへ、保護パターンの案内を足す。サマリーの外に書くと、finish.sh cleanup の
# 既定の表示（サマリー以降だけ）に載らない。リモートの一覧を取得できた回だけ呼ぶこと。
report_protect_patterns() { # <"name<TAB>oid" のリモート一覧>
  local names="" name="" pat="" hit="" base="" joined=""
  # 未設定なら既定の release/* なので名指ししない。一覧を読めない回も「無い」と言わない
  [ -z "$PROTECT_RAW" ] \
    || names="$(git for-each-ref --format='%(refname:lstrip=2)' refs/heads/ && cut -f1 "$1")" || names=""
  for pat in ${PROTECT_EXTRA_PATTERNS[@]+"${PROTECT_EXTRA_PATTERNS[@]}"}; do
    hit=1
    if [ -n "$names" ]; then
      hit=0
      while IFS= read -r name; do
        # shellcheck disable=SC2254
        case "$name" in $pat) hit=1; break ;; esac
      done <<< "$names"
      [ "$hit" = "1" ] || echo "- ℹ️ 保護パターン '${pat}' に一致するブランチはありません（区切りは ':' です。空白や ',' では区切れません）"
    fi
    # 案内は、一致したパターンに足す形にする。一致しないパターンは区切りの間違いかもしれず、どこで切るかも
    # 決められない（',' はブランチ名にも使える）。引き継がずに既定の release/* を残す形へ戻す
    case "${hit}:${pat}" in
      *:'release/*' | 0:*) base='release/*:' ;;
      *) joined="${joined}${pat}:" ;;
    esac
  done
  [ "${#DELETED_LEFTOVERS[@]}" -gt 0 ] || return 0
  echo "- 残したいブランチがあるときは、':' でつないで全部指定する: FF_MERGE_CLEANUP_PROTECT_BRANCHES=$(ff_shell_quote "${base}${joined}<ブランチ>")"
}

# ---- Step 0.7: マージ済み PR 照合上限（`Issue #835`） ---------------------------
#
# Step 5 の -D エスカレーションと Step 6 の取り残し照合が使う MERGED 一覧の
# 取得上限。大きめのリポジトリでは既定の 1000 件でも取得が長引くため設定可能に
# する。既定は従来どおり 1000（後方互換）。不正値は破壊的処理より前に中断する。

MERGED_PR_LIMIT="${FF_MERGE_CLEANUP_MERGED_PR_LIMIT:-1000}"
if ! [[ "$MERGED_PR_LIMIT" =~ ^[1-9][0-9]*$ ]]; then
  die "FF_MERGE_CLEANUP_MERGED_PR_LIMIT は正の整数で指定してください: '${MERGED_PR_LIMIT}'（既定 1000）"
fi

# ---- Step 1: 未コミット変更ガード -------------------------------------------

# 未追跡の計画書（.claude/plans/*.md）のみの判定と案内（Step 1 / Step 3 で共用。Issue `#3034`）。
# merge-cleanup-pre.sh は MC_PARTS で merge-cleanup-remote.sh より先に source される。
guarded_status_untracked_plans_only() {
  # $1: worktree path（空ならカレント）
  # FF_MERGE_CLEANUP_IGNORE_PATHS 適用後の残余を --untracked-files=all かつ NUL 区切り（-z）で
  # 展開し、非空・エラー/警告なし・全件が未追跡の `.claude/plans/<名>.md`（直下のみ・制御文字なし）の
  # ときだけ `?? .claude/plans/<名>.md` の一覧を stdout へ返して 0 を返す。
  local worktree="$1"
  (
    if [ "${#IGNORE_EXCLUDE_PATHSPECS[@]}" -eq 0 ]; then
      git -C "$worktree" status --porcelain -z --untracked-files=all 2>&1
    else
      git -C "$worktree" status --porcelain -z --untracked-files=all -- ':(top)' "${IGNORE_EXCLUDE_PATHSPECS[@]}" 2>&1
    fi && printf '__FF_STATUS_OK__\0'
  ) | {
    local ok=1 found=0 saw_ok=0 list="" rec="" rel="" nl=$'\n'
    while IFS= read -r -d '' rec || [ -n "$rec" ]; do
      if [ "$saw_ok" -eq 1 ]; then
        ok=0
        continue
      fi
      if [ "$rec" = "__FF_STATUS_OK__" ]; then
        saw_ok=1
        continue
      fi
      case "$rec" in
        '?? .claude/plans/'?*.md)
          rel="${rec#'?? .claude/plans/'}"
          if [[ "$rel" == */* || "$rel" == *[[:cntrl:]]* ]]; then
            ok=0
          else
            found=1
            if [ -n "$list" ]; then
              list="${list}${nl}${rec}"
            else
              list="$rec"
            fi
          fi
          ;;
        *) ok=0 ;;
      esac
    done
    [ "$saw_ok" -eq 1 ] && [ "$ok" -eq 1 ] && [ "$found" -eq 1 ] || exit 1
    printf '%s\n' "$list"
  }
}

print_untracked_plans_cleanup_guidance() {
  # $1: guarded_status_untracked_plans_only が返した `?? .claude/plans/<名>.md` の一覧。
  # 検出した計画書パスへ絞った除外例を組み立て、他 worktree の別計画書まで誤除外しないようにする。
  # パスに `:` や glob メタ文字を含む場合は広域 `.claude/plans/**` を案内せず、例示行だけを省く。
  local plans_status="${1:-}" rest="" line="" path="" plans_ignore="" exact_ok=1 suggested_ignore="" example_suffix=""
  if [ -n "$plans_status" ]; then
    rest="${plans_status}"$'\n'
    while [ -n "$rest" ]; do
      line="${rest%%$'\n'*}"
      rest="${rest#*$'\n'}"
      [ -n "$line" ] || continue
      path="${line#'?? '}"
      case "$path" in
        *:*|*\**|*\?*|*\[*|*\]*|*\\*)
          exact_ok=0
          break
          ;;
        *)
          plans_ignore="${plans_ignore:+${plans_ignore}:}${path}"
          ;;
      esac
    done
  else
    exact_ok=0
  fi
  if [ "$exact_ok" -eq 1 ] && [ -n "$plans_ignore" ]; then
    if [ -n "$IGNORE_RAW" ]; then
      suggested_ignore="${IGNORE_RAW}:${plans_ignore}"
    else
      suggested_ignore="$plans_ignore"
    fi
    example_suffix="（例: FF_MERGE_CLEANUP_IGNORE_PATHS=$(ff_shell_quote "$suggested_ignore")）"
  fi
  echo "未コミット変更は未追跡の計画書（.claude/plans/*.md）だけです。計画書はリポジトリの方針で版管理の対象であり、.gitignore へは追加しません。"
  echo "次のどちらかを選んでください:"
  echo "  (1) この作業の計画書なら、commit に含めてから再実行する（元ブランチまたは別 PR でコミット）"
  echo "  (2) 別の作業の計画書なら触れずに、環境変数 FF_MERGE_CLEANUP_IGNORE_PATHS で除外して再実行する${example_suffix}"
  echo "勝手に git restore / git clean は実行しません。"
  if [ -n "$IGNORE_RAW" ]; then
    echo "現在の FF_MERGE_CLEANUP_IGNORE_PATHS: '${IGNORE_RAW}' — 上の変更はこの指定に一致していません。"
  fi
}

# git の失敗を「変更なし」と読み替えない。ここが fail-open だと、dirty な作業ツリーで
# ガードが素通りして worktree 削除まで進む。
GUARD_ERR_STEP1="$WORK_TMP/guard_status_error.step1"
DIRTY_STATUS=""
if ! DIRTY_STATUS="$(guarded_status "" 2>"$GUARD_ERR_STEP1")"; then
  die "未コミット変更の確認に失敗しました: $(guard_status_error_text "$GUARD_ERR_STEP1")"
fi

# exit 0 でも stderr に出力があれば、作業ツリーを完全には走査できていない可能性がある
# （`warning: could not open directory …: Permission denied` は、その配下の未追跡
# ファイルを列挙できないまま exit 0 になる）。旧実装では stderr が端末へ直接出ていて
# 少なくとも目に入ったので、判定は変えずに可視性だけ戻す。
DIRTY_STATUS_STDERR="$(guard_status_error_raw "$GUARD_ERR_STEP1")"
if [ -n "$DIRTY_STATUS_STDERR" ]; then
  echo "⚠️ git status が警告を出しました（作業ツリーを完全に走査できていない可能性があります）:"
  printf '%s\n' "$DIRTY_STATUS_STDERR" | sed 's/^/   /'
fi

report_ignored_changes "" ""

# dirty での中断判定は Step 2 の後まで保留する（`Issue #758` / `#749`）。呼び出し元が
# base でも PR head でもないブランチ（= 他セッションの作業ブランチの可能性）を
# 保持している場合、本スクリプトはブランチを一切切り替えないモードで続行するため、
# dirty でも呼び出し元の作業ツリーには触れない。base / PR head を保持している
# 場合は従来どおり中断する。どちらかは PR 情報（base / head 名）が無いと決まらない。
CALLER_DIRTY=0
if [ -n "$DIRTY_STATUS" ]; then
  CALLER_DIRTY=1
fi

# ---- Step 2: 対象 PR の情報取得（MERGED でなければここで中断） -----------------

GH_OUT=""
if [ -n "$github_input" ]; then
  jq -n --arg repository "$github_repository" --argjson pr "$PR_NUM" '{repository:$repository,pr:$pr}' >"$WORK_TMP/github-scope.json" || exit 2
  github_file_read "$github_input" cleanup.pr "$WORK_TMP/github-scope.json" cleanup-pr "$WORK_TMP/github-position.json" >"$WORK_TMP/github-pr.json" || exit 2
  for github_field in state headRefName baseRefName; do
    if ! jq -e ".$github_field | type == \"string\" and length > 0" "$WORK_TMP/github-pr.json" >/dev/null; then
      _github_input_error cleanup.pr "required field: $github_field"; exit 2
    fi
  done
  if ! jq -e '(.isCrossRepository | type == "boolean") and (.title | type == "string")' "$WORK_TMP/github-pr.json" >/dev/null; then
    _github_input_error cleanup.pr 'required field: isCrossRepository/title'; exit 2
  fi
  GH_OUT="$(cat "$WORK_TMP/github-pr.json")"
else
  mc_pr_rc=0
  GH_OUT="$(gh pr view "$PR_NUM" --json headRefName,headRefOid,state,baseRefName,title,isCrossRepository 2>&1)" || mc_pr_rc=$?
  if [ "$mc_pr_rc" -ne 0 ]; then
    if ff_gh_is_graphql_unavailable "$GH_OUT"; then
      mc_rest_err="$WORK_TMP/pr-view-rest.err"
      if GH_OUT="$(ff_gh_rest_pr_view "$PR_NUM" "" "$PWD" "$mc_rest_err")"; then
        echo "ℹ️  GraphQL が利用できないため REST API で PR #${PR_NUM} の情報を取得しました。" >&2
      else
        mc_rest_msg="$(cat "$mc_rest_err" 2>/dev/null || true)"
        die "gh pr view（GraphQL）が利用できず、REST API フォールバックも失敗しました: ${mc_rest_msg:-不明}。$(ff_gh_github_input_hint cleanup)"
      fi
    else
      die "gh pr view が失敗しました: ${GH_OUT}（ネットワーク / 認証 / gh CLI 設定を確認してください）"
    fi
  fi
fi

PR_STATE="$(printf '%s' "$GH_OUT" | jq -r '.state')"
PR_HEAD="$(printf '%s' "$GH_OUT" | jq -r '.headRefName')"
PR_HEAD_OID="$(printf '%s' "$GH_OUT" | jq -r '.headRefOid')"
PR_BASE="$(printf '%s' "$GH_OUT" | jq -r '.baseRefName')"
PR_TITLE="$(printf '%s' "$GH_OUT" | jq -r '.title')"
PR_CROSS_REPO="$(printf '%s' "$GH_OUT" | jq -r '.isCrossRepository')"

[ -n "$PR_HEAD" ] && [ "$PR_HEAD" != "null" ] || die "PR #$PR_NUM の headRefName が取得できません: $GH_OUT"
[ -n "$PR_BASE" ] && [ "$PR_BASE" != "null" ] || die "PR #$PR_NUM の baseRefName が取得できません: $GH_OUT"

# headRefOid は Step 4 の --force-with-lease のアンカー。未検証のまま渡すと
# 「権限 / ネットワーク / ブランチ保護ルールを確認」という的外れな案内になる（真因は
# 「照合すべき OID が無い」ことで、どの選択肢にも含まれない）。壊れ方は 2 通りで、
# 実際に来るのは前者だけ:
#   - "null": jq -r が JSON null を文字列化した値。git が object name として解析できず
#     push は `stale info` にもマッチせず rc=1 になる
#   - 空文字列: --force-with-lease=<ref>: は「ref は存在しないはず」という別の意味に
#     なり、lease 拒否（= マージ後 push あり）として誤報される。jq -r が空を返す経路は
#     無いので実質到達不能だが、保険で同じ扱いにする
# ここでは die しない — 名前 / base と違い、これが欠けても止まるのは Step 4 の
# リモート削除だけで、[gone] 掃除・トランスクリプト回収・取り残し検証は成立する。
# Step 4 で `skipped_guard_unavailable` と同じ「ガード情報が構成できない → 削除だけ
# スキップして PARTIAL で続行」へ落とす（判断軸は ACE-166-1）。
PR_HEAD_OID_OK=1
if [ -z "$PR_HEAD_OID" ] || [ "$PR_HEAD_OID" = "null" ]; then
  PR_HEAD_OID_OK=0
fi

if [ "$PR_STATE" != "MERGED" ]; then
  die "PR #$PR_NUM は $PR_STATE 状態です（MERGED ではない）。番号の誤りの可能性があるため、破壊的処理に入る前に中断します。"
fi

if is_protected_branch "$PR_HEAD"; then
  die "PR #$PR_NUM のヘッドブランチが保護対象です ($PR_HEAD)。誤操作防止のため中断します。"
fi

# ---- Step 2.5: 呼び出し元ブランチの判定（switch なし掃除モード。`#758` / `#749`） ---
#
# 呼び出し元が base でも PR head でもない名前付きブランチにいる場合、そのブランチは
# 他セッションの作業ブランチの可能性がある。Step 3 で base へ switch すると他人の
# 作業を勝手に切り替えることになるため、**切り替えを伴わない掃除モード**へ落とす:
#   - base への復帰・pull は行わない（base の最新化は checkout 不要な
#     `git fetch origin <base>:<base>` を試み、拒否されたらスキップして報告）
#   - リモート削除・[gone] 掃除・worktree 削除・取り残し検証は通常どおり実施
#   - 未実施の項目はサマリーで名指しする
# detached HEAD の linked worktree は、base へ戻すべき作業ブランチが無いため
# switch なし掃除モードにする。他の worktree の base を取り上げない。

CURRENT_BRANCH_BEFORE="$(git branch --show-current)" \
  || die "呼び出し元のブランチを取得できません。cleanup を中断します。"
NO_SWITCH_MODE=0
BASE_FF_NOTE=""
if [ -n "$CURRENT_BRANCH_BEFORE" ] \
  && [ "$CURRENT_BRANCH_BEFORE" != "$PR_BASE" ] \
  && [ "$CURRENT_BRANCH_BEFORE" != "$PR_HEAD" ]; then
  NO_SWITCH_MODE=1
elif [ -z "$CURRENT_BRANCH_BEFORE" ]; then
  if is_linked_worktree; then
    NO_SWITCH_MODE=1
  else
    LINKED_WORKTREE_RC=$?
    [ "$LINKED_WORKTREE_RC" -eq 1 ] || die "呼び出し元の worktree 構成を取得できません。cleanup を中断します。"
  fi
fi

# ---- Step 2.6: 対象 PR の worktree を cwd にした起動の処理（Issue `#3054`） ---
#
# マージ直後に PR の linked worktree のまま cleanup を呼ぶ動線がある。
# ここで無条件に中断して main tree へ案内すると、他セッションの checkout に触れるか、
# 呼び出し側が毎回手動で退避・再実行する往復が生じる。
# 次の 3 条件をすべて満たすときは中断せず、この worktree を origin/<base> の
# detached HEAD へ切り替えてから switch なし掃除モードへ進む（他 worktree の checkout
# は変更せず、この worktree 自体は残し、PR head のリモート・ローカルブランチを掃除する）:
#   1. PR が MERGED（Step 2 で検証済み）
#   2. 作業ツリーが clean（Step 1 と同じ未コミット変更ガード判定、かつ status 警告なし）
#   3. git fetch origin <base>（および git switch --detach）に成功
# どれかを満たさないときは破壊的処理の前に中断し、main tree への cd ではなく、
# 「この worktree で detach してから再実行する」コマンドを案内する。
#
# 検出は「cwd が linked worktree」かつ「その worktree が対象 PR の head を保持」に
# 限る（main worktree・別ブランチ・detached HEAD の linked worktree は対象外）。
#
# 自分を detach する本体（detach_caller_to_origin_base）は、メインのチェックアウトから
# 起動し、base を別の worktree が保持している回も Step 3 で使う（Issue `#3244`）。
IN_PR_WORKTREE=0
CALLER_DETACHED=0
CALLER_DETACH_LABEL=""
CALLER_DETACH_ORIG=""
CALLER_DETACH_LOST=0
CALLER_DETACH_DRY_BASE_OID=""
if [ "$CURRENT_BRANCH_BEFORE" = "$PR_HEAD" ]; then
  _mc_lwt_rc=0
  is_linked_worktree || _mc_lwt_rc=$?
  if [ "$_mc_lwt_rc" -eq 0 ]; then
    IN_PR_WORKTREE=1
  elif [ "$_mc_lwt_rc" -ne 1 ]; then
    die "呼び出し元の worktree 構成を取得できません。cleanup を中断します。"
  fi
fi

print_caller_detach_guidance() {
  local action_prefix="${1:-この worktree で detach してから同じコマンドを再実行してください:}"
  local rerun_cmd="bash $(ff_shell_quote "$(script_self_path)")"
  local extra_wt=""
  if [ "$DRY_RUN" = "1" ]; then
    rerun_cmd="${rerun_cmd} --dry-run"
  fi
  if [ -n "${github_input:-}" ]; then
    rerun_cmd="${rerun_cmd} --github-input $(ff_shell_quote "$github_input")"
  fi
  if [ "$DETACH_BASE_WORKTREE" = "1" ]; then
    rerun_cmd="${rerun_cmd} --detach-base-worktree"
  fi
  if [ "${#EXTRA_WORKTREE_BRANCHES[@]}" -gt 0 ]; then
    for extra_wt in "${EXTRA_WORKTREE_BRANCHES[@]}"; do
      rerun_cmd="${rerun_cmd} --worktree-branch $(ff_shell_quote "$extra_wt")"
    done
  fi
  rerun_cmd="${rerun_cmd} ${PR_NUM}"
  echo ""
  echo "$action_prefix"
  if [ "$DRY_RUN" = "1" ]; then
    printf '  %s\n' "$rerun_cmd"
    echo "（手動で detach してから --dry-run で確認する場合）"
  fi
  printf '  git fetch origin %s && git switch --no-overwrite-ignore --detach %s && %s\n' \
    "$(ff_shell_quote "+refs/heads/${PR_BASE}:refs/remotes/origin/${PR_BASE}")" \
    "$(ff_shell_quote "refs/remotes/origin/${PR_BASE}")" \
    "$rerun_cmd"
}

detach_caller_to_origin_base() {
  # $1: 呼び出し元の呼び名（メッセージ用）
  # 呼び出し元を origin/<base> の detached HEAD へ移し、switch なし掃除モードにする。
  # 失敗したら破壊的処理の前に中断する。dry-run は予定だけを出して ref も HEAD も変えない。
  local label="$1" orig="" ls_out="" fetch_out="" switch_out=""
  orig="$CURRENT_BRANCH_BEFORE"
  if [ -z "$orig" ]; then
    orig="$(git rev-parse --short HEAD)" || die "呼び出し元の HEAD を取得できません。cleanup を中断します。"
    orig="detached HEAD ${orig}"
    # どのブランチ・タグにも載っていないコミットは、HEAD が離れると辿れなくなる。掃除の前に数える
    CALLER_DETACH_LOST="$(git rev-list --count HEAD --not --branches --tags --remotes)" \
      || die "呼び出し元の HEAD だけにあるコミットを確認できません。cleanup を中断します。"
  fi
  CALLER_DETACH_LABEL="$label"
  if [ "$DRY_RUN" = "1" ]; then
    if ! ls_out="$(LC_ALL=C git ls-remote --exit-code --heads origin "refs/heads/${PR_BASE}" 2>&1)"; then
      echo "❌ ${label} を detach する前の origin/${PR_BASE} 確認に失敗しました。"
      echo "   原因:"
      if [ -n "$ls_out" ]; then
        printf '%s\n' "$ls_out" | sed 's/^/     /'
      else
        echo "     origin に refs/heads/${PR_BASE} が見つかりません。"
      fi
      echo "   破壊的処理の前に中断します（detach・リモートブランチ・ローカルブランチ・worktree の変更は何も行っていません）。"
      print_caller_detach_guidance "ネットワーク・リモートを確認したあと、この worktree で同じコマンドを再実行してください:"
      exit 1
    fi
    CALLER_DETACH_DRY_BASE_OID="$(printf '%s\n' "$ls_out" | awk 'NR == 1 && $1 ~ /^[0-9a-fA-F]{40,64}$/ { print $1 }')"
    dry_run_skip "git fetch origin +refs/heads/${PR_BASE}:refs/remotes/origin/${PR_BASE} && git switch --no-overwrite-ignore --detach refs/remotes/origin/${PR_BASE}"
    CALLER_DETACHED=1
    CALLER_DETACH_ORIG="$orig"
    NO_SWITCH_MODE=1
  else
    # bare clone 等 remote.origin.fetch が未設定の構成でも refs/remotes/origin/<base> を確実に更新する refspec を使う
    if ! fetch_out="$(git fetch origin "+refs/heads/${PR_BASE}:refs/remotes/origin/${PR_BASE}" 2>&1)"; then
      echo "❌ ${label} を detach する前の git fetch origin ${PR_BASE} に失敗しました。"
      echo "   原因:"
      printf '%s\n' "$fetch_out" | sed 's/^/     /'
      echo "   破壊的処理の前に中断します（detach・リモートブランチ・ローカルブランチ・worktree の変更は何も行っていません）。"
      print_caller_detach_guidance "ネットワーク・リモートを確認したあと、この worktree で detach してから同じコマンドを再実行してください:"
      exit 1
    fi

    if ! switch_out="$(git switch --no-overwrite-ignore --detach "refs/remotes/origin/${PR_BASE}" 2>&1)"; then
      echo "❌ ${label} の detached HEAD への切り替えに失敗しました。"
      echo "   原因:"
      printf '%s\n' "$switch_out" | sed 's/^/     /'
      echo "   破壊的処理の前に中断します（リモートブランチ・ローカルブランチ・worktree の削除は何も行っていません）。"
      print_caller_detach_guidance "原因を取り除いたあと、この worktree で detach してから同じコマンドを再実行してください:"
      exit 1
    fi

    CALLER_DETACHED=1
    CALLER_DETACH_ORIG="$orig"
    CURRENT_BRANCH_BEFORE=""
    NO_SWITCH_MODE=1
    # detached HEAD から離れる回は、git が出す「置き去りになるコミット」の警告を落とさない
    printf '%s\n' "$switch_out"
    echo "ℹ️ ${label} を origin/${PR_BASE} の detached HEAD へ切り替えました（元のブランチ: ${CALLER_DETACH_ORIG}）。"
    echo "   他の worktree には触れず、switch なし掃除モードで続行します。"
  fi
}

if [ "$IN_PR_WORKTREE" = "1" ]; then
  if [ "$CALLER_DIRTY" = "1" ] || [ -n "$DIRTY_STATUS_STDERR" ]; then
    if [ "$CALLER_DIRTY" = "1" ]; then
      DIRTY_ALL_STATUS=""
      DIRTY_PLANS_ONLY=0
      if [ -z "$DIRTY_STATUS_STDERR" ] && DIRTY_ALL_STATUS="$(guarded_status_untracked_plans_only "")"; then
        DIRTY_PLANS_ONLY=1
      fi
      echo "❌ 対象 PR (${PR_HEAD}) の linked worktree を cwd にして実行していますが、未コミットの変更があるため自動で detach できません: ${REPO_ROOT}"
      echo "   破壊的処理の前に中断します（detach・リモートブランチ・ローカルブランチ・worktree の変更は何も行っていません）。"
      if [ "$DIRTY_PLANS_ONLY" = "1" ]; then
        printf '%s\n' "$DIRTY_ALL_STATUS"
        echo ""
        print_untracked_plans_cleanup_guidance "$DIRTY_ALL_STATUS"
      else
        printf '%s\n' "$DIRTY_STATUS"
        echo ""
        echo "勝手に git restore / git clean は実行しません。"
        if [ -z "$IGNORE_RAW" ]; then
          echo "常駐ツールが書き続けるパスなら FF_MERGE_CLEANUP_IGNORE_PATHS で対象外にできます。"
        else
          echo "現在の FF_MERGE_CLEANUP_IGNORE_PATHS: '${IGNORE_RAW}' — 上の変更はこの指定に一致していません。"
        fi
      fi
      print_caller_detach_guidance "未コミット変更を片付けたあと、この worktree で detach してから同じコマンドを再実行してください:"
    else
      echo "❌ 対象 PR (${PR_HEAD}) の linked worktree を cwd にして実行していますが、git status に警告が出たため clean 確認ができず自動で detach できません: ${REPO_ROOT}"
      echo "   破壊的処理の前に中断します（detach・リモートブランチ・ローカルブランチ・worktree の変更は何も行っていません）。"
      print_caller_detach_guidance "状態を確認したあと、この worktree で detach してから同じコマンドを再実行してください:"
    fi
    exit 1
  fi

  detach_caller_to_origin_base "対象 PR (${PR_HEAD}) の linked worktree"
fi

if [ "$CALLER_DIRTY" = "1" ]; then
  if [ "$NO_SWITCH_MODE" = "1" ]; then
    # このモードでは呼び出し元のブランチも作業ツリーも一切触らないため、dirty を
    # 理由に全体を止めない（止めると cleanup の実体を毎回手作業で再現することになる。
    # `#749` の実測）。変更に触れないことと、base 復帰を行わないことだけ明示する。
    echo "⚠️ 未コミットの変更がありますが、呼び出し元は base でも PR head でもない '${CURRENT_BRANCH_BEFORE:-（detached HEAD）}' を保持しています。"
    echo "   ブランチ切り替えを伴わない掃除モードで続行します（下の変更には一切触れません）:"
    printf '%s\n' "$DIRTY_STATUS" | sed 's/^/   /'
  else
    DIRTY_ALL_STATUS=""
    DIRTY_PLANS_ONLY=0
    if [ -z "$DIRTY_STATUS_STDERR" ] && DIRTY_ALL_STATUS="$(guarded_status_untracked_plans_only "")"; then
      DIRTY_PLANS_ONLY=1
    fi
    echo "❌ 未コミットの変更があります。cleanup を中断します。"
    if [ "$DIRTY_PLANS_ONLY" = "1" ]; then
      printf '%s\n' "$DIRTY_ALL_STATUS"
      echo ""
      print_untracked_plans_cleanup_guidance "$DIRTY_ALL_STATUS"
    else
      printf '%s\n' "$DIRTY_STATUS"
      echo ""
      echo "対応方針（ユーザーが分類して判断）:"
      echo "  1. 作業ブランチで commit し損ねた変更 → 元ブランチに戻して commit / 別 PR 化"
      echo "  2. ツール / 設定（.claude/, scripts/ 等） → chore PR or .gitignore 追記"
      echo "  3. ビルド成果物（dist/, .next/, target/, node_modules/） → .gitignore 追記提案"
      echo "勝手に git restore / git clean は実行しません。"
      if [ -z "$IGNORE_RAW" ]; then
        echo "常駐ツールが書き続けるパスなら FF_MERGE_CLEANUP_IGNORE_PATHS で対象外にできます。"
      else
        # 設定済みの利用者に「設定できます」と案内すると、効いていないのかと読める
        echo "現在の FF_MERGE_CLEANUP_IGNORE_PATHS: '${IGNORE_RAW}' — 上の変更はこの指定に一致していません。"
      fi
    fi
    exit 1
  fi
fi

# ---- Step 2.7: optional pre-merge-cleanup hook -------------------------------

HOOK="$REPO_ROOT/.claude/hooks/pre-merge-cleanup.sh"
if [ -f "$HOOK" ]; then
  if [ "$DRY_RUN" = "1" ]; then
    # hook は project 固有の破壊的処理（DDEV stop・キャッシュ削除など）の差し込み口で、
    # 何をするかはこちらからは分からない。dry-run では起動しない。
    dry_run_skip "pre-merge-cleanup hook の実行: ${HOOK}"
  elif [ -x "$HOOK" ]; then
    echo "▶ running $HOOK"
    "$HOOK" || die "pre-merge-cleanup hook が失敗しました。cleanup を中断します。"
    if [ "$NO_SWITCH_MODE" = "1" ]; then
      # switch なし掃除モードの契約は「呼び出し元のブランチに触れない」。hook が
      # ブランチを切り替えていたら、この契約を以降のステップで守れないため中断する
      HOOK_BRANCH_NOW="$(git branch --show-current)"
      if [ "$HOOK_BRANCH_NOW" != "$CURRENT_BRANCH_BEFORE" ]; then
        die "pre-merge-cleanup hook が呼び出し元のブランチを '${CURRENT_BRANCH_BEFORE:-（detached HEAD）}' から '${HOOK_BRANCH_NOW:-（detached）}' へ切り替えました。switch なし掃除モードの契約（呼び出し元のブランチに触れない）を守れないため中断します。hook を修正するか、base か PR head のブランチから再実行してください。"
      fi
    fi
  else
    echo "⚠️ $HOOK は実行可能ではありません（chmod +x してください）。スキップします。"
  fi
fi

_mc_part_loaded="merge-cleanup-pre.sh"
