// 残りが無い権利で、先の入場が別の人だったと決めて入れるとき、決めた件数までだけ入れ、増えた入場を数え漏らさないか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「残りが無い権利で入れたとき.qnt」と同じである。決まりを一つだけ外した六つの案を並べる。
//
//   quint verify "残りが無い権利で入れたとき_直す前.qnt" --backend=tlc --step=stepAddToUsed --invariants usedWithinIssued
//     → 違反。増えた入場も使い終えたに加えると、使い終えた回数が、発行した回数を超える（状態不変条件1）。
//   quint verify "残りが無い権利で入れたとき_直す前.qnt" --backend=tlc --step=stepNoLimit --invariants extraWithinDecided
//     → 違反。一件でも決めてあれば入れるとすると、一件の決定で何度でも入れる。
//   quint verify "残りが無い権利で入れたとき_直す前.qnt" --backend=tlc --step=stepCheckingOnly --invariants extraWithinDecided
//     → 違反。「調べている」入場だけを数えると、だれが負うかを決めた後に、同じ決定でもう一度入れる。
//   quint verify "残りが無い権利で入れたとき_直す前.qnt" --backend=tlc --step=stepExtraAsRead --invariants extraWithinDecided
//     → 違反。件数を読んだまま確定すると、二つの入口が、同じ一件の決定で一人ずつ入れる。
//   quint verify "残りが無い権利で入れたとき_直す前.qnt" --backend=tlc --step=stepNotCounted --invariants everyEntryCounted
//     → 違反。入場の記録だけを残し、「調べている」にしないと、どう数えたかを言えない入場が残る（状態不変条件2）。
//   quint verify "残りが無い権利で入れたとき_直す前.qnt" --backend=tlc --step=stepExtraFirst --invariants extraOnlyWhenFull
//     → 違反。残りを見ずに、決めた件数を先に使うと、残りがあるのに「調べている」になる。
module entries_after_other_before {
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
  // extra は、別の人だったと決めたことを理由に入れてよいか。target は、増えた入場の数え方（"checking"、"used"、"none"）。
  action answer(q: int, extra: bool, target: str, extraFirst: bool): bool = {
    val e = entries + 1
    val byExtra = extra and (extraFirst or not(hasRoom))
    all {
      asks.get(q) != NO_ASK, entries < MOST, asks' = asks.set(q, NO_ASK), issued' = issued, notHolder' = notHolder, settled' = settled,
      if (byExtra) all {
        entries' = e, used' = if (target == "used") used.union(Set(e)) else used, checking' = if (target == "checking") checking.union(Set(e)) else checking,
      }
      else if (hasRoom) all { entries' = e, used' = used.union(Set(e)), checking' = checking }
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

  action others = {
    nondet q = PAIR.oneOf()
    nondet e = 1.to(MOST).oneOf()
    any { readAsk(q), decideOther(e), settle(e), stutter }
  }
  action step = stepAddToUsed
  // 案1：増えた入場も、使い終えたに加える。
  action stepAddToUsed = { nondet q = PAIR.oneOf() any { others, answer(q, hasExtra, "used", false) } }
  // 案2：決めた件数を超えていないかを、確かめない。
  action stepNoLimit = { nondet q = PAIR.oneOf() any { others, answer(q, notHolder != Set(), "checking", false) } }
  // 案3：増えた入場のうち、「調べている」ものだけを数える。
  action stepCheckingOnly = { nondet q = PAIR.oneOf() any { others, answer(q, notHolder.size() > checking.size(), "checking", false) } }
  // 案4：件数を、読んだままにする。
  action stepExtraAsRead = { nondet q = PAIR.oneOf() any { others, answer(q, asks.get(q).extra, "checking", false) } }
  // 案5：増えた入場を、どの数え方にも入れない。
  action stepNotCounted = { nondet q = PAIR.oneOf() any { others, answer(q, hasExtra, "none", false) } }
  // 案6：残りがあっても、決めた件数を先に使う。
  action stepExtraFirst = { nondet q = PAIR.oneOf() any { others, answer(q, hasExtra, "checking", true) } }

  val usedWithinIssued = used.size() <= issued
  val extraWithinDecided = checking.union(settled).size() <= notHolder.size()
  val everyEntryCounted = and {
    used.union(checking).union(settled) == 1.to(entries),
    used.size() + checking.size() + settled.size() == entries,
  }
  val extraOnlyWhenFull = checking.union(settled) != Set() implies used.size() == issued
}
