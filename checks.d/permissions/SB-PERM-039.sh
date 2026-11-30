# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-039
title='/usr/local/bin ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter privileged command execution.'
remediation='Inspect ownership and remove excess permissions on /usr/local/bin after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /usr/local/bin 755 directory; }
