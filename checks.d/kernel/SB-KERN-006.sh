# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-006
title='kernel.yama.ptrace_scope policy'
category=kernel
severity=medium
expected='at least 1'
why='Restrict tracing of unrelated processes.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/kernel/yama/ptrace_scope 1 minimum; }
