import Foundation
import XCTest
@testable import NetworkPNTRCore

final class TaskLLMControlWorkspaceTests: XCTestCase {
    private func profile(_ id: Int, name: String, model: String) -> [String: Any] {
        [
            "id": String(id),
            "name": name,
            "format": "openai",
            "model": model,
            "is_default": false,
            "rate_per_second": 0,
            "rate_per_minute": 0,
            "api_key": "unreturned-secret",
            "api_key_hint": "sk-…"
        ]
    }

    private func updateReply(
        profileIDs: [Int],
        activeProfileID: Any,
        reopened: Int = 0,
        switchEvent: Any = NSNull()
    ) -> [String: Any] {
        [
            "id": "7",
            "llm_profile_ids": profileIDs,
            "active_llm_profile_id": activeProfileID,
            "llm_failover_state": "ready",
            "reopened_intents": reopened,
            "switch_event": switchEvent
        ]
    }

    @MainActor func testLoadsMaskedProfileCatalogOnlyForCurrentOwner() async throws {
        let api = ChatTestTransport()
        try api.enqueue(["profiles": [profile(5, name: "Primary", model: "model-a")]])
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try routes.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let workspace = TaskLLMControlWorkspace(
            profileService: LLMService(client: api),
            chainService: TaskLLMService(client: api),
            routes: routes
        )

        await workspace.loadProfiles(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)
        await workspace.loadProfiles(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)

        XCTAssertEqual(api.calls.map(\.path), ["/api/llm/profiles"])
        XCTAssertEqual(workspace.profiles.map(\.id), ["5"])
        XCTAssertEqual(workspace.profiles.first?.apiKeyHint, "sk-…")
        XCTAssertFalse(workspace.isLoadingProfiles)
        XCTAssertTrue(workspace.profilesLoaded)
        XCTAssertNil(workspace.profileLoadFailure)
    }

    @MainActor func testStaleTaskSessionAndRuntimeNeverLoadOrMutate() async throws {
        let api = ChatTestTransport()
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let oldOwner = try routes.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let newOwner = try routes.open(taskID: "8", sessionGeneration: session, runtimeGeneration: runtime)
        let workspace = TaskLLMControlWorkspace(
            profileService: LLMService(client: api),
            chainService: TaskLLMService(client: api),
            routes: routes
        )

        await workspace.loadProfiles(owner: oldOwner, sessionGeneration: session, runtimeGeneration: runtime)
        workspace.beginEditing(profileIDs: [5], legacyProfileID: nil, activeProfileID: 5, failoverState: "ready")
        let saved = await workspace.save(owner: oldOwner, sessionGeneration: session, runtimeGeneration: runtime)

        XCTAssertFalse(saved)
        XCTAssertTrue(api.calls.isEmpty)
        XCTAssertTrue(routes.owns(newOwner, sessionGeneration: session, runtimeGeneration: runtime))
    }

    @MainActor func testDraftUsesLegacyProfileAndSupportsOrderedUniqueEdits() throws {
        let api = ChatTestTransport()
        let routes = TaskDetailRouteState()
        let workspace = TaskLLMControlWorkspace(
            profileService: LLMService(client: api),
            chainService: TaskLLMService(client: api),
            routes: routes
        )

        workspace.beginEditing(profileIDs: [], legacyProfileID: 5, activeProfileID: nil, failoverState: "chain_exhausted")
        XCTAssertEqual(workspace.draft.profileIDs, [5])
        XCTAssertEqual(workspace.draft.activeProfileID, 5)
        XCTAssertTrue(workspace.isChainExhausted)

        XCTAssertTrue(workspace.addProfile(3))
        XCTAssertFalse(workspace.addProfile(3))
        XCTAssertEqual(workspace.draft.profileIDs, [5, 3])
        XCTAssertTrue(workspace.moveProfile(3, offset: -1))
        XCTAssertEqual(workspace.draft.profileIDs, [3, 5])
        XCTAssertTrue(workspace.selectActiveProfile(5))
        XCTAssertTrue(workspace.removeProfile(5))
        XCTAssertEqual(workspace.draft.profileIDs, [3])
        XCTAssertEqual(workspace.draft.activeProfileID, 3)
        XCTAssertFalse(workspace.removeProfile(5))
        XCTAssertTrue(workspace.draft.isValid)
    }

    @MainActor func testSaveUsesOwnerSpecificChainAndRetainsReceiptFeedback() async throws {
        let api = ChatTestTransport()
        try api.enqueue(updateReply(profileIDs: [5, 3], activeProfileID: 3, reopened: 2,
                                    switchEvent: ["seq": 12, "summary": "Switched to backup profile"]))
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try routes.open(taskID: "0007", sessionGeneration: session, runtimeGeneration: runtime)
        let workspace = TaskLLMControlWorkspace(
            profileService: LLMService(client: api),
            chainService: TaskLLMService(client: api),
            routes: routes
        )
        workspace.beginEditing(profileIDs: [5], legacyProfileID: nil, activeProfileID: 5, failoverState: "ready")
        XCTAssertTrue(workspace.addProfile(3))
        XCTAssertTrue(workspace.selectActiveProfile(3))

        let saved = await workspace.save(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)

        XCTAssertTrue(saved)
        XCTAssertEqual(api.calls.map(\.path), ["/api/tasks/7/llm"])
        XCTAssertEqual(api.calls[0].method, "PUT")
        let body = try XCTUnwrap(api.calls[0].body)
        let request = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(request["llm_profile_ids"] as? [Int], [5, 3])
        XCTAssertEqual(request["active_llm_profile_id"] as? Int, 3)
        XCTAssertEqual(workspace.savedResult?.reopenedIntents, 2)
        XCTAssertEqual(workspace.savedResult?.switchEvent?.summary, "Switched to backup profile")
        XCTAssertNil(workspace.saveFailure)
        XCTAssertFalse(workspace.isSaving)
    }

    @MainActor func testFailedSaveIsReportedWithoutAutomaticReplay() async throws {
        let api = ChatTestTransport()
        try api.enqueue(["error": "do-not-retain-this-body"], status: 503)
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try routes.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let workspace = TaskLLMControlWorkspace(
            profileService: LLMService(client: api),
            chainService: TaskLLMService(client: api),
            routes: routes
        )
        workspace.beginEditing(profileIDs: [5], legacyProfileID: nil, activeProfileID: 5, failoverState: "ready")

        let saved = await workspace.save(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)

        XCTAssertFalse(saved)
        XCTAssertEqual(api.calls.count, 1)
        XCTAssertEqual(workspace.draft.profileIDs, [5])
        XCTAssertNotNil(workspace.saveFailure)
        XCTAssertFalse(workspace.saveFailure?.text(language: .english).contains("do-not-retain-this-body") ?? true)
        XCTAssertFalse(workspace.isSaving)
    }
}
