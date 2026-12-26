// 荷に当たる約束が、一つに決まるか（直す前）。
// 確かめる決まり：運送の約束の業務知識「状態不変条件1　同じ部分に、同じ日に効く約束は一つ」。
// 「直した後」との違いは、fact cover が無いことだけである。捨てたものと、語の意味は「約束の当たり.als」に書く。
//
//   alloy exec -f -t none 約束の当たり_直す前.als
//     → oneAnswer に反例が出る。重なりは無いのに、一枚目には約束があり、二枚目には約束が無い荷ができる。

sig Shipper {}
sig Day {}
sig Piece {}
sig Agreement { with: one Shipper, range: some Piece, days: some Day }
sig Cargo { from: one Shipper, taken: one Day, loaded: some Piece }

fun effective[c: Cargo]: set Agreement { { a: Agreement | a.with = c.from and c.taken in a.days } }
fun hitting[c: Cargo, p: Piece]: set Agreement { { a: effective[c] | p in a.range } }

// 状態不変条件1
fact noOverlap {
  all disj a, b: Agreement | a.with = b.with and some a.days & b.days implies no a.range & b.range
}

// 満たす結果1：どの荷も、約束だけで決まるか、基準運賃表だけで決まるかのどちらかである。
assert oneAnswer {
  all c: Cargo | (no effective[c]) or (all p: c.loaded | one hitting[c, p])
}
check oneAnswer for 4 expect 1
