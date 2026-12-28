// 二枚まで売れる開催で、発売・購入・譲渡の申し出・譲渡の承諾・入場の依頼一件と、中止の依頼一件が重なる。
// 検証する資料：開催の中止の業務連携、チケット種別の業務知識、チケットの販売と譲渡の業務知識、入場の業務知識。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 一枚目は1,000円、二枚目は2,000円。販売期間が終わってから開場する。まだ発売していないチケット種別が一つある。
module cancel_overlap {
  pure val PEOPLE = Set("購入者A", "譲渡の相手B")
  // 譲渡の相手Bは、購入もする。
  pure def price(t: int): int = t * 1000

  // kind は「発売」「購入」「譲渡の申し出」「譲渡の承諾」「入場」。発売する時と購入する時の ticket は 0。
  // person は、その操作をする人。譲渡を申し出る時だけは、譲渡の相手を表す。
  type Request = { kind: str, person: str, ticket: int }
  type Ticket = { buyer: str, holder: str }
  // 中止で止まるもの。
  type Frozen = { released: bool, tickets: int -> Ticket, offers: int -> Set[str] }
  type CancelRequest = { byOrganizer: bool, reason: bool, okAtRead: bool, seen: int -> Ticket }
  type State = {
    now: Frozen,                         // 二つめのチケット種別を発売したか、売れたチケット、チケットごとの譲渡の相手
    entered: Set[int],
    phase: str,                          // 「販売期間中」「販売期間の終了後」「開場時刻の後」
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

  action init = s' = { now: { released: false, tickets: Map(), offers: Map() }, entered: Set(), phase: "販売期間中",
    cancelledAt: Set(), firstCancelledAt: Set(), waiting: Set(), cancelWaiting: Set(), paid: PEOPLE.mapBy(_ => 0),
    refund: PEOPLE.mapBy(_ => 0), atCancel: Set(), wrongCancel: false, refusedThoughOk: false, acceptedThoughNot: false,
    refusedThoughSo: false }

