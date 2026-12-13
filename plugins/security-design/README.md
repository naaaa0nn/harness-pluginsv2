# security-design

誰にどの損失を許さないかを決め、その結果を破る経路から防御と検証を設計する plugin です。設計資料から、防御の限界と残るリスクを判断できます。

| 入口 | 頼める仕事 | 渡す根拠 | 成果物 |
|---|---|---|---|
| [`decide-what-to-protect`](skills/decide-what-to-protect/SKILL.md) | 何を、誰から、どこまで守るか | 対象の目的、業務上の約束、確認できる要件、利用者の決定と制約 | 守る結果と許容する損失の資料 |
| [`design-security`](skills/design-security/SKILL.md) | どう被害が起こり、どこで防ぎ、どう確かめるか | 守る結果と許容範囲が分かる要件、構成・コード・設定・運用体制、あれば既存の証拠 | 脅威・防御・検証の設計資料 |

どちらの入口にも保存先を渡します。既存の要件で守る結果が判断できれば、`design-security` を直接使えます。許容損失などの未決は、影響と推奨を添えて判断の持ち主へ返します。

[防御設計の記述例](skills/design-security/references/example.md)では、所属の変更と非同期の委任をまたぐ被害、その強制点、検証を一つの資料でたどれます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、plugin 名に `security-design` を指定します。Claude Code と Codex の両方に導入でき、片方だけの場合は `--runtime claude` または `--runtime codex` を追加します。
