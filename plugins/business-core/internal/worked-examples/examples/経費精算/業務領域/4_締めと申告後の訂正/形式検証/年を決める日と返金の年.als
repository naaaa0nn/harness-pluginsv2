// 届いた日、使い始めた日、返金が決まった日がどう年をまたいでも、どの金額も正しい一つの年に一度だけ入るか。
// 確かめる決まりと、性質の名前：
//   業務知識 導出「年を決める日」、「事業分が入る年」            rightTotal、noOrphanRefund
//   業務知識 状態不変条件1「どの事業分も、入る年は一つだけである」 everyGoodsAnswered
//   業務知識 導出「事業分が入る年」の、決まった日が分からない返金   neverWrongYear、openIsShown
//
// 捨てたもの：金額、家事按分の割合、サービスと家賃。サービスは受けた日、家賃は住む月だけで決まり、日付の組み合わせが起きない。
// 日付は二つの年にまたがる六つまで、品物は三つまでとした。返金は、全額の一度だけとした。
//
//   alloy exec -f -t none 年を決める日と返金の年.als
//     → すべて期待どおり。五つの性質に反例は無い。

open util/ordering[Day]
sig Day { year: one Year }
abstract sig Year {}
one sig Y2026, Y2027 extends Year {}
abstract sig Basis {}
one sig Arrived, Used extends Basis {}
sig Goods {
  basis: one Basis,       // 年を決める日を、届いた日にするか、使い始めた日にするか。品物ごとに、槙野が選ぶ
  arrived: lone Day,      // 届いた日。まだなら無い
  started: lone Day,      // 仕事に使い始めた日。まだなら無い
  refunded: lone Day,     // 返金が決まった日。無ければ返金は無い
  returned: lone Day      // お金が戻った日。まだなら無い
}

// 前提：2026年の日は、どれも2027年の日より前にある。どちらの年にも日がある。
// 使い始めるのは、届いた日以後である。返金が決まった後に、届くことも、使い始めることも無い。
fact {
  all a, b: Day | (a.year = Y2026 and b.year = Y2027) implies lt[a, b]
  Year = Day.year
  all g: Goods {
    some g.started implies (some g.arrived and lte[g.arrived, g.started])
    (some g.started and some g.refunded) implies lte[g.started, g.refunded]
    (some g.arrived and some g.refunded) implies lte[g.arrived, g.refunded]
    some g.returned implies (some g.refunded and lte[g.refunded, g.returned])
  }
}

// 業務の前提から、決まりとは別に書いた正しい答え。
// 届いた日を選んだ物は、届けば経費になる。ほかの物は、使い始めれば経費になる。経費になった物の返金だけが、経費を減らす。
pred rightPaid[g: Goods, y: Year] { (g.basis = Arrived and y in g.arrived.year) or (g.basis = Used and y in g.started.year) }
pred rightRefund[g: Goods, y: Year] { (some z: Year | rightPaid[g, z]) and y in g.refunded.year }

// 年を決める日。
fun decisive[g: Goods]: lone Day { g.basis = Arrived => g.arrived else g.started }
// 代金は、年を決める日の年に入る。その日がまだ無ければ、どの年にも入らない。
fun paidYear[g: Goods]: set Year { decisive[g].year }
// 年を決める日以後の返金は、返金が決まった日の年で引く。それより前の返金は、代金の側を減らし、どの年でも引かない。
fun refundYear[g: Goods]: set Year { (some decisive[g]) => g.refunded.year else none }
// どの年にも入れていないと、槙野に示す品物。
pred undecided[g: Goods] { no decisive[g] and no g.refunded }
// 経費に入らないまま返し、経費にならないと決まった品物。
pred cancelled[g: Goods] { no decisive[g] and some g.refunded }

sig Unknown in Goods {}   // お金は戻ったが、返金が決まった日が分からない品物
fact { all g: Unknown | some g.returned }
// 返金が決まった日が分からない間の、ありうる年。年を決める日の年から、お金が戻った日の年までである。
fun possibleYears[g: Goods]: set Year {
  (some decisive[g]) => { y: Year | some d: Day | d.year = y and lte[decisive[g], d] and lte[d, g.returned] } else none
}
// 引く年。決まった日が分からなければ、ありうる年が一つの時だけ引く。
fun shownYears[g: Goods]: set Year { g in Unknown => (one possibleYears[g] => possibleYears[g] else none) else refundYear[g] }
// 引く年が決まっていないと、槙野に示す返金。
pred yearOpen[g: Goods] { g in Unknown and not lone possibleYears[g] }

