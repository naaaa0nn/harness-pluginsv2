// 定員を増やすことと購入が重なっても、売った人数が定員を超えず、売れる券を拒まないか（直す前）。
// 確かめる決まり、性質、捨てたものは「定員の重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint run "定員の重なり_直す前.qnt" --step=stepStale --invariant=soldWithinLimit
//     → 違反。BDD-TICKET-PURCHASE-006 の重なりで、売った人数より少ない人数になる。
//   quint run "定員の重なり_直す前.qnt" --step=stepStale --invariant=limitNeverLowered
//     → 違反。BDD-TICKET-PURCHASE-006 の重なりで、定員が減る。
//   quint run "定員の重なり_直す前.qnt" --step=stepStaleLimit --invariant=refusedOnlyWhenFull
//     → 違反。BDD-TICKET-PURCHASE-005 の重なりで、定員が増えたのに、売れる券を拒む。
//   quint run "定員の重なり_直す前.qnt" --step=stepStaleSold --invariant=soldWithinLimit
//     → 違反。二人が同じ残りを読み、定員より多く売る。
//   quint verify "定員の重なり_直す前.qnt" --backend=tlc --step=stepNoReadCheck --invariants soldWithinLimit refusedOnlyWhenFull limitNeverLowered → 違反なし。確定する時に判定し直すので、読んだ時点の判定は、早く断る役目だけを持つ
module raise_limit_before {
  pure val CHANGES: Set[str] = Set("p", "q")
  pure val BUYERS: Set[str] = Set("a", "b")

  type State = {
    people: int,                          // 定員
    highest: int,                         // これまでに成立した、最も多い人数
    sold: int,                            // 売った人数
    raising: str -> Set[int],             // いまの人数より多いと読み終え、確定を待つ、新しい人数
    buying: str -> Set[(int, int)],       // 確定を待つ購入が読んだ、定員と売れた人数
    lastRefused: Set[(int, int)],         // 最後に拒んだ購入の、拒んだ時の定員と売れた人数
  }
  var s: State

  action init = s' = {
    people: 1, highest: 1, sold: 0,
    raising: CHANGES.mapBy(_ => Set()), buying: BUYERS.mapBy(_ => Set()), lastRefused: Set(),
  }
  action readForBuy(b: str): bool = all {
    s.buying.get(b) == Set(), s' = { ...s, buying: s.buying.set(b, Set((s.people, s.sold))) },
  }
  // 確定の時点の人数と売れた人数で判定し直す。
  action confirmBuy(b: str): bool = {
    nondet seen = s.buying.get(b).oneOf()
    val done = { ...s, buying: s.buying.set(b, Set()) }
    s' = if (s.sold < s.people) { ...done, sold: s.sold + 1 } else { ...done, lastRefused: Set((s.people, s.sold)) }
  }
  action readForRaise(c: str, n: int): bool = all {
    s.raising.get(c) == Set(), n > s.people, s' = { ...s, raising: s.raising.set(c, Set(n)) },
  }
  // 確定の時点の人数以下なら拒む。
  action confirmRaise(c: str): bool = {
    nondet n = s.raising.get(c).oneOf()
    val done = { ...s, raising: s.raising.set(c, Set()) }
    s' = if (n > s.people) { ...done, people: n, highest: if (n > s.highest) n else s.highest } else done
  }
  action stutter = s' = s
  action step = stepStale

  // 案1：増やすことを確定する時に、いまの人数と比べない。
  action confirmRaiseStale(c: str): bool = {
    nondet n = s.raising.get(c).oneOf()
    val done = { ...s, raising: s.raising.set(c, Set()) }
    s' = { ...done, people: n, highest: if (n > s.highest) n else s.highest }
  }
  action stepStale = {
    nondet b = BUYERS.oneOf()
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForBuy(b), confirmBuy(b), readForRaise(c, n), confirmRaiseStale(c), stutter }
  }
  // 案2：購入を確定する時に、定員だけを、読んだ時の値で比べる。
  action confirmBuyStaleLimit(b: str): bool = {
    nondet seen = s.buying.get(b).oneOf()
    val done = { ...s, buying: s.buying.set(b, Set()) }
    s' = if (s.sold < seen._1) { ...done, sold: s.sold + 1 } else { ...done, lastRefused: Set((s.people, s.sold)) }
  }
  action stepStaleLimit = {
    nondet b = BUYERS.oneOf()
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForBuy(b), confirmBuyStaleLimit(b), readForRaise(c, n), confirmRaise(c), stutter }
  }
  // 案3：購入を確定する時に、売れた人数だけを、読んだ時の値で比べる。
  action confirmBuyStaleSold(b: str): bool = {
    nondet seen = s.buying.get(b).oneOf()
    val done = { ...s, buying: s.buying.set(b, Set()) }
    s' = if (seen._2 < s.people) { ...done, sold: s.sold + 1 } else { ...done, lastRefused: Set((s.people, s.sold)) }
  }
  action stepStaleSold = {
    nondet b = BUYERS.oneOf()
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForBuy(b), confirmBuyStaleSold(b), readForRaise(c, n), confirmRaise(c), stutter }
  }
  // 案4：増やすことを読む時に、いまの人数と比べない。
  action readForRaiseUnchecked(c: str, n: int): bool = all {
    s.raising.get(c) == Set(), s' = { ...s, raising: s.raising.set(c, Set(n)) },
  }
  action stepNoReadCheck = {
    nondet b = BUYERS.oneOf()
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForBuy(b), confirmBuy(b), readForRaiseUnchecked(c, n), confirmRaise(c), stutter }
  }

  val soldWithinLimit = s.sold <= s.people
  val refusedOnlyWhenFull = s.lastRefused.forall(x => x._2 >= x._1)
  val limitNeverLowered = s.people == s.highest
}
