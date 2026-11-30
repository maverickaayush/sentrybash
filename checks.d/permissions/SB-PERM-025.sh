# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-025
title='/var/lib/dpkg/status ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter package installation.'
remediation='Inspect ownership and remove excess permissions on /var/lib/dpkg/status after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /var/lib/dpkg/status 644; }
