"""Exercise a build-fix-regress loop through the installed command interface."""
import json
import os
import pathlib
import subprocess
import tempfile

cli = pathlib.Path(__file__).resolve().parents[1] / 'sentrybash.sh'
def run(*args):
    return subprocess.run([cli, *args], text=True, capture_output=True, timeout=20)

with tempfile.TemporaryDirectory() as tmp:
    root = pathlib.Path(tmp) / 'machine'
    state = pathlib.Path(tmp) / 'state'
    kernel = root / 'proc/sys/kernel/randomize_va_space'
    kernel.parent.mkdir(parents=True)
    def record(value, category='kernel'):
        kernel.write_text(value+'\n')
        r = run('audit', '--brief', '--record', '--state-dir', state,
                '--root', root, '--category', category)
        assert r.returncode in (0, 2) and 'Audit recorded:' in r.stderr, r.stderr
        return (state/'audit.last').read_text().strip(), r.stdout
    bad, brief = record('0')
    assert 'MEDIUM SB-KERN-003' in brief and 'Next:' in brief
    good, _ = record('2')
    old_report = run('report','--audit',bad,'--state-dir',state,'--json')
    assert old_report.returncode == 0
    assert next(row for row in json.loads(old_report.stdout)['checks'] if row['id']=='SB-KERN-003')['status']=='FAIL'
    def compare(a,b):
        return run('compare', a, b, '--fail-on-regression', '--state-dir',state)
    r = compare(bad,'latest')
    assert r.returncode == 0 and '1 fixed' in r.stdout,r
    r = compare(good,bad)
    assert r.returncode == 1 and '1 newly failing' in r.stdout,r
    serialized = run('compare', good, bad, '--state-dir', state, '--json', '--fail-on-regression')
    summary = json.loads(serialized.stdout)
    assert serialized.returncode == 1 and summary['newly_failing'] == 1
    assert summary['changes'] == [dict(id='SB-KERN-003', **{'from': 'PASS', 'to': 'FAIL'})]
    packet = pathlib.Path(tmp) / 'change-review'
    assert run('evidence',packet,'--audit',good,'--before',bad,'--state-dir',state).returncode == 0
    assert run('verify-evidence',packet).returncode == 0
    assert json.loads((packet/'changes.json').read_text())['fixed'] == 1
    assert json.loads((packet/'before.json').read_text()) == json.loads(old_report.stdout)
    (packet/'before.json').unlink()
    assert run('verify-evidence',packet).returncode == 2
    assert compare(good,good).returncode == 0
    other,_ = record('2','accounts')
    assert compare(good,other).returncode == 2
print('PASS: brief priorities, before/after records, scope compatibility and regression gate')

with tempfile.TemporaryDirectory() as tmp:
    import shutil
    base = pathlib.Path(tmp)
    root = base/'host';root.mkdir()
    state = base/'state'
    packet = base/'handoff'
    result = run('audit','--category','accounts','--root',root,'--brief','--record','--state-dir',state)
    assert 'Audit recorded:' in result.stderr
    keys = []
    if shutil.which('ssh-keygen'):
        key = base/'signer'
        subprocess.run(['ssh-keygen','-q','-t','ed25519','-N','','-f',key],check=True)
        keys = ['--sign-key',key]
    result = run('evidence',packet,'--state-dir',state,*keys)
    assert result.returncode == 0,result.stderr
    assert run('evidence',packet,'--state-dir',state).returncode == 2
    subprocess.run(['sha256sum','-c','SHA256SUMS'],cwd=packet,check=True)
    assert run('verify-evidence',packet).returncode == 0
    if keys:
        allowed = base/'allowed_signers'
        allowed.write_text('operator '+(base/'signer.pub').read_text())
        result = subprocess.run(['ssh-keygen','-Y','verify','-f',allowed,'-I','operator','-n','sentrybash-evidence','-s',packet/'SHA256SUMS.sig'],input=(packet/'SHA256SUMS').read_bytes(),capture_output=True)
        assert result.returncode == 0,result.stderr
        args = ('verify-evidence',packet,'--allowed-signers',allowed,'--identity')
        assert run(*args,'operator').returncode == 0
        assert run(*args,'unknown').returncode == 2
    (packet/'report.html').write_text('edited')
    assert run('verify-evidence',packet).returncode == 2
    assert subprocess.run(['sha256sum','-c','SHA256SUMS'],cwd=packet,capture_output=True).returncode != 0
print('PASS: portable evidence, immutable destination, checksums and optional signature')

summary = run('list','--categories')
counts = dict(line.split() for line in summary.stdout.splitlines())
assert counts['mounts'] == '15'
assert sum(map(int,counts.values())) == len(run('list').stdout.splitlines())
assert len(run('list','--categories','--search','SB-CRED-001').stdout.splitlines()) == 1
found = run('list', '--category', 'credentials', '--search', 'SB-CRED-001', '--severity', 'HIGH')
assert found.returncode == 0 and len(found.stdout.splitlines()) == 1
assert 'SB-CRED-001' in found.stdout
assert run('list', '--search', '*').returncode == 2
assert run('list', '--severity', 'urgent').returncode == 2
print('PASS: combined catalogue filters, case folding, literal search and bad input')

with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    root = base / 'host'
    root.mkdir()
    state = base / 'state'
    args = ['audit', '--brief', '--category', 'accounts', '--record',
            '--root', root, '--state-dir', state]
    assert 'Audit recorded:' in run(*args).stderr
    previous = (state / 'audit.last').read_bytes()
    shim = base / 'sync'
    shim.write_text('#!/bin/sh\ncase "$2" in */status.tsv) exit 1;; esac\nexec /usr/bin/sync "$@"\n')
    shim.chmod(0o755)
    failed = subprocess.run([cli, *args], capture_output=True, text=True,
                            env=dict(os.environ, PATH=str(base) + ':' + os.environ['PATH']))
    assert failed.returncode == 2 and 'Cannot persist audit evidence' in failed.stderr
    assert (state / 'audit.last').read_bytes() == previous
    assert len(list((state / 'audits').iterdir())) == 1
print('PASS: interrupted recording preserves the previous visible audit and latest pointer')

with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    state = base / 'state'
    def select(ids):
        return run('audit', '--only', ids, '--root', base, '--state-dir', state, '--record', '--brief')
    first = 'SB-KERN-003'
    second = 'SB-ACCT-001'
    assert '2 checks' in select(first + ',' + second).stdout
    before = (state / 'audit.last').read_text().strip()
    assert '2 checks' in select(second + ',' + first + ',' + first).stdout
    assert run('compare', before, 'latest', '--state-dir', state).returncode == 0
    assert '(1 check)' in select(first).stdout
    assert run('compare', before, 'latest', '--state-dir', state).returncode == 2
    previous = (state / 'audit.last').read_bytes()
    assert 'Unknown check ID' in select(first + ',SB-FOO-999').stderr
    assert (state / 'audit.last').read_bytes() == previous
print('PASS: targeted audits, order-independent scopes and unknown ID rejection')
