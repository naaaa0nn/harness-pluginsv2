// 限りある部屋を、同時に求める客が取り合う（直す前）。
// 部屋の数、夜の数、捨てたものは「部屋の取り合い.qnt」と同じである。決め方だけが違う三つの案を並べる。
//
//   quint run "部屋の取り合い_直す前.qnt" --step=stepLookThenTake --invariant=withinRooms
//     → 違反。残りを見てから受けるまでに、ほかの客が成立する。最後の一室に二件が成立する。
//   quint run "部屋の取り合い_直す前.qnt" --step=stepHoldEachNight --invariant=refusedOnlyWhenFull
//     → 違反。一夜ずつ押さえると、まだ成立していない客のせいで断る。
//   quint run "部屋の取り合い_直す前.qnt" --step=stepStopAlone --invariant=withinRooms
//     → 違反。予約を見ずに部屋を止めると、約束した客に部屋が無い。
//   quint run "部屋の取り合い_直す前.qnt" --step=stepHoldEachNight --invariant=withinRooms
//     → 違反なし。部屋の数を超えないことだけを見ていると、空いているのに断ることに気づけない。
//   quint test "部屋の取り合い_直す前.qnt"
//     → 一人が断られ、押さえていた一人も泊まらず、部屋が一つも使われずに残る例。
module roomsBefore {
  type Slot = (str, int)
  pure val REQUESTS: Set[str] = Set("a", "b", "c")
  pure val NIGHTS: Set[int] = Set(1, 2)
  pure val STAYS: Set[Set[int]] = Set(Set(1), Set(2), Set(1, 2))
  pure val KINDS: Set[str] = Set("wa", "hanare")
  pure def rooms(kind: str): int = if (kind == "wa") 2 else 1

  var state: str -> str              // "new"、"asking"、"accepted"、"refused"、"quit"
  var wants: str -> Set[Slot]        // 求めた枠
  var held: str -> Set[Slot]         // 成立する前に押さえた枠
  var stopped: Set[int]
  var wrongRefusal: bool

  def sold(s: Slot): int =
    REQUESTS.filter(r => state.get(r) == "accepted" and wants.get(r).contains(s)).size()
      + (if (s._1 == "wa" and stopped.contains(s._2)) 1 else 0)
  def full(s: Slot): bool = sold(s) >= rooms(s._1)
  def heldByOthers(r: str, s: Slot): int = REQUESTS.filter(o => o != r and state.get(o) == "asking" and held.get(o).contains(s)).size()

  action init = all {
    state' = REQUESTS.mapBy(_ => "new"), wants' = REQUESTS.mapBy(_ => Set()),
    held' = REQUESTS.mapBy(_ => Set()), stopped' = Set(), wrongRefusal' = false,
  }

  action start(r: str, kind: str, nights: Set[int]): bool = all {
    state.get(r) == "new",
    state' = state.set(r, "asking"), wants' = wants.set(r, nights.map(n => (kind, n))),
    held' = held, stopped' = stopped, wrongRefusal' = wrongRefusal,
  }
  action finish(r: str, answer: str): bool = all {
    state' = state.set(r, answer), held' = held.set(r, Set()),
    wrongRefusal' = (wrongRefusal or (answer == "refused" and wants.get(r).forall(s => not(full(s))))),
    wants' = wants, stopped' = stopped,
  }

  // 案1：残りを見て（求めた枠を held に控え）、後で、見た時の答えのまま受ける。
  action look(r: str): bool = all {
    state.get(r) == "asking", held.get(r) == Set(), wants.get(r).forall(s => not(full(s))),
    held' = held.set(r, wants.get(r)),
    state' = state, wants' = wants, stopped' = stopped, wrongRefusal' = wrongRefusal,
  }
  action takeAsSeen(r: str): bool = all { state.get(r) == "asking", held.get(r) == wants.get(r), finish(r, "accepted") }

  // 案2：一夜ずつ押さえる。押さえた枠は、成立する前から残りを減らす。
  action hold(r: str, night: int): bool = {
    val mine = wants.get(r).filter(s => s._2 == night and not(held.get(r).contains(s)))
    all {
      state.get(r) == "asking", mine != Set(),
      if (mine.exists(s => sold(s) + heldByOthers(r, s) >= rooms(s._1))) finish(r, "refused")
      else if (held.get(r).union(mine) == wants.get(r)) finish(r, "accepted")
      else all {
        held' = held.set(r, held.get(r).union(mine)),
        state' = state, wants' = wants, stopped' = stopped, wrongRefusal' = wrongRefusal,
      }
    }
  }

  // 客が、受けてもらう前に求めるのをやめる。
  action quit(r: str): bool = all { state.get(r) == "asking", finish(r, "quit") }

  // 案3：設備の担当者が、予約を見ずに和室を一つ止める。
  action stopAlone(night: int): bool = all {
    not(stopped.contains(night)), stopped' = stopped.union(Set(night)),
    state' = state, wants' = wants, held' = held, wrongRefusal' = wrongRefusal,
  }
  // 残りを一度に判定して受ける。案3だけの誤りを見るために使う。
  action takeAtOnce(r: str): bool = all {
    state.get(r) == "asking", finish(r, if (wants.get(r).forall(s => not(full(s)))) "accepted" else "refused"),
  }

  action begin = {
    nondet r = REQUESTS.oneOf()
    nondet kind = KINDS.oneOf()
    nondet nights = STAYS.oneOf()
    start(r, kind, nights)
  }
  action step = stepLookThenTake
  action stepLookThenTake = { nondet r = REQUESTS.oneOf() any { begin, look(r), takeAsSeen(r) } }
  action stepHoldEachNight = { nondet r = REQUESTS.oneOf() nondet n = NIGHTS.oneOf() any { begin, hold(r, n), quit(r) } }
  action stepStopAlone = { nondet r = REQUESTS.oneOf() nondet n = NIGHTS.oneOf() any { begin, takeAtOnce(r), stopAlone(n) } }

  val withinRooms = KINDS.forall(k => NIGHTS.forall(n => sold((k, n)) <= rooms(k)))
  val refusedOnlyWhenFull = not(wrongRefusal)

  // 二夜目を押さえた客のせいで一人が断られ、押さえた客も泊まらない。離れは二夜とも空いたまま残る。
  run refusedAndEmptyTest =
    init.then(start("a", "hanare", Set(1, 2))).then(start("b", "hanare", Set(1, 2)))
      .then(hold("a", 1)).then(hold("b", 2)).then(hold("a", 2))
      .then(quit("b"))
      .expect(state.get("a") == "refused" and NIGHTS.forall(n => sold(("hanare", n)) == 0))
}
