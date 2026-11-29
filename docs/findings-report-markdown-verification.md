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
