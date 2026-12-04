# Operations and recovery

## Exit codes and scoring

Audit: 0 = all selected evidence available and threshold met (if supplied); 1 = threshold missed; 2 = invalid invocation or UNKNOWN evidence. FAIL findings alone do not produce a nonzero exit unless a threshold is selected. UNKNOWN earns zero weight and produces exit 2 even if the score meets the threshold. WAIVED results are excluded and reported separately. With all checks waived, the score is null; a threshold fails. JUnit encodes FAIL as failures and UNKNOWN/WAIVED as skipped.

Server severity weights are 5/3/1; lab uses 3/2/1. The score is integer-floor(100 × passed weight / applicable weight). A/B/C/D/F boundaries are 90/80/70/60. Category scores use the same formula. Neither a waiver nor a high score establishes security or regulatory compliance.

Drift returns 0 for no detected changes, 1 for detected changes, 2 for unavailable evidence or invalid state. Watch records observations and returns 0 when its collection/delivery succeeds; it returns 2 on errors. Mutations return 0 on completion, 2 on errors; shell interruptions may retain their signal exit code.

## Private stores

Defaults: `/etc/sentrybash` for waivers and `alerts.conf`; `/var/lib/sentrybash` for transactions, baselines, audit history and events. Parents must exist; final stores are created lazily as 0700, files as 0600. Backup files preserve their original modes inside a private transaction directory. Symbolic links, group/world-writable private stores, untrusted owners and hard-linked state files are rejected. Root refuses stores beneath an unprivileged user's home.

Use explicit per-user directories for local experimentation. Audit never creates them except with `--record`. A root-only config store may make an unprivileged audit unable to read waivers; use a readable private alternative or run with the required privileges. Never change store permissions to 0777 to bypass a safety check.

## Transactions

File content replacement and permission restriction are supported in this release. Fifteen permission fixes preserve the file bytes and remove mode bits beyond the selected check limit. The ASLR fix writes `/etc/sysctl.d/60-sentrybash-aslr.conf` if the live/offline ASLR check fails. The ordinary `harden` command never runs sysctl, reloads SSH, changes a firewall or deletes user data. The separate `ssh-guard` workflow can reload SSH after explicit VM recovery and key-login checks. The ASLR drop-in may be overridden by later distribution configuration; review effective configuration when activating it. If the running value already passes or cannot be read, the fix is skipped.

Each transaction contains its selected root, state, entries, original backups, staged content and before/after SHA-256 + UID/GID/mode fingerprints. Before applying it checks that the target still matches the preview. Existing files use atomic replacement in the destination directory. One write per target per transaction is supported; duplicates are rejected. The implementation attempts rollback on ordinary errors, SIGINT, SIGTERM and normal exit without commit. SIGKILL cannot run a trap, so recover explicitly with undo.

`history` shows prepared, applying, committed, rolling-back, reverted or conflict states. `undo --last` selects the most recently started transaction, including one interrupted before completion. An undo first validates all recorded targets, then restores them in reverse order. Backups are checked before use. It leaves outside edits untouched and reports a conflict; no `--force` option bypasses that check.

If undo reports a conflict:

1. Stop concurrent configuration-management tools for the affected file.
2. Save its current content, owner/mode and relevant extended attributes outside the transaction store.
3. Inspect the transaction's `entries/` backup and recorded fingerprints. Do not edit the journal casually.
4. Decide whether the outside edit or the original is correct; recover manually with independent backups, or restore the exact expected post-transaction file and rerun undo.
5. Audit again and retain the transaction as evidence.

Critical state writes flush their files and parent directories through stock `sync FILE` before reporting completion. Backups and prepared transaction records are flushed before target replacement; target data is flushed before rename and its parent directory afterward. This improves crash ordering, but **real power-cut recovery and concurrent changes by unrelated tools are not validated**. Keep independent backups and do not use it as a production transaction system. SHA-256 fingerprints cover file bytes/UID/GID/mode, not every ACL/xattr; `cp -a` preserves available metadata, but restoration of every filesystem-specific attribute has not been validated.

## Baselines and drift

`baseline create` hashes fixed account/configuration paths and immediate files in sudoers.d, sshd_config.d, cron.d and sysctl.d. It also includes root authorized_keys and direct `/home/*/.ssh/authorized_keys` files where accessible. Supported live `/etc` links record their link target and target fingerprint; offline links that could escape a mounted image are rejected. Active auth.log, syslog and kern.log track ownership/mode so routine writes do not alert. Rotated log files retain content hashes. It does not scan all disks or users with nonstandard home directories. It currently omits listeners, enabled services, runtime firewall rules, timers, all SUID files and full log history.

Inventory failures prevent baseline replacement and drift conclusions. Manifests and their root are stored together in a generation directory, activated through an atomic pointer. Replacement requires `--replace`. Drift reads snapshots and produces path-only summaries. Offline symlinks escaping the supplied root are rejected. For full coverage, use root and review the inventory against the machine's role.

## Alerts

Create a private configuration deliberately. This is data, not a shell script; no variable expansion is performed. Keep tokens out of shell history where possible and set both the directory and file permissions before entering secrets.

Example `/etc/sentrybash/alerts.conf`:

```ini
enabled=yes
channel=webhook
url=https://your-monitoring-endpoint.example/replace-with-your-private-path
minimum_severity=high
interval_seconds=300
```

