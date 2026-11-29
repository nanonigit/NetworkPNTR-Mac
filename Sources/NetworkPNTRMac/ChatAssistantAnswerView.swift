import NetworkPNTRCore
import SwiftUI
import Textual

/// Parses the same full Markdown structure as the browser while keeping rendering offline.
@MainActor struct IsolatedChatMarkdownParser: MarkupParser {
    func attributedString(for input: String) throws -> AttributedString {
        var content = try AttributedStringMarkdownParser.markdown().attributedString(for: input)
        for range in content.runs.map(\.range) where content[range].imageURL != nil {
            // Answer text is untrusted. Do not let a rendered image initiate host network traffic.
            content[range].imageURL = nil
        }
        return content
    }
}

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
            StructuredText(markdown, parser: IsolatedChatMarkdownParser())
                .textual.structuredTextStyle(.gitHub)
                .textual.textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
