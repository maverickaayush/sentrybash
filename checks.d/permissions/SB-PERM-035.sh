# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-035
title='/etc/environment ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter privileged command execution.'
remediation='Inspect ownership and remove excess permissions on /etc/environment after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/environment 644; }
