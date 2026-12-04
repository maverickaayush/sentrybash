# Guided remediation and scheduled monitoring

SentryBash 0.8.0 has **16 guided file fixes**. Fifteen restrict permissions on root-owned files; one writes a persistent ASLR sysctl drop-in. A check must be `FAIL` before its fix is proposed. The CLI previews each change, records a private transaction and can restore the original file through `undo`. It does not automatically fix every failing audit check.

| Check | Guided change |
|---|---|
| `SB-PERM-001` | Restrict `/etc/passwd` permissions |
| `SB-PERM-003` | Restrict `/etc/group` permissions |
| `SB-PERM-006` | Restrict `/etc/pam.d/common-auth` permissions |
| `SB-PERM-007` | Restrict `/etc/pam.d/common-account` permissions |
| `SB-PERM-008` | Restrict `/etc/pam.d/common-session` permissions |
| `SB-PERM-009` | Restrict `/etc/pam.d/common-password` permissions |
| `SB-PERM-010` | Restrict `/etc/pam.d/sudo` permissions |
| `SB-PERM-011` | Restrict `/etc/pam.d/login` permissions |
| `SB-PERM-012` | Restrict `/etc/pam.d/sshd` permissions |
| `SB-PERM-013` | Restrict `/etc/login.defs` permissions |
| `SB-PERM-015` | Restrict `/etc/security/access.conf` permissions |
| `SB-PERM-016` | Restrict `/etc/security/limits.conf` permissions |
| `SB-PERM-018` | Restrict `/etc/nsswitch.conf` permissions |
| `SB-PERM-019` | Restrict `/etc/shells` permissions |
| `SB-PERM-069` | Restrict `/etc/nftables.conf` permissions |
| `SB-KERN-003` | Write `/etc/sysctl.d/60-sentrybash-aslr.conf` for persistent ASLR policy |

Permission fixes remove mode bits beyond the check's `644` limit; they preserve file contents and do not add permissions. The ASLR drop-in does not change the running kernel immediately. `SB-MNT-003` and other mount findings are **MANUAL** because changing a live mount needs separate workload and recovery checks. The guarded SSH password-authentication workflow is separate from these 16 fixes and has a timed rollback.

## Use the guided menu

- **Local machine:** `./sentrybash.sh interactive` → **1 → 5**. Failed checks appear as `AUTO` or `MANUAL`. Select an `AUTO` finding by number, inspect the preview and type `APPLY`. The menu re-audits and compares results.
- **One SSH machine:** choose main menu **2**, audit it, then choose per-machine **1**. Select a failed `AUTO` finding by number. Sudo prompts on that machine when needed.
- **Several SSH machines:** choose main menu **4** for up to ten destinations, select each machine and its supported fix, then finish selection to re-audit the fleet and open a before/after HTML report.
- **Undo locally:** main menu **7 → 5 → 2** shows transaction history; **7 → 5 → 3** undoes the last local change.
- **Undo over SSH:** after auditing a host, choose per-machine **4 Undo a recorded fix**. Select a committed transaction ID, type `UNDO`, and re-audit. Fleet mode re-audits all selected machines after changes.

The equivalent command workflow can preview several controls together:

```bash
sudo sentrybash harden --dry-run --only SB-PERM-019,SB-PERM-069
sudo sentrybash harden --yes --only SB-PERM-019,SB-PERM-069
sudo sentrybash history
sudo sentrybash undo --last
```

Review the preview before applying. `undo` checks that the current file still matches the recorded result and refuses to overwrite an outside edit. Use `sentrybash explain CHECK-ID` for a check's expectation, evidence and remediation notes.

## Systemd monitoring

Monitoring is a separate feature. The package installs a watch timer that runs every five minutes and a daily digest timer. Both are disabled at install. First create a baseline and run one watch cycle, then opt in to the timers:

```bash
sudo sentrybash baseline create
sudo sentrybash watch once
sudo systemctl enable --now sentrybash-watch.timer sentrybash-digest.timer
systemctl list-timers --all 'sentrybash*'
systemctl show sentrybash-watch.service sentrybash-digest.service -p Id -p Result -p ExecMainStatus
```

The services are normally inactive between timer runs. A booted Ubuntu 24.04 VM has run both services successfully; broader distribution and 24-hour overhead measurements remain separate validation work. The timers observe drift and anomalies; they do not apply guided fixes.
