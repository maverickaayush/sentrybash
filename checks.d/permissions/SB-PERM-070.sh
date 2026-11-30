# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-070
title='/etc/ufw ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter network and remote access.'
remediation='Inspect ownership and remove excess permissions on /etc/ufw after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/ufw 755 directory; }
