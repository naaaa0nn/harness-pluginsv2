// 限りある部屋を、同時に求める客が取り合う（直した後）。
// 確かめる決まり：宿泊の予約の業務知識「残り」「宿泊を求める」「部屋を止める」。
//
// 捨てたもの：客の名前、部屋の番号、料金、暦の日付。残りは数だけで決まるからである。
// 部屋は和室2・離れ1、夜は2つ、求めは3件に縮めた。二件が最後の一室を争い、もう一件が離れを使う場面まで作れる。
//
//   withinRooms         どのタイプのどの夜も、使う部屋が部屋の数を超えない
//   promiseKept         成立した約束の、客がまだ泊まる夜のすべてに、約束したタイプ以上の枠が一つある
//   refusedOnlyWhenFull 断った時に、求めた夜のどれかで、部屋が本当に埋まっていた
//
//   quint verify "部屋の取り合い.qnt" --backend=tlc --invariants withinRooms promiseKept refusedOnlyWhenFull   → 違反なし
//   quint test "部屋の取り合い.qnt"                                                                         → 前件に届く例
module rooms {
  type Slot = (str, int)
  pure val REQUESTS: Set[str] = Set("a", "b", "c")
  pure val NIGHTS: Set[int] = Set(1, 2)
  pure val STAYS: Set[Set[int]] = Set(Set(1), Set(2), Set(1, 2))
  pure val KINDS: Set[str] = Set("wa", "hanare")
  pure def rooms(kind: str): int = if (kind == "wa") 2 else 1

  var state: str -> str              // "new"、"accepted"、"refused"
  var promised: str -> str           // 約束したタイプ
  var staying: str -> Set[int]       // 客がまだ泊まる夜
  var uses: str -> Set[Slot]         // 使っている枠
  var stopped: Set[int]              // 和室を一つ止めた夜
  var wrongRefusal: bool             // 埋まっていないのに断ったことがある

  def taken(s: Slot): int =
    REQUESTS.filter(r => uses.get(r).contains(s)).size() + (if (s._1 == "wa" and stopped.contains(s._2)) 1 else 0)
  def full(s: Slot): bool = taken(s) >= rooms(s._1)
  pure def slots(kind: str, nights: Set[int]): Set[Slot] = nights.map(n => (kind, n))

  action init = all {
    state' = REQUESTS.mapBy(_ => "new"), promised' = REQUESTS.mapBy(_ => "wa"),
    staying' = REQUESTS.mapBy(_ => Set()), uses' = REQUESTS.mapBy(_ => Set()),
    stopped' = Set(), wrongRefusal' = false,
  }

  // 求めた夜の全部を、成立するその時の残りで一度に決める。
  action ask(r: str, kind: str, nights: Set[int]): bool = {
    val ok = slots(kind, nights).forall(s => not(full(s)))
    all {
      state.get(r) == "new",
      state' = state.set(r, if (ok) "accepted" else "refused"),
      promised' = promised.set(r, kind),
      staying' = staying.set(r, if (ok) nights else Set()),
      uses' = uses.set(r, if (ok) slots(kind, nights) else Set()),
      wrongRefusal' = (wrongRefusal or (not(ok) and slots(kind, nights).forall(s => not(full(s))))),
      stopped' = stopped,
    }
  }

  // 客が、ある夜から後は泊まらないと決まる。取りやめ、不泊、早発ち、短縮のどれも同じ一歩である。
  action leaveFrom(r: str, night: int): bool = all {
    staying.get(r).exists(n => n >= night),
    staying' = staying.set(r, staying.get(r).filter(n => n < night)),
    uses' = uses.set(r, uses.get(r).filter(s => s._2 < night)),
    state' = state, promised' = promised, stopped' = stopped, wrongRefusal' = wrongRefusal,
  }

  // 和室を一つ止める。足りなくなる夜は、止めるのと一緒に、和室の一件を離れへ移す。移せなければ止めない。
  action stop(night: int, moved: str): bool = {
    val short = full(("wa", night))
    all {
      not(stopped.contains(night)),
      not(short) or (uses.get(moved).contains(("wa", night)) and not(full(("hanare", night)))),
      stopped' = stopped.union(Set(night)),
      uses' = if (short) uses.set(moved, uses.get(moved).exclude(Set(("wa", night))).union(Set(("hanare", night)))) else uses,
      state' = state, promised' = promised, staying' = staying, wrongRefusal' = wrongRefusal,
    }
  }

  action stutter = all {
    state' = state, promised' = promised, staying' = staying, uses' = uses, stopped' = stopped, wrongRefusal' = wrongRefusal,
  }

  action step = {
    nondet r = REQUESTS.oneOf()
    nondet kind = KINDS.oneOf()
    nondet nights = STAYS.oneOf()
    nondet night = NIGHTS.oneOf()
    any { ask(r, kind, nights), leaveFrom(r, night), stop(night, r), stutter }
  }

  val withinRooms = KINDS.forall(k => NIGHTS.forall(n => taken((k, n)) <= rooms(k)))
  val promiseKept = REQUESTS.forall(r => and {
    uses.get(r).map(s => s._2) == staying.get(r),
    uses.get(r).size() == staying.get(r).size(),
    uses.get(r).forall(s => promised.get(r) == "wa" or s._1 == "hanare"),
  })
  val refusedOnlyWhenFull = not(wrongRefusal)

  // 前件に届く例
  // 離れの約束が一件も無いのに、離れを断る。和室の約束が、離れの枠を使っている。
  run movedStayUsesUpperRoomTest =
    init.then(ask("a", "wa", Set(1))).then(ask("b", "wa", Set(1))).then(stop(1, "a"))
      .then(ask("c", "hanare", Set(1))).expect(state.get("c") == "refused" and withinRooms)
  // 移した約束が取りやめになると、戻るのは離れで、和室ではない。
  run upperRoomComesBackTest =
    init.then(ask("a", "wa", Set(1))).then(ask("b", "wa", Set(1))).then(stop(1, "a")).then(leaveFrom("a", 1))
      .expect(full(("wa", 1)) and not(full(("hanare", 1))))
  // 断った後に取りやめが出て、部屋が空く。断った時には埋まっていたので、誤りではない。
  run freedAfterRefusalTest =
    init.then(ask("a", "hanare", Set(1))).then(ask("b", "hanare", Set(1))).then(leaveFrom("a", 1))
      .expect(state.get("b") == "refused" and not(full(("hanare", 1))) and refusedOnlyWhenFull)
  // 一夜でも埋まっていれば、空いている夜も約束しない。
  run allNightsOrNoneTest =
    init.then(ask("a", "hanare", Set(2))).then(ask("b", "hanare", Set(1, 2)))
      .expect(state.get("b") == "refused" and not(full(("hanare", 1))))
}
