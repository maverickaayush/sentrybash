import os
import pathlib
import signal
import subprocess
import tempfile
import time
ROOT=pathlib.Path(__file__).resolve().parents[1]
PRELUDE='''set -Eeuo pipefail; umask 077
source "$1/lib/core.sh"; source "$1/lib/state.sh"; source "$1/lib/transaction.sh"
SB_ROOT=$2; SB_STATE=$3
'''
def cli(*args):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True)
with tempfile.TemporaryDirectory() as temp:
    base=pathlib.Path(temp);root=base/'host';root.mkdir(mode=0o700)
    a=root/'a';b=root/'b';a.write_text('original a');b.write_text('original b')
    state=base/'state'
    # Kill after two mutations and recover from the recorded inverse on a new run.
    ready=base/'ready'
    script=PRELUDE+'''transaction_begin
transaction_apply_file "$2/a" 'changed a' 1
transaction_apply_file "$2/b" 'changed b' 2
printf ready > "$4"
while :; do sleep 1; done
'''
    child=subprocess.Popen(['bash','-c',script,'_',str(ROOT),str(root),str(state),str(ready)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
    try:
        deadline=time.monotonic()+10
        while not ready.exists() and time.monotonic()<deadline:
            assert child.poll() is None,'child exited before ready'
            time.sleep(0.02)
        assert ready.exists()
        os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=5)
        assert a.read_text()=='changed a' and b.read_text()=='changed b'
        # Preflight conflict in b must prevent restoring a as well.
        b.write_text('external b')
        r=cli('undo','--last','--state-dir',str(state))
        assert r.returncode==2 and a.read_text()=='changed a'
        b.write_text('changed b')
        r=cli('undo','--last','--state-dir',str(state))
        assert r.returncode==0,(r.stdout,r.stderr)
        assert a.read_text()=='original a' and b.read_text()=='original b'
    finally:
        if child.poll() is None: os.killpg(child.pid,signal.SIGKILL);child.wait()
    # An incomplete commit is not reported as success on implicit exit.
    script=PRELUDE+'''transaction_begin
transaction_apply_file "$2/a" 'uncommitted' 1
'''
    r=subprocess.run(['bash','-c',script,'_',str(ROOT),str(root),str(state)],capture_output=True,text=True)
    assert r.returncode==2 and a.read_text()=='original a',(r.stdout,r.stderr)
    # Repeated writes are deliberately rejected and rolled back, not mis-journaled.
    script=PRELUDE+'''transaction_begin
transaction_apply_file "$2/a" 'first' 1
transaction_apply_file "$2/a" 'second' 2
transaction_commit
'''
    r=subprocess.run(['bash','-c',script,'_',str(ROOT),str(root),str(state)],capture_output=True,text=True)
    assert r.returncode==2 and a.read_text()=='original a',(r.stdout,r.stderr)
print('PASS: SIGKILL recovery, two-file preflight conflict safety, implicit-exit rollback, duplicate-target refusal')
