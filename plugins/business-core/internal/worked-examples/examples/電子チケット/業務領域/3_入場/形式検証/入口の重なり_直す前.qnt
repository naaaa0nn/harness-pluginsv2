// 入口の重なりから、条件を一つずつ外す。
module gate_overlap_before {
  import gate_overlap.* from "./入口の重なり"

  // 入場が成立する時に、だれかが中にいるかと、開場しているかを確かめ直さない。
  // 破れる性質：oneInside、enteredInTime、acceptedWhenOk
  action stepAsRead = stepWith({ ...NOW, asRead: true })
  // エリアを分けず、チケットだけで、だれかが中にいるかを見る。
  // 破れる性質：acceptedWhenOk
  action stepByTicket = stepWith({ ...NOW, byTicket: true })
  // 退場を記録しないエリアで、前の人はもう出たとみなして入場させる。
  // 破れる性質：oneInside
  action stepGuess = stepWith({ ...NOW, guess: true })
  // 譲渡前のチケットか、チケット種別に含まれないエリアでも入場できる。
  // 破れる性質：enteredRightly
  action stepAnyShown = stepWith({ ...NOW, anyShown: true })
  action stepAnyArea = stepWith({ ...NOW, anyArea: true })
  // 退場を記録しないエリアでも、退場を記録する。
  // 破れる性質：noLeaveWhereNotRecorded
  action stepLeaveAnywhere = stepWith({ ...NOW, leaveAnywhere: true })
  // 閉場した後は、退場を記録しない。
  // 破れる性質：leaveRecorded
  action stepLeaveOnlyOpen = stepWith({ ...NOW, leaveOnlyOpen: true })
  // 出口の係が、外へ出ない人のチケットを読み取る（P3 が成り立たない）。
  // 破れる性質：oneInside
  action leaveWithoutGoing(t: int, a: str): bool = all {
    recordsLeaving(a), s.record.get((t, a)) == "中", s' = { ...s, record: s.record.set((t, a), "外") },
  }
  action stepStaffMisread = {
    nondet t = TICKETS.oneOf()
    any { leaveWithoutGoing(t, "会場"), step }
  }

  run enteredTwiceTest =
    init.then(nextPhase).then(read("入口A", 1, "エリアA", true)).then(read("入口B", 1, "エリアA", true))
      .then(confirm("入口A", { ...NOW, asRead: true })).then(confirm("入口B", { ...NOW, asRead: true }))
      .expect(not(oneInside))
  run enteredAfterCloseTest =
    init.then(nextPhase).then(read("入口A", 1, "会場", true)).then(nextPhase).then(confirm("入口A", { ...NOW, asRead: true }))
      .expect(not(enteredInTime))
  run refusedThoughLeftTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(read("入口B", 1, "会場", true))
      .then(confirmLeave(NOW)).then(confirm("入口B", { ...NOW, asRead: true })).expect(not(acceptedWhenOk))
}
