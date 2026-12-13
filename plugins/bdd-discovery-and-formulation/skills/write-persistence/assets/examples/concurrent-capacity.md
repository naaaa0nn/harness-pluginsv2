# 講座の予約の永続化

申込者は判定時に空席があれば一席を確保できる。同じ講座に申込みが重なった場合も、成立した予約の件数は定員を超えない。[講座予約の業務知識](../../../write-business-knowledge/assets/examples/concurrent-reservation.md)

## 残す事実と時点

開催回の受付状態と定員、確定済みの予約一件ずつを残す。成立済み予約だけを残席の根拠にする。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `courses` | 現在状態 | 開催回の空席区分 |
| 業務 | `course_reservations` | 現在状態 | 受講を申し込む |

## 論理テーブル

### `courses`

一行は一つの開催回を表す。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `course_id` | 識別子 | PK | 開催回の識別子 |
| `capacity` | 人数 |  | 定員 |
| `sales_status` | 文字列 |  | 受付状態 |

### `course_reservations`

一行は一席の成立済み予約を表す。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `reservation_id` | 識別子 | PK | 予約番号 |
| `course_id` | 識別子 | FK | 開催回の識別子 |
| `attendee` | 文字列 |  | 申込者 |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `courses` | `course_reservations` | 1対0以上 | 開催回ごとに成立した予約 |

## 保存の保証

#### 業務制約: 成立済みの予約は定員以下

申込時は対象の開催回とそこに属する成立済み予約の集合を読む。競合で先に確定した予約も含む根拠で判定し、空席があれば予約を確定して予約番号を返す。満席なら理由を返す。判定から確定までの間に同じ開催回の予約が増えれば、新しい集合で判定し直す。[状態不変条件1　成立済みの予約は定員以下](../../../write-business-knowledge/assets/examples/concurrent-reservation.md)

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/concurrent-reservation.md) | BDD-CDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/concurrent-reservation.md) | BDD-CDM-002 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

同じ開催回の予約集合、定員、受付状態の変化と予約の確定を整合させる。異なる開催回の予約を同じ確定範囲に含める根拠はない。

## BDD

### [BDD-CDM-001] 最後の一席では二人のうち一人だけが成立する

```gherkin
Given: 2026年6月1日 10:00、受付中のK-17は定員10人で予約9件が成立済みである。
When: 田中と佐藤の一席ずつの申込が同時に届き、田中の予約が先に確定する。
Then: 田中にR-10を返し、確定済み予約が10件に達したため佐藤の申込は満席として拒む。
NOTE: Rule: 成立済みの予約は定員以下
Reason: 田中の確定後には空席がない。題材の合意はどちらを先にするかを指定しない。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity | sales_status |
| --- | --- | --- |
| K-17 | 10 | 受付中 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | 既存申込者1 |
| R-2 | K-17 | 既存申込者2 |
| R-3 | K-17 | 既存申込者3 |
| R-4 | K-17 | 既存申込者4 |
| R-5 | K-17 | 既存申込者5 |
| R-6 | K-17 | 既存申込者6 |
| R-7 | K-17 | 既存申込者7 |
| R-8 | K-17 | 既存申込者8 |
| R-9 | K-17 | 既存申込者9 |

**After**

**`courses`**

| course_id | capacity | sales_status |
| --- | --- | --- |
| K-17 | 10 | 受付中 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | 既存申込者1 |
| R-2 | K-17 | 既存申込者2 |
| R-3 | K-17 | 既存申込者3 |
| R-4 | K-17 | 既存申込者4 |
| R-5 | K-17 | 既存申込者5 |
| R-6 | K-17 | 既存申込者6 |
| R-7 | K-17 | 既存申込者7 |
| R-8 | K-17 | 既存申込者8 |
| R-9 | K-17 | 既存申込者9 |
| **R-10** | **K-17** | **田中** |

### [BDD-CDM-002] 空席が二席なら両方が成立する

```gherkin
Given: 2026年6月1日 10:00、受付中のK-17は定員10人で予約8件が成立済みである。
When: 田中と佐藤の一席ずつの申込が同時に届き、田中の予約が先に確定する。
Then: 田中はR-10、佐藤はR-11を受け取る。確定済みの予約は10件になる。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity | sales_status |
| --- | --- | --- |
| K-17 | 10 | 受付中 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | 既存申込者1 |
| R-2 | K-17 | 既存申込者2 |
| R-3 | K-17 | 既存申込者3 |
| R-4 | K-17 | 既存申込者4 |
| R-5 | K-17 | 既存申込者5 |
| R-6 | K-17 | 既存申込者6 |
| R-7 | K-17 | 既存申込者7 |
| R-8 | K-17 | 既存申込者8 |

**After**

**`courses`**

| course_id | capacity | sales_status |
| --- | --- | --- |
| K-17 | 10 | 受付中 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | 既存申込者1 |
| R-2 | K-17 | 既存申込者2 |
| R-3 | K-17 | 既存申込者3 |
| R-4 | K-17 | 既存申込者4 |
| R-5 | K-17 | 既存申込者5 |
| R-6 | K-17 | 既存申込者6 |
| R-7 | K-17 | 既存申込者7 |
| R-8 | K-17 | 既存申込者8 |
| **R-10** | **K-17** | **田中** |
| **R-11** | **K-17** | **佐藤** |
