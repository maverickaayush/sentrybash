# Security status

SentryBash 0.8.0 is development software. Do not run unreviewed check files as root. The modular catalogue is trusted executable Bash, not a plugin sandbox. The single-file build embeds that same code.

## Threat model

Handled in the current implementation: untrusted log/report strings, shell metacharacters in filenames, missing evidence, offline path escape, unsafe state/config permissions, symlink/hardlink state entries, conflicting outside file edits, ordinary process interruption, serialized mutations, accidental report injection, and alert credential disclosure in normal payloads/process arguments/diagnostics.

Tests use fixtures and fake network transports. Audit containers run with a read-only root, no network, no Linux capabilities and no new privileges. Those tests do not prove production safety or validate SSH reconnects and booted systemd behavior.

Known limits: SHA-256 metadata fingerprints are incomplete for ACL/xattrs; real power-cut durability is unvalidated despite file/directory write barriers; external configuration managers do not share the lock; trusted-user/root modification can defeat local state and event anchors; reports are unsigned; several controls require manual review. Private config stores require appropriate privileges. A compromised root account defeats this local tool.

No eval, telemetry, arbitrary inverse-command execution, automatic package removal or password hash export is implemented. A guarded SSH password-authentication change is available only from an installed package with explicit key/console assertions; firewall mutation is unavailable. The guard has focused Ubuntu 24.04 VM proof, not the complete platform and failure matrix. Alerts are opt-in and send summary data to the configured endpoint. Never configure a destination you have not reviewed.

## Reporting a vulnerability

A private maintainer contact and response policy have not been supplied yet. Do not post exploit details, secrets or client data to a public issue. Establish a private contact with the project owner before disclosure. A private reporting channel is a required release gate; this document does not invent an email address or response promise.

## Before production release

Complete the plan's benchmark review, power-failure/recovery design, VM rollback/reconnect tests, systemd sandbox validation, distribution/package upgrade testing, full collector coverage, signed release process and private disclosure channel. See docs/PLAN.md and docs/OPERATIONS.md.
