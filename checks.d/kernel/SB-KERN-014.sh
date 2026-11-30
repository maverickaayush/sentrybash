# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-014
title='net.ipv6.conf.default.accept_source_route policy'
category=kernel
severity=medium
expected='equals -1'
why='Reject source-routed IPv6 packets on new interfaces.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/net/ipv6/conf/default/accept_source_route -1; }
