// 会員番号をいくつ作っても、一人の枚数の上限を超えないか（直した後）。
// 確かめる決まり：チケットの購入の業務知識「状態不変条件2」「券を買う」。
// 「直す前」との違いは、前に買った枚数を、会員番号ではなく本人で足すことだけである。
//
// 捨てたもの：券の種類、売る枚数、身分証の確かめ方。上限は5枚のまま写した。
//
//   alloy exec -f -t none 一人の枚数.als
//     → 二つとも期待どおり。反例は無く、一人が二つの会員番号で、合わせて5枚を買う例がある。

open util/ordering[Request]

sig Person {}
sig Account { owner: one Person }
sig Request { by: one Account, quantity: one Int }
sig Sold in Request {}
fact { all r: Request | r.quantity >= 1 and r.quantity <= 5 }

// ある求めより前に売れた、同じ本人の枚数。
fun boughtBefore[r: Request]: Int { sum s: { s: Sold | lt[s, r] and s.by.owner = r.by.owner } | s.quantity }

// 求めを一件ずつ受け、足して5枚以下のときだけ売る。
fact sellOneByOne { all r: Request | r in Sold iff plus[boughtBefore[r], r.quantity] <= 5 }

// 満たす結果2：一人が買った枚数は、5枚以下である。
assert neverMoreThanFive { all h: Person | (sum s: { s: Sold | s.by.owner = h } | s.quantity) <= 5 }
check neverMoreThanFive for 4 but 6 Int expect 0

// 前件に届く例：一人が二つの会員番号で、合わせて5枚を買い、次の1枚は断られる。
run twoAccounts {
  some disj a, b: Account | a.owner = b.owner and some by.a & Sold and some by.b & Sold and some by.b - Sold
    and (sum s: { s: Sold | s.by.owner = a.owner } | s.quantity) = 5
} for 4 but 6 Int expect 1
