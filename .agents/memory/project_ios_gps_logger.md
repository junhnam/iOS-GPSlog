---
name: iOS GPS ロガーアプリプロジェクト概要
description: Sprint 6 クローズ済（2026-05-24）。個人利用版リリース確定。jun さん実機検証 OK。Sprint 7 候補は jun さん意向待ち。
type: project
originSessionId: 74bb2d7c-5cb0-4c9c-b50e-d9f6e7a57389
---
## プロジェクト

- **名称**: iOS GPS ロガーアプリ
- **目的**: 車での移動経路を GPS で自動記録し、地図に可視化する個人用アプリ
- **将来性**: 品質次第で App Store 公開（個人利用版が安定したら検討）
- **GitHub**: https://github.com/junhnam/iOS-GPSlog

## 技術スタック

- 言語/UI: Swift + SwiftUI（@UIApplicationDelegateAdaptor + SceneDelegate / @MainActor）
- 対応OS: iOS 26+（S6-022 で deprecated 対応完了 / SceneDelegate 経由 SLC 起床）
- 地図: Google Maps SDK for iOS
- お店情報: Apple MapKit MKLocalSearch
- DB: SwiftData
- 位置情報: Core Location（バックグラウンド対応 / SLC 起床 + 通常 GPS 併走 / anchor 中は distanceFilter 20m 強制）
- クラウド同期: Google Drive のみ（Dropbox はスコープ外）

## 進行状況（2026-05-24 Sprint 6 クローズ）

- **Sprint 1〜6: 完了 push 済（個人利用版リリース確定）**
- 最終チケット: S6-001〜S6-023（23 件全 Done）
- 最終テスト: 286/286 pass / warning 0 / error 0（iPhone 17 Pro / iOS 26.5）
- 致命バグ起票回数（実機 NG → 追加チケット）: 8 回
- jun さん実機検証 OK: 観点 14（滞留 → ピン）/ 15（リアルタイム描画）/ 16（バッテリー）すべて問題なし

## Sprint 7 候補（jun さん意向待ち / `.scrum/sprint-7/backlog.md`）

- **S7-001（強推奨）**: XCUITest セットアップ + e2e ライフサイクル系テスト（unit pass + 実機 NG を構造的に減らす）
- **S7-002**: StayDetectorTests 前提現実化 + S6-023 弱アサーション厳密化
- **S7-003（新規 / jun さん 2026-05-24 フィードバック）**: 滞留中の小幅うろつきログ平滑化（GPS 精度誤差が D-B の高頻度配信で可視化される）
- **S7-004**: P8 `didApplyRestoredRoute` 巻き戻り経路特定
- **S7-005**: P6 `recentTrips(limit:)` 件数ベース取得
- **S7-006（won't 継続）**: Dropbox 同期（jun さん明示スコープ外）
- **S7-007**: アイコン本番デザイン差替
- **S7-008**: 商用化判断（App Store Connect / Apple Developer Program）

## 既知の落とし穴（再発防止 / ノート整備済）

- **iOS 26 SwiftData**: `@Relationship` 配列プロパティに `= []` 既定値が必須
- **SwiftUI `@State` を init で外部値から初期化するアンチパターン**: S6-014 / `.scrum/notes/swiftui-state-init-pitfall.md`
- **SwiftUI `.onDisappear` がタブ切替でも発火**: S6-016 / `.scrum/notes/swiftui-ondisappear-pitfall.md`
- **SLC vs 低精度 GPS のトレードオフ**: S6-017 / `.scrum/notes/slc-vs-low-power-gps.md`
- **SwiftUI App ライフサイクルと CLLocationManager の相性**: S6-018 で対処
- **iOS 26 deprecated API（`UIApplication.LaunchOptionsKey.location`）**: S6-022 で SceneDelegate へ正式移行済
- **バッテリー最適化 × 滞留検知のロジック衝突**: S6-023 で D-B（anchor 中 distanceFilter 強制 20m）+ D-C（時系列 duration）で根本修正
- **Info.plist 巻き戻し（過去 3 回発生）**: S6-016 / S6-017 / Sprint 6 クローズ時。コミット前に必ず `git diff GPSLogger/Resources/Info.plist` で OAuth Client ID（`650151573001-vou0233gpmu71si47gecosirovtm2ivt.apps.googleusercontent.com`）と `CFBundleURLSchemes` 維持を確認。消えていたら即 `git checkout HEAD -- GPSLogger/Resources/Info.plist`
- **pbxproj の Xcode 自動リフォーマット**: 未コミット差分で fileRef ID が変わることがある。HEAD 版で test pass しているなら未コミット差分は捨てる方が安全

## エージェント運用ルール

- **scrum-po-sm**: Opus（チケット文書化、設計判断）
- **scrum-dev-agent**: Sonnet（実装、トークン節約）
- **push は必ず jun さんの承認** を取る（autonomous-rules.md ルール）
- **Sprint クローズ時の Info.plist 確認**: po-sm がコミット作成する前に必ず `git diff GPSLogger/Resources/Info.plist` で OAuth Client ID 維持確認（過去 3 回事故）

## 既存テスト戦略の限界（Sprint 7 候補）

286 件のユニットテストは「mock manager 直差し」で SwiftUI App ライフサイクル連鎖（@State 遅延評価 / SLC 起床経路 / バッテリー最適化 × 滞留検知の統合）を検証しきれない。Sprint 6 で発生した実機 NG 8 件のうち多くは「unit pass + 実機 NG」だった。S7-001（XCUITest）で根本対応予定。
