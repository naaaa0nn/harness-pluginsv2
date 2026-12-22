# 講座の予約の永続化

業務領域ID: `COURSE-RESERVATION`

申込者は、確定の時点に空席があれば一席を確保できる。
申込みが重なっても、成立した予約の件数は定員を超えない。

決まりは [講座予約の業務知識](../../../write-business-knowledge/assets/examples/capacity-limit.md) が持つ。

## 残す事実と時点

[定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始)で確認した開催回の定員と、成立した予約を残す。
この資料のコマンドは、受付中の開催回への申込を扱う。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `courses` | 現在状態 | 定員の確定と受付開始 |
| 業務 | `course_reservations` | 現在状態 | 受講を申し込む |

## 論理テーブル

### `courses`

一行は、確定定員を確認した一つの開催回である。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `course_id` | text | 不可 | PK | 開催回の識別子 |
| `capacity` | integer | 不可 |  | 定員の人数 |

### `course_reservations`

一行は、一席の成立した予約である。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `reservation_id` | text | 不可 | PK | 予約番号 |
| `course_id` | text | 不可 | FK | 開催回の識別子 |
| `attendee` | uuid | 不可 |  | 申込者の識別子 |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `courses` | `course_reservations` | 1対0以上 | 開催回ごとに成立した予約 |

開催回ごとに、成立した予約を0件以上持つ。

```mermaid
erDiagram
    courses ||--o{ course_reservations : "開催回ごとに成立した予約"
    courses {
        text course_id PK "開催回の識別子"
        integer capacity "定員の人数"
    }
    course_reservations {
        text reservation_id PK "予約番号"
        text course_id FK "開催回の識別子"
        uuid attendee "申込者の識別子"
    }
```

## 保存の保証

#### 業務制約: 成立済みの予約は定員以下

申込の成否は、対象回の確定定員と、その回で確定した予約の集合から決める。
空席照会の値が古くても、判定に使う事実は変わらない。

