// 購入者が同じ購入の申込みを二度送っても、購入が一度で済み、答えが食い違わないかを調べる。
// 検証する資料：チケットの販売と譲渡の業務知識、チケットの販売と譲渡の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 一人が、申込みAを二度、申込みBを一度送る。どれも1枚の購入で、どの順に確定してもよい。
module same_application {
  // receivedIn は、申込みを受けた時の phase。sawMade は、成立した購入があると読んだか。確定した後は、どちらも空にする。
  type Send = { application: str, state: str, receivedIn: str, sawMade: bool }
  pure val APPLICATIONS = Set("申込みA", "申込みB")
  pure val SENDS = Set(1, 2, 3)
  pure val SALE_LIMIT = 2

  type State = {
    sends: int -> Send,
    made: str -> int,          // 申込みごとの、成立した購入の数。譲渡したチケットの購入も数える
    given: Set[str],           // 購入したチケットを譲渡した申込み
    soldToOthers: int,         // ほかの人に売れた枚数
    phase: str,                // 「販売期間の前」「販売期間中」「終了か中止の後」
    personLimit: int,          // 保有上限枚数
    faults: Set[str],          // 検査用。確定の前と後を比べて見つけた、決まりと違う結果
  }
  // 条件を外す所。どれも偽なら、いまの決まりである。
  type Rule = { asRead: bool, ignoreReceived: bool, forgetGiven: bool, onSaleFirst: bool, keepRefusal: bool, byPerson: bool }
  pure val NOW = { asRead: false, ignoreReceived: false, forgetGiven: false, onSaleFirst: false, keepRefusal: false, byPerson: false }
  var s: State

