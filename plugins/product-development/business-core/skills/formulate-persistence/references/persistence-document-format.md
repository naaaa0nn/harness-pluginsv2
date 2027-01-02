# 確定した永続化の判断の書式

- [テンプレート](../assets/templates/command-data-model.md)を使い、固定の節は[残し方](../../../internal/document-consistency/references/fixed-sections.md)に従う。条件と結果は合意から決める。一文ごとに改行し、段落は二、三文、並ぶものは箇条書き、表のセルは短い句にする。

- 確定した[論理テーブル、キー、関係の多重度](logical-tables.md)で表す。この資料が定義するどのテーブルにも[種類](logical-tables.md#種類は三か所に同じ値で書く)を書く。[列の値の記法](column-values.md)に従い、設計で採用を決めた場合は[基底イベントの命名規約](logical-tables.md#基底イベントの命名規約)を使う。

- 確定した改訂の世代は `version` と書く。イベントの順序を指す場合は、その用途を明記する。

- ER 図は、テーブルの数に関係なく erDiagram で置き、列と関係を省略しない。関係は ER 図だけに書く。ほかの資料のテーブルを外部キーで指すなら[参照の一覧](logical-tables.md#ほかの資料のテーブルを外部キーで指すときは参照の一覧を置く)を置く。順序の図は[操作の競合の図](show-violating-orders.md#図)に従う。

- 固定の `## BDD` の節に、保証を左右する変化を Before と After の行で示す。[置く資料](../../../internal/bdd/references/scenario-placement.md)、[場面](../../../internal/bdd/references/choose-scenarios.md)、[ステップ](../../../internal/bdd/references/write-steps.md)、[ID](../../../internal/bdd/references/scenario-ids.md)の決まりに従う。

## 保持期間は、説明と照合に要る期間から決める

説明期間内の判断については、その判断が参照した事実と規則の version もたどれるようにする。たとえば説明期間内の承認が、一つ前の期間の条件表を参照していれば、古い条件表も保持する必要がある。表を参照した最後の判断が説明期間外になり、ほかの保証にも不要なら、説明のための保持を終える。

業務知識が定める[後で再現する結果](../../../internal/business-modeling/references/business-knowledge.md#後で知る必要がある事実)と消す期限、[業務連携の照合期間](../../../internal/business-modeling/references/business-collaboration.md)から、どの事実をいつまで保持するかを決める。どの時点の答えが要るかがどちらにも無ければ、[業務を決める人に問う](../../design-tables/SKILL.md#残す事実は後で答える問いから決める)。
