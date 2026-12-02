# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-018
title='/etc/nsswitch.conf ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter authentication and account policy.'
remediation='Inspect ownership and remove excess permissions on /etc/nsswitch.conf after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
risk=safe
fix_kind=mode
fix_path=/etc/nsswitch.conf
fix_mode=644
audit() { check_file_policy /etc/nsswitch.conf 644; }
