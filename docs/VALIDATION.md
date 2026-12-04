# SentryBash validation

## December 3–4, 2026 · 0.8.0

- Three root-audited runs on the booted 2-vCPU/2-GiB Ubuntu VM completed all 159 checks in 8.813, 8.845 and 8.680 seconds end to end over SSH. Each returned score 68; exit 2 reflected UNKNOWN/manual controls.
- Two disposable Ubuntu VMs were deliberately given mode 0666 on `/etc/shells`. Fleet audit of `SB-PERM-019` reported FAIL and score 0 on each. `harden --dry-run` showed 0666→0644; apply committed a transaction on each. Re-audit reported PASS and score 100 on each, including a visible `SB-PERM-019 FAIL -> PASS` comparison. Both retained active SSH, ports 22 on IPv4/IPv6, no failed systemd units and mode 0644 afterward. The guided fleet menu also completed audit → remote fix → re-audit and saved an HTML before/after comparison, with the full-audit score improving from 60 to 61 on its test guest.
- The guided `remote rollback-test` passed twice on the original VM, including the package-install path. It verified fresh key login while the change was active and after automatic expiry; the rollback service returned success and `/run/sshd` remained present.
- A three-target demo inventory (physical server and two Ubuntu guests) passed a parallel audit and repeated status comparison. The VM manager started two additional disposable guests while the original VM stayed up, then stopped only slot 2; slot 1 remains available for the demo. A count of 11 was rejected. The second guest's SSH host key was compared with its serial-console fingerprint before a fresh key login.
- The local test suite and ShellCheck pass after the remote audit, inventory, guided terminal UI, guarded SSH and monitoring changes.
- Rebuilt Debian 12/13 and Ubuntu 22.04/24.04 images passed the full test suite with read-only source and container filesystems, no network or Linux capabilities. The 0.8.0 package installed, passed `doctor` and the two-host rollout example, and removed on all four distributions.
- A fresh read-only physical-host audit passed after the remote builder was changed to stage its standalone script under `/tmp`; the read-only container matrix also passed that path.
- A read-only physical-host audit completed 159 checks in 7.73 seconds end to end; two runs had no status changes. A two-host inventory pilot (physical host and disposable VM) produced `summary.json`.
- A booted Ubuntu 24.04 QEMU/KVM VM passed SSH timed rollback, fresh-login confirmation, same-session rejection, undo reload and reboot recovery. The first reboot run exposed a missing early `/run/sshd`; a unit fix passed the repeated reboot run.
- A guided remote rollback retest exposed that the guard units' shared `RuntimeDirectory=sshd` removed `/run/sshd` after expiry, closing new SSH sessions. The independent serial console restored access. The units now create the directory without owning its lifecycle; a fresh 20-second rollback test passed before and after expiry, and the service returned success.
- The packaged monitoring timers ran on the VM. Baseline handling of a normal `/etc` symlink and active logs was corrected after the first live run. The latest baseline produced zero drift and the watch unit returned success with CPU accounting enabled.
- One CPU, memory and invalid-user SSH injection was observed within five minutes of each mark. At 1,027 seconds, the live trial measured 8.439 accounted CPU seconds over three watch runs, or 0.822% of one core on average. The [VM log](validation/ubuntu24-vm-0.8.log) records outcomes and remaining gates. A 24-hour monitor trial started at 2026-12-04 04:41:03 UTC and has an automatic final-report timer due 2026-12-05 04:41:03 UTC; it is not yet a completed 24-hour result.
- At 10,160 seconds, the same trial had 32 samples; 29 accounted watch runs used 70.434 CPU seconds, averaging 0.693% of one core. The final 24-hour result and ten-event-per-type target remain open.
- Reinstalling the package and reloading systemd shifted an `OnActiveSec` transient finalization timer. The timer was replaced with an absolute `OnCalendar=2026-12-05 04:41:03 UTC` timer named `sentrybash-monitor-trial-complete.timer`. A subsequent `daemon-reload` left that deadline unchanged. The recorded trial start and samples were not reset.

