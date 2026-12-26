// 支払いがどうまとまっても分かれても、前の分け方を引き継ぐかの答えが一つに決まるか（直した後）。
// 確かめる決まりと性質：
//   支払いの分け方の業務知識「前の分け方を引き継ぐか」 → exactlyOneAnswer、inheritedIsWhatWasDecided、inheritedFits
//
// 組み替え（Regroup）は、いくつかの支払いが、いくつかの支払いに変わることである。二件が一件にまとまる、一件が二件に分かれる、
// 二件が別の二件に組み直される、のどれも表す。組み替えは続けて起こりうる。
//
// 捨てたもの：内訳の中身（一つの Split が、一つの分け方を表す）、返金、組み替えの間の金額の関係、知らせの届く順。
//
//   alloy exec -f -t none 分け方の引き継ぎ.als
//     → すべて期待どおり。反例は無い。引き継ぐ例、組み直して引き継がない例、二回続けて引き継ぐ例がある。

sig Split { total: one Int }
sig Payment { yen: one Int, own: lone Split, inherited: lone Split }
sig Regroup { olds: some Payment, news: some Payment }

abstract sig Answer {}
one sig Inherit, DecideAgain extends Answer {}

fact amounts { all p: Payment | p.yen >= 1 and p.yen <= 3
  all s: Split | s.total >= 1 and s.total <= 3 }
// 一つの支払いは、一度だけ生まれ、一度だけ別の支払いに変わる。たどっても、自分に戻らない。
fact onceEach { all p: Payment | lone olds.p and lone news.p }
fact noReturn { no p: Payment | p in p.^(~news.olds) }
// 槙野が決めた分け方の合計は、その支払いの金額に等しい（状態不変条件1）。
fact ownFits { all p: Payment | all s: p.own | s.total = p.yen }

// ある支払いの、いまの分け方。槙野が決めたものがあればそれを、無ければ引き継いだものを使う。
fun held[p: Payment]: set Split { some p.own implies p.own else p.inherited }
fun heldBefore[g: Regroup]: set Split { { s: Split | some p: g.olds | s in held[p] } }

// 変わった後の支払いが一件で、前に決めてあった分け方が一種類で、合計が新しい金額に等しいときだけ、引き継ぐ。
pred canInherit[g: Regroup, p: Payment] { one g.news and one heldBefore[g] and heldBefore[g].total = p.yen }
fun answers[g: Regroup, p: Payment]: set Answer {
  { a: Answer | (a = Inherit and canInherit[g, p]) or (a = DecideAgain and not canInherit[g, p]) }
}
pred follow {
  all p: Payment | no news.p implies no p.inherited
  all g: Regroup, p: g.news | p.inherited = (Inherit in answers[g, p] implies heldBefore[g] else none)
}

assert exactlyOneAnswer { follow implies all g: Regroup, p: g.news | one answers[g, p] }
// 引き継いだ分け方は、前のどの支払いの分け方とも食い違わず、元をたどると槙野が決めたものである。
assert inheritedIsWhatWasDecided {
  follow implies all g: Regroup, p: g.news | some p.inherited implies
    (all q: g.olds | held[q] in p.inherited) and p.inherited in p.^(~news.olds).own
}
assert inheritedFits { follow implies all p: Payment | all s: p.inherited | s.total = p.yen }
check exactlyOneAnswer for 5 but 3 Regroup, 4 Int expect 0
check inheritedIsWhatWasDecided for 5 but 3 Regroup, 4 Int expect 0
check inheritedFits for 5 but 3 Regroup, 4 Int expect 0

// 前件に届く例：決めてある支払いと、まだ決めていない支払いがまとまり、引き継ぐ。BDD-BUSINESS-SHARE-005。
run mergedInherits {
  follow and some g: Regroup | #g.olds = 2 and one g.news and (some q: g.olds | no held[q]) and some g.news.inherited
} for 5 but 3 Regroup, 4 Int expect 1
// 前件に届く例：同じ分け方の二件が、別の二件に組み直され、引き継がない。
run regroupedDecidesAgain {
  follow and some g: Regroup | #g.olds = 2 and #g.news = 2 and one heldBefore[g] and (all q: g.olds | some held[q]) and no g.news.inherited
} for 5 but 3 Regroup, 4 Int expect 1
// 前件に届く例：違う分け方の二件がまとまり、引き継がない。
run differentDecidesAgain {
  follow and some g: Regroup | #g.olds = 2 and one g.news and #heldBefore[g] = 2 and no g.news.inherited
} for 5 but 3 Regroup, 4 Int expect 1
// 前件に届く例：引き継いだ支払いがもう一度まとまり、同じ分け方を引き継ぐ。
run inheritedTwice {
  follow and some disj g, h: Regroup | some g.news & h.olds and #h.olds = 2 and some g.news.inherited and no g.news.own and some h.news.inherited
} for 5 but 3 Regroup, 4 Int expect 1
