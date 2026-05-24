# Sprint 7 Plan（Phase A: Google API セーフティ土台）

- スプリント期間: 2026-05-24 開始（Sprint 6 クローズ直後 / Sprint 7 を Phase A として正式着手）
- 体制: PO/SM (Opus) + Dev x2 (Dev-1 / Dev-2 / Sonnet) + メイン代行 (Opus)
- リポジトリ: junhnam/iOS-GPSlog（main / Sprint 6 末で origin 同期済 = `ceca034`）
- 現在のフェーズ: **development**（Sprint 7 を Phase A として再定義 / jun さん合意取得済）
- このスプリントの位置づけ: **Phase A** = Google API（Places / Roads）統合の**セーフティ土台**を完成させる。Phase A 完了後、jun さんの承認を得て Phase B（Places API 統合）/ Phase C（Roads API 統合）に進む

---

## 背景（Sprint 7 を Phase A として再定義した経緯）

### Sprint 6 完了時点（2026-05-24）

- 全 23 チケット Done、286/286 pass、warning 0、jun さん実機検証 OK 判定 → **個人利用版リリース GO**
- jun さんから「アプリの価値をさらに高めたい」意向あり

### Sprint 7 草案（S7-001〜S7-008）の状況

- 元々は Sprint 6 retro と QA 申し送りをベースに作成された 8 チケット
- jun さんとの議論の結果、**Google Places API / Roads API 統合**が新たな価値として浮上
- 一方で「課金リスクを完全に排除したい」「将来の仕様変更にも対応したい」意向も明確
- 2025/3/1 から Google Maps Platform の課金体系が変更（$200 月額クレジット廃止、SKU 別無料枠制）

### Phase 分け（jun さん合意）

| フェーズ | スコープ | スプリント |
|---|---|---|
| **Phase A** | Google API セーフティ土台（バジェット制御 + リプレイス可能アーキテクチャ） | **Sprint 7（本スプリント）** |
| **Phase B** | Google Places API 統合（PlaceProviderProtocol の Google 実装） | Sprint 8 以降（Phase A 承認後） |
| **Phase C** | Google Roads API 統合（RouteSnapperProtocol の Google 実装） | Sprint 9 以降（Phase B 承認後） |
| **Phase D 以降** | 既存 S7-001〜S7-008 草案を再評価（テスト基盤 / refactor / Dropbox 等） | 未定 |

### S7-001〜S7-008 草案の扱い

- **保留**として `.scrum/sprint-7/backlog.md` に明記（cancelled ではない）
- Phase D 以降で再評価
- Phase C 完了後、S7-003（滞留中うろつきログ平滑化）は Roads API スナップで副次的に解消される可能性あり

---

## スプリントゴール

> **Google API を安全に統合するためのセーフティ土台を完成させる。Phase A 完了後、jun さんの承認を得て Phase B (Places API) / Phase C (Roads API) に進む**

達成判定（検証条件 7 項目 / Phase A 完了の定義）:

| # | 判定基準 | 確認方法 |
|---|---|---|
| 1 | `ApiUsageBudgetService` が API 種別ごとに月間リクエスト数をカウント・上限制御できる | S7-A1 の単体テスト 3 シナリオ pass |
| 2 | 月初（1 日 00:00 JST）にカウンタが自動リセットされる | S7-A1 のテスト境界値シナリオ pass |
| 3 | 設定画面の「API 使用状況」セクションで全 API 種別の使用量 / 上限 / 進捗が見える | S7-A2 + jun さんがシミュレータで目視確認 |
| 4 | `RouteSnapperProtocol` + `NoOpRouteSnapper` が存在し、Google 実装無しでもビルドが通る | S7-A3 の単体テスト 3 シナリオ pass |
| 5 | 既存 Apple 実装（`AppleLocalSearcher` / `AppleGeocoder` / `PlaceLookupService`）の挙動が 1 ミリも変わっていない | S7-A4 で既存 286 テスト全件 pass |
| 6 | `AppDependencyContainer` 経由で `ApiUsageBudgetService` が DI 注入され、上限到達時の挙動が明文化されている | S7-A5 のモックテスト + docstring |
| 7 | **Phase A 中に Google API への実リクエストが 0 件**（Google プロバイダの実体は Phase B / C で実装） | コード grep + ネットワーク監視 |

加えて Sprint 6 から継続:
- フル再ビルドで warning 0 / error 0
- ユニットテスト 100% pass（Sprint 6 末 286 件 + 想定 +10〜15 件 = 約 300 件）
- 既存 286 件の回帰 0 件
- API キー漏洩スキャン 0 件

