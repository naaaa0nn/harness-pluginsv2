// 会員番号をいくつ作っても、一人の枚数の上限を超えないか（直した後）。
// 確かめる決まり：チケットの購入の業務知識「状態不変条件2」「券を買う」。
//
// 捨てたもの：券の種類、エリアの人数、身分証の確かめ方、購入の重なりと、買う間の譲渡と、21時の後の上限1枚（「購入の重なり.qnt」で調べる）。
// 取り上げが誤りで戻した券で上限を超えた人は、買える枚数が0枚になるだけなので、写さない。
// 譲渡やリセールで得た券は、買い始める前に持っている枚数として表す。上限は5枚のまま写した。
//
//   alloy exec -f -t none 一人の枚数.als
//     → すべて期待どおり。反例は無い。一人が二度に分けて5枚を買う例と、一人が二つの会員番号で、合わせて5枚を買い、次を断られる例、譲られた2枚を持つ人が、3枚を買って次を断られる例がある。

open util/ordering[Request]

sig Person { received: one Int }  // 買い始める前に、譲渡やリセールで得て、いま持っている枚数
sig Account { owner: one Person }
sig Request { by: one Account, quantity: one Int }
sig Sold in Request {}
fact { all r: Request | r.quantity >= 1 and r.quantity <= 5 }
fact { all h: Person | h.received >= 0 and h.received <= 5 }

// ある求めの時に、同じ本人が持っている枚数。
fun heldBefore[r: Request]: Int { plus[r.by.owner.received, (sum s: { s: Sold | lt[s, r] and s.by.owner = r.by.owner } | s.quantity)] }
fun held[h: Person]: Int { plus[h.received, (sum s: { s: Sold | s.by.owner = h } | s.quantity)] }

// 求めを一件ずつ受け、足して5枚以下のときだけ売る。
pred sellOneByOne { all r: Request | r in Sold iff plus[heldBefore[r], r.quantity] <= 5 }

// 目的3：一人が持つ枚数は、5枚以下である。
assert neverMoreThanFive { sellOneByOne implies all h: Person | held[h] <= 5 }
check neverMoreThanFive for 4 but 6 Int expect 0

// 前件に届く例：一人が二つの会員番号で、合わせて5枚を買い、次の1枚は断られる。
run twoAccounts {
  sellOneByOne and some disj a, b: Account | a.owner = b.owner and some by.a & Sold and some by.b & Sold and some by.b - Sold
    and held[a.owner] = 5
} for 4 but 6 Int expect 1
// 前件に届く例：一人が一つの会員番号で、二度に分けて5枚を買う。
run fiveInTwoPurchases {
  sellOneByOne and some a: Account | #(by.a & Sold) = 2 and (sum s: by.a & Sold | s.quantity) = 5
} for 4 but 6 Int expect 1
// 前件に届く例：譲られた2枚を持つ人が、3枚を買い、次の1枚は断られる。
run receivedTwoThenThree {
  sellOneByOne and some h: Person | h.received = 2 and (sum s: { s: Sold | s.by.owner = h } | s.quantity) = 3
    and some r: Request - Sold | r.by.owner = h and r.quantity = 1
} for 4 but 6 Int expect 1
