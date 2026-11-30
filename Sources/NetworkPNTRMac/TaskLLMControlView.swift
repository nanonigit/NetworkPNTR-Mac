import NetworkPNTRCore
import SwiftUI

@MainActor struct TaskLLMControlView: View {
    let task: TaskRecord
    let owner: TaskDetailRouteOwner
    let sessionGeneration: UUID?
    let runtimeGeneration: UUID?
    let workspace: TaskLLMControlWorkspace
    let onUpdated: () async -> Void
    let onSaved: (TaskLLMChainResult) -> Void

    @Environment(\.locale) private var locale
    @State private var isPresented = false
    @State private var searchText = ""

    private var language: AppLanguage { .preferred(in: [locale.identifier]) }
    private func s(_ key: AppStringKey) -> String { AppStrings.text(key, language: language) }
    private var profileIDs: [Int64] {
        task.llmProfileIds.isEmpty ? task.llmProfileId.map { [$0] } ?? [] : task.llmProfileIds
    }
    private var exhausted: Bool { task.llmFailoverState == "chain_exhausted" }
    private var currentProfileID: Int64? {
        if exhausted && task.activeLlmProfileId == nil { return nil }
        if let active = task.activeLlmProfileId { return active }
        return profileIDs.first
    }
    private var currentIndex: Int {
        guard let currentProfileID else { return -1 }
        return profileIDs.firstIndex(of: currentProfileID) ?? -1
    }
    private var backupCount: Int { currentIndex >= 0 ? max(0, profileIDs.count - currentIndex - 1) : 0 }
    private var currentLabel: String {
        if exhausted && task.activeLlmProfileId == nil { return s(.taskDetailLLMExhausted) }
        guard let currentProfileID else { return s(.taskDetailLLMFollowDefault) }
        return workspace.profiles.first(where: { Int64($0.id) == currentProfileID })?.name
            ?? AppStrings.formatted(.taskDetailLLMProfileRef, language: language, values: ["id": String(currentProfileID)])
    }
    private var title: String {
        let model = currentProfileID.flatMap { id in workspace.profiles.first(where: { Int64($0.id) == id })?.model }
        let backups = backupCount > 0
            ? AppStrings.formatted(.taskDetailLLMBackupCount, language: language, values: ["count": String(backupCount)])
            : ""
        return [currentLabel, model, backups].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        Button {
            workspace.beginEditing(
                profileIDs: task.llmProfileIds,
                legacyProfileID: task.llmProfileId,
                activeProfileID: task.activeLlmProfileId,
                failoverState: task.llmFailoverState
            )
            searchText = ""
            isPresented = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "brain")
                Text(currentLabel).lineLimit(1).frame(maxWidth: 140)
                if backupCount > 0 { Text("+\(backupCount)").foregroundStyle(.secondary) }
            }
            .font(.subheadline)
        }
        .buttonStyle(.bordered)
        .tint(exhausted ? .red : .accentColor)
        .help(title)
        .accessibilityLabel(s(.taskDetailLLMControlAria))
        .accessibilityIdentifier("task-detail-llm-control")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) { editor }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s(.taskDetailLLMChainTitle)).font(.headline)
                let descriptionKey: AppStringKey = ["done", "failed", "timeout"].contains(task.status)
                    ? .taskDetailLLMEditorDescriptionTerminal
                    : .taskDetailLLMEditorDescription
                Text(s(descriptionKey)).font(.caption).foregroundStyle(.secondary)
            }

            if workspace.isChainExhausted {
                VStack(alignment: .leading, spacing: 5) {
                    Label(s(.taskDetailLLMExhaustedTitle), systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.red)
                    Text(task.llmFailoverReason.flatMap { $0.isEmpty ? nil : $0 } ?? s(.taskDetailLLMExhaustedDesc))
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            profileCatalog
            chainEditor

            if let failure = workspace.saveFailure {
                Text(AppStrings.formatted(.taskDetailLLMUpdateFailed, language: language, values: ["message": failure.text(language: language)]))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button(s(.taskDetailLLMClose)) { isPresented = false }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(s(workspace.isChainExhausted ? .taskDetailLLMSaveReset : .taskDetailLLMSave), systemImage: workspace.isSaving ? "arrow.triangle.2.circlepath" : "checkmark") {
                    Task { @MainActor in await save() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(workspace.isSaving || !workspace.draft.isValid || sessionGeneration == nil || runtimeGeneration == nil)
            }
        }
        .padding(16)
        .frame(width: 440)
    }

    @ViewBuilder private var profileCatalog: some View {
        if workspace.isLoadingProfiles && !workspace.profilesLoaded {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(s(.taskUILoading)).font(.caption).foregroundStyle(.secondary)
            }
        }
        if let failure = workspace.profileLoadFailure {
            HStack(alignment: .top, spacing: 8) {
                Text(failure.text(language: language)).font(.caption).foregroundStyle(.red)
                Spacer(minLength: 4)
                Button(s(.taskUIRefresh), systemImage: "arrow.clockwise") {
                    guard let sessionGeneration, let runtimeGeneration else { return }
                    Task { await workspace.loadProfiles(owner: owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration) }
                }
                .labelStyle(.iconOnly)
                .accessibilityLabel(s(.taskDetailReportRetry))
            }
        }

        TextField(s(.taskLLMChainSearchPlaceholder), text: $searchText)
            .textFieldStyle(.roundedBorder)
            .accessibilityIdentifier("task-detail-llm-profile-search")

        let candidates = availableProfiles
        if candidates.isEmpty {
            Text(workspace.profiles.isEmpty ? s(.taskLLMChainNoProfiles) : s(.taskLLMChainNoMatch))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(candidates) { profile in
                        Button {
                            if let id = Int64(profile.id) { _ = workspace.addProfile(id) }
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name + (profile.isDefault ? s(.taskLLMChainActiveSuffix) : ""))
                                        .lineLimit(1)
                                    Text(profile.model).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("task-detail-llm-add-\(profile.id)")
                    }
                }
            }
            .frame(maxHeight: 118)
            .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
        }
    }

    @ViewBuilder private var chainEditor: some View {
        let ids = workspace.draft.profileIDs
        if ids.isEmpty {
            Text(s(.taskLLMChainEmptyHint))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(ids, id: \.self) { id in
                        let index = ids.firstIndex(of: id) ?? 0
                        chainRow(id: id, index: index, ids: ids)
                        if index < ids.count - 1 { Divider().padding(.leading, 30) }
                    }
                }
                .padding(.horizontal, 8)
                .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            }
            .frame(maxHeight: 212)

            Picker(s(.taskLLMChainCurrentProfile), selection: activeProfileSelection(ids: ids)) {
                ForEach(ids, id: \.self) { id in
                    Text(profileName(id)).tag(id).disabled(profileModel(id) == nil)
                }
            }
            .accessibilityIdentifier("task-detail-llm-active-profile")
        }
    }

    private func chainRow(id: Int64, index: Int, ids: [Int64]) -> some View {
        let activeID = workspace.draft.activeProfileID ?? ids.first
        let activeIndex = activeID.flatMap { ids.firstIndex(of: $0) } ?? 0
        let role: String
        if index == activeIndex { role = s(.taskLLMChainCurrent) }
        else if index < activeIndex { role = s(.taskLLMChainSkipped) }
        else { role = AppStrings.formatted(.taskLLMChainBackup, language: language, values: ["n": String(index - activeIndex)]) }
        return HStack(spacing: 7) {
            Text(String(index + 1)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(profileName(id)).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(profileModel(id) ?? s(.taskLLMChainUnavailable)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(role)
                .font(.caption2)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(index == activeIndex ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.12), in: Capsule())
                .help(index < activeIndex ? s(.taskLLMChainSkippedTitle) : role)
            Button(s(.taskLLMChainMoveUp), systemImage: "arrow.up") { _ = workspace.moveProfile(id, offset: -1) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(workspace.isSaving || index == 0)
            Button(s(.taskLLMChainMoveDown), systemImage: "arrow.down") { _ = workspace.moveProfile(id, offset: 1) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(workspace.isSaving || index == ids.count - 1)
            Button(s(.taskLLMChainRemove), systemImage: "xmark") { _ = workspace.removeProfile(id) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(workspace.isSaving)
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task-detail-llm-chain-row-\(id)")
    }

    private var availableProfiles: [LLMProfile] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).localizedLowercase
        return workspace.profiles.filter { profile in
            guard let id = Int64(profile.id), id > 0,
                  !workspace.draft.profileIDs.contains(id) else { return false }
            return query.isEmpty || profile.name.localizedLowercase.contains(query) || profile.model.localizedLowercase.contains(query)
        }
    }

    private func profileName(_ id: Int64) -> String {
        workspace.profiles.first(where: { Int64($0.id) == id })?.name
            ?? AppStrings.formatted(.taskLLMChainProfileRef, language: language, values: ["id": String(id)])
    }

    private func profileModel(_ id: Int64) -> String? {
        workspace.profiles.first(where: { Int64($0.id) == id })?.model
    }

    private func activeProfileSelection(ids: [Int64]) -> Binding<Int64> {
        Binding(
            get: { workspace.draft.activeProfileID ?? ids[0] },
            set: { _ = workspace.selectActiveProfile($0) }
        )
    }

    private func save() async {
        guard let sessionGeneration, let runtimeGeneration else { return }
        let saved = await workspace.save(owner: owner, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration)
        guard saved, let result = workspace.savedResult else { return }
        await onUpdated()
        onSaved(result)
        isPresented = false
    }
}
