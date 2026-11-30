# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-011
title='permittunnel global policy'
category=ssh
severity=medium
expected='permittunnel no'
why='Restrict tunnel-device forwarding.'
remediation='Review Match blocks, set permittunnel no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting permittunnel no; }
