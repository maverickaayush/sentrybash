"""Guarded SSH changes require explicit preflight and a real SSH session."""
import pathlib
import subprocess

cli = pathlib.Path(__file__).resolve().parents[1] / "sentrybash.sh"
def run(*args):
    return subprocess.run([cli, "ssh-guard", *args], text=True, capture_output=True, timeout=10)

preview = run("preview")
assert preview.returncode == 0 and "+PasswordAuthentication no" in preview.stdout
assert "No pending SSH guard" in run("status").stdout
assert run("apply").returncode == 2
assert run("apply", "--key-verified", "--console-ready", "--seconds", "9").returncode == 2
assert run("confirm").returncode == 2
assert run("unexpected").returncode == 2
print("PASS: guarded SSH preview, explicit safety gates and session requirement")
