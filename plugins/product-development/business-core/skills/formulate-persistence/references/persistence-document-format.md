# 確定した永続化の判断の書式

- [テンプレート](../assets/templates/command-data-model.md)を使い、固定の節は[残し方](../../../internal/document-consistency/references/fixed-sections.md)に従う。条件と結果は合意から決める。一文ごとに改行し、段落は二、三文、並ぶものは箇条書き、表のセルは短い句にする。

- 確定した[論理テーブル、キー、関係の多重度](logical-tables.md)で表す。この資料が定義するどのテーブルにも[種類](logical-tables.md#種類は三か所に同じ値で書く)を書く。[列の値の記法](column-values.md)に従い、設計で採用を決めた場合は[基底イベントの命名規約](logical-tables.md#基底イベントの命名規約)を使う。

- 確定した改訂の世代は `version` と書く。イベントの順序を指す場合は、その用途を明記する。

- ER 図は、テーブルの数に関係なく erDiagram で置き、列と関係を省略しない。関係は ER 図だけに書く。ほかの資料のテーブルを外部キーで指すなら[参照の一覧](logical-tables.md#ほかの資料のテーブルを外部キーで指すときは参照の一覧を置く)を置く。順序の図は[操作の競合の図](show-violating-orders.md#図)に従う。

- 固定の `## BDD` の節に、保証を左右する変化を Before と After の行で示す。[置く資料](../../../internal/bdd/references/scenario-placement.md)、[場面](../../../internal/bdd/references/choose-scenarios.md)、[ステップ](../../../internal/bdd/references/write-steps.md)、[ID](../../../internal/bdd/references/scenario-ids.md)の決まりに従う。

## 外部処理で BDD にする場面

合意した外部処理で残る行や次の処理が変わる場面は、[場面の選び方](../../../internal/bdd/references/choose-scenarios.md)に従い、Before と After を持つ BDD で示す。
