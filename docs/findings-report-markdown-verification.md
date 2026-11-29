# Findings report Markdown verification

## Fixed comparison target

- Browser: clean `e75ae371ad777ffd1eecdd28d2781a6519b05591`.
- Mac implementation commit under review: `dca8110e58c06272f82f7ad429b5c348ee36a248`.
- Mac pre-change commit: `0c69fc28a1578b83804716d641d1f08ff40f093e`.
- The clean browser snapshot contains 21 navigation features. `browser-settings` is absent and is not part of the Mac feature catalog.
- The checked-in `dist/NetworkPNTR Mac.app` bundle is stale and is not a valid UI comparison build; build a fresh app from the Mac commit above before recording paired screenshots.

## Software checks

`swift test` passed all 1,266 tests across VMProbe (48), Mac (380), MCP (11) and Core (827); one pre-existing external accessibility test was skipped. The report-specific clipboard tests (2), shared Markdown renderer tests (2), localization catalog tests and the bilingual Findings detail hosting test passed. The detail test covered populated and empty report content in both languages without extra API requests. A focused rerun after extending the empty-state fixture also passed.

`swift build -c release` passed. It emitted existing warnings in `EvidenceExportFile.swift`, `BackendProbe.swift`, `VMProbe.swift` and `RootView.swift`; this change introduced no warnings in the edited renderer/report files. This is a local build result, not a signature or hosted CI claim.

## UI parity

The live local browser showed version `local-e75ae371ad777ffd1eecdd28d2781a6519b05591`. Its detail page uses the “Detailed report” heading, “Copy” action, rendered Markdown, and a long scrollable report body. A paired native run with the same fixture was not performed; Japanese/English populated, empty, stale and clipboard feedback screenshots/interactions remain required. No UI acceptance is claimed by this software record.

## Same-fixture diagnostic preparation

The DEBUG-only `--findings-report-review` mode is guarded by the independent native-review/no-LLM plan and a new private diagnostics directory. The DEBUG app bundles `findings_seed_guest.py` as a resource, verifies its pinned SHA-256, and reads it from the app bundle rather than the checkout. The release package omits it. A first run exposed a UI-blocking source-tree file access; sampling showed the main thread stuck in filesystem metadata/open calls. Bundling the script removed that dependency.

The fresh debug app built and passed strict code-signature verification. Its bundled script SHA-256 is `6b0d66d763d2004e1133d648cbd54281035e00b70ef1413b6ef2faeb730bc665`. A new app-owned Apple Silicon Linux VM started with 2 vCPUs, loopback-only networking and no shared mounts. The no-LLM check passed; the guest seed required Linux/aarch64/UID1000 and the exact loopback PostgreSQL DSN. Authenticated API readback verified 33 Findings and the exact report 9101 (47 UTF-8 bytes, SHA-256 `f75aab84f27ce3d3e334d1bd0b003840c0be90e5aba4a7bd592a23dacf34b01e`, not stale). The sanitized receipt contains these fields only. The temporary Keychain session was removed and the VM stopped after review.

Native inspection confirmed the Findings list renders the 33-row summary and list controls. Paired interaction with the pinned browser, report detail/copy feedback, empty/stale states, keyboard and VoiceOver, and bilingual screenshots remain unaccepted. The diagnostic harness does not claim UI parity.

Root cause and prevention: (1) the diagnostic stopped before reaching its review-ready marker; (2) the main thread was synchronously opening the fixture script; (3) the script URL came from the compiler's source path; (4) the app runtime cannot rely on a source checkout being locally readable; (5) the debug bundle previously had no fixture-resource packaging rule. The build now copies the fixed fixture into DEBUG app resources, runtime reads from `Bundle.main`, the size is bounded and the SHA is pinned. Focused `NativeReviewPlanTests` passed 7/7, `test_findings_seed` passed 9/9, the debug app built and verified, and the fresh-VM seed/readback completed. The clean fixed browser UI comparison is still pending.
