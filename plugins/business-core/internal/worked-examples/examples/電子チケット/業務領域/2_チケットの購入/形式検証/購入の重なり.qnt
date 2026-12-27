// 購入が重なっても、エリアの人数と、一人の枚数の、どちらの上限も超えないか。
// 決まりと性質：
//   チケットの購入の業務知識「状態不変条件1」、BDD-TICKET-PURCHASE-003 → areaWithinLimit
//   チケットの購入の業務知識「状態不変条件2」、BDD-TICKET-PURCHASE-003、BDD-TICKET-PURCHASE-010 → personWithinLimit
//   チケットの購入の業務知識「買える枚数」、BDD-TICKET-PURCHASE-013    → lateSingle
//   チケットの購入の業務知識「有効期間」、BDD-TICKET-PURCHASE-009、016 → nothingSoldAfterClose
//   チケットの購入の業務知識「遷移制約」                             → soldPurchasesStay
//   チケットの購入の業務知識「券を買う」、BDD-TICKET-PURCHASE-011      → oneSalePerRequest
//
// 購入は、「読む」と「確定する」の二歩に分ける。三件の購入が、どの順でも重なる。
// 確定の時点の購入と、いま持っている枚数で買える枚数を求め直し、求めた枚数がそれより多ければ拒む。
// 購入の間に、本人 a が券を譲り受けることも、譲ることもある。同じ求めが、同じ番号で二度届くこともある。
//
// 写さないもの：会場と湯屋、取り上げが誤りで戻した券、定員を増やすこと（「定員の重なり.qnt」）、種類の中身の変更（「中身の変更と購入.qnt」）。
// 譲渡の受け取りも二歩に分けた形は、業務連携の「一人が持てる枚数.qnt」で調べる。ここでは、受け取りは一歩で確定する。
// 前方エリアの9日と10日だけを数え、定員は、どちらも3人である。一人の上限は、5枚を2枚に縮めた。
// 種類は、両日に入れる谷ごと券（valley）と、9日、10日の前方エリア券（front9、front10）である。
// 本人は二人で、そのうち一人（a）は、会員番号を二つ持つ。一件で求めるのは、1枚か2枚である。
// 譲り受けるのも譲るのも、本人 a の9日の前方エリア券だけで、差し引きは、1枚までである。
//
//   areaWithinLimit   日ごとに、前方エリアに入れる券をすべての種類で足した枚数は、定員以下である
//   personWithinLimit 本人ごと、種類ごとに、いま持っている枚数は、上限以下である
//   soldPurchasesStay 売れた購入の枚数は、売れた時に知らせた枚数と同じである
//   lateSingle        21時の後に売れた人は、売れた後に、その種類を1枚だけ持つ
//   nothingSoldAfterClose 売り終える7時の後に売れた購入は無い
//   oneSalePerRequest 同じ番号の求めで売れた購入は、一つまでである
module overlapping_purchases {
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
  action step = {
    nondet i = PURCHASES.oneOf()
    any { readAny, resendAny, confirm(i), receive, give, passDeadline, closeSale, stutter }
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

  // 前件に届く例
  // BDD-TICKET-PURCHASE-003：あと1人に、谷ごと券と前方エリア券の求めが重なると、先に確定した一人だけが買える。
  run lastOneTest =
    init.then(read(1, "b1", "front9", 2)).then(confirm(1))
      .then(read(2, "b1", "valley", 1)).then(read(3, "a1", "front9", 1)).then(confirm(2)).then(confirm(3))
      .expect(purchases.get(2).state == "sold" and purchases.get(3).state == "refused"
        and buyable(purchases, moved, late, "a1", "front9") == 0)
  // 同じ本人が、二つの会員番号で同時に求めても、先に確定した一件だけが買える。
  run twoAccountsTest =
    init.then(read(1, "a1", "front9", 2)).then(read(2, "a2", "front9", 1)).then(confirm(2)).then(confirm(1))
      .expect(purchases.get(2).state == "sold" and purchases.get(1).state == "refused")
  // BDD-TICKET-PURCHASE-010：購入が、あと1枚持てると読んだ後に、譲り受けた1枚が先に確定する。
  run receivedBeforeSaleTest =
    init.then(read(1, "a1", "front9", 1)).then(confirm(1)).then(read(2, "a1", "front9", 1)).then(receive).then(confirm(2))
      .expect(purchases.get(2).state == "refused" and held(purchases, moved, "a", "front9") == 2)
  // BDD-TICKET-PURCHASE-008：上限まで持つ人も、一枚を譲れば、また一枚買える。
  run boughtAgainAfterGivingTest =
    init.then(read(1, "a1", "front9", 2)).then(confirm(1)).then(give).then(read(2, "a1", "front9", 1)).then(confirm(2))
      .expect(purchases.get(2).state == "sold" and held(purchases, moved, "a", "front9") == 2)
  // BDD-TICKET-PURCHASE-011：答えが届かず、同じ求めが二度届いても、購入は一つである。上限まで買っていても、断られたとは答えない。
  run sentTwiceTest =
    init.then(read(1, "a1", "front9", 2)).then(resend(2, 1)).then(confirm(1)).then(confirm(2))
      .expect(purchases.get(1).state == "sold" and purchases.get(2).state == "again" and soldOn(purchases, 9) == 2)
  // BDD-TICKET-PURCHASE-013：2枚買えると読んだ後に21時を過ぎると、2枚は売れず、1枚なら買える。
  run lateOneOnlyTest =
    init.then(read(1, "a1", "front9", 2)).then(passDeadline).then(confirm(1)).expect(purchases.get(1).state == "refused")
      .then(read(2, "a1", "front9", 1)).then(confirm(2)).expect(purchases.get(2).state == "sold")
      .then(read(3, "a1", "front9", 1)).fail()
  // 重なっても、上限の内側に収まれば、どちらも買える。
  run bothFitTest =
    init.then(read(1, "a1", "valley", 1)).then(read(2, "b1", "front9", 2)).then(confirm(2)).then(confirm(1))
      .expect(soldOn(purchases, 9) == 3 and soldOn(purchases, 10) == 1)
  // 同じ購入の確定が、もう一度は起きない。
  run confirmOnceTest = init.then(read(1, "a1", "front9", 2)).then(confirm(1)).then(confirm(1)).fail()
  // 9日が売り切れても、10日の券は買える。
  run otherDayTest =
    init.then(read(1, "a1", "front9", 2)).then(read(2, "b1", "front9", 1)).then(read(3, "b1", "front10", 2))
      .then(confirm(1)).then(confirm(2)).then(confirm(3))
      .expect(soldOn(purchases, 9) == 3 and soldOn(purchases, 10) == 2)
  // BDD-TICKET-PURCHASE-016：買えると読んだ後に7時を過ぎると、売れない。売れた後に同じ求めが届けば、前の購入を示す。
  run closedBeforeSaleTest =
    init.then(read(1, "b1", "front9", 1)).then(confirm(1)).then(read(2, "a1", "front9", 1)).then(resend(3, 1))
      .then(passDeadline).then(closeSale).then(confirm(2)).then(confirm(3))
      .expect(purchases.get(2).state == "refused" and purchases.get(3).state == "again" and nothingSoldAfterClose)
}
