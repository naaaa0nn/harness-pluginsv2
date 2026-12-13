# 購買申請の承認結果と調達の回答の照会

申請者は同じ申請番号で承認結果と調達の回答をそれぞれ確かめる。P-0001 では、田中は承認済みを確かめれば承認結果を知る目的を果たす。その後、調達の回答で発注可否を確かめる。[BDD-UJ-002](../../../write-use-case/assets/examples/waiting-through-deadline.md)、[到達の確認と回答期限](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#到達の確認と回答期限)

## 取得仕様

### 自分の購買申請の承認結果を確認する

申請番号と申請者で一件を特定し、確認時点の承認状態と、承認待ちの場合の承認期限を返す。承認の確定直後に照会した場合は、その確定を含む答えが必要である。必要な確定まで読めることを確認できない間は、確認待ちを返す。

### 自分の承認済み申請に対する調達の回答を確認する

同じ申請番号と申請者で承認済みの申請一件を特定する。確認時点までの調達の受領と回答から、[到達の確認と回答期限](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#到達の確認と回答期限)に従って結果を返す。

| 確認時点までの確定事実 | 調達の結果 | 一緒に返す項目 |
| --- | --- | --- |
| 調達の受領がないことを確認できた | 未受領 | ― |
| 受領済み、未回答、回答期限内 | 回答待ち | 回答期限 |
| 受領済み、未回答、回答期限を経過 | 期限違反 | 回答期限 |
| 発注可能の回答が確認できた | 発注可能 | 発注予定日 |
| 発注不可の回答が確認できた | 発注不可 | 発注不可の理由 |

たとえば P-0001 は、2026年6月8日09:00の受領前に未受領を確認できれば「未受領」となる。受領後、6月9日の終わりまでは未回答なら「回答待ち」であり、そのまま6月10日00:00を迎えれば「期限違反」となる。

回答がある場合は回答時点と回答期限を照合すれば、期限後の回答も区別できる。必要な確定まで読めたか不明な場合は確認待ちとする。読み取りの遅れで行が見つからない場合を、未受領や未回答の根拠にはできない。どちらの照会も業務状態を変えない。

## 読み取り元と実現可否

承認結果は `purchase_requests` の `request_id` と `applicant` で対象を特定し、`status` と `due_on` から導く。調達の回答を確認するときは、その申請が承認済みであることを確かめ、同じ `request_id` の `procurement_receipts` を読む。受領の有無は行の有無と `received_at`、回答の有無は `answered_at`、回答内容は `decision` と対応する `planned_order_on` または `refusal_reason` で確かめる。日付と時刻は日本時間で扱い、回答期限の日の終わりを過ぎたかは確認時点と `reply_due_on` を比べる。

両方の読み取り元が判定に必要な確定まで含む場合に、調達の結果を導ける。列の値だけでは、どの確定まで含むかは判定できない。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `purchase_requests` | [購買申請の承認の永続化](../../../write-persistence/assets/examples/current-approval-state.md) |
| `procurement_receipts` | [購買申請の受領と回答の永続化](../../../write-persistence/assets/examples/procurement-receipt-obligation.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-UJ-002](../../../write-use-case/assets/examples/waiting-through-deadline.md) | BDD-QDM-001、BDD-QDM-002 |
| [BDD-BC-003](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-QDM-003 |
| [到達の確認と回答期限](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#到達の確認と回答期限) | BDD-QDM-004 |

## 照合・決定待ち

- **要照合。** 承認、受領、回答の必要な確定を読み取り元が含むと確認する方法は、読み取り元の持ち主に確かめる。
- **未決。** 遡及訂正後の期限、承認結果、調達の回答は、各判断の持ち主が訂正の扱いを決めてから取得仕様を定める。[承認の遷移制約](../../../write-business-knowledge/assets/examples/deadline-obligation.md#遷移制約)、[調達の照合・決定待ち](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#照合決定待ち)

## 物理設計への申し送り

確認に必要な確定まで読み取れたことを判定できるようにする。調達の結果を導くときは、同じ申請番号と確認時点で両方の読み取り元を照合できるようにする。

## BDD

### [BDD-QDM-001] 確定した承認結果を確かめられる

```gherkin
Given: 田中のP-0001の承認は2026年6月5日23:59に確定し、読み取り元はその確定を含む。
When: 田中が承認確定の直後にP-0001の承認結果を照会する。
Then: 承認済みを返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status | due_on |
| --- | --- | --- | --- |
| P-0001 | 田中 | 承認済み | ― |

**取得結果**

| 申請番号 | 確認結果 | 承認期限 |
| --- | --- | --- |
| P-0001 | 承認済み | ― |

### [BDD-QDM-002] 承認の確定まで読めなければ確認待ちを返す

```gherkin
Given: 田中のP-0001の承認は2026年6月5日23:59に確定したが、読み取り元はその直前までの確定だけを含む。
When: 田中が承認確定の直後にP-0001の承認結果を照会する。
Then: 確認待ちを返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status | due_on |
| --- | --- | --- | --- |
| P-0001 | 田中 | 課長の承認待ち | 2026年6月5日 |

**取得結果**

| 申請番号 | 確認結果 | 承認期限 |
| --- | --- | --- |
| P-0001 | 確認待ち | ― |

### [BDD-QDM-003] 承認済みのP-0001に調達が発注不可と回答した場合

```gherkin
Given: 田中のP-0001は2026年6月5日23:59に承認済みになり、調達が2026年6月8日09:00に受領した。回答期限は2026年6月9日の終わりで、調達が同日12:00に発注不可と回答した。読み取り元は確認時点までの確定を含む。
When: 田中が2026年6月9日12:01にP-0001の調達の回答を照会する。
Then: 発注不可とその理由を返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status |
| --- | --- | --- |
| P-0001 | 田中 | 承認済み |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | 2026年6月9日 12:00 | 発注不可 | ― | 仕入先が机を取り扱っていない |

**取得結果**

| 申請番号 | 調達の結果 | 発注予定日 | 発注不可の理由 |
| --- | --- | --- | --- |
| P-0001 | 発注不可 | ― | 仕入先が机を取り扱っていない |

### [BDD-QDM-004] 承認済みのP-0001に調達が発注可能と回答した場合

```gherkin
Given: 田中のP-0001は2026年6月5日23:59に承認済みになり、調達が2026年6月8日09:00に受領した。回答期限は2026年6月9日の終わりで、調達が同日12:00に発注可能と回答した。読み取り元は確認時点までの確定を含む。
When: 田中が2026年6月9日12:01にP-0001の調達の回答を照会する。
Then: 発注可能と発注予定日を返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | applicant | status |
| --- | --- | --- |
| P-0001 | 田中 | 承認済み |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | 2026年6月9日 12:00 | 発注可能 | 2026年6月10日 | ― |

**取得結果**

| 申請番号 | 調達の結果 | 発注予定日 | 発注不可の理由 |
| --- | --- | --- | --- |
| P-0001 | 発注可能 | 2026年6月10日 | ― |
