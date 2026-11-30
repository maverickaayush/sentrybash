# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-011
title='net.ipv4.icmp_echo_ignore_broadcasts policy'
category=kernel
severity=medium
expected='equals 1'
why='Avoid replying to broadcast echo requests.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/net/ipv4/icmp_echo_ignore_broadcasts 1; }
