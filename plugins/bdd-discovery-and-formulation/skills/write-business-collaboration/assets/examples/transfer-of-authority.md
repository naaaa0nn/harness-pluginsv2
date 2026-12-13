# 応募受付から研究助成の審査へ案件を渡す約束

## 守る結果

申請者は、自分の申請が応募条件で拒まれたか、審査で見送られたかを区別できる。審査の結論で受付の判定まで置き換えると、申請者はどの判断について説明を求めればよいか分からなくなる。

## 責任の境界

事務局の受付担当者は、提出時点の会員資格と計画書の有無に基づき、申請を審査に回すかを決める。選考委員は、審査に回った申請の採否と評価理由を決める。[申請を審査に回す](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md#申請を審査に回す)、[BDD-BK-002](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md)、[BDD-BK-004](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md)

## 約束

### 審査に渡す条件と採否の権限

受付担当者が同じ申請を審査待ちにした時点から、選考委員がその採否を判断できる。受付担当者は受付の結果を、選考委員は採否と評価理由をそれぞれ説明する。会員資格を確認できず受付が保留されている間は、受付担当者が確認を担う。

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

## [BDD-BC-001] 審査待ちになった申請は選考委員が見送れる

```gherkin
Given: 林の申請R-8には計画書があり、受付担当の三浦は提出時点の会員資格を確認してR-8を審査待ちにした
When: 7月2日14時に選考委員の岸がR-8を評価し、見送りを示す
Then: R-8の見送りが確定し、岸は評価理由を説明できる。三浦が審査に回した受付結果は保たれる
```

## [BDD-BC-002] 受付保留中の申請は選考委員が見送りを確定できない

```gherkin
Given: 林の申請R-8には計画書がある。受付担当の三浦は提出時点の会員資格を確認できず、R-8の受付を保留した
When: 7月2日14時に選考委員の岸がR-8を評価し、見送りを示す
Then: R-8の見送りは確定しない。三浦が会員資格の確認を担い、受付は保留のままである
  NOTE: Rule: 審査に渡す条件と採否の権限
    Reason: 受付が保留されており、R-8は審査待ちになっていない
```

## 照合・決定待ち

該当なし。審査待ちにする条件と、受付保留中の確認を担う役割が定まっている。
