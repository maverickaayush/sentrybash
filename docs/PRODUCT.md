# Where SentryBash fits

A Linux operator preparing a maintenance handoff can record one scoped audit before a change, repeat it afterward, review the changed controls, and send signed evidence to a reviewer who has no access to the host. The standalone script runs on the host with Bash and standard utilities. The reviewer can verify the files with OpenSSH and coreutils.

| Operator's main job | Tool worth evaluating | Reason |
| --- | --- | --- |
| Inspect a Unix host and investigate a broad set of hardening suggestions | [Lynis](https://cisofy.com/documentation/lynis/) | Host auditing, profiles and suggestions cover a broad review. |
| Evaluate hosts against selected SCAP policy content | [OpenSCAP](https://static.open-scap.org/openscap-1.3/oscap_user_manual.html) | Its workflows support XCCDF and OVAL evaluation and policy tailoring. |
| Track configuration posture across managed agents | [Wazuh](https://documentation.wazuh.com/current/user-manual/capabilities/sec-config-assessment/index.html) | Its configuration assessment connects agent policy scans with centralized results. |
| Review one maintenance change and hand its evidence to a colleague | SentryBash | The before/after gate and portable audit packet work locally, including on isolated filesystems. |

## Evaluate the workflow

Run `bash examples/maintenance.sh` from the repository. The disposable example should identify the one changed kernel setting, show it moving from FAIL to PASS, and verify the exported checksums. For a signed handoff, follow [the operator walkthrough](MAINTENANCE.md).

The catalogue contains 143 entries across 12 categories. Some require manual review. Benchmark mappings and fleet management remain outside the verified capabilities of this release. Competitive positioning reflects the workflows documented by each project. Operator adoption and comparative accuracy still need field evaluation.
