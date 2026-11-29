import NetworkPNTRCore
import SwiftUI

@MainActor struct TaskConcurrencySettingsView: View {
    let onSaved: (TaskConcurrencySettings) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var workspace: TaskConcurrencySettingsWorkspace

    private var language: AppLanguage { .preferred(in: [locale.identifier]) }
    private func s(_ key: AppStringKey) -> String { AppStrings.text(key, language: language) }

    init(service: TaskConcurrencySettingsService, onSaved: @escaping (TaskConcurrencySettings) -> Void) {
        self.onSaved = onSaved
        _workspace = State(initialValue: TaskConcurrencySettingsWorkspace(service: service))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(s(.taskConcurrencyTitle)).font(.title2.bold())
                Text(s(.taskConcurrencyDescription)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            if workspace.isLoading {
                Label(s(.taskConcurrencyLoading), systemImage: "arrow.triangle.2.circlepath")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("task-concurrency-loading")
            }

            if let phase = workspace.failurePhase {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(s(phase == .loading ? .taskConcurrencyLoadFailed : .taskConcurrencySaveFailed))
                            .fixedSize(horizontal: false, vertical: true)
                        Button(s(phase == .loading ? .taskConcurrencyRetry : .taskConcurrencyReload)) {
                            Task { await workspace.load() }
                        }
                        .disabled(workspace.isLoading || workspace.isSaving)
                        .accessibilityIdentifier("task-concurrency-retry")
                    }
                }
                .foregroundStyle(.red)
                .accessibilityIdentifier("task-concurrency-error")
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s(.taskConcurrencyEnabled))
                        Text(s(.taskConcurrencyDefaultOff)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Toggle(s(.taskConcurrencyAccessibility), isOn: Binding(
                        get: { workspace.enabled },
                        set: { workspace.setEnabled($0) }
                    ))
                    .labelsHidden()
                    .disabled(!workspace.hasLoaded || workspace.isSaving)
                    .accessibilityLabel(s(.taskConcurrencyEnabled))
                    .accessibilityIdentifier("task-concurrency-enabled")
                }

                if workspace.enabled {
                    HStack(spacing: 12) {
                        Text(s(.taskConcurrencyLimit))
                        Spacer(minLength: 8)
                        TextField(s(.taskConcurrencyLimit), text: Binding(
                            get: { workspace.limitDraft },
                            set: { workspace.setLimitDraft($0) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 112)
                        .disabled(!workspace.hasLoaded || workspace.isSaving)
                        .accessibilityLabel(s(.taskConcurrencyLimit))
                        .accessibilityIdentifier("task-concurrency-limit")
                    }
                    if workspace.hasValidationError {
                        Text(s(.taskConcurrencyInvalidLimit))
                            .font(.caption)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("task-concurrency-validation-error")
                    }
                }
            }
            .padding(14)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
            .disabled(workspace.isLoading)

            Spacer(minLength: 0)
            Divider()
            HStack {
                Spacer()
                Button(s(.taskConcurrencyCancel), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(workspace.isSaving)
                Button {
                    Task {
                        if let saved = await workspace.save() {
                            onSaved(saved)
                            dismiss()
                        }
                    }
                } label: {
                    if workspace.isSaving { ProgressView().controlSize(.small) }
                    Text(s(.taskConcurrencySave))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!workspace.canSave)
                .accessibilityIdentifier("task-concurrency-save")
            }
        }
        .padding(22)
        .frame(width: 440, height: 350)
        .task { await workspace.load() }
    }
}
