import XCTest
import CoreLocation
@testable import GPSLogger

/// S7-B3: CompositePlaceProvider の単体テスト。
///
/// テスト対象シナリオ（Google API への実リクエスト 0 件 / Mock のみ）:
///   1. primary 成功: Google Mock が PlaceCandidate を返す → CompositePlaceProvider が同じ値を返す
///      - fallback は呼ばれない（callCount == 0 で機械的に担保）
///   2. primary nil: Google Mock が nil → fallback（Apple Mock）が PlaceCandidate を返す
///   3. 両方 nil: 両 Mock が nil → CompositePlaceProvider も nil を返す
@MainActor
final class CompositePlaceProviderTests: XCTestCase {

    private let testCoordinate = CLLocationCoordinate2D(latitude: 35.6762, longitude: 139.6503)

    private let sampleCandidate = PlaceCandidate(
        name: "テスト店舗",
        url: URL(string: "https://maps.google.com/?cid=99999"),
        address: "東京都渋谷区1-1-1"
    )

    // MARK: - テスト 1（primary 成功 / fallback 呼ばれない）

    /// primary が PlaceCandidate を返す → CompositePlaceProvider がその値を返し、fallback は呼ばれない（S7-B3 テスト 1）。
    func test_lookup_primarySucceeds_returnsPrimaryResultWithoutCallingFallback() async {
        let primaryMock = MockPlaceProvider(result: sampleCandidate)
        let fallbackMock = MockPlaceProvider(result: PlaceCandidate(
            name: "フォールバック店舗",
            url: nil,
            address: "大阪府1-1-1"
        ))

        let sut = CompositePlaceProvider(primary: primaryMock, fallback: fallbackMock)

        let result = await sut.lookup(coordinate: testCoordinate)

        // primary の結果が返される
        XCTAssertEqual(result?.name, "テスト店舗",
            "primary 成功時は primary の結果を返す（S7-B3 テスト 1）")
        XCTAssertEqual(result?.address, "東京都渋谷区1-1-1",
            "primary 成功時は primary の PlaceCandidate がそのまま返る（S7-B3 テスト 1）")

        // primary は 1 回呼ばれる
        XCTAssertEqual(primaryMock.callCount, 1,
            "primary は 1 回呼ばれる（S7-B3 テスト 1）")

        // fallback は 0 回（primary 成功なので fallback 不要）
        XCTAssertEqual(fallbackMock.callCount, 0,
            "primary 成功時は fallback は呼ばれない（S7-B3 テスト 1 / リクエスト節約）")
    }

    // MARK: - テスト 2（primary nil / fallback 成功）

    /// primary が nil → fallback が PlaceCandidate を返す → CompositePlaceProvider が fallback 結果を返す（S7-B3 テスト 2）。
    func test_lookup_primaryNil_callsFallbackAndReturnsFallbackResult() async {
        let primaryMock = MockPlaceProvider(result: nil)
        let fallbackMock = MockPlaceProvider(result: PlaceCandidate(
            name: "Apple フォールバック結果",
            url: nil,
            address: "京都府1-2-3"
        ))

        let sut = CompositePlaceProvider(primary: primaryMock, fallback: fallbackMock)

        let result = await sut.lookup(coordinate: testCoordinate)

        // fallback の結果が返される
        XCTAssertNotNil(result, "primary nil 時は fallback の結果を返す（S7-B3 テスト 2）")
        XCTAssertEqual(result?.name, "Apple フォールバック結果",
            "primary nil 時は fallback の PlaceCandidate が返る（S7-B3 テスト 2）")

        // primary は 1 回呼ばれる
        XCTAssertEqual(primaryMock.callCount, 1,
            "primary は 1 回呼ばれる（S7-B3 テスト 2）")

        // fallback も 1 回呼ばれる
        XCTAssertEqual(fallbackMock.callCount, 1,
            "primary nil 時は fallback が 1 回呼ばれる（S7-B3 テスト 2）")
    }

    // MARK: - テスト 3（両方 nil）

    /// primary も fallback も nil → CompositePlaceProvider も nil を返す（S7-B3 テスト 3）。
    func test_lookup_bothNil_returnsNil() async {
        let primaryMock = MockPlaceProvider(result: nil)
        let fallbackMock = MockPlaceProvider(result: nil)

        let sut = CompositePlaceProvider(primary: primaryMock, fallback: fallbackMock)

        let result = await sut.lookup(coordinate: testCoordinate)

        XCTAssertNil(result, "両方 nil のとき CompositePlaceProvider も nil を返す（S7-B3 テスト 3）")

        // 両方とも 1 回ずつ呼ばれる
        XCTAssertEqual(primaryMock.callCount, 1,
            "primary は 1 回呼ばれる（S7-B3 テスト 3）")
        XCTAssertEqual(fallbackMock.callCount, 1,
            "fallback も 1 回呼ばれる（S7-B3 テスト 3）")
    }
}

// MARK: - MockPlaceProvider

/// PlaceProviderProtocol のテスト用 Mock（S7-B3）。
///
/// init 時に result を受け取り、lookup が呼ばれるたびにその result を返す。
/// callCount で「何回呼ばれたか」を記録し、fallback の「呼ばれなかった」ことを機械的に担保する。
/// @MainActor 上でのみ使用するため @unchecked Sendable で Swift 6 要件を満たす。
@MainActor
final class MockPlaceProvider: PlaceProviderProtocol, @unchecked Sendable {

    private let result: PlaceCandidate?

    /// 呼び出し回数カウンタ（fallback が呼ばれないことを機械的に担保）。
    private(set) var callCount: Int = 0

    init(result: PlaceCandidate?) {
        self.result = result
    }

    func lookup(coordinate: CLLocationCoordinate2D) async -> PlaceCandidate? {
        callCount += 1
        return result
    }
}
