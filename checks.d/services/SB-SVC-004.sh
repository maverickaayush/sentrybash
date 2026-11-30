# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-SVC-004
title='Listening services match the host role'
category=services
severity=medium
expected='every listening service has a documented business need'
why='An inventory alone cannot establish whether a service is required.'
remediation='Review ss -lntup output against the role and allowed ports.'
breaks='Removing a required listener can break applications.'
audit() { unknown 'listener necessity requires role-specific manual review'; }
