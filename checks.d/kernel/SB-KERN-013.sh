# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-013
title='net.ipv6.conf.all.accept_redirects policy'
category=kernel
severity=medium
expected='equals 0'
why='Ignore IPv6 redirect messages.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/net/ipv6/conf/all/accept_redirects 0; }
