# Local validation — 2026-11-30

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
