// 部屋の予定のどの組み合わせからも、一つの操作の後に、決まりが成り立ち続けるかを調べる。
// 検証する資料：予約の業務知識、予約の永続化、利用不能の予約の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 時刻は30分を1こまとする。こま t は、t から次のこまの始まりまでを表す。時間の範囲は、終わりの時刻を含まない。
module reservation_sets
open util/ordering[Time] as ord

sig Time {}
sig Person {}                                  // 人。貸主と借主が同じ人でもよい
sig Room { lender: one Person }                // 部屋
sig Request {                                  // 申込み。予約は、このうち成立したもの
  room: one Room, borrower: one Person,
  start: one Time, end: one Time,
  var bookedAt: lone Time,                     // 予約が成立した時刻
  var cancelledAt: lone Time,                  // 取消時刻
  var unusableAt: lone Time                    // 利用不能の受付時刻
}
sig Close { closeRoom: one Room, from: one Time, to: one Time }   // 貸出停止時間の指定
var sig Paid in Request {}                     // 利用料の支払いが成立した申込み
var sig Closed in Close {}                     // 貸出停止時間になった指定
one sig Clock { var now: one Time, var by: one Person }  // 今の時刻と、操作した人

// 予約の業務知識「予約」：借主は、利用時間の長さを1時間単位で選ぶ。
// 予約の業務知識「予約」：利用終了時刻は、利用開始時刻より後である。
// 予約の業務知識「貸出停止時間」：貸出停止時間の終わりは、始まりより後である。
// 利用時間は1時間か2時間とし、清掃時間の終わりまで、時刻の範囲に入れる。条件を満たさない長さの申込みは、作らない。
fact shape {
  all r: Request | (r.end = r.start.next.next or r.end = r.start.next.next.next.next) and some r.end.next
  all c: Close | lt[c.from, c.to]
}

// ---- 状態から求める値 ----
fun booked: set Request { bookedAt.Time }                                         // 予約
fun usage[r: Request]: set Time { { t: Time | gte[t, r.start] and lt[t, r.end] } } // 利用時間
// 予約の業務知識「清掃時間」：清掃時間は、利用終了時刻から30分間である。
fun cleaning[r: Request]: set Time { r.end }                                       // 清掃時間。利用時間の直後の1こま
// 予約の業務知識「部屋の時間の区分」：予約の利用時間と、その直後の清掃時間である。
fun held[r: Request]: set Time { usage[r] + cleaning[r] }                          // 予約済み時間
fun closedTime[c: Close]: set Time { { t: Time | gte[t, c.from] and lt[t, c.to] } }
// 予約の業務知識「部屋の時間の区分」：取消済みの予約の時間は含めない。利用不能の予約の時間は、残りの時間も含める。
fun active: set Request { booked - cancelledAt.Time }                              // 取消済みではない予約

// ---- 予約の状態。五つの条件を、別々に書く ----
// 予約の業務知識「予約の終わり方」：予約が成立していて、利用開始時刻がまだ来ていない。
pred notStarted[r: Request] { r in booked and no r.cancelledAt and lt[Clock.now, r.start] }
// 予約の業務知識「予約の終わり方」：利用開始時刻になったが、利用終了時刻がまだ来ていない。
pred inUse[r: Request]      { r in booked and no r.cancelledAt and no r.unusableAt and gte[Clock.now, r.start] and lt[Clock.now, r.end] }
// 予約の業務知識「利用済みへの変化」：取消済みでも利用不能でもない予約は、利用終了時刻に利用済みになる。
pred used[r: Request]       { r in booked and no r.cancelledAt and no r.unusableAt and gte[Clock.now, r.end] }
// 予約の業務知識「予約の終わり方」：借主が利用開始時刻より前に予約を取り消した状態である。
pred cancelled[r: Request]  { r in booked and some r.cancelledAt }
// 予約の業務知識「予約の終わり方」：プロダクトが利用不能の合意を受け付けると、利用中の予約も、利用済みの予約も、利用不能になる。
pred unusable[r: Request]   { r in booked and some r.unusableAt }

// ---- 部屋の時間の区分。空き時間は、予約済み時間にも貸出停止時間にも当たらない時間である ----
// 予約の業務知識「部屋の時間の区分」：予約の利用時間と、その直後の清掃時間である。取消済みの予約の時間は含めない。利用不能の予約の時間は、残りの時間も含める。
pred reservedTime[m: Room, t: Time] { some r: active | r.room = m and t in held[r] }
// 予約の業務知識「部屋の時間の区分」：貸主が貸出を止めた時間である。
pred notForRent[m: Room, t: Time]   { some c: Closed | c.closeRoom = m and t in closedTime[c] }

