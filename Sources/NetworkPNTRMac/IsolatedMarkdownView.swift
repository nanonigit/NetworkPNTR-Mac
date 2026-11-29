import SwiftUI
import Textual

/// Renders untrusted Markdown without loading remote images or opening non-web URLs.
@MainActor struct IsolatedMarkdownParser: MarkupParser {
    func attributedString(for input: String) throws -> AttributedString {
        var content = try AttributedStringMarkdownParser.markdown().attributedString(for: input)
        for range in content.runs.map(\.range) where content[range].imageURL != nil {
            content[range].imageURL = nil
        }
        return content
    }
}

struct IsolatedMarkdownView: View {
    let markdown: String

    var body: some View {
        StructuredText(markdown, parser: IsolatedMarkdownParser())
            .textual.structuredTextStyle(.gitHub)
            .textual.textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { url in
                ["http", "https"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
            })
    }
}
