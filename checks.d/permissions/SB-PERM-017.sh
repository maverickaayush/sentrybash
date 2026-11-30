# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-017
title='/etc/security/limits.d ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter authentication and account policy.'
remediation='Inspect ownership and remove excess permissions on /etc/security/limits.d after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/security/limits.d 755 directory; }
