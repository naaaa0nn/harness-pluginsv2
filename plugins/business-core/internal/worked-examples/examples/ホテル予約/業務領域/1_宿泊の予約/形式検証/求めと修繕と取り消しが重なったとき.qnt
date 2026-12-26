// 求め、減らすこと、修繕、壊れた届け、取り消しの判定が重なっても、約束が守られるか（直した後）。
//
// 確かめる決まりと、性質の名前：
//   BDD-HOTEL-BOOKING-008「求めた夜の、部屋と簡易ベッドの残り」が確定までに変わる   overOnlyByBreakdown、refusedOnlyWhenShort
//   BDD-HOTEL-BOOKING-009「修繕で止める夜の残り」が確定までに変わる                 overOnlyByBreakdown
//   BDD-HOTEL-BOOKING-011「取り消す夜の足りない数」が確定までに変わる               calledOffOnlyWhenShort、everyPromiseCounted
//   BDD-HOTEL-BOOKING-010「壊れた届けは、先に予約が成立していても残る」              shortageReported
//
// 一つの判定を、残りや足りない数を読む一歩と、確定する一歩に分ける。間に、ほかの判定が先に確定できる。
// 直した後は、確定の時点の残り、足りない数、予約がまだ使う数で判定し直す。
//
// 捨てたもの：客の名前、部屋の番号、料金、日付、知らせる客を選ぶ順、一晩の中の一部だけを減らすこと。
// ツイン2室、簡易ベッド1台、夜は2つ、求めは2件に縮めた。一件はツイン1室を求め、簡易ベッドは求めるか求めないかである。
// 2件は中身で区別しないので、a、b の順に求めることにした。入れ替えても、起きることは同じである。
//
//   quint verify "求めと修繕と取り消しが重なったとき.qnt" --backend=tlc --invariants overOnlyByBreakdown refusedOnlyWhenShort calledOffOnlyWhenShort everyPromiseCounted shortageReported   → 違反なし
//   quint test "求めと修繕と取り消しが重なったとき.qnt"   → 前件に届く例。どれも、読んだ後に残りか足りない数が変わる
module hotelOverlap {
  type Slot = (str, int)        // 使えるものと、夜
  type Read = { what: str, who: str, slots: Set[Slot], ok: bool }   // 判定の途中のもの。ok は、読んだ時の答え
  pure val GUESTS: Set[str] = Set("a", "b")
  pure val NIGHTS: Set[int] = Set(1, 2)
  pure val STAYS: Set[Set[int]] = Set(Set(1), Set(2), Set(1, 2))
  pure val WANTS: Set[Set[str]] = Set(Set("twin"), Set("twin", "bed"))
  pure val SLOTS: Set[Slot] = tuples(Set("twin", "bed"), NIGHTS)
  pure def capacity(s: Slot): int = if (s._1 == "twin") 2 else 1

  var asked: Set[str]                // 求めを出した客
  var promised: str -> Set[Slot]
  var uses: str -> Set[Slot]         // まだ使うもの
  var returned: str -> Set[Slot]     // 客が戻したもの
  var calledOff: str -> Set[Slot]    // ホテルの都合で取り消したもの
  var usable: Slot -> int
  var broken: Set[Slot]              // 壊れた届けを受けたもの
  var reported: Set[Slot]            // 足りない数があると、予約係に返したもの
  var reads: Set[Read]               // 読んだが、まだ確定していない判定
  var wrongRefusal: bool             // 足りているのに断ったことがある
  var wrongCallOff: bool             // 足りない数が0なのに、まだ泊まるつもりの客を取り消したことがある

  def used(s: Slot): int = GUESTS.filter(g => uses.get(g).contains(s)).size()
  def enough(slots: Set[Slot]): bool = slots.forall(s => used(s) + 1 <= usable.get(s))
  def short(s: Slot): bool = used(s) > usable.get(s)
  def night(g: str, n: int): Set[Slot] = uses.get(g).filter(s => s._2 == n)

