import AppKit
import NetworkPNTRCore
import SwiftUI

@MainActor struct TaskDetailWorkspaceView: View {
    let model: TaskScreenModel
    let routes: TaskDetailRouteState
    let owner: TaskDetailRouteOwner
    let reportService: TaskReportService
    let sessionGeneration: UUID?
    let runtimeGeneration: UUID?
    let onClose: () -> Void

    @Environment(\.locale) private var locale
    @State private var reportWorkspace: TaskReportWorkspace
    @State private var copyState: CopyState = .idle
    @State private var copyResetTask: Task<Void, Never>?

    private enum CopyState { case idle, copied, failed }

    init(
        model: TaskScreenModel,
        routes: TaskDetailRouteState,
        owner: TaskDetailRouteOwner,
        reportService: TaskReportService,
        sessionGeneration: UUID?,
        runtimeGeneration: UUID?,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.routes = routes
        self.owner = owner
        self.reportService = reportService
        self.sessionGeneration = sessionGeneration
        self.runtimeGeneration = runtimeGeneration
        self.onClose = onClose
        _reportWorkspace = State(initialValue: TaskReportWorkspace(service: reportService, routes: routes))
    }

    private var language: AppLanguage { .preferred(in: [locale.identifier]) }
    private func s(_ key: AppStringKey) -> String { AppStrings.text(key, language: language) }
    private var task: TaskRecord? {
        guard let task = model.store.detail.value, task.id == owner.taskID else { return nil }
        return task
    }
    private var title: String {
        if let task, !task.name.isEmpty { return task.name }
        if let task, !task.description.isEmpty { return task.description }
        return AppStrings.formatted(.taskUIUnnamed, language: language, values: ["id": owner.taskID])
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let task, !task.goal.isEmpty {
                Text(task.goal)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
            }
            tabPicker
            Divider()
            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(title)
        .task(id: routes.readGeneration) {
            guard routes.owner == owner,
                  routes.selectedTab == .report,
                  let sessionGeneration,
                  let runtimeGeneration else { return }
            await reportWorkspace.load(owner: owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration)
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(s(.taskUIDetailBack), systemImage: "arrow.left", action: onClose)
                .accessibilityIdentifier("task-detail-back")
            Text(title)
                .font(.headline)
                .lineLimit(1)
                .help(title)
            Text(owner.taskID)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Spacer(minLength: 8)
            if let task {
                Text(DashboardLabels.text(task.status, domain: .task, language: language))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if model.store.detail.isLoading {
                ProgressView().controlSize(.small).accessibilityLabel(s(.taskUILoading))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var tabPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(TaskDetailTab.allCases) { tab in
                    tabButton(tab)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 9)
        }
        .scrollIndicators(.hidden)
    }

    private func tabButton(_ tab: TaskDetailTab) -> some View {
        let selected = routes.selectedTab == tab
        let identifier = "task-detail-tab-" + tab.rawValue
        return Button(action: {
            _ = routes.select(tab, owner: owner)
            copyState = .idle
        }, label: {
            Text(tabTitle(tab)).lineLimit(1)
        })
        .buttonStyle(.bordered)
        .tint(selected ? .accentColor : .secondary)
        .controlSize(.small)
        .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: Capsule())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private var tabContent: some View {
        switch routes.selectedTab {
        case .overview:
            TaskDetailView(model: model)
        case .report:
            reportPanel
        case .sessions, .graph, .broadcast, .findings, .retests, .assets, .coverage, .intercept:
            ContentUnavailableView(tabTitle(routes.selectedTab), systemImage: "square.dashed", description: Text(s(.taskUIDetailPending)))
        }
    }

    private var reportPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(s(.taskDetailReportTitle), systemImage: "doc.text")
                    .font(.headline)
                Spacer()
                if let report = reportWorkspace.report, !report.isEmpty {
                    Button(copyLabel, systemImage: copyState == .copied ? "checkmark" : "doc.on.doc") {
                        copyReport(report)
                    }
                    .accessibilityIdentifier("task-detail-report-copy")
                }
            }
            Group {
                if reportWorkspace.isLoading || !reportWorkspace.hasLoaded {
                    ContentUnavailableView {
                        ProgressView()
                    } description: {
                        Text(s(.taskDetailReportLoading))
                    }
                } else if reportWorkspace.hasFailed {
                    ContentUnavailableView {
                        Label(s(.taskDetailReportLoadError), systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button(s(.taskDetailReportRetry), systemImage: "arrow.clockwise") {
                            _ = reportWorkspace.prepareRetry(owner: owner)
                        }
                        .accessibilityIdentifier("task-detail-report-retry")
                    }
                } else if let report = reportWorkspace.report, !report.isEmpty {
                    ScrollView {
                        IsolatedMarkdownView(markdown: report)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.secondary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityIdentifier("task-detail-report-markdown")
                } else {
                    ContentUnavailableView(s(.taskDetailReportEmpty), systemImage: "doc.text")
                }
            }
            if copyState == .failed {
                Text(s(.taskDetailReportCopyFailed)).font(.caption).foregroundStyle(.red)
            }
            if copyState == .copied {
                Text(s(.taskDetailReportCopied)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var copyLabel: String {
        copyState == .copied ? s(.taskDetailReportCopied) : s(.taskDetailReportCopy)
    }

    private func copyReport(_ report: String) {
        copyResetTask?.cancel()
        guard FindingReportClipboard.copy(report) else {
            copyState = .failed
            return
        }
        copyState = .copied
        copyResetTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            guard !Task.isCancelled else { return }
            copyState = .idle
        }
    }

    private func tabTitle(_ tab: TaskDetailTab) -> String {
        switch tab {
        case .sessions: s(.taskDetailTabSessions)
        case .overview: s(.taskDetailTabOverview)
        case .graph: s(.taskDetailTabGraph)
        case .broadcast: s(.taskDetailTabBroadcast)
        case .findings: s(.taskDetailTabFindings)
        case .retests: s(.taskDetailTabRetests)
        case .assets: s(.taskDetailTabAssets)
        case .coverage: s(.taskDetailTabCoverage)
        case .intercept: s(.taskDetailTabIntercept)
        case .report: s(.taskDetailTabReport)
        }
    }
}
