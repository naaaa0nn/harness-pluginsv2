// 売れたチケットと譲渡の申し出のどの組み合わせからも、一つの操作の後に、決まりが成り立ち続けるかを調べる。
// 検証する資料：チケットの販売と譲渡の業務知識、チケットの販売と譲渡の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
module ticket_sale_sets
open util/ordering[Time] as ord

sig Time {}
sig Person {}
sig Amount {}                                  // 額。大きさは比べない
sig Event { from: one Time, to: one Time, var cancelled: lone Time }  // 開催。from と to は、販売期間の開始時刻と終了時刻。cancelled は中止した時刻で、中止していなければ空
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

// 主催者が決める値。販売期間の開始時刻は終了時刻より前で、販売枚数と保有上限枚数は1枚以上である。
fact shape {
  all e: Event | lt[e.from, e.to]
  all k: Kind | k.saleLimit >= 1 and k.personLimit >= 1
}

// ---- 操作の条件に使う値 ----
fun sold: set Ticket { buyer.Person }                                          // 売れたチケット
// チケットの販売と譲渡の業務知識「残り枚数と保有枚数」：購入したチケットと、譲渡で持ち主になったチケットを足し、別の人に譲渡したチケットを除く。
fun held[p: Person, k: Kind]: set Ticket { holder.p & kind.k }                 // ある人が持っているチケット
// チケットの販売と譲渡の業務知識「販売期間の開始」：その時刻ちょうどから、チケットを購入できる。
// チケットの販売と譲渡の業務知識「販売期間の終了」：その時刻ちょうどから、購入も譲渡もできない。
pred onSale[e: Event] { gte[Now.time, e.from] and lt[Now.time, e.to] }         // 販売期間中
fun unanswered: set Offer { Made - Accepted - Declined - Withdrawn }
fun waiting: set Offer { { o: unanswered | onSale[o.ticket.kind.event] and no o.ticket.kind.event.cancelled } }  // 回答待ちである

// ---- 性質に使う値 ----
// 性質は、上の値と操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：プロダクトは次の五つを確かめ、すべて満たせば、譲渡の申し出を譲渡の相手に伝え、回答を待つ。
fun noAnswer: set Offer { { o: Made | o not in Accepted + Declined + Withdrawn } }   // 譲渡の相手も、譲渡を申し出た人も、何もしていない
// チケットの販売と譲渡の業務知識「時刻による変化」：その時刻になると、だれも操作しなくても、購入できるかと、譲渡できるかが変わる。
pred beforeSale[e: Event] { lt[Now.time, e.from] }
pred afterSale[e: Event] { lte[e.to, Now.time] }

