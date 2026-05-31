import XCTest
import CoreLocation
@testable import GPSLogger

/// S7-B1: GooglePlacesProvider の単体テスト。
///
/// 受け入れ条件 4 シナリオ（テスト中は Google API への実リクエスト 0 件 / Mock のみ）:
///   1. 正常系: Mock が POI 1 件を含むレスポンスを返す → PlaceCandidate が正しく構築される
///   2. 上限到達: canUse=false → URLSession が 1 リクエストも呼ばれず nil 返し
///   3. HTTP エラー: Mock が 401 / 500 を返す → nil 返し（throw しない）
///   4. 空応答: places: [] → nil 返し
///
/// 追加テスト:
///   5. API キー未設定 → URLSession が 1 リクエストも呼ばれず nil 返し
///   6. FieldMask ヘッダが正しく付与されている（リクエスト inspection）
@MainActor
final class GooglePlacesProviderTests: XCTestCase {

    // MARK: - Helpers

    private func makeSuiteName() -> String {
        "GooglePlacesProviderTests-\(UUID().uuidString)"
    }

    /// 上限未到達状態の ApiUsageBudgetService を生成する。
    private func makeAvailableBudget(suiteName: String) -> ApiUsageBudgetService {
        let defaults = UserDefaults(suiteName: suiteName)!
        let budget = ApiUsageBudgetService(defaults: defaults)
        budget.setLimit(for: .googlePlaces, value: 100)
        assert(budget.canUse(api: .googlePlaces), "テスト前提: 上限未到達であること")
        return budget
    }

    /// 上限到達済み状態の ApiUsageBudgetService を生成する。
    private func makeExhaustedBudget(suiteName: String) -> ApiUsageBudgetService {
        let defaults = UserDefaults(suiteName: suiteName)!
        let budget = ApiUsageBudgetService(defaults: defaults)
        budget.setLimit(for: .googlePlaces, value: 10)
        budget.record(api: .googlePlaces, count: 10)
        assert(!budget.canUse(api: .googlePlaces), "テスト前提: 上限到達済みであること")
        return budget
    }

    private let testCoordinate = CLLocationCoordinate2D(latitude: 35.6586, longitude: 139.7454)

    // MARK: - テスト 1（正常系）

    /// Mock が POI 1 件を含むレスポンスを返す → PlaceCandidate が正しく構築される（S7-B1 テスト 1）。
    func test_lookup_withValidResponse_returnsPlaceCandidate() async {
        let suiteName = makeSuiteName()
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let budget = makeAvailableBudget(suiteName: suiteName)
        let mockClient = MockGooglePlacesHTTPClient()

        // 正常レスポンスをセット
        let responseJSON: [String: Any] = [
            "places": [
                [
                    "displayName": ["text": "渋谷スクランブルスクエア", "languageCode": "ja"],
                    "formattedAddress": "東京都渋谷区渋谷2-24-12",
                    "googleMapsUri": "https://maps.google.com/?cid=12345"
                ]
            ]
        ]
        mockClient.responseData = try! JSONSerialization.data(withJSONObject: responseJSON)
        mockClient.responseStatusCode = 200

        let sut = GooglePlacesProvider(
            budgetService: budget,
            apiKey: "test-api-key",
            httpClient: mockClient
        )

        let result = await sut.lookup(coordinate: testCoordinate)

        // PlaceCandidate が正しく構築されている
        XCTAssertNotNil(result, "正常系: PlaceCandidate が返される（S7-B1 テスト 1）")
        XCTAssertEqual(result?.name, "渋谷スクランブルスクエア",
            "displayName.text が PlaceCandidate.name に正しくマッピングされる（S7-B1 テスト 1）")
        XCTAssertEqual(result?.address, "東京都渋谷区渋谷2-24-12",
            "formattedAddress が PlaceCandidate.address に正しくマッピングされる（S7-B1 テスト 1）")
        XCTAssertEqual(result?.url, URL(string: "https://maps.google.com/?cid=12345"),
            "googleMapsUri が PlaceCandidate.url に正しく変換される（S7-B1 テスト 1）")

        // リクエストが 1 件送信されている
        XCTAssertEqual(mockClient.callCount, 1,
            "正常系: URLSession が 1 回呼ばれる（S7-B1 テスト 1）")

        // Budget がカウントされている
        XCTAssertEqual(budget.usage(for: .googlePlaces), 1,
            "正常系: Budget が 1 加算される（S7-B1 テスト 1）")
    }

