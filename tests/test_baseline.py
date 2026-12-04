import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
def run(*args):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True)
with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp)/'host';root.mkdir()
    etc=root/'etc';etc.mkdir()
    passwd=etc/'passwd';passwd.write_text('root:x:0:0::/:/bin/bash\n')
    state=pathlib.Path(temp)/'state'
    opts=['--root',str(root),'--state-dir',str(state)]
    assert run('drift',*opts).returncode==2
    r=run('baseline','create',*opts)
    assert r.returncode==0,(r.stdout,r.stderr)
    current=(state/'baseline.current').read_text()
    assert run('baseline','show',*opts).returncode==0
    assert run('drift',*opts).returncode==0
    passwd.write_text('root:x:0:0::/:/bin/bash\nnew:x:1234:1234::/:/bin/bash\n')
    r=run('drift',*opts)
    assert r.returncode==1 and 'CHANGED /etc/passwd' in r.stdout,(r.stdout,r.stderr)
    assert run('baseline','create',*opts).returncode==2
    assert (state/'baseline.current').read_text()==current
    assert run('baseline','create','--replace',*opts).returncode==0
    assert run('drift',*opts).returncode==0
    cron=etc/'cron.d';cron.mkdir()
    odd=cron/'a b;$(touch BAD)\njob';odd.write_text('schedule')
    r=run('drift',*opts)
    assert r.returncode==1 and 'ADDED /etc/cron.d/' in r.stdout
    assert '\njob' not in r.stdout
    assert run('baseline','create','--replace',*opts).returncode==0
    odd.unlink()
    r=run('drift',*opts)
    assert r.returncode==1 and 'CHANGED /etc/cron.d/' in r.stdout
    other=pathlib.Path(temp)/'other';other.mkdir()
    assert run('drift','--root',str(other),'--state-dir',str(state)).returncode==2
    # An inaccessible/escaped input must not overwrite the known baseline.
    passwd.unlink();passwd.symlink_to('/etc/passwd')
    before=(state/'baseline.current').read_text()
    r=run('baseline','create','--replace',*opts)
    assert r.returncode==2,(r.stdout,r.stderr)
    assert (state/'baseline.current').read_text()==before
print('PASS: baseline/drift lifecycle, explicit replacement, added/deleted/hostile paths, root binding, failed collection preserves baseline')

with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp)/'host'; root.mkdir()
    logs=root/'var/log'; logs.mkdir(parents=True)
    active=logs/'auth.log'; active.write_text('first live event')
    rotated=logs/'auth.log.1'; rotated.write_text('old log')
    state=pathlib.Path(temp)/'state'
    options=['--root',str(root),'--state-dir',str(state)]
    assert run('baseline','create',*options).returncode==0
    active.write_text('new normal login event')
    assert run('drift',*options).returncode==0
    rotated.write_text('changed log')
    result=run('drift',*options)
    assert result.returncode==1 and '/var/log/auth.log.1' in result.stdout
print('PASS: rotated authentication logs participate in baseline drift')
