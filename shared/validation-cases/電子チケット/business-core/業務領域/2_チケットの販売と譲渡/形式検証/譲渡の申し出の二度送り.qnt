// 一枚のチケットの譲渡の申し出、譲渡の申し出の取下げ、譲渡の承諾、譲渡の辞退が、二度届くか、互いに重なっても、答えが食い違わないかを調べる。
// 検証する資料：チケットの販売と譲渡の業務知識、チケットの販売と譲渡の永続化、チケット種別の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 購入者Aが、チケットを一枚持つ。保有上限枚数は1枚で、譲渡の相手Bは、同じチケット種別の別の一枚を購入し、別の人に譲渡することもある。
module offer_resent {
  pure val PEOPLE = Set("購入者A", "譲渡の相手B", "譲渡の相手C")
  pure val SLOTS = Set(1, 2)
  pure val PERSON_LIMIT = 1
  pure val LAST_OFFER = 2      // これより多く譲渡の申し出があるときは、新しい依頼を始めない

  // answer は「回答待ち」「譲渡の承諾」「譲渡の辞退」「譲渡の申し出の取下げ」。
  type Offer = { giver: str, taker: str, answer: str }
  // kind は「譲渡の申し出」「譲渡の申し出の取下げ」「譲渡の承諾」「譲渡の辞退」。offer は、答える譲渡の申し出の番号。譲渡の申し出では 0。taker は、譲渡の相手。
  type Request = { kind: str, person: str, offer: int, taker: str, soAtRead: bool }
  type State = {
    holder: str,                   // 持ち主
    offers: int -> Offer,
    extra: bool,                   // 譲渡の相手Bが、別の一枚を持っているか
    open: bool,                    // 販売期間中で、中止されていない
    waiting: int -> Set[Request],  // 確定を待つ依頼
    answer: str,                   // 直前の確定への答え。「成立した」「依頼どおりになっている」「断る」。ほかの操作の後は空
    last: Set[(str, str, int, str)],  // 検査用。最後に成立した依頼。その後に持ち主と譲渡の申し出は変わっていない
    faults: Set[str],              // 検査用。確定の前と後を比べて見つけた、決まりと違う結果
  }
  // 条件を外す所。どれも偽で、misread が空なら、いまの決まりである。misread に入る操作は、再送への応答の表を、操作でも性質でも読み違える。
  type Rule = { refuseTwice: bool, asRead: bool, limitFirst: bool, anyGiver: bool, byRowOnly: bool, onSaleFirst: bool, anyTaker: bool, endAfterStop: bool, misread: Set[str] }
  pure val NOW = { refuseTwice: false, asRead: false, limitFirst: false, anyGiver: false, byRowOnly: false, onSaleFirst: false, anyTaker: false, endAfterStop: false, misread: Set() }
  var s: State

  action init = s' = { holder: "購入者A", offers: Map(), extra: false, open: true, waiting: SLOTS.mapBy(_ => Set()), answer: "", last: Set(), faults: Set() }

