// 変更と延長で、外の予定と見比べる時間を「新しく約束する時間」に絞っても、重なる約束を増やさないか（直した後）。
// 確かめる決まりと性質：
//   貸し出せる時間の業務知識「新しく約束する時間」、BDD-SPACE-AVAILABILITY-013 → noNewSharedUse、noNewLostCleaning
//   同、BDD-SPACE-AVAILABILITY-014 → shorteningNotRefused
//
// 捨てたもの：届く順、ほかの予約との重なり（ほかのモデルで調べる）。元の求めは押さえている。外の予定は一つである。
//
//   alloy exec -f -t none 新しく約束する時間.als
//     → すべて期待どおり。反例は無い。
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

// 業務知識「新しく約束する時間」の二つを合わせた時間。
fun newly: set Slot { (New.use - Old.use) + (New.clean - all_[Old]) }
pred allowed { no newly & Entry.time }

// 借りる人と外の予定が、同時に部屋にいる時間は、変更で増えない。
assert noNewSharedUse { allowed implies New.use & Entry.time in Old.use }
check noNewSharedUse for 8 Slot expect 0
// 外の予定と重なって失われる清掃の時間は、変更で増えない。
assert noNewLostCleaning { allowed implies New.clean & Entry.time in all_[Old] }
check noNewLostCleaning for 8 Slot expect 0
// 清掃の時間の長さを変えずに、使う時間を短くするだけの変更は、外の予定を理由に断らない。
assert shorteningNotRefused { New.use in Old.use and #New.clean = #Old.clean implies allowed }
check shorteningNotRefused for 8 Slot expect 0

// 前件に届く例：BDD-SPACE-AVAILABILITY-013。外の予定が元の清掃の時間だけに重なり、延長で人がいる時間になるので断る。
run intoOwnCleaning {
  not allowed and Entry.time = Old.clean and New.use = Old.use + Old.clean + Old.clean.max.next and some New.clean
} for 8 Slot expect 1
// 前件に届く例：BDD-SPACE-AVAILABILITY-014。外の予定が元の利用時間だけに重なり、延長は断らない。
run extendedDespiteOverlap {
  allowed and Entry.time in Old.use and Old.use in New.use and some New.use - Old.use and no New.clean and no Old.clean
} for 8 Slot expect 1
// 前件に届く例：外の予定が元の利用時間に重なったまま、終わりを早めて短くする。
run shortenedDespiteOverlap {
  allowed and New.use in Old.use and some Old.use - New.use and some New.use & Entry.time and #New.clean = 1 and #Old.clean = 1
} for 8 Slot expect 1
