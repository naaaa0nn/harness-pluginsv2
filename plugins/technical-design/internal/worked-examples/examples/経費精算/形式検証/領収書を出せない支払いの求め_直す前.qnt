// 設計の条件を一つずつ外すと、何が起きるか。ほかの行は「領収書を出せない支払いの求め.qnt」と同じである。
// 何が起きたかと、動かすコマンドは、検証の記録.md に書いた。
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
  // 今の設計
  action stepAsAgreed = stepOf(DESIGN)
  action step = stepAsAgreed
  // ロックを得た後に読み直さない
  action stepNotReread = stepOf({ ...DESIGN, rereads: false })
  // 槙野が見た内容の番号と比べない
  action stepNotCompared = stepOf({ ...DESIGN, compares: false })
  // 領収書を出す時に、どの求めかを指さない
  action stepUnnamed = stepOf({ ...DESIGN, named: false })
  // 答えを、支払いの金額と返しすぎより先に確定する
  action stepTwoSteps = stepOf({ ...DESIGN, together: false })

  val onePayment = f.payments <= 1
  val endStays = ended implies Set("receipt", "withdrawn").contains(f.request)
  val receiptEndsRequest = f.receipt != "none" implies Set("receipt", "withdrawn").contains(f.request)
  val moneyFollows = f.amount == due(f, receiptAmount) and (f.amount > 0 implies f.payments >= 1)
  val answersWhatWasSeen = not(unseen)
  val noOverArrange = not(overArranged)
  val overIsKept = over == max0(f.out - due(f, receiptAmount))

  action does(o: str): bool = begin(o).then(commit(DESIGN, o))
}
