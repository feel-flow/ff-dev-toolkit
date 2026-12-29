// エージェントの権限の初期設定。生成文書（generate.mjs の render）とは別に扱う。
// あちらはハッシュで手編集を検出して止めるが、権限の設定は利用者が日常的に書き足すファイルなので、
// 既存の行を消さず、並べ替えず、足りない項目だけを足す。機械で安全に足せない形は提案に留める。
import fs from 'node:fs';
import { projectPath } from './config.mjs';

export const CLAUDE_SETTINGS = '.claude/settings.json';
const CLAUDE_LOCAL_SETTINGS = '.claude/settings.local.json';
export const CODEX_CONFIG = '.codex/config.toml';
const CODEX_RULES_DIR = '.codex/rules';
export const CODEX_RULES = `${CODEX_RULES_DIR}/asdd.rules`;
const CODEX_PROFILE = 'asdd';

// `.env.example` は読ませたいので `.env.*` にしない（Claude Code の deny には例外を書けない）。
const ENV_FILES = ['.env', '.env.local', '.env.*.local', '.env.development', '.env.staging', '.env.production', '.envrc'];
const CREDENTIAL_DIRS = ['~/.ssh', '~/.aws', '~/.azure', '~/.kube', '~/.config/gcloud', '~/AppData/Roaming/gcloud'];
// Codex には渡さない: Windows の Codex は、拒否するパスが無いと同名の空フォルダを作る。
// ファイルであるべき ~/.npmrc などがフォルダになると、npm や git が壊れる。
const CREDENTIAL_FILES = ['~/.netrc', '~/.npmrc', '~/.pypirc', '~/.git-credentials', '~/.docker/config.json', '~/.config/gh/hosts.yml'];

// 人の承認を求める操作。語の並びはコマンドの先頭から一致する。両ホストの設定をこの表から作る。
const APPROVAL_COMMANDS = {
  '削除': ['rm', 'rmdir', 'unlink', 'shred', 'git clean', 'git reset --hard', 'git branch -D'],
  '外部への送信': ['git push', 'curl', 'wget', 'scp', 'sftp', 'rsync', 'ssh', 'gh api', 'gh gist', 'gh issue create', 'gh issue comment',
    'gh pr create', 'gh pr merge', 'gh pr comment', 'gh release', 'gh repo', 'gh secret', 'gh workflow run',
    'npm publish', 'pnpm publish', 'yarn publish', 'docker push', 'twine upload'],
  'デプロイ・課金': ['vercel', 'netlify', 'firebase', 'wrangler', 'supabase', 'fly', 'flyctl', 'heroku', 'railway', 'gcloud', 'aws', 'az',
    'kubectl', 'helm', 'terraform', 'pulumi', 'stripe', 'npx vercel', 'npx netlify', 'npx firebase', 'npx wrangler', 'npx supabase',
    'npm run deploy', 'pnpm deploy', 'pnpm run deploy', 'yarn deploy'],
};
// Claude Code は別名を正式名へ直して照合するが、Codex は書かれたとおりに照合する。
const POWERSHELL_COMMANDS = { 'Remove-Item': ['ri', 'del', 'erase', 'rd'], 'Invoke-WebRequest': ['iwr'], 'Invoke-RestMethod': ['irm'] };
const commands = Object.values(APPROVAL_COMMANDS).flat();
// 末尾の ` *` が引数なしにも一致するのは、それが唯一のワイルドカードのときだけなので、2 つ書く。
const elsewhere = commands.filter(command => command.startsWith('git ')).map(command => command.replace('git ', 'git -C * ')).flatMap(command => [command, `${command} *`]);

export const CLAUDE_DENY = [
  ...ENV_FILES.map(file => `Read(${file})`),
  ...CREDENTIAL_DIRS.map(directory => `Read(${directory}/**)`),
  ...CREDENTIAL_FILES.map(file => `Read(${file})`),
];
export const CLAUDE_ASK = [
  ...commands.map(command => `Bash(${command} *)`), ...elsewhere.map(command => `Bash(${command})`), 'Bash(find * -delete*)', 'Bash(sudo *)',
  ...[...commands, ...Object.keys(POWERSHELL_COMMANDS)].map(command => `PowerShell(${command} *)`), ...elsewhere.map(command => `PowerShell(${command})`),
];
const CODEX_COMMANDS = [...commands, 'sudo', ...Object.entries(POWERSHELL_COMMANDS).flatMap(([name, aliases]) => [name, ...aliases])];

