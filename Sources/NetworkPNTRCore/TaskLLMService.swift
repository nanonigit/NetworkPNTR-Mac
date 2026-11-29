import Foundation

public enum TaskLLMChainInputError: Error, Equatable, Sendable {
    case invalidProfileChain
    case invalidActiveProfile
}

public struct TaskLLMProfileSwitchEvent: Equatable, Sendable {
    public let sequence: Int64
    public let summary: String

    public init(sequence: Int64, summary: String) {
        self.sequence = sequence
        self.summary = summary
    }
}

public struct TaskLLMChainResult: Equatable, Sendable {
    public let taskID: String
    public let profileIDs: [Int64]
    public let activeProfileID: Int64?
    public let failoverState: String
    public let reopenedIntents: Int64
    public let switchEvent: TaskLLMProfileSwitchEvent?

    public init(taskID: String, profileIDs: [Int64], activeProfileID: Int64?, failoverState: String,
                reopenedIntents: Int64, switchEvent: TaskLLMProfileSwitchEvent?) {
        self.taskID = taskID
        self.profileIDs = profileIDs
        self.activeProfileID = activeProfileID
        self.failoverState = failoverState
        self.reopenedIntents = reopenedIntents
        self.switchEvent = switchEvent
    }
}

/// Performs the single pinned task-model-chain mutation. It never retries a write.
@MainActor public final class TaskLLMService {
    private let client: any BackendJSONTransport
    private static let maximumJSONBytes = 4 * 1024 * 1024

    public init(client: any BackendJSONTransport) { self.client = client }

    public func update(taskID rawTaskID: String, profileIDs: [Int64], activeProfileID: Int64?) async throws -> TaskLLMChainResult {
        let taskID = try TaskWire.canonicalID(rawTaskID)
        guard profileIDs.allSatisfy({ $0 > 0 }) else {
            throw TaskLLMChainInputError.invalidProfileChain
        }
        if let activeProfileID, !profileIDs.contains(activeProfileID) {
            throw TaskLLMChainInputError.invalidActiveProfile
        }

        let emptyBody = try BackendJSONCoding.encode(Patch(profileIDs: [], activeProfileID: activeProfileID))
        var estimatedBodySize = emptyBody.count
        for id in profileIDs {
            let (nextSize, overflow) = estimatedBodySize.addingReportingOverflow(String(id).utf8.count)
            guard !overflow else { throw BackendAPIError.invalidResponse }
            estimatedBodySize = nextSize
        }
        if profileIDs.count > 1 {
            let (nextSize, overflow) = estimatedBodySize.addingReportingOverflow(profileIDs.count - 1)
            guard !overflow else { throw BackendAPIError.invalidResponse }
            estimatedBodySize = nextSize
        }
        guard estimatedBodySize <= Self.maximumJSONBytes else { throw BackendAPIError.invalidResponse }
        guard Set(profileIDs).count == profileIDs.count else { throw TaskLLMChainInputError.invalidProfileChain }

        let body = try BackendJSONCoding.encode(Patch(profileIDs: profileIDs, activeProfileID: activeProfileID))
        guard body.count <= Self.maximumJSONBytes else { throw BackendAPIError.invalidResponse }
        try Task.checkCancellation()
        let response = try await client.send(method: "PUT", path: "/api/tasks/\(taskID)/llm", body: body, bearer: nil)
        // A transport may return a response after its caller has been cancelled.
        try Task.checkCancellation()
        guard response.status == 200, response.body.count <= Self.maximumJSONBytes else {
            throw response.status == 200 ? BackendAPIError.invalidResponse : BackendAPIError.status(response.status)
        }

        let reply = try BackendJSONCoding.decode(Reply.self, from: response.body)
        try TaskWire.validateID(reply.id)
        let expectedActive = activeProfileID ?? profileIDs.first
        guard reply.id == taskID,
              reply.profileIDs == profileIDs,
              reply.activeProfileID == expectedActive,
              !reply.failoverState.isEmpty,
              reply.failoverState.utf8.count <= 128,
              !reply.failoverState.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              reply.reopenedIntents >= 0,
              reply.switchEvent.map(Self.isValid) ?? true else {
            throw BackendAPIError.invalidResponse
        }

        return TaskLLMChainResult(
            taskID: reply.id,
            profileIDs: reply.profileIDs,
            activeProfileID: reply.activeProfileID,
            failoverState: reply.failoverState,
            reopenedIntents: reply.reopenedIntents,
            switchEvent: reply.switchEvent.map { .init(sequence: $0.seq, summary: $0.summary) }
        )
    }

    private static func isValid(_ event: SwitchEventReply) -> Bool {
        event.seq > 0 && event.summary.utf8.count <= 16 * 1024
    }

    private struct Patch: Encodable {
        let profileIDs: [Int64]
        let activeProfileID: Int64?

        private enum CodingKeys: String, CodingKey { case llmProfileIds, activeLlmProfileId }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(profileIDs, forKey: .llmProfileIds)
            // encode(_:forKey:) intentionally writes JSON null for nil.
            try container.encode(activeProfileID, forKey: .activeLlmProfileId)
        }
    }

    private struct SwitchEventReply: Decodable {
        let seq: Int64
        let summary: String
    }

    private struct Reply: Decodable {
        let id: String
        let profileIDs: [Int64]
        let activeProfileID: Int64?
        let failoverState: String
        let reopenedIntents: Int64
        let switchEvent: SwitchEventReply?

        private enum CodingKeys: String, CodingKey {
            case id, llmProfileIds, activeLlmProfileId, llmFailoverState, reopenedIntents, switchEvent
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            profileIDs = try container.decode([Int64].self, forKey: .llmProfileIds)
            guard container.contains(.activeLlmProfileId) else { throw BackendAPIError.invalidResponse }
            activeProfileID = try container.decodeIfPresent(Int64.self, forKey: .activeLlmProfileId)
            failoverState = try container.decode(String.self, forKey: .llmFailoverState)
            reopenedIntents = try container.decode(Int64.self, forKey: .reopenedIntents)
            switchEvent = try container.decodeIfPresent(SwitchEventReply.self, forKey: .switchEvent)
        }
    }
}
