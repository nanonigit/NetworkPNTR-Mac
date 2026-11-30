import Foundation
import XCTest
@testable import NetworkPNTRCore

final class TaskDetailHeaderSemanticsTests: XCTestCase {
    private func task(status: String, paused: Bool, queued: Bool, blocker: Any = NSNull()) throws -> TaskRecord {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "task-contract", withExtension: "json", subdirectory: "Fixtures"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var value = try XCTUnwrap(root["task"] as? [String: Any])
        value["status"] = status
        value["paused"] = paused
        value["queued"] = queued
        value["archive_blocked_by_task_id"] = blocker
        return try BackendJSONCoding.decode(TaskRecord.self, from: JSONSerialization.data(withJSONObject: value))
    }

    func testDetailArchiveEligibilityMatchesPinnedBrowserForQueuedPausedAndTerminalTasks() throws {
        XCTAssertEqual(
            TaskDetailHeaderSemantics.archiveAvailability(for: try task(status: "queued", paused: false, queued: true)),
            TaskDetailArchiveAvailability(canArchive: false, disabledReason: .queued)
        )
        XCTAssertEqual(
            TaskDetailHeaderSemantics.archiveAvailability(for: try task(status: "paused", paused: true, queued: true)),
            TaskDetailArchiveAvailability(canArchive: true, disabledReason: nil)
        )
        XCTAssertEqual(
            TaskDetailHeaderSemantics.archiveAvailability(for: try task(status: "done", paused: false, queued: true)),
            TaskDetailArchiveAvailability(canArchive: true, disabledReason: nil)
        )
    }

    func testInheritedBlockerOnlyOverridesEligibleTaskAndEmptyBlockerIsIgnored() throws {
        XCTAssertEqual(
            TaskDetailHeaderSemantics.archiveAvailability(for: try task(status: "paused", paused: true, queued: false, blocker: "41")),
            TaskDetailArchiveAvailability(canArchive: false, disabledReason: .inherited(taskID: "41"))
        )
        XCTAssertEqual(
            TaskDetailHeaderSemantics.archiveAvailability(for: try task(status: "running", paused: false, queued: false, blocker: "41")),
            TaskDetailArchiveAvailability(canArchive: false, disabledReason: .running)
        )
        XCTAssertEqual(
            TaskDetailHeaderSemantics.archiveAvailability(for: try task(status: "failed", paused: false, queued: false, blocker: "")),
            TaskDetailArchiveAvailability(canArchive: true, disabledReason: nil)
        )
    }
}
