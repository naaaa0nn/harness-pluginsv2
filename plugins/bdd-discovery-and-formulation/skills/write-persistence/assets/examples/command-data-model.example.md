# 図書館の貸出の永続化

窓口の職員が、どの本を誰に貸し、いつ延滞し、いつ返却されたかを説明できるようにする。返却期限は、利用者がいつまでに返すと約束したかを確かめられるよう、貸した時点の値を残す。[貸出の業務知識](../../../write-business-knowledge/assets/examples/business-knowledge.example.md)

<!-- 保存規約: 基底イベント -->

## 残す事実と時点

本を貸すたびに、利用者、本、そのときに決めた返却期限を一行に記録する。その後に貸出期間の決まりが変わっても、窓口の職員はその貸出の記録に残る期限を使って問い合わせに答えられる。

窓口の職員は、過去のある時点で貸出がどの状態にあったかを、その時点までに起きた出来事から説明できる。たとえば期限の日に返った本と翌日に返った本は、返却後にはどちらも返却済みである。貸したときの返却期限と、実際に返却を受けた日を照らし合わせれば、どちらが期限内だったかが分かる。日付と時刻の例は、業務知識に従って日本時間で示す。


| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|---|
| リソース系 | 業務 | `loans` | 現在状態 | 貸出時に確定した返却期限 |
| イベント系 | 業務 | `loan_base_events` | イベント列 | 貸出・延滞・返却の経過 |

**どの出来事が残っていれば、その時点の貸出状態が分かるか？**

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
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    class Active normal
    classDef warning fill:#2b2410,stroke:#facc15,color:#f2f2f2,stroke-width:2px
    class Overdue warning
    classDef done fill:#153126,stroke:#85cfa6,color:#f2f2f2,stroke-width:2px
    class Returned done
