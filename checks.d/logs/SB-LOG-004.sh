# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-LOG-004
title='Log retention policy supports local evidence needs'
category=logs
severity=medium
expected='effective configuration verified; unavailable evidence remains UNKNOWN'
why='Reliable protected logs support incident investigation.'
remediation='Review distribution configuration and operational requirements; see explain limitations.'
breaks='Changes can affect availability, retention or scheduled maintenance.'
audit() { log_probe retention; }
