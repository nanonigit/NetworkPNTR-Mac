import AppKit
import SwiftUI
import XCTest
@testable import NetworkPNTRCore
@testable import NetworkPNTRMac
import NetworkPNTRTestSupport

@MainActor private final class GuestLogsFixtureTransport: BackendJSONTransport {
    private let fixture: LogBurstFixture
    private(set) var calls: [String] = []

    init(fixture: LogBurstFixture) { self.fixture = fixture }

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        calls.append(path)
        guard method == "GET", body == nil, bearer == nil else { return BackendHTTPResponse(status: 405, body: Data()) }
        let page: (items: [LogBurstRecord], cursor: Int64)
        switch path {
        case "/api/logs?since=0&limit=1000":
            page = (fixture.records(fixture.initialRange), fixture.snapshotLastSequence)
        case "/api/logs?since=1000&limit=1000":
            page = (fixture.records(fixture.recoveredRange), fixture.recoveredLastSequence)
        default:
            return BackendHTTPResponse(status: 500, body: Data())
        }
        return BackendHTTPResponse(status: 200, body: try JSONEncoder().encode(RecentReply(items: page.items, cursor: page.cursor)))
    }

    private struct RecentReply: Encodable {
        let items: [LogBurstRecord]
        let cursor: Int64
    }
}

@MainActor private final class GuestLogsStreamProbe {
    private(set) var cursors: [Int64] = []
    func open(_ cursor: Int64) { cursors.append(cursor) }
}

@MainActor private final class GuestLogsEmptyFixtureTransport: BackendJSONTransport {
    private(set) var calls: [String] = []

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        calls.append(path)
        guard method == "GET", path == "/api/logs?since=0&limit=1000", body == nil, bearer == nil else {
            return BackendHTTPResponse(status: 404, body: Data())
        }
        return BackendHTTPResponse(status: 200, body: Data(#"{"items":[],"cursor":0}"#.utf8))
    }
}

final class GuestLogsViewTests: XCTestCase {
    func testLogListPresentationSeparatesLoadingEmptyAndPopulatedStates() {
        XCTAssertEqual(GuestLogListPresentation.select(hasLoaded: false, hasFailure: false, rowCount: 0), .loading)
        XCTAssertEqual(GuestLogListPresentation.select(hasLoaded: true, hasFailure: false, rowCount: 0), .empty)
        XCTAssertEqual(GuestLogListPresentation.select(hasLoaded: false, hasFailure: true, rowCount: 0), .empty)
        XCTAssertEqual(GuestLogListPresentation.select(hasLoaded: false, hasFailure: false, rowCount: 1), .populated)
    }

    func testEmptyLogCopyMatchesPinnedBrowserInBothLanguages() {
        XCTAssertEqual(AppStrings.text(.logsEmpty, language: .japanese), "ログがありません。")
        XCTAssertEqual(AppStrings.text(.logsEmpty, language: .english), "No logs.")
    }

    @MainActor func testEmptyLogsScreenRendersBrowserCopy() async throws {
        let transport = GuestLogsEmptyFixtureTransport()
        let store = GuestLogStore(service: GuestLogService(client: transport))
        let screen = GuestLogsView(store: store) { _, _ in throw CancellationError() }
        let root = NavigationStack { screen }
            .environment(\.locale, AppLanguage.japanese.locale)
            .environment(\.colorScheme, .dark)
        let hosting = NSHostingView(rootView: root)
        hosting.appearance = NSAppearance(named: .darkAqua)
        hosting.frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        defer { window.close() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        hosting.layoutSubtreeIfNeeded()

        let loaded = try await waitUntil { store.hasLoaded }
        XCTAssertTrue(loaded, "The empty snapshot should load before rendering the empty state")
        XCTAssertTrue(store.rows.isEmpty)
        XCTAssertEqual(transport.calls, ["/api/logs?since=0&limit=1000"])
        XCTAssertEqual(GuestLogListPresentation.select(hasLoaded: store.hasLoaded, hasFailure: false, rowCount: store.rows.count), .empty)

        if let screenshotDirectory = ProcessInfo.processInfo.environment["NETWORKPNTR_LOG_UI_SCREENSHOT_DIRECTORY"].map(URL.init(fileURLWithPath:)) {
            try FileManager.default.createDirectory(at: screenshotDirectory, withIntermediateDirectories: true)
            try await Task.sleep(for: .milliseconds(150))
            let size = try saveScreenshot(hosting, directory: screenshotDirectory, name: "empty-state-ja.png")
            XCTAssertEqual(size.width, Int(hosting.bounds.width * (hosting.window?.backingScaleFactor ?? 1)))
            XCTAssertEqual(size.height, Int(hosting.bounds.height * (hosting.window?.backingScaleFactor ?? 1)))
        }
    }

    @MainActor private func waitUntil(_ predicate: () -> Bool) async throws -> Bool {
        for _ in 0..<500 {
            if predicate() { return true }
            try await Task.sleep(for: .milliseconds(10))
        }
        return predicate()
    }

    @MainActor private func saveScreenshot<Content: View>(_ hosting: NSHostingView<Content>, directory: URL, name: String) throws -> (width: Int, height: Int) {
        hosting.layoutSubtreeIfNeeded()
        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            throw RuntimeError.integrity("logs screen fixture screenshot")
        }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw RuntimeError.integrity("logs screen fixture screenshot encoding")
        }
        try png.write(to: directory.appendingPathComponent(name), options: .atomic)
        return (bitmap.pixelsWide, bitmap.pixelsHigh)
    }

