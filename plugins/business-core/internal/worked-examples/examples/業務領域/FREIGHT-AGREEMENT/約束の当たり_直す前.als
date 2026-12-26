// 荷の同じ一枚に、二つの約束が当たらないか（直す前）。
// 確かめる決まり：運送の約束の業務知識「状態不変条件1　同じ部分に、同じ日に効く約束は一つ」。
// 「直した後」との違いは、fact noOverlap が無いことだけである。捨てたものと、語の意味は「約束の当たり.als」に書く。
//
//   alloy exec -f -t none 約束の当たり_直す前.als
//     → neverTwoAnswers に反例が出る。約束を改めたのに前の約束を終わらせないと、同じ一枚に二つの単価が当たる。

sig Shipper {}
sig Day {}
sig Piece {}
sig Agreement { with: one Shipper, range: some Piece, days: some Day }
sig Cargo { from: one Shipper, taken: one Day, loaded: some Piece }

fun effective[c: Cargo]: set Agreement { { a: Agreement | a.with = c.from and c.taken in a.days } }
fun hitting[c: Cargo, p: Piece]: set Agreement { { a: effective[c] | p in a.range } }

// 満たす結果1：荷の一枚に、二つの答えは無い。
assert neverTwoAnswers { all c: Cargo, p: c.loaded | lone hitting[c, p] }
check neverTwoAnswers for 4 expect 1
