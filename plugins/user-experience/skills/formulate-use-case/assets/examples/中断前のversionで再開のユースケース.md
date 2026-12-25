# 回答を始めた version で申込フォームの続きを答える

業務領域ID: `APPLICATION-FORM-DEFINITION`

## 目的と達成条件

申込者は、途中で手を止めても、回答を始めた version の設問に沿って最後まで答える。フォームと、回答中の version、次に答える設問が確認できれば続きを始められる。同じ回答の続きとして、開始時の version の最後の設問に答えて終了を確かめたときに目的を果たす。

## 判断に使うこと

| 決めること | 知ること | いつの時点の答えか | どの確定まで含むか |
|---|---|---|---|
| どの設問から続けるか | 開始時の version の設問と分岐、次に答える設問 | 再開する時点 | 開始時の version の成立と、最後に答えた設問。後から成立した version は要らない |

## やりとり

中断の間に新しい version が成立しても、申込者には、答え始めた version の設問が続けて示される。

```mermaid
sequenceDiagram
    actor H as 申込者
    participant F as 申込フォームF-1
    H->>F: version 2の設問1に答える
    F-->>H: 次は設問2
    Note over H,F: 申込者が中断している間に、version 3が成立する
    H->>F: 回答ANS-7を再開する
    F-->>H: version 2の設問2
    Note over H,F: BDD-APPLICATION-FORM-DEFINITION-006
    H->>F: 設問2に「はい」と答える
    F-->>H: version 2の設問3
    Note over H,F: BDD-APPLICATION-FORM-DEFINITION-008
    H->>F: 最後の設問3に答える
    F-->>H: version 2で最後まで回答した
    Note over H,F: BDD-APPLICATION-FORM-DEFINITION-007
```

## 場面

回答中の version と次の設問を確認できる場面では、フォーム定義が更新されても同じ回答を続けられる。「BDD-APPLICATION-FORM-DEFINITION-004」（業務連携の見本〈回答中に使う version〉）

### [BDD-APPLICATION-FORM-DEFINITION-006] 新しい version が成立しても開始時の version の次の設問から続ける

```gherkin
Given: 6月1日10時に林はF-1の version 2 で回答ANS-7を始めた
And: 林は設問1に回答して次が設問2だと確認した時点で中断した
And: 12時に version 3 が成立した
And: 設問2の「はい」の行き先は version 2 では設問3である
And: 設問2の「はい」の行き先は version 3 では設問4である
And: ANS-7の開始時の version は確認できる
And: ANS-7の次の設問は確認できる
When: 13時に林がANS-7を再開する
Then: 林は version 2 の設問2から再開する
```

### [BDD-APPLICATION-FORM-DEFINITION-007] 開始時の version の最後の設問で回答を終える

```gherkin
Given: 6月1日13時に林がF-1の version 2 で回答ANS-7を続けている
And: ANS-7は最後の設問3に到達している
And: 設問3には次の設問に進む指定が無い
And: 設問3には後続の設問が無い
When: 林が設問3に回答する
Then: 林は version 2 で最後まで回答したと確認できる
```

### [BDD-APPLICATION-FORM-DEFINITION-008] 開始時の version の行き先に沿って次の設問に進む

```gherkin
Given: 6月1日13時に林がF-1の version 2 で回答ANS-7を設問2から再開している
And: 12時に version 3 が成立している
And: 設問2の「はい」の行き先は version 2 では設問3である
And: 設問2の「はい」の行き先は version 3 では設問4である
When: 林が設問2で「はい」と答える
Then: 林は version 2 の設問3に進む
```

## 未達と回復

回答を始めた version と次の設問を確認できる間は、その設問から同じ回答を続けられる。始めた version か次の設問が分からない場合、申込者は続きの位置を判断できない。

## 照合・決定待ち

未決。回答番号だけで開始時の version や続きの位置を復元できるか、復元できない回答をどう扱うかは、申込の担当者が決める。「業務連携の照合・決定待ち」（業務連携の見本〈回答中に使う version〉）
