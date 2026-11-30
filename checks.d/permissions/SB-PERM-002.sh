# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-PERM-002
title='shadow has restricted permissions'
category=permissions
severity=high
expected='root-owned, group root or shadow, no permissions beyond 640'
why='Account files need integrity and password hashes need confidentiality.'
remediation='Review owner/group then set root ownership and mode 640 on /etc/shadow.'
breaks='Incorrect permissions can break account management.'
audit() { secret_file_policy /etc/shadow 640; }
