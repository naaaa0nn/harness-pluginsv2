// 一人の枚数.als の決まりを、一つずつ変える。結果は、検証の記録.md にある。

open util/ordering[Request]

sig Person { received: one Int }
sig Account { owner: one Person }
sig Request { by: one Account, quantity: one Int }
sig Sold in Request {}
fact { all r: Request | r.quantity >= 1 and r.quantity <= 5 }
fact { all h: Person | h.received >= 0 and h.received <= 5 }
fun held[h: Person]: Int { plus[h.received, (sum s: { s: Sold | s.by.owner = h } | s.quantity)] }

// ある求めより前に売れた、同じ会員番号の枚数と、同じ本人の枚数。
fun boughtByAccount[r: Request]: Int { sum s: { s: Sold | lt[s, r] and s.by = r.by } | s.quantity }
fun boughtByPerson[r: Request]: Int { sum s: { s: Sold | lt[s, r] and s.by.owner = r.by.owner } | s.quantity }

// 前に買った枚数を、本人ではなく会員番号で足す。
pred sellPerAccount { all r: Request | r in Sold iff plus[plus[r.by.owner.received, boughtByAccount[r]], r.quantity] <= 5 }
// 求めた枚数を足さず、いま持っている枚数が5枚より少なければ売る。
pred sellIfUnderFive { all r: Request | r in Sold iff plus[r.by.owner.received, boughtByPerson[r]] < 5 }
// 譲渡やリセールで得た券を数えず、買った枚数だけを足す。
pred sellByBought { all r: Request | r in Sold iff plus[boughtByPerson[r], r.quantity] <= 5 }

assert withinFiveIfPerAccount { sellPerAccount implies all h: Person | held[h] <= 5 }
assert withinFiveIfUnderFive { sellIfUnderFive implies all h: Person | held[h] <= 5 }
assert withinFiveIfByBought { sellByBought implies all h: Person | held[h] <= 5 }
check withinFiveIfPerAccount for 4 but 6 Int expect 1
check withinFiveIfUnderFive for 4 but 6 Int expect 1
check withinFiveIfByBought for 4 but 6 Int expect 1
