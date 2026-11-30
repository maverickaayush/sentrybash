# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-CTR-002
title='Restrict access to /etc/containerd/config.toml'
category=containers
severity=medium
expected='root-owned with permissions no broader than 644'
why='Changes here affect how the container runtime obtains or runs images.'
remediation='Review ownership and access to /etc/containerd/config.toml against the intended service account and package defaults.'
breaks='Restricting access may prevent a service from loading its configuration or credentials.'
audit() { check_file_policy /etc/containerd/config.toml 644; }
