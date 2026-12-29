#!/usr/bin/env python3
"""Producer-owned review evidence. Local provenance, not a signed attestation."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import time
import uuid

# Windows looks in the working folder before PATH: a program planted in the target repository would run instead.
os.environ.setdefault('NoDefaultCurrentDirectoryInExePath', '1')


# The largest wall-clock step back that begin absorbs (the same 1 s as the tolerance in
# measurement/claude-measure.py, which does not share this constant).
CLOCK_STEP_NS = 10**9


def git(*args, allow_empty=False):
    result = subprocess.run(['git', *args], capture_output=True, text=True)
    if result.returncode and not (allow_empty and result.returncode == 1):
        # Ref/operation diagnostics, never remote values or command arguments.
        raise ValueError('git operation failed: ' + args[0])
    return result.stdout.strip()


def ancestor(old, new):
    result = subprocess.run(['git', 'merge-base', '--is-ancestor', old, new],
                            capture_output=True)
    if result.returncode:
        raise ValueError('previous review HEAD is not a readable ancestor')


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


# Evidence files are UTF-8. That covers the Path text reads in this file:
# evidence JSON (load), the integrated report (inspect; its title contains
# U+2014), and task results (finish). python3 -I ignores PYTHONUTF8, so the
# locale encoding must not decode those files. git stdout (subprocess
# text=True) stays on the locale decoder; those payloads are ASCII identifiers.
def load(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))


def load_with_digest(path):
    raw = Path(path).read_bytes()
    return json.loads(raw.decode('utf-8')), hashlib.sha256(raw).hexdigest()


def write(path, value):
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    tmp = target.with_name(target.name + '.' + uuid.uuid4().hex)
    try:
        # ensure_ascii=False would follow the locale without an explicit encoding,
        # and the UTF-8 reads above would not round-trip.
        tmp.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n',
                       encoding='utf-8')
        tmp.chmod(0o600)
        os.replace(tmp, target)
    finally:
        tmp.unlink(missing_ok=True)


# Trailing aggregation markers emitted by multi-agent-report.sh (escaped to keep ASCII).
TYPED_SUMMARY_HEADING = '## \u578b\u4ed8\u304d\u5224\u5b9a\u306e\u96c6\u8a08'
TYPED_SUMMARY_HEADER = (
    '| \u89b3\u70b9 | Critical | Warning | Suggestion | Info '
    '| \u3046\u3061\u964d\u683c | \u3046\u3061\u4f4e\u4fe1\u983c |'
)


# guard-review-in-flight.sh writes these when a subagent review starts, so a review that
# only ran next to one must stay clean. Same two paths as REVIEW_LANE_RECORD_EXCLUDES in
# lib/adapter-common-git.sh. Only untracked ones count: tracked changes are never excluded.
LANE_RECORDS = re.compile(
    r'\?\? \.review-results/(\.review-in-flight\.d/.+|\.multi-agent-output-owner)')


def subject(base, output=None, require_clean=True, include_diff=True, base_oid=None):
    root = git('rev-parse', '--show-toplevel')
    branch = git('branch', '--show-current')
    if not branch:
        raise ValueError('review evidence requires a branch')
    if require_clean:
        if not output or Path(output).resolve() == Path(root).resolve():
            raise ValueError('output directory must not be the repository root')
        # Only ignored/external output is clean; tracked changes must never be excluded.
        status = git('-C', root, 'status', '--porcelain', '--untracked-files=all', '--', ':(top)**')
        if any(not LANE_RECORDS.fullmatch(line) for line in status.splitlines()):
            raise ValueError('review evidence requires a clean worktree; commit changes and gitignore the output directory or use an external --output-dir')
    resolved = git('rev-parse', '--verify', base + '^{commit}')
    if base_oid and not re.fullmatch('[0-9a-f]{40}|[0-9a-f]{64}', base_oid):
        raise ValueError('invalid pinned base OID')
    head = git('rev-parse', 'HEAD')
    pinned = base_oid or resolved
    result = dict(root=root, branch=branch, head=head, base_ref=base, base=pinned,
                  remotes=git('config', '--get-regexp', r'^remote\..*\.(url|pushurl)$', allow_empty=True),
                  diff=diff_at(pinned, head) if include_diff else '')
    if not base_advance_ok(result, resolved):
        raise ValueError(f'base-oid: {pinned} -> {resolved}')
    return result


def resolve_base_ref(base_name):
    """Mirror adapter-common-git.sh:resolve_base_branch_ref for freshness parity."""
    local_res = subprocess.run(
        ['git', 'rev-parse', '--verify', '--quiet', 'refs/heads/' + base_name],
        capture_output=True, text=True)
    origin_res = subprocess.run(
        ['git', 'rev-parse', '--verify', '--quiet', 'refs/remotes/origin/' + base_name],
        capture_output=True, text=True)
    if local_res.returncode == 0:
        local_sha = local_res.stdout.strip()
        if origin_res.returncode == 0:
            origin_sha = origin_res.stdout.strip()
            if local_sha != origin_sha and is_ancestor_commit(local_sha, origin_sha):
                return 'origin/' + base_name
        return base_name
    if origin_res.returncode == 0:
        return 'origin/' + base_name
    return base_name


def has_trailing_nonblock_marker(text):
    """Detect real <!-- CRITICAL_NONBLOCK --> emitted after the summary heading, ignoring fenced code."""
    lines = text.splitlines()
    heading_idx = -1
    for idx, line in enumerate(lines):
        if line == TYPED_SUMMARY_HEADING:
            heading_idx = idx
    tail = lines[heading_idx + 1:] if heading_idx >= 0 else lines
    fence_char = ''
    fence_len = 0
    for line in tail:
        stripped = line.lstrip(' ')
        if len(line) - len(stripped) <= 3:
            m = re.match(r'^(`{3,}|~{3,})(.*)$', stripped)
            if m:
                marker, rest = m.group(1), m.group(2)
                if not fence_char:
                    if marker[0] == '~' or '`' not in rest:
                        fence_char, fence_len = marker[0], len(marker)
                        continue
                elif marker[0] == fence_char and len(marker) >= fence_len and not rest.strip():
                    fence_char, fence_len = '', 0
                    continue
        if not fence_char and line == '<!-- CRITICAL_NONBLOCK -->':
            return True
    return False


def report_finding_counts(text, completed_tasks):
    """Return ({perspective: (crit, warn)}, table_verified) from the last typed-verdict table."""
    lines = text.splitlines()
    heading_idx = -1
    for idx, line in enumerate(lines):
        if line == TYPED_SUMMARY_HEADING:
            heading_idx = idx
    if heading_idx < 0:
        return {}, False
    table_idx = -1
    for idx in range(heading_idx + 1, len(lines)):
        if lines[idx] == TYPED_SUMMARY_HEADER:
            table_idx = idx
            break
        if lines[idx].startswith('#'):
            break
    if (table_idx < 0 or table_idx + 1 >= len(lines)
            or not lines[table_idx + 1].startswith('| --- |')):
        return {}, False
    per_persp = {}
    remaining = set(completed_tasks)
    for line in lines[table_idx + 2:]:
        if not line.startswith('|'):
            break
        cells = [cell.strip() for cell in line.strip('|').split('|')]
        if len(cells) != 7:
            return {}, False
        persp = cells[0].rsplit('/', 1)[-1].strip()
        if not persp:
            return {}, False
        # Legacy single-owner reports sometimes omit the CLI prefix.
        if '/' in cells[0]:
            task = cells[0].rsplit('/', 1)[0].strip() + ':' + persp
            if task not in remaining:
                return {}, False
        else:
            candidates = [t for t in remaining if t.split(':', 1)[1] == persp]
            if len(candidates) != 1:
                return {}, False
            task = candidates[0]
        remaining.remove(task)
        try:
            crit = int(cells[1])
            warn = int(cells[2])
        except ValueError:
            return {}, False
        if crit < 0 or warn < 0:
            return {}, False
        prev_c, prev_w = per_persp.get(persp, (0, 0))
        per_persp[persp] = (prev_c + crit, prev_w + warn)
    if not per_persp or remaining:
        return {}, False
    return per_persp, True


# Header of <cli>/<perspective>.findings.tsv (REVIEW_FINDINGS_TSV_HEADER in multi-agent-report-body.sh).
FINDING_KEYS = ('cli', 'perspective', 'severity', 'failure_scenario', 'confidence',
                'file', 'line', 'summary', 'demoted_from')
DISMISSAL_FILE = 'dismissals.json'
# Outside the Issue's acceptance criteria, or only reachable from outside the trust boundary.
DISMISSAL_BASES = ('out-of-ac', 'out-of-trust-boundary')
# The prompt also holds the whole diff, and a CLI rejects an oversized prompt.
SCOPE_DIFF_LIMIT = 100000
CRITICAL_FOOTER = re.compile(r'^<!-- MULTI_CLI_UNRESOLVED_CRITICAL series:\S+ block:(.+) nonblock:(.+) -->$')
# Lines the report generator may write around a Critical that the table counts. Anything else,
# new wording included, means a Critical without a countable finding: it cannot be dismissed.
COUNTED_SUMMARY_LINES = (
    'finding \u3054\u3068\u306e\u8a18\u9332:',
    '\u6563\u6587\u306e\u91cd\u5927\u5ea6\u884c\u3067\u306f Critical \u3042\u308a\u3068\u8aad\u3081\u305f\u304c',
)
COUNTED_MARKER_LINES = (
    'Critical issues detected (',
    'Critical findings in non-blocking perspectives (',
    'Fix them per the review response policy;',
)


def read_findings(output, plan):
    """Return finding records for the planned tasks, or None when any record is unusable.

    The generator rewrites each record from the body it judged. A missing record is normal
    for an unavailable or prose-free task; the count check at dismissal time refuses the gap.
    """
    findings = []
    for task in plan:
        cli, perspective = task.split(':')
        path = Path(output) / cli / (perspective + '.findings.tsv')
        if path.is_symlink() or not path.is_file():
            continue
        # split('\n'), not splitlines(): a summary may hold U+2028 and other separators.
        rows = path.read_bytes().decode('utf-8', 'replace')
        cells = [row.split('\t') for row in re.sub(r'\n\Z', '', rows).split('\n')]
        if (tuple(cells[0]) != FINDING_KEYS
                or any(len(row) != len(FINDING_KEYS) or row[:2] != [cli, perspective]
                       for row in cells[1:])):
            print('review evidence: unusable findings record: ' + str(path), file=sys.stderr)
            return None
        findings.extend(dict(zip(FINDING_KEYS, row)) for row in cells[1:])
    return findings


def finding_ids(record):
    """Return [(id, finding)]; ids are recomputed, never read from the record."""
    findings = record.get('findings')
    if (not isinstance(findings, list)
            or any(not isinstance(item, dict) or set(item) != set(FINDING_KEYS)
                   or any(not isinstance(value, str) for value in item.values())
                   for item in findings)):
        raise ValueError('review evidence has no usable finding records')
    result, seen = [], {}
    for item in findings:
        body = json.dumps([item[key] for key in FINDING_KEYS], ensure_ascii=True)
        seen[body] = seen.get(body, 0) + 1
        # The occurrence number keeps two identical findings apart.
        raw = '\n'.join((record['id'], record['report_sha256'], body, str(seen[body])))
        result.append((hashlib.sha256(raw.encode('ascii')).hexdigest()[:16], item))
    return result


def nonempty(value):
    return isinstance(value, str) and bool(value.strip())


def check_dismissals(record, manifest):
    """Return the dismissed finding ids, or raise. Every entry must match one Critical."""
    if (not isinstance(manifest, dict)
            or set(manifest) != {'schema', 'evidence_id', 'report_sha256', 'dismissals'}
            or manifest['schema'] != 1):
        raise ValueError('invalid dismissal manifest schema')
    if (manifest['evidence_id'] != record['id']
            or manifest['report_sha256'] != record['report_sha256']):
        raise ValueError('dismissal manifest belongs to another review evidence')
    entries = manifest['dismissals']
    if not isinstance(entries, list) or not entries:
        raise ValueError('dismissal manifest has no dismissals')
    known = dict(finding_ids(record))
    dismissed = set()
    for entry in entries:
        if (not isinstance(entry, dict)
                or set(entry) != {'finding_id', 'basis', 'reason', 'approval'}):
            raise ValueError('invalid dismissal entry')
        fid = entry['finding_id']
        if not isinstance(fid, str) or fid not in known:
            raise ValueError('dismissal does not match a finding in the review evidence')
        if known[fid]['severity'] != 'critical':
            raise ValueError('dismissal target is not a Critical finding: ' + fid)
        if fid in dismissed:
            raise ValueError('duplicate dismissal: ' + fid)
        if entry['basis'] not in DISMISSAL_BASES:
            raise ValueError('dismissal basis must be one of: ' + ', '.join(DISMISSAL_BASES))
        if not nonempty(entry['reason']):
            raise ValueError('dismissal has no reason: ' + fid)
        approval = entry['approval']
        if (not isinstance(approval, dict) or set(approval) != {'approved_by', 'record'}
                or not all(nonempty(value) for value in approval.values())):
            raise ValueError('dismissal has no approval record: ' + fid)
        dismissed.add(fid)
    return dismissed


def counted_criticals(text):
    """Return ({(cli, perspective): count}, block perspectives), or raise if any Critical
    in the generated part of the report is not backed by a counted finding."""
    # Not splitlines(): a reviewer's summary holding U+2028 must not forge a line here.
    lines = text.rstrip('\n').split('\n')
    counts = {}
    try:
        tail = lines[len(lines) - lines[::-1].index(TYPED_SUMMARY_HEADING):]
        table = tail.index(TYPED_SUMMARY_HEADER)
        summary_end = next(idx for idx, line in enumerate(tail) if line.startswith('### '))
        marker = next(idx for idx, line in enumerate(tail) if line in (
            '<!-- CRITICAL_BLOCK -->', '<!-- CRITICAL_NONBLOCK -->'))
    except (ValueError, StopIteration):
        raise ValueError('review evidence lacks verifiable typed verdict summary')
    row = table + 2
    while row < len(tail) and tail[row].startswith('|'):
        cells = [cell.strip() for cell in tail[row].strip('|').split('|')]
        task = tuple(part.strip() for part in cells[0].split('/'))
        if len(cells) != 7 or len(task) != 2 or not cells[1].isdigit() or task in counts:
            raise ValueError('review evidence lacks verifiable typed verdict summary')
        counts[task] = int(cells[1])
        row += 1
    footer = CRITICAL_FOOTER.match(tail[-1])
    if not footer:
        raise ValueError('review evidence lacks the unresolved Critical state')
    around = [(line, COUNTED_SUMMARY_LINES) for line in tail[row:summary_end]]
    around += [(line, COUNTED_MARKER_LINES) for line in tail[marker:-1]
               if line not in ('<!-- CRITICAL_BLOCK -->', '<!-- CRITICAL_NONBLOCK -->')]
    if any(line and not line.startswith(allowed) for line, allowed in around):
        raise ValueError('review evidence has a Critical without a counted finding')
    block, nonblock = (set() if part == '-' else set(part.split()) for part in footer.groups())
    if block | nonblock != {persp for (_, persp), count in counts.items() if count}:
        raise ValueError('review evidence has a Critical without a counted finding')
    return counts, block


def dismissed_criticals(record, text):
    """Return apply_dismissals() of the manifest next to the archived report, or None without one.
    Every reader of the record (verify, an embedded parent/prior, the round-limit hook) applies
    the same manifest. One that does not hold is always an error, marker or not."""
    path = Path(record['report']).parent / DISMISSAL_FILE
    if path.is_symlink():
        raise ValueError('dismissal manifest is a symlink')
    if not path.exists():
        return None
    return apply_dismissals(record, text, load(path))


def apply_dismissals(record, text, manifest):
    """Return (dismissed {perspective: count}, open blocking and open non-blocking perspectives)."""
    dismissed = check_dismissals(record, manifest)
    counts, block = counted_criticals(text)
    recorded, gone, still_open = {}, {}, set()
    for fid, item in finding_ids(record):
        if item['severity'] != 'critical':
            continue
        task, persp = (item['cli'], item['perspective']), item['perspective']
        recorded[task] = recorded.get(task, 0) + 1
        if fid in dismissed:
            gone[persp] = gone.get(persp, 0) + 1
        else:
            still_open.add(persp)
    if recorded != {task: count for task, count in counts.items() if count}:
        raise ValueError('finding records do not match the typed verdict summary')
    return gone, still_open & block, still_open - block


def emit(text):
    """Print UTF-8 with plain newlines, whatever the locale or platform."""
    sys.stdout.buffer.write((text + '\n').encode('utf-8', 'replace'))


def sha256_arg(value, name):
    if value and (len(value) != 64 or any(c not in '0123456789abcdef' for c in value)):
        raise ValueError('invalid ' + name)
    return value


def tasks_csv(value):
    values = value.split(',') if value else []
    if any(not x or any(c not in 'abcdefghijklmnopqrstuvwxyz0123456789-' for c in x)
           for x in values):
        raise ValueError('invalid required perspectives')
    return set(values)


def is_ancestor_commit(old, new):
    """False when either object is missing. A commit is an ancestor of itself."""
    if not old or not new:
        return False
    result = subprocess.run(['git', 'merge-base', '--is-ancestor', old, new],
                            capture_output=True)
    return result.returncode == 0


def diff_at(base_oid, head_oid):
    data = subprocess.check_output(
        ['git', 'diff', '--binary', base_oid + '...' + head_oid])
    return hashlib.sha256(data).hexdigest()


def base_advance_ok(older, newer_base):
    """Accept a base move only when the recorded diff at the recorded HEAD is unchanged.

    The comparison head is the recorded one. A later fix commit must not look like a
    diff change, and a move that is not an ancestor (rebase, missing object) is rejected.
    """
    if older['base'] == newer_base:
        return True
    if not is_ancestor_commit(older['base'], newer_base):
        return False
    try:
        actual = diff_at(newer_base, older['head'])
    except subprocess.CalledProcessError:
        return False
    return actual == older['diff']


def check_retry_scope(older, newer):
    """Compare raw paths, including both sides of renames, without locale decoding."""
    def paths(revs, *filters):
        raw = subprocess.check_output(
            ['git', 'diff', '--no-renames', '--name-only', '-z', *filters, revs, '--'])
        return set(raw.split(bytes(1))) - {b''}

    reviewed = paths(older['base'] + '...' + older['head'])
    changes = older['head'] + '...' + newer['head']
    if paths(changes) - reviewed or paths(changes, '--diff-filter=A'):
        raise ValueError('Critical fix changed file scope; run a full review without --continue-review')


def has_uncounted_critical(text):
    """Check producer diagnostics, never the contents of low-confidence bullets."""
    lines = text.splitlines()
    start = len(lines) - lines[::-1].index(TYPED_SUMMARY_HEADING)
    for line in lines[start:]:
        if line.startswith('### '):
            break
        if 'severity=critical' in line and 'fail-safe' in line:
            return True
    return any(line.startswith(('Unparseable result treated as critical',
                                'Previous Critical remains unresolved',
                                'Previous non-blocking Critical remains unresolved'))
               for line in lines[start:])


def inspect(record, seen=None, *, rerun=None, require_summary=False):
    """Return coverage and effective counts from the same digest-checked reports."""
    seen = set() if seen is None else set(seen)
    if not isinstance(record, dict) or record.get('schema') != 1:
        raise ValueError('missing/unknown review evidence schema')
    rid = record['id']
    if rid in seen:
        raise ValueError('cyclic review evidence')
    seen.add(rid)
    raw = Path(record['report']).read_bytes()
    if hashlib.sha256(raw).hexdigest() != record['report_sha256']:
        raise ValueError('review report changed')
    text = raw.decode('utf-8')
    # Escaped to keep the source ASCII.
    if text.splitlines()[0] != '# Multi-CLI Review \u2014 Integrated Report':
        raise ValueError('not an integrated review report')
    blocked = '<!-- CRITICAL_BLOCK -->' in text.splitlines()
    plan, results = record['plan'], record['results']
    if not plan or len(set(plan)) != len(plan) or set(plan) != set(results):
        raise ValueError('review evidence has missing/duplicate planned tasks')
    complete = set()
    for task, state in results.items():
        if state == 'complete':
            complete.add(task.split(':', 1)[1])
        elif state != 'unavailable':
            raise ValueError('incomplete review task: ' + task)
    if 'unavailable' in results.values():
        main = record['main']
        main_tasks = [task for task in plan if task.split(':', 1)[0] == main]
        if not main or not main_tasks or any(results[task] != 'complete' for task in main_tasks):
            raise ValueError('unavailable sub-CLI has no completed main review')
        if any(state == 'unavailable' and task.split(':', 1)[0] == main
               for task, state in results.items()):
            raise ValueError('main reviewer cannot be waived')
    if not complete:
        raise ValueError('no completed review tasks')
    # An unavailable sub-CLI can supply admission coverage, never a resolution.
    completed = complete.copy()
    complete |= {task.split(':', 1)[1] for task, state in results.items() if state == 'unavailable'}
    prior = record.get('prior')
    prior_counts = {}
    if prior:
        _, prior_counts = inspect(prior, seen, require_summary=require_summary)
        if prior['finished_ns'] > record['started_ns']:
            raise ValueError('prior review order/subject mismatch')
        for key in ('root', 'branch', 'base_ref', 'head', 'remotes', 'diff'):
            if prior['subject'][key] != record['subject'][key]:
                raise ValueError('prior review order/subject mismatch')
        if not base_advance_ok(prior['subject'], record['subject']['base']):
            raise ValueError('prior review order/subject mismatch')
    parent = record.get('parent')
    inherited = {}
    if parent:
        previous, inherited = inspect(parent, seen, rerun=(completed, record['subject']),
                                      require_summary=require_summary)
        for key in ('root', 'branch', 'base_ref', 'remotes'):
            if parent['subject'][key] != record['subject'][key]:
                raise ValueError('partial review lineage changed ' + key)
        if not base_advance_ok(parent['subject'], record['subject']['base']):
            raise ValueError('partial review lineage changed base')
        ancestor(parent['subject']['head'], record['subject']['head'])
        if parent['finished_ns'] > record['started_ns'] or not complete <= previous:
            raise ValueError('partial review has no matching full-review coverage')
        # Boundary reviews require a fresh prior review at every new HEAD.
        if parent.get('prior') and not prior:
            raise ValueError('partial review lost required prior review')
        complete |= previous
    counts, valid = report_finding_counts(text, [t for t in plan if results[t] == 'complete'])
    nonblock = has_trailing_nonblock_marker(text)
    dismissal = dismissed_criticals(record, text)
    if dismissal:
        # A dismissed Critical needs neither a fix nor a rerun; the open ones keep every rule below.
        gone, open_block, open_nonblock = dismissal
        counts = {p: (crit - gone.get(p, 0), warn) for p, (crit, warn) in counts.items()}
        blocked, nonblock = bool(open_block), bool(open_nonblock)
    critical = {p for p, (crit, _) in counts.items() if crit}
    if require_summary and nonblock and (not critical or not rerun or not rerun[0]):
        raise ValueError('non-blocking Critical in review evidence')
    if require_summary and not valid and not blocked:
        raise ValueError('review evidence lacks verifiable typed verdict summary')
    resolving = any(crit for crit, _ in inherited.values())
    # Standalone advisory findings retain their normal admission semantics.
    # In a continuation all positive rows, even in a mixed report, need a rerun.
    advisory_only = nonblock and not blocked and not resolving and not rerun
    if not advisory_only and (blocked or nonblock or resolving or critical):
        # A marker alone cannot identify which lanes to repeat. Fail-safe and
        # retained verdicts can be absent from the numeric table even on mixed runs.
        if not valid or ((blocked or nonblock) and not critical) or has_uncounted_critical(text):
            raise ValueError('unverifiable blocking Critical; run a full review')
        if critical:
            missing = critical - (rerun[0] if rerun else set())
            if missing:
                reason = 'blocking Critical' if blocked else 'unresolved Critical'
                raise ValueError(reason + ' in review evidence; rerun: ' + ','.join(sorted(missing)))
            check_retry_scope(record['subject'], rerun[1])
    if advisory_only:
        counts = {p: (0, warn) for p, (_, warn) in counts.items()}
    return complete, effective_findings(inherited, counts, prior_counts)


def verify(record, args, historical=False):
    try:
        current = subject(record['subject']['base_ref'], args.output)
    except subprocess.CalledProcessError:
        # An unrelated root has no merge base, so the three-dot diff cannot be read.
        # That is a rejected base move, not an uncaught git failure.
        if historical:
            raise ValueError('previous review subject changed base')
        raise ValueError('review evidence does not match current HEAD/base/repository')
    accepted_advance = False
    rerun = ({task.split(':', 1)[1] for task in args.plan.split()}, current) if historical else None
    coverage, _ = inspect(record, rerun=rerun)
    if historical:
        for key in ('root', 'branch', 'base_ref', 'remotes'):
            if current[key] != record['subject'][key]:
                raise ValueError('previous review subject changed ' + key)
        if not base_advance_ok(record['subject'], current['base']):
            raise ValueError('previous review subject changed base')
        if current['base'] != record['subject']['base']:
            accepted_advance = True
        ancestor(record['subject']['head'], current['head'])
    else:
        for key in ('root', 'branch', 'base_ref', 'head', 'remotes', 'diff'):
            if current[key] != record['subject'][key]:
                raise ValueError('review evidence does not match current HEAD/base/repository')
        if not base_advance_ok(record['subject'], current['base']):
            raise ValueError('review evidence does not match current HEAD/base/repository')
        if current['base'] != record['subject']['base']:
            accepted_advance = True
    if args.base:
        resolved = git('rev-parse', '--verify', args.base + '^{commit}')
        if resolved != record['subject']['base']:
            if not base_advance_ok(record['subject'], resolved):
                raise ValueError('review evidence base mismatch')
            accepted_advance = True
    if accepted_advance:
        # Diagnostic only. stdout stays the perspective CSV, and the receipt is not rewritten.
        print('base advanced, diff unchanged', file=sys.stderr)
    if not tasks_csv(args.required) <= coverage:
        raise ValueError('missing required review perspectives')
    if args.prior_required:
        if not record.get('prior') or not tasks_csv(args.prior_required) <= inspect(record['prior'])[0]:
            raise ValueError('missing required prior review perspectives')
    return coverage


def is_safe_token(value):
    return (bool(value) and value not in ('.', '..')
            and all(c in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-'
                    for c in value))


def extract_owners(record, seen=None):
    """Return ordered {perspective: [cli, ...]} from a review evidence lineage."""
    seen = set() if seen is None else set(seen)
    if not isinstance(record, dict) or record.get('schema') != 1:
        raise ValueError('missing/unknown review evidence schema')
    rid = record['id']
    if not isinstance(rid, str) or not rid:
        raise ValueError('invalid review evidence id')
    if rid in seen:
        raise ValueError('cyclic review evidence')
    seen.add(rid)
    plan = record['plan']
    if (not isinstance(plan, list) or not plan
            or any(not isinstance(task, str) for task in plan)
            or len(set(plan)) != len(plan)):
        raise ValueError('review evidence has missing/duplicate planned tasks')
    parent = record.get('parent')
    if parent is not None:
        if not isinstance(parent, dict):
            raise ValueError('invalid parent review evidence')
        owners = extract_owners(parent, seen)
    else:
        owners = {}
    current = {}
    for task in plan:
        parts = task.split(':')
        if len(parts) != 2 or not all(is_safe_token(part) for part in parts):
            raise ValueError('invalid planned task in review evidence: ' + task)
        cli, perspective = parts
        current.setdefault(perspective, []).append(cli)
    owners.update(current)
    return owners


def effective_findings(inherited, current, prior):
    """Replace only rerun perspectives. Prior coverage is always HEAD-specific."""
    counts = {k: v for k, v in inherited.items() if not k.startswith('prior:')}
    counts.update(current)
    counts.update(('prior:' + k, v) for k, v in prior.items())
    return counts


BOUNDARY_TITLE = re.compile(
    r'trust\s+boundar|non-?\s?goals?\b|\u4fe1\u983c\u5883\u754c|\u975e\u76ee\u6a19', re.IGNORECASE)


def extract_boundaries(description):
    """Return the Trust Boundaries / Non-Goals parts of a caller's --description: Markdown sections
    with such a heading, and `Title: ...` paragraphs (one blank line may follow a bare `Title:`)."""
    picked, level, paragraph, bare, fence = [], 0, False, False, ''
    for line in description.splitlines():
        mark = re.match(r'^ {0,3}(`{3,}|~{3,})', line)
        if mark:
            fence = '' if fence and mark.group(1).startswith(fence) else fence or mark.group(1)
        heading = None if fence or mark else re.match(r'^(#{1,6})\s+(.*)$', line)
        if heading:
            paragraph = False
            if level and len(heading.group(1)) <= level:
                level = 0
            if not level and BOUNDARY_TITLE.search(heading.group(2)):
                level = len(heading.group(1))
        elif not level and not fence:
            label = re.match(r'^[\s>*_-]*([^:\uff1a]{1,60})[:\uff1a]', line)
            if label and BOUNDARY_TITLE.search(label.group(1)):
                paragraph, bare = True, not line[label.end():].strip(' *_')
            else:
                if not line.strip():
                    paragraph = paragraph and bare
                bare = False
        if level or paragraph:
            picked.append(line)
    return '\n'.join(picked).strip()


def completed(record):
    """Return the perspectives a run finished; a waived (unavailable) CLI reviewed nothing."""
    return {task.split(':', 1)[1] for task, state in record['results'].items()
            if state == 'complete'}


def reviewed_head(record):
    """Return the commit that every perspective planned in `record` last reviewed, else the base.

    They share one starting point, but one may have sat out the last round. The older commit
    would then hide a change that puts back what the newer review saw fixed. The base, i.e. the
    whole diff, is also what a perspective that never finished needs.
    """
    waiting = {task.split(':', 1)[1] for task in record['plan']}
    heads, node = set(), record.get('parent')
    while waiting and node:
        if waiting & completed(node):
            heads.add(node['subject']['head'])
            waiting -= completed(node)
        node = node.get('parent')
    return record['subject']['base'] if waiting or len(heads) != 1 else heads.pop()


def current_findings(record):
    """Return ({perspective: [(id, dismissed, finding)]}, complete) over the parent lineage."""
    # Oldest to newest: each run replaces only the perspectives it finished.
    merged, whole = current_findings(record['parent']) if record.get('parent') else ({}, True)
    merged = {persp: items for persp, items in merged.items() if persp not in completed(record)}
    try:
        items = finding_ids(record)
    except ValueError:
        # A receipt issued before findings were recorded.
        return merged, False
    path = Path(record['report']).parent / DISMISSAL_FILE
    dismissed = check_dismissals(record, load(path)) if path.exists() else set()
    for fid, item in items:
        merged.setdefault(item['perspective'], []).append((fid, fid in dismissed, item))
    return merged, whole


def carryover(record):
    """Return (commit to compare with, the parent's findings and boundaries as prompt data)."""
    parent = record.get('parent')
    if not isinstance(parent, dict):
        raise ValueError('review evidence has no parent review')
    merged, whole = current_findings(parent)
    rows = [row for persp in sorted(merged) for row in merged[persp]]
    out = ['### Previous findings', '']
    for _, dismissed, item in rows:
        if item['severity'] == 'info':
            continue
        place = item['file'] + (':' + item['line'] if item['file'] and item['line'] else '')
        out.append('- [%s%s] %s%s \u2014 %s' % (
            item['severity'], ', dismissed with approval' if dismissed else '',
            item['perspective'], ' ' + place if place else '',
            item['summary'][:500] or '(no summary)'))
    if len(out) == 2:
        out.append('(none recorded)')
    if not whole:
        out.append('(Some previous runs did not record their findings; this list is incomplete.)')
    if record.get('boundaries'):
        out += ['', '### Trust Boundaries / Non-Goals declared by the caller', '', record['boundaries']]
    head = reviewed_head(record)
    since = head + '...' + record['subject']['head']
    # The diff in the prompt starts at the base; a reviewer that cannot run git needs this part.
    # Quoted names stay ASCII, whatever the user's core.quotePath and locale are.
    changed = git('-c', 'diff.relative=false', '-c', 'core.quotePath=true', 'diff', '--name-only', since)
    out += ['', '### Files changed after ' + head, '', changed or '(none)']
    if changed:
        # Bytes, not git(): file contents are not bound to the locale encoding.
        patch = subprocess.check_output(
            ['git', '-c', 'diff.relative=false', 'diff', '--irreversible-delete', since],
            stderr=subprocess.DEVNULL).decode('utf-8', 'replace').rstrip('\n')
        if len(patch) > SCOPE_DIFF_LIMIT:
            patch = '(omitted: too long to repeat here)'
        out += ['', '### Diff after ' + head, '', patch]
    # The prompt builder delimits this block with <<<FF-...>>> lines.
    return head, re.sub(r'<{3,}FF-', '<<FF-', '\n'.join(out))


def check_continue(record, base='', perspectives=''):
    """Check an explicit retry separately from a converged or warning-only continuation."""
    requested = set()
    if perspectives:
        normalized = ','.join(p for p in re.split(r'[,\s]+', perspectives.strip()) if p)
        if not normalized:
            raise ValueError('invalid required perspectives')
        requested = tasks_csv(normalized)
    try:
        current = subject(record['subject']['base_ref'], require_clean=False, include_diff=False)
    except subprocess.CalledProcessError:
        raise ValueError('previous review subject changed base')
    for key in ('root', 'branch', 'base_ref', 'remotes'):
        if current[key] != record['subject'][key]:
            raise ValueError('previous review subject changed ' + key)
    if not base_advance_ok(record['subject'], current['base']):
        raise ValueError('previous review subject changed base')
    ancestor(record['subject']['head'], current['head'])
    coverage, eff = inspect(record, rerun=(requested, current), require_summary=True)
    if not requested <= coverage:
        raise ValueError('requested perspective not covered by parent review evidence')
    if base:
        resolved_ref = resolve_base_ref(base)
        resolved = git('rev-parse', '--verify', resolved_ref + '^{commit}')
        if resolved != record['subject']['base'] and not base_advance_ok(record['subject'], resolved):
            raise ValueError('review evidence base mismatch')
    critical = {p for p, (crit, _) in eff.items() if crit}
    if critical:
        if not critical <= requested:
            raise ValueError('parent review has unresolved Critical findings')
        return 'verify-critical'
    total_warn = sum(warn for _, warn in eff.values())
    return 'converged' if total_warn == 0 else 'verify-warning'


_LAUNCH_VALUE_OPTS = frozenset({
    '--task', '--continue-review', '--base', '--perspective',
    '--description', '--output-dir', '--config', '--cli', '--exclude-cli',
    '--exclude-perspective', '--require-prior-review', '--mode', '--strategy',
    '--timeout', '--github-input', '--invocation-display', '--wrapper-route',
    '--route', '--set-reviewers', '--extract-subagent-response', '--target-worktree',
})
_NON_LAUNCH_FLAGS = frozenset({
    '--archive-only', '--dry-run', '--print-reviewers', '--set-reviewers',
    '--help', '-h', '--staged', '--list-perspectives', '--print-toolkit-root',
})


def _collapse_line_continuations(cmd):
    """Remove unquoted/double-quoted backslash-newline continuations, preserving single quotes."""
    out = []
    in_sq = False
    in_dq = False
    i = 0
    n = len(cmd)
    while i < n:
        ch = cmd[i]
        if in_sq:
            out.append(ch)
            if ch == "'":
                in_sq = False
            i += 1
        elif ch == '\\' and i + 1 < n:
            if cmd[i + 1] == '\n':
                i += 2
                continue
            if cmd[i + 1] == '\r' and i + 2 < n and cmd[i + 2] == '\n':
                i += 3
                continue
            out.append(ch)
            out.append(cmd[i + 1])
            i += 2
        elif ch == "'" and not in_dq:
            in_sq = True
            out.append(ch)
            i += 1
        elif ch == '"':
            in_dq = not in_dq
            out.append(ch)
            i += 1
        else:
            out.append(ch)
            i += 1
    return ''.join(out)


def _split_shell_segments(cmd):
    """Split a shell command into segments while preserving quoted strings and redirections."""
    collapsed = _collapse_line_continuations(cmd)
    lexer = shlex.shlex(collapsed, posix=True, punctuation_chars=';&|\n')
    lexer.whitespace = ' \t\r'
    lexer.whitespace_split = True
    tokens = list(lexer)
    segments = []
    cur = []
    i = 0
    while i < len(tokens):
        tok = tokens[i]
        # Preserve fd redirections like `2>&1`, `>&2`, `&>file` without splitting segment.
        if tok.endswith('>') and i + 1 < len(tokens) and tokens[i + 1].startswith('&'):
            cur.append(tok)
            cur.append(tokens[i + 1])
            i += 2
            continue
        if tok == '&' and i + 1 < len(tokens) and tokens[i + 1].startswith('>'):
            cur.append(tok)
            cur.append(tokens[i + 1])
            i += 2
            continue
        if tok in ('>&', '&>', '&>>'):
            cur.append(tok)
            i += 1
            continue
        if tok in ('&&', '||', ';', '|', '&') or '\n' in tok and set(tok) <= {'\n', ';', '&', '|'}:
            if cur:
                segments.append(cur)
                cur = []
            i += 1
            continue
        cur.append(tok)
        i += 1
    if cur:
        segments.append(cur)
    return segments


def _extract_launch_argv(toks):
    """Strip env/control/wrapper/shell prefixes; return review-script argv or None."""
    n = len(toks)
    i = 0
    while i < n:
        t = toks[i]
        if re.match(r'^[A-Za-z_][A-Za-z0-9_]*=', t):
            i += 1
        elif t in ('!', 'if', 'elif', 'then', 'else', 'do', 'while', 'until', '{', '('):
            i += 1
        elif t in ('command', 'nohup', 'time', 'exec', 'builtin'):
            i += 1
        elif t == 'env':
            i += 1
            while i < n and toks[i].startswith('-'):
                i += 2 if toks[i] in ('-u', '-C', '-S') else 1
        elif t == 'nice':
            i += 1
            while i < n and toks[i].startswith('-'):
                i += 2 if toks[i] == '-n' else 1
        elif t in ('timeout', 'gtimeout'):
            i += 1
            while i < n and toks[i].startswith('-'):
                i += 2 if toks[i] in ('-k', '-s', '--kill-after', '--signal') else 1
            if i < n:
                i += 1
        else:
            break
    if i >= n:
        return None
    base_cmd = os.path.basename(toks[i])
    if base_cmd in ('bash', 'sh', 'zsh'):
        i += 1
        while i < n and toks[i].startswith('-'):
            i += 1
    if i >= n:
        return None
    script = os.path.basename(toks[i])
    if script not in ('multi-review.sh', 'codex-review.sh', 'multi-agent.sh'):
        return None
    return toks[i + 1:]


def _parse_review_launch(argv):
    """Return None if not a review launch, else dict(continue_path, base, persps, error)."""
    task = ''
    cont = ''
    base = ''
    persps = []
    fresh_or_resume = False
    override_plan = False
    i = 0
    n = len(argv)
    while i < n:
        a = argv[i]
        if a in _NON_LAUNCH_FLAGS or a.startswith(('--archive-only=', '--set-reviewers=', '--print-toolkit-root=')):
            return None
        if a in ('--fresh', '--resume'):
            fresh_or_resume = True
            i += 1
            continue
        if a.startswith('--task='):
            task = a.split('=', 1)[1]
            i += 1
            continue
        if a.startswith('--mode='):
            val = a.split('=', 1)[1]
            if val in ('pair', 'cross-model'):
                override_plan = True
            i += 1
            continue
        if a.startswith('--route='):
            val = a.split('=', 1)[1]
            if val in ('fast', 'full'):
                override_plan = True
            i += 1
            continue
        if a.startswith('--cli='):
            override_plan = True
            i += 1
            continue
        if a in _LAUNCH_VALUE_OPTS:
            val = argv[i + 1] if i + 1 < n else ''
            if a == '--task':
                task = val
            elif a == '--continue-review':
                cont = val if val and not val.startswith('-') else ''
            elif a == '--base':
                base = val if val and not val.startswith('-') else ''
            elif a == '--perspective':
                if val and not val.startswith('-'):
                    persps.append(val)
            elif a == '--cli':
                override_plan = True
            elif a == '--mode' and val in ('pair', 'cross-model'):
                override_plan = True
            elif a == '--route' and val in ('fast', 'full'):
                override_plan = True
            i += 2
            continue
        i += 1
    if task not in ('', 'review'):
        return None
    error = ''
    if not cont:
        error = 'missing --continue-review in review launch segment'
    elif fresh_or_resume:
        error = '--continue-review cannot be combined with --fresh or --resume'
    elif override_plan and not persps:
        error = '--continue-review with --cli/--mode/--route requires explicit --perspective'
    return dict(continue_path=cont, base=base, persps=','.join(persps), error=error)


def check_continue_cmd(cmd, cwd):
    """Validate all review launch segments in a shell command string."""
    segments = _split_shell_segments(cmd)
    launches = []
    for seg in segments:
        argv = _extract_launch_argv(seg)
        if argv is None:
            continue
        parsed = _parse_review_launch(argv)
        if parsed is not None:
            launches.append(parsed)
    if not launches:
        raise ValueError('no review launch segment found')
    verdict = 'converged'
    base_cwd = Path(cwd) if cwd else Path.cwd()
    for item in launches:
        if item['error']:
            raise ValueError(item['error'])
        target = Path(item['continue_path'])
        if not target.is_absolute():
            target = base_cwd / target
        seg_verdict = check_continue(load(target), base=item['base'], perspectives=item['persps'])
        if seg_verdict == 'verify-critical' or verdict == 'converged':
            verdict = seg_verdict
    return verdict


def main():
    # The producer runs this file from bytes pinned at start, fed on stdin (`python3 -I -`),
    # where argv[0] is '-'; keep usage messages naming the file in both forms.
    parser = argparse.ArgumentParser(prog='review-evidence.py', description=__doc__)
    parser.add_argument('action', choices=[
        'begin', 'finish', 'verify', 'owners', 'check-continue', 'check-continue-cmd',
        'findings', 'dismiss', 'carryover'])
    parser.add_argument('--file', default='')
    parser.add_argument('--output', default='')
    parser.add_argument('--base', default='')
    parser.add_argument('--base-oid', help='begin: base commit pinned by the orchestrator')
    parser.add_argument('--plan', default='')
    parser.add_argument('--main', default='')
    parser.add_argument('--results', default='')
    parser.add_argument('--prior', default='')
    parser.add_argument('--parent', default='')
    parser.add_argument('--parent-sha256', default='')
    parser.add_argument('--print-sha256', action='store_true')
    parser.add_argument('--required', default='')
    parser.add_argument('--prior-required', default='')
    parser.add_argument('--perspectives', default='')
    parser.add_argument('--cwd', default='')
    parser.add_argument('--cmd', default='')
    # begin only: the caller's explicit --description, for its Trust Boundaries / Non-Goals.
    parser.add_argument('--description', default='')
    # dismiss only: the manifest to check and install next to the archived report.
    parser.add_argument('--manifest', default='')
    # begin / finish only (verify ignores both). Digest of the producer bytes the
    # orchestrator pinned at start: once begin records one, finish must present the same
    # one. Provenance, not part of the verified subject.
    parser.add_argument('--producer-sha256', default='')
    # Digest of integrated-report.md taken right after the orchestrator generated it.
    parser.add_argument('--report-sha256', default='')
    args = parser.parse_args()
    if args.action != 'check-continue-cmd' and not args.file:
        parser.error('the following arguments are required: --file')
    if args.action in ('begin', 'finish', 'verify') and not args.output:
        parser.error('the following arguments are required: --output')
    if args.action not in ('verify', 'check-continue', 'check-continue-cmd'):
        sha256_arg(args.producer_sha256, 'producer digest')
        sha256_arg(args.report_sha256, 'report digest')
        sha256_arg(args.parent_sha256, 'parent digest')
    if args.action == 'owners':
        record, file_digest = load_with_digest(args.file)
        owners = extract_owners(record)
        if args.print_sha256:
            print('sha256:' + file_digest)
        for perspective, clis in owners.items():
            for cli in clis:
                print(cli + ':' + perspective)
        return
    if args.action == 'findings':
        # Tab-separated ids for writing a manifest; the first line carries its binding.
        record = load(args.file)
        rows = [['evidence_id=' + record['id'], 'report_sha256=' + record['report_sha256']]]
        rows += [[fid] + [item[key] for key in FINDING_KEYS] for fid, item in finding_ids(record)]
        emit('\n'.join('\t'.join(row) for row in rows))
        return
    if args.action == 'dismiss':
        record = load(args.file)
        if digest(record['report']) != record['report_sha256']:
            raise ValueError('review report changed')
        manifest = load(args.manifest)
        text = Path(record['report']).read_text(encoding='utf-8')
        # Same checks as verify, before the manifest can affect any reader.
        _, open_block, _ = apply_dismissals(record, text, manifest)
        write(Path(record['report']).parent / DISMISSAL_FILE, manifest)
        print('dismissed %d; open blocking perspectives: %s' % (
            len(manifest['dismissals']), ','.join(sorted(open_block)) or '-'))
        return
    if args.action == 'carryover':
        emit('\n'.join(carryover(load(args.file))))
        return
    if args.action == 'check-continue':
        target = Path(args.file)
        if not target.is_absolute() and args.cwd:
            target = Path(args.cwd) / target
        verdict = check_continue(load(target), base=args.base, perspectives=args.perspectives)
        print(verdict)
        return
    if args.action == 'check-continue-cmd':
        verdict = check_continue_cmd(args.cmd, args.cwd)
        print(verdict)
        return
    if args.action == 'begin':
        prior = load(args.prior) if args.prior else None
        if args.parent:
            parent, parent_digest = load_with_digest(args.parent)
            if args.parent_sha256 and parent_digest != args.parent_sha256:
                raise ValueError('continued review evidence changed between plan and begin')
        else:
            if args.parent_sha256:
                raise ValueError('parent digest requires --parent')
            parent = None
        if prior:
            verify(prior, args)
        plan = args.plan.split()
        if not plan or len(set(plan)) != len(plan) or any(
                len(task.split(':')) != 2 or not all(task.split(':')) for task in plan):
            raise ValueError('missing review plan')
        if parent:
            verify(parent, args, historical=True)
        # begin has just read prior/parent as finished records, so this review starts after
        # them by causality. The wall clock can step back between two runs (observed under
        # load in WSL), so a finish up to 1 s ahead raises the start. A larger gap is
        # not a step: the start stays at the clock and verify refuses the order as before.
        now = time.time_ns()
        started_ns = max([now] + [r['finished_ns'] for r in (prior, parent)
                                  if r and r['finished_ns'] - now <= CLOCK_STEP_NS])
        record = dict(schema=1, id=uuid.uuid4().hex,
                      subject=subject(args.base, args.output, base_oid=args.base_oid), plan=plan, main=args.main,
                      prior=prior, parent=parent, started_ns=started_ns)
        # A round that declares no boundaries of its own keeps the parent's.
        boundaries = extract_boundaries(args.description) or (parent or {}).get('boundaries', '')
        if boundaries:
            # An argument that is not valid UTF-8 arrives as lone surrogates.
            record['boundaries'] = boundaries.encode('utf-8', 'replace').decode('utf-8')
        if args.producer_sha256:
            record['producer_sha256'] = args.producer_sha256
        write(args.file, record)
    elif args.action == 'finish':
        record = load(args.file)
        if not isinstance(record, dict):
            raise ValueError('invalid review evidence start record')
        if record.get('producer_sha256', '') != args.producer_sha256:
            raise ValueError('review evidence producer changed between begin and finish')
        try:
            current = subject(record['subject']['base_ref'], args.output)
        except subprocess.CalledProcessError:
            raise ValueError('repository changed during review')
        for key in ('root', 'branch', 'base_ref', 'head', 'remotes', 'diff'):
            if current[key] != record['subject'][key]:
                raise ValueError('repository changed during review')
        if not base_advance_ok(record['subject'], current['base']):
            raise ValueError('repository changed during review')
        if current['base'] != record['subject']['base']:
            # Keep the start-time base in the receipt; verify applies the same ancestor + fixed-diff rule.
            print('base advanced, diff unchanged', file=sys.stderr)
        rows = [row.split('\t') for row in Path(args.results).read_text(encoding='utf-8').splitlines()]
        if any(len(row) != 2 for row in rows) or len({row[0] for row in rows}) != len(rows):
            raise ValueError('invalid/duplicate task result')
        # The task set must be the begin plan; the states stay verify's to judge (an
        # unsuccessful run is still recorded, and verify refuses it).
        if {row[0] for row in rows} != set(record['plan']):
            raise ValueError('task results do not match the review plan')
        report = Path(args.output) / 'integrated-report.md'
        # Read once: the bytes compared with the generation-time digest are the bytes archived.
        content = report.read_bytes()
        if args.report_sha256 and hashlib.sha256(content).hexdigest() != args.report_sha256:
            raise ValueError('integrated report changed after it was generated')
        archive = Path(args.output) / '.evidence' / record['id'] / 'report.md'
        archive.parent.mkdir(parents=True, exist_ok=True)
        archive.write_bytes(content)
        archive.chmod(0o600)
        record.update(results=dict(rows), report=str(archive.resolve()),
                      source_report=str(report.resolve()), report_sha256=digest(archive),
                      finished_ns=time.time_ns())
        record['findings'] = read_findings(args.output, record['plan'])
        # Record unsuccessful runs too; verify refuses them. Never reuse previous success.
        write(Path(args.output) / 'review-evidence.json', record)
    else:
        record = load(args.file)
        coverage = verify(record, args)
        if Path(record['source_report']).resolve() != (Path(args.output) / 'integrated-report.md').resolve():
            raise ValueError('review evidence report path mismatch')
        if digest(record['source_report']) != record['report_sha256']:
            raise ValueError('current integrated report changed')
        print(','.join(sorted(coverage)))


if __name__ == '__main__':
    try:
        main()
    except (ValueError, KeyError, IndexError, TypeError, OSError,
            subprocess.CalledProcessError) as error:
        print('ERROR: review evidence: ' + str(error), file=sys.stderr)
        sys.exit(1)
