import Foundation

/// Reads the pinned task report as raw UTF-8 Markdown without retaining server error bodies.
@MainActor public final class TaskReportService {
    private let client: any BackendJSONTransport
    private static let maximumReportBytes = 4 * 1024 * 1024

    public init(client: any BackendJSONTransport) { self.client = client }

    public func load(taskID rawTaskID: String) async throws -> String {
        let taskID = try TaskWire.canonicalID(rawTaskID)
        try Task.checkCancellation()
        let response = try await client.send(
            method: "GET",
            path: "/api/report?task=\(taskID)",
            body: nil,
            bearer: nil
        )
        try Task.checkCancellation()
        guard response.status == 200, response.body.count <= Self.maximumReportBytes,
              let text = String(data: response.body, encoding: .utf8) else {
            if !(200..<300).contains(response.status) { throw BackendAPIError.status(response.status) }
            throw BackendAPIError.invalidResponse
        }
        return text
    }
}