  pure def start(limit: int): State = {
    sends: SENDS.mapBy(i => { application: if (i == 3) "申込みB" else "申込みA", state: "送る前", receivedIn: "", sawMade: false }),
    made: APPLICATIONS.mapBy(_ => 0), given: Set(), soldToOthers: 0, phase: "販売期間の前", personLimit: limit, faults: Set() }
  action init = { nondet limit = Set(1, 2).oneOf() s' = start(limit) }

  def bought = s.made.get("申込みA") + s.made.get("申込みB")
  // チケットの販売と譲渡の業務知識「購入」：購入の申込みを受けた時も、答えを決める時も、販売期間中である
  // チケットの販売と譲渡の業務知識「購入」：開催が中止されていない
  // チケットの販売と譲渡の業務知識「購入」：申し込まれた枚数が、残り枚数を超えない
  // チケットの販売と譲渡の業務知識「購入」：購入した後の保有枚数が、保有上限枚数を超えない
  def fits(receivedIn: str): bool = and { receivedIn == "販売期間中", s.phase == "販売期間中", bought + s.soldToOthers + 1 <= SALE_LIMIT,
    bought - s.given.size() + 1 <= s.personLimit }

  action read(i: int): bool = all {
    s.sends.get(i).state == "送る前",
    s' = { ...s, sends: s.sends.setBy(i, x => { ...x, state: "読んだ", receivedIn: s.phase, sawMade: s.made.get(x.application) > 0 }) },
  }
  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：成立していれば、新しい行も支払いも残さず、一度目で成立したと答える。
  // 成立した購入があるかを先に確かめる。確かめ直すことと残すことを、一つの操作で行う。
  action confirm(i: int, rule: Rule): bool = {
    val x = s.sends.get(i)
    val a = x.application
    val hasBought = s.made.get(a) > 0
    val already = if (rule.asRead) x.sawMade
      else if (rule.forgetGiven) hasBought and not(s.given.contains(a))
      else if (rule.onSaleFirst) hasBought and s.phase == "販売期間中"
      else if (rule.byPerson) bought > 0
      else hasBought
    val refusedBefore = SENDS.exists(j => s.sends.get(j).application == a and s.sends.get(j).state == "断られた")
    val creates = and { not(already), fits(if (rule.ignoreReceived) s.phase else x.receivedIn), not(rule.keepRefusal and refusedBefore) }
    val ok = already or creates
    all {
      x.state == "読んだ",
      val answer = if (ok) "成立した" else "断られた"
      val made = if (creates) s.made.setBy(a, n => n + 1) else s.made
      s' = { ...s, sends: s.sends.set(i, { ...x, state: answer, receivedIn: "", sawMade: false }),
        made: made, faults: s.faults.union(faultsOf(s, x, answer, made)) },
    }
  }
  action give(a: str): bool = all {
    s.phase == "販売期間中", s.made.get(a) > 0, not(s.given.contains(a)), s' = { ...s, given: s.given.union(Set(a)) },
  }
  action otherBuys = all {
    s.phase == "販売期間中", bought + s.soldToOthers < SALE_LIMIT, s' = { ...s, soldToOthers: s.soldToOthers + 1 },
  }
  action open = all { s.phase == "販売期間の前", s' = { ...s, phase: "販売期間中" } }
  action stop = all { s.phase != "終了か中止の後", s' = { ...s, phase: "終了か中止の後" } }

  action stepWith(rule: Rule): bool = {
    nondet i = SENDS.oneOf()
    nondet a = APPLICATIONS.oneOf()
    any { read(i), confirm(i, rule), give(a), otherBuys, open, stop, s' = s }
  }
  action step = stepWith(NOW)

  // ---- 性質 ----
  // 上の操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
  // 確定する直前の状態 b に、申込み x からの新しい購入を断る理由があるか。
  pure def mustRefuse(b: State, x: Send): bool = {
    val soldToPerson = APPLICATIONS.filter(a => b.made.get(a) > 0)
    or {
      // チケットの販売と譲渡の業務知識「販売期間の開始」：プロダクトは、販売期間の開始時刻より前に受けた購入の申込みを、答えを決める時点が開始時刻以降でも断る。
      x.receivedIn == "販売期間の前",
      // チケットの販売と譲渡の業務知識「販売期間の終了」：その時刻ちょうどから、購入も譲渡もできない。
      b.phase != "販売期間中",
      // チケットの販売と譲渡の業務知識「残り枚数と保有枚数」：プロダクトは、販売枚数からすでに売れた枚数を引いて残り枚数を求める。
      SALE_LIMIT - b.soldToOthers - soldToPerson.size() < 1,
      // チケットの販売と譲渡の業務知識「残り枚数と保有枚数」：購入したチケットと、譲渡で持ち主になったチケットを足し、別の人に譲渡したチケットを除く。
      soldToPerson.exclude(b.given).size() >= b.personLimit }
  }
  // answer は申込み x への答え、made は確定した後の、申込みごとの成立した購入の数。
  pure def faultsOf(b: State, x: Send, answer: str, made: str -> int): Set[str] = {
    val before = b.made.get(x.application)
    val now = made.get(x.application)
    Set(
      { name: "成立した購入があるのに断った", is: before > 0 and answer == "断られた" },
      { name: "条件がそろっているのに断った", is: before == 0 and not(mustRefuse(b, x)) and now == 0 },
      { name: "条件が欠けているのに成立した", is: now > before and mustRefuse(b, x) },
      { name: "答えと、残った購入が食い違う", is: (answer == "成立した") != (now > 0) },
    ).filter(f => f.is).map(f => f.name)
  }

  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：同じ購入の申込みが二度届いても、購入と代金の支払いは一度だけ成立するようにする。
  val onlyOnce = APPLICATIONS.forall(a => s.made.get(a) <= 1)
  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：販売期間が終わった後、開催が中止された後、購入したチケットを譲渡した後に送り直しても、同じ答えを返す。
  val sameAnswer = not(s.faults.contains("成立した購入があるのに断った"))
  // チケットの販売と譲渡の業務知識「購入」：プロダクトは、購入の申込みが表の五つの条件をすべて満たせば、申し込まれた枚数の全部をチケット種別の価格で売る。
  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：このときは、送り直した時の事実で改めて決める。
  // 条件をすべて満たせば断らないことと、一つでも満たさなければ成立させず、成立したとも答えないことに分けて調べる。
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに成立した")) and not(s.faults.contains("答えと、残った購入が食い違う"))

  action begin(limit: int): bool = s' = start(limit)
  run sendTwiceTest = begin(1).then(open).then(read(1)).then(confirm(1, NOW)).then(read(2)).then(confirm(2, NOW))
    .expect(s.made.get("申込みA") == 1 and s.sends.get(2).state == "成立した")
  run otherApplicationTest = begin(2).then(open).then(read(1)).then(confirm(1, NOW)).then(read(3)).then(confirm(3, NOW))
    .expect(APPLICATIONS.forall(a => s.made.get(a) == 1))
  run resendAfterRefusalTest = begin(1).then(read(1)).then(confirm(1, NOW)).expect(s.sends.get(1).state == "断られた")
    .then(open).then(read(2)).then(confirm(2, NOW)).expect(s.made.get("申込みA") == 1)
  // 販売期間の開始時刻より前に受けた申込みは、始まった後に答えを決めても断る。始まった後に受けた送り直しでは購入できる。
  run receivedBeforeStartTest = begin(1).then(read(1)).then(open).then(confirm(1, NOW)).expect(s.sends.get(1).state == "断られた")
    .then(read(2)).then(confirm(2, NOW)).expect(s.made.get("申込みA") == 1 and s.sends.get(2).state == "成立した")
  run bothReadFirstTest = begin(2).then(open).then(read(1)).then(read(2))
    .expect(not(s.sends.get(1).sawMade) and not(s.sends.get(2).sawMade))
    .then(confirm(1, NOW)).then(confirm(2, NOW)).expect(s.made.get("申込みA") == 1 and s.sends.get(2).state == "成立した")
  run resendAfterStopTest = begin(1).then(open).then(read(1)).then(confirm(1, NOW)).then(stop).then(read(2))
    .then(confirm(2, NOW)).expect(s.sends.get(2).state == "成立した")
  run resendAfterGivingTest = begin(1).then(open).then(read(1)).then(confirm(1, NOW)).then(give("申込みA")).then(read(2))
    .then(confirm(2, NOW)).expect(s.made.get("申込みA") == 1 and s.sends.get(2).state == "成立した")
}
