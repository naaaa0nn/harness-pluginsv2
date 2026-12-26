// 受け取った額の行き先が、いつも一つに決まるか（直した後）。
// 確かめる決まり：締めの業務知識「額を請求に立てる」、締めた後の差額の業務知識「差額」。
//
// 外から来る額は、いつ、いくらで届いてもよいものとして置く。運賃や待機料の決め方は持ち込まない。
// 捨てたもの：額の大きさ、荷主、訂正の回数。ここで問うのは、受け取った一件に行き先があるかだけである。
// 差額の計算と、締めと訂正の順序は、業務連携の「締めと訂正.qnt」が調べる。
//
//   alloy exec -f -t none 額の行き先.als    → すべて期待どおり

// その額の月の請求が、まだ無い／受付中／締めた
enum Status { NotYet, Open, Closed }
sig Arrival {
  month: one Status,
  postedInClosed: lone Yes,  // 締めた請求に、その額の行がある
  nextOpen: lone Yes         // その荷主に、受付中の次の請求がある
}
one sig Yes {}
fact { all a: Arrival | some a.postedInClosed implies a.month = Closed }

pred toItsMonth[a: Arrival] { a.month != Closed }
// 締めた請求に行が無ければ、差額は額の全部である。
pred toNextInvoice[a: Arrival] { a.month = Closed and some a.nextOpen }
pred toWaiting[a: Arrival] { a.month = Closed and no a.nextOpen }

fun destinations[a: Arrival]: Int {
  plus[(toItsMonth[a] implies 1 else 0), plus[(toNextInvoice[a] implies 1 else 0), (toWaiting[a] implies 1 else 0)]]
}
// 満たす結果2：確定した額は、必ずどれか一つの行き先を持つ。
assert oneDestination { all a: Arrival | destinations[a] = 1 }
check oneDestination for 3 but 4 Int expect 0

// 前件に届く例：締めた後に、初めての額が届く。
run firstAmountAfterClosing { some a: Arrival | a.month = Closed and no a.postedInClosed and toWaiting[a] } for 3 but 4 Int expect 1
// 前件に届く例：締めた後の訂正が、受付中の次の請求に立つ。
run correctionToNextInvoice { some a: Arrival | some a.postedInClosed and toNextInvoice[a] } for 3 but 4 Int expect 1
