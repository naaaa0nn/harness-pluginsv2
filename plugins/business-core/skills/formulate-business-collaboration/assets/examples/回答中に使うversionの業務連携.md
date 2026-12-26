# フォーム定義が更新されても開始時の version で回答を続ける取り決め

業務連携ID: `FORM-VERSION-IN-USE`

## 満たす結果

申込者は、回答を始めたときに提示された設問の並びと分岐で最後まで回答できる。途中で新しい version に切り替えると、すでに選んだ答えの分岐先が変わりうる。

## またぐ業務領域

フォーム定義と、申込の間の取り決めである。

フォーム定義の業務は、管理者が保存した原稿から version を成立させ、成立済みの version の内容を保つ。申込の業務は、回答を始めた version を特定し、その回答が終わるまでその version を使う。[フォーム定義を保存する](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md#変更--誰が値をどう変えられるか)、[BDD-APPLICATION-FORM-DEFINITION-001](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md)

## 取り決め

### 回答中に使う version

**回答の途中で新しい version が成立したとき、再開した回答はどの分岐へ進むか？**

```mermaid
sequenceDiagram
    actor L as 林
    participant E as 申込の業務
    participant F as フォーム定義の業務
    L->>E: 10時にANS-7の回答を始める
    F-->>E: F-1の version 2 の設問と分岐
    L->>E: 設問1に答えて中断する
    Note over F: 12時に version 3 が成立する
    L->>E: 13時にANS-7を再開し、設問2で「はい」と答える
    E-->>L: version 2 の設問3
    Note over L,E: 開始時の version を使う（BDD-FORM-VERSION-IN-USE-001）
    opt 別の回答を新しい version で始める
        F-->>E: F-1の version 3 の設問と分岐
        L->>E: 設問2で「はい」と答える
        E-->>L: version 3 の設問4
        Note over L,E: BDD-FORM-VERSION-IN-USE-002
    end
```

申込の業務は、回答開始時に選んだ version の設問と分岐を、以後の回答にも用いる。フォーム定義の業務は開始時に渡した version の内容を保つ。申込の業務は中断後も同じ回答の開始時の version と続きの設問を確認できる場合、その version と設問を使う。回答を開始した version の分岐先と、別の version で同じ番号の設問は区別する。

## 狭間で決めること

- **前提の覆り**：回答を始めた後に新しい version が成立しても、開始時の version を最後まで使う。[回答中に使う version](#回答中に使う-version)

残りは該当なし。申込は成立済みの version を受け取るだけで、フォーム定義の確定を変えない。

## またいで満たす不変条件

### 絶対に許さない組み合わせ

該当なし。新しい version の成立と、前の version での回答は両立する。

### 途中を含めた保存と収束

該当なし。またいで数える量が無い。

## [BDD-FORM-VERSION-IN-USE-001] 更新前から回答していれば、更新前の分岐を使う

```gherkin
Given: 6月1日10時に林はF-1の version 2 で回答ANS-7を始めた
And: 林は設問1に回答して次が設問2だと確認した時点で中断した
And: version 2 では設問2の「はい」は設問3へ進む
And: 12時に成立した version 3 では設問2の「はい」は設問4へ進む
And: 13時の再開時にANS-7の開始時の version を確認できている
And: 13時の再開時にANS-7の次の設問を確認できている
When: 林が再開したANS-7の設問2で「はい」と答える
Then: 林は version 2 の設問3へ進める
And: ANS-7の開始時の version は version 2 のままである
```

## [BDD-FORM-VERSION-IN-USE-002] 新しい version で回答を始めた場合は新しい version の分岐を使う

```gherkin
Given: F-1の version 2 では設問2の「はい」は設問3へ進む
And: 6月1日に成立した新しい version では設問2の「はい」は設問4へ進む
And: 林は別の回答を新しい version で始めた
And: 林はいま設問2を見ている
When: 新しい version の成立後に林が設問2で「はい」と答える
Then: 林は新しい version の設問4へ進める
And: 回答に使う version は新しい version のままである
```

## 照合・決定待ち

未決。新しい version が成立した後、いつその version で新規回答を開始できるかをフォーム管理者と申込の担当者が決める。成立済みの version の保存と、回答開始に使う version の切り替えは、回答中の version を保つ取り決めからは決まらない。

未決。回答番号だけで開始時のフォーム番号・version 番号と次の設問を復元する取り決めは、申込の担当者が決める。たとえば `ANS-7` の開始時にその対応を残す案なら、中断前の位置から続けられる。開始時の version を復元できない既存の回答に再開を認める条件も同じ担当者が決める。
