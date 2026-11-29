import Foundation
import NetworkPNTRCore
import Observation

enum TaskConcurrencySettingsFailurePhase: Equatable {
    case loading
    case saving
}

@MainActor @Observable final class TaskConcurrencySettingsWorkspace {
    @ObservationIgnored private let service: TaskConcurrencySettingsService

    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var isSaving = false
    private(set) var failurePhase: TaskConcurrencySettingsFailurePhase?
    private(set) var enabled = false
    private(set) var limitDraft = "5"
    @ObservationIgnored private var lastValidLimit = 5

    init(service: TaskConcurrencySettingsService) { self.service = service }

    private var parsedLimit: Int? {
        guard !limitDraft.isEmpty, limitDraft.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(limitDraft), value >= 1 else { return nil }
        return value
    }

    var hasValidationError: Bool { enabled && parsedLimit == nil }

    var canSave: Bool {
        hasLoaded && !isLoading && !isSaving && parsedLimit != nil
    }

    func setEnabled(_ value: Bool) {
        if !value, parsedLimit == nil { limitDraft = String(lastValidLimit) }
        enabled = value
    }

    func setLimitDraft(_ value: String) {
        limitDraft = value
        if let limit = parsedLimit { lastValidLimit = limit }
    }

    func load() async {
        guard !isLoading, !isSaving else { return }
        isLoading = true
        hasLoaded = false
        failurePhase = nil
        defer { isLoading = false }
        do {
            let settings = try await service.load()
            try Task.checkCancellation()
            enabled = settings.enabled
            setLimitDraft(String(settings.limit))
            hasLoaded = true
        } catch is CancellationError {
            return
        } catch {
            failurePhase = .loading
        }
    }

    func save() async -> TaskConcurrencySettings? {
        guard canSave, let limit = parsedLimit else { return nil }
        isSaving = true
        failurePhase = nil
        defer { isSaving = false }
        do {
            let saved = try await service.save(TaskConcurrencySettings(enabled: enabled, limit: limit))
            try Task.checkCancellation()
            return saved
        } catch {
            hasLoaded = false
            failurePhase = .saving
            return nil
        }
    }
}
