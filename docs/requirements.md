# Requirements and completion goal

Build a native macOS ARTEX application, a separate private repository `nanonigit/networkpntr-mac`. On this Apple Silicon Mac, launch, operate, stop, update and recover ARTEX without browser, Docker Desktop, terminal commands or a manually started server. SwiftUI owns the user interface; autonomous shell execution and PostgreSQL run only in an app-managed Linux VM.

## Release acceptance criteria

R1. All 21 upstream navigation features, every page/detail route and their controls are accounted for in feature-map.json; no functional omission is silently accepted. Final release requires equivalent workflows, not just similar-looking screens.
R2. Browser commit e75ae371ad777ffd1eecdd28d2781a6519b05591 is the reference. Compare identical fixtures, validation, errors, empty states, progress/SSE, cancellation, mutations, exports and persistence. Each case has separate automated/API and human-observed UI evidence.
R3. Native sidebar preserves Features/System hierarchy, wording, ordering and task/detail relationships. Native menus, keyboard access and window behavior may improve ergonomics; differences require a documented reason and parity case. Use Lazyweb as secondary evidence; upstream is authoritative.
R4. No host shell execution by agents, no Docker socket, no shared host directories, no arbitrary host RPC. Guest networking is off initially. Later grant explicit egress/target policies; cloud credentials never appear in logs or Git.
R5. Start/stop/restart, failure, crash, disk-full and update rollback are tested. Persist data on a guest-owned disk. Existing browser installation remains a separate preserved reference; migrate only via a tested explicit import.
R6. Package a locally runnable .app; production signing, notarization, clean-Mac install, licenses and verified restore are final-phase gates. Phase 1 supports Apple Silicon only, macOS 15+; Intel support is not claimed.
R7. No fake task/LLM results or phase-completion claims. Distinguish lifecycle state, guest-ready evidence and API readiness. A new server response does not prove a native workflow works.

The current authorized first milestone is Phase 0 documentation and Phase 1 executable VM proof. Later phases remain required by the full goal, and cannot be marked complete by a mock UI or browser wrapper.

A3 content-verification extension: hash every byte of the actual near128MiB attachment through authenticated vsock using bounded memory. Preserve generic JSON4MiB limits, session revision isolation, cancellation/VM-stop descriptor ownership and the fixed browser. One successful response must have the expected metadata size and exact HTTP framing; incomplete/oversized/encoded/ambiguous responses fail. This proves received bytes, not a filesystem snapshot under concurrent guest writes. Full native attachment UI and download/export workflows remain separate acceptance gates.

Attachment progress/cancellation extension: report monotonically increasing multipart-body bytes actually written, excluding credentials/HTTP headers/host paths. Bound delivery rate and keep the final body-written event distinct from server acceptance. A cancelled task, VM stop, logout or superseding login must not revive a transfer or accept its obsolete result. Verify real signed-VZ mid-transfer cancellation and stop separately from socket/unit tests; preserve browser fixtures and cleanup owned partial uploads after restart.

A4 attachment draft requirements: preserve returned name/path/size, discard optional guest abs from native send/presentation, validate a single uploads/basename with bounded nonnegative size. Attachment-only messages must reach the existing send route, while empty text plus no attachments fails before transport. Per-conversation attachments must not cross selection/reset lifetimes. Match browser optimistic send clearing and failed-send restoration, preserving newer edits and newly added attachments. Removing a card changes local draft only, never deletes guest data. Stop restores unconfirmed optimistic submissions; reset clears all. Conversation creation/upload handoff and picker/cards remain required subsequent gates.

A4.2 upload ownership: feature code uses an authenticated typed attachment capability with no caller bearer. Empty selection/unsupported capability fails before creating a conversation. New-draft selection creates once and uploads to that new positive ID; existing selection uploads directly. Preserve the original/newer draft text and returned metadata during handoff. A selection change may cache results for the original owner but cannot steal selection. Support one operation per origin/target, explicit cancellation, stop/reset and confirmed-deletion invalidation; stale results/progress cannot affect a newer operation. Failed deletion preserves existing draft data. Never delete already accepted guest files merely because a local task was cancelled. UI controls and complete end-to-end acceptance remain later gates.


When sending a chat draft, use the pinned browser ECMAScript trim semantics for the empty guard, wire message and failed-send restoration. Preserve newer draft revisions and attachment-only sends. Service calls preserve their supplied message bytes; their empty guard uses the same whitespace set. UI gating is a separate A5 gate.


