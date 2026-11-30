import json
import os
import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
def run(*args,env=None):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True,env=env)
with tempfile.TemporaryDirectory() as temp:
    base=pathlib.Path(temp);root=base/'host';root.mkdir()
    (root/'etc').mkdir();passwd=root/'etc/passwd';passwd.write_text('initial')
    state=base/'state';config=base/'config';config.mkdir(mode=0o700)
    conf=config/'alerts.conf'
    fake=base/'bin';fake.mkdir();calls=base/'calls.jsonl'
    # Fake curl reads private config/payload and writes a local capture. It never connects.
    curl=fake/'curl'
    curl.write_text('''#!/usr/bin/env python3
import json,os,pathlib,sys
args=sys.argv[1:]
config=pathlib.Path(args[args.index('--config')+1]).read_text()
payload=json.loads(pathlib.Path(args[args.index('--data-binary')+1][1:]).read_text())
with open(os.environ['CAPTURE'],'a') as f: f.write(json.dumps({'config':config,'payload':payload,'argv':args})+'\\n')
print('200',end='')
''');curl.chmod(0o755)
    env=os.environ.copy();env['PATH']=str(fake)+':'+env['PATH'];env['CAPTURE']=str(calls)
    opts=['--root',str(root),'--state-dir',str(state),'--config-dir',str(config)]
    assert run('watch','once',*opts,env=env).returncode==2
    assert not state.exists()
    assert run('baseline','create','--root',str(root),'--state-dir',str(state)).returncode==0
    assert run('watch','once',*opts,env=env).returncode==0
    assert not calls.exists()
    secret='PRIVATE_TEST_TOKEN'
    for channel in ('webhook','slack','discord','telegram'):
        conf.write_text(f'enabled=yes\nchannel={channel}\nurl=https://example.invalid/{secret}\ntelegram_token=12345:PRIVATE_TEST_TOKEN\ntelegram_chat_id=-100123\n')
        conf.chmod(0o600)
        r=run('watch','test-alert',*opts,env=env)
        assert r.returncode==0,(r.stdout,r.stderr)
        assert secret not in r.stdout+r.stderr
        payload=json.loads(calls.read_text().splitlines()[-1])
        assert secret not in json.dumps(payload['payload'])
        assert secret not in json.dumps(payload['argv'])
        assert payload['argv'][0]=='--disable' and '--globoff' in payload['argv']
        assert ('content' if channel=='discord' else 'text') in payload['payload']
        if channel=='telegram': assert payload['payload']['chat_id']=='-100123'
    count=len(calls.read_text().splitlines())
    assert run('watch','test-alert',*opts,env=env).returncode==0
    assert len(calls.read_text().splitlines())==count, 'duplicate not suppressed'
    conf.write_text(f'enabled=yes\nchannel=webhook\nurl=https://example.invalid/{secret}\nminimum_severity=high\n');conf.chmod(0o600)
    assert run('watch','test-alert',*opts,env=env).returncode==0
    assert len(calls.read_text().splitlines())==count, 'severity filter ignored'
    passwd.write_text('changed')
    r=run('watch','once',*opts,env=env)
    assert r.returncode==0 and 'CHANGED /etc/passwd' in r.stdout,(r.stdout,r.stderr)
    assert len(calls.read_text().splitlines())==count+1
    assert secret not in (state/'events.jsonl').read_text()
    assert run('events','verify','--state-dir',str(state)).returncode==0
    assert not list(state.glob('alert-payload.*')) and not list(state.glob('alert-config.*'))
    conf.chmod(0o644)
    assert run('watch','test-alert',*opts,env=env).returncode==2
print('PASS: offline watch, network disabled by default, fake alert transports, deduplication, severity filtering, token redaction')

# Mail is also tested locally; delivery failures must not record a successful dedup timestamp.
with tempfile.TemporaryDirectory() as temp:
    base=pathlib.Path(temp);config=base/'config';config.mkdir(mode=0o700)
    state=base/'state';fake=base/'bin';fake.mkdir();capture=base/'mail.json'
    mail=fake/'mail'
    mail.write_text("#!/usr/bin/env python3\nimport json,os,sys\nopen(os.environ['CAPTURE'],'w').write(json.dumps({'args':sys.argv[1:],'body':sys.stdin.read()}))\n")
    mail.chmod(0o755)
    conf=config/'alerts.conf';conf.write_text('enabled=yes\nchannel=email\nemail=test@example.invalid\n');conf.chmod(0o600)
    env=os.environ.copy();env['PATH']=str(fake)+':'+env['PATH'];env['CAPTURE']=str(capture)
    opts=['--state-dir',str(state),'--config-dir',str(config)]
    r=run('watch','test-alert',*opts,env=env)
    assert r.returncode==0,(r.stdout,r.stderr)
    assert json.loads(capture.read_text())['body']=='SentryBash test alert\n'
    # Failed HTTPS must leave no private transport files or dedup-success marker.
    conf.write_text('enabled=yes\nchannel=webhook\nurl=https://example.invalid/PRIVATE_TEST_TOKEN\n')
    curl=fake/'curl';curl.write_text('#!/bin/sh\necho PRIVATE_TEST_TOKEN >&2\nexit 28\n');curl.chmod(0o755)
    prior=set((state/'alerts').iterdir())
    r=run('watch','test-alert',*opts,env=env)
    assert r.returncode==2 and 'PRIVATE_TEST_TOKEN' not in r.stdout+r.stderr
    assert set((state/'alerts').iterdir())==prior
    assert not list(state.glob('alert-transport.*'))
print('PASS: fake email transport, failed HTTPS redaction, transport cleanup and retry eligibility')
