// 受け取った額が、まだ締まっていない月の請求に必ず立つか（直した後）。
// 確かめる決まり：締めの業務知識「額を請求に立てる」、締めた後の差額の業務知識「差額を立てる月」。
//
// 外から来る額は、いつ、どの月の分で届いてもよいものとして置く。運賃や待機料の決め方は持ち込まない。
// 捨てたもの：額の大きさ、訂正の回数。ここで問うのは、受け取った一件に立てる月があるかだけである。
// 差額の計算と、締めと訂正の順序は、業務連携の「締めと訂正.qnt」が調べる。
//
//   alloy exec -f -t none 額の行き先.als    → すべて期待どおり

open util/ordering[Month]
sig Month {}
// 月分は、荷主に依らず、古い順に締まる。
one sig Books { closed: set Month }
fact closedInOrder { all m: Books.closed | m.prevs in Books.closed }

one sig Yes {}
sig Arrival {
  own: one Month,        // その額の月
  received: one Month,   // 知らせを受け取った日の月
  hasInvoice: lone Yes   // その荷主に、その月の行がある。答えには使わない
}
// 届くのは、その額の月か、それより後である。受け取った月の次の月は、まだ締まっていない。
fact { all a: Arrival | a.own in a.received + a.received.prevs and some a.received.next - Books.closed }

// 差額を立てうる月：元の月より後で、受け取った月までの、締まっていない月。無ければ、受け取った月の次の月。
fun candidates[a: Arrival]: set Month { ((a.received + a.received.prevs) & a.own.nexts) - Books.closed }
fun laterMonth[a: Arrival]: set Month { some candidates[a] implies candidates[a] else a.received.next }
fun months[a: Arrival]: set Month { a.own in Books.closed implies laterMonth[a] else a.own }

// 満たす結果1・2：立てる先は、まだ締まっていない月である。
assert neverIntoClosedMonth { all a: Arrival | some months[a] and no months[a] & Books.closed }
check neverIntoClosedMonth for 5 expect 0
// 受け取った月の前の月が締まっていれば、立てる月は一つに決まる。
assert oneMonthWhenPreviousIsClosed { all a: Arrival | a.received.prev in Books.closed implies one months[a] }
check oneMonthWhenPreviousIsClosed for 5 expect 0

// 未決の場面に届く例：前の月が締まっておらず、立てうる月が二つある。
run twoOpenMonths { some a: Arrival | #months[a] = 2 } for 5 expect 1
// 前件に届く例：締めた後に、その月に行の無い荷主の、初めての額が届く。
run firstAmountAfterClosing { some a: Arrival | a.own in Books.closed and no a.hasInvoice } for 5 expect 1
// 前件に届く例：受け取った月も、もう締まっている。
run receivedMonthIsClosed { some a: Arrival | a.received in Books.closed } for 5 expect 1
