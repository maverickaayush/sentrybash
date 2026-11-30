# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-007
title='permituserenvironment global policy'
category=ssh
severity=medium
expected='permituserenvironment no'
why='Prevent per-user SSH environment overrides.'
remediation='Review Match blocks, set permituserenvironment no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting permituserenvironment no; }