A5 attachment UI: use a window-owned native multiple-file panel, excluding directories/packages; cancellation creates no conversation. Show uploaded relative filename, byte size, local-only removal, upload progress and visible safe error. Keep file access scopes for the transfer lifetime and release on success/error/cancel; leaving the screen cancels owned tasks/panel. A stale panel completion cannot upload into a different conversation. Allow attachment-only send with shared ECMAScript whitespace; disable send while busy/loading/uploading/running. Compare actual native interactions with the pinned browser using synthetic disposable files and no provider credentials.


A6 persisted user messages: display full plain text and read-only attachment name/relative path/size cards from inline or lazily fetched Detail JSON {text, attachments}, matching pinned UserRow. Load only mounted user rows, preserve summary on empty/error replies and show a safe retryable failure. A cancelled, disappeared, updated or different-conversation row cannot accept an old detail response. Keep validated metadata and ignore abs; malformed unsafe attachment records fall back to literal body text. No file open/delete/download or host RPC is introduced. Compare structured/plain/empty/error/Unicode fixtures against pinned source and actual browser/native rows.


A7 matched restoration requirement: disposable native and pinned browser both have zero LLM profiles before and after restart. Real picker upload, mixed text/card and attachment-only sends must receive backend503, restore the original draft/cards, retain uploaded files and not create user activity. Test-only mode must reject conflicting diagnostic seed flags before VM start. No production network or UI change.


A7 error correction: a known no-LLM send503 must show a static LLM-setup instruction, never a database diagnosis. Only exact pinned catalog strings may map to that instruction; arbitrary/malformed/extended error bodies remain hidden. Other routes/statuses retain their existing behavior.


R8. Final supported application languages are English(en) and Japanese(ja) only. Provide an explicit persistent switch; changing it updates app-owned navigation, controls, accessibility labels, validation/errors, builtin default names/descriptions and newly generated backend system messages. Check first run, switch in both directions, restart, existing guest state and language fallback. No Chinese/Korean product-owned text may remain in either locale. Do not rewrite user-entered data, imported documents, existing chat transcripts, source code or model quotations to pass the UI audit; custom names remain intact. Pinned browser comparison remains fixed; intentional en/ja-only divergence must be documented.


L1 language foundation: represent only en/ja in the public type; choose the first supported system preference for a fresh install, otherwise English. Persist explicit user selection independent of later system-language changes. Invalid or non-string saved preference normalizes to English. Preserve unrelated defaults and do not store cloud/backend credentials in language preferences. This core stage adds no UI and does not satisfy R8 alone.


L2 shell gate: expose exactly English/日本語 in an always-accessible native picker; translate shared navigation, feature titles and root unavailable/detail messages with en/ja resources. Switching must keep the same runtime/auth/chat identity, draft, attachments and selected conversation. Package compiled catalogs in the signed app. Both language resource lookups must work independently of host language; missing Japanese entries fall back to English. This shell gate does not close untranslated feature interiors/backend output.


L3 Chat controls: localize native Chat list/header/composer, attachment card actions/progress/native file panel, transcript empty/loading/detail actions and mention controls in en/ja. Keep text/caret/IME, selected IDs, async generations and files unchanged on locale changes. Translate only byte-exact pinned builtin Auto/pentest names/descriptions under their known agent keys; preserve customized/unknown content. Existing conversation titles retain source data until provenance-aware new-title handling. Core error strings and backend output sync remain separate explicit gates.

L4a error foundation: replace native static validation payload strings with typed BackendValidation values and a bilingual error presenter. Preserve existing Japanese LocalizedError compatibility during staged store migration. Explicit language lookup must not inspect OS preferences or stringify unknown errors. Status/Keychain numeric codes may be interpolated, but arbitrary server bodies/paths/secrets must never be presented. This infrastructure stage does not close UI error switching or R8.

L4b Chat errors: store safe typed AppErrorMessage values, render at current view locale without replacing views, issuing requests or mutating draft/attachments/selection. Keep computed Japanese String compatibility for diagnostics/old tests. Cover list/history/send/stop/workspace/upload/partial-delete/mention pagination/body/details; preserve cancellation/generation/owner checks. Unknown errors reduce to a typed fallback without retaining raw data. RED/GREEN store tests, full regression, reviewer, signed build, then actual native/browser failed-send locale comparison are distinct gates. Lazyweb query chat error retry message returned weak adjacent DoorDash metadata (similarity.385), not visual proof; existing fixed error UI remains authoritative.

