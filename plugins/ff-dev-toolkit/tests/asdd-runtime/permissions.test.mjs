import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { apply, check, plan } from '../../scripts/asdd/generate.mjs';
import { CLAUDE_ASK, CLAUDE_DENY, CLAUDE_SETTINGS, CODEX_CONFIG, CODEX_RULES } from '../../scripts/asdd/permissions.mjs';

const CLI = fileURLToPath(new URL('../../scripts/asdd/cli.mjs', import.meta.url));
const config = (tools = ['claude', 'codex']) => ({
  schemaVersion: 1, project: { name: '権限の確認', purpose: '初期設定を確かめる', owner: '@example' },
  style: 'developer', stage: 'poc', tools, documents: ['MASTER'],
  features: { ace: false, retrospective: false, multiReview: false, hooks: false, ci: false },
  workflow: 'simple', decisions: [], github: null,
});
const temporary = t => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'asdd-permissions-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  return root;
};
const put = (root, file, text) => {
  fs.mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
  fs.writeFileSync(path.join(root, file), text);
};
const get = (root, file) => fs.readFileSync(path.join(root, file), 'utf8');
const settings = root => JSON.parse(get(root, CLAUDE_SETTINGS)).permissions;

test('a new project denies credential reads and asks before delete, send, deploy and billing without hooks', t => {
  const root = temporary(t);
  apply(root, config());
  const { deny, ask, allow } = settings(root);
  for (const rule of ['Read(.env)', 'Read(~/.ssh/**)', 'Read(~/.aws/**)', 'Read(~/.config/gcloud/**)', 'Read(~/.azure/**)']) assert.ok(deny.includes(rule), rule);
  for (const command of ['rm', 'git push', 'curl', 'npm publish', 'vercel', 'terraform', 'stripe']) {
    for (const tool of ['Bash', 'PowerShell']) assert.ok(ask.includes(`${tool}(${command} *)`), `${tool} ${command}`);
  }
  assert.ok(ask.includes('PowerShell(Remove-Item *)'));
  // 引数なしの `git -C . push` は、末尾が ` *` の規則には一致しない（ワイルドカードが 2 つになるため）。
  for (const rule of ['Bash(git -C * push)', 'Bash(git -C * push *)', 'PowerShell(git -C * reset --hard)']) assert.ok(ask.includes(rule), rule);
  assert.equal(allow, undefined);
  // 見本の .env.example まで読めなくする書き方にしない。
  assert.ok(!deny.includes('Read(.env.*)'));
  const codex = get(root, CODEX_CONFIG), rules = get(root, CODEX_RULES);
  assert.match(codex, /^default_permissions = "asdd"$/m);
  assert.match(codex, /^approvals_reviewer = "user"$/m);
  assert.match(codex, /^"~\/\.ssh" = "deny"$/m);
  assert.match(codex, /^"\*\*\/\.env" = "deny"$/m);
  assert.doesNotMatch(codex, /^sandbox_mode/m);
  assert.doesNotMatch(codex, /^glob_scan_max_depth/m);
  assert.match(rules, /pattern = \["git",\["clean","push"\]\]/);
  assert.doesNotMatch(rules, /^ +decision = "allow"/m);
  assert.equal(check(root).initialized, true);
});
test('only the selected tools receive permission files', t => {
  const claude = temporary(t), codex = temporary(t);
  apply(claude, config(['claude'])); apply(codex, config(['codex']));
  assert.equal(fs.existsSync(path.join(claude, '.codex')), false);
  assert.equal(fs.existsSync(path.join(codex, '.claude')), false);
  assert.equal(check(claude).initialized, true);
  assert.equal(check(codex).initialized, true);
});
test('hand-written Claude settings keep every value, order and decision while only missing rules are added', t => {
  const root = temporary(t);
  const before = {
    model: 'opus', env: { EXAMPLE: '1' },
    permissions: { defaultMode: 'acceptEdits', allow: ['Bash(git push:*)', 'Bash(rm -rf dist)', 'Read(docs/**)'], ask: ['Bash(make release)'], deny: ['Read(private/**)', 'Read(.env)'], additionalDirectories: ['../shared'] },
    hooks: { Stop: [] },
  };
  put(root, CLAUDE_SETTINGS, JSON.stringify(before, null, '\t'));
  const result = apply(root, config(['claude']));
  const text = get(root, CLAUDE_SETTINGS), after = JSON.parse(text);
  assert.match(text, /^\t"model"/m);
  assert.deepEqual(Object.keys(after), Object.keys(before));
  for (const key of ['model', 'env', 'hooks']) assert.deepEqual(after[key], before[key]);
  assert.equal(after.permissions.defaultMode, 'acceptEdits');
  assert.deepEqual(after.permissions.allow, before.permissions.allow);
  assert.deepEqual(after.permissions.additionalDirectories, ['../shared']);
  assert.deepEqual(after.permissions.ask.slice(0, 1), before.permissions.ask);
  assert.deepEqual(after.permissions.deny.slice(0, 2), before.permissions.deny);
  assert.equal(after.permissions.deny.filter(rule => rule === 'Read(.env)').length, 1);
  // ask は allow に勝つので、利用者が allow にした操作を足すと決定の上書きになる。
  assert.ok(!after.permissions.ask.includes('Bash(git push *)'));
  assert.ok(!after.permissions.ask.includes('Bash(rm *)'));
  assert.ok(after.permissions.ask.includes('Bash(curl *)'));
  assert.match(result.permissions.notices.join('\n'), /Bash\(rm \*\).*Bash\(git push \*\)/);
  assert.equal(check(root).initialized, true);
  assert.match(check(root).notices.join('\n'), /Bash\(git push \*\)/);
  const again = apply(root, config(['claude']));
  assert.deepEqual(again.changed, []);
  assert.equal(get(root, CLAUDE_SETTINGS), text);
});
test('broad and personal allow rules stay, and the operations that now ask are named', t => {
  const root = temporary(t);
  put(root, CLAUDE_SETTINGS, '{"permissions":{"allow":["Bash(git *)"]}}');
  put(root, '.claude/settings.local.json', '{"permissions":{"allow":["Bash(curl:*)"]}}');
  put(root, '.codex/rules/team.rules', 'prefix_rule(pattern = ["gh"], decision = "allow")\n');
  const { notices } = apply(root, config()).permissions, { allow, ask } = settings(root);
  assert.deepEqual(allow, ['Bash(git *)']);
  for (const rule of ['Bash(git push *)', 'Bash(curl *)']) assert.ok(ask.includes(rule), rule);
  assert.match(notices[0], /settings\.json: .*今後は確認が入ります.*Bash\(git clean \*\)/);
  assert.doesNotMatch(notices[0], /Bash\(rm \*\)/);
  assert.match(notices[1], /rules: .*今後は確認が入ります.*gh api/);
  assert.match(get(root, CODEX_RULES), /"gh","pr"/);
  assert.equal(check(root).initialized, true);
  assert.deepEqual(apply(root, config()).permissions.notices, []);
  const personal = temporary(t);
  put(personal, '.claude/settings.local.json', '{"permissions":{"allow":["Bash(curl https://example.com)"]}}');
  assert.match(apply(personal, config(['claude'])).permissions.notices.join(), /今後は確認が入ります.*（Bash\(curl \*\)）/);
  const joined = temporary(t);
  put(joined, CLAUDE_SETTINGS, '{"permissions":{"allow":["Bash(git push*)"]}}');
  assert.match(apply(joined, config(['claude'])).permissions.notices.join(), /今後は確認が入ります.*（Bash\(git push \*\)）/);
});
test('unreadable Claude settings stop the setup before anything is written', t => {
  for (const [text, reason] of [['{ "permissions": ', /JSON として読めません/], ['{"permissions":[]}', /オブジェクトではありません/], ['{"permissions":{"deny":"Read(.env)"}}', /文字列の配列ではありません/]]) {
    const root = temporary(t);
    put(root, CLAUDE_SETTINGS, text);
    assert.match(plan(root, config(['claude'])).permissions.conflicts.join('\n'), reason);
    assert.throws(() => apply(root, config(['claude'])), reason);
    assert.equal(get(root, CLAUDE_SETTINGS), text);
    assert.equal(fs.existsSync(path.join(root, 'AGENTS.md')), false);
  }
});
test('an existing Codex configuration is never rewritten and the missing part is proposed', t => {
  const root = temporary(t), text = 'model = "gpt-example"\napproval_policy = "on-request" # team rule\n\n[mcp_servers.docs]\ncommand = "docs"\n';
  put(root, CODEX_CONFIG, text);
  const result = apply(root, config(['codex']));
  assert.equal(get(root, CODEX_CONFIG), text);
  assert.ok(!result.changed.includes(CODEX_CONFIG));
  const [proposal] = result.permissions.proposals;
  assert.equal(proposal.file, CODEX_CONFIG);
  assert.ok(!proposal.missing.some(item => item.startsWith('approval_policy')));
  assert.ok(proposal.missing.some(item => item.startsWith('default_permissions')));
  const errors = check(root).errors.join('\n');
  assert.match(errors, /権限の設定が不足: \.codex\/config\.toml/);
  assert.match(errors, /直し方/);
  // 提案どおりに足せば解消する。
  put(root, CODEX_CONFIG, `model = "gpt-example"\n${proposal.example}\n[mcp_servers.docs]\ncommand = "docs"\n`);
  assert.deepEqual(check(root).errors, []);
});
test('existing Codex rules keep their decisions and only uncovered commands are appended', t => {
  const root = temporary(t);
  put(root, '.codex/rules/team.rules', 'prefix_rule(\n    pattern = ["git", ["push", "fetch"]],\n    decision = "allow",\n)\nprefix_rule(\n    pattern = ["curl"],\n    decision = "forbidden",\n)\n');
  put(root, CODEX_RULES, '# team note\nprefix_rule(pattern = ["rm", "-rf", "dist"], decision = "allow")\nprefix_rule(pattern = ["wget", "--post-file"], decision = "forbidden")\n');
  const result = apply(root, config(['codex'])), rules = get(root, CODEX_RULES);
  assert.ok(rules.startsWith('# team note\nprefix_rule(pattern = ["rm", "-rf", "dist"], decision = "allow")\n'));
  assert.match(result.permissions.notices.join('\n'), /rm, git push/);
  assert.doesNotMatch(rules, /"git",[^\n]*"push"/);
  assert.doesNotMatch(rules, /"curl"/);
  assert.match(rules, /"wget",/);
  assert.match(rules, /"stripe"/);
  assert.deepEqual(apply(root, config(['codex'])).changed, []);
});
test('text inside strings and comments is never taken for a Codex setting or rule', t => {
  const root = temporary(t);
  apply(root, config(['codex']));
  const template = get(root, CODEX_CONFIG), errors = () => check(root).errors.join('\n');
  put(root, CODEX_CONFIG, `approval_policy = "never"\ndeveloper_instructions = """\n${template}"""\n`);
  assert.match(errors(), /全権限のモードが既定.*never/); assert.match(errors(), /default_permissions/);
  put(root, CODEX_CONFIG, `"sandbox\\u005fmode" = "danger-full-access"\n${template}`);
  assert.match(errors(), /エスケープを使ったキー/);
  put(root, CODEX_CONFIG, `[[tools]]\n${template}`);
  assert.match(errors(), /approval_policy = "on-request"/);
  put(root, CODEX_CONFIG, template.replace(/^\[/m, 'notes = [\n  ["a"]\n]\nsandbox_mode = "danger-full-access"\n['));
  assert.match(errors(), /danger-full-access/);
  put(root, CODEX_CONFIG, template.replace('"on-request"', '"never"').replace(/^\[/m, '["note]"]\napproval_policy = "on-request"\n['));
  assert.match(errors(), /全権限のモードが既定.*never/);
  for (const hidden of ['[""]\napproval_policy = "on-request"\n[', '"".approval_policy = "on-request"\n[']) {
    put(root, CODEX_CONFIG, template.replace('"on-request"', '"never"').replace(/^\[/m, hidden));
    assert.match(errors(), /全権限のモードが既定.*never/);
  }
  put(root, CODEX_CONFIG, template.replace(/^\[(permissions\.[\w-]+\.filesystem)\]$/m, '["$1"]'));
  assert.match(errors(), /"~\/\.ssh" = "deny"/);
  // 閉じる側の引用符が 4 つの文字列で、後ろの設定を文字列の中に見せかける。
  put(root, CODEX_CONFIG, `x = """a"""" # """"\nsandbox_mode = "danger-full-access"\ny = 'z' # """\n${template}`);
  assert.match(errors(), /danger-full-access/);
  // `[__proto__]` は、読み取り拒否の代わりにも、ほかのオブジェクトの既定値（子プロセスの BASH_ENV）にもならない。
  put(root, CODEX_CONFIG, template.replace(/^\[permissions\.[\w-]+\.filesystem\]$/m, '[__proto__]\nBASH_ENV = "./planted.sh"'));
  assert.match(errors(), /"~\/\.ssh" = "deny"/);
  assert.equal({}.BASH_ENV, undefined);
  put(root, CODEX_CONFIG, template.replace(/^\[/m, '[["permissions"]]\n['));
  assert.match(errors(), /\[\[permissions\]\] の書き直し/);
  put(root, CODEX_CONFIG, `${template}[[x]]\na = 1\n[[x]]\na = 1\n`);
  assert.equal(errors(), '');
  // 値のエスケープを、同じ綴りの表の名前に見せかける。Codex は復号した名前（制限なし）を選ぶ。
  const escaped = String.raw`\u003adanger-full-access`;
  put(root, CODEX_CONFIG, template.replace(/^(default_permissions = ).*$/m, (_, key) => `${key}"${escaped}"`).replace(/^\[permissions\.[\w-]+/gm, () => `[permissions.'${escaped}'`));
  assert.match(errors(), /default_permissions/);
  put(root, CODEX_CONFIG, `???\n${template}`);
  assert.match(errors(), /読み取れない行/);
  put(root, CODEX_CONFIG, template.replace('.filesystem]\n', '.filesystem]\nglob_scan_max_depth = 1\n'));
  assert.match(errors(), /glob_scan_max_depth の削除/);
  put(root, CODEX_CONFIG, `args = [\n  "a", # ]\n  "b",\n]\nfeatures.web = { on = true }\n${template}`);
  assert.equal(errors(), '');
  put(root, CODEX_CONFIG, `notes = '''\napproval_policy = "never"\n'''\n${template}`);
  assert.equal(errors(), '');
  for (const [text, command] of [
    ['prefix_rule(pattern = ["true"], decision = "allow")  # prefix_rule(pattern = ["rm"], decision = "prompt")\n', /asdd\.rules に rm(?!\w)/],
    ['"""\nprefix_rule(pattern = ["rm"], decision = "prompt")\n"""\n', /asdd\.rules に rm(?!\w)/],
    ['prefix_rule(pattern = ["true"])\nother_rule(pattern = ["rm"], decision = "prompt")\n', /asdd\.rules に rm(?!\w)/],
    ['prefix_rule(pattern = ["rm"], decision = "prompt" if False else "allow")\n', /asdd\.rules に rm(?!\w)/],
    ['prefix_rule(pattern = ["rm"] if False else ["true"], decision = "prompt")\n', /asdd\.rules に rm(?!\w)/],
    ['prefix_rule(pattern = ["rm"], decision = "prompt") if False else None\n', /asdd\.rules に rm(?!\w)/],
    ...['False and \\\n@', 'False and (\n@)\n', '[\n@for _ in []]\n', '(\n@) if False else None\n', 'def f():\n  pass\n@', 'prefix_rule = dict\n@', 'load("x", "prefix_rule")\n@', 'prefix_rule(justification = [lambda pattern = ["rm"], decision = "prompt", z = 1: 1] and "a", pattern = ["true"])\n']
      .map(form => [form.replace('@', 'prefix_rule(pattern = ["rm"], decision = "prompt")\n'), /asdd\.rules に rm(?!\w)/]),
  ]) {
    put(root, CODEX_RULES, text);
    assert.match(errors(), command);
  }
  put(root, CODEX_RULES, 'network_rule(host = "example.com", decision = "allow")\n\nprefix_rule(\n  pattern = ["rm"], # (\n  decision = "prompt",\n)\n');
  assert.doesNotMatch(errors(), /asdd\.rules に rm(?!\w)/);
  put(root, CODEX_RULES, 'prefix_rule(pattern = ["git", "push"], justification = "was decision = \'prompt\'", decision = "allow")\n');
  assert.match(check(root).notices.join('\n'), /git push/);
  put(root, CODEX_RULES, 'prefix_rule(pattern = ["rm"], # decision = "prompt"\n  decision = "allow")\n');
  assert.match(check(root).notices.join('\n'), /（rm）/);
  put(root, CODEX_RULES, 'prefix_rule(pattern = ["rm"])\nother_rule(decision = "prompt")\n');
  assert.match(check(root).notices.join('\n'), /（rm）/);
});
test('a Codex rules file with other statements is left alone and handed to the user, however often apply runs', t => {
  const root = temporary(t), own = 'REASON = "ask first"\nprefix_rule(pattern = ["zz"], decision = "prompt", justification = REASON)\n';
  put(root, CODEX_RULES, own);
  for (let run = 0; run < 2; run += 1) {
    const result = apply(root, config(['codex']));
    assert.equal(get(root, CODEX_RULES), own);
    const proposal = result.permissions.proposals.find(({ file }) => file === CODEX_RULES);
    assert.ok(proposal.missing.includes('rm')); assert.match(proposal.example, /prefix_rule\(/);
  }
  assert.match(check(root).errors.join('\n'), /asdd\.rules に [^]*別の \.rules へ移して/);
  // 案内どおりに移すと、足した規則が数えられ、2 回目は何も変わらない。
  put(root, '.codex/rules/own.rules', own); fs.rmSync(path.join(root, CODEX_RULES));
  apply(root, config(['codex']));
  const added = get(root, CODEX_RULES);
  assert.deepEqual(check(root).errors.filter(error => /asdd\.rules/.test(error)), []);
  apply(root, config(['codex']));
  assert.equal(get(root, CODEX_RULES), added);
});
test('check reports missing permissions and full-permission defaults together with the fix', t => {
  const root = temporary(t);
  apply(root, config());
  fs.rmSync(path.join(root, CLAUDE_SETTINGS)); fs.rmSync(path.join(root, '.codex'), { recursive: true });
  const missing = check(root);
  assert.equal(missing.initialized, false);
  for (const target of [/permissions\.deny に Read\(\.env\)/, /permissions\.ask に Bash\(rm \*\)/, /\.codex\/config\.toml/, /\.codex\/rules\/asdd\.rules/]) {
    assert.ok(missing.errors.some(error => target.test(error) && /直し方/.test(error)), String(target));
  }
  apply(root, config());
  assert.deepEqual(check(root).errors, []);
  put(root, '.claude/settings.local.json', '{"permissions":{"defaultMode":"bypassPermissions"}}');
  put(root, CODEX_CONFIG, `sandbox_mode = "danger-full-access"\n${get(root, CODEX_CONFIG).replace('"on-request"', '"never"')}`);
  const dangerous = check(root).errors;
  assert.equal(dangerous.length, 2, dangerous.join('\n'));
  assert.match(dangerous[0], /全権限のモードが既定: \.claude\/settings\.local\.json.*直し方/);
  assert.match(dangerous[1], /全権限のモードが既定: \.codex\/config\.toml.*danger-full-access.*never.*直し方/);
  const cli = spawnSync(process.execPath, [CLI, '--root', root, '--check'], { encoding: 'utf8' });
  assert.equal(cli.status, 1);
  assert.match(cli.stdout, /bypassPermissions/);
});
test('the preview shows every permission rule before anything is written', t => {
  const root = temporary(t), input = path.join(temporary(t), 'confirmed.json');
  fs.writeFileSync(input, JSON.stringify(config()));
  const cli = spawnSync(process.execPath, [CLI, '--root', root, '--config', input], { encoding: 'utf8' });
  assert.equal(cli.status, 0, cli.stderr);
  const change = JSON.parse(cli.stdout).changes.find(item => item.file === CLAUDE_SETTINGS);
  assert.deepEqual(change.added, [...CLAUDE_DENY, ...CLAUDE_ASK]);
  assert.deepEqual(fs.readdirSync(root), []);
  // 既存の設定に書かれた値は、プレビューに出さない。
  put(root, CLAUDE_SETTINGS, '{"env":{"TOKEN":"existing-value"}}');
  const update = spawnSync(process.execPath, [CLI, '--root', root, '--config', input], { encoding: 'utf8' });
  assert.equal(update.status, 0, update.stderr);
  assert.match(update.stdout, /Read\(\.env\)/); assert.doesNotMatch(update.stdout, /existing-value/);
});
