import Foundation
import NetworkPNTRCore
import SwiftUI

enum GuestLogListPresentation: Equatable {
    case loading
    case empty
    case populated

    static func select(hasLoaded: Bool, hasFailure: Bool, rowCount: Int) -> Self {
        guard rowCount == 0 else { return .populated }
        return !hasLoaded && !hasFailure ? .loading : .empty
    }
}

struct LogTailFollowingState {
    private(set) var followsLatest = true
    private var userIsScrolling = false

    mutating func scrollPhaseChanged(to phase: ScrollPhase, isAtLatest: Bool) {
        switch phase {
        case .interacting, .decelerating:
            userIsScrolling = true
            followsLatest = isAtLatest
        case .idle where userIsScrolling:
            userIsScrolling = false
            followsLatest = isAtLatest
        default:
            break
        }
    }

    mutating func geometryChanged(isAtLatest: Bool) {
        if userIsScrolling { followsLatest = isAtLatest }
    }

    mutating func resetToLatest() {
        userIsScrolling = false
        followsLatest = true
    }
}

@MainActor struct GuestLogsView: View {
    private enum FilterFocus: Hashable { case keyword, clear }
    private static let emptyStateAnchor = "guest-logs-empty-state"

    @Environment(\.locale) private var locale
    private let streamLogs: (Int64, @escaping GuestLogBatchReceiver) async throws -> Void
    @State private var store: GuestLogStore
    @State private var keyword = ""
    @FocusState private var filterFocus: FilterFocus?
    @State private var level: GuestLogLevel?
    @State private var historyRequest: UUID?
    @State private var visibleRow: GuestLogEntry.ID?
    @State private var historyAnchor: GuestLogEntry.ID?
    @State private var tailFollowing = LogTailFollowingState()

    init(session: AuthenticationSession) {
        self.init(store: GuestLogStore(service: GuestLogService(client: AuthenticatedBackendClient(session: session))),
            streamLogs: { since, receive in try await session.streamLogs(since: since, receive: receive) }
        )
    }

    init(service: GuestLogService,
         streamLogs: @escaping (Int64, @escaping GuestLogBatchReceiver) async throws -> Void) {
        self.init(store: GuestLogStore(service: service), streamLogs: streamLogs)
    }

    init(store: GuestLogStore,
         streamLogs: @escaping (Int64, @escaping GuestLogBatchReceiver) async throws -> Void) {
        self.streamLogs = streamLogs
        _store = State(initialValue: store)
    }

