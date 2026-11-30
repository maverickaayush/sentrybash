# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-028
title='/etc/dpkg/dpkg.cfg.d ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter package installation.'
remediation='Inspect ownership and remove excess permissions on /etc/dpkg/dpkg.cfg.d after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /etc/dpkg/dpkg.cfg.d 755 directory; }
