# Initial check catalogue

159 entries are implemented. An entry may return UNKNOWN where its evidence or human review is unavailable. Exact CIS mappings remain unverified. SSH probes cover global effective configuration; firewall policy/IPv6/reconnect safety, listener necessity, time provenance and retention need review.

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
| SB-LOG-005 | logs | Authentication log has append-only attribute |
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
| SB-PERM-005 | permissions | /etc/pam.d ownership and write access |
| SB-PERM-006 | permissions | /etc/pam.d/common-auth ownership and write access |
| SB-PERM-007 | permissions | /etc/pam.d/common-account ownership and write access |
| SB-PERM-008 | permissions | /etc/pam.d/common-session ownership and write access |
| SB-PERM-009 | permissions | /etc/pam.d/common-password ownership and write access |
| SB-PERM-010 | permissions | /etc/pam.d/sudo ownership and write access |
| SB-PERM-011 | permissions | /etc/pam.d/login ownership and write access |
| SB-PERM-012 | permissions | /etc/pam.d/sshd ownership and write access |
| SB-PERM-013 | permissions | /etc/login.defs ownership and write access |
| SB-PERM-014 | permissions | /etc/security ownership and write access |
| SB-PERM-015 | permissions | /etc/security/access.conf ownership and write access |
| SB-PERM-016 | permissions | /etc/security/limits.conf ownership and write access |
| SB-PERM-017 | permissions | /etc/security/limits.d ownership and write access |
| SB-PERM-018 | permissions | /etc/nsswitch.conf ownership and write access |
| SB-PERM-019 | permissions | /etc/shells ownership and write access |
| SB-PERM-020 | permissions | /etc/apt ownership and write access |
| SB-PERM-021 | permissions | /etc/apt/apt.conf.d ownership and write access |
| SB-PERM-022 | permissions | /etc/apt/sources.list.d ownership and write access |
| SB-PERM-023 | permissions | /etc/apt/trusted.gpg.d ownership and write access |
| SB-PERM-024 | permissions | /usr/share/keyrings ownership and write access |
| SB-PERM-025 | permissions | /var/lib/dpkg/status ownership and write access |
| SB-PERM-026 | permissions | /var/lib/dpkg/info ownership and write access |
| SB-PERM-027 | permissions | /etc/dpkg/dpkg.cfg ownership and write access |
| SB-PERM-028 | permissions | /etc/dpkg/dpkg.cfg.d ownership and write access |
| SB-PERM-029 | permissions | /etc/sudo.conf ownership and write access |
| SB-PERM-030 | permissions | /etc/sudoers ownership and write access |
| SB-PERM-031 | permissions | /etc/sudoers.d ownership and write access |
| SB-PERM-032 | permissions | /etc/profile ownership and write access |
| SB-PERM-033 | permissions | /etc/profile.d ownership and write access |
| SB-PERM-034 | permissions | /etc/bash.bashrc ownership and write access |
| SB-PERM-035 | permissions | /etc/environment ownership and write access |
| SB-PERM-036 | permissions | /etc/ld.so.conf ownership and write access |
| SB-PERM-037 | permissions | /etc/ld.so.conf.d ownership and write access |
| SB-PERM-038 | permissions | /etc/ld.so.cache ownership and write access |
| SB-PERM-039 | permissions | /usr/local/bin ownership and write access |
| SB-PERM-040 | permissions | /usr/local/sbin ownership and write access |
| SB-PERM-041 | permissions | /etc/systemd/system ownership and write access |
| SB-PERM-042 | permissions | /etc/systemd/system.conf ownership and write access |
| SB-PERM-043 | permissions | /usr/lib/systemd/system ownership and write access |
| SB-PERM-044 | permissions | /etc/init.d ownership and write access |
| SB-PERM-045 | permissions | /etc/default ownership and write access |
| SB-PERM-046 | permissions | /etc/modules ownership and write access |
| SB-PERM-047 | permissions | /etc/modules-load.d ownership and write access |
| SB-PERM-048 | permissions | /etc/modprobe.d ownership and write access |
| SB-PERM-049 | permissions | /etc/sysctl.conf ownership and write access |
| SB-PERM-050 | permissions | /etc/sysctl.d ownership and write access |
| SB-PERM-051 | permissions | /etc/fstab ownership and write access |
| SB-PERM-052 | permissions | /etc/logrotate.conf ownership and write access |
| SB-PERM-053 | permissions | /etc/logrotate.d ownership and write access |
| SB-PERM-054 | permissions | /etc/systemd/journald.conf ownership and write access |
| SB-PERM-055 | permissions | /etc/rsyslog.conf ownership and write access |
| SB-PERM-056 | permissions | /etc/rsyslog.d ownership and write access |
| SB-PERM-057 | permissions | /etc/anacrontab ownership and write access |
| SB-PERM-058 | permissions | /etc/cron.d ownership and write access |
| SB-PERM-059 | permissions | /etc/cron.daily ownership and write access |
| SB-PERM-060 | permissions | /etc/cron.weekly ownership and write access |
| SB-PERM-061 | permissions | /etc/cron.monthly ownership and write access |
| SB-PERM-062 | permissions | /etc/hosts ownership and write access |
| SB-PERM-063 | permissions | /etc/host.conf ownership and write access |
| SB-PERM-064 | permissions | /etc/network/interfaces ownership and write access |
| SB-PERM-065 | permissions | /etc/network/interfaces.d ownership and write access |
| SB-PERM-066 | permissions | /etc/ssh ownership and write access |
| SB-PERM-067 | permissions | /etc/ssh/sshd_config ownership and write access |
| SB-PERM-068 | permissions | /etc/ssh/sshd_config.d ownership and write access |
| SB-PERM-069 | permissions | /etc/nftables.conf ownership and write access |
| SB-PERM-070 | permissions | /etc/ufw ownership and write access |
| SB-PERM-071 | permissions | /etc/systemd/network ownership and write access |
| SB-KERN-005 | kernel | kernel.dmesg_restrict policy |
| SB-KERN-006 | kernel | kernel.yama.ptrace_scope policy |
| SB-KERN-007 | kernel | kernel.kptr_restrict policy |
| SB-KERN-008 | kernel | fs.suid_dumpable policy |
| SB-KERN-009 | kernel | kernel.sysrq policy |
| SB-KERN-010 | kernel | net.ipv4.tcp_syncookies policy |
| SB-KERN-011 | kernel | net.ipv4.icmp_echo_ignore_broadcasts policy |
| SB-KERN-012 | kernel | net.ipv4.icmp_ignore_bogus_error_responses policy |
| SB-KERN-013 | kernel | net.ipv6.conf.all.accept_redirects policy |
| SB-KERN-014 | kernel | net.ipv6.conf.default.accept_source_route policy |
| SB-KERN-015 | kernel | net.ipv4.conf.all.send_redirects policy |
| SB-SSH-005 | ssh | hostbasedauthentication global policy |
| SB-SSH-006 | ssh | ignorerhosts global policy |
| SB-SSH-007 | ssh | permituserenvironment global policy |
| SB-SSH-008 | ssh | x11forwarding global policy |
| SB-SSH-009 | ssh | allowagentforwarding global policy |
| SB-SSH-010 | ssh | allowtcpforwarding global policy |
| SB-SSH-011 | ssh | permittunnel global policy |
| SB-SSH-012 | ssh | gatewayports global policy |
| SB-SSH-013 | ssh | strictmodes global policy |
| SB-SSH-014 | ssh | pubkeyauthentication global policy |
| SB-SSH-015 | ssh | permituserrc global policy |
| SB-CTR-001 | containers | Restrict access to /etc/docker/daemon.json |
| SB-CTR-002 | containers | Restrict access to /etc/containerd/config.toml |
| SB-CTR-003 | containers | Restrict access to /etc/containers/registries.conf |
| SB-CTR-004 | containers | Restrict access to /etc/containers/policy.json |
| SB-CTR-005 | containers | Restrict access to /etc/containers/storage.conf |
| SB-CTR-006 | containers | Restrict access to /etc/docker/certs.d |
| SB-CRED-001 | credentials | Restrict access to /etc/ssh/ssh_host_ed25519_key |
| SB-CRED-002 | credentials | Restrict access to /etc/ssh/ssh_host_rsa_key |
| SB-CRED-003 | credentials | Restrict access to /etc/ssh/ssh_host_ecdsa_key |
| SB-CRED-004 | credentials | Restrict access to /root/.ssh/id_ed25519 |
| SB-CRED-005 | credentials | Restrict access to /root/.ssh/id_rsa |
| SB-CRED-006 | credentials | Restrict access to /root/.docker/config.json |
| SB-CRED-007 | credentials | Restrict access to /root/.kube/config |
| SB-CRED-008 | credentials | Restrict access to /etc/apt/auth.conf |
| SB-MNT-001 | mounts | /dev/shm restricts device special files |
| SB-MNT-002 | mounts | /dev/shm restricts set-ID privilege changes |
| SB-MNT-003 | mounts | /dev/shm restricts direct program execution |
| SB-MNT-004 | mounts | /tmp restricts device special files |
| SB-MNT-005 | mounts | /tmp restricts set-ID privilege changes |
| SB-MNT-006 | mounts | /tmp restricts direct program execution |
| SB-MNT-007 | mounts | /var/tmp restricts device special files |
| SB-MNT-008 | mounts | /var/tmp restricts set-ID privilege changes |
| SB-MNT-009 | mounts | /var/tmp restricts direct program execution |
| SB-MNT-010 | mounts | /proc restricts device special files |
| SB-MNT-011 | mounts | /proc restricts set-ID privilege changes |
| SB-MNT-012 | mounts | /proc restricts direct program execution |
| SB-MNT-013 | mounts | /sys restricts device special files |
| SB-MNT-014 | mounts | /sys restricts set-ID privilege changes |
| SB-MNT-015 | mounts | /sys restricts direct program execution |

Use `sentrybash explain ID` for expectations, remediation and risk. Fifteen checks have guided fixes. Fourteen restrict permissions on root-owned files, and SB-KERN-003 writes a persistent ASLR drop-in without runtime activation.
