// 一つのチケット種別（販売3枚、一人2枚）で、購入、譲渡の申し出、譲渡の承諾、譲渡の申し出を終える依頼が、二件まで重なる。
// 検証する資料：チケットの販売と譲渡の業務知識、チケットの販売と譲渡の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// stop は、販売期間が終わるか、開催が中止されることを表す。どちらも、購入も譲渡もできなくなり、回答待ちの譲渡の申し出が終わる。
module sale_overlap {
  pure val SALE_LIMIT = 3
  pure val PERSON_LIMIT = 2
  pure val PEOPLE = Set("購入者A", "譲渡の相手B", "譲渡の相手C")
  pure val SLOTS = Set(1, 2)

  // id は、譲渡の申し出の番号。from は譲渡を申し出た人、to は譲渡の相手。同じ人への二つの譲渡の申し出も、番号で見分ける。
  type Offer = { id: int, from: str, to: str }
  // kind は「購入」「譲渡の申し出」「譲渡の承諾」「取下げか辞退」。
  // 「取下げか辞退」は、譲渡の申し出の取下げか、譲渡の辞退である。どちらも、回答待ちの譲渡の申し出を終わらせるだけである。
  // receivedIn は、購入の申込みを受けた時の phase。購入のほかでは空にする。okAtRead は、読んだ時に条件を満たしていたか。
  type Request = { kind: str, person: str, count: int, ticket: int, offer: Offer, receivedIn: str, okAtRead: bool }
  type State = {
    holder: int -> str,            // 売れたチケットの、持ち主
    offers: int -> Set[Offer],     // チケットごとの、回答待ちの譲渡の申し出
    waiting: int -> Set[Request],  // 確定を待つ依頼
    phase: str,                    // 「販売期間の前」「販売期間中」「終了か中止の後」
    atStop: Set[int -> str],       // 販売期間の終了か中止の時の、持ち主
    faults: Set[str],              // 検査用。直前の操作が確定なら、その前と後を比べて見つけた、決まりと違う結果
  }
  // 依頼を確定した後の、持ち主と、回答待ちの譲渡の申し出。
  type Kept = { holder: int -> str, offers: int -> Set[Offer] }
  // 条件を外す所。どれも偽なら、いまの決まりである。
  type Rule = { buyAsRead: bool, ignoreReceived: bool, part: bool, limitAsRead: bool, offerGone: bool, offerByPeople: bool,
    offerAsRead: bool, endOnRefuse: bool }
  pure val NOW = { buyAsRead: false, ignoreReceived: false, part: false, limitAsRead: false, offerGone: false, offerByPeople: false,
    offerAsRead: false, endOnRefuse: false }
  var s: State

  action init = s' = { holder: Map(), offers: Map(), waiting: SLOTS.mapBy(_ => Set()), phase: "販売期間の前", atStop: Set(), faults: Set() }

  // ---- 操作の条件 ----
  def open = s.phase == "販売期間中"
  def sold = s.holder.keys().size()
  def held(p: str): int = s.holder.keys().filter(t => s.holder.get(t) == p).size()
  // チケットの販売と譲渡の業務知識「購入」：購入の申込みを受けた時も、答えを決める時も、販売期間中である
  // チケットの販売と譲渡の業務知識「購入」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「購入」：申し込まれた枚数が、残り枚数を超えない
  // チケットの販売と譲渡の業務知識「購入」：購入した後の保有枚数が、保有上限枚数を超えない
  def buyFits(p: str, n: int, receivedIn: str): bool =
    and { receivedIn == "販売期間中", open, sold + n <= SALE_LIMIT, held(p) + n <= PERSON_LIMIT }
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：そのチケットに、回答待ちの譲渡の申し出が無い
  def offerFits(t: int, from: str): bool =
    and { open, s.holder.get(t) == from, s.offers.get(t) == Set() }
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した後の保有枚数が、保有上限枚数を超えない
  def limitFits(p: str): bool = open and held(p) + 1 <= PERSON_LIMIT
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
  // チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げようとしたのが譲渡を申し出た人でないか、譲渡の申し出がすでに終わっていれば、プロダクトは取下げを断る。
  // チケットの販売と譲渡の業務知識「譲渡の辞退」：辞退しようとしたのが譲渡の相手でないか、譲渡の申し出がすでに終わっていれば、プロダクトは辞退を断る。
  def stillWaiting(r: Request): bool = s.offers.get(r.ticket).contains(r.offer)
  // 新しい譲渡の申し出の番号。回答待ちの譲渡の申し出も、確定を待つ依頼も指していない番号なら、使い直しても取り違えは起きない。
  // 番号を使い直すので、譲渡の申し出の回数を区切らずに調べられる。
  def freshId(t: int): int = {
    val used = s.offers.get(t).map(o => o.id).union(
      SLOTS.map(i => s.waiting.get(i)).flatten().filter(r => r.ticket == t).map(r => r.offer.id))
    if (not(used.contains(1))) 1 else if (not(used.contains(2))) 2 else 3
  }

