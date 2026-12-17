"""Tests for converged --continue-review round-limit exemption."""
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile

SCRIPT = Path(__file__).resolve().parents[2] / 'scripts/review-evidence.py'
REPORT = '# Multi-CLI Review \u2014 Integrated Report\n\nvalid report\n'


class ContinueRoundCases:
    def _blocked_parent(self, second=0):
        self.commit_diff()
        self.record(
            plan='codex-cli:code-review claude-code:comprehensive-review',
            results='codex-cli:code-review\tcomplete\nclaude-code:comprehensive-review\tcomplete\n',
            text=self._typed_report([('codex-cli / code-review', 1, 0),
                                     ('claude-code / comprehensive-review', second, 0)],
                                    suffix='\n<!-- CRITICAL_BLOCK -->\n'))
        parent = self.external / 'blocked.json'
        shutil.copyfile(self.receipt, parent)
        # Use a fresh output so the previous-output guard cannot decide for the verifier.
        self.output = self.external / 'retry-output'
        self.receipt = self.output / 'review-evidence.json'
        Path('file.txt').write_text('fix')
        self.git('commit', '-qam', 'fix')
        return str(parent)

    def test_critical_retry_only_runs_selected_lane(self):
        parent = self._blocked_parent()
        check = self._check_continue('--file', parent, '--perspectives', 'code-review')
        self.assertEqual(check.returncode, 0, check.stderr)
        self.assertEqual(check.stdout.strip(), 'verify-critical')
        plugin = self.plugin_copy('retry')
        stub, calls, _ = self.stub('retry')
        run = self.review(plugin, stub, '--continue-review', parent, '--output-dir', str(self.output))
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(calls.read_text(), 'x')
        result = self.call('verify', '--required', 'code-review,comprehensive-review')
        self.assertEqual(result.stdout.strip(), 'code-review,comprehensive-review')
        self.assertEqual(self._check_continue('--file', str(self.receipt)).stdout.strip(), 'converged')
        # A forged child plan must not turn an unrelated rerun into a resolution.
        self.mutate(lambda r: r.update(plan=['codex-cli:comprehensive-review'],
                                       results={'codex-cli:comprehensive-review': 'complete'}))
        self.call('verify', success=False)

    def test_critical_retry_rejects_omission_before_launch(self):
        parent = self._blocked_parent(second=1)
        check = self._check_continue('--file', parent, '--perspectives', 'code-review')
        self.assertNotEqual(check.returncode, 0)
        self.assertIn('comprehensive-review', check.stderr)
        plugin = self.plugin_copy('omit')
        stub, calls, _ = self.stub('omit')
        run = self.review(plugin, stub, '--continue-review', parent, '--output-dir', str(self.output))
        self.assertNotEqual(run.returncode, 0)
        self.assertIn('comprehensive-review', run.stderr)
        self.assertFalse(calls.exists())
        self.call('begin', '--parent', parent, '--plan',
                  'codex-cli:code-review claude-code:comprehensive-review')

    def test_critical_retry_requires_same_files_and_verified_zero(self):
        parent = self._blocked_parent()
        self.output.mkdir()
        # Explicit CLI changes keep the perspective. A low-confidence finding
        # quoting diagnostic words is not a producer diagnostic.
        self.record(plan='claude-code:code-review', results='claude-code:code-review\tcomplete\n',
                    extra=('--parent', parent),
                    text=self._typed_report([('claude-code / code-review', 0, 0)],
                                            suffix='### 未確認 › 低信頼の指摘\n'
                                                   '- claude-code / code-review — fail-safe.sh severity=critical\n'))
        self.call('verify', '--required', 'code-review,comprehensive-review')
        for text in (REPORT, self._typed_report([('other', 0, 0)]),
                     self._typed_report([('code-review', 1, 0)]),
                     self._typed_report([('code-review', 0, 0)], suffix='<!-- CRITICAL_BLOCK -->')):
            self.record(extra=('--parent', parent), text=text)
            self.call('verify', success=False)
        Path('new.txt').write_text('extra')
        self.git('add', 'new.txt')
        self.git('commit', '-qm', 'wider change')
        self.call('begin', '--parent', parent, '--plan', 'codex-cli:code-review', success=False)
        check = self._check_continue('--file', parent, '--perspectives', 'code-review')
        self.assertNotEqual(check.returncode, 0)
        self.assertIn('full review', check.stderr)

    def test_critical_retry_rejects_ambiguous_parent_and_unavailable_child(self):
        self.commit_diff()
        block = '<!-- CRITICAL_BLOCK -->'
        for suffix, rows in ((block, [('code-review', 0, 0)]),
                             (block, [('other', 1, 0)]),
                             ('書式の崩れた判定行が severity=critical を名乗っていたため、表の件数に関わらず Critical ありとして扱った観点（fail-safe）: codex-cli/code-review\n'
                              + block, [('code-review', 1, 0)])):
            self.record(text=self._typed_report(rows, suffix=suffix))
            self.call('begin', '--parent', str(self.receipt), '--plan', 'codex-cli:code-review',
                      success=False)
        plan = 'codex-cli:code-review claude-code:comprehensive-review'
        self.record(plan=plan, results='codex-cli:code-review\tcomplete\nclaude-code:comprehensive-review\tcomplete\n',
                    text=self._typed_report([('code-review', 0, 0), ('comprehensive-review', 1, 0)],
                                            suffix=block))
        self.record(plan=plan, results='codex-cli:code-review\tcomplete\nclaude-code:comprehensive-review\tunavailable\n',
                    extra=('--parent', str(self.receipt), '--main', 'codex-cli'),
                    text=self._typed_report([('code-review', 0, 0)]))
        self.call('verify', success=False)

    def test_mixed_critical_perspectives_must_all_rerun(self):
        self.commit_diff()
        plan = 'codex-cli:code-review codex-cli:test-analysis'
        results = 'codex-cli:code-review\tcomplete\ncodex-cli:test-analysis\tcomplete\n'
        for blocking in (0, 1):
            markers = ('<!-- CRITICAL_BLOCK -->\n' if blocking else '') + '<!-- CRITICAL_NONBLOCK -->'
            self.record(plan=plan, results=results, text=self._typed_report(
                [('code-review', blocking, 0), ('test-analysis', 1, 0)], suffix=markers))
            self.call('verify', success=not blocking)
            self.call('begin', '--parent', str(self.receipt), '--plan', 'codex-cli:code-review',
                      success=False)
            check = self._check_continue('--file', str(self.receipt), '--perspectives', 'code-review,test-analysis')
            self.assertEqual(check.stdout.strip(), 'verify-critical', check.stderr)
            self.record(plan=plan, results=results, extra=('--parent', str(self.receipt)),
                        text=self._typed_report([('code-review', 0, 0), ('test-analysis', 0, 0)]))
            self.call('verify', '--required', 'code-review,test-analysis')

    def _typed_report(self, rows, prefix='', suffix=''):
        table_lines = '\n'.join(
            f'| {persp} | {crit} | {warn} | 0 | 0 | 0 | 0 |'
            for persp, crit, warn in rows
        )
        return (
            '# Multi-CLI Review \u2014 Integrated Report\n\n'
            + prefix
            + '## \u578b\u4ed8\u304d\u5224\u5b9a\u306e\u96c6\u8a08\n\n'
            '| \u89b3\u70b9 | Critical | Warning | Suggestion | Info | \u3046\u3061\u964d\u683c | \u3046\u3061\u4f4e\u4fe1\u983c |\n'
            '| --- | --- | --- | --- | --- | --- | --- |\n'
            + table_lines + '\n'
            + suffix
        )

    def _check_continue(self, *args):
        return subprocess.run(
            ['python3', '-I', str(SCRIPT), 'check-continue', *args],
            capture_output=True, text=True)

    def _check_continue_cmd(self, cmd, cwd=None):
        return subprocess.run(
            ['python3', '-I', str(SCRIPT), 'check-continue-cmd',
             '--cmd', cmd, '--cwd', str(cwd or self.tmp)],
            capture_output=True, text=True)

    def test_check_continue_verdicts_and_safety_boundaries(self):
        self.commit_diff()
        # 1) 0C/1W の親証跡 -> verify-warning（dirty でも read-only 判定）
        self.record(
            plan='codex-cli:code-review codex-cli:test-analysis',
            results='codex-cli:code-review\tcomplete\ncodex-cli:test-analysis\tcomplete\n',
            text=self._typed_report([('code-review', 0, 1), ('test-analysis', 0, 0)]),
        )
        parent_r2 = self.output / 'parent-r2.json'
        shutil.copyfile(self.receipt, parent_r2)
        Path('fix2.txt').write_text('fix 2\n')
        self.git('add', 'fix2.txt')
        self.git('commit', '-qm', 'fix 2')
        Path('dirty-scratch.txt').write_text('dirty\n')
        res_warn = self._check_continue('--file', str(parent_r2), '--base', 'develop', '--perspectives', 'code-review')
        self.assertEqual(res_warn.returncode, 0, res_warn.stderr)
        self.assertEqual(res_warn.stdout.strip(), 'verify-warning')
        Path('dirty-scratch.txt').unlink()

        # 2) 部分継続で Warning の無い観点（test-analysis）だけ実行しても、親の code-review Warning=1 が引き継がれる
        self.record(
            plan='codex-cli:test-analysis',
            results='codex-cli:test-analysis\tcomplete\n',
            extra=('--parent', str(parent_r2)),
            text=self._typed_report([('test-analysis', 0, 0)]),
        )
        partial_skip = self.output / 'partial-skip.json'
        shutil.copyfile(self.receipt, partial_skip)
        res_partial_skip = self._check_continue('--file', str(partial_skip), '--perspectives', 'code-review')
        self.assertEqual(res_partial_skip.returncode, 0, res_partial_skip.stderr)
        self.assertEqual(res_partial_skip.stdout.strip(), 'verify-warning')

        # 3) Warning のあった code-review を別 CLI 表記（codex-cli / code-review）で実行して 0W になれば converged になる
        self.record(
            plan='claude-code:code-review',
            results='claude-code:code-review\tcomplete\n',
            text=self._typed_report([('claude-code / code-review', 0, 1)]),
        )
        parent_claude = self.output / 'parent-claude.json'
        shutil.copyfile(self.receipt, parent_claude)
        self.record(
            plan='codex-cli:code-review',
            results='codex-cli:code-review\tcomplete\n',
            extra=('--parent', str(parent_claude)),
            text=self._typed_report([('codex-cli / code-review', 0, 0)]),
        )
        switched_clean = self.output / 'switched-clean.json'
        shutil.copyfile(self.receipt, switched_clean)
        self.assertEqual(self._check_continue('--file', str(switched_clean)).stdout.strip(), 'converged')

        self.record(
            plan='codex-cli:code-review',
            results='codex-cli:code-review\tcomplete\n',
            extra=('--parent', str(partial_skip)),
            text=self._typed_report([('codex-cli / code-review', 0, 0)]),
        )
        converged_rec = self.output / 'converged.json'
        shutil.copyfile(self.receipt, converged_rec)
        res_conv = self._check_continue('--file', str(converged_rec))
        self.assertEqual(res_conv.returncode, 0, res_conv.stderr)
        self.assertEqual(res_conv.stdout.strip(), 'converged')

        # 4) 本文のコードフェンス内に <!-- CRITICAL_NONBLOCK --> や ## 型付き判定の集計 が引用されていても誤拒否しない
        fenced_prose = (
            '### Notes\n\n'
            '```markdown\n'
            '## \u578b\u4ed8\u304d\u5224\u5b9a\u306e\u96c6\u8a08\n'
            '<!-- CRITICAL_NONBLOCK -->\n'
            '```\n\n'
        )
        self.record(text=self._typed_report([('code-review', 0, 0)], prefix=fenced_prose))
        fenced_rec = self.output / 'fenced.json'
        shutil.copyfile(self.receipt, fenced_rec)
        res_fenced = self._check_continue('--file', str(fenced_rec))
        self.assertEqual(res_fenced.returncode, 0, res_fenced.stderr)
        self.assertEqual(res_fenced.stdout.strip(), 'converged')

        # 5) 集計表無し / 型付き判定行を持つ観点はない / CRITICAL_BLOCK / CRITICAL_NONBLOCK / 表 Critical>0 は親の有無に関わらず拒否
        no_rows = (
            '# Multi-CLI Review \u2014 Integrated Report\n\n'
            '## \u578b\u4ed8\u304d\u5224\u5b9a\u306e\u96c6\u8a08\n\n'
            '\u578b\u4ed8\u304d\u5224\u5b9a\u884c\u3092\u6301\u3064\u89b3\u70b9\u306f\u306a\u3044\u3002\n'
        )
        for label, body, needle in (
            ('no-table', REPORT, 'lacks verifiable typed verdict summary'),
            ('no-rows', no_rows, 'lacks verifiable typed verdict summary'),
            ('nonblock', self._typed_report([('code-review', 0, 0)], suffix='\n<!-- CRITICAL_NONBLOCK -->\n'), 'non-blocking Critical'),
            ('table-crit', self._typed_report([('code-review', 1, 0)]), 'unresolved Critical'),
            ('block', self._typed_report([('code-review', 1, 0)], suffix='\n<!-- CRITICAL_BLOCK -->\n'), 'blocking Critical'),
        ):
            self.record(text=body)
            bad = self.output / f'bad-{label}.json'
            shutil.copyfile(self.receipt, bad)
            res = self._check_continue('--file', str(bad))
            self.assertNotEqual(res.returncode, 0, label)
            self.assertIn(needle, res.stderr, label)

        # 6) prior 側の未解消 CRITICAL_NONBLOCK・Warning=1 と最新 prior による解消上書き
        self.record(plan='codex-cli:security-analysis', results='codex-cli:security-analysis\tcomplete\n',
                    text=self._typed_report([('security-analysis', 0, 0)], suffix='\n<!-- CRITICAL_NONBLOCK -->\n'))
        prior_nb = self.output / 'prior-nb.json'
        shutil.copyfile(self.receipt, prior_nb)
        self.record(extra=('--prior', str(prior_nb)), text=self._typed_report([('code-review', 0, 0)]))
        main_with_nb_prior = self.output / 'main-nb-prior.json'
        shutil.copyfile(self.receipt, main_with_nb_prior)
        res_pnb = self._check_continue('--file', str(main_with_nb_prior))
        self.assertNotEqual(res_pnb.returncode, 0)
        self.assertIn('non-blocking Critical', res_pnb.stderr)

        self.record(plan='codex-cli:security-analysis', results='codex-cli:security-analysis\tcomplete\n',
                    text=self._typed_report([('security-analysis', 0, 1)]))
        prior_w1 = self.output / 'prior-w1.json'
        shutil.copyfile(self.receipt, prior_w1)
        self.record(extra=('--prior', str(prior_w1)), text=self._typed_report([('code-review', 0, 0)]))
        main_pw1 = self.output / 'main-pw1.json'
        shutil.copyfile(self.receipt, main_pw1)
        self.assertEqual(self._check_continue('--file', str(main_pw1)).stdout.strip(), 'verify-warning')

        self.record(plan='codex-cli:security-analysis', results='codex-cli:security-analysis\tcomplete\n',
                    text=self._typed_report([('security-analysis', 0, 0)]))
        prior_w0 = self.output / 'prior-w0.json'
        shutil.copyfile(self.receipt, prior_w0)
        self.record(extra=('--prior', str(prior_w0), '--parent', str(main_pw1)),
                    text=self._typed_report([('code-review', 0, 0)]))
        main_pw0 = self.output / 'main-pw0.json'
        shutil.copyfile(self.receipt, main_pw0)
        self.assertEqual(self._check_continue('--file', str(main_pw0)).stdout.strip(), 'converged')

        # 7) 空白区切りの観点密輸（"code-review security-analysis"）を拒否
        smuggle = self._check_continue('--file', str(fenced_rec), '--perspectives', 'code-review security-analysis')
        self.assertNotEqual(smuggle.returncode, 0)
        self.assertIn('not covered', smuggle.stderr)

        # 8) 非 UTF-8 ロケールでも check-continue が通る
        encoding = self.require_non_utf8_preferred_encoding()
        non_utf8 = self.run_non_utf8('check-continue', '--file', str(fenced_rec))
        self.assertEqual(non_utf8.returncode, 0,
                         'encoding=%s stderr=%s' % (encoding, non_utf8.stderr.decode('ascii', 'replace')))
        self.assertEqual(non_utf8.stdout.decode('ascii').strip(), 'converged')

    def test_check_continue_stale_local_base_resolves_to_origin(self):
        """ローカル develop が origin/develop より古い状態でも --base develop が origin/develop へ鮮度解決され通る。"""
        self.commit_diff()
        # origin/develop をローカル develop より 1 コミット進める
        self.git('update-ref', 'refs/remotes/origin/develop', 'develop')
        self.git('switch', '-q', 'develop')
        Path('unrelated-base.txt').write_text('origin ahead\n')
        self.git('add', 'unrelated-base.txt')
        self.git('commit', '-qm', 'origin ahead')
        origin_ahead = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
        self.git('update-ref', 'refs/remotes/origin/develop', origin_ahead)
        self.git('reset', '--hard', '-q', 'HEAD^')
        self.git('switch', '-q', 'feature/test')

        # 親証跡は multi-agent.sh と同じく origin/develop で発行
        self.call('begin', '--plan', 'codex-cli:code-review', '--base', 'origin/develop')
        (self.output / 'integrated-report.md').write_text(self._typed_report([('code-review', 0, 0)]))
        (self.output / 'results').write_text('codex-cli:code-review\tcomplete\n')
        self.call('finish', '--results', str(self.output / 'results'))
        parent_origin = self.output / 'parent-origin.json'
        shutil.copyfile(self.receipt, parent_origin)

        # --base develop を渡しても origin/develop へ鮮度解決され通る
        res = self._check_continue('--file', str(parent_origin), '--base', 'develop')
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(res.stdout.strip(), 'converged')

    def test_check_continue_cmd_quoting_and_bypass_defenses(self):
        """空白・アポストロフィ・括弧入りパス、2>&1、単独 &、--description 注入、--cli/--mode/--route 省略を検証。"""
        self.commit_diff()
        self.record(text=self._typed_report([('code-review', 0, 0)]))
        tricky_dir = self.output / "My Review's (2)"
        tricky_dir.mkdir()
        tricky_path = tricky_dir / "parent's (v2).json"
        shutil.copyfile(self.receipt, tricky_path)
        quoted = shlex.quote(str(tricky_path))

        # 空白・括弧・アポストロフィ入りパス + 2>&1 リダイレクトは受理
        ok1 = self._check_continue_cmd(
            f'bash scripts/multi-review.sh --continue-review {quoted} --base develop 2>&1'
        )
        self.assertEqual(ok1.returncode, 0, ok1.stderr)
        self.assertEqual(ok1.stdout.strip(), 'converged')

        # --cli + 明示 --perspective（親カバレッジ内）は受理
        ok2 = self._check_continue_cmd(
            f'bash scripts/multi-review.sh --continue-review {quoted} --cli codex-cli --perspective code-review --base develop'
        )
        self.assertEqual(ok2.returncode, 0, ok2.stderr)

        # 複数行コマンド（前段 export + 次行 review）と行継続（\ + 改行）は正しく受理
        ok_multiline = self._check_continue_cmd(
            f'FF_DEV_TOOLKIT_SKILL_FILE="/x"; export FF_DEV_TOOLKIT_SKILL_FILE\n'
            f'bash scripts/multi-review.sh --continue-review \\\n  {quoted} --base develop'
        )
        self.assertEqual(ok_multiline.returncode, 0, ok_multiline.stderr)
        self.assertEqual(ok_multiline.stdout.strip(), 'converged')

        # 以下はすべてバイパス試行として拒否
        bad_cmds = [
            (f'bash scripts/multi-review.sh --continue-review {quoted} --base develop\nbash scripts/multi-review.sh --base develop', 'missing --continue-review'),
            (f'bash scripts/multi-review.sh --base develop --description "--continue-review {tricky_path}"', 'missing --continue-review'),
            (f'bash scripts/multi-review.sh --continue-review {quoted} --cli codex-cli --base develop', 'requires explicit --perspective'),
            (f'bash scripts/multi-review.sh --continue-review {quoted} --mode pair --base develop', 'requires explicit --perspective'),
            (f'bash scripts/multi-review.sh --continue-review {quoted} --mode cross-model --base develop', 'requires explicit --perspective'),
            (f'bash scripts/multi-review.sh --continue-review {quoted} --route full --base develop', 'requires explicit --perspective'),
            (f'bash scripts/multi-review.sh --continue-review {quoted} --perspective "code-review security-analysis" --base develop', 'not covered'),
            (f'bash scripts/multi-review.sh --continue-review {quoted} --base develop & bash scripts/multi-review.sh --base develop', 'missing --continue-review'),
            (f'bash scripts/multi-review.sh --fresh --continue-review {quoted} --base develop', '--fresh or --resume'),
        ]
        for cmd, needle in bad_cmds:
            res = self._check_continue_cmd(cmd)
            self.assertNotEqual(res.returncode, 0, cmd)
            self.assertIn(needle, res.stderr, cmd)

    def test_boundary_round_limit_e2e_converged_replay_partial_and_r2_continue(self):
        """AC1/AC2 E2E: R2 が継続 Warning=1 でも H3 で ACK 無し発行でき、H4 の古い親使い回し・部分スキップは rc=4 で止まる。"""
        with tempfile.TemporaryDirectory() as stub_dir, tempfile.TemporaryDirectory() as precheck_dir:
            stub = Path(stub_dir)
            verdict_file = stub / 'verdict.txt'
            verdict_file.write_text('severity=info failure_scenario=no confidence=90\n')
            codex = stub / 'codex'
            codex.write_text(
                '#!/bin/sh\n'
                'cat >/dev/null\n'
                f'v="$(cat {shlex.quote(str(verdict_file))})"\n'
                'printf "## Findings\\n- verdict: %s file=file.txt line=1\\n" "$v"\n'
            )
            codex.chmod(0o755)
            plugin = self.plugin_copy('round-continue')
            env = {k: v for k, v in os.environ.items()
                   if not k.startswith(tuple('_'.join(parts) + '_' for parts in [
                       ('MULTI', 'AGENT'), ('FF', 'DEV', 'TOOLKIT'), ('FF', 'REVIEW')]))
                   and k not in ('CLAUDE_PLUGIN_ROOT', 'GROK_PLUGIN_ROOT')}
            env.update(
                PATH=str(stub) + ':' + env['PATH'],
                MULTI_AGENT_LANE_PRECHECK='off',
                FF_DEV_TOOLKIT_SKIP='codex-auto-update',
                FF_DEV_TOOLKIT_ROOT=str(plugin),
            )
            multi_review = str(plugin / 'scripts/multi-review.sh')
            pre_receipt = Path(precheck_dir) / 'review-evidence.json'
            main_receipt = self.output / 'review-evidence.json'

            def run_mr(*extra_args):
                return subprocess.run(
                    ['bash', multi_review, '--base', 'develop', '--cli', 'codex-cli',
                     '--mode', 'distributed', *extra_args],
                    env=env, capture_output=True, text=True)

            # Round 1 (H1): 先行 (0W) + 通常 2 観点 (code-review + test-analysis, 1W)
            self.commit_diff()
            r1p = run_mr('--evidence', '--output-dir', precheck_dir, '--perspective', 'security-analysis')
            self.assertEqual(r1p.returncode, 0, r1p.stderr)
            verdict_file.write_text('severity=warning failure_scenario=yes confidence=90\n')
            r1m = run_mr('--evidence', '--output-dir', str(self.output),
                         '--require-prior-review', str(pre_receipt),
                         '--perspective', 'code-review,test-analysis')
            self.assertEqual(r1m.returncode, 0, r1m.stderr)

            # Round 2 (H2): 先行 + 通常をともに --continue-review で実施（通常に Warning 1 件残存）
            # 2 巡目までは通常巡として記録され .cont 枠は消費しない
            Path('file.txt').write_text('fix 1\n')
            self.git('add', 'file.txt')
            self.git('commit', '-qm', 'fix 1')
            verdict_file.write_text('severity=info failure_scenario=no confidence=90\n')
            r2p = run_mr('--continue-review', str(pre_receipt), '--output-dir', precheck_dir,
                         '--perspective', 'security-analysis')
            self.assertEqual(r2p.returncode, 0, r2p.stderr)
            verdict_file.write_text('severity=warning failure_scenario=yes confidence=90\n')
            r2m = run_mr('--continue-review', str(main_receipt), '--output-dir', str(self.output),
                         '--require-prior-review', str(pre_receipt),
                         '--perspective', 'code-review')
            self.assertEqual(r2m.returncode, 0, r2m.stderr)
            saved_r2 = self.output / "saved r2's (copy).json"
            shutil.copyfile(main_receipt, saved_r2)

            # Round 3 (H3): 通常起動（--continue-review なし）は rc=4 で止まる（対照）
            Path('file.txt').write_text('fix 2\n')
            self.git('add', 'file.txt')
            self.git('commit', '-qm', 'fix 2')
            plain_r3 = run_mr('--evidence', '--output-dir', str(self.output), '--perspective', 'code-review')
            self.assertEqual(plain_r3.returncode, 4, plain_r3.stderr)

            # H3: 先行は 0W (converged) で ACK なし通過、通常は括弧・アポストロフィ入りパス + 1 HEAD 収束確認枠で通過
            verdict_file.write_text('severity=info failure_scenario=no confidence=90\n')
            r3p = run_mr('--continue-review', str(pre_receipt), '--output-dir', precheck_dir,
                         '--perspective', 'security-analysis')
            self.assertEqual(r3p.returncode, 0, r3p.stderr)
            # H3 では test-analysis だけ 0W で実行（親の code-review は Warning=1 のまま未解消！）
            r3_partial = run_mr('--continue-review', str(saved_r2), '--output-dir', str(self.output),
                                '--require-prior-review', str(pre_receipt),
                                '--perspective', 'test-analysis')
            self.assertEqual(r3_partial.returncode, 0, r3_partial.stderr)

            # Round 4 (H4):
            # (a) Warning 観点を省いた H3 継続証跡からの再継続 -> 実効 Warning=1 かつ .cont 枠使用済みで rc=4
            Path('file.txt').write_text('fix 3 unconverged\n')
            self.git('add', 'file.txt')
            self.git('commit', '-qm', 'fix 3')
            r4_partial_block = run_mr('--continue-review', str(main_receipt), '--output-dir', str(self.output),
                                      '--perspective', 'code-review')
            self.assertEqual(r4_partial_block.returncode, 4, r4_partial_block.stderr)
            self.assertIn('未解消の Warning を残したままの再継続は 1 HEAD まで', r4_partial_block.stderr)

            # (b) 保存済み R2 証跡（saved_r2）を使い回しても .cont 枠使用済みで rc=4
            r4_replay_block = run_mr('--continue-review', str(saved_r2), '--output-dir', str(self.output),
                                     '--perspective', 'code-review')
            self.assertEqual(r4_replay_block.returncode, 4, r4_replay_block.stderr)
            self.assertIn('未解消の Warning を残したままの再継続は 1 HEAD まで', r4_replay_block.stderr)

            # (c) 一方、先行証跡（0C/0W で収束済み）は H4 でも ACK なしで通る
            r4p = run_mr('--continue-review', str(pre_receipt), '--output-dir', precheck_dir,
                         '--perspective', 'security-analysis')
            self.assertEqual(r4p.returncode, 0, r4p.stderr)
            ver = self.call('verify', '--file', str(pre_receipt), '--output', precheck_dir,
                            '--required', 'security-analysis')
            self.assertEqual(ver.stdout.strip(), 'security-analysis')
