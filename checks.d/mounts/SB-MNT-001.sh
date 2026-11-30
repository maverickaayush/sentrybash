# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-MNT-001
title='/dev/shm restricts device special files'
category=mounts
severity=medium
expected='The active mount covering /dev/shm includes nodev.'
why='Blocks device access through special files on this mount.'
remediation='Review the mount covering /dev/shm. If it is shared, evaluate a dedicated mount before configuring nodev.'
breaks='Workloads requiring device nodes may lose access.'
reference=https://man7.org/linux/man-pages/man8/mount.8.html
audit() { mount_option /dev/shm nodev; }
