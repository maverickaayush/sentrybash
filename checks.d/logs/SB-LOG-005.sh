# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-LOG-005
title='Authentication log has append-only attribute'
category=logs
severity=medium
expected='Append-only filesystem attribute on /var/log/auth.log where that file is used'
why='An append-only attribute raises the effort required to erase authentication history.'
remediation='Review the active log backend and rotation policy before setting chattr +a on auth.log.'
breaks='Log rotation may fail unless the attribute is managed during rotation.'
audit() { log_probe append; }
