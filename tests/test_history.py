import hashlib
import json
import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
def run(*args):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True)
with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp)/'host';root.mkdir()
    state=pathlib.Path(temp)/'state'
    r=run('audit','--root',str(root),'--json','--state-dir',str(state))
    assert r.returncode==2 and not state.exists()
    r=run('audit','--root',str(root),'--json','--record','--state-dir',str(state))
    assert r.returncode==2,r.stderr
    recorded=run('report','--json','--state-dir',str(state))
    assert recorded.returncode==0,recorded.stderr
    assert json.loads(recorded.stdout)==json.loads(r.stdout)
    history=run('history','--audits','--state-dir',str(state))
    assert history.returncode==0 and 'profile=server' in history.stdout
    out=pathlib.Path(temp)/'evidence.html'
    assert run('report','--html',str(out),'--state-dir',str(state)).returncode==0
    assert '<!doctype html>' in out.read_text()
    assert len(list((state/'audits').glob('audit-*')))==1
    (state/'audit.last').write_text('../../escape\n')
    assert run('report','--json','--state-dir',str(state)).returncode==2
sha=hashlib.sha256((ROOT/'sentrybash.sh').read_bytes()).hexdigest()
assert run('doctor','--expected-sha256',sha).returncode==0
assert run('doctor','--expected-sha256','0'*64).returncode==2
print('PASS: opt-in audit history, latest JSON/HTML export, traversal refusal, supplied entry-point checksum')
