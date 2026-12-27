// 居残りの料金と、後の人の知らせが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「居残りの料金と次の人.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module overstay_fee_before {
  type Facts = { over: int, first: int, second: int, received: int }
  type Fact = { kind: str, n: int }
  type Sales = { extra: int, cutFirst: int, cutSecond: int }      // 居残った予約に足す余りと、後の二つの予約から引く額
  type Work = { busy: bool, fact: Fact, seen: Facts }
  pure val BOTH: Set[int] = Set(1, 2)
  pure val START: Facts = { over: 2, first: 0, second: 0, received: 0 }
  pure val IDLE: Work = { busy: false, fact: { kind: "pay", n: 0 }, seen: START }

  var facts: Facts
  var sales: Sales
  var returned: { first: int, second: int }     // 後の二人に返した額
  var works: int -> Work

  pure def smaller(a: int, b: int): int = if (a < b) a else b
  pure def positive(a: int): int = if (a > 0) a else 0
  // 受け取れた居残りの料金。居残りが短く直れば、払いすぎた分は返すので数えない。
  pure def fee(f: Facts): int = smaller(f.received, f.over)
  pure def charged(f: Facts): int = smaller(f.first, f.over) + smaller(f.second, f.over)
  pure def salesOf(f: Facts): Sales =
    { extra: positive(fee(f) - charged(f)), cutFirst: positive(f.first - f.over), cutSecond: positive(f.second - f.over) }
  pure def adding(f: Facts, x: Fact): Facts =
    if (x.kind == "first") { ...f, first: x.n } else if (x.kind == "second") { ...f, second: x.n }
    else if (x.kind == "over") { ...f, over: x.n } else { ...f, received: x.n }

  action init = all { facts' = START, sales' = salesOf(START), returned' = { first: 0, second: 0 }, works' = BOTH.mapBy(p => IDLE) }
  action read(p: int, x: Fact): bool = all {
    not(works.get(p).busy), works' = works.set(p, { busy: true, fact: x, seen: facts }), facts' = facts, sales' = sales, returned' = returned,
  }
  // 同じ事実がもうあれば、何もしない。
  pure def fits(f: Facts, x: Fact): bool =
    if (x.kind == "first") f.first == 0 else if (x.kind == "second") f.second == 0 else if (x.kind == "over") f.over != x.n
    else if (x.n == 0) f.received > 0 else f.received == 0
  action commitWith(p: int, newSales: (Facts, Facts, Fact) => Sales): bool = {
    val w = works.get(p)
    val now = adding(facts, w.fact)
    all {
      w.busy, works' = works.set(p, IDLE),
      if (fits(facts, w.fact)) all { facts' = now, sales' = newSales(now, adding(w.seen, w.fact), w.fact), returned' = { first: now.first, second: now.second } }
      else all { facts' = facts, sales' = sales, returned' = returned },
    }
  }
  // 確定する時の、二つの予約の事実のすべてから、三つの予約の売上を求め直す。
  action commit(p: int): bool = commitWith(p, (now, seen, x) => salesOf(now))
  pure val FACTS: Set[Fact] = tuples(Set("first", "second"), Set(1, 2)).map(((k, n)) => { kind: k, n: n })
    .union(Set({ kind: "over", n: 1 }, { kind: "over", n: 2 }, { kind: "pay", n: 2 }, { kind: "pay", n: 1 }, { kind: "pay", n: 0 }))
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet x = FACTS.oneOf()
    any { read(p, x), commit(p) }
  }

  val salesFromAllFacts = sales == salesOf(facts)
  // 受け取れた料金を、後の人に返した分の穴埋めと、貸す人の売上の、両方に使わない。
  val feeNotGivenTwice = sales.extra > 0 implies sales.extra + charged(facts) <= fee(facts)
  val refundStays = returned.first == facts.first and returned.second == facts.second

  action allOf(newSales: (Facts, Facts, Fact) => Sales): bool = {
    nondet p = BOTH.oneOf()
    nondet x = FACTS.oneOf()
    any { read(p, x), commitWith(p, newSales) }
  }
  // 読んだ時の事実のまま、売上を求める。
  action stepAsRead = allOf((now, seen, x) => salesOf(seen))
  // 後の予約の知らせでは、居残った予約の売上を求め直さない。
  action stepOwnBookingOnly = allOf((now, seen, x) => if (x.kind == "first" or x.kind == "second") { ...salesOf(now), extra: sales.extra } else salesOf(now))
  // 後の予約を、一つしか数えない。
  action stepCountOne = allOf((now, seen, x) => { ...salesOf(now), extra: positive(fee(now) - smaller(now.first, now.over)) })
  // 受け取れたかを見ずに、請求した額から余りを求める。
  action stepBilledAsReceived = allOf((now, seen, x) => { ...salesOf(now), extra: positive(now.over - charged(now)) })
  // 居残りが短く直ったら、返した額も減らす。
  action stepTakeRefundBack = {
    nondet p = BOTH.oneOf()
    nondet x = FACTS.oneOf()
    any { read(p, x), all {
      works.get(p).busy, works.get(p).fact == { kind: "over", n: 1 }, facts.over == 2, works' = works.set(p, IDLE), facts' = { ...facts, over: 1 },
      sales' = salesOf({ ...facts, over: 1 }), returned' = { first: smaller(facts.first, 1), second: smaller(facts.second, 1) },
    }, all { works.get(p).fact != { kind: "over", n: 1 }, commit(p) } }
  }
}
