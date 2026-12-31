# 後続処理のコマンドデータモデル

## 記録する事実と時点

品質要求と起因する変更契約に基づき、要求を確定した事実を残す。

| 性質 | 論理テーブル | 種類 | 根拠 |
|---|---|---|---|
| 技術 | `delivery_requested_events` | イベント | 後続処理を失わない品質要求 |
| 技術 | `delivery_completed_events` | イベント | 完了した要求を再実行しない品質要求 |

## 論理テーブル

### `delivery_requested_events`（後続処理の要求）

種類：イベント。
一行は起因する変更と同時に確定した処理要求を表す。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `request_id` | uuid | 不可 | PK | 要求 |
| `source_id` | uuid | 不可 |  | 起因する変更 |
| `occurred_at` | timestamptz | 不可 |  | 要求した時点 |

### `delivery_completed_events`（後続処理の完了）

種類：イベント。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `request_id` | uuid | 不可 | PK、FK | 完了した要求 |
| `occurred_at` | timestamptz | 不可 |  | 完了した時点 |

```mermaid
erDiagram
    delivery_requested_events ||--o| delivery_completed_events : "要求の完了"
    delivery_requested_events["delivery_requested_events（イベント）"] {
        uuid request_id PK "NOT NULL。要求"
        uuid source_id "NOT NULL。起因する変更"
        timestamptz occurred_at "NOT NULL。要求した時点"
    }
    delivery_completed_events["delivery_completed_events（イベント）"] {
        uuid request_id FK, PK "NOT NULL。完了した要求"
        timestamptz occurred_at "NOT NULL。完了した時点"
    }
```

## 保存の保証

該当なし。検査の題材なので扱わない。

### 操作の競合

該当なし。検査の題材なので扱わない。

### 所与の読み取り元

該当なし。検査の題材なので扱わない。

## 未決事項

該当なし。検査の題材なので扱わない。

## BDD

### [BDD-ROOM-RESERVATION-001] 変更と要求を同時に確定する

```gherkin
Given: 起因する変更が未確定
When: 変更が成立する
Then: 要求の行も同時に増える
```

#### データの状態

**Before**

**`delivery_requested_events`**

| request_id | source_id | occurred_at |
|---|---|---|
| （行なし） | | |

**`delivery_completed_events`**

| request_id | occurred_at |
|---|---|
| （行なし） | |

**After**

**`delivery_requested_events`**

| request_id | source_id | occurred_at |
|---|---|---|
| R-1 | S-1 | 2026-10-01 10:00 |

**`delivery_completed_events`**

| request_id | occurred_at |
|---|---|
| （行なし） | |

### [BDD-ROOM-RESERVATION-002] 完了した要求を記録する

```gherkin
Given: 起因する変更が確定している
And: 要求R-1が確定している
When: 後続処理R-1が完了する
Then: 完了が記録される
```

#### データの状態

**Before**

**`delivery_completed_events`**

| request_id | occurred_at |
|---|---|
| （行なし） | |

**After**

**`delivery_completed_events`**

| request_id | occurred_at |
|---|---|
| R-1 | 2026-10-01 10:01 |
