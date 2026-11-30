import NetworkPNTRCore
import SwiftUI

@MainActor struct TasksView: View {
    let model: TaskScreenModel
    @Binding var requestedID: String?
    let detailRoute: TaskDetailRouteState
    let sessionGeneration: UUID?
    let runtimeGeneration: UUID?

    var body: some View {
        ZStack {
            taskList
            detailWorkspace
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear {
            detailRoute.invalidate()
        }
    }

    private var taskList: some View {
        TaskListView(model: model, requestedID: $requestedID, onOpenDetail: detailOpenAction)
            .allowsHitTesting(detailRoute.owner == nil)
            .accessibilityHidden(detailRoute.owner != nil)
    }

    @ViewBuilder private var detailWorkspace: some View {
        if let owner = detailRoute.owner,
           let reportService = model.reportService,
           let llmProfileService = model.llmProfileService,
           let taskLLMService = model.taskLLMService {
            TaskDetailWorkspaceView(
                model: model,
                routes: detailRoute,
                owner: owner,
                reportService: reportService,
                llmProfileService: llmProfileService,
                taskLLMService: taskLLMService,
                sessionGeneration: sessionGeneration,
                runtimeGeneration: runtimeGeneration,
                onClose: { _ = detailRoute.close(owner: owner) }
            )
            .id(owner.routeID)
            .background(.background)
        }
    }

    private var detailOpenAction: ((String) -> Void)? {
        guard let sessionGeneration, let runtimeGeneration, model.reportService != nil else { return nil }
        return { taskID in
            _ = try? detailRoute.open(taskID: taskID, sessionGeneration: sessionGeneration, runtimeGeneration: runtimeGeneration)
        }
    }
}
