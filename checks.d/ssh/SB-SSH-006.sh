# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-006
title='ignorerhosts global policy'
category=ssh
severity=medium
expected='ignorerhosts yes'
why='Ignore per-user rhosts trust files.'
remediation='Review Match blocks, set ignorerhosts yes if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting ignorerhosts yes; }
