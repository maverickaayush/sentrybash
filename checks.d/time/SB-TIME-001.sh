# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-TIME-001
title='Network time synchronization is enabled'
category='time'
severity=medium
expected='effective configuration verified; unavailable evidence remains UNKNOWN'
why='Consistent time is essential for reliable incident timelines.'
remediation='Review distribution configuration and operational requirements; see explain limitations.'
breaks='Changes can affect availability, retention or scheduled maintenance.'
audit() { time_probe enabled; }
