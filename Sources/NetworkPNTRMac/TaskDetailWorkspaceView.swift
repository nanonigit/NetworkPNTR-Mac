import AppKit
import NetworkPNTRCore
import SwiftUI

@MainActor struct TaskDetailWorkspaceView: View {
    let model: TaskScreenModel
    let routes: TaskDetailRouteState
    let owner: TaskDetailRouteOwner
    let reportService: TaskReportService
    let llmProfileService: LLMService
    let taskLLMService: TaskLLMService
    let sessionGeneration: UUID?
    let runtimeGeneration: UUID?
    let onClose: () -> Void

    @Environment(\.locale) private var locale
    @State private var reportWorkspace: TaskReportWorkspace
    @State private var llmWorkspace: TaskLLMControlWorkspace
    @State private var controlNotice: AppStringKey?
    @State private var controlFailure: AppErrorMessage?
    @State private var controlNoticeTask: Task<Void, Never>?
    @State private var copyState: CopyState = .idle
    @State private var copyResetTask: Task<Void, Never>?

    private enum CopyState { case idle, copied, failed }

    init(
        model: TaskScreenModel,
        routes: TaskDetailRouteState,
        owner: TaskDetailRouteOwner,
        reportService: TaskReportService,
        llmProfileService: LLMService,
        taskLLMService: TaskLLMService,
        sessionGeneration: UUID?,
        runtimeGeneration: UUID?,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.routes = routes
        self.owner = owner
        self.reportService = reportService
        self.llmProfileService = llmProfileService
        self.taskLLMService = taskLLMService
        self.sessionGeneration = sessionGeneration
        self.runtimeGeneration = runtimeGeneration
        self.onClose = onClose
        _reportWorkspace = State(initialValue: TaskReportWorkspace(service: reportService, routes: routes))
        _llmWorkspace = State(initialValue: TaskLLMControlWorkspace(profileService: llmProfileService, chainService: taskLLMService, routes: routes))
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
        .task(id: owner.routeID) {
            guard routes.owner == owner,
                  let sessionGeneration,
                  let runtimeGeneration else { return }
            await llmWorkspace.loadProfiles(owner: owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration)
        }
        .onChange(of: model.taskTab) { _, tab in
            if tab == .archived { onClose() }
        }
        .onDisappear {
            controlNoticeTask?.cancel()
            controlNoticeTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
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
                    TaskLLMControlView(
                        task: task,
                        owner: owner,
                        sessionGeneration: sessionGeneration,
                        runtimeGeneration: runtimeGeneration,
                        workspace: llmWorkspace,
                        onUpdated: { await model.refresh() },
                        onSaved: showLLMFeedback
                    )
                    taskStatus(task)
                    taskActions(task)
                } else if model.store.detail.isLoading {
                    ProgressView().controlSize(.small).accessibilityLabel(s(.taskUILoading))
                }
            }
            if let controlNotice { Text(s(controlNotice)).font(.caption).foregroundStyle(.secondary) }
            if let controlFailure { Text(controlFailure.text(language: language)).font(.caption).foregroundStyle(.red) }
            if let llmFeedback { Text(llmFeedback).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    @State private var llmFeedback: String?

    private func taskStatus(_ task: TaskRecord) -> some View {
        let terminal = ["done", "failed", "timeout"].contains(task.status)
        let value = terminal ? task.status : (task.paused ? "paused" : (task.engineMode ?? "idle"))
        return Text(DashboardLabels.text(value, domain: terminal ? .task : .engine, language: language))
            .font(.subheadline)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.secondary.opacity(0.12), in: Capsule())
    }

    @ViewBuilder private func taskActions(_ task: TaskRecord) -> some View {
        let action = ["done", "failed", "timeout"].contains(task.status) ? nil : (task.paused || task.status == "paused" ? TaskControlAction.resume : TaskControlAction.pause)
        let archive = TaskDetailHeaderSemantics.archiveAvailability(for: task)
        HStack(spacing: 6) {
            Button {
                _ = model.beginArchive(task)
            } label: {
                Image(systemName: "archivebox")
            }
            .buttonStyle(.borderless)
            .disabled(!archive.canArchive || model.busy)
            .accessibilityLabel(s(.taskDetailArchiveTrigger))
            .help(archive.canArchive ? s(.taskDetailArchiveTrigger) : archiveDisabledReason(archive.disabledReason))

            Button {
                guard let action else { return }
                Task { await control(task, action: action) }
            } label: {
                Label(controlLabel(task, action: action), systemImage: controlIcon(task, action: action))
            }
            .buttonStyle(.bordered)
            .disabled(action == nil || model.busy)
        }
    }

    private func archiveDisabledReason(_ reason: TaskDetailArchiveDisabledReason?) -> String {
        switch reason {
        case .inherited(let blocker):
            return AppStrings.formatted(.taskDetailArchiveDisabledInherited, language: language, values: ["id": blocker])
        case .queued:
            return s(.taskDetailArchiveDisabledQueued)
        case .running, nil:
            return s(.taskDetailArchiveDisabledRunning)
        }
    }

    private func controlLabel(_ task: TaskRecord, action: TaskControlAction?) -> String {
        guard let action else { return s(task.status == "done" ? .taskDetailControlCompleted : .taskDetailControlEnded) }
        return s(action == .pause ? .taskUIPause : .taskUIResume)
    }

    private func controlIcon(_ task: TaskRecord, action: TaskControlAction?) -> String {
        guard let action else { return task.status == "done" ? "checkmark" : "slash.circle" }
        return action == .pause ? "pause.fill" : "play.fill"
    }

    private func control(_ task: TaskRecord, action: TaskControlAction) async {
        controlNoticeTask?.cancel()
        controlNotice = nil
        controlFailure = nil
        switch await model.control(task, action: action) {
        case .confirmed:
            controlNotice = action == .pause ? .taskDetailControlPaused : .taskDetailControlResumed
            controlNoticeTask = Task { @MainActor in
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                guard !Task.isCancelled else { return }
                controlNotice = nil
            }
        case .rejected, .unconfirmed:
            controlFailure = model.store.mutationFailure ?? AppErrorMessage(key: .errorCommunication)
        case .notStarted, .discarded:
            break
        }
    }

    private func showLLMFeedback(_ result: TaskLLMChainResult) {
        if let event = result.switchEvent {
            llmFeedback = event.summary
        } else if result.reopenedIntents > 0 {
            llmFeedback = AppStrings.formatted(.taskDetailLLMUpdatedWithReopened, language: language, values: ["count": String(result.reopenedIntents)])
        } else {
            llmFeedback = s(.taskDetailLLMUpdated)
        }
        controlNoticeTask?.cancel()
        controlNoticeTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard !Task.isCancelled else { return }
            llmFeedback = nil
        }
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
        case .assets:
            if let service = model.taskAssetService {
                AssetCatalogView(service: service, taskID: owner.taskID)
                    .accessibilityIdentifier("task-detail-assets")
            } else {
                ContentUnavailableView(tabTitle(.assets), systemImage: "square.dashed", description: Text(s(.taskUIDetailPending)))
            }
        case .findings:
            if let service = model.taskFindingService {
                TaskFindingsTab(service: service, owner: owner, routes: routes)
            } else {
                ContentUnavailableView(tabTitle(.findings), systemImage: "square.dashed", description: Text(s(.taskUIDetailPending)))
            }
        case .sessions, .graph, .broadcast, .retests, .coverage, .intercept:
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
