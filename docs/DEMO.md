# Live demo: workstation, one SSH host, monitoring, three-host fixes

Run the menu from `/home/aayush-yadav/sentrybash` on the workstation.

| Role | SSH destination | Login |
|---|---|---|
| Physical server | `tenebris@10.12.93.127` | SSH key; server sudo password for fixes |
| VM 1 | `sentrylab@sentrybash-lab` | SSH key; lab sudo needs no password |
| VM 2 | `sentrylab@sentrybash-vm-01` | SSH key; lab sudo needs no password |

Both VMs run under QEMU on the Tenebris laptop/server at `10.12.93.127`; they are guests on that machine, not on the workstation running this menu. The two VMs do not need SSH passwords from this workstation. Their serial-console username is `sentrylab`; retrieve the generated console password in your own terminal with `ssh tenebris@10.12.93.127 'cat ~/sentrybash-vm-lab/console-password'`. Use the physical server's sudo password you already used for installation. Enter passwords only at SSH/sudo prompts, never in a destination field.

## Prepare just before the demo

The physical server's installed package supports `SB-PERM-069`; its dry run previews `/etc/nftables.conf mode 755 -> 644` without changing the file. The AUTO/MANUAL picker runs on the workstation controller. A newer package with the same fix and the updated picker is staged on the server, but installing it there is not needed for this demo.

Confirm the three targets respond. Their hostnames should be `tenebris-server`, `sentrybash-lab`, and `sentrybash-vm-01`:

```bash
ssh tenebris@10.12.93.127 hostname
ssh sentrylab@sentrybash-lab hostname
ssh sentrylab@sentrybash-vm-01 hostname
```

Stage one reversible finding on each disposable VM. Mode `664` adds root-group write access, which the checks flag. The commands change permissions only, not file contents:

```bash
ssh sentrylab@sentrybash-lab 'sudo chmod 664 /etc/shells'
ssh sentrylab@sentrybash-vm-01 'sudo chmod 664 /etc/shells'
```

The workstation, physical server and first VM already have `/etc/nftables.conf` mode `755`, a real `SB-PERM-069` failure. The guided fix restricts it to `644`; it does not edit or reload firewall rules. If you stop before fixing the VMs, restore their modes with `ssh sentrylab@sentrybash-lab 'sudo chmod 644 /etc/shells'` and `ssh sentrylab@sentrybash-vm-01 'sudo chmod 644 /etc/shells'`.

## Exact menu order

Start `./sentrybash.sh interactive`.

### 1. Workstation audit and fix

1. Main menu **1 → 3 Save HTML**. Accept the default report path; choose **Y** to open it. Exit `2` can mean UNKNOWN results even when the report saved.
2. Main menu **1 → 6 Record for history**. This is the before record.
3. Main menu **1 → 5 Review failures / fix**. Enter your workstation sudo password. Choose the number beside **`SB-PERM-069 AUTO`**, read the mode preview, then type **`APPLY`**. The re-audit should print `SB-PERM-069 FAIL -> PASS`. Choose **Y** to save/open the updated HTML report.
4. Main menu **1 → 6 Record for history** again for the after record.

### 2. One SSH machine audit and fix

Main menu **2**. Destination `sentrylab@sentrybash-lab`; accept port `22`; report directory `/home/aayush-yadav/sentrybash-demo-single`. Choose **Y** to create HTML and **Y** to open it. At the per-machine menu choose **1 Preview/apply a supported file fix**. The failed checks are listed as **AUTO** or **MANUAL**. First choose the number beside **`SB-MNT-003 MANUAL`** to show its mount-specific guidance, then choose the number beside **`SB-PERM-069 AUTO`**. Check the preview says `/etc/nftables.conf mode 755 -> 644`, then type **`APPLY`**. SentryBash re-audits the VM and prints the finding change. Choose **Y**, then **Y** to open the updated HTML.

### 3. Remote monitoring sample

Main menu **3**. Destination `sentrylab@sentrybash-lab`; port `22`; report directory `/home/aayush-yadav/sentrybash-demo-monitor`; choose **1 One sample**. It checks CPU, memory, disk, inode and recent failed-SSH activity against alert thresholds, then saves any anomaly or “No resource or login anomaly observed.” It does not display raw utilization. Choice **2** is a foreground 24-hour trial that repeats samples every five minutes; it keeps the command running, so use one sample in the live presentation.

### 4. Audit three machines and fix one finding on each

1. Main menu **4**, count **3**. Enter `tenebris@10.12.93.127`, `sentrylab@sentrybash-lab`, `sentrylab@sentrybash-vm-01` in that order; accept port `22` each time. Choose **3** simultaneous audits and report directory `/home/aayush-yadav/sentrybash-demo-fleet`. Choose **Y** to make HTML and **Y** to open it.
2. Choose machine **1** (physical server) → fix **1** → the number beside **`SB-PERM-069 AUTO`**. Enter the physical server's sudo password at its prompt. Verify `/etc/nftables.conf mode 755 -> 644`, type **`APPLY`**, and enter the sudo password again if prompted.
3. Choose machine **2** → fix **1** → the number beside **`SB-PERM-019 AUTO`**. Verify `/etc/shells mode 664 -> 644`; type **`APPLY`**. Repeat for machine **3** with `SB-PERM-019`.
4. Choose machine **0** to finish. SentryBash re-audits all three and creates `summary-before.json`, `summary.json`, and `comparison.html` in the fleet report directory. Choose **Y** to open the comparison. The selected findings should change from FAIL to PASS.

### 5. Local audit history

Main menu **5** lists the two workstation audit records from step 1 with timestamps and scores. Single-SSH and fleet reports remain in their separate report directories; menu 5 is personal local audit history.

### Optional: VM safety lab (menu 6)

You can skip menu **6** in the presentation. It manages disposable QEMU VMs: start a prepared local image, list local slots, open a serial console, or stop a slot. Its purpose is to create isolated machines for trying risky checks and SSH changes with a recovery console. Your demo VMs already run on the Tenebris laptop/server, so menu 6 does not start or manage those remote guest slots from the workstation. Open either console through the host with `ssh -tt tenebris@10.12.93.127 'screen -r sentrybash-lab'` or `ssh -tt tenebris@10.12.93.127 'screen -r sentrybash-vm-01'`; detach with **Ctrl-A, D**. The console is available if an SSH experiment needs recovery.

### 7. Checks, monitoring, records and evidence

Main menu **7** opens guided submenus. Show **7 → 1 → 1** for check categories, **7 → 1 → 3** to explain `SB-PERM-069`, and **7 → 3 → 2** to compare the two local audit IDs from menu 5 (accept `latest` for the after ID). **7 → 2** has local baseline, drift, watch, digest and event tools. **7 → 3** also exports/verifies evidence and reviews signed packets. **7 → 4** manages expiring waivers. **7 → 5** shows local file-fix transactions and undo. Undo there affects the workstation's last local change.

## What the demo establishes

This sequence shows the 159-check audit, browser reports, previewed and reversible permission fixes, one-host SSH audit, remote monitoring threshold sample, three-host parallel audit, before/after comparison, local history, and guided evidence tools. UNKNOWN means insufficient evidence or human review; the selected permission findings give clear FAIL → PASS examples. The physical server's SSH settings and firewall rules are not changed.
