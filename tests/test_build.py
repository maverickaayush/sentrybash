import hashlib
import json
import os
import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]

def run(entry,*args):
    return subprocess.run(['bash',str(entry),*args],capture_output=True,text=True)
with tempfile.TemporaryDirectory() as temp:
    base=pathlib.Path(temp)
    out=base/'artifacts'
    subprocess.run(['python3',str(ROOT/'packaging/build.py'),str(out)],check=True,capture_output=True)
    entry=out/'sentrybash';first=entry.read_bytes()
    subprocess.run(['python3',str(ROOT/'packaging/build.py'),str(out)],check=True,capture_output=True)
    assert entry.read_bytes()==first
    entry.write_bytes(b'old executable')
    with entry.open('rb') as old:
        subprocess.run(['python3',str(ROOT/'packaging/build.py'),str(out)],check=True,capture_output=True)
        assert old.read()==b'old executable' and entry.read_bytes()==first
    assert (out/'SHA256SUMS').read_text().split()[0]==hashlib.sha256(first).hexdigest()
    root=base/'host';root.mkdir(mode=0o700)
    kernel=root/'proc/sys/kernel/randomize_va_space';kernel.parent.mkdir(parents=True);kernel.write_text('0\n')
    dropin=root/'etc/sysctl.d/60-sentrybash-aslr.conf';dropin.parent.mkdir(parents=True);dropin.parent.chmod(0o755)
    args=['audit','--root',str(root),'--json']
    modular=run(ROOT/'sentrybash.sh',*args);bundled=run(entry,*args)
    assert modular.returncode==bundled.returncode==2
    assert json.loads(modular.stdout)==json.loads(bundled.stdout)
    assert len(json.loads(bundled.stdout)['checks'])==158
    assert run(entry,'explain','SB-SSH-004').stdout==run(ROOT/'sentrybash.sh','explain','SB-SSH-004').stdout
    assert run(entry,'doctor','--expected-sha256',hashlib.sha256(first).hexdigest()).returncode==0
    # Demonstrate deployment outside the source tree and transaction support.
    deployed=base/'standalone';deployed.write_bytes(first)
    state=base/'state'
    r=run(deployed,'harden','--yes','--root',str(root),'--state-dir',str(state))
    assert r.returncode==0,(r.stdout,r.stderr)
    assert dropin.exists()
    assert run(deployed,'undo','--last','--state-dir',str(state)).returncode==0
    assert not dropin.exists()
    sha=hashlib.sha256(first).hexdigest()
    deployed.write_bytes(first+b'\n# one byte changed\n')
    assert run(deployed,'doctor','--expected-sha256',sha).returncode==2
print('PASS: deterministic build, source/artifact parity, standalone deployment/transactions, checksum tamper detection')
