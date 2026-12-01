import AppKit
import NetworkPNTRCore
import SwiftUI
import XCTest
@testable import NetworkPNTRMac

@MainActor private final class TaskFindingsTabFixture: BackendJSONTransport {
    private(set) var paths: [String] = []
    private(set) var unexpectedRequests: [String] = []

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        paths.append(path)
        guard method == "GET", body == nil, bearer == nil, path == "/api/exploration/findings?task=7" else {
            unexpectedRequests.append(path)
            return .init(status: 400, body: Data())
        }
        return .init(status: 200, body: Data("""
        [{"id":"1","task_id":"7","name":"Fixture finding","vulnclass":"Configuration",
          "severity":"low","status":"pending","summary":"Synthetic evidence",
          "evidence":"Saved fixture text","ts":"2026-12-01T00:00:00Z"}]
        """.utf8))
    }
}

final class TaskFindingsTabTests: XCTestCase {
    func testDiscoverySortUsesAbsoluteTimeAndNumericTieBreak() throws {
        let timestamps = [
            ("9", "2026-11-30T23:00:00Z"),
            ("10", "2026-12-01T06:00:00+07:00"),
            ("2", "2026-11-30T23:00:00.500Z"),
            ("3", "invalid")
        ]
        let rows = try timestamps.map { id, ts in
            try BackendJSONCoding.decode(FindingRecord.self, from: Data("""
            {"id":"\(id)","vulnclass":"","severity":"low","status":"pending","summary":"","evidence":"","ts":"\(ts)"}
            """.utf8))
        }
        XCTAssertEqual(TaskFindingOrder.sorted(rows, ascending: false).map(\.id), ["2", "10", "9", "3"])
        XCTAssertEqual(TaskFindingOrder.sorted(rows, ascending: true).map(\.id), ["10", "9", "2", "3"])
    }

    @MainActor func testMountedTabReadsOnlyItsTaskAndStopsOnRouteChange() async throws {
        let fixture = TaskFindingsTabFixture()
        let routes = TaskDetailRouteState()
        let owner = try routes.open(taskID: "7", sessionGeneration: UUID(), runtimeGeneration: UUID())
        XCTAssertTrue(routes.select(.findings, owner: owner))
        let view = TaskFindingsTab(service: FindingService(client: fixture), owner: owner, routes: routes)
            .environment(\.locale, AppLanguage.japanese.locale)
            .environment(\.scenePhase, .active)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 560),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.close() }
        for _ in 0..<300 where fixture.paths.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(fixture.paths, ["/api/exploration/findings?task=7"])
        XCTAssertTrue(routes.select(.overview, owner: owner))
        try await Task.sleep(for: .milliseconds(3200))
        XCTAssertEqual(fixture.paths, ["/api/exploration/findings?task=7"])
        XCTAssertTrue(fixture.unexpectedRequests.isEmpty)
    }
}