L4c migrated screen error/notice gate: AuthenticationSession, LLMStore and DashboardLoadState retain AppErrorMessage identity, with Japanese computed String compatibility. LLM confirmed notices retain catalog keys, independent of failed refresh; resolve error/notice text at current view locale in auth, LLM settings/editor/rotation and dashboard. No locale-triggered authentication/mutation/poll reset or password/API-key persistence. Keep forms, terms agreement, generation and last-good data unchanged. Surrounding untranslated controls and terms language remain separate gates. Tests cover validation, unknown-error sanitization, confirmed-save/failed-refresh and cached-dashboard preservation. Lazyweb settings inline validation error returned weak adjacent Gopuff captcha metadata(.356), not inspected visual evidence. Actual native/browser switching remains deferred until user unlocks Mac.

L5 authentication/terms: translate all native auth labels via typed catalog; load both pinned terms documents once with a typed AuthTerms.loadAll API and resolve current locale in the existing sheet. Preserve password/confirmation/agreed/focus bindings, task identity, submit behavior and phase-clear boundaries. Follow pinned browser read gate: reset per sheet opening, preserve readToEnd within the open sheet across locale changes; no new language-keyed view identity. Full28-entry terms documents must exactly match fixed auth.terms per locale; no legal-content rewriting or runtime network. Native-specific automatic setup-token handling and fixed username keep accurate native instructions. Resource/API tests RED/GREEN, review/full tests/signed resources; live native/browser controls/scroll/read gate remain pending until Mac unlock. Lazyweb terms agreement modal: moderate Postman metadata(.479), not inspected visual proof.

L5 adjacent read-gate repair: initial empty scroll geometry must not grant read completion before a document is loaded. Track a safe per-sheet reading progress and include documentLoaded in the Equatable viewport observation so a newly loaded short document can become readable even if atEnd remains true. Failed/empty documents cannot enable Agree; loaded document end latches within open sheet across locale, fresh sheet starts unread. This is a functional read gate, not stronger login authorization; the existing explicit agreement checkbox remains unchanged. Separate RED/GREEN and deferred actual scroll comparison.

L6 LLM UI: migrate settings/cards/editor/model picker/rotation/global retry/numeric validation/help to typed en/ja catalog. Add single-pass named placeholder formatting so opaque model names, masked key hints and values cannot be recursively reinterpreted as template tokens. Preserve tags/raw API enums/prefix keys/bindings/invalid text/dirty flags/sheet ownership and existing fieldGeneration only on confirmed reload/save. No locale id/task or network/mutation changes. Research Lazyweb AI model provider settings returned moderate V7 metadata(.535), not inspected visual evidence; fixed LLM browser remains reference. RED/GREEN catalog/format tests, full regression/review/signed bundle; actual native/browser switching stays deferred by user Mac unlock.

L7 Dashboard UI: localize headings, groups, empty/stale/loading states, selectors, chart axis/series/legend/accessibility, summaries, period counts, asset/traffic/system panels. Keep metrics/calculations/date identities/queries/polling/selection IDs/tags/navigation unchanged. Known task/engine/severity labels match pinned status dictionaries; exact raw identifiers only, unknown text preserved. Activity types localize known5codes while custom tool names/workers/summaries remain literal. Chart series and legend scale use matching localized keys; color/selection parity needs actual UI. Reuse single-pass opaque formatting. RED/GREEN resource/status/metric invariance tests, review/full tests/signed resources; native/browser remains deferred until unlock. Lazyweb usage analytics dashboard: strong Google Analytics metadata(.631), not inspected visual proof; fixed browser is authoritative.

L8 runtime/parity: translate controls, six lifecycle states, sidebar status and feature-comparison table/counts at current locale. Preserve nativeStatus gate, feature IDs/browser paths and unknown feature titles. Store a safe AppErrorMessage alongside existing raw diagnostic strings in VMController/DesktopRuntime; clear it at the same start boundary, set it only in existing fail/catch boundaries. RuntimeError classes map to safe catalog keys, never interpolate arbitrary stage/path/detail; unknown framework errors get a runtime-specific fallback. No VM config/capabilities/protocol/state transition/auth/disk/poll changes. Keep raw guest logs and CLI diagnostics unchanged. RED/GREEN resource/state/failure boundary tests must not launch a VM; review/full tests/signed resources. Actual native/runtime controls and standard OS menus remain pending; SwiftUI locale alone does not localize standard AppKit menus. Lazyweb virtual machine status settings returned weak adjacent Height metadata(.383), not inspected visual proof.

