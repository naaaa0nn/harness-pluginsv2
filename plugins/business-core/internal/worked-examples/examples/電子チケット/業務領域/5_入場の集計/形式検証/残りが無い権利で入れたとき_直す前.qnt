// 残りが無い権利で入れたとき.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、残りが無い権利で入れたとき.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module entries_after_other_before {
  type Ask = { busy: bool, other: int, room: bool, unused: bool }
  pure val PAIR: Set[int] = Set(1, 2)               // 重なる二つの尋ね
  pure val NO_ASK: Ask = { busy: false, other: 0, room: false, unused: false }
  pure val MOST: int = 4                            // 入場の記録の上限

  var issued: int                // 発行した回数
  var entries: int               // 入場の記録の数。記録の番号は1から
  var used: Set[int]             // 使い終えた
  var other: Set[int]            // 別の人が入った
  var decided: Set[int]          // 決定を確定した入場（検査のためだけに持つ）
  var needless: bool             // 決めた入場を外せば残りがあるのに断った（検査のためだけに持つ）
  var asks: int -> Ask           // 読み終えて、まだ答えていない尋ね。other は、別の人だったと窓口係が決めた入場の番号で、無ければ0

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all { issued' = n, entries' = 0, used' = Set(), other' = Set(), decided' = Set(), needless' = false, asks' = PAIR.mapBy(q => NO_ASK) }
  action keepEntries = all { entries' = entries, used' = used, other' = other, decided' = decided, needless' = needless }

  // 決めた入場を外した時に、残りがあるか。
  def roomWithout(f: int): bool = used.exclude(Set(f)).size() < issued
  // その入場を、まだ別の人だったと決めていないか。
  def undecided(f: int): bool = f == 0 or used.contains(f)

  // 尋ねの、読む一歩。
  action readAsk(q: int, f: int): bool = all {
    asks.get(q) == NO_ASK, undecided(f),
    asks' = asks.set(q, { busy: true, other: f, room: roomWithout(f), unused: undecided(f) }), issued' = issued, keepEntries,
  }
  // 尋ねの、確定する一歩。
  action answer(w: str, q: int): bool = {
    val e = entries + 1
    val a = asks.get(q)
    val f = a.other
    val may = undecided(f) and roomWithout(f)
    val ok =
      if (w == "asRead") a.unused and a.room
      else if (w == "noLimit") may or decided != Set()
      else if (w == "ignoreDecision") used.size() < issued
      else may
    val o = if (ok and f != 0 and w != "ignoreDecision") Set(f) else Set()
    all {
      a != NO_ASK, entries < MOST, asks' = asks.set(q, NO_ASK), issued' = issued,
      entries' = if (ok) e else entries,
      used' = if (not(ok)) used else if (w == "keepUsed") used.union(Set(e)) else if (w == "notCounted" and f != 0) used.exclude(o) else if (w == "holderAsOther" and f != 0) used else used.exclude(o).union(Set(e)),
      other' = if (w == "keepUsed") other else if (w == "holderAsOther" and ok and f != 0) other.union(Set(e)) else other.union(o),
      decided' = decided.union(o),
      needless' = (needless or (not(ok) and may)),
    }
  }
  action stutter = all { issued' = issued, asks' = asks, keepEntries }
  action plan(w: str): bool = {
    nondet q = PAIR.oneOf()
    nondet f = 0.to(MOST).oneOf()
    any { readAsk(q, f), answer(w, q), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")               // 決まりを変えない。どの性質も通る
  action stepKeepUsed = plan("keepUsed")               // 別の人だったと決めた入場を、使い終えたに残したまま、持ち主の入場も使い終えたとする
  action stepHolderAsOther = plan("holderAsOther")     // 別の人の入場を使い終えたに残し、持ち主の入場のほうを、数えない側に入れる
  action stepNoLimit = plan("noLimit")                 // 一件でも決めてあれば、何度でも入れる
  action stepAsRead = plan("asRead")                   // 残りも、もう決めた入場かも、確かめ直さない
  action stepNotCounted = plan("notCounted")           // 決めて入れた持ち主の入場を、どの数え方にも入れない
  action stepIgnoreDecision = plan("ignoreDecision")   // 別の人だったと決めても、残りを求め直さない

  val usedWithinIssued = used.size() <= issued
  val everyEntryCounted = used.union(other) == 1.to(entries) and used.intersect(other) == Set()
  // 別の人だったと決めて入れたなら、その入場は使い終えたに残らない。
  val otherNeverUsed = decided.intersect(used) == Set()
  val onePerDecision = entries <= issued + decided.size()
  val refusedOnlyWhenFull = not(needless)
}
