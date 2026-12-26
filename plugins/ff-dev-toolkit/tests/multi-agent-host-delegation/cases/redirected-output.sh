# shellcheck shell=bash
# pipefail-inherited: 呼び出し元の verify.sh が set -euo pipefail の下で source する
# 既定の出力先が祖先の権限で断られる checkout でも 1 回目の起動で始まり、表示されたコマンドで
# 委譲の往復が閉じること（Issue `#3416`）。入口は利用者と同じ multi-review.sh。
echo "-- (32) 既定の出力先が祖先の権限で断られる checkout --"

redirect_place() { # <stderr の写し>。切り替え先として表示されたパス
  sed -n 's/^   This run uses a new private directory instead: //p' "$1"
}
redirect_places() { # 本人側に作られた置き場の数
  local entry n=0
  for entry in "$RD_HOME/.config/ff-dev-toolkit/review"/*; do
    [[ -d "$entry" ]] || continue
    n=$((n + 1))
  done
  echo "$n"
}

if [[ ! -d /tmp || ! -k /tmp || ! -w /tmp ]]; then
  ok "(32) 共有書込の祖先は、sticky で書ける /tmp があるときだけ作れる（この環境では測らない）"
else
  # mktemp の 700 の下では、上の本人専用ディレクトリが 777 を打ち消す。/tmp 直下に置く。
  # 名前には「確かめられなかった」と読める語を入れる。拒否の理由はパスを含む文で届くので、
  # 文の全体から語を探す判定に戻すと、切り替わらなくなる。
  RD_BAD="$(mktemp -d '/tmp/ff cannot verify, could not be verified.XXXXXX')"
  RD_HOME="$(mktemp -d /tmp/ff-redirect-home.XXXXXX)"
  RD_BAD="$(CDPATH='' cd -P -- "$RD_BAD" && pwd -P)"
  RD_HOME="$(CDPATH='' cd -P -- "$RD_HOME" && pwd -P)"
  RD_REPO="$RD_BAD/repo"
  git clone -q --no-hardlinks "$REPO" "$RD_REPO"
  git -C "$RD_REPO" config commit.gpgsign false
  git -C "$RD_REPO" branch -q develop origin/develop
  # 印の無い中身がある固定の置き場（この状態で毎回止まっていた）と、旧版が残した既定の出力先
  RD_OLD="$RD_HOME/.config/ff-dev-toolkit/tmp/review-output"
  (umask 077; mkdir -p "$RD_OLD"; printf 'old\n' > "$RD_OLD/old.md")
  mkdir "$RD_REPO/.review-results"
  chmod 755 "$RD_REPO/.review-results"
  printf 'old\n' > "$RD_REPO/.review-results/old.md"
  chmod 777 "$RD_BAD"

  rd_saved_entry="${MA_ENTRY:-}"
  MA_ENTRY="$PLUGIN_ROOT/scripts/multi-review.sh"
  RUN_MA_ENV=("HOME=$RD_HOME")
  cd "$RD_REPO"

  PROMPT_FILE=""
  RESPONSE_FILE=""
  run_ma redirect-launch --mode cross-model --perspective code-review --base develop --cli claude-code --delegate-to-host
  RD_PLACE="$(redirect_place "$RUN_ERR")"
  if [[ "$RUN_RC" -eq 3 && "$RD_PLACE" == "$RD_HOME/.config/ff-dev-toolkit/review/"* \
        && -f "$RD_PLACE/.multi-agent-output-owner" && -f "$RD_PLACE/integrated-report.md" \
        && "$RESPONSE_FILE" == "$RD_PLACE/"* ]] \
     && grep -qF "cannot be used: ancestor is writable by another user: ${RD_BAD}" "$RUN_ERR"; then
    ok "(32) --output-dir なしの起動が、表示した新しいフォルダーで始まる"
  else
    bad "(32) --output-dir なしの起動が新しいフォルダーで始まらない（rc=${RUN_RC} place=${RD_PLACE:-<none>}）"
    sed 's/^/    | /' "$RUN_ERR" >&2
  fi
  if [[ "$(cat "$RD_REPO/.review-results/old.md")" == old && "$(cat "$RD_OLD/old.md")" == old \
        && ! -e "$RD_REPO/.review-results/.multi-agent-output-owner" && ! -e "$RD_OLD/.multi-agent-output-owner" ]]; then
    ok "(32) 前からある既定の出力先と固定の置き場には触らない"
  else
    bad "(32) 前からある出力先を変えた"
  fi

  # 表示されたコマンドを、書き足さずにそのまま実行する。--output-dir が落ちていると、
  # また別の新しいフォルダーへ行って応答が採用されない。
  RD_CMD="$(awk '/^   Re-run command \(it names the directory this run chose\):$/ { getline; sub(/^ +/, ""); print; exit }' "$RUN_ERR")"
  if [[ -n "$RD_PLACE" ]] && grep -qF -- "--output-dir ${RD_PLACE} --resume" "$RD_PLACE/integrated-report.md"; then
    ok "(32) 途中のレポートも、再実行に使う --output-dir を名指しする"
  else
    bad "(32) 途中のレポートに --output-dir の案内が無い"
  fi
  if [[ -n "$RESPONSE_FILE" ]]; then
    printf -- '- Critical: 0\n- Important: 0\n- Finding: adopted through the printed command\n- verdict: none\n' > "$RESPONSE_FILE"
  fi
  OUT_N=$((OUT_N + 1))
  RUN_ERR="$TMP/err.${OUT_N}.redirect-resume"
  RUN_RC=0
  run_isolated PATH="$STUB_PATH" HOME="$RD_HOME" FF_DEV_TOOLKIT_ROOT="$PLUGIN_ROOT" \
    bash -c "${RD_CMD:-exit 97}" > "$TMP/out.${OUT_N}.redirect-resume" 2> "$RUN_ERR" || RUN_RC=$?
  if [[ "$RUN_RC" -eq 0 && "$(redirect_places)" -eq 1 ]] \
     && grep -qF 'adopted through the printed command' "$RD_PLACE/integrated-report.md" \
     && ! grep -qF 'uses a new private directory instead' "$RUN_ERR"; then
    ok "(32) 表示された再実行コマンドで、同じフォルダーの応答が採用される"
  else
    bad "(32) 表示された再実行コマンドで往復が閉じない（rc=${RUN_RC} places=$(redirect_places) cmd=${RD_CMD:-<none>}）"
    sed 's/^/    | /' "$RUN_ERR" >&2
  fi

  # 前の実行の結果が要る指定は、空の新しいフォルダーへ黙って移さない。
  for rd_operation in --resume --archive-only; do
    rd_before="$(redirect_places)"
    if [[ "$rd_operation" == --resume ]]; then
      run_ma redirect-needs-place --mode cross-model --perspective code-review --base develop --cli claude-code --delegate-to-host --resume
    else
      run_ma redirect-needs-place --base develop --archive-only
    fi
    if [[ "$RUN_RC" -ne 0 && "$RUN_RC" -ne 3 && "$(redirect_places)" -eq "$rd_before" ]] \
       && grep -qF "Next: ${rd_operation} needs the output directory of the earlier run. Add --output-dir" "$RUN_ERR" \
       && ! grep -qF 'uses a new private directory instead' "$RUN_ERR"; then
      ok "(32) 出力先を省いた ${rd_operation} は、必要な --output-dir を案内して止まる"
    else
      bad "(32) 出力先を省いた ${rd_operation} の扱いが違う（rc=${RUN_RC} places=${rd_before}→$(redirect_places)）"
      sed 's/^/    | /' "$RUN_ERR" >&2
    fi
  done
  run_ma redirect-archive --base develop --archive-only --output-dir "$RD_PLACE"
  if [[ "$RUN_RC" -eq 0 && ! -e "$RD_PLACE/integrated-report.md" ]] \
     && compgen -G "$RD_PLACE/.prev-*/integrated-report.md" > /dev/null; then
    ok "(32) 表示されたフォルダーを渡した --archive-only が、その結果を退避する"
  else
    bad "(32) 表示されたフォルダーの結果を退避できない（rc=${RUN_RC}）"
    sed 's/^/    | /' "$RUN_ERR" >&2
  fi

  # 指定した出力先が断られた回は止まり、使っていない新しいフォルダーを名指しする。
  rd_before="$(redirect_places)"
  run_ma redirect-explicit --mode cross-model --perspective code-review --base develop --cli codex-cli --output-dir "$RD_BAD/elsewhere"
  rd_named="$(sed -n 's/^       Next: --output-dir \(.*\) passes the output boundary (checked before this line was printed)\.$/\1/p' "$RUN_ERR")"
  if [[ "$RUN_RC" -ne 0 && "$rd_named" == "$RD_HOME/.config/ff-dev-toolkit/review/"* && -d "$rd_named" \
        && "$rd_named" != "$RD_PLACE" && "$(redirect_places)" -eq $((rd_before + 1)) && ! -e "$RD_BAD/elsewhere" ]]; then
    ok "(32) 断られた --output-dir は止まり、新しいフォルダーを 1 つだけ案内する"
  else
    bad "(32) 断られた --output-dir の案内が違う（rc=${RUN_RC} named=${rd_named:-<none>} places=${rd_before}→$(redirect_places)）"
    sed 's/^/    | /' "$RUN_ERR" >&2
  fi
  run_ma redirect-named --mode cross-model --perspective code-review --base develop --cli codex-cli --output-dir "${rd_named:-$RD_BAD/none}"
  if [[ "$RUN_RC" -eq 0 && -n "$rd_named" && -f "$rd_named/integrated-report.md" ]]; then
    ok "(32) 案内されたフォルダーを渡すと、そのままレビューが終わる"
  else
    bad "(32) 案内されたフォルダーで始まらない（rc=${RUN_RC}）"
    sed 's/^/    | /' "$RUN_ERR" >&2
  fi

  # 既定の場所が symlink でも、祖先の拒否と重なった回は切り替える。リンクも指し先も変えない。
  mv "$RD_REPO/.review-results" "$RD_REPO/.old-results"
  ln -s "$RD_REPO/.old-results" "$RD_REPO/.review-results"
  run_ma redirect-symlink --mode cross-model --perspective code-review --base develop --cli codex-cli
  RD_PLACE="$(redirect_place "$RUN_ERR")"
  if [[ "$RUN_RC" -eq 0 && -n "$RD_PLACE" && -f "$RD_PLACE/integrated-report.md" \
        && -L "$RD_REPO/.review-results" && "$(ls -A "$RD_REPO/.old-results")" == old.md ]]; then
    ok "(32) 既定の場所が symlink でも切り替わり、リンクも指し先も変えない"
  else
    bad "(32) 既定の場所が symlink の回の扱いが違う（rc=${RUN_RC} place=${RD_PLACE:-<none>}）"
    sed 's/^/    | /' "$RUN_ERR" >&2
  fi
  rm "$RD_REPO/.review-results"
  mv "$RD_REPO/.old-results" "$RD_REPO/.review-results"

  # 本人側も通らないときは、今までどおり止まる。
  chmod 777 "$RD_HOME"
  rd_before="$(redirect_places)"
  run_ma redirect-nowhere --mode cross-model --perspective code-review --base develop --cli codex-cli
  if [[ "$RUN_RC" -ne 0 && "$(redirect_places)" -eq "$rd_before" ]] \
     && grep -qF "ancestor is writable by another user: ${RD_BAD}" "$RUN_ERR" \
     && grep -qF 'no directory that passes the output boundary could be named' "$RUN_ERR" \
     && ! grep -qF 'uses a new private directory instead' "$RUN_ERR"; then
    ok "(32) 本人側の置き場も通らないときは、案内できないと表示して止まる"
  else
    bad "(32) 本人側も通らないときの扱いが違う（rc=${RUN_RC} places=${rd_before}→$(redirect_places)）"
    sed 's/^/    | /' "$RUN_ERR" >&2
  fi

  cd "$REPO"
  RUN_MA_ENV=()
  if [[ -n "$rd_saved_entry" ]]; then MA_ENTRY="$rd_saved_entry"; else unset MA_ENTRY; fi
  rm -rf "$RD_BAD" "$RD_HOME"
fi

# suite-cases-end: redirected-output.sh
