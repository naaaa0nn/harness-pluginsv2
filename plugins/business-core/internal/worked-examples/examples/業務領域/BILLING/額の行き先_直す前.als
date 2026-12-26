// 受け取った額が、まだ締まっていない月の請求に必ず立つか（直す前）。
// 確かめる決まり：締めの業務知識「額を請求に立てる」、締めた後の差額の業務知識「差額を立てる月」。
// 「直した後」との違いは、締まったかどうかを、月分ではなく「その荷主の請求が締まっているか」で決めることだけである。
//
//   alloy exec -f -t none 額の行き先_直す前.als
//     → neverIntoClosedMonth に反例が出る。その月に行の無い荷主の額が、締めた後の月に新しい請求を作る。もう締める人がいない。

open util/ordering[Month]
sig Month {}
one sig Books { closed: set Month }
fact closedInOrder { all m: Books.closed | m.prevs in Books.closed }

one sig Yes {}
sig Arrival { own: one Month, received: one Month, hasInvoice: lone Yes }
fact { all a: Arrival | a.own in a.received + a.received.prevs and some a.received.next - Books.closed }

fun candidates[a: Arrival]: set Month { ((a.received + a.received.prevs) & a.own.nexts) - Books.closed }
fun laterMonth[a: Arrival]: set Month { some candidates[a] implies candidates[a] else a.received.next }
fun months[a: Arrival]: set Month {
  (a.own in Books.closed and some a.hasInvoice) implies laterMonth[a] else a.own
}

// 満たす結果1・2：立てる先は、まだ締まっていない月である。
assert neverIntoClosedMonth { all a: Arrival | some months[a] and no months[a] & Books.closed }
check neverIntoClosedMonth for 5 expect 1
