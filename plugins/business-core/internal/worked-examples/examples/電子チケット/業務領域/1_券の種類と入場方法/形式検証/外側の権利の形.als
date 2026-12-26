// すぐ外側のエリアの権利を日ごとに確かめれば、すべての外側のエリアの権利がそろうか（直した後）。
// 確かめる決まりと性質：
//   券の種類の業務知識「状態不変条件2」、BDD-EVENT-SETTINGS-009 → everyOuterEveryDay
//   「何段重なっていても、入れたエリアごとに、すぐ外側があるかを確かめれば足りる」も、この性質で確かめる。
//
// 捨てたもの：回数、値段、日の並び。中身の一件は、一つのエリアと、使える日の集まりである。種類は一つである。
// 外側のエリアが輪にならないことは、前提に置かない。輪があっても、この性質は成り立つ。
//
//   alloy exec -f -t none 外側の権利の形.als
//     → すべて期待どおり。反例は無い。三段に重なるエリアに、外側の権利を日ごとに分けて入れた種類を認め、一日だけ足りない種類を拒む例がある。

sig Area { outer: lone Area }
sig Day {}
sig Right { area: one Area, days: some Day }

// 券の種類の業務知識「変更」：すぐ外側の権利が、使えるどの日にもある種類だけを認める。
pred accepted {
  all r: Right, d: r.days | some r.area.outer implies some o: Right | o.area = r.area.outer and d in o.days
}

// 状態不変条件2：使えるどの日にも、すべての外側のエリアの権利が入っている。
assert everyOuterEveryDay {
  accepted implies all r: Right, d: r.days, a: r.area.^outer | some o: Right | o.area = a and d in o.days
}
check everyOuterEveryDay for 5 but 3 Day expect 0

// 前件に届く例：三段に重なるエリアの最も内側に入れ、すぐ外側の権利は、二つの日に分かれている。
run threeLevels {
  accepted and some r: Right | r.area not in r.area.^outer and #r.days = 2 and #r.area.^outer = 2
    and no o: Right | o.area = r.area.outer and r.days in o.days
} for 5 but 3 Day expect 1
// 前件に届く例：すぐ外側の権利はあるが、使える日のうち一日だけ足りないので、拒む。
run oneDayMissingRejected {
  not accepted and one r: Right | some r.area.outer and r.area.outer != r.area and #r.days = 2
    and some o: Right | o.area = r.area.outer and one r.days & o.days
} for 5 but 3 Day expect 1
