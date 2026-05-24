import CoreLocation

/// 経路ポイントを道路にスナップする抽象プロトコル（S7-A3）。
///
/// 目的:
///   GPS で取得した緯度経度列を、実際の道路形状に沿ったポイント列に補正する（road snapping）。
///   現時点（Phase A / S7-A3）では `NoOpRouteSnapper` がデフォルト実装として使用される。
///   Phase C で Google Roads API 実装（`GoogleRoadsSnapper`）を差し込む受け口として設計する。
///
/// 差し替え余地:
///   - Phase C で `GoogleRoadsSnapper: RouteSnapperProtocol` を追加し、
///     `AppDependencyContainer` 側の DI 注入先を切り替えるだけで road snapping を有効化できる。
///   - Apple / Google のどちらの実装も同一インタフェースで扱えるため、プロバイダ変更時の
///     コード修正範囲を DI 設定のみに抑えることができる。
///
/// Swift 6 concurrency:
///   - `Sendable` 準拠を必須とする。実装型は struct（値型）または actor で定義すること。
///   - `CLLocationCoordinate2D` は値型（struct）のため Sendable として安全に渡せる。
protocol RouteSnapperProtocol: Sendable {
    /// 経路ポイント列を道路にスナップして返す。
    ///
    /// - Parameter points: スナップ対象の緯度経度列。
    /// - Returns: 道路にスナップされたポイント列。スナップできない / 無効化実装の場合は入力をそのまま返すか nil を返す。
    ///   nil が返された場合、呼び出し側はスナップなし（入力値のまま）として扱う。
    func snap(points: [CLLocationCoordinate2D]) async -> [CLLocationCoordinate2D]?
}
