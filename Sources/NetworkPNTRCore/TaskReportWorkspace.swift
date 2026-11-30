import Foundation
import Observation

/// Owns the report tab's read state and commits only responses for its current route ticket.
@MainActor @Observable public final class TaskReportWorkspace {
    public private(set) var report: String?
    public private(set) var hasLoaded = false
    public private(set) var hasFailed = false
    public private(set) var isLoading = false

    @ObservationIgnored private let service: TaskReportService
    @ObservationIgnored private let routes: TaskDetailRouteState
    @ObservationIgnored private var activeTicket: TaskDetailReadTicket?

    public init(service: TaskReportService, routes: TaskDetailRouteState) {
        self.service = service
        self.routes = routes
    }

    public func load(
        owner: TaskDetailRouteOwner,
        sessionGeneration: UUID,
        runtimeGeneration: UUID
    ) async {
        guard let ticket = routes.captureRead(for: owner), ticket.tab == .report else { return }
        activeTicket = ticket
        isLoading = true
        report = nil
        hasLoaded = false
        hasFailed = false

        defer {
            if activeTicket == ticket {
                activeTicket = nil
                isLoading = false
            }
        }

        do {
            let loaded = try await service.load(taskID: owner.taskID)
            guard !Task.isCancelled,
                  routes.accepts(ticket, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) else { return }
            report = loaded
            hasLoaded = true
        } catch {
            guard !(error is CancellationError), !Task.isCancelled,
                  routes.accepts(ticket, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) else { return }
            hasLoaded = true
            hasFailed = true
        }
    }

    /// Prepares a new generation; the view's task observes it and performs exactly one retry.
    @discardableResult
    public func prepareRetry(owner: TaskDetailRouteOwner) -> Bool {
        guard routes.retryRead(owner: owner) else { return false }
        activeTicket = nil
        isLoading = false
        report = nil
        hasLoaded = false
        hasFailed = false
        return true
    }
}
