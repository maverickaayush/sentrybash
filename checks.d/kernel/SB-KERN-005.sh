# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-005
title='kernel.dmesg_restrict policy'
category=kernel
severity=medium
expected='equals 1'
why='Kernel messages can disclose privileged diagnostic data.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/kernel/dmesg_restrict 1; }
