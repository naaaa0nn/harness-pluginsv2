// 居残りの料金の受け取り、受け取りの取り消し、次の人たちの知らせ、居残りの長さの訂正が、どの順で重なっても、料金の行き先が正しいか。
// 確かめる決まりと、性質の名前：
//   負担額と売上の業務知識「出来事の順序」、返金と請求の永続化 BDD-REFUND-AND-CHARGE-050                 salesFromAllFacts
//   負担額と売上の業務知識「居残りの料金の余り」、BDD-REFUND-AND-CHARGE-026、BDD-REFUND-AND-CHARGE-027  feeNotGivenTwice
//   負担額と売上の業務知識「使えなかった原因」の、前の人が出た時刻の訂正                                 refundStays
//
// 一人の居残りで、後の予約が二つ使えなくなる。長さも額も、同じ単位で数える。居残りは2で、後から1に、また2に、何度でも直る。
// 居残りより長く使えなかった分は、清掃を頼んだ貸す人の側で起きたこととして、その予約の売上から引く。
// どの処理も、読む一歩と確定する一歩に分け、二つまで重なる。
// 捨てたもの：サービス料、端数、返金の頼みと答え（「減額と返金の重なり.qnt」で調べる）。
//
//   quint verify "居残りの料金と次の人.qnt" --backend=tlc --invariants salesFromAllFacts feeNotGivenTwice refundStays
//   quint test "居残りの料金と次の人.qnt"
module overstay_fee {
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
  action step = {
    nondet p = BOTH.oneOf()
    nondet x = FACTS.oneOf()
    any { read(p, x), commit(p) }
  }

  val salesFromAllFacts = sales == salesOf(facts)
  // 受け取れた料金を、後の人に返した分の穴埋めと、貸す人の売上の、両方に使わない。
  val feeNotGivenTwice = sales.extra > 0 implies sales.extra + charged(facts) <= fee(facts)
  val refundStays = returned.first == facts.first and returned.second == facts.second

  // 前件に届く例
  action done(k: str, n: int): bool = read(1, { kind: k, n: n }).then(commit(1))
  // 後の人の知らせが無ければ、貸す人の売上になる。知らせが届けば、穴埋めに戻す。
  run movesBackTest = init.then(done("pay", 2)).expect(sales.extra == 2).then(done("first", 1)).expect(sales.extra == 1).then(done("second", 1)).expect(sales.extra == 0)
  // 受け取りが「後の人はいない」と読んだ後に、知らせが確定する（BDD-REFUND-AND-CHARGE-050）。
  run crossedTest = init.then(read(1, { kind: "pay", n: 2 })).then(read(2, { kind: "first", n: 2 })).then(commit(2)).then(commit(1)).expect(sales.extra == 0)
  // 居残りが短く直っても、返した額は減らさない。短くなった分は、その予約の売上から引く。
  run shortenedTest = init.then(done("first", 2)).then(done("over", 1)).expect(returned.first == 2 and sales.cutFirst == 1)
  // 料金の受け取りを、カード会社が取り消す。
  run takenBackTest = init.then(done("pay", 2)).then(done("pay", 0)).expect(sales.extra == 0)
}
