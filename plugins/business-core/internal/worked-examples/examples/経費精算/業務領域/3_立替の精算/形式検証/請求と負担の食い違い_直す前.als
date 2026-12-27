// 取引先に請求した金額が、自分の経費にも残っていることに、どんな請求の組でも気づけるか（条件を外したもの）。
// 金額、対象、捨てたものは「請求と負担の食い違い.als」と同じである。食い違いの見方だけが違う。
//
//   alloy exec -f -t none 請求と負担の食い違い_直す前.als
//     → 三つの check は、どれも反例が出る（expect 1）。
//       byTotalFindsOverlap      請求の合計と負担の合計だけを比べると、多い支払いと少ない支払いが打ち消し合う
//       byClaimFindsSecondClaim  請求を一件ずつ比べると、同じ支払いを二つの請求に入れたことに気づけない
//       byClaimFindsOverlap      同じ見方では、二度の請求で経費にまで食い込んだ支払いにも気づけない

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

// 案1：請求の合計を、その請求に入れた支払いの負担の合計と比べる。
pred mismatchByTotal[c: Claim] { (sum p: Payment | sum c.line[p]) > (sum p: c.line.Int | p.borne) }
assert byTotalFindsOverlap { all p: Payment | overlap[p] implies some c: Claim | some c.line[p] and mismatchByTotal[c] }
check byTotalFindsOverlap for 2 but 6 Int expect 1

// 案2：請求を一件ずつ、支払いの負担と比べる。
pred mismatchByClaim[p: Payment] { some c: Claim | some c.line[p] and c.line[p] > p.borne }
assert byClaimFindsSecondClaim { all p: Payment, disj c, d: Claim | (c.line[p] = p.borne and some d.line[p]) implies mismatchByClaim[p] }
check byClaimFindsSecondClaim for 2 but 6 Int expect 1
assert byClaimFindsOverlap { all p: Payment | overlap[p] implies mismatchByClaim[p] }
check byClaimFindsOverlap for 2 but 6 Int expect 1
