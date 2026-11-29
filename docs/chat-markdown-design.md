# Chat answer Markdown design

## Reference and behavior

The behavioral source is `web/src/components/transcript.tsx` and `web/src/components/markdown.tsx` at fixed browser commit `e75ae371ad777ffd1eecdd28d2781a6519b05591`. The chat route passes the `chat` flag to `Transcript`. Its `AnswerBlock` treats `result` and chat `text` events as full answers, fetches the event detail when the row approaches the viewport, renders non-error content through `ReactMarkdown` with `remark-gfm`, and uses the list summary while detail is loading or unavailable. Error answers remain literal text.

## Native behavior

- Render `result` and `text` events as assistant answers. Keep user events literal and retain the existing compact rendering for thinking, tool and other events.
- Show the list summary immediately. Fetch full detail through the existing conversation/sequence detail service when the lazy row is mounted. An inline detail avoids the request. A failed or empty detail falls back to the summary without exposing raw server errors.
- Tie each request to the exact conversation ID, sequence, kind, summary and inline detail bytes. Cancellation, row removal or conversation changes must not display a stale response.
- Render headings, paragraphs, inline emphasis/code, ordered and unordered lists, task lists, block quotes, code blocks, thematic breaks, tables, links and strikethrough using the native Textual GFM renderer. Error events remain selectable plain text.
- Preserve selectable content and allow only user-activated `http` and `https` links through the transcript's existing URL handler.

## Isolation and dependency

Assistant output is untrusted. The Markdown parser removes image URL attributes before rendering, leaving alt text visible. This prevents Markdown from causing host-side network requests; remote images are an intentional divergence from the browser renderer to preserve the app's guest-network boundary. Raw HTML is not enabled. Pin Textual to the signed `0.5.0` release and record its resolved dependency graph and notices in `Package.resolved` and `THIRD_PARTY.md`.

## Acceptance gates

Automated tests cover lazy detail loading, fallback, inline data, cancellation and owner/sequence isolation; renderer tests cover GFM table/list structure and absence of image URL attributes. These checks do not establish visual parity. Keep the fixed-browser/native screenshot pair, copy/select behavior, link activation and a response containing each supported block type as manual acceptance gates.

Lazyweb desktop search returned unrelated transcript and Markdown-copy examples with moderate/weak relevance; it is not used as a visual authority. The fixed browser remains authoritative.
