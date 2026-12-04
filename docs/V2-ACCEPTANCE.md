# v2 proposal acceptance status

Source: `SentryBash_Idea_Proposal_CSET213_v2.docx` supplied by the project owner. This status is based on the 0.8.0 implementation and distinguishes executable features from measurements that still need to be made.

## Implemented

- The audit covers the eight named areas and five additional categories. It has 159 checks, weighted scoring, categorized reports and machine-readable outputs.
- The firewall audit reads an active ufw, nftables or iptables input policy. Its checks for IPv6 completeness and SSH access require human or VM review when a simple status cannot establish safety.
- Sixteen guided file fixes have a dry run, timestamped transaction, checksum fingerprints and `undo --last`.
- A guarded SSH password-authentication change has a timed rollback, reboot recovery, distinct-session confirmation and conflict-aware undo. Focused tests passed on one Ubuntu 24.04 disposable VM with an independent console.
- Read-only remote audit, local before/after status comparison, three-host parallel inventory collection and a guided terminal menu are implemented. The remote audit used an interactive password first, then a verified key login. The menu can audit, preview/apply a supported fix on selected VMs, re-audit and open a before/after HTML report.
- Three full 159-check audits on a booted 2-vCPU/2-GiB Ubuntu 24.04 VM took 8.680–8.845 seconds end to end, meeting the proposal's under-10-second target on that reference VM.
- Two disposable Ubuntu VMs passed a controlled `SB-PERM-019` mode-fix exercise: FAIL/score 0 before, preview and transaction, PASS/score 100 afterward. SSH remained active on port 22 and no failed systemd units were reported.
- `watch once` records file drift, disk and inode use, a one-second CPU sample, memory use and recent SSH authentication failures. The failed-login collector queries the journal and falls back to auth.log when the journal is unavailable. `digest` reads the past 24 hours of monitor observations. Packaged watch and digest timers are installed disabled.
- CI runs `audit --fail-under` against passing and failing fixtures. The failing fixture must exit 1.

## Acceptance work still open

- Validation of append-only log policy against the active log backend and rotation service on each target distribution. The catalogue checks auth.log when present, and the baseline tracks rotated auth.log, syslog and kern.log files.
- Exact control mappings verified against the licensed CIS benchmark editions for Ubuntu 22.04, Ubuntu 24.04 and Debian 12.
- Broader guarded SSH coverage on Ubuntu 22.04 and Debian 12, custom ports, IPv6, Match blocks, reload and storage failures, and additional reboot/power-loss cases. The sixteen guided fixes cover one persistent ASLR drop-in and fifteen permission restrictions; the SSH guard is a separate targeted workflow.
- A score improvement and unchanged listening ports and unit health after hardening on the remaining booted reference distributions. The controlled Ubuntu 24.04 VM exercise passed on two guests; Ubuntu 22.04 and Debian 12 booted VM exercises remain open.
- Timer operation on Ubuntu 22.04 and Debian 12 VMs. The packaged watch/digest timers ran successfully on the Ubuntu 24.04 VM; active logs were adjusted to track metadata so normal writes do not create constant drift.
- Ten injected events for each of CPU, memory and failed SSH logins, measured against detection within five minutes.
- A continuous 24-hour monitor run with average CPU overhead below 2%, measured using systemd CPU accounting.

The current monitoring thresholds are 90% for CPU, memory, disk and inode use, and five failed SSH log messages in the last five minutes. A one-second CPU sample can miss a shorter spike. Tune and validate thresholds against the reference VMs before marking Objective 3 complete.
