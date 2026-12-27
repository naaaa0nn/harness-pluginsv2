// 残りが無い権利で、先の入場が別の人だったと決めて入れるとき、決めた件数までだけ入れ、増えた入場を数え漏らさないか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の精算の業務知識「残りを答えて入れる」、BDD-ADMISSION-SETTLEMENT-032
//     「使い終えた回数に加えず、『調べている』にする」         usedWithinIssued、everyEntryCounted
//     「決めた件数までは入れる」                               extraWithinDecided
//     「残りが0回でも」（残りがあれば、残りから使う）          extraOnlyWhenFull
//   入場の精算の業務知識 状態不変条件1                         usedWithinIssued
//   入場の精算の業務知識 状態不変条件2                         everyEntryCounted
//
// 尋ねは、残りと件数を読む一歩と、確定する一歩に分けた。間に、別の尋ねと、窓口係と榊の決定が確定できる。
// 捨てたもの：中にいるかと、外側のエリアと、一押しの番号（「オンライン入場で同時に尋ねられたとき.qnt」で調べる）、だれが負うと決めたか、窓口係の決定が正しいか。
// 権利は一つで、発行した回数は1回か2回、入場の記録は4件まで、同時の尋ねは2つまでである。
//
//   quint verify "残りが無い権利で入れたとき.qnt" --backend=tlc --invariants usedWithinIssued extraWithinDecided everyEntryCounted extraOnlyWhenFull → 違反なし
//   quint test "残りが無い権利で入れたとき.qnt" → 前件に届く例
module entries_after_other {
  type Ask = { busy: bool, room: bool, extra: bool }
  pure val PAIR: Set[int] = Set(1, 2)               // 重なる二つの尋ね
  pure val NO_ASK: Ask = { busy: false, room: false, extra: false }
  pure val MOST: int = 4                            // 入場の記録の上限

  var issued: int                // 発行した回数
  var entries: int               // 入場の記録の数。記録の番号は1から
  var used: Set[int]             // 使い終えた
  var checking: Set[int]         // 調べている
  var settled: Set[int]          // 増えた入場のうち、だれが負うかを決めたもの
  var notHolder: Set[int]        // 別の人だったと窓口係が決めた入場
  var asks: int -> Ask           // 読み終えて、まだ答えていない尋ね

  val hasRoom = used.size() < issued
  // 増えた入場は、だれが負うかを決めた後も数える。
  val hasExtra = notHolder.size() > checking.union(settled).size()

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    issued' = n, entries' = 0, used' = Set(), checking' = Set(), settled' = Set(), notHolder' = Set(), asks' = PAIR.mapBy(q => NO_ASK),
  }
  action keepEntries = all { entries' = entries, used' = used, checking' = checking, settled' = settled }

  // 尋ねの、読む一歩。
  action readAsk(q: int): bool = all {
    asks.get(q) == NO_ASK, asks' = asks.set(q, { busy: true, room: hasRoom, extra: hasExtra }), issued' = issued, notHolder' = notHolder, keepEntries,
  }
  // 尋ねの、確定する一歩。残りがあれば使い終え、無ければ、別の人だったと決めた件数まで「調べている」として入れる。どちらも確定の時点の値で判定する。
  action answer(q: int): bool = {
    val e = entries + 1
    all {
      asks.get(q) != NO_ASK, entries < MOST, asks' = asks.set(q, NO_ASK), issued' = issued, notHolder' = notHolder, settled' = settled,
      if (hasRoom) all { entries' = e, used' = used.union(Set(e)), checking' = checking }
      else if (hasExtra) all { entries' = e, used' = used, checking' = checking.union(Set(e)) }
      else all { entries' = entries, used' = used, checking' = checking },
    }
  }
  // 窓口係が、一件の入場を、別の人だったと決める。
  action decideOther(e: int): bool = all {
    used.union(checking).contains(e), not(notHolder.contains(e)), notHolder' = notHolder.union(Set(e)), issued' = issued, asks' = asks, keepEntries,
  }
  // 榊が、増えた入場をだれが負うかを決める。
  action settle(e: int): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), settled' = settled.union(Set(e)),
    issued' = issued, entries' = entries, used' = used, notHolder' = notHolder, asks' = asks,
  }
  action stutter = all { issued' = issued, notHolder' = notHolder, asks' = asks, keepEntries }

  action step = {
    nondet q = PAIR.oneOf()
    nondet e = 1.to(MOST).oneOf()
    any { readAsk(q), answer(q), decideOther(e), settle(e), stutter }
  }

  val usedWithinIssued = used.size() <= issued
  val extraWithinDecided = checking.union(settled).size() <= notHolder.size()
  val everyEntryCounted = and {
    used.union(checking).union(settled) == 1.to(entries),
    used.size() + checking.size() + settled.size() == entries,
  }
  val extraOnlyWhenFull = checking.union(settled) != Set() implies used.size() == issued

  // 前件に届く例
  // BDD-ADMISSION-SETTLEMENT-032：1回の権利で別の人が先に入り、そう決めて持ち主を入れる。同じ決定では、もう一度は入れない。
  run otherThenHolderTest =
    initWith(1).then(readAsk(1)).then(answer(1)).expect(used == Set(1)).then(decideOther(1)).then(readAsk(1)).then(answer(1))
      .expect(used == Set(1) and checking == Set(2)).then(readAsk(1)).then(answer(1)).expect(entries == 2)
  // 決めていなければ、残りが無い人を入れない。
  run notDecidedTest = initWith(1).then(readAsk(1)).then(answer(1)).then(readAsk(1)).then(answer(1)).expect(entries == 1)
  // だれが負うかを決めた後も、同じ決定では入れない。
  run afterSettledTest =
    initWith(1).then(readAsk(1)).then(answer(1)).then(decideOther(1)).then(readAsk(1)).then(answer(1)).then(settle(2)).then(readAsk(1)).then(answer(1))
      .expect(entries == 2 and settled == Set(2))
  // 一件の決定が、二つの入口から同時に使われる。
  run sameDecisionTogetherTest =
    initWith(1).then(readAsk(1)).then(answer(1)).then(decideOther(1)).then(readAsk(1)).then(readAsk(2)).then(answer(1)).then(answer(2))
      .expect(entries == 2 and checking == Set(2))
  // 残りがあるうちは、別の人だったと決めても、残りから使う。
  run roomFirstTest =
    initWith(2).then(readAsk(1)).then(answer(1)).then(decideOther(1)).then(readAsk(1)).then(answer(1)).expect(used == Set(1, 2) and checking == Set())
}
