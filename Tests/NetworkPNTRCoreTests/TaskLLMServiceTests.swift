import Foundation
import XCTest
@testable import NetworkPNTRCore

final class TaskLLMServiceTests: XCTestCase {
    private func reply(
        id: String = "7",
        profileIDs: [Int] = [5, 3],
        activeProfileID: Any = 5,
        failoverState: String = "ready",
        switchEvent: Any = ["seq": 12, "summary": "Switched to backup profile"],
        reopenedIntents: Int = 2
    ) -> [String: Any] {
        [
            "id": id,
            "llm_profile_ids": profileIDs,
            "active_llm_profile_id": activeProfileID,
            "llm_failover_state": failoverState,
            "reopened_intents": reopenedIntents,
            "switch_event": switchEvent
        ]
    }

    private func body(_ data: Data?) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(data)) as? [String: Any])
    }

    @MainActor func testUpdateCanonicalizesOwnerAndEncodesOnlyOrderedChainAndExplicitNull() async throws {
        let api = ChatTestTransport()
        try api.enqueue(reply())

        let result = try await TaskLLMService(client: api).update(
            taskID: "0007", profileIDs: [5, 3], activeProfileID: nil
        )

        XCTAssertEqual(api.calls.count, 1)
        XCTAssertEqual(api.calls[0].method, "PUT")
        XCTAssertEqual(api.calls[0].path, "/api/tasks/7/llm")
        let request = try body(api.calls[0].body)
        XCTAssertEqual(Set(request.keys), Set(["llm_profile_ids", "active_llm_profile_id"]))
        XCTAssertEqual(request["llm_profile_ids"] as? [Int], [5, 3])
        XCTAssertTrue(request["active_llm_profile_id"] is NSNull)
        XCTAssertEqual(result.taskID, "7")
        XCTAssertEqual(result.profileIDs, [5, 3])
        XCTAssertEqual(result.activeProfileID, 5)
        XCTAssertEqual(result.failoverState, "ready")
        XCTAssertEqual(result.reopenedIntents, 2)
        XCTAssertEqual(result.switchEvent, TaskLLMProfileSwitchEvent(sequence: 12, summary: "Switched to backup profile"))
    }

    @MainActor func testExplicitActiveProfileMustBeEchoedAndEmptyChainUsesFallback() async throws {
        let api = ChatTestTransport()
        try api.enqueue(reply(activeProfileID: 3, switchEvent: NSNull(), reopenedIntents: 0))
        let selected = try await TaskLLMService(client: api).update(
            taskID: "7", profileIDs: [5, 3], activeProfileID: 3
        )
        XCTAssertEqual(selected.activeProfileID, 3)
        XCTAssertNil(selected.switchEvent)

        try api.enqueue(reply(profileIDs: [], activeProfileID: NSNull(), switchEvent: NSNull(), reopenedIntents: 0))
        let fallback = try await TaskLLMService(client: api).update(
            taskID: "7", profileIDs: [], activeProfileID: nil
        )
        XCTAssertTrue(fallback.profileIDs.isEmpty)
        XCTAssertNil(fallback.activeProfileID)
        XCTAssertEqual(api.calls.count, 2)
    }

    @MainActor func testInvalidTaskIDsAndProfileChainsNeverDispatch() async throws {
        let api = ChatTestTransport()
        let service = TaskLLMService(client: api)

        for id in ["", "0", "-1", "7/8", "7?x=1", "9223372036854775808"] {
            do {
                _ = try await service.update(taskID: id, profileIDs: [5], activeProfileID: 5)
                XCTFail("Invalid task ID was accepted")
            } catch { XCTAssertTrue(error is TaskInputError) }
        }
        let invalidChains: [([Int64], Int64?)] = [([5, 5], nil), ([0], nil), ([-1], nil), ([5, 3], 8)]
        for (ids, active) in invalidChains {
            do {
                _ = try await service.update(taskID: "7", profileIDs: ids, activeProfileID: active)
                XCTFail("Invalid profile chain was accepted")
            } catch { XCTAssertTrue(error is TaskLLMChainInputError) }
        }
        XCTAssertTrue(api.calls.isEmpty)
    }

    @MainActor func testMismatchedOwnerChainActiveAndMalformedMetadataAreRejected() async throws {
        let api = ChatTestTransport()
        let service = TaskLLMService(client: api)
        let invalidReplies: [[String: Any]] = [
            reply(id: "8"),
            reply(id: "07"),
            reply(profileIDs: [3, 5]),
            reply(activeProfileID: 3),
            reply(failoverState: ""),
            reply(reopenedIntents: -1),
            reply(switchEvent: ["seq": 0, "summary": "invalid"]),
            reply(switchEvent: ["seq": 12, "summary": String(repeating: "x", count: 16_385)])
        ]
        var missingActiveProfile = reply()
        missingActiveProfile.removeValue(forKey: "active_llm_profile_id")
        var invalidRepliesWithMissingField = invalidReplies
        invalidRepliesWithMissingField.append(missingActiveProfile)

        for invalid in invalidRepliesWithMissingField {
            try api.enqueue(invalid)
            do {
                _ = try await service.update(taskID: "7", profileIDs: [5, 3], activeProfileID: nil)
                XCTFail("Malformed or mismatched task LLM reply was accepted")
            } catch { XCTAssertTrue(error is BackendAPIError) }
        }
        XCTAssertEqual(api.calls.count, invalidRepliesWithMissingField.count)
    }

    @MainActor func testHTTPAndTransportFailuresAreNotRetried() async throws {
        let api = ChatTestTransport()
        let service = TaskLLMService(client: api)
        try api.enqueue(["error": "private-secret"], status: 503)
        do {
            _ = try await service.update(taskID: "7", profileIDs: [5], activeProfileID: 5)
            XCTFail("HTTP failure was accepted")
        } catch {
            XCTAssertTrue(error is BackendAPIError)
            XCTAssertFalse(error.localizedDescription.contains("private-secret"))
        }
        api.handler = { _ in throw URLError(.timedOut) }
        do {
            _ = try await service.update(taskID: "7", profileIDs: [5], activeProfileID: 5)
            XCTFail("Transport failure was accepted")
        } catch is URLError {}
        XCTAssertEqual(api.calls.count, 2)
    }

    @MainActor func testWrongSuccessStatusAndOversizedReplyAreRejectedOnce() async throws {
        let api = ChatTestTransport()
        let service = TaskLLMService(client: api)
        try api.enqueue(reply(), status: 201)
        do {
            _ = try await service.update(taskID: "7", profileIDs: [5, 3], activeProfileID: nil)
            XCTFail("Unexpected success status was accepted")
        } catch { XCTAssertTrue(error is BackendAPIError) }

        api.replies.append(.init(status: 200, body: Data(repeating: 32, count: 4 * 1024 * 1024 + 1)))
        do {
            _ = try await service.update(taskID: "7", profileIDs: [5, 3], activeProfileID: nil)
            XCTFail("Oversized response was accepted")
        } catch { XCTAssertTrue(error is BackendAPIError) }
        XCTAssertEqual(api.calls.count, 2)
    }

    @MainActor func testOversizedRequestIsRejectedBeforeDispatch() async throws {
        let api = ChatTestTransport()
        let service = TaskLLMService(client: api)
        let profileIDs = (1...700_000).map(Int64.init)
        do {
            _ = try await service.update(taskID: "7", profileIDs: profileIDs, activeProfileID: nil)
            XCTFail("Oversized request was dispatched")
        } catch { XCTAssertTrue(error is BackendAPIError) }
        XCTAssertTrue(api.calls.isEmpty)
    }

    @MainActor func testCancellationBeforeDispatchAndAfterResponseNeverReplayMutation() async throws {
        let before = ChatTestTransport()
        let beforeService = TaskLLMService(client: before)
        let cancelled = Task { @MainActor in
            try await beforeService.update(taskID: "7", profileIDs: [5], activeProfileID: 5)
        }
        cancelled.cancel()
        do { _ = try await cancelled.value; XCTFail("Cancelled mutation succeeded") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertTrue(before.calls.isEmpty)

        let after = ChatTestTransport()
        let (started, signal) = AsyncStream<Void>.makeStream()
        var release: CheckedContinuation<BackendHTTPResponse, Never>?
        after.handler = { _ in
            await withCheckedContinuation { continuation in
                release = continuation
                signal.yield(())
            }
        }
        let service = TaskLLMService(client: after)
        let pending = Task { @MainActor in
            try await service.update(taskID: "7", profileIDs: [5], activeProfileID: 5)
        }
        var iterator = started.makeAsyncIterator()
        _ = await iterator.next()
        pending.cancel()
        try XCTUnwrap(release).resume(returning: ChatTestTransport.response(reply()))
        do { _ = try await pending.value; XCTFail("Cancelled response was accepted") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(after.calls.count, 1)
        signal.finish()
    }
}
