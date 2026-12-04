# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-069
title='/etc/nftables.conf ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 644'
why='Changes here can alter network and remote access.'
remediation='Inspect ownership and remove excess permissions on /etc/nftables.conf after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
risk=safe
fix_kind=mode
fix_path=/etc/nftables.conf
fix_mode=644
audit() { check_file_policy /etc/nftables.conf 644; }
