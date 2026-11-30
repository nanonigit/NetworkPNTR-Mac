import XCTest
@testable import NetworkPNTRCore

final class TaskDetailRouteStateTests: XCTestCase {
    @MainActor func testPinnedTabOrderAndCanonicalTaskOwner() throws {
        XCTAssertEqual(TaskDetailTab.allCases.map(\.rawValue), [
            "sessions", "overview", "graph", "broadcast", "findings",
            "retests", "assets", "coverage", "intercept", "report"
        ])

        let state = TaskDetailRouteState()
        let owner = try state.open(taskID: "0007", sessionGeneration: UUID(), runtimeGeneration: UUID())
        XCTAssertEqual(owner.taskID, "7")
        XCTAssertEqual(state.owner, owner)
        XCTAssertEqual(state.selectedTab, .sessions)
        XCTAssertNotNil(state.captureRead(for: owner))
    }

    @MainActor func testTabChangeInvalidatesPriorReadTicketWithoutChangingRouteOwner() throws {
        let state = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try state.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let sessionsRead = try XCTUnwrap(state.captureRead(for: owner))

        XCTAssertTrue(state.select(.findings, owner: owner))
        XCTAssertEqual(state.owner, owner)
        XCTAssertEqual(state.selectedTab, .findings)
        XCTAssertFalse(state.accepts(sessionsRead, sessionGeneration: session, runtimeGeneration: runtime))

        let findingsRead = try XCTUnwrap(state.captureRead(for: owner))
        XCTAssertTrue(state.accepts(findingsRead, sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertTrue(state.select(.findings, owner: owner))
        XCTAssertTrue(state.accepts(findingsRead, sessionGeneration: session, runtimeGeneration: runtime))
    }

    @MainActor func testStaleOwnerCannotChangeTabOrCloseCurrentRoute() throws {
        let state = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let oldOwner = try state.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let currentOwner = try state.open(taskID: "8", sessionGeneration: session, runtimeGeneration: runtime)

        XCTAssertFalse(state.select(.report, owner: oldOwner))
        XCTAssertFalse(state.close(owner: oldOwner))
        XCTAssertEqual(state.owner, currentOwner)
        XCTAssertEqual(state.selectedTab, .sessions)
    }

    @MainActor func testOwnerCheckBindsMutationsToCurrentSessionAndRuntime() throws {
        let state = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try state.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)

        XCTAssertTrue(state.owns(owner, sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertFalse(state.owns(owner, sessionGeneration: UUID(), runtimeGeneration: runtime))
        XCTAssertFalse(state.owns(owner, sessionGeneration: session, runtimeGeneration: UUID()))

        let next = try state.open(taskID: "8", sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertFalse(state.owns(owner, sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertTrue(state.owns(next, sessionGeneration: session, runtimeGeneration: runtime))
    }

    @MainActor func testSessionOrRuntimeReplacementInvalidatesRouteAndCapturedRead() throws {
        let state = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try state.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let read = try XCTUnwrap(state.captureRead(for: owner))

        XCTAssertFalse(state.accepts(read, sessionGeneration: UUID(), runtimeGeneration: runtime))
        XCTAssertFalse(state.accepts(read, sessionGeneration: session, runtimeGeneration: UUID()))
        XCTAssertTrue(state.reconcileLifecycle(sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertFalse(state.reconcileLifecycle(sessionGeneration: UUID(), runtimeGeneration: runtime))
        XCTAssertFalse(state.accepts(read, sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertNil(state.owner)

        let replacement = try state.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let replacementRead = try XCTUnwrap(state.captureRead(for: replacement))
        XCTAssertFalse(state.reconcileLifecycle(sessionGeneration: session, runtimeGeneration: UUID()))
        XCTAssertFalse(state.accepts(replacementRead, sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertNil(state.owner)
    }

    @MainActor func testCloseAndExplicitCancellationInvalidateReads() throws {
        let state = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try state.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let first = try XCTUnwrap(state.captureRead(for: owner))

        XCTAssertTrue(state.cancelRead(owner: owner))
        XCTAssertFalse(state.accepts(first, sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertNil(state.captureRead(for: owner))
        XCTAssertTrue(state.retryRead(owner: owner))
        let retried = try XCTUnwrap(state.captureRead(for: owner))
        XCTAssertNotEqual(retried.generation, first.generation)
        XCTAssertTrue(state.accepts(retried, sessionGeneration: session, runtimeGeneration: runtime))
        XCTAssertTrue(state.close(owner: owner))
        XCTAssertNil(state.owner)
        XCTAssertNil(state.captureRead(for: owner))
    }

    @MainActor func testInvalidTaskIDLeavesExistingRouteUntouched() throws {
        let state = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try state.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        let read = try XCTUnwrap(state.captureRead(for: owner))

        for invalidID in ["", "0", "-1", "7/8", "7?x=1", "9223372036854775808"] {
            XCTAssertThrowsError(try state.open(taskID: invalidID, sessionGeneration: session, runtimeGeneration: runtime))
            XCTAssertEqual(state.owner, owner)
            XCTAssertTrue(state.accepts(read, sessionGeneration: session, runtimeGeneration: runtime))
        }
    }
}
