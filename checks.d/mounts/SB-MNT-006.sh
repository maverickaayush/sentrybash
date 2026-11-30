# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-MNT-006
title='/tmp restricts direct program execution'
category=mounts
severity=low
expected='The active mount covering /tmp includes noexec.'
why='Blocks direct execution of programs from this mount.'
remediation='Review the mount covering /tmp. If it is shared, evaluate a dedicated mount before configuring noexec.'
breaks='Installers and workloads that execute temporary files may fail.'
reference=https://man7.org/linux/man-pages/man8/mount.8.html
audit() { mount_option /tmp noexec; }
