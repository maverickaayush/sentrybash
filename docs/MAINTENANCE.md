# Verify a maintenance change

Choose a category that the maintenance affects. For a kernel configuration change, record an audit before applying the change.

```bash
STATE_DIR="$HOME/.sentrybash-state"
sentrybash audit --category kernel --brief --record --state-dir "$STATE_DIR"
```

Save the audit ID printed on standard error. After the maintenance window, repeat the command with the same root, version, category and profile. A brief report includes the next action for each failing check. An audit can return 2 when evidence is unavailable and still save a recording. Confirm that it printed an audit ID before continuing.

```bash
sentrybash history --audits --state-dir "$STATE_DIR"
sentrybash compare "$BEFORE_ID" latest --fail-on-regression --state-dir "$STATE_DIR"
```

Set BEFORE_ID to the first recording's ID. The comparison prints each changed control and its old and new status. A gate exit of 1 means a control started failing or lost its previous passing evidence. Investigate individual controls with `sentrybash explain CHECK-ID`.

## Hand the results to another operator

Use a new destination directory. Select the specific audit ID if another operator could create a newer recording while preparing the handoff.

```bash
sentrybash evidence ./maintenance-review --before "$BEFORE_ID" --audit "$AFTER_ID" --sign-key "$SIGNING_KEY" --state-dir "$STATE_DIR"
```

Transfer the directory. The recipient verifies the manifest signature against a previously trusted public key, then checks the files listed in the manifest. Set ALLOWED_SIGNERS to the absolute path of the recipient's OpenSSH allowed-signers file and SIGNER to the identity listed there.

```bash
cd maintenance-review
ssh-keygen -Y verify -f "$ALLOWED_SIGNERS" -I "$SIGNER" \
  -n sentrybash-evidence -s SHA256SUMS.sig < SHA256SUMS &&
sha256sum -c SHA256SUMS
```

Open changes.json for the status changes and before.json for the earlier evidence. Open report.html to review current evidence or import report.json into a local workflow. An unsigned export also supports checksum verification for accidental corruption.

Recipients with SentryBash installed can perform both checks with one command from the parent directory.

```bash
sentrybash verify-evidence ./maintenance-review --allowed-signers "$ALLOWED_SIGNERS" --identity "$SIGNER"
```

For a build pipeline, use `compare BEFORE-ID AFTER-ID --json --fail-on-regression`. Standard output contains the audit IDs, changed checks with their old and new statuses, and the counts used by the gate. An incompatible or unreadable record exits 2 before emitting a comparison.

Retrieve an earlier report with `report --audit ID --html FILE` or `report --audit ID --json` using the same state directory.
