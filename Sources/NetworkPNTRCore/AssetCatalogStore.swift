import Foundation
import Observation

@MainActor @Observable public final class AssetCatalogStore {
    public struct Query: Equatable, Sendable {
        public var type: AssetCatalogType?
        public var dsl = ""
        public var page: Int64 = 0
        public var size = 50

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.type == rhs.type && lhs.page == rhs.page && lhs.size == rhs.size
                && lhs.dsl.utf8.elementsEqual(rhs.dsl.utf8)
        }
    }

    public struct Deletion: Sendable {
        public let ids: [Int64]
        fileprivate let revision: UUID
    }

    public private(set) var query: Query
    public let taskID: String?
    public private(set) var isDeleting = false
    public private(set) var deletedCount: Int64?
    public private(set) var deletionUnconfirmed = false
    public let page = FindingReadState<AssetCatalogPage>()
    public let companies = FindingReadState<[AssetCatalogCompany]>()
    public let counts = FindingReadState<[String: Int64]>()
    @ObservationIgnored private let service: AssetCatalogService
    @ObservationIgnored private var deletionRevision = UUID()

    public init(service: AssetCatalogService) {
        self.service = service
        taskID = nil
        query = Query()
    }

    public init(service: AssetCatalogService, taskID: String) {
        self.service = service
        self.taskID = taskID
        query = Query(type: .rootDomain)
    }

    public var hasNext: Bool {
        guard !page.isStale, let total = page.value?.total, total > 0 else { return false }
        return query.page < (total - 1) / Int64(query.size)
    }

    public func select(_ type: AssetCatalogType?) {
        guard taskID == nil || type != nil else { return }
        update(.init(type: type, size: query.size))
    }

    public func search(_ expression: String) {
        var next = query
        next.dsl = ChatText.trim(expression)
        next.page = 0
        update(next)
    }

    public func setSize(_ size: Int) {
        guard AssetCatalogService.pageSizes.contains(size), query.size != size else { return }
        var next = query
        next.size = size
        next.page = 0
        update(next)
    }

    public func setPage(_ index: Int64) {
        guard index >= 0, index <= Int64.max / Int64(query.size) else { return }
        var next = query
        next.page = index
        update(next)
    }

    public func refreshPage(_ request: Query) async {
        guard request == query, let type = request.type, !isDeleting, !page.isLoading, !Task.isCancelled else { return }
        deletionRevision = UUID()
        guard await page.refresh({
            do {
                if let taskID {
                    return try await service.list(taskID: taskID, type: type, dsl: request.dsl, page: request.page, size: request.size)
                }
                return try await service.list(type: type, dsl: request.dsl, page: request.page, size: request.size)
            } catch BackendAPIError.status(400) where !request.dsl.isEmpty {
                throw AssetCatalogQueryError.invalidDSL
            }
        }), request == query, let total = page.value?.total else { return }
        let lastPage = total == 0 ? 0 : (total - 1) / Int64(request.size)
        if request.page > lastPage { setPage(lastPage) }
    }

    public var canDeleteAssets: Bool {
        taskID == nil && query.type != nil && page.value != nil && !page.isStale && !page.isLoading && !isDeleting
    }

    public func prepareDeletion(ids: [Int64]) -> Deletion? {
        guard canDeleteAssets, !ids.isEmpty, ids.allSatisfy({ $0 > 0 }), Set(ids).count == ids.count else { return nil }
        return Deletion(ids: ids, revision: deletionRevision)
    }

    public func deleteAssets(_ deletion: Deletion) async -> Bool {
        guard canDeleteAssets, deletion.revision == deletionRevision, !Task.isCancelled else { return false }
        deletionRevision = UUID()
        isDeleting = true
        deletedCount = nil
        deletionUnconfirmed = false
        defer { isDeleting = false }
        do {
            deletedCount = try await service.deleteAssets(ids: deletion.ids)
        } catch {
            deletionUnconfirmed = true
        }
        invalidateCatalog()
        return true
    }

    public func invalidateCatalog() {
        deletionRevision = UUID()
        page.invalidate(clear: true)
        companies.invalidate()
        counts.invalidate()
    }

    public func refreshCompanies() async {
        guard taskID == nil else { return }
        await companies.refresh { try await service.companies() }
    }

    public func refreshCounts() async {
        await counts.refresh {
            if let taskID { return try await service.counts(taskID: taskID) }
            return try await service.counts()
        }
    }

    private func update(_ next: Query) {
        guard next != query else { return }
        deletionRevision = UUID()
        page.invalidate(clear: true)
        query = next
    }
}
