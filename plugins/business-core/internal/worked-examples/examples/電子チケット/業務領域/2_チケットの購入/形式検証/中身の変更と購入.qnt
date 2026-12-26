// 買う間に種類の中身が変わっても、示した中身と違う券を売らず、エリアの人数の上限も超えないか（直した後）。
// 確かめる決まりと性質：
//   チケットの購入の業務知識「券を買う」、BDD-TICKET-PURCHASE-007 → soldAsShown
//   チケットの購入の業務知識「状態不変条件1」、永続化の「どのエリアと日も、合計がいまの定員以下」 → areaWithinLimit
//
// 購入は、「読む」と「確定する」の二歩に分け、その間に種類の中身が変わる。読んだ中身を、買う人に示す。
// 確定の時点の中身が示した中身と違えば拒む。同じなら、確定の時点の枚数で判定し直す。
//
// 捨てたもの：日、本人、一人の上限、枚数（一件で1枚）、値段（どの中身も同じ値段とする）。求めは三件である。
// 種類は、中身が変わる一日券（day）と、前方エリアに入れる前方エリア券（front）である。
// 一日券の中身は、湯屋に2回、湯屋に1回、前方エリアに1回の三つから選ぶ。前方エリアの定員は1人で、湯屋の人数は限らない。
//
//   soldAsShown     売れた券の中身は、買う人に示した中身と同じである
//   areaWithinLimit 前方エリアに入れる券を売った枚数は、定員以下である
//
//   quint verify "中身の変更と購入.qnt" --backend=tlc --invariants soldAsShown areaWithinLimit → 違反なし
//   quint test "中身の変更と購入.qnt" → 前件に届く例
module contents_change_and_purchase {
  pure val PURCHASES: Set[int] = Set(1, 2, 3)
  pure val PEOPLE: int = 1
  pure val CONTENTS: Set[(str, int)] = Set(("bath", 2), ("bath", 1), ("front", 1))

  // shown は買う人に示した中身、given は売れた時の中身である。売れるまでの given は、示した中身と同じにしておく。
  type Purchase = { state: str, kind: str, shown: (str, int), given: (str, int) }
  var dayTicket: (str, int)            // 一日券の、いま効いている中身：(エリア, 回数)
  var purchases: int -> Purchase

  def contentsOf(kind: str): (str, int) = if (kind == "front") ("front", 1) else dayTicket
  val soldFront = PURCHASES.filter(i => purchases.get(i).state == "sold" and purchases.get(i).given._1 == "front").size()
  def fits(contents: (str, int)): bool = contents._1 == "front" implies soldFront < PEOPLE

  action init = all {
    dayTicket' = ("bath", 2),
    purchases' = PURCHASES.mapBy(_ => { state: "none", kind: "day", shown: ("bath", 2), given: ("bath", 2) }),
  }
  action changeContents(x: (str, int)): bool = all { dayTicket' = x, purchases' = purchases }
  action read(i: int, kind: str): bool = all {
    purchases.get(i).state == "none", fits(contentsOf(kind)),
    purchases' = purchases.set(i, { state: "read", kind: kind, shown: contentsOf(kind), given: contentsOf(kind) }),
    dayTicket' = dayTicket,
  }
  // 示した中身のままであることを確かめ、確定の時点の枚数で判定し直す。
  action confirm(i: int): bool = {
    val current = contentsOf(purchases.get(i).kind)
    all {
      purchases.get(i).state == "read",
      purchases' = purchases.setBy(i, p =>
        if (current == p.shown and fits(current)) { ...p, state: "sold", given: current } else { ...p, state: "refused" }),
      dayTicket' = dayTicket,
    }
  }
  action stutter = all { dayTicket' = dayTicket, purchases' = purchases }
  action step = {
    nondet i = PURCHASES.oneOf()
    nondet kind = Set("day", "front").oneOf()
    nondet x = CONTENTS.oneOf()
    any { changeContents(x), read(i, kind), confirm(i), stutter }
  }

  val soldAsShown = PURCHASES.forall(i => purchases.get(i).state == "sold" implies purchases.get(i).given == purchases.get(i).shown)
  val areaWithinLimit = soldFront <= PEOPLE

  // 前件に届く例
  // BDD-TICKET-PURCHASE-007：湯屋に2回入れると示した後に、1回に変わると、一枚も売らない。選び直せば、いまの中身で買える。
  run fewerUsesTest =
    init.then(read(1, "day")).then(changeContents(("bath", 1))).then(confirm(1)).expect(purchases.get(1).state == "refused")
      .then(read(2, "day")).then(confirm(2)).expect(purchases.get(2).state == "sold" and purchases.get(2).given == ("bath", 1))
  // 湯屋と示した一日券の中身が前方エリアに変わり、前方エリアは先に売り切れた。一日券の求めは拒まれる。
  run contentsChangedTest =
    init.then(read(1, "day")).then(read(2, "front")).then(confirm(2)).then(changeContents(("front", 1))).then(confirm(1))
      .expect(purchases.get(1).state == "refused" and soldFront == 1)
  // 中身が変わらなければ、前方エリアが売り切れても、湯屋だけの一日券は買える。
  run contentsSameTest =
    init.then(read(1, "day")).then(read(2, "front")).then(confirm(2)).then(confirm(1))
      .expect(purchases.get(1).state == "sold" and soldFront == 1)
}