    @MainActor private func logScrollView(in view: NSView) -> NSScrollView? {
        let candidates = (view as? NSScrollView).map { [$0] } ?? []
        return (candidates + view.subviews.compactMap { logScrollView(in: $0) })
            .max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }
    }

    @MainActor private func bottomGap(of scrollView: NSScrollView) -> CGFloat {
        guard let document = scrollView.documentView else { return .infinity }
        let visible = scrollView.documentVisibleRect
        return document.isFlipped
            ? document.bounds.maxY - visible.maxY
            : visible.minY - document.bounds.minY
    }

    func testTailFollowingIgnoresContentGrowthAndTracksUserScrolling() {
        var tail = LogTailFollowingState()
        tail.geometryChanged(isAtLatest: false)
        XCTAssertTrue(tail.followsLatest, "Content growth alone should not cancel tail-following")

        tail.scrollPhaseChanged(to: .interacting, isAtLatest: false)
        tail.geometryChanged(isAtLatest: false)
        tail.scrollPhaseChanged(to: .idle, isAtLatest: false)
        XCTAssertFalse(tail.followsLatest, "A user who moves into history should stop following")

        tail.geometryChanged(isAtLatest: true)
        XCTAssertFalse(tail.followsLatest, "Content geometry alone should not restart following")
        tail.scrollPhaseChanged(to: .interacting, isAtLatest: true)
        tail.scrollPhaseChanged(to: .idle, isAtLatest: true)
        XCTAssertTrue(tail.followsLatest, "Returning to the live edge should resume following")

        tail.scrollPhaseChanged(to: .interacting, isAtLatest: false)
        tail.scrollPhaseChanged(to: .idle, isAtLatest: false)
        tail.resetToLatest()
        tail.geometryChanged(isAtLatest: false)
        XCTAssertTrue(tail.followsLatest, "Clearing the display should reset follow state to the live edge")
    }

    @MainActor func testLogsViewShowsSharedBurstAfterDisconnectAndRetry() async throws {
        let fixture = try LogBurstFixture.load()
        let transport = GuestLogsFixtureTransport(fixture: fixture)
        let probe = GuestLogsStreamProbe()
        let service = GuestLogService(client: transport)
        let store = GuestLogStore(service: service)
        let screen = GuestLogsView(store: store) { since, receive in
            probe.open(since)
            if probe.cursors.count == 1 { throw BackendAPIError.status(503) }
            XCTAssertEqual(since, fixture.recoveredLastSequence)
            let record = fixture.record(fixture.liveSequence)
            let row = try BackendJSONCoding.decode(GuestLogEntry.self, from: JSONEncoder().encode(record))
            _ = try await receive(GuestLogStreamBatch(rows: [row], hasHeartbeat: false))
            throw CancellationError()
        }
        let root = NavigationStack { screen }
            .environment(\.locale, AppLanguage.english.locale)
            .environment(\.colorScheme, .dark)
        let hosting = NSHostingView(rootView: root)
        hosting.appearance = NSAppearance(named: .darkAqua)
        hosting.frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        defer { window.close() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        hosting.layoutSubtreeIfNeeded()

        let errorAppeared = try await waitUntil { store.recentFailure != nil }
        XCTAssertTrue(errorAppeared, "The first stream failure should be retained while retry waits")
        let screenshotDirectory = ProcessInfo.processInfo.environment["NETWORKPNTR_LOG_UI_SCREENSHOT_DIRECTORY"].map(URL.init(fileURLWithPath:))
        if let screenshotDirectory {
            try FileManager.default.createDirectory(at: screenshotDirectory, withIntermediateDirectories: true)
            try await Task.sleep(for: .milliseconds(150))
            let size = try saveScreenshot(hosting, directory: screenshotDirectory, name: "stream-error.png")
            XCTAssertEqual(size.width, Int(hosting.bounds.width * (hosting.window?.backingScaleFactor ?? 1)))
            XCTAssertEqual(size.height, Int(hosting.bounds.height * (hosting.window?.backingScaleFactor ?? 1)))
        }

        let recovered = try await waitUntil {
            probe.cursors.count == 2 && transport.calls.count == 2
                && store.recentFailure == nil && store.rows.last?.seq == fixture.liveSequence
        }
        XCTAssertTrue(recovered, "The native screen should recover the shared fixture and receive the next live row")
        XCTAssertEqual(transport.calls, [
            "/api/logs?since=0&limit=1000",
            "/api/logs?since=1000&limit=1000"
        ])
        XCTAssertEqual(probe.cursors, [fixture.snapshotLastSequence, fixture.recoveredLastSequence])
        XCTAssertEqual(store.rows.count, 1201)
        XCTAssertEqual(store.filtered(keyword: "live burst row", level: .warning).count, 400)
        XCTAssertEqual(store.rows.count(where: { $0.level == "error" }), 400)

        let followedLatest = try await waitUntil {
            hosting.layoutSubtreeIfNeeded()
            guard let scrollView = logScrollView(in: hosting) else { return false }
            return bottomGap(of: scrollView) < 40
        }
        XCTAssertTrue(followedLatest, "The view should follow the latest row after a 1,201-row reconnect burst")

        if let screenshotDirectory {
            try await Task.sleep(for: .milliseconds(150))
            let size = try saveScreenshot(hosting, directory: screenshotDirectory, name: "reconnected.png")
            XCTAssertEqual(size.width, Int(hosting.bounds.width * (hosting.window?.backingScaleFactor ?? 1)))
            XCTAssertEqual(size.height, Int(hosting.bounds.height * (hosting.window?.backingScaleFactor ?? 1)))
        }
    }
}
