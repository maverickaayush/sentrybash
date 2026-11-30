# Primary reference notes

Checked during implementation on 2026-11-30. These references guide behavior; they do not establish benchmark certification.

- [OpenSSH sshd_config(5)](https://man.openbsd.org/sshd_config.5): most directives use the first obtained value. `Include` placement matters. Global `sshd -T` output does not prove every connection-specific Match policy. Every SSH check labels that scope.
- [systemd-run](https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html): transient service/timer behavior. A transient timer alone does not solve reboot recovery; a durable guard design and booted VM test remain required before any lockout-prone fix.
- [CERT-In directions, 28 April 2022](https://www.cert-in.org.in/PDF/CERT-In_Directions_70B_28.04.2022.pdf) and [May 2022 FAQ](https://www.cert-in.org.in/PDF/FAQs_on_CyberSecurityDirections_May2022.pdf): reference material for local time/retention evidence. SentryBash does not determine an entity's applicability, actual off-host retention or jurisdiction, or time-source traceability from a hostname. Such findings remain manual/UNKNOWN.

Exact control IDs against a licensed, selected CIS benchmark edition have not been reviewed. Existing metadata says guidance/unverified rather than inventing control numbers.

- [Linux fsync(2)](https://man7.org/linux/man-pages/man2/fsync.2.html): flushing a file does not persist its directory entry by itself. Critical writes therefore flush both data and containing directories using the stock sync utility; real power-loss validation remains outstanding.
