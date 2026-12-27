// 領収書を出せない支払いの求めと、振込の手配が、別の画面で重なっても、支払いは一件で、金額と返しすぎは食い違わないか。
// 性質と、もとになる決まり：
//   onePayment          RULE-1、RULE-21「支払いは、いつも一件までである」
//   endStays            RULE-21「終わった求めは、もう認めることも、認めないと決めることもできない」
//   receiptEndsRequest  RULE-21「領収書を出せば、求めは終わる」。領収書を出したのに、求めが待ち続けない
//   moneyFollows        RULE-2、RULE-21。領収書があればその額、認めていれば認めた額、どちらも無ければ0円が、支払いの金額である
//   answersWhatWasSeen  RULE-6「槙野の答えは、槙野が見た内容のままの時だけ成立する」
//   noOverArrange       RULE-14。記録する手配は、その時に返すべき残りを超えない
//   overIsKept          RULE-18。口座から出たお金のうち、返すべき金額を超えた分が、返しすぎとして残っている
//
// 捨てたもの：日付、カードの明細、返金、私用分、申請から30日の期限、同じ冪等キーでの送り直し、復元。求めは一件、領収書は一枚。
// 前提：領収書は、求めと同じ支払いのものである。支払いになれば、立替は申請され、認められている。
//       「払っていない」になった支払いに、後から領収書か、認め直した記録が来れば、同じ支払いの金額を戻す。
//       どの操作も、相手の操作を知らずに、いつでも始まる。
//
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=step --invariants onePayment endStays receiptEndsRequest moneyFollows answersWhatWasSeen noOverArrange overIsKept → 違反なし。設計のとおり
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepNotReread --invariants onePayment
//     → 違反。ロックを得た後に読み直さないと、認めることと領収書を出すことが、それぞれ支払いを作る。
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepNotReread --invariants endStays
//     → 違反。同じく、終わった求めを認める。
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepNotReread --invariants noOverArrange
//     → 違反。同じく、払っていなかったと決めた後に、前の金額で手配を記録する。
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepNotCompared --invariants answersWhatWasSeen
//     → 違反。槙野が見た内容の番号と比べないと、待っている求めを見て押した「認めない」が、別の画面で認めた答えを取り消す。
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepUnnamed --invariants onePayment → 違反なし。領収書が求めを指さなくても、後から来たほうが確認待ちになり、支払いは増えない
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepUnnamed --invariants receiptEndsRequest
//     → 違反。しかし、領収書を出しても、求めは待ち続ける。
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepTwoSteps --invariants moneyFollows
//     → 違反。REQ-2 を外し、答えを先に確定すると、止まった時に、認めたのに支払いが無いか、払っていなかったのに金額が残る。
//   quint verify "領収書を出せない支払いの求め.qnt" --backend=tlc --step=stepTwoSteps --invariants overIsKept
//     → 違反。同じく、返したお金が、返しすぎにならない。
//   quint test "領収書を出せない支払いの求め.qnt" → 認めた後に領収書を加える例、領収書を出した後の承認を拒む例、認めないと決めた後の例、取り下げた後の例、払っていなかったと決めた後の例三つ
module acceptance_request {
  type Design = {
    rereads: bool,   // 事業者の行をロックした後に、求め、支払い、手配を読み直す
    compares: bool,  // 槙野の答えを、槙野が見た内容の番号と比べる
    named: bool,     // 領収書を出す時に、どの求めの支払いかを指す
    together: bool,  // 答えと、支払い、金額、返しすぎを、一度に確定する
  }
  pure val DESIGN: Design = { rereads: true, compares: true, named: true, together: true }

  // 操作：A1とA2は、槙野が認める。D1とD2は、槙野が認めないと決める（認めた後なら、払っていなかったと直す）。
  //       Rは、相良が領収書を出す。Wは、相良が取り下げる。T1とT2は、槙野が振込の手配を記録する。
  pure val OPS: Set[str] = Set("A1", "A2", "D1", "D2", "R", "W", "T1", "T2")
  pure val ACCEPTS: Set[str] = Set("A1", "A2")
  pure val DECLINES: Set[str] = Set("D1", "D2")
  pure val TRANSFERS: Set[str] = Set("T1", "T2")
  // まだ認めていない状態。waiting（認めるかを待っている）、declined（認めないと決めた）
  pure val OPEN: Set[str] = Set("waiting", "declined")
  pure val ACCEPTED_AMOUNT: int = 3960
  // 領収書の額は、認めた額より少ないか、多い。
  pure val RECEIPT_AMOUNTS: Set[int] = Set(3690, 4200)

  // 求めと支払い。revは、槙野に見せた内容の番号
  type Facts = { request: str, rev: int, payments: int, amount: int, receipt: str, pending: int, out: int }
  type Seen = { on: bool, f: Facts }

