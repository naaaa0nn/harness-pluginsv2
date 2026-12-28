// 予約の抽象モデルのうち、集合、関係、分割と、一つの操作の前後で不変条件が保たれるかを調べる。
// 記号（I1、A1 など）と操作の名前は、予約の抽象モデルのものである。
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

// 値の形。利用時間は1時間単位（ここでは1時間か2時間）で、清掃時間の終わりまで範囲に入れる。
fact shape {
  all r: Request | (r.end = r.start.next.next or r.end = r.start.next.next.next.next) and some r.end.next
  all c: Close | lt[c.from, c.to]
}

// ---- 導く値 ----
fun booked: set Request { bookedAt.Time }                                         // 予約
fun usage[r: Request]: set Time { { t: Time | gte[t, r.start] and lt[t, r.end] } } // 利用時間
fun cleaning[r: Request]: set Time { r.end }                                       // 清掃時間。利用時間の直後の1こま
fun held[r: Request]: set Time { usage[r] + cleaning[r] }                          // 予約済み時間
fun closedTime[c: Close]: set Time { { t: Time | gte[t, c.from] and lt[t, c.to] } }
fun active: set Request { booked - cancelledAt.Time }                              // 有効な予約。利用不能の予約も含む

// ---- 予約の状態。五つの条件を、別々に書く ----
pred notStarted[r: Request] { r in booked and no r.cancelledAt and lt[Clock.now, r.start] }
pred inUse[r: Request]      { r in booked and no r.cancelledAt and no r.unusableAt and gte[Clock.now, r.start] and lt[Clock.now, r.end] }
pred used[r: Request]       { r in booked and no r.cancelledAt and no r.unusableAt and gte[Clock.now, r.end] }
pred cancelled[r: Request]  { r in booked and some r.cancelledAt }
pred unusable[r: Request]   { r in booked and some r.unusableAt }

// ---- 部屋の時間の分け方。「空き時間」は、予約済み時間でも貸出停止時間でもないこと ----
pred reservedTime[m: Room, t: Time] { some r: active | r.room = m and t in held[r] }
pred notForRent[m: Room, t: Time]   { some c: Closed | c.closeRoom = m and t in closedTime[c] }

// ---- 不変条件 ----
pred noOverlap {                                                                   // I1
  all disj a, b: active | a.room = b.room implies no held[a] & held[b]
  all a: active, c: Closed | a.room = c.closeRoom implies no held[a] & closedTime[c]
}
pred paidIffBooked { Paid = booked }                                               // I2
pred bookedBeforeStart { all r: booked | lt[r.bookedAt, r.start] }                 // I3
pred cancelledBeforeStart { all r: Request | some r.cancelledAt implies lt[r.cancelledAt, r.start] }  // I4
pred unusableAfterStart { all r: Request | some r.unusableAt implies gt[r.unusableAt, r.start] }      // I5
pred oneEnding { no cancelledAt.Time & unusableAt.Time }                           // I6
pred recordsInPast { all t: Request.(bookedAt + cancelledAt + unusableAt) | lte[t, Clock.now] }       // I10
pred recordsOnlyOnBooked { cancelledAt.Time + unusableAt.Time in booked }          // I11
pred inv { noOverlap and paidIffBooked and bookedBeforeStart and cancelledBeforeStart and unusableAfterStart
  and oneEnding and recordsInPast and recordsOnlyOnBooked }
