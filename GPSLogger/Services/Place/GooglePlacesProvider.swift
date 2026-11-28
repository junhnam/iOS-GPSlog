import Foundation
import CoreLocation
import os

/// Google Places API (New) の Nearby Search エンドポイントを使って
/// 滞留地点周辺のお店情報を取得する `PlaceProviderProtocol` 実装（S7-B1）。
///
/// 設計方針:
///   - 公式 SDK を導入せず、自前 URLSession で REST を叩く
///     （`GoogleDriveSyncService` / Sprint 5 と同方針 / バイナリサイズ削減 / Swift 6 整合）
///   - FieldMask 必須（`places.displayName,places.formattedAddress,places.googleMapsUri`）
///     指定漏れ = 全フィールド料金になるため絶対省略禁止
///   - `ApiUsageBudgetService` 統合: 上限到達時はリクエスト発行ゼロ（課金ゼロ原則）
///   - エラー時は throw せず nil 返し（PlaceProviderProtocol 契約）
///   - Swift 6 strict concurrency 準拠（Sendable struct / let で不変性を担保）
///
/// Apple fallback との関係:
///   - 本サービスが nil を返した場合、呼び出し元（CompositePlaceProvider / S7-B3）が
///     `PlaceLookupService`（Apple 実装）にフォールバックする
///   - Apple 実装は削除しない（リプレイス可能性の核 / Phase A.4 / S7-A4）
///
/// AppDependencyContainer への接続は S7-B3 で行う（本チケットはプロバイダ単体のみ）。
struct GooglePlacesProvider: PlaceProviderProtocol {

    // MARK: - Constants

    /// Nearby Search エンドポイント URL。
    private static let endpoint = URL(string: "https://places.googleapis.com/v1/places:searchNearby")!

    /// 検索半径（メートル）。Apple 実装の `searchSpanMeters/2 = 150m` と整合（S7-A6 / S7-B1）。
    private static let searchRadiusMeters: Double = 150.0

    /// 取得する最大件数。コスト最小化のため 1 件のみ（Apple 実装と挙動を揃える）。
    private static let maxResultCount: Int = 1

    /// 取得するフィールド一覧（FieldMask / 料金最小化の絶対条件）。
    /// 指定漏れは全フィールド料金（数倍〜十数倍の単価）になるため省略禁止。
    private static let fieldMask = "places.displayName,places.formattedAddress,places.googleMapsUri"

    // MARK: - Dependencies

    private let budgetService: ApiUsageBudgetService
    private let apiKey: String?
    private let httpClient: any GooglePlacesHTTPClient
    private let logger = Logger(subsystem: "com.junhnam.gpslogger", category: "GooglePlacesProvider")

    // MARK: - Init

    /// - Parameters:
    ///   - budgetService: API 使用量管理サービス。上限到達時はリクエストを発行しない。
    ///   - apiKey: Google API キー。`nil` または空文字の場合は即 nil 返し。
    ///   - httpClient: HTTP クライアント。テスト時はモック実装を差し込む。
    init(
        budgetService: ApiUsageBudgetService,
        apiKey: String? = GoogleMapsConfiguration.loadAPIKey(),
        httpClient: any GooglePlacesHTTPClient = LiveGooglePlacesHTTPClient()
    ) {
        self.budgetService = budgetService
        self.apiKey = apiKey
        self.httpClient = httpClient
    }

    // MARK: - PlaceProviderProtocol

    /// 指定座標の周辺から Google Places API でお店情報を 1 件返す（S7-B1）。
    ///
    /// - 上限到達時: リクエスト発行ゼロで即 nil 返し（課金ゼロ原則）
    /// - API キー未設定時: 即 nil 返し
    /// - HTTP エラー / JSON parse 失敗: ログを出して nil 返し（throw しない）
    /// - 空応答（places: []）: nil 返し（PlaceLookupService の住所 fallback に任せる）
    func lookup(coordinate: CLLocationCoordinate2D) async -> PlaceCandidate? {
        // 1. API キーチェック
        guard let apiKey, !apiKey.isEmpty else {
            logger.warning("GooglePlaces: API キー未設定。Apple fallback に任せる。")
            return nil
        }

        // 2. Budget チェック（上限到達なら即 nil / リクエスト発行ゼロを機械的に担保）
        let canUse = await MainActor.run { budgetService.canUse(api: .googlePlaces) }
        guard canUse else {
            logger.info("GooglePlaces: 月間上限到達。Apple fallback に任せる。")
            return nil
        }

        // 3. リクエスト構築
        let request = buildRequest(apiKey: apiKey, coordinate: coordinate)

        // 4. 使用カウント加算（発行直前 / 失敗でも実費基準なのでカウントする）
        await MainActor.run { budgetService.record(api: .googlePlaces, count: 1) }

        // 5. HTTP リクエスト送信
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await httpClient.data(for: request)
        } catch {
            logger.error("GooglePlaces: ネットワークエラー: \(error.localizedDescription)")
            return nil
        }

        // 6. HTTP ステータスチェック
        if let http = response as? HTTPURLResponse,
           !(200..<300).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? "(no body)"
            logger.error("GooglePlaces: HTTP \(http.statusCode): \(body)")
            return nil
        }

        // 7. JSON パース
        return parseResponse(data: data)
    }

    // MARK: - Private

    /// Places API Nearby Search リクエストを組み立てる（FieldMask 必須）。
    private func buildRequest(apiKey: String, coordinate: CLLocationCoordinate2D) -> URLRequest {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            request.setValue(bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        }
        // FieldMask 必須: 指定漏れは全フィールド料金になるため省略禁止
        request.setValue(Self.fieldMask, forHTTPHeaderField: "X-Goog-FieldMask")

        let body: [String: Any] = [
            "maxResultCount": Self.maxResultCount,
            "locationRestriction": [
                "circle": [
                    "center": [
                        "latitude": coordinate.latitude,
                        "longitude": coordinate.longitude
                    ],
                    "radius": Self.searchRadiusMeters
                ]
            ]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// JSON レスポンスをパースして `PlaceCandidate` を返す。
    /// `places` 配列が空 or パース失敗の場合は nil を返す。
    private func parseResponse(data: Data) -> PlaceCandidate? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let places = json["places"] as? [[String: Any]],
              let first = places.first else {
            // places キーなし / 空配列 → nil（住所 fallback に任せる）
            return nil
        }

        // displayName.text から店舗名を取得
        let name = (first["displayName"] as? [String: Any])?["text"] as? String
        let address = first["formattedAddress"] as? String
        let urlString = first["googleMapsUri"] as? String
        let url = urlString.flatMap(URL.init(string:))

        // 全フィールドが nil の場合は意味がないため nil 返し
        guard name != nil || address != nil || url != nil else {
            logger.warning("GooglePlaces: レスポンスに有効なフィールドなし。nil 返し。")
            return nil
        }

        return PlaceCandidate(name: name, url: url, address: address)
    }
}

// MARK: - HTTP Client Protocol（テスト seam）

/// HTTP 通信の最小限のインタフェース（S7-B1 テスト seam）。
/// 本番は URLSession で Google Places API を叩く `LiveGooglePlacesHTTPClient`、
/// テストでは決定論的なモックを差し込む。
protocol GooglePlacesHTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

// MARK: - Live Implementation

/// 本番用 HTTP クライアント。`URLSession` で Google Places API を叩く。
struct LiveGooglePlacesHTTPClient: GooglePlacesHTTPClient {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}
