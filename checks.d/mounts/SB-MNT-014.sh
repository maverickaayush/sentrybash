# shellcheck shell=bash
# shellcheck disable=SC2034
id=SB-MNT-014
title='/sys restricts set-ID privilege changes'
category=mounts
severity=medium
expected='The active mount covering /sys includes nosuid.'
why='Ignores set-user-ID and set-group-ID privilege changes on this mount.'
remediation='Review the mount covering /sys. If it is shared, evaluate a dedicated mount before configuring nosuid.'
breaks='Programs relying on set-ID privileges may stop working.'
reference=https://man7.org/linux/man-pages/man8/mount.8.html
audit() { mount_option /sys nosuid; }
