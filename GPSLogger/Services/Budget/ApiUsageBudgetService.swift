import Foundation

// MARK: - BudgetedApi

/// Google API の種別を表す enum（S7-A1）。
///
/// WARNING: rawValue は UserDefaults のキー名に使用される。
/// 既存データとの互換性が壊れるため、一度リリースした後に rawValue を変更してはならない。
/// 新しい API 種別を追加する場合は末尾に追加すること。
enum BudgetedApi: String, CaseIterable, Sendable {
    case googleMapsSDK
    case googlePlaces
    case googleRoads
    case other

    /// 設定画面（S7-A2）で表示する日本語ラベル。
    var displayName: String {
        switch self {
        case .googleMapsSDK: return "Google Maps SDK"
        case .googlePlaces:  return "Google Places"
        case .googleRoads:   return "Google Roads"
        case .other:         return "その他"
        }
    }
}

// MARK: - ApiUsageBudgetService

/// API 種別ごとに月間リクエスト数をカウントし、上限制御を行うサービス（S7-A1）。
///
/// 設計方針:
///   - `@MainActor final class` を採用する。設定画面（S7-A2）から同期的に表示する都合があり、
///     かつ AppSettings と同じアクター隔離に合わせることで Swift 6 警告を回避できる。
///   - 永続化は UserDefaults（軽量・SwiftData の @Model まで重くしない判断 / PO/SM 確認済み）。
///   - 月初リセットは lazy 方式。`record(api:count:)` 呼び出し時に年月を比較してリセットを発火。
///     起動時の能動チェックは行わない。
///   - テスト容易性のため `dateProvider` 引数で現在時刻のモック注入を受け付ける。
///
/// UserDefaults キー設計（名前空間 `apiUsage.*`）:
///   - `apiUsage.<apiName>.count`  … Int  / 当月の使用カウント
///   - `apiUsage.<apiName>.limit`  … Int  / 上限値（デフォルト 3000）
///   - `apiUsage.lastResetYearMonth` … String / 例: "2026-05"（JST 基準）
@MainActor
final class ApiUsageBudgetService: Sendable {

    // MARK: - Keys

    private enum Keys {
        static let lastResetYearMonth = "apiUsage.lastResetYearMonth"

        static func countKey(for api: BudgetedApi) -> String {
            "apiUsage.\(api.rawValue).count"
        }
        static func limitKey(for api: BudgetedApi) -> String {
            "apiUsage.\(api.rawValue).limit"
        }
    }

    // MARK: - Constants

    /// 月間リクエスト上限のデフォルト値。
    static let defaultLimit: Int = 3_000

    // MARK: - Dependencies

    private let defaults: UserDefaults
    /// 現在時刻プロバイダ。テスト時にモック Date を注入できる。
    private let dateProvider: @Sendable () -> Date

    // MARK: - Init

    /// - Parameters:
    ///   - defaults: 使用する UserDefaults（テストでは独立スイートを渡す）。
    ///   - dateProvider: 現在時刻プロバイダ。デフォルト `{ Date() }`（JST カレンダーで年月評価）。
    init(defaults: UserDefaults = .standard,
         dateProvider: @Sendable @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.dateProvider = dateProvider
        registerDefaults()
    }

    // MARK: - Private helpers

    /// UserDefaults に初期値を登録する。init 時に 1 回だけ呼ぶ。
    private func registerDefaults() {
        var registrations: [String: Any] = [:]
        for api in BudgetedApi.allCases {
            registrations[Keys.countKey(for: api)] = 0
            registrations[Keys.limitKey(for: api)] = Self.defaultLimit
        }
        defaults.register(defaults: registrations)
    }

    /// 現在の年月文字列（JST 基準 / 例: "2026-05"）を返す。
    private func currentYearMonth() -> String {
        var calendar = Calendar(identifier: .gregorian)
        // JST（Asia/Tokyo）基準で年月を評価する。
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
        let now = dateProvider()
        let components = calendar.dateComponents([.year, .month], from: now)
        let year = components.year ?? 0
        let month = components.month ?? 0
        return String(format: "%04d-%02d", year, month)
    }

    /// 月が変わっていれば全 API 種別のカウントをリセットし、lastResetYearMonth を更新する。
    /// `record(api:count:)` の先頭で呼ぶ（lazy リセット方式）。
    private func resetIfMonthChanged() {
        let current = currentYearMonth()
        let last = defaults.string(forKey: Keys.lastResetYearMonth) ?? ""
        guard current != last else { return }
        // 月が変わっていた場合は全種別のカウントを 0 にリセット
        for api in BudgetedApi.allCases {
            defaults.set(0, forKey: Keys.countKey(for: api))
        }
        defaults.set(current, forKey: Keys.lastResetYearMonth)
    }

    // MARK: - Public API

    /// 指定した API 種別をあと 1 リクエスト以上使用可能かを返す。
    ///
    /// - Parameter api: チェック対象の API 種別。
    /// - Returns: 使用カウント < 上限であれば `true`。上限到達またはオーバーなら `false`。
    func canUse(api: BudgetedApi) -> Bool {
        let used = defaults.integer(forKey: Keys.countKey(for: api))
        let lim = defaults.integer(forKey: Keys.limitKey(for: api))
        return used < lim
    }

    /// リクエストを記録する（使用カウントを加算する）。
    ///
    /// 月が変わっていた場合は全 API のカウントをリセットしてから加算する（lazy リセット方式）。
    ///
    /// - Parameters:
    ///   - api: カウントを加算する API 種別。
    ///   - count: 加算量。デフォルト 1。
    func record(api: BudgetedApi, count: Int = 1) {
        resetIfMonthChanged()
        let key = Keys.countKey(for: api)
        let current = defaults.integer(forKey: key)
        defaults.set(current + count, forKey: key)
    }

    /// 指定した API 種別の現在の使用カウントを返す。
    ///
    /// - Parameter api: 対象の API 種別。
    /// - Returns: 当月の使用リクエスト数。
    func usage(for api: BudgetedApi) -> Int {
        defaults.integer(forKey: Keys.countKey(for: api))
    }

    /// 指定した API 種別の上限値を返す。
    ///
    /// - Parameter api: 対象の API 種別。
    /// - Returns: 月間上限リクエスト数。デフォルト 3,000。
    func limit(for api: BudgetedApi) -> Int {
        defaults.integer(forKey: Keys.limitKey(for: api))
    }

    /// 指定した API 種別の上限値を設定する。
    ///
    /// - Parameters:
    ///   - api: 対象の API 種別。
    ///   - value: 新しい上限値（0 以上）。
    func setLimit(for api: BudgetedApi, value: Int) {
        defaults.set(max(0, value), forKey: Keys.limitKey(for: api))
    }

    /// 指定した API 種別のカウントを 0 にリセットする（テスト用 / S7-A2 のリセットボタンから呼ぶ）。
    ///
    /// - Parameter api: リセット対象の API 種別。nil の場合は全種別をリセットする。
    func resetCounter(api: BudgetedApi?) {
        if let api {
            defaults.set(0, forKey: Keys.countKey(for: api))
        } else {
            for a in BudgetedApi.allCases {
                defaults.set(0, forKey: Keys.countKey(for: a))
            }
        }
    }
}
