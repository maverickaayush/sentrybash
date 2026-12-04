# Live demo: workstation, one SSH host, monitoring, three-host fixes

Run the menu from the project checkout on the workstation.

| Role | SSH destination | Login |
|---|---|---|
| Physical server | `SERVER_USER@SERVER_HOST` | SSH key; server sudo password for fixes |
| VM 1 | `VM1_USER@VM1_HOST` | SSH key; lab sudo credentials |
| VM 2 | `VM2_USER@VM2_HOST` | SSH key; lab sudo credentials |

The VMs run under QEMU on the server host, not on the workstation running this menu. Fill in the SSH aliases or `USER@HOST` values for your own lab. Retrieve console credentials through your own trusted channel. Enter passwords only at SSH/sudo prompts, never in a destination field.

## Prepare just before the demo

Install the current package on the physical server before the demo if you want to apply fixes there. Confirm its `SB-PERM-069` dry run shows `/etc/nftables.conf mode 755 -> 644` without changing the file. The AUTO/MANUAL picker runs on the workstation controller.

Confirm the three targets respond and note their hostnames:

```bash
ssh SERVER_USER@SERVER_HOST hostname
ssh VM1_USER@VM1_HOST hostname
ssh VM2_USER@VM2_HOST hostname
```

Stage one reversible finding on each disposable VM. Mode `664` adds root-group write access, which the checks flag. The commands change permissions only, not file contents:

```bash
ssh VM1_USER@VM1_HOST 'sudo chmod 664 /etc/shells'
ssh VM2_USER@VM2_HOST 'sudo chmod 664 /etc/shells'
```

Stage a real `SB-PERM-069` finding on any host where `/etc/nftables.conf` is mode `755`. The guided fix restricts it to `644`; it does not edit or reload firewall rules. If you stop before fixing the VMs, restore their modes with `ssh VM1_USER@VM1_HOST 'sudo chmod 644 /etc/shells'` and `ssh VM2_USER@VM2_HOST 'sudo chmod 644 /etc/shells'`.

## Exact menu order

Start `./sentrybash.sh interactive`.

### 1. Workstation audit and fix

1. Main menu **1 → 3 Save HTML**. Accept the default report path; choose **Y** to open it. Exit `2` can mean UNKNOWN results even when the report saved.
2. Main menu **1 → 6 Record for history**. This is the before record.
3. Main menu **1 → 5 Review failures / fix**. Enter your workstation sudo password. Choose the number beside **`SB-PERM-069 AUTO`**, read the mode preview, then type **`APPLY`**. The re-audit should print `SB-PERM-069 FAIL -> PASS`. Choose **Y** to save/open the updated HTML report.
4. Main menu **1 → 6 Record for history** again for the after record.

### 2. One SSH machine audit and fix

Main menu **2**. Enter `VM1_USER@VM1_HOST`; accept port `22`; choose a private report directory. Choose **Y** to create HTML and **Y** to open it. At the per-machine menu choose **1 Preview/apply a supported file fix**. Failed checks appear as **AUTO** or **MANUAL**. Select a manual finding to read guidance, then select `SB-PERM-069 AUTO`. Review the mode preview and type **`APPLY`**. SentryBash re-audits the VM and offers the updated HTML.

### 3. Remote monitoring sample

Main menu **3**. Enter `VM1_USER@VM1_HOST`, port `22`, and a private report directory; choose **1 One sample**. It checks CPU, memory, disk, inode and recent failed-SSH activity against alert thresholds, then saves any anomaly or “No resource or login anomaly observed.” Choice **2** is a foreground 24-hour trial that repeats samples every five minutes.

### 4. Audit three machines and fix one finding on each

1. Main menu **4**, count **3**. Enter `SERVER_USER@SERVER_HOST`, `VM1_USER@VM1_HOST`, and `VM2_USER@VM2_HOST`; accept port `22` each time. Choose **3** simultaneous audits and a private report directory. Choose **Y** to make HTML and **Y** to open it.
2. Choose machine **1** (physical server) → fix **1** → the number beside **`SB-PERM-069 AUTO`**. Enter the physical server's sudo password at its prompt. Verify `/etc/nftables.conf mode 755 -> 644`, type **`APPLY`**, and enter the sudo password again if prompted.
3. Choose machine **2** → fix **1** → the number beside **`SB-PERM-019 AUTO`**. Verify `/etc/shells mode 664 -> 644`; type **`APPLY`**. Repeat for machine **3** with `SB-PERM-019`.
4. Choose machine **0** to finish. SentryBash re-audits all three and creates `summary-before.json`, `summary.json`, and `comparison.html` in the fleet report directory. Choose **Y** to open the comparison. The selected findings should change from FAIL to PASS.

### 5. Local audit history

Main menu **5** lists the two workstation audit records from step 1 with timestamps and scores. Single-SSH and fleet reports remain in their separate report directories; menu 5 is personal local audit history.

To demonstrate rollback after the before/after comparison, audit a VM again with menu **2**, then choose **4 Undo a recorded fix**. The menu shows transaction IDs and status. Enter the ID of the committed demo fix, type **`UNDO`**, and show the follow-up audit returning that finding to FAIL. On the workstation, **7 → 5 → 2** shows local transaction history and **7 → 5 → 3** undoes the last local change.

### Optional: VM safety lab (menu 6)

You can skip menu **6** in the presentation. It manages disposable QEMU VMs: start a prepared local image, list local slots, open a serial console, or stop a slot. Its purpose is to create isolated machines for trying risky checks and SSH changes with a recovery console. Your demo VMs already run on the SSH server, so this menu does not manage those remote guest slots from the workstation. Open a guest console through the server's console session; detach with **Ctrl-A, D**.

### 7. Checks, monitoring, records and evidence

Main menu **7** opens guided submenus. Show **7 → 1 → 1** for check categories, **7 → 1 → 3** to explain `SB-PERM-069`, and **7 → 3 → 2** to compare the two local audit IDs from menu 5 (accept `latest` for the after ID). **7 → 2** has local baseline, drift, watch, digest and event tools. **7 → 3** also exports/verifies evidence and reviews signed packets. **7 → 4** manages expiring waivers. **7 → 5** shows local file-fix transactions and undo. Undo there affects the workstation's last local change.

## What the demo establishes

This sequence shows the 159-check audit, browser reports, previewed and reversible permission fixes, one-host SSH audit, remote monitoring threshold sample, three-host parallel audit, before/after comparison, local history, and guided evidence tools. UNKNOWN means insufficient evidence or human review; the selected permission findings give clear FAIL → PASS examples. The physical server's SSH settings and firewall rules are not changed.
