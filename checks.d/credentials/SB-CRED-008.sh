# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-CRED-008
title='Restrict access to /etc/apt/auth.conf'
category=credentials
severity=high
expected='root-owned with permissions no broader than 600'
why='This file can grant access to other systems.'
remediation='Review ownership and access to /etc/apt/auth.conf against the intended service account and package defaults.'
breaks='Restricting access may prevent a service from loading its configuration or credentials.'
audit() { check_file_policy /etc/apt/auth.conf 600; }
