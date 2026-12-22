# 講座の予約要求の再送の永続化

業務領域ID: `RESERVATION-REPLAY`

申込者が同じ申込を送り直すと、確定した結果を確かめ直せる。
同じ申込を何度送っても、予約は一件しか増えない。

送り直された申込をその時点の事実で判定する約束は [定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始) が持つ。
満席の判定は [受講を申し込む](../../../write-business-knowledge/assets/examples/capacity-limit.md#変更--誰が値をどう変えられるか) が持つ。

## 残す事実と時点

要求の申込者・番号・対象回と、確定した結果を結び付けて残す。
同じ申込を送り直したとき、確定結果があればその結果を使う。
結果が未確定の申込は、その時点の確定定員と成立した予約で判定する。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `application_results` | 現在状態 | 同じ要求の再送で予約を増やさない |

成立した予約とその要求結果は一緒に確定し、満席の拒否は要求結果だけを確定する。

```mermaid
flowchart TD
    req["申込を受け取る"] --> found{"同じ申込者と要求番号の<br/>確定結果があるか"}
    found -->|"ある"| replay["元の結果を返す<br/>（行は変えない）"]
    found -->|"ない"| judge{"確定の時点に<br/>空席があるか"}
    judge -->|"ある"| ok["一緒に確定する<br/>・予約<br/>・成立の要求結果"]
    judge -->|"ない"| full["満席の要求結果だけを確定する"]
    judge -->|"定員を照合できない"| hold["保留する<br/>（何も残さない）"]
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    classDef failed fill:#2e1216,stroke:#ff1f2a,color:#f2f2f2,stroke-width:2px,stroke-dasharray:5 3
    classDef done fill:#153126,stroke:#85cfa6,color:#f2f2f2,stroke-width:2px
    classDef waiting fill:#3a2f0b,stroke:#e3c25a,color:#f2f2f2,stroke-width:2px
    class req,found,judge normal
    class ok,replay done
    class full failed
    class hold waiting
```

## 論理テーブル

### `application_results`

一行は、ある申込者の要求番号について確定した結果である。
申込者と要求番号の組で一意にする。

`outcome` の値は[受講を申し込む](../../../write-business-knowledge/assets/examples/capacity-limit.md#変更--誰が値をどう変えられるか)の成立と拒否から来る。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `request_id` | uuid | 不可 | PK | 申込者が使った要求番号 |
| `course_id` | text | 不可 | FK | 申込先の開催回 |
| `attendee` | uuid | 不可 | PK | 申込者の識別子 |
| `outcome` | text | 不可 |  | 申込の結果。値：`reserved`（成立）、`full`（満席） |
| `reservation_id` | text | 可 | FK | 成立した予約番号。満席なら NULL |

| 参照するテーブル | 読む列 | 持ち主の資料 |
| --- | --- | --- |
| `courses` | `course_id`、`capacity` | [講座の予約の永続化](concurrent-capacity.md) |
| `course_reservations` | `reservation_id`、`course_id`、`attendee` | [講座の予約の永続化](concurrent-capacity.md) |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `courses` | `application_results` | 1対0以上 | 開催回への要求の結果 |
| `course_reservations` | `application_results` | 0か1対0か1 | 予約を成立させた要求の結果 |

要求の結果は、開催回を一つ指し、成立したときだけ予約を一つ指す。
開催回と予約は、[講座の予約の永続化](concurrent-capacity.md)が持つ。

```mermaid
erDiagram
    courses ||--o{ application_results : "開催回への要求の結果"
    course_reservations |o--o| application_results : "予約を成立させた要求の結果"
    application_results {
        uuid request_id PK "申込者が使った要求番号"
        text course_id FK "申込先の開催回"
        uuid attendee PK "申込者の識別子"
        text outcome "申込の結果"
        text reservation_id FK "NULL可。成立した予約番号。満席なら NULL"
    }
    courses["courses（参照: 講座の予約の永続化）"] {
        text course_id PK "開催回の識別子"
        integer capacity "定員の人数"
    }
    course_reservations["course_reservations（参照: 講座の予約の永続化）"] {
        text reservation_id PK "予約番号"
        text course_id FK "開催回の識別子"
        uuid attendee "申込者の識別子"
    }
```

## 保存の保証

#### 業務制約: 同じ要求の再送で予約を増やさない

申込者と要求番号の確定結果がなければ、[開催回の確定定員と成立した予約](concurrent-capacity.md#保存の保証)から判定する。
成立した予約とその要求結果は、同じ申込者・開催回・予約番号で結び付けて一緒に確定する。
満席の拒否は、要求結果だけを確定する。

確定結果があれば、申込先の開催回を照合する。
一致すれば、保存した予約番号か満席の結果を返す（BDD-RESERVATION-REPLAY-002）。
開催回が違えば要求番号の再利用を拒み、元の結果と予約を保つ（BDD-RESERVATION-REPLAY-004）。

別の申込者の番号には、その人の要求として応じる（BDD-RESERVATION-REPLAY-003）。

確定の前に中断した申込は、予約も要求結果も残さない。
確定結果の行が無い申込は、未確定として扱い、送り直されたときの事実で判定する（BDD-RESERVATION-REPLAY-001）。

### 操作が重なったとき

重なった申込の結果は、どれかの順に一つずつ確定した結果と同じにする。
確定していない予約と要求結果は、ほかの申込の判定に使わない。

業務知識は受付の順を約束していないので、どちらの申込が先に確定するかは約束しない。

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
| --- | --- | --- |
| 申込者と要求番号の確定結果 | 最初に確定した結果を返す | BDD-RESERVATION-REPLAY-006 |
| 同じ開催回の成立した予約 | 確定の時点の予約で判定し直す | BDD-RESERVATION-REPLAY-003 |

最初の結果を返すのは、同じ申込で予約を二度増やさないためである。
予約で判定し直すのは、定員以下であることが、今ある予約どうしの決まりだからである。

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 主催者が示す確定定員 | 対象の開催回と受付中に有効な確定定員 | 範囲の外: [定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始) |

対象回と確定の時点に必要な定員の保証は、[講座の予約の永続化](concurrent-capacity.md#所与の読み取り元)に従う。
定員を照合できないときに保留するのは、確定結果が無く、定員で判定する申込である（BDD-RESERVATION-REPLAY-005）。

### 所与の契約

申込側は、一席の申込に、申込者の識別子、要求番号、開催回の識別子を添える。
同じ要求を送り直すときは、三つとも同じ値を使う。
識別子の渡し方や本人確認の方法は、公開操作を設計する側が決める。

## 照合・決定待ち

未決。
確定した申込結果を確かめ直せる期間。
窓口と公開操作を設計する側が決める。
その期間で、確定結果の保持期間と、保持期間を過ぎた番号の扱いが決まる。

未決。
同じ申込者が同じ要求番号で異なる開催回を指定した二件が、どちらも確定する前に重なったときの扱い。
どの開催回について、その番号で結果を確かめ直せるかが変わる。
窓口と公開操作を設計する側が決める。

## 物理設計への申し送り

- 同じ申込者と要求番号で、異なる結果が確定しないこと
- 成立した予約だけが確定し、要求結果が残らない状態を作らないこと
- [操作が重なったとき](#操作が重なったとき)の表のとおりの結果になること

## BDD

申込者の識別子は、田中が `P-TANAKA`、佐藤が `P-SATO` である。
Before の `R-2〜R-8` と `P-2〜P-8` は、同じ末尾の番号を組にした七行を表す。

### [BDD-RESERVATION-REPLAY-001] 結果が未確定の要求は再送時の事実で判定する

```gherkin
Given: 2026年6月1日 10:01、K-17への田中（P-TANAKA）の要求A-71は定員の照合ができず保留された
And: 主催者がその後に示したK-17の確定定員は10人である
And: K-17の成立済みの予約は9件である
And: A-71の確定結果はない
When: 田中が同じ内容のA-71を再送する
Then: R-10とA-71の成立結果を一緒に確定する
And: 田中にR-10を返す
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
| **A-71** | **K-17** | **P-TANAKA** | **reserved** | **R-10** |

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

### [BDD-RESERVATION-REPLAY-002] 応答だけ失った要求には同じ予約番号を返す

```gherkin
Given: 2026年6月1日 10:01、田中（P-TANAKA）のA-71でR-10が成立した
And: 定員10人のK-17が満席になった
And: 佐藤（P-SATO）のA-72は満席で確定した
And: 田中には応答が届いていない
When: 田中が同じ内容のA-71を再送する
Then: 田中にK-17の予約番号R-10を返す
And: 予約は増減しない
And: 二人の要求結果は増減しない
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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |
| A-72 | K-17 | P-SATO | full | ― |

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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |
| A-72 | K-17 | P-SATO | full | ― |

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

### [BDD-RESERVATION-REPLAY-003] 別の申込者の申込は、先に確定した予約を含めて判定する

```gherkin
Given: 2026年6月1日 10:01、K-17への田中（P-TANAKA）のA-71を受け取った
And: K-17への佐藤（P-SATO）のA-72を受け取った
And: 田中のR-10が先に確定した
And: 定員10人のK-17は満席である
And: 佐藤の要求結果はまだ確定していない
When: 佐藤のA-72を確定する
Then: 満席を理由に、A-72の申込を拒む
And: A-72の満席の結果を残す
And: 成立済みの予約10件は保たれる
NOTE: Rule: [状態不変条件1　成立済みの予約は定員以下](../../../write-business-knowledge/assets/examples/capacity-limit.md#状態不変条件1成立済みの予約は定員以下)
Reason: 佐藤の要求は新しく、判定時にK-17の10席はすべて埋まっている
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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |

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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |
| **A-72** | **K-17** | **P-SATO** | **full** | **―** |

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

### [BDD-RESERVATION-REPLAY-004] 開催回だけを変えた要求番号の再利用を拒む

```gherkin
Given: 2026年6月1日 10:02、田中（P-TANAKA）のA-71はK-17の予約R-10として確定した
And: 田中は応答を受け取っている
And: K-17は定員10人で予約10件である
And: K-18は定員2人で予約1件である
When: 田中が開催回をK-18に変え、同じ要求番号A-71で申し込む
Then: 要求番号の再利用を拒む
And: R-10を今回の結果として返さない
And: 要求A-71の元の結果は保たれる
And: 両方の開催回の予約は保たれる
NOTE: Rule: [業務制約: 同じ要求の再送で予約を増やさない](#業務制約-同じ要求の再送で予約を増やさない)
Reason: 同じ申込者と要求番号でも、開催回が元の要求と異なる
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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |
| A-72 | K-17 | P-SATO | full | ― |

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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |
| A-72 | K-17 | P-SATO | full | ― |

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

### [BDD-RESERVATION-REPLAY-005] 確定定員を照合できない間は予約も要求結果も確定しない

```gherkin
Given: 2026年6月1日 10:01、受付中のK-17には定員10人の記録がある
And: K-17の成立済み予約は9件である
And: 窓口担当者が主催者から確認できるのは10人という案だけである
And: 記録した定員を照合できない
And: 田中の要求結果は未確定である
And: 佐藤の要求結果は未確定である
When: 田中（P-TANAKA）のA-71と佐藤（P-SATO）のA-72がK-17に一席ずつ申し込む
Then: 田中のA-71の判定を保留する
And: 佐藤のA-72の判定を保留する
And: 申込者に未確定の結果を返す
And: 開催回は保たれる
And: 成立済み予約は保たれる
And: 新しい予約は残さない
And: 新しい要求結果は残さない
NOTE: Rule: [定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始)
Reason: この時点で確認できる定員の案からは、K-17の確定定員を照合できない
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

### [BDD-RESERVATION-REPLAY-006] 同じ要求が確定前に重なっても、予約と要求結果は一件だけ確定する

```gherkin
Given: 2026年6月1日 10:01、K-17は受付中で、定員は10人である
And: K-17の予約9件が成立済みである
And: 田中（P-TANAKA）の同じ内容のA-71を、二件受け付けた
And: 一方のA-71が、R-10とその成立結果として先に確定した
When: もう一方のA-71を確定する
Then: 田中にR-10を返す
And: 予約は増えない
And: A-71の要求結果は一件のまま保たれる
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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |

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
| A-71 | K-17 | P-TANAKA | reserved | R-10 |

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
