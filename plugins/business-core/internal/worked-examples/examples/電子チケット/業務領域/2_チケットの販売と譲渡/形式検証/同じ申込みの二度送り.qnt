// 購入者が同じ購入の申込みを二度送っても、購入が一度で済み、答えが食い違わないかを調べる。
// 検証する資料：チケットの販売と譲渡の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// 一人が、申込みAを二度、申込みBを一度送る。どれも1枚の購入で、どの順に確定してもよい。
module same_application {
  type Send = { application: str, state: str, sawMade: bool }   // sawMade は、成立した購入があると読んだか
  pure val APPLICATIONS = Set("申込みA", "申込みB")
  pure val SENDS = Set(1, 2, 3)
  pure val SALE_LIMIT = 2

  type State = {
    sends: int -> Send,
    made: str -> int,          // 申込みごとの、成立した購入の数。譲渡したチケットの購入も数える
    given: Set[str],           // 購入したチケットを譲渡した申込み
    soldToOthers: int,         // ほかの人に売れた枚数
    phase: str,                // 「始まる前」「販売中」「止まった」。止まるのは、販売期間の終了時刻か中止
    personLimit: int,          // 保有上限枚数
    refusedThoughMade: bool,   // 検査用。成立した購入があるのに断った
    refusedThoughOk: bool,     // 検査用。まだ成立しておらず、条件がそろっているのに断った
    acceptedThoughNot: bool,   // 検査用。条件が欠けたまま成立したか、購入が無いのに成立したと答えた
  }
  // 条件を外す所。どれも偽なら、いまの決まりである。
  type Rule = { asRead: bool, forgetGiven: bool, onSaleFirst: bool, keepRefusal: bool, byPerson: bool }
  pure val NOW = { asRead: false, forgetGiven: false, onSaleFirst: false, keepRefusal: false, byPerson: false }
  var s: State

  pure def start(limit: int): State = {
    sends: SENDS.mapBy(i => { application: if (i == 3) "申込みB" else "申込みA", state: "送る前", sawMade: false }),
    made: APPLICATIONS.mapBy(_ => 0), given: Set(), soldToOthers: 0, phase: "始まる前", personLimit: limit,
    refusedThoughMade: false, refusedThoughOk: false, acceptedThoughNot: false }
  action init = { nondet limit = Set(1, 2).oneOf() s' = start(limit) }

  def bought = s.made.get("申込みA") + s.made.get("申込みB")
  // O1 ②③④⑤ 販売期間中で中止されておらず、残り枚数と保有上限枚数に収まる。
  def fits = and { s.phase == "販売中", bought + s.soldToOthers + 1 <= SALE_LIMIT,
    bought - s.given.size() + 1 <= s.personLimit }

  action read(i: int): bool = all {
    s.sends.get(i).state == "送る前",
    s' = { ...s, sends: s.sends.setBy(i, x => { ...x, state: "読んだ", sawMade: s.made.get(x.application) > 0 }) },
  }
  // O1 ⑦ 成立した購入があるかを先に見て、あれば、何も増やさずに成立したと答える。判断と記録を一歩で行う（P1）。
  action confirm(i: int, rule: Rule): bool = {
    val x = s.sends.get(i)
    val a = x.application
    val hasBought = s.made.get(a) > 0
    val already = if (rule.asRead) x.sawMade
      else if (rule.forgetGiven) hasBought and not(s.given.contains(a))
      else if (rule.onSaleFirst) hasBought and s.phase == "販売中"
      else if (rule.byPerson) bought > 0
      else hasBought
    val refusedBefore = SENDS.exists(j => s.sends.get(j).application == a and s.sends.get(j).state == "断られた")
    val creates = and { not(already), fits, not(rule.keepRefusal and refusedBefore) }
    val ok = already or creates
    all {
      x.state == "読んだ",
      s' = { ...s, sends: s.sends.set(i, { ...x, state: if (ok) "成立した" else "断られた", sawMade: false }),
        made: if (creates) s.made.setBy(a, n => n + 1) else s.made,
        refusedThoughMade: s.refusedThoughMade or (hasBought and not(ok)),
        refusedThoughOk: s.refusedThoughOk or (not(hasBought) and fits and not(ok)),
        acceptedThoughNot: s.acceptedThoughNot or (creates and not(fits)) or (already and not(hasBought)) },
    }
  }
  action give(a: str): bool = all {
    s.phase == "販売中", s.made.get(a) > 0, not(s.given.contains(a)), s' = { ...s, given: s.given.union(Set(a)) },
  }
  action otherBuys = all {
    s.phase == "販売中", bought + s.soldToOthers < SALE_LIMIT, s' = { ...s, soldToOthers: s.soldToOthers + 1 },
  }
  action open = all { s.phase == "始まる前", s' = { ...s, phase: "販売中" } }
  action stop = all { s.phase != "止まった", s' = { ...s, phase: "止まった" } }

  action stepWith(rule: Rule): bool = {
    nondet i = SENDS.oneOf()
    nondet a = APPLICATIONS.oneOf()
    any { read(i), confirm(i, rule), give(a), otherBuys, open, stop, s' = s }
  }
  action step = stepWith(NOW)

  // I12 一つの申込みから成立する購入は、多くても一度である。
  val onlyOnce = APPLICATIONS.forall(a => s.made.get(a) <= 1)
  // A4 購入が成立した申込みを、断ったと答えない。
  val sameAnswer = not(s.refusedThoughMade)
  // A1 条件がそろえば断らない。A2 条件が欠ければ成立させず、成立したとも答えない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)

  action begin(limit: int): bool = s' = start(limit)
  run sendTwiceTest = begin(1).then(open).then(read(1)).then(confirm(1, NOW)).then(read(2)).then(confirm(2, NOW))
    .expect(s.made.get("申込みA") == 1 and s.sends.get(2).state == "成立した")
  run otherApplicationTest = begin(2).then(open).then(read(1)).then(confirm(1, NOW)).then(read(3)).then(confirm(3, NOW))
    .expect(APPLICATIONS.forall(a => s.made.get(a) == 1))
  run resendAfterRefusalTest = begin(1).then(read(1)).then(confirm(1, NOW)).expect(s.sends.get(1).state == "断られた")
    .then(open).then(read(2)).then(confirm(2, NOW)).expect(s.made.get("申込みA") == 1)
  run bothReadFirstTest = begin(2).then(open).then(read(1)).then(read(2))
    .expect(not(s.sends.get(1).sawMade) and not(s.sends.get(2).sawMade))
    .then(confirm(1, NOW)).then(confirm(2, NOW)).expect(s.made.get("申込みA") == 1 and s.sends.get(2).state == "成立した")
  run resendAfterStopTest = begin(1).then(open).then(read(1)).then(confirm(1, NOW)).then(stop).then(read(2))
    .then(confirm(2, NOW)).expect(s.sends.get(2).state == "成立した")
  run resendAfterGivingTest = begin(1).then(open).then(read(1)).then(confirm(1, NOW)).then(give("申込みA")).then(read(2))
    .then(confirm(2, NOW)).expect(s.made.get("申込みA") == 1 and s.sends.get(2).state == "成立した")
}
