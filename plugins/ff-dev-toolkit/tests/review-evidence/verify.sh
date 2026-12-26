#!/usr/bin/env bash
# 空振り検出: 委譲応答の取り込みで外部 CLI を再起動する修正前の実装は、起動回数の検査で 2 回（期待 1 回）となり失敗。
# 空振り検出（Issue `#3420`）: 未追跡のレーンの記録を汚れに数える直す前のコードでは、test_untracked_lane_records_are_clean が赤（2026-12-26 macOS 実測）。
# 空振り検出（Issue `#3254`）: `cases_dismissal.py` の検査に対し、12 変異がすべて赤（無変異は緑。2026-12-15 macOS 実測）。
#   review-evidence.py: 残った Critical を見ない / 空の理由・空の承認記録・別の証跡用・Critical 以外・重複を許す / 件数に出ない
#   Critical を見ない / 集計表と finding の件数を照合しない / symlink のマニフェストを読む。shell: スコープ指示をプロンプトへ入れない /
#   前回指摘をアダプタへ渡さない / 説明文の境界を begin へ渡さない。findings の無い旧版の証跡を拒否する変異も 1 件が赤。
#   比較の起点と境界の 7 変異も赤（無変異は緑。2026-12-16 macOS 実測）: 計画しただけの観点を前回指摘の持ち主にする / 起点を常に直前の巡にする /
#   完了していない観点を base まで戻さない / 区切りの無害化を 3 文字だけにする / ラベルの後の空行で境界を打ち切る / 許可表の文言が生成側に無い / 変更ファイル名の引用を設定任せにする。
#   前回以降の差分の 4 変異も赤（無変異は緑。2026-12-16 macOS 実測）: 長さの上限を見ない / 差分を渡さない / UTF-8 でないバイトで止まる / Suggestion 止まりの指示を落とす。
#   履歴の違う観点を一緒に回す形の 3 変異も赤（無変異は緑。2026-12-16 macOS 実測）: 一番古い起点を共有させる / 起点を常に直前の巡にする / 完了していない観点を base まで戻さない。
#   棄却と観点別の再検証（Issue `#3253`）を合わせた判定の 5 変異も赤（無変異は緑。2026-12-16 macOS 実測）: 棄却した Critical を引かない / 残りの Critical も無いことにする /
#   残ったブロック対象を見ない / 残ったブロック対象外を見ない / 再検証していない観点の棄却も要らないことにする。
#   ファイルの不在・空、継承行とテスト定義の脱落は起動前に拒否する。
# 空振り検出: 親の Critical を一律拒否していた修正前は単独再実行・対象漏れの名指し・完了判定の 3 テストが失敗。集計行の欠落・不一致と未実行の代替も拒否する。
# 空振り検出（Issue `#3081`）: `cases_continue_round.py` 4 件の追加に対し、`review-evidence.py` の `effective_findings` 親再帰無効化・`has_trailing_nonblock_marker` 無効化・`resolve_base_ref` 鮮度解決無効化・`--cli/--mode/--route` 観点省略ガード無効化・`_LAUNCH_VALUE_OPTS` 消費除去の 5 独立変異はいずれも rc=1 で赤（無変異対照は全件 OK、2026-11-30 macOS 実測）。
# 空振り検出: repository-test-contracts の `_mkchk_lx` 代入を除去する変異で、一時パスの分離検査が対象 suite と変数名を明示して 1 failure（無変異は Python 3.9 / 3.15 とも通過、2026-11-29 macOS）。
# 空振り検出: cases_host_delegation.py（cases.py が継承する mixin。Issue `#2695`）の不在・空、継承行の脱落、mixin の 6 テストの定義の脱落は起動前に拒否する（各 rc=1）。不在はこの検査を外しても import 失敗で赤、分割前後のテスト名 61 件の集合は一致（2026-11-08 macOS 実測）。
# 空振り検出: 私有fixtureの旧パス化（evidence/run-all/shim）・GROK_HOME不在・shell入力空の6変異は全て赤。先取りした旧名のsentinelは正常対照2testで不変（2026-10-29 macOS実測）。shell入力不在も読取失敗で赤、cases入力の不在/空とprivacy test名の脱落は起動前に拒否する。
# 空振り検出: retained-cacheの正常対照2testは通過。保存木の退避除外を外すと旧report参照がFileNotFound、保存木検査を空にするとunsafe6組と下限が7failure、入力case集合を空にすると下限1failure（全変異syntax0、2026-10-28実測）。UUID reportの保持と未知名・親/leafリンク・directory/FIFO・hardlinkの移動前拒否を実producer/archiverで測る。
# 空振り検出: 壁時計の巻き戻り（time.time_ns を固定して再現）は begin の開始時刻を読んだ prior/parent の終了以上へ
#   寄せる修正を外すと 3 test が prior order / partial coverage で赤（2026-11-02 WSL 実測。改変した順序は修正後も拒否）。
#   寄せる対象から prior を外す変異は prior を含む 2 test、1 秒の上限を外す変異と上限を 4 秒に広げる変異は 1 秒超・5 秒先の prior を拒否する 1 test が赤
#   （4 秒の変異は 1 秒をわずかに超える subTest だけが捕まえる。同日 WSL 実測）。
# 空振り検出: evidence/schema/plan/task/report/required perspectives 不在は赤（cases.py で実測）。stub が root を消さなかった回（消去の印が無い）も赤。
#   test_continued_host_delegation_adopts_all_from_the_advertised_command を単独実行し、
#   report 分岐だけを旧 with --resume へ戻す変異と pending 案内を空にする変異は各 1 failure / 0 errors。
#   test_continued_host_delegation_missing_response_is_not_complete を単独実行し、2 回目の明示
#   --output-dir を無視する変異は新しい出力先での再委譲時に 1 failure / 0 errors（初回 handoff は通過）。
# 空振り検出: Issue `#2882` の finish 走行中ベース前進許容を旧一致比較へ戻す変異と、multi-agent-delegation-state.sh の非 resume 採択を `RESUME == true` 限定へ戻す変異は、mutation-harness.sh でいずれも赤（各 FAILED failures=1、無変異は全 65 OK。2026-11-22 macOS 実測）。
# 空振り検出（Issue `#3012`）: `review-evidence.py owners` の `parent` 再帰を落とす変異（`owners = {}`）と `owners` に `--output` を必須化する変異は、`mutation-harness.sh` で `-k test_owners_` 3 件を回すと各 `FAILED (failures=2)` で赤。無変異対照は 3 件 OK・全 suite も pass（2026-11-26 macOS 実測）。
# 非 UTF-8 の既定 encoding（python3 -I -X utf8=0 かつ LC_ALL=C）で、1 行目に U+2014 を含む
# 統合レポートの prior / parent を begin と verify できる。証跡 JSON に入れた U+2014 は
# begin の書き込みと finish の読み戻しを通り、結果ファイル中の U+2014 は finish が読む。
# 統合レポート読み、証跡 JSON の読み書き、結果読みの encoding 指定をそれぞれ外すと、この検査が赤になる。
# 変異検出: HEAD/base/branch/remotes/report path/digest/prior order/partial lineage の改変を拒否。
#   continuation + ホスト委譲は複数観点の handoff 件数・集合を固定し、表示コマンドを実行して系譜・coverage を照合する。
#   handoff / task / response が空・不足の回を完了扱いしない。先行・継続証跡と resume/fresh の拒否は維持する。
#   report と stderr の合法な再実行案内を照合し、一部受理後は新しい空の出力先へ全観点を再委譲して収束する。
#   旧出力の保全・既定上限 2 の同 HEAD 巡数不変・prior/parent の保持と通常委譲の部分 resume も照合する。
#   producer の開始時固定: 最後の CLI 呼び出し中に root が消えても・同じパスのまま書き換わっても finish が
#   開始時のバイト列で出す・開始時に読めない（不在 / symlink / 空 / 読めない）なら CLI 前に rc 2・
#   finish は plan 外の結果・生成後のレポート改変・producer digest の不一致・開始記録の改変と型崩れを拒否。
# run-all-required: yes — consumer ready の証跡束縛を検証する唯一の suite
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/review-evidence.py scripts/multi-review.sh scripts/multi-agent.sh scripts/lib/multi-agent-*.sh
# run-all-depends: scripts/lib/adapter-common-*.sh scripts/adapters/ scripts/agent-config.yaml scripts/perspectives/ .claude-plugin/plugin.json
# run-all-depends: tests/lib/git-fixture.sh tests/lib/review-round-counter*.sh
# run-all-depends: tests/run-all/verify.sh tests/run-all/cases/*.sh tests/review-wrapper-shim/verify.sh
# run-all-depends: tests/repository-test-contracts/verify.sh tests/repository-test-contracts/cases/*.sh
# run-all-depends: scripts/lib/knowledge-read-acl.ps1
# run-all-not-depends: scripts/mutation-harness.sh 説明の言及（変異の実測に使った道具で、suite は実行しない）
# run-all-not-depends: skills/close-issue/references/report.md fixture のキャッシュに置く leaf の名前
set -euo pipefail
PLUGIN_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$PLUGIN_ROOT/tests/lib/git-fixture.sh"
command -v python3 >/dev/null || { echo 'ERROR: python3 required' >&2; exit 1; }
CASES="$PLUGIN_ROOT/tests/review-evidence/cases.py"
CASES_MIXIN="$PLUGIN_ROOT/tests/review-evidence/cases_host_delegation.py"
CASES_CONT="$PLUGIN_ROOT/tests/review-evidence/cases_continue_round.py"
CASES_DISMISS="$PLUGIN_ROOT/tests/review-evidence/cases_dismissal.py"
[ -r "$CASES" ] && [ -s "$CASES" ] || { echo 'ERROR: evidence cases missing/unreadable/empty' >&2; exit 1; }
[ -r "$CASES_MIXIN" ] && [ -s "$CASES_MIXIN" ] || { echo 'ERROR: evidence host delegation cases missing/unreadable/empty' >&2; exit 1; }
[ -r "$CASES_CONT" ] && [ -s "$CASES_CONT" ] || { echo 'ERROR: evidence continue-round cases missing/unreadable/empty' >&2; exit 1; }
[ -r "$CASES_DISMISS" ] && [ -s "$CASES_DISMISS" ] || { echo 'ERROR: evidence dismissal cases missing/unreadable/empty' >&2; exit 1; }
grep -F 'class Evidence(HostDelegationCases, ContinueRoundCases, DismissalCases, unittest.TestCase):' "$CASES" >/dev/null || {
  echo 'ERROR: Evidence no longer inherits the host delegation, continue-round and dismissal cases' >&2
  exit 1
}
for _cont_case in test_check_continue_verdicts_and_safety_boundaries \
  test_critical_retry_only_runs_selected_lane \
  test_critical_retry_rejects_omission_before_launch \
  test_critical_retry_requires_same_files_and_verified_zero \
  test_critical_retry_rejects_ambiguous_parent_and_unavailable_child \
  test_check_continue_stale_local_base_resolves_to_origin \
  test_check_continue_cmd_quoting_and_bypass_defenses \
  test_boundary_round_limit_e2e_converged_replay_partial_and_r2_continue; do
  grep -F "    def ${_cont_case}(self):" "$CASES_CONT" >/dev/null || {
    echo "ERROR: continue-round case missing: $_cont_case" >&2
    exit 1
  }
