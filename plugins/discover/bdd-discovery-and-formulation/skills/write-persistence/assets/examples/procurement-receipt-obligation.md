# 購買申請の受領と回答の永続化

調達は受領と回答期限を一緒に確定し、同じ申請番号で回答義務と履行の事実を確かめ直せるようにする。[到達の確認と回答期限](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#到達の確認と回答期限)

## 残す事実と時点

申請番号ごとに、受領した時点と、その受領で生じた回答期限を残す。回答を申請者が確認できるようになったら、可否、必要な理由または予定日、その回答が確認可能になった時点を残す。期限と回答時点を比べれば、調達が期限を守ったか分かる。[BDD-BC-002](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `procurement_receipts` | 現在状態 | 受領に伴う回答義務とその履行を同じ申請で確かめる |

## 論理テーブル

### `procurement_receipts`

一行は申請一件について調達が回答期限とともに確定した受領を表す。行がなければ、受領と期限の組を確認できない。未到達でも、受領の確認後に期限を求められず確定を保留したときでも、確定前に中断したときでも行は残らない。日時は日本時間で扱う。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `request_id` | 識別子 | PK、FK | 受領した購買申請の番号。参照先は `purchase_requests.request_id` |
| `received_at` | 日時 |  | 調達が受領を確認した時点 |
| `reply_due_on` | 日付 |  | 回答期限の日付。この日の終わりまでに回答する |
| `answered_at` | 日時 |  | 申請者が回答を確認できるようになった時点。未回答なら値なし |
| `decision` | 文字列 |  | 発注可能または発注不可。未回答なら値なし |
| `planned_order_on` | 日付 |  | 発注可能の場合の発注予定日。それ以外は値なし |
| `refusal_reason` | 文字列 |  | 発注不可の場合の理由。それ以外は値なし |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `purchase_requests` | `procurement_receipts` | 1 対 0..1 | 購買申請一件について調達が確定した受領 |

| 参照するテーブル | 読む列 | 持ち主の資料 |
| --- | --- | --- |
| `purchase_requests` | `request_id`、`status`、`approved_at` | [購買申請の承認の永続化](current-approval-state.md) |

## 保存の保証

#### 業務制約: 調達の受領と回答期限は同時に確定する

調達は同じ申請番号の確定済みの承認を根拠に受領を確認する。受領時に適用できる営業日カレンダーで回答期限を求め、受領時点と回答期限を一緒に確定する。確定前に中断すれば受領と期限のどちらも残らず、承認担当は元の申請番号と承認時点から照合を続けられる。確定後に応答が途切れても、同じ申請番号から元の受領と期限を確かめられる。成立時には受付と申請番号を返す。[BDD-BC-001](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)、[BDD-BC-004](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)

#### 業務制約: 申請者が確認できる回答の事実をそろえる

回答を確認できるようにする操作では、受領済みの同じ申請に対して、可否と回答時点を、発注予定日または発注不可の理由とともに確定する。回答が確定するまで、受領時点と期限を根拠に調達が対応を続ける。照会は期限や回答を更新しない。成立時には受付と申請番号を返す。[BDD-BC-002](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)、[BDD-BC-003](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md)

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 営業日カレンダー | 受領時に適用する会社の翌営業日 | 範囲の外: [総務](../../../write-business-knowledge/assets/examples/deadline-obligation.md#営業日カレンダーと役職の割当て) |

受領と期限の確定には、受領時点に適用できる営業日を使う。確定までにカレンダーが更新された場合も受領時点に有効な値を確かめる。翌営業日を確認できなければ一組の確定を保留する。その間の業務上の担当と案内は業務連携の未決に従う。

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [BDD-BC-004](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-CDM-001、BDD-CDM-002、BDD-CDM-004 |
| [BDD-BC-001](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-CDM-002 |
| [BDD-BC-003](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | BDD-CDM-003 |
| [BDD-BC-002](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md) | クエリデータモデル |

## 照合・決定待ち

**未決。** カレンダーを確認できない場合の案内、受領日・営業日・回答の訂正、引渡しの再送条件は、承認担当と調達の判断を待つ。訂正前後の期限や回答を説明する保証が決まれば、残す事実が変わる。[業務連携の照合・決定待ち](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#照合決定待ち)

## 物理設計への申し送り

受領時点だけが残る途中状態と、回答時点と回答内容が別々に見える途中状態を防ぐ。回答が申請者に確認可能になった時点を、内部で可否を判断した時点と区別できるようにする。

## BDD

### [BDD-CDM-001] 受領と回答期限が一緒に確定する

```gherkin
Given: P-0001の承認が2026年6月5日23:59に確定した。
And: 調達の受領は未確定である。
And: 営業日カレンダーで2026年6月8日の翌営業日は2026年6月9日である。
When: 2026年6月8日09:00に調達がP-0001の受領を確認する。
Then: 受領時点と回答期限の2026年6月9日が一緒に確定する。
And: 調達に受付とP-0001を返す。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |  |  |

**所与: 営業日カレンダー**

| 受領日 | 翌営業日 |
| --- | --- |
| 2026年6月8日 | 2026年6月9日 |

**After**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| **P-0001** | **2026年6月8日 09:00** | **2026年6月9日** | ― | ― | ― | ― |

### [BDD-CDM-002] 受領の確定前に中断しても元の申請で照合できる

```gherkin
Given: P-0001の承認が2026年6月5日23:59に確定した。
And: 営業日カレンダーで2026年6月8日の翌営業日は2026年6月9日である。
And: 調達は受領と期限を確定しようとしている。
When: 2026年6月8日09:00の受領確認が確定前に中断する。
Then: 受領は確定しない。
And: 期限は確定しない。
And: 承認担当はP-0001と承認時点を根拠に調達の受領を照合できる。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |  |  |

**所与: 営業日カレンダー**

| 受領日 | 翌営業日 |
| --- | --- |
| 2026年6月8日 | 2026年6月9日 |

**After**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |  |  |

### [BDD-CDM-003] 発注不可の回答内容と確認可能になった時点が一緒に確定する

```gherkin
Given: P-0001は承認済みである。
And: 調達は2026年6月8日09:00に受領した。
And: 回答期限は2026年6月9日の終わりである。
And: 仕入先が机を取り扱っていないと調達が確かめた。
And: 回答はまだない。
When: 2026年6月9日12:00に調達がP-0001の発注不可の理由を田中に示す。
Then: 発注不可が確定する。
And: 理由が確定する。
And: 回答が確認可能になった時点が確定する。
And: 調達に受付とP-0001を返す。
And: P-0001の承認済みは保たれる。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | ― | ― | ― | ― |

**After**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | **2026年6月9日 12:00** | **発注不可** | ― | **仕入先が机を取り扱っていない** |

### [BDD-CDM-004] 受領が確定した後で応答を失っても元の期限を確かめられる

```gherkin
Given: P-0001の受領時点は2026年6月8日09:00で確定した。
And: P-0001の回答期限は2026年6月9日の終わりで確定した。
And: 回答はまだない。
And: 承認担当への受領の応答は届いていない。
When: 受領の確定後に承認担当への応答が途切れる。
Then: 受領と期限の事実は一組のままである。
And: 承認担当はP-0001で元の受領時点を確かめられる。
And: 承認担当はP-0001で元の回答期限を確かめられる。
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | ― | ― | ― | ― |

**After**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | 承認済み | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | ― | ― | ― | ― |