// ---- いつも成り立つ性質 ----
// チケットの販売と譲渡の業務知識「常に成り立つ条件」：売れた枚数は、そのチケット種別の販売枚数を超えない。
pred soldWithinLimit { all k: Kind | #{ t: Ticket | t.kind = k and some t.buyer } <= k.saleLimit }
// チケットの販売と譲渡の業務知識「常に成り立つ条件」：一人の保有枚数は、そのチケット種別の保有上限枚数を超えない。
pred heldWithinLimit { all p: Person, k: Kind | #{ t: Ticket | t.kind = k and p in t.holder } <= k.personLimit }
// チケットの販売と譲渡の業務知識「常に成り立つ条件」：一枚のチケットの持ち主は、いつでも一人である。
// チケットの販売と譲渡の業務知識「購入」：購入は、代金の支払いと同時に成立する。
pred oneHolder { all t: sold | one t.holder and one t.buyer and t.paid = t.kind.price
  no (Ticket - sold).(holder + paid) }
// チケットの販売と譲渡の業務知識「譲渡の申し出」：一枚のチケットについて、回答待ちの譲渡の申し出は一つまでである。
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡の相手が、譲渡を申し出た人とは別の人である
// 販売期間の終了か中止で終わったものも含む、回答の付いていない譲渡の申し出について調べる。
pred offerByHolder { all t: Ticket | lone noAnswer & ticket.t
  all o: noAnswer | o.ticket.holder = o.giver and o.taker != o.giver }
// チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：譲渡の申し出は、必ず次の五つのどれかで終わる。
pred oneAnswer { no Accepted & Declined and no Accepted & Withdrawn and no Declined & Withdrawn
  Accepted + Declined + Withdrawn in Made }
// チケットの販売と譲渡の業務知識「購入」：申し込まれたチケット種別が発売されている
pred soldOnlyReleased { sold.kind in Released }
// チケットの販売と譲渡の業務知識「販売期間の開始」：その時刻ちょうどから、チケットを購入できる。
// 開始時刻より前に売れたチケットは無い。このため、開始時刻より前に、譲渡を申し出ることも承諾することもできない。
pred soldAfterStart { no t: Ticket | some t.buyer and beforeSale[t.kind.event] }
// 決まりの文は無い。開催を中止した時刻が今より後にならないことを、モデルのために確かめる。
pred cancelledByNow { all e: Event | all c: e.cancelled | lte[c, Now.time] }
pred inv { soldWithinLimit and heldWithinLimit and oneHolder and offerByHolder and oneAnswer and soldOnlyReleased
  and soldAfterStart and cancelledByNow }
// 次は、一つの操作の前と後を比べる。
// チケットの販売と譲渡の業務知識「常に成り立つ条件」：一枚のチケットの購入者と払った額は、購入が成立した時のまま変わらない。
pred purchaseKept { buyer in buyer' and paid in paid' and all t: sold | t.buyer' = t.buyer and t.paid' = t.paid }
// チケットの販売と譲渡の業務知識「常に成り立つ条件」：販売期間が終わった後は、持ち主が替わらない。
// チケットの販売と譲渡の業務知識「販売期間の終了」：その時刻ちょうどから、購入も譲渡もできない。
// チケットの販売と譲渡の業務知識「開催の中止による変化」：主催者が開場時刻より前に開催を中止すると、販売期間が残っていても、だれも購入や譲渡ができなくなる。
// チケットの販売と譲渡の業務知識「販売期間の終了」：どの譲渡の申し出も終わり、チケットの持ち主は、譲渡を申し出た人のまま替わらない。
// チケットの販売と譲渡の業務知識「開催の中止による変化」：回答待ちの譲渡の申し出も、すべて終わる。
// 終わった譲渡の申し出には、承諾、辞退、取下げのどれも付かない。
pred stoppedKept { all t: Ticket | (beforeSale[t.kind.event] or afterSale[t.kind.event] or some t.kind.event.cancelled)
  implies t.holder' = t.holder and t.buyer' = t.buyer and all o: ticket.t {
    o in Made' iff o in Made
    o in Accepted' iff o in Accepted
    o in Declined' iff o in Declined
    o in Withdrawn' iff o in Withdrawn } }
// チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：チケットの持ち主が替わるのは、承諾されたときだけである。
pred movedByOffer { all t: sold | t.holder' != t.holder implies
  some o: noAnswer & ticket.t | t.holder' = o.taker and Now.who = o.taker and o in Accepted' }
// チケットの販売と譲渡の業務知識「譲渡の承諾」：すべて満たせば、プロダクトは譲渡の相手をチケットの持ち主にする。
// チケットの販売と譲渡の業務知識「譲渡の承諾」：持ち主が替わるのと同時に、譲渡の申し出は終わる。
pred acceptedMoves { all o: Accepted' - Accepted | o.ticket.holder' = o.taker and o.ticket.holder != o.taker }
// チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：終わった譲渡の申し出は、回答待ちに戻らない。
pred answersKept { Accepted in Accepted' and Declined in Declined' and Withdrawn in Withdrawn' and Made in Made' }
// チケットの販売と譲渡の業務知識「購入」：プロダクトは、購入の申込みが表の五つの条件をすべて満たせば、申し込まれた枚数の全部をチケット種別の価格で売る。
// チケットの販売と譲渡の業務知識「購入」：購入者は、購入したチケットの最初の持ち主になる。
pred wholeOrder { let got = buyer'.Person - buyer.Person | some got implies
  got = Now.want and got.buyer' = Now.who and got.holder' = Now.who }
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
// チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げようとしたのが譲渡を申し出た人でないか、譲渡の申し出がすでに終わっていれば、プロダクトは取下げを断る。
// チケットの販売と譲渡の業務知識「譲渡の辞退」：辞退しようとしたのが譲渡の相手でないか、譲渡の申し出がすでに終わっていれば、プロダクトは辞退を断る。
pred rightPerson { all o: Made' - Made | Now.who = o.ticket.holder
  all o: Withdrawn' - Withdrawn | Now.who = o.giver
  all o: Declined' - Declined | Now.who = o.taker }

// ---- 外せる条件。off に入れた条件だけを、操作が確かめない ----
abstract sig Rule {}
one sig BuyReleased, BuyOnSale, BuyNotCancelled, BuyRemaining, BuyPersonLimit, BuyPaid, BuyWhole,
  OfferByHolder, OfferOnSale, OfferNotCancelled, OfferNoWaiting, OfferToOther,
  EndUnanswered, EndOnSale, EndNotCancelled, WithdrawByGiver, DeclineByTaker,
  AcceptByTaker, AcceptUnanswered, AcceptOnSale, AcceptNotCancelled, AcceptPersonLimit, AcceptOnlyHolder, AcceptMoves extends Rule {}

pred keepTickets { buyer' = buyer and holder' = holder and paid' = paid }
pred keepOffers { Made' = Made and Accepted' = Accepted and Declined' = Declined and Withdrawn' = Withdrawn }
pred keepOthers { cancelled' = cancelled and Released' = Released and Now.time' = Now.time }

// ---- 購入。want は、申し込んだ枚数の分の、まだ売れていないチケットである ----
pred canBuy[off: set Rule, p: Person, k: Kind, want: set Ticket] {
  some want and want in kind.k - sold
  // チケットの販売と譲渡の業務知識「購入」：申し込まれたチケット種別が発売されている
  BuyReleased in off or k in Released
  // チケットの販売と譲渡の業務知識「購入」：購入の申込みを受けた時も、答えを決める時も、販売期間中である
  // 一つの操作の前と後だけを見るので、受けた時と答えを決める時は同じ時刻である。
  BuyOnSale in off or onSale[k.event]
  // チケットの販売と譲渡の業務知識「購入」：開催が中止されていない
  BuyNotCancelled in off or no k.event.cancelled
  // チケットの販売と譲渡の業務知識「購入」：申し込まれた枚数が、残り枚数を超えない
  BuyRemaining in off or plus[#(sold & kind.k), #want] <= k.saleLimit
  // チケットの販売と譲渡の業務知識「購入」：購入した後の保有枚数が、保有上限枚数を超えない
  BuyPersonLimit in off or plus[#held[p, k], #want] <= k.personLimit
}
pred buy[off: set Rule, p: Person, k: Kind] {
  let got = Now.got {
    canBuy[off, p, k, got] and Now.who = p
    // チケットの販売と譲渡の業務知識「購入」：購入の申込みどおりに購入すると残り枚数か保有上限枚数を超える場合、プロダクトは一枚も売らない。
    BuyWhole in off implies got in Now.want else got = Now.want
    // チケットの販売と譲渡の業務知識「購入」：購入者は、購入したチケットの最初の持ち主になる。
    buyer' = buyer + got -> p and holder' = holder + got -> p
    // チケットの販売と譲渡の業務知識「購入」：購入は、代金の支払いと同時に成立する。
    BuyPaid not in off implies paid' = paid + got -> k.price else (paid in paid' and paid' in paid + got -> k.price)
  }
  keepOffers and keepOthers
}
// ---- 譲渡の申し出の操作 ----
pred offer[off: set Rule, o: Offer] {
  o not in Made and o.ticket in sold and o.giver = Now.who
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
  OfferByHolder in off or o.ticket.holder = o.giver
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：販売期間中である
  OfferOnSale in off or onSale[o.ticket.kind.event]
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：開催が中止されていない
  OfferNotCancelled in off or no o.ticket.kind.event.cancelled
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：そのチケットに、回答待ちの譲渡の申し出が無い
  OfferNoWaiting in off or no waiting & ticket.(o.ticket)
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡の相手が、譲渡を申し出た人とは別の人である
  OfferToOther in off or o.taker != o.giver
  Made' = Made + o and Accepted' = Accepted and Declined' = Declined and Withdrawn' = Withdrawn
  keepTickets and keepOthers
}
// ---- 譲渡の申し出の取下げと譲渡の辞退に共通の条件。回答待ちであることを、回答が付いていないこと、販売期間中であること、中止されていないことに分けて書く ----
pred canEnd[off: set Rule, o: Offer] {
  o in Made and (EndUnanswered in off or o in unanswered)
  EndOnSale in off or onSale[o.ticket.kind.event]
  EndNotCancelled in off or no o.ticket.kind.event.cancelled
}
// ---- 譲渡の申し出の取下げ ----
// チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げようとしたのが譲渡を申し出た人でないか、譲渡の申し出がすでに終わっていれば、プロダクトは取下げを断る。
pred withdraw[off: set Rule, o: Offer] {
  canEnd[off, o]
  WithdrawByGiver in off or Now.who = o.giver
  Withdrawn' = Withdrawn + o and Made' = Made and Accepted' = Accepted and Declined' = Declined
  keepTickets and keepOthers
}
// ---- 譲渡の承諾 ----
pred accept[off: set Rule, o: Offer] {
  let e = o.ticket.kind.event, p = o.taker {
    // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
    // 回答待ちであることを、回答が付いていないこと、承諾した人が譲渡の相手であること、販売期間中で中止されていないことに分けて書く。
    o in Made and (AcceptUnanswered in off or o in unanswered)
    AcceptByTaker in off or Now.who = p
    // チケットの販売と譲渡の業務知識「譲渡の承諾」：販売期間中である
    AcceptOnSale in off or onSale[e]
    // チケットの販売と譲渡の業務知識「譲渡の承諾」：開催が中止されていない
    AcceptNotCancelled in off or no e.cancelled
    // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した後の保有枚数が、保有上限枚数を超えない
    AcceptPersonLimit in off or plus[#held[p, o.ticket.kind], 1] <= o.ticket.kind.personLimit
    // チケットの販売と譲渡の業務知識「常に成り立つ条件」：一枚のチケットの持ち主は、いつでも一人である。
    // チケットの販売と譲渡の業務知識「譲渡の承諾」：すべて満たせば、プロダクトは譲渡の相手をチケットの持ち主にする。
    holder' = (AcceptMoves in off => holder else AcceptOnlyHolder in off => holder + o.ticket -> p else holder ++ o.ticket -> p)
  }
  buyer' = buyer and paid' = paid
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：持ち主が替わるのと同時に、譲渡の申し出は終わる。
  Accepted' = Accepted + o and Made' = Made and Declined' = Declined and Withdrawn' = Withdrawn
  keepOthers
}
// ---- 譲渡の辞退 ----
// チケットの販売と譲渡の業務知識「譲渡の辞退」：辞退しようとしたのが譲渡の相手でないか、譲渡の申し出がすでに終わっていれば、プロダクトは辞退を断る。
pred decline[off: set Rule, o: Offer] {
  canEnd[off, o]
  DeclineByTaker in off or Now.who = o.taker
  Declined' = Declined + o and Made' = Made and Accepted' = Accepted and Withdrawn' = Withdrawn
  keepTickets and keepOthers
}
// ---- チケット種別の発売、開催の中止、時刻の進み。発売と中止の条件は、チケット種別の業務知識と開催の中止の業務連携が定める ----
pred releaseKind[k: Kind] { Released' = Released + k and cancelled' = cancelled and Now.time' = Now.time and keepTickets and keepOffers }
pred cancel[e: Event] { no e.cancelled and cancelled' = cancelled + e -> Now.time and Released' = Released and Now.time' = Now.time and keepTickets and keepOffers }
pred tick { gt[Now.time', Now.time] and cancelled' = cancelled and Released' = Released and keepTickets and keepOffers }

pred oneStep[off: set Rule] {
  (some p: Person, k: Kind | buy[off, p, k])
  or (some o: Offer | offer[off, o] or withdraw[off, o] or accept[off, o] or decline[off, o])
  or (some k: Kind | releaseKind[k]) or (some e: Event | cancel[e]) or tick
}

// ==== 成り立つ例 ====
run buyTwo { inv and some p: Person, k: Kind | #Now.got = 2 and some sold & kind.k and buy[none, p, k] } for 4 but 5 Int, 2 steps expect 1
run offerOne { inv and some o: Offer | offer[none, o] } for 4 but 5 Int, 2 steps expect 1
run withdrawOne { inv and some o: Offer | withdraw[none, o] } for 4 but 5 Int, 2 steps expect 1
run declineOne { inv and some o: Offer | decline[none, o] } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の承諾」：売り切れたチケット種別でも、譲渡の相手は承諾できる。
run acceptSoldOut { inv and some o: Offer | #(sold & kind.(o.ticket.kind)) = o.ticket.kind.saleLimit and accept[none, o] } for 4 but 5 Int, 2 steps expect 1
// 譲渡で持ち主になった人が、さらに別の人に譲渡を申し出る。前の譲渡の申し出は、承諾されて終わっている。
run offerAgain { inv and some o: Offer, p: Accepted | p.ticket = o.ticket and o.giver = p.taker and o.taker != p.giver and offer[none, o] } for 4 but 5 Int, 2 steps expect 1
// 回答待ちの譲渡の申し出があるまま、販売期間が終わる。
run expireWaiting { inv and tick and some o: waiting | gte[Now.time', o.ticket.kind.event.to] } for 4 but 5 Int, 2 steps expect 1

// 販売期間が終わって譲渡の申し出が終わった後に、開催が中止される。
run cancelAfterExpired { inv and some o: expired | cancel[o.ticket.kind.event] } for 4 but 5 Int, 2 steps expect 1

// ==== いつも成り立つ性質は、始めに成り立ち、どの操作の後も成り立つ ====
check invAtStart { (no cancelled and no buyer and no holder and no paid and no Made and no Accepted and no Declined and no Withdrawn) implies inv } for 4 but 5 Int, 1 steps expect 0
check invKept { (inv and oneStep[none]) implies after inv } for 4 but 5 Int, 2 steps expect 0
check changesAllowed { (inv and oneStep[none]) implies
  (purchaseKept and stoppedKept and movedByOffer and acceptedMoves and answersKept and wholeOrder and rightPerson) } for 4 but 5 Int, 2 steps expect 0
// チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：譲渡の申し出は、必ず次の五つのどれかで終わる。
// 販売期間が終わって終わった譲渡の申し出は、後で開催が中止されても、販売期間が終わったものに数える。
fun leftWaiting: set Offer { { o: noAnswer | let e = o.ticket.kind.event | not beforeSale[e] and not afterSale[e] and no e.cancelled } }
fun expired: set Offer { { o: noAnswer | let e = o.ticket.kind.event | afterSale[e] and no c: e.cancelled | lt[c, e.to] } }
fun stoppedByCancel: set Offer { { o: noAnswer | let e = o.ticket.kind.event | some c: e.cancelled | lt[c, e.to] } }
// どの譲渡の申し出も、回答待ちと五つの終わり方のうち、一つだけに当たる。操作の条件に使う「回答待ち」も、これと同じになる。
check endingsOnce { inv implies {
  Made = leftWaiting + Accepted + Declined + Withdrawn + expired + stoppedByCancel
  disj[leftWaiting, Accepted, Declined, Withdrawn, expired, stoppedByCancel]
  waiting = leftWaiting }
} for 4 but 5 Int, 1 steps expect 0
