# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-057
title='/etc/anacrontab ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter logging and scheduled jobs.'
remediation='Inspect ownership and remove excess permissions on /etc/anacrontab after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/anacrontab 644; }
