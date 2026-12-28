// 予約の集合と操作で、決まりの条件を一つずつ外したもの。どの検査も、外した条件で破れる不変条件に反例を出す。
module reservation_sets_before
open 予約の集合と操作

// 予約を申し込む
check offVsBooked { (inv and oneStep[VsUsage + VsCleaning]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
check offVsCleaning { (inv and oneStep[VsCleaning]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// 利用時間どうしの比較だけを外しても、反例は出ない。重なる二件では、先に終わるほうの清掃時間が必ず相手に重なる。
check offVsUsage { (inv and oneStep[VsUsage]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 0
check offVsClosed { (inv and oneStep[VsClosed]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
check offBookBeforeStart { (inv and oneStep[BookBeforeStart]) implies after bookedBeforeStart } for 3 but 9 Time, 2 steps expect 1
check offPayNeeded { (inv and oneStep[PayNeeded]) implies after paidIffBooked } for 3 but 9 Time, 2 steps expect 1
check offNoPayIfRefused { (inv and oneStep[NoPayIfRefused]) implies after paidIffBooked } for 3 but 9 Time, 2 steps expect 1
check offKeepUnusable { (inv and oneStep[KeepUnusable]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// 貸さない時間を決める
check offByLender { (inv and oneStep[ByLender]) implies onlyByOwner } for 3 but 9 Time, 2 steps expect 1
check offCloseVsBooked { (inv and oneStep[CloseVsBooked]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// 予約を取り消す
check offByBorrower { (inv and oneStep[ByBorrower]) implies onlyByOwner } for 3 but 9 Time, 2 steps expect 1
check offCancelBeforeStart { (inv and oneStep[CancelBeforeStart]) implies after cancelledBeforeStart } for 3 but 9 Time, 2 steps expect 1
check offCancelOnce { (inv and oneStep[CancelOnce]) implies recordsStay } for 3 but 9 Time, 2 steps expect 1
// 使えなかったという結果を受け付ける
check offResultAfterStart { (inv and oneStep[ResultAfterStart]) implies after unusableAfterStart } for 3 but 9 Time, 2 steps expect 1
check offResultNotCancelled { (inv and oneStep[ResultNotCancelled]) implies after oneEnding } for 3 but 9 Time, 2 steps expect 1
check offResultOnce { (inv and oneStep[ResultOnce]) implies recordsStay } for 3 but 9 Time, 2 steps expect 1
