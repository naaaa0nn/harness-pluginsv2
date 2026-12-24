# 蔵書案内のドメインモデル

この業務は集約と状態遷移を持たず、資料を探すときの選択と順序を決める。

## 判断に使う値と結果

![判断の持ち主と値の関係](.assets/domain-model-relations.drawio.svg)

<!-- domain-model:elements -->

| 識別子 | 名前 | 種別 |
| --- | --- | --- |
| CatalogCandidate | 案内対象 | 値オブジェクト |
| BookNumber | 資料番号 | 値オブジェクト・文脈共有 |
| Subject | 分野 | 値オブジェクト・文脈共有 |
| Interest | 関心分野 | 値オブジェクト |

<!-- domain-model:relations -->

| 関係元 | 関係先 | 種類 | 関係 |
| --- | --- | --- | --- |
| Interest | CatalogCandidate | 依存 | 同じ分野か判定する |
| Interest | Subject | 参照 | 関心のある分野 |
| CatalogCandidate | Subject | 参照 | 分野 |
| CatalogCandidate | BookNumber | 参照 | 資料番号 |

資料を選ぶ条件は関心分野と案内対象の値だけで判定できるので、関心分野が判定を持つ。案内対象を集めて選び、並べる手順は読み取りの手順が持ち、ドメインサービスは置かない。

## 選択と順序

関心分野と同じ分野の資料だけを選ぶ（BDD-LENDING-001）。選んだ資料は資料番号の小さい順に並べる（BDD-LENDING-002）。