// ask / prompt は allow に勝つので、足すと利用者の許可が効かなくなる。足さなかったことと、その結果を伝える。
const KEPT = '利用者が allow にした操作（一部だけの許可を含む）は、その許可が効かなくなるため、承認の対象に足していません。許可した範囲の外も、全権限や自動のモードでは承認なしに進みます。承認を求めるなら、allow を消して再実行してください';
// 広い allow（`git *` など）は、その操作まで許した決定とは限らない。承認を足し、効き方が変わることを伝える。
const NARROWED = '既存の allow は残しますが、次の操作は承認を求める側が優先され、今後は確認が入ります。確認なしで進めるなら、その操作そのものを allow に書いて再実行してください';
const REAPPLY = '直し方: 合意した設定で asdd-init を再実行して反映する（既存の設定は残り、足りない分だけが足される）';
const read = (root, file) => fs.existsSync(projectPath(root, file)) ? fs.readFileSync(projectPath(root, file), 'utf8') : null;
const list = values => values.length > 6 ? `${values.slice(0, 6).join(', ')} ほか ${values.length - 6} 件` : values.join(', ');

function parseClaude(text, file) {
  let value;
  try { value = JSON.parse(text.replace(/^\uFEFF/, '')); } catch { throw new Error(`${file} を JSON として読めません。直してから再実行してください（上書きはしません）`); }
  const object = candidate => candidate && typeof candidate === 'object' && !Array.isArray(candidate);
  if (!object(value) || (value.permissions !== undefined && !object(value.permissions))) throw new Error(`${file} の permissions がオブジェクトではありません。直してから再実行してください（上書きはしません）`);
  for (const key of ['allow', 'ask', 'deny']) {
    const rules = value.permissions?.[key];
    if (rules !== undefined && (!Array.isArray(rules) || rules.some(rule => typeof rule !== 'string'))) throw new Error(`${file} の permissions.${key} が文字列の配列ではありません。直してから再実行してください（上書きはしません）`);
  }
  return value;
}
// `Bash(x:*)` と `Bash(x *)` は同じ意味。
const normalize = rule => rule.replace(/:\*\)$/, ' *)');
// ask は allow に勝つ。利用者が同じ操作（またはその一部）を allow に書いていれば、その決定を上書きしない。
function allowedByUser(rule, allow) {
  const stem = rule.replace(/ \*\)$/, '');
  return allow.some(candidate => candidate === rule || candidate === `${stem})` || (rule.endsWith(' *)') && candidate.startsWith(`${stem} `)));
}
function inspectClaude(root) {
  const text = read(root, CLAUDE_SETTINGS);
  const value = text === null ? {} : parseClaude(text, CLAUDE_SETTINGS);
  const rules = key => (value.permissions?.[key] ?? []).map(normalize);
  const [allow, ask, deny] = ['allow', 'ask', 'deny'].map(rules);
  const missing = { deny: [], ask: [] }, kept = [];
  for (const rule of CLAUDE_DENY) if (!deny.includes(rule) && !ask.includes(rule)) (allowedByUser(rule, allow) ? kept : missing.deny).push(rule);
  for (const rule of CLAUDE_ASK) if (!deny.includes(rule) && !ask.includes(rule)) (allowedByUser(rule, allow) ? kept : missing.ask).push(rule);
  return { text, value, missing, kept };
}
// 足す ask のうち、既存の allow（個人の設定を含む）が許していたもの。
function narrowedClaude(root, { value, missing }) {
  if (!missing.ask.length) return [];
  const local = read(root, CLAUDE_LOCAL_SETTINGS);
  const personal = local === null ? [] : (parseClaude(local, CLAUDE_LOCAL_SETTINGS).permissions?.allow ?? []).map(normalize);
  const broad = [...(value.permissions?.allow ?? []).map(normalize), ...personal]
    .map(rule => /^\w+$/.test(rule) ? `${rule}(` : rule.endsWith('*)') && rule.slice(0, -2)).filter(Boolean);
  return missing.ask.filter(rule => broad.some(prefix => rule.startsWith(prefix)) || allowedByUser(rule, personal));
}
function mergeClaude({ text, value, missing }) {
  const permissions = { ...value.permissions };
  for (const key of ['deny', 'ask']) if (missing[key].length) permissions[key] = [...(permissions[key] ?? []), ...missing[key]];
  const indent = text?.match(/^([ \t]+)"/m)?.[1] ?? '  ';
  const merged = `${JSON.stringify({ ...value, permissions }, null, indent)}\n`;
  return text?.includes('\r\n') ? merged.replaceAll('\n', '\r\n') : merged;
}

const codexConfig = () => `# エージェントの権限の初期設定。このフォルダを Codex で信頼（trust）すると有効になる。
# sandbox_mode を書くか --sandbox を付けて起動すると、下の読み取り拒否は効かない。
approval_policy = "on-request"
approvals_reviewer = "user"
default_permissions = "${CODEX_PROFILE}"

[permissions.${CODEX_PROFILE}]
description = "主な認証情報を読ませず、作業フォルダの中だけを書き込み可にする"
extends = ":workspace"

[permissions.${CODEX_PROFILE}.filesystem]
# glob_scan_max_depth は書かない。書くと、その深さより下にある .env が読めてしまう。
# 拒否していない認証情報: ${CREDENTIAL_FILES.join('、')}
# Windows の Codex は、拒否するファイルが無いと同名の空フォルダを作り、npm や git を壊す。
# この設定を Windows で使う人がいなければ、同じ書き方で足す。
${CREDENTIAL_DIRS.map(directory => `"${directory}" = "deny"`).join('\n')}

[permissions.${CODEX_PROFILE}.filesystem.":workspace_roots"]
${ENV_FILES.map(file => `"**/${file}" = "deny"`).join('\n')}
`;
// `key = value` と `[table]` だけを読む。読めない書き方は「確認できない」= 不足として報告し、書き換えない。
// 文字列の中やコメントを設定と取り違えないよう、先に字句として読み、文字列は番号へ置き換え、コメントは消す。
// 複数行の文字列は、閉じる 3 つの直前に引用符を 2 つまで含められる。
const TOML_TOKEN = /"""(?:\\[\s\S]|[^\\])*?"{3,5}|'''[\s\S]*?'{3,5}|"(?:\\.|[^"\\\n])*"|'[^'\n]*'|#[^\n]*/g;
const TOML_KEY = String.raw`(?:"\d+"|[\w-]+)(?:\s*\.\s*(?:"\d+"|[\w-]+))*`;
const TOML_LINE = new RegExp(String.raw`^(?:\[\s*(${TOML_KEY})\s*\]|\[\[\s*(${TOML_KEY})\s*\]\]|(${TOML_KEY})\s*=\s*(.+))$`);
const unquote = token => token.replace(/^("""|'''|["'])([\s\S]*)\1$/, '$2');
// 表は経路の配列で区別する。"." でつなぐと、`[""]` が最上位に、`["a.b"]` が `[a.b]` に化ける。`[__proto__]` は
// 全オブジェクトの既定値を書き換え、子プロセスの環境変数（BASH_ENV）にまで渡る。
const tableKey = (...segments) => JSON.stringify(segments);
function scanToml(text) {
  const tables = { [tableKey()]: {} }, unreadable = [], strings = [];
  const source = text.replace(TOML_TOKEN, token => token.startsWith('#') ? '' : `"${strings.push(token) - 1}"`);
  const string = part => strings[part.match(/^"(\d+)"$/)?.[1]];
  const names = keys => keys.split('.').map(part => {
    const token = string(part.trim());
    if (token?.startsWith('"') && token.includes('\\')) unreadable.push(`${token} の書き直し（エスケープを使ったキーは、何の設定か確かめられない）`);
    return token === undefined ? part.trim() : unquote(token);
  });
  let table = [], line = '';
  for (const raw of source.split(/\r?\n/)) {
    line = `${line} ${raw}`.trim();
    // 複数行にまたがる配列は、括弧が閉じるまで 1 行として読む。
    if (!line || line.replace(/[^[{]/g, '').length > line.replace(/[^\]}]/g, '').length) continue;
    const [matched, header, entries, key, value] = line.match(TOML_LINE) ?? [];
    if (!matched) unreadable.push('読み取れない行の書き直し（何の設定か確かめられない）');
    else if (header) table = names(header);
    else if (entries) {
      table = ['[[]]', ...names(entries)];
      if (table[1] === 'permissions') unreadable.push('[[permissions]] の書き直し（権限の表として読まれない）');
    }
    else {
      const path = names(key), name = path.pop(), token = string(value);
      (tables[tableKey(...table, ...path)] ??= {})[name] = token === undefined ? value : unquote(token);
    }
    line = '';
  }
  if (line) unreadable.push('閉じていない括弧の書き直し（何の設定か確かめられない）');
  return { tables, unreadable };
}
function inspectCodexConfig(root) {
  const text = read(root, CODEX_CONFIG);
  if (text === null) return { exists: false, missing: [CODEX_CONFIG], dangerous: [] };
  const { tables, unreadable } = scanToml(text), top = tables[tableKey()], dangerous = [];
  const missing = [...new Set(unreadable)];
  if (top.sandbox_mode === 'danger-full-access') dangerous.push('sandbox_mode = "danger-full-access"');
  else if (top.sandbox_mode !== undefined) missing.push(`sandbox_mode の削除（"${top.sandbox_mode}" があると読み取り拒否が効かない）`);
  if (top.approval_policy === 'never') dangerous.push('approval_policy = "never"');
  else if (top.approval_policy !== 'on-request') missing.push('approval_policy = "on-request"');
  if (top.approvals_reviewer !== 'user') missing.push('approvals_reviewer = "user"');
  const profile = top.default_permissions;
  if (profile === ':danger-full-access') dangerous.push('default_permissions = ":danger-full-access"');
  // 英数字の名前だけを受け付ける。エスケープや改行を含む値は、Codex が読む名前と食い違いうる。
  else if (!/^[\w-]+$/.test(profile ?? '')) missing.push('default_permissions（認証情報の読み取りを拒否する profile）');
  else {
    const home = tables[tableKey('permissions', profile, 'filesystem')] ?? {}, workspace = tables[tableKey('permissions', profile, 'filesystem', ':workspace_roots')] ?? {};
    if (home.glob_scan_max_depth !== undefined) missing.push('glob_scan_max_depth の削除（その深さより下の .env が読める）');
    for (const directory of CREDENTIAL_DIRS) if (home[directory] !== 'deny') missing.push(`"${directory}" = "deny"`);
    for (const file of ENV_FILES) if (workspace[`**/${file}`] !== 'deny') missing.push(`"**/${file}" = "deny"`);
  }
  return { exists: true, missing, dangerous };
}
// prefix_rule の pattern を語の並びへ展開する。要素は文字列か、文字列の配列（どれか 1 つ）。
// 読めない書き方の規則は数えない（足りないものとして prompt を足す。厳しい側が勝つので安全側に倒れる）。
// 文字列は先に番号へ置き換え、コメントは消す。説明文やコメントの中の規則を、本物と取り違えないため。
const RULE_TOKEN = /("""|''')(?:\\[\s\S]|[^\\])*?\1|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#[^\n]*/g;
// 規則のファイルはプログラムなので、条件・代入・関数の中の prefix_rule は、書いてあっても働くとは限らない。
// 文字列とコメントを除いた全体が、次の呼び出しだけでできているときに限り、承認の設定として数える。
const PLAIN_RULES = /^(?:\s*(?:prefix_rule|network_rule|host_executable)[ \t]*\([^()\\:]*\)[ \t\r]*(?:\n|$))*\s*$/;
function readRules(text) {
  const strings = [];
  const source = text.replace(RULE_TOKEN, token => token.startsWith('#') ? '' : `"${strings.push(unquote(token)) - 1}"`);
  const plain = PLAIN_RULES.test(source);
  const rules = source.split(/^prefix_rule\s*\(/m).slice(1).flatMap(rest => {
    const block = rest.split(')')[0];
    const pattern = block.match(/\bpattern\s*=\s*(\[(?:[^[\]]|\[[^[\]]*\])*\])\s*(?:,|$)/)?.[1];
    let elements;
    try { elements = JSON.parse(pattern.replace(/,\s*\]/g, ']')).map(element => [element].flat().map(index => strings[index])); } catch { return []; }
    const value = block.match(/\bdecision\s*=\s*([^,]*)/)?.[1].trim();
    const decision = value === undefined ? 'allow' : strings[value.match(/^"(\d+)"$/)?.[1]];
    if (!(plain ? ['allow', 'prompt', 'forbidden'] : ['allow']).includes(decision)) return [];
    return elements.reduce((prefixes, element) => prefixes.flatMap(prefix => element.map(word => [...prefix, word])), [[]])
      .map(words => ({ prefix: words.join(' '), decision }));
  });
  return { plain, rules };
}
function inspectCodexRules(root) {
  const directory = projectPath(root, CODEX_RULES_DIR);
  const files = fs.existsSync(directory) ? fs.readdirSync(directory).filter(name => name.endsWith('.rules')).sort() : [];
  const rules = files.flatMap(name => readRules(read(root, `${CODEX_RULES_DIR}/${name}`)).rules);
  const missing = [], kept = [], narrowed = [];
  for (const command of CODEX_COMMANDS) {
    const covering = rules.filter(({ prefix }) => command === prefix || command.startsWith(`${prefix} `));
    if (covering.some(({ decision }) => decision !== 'allow')) continue;
    // prompt は allow に勝つ。同じ操作かその一部を利用者が allow にしていれば、その決定を上書きしない。
    const allowed = rules.some(({ prefix, decision }) => decision === 'allow' && (prefix === command || prefix.startsWith(`${command} `)));
    (allowed ? kept : missing).push(command);
    if (!allowed && covering.length) narrowed.push(command);
  }
  // 規則のほかの文があるファイルへ足しても数えられず、再設定のたびに同じ規則が増える。足さずに人へ渡す。
  const text = read(root, CODEX_RULES);
  return { text, manual: text !== null && !readRules(text).plain, missing, kept, narrowed };
}
function codexRules(missing) {
  // 1 語のコマンドはまとめ、2 語以上は最後の語だけが違うものをまとめる。
  const groups = new Map();
  for (const command of missing) {
    const words = command.split(' '), last = words.pop(), head = words.join(' ');
    groups.set(head, [...(groups.get(head) ?? []), last]);
  }
  return [...groups].map(([head, words]) => {
    const pattern = [...(head ? head.split(' ') : []), words.length === 1 ? words[0] : words];
    const example = [head, words[0]].filter(Boolean).join(' ');
    return `prefix_rule(\n    pattern = ${JSON.stringify(pattern)},\n    decision = "prompt",\n    justification = "削除・外部への送信・デプロイ・課金は人の承認が必要",\n    match = [${JSON.stringify(example)}],\n)\n`;
  }).join('\n');
}
const RULES_HEADER = '# 人の承認を求める操作。承認なしで進めてよいと決めた操作は、一覧から外して\n# decision = "allow" の prefix_rule へ移す（外しただけだと、次の再設定で戻る）。\n\n';