L9 menu boundary: retain existing NSMenus/actions/responder chain/shortcuts/targets/enablement. Translate only recognized native action+known static title pairs; registered window/help/services menu identities and guarded root header names identify standard groups. Unknown/custom/attributed/custom-view items and dynamic window/service names stay literal; do not rebuild menus. Update from app language and at AppKit didBeginTracking, resolve current main menu each time (SwiftUI may replace it). One selector observer with explicit stop; no timer/action invocation/persistence/VM changes. TDD synthetic-menu metadata/roundtrip/unknown and observer replacement/stop tests plus28-key catalog; actual OS menu dispatch and all dynamic/unknown coverage remain pending until unlock. Lazyweb desktop application menu bar returned weak adjacent Cluely metadata(.340), not inspected visual proof. Use the narrow AppKit interop boundary per installed skill; SDK NSMenu notifications and NSApplication registered-menu properties checked locally.

T1 Tasks finite core follows tasks-core-design.md: all current create options plus list/detail/metadata/control/batch/delete, strict identity and mutation outcomes, bilingual typed validation; no active selection side effect, no UI completion claim. RED/GREEN/full regression/review/signed build precede real VM/reference and UI acceptance.

T2 Tasks state follows tasks-state-design.md: observable list/detail read states and selected ID, race/lifecycle guards, explicit confirmed/rejected/unconfirmed mutation outcomes for all finite T1 operations, retained confirmation across refresh failure, no automatic mutation retry or active selection,10-second cancellable polling. No screen/feature/runtime acceptance. Backend state only; Lazyweb out of scope. RED/GREEN, controlled response-order/cancel/reset tests, full regression, review and signed build required.

T3 follows tasks-ui-design.md: wire native list/detail, search/status/sort and finite rename/pin/control/delete actions to the retained per-window T2 store, authenticated routes and dashboard task navigation. Bilingual controls, safe uncertainty and five default-off cleanup flags; no language-driven view replacement. Feature becomes in_progress only. Creation, categories/archives/bulk/advanced detail and runtime comparison remain required later. RED/GREEN presentation/controller/layout tests, review/full regression/signed build; actual native/browser comparison deferred until unlock.

T4 follows tasks-create-design.md: implement creation option catalogs and all12T1body fields in native form with ordered profiles, source/company/category selectors, template application and stable rule rows. Captured context IDs guard all inputs, async loads and submit/close. Creation is explicit once; confirmed clears even if refresh fails, unknown retains draft and blocks resubmit. Native attachments/template/category management and whole-task/runtime/UI parity remain open. RED/GREEN, controlled race tests, full regression/review/signed build; actual comparison after unlock.

B1 boot diagnostics follows boot-preflight-design.md: separate blank/nonblank from scan execution failure, preserve fail-closed formatting, add private one-boot read-only VMProbe preflight with fixed sanitized report. Use only fresh disposable state and verified separate candidate; no user-data/guest-policy change. TDD/report/guard tests, controlled old/new-profile single experiments, review/full regression/signed build. Kernel reliability/root cause and visible parity remain open; no Lazyweb for infrastructure.

T5 staging transport follows tasks-staging-design.md: authenticated finite UUID staging upload using existing bounded multipart/vsock transfer and session revision/progress guards. Validate exact guest draft paths and preserve raw Unicode; never turn guest paths into host URLs. TDD malformed/status/count/stale-auth/cancel/header tests, review/full regression/signed build. Creation-model/UI/description manifest and actual VM/browser upload acceptance remain next gates; no UI work or Lazyweb in this transport phase.

T6 follows tasks-staging-ui-design.md: connect T5 transport to retained creation draft ownership, explicit selected-file picker, cancellable progress and exact en/ja browser manifest. Preserve text across close, rotate draft on discard/reset/confirmed create, guard stale operations and block submit during upload/picker. TDD and review/full regression/signed resources; no actual UI parity until unlock.

T7 follows task-staging-runtime-design.md: bounded one-boot actual staging/upload/download collision exercise on a fresh private source-kernel candidate, compared with a fresh pinned Docker reference; no agent/task/conversation/cloud or user data. Fixed synthetic fixtures, normalized full-log audit and preserved failures; TDD/negative fixtures/review/regression before hardware. UI/OS-picker/restart reliability remain separate open gates. Infrastructure only; Lazyweb out of scope.

T8 follows task-template-management-design.md: full native template manager (list/new/create/edit/delete, category and interception rules), save-as seed from creation, safe uncertainty and captured ownership, en/ja labels. Source contract/negative tests RED/GREEN, review/full regression/signed resources; actual OS/UI/live workflow comparison stays open. Fixed baseline and VM isolation unchanged.

