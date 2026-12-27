// 届いた日、使い始めた日、返金が決まった日がどう年をまたいでも、どの金額も正しい一つの年に一度だけ入るか（直した後）。
// 確かめる決まりと、性質の名前：
//   業務知識 導出「品物の年を決める日」、「事業分が入る年」        rightTotal、noOrphanRefund
//   業務知識 状態不変条件1「どの事業分も、入る年は一つだけである」 everyGoodsAnswered
//   業務知識 導出「事業分が入る年」の、決まった日が分からない返金   neverTooMuch、openIsShown
//   業務知識 行為「消耗品の年の決め方を変える」のフレーム条件       filedYearKept
//
// 捨てたもの：金額、家事按分の割合、サービスと家賃。サービスは受けた日、家賃は住む月だけで決まり、日付の組み合わせが起きない。
// 日付は二つの年にまたがる六つまで、品物は三つ、消耗品の年の決め方は二通りまでとした。返金は、全額の一度だけとした。
//
//   alloy exec -f -t none 使い始めた日と返金の年.als
//     → すべて期待どおり。六つの性質に反例は無い。返金が年をまたぐ例、使い始める前に返す例、翌年に使い始める例、まだ使い始めていない例、返金が決まった日が分からない例、
//       年末に届いた消耗品を翌年に使い始める例、開けずに翌年返す例、届く前に取り消す例、年の決め方を変える例がある。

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
sig Unknown in Goods {}   // お金は戻ったが、返金が決まった日が分からない品物
sig Supply in Goods {}    // 毎年買う消耗品。ほかの品物は、使い始めた日で年を決める
abstract sig Basis {}
one sig Arrived, Used extends Basis {}
sig Rule { by: Year -> one Basis }   // 消耗品の年の決め方。何年に届いた物かで決まる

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
    g in Unknown implies some g.returned
  }
}

// 年を決める日。消耗品は、届いた年の決め方に従う。ほかの品物は、使い始めた日である。
fun decisive[r: Rule, g: Goods]: lone Day { (g in Supply and r.by[g.arrived.year] = Arrived) => g.arrived else g.started }
// 代金は、年を決める日の年に入る。その日がまだ無ければ、どの年にも入らない。
fun paidYear[r: Rule, g: Goods]: set Year { decisive[r, g].year }
// 年を決める日以後の返金は、返金が決まった日の年で引く。それより前の返金は、代金の側を減らし、どの年でも引かない。
fun refundYear[r: Rule, g: Goods]: set Year { (some decisive[r, g]) => g.refunded.year else none }
// どの年にも入れていないと、槙野に示す品物。
pred undecided[r: Rule, g: Goods] { no decisive[r, g] and no g.refunded }
// 経費に入らないまま返し、経費にならないと決まった品物。
pred cancelled[r: Rule, g: Goods] { no decisive[r, g] and some g.refunded }

// 返金が決まった日が分からない間に、経費から引いておく年。年を決める日の年から、お金が戻った日の年までのすべてである。
fun heldYears[r: Rule, g: Goods]: set Year {
  (some decisive[r, g]) => { y: Year | some d: Day | d.year = y and lte[decisive[r, g], d] and lte[d, g.returned] } else none
}
// 示す返金の年。決まった日が分かれば一つ、分からなければ、ありうるすべてである。
fun shownYears[r: Rule, g: Goods]: set Year { g in Unknown => heldYears[r, g] else refundYear[r, g] }
pred yearOpen[r: Rule, g: Goods] { g in Unknown and not lone heldYears[r, g] }

// 業務の前提から、上の決まりとは別に書いた正しい答え。
// 届いた日で決める年の消耗品は、届けば経費になる。ほかの物は、使い始めれば経費になる。経費になった物の返金だけが、経費を減らす。
pred rightPaid[r: Rule, g: Goods, y: Year] {
  (g in Supply and some d: Day | d = g.arrived and d.year = y and r.by[y] = Arrived)
  or ((g not in Supply or r.by[g.arrived.year] = Used) and some d: Day | d = g.started and d.year = y)
}
pred rightRefund[r: Rule, g: Goods, y: Year] { (some z: Year | rightPaid[r, g, z]) and some d: Day | d = g.refunded and d.year = y }

