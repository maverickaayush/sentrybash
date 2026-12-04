"""Browser reports escape remote evidence and show fleet score changes."""
import json
import pathlib
import re
import subprocess
import tempfile

source = pathlib.Path(__file__).resolve().parents[1] / "lib/interactive.sh"
with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    audit = base / "audit.json"
    audit.write_text(json.dumps({"score": 50, "unknown_count": 0, "checks": [
        {"id": "SB-TEST-001", "title": "<script>bad</script>", "severity": "high",
         "status": "FAIL", "observed": "<img src=x onerror=alert(1)>"}]}))
    html = base / "audit.html"
    result = subprocess.run(["bash", "-e", "-c",
                             'source "$1"; interactive_render_remote_html "$2" "$3" audit "vm<script>"',
                             "_", str(source), str(audit), str(html)],
                            input="n\n", text=True, capture_output=True)
    assert result.returncode == 0, result.stderr
    rendered = html.read_text()
    assert "<script>" not in rendered and "&lt;script&gt;" in rendered
    assert "<img src=x" not in rendered and "&lt;img" in rendered
    before = base / "before.json"
    after = base / "after.json"
    before.write_text(json.dumps({"hosts": [{"host": "vm", "score": 0, "failed": 1, "unknown": 0}],
                                  "host_count": 1}))
    after.write_text(json.dumps({"hosts": [{"host": "vm", "score": 100, "failed": 0, "unknown": 0}],
                                 "host_count": 1}))
    comparison = base / "comparison.html"
    result = subprocess.run(["bash", "-e", "-c",
                             'source "$1"; interactive_render_fleet_comparison "$2" "$3" "$4"',
                             "_", str(source), str(before), str(after), str(comparison)],
                            input="n\n", text=True, capture_output=True)
    assert result.returncode == 0 and "0 → 100" in comparison.read_text(), result.stderr
print("PASS: remote HTML escaping and browser comparison report")

with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    name = "audit-20261204T000000Z-Abcd1234.json"
    (base / "latest").write_text(name + "\n")
    (base / name).write_text(json.dumps({"checks": [
        {"id": "SB-MNT-003", "title": "/dev/shm noexec", "status": "FAIL",
         "observed": "noexec missing", "expected": "noexec", "remediation": "Review the mount"},
        {"id": "SB-PERM-069", "title": "nftables.conf mode", "status": "FAIL",
         "observed": "mode 755", "expected": "mode 644", "remediation": "Restrict permissions"}]}))
    root = pathlib.Path(__file__).resolve().parents[1]
    result = subprocess.run(["bash", "-e", "-c",
                             'BASE_DIR=$1; source "$1/lib/core.sh"; source "$1/lib/interactive.sh"; '
                             'interactive_choose_remote_fix "$2"; printf "selected=%s\\n" "$INTERACTIVE_FIX_ID"',
                             "_", str(root), str(base)], input="1\n2\n", text=True,
                            capture_output=True)
    assert result.returncode == 0, result.stderr
    assert re.search(r"SB-MNT-003\s+MANUAL", result.stdout), result.stdout
    assert re.search(r"SB-PERM-069\s+AUTO", result.stdout)
    assert "This finding needs manual review" in result.stdout
    assert "selected=SB-PERM-069" in result.stdout
print("PASS: remote fix chooser distinguishes automatic and manual findings")
