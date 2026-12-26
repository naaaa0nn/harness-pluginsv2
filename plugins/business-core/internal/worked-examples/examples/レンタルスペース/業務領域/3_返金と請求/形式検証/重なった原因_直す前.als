// 一分に二つの事情が重なっても、借りる人が払わされず、二度引かれず、貸す人が他人のせいで売上を失わないか（直す前）。
// 三つの求め方のそれぞれで、反例が出ることを示す。確かめる決まりは「重なった原因.als」と同じである。
//
//   alloy exec -f -t none 重なった原因_直す前.als → すべて期待どおり。check はどれも反例を出す

open util/ordering[Incident] as began   // 部屋を使えなくし始めた順。前の人の居残りは、予約の始まりより前に始まっていることもある

sig Minute {}                            // 約束した利用時間の、一つ一つの分
abstract sig Cause {}
one sig Overstay, Disaster, Host, Guest, Unproven, Late, Open extends Cause {}
sig Incident { covers: some Minute, cause: one Cause }
sig Entered in Incident {}               // 部屋に入れた後の不具合

// 「使えなかった分の額」の表。負担額から引くもの。
fun deducting: set Incident { cause.(Overstay + Disaster + Host + Late) + (cause.(Unproven + Open) - Entered) }

// 形1：どの原因でも、先に始まった一件を採る。負担額から引かない原因も比べる。
fun first[m: Minute]: set Incident { { i: covers.m | no j: covers.m | began/lt[j, i] } }
assert guestNeverPaysFirst { all m: covers[cause.(Overstay + Disaster + Host + Late)] | some first[m] & deducting }
check guestNeverPaysFirst for 3 expect 1

// 形2：知らせごとに引く。
assert deductedOnceEach { all m: Minute | lone covers.m & deducting }
check deductedOnceEach for 3 expect 1

// 形3：貸す人の落ち度があれば、居残りより後に加わっても、貸す人のせいにする。
assert hostLosesOnlyOwnBlamed { all m: covers[cause.Host] | some i: covers.m & cause.(Disaster + Host) | no j: covers.m & cause.Overstay | began/lt[j, i] }
check hostLosesOnlyOwnBlamed for 3 expect 1
