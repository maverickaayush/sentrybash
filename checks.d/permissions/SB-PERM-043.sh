# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-PERM-043
title='/usr/lib/systemd/system ownership and write access'
category=permissions
severity=medium
expected='root-owned with mode no broader than 755'
why='Changes here can alter service startup.'
remediation='Inspect ownership and remove excess permissions on /usr/lib/systemd/system after checking package defaults.'
breaks='Preserve required service access and any site-specific delegation.'
audit() { check_file_policy /usr/lib/systemd/system 755 directory; }
