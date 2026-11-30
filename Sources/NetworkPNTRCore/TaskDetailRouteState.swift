import Foundation
import Observation

public enum TaskDetailTab: String, CaseIterable, Identifiable, Sendable {
    case sessions
    case overview
    case graph
    case broadcast
    case findings
    case retests
    case assets
    case coverage
    case intercept
    case report

    public var id: String { rawValue }
}

public struct TaskDetailRouteOwner: Equatable, Sendable {
    public let taskID: String
    public let routeID: UUID
    public let sessionGeneration: UUID
    public let runtimeGeneration: UUID
}

public struct TaskDetailReadTicket: Equatable, Sendable {
    public let owner: TaskDetailRouteOwner
    public let tab: TaskDetailTab
    public let generation: UUID
}

/// Owns one detail-route identity and rejects reads that outlive its task, tab, session or VM.
@MainActor @Observable public final class TaskDetailRouteState {
    public private(set) var owner: TaskDetailRouteOwner?
    public private(set) var selectedTab: TaskDetailTab = .sessions
    public private(set) var readGeneration = UUID()
    public private(set) var readEnabled = false

    public init() {}

    @discardableResult
    public func open(taskID rawTaskID: String, sessionGeneration: UUID, runtimeGeneration: UUID) throws -> TaskDetailRouteOwner {
        let taskID = try TaskWire.canonicalID(rawTaskID)
        let next = TaskDetailRouteOwner(
            taskID: taskID,
            routeID: UUID(),
            sessionGeneration: sessionGeneration,
            runtimeGeneration: runtimeGeneration
        )
        owner = next
        selectedTab = .sessions
        readGeneration = UUID()
        readEnabled = true
        return next
    }

    @discardableResult
    public func select(_ tab: TaskDetailTab, owner expectedOwner: TaskDetailRouteOwner) -> Bool {
        guard owner == expectedOwner else { return false }
        guard selectedTab != tab || !readEnabled else { return true }
        selectedTab = tab
        readGeneration = UUID()
        readEnabled = true
        return true
    }

    public func captureRead(for expectedOwner: TaskDetailRouteOwner) -> TaskDetailReadTicket? {
        guard let owner, owner == expectedOwner, readEnabled else { return nil }
        return TaskDetailReadTicket(owner: owner, tab: selectedTab, generation: readGeneration)
    }

    public func owns(
        _ expectedOwner: TaskDetailRouteOwner,
        sessionGeneration: UUID,
        runtimeGeneration: UUID
    ) -> Bool {
        guard let owner else { return false }
        return owner == expectedOwner
            && owner.sessionGeneration == sessionGeneration
            && owner.runtimeGeneration == runtimeGeneration
    }

    public func accepts(
        _ ticket: TaskDetailReadTicket,
        sessionGeneration: UUID,
        runtimeGeneration: UUID
    ) -> Bool {
        guard let owner else { return false }
        return readEnabled
            && owner == ticket.owner
            && owner.sessionGeneration == sessionGeneration
            && owner.runtimeGeneration == runtimeGeneration
            && selectedTab == ticket.tab
            && readGeneration == ticket.generation
    }

    @discardableResult
    public func reconcileLifecycle(sessionGeneration: UUID?, runtimeGeneration: UUID?) -> Bool {
        guard let owner else { return false }
        guard owner.sessionGeneration == sessionGeneration, owner.runtimeGeneration == runtimeGeneration else {
            invalidate()
            return false
        }
        return true
    }

    @discardableResult
    public func cancelRead(owner expectedOwner: TaskDetailRouteOwner) -> Bool {
        guard owner == expectedOwner else { return false }
        readGeneration = UUID()
        readEnabled = false
        return true
    }

    @discardableResult
    public func retryRead(owner expectedOwner: TaskDetailRouteOwner) -> Bool {
        guard owner == expectedOwner else { return false }
        readGeneration = UUID()
        readEnabled = true
        return true
    }

    @discardableResult
    public func close(owner expectedOwner: TaskDetailRouteOwner) -> Bool {
        guard owner == expectedOwner else { return false }
        invalidate()
        return true
    }

    public func invalidate() {
        owner = nil
        selectedTab = .sessions
        readGeneration = UUID()
        readEnabled = false
    }
}
