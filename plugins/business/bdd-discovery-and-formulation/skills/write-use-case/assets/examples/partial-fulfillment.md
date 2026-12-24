# 一括で集荷を依頼し、引き渡せる荷物を確かめる

業務領域ID: `PICKUP-DISPATCH`

## 目的と達成条件

東倉庫の倉庫担当者は、一日の集荷予定に含まれる荷物を運送会社Xに引き渡せるか確かめる。全明細について受付か拒否かが確定すれば確認を終えられる。途中でも、受付済みの荷物から引渡しに進める。[引渡しを進められる荷物](../../../write-business-knowledge/assets/examples/batch-dispatch.md#引渡しを進められる荷物)

## 場面

### [BDD-PICKUP-DISPATCH-010] 一部の結果が分かれば、その中で引渡しに進める

```gherkin
Given: 東倉庫は2026年6月1日16:00にA、B、Cの集荷を運送会社Xへ一括で依頼した
And: 初回の応答でM-101の受付を得た
And: 初回の応答でM-102の拒否を得た
When: 倉庫担当者が初回の応答を記録する
Then: 倉庫担当者はAを引き渡せると分かる
And: Bは拒否済みとして引渡しの対象から外される
And: 応答がないCは未確認として確認を続けられる
```

[BDD-PICKUP-DISPATCH-006](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#bdd-pickup-dispatch-006-一括の回答から明細ごとの受付と拒否が分かる)・[BDD-PICKUP-DISPATCH-001](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-pickup-dispatch-001-一回の依頼の中で荷物ごとに結果が分かれる)

### [BDD-PICKUP-DISPATCH-011] 最後の明細を確認して全件の確認を終える

```gherkin
Given: 2026年6月2日、東倉庫の倉庫担当者は前日分のAの受付を記録済みである
And: 2026年6月2日、東倉庫の倉庫担当者は前日分のBの拒否を記録済みである
And: Cの明細M-103だけが未確認である
And: 担当者は問い合わせで運送会社Xが返したM-103の受付を得た
When: 倉庫担当者がM-103の受付を記録する
Then: 倉庫担当者はCも引渡しに進めると分かる
And: 倉庫担当者は全件の確認を終えられる
And: Aの受付は保たれる
And: Bの拒否は保たれる
And: 初回の応答でCの結果を確認できなかった事実は保たれる
```

[明細の確定回答を記録する](../../../write-business-knowledge/assets/examples/batch-dispatch.md#明細の確定回答を記録する)

## 未達と回復

最初の結果が全件分そろわなければ、倉庫担当者は未確認の明細を元の番号で問い合わせる。[結果が分からない集荷明細を元の番号で確かめる](unknown-result.md)

## 照合・決定待ち

未決。未確認のまま送信を再開できる条件と、拒否済みの荷物を再手配する引受け先は、連携の判断を待つ。[確認結果が不明なときの送信再開](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#確認結果が不明なときの送信再開)・[拒否後の手配](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#拒否後の手配)