    // MARK: - テスト 2（上限到達）

    /// Budget.canUse=false の状態 → URLSession が 1 リクエストも呼ばれず nil 返し（S7-B1 テスト 2）。
    func test_lookup_withExhaustedBudget_doesNotCallHTTPClientAndReturnsNil() async {
        let suiteName = makeSuiteName()
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let budget = makeExhaustedBudget(suiteName: suiteName)
        let mockClient = MockGooglePlacesHTTPClient()

        let sut = GooglePlacesProvider(
            budgetService: budget,
            apiKey: "test-api-key",
            httpClient: mockClient
        )

        let result = await sut.lookup(coordinate: testCoordinate)

        // nil が返される
        XCTAssertNil(result, "上限到達時は nil を返す（S7-B1 テスト 2）")

        // HTTPClient が 1 度も呼ばれていない（リクエスト発行 0 = 課金ゼロ原則）
        XCTAssertEqual(mockClient.callCount, 0,
            "上限到達時は URLSession が 0 回しか呼ばれない（S7-B1 テスト 2 / 課金ゼロ原則）")

        // Budget のカウントが増えていない（record されていない）
        XCTAssertEqual(budget.usage(for: .googlePlaces), 10,
            "上限到達時は Budget.record が呼ばれない（S7-B1 テスト 2）")
    }

    // MARK: - テスト 3（HTTP エラー）

    /// Mock が 401 を返す → nil 返し（throw しない）（S7-B1 テスト 3a）。
    func test_lookup_with401HTTPError_returnsNil() async {
        let suiteName = makeSuiteName()
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let budget = makeAvailableBudget(suiteName: suiteName)
        let mockClient = MockGooglePlacesHTTPClient()
        mockClient.responseData = Data()
        mockClient.responseStatusCode = 401

        let sut = GooglePlacesProvider(
            budgetService: budget,
            apiKey: "test-api-key",
            httpClient: mockClient
        )

        let result = await sut.lookup(coordinate: testCoordinate)

        XCTAssertNil(result, "HTTP 401 エラー時は nil を返す（S7-B1 テスト 3a）")
        // Budget はカウントされる（リクエスト発行済みのため実費基準）
        XCTAssertEqual(budget.usage(for: .googlePlaces), 1,
            "HTTP エラー時もリクエスト発行済みのため Budget に 1 カウントされる（S7-B1 テスト 3a）")
    }

    /// Mock が 500 を返す → nil 返し（throw しない）（S7-B1 テスト 3b）。
    func test_lookup_with500HTTPError_returnsNil() async {
        let suiteName = makeSuiteName()
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let budget = makeAvailableBudget(suiteName: suiteName)
        let mockClient = MockGooglePlacesHTTPClient()
        mockClient.responseData = Data()
        mockClient.responseStatusCode = 500

        let sut = GooglePlacesProvider(
            budgetService: budget,
            apiKey: "test-api-key",
            httpClient: mockClient
        )

        let result = await sut.lookup(coordinate: testCoordinate)

        XCTAssertNil(result, "HTTP 500 エラー時は nil を返す（S7-B1 テスト 3b）")
    }

    // MARK: - テスト 4（空応答）

    /// Mock が `{"places": []}` を返す → nil 返し（S7-B1 テスト 4）。
    func test_lookup_withEmptyPlacesResponse_returnsNil() async {
        let suiteName = makeSuiteName()
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let budget = makeAvailableBudget(suiteName: suiteName)
        let mockClient = MockGooglePlacesHTTPClient()
        let emptyResponse: [String: Any] = ["places": [[String: Any]]()]
        mockClient.responseData = try! JSONSerialization.data(withJSONObject: emptyResponse)
        mockClient.responseStatusCode = 200

        let sut = GooglePlacesProvider(
            budgetService: budget,
            apiKey: "test-api-key",
            httpClient: mockClient
        )

        let result = await sut.lookup(coordinate: testCoordinate)

        XCTAssertNil(result, "空の places 配列のとき nil を返す（S7-B1 テスト 4）")
    }

