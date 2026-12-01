"""Fixture checks never modify host security settings."""
import json
import pathlib
import subprocess
import tempfile
import shutil

ROOT = pathlib.Path(__file__).resolve().parents[1]

def run(root, *args):
    return subprocess.run(['bash', str(root / 'sentrybash.sh'), *args], capture_output=True, text=True)

with tempfile.TemporaryDirectory(prefix='sentrybash tests ') as temp:
    root = pathlib.Path(temp)
    shutil.copy(ROOT / 'sentrybash.sh', root)
    for directory in ('lib', 'report', 'profiles', 'monitor'):
        shutil.copytree(ROOT / directory, root / directory)
    checks = root / 'checks.d' / 'accounts'
    checks.mkdir(parents=True)
    def fixture(name, severity, status):
        (checks / (name + '.sh')).write_text(f'''id={name}
title='quote " and backslash \\ and newline
with tab\tand escape\033'
category=accounts
severity={severity}
expected=yes
why=reason
remediation=manual
breaks=none
audit() {{ {status.lower()} 'fixture'; }}
''')
    fixture('SB-TEST-001', 'high', 'PASS')
    fixture('SB-TEST-002', 'low', 'FAIL')
    before = {str(p.relative_to(root)): (p.read_bytes(), p.stat().st_mode, p.stat().st_mtime_ns) for p in root.rglob('*') if p.is_file()}
    r = run(root, 'audit', '--json')
    after = {str(p.relative_to(root)): (p.read_bytes(), p.stat().st_mode, p.stat().st_mtime_ns) for p in root.rglob('*') if p.is_file()}
    assert before == after, 'Audit modified its installation'
    assert r.returncode == 0, r.stderr
    data = json.loads(r.stdout)
    assert data['score'] == 83 and len(data['checks']) == 2, data
    assert '\x1b' in data['checks'][0]['title']
    assert run(root, 'audit', '--fail-under', '84').returncode == 1
    assert run(root, 'audit', '--fail-under', '83').returncode == 0
    assert json.loads(run(root, 'audit', '--profile', 'lab', '--json').stdout)['score'] == 75
    assert '\x1b' not in run(root, 'audit').stdout
    for args in [('audit', '--fail-under', '-1'), ('audit', '--fail-under', '101'),
                 ('audit', '--fail-under', '08'), ('audit', '--profile', '../x'),
                 ('audit', '--profile'), ('doctor', 'extra'), ('harden', '--bad'), ('explain', 'missing')]:
        assert run(root, *args).returncode == 2, args
    assert run(root, 'explain', 'SB-TEST-001').returncode == 0
    assert 'Usage' not in run(root, 'audit', '--help').stderr
    assert run(root, 'audit', '--help').returncode == 0
    for command in ('audit','review','evidence','watch','waive','harden'):
        help_text = run(root, command, '--help')
        assert help_text.returncode == 0 and command in help_text.stdout
        assert run(root,'help',command).stdout == help_text.stdout
    assert run(root,'help','missing').returncode == 2
    fixture('SB-TEST-003', 'medium', 'UNKNOWN')
    r = run(root, 'audit', '--json')
    assert r.returncode == 2
    assert json.loads(r.stdout)['unknown_count'] == 1
    assert json.loads(r.stdout)['score'] == 55

# Exercise real file-policy logic with isolated permissions and missing evidence.
with tempfile.TemporaryDirectory() as temp:
    path = pathlib.Path(temp) / 'a b;echo bad'
    path.write_text('fixture')
    path.chmod(0o666)
    script = 'source "$1/lib/core.sh"; file_policy "$2" 644; printf "%s" "$status"'
    r = subprocess.run(['bash', '-c', script, '_', str(ROOT), str(path)], capture_output=True, text=True, check=True)
    assert r.stdout == 'FAIL'
    r = subprocess.run(['bash', '-c', script, '_', str(ROOT), str(path) + '.missing'], capture_output=True, text=True, check=True)
    assert r.stdout == 'UNKNOWN'

r = run(ROOT, 'audit', '--json')
assert r.returncode in (0, 2), r.stderr
assert len(json.loads(r.stdout)['checks']) == 158
assert run(ROOT, 'doctor').returncode == 0
print('PASS: syntax, fixtures, JSON escaping, scoring, gates, invalid arguments, file evidence, live read-only audit')
