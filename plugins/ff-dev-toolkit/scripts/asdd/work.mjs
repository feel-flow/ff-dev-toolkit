#!/usr/bin/env node
// ff-dev-toolkit-node-root-guard:start
// plugin root 固定ガード（node entry 側）。判定も案内文言も shell 側ガードと同じで、
// **文言の正本は shell ガード block ただ 1 つ**である。ここは写しで、tests/plugin-root-contract
// が同じ fixture で shell 側と node 側を実走し、案内の本文が 1 行も違わないことを照合する
// （ソース文字列の比較にすると `${var:-既定}` のような言語ごとの綴りを吸収する正規化規則が
// 第 3 の正本になるので、consumer が実際に読む出力の側で縛る）。案内文言を別ファイルへ
// 切り出して読み込む形は採らない — このガードが動くのは plugin root が壊れているときで、
// ちょうどそのとき読めない可能性のある file へ案内文言を預けることになる（shell 側が
// 「実行部と同じファイルへ置く」を選んだのと同じ理由）。
//
// **候補は探しに行かない** — cache / marketplace / 旧インストール領域の走査も version 名の
// 並べ替えによる選び直しもしない。それが本ガードの防ごうとしている失敗そのもので、探索を
// 足すと防御が防御対象を踏む。渡された handoff を canonical 化して自分の実体位置と比べるだけ
// にする。handoff が 1 つも無い直接起動（端末・テスト・CI の pin 実行）は止めない — 比較対象が
// 無い状態を不一致とみなすと、正規の直接起動が全部止まる。
//
// 判定不能は素通しではなく停止に倒す（fail-closed）。更新中の部分的な消失では、判定材料
// （別 plugin かどうかを言う manifest）そのものが壊れた領域の内側にある。
//
// entry として起動されたときだけ走らせる。この file は library としても import される
// （`work.mjs` の `recordWork` / `workStatus` は tests から直接 import される）ので、import 経路で
// 止めると shell 側の「bash で起動したときだけ効く」より広い範囲を殺す。判定は `process.argv[1]` と
// `import.meta.url` の**両方**を canonical 化して比べる（`ffGuardIsEntry`）。素の文字列比較にしない
// のは `mktemp -d` のように symlink を含む path で起動されると成立しないためで、片側だけを canonical
// 化しないのは `--preserve-symlinks-main` 下で `import.meta.url` が起動した綴りのまま残り、
// 「不一致 = import」と誤認してガードを丸ごと迂回できるためである。
//
// file 末尾の `main()` 起動も同じ `ffGuardIsEntry` を使う。判定の基準が割れると、symlink 成分を
// 含む絶対 path からの起動で「ガードは通るのに `main()` が一度も呼ばれない」= 出力なし・exit 0 の
// 黙った失敗になる。
//
// ESM の static import は巻き上げられるため、この block より下に書いた sibling module
// （`config.mjs` / `generate.mjs`）の評価はガードより先に起きる。これらの top-level は関数と
// 定数の定義だけで、project にも filesystem にも触れない。ガードが先に走ることを要求している
// のは entry 自身の文と `main()` の呼び出しで、そこは block の配置検査が固定する。
import { lstatSync as ffGuardLstat, readFileSync as ffGuardRead, realpathSync as ffGuardRealpath } from 'node:fs';
import { dirname as ffGuardDirname } from 'node:path';
import { fileURLToPath as ffGuardFromUrl } from 'node:url';
function ffGuardManifestField(file, key) {
  // symlink・非通常ファイル・読めないものは「確認できない」に倒す（除外の根拠にしない）。
  // `JSON.parse` が返すのは root object 直下のキーだけなので、`author` のような入れ子 object が
  // top-level の `name` より前にある manifest で `author.name` を掴む fail-open にならない。
  try {
    if (!ffGuardLstat(file).isFile()) return '';
    const value = JSON.parse(ffGuardRead(file, 'utf8'))[key];
    return typeof value === 'string' ? value : '';
  } catch { return ''; }
}
function ffGuardSelfPath(selfUrl) {
  // 自分の実体位置。`import.meta.url` は既定では realpath 済みだが、`--preserve-symlinks-main`
  // 下では起動した綴り（symlink）のまま渡ってくるので、ここで canonical 化する。
  try { return ffGuardRealpath(ffGuardFromUrl(selfUrl)); } catch { return ''; }
}
function ffGuardIsEntry(selfUrl) {
  // entry として起動されたか。両側を canonical 化して比べる。片側だけ canonical だと、
  // symlink のまま残った `import.meta.url` との不一致を import と誤認してガードを素通りする。
  const self = ffGuardSelfPath(selfUrl);
  let launched = '';
  try { launched = process.argv[1] ? ffGuardRealpath(process.argv[1]) : ''; } catch { launched = ''; }
  return self !== '' && launched === self;
}
function ffGuardAssertPluginRoot(selfUrl) {
  const emit = line => process.stderr.write(`${line}\n`);
  const self = ffGuardSelfPath(selfUrl);
  if (!self) { emit('❌ 起動したスクリプトの実体位置を取得できません'); return false; }
  if (!ffGuardIsEntry(selfUrl)) return true;
  let dir = '';
  try { dir = ffGuardRealpath(ffGuardDirname(self)); } catch { dir = ''; }
  if (!dir) { emit(`❌ 起動したスクリプトのdirectoryを解決できません: ${self}`); return false; }
  let scripts = '', root = '';
  try { scripts = ffGuardRealpath(ffGuardDirname(dir)); root = ffGuardRealpath(ffGuardDirname(scripts)); } catch { root = ''; }
  if (!root) { emit(`❌ 自分のplugin rootを解決できません: ${dir}`); return false; }
  // 起動した綴りがsymlinkなら止める。ESM loaderは実体まで解決してから読むので、期待root内の
  // symlinkから別checkoutの実体を実行でき、「実体位置とhandoffの照合」の前提が崩れる。
  let launchedIsLink = false;
  try { launchedIsLink = ffGuardLstat(process.argv[1]).isSymbolicLink(); } catch { launchedIsLink = false; }
  if (launchedIsLink) {
    emit('❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（起動したスクリプトがsymlinkです）');
    emit(`   起動したスクリプト: ${self}`);
    emit('   symlinkは期待rootの内側から別領域の実体を指せるため、実体位置の照合が成立しません。');
    emit('   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。');
    emit('   cacheや別checkoutを探さず、実体のパスで起動してください。');
    return false;
  }
  let used = '';
  const skipped = [];
  for (const name of ['FF_DEV_TOOLKIT_ROOT', 'CLAUDE_PLUGIN_ROOT', 'GROK_PLUGIN_ROOT']) {
    const value = process.env[name];
    if (!value) continue;
    let canonical = '';
    try { canonical = ffGuardRealpath(value); } catch { canonical = ''; }
    // 正規形は plugin root だが、scripts/ を直接指す綴りも正規に受理されている
    // （templates/codex-review.sh の canonical_toolkit_root が両方を受ける）。同じ実体を
    // 指している限り一致として扱う。
    if (canonical && (canonical === root || canonical === scripts)) { used ||= name; continue; }
    // 実在する別 plugin の root は我々への handoff ではない（別 plugin 経由の正規呼び出しまで
    // 殺さない）。ただし除外できるのは「manifestが通常ファイルとして読めて、名前が別だと確認
    // できた」ときだけにする。消えているroot も、読めないmanifest も、誰のものか判定できない
    // 点は同じ。
    const other = canonical ? ffGuardManifestField(`${canonical}/.claude-plugin/plugin.json`, 'name') : '';
    if (other && other !== 'ff-dev-toolkit') { skipped.push(`${name}=別plugin(${other})`); continue; }
    emit('❌ ff-dev-toolkit更新後にこのskillを再呼び出してください（plugin rootが固定値と一致しません）');
    emit(`   起動したスクリプト: ${self}`);
    emit(`   このスクリプトのplugin root: ${root}`);
    emit(`   hostが渡したroot（${name}）: ${value}`);
    if (!canonical) emit('   不一致の内容: 指しているdirectoryが実在しません（plugin rootが消えています）');
    else if (!other) emit('   不一致の内容: 指す先のplugin manifestを読めず、誰のrootか判定できません（判定不能は停止に倒します）');
    else emit('   不一致の内容: このスクリプトは別のインストール領域の実体です');
    emit('   別のインストール領域へ切り替えて実行しないこと — version混在と未リリースWIPの実行になります。');
    emit('   cacheや別checkoutを探さず、pluginを再導入してからskillを呼び直してください。');
    return false;
  }
  // provenance（実体 path と version の 1 行）は「想定外の場所から起動された」ことを agent にも
  // ログを読む人にも見せて診断コストを下げる。照合を飛ばした handoff も理由付きで出す — 渡って
  // いた事実を「なし・直接起動」と報告すると、診断価値を損ない事実とも食い違う。node entry の
  // 出力契約は stdout の JSON なので、この情報行は stderr にだけ書く。
  const version = ffGuardManifestField(`${root}/.claude-plugin/plugin.json`, 'version') || 'version不明';
  const handoff = used || 'なし・直接起動';
  emit(`ℹ️  ff-dev-toolkit ${version} — 実行実体: ${self}（handoff: ${handoff}${skipped.length ? ` / 照合対象外: ${skipped.join(' ')}` : ''}）`);
  return true;
}
if (!ffGuardAssertPluginRoot(import.meta.url)) process.exit(2);
// ff-dev-toolkit-node-root-guard:end
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { loadConfig, relativePath, projectPath } from './config.mjs';

