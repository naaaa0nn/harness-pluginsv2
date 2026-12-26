# 申込フォームの定義の永続化

業務領域ID: `APPLICATION-FORM-DEFINITION`

フォーム管理者が原稿を保存するたびに、新しい version が成立する。
進行中の回答が使っている version の設問と分岐は保たれる。

決まりは [フォーム定義の業務知識](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md) が持つ。

## 残す事実と時点

設問の並び、選択肢、分岐先を、version の内容として残す。
この資料が残すのは、各 version の内容である。
回答番号と、回答を始めたときの version の関係は、申込の担当者が扱う。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `form_versions` | 現在状態 | フォーム定義の扱う項目 |

## 論理テーブル

### `form_versions`

一行は、フォーム番号と version 番号の組に対して成立した原稿である。
内容は、設問の順序、番号、選択肢、分岐を持つ。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `form_id` | text | 不可 | PK | フォーム番号 |
| `version` | integer | 不可 | PK | version 番号 |
| `definition` | jsonb | 不可 |  | 設問と分岐を持つ確定した原稿 |

成立した version 一つを、一つのテーブルの一行で持つ。

```mermaid
erDiagram
    form_versions {
        text form_id PK "NOT NULL。フォーム番号"
        integer version PK "NOT NULL。version 番号"
        jsonb definition "NOT NULL。設問と分岐を持つ確定した原稿"
    }
```

## 保存の保証

保存の要求は、管理者の割り当てと原稿で、次の制約を判定する。
違反があれば、判定できた違反をまとめて理由として返し、行を保つ。
成立すれば、version 番号と原稿の全内容を一緒に確定し、フォーム番号と version 番号を返す（BDD-APPLICATION-FORM-DEFINITION-009）。

次の条件と順序は、下の四つの制約に共通する。四つとも、一つの原稿の中の関係だからである。

**満たすべき条件**

- 確定の時点でも成り立つこと：判定した原稿と、確定する原稿の全内容が同じであること。割り当てる version 番号が、同じフォームで使われていないこと。
- 一緒に確定すること：version 番号と、原稿の全内容。
- 届く経路：version を足す経路のすべて。確定した version の原稿を書き換える経路は持たない。
- 拒まないこと：重なった保存の両方。後の保存は、使われていない番号で成立する。

**破れる順序**

二つの保存が同じ番号を根拠に確定すると、後の保存が先の原稿を上書きする。
先に返した番号が、違う内容を指すようになる。

```mermaid
sequenceDiagram
    participant A as 佐藤の保存
    participant B as 山田の保存
    participant F as フォームF-1の version
    Note over F: version 2 まで成立している
    F-->>A: version 3 は使われていない
    F-->>B: version 3 は使われていない
    A->>F: 佐藤の原稿を version 3 として確定する
    B->>F: 山田の原稿を version 3 として確定する
    Note over F: 佐藤の原稿が失われ、version 3 は山田の原稿を指す
    Note over A,F: 条件を満たすときの結果は BDD-APPLICATION-FORM-DEFINITION-012
```

重ならなくても、次の順序で破れる。

- 原稿を判定した後、確定する前に分岐先の設問が消える。判定は通っているのに、分岐先の無い version が成立する。
- 確定した version の設問を書き換える。その version で回答している人が、途中で最後まで進めなくなる。

#### 業務制約: 設問番号は version の中で一意

