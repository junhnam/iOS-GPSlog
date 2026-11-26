---
name: エージェントのモデル割り当て方針
description: スクラム/QA エージェントのモデル指定。トークン消費を抑えるため scrum-po-sm のみ Opus、その他は Sonnet。
type: feedback
originSessionId: 74bb2d7c-5cb0-4c9c-b50e-d9f6e7a57389
---
## ルール

スクラム関連エージェントおよび QA Multi-Agent のモデル割り当て:

| エージェント | モデル | 役割 |
|---|---|---|
| `scrum-po-sm` | **opus** | プランニング・レビュー・優先度判断などの戦略的判断 |
| `scrum-dev-agent` | sonnet | 実装作業 |
| `scrum-designer` | sonnet | UI デザイン |
| `qa-orchestrator` | **opus** | QA 統括（テスト設計・モニタリング・最終品質判定の司令塔） |
| `qa-implementer` | sonnet | テスト実装 |
| `qa-runner` | sonnet | テスト実行 |
| `qa-fixer` | sonnet | バグ修正 |

## Why

junさん本人の指示（2026-05-06）:
> スクラム PO/SM - Opus / その他 - Sonnet
> この体制で、トークン消費を抑えながら稼働して欲しいです。
> （直後の補足）qa-orchestrator は opus を維持してください。

理由:
- PO/SM・QA Orchestrator は戦略的判断（チケット分解、優先度、リスク予測、テスト設計・最終品質判定）が中心。
  Opus の判断力が最もコスト対効果が高いポジション。
- Dev / Designer / QA Implementer / QA Runner / QA Fixer は手を動かす作業中心。Sonnet で十分な品質が出ることが Sprint 1〜3 で実証済み。
- 並列で複数走らせるエージェント（Dev x2, QA Runner x3 など）こそ Sonnet にしてコスト削減効果が大きい。
- QA Orchestrator も「司令塔」役なので、PO/SM と同じ理由で Opus 維持。

## How to apply

- これらのエージェントは frontmatter に `model:` を明記済み（`/Users/hirayamajunya/.claude/agents/*.md`）
- Agent ツール呼び出し時に `model` パラメータを渡せばエージェント定義を上書きできるが、**通常は frontmatter のままで OK**
- 例外的に Opus が必要な状況（Dev で複雑な設計判断が必要な時など）は、その時点で個別に判断して Agent 呼び出し時に `model: "opus"` で上書き
- 設定変更したい場合は対応するエージェントの frontmatter を編集（グローバル `~/.claude/agents/`）

## 注意

- `scrum-po-sm` は Opus だが、メインの会話エージェント（私）も Opus 4.7 1M context で動いている。
  PO/SM をサブエージェントで起動する場合、親と同じ Opus で動くため context 別建てになるだけで、コスト的には変わらない。
- Sprint 1〜3 では PO/SM、Dev、QA すべてデフォルト（親モデル＝Opus 4.7）で動いていた。
  この変更で Sprint 4 以降は Dev / QA / Designer が Sonnet になり、トータルのトークンコストが大幅減のはず。
