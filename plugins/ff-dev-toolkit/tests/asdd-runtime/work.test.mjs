import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { execFileSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { apply } from '../../scripts/asdd/generate.mjs';
import { recordWork as recordWithScan, workStatus } from '../../scripts/asdd/work.mjs';

// The scan needs gitleaks; tests/secret-scan covers it. Here only its verdict matters, and it passes unless a test says otherwise.
const recordWork = (root, record, options) => recordWithScan(root, record, { secretScan: () => ({}), ...options });

function fixture(t, history = false) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'asdd-work-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  apply(root, { schemaVersion: 1, project: { name: '文書作成', purpose: 'お知らせを作る', owner: '@example' },
    style: 'citizen', stage: 'poc', tools: ['claude', 'codex'], documents: ['MASTER'],
    features: { ace: false, retrospective: false, multiReview: false, hooks: false, ci: false },
    workflow: 'simple', decisions: [], github: { repository: 'example/project', recordIssues: true,
      saveHistory: history, allowedPaths: ['output'], branchPolicy: 'direct' } });
  fs.mkdirSync(path.join(root, 'output')); fs.writeFileSync(path.join(root, 'output/notice.md'), 'お知らせ');
  const issues = [], comments = [], calls = [], labels = [];
  const command = (cmd, args, input) => {
    calls.push({ cmd, args, input });
    if (cmd !== 'gh') throw new Error('Unexpected command');
    if (args[0] === 'api' && args[1] === 'user') return JSON.stringify({ id: 42 });
    if (args[0] === 'api') {
      if (args.includes('search/issues')) {
        const taskId = args.find(a => a.startsWith('q=')).match(/asdd-task:([^\"]+)/)[1];
        const matches = issues.filter(i => !i.pull_request && i.body?.includes(`asdd-task:${taskId}`));
        const page = Number(args.find(a => a.startsWith('page=')).slice('page='.length));
        return JSON.stringify({ total_count: matches.length, incomplete_results: false, items: matches.slice((page - 1) * 100, page * 100) });
      }
      const number = args[1].match(/\/issues\/(\d+)$/);
      if (number) return JSON.stringify(issues.find(i => i.number === Number(number[1])));
      // Answer label reads explicitly: the list fallthrough below would hand back Issues.
      const entries = args[1].startsWith('repos/example/project/labels?') ? labels : args[1].includes('/comments?') ? comments : issues;
      const page = Number(new URL(`https://api.github.com/${args[1]}`).searchParams.get('page'));
      return JSON.stringify(entries.slice((page - 1) * 100, page * 100));
    }
    if (args[0] === 'repo') return JSON.stringify({ isPrivate: true, defaultBranchRef: { name: 'main' } });
    if (args[1] === 'create') {
      issues.push({ number: 1, html_url: 'https://github.com/example/project/issues/1', body: input, state: 'open', title: 'お知らせ', user: { id: 42 },
        labels: args.flatMap((arg, n) => arg === '--label' ? [{ name: args[n + 1] }] : []) });
      return issues.at(-1).html_url;
    }
    if (args[1] === 'edit') {
      const issue = issues.find(i => i.number === Number(args[2]));
      issue.body = input; return issue.html_url;
    }
    if (args[1] === 'comment') { comments.push({ body: input, user: { id: 42 } }); return 'comment-url'; }
    throw new Error('Unexpected gh arguments');
  };
  const record = { taskId: 'notice-01', title: 'お知らせ', summary: '初稿を作成', doneWhen: ['事実と表現を確認する'],
    decisions: ['宛先は取引先'], openItems: ['送信前の確認'], nextSteps: ['文章レビュー'], files: ['output/notice.md'] };
  return { root, issues, comments, calls, labels, command, record };
}
test('preview never writes remote or local work records; retries do not duplicate issues or comments', t => {
  const f = fixture(t);
  assert.equal(recordWork(f.root, f.record, { command: f.command }).applied, false);
  assert.equal(f.calls.length, 0);
  assert.equal(fs.existsSync(path.join(f.root, '.asdd/local')), false);
  assert.equal(recordWork(f.root, f.record, { command: f.command, apply: true }).status, 'synced');
  recordWork(f.root, f.record, { command: f.command, apply: true });
  assert.equal(f.issues.length, 1); assert.equal(f.comments.length, 0);
  f.record.summary = 'レビュー済み'; recordWork(f.root, f.record, { command: f.command, apply: true });
  recordWork(f.root, Object.fromEntries(Object.entries(f.record).reverse()), { command: f.command, apply: true });
  assert.equal(f.comments.length, 1);
  const before = fs.statSync(path.join(f.root, '.asdd/local/work.json')).mtimeMs;
  assert.match(workStatus(f.root, f.record.taskId, { command: f.command }).comments[0].body, /レビュー済み/);
  assert.equal(fs.statSync(path.join(f.root, '.asdd/local/work.json')).mtimeMs, before);
});
test('uncertain successful server write is reconciled before retry', t => {
  const f = fixture(t); let fail = true;
  const command = (cmd, args, input) => {
    const output = f.command(cmd, args, input);
    if (args[1] === 'create' && fail) { fail = false; throw Object.assign(new Error('secret-value'), { status: 1 }); }
    return output;
  };
  const result = recordWork(f.root, f.record, { command, apply: true });
  assert.equal(result.status, 'unsynced'); assert.doesNotMatch(JSON.stringify(result), /secret-value/);
  assert.equal(recordWork(f.root, Object.fromEntries(Object.entries(f.record).reverse()), { command, apply: true }).status, 'synced');
  assert.equal(f.issues.length, 1);
});
test('unapproved, internal and symlink artifact paths are rejected before remote writes', t => {
  const f = fixture(t);
  for (const file of ['private.txt', 'output/../private.txt', 'output/.env', 'output/.git/config']) {
    assert.throws(() => recordWork(f.root, { ...f.record, files: [file] }, { command: f.command, apply: true }));
  }
  fs.symlinkSync('/etc/hosts', path.join(f.root, 'output/linked'));
  assert.throws(() => recordWork(f.root, { ...f.record, files: ['output/linked'] }, { command: f.command, apply: true }), /Symlink/);
  assert.equal(f.calls.length, 0);
});
test('a secret finding or an unusable scan stops the save before commit and leaves nothing staged', t => {
  const f = fixture(t, true);
  const git = args => execFileSync('git', args, { cwd: f.root, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
  git(['init', '-b', 'main']); git(['config', 'user.name', 'ASDD test']); git(['config', 'user.email', 'asdd@example.invalid']);
  const remote = path.join(f.root, 'remote.git'); git(['init', '--bare', remote]); git(['remote', 'add', 'origin', remote]);
  const command = (cmd, args, input) => {
    if (cmd === 'gh') return f.command(cmd, args, input);
    if (args[0] === 'remote') return 'https://github.com/example/project.git';
    return git(args);
  };
  let staged;
  const secretScan = root => { assert.equal(root, f.root); staged = git(['diff', '--cached', '--name-only']); return { finding: '✗ output/notice.md:1' }; };
  const stopped = recordWithScan(f.root, f.record, { command, secretScan, apply: true });
  assert.equal(staged, 'output/notice.md');
  assert.equal(stopped.status, 'unsynced'); assert.match(stopped.error, /履歴を保存していません.*notice\.md:1/);
  assert.equal(stopped.commit, null); assert.equal(stopped.pushed, false);
  assert.equal(git(['diff', '--cached', '--name-only']), ''); assert.throws(() => git(['rev-parse', '--verify', 'HEAD']));
  // The default scan runs the bundled script; without gitleaks (or git) it must stop, never pass.
  const savedPath = process.env.PATH;
  const bin = fs.mkdtempSync(path.join(os.tmpdir(), 'asdd-scan-')); t.after(() => { process.env.PATH = savedPath; fs.rmSync(bin, { recursive: true, force: true }); });
  process.env.PATH = bin;
  const unusable = recordWithScan(f.root, f.record, { apply: true, command: (cmd, args, input) => {
    process.env.PATH = savedPath;
    try { return command(cmd, args, input); } finally { process.env.PATH = bin; }
  } });
  process.env.PATH = savedPath;
  assert.equal(unusable.status, 'unsynced'); assert.match(unusable.error, /合格ではありません/); assert.equal(unusable.commit, null);
  // A failed unstage must not hide the finding.
  const stuck = recordWithScan(f.root, f.record, { secretScan, apply: true, command: (cmd, args, input) => {
    if (cmd === 'git' && args[0] === 'reset') throw Object.assign(new Error('locked'), { status: 128 });
    return command(cmd, args, input);
  } });
  assert.match(stuck.error, /notice\.md:1[^]*ステージに残っています/);
  git(['reset', '-q']);
  // Once the file is fixed, the same task is saved.
  fs.writeFileSync(path.join(f.root, 'output/notice.md'), '直したお知らせ');
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'synced');
});
test('the bundled scan runs before commit and again on the commit to be pushed, message included', t => {
  const f = fixture(t, true);
  const git = args => execFileSync('git', args, { cwd: f.root, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
  git(['init', '-b', 'main']); git(['config', 'user.name', 'ASDD test']); git(['config', 'user.email', 'asdd@example.invalid']);
  const remote = path.join(f.root, 'remote.git'); git(['init', '--bare', remote]); git(['remote', 'add', 'origin', remote]);
  const command = (cmd, args, input) => {
    if (cmd === 'gh') return f.command(cmd, args, input);
    if (args[0] === 'remote') return 'https://github.com/example/project.git';
    return git(args);
  };
  const bin = fs.mkdtempSync(path.join(os.tmpdir(), 'asdd-scan-')), savedPath = process.env.PATH;
  t.after(() => { process.env.PATH = savedPath; fs.rmSync(bin, { recursive: true, force: true }); });
  fs.writeFileSync(path.join(bin, 'gitleaks'), `#!/usr/bin/env perl
my %o; my $c = shift; while (@ARGV) { my $n = shift; $o{$n} = $n =~ /^--(?:redact|no-banner)$/ ? 1 : shift; }
my @r; my $n = 0; while (<STDIN>) { $n++; push @r, qq({"RuleID":"github-pat","StartLine":$n}) if /gh[p]_[A-Za-z0-9]{36}/; }
open(my $f, '>', $o{'--report-path'}) or die; print {$f} '[' . join(',', @r) . ']'; close $f; exit(@r ? $o{'--exit-code'} : 0);
`, { mode: 0o755 });
  process.env.PATH = `${bin}${path.delimiter}${savedPath}`;
  // Assembled here so that this file itself holds nothing shaped like a secret.
  const value = ['gh', 'p_', 'aB3'.repeat(12)].join(''), notice = path.join(f.root, 'output/notice.md');
  fs.writeFileSync(notice, `下書き\n${value}\n`);
  const stopped = recordWithScan(f.root, f.record, { command, apply: true });
  assert.equal(stopped.status, 'unsynced'); assert.match(stopped.error, /output\/notice\.md:2/); assert.equal(stopped.commit, null);
  assert.ok(!stopped.error.includes(value));
  fs.writeFileSync(notice, '直したお知らせ');
  const titled = { ...f.record, title: `お知らせ ${value}` };
  for (const attempt of ['first', 'retry']) {
    const held = recordWithScan(f.root, titled, { command, apply: true });
    assert.equal(held.status, 'unsynced', attempt); assert.match(held.error, /push していません.*Issue に送信済み[^]*コミットメッセージ:1/);
    assert.ok(held.commit); assert.equal(held.pushed, false); assert.ok(!held.error.includes(value));
    assert.equal(git(['ls-remote', '--heads', 'origin']), '');
  }
  git(['update-ref', '-d', 'HEAD']); git(['reset', '-q']);
  // A pass must still say which content the scan could not read.
  fs.writeFileSync(notice, `version https://git-lfs.github.com/spec/v1\noid sha256:${'0'.repeat(64)}\nsize 1\n`);
  const saved = recordWithScan(f.root, f.record, { command, apply: true });
  assert.equal(saved.status, 'synced'); assert.match(saved.scanNotes, /検査していないもの[^]*notice\.md（Git LFS の本体）/);
  assert.notEqual(git(['ls-remote', '--heads', 'origin']), '');
});
test('real git saves only selected artifacts; push failure resumes without a second commit', t => {
  const f = fixture(t, true);
  const git = args => execFileSync('git', args, { cwd: f.root, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
  git(['init', '-b', 'main']); git(['config', 'user.name', 'ASDD test']); git(['config', 'user.email', 'asdd@example.invalid']);
  const remote = path.join(f.root, 'remote.git'); git(['init', '--bare', remote]); git(['remote', 'add', 'origin', remote]);
  fs.writeFileSync(path.join(f.root, 'unrelated.txt'), 'Not selected');
  let failPush = true;
  const command = (cmd, args, input) => {
    if (cmd === 'gh') return f.command(cmd, args, input);
    if (args[0] === 'remote') return 'https://github.com/example/project.git';
    if (args[0] === 'push' && failPush) { failPush = false; throw Object.assign(new Error('Denied'), { status: 1 }); }
    return git(args);
  };
  const first = recordWork(f.root, f.record, { command, apply: true });
  assert.equal(first.status, 'unsynced'); assert.ok(first.commit); assert.equal(first.pushed, false);
  assert.deepEqual(git(['ls-tree', '-r', '--name-only', 'HEAD']).split('\n'), ['output/notice.md']);
  const second = recordWork(f.root, f.record, { command, apply: true });
  assert.equal(second.status, 'synced'); assert.equal(second.pushed, true); assert.equal(second.commit, first.commit);
  assert.equal(git(['rev-list', '--count', 'HEAD']), '1'); assert.equal(f.issues.length, 1);
  assert.equal(f.comments.length, 1);
});
test('existing staged changes prevent any Issue or commit mutation', t => {
  const f = fixture(t, true);
  const command = (cmd, args, input) => {
    if (cmd === 'gh') return f.command(cmd, args, input);
    if (args[0] === 'remote') return 'git@github.com:example/project.git';
    if (args[0] === 'symbolic-ref') return 'main';
    if (args[0] === 'diff') return 'other.txt\0';
    throw new Error('Unexpected mutation');
  };
  assert.throws(() => recordWork(f.root, f.record, { command, apply: true }), /Staged changes/);
  assert.equal(f.issues.length, 0);
});
function historyFixture(t) {
  const f = fixture(t, true);
  const git = args => execFileSync('git', args, { cwd: f.root, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
  git(['init', '-b', 'main']); git(['config', 'user.name', 'ASDD test']); git(['config', 'user.email', 'asdd@example.invalid']);
  const remote = path.join(f.root, 'remote.git'); git(['init', '--bare', remote]); git(['remote', 'add', 'origin', remote]);
  git(['commit', '--allow-empty', '-m', 'Initial shared history']); git(['push', 'origin', 'main']);
  const command = (cmd, args, input) => cmd === 'gh' ? f.command(cmd, args, input)
    : args[0] === 'remote' ? 'https://github.com/example/project.git' : git(args);
  return { ...f, git, command, remote };
}
test('pre-existing unpublished commits never ride along with an allowed artifact push', t => {
  const f = historyFixture(t);
  fs.writeFileSync(path.join(f.root, 'outside-approved-scope.txt'), 'Unapproved history');
  f.git(['add', 'outside-approved-scope.txt']); f.git(['commit', '-m', 'Local work']);
  assert.throws(() => recordWork(f.root, f.record, { command: f.command, apply: true }), /Unpublished history/);
  assert.equal(f.issues.length, 0);
  assert.equal(f.git(['--git-dir', f.remote, 'ls-tree', '-r', '--name-only', 'main']), '');
});
test('failed commit hooks leave recoverable owned staging without accepting user staging', t => {
  const f = historyFixture(t); let fail = true;
  const command = (cmd, args, input) => {
    if (cmd === 'git' && args[0] === 'commit' && fail) { fail = false; throw Object.assign(new Error('Hook failed'), { status: 1 }); }
    return f.command(cmd, args, input);
  };
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'unsynced');
  assert.equal(f.git(['diff', '--cached', '--name-only']), 'output/notice.md');
  // A second failure before Issue reconciliation must retain the index receipt.
  const offline = (cmd, args, input) => {
    if (cmd === 'gh' && args[0] === 'api') throw Object.assign(new Error('Offline'), { status: 1 });
    return command(cmd, args, input);
  };
  assert.equal(recordWork(f.root, f.record, { command: offline, apply: true }).status, 'unsynced');
  assert.equal(recordWork(f.root, Object.fromEntries(Object.entries(f.record).reverse()), { command, apply: true }).status, 'synced');
  assert.equal(f.issues.length, 1);
  assert.equal(f.git(['rev-list', '--count', 'HEAD']), '2');
});
test('Issue-only updates do not inspect or publish unrelated staged or unpublished Git work', t => {
  const f = historyFixture(t);
  fs.writeFileSync(path.join(f.root, 'local.txt'), 'Local');
  f.git(['add', 'local.txt']); f.git(['commit', '-m', 'Unpublished work']);
  fs.writeFileSync(path.join(f.root, 'staged.txt'), 'Staged'); f.git(['add', 'staged.txt']);
  const before = f.git(['rev-parse', 'HEAD']);
  const command = (cmd, args, input) => {
    assert.notEqual(cmd, 'git'); return f.command(cmd, args, input);
  };
  const result = recordWork(f.root, { ...f.record, files: [] }, { command, apply: true });
  assert.equal(result.status, 'synced'); assert.equal(result.commit, null); assert.equal(result.pushed, false);
  assert.equal(f.git(['rev-parse', 'HEAD']), before); assert.equal(f.git(['diff', '--cached', '--name-only']), 'staged.txt');
});
test('foreign task and event markers cannot redirect or suppress agreed Issue records', t => {
  const f = fixture(t);
  const event = recordWork(f.root, f.record, { command: f.command }).event;
  const forged = { number: 99, html_url: 'https://github.com/example/project/issues/99',
    body: `<!-- asdd-task:${f.record.taskId} -->`, user: { id: 999 }, author_association: 'NONE' };
  f.issues.push(forged);
  // Retain the real created URL even while a forged record precedes it.
  const command = (cmd, args, input) => {
    const output = f.command(cmd, args, input);
    return args[1] === 'create' ? f.issues.at(-1).html_url : output;
  };
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).issue, 'https://github.com/example/project/issues/1');
  f.issues.at(-1).body = `<!-- asdd-task:${f.record.taskId} -->`;
  f.comments.push({ body: `<!-- asdd-event:${event} -->`, user: { id: 999 }, author_association: 'CONTRIBUTOR' });
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'synced');
  assert.equal(f.comments.length, 2); assert.equal(f.comments[1].user.id, 42);
  const status = workStatus(f.root, f.record.taskId, { command });
  assert.equal(status.issue.url, 'https://github.com/example/project/issues/1');
  assert.equal(status.comments[0].trusted, false); assert.equal(status.comments[0].author.id, 999);
  assert.equal(status.comments[1].trusted, true); assert.equal(status.comments[1].author.id, 42);
  // An authorized collaborator can resume a shared task under another login.
  f.issues.at(-1).user.id = 43; f.issues.at(-1).author_association = 'COLLABORATOR';
  assert.ok(workStatus(f.root, f.record.taskId, { command }).issue);
});
test('retry retains the original artifact commit after HEAD advances, including lost local receipts', t => {
  const f = historyFixture(t);
  const first = recordWork(f.root, f.record, { command: f.command, apply: true });
  assert.equal(first.status, 'synced');
  fs.writeFileSync(path.join(f.root, 'other.txt'), 'Other saved work');
  f.git(['add', 'other.txt']); f.git(['commit', '-m', 'Another task']); f.git(['push', 'origin', 'main']);
  for (const loseReceipt of [false, true]) {
    if (loseReceipt) fs.unlinkSync(path.join(f.root, '.asdd/local/work.json'));
    const retry = recordWork(f.root, f.record, { command: f.command, apply: true });
    assert.equal(retry.status, 'synced'); assert.equal(retry.commit, first.commit);
    assert.notEqual(retry.commit, f.git(['rev-parse', 'HEAD']));
    assert.equal(f.issues.length, 1); assert.equal(f.comments.length, 1);
  }
});
test('unchanged artifacts do not attribute another task HEAD as a new saved commit', t => {
  const f = historyFixture(t);
  f.git(['add', 'output/notice.md']); f.git(['commit', '-m', 'Previously saved document']); f.git(['push', 'origin', 'main']);
  const result = recordWork(f.root, f.record, { command: f.command, apply: true });
  assert.equal(result.status, 'synced'); assert.equal(result.commit, null);
  assert.equal(result.history, 'unchanged'); assert.equal(result.pushed, false); assert.equal(f.comments.length, 0);
});
// Inherited Git pathspec settings reach the runtime and its hooks through process.env.
const setEnv = (name, value) => { if (value === undefined) delete process.env[name]; else process.env[name] = value; };
function withEnv(t, name, value) {
  const previous = process.env[name];
  setEnv(name, value);
  t.after(() => setEnv(name, previous));
}
const lines = output => output.split('\0').filter(Boolean).sort();
test('glob characters in artifact names stage only the selected files and hooks keep the caller Git environment', t => {
  withEnv(t, 'GIT_LITERAL_PATHSPECS', undefined);
  for (const inherited of [undefined, '1', '0', '']) {
    const f = historyFixture(t);
    setEnv('GIT_LITERAL_PATHSPECS', inherited);
    const selected = ['output/n[o]te.md', 'output/q?.md', 'output/st*r.md'];
    for (const file of [...selected, 'output/note.md', 'output/qa.md', 'output/star.md']) fs.writeFileSync(path.join(f.root, file), file);
    fs.writeFileSync(path.join(f.root, '.git/hooks/pre-commit'), '#!/bin/sh\nprintf "%s" "${GIT_LITERAL_PATHSPECS-unset}" > .git/asdd-hook-env\n', { mode: 0o755 });
    const result = recordWork(f.root, { ...f.record, files: selected }, { command: f.command, apply: true });
    assert.equal(result.status, 'synced', result.error);
    assert.deepEqual(lines(f.git(['ls-tree', '-r', '-z', '--name-only', 'HEAD'])), selected);
    assert.equal(f.git(['diff', '--cached', '--name-only']), '');
    assert.deepEqual(lines(f.git(['ls-files', '-o', '--exclude-standard', '-z', 'output'])), ['output/note.md', 'output/notice.md', 'output/qa.md', 'output/star.md']);
    assert.equal(fs.readFileSync(path.join(f.root, '.git/asdd-hook-env'), 'utf8'), inherited ?? 'unset');
  }
});
test('icase widening of literal artifact names is refused before any Issue or index change', t => {
  const f = historyFixture(t);
  // A tracked case variant absent from the working tree: icase pathspecs select it on any filesystem.
  const blob = execFileSync('git', ['hash-object', '-w', '--stdin'], { cwd: f.root, input: 'Other case', encoding: 'utf8' }).trim();
  f.git(['update-index', '--add', '--cacheinfo', `100644,${blob},OUTPUT/NOTICE.MD`]);
  f.git(['commit', '-m', 'Case variant']); f.git(['push', 'origin', 'main']);
  const head = f.git(['rev-parse', 'HEAD']);
  withEnv(t, 'GIT_ICASE_PATHSPECS', '1');
  assert.throws(() => recordWork(f.root, f.record, { command: f.command, apply: true }), /outside the artifacts; unset GIT_ICASE_PATHSPECS/);
  assert.equal(f.issues.length, 0);
  assert.equal(f.git(['diff', '--cached', '--name-only']), ''); assert.equal(f.git(['rev-parse', 'HEAD']), head);
});
test('user staging is never committed and only the files an add widened are reset', t => {
  const f = historyFixture(t);
  const head = f.git(['rev-parse', 'HEAD']);
  // A user's staging is never adopted or discarded.
  fs.writeFileSync(path.join(f.root, 'staged.txt'), 'Staged'); f.git(['add', 'staged.txt']);
  assert.throws(() => recordWork(f.root, f.record, { command: f.command, apply: true }), /Staged changes/);
  assert.equal(f.git(['diff', '--cached', '--name-only']), 'staged.txt');
  f.git(['reset', '-q']);
  // Staging that appears while the Issue is written is refused and kept as it is.
  fs.writeFileSync(path.join(f.root, 'unrelated.txt'), 'Concurrent');
  const concurrent = (cmd, args, input) => {
    const output = f.command(cmd, args, input);
    if (cmd === 'gh' && args[1] === 'create') f.git(['add', 'unrelated.txt']);
    return output;
  };
  const raced = recordWork(f.root, f.record, { command: concurrent, apply: true });
  assert.equal(raced.status, 'unsynced'); assert.match(raced.error, /Staged changes/);
  assert.equal(f.git(['diff', '--cached', '--name-only']), 'unrelated.txt'); assert.equal(f.git(['rev-parse', 'HEAD']), head);
  f.git(['reset', '-q']);
  // Files an add widens beyond the selection are reset; the selected artifact stays staged for retry.
  fs.writeFileSync(path.join(f.root, 'output/extra.md'), 'Not selected');
  const widened = (cmd, args, input) => {
    const output = f.command(cmd, args, input);
    if (cmd === 'git' && args[0] === 'add') f.git(['add', '--', 'output/extra.md']);
    return output;
  };
  const rolledBack = recordWork(f.root, f.record, { command: widened, apply: true });
  assert.equal(rolledBack.status, 'unsynced'); assert.match(rolledBack.error, /Unexpected staged files/);
  assert.equal(f.git(['diff', '--cached', '--name-only']), 'output/notice.md'); assert.equal(f.git(['rev-parse', 'HEAD']), head);
  // A failed reset keeps the refusal reason, and the leftover entry stops the next save.
  const stuck = (cmd, args, input) => {
    if (cmd === 'git' && args[0] === 'reset') throw Object.assign(new Error('index.lock'), { status: 128 });
    return widened(cmd, args, input);
  };
  assert.match(recordWork(f.root, f.record, { command: stuck, apply: true }).error, /could not be unstaged/);
  assert.throws(() => recordWork(f.root, f.record, { command: f.command, apply: true }), /Staged changes/);
  assert.equal(f.git(['rev-parse', 'HEAD']), head);
  f.git(['reset', '-q', '--', 'output/extra.md']);
  const retry = recordWork(f.root, f.record, { command: f.command, apply: true });
  assert.equal(retry.status, 'synced', retry.error);
  assert.deepEqual(f.git(['diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD']).split('\n'), ['output/notice.md']);
});
test('a message-rewriting hook leaves an accurately reported unsynced commit', t => {
  const f = historyFixture(t);
  fs.writeFileSync(path.join(f.root, '.git/hooks/commit-msg'), '#!/bin/sh\nprintf "Team formatted message\\n" > "$1"\n', { mode: 0o755 });
  const result = recordWork(f.root, f.record, { command: f.command, apply: true });
  assert.equal(result.status, 'unsynced'); assert.equal(result.pushed, false);
  assert.equal(result.commit, f.git(['rev-parse', 'HEAD'])); assert.match(result.error, /marker was changed/);
  assert.equal(f.git(['--git-dir', f.remote, 'rev-list', '--count', 'main']), '1');
  assert.equal(f.comments.length, 0);
  // Reconcile the commit with the repository's hook policy; no force push or
  // bypass is needed, and the same event can resume without a second commit.
  fs.writeFileSync(path.join(f.root, '.git/hooks/commit-msg'), '#!/bin/sh\nexit 0\n', { mode: 0o755 });
  f.git(['commit', '--amend', '-m', 'Team formatted message', '-m', `ASDD event ${result.event}`]);
  assert.equal(recordWork(f.root, f.record, { command: f.command, apply: true }).status, 'synced');
  assert.equal(f.git(['rev-list', '--count', 'HEAD']), '2'); assert.equal(f.comments.length, 1);
});
test('signature display settings cannot contaminate machine-readable commit identity', t => {
  const f = historyFixture(t);
  const verifier = path.join(f.root, 'test-signature-verifier');
  fs.writeFileSync(verifier, '#!/bin/sh\nprintf "gpg: Signature made test fixture\\n" >&2\nexit 1\n', { mode: 0o755 });
  f.git(['config', 'gpg.program', verifier]); f.git(['config', 'log.showSignature', 'true']);
  const command = (cmd, args, input) => {
    const output = f.command(cmd, args, input);
    if (cmd === 'git' && args[0] === 'commit') {
      // Build a signed-looking local fixture without accessing any user's keys.
      // Git's normal signature display invokes this isolated verifier.
      const raw = f.git(['cat-file', 'commit', 'HEAD']).replace('\n\n', '\ngpgsig -----BEGIN PGP SIGNATURE-----\n fixture\n -----END PGP SIGNATURE-----\n\n');
      const signed = execFileSync('git', ['hash-object', '-t', 'commit', '-w', '--stdin'],
        { cwd: f.root, input: `${raw}\n`, encoding: 'utf8' }).trim();
      f.git(['update-ref', 'HEAD', signed]);
    }
    // Git versions differ on whether a synthetic signature invokes the verifier.
    // Give an unguarded machine-readable read the same contamination on every host.
    if (cmd === 'git' && args[0] === 'log' && args.includes('--format=%H') && !args.includes('--no-show-signature')) {
      return 'gpg: Signature made test fixture\n' + output;
    }
    return output;
  };
  const result = recordWork(f.root, f.record, { command, apply: true });
  assert.equal(result.status, 'synced'); assert.equal(result.commit, f.git(['rev-parse', 'HEAD']));
  assert.match(f.git(['cat-file', 'commit', 'HEAD']), /^gpgsig -----BEGIN PGP SIGNATURE-----$/m);
  assert.equal(f.git(['config', 'log.showSignature']), 'true');
  assert.equal(f.git(['config', 'gpg.program']), verifier);
  const unguarded = command('git', ['log', '-1', '--format=%H']);
  assert.match(unguarded, /^gpg: Signature made test fixture/);
  assert.notEqual(unguarded.trim(), result.commit);
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).commit, result.commit);
  assert.equal(f.comments.length, 1);
});
test('machine-readable git reads pin --no-show-signature', () => {
  // Check every machine-readable read, including paths not used by the fixture above.
  const src = fs.readFileSync(new URL('../../scripts/asdd/work.mjs', import.meta.url), 'utf8');
  const reads = src.match(/command\('git', \[[^\]]*--format=[^\]]*\]/g) ?? [];
  assert.ok(reads.length >= 5, `machine-readable git reads not found (pattern drifted): ${reads.length}`);
  assert.deepEqual(reads.filter(r => !r.includes('--no-show-signature')), []);
});

const isSearch = args => args.includes('search/issues');
const emptySearch = JSON.stringify({ total_count: 0, incomplete_results: false, items: [] });
function largeHistory(f, includeTask = true) {
  f.issues.push(...Array.from({ length: 2_200 }, (_, n) => ({ number: n + 10,
    html_url: `https://github.com/example/project/issues/${n + 10}`, body: 'Unrelated history', user: { id: 42 },
    ...(n % 2 ? { pull_request: {} } : {}) })));
  if (includeTask) f.issues.push({ number: 2_501, html_url: 'https://github.com/example/project/issues/2501',
    state: 'closed', title: 'Existing task', body: `<!-- asdd-task:${f.record.taskId} -->`, user: { id: 43 }, author_association: 'MEMBER' });
}
test('large history reuses a closed trusted task with one search and one current Issue read', t => {
  const f = fixture(t); largeHistory(f);
  const result = workStatus(f.root, f.record.taskId, { command: f.command });
  assert.equal(result.issue.url, 'https://github.com/example/project/issues/2501');
  assert.equal(result.issue.state, 'closed');
  assert.equal(f.calls.filter(c => isSearch(c.args)).length, 1);
  assert.equal(f.calls.filter(c => c.args[1] === 'repos/example/project/issues/2501').length, 1);
  assert.equal(f.calls.some(c => c.args[1]?.includes('/issues?')), false);
  assert.equal(fs.existsSync(path.join(f.root, '.asdd/local')), false);
});
test('search indexing delay falls back to bounded pages and finds historical records before creating', t => {
  const f = fixture(t); largeHistory(f);
  const command = (cmd, args, input) => isSearch(args) ? emptySearch : f.command(cmd, args, input);
  const result = recordWork(f.root, f.record, { command, apply: true });
  assert.equal(result.status, 'synced'); assert.equal(result.issue, 'https://github.com/example/project/issues/2501');
  const reads = f.calls.filter(c => c.args[1]?.includes('/issues?'));
  assert.equal(reads.length, 23);
  assert.deepEqual(reads.map(c => Number(new URL(`https://api.github.com/${c.args[1]}`).searchParams.get('page'))), Array.from({ length: 23 }, (_, n) => n + 1));
  assert.equal(reads.some(c => c.args.includes('--paginate')), false);
  assert.equal(f.issues.length, 2_201);
});
test('absence is confirmed by the terminal list page, not by zero search results', t => {
  const f = fixture(t); largeHistory(f, false);
  assert.equal(recordWork(f.root, f.record, { command: f.command, apply: true }).status, 'synced');
  assert.equal(f.calls.filter(c => c.args[1]?.includes('/issues?')).length, 23);
  const createAt = f.calls.findIndex(c => c.args[1] === 'create');
  assert.ok(createAt > f.calls.findLastIndex(c => c.args[1]?.includes('/issues?')));
  assert.equal(f.issues.length, 2_201);
});
test('the current Issue body and author override a stale search candidate', t => {
  for (const currentTrusted of [null, false, true]) {
    const f = fixture(t); largeHistory(f);
    const stale = currentTrusted === null ? { number: 99 } : { ...f.issues.at(-1), user: { id: 999 }, author_association: currentTrusted ? 'NONE' : 'MEMBER' };
    if (currentTrusted !== null) Object.assign(f.issues.at(-1), { user: { id: 999 }, author_association: currentTrusted ? 'MEMBER' : 'NONE' });
    const command = (cmd, args, input) => isSearch(args)
      ? JSON.stringify({ total_count: 1, incomplete_results: false, items: [stale] }) : f.command(cmd, args, input);
    assert.equal(workStatus(f.root, f.record.taskId, { command }).issue?.url ?? null, currentTrusted === false ? null : 'https://github.com/example/project/issues/2501');
    assert.equal(f.calls.some(c => c.args[1] === `repos/example/project/issues/${stale.number}`), true);
  }
});
test('GitHub repository capitalization preserves existing and created destinations', t => {
  for (const existing of [false, true]) {
    const f = fixture(t); if (existing) { largeHistory(f); f.issues.at(-1).html_url = 'https://github.com/Example/Project/issues/2501'; }
    const command = (cmd, args, input) => { const out = f.command(cmd, args, input); if (args[1] === 'create') { f.issues.at(-1).html_url = out.replace('example/project', 'Example/Project'); return f.issues.at(-1).html_url; } return out; };
    assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'synced');
    assert.equal(recordWork(f.root, f.record, { command, apply: true }).issue, f.issues.at(-1).html_url);
    assert.equal(workStatus(f.root, f.record.taskId, { command }).issue.url, f.issues.at(-1).html_url);
  }
});
test('multiple trusted exact task records remain an unsynced error', t => {
  const f = fixture(t); largeHistory(f);
  f.issues.push({ ...f.issues.at(-1), number: 2_502, html_url: 'https://github.com/example/project/issues/2502' });
  for (const indexed of [2, 1]) {
    const command = (cmd, args, input) => isSearch(args)
      ? JSON.stringify({ total_count: indexed, incomplete_results: false, items: f.issues.slice(-indexed) }) : f.command(cmd, args, input);
    const result = recordWork(f.root, f.record, { command, apply: true });
    assert.equal(result.status, 'unsynced'); assert.match(result.error, /Duplicate task/);
    assert.equal(result.failure.phase, 'issue-lookup'); assert.equal(f.comments.length, 0);
    assert.equal(f.calls.some(c => c.args[1] === 'comment' || c.args[1] === 'create'), false);
  }
});
test('incomplete, missing, changed and over-limit search responses never become absence', t => {
  const bad = [null, {}, { total_count: 0, items: [] }, { total_count: 0, incomplete_results: true, items: [] },
    { total_count: 1, incomplete_results: false, items: [] }, { total_count: 1_001, incomplete_results: false, items: [] },
    { total_count: 1, incomplete_results: false, items: [{ number: '1' }] }];
  for (const response of bad) {
    const f = fixture(t); let reached = false;
    const command = (cmd, args, input) => {
      if (isSearch(args)) { reached = true; return JSON.stringify(response); }
      return f.command(cmd, args, input);
    };
    const result = recordWork(f.root, f.record, { command, apply: true });
    assert.equal(reached, true); assert.equal(result.status, 'unsynced'); assert.match(result.error, /lookup is unconfirmed/);
    assert.equal(f.issues.length, 0); assert.equal(f.calls.some(c => c.args[1]?.includes('/issues?')), false);
  }
});
test('search pagination must be complete and stable before any candidate is adopted', t => {
  for (const changed of [true, false]) {
    const f = fixture(t); let pages = 0;
    const command = (cmd, args, input) => {
      if (!isSearch(args)) return f.command(cmd, args, input);
      pages++;
      return JSON.stringify({ total_count: pages === 2 && changed ? 102 : 101, incomplete_results: false,
        items: pages === 1 ? Array.from({ length: 100 }, (_, n) => ({ number: n + 1 })) : [] });
    };
    assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'unsynced');
    assert.equal(pages, 2); assert.equal(f.issues.length, 0);
  }
});
test('malformed list pages and malformed current Issue data stop before writes', t => {
  for (const mode of ['list', 'detail', 'json', 'actor-json', 'wrong-repo']) {
    const f = fixture(t); if (mode !== 'list' && mode !== 'json' && mode !== 'actor-json') largeHistory(f);
    const command = (cmd, args, input) => {
      if (mode === 'actor-json' && args[1] === 'user') return 'private-invalid-json';
      if (mode === 'json' && isSearch(args)) return 'private-invalid-json';
      if (mode === 'list' && args[1]?.includes('/issues?')) return JSON.stringify({ items: [] });
      if (args[1] === 'repos/example/project/issues/2501') return JSON.stringify(mode === 'detail'
        ? { number: 2501 } : { ...f.issues.at(-1), html_url: 'https://github.com/other/project/issues/2501' });
      return f.command(cmd, args, input);
    };
    const result = recordWork(f.root, f.record, { command, apply: true });
    assert.equal(result.status, 'unsynced'); assert.equal(result.failure.phase, mode === 'actor-json' ? 'recording-account' : 'issue-lookup');
    assert.doesNotMatch(JSON.stringify(result), /private-invalid-json/);
    assert.equal(f.calls.some(c => c.args[1] === 'create' || c.args[1] === 'comment'), false);
  }
});
test('timeout, authentication, communication and output limits are safe distinct failures', t => {
  for (const [kind, extra] of [['timeout', { code: 'ETIMEDOUT' }], ['authentication', { status: 1, stderr: 'HTTP 401 private-token' }],
    ['communication', { status: 1, stderr: 'Failed to connect private-token' }], ['output-limit', { code: 'ENOBUFS' }],
    ['rate-limit', { status: 1, stderr: 'HTTP 403 API rate limit exceeded private-token' }],
    ['rate-limit', { status: 1, stderr: 'HTTP 429 private-token' }], ['external', { status: 1, stderr: 'HTTP 403 Forbidden private-token' }]]) {
    const f = fixture(t);
    const command = (cmd, args, input) => {
      if (isSearch(args)) throw Object.assign(new Error('private-token'), extra);
      return f.command(cmd, args, input);
    };
    const result = recordWork(f.root, f.record, { command, apply: true });
    assert.equal(result.status, 'unsynced'); assert.deepEqual(result.failure, { kind, phase: 'issue-lookup', outcome: 'unconfirmed' });
    assert.doesNotMatch(JSON.stringify(result), /private-token/); assert.equal(f.issues.length, 0);
    assert.equal(JSON.parse(fs.readFileSync(path.join(f.root, '.asdd/local/work.json'))).tasks[f.record.taskId].status, 'unsynced');
  }
});
test('lost creation response plus search delay and lost receipt do not duplicate an Issue', t => {
  const f = fixture(t); let loseResponse = true;
  const command = (cmd, args, input) => {
    if (isSearch(args)) return emptySearch;
    const out = f.command(cmd, args, input);
    if (args[1] === 'create' && loseResponse) { loseResponse = false; throw Object.assign(new Error('private'), { code: 'ETIMEDOUT' }); }
    return out;
  };
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).failure.phase, 'issue-create');
  fs.unlinkSync(path.join(f.root, '.asdd/local/work.json'));
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'synced');
  assert.equal(f.issues.length, 1); assert.equal(f.comments.length, 0);
});
test('lost update response is reconciled by its event before commenting again', t => {
  const f = fixture(t); recordWork(f.root, f.record, { command: f.command, apply: true });
  f.record.summary = 'Changed'; let loseResponse = true;
  const command = (cmd, args, input) => {
    const out = f.command(cmd, args, input);
    if (args[1] === 'comment' && loseResponse) { loseResponse = false; throw Object.assign(new Error('private'), { code: 'ETIMEDOUT' }); }
    return out;
  };
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).failure.phase, 'issue-comment');
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'synced');
  assert.equal(f.comments.length, 1); assert.equal(f.issues.length, 1);
});
test('valid-shaped search overflow stops on its first page', t => {
  const f = fixture(t); let pages = 0;
  const command = (cmd, args, input) => {
    if (!isSearch(args)) return f.command(cmd, args, input);
    pages++;
    return JSON.stringify({ total_count: 1_001, incomplete_results: false,
      items: Array.from({ length: pages <= 10 ? 100 : 1 }, (_, n) => ({ number: (pages - 1) * 100 + n + 1 })) });
  };
  assert.equal(recordWork(f.root, f.record, { command, apply: true }).status, 'unsynced');
  assert.equal(pages, 1); assert.equal(f.issues.length, 0);
});
test('comment pagination preserves all records beyond one page', t => {
  const f = fixture(t); largeHistory(f);
  f.comments.push(...Array.from({ length: 201 }, (_, n) => ({ body: `record-${n}`, user: { id: 42 } })));
  const result = workStatus(f.root, f.record.taskId, { command: f.command });
  assert.equal(result.comments.length, 201); assert.equal(result.comments.at(-1).body, 'record-200');
  assert.equal(f.calls.filter(c => c.args[1]?.includes('/comments?')).length, 3);
});
test('the real child-process adapter redacts authentication errors for record and status CLI', t => {
  const f = fixture(t), bin = path.join(f.root, 'bin'); fs.mkdirSync(bin);
  fs.writeFileSync(path.join(bin, 'gh'), '#!/bin/sh\nif [ "$1 $2" = "api user" ]; then printf \'{"id":42}\\n\'; else printf \'HTTP 401 private-token\\n\' >&2; exit 1; fi\n', { mode: 0o755 });
  const file = path.join(f.root, 'record.json'); fs.writeFileSync(file, JSON.stringify(f.record));
  const plugin = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
  const env = { ...process.env, PATH: `${bin}${path.delimiter}${process.env.PATH}`,
    FF_DEV_TOOLKIT_ROOT: plugin, CLAUDE_PLUGIN_ROOT: plugin, GROK_PLUGIN_ROOT: plugin };
  const script = fileURLToPath(new URL('../../scripts/asdd/work.mjs', import.meta.url));
  for (const args of [['--record', file, '--apply'], ['--status', f.record.taskId]]) {
    const result = spawnSync(process.execPath, [script, '--root', f.root, ...args], { env, encoding: 'utf8', timeout: 10_000 });
    assert.equal(result.status, 1, result.stderr); assert.doesNotMatch(result.stdout + result.stderr, /private-token/);
    if (args[0] === '--record') assert.equal(JSON.parse(result.stdout).failure.kind, 'authentication');
    else assert.match(result.stderr, /authentication/);
  }
});

