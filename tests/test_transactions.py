import hashlib
import os
import pathlib
import re
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]

def run(*args):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True)
def setup(temp):
    root=pathlib.Path(temp)/'host';root.mkdir(mode=0o700)
    runtime=root/'proc/sys/kernel/randomize_va_space';runtime.parent.mkdir(parents=True);runtime.write_text('0\n')
    dropin=root/'etc/sysctl.d/60-sentrybash-aslr.conf';dropin.parent.mkdir(parents=True);dropin.parent.chmod(0o755)
    state=pathlib.Path(temp)/'state'
    return root,runtime,dropin,state

with tempfile.TemporaryDirectory() as temp:
    root,runtime,dropin,state=setup(temp)
    opts=['--root',str(root),'--state-dir',str(state),'--only','SB-KERN-003']
    r=run('harden','--dry-run',*opts)
    assert r.returncode==0,(r.stdout,r.stderr)
    assert '+kernel.randomize_va_space = 2' in r.stdout
    assert not state.exists() and not dropin.exists()
    assert run('harden','--only','SB-NOPE-001',*opts[:4]).returncode==2
    r=run('harden','--yes',*opts)
    assert r.returncode==0,(r.stdout,r.stderr)
    assert dropin.read_text()=='kernel.randomize_va_space = 2\n'
    assert runtime.read_text()=='0\n'
    assert dropin.stat().st_mode&0o777==0o644
    assert 'committed' in run('history','--state-dir',str(state)).stdout
    tx=(state/'last').read_text().strip()
    assert re.fullmatch(r'tx-\d{8}T\d{6}Z-[A-Za-z0-9]{8}',tx)
    assert run('harden','--yes',*opts).returncode==0
    assert len(list((state/'transactions').glob('tx-*')))==1
    # Conflicting outside edits must survive an attempted undo.
    dropin.write_text('external edit\n')
    r=run('undo',tx,'--state-dir',str(state))
    assert r.returncode==2 and 'conflict' in r.stderr,(r.stdout,r.stderr)
    assert dropin.read_text()=='external edit\n'
    dropin.write_text('kernel.randomize_va_space = 2\n')
    r=run('undo','--last','--state-dir',str(state))
    assert r.returncode==0,(r.stdout,r.stderr)
    assert not dropin.exists()
    assert 'reverted' in run('history','--state-dir',str(state)).stdout
    assert run('undo',tx,'--state-dir',str(state)).returncode==0
    assert run('undo','../../escape','--state-dir',str(state)).returncode==2

with tempfile.TemporaryDirectory() as temp:
    root,runtime,dropin,state=setup(temp)
    dropin.write_text('# original\nkernel.randomize_va_space = 0\n')
    dropin.chmod(0o640)
    original=dropin.read_bytes();before=dropin.stat()
    opts=['--root',str(root),'--state-dir',str(state)]
    r=run('harden','--yes',*opts)
    assert r.returncode==0,(r.stdout,r.stderr)
    assert dropin.stat().st_mode&0o777==0o640
    r=run('undo','--last','--state-dir',str(state))
    assert r.returncode==0,(r.stdout,r.stderr)
    assert dropin.read_bytes()==original
    assert dropin.stat().st_mode==before.st_mode
    assert dropin.stat().st_mtime_ns==before.st_mtime_ns
    # A symlinked drop-in must never reach its target.
    dropin.unlink();outside=pathlib.Path(temp)/'outside';outside.write_text('keep')
    dropin.symlink_to(outside)
    r=run('harden','--yes',*opts)
    assert r.returncode==2
    assert outside.read_text()=='keep'

# Exercise interruption after one successful write: EXIT rolls it back.
with tempfile.TemporaryDirectory() as temp:
    root=pathlib.Path(temp)/'host';root.mkdir(mode=0o700)
    target=root/'file';target.write_text('before\n');target.chmod(0o600)
    state=pathlib.Path(temp)/'state'
    script='''set -Eeuo pipefail; umask 077
source "$1/lib/core.sh"; source "$1/lib/state.sh"; source "$1/lib/transaction.sh"
SB_ROOT=$2; SB_STATE=$3
transaction_begin
transaction_apply_file "$2/file" $'after\n' 1
exit 42
'''
    r=subprocess.run(['bash','-c',script,'_',str(ROOT),str(root),str(state)],capture_output=True,text=True)
    assert r.returncode==42,(r.stdout,r.stderr)
    assert target.read_text()=='before\n'
    tx=(state/'last').read_text().strip()
    assert (state/'transactions'/tx/'state').read_text().strip()=='reverted'

print('PASS: dry-run, commit/history, created/existing file undo, metadata preservation, conflicts, symlinks, interrupted rollback')
