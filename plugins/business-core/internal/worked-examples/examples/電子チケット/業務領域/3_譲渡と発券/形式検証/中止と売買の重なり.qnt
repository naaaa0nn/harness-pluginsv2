// 中止の決定が、購入、譲渡、返金と重なっても、使えない券を売らず、使われていない券の代金を、払った人へ一度だけ返すか（直した後）。
// 確かめる決まりと、性質の名前：
//   有効期間、BDD-TICKET-ISSUING-035（永続化「中止を決めていないこと」）             noSaleAfterCancel、refundToPayer
//   チケットの購入 BDD-TICKET-PURCHASE-014（永続化「中止を決めていないこと」）         noSaleAfterCancel
//   中止の代金を返す、BDD-TICKET-ISSUING-034（業務知識。その日を締めてから返す）       refundOnlyUnused
//   入場の精算 BDD-ADMISSION-SETTLEMENT-035（永続化「その日の中止を決めていないこと」）   noOnlineEntryAfterCancel
//   一部の権利だけの中止では、額が決まるまで返さない（業務知識）                       refundOnlyWhenAllLost
//   BDD-TICKET-ISSUING-031（永続化「中止の代金を、まだ返していないこと」）             refundOnce
//   中止になった時に返す額（業務知識。相手は代金を払った人）                           refundToPayer
//   中止の代金を返す（業務知識。どの券にも返し漏れない）                               everyoneRefunded
//
// どの処理も、読んで判定する一歩と、確定する一歩に分けた。間に、中止の決定も、ほかの処理も確定できる。
// 捨てたもの：額、一人の上限、定員、譲渡の申し出の段、発券、取り上げ。券は2枚で、それぞれ、オンライン入場だけの券かどうかと、中止にならない日の権利も持つかどうかを、すべての組み合わせで試す。人は三人、中止は一日の一度だけである。
//
//   quint verify "中止と売買の重なり.qnt" --backend=tlc --invariants noSaleAfterCancel noOnlineEntryAfterCancel refundToPayer refundOnce refundOnlyUnused refundOnlyWhenAllLost → 違反なし
//   quint verify "中止と売買の重なり.qnt" --backend=tlc --temporal everyoneRefunded → 違反なし
//   quint verify "中止と売買の重なり.qnt" --backend=tlc --temporal refundedWithoutClosing → 違反。その日をいつか締めるという前提を外すと、返すかが決まらない券が残り続ける
//   quint test "中止と売買の重なり.qnt" → 前件に届く例
module cancel_overlap {
  type Work = { op: str, t: int }                    // op は "none"、"buyNew"（新しく買う）、"resale"（リセールで買う）、"offer"（リセールに出す）、"give"（譲渡が成立する）、"refund"（代金を返す）、"enterOnline"（オンライン入場で入れる）
  pure val TICKETS: Set[int] = Set(1, 2)            // 1 は、客甲が買った券。2 は、まだ売れていない券
  pure val SLOTS: Set[int] = Set(1, 2)              // 重なる二つの処理
  pure val IDLE: Work = { op: "none", t: 0 }
  pure val WORKS: Set[Work] = tuples(Set("buyNew", "resale", "offer", "give", "refund", "enterOnline"), TICKETS).map(((o, k)) => { op: o, t: k })

  var online: Set[int]           // オンライン入場の権利だけの券。残りは、オフライン入場の券。途中で変わらない
  var partly: Set[int]           // 中止にならない日の権利も入っている券。途中で変わらない
  var cancelled: bool            // 中止を決めた
  var opened: bool               // 開場した。もう譲れない
  var closed: bool               // その日を締めた。入場の記録がそろい、使われたかが分かる
  var payer: int -> str          // 代金を払った人。"" は、まだ売れていない
  var holder: int -> str         // 持ち主
  var offered: Set[int]          // リセールに出している券
  var used: Set[int]             // 入場に使われた券。通信できない入口では、締めるまで本部に分からない
  var refunds: int -> List[str]  // 券ごとの、代金を返した相手
  var works: int -> Work         // 読んで「できる」と判定し、まだ確定していない処理
  var lateEntry: bool            // 中止を決めた後に、オンライン入場で入れた（検査のためだけに持つ）
  var lateSale: bool             // 中止を決めた後に、券が売れたか、出されたか、譲られた（検査のためだけに持つ）

