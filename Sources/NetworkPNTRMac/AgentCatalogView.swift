import NetworkPNTRCore
import SwiftUI

@MainActor struct AgentCatalogView: View {
    private enum SheetRoute: Identifiable {
        case create
        case details(AgentCatalogEntry)

        var id: String {
            switch self {
            case .create: "create"
            case let .details(agent): "details-\(agent.key)"
            }
        }
    }

    private enum LoadState {
        case loading
        case loaded([AgentCatalogEntry])
        case failed(AppErrorMessage)
    }

    let session: AuthenticationSession
    @Environment(\.locale) private var locale
    @State private var state: LoadState = .loading
    @State private var reload = 0
    @State private var sheetRoute: SheetRoute?
    @State private var openAfterCreate: AgentCatalogEntry?
    @State private var refreshAfterClose = false
    @State private var confirmationAgent: AgentCatalogEntry?
    @State private var isShowingDeleteConfirmation = false
    @State private var deletingKey: String?
    @State private var deleteFailure: AppErrorMessage?
    @State private var deleteNotice: String?

    private var language: AppLanguage { AppLanguage.preferred(in: [locale.identifier]) }
    private var service: AgentCatalogService {
        AgentCatalogService(client: AuthenticatedBackendClient(session: session))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s(.agents)).font(.largeTitle.bold())
                    Text(s(.agentCatalogSubtitle)).foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button(s(.agentCatalogNew), systemImage: "plus") { sheetRoute = .create }
                        .accessibilityIdentifier("agents-create")
                    Button(s(.agentCatalogRefresh), systemImage: "arrow.clockwise") { reload += 1 }
                        .labelStyle(.iconOnly)
                        .help(s(.agentCatalogRefresh))
                        .accessibilityIdentifier("agents-reload")
                }
            }
            if let deleteFailure {
                let message = AppStrings.formatted(.agentCatalogDeleteFailed, language: language,
                                                   values: ["message": deleteFailure.text(language: language)])
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("agents-delete-error")
            }
            if let deleteNotice {
                Label(deleteNotice, systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("agents-delete-success")
            }
            switch state {
            case .loading:
                ProgressView(s(.agentCatalogLoading))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .failed(error):
                ContentUnavailableView(s(.agentCatalogLoadFailed), systemImage: "exclamationmark.triangle",
                                       description: Text(error.text(language: language)))
            case let .loaded(agents):
                catalog(agents)
            }
        }
        .padding()
        .navigationTitle(s(.agents))
        .task(id: reload) { await load() }
        .sheet(item: $sheetRoute, onDismiss: {
            if refreshAfterClose {
                refreshAfterClose = false
                reload += 1
            }
            if let agent = openAfterCreate {
                openAfterCreate = nil
                sheetRoute = .details(agent)
            }
        }) { route in
            switch route {
            case .create:
                AgentCreateSheet(service: service, onCreateFailed: { reload += 1 }) { agent in
                    if case let .loaded(agents) = state {
                        state = .loaded(agents.filter { $0.key != agent.key } + [agent])
                    }
                    deleteFailure = nil
                    deleteNotice = nil
                    refreshAfterClose = true
                    openAfterCreate = agent
                    sheetRoute = nil
                }
                .environment(\.locale, locale)
            case let .details(agent):
                AgentPromptDetailsView(agent: agent, service: service) {
                    refreshAfterClose = true
                }
                .environment(\.locale, locale)
            }
        }
        .confirmationDialog(
            AppStrings.formatted(.agentCatalogDeleteTitle, language: language,
                                 values: ["name": confirmationAgent?.name ?? ""]),
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible,
            presenting: confirmationAgent
        ) { agent in
            Button(s(.agentCatalogDelete), role: .destructive) {
                Task { await delete(agent) }
            }
            .disabled(deletingKey != nil)
            Button(s(.agentCatalogCancel), role: .cancel) {
                confirmationAgent = nil
            }
        } message: { _ in
            Text(s(.agentCatalogDeleteDescription))
        }
    }

    private func catalog(_ agents: [AgentCatalogEntry]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s(.agentCatalogListTitle)).font(.headline)
            Text(AppStrings.formatted(.agentCatalogCount, language: language,
                                      values: ["count": agents.count.formatted(.number.locale(locale))]))
                .foregroundStyle(.secondary)
            if agents.isEmpty {
                ContentUnavailableView(s(.agentCatalogEmpty), systemImage: "person.crop.rectangle.stack")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), alignment: .top)], spacing: 12) {
                        ForEach(agents) { agent in
                            card(agent)
                        }
                    }
                }
            }
        }
    }

    private func card(_ agent: AgentCatalogEntry) -> some View {
        let description = agent.displayDescription(language: language)
        return HStack(alignment: .top, spacing: 8) {
            Button { sheetRoute = .details(agent) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Label(agent.displayName(language: language), systemImage: "person.crop.square")
                        .font(.headline)
                    Text(agent.key).font(.caption.monospaced()).foregroundStyle(.secondary)
                    HStack {
                        badge(s(agent.builtin ? .agentCatalogBuiltin : .agentCatalogCustom))
                        if !agent.enabled {
                            badge(s(.agentCatalogDisabled)).foregroundStyle(.red)
                        }
                    }
                    Text(description.isEmpty ? s(.agentCatalogNoDescription) : description)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    ViewThatFits(in: .horizontal) {
                        HStack { counts(agent) }
                        VStack(alignment: .leading) { counts(agent) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("agent-card-\(agent.key)")
            if !agent.builtin {
                Button(role: .destructive) {
                    confirmationAgent = agent
                    isShowingDeleteConfirmation = true
                } label: {
                    Image(systemName: "trash")
                        .font(.body)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .disabled(deletingKey != nil)
                .help(AppStrings.formatted(.agentCatalogDeleteAccessibility, language: language,
                                           values: ["name": agent.name]))
                .accessibilityLabel(AppStrings.formatted(.agentCatalogDeleteAccessibility, language: language,
                                                         values: ["name": agent.name]))
                .accessibilityIdentifier("agent-delete-\(agent.key)")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.03), in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary) }
        .contentShape(Rectangle())
    }

    @ViewBuilder private func counts(_ agent: AgentCatalogEntry) -> some View {
        badge("MCP \(agent.mcpCount.formatted(.number.locale(locale)))")
        badge("\(s(.agentCatalogSkill)) \(agent.skillCount.formatted(.number.locale(locale)))")
        badge("\(s(.agentCatalogTools)) \(agent.toolCount.formatted(.number.locale(locale)))")
    }

    private func badge(_ label: String) -> some View {
        Text(label).font(.caption).padding(.horizontal, 6).padding(.vertical, 2)
            .background(.quaternary, in: .rect(cornerRadius: 4))
    }

    private func s(_ key: AppStringKey) -> String { AppStrings.text(key, language: language) }

    private func load() async {
        state = .loading
        deleteFailure = nil
        deleteNotice = nil
        do {
            let agents = try await service.list()
            guard !Task.isCancelled else { return }
            state = .loaded(agents)
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed(AppErrorMessage(error))
        }
    }

    private func delete(_ agent: AgentCatalogEntry) async {
        guard deletingKey == nil else { return }
        deletingKey = agent.key
        defer { deletingKey = nil }
        do {
            try await service.deleteAgent(agent)
            guard case let .loaded(agents) = state else { return }
            state = .loaded(agents.filter { $0.key != agent.key })
            deleteFailure = nil
            deleteNotice = AppStrings.formatted(.agentCatalogDeleted, language: language,
                                                 values: ["name": agent.name])
            confirmationAgent = nil
        } catch {
            deleteFailure = AppErrorMessage(error)
            do {
                let agents = try await service.list()
                guard !Task.isCancelled else { return }
                state = .loaded(agents)
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(AppErrorMessage(error))
            }
            confirmationAgent = nil
        }
    }
}

@MainActor struct AgentCreateSheet: View {
    let service: AgentCatalogService
    let onCreateFailed: () -> Void
    let onCreated: (AgentCatalogEntry) -> Void

    init(service: AgentCatalogService,
         onCreateFailed: @escaping () -> Void = {},
         onCreated: @escaping (AgentCatalogEntry) -> Void) {
        self.service = service
        self.onCreateFailed = onCreateFailed
        self.onCreated = onCreated
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var key = ""
    @State private var name = ""
    @State private var description = ""
    @State private var isSaving = false
    @State private var failure: AppErrorMessage?

    private var language: AppLanguage { AppLanguage.preferred(in: [locale.identifier]) }
    private var normalizedKey: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var normalizedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var keyIsValid: Bool {
        guard let first = normalizedKey.utf8.first, (97...122).contains(first) else { return false }
        return normalizedKey.utf8.dropFirst().allSatisfy {
            (97...122).contains($0) || (48...57).contains($0) || $0 == 95
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(s(.agentCatalogCreateDescription))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Section {
                    TextField(s(.agentCatalogKeyLabel), text: $key, prompt: Text(s(.agentCatalogKeyPlaceholder)))
                        .font(.system(.body, design: .monospaced))
                        .accessibilityIdentifier("agent-create-key")
                    if !normalizedKey.isEmpty && !keyIsValid {
                        Text(s(.agentCatalogKeyError))
                            .font(.caption)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("agent-create-key-error")
                    }
                    TextField(s(.agentCatalogNameLabel), text: $name,
                              prompt: Text(s(.agentCatalogNamePlaceholder)))
                        .accessibilityIdentifier("agent-create-name")
                }
                Section(s(.agentCatalogDescriptionLabel)) {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $description)
                            .frame(minHeight: 80)
                            .accessibilityIdentifier("agent-create-description")
                        if description.isEmpty {
                            Text(s(.agentCatalogDescriptionPlaceholder))
                                .foregroundStyle(.tertiary)
                                .padding(.leading, 5)
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
                }
                if let failure {
                    Section {
                        Label(AppStrings.formatted(.agentCatalogCreateFailed, language: language,
                                                   values: ["message": failure.text(language: language)]),
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("agent-create-error")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(s(.agentCatalogCreateTitle))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(s(.agentCatalogCancel)) { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(s(.agentCatalogCreate)) { Task { await create() } }
                        .disabled(!keyIsValid || normalizedName.isEmpty || isSaving)
                        .accessibilityIdentifier("agent-create-submit")
                }
            }
        }
        .frame(minWidth: 480, minHeight: 470)
    }

    private func s(_ key: AppStringKey) -> String { AppStrings.text(key, language: language) }

    private func create() async {
        guard keyIsValid, !normalizedName.isEmpty, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let agent = try await service.createAgent(key: normalizedKey, name: normalizedName,
                                                       description: description)
            onCreated(agent)
        } catch {
            failure = AppErrorMessage(error)
            onCreateFailed()
        }
    }
}
