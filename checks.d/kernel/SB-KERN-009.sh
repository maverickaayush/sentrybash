# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-009
title='kernel.sysrq policy'
category=kernel
severity=medium
expected='equals 0'
why='Disable emergency keyboard commands on unattended servers.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/kernel/sysrq 0; }