done
for _dismiss_case in test_dismissal_resolves_only_the_approved_findings \
  test_dismissal_manifest_is_rejected_fail_closed \
  test_critical_without_a_counted_finding_cannot_be_dismissed \
  test_unclosed_fence_leaves_nothing_to_dismiss \
  test_dismissing_one_perspective_keeps_another_open \
  test_dismissal_and_retry_settle_one_parent_together \
  test_follow_up_round_prompt_is_limited_to_regressions \
  test_scope_starts_at_the_last_round_each_perspective_finished \
  test_scope_shows_a_fix_that_was_taken_back \
  test_scope_data_cannot_close_its_block \
  test_scope_carries_the_diff_unless_it_is_too_long \
  test_scope_lists_non_ascii_files_without_utf8_decoding \
  test_boundaries_are_picked_from_headings_and_labels \
  test_counted_lines_match_the_report_generator \
  test_follow_up_round_accepts_a_parent_without_finding_records \
  test_dismissal_survives_the_output_archive_check; do
  grep -F "    def ${_dismiss_case}(self):" "$CASES_DISMISS" >/dev/null || {
    echo "ERROR: dismissal case missing: $_dismiss_case" >&2
    exit 1
  }
done
for _mixin_case in test_continued_host_delegation_adopts_all_from_the_advertised_command \
  test_continued_host_delegation_reruns_after_head_change \
  test_continued_host_delegation_preserves_fresh_boundary_prior \
  test_prior_only_host_delegation_uses_the_same_safe_batch_advice \
  test_continued_host_delegation_does_not_waive_missing_boundary_prior \
  test_continued_host_delegation_missing_response_is_not_complete \
  test_ordinary_host_delegation_report_keeps_resume_and_partial_adoption \
  test_prior_only_host_delegation_adopts_on_base_advance_without_resume \
  test_prior_only_host_delegation_does_not_adopt_when_base_advance_changes_diff; do
  grep -F "    def ${_mixin_case}(self):" "$CASES_MIXIN" >/dev/null || {
    echo "ERROR: host delegation case missing: $_mixin_case" >&2
    exit 1
  }
done
grep -F 'self.check_external_dispatch(context, tasks)' "$CASES_MIXIN" >/dev/null || {
  echo "ERROR: missing external dispatch checks" >&2
  exit 1
}
for _privacy_case in test_installed_fixture_ignores_precreated_shared_siblings test_shell_fixtures_ignore_precreated_shared_paths; do
  grep -F "    def ${_privacy_case}(self):" "$CASES" >/dev/null || {
    echo "ERROR: privacy regression case missing: $_privacy_case" >&2
    exit 1
  }
done
python3 "$CASES"
