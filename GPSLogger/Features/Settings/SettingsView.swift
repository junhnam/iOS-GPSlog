import SwiftUI

/// 設定画面（S3-001 / S3-002 / S3-004 / S4-004 / S4-007 / S5-003 / S5-004 / S7-A2）。
///
/// 構造:
///   - 「自宅」セクション: 登録済みの自宅情報表示 + 登録/解除ボタン（S3-002）
///   - 「記録モード」セクション: 常時 / トリガーの Picker（S3-004）
///   - 「カレンダー同期」セクション: 同期 ON/OFF + 対象カレンダー選択（S4-004）
///   - 「データ」セクション: クラウド同期先 + 自動同期 ON/OFF + エクスポート（S5-003/S5-004/S4-007）
///   - 「API 使用状況」セクション: 月間使用量 / 上限 / 進捗バー + リセット UI（S7-A2）
///
/// アーキテクチャ:
///   - `AppSettings` を `@Bindable` で受け取り、UI 操作で直接プロパティを更新
///     → AppSettings 内の didSet が UserDefaults に書き戻す
///   - 自宅登録 UI は `HomeRegistrationView` をシート表示（S3-002 で詳細実装）
///   - カレンダー選択 UI は `CalendarPickerView` を NavigationLink で開く（S4-004）
///   - クラウド同期先 UI は `CloudStoragePickerView` を NavigationLink で開く（S5-003）
///   - エクスポート UI は `ExportView` を NavigationLink で開く（S4-007）
struct SettingsView: View {
    /// アプリ全体で共有される `AppSettings`。RootView から `@Environment` 経由で受け取る。
    @Bindable var settings: AppSettings

    /// CalendarSyncService を `@MainActor` プロパティとして注入（S4-004）。
    /// テスト時は CalendarProviderProtocol のフェイクを内包したサービスを差し込む。
    let calendarService: CalendarSyncService

    /// Google Drive 認証状態確認クロージャ（S5-003）。
    /// CloudStoragePickerView へ橋渡しする。テスト時はフェイクに差し替え可能。
    let isCloudProviderAuthenticated: @MainActor () async -> Bool

    /// クラウド認証フロー起動クロージャ（S5-003）。
    let authenticateCloudProvider: @MainActor (_ kind: CloudProviderKind) async throws -> Void

    /// クラウドサインアウトクロージャ（S5-003）。
    let signOutCloudProvider: @MainActor (_ kind: CloudProviderKind) -> Void

    /// 認証済みラベル取得クロージャ（S5-003）。
    let cloudAuthenticatedLabel: @MainActor (_ kind: CloudProviderKind) async -> String?

    /// 今日の TripRecord を CSV に書き出して URL を返すクロージャ（S4-007）。
    /// ExportView へ橋渡しする。
    let exportTodayTrip: @MainActor () async throws -> URL?

    /// 全期間の TripRecord を CSV に書き出して URL を返すクロージャ（S4-007）。
    let exportAllTrips: @MainActor () async throws -> URL?

    /// 永続化されている TripRecord の件数（S4-007: disabled 制御用）。
    let tripCount: @MainActor () -> Int

    /// DB クリア画面で使用する TripRepository（S6-003）。
    /// 設定画面から DBClearView に渡すために保持する。
    let tripRepository: TripRepository

    /// API 月間バジェット制御サービス（S7-A2）。
    /// 使用量 / 上限の参照および上限変更・カウンタリセットに使用する。
    /// S7-A5 完了後に DI 経由の本格注入に切り替える。
    let budgetService: ApiUsageBudgetService

    /// 自宅登録シートの開閉状態。
    @State private var showingHomeRegistration: Bool = false

    /// カレンダー権限拒否時のアラート文言（S4-004）。nil = 表示しない。
    @State private var calendarPermissionAlert: String?

    /// 権限要求中の二重起動防止フラグ（S4-004）。
    @State private var isRequestingCalendarPermission: Bool = false

    // MARK: - API 使用状況セクション用状態（S7-A2）

    /// API 種別ごとのリセット確認アラート表示フラグ。nil = 表示しない。
    @State private var resetConfirmationApi: BudgetedApi?

    /// 全 API 一括リセットの確認アラート表示フラグ（S7-A2）。
    @State private var showingResetAllConfirmation: Bool = false

