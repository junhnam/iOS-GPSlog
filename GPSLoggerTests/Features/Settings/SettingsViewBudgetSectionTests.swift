import XCTest
@testable import GPSLogger

/// S7-A2 のロジック単体テスト: 設定画面「API 使用状況」セクション。
///
/// テスト方針:
///   - SettingsView（SwiftUI ビュー）は直接インスタンス化しない。
///   - ApiUsageBudgetService のロジックと ApiBudgetPreset の挙動を検証する。
///   - 既存 286 テスト + 本テストで 回帰 0 件を維持する。
@MainActor
final class SettingsViewBudgetSectionTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var budgetService: ApiUsageBudgetService!

    override func setUp() async throws {
        try await super.setUp()
        suiteName = "SettingsViewBudgetSectionTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        XCTAssertNotNil(defaults)
        budgetService = ApiUsageBudgetService(defaults: defaults)
    }

    override func tearDown() async throws {
        budgetService = nil
        defaults?.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        try await super.tearDown()
    }

    // MARK: - (1) 初期状態：使用量は 0 / 上限はデフォルト 3000

    func test_initialState_usageIsZero_limitIsDefault() {
        for api in BudgetedApi.allCases {
            XCTAssertEqual(budgetService.usage(for: api), 0,
                           "\(api.rawValue) の初期使用量は 0 であること")
            XCTAssertEqual(budgetService.limit(for: api), ApiUsageBudgetService.defaultLimit,
                           "\(api.rawValue) の初期上限は defaultLimit(\(ApiUsageBudgetService.defaultLimit)) であること")
        }
    }

    // MARK: - (2) 上限到達判定：usage >= limit で isOver が true

    func test_isOver_whenUsageEqualsLimit() {
        // Google Places を上限ぴったりに設定
        budgetService.setLimit(for: .googlePlaces, value: 500)
        for _ in 0..<500 {
            budgetService.record(api: .googlePlaces)
        }

        let used = budgetService.usage(for: .googlePlaces)
        let lim  = budgetService.limit(for: .googlePlaces)
        // SettingsView の isOver 判定: used >= lim
        XCTAssertTrue(used >= lim, "使用量が上限に達したとき isOver は true")
    }

    // MARK: - (3) 上限変更：setLimit 後に limit が更新される

    func test_setLimit_updatesLimitValue() {
        budgetService.setLimit(for: .googleMapsSDK, value: 1_000)
        XCTAssertEqual(budgetService.limit(for: .googleMapsSDK), 1_000,
                       "setLimit 後に上限値が反映されること")
    }

    // MARK: - (4) 個別リセット：resetCounter(api:) で使用量が 0 に戻る

    func test_resetCounter_individual_resetsUsageToZero() {
        budgetService.record(api: .googleRoads, count: 100)
        XCTAssertEqual(budgetService.usage(for: .googleRoads), 100)

        budgetService.resetCounter(api: .googleRoads)

        XCTAssertEqual(budgetService.usage(for: .googleRoads), 0,
                       "個別リセット後の使用量は 0")
    }

    // MARK: - (5) 全 API リセット：resetCounter(api: nil) で全種別が 0 に戻る

    func test_resetCounter_all_resetsAllApisToZero() {
        budgetService.record(api: .googleMapsSDK, count: 10)
        budgetService.record(api: .googlePlaces, count: 20)
        budgetService.record(api: .googleRoads, count: 30)

        budgetService.resetCounter(api: nil)

        for api in BudgetedApi.allCases {
            XCTAssertEqual(budgetService.usage(for: api), 0,
                           "全リセット後の \(api.rawValue) 使用量は 0")
        }
    }

    // MARK: - (6) ApiBudgetPreset: matching(value:) がプリセット値を正しく返す

    func test_apiBudgetPreset_matching_returnsCorrectPreset() {
        XCTAssertEqual(ApiBudgetPreset.matching(value: 500),  .low)
        XCTAssertEqual(ApiBudgetPreset.matching(value: 1000), .medium)
        XCTAssertEqual(ApiBudgetPreset.matching(value: 3000), .standard)
        XCTAssertEqual(ApiBudgetPreset.matching(value: 5000), .high)
    }

    // MARK: - (7) ApiBudgetPreset: 一致しない値は .standard にフォールバック

    func test_apiBudgetPreset_matching_fallbackToStandardForUnknownValue() {
        XCTAssertEqual(ApiBudgetPreset.matching(value: 999),   .standard,
                       "未知のプリセット値は .standard にフォールバック")
        XCTAssertEqual(ApiBudgetPreset.matching(value: 9999),  .standard,
                       "未知のプリセット値は .standard にフォールバック")
    }
}
