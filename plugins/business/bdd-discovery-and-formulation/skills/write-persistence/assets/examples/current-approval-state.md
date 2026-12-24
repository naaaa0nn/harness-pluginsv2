# 購買申請の承認の永続化

業務領域ID: `PURCHASE-APPROVAL`

担当者は購買申請を、今判断できる役職と期限に従って承認・差し戻しする。

決まりは [購買申請の業務知識](../../../write-business-knowledge/assets/examples/deadline-obligation.md) が持つ。

## 残す事実と時点

申請の今の状態、担当部署、承認待ちの段階と期限を残す。
これで、次に判断できる役職と最終結果を答えられる。

承認の時点は、調達への引渡しを後から照合するために残す。
品目と金額は、提出時の事実として保つ。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `purchase_requests` | 現在状態 | 承認待ちの担当役職と承認期限 |

## 論理テーブル

### `purchase_requests`

一行は、提出された購買申請一件である。

`status` の値は[購買申請の業務知識の状態](../../../write-business-knowledge/assets/examples/deadline-obligation.md#状態)から来る。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `request_id` | text | 不可 | PK | 申請番号 |
| `applicant` | text | 不可 |  | 申請者の社員番号 |
| `department` | text | 不可 |  | 提出時の部署 |
| `item` | text | 不可 |  | 品目 |
| `amount` | bigint | 不可 |  | 申請金額（円） |
| `status` | text | 不可 |  | 承認の段階。値：`waiting_section_chief`（課長の承認待ち）、`waiting_department_head`（部長の承認待ち）、`approved`（承認済み）、`returned`（差し戻し済み） |
| `due_on` | date | 可 |  | 今の承認期限。承認済みか差し戻し済みなら NULL |
| `approved_at` | timestamptz | 可 |  | 承認済みになった時点。承認済みでなければ NULL |

## 保存の保証

#### 業務制約: 承認待ちの担当役職は一つ

承認の申出は、確定した申請と、申出の時点の役職の割当てで判定する。
承認が成立すれば、承認済みの状態と承認の時点を一緒に確定し、受付と申請番号を返す（BDD-PURCHASE-APPROVAL-013）。
今の担当者でなければ、それを理由に拒み、状態と期限を保つ（BDD-PURCHASE-APPROVAL-016）。

課長の期限の翌日0時には、部長への移行と新しい期限を一緒に確定する（BDD-PURCHASE-APPROVAL-014）。
部長の期限の翌日0時には、差し戻しを確定する（BDD-PURCHASE-APPROVAL-015）。

承認担当は後から、元の申請番号と承認の時点で引渡しを照合できる。
照合期限を求めるには、これに加えて承認日の翌営業日を確かめる。

[状態不変条件1　承認待ちの担当役職は一つ](../../../write-business-knowledge/assets/examples/deadline-obligation.md#状態不変条件1承認待ちの担当役職は一つ)を、これらの BDD で確かめる。

### 操作が重なったとき

重なった申出と期限の到来の結果は、どれかの順に一つずつ確定した結果と同じにする。
確定していない状態は、ほかの判定に使わない。

業務知識は、期限の翌日0時ちょうどの申出より、期限の到来を先に適用すると約束している（[出来事の順序](../../../write-business-knowledge/assets/examples/deadline-obligation.md#出来事の順序)）。
この順で確定する。
それ以外の重なりでは、どちらが先に確定するかは約束しない。

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
| --- | --- | --- |
| 承認待ちの役職と期限 | 確定の時点の状態で判定し直す | BDD-PURCHASE-APPROVAL-016 |
| 申請が承認待ちであること | 確定の時点の状態で判定し直す | BDD-PURCHASE-APPROVAL-017 |

どちらも判定し直すのは、担当役職が一つであることが、今の状態についての決まりだからである。

期限ちょうどの課長の申出は、期限の到来が先に確定するので成立しない。

```mermaid
sequenceDiagram
    actor K as 課長の鈴木
    participant P as 購買申請P-0001
    participant C as 期限の到来
    Note over P: 課長の承認待ち、期限は6月5日
    C->>P: 6月6日 00:00の到来を先に適用する
    P-->>C: 部長の承認待ち、期限は6月12日
    K->>P: 6月6日 00:00に承認を申し出る
    P-->>K: 今の担当者でないので拒む
    Note over P: 部長の承認待ちと期限を保つ
```

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 営業日カレンダー | 課長の期限の翌日0時に適用する会社の営業日 | 範囲の外: [総務](../../../write-business-knowledge/assets/examples/deadline-obligation.md#営業日カレンダーと役職の割当て) |
| 役職の割当て | 提出時の所属部署で、承認または差し戻しの申出時に該当役職に就く人 | 範囲の外: [人事](../../../write-business-knowledge/assets/examples/deadline-obligation.md#判定時点) |

総務は、期限を求める基準時点に適用できる営業日を示す。
人事は、申出の時点に有効な役職を示す。
申出の後に役職者が交代しても、判定に使うのは申出の時点の割当てである。

担当者を確かめられなければ、申出を拒む。
部長の期限を求められなければ、期限を伴う部長への移行は確定できない。
この間も課長の期限は延びず、期限後の課長の申出は拒む（[部長の承認期限を求められない場合](../../../write-business-knowledge/assets/examples/deadline-obligation.md#部長の承認期限を求められない場合)）。

## 照合・決定待ち

**未決。**
部長の期限を求められない間の担当と、申請者への案内。
カレンダーや役職の割当てが遡って訂正されたときの、確定した期限と判断の扱い。
購買承認の責任者の判断を待つ（[遷移制約](../../../write-business-knowledge/assets/examples/deadline-obligation.md#遷移制約)）。

訂正前の判断を説明する保証が決まれば、当時の役職やカレンダーの根拠をどこまで残すかが変わる。

**未決。**
営業日の変更後に受領の照合期限を求め直す場合は、[業務連携の照合・決定待ち](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#照合決定待ち)のカレンダーの適用時点に従う。

## 物理設計への申し送り

- 部長への移行と新しい期限を、一緒に確定するか何も残さないこと
- [操作が重なったとき](#操作が重なったとき)の表と順のとおりの結果になること

## BDD

### [BDD-PURCHASE-APPROVAL-013] 期限の日の承認が現在の状態になる

```gherkin
Given: 田中（申請者の識別子はE-001）が2026年6月1日に総務部からP-0001を提出した
And: P-0001は課長の承認待ちである
And: P-0001の期限は2026年6月5日である
And: 鈴木（E-002）は総務部の課長である
When: 2026年6月5日 23:59に鈴木がP-0001を承認する
Then: 承認済みの状態と2026年6月5日23:59の承認時点が一緒に確定する
And: 鈴木に受付とP-0001を返す
And: 品目は保たれる
And: 金額は保たれる
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | waiting_section_chief | 2026年6月5日 | ― |

**所与: 役職の割当て**

| 有効な時点 | 部署 | 役職 | 役職者 |
| --- | --- | --- | --- |
| 2026年6月5日 23:59 | 総務部 | 課長 | 鈴木（E-002） |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | **approved** | **―** | **2026年6月5日 23:59** |

### [BDD-PURCHASE-APPROVAL-014] 課長の期限の翌日には担当役職と期限が一緒に変わる

```gherkin
Given: P-0001は2026年6月5日の終わりまで課長の承認待ちである
And: 2026年6月8日から2026年6月12日までが次の五営業日である
When: 2026年6月6日 00:00の到来を適用する
Then: P-0001は部長の承認待ちになる
And: P-0001の期限は2026年6月12日になる
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | waiting_section_chief | 2026年6月5日 | ― |

**所与: 営業日カレンダー**

| 基準時点 | 以後の最初の五営業日 |
| --- | --- |
| 2026年6月6日 00:00 | 2026年6月8日、9日、10日、11日、12日 |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | **waiting_department_head** | **2026年6月12日** | ― |

### [BDD-PURCHASE-APPROVAL-015] 部長の期限の翌日には差し戻しになる

```gherkin
Given: P-0001は部長の承認待ちである
And: P-0001の期限は2026年6月12日である
When: 2026年6月13日 00:00の到来を適用する
Then: P-0001の差し戻しが確定する
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | waiting_department_head | 2026年6月12日 | ― |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | **returned** | **―** | ― |

### [BDD-PURCHASE-APPROVAL-016] 期限の到来が先に確定すれば、期限の翌日ちょうどの課長の承認は成立しない

```gherkin
Given: 2026年6月6日 00:00の到来が、先に確定した
And: P-0001は部長の承認待ちである
And: 鈴木（E-002）は総務部の課長である
When: 同じ2026年6月6日 00:00に、鈴木がP-0001の承認を申し出る
Then: 今の担当者でないことを理由に、承認を拒む
And: P-0001の状態は保たれる
And: P-0001の期限は保たれる
NOTE: Rule: [申請を判断する](../../../write-business-knowledge/assets/examples/deadline-obligation.md#申請を判断する)
Reason: 期限の到来を先に適用したため、部長だけが担当する
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | waiting_department_head | 2026年6月12日 | ― |

**所与: 役職の割当て**

| 有効な時点 | 部署 | 役職 | 役職者 |
| --- | --- | --- | --- |
| 2026年6月6日 00:00 | 総務部 | 課長 | 鈴木（E-002） |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | waiting_department_head | 2026年6月12日 | ― |

### [BDD-PURCHASE-APPROVAL-017] 承認が先に確定していれば、期限の到来は何も変えない

```gherkin
Given: P-0001の期限は2026年6月5日だった
And: 鈴木（E-002）の承認が、2026年6月5日 23:59に先に確定した
When: 2026年6月6日 00:00の到来を適用する
Then: P-0001は承認済みのまま保たれる
And: 承認の時点は保たれる
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | approved | ― | 2026年6月5日 23:59 |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | approved | ― | 2026年6月5日 23:59 |
