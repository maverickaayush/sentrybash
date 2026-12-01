#!/usr/bin/env bash
# Demonstrate a recorded before/after audit on a disposable filesystem.
set -Eeuo pipefail
umask 077
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ -x $project/sentrybash.sh ]]; then cli=$project/sentrybash.sh; else cli=sentrybash; fi
workspace=$(mktemp -d)
trap 'rm -rf -- "$workspace"' EXIT
root=$workspace/host
state=$workspace/state
mkdir -p -- "$root/proc/sys/kernel"
setting=$root/proc/sys/kernel/randomize_va_space
record() {
    local status=0
    "$cli" audit --root "$root" --state-dir "$state" --category kernel --brief --record || status=$?
    # The fixture only supplies one setting. Require a newly published record below.
    (( status == 0 || status == 2 ))
}

printf '0\n' > "$setting"
record
before=$(cat -- "$state/audit.last")
printf '2\n' > "$setting"
record
after=$(cat -- "$state/audit.last")
[[ $after != "$before" ]]
"$cli" compare "$before" "$after" --state-dir "$state" --fail-on-regression
"$cli" evidence "$workspace/handoff" --before "$before" --audit "$after" --state-dir "$state"
"$cli" verify-evidence "$workspace/handoff"
