# Initial check catalogue

40 entries are implemented. An entry may return UNKNOWN where its evidence or human review is unavailable. Exact CIS mappings remain unverified. SSH probes cover global effective configuration; firewall policy/IPv6/reconnect safety, listener necessity, time provenance and retention need review.

| ID | Category | Finding |
|---|---|---|
| SB-ACCT-001 | accounts | Only root has UID zero |
| SB-ACCT-002 | accounts | Local accounts have no empty password hashes |
| SB-ACCT-003 | accounts | Local account UIDs are unique |
| SB-ACCT-004 | accounts | Local password maximum age is bounded |
| SB-CRON-001 | cron | System crontab has restricted permissions |
| SB-CRON-002 | cron | Cron directories have restricted ownership and permissions |
| SB-CRON-003 | cron | Cron access policy is explicitly restricted |
| SB-CRON-004 | cron | System cron.d job definitions are protected |
| SB-FW-001 | firewall | An inbound firewall hook is present |
| SB-FW-002 | firewall | Default inbound traffic is restricted |
| SB-FW-003 | firewall | Firewall covers IPv6 traffic |
| SB-FW-004 | firewall | Firewall preserves administrator SSH access |
| SB-KERN-001 | kernel | IPv4 ICMP redirects are disabled |
| SB-KERN-002 | kernel | IPv4 source routing is disabled |
| SB-KERN-003 | kernel | Full address space randomization is enabled |
| SB-KERN-004 | kernel | Kernel protected hardlinks and symlinks are enabled |
| SB-LOG-001 | logs | Journal events are available |
| SB-LOG-002 | logs | Persistent journal storage is provisioned |
| SB-LOG-003 | logs | Log directory permissions are restricted |
| SB-LOG-004 | logs | Log retention policy supports local evidence needs |
| SB-PATCH-001 | patching | Automatic security upgrades are configured |
| SB-PATCH-002 | patching | APT upgrade timer is active |
| SB-PATCH-003 | patching | Repository metadata is recent |
| SB-PATCH-004 | patching | No distribution reboot-required marker is pending |
| SB-PERM-001 | permissions | passwd has restricted permissions |
| SB-PERM-002 | permissions | shadow has restricted permissions |
| SB-PERM-003 | permissions | group has restricted permissions |
| SB-PERM-004 | permissions | gshadow has restricted permissions |
| SB-SVC-001 | services | Named telnet.socket unit is disabled |
| SB-SVC-002 | services | vsftpd.service unit is disabled |
| SB-SVC-003 | services | Named rsh.socket unit is disabled |
| SB-SVC-004 | services | Listening services match the host role |
| SB-SSH-001 | ssh | Direct root SSH login is disabled |
| SB-SSH-002 | ssh | SSH empty passwords are disabled |
| SB-SSH-003 | ssh | SSH authentication attempts are limited |
| SB-SSH-004 | ssh | SSH password authentication is disabled |
| SB-TIME-001 | time | Network time synchronization is enabled |
| SB-TIME-002 | time | System clock is synchronized |
| SB-TIME-003 | time | Effective time source is verified |
| SB-TIME-004 | time | Time source traceability is documented |

Use `sentrybash explain ID` for expectations, remediation and risk. The sole automatic fix is SB-KERN-003, a persistent ASLR drop-in without runtime activation.