T9: migrate category CRUD and single/batch task assignment from the pinned browser without starting agents. Preserve counts, literal names and exact IDs; clearing requires explicit null. Capture partial failures without raw server messages. Category UI, creation inline category creation, list filters and live parity remain required follow-up gates.

T10: native category management must support new/rename/delete, category/uncategorized task lists, explicit single/batch moves, drag/drop alternative, filtering Tasks by category and inline create/select from task creation. Preserve literal names/drafts and enforce captured ownership, session reset and uncertain outcomes. Actual native/browser keyboard/layout/drag/drop persistence comparisons remain acceptance gates.

T11: verify finite category/template CRUD and linkage on one fresh isolated VM plus a separate disposable pinned reference. Compare normalized results, exact Unicode and negative assignment receipts; do not create/launch agents or change browser/user state. Actual live-task moves/creation, durable restart and visible parity remain required later.

T12: migrate main task-list cross-filter checkbox selection, select-visible/clear, eligible batch pause/resume, confirmed category move and serial deletion with progress/five default-off cleanup flags. Distinguish confirmed/rejected/unconfirmed/not-started per ID, retain failed deletion selections and exact counts/warnings. Never retry unknown automatically; cancel navigation/session safely. Bulk archive and real task/visible runtime acceptance remain required subsequent work.

T13: implement pinned cold-task archive list/detail, single and batch queue/archive/restore/delete and explicit retry contracts. Distinguish202accepted jobs from completed work; exact Int64 IDs/counters, topologically reordered batch ownership, forward-readable states/formats and literal task text. No host path/package execution or automatic retries. Native archive workspace/UI, polling,404 restoration reconciliation, live jobs and durability remain subsequent required gates.

T14 archive state requirements: retained paginated/search/state reads, page-local checkbox selection, single-flight two-second polling, selected-detail ownership, and accepted-restore identity reconciliation. Only a detail404 for a captured accepted restore may notify live-task refresh; page disappearance, unrelated404, failed reads and stale sessions cannot. Stop retains pending receipts; authentication reset clears them. Native tabs/actions/runtime parity remain subsequent gates.

T15 archive action requirements: capture explicit single/batch archive, restore, permanent delete and failed-state retry contexts; share exclusion with TaskStore category/bulk/ordinary operations and archive reads.202means accepted only, no optimistic deletion/restoration. Reordered partial batch receipts remain per-ID, never auto retry uncertainty. Capture unknown task/archive identity sets with explicit acknowledgement; cancellation/reset/stop must not unlock in-flight writes prematurely. Native UI and real-job/browser acceptance remain required.

T16 archive UI requirements: native live/archived tabs, server search/state/page20 with10/20/50sizes, page checkbox selection, nine reference columns, typed progress/error/warning summaries, restore/delete/retry per-row and bulk, captured confirmations with permanent-delete totals, en/ja outcomes and unknown acknowledgement.202is queue acceptance only. Restore reconciliation triggers live data refresh; tab/read lifecycle survives locale/sidebar and resets on logout. Real keyboard/AX/visual/runtime parity remains required after unlock.

T17 archive runtime requirements: fresh disposable state only, fixed terminal tasks and exact synthetic bytes seeded without normal createTask/launchTask, bounded native API archive/restore/delete checks versus pinned reference, same-disk restart durability, no live profiles/LLM/agents/host commands. Split prerequisite fixture boundary verification (T17a) from actual VM/reference operations (T17b); neither alone closes runtime acceptance. Preserve failed experiments; never promote kernel candidate by a single run.

T17b Core exercise contract: required guest-only fixture control for quarantine/repair of the ready archive for fixed task7101 plus zero-agent audit; bounded120polls/45sec stage budget, no automatic write retry. Phase2 proves initial terminal rows/files, bulk archive, deliberate restore_failed then explicit retry, restored exact metadata/files, second delete and first rearchive checkpoint. Phase3 consumes same-disk checkpoint and proves persisted ready archive and final restore/files/second deletion. Injectable clock/sleep and fake fault control are unit-test dependencies, not runtime evidence. Probe/reference/hardware integration still required.

T18 Tasks main-list pagination: mirror the fixed browser's client-side pagination over the complete GET /api/tasks snapshot. Apply filters and ordering before slicing; default to20 rows with10/20/50 choices, a localized range, numbered page windows with ellipses, and previous/next controls. Reset to page1 when search, status, category, sort, direction or page size changes; clamp to the last valid page when matching rows shrink. Select-all applies only to the visible page, while selected task IDs persist across pages and filters until the task disappears or selection is cleared. Pagination adds no network request or agent action. Keep page size/page through locale and sidebar changes; authentication reset returns to page1 and20 rows. Test boundaries, empty and end states, filter resets, selection retention and bilingual controls; paired fixed-browser/native keyboard and VoiceOver acceptance remains required.