const hash = value => crypto.createHash('sha256').update(value).digest('hex');
const stringify = value => `${JSON.stringify(value, null, 2)}\n`;
const COMMAND_TIMEOUT_MS = 60_000;
const SECRET_SCAN = fileURLToPath(new URL('../secret-scan.sh', import.meta.url));
const COMMAND_BUFFER_BYTES = 16 * 1024 * 1024;
const GITHUB_PAGE_SIZE = 100;
const SEARCH_RESULT_LIMIT = 1_000;
function externalKind(error) {
  const diagnostic = String(error.stderr ?? error.message ?? '');
  if (error.code === 'ETIMEDOUT') return 'timeout';
  if (error.code === 'ENOBUFS') return 'output-limit';
  if (/rate limit|abuse detection|HTTP 429/i.test(diagnostic)) return 'rate-limit';
  if (/HTTP 401|Bad credentials|authentication|not logged in/i.test(diagnostic)) return 'authentication';
  if (/Could not resolve|Failed to connect|connection|network|TLS|socket|EOF/i.test(diagnostic)) return 'communication';
  if (error.code === 'ENOENT') return 'unavailable';
  return 'external';
}
function run(root, command, args, input) {
  try {
    return execFileSync(command, args, {
      cwd: root, encoding: 'utf8', input, stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: COMMAND_BUFFER_BYTES,
      timeout: COMMAND_TIMEOUT_MS, env: { ...process.env, GH_PROMPT_DISABLED: '1', GIT_TERMINAL_PROMPT: '0' },
    }).trim();
  } catch (error) {
    const kind = externalKind(error);
    throw Object.assign(new Error(`External operation failed (${kind}; ${command} ${args[0]})`), { external: true, kind });
  }
}
function decodeResponse(raw) {
  try { return JSON.parse(raw); }
  catch { throw new Error('GitHub returned invalid JSON; lookup is unconfirmed'); }
}
const apiJSON = (command, args) => decodeResponse(command('gh', ['api', ...args]));
function* listedEntries(endpoint, command) {
  for (let page = 1; ; page++) {
    const separator = endpoint.includes('?') ? '&' : '?';
    const entries = apiJSON(command, [`${endpoint}${separator}per_page=${GITHUB_PAGE_SIZE}&page=${page}`]);
    if (!Array.isArray(entries) || entries.length > GITHUB_PAGE_SIZE) throw new Error('GitHub page is invalid; lookup is unconfirmed');
    yield* entries;
    if (entries.length < GITHUB_PAGE_SIZE) return;
  }
}
function searchedIssues(repository, taskId, command) {
  const query = `repo:${repository} is:issue in:body "asdd-task:${taskId}"`;
  const items = [], seen = new Set();
  let total;
  for (let page = 1; ; page++) {
    const result = apiJSON(command, ['--method', 'GET', 'search/issues', '-f', `q=${query}`, '-f', `per_page=${GITHUB_PAGE_SIZE}`, '-f', `page=${page}`]);
    if (!Number.isSafeInteger(result?.total_count) || result.total_count < 0 || result.total_count > SEARCH_RESULT_LIMIT
      || result.incomplete_results !== false || !Array.isArray(result.items)
      || (total !== undefined && result.total_count !== total)) throw new Error('GitHub search is incomplete; lookup is unconfirmed');
    total = result.total_count;
    if (result.items.length !== Math.min(GITHUB_PAGE_SIZE, total - items.length)) throw new Error('GitHub search page is missing; lookup is unconfirmed');
    for (const item of result.items) {
      if (!Number.isSafeInteger(item?.number) || item.number <= 0 || seen.has(item.number)) throw new Error('GitHub search item is invalid; lookup is unconfirmed');
      seen.add(item.number); items.push(item);
    }
    if (items.length === total) return items;
  }
}
const marker = task => `<!-- asdd-task:${task} -->`;
const taskMarkers = body => [...String(body ?? '').matchAll(/<!-- asdd-task:([a-zA-Z0-9][a-zA-Z0-9_-]{0,79}) -->/g)].map(match => match[1]);
const eventMarker = event => `<!-- asdd-event:${event} -->`;
const listText = items => items.length ? items.map(item => `- ${item}`).join('\n') : 'なし';
const saveState = (root, state) => {
  const file = projectPath(root, '.asdd/local/work.json');
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const temporary = `${file}.${process.pid}.tmp`;
  fs.writeFileSync(temporary, stringify(state), { flag: 'wx' });
  fs.renameSync(temporary, file);
};
function readState(root) {
  const file = projectPath(root, '.asdd/local/work.json');
  return fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : { schemaVersion: 1, tasks: {} };
}
// The content fields are the record's identity (its event). `issue` and `labels` only steer
// where and how the record is filed, so naming them or not never changes the event: a retry
// that drops them after linking or filing reuses the same comment instead of duplicating it.
const RECORD_FIELDS = ['taskId', 'title', 'summary', 'doneWhen', 'decisions', 'openItems', 'nextSteps', 'files'];
const FILING_FIELDS = ['issue', 'labels'];
const recordContent = record => Object.fromEntries(RECORD_FIELDS.map(field => [field, record[field]]));
// `gh --label` reads its value as CSV, so a comma or double quote would split or rewrite the
// name before it reaches GitHub. Length is not capped here: a name the repository does not
// have is reported as absent by the exact-match check.
function validateLabels(labels) {
  if (!Array.isArray(labels)) throw new Error('labels must be an array of label names');
  const seen = new Set();
  for (const label of labels) {
    if (typeof label !== 'string' || !label.trim() || label !== label.trim()
      || /[,"\x00-\x1f\x7f]/.test(label)) throw new Error('Each label must be a GitHub label name without commas, double quotes or control characters');
    // GitHub treats label names case-insensitively.
    if (seen.has(label.toLowerCase())) throw new Error('Duplicate label');
    seen.add(label.toLowerCase());
  }
}
export function validateRecord(record) {
  if (!record || typeof record !== 'object' || Array.isArray(record)) throw new Error('Record must be an object');
  if (Object.keys(record).some(key => !RECORD_FIELDS.includes(key) && !FILING_FIELDS.includes(key))) throw new Error('Unknown record field');
  if (Object.hasOwn(record, 'issue') && (!Number.isSafeInteger(record.issue) || record.issue <= 0)) throw new Error('issue must be a positive Issue number');
  if (Object.hasOwn(record, 'labels')) validateLabels(record.labels);
  if (!/^[a-zA-Z0-9][a-zA-Z0-9_-]{0,79}$/.test(record.taskId ?? '')) throw new Error('Use a stable taskId (letters, numbers, hyphen, underscore)');
  for (const field of ['title', 'summary']) if (typeof record[field] !== 'string' || !record[field].trim()) throw new Error(`${field} is required`);
  for (const field of ['doneWhen', 'decisions', 'openItems', 'nextSteps', 'files']) {
    if (!Array.isArray(record[field]) || record[field].some(item => typeof item !== 'string' || !item.trim())) throw new Error(`${field} must be an array of strings`);
  }
  if (!record.doneWhen.length) throw new Error('Agreed completion conditions are required');
  if (new Set(record.files).size !== record.files.length) throw new Error('Duplicate artifact path');
  record.files.forEach(relativePath);
  // JSON key order can change when another conversation recreates the same
  // record. Identity follows the field values, not the serializer's ordering.
  return { ...recordContent(record), ...Object.fromEntries(FILING_FIELDS.filter(field => Object.hasOwn(record, field)).map(field => [field, record[field]])) };
}
function settings(root) {
  const config = loadConfig(root);
  if (!config?.github) throw new Error('GitHub recording destination is not configured');
  return config.github;
}
const trustedRecord = (entry, actor) => entry.user?.id === actor.id
  || ['OWNER', 'MEMBER', 'COLLABORATOR'].includes(entry.author_association);
function recordingActor(command) {
  const actor = apiJSON(command, ['user']);
  if (!Number.isSafeInteger(actor?.id) || actor.id <= 0) throw new Error('Cannot verify the GitHub recording account');
  return actor;
}
// Whether a current Issue read is one a trusted account opened in the agreed repository.
// Lookup and linking share this predicate: a link stamps only Issues that lookup will accept
// afterwards, so the next record finds the linked Issue instead of filing a duplicate.
function recordable(repository, issue, actor) {
  if (!Number.isSafeInteger(issue?.number) || issue.number <= 0 || !Object.hasOwn(issue, 'body')
    || (issue.body !== null && typeof issue.body !== 'string')) throw new Error('GitHub Issue is invalid; lookup is unconfirmed');
  if (issue.pull_request) return false;
  if (typeof issue.html_url !== 'string' || issue.html_url.toLowerCase() !== `https://github.com/${repository}/issues/${issue.number}`.toLowerCase()) throw new Error('GitHub Issue destination differs; lookup is unconfirmed');
  return trustedRecord(issue, actor);
}
function issueFor(repository, taskId, command, actor, verifyUnique = false) {
  const matches = [];
  const accepts = issue => recordable(repository, issue, actor) && issue.body?.includes(marker(taskId));
  const add = issue => {
    if (accepts(issue)) matches.push(issue);
    if (matches.length > 1) throw new Error('Duplicate task records: reconcile the existing issues before continuing');
  };
  for (const candidate of searchedIssues(repository, taskId, command)) {
    // 検索は候補選別だけ。古い本文や投稿者で保存先を確定しない。
    const issue = apiJSON(command, [`repos/${repository}/issues/${candidate.number}`]);
    if (issue?.number !== candidate.number) throw new Error('GitHub Issue identity differs; lookup is unconfirmed');
    add(issue);
  }
  if (matches.length && !verifyUnique) return matches[0];
  // 保存前は検索に未反映の重複も調べる。検索0件の不在確認も一覧を完走してから。
  matches.length = 0;
  for (const issue of listedEntries(`repos/${repository}/issues?state=all`, command)) add(issue);
  return matches[0] ?? null;
}
function commentsFor(repository, number, command) {
  return [...listedEntries(`repos/${repository}/issues/${number}/comments`, command)];
}
// Adopt an Issue that was filed before recording (by hand, by create-issue, or before the
// recording settings existed). Every check runs on a fresh read before the only write, which
// appends the task marker and keeps the rest of the body as written.
function linkIssue(repository, taskId, number, command, actor) {
  const read = () => apiJSON(command, [`repos/${repository}/issues/${number}`]);
  const issue = read();
  if (issue?.number !== number) throw new Error('GitHub Issue identity differs; lookup is unconfirmed');
  const trusted = recordable(repository, issue, actor);
  if (issue.pull_request) throw new Error(`Issue ${number} is a pull request; link an Issue instead`);
  if (!trusted) throw new Error(`Issue ${number} was not opened by the recording account or a repository owner, member or collaborator; it cannot be linked`);
  if (taskMarkers(issue.body).some(task => task !== taskId)) throw new Error(`Issue ${number} already records another task; link a different Issue`);
  // A listing that lags behind the fresh read can miss a marker already appended; never append it twice.
  if (issue.body?.includes(marker(taskId))) return issue;
  command('gh', ['issue', 'edit', String(number), '--repo', repository, '--body-file', '-'], issue.body ? `${issue.body}\n\n${marker(taskId)}\n` : `${marker(taskId)}\n`);
  const linked = read();
  if (linked?.number !== number || !recordable(repository, linked, actor) || !linked.body?.includes(marker(taskId))) {
    throw new Error('Issue link was not confirmed; inspect the Issue before retrying');
  }
  return linked;
}
// verify-then-skip: name only labels the repository has, so one missing label cannot fail the
// whole filing. A lookup that fails is "unverified", never "absent" — reporting absence would
// invite recreating labels that already exist.
function existingLabels(repository, requested, command) {
  const names = new Set();
  try {
    for (const entry of listedEntries(`repos/${repository}/labels`, command)) {
      if (typeof entry?.name !== 'string') throw new Error('GitHub label is invalid');
      names.add(entry.name);
    }
  } catch {
    return { applied: [], skipped: requested.map(name => ({ name, reason: 'unverified' })) };
  }
  return { applied: requested.filter(name => names.has(name)),
    skipped: requested.filter(name => !names.has(name)).map(name => ({ name, reason: 'absent' })) };
}
function historyCommit(event, command) {
  const candidates = command('git', ['log', '--no-show-signature', '--format=%H', '--fixed-strings', `--grep=ASDD event ${event}`, 'HEAD']).split('\n').filter(Boolean);
  const matches = candidates.filter(commit => command('git', ['show', '--no-show-signature', '-s', '--format=%B', commit]).split('\n').includes(`ASDD event ${event}`));
  if (matches.length > 1) throw new Error('Multiple commits for this recording event; reconcile history before continuing');
  return matches[0] ?? null;
}
function pendingHistory(record, event, command, defaultBranch) {
  const branch = command('git', ['symbolic-ref', '--short', 'HEAD']);
  const refs = command('git', ['ls-remote', '--heads', 'origin', `refs/heads/${branch}`, `refs/heads/${defaultBranch}`]);
  const remote = new Map(refs.split('\n').filter(Boolean).map(line => {
    const [sha, ref] = line.split(/\s+/); return [ref, sha];
  }));
  const base = remote.get(`refs/heads/${branch}`) ?? remote.get(`refs/heads/${defaultBranch}`);
  let head;
  try { head = command('git', ['rev-parse', '--verify', 'HEAD']); } catch { return; } // New, empty repository.
  if (base) command('git', ['cat-file', '-e', `${base}^{commit}`]); // Do not fetch during preview/check.
  const commits = command('git', ['rev-list', head, ...(base ? ['--not', base] : [])]).split('\n').filter(Boolean);
  // The sole permitted unpublished commit is a retry of this exact event.
  if (commits.length > 1) throw new Error('Unpublished history requires separate review before saving artifacts');
  for (const commit of commits) {
    const message = command('git', ['show', '--no-show-signature', '-s', '--format=%B', commit]);
    const parents = command('git', ['show', '--no-show-signature', '-s', '--format=%P', commit]).split(' ').filter(Boolean);
    const files = command('git', ['diff-tree', '--root', '--no-commit-id', '--name-only', '-r', '-z', commit]).split('\0').filter(Boolean);
    if (!message.split('\n').includes(`ASDD event ${event}`) || parents.length > 1 || files.some(file => !record.files.includes(file))) {
      throw new Error('Unpublished history outside this recording event; review and synchronize it separately');
    }
  }
  return base;
}
// Read an inherited Git boolean environment value with Git's own rules (yes/on/0/empty...).
const gitEnvBool = (command, name) => command('git', ['-c', `ff.asddEnv=${process.env[name] ?? ''}`, 'config', '--type=bool', '--get', 'ff.asddEnv']) === 'true';
// Artifact names are checked as literal paths, but Git reads operands as pathspecs.
// Quote each operand instead of exporting GIT_LITERAL_PATHSPECS, which hooks inherit.
// Under an inherited literal setting the magic prefix itself would be read literally.
function literalPathspec(command) {
  const inherited = gitEnvBool(command, 'GIT_LITERAL_PATHSPECS');
  return file => inherited ? file : `:(literal)${file}`;
}
function literalSelection(files, command) {
  const spec = literalPathspec(command), specs = files.map(spec);
  // GIT_ICASE_PATHSPECS still widens literal operands; refuse before the index changes.
  const listed = command('git', ['ls-files', '-c', '-o', '--exclude-standard', '-z', '--', ...specs]).split('\0').filter(Boolean);
  const extra = listed.filter(file => !files.includes(file)).length;
  if (extra) {
    const hint = gitEnvBool(command, 'GIT_ICASE_PATHSPECS') ? '; unset GIT_ICASE_PATHSPECS and retry' : '';
    throw new Error(`Git pathspec selects ${extra} file(s) outside the artifacts${hint}`);
  }
  return { spec, specs };
}
function preflight(root, record, github, command) {
  if (!github.recordIssues) throw new Error('Issue recording is disabled');
  const fileHashes = {};
  for (const file of record.files) {
    if (!github.allowedPaths.some(allowed => file === allowed || file.startsWith(`${allowed}/`))) throw new Error(`Artifact outside agreed save scope: ${file}`);
    if (file.split('/').some(part => part === '.git' || /^\.env(?:\.|$)/.test(part) || /^(?:id_rsa|id_ed25519)$/.test(part))) throw new Error(`Credential or Git-internal path is not an artifact: ${file}`);
    const target = projectPath(root, file);
    if (!fs.statSync(target).isFile()) throw new Error(`Artifact is not a file: ${file}`);
    fileHashes[file] = hash(fs.readFileSync(target));
  }
  const event = hash(JSON.stringify({ record: recordContent(record), fileHashes, repository: github.repository }));
  if (github.saveHistory && record.files.length) {
    const origin = command('git', ['remote', 'get-url', 'origin']);
    const repository = origin.replace(/^git@github\.com:/, '').replace(/^https:\/\/github\.com\//, '').replace(/\.git$/, '');
    if (repository !== github.repository) throw new Error('Git origin does not match the agreed GitHub repository');
    const repo = decodeResponse(command('gh', ['repo', 'view', github.repository, '--json', 'isPrivate,defaultBranchRef']));
    const branch = command('git', ['symbolic-ref', '--short', 'HEAD']);
    if (github.branchPolicy === 'direct' && !repo.isPrivate) throw new Error('Direct history saving requires the agreed private repository');
    if (github.branchPolicy === 'pull-request' && branch === repo.defaultBranchRef.name) throw new Error('Use a work branch and the existing PR workflow');
    const staged = command('git', ['diff', '--cached', '--name-only', '-z']).split('\0').filter(Boolean);
    if (staged.length) {
      const prior = readState(root).tasks[record.taskId];
      if (prior?.event !== event || !prior.staging || staged.some(file => !record.files.includes(file)
        || command('git', ['rev-parse', `:${file}`]) !== prior.staging[file]
        || command('git', ['hash-object', '--', file]) !== prior.staging[file])) {
        throw new Error('Staged changes already exist; preserve them before recording');
      }
    }
    pendingHistory(record, event, command, repo.defaultBranchRef?.name ?? branch);
    literalSelection(record.files, command); // Read-only: refuse before any Issue write.
  }
  return event;
}
// The staged files are scanned before they become a commit, and the commit itself (message included) before it is
// pushed. The scan prints rule names and locations only, never the matched value, so its message may be shown as is.
// A pass still names what it could not read (Git LFS bodies, encrypted key files) and what was allowed: `notes`.
// Git starts the shell: on Windows a bare `bash` may be WSL's, which cannot read the paths handed to it.
function runSecretScan(root, args) {
  const result = spawnSync('git', ['-c', 'alias.ff-secret-scan=!bash', 'ff-secret-scan', SECRET_SCAN.replaceAll('\\', '/'), ...args],
    { cwd: root, encoding: 'utf8', timeout: COMMAND_TIMEOUT_MS });
  if (result.status === 0) return { notes: result.stdout.split('\n').filter(line => line.startsWith('  ')).join('\n') };
  const lines = (result.stderr ?? '').split('\n');
  const from = lines.findIndex(line => line.startsWith('✗'));
  return { finding: from >= 0 ? lines.slice(from).join('\n').trim()
    : `秘密情報の検査を実行できませんでした（合格ではありません）: ${result.error?.code ?? `exit ${result.status}`}` };
}
export function recordWork(root, record, { apply = false, command = (cmd, args, input) => run(root, cmd, args, input),
  secretScan = runSecretScan } = {}) {
  record = validateRecord(record);
  const github = settings(root);
  const event = preflight(root, record, github, command);
  const body = `${marker(record.taskId)}\n${eventMarker(event)}\n\n## 現在地\n\n${record.summary}\n\n## 完成条件\n\n${listText(record.doneWhen)}\n\n## 決定\n\n${listText(record.decisions)}\n\n## 未決事項\n\n${listText(record.openItems)}\n\n## 成果物\n\n${listText(record.files)}\n\n## 次の作業\n\n${listText(record.nextSteps)}\n`;
  const requested = Object.fromEntries(FILING_FIELDS.filter(field => Object.hasOwn(record, field)).map(field => [field, record[field]]));
  if (!apply) return { repository: github.repository, event, body, files: record.files, saveHistory: github.saveHistory, applied: false,
    ...(Object.keys(requested).length ? { requested } : {}) };
  const lock = projectPath(root, '.asdd/work.lock');
  fs.mkdirSync(path.dirname(lock), { recursive: true });
  const fd = fs.openSync(lock, 'wx');
  let state, progress, phase = 'recording-account', recordedNow = false;
  try {
    state = readState(root);
    const prior = state.tasks[record.taskId];
    progress = { issue: null, commit: null, pushed: false, ...(prior?.event === event ? prior : {}),
      event, status: 'pending', checkedAt: new Date().toISOString() };
    // Labels are not part of the event, so a retry that drops them must not inherit the last report.
    if (!record.labels?.length) delete progress.labels;
    state.tasks[record.taskId] = progress;
    saveState(root, state);
    const actor = recordingActor(command);
    phase = 'issue-lookup';
    let issue = issueFor(github.repository, record.taskId, command, actor, true);
    if (record.issue !== undefined) {
      // A named Issue never leads to filing a new one: it is reused, linked, or refused.
      if (issue && issue.number !== record.issue) throw new Error(`This task is already recorded in Issue ${issue.number}; record there or choose another taskId`);
      if (!issue) {
        phase = 'issue-link';
        issue = linkIssue(github.repository, record.taskId, record.issue, command, actor);
        progress.linked = true;
      }
    }
    // Labels are chosen when filing. An existing Issue keeps the labels people gave it. A retry
    // of this event may keep the report of a filing whose response was lost, but only when the
    // Issue in hand is that filing — its body carries this event, which only the filing writes
    // (linking appends the task marker alone, and other records carry their own event) — and the
    // report covers the names requested now. A filing that truly failed is never reported as
    // labels applied to whichever Issue is used afterwards.
    if (issue && record.labels?.length) {
      const reported = progress.labels;
      const carried = issue.body?.includes(eventMarker(event)) && Array.isArray(reported?.applied) && Array.isArray(reported?.skipped)
        && [...reported.applied, ...reported.skipped.map(entry => entry?.name)].sort().join('\n') === [...record.labels].sort().join('\n');
      if (!carried) progress.labels = { applied: [], skipped: record.labels.map(name => ({ name, reason: 'existing-issue' })) };
    }
    if (!issue) {
      phase = 'issue-create';
      const labels = record.labels?.length ? existingLabels(github.repository, record.labels, command) : null;
      if (labels) { progress.labels = labels; saveState(root, state); }
      // Verified names ride on the create argv itself, so the Issue and its labels appear together.
      const url = command('gh', ['issue', 'create', '--repo', github.repository, '--title', record.title,
        ...(labels?.applied ?? []).flatMap(name => ['--label', name]), '--body-file', '-'], body);
      const match = url.match(new RegExp(`^https://github\\.com/${github.repository.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}/issues/(\\d+)$`, 'i'));
      if (!match) throw new Error('Issue creation result is uncertain; inspect existing records before retry');
      issue = { number: Number(match[1]), html_url: url, body };
    } else {
      phase = 'issue-comment';
      const comments = commentsFor(github.repository, issue.number, command);
      if (!issue.body?.includes(eventMarker(event)) && !comments.some(comment => trustedRecord(comment, actor) && comment.body?.includes(eventMarker(event)))) {
        command('gh', ['issue', 'comment', String(issue.number), '--repo', github.repository, '--body-file', '-'], body);
      }
    }
    progress.issue = issue.html_url; progress.status = 'issue-recorded'; saveState(root, state); recordedNow = true;
    if (github.saveHistory && record.files.length) {
      phase = 'history-save';
      // Include only explicitly selected paths; never stage the whole working tree.
      progress.staging = Object.fromEntries(record.files.map(file => [file, command('git', ['hash-object', '--', file])]));
      saveState(root, state); // Recognize our own index entries after a failed commit hook.
      const { spec, specs } = literalSelection(record.files, command);
      const listStaged = () => command('git', ['diff', '--cached', '--name-only', '-z']).split('\0').filter(Boolean);
      // Staging can change while the Issue is written; never commit what someone else staged.
      if (listStaged().some(file => !record.files.includes(file))) throw new Error('Staged changes already exist; preserve them before recording');
      command('git', ['add', '--', ...specs]);
      const unexpected = listStaged().filter(file => !record.files.includes(file));
      if (unexpected.length) {
        // Undo only what this add widened; keep our own receipt for the retry.
        try { command('git', ['reset', '-q', '--', ...unexpected.map(spec)]); }
        catch { throw new Error(`Unexpected staged files (${unexpected.length}) could not be unstaged; unstage them before retrying`); }
        throw new Error('Unexpected staged files; do not commit unrelated work');
      }
      const staged = listStaged();
      if (staged.length) {
        const { finding } = secretScan(root, ['--staged']);
        if (finding) {
          // Leave nothing staged: a later commit must not pick the finding up, and the retry starts clean.
          let left = '';
          try { command('git', ['reset', '-q', '--', ...specs]); }
          catch { left = '\n対象のファイルがステージに残っています。コミットする前に、ステージから外してください'; }
          throw new Error(`履歴を保存していません。${finding}${left}`);
        }
        command('git', ['commit', '-m', `chore: #${issue.number} ${record.title.replace(/[\r\n]/g, ' ')}`, '-m', `ASDD event ${event}`]);
        progress.commit = command('git', ['rev-parse', 'HEAD']);
        progress.pushed = false;
        saveState(root, state);
        const message = command('git', ['show', '--no-show-signature', '-s', '--format=%B', progress.commit]);
        if (!message.split('\n').includes(`ASDD event ${event}`)) {
          throw new Error('Commit created but its ASDD event marker was changed; history is unsynced. Reconcile the commit message with the existing hook policy before retrying');
        }
      }
      // HEAD may have advanced since a successful save. Recover this event's
      // actual commit, including when the local receipt was lost.
      progress.commit = historyCommit(event, command);
      progress.history = progress.commit ? 'saved' : 'unchanged';
      progress.pushed = false;
      saveState(root, state);
      if (progress.commit) {
        const branch = command('git', ['symbolic-ref', '--short', 'HEAD']);
        const repo = decodeResponse(command('gh', ['repo', 'view', github.repository, '--json', 'isPrivate,defaultBranchRef']));
        const base = pendingHistory(record, event, command, repo.defaultBranchRef?.name ?? branch);
        const { finding, notes } = secretScan(root, ['--commits', ...(base ? ['--base', base] : [])]);
        // The commit subject is the record's title, which the Issue already holds.
        if (finding) throw new Error(`コミットは手元に残し、push していません。件名と記録の本文は、Issue に送信済みです。そこに同じ値があれば、漏れたものとして扱ってください。${finding}`);
        if (notes) progress.scanNotes = notes; else delete progress.scanNotes;
        phase = 'history-push';
        command('git', ['push', 'origin', `HEAD:refs/heads/${branch}`]);
        progress.pushed = true;
        phase = 'history-comment';
        const commitMarker = `<!-- asdd-commit:${event}:${progress.commit} -->`;
        const comments = commentsFor(github.repository, issue.number, command);
        if (!comments.some(comment => trustedRecord(comment, actor) && comment.body?.includes(commitMarker))) {
          command('gh', ['issue', 'comment', String(issue.number), '--repo', github.repository, '--body-file', '-'], `${commitMarker}\n\n履歴保存: https://github.com/${github.repository}/commit/${progress.commit}\n\n${github.branchPolicy === 'pull-request' ? '作業ブランチへ保存済み。PR・マージ・公開は別途確認します。' : '合意した保存先へ同期済み。公開・送信は別途確認します。'}\n`);
        }
      }
    }
    progress.status = 'synced'; saveState(root, state);
    return progress;
  } catch (error) {
    if (progress) { progress.status = 'unsynced'; saveState(root, state); }
    // Child-process stderr can contain credentials. Report stage and exit status, not raw command output.
    const kind = error.kind ?? (error.status !== undefined || error.code ? externalKind(error) : 'validation');
    const reason = kind === 'validation' ? error.message : `External operation failed (${kind}; ${phase})`;
    // Labels are applied only together with an Issue; unless this run recorded one, report none
    // (an Issue kept from an earlier run says nothing about the labels asked for now). The saved
    // report stays, so a retry can still recover a filing whose response was lost.
    const result = { ...progress };
    if (!recordedNow) delete result.labels;
    return { ...result, status: 'unsynced', error: reason, failure: { kind, phase, outcome: 'unconfirmed' } };
  } finally { fs.closeSync(fd); fs.unlinkSync(lock); }
}
export function workStatus(root, taskId, { command = (cmd, args, input) => run(root, cmd, args, input) } = {}) {
  if (!/^[a-zA-Z0-9][a-zA-Z0-9_-]{0,79}$/.test(taskId)) throw new Error('Invalid taskId');
  const github = settings(root), actor = recordingActor(command), issue = issueFor(github.repository, taskId, command, actor);
  return { checkedAt: new Date().toISOString(), repository: github.repository,
    issue: issue ? { url: issue.html_url, state: issue.state, title: issue.title, body: issue.body, updatedAt: issue.updated_at } : null,
    comments: issue ? commentsFor(github.repository, issue.number, command).map(c => ({ body: c.body, createdAt: c.created_at,
      author: { id: c.user?.id ?? null, login: c.user?.login ?? null, association: c.author_association ?? null },
      trusted: trustedRecord(c, actor) })) : [],
    local: readState(root).tasks[taskId] ?? null,
  };
}
function main(args) {
  let root = process.cwd(), record, task, apply = false;
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (['--root', '--record', '--status'].includes(arg)) {
      if (!args[i + 1] || args[i + 1].startsWith('--')) throw new Error(`${arg} requires a value`);
      const value = args[++i];
      if (arg === '--root') root = value; else if (arg === '--record') record = value; else task = value;
    } else if (arg === '--apply') apply = true;
    else throw new Error(`Unknown argument: ${arg}`);
  }
  if ((!record && !task) || (record && task) || (task && apply)) throw new Error('Use --record file [--apply] or --status taskId');
  root = fs.realpathSync(root);
  const result = task ? workStatus(root, task) : recordWork(root, JSON.parse(fs.readFileSync(record, 'utf8')), { apply });
  process.stdout.write(stringify(result));
  return result.status === 'unsynced' ? 1 : 0;
}
// 直接起動の判定は冒頭のガードと同じ `ffGuardIsEntry`（両側 canonical）を使う。素の文字列比較に
// 戻すと、symlink 成分を含む path から起動したときにガードだけが通って `main()` が呼ばれず、
// 出力なし・exit 0 の黙った失敗になる。
if (ffGuardIsEntry(import.meta.url)) {
  try { process.exitCode = main(process.argv.slice(2)); }
  catch (error) { process.stderr.write(`ASDD: ${error.status !== undefined ? 'External operation failed; no success was confirmed' : error.message}\n`); process.exitCode = 1; }
}
