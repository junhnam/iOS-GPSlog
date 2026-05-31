import Foundation
import CoreLocation

/// Google → Apple の順で fallback する PlaceProvider 合成実装（S7-B3）。
///
/// 設計方針:
///   - primary が PlaceCandidate を返した場合 → そのまま返す（fallback は呼ばない）
///   - primary が nil を返した場合 → fallback を呼び、その結果を返す（nil を含む）
///   - 用途: `.automatic` モードで GooglePlacesProvider → PlaceLookupService の順で試行
///
/// Swift 6 strict concurrency 準拠:
///   - struct + Sendable: 状態を持たず、primary / fallback が PlaceProviderProtocol（Sendable）
///     に準拠していることでコンパイラが自動的に Sendable 適合を確認できる。
///   - primary / fallback を private let で保持し、mutation なし。
///
/// AppDependencyContainer への接続: S7-B3 の AppDependencyContainer.init 内で
/// `.automatic` モード時に生成される。
struct CompositePlaceProvider: PlaceProviderProtocol {

    private let primary: any PlaceProviderProtocol
    private let fallback: any PlaceProviderProtocol

    /// - Parameters:
    ///   - primary: 優先プロバイダ（Google 実装）。nil を返した場合に fallback に移る。
    ///   - fallback: 代替プロバイダ（Apple 実装）。primary が nil のとき呼ばれる。
    init(primary: any PlaceProviderProtocol, fallback: any PlaceProviderProtocol) {
        self.primary = primary
        self.fallback = fallback
    }

    /// primary → fallback の順で lookup を試行する（S7-B3）。
    ///
    /// - primary が非 nil を返した場合: 即座に返す（fallback は呼ばない / リクエスト節約）
    /// - primary が nil を返した場合: fallback を呼んでその結果を返す
    /// - 両方 nil の場合: nil を返す（呼び出し元 StayDetector が nil を許容する仕様）
    func lookup(coordinate: CLLocationCoordinate2D) async -> PlaceCandidate? {
        if let result = await primary.lookup(coordinate: coordinate) {
            return result
        }
        return await fallback.lookup(coordinate: coordinate)
    }
}
