// 一枚のチケットの譲渡の申し出、譲渡の申し出の取下げ、譲渡の承諾、譲渡の辞退が、二度届くか、互いに重なっても、答えが食い違わないかを調べる。
// 検証する資料：チケットの販売と譲渡の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// 購入者Aが、チケットを一枚持つ。保有上限枚数は1枚で、利用者Bは、同じチケット種別の別の一枚を購入し、別の人に譲渡することもある。
module offer_resent {
  pure val PEOPLE = Set("購入者A", "利用者B", "利用者C")
  pure val SLOTS = Set(1, 2)
  pure val PERSON_LIMIT = 1
  pure val LAST_OFFER = 2      // これより多く譲渡の申し出があるときは、新しい依頼を始めない

  // answer は「待つ」「受け取り」「辞退」「取下げ」。
  type Offer = { giver: str, taker: str, answer: str }
  // kind は「申し出」「取下げ」「受け取り」「辞退」。offer は、答える譲渡の申し出の番号。譲渡の申し出では 0。taker は、譲渡の相手。
  type Request = { kind: str, person: str, offer: int, taker: str, soAtRead: bool }
  type State = {
    holder: str,                   // 持ち主
    offers: int -> Offer,
    extra: bool,                   // 利用者Bが、別の一枚を持っているか
    open: bool,                    // 販売期間中で、中止されていない
    waiting: int -> Set[Request],  // 確定を待つ依頼
    refusedThoughOk: bool,         // 検査用。条件がそろっているのに断った
    refusedThoughSo: bool,         // 検査用。依頼どおりになっているのに断った
    saidSoThoughNot: bool,         // 検査用。そうなっていないのに、依頼どおりになっていると答えた
    answerChanged: bool,           // 検査用。譲渡の申し出に付いた回答が変わった
  }
  // 条件を外す所。どれも偽なら、いまの決まりである。
  type Rule = { refuseTwice: bool, asRead: bool, limitFirst: bool, onSaleFirst: bool, anyTaker: bool }
  pure val NOW = { refuseTwice: false, asRead: false, limitFirst: false, onSaleFirst: false, anyTaker: false }
  var s: State

