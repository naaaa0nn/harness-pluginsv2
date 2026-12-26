// ツインの部屋や簡易ベッドの数を減らしても、簡易ベッドが部屋の数を超えず、減らした数が元に戻らないか（直した後）。
//
// 確かめる決まり（宿泊の予約の業務知識）と、性質の名前：
//   状態不変条件2「簡易ベッドは、同じ予約のツインの部屋の数を超えない」   bedsFitTwins
//   状態不変条件3「約束した数は、行き先のどれかにある」                   everyPromiseCounted（一部の数だけを減らしても成り立つ）
//   遷移制約「減らした予約は、元の数に戻らない」                           neverGrowsBack
//
// 捨てたもの：客の名前、部屋の番号、料金、日付、知らせる客を選ぶ順、修繕。減らす決まりは夜ごとに決まるので、夜は1つにした。
// ツイン2室、簡易ベッド2台、求めは2件に縮めた。シングルの求めは、ツインの部屋の数が0の求めとして置く。
//
// 「足りない客に知らせる」は、客が、その夜の全部か、足りないものだけを取り消すと定める。
// step は、その夜の全部を取り消す形だけを試す。足りないものだけを取り消す形は、別の二つの step で試す。
//   stepShortOnly          資料の文のとおり、足りないものだけを取り消す。
//   stepShortOnlyWithBeds  足りない部屋を取り消した後、簡易ベッドも部屋と同じ数まで減らす。資料には書かれていない。
//
//   quint verify "減らした後の部屋と簡易ベッド.qnt" --backend=tlc --invariants bedsFitTwins everyPromiseCounted neverGrowsBack   → 違反なし
//   quint verify "減らした後の部屋と簡易ベッド.qnt" --backend=tlc --step=stepShortOnly --invariants bedsFitTwins
//     → 違反。部屋だけが足りない夜に、客が足りない部屋だけを取り消すと、簡易ベッドが部屋の数を超えて残る。
//   quint verify "減らした後の部屋と簡易ベッド.qnt" --backend=tlc --step=stepShortOnlyWithBeds --invariants bedsFitTwins everyPromiseCounted neverGrowsBack
//     → 違反なし。簡易ベッドも同じ数まで減らせば、足りないものだけを取り消しても超えない。
//   quint test "減らした後の部屋と簡易ベッド.qnt"   → 前件に届く例
module reducedBooking {
  pure val GUESTS: Set[str] = Set("a", "b")
  pure val MOST: int = 2

  var asked: str -> bool
  var twins: str -> int             // その夜にまだ使う、ツインの部屋の数
  var beds: str -> int              // その夜にまだ使う、簡易ベッドの数
  var promised: str -> (int, int)   // 成立した時に約束した数。部屋、簡易ベッドの順
  var returned: str -> (int, int)   // 客が戻した数
  var calledOff: str -> (int, int)  // ホテルの都合で取り消した数
  var usable: (int, int)            // 使える数
  var lowest: str -> (int, int)     // 成立してから今までに、まだ使う数がいちばん少なかった時の数

  pure def min(x: int, y: int): int = if (x < y) x else y
  pure def plus(p: (int, int), x: int, y: int): (int, int) = (p._1 + x, p._2 + y)
  val twinsUsed = GUESTS.fold(0, (sum, g) => sum + twins.get(g))
  val bedsUsed = GUESTS.fold(0, (sum, g) => sum + beds.get(g))
  val twinsShort = twinsUsed - usable._1      // 0より大きければ、足りない数
  val bedsShort = bedsUsed - usable._2

  action init = all {
    asked' = GUESTS.mapBy(_ => false), twins' = GUESTS.mapBy(_ => 0), beds' = GUESTS.mapBy(_ => 0),
    promised' = GUESTS.mapBy(_ => (0, 0)), returned' = GUESTS.mapBy(_ => (0, 0)), calledOff' = GUESTS.mapBy(_ => (0, 0)),
    usable' = (MOST, MOST), lowest' = GUESTS.mapBy(_ => (0, 0)),
  }
  // 残る数を決めて確定する。控えの lowest は、いちばん少なかった数を持つ。
  action keepOnly(g: str, t: int, b: int): bool = all {
    twins' = twins.set(g, t), beds' = beds.set(g, b), lowest' = lowest.set(g, (min(lowest.get(g)._1, t), min(lowest.get(g)._2, b))),
    asked' = asked, promised' = promised, usable' = usable,
  }