  var f: Facts              // request：waiting、declined、accepted、receipt（領収書がそろった）、withdrawn（取り下げた）
                            // receipt：none（まだ無い）、linked（支払いに結び付いた）、asked（確認待ち）
                            // pending：結果を待っている振込の金額。out：口座から出た金額
  var over: int             // 記録した返しすぎ
  var receiptAmount: int
  var ended: bool           // 領収書か取り下げで、一度でも終わった
  var seen: str -> Seen     // 始まった操作が、ロックの前に読んだ内容
  var finished: Set[str]    // 確定したか、拒んだ操作
  var half: bool            // 答えだけを確定し、金額をまだ直していない
  var unseen: bool          // 槙野の答えが、見ていない内容に当たった
  var overArranged: bool    // 返すべき残りを超える手配を記録した

  pure def max0(n: int): int = if (n > 0) n else 0
  // 事実から決まる、返すべき金額
  pure def due(g: Facts, r: int): int =
    if (g.receipt == "linked") r else if (g.request == "accepted") ACCEPTED_AMOUNT else 0

  pure val START: Facts = { request: "waiting", rev: 0, payments: 0, amount: 0, receipt: "none", pending: 0, out: 0 }
  pure val NOT_SEEN: Seen = { on: false, f: START }

  action initWith(r: int): bool = all {
    f' = START, over' = 0, receiptAmount' = r, ended' = false, half' = false, unseen' = false, overArranged' = false,
    seen' = OPS.mapBy(_ => NOT_SEEN), finished' = Set(),
  }
  action init = { nondet r = RECEIPT_AMOUNTS.oneOf() initWith(r) }

  action keepFacts = all { f' = f, over' = over, ended' = ended, half' = half, unseen' = unseen, overArranged' = overArranged }
  action begin(o: str): bool = all {
    not(seen.get(o).on), not(finished.contains(o)), seen' = seen.set(o, { on: true, f: f }),
    finished' = finished, receiptAmount' = receiptAmount, keepFacts,
  }
  // 確定する前に止まる。何も残らないので、同じ操作をもう一度始められる。
  action stop(o: str): bool = all {
    seen.get(o).on, seen' = seen.set(o, NOT_SEEN), finished' = finished, receiptAmount' = receiptAmount, keepFacts,
  }

  // 答えを確定する。一度に確定する形なら、支払いの金額と返しすぎも、同じ時に直す。
  action answer(d: Design, g: Facts, stale: bool): bool = all {
    f' = if (d.together) { ...g, amount: due(g, receiptAmount) } else { ...g, payments: f.payments, amount: f.amount },
    over' = if (d.together) max0(g.out - due(g, receiptAmount)) else over,
    half' = not(d.together), unseen' = (unseen or stale), ended' = ended, overArranged' = overArranged,
  }
  action accept(d: Design, s: Facts, stale: bool): bool =
    if (not(OPEN.contains(s.request)) or (d.compares and stale)) keepFacts
    // 払っていなかった支払いか、求めを指さない領収書の支払いが先にあれば、支払いを増やさない。
    else answer(d, { ...f, request: "accepted", rev: f.rev + 1, payments: if (s.payments > 0) f.payments else f.payments + 1 }, stale)
  action decline(d: Design, s: Facts, stale: bool): bool =
    if (not(Set("waiting", "accepted").contains(s.request)) or (d.compares and stale)) keepFacts
    else answer(d, { ...f, request: "declined", rev: f.rev + 1 }, stale)

