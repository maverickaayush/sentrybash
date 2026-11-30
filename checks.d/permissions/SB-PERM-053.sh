# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-053
title='/etc/logrotate.d ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter logging and scheduled jobs.'
remediation='Inspect ownership and remove excess permissions on /etc/logrotate.d after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/logrotate.d 755 directory; }
