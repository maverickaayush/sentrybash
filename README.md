# SentryBash

SentryBash helps Linux teams decide whether a maintenance change is ready to roll out. Development release **0.7.0**.

Audit the first host, compare its before-and-after evidence, and review signed results from additional machines on a disconnected workstation. Teams can identify a common failed control, block a rollout on new regressions, track critical-file drift and export metrics to existing monitoring. There is no account, telemetry, server or runtime Python dependency. Network access is used only by explicitly enabled alert channels.

## Run it

```bash
cd ~/sentrybash
./sentrybash.sh doctor
./sentrybash.sh list --categories
./sentrybash.sh list --category credentials
./sentrybash.sh list --search ssh --severity high
./sentrybash.sh audit
./sentrybash.sh audit --json
./sentrybash.sh audit --category kernel --fail-under 80
./sentrybash.sh audit --only SB-KERN-003,SB-ACCT-001 --brief
./sentrybash.sh audit --html ./audit.html
./sentrybash.sh explain SB-SSH-004
```

Use root only when evidence requires it. Missing privileges, unavailable service managers and controls requiring human review are `UNKNOWN`; they never earn passing points. A full audit commonly exits **2** in this development release because some controls still require manual verification. CI can select an automated category or document expiring waivers. A score is evidence about the selected checks, not a comprehensive security rating or certification.

From the source checkout, run `bash examples/maintenance.sh` to try the entire before/after workflow without root. The example creates a temporary filesystem, records a change, compares both audits and verifies the exported evidence.

## Choose a starting point

| What you need to decide | First command or walkthrough |
| --- | --- |
| Which checks apply to this host? | `./sentrybash.sh list --categories`, then `./sentrybash.sh explain CHECK-ID` |
| Does the image contain the expected account controls? | `./sentrybash.sh audit --root "$IMAGE_ROOT" --policy examples/policies/account-files.policy --fail-under 100` |
| What changed during maintenance? | `bash examples/maintenance.sh` |
| Should a rollout proceed across several hosts? | `bash examples/rollout.sh` demonstrates a signed two-host decision. It requires jq and OpenSSH on the reviewing machine. |
| Can existing monitoring graph the results? | `./sentrybash.sh audit --prometheus -` |

## Implemented

- 159 catalogue entries in SSH, firewall, permissions, accounts, services, cron, kernel, logs, time, patching, containers, credentials and mounts. Some are explicitly manual/UNKNOWN; see [the catalogue](docs/CHECKS.md).
- Server/lab severity weights, per-category scores, grades and CI thresholds.
- Terminal, JSON, JUnit XML, Prometheus metrics, Markdown and self-contained HTML reports. The HTML report filters findings by status offline and prints the complete audit.
- Offline multi-host review with shared failing controls, signed packet verification and a rollout regression gate. Review uses jq on the receiving machine.
- Explain, expiring waivers and explicit opt-in audit history.
- A file transaction engine with backups, before/after fingerprints, atomic replacement, interruption rollback, history and conflict-aware undo.
- Fifteen guided fixes: fourteen root-owned file permission restrictions and one persistent ASLR sysctl drop-in. The ASLR change **does not change the running kernel**.
- A bounded critical-file and rotated-log baseline, read-only drift inspection and `watch once` with CPU, memory, disk, inode and failed SSH login observations. `digest` summarizes the last 24 hours.
- Anchored hash-chained local events and explicitly configured webhook, Slack, Discord, Telegram or email alerts with deduplication and severity filtering.
- Deterministic standalone script builder, `.deb`, manual, completion, disabled systemd timer/service templates and four-distribution CI configuration.

SSH/firewall remediation and their 120-second auto-revert guard are **not implemented**. The full live-state baseline, authentication event attribution, heartbeat and remote orchestration remain future work. Benchmark control mappings remain unverified. Do not treat this development release as production-ready hardening or compliance tooling.

Optional software and missing files can return UNKNOWN. Use category scores to interpret results on hosts with different roles. File checks inspect metadata only. The overall score weights each check individually, so the larger permissions inventory contributes more than smaller categories.

## Reversible file changes

Preview first:

```bash
./sentrybash.sh harden --dry-run --only SB-KERN-003
```

For an isolated filesystem fixture, use `--root DIRECTORY --state-dir DIRECTORY`; see the tests. A live-host apply requires root and interactive confirmation, or `--yes` for safe fixes. Inspect the drop-in and its effect on application compatibility before activating it during maintenance. SentryBash does not activate it automatically.

```bash
sudo ./sentrybash.sh harden --only SB-KERN-003
sudo ./sentrybash.sh history
sudo ./sentrybash.sh undo --last
```

Undo refuses to overwrite files edited outside the transaction. It restores content, ownership and permissions or removes a file that the transaction created. See [recovery instructions](docs/OPERATIONS.md) before relying on it. Undoing the persistent file does not change an already activated kernel setting.