F1 Findings finite foundation: preserve the complete pinned findings workflow as the final target: flat/grouped/asset views, filters/sort/independent pagination/preferences, stats, cross-page export selection and four export formats, inherited read-only detail/provenance, triage/name/class editing and deletion, traffic/evidence binding/order/body/download, report rendering/generation, lineage, deepen and retest/history/active status. F1 implements typed finite list/group/tree/stats/task-list/detail/update/delete contracts only; no native UI or agent-starting action is exposed or exercised. Source is clean e75ae371. Exact Int64 identities/counters, Unicode literal user data, explicit-null arrays, requested page/context ownership, unknown read enums, known write enums and cancellation/error boundaries are required. API handles are standalone finding_id, distinct from per-task node id; inherited or legacy no-handle rows cannot mutate. Failed compound patches can already have applied earlier fields on the source server: never claim rollback or auto replay from HTTP failure. Whole Findings/full21/real VM/reference/UI/export/traffic/lineage/retest/deepen gates remain mandatory and open.

F2 Findings state requirements: retain flat20/group10 and independent expanded-group cursors, server filters/sort and asset-scope navigation; cross-page/filter export selection keyed by standalone finding_id, restricted to owned visible rows when adding; current detail/context ownership; independent whole-table stats; last-good/stale safe errors; reject late/cancelled/stopped/reset responses. Browser flat/grouped refresh5sec, tree snapshot only on entry/filter/mutation/explicit refresh; stats independent5sec. Poll only loaded expanded groups present on current header page. Clamp out-of-range pages with one bounded corrective read. Mutations use captured owner and visible/detail record, no inherited/legacy writes, single in-flight gate retained across stop/reset until terminal. Local validation/pre-cancel means not started; all failures after handoff to service are conservatively unconfirmed, including4xx because source compound PATCH can partially commit. Unknown IDs block subsequent writes until explicit session-owned acknowledgement; successful reads never clear uncertainty. Same-session stopped/cancelled completion retains unknown identity; reset/new session discards old presentation without releasing the pending write early. Confirmed edits/deletes update known cached rows and mark snapshots stale; later read failure cannot erase confirmation. No actual task/agent/VM/UI action. Full Findings/full21 and all advanced/runtime/visual gates stay open.


F3.1 adds captured native screen confirmations and bounded browser-equivalent view/filter preferences; see findings-screen-design.md. Actual controls, visual/keyboard/AX comparison and full Findings remain pending.


F3.1 completed finite coordinator checks only; F3.2 must connect the per-window coordinator and implement native controls. Keep Findings pending until that integration. Unsent drafts survive stop only for the same session/finding; dispatched or uncertain edits never become replayable drafts.


F3.2 exposes native flat/grouped/asset Findings views, six stats, server filters/search/sort and independent pagers, cross-page selection, read-only provenance/detail, captured edit/status/delete/unknown confirmation and task navigation. Retain per-authenticated-window state across sidebar/locale; logout clears private state. All strings en/ja; literal content unchanged. Advanced F5 controls remain explicitly pending. Offscreen tests do not close actual browser/keyboard/AX acceptance.


F3.2 native basic Findings controls are now wired and in_progress. Full acceptance still requires actual unlocked browser/native keyboard/AX comparisons, F4 VM/reference changes and F5 advanced workflows. See findings-ui-verification.md; do not equate offscreen coverage with rendered acceptance.


F4a prepares fixed developer-only33Finding/11terminal-task/12group/3asset/inherited/legacy data under guest-only exact-DSN/fresh-DB/transaction boundaries. No task/agent launch or normal startup hook. Real complete-schema PostgreSQL proof is required before fixture acceptance; see findings-runtime-design.md.


F4a fixed seed boundaries and actual PostgreSQL component proof are complete; this does not accept Findings APIs/VM/UI. Post-handoff timeout or lost commit acknowledgement remains unconfirmed. F4b actual guest/reference service and same-disk tests remain mandatory. See findings-seed-verification.md.


F4b finite native/reference experiment must cover all33seeded findings, twoflatpages, twogroupheaderpages and independent8101group pages, all4severity/9status/3class/12task filters, literal search and asset scopes, node-vs-finding identity, inherited/legacy readonly, trim-preserving edits, separate status update, actual partially committed compoundPATCH, explicit uncertainty acknowledgement, two deletions and same-disk persistence. No tasklaunch/agents/external destinations; audited fixed fixture only. Core/fake tests do not close actual VM/reference/UI gates.


