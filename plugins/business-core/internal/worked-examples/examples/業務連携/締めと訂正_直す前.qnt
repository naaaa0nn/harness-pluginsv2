// 締めと訂正のすれ違い（直す前）。各業務領域の決まりだけを並べ、業務連携の取り決めがまだ無い。
// 状態、金額の単位と符号、捨てたものは「締めと訂正.qnt」と同じである。
//
//   quint run "締めと訂正_直す前.qnt" --invariant=conserved
//     → 違反。締めた後に届いた額を計上が断り、その額がどこにも残らない。
//   quint run "締めと訂正_直す前.qnt" --step=stepWaiting --invariant=conserved
//     → 違反。差額待ちを置いても、古い額の知らせが後から届くと、新しい額を上書きする。
//   quint run "締めと訂正_直す前.qnt" --invariant=closedUnchanged
//     → 違反なし。締めた請求を変えないことだけを見ていると、上の二つに気づけない。
module before {
  type Notice = { rev: int, amount: int }
  pure val AMOUNTS: Set[int] = 0.to(2)
  pure val LAST_REV: int = 3

  var fareAmount: int
  var fareRev: int
  var notices: Set[Notice]
  var seenRev: int
  var isOpen: bool
  var openLine: int
  var closedSum: int
  var issuedSum: int
  var waiting: int

  action init = all {
    fareAmount' = 0, fareRev' = 0, notices' = Set(), seenRev' = 0,
    isOpen' = true, openLine' = 0, closedSum' = 0, issuedSum' = 0, waiting' = 0,
  }

  action keepFare = all { fareAmount' = fareAmount, fareRev' = fareRev }
  action keepClosed = all { closedSum' = closedSum, issuedSum' = issuedSum }

  action settle = {
    nondet amount = AMOUNTS.oneOf()
    all {
      fareRev < LAST_REV, amount != fareAmount,
      fareAmount' = amount, fareRev' = fareRev + 1,
      notices' = notices.union(Set({ rev: fareRev + 1, amount: amount })),
      seenRev' = seenRev, isOpen' = isOpen, openLine' = openLine, waiting' = waiting, keepClosed,
    }
  }

  // 計上の決まり「締めた請求は書き換えない」に従い、受付中の請求が無ければ断る。
  action receiveOrRefuse = all {
    notices != Set(),
    nondet n = notices.oneOf()
    all {
      notices' = notices.exclude(Set(n)), seenRev' = n.rev,
      openLine' = if (isOpen) n.amount - closedSum else openLine,
      waiting' = waiting, isOpen' = isOpen, keepFare, keepClosed,
    }
  }

  // 差額待ちを足した案。届いた順に受け取り、確定の順番を見ない。
  action receiveInArrivalOrder = all {
    notices != Set(),
    nondet n = notices.oneOf()
    all {
      notices' = notices.exclude(Set(n)), seenRev' = n.rev,
      openLine' = if (isOpen) n.amount - closedSum else 0,
      waiting' = if (isOpen) 0 else n.amount - closedSum,
      isOpen' = isOpen, keepFare, keepClosed,
    }
  }

  action close = all {
    isOpen, isOpen' = false,
    closedSum' = closedSum + openLine, issuedSum' = issuedSum + openLine, openLine' = 0,
    waiting' = waiting, notices' = notices, seenRev' = seenRev, keepFare,
  }

  action openNext = all {
    not(isOpen), isOpen' = true,
    openLine' = waiting, waiting' = 0,
    notices' = notices, seenRev' = seenRev, keepFare, keepClosed,
  }

  action stutter = all {
    notices' = notices, seenRev' = seenRev, isOpen' = isOpen,
    openLine' = openLine, waiting' = waiting, keepFare, keepClosed,
  }

  action step = any { settle, receiveOrRefuse, close, openNext, stutter }
  action stepWaiting = any { settle, receiveInArrivalOrder, close, openNext, stutter }

  val closedUnchanged = closedSum == issuedSum
  val latestOnTheWay = notices.exists(n => n.rev == fareRev)
  val conserved = latestOnTheWay or fareAmount == closedSum + openLine + waiting
}
