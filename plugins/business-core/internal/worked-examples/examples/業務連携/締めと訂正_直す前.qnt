// 締めと訂正のすれ違い（直す前）。各業務領域の決まりだけを並べ、業務連携の取り決めがまだ無い。
// 状態、金額の単位と符号、捨てたものは「締めと訂正.qnt」と同じである。
//
//   quint run "締めと訂正_直す前.qnt" --invariant=conserved
//     → 違反。月分が締まった後に届いた額を計上が断り、その額がどの請求にも立たない。
//   quint run "締めと訂正_直す前.qnt" --step=stepArrivalOrder --invariant=conserved
//     → 違反。断らずに差額を立てても、古い額の知らせが後から届くと、新しい額を上書きする。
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
  var own: str
  var prevOpen: bool
  var place: str
  var line: int
  var closedSum: int
  var issuedSum: int

  action init = all {
    fareAmount' = 0, fareRev' = 0, notices' = Set(), seenRev' = 0,
    own' = "cur", prevOpen' = false, place' = "none", line' = 0, closedSum' = 0, issuedSum' = 0,
  }

  action keepFare = all { fareAmount' = fareAmount, fareRev' = fareRev }
  action keepMonths = all { own' = own, prevOpen' = prevOpen }
  action keepClosed = all { closedSum' = closedSum, issuedSum' = issuedSum }

  action settle = {
    nondet amount = AMOUNTS.oneOf()
    all {
      fareRev < LAST_REV, amount != fareAmount,
      fareAmount' = amount, fareRev' = fareRev + 1,
      notices' = notices.union(Set({ rev: fareRev + 1, amount: amount })),
      seenRev' = seenRev, place' = place, line' = line, keepMonths, keepClosed,
    }
  }

  // 計上の決まり「締めた請求は書き換えない」に従い、その額の月分が締まっていれば断る。
  // 確定の順番は見る。だから、ここで消える額は、断ったことだけが原因である。
  action receiveOrRefuse = all {
    notices != Set(),
    nondet n = notices.oneOf()
    all {
      notices' = notices.exclude(Set(n)),
      seenRev' = if (n.rev > seenRev) n.rev else seenRev,
      place' = if (own == "closed" or n.rev <= seenRev) place else own,
      line' = if (own == "closed" or n.rev <= seenRev) line else n.amount,
      keepFare, keepMonths, keepClosed,
    }
  }

  // 断らずに差額を立てる案。届いた順に受け取り、確定の順番を見ない。
  action receiveInArrivalOrder = all {
    notices != Set(),
    nondet n = notices.oneOf()
    all {
      notices' = notices.exclude(Set(n)),
      place' = if (own != "closed") own else if (place != "none") place else "cur",
      line' = n.amount - closedSum, seenRev' = n.rev,
      keepFare, keepMonths, keepClosed,
    }
  }

  action monthEnds = all {
    not(prevOpen), prevOpen' = true,
    own' = if (own == "cur") "prev" else own,
    place' = if (place == "cur") "prev" else place,
    line' = line, notices' = notices, seenRev' = seenRev, keepFare, keepClosed,
  }

  action close = all {
    prevOpen, prevOpen' = false,
    own' = if (own == "prev") "closed" else own,
    place' = if (place == "prev") "none" else place,
    line' = if (place == "prev") 0 else line,
    closedSum' = if (place == "prev") closedSum + line else closedSum,
    issuedSum' = if (place == "prev") issuedSum + line else issuedSum,
    notices' = notices, seenRev' = seenRev, keepFare,
  }

  action stutter = all { notices' = notices, seenRev' = seenRev, place' = place, line' = line, keepFare, keepMonths, keepClosed }

  action step = any { settle, receiveOrRefuse, monthEnds, close, stutter }
  action stepArrivalOrder = any { settle, receiveInArrivalOrder, monthEnds, close, stutter }

  val closedUnchanged = closedSum == issuedSum
  val latestOnTheWay = notices.exists(n => n.rev == fareRev)
  val conserved = latestOnTheWay or fareAmount == closedSum + line
}
