// 二枚まで売れる開催で、発売・購入・譲渡の申し出・譲渡の承諾・入場の依頼一件と、中止の依頼一件が重なる。
// 検証する資料：開催の中止の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// 一枚目は1,000円、二枚目は2,000円。販売期間が終わってから開場する。まだ発売していないチケット種別が一つある。
module cancel_overlap {
  pure val PEOPLE = Set("購入者A", "利用者B")
  pure def price(t: int): int = t * 1000

  // kind は「発売する」「買う」「申し出る」「受け取る」「入る」。発売する時と購入する時の ticket は 0。
  // person は、その操作をする人。譲渡を申し出る時だけは、譲渡の相手を表す。
  type Request = { kind: str, person: str, ticket: int }
  type Ticket = { buyer: str, holder: str }
  // 中止で止まるもの。
  type Frozen = { released: bool, tickets: int -> Ticket, offers: int -> Set[str] }
  type CancelRequest = { byOrganizer: bool, reason: bool, okAtRead: bool, seen: int -> Ticket }
  type State = {
    now: Frozen,                         // 二つめのチケット種別を発売したか、売れたチケット、チケットごとの譲渡の相手
    entered: Set[int],
    phase: str,                          // 販売中、販売終了、開場
    cancelledAt: Set[str],               // 中止した時期。中止していなければ空
    firstCancelledAt: Set[str],          // 検査用。最初に中止した時期
    waiting: Set[Request],               // 確定を待つ依頼
    cancelWaiting: Set[CancelRequest],   // 確定を待つ中止の依頼と、読んだ時のチケットの一覧
    paid: str -> int,                    // 一人ずつが実際に払った額
    refund: str -> int,                  // 一人ずつへの返金額
    atCancel: Set[Frozen],               // 検査用。最初に中止した時の姿
    wrongCancel: bool,                   // 検査用。主催者でない人の依頼か、理由の無い依頼で、中止が成立した
    refusedThoughOk: bool,               // 検査用。条件がそろっているのに断った
    acceptedThoughNot: bool,             // 検査用。条件が欠けているのに成立した
    refusedThoughSo: bool,               // 検査用。もう中止されているのに、主催者の中止を断った
  }
  // 条件を外す所。
  type Rule = {
    blind: Set[str],   // ここに入る種類の依頼は、確定する時に中止を確かめない
    stopEarly: bool,   // 中止を依頼しただけで、ほかの依頼を断る
    late: bool,        // 中止を、開場前かを確かめ直さずに成立させる
    twice: bool,       // 中止した開催を、もう一度中止できる
    refuseTwice: bool, // 中止した開催の、二度目の中止を断る
    anyone: bool,      // 主催者でない人も中止できる
    noReason: bool,    // 理由が無くても中止できる
    oldList: bool,     // 中止を依頼した時の一覧で、返金額を決める
    toHolder: bool,    // 持ち主へ返す
  }
  pure val NOW = { blind: Set(), stopEarly: false, late: false, twice: false, refuseTwice: false, anyone: false, noReason: false,
    oldList: false, toHolder: false }
  var s: State

