# v2 proposal acceptance status

Source: `SentryBash_Idea_Proposal_CSET213_v2.docx` supplied by the project owner. This status is based on the 0.6.0 implementation and distinguishes executable features from measurements that still need to be made.

## Implemented

- The audit covers the eight named areas and five additional categories. It has 159 checks, weighted scoring, categorized reports and machine-readable outputs.
- The firewall audit reads an active ufw, nftables or iptables input policy. Its checks for IPv6 completeness and SSH access require human or VM review when a simple status cannot establish safety.
- A confirmed file fix has a dry run, timestamped transaction, checksum fingerprints and `undo --last`.
- `watch once` records file drift, disk and inode use, a one-second CPU sample, memory use and recent SSH authentication failures. The failed-login collector queries the journal and falls back to auth.log when the journal is unavailable. `digest` reads the past 24 hours of monitor observations. Packaged watch and digest timers are installed disabled.
- CI runs `audit --fail-under` against passing and failing fixtures. The failing fixture must exit 1.

## Acceptance work still open

- Validation of append-only log policy against the active log backend and rotation service on each target distribution. The catalogue checks auth.log when present, and the baseline tracks rotated auth.log, syslog and kern.log files.
- Exact control mappings verified against the licensed CIS benchmark editions for Ubuntu 22.04, Ubuntu 24.04 and Debian 12.
- Fourteen additional transaction-backed remediations, including guarded SSH changes with a proven reconnect path, `sshd -t`, key availability and a timed automatic rollback. The current automated fix only writes a persistent ASLR drop-in.
- A score improvement and unchanged listening ports and unit health after hardening on each booted reference VM. Container tests validate file and CLI behavior but cannot establish this result.
- Installation and operation of the timers on booted VMs.
- Ten injected events for each of CPU, memory and failed SSH logins, measured against detection within five minutes.
- A continuous 24-hour monitor run with average CPU overhead below 2%, measured using systemd CPU accounting.
- The audit timing claim repeated on a 2 vCPU, 2 GB VM.

The current monitoring thresholds are 90% for CPU, memory, disk and inode use, and five failed SSH log messages in the last five minutes. A one-second CPU sample can miss a shorter spike. Tune and validate thresholds against the reference VMs before marking Objective 3 complete.
