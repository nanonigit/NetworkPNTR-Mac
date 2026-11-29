import Foundation

public enum TaskListPageToken: Equatable, Sendable {
    case page(Int)
    case ellipsis(Int)
}

/// Client-side task-list pagination matching the pinned browser table.
public struct TaskListPagination: Equatable, Sendable {
    public static let pageSizes = [10, 20, 50]
    public static let defaultPageSize = 20

    public let page: Int
    public let pageSize: Int
    public let totalCount: Int

    public init(page: Int, pageSize: Int, totalCount: Int) {
        let safeTotal = max(0, totalCount)
        let safePageSize = Self.pageSizes.contains(pageSize) ? pageSize : Self.defaultPageSize
        let pages = max(1, (safeTotal - 1) / safePageSize + 1)
        self.page = min(max(1, page), pages)
        self.pageSize = safePageSize
        self.totalCount = safeTotal
    }

    public var totalPages: Int { max(1, (totalCount - 1) / pageSize + 1) }

    public var range: ClosedRange<Int>? {
        guard totalCount > 0 else { return nil }
        let first = (page - 1) * pageSize + 1
        let count = min(pageSize, totalCount - first + 1)
        return first...(first + count - 1)
    }

    public var hasPrevious: Bool { page > 1 }
    public var hasNext: Bool { page < totalPages }

    public var pageTokens: [TaskListPageToken] {
        guard totalPages > 1 else { return [] }
        if totalPages <= 7 { return (1...totalPages).map(TaskListPageToken.page) }
        var tokens: [TaskListPageToken] = [.page(1)]
        var ellipsisIndex = 0
        if page > 3 {
            tokens.append(.ellipsis(ellipsisIndex))
            ellipsisIndex += 1
        }
        for number in max(2, page - 1)...min(totalPages - 1, page + 1) { tokens.append(.page(number)) }
        if page < totalPages - 2 { tokens.append(.ellipsis(ellipsisIndex)) }
        tokens.append(.page(totalPages))
        return tokens
    }

    public func slice<Row>(_ rows: [Row]) -> [Row] {
        let start = (page - 1) * pageSize
        guard start < rows.count else { return [] }
        let end = start + min(pageSize, rows.count - start)
        return Array(rows[start..<end])
    }
}
