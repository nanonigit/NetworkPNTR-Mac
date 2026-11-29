import XCTest
@testable import NetworkPNTRCore
@testable import NetworkPNTRMac

@MainActor private final class TaskConcurrencyWorkspaceAPI: BackendJSONTransport {
    struct Call {
        let method: String
        let path: String
        let body: Data?
    }

    private(set) var calls: [Call] = []
    private var responses: [BackendHTTPResponse] = []

    func enqueue(_ value: Any, status: Int = 200) throws {
        responses.append(BackendHTTPResponse(status: status, body: try JSONSerialization.data(withJSONObject: value)))
    }

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        XCTAssertNil(bearer)
        calls.append(Call(method: method, path: path, body: body))
        guard !responses.isEmpty else { throw BackendAPIError.invalidResponse }
        return responses.removeFirst()
    }
}

final class TaskConcurrencySettingsWorkspaceTests: XCTestCase {
    @MainActor func testWorkspaceLoadsPersistedValuesAndAllowsSavingOnlyAfterLoad() async throws {
        let api = TaskConcurrencyWorkspaceAPI()
        try api.enqueue(["task_concurrency_enabled": true, "task_concurrency_limit": 8])
        let workspace = TaskConcurrencySettingsWorkspace(service: TaskConcurrencySettingsService(client: api))

        XCTAssertFalse(workspace.canSave)
        await workspace.load()

        XCTAssertTrue(workspace.hasLoaded)
        XCTAssertTrue(workspace.enabled)
        XCTAssertEqual(workspace.limitDraft, "8")
        XCTAssertTrue(workspace.canSave)
        XCTAssertEqual(api.calls.map(\.method), ["GET"])
    }

    @MainActor func testFailedLoadIsVisibleAndManualRetryLoadsCurrentSettings() async throws {
        let api = TaskConcurrencyWorkspaceAPI()
        try api.enqueue(["error": "fixture"], status: 503)
        try api.enqueue(["task_concurrency_enabled": false, "task_concurrency_limit": 5])
        let workspace = TaskConcurrencySettingsWorkspace(service: TaskConcurrencySettingsService(client: api))

        await workspace.load()
        XCTAssertFalse(workspace.hasLoaded)
        XCTAssertFalse(workspace.canSave)
        XCTAssertEqual(workspace.failurePhase, .loading)

        await workspace.load()
        XCTAssertTrue(workspace.hasLoaded)
        XCTAssertNil(workspace.failurePhase)
        XCTAssertFalse(workspace.enabled)
        XCTAssertEqual(workspace.limitDraft, "5")
        XCTAssertEqual(api.calls.map(\.method), ["GET", "GET"])
    }

    @MainActor func testInvalidLimitBlocksSaveWithoutDispatchingPut() async throws {
        let api = TaskConcurrencyWorkspaceAPI()
        try api.enqueue(["task_concurrency_enabled": false, "task_concurrency_limit": 5])
        let workspace = TaskConcurrencySettingsWorkspace(service: TaskConcurrencySettingsService(client: api))
        await workspace.load()
        workspace.setEnabled(true)

        for invalid in ["", "0", "-2", "2.5", "abc"] {
            workspace.setLimitDraft(invalid)
            XCTAssertFalse(workspace.canSave, "Accepted invalid value: \(invalid)")
            let rejected = await workspace.save()
            XCTAssertNil(rejected)
        }
        XCTAssertTrue(workspace.hasValidationError)
        XCTAssertEqual(api.calls.map(\.method), ["GET"])

        workspace.setEnabled(false)
        XCTAssertEqual(workspace.limitDraft, "5")
        XCTAssertFalse(workspace.hasValidationError)
        XCTAssertTrue(workspace.canSave)
    }

