# 購買申請の決着を確かめる

業務領域ID: `PURCHASE-APPROVAL`

## 目的と達成条件

品目と金額を用意した申請者は購買申請を提出し、同じ申請の承認または差し戻しを確かめる。提出時の所属部署と最初の承認期限が定まる申請を扱う。自分の申請の決着を確認した時点で、承認結果を知る目的を果たす。

発注可否を知るには、同じ申請番号で調達の回答を確認する。調達が発注不可と回答したとき、申請者は承認済みと発注不可の理由の両方を確かめられる。[BDD-PURCHASE-APPROVAL-007](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)

## 場面

田中が2026年6月1日に提出した P-0001 を追う。表は各時点までに課長・部長の判断がなく、部長の承認期限を求められる場合を示す。[BDD-PURCHASE-APPROVAL-002](../../../write-business-knowledge/assets/examples/deadline-obligation.md)、[BDD-PURCHASE-APPROVAL-003](../../../write-business-knowledge/assets/examples/deadline-obligation.md)

| 確認する時点 | 申請者が確かめられること |
|---|---|
| 提出後、6月5日の終わりまで | 課長の承認待ち。担当役職は課長、期限は6月5日 |
| 6月6日0時から6月12日の終わりまで | 部長の承認待ち。担当役職は部長、期限は6月12日 |
| 6月13日0時から | 差し戻し済み |

### [BDD-PURCHASE-APPROVAL-009] 提出した申請で誰の判断をいつまで待つか分かる

```gherkin
Given: 2026年6月1日、総務部の田中は購入する品目と金額を用意した
And: 田中は社員として特定できる
And: 営業日カレンダーから6月5日が課長の承認期限と分かる
When: 田中が購買申請を提出する
Then: 田中は申請P-0001が受け付けられたと確認できる
And: 田中は申請P-0001が総務部の課長の承認待ちだと確認できる
And: 田中は申請P-0001の期限が6月5日だと確認できる
And: 承認結果はまだ出ていない
```

[購買申請を提出する](../../../write-business-knowledge/assets/examples/deadline-obligation.md#購買申請を提出する)

### [BDD-PURCHASE-APPROVAL-010] 課長の期限の日に承認を確かめる

```gherkin
Given: 田中が2026年6月1日に総務部から提出したP-0001は課長の承認待ちである
And: P-0001の期限は6月5日である
And: 鈴木が総務部の課長を務めている
When: 鈴木が6月5日23時59分にP-0001の承認を申し出る
Then: 田中はP-0001が承認済みと確認する
And: 田中は承認結果を知る目的を果たす
And: 申請の品目と金額は保たれる
```

[BDD-PURCHASE-APPROVAL-001](../../../write-business-knowledge/assets/examples/deadline-obligation.md)

### [BDD-PURCHASE-APPROVAL-011] 課長の期限の翌日からは部長の判断を待つ

```gherkin
Given: 田中の申請P-0001は2026年6月5日の終わりまで課長の承認待ちである
And: P-0001の期限は6月5日である
And: 6月8日から12日までが次の五営業日である
When: 6月6日0時を迎える
Then: 田中は、P-0001が部長の承認待ちに移ったと確かめられる
And: 田中は、P-0001の次の期限が6月12日になったと確かめられる
And: 承認結果はまだ出ていない
And: 申請の品目と金額は保たれる
```

### [BDD-PURCHASE-APPROVAL-012] 部長の期限の翌日に差し戻しを確かめる

```gherkin
Given: 田中の申請P-0001は2026年6月12日の終わりまで部長の承認待ちである
And: P-0001の期限は6月12日である
When: 6月13日0時を迎える
Then: 田中はP-0001が差し戻し済みだと確かめられる
And: 申請の品目と金額は保たれる
  NOTE: Rule: 承認期限の翌日になる（BDD-PURCHASE-APPROVAL-003）
    Reason: 部長の判断がないまま承認期限の翌日を迎えた
```

## 未達と回復

承認待ちの間は同じ申請番号で担当役職と期限を確かめる。差し戻しの後も購買が必要なら、申請者は新しい申請を提出できる。[購買申請のライフサイクル](../../../write-business-knowledge/assets/examples/deadline-obligation.md#ライフサイクル)

承認後に処理が止まっても、田中は P-0001 で承認結果を確かめ直せる。発注可否の確認は同じ番号で続けられる。調達の受領を確認できなければ承認担当が照合し、受領後の期限を過ぎても回答がなければ調達が回答を担う。[BDD-PURCHASE-APPROVAL-005](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)、[BDD-PURCHASE-APPROVAL-006](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)

## 照合・決定待ち

**未決。** 部長の承認期限を求められない間の担当と案内、およびカレンダー・役職割当ての遡及訂正後に案内する承認結果は、購買承認の責任者の判断を待つ。[部長の承認期限を求められない場合](../../../write-business-knowledge/assets/examples/deadline-obligation.md#部長の承認期限を求められない場合)、[遷移制約](../../../write-business-knowledge/assets/examples/deadline-obligation.md#遷移制約)
