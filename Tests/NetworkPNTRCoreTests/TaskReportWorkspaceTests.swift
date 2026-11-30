import Foundation
import XCTest
@testable import NetworkPNTRCore

final class TaskReportWorkspaceTests: XCTestCase {
    @MainActor func testLoadsReportOnlyWhenReportTabOwnsCurrentRoute() async throws {
        let api = ChatTestTransport()
        api.replies.append(.init(status: 200, body: Data("# Report\n\nLiteral 中文 한국어".utf8)))
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try routes.open(taskID: "0007", sessionGeneration: session, runtimeGeneration: runtime)
        let workspace = TaskReportWorkspace(service: TaskReportService(client: api), routes: routes)

        await workspace.load(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertTrue(api.calls.isEmpty)
        XCTAssertNil(workspace.report)
        XCTAssertFalse(workspace.hasLoaded)

        XCTAssertTrue(routes.select(.report, owner: owner))
        await workspace.load(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertEqual(workspace.report, "# Report\n\nLiteral 中文 한국어")
        XCTAssertTrue(workspace.hasLoaded)
        XCTAssertFalse(workspace.isLoading)
        XCTAssertFalse(workspace.hasFailed)
        XCTAssertEqual(api.calls.map(\.path), ["/api/report?task=7"])
    }

    @MainActor func testFailureUsesARecoverableStateAndExplicitRetry() async throws {
        let api = ChatTestTransport()
        api.replies.append(.init(status: 503, body: Data("private upstream response".utf8)))
        api.replies.append(.init(status: 200, body: Data("# Recovered".utf8)))
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try routes.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertTrue(routes.select(.report, owner: owner))
        let workspace = TaskReportWorkspace(service: TaskReportService(client: api), routes: routes)

        await workspace.load(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertTrue(workspace.hasLoaded)
        XCTAssertTrue(workspace.hasFailed)
        XCTAssertNil(workspace.report)
        XCTAssertFalse(workspace.isLoading)

        XCTAssertTrue(routes.retryRead(owner: owner))
        await workspace.load(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertFalse(workspace.hasFailed)
        XCTAssertTrue(workspace.hasLoaded)
        XCTAssertEqual(workspace.report, "# Recovered")
        XCTAssertEqual(api.calls.count, 2)
    }

    @MainActor func testEmptySuccessfulResponseIsLoadedEmptyState() async throws {
        let api = ChatTestTransport()
        api.replies.append(.init(status: 200, body: Data()))
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try routes.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertTrue(routes.select(.report, owner: owner))
        let workspace = TaskReportWorkspace(service: TaskReportService(client: api), routes: routes)

        await workspace.load(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)

        XCTAssertTrue(workspace.hasLoaded)
        XCTAssertEqual(workspace.report, "")
        XCTAssertFalse(workspace.hasFailed)
        XCTAssertFalse(workspace.isLoading)
    }

    @MainActor func testRouteChangeRejectsAnInFlightReportResult() async throws {
        let api = ChatTestTransport()
        let (started, signal) = AsyncStream<Void>.makeStream()
        var release: CheckedContinuation<BackendHTTPResponse, Never>?
        api.handler = { _ in
            await withCheckedContinuation { continuation in
                release = continuation
                signal.yield(())
            }
        }
        let routes = TaskDetailRouteState()
        let session = UUID(), runtime = UUID()
        let owner = try routes.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
        XCTAssertTrue(routes.select(.report, owner: owner))
        let workspace = TaskReportWorkspace(service: TaskReportService(client: api), routes: routes)
        let pending = Task { @MainActor in
            await workspace.load(owner: owner, sessionGeneration: session, runtimeGeneration: runtime)
        }
        var iterator = started.makeAsyncIterator()
        _ = await iterator.next()

        XCTAssertTrue(routes.select(.overview, owner: owner))
        try XCTUnwrap(release).resume(returning: .init(status: 200, body: Data("stale".utf8)))
        await pending.value

        XCTAssertNil(workspace.report)
        XCTAssertFalse(workspace.hasLoaded)
        XCTAssertFalse(workspace.hasFailed)
        XCTAssertFalse(workspace.isLoading)
        signal.finish()
    }
}
