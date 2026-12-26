# 見本の分かれ方

**操作が重なるか中断するか再送されたときに、何が成り立つかの決まり方が変わると、別の見本にする。** 一つの行の値で足りるのか集合を見るのか、確定した結果を返すのか判定し直すのか、過去の答えを保つのかで、保存の形と満たすべき条件が違う。

**RDB の製品や記法は軸にしない。** どの製品でも、重なったときに何が成り立つかは同じ問いである。

| 題材 | 分ける条件 | 見本 |
|---|---|---|
| 図書館の貸出 | 借り直した後も、以前の貸出がいつ終わったかを区別する | [貸出と返却の出来事](../../../../internal/worked-examples/examples/業務領域/LIBRARY-LOAN/貸出と返却の出来事の永続化.md) |
| 倉庫の出荷と集荷 | 明細確定後に送信前で停止しても、受領後に応答を失っても、未確認の明細と元の番号を保持する | [明細ごとの進捗](../../../../internal/worked-examples/examples/業務領域/PICKUP-DISPATCH/明細ごとの進捗の永続化.md) |
| 講座の予約 | 独立した申込が同じ開催回の残席を取り合う | [集合に対する競合](../../../../internal/worked-examples/examples/業務領域/COURSE-RESERVATION/集合に対する競合の永続化.md) |
| 講座の予約 | 同じ申込を再送するとき、保留などで結果が未確定ならその時点の事実で判定し、確定済みなら元の結果を返す | [確定結果と再送](../../../../internal/worked-examples/examples/業務領域/RESERVATION-REPLAY/確定結果と再送の永続化.md) |
| 購買申請の承認 | 今の承認段階と期限で次の判定が決まる | [現在の状態](../../../../internal/worked-examples/examples/業務領域/PURCHASE-APPROVAL/現在の状態の永続化.md) |
| 購買申請の承認 | 受領と、そこから生じる回答期限を一緒に確定する | [事実と義務の確定](../../../../internal/worked-examples/examples/業務領域/PROCUREMENT-RECEIPT/事実と義務の確定の永続化.md) |
| 申込フォームの定義 | 新しい version が成立しても、回答に使う version の内容を保つ | [確定した version](../../../../internal/worked-examples/examples/業務領域/APPLICATION-FORM-DEFINITION/確定したversionの永続化.md) |
| 研究助成の選考 | 委員が選んだ採否と理由がそろって初めて結果を伝えられる | [採否と理由の同時確定](../../../../internal/worked-examples/examples/業務領域/RESEARCH-GRANT-SELECTION/採否と理由の同時確定の永続化.md) |
| 部署宛てのお知らせ | 同じ対象時点でも、発効日の訂正を把握した時点で答えが変わる | [発効と確定の二つの時点](../../../../internal/worked-examples/examples/業務領域/DEPARTMENT-TRANSFER/発効と確定の二つの時点の永続化.md) |
| 運送の運賃と請求 | 締めた記録を変えられないとき、後から届いた額をどこに残すかで、差が消えるかどうかが決まる | [請求の計上](../../../../internal/worked-examples/examples/業務領域/BILLING/請求の計上の永続化.md) |
| 宿の予約 | 一件が複数の集合の残りを同時に取り、全部そろうか一つも取らないかになる | [宿泊の予約](../../../../internal/worked-examples/examples/業務領域/INN-RESERVATION/宿泊の予約の永続化.md) |
