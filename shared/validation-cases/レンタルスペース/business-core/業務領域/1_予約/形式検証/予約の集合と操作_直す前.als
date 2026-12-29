// 予約の集合と操作から、決まりを一つずつ外したもの。check ごとに、直前の注釈の決まりに従わない。
module reservation_sets_before
open 予約の集合と操作

// ---- 予約の申込み ----
// 予約の業務知識「予約の申込み」：申し込む利用時間と清掃時間が、同じ部屋の予約済み時間とも、貸出停止時間とも重ならない
// 予約済み時間と比べない。
check offVsBooked { (inv and oneStep[VsBooked]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// 貸出停止時間と比べない。
check offVsClosed { (inv and oneStep[VsClosed]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// 清掃時間を含めず、利用時間だけを比べる。
check offCountCleaning { (inv and oneStep[CountCleaning]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「予約の申込み」：プロダクトが申込みを確定する時刻が、利用開始時刻より前である
check offBookBeforeStart { (inv and oneStep[BookBeforeStart]) implies after bookedBeforeStart } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「予約の申込み」：利用料の支払いが成立する
check offPayNeeded { (inv and oneStep[PayNeeded]) implies after paidIffBooked } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「予約の申込み」：申込みの条件を一つでも満たさなければ、プロダクトは利用料の支払いと予約の両方を成立させない。
check offNoPayIfRefused { (inv and oneStep[NoPayIfRefused]) implies after paidIffBooked } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「誤解しやすい点」：利用不能の予約の利用時間と清掃時間は、予約済み時間のままである。
check offKeepUnusable { (inv and oneStep[KeepUnusable]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// ---- 貸出停止時間の指定 ----
// 予約の業務知識「貸出停止時間の指定」：指定した人が、その部屋の貸主である
check offByLender { (inv and oneStep[ByLender]) implies onlyByOwner } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「貸出停止時間の指定」：指定された時間が、同じ部屋の予約済み時間と重ならない
check offCloseVsBooked { (inv and oneStep[CloseVsBooked]) implies after noOverlap } for 3 but 9 Time, 2 steps expect 1
// ---- 予約の取消し ----
// 予約の業務知識「予約の取消し」：取り消す人が、その予約の借主である
check offByBorrower { (inv and oneStep[ByBorrower]) implies onlyByOwner } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
check offCancelBeforeStart { (inv and oneStep[CancelBeforeStart]) implies after cancelledBeforeStart } for 3 but 9 Time, 2 steps expect 1
// 予約の永続化「保存の保証」：予約が、まだ取消済みではない。
check offCancelOnce { (inv and oneStep[CancelOnce]) implies recordsStay } for 3 but 9 Time, 2 steps expect 1
// ---- 利用不能の受付 ----
// 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
check offResultAfterStart { (inv and oneStep[ResultAfterStart]) implies after unusableAfterStart } for 3 but 9 Time, 2 steps expect 1
// 利用不能の予約の業務連携「利用不能の受付」：予約が取消済みではない
check offResultNotCancelled { (inv and oneStep[ResultNotCancelled]) implies after oneEnding } for 3 but 9 Time, 2 steps expect 1
// 利用不能の予約の業務連携「利用不能の受付」：同じ予約について利用不能の合意をもう受け付けていれば、断らずに、もう受け付けていると答える
check offResultOnce { (inv and oneStep[ResultOnce]) implies recordsStay } for 3 but 9 Time, 2 steps expect 1
