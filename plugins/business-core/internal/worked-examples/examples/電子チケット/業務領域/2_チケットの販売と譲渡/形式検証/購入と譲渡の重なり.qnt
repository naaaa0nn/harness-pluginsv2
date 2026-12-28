// 一つの種類（販売3枚、一人2枚）で、購入、申し出、受け取り、申し出を終える求めが、二件まで重なる。
// stop は、販売期間が終わるか、開催が中止になることを表す。どちらも、買えず、譲れず、申し出が終わる。
module sale_overlap {
  pure val SALE_LIMIT = 3
  pure val PERSON_LIMIT = 2
  pure val PEOPLE = Set("購入者A", "利用者B", "利用者C")
  pure val SLOTS = Set(1, 2)

  // from は申し出た人、to は申し出を受けた相手。
  type Offer = { from: str, to: str }
  // kind は「買う」「申し出る」「受け取る」「終える」。
  // 「終える」は、申し出た人の取下げか、相手の辞退である。どちらも、答えを待つ申し出を終わらせるだけである。
  type Request = { kind: str, person: str, count: int, ticket: int, offer: Offer, okAtRead: bool }
  type State = {
    holder: int -> str,            // 売れたチケットの、今の持ち主
    offers: int -> Set[Offer],     // チケットごとの、答えを待つ申し出
    waiting: int -> Set[Request],  // 確定を待つ求め
    open: bool,                    // 販売期間中で、中止されていない
    atStop: Set[int -> str],       // 止まった時の持ち主
    partlySold: bool,              // 求めた枚数の一部だけが売れた
    takenWithoutOffer: bool,       // 答えを待つ申し出が無いのに、持ち主が替わった
  }
  // 条件を外す所。どれも偽なら、いまの決まりである。
  type Rule = { buyAsRead: bool, part: bool, limitAsRead: bool, offerGone: bool, offerAsRead: bool }
  pure val NOW = { buyAsRead: false, part: false, limitAsRead: false, offerGone: false, offerAsRead: false }
  var s: State