```

## 論理テーブル

```mermaid
erDiagram
    accTitle: 貸出の行とその貸出で起きた出来事の行を結ぶ
    loans ||--|{ loan_base_events : "貸出で起きたこと"
```

### `loans`（貸出）

一行は一回の貸出を表す。同じ本を返却後にもう一度貸した場合は、別の `loan_id` を持つ貸出として残す。

具体例：田中が本B-17を借り直した場合、返却済みのL-101と、新たな貸出L-102が別々の行に残る。

| 列 | 型 | キー | 意味 |
|---|---|---|---|
| `loan_id` | id | PK | 貸出 |
| `user_number` | text | | 借りた利用者 |
| `book_number` | text | | 借りた本 |
| `due_on` | date | | 貸した時点で定めた返却期限 |

### `loan_base_events`（貸出で起きた出来事）

一行は、本を貸した、期限を過ぎて延滞になった、返却を受けた、のいずれか一回の出来事を表す。`loan_id` はどの貸出の出来事かを示す。`occurred_at` はその出来事が起きた時刻、`version` はその貸出の中で何番目に確定したかを示す。貸出ごとに `version` を1から順に付け、`loan_id` と `version` の組は一意とする。三つの出来事に共通の列で必要な事実を表せるので、種類別の表は置かない。

| 列 | 型 | キー | 意味 |
|---|---|---|---|
| `event_id` | id | PK | 出来事 |
| `loan_id` | id | FK | 貸出 |
| `event_type` | text | | 貸出 `lent`、延滞 `marked_overdue`、返却 `returned` |
| `version` | integer | | 貸出内での確定順 |
| `occurred_at` | datetime | | 出来事の時点 |

| 関係元 | 関係先 | 多重度 | 意味 |
|---|---|---|---|
| `loans` | `loan_base_events` | 1対1以上 | 貸出で起きたこと |

## 保存の保証

窓口の職員が本を貸したときは、利用者と本と返却期限を持つ `loans` の一行と、貸した時刻を持つ `loan_base_events` の `lent` の一行を一緒に確定する。別の操作からは、その二行がそろうまで新しい貸出は観測できない。職員は、確定した二行を同じ `loan_id` でたどることで、誰に何をいつ貸し、いつまでに返すことになったかを説明できる（BDD-CDM-101）。

窓口の職員が返却期限の日に返却を受けたときは、その貸出の `returned` を残す（BDD-CDM-103）。返却期限の翌日を迎えたときは、まだ返却を受けていない貸出だけに `marked_overdue` を残す（BDD-CDM-104）。期限内に返却を受けた貸出は、翌日になっても延滞した事実がないため、延滞の行は増えない。借り直した本を受け取った場合は、その本の未返却の貸出に `returned` を結び付ける。以前の貸出の返却日は保たれる（BDD-CDM-106）。

#### 業務制約: 一冊の未返却貸出は一件まで

同じ `book_number` の全貸出について、それぞれ同じ `loan_id` の `returned` があるかを貸出の確定と一緒に判定する。すでに未返却の貸出があれば、新しい貸出も `lent` も増やさない（BDD-CDM-102）。二件の操作がいずれも空きを観測しても、先に確定した貸出を後の判定に含め、未返却は一件に収まる（BDD-CDM-105）。[状態不変条件1　一冊の未返却貸出は一件まで](../../../write-business-knowledge/assets/examples/business-knowledge.example.md#状態不変条件1一冊の未返却貸出は一件まで)

## 根拠とBDDの対応

| 業務知識のBDD | この資料のBDD |
|---|---|
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/business-knowledge.example.md) | BDD-CDM-103 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/business-knowledge.example.md) | BDD-CDM-104 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/business-knowledge.example.md) | BDD-CDM-102 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/business-knowledge.example.md) | BDD-CDM-106 |

BDD-CDM-101 は業務知識の[本を貸す](../../../write-business-knowledge/assets/examples/business-knowledge.example.md#本を貸す)に基づく。BDD-CDM-105 は、一冊の未返却貸出を一件までとする業務制約を、二件の貸出要求が重なる場面で確かめる。

## 照合・決定待ち

要照合。貸出と出来事の記録をいつまで残すかを、図書館との合意に照らして確かめる。記録を残す期間によって、窓口の職員がどこまでさかのぼって貸出の経過を説明できるかが決まるため、図書館に確認する。

## 物理設計への申し送り

「一冊の未返却貸出は一件まで」を同じ本への並行操作でも守る確定方法を、物理設計で決める（BDD-CDM-105）。記録の保持期間は「照合・決定待ち」を参照する。

## BDD

### [BDD-CDM-101] 新しい貸出と、貸した事実が一緒に残る

```gherkin
Given: 2026年6月1日10時の直前、本B-17には未返却の貸出がなく、窓口職員は蔵書番号B-17と田中の利用者番号U-0001を確認している
When: 6月1日10時に田中が窓口でB-17の貸出を求める
Then: 返却期限が2026年6月15日の貸出と、本を貸した事実が残る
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
| **L-101** | **U-0001** | **B-17** | **2026年6月15日** |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| **E-101** | **L-101** | **lent** | **1** | **2026年6月1日 10:00** |

### [BDD-CDM-102] 同じ本の貸出を断ると、新しい貸出が残らない

```gherkin
Given: 2026年6月15日9時の時点で、本B-17の田中（U-0001）への貸出L-101は貸出中で、返却期限は6月15日である
When: 6月15日9時に佐藤（U-0002）が窓口でB-17の貸出を求める
Then: 佐藤への貸出を断り、田中のL-101と貸出の出来事E-101だけが残る
  NOTE: Rule: 一冊の未返却貸出は一件まで
    Reason: 佐藤への貸出が成立すると、B-17に田中と佐藤の未返却貸出が同時に存在する
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |

### [BDD-CDM-103] 返却期限の日にも返却の出来事を残す

```gherkin
Given: 田中（U-0001）が2026年6月1日10時に借りた本B-17の貸出L-101は貸出中で、返却期限は6月15日である
When: 6月15日10時に田中がB-17を窓口に持参する
Then: 窓口職員が受けた返却の行がL-101に追加される。L-101の返却日は6月15日となり、貸出時に定めた返却期限は保たれる
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |
| **E-102** | **L-101** | **returned** | **2** | **2026年6月15日 10:00** |

### [BDD-CDM-104] 期限の翌日に未返却なら延滞の出来事を残す

```gherkin
Given: 田中（U-0001）が2026年6月1日10時に借りた本B-17の貸出L-101は6月15日の終わりまで貸出中で、返却期限は6月15日である
When: 6月16日0時を迎える
Then: L-101に延滞の出来事が一件加わる。田中の返却の義務は続き、返却期限は6月15日のままである
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |
| **E-102** | **L-101** | **marked_overdue** | **2** | **2026年6月16日 00:00** |

### [BDD-CDM-105] 同じ本の空きを二件が観測しても貸出は一件だけ残る

```gherkin
Given: 2026年10月1日10時、田中（U-0001）と佐藤（U-0002）のB-1001への貸出要求が重なった。二件の操作はどちらも未返却の貸出がない時点を観測し、田中への貸出が先に確定した
When: 佐藤への貸出を確定する操作がB-1001の未返却貸出を判定する
Then: 佐藤への貸出の確定を拒否する。田中への貸出と本を渡した事実だけが残る
  NOTE: Rule: 一冊の未返却貸出は一件まで
    Reason: 確定と一緒に判定した時点ではB-1001の田中への貸出が未返却である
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

### [BDD-CDM-106] 借り直した本の返却は今回の貸出にだけ残る

```gherkin
Given: 田中（U-0001）は本B-17を2026年6月1日10時に借り、貸出L-101を6月15日10時に返却した。6月20日10時に同じ本を借り直したL-102は貸出中である
When: 2026年6月21日10:00に田中が本B-17を窓口へ持参する
Then: 窓口職員が受けた返却はL-102にだけ残り、前回の貸出L-101の返却日は変わらない
```

#### データの状態

**Before**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |
| L-102 | U-0001 | B-17 | 2026年7月4日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |
| E-102 | L-101 | returned | 2 | 2026年6月15日 10:00 |
| E-103 | L-102 | lent | 1 | 2026年6月20日 10:00 |

**After**

**`loans`**

| loan_id | user_number | book_number | due_on |
|---|---|---|---|
| L-101 | U-0001 | B-17 | 2026年6月15日 |
| L-102 | U-0001 | B-17 | 2026年7月4日 |

**`loan_base_events`**

| event_id | loan_id | event_type | version | occurred_at |
|---|---|---|---|---|
| E-101 | L-101 | lent | 1 | 2026年6月1日 10:00 |
| E-102 | L-101 | returned | 2 | 2026年6月15日 10:00 |
| E-103 | L-102 | lent | 1 | 2026年6月20日 10:00 |
| **E-104** | **L-102** | **returned** | **2** | **2026年6月21日 10:00** |
