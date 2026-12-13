# system-design

守る業務の結果、品質を守る水準、指定したクラウド内の構成を、それぞれ一つの資料として根拠付きで決めます。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`discover-requirements`](skills/discover-requirements/SKILL.md) | 依頼、当事者の目的と成否の根拠、範囲、保存先 | 受益者、守る結果、範囲と未決を示す要件資料 |
| [`define-non-functional-requirements`](skills/define-non-functional-requirements/SKILL.md) | 対象範囲、守る業務の結果、利用規模、制約、保存先 | 品質を守る条件と水準、優先順位、未決を示す非機能要件資料 |
| [`design-cloud-architecture`](skills/design-cloud-architecture/SKILL.md) | 指定した AWS または Google Cloud、要件・非機能要件、論理設計、運用・予算の制約、保存先 | 編集できる構成図、選定理由、障害時の振る舞い、費用見込み、見直し条件を示す構成資料 |

品質目標だけの改訂も、その目的と対象が確認できれば依頼できます。構成を決める場合は、合意した業務と品質の要求を入力にします。

## 範囲

クラウド構成は指定された一つのプロバイダー内が対象です。既存の外部環境との接続は制約として扱います。プロバイダー選定、複数クラウドへの責任配分、業務規則の定式化、データモデルとアプリケーション内部の設計、IaC の実装は範囲外です。
