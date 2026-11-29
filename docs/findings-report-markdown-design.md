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

## Disposable same-data UI fixture

- The DEBUG-only `--findings-report-review` mode requires `--native-review`, `--no-llm-review`, and a new private diagnostic directory. It rejects every other seed/review mode.
- The DEBUG app bundles the pinned seed script as an app resource. Runtime never reads it from the source checkout; the release build omits the fixture script.
- Verify the script digest before execution. The script accepts only an empty guest database on Linux/aarch64/UID1000 at the exact loopback PostgreSQL service; it creates fixed terminal tasks/findings/assets and no agent activity.
- Read back the 33 findings and report `9101` through the authenticated API. Keep only sanitized report metadata in the private diagnostic receipt; remove the whole temporary VM directory after visual review.
- This seed enables matched-data screen review. It does not prove browser UI parity or persistence behavior.

## Acceptance still open

Unit and offscreen checks do not establish visual parity. Compare the signed native app with the pinned browser using the same finding fixture, in Japanese and English, for populated, empty, stale, copy-success and copy-failure states. Verify keyboard focus and VoiceOver labels before closing the Findings UI gate.
