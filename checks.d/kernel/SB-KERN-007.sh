# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-007
title='kernel.kptr_restrict policy'
category=kernel
severity=medium
expected='at least 1'
why='Protect kernel addresses from unprivileged readers.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/kernel/kptr_restrict 1 minimum; }