  action init = s' = { holder: "購入者A", offers: Map(), extra: false, open: true, waiting: SLOTS.mapBy(_ => Set()),
    refusedThoughOk: false, refusedThoughSo: false, saidSoThoughNot: false, answerChanged: false }

  def held(p: str): int = (if (s.holder == p) 1 else 0) + (if (s.extra and p == "利用者B") 1 else 0)
  def waitingOffers = s.offers.keys().filter(o => s.open and s.offers.get(o).answer == "待つ")
  // O2〜O5 の事前条件。
  def fits(r: Request): bool =
    if (r.kind == "申し出") and { s.open, s.holder == r.person, r.taker != r.person, waitingOffers == Set() }
    else and { waitingOffers.contains(r.offer),
      if (r.kind == "取下げ") s.holder == r.person else s.offers.get(r.offer).taker == r.person,
      r.kind == "受け取り" implies held(r.person) + 1 <= PERSON_LIMIT }
  // もう、依頼した人の望んだ結果になっているか。どれも、今残っている記録だけで見分ける。
  def isSo(r: Request, anyTaker: bool): bool =
    if (r.kind == "申し出") s.holder == r.person and waitingOffers.exists(o => anyTaker or s.offers.get(o).taker == r.taker)
    else s.offers.get(r.offer).answer == r.kind and
      (if (r.kind == "取下げ") s.holder == r.person else s.offers.get(r.offer).taker == r.person)

  action read(i: int, kind: str, person: str, offer: int, taker: str): bool = {
    val r = { kind: kind, person: person, offer: offer, taker: taker, soAtRead: false }
    all { s.waiting.get(i) == Set(), s.offers.keys().size() <= LAST_OFFER,
      s' = { ...s, waiting: s.waiting.set(i, Set({ ...r, soAtRead: isSo(r, false) })) } }
  }
  // 依頼どおりになっているかを先に見る（A5）。確かめ直すことと残すことを、一歩で行う（P1）。
  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val so = and { not(rule.refuseTwice), if (rule.asRead) r.soAtRead else isSo(r, rule.anyTaker),
      not(rule.onSaleFirst and not(s.open)),
      not(rule.limitFirst and r.kind == "受け取り" and held(r.person) + 1 > PERSON_LIMIT) }
    val ok = not(so) and fits(r)
    val rest = { ...s, waiting: s.waiting.set(i, Set()),
      refusedThoughOk: s.refusedThoughOk or (fits(r) and not(ok)),
      refusedThoughSo: s.refusedThoughSo or (isSo(r, false) and not(so) and not(ok)),
      saidSoThoughNot: s.saidSoThoughNot or (so and not(isSo(r, false))),
      answerChanged: s.answerChanged or (ok and r.kind != "申し出" and s.offers.get(r.offer).answer != "待つ") }
    s' = if (not(ok)) rest
      else if (r.kind == "申し出") { ...rest,
        offers: s.offers.put(s.offers.keys().size() + 1, { giver: r.person, taker: r.taker, answer: "待つ" }) }
      else { ...rest, offers: s.offers.setBy(r.offer, o => { ...o, answer: r.kind }),
        holder: if (r.kind == "受け取り") r.person else s.holder }
  }
  // 利用者Bが、別の一枚を購入するか、別の人に譲渡する。
  action extraChanges = all { s.open, s.extra or held("利用者B") + 1 <= PERSON_LIMIT, s' = { ...s, extra: not(s.extra) } }
  action stop = all { s.open, s' = { ...s, open: false } }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet p = PEOPLE.oneOf()
    nondet q = PEOPLE.oneOf()
    nondet k = Set("取下げ", "受け取り", "辞退").oneOf()
    nondet o = (1).to(LAST_OFFER).oneOf()
    any {
      all { p != q, read(i, "申し出", p, 0, q) },
      all { s.offers.keys().contains(o), read(i, k, p, o, "") },
      confirm(i, rule), extraChanges, stop, s' = s,
    }
  }
  action step = stepWith(NOW)

  // A5 もう望んだ結果になっていれば断らない。そうなっていなければ、依頼どおりになっているとは答えない。
  val sameAnswer = not(s.refusedThoughSo)
  val saidOnlyWhenSo = not(s.saidSoThoughNot)
  // A1 条件がそろえば断らない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  // I6 回答待ちの譲渡の申し出は、多くても一つで、譲渡を申し出た人は持ち主である。
  val oneOfferByHolder = waitingOffers.size() <= 1 and waitingOffers.forall(o => s.offers.get(o).giver == s.holder)
  // I8 譲渡の申し出に付いた回答は変わらない。
  val answersKept = not(s.answerChanged)

  action offered(p: str, q: str): bool = read(1, "申し出", p, 0, q).then(confirm(1, NOW))
  action answered(k: str, p: str, o: int): bool = read(1, k, p, o, "").then(confirm(1, NOW))
  run offeredTwiceTest = init.then(offered("購入者A", "利用者B")).then(offered("購入者A", "利用者B"))
    .expect(s.offers.keys() == Set(1) and sameAnswer)
  run withdrawnTwiceTest = init.then(offered("購入者A", "利用者B")).then(answered("取下げ", "購入者A", 1)).then(stop)
    .then(answered("取下げ", "購入者A", 1)).expect(s.offers.get(1).answer == "取下げ" and sameAnswer)
  run declinedTwiceTest = init.then(offered("購入者A", "利用者B")).then(answered("辞退", "利用者B", 1))
    .then(answered("辞退", "利用者B", 1)).expect(s.offers.get(1).answer == "辞退" and sameAnswer)
  // 承諾した人が、保有上限枚数に達していても、販売期間が終わった後でも、同じ答えを返す。
  run acceptedTwiceTest = init.then(offered("購入者A", "利用者B")).then(answered("受け取り", "利用者B", 1)).then(stop)
    .then(answered("受け取り", "利用者B", 1)).expect(s.holder == "利用者B" and sameAnswer)
  run bothReadWaitingTest = init.then(offered("購入者A", "利用者B")).then(read(1, "受け取り", "利用者B", 1, ""))
    .then(read(2, "受け取り", "利用者B", 1, "")).expect(SLOTS.forall(i => s.waiting.get(i).forall(r => not(r.soAtRead))))
    .then(confirm(1, NOW)).then(confirm(2, NOW)).expect(s.holder == "利用者B" and sameAnswer)
  // 取り下げた後に、前の譲渡の申し出が遅れて届くと、新しい譲渡の申し出になる。取り下げ直せる。
  run lateOfferTest = init.then(read(2, "申し出", "購入者A", 0, "利用者B")).then(offered("購入者A", "利用者B"))
    .then(answered("取下げ", "購入者A", 1)).then(confirm(2, NOW)).expect(waitingOffers == Set(2))
    .then(answered("取下げ", "購入者A", 2)).expect(waitingOffers == Set())
}
