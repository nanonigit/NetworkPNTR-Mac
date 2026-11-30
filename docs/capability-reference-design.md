# Penetration-testing capability reference and selection policy

Status: design input for the active product goal. This review changes planning documents only; it does not install scanners, enable guest networking, run scans, or modify the reference checkout.

## Fixed evidence revisions

| Purpose | Revision | Use |
| --- | --- | --- |
| Existing browser behavior and UI/API parity | `e75ae371ad777ffd1eecdd28d2781a6519b05591` | Reproducible regression and compatibility reference for the existing browser workflows. |
| User-designated sibling capability reference | `b130cff6023316f5aef4021387c7aa71f4be2f25` (2026-11-29) | Reference for penetration-testing capability, evidence quality and operational design. The checkout was clean and was not modified. |
| Current native implementation base | `3d655d6c9199504bf3999ab947cf129ef263b53d` | Identifies the native implementation reviewed for this comparison. |

The browser commit is not present in the sibling checkout's Git object database, so this review does not claim independently verified Git ancestry. The relationship is retained as user-provided context; the two snapshots remain separately pinned and are never conflated.

Primary feature reference: [nanonigit/ARTEX at b130cff](https://github.com/nanonigit/ARTEX/tree/b130cff6023316f5aef4021387c7aa71f4be2f25). Its GitHub default branch and the local clean checkout matched when checked.

The fixed browser remains the regression oracle for the existing 21 workflows and the deployed guest API. Adopting a newer contract requires separate compatibility and migration evidence.

## Decision rule

When the references differ, use the newer upstream first for implementation order and intended behavior, subject to the following adoption conditions. Record both commits and the reason for each chosen behavior.

1. **Pass the non-negotiable safety gate.** A target-facing operation needs a selected, versioned RoE; guest-only execution; enforcement at the actual network boundary; bounded traffic and resource use; explicit approval for scope expansion and high-impact actions; cancellation and cleanup; and auditable provenance. A feature that fails this gate is redesigned before adoption.
2. **Then choose the stronger testing workflow.** Compare protocol and asset coverage, finding quality, evidence integrity, repeatability/retest support, analyst control and measured performance on the same owned synthetic lab. More aggressive traffic or a longer tool list does not by itself count as better penetration testing.
3. **Prefer a verified capability over copied code.** Reuse the stronger behavior and contract when it fits the Mac VM architecture. Do not copy the sibling's weaker default controls or assume a README feature is implemented and safe without source and test evidence.
4. **Keep parity and capability evidence separate.** The fixed browser proves existing product parity; the sibling informs capability decisions. New workflows need their own acceptance cases. API/unit results, actual isolated guest execution and paired UI/accessibility checks are separate gates.

## RoE profiles are selectable and enforced

Before creating or starting a security investigation, the operator selects a named profile such as **Guest lab** or a saved **Authorized target scope**, or creates a custom profile. There is no general-internet scanning preset. With no selection, no target-facing request or packet is sent.

A profile contains:

- an exact allowlist and exclusion list for domains, IP addresses/CIDRs, URLs, ports and protocols;
- permitted test classes and tools, with intrusive, credential, data-write and availability-impacting actions separately controlled;
- request/packet rate, burst, concurrency, duration and output ceilings;
- required approval steps, validity window and a human-readable authorization basis; no contract, personal record or secret is uploaded by default.

Each run stores an immutable, versioned snapshot. Editing a saved profile affects future runs only. Widening an active run's scope requires a visible before/after diff, explicit operator confirmation, and a new audited revision. Selecting a profile records the operator's choice; it does not grant blanket approval to every action.

The same policy is checked at the native request boundary, guest task supervisor and actual dial/packet egress. Immediately before opening a connection, guest network policy checks the resolved destination IP, port and protocol. It repeats the check after DNS changes, redirects or VPN route changes and covers IPv4/IPv6 and alternate protocols. A missing, stale or inconsistent scope fails closed. Cloud model/search connections and general browsing use separate egress capabilities that scanners cannot inherit or use to bypass RoE.

## Capability findings and decisions

| Capability found in the sibling snapshot | Evidence inspected | Decision for this product |
| --- | --- | --- |
| Import reports from nmap XML, nuclei/httpx JSONL and ffuf JSON; typed bbot JSONL ingestion | `agent/scan_ingest_tool.go`, `agent/bbot_ingest.go`; reads are task-workspace confined and scan input is capped at 256 MiB | **Adopt the capability, with stricter scope validation.** Recheck every parsed destination against the selected RoE; keep tool/version/source/hash; classify imported records as candidates or third-party intelligence. Scanner-declared scope is untrusted and cannot auto-verify a vulnerability. This is report ingestion, not proof that scanner binaries are bundled. |
| Findings linked to captured traffic, evidence versioning, reports and retest status | `docs/vulnerability-traffic-evidence.md`, README feature descriptions | **Use as a quality benchmark** for the existing Findings/Traffic implementation. Preserve original bytes and hashes, bind evidence explicitly, show proof strength, and keep retest outcomes distinct from the original finding. Never claim verification from a scanner label alone. |
| Request pacing with per-host/global limits, bounded concurrency and backoff | README noise-governor section and `egress/` implementation | **Adopt bounded controls** when adding active tools. Use conservative defaults, explicit ceilings and cancellation; do not expose an unbounded/aggressive profile. |
| Optional Ghidra static analysis sidecar | `docs/ghidra.md` and `agent/tools_ghidra.go` | **Evaluate as a later isolated capability.** Keep it optional, process untrusted binaries as data, impose resource limits and record artifact hashes. It does not expand network scope. |
| Target approval gate is optional/off by default; authorization-scope mechanism was removed; scanner scope metadata has a documented trust gap | `guard/guard.go`, `intercept/target_gate.go`, `SECURITY.md` | **Do not copy these defaults.** The selectable RoE and fail-closed target enforcement above are stronger product requirements. The scanner import path must independently enforce them. |
| Traffic tampering hooks and SOCKS5/raw TCP proxying | `docs/traffic-tamper-hooks.md`, `docs/traffic-socks5.md` | **Defer.** These increase impact and are not needed for the current feature-parity work. Any future proposal needs a separate threat model, operator-only control, narrow scope, fail-closed behavior and dedicated isolated tests. |

## Phased acceptance

- **Design/API contracts:** RoE profile schema, selection state, immutable run snapshot, safe error states and zero-dispatch checks for missing/stale/expanded scopes.
- **Parser tests:** malformed, oversized, symlinked, duplicate, out-of-scope and prompt-injection-shaped scanner records; prove no imported record triggers a scan or becomes verified automatically.
- **Guest enforcement:** only owned synthetic services in a private lab. Test allowed and denied IPv4/IPv6/CIDR, DNS change/rebinding, redirects, UDP/raw paths if supported, VPN route changes, pacing, cancellation and stopped-guest behavior at the actual egress boundary.
- **Workflow acceptance:** compare existing screens to the pinned browser. For new RoE/scanner workflows without a browser equivalent, use a documented native acceptance case, real isolated guest execution, both languages, keyboard and accessibility checks.

No stage may use an unrelated public target. A successful unit test or mock adapter is not evidence that target egress is controlled. The active task-detail parity work continues independently; this policy adds a capability and safety reference without closing its pending gates.
