# 講座の予約の永続化

申込者は判定時に空席があれば一席を確保できる。同じ講座に申込みが重なった場合も、成立した予約の件数は定員を超えない。[講座予約の業務知識](../../../write-business-knowledge/assets/examples/capacity-limit.md)

## 残す事実と時点

[定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始)で確認した開催回の定員と、成立済みの予約を残す。この見本のコマンドは受付中の開催回への申込を扱う。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `courses` | 現在状態 | 定員の確定と受付開始 |
| 業務 | `course_reservations` | 現在状態 | 受講を申し込む |

## 論理テーブル

### `courses`

一行は確定定員を確認した一つの開催回を表す。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `course_id` | 識別子 | PK | 開催回の識別子 |
| `capacity` | 人数 |  | 定員 |

### `course_reservations`

一行は一席の成立済み予約を表す。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `reservation_id` | 識別子 | PK | 予約番号 |
| `course_id` | 識別子 | FK | 開催回の識別子 |
| `attendee` | 識別子 |  | 申込者の識別子 |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `courses` | `course_reservations` | 1対0以上 | 開催回ごとに成立した予約 |

## 保存の保証

#### 業務制約: 成立済みの予約は定員以下

申込の成否は対象回の確定定員と、その回で既に確定した予約の集合から決める。一席を確保するまでに同じ回の予約が増えた場合は、その予約も含めて確かめる。空席照会の値が古くても、判定に使う事実は同じである。空席があれば一席を確定して予約番号を返し、満席なら理由を返す。[状態不変条件1　成立済みの予約は定員以下](../../../write-business-knowledge/assets/examples/capacity-limit.md#状態不変条件1成立済みの予約は定員以下)、BDD-CDM-001、BDD-CDM-002

申込者が受け取る要求結果の確定と、再送時の扱いは[講座の予約要求の再送の永続化](request-replay.md#保存の保証)が定める。この資料の BDD の After は、開催回と成立済み予約の状態を示す。

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 主催者が示す確定定員 | 対象の開催回と受付中に有効な確定定員 | 範囲の外: [定員の確定と受付開始](../../../write-business-collaboration/assets/examples/composed-guarantees.md#定員の確定と受付開始) |

窓口担当者は予約を確定する時点に有効な対象回の定員を使う。確定定員を確認できない間は判定を保留し、予約も要求結果も確定しない。[BDD-BC-002](../../../write-business-collaboration/assets/examples/composed-guarantees.md)、[保留時の保存状態](request-replay.md#bdd-cdm-005-確定定員を照合できない間は予約も要求結果も確定しない)

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/capacity-limit.md) | BDD-CDM-001、BDD-CDM-002 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/capacity-limit.md) | BDD-CDM-001 |

## 照合・決定待ち

未決。同時に届いた申込や、確定定員を照合できずに保留した後で送り直された申込のうち、最後の一席をどれに渡すか。業務知識は[判定する時点の値](../../../write-business-knowledge/assets/examples/capacity-limit.md#次の申込を成立させるか)で申込を判定すると定め、まだ受付の順を定めていない。推奨は、先に確定した申込を成立させることである。どちらが先でも、先に確定した予約を含めて判定するので、成立済みの予約は定員を超えない。受付の早い順に渡すと申込者に約束するかは講座の主催者が決める。約束すると決まれば業務知識の「出来事の順序」に書き、この資料はその順で確定する。

受付開始後の定員の訂正は[業務連携の「照合・決定待ち」](../../../write-business-collaboration/assets/examples/composed-guarantees.md#照合決定待ち)で扱う。

## 物理設計への申し送り

同じ開催回の確定定員、予約集合と、新しい予約の確定を整合させる。確定範囲は開催回ごとに取れる。

## BDD

表は、同時に届いた二件のうち田中が先に判定される進行を示す。佐藤が先なら、最後の一席の成立者と満席を伝える相手が入れ替わる。

### [BDD-CDM-001] 最後の一席では二人のうち一人だけが成立する

```gherkin
Given: 2026年6月1日 10:01、K-17は受付中である。
And: K-17の定員は10人である。
And: K-17の予約9件が成立済みである。
When: K-17に田中（P-TANAKA）と佐藤（P-SATO）の一席ずつの申込が同時に届き、この進行では田中の予約が先に確定する。
Then: 田中にR-10を返す。
And: 確定済み予約が10件に達したため佐藤の申込は満席として拒む。
NOTE: Rule: [状態不変条件1　成立済みの予約は定員以下](../../../write-business-knowledge/assets/examples/capacity-limit.md#状態不変条件1成立済みの予約は定員以下)（BDD-BK-002）
Reason: 田中の確定後にK-17の予約が10件に達している。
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

### [BDD-CDM-002] 空席が二席なら両方が成立する

```gherkin
Given: 2026年6月1日 10:01、K-17は受付中である。
And: K-17の定員は10人である。
And: K-17の予約8件が成立済みである。
When: K-17に田中（P-TANAKA）と佐藤（P-SATO）の一席ずつの申込が同時に届き、この進行では田中の予約が先に確定する。
Then: 田中はR-10を受け取る。
And: 佐藤はR-11を受け取る。
And: 確定済みの予約は10件になる。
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
| **R-10** | **K-17** | **P-TANAKA** |
| **R-11** | **K-17** | **P-SATO** |
