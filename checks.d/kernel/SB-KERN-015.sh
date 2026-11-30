# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-KERN-015
title='net.ipv4.conf.all.send_redirects policy'
category=kernel
severity=medium
expected='equals 0'
why='Avoid issuing router redirects from an endpoint.'
remediation='Review host role and apply a persistent sysctl setting if appropriate.'
breaks='Review debugging, routing and recovery requirements first.'
audit() { read_setting /proc/sys/net/ipv4/conf/all/send_redirects 0; }
