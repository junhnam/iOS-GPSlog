import XCTest
@testable import GPSLogger

/// S7-A1: ApiUsageBudgetService の単体テスト。
///
/// 受け入れ条件 3 シナリオ:
///   1. カウンタ加算（初期 0 → record(5) → usage == 5）
///   2. 上限到達判定（上限 10 → 10 回 record → canUse == false）
///   3. 月初リセット（lastResetYearMonth を前月にセット → record 時にリセット発火 → usage == 1）
///
/// テストは各ケースで独立した UserDefaults スイートを使い、本番 UserDefaults.standard を汚さない。
@MainActor
final class ApiUsageBudgetServiceTests: XCTestCase {

    // MARK: - Helpers

    /// テストごとに独立したスイート名を生成する。
    private func makeSuiteName() -> String {
        "ApiUsageBudgetServiceTests-\(UUID().uuidString)"
    }

    /// `suiteName` に対して独立した UserDefaults を返す。
    /// テスト終了後に `removePersistentDomain` でクリーンアップすること。
    private func makeDefaults(suiteName: String) -> UserDefaults {
        let d = UserDefaults(suiteName: suiteName)!
        return d
    }

    // MARK: - シナリオ 1: カウンタ加算

    /// 初期状態 0 → record(api:.googlePlaces, count: 5) → usage(api:.googlePlaces) == 5
    func test_record_incrementsUsageCount_scenario1() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)

        // 初期状態は 0
        XCTAssertEqual(sut.usage(for: .googlePlaces), 0,
            "初期カウントは 0 であるべき（S7-A1 シナリオ 1）")

        // 5 件記録
        sut.record(api: .googlePlaces, count: 5)

        XCTAssertEqual(sut.usage(for: .googlePlaces), 5,
            "record(count:5) 後は usage == 5 であるべき（S7-A1 シナリオ 1）")
    }

    /// 複数 API 種別のカウントが互いに独立していることを検証する。
    func test_record_eachApiCountsIndependently() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)

        sut.record(api: .googlePlaces, count: 3)
        sut.record(api: .googleRoads, count: 7)

        XCTAssertEqual(sut.usage(for: .googlePlaces), 3,
            "googlePlaces は 3 件のみ記録されている（S7-A1）")
        XCTAssertEqual(sut.usage(for: .googleRoads), 7,
            "googleRoads は 7 件のみ記録されている（S7-A1）")
        XCTAssertEqual(sut.usage(for: .googleMapsSDK), 0,
            "googleMapsSDK は記録していないため 0（S7-A1）")
    }

    // MARK: - シナリオ 2: 上限到達判定

    /// 上限 10 設定 → 10 回 record → canUse == false
    func test_canUse_returnsFalse_whenLimitReached_scenario2() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)

        // 上限を 10 に設定
        sut.setLimit(for: .googlePlaces, value: 10)

        // 上限到達前は canUse == true
        XCTAssertTrue(sut.canUse(api: .googlePlaces),
            "上限未到達では canUse == true（S7-A1 シナリオ 2）")

        // 10 回記録（ちょうど上限に到達）
        sut.record(api: .googlePlaces, count: 10)

        // 上限到達後は canUse == false
        XCTAssertFalse(sut.canUse(api: .googlePlaces),
            "上限到達後は canUse == false であるべき（S7-A1 シナリオ 2）")
    }

    /// 上限超過後も記録は積み上がるが canUse は false を維持することを検証する。
    func test_canUse_staysFalse_whenCountExceedsLimit() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)
        sut.setLimit(for: .googleRoads, value: 5)
        sut.record(api: .googleRoads, count: 6)  // 超過

        XCTAssertFalse(sut.canUse(api: .googleRoads),
            "上限超過後も canUse == false を維持する（S7-A1）")
    }

    // MARK: - シナリオ 3: 月初リセット

    /// lastResetYearMonth を前月にセット → record 呼び出し時にリセット発火 → usage == 1
    func test_record_resetsCounterOnMonthChange_scenario3() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 「現在日時」を 2026-06-01 に固定するモックプロバイダ
        let juneFirst2026: Date = {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
            var comps = DateComponents()
            comps.year = 2026; comps.month = 6; comps.day = 1
            comps.hour = 0; comps.minute = 0; comps.second = 0
            return cal.date(from: comps)!
        }()

        // 前月 (2026-05) の記録が既に溜まった状態を再現する
        let sut = ApiUsageBudgetService(defaults: defaults,
                                         dateProvider: { juneFirst2026 })

        // 前月の lastResetYearMonth と count を直接 UserDefaults に書き込む（テスト用初期化）
        defaults.set("2026-05", forKey: "apiUsage.lastResetYearMonth")
        defaults.set(99, forKey: "apiUsage.googlePlaces.count")

        // record を呼ぶと月が変わっているため全カウンタがリセットされてから count: 1 が加算される
        sut.record(api: .googlePlaces, count: 1)

        XCTAssertEqual(sut.usage(for: .googlePlaces), 1,
            "月初リセット後は count がリセットされ、今回の 1 件のみ計上される（S7-A1 シナリオ 3）")

        // 他の API 種別もリセットされていることを確認
        XCTAssertEqual(sut.usage(for: .googleRoads), 0,
            "月初リセット時は全 API のカウントがリセットされる（S7-A1 シナリオ 3）")
    }

    // MARK: - 上限値の get/set

    /// デフォルト上限値が 3,000 であることを確認する。
    func test_limit_defaultIs3000() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)

        for api in BudgetedApi.allCases {
            XCTAssertEqual(sut.limit(for: api), ApiUsageBudgetService.defaultLimit,
                "\(api.rawValue) のデフォルト上限は 3,000（S7-A1）")
        }
    }

    /// setLimit/limit の往復が正しく動くことを確認する。
    func test_setLimit_persistsAndCanBeReadBack() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)
        sut.setLimit(for: .googleMapsSDK, value: 500)

        XCTAssertEqual(sut.limit(for: .googleMapsSDK), 500,
            "setLimit で設定した値が limit(for:) で返ってくる（S7-A1）")
    }

    // MARK: - resetCounter

    /// resetCounter(api:) が指定 API のカウントを 0 に戻すことを確認する。
    func test_resetCounter_specificApi_resetsOnlyThatApi() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)
        sut.record(api: .googlePlaces, count: 20)
        sut.record(api: .googleRoads, count: 15)

        sut.resetCounter(api: .googlePlaces)

        XCTAssertEqual(sut.usage(for: .googlePlaces), 0,
            "resetCounter で指定した API のカウントが 0 に戻る（S7-A1）")
        XCTAssertEqual(sut.usage(for: .googleRoads), 15,
            "resetCounter で指定していない API は変化しない（S7-A1）")
    }

    /// resetCounter(api: nil) が全 API のカウントを 0 に戻すことを確認する。
    func test_resetCounter_nilApi_resetsAllApis() {
        let suiteName = makeSuiteName()
        let defaults = makeDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sut = ApiUsageBudgetService(defaults: defaults)
        for api in BudgetedApi.allCases {
            sut.record(api: api, count: 10)
        }

        sut.resetCounter(api: nil)

        for api in BudgetedApi.allCases {
            XCTAssertEqual(sut.usage(for: api), 0,
                "resetCounter(api: nil) で \(api.rawValue) が 0 にリセットされる（S7-A1）")
        }
    }
}
