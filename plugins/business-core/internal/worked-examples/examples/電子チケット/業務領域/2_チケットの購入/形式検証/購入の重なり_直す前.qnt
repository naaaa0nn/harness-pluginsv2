// 購入の重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module overlapping_purchases_before {
  pure val PURCHASES: Set[int] = Set(1, 2, 3)
  pure val PERSON: str -> str = Map("a1" -> "a", "a2" -> "a", "b1" -> "b")   // 会員番号ごとの本人
  pure val DAYS: str -> Set[int] = Map("valley" -> Set(9, 10), "front9" -> Set(9), "front10" -> Set(10))
  pure val PEOPLE: int = 3        // 前方エリアの、一日の定員
  pure val PER_PERSON: int = 2    // 一人が一つの種類を同時に持てる枚数

  // state は、none（まだ求めていない）、read（買えると読み終え、確定を待つ）、sold（売れた）、refused（拒まれた）、
  // again（同じ求めがもう売れていたので、前の購入を示した）。request は、買う求めの番号である。
  type Purchase = { state: str, request: int, account: str, kind: str, quantity: int }
  var purchases: int -> Purchase
  var notified: int -> int        // 売れた時に、譲渡と発券に知らせた枚数。売れていなければ 0
  var moved: int                  // 本人 a が、9日の前方エリア券を譲られた枚数から、譲った枚数を引いた数

  var late: bool                  // 譲れる期限の21時を過ぎた
  var lateExtra: bool             // 21時の後に売れて、本人が2枚以上を持った（検査のためだけに持つ）

  var over: bool                  // 売り終える時刻の7時を過ぎた
  var soldOver: bool              // 7時の後に売れた（検査のためだけに持つ）

  pure def quantityOf(ps: int -> Purchase, chosen: Set[int]): int =
    chosen.fold(0, (sum, i) => sum + ps.get(i).quantity)
  pure def soldTo(ps: int -> Purchase, person: str, kind: str): int =
    quantityOf(ps, PURCHASES.filter(i =>
      ps.get(i).state == "sold" and PERSON.get(ps.get(i).account) == person and ps.get(i).kind == kind))
  pure def soldOn(ps: int -> Purchase, day: int): int =
    quantityOf(ps, PURCHASES.filter(i => ps.get(i).state == "sold" and DAYS.get(ps.get(i).kind).contains(day)))
  // いま持っている枚数：買った枚数に、譲られた枚数を足し、譲った枚数を引く。
  pure def held(ps: int -> Purchase, m: int, person: str, kind: str): int =
    soldTo(ps, person, kind) + (if (person == "a" and kind == "front9") m else 0)
  // 業務知識の「買える枚数」：日ごとの残りと、本人の残りのうち、最も小さい数。21時を過ぎたら、本人の上限は1枚である。
  pure def buyable(ps: int -> Purchase, m: int, l: bool, account: str, kind: str): int =
    DAYS.get(kind).fold((if (l) 1 else PER_PERSON) - held(ps, m, PERSON.get(account), kind),
      (least, d) => if (PEOPLE - soldOn(ps, d) < least) PEOPLE - soldOn(ps, d) else least)

  action init = all {
    purchases' = PURCHASES.mapBy(_ => { state: "none", request: 0, account: "a1", kind: "valley", quantity: 0 }),
    notified' = PURCHASES.mapBy(_ => 0), moved' = 0, late' = false, lateExtra' = false, over' = false, soldOver' = false,
  }
  // 番号は、求めた順に付ける。確定する順は決めない。
  action read(i: int, account: str, kind: str, n: int): bool = all {
    purchases.get(i).state == "none", PURCHASES.forall(j => j < i implies purchases.get(j).state != "none"),
    not(over), n <= buyable(purchases, moved, late, account, kind),
    purchases' = purchases.set(i, { state: "read", request: i, account: account, kind: kind, quantity: n }),
    notified' = notified, moved' = moved, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver,
  }
  def heldBy(i: int): int = held(purchases, moved, PERSON.get(purchases.get(i).account), purchases.get(i).kind)
  action sell(i: int): bool = all {
    purchases' = purchases.setBy(i, p => { ...p, state: "sold" }),
    notified' = notified.set(i, purchases.get(i).quantity), moved' = moved, late' = late,
    lateExtra' = (lateExtra or (late and heldBy(i) + purchases.get(i).quantity > 1)), over' = over, soldOver' = (soldOver or over),
  }
  action refuse(i: int): bool = all {
    purchases' = purchases.setBy(i, p => { ...p, state: "refused" }), notified' = notified, moved' = moved, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver,
  }
  // 答えが届かなかった買う人の端末が、同じ求めを、同じ番号でもう一度送る。買える枚数は、ここでは確かめない。
  action resend(i: int, j: int): bool = all {
    purchases.get(i).state == "none", PURCHASES.forall(k => k < i implies purchases.get(k).state != "none"),
    j < i, purchases' = purchases.set(i, { ...purchases.get(j), state: "read" }), notified' = notified, moved' = moved, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver,
  }
  def soldAlready(i: int): bool =
    PURCHASES.exists(k => k != i and purchases.get(k).state == "sold" and purchases.get(k).request == purchases.get(i).request)
  // 同じ求めがもう売れていれば、購入を増やさず、前の購入を示す。買える枚数より先に確かめる。
  action answerAgain(i: int): bool = all {
    purchases' = purchases.setBy(i, p => { ...p, state: "again" }), notified' = notified, moved' = moved, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver,
  }
  // 本人 a が、9日の前方エリア券を譲り受けるか、譲る。受け取りは、譲渡と発券が、上限を確かめて確定する。
  action receive = all {
    not(late), moved < 1, held(purchases, moved, "a", "front9") < PER_PERSON, moved' = moved + 1, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver, purchases' = purchases, notified' = notified,
  }
  action give = all {
    not(late), moved > -1, held(purchases, moved, "a", "front9") > 0, moved' = moved - 1, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver, purchases' = purchases, notified' = notified,
  }
  // 21時を過ぎる。この後は、譲ることも、譲り受けることもできない。
  action passDeadline = all {
    not(late), late' = true, lateExtra' = lateExtra, over' = over, soldOver' = soldOver, purchases' = purchases, notified' = notified, moved' = moved,
  }
  // 使う日の朝の7時を過ぎる。この後は、一枚も売らない。
  action closeSale = all {
    late, not(over), over' = true, soldOver' = soldOver, late' = late, lateExtra' = lateExtra, purchases' = purchases, notified' = notified, moved' = moved,
  }
  // 確定の時点の購入と、いま持っている枚数と、時刻で、買える枚数を求め直す。
  action confirm(i: int): bool = {
    val p = purchases.get(i)
    all {
      p.state == "read",
      if (soldAlready(i)) answerAgain(i) else if (not(over) and p.quantity <= buyable(purchases, moved, late, p.account, p.kind)) sell(i) else refuse(i),
    }
  }
  action stutter = all { purchases' = purchases, notified' = notified, moved' = moved, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver }
  action readAny = {
    nondet i = PURCHASES.oneOf()
    nondet account = PERSON.keys().oneOf()
    nondet kind = DAYS.keys().oneOf()
    nondet n = Set(1, 2).oneOf()
    read(i, account, kind, n)
  }
  action resendAny = {
    nondet i = PURCHASES.oneOf()
    nondet j = PURCHASES.oneOf()
    resend(i, j)
  }
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirm(i), receive, give, passDeadline, closeSale, stutter }
  }
  action step = stepAsAgreed

  // 確定する時に、一人の枚数だけを判定し直す。
  action confirmAreaStale(i: int): bool = {
    val p = purchases.get(i)
    all { p.state == "read", if (soldAlready(i)) answerAgain(i) else if (not(over) and p.quantity + held(purchases, moved, PERSON.get(p.account), p.kind) <= (if (late) 1 else PER_PERSON)) sell(i) else refuse(i) }
  }
  action stepAreaStale = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirmAreaStale(i), receive, give, passDeadline, closeSale, stutter }
  }
  // 確定する時に、エリアの人数だけを判定し直す。
  action confirmPersonStale(i: int): bool = {
    val p = purchases.get(i)
    all { p.state == "read", if (soldAlready(i)) answerAgain(i) else if (not(over) and DAYS.get(p.kind).forall(d => p.quantity + soldOn(purchases, d) <= PEOPLE)) sell(i) else refuse(i) }
  }
  action stepPersonStale = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirmPersonStale(i), receive, give, passDeadline, closeSale, stutter }
  }
  // 売れた購入かを見ずに、もう一度確定する。
  action confirmTwice(i: int): bool = {
    val p = purchases.get(i)
    all { p.state != "none", if (soldAlready(i)) answerAgain(i) else if (not(over) and p.quantity <= buyable(purchases, moved, late, p.account, p.kind)) sell(i) else refuse(i) }
  }
  action stepConfirmTwice = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirmTwice(i), receive, give, passDeadline, closeSale, stutter }
  }
  // 確定する時に、買った枚数だけを数え、譲られた枚数も譲った枚数も見ない。
  action confirmBoughtOnly(i: int): bool = {
    val p = purchases.get(i)
    all {
      p.state == "read",
      if (soldAlready(i)) answerAgain(i) else if (not(over) and p.quantity <= buyable(purchases, 0, late, p.account, p.kind)) sell(i) else refuse(i),
    }
  }
  action stepBoughtOnly = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirmBoughtOnly(i), receive, give, passDeadline, closeSale, stutter }
  }
  // 確定する時に、21時を過ぎたかを確かめ直さない。
  action confirmDeadlineStale(i: int): bool = {
    val p = purchases.get(i)
    all { p.state == "read", if (soldAlready(i)) answerAgain(i) else if (not(over) and p.quantity <= buyable(purchases, moved, false, p.account, p.kind)) sell(i) else refuse(i) }
  }
  action stepDeadlineStale = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirmDeadlineStale(i), receive, give, passDeadline, closeSale, stutter }
  }
  // 同じ求めがもう売れたかを、確かめない。
  action confirmAgain(i: int): bool = {
    val p = purchases.get(i)
    all { p.state == "read", if (not(over) and p.quantity <= buyable(purchases, moved, late, p.account, p.kind)) sell(i) else refuse(i) }
  }
  action stepSellAgain = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirmAgain(i), receive, give, passDeadline, closeSale, stutter }
  }
  // 読む時に、買える枚数を確かめない。
  action readUnchecked(i: int, account: str, kind: str, n: int): bool = all {
    purchases.get(i).state == "none", PURCHASES.forall(j => j < i implies purchases.get(j).state != "none"),
    purchases' = purchases.set(i, { state: "read", request: i, account: account, kind: kind, quantity: n }),
    notified' = notified, moved' = moved, late' = late, lateExtra' = lateExtra, over' = over, soldOver' = soldOver,
  }
  action readUncheckedAny = {
    nondet i = PURCHASES.oneOf()
    nondet account = PERSON.keys().oneOf()
    nondet kind = DAYS.keys().oneOf()
    nondet n = Set(1, 2).oneOf()
    readUnchecked(i, account, kind, n)
  }
  action stepNoReadCheck = {
    nondet i = PURCHASES.oneOf()
    any { readUncheckedAny, resendAny, confirm(i), receive, give, passDeadline, closeSale, stutter }
  }
  // 確定する時に、売り終える7時を過ぎたかを確かめ直さない。
  action confirmCloseStale(i: int): bool = {
    val p = purchases.get(i)
    all { p.state == "read", if (soldAlready(i)) answerAgain(i) else if (p.quantity <= buyable(purchases, moved, late, p.account, p.kind)) sell(i) else refuse(i) }
  }
  action stepCloseStale = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirmCloseStale(i), receive, give, passDeadline, closeSale, stutter }
  }

  val areaWithinLimit = Set(9, 10).forall(d => soldOn(purchases, d) <= PEOPLE)
  val personWithinLimit =
    tuples(Set("a", "b"), DAYS.keys()).forall(((person, kind)) => held(purchases, moved, person, kind) <= PER_PERSON)
  val soldPurchasesStay = PURCHASES.forall(i =>
    if (notified.get(i) > 0) purchases.get(i).state == "sold" and purchases.get(i).quantity == notified.get(i)
    else purchases.get(i).state != "sold")
  val lateSingle = not(lateExtra)
  val nothingSoldAfterClose = not(soldOver)
  val oneSalePerRequest = PURCHASES.forall(i => purchases.get(i).state == "sold" implies not(soldAlready(i)))
}
