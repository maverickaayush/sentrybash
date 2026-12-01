# Review a Linux rollout

A release owner wants to know whether a change introduced a new failure, which checks already failed on several hosts, and where evidence is missing. SentryBash reviews exported audit packets on one workstation. Operators can transfer the packets using an existing artifact store or removable media.

## Prepare each packet

Follow the [maintenance walkthrough](MAINTENANCE.md) on each participating host. Record before and after the change with the same check selection. Export using `evidence --before` and a signing key. Keep a record of the host and the artifact it produced. The release owner supplies the host label at review time.

## Review the release

Install jq on the reviewing workstation. Configure an OpenSSH allowed-signers file from independently trusted public keys. For the following example, both operators are authorized to sign for the identity `release-team`.

```bash
sentrybash review --host web-01 ./packets/web-01 --host worker-01 ./packets/worker-01 \
  --allowed-signers ./allowed_signers --identity release-team --fail-on-regression
```

The review lists selected, failed, unknown and waived checks per host. It groups failing controls by the number of affected hosts and prints their labels. A failure that existed before the rollout appears in the shared findings and contributes zero new regressions. A previously passing control that becomes unknown counts as a regression.

| Exit | Release decision |
| --- | --- |
| 0 | All packets passed the requested verification and gate. |
| 1 | A supplied host regressed or missed the requested evidence coverage. |
| 2 | The review could not be completed. Inspect the diagnostic before acting. |

Use `--json` for pipelines. With the regression gate enabled, every supplied packet must contain a comparison. A single-snapshot packet can participate in an inventory review and reports regression information as unavailable. Invalid packets prevent publication of a partial review. For groups with distinct signer trust policies, run separate signed reviews.

The review covers exactly the host labels supplied to it. Counts from different check selections are shown per host. An operator can see which checks failed on several hosts without interpreting a fleet-wide blended score.

## Check the expected rollout group

Keep one expected host label per line in a versioned inventory. Blank lines and lines beginning with # are ignored. Place each packet in a subdirectory with its host label. The following command requires a packet for every listed host. It also checks that the recordings fall within 24 hours of the review machine's UTC clock and that each host used the same SentryBash version, profile and control IDs.

```bash
sentrybash review --inventory ./production-hosts.txt --packets ./packets \
  --require-same-scope --max-age-hours 24 --fail-on-regression \
  --allowed-signers ./allowed_signers --identity release-team --json
```

Freshness uses the timestamp in the signed audit ID. It depends on the clock of the machine that recorded the audit. Additional packet directories outside the inventory are ignored. Run `bash examples/rollout.sh` for a disposable two-host release decision that uses a temporary signing key.

## Verify each host separately

Give each host its own signing key and store its public key under that host's label in the review workstation's allowed-signers file. Replace `--identity release-team` with `--host-identities`. The review then verifies each packet against the identity matching its supplied host label. A packet signed only for worker-01 fails when submitted under web-01. Use distinct allowed keys for labels that must remain distinguishable.

Attach a release summary to a change ticket with `--markdown`. The summary includes a host table, the control ID and status transition for each regression, and a list of affected hosts for every failing control.

## Carry a policy from image build to rollout

Commit a text policy with one catalogue ID per line. A hash sign begins a comment. For example, [the account-files policy](../examples/policies/account-files.policy) checks account identities and the ownership and permissions of four account databases. With the Debian package it is installed at `/usr/share/doc/sentrybash/examples/account-files.policy`.

```bash
sentrybash audit --root "$IMAGE_ROOT" --policy account-files.policy --fail-under 100 --json
sentrybash audit --policy account-files.policy --record --state-dir "$STATE_DIR"
sentrybash review --inventory production-hosts.txt --packets ./packets \
  --allowed-signers allowed_signers --host-identities --policy account-files.policy \
  --require-same-scope --fail-on-regression
```

The first command evaluates a mounted image tree. Use file-based controls for that stage because live service and kernel probes have no running system to query. The second command records that selection on a deployed host. The final review checks the exact IDs in every packet against the release owner's policy. This catches the case where every host submitted the same incomplete selection.

## Require enough evidence to release

Add `--min-coverage 95` when the release policy requires evidence for at least 95% of each host's applicable checks. PASS and FAIL both count as observed, UNKNOWN counts as missing, and waivers leave the denominator. A host with every check waived has unavailable coverage and holds an explicitly requested coverage gate. The option can be used on single-snapshot packets. Add `--fail-on-regression` when comparisons are also required. A completed review that misses either requested threshold exits 1 and identifies the affected hosts. JSON exposes the decision and reasons in the gate object.
