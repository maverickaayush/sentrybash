"""Managed VM slots use bounded indexes and leave other guests running."""
import os
import pathlib
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    base = pathlib.Path(tmp)
    bin_dir = base / "bin"
    bin_dir.mkdir()
    screen = bin_dir / "screen"
    screen.write_text('''#!/usr/bin/env python3
import os, pathlib, sys
state = pathlib.Path(os.environ["SCREEN_STATE"])
names = state.read_text().splitlines() if state.exists() else []
args = sys.argv[1:]
if args == ["-ls"]:
    for name in names: print(f" 1234.{name} (Detached)")
elif args[:1] == ["-dmS"]:
    names.append(args[1]); state.write_text("\\n".join(names) + "\\n")
elif len(args) == 4 and args[0] == "-S" and args[2:] == ["-X", "quit"]:
    names.remove(args[1]); state.write_text("\\n".join(names) + "\\n")
else: sys.exit(2)
''')
    screen.chmod(0o755)
    qemu = bin_dir / "qemu-system-x86_64"
    qemu.write_text("#!/bin/sh\nexit 0\n")
    qemu.chmod(0o755)
    image = base / "image.qcow2"
    image.touch()
    env = dict(os.environ, PATH=f"{bin_dir}:{os.environ['PATH']}", SCREEN_STATE=str(base / "sessions"))

    def run(*args):
        return subprocess.run([root / "sentrybash.sh", "vm-lab", *map(str, args)],
                              capture_output=True, text=True, env=env, timeout=20)

    assert "0/10" in run("status").stdout
    assert run("start", image, "--count", "11").returncode == 2
    started = run("start", image, "--count", "2", "--memory-mb", "512")
    assert started.returncode == 0, started.stderr
    assert "2/10" in run("status").stdout
    assert run("stop", "1").returncode == 0
    status = run("status").stdout
    assert "1/10" in status and "2301" in status and "2300" not in status
print("PASS: bounded VM slots, detached launch, status and isolated stop")
