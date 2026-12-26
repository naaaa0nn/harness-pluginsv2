// 届いた日、使い始めた日、返金が決まった日がどう年をまたいでも、どの金額も正しい一つの年に一度だけ入るか（直す前）。
// 前提、捨てたもの、性質と決まりの対応は「使い始めた日と返金の年.als」と同じである。違うのは、年の求め方だけである。
// 直す前の決まり：届いた品物の代金は、届いた日の年に入れる。返金は、いつ使い始めたかを見ず、返金が決まった年で引く。
//
//   alloy exec -f -t none 使い始めた日と返金の年_直す前.als
//     → rightTotal に反例がある。年末に届き、年明けに使い始めた品物が、一年早く経費になる。
//     → everyGoodsAnswered に反例がある。届いて経費に入れた品物を、使い始める前に返すと、「経費に入れた」と「経費にならない」の両方の答えが出る。
//
// 届いた日の代わりに使い始めた日を使い、返金の決まりだけを直さない形も、paidYearOnUse で試す。
//     → noOrphanRefundOnUse に反例がある。使い始める前に返した品物の代金はどの年にも入らず、返金だけが翌年の経費を減らす。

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

fun paidYear[g: Goods]: set Year { g.arrived.year }
fun refundYear[g: Goods]: set Year { g.refunded.year }
pred undecided[g: Goods] { no g.arrived }
pred cancelled[g: Goods] { no g.started and some g.refunded }

// 業務の前提から、上の決まりとは別に書いた正しい答え。使い始めた物だけが経費になり、経費になった物の返金だけが経費を減らす。
pred rightPaid[g: Goods, y: Year] { some d: Day | d = g.started and d.year = y }
pred rightRefund[g: Goods, y: Year] { some g.started and some d: Day | d = g.refunded and d.year = y }

assert rightTotal { all g: Goods, y: Year | (y in paidYear[g] iff rightPaid[g, y]) and (y in refundYear[g] iff rightRefund[g, y]) }
check rightTotal for 6 but 2 Year, 3 Goods expect 1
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
check everyGoodsAnswered for 6 but 2 Year, 3 Goods expect 1

// 使い始めた日で代金の年を決め、返金の決まりは直さない形。
fun paidYearOnUse[g: Goods]: set Year { g.started.year }
assert noOrphanRefundOnUse { all g: Goods | some refundYear[g] implies some paidYearOnUse[g] }
check noOrphanRefundOnUse for 6 but 2 Year, 3 Goods expect 1
