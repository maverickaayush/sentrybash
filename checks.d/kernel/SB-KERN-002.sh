# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-KERN-002
title='IPv4 source routing is disabled'
category=kernel
severity=medium
expected='all and default accept_source_route = 0'
why='Source routing lets packet senders influence routing decisions.'
remediation='Review routing needs; disable IPv4 source routing with sysctl.'
breaks='May affect specialized routing deployments.'
audit() { read_setting /proc/sys/net/ipv4/conf/all/accept_source_route 0; [[ $status != PASS ]] || read_setting /proc/sys/net/ipv4/conf/default/accept_source_route 0; }
