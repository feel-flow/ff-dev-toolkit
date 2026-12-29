#!/usr/bin/env bash
# 集約入口の拒否・警告保存と実登録を検査する。
# 空振り検出: 登録12本の通常はrc0、新guardだけを登録から外す/集約子の引数集合を0件にする各単独変異は登録集合assertでrc1（2026-10-22 macOS実測、構文rc0）。存在しない/空の子は無検査を診断する。
# 空振り検出: 再検査未完了を拒否する分岐を除くと、再検査の子が exit 7 の回まで集約が成功扱いになり、guard-exit-code/rewrite.sh が rc=1（2026-11-20 macOS 実測）。
# 変異検出: 拒否時の未実行注記を JSON の permissionDecisionReason から外す / 終了コード2の stderr 末尾から外す / 出力0件 / 解釈できる出力0件の経路で finish を通さず exit する、の4変異がそれぞれ赤（2026-10-02 実測）。
# 変異検出: 時間切れの知らせを集約 JSON の systemMessage と additionalContext から外すと、打ち切りのケースが赤になる。stderr の診断行だけでは通さない（2026-10-27 Linux 実測）。
# 変異検出: 終了コード2と打ち切りが重なる回で json_timeout を空にする分岐、および解釈できる出力0件経路の emit_timeout_only を外すとそれぞれ赤（2026-10-27 Linux 実測）。
# 変異検出: reject_rewrite の jq から json_timeout（systemMessage / additionalContext）を外すと、打ち切り×解釈不能 updatedInput のケースが赤（2026-10-27 Linux 実測）。
# 変異検出: Windows の Git Bash（MSYS / Cygwin）の子の枠 25 秒を外して 10 秒へ戻すと、12 秒かかる子の msys ケースが赤（Issue `#2377`。2026-10-26 WSL 実測）。
# 変異検出: 打ち切り時にプロセスグループではなく親だけを止める（stop の POSIX 分岐を proc.kill にする）変異と、専用のプロセスグループで起動しない（start_new_session=False）変異は、どちらも回収が親のタイマーの 10 秒枠まで待って経過時間の検査で赤。前者は経過時間の検査を外しても slow.sh の PID が残って赤（Issue `#2603`。2026-11-04 WSL 実測）。生存確認はシグナル 0 で、照会の失敗（権限など）は例外で赤になる。killpg の無い Windows の Python ではこのケースを回さず、字下げした skip 行を出す。
# 変異検出: 見張りの停止（Issue `#3437`）は、KILL ではなく TERM で止める・見張りの出力をホストから切り離さない・sleep を止めない・親が止められた回に見張りを止めない・
#   読めなかった結果を「解釈できない」と分けない・その回を検査が欠けたと数えない・その名前を先頭の子に固定する・その名前を登録順の番号で引く・JSON を読めなかった回に
#   stderr を出さない、の 9 変異がそれぞれ rc=1（bash 5.2 と 3.2。無変異は rc=0。2026-12-28 WSL 実測）。
# 空振り検出: 同じ検査で、BASH_ENV を読ませない・狙った時点に当たらない（4 通りのそれぞれ）fixture は rc=1（同日の実測）。
# 変異検出: 時間切れの知らせ（Issue `#3315`）は、名前を出さない・名前を登録順の番号で引く・制限時間を 10 に固定・扱いを常に続行とする・
#   最後の出口 / 終了コード 2 / 書き換えの拒否で扱いを足さない・時間切れがある回にほかの子の結果を捨てる・置き場所ごと出す・結果を失った子の
#   名前を出さない・扱いを再検査の前の判定で決める、の 11 変異がそれぞれ rc=1（無変異は rc=0、構文はどれも 0。2026-12-24 macOS 実測）。
# 変異検出: 長い入力の判定（Issue `#3315`）は、guard-exit-code.sh か guard-credential-output.sh を直す前へ戻すと bash 3.2 と 5 の両方で rc=1。
#   直した 10 か所を 1 つずつ元の置換へ戻した写しは、bash 3.2 ではどれも CPU 時間の上限（6 秒）に当たる。bash 5 で当たるのは「\ の削除」
#   「\ を / へ」「認証設定側の引用符と \」の 3 つだけなので、3.2 のある macOS では /bin/bash でも必ず回す。直した後の CPU 時間は
#   64 KB で 1 秒以下（論理 18 コアで空回りを 40 本並べた回も同じ。2026-12-24 macOS 実測）。
#   ulimit -t が効かない回は、POSIX では rc=1、Windows では字下げの skip 行になる。
#   guard-zsh-glob.sh の「値の付いた属性の後ろの glob 文字」を探す判定を元の case へ戻した写しも rc=1（同日の実測）。
# 変異検出: 全フックの CR の除去（ff_drop_cr。Issue `#3315`）は、CR を残す・noglob を元へ戻さない・noglob にせず分割する、の 3 変異が
#   それぞれ rc=1。中身を元の置換へ戻した写しと、guard-pr-followup / guard-checkout-restore / guard-gate-in-flight / guard-effort-actual の
#   呼び出しだけを元の置換へ戻した写しは、CPU 時間の上限に当たって rc=1（2026-12-24 macOS 実測）。
# 変異検出: 子ごとの入力（Issue `#3315`）は、いつも共有のファイルを使う・写しの失敗を見ない・失敗した写しを消さない・余分を
#   1 本に減らす・余分を消さない・小さい入力でも写しを作る、の 6 変異と、読む子を 0 件にした回がそれぞれ rc=1（2026-12-24 macOS 実測）。
# 空振り検出: 直す前の集約入口（名前を出さない版）へ戻すと、子の失敗の知らせに名前があるかの検査で rc=1。長い本文を空にする・検査する
#   シェルを 0 件にする・長い入力のケースを 0 件にする・属性だけの入力を空にする・全フックの一覧を 0 件にする、もそれぞれ rc=1（2026-12-24 macOS 実測）。
set -euo pipefail
ROOT="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"
# -X utf8: Windows の Python の既定は cp932 で、子の日本語の stderr の復号でも落ちる（Issue `#2022`）
rc=0
python3 -X utf8 - "$ROOT" <<'PY' || rc=$?
import hashlib
import json
import os
from pathlib import Path
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

