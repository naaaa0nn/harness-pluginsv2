// チケットの販売と譲渡の抽象モデルのうち、集合、関係、分割と、一つの操作の前後で不変条件が保たれるかを調べる。
// 記号（I1、A1 など）と操作の名前は、チケットの販売と譲渡の抽象モデルのものである。
module ticket_sale_sets
open util/ordering[Time] as ord

sig Time {}
sig Person {}
sig Amount {}                                  // 額。大きさは比べない
sig Event { from: one Time, to: one Time, var cancelled: lone Yes }   // 開催。from と to は、販売期間の開始時刻と終了時刻
one sig Yes {}
sig Kind { event: one Event, price: one Amount, saleLimit: one Int, personLimit: one Int }
var sig Released in Kind {}                    // 発売したチケット種別
sig Ticket {                                   // チケット。売れたものは、購入者がいる
  kind: one Kind,
  var buyer: set Person, var holder: set Person, var paid: set Amount
}
sig Offer { ticket: one Ticket, giver: one Person, taker: one Person }  // 譲渡の申し出。まだ譲渡を申し出ていないものも含む
var sig Made in Offer {}                       // 譲渡を申し出たもの
var sig Accepted, Declined, Withdrawn in Offer {}
one sig Now { var time: one Time, var who: one Person, var want: set Ticket, var got: set Ticket }
// 今の時刻、操作を依頼した人、購入で申し込んだ枚数の分と、売れる分

fact shape {
  all e: Event | lt[e.from, e.to]
  all k: Kind | k.saleLimit >= 1 and k.personLimit >= 1
}

// ---- 導く値 ----
fun sold: set Ticket { buyer.Person }                                          // 売れたチケット
fun held[p: Person, k: Kind]: set Ticket { holder.p & kind.k }                 // ある人が持っているチケット
pred onSale[e: Event] { gte[Now.time, e.from] and lt[Now.time, e.to] }         // 販売期間中
fun unanswered: set Offer { Made - Accepted - Declined - Withdrawn }
fun waiting: set Offer { { o: unanswered | onSale[o.ticket.kind.event] and no o.ticket.kind.event.cancelled } }  // 回答待ちである

