# test-design

守る結果が破れたとき、判断に必要な時点までにその違反を見つけられるよう、何をどこでどう確かめるかを決め、置いた検査が走り、違反で落ちることを確かめる。

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [design-verification-strategy](skills/design-verification-strategy/SKILL.md) | 契約、設計、既存の試験、実行環境 | 製品全体のリスク、観測の配分と実行時点 |
| [design-change-verification](skills/design-change-verification/SKILL.md) | 変更差分、影響する約束、既存の検査 | 今回の受入条件と回帰の観測 |
| [design-property-placement](skills/design-property-placement/SKILL.md) | 性質、成立時点、既存の設計と経路 | 既存の守りが働く経路と不足、主担当と外側に残す観測、観測の時点 |
| [wire-checks-to-run](skills/wire-checks-to-run/SKILL.md) | 性質の一覧（識別子、一文、持ち主）、守っている仕組み、間に合うべき判断、検査と実行の設定、実行記録 | 性質と検査の対応、走っていない検査、壊しても落ちない検査とその理由、持ち主へ返す文 |
| [design-api-test-scenarios](skills/design-api-test-scenarios/SKILL.md) | 合意済みの公開契約、業務例、公開操作 | 入出力、権限、拒否、再送のシナリオと契約の不一致・不足 |
| [design-e2e-test-scenarios](skills/design-e2e-test-scenarios/SKILL.md) | 利用者の結果、実際の経路と接続 | 利用者が結果を得るところまで確かめるシナリオ |
| [plan-exploratory-testing](skills/plan-exploratory-testing/SKILL.md) | 未知のリスク、操作できる範囲、既存の試験 | 固定した試験で漏れる違反を探す計画 |
