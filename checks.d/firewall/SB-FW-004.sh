# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-FW-004
title='Firewall preserves administrator SSH access'
category=firewall
severity=high
expected='verified effective inbound policy covering required traffic'
why='Unfiltered listeners may expose services to the network.'
remediation='Review all active firewall backends, chain ordering, IPv4/IPv6 and SSH access.'
breaks='Firewall changes can lock out the current and future sessions.'
audit() { firewall_probe ssh; }
