// 部屋と簡易ベッドを一緒に使う求めが、限りある数を取り合い、使える数が途中で減る（直す前）。
// 数と捨てたものは「部屋と簡易ベッド.qnt」と同じである。決め方だけが違う四つの案を並べる。
//
//   quint run "部屋と簡易ベッド_直す前.qnt" --step=stepLookThenTake --invariant=withinSupply
//     → 違反。残りを見てから受けるまでに、ほかの客が成立する。
//   quint run "部屋と簡易ベッド_直す前.qnt" --step=stepRoomThenBed --invariant=refusedOnlyWhenShort
//     → 違反。部屋を先に押さえ、簡易ベッドで断られる客がいると、その間に求めた客を、成立しない予約のために断る。
//   quint run "部屋と簡易ベッド_直す前.qnt" --step=stepReduceAlone --invariant=withinSupply
//     → 違反。予約を見ずに修繕で止めると、約束した客のぶんが足りない。
//   quint run "部屋と簡易ベッド_直す前.qnt" --step=stepRoomThenBed --invariant=withinSupply
//     → 違反なし。使える数を超えないことだけを見ていると、足りているのに断ることに気づけない。
//   quint run "部屋と簡易ベッド_直す前.qnt" --step=stepRefuseBreakdown --invariant=recordMatchesRooms
//     → 違反。残りが無いことを理由に壊れた届けを断ると、帳面にある部屋が、着いた客に無い。
//   quint run "部屋と簡易ベッド_直す前.qnt" --step=stepRefuseBreakdown --invariant=withinSupply
//     → 違反なし。帳面の上の数だけを見ていると、部屋が無いことに気づけない。
module hotelBefore {
  type Slot = (str, int)
  pure val REQUESTS: Set[str] = Set("a", "b", "c")
  pure val NIGHTS: Set[int] = Set(1, 2)
  pure val STAYS: Set[Set[int]] = Set(Set(1), Set(2), Set(1, 2))
  pure val WANTS: Set[Set[str]] = Set(Set("twin"), Set("twin", "bed"))
  pure val SLOTS: Set[Slot] = tuples(Set("twin", "bed"), NIGHTS)

  var state: str -> str           // "new"、"asking"、"seen"（残りを見た）、"holding"（部屋を押さえた）、"accepted"、"refused"
  var wants: str -> Set[Slot]
  var usable: Slot -> int         // 帳面の上の、使える数
  var working: Slot -> int        // 実際に使える数
  var wrongRefusal: bool

  def used(s: Slot): int = REQUESTS.filter(r => state.get(r) == "accepted" and wants.get(r).contains(s)).size()
  def held(s: Slot): int = REQUESTS.filter(r => state.get(r) == "holding" and s._1 == "twin" and wants.get(r).contains(s)).size()
  def short(r: str): bool = wants.get(r).exists(s => used(s) >= usable.get(s))

  action init = all {
    state' = REQUESTS.mapBy(_ => "new"), wants' = REQUESTS.mapBy(_ => Set()),
    usable' = SLOTS.mapBy(s => if (s._1 == "twin") 2 else 1), working' = SLOTS.mapBy(s => if (s._1 == "twin") 2 else 1), wrongRefusal' = false,
  }
  action begin = {
    nondet r = REQUESTS.oneOf()
    nondet want = WANTS.oneOf()
    nondet nights = STAYS.oneOf()
    all {
      state.get(r) == "new", state' = state.set(r, "asking"), wants' = wants.set(r, tuples(want, nights)),
      usable' = usable, working' = working, wrongRefusal' = wrongRefusal,
    }
  }
  action moveTo(r: str, value: str): bool = all {
    state' = state.set(r, value), wrongRefusal' = (wrongRefusal or (value == "refused" and not(short(r)))),
    wants' = wants, usable' = usable, working' = working,
  }

  // 案1：残りを見て、後で、見た時の答えのまま受ける。
  action look(r: str): bool = all { state.get(r) == "asking", not(short(r)), moveTo(r, "seen") }
  action takeAsSeen(r: str): bool = all { state.get(r) == "seen", moveTo(r, "accepted") }

  // 案2：部屋を先に押さえ、次に簡易ベッドを確かめる。
  action holdRoom(r: str): bool = all {
    state.get(r) == "asking",
    moveTo(r, if (wants.get(r).exists(s => s._1 == "twin" and used(s) + held(s) >= usable.get(s))) "refused" else "holding"),
  }
  action thenBed(r: str): bool = all {
    state.get(r) == "holding",
    moveTo(r, if (wants.get(r).exists(s => s._1 == "bed" and used(s) >= usable.get(s))) "refused" else "accepted"),
  }

  // 案3：設備の担当者が、予約を見ずに修繕で止める。
  action takeAtOnce(r: str): bool = all { state.get(r) == "asking", moveTo(r, if (short(r)) "refused" else "accepted") }
  action takeOutAlone(s: Slot): bool = all {
    usable.get(s) >= 1, usable' = usable.setBy(s, n => n - 1), working' = working.setBy(s, n => n - 1), state' = state, wants' = wants, wrongRefusal' = wrongRefusal,
  }

  // 案4：壊れた届けも、残りが無ければ断る。
  action breakDown(s: Slot): bool = all {
    working.get(s) >= 1, working' = working.setBy(s, n => n - 1),
    usable' = if (used(s) < usable.get(s)) usable.setBy(s, n => n - 1) else usable,
    state' = state, wants' = wants, wrongRefusal' = wrongRefusal,
  }

  action step = stepLookThenTake
  action stepLookThenTake = { nondet r = REQUESTS.oneOf() any { begin, look(r), takeAsSeen(r) } }
  action stepRoomThenBed = { nondet r = REQUESTS.oneOf() any { begin, holdRoom(r), thenBed(r) } }
  action stepReduceAlone = { nondet r = REQUESTS.oneOf() nondet s = SLOTS.oneOf() any { begin, takeAtOnce(r), takeOutAlone(s) } }
  action stepRefuseBreakdown = { nondet r = REQUESTS.oneOf() nondet s = SLOTS.oneOf() any { begin, takeAtOnce(r), breakDown(s) } }

  val withinSupply = SLOTS.forall(s => used(s) <= usable.get(s))
  val refusedOnlyWhenShort = not(wrongRefusal)
  val recordMatchesRooms = usable == working
}