F4 source inspection additionally found generated asset sentinel __none__/kindnone has a fixed Chinese label in db/finding_assets.go. Native presentation must localize only this generated sentinel in en/ja and preserve raw DTO/custom asset labels. This prose/presentation correction does not change layout or the frozen browser.


F4b CI repair: the same fixed-data tests must compile on the supported hosted Swift toolchain without increasing compiler budgets or weakening assertions.


F4b expanded reads: verify independent whole-table statistics, both group sorts/pages and expanded8101 pages, deduplicated asset tree/counts/order, every task node view including source/legacy provenance and context-specific detail rejection. Run the same assertions after deliberate durable edits/deletes; mock data is not runtime proof.


F4b independent reference: use separate Python API assertions against the frozen backend in a fresh network-none nonroot container, with3backend starts/persisted auth and no task launches. Compare shared API results and source/binary/fixture hashes; do not call native uncertainty/cache checks browser UI parity.


F4b boundary follow-up: real single-field name/class/severity PATCH, JS→Go whitespace normalization preserving interior FEFF/NFD/CJK, empty-name acceptance and8192UTF8-byte diagnostic field-cap acceptance. Reject empty patch, oversized64KiB body and invalid page locally with zero dispatch. Restore original9101 before the existing compound-edit/triage/deletion stage; no foreign IDs, agents or internet. Individual validation controls are native safeguards, not browser UI parity.


F5 advanced Findings must deliver traffic evidence inspection/mutations/body downloads, lineage, retests/deepen, reports and all export scopes/formats against the frozen browser. F5a begins read-only summary/detail/byte-page contracts without narrowing the final feature; see findings-advanced-design.md. Preserve byte offsets separately from display text, exact ownership/context and unknown custom content.

F5 report UI comparison adds a DEBUG-only `--findings-report-review` mode for the current Markdown checkpoint. It must require a new private diagnostic directory, automatic isolation in the app-owned Linux guest, zero LLM profiles and no other fixture mode. It may seed only the checksum-pinned synthetic Findings fixture, then verify 33 records and the exact selected report through normal authenticated APIs. The DEBUG app must bundle the pinned seed as an app resource; it must not read the checkout at runtime, and release builds must omit the seed. The mode must not accept caller SQL/IDs/paths, launch tasks or agents, or write user data. Paired browser/native UI checks remain separate acceptance evidence.


F5b must provide fixed-route evidence bind/edit/remove/order with captured owner/context/snapshot, optimistic versions, exact payload fields and no automatic retries. A post-commit summary failure remains unconfirmed. State ownership/uncertainty and actual guest/UI gates remain required after the write capability.


F5b state must own summary/detail/byte-page generations and captured writes across selection, stop/resume/reset; retain unknown outcomes until exact-revision acknowledgement, never treat a later read as proof of prior commit. See findings-traffic-state-design.md.


Existing FindingStore edit/delete must satisfy cancellation-checked transport handoff without changing partial-PATCH uncertainty or reset-held gate semantics. See findings-mutation-handoff-design.md.


Task direct writes and shared category/archive/bulk lease acquisition require cancellation/activity/lifetime checks before transport or token grant. Preserve post-send uncertainty and pending-reset gate. See task-mutation-handoff-design.md.


External task workspaces must validate captured context/live/cold leases at actual handoff and distinguish no-send cancellation from unknown writes. Preserve existing layouts and post-send receipts. See task-external-handoff-design.md.

## Investigation harness extension

User-requested goal: integrate Dirsearch, Fscan, Masscan and SoftEther VPN through native task controls while retaining guest-only execution, explicit target/network policy, evidence provenance and English/Japanese UI. Implementation is pending. See [design and acceptance phases](investigation-harness-design.md). This extends rather than replaces browser parity and release requirements.

## Cloud provider extension

Support OpenAI, Anthropic, Gemini and Groq with model discovery, streaming and guest-only local tool calls. Preserve existing custom endpoints and protocol variants. Acceptance requires all four providers to work from the Mac app through the isolated Linux VM. Gemini and Groq have profile presets and fixture coverage. Live API and UI acceptance are pending. See [the four-provider plan](cloud-providers-design.md).


Standalone Traffic must migrate the complete pinned workflow, including full filters/sort/host and flow selections, raw detail/blob original downloads, distinct deletion scopes/compaction/evidence preservation and settings linkage. TR1 finite contracts alone do not accept this screen. See traffic-workflow-design.md; all original goals remain.