空席があれば一席を確定し、予約番号を返す。
満席なら満席を理由に拒み、開催回と予約の行を保つ。
[状態不変条件1　成立済みの予約は定員以下](../../../write-business-knowledge/assets/examples/capacity-limit.md#状態不変条件1成立済みの予約は定員以下)を、BDD-COURSE-RESERVATION-010〜BDD-COURSE-RESERVATION-012 で確かめる。

要求結果の確定と再送の扱いは、[講座の予約要求の再送の永続化](request-replay.md#保存の保証)が持つ。

### 操作が重なったとき

重なった申込の結果は、どれかの順に一つずつ確定した結果と同じにする。
確定していない予約は、ほかの申込の判定に使わない。

業務知識は受付の順を約束していないので、どちらの申込が先に確定するかは約束しない。

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
| --- | --- | --- |
| 同じ開催回の成立した予約 | 確定の時点の予約で判定し直す | BDD-COURSE-RESERVATION-011、BDD-COURSE-RESERVATION-012 |

判定し直すのは、定員以下であることが、今ある予約どうしの決まりだからである。

最後の一席に二人が申し込むと、先に確定した一人だけが成立する。

```mermaid
sequenceDiagram
    actor T as 田中
    actor S as 佐藤
    participant K as 開催回K-17の予約
    Note over K: 定員10人、成立した予約9件
    T->>K: 一席を申し込む
    S->>K: 一席を申し込む
    K-->>T: R-10として確定する
    K-->>S: 確定の時点で10件なので満席として拒む
    Note over K: 予約10件を保つ
```

図は田中が先に確定した進行である。
佐藤が先なら、成立する人と拒まれる人が入れ替わる。

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 主催者が示す確定定員 | 対象の開催回と受付中に有効な確定定員 | 範囲の外: [定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始) |

窓口担当者は、予約を確定する時点に有効な対象回の定員を使う。
確定定員を確認できない間は判定を保留し、予約も要求結果も確定しない（[保留時の保存状態](request-replay.md#bdd-reservation-replay-005-確定定員を照合できない間は予約も要求結果も確定しない)）。

## 照合・決定待ち

未決。
同時に届いた申込や、保留の後で送り直された申込のうち、最後の一席をどれに渡すかを申込者に約束するか。

業務知識は[判定する時点の値](../../../write-business-knowledge/assets/examples/capacity-limit.md#次の申込を成立させるか)で申込を判定すると定め、受付の順を定めていない。
推奨は、順を約束せず、先に確定した申込を成立させることである。
受付の早い順を約束するかは講座の主催者が決め、約束すると決まれば業務知識の「出来事の順序」に書く。

受付開始後の定員の訂正は、[業務連携の「照合・決定待ち」](../../../write-business-collaboration/assets/examples/composed-guarantees.md#照合決定待ち)で扱う。

## 物理設計への申し送り

- 新しい予約の確定と、判定に使った同じ開催回の確定定員と予約が、[操作が重なったとき](#操作が重なったとき)の表のとおりの結果になること
- 判定と確定が、開催回ごとに閉じること

## BDD

### [BDD-COURSE-RESERVATION-010] 空席があれば申込が成立する

```gherkin
Given: 2026年6月1日 10:01、K-17は受付中である
And: K-17の定員は10人である
And: K-17の予約9件が成立済みである
When: 田中（P-TANAKA）がK-17に一席を申し込む
Then: 田中の予約R-10が成立する
And: 田中にR-10を返す
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2 | K-17 | P-2 |
| R-3 | K-17 | P-3 |
| R-4 | K-17 | P-4 |
| R-5 | K-17 | P-5 |
| R-6 | K-17 | P-6 |
| R-7 | K-17 | P-7 |
| R-8 | K-17 | P-8 |
| R-9 | K-17 | P-9 |

**所与: 主催者が示す確定定員**

| 開催回 | 窓口担当者が確認できる事実 |
| --- | --- |
| K-17 | 受付中に有効な確定定員は10人 |

**After**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2 | K-17 | P-2 |
| R-3 | K-17 | P-3 |
| R-4 | K-17 | P-4 |
| R-5 | K-17 | P-5 |
| R-6 | K-17 | P-6 |
| R-7 | K-17 | P-7 |
| R-8 | K-17 | P-8 |
| R-9 | K-17 | P-9 |
| **R-10** | **K-17** | **P-TANAKA** |

### [BDD-COURSE-RESERVATION-011] 最後の一席では、先に確定した予約を含めて数え、後の申込を拒む

```gherkin
Given: 2026年6月1日 10:01、K-17は受付中である
And: K-17の定員は10人である
And: K-17の予約9件が成立済みである
And: 田中（P-TANAKA）と佐藤（P-SATO）の一席ずつの申込を受け付けた
And: 田中の申込が、R-10として先に確定した
When: 佐藤の申込を確定する
Then: 満席を理由に、佐藤の申込を拒む
And: 田中のR-10を含む10件の予約を保つ
NOTE: Rule: [状態不変条件1　成立済みの予約は定員以下](../../../write-business-knowledge/assets/examples/capacity-limit.md#状態不変条件1成立済みの予約は定員以下)
Reason: 田中の確定後に、K-17の予約が10件に達している
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2 | K-17 | P-2 |
| R-3 | K-17 | P-3 |
| R-4 | K-17 | P-4 |
| R-5 | K-17 | P-5 |
| R-6 | K-17 | P-6 |
| R-7 | K-17 | P-7 |
| R-8 | K-17 | P-8 |
| R-9 | K-17 | P-9 |
| R-10 | K-17 | P-TANAKA |

**所与: 主催者が示す確定定員**

| 開催回 | 窓口担当者が確認できる事実 |
| --- | --- |
| K-17 | 受付中に有効な確定定員は10人 |

**After**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2 | K-17 | P-2 |
| R-3 | K-17 | P-3 |
| R-4 | K-17 | P-4 |
| R-5 | K-17 | P-5 |
| R-6 | K-17 | P-6 |
| R-7 | K-17 | P-7 |
| R-8 | K-17 | P-8 |
| R-9 | K-17 | P-9 |
| R-10 | K-17 | P-TANAKA |

### [BDD-COURSE-RESERVATION-012] 空席が二席なら、先の確定の後も後の申込が成立する

```gherkin
Given: 2026年6月1日 10:01、K-17は受付中である
And: K-17の定員は10人である
And: K-17の予約8件が成立済みである
And: 田中（P-TANAKA）と佐藤（P-SATO）の一席ずつの申込を受け付けた
And: 田中の申込が、R-10として先に確定した
When: 佐藤の申込を確定する
Then: 佐藤の予約R-11が成立する
And: 佐藤にR-11を返す
And: 確定した予約は10件になる
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2 | K-17 | P-2 |
| R-3 | K-17 | P-3 |
| R-4 | K-17 | P-4 |
| R-5 | K-17 | P-5 |
| R-6 | K-17 | P-6 |
| R-7 | K-17 | P-7 |
| R-8 | K-17 | P-8 |
| R-10 | K-17 | P-TANAKA |

**所与: 主催者が示す確定定員**

| 開催回 | 窓口担当者が確認できる事実 |
| --- | --- |
| K-17 | 受付中に有効な確定定員は10人 |

**After**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2 | K-17 | P-2 |
| R-3 | K-17 | P-3 |
| R-4 | K-17 | P-4 |
| R-5 | K-17 | P-5 |
| R-6 | K-17 | P-6 |
| R-7 | K-17 | P-7 |
| R-8 | K-17 | P-8 |
| R-10 | K-17 | P-TANAKA |
| **R-11** | **K-17** | **P-SATO** |
