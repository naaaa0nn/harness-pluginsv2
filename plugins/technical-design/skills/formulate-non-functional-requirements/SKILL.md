---
name: formulate-non-functional-requirements
description: 業務の結果と利用条件を根拠に、速さ、停止と復旧、検知、規模、容量、費用、乱用で止まらないための非機能要件を決める。「非機能要件を決めて」「応答の目標値を見直して」と頼まれたときに使う。
---

# 非機能要件を、後から合否を判定できる形で決める

次の事実を、渡された資料、コード、運用の記録、利用者の答えから集める。足りない事実は[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従って扱う。

- 対象と、業務で何ができなければならないか
- 利用者がどれだけ待てるか、待てないと何に困るか
- 利用の規模と、その根拠
- 費用や運用の制約

[非機能要件の判断](references/non-functional-requirements.md)に従い、何をどの条件でどこまで満たすかを書く。閲覧可否、成立と拒否の条件、業務上の利用上限は、ここでは決めない。決まっている条件の下で、運用に求める目標を定める。

満たしたかを判定する目標に、資料の中で一意の `NFR-<番号>` を付ける。容量の見積もり、乱用の想定負荷、運用費の上限には付けず、節の名前で指す。費用が分かった後の目標値の見直しは [`design-decisions`](../../internal/design-decisions/SKILL.md)、満たせない要件は[満たせない要件の返し方](../../internal/decisions-and-mismatches/references/return-mismatches.md#満たせないと言えるのはどの案でも満たせないときである)に従う。

## 返すもの

[テンプレート](assets/templates/non-functional-requirements.md)に沿って書き、[見本の一覧](assets/examples/README.md)から条件の合うものを読んで参考にし、指定された場所に保存する。保存先、非機能要件の番号と目標、仮置き、要照合、要観測、未決を返す。
