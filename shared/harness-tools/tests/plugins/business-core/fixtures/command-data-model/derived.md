# 予約のコマンドデータモデル

## 残す事実と時点

| 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|
| 派生 | `reservation_base_events` | 派生 | 予約の業務知識 |

## 論理テーブル

### `reservation_base_events`（予約イベント）

予約に起きた出来事。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `event_id` | uuid | 不可 | PK | イベント |
| `status` | text | 不可 |  | 現在の状態 |
| `occurred_at` | timestamptz | 不可 |  | 起きた時点 |

```mermaid
erDiagram
    reservation_base_events {
        uuid event_id PK "NOT NULL。イベント"
        text status "NOT NULL。現在の状態"
        timestamptz occurred_at "NOT NULL。起きた時点"
    }
```

## 保存の保証

該当なし。検査の題材なので扱わない。

### 操作が重なったとき

該当なし。検査の題材なので扱わない。

### 所与の読み取り元

該当なし。検査の題材なので扱わない。

## まだ決まっていないこと

該当なし。検査の題材なので扱わない。

## BDD
