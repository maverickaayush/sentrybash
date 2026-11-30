# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-009
title='allowagentforwarding global policy'
category=ssh
severity=medium
expected='allowagentforwarding no'
why='Limit access to forwarded authentication agents.'
remediation='Review Match blocks, set allowagentforwarding no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting allowagentforwarding no; }
