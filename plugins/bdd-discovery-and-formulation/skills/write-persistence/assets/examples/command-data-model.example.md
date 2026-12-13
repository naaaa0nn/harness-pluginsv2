# 図書館の貸出の永続化

窓口の職員が、どの本を誰に貸し、いつ延滞し、いつ返却されたかを説明できるようにする。返却期限は、利用者がいつまでに返すと約束したかを確かめられるよう、貸した時点の値を残す。[貸出の業務知識](../../../write-business-knowledge/assets/examples/business-knowledge.example.md)

<!-- 保存規約: 基底イベント -->

## 残す事実と時点

本を貸すたびに、利用者、本、そのときに決めた返却期限を一行に記録する。その後に貸出期間の決まりが変わっても、窓口の職員はその貸出の記録に残る期限を使って問い合わせに答えられる。

窓口の職員は、過去のある時点で貸出がどの状態にあったかを、その時点までに起きた出来事から説明できる。出来事が起きた時刻は日本時間で記録し、同じ貸出の中で起きた順に番号を付ける。たとえば期限の日に返った本と翌日に返った本は、返却後にはどちらも返却済みである。貸したときの返却期限と、実際に返却を受けた日を照らし合わせれば、どちらが期限内だったかが分かる。

```mermaid
flowchart TD
    accTitle: 貸出時の約束と出来事の順番から返却時の経過を説明する
    A["貸出時に決めた返却期限を残す"]
    B["貸出・延滞・返却の出来事を残す"]
    A --> C["期限内の返却かを説明する"]
    B -->|起きた時点と貸出内の順番| C
```

| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|---|
| リソース系 | 業務 | `loans` | 現在状態 | 貸出時に確定した返却期限 |
| イベント系 | 業務 | `loan_base_events` | イベント列 | 貸出・延滞・返却の経過 |

```mermaid
stateDiagram-v2
    accTitle: 貸出の出来事から状態を導く
    state "貸出中" as Active
    state "延滞" as Overdue
    state "返却済み" as Returned
    [*] --> Active: lent
    Active --> Overdue: marked_overdue・期限の翌日に未返却
    Active --> Returned: returned・期限内の返却
    Overdue --> Returned: returned・延滞後の返却
```

## 論理テーブル

![一件の貸出に、その貸出で起きた出来事が一件以上つながる。貸出は返却期限を持ち、状態の列は持たない](.assets/library-loan-er.drawio.svg)

### `loans`（貸出）

一行は一回の貸出を表す。同じ本を返却後にもう一度貸した場合は、別の `loan_id` を持つ貸出として残す。

| 列 | 型 | キー | 意味 |
|---|---|---|---|
| `loan_id` | id | PK | 貸出 |
| `user_number` | text | | 借りた利用者 |
| `book_number` | text | | 借りた本 |
| `due_on` | date | | 貸した時点で定めた返却期限 |

### `loan_base_events`（貸出で起きた出来事）

一行は、本を貸した、期限を過ぎて延滞になった、返却を受けた、のいずれか一回の出来事を表す。`loan_id` はどの貸出の出来事かを示す。`occurred_at` はその出来事が起きた時刻、`version` はその貸出の中で何番目に起きたかを示す。貸出ごとに `version` を1から順に付け、`loan_id` と `version` の組は一意とする。

| 列 | 型 | キー | 意味 |
|---|---|---|---|
| `event_id` | id | PK | 出来事 |
| `loan_id` | id | FK | 貸出 |
| `event_type` | text | | 貸出 `lent`、延滞 `marked_overdue`、返却 `returned` |
| `version` | integer | | 貸出内での順番 |
| `occurred_at` | datetime | | 出来事の時点 |

| 関係元 | 関係先 | 多重度 | 意味 |
|---|---|---|---|
| `loans` | `loan_base_events` | 1対1以上 | 貸出で起きたこと |

## 保存の保証

窓口の職員が本を貸したときは、利用者と本と返却期限を持つ `loans` の一行と、貸した時刻を持つ `loan_base_events` の `lent` の一行を一緒に残す。職員は、二行を同じ `loan_id` でたどることで、誰に何をいつ貸し、いつまでに返すことになったかを説明できる（BDD-101）。

窓口の職員が返却期限の日に返却を受けたときは、その貸出の `returned` を残す（BDD-103）。返却期限の翌日を迎えたときは、まだ返却を受けていない貸出だけに `marked_overdue` を残す（BDD-104）。期限内に返却を受けた貸出は、翌日になっても延滞した事実がないため、延滞の行は増えない。

