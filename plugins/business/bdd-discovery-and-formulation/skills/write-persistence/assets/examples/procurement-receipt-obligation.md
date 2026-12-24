# 購買申請の受領と回答の永続化

業務領域ID: `PROCUREMENT-RECEIPT`

調達は、受領と回答期限を一緒に確定する。
同じ申請番号で、回答の義務と履行の事実を確かめ直せる。

約束は [到達の確認と回答期限](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#到達の確認と回答期限) が持つ。

## 残す事実と時点

申請番号ごとに、受領した時点と、その受領で生じた回答期限を残す。
回答を申請者が確認できるようになったら、可否、理由か予定日、確認できるようになった時点を残す。
期限と回答の時点を比べれば、調達が期限を守ったか分かる。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `procurement_receipts` | 現在状態 | 受領に伴う回答義務とその履行を同じ申請で確かめる |

受領は、受領の時点と回答期限を一緒に確定するか、何も残さない。

```mermaid
flowchart TD
    req["調達が受領を確認する"] --> day{"受領の時点の<br/>翌営業日を確かめられるか"}
    day -->|"確かめられる"| done["一緒に確定する<br/>・受領の時点<br/>・回答期限"]
    day -->|"確かめられない"| hold["保留する<br/>（何も残さない）"]
    req -->|"確定の前に中断する"| none["何も残さない<br/>（承認から照合を続けられる）"]
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    classDef failed fill:#2e1216,stroke:#ff1f2a,color:#f2f2f2,stroke-width:2px,stroke-dasharray:5 3
    classDef done fill:#153126,stroke:#85cfa6,color:#f2f2f2,stroke-width:2px
    classDef waiting fill:#3a2f0b,stroke:#e3c25a,color:#f2f2f2,stroke-width:2px
    class req,day normal
    class done done
    class hold waiting
    class none failed
```

## 論理テーブル

### `procurement_receipts`

一行は、申請一件について調達が回答期限とともに確定した受領である。
行が無ければ、受領と期限の組は確かめられない。
日時は日本時間で扱う。

`decision` の値は[到達の確認と回答期限の約束](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#約束)にある調達の回答から来る。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `request_id` | text | 不可 | PK、FK | 受領した購買申請の番号 |
| `received_at` | timestamptz | 不可 |  | 調達が受領を確認した時点 |
| `reply_due_on` | date | 不可 |  | 回答期限。この日の終わりまでに回答する |
| `answered_at` | timestamptz | 可 |  | 申請者が回答を確認できるようになった時点。未回答なら NULL |
| `decision` | text | 可 |  | 発注の可否。未回答なら NULL。値：`orderable`（発注可能）、`not_orderable`（発注不可） |
| `planned_order_on` | date | 可 |  | 発注可能の場合の発注予定日。それ以外は NULL |
| `refusal_reason` | text | 可 |  | 発注不可の場合の理由。それ以外は NULL |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `purchase_requests` | `procurement_receipts` | 1 対 0..1 | 購買申請一件について調達が確定した受領 |

| 参照するテーブル | 読む列 | 持ち主の資料 |
| --- | --- | --- |
| `purchase_requests` | `request_id`、`status`、`approved_at` | [購買申請の承認の永続化](current-approval-state.md) |

購買申請は、受領を持たないか、一つだけ持つ。
購買申請は、[購買申請の承認の永続化](current-approval-state.md)が持つ。

```mermaid
erDiagram
    purchase_requests ||--o| procurement_receipts : "購買申請一件について調達が確定した受領"
    procurement_receipts {
        text request_id PK, FK "受領した購買申請の番号"
        timestamptz received_at "調達が受領を確認した時点"
        date reply_due_on "回答期限。この日の終わりまでに回答する"
        timestamptz answered_at "NULL可。申請者が回答を確認できるようになった時点。未回答なら NULL"
        text decision "NULL可。発注の可否。未回答なら NULL"
        date planned_order_on "NULL可。発注可能の場合の発注予定日。それ以外は NULL"
        text refusal_reason "NULL可。発注不可の場合の理由。それ以外は NULL"
    }
    purchase_requests["purchase_requests（参照: 購買申請の承認の永続化）"] {
        text request_id PK "申請番号"
        text status "承認の段階"
        timestamptz approved_at "NULL可。承認済みになった時点。承認済みでなければ NULL"
    }
```

## 保存の保証

#### 業務制約: 調達の受領と回答期限は同時に確定する

調達は、同じ申請番号の確定した承認を根拠に受領を確認する。
受領の時点に適用できる営業日カレンダーで回答期限を求め、受領の時点と一緒に確定する（BDD-PROCUREMENT-RECEIPT-001）。
成立すれば、受付と申請番号を返す。

確定の前に中断すれば、受領も期限も残らない。
承認担当は、元の申請番号と承認の時点から照合を続けられる（BDD-PROCUREMENT-RECEIPT-002）。
確定の後に応答が途切れても、同じ申請番号から元の受領と期限を確かめられる（BDD-PROCUREMENT-RECEIPT-004）。

#### 業務制約: 申請者が確認できる回答の事実をそろえる

回答は、受領済みの同じ申請に、可否と回答の時点を、発注予定日か発注不可の理由とともに確定する（BDD-PROCUREMENT-RECEIPT-003）。
成立すれば、受付と申請番号を返す。

回答が確定するまでは、受領の時点と期限を根拠に調達が対応を続ける。
クエリは、期限も回答も変えない。

### 操作が重なったとき

重なった受領・回答の結果は、どれかの順に一つずつ確定した結果と同じにする。
確定していない受領は、回答の判定に使わない。

業務連携は確認の順を約束していないので、どちらが先に確定するかは約束しない。

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
| --- | --- | --- |
| 同じ申請の受領がまだ無いこと | 確定の時点の受領で判定し直す | 未決 |
| 同じ申請の回答がまだ無いこと | 確定の時点の回答で判定し直す | 未決 |

同じ申請の受領と回答は、一組ずつしか確定しない。
後から確定する受領・回答を、重複とみなすか訂正とみなすかは未決なので、BDD はその答えを待つ。

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 営業日カレンダー | 受領時に適用する会社の翌営業日 | 範囲の外: [総務](../../../write-business-knowledge/assets/examples/deadline-obligation.md#営業日カレンダーと役職の割当て) |

受領と期限の確定には、受領の時点に適用できる営業日を使う。
翌営業日を確かめられなければ、一組の確定を保留する。
その間の担当と案内は、業務連携の未決に従う。

## 照合・決定待ち

**未決。**
カレンダーを確かめられない場合の案内。
受領日・営業日・回答の訂正と、引渡しの再送の条件。
承認担当と調達の判断を待つ（[業務連携の照合・決定待ち](../../../write-business-collaboration/assets/examples/receipt-and-deadline.md#照合決定待ち)）。

訂正の扱いが決まれば、重なった後の受領・回答に返す結果と、それを確かめる BDD が決まる。
訂正前後の期限や回答を説明する保証が決まれば、残す事実も変わる。

## 物理設計への申し送り

- 受領の時点だけが残る途中の状態を作らないこと
- 回答の時点と回答の内容が、別々に見える途中の状態を作らないこと
- 申請者が回答を確認できるようになった時点を、内部で可否を判断した時点と区別できること
- [操作が重なったとき](#操作が重なったとき)の表のとおりの結果になること

## BDD

### [BDD-PROCUREMENT-RECEIPT-001] 受領と回答期限が一緒に確定する

```gherkin
Given: P-0001の承認が2026年6月5日23:59に確定した
And: 調達の受領は未確定である
And: 営業日カレンダーで2026年6月8日の翌営業日は2026年6月9日である
When: 2026年6月8日09:00に調達がP-0001の受領を確認する
Then: 受領時点と回答期限の2026年6月9日が一緒に確定する
And: 調達に受付とP-0001を返す
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | approved | 2026年6月5日 23:59 |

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
| P-0001 | approved | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| **P-0001** | **2026年6月8日 09:00** | **2026年6月9日** | ― | ― | ― | ― |

### [BDD-PROCUREMENT-RECEIPT-002] 受領の確定前に中断しても元の申請で照合できる

```gherkin
Given: P-0001の承認が2026年6月5日23:59に確定した
And: 営業日カレンダーで2026年6月8日の翌営業日は2026年6月9日である
And: 調達は受領と期限を確定しようとしている
When: 2026年6月8日09:00の受領確認が確定前に中断する
Then: 受領は確定しない
And: 期限は確定しない
And: 承認担当はP-0001と承認時点を根拠に調達の受領を照合できる
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | approved | 2026年6月5日 23:59 |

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
| P-0001 | approved | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |  |  |

### [BDD-PROCUREMENT-RECEIPT-003] 発注不可の回答内容と確認可能になった時点が一緒に確定する

```gherkin
Given: P-0001は承認済みである
And: 調達は2026年6月8日09:00に受領した
And: 回答期限は2026年6月9日の終わりである
And: 仕入先が机を取り扱っていないと調達が確かめた
And: 回答はまだない
When: 2026年6月9日12:00に調達がP-0001の発注不可の理由を田中に示す
Then: 発注不可が確定する
And: 理由が確定する
And: 回答が確認可能になった時点が確定する
And: 調達に受付とP-0001を返す
And: P-0001の承認済みは保たれる
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | approved | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | ― | ― | ― | ― |

**After**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | approved | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | **2026年6月9日 12:00** | **not_orderable** | ― | **仕入先が机を取り扱っていない** |

### [BDD-PROCUREMENT-RECEIPT-004] 受領が確定した後で応答を失っても元の期限を確かめられる

```gherkin
Given: P-0001の受領時点は2026年6月8日09:00で確定した
And: P-0001の回答期限は2026年6月9日の終わりで確定した
And: 回答はまだない
And: 承認担当への受領の応答は届いていない
When: 受領の確定後に承認担当への応答が途切れる
Then: 受領と期限の事実は一組のままである
And: 承認担当はP-0001で元の受領時点を確かめられる
And: 承認担当はP-0001で元の回答期限を確かめられる
```

#### データの状態

**Before**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | approved | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | ― | ― | ― | ― |

**After**

**`purchase_requests`**

| request_id | status | approved_at |
| --- | --- | --- |
| P-0001 | approved | 2026年6月5日 23:59 |

**`procurement_receipts`**

| request_id | received_at | reply_due_on | answered_at | decision | planned_order_on | refusal_reason |
| --- | --- | --- | --- | --- | --- | --- |
| P-0001 | 2026年6月8日 09:00 | 2026年6月9日 | ― | ― | ― | ― |
