# 予約のコマンドデータモデル

<!-- 保存規約: 基底イベント -->

## リソース系とイベント系

| 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|
| 業務 | `reservations` | 現在状態 | 予約の業務知識 |
| 業務 | `reservation_base_events` | イベント列 | 予約の業務知識 |
| 業務 | `reservation_cancelled_events` | イベント列 | 予約取消の業務知識 |
| 技術 | `cancel_notice_requested_events` | イベント列 | 取消を知らせる要求 |
| 技術 | `cancel_notice_claimed_events` | イベント列 | 取消を知らせる要求 |
| 技術 | `cancel_notice_succeeded_events` | イベント列 | 取消を知らせる要求 |

## 予約と出来事の関係

![予約に基底イベントが続き、取消の詳細イベントが基底イベントに続く](valid.assets/model.drawio.svg)

| 関係元 | 関係先 | 多重度 | 意味 |
|---|---|---|---|
| `reservations` | `reservation_base_events` | 1対1以上 | 起きたこと |
| `reservation_base_events` | `reservation_cancelled_events` | 1対0か1 | 取消の事実 |

## テーブル定義

### `reservations`（予約）

予約を見分ける識別子と、予約したときに決まる会議室と利用日。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `reservation_id` | uuid | 不可 | PK | 予約 |
| `room_code` | text | 不可 |  | 会議室 |
| `use_on` | date | 不可 |  | 業務が与えた値。利用日 |
| `status` | text | 不可 |  | いまの状態 |
| `current_version` | bigint | 不可 |  | 反映済みの最後の version |

### `reservation_base_events`（予約に起きたこと）

予約に起きた出来事に共通する事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `event_id` | uuid | 不可 | PK | イベント |
| `reservation_id` | uuid | 不可 | FK | 対象予約 |
| `event_type` | text | 不可 |  | 種類 |
| `version` | bigint | 不可 |  | 予約の中の順序 |
| `occurred_at` | timestamptz | 不可 |  | 起きた時点 |

### `reservation_cancelled_events`（予約取消）

取消に固有の事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `event_id` | uuid | 不可 | PK、FK | 基底イベント |
| `reason` | text | 不可 |  | 取消の理由 |

### `cancel_notice_requested_events`（取消の通知の要求）

取消を知らせる要求。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `request_id` | uuid | 不可 | PK | 要求 |
| `source_event_id` | uuid | 不可 | FK | 起因の基底イベント |
| `occurred_at` | timestamptz | 不可 |  | 要求した時点 |

### `cancel_notice_claimed_events`（取消の通知の回収）

担い手が要求を引き受けた事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `claim_id` | uuid | 不可 | PK | 回収 |
| `request_id` | uuid | 不可 | FK | 要求 |
| `version` | bigint | 不可 |  | 要求の中の回収の順序 |
| `worker_id` | text | 不可 |  | 引き受けた担い手 |
| `occurred_at` | timestamptz | 不可 |  | 回収した時点 |

### `cancel_notice_succeeded_events`（取消の通知の成功）

知らせ終えた事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `request_id` | uuid | 不可 | PK、FK | 要求 |
| `claim_id` | uuid | 不可 | FK | 終えた回収 |
| `occurred_at` | timestamptz | 不可 |  | 終えた時点 |

```mermaid
erDiagram
    reservations ||--|{ reservation_base_events : "起きたこと"
    reservation_base_events ||--o| reservation_cancelled_events : "取消の事実"
    reservations {
        uuid reservation_id PK "予約"
        text room_code "会議室"
        date use_on "業務が与えた値。利用日"
        text status "いまの状態"
        bigint current_version "反映済みの最後の version"
    }
    reservation_base_events {
        uuid event_id PK "イベント"
        uuid reservation_id FK "対象予約"
        text event_type "種類"
        bigint version "予約の中の順序"
        timestamptz occurred_at "起きた時点"
    }
    reservation_cancelled_events {
        uuid event_id FK, PK "基底イベント"
        text reason "取消の理由"
    }
    cancel_notice_requested_events {
        uuid request_id PK "要求"
        uuid source_event_id FK "起因の基底イベント"
        timestamptz occurred_at "要求した時点"
    }
    cancel_notice_claimed_events {
        uuid claim_id PK "回収"
        uuid request_id FK "要求"
        bigint version "要求の中の回収の順序"
        text worker_id "引き受けた担い手"
        timestamptz occurred_at "回収した時点"
    }
    cancel_notice_succeeded_events {
        uuid request_id FK, PK "要求"
        uuid claim_id FK "終えた回収"
        timestamptz occurred_at "終えた時点"
    }
```

## BDD

### [BDD-ROOM-RESERVATION-003] 取消を知らせる要求を確定する

```gherkin
Given: 予約R-1の取消が基底イベントE-1として確定している
When: 取消の確定に続いて通知の要求が確定する
Then: 要求Q-1が基底イベントE-1を起因として増える
```

#### データの状態

**Before**

**`cancel_notice_requested_events`**

| request_id | source_event_id | occurred_at |
|---|---|---|
| （行なし） | | |

**After**

**`cancel_notice_requested_events`**

| request_id | source_event_id | occurred_at |
|---|---|---|
| **Q-1** | **E-1** | **2026年10月1日 10:00** |
