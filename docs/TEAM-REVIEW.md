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
| 1 | At least one supplied host acquired a failure or lost previously passing evidence. |
| 2 | The review could not be completed. Inspect the diagnostic before acting. |

Use `--json` for pipelines. With the regression gate enabled, every supplied packet must contain a comparison. A single-snapshot packet can participate in an inventory review and reports regression information as unavailable. Invalid packets prevent publication of a partial review. For groups with distinct signer trust policies, run separate signed reviews.

The review covers exactly the host labels supplied to it. Counts from different check selections are shown per host. An operator can see which checks failed on several hosts without interpreting a fleet-wide blended score.
