# Findings report Markdown design

## Baseline

- Browser source: clean commit `e75ae371ad777ffd1eecdd28d2781a6519b05591`.
- Reference screen: `/function/findings/detail`, report card in `web/src/app/(main)/function/findings/detail/page.tsx`.
- The reference presents “Detailed report”, a “Copy” action when content exists, a stale-report warning, rendered Markdown, and an empty fallback.

## Native behavior

- Render the saved report with the same GitHub-style Markdown component used by chat.
- Keep the stale warning visible above the report body.
- Show a localized empty state and no copy button for an empty report.
- Copy the original Markdown string verbatim; show transient localized confirmation and an error if the pasteboard write fails.
- Do not fetch remote images. Permit only HTTP(S) links to open through the system handler; discard other URL schemes.
- Reset transient copy feedback when the selected finding changes and cancel its timer when the detail panel disappears.

## Acceptance still open

Unit and offscreen checks do not establish visual parity. Compare the signed native app with the pinned browser using the same finding fixture, in Japanese and English, for populated, empty, stale, copy-success and copy-failure states. Verify keyboard focus and VoiceOver labels before closing the Findings UI gate.
