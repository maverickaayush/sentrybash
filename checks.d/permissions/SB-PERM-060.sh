# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-060
title='/etc/cron.weekly ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter logging and scheduled jobs.'
remediation='Inspect ownership and remove excess permissions on /etc/cron.weekly after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/cron.weekly 755 directory; }
