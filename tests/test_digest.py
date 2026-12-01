import pathlib
import subprocess
import tempfile

CLI = pathlib.Path(__file__).resolve().parents[1] / 'sentrybash.sh'
with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    root = base / 'host'
    state = base / 'state'
    (root / 'etc').mkdir(parents=True)
    (root / 'etc/passwd').write_text('initial')
    args = ['--root', str(root), '--state-dir', str(state)]
    subprocess.run([CLI, 'baseline', 'create', *args], check=True, capture_output=True)
    subprocess.run([CLI, 'watch', 'once', *args], check=True, capture_output=True)
    (root / 'etc/passwd').write_text('changed')
    subprocess.run([CLI, 'watch', 'once', *args], check=True, capture_output=True)
    output = subprocess.run([CLI, 'digest', '--state-dir', str(state)], check=True, capture_output=True, text=True).stdout
    assert 'Runs: 2' in output and 'Anomalous runs: 1' in output, output
    report = base / 'digest.txt'
    subprocess.run([CLI, 'digest', '--state-dir', str(state), '--output', str(report)], check=True)
    assert report.read_text() == output
print('PASS: daily monitoring digest counts clean and anomalous observations')
