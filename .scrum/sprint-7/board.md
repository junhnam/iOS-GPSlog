# Sprint 7 Board（Phase A: Google API セーフティ土台 + Phase A.5: 実機補修 + Phase A.6: 上流補修 + Phase B: Google Places 統合）

## Sprint Goal

> **Google API を安全に統合するためのセーフティ土台を完成させ、Phase B で Google Places API を実装して地方店舗名取得率を改善する**

期間: 2026-05-24 開始（Sprint 6 クローズ直後 / Sprint 7 を Phase A として正式着手）
フェーズ: **development**（Phase A / A.5 / A.6 完了 / **Phase B 起票完了 = S7-B1〜B3 / Dev 着手待ち**）
方針: Phase 分け採用（A → A.5 → A.6 → B → C → D 順次 / Phase A〜A.6 は課金ゼロ原則 / Phase B 以降は BudgetService キルスイッチで課金制御）

> **Phase A〜A.6 重要原則**: Google API は 1 リクエストも呼ばない。Phase A.6 末時点で **318 件 PASS** / 既存回帰 0 件。
> **Phase B 重要原則**: GooglePlacesProvider は ApiUsageBudgetService 統合でキルスイッチ実装。FieldMask 必須（料金最小化）。Apple 実装は維持（リプレイス可能性の核）。テスト中の実 API 呼び出しは 0 件（Mock のみ）。

---

## Todo

### Phase B（2026-05-31 起票 / 並列着手 → 統合の 3 チケット）