  pure val NO_OFFER = { id: 0, from: "", to: "" }
  action hold(i: int, r: Request): bool = all {
    s.waiting.get(i) == Set(), s' = { ...s, waiting: s.waiting.set(i, Set(r)), faults: Set() },
  }
  action readBuy(i: int, p: str, n: int): bool =
    hold(i, { kind: "購入", person: p, count: n, ticket: 0, offer: NO_OFFER, receivedIn: s.phase, okAtRead: buyFits(p, n, s.phase) })
  action readOffer(i: int, t: int, target: str): bool = all {
    s.holder.keys().contains(t), s.holder.get(t) != target,
    val from = s.holder.get(t)
    hold(i, { kind: "譲渡の申し出", person: from, count: 0, ticket: t, offer: { id: 0, from: from, to: target }, receivedIn: "",
      okAtRead: offerFits(t, from) }),
  }
  action readAccept(i: int, t: int): bool = all {
    s.holder.keys().contains(t),
    nondet o = s.offers.get(t).oneOf()
    hold(i, { kind: "譲渡の承諾", person: o.to, count: 0, ticket: t, offer: o, receivedIn: "", okAtRead: limitFits(o.to) }),
  }
  action readEnd(i: int, t: int): bool = all {
    s.holder.keys().contains(t),
    nondet o = s.offers.get(t).oneOf()
    hold(i, { kind: "取下げか辞退", person: "", count: 0, ticket: t, offer: o, receivedIn: "", okAtRead: true }),
  }

