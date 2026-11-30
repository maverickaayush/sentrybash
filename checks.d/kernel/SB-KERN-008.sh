# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-008
title='fs.suid_dumpable policy'
category=kernel
severity=medium
expected='equals 0'
why='Privileged core dumps may contain credentials.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/fs/suid_dumpable 0; }
