import AppKit

@MainActor enum FindingReportClipboard {
    @discardableResult
    static func copy(_ report: String, to pasteboard: NSPasteboard = .general) -> Bool {
        guard !report.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.setString(report, forType: .string)
    }
}
