import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import NetworkPNTRMac

final class ChatMarkdownRenderingTests: XCTestCase {
    @MainActor func testGitHubMarkdownStructureRendersAndExternalImageTargetsAreRemoved() throws {
        let source = """
        # Assessment summary

        The **service** returned `200 OK`.

        | Check | Result |
        | --- | --- |
        | Headers | **present** |

        - [x] Review complete
        - ~~Unverified~~

        > Keep the response read-only.

        ```text
        GET /health
        ```

        ![private host](https://127.0.0.1/private.png)
        """

        let attributed = try IsolatedChatMarkdownParser().attributedString(for: source)
        let renderedText = String(attributed.characters)
        XCTAssertTrue(renderedText.contains("Assessment summary"))
        XCTAssertTrue(renderedText.contains("Headers"))
        XCTAssertTrue(renderedText.contains("Review complete"))
        XCTAssertTrue(renderedText.contains("private host"))
        XCTAssertFalse(attributed.runs.contains { $0.imageURL != nil })
        XCTAssertTrue(attributed.runs.contains {
            String(describing: $0.presentationIntent).contains("tableCell")
        })

        let host = NSHostingView(rootView: ChatMarkdownAnswer(markdown: source, isError: false))
        host.frame = NSRect(x: 0, y: 0, width: 720, height: 900)
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(host.window)
        XCTAssertTrue(host.fittingSize.width.isFinite)
        XCTAssertTrue(host.fittingSize.height.isFinite)
    }

    @MainActor func testErrorAnswerRemainsPlainText() {
        let source = "**not markdown**\nhttps://example.invalid"
        let host = NSHostingView(rootView: ChatMarkdownAnswer(markdown: source, isError: true))
        host.frame = NSRect(x: 0, y: 0, width: 500, height: 220)
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(host.window)
        XCTAssertTrue(host.fittingSize.width.isFinite)
    }
}
