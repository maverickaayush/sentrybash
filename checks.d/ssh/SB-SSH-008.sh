# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-SSH-008
title='x11forwarding global policy'
category=ssh
severity=medium
expected='x11forwarding no'
why='Avoid exposing X11 forwarding on headless servers.'
remediation='Review Match blocks, set x11forwarding no if appropriate, and validate sshd configuration.'
breaks='May affect remote workflows. Test a new session before closing existing access.'
audit() { ssh_setting x11forwarding no; }
