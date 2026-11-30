# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-012
title='/etc/pam.d/sshd ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter authentication and account policy.'
remediation='Inspect ownership and remove excess permissions on /etc/pam.d/sshd after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/pam.d/sshd 644; }
