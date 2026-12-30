// 中止の重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module cancel_overlap_before {
  import cancel_overlap.* from "./中止の重なり"

  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催が中止されている
  // 発売を確定する時に、中止済みかを確かめない。
  // 破れる性質：frozenAfterCancel
  action stepReleaseBlind = stepWith({ ...NOW, blind: Set("発売") })
  // チケットの販売と譲渡の業務知識「購入」：開催が中止されていない
  // 開催の中止の業務連携「中止より前に成立した購入と譲渡は残り、中止より後の操作は断る」：プロダクトは、購入や譲渡の承諾の答えを決める時点で開催の中止が成立しているかを確かめる。
  // 購入を確定する時に、中止済みかを確かめない。
  // 破れる性質：refundEqualsPaid、frozenAfterCancel
  action stepBuyBlind = stepWith({ ...NOW, blind: Set("購入") })
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：開催が中止されていない
  // 譲渡の申し出を確定する時に、中止済みかを確かめない。
  // 破れる性質：frozenAfterCancel
  action stepOfferBlind = stepWith({ ...NOW, blind: Set("譲渡の申し出") })
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：開催が中止されていない
  // 開催の中止の業務連携「中止より前に成立した購入と譲渡は残り、中止より後の操作は断る」：プロダクトは、購入や譲渡の承諾の答えを決める時点で開催の中止が成立しているかを確かめる。
  // 譲渡の承諾を確定する時に、中止済みかを確かめない。
  // 破れる性質：frozenAfterCancel
  action stepAcceptBlind = stepWith({ ...NOW, blind: Set("譲渡の承諾") })
  // 入場の業務知識「入場」：主催者が開催を中止していない
  // 入場を確定する時に、中止済みかを確かめない。
  // 破れる性質：nobodyEntered
  action stepEnterBlind = stepWith({ ...NOW, blind: Set("入場") })
  // 開催の中止の業務連携「中止より前に成立した購入と譲渡は残り、中止より後の操作は断る」：プロダクトは、購入や譲渡の承諾の答えを決める時点で開催の中止が成立しているかを確かめる。
  // 中止を依頼しただけで、まだ成立していないのに、ほかの依頼を断る。
  // 破れる性質：acceptedWhenOk
  action stepStopEarly = stepWith({ ...NOW, stopEarly: true })
  // 開催の中止の業務連携「中止の条件」：まだ開場時刻になっていない
  // 中止を確定する時に、開場前かを確かめ直さない。
  // 破れる性質：nobodyEntered、refusedWhenNot
  action stepCancelLate = stepWith({ ...NOW, late: true })
  // 開催の中止の業務連携「連携する事実と識別方法」：一つの開催で中止が成立するのは一度だけである。
  // 中止した開催を、もう一度中止できる。
  // 破れる性質：cancelKept
  action stepCancelTwice = stepWith({ ...NOW, twice: true })
  // 開催の中止の業務連携「中止の条件」：主催者が中止された開催をもう一度中止しようとすると、プロダクトは中止済みと答える。
  // もう中止した開催への、主催者の中止を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, refuseTwice: true })
  // 開催の中止の業務連携「中止の条件」：プロダクトは、すでに記録された中止の時刻と中止の理由を示す。
  // もう中止した開催への中止に、二度目に書かれた理由を示す。
  // 破れる性質：sameAnswer
  action stepShowNew = stepWith({ ...NOW, showNew: true })
  // 開催の中止の業務連携「出来事と業務への影響」：回答待ちの譲渡の申し出は終わる。
  // 中止しても、回答待ちの譲渡の申し出を終わらせない。
  // 破れる性質：offersEndAtCancel
  action stepKeepOffers = stepWith({ ...NOW, keepOffers: true })
  // 開催の中止の業務連携「中止の条件」：中止を申し出たのが、その開催の主催者である
  // 主催者でない人の依頼で、中止できる。
  // 破れる性質：refusedWhenNot
  action stepCancelAnyone = stepWith({ ...NOW, anyone: true })
  // 開催の中止の業務連携「中止の条件」：中止の理由が書かれている
  // 理由の無い依頼で、中止できる。
  // 破れる性質：refusedWhenNot
  action stepCancelNoReason = stepWith({ ...NOW, noReason: true })
  // 開催の中止の業務連携「返金の相手と額」：開催の中止が成立すると、プロダクトは、それまでに売れたチケット一枚ごとに、購入者へ払った額の全額を返すと決める。
  // 中止を依頼した時に読んだ一覧で、返金額を決める。
  // 破れる性質：refundEqualsPaid
  action stepOldList = stepWith({ ...NOW, oldList: true })
  // 開催の中止の業務連携「返金の相手と額」：チケットを譲渡した後も、返金先は購入者である。
  // 持ち主へ返す。
  // 破れる性質：refundEqualsPaid
  action stepRefundHolder = stepWith({ ...NOW, toHolder: true })

  // 開催の中止の業務連携「返金の相手と額」：同じ開催のチケットを複数枚購入した人には、各チケットに払った額の合計を返す。
  // どのチケットも1,000円として返す。
  // 破れる性質：refundEqualsPaid
  action stepRefundFlat = stepWith({ ...NOW, flat: true })

  run refundedToHolderTest =
    init.then(bought("購入者A", "チケット種別A")).then(done("譲渡の申し出", "譲渡の相手B", 1)).then(done("譲渡の承諾", "譲渡の相手B", 1))
      .then(readCancel(true, "荒天")).then(confirmCancel({ ...NOW, toHolder: true })).expect(not(refundEqualsPaid))
  run enteredThenCancelledTest =
    init.then(bought("購入者A", "チケット種別A")).then(readCancel(true, "荒天")).then(nextPhase).then(nextPhase)
      .then(done("入場", "購入者A", 1)).then(confirmCancel({ ...NOW, late: true })).expect(not(nobodyEntered))
  // 同じ時期に、もう一度中止が成立する。
  run cancelledAgainTest =
    init.then(cancelFor("荒天")).then(readCancel(true, "会場の都合")).then(confirmCancel({ ...NOW, twice: true })).expect(not(cancelKept))
}