# Windows のプロセス起動は PATH より先に System32 を探し、素の 'bash' は WSL の bash.exe になる。
# 子へ渡すパスも '/' 区切りにする（'\' だけのパスでは子の "${BASH_SOURCE%/*}" が効かない）。
BASH = shutil.which('bash') or 'bash'
root = Path(sys.argv[1])
runner = root / 'hooks/run-bash-hooks.sh'
config = json.loads((root / 'hooks/hooks.json').read_text(encoding='utf-8'))  # Windows の既定は cp932
desc = config.get('description', '')
assert isinstance(desc, str) and 0 < len(desc.encode('utf-8')) <= 1024, (
    f'hooks.json の description は要約 1KB 以内にする（実測 {len(desc.encode("utf-8"))} B）'
)
group = next(g for g in config['hooks']['PreToolUse'] if g['matcher'] == 'Bash')
assert len(group['hooks']) == 1, 'ホスト入口が1本ではない'
entry = group['hooks'][0]
args = shlex.split(entry['command'].replace('${CLAUDE_PLUGIN_ROOT}', str(root)))
expected = ['guard-checkout-restore', 'guard-pr-followup', 'guard-background-cwd',
            'guard-long-gate-background', 'guard-effort-actual', 'guard-merge-closing-keyword',
            'guard-issue-labels',
            'guard-sub-issue-id', 'guard-exit-code', 'guard-zsh-glob',
            'guard-literal-write', 'guard-credential-output', 'guard-wsl-shell',
            'guard-default-branch-commit', 'guard-branch-name', 'guard-issue-collision', 'guard-issue-assign',
            'guard-merge-wrapper',
            'record-effort-wallclock']
# Path 同士で比べる（Windows では hooks.json から組んだ文字列だけ '/' と '\' が混ざる）
assert args[0] == 'bash' and Path(args[1]) == runner
assert [Path(a) for a in args[2:]] == [root / 'hooks' / (name + '.sh') for name in expected], 'Bash集約子の登録集合が期待と違う'
assert entry['timeout'] == 30
assert sum(len(g['hooks']) for g in config['hooks']['PreToolUse']
           if 'Bash' in g['matcher'].split('|')) == 3

