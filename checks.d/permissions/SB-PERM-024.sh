# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-024
title='/usr/share/keyrings ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter package installation.'
remediation='Inspect ownership and remove excess permissions on /usr/share/keyrings after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /usr/share/keyrings 755 directory; }
