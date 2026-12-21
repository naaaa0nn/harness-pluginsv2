# 購買申請の承認の永続化

担当者は購買申請について、現在判断できる役職と期限に従って承認・差し戻しを確定する。[購買申請の業務知識](../../../write-business-knowledge/assets/examples/deadline-obligation.md)

## 残す事実と時点

現在の申請の状態、担当部署、承認待ちの段階と期限を残せば、次に判断できる役職と最終結果を答えられる。承認時点は調達への引渡しを後から照合するために残す。品目と金額は提出時の事実として保つ。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `purchase_requests` | 現在状態 | 承認待ちの担当役職と承認期限 |

## 論理テーブル

### `purchase_requests`

一行は提出済みの購買申請一件を表す。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `request_id` | 識別子 | PK | 申請番号 |
| `applicant` | 識別子 |  | 申請者の社員識別子 |
| `department` | 文字列 |  | 提出時の部署 |
| `item` | 文字列 |  | 品目 |
| `amount` | 円 |  | 申請金額 |
| `status` | 文字列 |  | 課長の承認待ち・部長の承認待ち・承認済み・差し戻し済み |
| `due_on` | 日付 |  | 現在の承認期限。決着後は値なし |
| `approved_at` | 日時 |  | 承認済みになった時点。承認済み以外は値なし |

## 保存の保証

#### 業務制約: 承認待ちの担当役職は一つ

承認の申出は確定済みの申請と申出時点の役職の割当てを根拠に判定する。期限の翌日0時には期限の到来を先に適用し、課長から部長への移行と新しい期限を同じ申請に確定する。承認が成立した場合は、受付と申請番号を返し、承認済みの状態と承認時点を一緒に残す。後から承認担当が元の申請番号と承認時点で引渡しを照合できる。照合期限を求めるには、これらの事実に加えて、承認日の翌営業日を確かめる必要がある。[状態不変条件1　承認待ちの担当役職は一つ](../../../write-business-knowledge/assets/examples/deadline-obligation.md)、[BDD-BC-001](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 営業日カレンダー | 課長の期限の翌日0時に適用する会社の営業日 | 範囲の外: [総務](../../../write-business-knowledge/assets/examples/deadline-obligation.md#営業日カレンダーと役職の割当て) |
| 役職の割当て | 提出時の所属部署で、承認または差し戻しの申出時に該当役職に就く人 | 範囲の外: [人事](../../../write-business-knowledge/assets/examples/deadline-obligation.md#判定時点) |

総務は期限を求める基準時点に適用できる営業日を、人事は申出時点に有効な役職を示す。確定には、その基準時点に対して有効と確認できた事実を使う。申出後に役職者が交代しても、判定に使うのは申出時点の割当てである。

担当者を確認できなければ申出を拒否する。部長の期限を確認できなければ、期限を伴う部長への移行は確定できない。この間も課長の期限は延びず、期限後の課長の申出を拒否する。[申請を判断する](../../../write-business-knowledge/assets/examples/deadline-obligation.md#申請を判断する)、[部長の承認期限を求められない場合](../../../write-business-knowledge/assets/examples/deadline-obligation.md#部長の承認期限を求められない場合)

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-002 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-003 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-004 |
| [BDD-BC-001](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-CDM-001 |

## 照合・決定待ち

**未決。** 部長の期限を確認できない間の担当と申請者への案内、およびカレンダー・役職割当ての遡及訂正を受けた確定済みの期限・判断の扱いは、購買承認の責任者の判断を待つ。訂正前の判断を説明する保証が決まれば、当時の役職やカレンダーの根拠をどこまで残すかが変わる。[部長の承認期限を求められない場合](../../../write-business-knowledge/assets/examples/deadline-obligation.md#部長の承認期限を求められない場合)、[遷移制約](../../../write-business-knowledge/assets/examples/deadline-obligation.md#遷移制約)

**未決。** 営業日の変更後に受領の照合期限を求め直す場合は、[業務連携の照合・決定待ち](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#照合決定待ち)で定めるカレンダーの適用時点に従う。

## 物理設計への申し送り

同じ申請の承認と期限到来を順序づけ、期限ちょうどに期限の到来が先になる保証を確保する。

## BDD

### [BDD-CDM-001] 期限の日の承認が現在の状態になる

```gherkin
Given: 田中（申請者の識別子はE-001）が2026年6月1日に総務部からP-0001を提出した。
And: P-0001は課長の承認待ちである。
And: P-0001の期限は2026年6月5日である。
And: 鈴木（E-002）は総務部の課長である。
When: 2026年6月5日 23:59に鈴木がP-0001を承認する。
Then: 承認済みの状態と2026年6月5日23:59の承認時点が一緒に確定する。
And: 鈴木に受付とP-0001を返す。
And: 品目は保たれる。
And: 金額は保たれる。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | 課長の承認待ち | 2026年6月5日 | ― |

**所与: 役職の割当て**

| 有効な時点 | 部署 | 役職 | 役職者 |
| --- | --- | --- | --- |
| 2026年6月5日 23:59 | 総務部 | 課長 | 鈴木（E-002） |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | **承認済み** | **―** | **2026年6月5日 23:59** |

### [BDD-CDM-002] 課長の期限の翌日には担当役職と期限が一緒に変わる

```gherkin
Given: P-0001は2026年6月5日の終わりまで課長の承認待ちである。
And: 2026年6月8日から2026年6月12日までが次の五営業日である。
When: 2026年6月6日 00:00の到来を適用する。
Then: P-0001は部長の承認待ちになる。
And: P-0001の期限は2026年6月12日になる。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | 課長の承認待ち | 2026年6月5日 | ― |

**所与: 営業日カレンダー**

| 基準時点 | 以後の最初の五営業日 |
| --- | --- |
| 2026年6月6日 00:00 | 2026年6月8日、9日、10日、11日、12日 |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | **部長の承認待ち** | **2026年6月12日** | ― |

### [BDD-CDM-003] 部長の期限の翌日には差し戻しになる

```gherkin
Given: P-0001は部長の承認待ちである。
And: P-0001の期限は2026年6月12日である。
When: 2026年6月13日 00:00の到来を適用する。
Then: P-0001の差し戻しが確定する。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | 部長の承認待ち | 2026年6月12日 | ― |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | **差し戻し済み** | **―** | ― |

### [BDD-CDM-004] 期限の翌日ちょうどに課長が承認しても成立しない

```gherkin
Given: 2026年6月6日 00:00の到来を適用済みである。
And: P-0001は部長の承認待ちである。
And: 鈴木（E-002）は総務部の課長である。
When: 同時刻の鈴木の承認の申出を判定する。
Then: 現在の担当者に該当しないとして拒否する。
And: P-0001の状態は保たれる。
And: P-0001の期限は保たれる。
NOTE: Rule: 申請を判断する（BDD-BK-004）
Reason: 期限の到来を先に適用したため、部長だけが担当する。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | 部長の承認待ち | 2026年6月12日 | ― |

**所与: 役職の割当て**

| 有効な時点 | 部署 | 役職 | 役職者 |
| --- | --- | --- | --- |
| 2026年6月6日 00:00 | 総務部 | 課長 | 鈴木（E-002） |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on | approved_at |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P-0001 | E-001 | 総務部 | 机 | 20000 | 部長の承認待ち | 2026年6月12日 | ― |