---

## スプリントバックログ（5 チケット）

| ID | タイトル | type | 見積 | 担当 | 優先度 | 備考 |
|---|---|---|---|---|---|---|
| **S7-A1** | ApiUsageBudgetService 新設（API 種別ごとに月間リクエスト数カウント + 上限制御） | feature | M | dev-1 | must | Phase A 土台。UserDefaults 永続化 / Swift 6 strict concurrency 準拠 |
| **S7-A2** | 設定画面に「API 使用状況」セクション追加（使用量 / 上限 / 進捗バー + リセット UI） | feature | M | dev-2 | must | jun さんが API 使用量を自分の目で確認・制御できる |
| **S7-A3** | 抽象化プロトコル整備（PlaceProvider 拡張 + RouteSnapperProtocol 新設 + NoOpRouteSnapper） | chore (refactor) | S | dev-1 | must | リプレイス可能アーキテクチャの核 |
| **S7-A4** | 既存 Apple 実装を新プロトコル形式で整理（挙動変更なし / リグレッション禁止） | chore (refactor) | S | dev-2 | must | Apple 実装はリプレイス可能性の核として残す |
| **S7-A5** | ApiUsageBudgetService をプロバイダに DI 注入（上限到達時の挙動明文化 + フェイルセーフ） | feature | M | dev-1 | must | Phase A 統合。Google API は 1 リクエストも呼ばない |

合計: **5 チケット**（Must 5 / Should 0 / Could 0）

---

## 制約・原則（必読 / 全 Dev エージェントへ申し送り）

1. **Google API は Phase A 中に 1 リクエストも呼ばない**
   - セーフティ未完成の段階で課金 API を叩かない
   - 万が一実装してしまった場合は即 revert
   - jun さんの課金リスクをゼロにする原則を破ってはいけない

2. **既存テスト・既存機能を破壊しない**
   - Sprint 6 リリース判定 GO の状態を維持
   - 286/286 pass 継続
   - 1 件でも回帰したら即 revert

3. **Swift 6 strict concurrency / iOS 26 / SwiftData の落とし穴を守る**
   - `.scrum/notes/ios26-swiftdata.md` 参照
   - `.scrum/notes/swiftui-state-init-pitfall.md` 参照（S6-014 の `@State` アンチパターン）
   - Sendable / actor / @MainActor の整合性

4. **既存の MapKit ベースの実装は Phase A 完了後も Apple 実装として残す**
   - リプレイス可能性の核
   - Phase B / C で Google 実装を追加しても削除しない

5. **既存 Sprint 7 草案 (S7-001〜S7-008) は cancelled ではなく「保留」**
   - `.scrum/sprint-7/backlog.md` の末尾に保留中チケット一覧として明記
   - Phase D 以降で再評価

---

## 担当分割の方針（ファイル競合ゼロを継続）

### Dev-1（土台・抽象化・DI 系）

- 新規ファイル中心:
  - `Services/Budget/ApiUsageBudgetService.swift`（S7-A1）
  - `Services/Route/RouteSnapperProtocol.swift`（S7-A3）
  - `Services/Route/NoOpRouteSnapper.swift`（S7-A3）
- 既存ファイル軽微編集:
  - `Services/Place/PlaceLookupService.swift`（S7-A3: 差し替え余地コメント追記 / S7-A5: PlaceProvider docstring 拡張）
  - `App/AppDependencyContainer.swift`（S7-A5: Budget サービス組み込み + DI 経路整備）
- 担当チケット: **S7-A1 / S7-A3 / S7-A5**

### Dev-2（UI + 既存実装の整理）

- 既存ファイル拡張:
  - `Features/Settings/SettingsView.swift`（S7-A2: 「API 使用状況」セクション追加）
  - `Models/AppSettings.swift`（S7-A2: 上限値プリセット enum 追加）
- 既存ファイル docstring 追記のみ:
  - `Services/Place/PlaceLookupService.swift` 内の `AppleLocalSearcher` / `AppleGeocoder` / `PlaceLookupService`（S7-A4: 挙動変更禁止 / docstring 追記のみ）
- 担当チケット: **S7-A2 / S7-A4**

### 共有ファイル（事前合意）

