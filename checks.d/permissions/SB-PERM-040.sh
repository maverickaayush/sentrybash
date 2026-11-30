# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-040
title='/usr/local/sbin ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter privileged command execution.'
remediation='Inspect ownership and remove excess permissions on /usr/local/sbin after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /usr/local/sbin 755 directory; }
