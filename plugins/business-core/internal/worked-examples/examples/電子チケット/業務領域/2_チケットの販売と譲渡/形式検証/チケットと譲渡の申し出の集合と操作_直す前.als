// チケットと譲渡の申し出の集合と操作で、決まりの条件を一つずつ外したもの。expect 1 の検査は、外した条件で破れる不変条件に反例を出す。
module ticket_sale_sets_before
open チケットと譲渡の申し出の集合と操作

// 購入する
check offBuyReleased { (inv and oneStep[BuyReleased]) implies after soldOnlyReleased } for 4 but 5 Int, 2 steps expect 1
check offBuyOnSale { (inv and oneStep[BuyOnSale]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
check offBuyNotCancelled { (inv and oneStep[BuyNotCancelled]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
check offBuyRemaining { (inv and oneStep[BuyRemaining]) implies after soldWithinLimit } for 4 but 5 Int, 2 steps expect 1
check offBuyPersonLimit { (inv and oneStep[BuyPersonLimit]) implies after heldWithinLimit } for 4 but 5 Int, 2 steps expect 1
check offBuyPaid { (inv and oneStep[BuyPaid]) implies after oneHolder } for 4 but 5 Int, 2 steps expect 1
check offBuyWhole { (inv and oneStep[BuyWhole]) implies wholeOrder } for 4 but 5 Int, 2 steps expect 1
// 譲渡を申し出る
check offOfferByHolder { (inv and oneStep[OfferByHolder]) implies after offerByHolder } for 4 but 5 Int, 2 steps expect 1
check offOfferNoWaiting { (inv and oneStep[OfferNoWaiting]) implies after offerByHolder } for 4 but 5 Int, 2 steps expect 1
check offOfferToOther { (inv and oneStep[OfferToOther]) implies after offerByHolder } for 4 but 5 Int, 2 steps expect 1
check offOfferOnSale { (inv and oneStep[OfferOnSale]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
check offOfferNotCancelled { (inv and oneStep[OfferNotCancelled]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
// 取り下げる、辞退する
check offWithdrawByGiver { (inv and oneStep[WithdrawByGiver]) implies rightPerson } for 4 but 5 Int, 2 steps expect 1
check offDeclineByTaker { (inv and oneStep[DeclineByTaker]) implies rightPerson } for 4 but 5 Int, 2 steps expect 1
check offEndWaiting { (inv and oneStep[EndWaiting]) implies after oneAnswer } for 4 but 5 Int, 2 steps expect 1
// 承諾する
check offAcceptByTaker { (inv and oneStep[AcceptByTaker]) implies movedByOffer } for 4 but 5 Int, 2 steps expect 1
check offAcceptUnanswered { (inv and oneStep[AcceptUnanswered]) implies movedByOffer } for 4 but 5 Int, 2 steps expect 1
check offAcceptOnSale { (inv and oneStep[AcceptOnSale]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
check offAcceptNotCancelled { (inv and oneStep[AcceptNotCancelled]) implies stoppedKept } for 4 but 5 Int, 2 steps expect 1
check offAcceptPersonLimit { (inv and oneStep[AcceptPersonLimit]) implies after heldWithinLimit } for 4 but 5 Int, 2 steps expect 1
check offAcceptOnlyHolder { (inv and oneStep[AcceptOnlyHolder]) implies after oneHolder } for 4 but 5 Int, 2 steps expect 1
