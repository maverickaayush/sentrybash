# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-067
title='/etc/ssh/sshd_config ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter network and remote access.'
remediation='Inspect ownership and remove excess permissions on /etc/ssh/sshd_config after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/ssh/sshd_config 644; }
