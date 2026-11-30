# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-SSH-004
title='SSH password authentication is disabled'
category=ssh
severity=high
expected='passwordauthentication no (global config only)'
why='Reduce exposed SSH authentication attack surface.'
remediation='Review Include precedence and Match blocks; set passwordauthentication no, validate with sshd -t and test a new session.'
breaks='May lock out administrators. Requires validated automatic rollback and an alternate session.'
reference='OpenSSH sshd_config(5); CIS mapping unverified: https://man.openbsd.org/sshd_config.5'
audit() { ssh_setting passwordauthentication no; }
