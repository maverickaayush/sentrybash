# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-049
title='/etc/sysctl.conf ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter service startup.'
remediation='Inspect ownership and remove excess permissions on /etc/sysctl.conf after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/sysctl.conf 644; }
