import AppKit
import SwiftUI
import XCTest
@testable import NetworkPNTRCore
@testable import NetworkPNTRMac

@MainActor private final class AgentCatalogRenderAPI: BackendJSONTransport {
    var paths: [String] = []

    func send(method: String, path: String, body: Data?, bearer: String?) async throws -> BackendHTTPResponse {
        paths.append(path)
        return .init(status: 200, body: Data("{}".utf8))
    }
}

final class AgentCatalogViewTests: XCTestCase {
    @MainActor func testCreateDialogRendersInBothLanguagesWithoutStartingRequests() {
        let api = AgentCatalogRenderAPI()
        let service = AgentCatalogService(client: api)

        for language in AppLanguage.allCases {
            let host = NSHostingView(rootView: AgentCreateSheet(service: service, onCreated: { _ in })
                .environment(\.locale, language.locale))
            host.frame = NSRect(x: 0, y: 0, width: 560, height: 560)
            host.layoutSubtreeIfNeeded()
            XCTAssertNil(host.window)
            XCTAssertTrue(api.paths.isEmpty)
        }

        XCTAssertEqual(AppStrings.text(.agentCatalogNew, language: .english), "New agent")
        XCTAssertEqual(AppStrings.text(.agentCatalogNew, language: .japanese), "新規エージェント")
        XCTAssertEqual(AppStrings.text(.agentCatalogCreateTitle, language: .english), "New custom agent")
        XCTAssertEqual(AppStrings.text(.agentCatalogCreateTitle, language: .japanese), "新規カスタムエージェント")
        XCTAssertEqual(AppStrings.text(.agentCatalogKeyLabel, language: .english), "Key")
        XCTAssertEqual(AppStrings.text(.agentCatalogKeyLabel, language: .japanese), "Key")
        XCTAssertEqual(AppStrings.text(.agentCatalogCreate, language: .english), "Create")
        XCTAssertEqual(AppStrings.text(.agentCatalogCreate, language: .japanese), "作成")
        XCTAssertEqual(AppStrings.formatted(.agentCatalogDeleteTitle, language: .english,
                                            values: ["name": "Research helper"]),
                       "Delete agent “Research helper”?")
        XCTAssertEqual(AppStrings.formatted(.agentCatalogDeleteTitle, language: .japanese,
                                            values: ["name": "リサーチエージェント"]),
                       "エージェント「リサーチエージェント」を削除しますか？")
    }
}
