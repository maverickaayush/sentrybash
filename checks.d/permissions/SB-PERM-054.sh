# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-054
title='/etc/systemd/journald.conf ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter logging and scheduled jobs.'
remediation='Inspect ownership and remove excess permissions on /etc/systemd/journald.conf after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/systemd/journald.conf 644; }
