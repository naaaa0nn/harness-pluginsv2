// 荷の同じ一枚に、二つの約束が当たらないか（直した後）。
// 確かめる決まり：運送の約束の業務知識「状態不変条件1　同じ部分に、同じ日に効く約束は一つ」。
//
// 捨てたもの：単価、何を数えるか、二社の分け方。どれも、当たる約束が決まった後の話だからである。
// 区間は当たる約束を決める鍵なので、捨てない。Shipper を「荷主と区間の組」と読む。
// 荷の枚数の順（16枚目まで、17枚目から）も捨て、「範囲は枚の集まり」とだけ置いた。順が無くても、重なりとすき間は表せる。
//
//   alloy exec -f -t none 約束の当たり.als    → すべて期待どおり

sig Shipper {}
sig Day {}
sig Piece {}   // 荷の一枚目、二枚目…の、数える位置
sig Agreement { with: one Shipper, range: some Piece, days: some Day }
sig Cargo { from: one Shipper, taken: one Day, loaded: some Piece }

// 預かった日に効いている、その荷主の約束
fun effective[c: Cargo]: set Agreement { { a: Agreement | a.with = c.from and c.taken in a.days } }
fun hitting[c: Cargo, p: Piece]: set Agreement { { a: effective[c] | p in a.range } }

// 状態不変条件1
fact noOverlap {
  all disj a, b: Agreement | a.with = b.with and some a.days & b.days implies no a.range & b.range
}
// 満たす結果1：荷の一枚に、二つの答えは無い。
assert neverTwoAnswers { all c: Cargo, p: c.loaded | lone hitting[c, p] }
check neverTwoAnswers for 4 expect 0

// 未決の場面に届く例：一枚目には約束があり、二枚目には無い。残りをどうするかは、業務知識の照合・決定待ちにある。
// 前提を足して消さない。結ぶ時に拒むか、基準運賃表を当てるかは、決める人がまだ選んでいない。
run partlyCovered { some c: Cargo | some effective[c] and some p: c.loaded | no hitting[c, p] } for 4 expect 1

// 前件に届く例：一つの荷に二つの約束が当たる（東洋建材の18枚）。
run twoAgreementsOnOneCargo { some c: Cargo | #{ a: effective[c] | some a.range & c.loaded } = 2 } for 4 expect 1
// 前件に届く例：同じ荷主の約束が、日によって替わる。
run agreementChanges { some disj c, d: Cargo | c.from = d.from and some effective[c] and some effective[d] and no effective[c] & effective[d] } for 4 expect 1
// 前件に届く例：約束の無い荷主の荷。
run standardTable { some c: Cargo | no effective[c] } for 4 expect 1
