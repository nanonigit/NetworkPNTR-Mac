# Selectable Rules of Engagement (RoE)

Status: required product work; not implemented. The designated sibling checkout says its authorization-scope mechanism was removed. This restores a selectable inspection scope as a new safety capability; the pinned browser remains the baseline for existing workflows.

## Product behavior

- For target-facing work, choose either a named RoE profile or the explicit unrestricted mode. Local-only work has no guest network device.
- Show the exact profile version, included/excluded targets, protocols/ports, permitted test classes, traffic limits and extra approvals before task submission.
- Profile identity and versions are immutable. Editing creates a version; a running task keeps its selected snapshot. Adding targets/permissions shows a before/after diff and needs explicit confirmation for that task.
- Company/asset catalogs may help populate a profile, but are not authorization. Save literal rules in the task snapshot so later catalog edits cannot widen scope.
- Profile selection never approves destructive, credential, data-write or other high-impact actions. Do not collect authorization letters, credentials or personal data by default.
- The task-level unrestricted mode disables every RoE-configured destination, exclusion, protocol/port, test-class, request, concurrency and duration restriction. It is never the default, cannot be remembered as a future-task preference, and requires a per-task acknowledgement recorded in the immutable task snapshot and audit trail. Independent protections for high-impact actions remain separate from RoE.
- The app does not collect or independently verify permission documents. In unrestricted mode the user may explicitly choose “authorization unverified; continue”; save that disposition with the task. Never silently treat an unverified target as verified.
- Unrestricted mode never weakens VM-to-macOS isolation: no shared host folders, host shell, Docker socket or arbitrary host RPC. Block the host's VM-management/control endpoints even when target scope is unrestricted.

## Profile and snapshot

Every scoped version contains a stable ID, name, monotonically increasing version and canonical digest; at least one positive rule (exact hostname, explicitly opted-in subdomains, IP or CIDR); optional exclusions that always take precedence; allowed protocol/port pairs and supported test classes; request/concurrency/duration limits; and any separate approval requirements. Reject empty positive scope, wildcards/globs, malformed and ambiguous targets, unsupported protocols and limits above platform caps. Unrestricted mode is a task execution choice, not a reusable empty-scope profile.

Each execution stores the server-validated exact version and immutable snapshot digest. Missing, deleted, stale, mismatched or unverifiable snapshots deny target traffic. Historical versions remain readable for audit and cannot be overwritten.

## Enforcement boundary

The picker is not a security boundary. Bind the chosen mode and its acknowledgement to one immutable task execution. Enforce the resulting decision at:
1. Native task submission/start, to prevent accidental unscoped starts.
2. Guest task supervision and tool authorization; absent, stale or ambiguous execution context denies target tools. Unrestricted access only starts from the explicit task mode and its recorded acknowledgement.
3. In scoped mode, the final guest egress path immediately before connection/packet dispatch checks the selected hostname rule, resolved destination IP, port and protocol; pins the resolution for the connection; and rechecks redirects, subsequent DNS results, IPv4/IPv6 and VPN route changes. Unrestricted mode deliberately skips all RoE checks, including destination, port/protocol, test-class and per-profile traffic limits.
4. Guest OS networking, so scoped-mode direct network access, raw sockets, alternate DNS, UDP, VPN and subprocess traffic cannot bypass the target-aware gateway. Unrestricted mode allows target network access only while that task is active and still blocks VM-management paths into macOS. Cloud-provider and ordinary browsing egress use separate policies.

The local-only guest currently starts without a network device. Scoped and unrestricted task modes must add network access only after isolated-guest tests prove task ownership, cleanup on stop, host isolation and the intended policy behavior. Unrestricted mode removes RoE destination limits by design; it does not expose macOS files or host control endpoints. Never run the acceptance fixture against a public target.

## API and rollout

The pinned backend has no RoE API. Add a managed, authenticated backend extension and database migration:
- GET /api/roe/profiles lists profile identities/versions.
- POST /api/roe/profiles creates the first validated version.
- POST /api/roe/profiles/{id}/versions creates an immutable new version.
- GET /api/roe/profiles/{id}/versions/{version} reads a version for review.
- Task creation accepts a profile ID/version and stores its validated snapshot atomically. Never trust a client-authored snapshot as authorization.

T21a — Write Go validation/database/API tests first: canonical host/IP/CIDR, exclusions, versioning, caps, malformed input, stale IDs, migration, atomic scoped snapshots, explicit unrestricted mode, missing-ack rejection, unverified-authorization disposition and audit records. Use isolated PostgreSQL fixtures only.
T21b — Add native RoE management and task-creation selection in English/Japanese. Show scope details for scoped mode; edits create a version and expansion needs a visible diff/confirmation. Add a separate unrestricted choice with a clear warning, per-task acknowledgement and “authorization unverified; continue” disposition. Local-only tasks remain networkless. Add keyboard and VoiceOver coverage.
T21c — Bind the exact mode and server-validated scope snapshot (or unrestricted acknowledgement and authorization disposition) to each execution. Legacy tasks without an explicit mode remain local-only. Test cancellation, stale task/session/runtime, restart and history; never fall back to unrestricted.
T21d — Enforce the task mode at guest supervision and every target-facing tool. Scoped mode enforces the RoE; unrestricted mode skips every RoE-configured limit only after explicit acknowledgement. Separate high-impact action confirmations and VM-to-host protections remain active.
T21e — Keep local-only guests networkless. Prove scoped allow/deny and unrestricted reachability against owned local fixtures only; test DNS rebinding, redirects, mixed A/AAAA, IPv6, private/reserved ranges, wrong ports/protocols, VPN changes, direct sockets, subprocess paths, host-management endpoint blocking, task-stop revocation and audit records. Never use a public target.

No phase is complete from a screen, API response or unit test alone. Final acceptance requires a signed app, disposable guest, real network-boundary allow/deny evidence, restart persistence, both locales, keyboard/VoiceOver and clean-diff review. The sibling target gate informs per-target approval mechanics but does not replace immutable RoE or egress enforcement.

## UI research

Lazyweb desktop searches returned weak adjacent product/marketing pages, not useful policy-configuration screens. Do not borrow their layouts; follow existing native task/settings patterns. The pinned browser remains authoritative only for workflows it contains.
