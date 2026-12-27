// 取り消しと、使えなかった時間の知らせが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「取り消しと使えなかった時間.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module cancel_and_unusable_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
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

  action allOf(commitOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet k = Set("cancel", "first", "second").oneOf()
    nondet c = Set("open", "host", "renter").oneOf()
    any { read(p, k, c), commitOf(p) }
  }
  // 読んだ時の事実のまま、負担額を求める。
  action stepAsRead = allOf(p => commitWith(p, adding(facts, works.get(p)), chargeOf(adding(works.get(p).seen, works.get(p))), charge))
  // 取り消した後に分かった、使えなかった時間を、取消料から除かない。
  action stepFeeStays = allOf(p => commitWith(p, adding(facts, works.get(p)), if (facts.cancelled) charge else chargeOf(adding(facts, works.get(p))), charge))
  // 重なる時間を、知らせごとに引く。
  pure def twice(f: Facts): int = (if (counts(f.first)) 2 else 0) + (if (counts(f.second)) 2 else 0)
  action stepCountTwice = allOf(p => commitWith(p, adding(facts, works.get(p)), chargeFor(adding(facts, works.get(p)), twice(adding(facts, works.get(p)))), charge))
  // 返す差を、読んだ時の負担額から求める。
  action stepGapAsRead = allOf(p => commitWith(p, adding(facts, works.get(p)), chargeOf(adding(facts, works.get(p))), works.get(p).charge))
  // 後から決めた原因で、先に決まった原因を書き換える。
  pure def over(f: Facts, w: Work): Facts =
    if (w.kind == "first" and f.first != "none" and w.cause != "open") { ...f, first: w.cause } else adding(f, w)
  action stepLastCause = allOf(p => commitWith(p, over(facts, works.get(p)), chargeOf(over(facts, works.get(p))), charge))
}
