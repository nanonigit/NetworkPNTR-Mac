import Foundation
import Observation

public struct TaskLLMChainDraft: Equatable, Sendable {
    public private(set) var profileIDs: [Int64]
    public private(set) var activeProfileID: Int64?

    public init(profileIDs: [Int64] = [], activeProfileID: Int64? = nil) {
        self.profileIDs = profileIDs
        self.activeProfileID = activeProfileID
    }

    public var isValid: Bool {
        profileIDs.allSatisfy { $0 > 0 }
            && Set(profileIDs).count == profileIDs.count
            && (activeProfileID.map(profileIDs.contains) ?? true)
    }

    @discardableResult public mutating func add(_ id: Int64) -> Bool {
        guard id > 0, !profileIDs.contains(id) else { return false }
        profileIDs.append(id)
        if activeProfileID == nil { activeProfileID = id }
        return true
    }

    @discardableResult public mutating func remove(_ id: Int64) -> Bool {
        guard profileIDs.contains(id) else { return false }
        profileIDs.removeAll { $0 == id }
        if activeProfileID == id { activeProfileID = profileIDs.first }
        return true
    }

    @discardableResult public mutating func move(_ id: Int64, offset: Int) -> Bool {
        guard offset == -1 || offset == 1,
              let index = profileIDs.firstIndex(of: id) else { return false }
        let target = index + offset
        guard profileIDs.indices.contains(target) else { return false }
        profileIDs.swapAt(index, target)
        return true
    }

    @discardableResult public mutating func selectActive(_ id: Int64) -> Bool {
        guard profileIDs.contains(id) else { return false }
        activeProfileID = id
        return true
    }
}

/// Owns the task LLM profile catalog and editor state for one authenticated detail route.
@MainActor @Observable public final class TaskLLMControlWorkspace {
    public private(set) var profiles: [LLMProfile] = []
    public private(set) var profilesLoaded = false
    public private(set) var isLoadingProfiles = false
    public private(set) var profileLoadFailure: AppErrorMessage?
    public private(set) var draft = TaskLLMChainDraft()
    public private(set) var isChainExhausted = false
    public private(set) var isSaving = false
    public private(set) var savedResult: TaskLLMChainResult?
    public private(set) var saveFailure: AppErrorMessage?

    @ObservationIgnored private let profileService: LLMService
    @ObservationIgnored private let chainService: TaskLLMService
    @ObservationIgnored private let routes: TaskDetailRouteState
    @ObservationIgnored private var profileTicket = UUID()
    @ObservationIgnored private var saveTicket = UUID()

    public init(profileService: LLMService, chainService: TaskLLMService, routes: TaskDetailRouteState) {
        self.profileService = profileService
        self.chainService = chainService
        self.routes = routes
    }

    public func loadProfiles(
        owner: TaskDetailRouteOwner,
        sessionGeneration: UUID,
        runtimeGeneration: UUID
    ) async {
        guard routes.owns(owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration),
              !profilesLoaded, !isLoadingProfiles else { return }
        let ticket = UUID()
        profileTicket = ticket
        isLoadingProfiles = true
        profileLoadFailure = nil
        defer {
            if profileTicket == ticket { isLoadingProfiles = false }
        }

        do {
            let loaded = try await profileService.profiles()
            guard profileTicket == ticket, !Task.isCancelled,
                  routes.owns(owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) else { return }
            profiles = loaded
            profilesLoaded = true
        } catch {
            guard profileTicket == ticket, !Task.isCancelled,
                  routes.owns(owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) else { return }
            profileLoadFailure = AppErrorMessage(error)
        }
    }

    public func beginEditing(
        profileIDs: [Int64],
        legacyProfileID: Int64?,
        activeProfileID: Int64?,
        failoverState: String
    ) {
        var ids = profileIDs
        if ids.isEmpty, let legacyProfileID { ids = [legacyProfileID] }
        let effectiveActive = activeProfileID.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
        draft = TaskLLMChainDraft(profileIDs: ids, activeProfileID: effectiveActive)
        isChainExhausted = failoverState == "chain_exhausted"
        savedResult = nil
        saveFailure = nil
    }

    @discardableResult public func addProfile(_ id: Int64) -> Bool {
        var next = draft
        let changed = next.add(id)
        if changed { draft = next; saveFailure = nil }
        return changed
    }

    @discardableResult public func removeProfile(_ id: Int64) -> Bool {
        var next = draft
        let changed = next.remove(id)
        if changed { draft = next; saveFailure = nil }
        return changed
    }

    @discardableResult public func moveProfile(_ id: Int64, offset: Int) -> Bool {
        var next = draft
        let changed = next.move(id, offset: offset)
        if changed { draft = next; saveFailure = nil }
        return changed
    }

    @discardableResult public func selectActiveProfile(_ id: Int64) -> Bool {
        var next = draft
        let changed = next.selectActive(id)
        if changed { draft = next; saveFailure = nil }
        return changed
    }

    @discardableResult public func save(
        owner: TaskDetailRouteOwner,
        sessionGeneration: UUID,
        runtimeGeneration: UUID
    ) async -> Bool {
        guard !isSaving, draft.isValid,
              routes.owns(owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) else { return false }
        let ticket = UUID()
        saveTicket = ticket
        let captured = draft
        isSaving = true
        savedResult = nil
        saveFailure = nil
        defer {
            if saveTicket == ticket { isSaving = false }
        }

        do {
            let result = try await chainService.update(
                taskID: owner.taskID,
                profileIDs: captured.profileIDs,
                activeProfileID: captured.activeProfileID
            )
            guard saveTicket == ticket, !Task.isCancelled,
                  routes.owns(owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) else { return false }
            draft = TaskLLMChainDraft(profileIDs: result.profileIDs, activeProfileID: result.activeProfileID)
            isChainExhausted = result.failoverState == "chain_exhausted"
            savedResult = result
            return true
        } catch {
            guard saveTicket == ticket, !Task.isCancelled,
                  routes.owns(owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) else { return false }
            saveFailure = AppErrorMessage(error)
            return false
        }
    }
}
