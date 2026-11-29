import NetworkPNTRCore
import SwiftUI

struct ChatAssistantAnswerView: View {
    let workspace: ChatWorkspace
    let conversationID: Int64
    let activity: ChatActivity
    @State private var model: ChatAssistantAnswerStore

    private var loadKey: ChatAssistantAnswerKey {
        ChatAssistantAnswerKey(conversationID: conversationID, activity: activity)
    }

    init(workspace: ChatWorkspace, conversationID: Int64, activity: ChatActivity) {
        self.workspace = workspace
        self.conversationID = conversationID
        self.activity = activity
        _model = State(initialValue: ChatAssistantAnswerStore(summary: activity.summary, detail: activity.detail))
    }

    var body: some View {
        ChatMarkdownAnswer(markdown: model.answer, isError: activity.isError == true)
            .padding(12)
            .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            .task(id: loadKey) {
                await model.load(conversationID: conversationID, activity: activity, detail: workspace.detail)
            }
            .onDisappear { model.stop() }
            .accessibilityIdentifier("chat-answer-\(conversationID)-\(activity.seq)")
    }
}

struct ChatMarkdownAnswer: View {
    let markdown: String
    let isError: Bool

    @ViewBuilder var body: some View {
        if isError {
            Text(markdown)
                .foregroundStyle(.red)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            IsolatedMarkdownView(markdown: markdown)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
