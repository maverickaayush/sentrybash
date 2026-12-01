"""Exercise an operations-team review using two real packet exports."""
import hashlib
import json
import pathlib
import subprocess
import tempfile

CLI = pathlib.Path(__file__).resolve().parents[1] / 'sentrybash.sh'

def run(*args, expected=0):
    result = subprocess.run([CLI, *args], text=True, capture_output=True, timeout=30)
    assert result.returncode == expected, (args, result)
    return result.stdout

with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    key = base / 'key'
    subprocess.run(['ssh-keygen','-q','-t','ed25519','-N','','-f',key], check=True)
    trust = base / 'allowed'
    trust.write_text('team ' + (base/'key.pub').read_text())
    identity = ['--allowed-signers', trust, '--identity', 'team']
    packets = {}
    host_trust = base / 'host_signers'
    for host, first in [('web', '2'), ('worker','0')]:
        root = base / host
        state = base / (host+'-state')
        ctl = root / 'proc/sys/kernel/randomize_va_space'
        ctl.parent.mkdir(parents=True)
        options = ['--root',root,'--only','SB-KERN-003','--record','--state-dir',state]
        ctl.write_text(first+'\n')
        run('audit',*options)
        before = (state/'audit.last').read_text().strip()
        ctl.write_text('0\n')
        run('audit',*options)
        packet = base / (host+' packet')
        local_key = base / (host+'-key')
        subprocess.run(['ssh-keygen','-q','-t','ed25519','-N','','-f',local_key],check=True)
        with host_trust.open('a') as f:
            f.write(host+' '+(base/(host+'-key.pub')).read_text())
        with trust.open('a') as f:
            f.write('team '+(base/(host+'-key.pub')).read_text())
        run('evidence',packet,'--state-dir',state,'--before',before,'--sign-key',local_key)
        packets[host] = packet
    hosts = ['--host','web',packets['web'],'--host','worker',packets['worker']]
    result = json.loads(run('review',*hosts,*identity,'--json','--fail-on-regression',expected=1))
    by_host = ['--allowed-signers',host_trust,'--host-identities']
    assert json.loads(run('review',*hosts,*by_host,'--json'))['verification'] == 'host'
    assert run('review','--host','web',packets['worker'],*by_host,expected=2) == ''
    assert run('review',*hosts,*by_host,'--identity','team',expected=2) == ''
    policy = base/'rollout.policy'
    policy.write_bytes(b'  # kernel selection\r\n SB-KERN-003 # observed on each host\r\nSB-KERN-003')
    assert json.loads(run('review',*hosts,'--policy',policy,'--json'))['hosts'] == result['hosts']
    check = json.loads(run('audit','--policy',policy,'--root',root,'--json'))
    assert [r['id'] for r in check['checks']] == ['SB-KERN-003']
    policy.write_text('SB-KERN-003\nSB-ACCT-001')
    mismatch = subprocess.run([CLI,'review',*hosts,'--policy',policy],text=True,capture_output=True)
    assert mismatch.returncode == 2 and mismatch.stdout == ''
    assert 'web (missing: SB-ACCT-001' in mismatch.stderr and 'worker (missing: SB-ACCT-001' in mismatch.stderr
    policy.write_text('SB-NOTREAL-999\n')
    assert run('audit','--policy',policy,'--root',root,expected=2) == ''
    for invalid in ('# empty\n','SB-KERN-003 SB-ACCT-001','touch file'):
        policy.write_text(invalid)
        assert run('audit','--policy',policy,expected=2) == ''
    assert result['verified_identity'] == 'team'
    assert result['gate']['decision']=='hold' and result['gate']['violations']==[{'host':'web','reason':'regression'}]
    assert all(h['coverage']==100 for h in result['hosts'])
    assert json.loads(run('review',*hosts,'--min-coverage','100','--json'))['gate']['decision']=='pass'
    assert [h['regressions'] for h in result['hosts']] == [1,0]
    assert result['hosts'][0]['regression_details'] == [{'id':'SB-KERN-003','from':'PASS','to':'FAIL'}]
    markdown = run('review',*hosts,'--markdown','--fail-on-regression',expected=1)
    assert '## Regressions' in markdown and 'PASS → FAIL' in markdown and '`web`' in markdown
    assert result['failing_controls'] == [{'id':'SB-KERN-003','hosts':['web','worker']}]
    assert 'SB-KERN-003  2  web, worker' in run('review',*hosts)
    assert run('review',*hosts,'--identity','unknown','--allowed-signers',trust,expected=2) == ''
    assert run('review',*hosts,'--host','web',packets['worker'],expected=2) == ''
    assert run('review',*hosts,'--host','copy',packets['web'],expected=2) == ''
    plain = base / 'plain'
    run('evidence',plain,'--state-dir',state)
    assert json.loads(run('review','--host','older',plain,'--json'))['hosts'][0]['regressions'] is None
    assert run('review','--host','older',plain,'--fail-on-regression',expected=2) == ''
    directory = base / 'release'
    directory.mkdir()
    for host, packet in packets.items():
        (directory/host).symlink_to(packet, target_is_directory=True)
    inventory = base / 'hosts'
    inventory.write_bytes(b'# staging\r\nworker\r\nweb')
    cohort = ['--inventory',inventory,'--packets',directory,'--require-same-scope','--max-age-hours','1']
    assert json.loads(run('review',*cohort,'--json'))['hosts'] == result['hosts']
    inventory.write_text('worker\nmissing\n')
    assert run('review',*cohort,expected=2) == ''
    inventory.write_text('../web\n')
    assert run('review',*cohort,expected=2) == ''
    run('audit','--only','SB-ACCT-001','--record','--root',root,'--state-dir',state,expected=2)
    different = base / 'different'
    run('evidence',different,'--state-dir',state)
    assert run('review',*hosts,'--host','different',different,'--require-same-scope',expected=2) == ''
    incomplete = json.loads(run('review','--host','unknown',different,'--min-coverage','1','--json',expected=1))
    assert incomplete['hosts'][0]['coverage']==0
    assert incomplete['gate']['violations']==[{'host':'unknown','reason':'insufficient_coverage'}]
    (plain/'audit-id.txt').write_text('audit-20000101T000000Z-abcdefgh\n')
    names = ('audit-id.txt','report.html','report.json')
    (plain/'SHA256SUMS').write_text(''.join(
        hashlib.sha256((plain/name).read_bytes()).hexdigest()+'  '+name+'\n' for name in names))
    assert run('review','--host','old',plain,'--max-age-hours','1',expected=2) == ''
    (packets['worker']/'report.json').write_text('{}')
    assert run('review',*hosts,'--json',expected=2) == ''
print('PASS: signed multi-host review, shared findings, release gate and invalid packet rejection')