  // 泊まりたいと求める。簡易ベッドがツインの部屋の数より多い求めと、足りない求めは断る。
  action ask(g: str, t: int, b: int): bool = {
    val ok = b <= t and t <= usable._1 - twinsUsed and b <= usable._2 - bedsUsed
    all {
      not(asked.get(g)), t + b > 0, asked' = asked.set(g, true),
      twins' = if (ok) twins.set(g, t) else twins, beds' = if (ok) beds.set(g, b) else beds,
      promised' = if (ok) promised.set(g, (t, b)) else promised, lowest' = if (ok) lowest.set(g, (t, b)) else lowest,
      returned' = returned, calledOff' = calledOff, usable' = usable,
    }
  }
  // 予約を減らす。残る簡易ベッドが、残る部屋の数より多ければ、同じ数まで減らす。
  action reduce(g: str, t: int, b: int): bool = {
    val bedsLeft = min(b, t)
    all {
      t <= twins.get(g), b <= beds.get(g), t + b < twins.get(g) + beds.get(g), keepOnly(g, t, bedsLeft),
      returned' = returned.setBy(g, p => plus(p, twins.get(g) - t, beds.get(g) - bedsLeft)), calledOff' = calledOff,
    }
  }
  // 足りない客に知らせ、t 室と b 台を残して取り消す。
  action callOff(g: str, t: int, b: int): bool = all {
    keepOnly(g, t, b), returned' = returned,
    calledOff' = calledOff.setBy(g, p => plus(p, twins.get(g) - t, beds.get(g) - b)),
  }
  def usesShort(g: str): bool = (twinsShort > 0 and twins.get(g) > 0) or (bedsShort > 0 and beds.get(g) > 0)
  // 足りない数だけを引いた、残る数。
  def twinsKept(g: str): int = if (twinsShort > 0) twins.get(g) - min(twinsShort, twins.get(g)) else twins.get(g)
  def bedsKept(g: str): int = if (bedsShort > 0) beds.get(g) - min(bedsShort, beds.get(g)) else beds.get(g)

  action callOffNight(g: str): bool = all { usesShort(g), callOff(g, 0, 0) }
  action callOffShortOnly(g: str): bool = all { usesShort(g), callOff(g, twinsKept(g), bedsKept(g)) }
  action callOffShortWithBeds(g: str): bool = all { usesShort(g), callOff(g, twinsKept(g), min(bedsKept(g), twinsKept(g))) }
  action breakDown(twin: bool): bool = all {
    if (twin) usable._1 > 0 else usable._2 > 0,
    usable' = if (twin) plus(usable, -1, 0) else plus(usable, 0, -1), keepBookings,
  }
  action backInUse(twin: bool): bool = all {
    if (twin) usable._1 < MOST else usable._2 < MOST,
    usable' = if (twin) plus(usable, 1, 0) else plus(usable, 0, 1), keepBookings,
  }
  action keepBookings = all {
    asked' = asked, twins' = twins, beds' = beds, promised' = promised, returned' = returned, calledOff' = calledOff, lowest' = lowest,
  }
  action stutter = all { usable' = usable, keepBookings }

  action others = {
    nondet g = GUESTS.oneOf()
    nondet t = 0.to(MOST).oneOf()
    nondet b = 0.to(MOST).oneOf()
    nondet twin = Bool.oneOf()
    any { ask(g, t, b), reduce(g, t, b), callOffNight(g), breakDown(twin), backInUse(twin), stutter }
  }
  action step = others
  action stepShortOnly = { nondet g = GUESTS.oneOf() any { others, callOffShortOnly(g) } }
  action stepShortOnlyWithBeds = { nondet g = GUESTS.oneOf() any { others, callOffShortWithBeds(g) } }

  val bedsFitTwins = GUESTS.forall(g => 0 <= beds.get(g) and beds.get(g) <= twins.get(g))
  val everyPromiseCounted = GUESTS.forall(g => and {
    promised.get(g)._1 == twins.get(g) + returned.get(g)._1 + calledOff.get(g)._1,
    promised.get(g)._2 == beds.get(g) + returned.get(g)._2 + calledOff.get(g)._2,
  })
  val neverGrowsBack = GUESTS.forall(g => lowest.get(g) == (twins.get(g), beds.get(g)))

  // 前件に届く例
  // 2室と簡易ベッド2台の予約から1室を減らすと、簡易ベッドも1台になる。
  run bedFollowsRoomTest =
    init.then(ask("a", 2, 2)).then(reduce("a", 1, 2)).expect(twins.get("a") == 1 and beds.get("a") == 1 and returned.get("a") == (1, 1))
  // 簡易ベッドだけを減らしても、部屋は変わらない。
  run bedOnlyTest = init.then(ask("a", 2, 2)).then(reduce("a", 2, 1)).expect(twins.get("a") == 2 and beds.get("a") == 1)
  // シングルの求めに、簡易ベッドは付かない。
  run singleWithBedTest = init.then(ask("a", 0, 1)).expect(promised.get("a") == (0, 0))
  // 客が一部を戻した後に部屋が壊れ、残りをホテルの都合で取り消す。二つの数は混ざらない。
  run returnedThenCalledOffTest =
    init.then(ask("a", 2, 1)).then(reduce("a", 1, 1)).then(breakDown(true)).then(breakDown(true)).then(callOffNight("a"))
      .expect(returned.get("a") == (1, 0) and calledOff.get("a") == (1, 1))
  // 1室だけが足りない夜に、足りない1室だけを取り消すと、1室に簡易ベッドが2台残る。
  run shortRoomOnlyTest =
    init.then(ask("a", 2, 2)).then(breakDown(true)).then(callOffShortOnly("a")).expect(twins.get("a") == 1 and beds.get("a") == 2)
  // 取り消した後に部屋が直り、残りができても、予約は増えない。
  run repairedAfterCallOffTest =
    init.then(ask("a", 2, 1)).then(breakDown(true)).then(callOffNight("a")).then(backInUse(true))
      .expect(twinsShort == -2 and twins.get("a") == 0 and calledOff.get("a") == (2, 1))
}
