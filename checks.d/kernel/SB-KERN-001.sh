# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-KERN-001
title='IPv4 ICMP redirects are disabled'
category=kernel
severity=medium
expected='all and default accept_redirects = 0'
why='Redirects can alter routing based on untrusted network messages.'
remediation='Review network needs; disable IPv4 redirects in a sysctl drop-in.'
breaks='May affect networks intentionally using redirects.'
audit() { read_setting /proc/sys/net/ipv4/conf/all/accept_redirects 0; [[ $status != PASS ]] || read_setting /proc/sys/net/ipv4/conf/default/accept_redirects 0; }