// ---- いつも成り立つ性質 ----
// 予約の業務知識「常に成り立つ条件」：一つの部屋の予約済み時間は、ほかの予約の予約済み時間とも、貸出停止時間とも重ならない。
pred noOverlap {
  all disj a, b: active | a.room = b.room implies no held[a] & held[b]
  all a: active, c: Closed | a.room = c.closeRoom implies no held[a] & closedTime[c]
}
// 予約の業務知識「常に成り立つ条件」：予約が成立した借主は利用料を払っていて、申込みを断られた借主は利用料を払っていない。
pred paidIffBooked { Paid = booked }
// 予約の業務知識「予約の申込み」：プロダクトが申込みを確定する時刻が、利用開始時刻より前である
pred bookedBeforeStart { all r: booked | lt[r.bookedAt, r.start] }
// 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
pred cancelledBeforeStart { all r: Request | some r.cancelledAt implies lt[r.cancelledAt, r.start] }
// 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
pred unusableAfterStart { all r: Request | some r.unusableAt implies gt[r.unusableAt, r.start] }
// 予約の業務知識「予約の終わり方」：取消済みの予約と利用不能の予約は、ほかの状態に変わらない。
pred oneEnding { no cancelledAt.Time & unusableAt.Time }
// 元の決まりは無い。ほかの性質が、次の状態でも成り立つことを示すために足した。残した時刻は、今の時刻より後にならない。
pred recordsInPast { all t: Request.(bookedAt + cancelledAt + unusableAt) | lte[t, Clock.now] }
// 元の決まりは無い。取消済みと利用不能を、予約だけの状態にするために足した。成立していない申込みに、取消時刻も利用不能の受付時刻も付かない。
pred recordsOnlyOnBooked { cancelledAt.Time + unusableAt.Time in booked }
pred inv { noOverlap and paidIffBooked and bookedBeforeStart and cancelledBeforeStart and unusableAfterStart
  and oneEnding and recordsInPast and recordsOnlyOnBooked }
