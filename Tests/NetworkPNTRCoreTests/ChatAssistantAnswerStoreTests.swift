import Foundation
import XCTest
@testable import NetworkPNTRCore

final class ChatAssistantAnswerStoreTests: XCTestCase {
    private func event(
        _ seq: Int64 = 1,
        _ summary: String = "Short answer…",
        detail: String? = nil,
        kind: String = "result"
    ) throws -> ChatActivity {
        var value: [String: Any] = ["seq": seq, "worker": "mainagent", "ts": "fixture",
                                    "kind": kind, "summary": summary]
        value["detail"] = detail
        return try BackendJSONCoding.decode(
            ChatActivity.self,
            from: JSONSerialization.data(withJSONObject: value)
        )
    }

    @MainActor private func waitFor(_ condition: () -> Bool) async {
        for _ in 0..<3_000 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for the answer detail request")
    }

    @MainActor func testInlineAnswerIsImmediatelyVisibleWithoutRequest() async throws {
        let full = "# Complete answer\n\nA **formatted** result."
        let model = ChatAssistantAnswerStore(summary: "Short…", detail: full)
        var calls = 0

        await model.load(conversationID: 7, activity: try event(detail: full)) { _, _ in
            calls += 1
            return "unexpected"
        }

        XCTAssertEqual(model.answer, full)
        XCTAssertEqual(calls, 0)
        XCTAssertFalse(model.isLoading)
    }

    @MainActor func testMountedAnswerLoadsFullContentAndRetainsSummaryWhileLoading() async throws {
        let summary = "A short preview"
        let full = "# Full answer\n\n| Check | Result |\n| --- | --- |\n| Headers | **safe** |"
        let item = try event(12, summary)
        let model = ChatAssistantAnswerStore(summary: summary)
        var request: (Int64, Int64)?
        var reply: CheckedContinuation<String, Error>?

        let pending = Task { await model.load(conversationID: 7, activity: item) { owner, seq in
            request = (owner, seq)
            return try await withCheckedThrowingContinuation { reply = $0 }
        } }

        await waitFor { reply != nil }
        XCTAssertEqual(model.answer, summary)
        XCTAssertTrue(model.isLoading)
        XCTAssertEqual(request?.0, 7)
        XCTAssertEqual(request?.1, 12)
        reply?.resume(returning: full)
        await pending.value

        XCTAssertEqual(model.answer, full)
        XCTAssertFalse(model.isLoading)
    }

    @MainActor func testDetailFailureOrEmptyBodyFallsBackToSummaryOnlyOnce() async throws {
        let item = try event()
        let model = ChatAssistantAnswerStore(summary: item.summary)
        var calls = 0

        await model.load(conversationID: 7, activity: item) { _, _ in
            calls += 1
            throw NSError(domain: "/private/fixture/secret", code: 1)
        }
        await model.load(conversationID: 7, activity: item) { _, _ in
            calls += 1
            return "unexpected retry"
        }

        XCTAssertEqual(model.answer, item.summary)
        XCTAssertEqual(calls, 1)
        XCTAssertFalse(model.isLoading)

        let emptyModel = ChatAssistantAnswerStore(summary: item.summary)
        await emptyModel.load(conversationID: 8, activity: item) { _, _ in "" }
        XCTAssertEqual(emptyModel.answer, item.summary)
    }

    @MainActor func testOldConversationReplyCannotReplaceCurrentAnswer() async throws {
        let model = ChatAssistantAnswerStore(summary: "old")
        let oldEvent = try event(1, "old")
        let newEvent = try event(1, "new")
        var oldReply: CheckedContinuation<String, Error>?
        var newReply: CheckedContinuation<String, Error>?

        let old = Task {
            await model.load(conversationID: 7, activity: oldEvent) { _, _ in
                try await withCheckedThrowingContinuation { oldReply = $0 }
            }
        }
        await waitFor { oldReply != nil }

        let new = Task {
            await model.load(conversationID: 8, activity: newEvent) { _, _ in
                try await withCheckedThrowingContinuation { newReply = $0 }
            }
        }
        await waitFor { newReply != nil }

        oldReply?.resume(returning: "obsolete full answer")
        await old.value
        XCTAssertEqual(model.answer, "new")
        newReply?.resume(returning: "current full answer")
        await new.value
        XCTAssertEqual(model.answer, "current full answer")
        XCTAssertFalse(model.isLoading)
    }

    @MainActor func testStopAndInvalidEventsIgnoreLateDetail() async throws {
        let model = ChatAssistantAnswerStore(summary: "preview")
        let answerEvent = try event()
        var reply: CheckedContinuation<String, Error>?
        let pending = Task {
            await model.load(conversationID: 7, activity: answerEvent) { _, _ in
                try await withCheckedThrowingContinuation { reply = $0 }
            }
        }
        await waitFor { reply != nil }
        model.stop()
        reply?.resume(returning: "late")
        await pending.value
        XCTAssertEqual(model.answer, answerEvent.summary)
        XCTAssertFalse(model.isLoading)

        var calls = 0
        for (owner, item) in [(Int64(0), try event()), (7, try event(0)),
                              (7, try event(kind: "thinking")), (7, try event(kind: "tool_result"))] {
            await model.load(conversationID: owner, activity: item) { _, _ in
                calls += 1
                return "unexpected"
            }
        }
        XCTAssertEqual(calls, 0)
    }

    func testAnswerKeyDistinguishesConversationAndExactSourceBytes() throws {
        let nfc = try event(1, "\u{E9}")
        let nfd = try event(1, "e\u{301}")
        let key = ChatAssistantAnswerKey(conversationID: 7, activity: nfc)

        XCTAssertNotEqual(key, ChatAssistantAnswerKey(conversationID: 8, activity: nfc))
        XCTAssertNotEqual(key, ChatAssistantAnswerKey(conversationID: 7, activity: try event(2, nfc.summary)))
        XCTAssertNotEqual(key, ChatAssistantAnswerKey(conversationID: 7, activity: nfd))
        XCTAssertNotEqual(key, ChatAssistantAnswerKey(conversationID: 7, activity: try event(1, nfc.summary, detail: "inline")))
    }
}
