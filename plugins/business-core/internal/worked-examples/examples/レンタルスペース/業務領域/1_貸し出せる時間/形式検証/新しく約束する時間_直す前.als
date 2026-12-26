// 変更と延長で、外の予定と見比べる時間を「新しく約束する時間」に絞っても、重なる約束を増やさないか（直す前）。
// 確かめる性質と捨てたものは「新しく約束する時間.als」と同じである。見比べる時間の決め方を、三つ試す。
//
//   alloy exec -f -t none 新しく約束する時間_直す前.als
//     → 案1は noNewSharedUse に反例。元の清掃の時間に来る業者と、延長した借りる人が、同時に部屋にいる（BDD-SPACE-AVAILABILITY-013）。
//     → 案2は shorteningNotRefused に反例。使う時間を短くするだけの変更まで断る。
//     → 案3は noNewLostCleaning に反例。延長の後の清掃の時間に、外の予定が重なっているのに認める。
open util/ordering[Slot]

// 30分の区切り。
sig Slot {}
// ひと続きの利用時間と、その直後の清掃の時間。清掃の時間は無くてもよい。
abstract sig Range { use: some Slot, clean: set Slot }
one sig Old, New extends Range {}
// 塞いでいる外の予定の時間。
one sig Entry { time: some Slot }

fun all_[r: Range]: set Slot { r.use + r.clean }
pred connected[s: set Slot] { all a, b: s | (a.nexts & b.prevs) in s }
fact shapes {
  all r: Range | connected[r.use] and connected[all_[r]] and (some r.clean implies r.clean = r.use.max.nexts & all_[r])
  all r: Range | r.clean in r.use.max.nexts
  connected[Entry.time]
}

// 案1：新しい範囲から、元の範囲を引いた時間だけを見る。
pred allowedByRangeOnly { no (all_[New] - all_[Old]) & Entry.time }
assert noNewSharedUse { allowedByRangeOnly implies New.use & Entry.time in Old.use }
check noNewSharedUse for 8 Slot expect 1

// 案2：新しい範囲の全部を見る。
pred allowedByWhole { no all_[New] & Entry.time }
assert shorteningNotRefused { New.use in Old.use and #New.clean = #Old.clean implies allowedByWhole }
check shorteningNotRefused for 8 Slot expect 1

// 案3：新しい清掃の時間を見ない。
pred allowedByUseOnly { no (New.use - Old.use) & Entry.time }
assert noNewLostCleaning { allowedByUseOnly implies New.clean & Entry.time in all_[Old] }
check noNewLostCleaning for 8 Slot expect 1
