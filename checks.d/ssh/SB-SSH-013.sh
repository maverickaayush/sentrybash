# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-013
title='strictmodes global policy'
category=ssh
severity=medium
expected='strictmodes yes'
why='Verify ownership and permissions before accepting user keys.'
remediation='Review Match blocks, set strictmodes yes if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting strictmodes yes; }