    var body: some View {
        let rows = store.filtered(keyword: keyword, level: level)
        VStack(alignment: .leading, spacing: 12) {
            Text(s(.logs)).font(.largeTitle.bold())
            HStack {
                TextField(s(.logsSearch), text: $keyword).focused($filterFocus, equals: .keyword)
                Picker(s(.logsLevel), selection: $level) {
                    Text(s(.logsAll)).tag(nil as GuestLogLevel?)
                    ForEach(GuestLogLevel.allCases, id: \.self) { value in
                        Text(levelLabel(value)).tag(Optional(value))
                    }
                }.fixedSize()
                Button(s(store.paused ? .logsResume : .logsPause)) { store.paused.toggle() }
                Button(s(.logsClear)) {
                    if filterFocus == .clear { filterFocus = .keyword }
                    store.clear()
                    visibleRow = nil
                    historyAnchor = nil
                    tailFollowing.resetToLatest()
                }
                .focused($filterFocus, equals: .clear)
                .disabled(store.rows.isEmpty && !store.liveHistoryGap)
            }
            HStack {
                Text(count(.logsTotalCount, store.rows.count))
                Text(count(.logsWarningCount, store.rows.count(where: { $0.level == "warn" })))
                Text(count(.logsErrorCount, store.rows.count(where: { $0.level == "error" })))
            }.font(.caption).foregroundStyle(.secondary).monospacedDigit()
            if store.liveHistoryGap {
                Label(s(.logsGap), systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
            }
            if let failure = store.recentFailure { error(failure) }
            if let failure = store.historyFailure { error(failure) }
            logContent(rows)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationTitle(s(.logs))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .task {
            await store.follow(streamLogs)
        }
        .task(id: historyRequest) {
            guard historyRequest != nil else { return }
            await store.loadOlder()
            if let anchor = historyAnchor { visibleRow = anchor }
            historyAnchor = nil
        }
    }

    @ViewBuilder private func logContent(_ rows: [GuestLogEntry]) -> some View {
        switch GuestLogListPresentation.select(
            hasLoaded: store.hasLoaded,
            hasFailure: store.recentFailure != nil,
            rowCount: rows.count
        ) {
        case .empty:
            emptyLogState
        case .loading, .populated:
            logList(rows)
        }
    }

    private var emptyLogState: some View {
        VStack(alignment: .center, spacing: 8) {
            if store.canLoadOlder { loadOlderButton.frame(maxWidth: .infinity, alignment: .center) }
            Text(s(.logsEmpty))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.vertical, 40)
                .accessibilityIdentifier(Self.emptyStateAnchor)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
    }

    private func logList(_ rows: [GuestLogEntry]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if store.canLoadOlder { loadOlderButton }
                    if !store.hasLoaded && store.recentFailure == nil {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    }
                    ForEach(rows) { entry in logRow(entry).id(entry.id) }
                }
                .scrollTargetLayout()
                .padding(12)
            }
            .scrollPosition(id: $visibleRow, anchor: .top)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                isAtLatest(geometry)
            } action: { _, value in
                tailFollowing.geometryChanged(isAtLatest: value)
            }
            .onScrollPhaseChange { _, phase, context in
                tailFollowing.scrollPhaseChanged(to: phase, isAtLatest: isAtLatest(context.geometry))
            }
            .onAppear {
                guard let latest = rows.last, tailFollowing.followsLatest, !store.paused else { return }
                proxy.scrollTo(latest.id, anchor: .bottom)
            }
            .onChange(of: rows.last?.id) { _, latest in
                guard let latest, tailFollowing.followsLatest, !store.paused else { return }
                proxy.scrollTo(latest, anchor: .bottom)
            }
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var loadOlderButton: some View {
        Button(s(.logsOlder)) {
            historyAnchor = visibleRow
            historyRequest = UUID()
        }
        .disabled(store.isLoadingHistory || store.isRefreshing)
    }

    private func isAtLatest(_ geometry: ScrollGeometry) -> Bool {
        geometry.contentOffset.y + geometry.containerSize.height >= geometry.contentSize.height - 40
    }

    private func logRow(_ entry: GuestLogEntry) -> some View {
        let severity = GuestLogLevel(rawValue: entry.level)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let date = try? Date.ISO8601FormatStyle().parse(entry.ts) {
                Text(date, format: .dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute().second())
                    .foregroundStyle(.secondary).fixedSize()
            }
            Text(verbatim: severity.map(levelLabel) ?? entry.level).fixedSize()
                .foregroundStyle(severity == .error ? .red : severity == .warning ? .orange : .secondary)
            if !entry.tag.isEmpty {
                Text(verbatim: entry.tag).foregroundStyle(.secondary)
            }
            Text(verbatim: entry.message)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(.caption, design: .monospaced))
        .textSelection(.enabled)
    }

    private func error(_ failure: AppErrorMessage) -> some View {
        Label(failure.text(language: language), systemImage: "exclamationmark.triangle").foregroundStyle(.red)
    }

    private var language: AppLanguage { .preferred(in: [locale.identifier]) }
    private func s(_ key: AppStringKey) -> String { AppStrings.text(key, language: language) }

    private func count(_ key: AppStringKey, _ value: Int) -> String {
        AppStrings.formatted(key, language: language, values: ["count": value.formatted(.number.locale(locale))])
    }

    private func levelLabel(_ level: GuestLogLevel) -> String {
        switch level {
        case .info: s(.logsInfo)
        case .warning: s(.logsWarning)
        case .error: s(.logsError)
        }
    }
}
