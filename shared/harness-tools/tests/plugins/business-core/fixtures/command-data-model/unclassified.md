# 予約のコマンドデータモデル

## リソース系とイベント系

| 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|
| 業務 | `reservations` | 現在状態 | 予約の業務知識 |

## テーブル定義

### `reservations`（予約）

予約。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `reservation_id` | uuid | 不可 | PK | 予約 |

### `reservation_notes`（予約メモ）

予約のメモ。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `reservation_id` | uuid | 不可 | FK | 予約 |
| `note` | text | 不可 |  | メモ |

```mermaid
erDiagram
    reservations {
        uuid reservation_id PK "NOT NULL。予約"
    }
```

## BDD
