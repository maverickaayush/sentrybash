# Read-only SSH audit

The controller transfers the current standalone SentryBash script over SSH, executes `audit --json` as the named account, and removes the temporary executable. It does not change remote configuration or enable monitoring. Reports remain on the controller in a mode 0700 directory. The remote account needs Bash 5 and the ordinary probe tools; missing privileges become UNKNOWN results.

## Trust and password login

Get the server's ED25519 host-key fingerprint from its provider/VM console or another trusted channel:

```bash
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

Compare it to the fingerprint displayed by your first interactive `ssh USER@HOST` connection. Accept the key only when they match. Later SentryBash commands use strict host-key checking and reject unknown or changed keys. SSH handles password prompts directly through the terminal. Do not put the password in a command argument, inventory, environment variable or report.

## One host

```bash
./sentrybash.sh remote audit USER@HOST --output "$HOME/sentrybash-remote/host" \
  --profile server --only SB-SSH-001,SB-SSH-004
```

Use the same output directory and control selection for a subsequent audit. The command prints score, failed/unknown counts and every finding whose status changed. The directory contains `latest`, `scope` and timestamped JSON reports. A different host, port, profile or selection cannot silently reuse the directory. `--port N` supports a custom SSH port. The destination and options are validated before SSH execution. There is no password-file support.

The remote audit may return code 2 when some checks need privileges or human review. A valid JSON report is still saved. SSH transport errors and invalid JSON leave the previous `latest` intact.

If you want an operator to enter the password once while SentryBash runs multiple commands, start an OpenSSH master connection from that operator's terminal using a socket inside a private directory. Pass `--control-path /absolute/private/directory/socket` to the remote or fleet command. SentryBash accepts only an existing socket owned by the invoking user in a mode 0700 directory. OpenSSH multiplexing reuses the authenticated connection; closing the master ends that access. This option is not necessary for a single audit.

## Several hosts

Inventory lines contain a label and a destination. Blank lines and comments are ignored:

```text
web-01 admin@192.0.2.10
worker-01 admin@192.0.2.11 2222
```

Run `./sentrybash.sh fleet audit ./hosts.txt --output "$HOME/sentrybash-fleet" --only SB-SSH-001,SB-KERN-003`. It audits hosts sequentially so interactive password prompts remain usable. Add `--parallel 2` through `--parallel 10` for simultaneous key-authenticated audits; parallel jobs use SSH batch mode, so they cannot wait for a password. Each label gets a private snapshot directory; `summary.json` lists score, evidence coverage, failed count and unknown count per host. This is collection and trend review, not remote hardening. For independently signed packets and a release gate, use the existing `evidence` and `review` workflow after each operator records an audit on the host.

The network fingerprint itself cannot establish the host's identity. Do not enroll a key solely from `ssh-keyscan` output without comparing it to a trusted fingerprint.

## Monitoring pilot

Use `sentrybash remote sample USER@HOST --output /absolute/private/path` for one read-only resource and failed-login observation. Use `sentrybash remote trial USER@HOST --output /absolute/private/path --duration-seconds 86400 --interval-seconds 300` to collect a full day of samples. The trial requires key authentication or an already authenticated OpenSSH control socket because it uses batch mode after the first connection. Each sample and a final summary remain in a private local trial directory. Shorter test runs can use smaller duration and interval values.

This sampling run measures observation cadence and recorded anomalies. It does not create CPU/memory load or failed logins, install a remote timer, prove alerts reach an operator, or measure monitor CPU consumption through systemd. Run those acceptance tests on a disposable VM with recovery access. The packaged watch service has CPU accounting enabled for that test.

## Terminal menu and VM lab

`sentrybash interactive` opens the numbered terminal menu. For one remote audit, it asks for `user@host` (or accepts `ssh user@host`), port and report directory, then runs every check and offers an HTML report for the browser. SSH owns any password prompt. Fleet mode asks for the number of machines (1–10), then each destination in turn; no inventory file is needed. After auditing, you can select a machine; its failed checks are labelled AUTO or MANUAL. Choose an automatic finding by number to preview and apply a supported file fix through that machine's sudo prompt, or choose a manual finding to see its remediation guidance. After a fix, the per-machine menu can show transaction history and undo a selected transaction ID, then re-audit the host. Fleet mode re-audits all machines when you finish. Guarded SSH and timed rollback tests are available from that same per-machine menu when console recovery exists. The VM option can launch supplied, login-enabled qcow2 images in disposable QEMU `screen` sessions and can also attach to the existing `sentrybash-lab` screen console on an SSH host. QEMU and a prepared image are prerequisites for local launch. The local-audit menu can save HTML/JSON, open HTML in a graphical browser, record history and preview supported file fixes. Menu option 7 contains guided check browsing, monitoring, evidence, review, waivers and local undo.
