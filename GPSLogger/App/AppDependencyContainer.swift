import Foundation
import SwiftData
import os

/// アプリ全体の依存性を組み立てる DIコンテナ（S6-002）。
///
/// Sprint 5 までは `RootView.init` に直接散らばっていた組立処理を 1 箇所に集約する。
///
/// 設計判断（Swift 6 strict concurrency）:
///   - `@MainActor final class` を採用する。
///     AppSettings / TripRepository / CloudUploadRetryQueue / CloudUploadCoordinator が
///     すべて `@MainActor` 隔離のため、`Sendable` 構造体ベースにすると
///     内部の参照型プロパティで `Sendable` 違反が生じる。
///     `@MainActor final class` なら全プロパティが `@MainActor` 内で生成・保持され、
///     Swift 6 でも警告なく参照できる。
///   - ObservableObject / @StateObject は使わない。Container はビューモデルではなく
///     依存の組立器。RootView は `let` で保持する。
///
/// イニシャライザ:
///   - `init()` — 本番経路。`PersistenceController.shared.container.mainContext` を使う。
///   - `init(container:settings:googleDriveService:)` — テスト経路。
///     inMemory コンテナ・カスタム AppSettings・Spy/Stub サービスを差し込める。
@MainActor
final class AppDependencyContainer {

    private static let logger = Logger(subsystem: "com.junhnam.gpslogger", category: "AppDependencyContainer")

    // MARK: - Core

    /// ModelContainer の強参照（SwiftData の落とし穴メモ #2 に従い明示的に保持）。
    let modelContainer: ModelContainer

    // MARK: - Shared Services

    let appSettings: AppSettings
    let repository: TripRepository
    let calendarService: CalendarSyncService
    let googleDriveService: GoogleDriveSyncService
    let placeLookupService: PlaceLookupService
    let cloudUploadRetryQueue: CloudUploadRetryQueue
    let cloudUploadCoordinator: CloudUploadCoordinator
    let databaseAutoCleanupService: DatabaseAutoCleanupService
    /// 後追い滞留検知サービス（S6-010 B 案）。
    let retroactiveStayDetector: RetroactiveStayDetector
    /// API 月間バジェット制御サービス（S7-A1）。
    let budgetService: ApiUsageBudgetService

    // MARK: - Place / Route Providers (S7-A5)

    /// 場所情報プロバイダ（S7-A5）。
    ///
    /// Phase A デフォルト: `PlaceLookupService`（Apple 実装 / Budget なし）。
    /// Phase B 切替点: `GooglePlacesProvider(budgetService: budgetService)` に差し替える。
    /// 切替は `AppDependencyContainer.init` の `placeProvider` プロパティ初期化行のみ変更すればよい。
    let placeProvider: any PlaceProviderProtocol

    /// 経路スナッパー（S7-A5）。
    ///
    /// Phase A デフォルト: `NoOpRouteSnapper`（入力をそのまま返す / Budget なし）。
    /// Phase C 切替点: `GoogleRoadsSnapper(budgetService: budgetService)` に差し替える。
    /// 切替は `AppDependencyContainer.init` の `routeSnapper` プロパティ初期化行のみ変更すればよい。
    let routeSnapper: any RouteSnapperProtocol

    let locationService: LocationService

    // MARK: - Providers (for SettingsView closures)

    let providers: [CloudProviderKind: any CloudStorageProvider]

    // MARK: - Production init

    /// 本番用イニシャライザ。すべての依存を本番実装で組み立てる。
    convenience init() {
        let container = PersistenceController.shared.container
        let driveService = GoogleDriveSyncService()
        self.init(
            modelContainer: container,
            settings: AppSettings(),
            googleDriveService: driveService
        )
    }

    // MARK: - DI init (for testing / overriding)

