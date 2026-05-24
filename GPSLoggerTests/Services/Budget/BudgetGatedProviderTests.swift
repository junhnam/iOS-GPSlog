import XCTest
import CoreLocation
@testable import GPSLogger

/// S7-A5: Budget 上限到達時に Google 実装（モック）が呼ばれないことを保証するテスト。
///
/// 検証シナリオ:
///   1. PlaceProvider: 上限到達済み状態で lookup() を呼んでも MockGooglePlacesProvider が
///      実際の検索処理を実行しない（callCount == 0）
///   2. RouteSnapper: 上限到達済み状態で snap() を呼んでも MockGoogleRoadsSnapper が
///      実際のスナップ処理を実行せず、入力ポイントがそのまま返る（callCount == 0）
///   3. 境界値: 上限未到達時は内部実装が正常に呼ばれる（callCount >= 1）
///
/// 目的:
///   Phase B / C で Google 実装を追加したとき、Budget 上限を超えた瞬間から
///   「1 リクエストも追加で発行されない」ことを機械的に保証する DI 構造の契約テスト。
///   本テスト自体では Google API への実リクエストは一切発行しない（Phase A 絶対原則）。
@MainActor
final class BudgetGatedProviderTests: XCTestCase {

    // MARK: - Helpers

    private func makeSuiteName() -> String {
        "BudgetGatedProviderTests-\(UUID().uuidString)"
    }

    /// 上限到達済み状態の ApiUsageBudgetService を生成する。
    /// setLimit(value: 10) → record(count: 10) で上限ちょうどに到達させる。
    private func makeExhaustedBudget(for api: BudgetedApi, suiteName: String) -> ApiUsageBudgetService {
        let defaults = UserDefaults(suiteName: suiteName)!
        let budget = ApiUsageBudgetService(defaults: defaults)
        budget.setLimit(for: api, value: 10)
        budget.record(api: api, count: 10)
        // canUse == false を確認（前提条件）
        assert(!budget.canUse(api: api), "テスト前提: 上限到達済みであること")
        return budget
    }

    /// 上限未到達状態の ApiUsageBudgetService を生成する。
    /// setLimit(value: 100) / count = 0 で余裕のある状態を作る。
    private func makeAvailableBudget(for api: BudgetedApi, suiteName: String) -> ApiUsageBudgetService {
        let defaults = UserDefaults(suiteName: suiteName)!
        let budget = ApiUsageBudgetService(defaults: defaults)
        budget.setLimit(for: api, value: 100)
        // count はデフォルト 0 なので canUse == true
        assert(budget.canUse(api: api), "テスト前提: 上限未到達であること")
        return budget
    }

    // MARK: - シナリオ 1: PlaceProvider 上限到達時に実装が呼ばれない

    /// 上限到達済み Budget を注入した MockGooglePlacesProvider は
    /// lookup() を呼んでも内部の searchPOI を実行しない（callCount == 0）（S7-A5 シナリオ 1）。
    func test_placeProvider_withExhaustedBudget_doesNotCallUpstream() async {
        let suiteName = makeSuiteName()
        defer {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }

        let budget = makeExhaustedBudget(for: .googlePlaces, suiteName: suiteName)
        let provider = MockGooglePlacesProvider(budget: budget)

        let coordinate = CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671)
        let result = await provider.lookup(coordinate: coordinate)

        // 上限到達時は nil を返す
        XCTAssertNil(result,
            "上限到達時の PlaceProvider は nil を返す（S7-A5 シナリオ 1）")

        // 内部実装（Google API 相当）は一切呼ばれていない
        XCTAssertEqual(provider.upstreamCallCount, 0,
            "上限到達時は Google 実装が 1 リクエストも呼ばれてはならない（S7-A5 シナリオ 1）")
    }

    // MARK: - シナリオ 2: RouteSnapper 上限到達時に実装が呼ばれず入力がそのまま返る

    /// 上限到達済み Budget を注入した MockGoogleRoadsSnapper は
    /// snap() を呼んでも内部のスナップ処理を実行せず、入力をそのまま返す（callCount == 0）（S7-A5 シナリオ 2）。
    func test_routeSnapper_withExhaustedBudget_doesNotCallUpstreamAndReturnsInputAsIs() async {
        let suiteName = makeSuiteName()
        defer {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }

        let budget = makeExhaustedBudget(for: .googleRoads, suiteName: suiteName)
        let snapper = MockGoogleRoadsSnapper(budget: budget)

        let input: [CLLocationCoordinate2D] = [
            CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671),
            CLLocationCoordinate2D(latitude: 35.6895, longitude: 139.6917),
        ]
        let result = await snapper.snap(points: input)

        // 上限到達時は入力をそのまま返す（地図描画を止めない）
        XCTAssertNotNil(result,
            "上限到達時の RouteSnapper は nil ではなく入力をそのまま返す（S7-A5 シナリオ 2）")

        if let output = result {
            XCTAssertEqual(output.count, input.count,
                "上限到達時は入力ポイント数がそのまま返る（S7-A5 シナリオ 2）")
            for (i, (expected, actual)) in zip(input, output).enumerated() {
                XCTAssertEqual(actual.latitude, expected.latitude, accuracy: 1e-10,
                    "index \(i) の latitude が変化している（S7-A5 シナリオ 2）")
                XCTAssertEqual(actual.longitude, expected.longitude, accuracy: 1e-10,
                    "index \(i) の longitude が変化している（S7-A5 シナリオ 2）")
            }
        }

        // 内部実装（Google Roads API 相当）は一切呼ばれていない
        XCTAssertEqual(snapper.upstreamCallCount, 0,
            "上限到達時は Google Roads 実装が 1 リクエストも呼ばれてはならない（S7-A5 シナリオ 2）")
    }

    // MARK: - シナリオ 3: 上限未到達時は内部実装が呼ばれる（境界値テスト）

    /// 上限未到達の Budget を注入した MockGooglePlacesProvider は
    /// lookup() で内部処理が呼ばれる（callCount >= 1）（S7-A5 シナリオ 3）。
    func test_placeProvider_withAvailableBudget_callsUpstream() async {
        let suiteName = makeSuiteName()
        defer {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }

        let budget = makeAvailableBudget(for: .googlePlaces, suiteName: suiteName)
        let provider = MockGooglePlacesProvider(budget: budget)

        let coordinate = CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671)
        _ = await provider.lookup(coordinate: coordinate)

        // 上限未到達時は内部実装が呼ばれる
        XCTAssertEqual(provider.upstreamCallCount, 1,
            "上限未到達時は Google 実装が内部処理を実行する（S7-A5 シナリオ 3 / 境界値）")
    }

    /// 上限未到達の Budget を注入した MockGoogleRoadsSnapper は
    /// snap() で内部処理が呼ばれる（callCount >= 1）（S7-A5 シナリオ 3）。
    func test_routeSnapper_withAvailableBudget_callsUpstream() async {
        let suiteName = makeSuiteName()
        defer {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }

        let budget = makeAvailableBudget(for: .googleRoads, suiteName: suiteName)
        let snapper = MockGoogleRoadsSnapper(budget: budget)

        let input: [CLLocationCoordinate2D] = [
            CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671),
        ]
        _ = await snapper.snap(points: input)

        // 上限未到達時は内部実装が呼ばれる
        XCTAssertEqual(snapper.upstreamCallCount, 1,
            "上限未到達時は Google Roads 実装が内部処理を実行する（S7-A5 シナリオ 3 / 境界値）")
    }
}