    @MainActor func testFailedSaveKeepsDraftAndRequiresExplicitReloadBeforeRetry() async throws {
        let api = TaskConcurrencyWorkspaceAPI()
        try api.enqueue(["task_concurrency_enabled": false, "task_concurrency_limit": 5])
        try api.enqueue(["error": "fixture"], status: 503)
        try api.enqueue(["task_concurrency_enabled": true, "task_concurrency_limit": 9])
        let workspace = TaskConcurrencySettingsWorkspace(service: TaskConcurrencySettingsService(client: api))
        await workspace.load()
        workspace.setEnabled(true)
        workspace.setLimitDraft("9")

        let failedSave = await workspace.save()
        XCTAssertNil(failedSave)
        XCTAssertEqual(api.calls.map(\.method), ["GET", "PUT"])
        XCTAssertFalse(workspace.hasLoaded)
        XCTAssertEqual(workspace.failurePhase, .saving)
        XCTAssertTrue(workspace.enabled)
        XCTAssertEqual(workspace.limitDraft, "9")
        XCTAssertFalse(workspace.canSave)

        await workspace.load()
        XCTAssertEqual(api.calls.map(\.method), ["GET", "PUT", "GET"])
        XCTAssertTrue(workspace.hasLoaded)
        XCTAssertTrue(workspace.enabled)
        XCTAssertEqual(workspace.limitDraft, "9")
        XCTAssertNil(workspace.failurePhase)
    }

    @MainActor func testSaveReturnsConfirmedValueAndDisabledModeRetainsLimit() async throws {
        let api = TaskConcurrencyWorkspaceAPI()
        try api.enqueue(["task_concurrency_enabled": false, "task_concurrency_limit": 12])
        try api.enqueue(["task_concurrency_enabled": false, "task_concurrency_limit": 12])
        let workspace = TaskConcurrencySettingsWorkspace(service: TaskConcurrencySettingsService(client: api))
        await workspace.load()

        let saved = await workspace.save()

        XCTAssertEqual(saved, TaskConcurrencySettings(enabled: false, limit: 12))
        XCTAssertEqual(api.calls.map(\.method), ["GET", "PUT"])
        let body = try XCTUnwrap(api.calls[1].body)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["task_concurrency_enabled"] as? Bool, false)
        XCTAssertEqual(object["task_concurrency_limit"] as? Int, 12)
    }

    func testCopyMatchesPinnedBrowserEnglishAndJapanese() throws {
        XCTAssertEqual(AppStrings.text(.taskConcurrencyAccessibility, language: .english), "Task concurrency settings")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyTrigger, language: .english), "Concurrency settings")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyTitle, language: .english), "Task concurrency limit")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyDescription, language: .english), "Limit how many tasks run at the same time. When the limit is reached, new tasks are queued in creation order and start automatically as slots become free.")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyEnabled, language: .english), "Enable task concurrency limit")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyDefaultOff, language: .english), "Off by default")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyLimit, language: .english), "Concurrency limit")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyCancel, language: .english), "Cancel")
        XCTAssertEqual(AppStrings.text(.taskConcurrencySave, language: .english), "Save")
        XCTAssertEqual(AppStrings.formatted(.taskConcurrencyEnabledToast, language: .english, values: ["count": "4"]), "Concurrency limit on. Up to 4 tasks run at the same time")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyAccessibility, language: .japanese), "タスクの同時実行設定")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyTrigger, language: .japanese), "同時実行設定")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyTitle, language: .japanese), "タスクの同時実行制限")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyDescription, language: .japanese), "同時に実行するタスク数を制限します。上限に達すると新しいタスクは作成順にキューへ入り、空きができると自動的に開始されます。")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyEnabled, language: .japanese), "タスクの同時実行制限を有効にする")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyDefaultOff, language: .japanese), "デフォルトはオフ")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyLimit, language: .japanese), "同時実行の上限")
        XCTAssertEqual(AppStrings.text(.taskConcurrencyCancel, language: .japanese), "キャンセル")
        XCTAssertEqual(AppStrings.text(.taskConcurrencySave, language: .japanese), "保存")
        XCTAssertEqual(AppStrings.formatted(.taskConcurrencyEnabledToast, language: .japanese, values: ["count": "4"]), "同時実行制限をオンにしました。最大 4 件のタスクを同時に実行します")
    }
}