    /// テスト・カスタム経路用イニシャライザ。
    ///
    /// - Parameters:
    ///   - modelContainer: 使用する ModelContainer（inMemory コンテナを差し込める）。
    ///   - settings: 注入する AppSettings（テスト用 UserDefaults スイートを持つものを渡せる）。
    ///   - googleDriveService: GoogleDriveSyncService の実装（actor なので Spy 差し替えは別プロトコル経由が望ましいが、
    ///     本番と同インタフェースの GoogleDriveSyncService を受け取る形で統一する）。
    ///   - databaseAutoCleanupService: DB 自動消去サービス（S6-004）。nil = デフォルト実装を使う。
    ///   - budgetService: API 月間バジェット制御サービス（S7-A1）。nil = デフォルト実装を使う。
    ///   - placeProvider: 場所情報プロバイダ（S7-A5）。nil = PlaceLookupService（Apple 実装）を使う。
    ///     Phase B で GooglePlacesProvider に切り替える場合はこの引数に差し込む。
    ///   - routeSnapper: 経路スナッパー（S7-A5）。nil = NoOpRouteSnapper を使う。
    ///     Phase C で GoogleRoadsSnapper に切り替える場合はこの引数に差し込む。
    init(modelContainer: ModelContainer,
         settings: AppSettings,
         googleDriveService: GoogleDriveSyncService,
         databaseAutoCleanupService: DatabaseAutoCleanupService? = nil,
         budgetService: ApiUsageBudgetService? = nil,
         placeProvider: (any PlaceProviderProtocol)? = nil,
         routeSnapper: (any RouteSnapperProtocol)? = nil) {
        self.modelContainer = modelContainer

        let context = modelContainer.mainContext
        let repository = TripRepository(modelContext: context)
        let calendarService = CalendarSyncService(appSettings: settings)
        let placeLookupService = PlaceLookupService()
        let providers: [CloudProviderKind: any CloudStorageProvider] = [.googleDrive: googleDriveService]
        let retryQueue = CloudUploadRetryQueue(
            modelContext: context,
            tripRepository: repository,
            providers: providers,
            appSettings: settings
        )
        let coordinator = CloudUploadCoordinator(
            providers: providers,
            appSettings: settings,
            retryQueue: retryQueue
        )
        // S6-004: DatabaseAutoCleanupService。差し込み引数があればそちらを使い、
        // なければデフォルト実装（FileManager 計測）を生成する。
        let cleanupService = databaseAutoCleanupService
            ?? DatabaseAutoCleanupService(appSettings: settings, modelContext: context)
        // S7-A1: ApiUsageBudgetService。差し込み引数があればそちらを使い、
        // なければデフォルト実装（UserDefaults.standard）を生成する。
        let budgetSvc = budgetService ?? ApiUsageBudgetService()
        // S7-B3: PlaceProvider 選択ロジック（AppSettings.placeProviderMode に応じて切替）。
        // Phase A で整備した「いつでも差し替え可能」な構造（S7-A5）を実体化する。
        // API キーが取れない場合は強制的に Apple フォールバック（クラッシュ・エラー throw なし / ログのみ）。
        let resolvedPlaceProvider: any PlaceProviderProtocol = {
            if let explicit = placeProvider {
                // 引数で明示的に指定されたら最優先（テスト経路 / S7-A5 との後方互換性維持）
                return explicit
            }
            let apiKey = GoogleMapsConfiguration.loadAPIKey()
            let hasGoogleKey = (apiKey ?? "").isEmpty == false
            switch settings.placeProviderMode {
            case .apple:
                return placeLookupService
            case .google:
                guard hasGoogleKey else {
                    Self.logger.warning("Google Places API キー未設定のため Apple フォールバック動作")
                    return placeLookupService
                }
                return GooglePlacesProvider(budgetService: budgetSvc, apiKey: apiKey)
            case .automatic:
                guard hasGoogleKey else {
                    Self.logger.warning("Google Places API キー未設定のため Apple フォールバック動作")
                    return placeLookupService
                }
                return CompositePlaceProvider(
                    primary: GooglePlacesProvider(budgetService: budgetSvc, apiKey: apiKey),
                    fallback: placeLookupService
                )
            }
        }()
        // S7-A5: RouteSnapper。差し込み引数があればそちらを使い、
        // なければ NoOpRouteSnapper（素通し実装）を使う。
        // Phase C 切替点: routeSnapper に GoogleRoadsSnapper(budgetService: budgetSvc) を渡す。
        let resolvedRouteSnapper: any RouteSnapperProtocol = routeSnapper ?? NoOpRouteSnapper()
        // S6-010: RetroactiveStayDetector。デフォルト config（radius=30m / minDuration=600s）で生成。
        let retroactiveDetector = RetroactiveStayDetector()
        let locationService = LocationService(
            repository: repository,
            retroactiveStayDetector: retroactiveDetector,
            placeProvider: resolvedPlaceProvider,
            appSettings: settings,
            calendarSync: calendarService,
            cloudUploadCoordinator: coordinator,
            databaseAutoCleanup: cleanupService
        )

        self.appSettings = settings
        self.repository = repository
        self.calendarService = calendarService
        self.googleDriveService = googleDriveService
        self.placeLookupService = placeLookupService
        self.cloudUploadRetryQueue = retryQueue
        self.cloudUploadCoordinator = coordinator
        self.databaseAutoCleanupService = cleanupService
        self.budgetService = budgetSvc
        self.placeProvider = resolvedPlaceProvider
        self.routeSnapper = resolvedRouteSnapper
        self.retroactiveStayDetector = retroactiveDetector
        self.locationService = locationService
        self.providers = providers
    }
}
