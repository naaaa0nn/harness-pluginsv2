// エリアの人数.als の決まりを、一つずつ変える。結果は、検証の記録.md にある。

open util/ordering[Request]

sig Place { people: lone Int }
sig Kind { places: some Place }
sig Request { kind: one Kind, quantity: one Int }
sig Sold in Request {}
fact { all p: Place | all n: p.people | n >= 1 and n <= 5 }
fact { all r: Request | r.quantity >= 1 and r.quantity <= 5 }

// ある求めより前に、その場所と日に入れるすべての種類で売れた枚数。
fun soldBefore[r: Request, p: Place]: Int { sum s: { s: Sold | lt[s, r] and p in s.kind.places } | s.quantity }
// ある求めより前に、同じ種類で売れた枚数。
fun soldSameKindBefore[r: Request]: Int { sum s: { s: Sold | lt[s, r] and s.kind = r.kind } | s.quantity }

// 定員を、同じ種類の購入とだけ比べる。
pred sellPerKind {
  all r: Request | r in Sold iff (all p: r.kind.places | all n: p.people | plus[soldSameKindBefore[r], r.quantity] <= n)
}
// その種類で入れる場所と日のうち、どれか一つに空きがあれば売る。
pred sellIfAnyPlaceFits {
  all r: Request | r in Sold iff (some p: r.kind.places | all n: p.people | plus[soldBefore[r, p], r.quantity] <= n)
}
// 求めた枚数を足さず、空きが一つでもあれば売る。
pred sellIfAnyLeft {
  all r: Request | r in Sold iff (all p: r.kind.places | all n: p.people | soldBefore[r, p] < n)
}

assert withinLimitIfPerKind { sellPerKind implies all p: Place | all n: p.people | (sum s: { s: Sold | p in s.kind.places } | s.quantity) <= n }
assert withinLimitIfAnyPlaceFits { sellIfAnyPlaceFits implies all p: Place | all n: p.people | (sum s: { s: Sold | p in s.kind.places } | s.quantity) <= n }
assert withinLimitIfAnyLeft { sellIfAnyLeft implies all p: Place | all n: p.people | (sum s: { s: Sold | p in s.kind.places } | s.quantity) <= n }
check withinLimitIfPerKind for 4 but 6 Int expect 1
check withinLimitIfAnyPlaceFits for 4 but 6 Int expect 1
check withinLimitIfAnyLeft for 4 but 6 Int expect 1
