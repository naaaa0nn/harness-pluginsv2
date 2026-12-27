// 外側の権利の形.als の決まりを、一つずつ変える。結果は、検証の記録.md にある。

sig Area { outer: lone Area }
sig Day {}
sig Right { area: one Area, days: some Day }

// すぐ外側の権利が、使える日のどれか一日にあれば認める。
pred acceptedAnyDay { all r: Right | some r.area.outer implies some o: Right | o.area = r.area.outer and some r.days & o.days }
// いちばん外側のエリアの権利だけを、日ごとに確かめる。
pred acceptedOutermostOnly {
  all r: Right, d: r.days, a: r.area.^outer | no a.outer implies some o: Right | o.area = a and d in o.days
}

assert completeIfAnyDay { acceptedAnyDay implies all r: Right, d: r.days, a: r.area.^outer | some o: Right | o.area = a and d in o.days }
assert completeIfOutermostOnly { acceptedOutermostOnly implies all r: Right, d: r.days, a: r.area.^outer | some o: Right | o.area = a and d in o.days }
check completeIfAnyDay for 5 but 3 Day expect 1
check completeIfOutermostOnly for 5 but 3 Day expect 1
