# 予約のコマンドデータモデル

## 残す事実と時点

| 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|
| 業務 | `reservations` | 現在状態 | 予約の業務知識 |

## 論理テーブル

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

## 保存の保証

該当なし。検査の題材なので扱わない。

### 操作が重なったとき

該当なし。検査の題材なので扱わない。

### 所与の読み取り元

該当なし。検査の題材なので扱わない。

## 照合・決定待ち

該当なし。検査の題材なので扱わない。

## BDD
