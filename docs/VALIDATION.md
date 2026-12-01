# SentryBash validation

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
