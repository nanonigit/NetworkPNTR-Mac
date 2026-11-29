#if DEBUG
import Darwin
import Foundation
import NetworkPNTRCore

/// Seeds fixed terminal Findings data only in a fresh private diagnostic VM.
@MainActor enum NativeFindingsDiagnostics {
    static func seed(session: AuthenticationSession, directory: URL) async throws {
        guard NativeMCPTaskDiagnostics.owns(directory: directory, requested: RuntimeFactory.diagnosticsDirectory) else {
            throw RuntimeError.integrity("owned Findings diagnostic directory")
        }
        let client = AuthenticatedBackendClient(session: session)
        try await NativeReviewPlan.requireNoLLM(client: client)
        let service = FindingService(client: client)
        let empty = try await service.list(.init(page: 1, size: 20))
        guard empty.total == 0, empty.items.isEmpty else { throw RuntimeError.integrity("fresh Findings fixture") }

        guard let script = Bundle.main.url(forResource: "findings_seed_guest", withExtension: "py") else {
            throw RuntimeError.integrity("Findings fixture app resource")
        }
        var fileMetadata = stat()
        guard lstat(script.path, &fileMetadata) == 0,
              fileMetadata.st_mode & S_IFMT == S_IFREG,
              fileMetadata.st_size > 0, fileMetadata.st_size <= 128 * 1024 else {
            throw RuntimeError.integrity("Findings fixture source file")
        }
        let sourceFile = try FileHandle(forReadingFrom: script)
        defer { try? sourceFile.close() }
        let source = try sourceFile.read(upToCount: 128 * 1024 + 1) ?? Data()
        guard source.count == fileMetadata.st_size else { throw RuntimeError.integrity("Findings fixture source length") }
        guard ArtifactIntegrity.sha256(source) == "6b0d66d763d2004e1133d648cbd54281035e00b70ef1413b6ef2faeb730bc665",
              let sourceText = String(data: source, encoding: .utf8) else {
            throw RuntimeError.integrity("Findings fixture source digest")
        }
        let code = "import os\nos.environ['NETWORKPNTR_FINDINGS_FIXTURE'] = '1'\n" + sourceText
        let body = try JSONSerialization.data(withJSONObject: [
            "kind": "script", "exec": ["code": code, "timeout_ms": 20_000], "params": [:]
        ])
        guard body.count <= 160 * 1024 else { throw RuntimeError.integrity("Findings fixture request size") }
        let reply = try await session.authenticatedRequest(method: "POST", path: "/api/tools/custom/test", body: body)
        guard reply.status == 200,
              let result = try JSONSerialization.jsonObject(with: reply.body) as? [String: Any],
              result["is_error"] as? Bool == false, let output = result["output"] as? String,
              output.utf8.count <= 4096, let proof = try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any],
              proof["fixture_seeded"] as? Bool == true, proof["linux_guest"] as? Bool == true,
              proof["uid"] as? Int == 1000,
              proof["task_ids"] as? [Int] == Array(8101...8111),
              proof["finding_ids"] as? [Int] == Array(9101...9133),
              proof["legacy_node_id"] as? Int == 15190,
              proof["asset_ids"] as? [Int] == [8201, 8202, 8203] else {
            throw RuntimeError.integrity("Findings fixture seed receipt")
        }

        let populated = try await service.list(.init(page: 1, size: 100))
        guard populated.total == 33, populated.items.count == 33,
              Set(populated.items.map(\.id)) == Set((9101...9133).map(String.init)) else {
            throw RuntimeError.integrity("Findings fixture readback")
        }
        let detail = try await service.detail(id: "9101")
        let expectedReport = "# F4 report 1\n\n\u{FEFF}e\u{0301} 中文 한국어 'quoted'"
        guard detail.report.utf8.elementsEqual(expectedReport.utf8) else {
            throw RuntimeError.integrity("Findings report fixture readback")
        }
        let reference: [String: Any] = [
            "fixture_seeded": true, "linux_guest": true, "uid": 1000,
            "finding_count": populated.total, "selected_finding_id": detail.id,
            "report_bytes": detail.report.utf8.count,
            "report_sha256": ArtifactIntegrity.sha256(Data(detail.report.utf8)),
            "report_stale": detail.reportStale
        ]
        let receipt = try JSONSerialization.data(withJSONObject: reference, options: [.prettyPrinted, .sortedKeys])
        try receipt.write(to: directory.appendingPathComponent("findings-report-native-reference.json"), options: .atomic)
        try await NativeReviewPlan.requireNoLLM(client: client)
    }
}
#endif