// MARK: - Mock Google Implementations（テスト用 stub）

/// Google Places API 実装のモック（S7-A5 テスト用）。
///
/// Budget 上限到達時（canUse == false）は即座に nil を返し、
/// 上流処理（Google API 相当）を一切実行しないことをテストで担保する。
///
/// Phase B で実装する `GooglePlacesProvider` の DI パターンを先行して示す参照実装でもある。
/// 実際の Google API 呼び出しは含まれておらず、このコードは一切の外部リクエストを発行しない。
///
/// @MainActor 隔離かつテストターゲット内限定のため @unchecked Sendable を付与する。
/// PlaceProviderProtocol が Sendable を要求するが、本モックはテスト内でのみ @MainActor 上で
/// 使用されるため実質スレッドセーフであり、@unchecked は安全。
@MainActor
private final class MockGooglePlacesProvider: PlaceProviderProtocol, @unchecked Sendable {

    let budget: ApiUsageBudgetService
    /// 上流処理（Google API 相当）の呼び出し回数カウンタ。
    /// `canUse == false` のときは 0 のまま維持される（これをテストで検証する）。
    private(set) var upstreamCallCount: Int = 0

    init(budget: ApiUsageBudgetService) {
        self.budget = budget
    }

    func lookup(coordinate: CLLocationCoordinate2D) async -> PlaceCandidate? {
        // Budget チェック: 上限到達時は即座に nil を返し Google API を呼ばない
        guard budget.canUse(api: .googlePlaces) else {
            return nil
        }
        // 上限未到達時のみ上流処理（Google API 相当）を実行する
        upstreamCallCount += 1
        budget.record(api: .googlePlaces, count: 1)
        // Phase B 実装イメージ: ここで Google Places API を呼ぶ
        // 本モックでは実際には何もしない（nil を返す）
        return nil
    }
}

/// Google Roads API 実装のモック（S7-A5 テスト用）。
///
/// Budget 上限到達時（canUse == false）は入力をそのまま返し、
/// 上流処理（Google Roads API 相当）を一切実行しないことをテストで担保する。
/// 入力をそのまま返す挙動は NoOpRouteSnapper と同一であり、地図描画を止めない。
///
/// Phase C で実装する `GoogleRoadsSnapper` の DI パターンを先行して示す参照実装でもある。
/// 実際の Google API 呼び出しは含まれておらず、このコードは一切の外部リクエストを発行しない。
///
/// @MainActor 隔離かつテストターゲット内限定のため @unchecked Sendable を付与する。
/// RouteSnapperProtocol が Sendable を要求するが、本モックはテスト内でのみ @MainActor 上で
/// 使用されるため実質スレッドセーフであり、@unchecked は安全。
@MainActor
private final class MockGoogleRoadsSnapper: RouteSnapperProtocol, @unchecked Sendable {

    let budget: ApiUsageBudgetService
    /// 上流処理（Google Roads API 相当）の呼び出し回数カウンタ。
    /// `canUse == false` のときは 0 のまま維持される（これをテストで検証する）。
    private(set) var upstreamCallCount: Int = 0

    init(budget: ApiUsageBudgetService) {
        self.budget = budget
    }

    func snap(points: [CLLocationCoordinate2D]) async -> [CLLocationCoordinate2D]? {
        // Budget チェック: 上限到達時は入力をそのまま返し Google API を呼ばない（地図描画を止めない）
        guard budget.canUse(api: .googleRoads) else {
            return points
        }
        // 上限未到達時のみ上流処理（Google Roads API 相当）を実行する
        upstreamCallCount += 1
        budget.record(api: .googleRoads, count: points.count)
        // Phase C 実装イメージ: ここで Google Roads API を呼ぶ
        // 本モックでは実際には何もしない（入力をそのまま返す）
        return points
    }
}
