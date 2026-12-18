# verification-strategy

**開発者と引き渡しを判断する人が、守る約束に必要な証拠を選び、対象版を受け入れられる範囲を判断する。**

テストは、守る結果の違反を見分ける証拠を得る手段である。[検証の原則](internal/verification-principles/SKILL.md) は、守る結果の特定、違反を作れない設計、判断に間に合う配分、違反と成立を見分ける観測、証拠が支える範囲の結論を定める。

## 公開入口

| 入口 | 受け取るもの | 返すもの | 使う場面 |
|---|---|---|---|
| [design-verification-strategy](skills/design-verification-strategy/SKILL.md) | 契約、設計、既存の試験、実行環境 | リスク、観測の配分、どの時点に証拠を揃えるか | 製品を継続して変更するための検証戦略を決める |
| [design-change-verification](skills/design-change-verification/SKILL.md) | 変更範囲、合意、既存の証拠 | 今回の受入条件、実行する時点、回帰の提案 | 変更前に、何が揃えば引き渡せるかを決める |
| [design-api-test-scenarios](skills/design-api-test-scenarios/SKILL.md) | 業務の成立と拒否、公開操作、既存の定義 | 呼び手との公開契約と、それを観測する試験 | 認可、結果の写し、再送を確かめる |
| [design-e2e-test-scenarios](skills/design-e2e-test-scenarios/SKILL.md) | 利用者の目的、変更範囲、実構成 | 実経路と、受け手が得る結果の観測 | 接続の不備で利用者に結果が届かないことを検出する |
| [design-property-placement](skills/design-property-placement/SKILL.md) | 守る性質、破れ得る経路、設計 | 性質を守る境界と、主担当・外側の観測 | 不変条件や操作の順で変わる性質の持ち場を決める |
| [plan-exploratory-testing](skills/plan-exploratory-testing/SKILL.md) | 既存の証拠、未知の違反、環境と時間 | 探索する条件と、再現・回帰に渡す記録 | 固定した試験が見落とす違反を探る |
| [verify-change](skills/verify-change/SKILL.md) | 合意した受入条件、対象版、実行結果 | 成立・違反・未確認と引き渡しの判定 | 変更後に証拠を照合する |
| [review-mutation-results](skills/review-mutation-results/SKILL.md) | 変更、守る結果、通常検査と変異の実行結果 | 変異の分類と、差を観測する追加の試験 | 生き残った変異が示す検出不足を点検する |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)で、plugin 名に `verification-strategy` を指定する。
