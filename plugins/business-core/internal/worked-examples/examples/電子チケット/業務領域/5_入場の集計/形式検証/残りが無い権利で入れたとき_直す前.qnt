// 残りが無い権利で入れたとき.qnt の決まりを、一つずつ変える。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、残りが無い権利で入れたとき.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module entries_after_other_before {
  type Ask = { busy: bool, room: bool, extra: bool }
  pure val PAIR: Set[int] = Set(1, 2)               // 重なる二つの尋ね
  pure val NO_ASK: Ask = { busy: false, room: false, extra: false }
  pure val MOST: int = 4                            // 入場の記録の上限

  var issued: int                // 発行した回数
  var entries: int               // 入場の記録の数。記録の番号は1から
  var used: Set[int]             // 使い終えた
  var excess: Set[int]           // 超えた
  var notHolder: Set[int]        // 別の人だったと窓口係が決めた入場
  var asks: int -> Ask           // 読み終えて、まだ答えていない尋ね

  val hasRoom = used.size() < issued
  val hasExtra = notHolder.size() > excess.size()

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    issued' = n, entries' = 0, used' = Set(), excess' = Set(), notHolder' = Set(), asks' = PAIR.mapBy(q => NO_ASK),
  }
  action keepEntries = all { entries' = entries, used' = used, excess' = excess }

  // 尋ねの、読む一歩。
  action readAsk(q: int): bool = all {
    asks.get(q) == NO_ASK, asks' = asks.set(q, { busy: true, room: hasRoom, extra: hasExtra }), issued' = issued, notHolder' = notHolder, keepEntries,
  }
  // extra は、別の人だったと決めたことを理由に入れてよいか。target は、増えた入場の数え方（"excess"、"used"、"none"）。
  action answer(q: int, extra: bool, target: str, extraFirst: bool): bool = {
    val e = entries + 1
    val byExtra = extra and (extraFirst or not(hasRoom))
    all {
      asks.get(q) != NO_ASK, entries < MOST, asks' = asks.set(q, NO_ASK), issued' = issued, notHolder' = notHolder,
      if (byExtra) all {
        entries' = e, used' = if (target == "used") used.union(Set(e)) else used, excess' = if (target == "excess") excess.union(Set(e)) else excess,
      }
      else if (hasRoom) all { entries' = e, used' = used.union(Set(e)), excess' = excess }
      else all { entries' = entries, used' = used, excess' = excess },
    }
  }
  // 窓口係が、一件の入場を、別の人だったと決める。
  action decideOther(e: int): bool = all {
    used.union(excess).contains(e), not(notHolder.contains(e)), notHolder' = notHolder.union(Set(e)), issued' = issued, asks' = asks, keepEntries,
  }
  action stutter = all { issued' = issued, notHolder' = notHolder, asks' = asks, keepEntries }

  action others = {
    nondet q = PAIR.oneOf()
    nondet e = 1.to(MOST).oneOf()
    any { readAsk(q), decideOther(e), stutter }
  }
  action plan(extra: int -> bool, target: str, extraFirst: bool): bool = {
    nondet q = PAIR.oneOf()
    any { others, answer(q, extra.get(q), target, extraFirst) }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan(PAIR.mapBy(_ => hasExtra), "excess", false) // 決まりを変えない。どの性質も通る
  action stepAddToUsed = plan(PAIR.mapBy(_ => hasExtra), "used", false) // 増えた入場も、使い終えたに加える
  action stepNoLimit = plan(PAIR.mapBy(_ => notHolder != Set()), "excess", false) // 一件でも決めてあれば、何度でも入れる
  action stepExtraAsRead = plan(PAIR.mapBy(q => asks.get(q).extra), "excess", false) // 決めた件数を、確かめ直さない
  action stepNotCounted = plan(PAIR.mapBy(_ => hasExtra), "none", false) // 増えた入場を、どの数え方にも入れない
  action stepExtraFirst = plan(PAIR.mapBy(_ => hasExtra), "excess", true) // 残りがあっても、決めた件数を先に使う

  val usedWithinIssued = used.size() <= issued
  val extraWithinDecided = excess.size() <= notHolder.size()
  val everyEntryCounted = and {
    used.union(excess) == 1.to(entries),
    used.size() + excess.size() == entries,
  }
  val extraOnlyWhenFull = excess != Set() implies used.size() == issued
}
