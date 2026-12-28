// チケットと譲渡の申し出の集合と操作で、決まりの条件を一つずつ外したもの。検査ごとに、直前の注釈の決まりを確かめない。expect 1 の検査は、その決まりが無いと破れる性質に反例を出す。
module ticket_sale_sets_before
open チケットと譲渡の申し出の集合と操作

// チケットの販売と譲渡の業務知識「購入」：申し込まれたチケット種別が発売されている
check offBuyReleased { (inv and oneStep[BuyReleased]) implies after soldOnlyReleased } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「購入」：購入の申込みを受けた時も、答えを決める時も、販売期間中である
check offBuyOnSale { (inv and oneStep[BuyOnSale]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「購入」：開催が中止されていない
check offBuyNotCancelled { (inv and oneStep[BuyNotCancelled]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「購入」：申し込まれた枚数が、残り枚数を超えない
check offBuyRemaining { (inv and oneStep[BuyRemaining]) implies after soldWithinLimit } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「購入」：購入した後の保有枚数が、保有上限枚数を超えない
check offBuyPersonLimit { (inv and oneStep[BuyPersonLimit]) implies after heldWithinLimit } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「購入」：購入は、代金の支払いと同時に成立する。
check offBuyPaid { (inv and oneStep[BuyPaid]) implies after oneHolder } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「購入」：購入の申込みどおりに購入すると残り枚数か保有上限枚数を超える場合、プロダクトは一枚も売らない。
check offBuyWhole { (inv and oneStep[BuyWhole]) implies wholeOrder } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
check offOfferByHolder { (inv and oneStep[OfferByHolder]) implies after offerByHolder } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：そのチケットに、回答待ちの譲渡の申し出が無い
check offOfferNoWaiting { (inv and oneStep[OfferNoWaiting]) implies after offerByHolder } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡の相手が、譲渡を申し出た人とは別の人である
check offOfferToOther { (inv and oneStep[OfferToOther]) implies after offerByHolder } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：販売期間中である
check offOfferOnSale { (inv and oneStep[OfferOnSale]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：開催が中止されていない
check offOfferNotCancelled { (inv and oneStep[OfferNotCancelled]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げようとしたのが譲渡を申し出た人でないか、譲渡の申し出がすでに終わっていれば、プロダクトは取下げを断る。
check offWithdrawByGiver { (inv and oneStep[WithdrawByGiver]) implies rightPerson } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の辞退」：辞退しようとしたのが譲渡の相手でないか、譲渡の申し出がすでに終わっていれば、プロダクトは辞退を断る。
check offDeclineByTaker { (inv and oneStep[DeclineByTaker]) implies rightPerson } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げようとしたのが譲渡を申し出た人でないか、譲渡の申し出がすでに終わっていれば、プロダクトは取下げを断る。
// チケットの販売と譲渡の業務知識「譲渡の辞退」：辞退しようとしたのが譲渡の相手でないか、譲渡の申し出がすでに終わっていれば、プロダクトは辞退を断る。
check offEndUnanswered { (inv and oneStep[EndUnanswered]) implies after oneAnswer } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「販売期間の終了」：どの譲渡の申し出も終わり、チケットの持ち主は、譲渡を申し出た人のまま替わらない。
// 販売期間が終わって終わった譲渡の申し出を、取り下げるか、辞退する。
check offEndOnSale { (inv and oneStep[EndOnSale]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「開催の中止による変化」：回答待ちの譲渡の申し出も、すべて終わる。
// 開催が中止されて終わった譲渡の申し出を、取り下げるか、辞退する。
check offEndNotCancelled { (inv and oneStep[EndNotCancelled]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
// 承諾した人が、その譲渡の相手であることだけを確かめない。
check offAcceptByTaker { (inv and oneStep[AcceptByTaker]) implies movedByOffer } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
check offAcceptUnanswered { (inv and oneStep[AcceptUnanswered]) implies movedByOffer } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の承諾」：販売期間中である
check offAcceptOnSale { (inv and oneStep[AcceptOnSale]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の承諾」：開催が中止されていない
check offAcceptNotCancelled { (inv and oneStep[AcceptNotCancelled]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した後の保有枚数が、保有上限枚数を超えない
check offAcceptPersonLimit { (inv and oneStep[AcceptPersonLimit]) implies after heldWithinLimit } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「常に成り立つ条件」：一枚のチケットの持ち主は、いつでも一人である。
check offAcceptOnlyHolder { (inv and oneStep[AcceptOnlyHolder]) implies after oneHolder } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の承諾」：すべて満たせば、プロダクトは譲渡の相手をチケットの持ち主にする。
// 譲渡の承諾が成立しても、持ち主を替えない。
check offAcceptMoves { (inv and oneStep[AcceptMoves]) implies acceptedMoves } for 4 but 5 Int, 2 steps expect 1
// チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：譲渡の申し出は、必ず次の五つのどれかで終わる。
// 販売期間が終わった後に中止された開催でも、販売期間が終わる前に中止されたかを見ずに、開催が中止されたものに数える。
fun cancelledAnyTime: set Offer { { o: noAnswer | some o.ticket.kind.event.cancelled } }
check offFirstEnding { inv implies disj[expired, cancelledAnyTime] } for 4 but 5 Int, 1 steps expect 1
