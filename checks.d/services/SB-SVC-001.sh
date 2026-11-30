# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-SVC-001
title='Named telnet.socket unit is disabled'
category=services
severity=high
expected='named systemd unit absent or inactive and disabled; inetd/other daemons require manual review'
why='Legacy cleartext remote access can expose credentials.'
remediation='Review business need and disable the legacy service and related sockets.'
breaks='Disabling services may interrupt applications.'
audit() { service_absent telnet.socket; }