with tempfile.TemporaryDirectory(prefix='ff-batch-test-') as temp:
    temp = Path(temp)
    env = os.environ.copy()
    # 利用者の opt-out を引き継いで偽緑/偽赤にしない。
    for key in list(env):
        if key.split('_')[:4] == ['FF', 'DEV', 'TOOLKIT', 'SKIP'] or key == 'FF_EXIT_CODE_ACK':
            env.pop(key)
    for key in ('CLAUDECODE', 'CLAUDE_PROJECT_DIR', 'GROK_PLUGIN_ROOT', 'ff_bash_hooks_revalidated'):
        env.pop(key, None)
    env['TMPDIR'] = str(temp)
    env['CLAUDE_PLUGIN_ROOT'] = root.as_posix()

    # 集約入口が Python の timeout で SIGKILL されると EXIT trap が走らず、子が再親化して残る
    # （Issue `#2603`）。POSIX では専用のプロセスグループで起動し、戻る前にグループごと止める。
    posix = os.name != 'nt'

    def alive(pid):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return False
        return True

    def group_alive(pgid):
        try:
            os.killpg(pgid, 0)
        except (ProcessLookupError, PermissionError):  # macOS は、終わって回収待ちだけのグループを PermissionError にする
            return False
        return True

    def stop(proc):
        if not posix:
            proc.kill()
            return
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass

    def run(hooks, payload='{}', ostype=None, limit=15, extra=None, settled=False):
        child_env = {**env, **(extra or {}), **({} if ostype is None else {'OSTYPE': ostype})}
        proc = subprocess.Popen([BASH, runner.as_posix(), *(Path(h).as_posix() for h in hooks)],
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                text=True, env=child_env, cwd=temp, start_new_session=posix)
        try:
            stdout, stderr = proc.communicate(payload, timeout=limit)
            if settled and posix:
                # 入口が終わった後に、同じグループのプロセスが残っていない（killpg の無い Windows では見ない）
                deadline = time.monotonic() + 3
                while group_alive(proc.pid):
                    assert time.monotonic() < deadline, '集約入口が終わった後に、子のプロセスが残っている'
                    time.sleep(0.02)
        except BaseException:
            stop(proc)
            proc.communicate()
            raise
        stop(proc)
        return subprocess.CompletedProcess(proc.args, proc.returncode, stdout, stderr)

    def parsed(result):
        # 入口の標準出力が JSON でない回は、原因を読めるよう終了コードと stderr を一緒に出す（Issue `#3437`）。
        try:
            return json.loads(result.stdout)
        except ValueError as error:
            raise AssertionError(f'集約入口の出力が JSON でない: rc={result.returncode} '
                                 f'stdout={result.stdout!r} stderr={result.stderr!r}') from error

    try:
        parsed(subprocess.CompletedProcess([], 7, '', '原因の行'))
    except AssertionError as error:
        assert 'rc=7' in str(error) and '原因の行' in str(error), error
    else:
        raise AssertionError('空の出力を JSON として読めたことにしている')

    def stub(name, body):
        path = temp / (name + '.sh')
        # 早期終了する子でも親は先に大入力を読み終えている必要がある。
        path.write_bytes(('#!/usr/bin/env bash\n' + body + '\n').encode('utf-8'))
        return path

    def output(name, value):
        return stub(name, 'printf "%s\\n" ' + shlex.quote(json.dumps(value)))

    def decision(kind, reason):
        return {'hookSpecificOutput': {'hookEventName': 'PreToolUse',
                'permissionDecision': kind, 'permissionDecisionReason': reason}}

    silent = stub('silent', 'exit 0')
    assert run([silent], 'x' * 300000).stdout == ''
    assert run([silent], 'x' * 300000).returncode == 0
    for hooks in ([], [temp / 'absent'], [stub('empty', '')]):
        if hooks and hooks[0].name == 'empty.sh':
            hooks[0].write_text('')
        result = run(hooks)
        assert result.returncode == 0 and result.stderr and not result.stdout
    env['TMPDIR'] = str(temp / 'missing')
    result = run([silent])
    assert result.returncode == 0 and '一時領域' in result.stderr
    env['TMPDIR'] = str(temp)
    warning = output('warning', {'systemMessage': '注意1'})
    warning2 = output('warning2', {'systemMessage': '注意2'})
    deny = output('deny', decision('deny', '拒否1'))
    deny2 = output('deny2', decision('deny', '拒否2'))
    # 子1本の欠落と未知の拡張キーが、正常な拒否を消さないことを確認する。
    for missing in (temp / 'absent', temp / 'empty.sh'):
        result = run([missing, deny])
        assert '読み込めません' in result.stderr
        assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny'
    extended = decision('deny', '拡張付き拒否')
    extended['suppressOutput'] = True
    extended['hookSpecificOutput']['additionalContext'] = 'context'
    result = run([output('extended', extended)])
    assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny'

    ask = output('ask', decision('ask', '確認'))
    allow = output('allow', decision('allow', '許可'))
    result = run([warning, allow, deny, warning2, ask, deny2])
    assert result.returncode == 0, result.stderr
    value = parsed(result)
    assert value['systemMessage'] == '注意1\n注意2'
    assert value['hookSpecificOutput']['permissionDecision'] == 'deny'
    assert all(s in value['hookSpecificOutput']['permissionDecisionReason']
               for s in ('拒否1', '拒否2', '確認', '許可'))
    assert parsed(run([allow, ask]))['hookSpecificOutput']['permissionDecision'] == 'ask'
    assert parsed(run([allow])) == decision('allow', '許可')
    assert parsed(run([warning])) == {'systemMessage': '注意1'}
    for code in (1, 2, 7):
        failure = stub('failure', f'echo failure >&2\nexit {code}')
        result = run([failure, deny])
        assert result.returncode == (2 if code == 2 else 0) and 'failure' in result.stderr
        assert f'hook 1（failure.sh）が終了コード {code} を返しました' in result.stderr, result.stderr
        if code == 2:
            assert '拒否1' in result.stderr
        else:
            assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny'
    # 結果ファイルを失った子も名前で知らせ、ほかの子の拒否を失わない。
    vanish = stub('vanish', 'rm -f "$TMPDIR"/ff-bash-hooks.*/0.out')
    result = run([vanish, deny])
    assert 'hook 1（vanish.sh）の結果を読み込めません' in result.stderr, result.stderr
    assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny'
    # 結果ファイルが在ることを確かめた後、jq が読む前に失われた回も、「解釈できない」にせず名前で知らせる（Issue `#3437`）。
    # 起動できない子を先頭に置き、番号と名前が、登録順ではなく起動した子のものになることも見る。
    actual_jq = shutil.which('jq')
    assert actual_jq, 'fixture に必要な jq が無い'
    lost = temp / 'lost-result'
    lost.mkdir()
    (lost / 'jq').write_bytes(('#!/usr/bin/env bash\nfor a in "$@"; do case "$a" in */1.out) rm -f "$a" ;; esac; done\nexec '
                               + shlex.quote(Path(actual_jq).as_posix()) + ' "$@"\n').encode('utf-8'))
    (lost / 'jq').chmod(0o700)
    result = run([temp / 'absent', deny, allow], extra={'PATH': str(lost) + os.pathsep + env['PATH']})
    assert 'hook 2（allow.sh）の結果を読み込めません' in result.stderr and '解釈できない' not in result.stderr, result.stderr
    assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny'
    # 見張りの停止（Issue `#3437`）。fork の直後の見張りは親の trap を持ち、そこへ TERM が届くと、親の後始末を実行して結果を
    # 消すか、TERM を捨てて制限時間いっぱい残る。回数に頼らず毎回その状態を作るため、BASH_ENV の DEBUG trap で見張りを留め、
    # 親が止めるのを待つ。inherited は親の trap を持つ回、ignored は TERM が捨てられる回、sleeper は sleep を起動した後・PID を
    # 書く前の回（残った sleep がホストの出力を握らない）。parent は見張りを留めず、親が待ちに入ったことだけを記録する。
    probe = temp / 'hold-timer.env'
    probe.write_bytes(r'''
probe_exit='' probe_term=''
trap() {
  case " $* " in *' EXIT '*) probe_exit="$1" ;; esac
  case " $* " in *' TERM '*) probe_term="$1" ;; esac
  builtin trap "$@"
}
probe_step() {
  [ ! -s "$PROBE_LOG" ] && [ "${#pids[@]}" -gt 0 ] || return 0
  case "$PROBE_TARGET:$BASH_SUBSHELL:$BASH_COMMAND" in
    inherited:1:*) builtin trap "$probe_exit" EXIT; builtin trap "$probe_term" TERM ;;
    ignored:1:*) builtin trap '' HUP INT TERM ;;
    sleeper:1:echo*) ;;
    parent:0:wait*) echo parent > "$PROBE_LOG"; return 0 ;;
    *) return 0 ;;
  esac
  echo "$PROBE_TARGET" > "$PROBE_LOG"
  while :; do sleep 0.05; done
}
set -T
builtin trap probe_step DEBUG
'''.encode('utf-8'))

    def after(name, ready, body):
        # ready が成り立ってから body へ進む（成り立たなくても 5 秒で進み、後の検査で赤にする）
        return stub(name, f'for _ in $(seq 100); do {ready} && break; sleep 0.05; done\n' + body)

    def run_probed(target, hook, **options):
        held = temp / f'held-{target}'
        start = time.monotonic()
        result = run([hook], extra={'BASH_ENV': probe.as_posix(), 'PROBE_TARGET': target, 'PROBE_LOG': held.as_posix(),
                                    **options.pop('extra', {})}, **options)
        assert held.exists() and held.read_text().strip() == target, f'{target}: 狙った時点に当たっていない'
        assert time.monotonic() - start < 8, f'{target}: 見張りを止めた後に、制限時間いっぱい待っている'
        assert result.returncode == 0, (target, result)
        return result

    late_deny = 'printf "%s\\n" ' + shlex.quote(json.dumps(decision('deny', '見張りの後の拒否')))
    timer_ready = '[ -s "$TMPDIR"/ff-bash-hooks.*/timer.pid ]'
    for target in ('inherited', 'ignored', 'sleeper'):
        result = run_probed(target, after('deny-while-held', '[ -s "$PROBE_LOG" ]', late_deny))
        assert not result.stderr and parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny', (target, result)
    # 普段の回は、見張りの sleep も残さない
    result = run([after('deny-after-start', timer_ready, late_deny)], settled=True)
    assert not result.stderr and parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny', result
    # 親だけが止められた回も、動いている hook・見張り・一時領域を残さない（bash 3.2 は、止めた hook を stderr に 1 行知らせることがある）。
    # 記録は wait の直前なので、wait に入り終えるまで少し置いてから止める
    area = temp / 'stopped-parent'
    area.mkdir()
    result = run_probed('parent', after('stop-parent', '[ -s "$PROBE_LOG" ] && ' + timer_ready, 'sleep 0.2\nkill -TERM "$PPID"\nexec sleep 60'),
                        extra={'TMPDIR': area.as_posix()}, settled=True)
    assert not result.stdout and not list(area.iterdir()), (result, list(area.iterdir()))
    # 入力は子ごとに別のファイルで渡す（Issue `#3315`。同じファイルを全員で読むと bash 3.2 の read が互いを待たせる）。
    # 所要ではなく、渡したファイルの別と中身で見る。写しは子を起動する前に子の数の 4 倍まとめて作り（余分は起動の前に消す）、1 本でも作れない回
    # （一時領域の空き不足など）は写しを残さず、共有のファイルで全員を調べる。
    seen = temp / 'seen'
    reader = ('import hashlib, os, sys; s = os.fstat(0); '
              'print(s.st_dev, s.st_ino, hashlib.sha256(sys.stdin.buffer.read()).hexdigest())')
    readers = [stub(f'reader{i}', f'ls "$TMPDIR"/ff-bash-hooks.*/ > {shlex.quote(seen.as_posix())}.ls.{i}\n'
                    + shlex.join([Path(sys.executable).as_posix(), '-c', reader])
                    + f' > {shlex.quote(seen.as_posix())}.{i}') for i in range(3)]
    sample = '{"s":"' + '"あ"\\n\t ' * 4096 + '"}'

    def received(files, copies, sample=sample):
        digest = hashlib.sha256(sample.encode('utf-8')).hexdigest()
        result = run([*readers, deny], sample)
        assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny', result
        rows = [Path(f'{seen}.{i}').read_text().split() for i in range(3)]
        assert [row[2] for row in rows] == [digest] * 3, '子に届いた入力が元と違う'
        assert not posix or len({tuple(row[:2]) for row in rows}) == files, rows
        for i in range(3):
            left = [n for n in Path(f'{seen}.ls.{i}').read_text().split() if n.endswith('.in')]
            assert len(left) == copies, f'子の起動時に残っている写しが {copies} 本でない: {left}'

    received(3, 4)
    received(1, 0, '{"s":"' + 'x' * 1000 + '"}')
    actual_mktemp = shutil.which('mktemp')
    assert actual_mktemp, 'fixture に必要な mktemp が無い'
    occupied = temp / 'occupied'
    occupied.mkdir()
    (occupied / 'mktemp').write_bytes(('#!/usr/bin/env bash\nd="$(' + shlex.quote(Path(actual_mktemp).as_posix())
                                       + ' "$@")" && mkdir "$d/0.in" "$d/1.in" && printf "%s\\n" "$d"\n').encode('utf-8'))
    (occupied / 'mktemp').chmod(0o700)
    saved_path = env['PATH']
    env['PATH'] = str(occupied) + os.pathsep + saved_path
    try:
        received(1, 2)
        # 途中で書けなくなった写し（空きの不足）を子へ渡さない。子の結果と一時ファイルの分の余分も、一度に作っている
        (occupied / 'mktemp').unlink()
        wanted = temp / 'tee-args'
        (occupied / 'tee').write_bytes(('#!/usr/bin/env bash\necho "$#" > ' + shlex.quote(wanted.as_posix())
                                        + '\nfor f in "$@"; do printf short > "$f"; done\nexit 1\n').encode('utf-8'))
        (occupied / 'tee').chmod(0o700)
        received(1, 0)
        assert wanted.read_text().strip() == '16', '写しを子の数の 4 倍まとめて作っていない'
    finally:
        env['PATH'] = saved_path
    # 拒否時だけ、前段も未実行である旨が理由文の先頭に1回付く（JSON 経路）。deny の理由（各 hook の
    # 停止文の 3 行で終わる）を最後に並べ、ask / allow の理由はその前に置く（Issue `#2712`）。
    note = ('この呼び出しは 1 つも実行されていません（同じ呼び出しの前段で作るつもりだった'
            'ファイル・書き込みも存在しません）。生成と、ガードに当たる反映は別の呼び出しに分けて'
            '再実行してください。')
    reason = parsed(run([deny, ask, deny2]))['hookSpecificOutput']['permissionDecisionReason']
    assert reason.splitlines() == [note, '確認', '拒否1', '拒否2'] and reason.count(note) == 1, reason
    blocked = stub('blocked', 'echo 止めた >&2\nexit 2')
    for hooks in ([blocked], [blocked, deny], [blocked, warning],
                  [blocked, stub('unparsable', 'echo invalid')]):
        result = run(hooks)
        assert result.returncode == 2 and result.stderr.splitlines()[-1] == note, result.stderr
        assert result.stderr.count(note) == 1 and note not in result.stdout, result.stderr
    for hooks in ([allow], [allow, ask], [ask], [warning], [silent], [stub('failure', 'exit 1')]):
        result = run(hooks)
        assert note not in result.stdout + result.stderr, (hooks, result.stdout, result.stderr)
    for body in ('echo invalid', 'echo null', 'echo "[]"', 'echo "{\\"unknown\\":true}"'):
        result = run([stub('invalid', body), deny])
        assert result.returncode == 0 and '除外' in result.stderr
        assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny'
    # 子の完了順でメッセージの順序が変わらず、他の子の exit にも巻き込まれない。
    delayed = stub('delayed', 'sleep 0.1\nprintf "%s" \'{"systemMessage":"遅い"}\'')
    assert parsed(run([delayed, warning]))['systemMessage'] == '遅い\n注意1'
    # 子へ umask を上書きせず、タイムアウトした1本だけを無視して拒否を届ける。
    mode = stub('mode', 'umask >&2')
    direct = subprocess.run([BASH, mode.as_posix()], capture_output=True, text=True)
    assert run([mode]).stderr == direct.stderr
    # CPU を回さず、打ち切られなければ枠を十分に超える 1 プロセス（PID を残してから exec する）。
    # busy-loop は並列実行で CPU を 1 コア占有し、打ち切られると孤児のまま回り続けた（Issue `#2603`）
    slow_pid = temp / 'slow.pid'
    slow = stub('slow', 'echo $$ > ' + shlex.quote(slow_pid.as_posix()) + '\nexec sleep 60')

    # 時間切れの知らせ（Issue `#3315`）。どのフックが・何秒で打ち切られ・操作がどう扱われたかを出す。
    def timed_out(number, name, seconds=10):
        return (f'ff-dev-toolkit: hook {number}（{name}.sh）は {seconds} 秒の制限時間内に完了しませんでした。'
                'このフックの検査は済んでいません。')

    notice = timed_out(1, 'slow')
    went_on = 'この時間切れでは操作を止めていません（続行）。同時に調べたほかのフックにも、停止の判定はありません。'
    asked = 'この時間切れでは操作を止めていませんが、同時に調べたほかのフックの判定で確認待ちです。'
    stopped = '操作は続行していません。同時に調べたほかの判定で止めました。'
    outcomes = (went_on, asked, stopped)

    def only(text, outcome):
        # 扱いの文は 1 つだけを 1 回だけ出す
        return [text.count(o) for o in outcomes] == [int(o == outcome) for o in outcomes]
    if posix:
        # 親（集約入口）が Python の timeout で SIGKILL される回も、グループごと止めて子を残さない。
        # SIGKILL では親の EXIT trap が走らず一時入力が残るので、末尾の残留検査と別の TMPDIR で回す。
        killed = temp / 'killed'
        killed.mkdir()
        env['TMPDIR'] = str(killed)
        start = time.monotonic()
        try:
            run([slow], ostype='linux-gnu', limit=2)
        except subprocess.TimeoutExpired:
            pass
        else:
            raise AssertionError('集約入口が 2 秒で打ち切られなかった')
        finally:
            env['TMPDIR'] = str(temp)
        # グループごと止められなければ、打ち切り後の回収が集約入口の 10 秒枠まで待つ
        assert time.monotonic() - start < 5, '打ち切った集約入口をプロセスグループごと止められていない'
        pid = int(slow_pid.read_text())
        deadline = time.monotonic() + 5
        while alive(pid) and time.monotonic() < deadline:
            time.sleep(0.05)
        assert not alive(pid), '打ち切った集約入口の子（slow.sh）が残っている'
    else:
        print('  ○ skip: killpg の無い Windows の Python のため、集約入口を打ち切った後に子が、終わった後に見張りの sleep が残らないことは未検査')
    start = time.monotonic()
    # 読めない子を先頭に置き、起動番号が登録順とずれても、名前は実際に起動した子のものになる。
    # 2 本が時間切れになっても、間の警告と拒否を失わない。
    slow2 = stub('slow2', 'exec sleep 60')
    leak = json.dumps({'hook_event_name': 'PreToolUse', 'tool_name': 'Bash',
                       'tool_input': {'command': 'echo SECRETISH'}})
    result = run([temp / 'absent', slow, warning, deny, slow2], leak, ostype='linux-gnu')
    assert 9 <= time.monotonic() - start < 14
    assert result.returncode == 0 and '時間内' in result.stderr
    notice2 = timed_out(4, 'slow2')
    assert result.stderr.count(notice) == 1 and result.stderr.count(notice2) == 1, result.stderr
    # 入力の中身と、フックの置き場所は知らせに出さない
    assert 'SECRETISH' not in result.stdout + result.stderr and temp.name not in result.stdout, result
    value = parsed(result)
    assert value['hookSpecificOutput']['permissionDecision'] == 'deny'
    assert value['systemMessage'] == '\n'.join(('注意1', notice, notice2, stopped)), value
    assert value['hookSpecificOutput']['additionalContext'] == '\n'.join((notice, notice2, stopped)), value
    assert value['hookSpecificOutput']['permissionDecisionReason'] == note + '\n拒否1'
    assert notice not in value['hookSpecificOutput']['permissionDecisionReason']
    # 出力が無い打ち切りでも、同じ文面を JSON へ載せる。拒否にはしない。
    # 扱いの文は最後の判定で決まる。確認待ち・書き換えの採用・書き換え後の再検査での拒否も、同じ 10 秒の枠で並べて見る。
    bash_payload = json.dumps({'hook_event_name': 'PreToolUse', 'tool_name': 'Bash',
                               'tool_input': {'command': 'printf original'}})
    first_only = '[ "${ff_bash_hooks_revalidated:-0}" != 1 ] || exit 0\n'
    slow_first = stub('slow-first', first_only + 'exec sleep 60')
    rewrite_first = stub('rewrite-first', first_only + 'printf "%s\\n" ' + shlex.quote(json.dumps({
        'hookSpecificOutput': {'hookEventName': 'PreToolUse', 'updatedInput': {'command': 'printf candidate'}}})))
    deny_later = stub('deny-later', '[ "${ff_bash_hooks_revalidated:-0}" = 1 ] || exit 0\n'
                      'printf "%s\\n" ' + shlex.quote(json.dumps(decision('deny', '再検査の拒否'))))
    start = time.monotonic()
    with ThreadPoolExecutor() as pool:
        result, ask_result, adopted, denied_later = pool.map(
            lambda hooks: run(hooks, bash_payload, ostype='linux-gnu'),
            ([slow], [slow, ask, warning], [slow_first, rewrite_first], [slow_first, rewrite_first, deny_later]))
    assert 9 <= time.monotonic() - start < 14
    assert result.returncode == 0 and result.stderr.count(notice) == 1
    assert parsed(result) == {
        'systemMessage': notice + '\n' + went_on,
        'hookSpecificOutput': {'hookEventName': 'PreToolUse', 'additionalContext': notice + '\n' + went_on},
    }
    assert note not in result.stdout and note not in result.stderr
    value = parsed(ask_result)
    assert value['hookSpecificOutput']['permissionDecision'] == 'ask', value
    assert value['systemMessage'] == '\n'.join(('注意1', notice, asked)), value
    assert value['hookSpecificOutput']['additionalContext'] == notice + '\n' + asked, value
    value = parsed(adopted)
    assert value['hookSpecificOutput']['updatedInput']['command'] == 'printf candidate', value
    assert timed_out(1, 'slow-first') in value['systemMessage'] and only(value['systemMessage'], went_on), value
    assert only(value['hookSpecificOutput']['additionalContext'], went_on), value
    value = parsed(denied_later)
    assert value['hookSpecificOutput']['permissionDecision'] == 'deny', value
    assert '再検査の拒否' in value['hookSpecificOutput']['permissionDecisionReason'], value
    assert only(value['systemMessage'], stopped) and only(value['hookSpecificOutput']['additionalContext'], stopped), value
    # 再検査の拒否を読む前に失った回は、書き換えを採用しない（Issue `#3437`。失った結果は、検査が欠けた回として数える）。
    result = run([rewrite_first, deny_later], bash_payload, extra={'PATH': str(lost) + os.pathsep + env['PATH']})
    assert result.returncode == 2 and not result.stdout, result
    assert 'hook 2（deny-later.sh）の結果を読み込めません' in result.stderr, result
    # 制限時間は、その OS で実際に使った値を出す。25 秒を待たないよう、その値の sleep だけを 1 秒に縮める。
    actual_sleep = shutil.which('sleep')
    assert actual_sleep, 'fixture に必要な sleep が無い'
    short = temp / 'short-sleep'
    short.mkdir()
    (short / 'sleep').write_bytes(('#!/usr/bin/env bash\n[ "$1" != 25 ] || set -- 1\nexec '
                                   + shlex.quote(Path(actual_sleep).as_posix()) + ' "$@"\n').encode('utf-8'))
    (short / 'sleep').chmod(0o700)
    saved_path = env['PATH']
    env['PATH'] = str(short) + os.pathsep + saved_path
    try:
        result = run([slow], ostype='msys')
    finally:
        env['PATH'] = saved_path
    assert parsed(result)['systemMessage'] == timed_out(1, 'slow', 25) + '\n' + went_on, result
    # 終了コード 2 と打ち切りが重なる回: JSON へは重ねず、stderr の診断行と未実行注記だけ。
    start = time.monotonic()
    result = run([slow, blocked, warning], ostype='linux-gnu')
    assert 9 <= time.monotonic() - start < 14
    assert result.returncode == 2
    assert result.stderr.count(notice) == 1
    assert notice not in result.stdout
    assert only(result.stderr, stopped) and result.stderr.splitlines()[-2:] == [stopped, note], result.stderr
    assert result.stderr.count(note) == 1
    # 解釈できる出力が 0 件の経路（2 か所目の emit_timeout_only）でも JSON へ載せる。
    start = time.monotonic()
    result = run([slow, stub('invalid', 'echo invalid')], ostype='linux-gnu')
    assert 9 <= time.monotonic() - start < 14
    assert result.returncode == 0
    assert '除外' in result.stderr and result.stderr.count(notice) == 1
    assert parsed(result) == {
        'systemMessage': notice + '\n' + went_on,
        'hookSpecificOutput': {'hookEventName': 'PreToolUse', 'additionalContext': notice + '\n' + went_on},
    }
    # 書き換え拒否（解釈不能 updatedInput）でも時間切れの知らせを JSON へ載せる（reject_rewrite）。
    bad_rw = output('bad-rw', {'hookSpecificOutput': {
        'hookEventName': 'PreToolUse', 'updatedInput': {'command': ''}}})
    start = time.monotonic()
    result = run([slow, bad_rw], ostype='linux-gnu')
    assert 9 <= time.monotonic() - start < 14
    assert result.returncode == 0
    assert result.stderr.count(notice) == 1
    value = parsed(result)
    assert value['hookSpecificOutput']['permissionDecision'] == 'deny'
    assert '解釈できない' in value['hookSpecificOutput']['permissionDecisionReason']
    # 集約入口自身の拒否も、注記を先頭に・停止文の 3 行を末尾に置く（Issue `#2712`）
    rw_lines = value['hookSpecificOutput']['permissionDecisionReason'].splitlines()
    assert rw_lines[0] == note and rw_lines[-3:] == [
        '止めた層: ガード',
        '止めた規則: hook-rewrite-rejected（hooks/run-bash-hooks.sh）— 入力の書き換えを全ガードの再検査つきで採用できない',
        '次の一手: ガードの指摘どおりにコマンドを書き直して再実行する（書き換えに頼らない）'], rw_lines
    assert value['systemMessage'] == notice + '\n' + stopped
    assert value['hookSpecificOutput']['additionalContext'] == notice + '\n' + stopped
    # 競合する書き換え×打ち切りも同じ契約（reject_rewrite の別呼び出し）。
    rw_a = output('rw-a', {'hookSpecificOutput': {
        'hookEventName': 'PreToolUse', 'updatedInput': {'command': 'echo a'}}})
    rw_b = output('rw-b', {'hookSpecificOutput': {
        'hookEventName': 'PreToolUse', 'updatedInput': {'command': 'echo b'}}})
    start = time.monotonic()
    result = run([slow, rw_a, rw_b], ostype='linux-gnu',
                 payload=json.dumps({'hook_event_name': 'PreToolUse', 'tool_name': 'Bash',
                                     'tool_input': {'command': 'echo x'}}))
    assert 9 <= time.monotonic() - start < 14
    assert result.returncode == 0
    assert result.stderr.count(notice) == 1
    value = parsed(result)
    assert value['hookSpecificOutput']['permissionDecision'] == 'deny'
    assert '競合する入力書き換え' in value['hookSpecificOutput']['permissionDecisionReason']
    assert value['systemMessage'] == notice + '\n' + stopped
    assert value['hookSpecificOutput']['additionalContext'] == notice + '\n' + stopped
    # 書き換えの再検査が完了しない場合に、元の入力にも候補にも進まない。
    payload = json.dumps({'hook_event_name': 'PreToolUse', 'tool_name': 'Bash',
                          'tool_input': {'command': 'printf original'}})
    rewrite = stub('rewrite-once', '[ "${ff_bash_hooks_revalidated:-0}" != 1 ] || exit 0\n'
                   'printf "%s\\n" ' + shlex.quote(json.dumps({'hookSpecificOutput': {
                       'hookEventName': 'PreToolUse', 'updatedInput': {'command': 'printf candidate'}}})))
    result = run([rewrite, silent], payload)
    assert result.returncode == 0 and not result.stderr, result
    assert parsed(result)['hookSpecificOutput']['updatedInput']['command'] == 'printf candidate'
    for name, body, diagnostic in (
        ('error', 'exit 7', '終了コード 7'),
        ('invalid', 'printf "invalid\\n"', 'hook 出力を除外'),
        ('timeout', 'exec sleep 60', timed_out(2, 'timeout-on-recheck')),
    ):
        passes_once = stub(name + '-on-recheck',
                           '[ "${ff_bash_hooks_revalidated:-0}" = 1 ] || exit 0\n' + body)
        result = run([rewrite, passes_once], payload, ostype='linux-gnu')
        assert result.returncode == 2 and not result.stdout, result
        assert diagnostic in result.stderr and '書き換え後の再検査が失敗' in result.stderr, result
        assert result.stderr.splitlines()[-1] == note and result.stderr.count(note) == 1, result
        assert went_on not in result.stderr, result
    result = run([rewrite, temp / 'absent'], payload)
    assert result.returncode == 2 and not result.stdout, result
    assert '読み込めません' in result.stderr and '書き換え後の再検査が失敗' in result.stderr, result
    # 再検査結果を読む処理の失敗と、全ガードが無音で完了した場合を区別する。
    actual_cat = shutil.which('cat')
    assert actual_cat, 'fixture に必要な cat が無い'
    unreadable = temp / 'unreadable-result'
    unreadable.mkdir()
    cat_fixture = unreadable / 'cat'
    cat_fixture.write_bytes(('#!/usr/bin/env bash\n'
                             'case "${1##*/}" in rechecked.json) exit 1 ;; esac\n'
                             'exec ' + shlex.quote(Path(actual_cat).as_posix()) + ' "$@"\n').encode('utf-8'))
    cat_fixture.chmod(0o700)
    old_path = env['PATH']
    env['PATH'] = str(unreadable) + os.pathsep + old_path
    try:
        result = run([rewrite, silent], payload)
    finally:
        env['PATH'] = old_path
    assert result.returncode == 0, result
    decision_output = parsed(result)['hookSpecificOutput']
    assert decision_output['permissionDecision'] == 'deny' and 'updatedInput' not in decision_output, result
    assert '再検査結果を読み込めません' in decision_output['permissionDecisionReason'], result
    # Windows の Git Bash（MSYS / Cygwin）では子の枠が 25 秒（Issue `#2377`）。12 秒かかる子も打ち切らない
    late = stub('late', 'sleep 12\nprintf "%s" \'{"systemMessage":"遅い子"}\'')
    start = time.monotonic()
    result = run([late, warning], ostype='msys', limit=40)
    assert 11 <= time.monotonic() - start < 25
    assert result.returncode == 0 and '時間内' not in result.stderr
    assert parsed(result)['systemMessage'] == '遅い子\n注意1'
    assert not list(temp.glob('ff-bash-hooks.*')), '一時入力が残っている'

    payload = {'hook_event_name': 'PreToolUse', 'tool_name': 'Bash',
               'cwd': str(temp), 'tool_input': {'command': 'git status --short'}}
    result = run(args[2:], json.dumps(payload))
    assert result.returncode == 0 and result.stdout == '', result.stderr
    # 実際の静的検出器を通して、入力されたコマンドは実行せず deny されることを見る。
    payload['tool_input']['command'] = 'npm test | tail -20; echo "EXIT=$?"'
    result = run(args[2:], json.dumps(payload))
    assert result.returncode == 0, result.stderr
    assert parsed(result)['hookSpecificOutput']['permissionDecision'] == 'deny'
    real_lines = parsed(result)['hookSpecificOutput']['permissionDecisionReason'].splitlines()
    assert real_lines[0] == note and real_lines[-3].startswith('止めた層: ガード'), real_lines
    assert real_lines[-2].startswith('止めた規則: exit-code-misread（tests/lib/exit-code-guard.sh）— '), real_lines
    assert real_lines[-1].startswith('次の一手: '), real_lines
    payload['tool_input']['command'] = 'gh api repos/o/r/issues/1/sub_issues -f sub_issue_id=123'
    result = run(args[2:], json.dumps(payload))
    assert result.returncode == 0, result.stderr
    sub_out = parsed(result)
    assert 'systemMessage' in sub_out and 'permissionDecision' not in sub_out.get('hookSpecificOutput', {}), sub_out
    # 引用符・日本語・タブ・\・改行（CRLF と行の継続）の多い 64 KB の入力も、判定まで届く（Issue `#3315`。直す前は bash 3.2 で
    # 40 秒を超え、集約入口に検査の途中で打ち切られていた）。違反は本文の後ろに引用符を挟んで置き、全文を調べないと
    # 当たらない形にする。混んだマシンの実時間で揺れないよう、上限は CPU 時間（ulimit -t）で切る。上限が
    # 効かないと、遅いまま判定まで届いた回も通ってしまう。効くことを先に確かめ、POSIX では効かなければ赤にする。
    dense = '"あ"\'b\'\\n\\"c\\"\t  \\\\ "d"  \'e\'\r\n続き \\\n'
    filler = dense * (64 * 1024 // len(dense.encode('utf-8')))
    # 値の付いた属性だけが並び、glob 文字の無い HTML。`-` → `=` → glob 文字の並びを探す判定が遅くなる形
    attrs = '<div class="card" data-x=\'1\'> text &amp; more</div>\n'
    attrs *= 64 * 1024 // len(attrs) + 1
    # background-cwd は linked worktree のあるリポジトリで、先頭が相対パスの cd のコマンドだけを止める（tail を先頭に置く）
    trees = temp / 'trees'
    for a in (['init', '-q', str(trees)],
              ['-C', str(trees), '-c', 'user.name=t', '-c', 'user.email=t@example.invalid', 'commit', '-q', '--allow-empty', '-m', 'i'],
              ['-C', str(trees), 'worktree', 'add', '-q', str(temp / 'linked')]):
        subprocess.run(['git', *a], check=True, capture_output=True, env=env)
    cpu_limit = 6
    long_cases = [
        ('guard-exit-code', filler, 'g\'it\' add -A; "git" com"mit" -m x', 'git-write-chain（'),
        ('guard-exit-code', filler, 'npm\trun   verify > log 2>&1; echo done', 'exit-code-misread（'),
        ('guard-credential-output', filler, 'cat ".np"mrc', '認証設定の表示ガード: 既知の認証設定'),
        ('guard-zsh-glob', filler, 'echo =====', 'zsh の未引用の = 始まりの語'),
        ('guard-zsh-glob', attrs, 'echo =====', 'zsh の未引用の = 始まりの語'),
        ('guard-background-cwd', filler, 'cd sub', 'Bash の cwd・拒否'),
    ]
    shells = {os.path.realpath(b): b for b in (BASH, '/bin/bash') if os.path.exists(b)}
    cap = f'ulimit -t {cpu_limit} && [ "$(ulimit -t)" = {cpu_limit} ]'
    capped = {b: subprocess.run([b, '-c', cap], capture_output=True).returncode == 0 for b in shells.values()}
    assert all(capped.values()) or not posix, f'CPU 時間の上限を設定できない: {capped}'

    def judged_long(case):
        shell, (name, body, tail, needle) = case
        payload = json.dumps({'hook_event_name': 'PreToolUse', 'tool_name': 'Bash', 'cwd': str(trees),
                              'tool_input': {'command': (tail + '\n' if tail == 'cd sub' else '')
                                             + "cat > f <<'HTML'\n" + body + 'HTML\n' + tail}},
                             ensure_ascii=False)
        assert len(payload.encode('utf-8')) > 64 * 1024, '長い入力になっていない'
        proc = subprocess.Popen([shell, '-c', (cap + ' || exit 97; ' if capped[shell] else '') + 'exec "$0" "$1"', shell,
                                 (root / 'hooks' / (name + '.sh')).as_posix()],
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                encoding='utf-8', errors='replace', cwd=trees, start_new_session=posix,
                                env={**env, 'FF_EXIT_CODE_GUARD_GATES': 'npm run verify', 'SHELL': '/bin/zsh'})
        try:
            stdout, stderr = proc.communicate(payload, timeout=180)
        except subprocess.TimeoutExpired:
            stop(proc)
            stdout, stderr = proc.communicate()
        assert proc.returncode == 0 and '"deny"' in stdout and needle in stdout, (
            f'64 KB の入力を CPU 時間 {cpu_limit} 秒以内に判定できない: {shell} {name} / {tail!r} '
            f'rc={proc.returncode} {stdout[:200]!r} {stderr[:200]!r}')
        return 1

    # 1 件目の失敗で残りを始めない（遅い版に戻った回は、1 件が上限の実時間いっぱいまで掛かる）。
    def count_all(fn, cases):
        with ThreadPoolExecutor(3) as pool:
            futures = [pool.submit(fn, c) for c in cases]
            try:
                return sum(f.result() for f in futures)
            except BaseException:
                for f in futures:
                    f.cancel()
                raise

    done = count_all(judged_long, [(b, c) for b in shells.values() for c in long_cases])
    assert shells and done == len(shells) * 6, done

    # 全フックが使う CR の除去（ff_drop_cr）は、CR だけを消し、ほかの文字と noglob の設定を変えない。
    dropped = 0
    for b in shells.values():
        for text in ('', '\r', 'a\r\nb\r\n', '\r\r*\r ? [a]\r', ' \ta\\\r"b\'`\r\n\n', '日本\r語\r', '変更なし *\n'):
            for opt in ('set -f', 'set +f'):
                got = subprocess.run([b, '-c', '. "$0"; ' + opt + '; v="$1"; ff_drop_cr v; printf "%s|%s" "$v" "$-"',
                                      (root / 'hooks/asdd-hook-gate.sh').as_posix(), text], capture_output=True, env=env)
                value, _, flags = got.stdout.decode().rpartition('|')
                assert got.returncode == 0 and value == text.replace('\r', '') and ('f' in flags) == (opt == 'set -f'), (
                    b, opt, text, got.stdout, got.stderr[:200])
                dropped += 1
    assert dropped == len(shells) * 14, dropped

    # 登録済みのほかのフックも、CRLF か属性の多い 64 KB の入力で時間切れにならない。上の 6 件は判定の中身まで見るが、
    # ここは終わることだけを見る（どのガードの候補にも当たる 1 つのコマンドを渡す）。gh は失敗する代役を使う。
    fake_bin = temp / 'fake-bin'
    fake_bin.mkdir()
    (fake_bin / 'gh').write_text('#!/bin/sh\nexit 1\n', encoding='utf-8')
    (fake_bin / 'gh').chmod(0o755)
    tails = ('git add a\ngit commit -m x\ngh pr create --title t --body-file=b.md\ngh pr merge 5 --squash\n'
             'gh issue create --title t --label bug\ngit checkout -- a\necho $?\n')
    bash_hooks = []
    for group in config['hooks']['PreToolUse']:
        if 'Bash' in group['matcher'].split('|'):
            for hook in group['hooks']:
                words = shlex.split(hook['command'].replace('${CLAUDE_PLUGIN_ROOT}', root.as_posix()))
                bash_hooks += [w for w in words if w.endswith('.sh') and Path(w) != runner]

    def finishes_long(case):
        shell, script, body = case
        payload = json.dumps({'hook_event_name': 'PreToolUse', 'tool_name': 'Bash', 'cwd': str(trees), 'session_id': 'long',
                              'tool_input': {'command': "cat > f <<'HTML'\r\n" + body + 'HTML\r\n' + tails}},
                             ensure_ascii=False)
        proc = subprocess.Popen([shell, '-c', (cap + ' || exit 97; ' if capped[shell] else '') + 'exec "$0" "$1"', shell, script],
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                encoding='utf-8', errors='replace', cwd=trees, start_new_session=posix,
                                env={**env, 'SHELL': '/bin/zsh', 'FF_DEV_TOOLKIT_STATE_DIR': str(temp / 'state'),
                                     'PATH': str(fake_bin) + os.pathsep + env['PATH']})
        try:
            _, stderr = proc.communicate(payload, timeout=180)
        except subprocess.TimeoutExpired:
            stop(proc)
            _, stderr = proc.communicate()
        assert proc.returncode in (0, 2), (
            f'64 KB の入力を CPU 時間 {cpu_limit} 秒以内に調べ終えない: {shell} {Path(script).name} rc={proc.returncode} {stderr[:200]!r}')
        return 1

    crlf = attrs.replace('\n', '\r\n')
    long_all = [(b, s, body) for b in shells.values() for s in bash_hooks for body in (crlf, attrs)]
    done = count_all(finishes_long, long_all)
    assert len(bash_hooks) >= len(expected) and crlf.count('\r\n') > 500 and done == len(long_all), (len(bash_hooks), done)
    # 実登録を再検査へ全部通しても、単純な候補は通常の権限判定まで届く。
    env['CLAUDECODE'] = '1'
    env['CLAUDE_PROJECT_DIR'] = temp.as_posix()
    payload['tool_input']['command'] = 'printf left | tail -1 && printf right'
    result = run(args[2:], json.dumps(payload))
    assert result.returncode == 0, result.stderr
    value = parsed(result)['hookSpecificOutput']
    assert value.get('updatedInput') and not value.get('permissionDecision'), value
print('✅ bash-hook-batch: 登録・大入力・拒否優先・全警告・未実行注記・時間切れの名前と制限時間と扱い・子失敗・子ごとの入力・実ガード検証・長い入力の判定・CR の除去・全フックの長い入力 passed')
sys.exit(0 if all(capped.values()) else 3)
PY
# 3 は「全部通ったが CPU 時間の上限だけ効かない」。skip 行は静的な照合が読めるようシェルで出す（heredoc の中は照合の対象外）。
if [ "$rc" -eq 3 ]; then
  echo '  ○ skip: ulimit -t が効かないため、長い入力の CPU 時間の上限は未検査（判定の内容だけを見る）'
  rc=0
fi
exit "$rc"
