#!/usr/bin/env bash
# Build two signed, disposable host packets and exercise the release gate.
set -Eeuo pipefail
umask 077
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ -x $project/sentrybash.sh ]]; then cli=$project/sentrybash.sh; else cli=sentrybash; fi
workspace=$(mktemp -d)
trap 'rm -rf -- "$workspace"' EXIT
ssh-keygen -q -t ed25519 -N '' -f "$workspace/signer"
printf 'release-team %s\n' "$(cat -- "$workspace/signer.pub")" > "$workspace/allowed_signers"

for host in web worker; do
    root=$workspace/$host
    state=$workspace/state-$host
    setting=$root/proc/sys/kernel/randomize_va_space
    mkdir -p -- "${setting%/*}"
    options=(--only SB-KERN-003 --root "$root" --state-dir "$state" --record --brief)
    printf '2\n' > "$setting"
    "$cli" audit "${options[@]}" >/dev/null
    before=$(cat -- "$state/audit.last")
    if [[ $host == web ]]; then printf '0\n' > "$setting"; fi
    "$cli" audit "${options[@]}" >/dev/null
    "$cli" evidence "$workspace/packet-$host" --state-dir "$state" --before "$before" --sign-key "$workspace/signer"
done

result=0
"$cli" review --host web "$workspace/packet-web" --host worker "$workspace/packet-worker" \
    --allowed-signers "$workspace/allowed_signers" --identity release-team --fail-on-regression || result=$?
[[ $result == 1 ]] || { printf 'Expected the example release to be held, got exit %d\n' "$result" >&2; exit 2; }
printf 'Release held. Review SB-KERN-003 on web before proceeding.\n'
