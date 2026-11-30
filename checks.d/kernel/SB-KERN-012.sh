# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-012
title='net.ipv4.icmp_ignore_bogus_error_responses policy'
category=kernel
severity=medium
expected='equals 1'
why='Suppress misleading broadcast error messages.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/net/ipv4/icmp_ignore_bogus_error_responses 1; }