## State, waivers and evidence

Audits do not persist history unless `--record` is supplied. Report files are written only when requested. Private stores default to `/etc/sentrybash` and `/var/lib/sentrybash`. Use `--config-dir` and `--state-dir` for per-user stores; their parent directories must already exist. Private stores must be mode 0700 and cannot contain symlink ancestors.

```bash
./sentrybash.sh audit --json --record --state-dir "$HOME/.local/state/sentrybash"
./sentrybash.sh history --audits --state-dir "$HOME/.local/state/sentrybash"
./sentrybash.sh report --html ./evidence.html --state-dir "$HOME/.local/state/sentrybash"
./sentrybash.sh waive SB-TIME-004 --reason 'Time-source provenance under review' \
  --until 2027-03-01 --config-dir "$HOME/.config/sentrybash"
```

Create `$HOME/.local/state` or `$HOME/.config` first if needed. Waiver dates expire at UTC end of day; passing findings remain PASS rather than being hidden. Expired waivers remain in the store as records, and their findings return.

## Monitoring

A complete critical-file baseline generally requires root. It records hashes and metadata, not raw file contents. Drift output names changed paths without exposing keys or password hashes.

```bash
sudo ./sentrybash.sh baseline create
sudo ./sentrybash.sh drift
sudo ./sentrybash.sh watch once
sudo ./sentrybash.sh events verify
```

Replacing a baseline requires `baseline create --replace`. Offline roots support file probes only. The initial inventory is deliberately bounded; it is not a complete file-integrity, account, service, firewall or intrusion-detection product. Alert setup and the packaged timer are described in [operations](docs/OPERATIONS.md).

## Build and test

Runtime requires Bash 5 and standard GNU/Linux utilities. Probe-specific tools (`sshd`, `ufw`, `nft`, `iptables`, `systemctl`, `timedatectl`, `journalctl`) are optional; unavailable probes return UNKNOWN. Alert delivery requires curl or mail only when configured. The full test suite requires Python 3, jq and the OpenSSH client utilities. ShellCheck covers the Bash source. Multi-host review uses jq on the reviewing workstation, and signed packets use ssh-keygen.

```bash
bash tests/run.sh
shellcheck sentrybash.sh lib/*.sh report/*.sh monitor/*.sh checks.d/*/*.sh packaging/*.sh packaging/*.bash tests/run.sh examples/*.sh
python3 packaging/build.py
./dist/sentrybash doctor
bash packaging/build-deb.sh
```

The test suite uses fixtures, fake transports and temporary stores. It never hardens the host or sends real alerts. The matrix targets Debian 12/13 and Ubuntu 22.04/24.04. Container tests validate CLI/file behavior, not real systemd operation or SSH reconnect safety.

To install the built development package deliberately: `sudo apt install ./dist/sentrybash_0.7.0_all.deb`. Try the installed two-host demo with `bash /usr/share/sentrybash/examples/rollout.sh`. The package does not enable monitoring or create baselines automatically. Removal leaves user-created state intact.

Project scope and remaining gates: [implementation plan](docs/PLAN.md) and [v2 acceptance status](docs/V2-ACCEPTANCE.md). Threat model and security limitations: [SECURITY.md](SECURITY.md). Source concept: [docs/concept.txt](docs/concept.txt).

## Review changes after maintenance

Run the audit command before and after maintenance using the same root, profile and control selection. Each recording prints its audit ID.

```bash
STATE_DIR="$HOME/.sentrybash-state"
./sentrybash.sh audit --brief --record --state-dir "$STATE_DIR"
./sentrybash.sh history --audits --state-dir "$STATE_DIR"
./sentrybash.sh compare "$BEFORE_ID" latest --fail-on-regression --state-dir "$STATE_DIR"
./sentrybash.sh evidence ./handoff --before "$BEFORE_ID" --audit latest --state-dir "$STATE_DIR"
./sentrybash.sh verify-evidence ./handoff
```

Set BEFORE_ID to the ID from the first recording. The comparison gate exits 1 for newly failing controls or passing controls that lost evidence. Incompatible recordings exit 2. Older recordings remain exportable. Add `--sign-key FILE` to sign the packet manifest with OpenSSH. Recipients can verify its signature using their trusted allowed-signers file and the namespace `sentrybash-evidence`.

[Walk through a signed maintenance handoff](docs/MAINTENANCE.md).

[Compare operator workflows and evaluate SentryBash](docs/PRODUCT.md).

[Run an offline multi-host rollout review](docs/TEAM-REVIEW.md).

The same version-controlled check selection can be evaluated on a mounted image, on a deployed host and during rollout review. [Example account-file policy](examples/policies/account-files.policy).