  action init = s' = { holder: Map(), offers: Map(), waiting: SLOTS.mapBy(_ => Set()), open: true,
    atStop: Set(), partlySold: false, takenWithoutOffer: false }

  def sold = s.holder.keys().size()
  def held(p: str): int = s.holder.keys().filter(t => s.holder.get(t) == p).size()
  def buyFits(p: str, n: int): bool =
    and { s.open, sold + n <= SALE_LIMIT, held(p) + n <= PERSON_LIMIT }
  def offerFits(t: int, o: Offer): bool =
    and { s.open, s.holder.get(t) == o.from, s.offers.get(t) == Set() }
  def limitFits(p: str): bool = s.open and held(p) + 1 <= PERSON_LIMIT
  def stillWaiting(r: Request): bool = s.offers.get(r.ticket).contains(r.offer)

  pure val NO_OFFER = { from: "", to: "" }
  action hold(i: int, r: Request): bool = all {
    s.waiting.get(i) == Set(), s' = { ...s, waiting: s.waiting.set(i, Set(r)) },
  }
  action readBuy(i: int, p: str, n: int): bool =
    hold(i, { kind: "買う", person: p, count: n, ticket: 0, offer: NO_OFFER, okAtRead: buyFits(p, n) })
  action readOffer(i: int, t: int, target: str): bool = all {
    s.holder.keys().contains(t), s.holder.get(t) != target,
    val o = { from: s.holder.get(t), to: target }
    hold(i, { kind: "申し出る", person: o.from, count: 0, ticket: t, offer: o, okAtRead: offerFits(t, o) }),
  }
  action readAccept(i: int, t: int): bool = all {
    s.holder.keys().contains(t),
    nondet o = s.offers.get(t).oneOf()
    hold(i, { kind: "受け取る", person: o.to, count: 0, ticket: t, offer: o, okAtRead: limitFits(o.to) }),
  }
  action readEnd(i: int, t: int): bool = all {
    s.holder.keys().contains(t),
    nondet o = s.offers.get(t).oneOf()
    hold(i, { kind: "終える", person: "", count: 0, ticket: t, offer: o, okAtRead: true }),
  }

  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val rest = { ...s, waiting: s.waiting.set(i, Set()) }
    if (r.kind == "買う") {
      val fits = if (rule.buyAsRead) r.okAtRead else buyFits(r.person, r.count)
      val n = if (fits) r.count else if (rule.part and buyFits(r.person, 1)) 1 else 0
      s' = { ...rest,
        holder: (1).to(sold + n).mapBy(t => if (t <= sold) s.holder.get(t) else r.person),
        offers: (1).to(sold + n).mapBy(t => if (t <= sold) s.offers.get(t) else Set()),
        partlySold: s.partlySold or (n > 0 and n < r.count) }
    } else if (r.kind == "申し出る") {
      val ok = if (rule.offerAsRead) r.okAtRead else offerFits(r.ticket, r.offer)
      s' = { ...rest,
        offers: if (ok) s.offers.setBy(r.ticket, os => os.union(Set(r.offer))) else s.offers }
    } else if (r.kind == "受け取る") {
      val fits = if (rule.limitAsRead) r.okAtRead else limitFits(r.person)
      val ok = fits and (rule.offerGone or stillWaiting(r))
      s' = { ...rest,
        holder: if (ok) s.holder.set(r.ticket, r.person) else s.holder,
        offers: if (ok) s.offers.set(r.ticket, Set()) else s.offers,
        takenWithoutOffer: s.takenWithoutOffer or (ok and s.open and not(stillWaiting(r))) }
    } else {
      s' = { ...rest,
        offers: if (stillWaiting(r)) s.offers.setBy(r.ticket, os => os.exclude(Set(r.offer))) else s.offers }
    }
  }
  action stop = all {
    s.open,
    s' = { ...s, open: false, atStop: Set(s.holder), offers: s.offers.keys().mapBy(_ => Set()) },
  }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet p = PEOPLE.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet t = (1).to(SALE_LIMIT).oneOf()
    any { readBuy(i, p, n), readOffer(i, t, p), readAccept(i, t), readEnd(i, t), confirm(i, rule), stop, s' = s }
  }
  action step = stepWith(NOW)

  val soldWithinLimit = sold <= SALE_LIMIT
  val heldWithinLimit = PEOPLE.forall(p => held(p) <= PERSON_LIMIT)
  val nothingAfterStop = s.atStop.forall(h => h == s.holder and s.offers.keys().forall(t => s.offers.get(t) == Set()))
  val allOrNothing = not(s.partlySold)
  val onlyByOffer = not(s.takenWithoutOffer)
  val oneOfferByHolder = s.offers.keys().forall(t => and {
    s.offers.get(t).size() <= 1, s.offers.get(t).forall(o => o.from == s.holder.get(t)) })

  action bought(i: int, p: str, n: int): bool = readBuy(i, p, n).then(confirm(i, NOW))
  action offered(i: int, t: int, target: str): bool = readOffer(i, t, target).then(confirm(i, NOW))
  run boughtThenGivenTest =
    init.then(bought(1, "購入者A", 1)).then(offered(1, 1, "利用者B")).then(readAccept(1, 1)).then(confirm(1, NOW))
      .expect(s.holder == Map(1 -> "利用者B") and s.offers.get(1) == Set())
  run withdrawnThenOfferedTest =
    init.then(bought(1, "購入者A", 1)).then(offered(1, 1, "利用者B")).then(readEnd(1, 1)).then(confirm(1, NOW))
      .then(offered(1, 1, "利用者C"))
      .expect(s.offers.get(1) == Set({ from: "購入者A", to: "利用者C" }) and s.holder.get(1) == "購入者A")
  run bothReadLastOneTest =
    init.then(bought(1, "購入者A", 2)).then(readBuy(1, "利用者B", 1)).then(readBuy(2, "利用者C", 1))
      .expect(SLOTS.forall(i => s.waiting.get(i).forall(r => r.okAtRead)))
      .then(confirm(1, NOW)).then(confirm(2, NOW))
      .expect(sold == SALE_LIMIT and held("利用者C") == 0)
  run acceptMeetsWithdrawTest =
    init.then(bought(1, "購入者A", 1)).then(offered(1, 1, "利用者B")).then(readAccept(1, 1)).then(readEnd(2, 1))
      .then(confirm(2, NOW)).expect(s.offers.get(1) == Set() and s.waiting.get(1) != Set())
      .then(confirm(1, NOW)).expect(s.holder.get(1) == "購入者A")
  run stoppedWhileWaitingTest =
    init.then(bought(1, "購入者A", 1)).then(offered(1, 1, "利用者B")).then(readAccept(1, 1)).then(stop)
      .then(confirm(1, NOW)).expect(s.holder.get(1) == "購入者A" and s.offers.get(1) == Set())
}