  def cancelled = s.cancelledAt != Set()
  // 中止されていないことのほかの条件のうち、時期、持ち主、譲渡の相手で変わるものだけを見る。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別がもう発売されている。
  // チケットの販売と譲渡の業務知識「購入」：購入の申込みを受けた時も、答えを決める時も、販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：そのチケットに、回答待ちの譲渡の申し出が無い
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡の相手が、譲渡を申し出た人とは別の人である
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
  // 入場の業務知識「入場」：開場時刻になっていて、閉場時刻より前である
  // 入場の業務知識「入場」：示されたのが、持ち主のチケットである。譲渡前のチケットは使えない
  def fits(r: Request): bool =
    if (r.kind == "発売") s.phase == "販売期間中" and not(s.now.released)
    else if (r.kind == "購入") s.phase == "販売期間中" and s.now.tickets.keys().size() < 2
    else if (r.kind == "譲渡の申し出") and { s.phase == "販売期間中", s.now.offers.get(r.ticket) == Set(),
      s.now.tickets.get(r.ticket).holder != r.person }
    else if (r.kind == "譲渡の承諾") s.phase == "販売期間中" and s.now.offers.get(r.ticket).contains(r.person)
    else s.phase == "開場時刻の後" and s.now.tickets.get(r.ticket).holder == r.person and not(s.entered.contains(r.ticket))
  // 依頼は、中止の後にも届く。中止済みかは、確定する時に確かめる。
  action read(r: Request): bool = all { s.waiting == Set(), fits(r), s' = { ...s, waiting: Set(r) } }
  // 読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // 開催の中止の業務連携「中止より前に成立した購入と譲渡は残り、中止より後の操作は断る」：プロダクトは、購入や譲渡の承諾の答えを決める時点で開催の中止が成立しているかを確かめる。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催が中止されている
  // チケットの販売と譲渡の業務知識「購入」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：開催が中止されていない
  // 入場の業務知識「入場」：主催者が開催を中止していない
  action confirm(rule: Rule): bool = {
    nondet r = s.waiting.oneOf()
    val ok = and { fits(r), not(cancelled) or rule.blind.contains(r.kind), not(rule.stopEarly) or s.cancelWaiting == Set() }
    val meets = fits(r) and not(cancelled)
    val t = s.now.tickets.keys().size() + 1
    val rest = { ...s, waiting: Set(), refusedThoughOk: s.refusedThoughOk or (meets and not(ok)),
      acceptedThoughNot: s.acceptedThoughNot or (ok and not(meets)) }
    s' = if (not(ok)) rest
      else if (r.kind == "発売") { ...rest, now: { ...s.now, released: true } }
      else if (r.kind == "購入") { ...rest, paid: s.paid.setBy(r.person, x => x + price(t)),
        now: { ...s.now, tickets: s.now.tickets.put(t, { buyer: r.person, holder: r.person }), offers: s.now.offers.put(t, Set()) } }
      else if (r.kind == "譲渡の申し出") { ...rest, now: { ...s.now, offers: s.now.offers.set(r.ticket, Set(r.person)) } }
      else if (r.kind == "譲渡の承諾") { ...rest, now: { ...s.now, offers: s.now.offers.set(r.ticket, Set()),
        tickets: s.now.tickets.setBy(r.ticket, x => { ...x, holder: r.person }) } }
      else { ...rest, entered: s.entered.union(Set(r.ticket)) }
  }
  // チケット種別の業務知識「入場」：主催者は、販売期間の終了時刻を、開場時刻より前に決める。
  action nextPhase = all {
    s.phase != "開場時刻の後", s' = { ...s, phase: if (s.phase == "販売期間中") "販売期間の終了後" else "開場時刻の後" },
  }
  // 開催を中止する。
  // 開催の中止の業務連携「中止の条件」：中止を申し出たのが、その開催の主催者である
  // 開催の中止の業務連携「中止の条件」：中止の理由が書かれている
  // 開催の中止の業務連携「中止の条件」：まだ開場時刻になっていない
  // 開催の中止の業務連携「連携する事実と識別方法」：一つの開催で中止が成立するのは一度だけである。
  def canCancel(byOrganizer: bool, reason: bool, rule: Rule): bool = and {
    byOrganizer or rule.anyone, reason or rule.noReason, s.phase != "開場時刻の後", not(cancelled) or rule.twice,
  }
  action readCancel(byOrganizer: bool, reason: bool): bool = all {
    s.cancelWaiting == Set(),
    s' = { ...s, cancelWaiting: Set({ byOrganizer: byOrganizer, reason: reason,
      okAtRead: canCancel(byOrganizer, reason, NOW), seen: s.now.tickets }) },
  }
  // 中止の依頼も、読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // 開催の中止の業務連携「返金の相手と額」：開催の中止が成立すると、プロダクトは、それまでに売れたチケット一枚ごとに、購入者へ払った額の全額を返すと決める。
  action confirmCancel(rule: Rule): bool = {
    nondet c = s.cancelWaiting.oneOf()
    val meets = canCancel(c.byOrganizer, c.reason, NOW)
    // 開催の中止の業務連携「中止の条件」：主催者が中止された開催をもう一度中止しようとすると、プロダクトは中止済みと答える。
    // 開催の中止の業務連携「中止の条件」：中止の時刻、中止の理由、返金額は変えない。開場時刻が過ぎた後でも、主催者が前と違う理由を書いていても、同じである。
    // もう中止されていれば、断らず、中止した時も返金額も変えない。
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
    nondet k = Set("発売", "購入", "譲渡の申し出", "譲渡の承諾", "入場").oneOf()
    nondet mine = Set(true, false).oneOf()
    nondet reason = Set(true, false).oneOf()
    any {
      all { Set("発売", "購入").contains(k) == (t == 0), read({ kind: k, person: p, ticket: t }) },
      confirm(rule), nextPhase, readCancel(mine, reason), confirmCancel(rule), s' = s,
    }
  }
  action step = stepWith(NOW)

  // 開催の中止の業務連携「返金額の内訳と返金期限」：購入者ごとの返金額は、その購入者がその開催のチケットに払った額の合計である。
  // 開催の中止の業務連携「返金額の内訳と返金期限」：代金を払っていない人への返金額は0円である。
  val refundEqualsPaid = cancelled implies s.refund == s.paid
  // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。チケットの持ち主は替わらず、入場も認められない。
  // 開催の中止の業務連携「出来事と業務への影響」：購入、譲渡の申し出、譲渡の承諾を断る。
  // 開催の中止の業務連携「出来事と業務への影響」：購入者と持ち主は変わらない
  val frozenAfterCancel = s.atCancel.forall(f => f == s.now)
  // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。チケットの持ち主は替わらず、入場も認められない。
  val nobodyEntered = cancelled implies s.entered == Set()
  // 開催の中止の業務連携「中止の条件」：中止を申し出たのが、その開催の主催者である
  // 開催の中止の業務連携「中止の条件」：中止の理由が書かれている
  // 開催の中止の業務連携「中止の条件」：まだ開場時刻になっていない
  val cancelledRightly = not(s.wrongCancel) and not(s.cancelledAt.contains("開場時刻の後"))
  // 開催の中止の業務連携「連携する事実と識別方法」：一つの開催で中止が成立するのは一度だけである。
  // 開催の中止の業務連携「中止の条件」：中止の時刻、中止の理由、返金額は変えない。
  val cancelKept = s.cancelledAt == s.firstCancelledAt
  // 次の文を、二つの性質に分けて調べる。条件をすべて満たせば断らないことと、一つでも満たさなければ成立させないことである。
  // 開催の中止の業務連携「中止の条件」：プロダクトは、表の三つの条件を満たせば、開催の中止を成立させる。一つでも満たさなければ、開催の中止を断り、開催を変えない。
  // 発売、購入、譲渡の申し出、譲渡の承諾、入場にも、同じ二つの性質を調べる。
  // 開催の中止の業務連携「中止より前に成立した購入と譲渡は残り、中止より後の操作は断る」：プロダクトは、購入や譲渡の承諾の答えを決める時点で開催の中止が成立しているかを確かめる。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)
  // 開催の中止の業務連携「中止の条件」：主催者が中止された開催をもう一度中止しようとすると、プロダクトは中止済みと答える。
  // 開催の中止の業務連携「中止の条件」：中止の時刻、中止の理由、返金額は変えない。開場時刻が過ぎた後でも、主催者が前と違う理由を書いていても、同じである。
  val sameAnswer = not(s.refusedThoughSo)

  action done(k: str, p: str, t: int): bool = read({ kind: k, person: p, ticket: t }).then(confirm(NOW))
  action cancel = readCancel(true, true).then(confirmCancel(NOW))
  run givenThenCancelledTest =
    init.then(done("購入", "購入者A", 0)).then(done("譲渡の申し出", "譲渡の相手B", 1)).then(done("譲渡の承諾", "譲渡の相手B", 1))
      .then(cancel).expect(s.refund == Map("購入者A" -> 1000, "譲渡の相手B" -> 0) and s.now.tickets.get(1).holder == "譲渡の相手B")
  run enteredWithoutCancelTest =
    init.then(done("購入", "購入者A", 0)).then(nextPhase).then(nextPhase).then(done("入場", "購入者A", 1))
      .expect(s.entered == Set(1))
  run cancelledAfterSaleEndsTest =
    init.then(done("購入", "購入者A", 0)).then(nextPhase).then(cancel).then(nextPhase).then(done("入場", "購入者A", 1))
      .expect(cancelled and s.entered == Set())
  run buyMeetsCancelTest =
    init.then(done("購入", "購入者A", 0)).then(readCancel(true, true)).then(read({ kind: "購入", person: "譲渡の相手B", ticket: 0 }))
      .then(confirmCancel(NOW)).expect(cancelled and s.waiting != Set())
      .then(confirm(NOW)).expect(s.now.tickets.keys() == Set(1) and refundEqualsPaid)
  run openMeetsCancelTest =
    init.then(nextPhase).then(readCancel(true, true)).then(nextPhase).then(confirmCancel(NOW)).expect(not(cancelled))
  run cancelledTwiceTest =
    init.then(cancel).then(nextPhase).then(nextPhase).then(cancel).expect(s.cancelledAt == Set("販売期間中") and sameAnswer)
}
