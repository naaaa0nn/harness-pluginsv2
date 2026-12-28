// 購入と譲渡の重なりから、条件を一つずつ外す。
module sale_overlap_before {
  import sale_overlap.* from "./購入と譲渡の重なり"

  pure val BUY_AS_READ = { ...NOW, buyAsRead: true }
  pure val PART = { ...NOW, part: true }
  pure val LIMIT_AS_READ = { ...NOW, limitAsRead: true }
  pure val OFFER_GONE = { ...NOW, offerGone: true }
  pure val OFFER_AS_READ = { ...NOW, offerAsRead: true }

  // 購入を、読んだ時の残り枚数・保有枚数・期間で決める。
  // 破れる性質：soldWithinLimit、heldWithinLimit、nothingAfterStop、acceptedWhenOk
  action stepBuyAsRead = stepWith(BUY_AS_READ)
  // 申し込んだ枚数が収まらなければ、収まる分だけ売る。
  // 破れる性質：allOrNothing
  action stepSellPart = stepWith(PART)
  // 譲渡の承諾を、読んだ時の保有枚数・期間で決める。
  // 破れる性質：heldWithinLimit、acceptedWhenOk
  action stepLimitAsRead = stepWith(LIMIT_AS_READ)
  // 譲渡の承諾が成立する時に、譲渡の申し出がまだ回答待ちであるかを確かめない。
  // 破れる性質：onlyByOffer
  action stepOfferGone = stepWith(OFFER_GONE)
  // 譲渡の申し出を、読んだ時の持ち主と、回答待ちの譲渡の申し出の有無で決める。
  // 破れる性質：oneOfferByHolder、nothingAfterStop
  action stepOfferAsRead = stepWith(OFFER_AS_READ)

  // 譲渡の承諾を断ったら、譲渡の申し出も終わらせる。
  // 破れる性質：offerKeptOnRefusal
  action stepEndOnRefuse = stepWith({ ...NOW, endOnRefuse: true })

  run oversoldTest =
    init.then(start).then(bought(1, "購入者A", 2)).then(readBuy(1, "利用者B", 1)).then(readBuy(2, "利用者C", 1))
      .then(confirm(1, BUY_AS_READ)).then(confirm(2, BUY_AS_READ)).expect(not(soldWithinLimit))
  run soldInPartTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(readBuy(1, "購入者A", 2)).then(confirm(1, PART))
      .expect(not(allOrNothing))
  run heldTooManyTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "利用者B")).then(readAccept(1, 1))
      .then(bought(2, "利用者B", 2)).then(confirm(1, LIMIT_AS_READ)).expect(not(heldWithinLimit))
  run takenAfterWithdrawTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "利用者B")).then(readAccept(1, 1)).then(readEnd(2, 1))
      .then(confirm(2, NOW)).then(confirm(1, OFFER_GONE)).expect(not(onlyByOffer))
  run offeredToTwoTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(readOffer(1, 1, "利用者B")).then(readOffer(2, 1, "利用者C"))
      .then(confirm(1, OFFER_AS_READ)).then(confirm(2, OFFER_AS_READ)).expect(not(oneOfferByHolder))
  // 期間が終わると譲渡の申し出も終わるので、承諾する時に期間を確かめなくても、持ち主は替わらない。
  run stoppedOfferNotTakenTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "利用者B")).then(readAccept(1, 1)).then(stop)
      .then(confirm(1, LIMIT_AS_READ)).expect(nothingAfterStop and s.holder.get(1) == "購入者A")
  run offeredAfterStopTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(readOffer(1, 1, "利用者B")).then(stop)
      .then(confirm(1, OFFER_AS_READ)).expect(not(nothingAfterStop))
}
