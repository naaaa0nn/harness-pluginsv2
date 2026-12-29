// 入口の重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module gate_overlap_before {
  import gate_overlap.* from "./入口の重なり"

  // 入場の永続化「操作の競合」：同じエリアの入口と出口で読み取りが重なっても、先に残した記録を見てから、後の答えを決める。
  // 入場が成立する時に、だれかが中にいるかと、開場しているかを確かめ直さない。
  // 破れる性質：oneInside、refusedWhenNot、acceptedWhenOk
  action stepAsRead = stepWith({ ...NOW, asRead: true })
  // 入場の業務知識「エリア」：ほかのエリアの入場の記録と退場の記録は、そのエリアへの入場の判断に影響しない。
  // エリアを分けず、チケットだけで、だれかが中にいるかを見る。
  // 破れる性質：acceptedWhenOk
  action stepByTicket = stepWith({ ...NOW, byTicket: true })
  // 入場の業務知識「退場を記録しないエリアでは、一枚のチケットで一度しか入場できない」：プロダクトには、どちらなのかを見分ける手がかりがないので、二度目の入場をいつも断る。
  // 退場を記録しないエリアで、前の人はもう出たとみなして入場させる。
  // 破れる性質：oneInside
  action stepGuess = stepWith({ ...NOW, guess: true })
  // 入場の業務知識「入場」：示されたのが、持ち主のチケットである。譲渡前のチケットは使えない
  // 譲渡前のチケットでも入場できる。
  // 破れる性質：refusedWhenNot
  action stepAnyShown = stepWith({ ...NOW, anyShown: true })
  // 入場の業務知識「入場」：そのチケット種別で、このエリアに入場できる
  // チケット種別に含まれないエリアにも入場できる。
  // 破れる性質：refusedWhenNot
  action stepAnyArea = stepWith({ ...NOW, anyArea: true })
  // 入場の業務知識「入場」：主催者が開催を中止していない
  // 中止された開催にも入場できる。
  // 破れる性質：refusedWhenNot
  action stepAfterCancel = stepWith({ ...NOW, afterCancel: true })
  // 入場の業務知識「退場の記録」：プロダクトが退場を記録するのは、退場を記録すると主催者が決めたエリアで、そのチケットが「中にいる」になっているときだけである。
  // 退場を記録しないエリアでも、退場を記録する。
  // 破れる性質：leaveRefusedWhenNone
  action stepLeaveAnywhere = stepWith({ ...NOW, leaveAnywhere: true })
  // 入場の業務知識「退場の記録」：まだ入場していない人や、もう外へ出た人には、記録する退場がない。
  // 「中にいる」になっていないチケットでも、退場を記録する。
  // 破れる性質：leaveRefusedWhenNone
  action stepLeaveUnentered = stepWith({ ...NOW, leaveUnentered: true })
  // 入場の業務知識「退場の記録」：入場と違って、プロダクトは、退場のときに時刻と持ち主を確かめない。
  // 入場の業務知識「閉場」：退場を記録するエリアでは、閉場後も出口の係が退場を記録すると、そのチケットは「外にいる」になる。
  // 閉場した後は、退場を記録しない。
  // 破れる性質：leaveRecorded
  action stepLeaveOnlyOpen = stepWith({ ...NOW, leaveOnlyOpen: true })
  // 入場の業務知識「係の責任範囲」：出口の係は、実際に外へ出る人のチケットだけを読み取る。
  // 出口の係が、外へ出ない人のチケットを読み取る。
  // 破れる性質：oneInside
  action leaveWithoutGoing(t: int, a: str): bool = all {
    recordsLeaving(a), s.record.get((t, a)) == "中にいる", s' = { ...s, record: s.record.set((t, a), "外にいる"), faults: Set() },
  }
  action stepStaffMisread = {
    nondet t = TICKETS.oneOf()
    any { leaveWithoutGoing(t, "会場"), step }
  }

  run enteredTwiceTest =
    begin.then(nextPhase).then(read("入口A", 1, "エリアA", true)).then(read("入口B", 1, "エリアA", true))
      .then(confirm("入口A", { ...NOW, asRead: true })).then(confirm("入口B", { ...NOW, asRead: true }))
      .expect(not(oneInside))
  run enteredAfterCloseTest =
    begin.then(nextPhase).then(read("入口A", 1, "会場", true)).then(nextPhase).then(confirm("入口A", { ...NOW, asRead: true }))
      .expect(not(refusedWhenNot))
  run refusedThoughLeftTest =
    begin.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(read("入口B", 1, "会場", true))
      .then(confirmLeave(NOW)).then(confirm("入口B", { ...NOW, asRead: true })).expect(not(acceptedWhenOk))
}