// ---- 不変条件 ----
// 譲渡の申し出の数と譲渡を申し出た人（I6）は、期限や中止で終わったものも含む、回答の付いていない譲渡の申し出について書く。
pred soldWithinLimit { all k: Kind | #(sold & kind.k) <= k.saleLimit }                                // I1
pred heldWithinLimit { all p: Person, k: Kind | #held[p, k] <= k.personLimit }                        // I2
pred oneHolder { all t: sold | one t.holder and one t.buyer and t.paid = t.kind.price
  no (Ticket - sold).(holder + paid) }                                                                // I3
pred offerByHolder { all t: Ticket | lone unanswered & ticket.t                                       // I6
  all o: unanswered | o.ticket.holder = o.giver and o.taker != o.giver }
pred oneAnswer { no Accepted & Declined and no Accepted & Withdrawn and no Declined & Withdrawn       // I8
  Accepted + Declined + Withdrawn in Made }
pred soldOnlyReleased { sold.kind in Released }                                                       // I10
pred inv { soldWithinLimit and heldWithinLimit and oneHolder and offerByHolder and oneAnswer and soldOnlyReleased }
// 次は、一つの操作の前と後を比べる。
pred purchaseKept { buyer in buyer' and paid in paid' and all t: sold | t.buyer' = t.buyer and t.paid' = t.paid }   // I4
pred stoppedKept { all t: Ticket | (not onSale[t.kind.event] or some t.kind.event.cancelled)          // I5
  implies t.holder' = t.holder and t.buyer' = t.buyer and no (Made' - Made) & ticket.t }
pred movedByOffer { all t: sold | t.holder' != t.holder implies                                       // I7
  some o: waiting & ticket.t | t.holder' = o.taker and Now.who = o.taker and o in Accepted' }
pred answersKept { Accepted in Accepted' and Declined in Declined' and Withdrawn in Withdrawn' and Made in Made' }  // I8
pred wholeOrder { let got = buyer'.Person - buyer.Person | some got implies                           // I9
  got = Now.want and got.buyer' = Now.who and got.holder' = Now.who }
pred rightPerson { all o: Made' - Made | Now.who = o.ticket.holder                                    // I11
  all o: Withdrawn' - Withdrawn | Now.who = o.giver
  all o: Declined' - Declined | Now.who = o.taker }

// ---- 外せる条件。off に入れた条件だけを、操作が確かめない ----
abstract sig Rule {}
one sig BuyReleased, BuyOnSale, BuyNotCancelled, BuyRemaining, BuyPersonLimit, BuyPaid, BuyWhole,
  OfferByHolder, OfferOnSale, OfferNotCancelled, OfferNoWaiting, OfferToOther,
  EndWaiting, WithdrawByGiver, DeclineByTaker,
  AcceptByTaker, AcceptUnanswered, AcceptOnSale, AcceptNotCancelled, AcceptPersonLimit, AcceptOnlyHolder extends Rule {}

pred keepTickets { buyer' = buyer and holder' = holder and paid' = paid }
pred keepOffers { Made' = Made and Accepted' = Accepted and Declined' = Declined and Withdrawn' = Withdrawn }
pred keepOthers { cancelled' = cancelled and Released' = Released and Now.time' = Now.time }

// ---- O1 購入する。want は、申し込んだ枚数の分の、まだ売れていないチケットである ----
pred canBuy[off: set Rule, p: Person, k: Kind, want: set Ticket] {
  some want and want in kind.k - sold
  BuyReleased in off or k in Released
  BuyOnSale in off or onSale[k.event]
  BuyNotCancelled in off or no k.event.cancelled
  BuyRemaining in off or plus[#(sold & kind.k), #want] <= k.saleLimit
  BuyPersonLimit in off or plus[#held[p, k], #want] <= k.personLimit
}
pred buy[off: set Rule, p: Person, k: Kind] {
  let got = Now.got {
    canBuy[off, p, k, got] and Now.who = p
    BuyWhole in off implies got in Now.want else got = Now.want
    buyer' = buyer + got -> p and holder' = holder + got -> p
    BuyPaid not in off implies paid' = paid + got -> k.price else (paid in paid' and paid' in paid + got -> k.price)
  }
  keepOffers and keepOthers
}
// ---- O2 譲渡を申し出る ----
pred offer[off: set Rule, o: Offer] {
  o not in Made and o.ticket in sold and o.giver = Now.who
  OfferByHolder in off or o.ticket.holder = o.giver
  OfferOnSale in off or onSale[o.ticket.kind.event]
  OfferNotCancelled in off or no o.ticket.kind.event.cancelled
  OfferNoWaiting in off or no waiting & ticket.(o.ticket)
  OfferToOther in off or o.taker != o.giver
  Made' = Made + o and Accepted' = Accepted and Declined' = Declined and Withdrawn' = Withdrawn
  keepTickets and keepOthers
}
// ---- O3 譲渡の申し出を取り下げる ----
pred withdraw[off: set Rule, o: Offer] {
  o in Made and (EndWaiting in off or o in waiting)
  WithdrawByGiver in off or Now.who = o.giver
  Withdrawn' = Withdrawn + o and Made' = Made and Accepted' = Accepted and Declined' = Declined
  keepTickets and keepOthers
}
// ---- O4 承諾する ----
pred accept[off: set Rule, o: Offer] {
  let e = o.ticket.kind.event, p = o.taker {
    o in Made and (AcceptUnanswered in off or o in unanswered)
    AcceptByTaker in off or Now.who = p
    AcceptOnSale in off or onSale[e]
    AcceptNotCancelled in off or no e.cancelled
    AcceptPersonLimit in off or plus[#held[p, o.ticket.kind], 1] <= o.ticket.kind.personLimit
    holder' = (AcceptOnlyHolder in off => holder + o.ticket -> p else holder ++ o.ticket -> p)
  }
  buyer' = buyer and paid' = paid
  Accepted' = Accepted + o and Made' = Made and Declined' = Declined and Withdrawn' = Withdrawn
  keepOthers
}
// ---- O5 辞退する ----
pred decline[off: set Rule, o: Offer] {
  o in Made and (EndWaiting in off or o in waiting)
  DeclineByTaker in off or Now.who = o.taker
  Declined' = Declined + o and Made' = Made and Accepted' = Accepted and Withdrawn' = Withdrawn
  keepTickets and keepOthers
}
// ---- O6 チケット種別を発売する、O7 開催を中止する、時刻が進む ----
pred releaseKind[k: Kind] { Released' = Released + k and cancelled' = cancelled and Now.time' = Now.time and keepTickets and keepOffers }
pred cancel[e: Event] { cancelled' = cancelled + e -> Yes and Released' = Released and Now.time' = Now.time and keepTickets and keepOffers }
pred tick { gt[Now.time', Now.time] and cancelled' = cancelled and Released' = Released and keepTickets and keepOffers }

pred oneStep[off: set Rule] {
  (some p: Person, k: Kind | buy[off, p, k])
  or (some o: Offer | offer[off, o] or withdraw[off, o] or accept[off, o] or decline[off, o])
  or (some k: Kind | releaseKind[k]) or (some e: Event | cancel[e]) or tick
}

// ==== 作れる例 ====
run buyTwo { inv and some p: Person, k: Kind | #Now.got = 2 and some sold & kind.k and buy[none, p, k] } for 4 but 5 Int, 2 steps expect 1
run offerOne { inv and some o: Offer | offer[none, o] } for 4 but 5 Int, 2 steps expect 1
run withdrawOne { inv and some o: Offer | withdraw[none, o] } for 4 but 5 Int, 2 steps expect 1
run declineOne { inv and some o: Offer | decline[none, o] } for 4 but 5 Int, 2 steps expect 1
// 売り切れたチケット種別でも、承諾できる。購入者は変わらない。
run acceptSoldOut { inv and some o: Offer | #(sold & kind.(o.ticket.kind)) = o.ticket.kind.saleLimit and accept[none, o] } for 4 but 5 Int, 2 steps expect 1
// 譲渡で持ち主になった人が、さらに別の人に譲渡を申し出る。前の譲渡の申し出は、承諾されて終わっている。
run offerAgain { inv and some o: Offer, p: Accepted | p.ticket = o.ticket and o.giver = p.taker and o.taker != p.giver and offer[none, o] } for 4 but 5 Int, 2 steps expect 1
// 回答待ちの譲渡の申し出があるまま、販売期間が終わる。
run expireWaiting { inv and tick and some o: waiting | gte[Now.time', o.ticket.kind.event.to] } for 4 but 5 Int, 2 steps expect 1

// ==== 不変条件は、始めに成り立ち、どの操作の後も成り立つ ====
check invAtStart { (no buyer and no holder and no paid and no Made and no Accepted and no Declined and no Withdrawn) implies inv } for 4 but 5 Int, 1 steps expect 0
check invKept { (inv and oneStep[none]) implies after inv } for 4 but 5 Int, 2 steps expect 0
check changesAllowed { (inv and oneStep[none]) implies
  (purchaseKept and stoppedKept and movedByOffer and answersKept and wholeOrder and rightPerson) } for 4 but 5 Int, 2 steps expect 0
// 譲渡の申し出は、いつ見ても、回答待ちであるか、五つの終わり方のどれか一つに当たる。
pred expired[o: Offer] { o in unanswered and no o.ticket.kind.event.cancelled and not onSale[o.ticket.kind.event] }
pred stoppedByCancel[o: Offer] { o in unanswered and some o.ticket.kind.event.cancelled }
check endingsOnce { inv implies all o: Made {
  o in waiting or o in Accepted or o in Declined or o in Withdrawn or expired[o] or stoppedByCancel[o]
  not (expired[o] and stoppedByCancel[o]) and o in waiting + Accepted + Declined + Withdrawn implies not (expired[o] or stoppedByCancel[o]) }
} for 4 but 5 Int, 1 steps expect 0