assert rightTotal { all r: Rule, g: Goods, y: Year | (y in paidYear[r, g] iff rightPaid[r, g, y]) and (y in refundYear[r, g] iff rightRefund[r, g, y]) }
check rightTotal for 6 but 2 Year, 3 Goods, 2 Rule expect 0
// 代金がどの年にも入っていないのに、返金だけが経費を減らすことは無い。
assert noOrphanRefund { all r: Rule, g: Goods | some refundYear[r, g] implies some paidYear[r, g] }
check noOrphanRefund for 6 but 2 Year, 3 Goods, 2 Rule expect 0
// どの品物も、一つの年に入る、まだ決まらないと示す、経費にならないと決まる、のちょうど一つである。
assert everyGoodsAnswered {
  all r: Rule, g: Goods {
    lone paidYear[r, g]
    some paidYear[r, g] or undecided[r, g] or cancelled[r, g]
    not (some paidYear[r, g] and undecided[r, g])
    not (some paidYear[r, g] and cancelled[r, g])
    not (undecided[r, g] and cancelled[r, g])
  }
}
check everyGoodsAnswered for 6 but 2 Year, 3 Goods, 2 Rule expect 0
// 2027年に届いた物からの決め方を変えても、申告した2026年に入る物と返金は変わらない。
assert filedYearKept {
  all r, n: Rule | r.by[Y2026] = n.by[Y2026] implies
    all g: Goods | (Y2026 in paidYear[r, g] iff Y2026 in paidYear[n, g]) and (Y2026 in refundYear[r, g] iff Y2026 in refundYear[n, g])
}
check filedYearKept for 6 but 2 Year, 3 Goods, 2 Rule expect 0

// 返金が決まった日が分からなくても、正しい年の経費からは、必ず引いてある。どの年の経費も、正しい額より多く示さない。
assert neverTooMuch { all r: Rule, g: Goods, y: Year | rightRefund[r, g, y] implies y in shownYears[r, g] }
check neverTooMuch for 6 but 2 Year, 3 Goods, 2 Rule expect 0
// 正しい年のほかの年からも引いてあれば、年が決まっていないと示す。
assert openIsShown { all r: Rule, g: Goods | (some y: Year | y in shownYears[r, g] and not rightRefund[r, g, y]) implies yearOpen[r, g] }
check openIsShown for 6 but 2 Year, 3 Goods, 2 Rule expect 0

// 2026年に使い始め、返金が決まった日が分からないまま、2027年にお金が戻る。どちらの年からも引く（BDD-YEAR-CLOSING-041）。
run unknownAcrossYears { some r: Rule, g: Unknown | g.started.year = Y2026 and g.returned.year = Y2027 and yearOpen[r, g] and shownYears[r, g] = Year } for 6 but 2 Year expect 1
// 2027年に使い始め、2027年にお金が戻る。決まった日が分からなくても、年は一つに決まる。
run unknownSameYear { some r: Rule, g: Unknown - Supply | g.started.year = Y2027 and not yearOpen[r, g] and shownYears[r, g] = Y2027 } for 6 but 2 Year expect 1
// 2026年に使い始め、2027年に返金が決まる（椅子、BDD-YEAR-CLOSING-004）。
run refundNextYear { some r: Rule, g: Goods - Supply | g.started.year = Y2026 and g.refunded.year = Y2027 and paidYear[r, g] = Y2026 and refundYear[r, g] = Y2027 } for 6 but 2 Year expect 1
// 2026年に届き、使い始める前の2027年に返す。どちらの年にも入らない（BDD-YEAR-CLOSING-005）。
run refundBeforeUse { some r: Rule, g: Goods - Supply | g.arrived.year = Y2026 and no g.started and g.refunded.year = Y2027 and no paidYear[r, g] and no refundYear[r, g] } for 6 but 2 Year expect 1
// 2026年に届き、2027年に使い始める。
run startedNextYear { some r: Rule, g: Goods - Supply | g.arrived.year = Y2026 and g.started.year = Y2027 and paidYear[r, g] = Y2027 } for 6 but 2 Year expect 1
// 届いたが、まだ使い始めていない。
run notStarted { some r: Rule, g: Goods - Supply | some g.arrived and undecided[r, g] } for 6 but 2 Year expect 1
// 2026年に届いた消耗品を、2027年に使い始める。届いた2026年に入る（BDD-YEAR-CLOSING-038）。
run supplyUsedNextYear { some r: Rule, g: Supply | r.by[Y2026] = Arrived and g.arrived.year = Y2026 and g.started.year = Y2027 and paidYear[r, g] = Y2026 } for 6 but 2 Year expect 1
// 2026年に届いた消耗品を、開けないまま2027年に返す。代金は2026年に入り、返金は2027年に引く（BDD-YEAR-CLOSING-039）。
run supplyRefundNextYear { some r: Rule, g: Supply | r.by[Y2026] = Arrived and g.arrived.year = Y2026 and no g.started and g.refunded.year = Y2027 and paidYear[r, g] = Y2026 and refundYear[r, g] = Y2027 } for 6 but 2 Year expect 1
// 消耗品を、届く前に取り消す。どちらの年にも入らない（BDD-YEAR-CLOSING-040）。
run supplyCancelled { some r: Rule, g: Supply | no g.arrived and some g.refunded and no paidYear[r, g] and no refundYear[r, g] } for 6 but 2 Year expect 1
// 2027年に届いた消耗品の年が、決め方を変えると変わる。
run ruleChanged { some r, n: Rule, g: Supply | r.by[Y2026] = n.by[Y2026] and g.arrived.year = Y2027 and some paidYear[r, g] and no paidYear[n, g] } for 6 but 2 Year expect 1