// Filing options: link an Issue filed before recording, and choose labels when filing.
const isCall = (f, sub) => f.calls.some(c => c.args[1] === sub);
const countCalls = (f, sub) => f.calls.filter(c => c.args[1] === sub).length;
const labelReads = f => f.calls.filter(c => c.args[1]?.startsWith('repos/example/project/labels?')).length;
const filedArgs = f => f.calls.find(c => c.args[1] === 'create').args;
// The event of the fixture record and the calls of a first and a second record of it, pinned from
// the runtime before `issue` and `labels` existed.
const PINNED_EVENT = '1721eaa59408b85a386e5213b616caeaa0f5d253c3790ff54bd81c026d8b6e79';
const PINNED_SEARCH = ['api', '--method', 'GET', 'search/issues', '-f', 'q=repo:example/project is:issue in:body "asdd-task:notice-01"', '-f', 'per_page=100', '-f', 'page=1'];
const PINNED_CALLS = [
  ['api', 'user'], PINNED_SEARCH, ['api', 'repos/example/project/issues?state=all&per_page=100&page=1'],
  ['issue', 'create', '--repo', 'example/project', '--title', 'お知らせ', '--body-file', '-'],
  ['api', 'user'], PINNED_SEARCH, ['api', 'repos/example/project/issues/1'], ['api', 'repos/example/project/issues?state=all&per_page=100&page=1'],
  ['api', 'repos/example/project/issues/1/comments?per_page=100&page=1'], ['issue', 'comment', '1', '--repo', 'example/project', '--body-file', '-'],
];
test('records that name no Issue or labels keep the event, calls and create argv unchanged', t => {
  for (const extra of [{}, { labels: [] }]) {
    const f = fixture(t);
    const preview = recordWork(f.root, { ...f.record, ...extra }, { command: f.command });
    assert.equal(preview.event, PINNED_EVENT);
    assert.equal(Object.hasOwn(preview, 'requested'), Object.keys(extra).length > 0);
    const result = recordWork(f.root, { ...f.record, ...extra }, { command: f.command, apply: true });
    assert.equal(result.status, 'synced', result.error);
    assert.equal(Object.hasOwn(result, 'labels'), false); assert.equal(Object.hasOwn(result, 'linked'), false);
    f.record.summary = 'レビュー済み';
    assert.equal(recordWork(f.root, { ...f.record, ...extra }, { command: f.command, apply: true }).status, 'synced');
    assert.deepEqual(f.calls.map(c => c.args), PINNED_CALLS);
  }
  // Naming the filing options leaves the record's identity alone.
  const f = fixture(t);
  assert.equal(recordWork(f.root, { ...f.record, issue: 7, labels: ['bug'] }, { command: f.command }).event, PINNED_EVENT);
  assert.deepEqual(recordWork(f.root, { ...f.record, issue: 7, labels: ['bug'] }, { command: f.command }).requested, { issue: 7, labels: ['bug'] });
  assert.equal(f.calls.length, 0);
});
test('a named existing Issue is linked once and later records and status find it without naming it', t => {
  for (const opener of [{ user: { id: 42 }, body: '手で書いた計画' }, { user: { id: 43 }, author_association: 'COLLABORATOR', body: null }]) {
    const f = fixture(t);
    f.issues.push({ number: 5, html_url: 'https://github.com/example/project/issues/5', state: 'open', title: '既存', ...opener });
    const first = recordWork(f.root, { ...f.record, issue: 5, labels: ['enhancement'] }, { command: f.command, apply: true });
    assert.equal(first.status, 'synced', first.error); assert.equal(first.linked, true);
    assert.equal(first.issue, 'https://github.com/example/project/issues/5');
    assert.equal(f.issues[0].body, `${opener.body ? `${opener.body}\n\n` : ''}<!-- asdd-task:notice-01 -->\n`);
    assert.equal(f.issues.length, 1); assert.equal(isCall(f, 'create'), false);
    assert.equal(f.comments.length, 1); assert.match(f.comments[0].body, /初稿を作成/);
    // An existing Issue keeps the labels people gave it.
    assert.deepEqual(first.labels, { applied: [], skipped: [{ name: 'enhancement', reason: 'existing-issue' }] });
    assert.equal(labelReads(f), 0);
    // The same record without the number is the same event: no second edit or comment.
    assert.equal(recordWork(f.root, f.record, { command: f.command, apply: true }).issue, 'https://github.com/example/project/issues/5');
    assert.equal(f.comments.length, 1); assert.equal(countCalls(f, 'edit'), 1);
    f.record.summary = 'レビュー済み';
    assert.equal(recordWork(f.root, { ...f.record, issue: 5 }, { command: f.command, apply: true }).status, 'synced');
    assert.equal(f.comments.length, 2); assert.equal(countCalls(f, 'edit'), 1); assert.equal(isCall(f, 'create'), false);
    assert.equal(workStatus(f.root, f.record.taskId, { command: f.command }).issue.url, 'https://github.com/example/project/issues/5');
  }
});
test('a lost link response is reconciled by its marker without editing again', t => {
  const f = fixture(t); let loseResponse = true;
  f.issues.push({ number: 5, html_url: 'https://github.com/example/project/issues/5', body: '計画', user: { id: 42 } });
  const command = (cmd, args, input) => {
    const out = f.command(cmd, args, input);
    if (args[1] === 'edit' && loseResponse) { loseResponse = false; throw Object.assign(new Error('private'), { code: 'ETIMEDOUT' }); }
    return out;
  };
  const record = { ...f.record, issue: 5 };
  assert.deepEqual(recordWork(f.root, record, { command, apply: true }).failure, { kind: 'timeout', phase: 'issue-link', outcome: 'unconfirmed' });
  assert.equal(f.comments.length, 0);
  const retry = recordWork(f.root, record, { command, apply: true });
  assert.equal(retry.status, 'synced', retry.error); assert.equal(retry.issue, 'https://github.com/example/project/issues/5');
  assert.equal(countCalls(f, 'edit'), 1); assert.equal(f.comments.length, 1); assert.equal(f.issues.length, 1);
  // A listing that lags behind the fresh read misses the marker; the fresh read still keeps it single.
  const g = fixture(t);
  g.issues.push({ number: 5, html_url: 'https://github.com/example/project/issues/5', body: '計画\n\n<!-- asdd-task:notice-01 -->\n', user: { id: 42 } });
  const stale = (cmd, args, input) => {
    if (args.includes('search/issues')) { g.calls.push({ cmd, args, input }); return emptySearch; }
    if (args[1]?.startsWith('repos/example/project/issues?')) { g.calls.push({ cmd, args, input }); return JSON.stringify([{ ...g.issues[0], body: '計画' }]); }
    return g.command(cmd, args, input);
  };
  const linked = recordWork(g.root, { ...g.record, issue: 5 }, { command: stale, apply: true });
  assert.equal(linked.status, 'synced', linked.error); assert.equal(isCall(g, 'edit'), false);
  assert.equal(g.issues[0].body, '計画\n\n<!-- asdd-task:notice-01 -->\n'); assert.equal(g.comments.length, 1);
});
test('linking refuses pull requests, other repositories, untrusted openers, other tasks and a task recorded elsewhere before any write', t => {
  const named = { number: 5, html_url: 'https://github.com/example/project/issues/5', body: '計画', user: { id: 42 } };
  const cases = [
    ['pull request', { ...named, html_url: 'https://github.com/example/project/pull/5', pull_request: {} }, /pull request/, 'issue-link'],
    ['untrusted opener', { ...named, user: { id: 999 }, author_association: 'CONTRIBUTOR' }, /cannot be linked/, 'issue-link'],
    // A marker someone else wrote does not make their Issue a record of this task.
    ['untrusted opener with this task', { ...named, user: { id: 999 }, author_association: 'CONTRIBUTOR', body: '計画\n<!-- asdd-task:notice-01 -->' }, /cannot be linked/, 'issue-link'],
    ['another task', { ...named, body: '計画\n<!-- asdd-task:other-task -->' }, /another task/, 'issue-link'],
    ['task recorded elsewhere', { ...named, number: 7, html_url: 'https://github.com/example/project/issues/7', body: `<!-- asdd-task:notice-01 -->` }, /already recorded in Issue 7/, 'issue-lookup'],
  ];
  for (const [label, issue, reason, phase] of cases) {
    const f = fixture(t); f.issues.push(issue);
    if (label === 'task recorded elsewhere') f.issues.push(named);
    const result = recordWork(f.root, { ...f.record, issue: 5 }, { command: f.command, apply: true });
    assert.equal(result.status, 'unsynced', label); assert.match(result.error, reason, label); assert.equal(result.failure.phase, phase, label);
    assert.equal(['create', 'edit', 'comment'].some(sub => isCall(f, sub)), false, label);
  }
  // A transferred Issue answers from another repository; a missing one answers 404.
  for (const [label, detail, check] of [
    ['other repository', () => JSON.stringify({ ...named, html_url: 'https://github.com/other/project/issues/5' }), r => assert.match(r.error, /destination differs/)],
    ['missing', () => { throw Object.assign(new Error('private-token'), { status: 1, stderr: 'HTTP 404 Not Found private-token' }); }, r => assert.equal(r.failure.kind, 'external')],
    ['unconfirmed', null, r => assert.match(r.error, /not confirmed/)],
  ]) {
    const f = fixture(t); if (!detail) f.issues.push({ ...named });
    const command = (cmd, args, input) => {
      if (detail && args[1] === 'repos/example/project/issues/5') return detail();
      if (args[1] === 'edit') { f.calls.push({ cmd, args, input }); return 'https://github.com/example/project/issues/5'; } // Accepted but never stored.
      return f.command(cmd, args, input);
    };
    const result = recordWork(f.root, { ...f.record, issue: 5 }, { command, apply: true });
    assert.equal(result.status, 'unsynced', label); assert.equal(result.failure.phase, 'issue-link', label); check(result);
    assert.doesNotMatch(JSON.stringify(result), /private-token/);
    assert.equal(['create', 'comment'].some(sub => isCall(f, sub)), false, label);
    assert.equal(isCall(f, 'edit'), label === 'unconfirmed', label);
  }
});
test('labels are verified across pages and only existing names reach the create argv', t => {
  const f = fixture(t);
  f.labels.push(...Array.from({ length: 120 }, (_, n) => ({ name: `area:${n}` })), { name: 'enhancement' }, { name: 'priority:medium' }, { name: 'bug' });
  const result = recordWork(f.root, { ...f.record, labels: ['enhancement', 'priority:medium', 'Bug', 'missing'] }, { command: f.command, apply: true });
  assert.equal(result.status, 'synced', result.error);
  assert.deepEqual(filedArgs(f), ['issue', 'create', '--repo', 'example/project', '--title', 'お知らせ',
    '--label', 'enhancement', '--label', 'priority:medium', '--body-file', '-']);
  // Names match exactly, as create-issue matches them.
  assert.deepEqual(result.labels, { applied: ['enhancement', 'priority:medium'],
    skipped: [{ name: 'Bug', reason: 'absent' }, { name: 'missing', reason: 'absent' }] });
  assert.equal(labelReads(f), 2); assert.deepEqual(f.issues[0].labels.map(label => label.name), ['enhancement', 'priority:medium']);
  // Later records of the task leave the filed Issue's labels alone.
  f.record.summary = '更新';
  const next = recordWork(f.root, { ...f.record, labels: ['bug'] }, { command: f.command, apply: true });
  assert.deepEqual(next.labels, { applied: [], skipped: [{ name: 'bug', reason: 'existing-issue' }] });
  assert.equal(labelReads(f), 2); assert.equal(countCalls(f, 'create'), 1); assert.equal(isCall(f, 'edit'), false);
});
test('a failed or malformed label lookup files the Issue without labels and reports them unverified', t => {
  for (const mode of ['error', 'malformed', 'not-a-list']) {
    const f = fixture(t); f.labels.push({ name: 'enhancement' });
    const command = (cmd, args, input) => {
      if (args[1]?.startsWith('repos/example/project/labels?')) {
        f.calls.push({ cmd, args, input });
        if (mode === 'error') throw Object.assign(new Error('private-token'), { status: 1, stderr: 'HTTP 403 private-token' });
        return mode === 'malformed' ? JSON.stringify([{ id: 1 }]) : JSON.stringify({ names: ['enhancement'] });
      }
      return f.command(cmd, args, input);
    };
    const result = recordWork(f.root, { ...f.record, labels: ['enhancement'] }, { command, apply: true });
    assert.equal(result.status, 'synced', mode);
    assert.deepEqual(result.labels, { applied: [], skipped: [{ name: 'enhancement', reason: 'unverified' }] }, mode);
    assert.deepEqual(filedArgs(f), ['issue', 'create', '--repo', 'example/project', '--title', 'お知らせ', '--body-file', '-'], mode);
    assert.doesNotMatch(JSON.stringify(result), /private-token/);
  }
});
test('a lost creation response keeps the labels report of the filing that happened', t => {
  const f = fixture(t); f.labels.push({ name: 'enhancement' }); let loseResponse = true;
  const command = (cmd, args, input) => {
    const out = f.command(cmd, args, input);
    if (args[1] === 'create' && loseResponse) { loseResponse = false; throw Object.assign(new Error('private'), { code: 'ETIMEDOUT' }); }
    return out;
  };
  const record = { ...f.record, labels: ['enhancement'] };
  assert.equal(recordWork(f.root, record, { command, apply: true }).failure.phase, 'issue-create');
  const retry = recordWork(f.root, record, { command, apply: true });
  assert.equal(retry.status, 'synced', retry.error); assert.equal(f.issues.length, 1);
  assert.deepEqual(retry.labels, { applied: ['enhancement'], skipped: [] }); assert.deepEqual(f.issues[0].labels, [{ name: 'enhancement' }]);
  // Asking for other names on the same event does not reuse a report that never covered them.
  const changed = recordWork(f.root, { ...f.record, labels: ['enhancement', 'bug'] }, { command, apply: true });
  assert.deepEqual(changed.labels, { applied: [], skipped: [{ name: 'enhancement', reason: 'existing-issue' }, { name: 'bug', reason: 'existing-issue' }] });
  assert.equal(countCalls(f, 'create'), 1); assert.equal(f.issues.length, 1);
  // A failure before this run records the Issue reports no labels, though an earlier run kept one.
  const failEarly = (cmd, args, input) => {
    if (args[1] === 'user') throw Object.assign(new Error('private'), { code: 'ETIMEDOUT' });
    return command(cmd, args, input);
  };
  const early = recordWork(f.root, { ...f.record, labels: ['bug'] }, { command: failEarly, apply: true });
  assert.equal(early.status, 'unsynced'); assert.equal(early.issue, 'https://github.com/example/project/issues/1');
  assert.equal(Object.hasOwn(early, 'labels'), false);
});
test('a filing that truly failed is never reported as labels applied to the Issue used afterwards', t => {
  // Linked afterwards: the named Issue already carries the label, but this record did not apply it.
  // Found afterwards: another trusted record of the task exists, with or without the label.
  // A retry that drops `labels` is the same event, and reports no labels at all.
  const existingLabel = { name: 'enhancement', reason: 'existing-issue' };
  for (const [variant, existing, retryRecord, reported] of [
    ['linked', { number: 5, body: '計画', labels: [{ name: 'enhancement' }] }, r => ({ ...r, issue: 5 }), { applied: [], skipped: [existingLabel] }],
    ['found', { number: 7, body: '<!-- asdd-task:notice-01 -->', labels: [] }, r => r, { applied: [], skipped: [existingLabel] }],
    ['found labeled', { number: 7, body: '<!-- asdd-task:notice-01 -->', labels: [{ name: 'enhancement' }] }, r => r, { applied: [], skipped: [existingLabel] }],
    ['linked without labels', { number: 5, body: '計画', labels: [{ name: 'enhancement' }] }, (_, base) => ({ ...base, issue: 5 }), null],
    ['filed without labels', null, (_, base) => base, null],
  ]) {
    const f = fixture(t); f.labels.push({ name: 'enhancement' });
    const failFiling = (cmd, args, input) => {
      if (args[1] === 'create') { f.calls.push({ cmd, args, input }); throw Object.assign(new Error('private'), { status: 1, stderr: 'HTTP 422 private' }); }
      return f.command(cmd, args, input);
    };
    const record = { ...f.record, labels: ['enhancement'] };
    const failed = recordWork(f.root, record, { command: failFiling, apply: true });
    assert.equal(failed.failure.phase, 'issue-create', variant);
    // No Issue was confirmed, so nothing was applied.
    assert.equal(Object.hasOwn(failed, 'labels'), false, variant);
    if (existing) f.issues.push({ html_url: `https://github.com/example/project/issues/${existing.number}`, user: { id: 42 }, ...existing });
    const retry = recordWork(f.root, retryRecord(record, f.record), { command: f.command, apply: true });
    assert.equal(retry.status, 'synced', retry.error);
    assert.equal(retry.issue, `https://github.com/example/project/issues/${existing?.number ?? 1}`, variant);
    if (reported) assert.deepEqual(retry.labels, reported, variant);
    else assert.equal(Object.hasOwn(retry, 'labels'), false, variant);
    if (!existing) assert.deepEqual(f.issues[0].labels, [], variant);
  }
});
test('issue and labels values are validated before any GitHub call', t => {
  const f = fixture(t);
  for (const extra of [{ issue: 0 }, { issue: -1 }, { issue: '5' }, { issue: 1.5 }, { issue: null }, { labels: 'bug' }, { labels: [''] },
    { labels: [' bug'] }, { labels: ['a,b'] }, { labels: ['say "hi"'] }, { labels: ['bug', 'Bug'] },
    { labels: [1] }, { labels: ['line\nbreak'] }, { labels: null }]) {
    assert.throws(() => recordWork(f.root, { ...f.record, ...extra }, { command: f.command, apply: true }), undefined, JSON.stringify(extra));
  }
  assert.equal(f.calls.length, 0); assert.equal(fs.existsSync(path.join(f.root, '.asdd/local')), false);
  // Length is left to the exact-match check, which reports a name the repository lacks as absent.
  assert.equal(recordWork(f.root, { ...f.record, labels: ['x'.repeat(80), 'ラベル'] }, { command: f.command }).requested.labels.length, 2);
});