- [ ] ~~**S7-B1** (#60): GooglePlacesProvider 実装（Places API New Nearby Search + FieldMask + ApiUsageBudgetService 統合） → **dev-1** / M~~（In Progress に移動）
  - 新規 `GPSLogger/Services/Place/GooglePlacesProvider.swift`（PlaceProviderProtocol 準拠）
  - 自前 URLSession で Places API (New) `places:searchNearby` を POST
  - 必須ヘッダ `X-Goog-FieldMask: places.displayName,places.formattedAddress,places.googleMapsUri`
  - ApiUsageBudgetService 統合（canUse=false で URLSession 呼ばず nil / record で加算）
  - 単体テスト 4 件（正常 / 上限到達 / HTTP エラー / 空応答）

- [x] **S7-B2** (#61): 設定画面「お店情報の取得元」切替 UI 追加（Apple / Google / 自動） → **dev-2** / Done（コミット: 986e304）
  - `AppSettings.placeProviderMode: PlaceProviderMode` 追加（enum String / デフォルト .automatic）
  - SettingsView に「お店情報の取得元」セクション追加（「API 使用状況」の上）
  - Picker 3 択 + 説明文「自動 = Google 優先、失敗時に Apple に切替（地方店舗のカバレッジ最大化）」
  - 単体テスト 7 件追加（AppSettingsTests 3 件 + SettingsViewPlaceProviderSectionTests 4 件）

- [x] ~~**S7-B3** (#62): AppDependencyContainer に GooglePlacesProvider 接続 + 自動フォールバック実装 → **dev-1** / Done（コミット: 20eb056）~~
  - 新規 `GPSLogger/Services/Place/CompositePlaceProvider.swift`（primary: Google → fallback: Apple）
  - `GPSLogger/App/AppDependencyContainer.swift`（placeProviderMode 分岐ロジック追加）
  - `GPSLoggerTests/Services/Place/CompositePlaceProviderTests.swift`（新規 / 3テストケース）
  - `GPSLoggerTests/RootViewIntegrationTests.swift`（S7-B3 DI テスト 4件追加）
  - pbxproj に CompositePlaceProvider / CompositePlaceProviderTests 登録済み
  - **Phase B complete**

---

## In Progress

（なし）

---

## Done

- [x] **S7-B1** (#60): GooglePlacesProvider 実装（Places API New Nearby Search + FieldMask + ApiUsageBudgetService 統合） → **dev-1** / Done（コミット: 106d8ab）
  - `GPSLogger/Services/Place/GooglePlacesProvider.swift`（新規 / PlaceProviderProtocol 準拠 / struct Sendable / GooglePlacesHTTPClient 抽象化 / LiveGooglePlacesHTTPClient 実装）
  - `GPSLoggerTests/Services/Place/GooglePlacesProviderTests.swift`（新規 / 6テストケース）
  - pbxproj に Place グループ（プロダクト） + Services/Place グループ（テスト）登録済み
  - **Google API 実リクエスト 0 件**（Mock のみ）

- [x] **S7-A4** (#56): 既存 Apple 実装を新プロトコル形式で整理（挙動変更なし / リグレッション禁止） → **dev-2** / Done（コミット: 7d118af）
  - `PlaceLookupService.swift`（PlaceLookupService / AppleLocalSearcher / AppleGeocoder に docstring 追記 / コードロジック変更なし）
  - S7-A3 で追加された PlaceProviderProtocol 直前コメント（21-25行）は破壊なし

- [x] **S7-A7** (#59): GPS 精度フィルタ + DB 記録閾値見直し（地方での大ブレ抑制） → **dev-1** / Done（実装: f219ae8 / board chore: cfe2559 / Issue #59 クローズ済）
  - `LocationService.swift`（horizontalAccuracyThresholdMeters=50.0 定数追加 / dbWriteThresholdMeters 5.0→15.0 / handleNewLocations 冒頭に精度フィルタ）
  - `LocationServiceTests.swift`（S7-A7 テスト 3 件追加: 高精度 PASS / 低精度破棄 / 無効値破棄）
  - **Google API リクエスト 0 件** / 既存 315 件回帰 0 / 318 件 PASS（+ 新規 3 件）

- [x] **S7-A1** (#53): ApiUsageBudgetService 新設（API 種別ごとに月間リクエスト数カウント + 上限制御） → **dev-1** / Done
  - `ApiUsageBudgetService.swift` + `BudgetedApi` enum（Services/Budget/ 新規）
  - `ApiUsageBudgetServiceTests.swift`（8テストケース / 3シナリオ完全カバー）
  - `AppDependencyContainer.swift`（budgetService プロパティ追加 + DI init 引数追加）
  - `RootViewIntegrationTests.swift`（DI カバレッジテスト 2 件追加）
  - pbxproj にファイル登録済み
- [x] **S7-A2** (#54): 設定画面に「API 使用状況」セクション追加（使用量 / 上限 / 進捗バー + リセット UI） → **dev-2** / Done（コミット: 34fe4e4）
  - `SettingsView.swift`（apiBudgetSection + apiBudgetRow + limitBinding + アラート 2 種 + bodyに追加）
  - `AppSettings.swift`（ApiBudgetPreset enum 追加）
  - `ApiUsageBudgetService.swift`（BudgetedApi.displayName 追加）
  - `RootView.swift`（SettingsView 呼び出しに budgetService 注入）
  - `SettingsViewBudgetSectionTests.swift`（7テストケース / 新規 / pbxproj 登録済み）

- [x] **S7-A3** (#55): 抽象化プロトコル整備（PlaceProvider 拡張 + RouteSnapperProtocol 新設 + NoOpRouteSnapper） → **dev-1** / Done
  - `RouteSnapperProtocol.swift`（Services/Route/ 新規 / Sendable 準拠 / Phase C 差し替えコメント明記）
  - `NoOpRouteSnapper.swift`（Services/Route/ 新規 / struct で Sendable 自動準拠 / 無効化実装）
  - `NoOpRouteSnapperTests.swift`（3テストケース / 3シナリオ完全カバー）
  - `PlaceLookupService.swift`（PlaceProviderProtocol 直前に差し替え余地コメント追記のみ / 挙動変更なし）
  - pbxproj に Route グループ + 3ファイル登録済み
  - コミット: 45abc4c

- [x] **S7-A5** (#57): ApiUsageBudgetService をプロバイダに DI 注入（上限到達時の挙動明文化 + フェイルセーフ） → **dev-1** / Done（コミット: a09db40）
  - `PlaceLookupService.swift`（PlaceProviderProtocol docstring に Phase B 契約 / 上限到達時 nil 返却 明記 / S7-A3 コメント維持）
  - `RouteSnapperProtocol.swift`（Phase C 契約 / 上限到達時 素通し返却 / S7-A3 コメント維持）
  - `AppDependencyContainer.swift`（placeProvider / routeSnapper プロパティ追加 / init 差し込み引数追加 / Phase B/C 切替コメント付与）
  - `BudgetGatedProviderTests.swift`（新規 / 4テスト / 上限到達時 Google 実装が 0 リクエストであることを機械的に担保）
  - `RootViewIntegrationTests.swift`（DI カバレッジ 2テスト追加 / S7-A5 拡張）
  - pbxproj に BudgetGatedProviderTests.swift 登録済み
  - **Phase A complete**: Google API リクエスト 0 件 / S7-A3・S7-A4 コメント破壊なし

- [x] **S7-A6** (#58): PlaceLookupService の POI 検索条件を改善（半径拡大 + 住所結果許可 + 表示文言改善） → **dev-1** / Done（コミット: e0bfcce）
  - `PlaceLookupService.swift`（searchSpanMeters 100→300 / docstring「半径 50m」→「半径約 150m」更新 / AppleLocalSearcher.makeRequest 純関数切り出し / resultTypes [.pointOfInterest, .address]）
  - `PinDetailView.swift`（フォールバック文言「お店情報を取得中または取得失敗」→「お店情報なし（住所のみ取得）」）
  - `PlaceLookupServiceTests.swift`（S7-A6 テスト 2 件追加: searchSpanMeters=300 検証 + resultTypes .address 含む検証）
  - **Phase A.5 complete**: Google API リクエスト 0 件 / 実機 11/11 全滅問題の修正

---

## 着手順序メモ

### Phase 0（Dev-1 先行 / 土台）

1. **S7-A1** ApiUsageBudgetService 新設（dev-1）
   - actor or @MainActor で隔離 / UserDefaults 永続化 / 月初リセット
   - 単体テスト 3 シナリオ pass
   - DI カバレッジテスト追加
   - メイン代行ビルド確認 → Done

### Phase 1（並列）

- **Dev-1**: **S7-A3** 抽象化プロトコル整備
  - RouteSnapperProtocol + NoOpRouteSnapper 新規
  - PlaceProviderProtocol に差し替え余地コメント追記
  - 単体テスト 3 シナリオ pass
  - メイン代行ビルド確認 → Done
- **Dev-2**: **S7-A2** 設定画面「API 使用状況」セクション追加
  - S7-A1 完了後に着手可能（API 確定後）
  - Picker プリセット + リセットボタン
  - メイン代行ビルド確認 → Done

### Phase 2（順次）

- **Dev-2**: **S7-A4** Apple 実装のプロトコル準拠整理（S7-A3 完了後）
  - docstring 追記のみ / 挙動変更禁止
  - 既存 286 テスト全件 pass
  - メイン代行ビルド確認 → Done
- **Dev-1**: **S7-A5** Budget DI 注入（S7-A1 + S7-A3 + S7-A4 完了後 / 最終統合）
  - AppDependencyContainer 拡張
  - PlaceProvider / RouteSnapper docstring に上限到達時挙動明記
  - モックテスト（上限到達時に Google 実装が呼ばれないこと）
  - DI カバレッジテスト追加
  - メイン代行ビルド確認 → Done

### Phase 3（Sprint 7 末 / 確認）

1. メイン代行が `xcodebuild clean build` で warning 0 / error 0 確認
2. `xcodebuild clean test` で全ユニットテスト pass 確認
3. **コード grep で Google API 呼び出し 0 件確認**（`googleapis.com` / `GoogleMaps` ネットワークアクセス検索）
4. jun さんにシミュレータで「API 使用状況」セクション目視確認依頼
5. **Phase A 完了 → jun さんに Phase B 着手承認依頼**

### Phase A.6（2026-05-30 着手 / 上流補修フェーズ）

実機運用テスト（約一週間）で S7-A6（Phase A.5）では「地方の店舗名 11/11 全滅」が解消しなかったことが判明。真因は上流の GPS 大ブレ + 滞留アンカーズレ。

- **Dev-1**: **S7-A7** GPS 精度フィルタ + DB 記録閾値見直し（地方での大ブレ抑制）
  - `LocationService.handleNewLocations` で `horizontalAccuracy > 50m` / 負値の点を破棄
  - `dbWriteThresholdMeters` を 5.0 → 15.0 に引き上げ
  - 閾値は private static let で定数化、docstring に根拠記載
  - ユニットテスト 3 件追加（高精度 PASS / 低精度破棄 / 無効値破棄）
  - メイン代行ビルド確認 → Done

### Phase A.6 完了後の判断（jun さん実機運用テスト後 / 2026-05-30 結論）

- jun さん実機検証: **GPS 大ブレ・滞留アンカーズレは完全解決**（S7-A7 効果あり）
- ただし「店舗名取得 全滅」は **Apple MapKit の限界 = 地方の POI 登録薄** が真因と確定
- → **Phase B（Google Places API 統合）が本命の解決策**として確定 / 2026-05-31 起票
- **S7-003（滞留中うろつき平滑化 / 保留中）**: dbWriteThresholdMeters 15m により事実上クローズの可能性あり / Phase B 後にまとめて再評価

### Phase B（2026-05-31 着手 / Google Places API 統合）

実機検証で Apple MapKit の限界が確定 → Google Places API (New) で地方カバレッジ最大化。jun さん側で Cloud Console の API 有効化 + Budget Alert ¥1 設定済。想定 req/月 ≒ 150（無料枠の 3%）。

#### Phase B 並列 / 統合の順序

- **並列着手**（ファイル競合なし）:
  - **Dev-1**: **S7-B1** GooglePlacesProvider 実装（新規ファイル中心 / Mock URLSession テスト）
  - **Dev-2**: **S7-B2** AppSettings.placeProviderMode + SettingsView セクション追加
- **直列 / S7-B1 + S7-B2 完了後**:
  - **Dev-1**: **S7-B3** CompositePlaceProvider + AppDependencyContainer 統合 / モード分岐

#### Phase B 完了後の判断ポイント

- 改善体感あり: S7-003 完全クローズ判定 + Phase C（Roads API）着手 or Sprint 7 クローズ
- 改善体感が部分的: Phase B チューニング（includedTypes 絞り込み）or Phase C 着手
- 改善体感がない: Google 側の API 設定再調査（低確率 / フェールセーフで Apple 動作維持される）

---

## ファイル競合管理

### 共有ファイル: `GPSLogger/Services/Place/PlaceLookupService.swift`

順次編集（同時編集禁止）:

1. **S7-A3**（Dev-1）: `PlaceProviderProtocol` 直前にコメント追記
2. **S7-A4**（Dev-2 / S7-A3 完了コミット後）: `AppleLocalSearcher` / `AppleGeocoder` / `PlaceLookupService` の docstring 追記
3. **S7-A5**（Dev-1 / S7-A4 完了コミット後）: `PlaceProviderProtocol` docstring に上限到達時挙動を明記

### 共有ファイル: `GPSLogger/App/AppDependencyContainer.swift`

- **S7-A5**（Dev-1）のみ編集（Dev-2 は触らない）

### 新規ファイル（Dev-1）

- `GPSLogger/Services/Budget/ApiUsageBudgetService.swift`（S7-A1）
- `GPSLogger/Services/Route/RouteSnapperProtocol.swift`（S7-A3）
- `GPSLogger/Services/Route/NoOpRouteSnapper.swift`（S7-A3）
- `GPSLoggerTests/Services/Budget/ApiUsageBudgetServiceTests.swift`（S7-A1）
- `GPSLoggerTests/Services/Route/NoOpRouteSnapperTests.swift`（S7-A3）
- `GPSLoggerTests/Services/Budget/BudgetedProviderTests.swift`（S7-A5）

### 既存ファイル拡張（Dev-2）

- `GPSLogger/Features/Settings/SettingsView.swift`（S7-A2）
- `GPSLogger/Models/AppSettings.swift`（S7-A2）
- `GPSLoggerTests/Features/Settings/SettingsViewBudgetSectionTests.swift`（S7-A2 新規）

### Phase B 新規ファイル（Dev-1）

- `GPSLogger/Services/Place/GooglePlacesProvider.swift`（S7-B1）
- `GPSLogger/Services/Place/CompositePlaceProvider.swift`（S7-B3）
- `GPSLoggerTests/Services/Place/GooglePlacesProviderTests.swift`（S7-B1）
- `GPSLoggerTests/Services/Place/CompositePlaceProviderTests.swift`（S7-B3）

### Phase B 既存ファイル拡張（Dev-2）

- `GPSLogger/Models/AppSettings.swift`（S7-B2 / placeProviderMode 追加）
- `GPSLogger/Features/Settings/SettingsView.swift`（S7-B2 / 新セクション追加）
- `GPSLoggerTests/Models/AppSettingsTests.swift`（S7-B2 / テスト追加 or 新規）
- `GPSLoggerTests/Features/Settings/SettingsViewPlaceProviderSectionTests.swift`（S7-B2 新規）

### Phase B 共有ファイル（事前合意）

- `GPSLogger/App/AppDependencyContainer.swift`: **S7-B3（Dev-1）のみ編集**（Dev-2 は触らない）。S7-B1 + S7-B2 両方の main マージ完了後に S7-B3 着手
- `GPSLogger.xcodeproj/project.pbxproj`: **S7-B1 と S7-B2 が並列で新規ファイル登録する共有ファイル**。完了順に先発が commit、後発が rebase 取り込み（Sprint 5 / Sprint 6 の運用パターン継続）

---

## 進捗メトリクス

| 項目 | 目標値 | 現状 |
|---|---|---|
| チケット完了率（Phase A + A.5） | 6/6 (100%) | **6/6 (100% / Phase A + A.5 コード完了)** |
| チケット完了率（Phase A.6） | 1/1 (100%) | **1/1 (100% / S7-A7 Done)** |
| チケット完了率（Phase B） | 3/3 (100%) | **3/3 (100% / Phase B complete)** |
| ユニットテスト pass 数 | 約 326〜327 件（318 + S7-B1 4 + S7-B2 4 + S7-B3 6〜7） | **318/318（Phase A.6 コード完了時点）** |
| ビルド warning | 0 | **0（Phase A.6 コード完了時点）** |
| ビルド error | 0 | **0（Phase A.6 コード完了時点）** |
| 既存 318 テスト回帰 | 0 件（絶対条件） | **0 件（Phase A.6 コード完了時点）** |
| **Google API リクエスト発行数（単体テスト）** | **0**（Mock URLSession のみ / Phase B でも継続） | **0** |
| **Google API リクエスト発行数（実機検証）** | jun さん設定 Budget Alert ¥1 以内 / 想定 ≒ 150 req/月（無料枠 5,000 の 3%） | 未着手 |
| DI カバレッジテスト | 2 件 + Phase B モード切替テスト 3〜4 件追加予定 | 2 件 |

---

## 保留中チケット（参考 / Sprint 7 では着手しない）

S7-001〜S7-008 草案は Phase D 以降で再評価。詳細は `.scrum/sprint-7/backlog.md` 末尾参照。

| ID | タイトル | 元優先度 |
|---|---|---|
| S7-001 | XCUITest セットアップ + e2e ライフサイクル系テスト 3〜5 件追加 | 強推奨 |
| S7-002 | StayDetectorTests 厳密化 | should |
| S7-003 | 滞留中の小幅うろつきログ平滑化 | should（Phase C で副次解消可能性あり） |
| S7-004 | P8 `didApplyRestoredRoute` 巻き戻り経路特定 | should |
| S7-005 | P6 `recentTrips(limit:)` 件数ベース取得 | could |
| S7-006 | Dropbox 同期実装 | won't |
| S7-007 | アイコン本番デザイン差替 | could |
| S7-008 | 商用化判断 | could |
