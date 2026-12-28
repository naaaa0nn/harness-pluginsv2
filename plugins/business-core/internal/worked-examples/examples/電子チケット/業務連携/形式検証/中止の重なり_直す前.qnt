// 中止の重なりから、条件を一つずつ外す。
module cancel_overlap_before {
  import cancel_overlap.* from "./中止の重なり"

  // 確定する時に、中止済みかを確かめない。
  // 破れる性質：購入は refundEqualsPaid、入場は nobodyEntered、ほかは frozenAfterCancel
  action stepReleaseBlind = stepWith({ ...NOW, blind: Set("発売する") })
  action stepBuyBlind = stepWith({ ...NOW, blind: Set("買う") })
  action stepOfferBlind = stepWith({ ...NOW, blind: Set("申し出る") })
  action stepAcceptBlind = stepWith({ ...NOW, blind: Set("受け取る") })
  action stepEnterBlind = stepWith({ ...NOW, blind: Set("入る") })
  // 中止を依頼しただけで、まだ成立していないのに、ほかの依頼を断る。
  // 破れる性質：acceptedWhenOk
  action stepStopEarly = stepWith({ ...NOW, stopEarly: true })
  // 中止を確定する時に、開場前かを確かめ直さない。
  // 破れる性質：nobodyEntered、cancelledRightly
  action stepCancelLate = stepWith({ ...NOW, late: true })
  // 中止した開催を、もう一度中止できる。
  // 破れる性質：cancelKept
  action stepCancelTwice = stepWith({ ...NOW, twice: true })
  // もう中止した開催への、主催者の中止を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, refuseTwice: true })
  // 主催者でない人か、理由の無い依頼で、中止できる。
  // 破れる性質：cancelledRightly
  action stepCancelAnyone = stepWith({ ...NOW, anyone: true })
  action stepCancelNoReason = stepWith({ ...NOW, noReason: true })
  // 中止を依頼した時に読んだ一覧で、返金額を決める。
  // 破れる性質：refundEqualsPaid
  action stepOldList = stepWith({ ...NOW, oldList: true })
  // 持ち主へ返す。
  // 破れる性質：refundEqualsPaid
  action stepRefundHolder = stepWith({ ...NOW, toHolder: true })

  run refundedToHolderTest =
    init.then(done("買う", "購入者A", 0)).then(done("申し出る", "利用者B", 1)).then(done("受け取る", "利用者B", 1))
      .then(readCancel(true, true)).then(confirmCancel({ ...NOW, toHolder: true })).expect(not(refundEqualsPaid))
  run enteredThenCancelledTest =
    init.then(done("買う", "購入者A", 0)).then(readCancel(true, true)).then(nextPhase).then(nextPhase)
      .then(done("入る", "購入者A", 1)).then(confirmCancel({ ...NOW, late: true })).expect(not(nobodyEntered))
}