  def held(p: str): int = (if (s.holder == p) 1 else 0) + (if (s.extra and p == "譲渡の相手B") 1 else 0)
  def waitingOffers = s.offers.keys().filter(o => s.open and s.offers.get(o).answer == "回答待ち")
  // ---- 操作の条件 ----
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：そのチケットに、回答待ちの譲渡の申し出が無い
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡の相手が、譲渡を申し出た人とは別の人である
  // チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げようとしたのが譲渡を申し出た人でないか、譲渡の申し出がすでに終わっていれば、プロダクトは取下げを断る。
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した人への譲渡の申し出が、まだ回答待ちである
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：販売期間中である
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：承諾した後の保有枚数が、保有上限枚数を超えない
  // チケットの販売と譲渡の業務知識「譲渡の辞退」：辞退しようとしたのが譲渡の相手でないか、譲渡の申し出がすでに終わっていれば、プロダクトは辞退を断る。
  def fits(r: Request, rule: Rule): bool =
    if (r.kind == "譲渡の申し出") and { s.open, s.holder == r.person, r.taker != r.person, waitingOffers == Set() }
    else and {
      waitingOffers.contains(r.offer) or (rule.endAfterStop and r.kind != "譲渡の承諾" and s.offers.get(r.offer).answer == "回答待ち"),
      if (r.kind == "譲渡の申し出の取下げ") s.holder == r.person else s.offers.get(r.offer).taker == r.person,
      r.kind == "譲渡の承諾" implies held(r.person) + 1 <= PERSON_LIMIT }
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：持ち主が依頼していて、そのチケットに、同じ譲渡の相手への、回答待ちの譲渡の申し出がある
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：持ち主が依頼していて、その譲渡の申し出が、もう取り下げられている
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：譲渡の相手が依頼していて、その譲渡の申し出が、もう承諾されている
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：譲渡の相手が依頼していて、その譲渡の申し出が、もう辞退されている
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：取り下げた人がもう持ち主でなければ、同じ取下げが届いても断る。
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：販売期間の終了か開催の中止の後は、回答待ちの譲渡の申し出が無いので、同じ譲渡の申し出が届いても断る。
  def isSo(r: Request, rule: Rule): bool =
    if (r.kind == "譲渡の申し出") s.holder == r.person and s.offers.keys().exists(o => and { s.offers.get(o).answer == "回答待ち",
      s.open or rule.byRowOnly, rule.anyTaker or s.offers.get(o).taker == r.taker })
    else s.offers.get(r.offer).answer == r.kind and
      (if (r.kind == "譲渡の申し出の取下げ") s.holder == r.person or (rule.anyGiver and s.offers.get(r.offer).giver == r.person)
        else s.offers.get(r.offer).taker == r.person)

