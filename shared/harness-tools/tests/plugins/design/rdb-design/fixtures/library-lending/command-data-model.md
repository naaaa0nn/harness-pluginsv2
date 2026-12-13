# コマンドデータモデル — 図書館の貸出（業務制約の抜粋）

物理設計の検査の正例として、design-rdb-physical の見本と同じ題材のコマンドデータモデルから、分類、テーブルの見出し、業務制約を示す。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
|---|---|---|---|
| 業務 | `loans` | 現在状態 | 本ごと・利用者ごとの貸出上限 |
| 業務 | `loan_base_events` | イベント列 | 貸出の状態が変わった順序 |
| 業務 | `loan_lent_events` | イベント列 | 貸出の成立 |
| 業務 | `loan_returned_events` | イベント列 | 返却の成立 |
| 業務 | `loan_marked_overdue_events` | イベント列 | 延滞の確定 |
| 技術 | `overdue_notice_requested_events` | イベント列 | 延滞通知の要求 |
| 技術 | `overdue_notice_claimed_events` | イベント列 | 同じ要求の同じ版の回収は一つ |
| 技術 | `overdue_notice_succeeded_events` | イベント列 | 延滞通知の完了 |

## テーブル定義

### `loans`（貸出）

#### 業務制約: 一冊の本の貸出中か延滞の貸出は一つ

`status`が`lent`か`overdue`の貸出は、同じ`book_number`について一つしか無い（BDD-CDM-003）。

#### 業務制約: 一人の貸出中と延滞の貸出は5冊まで

`status`が`lent`か`overdue`の貸出は、同じ`user_number`について5つを超えない（BDD-CDM-002）。

#### 業務制約: 現在の版は最後のイベントの版

`current_version`は、その貸出の`loan_base_events`の最大の`version`と等しい（BDD-CDM-005）。

### `loan_base_events`（貸出に起きたこと）

### `loan_lent_events`（本を借りた）

### `loan_returned_events`（本を返した）

### `loan_marked_overdue_events`（延滞にした）

### `overdue_notice_requested_events`（延滞の通知を頼んだ）

### `overdue_notice_claimed_events`（延滞の通知を引き受けた）

#### 業務制約: 同じ要求の同じ版の回収は一つ

`request_id`と`version`の組は一意である（BDD-CDM-009）。

### `overdue_notice_succeeded_events`（延滞の通知を送った）
