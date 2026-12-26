// 取引先に請求した金額が、自分の経費にも残っていることに、どんな請求の組でも気づけるか（直した後）。
// 確かめる決まりと、性質の名前：
//   取引先への請求の業務知識「負担との食い違い」（満たす結果3「取引先が負担する金額は、請求してから受け取るまで追え、自分の経費と重ならない」）
//     同じお金が経費と請求の両方に入る支払いは、必ず食い違いとして示す       findsEveryOverlap
//     二つの請求で合わせて負担を超えた支払いも、必ず示す                       findsSecondClaim
//     分け方と請求が合っている支払いを、食い違いとして示さない                 neverDoubtMatched
//   取引先への請求の業務知識「まだ請求していない金額」
//     負担のどの1円も、請求したか、まだ請求していないかのどちらかに入る       nothingForgotten
//
// 捨てたもの：日付、入金、取引先の名。一件の支払いは7まで、一件の支払いを請求した合計も7までの整数とし、支払い2件、請求2件までのすべての組を調べる。
// 一件の支払いは、事業分、私用分、取引先の負担に、過不足なく分かれている（「事業分の決定」の結果1）。
//
//   alloy exec -f -t none 請求と負担の食い違い.als
//     → すべて期待どおり。四つの性質に反例は無い。10月5日の請求と、二度の請求が、食い違いとして現れる例がある。

sig Payment {
  business: one Int,     // 事業分
  personal: one Int,     // 私用分
  borne: one Int         // 取引先の負担
}
sig Claim {
  line: Payment -> lone Int    // 請求に入れた支払いと、その金額
}

// 前提：どの金額も0円以上で、請求の一行は1円以上である。
fact {
  all p: Payment | p.business >= 0 and p.personal >= 0 and p.borne >= 0 and p.business <= 7 and p.personal <= 7 and p.borne <= 7
  all p: Payment | total[p] >= 1 and total[p] <= 7
  all c: Claim, p: Payment | all n: c.line[p] | n >= 1 and n <= 7
  all p: Payment | claimed[p] <= 7
  all c: Claim | some c.line
}
fun total[p: Payment]: Int { plus[p.business, plus[p.personal, p.borne]] }
fun claimed[p: Payment]: Int { sum c: Claim | sum c.line[p] }

// 請求した金額と経費を足すと、払った金額を超える。同じお金が、請求と経費の両方に入っている。
pred overlap[p: Payment] { plus[claimed[p], p.business] > total[p] }

// 支払いごとに、すべての請求を足して、負担と比べる。
pred mismatch[p: Payment] { claimed[p] > p.borne }
fun unclaimed[p: Payment]: Int { claimed[p] < p.borne implies minus[p.borne, claimed[p]] else 0 }

assert findsEveryOverlap { all p: Payment | overlap[p] implies mismatch[p] }
check findsEveryOverlap for 2 but 6 Int expect 0

assert findsSecondClaim { all p: Payment, disj c, d: Claim | (c.line[p] = p.borne and some d.line[p]) implies mismatch[p] }
check findsSecondClaim for 2 but 6 Int expect 0

assert neverDoubtMatched { all p: Payment | claimed[p] = p.borne implies not mismatch[p] }
check neverDoubtMatched for 2 but 6 Int expect 0

assert nothingForgotten { all p: Payment | not mismatch[p] implies plus[claimed[p], unclaimed[p]] = p.borne }
check nothingForgotten for 2 but 6 Int expect 0

// 10月5日の請求：交通費は全額が事業分のまま、宿代は半分が取引先の負担で、残りが私用分である。
run october { some disj p, q: Payment, c: Claim |
  p.business = 5 and p.borne = 0 and q.business = 0 and q.personal = q.borne and q.borne = 2
  and c.line[p] = 5 and c.line[q] = 2 and mismatch[p] and not mismatch[q] } for 2 but 6 Int expect 1
// 前件に届く例：負担どおりに請求した支払いを、次の請求にもう一度入れた。
run claimedTwice { some p: Payment, disj c, d: Claim | p.borne = 2 and c.line[p] = 2 and d.line[p] = 2 and mismatch[p] } for 2 but 6 Int expect 1
// 一件の支払いを、二つの請求に分けて過不足なく請求したときは、食い違いにならない。
run splitClaim { some p: Payment, disj c, d: Claim | p.borne = 3 and c.line[p] = 1 and d.line[p] = 2 and not mismatch[p] } for 2 but 6 Int expect 1
// 請求が、相手の負担しない私用分に食い込んだだけでも、食い違いになる。経費とは重ならない。
run intoPersonal { some p: Payment | mismatch[p] and not overlap[p] } for 2 but 6 Int expect 1
