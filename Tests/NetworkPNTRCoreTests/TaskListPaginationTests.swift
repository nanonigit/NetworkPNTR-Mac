import XCTest
@testable import NetworkPNTRCore

final class TaskListPaginationTests: XCTestCase {
    func testBrowserPageSizesAndDefaultWindow() {
        XCTAssertEqual(TaskListPagination.pageSizes, [10, 20, 50])
        XCTAssertEqual(TaskListPagination.defaultPageSize, 20)

        let window = TaskListPagination(page: 1, pageSize: TaskListPagination.defaultPageSize, totalCount: 45)
        XCTAssertEqual(window.page, 1)
        XCTAssertEqual(window.pageSize, 20)
        XCTAssertEqual(window.totalCount, 45)
        XCTAssertEqual(window.totalPages, 3)
        XCTAssertEqual(window.range, 1...20)
        XCTAssertFalse(window.hasPrevious)
        XCTAssertTrue(window.hasNext)
        XCTAssertEqual(window.pageTokens, [.page(1), .page(2), .page(3)])
    }

    func testClampsInvalidPageSizePageAndNegativeTotal() {
        let invalidSize = TaskListPagination(page: 4, pageSize: 17, totalCount: 45)
        XCTAssertEqual(invalidSize.pageSize, 20)
        XCTAssertEqual(invalidSize.page, 3)
        XCTAssertEqual(invalidSize.range, 41...45)
        XCTAssertTrue(invalidSize.hasPrevious)
        XCTAssertFalse(invalidSize.hasNext)

        let negative = TaskListPagination(page: -3, pageSize: 0, totalCount: -9)
        XCTAssertEqual(negative.page, 1)
        XCTAssertEqual(negative.pageSize, 20)
        XCTAssertEqual(negative.totalCount, 0)
        XCTAssertEqual(negative.totalPages, 1)
        XCTAssertNil(negative.range)
        XCTAssertFalse(negative.hasPrevious)
        XCTAssertFalse(negative.hasNext)
        XCTAssertTrue(negative.pageTokens.isEmpty)
    }

    func testPageTokensMatchBrowserWindowsAtFirstMiddleAndLastPage() {
        let first = TaskListPagination(page: 1, pageSize: 10, totalCount: 200)
        XCTAssertEqual(first.pageTokens, [.page(1), .page(2), .page(3), .ellipsis(0), .page(20)])

        let middle = TaskListPagination(page: 10, pageSize: 10, totalCount: 200)
        XCTAssertEqual(middle.pageTokens, [.page(1), .ellipsis(0), .page(9), .page(10), .page(11), .ellipsis(1), .page(20)])

        let last = TaskListPagination(page: 20, pageSize: 10, totalCount: 200)
        XCTAssertEqual(last.pageTokens, [.page(1), .ellipsis(0), .page(19), .page(20)])
    }

    func testSliceUsesSafePageBoundsAndDoesNotMutateRows() {
        let rows = ["a", "b", "c", "d", "e"]
        let second = TaskListPagination(page: 2, pageSize: 2, totalCount: rows.count)
        XCTAssertEqual(second.slice(rows), ["c", "d"])
        XCTAssertEqual(rows, ["a", "b", "c", "d", "e"])

        let clamped = TaskListPagination(page: 99, pageSize: 2, totalCount: rows.count)
        XCTAssertEqual(clamped.slice(rows), ["e"])
        XCTAssertEqual(TaskListPagination(page: 1, pageSize: 20, totalCount: 0).slice([String]()), [])
    }
}
