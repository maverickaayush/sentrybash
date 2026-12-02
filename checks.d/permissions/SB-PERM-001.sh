# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-PERM-001
title='passwd has restricted permissions'
category=permissions
severity=medium
expected='root-owned, no permissions beyond 644'
why='Account files need integrity and password hashes need confidentiality.'
remediation='Review owner/group then set root ownership and mode 644 on /etc/passwd.'
breaks='Incorrect permissions can break account management.'
risk=safe
fix_kind=mode
fix_path=/etc/passwd
fix_mode=644
audit() { check_file_policy /etc/passwd 644; }
