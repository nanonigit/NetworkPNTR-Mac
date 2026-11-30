# Selectable Rules of Engagement (RoE)

Status: required product work; not implemented. The designated sibling checkout says its authorization-scope mechanism was removed. This restores a selectable inspection scope as a new safety capability; the pinned browser remains the baseline for existing workflows.

## Product behavior

- Select a named RoE profile before any target-facing investigation. A task without a profile may do local analysis, but cannot resolve or contact external targets.
- Show the exact profile version, included/excluded targets, protocols/ports, permitted test classes, traffic limits and extra approvals before task submission.
- Profile identity and versions are immutable. Editing creates a version; a running task keeps its selected snapshot. Adding targets/permissions shows a before/after diff and needs explicit confirmation for that task.
- Company/asset catalogs may help populate a profile, but are not authorization. Save literal rules in the task snapshot so later catalog edits cannot widen scope.
- Profile selection never approves destructive, credential, data-write or other high-impact actions. Do not collect authorization letters, credentials or personal data by default.

## Profile and snapshot

Every version contains a stable ID, name, monotonically increasing version and canonical digest; at least one positive rule (exact hostname, explicitly opted-in subdomains, IP or CIDR); optional exclusions that always take precedence; allowed protocol/port pairs and supported test classes; hard request/concurrency/duration limits; and any separate approval requirements. Reject empty positive scope, wildcards/globs, malformed and ambiguous targets, unsupported protocols and limits above platform caps.

Each execution stores the server-validated exact version and immutable snapshot digest. Missing, deleted, stale, mismatched or unverifiable snapshots deny target traffic. Historical versions remain readable for audit and cannot be overwritten.

## Enforcement boundary

The picker is not a security boundary. Enforce the same snapshot at:
1. Native task submission/start, to prevent accidental unscoped starts.
2. Guest task supervision and tool authorization; absent or stale execution context denies target tools.
3. The final guest egress path immediately before connection/packet dispatch. Check the selected hostname rule, resolved destination IP, port and protocol; pin the resolution for the connection; recheck redirects, subsequent DNS results, IPv4/IPv6 and VPN route changes.
4. Guest OS networking, so direct network access, raw sockets, alternate DNS, UDP, VPN and subprocess traffic cannot bypass the target-aware gateway. Cloud-provider and ordinary browsing egress use separate policies.

The guest currently starts without a network device. Preserve this until isolated-guest evidence proves the target-aware boundary. Unsupported target traffic remains blocked during development. Private, loopback, link-local, multicast and reserved destinations remain denied unless the implementation explicitly supports a controlled private-network test.

## API and rollout

The pinned backend has no RoE API. Add a managed, authenticated backend extension and database migration:
- GET /api/roe/profiles lists profile identities/versions.
- POST /api/roe/profiles creates the first validated version.
- POST /api/roe/profiles/{id}/versions creates an immutable new version.
- GET /api/roe/profiles/{id}/versions/{version} reads a version for review.
- Task creation accepts a profile ID/version and stores its validated snapshot atomically. Never trust a client-authored snapshot as authorization.

T21a — Write Go validation/database/API tests first: canonical host/IP/CIDR, exclusions, versioning, caps, malformed input, stale IDs, migration and atomic task snapshot. Use isolated PostgreSQL fixtures only.
T21b — Add native RoE management and task-creation selection in English/Japanese. Show the scope summary; edits create a version; expansion needs visible diff/confirmation. Keep local-only tasks usable, but block target actions without a valid selected profile. Add keyboard and VoiceOver coverage.
T21c — Bind each execution to the exact server-validated snapshot. Legacy tasks without one remain local-only for target access. Test cancellation, stale task/session/runtime, restart and history.
T21d — Enforce the snapshot at guest supervision and every target-facing tool. Approval prompts cannot override exclusions or add an ad-hoc host; expansion requires a new version and confirmation.
T21e — Keep the guest NIC disabled until a target-aware final egress boundary enforces every enabled protocol. Prove allow/deny at the actual boundary using synthetic local targets; test DNS rebinding, redirects, mixed A/AAAA, IPv6, private/reserved ranges, wrong ports/protocols, VPN changes, direct sockets and subprocess bypass. Never use a public target.

No phase is complete from a screen, API response or unit test alone. Final acceptance requires a signed app, disposable guest, real network-boundary allow/deny evidence, restart persistence, both locales, keyboard/VoiceOver and clean-diff review. The sibling target gate informs per-target approval mechanics but does not replace immutable RoE or egress enforcement.

## UI research

Lazyweb desktop searches returned weak adjacent product/marketing pages, not useful policy-configuration screens. Do not borrow their layouts; follow existing native task/settings patterns. The pinned browser remains authoritative only for workflows it contains.
