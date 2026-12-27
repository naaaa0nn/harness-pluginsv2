// 取り消しと、使えなかった時間の知らせと、原因の決定が、どの順で重なっても、同じ負担額になり、同じ差を一度だけ返すか。
// 確かめる決まりと、性質の名前：
//   負担額と売上の業務知識 状態不変条件1「取消料は、約束した状態で使えた時間の代金を超えない」  feeWithinUsable
//   負担額と売上の業務知識 状態不変条件2「同じ一分を、二度引かない」、「出来事の順序」            chargeFromAllFacts
//   返金と請求の永続化 BDD-REFUND-AND-CHARGE-053、状態不変条件4                                  gapMovedOnce
//   返金と請求の永続化「操作が重なったとき」の、先に決まった原因                                  causeStays、hostPartIsFirstAnswer
//
// 約束は4つの時間で、一つの代金は2である。知らせは二件で、時間1と2、時間2と3が使えなかったとする。時間2は重なる。どちらも、部屋に入れなかった。
// 取消料の率は50%とした。同じ取り消しの知らせが二度届き、原因を決めた結果も、同じものが二度届くか、違うものが同時に届くことがある。
// どの処理も、読む一歩と確定する一歩に分け、二つまで重なる。
// 時間2の原因は、先に使えなくした一件目の方とする。一件目が借りる人の側の理由なら、二件目の方とする。
// 捨てたもの：取り消した予約の売上、サービス料、端数、返金の頼みと答え、操作できない間。
//
//   quint verify "取り消しと使えなかった時間.qnt" --backend=tlc --invariants feeWithinUsable chargeFromAllFacts gapMovedOnce causeStays hostPartIsFirstAnswer
//   quint test "取り消しと使えなかった時間.qnt"
module cancel_and_unusable {
  // 原因は、none（知らせが無い）、open（決まっていない）、host（貸す人）、renter（借りる人）。
  type Facts = { cancelled: bool, first: str, second: str }
  type Work = { busy: bool, kind: str, cause: str, seen: Facts, charge: int }
  pure val PAID: int = 8
  pure val BOTH: Set[int] = Set(1, 2)
  pure val START: Facts = { cancelled: false, first: "none", second: "none" }
  pure val IDLE: Work = { busy: false, kind: "cancel", cause: "open", seen: START, charge: PAID }

  var facts: Facts
  var charge: int        // 借りる人の負担額
  var moved: int         // 返した額から、請求した額を引いたもの
  var hostPart: int      // 貸す人の売上から引く時間
  var works: int -> Work
  var decided: { first: str, second: str }     // 初めに決まった原因（検査のためだけに持つ）

  pure def counts(c: str): bool = c == "open" or c == "host"
  pure def unusable(f: Facts): Set[int] = (if (counts(f.first)) Set(1, 2) else Set()).union(if (counts(f.second)) Set(2, 3) else Set())
  pure def hostMinutes(a: str, b: str): int = (if (a == "host") 2 else 0) + (if (b == "host") { if (counts(a)) 1 else 2 } else 0)
  pure def chargeFor(f: Facts, minutes: int): int = (4 - minutes) * (if (f.cancelled) 1 else 2)
  pure def chargeOf(f: Facts): int = chargeFor(f, unusable(f).size())

  action init = all { facts' = START, charge' = PAID, moved' = 0, hostPart' = 0, works' = BOTH.mapBy(p => IDLE), decided' = { first: "none", second: "none" } }
  action read(p: int, k: str, c: str): bool = all {
    not(works.get(p).busy), works' = works.set(p, { busy: true, kind: k, cause: c, seen: facts, charge: charge }), facts' = facts, charge' = charge, moved' = moved, hostPart' = hostPart, decided' = decided,
  }
  // 知らせは、原因が決まっていない一件を足す。原因は、決まっていない一件にだけ付く。取り消しは一度だけである。
  pure def causeAfter(now: str, c: str): str = if (c == "open") { if (now == "none") "open" else now } else if (now == "open") c else now
  pure def adding(f: Facts, w: Work): Facts =
    if (w.kind == "cancel") { ...f, cancelled: true } else if (w.kind == "first") { ...f, first: causeAfter(f.first, w.cause) } else { ...f, second: causeAfter(f.second, w.cause) }
  pure def firstCause(d: str, now: str): str = if (d == "none" and (now == "host" or now == "renter")) now else d
  action commitWith(p: int, now: Facts, newCharge: int, base: int): bool = all {
    works.get(p).busy, works' = works.set(p, IDLE), facts' = now, charge' = newCharge, moved' = moved + base - newCharge, hostPart' = hostMinutes(now.first, now.second),
    decided' = { first: firstCause(decided.first, now.first), second: firstCause(decided.second, now.second) },
  }
  // 確定する時の事実のすべてから負担額を求め、いまの負担額との差だけを動かす。
  action commit(p: int): bool = commitWith(p, adding(facts, works.get(p)), chargeOf(adding(facts, works.get(p))), charge)
  action step = {
    nondet p = BOTH.oneOf()
    nondet k = Set("cancel", "first", "second").oneOf()
    nondet c = Set("open", "host", "renter").oneOf()
    any { read(p, k, c), commit(p) }
  }

  val feeWithinUsable = facts.cancelled implies charge <= 4 - unusable(facts).size()
  val chargeFromAllFacts = charge == chargeOf(facts)
  val gapMovedOnce = PAID - moved == charge
  val causeStays = (decided.first != "none" implies facts.first == decided.first) and (decided.second != "none" implies facts.second == decided.second)

  // 売上から引くのは、初めに決まった原因の分だけである。
  val hostPartIsFirstAnswer = hostPart == hostMinutes(if (facts.first == "none" or facts.first == "open") facts.first else decided.first, if (facts.second == "none" or facts.second == "open") facts.second else decided.second)

  // 前件に届く例
  action done(k: str, c: str): bool = read(1, k, c).then(commit(1))
  // 取り消した後に、使えなかったと分かる。先に分かった時と同じ額になる。
  run cancelThenUnusableTest = init.then(done("cancel", "open")).expect(charge == 4).then(done("first", "open")).expect(charge == 2 and moved == 6)
  run unusableThenCancelTest = init.then(done("first", "open")).expect(charge == 4).then(done("cancel", "open")).expect(charge == 2 and moved == 6)
  // 同じ取り消しの知らせが二度届いて重なる（BDD-REFUND-AND-CHARGE-053）。
  run cancelTwiceTest = init.then(read(1, "cancel", "open")).then(read(2, "cancel", "open")).then(commit(1)).then(commit(2)).expect(moved == 4)
  // 重なる時間の二件。時間2は一度だけ引く。
  run overlappingTest = init.then(done("first", "open")).then(done("second", "open")).expect(charge == 2)
  // 違う結果が、同時に届く。先に確定した方が残る。
  run twoCausesTest = init.then(done("first", "open")).then(read(1, "first", "host")).then(read(2, "first", "renter")).then(commit(1)).then(commit(2)).expect(facts.first == "host" and hostPart == 2 and moved == 4)
  // 同じ結果が二度届く。
  run sameCauseTwiceTest = init.then(done("first", "open")).then(read(1, "first", "renter")).then(read(2, "first", "renter")).then(commit(1)).then(commit(2)).expect(charge == 8 and moved == 0)
}
