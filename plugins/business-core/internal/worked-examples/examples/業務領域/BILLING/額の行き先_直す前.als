// 受け取った額の行き先が、いつも一つに決まるか（直す前）。
// 確かめる決まり：締めの業務知識「額を請求に立てる」、締めた後の差額の業務知識「差額」。
// 「直した後」との違いは、差額を立てる条件に「締めた請求にその額の行がある」が付くことだけである。
//
//   alloy exec -f -t none 額の行き先_直す前.als
//     → oneDestination に反例が出る。月の請求は締まっているのに、その請求に行が無い額は、どこにも立たない。

enum Status { NotYet, Open, Closed }
sig Arrival { month: one Status, postedInClosed: lone Yes, nextOpen: lone Yes }
one sig Yes {}
fact { all a: Arrival | some a.postedInClosed implies a.month = Closed }

pred toItsMonth[a: Arrival] { a.month != Closed }
pred toNextInvoice[a: Arrival] { a.month = Closed and some a.postedInClosed and some a.nextOpen }
pred toWaiting[a: Arrival] { a.month = Closed and some a.postedInClosed and no a.nextOpen }

fun destinations[a: Arrival]: Int {
  plus[(toItsMonth[a] implies 1 else 0), plus[(toNextInvoice[a] implies 1 else 0), (toWaiting[a] implies 1 else 0)]]
}
// 満たす結果2：確定した額は、必ずどれか一つの行き先を持つ。
assert oneDestination { all a: Arrival | destinations[a] = 1 }
check oneDestination for 3 but 4 Int expect 1