    var body: some View {
        Form {
            homeSection
            recordingModeSection
            calendarSyncSection
            dataSection
            placeProviderSection
            apiBudgetSection
        }
        .navigationTitle("設定")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingHomeRegistration) {
            NavigationStack {
                HomeRegistrationView(settings: settings) {
                    showingHomeRegistration = false
                }
            }
        }
        .alert("カレンダー権限が必要です",
               isPresented: Binding(
                   get: { calendarPermissionAlert != nil },
                   set: { if !$0 { calendarPermissionAlert = nil } }
               ),
               actions: {
                   Button("OK", role: .cancel) { calendarPermissionAlert = nil }
               },
               message: {
                   if let message = calendarPermissionAlert {
                       Text(message)
                   }
               })
        // S7-A2: 個別 API リセット確認アラート
        .alert(
            "カウンタをリセット",
            isPresented: Binding(
                get: { resetConfirmationApi != nil },
                set: { if !$0 { resetConfirmationApi = nil } }
            ),
            actions: {
                Button("リセット", role: .destructive) {
                    if let api = resetConfirmationApi {
                        budgetService.resetCounter(api: api)
                    }
                    resetConfirmationApi = nil
                }
                Button("キャンセル", role: .cancel) {
                    resetConfirmationApi = nil
                }
            },
            message: {
                if let api = resetConfirmationApi {
                    Text("\(api.displayName) の今月の使用カウントを 0 にリセットします。")
                }
            }
        )
        // S7-A2: 全 API 一括リセット確認アラート
        .alert(
            "全 API のカウンタをリセット",
            isPresented: $showingResetAllConfirmation,
            actions: {
                Button("すべてリセット", role: .destructive) {
                    budgetService.resetCounter(api: nil)
                }
                Button("キャンセル", role: .cancel) {}
            },
            message: {
                Text("すべての API の今月の使用カウントを 0 にリセットします。")
            }
        )
    }

    // MARK: - 自宅セクション（S3-002）

    @ViewBuilder
    private var homeSection: some View {
        Section {
            if let home = settings.homeLocation {
                // 登録済み: 住所 / 緯度経度 / 半径を表示
                if let address = home.address, !address.isEmpty {
                    LabeledContent("住所", value: address)
                } else {
                    LabeledContent("住所", value: "（未取得）")
                }
                LabeledContent("緯度経度",
                               value: String(format: "%.5f, %.5f", home.latitude, home.longitude))
                LabeledContent("半径",
                               value: String(format: "%.0f m", settings.homeRadiusMeters))

                Button("自宅を変更") {
                    showingHomeRegistration = true
                }
                Button("自宅を解除", role: .destructive) {
                    settings.homeLocation = nil
                }
            } else {
                // 未登録: 説明 + 登録ボタン
                Text("自宅を登録すると、自宅にいる間は GPS 記録を停止して電池を節約できます。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("自宅を登録") {
                    showingHomeRegistration = true
                }
            }
        } header: {
            Text("自宅")
        } footer: {
            Text("自宅判定の詳細は今後のスプリントで拡張されます。")
                .font(.footnote)
        }
    }

    // MARK: - 記録モードセクション（S3-004）

    @ViewBuilder
    private var recordingModeSection: some View {
        Section {
            Picker("記録モード", selection: $settings.recordingMode) {
                ForEach(RecordingMode.allCases, id: \.self) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Group {
                switch settings.recordingMode {
                case .continuous:
                    Text("常にバックグラウンドで GPS を記録します。自宅にいる間は自動で停止します。")
                case .trigger:
                    Text("地図画面のフローティングボタンで開始/停止を切り替えます。")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        } header: {
            Text("記録モード")
        }
    }

    // MARK: - カレンダー同期セクション（S4-004）

    @ViewBuilder
    private var calendarSyncSection: some View {
        Section {
            Toggle("カレンダー同期", isOn: $settings.calendarSyncEnabled)
                .accessibilityIdentifier("calendar_sync_toggle")
                .onChange(of: settings.calendarSyncEnabled) { _, newValue in
                    handleCalendarSyncToggle(turnedOn: newValue)
                }

            NavigationLink {
                CalendarPickerView(settings: settings,
                                   calendarService: calendarService)
            } label: {
                HStack {
                    Text("対象カレンダー")
                    Spacer()
                    Text(currentCalendarTitle)
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
            }
            .disabled(!settings.calendarSyncEnabled)
            .accessibilityIdentifier("calendar_picker_link")
        } header: {
            Text("カレンダー同期")
        } footer: {
            Text("ON にすると、滞留地点が自動で iOS のカレンダーに予定として記録されます。")
                .font(.footnote)
        }
    }

    /// `settings.calendarIdentifier` に対応する EKCalendar のタイトルを返す。
    /// 一覧から見つからない場合は「未選択」を返す。
    private var currentCalendarTitle: String {
        guard let identifier = settings.calendarIdentifier,
              !identifier.isEmpty else {
            return "未選択"
        }
        let calendars = calendarService.availableCalendars()
        if let match = calendars.first(where: { $0.calendarIdentifier == identifier }) {
            return match.title
        }
        return "未選択"
    }

    /// Toggle の onChange ハンドラ（S4-004）。
    /// ON 時は権限要求 → 拒否なら OFF に戻してアラート表示。
    /// OFF 時は何もしない（識別子は破棄しない）。
    private func handleCalendarSyncToggle(turnedOn: Bool) {
        guard turnedOn else { return }
        guard !isRequestingCalendarPermission else { return }
        isRequestingCalendarPermission = true
        Task { @MainActor in
            let granted = await calendarService.requestFullAccessIfNeeded()
            isRequestingCalendarPermission = false
            if !granted {
                // 拒否時は Toggle を OFF に戻し、アラートで設定アプリへ誘導する
                settings.calendarSyncEnabled = false
                calendarPermissionAlert =
                    "カレンダー権限が必要です。iOS の「設定」アプリから許可してください。"
            }
        }
    }

    // MARK: - データセクション（S4-007 / S5-003 / S5-004）

    @ViewBuilder
    private var dataSection: some View {
        Section {
            // S5-003: クラウド同期先選択（NavigationLink で CloudStoragePickerView を開く）
            NavigationLink {
                CloudStoragePickerView(
                    settings: settings,
                    isAuthenticated: isCloudProviderAuthenticated,
                    authenticate: authenticateCloudProvider,
                    signOut: signOutCloudProvider,
                    authenticatedLabel: cloudAuthenticatedLabel
                )
            } label: {
                HStack {
                    Text("クラウド同期先")
                    Spacer()
                    Text(settings.cloudProviderKind?.displayName ?? "なし")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
            }
            .accessibilityIdentifier("cloud_provider_link")

            // S5-004: 自動同期 ON/OFF Toggle
            VStack(alignment: .leading, spacing: 4) {
                Toggle("自動同期", isOn: $settings.cloudAutoSyncEnabled)
                    .disabled(!cloudSyncToggleEnabled)
                    .accessibilityIdentifier("cloud_auto_sync_toggle")

                if !cloudSyncToggleEnabled {
                    Text("保存先を選択して認証してください")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("cloud_auto_sync_help_text")
                }
            }

            // S6-004: DB 自動消去 ON/OFF Toggle
            VStack(alignment: .leading, spacing: 4) {
                Toggle("DB 自動消去", isOn: $settings.dbAutoCleanupEnabled)
                    .accessibilityIdentifier("db_auto_cleanup_toggle")

                Text("DB が設定サイズを超えたとき、記録停止時に古いデータから自動削除します。デフォルト OFF。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            // S6-004: しきい値入力（Toggle ON のときのみ表示）
            if settings.dbAutoCleanupEnabled {
                Stepper(value: $settings.dbAutoCleanupThresholdGB,
                        in: 0.1...10.0,
                        step: 0.1) {
                    HStack {
                        Text("しきい値")
                        Spacer()
                        Text(String(format: "%.1f GB", settings.dbAutoCleanupThresholdGB))
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("db_auto_cleanup_threshold_stepper")
            }

            // S6-003: DB クリア（指定日付のデータ削除）
            NavigationLink {
                DBClearView(repository: tripRepository)
            } label: {
                HStack {
                    Text("DB クリア")
                    Spacer()
                    Image(systemName: "trash")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("db_clear_link")

            // S4-007: エクスポート
            NavigationLink {
                ExportView(exportTodayTrip: exportTodayTrip,
                           exportAllTrips: exportAllTrips,
                           tripCount: tripCount)
            } label: {
                HStack {
                    Text("エクスポート")
                    Spacer()
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("export_link")
        } header: {
            Text("データ")
        } footer: {
            Text("CSV ファイルとして書き出し、iCloud Drive 等に保存できます。")
                .font(.footnote)
        }
    }

    /// 自動同期 Toggle が有効かどうかの判定。
    /// cloudProviderKind が選択されていることを条件とする（認証状態は CloudStoragePickerView 側で管理）。
    /// S5-004: 「プロバイダ未選択時は Toggle を disable」の受け入れ条件に対応。
    private var cloudSyncToggleEnabled: Bool {
        settings.cloudProviderKind != nil
    }

    // MARK: - お店情報の取得元セクション（S7-B2）

    @ViewBuilder
    private var placeProviderSection: some View {
        Section {
            Picker("取得元モード", selection: $settings.placeProviderMode) {
                ForEach(PlaceProviderMode.allCases, id: \.self) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .accessibilityIdentifier("place_provider_mode_picker")

            Text("地方では Google が圧倒的に強いです。「自動」を選ぶと Google で見つからない時に Apple が代わりに探します。")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Text("※ 設定変更はアプリ再起動後に反映されます")
                .font(.footnote)
                .foregroundStyle(.orange)
        } header: {
            Text("お店情報の取得元")
        }
    }

    // MARK: - API 使用状況セクション（S7-A2）

    @ViewBuilder
    private var apiBudgetSection: some View {
        Section {
            ForEach(BudgetedApi.allCases, id: \.self) { api in
                apiBudgetRow(for: api)
            }

            // 全 API 一括リセットボタン
            Button(role: .destructive) {
                showingResetAllConfirmation = true
            } label: {
                HStack {
                    Image(systemName: "arrow.counterclockwise.circle")
                    Text("今月の全カウンタをリセット")
                }
            }
            .accessibilityIdentifier("api_budget_reset_all_button")
        } header: {
            Text("API 使用状況")
        } footer: {
            Text("Google API の月間リクエスト数と上限を管理します。上限を超えると API が利用不可になります。")
                .font(.footnote)
        }
    }

    /// API 種別ごとの使用状況行ビュー（S7-A2）。
    @ViewBuilder
    private func apiBudgetRow(for api: BudgetedApi) -> some View {
        let used  = budgetService.usage(for: api)
        let lim   = budgetService.limit(for: api)
        let ratio = lim > 0 ? min(Double(used) / Double(lim), 1.0) : 0.0
        let isOver = used >= lim

        VStack(alignment: .leading, spacing: 6) {
            // API 名 + 使用量 / 上限
            HStack {
                if isOver {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .accessibilityLabel("上限到達")
                }
                Text(api.displayName)
                    .font(.subheadline)
                    .bold()
                Spacer()
                Text(usageText(used: used, limit: lim))
                    .font(.caption)
                    .foregroundStyle(isOver ? .red : .secondary)
                    .accessibilityLabel("\(used) / \(lim) リクエスト")
            }

            // 進捗バー
            ProgressView(value: ratio)
                .tint(isOver ? .red : .blue)
                .accessibilityLabel("\(api.displayName) 使用率 \(Int(ratio * 100)) パーセント")

            // 上限値 Picker（プリセット選択）
            Picker("上限", selection: limitBinding(for: api)) {
                ForEach(ApiBudgetPreset.allCases, id: \.self) { preset in
                    Text(preset.displayName).tag(preset.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("api_budget_limit_picker_\(api.rawValue)")

            // 個別リセットボタン
            Button("今月のカウンタをリセット") {
                resetConfirmationApi = api
            }
            .font(.footnote)
            .foregroundStyle(.red)
            .accessibilityIdentifier("api_budget_reset_button_\(api.rawValue)")
        }
        .padding(.vertical, 4)
    }

    /// 使用量の表示文字列を生成する（S7-A2）。
    /// 例: "1,234 / 3,000 req"
    private func usageText(used: Int, limit: Int) -> String {
        let usedStr  = Self.formatCount(used)
        let limitStr = Self.formatCount(limit)
        return "\(usedStr) / \(limitStr) req"
    }

    /// カウントを 3 桁カンマ区切り文字列に変換する（S7-A2）。
    private static func formatCount(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// Picker の選択値（Int）を ApiUsageBudgetService の上限値に双方向バインドする（S7-A2）。
    /// プリセットに一致しない既存値は .standard（3000）にフォールバックする。
    private func limitBinding(for api: BudgetedApi) -> Binding<Int> {
        Binding(
            get: {
                // 現在の上限値をプリセット rawValue に正規化して返す
                let current = budgetService.limit(for: api)
                return ApiBudgetPreset.matching(value: current).rawValue
            },
            set: { newValue in
                budgetService.setLimit(for: api, value: newValue)
            }
        )
    }
}

#Preview {
    let settings = AppSettings()
    // Preview 用インメモリコンテナ。失敗時は空の repository を渡せないため fatalError で落とす。
    let container = try! PersistenceController.makeInMemoryContainer()
    let repository = TripRepository(modelContext: container.mainContext)
    // container 自体は repository が強参照を保持するため Preview 中に解放されない
    return NavigationStack {
        SettingsView(
            settings: settings,
            calendarService: CalendarSyncService(appSettings: settings),
            isCloudProviderAuthenticated: { false },
            authenticateCloudProvider: { _ in },
            signOutCloudProvider: { _ in },
            cloudAuthenticatedLabel: { _ in nil },
            exportTodayTrip: { nil },
            exportAllTrips: { nil },
            tripCount: { 0 },
            tripRepository: repository,
            budgetService: ApiUsageBudgetService()
        )
    }
}
