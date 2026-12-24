# security-design

誰にどの損失を許さないか決め、守る結果を破る経路から防御を設計し、今の実装のどこから破れるかを調べる plugin です。

| 入口 | 頼める仕事 | 渡す根拠 | 成果物 |
|---|---|---|---|
| [`decide-what-to-protect`](skills/decide-what-to-protect/SKILL.md) | 何を誰からどこまで守るか決める | 業務上の約束、要件、利用者の決定と制約 | 許されない損失、優先順位、許す損失とその理由 |
| [`design-security`](skills/design-security/SKILL.md) | 新規・既存のサービスで、どこで防ぎ、どこまで被害を抑えるかを決める | 守る結果と許容範囲、構成、運用の持ち主 | なぜ破れるか、次に足されるコードにも効く強制点、残る被害と止め方、検証計画 |
| [`audit-security`](skills/audit-security/SKILL.md) | 既存のコード・設定・差分で、守る結果がどこから破れ、どれから塞ぐかを証拠で判定する | 対象の版と調べる範囲、コード・設定・証拠、あれば守る結果と試験環境 | 塞ぐ順と成立する経路、決めること、未確認と未調査の範囲 |
| [`protect-entry-points`](skills/protect-entry-points/SKILL.md) | 対象リポジトリ、保存先。あれば品質要求や追加資料 | 外部から呼べる入口ごとの保護の宣言、無防備な入口や未決の報告 |

どの入口からでも始められます。守る結果が渡されなければ、設計と監査は仮に置いて明示し、答えで結論が変わるものだけを問いとして返します。成果物を保存する場合は保存先を指定してください。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、plugin 名に `security-design` を指定します。Claude Code と Codex の両方に導入でき、片方だけの場合は `--runtime claude` または `--runtime codex` を追加します。
