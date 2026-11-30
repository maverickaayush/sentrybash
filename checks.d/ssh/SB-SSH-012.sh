# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-012
title='gatewayports global policy'
category=ssh
severity=medium
expected='gatewayports no'
why='Keep remote forwarded ports on loopback.'
remediation='Review Match blocks, set gatewayports no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting gatewayports no; }
