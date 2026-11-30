import json
import pathlib
import subprocess
import tempfile
import time
ROOT=pathlib.Path(__file__).resolve().parents[1]
def run(*args):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True)
with tempfile.TemporaryDirectory() as temp:
    base=pathlib.Path(temp);state=base/'fresh-state'
    # Exercise simultaneous first creation, rather than an already-created store.
    children=[subprocess.Popen(['bash',str(ROOT/'sentrybash.sh'),'events','append',f'first-wave-{i}','--state-dir',str(state)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True) for i in range(12)]
    for p in children:
        out,err=p.communicate(timeout=25)
        assert p.returncode==0,(out,err)
    assert 'Verified 12' in run('events','verify','--state-dir',str(state)).stdout
    log=state/'events.jsonl'
    assert len({json.loads(line)['message'] for line in log.read_text().splitlines()})==12
    ready=base/'held'
    script='exec 9>"$1/.lock"; flock -x 9; printf ready > "$2"; sleep 2'
    holder=subprocess.Popen(['bash','-c',script,'_',str(state),str(ready)])
    try:
        deadline=time.monotonic()+5
        while not ready.exists() and time.monotonic()<deadline: time.sleep(0.01)
        assert ready.exists()
        start=time.monotonic()
        r=run('events','append','waited for lock','--state-dir',str(state))
        assert r.returncode==0,(r.stdout,r.stderr)
        assert time.monotonic()-start>0.5
    finally: holder.wait(timeout=5)
    before={p.name:(p.read_bytes(),p.stat().st_mtime_ns) for p in state.iterdir() if p.is_file()}
    assert run('events','verify','--state-dir',str(state)).returncode==0
    assert run('events','show','--state-dir',str(state)).returncode==0
    after={p.name:(p.read_bytes(),p.stat().st_mtime_ns) for p in state.iterdir() if p.is_file()}
    assert before==after,'verification changed state'
    state.chmod(0o777)
    r=run('events','append','unsafe','--state-dir',str(state))
    assert r.returncode==2 and log.read_bytes()==before['events.jsonl'][0]
print('PASS: concurrent first-store creation, unique serialized events, lock contention, read-only verification, unsafe state refusal')
