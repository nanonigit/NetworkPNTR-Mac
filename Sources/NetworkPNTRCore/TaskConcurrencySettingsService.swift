import Foundation

public struct TaskConcurrencySettings: Equatable, Sendable {
    public let enabled: Bool
    public let limit: Int

    public init(enabled: Bool, limit: Int) {
        self.enabled = enabled
        self.limit = limit
    }
}

public enum TaskConcurrencySettingsError: Error, Equatable, Sendable {
    case invalidLimit
}

/// Reads and writes only the task concurrency projection of the global settings API.
@MainActor public struct TaskConcurrencySettingsService {
    private let client: any BackendJSONTransport

    public init(client: any BackendJSONTransport) { self.client = client }

    public func load() async throws -> TaskConcurrencySettings {
        try decode(try await request(method: "GET", body: nil))
    }

    public func save(_ settings: TaskConcurrencySettings) async throws -> TaskConcurrencySettings {
        guard settings.limit >= 1 else { throw TaskConcurrencySettingsError.invalidLimit }
        struct Patch: Encodable {
            let taskConcurrencyEnabled: Bool
            let taskConcurrencyLimit: Int
        }
        let body = try BackendJSONCoding.encode(Patch(
            taskConcurrencyEnabled: settings.enabled,
            taskConcurrencyLimit: settings.limit
        ))
        let saved = try decode(try await request(method: "PUT", body: body))
        guard saved == settings else { throw BackendAPIError.invalidResponse }
        return saved
    }

    private struct Reply: Decodable {
        let taskConcurrencyEnabled: Bool
        let taskConcurrencyLimit: Int
    }

    private func decode(_ data: Data) throws -> TaskConcurrencySettings {
        let reply = try BackendJSONCoding.decode(Reply.self, from: data)
        guard reply.taskConcurrencyLimit >= 1 else { throw BackendAPIError.invalidResponse }
        return TaskConcurrencySettings(enabled: reply.taskConcurrencyEnabled, limit: reply.taskConcurrencyLimit)
    }

    private func request(method: String, body: Data?) async throws -> Data {
        try Task.checkCancellation()
        let response = try await client.send(method: method, path: "/api/settings", body: body, bearer: nil)
        try Task.checkCancellation()
        guard response.status == 200 else { throw BackendAPIError.status(response.status) }
        guard response.body.count <= 4 * 1024 * 1024 else { throw BackendAPIError.invalidResponse }
        return response.body
    }
}
