# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-KERN-003
title='Full address space randomization is enabled'
category=kernel
severity=medium
expected='kernel.randomize_va_space = 2'
why='Randomized process layout makes memory exploitation harder.'
remediation='Review compatibility; set kernel.randomize_va_space=2 via a sysctl drop-in.'
breaks='Legacy fixed-address applications may fail.'
risk=safe
fix_kind='file'
fix_path=/etc/sysctl.d/60-sentrybash-aslr.conf
fix_content='kernel.randomize_va_space = 2
'
audit() { read_setting /proc/sys/kernel/randomize_va_space 2; }
