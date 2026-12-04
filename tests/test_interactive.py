"""The terminal entry point shows the guided menu and exits cleanly."""
import pathlib
import shutil
import subprocess
import os
import tempfile
import time

if shutil.which("script"):
    root = pathlib.Path(__file__).resolve().parents[1]
    proc = subprocess.run(["script", "-q", "-c", str(root / "sentrybash.sh"), "/dev/null"],
                          input="x\n0\n", text=True, capture_output=True, timeout=10)
    assert proc.returncode == 0, proc.stderr
    assert "Audit a machine over SSH" in proc.stdout
    assert "Disposable VM safety lab" in proc.stdout
    assert "Choose 0 through 7" in proc.stdout
    with tempfile.TemporaryDirectory() as tmp:
        bin_dir = pathlib.Path(tmp) / "bin"
        bin_dir.mkdir()
        fake_ssh = bin_dir / "ssh"
        fake_ssh.write_text('#!/usr/bin/env bash\nset -euo pipefail\n'
                            '[[ ${*: -1} != "test -x /usr/bin/sentrybash" ]] || exit 0\n'
                            'bash -c "${*: -1}"\n')
        fake_ssh.chmod(0o755)
        opener = bin_dir / "xdg-open"
        opener.write_text('#!/bin/sh\nprintf "%s\\n" "$1" > "$OPENED_REPORT"\n')
        opener.chmod(0o755)
        output = pathlib.Path(tmp) / "reports"
        menu_input = f"2\nssh user@localhost\n\n{output}\nY\nY\n1\n0\n0\n"
        env = dict(os.environ, PATH=f"{bin_dir}:{os.environ['PATH']}", HOME=tmp,
                   DISPLAY=":0", OPENED_REPORT=str(pathlib.Path(tmp) / "opened"))
        guided = subprocess.run(["script", "-q", "-c", str(root / "sentrybash.sh"), "/dev/null"],
                                input=menu_input, text=True, capture_output=True,
                                timeout=60, env=env)
        assert guided.returncode == 0 and "Saved" in guided.stdout, guided.stdout
        assert "MANUAL" in guided.stdout and "AUTO" in guided.stdout
        assert guided.stdout.count("Choose an option:") >= 2
        assert (output / "latest").is_file()
        assert len(list(output.glob("audit-*.html"))) == 1
        fleet_input = f"4\n2\nuser@localhost\n\nssh -p 2222 user@localhost\n\n2\n{pathlib.Path(tmp) / 'fleet'}\nY\nY\n0\n0\n"
        fleet = subprocess.run(["script", "-q", "-c", str(root / "sentrybash.sh"), "/dev/null"],
                               input=fleet_input, text=True, capture_output=True,
                               timeout=60, env=env)
        assert fleet.returncode == 0 and "Audited 2 host(s)" in fleet.stdout, fleet.stdout
        assert (pathlib.Path(tmp) / "fleet" / "summary.json").is_file()
        assert (pathlib.Path(tmp) / "fleet" / "summary.html").is_file()
        json_report = pathlib.Path(tmp) / "audit.json"
        reports = subprocess.run(["script", "-q", "-c", str(root / "sentrybash.sh"), "/dev/null"],
                                 input=f"1\n3\n\nY\n1\n4\n{json_report}\n1\n6\n5\n0\n", text=True,
                                 capture_output=True, timeout=90, env=env)
        html_reports = list(pathlib.Path(tmp).glob("sentrybash-audit-*.html"))
        assert reports.returncode == 0 and html_reports, reports.stdout
        assert "<html" in html_reports[0].read_text()
        assert json_report.is_file() and '"checks"' in json_report.read_text()
        assert "Audit recorded:" in reports.stdout and "profile=server score=" in reports.stdout
        for _ in range(20):
            if (pathlib.Path(tmp) / "opened").exists():
                break
            time.sleep(0.05)
        assert (pathlib.Path(tmp) / "opened").read_text().strip() == str(html_reports[0])
        advanced = subprocess.run(["script", "-q", "-c", str(root / "sentrybash.sh"), "/dev/null"],
                                  input="7\n1\n1\n0\n", text=True,
                                  capture_output=True, timeout=30, env=env)
        assert advanced.returncode == 0 and "accounts" in advanced.stdout, advanced.stdout
print("PASS: guided terminal menu and clean exit")