満たす結果：[結果1　成立した version では、どの回答からも最後まで進める](../../../formulate-business-purpose/assets/examples/定義の整合性の業務の目的.md#結果1成立した-version-ではどの回答からも最後まで進める)

原稿の中に同じ設問番号が複数あれば、保存を拒む。
[状態不変条件1](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md#状態不変条件1設問番号は-version-の中で一意)を指す。

#### 業務制約: 選択肢は選択式の設問ごとに二つ以上

満たす結果：[結果1　成立した version では、どの回答からも最後まで進める](../../../formulate-business-purpose/assets/examples/定義の整合性の業務の目的.md#結果1成立した-version-ではどの回答からも最後まで進める)

選択肢が二つに満たない選択式の設問があれば、保存を拒む。
[扱う項目](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md#扱う項目--何の値を置き換えるか)を指す。

#### 業務制約: 分岐先は同じ version の設問である

満たす結果：[結果1　成立した version では、どの回答からも最後まで進める](../../../formulate-business-purpose/assets/examples/定義の整合性の業務の目的.md#結果1成立した-version-ではどの回答からも最後まで進める)

設問番号が一意なら、分岐先が原稿の中にあるかを判定する。
別の version の設問では補えない。拒む場面は[BDD-APPLICATION-FORM-DEFINITION-003](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md)が示し、この資料は書かない。
[状態不変条件2](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md#状態不変条件2分岐先は同じ-version-の設問である)を指す。

#### 業務制約: 分岐先は後ろの設問である

満たす結果：[結果1　成立した version では、どの回答からも最後まで進める](../../../formulate-business-purpose/assets/examples/定義の整合性の業務の目的.md#結果1成立した-version-ではどの回答からも最後まで進める)

原稿の中で分岐先を特定できたら、その設問が分岐元より後ろにあるかを判定する。拒む場面は[BDD-APPLICATION-FORM-DEFINITION-002](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md)が示し、この資料は書かない。
[状態不変条件3](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md#状態不変条件3分岐先は後ろの設問である)を指す。

### 操作が重なったとき

満たす結果：[結果2　成立した version の設問と分岐は、後から変わらない](../../../formulate-business-purpose/assets/examples/定義の整合性の業務の目的.md#結果2成立した-version-の設問と分岐は後から変わらない)

保存が重なっても、業務の決まりはすべて成り立つ。
成立した version だけで判定する。

業務知識は保存の順を保証していないので、どちらの保存が先に確定するかは保証しない。

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
| --- | --- | --- |
| 同じフォームで使われていない version 番号 | 確定の時点で使われていない番号を割り当て直す | BDD-APPLICATION-FORM-DEFINITION-012 |

後の保存も成立させるのは、どちらの version も残り、失われる内容が無いからである。
同じフォーム番号と version 番号で、別々の内容は成立しない。

### 所与の読み取り元

満たす結果：[結果3　成立した version は、そのフォームに責任を持つ人が出した原稿から生まれる](../../../formulate-business-purpose/assets/examples/定義の整合性の業務の目的.md#結果3成立した-version-はそのフォームに責任を持つ人が出した原稿から生まれる)

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| フォーム管理者の割り当て | 原稿を提出した人が保存要求時点に当該フォームの管理者か | 範囲の外: [ほかの業務に委ねること](../../../formulate-business-purpose/assets/examples/定義の整合性の業務の目的.md#ほかの業務に委ねること) |

確定には、その要求の時点に効力があった割り当てを確かめられる必要がある。
確かめられなければ、保存を拒む。

## 照合・決定待ち

未決。
新しい version の番号の付け方は、[フォーム定義の業務知識](../../../formulate-business-knowledge/assets/examples/定義の整合性の業務知識.md#新しい-version-の番号)で決める。
BDD-APPLICATION-FORM-DEFINITION-009 と BDD-APPLICATION-FORM-DEFINITION-012 は、割り当ての結果として未使用の番号を与える。

未決。
回答番号と、開始した version・次の設問の関係を確定する経路は、[申込の業務連携](../../../formulate-business-collaboration/assets/examples/回答中に使うversionの業務連携.md#照合決定待ち)に従う。
フォーム定義の保存だけでは、`ANS-7` の再開位置は分からない。

## BDD

### [BDD-APPLICATION-FORM-DEFINITION-009] 有効な原稿を保存すると別の version が成立する

```gherkin
Given: 佐藤はF-1の管理者である
And: F-1は2026年6月1日に version 2 が成立済みである
And: 原稿は設問1、2、3、4がこの順である
And: 原稿の各設問は「はい」と「いいえ」を持つ
And: 設問2の「はい」だけが設問4を指す
And: 今回の新しい version には未使用の番号3が割り当てられる
When: 6月1日12時に佐藤が原稿の保存を求める
Then: version 3 が全文とともに確定する
And: F-1の version 3 を返す
And: version 2 の内容は保たれる
```

#### データの状態

**Before**

**所与: フォーム管理者の割り当て**

| フォーム番号 | 管理者 | 照合時点 |
| --- | --- | --- |
| F-1 | 佐藤 | 2026年6月1日 12:00 |

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |

**After**

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |
| **F-1** | **3** | **設問1→設問2→設問3→設問4（各 はい・いいえ）。設問2の「はい」は設問4へ** |

### [BDD-APPLICATION-FORM-DEFINITION-012] 同じフォームの保存が重なっても、それぞれ別の version として成立する

```gherkin
Given: 2026年6月1日、佐藤と山田はF-1の管理者である
And: F-1は version 2 が成立済みである
And: 佐藤と山田の原稿の保存を受け付けた
And: 佐藤の原稿が、6月1日 12:00に version 3 として先に確定した
And: 山田の原稿は設問1、2、3がこの順で、各設問は「はい」と「いいえ」を持ち、分岐を持たない
And: 今回の新しい version には、未使用の番号4が割り当てられる
When: 山田の原稿を確定する
Then: version 4 が全文とともに確定する
And: F-1の version 4 を返す
And: version 2 と3の内容は保たれる
```

#### データの状態

**Before**

**所与: フォーム管理者の割り当て**

| フォーム番号 | 管理者 | 照合時点 |
| --- | --- | --- |
| F-1 | 山田 | 2026年6月1日 12:00 |

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |
| F-1 | 3 | 設問1→設問2→設問3→設問4（各 はい・いいえ）。設問2の「はい」は設問4へ |

**After**

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |
| F-1 | 3 | 設問1→設問2→設問3→設問4（各 はい・いいえ）。設問2の「はい」は設問4へ |
| **F-1** | **4** | **設問1→設問2→設問3（各 はい・いいえ）。分岐なし** |
