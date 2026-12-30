// 三枚まで売れる開催で、発売・購入・譲渡の申し出・譲渡の承諾・入場の依頼一件と、中止の依頼一件が重なる。
// 検証する資料：開催の中止の業務連携、チケット種別の業務知識、チケットの販売と譲渡の業務知識、入場の業務知識。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// チケット種別は二つある。1,000円のチケット種別Aは発売してあり、1,500円のチケット種別Bはまだ発売していない。販売期間が終わってから開場する。
module cancel_overlap {
  // 譲渡の相手Bは、購入もする。
  pure val PEOPLE = Set("購入者A", "譲渡の相手B")
  pure val KINDS = Set("チケット種別A", "チケット種別B")
  pure def price(k: str): int = if (k == "チケット種別A") 1000 else 1500

  // kind は「発売」「購入」「譲渡の申し出」「譲渡の承諾」「入場」。ticketType は、購入するチケット種別。ticket は、譲渡か入場のチケット。使わないところは "" と 0 にする。
  // person は、その操作をする人。譲渡を申し出る時だけは、譲渡の相手を表す。
  type Request = { kind: str, person: str, ticketType: str, ticket: int, okAtRead: bool }
  type Ticket = { ticketType: str, buyer: str, holder: str, paid: int }
  // 中止で止まるもの。waitingOffers は、チケットごとの、回答待ちの譲渡の申し出の相手。
  type Frozen = { released: Set[str], tickets: int -> Ticket, waitingOffers: int -> Set[str] }
  type Cancel = { phase: str, reason: str }     // 中止した時期と理由
  type CancelRequest = { byOrganizer: bool, reason: str, okAtRead: bool, seen: Set[int] }
  // 中止の依頼への答え。answer は「中止した」「中止済み」「断った」。shown は、答えで示した中止の記録。
  type Reply = { byOrganizer: bool, answer: str, shown: Set[Cancel] }
  type State = {
    limit: int,                          // 調べる枚数の上限
    now: Frozen,
    entered: Set[int],
    phase: str,                          // 「販売期間中」「販売期間の終了後」「開場時刻の後」
    cancel: Set[Cancel],                 // 中止の記録。中止していなければ空
    refund: str -> int,                  // 一人ずつへの返金額
    waiting: Set[Request],               // 確定を待つ依頼
    cancelWaiting: Set[CancelRequest],   // 確定を待つ中止の依頼と、読んだ時に売れていたチケット
    atCancel: Set[Frozen],               // 検査用。最初に中止した時の姿
    replied: Set[Reply],                 // 直前の操作が中止の確定なら、その答え
    faults: Set[str],                    // 検査用。直前の確定の前と後を比べて見つけた、決まりと違う結果
  }
  // 条件を外す所。
  type Rule = {
    blind: Set[str],   // ここに入る種類の依頼は、確定する時に中止を確かめない
    stopEarly: bool,   // 中止を依頼しただけで、ほかの依頼を断る
    late: bool,        // 中止を、開場前かを確かめ直さずに成立させる
    twice: bool,       // 中止した開催を、もう一度中止できる
    refuseTwice: bool, // 中止した開催の、二度目の中止を断る
    showNew: bool,     // 二度目の中止に、二度目に書かれた理由を示す
    anyone: bool,      // 主催者でない人も中止できる
    noReason: bool,    // 理由が無くても中止できる
    keepOffers: bool,  // 中止しても、回答待ちの譲渡の申し出を終わらせない
    oldList: bool,     // 中止を依頼した時の一覧で、返金額を決める
    toHolder: bool,    // 持ち主へ返す
    flat: bool,        // どのチケットも1,000円として返す
  }
  pure val NOW = { blind: Set(), stopEarly: false, late: false, twice: false, refuseTwice: false, showNew: false, anyone: false,
    noReason: false, keepOffers: false, oldList: false, toHolder: false, flat: false }
  var s: State

