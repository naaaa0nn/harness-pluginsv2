// 求め、減らすこと、修繕、壊れた届け、取り消しの判定が重なっても、約束が守られるか（直す前）。
// 数、性質と決まりの対応、捨てたものは「求めと修繕と取り消しが重なったとき.qnt」と同じである。
// 確定の時点で判定し直す決まりを、判定の種類ごとに一つだけ外す。外した判定は、読んだ時の答えのまま確定する。
//
//   quint verify "求めと修繕と取り消しが重なったとき_直す前.qnt" --backend=tlc --step=stepAskAsRead --invariants overOnlyByBreakdown
//     → 違反。残りを読んだ後に、同じ残りをほかの求めか修繕が使い、使える数を超えて成立する（BDD-HOTEL-BOOKING-008）。
//   quint verify "求めと修繕と取り消しが重なったとき_直す前.qnt" --backend=tlc --step=stepAskAsRead --invariants refusedOnlyWhenShort
//     → 違反。足りないと読んだ後に、空きが戻るか直るかして足りても、断る（BDD-HOTEL-BOOKING-008）。
//   quint verify "求めと修繕と取り消しが重なったとき_直す前.qnt" --backend=tlc --step=stepRepairAsRead --invariants overOnlyByBreakdown
//     → 違反。残りを読んだ後に予約が成立し、約束した客のぶんを修繕で止める（BDD-HOTEL-BOOKING-009）。
//   quint verify "求めと修繕と取り消しが重なったとき_直す前.qnt" --backend=tlc --step=stepCallOffAsRead --invariants calledOffOnlyWhenShort
//     → 違反。足りない数が0になったのに、足りないと読んだまま客を取り消す（BDD-HOTEL-BOOKING-011）。
//   quint verify "求めと修繕と取り消しが重なったとき_直す前.qnt" --backend=tlc --step=stepCallOffAsRead --invariants everyPromiseCounted
//     → 違反。客が自分で戻した部屋を、ホテルの都合で取り消した数にも数える（状態不変条件3）。
//   quint verify "求めと修繕と取り消しが重なったとき_直す前.qnt" --backend=tlc --step=stepReduceAsRead --invariants everyPromiseCounted
//     → 違反。ホテルの都合で取り消した部屋を、客が戻した数にも数える（状態不変条件3）。
//   quint verify "求めと修繕と取り消しが重なったとき_直す前.qnt" --backend=tlc --step=stepBrokenAsRead --invariants shortageReported
//     → 違反。足りると読んだ後に予約が成立し、足りない数があることを返さない（BDD-HOTEL-BOOKING-010）。
module hotelOverlapBefore {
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

  // 二歩目：確定する。refresh が、確定の時点の行で判定し直す。asRead に挙げた判定だけは、読んだ時の答えのまま確定する。
  def refresh(r: Read): Read =
    if (r.what == "reduce") { ...r, slots: r.slots.intersect(uses.get(r.who)) }
    else if (r.what == "callOff") { ...r, slots: if (r.slots.exists(s => short(s))) r.slots.intersect(uses.get(r.who)) else Set() }
    else { ...r, ok: enough(r.slots) }
  action commitAsk(r: Read): bool = {
    val ok = r.ok
    all {
      promised' = if (ok) promised.set(r.who, r.slots) else promised, uses' = if (ok) uses.set(r.who, r.slots) else uses,
      wrongRefusal' = (wrongRefusal or (not(ok) and enough(r.slots))), wrongCallOff' = wrongCallOff,
      returned' = returned, calledOff' = calledOff, keepSupply,
    }
  }
  action commitReduce(r: Read): bool = {
    val gone = r.slots
    all {
      uses' = uses.setBy(r.who, u => u.exclude(gone)), returned' = returned.setBy(r.who, u => u.union(gone)),
      calledOff' = calledOff, promised' = promised, keepSupply, keepFlags,
    }
  }
  action commitCallOff(r: Read): bool = {
    val gone = r.slots
    all {
      uses' = uses.setBy(r.who, u => u.exclude(gone)), calledOff' = calledOff.setBy(r.who, u => u.union(gone)),
      wrongCallOff' = (wrongCallOff or (gone.intersect(uses.get(r.who)) != Set() and r.slots.forall(s => not(short(s))))), wrongRefusal' = wrongRefusal,
      returned' = returned, promised' = promised, keepSupply,
    }
  }
  action commitRepair(r: Read): bool = {
    val ok = r.ok
    all {
      usable' = if (ok) SLOTS.mapBy(s => if (r.slots.contains(s)) usable.get(s) - 1 else usable.get(s)) else usable,
      broken' = broken, reported' = reported, keepBookings, keepFlags,
    }
  }
  // 壊れたことは、残りが無くても必ず残す。足りなくなれば、足りない数を返す。
  action commitBroken(r: Read): bool = {
    val ok = r.ok
    all {
      usable' = SLOTS.mapBy(s => if (r.slots.contains(s) and usable.get(s) > 0) usable.get(s) - 1 else usable.get(s)),
      broken' = r.slots, reported' = if (ok) reported else reported.union(r.slots), keepBookings, keepFlags,
    }
  }
  action commit(r: Read, asRead: Set[str]): bool = {
    val judged = if (asRead.contains(r.what)) r else refresh(r)
    all {
      reads.contains(r), reads' = reads.exclude(Set(r)), asked' = asked,
      if (r.what == "ask") commitAsk(judged) else if (r.what == "reduce") commitReduce(judged)
      else if (r.what == "callOff") commitCallOff(judged) else if (r.what == "repair") commitRepair(judged) else commitBroken(judged),
    }
  }
  action backInUse(s: Slot): bool = all {
    usable.get(s) < capacity(s), usable' = usable.setBy(s, n => n + 1), broken' = broken, reported' = reported,
    reads' = reads, asked' = asked, keepBookings, keepFlags,
  }
  action stutter = all { reads' = reads, asked' = asked, keepBookings, keepSupply, keepFlags }

  action askAny = { nondet g = GUESTS.oneOf() nondet want = WANTS.oneOf() nondet nights = STAYS.oneOf() readAsk(g, want, nights) }
  action giveUpAny = { nondet g = GUESTS.oneOf() nondet n = NIGHTS.oneOf() any { readReduce(g, n), readCallOff(g, n) } }
  action supplyAny = { nondet s = SLOTS.oneOf() any { readRepair(s), readBroken(s), backInUse(s) } }
  action stepWith(asRead: Set[str]): bool = any {
    askAny, giveUpAny, supplyAny, all { reads != Set(), { nondet r = reads.oneOf() commit(r, asRead) } }, stutter,
  }
  action step = stepAskAsRead
  action stepAskAsRead = stepWith(Set("ask"))
  action stepRepairAsRead = stepWith(Set("repair"))
  action stepCallOffAsRead = stepWith(Set("callOff"))
  action stepReduceAsRead = stepWith(Set("reduce"))
  action stepBrokenAsRead = stepWith(Set("broken"))

  val overOnlyByBreakdown = SLOTS.forall(s => used(s) <= usable.get(s) + (if (broken.contains(s)) 1 else 0))
  val refusedOnlyWhenShort = not(wrongRefusal)
  val calledOffOnlyWhenShort = not(wrongCallOff)
  val everyPromiseCounted = GUESTS.forall(g =>
    promised.get(g).size() == uses.get(g).size() + returned.get(g).size() + calledOff.get(g).size())
  val shortageReported = SLOTS.forall(s => short(s) implies reported.contains(s))
}