  // どの券がオンライン入場だけか、別の日の権利も持つかを、すべての組み合わせで試す。
  action init = {
    nondet o = TICKETS.powerset().oneOf()
    nondet m = TICKETS.powerset().oneOf()
    initWith(o, m)
  }
  action initWith(o: Set[int], m: Set[int]): bool = all {
    online' = o, partly' = m, lateEntry' = false,
    cancelled' = false, opened' = false, closed' = false, payer' = Map(1 -> "甲", 2 -> ""), holder' = Map(1 -> "甲", 2 -> ""), offered' = Set(),
    used' = Set(), refunds' = TICKETS.mapBy(_ => []), works' = SLOTS.mapBy(_ => IDLE), lateSale' = false,
  }
  action keepDay = all { cancelled' = cancelled, opened' = opened, closed' = closed, used' = used }
  action keepTickets = all { payer' = payer, holder' = holder, offered' = offered, refunds' = refunds, lateSale' = lateSale }
  action keepKinds = all { online' = online, partly' = partly }

  // その処理ができるか。読む時と、確定する時の両方で確かめる。
  def allowed(w: Work): bool =
    if (w.op == "refund") cancelled and payer.get(w.t) != "" and refunds.get(w.t) == [] and not(partly.contains(w.t))
      and (opened and not(online.contains(w.t)) implies closed) and not(used.contains(w.t))
    else not(cancelled) and (
      if (w.op == "buyNew") payer.get(w.t) == ""
      else if (w.op == "enterOnline") opened and not(closed) and payer.get(w.t) != "" and online.contains(w.t) and not(used.contains(w.t))
      else not(opened) and payer.get(w.t) != "" and (if (w.op == "resale") offered.contains(w.t) else not(offered.contains(w.t))))
  action read(s: int, w: Work): bool = all { works.get(s) == IDLE, w != IDLE, allowed(w), works' = works.set(s, w), keepDay, keepTickets, keepKinds, lateEntry' = lateEntry }
  action commitIf(s: int, ok: bool): bool = {
    val w = works.get(s)
    all {
      w != IDLE, works' = works.set(s, IDLE), cancelled' = cancelled, opened' = opened, closed' = closed, keepKinds,
      used' = if (ok and w.op == "enterOnline") used.union(Set(w.t)) else used,
      lateEntry' = (lateEntry or (ok and cancelled and w.op == "enterOnline")),
      payer' = if (ok and w.op == "buyNew") payer.set(w.t, "乙") else if (ok and w.op == "resale") payer.set(w.t, "丙") else payer,
      holder' = if (ok and w.op == "buyNew") holder.set(w.t, "乙") else if (ok and Set("resale", "give").contains(w.op)) holder.set(w.t, "丙") else holder,
      offered' = if (ok and w.op == "offer") offered.union(Set(w.t)) else if (ok and w.op == "resale") offered.exclude(Set(w.t)) else offered,
      refunds' = if (ok and w.op == "refund") refunds.setBy(w.t, l => l.append(payer.get(w.t))) else refunds,
      lateSale' = (lateSale or (ok and cancelled and not(Set("refund", "enterOnline").contains(w.op)))),
    }
  }
  // 確定の時点の値で判定し直す。
  action commit(s: int): bool = commitIf(s, allowed(works.get(s)))
  // 中止を決める。続いていた出品は終わる。開場の前にも、後にも決めうる。
  action cancel = all {
    not(cancelled), not(closed), cancelled' = true, offered' = Set(), opened' = opened, closed' = closed, used' = used,
    payer' = payer, holder' = holder, refunds' = refunds, lateSale' = lateSale, works' = works, keepKinds, lateEntry' = lateEntry,
  }
  action open = all { not(cancelled), not(opened), opened' = true, cancelled' = cancelled, closed' = closed, used' = used, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry }
  // 通信できない入口は、中止を知るまで人を入れ続けることがある。
  action enter(k: int): bool = all {
    opened, not(closed), payer.get(k) != "", not(online.contains(k)), used' = used.union(Set(k)), cancelled' = cancelled, opened' = opened, closed' = closed, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry,
  }
  action closeDay = all { opened, not(closed), closed' = true, cancelled' = cancelled, opened' = opened, used' = used, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry }
  action stutter = all { keepDay, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry }

  // 返金の処理は、まだ返していない券を、一枚ずつ返し終えるまで動く。
  action refundNow = {
    val left = TICKETS.filter(k => allowed({ op: "refund", t: k }))
    all {
      left != Set(), nondet k = left.oneOf()
      all { refunds' = refunds.setBy(k, l => l.append(payer.get(k))), keepDay, payer' = payer, holder' = holder, offered' = offered, lateSale' = lateSale, works' = works, keepKinds, lateEntry' = lateEntry },
    }
  }
  action step = any {
    { nondet s = SLOTS.oneOf() nondet w = WORKS.oneOf() read(s, w) },
    { nondet s = SLOTS.oneOf() commit(s) },
    { nondet k = TICKETS.oneOf() enter(k) },
    cancel, open, closeDay, refundNow, stutter,
  }

  val noSaleAfterCancel = not(lateSale)
  val refundToPayer = TICKETS.forall(k => refunds.get(k).indices().forall(i => refunds.get(k)[i] == payer.get(k)))
  val noOnlineEntryAfterCancel = not(lateEntry)
  // 中止にならない日の権利が残る券には、全額を返さない。
  val refundOnlyWhenAllLost = TICKETS.forall(k => refunds.get(k) != [] implies not(partly.contains(k)))
  val refundOnce = TICKETS.forall(k => refunds.get(k).length() <= 1)
  val refundOnlyUnused = TICKETS.forall(k => refunds.get(k) != [] implies not(used.contains(k)))

  // 返し終える。前提は二つである。開場した日はいつか締め、返金の処理はいつか動く。
  def allRefunded = TICKETS.forall(k => payer.get(k) != "" and not(used.contains(k)) and not(partly.contains(k)) implies refunds.get(k) != [])
  temporal refundRuns = weakFair(refundNow, refunds)
  temporal everyoneRefunded = (refundRuns and weakFair(closeDay, closed)) implies always(cancelled implies eventually(allRefunded))
  temporal refundedWithoutClosing = refundRuns implies always(cancelled implies eventually(allRefunded))

  // 前件に届く例
  action does(o: str, k: int): bool = read(1, { op: o, t: k })
  // 開場の前の中止では、譲った券でも、代金を払った人にすぐ返す（BDD-TICKET-ISSUING-028）。
  run cancelBeforeOpenTest =
    initWith(Set(), Set()).then(does("give", 1)).then(commit(1)).then(cancel).then(does("refund", 1)).then(commit(1)).expect(holder.get(1) == "丙" and refunds.get(1) == ["甲"])
  // BDD-TICKET-ISSUING-035：リセールで買えると読んだ後に、中止が決まる。
  run cancelBeforeResaleTest =
    initWith(Set(), Set()).then(does("offer", 1)).then(commit(1)).then(does("resale", 1)).then(cancel).then(commit(1)).expect(payer.get(1) == "甲" and holder.get(1) == "甲")
  // BDD-TICKET-PURCHASE-014：買えると読んだ後に、中止が決まる。
  run cancelBeforeBuyTest = initWith(Set(), Set()).then(does("buyNew", 2)).then(cancel).then(commit(1)).expect(payer.get(2) == "")
  // 買った直後に中止が決まれば、その券も返す。
  run buyThenCancelTest = initWith(Set(), Set()).then(does("buyNew", 2)).then(commit(1)).then(cancel).then(does("refund", 2)).then(commit(1)).expect(refunds.get(2) == ["乙"])
  // BDD-TICKET-ISSUING-034：開場した後の中止では、締めるまで返さない。
  run cancelAfterOpenTest = initWith(Set(), Set()).then(open).then(cancel).then(does("refund", 1)).fail()
  run refundAfterCloseTest = initWith(Set(), Set()).then(open).then(cancel).then(closeDay).then(does("refund", 1)).then(commit(1)).expect(refunds.get(1) == ["甲"])
  // 使われた券には、締めた後も、この決まりでは返さない。
  // BDD-ADMISSION-SETTLEMENT-035：オンライン入場で入れると読んだ後に、中止が決まる。入れず、締めるのを待たずに返す。
  run cancelBeforeEntryTest =
    initWith(Set(1), Set()).then(open).then(does("enterOnline", 1)).then(cancel).then(commit(1)).expect(used == Set())
      .then(does("refund", 1)).then(commit(1)).expect(refunds.get(1) == ["甲"] and not(closed))
  // 逆に、入場が先に確定すれば、使われた券になり、この決まりでは返さない。
  run entryBeforeCancelTest =
    initWith(Set(1), Set()).then(open).then(does("enterOnline", 1)).then(commit(1)).then(cancel).expect(used == Set(1)).then(does("refund", 1)).fail()
  // 中止を知らない入口が入れた券は、使われた券である。
  run offlineEntryAfterCancelTest = initWith(Set(), Set()).then(open).then(cancel).then(enter(1)).then(closeDay).then(does("refund", 1)).fail()
  // 一部の日だけの中止では、全額は返さず、券は売れない。
  run partlyCancelledTest = initWith(Set(), Set(1, 2)).then(cancel).then(does("refund", 1)).fail()
  run partlyNotSoldTest = initWith(Set(), Set(1, 2)).then(does("buyNew", 2)).then(cancel).then(commit(1)).expect(payer.get(2) == "")
  run usedNotRefundedTest = initWith(Set(), Set()).then(open).then(enter(1)).then(cancel).then(closeDay).then(does("refund", 1)).fail()
  // BDD-TICKET-ISSUING-031：同じ券の返金が、二つ重なる。
  run refundTwiceTest =
    initWith(Set(), Set()).then(cancel).then(does("refund", 1)).then(read(2, { op: "refund", t: 1 })).then(commit(1)).then(commit(2)).expect(refunds.get(1) == ["甲"])
}
