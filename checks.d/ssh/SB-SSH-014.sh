# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-014
title='pubkeyauthentication global policy'
category=ssh
severity=medium
expected='pubkeyauthentication yes'
why='Support key-based access.'
remediation='Review Match blocks, set pubkeyauthentication yes if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting pubkeyauthentication yes; }