#### 業務制約: 一冊の未返却貸出は一件まで

同じ `book_number` を持つ貸出について、貸出ごとに同じ `loan_id` の `returned` があるかを確かめ、未返却の貸出は一件までとする。同じ本を貸す操作が並行しても、その本の貸出と出来事をもとに判定する。先に確定した貸出が未返却なら、後の貸出を断り、貸出と `lent` のどちらの行も増やさない（BDD-102）。[状態不変条件1　一冊の未返却貸出は一件まで](../../../write-business-knowledge/assets/examples/business-knowledge.example.md#状態不変条件1一冊の未返却貸出は一件まで)

## 根拠とBDDの対応

| 業務知識のBDD | この資料のBDD |
|---|---|
| 業務シナリオ1 | BDD-103 |
| 業務シナリオ2 | BDD-104 |
| 業務シナリオ3 | BDD-102 |

BDD-101 は業務知識の行い「本を貸す」に基づく。

## 未決

貸出と出来事の記録をいつまで残すかは、図書館との合意を確認できていない。記録を残す期間によって、窓口の職員がどこまでさかのぼって貸出の経過を説明できるかが決まるため、図書館に確認する。

## 物理設計への申し送り

同じ本への貸出要求が並行すると、両方が未返却の貸出はないと判断する可能性がある。要求が重なっても、確定時に同じ本の未返却の貸出が一件までに収まることを保証する方法を、物理設計で決める。

## BDD

### [BDD-101] 新しい貸出と、貸した事実が一緒に残る

```gherkin
Given: 本 B-1001 は貸出前で、利用者 U-0001 は貸出を受けられる
When: 窓口の職員が2026年10月1日に利用者 U-0001 に本 B-1001 を貸す
Then: 返却期限が2026年10月15日の貸出と、本を貸した事実が残る
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| （行なし） | | | |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| （行なし） | | | | |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| **L-001** | **U-0001** | **B-1001** | **2026年10月15日** |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| **E-001** | **L-001** | **lent** | **1** | **2026年10月1日 10:00** |

### [BDD-102] 同じ本の貸出を断ると、新しい貸出が残らない

```gherkin
Given: 利用者 U-0001 の本 B-1001 の貸出は延滞である
When: 窓口の職員が利用者 U-0002 に本 B-1001 を貸そうとする
Then: 本を貸せず、利用者 U-0001 の貸出とその経過だけが残る
  NOTE: Rule: 一冊の未返却貸出は一件まで
    Reason: 本 B-1001 は利用者 U-0001 からまだ返っていない
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-001 | U-0001 | B-1001 | 2026年10月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-001 | L-001 | lent | 1 | 2026年10月1日 10:00 |
| E-002 | L-001 | marked_overdue | 2 | 2026年10月16日 00:00 |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-001 | U-0001 | B-1001 | 2026年10月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-001 | L-001 | lent | 1 | 2026年10月1日 10:00 |
| E-002 | L-001 | marked_overdue | 2 | 2026年10月16日 00:00 |

### [BDD-103] 返却期限の日にも返却の出来事を残す

```gherkin
Given: 利用者 U-0001 の本 B-1001 は未返却で、返却期限は2026年10月15日である
When: 窓口の職員が2026年10月15日に本 B-1001 の返却を受ける
Then: 本 B-1001 は返却済みになり、返却日は2026年10月15日になる
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-001 | U-0001 | B-1001 | 2026年10月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-001 | L-001 | lent | 1 | 2026年10月1日 10:00 |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-001 | U-0001 | B-1001 | 2026年10月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-001 | L-001 | lent | 1 | 2026年10月1日 10:00 |
| **E-002** | **L-001** | **returned** | **2** | **2026年10月15日 16:00** |

### [BDD-104] 期限の翌日に未返却なら延滞の出来事を残す

```gherkin
Given: 利用者 U-0001 の本 B-1001 は未返却で、返却期限は2026年10月15日である
When: 返却を受けないまま2026年10月16日になる
Then: 本 B-1001 の貸出は延滞になり、返却の義務が続く
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-001 | U-0001 | B-1001 | 2026年10月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-001 | L-001 | lent | 1 | 2026年10月1日 10:00 |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-001 | U-0001 | B-1001 | 2026年10月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-001 | L-001 | lent | 1 | 2026年10月1日 10:00 |
| **E-002** | **L-001** | **marked_overdue** | **2** | **2026年10月16日 00:00** |
