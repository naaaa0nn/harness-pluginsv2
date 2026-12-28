// 入口の重なりから、条件を一つずつ外す。
module gate_overlap_before {
  import gate_overlap.* from "./入口の重なり"

  pure val AS_READ = { ...NOW, asRead: true }
  pure val BY_TICKET = { ...NOW, byTicket: true }
  pure val GUESS = { ...NOW, guess: true }
  pure val LEAVE_ONLY_OPEN = { ...NOW, leaveOnlyOpen: true }

  // 入場が成立する時に、だれかが中にいるかと閉場したかを確かめ直さない。
  action stepAsRead = stepWith(AS_READ)
  // エリアを分けず、チケットだけで、だれかが中にいるかを見る。
  action stepByTicket = stepWith(BY_TICKET)
  // 退場を記録しないエリアで、前の人はもう出たとみなして入れる。
  action stepGuess = stepWith(GUESS)
  // 閉場した後は、退場を記録しない。
  action stepLeaveOnlyOpen = stepWith(LEAVE_ONLY_OPEN)

  run enteredTwiceTest =
    init.then(read("入口A", 1, "エリアA")).then(read("入口B", 1, "エリアA"))
      .then(confirm("入口A", AS_READ)).then(confirm("入口B", AS_READ)).expect(not(oneInside))
  run enteredAfterCloseTest =
    init.then(read("入口A", 1, "会場")).then(close).then(confirm("入口A", AS_READ))
      .expect(not(noEntryAfterClose))
  run refusedAtAreaTest =
    init.then(read("入口A", 1, "会場")).then(confirm("入口A", BY_TICKET))
      .then(read("入口A", 1, "エリアA")).then(confirm("入口A", BY_TICKET))
      .expect(not(firstEntryAccepted))
  run borrowedTest =
    init.then(entered("入口A", 1, "エリアA")).then(read("入口B", 1, "エリアA"))
      .then(confirm("入口B", GUESS)).expect(not(oneInside))
  run leaveRefusedTest =
    init.then(entered("入口A", 1, "会場")).then(close).then(readLeave(1, "会場"))
      .then(confirmLeave(LEAVE_ONLY_OPEN)).expect(not(leaveRecorded))
}
