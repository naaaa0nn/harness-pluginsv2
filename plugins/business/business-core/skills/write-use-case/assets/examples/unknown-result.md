# 結果が分からない集荷明細を元の番号で確かめる

業務領域ID: `CARRIER-RESPONSE`

## 目的と達成条件

東倉庫の倉庫担当者は、2026年6月1日分の荷物Cを運送会社Xに引き渡せるか確かめる。元の明細 `M-103` が確定していれば、初回の応答の記録がなくても、この番号で結果を尋ねられる。倉庫担当者が受付または拒否を確認し、続く記録で引渡しの可否を確定できれば達成となる。[明細ごとの引渡しと残りの確認](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#明細ごとの引渡しと残りの確認)・[明細の確定回答を記録する](../../../write-business-knowledge/assets/examples/batch-dispatch.md#明細の確定回答を記録する)

## 場面

### [BDD-CARRIER-RESPONSE-004] 同じ明細の受付を確かめて引渡しに進める

```gherkin
Given: 東倉庫の2026年6月1日分を運送会社Xが受領した
And: 運送会社XはM-103を受け付けた
And: M-103の初回の応答は失われた
And: 6月2日分のM-104を依頼した
And: 倉庫担当者は問い合わせでXからM-103の受付を確認した
When: 倉庫担当者がその受付を記録する
Then: 倉庫担当者は荷物Cを引き渡せると分かる
And: 初回の応答は未記録のままである
And: 翌日分のM-104は未確認のままである
```

### [BDD-CARRIER-RESPONSE-005] 別の明細の回答では結果が分からない

```gherkin
Given: 2026年6月2日、東倉庫の倉庫担当者は前日分のM-103の結果を確認できていない
And: 運送会社Xへの問い合わせで得られるのはM-101の受付だけである
When: 倉庫担当者がM-103の結果を問い合わせる
Then: 倉庫担当者はM-103の結果が不明だと分かる
And: 倉庫担当者は荷物Cの引渡しを保留する
  NOTE: Rule: 回答を適用する明細（下記のBDD-CARRIER-RESPONSE-002）
    Reason: 回答の番号M-101は対象のM-103と一致しない
```

[BDD-CARRIER-RESPONSE-002](../../../write-business-collaboration/assets/examples/response-identity.md#bdd-carrier-response-002-番号が合わない回答では対象明細の結果は分からない)

### [BDD-CARRIER-RESPONSE-006] 同じ予定を再実施しても結果は分からない

```gherkin
Given: 東倉庫の2026年6月1日分の集荷明細は確定済みである
And: 荷物Cの明細M-103は未確認である
When: 倉庫担当者が6月2日16:00に6月1日分の集荷予定を再び実施しようとする
Then: 倉庫担当者は再実施が拒まれたと分かる
And: M-103は未確認のままだと分かる
And: 追加の明細は生まれない
  NOTE: Rule: 同じ集荷予定の実施は一回まで（下記のBDD-PICKUP-DISPATCH-003）
    Reason: 倉庫、運送会社、予定日が明細を確定した予定と同じである
```

[BDD-PICKUP-DISPATCH-003](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-pickup-dispatch-003-同じ予定は重ねて実施しない)

### [BDD-CARRIER-RESPONSE-007] 同じ明細の拒否が分かれば確認を終えられる

```gherkin
Given: 2026年6月2日、東倉庫の倉庫担当者は前日分のM-103の受付を記録していない
And: 2026年6月2日、東倉庫の倉庫担当者は前日分のM-103の拒否を記録していない
And: 問い合わせでは運送会社XからM-103の明示的な拒否を確認した
When: 倉庫担当者がその拒否を記録する
Then: 倉庫担当者は荷物Cを引き渡せないと分かる
And: M-103の受付確認は終わる
And: 倉庫側の記録は拒否済みになる
  NOTE: Rule: 引渡しを進められる荷物（下記の定義）
    Reason: M-103に対する拒否が確定し、引渡しに必要な受付がない
```

[引渡しを進められる荷物](../../../write-business-knowledge/assets/examples/batch-dispatch.md#引渡しを進められる荷物)

## 未達と回復

明細を確定して送る前に止まっても、倉庫担当者は残った `M-103` で結果を問い合わせられる。運送会社が受領した後に応答が消えた場合も同じ番号を使う。確定結果が分からなければ引渡しを保留する。[BDD-PICKUP-DISPATCH-009](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#bdd-pickup-dispatch-009-送信前に停止しても元の明細を確認の対象にできる)

`M-101` の受付を `M-103` に記録するよう求めても、倉庫担当者には記録要求の拒否と理由が返る。荷物Cの引渡しは保留したまま、元の `M-103` で確認を続けられる。[BDD-PICKUP-DISPATCH-005](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-pickup-dispatch-005-別明細への回答を使った記録要求を拒む)

## 照合・決定待ち

未決。問い合わせの結果が不明だったときに安全に送信を再開できる条件と、確定回答が後から訂正された場合の引渡しへの影響は、運送会社と倉庫の合意を待つ。[確認結果が不明なときの送信再開](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#確認結果が不明なときの送信再開)・[訂正された回答の効力](../../../write-business-collaboration/assets/examples/response-identity.md#訂正された回答の効力)
