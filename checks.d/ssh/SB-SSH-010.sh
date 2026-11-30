# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-010
title='allowtcpforwarding global policy'
category=ssh
severity=medium
expected='allowtcpforwarding no'
why='Restrict SSH tunnels on hosts where they are unnecessary.'
remediation='Review Match blocks, set allowtcpforwarding no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting allowtcpforwarding no; }
