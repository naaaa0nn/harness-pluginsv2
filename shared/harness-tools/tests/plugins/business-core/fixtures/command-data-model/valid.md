# 予約のコマンドデータモデル

<!-- 保存規約: 基底イベント -->

## 記録する事実と時点

| 性質 | 論理テーブル | 種類 | 根拠 |
|---|---|---|---|
| 業務 | `reservations` | ロングタームイベント | 予約の業務知識 |
| 業務 | `reservation_base_events` | イベント | 予約の業務知識 |
| 業務 | `reservation_cancelled_events` | イベント | 予約取消の業務知識 |
| 技術 | `cancel_notice_requested_events` | イベント | 取消を知らせる要求 |
| 技術 | `cancel_notice_claimed_events` | イベント | 取消を知らせる要求 |
| 技術 | `cancel_notice_succeeded_events` | イベント | 取消を知らせる要求 |

## 予約と出来事の関係

![予約に基底イベントが続き、取消の詳細イベントが基底イベントに続く](valid.assets/model.drawio.svg)

## 論理テーブル

### `reservations`（予約）

種類：ロングタームイベント。
予約を見分ける識別子と、予約したときに決まる会議室と利用日。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `reservation_id` | uuid | 不可 | PK | 予約 |
| `room_code` | text | 不可 |  | 会議室 |
| `use_on` | date | 不可 |  | 業務が与えた値。利用日 |
| `status` | text | 不可 |  | 今の状態 |
| `current_version` | bigint | 不可 |  | 反映済みの最後の version |

### `reservation_base_events`（予約に起きたこと）

種類：イベント。
予約に起きた出来事に共通する事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `event_id` | uuid | 不可 | PK | イベント |
| `reservation_id` | uuid | 不可 | FK | 対象予約 |
| `event_type` | text | 不可 |  | 種類 |
| `version` | bigint | 不可 |  | 予約の中の順序 |
| `occurred_at` | timestamptz | 不可 |  | 起きた時点 |

### `reservation_cancelled_events`（予約取消）

種類：イベント。
取消に固有の事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `event_id` | uuid | 不可 | PK、FK | 基底イベント |
| `reason` | text | 不可 |  | 取消の理由 |

### `cancel_notice_requested_events`（取消の通知の要求）

種類：イベント。
取消を知らせる要求。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `request_id` | uuid | 不可 | PK | 要求 |
| `source_event_id` | uuid | 不可 | FK | 起因の基底イベント |
| `occurred_at` | timestamptz | 不可 |  | 要求した時点 |

### `cancel_notice_claimed_events`（取消の通知の回収）

種類：イベント。
担い手が要求を引き受けた事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `claim_id` | uuid | 不可 | PK | 回収 |
| `request_id` | uuid | 不可 | FK | 要求 |
| `version` | bigint | 不可 |  | 要求の中の回収の順序 |
| `worker_id` | text | 不可 |  | 引き受けた担い手 |
| `occurred_at` | timestamptz | 不可 |  | 回収した時点 |

### `cancel_notice_succeeded_events`（取消の通知の成功）

種類：イベント。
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
    reservation_base_events ||--o| cancel_notice_requested_events : "取消を知らせる要求"
    cancel_notice_requested_events ||--o{ cancel_notice_claimed_events : "要求の回収"
    cancel_notice_requested_events ||--o| cancel_notice_succeeded_events : "知らせ終えた要求"
    cancel_notice_claimed_events ||--o| cancel_notice_succeeded_events : "知らせ終えた回収"
    reservations["reservations（ロングタームイベント）"] {
        uuid reservation_id PK "NOT NULL。予約"
        text room_code "NOT NULL。会議室"
        date use_on "NOT NULL。業務が与えた値。利用日"
        text status "NOT NULL。今の状態"
        bigint current_version "NOT NULL。反映済みの最後の version"
    }
    reservation_base_events["reservation_base_events（イベント）"] {
        uuid event_id PK "NOT NULL。イベント"
        uuid reservation_id FK "NOT NULL。対象予約"
        text event_type "NOT NULL。種類"
        bigint version "NOT NULL。予約の中の順序"
        timestamptz occurred_at "NOT NULL。起きた時点"
    }
    reservation_cancelled_events["reservation_cancelled_events（イベント）"] {
        uuid event_id FK, PK "NOT NULL。基底イベント"
        text reason "NOT NULL。取消の理由"
    }
    cancel_notice_requested_events["cancel_notice_requested_events（イベント）"] {
        uuid request_id PK "NOT NULL。要求"
        uuid source_event_id FK "NOT NULL。起因の基底イベント"
        timestamptz occurred_at "NOT NULL。要求した時点"
    }
    cancel_notice_claimed_events["cancel_notice_claimed_events（イベント）"] {
        uuid claim_id PK "NOT NULL。回収"
        uuid request_id FK "NOT NULL。要求"
        bigint version "NOT NULL。要求の中の回収の順序"
        text worker_id "NOT NULL。引き受けた担い手"
        timestamptz occurred_at "NOT NULL。回収した時点"
    }
    cancel_notice_succeeded_events["cancel_notice_succeeded_events（イベント）"] {
        uuid request_id FK, PK "NOT NULL。要求"
        uuid claim_id FK "NOT NULL。終えた回収"
        timestamptz occurred_at "NOT NULL。終えた時点"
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
