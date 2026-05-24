import Foundation
import CoreLocation
import MapKit

/// 滞留地点に紐づく「お店 / 施設情報」を表す値（S3-007）。
///
/// `name` は MKLocalSearch / 逆ジオコーディングから得られた最も上位の候補。
/// `url` は Apple Maps SDK が返す `MKMapItem.url`（あれば）をそのまま String 化したもの。
/// `address` は `CLPlacemark` を組み立てた住所文字列（あれば）。
///
/// すべて Optional だが、少なくともどれか 1 つは値が入っていることを呼び出し側で期待してよい。
struct PlaceCandidate: Equatable {
    /// お店 / 施設名。例: 「スターバックス渋谷店」「東京駅」。
    let name: String?
    /// 詳細 URL。`MKMapItem.url` の値。Apple Maps の URL スキームになることが多い。
    let url: URL?
    /// 住所文字列。MKLocalSearch のヒットが無い場合の fallback で使う。
    let address: String?
}

/// Sprint 7 Phase A メモ（S7-A3）:
/// 本プロトコルは Phase B で `GooglePlacesProvider` を追加することで差し替え可能。
/// AppDependencyContainer 側の DI 切替のみで Apple → Google → 別プロバイダの
/// 切替が可能な設計を維持する。Apple 実装（PlaceLookupService）はリプレイス可能性の
/// 核として Phase A 完了後も削除しない。

/// PlaceLookupService の抽象化（S3-007 受け入れ条件）。
///
/// 実装差し替えのモック化を可能にし、ネットワーク失敗時の挙動をユニットテストでカバーする。
/// 純関数的なインタフェースだが、内部実装は Apple MapKit / CoreLocation の async API を呼ぶため
/// `async throws` で揃える。
///
/// Sprint 7 Phase A 拡張（S7-A5）— 上限到達時の挙動契約:
///   - 将来の Google 実装（Phase B で追加予定の `GooglePlacesProvider`）は、
///     `ApiUsageBudgetService` を `init(budgetService: ApiUsageBudgetService)` で受け取ること。
///   - `lookup(coordinate:)` 内で `budgetService.canUse(api: .googlePlaces)` が
///     `false` を返した場合は、即座に `nil` を返し Google Places API への実リクエストを
///     発行してはならない。
///   - 上限到達時の `nil` 戻り値は既存の `PlaceLookupService` の fallback 設計
///     （POI ヒット 0 件 → 逆ジオコーディング → 両方失敗時 nil）と整合しており、
///     `StayDetector` の `PinRecord` 生成は `placeName` / `placeURL` / `address` が
///     nil でも続行可能（Sprint 3〜6 で実装済み）。
///
/// Phase B 実装イメージ:
/// ```swift
/// struct GooglePlacesProvider: PlaceProviderProtocol {
///     let budgetService: ApiUsageBudgetService
///     init(budgetService: ApiUsageBudgetService) { self.budgetService = budgetService }
///     func lookup(coordinate: CLLocationCoordinate2D) async -> PlaceCandidate? {
///         guard budgetService.canUse(api: .googlePlaces) else { return nil }
///         // Google Places API 呼び出し
///         budgetService.record(api: .googlePlaces, count: 1)
///         // ...
///         return nil
///     }
/// }
/// ```
protocol PlaceProviderProtocol: Sendable {
    /// 指定座標の周辺から「お店 / 施設」候補を 1 件返す。
    /// - 検索結果が 1 件以上あれば最上位の `PlaceCandidate` を返す
    /// - 検索結果が 0 件なら逆ジオコーディングで住所のみ詰めた `PlaceCandidate` を返す
    /// - どちらも失敗（住所も取れない）した場合は nil を返す
    /// - ネットワークエラーやレート制限はエラーを throw せず、内部で握って nil もしくは住所のみで返す
    /// - 上限到達時（Budget 制御下の実装）は nil を返す（S7-A5 参照）
    func lookup(coordinate: CLLocationCoordinate2D) async -> PlaceCandidate?
}

