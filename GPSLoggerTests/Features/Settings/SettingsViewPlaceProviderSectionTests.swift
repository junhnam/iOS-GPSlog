import XCTest
@testable import GPSLogger

/// S7-B2 のロジック単体テスト: 設定画面「お店情報の取得元」セクション。
///
/// テスト方針:
///   - SettingsView（SwiftUI ビュー）は直接インスタンス化しない。
///   - PlaceProviderMode enum の挙動と AppSettings への反映を検証する。
///   - S7-A2 の SettingsViewBudgetSectionTests のパターンを踏襲。
///   - 既存 318 テスト + 本テストで 回帰 0 件を維持する。
@MainActor
final class SettingsViewPlaceProviderSectionTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        try await super.setUp()
        suiteName = "SettingsViewPlaceProviderSectionTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        XCTAssertNotNil(defaults)
    }

    override func tearDown() async throws {
        defaults?.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        try await super.tearDown()
    }

    // MARK: - テスト 4: Picker が 3 択を表示する（PlaceProviderMode.allCases の検証）

    /// SettingsView の Picker で全 3 モードが選択可能であることを確認する。
    /// allCases に apple / google / automatic の 3 件が含まれること。
    func test_placeProviderMode_allCases_hasThreeOptions() {
        let allCases = PlaceProviderMode.allCases
        XCTAssertEqual(allCases.count, 3, "Picker は 3 択（apple / google / automatic）を提供すること")
        XCTAssertTrue(allCases.contains(.apple),     "apple モードが存在すること")
        XCTAssertTrue(allCases.contains(.google),    "google モードが存在すること")
        XCTAssertTrue(allCases.contains(.automatic), "automatic モードが存在すること")
    }

    // MARK: - displayName の検証（Picker ラベル）

    /// 各モードの displayName が空文字列でないこと（UI ラベルとして機能する）。
    func test_placeProviderMode_displayNames_areNotEmpty() {
        for mode in PlaceProviderMode.allCases {
            XCTAssertFalse(mode.displayName.isEmpty,
                           "\(mode.rawValue) の displayName が空文字列でないこと")
        }
    }

    // MARK: - rawValue の検証（UserDefaults 互換性）

    /// rawValue が String で、バージョン跨ぎでも安定した文字列であること。
    func test_placeProviderMode_rawValues_areStableStrings() {
        XCTAssertEqual(PlaceProviderMode.apple.rawValue,     "apple")
        XCTAssertEqual(PlaceProviderMode.google.rawValue,    "google")
        XCTAssertEqual(PlaceProviderMode.automatic.rawValue, "automatic")
    }

    // MARK: - AppSettings への反映（Picker 選択が設定に反映される）

    /// Picker での選択が AppSettings.placeProviderMode に反映されることを検証する。
    /// SettingsView では $settings.placeProviderMode への Binding で更新されるため、
    /// AppSettings プロパティの書き込みが正しく機能することを確認する。
    func test_placeProviderMode_settingEachMode_reflectsInAppSettings() {
        let settings = AppSettings(defaults: defaults)

        // 初期値は .automatic
        XCTAssertEqual(settings.placeProviderMode, .automatic)

        // .apple に変更
        settings.placeProviderMode = .apple
        XCTAssertEqual(settings.placeProviderMode, .apple,
                       "placeProviderMode = .apple への変更が反映されること")

        // .google に変更
        settings.placeProviderMode = .google
        XCTAssertEqual(settings.placeProviderMode, .google,
                       "placeProviderMode = .google への変更が反映されること")

        // .automatic に戻す
        settings.placeProviderMode = .automatic
        XCTAssertEqual(settings.placeProviderMode, .automatic,
                       "placeProviderMode = .automatic に戻せること")
    }
}
