// 会員番号をいくつ作っても、一人の枚数の上限を超えないか（直す前）。
// 確かめる決まり、性質、捨てたものは「一人の枚数.als」と同じである。売る条件から、一つずつ外した形を並べる。
//
//   alloy exec -f -t none 一人の枚数_直す前.als
//     → 三つとも反例が出る。案1では会員番号を二つ持つ一人が、案2では二度に分けて買う一人が、案3では譲られた券を持つ一人が、6枚以上を持つ。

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

// 案1：前に買った枚数を、本人ではなく会員番号で足す。
pred sellPerAccount { all r: Request | r in Sold iff plus[plus[r.by.owner.received, boughtByAccount[r]], r.quantity] <= 5 }
// 案2：求めた枚数を足さず、いま持っている枚数が5枚より少なければ売る。
pred sellIfUnderFive { all r: Request | r in Sold iff plus[r.by.owner.received, boughtByPerson[r]] < 5 }
// 案3：譲渡やリセールで得た券を数えず、買った枚数だけを足す。
pred sellByBought { all r: Request | r in Sold iff plus[boughtByPerson[r], r.quantity] <= 5 }

assert withinFiveIfPerAccount { sellPerAccount implies all h: Person | held[h] <= 5 }
assert withinFiveIfUnderFive { sellIfUnderFive implies all h: Person | held[h] <= 5 }
assert withinFiveIfByBought { sellByBought implies all h: Person | held[h] <= 5 }
check withinFiveIfPerAccount for 4 but 6 Int expect 1
check withinFiveIfUnderFive for 4 but 6 Int expect 1
check withinFiveIfByBought for 4 but 6 Int expect 1