  action giveReceipt(d: Design, s: Facts): bool = {
    val waits = not(d.named) and s.payments > 0
    val closes = d.named and s.request != "withdrawn"
    val g = { ...f,
      receipt: if (waits) "asked" else "linked",
      payments: if (s.payments > 0) f.payments else f.payments + 1,
      request: if (closes) "receipt" else f.request,
      rev: f.rev + 1 }
    all {
      f' = { ...g, amount: due(g, receiptAmount) }, over' = max0(g.out - due(g, receiptAmount)),
      ended' = (ended or closes), half' = half, unseen' = unseen, overArranged' = overArranged,
    }
  }
  action withdraw(s: Facts): bool =
    if (not(OPEN.contains(s.request))) keepFacts
    else all {
      f' = { ...f, request: "withdrawn", rev: f.rev + 1 }, ended' = true,
      over' = over, half' = half, unseen' = unseen, overArranged' = overArranged,
    }
  // 手配は、槙野が見た残りの金額で記録する。答えか金額が変わったか、結果を待っている振込があれば拒む。
  action arrange(s: Facts, shown: Facts): bool = {
    val wanted = shown.amount - shown.out
    if (wanted <= 0 or s.pending > 0 or s.amount - s.out != wanted) keepFacts
    else all {
      f' = { ...f, pending: f.pending + wanted },
      overArranged' = (overArranged or f.out + f.pending + wanted > due(f, receiptAmount)),
      over' = over, ended' = ended, half' = half, unseen' = unseen,
    }
  }
  action commit(d: Design, o: str): bool = {
    val shown = seen.get(o).f
    val s = if (d.rereads) f else shown
    val stale = shown.rev != f.rev
    all {
      seen.get(o).on, seen' = seen.set(o, NOT_SEEN), finished' = finished.union(Set(o)), receiptAmount' = receiptAmount,
      if (ACCEPTS.contains(o)) accept(d, s, d.rereads and stale)
      else if (DECLINES.contains(o)) decline(d, s, d.rereads and stale)
      else if (o == "R") giveReceipt(d, s)
      else if (o == "W") withdraw(s)
      else arrange(s, shown),
    }
  }
  // 結果を待っている振込が、口座から出るか、出なかったと分かる。
  action bank(left: bool): bool = all {
    f.pending > 0,
    f' = { ...f, pending: 0, out: if (left) f.out + f.pending else f.out },
    over' = if (left) max0(f.out + f.pending - f.amount) else over,
    ended' = ended, half' = half, unseen' = unseen, overArranged' = overArranged,
    receiptAmount' = receiptAmount, seen' = seen, finished' = finished,
  }
  action finishHalf = all {
    half, half' = false,
    f' = { ...f, amount: due(f, receiptAmount), payments: if (f.payments == 0 and f.request == "accepted") 1 else f.payments },
    over' = max0(f.out - due(f, receiptAmount)),
    ended' = ended, unseen' = unseen, overArranged' = overArranged,
    receiptAmount' = receiptAmount, seen' = seen, finished' = finished,
  }
  action stepOf(d: Design): bool = {
    nondet o = OPS.oneOf()
    any { begin(o), commit(d, o), stop(o), bank(true), bank(false), finishHalf }
  }
  action step = stepOf(DESIGN)
  action stepNotReread = stepOf({ ...DESIGN, rereads: false })
  action stepNotCompared = stepOf({ ...DESIGN, compares: false })
  action stepUnnamed = stepOf({ ...DESIGN, named: false })
  action stepTwoSteps = stepOf({ ...DESIGN, together: false })

  val onePayment = f.payments <= 1
  val endStays = ended implies Set("receipt", "withdrawn").contains(f.request)
  val receiptEndsRequest = f.receipt != "none" implies Set("receipt", "withdrawn").contains(f.request)
  val moneyFollows = f.amount == due(f, receiptAmount) and (f.amount > 0 implies f.payments >= 1)
  val answersWhatWasSeen = not(unseen)
  val noOverArrange = not(overArranged)
  val overIsKept = over == max0(f.out - due(f, receiptAmount))

  action does(o: str): bool = begin(o).then(commit(DESIGN, o))

  // 両方の画面が、待っている求めを見ている。先に認めれば、領収書は同じ支払いに加わり、領収書の額になる。
  run acceptedFirstTest = initWith(3690).then(begin("A1")).then(begin("R")).then(commit(DESIGN, "A1")).then(commit(DESIGN, "R"))
    .expect(f.request == "receipt" and f.payments == 1 and f.amount == 3690)
  // 先に領収書を出せば、認めることを拒む。
  run receiptFirstTest = initWith(3690).then(begin("A1")).then(begin("R")).then(commit(DESIGN, "R")).then(commit(DESIGN, "A1"))
    .expect(f.request == "receipt" and f.payments == 1 and f.amount == 3690)
  // 認めないと決めた後でも、領収書を出せば支払いになる。
  run declinedThenReceiptTest = initWith(3690).then(does("D1")).then(does("R"))
    .expect(f.request == "receipt" and f.payments == 1 and f.amount == 3690)
  // 取り下げた求めは認められない。後から見つかった領収書は、普通の領収書として記録する。
  run withdrawnTest = initWith(3690).then(begin("A1")).then(does("W")).then(commit(DESIGN, "A1"))
    .expect(f.request == "withdrawn" and f.payments == 0)
    .then(does("R")).expect(f.request == "withdrawn" and f.payments == 1)
  // 返した後に、払っていなかったと決めれば、0円になり、全額が返しすぎになる。領収書が出れば、同じ支払いの金額が戻る。
  run undoneAfterPaidTest = initWith(3690).then(does("A1")).then(does("T1")).then(bank(true)).then(does("D1"))
    .expect(f.request == "declined" and f.amount == 0 and over == 3960)
    .then(does("R")).expect(f.payments == 1 and f.amount == 3690 and over == 270)
  // 手配の画面を開いている間に、払っていなかったと決めれば、手配を拒む。
  run undoneBeforeTransferTest = initWith(3690).then(does("A1")).then(begin("T1")).then(does("D1")).then(commit(DESIGN, "T1"))
    .expect(f.amount == 0 and f.pending == 0)
  // 先に領収書が出ていれば、払っていなかったと決めることを拒む。
  run receiptBeforeUndoTest = initWith(3690).then(does("A1")).then(begin("D1")).then(does("R")).then(commit(DESIGN, "D1"))
    .expect(f.request == "receipt" and f.amount == 3690)
}
