# Contributing checks

Read docs/PLAN.md and SECURITY.md first. This is development software; adding a catalogue entry does not establish benchmark compliance.

## Check contract

Each installed `checks.d/CATEGORY/SB-CATEGORY-NNN.sh` is trusted Bash code. It declares `id`, `title`, `category`, `severity`, `expected`, `why`, `remediation` and `breaks`, followed by `audit()`. `reference` defaults to unverified guidance and `risk` to manual. Do not source log/config content or download check code at runtime.

An audit function sets a result through `pass OBSERVED`, `fail OBSERVED` or `unknown REASON`. It must not write files, access the network, reload services, change runtime settings or invoke sudo. It must return normally after recording a result. Use `UNKNOWN` for incomplete evidence rather than inferring a pass from missing commands, permission errors, empty output or parser failure. Treat every external string as data.

File probes must use `target_file`/the existing helpers so `--root` fixtures cannot escape through symlinks. Check regular-file types before reading. Optional live probes must use `live_only` and `probe_exec` to respect offline roots and timeouts. Avoid duplicating effective-configuration parsers when the service provides a query command. Connection-specific policy still needs explicit scope and testing.

Example metadata:

```bash
# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-EXAMPLE-001
title='An example setting is restricted'
category=kernel
severity=medium
expected='example setting equals the documented value'
why='Explain the concrete security effect.'
remediation='Give an exact reviewed manual action and prerequisites.'
breaks='State the application or availability risk.'
audit() { unknown 'example only; no implementation'; }
```

Do not add this example to the real catalogue. Use a real project ID, a supported category and verified evidence. Add any new category to CLI validation and documentation deliberately. Exact benchmark IDs require the correct benchmark edition and a reviewed mapping; do not copy an unrelated control number.

## Fixes

Only one file-based persistent ASLR fix ships today. Never call chmod, sysctl, service reloads or firewall tools from an audit. New fix kinds need an explicit inverse and validation through the transaction engine, dry-run diffs, risk behavior and tests before use. Do not serialize shell commands for later execution. The engine supports one write per target per transaction and refuses outside-edit conflicts.

SSH/firewall changes remain blocked on independent rollback guards and booted VM reconnect tests. A mocked command, container, checksum match or static systemd exposure score does not meet that gate.

## Tests

```bash
bash tests/run.sh
shellcheck sentrybash.sh lib/*.sh report/*.sh monitor/*.sh checks.d/*/*.sh packaging/*.sh packaging/*.bash tests/run.sh
python3 packaging/build.py
bash packaging/build-deb.sh
```

Python is development-only. Tests use the standard library and isolated temporary files. Mock network transports and system probes; never send alerts or harden the developer's host. Use PASS/FAIL/UNKNOWN cases where meaningful, malformed and unavailable evidence, hostile filenames and exact expected scores. Manual-only controls should stay UNKNOWN until proof exists. The suite deliberately asserts the current 143-check catalogue count; update those guards and docs when extending it.

The standalone builder must remain deterministic, with source/artifact parity and no runtime source-tree dependency. Keep source and package changes together. The Debian/Ubuntu container matrix disables network, mounts source/root read-only, drops all capabilities and uses a private executable temporary mount for test doubles.

Use disposable VMs for systemd, service reloads, SSH reconnection and actual runtime hardening. Keep fixtures and tests free of client secrets, password hashes and real alert credentials.
