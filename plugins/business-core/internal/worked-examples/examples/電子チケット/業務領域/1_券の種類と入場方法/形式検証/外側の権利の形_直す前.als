// 外側のエリアの権利を確かめれば、すべての外側のエリアの権利がそろうか（直す前）。
// 確かめる決まり、性質、捨てたものは「外側の権利の形.als」と同じである。認める条件から、一つずつ外した形を並べる。
//
//   alloy exec -f -t none 外側の権利の形_直す前.als
//     → 二つとも反例が出る。案1では外側の権利の無い日があり、案2では途中のエリアの権利が無い。

sig Area { outer: lone Area }
sig Day {}
sig Right { area: one Area, days: some Day }

// 案1：すぐ外側の権利が、使える日のどれか一日にあれば認める。
pred acceptedAnyDay { all r: Right | some r.area.outer implies some o: Right | o.area = r.area.outer and some r.days & o.days }
// 案2：いちばん外側のエリアの権利だけを、日ごとに確かめる。
pred acceptedOutermostOnly {
  all r: Right, d: r.days, a: r.area.^outer | no a.outer implies some o: Right | o.area = a and d in o.days
}

assert completeIfAnyDay { acceptedAnyDay implies all r: Right, d: r.days, a: r.area.^outer | some o: Right | o.area = a and d in o.days }
assert completeIfOutermostOnly { acceptedOutermostOnly implies all r: Right, d: r.days, a: r.area.^outer | some o: Right | o.area = a and d in o.days }
check completeIfAnyDay for 5 but 3 Day expect 1
check completeIfOutermostOnly for 5 but 3 Day expect 1
