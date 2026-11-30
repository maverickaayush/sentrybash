# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-CTR-005
title='Restrict access to /etc/containers/storage.conf'
category=containers
severity=medium
expected='root-owned with permissions no broader than 644'
why='Changes here affect how the container runtime obtains or runs images.'
remediation='Review ownership and access to /etc/containers/storage.conf against the intended service account and package defaults.'
breaks='Restricting access may prevent a service from loading its configuration or credentials.'
audit() { check_file_policy /etc/containers/storage.conf 644; }
