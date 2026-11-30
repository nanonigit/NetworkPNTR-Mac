import AppKit
import NetworkPNTRCore
import SwiftUI
import XCTest
@testable import NetworkPNTRMac

@MainActor private final class TaskAssetTabFixture: BackendJSONTransport {
    private(set) var assetPaths: [String] = []
    private(set) var unexpectedAssetRequests: [String] = []
    private(set) var firstPageWasCancelled: Bool?
    private var pendingFirstPage: CheckedContinuation<BackendHTTPResponse, Never>?

    var firstPageIsPending: Bool { pendingFirstPage != nil }

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        guard path.hasPrefix("/api/assets") else {
            return .init(status: 503, body: Data())
        }
        assetPaths.append(path)
        guard method == "GET", body == nil, bearer == nil else {
            unexpectedAssetRequests.append(path)
            return .init(status: 405, body: Data())
        }
        switch path {
        case "/api/assets?task_id=7&type=root_domain&limit=50&offset=0":
            let response = await withCheckedContinuation { pendingFirstPage = $0 }
            firstPageWasCancelled = Task.isCancelled
            return response
        case "/api/assets?task_id=8&type=root_domain&limit=50&offset=0":
            return Self.page(taskID: 8, domain: "second-task.example.test")
        case "/api/assets/counts?task_id=7", "/api/assets/counts?task_id=8":
            return .init(status: 200, body: Data(#"{"root_domain":1}"#.utf8))
        default:
            unexpectedAssetRequests.append(path)
            return .init(status: 404, body: Data())
        }
    }

    func finishFirstPage() {
        let pending = pendingFirstPage
        pendingFirstPage = nil
        pending?.resume(returning: Self.page(taskID: 7, domain: "previous-task.example.test"))
    }

    private static func page(taskID: Int, domain: String) -> BackendHTTPResponse {
        let body = """
        {"count":1,"total":1,"assets":[{
          "id":\(taskID),"type":"root_domain","domain":"\(domain)","task_ids":[\(taskID)],
          "last_seen":"2026-11-30T00:00:00Z","task_source":"manual","task_source_summary":"Synthetic fixture"
        }]}
        """
        return .init(status: 200, body: Data(body.utf8))
    }
}

@MainActor private final class TaskAssetPaginationFixture: BackendJSONTransport {
    private(set) var offsets: [Int] = []
    private(set) var countRequests = 0
    private(set) var invalidRequests: [String] = []

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        if method == "GET", body == nil, bearer == nil, path == "/api/assets/counts?task_id=8" {
            countRequests += 1
            return .init(status: 200, body: Data(#"{"root_domain":51}"#.utf8))
        }
        let prefix = "/api/assets?task_id=8&type=root_domain&limit=50&offset="
        guard method == "GET", body == nil, bearer == nil, path.hasPrefix(prefix),
              let offset = Int(path.dropFirst(prefix.count)), offset == 0 || offset == 50 else {
            invalidRequests.append(path)
            return .init(status: 404, body: Data())
        }
        offsets.append(offset)
        let identifiers = offset == 0 ? Array((2...51).reversed()) : [1]
        let rows: [[String: Any]] = identifiers.map { id in
            ["id": id, "type": "root_domain", "domain": "page-\(id).example.test",
             "last_seen": "2026-11-30T00:00:00Z", "task_ids": [8]]
        }
        let data = try JSONSerialization.data(withJSONObject: ["assets": rows, "count": rows.count, "total": 51])
        return .init(status: 200, body: data)
    }
}

final class TaskAssetTabViewTests: XCTestCase {
    func testSourceLabelsMatchPinnedBrowserWithLegacyAndUnknownFallback() {
        XCTAssertEqual(TaskAssetSourcePresentation.label("manual", language: .english), "Manual add")
        XCTAssertEqual(TaskAssetSourcePresentation.label("manual", language: .japanese), "手動追加")
        XCTAssertEqual(TaskAssetSourcePresentation.label(nil, language: .english), "Legacy association")
        XCTAssertEqual(TaskAssetSourcePresentation.label(" ", language: .japanese), "過去の関連")
        XCTAssertEqual(TaskAssetSourcePresentation.label("custom", language: .japanese), "custom")
    }

