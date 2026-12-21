# 講座の予約要求の再送の永続化

申込者が同じ申込を送り直すと、確定した結果を確かめ直せる。[同じ申込を確かめ直す](../../../write-use-case/assets/examples/retry-after-refusal.md#同じ申込を確かめ直す)

## 残す事実と時点

要求の申込者・番号・対象回と、確定した結果を結び付けて残す。同じ申込を送り直したとき、確定結果があればその結果を使う。結果が未確定の申込は、その時点の確定定員と成立済み予約を使って判定する。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `application_results` | 現在状態 | 同じ申込を確かめ直す |

## 論理テーブル

### `application_results`

一行は、ある申込者の要求番号について確定した結果を表す。成立した予約や満席で断った結果を申込者が確かめ直すための業務の事実であり、申込者と要求番号の組で一意とする。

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

申込者と要求番号に対応する確定結果がなければ、[開催回の確定定員と成立済み予約](concurrent-capacity.md#保存の保証)から判定する。成立した予約とその要求結果は、同じ申込者・開催回・予約番号で結び付けて一緒に確定する。満席による拒否は要求結果だけを確定する。判定と確定の途中で中断した場合は、確定結果の有無からどこから続けるかを決める。同じ申込が並行して届いた場合も、確定する要求結果は一件である。

確定結果があれば、申込先の開催回を照合する。一致すれば保存した予約番号または満席の理由を返す。開催回が違えば要求番号の再利用を拒み、元の結果と予約を保つ。別の申込者の番号には、その人の要求として応じる。

確定定員を照合できず判定を保留した場合は、新しい予約も要求結果も残さない。確定結果の行が無い申込は未確定として扱う。窓口担当者は[同じ申込を送り直した申込者](../../../write-use-case/assets/examples/retry-after-refusal.md#同じ申込を確かめ直す)に、その時点の事実で判定した結果を返す。保留後に送り直された申込の判定順は、業務知識の[最後の一席を渡す順](../../../write-business-knowledge/assets/examples/capacity-limit.md#最後の一席を渡す順)で未決である。

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 主催者が示す確定定員 | 対象の開催回と受付中に有効な確定定員 | 範囲の外: [定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始) |

当該回と確定時点に必要な定員の保証は[講座の予約の永続化](concurrent-capacity.md#所与の読み取り元)に従う。照合できない場合に保留するのは、確定結果が無く、定員を使った判定が必要な申込である。

### 所与の契約

この見本では、公開操作の入出力の取り決めとして、申込側が一席の申込に申込者の識別子、要求番号、開催回の識別子を添える。同じ要求を送り直すときには三つとも同じ値を使う。要求の同一性を確認できない入力は判定を始められない。識別子の渡し方や本人確認の方法は公開操作を設計する側が決める。

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [同じ申込を確かめ直す](../../../write-use-case/assets/examples/retry-after-refusal.md#同じ申込を確かめ直す) | BDD-CDM-001、BDD-CDM-003 |
| [BDD-BC-002](../../../write-business-collaboration/assets/examples/composed-guarantees.md) | BDD-CDM-005 |
| [BDD-UJ-003](../../../write-use-case/assets/examples/retry-after-refusal.md) | BDD-CDM-002 |
| [BDD-UJ-004](../../../write-use-case/assets/examples/retry-after-refusal.md) | BDD-CDM-004 |
| [BDD-UJ-005](../../../write-use-case/assets/examples/retry-after-refusal.md) | BDD-CDM-005 |

## 照合・決定待ち

[ユースケースの「照合・決定待ち」](../../../write-use-case/assets/examples/retry-after-refusal.md#照合決定待ち)の確認期間は未決である。その期間によって確定結果の保持期間と、保持期間を過ぎた番号の扱いが決まる。

**未決**。同じ申込者が同じ要求番号を使い、異なる開催回を指定した二件が、どちらの結果も確定する前に競合した場合の扱いは、窓口と公開操作を設計する側が決める。どの開催回について、その番号で結果を確かめ直せるかが変わる。

## 物理設計への申し送り

同じ申込者・要求番号で異なる結果が確定したり、成立した予約だけが確定したりしないようにする。新しい要求どうしの競合では[同じ開催回の予約集合と確定の整合](concurrent-capacity.md#物理設計への申し送り)も満たす。

## BDD

申込者の識別子は田中が `P-TANAKA`、佐藤が `P-SATO` である。Before の `R-2〜R-8` と `P-2〜P-8` は、同じ末尾の番号を組にした七行を表す。

### [BDD-CDM-001] 結果が未確定の要求は再送時の事実で判定する

```gherkin
Given: 2026年6月1日 10:01、K-17への田中（P-TANAKA）の要求A-71は定員の照合ができず保留された。
And: 主催者がその後に示したK-17の確定定員は10人である。
And: K-17の成立済みの予約は9件である。
And: A-71の確定結果はない。
When: 田中が同じ内容のA-71を再送する。
Then: R-10とA-71の成立結果を一緒に確定する。
And: 田中にR-10を返す。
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

**所与: 主催者が示す確定定員**

| 開催回 | 窓口担当者が確認できる事実 |
| --- | --- |
| K-17 | 受付中に有効な確定定員は10人 |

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
Given: 2026年6月1日 10:01、田中（P-TANAKA）のA-71でR-10が成立した。
And: 定員10人のK-17が満席になった。
And: 佐藤（P-SATO）のA-72は満席で確定した。
And: 田中には応答が届いていない。
When: 田中が同じ内容のA-71を再送する。
Then: 田中にK-17の予約番号R-10を返す。
And: 予約は増減しない。
And: 二人の要求結果は増減しない。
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
Given: 2026年6月1日 10:01、K-17への田中（P-TANAKA）のA-71を受け取った。
And: K-17への佐藤（P-SATO）のA-72を受け取った。
And: 田中のR-10が先に確定した。
And: 定員10人のK-17は満席である。
And: 佐藤の要求結果はまだ確定していない。
When: 窓口が佐藤のA-72を判定する。
Then: 佐藤に満席を返す。
And: A-72の満席という結果を残す。
And: 成立済みの予約10件は保たれる。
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

**所与: 主催者が示す確定定員**

| 開催回 | 窓口担当者が確認できる事実 |
| --- | --- |
| K-17 | 受付中に有効な確定定員は10人 |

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
Given: 2026年6月1日 10:02、田中（P-TANAKA）のA-71はK-17の予約R-10として確定した。
And: 田中は応答を受け取っている。
And: K-17は定員10人で予約10件である。
And: K-18は定員2人で予約1件である。
When: 田中が開催回をK-18に変え、同じ要求番号A-71で申し込む。
Then: 要求番号の再利用を拒む。
And: R-10を今回の結果として返さない。
And: 要求A-71の元の結果は保たれる。
And: 両方の開催回の予約は保たれる。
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

### [BDD-CDM-005] 確定定員を照合できない間は予約も要求結果も確定しない

```gherkin
Given: 2026年6月1日 10:01、受付中のK-17には定員10人の記録がある。
And: K-17の成立済み予約は9件である。
And: 窓口担当者が主催者から確認できるのは10人という案だけである。
And: 記録した定員を照合できない。
And: 田中の要求結果は未確定である。
And: 佐藤の要求結果は未確定である。
When: 田中（P-TANAKA）のA-71と佐藤（P-SATO）のA-72がK-17に一席ずつ申し込む。
Then: 田中のA-71の判定を保留する。
And: 佐藤のA-72の判定を保留する。
And: 申込者に未確定と伝える。
And: 開催回は保たれる。
And: 成立済み予約は保たれる。
And: 新しい予約は残さない。
And: 新しい要求結果は残さない。
  NOTE: Rule: [定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始)
    Reason: この時点で確認できる定員の案からは、K-17の確定定員を照合できない。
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

**所与: 主催者が示す確定定員**

| 開催回 | 窓口担当者が確認できる事実 |
| --- | --- |
| K-17 | 定員の案は10人。確定定員は照合できない |

**After**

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
| R-2 | K-17 | P-2 |
| R-3 | K-17 | P-3 |
| R-4 | K-17 | P-4 |
| R-5 | K-17 | P-5 |
| R-6 | K-17 | P-6 |
| R-7 | K-17 | P-7 |
| R-8 | K-17 | P-8 |
| R-9 | K-17 | P-9 |