/// MKLocalSearch（Apple MapKit 標準・無料・認証不要）を使って滞留地点周辺のお店情報を取得する（S3-007）。
///
/// Sprint 7 Phase A メモ（S7-A4）:
/// Apple 実装はリプレイス可能性の核。Phase B で `GooglePlacesProvider` を追加しても、
/// 本サービスは削除せず DI 切替の選択肢として残す。Google 実装の上限到達時 / 値上げ時に
/// `AppDependencyContainer` の DI 切替のみで Apple 実装に瞬時に戻せる。
///
/// 設計方針:
///   - 半径約 150m の正方形領域を `MKCoordinateRegion` で構築し POI + 住所を検索（S7-A6 拡大）
///   - 結果 0 件のときは `MKReverseGeocodingRequest` で住所だけ取得し fallback（S4-001）
///   - MKLocalSearch / MKReverseGeocodingRequest のレート制限・ネットワーク失敗時は throw せず nil 化
///   - `Sendable` 準拠の `actor` ではなく struct + async でシンプルに（状態を持たない）
///
/// LocationService から呼ぶ際は `await` で受け、StayDetector の PinRecord 生成直後に
/// PinRecord.placeName / placeURL に書き戻す。
struct PlaceLookupService: PlaceProviderProtocol {
    /// 検索する正方形領域のひとつの辺の長さ（メートル）。
    /// 半径約 150m の正方形版（S7-A6 拡大）。
    /// S6-012 で StayDetector を 100m radius に拡大した整合 /
    /// 駐車場→店、大型店内 GPS ジッターを救済 / S7-A6。
    private static let searchSpanMeters: CLLocationDistance = 300

    /// POI 検索担当。テスト時は差し替え可能。既定は MapKit の MKLocalSearch を呼ぶ実装。
    private let poiSearcher: any LocalSearchPerforming

    /// 逆ジオコーディング担当。テスト時は差し替え可能。
    private let geocoder: any GeocoderPerforming

    init(
        poiSearcher: any LocalSearchPerforming = AppleLocalSearcher(),
        geocoder: any GeocoderPerforming = AppleGeocoder()
    ) {
        self.poiSearcher = poiSearcher
        self.geocoder = geocoder
    }

    func lookup(coordinate: CLLocationCoordinate2D) async -> PlaceCandidate? {
        if let candidate = await searchPointOfInterest(at: coordinate) {
            return candidate
        }
        // POI ヒット 0 件: 逆ジオコーディングで住所のみ返す
        if let address = await reverseGeocode(coordinate: coordinate) {
            return PlaceCandidate(name: nil, url: nil, address: address)
        }
        return nil
    }

    // MARK: - Private

    /// POI を検索して 1 件返す。失敗・0 件は nil。
    private func searchPointOfInterest(at coordinate: CLLocationCoordinate2D) async -> PlaceCandidate? {
        let region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: Self.searchSpanMeters,
            longitudinalMeters: Self.searchSpanMeters
        )
        do {
            let candidates = try await poiSearcher.searchPOI(in: region)
            return candidates.first
        } catch {
            // レート制限 / ネットワーク失敗は握って nil。住所 fallback に進ませる。
            return nil
        }
    }

    /// 逆ジオコーディングで住所文字列を組み立てる。失敗は nil。
    private func reverseGeocode(coordinate: CLLocationCoordinate2D) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        do {
            return try await geocoder.reverseGeocode(location: location)
        } catch {
            return nil
        }
    }
}

/// CLPlacemark から住所文字列を組み立てる共有ヘルパー。
/// 「administrativeArea + locality + thoroughfare + subThoroughfare」を「 」区切りで連結。
/// 例: 「東京都 渋谷区 道玄坂 2-29-5」。
/// 全て nil なら nil を返す。
enum PlacemarkAddressFormatter {
    static func format(administrativeArea: String?,
                       locality: String?,
                       thoroughfare: String?,
                       subThoroughfare: String?) -> String? {
        let components: [String?] = [administrativeArea, locality, thoroughfare, subThoroughfare]
        let joined = components
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return joined.isEmpty ? nil : joined
    }

    static func format(_ placemark: CLPlacemark) -> String? {
        return format(administrativeArea: placemark.administrativeArea,
                      locality: placemark.locality,
                      thoroughfare: placemark.thoroughfare,
                      subThoroughfare: placemark.subThoroughfare)
    }
}

// MARK: - Test seam protocols

/// POI 検索の最小限のインタフェース。テストでモック差し替えできるよう抽象化する（S3-007）。
/// `MKLocalSearch.Response` は public init を持たないためテストでスタブできない。
/// よって戻り値を `[PlaceCandidate]` に揃え、本番実装側で MKMapItem -> PlaceCandidate へ変換する。
protocol LocalSearchPerforming: Sendable {
    func searchPOI(in region: MKCoordinateRegion) async throws -> [PlaceCandidate]
}

