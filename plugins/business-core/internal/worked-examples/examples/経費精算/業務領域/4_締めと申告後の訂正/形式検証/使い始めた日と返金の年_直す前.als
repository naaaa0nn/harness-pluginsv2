// 届いた日、使い始めた日、返金が決まった日がどう年をまたいでも、どの金額も正しい一つの年に一度だけ入るか（条件を外したもの）。
// 前提、捨てたもの、性質と決まりの対応は「使い始めた日と返金の年.als」と同じである。違うのは、年の求め方だけである。
// 外した決まり：消耗品も、ほかの品物も、届いた日の年に代金を入れる。返金は、いつ使い始めたかを見ず、返金が決まった年で引く。
//
//   alloy exec -f -t none 使い始めた日と返金の年_直す前.als
//     → rightTotal に反例がある。年末に届き、年明けに使い始めた品物が、一年早く経費になる。
//     → noOrphanRefund に反例がある。届く前に取り消した品物の返金だけが、経費を減らす。
//     → everyGoodsAnswered に反例がある。届いて経費に入れた品物を、使い始める前に返すと、「経費に入れた」と「経費にならない」の両方の答えが出る。
//
// 届いた日の代わりに使い始めた日を使い、返金の決まりだけを直さない形も、paidYearOnUse で試す。
//     → noOrphanRefundOnUse に反例がある。使い始める前に返した品物の代金はどの年にも入らず、返金だけが翌年の経費を減らす。
// 消耗品も使い始めた日で決める形は、supplyYearOnUse と supplyRefundOnUse で試す。
//     → supplyYearOnUse に反例がある。年末に届いた消耗品が、使い始めた日を尋ねない限り、届いた年に入らない。
//     → supplyRefundOnUse に反例がある。届いた年の経費に入れた消耗品を、開けずに翌年返すと、返金がどの年でも引かれない。
//
// 返金が決まった日が分からない間、お金が戻った日を代わりに使う形は、returnedYearInstead で試す。
//     → 反例がある。年末に決まった返金を翌年から引き、前の年の経費を多く示す。

open util/ordering[Day]
sig Day { year: one Year }
abstract sig Year {}
one sig Y2026, Y2027 extends Year {}
sig Goods {
  arrived: lone Day,      // 届いた日。まだなら無い
  started: lone Day,      // 仕事に使い始めた日。まだなら無い
  refunded: lone Day,     // 返金が決まった日。無ければ返金は無い
  returned: lone Day      // お金が戻った日。まだなら無い
}
sig Supply in Goods {}    // 毎年買う消耗品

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

fun paidYear[g: Goods]: set Year { g.arrived.year }
fun refundYear[g: Goods]: set Year { g.refunded.year }
pred undecided[g: Goods] { no g.arrived }
pred cancelled[g: Goods] { some g.refunded and (g in Supply => no g.arrived else no g.started) }

// 業務の前提から、上の決まりとは別に書いた正しい答え。届いた消耗品と、使い始めたほかの物だけが経費になり、経費になった物の返金だけが経費を減らす。
pred rightPaid[g: Goods, y: Year] { (g in Supply and y in g.arrived.year) or (g not in Supply and y in g.started.year) }
pred rightRefund[g: Goods, y: Year] { (some z: Year | rightPaid[g, z]) and some d: Day | d = g.refunded and d.year = y }

assert rightTotal { all g: Goods - Supply, y: Year | (y in paidYear[g] iff rightPaid[g, y]) and (y in refundYear[g] iff rightRefund[g, y]) }
check rightTotal for 6 but 2 Year, 3 Goods expect 1
// 代金がどの年にも入っていないのに、返金だけが経費を減らすことは無い。
assert noOrphanRefund { all g: Goods | some refundYear[g] implies some paidYear[g] }
check noOrphanRefund for 6 but 2 Year, 3 Goods expect 1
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
check everyGoodsAnswered for 6 but 2 Year, 3 Goods expect 1

// 使い始めた日で代金の年を決め、返金の決まりは直さない形。
fun paidYearOnUse[g: Goods]: set Year { g.started.year }
assert noOrphanRefundOnUse { all g: Goods | some refundYear[g] implies some paidYearOnUse[g] }
check noOrphanRefundOnUse for 6 but 2 Year, 3 Goods expect 1

// 消耗品も、使い始めた日で代金の年を決める形。
assert supplyYearOnUse { all g: Supply, y: Year | y in paidYearOnUse[g] iff rightPaid[g, y] }
check supplyYearOnUse for 6 but 2 Year, 3 Goods expect 1
// 消耗品の代金は届いた日で決めるのに、返金は使い始めた後だけ引く形。
assert supplyRefundOnUse { all g: Supply, y: Year | (some g.started and y in g.refunded.year) iff rightRefund[g, y] }
check supplyRefundOnUse for 6 but 2 Year, 3 Goods expect 1

// 返金が決まった日が分からない品物で、お金が戻った日を、決まった日の代わりに使う形。
assert returnedYearInstead { all g: Goods, y: Year | (some g.returned and rightRefund[g, y]) implies y in g.returned.year }
check returnedYearInstead for 6 but 2 Year, 3 Goods expect 1