// 予約の業務知識「予約の終わり方」：取消済みの予約と利用不能の予約は、ほかの状態に変わらない。
// 予約の業務知識「予約の取消し」：取消時刻も、借主への返金額も変わらない。
// 予約の永続化「保存の保証」：前に残した記録と時刻は変えない。
// 次の二つは、一つの操作の前と後を比べる。
pred recordsStay {
  bookedAt in bookedAt' and cancelledAt in cancelledAt' and unusableAt in unusableAt' and Closed in Closed'
}
// 予約の業務知識「予約の取消し」：取り消す人が、その予約の借主である
// 予約の業務知識「貸出停止時間の指定」：指定した人が、その部屋の貸主である
pred onlyByOwner {
  all r: (cancelledAt' - cancelledAt).Time | Clock.by = r.borrower
  all c: Closed' - Closed | Clock.by = c.closeRoom.lender
}

// ---- 外せる条件。off に入れた条件だけを、操作が確かめない ----
abstract sig Rule {}
one sig VsUsage, VsCleaning, VsClosed, BookBeforeStart, PayNeeded, NoPayIfRefused, FreeCancelled, KeepUnusable,
  ByLender, CloseVsBooked, ByBorrower, CancelBeforeStart, CancelOnce,
  ResultAfterStart, ResultNotCancelled, ResultOnce extends Rule {}

// ---- 操作が変えないもの ----
pred keepBooked { bookedAt' = bookedAt and Paid' = Paid }
pred keepClosed { Closed' = Closed }
pred keepEndings { cancelledAt' = cancelledAt and unusableAt' = unusableAt }
pred keepNow { Clock.now' = Clock.now }

// ---- 予約を申し込む ----
// 予約の業務知識「部屋の時間の区分」：予約の利用時間と、その直後の清掃時間である。取消済みの予約の時間は含めない。利用不能の予約の時間は、残りの時間も含める。
fun blocking[off: set Rule]: set Request {
  booked - (FreeCancelled in off => none else cancelledAt.Time) - (KeepUnusable in off => unusableAt.Time else none)
}
pred canBook[off: set Rule, r: Request] {
  all o: blocking[off] - r | o.room = r.room implies {
    // 予約の業務知識「予約の申込み」：申し込む利用時間と清掃時間が、同じ部屋の予約済み時間と重ならない
    VsUsage in off or no usage[r] & usage[o]
    VsCleaning in off or (no held[r] & cleaning[o] and no cleaning[r] & held[o])
  }
  // 予約の業務知識「予約の申込み」：申し込む利用時間と清掃時間が、同じ部屋の貸出停止時間と重ならない
  VsClosed in off or (all c: Closed & closeRoom.(r.room) | no held[r] & closedTime[c])
  // 予約の業務知識「予約の申込み」：プロダクトが申込みを確定する時刻が、利用開始時刻より前である
  BookBeforeStart in off or lt[Clock.now, r.start]
}
pred book[off: set Rule, r: Request] {
  r not in booked and canBook[off, r]
  bookedAt' = bookedAt + r -> Clock.now
  // 予約の業務知識「予約の申込み」：利用料の支払いが成立する
  PayNeeded not in off implies Paid' = Paid + r else (Paid in Paid' and Paid' in Paid + r)
  keepClosed and keepEndings and keepNow
}
// 予約の業務知識「予約の申込み」：申込みの条件を一つでも満たさなければ、プロダクトは利用料の支払いと予約の両方を成立させない。
pred refuseBook[off: set Rule, r: Request] {
  r not in booked
  bookedAt' = bookedAt
  NoPayIfRefused not in off implies Paid' = Paid else (Paid in Paid' and Paid' in Paid + r)
  keepClosed and keepEndings and keepNow
}
// ---- 貸出停止時間を指定する ----
pred canClose[off: set Rule, c: Close] {
  // 予約の業務知識「貸出停止時間の指定」：指定した人が、その部屋の貸主である
  ByLender in off or Clock.by = c.closeRoom.lender
  // 予約の業務知識「貸出停止時間の指定」：指定された時間が、同じ部屋の予約済み時間と重ならない
  CloseVsBooked in off or (all r: active & room.(c.closeRoom) | no held[r] & closedTime[c])
}
pred close[off: set Rule, c: Close] {
  c not in Closed and canClose[off, c]
  Closed' = Closed + c
  keepBooked and keepEndings and keepNow
}
// ---- 予約を取り消す ----
pred canCancel[off: set Rule, r: Request] {
  r in booked
  // 予約の業務知識「予約の取消し」：取り消す人が、その予約の借主である
  ByBorrower in off or Clock.by = r.borrower
  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  CancelBeforeStart in off or lt[Clock.now, r.start]
  // 予約の永続化「保存の保証」：予約が、まだ取消済みではない。
  CancelOnce in off or no r.cancelledAt
}
pred cancel[off: set Rule, r: Request] {
  canCancel[off, r]
  cancelledAt' = cancelledAt ++ r -> Clock.now
  unusableAt' = unusableAt
  keepBooked and keepClosed and keepNow
}
// ---- 利用不能の合意を受け付ける ----
pred canResult[off: set Rule, r: Request] {
  r in booked
  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  ResultAfterStart in off or gt[Clock.now, r.start]
  // 利用不能の予約の業務連携「利用不能の受付」：予約が取消済みではない
  ResultNotCancelled in off or no r.cancelledAt
  // 利用不能の予約の業務連携「利用不能の受付」：同じ予約について利用不能の合意をもう受け付けていれば、断らずに、もう受け付けていると答える
  ResultOnce in off or no r.unusableAt
}
pred result[off: set Rule, r: Request] {
  canResult[off, r]
  unusableAt' = unusableAt ++ r -> Clock.now
  cancelledAt' = cancelledAt
  keepBooked and keepClosed and keepNow
}
// ---- 時刻が進む。利用済みかどうかは時刻から求めるので、操作を置かない ----
pred tick { gt[Clock.now', Clock.now] and keepBooked and keepClosed and keepEndings }
pred same { keepBooked and keepClosed and keepEndings and keepNow }

pred oneStep[off: set Rule] {
  (some r: Request | book[off, r] or refuseBook[off, r] or cancel[off, r] or result[off, r])
  or (some c: Close | close[off, c]) or tick or same
}

// ==== 作れる例 ====
// 一つの部屋に、利用済みの予約、取消済みの予約、利用不能の予約、貸出停止時間がそろう。
run allKinds { inv and one Room and some used_ and some cancelledAt and some unusableAt and some Closed } for 3 but 12 Time, 1 steps expect 1
fun used_: set Request { { r: Request | used[r] } }
run nothingYet { inv and no Request and no Close } for 3 but 9 Time, 1 steps expect 1
// どの操作も、同じ部屋にほかの予定がある中で成立する。
run bookNextToOther { inv and some r: Request | some active & room.(r.room) and book[none, r] } for 3 but 9 Time, 2 steps expect 1
run closeNextToOther { inv and some c: Close | some active & room.(c.closeRoom) and close[none, c] } for 3 but 9 Time, 2 steps expect 1
run cancelOne { inv and some r: Request | cancel[none, r] } for 3 but 9 Time, 2 steps expect 1
run resultOne { inv and some r: Request | result[none, r] } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「部屋の時間の区分」：ほかの予約済み時間や貸出停止時間が終わる時刻を利用開始時刻に選んでも、その境目では時間は重ならない。
run rightAfterCleaning { inv and some r: Request, o: active | o.room = r.room and r.start = o.end.next and book[none, r] } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「誤解しやすい点」：貸主も、利用料を払って自分の部屋を借主として予約できる。
run lenderBooksOwnRoom { inv and some r: Request | r.borrower = r.room.lender and book[none, r] } for 3 but 9 Time, 2 steps expect 1
// 予約の業務知識「貸出停止時間の指定」：すでに貸出停止時間になっている時間と重なる指定は、断らない。
run closedTwice { inv and some disj c, d: Closed | c.closeRoom = d.closeRoom and some closedTime[c] & closedTime[d] } for 3 but 9 Time, 1 steps expect 1

// ==== 予約の状態と、部屋の時間の区分に、漏れと重なりが無い ====
check stagesNoGap { inv implies all r: booked | notStarted[r] or inUse[r] or used[r] or cancelled[r] or unusable[r] } for 3 but 9 Time, 1 steps expect 0
check stagesNoOverlap { inv implies all r: booked {
  notStarted[r] implies not (inUse[r] or used[r] or cancelled[r] or unusable[r])
  inUse[r] implies not (used[r] or cancelled[r] or unusable[r])
  used[r] implies not (cancelled[r] or unusable[r])
  not (cancelled[r] and unusable[r]) } } for 3 but 9 Time, 1 steps expect 0
// 予約の業務知識「部屋の時間の区分」：一つの部屋の時間は、どの時刻を取っても、次の三つのうち一つだけに当たる。
check roomTimeNoOverlap { inv implies no m: Room, t: Time | reservedTime[m, t] and notForRent[m, t] } for 3 but 9 Time, 1 steps expect 0

// ==== いつも成り立つ性質は、始めに成り立ち、どの操作の後も成り立つ ====
check invAtStart { (no bookedAt and no Paid and no Closed and no cancelledAt and no unusableAt) implies inv } for 3 but 9 Time, 1 steps expect 0
check invKept { (inv and oneStep[none]) implies after inv } for 3 but 9 Time, 2 steps expect 0
check recordsKept { (inv and oneStep[none]) implies recordsStay } for 3 but 9 Time, 2 steps expect 0
check ownersKept { (inv and oneStep[none]) implies onlyByOwner } for 3 but 9 Time, 2 steps expect 0

// ==== 「誤解しやすい点」の答えが、操作の条件から出る ====
// 予約の業務知識「誤解しやすい点」：次の借主が部屋を借りられるのは、ほかの予約の清掃時間が終わってからである。
check notFromEndOfPrevious { inv implies no r: Request - booked, o: active | o.room = r.room and r.start = o.end and canBook[none, r] } for 3 but 9 Time, 1 steps expect 0
// 予約の業務知識「誤解しやすい点」：利用時間の直後の清掃時間が、貸出停止時間の開始までに終わる必要がある。
check notUntilClosedStarts { inv implies no r: Request - booked, c: Closed | c.closeRoom = r.room and r.end = c.from and canBook[none, r] } for 3 but 9 Time, 1 steps expect 0
// 予約の業務知識「予約の終わり方」：取消済みの予約と利用不能の予約は、ほかの状態に変わらない。
// 取り消せる条件に書かなくても、利用不能の予約は利用開始時刻を過ぎているので、取消しを断る。
check unusableIsNotCancelled { inv implies no r: unusableAt.Time | canCancel[none, r] } for 3 but 9 Time, 1 steps expect 0
run unusableAndItsBorrower { inv and some r: unusableAt.Time | Clock.by = r.borrower } for 3 but 9 Time, 1 steps expect 1
// 予約の業務知識「誤解しやすい点」：予約を取り消せるのは、その予約の借主だけである。
check otherLenderCannotCancel { inv implies no r: booked | Clock.by = r.room.lender and r.borrower != r.room.lender and canCancel[none, r] } for 3 but 9 Time, 1 steps expect 0
