import CoreLocation

/// `RouteSnapperProtocol` の無効化実装（デフォルト DI 実装）（S7-A3）。
///
/// 役割:
///   - 入力ポイント列をそのまま返す（road snapping を行わない）。
///   - Google Roads API 実装（Phase C）が追加されるまでのデフォルト実装として機能する。
///   - この実装があることで、Google Roads SDK がなくてもビルド・テストが通る
///     （"null object pattern" / "無効化実装"）。
///
/// 使用場面:
///   - Phase A / B では `AppDependencyContainer` がこの `NoOpRouteSnapper` を注入する。
///   - Phase C で `GoogleRoadsSnapper` が実装されたら DI 設定のみ変更して差し替える。
///
/// `struct` で定義することで `Sendable` に自動準拠する（Swift 6 strict concurrency 準拠）。
struct NoOpRouteSnapper: RouteSnapperProtocol {
    /// 入力ポイント列をそのまま返す。
    ///
    /// - Parameter points: スナップ対象の緯度経度列（任意の件数）。
    /// - Returns: 入力と同一のポイント列（変換なし）。空配列の場合は空配列を返す。
    func snap(points: [CLLocationCoordinate2D]) async -> [CLLocationCoordinate2D]? {
        return points
    }
}
