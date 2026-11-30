import json
import os
import pathlib
import subprocess
import tempfile
import time
ROOT=pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as temp:
    base=pathlib.Path(temp);root=base/'host';root.mkdir()
    paths=['etc/passwd','etc/shadow','etc/apt/apt.conf.d/20auto-upgrades','etc/systemd/journald.conf','proc/sys/kernel/randomize_va_space']
    for name in paths:
        path=root/name;path.parent.mkdir(parents=True,exist_ok=True);os.mkfifo(path)
    r=subprocess.run(['bash',str(ROOT/'sentrybash.sh'),'audit','--root',str(root),'--json'],capture_output=True,text=True,timeout=5)
    assert r.returncode==2,r.stderr
    data=json.loads(r.stdout)
    assert len(data['checks'])==158
    for check in data['checks']:
        if check['id'] in ('SB-ACCT-001','SB-ACCT-002','SB-KERN-003','SB-PATCH-001'):
            assert check['status']=='UNKNOWN',check
    # All SSH checks share one bounded effective-config probe.
    fake=base/'bin';fake.mkdir();sshd=fake/'sshd'
    sshd.write_text('#!/bin/sh\nsleep 20\n');sshd.chmod(0o755)
    env=os.environ.copy();env['PATH']=str(fake)+':'+env['PATH']
    started=time.monotonic()
    r=subprocess.run(['bash',str(ROOT/'sentrybash.sh'),'audit','--category','ssh','--json'],capture_output=True,text=True,timeout=9,env=env)
    elapsed=time.monotonic()-started
    assert r.returncode==2 and elapsed<8,(elapsed,r.stderr)
    assert len(json.loads(r.stdout)['checks'])==15
    assert all(row['status']=='UNKNOWN' for row in json.loads(r.stdout)['checks'])
print('PASS: FIFO evidence does not block, unexpected path types rejected, SSH probes bounded and cached')
