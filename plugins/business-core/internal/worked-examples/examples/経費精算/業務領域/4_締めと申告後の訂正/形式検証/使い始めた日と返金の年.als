// 届いた日、使い始めた日、返金が決まった日がどう年をまたいでも、どの金額も正しい一つの年に一度だけ入るか（直した後）。
// 確かめる決まりと、性質の名前：
//   業務知識 導出「事業分が入る年」                       rightTotal、noOrphanRefund
//   業務知識 状態不変条件1「どの事業分も、入る年は一つだけである」 everyGoodsAnswered
//
// 捨てたもの：金額、家事按分の割合、サービスと家賃。サービスは受けた日、家賃は住む月だけで決まり、日付の組み合わせが起きない。
// 日付は二つの年にまたがる六つまで、品物は三つまでとした。返金は、全額の一度だけとした。
//
//   alloy exec -f -t none 使い始めた日と返金の年.als
//     → すべて期待どおり。三つの性質に反例は無い。返金が年をまたぐ例、使い始める前に返す例、翌年に使い始める例、まだ使い始めていない例がある。

open util/ordering[Day]
sig Day { year: one Year }
abstract sig Year {}
one sig Y2026, Y2027 extends Year {}
sig Goods {
  arrived: one Day,
  started: lone Day,      // 仕事に使い始めた日。まだなら無い
  refunded: lone Day      // 返金が決まった日。無ければ返金は無い
}

// 前提：2026年の日は、どれも2027年の日より前にある。どちらの年にも日がある。
// 使い始めるのは、届いた日以後である。返金が決まった後に、使い始めることは無い。
fact {
  all a, b: Day | (a.year = Y2026 and b.year = Y2027) implies lt[a, b]
  Year = Day.year
  all g: Goods {
    some g.started implies lte[g.arrived, g.started]
    (some g.started and some g.refunded) implies lte[g.started, g.refunded]
  }
}

// 使い始めた品物の代金は、使い始めた日の年に入る。まだ使い始めていなければ、どの年にも入らない。
fun paidYear[g: Goods]: set Year { g.started.year }
// 使い始めた後の返金は、返金が決まった日の年で引く。使い始める前の返金は、代金の側を減らし、どの年でも引かない。
fun refundYear[g: Goods]: set Year { (some g.started) => g.refunded.year else none }
// どの年にも入れていないと、槙野に示す品物。
pred undecided[g: Goods] { no g.started and no g.refunded }
// 使い始めないまま返し、経費にならないと決まった品物。
pred cancelled[g: Goods] { no g.started and some g.refunded }

// 業務の前提から、上の決まりとは別に書いた正しい答え。使い始めた物だけが経費になり、経費になった物の返金だけが経費を減らす。
pred rightPaid[g: Goods, y: Year] { some d: Day | d = g.started and d.year = y }
pred rightRefund[g: Goods, y: Year] { some g.started and some d: Day | d = g.refunded and d.year = y }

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

// 2026年に使い始め、2027年に返金が決まる（椅子、BDD-YEAR-CLOSING-004）。
run refundNextYear { some g: Goods | g.started.year = Y2026 and g.refunded.year = Y2027 and paidYear[g] = Y2026 and refundYear[g] = Y2027 } for 6 but 2 Year expect 1
// 2026年に届き、使い始める前の2027年に返す。どちらの年にも入らない（BDD-YEAR-CLOSING-005）。
run refundBeforeUse { some g: Goods | g.arrived.year = Y2026 and no g.started and g.refunded.year = Y2027 and no paidYear[g] and no refundYear[g] } for 6 but 2 Year expect 1
// 2026年に届き、2027年に使い始める。
run startedNextYear { some g: Goods | g.arrived.year = Y2026 and g.started.year = Y2027 and paidYear[g] = Y2027 } for 6 but 2 Year expect 1
// 届いたが、まだ使い始めていない。
run notStarted { some g: Goods | undecided[g] } for 6 but 2 Year expect 1