// 次の二つは、一つの操作の前と後を比べる。
pred recordsStay {                                                                 // I8
  bookedAt in bookedAt' and cancelledAt in cancelledAt' and unusableAt in unusableAt' and Closed in Closed'
}
pred onlyByOwner {                                                                 // I9
  all r: (cancelledAt' - cancelledAt).Time | Clock.by = r.borrower
  all c: Closed' - Closed | Clock.by = c.closeRoom.lender
}

// ---- 外せる条件。off に入れた条件だけを、操作が確かめない ----
abstract sig Rule {}
one sig VsUsage, VsCleaning, VsClosed, BookBeforeStart, PayNeeded, NoPayIfRefused, FreeCancelled, KeepUnusable,
  ByLender, CloseVsBooked, ByBorrower, CancelBeforeStart, CancelOnce,
  ResultAfterStart, ResultNotCancelled, ResultOnce extends Rule {}

// ---- フレーム条件 ----
pred keepBooked { bookedAt' = bookedAt and Paid' = Paid }
pred keepClosed { Closed' = Closed }
pred keepEndings { cancelledAt' = cancelledAt and unusableAt' = unusableAt }
pred keepNow { Clock.now' = Clock.now }

// ---- 予約を申し込む ----
fun blocking[off: set Rule]: set Request {
  booked - (FreeCancelled in off => none else cancelledAt.Time) - (KeepUnusable in off => unusableAt.Time else none)
}
pred canBook[off: set Rule, r: Request] {
  all o: blocking[off] - r | o.room = r.room implies {
    VsUsage in off or no usage[r] & usage[o]
    VsCleaning in off or (no held[r] & cleaning[o] and no cleaning[r] & held[o])
  }
  VsClosed in off or (all c: Closed & closeRoom.(r.room) | no held[r] & closedTime[c])
  BookBeforeStart in off or lt[Clock.now, r.start]
}
pred book[off: set Rule, r: Request] {
  r not in booked and canBook[off, r]
  bookedAt' = bookedAt + r -> Clock.now
  PayNeeded not in off implies Paid' = Paid + r else (Paid in Paid' and Paid' in Paid + r)
  keepClosed and keepEndings and keepNow
}
// 断ったときは、何も変わらない。
pred refuseBook[off: set Rule, r: Request] {
  r not in booked
  bookedAt' = bookedAt
  NoPayIfRefused not in off implies Paid' = Paid else (Paid in Paid' and Paid' in Paid + r)
  keepClosed and keepEndings and keepNow
}
// ---- 貸出停止時間を指定する ----
pred canClose[off: set Rule, c: Close] {
  ByLender in off or Clock.by = c.closeRoom.lender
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
  ByBorrower in off or Clock.by = r.borrower
  CancelBeforeStart in off or lt[Clock.now, r.start]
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
  ResultAfterStart in off or gt[Clock.now, r.start]
  ResultNotCancelled in off or no r.cancelledAt
  ResultOnce in off or no r.unusableAt
}
pred result[off: set Rule, r: Request] {
  canResult[off, r]
  unusableAt' = unusableAt ++ r -> Clock.now
  cancelledAt' = cancelledAt
  keepBooked and keepClosed and keepNow
}
// ---- 時刻が進む。利用済みへの変化は、時刻から導くので、操作を置かない ----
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
// ほかの予約の清掃時間が終わる時刻から申し込める。貸主も、自分の部屋を借主として予約できる。
run rightAfterCleaning { inv and some r: Request, o: active | o.room = r.room and r.start = o.end.next and book[none, r] } for 3 but 9 Time, 2 steps expect 1
run lenderBooksOwnRoom { inv and some r: Request | r.borrower = r.room.lender and book[none, r] } for 3 but 9 Time, 2 steps expect 1
// 貸出停止時間どうしは重なってよい。
run closedTwice { inv and some disj c, d: Closed | c.closeRoom = d.closeRoom and some closedTime[c] & closedTime[d] } for 3 but 9 Time, 1 steps expect 1

// ==== 分割に、漏れと重なりが無い ====
check stagesNoGap { inv implies all r: booked | notStarted[r] or inUse[r] or used[r] or cancelled[r] or unusable[r] } for 3 but 9 Time, 1 steps expect 0
check stagesNoOverlap { inv implies all r: booked {
  notStarted[r] implies not (inUse[r] or used[r] or cancelled[r] or unusable[r])
  inUse[r] implies not (used[r] or cancelled[r] or unusable[r])
  used[r] implies not (cancelled[r] or unusable[r])
  not (cancelled[r] and unusable[r]) } } for 3 but 9 Time, 1 steps expect 0
check roomTimeNoOverlap { inv implies no m: Room, t: Time | reservedTime[m, t] and notForRent[m, t] } for 3 but 9 Time, 1 steps expect 0

// ==== 不変条件は、始めに成り立ち、どの操作の後も成り立つ ====
check invAtStart { (no bookedAt and no Paid and no Closed and no cancelledAt and no unusableAt) implies inv } for 3 but 9 Time, 1 steps expect 0
check invKept { (inv and oneStep[none]) implies after inv } for 3 but 9 Time, 2 steps expect 0
check recordsKept { (inv and oneStep[none]) implies recordsStay } for 3 but 9 Time, 2 steps expect 0
check ownersKept { (inv and oneStep[none]) implies onlyByOwner } for 3 but 9 Time, 2 steps expect 0

// ==== 決まりから導けると書いたこと ====
// ほかの予約の利用終了時刻からも、清掃時間が貸出停止時間に重なる時間にも、申し込めない。
check notFromEndOfPrevious { inv implies no r: Request - booked, o: active | o.room = r.room and r.start = o.end and canBook[none, r] } for 3 but 9 Time, 1 steps expect 0
check notUntilClosedStarts { inv implies no r: Request - booked, c: Closed | c.closeRoom = r.room and r.end = c.from and canBook[none, r] } for 3 but 9 Time, 1 steps expect 0
// 利用不能の予約は取り消せない。取消しの条件に書かなくても、利用開始時刻の条件が断る。
check unusableIsNotCancelled { inv implies no r: unusableAt.Time | canCancel[none, r] } for 3 but 9 Time, 1 steps expect 0
run unusableAndItsBorrower { inv and some r: unusableAt.Time | Clock.by = r.borrower } for 3 but 9 Time, 1 steps expect 1
// 借主でない貸主は、その予約を取り消せない。
check otherLenderCannotCancel { inv implies no r: booked | Clock.by = r.room.lender and r.borrower != r.room.lender and canCancel[none, r] } for 3 but 9 Time, 1 steps expect 0