    // MARK: - テスト 5（API キー未設定）

    /// API キーが nil / 空文字 → URLSession が 1 リクエストも呼ばれず nil 返し（S7-B1 テスト 5）。
    func test_lookup_withMissingAPIKey_doesNotCallHTTPClientAndReturnsNil() async {
        let suiteName = makeSuiteName()
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let budget = makeAvailableBudget(suiteName: suiteName)
        let mockClient = MockGooglePlacesHTTPClient()

        let sut = GooglePlacesProvider(
            budgetService: budget,
            apiKey: nil,  // API キー未設定
            httpClient: mockClient
        )

        let result = await sut.lookup(coordinate: testCoordinate)

        XCTAssertNil(result, "API キー未設定時は nil を返す（S7-B1 テスト 5）")
        XCTAssertEqual(mockClient.callCount, 0,
            "API キー未設定時は URLSession が 0 回しか呼ばれない（S7-B1 テスト 5）")
    }

    // MARK: - テスト 6（FieldMask ヘッダ検証）

    /// リクエストに X-Goog-FieldMask ヘッダが正しく付与されている（S7-B1 テスト 6 / 課金ミス防止）。
    func test_lookup_requestContainsFieldMaskHeader() async {
        let suiteName = makeSuiteName()
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        let budget = makeAvailableBudget(suiteName: suiteName)
        let mockClient = MockGooglePlacesHTTPClient()
        // 応答は何でも OK（FieldMask ヘッダの検証が目的 / 空配列で nil 返しになる）
        let fieldMaskTestResponse: [String: Any] = ["places": [[String: Any]]()]
        mockClient.responseData = try! JSONSerialization.data(withJSONObject: fieldMaskTestResponse)
        mockClient.responseStatusCode = 200

        let sut = GooglePlacesProvider(
            budgetService: budget,
            apiKey: "test-api-key",
            httpClient: mockClient
        )

        _ = await sut.lookup(coordinate: testCoordinate)

        // FieldMask ヘッダが正しく付与されていることを検証（料金最小化の絶対条件）
        let capturedRequest = mockClient.lastRequest
        XCTAssertNotNil(capturedRequest, "リクエストが送信されている（S7-B1 テスト 6）")
        XCTAssertEqual(
            capturedRequest?.value(forHTTPHeaderField: "X-Goog-FieldMask"),
            "places.displayName,places.formattedAddress,places.googleMapsUri",
            "X-Goog-FieldMask ヘッダが正しく付与されている（S7-B1 テスト 6 / 課金ミス防止）"
        )
    }
}

// MARK: - MockGooglePlacesHTTPClient

/// テスト用モック HTTP クライアント（S7-B1）。
///
/// Google Places API への実リクエストを発行せず、
/// テストで設定したレスポンスを返す決定論的なフェイク。
/// @MainActor 上でのみ使用するため @unchecked Sendable で Swift 6 要件を満たす。
@MainActor
final class MockGooglePlacesHTTPClient: GooglePlacesHTTPClient, @unchecked Sendable {

    /// 返却するレスポンスデータ。
    var responseData: Data = Data()
    /// 返却する HTTP ステータスコード。
    var responseStatusCode: Int = 200
    /// 発生させるネットワークエラー（nil の場合はレスポンスを返す）。
    var networkError: Error? = nil
    /// 呼び出し回数カウンタ（上限到達時の 0 回呼び出しを機械的に担保）。
    private(set) var callCount: Int = 0
    /// 最後にキャプチャしたリクエスト（FieldMask ヘッダ検証用）。
    private(set) var lastRequest: URLRequest? = nil

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        callCount += 1
        lastRequest = request

        if let error = networkError {
            throw error
        }

        let url = request.url ?? URL(string: "https://places.googleapis.com/v1/places:searchNearby")!
        let response = HTTPURLResponse(
            url: url,
            statusCode: responseStatusCode,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
        return (responseData, response)
    }
}
