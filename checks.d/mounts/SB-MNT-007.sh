# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-MNT-007
title='/var/tmp restricts device special files'
category=mounts
severity=medium
expected='The active mount covering /var/tmp includes nodev.'
why='Blocks device access through special files on this mount.'
remediation='Review the mount covering /var/tmp. If it is shared, evaluate a dedicated mount before configuring nodev.'
breaks='Workloads requiring device nodes may lose access.'
reference=https://man7.org/linux/man-pages/man8/mount.8.html
audit() { mount_option /var/tmp nodev; }
