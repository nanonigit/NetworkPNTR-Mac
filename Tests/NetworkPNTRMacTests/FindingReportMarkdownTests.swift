import AppKit
import XCTest
@testable import NetworkPNTRMac

final class FindingReportMarkdownTests: XCTestCase {
    @MainActor func testCopiesOriginalMarkdownVerbatim() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name(UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        let report = "# Finding: exposed service\n\n- **Severity:** High\n- Evidence: `HTTP 200`\n\n| Check | Result |\n| --- | --- |\n| Header | Missing |"

        XCTAssertTrue(FindingReportClipboard.copy(report, to: pasteboard))
        XCTAssertEqual(pasteboard.string(forType: .string), report)
    }

    @MainActor func testEmptyReportDoesNotClearExistingClipboardText() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name(UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("existing clipboard text", forType: .string)

        XCTAssertFalse(FindingReportClipboard.copy("", to: pasteboard))
        XCTAssertEqual(pasteboard.string(forType: .string), "existing clipboard text")
    }
}
