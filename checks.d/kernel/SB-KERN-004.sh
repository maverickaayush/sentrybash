# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-KERN-004
title='Kernel protected hardlinks and symlinks are enabled'
category=kernel
severity=medium
expected='fs.protected_hardlinks = 1 and fs.protected_symlinks = 1'
why='Restrict link attacks across security boundaries.'
remediation='Set fs.protected_hardlinks=1 and fs.protected_symlinks=1 after compatibility review.'
breaks='Legacy shared-directory workflows may be affected.'
audit() { read_setting /proc/sys/fs/protected_hardlinks 1; [[ $status != PASS ]] || read_setting /proc/sys/fs/protected_symlinks 1; }
