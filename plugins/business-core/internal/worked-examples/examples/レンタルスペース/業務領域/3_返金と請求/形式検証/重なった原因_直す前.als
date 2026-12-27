// 一分に二つの事情が重なったとき、原因の選び方を変えると何が起きるか。
// 登場するものと検査の意味は「重なった原因.als」と同じである。違うのは、一分ごとに採る原因の選び方だけである。
//
//   alloy exec -f -t none 重なった原因_直す前.als

open util/ordering[Incident] as began   // 部屋を使えなくし始めた順。前の人の居残りは、予約の始まりより前に始まっていることもある

sig Minute {}                            // 約束した利用時間の、一つ一つの分
abstract sig Cause {}
one sig Overstay, External, Host, Guest, Unproven, Late, Open extends Cause {}
sig Incident { covers: some Minute, cause: one Cause }
sig Entered in Incident {}               // 部屋に入れた後の不具合

// 「使えなかった分の額」の表。負担額から引くもの。
fun deducting: set Incident { cause.(Overstay + External + Host + Late) + (cause.(Unproven + Open) - Entered) }

// 選び方ごとの、一分に採る事情。
abstract sig Way { picks: Minute -> Incident }
one sig firstOfAny, everyNotice, hostAlways, overstayAlways, anyCause extends Way {}
fact {
  // どの原因でも、先に始まった一件を採る。負担額から引かない原因も比べる。
  firstOfAny.picks = { m: Minute, i: covers.m | no j: covers.m | began/lt[j, i] }
  // 選ばず、知らせごとに引く。
  everyNotice.picks = { m: Minute, i: covers.m & deducting }
  // 貸す人の落ち度があれば、居残りより後に加わっても、貸す人のせいにする。
  hostAlways.picks = { m: Minute, i: covers.m & deducting | some covers.m & cause.Host => i.cause = Host and (no j: covers.m & cause.Host | began/lt[j, i]) else (no j: covers.m & deducting | began/lt[j, i]) }
  // 居残りがあれば、貸す人の落ち度より後に加わっても、居残りのせいにする。
  overstayAlways.picks = { m: Minute, i: covers.m & deducting | some covers.m & cause.Overstay => i.cause = Overstay and (no j: covers.m & cause.Overstay | began/lt[j, i]) else (no j: covers.m & deducting | began/lt[j, i]) }
  // 引かない原因も、引く。
  anyCause.picks = { m: Minute, i: covers.m | no j: covers.m | began/lt[j, i] }
}
fun counted[w: Way]: set Incident { w = anyCause => Incident else deducting }
fun deductedBy[w: Way]: set Minute { { m: Minute | some m.(w.picks) & counted[w] } }
fun hostLostBy[w: Way]: set Minute { { m: Minute | some m.(w.picks) & cause.(External + Host) } }

pred guestNeverPays[w: Way] { all m: covers[cause.(Overstay + External + Host + Late)] | m in deductedBy[w] }
pred deductedOnce[w: Way] { all m: Minute | lone m.(w.picks) & counted[w] }
pred hostLosesOnlyOwn[w: Way] { all m: hostLostBy[w] | some i: covers.m & cause.(External + Host) | no j: covers.m & cause.Overstay | began/lt[j, i] }
pred hostBearsOwn[w: Way] { all i: cause.(External + Host) | all m: i.covers | (no j: covers.m & deducting | began/lt[j, i]) => m in hostLostBy[w] }
pred guestPaysUsable[w: Way] { all m: Minute | no covers.m & deducting => m not in deductedBy[w] }

check firstOfAny_guestNeverPays { guestNeverPays[firstOfAny] } for 3 but 5 Way expect 1
check everyNotice_deductedOnce { deductedOnce[everyNotice] } for 3 but 5 Way expect 1
check hostAlways_hostLosesOnlyOwn { hostLosesOnlyOwn[hostAlways] } for 3 but 5 Way expect 1
check overstayAlways_hostBearsOwn { hostBearsOwn[overstayAlways] } for 3 but 5 Way expect 1
check anyCause_guestPaysUsable { guestPaysUsable[anyCause] } for 3 but 5 Way expect 1