  action init = all {
    asked' = Set(), promised' = GUESTS.mapBy(_ => Set()), uses' = GUESTS.mapBy(_ => Set()), returned' = GUESTS.mapBy(_ => Set()),
    calledOff' = GUESTS.mapBy(_ => Set()), usable' = SLOTS.mapBy(s => capacity(s)), broken' = Set(), reported' = Set(), reads' = Set(),
    wrongRefusal' = false, wrongCallOff' = false,
  }
  action keepBookings = all { promised' = promised, uses' = uses, returned' = returned, calledOff' = calledOff }
  action keepSupply = all { usable' = usable, broken' = broken, reported' = reported }
  action keepFlags = all { wrongRefusal' = wrongRefusal, wrongCallOff' = wrongCallOff }

  // 一歩目：残り、足りない数、予約がまだ使う数を読み、答えを決める。
  // 重なる判定は二つまでとした。調べる回数の上限であり、業務の上限ではない。
  action start(r: Read): bool = all { reads.size() < 2, reads' = reads.union(Set(r)), keepBookings, keepSupply, keepFlags }
  action readAsk(g: str, want: Set[str], nights: Set[int]): bool = {
    val slots = tuples(want, nights)
    all { not(asked.contains(g)), g == "a" or asked.contains("a"), asked' = asked.union(Set(g)), start({ what: "ask", who: g, slots: slots, ok: enough(slots) }) }
  }
  action readReduce(g: str, n: int): bool = all {
    night(g, n) != Set(), asked' = asked, start({ what: "reduce", who: g, slots: night(g, n), ok: true }),
  }
  action readCallOff(g: str, n: int): bool = all {
    night(g, n).exists(s => short(s)), asked' = asked, start({ what: "callOff", who: g, slots: night(g, n), ok: true }),
  }
  // 修繕の申し出は、ほかに使えないものが無いときだけ来るとした。状態を減らすためであり、業務の決まりではない。
  action readRepair(s: Slot): bool = all {
    SLOTS.forall(x => usable.get(x) == capacity(x)), asked' = asked,
    start({ what: "repair", who: "-", slots: Set(s), ok: enough(Set(s)) }),
  }
  // 壊れた届けの ok は、読んだ時に、減らした後の使える数で足りていたかを示す。壊れるのは1回までとした。
  action readBroken(s: Slot): bool = all {
    broken == Set(), reads.forall(r => r.what != "broken"), usable.get(s) >= 1,
    asked' = asked, start({ what: "broken", who: "-", slots: Set(s), ok: enough(Set(s)) }),
  }

  // 二歩目：確定する。読んだ時の答えではなく、確定の時点の行で判定し直す。
  action commitAsk(r: Read): bool = {
    val ok = enough(r.slots)
    all {
      promised' = if (ok) promised.set(r.who, r.slots) else promised, uses' = if (ok) uses.set(r.who, r.slots) else uses,
      wrongRefusal' = (wrongRefusal or (not(ok) and enough(r.slots))), wrongCallOff' = wrongCallOff,
      returned' = returned, calledOff' = calledOff, keepSupply,
    }
  }
  action commitReduce(r: Read): bool = {
    val gone = r.slots.intersect(uses.get(r.who))
    all {
      uses' = uses.setBy(r.who, u => u.exclude(gone)), returned' = returned.setBy(r.who, u => u.union(gone)),
      calledOff' = calledOff, promised' = promised, keepSupply, keepFlags,
    }
  }
  action commitCallOff(r: Read): bool = {
    val gone = if (r.slots.exists(s => short(s))) r.slots.intersect(uses.get(r.who)) else Set()
    all {
      uses' = uses.setBy(r.who, u => u.exclude(gone)), calledOff' = calledOff.setBy(r.who, u => u.union(gone)),
      wrongCallOff' = (wrongCallOff or (gone.intersect(uses.get(r.who)) != Set() and r.slots.forall(s => not(short(s))))), wrongRefusal' = wrongRefusal,
      returned' = returned, promised' = promised, keepSupply,
    }
  }
  action commitRepair(r: Read): bool = {
    val ok = enough(r.slots)
    all {
      usable' = if (ok) SLOTS.mapBy(s => if (r.slots.contains(s)) usable.get(s) - 1 else usable.get(s)) else usable,
      broken' = broken, reported' = reported, keepBookings, keepFlags,
    }
  }
  // 壊れたことは、残りが無くても必ず残す。足りなくなれば、足りない数を返す。
  action commitBroken(r: Read): bool = {
    val ok = enough(r.slots)
    all {
      usable' = SLOTS.mapBy(s => if (r.slots.contains(s) and usable.get(s) > 0) usable.get(s) - 1 else usable.get(s)),
      broken' = r.slots, reported' = if (ok) reported else reported.union(r.slots), keepBookings, keepFlags,
    }
  }
  action commit(r: Read): bool = all {
    reads.contains(r), reads' = reads.exclude(Set(r)), asked' = asked,
    if (r.what == "ask") commitAsk(r) else if (r.what == "reduce") commitReduce(r) else if (r.what == "callOff") commitCallOff(r)
    else if (r.what == "repair") commitRepair(r) else commitBroken(r),
  }
  action backInUse(s: Slot): bool = all {
    usable.get(s) < capacity(s), usable' = usable.setBy(s, n => n + 1), broken' = broken, reported' = reported,
    reads' = reads, asked' = asked, keepBookings, keepFlags,
  }
  action stutter = all { reads' = reads, asked' = asked, keepBookings, keepSupply, keepFlags }

  action askAny = { nondet g = GUESTS.oneOf() nondet want = WANTS.oneOf() nondet nights = STAYS.oneOf() readAsk(g, want, nights) }
  action giveUpAny = { nondet g = GUESTS.oneOf() nondet n = NIGHTS.oneOf() any { readReduce(g, n), readCallOff(g, n) } }
  action supplyAny = { nondet s = SLOTS.oneOf() any { readRepair(s), readBroken(s), backInUse(s) } }
  action commitAny = all { reads != Set(), { nondet r = reads.oneOf() commit(r) } }
  action step = any { askAny, giveUpAny, supplyAny, commitAny, stutter }

  val overOnlyByBreakdown = SLOTS.forall(s => used(s) <= usable.get(s) + (if (broken.contains(s)) 1 else 0))
  val refusedOnlyWhenShort = not(wrongRefusal)
  val calledOffOnlyWhenShort = not(wrongCallOff)
  val everyPromiseCounted = GUESTS.forall(g =>
    promised.get(g).size() == uses.get(g).size() + returned.get(g).size() + calledOff.get(g).size())
  val shortageReported = SLOTS.forall(s => short(s) implies reported.contains(s))

  // 前件に届く例
  pure def asked1(g: str, want: Set[str], nights: Set[int]): Read = { what: "ask", who: g, slots: tuples(want, nights), ok: true }
  pure def onTwin(what: str, who: str, answer: bool): Read = { what: what, who: who, slots: Set(("twin", 1)), ok: answer }
  action take(g: str, want: Set[str], nights: Set[int]): bool = readAsk(g, want, nights).then(commit(asked1(g, want, nights)))
  // BDD-HOTEL-BOOKING-008：夜が一部だけ重なる二件が、どちらも残り1台と読む。後の一件は、部屋も使わない。
  run asksOverlapTest =
    init.then(readAsk("a", Set("twin", "bed"), Set(1, 2))).then(readAsk("b", Set("twin", "bed"), Set(2)))
      .then(commit(asked1("a", Set("twin", "bed"), Set(1, 2)))).then(commit(asked1("b", Set("twin", "bed"), Set(2))))
      .expect(uses.get("a").size() == 4 and uses.get("b") == Set())
  // BDD-HOTEL-BOOKING-008：足りないと読んだ後に、ほかの客が戻す。確定の時点では足りるので、断らない。
  run askMeetsReturnTest =
    init.then(take("a", Set("twin", "bed"), Set(1))).then(readAsk("b", Set("twin", "bed"), Set(1))).then(readReduce("a", 1))
      .then(commit({ what: "reduce", who: "a", slots: tuples(Set("twin", "bed"), Set(1)), ok: true }))
      .then(commit({ ...asked1("b", Set("twin", "bed"), Set(1)), ok: false }))
      .expect(uses.get("b").size() == 2)
  // BDD-HOTEL-BOOKING-009：修繕の判定が残り1室と読んだ後に、最後の1室の求めが先に確定する。
  run repairMeetsAskTest =
    init.then(take("a", Set("twin"), Set(1))).then(readRepair(("twin", 1))).then(readAsk("b", Set("twin"), Set(1)))
      .then(commit(asked1("b", Set("twin"), Set(1)))).then(commit(onTwin("repair", "-", true)))
      .expect(usable.get(("twin", 1)) == 2 and used(("twin", 1)) == 2)
  action fullAndBroken = take("a", Set("twin"), Set(1)).then(take("b", Set("twin"), Set(1)))
    .then(readBroken(("twin", 1))).then(commit(onTwin("broken", "-", false)))
  // BDD-HOTEL-BOOKING-011：取り消しの判定が足りない数は1室と読んだ後に、ほかの客が戻す。取り消さずに済む。
  run callOffMeetsReturnTest =
    init.then(fullAndBroken).then(readCallOff("b", 1)).then(readReduce("a", 1))
      .then(commit(onTwin("reduce", "a", true))).then(commit(onTwin("callOff", "b", true)))
      .expect(uses.get("b") == Set(("twin", 1)) and calledOff.get("b") == Set())
  // 同じ客について、減らすことと取り消すことが重なる。約束した1室を、二度は数えない。
  run callOffMeetsOwnReturnTest =
    init.then(fullAndBroken).then(readCallOff("b", 1)).then(readReduce("b", 1))
      .then(commit(onTwin("reduce", "b", true))).then(commit(onTwin("callOff", "b", true)))
      .expect(returned.get("b").size() == 1 and calledOff.get("b") == Set())
  // BDD-HOTEL-BOOKING-010：壊れた届けが足りると読んだ後に、最後の1室の求めが先に確定する。届けは残り、足りない数を返す。
  run brokenMeetsAskTest =
    init.then(take("a", Set("twin"), Set(1))).then(readBroken(("twin", 1))).then(readAsk("b", Set("twin"), Set(1)))
      .then(commit(asked1("b", Set("twin"), Set(1)))).then(commit(onTwin("broken", "-", true)))
      .expect(usable.get(("twin", 1)) == 1 and reported == Set(("twin", 1)))
  // 残りのある夜を、修繕で止める。
  run repairDoneTest =
    init.then(readRepair(("twin", 1))).then(commit(onTwin("repair", "-", true))).expect(usable.get(("twin", 1)) == 1)
  // 足りない夜の客に知らせ、取り消しが確定する。
  run callOffDoneTest =
    init.then(fullAndBroken).expect(reported == Set(("twin", 1))).then(readCallOff("b", 1)).then(commit(onTwin("callOff", "b", true)))
      .expect(calledOff.get("b") == Set(("twin", 1)) and SLOTS.forall(s => not(short(s))))
}