  action read(i: int, kind: str, person: str, offer: int, taker: str): bool = {
    val r = { kind: kind, person: person, offer: offer, taker: taker, soAtRead: false }
    all { s.waiting.get(i) == Set(), s.offers.keys().size() <= LAST_OFFER,
      s' = { ...s, answer: "", waiting: s.waiting.set(i, Set({ ...r, soAtRead: isSo(r, NOW) })) } }
  }
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：譲渡の承諾では、保有上限枚数より先に、もう承諾したかを確かめる。
  // 依頼どおりになっているかを先に確かめる。確かめ直すことと残すことを、一つの操作で行う。
  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val so = and { not(rule.refuseTwice), not(rule.misread.contains(r.kind)), if (rule.asRead) r.soAtRead else isSo(r, rule),
      not(rule.onSaleFirst and not(s.open)),
      not(rule.limitFirst and r.kind == "譲渡の承諾" and held(r.person) + 1 > PERSON_LIMIT) }
    val ok = not(so) and fits(r, rule)
    val offers = if (not(ok)) s.offers
      else if (r.kind == "譲渡の申し出") s.offers.put(s.offers.keys().size() + 1, { giver: r.person, taker: r.taker, answer: "回答待ち" })
      else s.offers.setBy(r.offer, o => { ...o, answer: r.kind })
    val holder = if (ok and r.kind == "譲渡の承諾") r.person else s.holder
    val reply = if (so) "依頼どおりになっている" else if (ok) "成立した" else "断る"
    s' = { ...s, waiting: s.waiting.set(i, Set()), offers: offers, holder: holder, answer: reply,
      last: if (ok) Set((r.kind, r.person, r.offer, r.taker)) else s.last,
      faults: s.faults.union(faultsOf(s, r, reply, offers, holder, rule.misread)) }
  }
  // 譲渡の相手Bが、別の一枚を購入するか、別の人に譲渡する。
  action extraChanges = all { s.open, s.extra or held("譲渡の相手B") + 1 <= PERSON_LIMIT, s' = { ...s, extra: not(s.extra), answer: "" } }
  action stop = all { s.open, s' = { ...s, open: false, answer: "" } }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet p = PEOPLE.oneOf()
    nondet q = PEOPLE.oneOf()
    nondet k = Set("譲渡の申し出の取下げ", "譲渡の承諾", "譲渡の辞退").oneOf()
    nondet o = (1).to(LAST_OFFER).oneOf()
    any {
      read(i, "譲渡の申し出", p, 0, q),
      all { s.offers.keys().contains(o), read(i, k, p, o, "") },
      confirm(i, rule), extraChanges, stop, s' = s,
    }
  }
  action step = stepWith(NOW)

  // ---- 性質 ----
  // 上の操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
  // 確定する直前の状態 b に、依頼 r を断る理由があるか。
  pure def mustRefuse(b: State, r: Request): bool =
    if (r.kind == "譲渡の申し出") or {
      // チケットの販売と譲渡の業務知識「販売期間の終了」：その時刻ちょうどから、購入も譲渡もできない。
      not(b.open),
      // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
      r.person != b.holder,
      // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡の相手が、譲渡を申し出た人とは別の人である
      r.taker == r.person,
      // チケットの販売と譲渡の業務知識「譲渡の申し出」：一枚のチケットについて、回答待ちの譲渡の申し出は一つまでである。
      b.offers.keys().exists(o => b.offers.get(o).answer == "回答待ち") }
    else or {
      // チケットの販売と譲渡の業務知識「販売期間の終了」：どの譲渡の申し出も終わり、チケットの持ち主は、譲渡を申し出た人のまま替わらない。
      // チケットの販売と譲渡の業務知識「開催の中止による変化」：回答待ちの譲渡の申し出も、すべて終わる。
      not(b.open),
      // チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：終わった譲渡の申し出は、回答待ちに戻らない。
      Set("譲渡の承諾", "譲渡の辞退", "譲渡の申し出の取下げ").contains(b.offers.get(r.offer).answer),
      // チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：譲渡を申し出た人は、譲渡の申し出が回答待ちの間なら、いつでも取り下げられる。
      // チケットの販売と譲渡の業務知識「譲渡の辞退」：譲渡の相手は、譲渡の申し出が回答待ちの間なら、辞退できる。
      r.person != (if (r.kind == "譲渡の申し出の取下げ") b.offers.get(r.offer).giver else b.offers.get(r.offer).taker),
      // チケットの販売と譲渡の業務知識「譲渡の承諾」：譲渡の承諾後の保有枚数が保有上限枚数を超える場合、プロダクトは譲渡の承諾を断る。
      // 譲渡の承諾は、別の一枚を持っていれば断る。保有上限枚数が1枚だからである。
      r.kind == "譲渡の承諾" and b.extra and r.person == "譲渡の相手B" }
  // 確定する直前の状態 b で、依頼 r の望んだ結果がもう成り立っているか。求めることごとに、表の一行を書く。
  pure def alreadySo(b: State, r: Request): bool = or {
    // チケットの販売と譲渡の永続化「譲渡の再送への応答」：持ち主が依頼していて、そのチケットに、同じ譲渡の相手への、回答待ちの譲渡の申し出がある
    and { r.kind == "譲渡の申し出", r.person == b.holder, b.open,
      b.offers.keys().map(o => b.offers.get(o)).contains({ giver: r.person, taker: r.taker, answer: "回答待ち" }) },
    // チケットの販売と譲渡の永続化「譲渡の再送への応答」：持ち主が依頼していて、その譲渡の申し出が、もう取り下げられている
    and { r.kind == "譲渡の申し出の取下げ", r.person == b.holder, b.offers.get(r.offer).answer == "譲渡の申し出の取下げ" },
    // チケットの販売と譲渡の永続化「譲渡の再送への応答」：譲渡の相手が依頼していて、その譲渡の申し出が、もう承諾されている
    and { r.kind == "譲渡の承諾", r.person == b.offers.get(r.offer).taker, b.offers.get(r.offer).answer == "譲渡の承諾" },
    // チケットの販売と譲渡の永続化「譲渡の再送への応答」：譲渡の相手が依頼していて、その譲渡の申し出が、もう辞退されている
    and { r.kind == "譲渡の辞退", r.person == b.offers.get(r.offer).taker, b.offers.get(r.offer).answer == "譲渡の辞退" },
  }
  // reply は依頼 r への答え、offers と holder は確定した後の、譲渡の申し出と持ち主。
  pure def faultsOf(b: State, r: Request, reply: str, offers: int -> Offer, holder: str, misread: Set[str]): Set[str] = {
    val so = alreadySo(b, r) and not(misread.contains(r.kind))
    val changed = offers != b.offers or holder != b.holder
    val added = offers.keys().exclude(b.offers.keys()).map(o => offers.get(o))
    // 依頼が求めた変化が、確定の前と後の間に起きたか。
    val done = if (r.kind == "譲渡の申し出") added == Set({ giver: r.person, taker: r.taker, answer: "回答待ち" }) and holder == b.holder
      else offers.get(r.offer).answer == r.kind and b.offers.get(r.offer).answer != r.kind
        and holder == (if (r.kind == "譲渡の承諾") r.person else b.holder)
    Set(
      { name: "依頼どおりになっているのに断った", is: so and reply == "断る" },
      { name: "そうなっていないのに依頼どおりになっていると答えた", is: not(so) and reply == "依頼どおりになっている" },
      // 販売期間の終了か中止で譲渡の申し出が終わると、譲渡の申し出の再送だけは断る。
      { name: "成立したばかりの依頼がもう一度届いたのに、依頼どおりと答えなかった", is: and { b.last.contains((r.kind, r.person, r.offer, r.taker)),
        b.open or r.kind != "譲渡の申し出", reply != "依頼どおりになっている" } },
      { name: "条件がそろっているのに成立しなかった", is: not(mustRefuse(b, r)) and not(done) },
      { name: "条件が欠けているのに変わった", is: mustRefuse(b, r) and changed },
      { name: "終わった譲渡の申し出が変わった", is: b.offers.keys().exists(o =>
        b.offers.get(o).answer != "回答待ち" and (not(offers.keys().contains(o)) or offers.get(o) != b.offers.get(o))) },
    ).filter(f => f.is).map(f => f.name)
  }

  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 成り立っていれば断らないことと、成り立っていなければ「依頼どおりになっている」と答えないことに分けて調べる。
  val sameAnswer = not(s.faults.contains("依頼どおりになっているのに断った"))
  // 同じ文を、再送への応答の表を使わずに調べる。表の読み違いは、操作と性質が同じように間違うと、sameAnswer では見つからないからである。
  // 成立した依頼は、その後に持ち主も譲渡の申し出も変わっていなければ、望んだ結果が成り立ったままである。
  val resentAnswered = not(s.faults.contains("成立したばかりの依頼がもう一度届いたのに、依頼どおりと答えなかった"))
  val saidOnlyWhenSo = not(s.faults.contains("そうなっていないのに依頼どおりになっていると答えた"))
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：プロダクトは次の五つを確かめ、すべて満たせば、譲渡の申し出を譲渡の相手に伝え、回答を待つ。
  // チケットの販売と譲渡の業務知識「譲渡の承諾」：すべて満たせば、プロダクトは譲渡の相手をチケットの持ち主にする。
  // チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：譲渡を申し出た人は、譲渡の申し出が回答待ちの間なら、いつでも取り下げられる。
  // チケットの販売と譲渡の業務知識「譲渡の辞退」：譲渡の相手は、譲渡の申し出が回答待ちの間なら、辞退できる。
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに成立しなかった"))
  // チケットの販売と譲渡の業務知識「譲渡の申し出の取下げ」：取り下げようとしたのが譲渡を申し出た人でないか、譲渡の申し出がすでに終わっていれば、プロダクトは取下げを断る。
  // チケットの販売と譲渡の業務知識「譲渡の辞退」：辞退しようとしたのが譲渡の相手でないか、譲渡の申し出がすでに終わっていれば、プロダクトは辞退を断る。
  // 譲渡の申し出と譲渡の承諾も、上の五つと四つの条件を一つでも満たさなければ、成立させない。
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに変わった"))
  // チケットの販売と譲渡の業務知識「譲渡の申し出」：一枚のチケットについて、回答待ちの譲渡の申し出は一つまでである。
  // チケットの販売と譲渡の業務知識「譲渡の申し出の操作」：譲渡を申し出たのが、持ち主である
  // 販売期間の終了か中止で終わったものも含む、回答の付いていない譲渡の申し出について調べる。
  val oneOfferByHolder = {
    val left = s.offers.keys().filter(o => s.offers.get(o).answer == "回答待ち")
    left.size() <= 1 and left.forall(o => s.offers.get(o).giver == s.holder)
  }
  // チケットの販売と譲渡の業務知識「譲渡の申し出の終わり方」：終わった譲渡の申し出は、回答待ちに戻らない。
  val answersKept = not(s.faults.contains("終わった譲渡の申し出が変わった"))

  action offered(p: str, q: str): bool = read(1, "譲渡の申し出", p, 0, q).then(confirm(1, NOW))
  action answered(k: str, p: str, o: int): bool = read(1, k, p, o, "").then(confirm(1, NOW))
  run offeredTwiceTest = init.then(offered("購入者A", "譲渡の相手B")).then(offered("購入者A", "譲渡の相手B"))
    .expect(s.offers.keys() == Set(1) and s.answer == "依頼どおりになっている")
  run withdrawnTwiceTest = init.then(offered("購入者A", "譲渡の相手B")).then(answered("譲渡の申し出の取下げ", "購入者A", 1)).then(stop)
    .then(answered("譲渡の申し出の取下げ", "購入者A", 1)).expect(s.offers.get(1).answer == "譲渡の申し出の取下げ" and s.answer == "依頼どおりになっている")
  run declinedTwiceTest = init.then(offered("購入者A", "譲渡の相手B")).then(answered("譲渡の辞退", "譲渡の相手B", 1))
    .then(answered("譲渡の辞退", "譲渡の相手B", 1)).expect(s.offers.get(1).answer == "譲渡の辞退" and s.answer == "依頼どおりになっている")
  // 承諾した人が、保有上限枚数に達していても、販売期間が終わった後でも、同じ答えを返す。
  run acceptedTwiceTest = init.then(offered("購入者A", "譲渡の相手B")).then(answered("譲渡の承諾", "譲渡の相手B", 1)).then(stop)
    .then(answered("譲渡の承諾", "譲渡の相手B", 1)).expect(s.holder == "譲渡の相手B" and s.answer == "依頼どおりになっている")
  run bothReadWaitingTest = init.then(offered("購入者A", "譲渡の相手B")).then(read(1, "譲渡の承諾", "譲渡の相手B", 1, ""))
    .then(read(2, "譲渡の承諾", "譲渡の相手B", 1, "")).expect(SLOTS.forall(i => s.waiting.get(i).forall(r => not(r.soAtRead))))
    .then(confirm(1, NOW)).then(confirm(2, NOW)).expect(s.holder == "譲渡の相手B" and s.answer == "依頼どおりになっている")
  // 取り下げた後に別の申し出で持ち主が替わると、前の持ち主の同じ取下げは断る。
  run withdrawnThenGivenTest = init.then(offered("購入者A", "譲渡の相手B")).then(answered("譲渡の申し出の取下げ", "購入者A", 1))
    .then(offered("購入者A", "譲渡の相手C")).then(answered("譲渡の承諾", "譲渡の相手C", 2)).then(read(1, "譲渡の申し出の取下げ", "購入者A", 1, ""))
    .then(confirm(1, NOW)).expect(s.answer == "断る" and s.faults == Set())
  // 販売期間の終了か中止の後に、同じ譲渡の申し出がもう一度届くと断る。
  run offeredAfterStopTest = init.then(offered("購入者A", "譲渡の相手B")).then(stop).then(read(1, "譲渡の申し出", "購入者A", 0, "譲渡の相手B"))
    .then(confirm(1, NOW)).expect(s.answer == "断る" and s.faults == Set())
  // 販売期間の終了か中止で終わった譲渡の申し出は、取下げも辞退も断る。
  run endAfterStopTest = init.then(offered("購入者A", "譲渡の相手B")).then(stop).then(answered("譲渡の申し出の取下げ", "購入者A", 1))
    .then(answered("譲渡の辞退", "譲渡の相手B", 1)).expect(s.offers.get(1).answer == "回答待ち" and s.holder == "購入者A")
  // 取り下げた後に、前の譲渡の申し出が遅れて届くと、新しい譲渡の申し出になる。取り下げ直せる。
  run lateOfferTest = init.then(read(2, "譲渡の申し出", "購入者A", 0, "譲渡の相手B")).then(offered("購入者A", "譲渡の相手B"))
    .then(answered("譲渡の申し出の取下げ", "購入者A", 1)).then(confirm(2, NOW)).expect(waitingOffers == Set(2))
    .then(answered("譲渡の申し出の取下げ", "購入者A", 2)).expect(waitingOffers == Set())
}
