# 応募受付から研究助成の審査へ案件を渡す約束

業務領域ID: `RESEARCH-GRANT-SELECTION`

## 満たす結果

申請者は、自分の申請が応募条件で拒まれたか、審査で見送られたかを区別できる。審査の結論で受付の判定まで置き換えると、申請者はどの判断について説明を求めればよいか分からなくなる。

## 責任の境界

事務局の受付担当者は、提出時点の会員資格と計画書の有無に基づき、申請を審査に回すかを決める。選考委員は、審査に回った申請の採否と評価理由を決める。[申請を審査に回す](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#申請を審査に回す)、[BDD-RESEARCH-GRANT-SELECTION-002](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md)、[BDD-RESEARCH-GRANT-SELECTION-004](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md)

## 約束

### 審査に渡す条件と採否の権限

受付担当者が同じ申請を審査待ちにした時点から、選考委員がその採否を判断できる。受付担当者は受付の結果を説明する。選考委員は確定した採否と評価理由を、同じ申請番号で事務局が結果を伝える際の根拠として示せるようにする。会員資格を確認できず受付が保留されている間は、受付担当者が確認を担う。判定を再開する条件は[受付保留の遷移制約](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#遷移制約)に従う。

**受付のどの結果から、選考委員が採否を確定できるか？**

```mermaid
flowchart TB
    Intake{"受付担当者が応募条件を確認"} -->|条件を満たす| Ready["審査待ち"]
    Ready --> Review["選考委員が採否と評価理由を決める"]
    Intake -.->|会員資格を確認できない| Pending["受付担当者が確認を続ける"]
    Intake -.->|条件を満たさない| Rejected["受付担当者が拒否理由を伝える"]
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    classDef warning fill:#2b2410,stroke:#facc15,color:#f2f2f2,stroke-width:2px
    classDef failed fill:#2e1216,stroke:#ff1f2a,color:#f2f2f2,stroke-width:2px,stroke-dasharray:5 3
    class Ready,Review normal
    class Pending warning
    class Rejected failed
```

## [BDD-RESEARCH-GRANT-SELECTION-005] 審査待ちになった申請は選考委員が見送れる

```gherkin
Given: 林の申請R-8には計画書がある
And: 受付担当の三浦は提出時点の会員資格を確認してR-8を審査待ちにした
And: 選考委員の岸はこの募集回の選考を委ねられている
When: 7月2日14時に岸がR-8の調査の実現性を低く評価して見送りを示す
Then: R-8の見送りが確定する
And: R-8の「調査の実現性が低い」という評価理由が確定する
And: 岸は同じR-8の結果を事務局に示せる
And: 三浦が審査に回した受付結果は保たれる
```

## [BDD-RESEARCH-GRANT-SELECTION-006] 受付保留中の申請は選考委員が見送りを確定できない

```gherkin
Given: 林の申請R-8には計画書がある
And: 受付担当の三浦は提出時点の会員資格を確認できない
And: 三浦はR-8の受付を保留した
When: 7月2日14時に選考委員の岸がR-8を評価し、見送りを示す
Then: R-8の見送りは確定しない
And: 三浦が会員資格の確認を担う
And: 受付は保留のままである
  NOTE: Rule: [採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#採否を決める)
    Reason: 受付が保留されており、R-8は審査待ちになっていない
```

## [BDD-RESEARCH-GRANT-SELECTION-007] 確定した採択と評価理由を同じ申請番号で説明に使える

```gherkin
Given: 林の申請R-8は審査待ちとなった
And: 2026年7月2日14時に選考委員の岸がR-8の採択を確定した
And: 2026年7月2日14時に選考委員の岸がR-8の理由を「調査の実現性を評価」と確定した
When: 事務局が林への説明のため、岸にR-8の採否と理由を確かめる
Then: 岸はR-8の採択と評価理由を一組で示せる
And: 事務局はこの組をR-8の説明に使える
```

## 照合・決定待ち

未決。採否確定後に結果と理由をどの経路・期限で申請者本人に届け、未着や中断時に誰が再確認を引き受けるかを、事務局と選考委員が決める。同じ申請番号で本人が結果を取得できる経路を設ければ未着時も確認できるが、現時点でその経路の提供は決まっていない。
