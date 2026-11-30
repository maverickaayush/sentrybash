# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-050
title='/etc/sysctl.d ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter service startup.'
remediation='Inspect ownership and remove excess permissions on /etc/sysctl.d after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/sysctl.d 755 directory; }
