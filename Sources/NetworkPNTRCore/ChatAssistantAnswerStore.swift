import Foundation
import Observation

/// Keeps a chat answer tied to the conversation and activity that requested it.
public struct ChatAssistantAnswerKey: Hashable, Sendable {
    private let conversationID: Int64
    private let sequence: Int64
    private let kind: String
    private let summary: Data
    private let inlineDetail: Data?

    public init(conversationID: Int64, activity: ChatActivity) {
        self.conversationID = conversationID
        sequence = activity.seq
        kind = activity.kind
        summary = Data(activity.summary.utf8)
        inlineDetail = activity.detail.flatMap { $0.isEmpty ? nil : Data($0.utf8) }
    }
}

/// Loads the full assistant answer when its transcript row is mounted.
/// A detail failure falls back to the list summary, matching the pinned browser.
@MainActor @Observable public final class ChatAssistantAnswerStore {
    public private(set) var answer: String
    public private(set) var isLoading = false

    @ObservationIgnored private var key: ChatAssistantAnswerKey?
    @ObservationIgnored private var loadedKey: ChatAssistantAnswerKey?
    @ObservationIgnored private var generation = UUID()

    public init(summary: String, detail: String? = nil) {
        answer = detail.flatMap { $0.isEmpty ? nil : $0 } ?? summary
    }

    public func load(
        conversationID: Int64,
        activity: ChatActivity,
        detail: @MainActor (Int64, Int64) async throws -> String
    ) async {
        guard !Task.isCancelled else { return }
        let next = ChatAssistantAnswerKey(conversationID: conversationID, activity: activity)
        let inline = activity.detail.flatMap { $0.isEmpty ? nil : $0 }
        if key != next {
            generation = UUID()
            isLoading = false
            key = next
            loadedKey = nil
            answer = inline ?? activity.summary
        }

        guard conversationID > 0, activity.seq > 0,
              activity.kind == "result" || activity.kind == "text" else { return }
        if let inline {
            answer = inline
            loadedKey = next
            isLoading = false
            return
        }
        guard loadedKey != next, !isLoading else { return }

        let ticket = UUID()
        generation = ticket
        isLoading = true
        defer { if generation == ticket { isLoading = false } }
        do {
            let full = try await detail(conversationID, activity.seq)
            guard generation == ticket, !Task.isCancelled else { return }
            answer = full.isEmpty ? activity.summary : full
            loadedKey = next
        } catch {
            guard generation == ticket, !Task.isCancelled, !(error is CancellationError) else { return }
            answer = activity.summary
            loadedKey = next
        }
    }

    public func stop() {
        generation = UUID()
        isLoading = false
    }
}
