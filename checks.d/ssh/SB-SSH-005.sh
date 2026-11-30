# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-005
title='hostbasedauthentication global policy'
category=ssh
severity=medium
expected='hostbasedauthentication no'
why='Avoid trusting remote hosts for user authentication.'
remediation='Review Match blocks, set hostbasedauthentication no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting hostbasedauthentication no; }
