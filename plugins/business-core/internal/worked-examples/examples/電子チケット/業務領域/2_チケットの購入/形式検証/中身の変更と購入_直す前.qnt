// 中身の変更と購入.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module contents_change_and_purchase_before {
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
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet i = PURCHASES.oneOf()
    nondet kind = Set("day", "front").oneOf()
    nondet x = CONTENTS.oneOf()
    any { changeContents(x), read(i, kind), confirm(i), stutter }
  }
  action step = stepAsAgreed

  // 確定する時に、示した中身のままかを確かめない。枚数は、いまの中身で判定し直す。
  action confirmShownUnchecked(i: int): bool = {
    val current = contentsOf(purchases.get(i).kind)
    all {
      purchases.get(i).state == "read",
      purchases' = purchases.setBy(i, p =>
        if (fits(current)) { ...p, state: "sold", given: current } else { ...p, state: "refused" }),
      dayTicket' = dayTicket,
    }
  }
  action stepShownUnchecked = {
    nondet i = PURCHASES.oneOf()
    nondet kind = Set("day", "front").oneOf()
    nondet x = CONTENTS.oneOf()
    any { changeContents(x), read(i, kind), confirmShownUnchecked(i), stutter }
  }
  // 確定する時に、示した中身のままかを確かめない。枚数も、読んだ時の中身で判定する。
  action confirmStaleContents(i: int): bool = {
    val current = contentsOf(purchases.get(i).kind)
    all {
      purchases.get(i).state == "read",
      purchases' = purchases.setBy(i, p =>
        if (fits(p.shown)) { ...p, state: "sold", given: current } else { ...p, state: "refused" }),
      dayTicket' = dayTicket,
    }
  }
  action stepStaleContents = {
    nondet i = PURCHASES.oneOf()
    nondet kind = Set("day", "front").oneOf()
    nondet x = CONTENTS.oneOf()
    any { changeContents(x), read(i, kind), confirmStaleContents(i), stutter }
  }
  // 確定する時に、示した中身のままかだけを確かめ、枚数を判定し直さない。
  action confirmStaleCount(i: int): bool = {
    val current = contentsOf(purchases.get(i).kind)
    all {
      purchases.get(i).state == "read",
      purchases' = purchases.setBy(i, p =>
        if (current == p.shown) { ...p, state: "sold", given: current } else { ...p, state: "refused" }),
      dayTicket' = dayTicket,
    }
  }
  action stepStaleCount = {
    nondet i = PURCHASES.oneOf()
    nondet kind = Set("day", "front").oneOf()
    nondet x = CONTENTS.oneOf()
    any { changeContents(x), read(i, kind), confirmStaleCount(i), stutter }
  }
  // 読む時に、残りを確かめない。
  action readUnchecked(i: int, kind: str): bool = all {
    purchases.get(i).state == "none",
    purchases' = purchases.set(i, { state: "read", kind: kind, shown: contentsOf(kind), given: contentsOf(kind) }),
    dayTicket' = dayTicket,
  }
  action stepNoReadCheck = {
    nondet i = PURCHASES.oneOf()
    nondet kind = Set("day", "front").oneOf()
    nondet x = CONTENTS.oneOf()
    any { changeContents(x), readUnchecked(i, kind), confirm(i), stutter }
  }

  val soldAsShown = PURCHASES.forall(i => purchases.get(i).state == "sold" implies purchases.get(i).given == purchases.get(i).shown)
  val areaWithinLimit = soldFront <= PEOPLE
}
