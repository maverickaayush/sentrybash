# SentryBash

SentryBash helps Linux teams decide whether a maintenance change is ready to roll out. Development release **0.8.0**.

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
./sentrybash.sh remote audit user@host --output "$HOME/sentrybash-remote/host" --only SB-SSH-001,SB-KERN-003
./sentrybash.sh interactive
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
- Read-only remote audit over interactive SSH, local private JSON snapshots and status comparisons; a host inventory can audit up to ten hosts concurrently with key login.
- Explain, expiring waivers and explicit opt-in audit history.
- A file transaction engine with backups, before/after fingerprints, atomic replacement, interruption rollback, history and conflict-aware undo.
- A guarded SSH password-authentication change for an installed package on a console-backed VM: 120-second timed rollback, reboot recovery, distinct-session confirmation and undo with SSH reload.
- Sixteen guided fixes: fifteen root-owned file permission restrictions and one persistent ASLR sysctl drop-in. The ASLR change **does not change the running kernel**.

See [Guided remediation and scheduled monitoring](docs/GUIDED-REMEDIATION.md) for all 16 checks, menu paths, undo and systemd timer setup.
- A bounded critical-file and rotated-log baseline, read-only drift inspection and `watch once` with CPU, memory, disk, inode and failed SSH login observations. `digest` summarizes the last 24 hours.
- An interactive terminal menu for local and remote audits, HTML browser reports, guided 1–10 machine collection, per-machine preview/apply/re-audit, monitoring, evidence, waivers and a disposable VM lab (when QEMU and a prepared image are available). The SSH prompt accepts `user@host`, `ssh user@host` and `ssh -p PORT user@host`.

After a local HTML audit, choose menu **1 → 5** to review failed checks. The menu reruns the audit with sudo, lists each failure as **AUTO** or **MANUAL**, and lets you choose by number. Automatic fixes show a preview, require `APPLY`, then re-audit and compare scores; manual checks show remediation guidance.
- Anchored hash-chained local events and explicitly configured webhook, Slack, Discord, Telegram or email alerts with deduplication and severity filtering.
- Deterministic standalone script builder, `.deb`, manual, completion, disabled systemd timer/service templates and four-distribution CI configuration.

The SSH guard has passed focused Ubuntu 24.04 VM reconnect, timeout, confirmation, undo and reboot tests. It has not passed the full distribution/backend/fault matrix in [VM gates](docs/VM-GATES.md); firewall remediation is not implemented. The full live-state baseline, authentication event attribution, heartbeat and remote hardening orchestration remain future work. Benchmark control mappings remain unverified. Do not treat this development release as production-ready hardening or compliance tooling.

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

## Audit over SSH

Verify the server's host-key fingerprint through its console or another independent source and enroll the key with OpenSSH before using this command. SSH prompts for the account password on your terminal; SentryBash never receives or stores it.

```bash
./sentrybash.sh remote audit admin@192.0.2.10 \
  --output "$HOME/sentrybash-remote/example" --only SB-SSH-001,SB-KERN-003
./sentrybash.sh remote audit admin@192.0.2.10 \
  --output "$HOME/sentrybash-remote/example" --only SB-SSH-001,SB-KERN-003
```

The second run prints finding-status changes. Reports are private JSON files in the requested directory. The command streams the standalone script to a temporary executable on the remote machine, removes it afterward, and makes no configuration changes. Run with an account that can read the evidence you need; otherwise controls may be UNKNOWN. Source checkouts require Python 3 locally to build the standalone script; installed builds do not. Local jq is required for report validation and comparisons.

`remote sample USER@HOST --output DIRECTORY` takes one read-only CPU, memory, disk, inode and recent SSH-failure sample without a baseline or alert configuration. `remote trial USER@HOST --output DIRECTORY` repeats that sample every five minutes for 24 hours by default. `--duration-seconds` and `--interval-seconds` support shorter pilots. The trial writes its observations locally; it does not inject test events or establish the proposal's 24-hour detection/CPU-overhead acceptance result.

For several hosts, choose menu option 4, enter the number of machines, then enter each SSH destination and port. The menu creates a temporary private inventory. After the audit, select a machine; its failed checks are labelled AUTO or MANUAL, and automatic fixes can be chosen by number. Apply supported file fixes or guarded SSH work, then re-audit the fleet and open its before/after HTML report. The command form accepts an inventory with one `LABEL USER@HOST [PORT]` entry per line: `fleet audit INVENTORY --output "$HOME/sentrybash-fleet"`. Add `--parallel 2` through `--parallel 10` when every target has key login; simultaneous audits use SSH batch mode. Without it, hosts run sequentially and SSH can prompt for passwords. Each host gets private snapshots and the fleet gets `summary.json`. See [the remote workflow](docs/REMOTE.md) and [the live demo guide](docs/DEMO.md).

`vm-lab start /absolute/prepared-image.qcow2 --count 2 --memory-mb 1024 --seed /absolute/seed.iso` launches disposable local QEMU guests in detached `screen` sessions. Slots 1–10 forward guest SSH to local ports 2300–2309. Use `vm-lab status`, `vm-lab console 1` and `vm-lab stop 1`. The command checks available RAM; ten guests require an appropriately sized host. VM disk changes are discarded at stop. It does not provision login credentials; supply a prepared image or cloud-init seed.

For a real timed rollback test on a host where you have a separate console, use `remote rollback-test USER@HOST --package /absolute/path/on/host/sentrybash.deb`. It opens a real SSH terminal for sudo's password prompt, tests a fresh key login, waits for the rollback deadline without confirming, then verifies that another fresh login works and the guard drop-in and timer are gone. The menu offers the same flow after a remote or fleet audit. Do not use it without console recovery for that exact host.

## Guard an SSH change in a disposable VM

Use a separate console and verify a fresh key login first. Install the package on the VM, then preview and apply as an SSH user with sudo. Preserve `SSH_CONNECTION` so the guard can distinguish the applying session from the confirming one:

```bash
sudo sentrybash ssh-guard preview
sudo --preserve-env=SSH_CONNECTION sentrybash ssh-guard apply --key-verified --console-ready
# In a new, independent SSH connection, after login succeeds:
sudo --preserve-env=SSH_CONNECTION sentrybash ssh-guard confirm
```

If the new login fails or you withhold confirmation, the timer reverts the change. Reboot recovery reverts an unconfirmed change at startup. Use `sudo sentrybash ssh-guard status` and `sudo sentrybash undo --last` for inspection and recovery. The interactive menu offers this flow and tests a fresh key login before apply. See [the VM safety gates](docs/VM-GATES.md) before relying on it beyond a disposable VM.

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

To install the built development package deliberately: `sudo apt install ./dist/sentrybash_0.8.0_all.deb`. Try the installed two-host demo with `bash /usr/share/sentrybash/examples/rollout.sh`. The package does not enable monitoring or create baselines automatically. Removal leaves user-created state intact.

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
