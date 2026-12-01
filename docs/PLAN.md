# SentryBash implementation plan

Source: `concept.txt`, extracted from the supplied expanded concept on 2026-11-30.
Product name: SentryBash 2.0; initial package version: 0.1.0 until the core release gates pass.

## Outcome and boundaries

Build a local-first Linux security copilot: Audit → Fix → Watch → Prove.
Target Bash 5+, Debian 12/13 and Ubuntu 22.04/24.04, systemd hosts. Confirm exact supported images in integration CI. Runtime uses stock OS utilities, with optional dependencies checked per feature. Development may use Python, ShellCheck and Bats. Distribute modular source and a generated single Bash file; no remote code downloads at runtime, eval, telemetry or automatic package removal.

Default audit must perform no writes, network requests or remediation. Store audit history only with explicit opt-in; this resolves the concept's conflict between strictly read-only audits and automatic history append. Permission failures and missing probes produce UNKNOWN, never PASS. Output must not imply benchmark certification or legal compliance.

## Architecture and contracts

- `sentrybash.sh`: strict Bash entry point, argument validation and dispatch.
- `lib/`: shared check loader, result model, scoring, serializers, later transactions and notifications.
- `checks.d/<category>/`: trusted installed shell code with metadata and one audit function; future fix functions call transaction APIs only. Never source arbitrary user-supplied check paths when privileged.
- `profiles/`: declarative server/lab weights (parse as data, never source user configuration).
- `monitor/`, `report/`, `packaging/`: add when their milestone begins.
- `tests/`: isolated fixtures first; disposable VMs for privileged behavior.
- `/etc/sentrybash`: root-owned settings and expiring waivers; secrets 0600.
- `/var/lib/sentrybash`: private transactions, baselines and optional history.
- `/var/log/sentrybash`: private hash-chained events.

Result fields: ID, title, category, severity, status (PASS/FAIL/UNKNOWN/WAIVED), observed, expected, reference, remediation, risk. Reference precision must be reviewed against the actual benchmark edition; category-level guidance must be labelled unverified. No fabricated control numbers.

Score = 100 × passing applicable weight / total applicable weight, integer rounded down. Server high/medium/low weights 5/3/1; lab initially 3/2/1. UNKNOWN stays in denominator, earns zero; WAIVED excluded and reported separately. No applicable results means score unavailable. Threshold gate fails unavailable scores. Exit 0 = successful audit/threshold met, 1 = threshold missed, 2 = usage/probe/runtime failure. FAIL findings alone do not make exit nonzero without a gate; UNKNOWN does.

## Core catalogue: 40 planned controls

Each control needs documented expected behavior, applicable profiles, evidence, limitations, risk, and benchmark review. These are project IDs, not CIS IDs.

| Category | IDs | Controls |
|---|---|---|
| SSH | SB-SSH-001…004 | root login, empty passwords, maximum authentication attempts, password login |
| Firewall | SB-FW-001…004 | active backend, inbound policy, IPv6 coverage, SSH access preservation |
| Permissions | SB-PERM-001…004 | passwd, shadow, group, gshadow owner/modes |
| Accounts | SB-ACCT-001…004 | unique UID 0, empty password hashes, duplicate UIDs, password ageing |
| Services | SB-SVC-001…004 | telnet, FTP, remote shell, unnecessary listener review |
| Cron | SB-CRON-001…004 | crontab permissions, cron directory ownership, allow/deny policy, writable jobs |
| Kernel | SB-KERN-001…004 | redirects, source routing, ASLR, protected links |
| Logs | SB-LOG-001…004 | journal availability, persistence, permissions, rotation/retention |
| Time | SB-TIME-001…004 | service enabled, synchronized clock, configured source, source provenance review |
| Patching | SB-PATCH-001…004 | security update configuration, timer/service, stale package metadata, reboot required |

Some controls remain manual/UNKNOWN when proof requires human context (especially unnecessary services, time-source provenance and off-host retention). Do not pretend a local setting proves 180-day retention or storage location. Obtain primary CERT-In directions and current benchmark references before implementing their claims.

## Eight-week implementation sequence

### Week 1 — read-only foundation

