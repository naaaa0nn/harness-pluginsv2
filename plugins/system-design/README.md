# system-design

**誰の何を実現するかと、どの水準で動けばよいかを要件にし、必要に応じて指定クラウドでの構成案を設計する plugin です。**

## どういう時に使うか

新しい開発の目的や範囲が曖昧なら要件を整理します。利用規模や可用性を設計で使える条件にしたいときは、非機能要件の型を選びます。

- 「この依頼で誰が何をできる必要があるか、対象範囲と残る判断を整理して」なら `discover-requirements`。
- 「高可用という希望を、どの障害で何を守り、どれくらいで復旧するか分かる形にして」なら同じ入口で非機能要件。
- 「要件と論理設計をもとに、指定した AWS の構成を比べて、構成図と採用理由を残して」なら `design-cloud-architecture`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「そもそも誰が何に困っていて、何を確かめれば解く価値が分かるか整理して」なら `product-planning`。
- 「承認や拒否の条件を、具体的な業務の例で詰めて」なら `bdd-discovery-and-formulation`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`discover-requirements`](skills/discover-requirements/SKILL.md) | 依頼する資料の型、根拠資料、保存先。非機能要件の場合は上流の要件 | 要件または非機能要件の資料一つ、決定・仮置き・未決、それらの根拠と検査結果 |
| [`design-cloud-architecture`](skills/design-cloud-architecture/SKILL.md) | 指定した AWS または Google Cloud、要件・非機能要件、論理設計、組織・運用・予算の制約、保存先 | 編集できる構成図と構成資料、選定理由と代替候補、障害時の振る舞い、費用見込み、見直し条件と未検証事項 |

要件では、確認した事実と推定を区別します。構成では、構成要素が担う役目、処理の流れ、信頼の境目と障害時の結果を構成図と本文で説明します。

## 何をしないか

顧客の課題と価値仮説の発見は `product-planning`、合意した業務規則や利用場面の定式化は `bdd-discovery-and-formulation` が扱います。

選んだ構成で何をどの層で守るかの分析は `security-design`、関係データベースの制約や索引は `rdb-design` が扱います。

## ほかの plugin との関係

`product-planning` の価値仮説と利用者像は要件の根拠になります。合意した目的・要求は `bdd-discovery-and-formulation` に渡せます。

構成設計には、案件で揃えた論理設計を使えます。構成の資料は `security-design` や `rdb-design` の作業で、守りや物理設計の前提になります。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin system-design
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