  // チケットの販売と譲渡の業務知識「操作」：プロダクトは、操作への答えを決める時点の時刻と枚数で条件を確かめる。
  // チケットの販売と譲渡の永続化「操作の競合」：何人かの操作が重なっても、先に成立した結果を見てから、後の答えを決める。
  def decide(r: Request, rule: Rule): Kept =
    if (r.kind == "購入") {
      val receivedIn = if (rule.ignoreReceived) s.phase else r.receivedIn
      val fits = if (rule.buyAsRead) r.okAtRead else buyFits(r.person, r.count, receivedIn)
      val n = if (fits) r.count else if (rule.part and buyFits(r.person, 1, receivedIn)) 1 else 0
      { holder: (1).to(sold + n).mapBy(t => if (t <= sold) s.holder.get(t) else r.person),
        offers: (1).to(sold + n).mapBy(t => if (t <= sold) s.offers.get(t) else Set()) }
    } else if (r.kind == "譲渡の申し出") {
      val ok = if (rule.offerAsRead) r.okAtRead else offerFits(r.ticket, r.person)
      { holder: s.holder,
        offers: if (ok) s.offers.setBy(r.ticket, os => os.union(Set({ ...r.offer, id: freshId(r.ticket) }))) else s.offers }
    } else if (r.kind == "譲渡の承諾") {
      val fits = if (rule.limitAsRead) r.okAtRead else limitFits(r.person)
      val found = or { rule.offerGone, stillWaiting(r),
        rule.offerByPeople and s.offers.get(r.ticket).exists(o => o.from == r.offer.from and o.to == r.offer.to) }
      { holder: if (fits and found) s.holder.set(r.ticket, r.person) else s.holder,
        offers: if ((fits and found) or rule.endOnRefuse) s.offers.set(r.ticket, Set()) else s.offers }
    } else {
      { holder: s.holder, offers: s.offers.setBy(r.ticket, os => os.exclude(Set(r.offer))) }
    }
  // 確かめ直すことと残すことを、一つの操作で行う。
  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val after = decide(r, rule)
    s' = { ...s, holder: after.holder, offers: after.offers, waiting: s.waiting.set(i, Set()), faults: faultsOf(s, r, after) }
  }
  // チケットの販売と譲渡の業務知識「販売期間の開始」：その時刻ちょうどから、チケットを購入できる。
  action start = all { s.phase == "販売期間の前", s' = { ...s, phase: "販売期間中", faults: Set() } }
  // チケットの販売と譲渡の業務知識「販売期間の終了」：どの譲渡の申し出も終わり、チケットの持ち主は、譲渡を申し出た人のまま替わらない。
  // チケットの販売と譲渡の業務知識「開催の中止による変化」：回答待ちの譲渡の申し出も、すべて終わる。
  action stop = all {
    s.phase != "終了か中止の後",
    s' = { ...s, phase: "終了か中止の後", atStop: Set(s.holder), offers: s.offers.keys().mapBy(_ => Set()), faults: Set() },
  }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet p = PEOPLE.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet t = (1).to(SALE_LIMIT).oneOf()
    any { readBuy(i, p, n), readOffer(i, t, p), readAccept(i, t), readEnd(i, t), confirm(i, rule), start, stop, s' = s }
  }
  action step = stepWith(NOW)

  // ---- 性質 ----
  // 上の操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
  pure def owned(holder: int -> str, p: str): int = holder.keys().filter(t => holder.get(t) == p).size()
  pure def waitsIn(offers: int -> Set[Offer], r: Request): bool = offers.get(r.ticket).exists(o => o.id == r.offer.id)
  // 確定する直前の状態 b に、依頼 r を断る理由があるか。表の「満たさないとき」を一つずつ書く。
  pure def mustRefuse(b: State, r: Request): bool =
    if (r.kind == "購入") or {
      // チケットの販売と譲渡の業務知識「販売期間の開始」：プロダクトは、販売期間の開始時刻より前に受けた購入の申込みを、答えを決める時点が開始時刻以降でも断る。
      r.receivedIn == "販売期間の前",
      // チケットの販売と譲渡の業務知識「販売期間の終了」：販売期間の終了時刻の直前に購入の申込みや譲渡の承諾があっても、プロダクトは答えを決める時点が販売期間の終了時刻以降なら断る。
      b.phase != "販売期間中",
      // チケットの販売と譲渡の業務知識「残り枚数と保有枚数」：プロダクトは、販売枚数からすでに売れた枚数を引いて残り枚数を求める。
      r.count > SALE_LIMIT - b.holder.keys().size(),
      // チケットの販売と譲渡の業務知識「購入」：購入した後の保有枚数が、保有上限枚数を超えない
      r.count + owned(b.holder, r.person) > PERSON_LIMIT }
    else if (r.kind == "譲渡の申し出") or {
      // チケットの販売と譲渡の業務知識「販売期間の終了」：その時刻ちょうどから、購入も譲渡もできない。
      b.phase != "販売期間中",
      // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
      b.holder.get(r.ticket) != r.person,
      // チケットの販売と譲渡の業務知識「譲渡の申し出」：一枚のチケットについて、回答待ちの譲渡の申し出は一つまでである。
      b.offers.get(r.ticket).size() >= 1 }
    else if (r.kind == "譲渡の承諾") or {
      b.phase != "販売期間中",
      // チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げると譲渡の申し出は終わり、譲渡の相手はもう承諾できない。
      not(waitsIn(b.offers, r)),
      // チケットの販売と譲渡の業務知識「譲渡の承諾」：譲渡の承諾後の保有枚数が保有上限枚数を超える場合、プロダクトは譲渡の承諾を断る。
      owned(b.holder, r.person) >= PERSON_LIMIT }
    else not(waitsIn(b.offers, r))
  // 依頼 r が求めた変化が、確定の前 b と後 a の間に起きたか。
  pure def happened(b: State, r: Request, a: Kept): bool =
    if (r.kind == "購入") a.holder.keys().size() > b.holder.keys().size()
    else if (r.kind == "譲渡の申し出") a.offers.get(r.ticket).exists(o =>
      o.from == r.person and o.to == r.offer.to and b.offers.get(r.ticket).forall(x => x.id != o.id))
    else if (r.kind == "譲渡の承諾") b.holder.get(r.ticket) != r.person and a.holder.get(r.ticket) == r.person
    else waitsIn(b.offers, r) and not(waitsIn(a.offers, r))
  pure def faultsOf(b: State, r: Request, a: Kept): Set[str] = {
    val done = happened(b, r, a)
    val increase = a.holder.keys().size() - b.holder.keys().size()
    Set(
      { name: "条件がそろっているのに断った", is: not(mustRefuse(b, r)) and not(done) },
      { name: "条件が欠けているのに成立した", is: mustRefuse(b, r) and done },
      { name: "申し込んだ枚数の一部だけが売れた", is: r.kind == "購入" and increase != 0 and increase != r.count },
      { name: "承諾された譲渡の申し出が無いのに持ち主が替わった", is: b.holder.keys().exists(t => a.holder.get(t) != b.holder.get(t)
        and not(r.kind == "譲渡の承諾" and r.ticket == t and waitsIn(b.offers, r))) },
      { name: "断ったのに持ち主か譲渡の申し出が変わった", is: not(done) and (a.holder != b.holder or a.offers != b.offers) },
    ).filter(x => x.is).map(x => x.name)
  }

  // チケットの販売と譲渡の業務知識「常に成り立つ条件」：売れた枚数は、そのチケット種別の販売枚数を超えない。
  val soldWithinLimit = s.holder.keys().size() <= SALE_LIMIT
  // チケットの販売と譲渡の業務知識「常に成り立つ条件」：一人の保有枚数は、そのチケット種別の保有上限枚数を超えない。
  val heldWithinLimit = PEOPLE.forall(p => owned(s.holder, p) <= PERSON_LIMIT)
  // チケットの販売と譲渡の業務知識「常に成り立つ条件」：販売期間が終わった後は、持ち主が替わらない。
  // チケットの販売と譲渡の業務知識「販売期間の終了」：その時刻ちょうどから、購入も譲渡もできない。
  // チケットの販売と譲渡の業務知識「開催の中止による変化」：主催者が開場時刻より前に開催を中止すると、販売期間が残っていても、だれも購入や譲渡ができなくなる。
  // チケットの販売と譲渡の業務知識「開催の中止による変化」：回答待ちの譲渡の申し出も、すべて終わる。
  val nothingAfterStop = s.atStop.forall(h => h == s.holder and s.offers.keys().forall(t => s.offers.get(t) == Set()))
  // チケットの販売と譲渡の業務知識「購入」：購入の申込みどおりに購入すると残り枚数か保有上限枚数を超える場合、プロダクトは一枚も売らない。
  val allOrNothing = not(s.faults.contains("申し込んだ枚数の一部だけが売れた"))
  // チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：チケットの持ち主が替わるのは、承諾されたときだけである。
  // チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：同じ人にもう一度譲渡したいときも、持ち主は新しく譲渡を申し出る。
  val onlyByOffer = not(s.faults.contains("承諾された譲渡の申し出が無いのに持ち主が替わった"))
  // チケットの販売と譲渡の業務知識「譲渡の申し出」：一枚のチケットについて、回答待ちの譲渡の申し出は一つまでである。
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
  val oneOfferByHolder = s.offers.keys().forall(t => and {
    s.offers.get(t).size() <= 1, s.offers.get(t).forall(o => o.from == s.holder.get(t)) })

  // 次の三つの文を、二つの性質に分けて調べる。条件をすべて満たせば断らないことと、一つでも満たさなければ成立させないことである。
  // チケットの販売と譲渡の業務知識「購入」：プロダクトは、購入の申込みが表の五つの条件をすべて満たせば、申し込まれた枚数の全部をチケット種別の価格で売る。
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：プロダクトは次の五つを確かめ、すべて満たせば、譲渡の申し出を譲渡の相手に伝え、回答を待つ。
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：すべて満たせば、プロダクトは譲渡の相手をチケットの持ち主にする。
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに成立した"))
  // チケットの販売と譲渡の業務知識「操作」：プロダクトは、操作を断ったとき、残り枚数やだれの保有枚数も変えない。
  // チケットの販売と譲渡の業務知識「操作」：回答待ちの譲渡の申し出も変えない。
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：譲渡の申し出は回答待ちのまま残る。
  val offerKeptOnRefusal = not(s.faults.contains("断ったのに持ち主か譲渡の申し出が変わった"))

  action bought(i: int, p: str, n: int): bool = readBuy(i, p, n).then(confirm(i, NOW))
  action offered(i: int, t: int, target: str): bool = readOffer(i, t, target).then(confirm(i, NOW))
  run boughtThenGivenTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1)).then(confirm(1, NOW))
      .expect(s.holder == Map(1 -> "譲渡の相手B") and s.offers.get(1) == Set())
  run withdrawnThenOfferedTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readEnd(1, 1)).then(confirm(1, NOW))
      .then(offered(1, 1, "譲渡の相手C"))
      .expect(s.offers.get(1).map(o => o.to) == Set("譲渡の相手C") and s.holder.get(1) == "購入者A")
  run bothReadLastOneTest =
    init.then(start).then(bought(1, "購入者A", 2)).then(readBuy(1, "譲渡の相手B", 1)).then(readBuy(2, "譲渡の相手C", 1))
      .expect(SLOTS.forall(i => s.waiting.get(i).forall(r => r.okAtRead)))
      .then(confirm(1, NOW)).then(confirm(2, NOW))
      .expect(sold == SALE_LIMIT and held("譲渡の相手C") == 0)
  run acceptMeetsWithdrawTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1)).then(readEnd(2, 1))
      .then(confirm(2, NOW)).expect(s.offers.get(1) == Set() and s.waiting.get(1) != Set())
      .then(confirm(1, NOW)).expect(s.holder.get(1) == "購入者A")
  run stoppedWhileWaitingTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1)).then(stop)
      .then(confirm(1, NOW)).expect(s.holder.get(1) == "購入者A" and s.offers.get(1) == Set())
  // 保有上限枚数のために断られた人が、自分の一枚を譲渡してから、同じ譲渡の申し出を承諾する。
  run acceptAfterMakingRoomTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(bought(1, "譲渡の相手B", 2)).then(offered(1, 1, "譲渡の相手B"))
      .then(readAccept(1, 1)).then(confirm(1, NOW)).expect(s.holder.get(1) == "購入者A" and s.offers.get(1) != Set())
      .then(offered(1, 2, "譲渡の相手C")).then(readAccept(1, 2)).then(confirm(1, NOW))
      .then(readAccept(1, 1)).then(confirm(1, NOW)).expect(s.holder.get(1) == "譲渡の相手B")
  // 取り下げてから、同じ譲渡の相手にもう一度申し出る。前の譲渡の申し出への承諾が、その後に確定する。
  run staleAcceptTest =
    init.then(start).then(bought(1, "購入者A", 1)).then(offered(1, 1, "譲渡の相手B")).then(readAccept(1, 1)).then(readEnd(2, 1))
      .then(confirm(2, NOW)).then(offered(2, 1, "譲渡の相手B")).then(confirm(1, NOW))
      .expect(s.holder.get(1) == "購入者A" and s.offers.get(1).map(o => o.to) == Set("譲渡の相手B"))
      .then(readAccept(1, 1)).then(confirm(1, NOW)).expect(s.holder.get(1) == "譲渡の相手B")
  run beforeStartRefusedTest = init.then(bought(1, "購入者A", 1)).expect(sold == 0)
  // 販売期間の開始時刻より前に受けた購入の申込みは、始まった後に答えを決めても断る。
  run receivedBeforeStartTest = init.then(readBuy(1, "購入者A", 1)).then(start).then(confirm(1, NOW)).expect(sold == 0)
    .then(bought(1, "購入者A", 1)).expect(sold == 1)
}