/// MKLocalSearch を `LocalSearchPerforming` として包む実装。
/// `MKLocalSearch.Request` を組み立てて start() を呼び、結果を PlaceCandidate に変換する。
///
/// Sprint 7 Phase A メモ（S7-A4）:
/// Apple 実装は無料・無制限で動作するため、Phase B で `GooglePlacesProvider` を
/// 追加した後もリプレイス可能性の核として残す。Google 実装の上限到達時 / 値上げ時に
/// `AppDependencyContainer` の DI 切替のみで Apple 実装に瞬時に戻せる。
///
/// 既存の `MKMapItem.address?.fullAddress` 経由の住所取得ロジック（S5-007 / QA-S4-001）
/// は変更しない。
///
/// S5-007: POI ヒット時にも `MKMapItem.address?.fullAddress` を `PlaceCandidate.address` に
/// 詰めることで、PinRecord.address に住所が書き戻される（QA-S4-002 解消）。
/// iOS 26 で `MKMapItem.placemark` は deprecated なため `MKMapItem.address: MKAddress?` を用いる
/// （ios26-api-changes.md #1 参照）。
struct AppleLocalSearcher: LocalSearchPerforming {
    func searchPOI(in region: MKCoordinateRegion) async throws -> [PlaceCandidate] {
        let request = Self.makeRequest(in: region)
        let search = MKLocalSearch(request: request)
        let response = try await search.start()
        return response.mapItems.map { item in
            PlaceCandidate(name: item.name,
                           url: item.url,
                           address: item.address?.fullAddress)
        }
    }

    /// `MKLocalSearch.Request` の組み立て純関数（テスト検証用に切り出し）。
    /// 住所のみ登録の小規模店もヒット可能にする / S7-A6。
    static func makeRequest(in region: MKCoordinateRegion) -> MKLocalSearch.Request {
        let request = MKLocalSearch.Request()
        request.region = region
        // 住所のみ登録の小規模店もヒット可能にする / S7-A6
        request.resultTypes = [.pointOfInterest, .address]
        return request
    }
}

/// 逆ジオコーディングの最小限のインタフェース。
/// 戻り値は組み立て済みの住所文字列 (`String?`) で、CLPlacemark 自体を直接扱わない。
/// CLPlacemark のインスタンス生成は iOS で `init()` が unavailable なためテストで stub できないので、
/// プロトコル境界では文字列に統一してテスト容易性を確保する（S3-007）。
protocol GeocoderPerforming: Sendable {
    func reverseGeocode(location: CLLocation) async throws -> String?
}

/// `MKReverseGeocodingRequest` を `GeocoderPerforming` として包む実装（S4-001 / QA-S4-001 修正）。
///
/// Sprint 7 Phase A メモ（S7-A4）:
/// Apple 実装は無料・無制限で動作するため、Phase B で `GooglePlacesProvider` を
/// 追加した後もリプレイス可能性の核として残す。Google 実装の上限到達時 / 値上げ時に
/// `AppDependencyContainer` の DI 切替のみで Apple 実装に瞬時に戻せる。
///
/// iOS 26 で `CLGeocoder` 全体が deprecated となったため、Apple 公式の置換 API
/// `MKReverseGeocodingRequest`（MapKit）を利用する。`mapItems` プロパティが
/// `[MKMapItem]` を返すため、先頭の `MKMapItem.address`（iOS 26 新 API）から
/// `MKAddress.fullAddress` を取得する。
///
/// 注意（QA-S4-001）:
///   - 当初実装では `MKMapItem.placemark` (CLPlacemark) を使っていたが、
///     `placemark` プロパティ自体が iOS 26 で deprecated（"Use location, address and
///     addressRepresentations instead"）。`MKMapItem.address: MKAddress?` への移行で
///     deprecated warning を解消する。
///   - フォールバックとして `addressRepresentations?.fullAddress(includingRegion:singleLine:)`
///     を使うことも可能だが、本サービスでは「日本語の住所文字列が 1 行で取れれば十分」
///     という要件のため `MKAddress.fullAddress` を採用する。
///
/// 旧 `CLGeocoder.cancelGeocode()` 相当のキャンセルは、async API 呼び出しを
/// `Task` で包んで `Task.cancel()` で中断するパターンに切替える（S4-001 技術メモ）。
/// 本ファイルの `AppleGeocoder.reverseGeocode(location:)` は単発の非同期呼び出しなので、
/// 呼び出し側（PlaceLookupService）が必要に応じて Task のキャンセルで中断する。
struct AppleGeocoder: GeocoderPerforming {
    func reverseGeocode(location: CLLocation) async throws -> String? {
        // MKReverseGeocodingRequest は失敗時の throw が起こり得るため、
        // GeocoderPerforming プロトコルが async throws である契約を維持する。
        guard let request = MKReverseGeocodingRequest(location: location) else {
            // 不正な座標（NaN 等）で nil 返しになるケースを安全側で握る。
            return nil
        }
        let mapItems = try await request.mapItems
        // QA-S4-001: 旧 `mapItems.first?.placemark` は iOS 26 で deprecated。
        // 新 API `MKMapItem.address: MKAddress?` の `fullAddress` を使う。
        return mapItems.first?.address?.fullAddress
    }
}
