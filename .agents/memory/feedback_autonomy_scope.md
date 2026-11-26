---
name: 自律運用の拡張ルール（このプロジェクト）
description: junさんから許可された自律範囲。cd・ディレクトリ移動・通常のコマンドはすべて自律実行。確認は明らかなセキュリティリスクや大規模システム変更だけに限る。
type: feedback
originSessionId: 74bb2d7c-5cb0-4c9c-b50e-d9f6e7a57389
---
## ルール

このプロジェクト（iOS GPS ロガーアプリ）では、以下を確認なしで自律実行する：

- `cd` ／ディレクトリ移動
- ローカル commit、ファイル編集、ビルド、テスト
- xcodebuild / xcrun simctl / xcodegen 系の Xcode 関連コマンド
- DerivedData の削除（`rm -rf ~/Library/Developer/Xcode/DerivedData/GPSLogger-*` のみ）
- TodoWrite、サブエージェント起動、スクラムワークフロー進行
- スクラムの sprint_phase 切り替え、チケット更新、GitHub Issues 作成・更新

確認が必要なのは「**明らかなセキュリティリスク**」または「**大規模システム変更**」のみ：

- git push（ネット公開）／ git reset --hard・force push
- パッケージ追加・削除（npm install、SPM の新規依存追加など）
- 環境変数や `.env` の変更
- ホームディレクトリ全体の rm -rf、sudo、システム設定変更
- 外部 API への送信・課金が発生する操作
- データベースへの破壊的操作

## Why

junさん本人の発言（2026-05-06）:
> rm -rf のコマンドなどの dangerous なコマンドを除き、各種パーミッションを許可しますので、自律的に進めてください。
> cd~ 系のコマンドもあったけど、こういうディレクトリ間の移動などもパーミッションしますので、自立で大丈夫です。
> 明らかにセキュリティリスクや、大きなシステム変更の可能性を含むものだけ確認してください。

これはグローバルの autonomous-rules.md に記載されているルールよりも明示的に踏み込んだ追加許可。
junさんはスクラム開発で並列にエージェントが動く際、毎回確認ダイアログが出ると進捗が止まる経験を Sprint 1/2 で積んでいる。

## How to apply

- 通常コマンドで止まらない。`cd` や `ls` で確認のために UI を出さない。
- 確認テンプレ（autonomous-rules の §3）を出すのは「git push」「依存追加」「破壊的操作」「外部送信」だけ。
- 迷ったら「これはネット越し or 不可逆 or 機密が漏れる可能性があるか？」を自問し、Yes なら確認、No なら自律実行。
- スクラムの development → review → push のフローで、push 前のレビュー段階だけは引き続き junさんに必ず承認を取る。
