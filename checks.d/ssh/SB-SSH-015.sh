# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-015
title='permituserrc global policy'
category=ssh
severity=medium
expected='permituserrc no'
why='Restrict per-user SSH startup scripts.'
remediation='Review Match blocks, set permituserrc no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting permituserrc no; }
