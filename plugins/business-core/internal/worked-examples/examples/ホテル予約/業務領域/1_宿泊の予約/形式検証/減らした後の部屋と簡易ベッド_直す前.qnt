// ツインの部屋や簡易ベッドの数を減らしても、簡易ベッドが部屋の数を超えず、減らした数が元に戻らないか（直す前）。
// 数、性質と決まりの対応、捨てたものは「減らした後の部屋と簡易ベッド.qnt」と同じである。決め方だけが違う五つの案を並べる。
//
//   quint verify "減らした後の部屋と簡易ベッド_直す前.qnt" --backend=tlc --step=stepReduceAsAsked --invariants bedsFitTwins
//     → 違反。客の言った部屋だけを減らすと、簡易ベッドが部屋の数を超えて残る（状態不変条件2）。
//   quint verify "減らした後の部屋と簡易ベッド_直す前.qnt" --backend=tlc --step=stepBedsNotCounted --invariants everyPromiseCounted
//     → 違反。部屋に合わせて減った簡易ベッドを、戻した数に入れ忘れる（状態不変条件3）。
//   quint verify "減らした後の部屋と簡易ベッド_直す前.qnt" --backend=tlc --step=stepGiveBack --invariants neverGrowsBack
//     → 違反。直った部屋を、取り消した客に戻すと、減らした予約が元の数に戻る（遷移制約）。
//   quint verify "減らした後の部屋と簡易ベッド_直す前.qnt" --backend=tlc --step=stepAskAnyBeds --invariants bedsFitTwins
//     → 違反。部屋の数より多い簡易ベッドを、求めのまま受ける（状態不変条件2）。
//   quint verify "減らした後の部屋と簡易ベッド_直す前.qnt" --backend=tlc --step=stepIncrease --invariants neverGrowsBack
//     → 違反。減らした後に、同じ予約の数を増やす求めを受ける（遷移制約）。
module reducedBookingBefore {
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

  // 泊まりたいと求める。fits が偽なら、簡易ベッドがツインの部屋の数より多い求めを断らない（案4）。
  action ask(g: str, t: int, b: int, fits: bool): bool = {
    val ok = (b <= t or not(fits)) and t <= usable._1 - twinsUsed and b <= usable._2 - bedsUsed
    all {
      not(asked.get(g)), t + b > 0, asked' = asked.set(g, true),
      twins' = if (ok) twins.set(g, t) else twins, beds' = if (ok) beds.set(g, b) else beds,
      promised' = if (ok) promised.set(g, (t, b)) else promised, lowest' = if (ok) lowest.set(g, (t, b)) else lowest,
      returned' = returned, calledOff' = calledOff, usable' = usable,
    }
  }
  // 資料どおりに減らす。
  action reduce(g: str, t: int, b: int): bool = all {
    t <= twins.get(g), b <= beds.get(g), t + b < twins.get(g) + beds.get(g), keepOnly(g, t, min(b, t)),
    returned' = returned.setBy(g, p => plus(p, twins.get(g) - t, beds.get(g) - min(b, t))), calledOff' = calledOff,
  }
  // 案1：客の言った数だけを減らす。
  action reduceAsAsked(g: str, t: int, b: int): bool = all {
    t <= twins.get(g), b <= beds.get(g), t + b < twins.get(g) + beds.get(g), keepOnly(g, t, b),
    returned' = returned.setBy(g, p => plus(p, twins.get(g) - t, beds.get(g) - b)), calledOff' = calledOff,
  }
  // 案2：簡易ベッドも同じ数まで減らすが、戻した数には、客の言ったぶんだけを足す。
  action reduceBedsNotCounted(g: str, t: int, b: int): bool = all {
    t <= twins.get(g), b <= beds.get(g), t + b < twins.get(g) + beds.get(g), keepOnly(g, t, min(b, t)),
    returned' = returned.setBy(g, p => plus(p, twins.get(g) - t, beds.get(g) - b)), calledOff' = calledOff,
  }
  action callOffNight(g: str): bool = all {
    (twinsShort > 0 and twins.get(g) > 0) or (bedsShort > 0 and beds.get(g) > 0), keepOnly(g, 0, 0), returned' = returned,
    calledOff' = calledOff.setBy(g, p => plus(p, twins.get(g), beds.get(g))),
  }
  // 案3：直った部屋が残っていれば、ホテルの都合で取り消した客に1室を戻す。
  action giveBack(g: str): bool = all {
    calledOff.get(g)._1 > 0, twinsUsed < usable._1, keepOnly(g, twins.get(g) + 1, beds.get(g)), returned' = returned,
    calledOff' = calledOff.setBy(g, p => plus(p, -1, 0)),
  }
  // 案5：客が戻した部屋を、同じ予約に戻す求めを受ける。
  action increase(g: str): bool = all {
    returned.get(g)._1 > 0, twinsUsed < usable._1, keepOnly(g, twins.get(g) + 1, beds.get(g)), calledOff' = calledOff,
    returned' = returned.setBy(g, p => plus(p, -1, 0)),
  }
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

  // 案は一つずつ加える。ほかの操作は、資料どおりにする。
  action stepWith(way: str): bool = {
    nondet g = GUESTS.oneOf()
    nondet t = 0.to(MOST).oneOf()
    nondet b = 0.to(MOST).oneOf()
    nondet twin = Bool.oneOf()
    any {
      ask(g, t, b, way != "anyBeds"), callOffNight(g), breakDown(twin), backInUse(twin),
      if (way == "asAsked") reduceAsAsked(g, t, b) else if (way == "notCounted") reduceBedsNotCounted(g, t, b) else reduce(g, t, b),
      all { way == "giveBack", giveBack(g) },
      all { way == "increase", increase(g) },
    }
  }
  action step = stepReduceAsAsked
  action stepReduceAsAsked = stepWith("asAsked")
  action stepBedsNotCounted = stepWith("notCounted")
  action stepGiveBack = stepWith("giveBack")
  action stepAskAnyBeds = stepWith("anyBeds")
  action stepIncrease = stepWith("increase")

  val bedsFitTwins = GUESTS.forall(g => 0 <= beds.get(g) and beds.get(g) <= twins.get(g))
  val everyPromiseCounted = GUESTS.forall(g => and {
    promised.get(g)._1 == twins.get(g) + returned.get(g)._1 + calledOff.get(g)._1,
    promised.get(g)._2 == beds.get(g) + returned.get(g)._2 + calledOff.get(g)._2,
  })
  val neverGrowsBack = GUESTS.forall(g => lowest.get(g) == (twins.get(g), beds.get(g)))
}
