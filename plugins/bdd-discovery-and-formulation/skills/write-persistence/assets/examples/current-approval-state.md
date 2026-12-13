# 購買申請の承認の永続化

担当者は購買申請について、現在判断できる役職と期限に従って承認・差し戻しを確定する。[購買申請の業務知識](../../../write-business-knowledge/assets/examples/deadline-obligation.md)

## 残す事実と時点

現在の申請の状態、担当部署、承認待ちの段階と期限を残せば、次に判断できる役職と最終結果を答えられる。品目と金額は提出時の事実として保つ。各段階で使った過去の状態やカレンダーの復元はこの保証の対象外である。

| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- | --- |
| リソース系 | 業務 | `purchase_requests` | 現在状態 | 承認待ちの担当役職と承認期限 |

## 論理テーブル

### `purchase_requests`

一行は提出済みの購買申請一件を表す。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `request_id` | 識別子 | PK | 申請番号 |
| `applicant` | 文字列 |  | 申請者 |
| `department` | 文字列 |  | 提出時の部署 |
| `item` | 文字列 |  | 品目 |
| `amount` | 円 |  | 申請金額 |
| `status` | 文字列 |  | 課長の承認待ち・部長の承認待ち・承認済み・差し戻し済み |
| `due_on` | 日付 |  | 現在の承認期限。確定後は値なし |

## 保存の保証

#### 業務制約: 承認待ちの担当役職は一つ

承認の申出は確定済みの申請と申出時点の役職の割当てを根拠に判定する。新しい期限を定めるときは[営業日カレンダー](../../../write-business-knowledge/assets/examples/deadline-obligation.md#営業日カレンダーと役職の割当て)から営業日を数える。期限の翌日0時には期限の到来を先に適用し、課長から部長への移行と新しい期限を同じ申請に確定する。期限を過ぎた課長の申出には権限がないと返す。承認が成立した場合は受付と申請番号を返す。[状態不変条件1　承認待ちの担当役職は一つ](../../../write-business-knowledge/assets/examples/deadline-obligation.md)

## 根拠とBDDの対応

| 業務知識のBDD | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-002 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-003 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/deadline-obligation.md) | BDD-CDM-004 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

同じ申請の承認と期限到来を順序づけ、期限ちょうどに期限の到来が先になる保証を確保する。

## BDD

### [BDD-CDM-001] 期限の日の承認が現在の状態になる

```gherkin
Given: 田中が2026年6月1日に総務部から提出したP-0001は2026年6月5日が期限で、鈴木は総務部の課長である。
When: 2026年6月5日 23:59に鈴木がP-0001を承認する。
Then: 承認が確定し、鈴木に受付とP-0001を返す。品目と金額は保つ。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | 課長の承認待ち | 2026年6月5日 |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | **承認済み** | **―** |

### [BDD-CDM-002] 課長の期限の翌日には担当役職と期限が一緒に変わる

```gherkin
Given: P-0001は2026年6月5日の終わりまで課長の承認待ちで、2026年6月8日から2026年6月12日までが次の五営業日である。
When: 2026年6月6日 00:00の到来を適用する。
Then: P-0001は部長の承認待ちになり、期限は2026年6月12日になる。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | 課長の承認待ち | 2026年6月5日 |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | **部長の承認待ち** | **2026年6月12日** |

### [BDD-CDM-003] 部長の期限の翌日には差し戻しになる

```gherkin
Given: P-0001は部長の承認待ちで、期限は2026年6月12日である。
When: 2026年6月13日 00:00の到来を適用する。
Then: P-0001の差し戻しが確定する。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | 部長の承認待ち | 2026年6月12日 |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | **差し戻し済み** | **―** |

### [BDD-CDM-004] 期限の翌日ちょうどに課長が承認しても成立しない

```gherkin
Given: 2026年6月6日 00:00の到来を適用済みで、P-0001は部長の承認待ちである。鈴木は総務部の課長である。
When: 同時刻の鈴木の承認の申出を判定する。
Then: 現在の担当者に該当しないとして拒否し、P-0001の状態と期限を保つ。
NOTE: Rule: 承認待ちの担当役職は一つ
Reason: 期限の到来を先に適用したため、部長だけが担当する。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | 部長の承認待ち | 2026年6月12日 |

**After**

**`purchase_requests`**

| request_id | applicant | department | item | amount | status | due_on |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 田中 | 総務部 | 机 | 20000 | 部長の承認待ち | 2026年6月12日 |
