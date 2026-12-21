# 入室のコマンドデータモデル

## 残す事実

| 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|
| 業務 | `entries` | 現在状態 | 入室の業務知識 |
| 業務 | `entry_base_events` | イベント列 | 入室の業務知識 |

## 読むだけのテーブル

| 参照するテーブル | 読む列 | 持ち主の資料 |
|---|---|---|
| `reservations` | `reservation_id`、`status` | [予約のコマンドデータモデル](valid.md) |

## 関係

| 関係元 | 関係先 | 多重度 | 意味 |
|---|---|---|---|
| `entries` | `entry_base_events` | 1対1以上 | 起きたこと |
| `reservations` | `entries` | 1対0以上 | 予約した部屋へ入る |

## 定義

### `entries`（入室）

予約した部屋へ入ったこと。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `entry_id` | uuid | 不可 | PK | 入室 |
| `reservation_id` | uuid | 不可 | FK | 予約 |
| `status` | text | 不可 |  | いまの状態 |
| `current_version` | bigint | 不可 |  | 反映済みの最後のバージョン |

### `entry_base_events`（入室に起きたこと）

入室に起きた出来事に共通する事実。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `event_id` | uuid | 不可 | PK | イベント |
| `entry_id` | uuid | 不可 | FK | 対象の入室 |
| `event_type` | text | 不可 |  | 種類 |
| `version` | bigint | 不可 |  | 入室の中の順序 |
| `occurred_at` | timestamptz | 不可 |  | 起きた時点 |