  action init = s' = { now: { released: false, tickets: Map(), offers: Map() }, entered: Set(), phase: "販売中",
    cancelledAt: Set(), firstCancelledAt: Set(), waiting: Set(), cancelWaiting: Set(), paid: PEOPLE.mapBy(_ => 0),
    refund: PEOPLE.mapBy(_ => 0), atCancel: Set(), wrongCancel: false, refusedThoughOk: false, acceptedThoughNot: false,
    refusedThoughSo: false }

  def cancelled = s.cancelledAt != Set()
  // O2〜O6 の事前条件のうち、中止のほかのもの。
  def fits(r: Request): bool =
    if (r.kind == "発売する") s.phase == "販売中" and not(s.now.released)
    else if (r.kind == "買う") s.phase == "販売中" and s.now.tickets.keys().size() < 2
    else if (r.kind == "申し出る") and { s.phase == "販売中", s.now.offers.get(r.ticket) == Set(),
      s.now.tickets.get(r.ticket).holder != r.person }
    else if (r.kind == "受け取る") s.phase == "販売中" and s.now.offers.get(r.ticket).contains(r.person)
    else s.phase == "開場" and s.now.tickets.get(r.ticket).holder == r.person and not(s.entered.contains(r.ticket))
  // 依頼は、中止の後にも届く。中止済みかは、確定する時に確かめる。
  action read(r: Request): bool = all { s.waiting == Set(), fits(r), s' = { ...s, waiting: Set(r) } }
  // 確かめ直すことと残すことを、一歩で行う（P1）。
  action confirm(rule: Rule): bool = {
    nondet r = s.waiting.oneOf()
    val ok = and { fits(r), not(cancelled) or rule.blind.contains(r.kind), not(rule.stopEarly) or s.cancelWaiting == Set() }
    val meets = fits(r) and not(cancelled)
    val t = s.now.tickets.keys().size() + 1
    val rest = { ...s, waiting: Set(), refusedThoughOk: s.refusedThoughOk or (meets and not(ok)),
      acceptedThoughNot: s.acceptedThoughNot or (ok and not(meets)) }
    s' = if (not(ok)) rest
      else if (r.kind == "発売する") { ...rest, now: { ...s.now, released: true } }
      else if (r.kind == "買う") { ...rest, paid: s.paid.setBy(r.person, x => x + price(t)),
        now: { ...s.now, tickets: s.now.tickets.put(t, { buyer: r.person, holder: r.person }), offers: s.now.offers.put(t, Set()) } }
      else if (r.kind == "申し出る") { ...rest, now: { ...s.now, offers: s.now.offers.set(r.ticket, Set(r.person)) } }
      else if (r.kind == "受け取る") { ...rest, now: { ...s.now, offers: s.now.offers.set(r.ticket, Set()),
        tickets: s.now.tickets.setBy(r.ticket, x => { ...x, holder: r.person }) } }
      else { ...rest, entered: s.entered.union(Set(r.ticket)) }
  }
  action nextPhase = all {
    s.phase != "開場", s' = { ...s, phase: if (s.phase == "販売中") "販売終了" else "開場" },
  }
  // O1 開催を中止する。
  def canCancel(byOrganizer: bool, reason: bool, rule: Rule): bool = and {
    byOrganizer or rule.anyone, reason or rule.noReason, s.phase != "開場", not(cancelled) or rule.twice,
  }
  action readCancel(byOrganizer: bool, reason: bool): bool = all {
    s.cancelWaiting == Set(),
    s' = { ...s, cancelWaiting: Set({ byOrganizer: byOrganizer, reason: reason,
      okAtRead: canCancel(byOrganizer, reason, NOW), seen: s.now.tickets }) },
  }
  action confirmCancel(rule: Rule): bool = {
    nondet c = s.cancelWaiting.oneOf()
    val meets = canCancel(c.byOrganizer, c.reason, NOW)
    // もう中止されていれば、断らず、中止した時も返金額も変えない（A3）。
    val isSo = cancelled and c.byOrganizer
    val so = isSo and not(rule.twice) and not(rule.refuseTwice)
    val ok = if (so) false else if (rule.late) c.okAtRead else canCancel(c.byOrganizer, c.reason, rule)
    val list = if (rule.oldList) c.seen else s.now.tickets
    val rest = { ...s, cancelWaiting: Set(), refusedThoughSo: s.refusedThoughSo or (isSo and not(so) and not(ok)),
      refusedThoughOk: s.refusedThoughOk or (meets and not(ok)),
      acceptedThoughNot: s.acceptedThoughNot or (ok and not(meets)) }
    s' = if (not(ok)) rest else { ...rest, cancelledAt: Set(s.phase),
      firstCancelledAt: if (cancelled) s.firstCancelledAt else Set(s.phase),
      atCancel: if (cancelled) s.atCancel else Set(s.now),
      wrongCancel: s.wrongCancel or not(c.byOrganizer) or not(c.reason),
      refund: PEOPLE.mapBy(p => list.keys().fold(0, (sum, t) =>
        if ((if (rule.toHolder) list.get(t).holder else list.get(t).buyer) == p) sum + price(t) else sum)) }
  }

  action stepWith(rule: Rule): bool = {
    nondet p = PEOPLE.oneOf()
    nondet t = s.now.tickets.keys().union(Set(0)).oneOf()
    nondet k = Set("発売する", "買う", "申し出る", "受け取る", "入る").oneOf()
    nondet mine = Set(true, false).oneOf()
    nondet reason = Set(true, false).oneOf()
    any {
      all { Set("発売する", "買う").contains(k) == (t == 0), read({ kind: k, person: p, ticket: t }) },
      confirm(rule), nextPhase, readCancel(mine, reason), confirmCancel(rule), s' = s,
    }
  }
  action step = stepWith(NOW)

  // I1 中止した開催では、一人ずつへの返金額が、その人が払った額と同じである。
  val refundEqualsPaid = cancelled implies s.refund == s.paid
  // I2 中止の後は、発売したチケット種別、売れたチケット、持ち主、譲渡の申し出が変わらない。
  val frozenAfterCancel = s.atCancel.forall(f => f == s.now)
  // I3 中止した開催に、入場は無い。
  val nobodyEntered = cancelled implies s.entered == Set()
  // I4 中止したのは主催者で、理由があり、開場時刻より前である。
  val cancelledRightly = not(s.wrongCancel) and not(s.cancelledAt.contains("開場"))
  // I5 一度中止したら、中止した時は変わらない。
  val cancelKept = s.cancelledAt == s.firstCancelledAt
  // A1 条件がそろえば断らない。A2 条件が欠ければ成立させない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)
  // A3 もう中止されていれば、主催者の中止を断らない。
  val sameAnswer = not(s.refusedThoughSo)

  action done(k: str, p: str, t: int): bool = read({ kind: k, person: p, ticket: t }).then(confirm(NOW))
  action cancel = readCancel(true, true).then(confirmCancel(NOW))
  run givenThenCancelledTest =
    init.then(done("買う", "購入者A", 0)).then(done("申し出る", "利用者B", 1)).then(done("受け取る", "利用者B", 1))
      .then(cancel).expect(s.refund == Map("購入者A" -> 1000, "利用者B" -> 0) and s.now.tickets.get(1).holder == "利用者B")
  run enteredWithoutCancelTest =
    init.then(done("買う", "購入者A", 0)).then(nextPhase).then(nextPhase).then(done("入る", "購入者A", 1))
      .expect(s.entered == Set(1))
  run cancelledAfterSaleEndsTest =
    init.then(done("買う", "購入者A", 0)).then(nextPhase).then(cancel).then(nextPhase).then(done("入る", "購入者A", 1))
      .expect(cancelled and s.entered == Set())
  run buyMeetsCancelTest =
    init.then(done("買う", "購入者A", 0)).then(readCancel(true, true)).then(read({ kind: "買う", person: "利用者B", ticket: 0 }))
      .then(confirmCancel(NOW)).expect(cancelled and s.waiting != Set())
      .then(confirm(NOW)).expect(s.now.tickets.keys() == Set(1) and refundEqualsPaid)
  run openMeetsCancelTest =
    init.then(nextPhase).then(readCancel(true, true)).then(nextPhase).then(confirmCancel(NOW)).expect(not(cancelled))
  run cancelledTwiceTest =
    init.then(cancel).then(nextPhase).then(nextPhase).then(cancel).expect(s.cancelledAt == Set("販売中") and sameAnswer)
}