Supported channels: `webhook`, `slack`, `discord`, `telegram`, `email`. Slack/webhook use a JSON `text` field; Discord uses `content`. For Telegram set `telegram_token` and `telegram_chat_id` instead of `url`. For email set `email=user@example.com`; a compatible mail command must be installed. No command, variable, substitution or include is executed from configuration.

HTTPS delivery is bounded to 10 seconds with a 5-second connection timeout; redirects are rejected. Credentials are kept out of process arguments and diagnostics. Alert payloads contain summary messages rather than account hashes, keys or file contents. Duplicate channel/severity/message combinations are suppressed for the interval. Severity filtering also applies to test alerts. Successful transport status is not proof a human received the message. Email delivery semantics depend on the installed mail implementation.

`sentrybash watch test-alert` sends a real configured test message: invoke it only after reviewing the destination. `watch once` sends an alert on drift, resource and failed-SSH-login anomalies when enabled. `watch sample` is read-only and makes no state writes or notifications. The monitor does not perform auto-bans, top-process attribution, rich authentication-event analysis or a heartbeat.

## Scheduled monitoring

The `.deb` includes watch and daily digest service/timer units, with both timers disabled at install. No installation script starts them. First create a baseline and run `watch once` manually. Review unit sandboxing for the host and optionally validate it with `systemd-analyze verify` / `systemd-analyze security` after package installation.

To opt in deliberately:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now sentrybash-watch.timer
systemctl status sentrybash-watch.timer
journalctl -u sentrybash-watch.service
```

Disable with `sudo systemctl disable --now sentrybash-watch.timer`. The unit needs root filesystem read access and a private writable state directory. A booted Ubuntu 24.04 disposable VM passed baseline creation, timer/service operation and `systemd-analyze security` (exposure score 3.7). Other distributions and sustained operation still need validation.

## Event verification

`events verify` checks entry hashes, links, sequence numbers and a separate local tail anchor. `events show` verifies before showing the JSON lines. Editing, reordering, removing a middle entry or truncating the tail without updating the anchor is detectable. An interrupted append can also produce an anchor mismatch; this is reported, not repaired silently.

An attacker who controls both the log and local anchor can forge a chain. Export the reported anchor to independent storage for stronger evidence. Anchors are not signatures. Reports, alerts and log retention settings do not certify compliance or prove off-host storage location.

## Release integrity

`dist/SHA256SUMS` covers the standalone script. Obtain the expected checksum through an independent trusted channel, then use `sentrybash doctor --expected-sha256 HEX`. This validates the entry-point bytes only; for modular source it does not validate libraries. For a standalone build all bundled code is in that entry point. A checksum distributed beside a compromised file is not a signature. Signed releases remain planned.

Event append currently verifies the full chain each time, so cost grows linearly with retained events. Rotation/checkpoints remain required before sustained large logs.

## Prometheus textfile export

Run `sentrybash audit --prometheus /path/to/sentrybash.prom` to atomically replace a snapshot, or use `--prometheus -` for standard output. The textfile contains the weighted score, per-category scores, and the number of controls in each result state. A fully waived scope has a score of NaN. An audit with UNKNOWN evidence still writes its metrics and returns 2. Invalid arguments leave the previous snapshot intact.

Select one consistent audit scope per collector. Run the export as an account whose private output the collector can read, such as the collector account itself. A dedicated node_exporter textfile directory can collect the snapshot. SentryBash opens no listening port. [node_exporter textfile collector](https://github.com/prometheus/node_exporter#textfile-collector)

Evidence coverage counts selected, unwaived controls with a PASS or FAIL result. The percentage is unweighted and rounded down. A host can have 100% coverage and still fail every check. When all controls are waived, coverage is unavailable. JSON exposes both counts and the percentage in the coverage object.

## Resource and login monitoring

`watch once` samples the root filesystem's disk and inode use, available memory, and one second of CPU use. It reads failed SSH authentication messages from the last five minutes of the systemd journal. If the journal cannot be queried, it reads recent `/var/log/auth.log` lines. A burst of five failures triggers a high severity observation. The 24 hour `digest` summarizes successful monitor runs and anomalous runs. The packaged five minute watch and daily digest timers are installed disabled. Enable them deliberately after creating a baseline and reviewing the unit files.

A one second sample can miss a shorter CPU spike. The journal and auth.log fallback cover the system's SSH logs, subject to the permissions of the monitor account. The optional installed `monitor-trial.sh` records injected-event timestamps and reports five-minute detection and systemd CPU accounting from the watch service. One event of each type passed on a disposable VM; the full 24-hour, ten-event-per-type acceptance run remains open.

## Guarded SSH password-authentication change

`ssh-guard` is separate from ordinary `harden`. It requires the installed package, root, a live SSH session with `SSH_CONNECTION` preserved through sudo, an existing authorized key for the invoking account, and explicit `--key-verified --console-ready` assertions. It stages a transaction, arms a persistent deadline timer and a boot recovery service before writing `/etc/ssh/sshd_config.d/00-sentrybash-password-auth.conf`, validates `sshd -t` and the effective policy for the current connection, then reloads SSH. It never changes firewall rules.

The default deadline is 120 seconds. `ssh-guard confirm` accepts only the same sudo account from a different SSH connection before expiry. A timer expiry or reboot restores the original file and reloads SSH; `undo` also reloads when reverting a confirmed SSH transaction. A rollback conflict leaves the marker for operator recovery rather than overwriting an outside edit. Test on a disposable VM with an independent console first. See [VM gates](VM-GATES.md) for the remaining release matrix.
