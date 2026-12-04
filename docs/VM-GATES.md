# VM safety gates before lockout-prone remediation

Development release 0.8.0 implements one guarded SSH change: disabling password authentication through a drop-in. The initial Ubuntu 24.04 disposable VM proof passed timed rollback, fresh key login, same-session rejection, new-session confirmation, confirmed undo with reload, and reboot recovery. The full gate list below is still required before treating the feature as production-safe. No firewall mutation is implemented.

The disposable VM used an official Ubuntu 24.04 cloud image, a separate QEMU serial console, an overlay disk and SSH forwarded to a local port. Its image checksum and SSH host fingerprint were verified. The exact commands and outcomes are in [the VM validation log](validation/ubuntu24-vm-0.8.log). The physical SSH host was audited read-only; its SSH/firewall configuration was not changed.

Use disposable supported Debian/Ubuntu VMs with console access, snapshots and an independent SSH client. Each gate needs a reproducible test log, configuration evidence and a reviewed failure outcome. Containers and mocked commands cannot establish reconnect safety.

1. Verify baseline SSH connectivity on default and non-default ports, including IPv4/IPv6, key-only and password-authenticated users, Match blocks and distro Include precedence. A global `sshd -T` probe is insufficient for connection-specific policy.
2. Prepare backups and a persistent inverse before arming a reliable independent rollback job. Prove the job survives the original shell/session exiting. Decide and test reboot recovery; a transient timer is not durable storage.
3. Apply a validated change and withhold confirmation. Verify original file bytes/owner/mode, service reload, firewall state and a fresh SSH connection are restored after the intended timeout. Never conclude safety from a timer merely existing.
4. Confirm only from a distinct new authenticated SSH session. Reject same-session, missing-session, expired, replayed, unrelated-user and mismatched-transaction confirmations. Concurrent confirm/expiry/undo must serialize.
5. Fail `sshd -t`, reload, firewall validation and rollback scheduling separately. Each failure must stop the unsafe apply or restore the original configuration. Reject password-disable when no usable authorized key is established.
6. Test existing and custom firewall backends, mixed rules, current SSH port, the actual client source address, NAT/proxy paths and IPv6. Preserve a reconnection path rather than only the already-established socket.
7. Kill the applying process at every journal boundary, reboot during pending confirmation, simulate full/read-only state storage and restore errors, and run concurrent configuration-management edits. Never silently overwrite an outside edit to make a test pass.
8. Install the disabled monitoring units and run them in a booted systemd environment. Verify filesystem access, private state, permissions, sandbox behavior, collector failures, timer scheduling and configured fake/local alerts. Record the actual runtime exposure analysis.
9. Validate package upgrade/removal behavior and retention of evidence. Publish only the distribution/configuration combinations actually covered, along with recovery instructions and remaining limits.

Power-loss testing is a separate gate: the implementation now flushes critical file data and directory entries, but a real storage/VM power-cut test must verify recovery ordering and report uncertainty where hardware/filesystem guarantees differ.
