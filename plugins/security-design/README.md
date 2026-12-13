# security-design

誰にどの損失を許さないか決め、守る結果を破る経路から防御を設計し、既存の実装に脆弱性が残っていないか調べる plugin です。

| 入口 | 頼める仕事 | 渡す根拠 | 成果物 |
|---|---|---|---|
| [`decide-what-to-protect`](skills/decide-what-to-protect/SKILL.md) | 何を誰からどこまで守るか決める | 業務上の約束、要件、利用者の決定と制約 | 許されない損失、優先順位、許容範囲 |
| [`design-security`](skills/design-security/SKILL.md) | 新規・既存のサービスで、どこで防ぎ、どこまで被害を抑えるかを決める | 守る結果と許容範囲、構成、運用の持ち主 | 被害に至る経路、強制点、被害の上限と停止手段、検証計画 |
| [`audit-security`](skills/audit-security/SKILL.md) | 「外から攻めて確かめて」「侵入試験」「ホワイトボックス／ブラックボックス」の依頼を受け、実装を調べて防御を検証する | 守る結果、対象の版と調べる範囲、コード・設定・証拠、利用できる試験環境 | 成立する経路と塞ぐ順、遮断と未調査、試験の観測、修正後の再確認条件 |

守る結果と許容損失が既存の要件で定まっていれば、設計や監査から始められます。成果物を保存する場合は保存先を指定してください。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、plugin 名に `security-design` を指定します。Claude Code と Codex の両方に導入でき、片方だけの場合は `--runtime claude` または `--runtime codex` を追加します。
