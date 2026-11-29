import Foundation

public struct LogBurstFixture: Decodable, Sendable {
    public let firstSequence: Int64
    public let snapshotLastSequence: Int64
    public let recoveredLastSequence: Int64
    public let liveSequence: Int64
    public let timestamp: String
    public let levels: [String]
    public let tag: String
    public let textPrefix: String

    public var initialRange: ClosedRange<Int64> { firstSequence...snapshotLastSequence }
    public var recoveredRange: ClosedRange<Int64> { (snapshotLastSequence + 1)...recoveredLastSequence }

    public static func load() throws -> Self {
        guard let url = Bundle.module.url(forResource: "log-live-burst", withExtension: "json", subdirectory: "Fixtures") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    public func record(_ sequence: Int64) -> LogBurstRecord {
        precondition(sequence >= firstSequence && sequence <= liveSequence)
        let levelIndex = Int((sequence - firstSequence) % Int64(levels.count))
        return LogBurstRecord(
            seq: sequence,
            ts: timestamp,
            level: levels[levelIndex],
            tag: tag,
            text: textPrefix + String(sequence)
        )
    }

    public func records(_ range: ClosedRange<Int64>) -> [LogBurstRecord] {
        range.map(record)
    }
}

public struct LogBurstRecord: Codable, Equatable, Sendable {
    public let seq: Int64
    public let ts: String
    public let level: String
    public let tag: String
    public let text: String

    public init(seq: Int64, ts: String, level: String, tag: String, text: String) {
        self.seq = seq
        self.ts = ts
        self.level = level
        self.tag = tag
        self.text = text
    }
}
