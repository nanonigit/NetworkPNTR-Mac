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
    func testTaskDetailControlsAndLLMChainMatchPinnedEnglishAndJapaneseText() {
        let strings: [(AppStringKey, String, String)] = [
            (.taskDetailControlPaused, "Exploration paused", "探索を一時停止しました"),
            (.taskDetailControlResumed, "Exploration resumed", "探索を再開しました"),
            (.taskDetailArchiveTrigger, "Archive task", "タスクをアーカイブ"),
            (.taskDetailArchiveDisabledQueued, "Queued tasks must be paused first", "待機中のタスクは、先に一時停止する必要があります"),
            (.taskDetailLLMControlAria, "View or switch task LLM configuration", "タスクの LLM 設定を表示または切り替え"),
            (.taskDetailLLMChainTitle, "Task LLM configuration chain", "タスクの LLM 設定チェーン"),
            (.taskDetailLLMSaveReset, "Save and reset", "保存してリセット"),
            (.taskLLMChainSearchPlaceholder, "Search for an LLM profile to add", "LLM 設定を検索して追加"),
            (.taskLLMChainCurrentProfile, "Current profile", "現在の設定"),
            (.taskLLMChainSkippedTitle, "Profiles before the current cursor aren't chosen as automatic failover targets", "現在のカーソルより前の設定は、自動フェイルオーバーの対象として選択されません")
        ]
        for (key, english, japanese) in strings {
            XCTAssertEqual(AppStrings.text(key, language: .english), english)
            XCTAssertEqual(AppStrings.text(key, language: .japanese), japanese)
        }
        XCTAssertEqual(AppStrings.formatted(.taskDetailLLMBackupCount, language: .english, values: ["count": "2"]), "2 backups")
        XCTAssertEqual(AppStrings.formatted(.taskLLMChainBackup, language: .japanese, values: ["n": "2"]), "予備 2")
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
