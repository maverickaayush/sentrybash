# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-010
title='net.ipv4.tcp_syncookies policy'
category=kernel
severity=medium
expected='equals 1'
why='Allow SYN cookies during TCP queue overflow.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/net/ipv4/tcp_syncookies 1; }
