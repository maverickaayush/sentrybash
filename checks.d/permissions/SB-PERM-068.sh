# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-068
title='/etc/ssh/sshd_config.d ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter network and remote access.'
remediation='Inspect ownership and remove excess permissions on /etc/ssh/sshd_config.d after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/ssh/sshd_config.d 755 directory; }
