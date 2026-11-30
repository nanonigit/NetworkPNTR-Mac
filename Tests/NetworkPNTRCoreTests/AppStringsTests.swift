import XCTest
@testable import NetworkPNTRCore

final class AppStringsTests: XCTestCase {
    func testCompiledCatalogResolvesBothLanguagesForEveryShellKey() throws {
        for key in AppStringKey.allCases {
            for language in AppLanguage.allCases {
                let value = AppStrings.text(key, language: language)
                XCTAssertFalse(value.isEmpty)
                XCTAssertNotEqual(value, key.rawValue)
                XCTAssertFalse(value.unicodeScalars.contains { (0xAC00...0xD7AF).contains($0.value) })
            }
        }
        XCTAssertEqual(AppStrings.text(.runtime, language: .english), "Runtime")
        XCTAssertEqual(AppStrings.text(.runtime, language: .japanese), "実行環境")
        XCTAssertEqual(AppStrings.text(.language, language: .english), "Language")
        XCTAssertEqual(AppStrings.text(.language, language: .japanese), "言語")
        XCTAssertEqual(AppStrings.text(.findingUIReport, language: .english), "Detailed report")
        XCTAssertEqual(AppStrings.text(.findingUIReport, language: .japanese), "詳細レポート")
        XCTAssertEqual(AppStrings.text(.findingUIReportCopy, language: .english), "Copy")
        XCTAssertEqual(AppStrings.text(.findingUIReportCopy, language: .japanese), "コピー")
        XCTAssertEqual(AppStrings.text(.findingUIReportEmpty, language: .japanese), "詳細レポートはありません。")
    }
    func testFeatureTitlesCoverEntirePinnedCatalogAndPreserveUnknownContent() throws {
        let catalog = try FeatureCatalog.load()
        XCTAssertEqual(catalog.features.count, 21)
        for feature in catalog.features {
            XCTAssertNotNil(AppStrings.featureKey(feature.id))
            XCTAssertFalse(AppStrings.featureTitle(feature.id, fallback: "UNTRANSLATED", language: .japanese).contains("UNTRANSLATED"))
        }
        XCTAssertEqual(AppStrings.featureTitle("chat", fallback: "original", language: .english), "Chat")
        XCTAssertEqual(AppStrings.featureTitle("chat", fallback: "original", language: .japanese), "チャット")
        XCTAssertEqual(AppStrings.featureTitle("custom", fallback: "自定义 사용자 **literal**", language: .japanese), "自定义 사용자 **literal**")
    }
    func testTaskDetailTabsAndReportCopyMatchPinnedEnglishAndJapaneseText() {
        let tabs: [(AppStringKey, String, String)] = [
            (.taskDetailTabSessions, "Sessions", "セッション"),
            (.taskDetailTabOverview, "Overview", "概要"),
            (.taskDetailTabGraph, "Exploration path", "探索パス"),
            (.taskDetailTabBroadcast, "Broadcast", "ブロードキャスト"),
            (.taskDetailTabFindings, "Findings", "脆弱性"),
            (.taskDetailTabRetests, "Retests", "再検証"),
            (.taskDetailTabAssets, "Test assets", "テスト対象資産"),
            (.taskDetailTabCoverage, "Asset coverage graph", "資産カバレッジグラフ"),
            (.taskDetailTabIntercept, "Intercept approval", "インターセプト承認"),
            (.taskDetailTabReport, "Report", "レポート")
        ]
        for (key, english, japanese) in tabs {
            XCTAssertEqual(AppStrings.text(key, language: .english), english)
            XCTAssertEqual(AppStrings.text(key, language: .japanese), japanese)
        }
        XCTAssertEqual(AppStrings.text(.taskDetailReportCopy, language: .english), "Copy")
        XCTAssertEqual(AppStrings.text(.taskDetailReportCopy, language: .japanese), "コピー")
        XCTAssertEqual(AppStrings.text(.taskDetailReportEmpty, language: .japanese), "レポートがありません")
    }
    func testJapaneseFeatureNamesMatchObservedPinnedBrowserNavigation() {
        let expected = ["findings":"脆弱性", "traffic":"トラフィック", "llm-records":"LLM 履歴", "notify":"通知配信", "intercept":"インターセプトルール", "approvals":"承認履歴"]
        for (id, title) in expected {
            XCTAssertEqual(AppStrings.featureTitle(id, fallback: "untranslated", language: .japanese), title)
        }
    }
    func testPlannedFeatureKeepsVariableContentLiteralInBothLanguages() {
        for language in AppLanguage.allCases {
            let value = AppStrings.plannedFeature(phase: 4, path: "/fixture/%@/中文/한국어", language: language)
            XCTAssertTrue(value.contains("4"))
            XCTAssertTrue(value.contains("/fixture/%@/中文/한국어"))
        }
    }
    func testMissingJapaneseEntryFallsBackToEnglishAndUnknownKeyRemainsVisible() {
        XCTAssertEqual(AppStrings.lookup("shell.productName", language: .japanese), "NetworkPNTR Mac")
        XCTAssertEqual(AppStrings.lookup("missing.fixture.key", language: .japanese), "missing.fixture.key")
    }
}