    @MainActor func testMountedDetailReloadsAssetTabForNewTaskInBothLanguages() async throws {
        for language in [AppLanguage.english, .japanese] {
            let fixture = TaskAssetTabFixture()
            let routes = TaskDetailRouteState()
            let session = UUID()
            let runtime = UUID()
            let first = try routes.open(taskID: "7", sessionGeneration: session, runtimeGeneration: runtime)
            XCTAssertTrue(routes.select(.assets, owner: first))
            let model = TaskScreenModel(
                store: TaskStore(service: TaskService(client: fixture)),
                reportService: TaskReportService(client: fixture),
                llmProfileService: LLMService(client: fixture),
                taskLLMService: TaskLLMService(client: fixture),
                taskAssetService: AssetCatalogService(client: fixture)
            )
            let root = TasksView(
                model: model, requestedID: .constant(nil), detailRoute: routes,
                sessionGeneration: session, runtimeGeneration: runtime
            )
            .environment(\.locale, language.locale)
            let hosting = NSHostingView(rootView: root)
            hosting.frame = NSRect(x: 0, y: 0, width: 1180, height: 680)
            let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.orderFront(nil)
            defer {
                fixture.finishFirstPage()
                window.close()
            }

            try await waitUntil {
                fixture.firstPageIsPending && fixture.assetPaths.contains("/api/assets/counts?task_id=7")
            }
            let second = try routes.open(taskID: "8", sessionGeneration: session, runtimeGeneration: runtime)
            XCTAssertTrue(routes.select(.assets, owner: second))
            try await waitUntil {
                fixture.assetPaths.contains("/api/assets?task_id=8&type=root_domain&limit=50&offset=0")
                    && fixture.assetPaths.contains("/api/assets/counts?task_id=8")
            }
            fixture.finishFirstPage()
            try await waitUntil { fixture.firstPageWasCancelled != nil }
            XCTAssertEqual(fixture.firstPageWasCancelled, true)
            try await Task.sleep(for: .milliseconds(150))
            XCTAssertEqual(routes.owner, second)
            XCTAssertTrue(fixture.unexpectedAssetRequests.isEmpty)
            XCTAssertEqual(Set(fixture.assetPaths).count, 4)
            XCTAssertEqual(fixture.assetPaths.count, 4)

            try saveScreenshot(hosting, name: "task-assets-\(language.rawValue).png")
        }
    }

    @MainActor func testMountedAssetCatalogPagesForwardAndBackWithinTask() async throws {
        let fixture = TaskAssetPaginationFixture()
        let screen = AssetCatalogView(service: AssetCatalogService(client: fixture), taskID: "8")
            .environment(\.locale, AppLanguage.english.locale)
        let hosting = NSHostingView(rootView: screen)
        let frame = NSRect(x: 0, y: 0, width: 1180, height: 680)
        let window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }

        try await waitUntil { fixture.offsets == [0] && fixture.countRequests == 1 }
        // Send events to the fixed-width test window only. The footer anchors
        // Previous and Next to its bottom trailing edge.
        try await Task.sleep(for: .milliseconds(150))
        try click(in: window, x: frame.width - 43, y: 28)
        try await waitUntil { fixture.offsets == [0, 50] }
        try await Task.sleep(for: .milliseconds(150))
        try saveScreenshot(hosting, name: "task-assets-last-page-en.png")
        try click(in: window, x: frame.width - 43, y: 28)
        try click(in: window, x: frame.width - 112, y: 28)
        try await waitUntil { fixture.offsets == [0, 50, 0] }
        XCTAssertEqual(fixture.countRequests, 1)
        XCTAssertTrue(fixture.invalidRequests.isEmpty)
    }

    @MainActor private func saveScreenshot<Content: View>(_ hosting: NSHostingView<Content>, name: String) throws {
        guard let output = ProcessInfo.processInfo.environment["NETWORKPNTR_TASK_ASSET_SCREENSHOT_DIRECTORY"] else { return }
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: directory.appendingPathComponent(name), options: .atomic)
    }

    @MainActor private func click(in window: NSWindow, x: CGFloat, y: CGFloat) throws {
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: kind, location: NSPoint(x: x, y: y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
    }

    @MainActor private func waitUntil(_ predicate: () -> Bool) async throws {
        for _ in 0..<500 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("The mounted task detail did not request the expected assets")
        throw CancellationError()
    }
}