  pure def start(limit: int): State = { limit: limit, now: { released: Set("チケット種別A"), tickets: Map(), waitingOffers: Map() }, entered: Set(), phase: "販売期間中",
    cancel: Set(), refund: PEOPLE.mapBy(_ => 0), waiting: Set(), cancelWaiting: Set(), atCancel: Set(), replied: Set(), faults: Set() }
  action init = s' = start(2)

  def cancelled = s.cancel != Set()
  // 中止されていないことのほかの条件のうち、時期、発売、持ち主、譲渡の相手で変わるものだけを見る。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別がもう発売されている。
  // チケットの販売と譲渡の業務知識「購入」：申し込まれたチケット種別が発売されている
  // チケットの販売と譲渡の業務知識「購入」：販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：そのチケットに、回答待ちの譲渡の申し出が無い
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡の相手が、譲渡を申し出た人とは別の人である
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
  // 入場の業務知識「入場」：開場時刻になっていて、閉場時刻より前である
  // 入場の業務知識「入場」：示されたのが、持ち主のチケットである。譲渡前のチケットは使えない
  def fits(r: Request): bool =
    if (r.kind == "発売") s.phase == "販売期間中" and not(s.now.released.contains("チケット種別B"))
    else if (r.kind == "購入") s.phase == "販売期間中" and s.now.released.contains(r.ticketType)
    else if (r.kind == "譲渡の申し出") and { s.phase == "販売期間中", s.now.waitingOffers.get(r.ticket) == Set(),
      s.now.tickets.get(r.ticket).holder != r.person }
    else if (r.kind == "譲渡の承諾") s.phase == "販売期間中" and s.now.waitingOffers.get(r.ticket).contains(r.person)
    else s.phase == "開場時刻の後" and s.now.tickets.get(r.ticket).holder == r.person and not(s.entered.contains(r.ticket))
  // 依頼は、条件がそろう前にも、中止の後にも届く。limit 枚が売れた後の購入の依頼は始めない。
  action read(kind: str, person: str, ticketType: str, ticket: int): bool = {
    val r = { kind: kind, person: person, ticketType: ticketType, ticket: ticket, okAtRead: false }
    all { s.waiting == Set(), kind == "購入" implies s.now.tickets.keys().size() < s.limit,
      s' = { ...s, replied: Set(), faults: Set(), waiting: Set({ ...r, okAtRead: fits(r) and not(cancelled) }) } }
  }
  // 読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // 開催の中止の業務連携「中止より前に成立した購入と譲渡は残り、中止より後の操作は断る」：プロダクトは、購入や譲渡の承諾の答えを決める時点で開催の中止が成立しているかを確かめる。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催が中止されている
  // チケットの販売と譲渡の業務知識「購入」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：開催が中止されていない
  // 入場の業務知識「入場」：主催者が開催を中止していない
  action confirm(rule: Rule): bool = {
    nondet r = s.waiting.oneOf()
    // 中止すると回答待ちが無くなるので、譲渡の承諾で中止を確かめないとは、読んだ時の回答待ちで答えることである。
    val ok = if (rule.blind.contains(r.kind)) fits(r) or (r.kind == "譲渡の承諾" and r.okAtRead)
      else and { fits(r), not(cancelled), not(rule.stopEarly) or s.cancelWaiting == Set() }
    val t = s.now.tickets.keys().size() + 1
    val rest = { ...s, waiting: Set(), replied: Set(), faults: Set() }
    val after = if (not(ok)) rest
      else if (r.kind == "発売") { ...rest, now: { ...s.now, released: KINDS } }
      // チケットの販売と譲渡の業務知識「購入」：プロダクトは、購入の申込みが表の五つの条件をすべて満たせば、申し込まれた枚数の全部をチケット種別の価格で売る。
      else if (r.kind == "購入") { ...rest, now: { ...s.now, waitingOffers: s.now.waitingOffers.put(t, Set()),
        tickets: s.now.tickets.put(t, { ticketType: r.ticketType, buyer: r.person, holder: r.person, paid: price(r.ticketType) }) } }
      else if (r.kind == "譲渡の申し出") { ...rest, now: { ...s.now, waitingOffers: s.now.waitingOffers.set(r.ticket, Set(r.person)) } }
      else if (r.kind == "譲渡の承諾") { ...rest, now: { ...s.now, waitingOffers: s.now.waitingOffers.set(r.ticket, Set()),
        tickets: s.now.tickets.setBy(r.ticket, x => { ...x, holder: r.person }) } }
      else { ...rest, entered: s.entered.union(Set(r.ticket)) }
    s' = { ...after, faults: faultsOf(s, r, after) }
  }
  def noOffers = s.now.tickets.keys().mapBy(_ => Set())
  // チケット種別の業務知識「入場」：主催者は、販売期間の終了時刻を、開場時刻より前に決める。
  // チケットの販売と譲渡の業務知識「販売期間の終了」：どの譲渡の申し出も終わり、チケットの持ち主は、譲渡を申し出た人のまま替わらない。
  action nextPhase = all {
    s.phase != "開場時刻の後", s' = { ...s, phase: if (s.phase == "販売期間中") "販売期間の終了後" else "開場時刻の後",
      now: { ...s.now, waitingOffers: if (cancelled) s.now.waitingOffers else noOffers }, replied: Set(), faults: Set() },
  }
  // 開催を中止する。
  // 開催の中止の業務連携「中止の条件」：中止を申し出たのが、その開催の主催者である
  // 開催の中止の業務連携「中止の条件」：中止の理由が書かれている
  // 開催の中止の業務連携「中止の条件」：まだ開場時刻になっていない
  // 開催の中止の業務連携「連携する事実と識別方法」：一つの開催で中止が成立するのは一度だけである。
  def canCancel(byOrganizer: bool, reason: str, rule: Rule): bool = and {
    byOrganizer or rule.anyone, reason != "" or rule.noReason, s.phase != "開場時刻の後", not(cancelled) or rule.twice,
  }
  action readCancel(byOrganizer: bool, reason: str): bool = all {
    s.cancelWaiting == Set(),
    s' = { ...s, replied: Set(), faults: Set(), cancelWaiting: Set({ byOrganizer: byOrganizer, reason: reason,
      okAtRead: canCancel(byOrganizer, reason, NOW), seen: s.now.tickets.keys() }) },
  }
  // 中止の依頼も、読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // 開催の中止の業務連携「返金の相手と額」：開催の中止が成立すると、プロダクトは、それまでに売れたチケット一枚ごとに、購入者へ払った額の全額を返すと決める。
  // 開催の中止の業務連携「中止の条件」：主催者が中止された開催をもう一度中止しようとすると、プロダクトは中止済みと答える。
  // チケットの販売と譲渡の業務知識「開催の中止による変化」：回答待ちの譲渡の申し出も、すべて終わる。
  action confirmCancel(rule: Rule): bool = {
    nondet c = s.cancelWaiting.oneOf()
    val so = and { cancelled, c.byOrganizer, not(rule.twice), not(rule.refuseTwice) }
    val ok = not(so) and (if (rule.late) c.okAtRead else canCancel(c.byOrganizer, c.reason, rule))
    val list = if (rule.oldList) c.seen else s.now.tickets.keys()
    val rest = { ...s, cancelWaiting: Set(), faults: Set() }
    val stopped = { ...s.now, waitingOffers: if (rule.keepOffers) s.now.waitingOffers else noOffers }
    val after = if (not(ok)) rest else { ...rest, now: stopped, cancel: Set({ phase: s.phase, reason: c.reason }),
      atCancel: if (cancelled) s.atCancel else Set(stopped),
      refund: PEOPLE.mapBy(p => list.fold(0, (sum, t) =>
        if ((if (rule.toHolder) s.now.tickets.get(t).holder else s.now.tickets.get(t).buyer) == p)
          sum + (if (rule.flat) 1000 else s.now.tickets.get(t).paid) else sum)) }
    // 開催の中止の業務連携「中止の条件」：プロダクトは、すでに記録された中止の時刻と中止の理由を示す。
    val shown = if (rule.showNew) s.cancel.map(x => { ...x, reason: c.reason }) else s.cancel
    val answer = if (so) "中止済み" else if (ok) "中止した" else "断った"
    s' = { ...after, replied: Set({ byOrganizer: c.byOrganizer, answer: answer, shown: shown }), faults: cancelFaults(s, c, answer, after) }
  }

  action stepWith(rule: Rule): bool = {
    nondet p = PEOPLE.oneOf()
    nondet k = KINDS.oneOf()
    nondet t = Set(1, 2).oneOf()
    nondet what = Set("譲渡の申し出", "譲渡の承諾", "入場").oneOf()
    // 主催者の依頼は、理由が無いものと、違う二つの理由のもの。主催者でない人の依頼は、理由があるもの。
    nondet c = Set((true, ""), (true, "荒天"), (true, "会場の都合"), (false, "荒天")).oneOf()
    any {
      read("発売", "", "", 0), read("購入", p, k, 0), all { s.now.tickets.keys().contains(t), read(what, p, "", t) },
      confirm(rule), nextPhase, readCancel(c._1, c._2), confirmCancel(rule), s' = s,
    }
  }
  action step = stepWith(NOW)

  // ---- 性質 ----
  // 上の操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
  // 確定する直前の状態 b に、依頼 r を断る理由があるか。
  pure def mustRefuse(b: State, r: Request): bool = or {
    // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。チケットの持ち主は替わらず、入場も認められない。
    // 開催の中止の業務連携「出来事と業務への影響」：購入、譲渡の申し出、譲渡の承諾を断る。
    b.cancel.size() > 0,
    // 販売期間が終わると、発売も購入も譲渡もできない。
    r.kind != "入場" and Set("販売期間の終了後", "開場時刻の後").contains(b.phase),
    r.kind == "発売" and b.now.released == Set("チケット種別A", "チケット種別B"),
    r.kind == "購入" and r.ticketType == "チケット種別B" and b.now.released == Set("チケット種別A"),
    r.kind == "譲渡の申し出" and (b.now.waitingOffers.get(r.ticket).size() > 0 or b.now.tickets.get(r.ticket).holder == r.person),
    r.kind == "譲渡の承諾" and b.now.waitingOffers.get(r.ticket) != Set(r.person),
    r.kind == "入場" and (b.phase != "開場時刻の後" or b.now.tickets.get(r.ticket).holder != r.person or b.entered.contains(r.ticket)),
  }
  pure def faultsOf(b: State, r: Request, after: State): Set[str] = {
    val changed = after.now != b.now or after.entered != b.entered
    Set(
      { name: "条件がそろっているのに、断った", is: not(mustRefuse(b, r)) and not(changed) },
      { name: "条件が欠けているのに、成立した", is: mustRefuse(b, r) and changed },
    ).filter(f => f.is).map(f => f.name)
  }
  // 中止の依頼 c への答え answer と、確定した後の状態 after を、確定する直前の状態 b と比べる。
  pure def cancelFaults(b: State, c: CancelRequest, answer: str, after: State): Set[str] = {
    val same = after.cancel == b.cancel and after.refund == b.refund and after.now == b.now
    val so = c.byOrganizer and b.cancel.size() == 1
    // 開催の中止の業務連携「中止の条件」：主催者の知らないうちに、催しが無くなってしまう
    // 開催の中止の業務連携「中止の条件」：購入者が、なぜ行けなくなったのかを知れない
    // 開催の中止の業務連携「中止の条件」：すでに入場した来場者がいるかもしれない。使われたチケットの代金まで返すことになる
    val refuses = not(c.byOrganizer) or not(Set("荒天", "会場の都合").contains(c.reason)) or b.phase == "開場時刻の後"
    Set(
      { name: "中止済みなのに、記録を変えた", is: so and not(same) },
      { name: "条件がそろっているのに、断った", is: not(so) and not(refuses) and (answer != "中止した" or after.cancel != Set({ phase: b.phase, reason: c.reason })) },
      { name: "条件が欠けているのに、成立した", is: not(so) and refuses and (answer != "断った" or not(same)) },
    ).filter(f => f.is).map(f => f.name)
  }
  // ある人が、チケット種別の価格で払った額の合計。
  // チケット種別の業務知識「開催の中止」：払った額は、主催者がチケット種別に設定した価格で決まる。
  def spent(p: str): int = {
    val mine = s.now.tickets.keys().filter(t => s.now.tickets.get(t).buyer == p)
    1000 * mine.filter(t => s.now.tickets.get(t).ticketType == "チケット種別A").size() + 1500 * mine.filter(t => s.now.tickets.get(t).ticketType == "チケット種別B").size()
  }

  // 開催の中止の業務連携「返金額の内訳と返金期限」：購入者ごとの返金額は、その購入者がその開催のチケットに払った額の合計である。
  // 開催の中止の業務連携「返金額の内訳と返金期限」：代金を払っていない人への返金額は0円である。
  val refundEqualsPaid = cancelled implies PEOPLE.forall(p => s.refund.get(p) == spent(p))
  // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。チケットの持ち主は替わらず、入場も認められない。
  // 開催の中止の業務連携「出来事と業務への影響」：購入者と持ち主は変わらない
  val frozenAfterCancel = s.atCancel.forall(f => f == s.now)
  // 開催の中止の業務連携「出来事と業務への影響」：回答待ちの譲渡の申し出は終わる。
  val offersEndAtCancel = cancelled implies s.now.waitingOffers.keys().forall(t => s.now.waitingOffers.get(t) == Set())
  // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。チケットの持ち主は替わらず、入場も認められない。
  val nobodyEntered = cancelled implies s.entered == Set()
  // 次の文を、二つの性質に分けて調べる。条件をすべて満たせば断らないことと、一つでも満たさなければ成立させないことである。
  // 開催の中止の業務連携「中止の条件」：プロダクトは、表の三つの条件を満たせば、開催の中止を成立させる。一つでも満たさなければ、開催の中止を断り、開催を変えない。
  // 発売、購入、譲渡の申し出、譲渡の承諾、入場にも、同じ二つの性質を調べる。
  // 開催の中止の業務連携「中止より前に成立した購入と譲渡は残り、中止より後の操作は断る」：プロダクトは、購入や譲渡の承諾の答えを決める時点で開催の中止が成立しているかを確かめる。
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに、断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに、成立した"))
  // 開催の中止の業務連携「中止の条件」：主催者が中止された開催をもう一度中止しようとすると、プロダクトは中止済みと答える。
  // 開催の中止の業務連携「中止の条件」：プロダクトは、すでに記録された中止の時刻と中止の理由を示す。
  // 状態に残した答えを、残っている中止の記録と比べる。中止された開催で、いま中止したのでなければ、主催者への答えは一つしかない。
  val sameAnswer = s.replied.forall(x => (x.byOrganizer and cancelled and x.answer != "中止した") implies (x.answer == "中止済み" and x.shown == s.cancel))
  // 開催の中止の業務連携「連携する事実と識別方法」：一つの開催で中止が成立するのは一度だけである。
  // 開催の中止の業務連携「中止の条件」：中止の時刻、中止の理由、返金額は変えない。開場時刻が過ぎた後でも、主催者が前と違う理由を書いていても、同じである。
  val cancelKept = not(s.faults.contains("中止済みなのに、記録を変えた"))

  action beginThree = s' = start(3)
  action bought(p: str, k: str): bool = read("購入", p, k, 0).then(confirm(NOW))
  action releasedB = read("発売", "", "", 0).then(confirm(NOW))
  action done(k: str, p: str, t: int): bool = read(k, p, "", t).then(confirm(NOW))
  action cancelFor(reason: str): bool = readCancel(true, reason).then(confirmCancel(NOW))
  run givenThenCancelledTest =
    init.then(bought("購入者A", "チケット種別A")).then(done("譲渡の申し出", "譲渡の相手B", 1)).then(done("譲渡の承諾", "譲渡の相手B", 1))
      .then(cancelFor("荒天")).expect(s.refund == Map("購入者A" -> 1000, "譲渡の相手B" -> 0) and s.now.tickets.get(1).holder == "譲渡の相手B")
  // 同じチケット種別を二枚購入した人と、違うチケット種別を一枚ずつ購入した人への返金額は、払った額の合計である。
  run sameTypeTwiceTest = init.then(bought("購入者A", "チケット種別A")).then(bought("購入者A", "チケット種別A")).then(cancelFor("荒天"))
    .expect(s.refund.get("購入者A") == 2000)
  run twoTypesTest = init.then(releasedB).then(bought("購入者A", "チケット種別B")).then(bought("購入者A", "チケット種別A")).then(cancelFor("荒天"))
    .expect(s.refund.get("購入者A") == 2500)
  // 1,000円の二枚と、1,500円の一枚を購入した人に、3,500円を返す。
  run threeTicketsTest = beginThree.then(releasedB).then(bought("購入者A", "チケット種別A")).then(bought("購入者A", "チケット種別A"))
    .then(bought("購入者A", "チケット種別B")).then(cancelFor("荒天")).expect(s.refund.get("購入者A") == 3500 and s.faults == Set())
  run enteredWithoutCancelTest =
    init.then(bought("購入者A", "チケット種別A")).then(nextPhase).then(nextPhase).then(done("入場", "購入者A", 1))
      .expect(s.entered == Set(1))
  run cancelledAfterSaleEndsTest =
    init.then(bought("購入者A", "チケット種別A")).then(nextPhase).then(cancelFor("荒天")).then(nextPhase).then(done("入場", "購入者A", 1))
      .expect(cancelled and s.entered == Set())
  run buyMeetsCancelTest =
    init.then(bought("購入者A", "チケット種別A")).then(readCancel(true, "荒天")).then(read("購入", "譲渡の相手B", "チケット種別A", 0))
      .then(confirmCancel(NOW)).expect(cancelled and s.waiting.forall(r => r.okAtRead))
      .then(confirm(NOW)).expect(s.now.tickets.keys() == Set(1) and refundEqualsPaid)
  run acceptMeetsCancelTest =
    init.then(bought("購入者A", "チケット種別A")).then(done("譲渡の申し出", "譲渡の相手B", 1)).then(read("譲渡の承諾", "譲渡の相手B", "", 1))
      .then(cancelFor("荒天")).expect(s.now.waitingOffers.get(1) == Set() and s.waiting.forall(r => r.okAtRead))
      .then(confirm(NOW)).expect(s.now.tickets.get(1).holder == "購入者A")
  run openMeetsCancelTest =
    init.then(nextPhase).then(readCancel(true, "荒天")).then(nextPhase).then(confirmCancel(NOW)).expect(not(cancelled))
  // 同じ時期に違う理由で届いても、開場した後に届いても、前の中止の時期と理由を示し、記録は変わらない。
  run cancelledTwiceTest =
    init.then(cancelFor("荒天")).then(cancelFor("会場の都合")).expect(s.cancel == Set({ phase: "販売期間中", reason: "荒天" }) and s.replied == Set({ byOrganizer: true, answer: "中止済み", shown: s.cancel }))
      .then(nextPhase).then(nextPhase).then(cancelFor("荒天")).expect(s.cancel == Set({ phase: "販売期間中", reason: "荒天" }) and s.replied == Set({ byOrganizer: true, answer: "中止済み", shown: s.cancel }))
}
