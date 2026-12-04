#!/usr/bin/env bash
set -Eeuo pipefail
root=$(mktemp -d)
state=$(mktemp -d)
trap 'rm -rf -- "$root" "$state"' EXIT
mkdir -p "$root/etc/pam.d" "$root/etc/security"
for file in passwd group login.defs nsswitch.conf shells; do printf sample > "$root/etc/$file"; chmod 666 "$root/etc/$file"; done
for file in common-auth common-account common-session common-password sudo login sshd; do printf sample > "$root/etc/pam.d/$file"; chmod 666 "$root/etc/pam.d/$file"; done
for file in access.conf limits.conf; do printf sample > "$root/etc/security/$file"; chmod 666 "$root/etc/security/$file"; done
printf sample > "$root/etc/nftables.conf"; chmod 755 "$root/etc/nftables.conf"
checks=SB-PERM-001,SB-PERM-003,SB-PERM-006,SB-PERM-007,SB-PERM-008,SB-PERM-009,SB-PERM-010,SB-PERM-011,SB-PERM-012,SB-PERM-013,SB-PERM-015,SB-PERM-016,SB-PERM-018,SB-PERM-019,SB-PERM-069
script=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/sentrybash.sh
before=0
"$script" audit --root "$root" --only "$checks" --fail-under 100 --brief > "$root/before-audit" || before=$?
[[ $before == 1 ]]
"$script" harden --dry-run --root "$root" --state-dir "$state" --only "$checks" > "$root/preview"
[[ ! -e $state/last ]]
"$script" harden --yes --root "$root" --state-dir "$state" --only "$checks" > "$root/apply"
[[ $(stat -c %a "$root/etc/passwd") == 644 ]]
[[ $(stat -c %a "$root/etc/nftables.conf") == 644 ]]
"$script" audit --root "$root" --only "$checks" --fail-under 100 --brief > "$root/after-audit"
grep -q 'score 100 / 100' "$root/after-audit"
[[ $(cat "$root/etc/passwd") == sample ]]
"$script" undo --last --state-dir "$state" > "$root/undo"
[[ $(stat -c %a "$root/etc/passwd") == 666 ]]
[[ $(stat -c %a "$root/etc/nftables.conf") == 755 ]]
[[ $(cat "$root/etc/passwd") == sample ]]
printf 'PASS: fifteen permissions fixes apply and roll back without changing file contents\n'
