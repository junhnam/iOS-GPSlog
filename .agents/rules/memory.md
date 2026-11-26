---
trigger: always_on
---
# このプロジェクトで覚えていること（Claude Code のメモリから移したもの）

過去のセッションで学んだ決まり・好み・事実の目次。作業に関係しそうな項目は、リンク先（`.agents/memory/`）を読んでから作業する。中身は書き出した時点のもの。新しく覚えることは、このプロジェクトのルールファイル（AGENTS.md）か KNOWLEDGE.md に書く。

- [エージェントのモデル割り当て](../memory/feedback_agent_models.md) — scrum-po-sm のみ Opus、Dev / Designer / QA はすべて Sonnet（トークン消費削減）
- [自律運用の拡張ルール](../memory/feedback_autonomy_scope.md) — cd・通常コマンドは自律、明らかなセキュリティリスクや大規模システム変更だけ確認
- [ハンドオーバー自動更新運用](../memory/feedback_handover_cadence.md) — 長時間セッションでは節目ごとに .claude-handover.md を更新してコンテキスト圧縮に備える
- [トークン使用量の限界](../memory/feedback_token_visibility.md) — 私はコンテキスト残量の数値をリアルタイム取得できない、節目更新で代替する
- [ユーザー像](../memory/user_profile.md) — junさん：非エンジニアの QA エンジニア、akippa 所属
- [iOS GPS ロガープロジェクト](../memory/project_ios_gps_logger.md) — Sprint 3 進行中、スクラム開発、GitHub: junhnam/iOS-GPSlog
- [iOS Build 番号の解釈](../memory/project_ios_build_number.md) — 実機の「Build {数字}」は Unix エポック秒。`date -r {数字}` で生成時刻が分かる、実機反映チェックで必須
