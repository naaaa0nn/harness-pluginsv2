// 中止の重なりから、条件を一つずつ外す。
module cancel_overlap_before {
  import cancel_overlap.* from "./中止の重なり"

  // 確定する時に、中止済みかを確かめない。
  action stepBuyBlind = stepWith(Set("買う"), false, false, false)
  action stepAcceptBlind = stepWith(Set("受け取る"), false, false, false)
  action stepEnterBlind = stepWith(Set("入る"), false, false, false)
  // 中止を確定する時に、開場前かを確かめ直さない。
  action stepCancelLate = stepWith(Set(), true, false, false)
  // 中止を求めた時に読んだ一覧で、返す額を決める。
  action stepOldList = stepWith(Set(), false, true, false)
  // 今の持ち主へ返す。
  action stepRefundHolder = stepWith(Set(), false, false, true)

  run refundedToHolderTest =
    init.then(bought("購入者A")).then(read({ kind: "受け取る", person: "利用者B", ticket: 1 })).then(confirm(Set()))
      .then(readCancel).then(confirmCancel(false, false, true)).expect(not(refundEqualsPaid))
  run givenAfterCancelTest =
    init.then(bought("購入者A")).then(readCancel).then(confirmCancel(false, false, false))
      .then(read({ kind: "受け取る", person: "利用者B", ticket: 1 })).then(confirm(Set("受け取る")))
      .expect(not(frozenAfterCancel))
  run enteredThenCancelledTest =
    init.then(bought("購入者A")).then(readCancel).then(nextPhase).then(nextPhase)
      .then(read({ kind: "入る", person: "購入者A", ticket: 1 })).then(confirm(Set()))
      .then(confirmCancel(true, false, false)).expect(not(nobodyEntered))
}