## December 1, 2026 · 0.5.0

- The executable catalogue and published table contain the same 158 distinct IDs. The 13 category counts add up to that total.
- A package-based exercise generated 64 recordings across 32 simulated hosts with distinct signing keys. The review identified all 24 introduced regressions, including eight losses of passing evidence. Swapping two host packets prevented a review result.
- A 70-minute monitoring exercise alternated a fixture file between changed and original content. All 15 observations matched the expected drift state and verified the event chain. A concurrent recording exercise retained 57 distinct records.
- Promtool accepted the exported metrics. A local node_exporter textfile collector ingested the private snapshot with zero scrape errors. Firefox opened a standalone HTML report, filtered it to FAIL and UNKNOWN separately, and restored the full list.
- An injected Debian packaging failure preserved the previous artifacts. Four concurrent local rebuilds produced the same script, package and checksum manifest. The Ubuntu 24.04 hosted standalone artifact matched the local build byte for byte.
- Hosted CI verified ShellCheck, isolated CLI tests, Debian package installation, the installed two-host signing demo and package removal on Debian 12/13 and Ubuntu 22.04/24.04. [Verification run](https://github.com/maverickaayush/sentrybash/actions/runs/46594488371).

The multi-host exercises used local fixture roots and signing keys created for the tests. Production adoption, verified benchmark mappings, booted VM reconnect and real power-cut recovery remain open.

## November 30, 2026 · Initial development validation

Development work began at 13:53:40 UTC and continued beyond 14:42 UTC (more than 48 minutes). Project location: `/home/aayush-yadav/sentrybash`.

## Passed

- Bash syntax and ShellCheck 0.11.0 across runtime modules, all check files, renderers, packaging, completion and the test runner.
- All 15 original test scripts on the local host and Debian 12/13 + Ubuntu 22.04/24.04 containers; the added sixteenth locking test passed separately in each environment.
- Containers used a read-only root/source mount, no network, no Linux capabilities, no new privileges, and a private temporary filesystem (executable only for test doubles).
- Checks include source/artifact parity, deterministic builds, JSON/XML/HTML/Markdown escaping, Unicode and invalid bytes, profile scoring and thresholds, malformed/unavailable evidence, FIFO handling, bounded/cached SSH probes, waiver expiry, opt-in history, baseline replacement/drift, event tampering, concurrent appenders, file transactions, outside-edit conflicts, SIGKILL recovery, and injected flush failures.
- Fake transports cover webhook/Slack/Discord/Telegram/email, filters, duplicates, failures, token redaction and cleanup. No real alerts were sent.
- Development .deb installation, doctor and removal passed in disposable containers on all four target distributions. No host package or security settings were changed.
- Standalone and .deb reproducibility were checked. Current artifacts and checksums are in dist/.
- Disabled systemd units passed static verification in an Ubuntu 24.04 container. Offline `systemd-analyze security` reported exposure 3.7. See the saved log for that environment and its individual checks.
- A read-only live audit generated `dist/audit-preview.html`; exit 2 reflects UNKNOWN evidence/manual controls and is expected.

## Not established

This is not a production release. Hosted GitHub Actions subsequently passed ShellCheck and the four-distribution test and package matrix. See the repository Actions history for each commit. No booted systemd VM, real power-cut test, SSH reconnect test, guarded SSH/firewall remediation, production activation, live credential delivery or certification assessment was performed. Exact CIS mappings remain unverified. Event logs need rotation/checkpoint work before sustained use. No public security contact or license policy has been supplied.

The package is a development build; follow README.md, OPERATIONS.md and VM-GATES.md before deploying any behavior deliberately. Logs here are local test evidence, not a certification or release signature.

## Artifact manifest

```
f9d240f7e8255d71bb095270ea2155a43ff6ab0256bc3aa9b1021d07701d1375  sentrybash
15a54e9a6880749af8e49fdb5053b3705e3f01f25f2290e7d669b336abb5fa8b  sentrybash_0.2.0_all.deb
```
