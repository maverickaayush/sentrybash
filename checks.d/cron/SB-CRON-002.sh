# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-CRON-002
title='Cron directories have restricted ownership and permissions'
category=cron
severity=medium
expected='root-owned cron definitions without excess write access'
why='Writable scheduled jobs can become a privilege escalation path.'
remediation='Review cron owners, modes, access files and referenced executable paths.'
breaks='Restricting cron access can break scheduled maintenance.'
audit() { cron_policy directories; }
