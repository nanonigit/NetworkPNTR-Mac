import Foundation
import XCTest
@testable import NetworkPNTRCore

final class TaskReportServiceTests: XCTestCase {
    @MainActor func testLoadsRawReportTextFromPinnedTaskScopedEndpoint() async throws {
        let api = ChatTestTransport()
        api.replies.append(.init(status: 200, body: Data("# Network report\n\n- Finding: escaped <script> stays text".utf8)))

        let text = try await TaskReportService(client: api).load(taskID: "0007")

        XCTAssertEqual(text, "# Network report\n\n- Finding: escaped <script> stays text")
        XCTAssertEqual(api.calls.count, 1)
        XCTAssertEqual(api.calls[0].method, "GET")
        XCTAssertEqual(api.calls[0].path, "/api/report?task=7")
        XCTAssertNil(api.calls[0].body)
    }

    @MainActor func testAcceptsEmptyReportForPinnedEmptyState() async throws {
        let api = ChatTestTransport()
        api.replies.append(.init(status: 200, body: Data()))

        let text = try await TaskReportService(client: api).load(taskID: "7")
        XCTAssertEqual(text, "")
    }

    @MainActor func testInvalidTaskIDsNeverDispatch() async throws {
        let api = ChatTestTransport()
        let service = TaskReportService(client: api)
        for id in ["", "0", "-1", "7/8", "7?task=8", "9223372036854775808"] {
            do {
                _ = try await service.load(taskID: id)
                XCTFail("Invalid task ID was accepted")
            } catch { XCTAssertTrue(error is TaskInputError) }
        }
        XCTAssertTrue(api.calls.isEmpty)
    }

    @MainActor func testHTTPAndUnexpectedSuccessStatusAreRejectedWithoutBodyLeak() async throws {
        let api = ChatTestTransport()
        api.replies.append(.init(status: 503, body: Data("private upstream response".utf8)))
        do {
            _ = try await TaskReportService(client: api).load(taskID: "7")
            XCTFail("HTTP error was accepted")
        } catch {
            XCTAssertTrue(error is BackendAPIError)
            XCTAssertFalse(error.localizedDescription.contains("private upstream response"))
        }

        api.replies.append(.init(status: 201, body: Data("created".utf8)))
        do {
            _ = try await TaskReportService(client: api).load(taskID: "7")
            XCTFail("Unexpected success status was accepted")
        } catch { XCTAssertTrue(error is BackendAPIError) }
        XCTAssertEqual(api.calls.count, 2)
    }

    @MainActor func testInvalidUTF8AndOversizedReportAreRejected() async throws {
        let api = ChatTestTransport()
        api.replies.append(.init(status: 200, body: Data([0xff, 0xfe])))
        do {
            _ = try await TaskReportService(client: api).load(taskID: "7")
            XCTFail("Non-UTF8 report was accepted")
        } catch { XCTAssertTrue(error is BackendAPIError) }

        api.replies.append(.init(status: 200, body: Data(repeating: 65, count: 4 * 1024 * 1024 + 1)))
        do {
            _ = try await TaskReportService(client: api).load(taskID: "7")
            XCTFail("Oversized report was accepted")
        } catch { XCTAssertTrue(error is BackendAPIError) }
        XCTAssertEqual(api.calls.count, 2)
    }

    @MainActor func testCancellationBeforeAndAfterDispatchNeverRetriesRead() async throws {
        let before = ChatTestTransport()
        let beforeService = TaskReportService(client: before)
        let cancelled = Task { @MainActor in try await beforeService.load(taskID: "7") }
        cancelled.cancel()
        do { _ = try await cancelled.value; XCTFail("Cancelled report read succeeded") }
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
        let service = TaskReportService(client: after)
        let pending = Task { @MainActor in try await service.load(taskID: "7") }
        var iterator = started.makeAsyncIterator()
        _ = await iterator.next()
        pending.cancel()
        try XCTUnwrap(release).resume(returning: .init(status: 200, body: Data("stale".utf8)))
        do { _ = try await pending.value; XCTFail("Cancelled response was accepted") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(after.calls.count, 1)
        signal.finish()
    }
}
