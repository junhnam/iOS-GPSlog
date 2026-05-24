import XCTest
import CoreLocation
@testable import GPSLogger

/// S7-A3: NoOpRouteSnapper の単体テスト。
///
/// 受け入れ条件 3 シナリオ:
///   1. 3 点入力 → 3 点がそのまま返る（順序維持・値完全一致）
///   2. 空配列入力 → 空配列が返る
///   3. 1 点だけの入力 → 同じ 1 点が返る
///
/// 検証観点:
///   - `NoOpRouteSnapper` は入力をそのまま返す（スナップ処理なし）
///   - nil は返さない（空配列は空配列として返す）
///   - 順序・座標値が変わらない
final class NoOpRouteSnapperTests: XCTestCase {

    private let sut = NoOpRouteSnapper()

    // MARK: - シナリオ 1: 3 点入力 → 3 点がそのまま返る

    /// 3 点入力した場合、同じ 3 点が順序・値を維持して返ることを検証する（S7-A3 シナリオ 1）。
    func test_snap_threePoints_returnsThreePointsUnchanged() async {
        let input: [CLLocationCoordinate2D] = [
            CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671),  // 東京駅付近
            CLLocationCoordinate2D(latitude: 35.6895, longitude: 139.6917),  // 渋谷駅付近
            CLLocationCoordinate2D(latitude: 35.7100, longitude: 139.8107),  // 亀有付近
        ]

        let result = await sut.snap(points: input)

        // nil ではない
        XCTAssertNotNil(result, "NoOpRouteSnapper は nil を返してはならない（S7-A3 シナリオ 1）")

        guard let output = result else { return }

        // 件数が一致する
        XCTAssertEqual(output.count, 3,
            "3 点入力に対して 3 点が返るべき（S7-A3 シナリオ 1）")

        // 順序・座標値が完全一致する
        for (index, (expected, actual)) in zip(input, output).enumerated() {
            XCTAssertEqual(actual.latitude, expected.latitude, accuracy: 1e-10,
                "index \(index) の latitude が変化している（S7-A3 シナリオ 1）")
            XCTAssertEqual(actual.longitude, expected.longitude, accuracy: 1e-10,
                "index \(index) の longitude が変化している（S7-A3 シナリオ 1）")
        }
    }

    // MARK: - シナリオ 2: 空配列入力 → 空配列が返る

    /// 空配列を入力した場合、空配列（nil ではなく）が返ることを検証する（S7-A3 シナリオ 2）。
    func test_snap_emptyArray_returnsEmptyArray() async {
        let input: [CLLocationCoordinate2D] = []

        let result = await sut.snap(points: input)

        XCTAssertNotNil(result, "空配列入力でも nil ではなく空配列が返るべき（S7-A3 シナリオ 2）")
        XCTAssertEqual(result?.count, 0,
            "空配列入力に対して空配列が返るべき（S7-A3 シナリオ 2）")
    }

    // MARK: - シナリオ 3: 1 点だけの入力 → 同じ 1 点が返る

    /// 1 点だけを入力した場合、同じ座標値を持つ 1 点が返ることを検証する（S7-A3 シナリオ 3）。
    func test_snap_singlePoint_returnsSamePoint() async {
        let input: [CLLocationCoordinate2D] = [
            CLLocationCoordinate2D(latitude: 34.6937, longitude: 135.5023),  // 大阪付近
        ]

        let result = await sut.snap(points: input)

        XCTAssertNotNil(result, "1 点入力でも nil ではなく 1 点が返るべき（S7-A3 シナリオ 3）")

        guard let output = result else { return }

        XCTAssertEqual(output.count, 1,
            "1 点入力に対して 1 点が返るべき（S7-A3 シナリオ 3）")
        XCTAssertEqual(output[0].latitude, input[0].latitude, accuracy: 1e-10,
            "latitude が変化している（S7-A3 シナリオ 3）")
        XCTAssertEqual(output[0].longitude, input[0].longitude, accuracy: 1e-10,
            "longitude が変化している（S7-A3 シナリオ 3）")
    }
}