Tool-run history must show the same recorded tools as the pinned browser
page, including non-shell tools, missing results and execution errors.
Require exploration ID and keyword filtering, pagination, literal
input/output inspection and unpaginated per-tool counts under the same
filters. Compare equivalent synthetic data through the actual native
and browser screens before acceptance.

LLM call history must match the pinned browser for paginated metadata, model/session/task filters, task counts, and on-demand normalized and raw request/response inspection. The complete workflow includes reading and updating the recording preference and confirmed deletion scoped to the selected task. Compare success, empty, validation, failure, cancellation and keyboard behavior with equivalent synthetic data.

### Asset deletion

Match the pinned browser's single and bulk asset deletion. Use the server's actual deletion count, including zero or a partial count when a selected asset is already absent. Confirmation, refresh and a paired browser and Mac workflow comparison are required for UI acceptance.

### Company scope management

Match company creation, scope addition and replacement, and company deletion with the browser's choice to retain or delete attributed assets. Preserve the server's rule counts, errors, and warnings. Compare the resulting attribution and company list on the same synthetic fixture.

### Local models on Apple Silicon

Select local and cloud models in the existing LLM settings. Discover installed models, format, quantization, and capabilities from runtime APIs. Show the active model, input and output tokens, generation rate, response time, and errors when reported. Distinguish model file size, loaded memory, GPU allocation, model context limit, and actual context allocation.

The bundled API Recon skill must retain the browser deployment's authorized-testing update. It permits validation, request modification and access-control checks on owned or explicitly authorized targets, permits authorized real sessions, and uses mock responses only for enumeration without a real session. Package the reviewed file as a tracked skill override and reject stale guest declarations during app packaging.

### Direct app operation and inbound MCP

NetworkPNTR Mac must support direct native GUI operation and operation by an external AI through an MCP server. Both entry points act on the same authenticated account, dedicated VM, task identities, persisted data and execution state. A task started through MCP is visible and controllable in the app; a task started in the app can be inspected and stopped through an authorized MCP connection.

The initial target is an MCP-capable AI client running on the same Mac, using an app-bundled stdio helper. GitHub manages source and release distribution; execution belongs to the running Mac app and its dedicated Linux VM. Connecting clients receive explicit, revocable capabilities and permitted target scope. The existing owned/authorized-target API Recon policy applies equally to GUI and MCP requests.

Required workflows include discovering agents, creating and starting tasks, reading progress and results/findings, and stopping tasks. Long-running operations return a task identifier. Retries must not duplicate task creation or execution. Document GUI/API/MCP coverage for each exposed capability and retain the fixed browser comparison for existing workflows. Tool schema, authentication loss, malformed input, cancellation, app/VM lifecycle, restart persistence and two-way state updates are acceptance gates. This requirement is planned; inbound MCP is not yet implemented.

Inbound MCP must also provide an external-AI orchestration mode. The calling AI performs reasoning and selects explicit operations while ARTEX supplies scoped services and isolated execution. This mode must work with no ARTEX LLM profile, cloud API key or local inference runtime configured. It must not invoke ARTEX inference implicitly or fall back to a configured provider. Existing ARTEX-agent delegation remains an explicit execution mode that uses its selected cloud/local model. Expose the mode and inference ownership clearly, and distinguish the caller's AI usage from ARTEX's inference usage.

API Recon must preserve the reviewed browser consent policy: obtain specific operation/impact permission for destructive or business-affecting tests; obtain content/purpose/storage or recipient permission before recording secret or personal values, including automatic tool output; propose effective stub/mock substitutions and obtain permission before replacement, including session impact and restoration; obtain permission for target-domain expansion with reasons and added targets, and verify the current browser/account session before each operation. Updating the skill does not authorize a particular test.

User revision2026-11-18: normal native startup must require no app account, ID or password. Use per-boot app-owned local-session authorization while preserving JWT/vsock isolation, existing data and explicit MCP grants. The previous setup/login/logout UI requirement now applies only to explicit DEBUG baseline comparison. See local-session-design.md.

Asset deletion confirmation must refer to the results displayed when it was opened. If a later list request or catalog change invalidates those results, the user can review the selection and confirm again. This also applies to keyboard deletion.

The native Logs screen reads only the authenticated backend log APIs. Match the frozen browser's severity/text filters, visible counters, newest-follow behavior, pause, clear-display and older-history pagination. Keep logs in memory for the current screen and treat all fields as plain text. No task starts, writes to the log store, external transfers or host log reads are required. Implement bounded nonoverlapping recent reads first. Keep SSE reconnect behavior and interactive comparison as explicit acceptance gates.
