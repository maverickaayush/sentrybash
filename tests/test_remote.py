"""Remote transport and local comparison without contacting a host."""
import json
import os
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    fake_bin = base / "bin"
    fake_bin.mkdir()
    ssh = fake_bin / "ssh"
    ssh.write_text('''#!/usr/bin/env bash
set -euo pipefail
printf '%s\\n' "$@" > "$SSH_ARGS"
bash -c "${*: -1}"
''')
    ssh.chmod(0o755)
    env = dict(os.environ, PATH=f"{fake_bin}:{os.environ['PATH']}", SSH_ARGS=str(base / "args"))
    reports = base / "new" / "reports"

    def run(*args):
        return subprocess.run([ROOT / "sentrybash.sh", *map(str, args)],
                              text=True, capture_output=True, timeout=60, env=env)

    args = ("remote", "audit", "user@localhost", "--output", reports,
            "--only", "SB-KERN-003")
    first = run(*args)
    assert first.returncode == 0, first.stderr
    saved = json.loads((reports / (reports / "latest").read_text().strip()).read_text())
    assert saved["profile"] == "server" and saved["root"] == "/"
    assert [x["id"] for x in saved["checks"]] == ["SB-KERN-003"]
    assert "StrictHostKeyChecking=yes" in (base / "args").read_text()
    assert "user@localhost" in (base / "args").read_text()
    second = run(*args)
    assert second.returncode == 0 and "No finding status changes" in second.stdout, second.stderr
    sample = run("remote", "sample", "user@localhost", "--output", base / "samples")
    assert sample.returncode == 0 and "Saved" in sample.stdout, sample.stderr
    assert len(list((base / "samples").glob("sample-*.txt"))) == 1
    trial = run("remote", "trial", "user@localhost", "--output", base / "trial",
                "--duration-seconds", "2", "--interval-seconds", "1")
    assert trial.returncode == 0 and "samples=" in trial.stdout, trial.stderr
    assert len(list((base / "trial").glob("trial-*/trial-summary.txt"))) == 1
    assert run(*args, "--profile", "lab").returncode == 2
    assert run("remote", "audit", "-evil@localhost", "--output", base / "bad").returncode == 2
    assert run("remote", "audit", "user@localhost", "--output", base / "bad",
               "--only", "SB-SSH-001;touch /tmp/x").returncode == 2
    assert run(*args, "--control-path", base / "missing.sock").returncode == 2

    inventory = base / "hosts"
    inventory.write_text("# two hosts\nweb user@localhost\nlab user@localhost 2222\n")
    fleet = run("fleet", "audit", inventory, "--output", base / "fleet",
                "--only", "SB-KERN-003")
    assert fleet.returncode == 0 and "Audited 2 host(s)" in fleet.stdout, fleet.stderr
    for label in ("web", "lab"):
        assert (base / "fleet" / label / "latest").is_file()
    aggregate = json.loads((base / "fleet" / "summary.json").read_text())
    assert aggregate["host_count"] == 2
    assert [x["host"] for x in aggregate["hosts"]] == ["web", "lab"]
    assert [x["port"] for x in aggregate["hosts"]] == [22, 2222]
    parallel = run("fleet", "audit", inventory, "--output", base / "parallel",
                   "--only", "SB-KERN-003", "--parallel", "2")
    assert parallel.returncode == 0 and "Audited 2 host(s)" in parallel.stdout, parallel.stderr
    assert "BatchMode=yes" in (base / "args").read_text()
    assert run("fleet", "audit", inventory, "--output", base / "invalid",
               "--parallel", "11").returncode == 2
print("PASS: password-capable SSH transport, host-key enforcement, local snapshots and fleet inventory")
