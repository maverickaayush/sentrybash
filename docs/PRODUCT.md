# Where SentryBash fits

SentryBash supports a release owner deciding whether a Linux configuration change should proceed from a canary to a wider rollout. Operators collect before-and-after evidence on each participating machine. The release owner verifies the exported packets on a disconnected workstation, identifies common failed controls and runs a regression gate. An existing Prometheus installation can ingest each machine’s aggregate audit metrics. The standalone script runs on the host with Bash and standard utilities. The reviewer can verify an individual packet with OpenSSH and coreutils. Cross-host aggregation uses jq.

| Operator's main job | Tool worth evaluating | Reason |
| --- | --- | --- |
| Inspect a Unix host and investigate a broad set of hardening suggestions | [Lynis](https://cisofy.com/documentation/lynis/) | Host auditing, profiles and suggestions cover a broad review. |
| Evaluate hosts against selected SCAP policy content | [OpenSCAP](https://static.open-scap.org/openscap-1.3/oscap_user_manual.html) | Its workflows support XCCDF and OVAL evaluation and policy tailoring. |
| Track configuration posture across managed agents | [Wazuh](https://documentation.wazuh.com/current/user-manual/capabilities/sec-config-assessment/index.html) | Its configuration assessment connects agent policy scans with centralized results. |
| Decide whether a Linux rollout can proceed using evidence collected by different operators | SentryBash | Verify signed packets offline, group failed controls across hosts, and gate on new failures or lost evidence. |

## Evaluate the workflow

Run `bash examples/maintenance.sh` from the repository. The disposable example should identify the one changed kernel setting, show it moving from FAIL to PASS, and verify the exported checksums. For a signed handoff, follow [the operator walkthrough](MAINTENANCE.md).

The catalogue contains 159 entries across 13 categories. Some require manual review. Benchmark mappings await verification. Operators supply the packets. A release owner can require a versioned inventory, the expected policy, a freshness window, and a signing identity specific to each host. Remote collection and deployment orchestration remain future work. Competitive positioning reflects the workflows documented by each project. Operator adoption and comparative accuracy still need field evaluation.

A team can evaluate the release decision on its own machines by recording the same control selection before and after maintenance, measuring how long review takes, and checking whether the gate matches its manual judgment. [Multi-host review](TEAM-REVIEW.md).

## Evidence for a pilot

| Evaluation question | How to test it |
| --- | --- |
| Can an image build and its deployed instances use the same required controls? | Track a policy file in the image repository. Supply it to the image audit and to the host packet review. Removing one required control from a packet should prevent a release decision. |
| Can an independent reviewer detect the wrong host or an old recording? | Give each host a distinct signing key. Swap two packet directories and run with host-specific verification. Repeat using a recording outside the approved age window. |
| Can an existing problem be distinguished from a rollout regression? | Record a failing control on one host before and after a change. Make a previously passing control fail on another host. Both hosts should appear in findings, and only the second should hold the regression gate. |
| Can incomplete evidence hold a rollout? | Make one selected setting unavailable and review with a minimum coverage threshold. The ticket summary should identify the affected host. |

A local fixture exercise collected 64 recordings from 32 simulated hosts with distinct signing keys. The reviewer identified all 24 introduced regressions, including eight PASS-to-UNKNOWN transitions, and rejected a packet swap. This exercise measured the local workflow on one machine. Accuracy on a team's workloads and field adoption need a separate pilot.
