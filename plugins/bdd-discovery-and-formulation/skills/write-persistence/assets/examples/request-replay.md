# 講座の予約要求の再送の永続化

申込者が同じ申込を送り直すと、確定した結果を確かめ直せる。[同じ申込を確かめ直す](../../../write-use-case/assets/examples/retry-after-refusal.md#同じ申込を確かめ直す)

## 残す事実と時点

要求の申込者・番号・対象回と、確定した結果を結び付けて残す。前の要求を再現する場合は確定した結果、新しい要求には現在の開催回と成立済み予約を使う。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 技術 | `application_results` | 現在状態 | 同じ申込を確かめ直す |

## 論理テーブル

### `application_results`

一行は、ある申込者の要求番号について確定した結果を表す。申込者と要求番号の組で一意とする。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `request_id` | 識別子 | PK | 申込者が使った要求番号 |
| `course_id` | 識別子 | FK | 申込先の開催回 |
| `attendee` | 識別子 | PK | 申込者の識別子 |
| `outcome` | 区分 |  | 成立または満席 |
| `reservation_id` | 識別子 | FK | 成立した場合の予約番号。満席なら値なし |

| 参照するテーブル | 読む列 | 持ち主の資料 |
| --- | --- | --- |
| `courses` | `course_id`、`capacity` | [講座の予約の永続化](concurrent-capacity.md) |
| `course_reservations` | `reservation_id`、`course_id`、`attendee` | [講座の予約の永続化](concurrent-capacity.md) |

## 保存の保証

#### 業務制約: 同じ要求の再送で予約を増やさない

申込者と要求番号に対応する確定結果がなければ、[開催回の確定定員と成立済み予約](concurrent-capacity.md#保存の保証)から判定する。成立した予約とその要求結果は、同じ申込者・開催回・予約番号で結び付けて一緒に確定する。満席による拒否は要求結果だけを確定する。判定と確定の途中で中断した場合は、確定結果の有無からどこから続けるかを決める。同じ組の要求が並行して届いた場合も、確定する要求結果は一件である。

確定結果があれば、申込先の開催回を照合する。一致すれば保存した予約番号または満席の理由を返す。開催回が違えば要求番号の再利用を拒み、元の結果と予約を保つ。別の申込者の番号には、その人の要求として応じる。

### 所与の契約

この見本では、公開操作の入出力の取り決めとして、申込側が一席の申込に申込者の識別子、要求番号、開催回の識別子を添える。同じ要求を送り直すときには三つとも同じ値を使う。要求の同一性を確認できない入力は判定を始められない。識別子の渡し方や本人確認の方法は公開操作を設計する側が決める。

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [同じ申込を確かめ直す](../../../write-use-case/assets/examples/retry-after-refusal.md#同じ申込を確かめ直す) | BDD-CDM-001、BDD-CDM-003 |
| [BDD-UJ-003](../../../write-use-case/assets/examples/retry-after-refusal.md) | BDD-CDM-002 |
| [BDD-UJ-004](../../../write-use-case/assets/examples/retry-after-refusal.md) | BDD-CDM-004 |

## 照合・決定待ち

[ユースケースの「照合・決定待ち」](../../../write-use-case/assets/examples/retry-after-refusal.md#照合決定待ち)の確認期間は未決である。その期間によって確定結果の保持期間と、保持期間を過ぎた番号の扱いが決まる。

## 物理設計への申し送り

同じ申込者・要求番号で異なる結果が確定したり、成立した予約だけが確定したりしないようにする。新しい要求どうしの競合では[同じ開催回の予約集合と確定の整合](concurrent-capacity.md#物理設計への申し送り)も満たす。

## BDD

申込者の識別子は田中が `P-TANAKA`、佐藤が `P-SATO` である。Before の `R-2〜R-8` と `P-2〜P-8` は、同じ末尾の番号を組にした七行を表す。

### [BDD-CDM-001] 確定前に中断した要求は再送時の事実で判定する

```gherkin
Given: 2026年6月1日 10:01、K-17への田中（P-TANAKA）の要求A-71は予約と結果の確定前に中断した。K-17は定員10人で先に成立した予約が9件ある。
When: 田中が同じ内容のA-71を再送する。
Then: R-10とA-71の成立結果を一緒に確定し、田中にR-10を返す。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2〜R-8 | K-17 | P-2〜P-8 |
| R-9 | K-17 | P-9 |

**After**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| **A-71** | **K-17** | **P-TANAKA** | **成立** | **R-10** |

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

### [BDD-CDM-002] 応答だけ失った要求には同じ予約番号を返す

```gherkin
Given: 2026年6月1日 10:01、田中（P-TANAKA）のA-71でR-10が成立し、定員10人のK-17が満席になった。佐藤（P-SATO）のA-72は満席で確定したが、田中には応答が届いていない。
When: 田中が同じ内容のA-71を再送する。
Then: 田中にK-17の予約番号R-10を返し、予約も二人の要求結果も増減しない。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | P-TANAKA | 成立 | R-10 |
| A-72 | K-17 | P-SATO | 満席 | ― |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2〜R-8 | K-17 | P-2〜P-8 |
| R-9 | K-17 | P-9 |
| R-10 | K-17 | P-TANAKA |

**After**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | P-TANAKA | 成立 | R-10 |
| A-72 | K-17 | P-SATO | 満席 | ― |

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

### [BDD-CDM-003] 別の申込者の新しい申込は現在の事実で判定する

```gherkin
Given: 2026年6月1日 10:01、K-17への田中（P-TANAKA）のA-71と佐藤（P-SATO）のA-72を受け取った。田中のR-10が先に確定し、定員10人のK-17は満席で、佐藤の要求結果はまだ確定していない。
When: 窓口が佐藤のA-72を判定する。
Then: 佐藤に満席を返し、A-72の満席という結果を残す。成立済みの予約10件は保つ。
  NOTE: Rule: 成立済みの予約は定員以下（[BDD-CDM-001](concurrent-capacity.md)）
    Reason: 佐藤の要求は新しく、判定時にK-17の10席はすべて埋まっている。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | P-TANAKA | 成立 | R-10 |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2〜R-8 | K-17 | P-2〜P-8 |
| R-9 | K-17 | P-9 |
| R-10 | K-17 | P-TANAKA |

**After**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | P-TANAKA | 成立 | R-10 |
| **A-72** | **K-17** | **P-SATO** | **満席** | **―** |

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

### [BDD-CDM-004] 開催回だけを変えた要求番号の再利用を拒む

```gherkin
Given: 2026年6月1日 10:02、田中（P-TANAKA）のA-71はK-17の予約R-10として確定し、田中は応答を受け取っている。K-17は定員10人で予約10件、K-18は定員2人で予約1件である。
When: 田中が開催回をK-18に変え、同じ要求番号A-71で申し込む。
Then: 要求番号の再利用を拒み、R-10を今回の結果として返さない。要求A-71の元の結果と両方の開催回の予約は保つ。
  NOTE: Rule: 同じ申込を確かめ直す（BDD-UJ-004）
    Reason: 同じ申込者と要求番号でも、開催回が元の要求と異なる。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |
| K-18 | 2 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | P-TANAKA | 成立 | R-10 |
| A-72 | K-17 | P-SATO | 満席 | ― |

**`course_reservations`**

| reservation_id | course_id | attendee |
| --- | --- | --- |
| R-1 | K-17 | P-1 |
| R-2〜R-8 | K-17 | P-2〜P-8 |
| R-9 | K-17 | P-9 |
| R-10 | K-17 | P-TANAKA |
| R-20 | K-18 | P-20 |

**After**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |
| K-18 | 2 |

**`application_results`**

| request_id | course_id | attendee | outcome | reservation_id |
| --- | --- | --- | --- | --- |
| A-71 | K-17 | P-TANAKA | 成立 | R-10 |
| A-72 | K-17 | P-SATO | 満席 | ― |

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
| R-20 | K-18 | P-20 |