export function planPermissions(root, config) {
  const changes = [], conflicts = [], proposals = [], notices = [];
  if (config.tools.includes('claude')) {
    try {
      const state = inspectClaude(root), added = [...state.missing.deny, ...state.missing.ask], narrowed = narrowedClaude(root, state);
      if (added.length) changes.push({ file: CLAUDE_SETTINGS, action: state.text === null ? 'create' : 'update', content: mergeClaude(state), added });
      if (state.kept.length) notices.push(`${CLAUDE_SETTINGS}: ${KEPT}（${list(state.kept)}）`);
      if (narrowed.length) notices.push(`${CLAUDE_SETTINGS}: ${NARROWED}（${list(narrowed)}）`);
    } catch (error) { conflicts.push(error.message); }
  }
  if (config.tools.includes('codex')) {
    const state = inspectCodexConfig(root);
    if (!state.exists) changes.push({ file: CODEX_CONFIG, action: 'create', content: codexConfig(), added: ['approval_policy', 'approvals_reviewer', 'default_permissions'] });
    else if (state.missing.length || state.dangerous.length) proposals.push({ file: CODEX_CONFIG, missing: [...state.dangerous, ...state.missing], example: codexConfig() });
    const rules = inspectCodexRules(root);
    if (rules.missing.length && rules.manual) proposals.push({ file: CODEX_RULES, missing: rules.missing, example: `${RULES_HEADER}${codexRules(rules.missing)}` });
    else if (rules.missing.length) changes.push({ file: CODEX_RULES, action: rules.text === null ? 'create' : 'update', content: `${rules.text === null ? RULES_HEADER : `${rules.text.trimEnd()}\n\n`}${codexRules(rules.missing)}`, added: rules.missing });
    if (rules.kept.length) notices.push(`${CODEX_RULES_DIR}: ${KEPT}（${list(rules.kept)}）`);
    if (rules.narrowed.length) notices.push(`${CODEX_RULES_DIR}: ${NARROWED}（${list(rules.narrowed)}）`);
  }
  return { changes, conflicts, proposals, notices };
}
export function checkPermissions(root, config) {
  const errors = [], notices = [];
  if (config.tools.includes('claude')) {
    try {
      const { missing, kept } = inspectClaude(root);
      if (missing.deny.length) errors.push(`権限の設定が不足: ${CLAUDE_SETTINGS} の permissions.deny に ${list(missing.deny)} がありません。${REAPPLY}`);
      if (missing.ask.length) errors.push(`権限の設定が不足: ${CLAUDE_SETTINGS} の permissions.ask に ${list(missing.ask)} がありません。${REAPPLY}`);
      if (kept.length) notices.push(`${CLAUDE_SETTINGS}: ${KEPT}（${list(kept)}）`);
    } catch (error) { errors.push(error.message); }
    for (const file of [CLAUDE_SETTINGS, CLAUDE_LOCAL_SETTINGS]) {
      const text = read(root, file);
      let mode;
      try { mode = text === null ? undefined : parseClaude(text, file).permissions?.defaultMode; } catch (error) { if (file !== CLAUDE_SETTINGS) errors.push(error.message); continue; }
      if (mode === 'bypassPermissions') errors.push(`全権限のモードが既定: ${file} の permissions.defaultMode が "bypassPermissions" です。直し方: この行を消すか "default" にする（全権限は、認証情報の無い隔離した環境だけで、その起動に限って指定する）`);
    }
  }
  if (config.tools.includes('codex')) {
    const state = inspectCodexConfig(root);
    if (state.dangerous.length) errors.push(`全権限のモードが既定: ${CODEX_CONFIG} の ${state.dangerous.join(', ')}。直し方: この行を消し、共通設定契約の「権限の初期設定」にある Codex CLI の例に合わせる`);
    if (state.missing.length) errors.push(`権限の設定が不足: ${CODEX_CONFIG} の ${list(state.missing)}。${state.exists ? '直し方: このファイルは自動で書き換えないので、asdd-init の差分表示が出す例（proposals）を見て足す' : REAPPLY}`);
    const rules = inspectCodexRules(root);
    if (rules.missing.length) errors.push(`権限の設定が不足: ${CODEX_RULES} に ${list(rules.missing)} の承認がありません。${rules.manual ? '直し方: このファイルには規則のほかの文（変数・条件など）があり、自動では足さない。その文を同じフォルダの別の .rules へ移してから、asdd-init で再設定する' : REAPPLY}`);
    if (rules.kept.length) notices.push(`${CODEX_RULES_DIR}: ${KEPT}（${list(rules.kept)}）`);
  }
  return { errors, notices };
}
