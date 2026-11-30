import Foundation

public enum TaskDetailArchiveDisabledReason: Equatable, Sendable {
    case queued
    case running
    case inherited(taskID: String)
}

public struct TaskDetailArchiveAvailability: Equatable, Sendable {
    public let canArchive: Bool
    public let disabledReason: TaskDetailArchiveDisabledReason?
}

/// Keeps detail-header lifecycle rules aligned with the pinned browser route.
public enum TaskDetailHeaderSemantics {
    public static func archiveAvailability(for task: TaskRecord) -> TaskDetailArchiveAvailability {
        let terminal = ["done", "failed", "timeout"].contains(task.status)
        let lifecycleEligible = terminal || task.paused || task.status == "paused"
        let inheritedBlocker = task.archiveBlockedByTaskId.flatMap { $0.isEmpty ? nil : $0 }

        if lifecycleEligible, let inheritedBlocker {
            return TaskDetailArchiveAvailability(canArchive: false, disabledReason: .inherited(taskID: inheritedBlocker))
        }
        if lifecycleEligible {
            return TaskDetailArchiveAvailability(canArchive: true, disabledReason: nil)
        }
        return TaskDetailArchiveAvailability(canArchive: false, disabledReason: task.queued ? .queued : .running)
    }
}
