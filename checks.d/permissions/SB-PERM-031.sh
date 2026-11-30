# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-031
title='/etc/sudoers.d ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter privileged command execution.'
remediation='Inspect ownership and remove excess permissions on /etc/sudoers.d after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/sudoers.d 755 directory; }
