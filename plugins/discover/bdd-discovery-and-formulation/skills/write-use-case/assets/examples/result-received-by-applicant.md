# 研究助成の採否と理由を受け取る

業務領域ID: `RESEARCH-GRANT-SELECTION`

## 目的と達成条件

研究助成の申請者は、提出した計画が支援の対象になるかを知るため、募集回に申請する。受付の判定は、提出した申請を特定し、提出時点の会員資格と計画書の有無を確認できれば始められる。審査に進んだ申請では、選考委員が採否を確定し、申請者が結果と評価の理由を受け取った時点で目的を果たす。

## 場面

申請者が受付結果を確かめると、審査を待てるかが分かる。審査を行うのは選考委員であり、確定した採否と理由は申請者に届いてはじめて、その人の判断に使える。[申請を審査に回す](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#申請を審査に回す)、[BDD-RESEARCH-GRANT-SELECTION-001](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md)、[BDD-RESEARCH-GRANT-SELECTION-007](../../../write-business-collaboration/assets/examples/transfer-of-authority.md)

### [BDD-RESEARCH-GRANT-SELECTION-008] 申請者は審査に進んだことを確認できる

```gherkin
Given: 2026年7月1日10時、会員の林は計画書を付けて申請R-8を提出した
And: 受付担当の三浦は提出時点の会員資格を確認できる
And: 受付担当の三浦は提出時点の計画書を確認できる
When: 三浦がR-8の受付を判定する
Then: 林はR-8が審査に進んだと確認できる
And: 林は採否を待つ
And: 選考委員はR-8の審査を始められる
```

### [BDD-RESEARCH-GRANT-SELECTION-009] 委員が採択を確定し、申請者が結果と理由を受け取る

```gherkin
Given: 会員の林が2026年7月1日10時に計画書を付けて提出した申請R-8は審査待ちだった
And: 7月2日14時に選考委員の岸がR-8の採択を確定した
And: 7月2日14時に選考委員の岸がR-8の理由を調査の実現性を評価したと確定した
When: 林が事務局からR-8の結果の説明を受ける
Then: 林はR-8の採択を受け取る
And: 林は調査の実現性を評価したという理由を受け取る
And: 林は支援の対象になったと分かる
And: 受付判定は保たれる
And: 計画書は保たれる
```

### [BDD-RESEARCH-GRANT-SELECTION-010] 見送りの理由で、審査の結果だと分かる

```gherkin
Given: 会員の林が2026年7月1日10時に計画書を付けて提出した申請R-8は審査待ちだった
And: 7月2日14時に選考委員の岸がR-8の見送りを確定した
And: 7月2日14時に選考委員の岸がR-8の理由を調査の実現性が低いと確定した
When: 林が事務局からR-8の結果の説明を受ける
Then: 林はR-8の見送りを受け取る
And: 林は調査の実現性が低いという評価の理由を受け取る
And: 林は審査の結果だと分かる
And: 受付判定は保たれる
And: 計画書は保たれる
```

### [BDD-RESEARCH-GRANT-SELECTION-011] 受付を拒まれた申請者は、次回に向けて何を直すか判断できる

```gherkin
Given: 2026年7月1日10時、林は計画書を付けずに申請R-8を提出した
And: 提出時点の林に会員資格がある
When: 受付担当の三浦がR-8の受付を判定する
Then: 林は「計画書なし」で受付を拒まれたと分かる
And: 林は次回に向けて計画書を用意すべきだと判断できる
And: R-8の採否は確定しない
  NOTE: Rule: [応募条件を満たさない理由](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#応募条件を満たさない理由)
    Reason: 提出時点の林に会員資格はあるが、計画書の添付がない
```

## 未達と回復

R-8の採否が確定していても、林に評価理由を伴う結果が届かなければ目的は未達である。事務局が確定済みのR-8を確認できれば、審査をやり直さず説明に使える。受付拒否の理由を受け取った場合は、次回の募集に向けて該当する条件を補えるか確かめる。見送りの場合は、受け取った評価の理由を今後の計画に使える。[BDD-RESEARCH-GRANT-SELECTION-002](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md)、[BDD-RESEARCH-GRANT-SELECTION-003](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md)

## 照合・決定待ち

未決。R-8の結果が届かないときに林が確かめ直せる経路と担い手は、[業務連携の照合・決定待ち](../../../write-business-collaboration/assets/examples/transfer-of-authority.md#照合決定待ち)で決める。採否が確定した時点と、林が結果と理由を受け取った時点を分けて扱う。