assert rightTotal { all g: Goods, y: Year | (y in paidYear[g] iff rightPaid[g, y]) and (y in refundYear[g] iff rightRefund[g, y]) }
check rightTotal for 6 but 2 Year, 3 Goods expect 0
// 代金がどの年にも入っていないのに、返金だけが経費を減らすことは無い。
assert noOrphanRefund { all g: Goods | some refundYear[g] implies some paidYear[g] }
check noOrphanRefund for 6 but 2 Year, 3 Goods expect 0
// どの品物も、一つの年に入る、まだ決まらないと示す、経費にならないと決まる、のちょうど一つである。
assert everyGoodsAnswered {
  all g: Goods {
    lone paidYear[g]
    some paidYear[g] or undecided[g] or cancelled[g]
    not (some paidYear[g] and undecided[g])
    not (some paidYear[g] and cancelled[g])
    not (undecided[g] and cancelled[g])
  }
}
check everyGoodsAnswered for 6 but 2 Year, 3 Goods expect 0
// 正しい年でない年の経費から、引かない。
assert neverWrongYear { all g: Goods, y: Year | y in shownYears[g] implies rightRefund[g, y] }
check neverWrongYear for 6 but 2 Year, 3 Goods expect 0
// 正しい年から引いていなければ、引く年が決まっていないと示す。
assert openIsShown { all g: Goods, y: Year | (rightRefund[g, y] and y not in shownYears[g]) implies yearOpen[g] }
check openIsShown for 6 but 2 Year, 3 Goods expect 0

// 2026年に使い始め、返金が決まった日が分からないまま、2027年にお金が戻る。どの年からも引かずに示す（BDD-YEAR-CLOSING-041）。
run unknownAcrossYears { some g: Unknown | g.started.year = Y2026 and g.returned.year = Y2027 and yearOpen[g] and no shownYears[g] } for 6 but 2 Year expect 1
// 2027年に使い始め、2027年にお金が戻る。決まった日が分からなくても、年は一つに決まる。
run unknownSameYear { some g: Unknown | g.basis = Used and g.started.year = Y2027 and not yearOpen[g] and shownYears[g] = Y2027 } for 6 but 2 Year expect 1
// 2026年に使い始め、2027年に返金が決まる（椅子）。
run refundNextYear { some g: Goods | g.basis = Used and g.started.year = Y2026 and g.refunded.year = Y2027 and paidYear[g] = Y2026 and refundYear[g] = Y2027 } for 6 but 2 Year expect 1
// 2026年に届き、使い始める前の2027年に返す。どちらの年にも入らない。
run refundBeforeUse { some g: Goods | g.basis = Used and g.arrived.year = Y2026 and no g.started and g.refunded.year = Y2027 and no paidYear[g] and no refundYear[g] } for 6 but 2 Year expect 1
// 2026年に届き、2027年に使い始める。
run startedNextYear { some g: Goods | g.basis = Used and g.arrived.year = Y2026 and g.started.year = Y2027 and paidYear[g] = Y2027 } for 6 but 2 Year expect 1
// 届いたが、まだ使い始めていない。
run notStarted { some g: Goods | g.basis = Used and some g.arrived and undecided[g] } for 6 but 2 Year expect 1
// 届いた日を選んだ物を、翌年に使い始める。届いた2026年に入る（BDD-YEAR-CLOSING-038）。
run arrivedUsedNextYear { some g: Goods | g.basis = Arrived and g.arrived.year = Y2026 and g.started.year = Y2027 and paidYear[g] = Y2026 } for 6 but 2 Year expect 1
// 届いた日を選んだ物を、開けないまま翌年返す。代金は2026年に入り、返金は2027年に引く。
run arrivedRefundNextYear { some g: Goods | g.basis = Arrived and g.arrived.year = Y2026 and no g.started and g.refunded.year = Y2027 and paidYear[g] = Y2026 and refundYear[g] = Y2027 } for 6 but 2 Year expect 1
// 届いた日を選んだ物を、届く前に取り消す。どちらの年にも入らない。
run arrivedCancelled { some g: Goods | g.basis = Arrived and no g.arrived and some g.refunded and no paidYear[g] and no refundYear[g] } for 6 but 2 Year expect 1
