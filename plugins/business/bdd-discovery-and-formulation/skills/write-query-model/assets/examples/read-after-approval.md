# 購買申請の承認結果と調達の回答のクエリ

業務領域ID: `PURCHASE-APPROVAL`

申請者は同じ申請番号で承認結果と調達の回答をそれぞれ確かめる。P-0001 では、田中は承認済みを確かめれば承認結果を知る目的を果たす。その後、調達の回答で発注可否を確かめる。[BDD-PURCHASE-APPROVAL-010](../../../write-use-case/assets/examples/waiting-through-deadline.md)、[到達の確認と回答期限](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#到達の確認と回答期限)

## 取得仕様

### 自分の購買申請の承認結果を確認する

申請番号と申請者の識別子で一件を特定し、確認時点の承認状態と、承認待ちの場合の承認期限を返す。承認の確定直後に取得を求めた場合は、その確定を含む答えが必要である。必要な確定まで読めたか不明な間は確認待ちを返す。必要な確定を読んだ結果、該当する番号がないか申請者が一致しなければ、対象外として承認状態や期限を返さない。

### 自分の承認済み申請に対する調達の回答を確認する

同じ申請番号と申請者の識別子で承認済みの申請一件を特定する。必要な確定を読んだ結果、該当する番号がない、申請者が一致しない、または承認済みでない場合は対象外として調達の回答を返さない。対象となる申請は、確認時点までに確定した受領と回答から、[到達の確認と回答期限](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#到達の確認と回答期限)に従って結果を返す。

| 確認時点までの確定事実 | 調達の結果 | 一緒に返す項目 |
| --- | --- | --- |
| 受領と期限の組が確定していない | 受領を確認できていない | ― |
| 受領済み、未回答、回答期限内 | 回答待ち | 回答期限 |
| 受領済み、未回答、回答期限を経過 | 期限違反 | 回答期限 |
| 発注可能の回答が確認できた | 発注可能 | 発注予定日、回答期限、回答が確認可能になった時点 |
| 発注不可の回答が確認できた | 発注不可 | 発注不可の理由、回答期限、回答が確認可能になった時点 |

受領を確認できていない場合、承認担当が同じ申請番号で調達に照合する。未受領と確かめられるのは、その照合で調達の未受領を確認したときである。[BDD-PURCHASE-APPROVAL-005](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)

たとえば P-0001 を2026年6月8日09:00に受領し、6月9日の終わりまで回答がなければ、期限内は「回答待ち」、6月10日00:00からは「期限違反」となる。その後に回答した場合は、回答内容と、期限までに回答を確認できなかった事実の両方を確かめられる。

必要な確定まで読めたか不明な場合は確認待ちとする。どちらのクエリも業務状態を変えない。

## 読み取り元と実現可否

承認結果は `purchase_requests` の `request_id` と `applicant` で対象を特定し、`status` と `due_on` から導く。調達の回答を確認するときは、その申請が承認済みであることを確かめ、同じ `request_id` の `procurement_receipts` を読む。行があれば `received_at` と `reply_due_on` から受領と期限の組を読み、`answered_at` から回答の有無を確かめる。回答内容は `decision` と対応する `planned_order_on` または `refusal_reason` で確かめる。

日付と時刻は日本時間で扱う。期限の履行は、回答済みなら `answered_at`、未回答なら確認時点を `reply_due_on` の日の終わりと比べて判定する。両方の読み取り元が必要な確定を含んでいても、受領行の欠落から分かるのは、受領と期限の組が確定していないことまでである。読み取り元がどの確定まで含むかは列の値と別に確かめる。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `purchase_requests` | [購買申請の承認の永続化](../../../write-persistence/assets/examples/current-approval-state.md) |
| `procurement_receipts` | [購買申請の受領と回答の永続化](../../../write-persistence/assets/examples/procurement-receipt-obligation.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-PURCHASE-APPROVAL-010](../../../write-use-case/assets/examples/waiting-through-deadline.md) | BDD-PURCHASE-APPROVAL-018、BDD-PURCHASE-APPROVAL-019 |
| [BDD-PURCHASE-APPROVAL-005](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-PURCHASE-APPROVAL-020 |
| [BDD-PURCHASE-APPROVAL-006](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-PURCHASE-APPROVAL-021、BDD-PURCHASE-APPROVAL-022 |
| [BDD-PURCHASE-APPROVAL-007](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-PURCHASE-APPROVAL-023 |

## 照合・決定待ち

- **要照合。** 承認、受領、回答の必要な確定を読み取り元が含むと確認する方法は、読み取り元の持ち主に確かめる。
- **未決。** 遡及訂正後の期限、承認結果、調達の回答は、各判断の持ち主が訂正の扱いを決めてから取得仕様を定める。[承認の遷移制約](../../../write-business-knowledge/assets/examples/deadline-obligation.md#遷移制約)、[調達の照合・決定待ち](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#照合決定待ち)

## 物理設計への申し送り

確認に必要な確定まで読み取れたことを判定できるようにする。調達の結果を導くときは、同じ申請番号と確認時点で両方の読み取り元を照合できるようにする。

## BDD

### [BDD-PURCHASE-APPROVAL-018] 確定した承認結果を確かめられる

```gherkin
Given: 田中（申請者の識別子はE-001）のP-0001の承認は2026年6月5日23:59に確定した。
And: 読み取り元は、その確定を含む。
When: 田中が承認確定の直後にP-0001の承認結果の取得を求める。
Then: 承認済みを返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status | due_on |
| --- | --- | --- | --- |
| P-0001 | E-001 | 承認済み | ― |

**取得結果**

| 申請番号 | 確認結果 | 承認期限 |
| --- | --- | --- |
| P-0001 | 承認済み | ― |

### [BDD-PURCHASE-APPROVAL-019] 承認の確定まで読めなければ確認待ちを返す

```gherkin
Given: 田中（申請者の識別子はE-001）のP-0001の承認は2026年6月5日23:59に確定した。
And: 読み取り元は、その直前までの確定だけを含む。
When: 田中が承認確定の直後にP-0001の承認結果の取得を求める。
Then: 確認待ちを返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status | due_on |
| --- | --- | --- | --- |
| P-0001 | E-001 | 課長の承認待ち | 2026年6月5日 |

**取得結果**

| 申請番号 | 確認結果 | 承認期限 |
| --- | --- | --- |
| P-0001 | 確認待ち | ― |

### [BDD-PURCHASE-APPROVAL-020] 受領行がなければ受領を確認できていないと返す

```gherkin
Given: 田中（申請者の識別子はE-001）のP-0001は2026年6月5日23:59に承認済みになった。
And: 両方の読み取り元は確認時点までの確定を含む。
And: P-0001の受領行はない。
When: 田中が2026年6月8日09:01にP-0001の調達の回答の取得を求める。
Then: 受領を確認できていないと返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status |
| --- | --- | --- |
| P-0001 | E-001 | 承認済み |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |  |  |

**取得結果**

| 申請番号 | 調達の結果 | 発注予定日 | 発注不可の理由 | 回答期限 | 回答が確認可能になった時点 |
| --- | --- | --- | --- | --- | --- |
| P-0001 | 受領を確認できていない | ― | ― | ― | ― |

### [BDD-PURCHASE-APPROVAL-021] 回答がないまま期限の翌日0時を迎えたら期限違反を返す

```gherkin
Given: 田中（申請者の識別子はE-001）のP-0001は承認済みになった。
And: 調達は2026年6月8日09:00に受領した。
And: 回答期限は2026年6月9日の終わりである。
And: 両方の読み取り元は確認時点までの確定を含む。
And: 回答はない。
When: 田中が2026年6月10日00:00にP-0001の調達の回答の取得を求める。
Then: 期限違反を返す。
And: 回答期限を返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status |
| --- | --- | --- |
| P-0001 | E-001 | 承認済み |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | ― | ― | ― | ― |

**取得結果**

| 申請番号 | 調達の結果 | 発注予定日 | 発注不可の理由 | 回答期限 | 回答が確認可能になった時点 |
| --- | --- | --- | --- | --- | --- |
| P-0001 | 期限違反 | ― | ― | 2026年6月9日 | ― |

### [BDD-PURCHASE-APPROVAL-022] 期限後に発注可能と回答しても期限違反が分かる

```gherkin
Given: 田中（申請者の識別子はE-001）のP-0001は2026年6月5日23:59に承認済みになった。
And: 調達が2026年6月8日09:00に受領した。
And: 回答期限は2026年6月9日の終わりである。
And: 発注可能との回答が2026年6月10日09:00に確認可能になった。
And: 両方の読み取り元は確認時点までの確定を含む。
When: 田中が2026年6月10日09:01にP-0001の調達の回答の取得を求める。
Then: 発注可能を返す。
And: 発注予定日を返す。
And: 回答期限を返す。
And: 回答が確認可能になった時点を返す。
And: 回答が期限後だったと分かる。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status |
| --- | --- | --- |
| P-0001 | E-001 | 承認済み |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | 2026年6月10日 09:00 | 発注可能 | 2026年6月10日 | ― |

**取得結果**

| 申請番号 | 調達の結果 | 発注予定日 | 発注不可の理由 | 回答期限 | 回答が確認可能になった時点 |
| --- | --- | --- | --- | --- | --- |
| P-0001 | 発注可能 | 2026年6月10日 | ― | 2026年6月9日 | 2026年6月10日 09:00 |

### [BDD-PURCHASE-APPROVAL-023] 承認済みのP-0001に調達が発注不可と回答した場合

```gherkin
Given: 田中（申請者の識別子はE-001）のP-0001は2026年6月5日23:59に承認済みになった。
And: 調達が2026年6月8日09:00に受領した。
And: 回答期限は2026年6月9日の終わりである。
And: 調達が同日12:00に発注不可と回答した。
And: 読み取り元は確認時点までの確定を含む。
When: 田中が2026年6月9日12:01にP-0001の調達の回答の取得を求める。
Then: 発注不可を返す。
And: その理由を返す。
And: 回答期限を返す。
And: 回答が確認可能になった時点を返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status |
| --- | --- | --- |
| P-0001 | E-001 | 承認済み |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | 2026年6月9日 12:00 | 発注不可 | ― | 仕入先が机を取り扱っていない |

**取得結果**

| 申請番号 | 調達の結果 | 発注予定日 | 発注不可の理由 | 回答期限 | 回答が確認可能になった時点 |
| --- | --- | --- | --- | --- | --- |
| P-0001 | 発注不可 | ― | 仕入先が机を取り扱っていない | 2026年6月9日 | 2026年6月9日 12:00 |
