# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-MNT-013
title='/sys restricts device special files'
category=mounts
severity=medium
expected='The active mount covering /sys includes nodev.'
why='Blocks device access through special files on this mount.'
remediation='Review the mount covering /sys. If it is shared, evaluate a dedicated mount before configuring nodev.'
breaks='Workloads requiring device nodes may lose access.'
reference=https://man7.org/linux/man-pages/man8/mount.8.html
audit() { mount_option /sys nodev; }
