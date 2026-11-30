# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-PATCH-003
title='Repository metadata is recent'
category=patching
severity=medium
expected='effective configuration verified; unavailable evidence remains UNKNOWN'
why='Timely patching reduces exposure to known vulnerabilities.'
remediation='Review distribution configuration and operational requirements; see explain limitations.'
breaks='Changes can affect availability, retention or scheduled maintenance.'
audit() { patch_probe freshness; }