- **`Services/Place/PlaceLookupService.swift`**:
  - Dev-1 が **S7-A3 で先行編集**（PlaceProviderProtocol 直前にコメント追記）
  - Dev-2 が **S7-A4 で AppleLocalSearcher / AppleGeocoder の docstring 追記**（S7-A3 完了コミット後に着手）
  - Dev-1 が **S7-A5 で PlaceProvider docstring に上限到達時挙動を明記**（S7-A4 完了コミット後に着手）
  - 順序: S7-A3 → S7-A4 → S7-A5（同一ファイル / 順次編集 / 競合回避）
- **`App/AppDependencyContainer.swift`**:
  - Dev-1 が S7-A5 終盤で触る（Dev-2 は触らない）

git 競合 0 件継続（Sprint 3〜6 と同様）

---

## 着手順序の推奨

### Phase 0（Dev-1 先行 / 土台）

1. **S7-A1** `ApiUsageBudgetService` 新設（dev-1）
   - actor or @MainActor で隔離
   - UserDefaults 永続化
   - 月初リセット（lazy 方式）
   - 単体テスト 3 シナリオ（加算 / 上限到達 / 月初リセット）
   - DI カバレッジテスト追加

### Phase 1（並列）

- **Dev-1**: **S7-A3** 抽象化プロトコル整備
  - 既存 PlaceProviderProtocol に差し替え余地コメント追記
  - RouteSnapperProtocol 新規
  - NoOpRouteSnapper 新規
  - 単体テスト 3 シナリオ
- **Dev-2**: **S7-A2** 設定画面「API 使用状況」セクション追加
  - S7-A1 の API を使用
  - Picker プリセット（500/1000/3000/5000）
  - リセットボタン（confirmation alert 経由）

### Phase 2（順次）

- **Dev-2**: **S7-A4** Apple 実装のプロトコル準拠整理（S7-A3 完了後）
  - 挙動変更禁止 / docstring 追記のみ
- **Dev-1**: **S7-A5** Budget DI 注入（S7-A1 + S7-A3 + S7-A4 完了後 / 最終統合）
  - AppDependencyContainer に Budget 組み込み
  - PlaceProvider / RouteSnapper の docstring 拡張（上限到達時挙動）
  - モックテスト（上限到達時に Google 実装が呼ばれないこと）
  - DI カバレッジテスト追加

### Phase 3（Sprint 7 末 / 確認）

1. メイン代行が `xcodebuild clean build` で warning 0 / error 0 確認
2. `xcodebuild clean test` で全ユニットテスト pass 確認（286 + 新規 = 約 300 件）
3. コード grep で Google API 呼び出し 0 件確認
4. jun さんにシミュレータで「API 使用状況」セクション目視確認依頼
5. **Phase A 完了 → jun さんに Phase B 着手承認依頼**

---

## モデル切替（Sprint 6 から継続）

| エージェント | Sprint 7 | 備考 |
|---|---|---|
| scrum-po-sm | Opus | 戦略 / 合意形成 / 外部報告 |
| qa-orchestrator | Opus | 観点設計 / 品質判定（Phase A 完了時に呼ぶ可能性あり） |
| scrum-dev-agent | Sonnet | コード実装。**xcodebuild はメイン代行（jun さん指示継続）** |
| scrum-designer | - | Phase A は UI の大規模デザインなし。Designer 起動不要 |
| qa-implementer / runner / fixer | Sonnet | 必要時のみ起動 |

---

## Dev フェーズ完了基準（Sprint 5 から継続）

`.scrum/process/dev-completion-checklist.md` を遵守する。要点:

1. ユニットテスト pass
2. 静的解析 warning 0
3. `xcodebuild clean build` で warning 0
4. ビルドエラー 0
5. iOS 26 API 変更点ノートとの整合
6. DI 経路カバレッジテスト追加チェック（**S6-001 で定型化済 / 新規サービス追加時必須**）
7. board.md 状態更新
8. git commit

### Dev エージェントへのプロンプト雛形（Sprint 7 用）

各 Dev サブエージェント起動時に以下を必ずプロンプトに含める:

```
- ビルド (xcodebuild) はメインエージェント (Opus) が代行する。あなた (Dev エージェント, Sonnet) は試みないこと
- ユニットテスト追加・コード編集は自分で行う
- 自チケット完了前にメインエージェントへ「ビルド確認をお願いします」と要請する
- メインがビルド結果（warning 数・error 数）を返したら、warning 0 / error 0 を確認のうえ Done に更新する
- iOS 26 API 変更点は .scrum/notes/ios26-api-changes.md を必ず参照する
- 新規サービス / 新規 @Model 追加時は RootView 統合テストに DI 検証ケースを追加すること（S6-001 雛形コメント参照）
- Dev 完了基準は .scrum/process/dev-completion-checklist.md を必ず参照

【Sprint 7 Phase A 固有】
- Google API は 1 リクエストも呼ばないこと。万が一実装してしまった場合は即 revert
- 既存 286 テストへの回帰 0 件を絶対条件とする
- 既存の Apple 実装は削除・改変禁止（リプレイス可能性の核として残す）
```

