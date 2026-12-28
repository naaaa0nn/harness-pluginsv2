// 二枚まで売れる開催で、購入・譲渡・入場の求め一件と、中止の求め一件が重なる。
// 一枚目は1,000円、二枚目は2,000円。販売期間が終わってから開場する。
module cancel_overlap {
  pure val PEOPLE = Set("購入者A", "利用者B")
  pure def price(t: int): int = t * 1000

  // kind は「買う」「受け取る」「入る」。買う時の ticket は 0。
  type Request = { kind: str, person: str, ticket: int }
  type Ticket = { buyer: str, holder: str }
  type State = {
    tickets: int -> Ticket,
    entered: Set[int],
    phase: str,                          // 販売中、販売終了、開場
    cancelled: bool,
    waiting: Set[Request],               // 確定を待つ求め
    cancelWaiting: Set[int -> Ticket],   // 中止の求めと、読んだ時のチケットの一覧
    paid: str -> int,                    // 一人ずつが実際に払った額
    refund: str -> int,                  // 一人ずつに返すと決めた額
    atCancel: Set[int -> Ticket],        // 中止が成立した時のチケット
  }
  var s: State

  action init = s' = { tickets: Map(), entered: Set(), phase: "販売中", cancelled: false,
    waiting: Set(), cancelWaiting: Set(), paid: PEOPLE.mapBy(_ => 0),
    refund: PEOPLE.mapBy(_ => 0), atCancel: Set() }

  def timely(r: Request): bool = and {
    s.phase == (if (r.kind == "入る") "開場" else "販売中"),
    r.kind == "買う" implies s.tickets.keys().size() < 2,
    r.kind == "受け取る" implies s.tickets.get(r.ticket).holder != r.person,
    r.kind == "入る" implies s.tickets.get(r.ticket).holder == r.person,
  }
  // 求めは、中止の後にも届く。中止済みかは、確定する時に確かめる。
  action read(r: Request): bool = all {
    s.waiting == Set(), timely(r), s' = { ...s, waiting: Set(r) },
  }
  // blind に入る種類の求めは、確定する時に中止を確かめない。
  action confirm(blind: Set[str]): bool = {
    nondet r = s.waiting.oneOf()
    val ok = timely(r) and (not(s.cancelled) or blind.contains(r.kind))
    val t = s.tickets.keys().size() + 1
    s' = if (not(ok)) { ...s, waiting: Set() }
      else if (r.kind == "買う") { ...s, waiting: Set(),
        tickets: s.tickets.put(t, { buyer: r.person, holder: r.person }),
        paid: s.paid.setBy(r.person, x => x + price(t)) }
      else if (r.kind == "受け取る") { ...s, waiting: Set(),
        tickets: s.tickets.setBy(r.ticket, x => { ...x, holder: r.person }) }
      else { ...s, waiting: Set(), entered: s.entered.union(Set(r.ticket)) }
  }
  action nextPhase = all {
    s.phase != "開場",
    s' = { ...s, phase: if (s.phase == "販売中") "販売終了" else "開場" },
  }
  action readCancel = all {
    s.phase != "開場", not(s.cancelled), s.cancelWaiting == Set(),
    s' = { ...s, cancelWaiting: Set(s.tickets) },
  }
  // late：開場前かを確かめ直さない。oldList：読んだ時の一覧で返す額を決める。toHolder：持ち主へ返す。
  action confirmCancel(late: bool, oldList: bool, toHolder: bool): bool = {
    nondet seen = s.cancelWaiting.oneOf()
    val list = if (oldList) seen else s.tickets
    val ok = late or s.phase != "開場"
    s' = { ...s, cancelWaiting: Set(), cancelled: ok,
      atCancel: if (ok) Set(s.tickets) else Set(),
      refund: if (not(ok)) s.refund else PEOPLE.mapBy(p => list.keys().fold(0, (sum, t) =>
        if ((if (toHolder) list.get(t).holder else list.get(t).buyer) == p) sum + price(t) else sum)) }
  }

  action stepWith(blind: Set[str], late: bool, oldList: bool, toHolder: bool): bool = {
    nondet p = PEOPLE.oneOf()
    nondet t = s.tickets.keys().union(Set(0)).oneOf()
    nondet k = Set("買う", "受け取る", "入る").oneOf()
    any {
      all { (k == "買う") == (t == 0), read({ kind: k, person: p, ticket: t }) },
      confirm(blind), nextPhase, readCancel, confirmCancel(late, oldList, toHolder), s' = s,
    }
  }
  action step = stepWith(Set(), false, false, false)

  val refundEqualsPaid = s.cancelled implies s.refund == s.paid
  val frozenAfterCancel = s.atCancel.forall(tickets => tickets == s.tickets)
  val nobodyEntered = s.cancelled implies s.entered == Set()

  action bought(p: str): bool =
    read({ kind: "買う", person: p, ticket: 0 }).then(confirm(Set()))
  run givenThenCancelledTest =
    init.then(bought("購入者A")).then(read({ kind: "受け取る", person: "利用者B", ticket: 1 })).then(confirm(Set()))
      .then(readCancel).then(confirmCancel(false, false, false))
      .expect(s.refund == Map("購入者A" -> 1000, "利用者B" -> 0) and s.tickets.get(1).holder == "利用者B")
  run enteredWithoutCancelTest =
    init.then(bought("購入者A")).then(nextPhase).then(nextPhase)
      .then(read({ kind: "入る", person: "購入者A", ticket: 1 })).then(confirm(Set())).expect(s.entered == Set(1))
  run buyMeetsCancelTest =
    init.then(bought("購入者A")).then(readCancel).then(read({ kind: "買う", person: "利用者B", ticket: 0 }))
      .then(confirmCancel(false, false, false)).expect(s.cancelled and s.waiting != Set())
      .then(confirm(Set())).expect(s.tickets.keys() == Set(1) and refundEqualsPaid)
}
