---
name: playbook
description: 業務とユーザー体験の約束をもとに、非機能要件、コンポーネント分割と連携、構成と費用を往復して決める。「要件から構成まで詰めて」と頼まれたときに使う。
---

# 業務とユーザー体験の約束から、実現方法と費用を決める

業務で必ず成り立たせること、利用者が待てる時間、残すデータと、既存の構成・運用・予算の制約を集める。資料が無ければ、コード、運用の記録、利用者の答えから集める。**探索（工程1）で案を比べて決める人と絞り、定式化（工程2から4）で、決まったことを確かめながら資料に書く。** 得られた費用と保証で、非機能要件と分割を再確認する。

## 進む条件

| 工程 | すること | 次へ進む条件 |
|---|---|---|
| 1 | [`explore-technical-design`](../explore-technical-design/SKILL.md) で今の構成と制約を調べ、パターンの比較の資料を作り、[`formulate-formal-verification`](../formulate-formal-verification/SKILL.md) と [`run-formal-verification`](../run-formal-verification/SKILL.md) でパターンを同じ失敗に当て、話し合って一つに絞る | 候補に残したすべてのパターンを同じ問いで形式検証したか、[省く決まり](../formulate-formal-verification/SKILL.md#検証を省けるのは決める人が失うものを引き受けた時だけである)に従って省いた。そのうえで、決める人が選んだか、答えを待つ問いと、仮に進めるパターンを示した |
| 2 | [`formulate-non-functional-requirements`](../formulate-non-functional-requirements/SKILL.md) で非機能要件を置く | 工程4で構成の候補を比べるのに要る目標値がそろった。試算用の値には仮定と見直す条件がある |
| 3 | [`formulate-software-architecture`](../formulate-software-architecture/SKILL.md) で分割、連携、仕組みを書き、工程1と同じ二つの skill で、決まった設計の壊れ方を形式検証する | 「要件を満たす仕組み」の表に対象の要件をすべて挙げ、満たす仕組みか、満たせない理由を示した。すべての `FAIL-<番号>` を検証するかしないかに分け、検証するものは反例が残っておらず、省くものは引き受けた人と失うものを記録した。構成に求める保証が明らかになった |
| 4 | [`formulate-cloud-architecture`](../formulate-cloud-architecture/SKILL.md) で構成と費用を書く | `REQ-<番号>` ごとに、保証が得られるか、費用が制約内かを示した。既存の配置を使う場合も、その環境で確かめた |

**工程1で何を守り、何を失ってよいかが決まるか変わったら、まだ当てていない故障や重なりから、決めたとおりにすると受け入れにくい結果になる一件を探す。** 見つかれば、だれがどの負担を、いつまで負うかを技術の言葉を使わずに示し、決める人に[受け入れにくい一件で確かめる](../../internal/decisions-and-mismatches/SKILL.md#決めたことは受け入れにくい一件で確かめる)。AI の推奨は、答えと理由を聞き終えるまで見せない。

## 要件を満たせなければ、候補を比べ直す

要件を満たせない具体例、得られない保証、予算超過が見つかったら、設計が足したものが原因かを確かめる。そうなら工程1に戻り、別の分割と構成、その費用を試す。非機能要件の値を決め直す答えが返ったら、工程2にも戻る。原因の見分け方は [`design-decisions`](../../internal/design-decisions/SKILL.md)、未決は[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)、満たせない要件は[満たせない要件の返し方](../../internal/decisions-and-mismatches/references/return-mismatches.md#満たせないと言えるのはどの案でも満たせないときである)に従う。

```mermaid
flowchart TB
    S1["1 調べて、案を比べて絞る"] --> S2["2 非機能要件"]
    S2 --> S3["3 分割と、要件を満たす仕組み"]
    S3 --> S4["4 構成と費用"]
    S4 -->|"終える条件がそろった"| E["技術設計を終える"]
    S3 & S4 -->|"要件を満たせない"| S1
    S1 -->|"別案でも満たせないか、<br/>設計が原因でない"| F["具体例を返し、判断を待つ"]
    F -->|"答えを受け取った"| S1
    F -->|"非機能要件の値が変わる"| S2
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    classDef warning fill:#2b2410,stroke:#facc15,color:#f2f2f2,stroke-width:2px
    classDef done fill:#153126,stroke:#85cfa6,color:#f2f2f2,stroke-width:2px
    class S1,S2,S3,S4 normal
    class F warning
    class E done
```

## 終える条件

「要件を満たす仕組み」の各行について、故障や負荷が起きた場合を机上で確かめ、構成に求める保証と費用の答えを反映する。起きやすく、起きたときの損失が大きい失敗から調べ、調べなかった所には理由を一行残す。満たせない行には、その要件を決めた人が引き受けた損失も書く。

動かすまで分からない値は、決め直す条件を添えて仮置きのまま終えてよい。使うクラウドが決まっていなければ、工程3までの結果を返す。採否を変える要照合か未決が残る間は、その結論を保留する。

パターンの比較の資料、決まった設計の資料、満たせない要件と残る損失、決めた人へ返した具体例、要照合、要観測、未決と見直す条件を返す。
