// 一分に二つの事情が重なっても、借りる人が払わされず、二度引かれず、貸す人が他人のせいで売上を失わないか。
// 確かめる決まり：負担額と売上の業務知識「使えなかった原因」「使えなかった分の額」「状態不変条件2」「状態不変条件3」、BDD-REFUND-AND-CHARGE-014、BDD-REFUND-AND-CHARGE-015。
//
// 捨てたもの：分ごとの値段、端数、料金。引く一分がどれかだけを調べる。
//
//   alloy exec -f -t none 重なった原因.als

open util/ordering[Incident] as began   // 部屋を使えなくし始めた順。前の人の居残りは、予約の始まりより前に始まっていることもある

sig Minute {}                            // 約束した利用時間の、一つ一つの分
abstract sig Cause {}
one sig Overstay, External, Host, Guest, Unproven, Late, Open extends Cause {}
sig Incident { covers: some Minute, cause: one Cause }
sig Entered in Incident {}               // 部屋に入れた後の不具合

// 「使えなかった分の額」の表。負担額から引くもの。
fun deducting: set Incident { cause.(Overstay + External + Host + Late) + (cause.(Unproven + Open) - Entered) }

// 負担額から引く原因のうち、先に使えなくした一件だけを採る。
fun chosen[m: Minute]: set Incident { { i: covers.m & deducting | no j: covers.m & deducting | began/lt[j, i] } }

fun deductedMinutes: set Minute { { m: Minute | some chosen[m] & deducting } }
fun hostLost: set Minute { { m: Minute | some chosen[m] & cause.(External + Host) } }
fun held: set Minute { { m: Minute | some chosen[m] & deducting & cause.Open } }

// 目的2：前の人の居残り、外からの事情、貸す人の落ち度、運営の遅れで使えなかった一分は、必ず負担額から引かれる。
assert guestNeverPays { all m: covers[cause.(Overstay + External + Host + Late)] | m in deductedMinutes }
// 状態不変条件2：一分を引くのは一度だけである。
assert deductedOnce { all m: Minute | lone chosen[m] & deducting }
// 状態不変条件3：売上が減る一分は、外からの事情か貸す人の落ち度で使えなかった。それより先に、居残りで使えなくなってはいない。
assert hostLosesOnlyOwn { all m: hostLost | some i: covers.m & cause.(External + Host) | no j: covers.m & cause.Overstay | began/lt[j, i] }

// 状態不変条件3の裏返し：貸す人の落ち度か外からの事情が、引く原因のうちで最も先に使えなくした一分は、売上も減る。運営に負わせない。
assert hostBearsOwn { all i: cause.(External + Host) | all m: i.covers | (no j: covers.m & deducting | began/lt[j, i]) => m in hostLost }
// 「使えなかった分の額」の表：引かない原因しか無い一分は、負担額から引かれない。
assert guestPaysUsable { all m: Minute | no covers.m & deducting => m not in deductedMinutes }

check guestNeverPays for 5 expect 0
check deductedOnce for 5 expect 0
check hostLosesOnlyOwn for 5 expect 0
check hostBearsOwn for 5 expect 0
check guestPaysUsable for 5 expect 0

// BDD-REFUND-AND-CHARGE-014：居残りと、貸す人の古い番号が重なり、番号の方が長く続く。
run overstayThenHost { some disj a, b: Incident | a.cause = Overstay and b.cause = Host and began/lt[a, b] and a.covers in b.covers and some b.covers - a.covers and some hostLost and some deductedMinutes - hostLost } for 3 expect 1
// BDD-REFUND-AND-CHARGE-015：争っている照明の間に、停電が重なる。
run externalDuringOpen { some disj a, b: Incident | a.cause = Open and a in Entered and b.cause = External and began/lt[a, b] and b.covers in a.covers and some a.covers - b.covers } for 3 expect 1
// BDD-REFUND-AND-CHARGE-063：運営の遅れで引く一分では、売上が減らない。
run lateDeducts { some i: Incident | i.cause = Late and i in Entered and some i.covers & deductedMinutes - hostLost } for 3 expect 1
// 三つの事情が、一分に重なる。
run threeOnOneMinute { some m: Minute | #(covers.m & deducting) = 3 } for 4 expect 1
