"""Exercise an operations-team review using two real packet exports."""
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
        run('evidence',packet,'--state-dir',state,'--before',before,'--sign-key',key)
        packets[host] = packet
    hosts = ['--host','web',packets['web'],'--host','worker',packets['worker']]
    result = json.loads(run('review',*hosts,*identity,'--json','--fail-on-regression',expected=1))
    assert result['verified_identity'] == 'team'
    assert [h['regressions'] for h in result['hosts']] == [1,0]
    assert result['failing_controls'] == [{'id':'SB-KERN-003','hosts':['web','worker']}]
    assert 'SB-KERN-003  2  web, worker' in run('review',*hosts)
    assert run('review',*hosts,'--identity','unknown','--allowed-signers',trust,expected=2) == ''
    assert run('review',*hosts,'--host','web',packets['worker'],expected=2) == ''
    assert run('review',*hosts,'--host','copy',packets['web'],expected=2) == ''
    plain = base / 'plain'
    run('evidence',plain,'--state-dir',state)
    assert json.loads(run('review','--host','older',plain,'--json'))['hosts'][0]['regressions'] is None
    assert run('review','--host','older',plain,'--fail-on-regression',expected=2) == ''
    (packets['worker']/'report.json').write_text('{}')
    assert run('review',*hosts,'--json',expected=2) == ''
print('PASS: signed multi-host review, shared findings, release gate and invalid packet rejection')
