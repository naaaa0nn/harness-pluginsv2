// 中止の決定が、購入、譲渡、返金と重なっても、使えない券を売らず、使われていない券の代金を、払った人へ一度だけ返すか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「中止と売買の重なり.qnt」と同じである。確かめることを一つだけ外した六つの案を並べる。
//
//   quint verify "中止と売買の重なり_直す前.qnt" --backend=tlc --step=stepBuyAsRead --invariants noSaleAfterCancel
//     → 違反。購入が、中止を決めたかを読んだまま確定すると、使えない券を売る（BDD-TICKET-PURCHASE-014）。
//   quint verify "中止と売買の重なり_直す前.qnt" --backend=tlc --step=stepResaleAsRead --invariants refundToPayer
//     → 違反。リセールが、中止を決めたかを読んだまま確定すると、前の人に返した後で代金を払った人が替わる（BDD-TICKET-ISSUING-035）。
//   quint verify "中止と売買の重なり_直す前.qnt" --backend=tlc --step=stepRefundBeforeClose --invariants refundOnlyUnused
//     → 違反。その日を締めるのを待たずに返すと、通信できない入口で使われた券にも、全額を返す（BDD-TICKET-ISSUING-034）。
//   quint verify "中止と売買の重なり_直す前.qnt" --backend=tlc --step=stepRefundAsRead --invariants refundOnce
//     → 違反。まだ返していないと読んだまま確定すると、二度返す（BDD-TICKET-ISSUING-031）。
//   quint verify "中止と売買の重なり_直す前.qnt" --backend=tlc --step=stepEnterAsRead --invariants noOnlineEntryAfterCancel
//     → 違反。オンライン入場が、中止を決めたかを読んだまま確定すると、使えなくなった権利で入れる（BDD-ADMISSION-SETTLEMENT-035）。
//   quint verify "中止と売買の重なり_直す前.qnt" --backend=tlc --step=stepEnterAsRead --invariants refundOnlyUnused
//     → 違反。同じ形で、代金を返した券で入れる。
//   quint verify "中止と売買の重なり_直す前.qnt" --backend=tlc --step=stepRefundPartly --invariants refundOnlyWhenAllLost
//     → 違反。一部の日だけの中止で、ほかの日に使える券にも、全額を返す。
module cancel_overlap_before {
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

  // その処理ができるか。seesCancel が偽なら、中止を決めたかを見ない。waits が偽なら、その日を締めるのを待たない。seesRefund が偽なら、もう返したかを見ない。wholeOnly が偽なら、中止にならない日の権利が残るかを見ない。
  // 締める前の本部は、使われた券を知らない。
  def allowedIf(w: Work, seesCancel: bool, waits: bool, seesRefund: bool, wholeOnly: bool): bool =
    if (w.op == "refund") and {
      cancelled, payer.get(w.t) != "", seesRefund implies refunds.get(w.t) == [], waits and opened and not(online.contains(w.t)) implies closed,
      closed or online.contains(w.t) implies not(used.contains(w.t)), wholeOnly implies not(partly.contains(w.t)),
    }
    else (seesCancel implies not(cancelled)) and (
      if (w.op == "buyNew") payer.get(w.t) == ""
      else if (w.op == "enterOnline") opened and not(closed) and payer.get(w.t) != "" and online.contains(w.t) and not(used.contains(w.t))
      else not(opened) and payer.get(w.t) != "" and (if (w.op == "resale") (seesCancel implies offered.contains(w.t)) else not(offered.contains(w.t))))
  action read(s: int, w: Work, waits: bool, wholeOnly: bool): bool = all { works.get(s) == IDLE, w != IDLE, allowedIf(w, true, waits, true, wholeOnly), works' = works.set(s, w), keepDay, keepTickets, keepKinds, lateEntry' = lateEntry }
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

  // 案の名前ごとに、外す確かめを決める。
  action plan(name: str): bool = {
    nondet s = SLOTS.oneOf()
    nondet w = WORKS.oneOf()
    nondet k = TICKETS.oneOf()
    val now = works.get(s)
    val waits = name != "beforeClose"
    val wholeOnly = name != "partly"
    any {
      read(s, w, waits, wholeOnly),
      commitIf(s, allowedIf(now, not(name == now.op), waits, name != "refundAsRead", wholeOnly)),
      cancel, open, enter(k), closeDay, stutter,
    }
  }
  action step = stepBuyAsRead
  // 案1：購入だけが、中止を決めたかを、読んだままにする。
  action stepBuyAsRead = plan("buyNew")
  // 案2：リセールでの購入だけが、中止を決めたかと、出品が続いているかを、読んだままにする。
  action stepResaleAsRead = plan("resale")
  // 案3：返金が、その日を締めるのを待たない。
  action stepRefundBeforeClose = plan("beforeClose")
  // 案4：返金が、まだ返していないかを、読んだままにする。
  action stepRefundAsRead = plan("refundAsRead")
  // 案5：オンライン入場だけが、中止を決めたかを、読んだままにする。
  action stepEnterAsRead = plan("enterOnline")
  // 案6：返金が、中止にならない日の権利が残る券かを、見ない。
  action stepRefundPartly = plan("partly")

  val noSaleAfterCancel = not(lateSale)
  val refundToPayer = TICKETS.forall(k => refunds.get(k).indices().forall(i => refunds.get(k)[i] == payer.get(k)))
  val noOnlineEntryAfterCancel = not(lateEntry)
  // 中止にならない日の権利が残る券には、全額を返さない。
  val refundOnlyWhenAllLost = TICKETS.forall(k => refunds.get(k) != [] implies not(partly.contains(k)))
  val refundOnce = TICKETS.forall(k => refunds.get(k).length() <= 1)
  val refundOnlyUnused = TICKETS.forall(k => refunds.get(k) != [] implies not(used.contains(k)))
}