Deliver CLI (`audit`, `explain`, `doctor`, help/version), result model, strict parser, server/lab profiles, first permission/account/kernel checks, text/JSON output, fixture harness. Audit works unprivileged; unreadable paths are UNKNOWN. Validate JSON escaping, hostile inputs, scoring/threshold semantics and no audit writes. Acceptance: deterministic fixture audit and installed-source smoke check pass. No host hardening.

### Week 2 — complete audit catalogue and evidence

Reach 40 reviewed checks in ten categories, effective SSH configuration via `sshd -T` with documented Match limitations, firewall backend detection, service/time/package probes. Add category filters, explain detail, expiry-aware waivers and explicit history recording. Implement Markdown/JUnit, then self-contained HTML and category scores. Acceptance: each check has PASS/FAIL/UNKNOWN fixtures; JSON/XML parse correctly; markup escaped; score/waiver tests pass across both profiles.

### Week 3 — transaction engine before remediation

Private state directories, root ownership and symlink checks, flock, random transaction IDs, atomic manifests, preserved backup owner/mode, before/after SHA-256, operation journal, crash recovery and history. Use typed inverse operations, never stored shell strings/eval. Undo refuses concurrent file edits unless explicitly resolved; multiple writes to one file preserve the original once. Transaction states: prepared → applying → pending-confirm/committed → rolling-back → reverted/failed. Write journal before mutations. Acceptance: created/existing files, modes, partial failures, interruption, races, symlinks and conflicting undo tested in disposable environment.

### Week 4 — safe fixes and lockout prevention

Add dry-run exact unified diffs, safe/caution/manual risk behavior; `--yes` only bypasses safe prompts. First fixes use drop-ins; test resulting effective config because SSH first-value precedence may override a late drop-in. Validate with sshd -t, require a usable authorized key before disabling password login, preserve current SSH port/source firewall access. Build persistent 120-second rollback through systemd with a tested fallback; refuse risky apply when no reliable independent guard exists. Arm guard before reload. Confirm binds transaction to a distinct authenticated SSH session, rejects same/missing session evidence; define local console recovery explicitly. Expiry, confirm and undo serialize under one lock. Acceptance: VM withholds confirm and regains SSH; new-session confirm survives timeout; reboot/crash never silently commits. Firewall mutation starts only after this gate.

### Week 5 — baseline and monitoring

Snapshot users/groups, sudoers, key fingerprints (never key contents in alerts), ports, services, cron/timers, SUID, firewall and critical file SHA-256. Stable sorting, permission-aware collectors, bounded scan scope, atomic baselines; baseline replacement explicit. Drift is read-only and treats missing data distinctly. Watch collectors handle auth journal cursor/rotation, failed SSH bursts, root/new-source logins, account changes, sudo failures, disk/inodes/CPU/memory and attributable processes where measurable. Acceptance: controlled changes yield precise drift, no false removals on failed probes, reboot/cursor recovery tests.

### Week 6 — alerts and event integrity

Telegram/Slack/Discord/webhook/email adapters with feature-specific prerequisites, secret-safe config, severity filters, deduplication, rate limiting, retries with bounds, digest and opt-in heartbeat. Network off by default. Hash chain canonical JSONL; verify events and explain that full-log truncation/rewrite requires an external anchor to detect. Sandboxed systemd timer/service, least privileges consistent with evidence access. Acceptance: local fake transports assert payloads, redaction, timeouts, duplicate suppression; tampering detected; no network when unconfigured.

### Week 7 — reports, distribution and documentation

Before/after audit and fix summary, explicit history trend, offline printable HTML, optional score sparkline. Single-file builder concatenates trusted modules in deterministic order; built artifact matches modular behavior. .deb, manual, completion, release SHA-256, security policy with maintainer-supplied contact and realistic response policy, install/uninstall instructions preserving evidence. Acceptance: clean VM install/uninstall, source/artifact parity, checksum verification and malformed report-data fixtures.

### Week 8 — integration and release gate

VM matrix over supported Debian/Ubuntu releases; ShellCheck, bash -n, fixture tests, build parity, adversarial filenames/log lines, parallel mutations, interrupted transactions, rollback timer and second-session confirmation. Record systemd-analyze security results. Demo audit → diff → guarded fix → confirm/rollback → drift → report. Release only after lockout and restore gates pass; document supported configurations and known limits. No production-host testing of hardening.

## Stretch work (only after core gates)

