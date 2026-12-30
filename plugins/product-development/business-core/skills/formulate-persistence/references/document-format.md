# 永続化の資料の書式

- [テンプレート](../assets/templates/command-data-model.md)を使い、固定の節は[残し方](../../../internal/document-consistency/references/fixed-sections.md)に従う。条件と結果は合意から決める。一文ごとに改行し、段落は二、三文、並ぶものは箇条書き、表のセルは短い句にする。
- 確定した論理テーブル、キー、関係の多重度で表す。[保存表現](storage-representations.md)では、業務の有効期間とシステムの記録期間を取り違えない。列の型は標準 SQL の型名で書き、列ごとに NULL の可否と、限られた値を[すべて示す](columns.md)。[追記の記法](immutable-data-model.md)は、該当する合意がある場合に使う。
- 確定した改訂の世代は `version` と書く。イベントの順序を指す場合は、その用途を明記する。楽観ロックだけに使う列は、並行制御の実装に属するため、永続化の資料に載せない。
- ER 図は、テーブルの数に関係なく erDiagram で置き、列と関係を省略しない。関係は ER 図だけに書く。ほかの資料のテーブルを外部キーで指すなら[参照の一覧](columns.md#ほかの資料のテーブルを外部キーで指すときは参照の一覧を置く)を置く。順序の図は[操作の競合の図](operation-overlap.md#図)と[図の規約](../../../internal/diagrams/SKILL.md)に従う。
- 固定の `## BDD` の節に、保証に関わる変化を Before と After の行で示す。[置く資料](../../../internal/document-boundaries/SKILL.md#場面を置く資料)、[場面](../../../internal/bdd/references/choose-scenarios.md)、[ステップ](../../../internal/bdd/references/write-steps.md)、[ID](../../../internal/bdd/references/scenario-ids.md)の決まりに従う。ID は `BDD-<業務領域>-<番号>` で、番号は業務領域で使っている最大の次を使う。[外部処理の BDD](technical-process-lifecycle.md)は、該当する合意がある場合に使う。
- 拒むときは理由、保つもの、拒まれた人に開示してよい事実を書き、[文面は書かない](../../../internal/document-boundaries/SKILL.md#拒否の文面は業務の資料に書かない)。
