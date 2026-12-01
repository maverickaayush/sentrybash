import base64
import datetime
import json
import os
import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]

def run(*args):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True)
with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp)/'host';root.mkdir()
    config=pathlib.Path(temp)/'config'
    kernel=root/'proc/sys/kernel/randomize_va_space';kernel.parent.mkdir(parents=True);kernel.write_text('0\n')
    future=(datetime.datetime.now(datetime.timezone.utc)+datetime.timedelta(days=30)).date().isoformat()
    opts=['--config-dir',str(config)]
    reason='legacy "app"; $(touch BAD)\nsecond line'
    r=run('waive','SB-KERN-003','--reason',reason,'--until',future,*opts)
    assert r.returncode==0,(r.stdout,r.stderr)
    assert config.stat().st_mode&0o777==0o700
    entry=config/'waivers/SB-KERN-003'
    assert entry.stat().st_mode&0o777==0o600
    r=run('audit','--root',str(root),'--category','kernel','--json',*opts)
    assert r.returncode==2,r.stderr
    data=json.loads(r.stdout)
    check=next(c for c in data['checks'] if c['id']=='SB-KERN-003')
    assert check['status']=='WAIVED' and reason in check['observed']
    assert data['waived_count']==1
    only=['audit','--root',str(root),'--only','SB-KERN-003',*opts]
    waived=json.loads(run(*only,'--json').stdout)
    assert waived['coverage']==dict(observed=0,applicable=0,percent=None)
    assert waived['categories']['kernel']['score'] is None
    for output in ((),('--brief',),('--markdown',),('--html','-')):
        result=run(*only,*output)
        assert result.returncode==0 and 'unavailable' in result.stdout and 'null / 100' not in result.stdout
    assert 'NaN' in run(*only,'--prometheus','-').stdout
    assert 'active' in run('waive','list',*opts).stdout
    assert not (pathlib.Path.cwd()/'BAD').exists()
    # Waiving a passing finding must not hide that it passes.
    kernel.write_text('2\n')
    data=json.loads(run('audit','--root',str(root),'--category','kernel','--json',*opts).stdout)
    assert next(c for c in data['checks'] if c['id']=='SB-KERN-003')['status']=='PASS'
    kernel.write_text('0\n')
    expired='2000-01-01'
    expiry=int(datetime.datetime(2000,1,1,23,59,59,tzinfo=datetime.timezone.utc).timestamp())
    entry.write_text(f'{expired}\t{expiry}\t'+base64.b64encode(b'expired').decode()+'\n')
    data=json.loads(run('audit','--root',str(root),'--category','kernel','--json',*opts).stdout)
    assert next(c for c in data['checks'] if c['id']=='SB-KERN-003')['status']=='FAIL'
    assert 'expired' in run('waive','list',*opts).stdout
    assert run('waive','SB-KERN-003','--remove',*opts).returncode==0
    assert not entry.exists()
    for date in ('2027-02-30','tomorrow','2000-01-01'):
        assert run('waive','SB-KERN-003','--reason','why','--until',date,*opts).returncode==2
    assert run('waive','../../escape','--reason','why','--until',future,*opts).returncode==2
    assert run('waive','SB-NOPE-001','--reason','why','--until',future,*opts).returncode==2
    entry.symlink_to(kernel)
    r=run('audit','--root',str(root),'--category','kernel','--json',*opts)
    assert r.returncode==2 and 'regular file' in r.stderr
    entry.unlink()
    link=pathlib.Path(temp)/'linked';link.symlink_to(config)
    assert run('waive','list','--config-dir',str(link)).returncode==2
    config.chmod(0o777)
    assert run('waive','list',*opts).returncode==2
print('PASS: waiver lifecycle, UTC expiry, scoring, hostile reasons, private modes, symlink and permission refusal')
