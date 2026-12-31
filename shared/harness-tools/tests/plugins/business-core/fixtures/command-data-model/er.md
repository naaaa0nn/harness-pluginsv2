# 入室のコマンドデータモデル（ER 図あり）

## 記録する事実と時点

| 性質 | 論理テーブル | 種類 | 根拠 |
|---|---|---|---|
| 業務 | `entries` | ロングタームイベント | 入室の業務知識 |
| 業務 | `entry_base_events` | イベント | 入室の業務知識 |

## 読むだけのテーブル

| 参照するテーブル | 読む列 | 持ち主の資料 |
|---|---|---|
| `reservations` | `reservation_id`、`status` | [予約のコマンドデータモデル](valid.md) |

## ER 図

入室は予約を一つ指し、起きたことを一件以上持つ。

```mermaid
erDiagram
    entries ||--|{ entry_base_events : "起きたこと"
    reservations ||--o{ entries : "予約した部屋へ入る"
    entries["entries（ロングタームイベント）"] {
        uuid entry_id PK "NOT NULL。入室"
        uuid reservation_id FK "NOT NULL。予約"
        text status "NOT NULL。今の状態"
        bigint current_version "NOT NULL。反映済みの最後の version"
    }
    entry_base_events["entry_base_events（イベント）"] {
        uuid event_id PK "NOT NULL。イベント"
        uuid entry_id FK "NOT NULL。対象の入室"
        text event_type "NOT NULL。種類"
        bigint version "NOT NULL。入室の中の順序"
        timestamptz occurred_at "NOT NULL。起きた時点"
    }
    reservations["reservations（参照: 予約のコマンドデータモデル）"] {
        uuid reservation_id PK "NOT NULL。予約"
        text status "NOT NULL。今の状態"
    }
```

## 論理テーブル

### `entries`（入室）

種類：ロングタームイベント。
予約した部屋へ入ったこと。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `entry_id` | uuid | 不可 | PK | 入室 |
| `reservation_id` | uuid | 不可 | FK | 予約 |
| `status` | text | 不可 |  | 今の状態 |
| `current_version` | bigint | 不可 |  | 反映済みの最後の version |

### `entry_base_events`（入室に起きたこと）

種類：イベント。
入室に起きた出来事に共通する事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `event_id` | uuid | 不可 | PK | イベント |
| `entry_id` | uuid | 不可 | FK | 対象の入室 |
| `event_type` | text | 不可 |  | 種類 |
| `version` | bigint | 不可 |  | 入室の中の順序 |
| `occurred_at` | timestamptz | 不可 |  | 起きた時点 |

## 保存の保証

該当なし。検査の題材なので扱わない。

### 操作の競合

該当なし。検査の題材なので扱わない。

### 所与の読み取り元

該当なし。検査の題材なので扱わない。

## 未決事項

該当なし。検査の題材なので扱わない。

## BDD

### [BDD-ROOM-RESERVATION-004] 入室の出来事を足す

```gherkin
Given: 入室N-1が確定している
When: 入室N-1に出来事が起きる
Then: 入室N-1の出来事E-1が増える
```

#### データの状態

**Before**

**`entry_base_events`**

| event_id | entry_id | event_type | version | occurred_at |
|---|---|---|---|---|
| （行なし） | | | | |

**After**

**`entry_base_events`**

| event_id | entry_id | event_type | version | occurred_at |
|---|---|---|---|---|
| **E-1** | **N-1** | **entered** | **1** | **2026年10月1日 10:00** |