---

## リスクと許容範囲

| リスク | 内容 | 許容範囲 / 対処 |
|---|---|---|
| R1 | S7-A1 の月初リセット境界値テストが flaky | テスト用 `dateProvider` を注入する設計でモック化 |
| R2 | S7-A2 の SwiftUI Picker が SwiftUI バージョン依存で表示崩れ | jun さんがシミュレータで目視確認 → 必要なら Stepper に変更 |
| R3 | S7-A3 の RouteSnapperProtocol API が Phase C 着手時に不足 | Phase C 着手時にプロトコル拡張可能（後方互換維持） |
| R4 | S7-A4 で意図せず Apple 実装の挙動を変えてしまう | レビュー観点で diff を確認 / 既存 286 テスト全件 pass を絶対条件 |
| R5 | S7-A5 で誤って Google 実装の実体を作ってしまう | コード grep で `googleapis.com` 等の検出 / モック Google プロバイダのみ許可 |

---

## Phase A 完了 = 個人利用版を維持したまま Google API を安全に統合する準備完了

以下がすべて満たされた状態を「Phase A 完了」と定義:

1. S7-A1〜S7-A5 すべて Done
2. フル再ビルド warning 0 / error 0
3. ユニットテスト pass 100%（286 + 新規 = 約 300 件）
4. Sprint 1〜6 のテスト 286 件の回帰 0 件
5. **Google API への実リクエスト 0 件**（コード grep + ネットワーク監視で確認）
6. 設定画面の「API 使用状況」セクションで全 API 種別が 0/上限値 を表示
7. `NoOpRouteSnapper` が DI 経路で接続済（実機で経路スナップ無効化 = 既存挙動維持）
8. モックテストで上限到達時に Google 実装が 1 リクエストも発行しないことを保証
9. レビュー / レトロ文書作成
10. **ユーザー承認**（jun さんから Phase B 着手の合意取得）

---

## Phase B / Phase C への引き継ぎ

Phase A 完了後、jun さんの承認を得て以下に進む（Sprint 8 以降）:

### Phase B: Google Places API 統合（Sprint 8 想定）

- `GooglePlacesProvider: PlaceProviderProtocol` の実装
- `AppDependencyContainer` の DI 切替（Apple → Google or 切替 UI）
- 設定画面で「Apple / Google どちらを使うか」選択 UI
- 月間上限制御の実適用（S7-A1 + S7-A5 の DI 構造を活用）

### Phase C: Google Roads API 統合（Sprint 9 想定）

- `GoogleRoadsSnapper: RouteSnapperProtocol` の実装
- 経路ポイントを道路にスナップする機能
- 設定画面で「経路スナップ ON/OFF」UI
- S7-003（滞留中うろつきログ平滑化 / Sprint 7 草案）との関係再評価
  - Roads API スナップで副次的に解消される可能性あり

### Phase D 以降: 既存 S7-001〜S7-008 草案の再評価

- XCUITest セットアップ（S7-001）
- StayDetectorTests 厳密化（S7-002）
- 滞留中うろつき平滑化（S7-003 / Phase C で再評価済の場合あり）
- P8 巻き戻り経路特定（S7-004）
- recentTrips refactor（S7-005）
- Dropbox 同期（S7-006 / 商用化判断時）
- アイコン本番デザイン（S7-007）
- 商用化判断（S7-008）

---

## 完了基準（Sprint 7 全体 = Phase A 完了 = Phase B 着手承認待ち）

- [ ] 全 5 チケット（Must 5）が Done
- [ ] スプリントゴール検証条件 7 項目すべて確認可能
- [ ] フル再ビルド warning 0 / error 0
- [ ] ユニットテスト pass 100%
- [ ] Sprint 1〜6 のテスト 286 件の回帰 0 件
- [ ] **Google API への実リクエスト 0 件**（絶対条件）
- [ ] API キー漏洩スキャン 0 件
- [ ] DI 検証テストが新規サービス（ApiUsageBudgetService / NoOpRouteSnapper）に対して追加されている
- [ ] レビュー / レトロ文書を作成
- [ ] **ユーザー承認**（jun さんから Phase B 着手の合意取得）
