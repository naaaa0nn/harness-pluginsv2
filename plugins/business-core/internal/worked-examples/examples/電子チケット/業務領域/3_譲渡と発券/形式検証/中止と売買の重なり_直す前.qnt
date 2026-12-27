// 中止と売買の重なり.qnt で、確定する時に確かめる条件を、一つずつ外す。name が、外した条件の名前である。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、中止と売買の重なり.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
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

  // その処理ができるか。name が挙げる確かめだけを、外す。…AsRead は、読む時には確かめるが、確定する時には確かめ直さない。
  // 締める前の本部は、オフライン入場で使われた券を知らない。
  def allowedIf(w: Work, name: str, committing: bool): bool = {
    val seesCancel = not(committing and or { name == "buyAsRead" and w.op == "buyNew", name == "resaleAsRead" and w.op == "resale", name == "offerAsRead" and w.op == "offer", name == "giveAsRead" and w.op == "give", name == "enterAsRead" and w.op == "enterOnline" })
    if (w.op == "refund") and {
      cancelled, payer.get(w.t) != "", (committing and name == "refundAsRead") or refunds.get(w.t) == [],
      name != "refundBeforeClose" and opened and not(online.contains(w.t)) implies closed,
      name != "refundUsed" and (closed or online.contains(w.t)) implies not(used.contains(w.t)),
      name != "refundPartly" implies not(partly.contains(w.t)),
    }
    else (seesCancel implies not(cancelled)) and (
      if (w.op == "buyNew") payer.get(w.t) == ""
      else if (w.op == "enterOnline") opened and not(closed) and payer.get(w.t) != "" and online.contains(w.t) and not(used.contains(w.t))
      else not(opened) and payer.get(w.t) != "" and (if (w.op == "resale") (seesCancel implies offered.contains(w.t)) else not(offered.contains(w.t))))
  }
  action read(s: int, w: Work, name: str): bool = all { works.get(s) == IDLE, w != IDLE, allowedIf(w, name, false), works' = works.set(s, w), keepDay, keepTickets, keepKinds, lateEntry' = lateEntry }
  action commitIf(s: int, ok: bool, name: str): bool = {
    val w = works.get(s)
    all {
      w != IDLE, works' = works.set(s, IDLE), cancelled' = cancelled, opened' = opened, closed' = closed, keepKinds,
      used' = if (ok and w.op == "enterOnline") used.union(Set(w.t)) else used,
      lateEntry' = (lateEntry or (ok and cancelled and w.op == "enterOnline")),
      payer' = if (ok and w.op == "buyNew") payer.set(w.t, "乙") else if (ok and w.op == "resale") payer.set(w.t, "丙") else payer,
      holder' = if (ok and w.op == "buyNew") holder.set(w.t, "乙") else if (ok and Set("resale", "give").contains(w.op)) holder.set(w.t, "丙") else holder,
      offered' = if (ok and w.op == "offer") offered.union(Set(w.t)) else if (ok and w.op == "resale") offered.exclude(Set(w.t)) else offered,
      refunds' = if (ok and w.op == "refund") refunds.setBy(w.t, l => l.append(if (name == "refundToHolder") holder.get(w.t) else payer.get(w.t))) else refunds,
      lateSale' = (lateSale or (ok and cancelled and not(Set("refund", "enterOnline").contains(w.op)))),
    }
  }
  // 中止を決める。続いていた出品は終わる。開場の前にも、後にも決めうる。
  action cancel(name: str): bool = all {
    not(cancelled), not(closed), cancelled' = true, offered' = if (name == "offersStay") offered else Set(), opened' = opened, closed' = closed, used' = used,
    payer' = payer, holder' = holder, refunds' = refunds, lateSale' = lateSale, works' = works, keepKinds, lateEntry' = lateEntry,
  }
  action open = all { not(cancelled), not(opened), opened' = true, cancelled' = cancelled, closed' = closed, used' = used, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry }
  // 通信できない入口は、中止を知るまで人を入れ続けることがある。
  action enter(k: int): bool = all {
    opened, not(closed), payer.get(k) != "", not(online.contains(k)), used' = used.union(Set(k)), cancelled' = cancelled, opened' = opened, closed' = closed, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry,
  }
  action closeDay = all { opened, not(closed), closed' = true, cancelled' = cancelled, opened' = opened, used' = used, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry }
  action stutter = all { keepDay, keepTickets, works' = works, keepKinds, lateEntry' = lateEntry }

  action plan(name: str): bool = any {
    { nondet s = SLOTS.oneOf() nondet w = WORKS.oneOf() read(s, w, name) },
    { nondet s = SLOTS.oneOf() commitIf(s, allowedIf(works.get(s), name, true), name) },
    { nondet k = TICKETS.oneOf() enter(k) },
    cancel(name), open, closeDay, stutter,
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")                      // 決まりを変えない。どの性質も通る
  action stepBuyAsRead = plan("buyAsRead")                    // 購入が、中止を決めたかを確かめ直さない
  action stepResaleAsRead = plan("resaleAsRead")              // リセールでの購入が、中止と、出品が続いているかを確かめ直さない
  action stepOfferAsRead = plan("offerAsRead")                // リセールへの出品が、中止を決めたかを確かめ直さない
  action stepGiveAsRead = plan("giveAsRead")                  // 譲渡が、中止を決めたかを確かめ直さない
  action stepEnterAsRead = plan("enterAsRead")                // オンライン入場が、中止を決めたかを確かめ直さない
  action stepOffersStay = plan("offersStay")                  // 中止を決めた時に、続いていた出品を終わらせない
  action stepRefundBeforeClose = plan("refundBeforeClose")    // 返金が、その日を締めるのを待たない
  action stepRefundUsed = plan("refundUsed")                  // 返金が、使われた券かを見ない
  action stepRefundPartly = plan("refundPartly")              // 返金が、中止にならない日の権利が残るかを見ない
  action stepRefundAsRead = plan("refundAsRead")              // 返金が、まだ返していないかを確かめ直さない
  action stepRefundToHolder = plan("refundToHolder")          // 代金を払った人ではなく、いまの持ち主に返す

  val noSaleAfterCancel = not(lateSale)
  val refundToPayer = TICKETS.forall(k => refunds.get(k).indices().forall(i => refunds.get(k)[i] == payer.get(k)))
  val noOnlineEntryAfterCancel = not(lateEntry)
  // 中止にならない日の権利が残る券には、全額を返さない。
  val refundOnlyWhenAllLost = TICKETS.forall(k => refunds.get(k) != [] implies not(partly.contains(k)))
  val refundOnce = TICKETS.forall(k => refunds.get(k).length() <= 1)
  val refundOnlyUnused = TICKETS.forall(k => refunds.get(k) != [] implies not(used.contains(k)))
}
