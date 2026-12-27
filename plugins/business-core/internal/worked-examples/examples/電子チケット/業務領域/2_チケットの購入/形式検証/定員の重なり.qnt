// 定員を増やすことと購入が重なっても、売った人数が定員を超えず、売れる券を拒まないか。
// 決まりと性質：
//   チケットの購入の業務知識「状態不変条件1」、BDD-TICKET-PURCHASE-005 → soldWithinLimit、refusedOnlyWhenFull
//   チケットの購入の業務知識「定員を増やす」、BDD-TICKET-PURCHASE-006 → limitNeverLowered
//   チケットの購入の業務知識「状態不変条件3」、BDD-TICKET-PURCHASE-015 → limitWithinSafe
//
// 購入と、定員を増やすことを、どちらも「読む」と「確定する」の二歩に分ける。購入は二件、増やす変更も二件が重なる。
// 購入は、確定の時点の人数と売れた人数で判定し直す。残りが無いと読んだだけでは、拒まない。
// 増やす変更は、確定の時点の人数以下か、確定の時点の下見の記録にある、安全に立てる人数より多ければ拒む。
// 下見の記録は、直されて多くなることがある。売った後に少なく直されたら、定員は変えず、入口が少ないほうの人数で止めるので写さない。
//
// 写さないもの：種類、本人、一人の上限（「購入の重なり.qnt」で調べる）、種類の中身（「中身の変更と購入.qnt」で調べる）。
// エリアと日は一つで、混雑で人が倒れる危険がある。定員は1人から3人、安全に立てる人数は2人か3人、購入は一件で1枚である。
//
//   soldWithinLimit     売った人数は、定員以下である
//   refusedOnlyWhenFull 購入を拒んだのは、その時に、定員まで売れていたときだけである
//   limitWithinSafe     定員は、安全に立てる人数以下である
//   limitNeverLowered   定員は、それまでに成立したどの変更の人数よりも少なくならない
module raise_limit {
  pure val CHANGES: Set[str] = Set("p", "q")
  pure val BUYERS: Set[str] = Set("a", "b")

  type State = {
    people: int,                          // 定員
    highest: int,                         // これまでに成立した、最も多い人数
    sold: int,                            // 売った人数
    safe: int,                            // 下見の記録にある、安全に立てる人数
    raising: str -> Set[int],             // いまの人数より多いと読み終え、確定を待つ、新しい人数
    buying: str -> Set[(int, int)],       // 確定を待つ購入が読んだ、定員と売れた人数
    lastRefused: Set[(int, int)],         // 最後に拒んだ購入の、拒んだ時の定員と売れた人数
  }
  var s: State

  action init = s' = {
    people: 1, highest: 1, sold: 0, safe: 2,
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
    s.raising.get(c) == Set(), n > s.people, n <= s.safe, s' = { ...s, raising: s.raising.set(c, Set(n)) },
  }
  // 確定の時点の人数以下か、安全に立てる人数より多ければ拒む。
  action confirmRaise(c: str): bool = {
    nondet n = s.raising.get(c).oneOf()
    val done = { ...s, raising: s.raising.set(c, Set()) }
    s' = if (n > s.people and n <= s.safe) { ...done, people: n, highest: if (n > s.highest) n else s.highest } else done
  }
  // 測り直して、下見の記録を直す。
  action resurvey = s' = { ...s, safe: 3 }
  action stutter = s' = s
  action step = {
    nondet b = BUYERS.oneOf()
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForBuy(b), confirmBuy(b), readForRaise(c, n), confirmRaise(c), resurvey, stutter }
  }

  val soldWithinLimit = s.sold <= s.people
  val refusedOnlyWhenFull = s.lastRefused.forall(x => x._2 >= x._1)
  val limitNeverLowered = s.people == s.highest
  val limitWithinSafe = s.people <= s.safe

  // 前件に届く例
  // BDD-TICKET-PURCHASE-005 を縮めた例：売り切れたと読んだ後に、定員が増えると、その購入は成立する。
  run raisedBeforeBuyTest =
    init.then(readForBuy("b")).then(confirmBuy("b")).then(readForBuy("a")).then(readForRaise("p", 2)).then(confirmRaise("p"))
      .then(confirmBuy("a")).expect(s.people == 2 and s.sold == 2 and s.lastRefused == Set())
  // 増えなければ、売り切れた後の購入は拒まれる。
  run fullTest =
    init.then(readForBuy("a")).then(readForBuy("b")).then(confirmBuy("b")).then(confirmBuy("a"))
      .expect(s.sold == 1 and s.lastRefused == Set((1, 1)))
  // BDD-TICKET-PURCHASE-006 を縮めた例：2人にする変更が読んだ後に、3人にする変更が確定すると、2人にする変更は拒まれる。
  run lowerConfirmsLastTest =
    init.then(resurvey).then(readForRaise("p", 3)).then(readForRaise("q", 2)).then(confirmRaise("p"))
      .then(readForBuy("a")).then(confirmBuy("a")).then(readForBuy("a")).then(confirmBuy("a")).then(readForBuy("a")).then(confirmBuy("a"))
      .then(confirmRaise("q")).expect(s.people == 3 and s.sold == 3 and s.raising.get("q") == Set())
  // BDD-TICKET-PURCHASE-015 を縮めた例：安全に立てる人数の2人まで売れた後、3人には増やせない。
  run overSafeTest =
    init.then(readForRaise("p", 2)).then(confirmRaise("p")).expect(s.people == 2).then(readForRaise("q", 3)).fail()
}
