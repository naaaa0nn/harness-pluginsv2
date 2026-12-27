// 先の入場が別の人だったと決めて、残りの無い権利で入れるとき、一件の決定で一度だけ入れ、どの入場も数え漏らさないか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の集計の業務知識「残りを答えて入れる」、BDD-ADMISSION-COUNT-032
//     別の人だったと決めた入場を外して、残りを求め直す            usedWithinIssued、otherNeverUsed
//     一件の決定で入れるのは、一度だけである                      onePerDecision
//     残りが無いのは、持ち主が使い切った時だけである              refusedOnlyWhenFull
//   入場の集計の業務知識 状態不変条件1                            usedWithinIssued
//   入場の集計の業務知識 状態不変条件2                            everyEntryCounted
//
// 尋ねは、残りを読む一歩と、確定する一歩に分けた。間に、別の尋ねが確定できる。決定は、入れることと一緒に確定する。
// 捨てたもの：中にいるかと、外側のエリアと、一押しの番号（「オンライン入場で同時に尋ねられたとき.qnt」で調べる）、窓口係の決定が正しいか。
// 権利は一つで、発行した回数は1回か2回、入場の記録は4件まで、同時の尋ねは2つまでである。
//
//   quint verify "残りが無い権利で入れたとき.qnt" --backend=tlc --invariants usedWithinIssued otherNeverUsed onePerDecision everyEntryCounted refusedOnlyWhenFull → 違反なし
//   quint test "残りが無い権利で入れたとき.qnt" → 前件に届く例
module entries_after_other {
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
  // 尋ねの、確定する一歩。決めた入場を外して残りを求め直し、残りがあれば、決定と、新しい入場を一緒に残す。どちらも確定の時点の値で判定する。
  action answer(q: int): bool = {
    val e = entries + 1
    val f = asks.get(q).other
    val ok = undecided(f) and roomWithout(f)
    all {
      asks.get(q) != NO_ASK, entries < MOST, asks' = asks.set(q, NO_ASK), issued' = issued,
      entries' = if (ok) e else entries,
      used' = if (ok) used.exclude(Set(f)).union(Set(e)) else used,
      other' = if (ok and f != 0) other.union(Set(f)) else other,
      decided' = if (ok and f != 0) decided.union(Set(f)) else decided,
      needless' = (needless or (not(ok) and undecided(f) and roomWithout(f))),
    }
  }
  action stutter = all { issued' = issued, asks' = asks, keepEntries }
  action step = {
    nondet q = PAIR.oneOf()
    nondet f = 0.to(MOST).oneOf()
    any { readAsk(q, f), answer(q), stutter }
  }

  val usedWithinIssued = used.size() <= issued
  val everyEntryCounted = used.union(other) == 1.to(entries) and used.intersect(other) == Set()
  // 別の人だったと決めて入れたなら、その入場は使い終えたに残らない。
  val otherNeverUsed = decided.intersect(used) == Set()
  val onePerDecision = entries <= issued + decided.size()
  val refusedOnlyWhenFull = not(needless)

  // 前件に届く例
  action enter(q: int, f: int): bool = readAsk(q, f).then(answer(q))
  // BDD-ADMISSION-COUNT-032：1回の権利で別の人が先に入り、そう決めて持ち主を入れる。使い終えたのは、持ち主の入場である。その後は、決めなければ入れない。
  run otherThenHolderTest =
    initWith(1).then(enter(1, 0)).then(enter(1, 1)).expect(used == Set(2) and other == Set(1)).then(enter(1, 0)).expect(entries == 2)
  // 決めていなければ、残りが無い人を入れない。
  run notDecidedTest = initWith(1).then(enter(1, 0)).then(enter(1, 0)).expect(entries == 1)
  // 一件の決定が、二つの入口から同時に使われる。
  run sameDecisionTogetherTest =
    initWith(1).then(enter(1, 0)).then(readAsk(1, 1)).then(readAsk(2, 1)).then(answer(1)).then(answer(2)).expect(entries == 2 and used == Set(2))
  // 残りが1回ある時に、中にいる記録を別の人だったと決める。持ち主の残りは、減らない。
  run roomFirstTest = initWith(2).then(enter(1, 0)).then(enter(1, 1)).expect(used == Set(2) and other == Set(1)).then(enter(1, 0)).expect(used == Set(2, 3))
}
