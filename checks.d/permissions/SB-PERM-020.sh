# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-020
title='/etc/apt ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter package installation.'
remediation='Inspect ownership and remove excess permissions on /etc/apt after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/apt 755 directory; }
