// 取引先の負担の約束が、代金の年や返金とどう前後しても、年ごとの経費が、その年に事業主の負担が増減した額と同じか（条件を外したもの）。
// 外した決まりと、性質の名前：
//   約束した日を見ず、いつも代金の年から除く                     promiseIgnored
//   約束より前の返金を引かず、約束した年に代金の全額を引く       fullAmountTaken
//   約束した日が決まらない間、代金の年だけから引く               firstYearOnly
//   約束した日が決まらない間、後の年の返金を引いた額を、前の年から引く   laterRefundCounted
//
// 捨てたもの：割合、二つ以上の取引先、二度以上の返金。返金は、代金の一部か全部が一度だけ戻る。
//
//   alloy exec -f -t none 後からの負担の約束と年_直す前.als
//     → すべて期待どおり。四つの性質に、反例が一つずつある。

open util/ordering[Day]
sig Day { year: one Year }
abstract sig Year {}
one sig Y2026, Y2027 extends Year {}
one sig Cost {
  amount: one Int,       // 代金
  decisive: one Day,     // 代金の年を決める日
  promised: one Day,     // 取引先が負担を約束した日
  settled: one Day,      // 槙野が取引先の負担に決めた日
  refundOn: lone Day,    // 返金が決まった日
  refund: one Int        // 返金の額
}
// 約束した後に、槙野が決める。返金は代金を超えない。
fact {
  all a, b: Day | (a.year = Y2026 and b.year = Y2027) implies lt[a, b]
  Year = Day.year
  Cost.amount = 3
  Cost.refund in (0 + 1 + 2 + 3)
  no Cost.refundOn iff Cost.refund = 0
  lte[Cost.promised, Cost.settled]
}

// 決まり：年を決める日より前の約束なら、何も入れない。その日以後なら、代金を入れ、約束した日に残っている代金を引く。
fun paid[y: Year]: Int { (Cost.decisive.year = y) => minus[Cost.amount, early] else 0 }
fun early: Int { (some Cost.refundOn and lt[Cost.refundOn, Cost.decisive]) => Cost.refund else 0 }
fun refunded[y: Year]: Int { (some Cost.refundOn and lte[Cost.decisive, Cost.refundOn] and lt[Cost.refundOn, Cost.promised] and Cost.refundOn.year = y) => Cost.refund else 0 }
fun remaining: Int { (some Cost.refundOn and lt[Cost.refundOn, Cost.promised]) => minus[Cost.amount, Cost.refund] else minus[Cost.amount, early] }
pred later { lte[Cost.decisive, Cost.promised] }
fun shown[y: Year]: Int { later => minus[minus[paid[y], refunded[y]], ((Cost.promised.year = y) => remaining else 0)] else 0 }

// 約束した日が決まらない間：代金の年から、槙野が決めた日の年までの、どの年からも、その年の終わりに残っている代金を引く。
// 年を決める日より前に槙野が決めたなら、約束もその前なので、代金も約束も入れない。
pred possible[y: Year] { some d: Day | d.year = y and lte[Cost.decisive, d] and lte[d, Cost.settled] }
fun anyRefund[y: Year]: Int { (some Cost.refundOn and lte[Cost.decisive, Cost.refundOn] and Cost.refundOn.year = y) => Cost.refund else 0 }
fun left[y: Year]: Int { (some Cost.refundOn and (Cost.refundOn.year = y or Cost.refundOn.year = Y2026)) => minus[Cost.amount, Cost.refund] else Cost.amount }
pred knownBefore { lt[Cost.settled, Cost.decisive] }
fun shownUnknown[y: Year]: Int { knownBefore => 0 else minus[minus[paid[y], anyRefund[y]], (possible[y] => left[y] else 0)] }

// 正しい答え：その日の終わりに、事業主が負担している額。年の経費は、その年の間に増えた額である。
fun borne[d: Day]: Int {
  (lte[Cost.decisive, d] and lt[d, Cost.promised])
    => minus[Cost.amount, ((some Cost.refundOn and lte[Cost.refundOn, d]) => Cost.refund else 0)] else 0
}
fun endOf[y: Year]: Int { borne[{ d: Day | d.year = y and no e: Day | e.year = y and lt[d, e] }] }
fun right[y: Year]: Int { y = Y2026 => endOf[Y2026] else minus[endOf[Y2027], endOf[Y2026]] }

// 約束した日を見ず、いつも代金の年から除く。申告した年の経費まで変わる。
assert promiseIgnored { Cost.refund = 0 implies all y: Year | 0 = right[y] }
check promiseIgnored for 6 but 2 Year, 5 Int expect 1
// 約束より前の返金があっても、約束した年に代金の全額を引く。
assert fullAmountTaken { all y: Year | later implies minus[minus[paid[y], refunded[y]], ((Cost.promised.year = y) => Cost.amount else 0)] = right[y] }
check fullAmountTaken for 6 but 2 Year, 5 Int expect 1
// 約束した日が決まらない間、代金の年だけから引く。約束した年の経費が、多いまま残る。
assert firstYearOnly { all y: Year | minus[minus[paid[y], anyRefund[y]], ((Cost.decisive.year = y) => left[y] else 0)] <= right[y] }
check firstYearOnly for 6 but 2 Year, 5 Int expect 1
// 決まらない間、後で決まった返金を先に引いてから、残りを前の年から引く。前の年の経費が、多いまま残る。
assert laterRefundCounted { not knownBefore implies all y: Year | minus[minus[paid[y], anyRefund[y]], (possible[y] => minus[Cost.amount, Cost.refund] else 0)] <= right[y] }
check laterRefundCounted for 6 but 2 Year, 5 Int expect 1
