# shellcheck shell=bash
# Metadata is consumed by the trusted check loader.
# shellcheck disable=SC2034
id=SB-ACCT-003
title='Local account UIDs are unique'
category=accounts
severity=medium
expected='unique root UID zero; no empty hashes/duplicate UIDs; password age 1..365 days'
why='Account database mistakes weaken authentication and accountability.'
remediation='Investigate affected local accounts manually; account names and hashes are withheld from reports.'
breaks='Changing IDs or password expiry can break services or access.'
audit() { account_check duplicate_uid; }
