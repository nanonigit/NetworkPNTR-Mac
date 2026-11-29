import Foundation
import XCTest
@testable import NetworkPNTRCore

@MainActor private final class TaskConcurrencySettingsAPI: BackendJSONTransport {
    struct Call {
        let method: String
        let path: String
        let body: Data?
        let bearer: String?
    }

    private(set) var calls: [Call] = []
    private var responses: [BackendHTTPResponse] = []
    var failure: (any Error)?
    var cancelAfterDispatch = false

    func enqueue(_ value: Any, status: Int = 200) throws {
        responses.append(BackendHTTPResponse(status: status, body: try JSONSerialization.data(withJSONObject: value)))
    }

    func enqueue(body: Data, status: Int = 200) {
        responses.append(BackendHTTPResponse(status: status, body: body))
    }

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        calls.append(Call(method: method, path: path, body: body, bearer: bearer))
        if cancelAfterDispatch {
            cancelAfterDispatch = false
            withUnsafeCurrentTask { $0?.cancel() }
        }
        if let failure { throw failure }
        guard !responses.isEmpty else { throw BackendAPIError.invalidResponse }
        return responses.removeFirst()
    }
}

final class TaskConcurrencySettingsServiceTests: XCTestCase {
    @MainActor func testLoadUsesTheExistingSettingsRouteAndDecodesOnlyConcurrencyProjection() async throws {
        let api = TaskConcurrencySettingsAPI()
        try api.enqueue([
            "task_concurrency_enabled": true,
            "task_concurrency_limit": 7,
            "global_proxy": "https://private.example",
            "workers": 99
        ])

        let settings = try await TaskConcurrencySettingsService(client: api).load()

        XCTAssertEqual(settings, TaskConcurrencySettings(enabled: true, limit: 7))
        XCTAssertEqual(api.calls.map(\.method), ["GET"])
        XCTAssertEqual(api.calls.map(\.path), ["/api/settings"])
        XCTAssertNil(api.calls[0].body)
        XCTAssertNil(api.calls[0].bearer)
    }

    @MainActor func testSaveSendsOnlyTheTwoConcurrencyFieldsAndChecksTheEcho() async throws {
        let api = TaskConcurrencySettingsAPI()
        try api.enqueue(["task_concurrency_enabled": true, "task_concurrency_limit": 4])

        let result = try await TaskConcurrencySettingsService(client: api).save(
            TaskConcurrencySettings(enabled: true, limit: 4)
        )

        XCTAssertEqual(result, TaskConcurrencySettings(enabled: true, limit: 4))
        XCTAssertEqual(api.calls.map(\.method), ["PUT"])
        XCTAssertEqual(api.calls.map(\.path), ["/api/settings"])
        XCTAssertNil(api.calls[0].bearer)
        let body = try XCTUnwrap(api.calls[0].body)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(Set(object.keys), Set(["task_concurrency_enabled", "task_concurrency_limit"]))
        XCTAssertEqual(object["task_concurrency_enabled"] as? Bool, true)
        XCTAssertEqual(object["task_concurrency_limit"] as? Int, 4)
    }

    @MainActor func testNonpositiveLimitsFailBeforeDispatch() async throws {
        let api = TaskConcurrencySettingsAPI()
        let service = TaskConcurrencySettingsService(client: api)

        for limit in [0, -1] {
            do {
                _ = try await service.save(TaskConcurrencySettings(enabled: true, limit: limit))
                XCTFail("Nonpositive concurrency limit was accepted")
            } catch is TaskConcurrencySettingsError {
                XCTAssertTrue(api.calls.isEmpty)
            }
        }
    }

    @MainActor func testMissingOrInvalidServerValuesAreRejected() async throws {
        let api = TaskConcurrencySettingsAPI()
        let service = TaskConcurrencySettingsService(client: api)

        for reply: Any in [
            ["task_concurrency_enabled": true],
            ["task_concurrency_enabled": "true", "task_concurrency_limit": 5],
            ["task_concurrency_enabled": false, "task_concurrency_limit": 0]
        ] {
            try api.enqueue(reply)
            do {
                _ = try await service.load()
                XCTFail("Malformed settings response was accepted")
            } catch {
                XCTAssertTrue(error is BackendAPIError || error is DecodingError)
            }
        }
        XCTAssertEqual(api.calls.count, 3)
    }

    @MainActor func testMismatchedSaveEchoFailsWithoutASecondWrite() async throws {
        let api = TaskConcurrencySettingsAPI()
        try api.enqueue(["task_concurrency_enabled": false, "task_concurrency_limit": 4])

        do {
            _ = try await TaskConcurrencySettingsService(client: api).save(
                TaskConcurrencySettings(enabled: true, limit: 4)
            )
            XCTFail("Mismatched saved value was accepted")
        } catch is BackendAPIError {
            XCTAssertEqual(api.calls.count, 1)
        }
    }

    @MainActor func testHTTPAndResponseSizeFailuresAreNotRetried() async throws {
        let api = TaskConcurrencySettingsAPI()
        try api.enqueue(["error": "fixture"], status: 503)
        do {
            _ = try await TaskConcurrencySettingsService(client: api).load()
            XCTFail("HTTP failure was accepted")
        } catch is BackendAPIError {
            XCTAssertEqual(api.calls.count, 1)
        }

        api.enqueue(body: Data(repeating: 0, count: 4 * 1024 * 1024 + 1))
        do {
            _ = try await TaskConcurrencySettingsService(client: api).load()
            XCTFail("Oversized settings response was accepted")
        } catch is BackendAPIError {
            XCTAssertEqual(api.calls.count, 2)
        }
    }

    @MainActor func testCancellationAfterDispatchDoesNotReplaySettingsRead() async throws {
        let api = TaskConcurrencySettingsAPI()
        api.cancelAfterDispatch = true
        try api.enqueue(["task_concurrency_enabled": false, "task_concurrency_limit": 5])

        do {
            _ = try await TaskConcurrencySettingsService(client: api).load()
            XCTFail("Cancelled read completed")
        } catch is CancellationError {
            XCTAssertEqual(api.calls.count, 1)
        }
    }
}
