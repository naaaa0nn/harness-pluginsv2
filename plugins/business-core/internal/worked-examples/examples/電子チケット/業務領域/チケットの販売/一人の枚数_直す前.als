// 会員番号をいくつ作っても、一人の枚数の上限を超えないか（直す前）。
// 確かめる決まり：チケットの販売の業務知識「状態不変条件2」「券を買う」。
// 「直した後」との違いは、前に買った枚数を、本人ではなく会員番号で足すことだけである。
//
//   alloy exec -f -t none 一人の枚数_直す前.als
//     → neverMoreThanFive に反例が出る。会員番号を二つ持つ一人が、6枚以上を買う。

open util/ordering[Request]

sig Person {}
sig Account { owner: one Person }
sig Request { by: one Account, quantity: one Int }
sig Sold in Request {}
fact { all r: Request | r.quantity >= 1 and r.quantity <= 5 }

// ある求めより前に売れた、同じ会員番号の枚数。
fun boughtBefore[r: Request]: Int { sum s: { s: Sold | lt[s, r] and s.by = r.by } | s.quantity }

// 求めを一件ずつ受け、足して5枚以下のときだけ売る。
fact sellOneByOne { all r: Request | r in Sold iff plus[boughtBefore[r], r.quantity] <= 5 }

// 満たす結果2：一人が買った枚数は、5枚以下である。
assert neverMoreThanFive { all h: Person | (sum s: { s: Sold | s.by.owner = h } | s.quantity) <= 5 }
check neverMoreThanFive for 4 but 6 Int expect 1
