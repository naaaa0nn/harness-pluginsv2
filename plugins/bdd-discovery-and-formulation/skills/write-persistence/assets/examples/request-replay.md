# 講座の予約要求の再送の永続化

予約の応答を失った申込者は同じ要求を送り直して結果を確かめられる。空席の判定は[講座予約の業務知識](../../../write-business-knowledge/assets/examples/concurrent-reservation.md)に従う。

## 残す事実と時点

この見本の入出力契約では、同じ申込者が同じ要求番号・同じ内容で再送すると、確定済みの受付結果を再取得できる。これを支えるため、要求番号と内容、結果を紐付けて残す。新しい要求の成否はその時点の確定済みの事実で判定する。

| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- | --- |
| リソース系 | 技術 | `application_results` | 現在状態 | 同じ要求への応答を再現する入出力契約 |

## 論理テーブル

### `application_results`

要求番号は申込者の中で一意。同じ要求を再開するときに内容を照合し、確定した応答を再現する。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `request_id` | 識別子 | PK | 要求番号 |
| `course_id` | 文字列 |  | 開催回 |
| `attendee` | 識別子 | PK | 申込者 |
| `outcome` | 文字列 |  | 成立または拒否理由 |
| `reservation_id` | 文字列 |  | 成立した場合の予約番号 |

| 参照するテーブル | 読む列 | 持ち主の資料 |
|---|---|---|
| `course_reservations` | `reservation_id`、`course_id`、`attendee` | [講座の予約の永続化](concurrent-capacity.md) |

## 保存の保証

#### 業務制約: 同じ要求の再送で予約を増やさない

新しい申込を判定する時は[開催回と予約の定義](../../../write-persistence/assets/examples/concurrent-capacity.md)にある確定済みの予約を使う。予約と要求の成立結果は一緒に確定する。応答は受付、予約番号または拒否理由までとする。確定前に中断した場合は未処理として改めて判定し、確定後なら保存済みの結果を返す。同じ申込者が同じ番号で異なる開催回を指定した場合は番号の再利用を拒む。

## 根拠とBDDの対応

| 業務知識のBDD | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/concurrent-reservation.md) | BDD-CDM-001、BDD-CDM-002、BDD-CDM-003 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

同じ要求番号の再送が並行しても、予約と要求の結果が途中まで確定した状態を他の処理が読まないようにする。

## BDD

予約の表には各要求に関わる成立済み予約だけを示す。既に成立している他の予約は各 BDD の Given に含める。

### [BDD-CDM-001] 確定前に中断した要求は同じ要求で受け直せる

```gherkin
Given: 田中のA-71は予約と要求結果の確定前に中断し、K-17は定員10人で先に成立した予約が9件ある。
When: 田中が同じ内容のA-71を再送する。
Then: R-10とA-71の結果が一緒に成立し、R-10を返す。
```

#### データの状態

**Before**

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| （行なし） |  |  |

**After**

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| **A-71** | **K-17** | **田中** | **成立** | **R-10** |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| **R-10** | **K-17** | **田中** |

### [BDD-CDM-002] 応答だけ失った要求には同じ予約番号を返す

```gherkin
Given: A-71でR-10が成立して定員10人のK-17の最後の一席が埋まったが応答が届いていない。
When: 田中が同じ内容のA-71を再送する。
Then: R-10を返し、予約と要求結果は一件ずつのままである。
```

#### データの状態

**Before**

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | 田中 | 成立 | R-10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-10 | K-17 | 田中 |

**After**

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | 田中 | 成立 | R-10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-10 | K-17 | 田中 |

### [BDD-CDM-003] 新しい申込は前の要求の結果を受け継がない

```gherkin
Given: 田中のA-71で定員10人のK-17の最後の一席が確定済みである。
When: 佐藤がA-72で同じ講座の一席を求める。
Then: 満席を返し、A-72の結果を残す。既存の予約は保つ。
NOTE: Rule: 成立済みの予約は定員以下
Reason: 異なる申込者の新しい要求は満席の状態で判定する。
```

#### データの状態

**Before**

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | 田中 | 成立 | R-10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-10 | K-17 | 田中 |

**After**

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | 田中 | 成立 | R-10 |
| **A-72** | **K-17** | **佐藤** | **満席** | **―** |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-10 | K-17 | 田中 |
