import json
import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
def run(*args):
    return subprocess.run(['bash',str(ROOT/'sentrybash.sh'),*args],capture_output=True,text=True)
with tempfile.TemporaryDirectory() as temp:
    state=pathlib.Path(temp)/'state'
    opts=['--state-dir',str(state)]
    messages=['first event','quotes " and \\ and newline\n\t<script>','$(touch BAD); harmless data']
    for message in messages:
        r=run('events','append',message,*opts)
        assert r.returncode==0,(r.stdout,r.stderr)
    r=run('events','verify',*opts)
    assert r.returncode==0 and 'Verified 3' in r.stdout,(r.stdout,r.stderr)
    log=state/'events.jsonl';anchor=state/'events.anchor'
    original=log.read_text();original_anchor=anchor.read_text()
    data=[json.loads(line) for line in original.splitlines()]
    assert [row['message'] for row in data]==messages
    assert log.stat().st_mode&0o777==0o600
    lines=original.splitlines(keepends=True)
    variants=[original.replace('first event','edited event'),''.join(lines[:-1]),''.join(lines[::-1]),''.join(lines[1:]),original[:-4], '']
    for variant in variants:
        log.write_text(variant)
        r=run('events','verify',*opts)
        assert r.returncode==2,(variant,r.stdout,r.stderr)
        assert run('events','append','must refuse',*opts).returncode==2
    log.write_text(original)
    anchor.write_text('corrupt\n')
    assert run('events','verify',*opts).returncode==2
    anchor.write_text(original_anchor)
    assert run('events','verify',*opts).returncode==0
    # Serialized concurrent appenders must form a single chain.
    children=[subprocess.Popen(['bash',str(ROOT/'sentrybash.sh'),'events','append',f'parallel {i}',*opts],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True) for i in range(6)]
    for p in children:
        stdout,stderr=p.communicate(timeout=20)
        assert p.returncode==0,(stdout,stderr)
    assert 'Verified 9' in run('events','verify',*opts).stdout
print('PASS: event chain, JSON messages, edits/deletion/reordering/truncation, anchored tail, concurrent appenders')
