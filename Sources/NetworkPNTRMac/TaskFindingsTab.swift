import NetworkPNTRCore
import SwiftUI

@MainActor struct TaskFindingsTab: View {
    let service: FindingService
    let owner: TaskDetailRouteOwner
    let routes: TaskDetailRouteState

    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("taskFindingsAscending") private var ascending = false
    @State private var rows: [FindingRecord]?
    @State private var readFailure: AppErrorMessage?
    @State private var writeUnconfirmed = false
    @State private var reload = UUID()
    @State private var pending: StatusChange?

    private struct StatusChange: Identifiable {
        let id = UUID()
        let row: FindingRecord
        let status: FindingStatus
    }

    private struct ReadKey: Equatable {
        let visible: Bool
        let generation: UUID
    }

    private var language: AppLanguage { .preferred(in: [locale.identifier]) }
    private var isCurrent: Bool { routes.owner == owner && routes.selectedTab == .findings }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(s(.taskDetailTabFindings)).font(.headline)
                Spacer()
                Button(s(.findingUITime), systemImage: ascending ? "arrow.up" : "arrow.down") { ascending.toggle() }
                Button(s(.findingUIRefresh), systemImage: "arrow.clockwise") { reload = UUID() }
                    .disabled(pending != nil)
            }
            if let readFailure { Text(readFailure.text(language: language)).foregroundStyle(.red) }
            if writeUnconfirmed { Text(s(.taskDetailFindingStatusUnconfirmed)).foregroundStyle(.orange) }
            if let rows {
                if rows.isEmpty {
                    ContentUnavailableView(s(.taskDetailFindingsEmpty), systemImage: "checklist")
                } else {
                    List(TaskFindingOrder.sorted(rows, ascending: ascending), id: \.identity) { row in
                        finding(row)
                    }
                    .listStyle(.plain)
                }
            } else if readFailure == nil {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: ReadKey(visible: scenePhase == .active, generation: reload)) {
            let visible = scenePhase == .active
            guard visible || rows == nil else { return }
            await read()
            while visible && isCurrent && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                await read()
            }
        }
        .task(id: pending?.id) {
            guard let pending, isCurrent else { return }
            await changeStatus(pending)
        }
    }

    private func finding(_ row: FindingRecord) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 6) {
                Text(s(.findingUIEvidence)).font(.caption.bold())
                Text(verbatim: row.evidence.isEmpty ? "—" : row.evidence)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                if !row.assets.isEmpty {
                    Text(verbatim: row.assets.map(\.label).joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack(spacing: 10) {
                Text(DashboardLabels.text(row.severity, domain: .severity, language: language))
                    .font(.caption.bold())
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: findingTitle(row)).font(.body.bold()).lineLimit(1)
                    Text(verbatim: row.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    if let source = row.sourceTaskId, row.inherited {
                        Text("\(s(.findingUIInherited)) · #\(source)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                statusControl(row)
                Text(verbatim: FindingPresentation.time(row.ts, language: language))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder private func statusControl(_ row: FindingRecord) -> some View {
        let label = FindingPresentation.status(row.status, language: language)
        if row.canMutate && row.taskId == owner.taskID {
            Menu(label) {
                ForEach(FindingStatus.allCases, id: \.rawValue) { status in
                    Button(FindingPresentation.status(status.rawValue, language: language)) {
                        guard pending == nil, isCurrent, !Task.isCancelled else { return }
                        writeUnconfirmed = false
                        pending = StatusChange(row: row, status: status)
                    }
                    .disabled(row.status == status.rawValue)
                }
            }
            .fixedSize()
            .disabled(pending != nil)
        } else {
            Text(verbatim: label).font(.caption)
        }
    }

    private func read() async {
        guard isCurrent, pending == nil, !Task.isCancelled else { return }
        let generation = reload
        do {
            let snapshot = try await service.forTask(id: owner.taskID)
            guard isCurrent, reload == generation, pending == nil, !Task.isCancelled else { return }
            rows = snapshot
            readFailure = nil
        } catch {
            guard isCurrent, reload == generation, pending == nil, !Task.isCancelled, !(error is CancellationError) else { return }
            readFailure = AppErrorMessage(error)
        }
    }

    private func changeStatus(_ change: StatusChange) async {
        guard change.row.canMutate, change.row.taskId == owner.taskID,
              rows?.contains(where: { $0.identity == change.row.identity && $0.findingId == change.row.findingId }) == true else {
            pending = nil
            return
        }
        do {
            _ = try await service.update(change.row, patch: FindingPatch(status: change.status))
        } catch {
            if !Task.isCancelled, isCurrent { writeUnconfirmed = true }
        }
        guard !Task.isCancelled, isCurrent, pending?.id == change.id else { return }
        pending = nil
        reload = UUID()
    }

    private func findingTitle(_ row: FindingRecord) -> String {
        if !ChatText.trim(row.name).isEmpty { return row.name }
        if !ChatText.trim(row.vulnclass).isEmpty { return row.vulnclass }
        return s(.taskUIUncategorized)
    }

    private func s(_ key: AppStringKey) -> String { AppStrings.text(key, language: language) }
}

enum TaskFindingOrder {
    static func sorted(_ rows: [FindingRecord], ascending: Bool) -> [FindingRecord] {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let standard = ISO8601DateFormatter()
        return rows.map { row in
            (row, fractional.date(from: row.ts) ?? standard.date(from: row.ts))
        }.sorted { lhs, rhs in
            if let left = lhs.1, let right = rhs.1, left != right {
                return ascending ? left < right : left > right
            }
            if (lhs.1 == nil) != (rhs.1 == nil) { return lhs.1 != nil }
            return lhs.0.id.compare(rhs.0.id, options: .numeric) == .orderedDescending
        }.map(\.0)
    }
}
