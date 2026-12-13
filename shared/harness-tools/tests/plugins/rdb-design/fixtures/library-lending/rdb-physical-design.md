# RDB物理設計 — 図書館の貸出（物理制約の抜粋）

物理設計の検査の正例として、design-rdb-physical の見本（`assets/examples/rdb-physical-design.example.md`）と同じ題材で、業務制約を守る物理制約と分離性判断の見出しだけを、全業務制約について書いたもの。

## 業務制約は一意制約で守り、書けないものは条件付きの更新と SERIALIZABLE で守る

### 物理制約: 一冊の本の貸出中か延滞の貸出は一つ

- 対象: `loans`
- 実現方法: `book_number`の部分一意index（`status IN ('lent', 'overdue')`）
- 適用時点: 行の書込み時

SQLSTATE `23505`を「貸出中の本を借りる」へ変換する。やり直さない。

### 分離性判断: 一人の貸出中と延滞の貸出は5冊まで

`SERIALIZABLE`のトランザクションで件数を読んでから書く。SQLSTATE `40001` なら新しいトランザクションを開始し、件数の読み取りと貸出可否の判断から全体を最大3回やり直す。上限に達したら貸出を確定せず、競合を返す。

### 分離性判断: 現在の版は最後のイベントの版

`loans`の`current_version`を読んだ版で条件付きに更新し、`loan_base_events`の`loan_id, version`の一意制約と同じトランザクションで組み合わせる。更新件数0か`23505`なら競合として返す。やり直さない。

### 物理制約: 同じ要求の同じ版の回収は一つ

- 対象: `overdue_notice_claimed_events`
- 実現方法: `request_id, version`の一意制約
- 適用時点: 行の書込み時

SQLSTATE `23505`なら、その回収を積まず、送り手はその要求を送らない。やり直さない。

値の範囲のCHECKは、ドメインモデルだけが書く業務の表（`loans`、基底イベント、詳細イベント）には置かない。値が正しいかを決めるのはドメインモデルで、決める場所を二つにしないためである。一方、技術処理の表はドメインモデルの外にある送り手が書く。そこで、`overdue_notice_claimed_events.version`が1以上であることと、`overdue_notice_claimed_events.worker_id`が空でないことは、CHECKで拒む。
