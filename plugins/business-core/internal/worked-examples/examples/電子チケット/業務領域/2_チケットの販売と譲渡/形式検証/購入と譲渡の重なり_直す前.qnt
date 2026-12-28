// 購入と譲渡の重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module sale_overlap_before {
  import sale_overlap.* from "./購入と譲渡の重なり"

  pure val BUY_AS_READ = { ...NOW, buyAsRead: true }
  pure val PART = { ...NOW, part: true }
  pure val LIMIT_AS_READ = { ...NOW, limitAsRead: true }
  pure val OFFER_GONE = { ...NOW, offerGone: true }
  pure val OFFER_BY_PEOPLE = { ...NOW, offerByPeople: true }
  pure val IGNORE_RECEIVED = { ...NOW, ignoreReceived: true }
  pure val OFFER_AS_READ = { ...NOW, offerAsRead: true }

  // チケットの販売と譲渡の業務知識「操作」：プロダクトは、操作への答えを決める時点の時刻と枚数で条件を確かめる。
  // 購入を、読んだ時の残り枚数・保有枚数・期間で決める。
  // 破れる性質：soldWithinLimit、heldWithinLimit、nothingAfterStop、acceptedWhenOk
  action stepBuyAsRead = stepWith(BUY_AS_READ)
  // チケットの販売と譲渡の業務知識「販売期間の開始」：プロダクトは、販売期間の開始時刻より前に受けた購入の申込みを、答えを決める時点が開始時刻以降でも断る。
  // 購入の申込みを受けた時刻を見ず、答えを決める時に販売期間中なら売る。
  // 破れる性質：refusedWhenNot
  action stepIgnoreReceived = stepWith(IGNORE_RECEIVED)
  // チケットの販売と譲渡の業務知識「購入」：購入の申込みどおりに購入すると残り枚数か保有上限枚数を超える場合、プロダクトは一枚も売らない。
  // 申し込んだ枚数が収まらなければ、収まる分だけ売る。
  // 破れる性質：allOrNothing
  action stepSellPart = stepWith(PART)
  // チケットの販売と譲渡の業務知識「操作」：プロダクトは、操作への答えを決める時点の時刻と枚数で条件を確かめる。
  // 譲渡の承諾を、読んだ時の保有枚数・期間で決める。
  // 破れる性質：heldWithinLimit、acceptedWhenOk
  action stepLimitAsRead = stepWith(LIMIT_AS_READ)
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
  // 譲渡の承諾が成立する時に、譲渡の申し出がまだ回答待ちであるかを確かめない。
  // 破れる性質：onlyByOffer
  action stepOfferGone = stepWith(OFFER_GONE)
  // チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：同じ人にもう一度譲渡したいときも、持ち主は新しく譲渡を申し出る。
  // 譲渡の申し出を、譲渡を申し出た人と譲渡の相手だけで見分ける。
  // 破れる性質：onlyByOffer、refusedWhenNot
  action stepOfferByPeople = stepWith(OFFER_BY_PEOPLE)
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：そのチケットに、回答待ちの譲渡の申し出が無い
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：販売期間中である
  // 譲渡の申し出を、読んだ時の持ち主と、回答待ちの譲渡の申し出の有無で決める。
  // 破れる性質：oneOfferByHolder、nothingAfterStop
  action stepOfferAsRead = stepWith(OFFER_AS_READ)

  // チケットの販売と譲渡の業務知識「譲渡の承諾」：譲渡の申し出は回答待ちのまま残る。
  // 譲渡の承諾を断ったら、譲渡の申し出も終わらせる。
  // 破れる性質：offerKeptOnRefusal
  action stepEndOnRefuse = stepWith({ ...NOW, endOnRefuse: true })

  run oversoldTest =
    init.then(start).then(bought(1, "購入者A", 2)).then(readBuy(1, "譲渡の相手B", 1)).then(readBuy(2, "譲渡の相手C", 1))
      .then(confirm(1, BUY_AS_READ)).then(confirm(2, BUY_AS_READ)).expect(not(soldWithinLimit))
  run soldInPartTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(readBuy(1, "購入者A", 2)).then(confirm(1, PART))
      .expect(not(allOrNothing))
  run heldTooManyTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1))
      .then(bought(2, "譲渡の相手B", 2)).then(confirm(1, LIMIT_AS_READ)).expect(not(heldWithinLimit))
  run takenAfterWithdrawTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1)).then(readEnd(2, 1))
      .then(confirm(2, NOW)).then(confirm(1, OFFER_GONE)).expect(not(onlyByOffer))
  run staleAcceptTakenTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1)).then(readEnd(2, 1))
      .then(confirm(2, NOW)).then(offered(2, 1, "譲渡の相手B")).then(confirm(1, OFFER_BY_PEOPLE)).expect(not(onlyByOffer))
  run soldBeforeStartTest = init.then(readBuy(1, "購入者A", 1)).then(start).then(confirm(1, IGNORE_RECEIVED)).expect(not(refusedWhenNot))
  run offerEndedOnRefusalTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(bought(1, "譲渡の相手B", 2)).then(offered(1, 1, "譲渡の相手B"))
      .then(readAccept(1, 1)).then(confirm(1, { ...NOW, endOnRefuse: true })).expect(not(offerKeptOnRefusal))
  run offeredToTwoTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(readOffer(1, 1, "譲渡の相手B")).then(readOffer(2, 1, "譲渡の相手C"))
      .then(confirm(1, OFFER_AS_READ)).then(confirm(2, OFFER_AS_READ)).expect(not(oneOfferByHolder))
  // 期間が終わると譲渡の申し出も終わるので、承諾する時に期間を確かめなくても、持ち主は替わらない。
  run stoppedOfferNotTakenTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1)).then(stop)
      .then(confirm(1, LIMIT_AS_READ)).expect(nothingAfterStop and s.holder.get(1) == "購入者A")
  run offeredAfterStopTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(readOffer(1, 1, "譲渡の相手B")).then(stop)
      .then(confirm(1, OFFER_AS_READ)).expect(not(nothingAfterStop))
}
