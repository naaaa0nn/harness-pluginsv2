// 届いた日、使い始めた日、返金が決まった日がどう年をまたいでも、どの金額も正しい一つの年に一度だけ入るか（条件を外したもの）。
// 前提、捨てたもの、性質と決まりの対応は「年を決める日と返金の年.als」と同じである。違うのは、年の求め方だけである。
//
//   alloy exec -f -t none 年を決める日と返金の年_直す前.als
//     → どの性質にも反例がある。何が起きるかは、検証の記録の「年を決める日と、返金が年をまたぐ」に書いた。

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

// 選んだ日を見ず、届いた日の年に代金を入れ、返金はいつも、返金が決まった年で引く形。
fun paidYear[g: Goods]: set Year { g.arrived.year }
fun refundYear[g: Goods]: set Year { g.refunded.year }
pred undecided[g: Goods] { no g.arrived }
pred cancelled[g: Goods] { some g.refunded and (g.basis = Arrived => no g.arrived else no g.started) }
assert rightTotal { all g: Goods, y: Year | y in paidYear[g] iff rightPaid[g, y] }
check rightTotal for 6 but 2 Year, 3 Goods expect 1
assert everyGoodsAnswered {
  all g: Goods {
    some paidYear[g] or undecided[g] or cancelled[g]
    not (some paidYear[g] and undecided[g])
    not (some paidYear[g] and cancelled[g])
  }
}
check everyGoodsAnswered for 6 but 2 Year, 3 Goods expect 1

// 代金は選んだ日で決めるのに、返金はいつも、返金が決まった年で引く形。
fun paidYearAsPicked[g: Goods]: set Year { (g.basis = Arrived => g.arrived else g.started).year }
assert noOrphanRefund { all g: Goods | some refundYear[g] implies some paidYearAsPicked[g] }
check noOrphanRefund for 6 but 2 Year, 3 Goods expect 1

// 代金は選んだ日で決めるのに、返金は、使い始めた後だけ引く形。
assert refundOnUse { all g: Goods, y: Year | (some g.started and y in g.refunded.year) iff rightRefund[g, y] }
check refundOnUse for 6 but 2 Year, 3 Goods expect 1

// 返金が決まった日が分からない品物で、お金が戻った日を、決まった日の代わりに使う形。
assert returnedYearInstead { all g: Goods, y: Year | (some g.returned and some paidYearAsPicked[g] and y in g.returned.year) implies rightRefund[g, y] }
check returnedYearInstead for 6 but 2 Year, 3 Goods expect 1

// 返金が決まった日が分からない間、ありうる年のすべてから引いておく形。
fun possibleYears[g: Goods]: set Year { { y: Year | some d: Day | d.year = y and lte[(g.basis = Arrived => g.arrived else g.started), d] and lte[d, g.returned] } }
assert heldEverywhere { all g: Goods, y: Year | (some paidYearAsPicked[g] and some g.returned and y in possibleYears[g]) implies rightRefund[g, y] }
check heldEverywhere for 6 but 2 Year, 3 Goods expect 1
