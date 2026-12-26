---
name: define-non-functional-requirements
description: 業務の結果と利用条件を根拠に、速さ、停止と復旧、検知、規模、容量、費用、乱用で止まらないための非機能要件を決める。「非機能要件を決めて」「応答の目標値を見直して」と頼まれたときに使う。
---

# 非機能要件を、後から合否を言える形で決める

対象、業務の結果の番号と名前、利用規模と根拠、合意した制約、保存先を受け取る。利用者が待てる時間は、ユースケースの「未達と回復」から受け取る。規模は運用記録や利用の見込みから求める。

[非機能要件の判断](references/non-functional-requirements.md)に従い、何をどの条件でどこまで満たすかを書く。閲覧可否、成立と拒否の条件、業務上の利用上限は業務知識から受け取る。非機能要件は、その条件の下で運用に求める目標を定める。

非機能要件に `NFR-<番号>` を付け、[`design-software-architecture`](../design-software-architecture/SKILL.md) に渡す。費用が返った後の目標値の見直し、満たせない要件、未決は [`design-decisions`](../../internal/design-decisions/SKILL.md) に従う。

## 返すもの

[雛形](assets/templates/non-functional-requirements.md)と[見本](assets/examples/non-functional-requirements.example.md)を使い、絶対パスで指定された場所に保存する。保存先、非機能要件の番号と目標、仮置きと未決を返す。
