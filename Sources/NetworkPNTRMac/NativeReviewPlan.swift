#if DEBUG
import NetworkPNTRCore

/// A fresh no-provider UI comparison cannot share any diagnostic seed state.
struct NativeReviewPlan {
    static let seedingFlags: Set<String> = [
        "--attachment-state-diagnostics", "--user-body-review", "--chat-diagnostics",
        "--chat-history-diagnostics", "--dashboard-diagnostics", "--upload-diagnostics",
        "--upload-limit-diagnostics", "--upload-cancellation-diagnostics", "--chat-review", "--mention-review"
    ]
    let assetReview: Bool
    let logHistoryReview: Bool
    let findingsReportReview: Bool
    let mcpTaskReview: Bool
    let noLLM: Bool
    let skillVisibility: Bool
    let toolRuns: Bool
    let toolRunFailure: Bool
    let toolRunCancellation: Bool
    init(arguments: [String]) throws {
        let flags = Set(arguments)
        let explicitNoLLM = flags.contains("--no-llm-review")
        findingsReportReview = flags.contains("--findings-report-review")
        if findingsReportReview {
            let conflicts = Self.seedingFlags.union([
                "--local-session-diagnostics", "--mcp-task-review", "--tool-runs-review",
                "--tool-runs-failure-review", "--tool-runs-cancellation-review",
                "--asset-catalog-review", "--log-history-review", "--skill-visibility-diagnostics"
            ])
            if !flags.contains("--native-review") || !explicitNoLLM || !flags.isDisjoint(with: conflicts) {
                throw RuntimeError.integrity("Findings report review requires an independent no-model fixture")
            }
        }
        mcpTaskReview = flags.contains("--mcp-task-review")
        if mcpTaskReview && (!flags.contains("--native-review") || !explicitNoLLM || !flags.isDisjoint(with: Self.seedingFlags) || findingsReportReview || flags.contains("--tool-runs-review") || flags.contains("--skill-visibility-diagnostics")) {
            throw RuntimeError.integrity("MCP task review requires an independent no-model native fixture")
        }
        toolRuns = flags.contains("--tool-runs-review")
        toolRunFailure = flags.contains("--tool-runs-failure-review")
        toolRunCancellation = flags.contains("--tool-runs-cancellation-review")
        if ((toolRunFailure || toolRunCancellation) && !toolRuns) || (toolRunFailure && toolRunCancellation) {
            throw RuntimeError.integrity("tool-run failure and cancellation require separate review fixtures")
        }
        skillVisibility = flags.contains("--skill-visibility-diagnostics")
        if skillVisibility && (explicitNoLLM || flags.contains("--native-review") || !flags.isDisjoint(with: Self.seedingFlags)) {
            throw RuntimeError.integrity("skill visibility requires an independent diagnostic fixture")
        }
        if toolRuns && (!explicitNoLLM || skillVisibility || findingsReportReview) {
            throw RuntimeError.integrity("tool-run review requires an independent no-LLM fixture")
        }
        assetReview = flags.contains("--asset-catalog-review")
        logHistoryReview = flags.contains("--log-history-review")
        if (assetReview || logHistoryReview) && (assetReview && logHistoryReview || !explicitNoLLM || !flags.contains("--native-review") || mcpTaskReview || toolRuns || skillVisibility
            || flags.contains("--local-session-diagnostics") || findingsReportReview || !flags.isDisjoint(with: Self.seedingFlags)) {
            throw RuntimeError.integrity("asset and log history reviews require independent no-model native fixtures")
        }
        noLLM = explicitNoLLM || skillVisibility
        if explicitNoLLM && (!flags.contains("--native-review") || !flags.isDisjoint(with: Self.seedingFlags)) {
            throw RuntimeError.integrity("no-LLM review requires an independent native review fixture")
        }
    }
    @MainActor static func requireNoLLM(client: any BackendJSONTransport) async throws {
        guard try await LLMService(client: client).profiles().isEmpty else {
            throw RuntimeError.integrity("no-LLM review requires zero profiles")
        }
    }
}
#endif