60 checks/12 categories; web/bastion/docker profiles; temporary sshd login test; systemd path triggers; process heuristics; adaptive thresholds; opt-in active blocking; Prometheus; signed reports with ssh-keygen verification instructions; evidence bundles with secret redaction; badges; fleet read-only SSH audit with host-key verification, bounded concurrency and explicit remote-copy cleanup. Each gets separate tests and threat review. Staged fleet remediation, RHEL/non-systemd and paid hosted features are post-course roadmap.

## Threat model and acceptance gates

Threats: malicious filenames/config/log content, untrusted state/symlinks, partial failure, simultaneous runs, network lockout, leaked secrets, report injection, modified distribution and event tampering. Check code is trusted executable code, not a sandbox. Audit evidence may require root, but never silently escalates. Output must escape JSON/XML/HTML and control terminal characters; sensitive hashes/keys must never appear in general reports.

Minimum release gates: all 40 checks reviewed; strict read-only audit; no eval; ShellCheck clean; rollback proven on VMs; parser and permission fixtures; no secret payloads; deterministic single file; package installation verified; baseline/report reproducibility; documented limits. A hash chain alone cannot resist a root attacker rewriting the entire chain; use external anchors/signatures for stronger evidence.

## Execution status — 2026-11-30 development session

The project lives at `/home/aayush-yadav/sentrybash`. The initial six-check foundation was expanded during the requested sustained work session. These are implementation states, not declarations that the weekly release gates are complete.

| Milestone | Implemented | Remaining gate |
|---|---|---|
| Foundation | CLI, profiles, scoring, prerequisites, read-only audit | broader platform-specific semantic review |
| Catalogue/evidence | 40 entries, ten categories, explain, waivers, JSON/JUnit/Markdown/HTML, opt-in history | some probes intentionally manual/UNKNOWN; verified benchmark IDs and complete fixtures for every platform |
| Transactions | file backups, checksums + owner/mode, atomic replacement, lock, history, conflict-aware undo, ordinary interruption and SIGKILL recovery tests | real power-cut validation (file/directory flush barriers implemented), full ACL/xattr checks, typed non-file inverses, repeated writes to the same target |
| Fixes | one persistent ASLR drop-in, exact diff and confirmation | runtime activation, SSH/firewall preflight and 120-second guarded rollback; no lockout-prone fixes ship |
| Watch | bounded critical-file baseline, generation-safe replacement, drift, disk/inode thresholds | full live-state inventory, auth/CPU/memory collectors and attribution |
| Alerts/events | five configured transports, rate-limited duplicates, severity filter, anchored hash chain | digest, heartbeat, sustained-operation rotation/checkpoints and stronger external anchors |
| Distribution | deterministic standalone script, reproducible .deb, man/completion, disabled unit templates, CI workflow | signed release, maintainer security contact, booted systemd/VM integration |
| Verification | ShellCheck, source/artifact parity, fixture/adversarial tests, Debian/Ubuntu container matrix | actual CI hosted run, booted VMs, SSH reconnect/guard proof and production review |

The detailed current behavior and recovery limits are in README.md, SECURITY.md and OPERATIONS.md. Source concept remains unchanged in concept.txt. Local verification results are recorded separately in VALIDATION.md when the session closes.

## Development update, December 1, 2026

The 0.5.0 build supports a release owner using the same control selection from a mounted image through an offline multi-host rollout review.

| Capability | Delivered |
| --- | --- |
| Select and run checks | 158 entries in 13 categories, searchable catalogue, version-controlled ID lists, server/lab weights and coverage reporting. |
| Review one change | Prioritized findings, opt-in history, compatible before/after comparisons, a regression exit code, signed evidence packets and independent verification. |
| Review a rollout | Expected host inventory, per-host trusted signatures, freshness and policy checks, per-host evidence coverage gates, shared failing controls, JSON and change-ticket Markdown. |
| Integrate existing operations | Atomic Prometheus textfiles, a standalone executable, a Debian package and installed single-host and two-host walkthroughs. |
| Validate a deployment decision | Hosted package and CLI matrix, offline fixture exercises, and detailed operator workflows in the [team review guide](TEAM-REVIEW.md). |

Open release gates include production trials on representative machines, verification of benchmark mappings, booted VM recovery tests and guarded SSH/firewall changes. Remote packet collection and rollout orchestration remain future work.
