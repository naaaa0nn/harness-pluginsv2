// 部屋と簡易ベッドを一緒に使う求めが、限りある数を取り合い、使える数が途中で減る（直した後）。
//
// 確かめる決まり（宿泊の予約の業務知識）と、性質の名前：
//   状態不変条件1「約束した数が使える数を超えるのは、壊れたときだけである」   overOnlyByBreakdown、nothingHidden、settles
//   状態不変条件3「約束した数は、行き先のどれかにある」                       everyPromiseCounted
//   行為「泊まりたいと求める」と結果2「足りているのに断られる客がおらず…」    refusedOnlyWhenShort、roomAndBedTogether
// 状態不変条件2と遷移制約は「減らした後の部屋と簡易ベッド.qnt」で、判定が重なることは
// 「求めと修繕と取り消しが重なったとき.qnt」で調べる。ここでは一件ずつ確定し、減らす夜は、その夜の全部をやめる。
//
// 捨てたもの：客の名前、部屋の番号、料金、日付、知らせる客を選ぶ順。
// ツイン2室、簡易ベッド1台、夜は2つ、求めは3件に縮めた。一件はツイン1室を求め、簡易ベッドは求めるか求めないかである。
// 3件は中身で区別しないので、a、b、c の順に求めることにした。どの2件を入れ替えても、起きることは同じである。
// 壊れるのは1回までとした。調べる回数の上限であり、業務の上限ではない。
//
// **約束した数が使える数を超えることは、直した後も起きる。** 壊れることは防げない。超えたぶんは owed に残し、必ず片付ける。
//
//   安全性 overOnlyByBreakdown  足りない数は、壊れた数を超えない。受けることと修繕は、超えさせない
//          refusedOnlyWhenShort 断った時に、求めた夜のどれかで、何かが本当に足りなかった
//          roomAndBedTogether   使う夜には、求めたもの全部がそろっている
//   保存   nothingHidden        使える数 ＋ 足りない数 ＝ 予約が使う数 ＋ 残り
//          everyPromiseCounted  約束した数 ＝ まだ使う数 ＋ 客が戻した数 ＋ ホテルの都合で取り消した数
//   収束   settles              足りない数が、いつか0になり、そのまま変わらない
//
//   quint verify "部屋と簡易ベッド.qnt" --backend=tlc --invariants overOnlyByBreakdown refusedOnlyWhenShort roomAndBedTogether nothingHidden everyPromiseCounted → 違反なし
//   quint verify "部屋と簡易ベッド.qnt" --backend=tlc --temporal settles              → 違反なし
//   quint verify "部屋と簡易ベッド.qnt" --backend=tlc --temporal settlesWithoutNotice → 違反。知らせる人がいなければ、足りないまま夜になる
//   quint test "部屋と簡易ベッド.qnt"                                                → 前件に届く例
module hotel {
  type Slot = (str, int)
  pure val REQUESTS: Set[str] = Set("a", "b", "c")
  pure val BEFORE: str -> Set[str] = Map("a" -> Set(), "b" -> Set("a"), "c" -> Set("a", "b"))
  pure val NIGHTS: Set[int] = Set(1, 2)
  pure val STAYS: Set[Set[int]] = Set(Set(1), Set(2), Set(1, 2))
  pure val WANTS: Set[Set[str]] = Set(Set("twin"), Set("twin", "bed"))
  pure val SLOTS: Set[Slot] = tuples(Set("twin", "bed"), NIGHTS)
  pure def capacity(s: Slot): int = if (s._1 == "twin") 2 else 1

  var asked: str -> bool
  var promised: str -> Set[Slot]     // 成立した時に約束したもの
  var uses: str -> Set[Slot]         // まだ使うもの
  var returned: str -> Set[Slot]     // 客が戻したもの
  var calledOff: str -> Set[Slot]    // ホテルの都合で取り消したもの
  var usable: Slot -> int
  var owed: Slot -> int              // 足りない数
  var broken: Slot -> int            // 壊れた回数
  var wrongRefusal: bool             // 足りているのに断ったことがある

  def used(s: Slot): int = REQUESTS.filter(r => uses.get(r).contains(s)).size()
  def left(s: Slot): int = if (usable.get(s) > used(s)) usable.get(s) - used(s) else 0

  action init = all {
    asked' = REQUESTS.mapBy(_ => false), promised' = REQUESTS.mapBy(_ => Set()), uses' = REQUESTS.mapBy(_ => Set()),
    returned' = REQUESTS.mapBy(_ => Set()), calledOff' = REQUESTS.mapBy(_ => Set()),
    usable' = SLOTS.mapBy(s => capacity(s)), owed' = SLOTS.mapBy(_ => 0), broken' = SLOTS.mapBy(_ => 0), wrongRefusal' = false,
  }
  action keepBookings = all {
    asked' = asked, promised' = promised, uses' = uses, returned' = returned, calledOff' = calledOff, wrongRefusal' = wrongRefusal,
  }

  // 求めた夜の、部屋と簡易ベッドの全部を、成立するその時の残りで一度に決める。
  action ask(r: str, want: Set[str], nights: Set[int]): bool = {
    val slots = tuples(want, nights)
    val ok = slots.forall(s => left(s) >= 1)
    all {
      not(asked.get(r)), BEFORE.get(r).forall(x => asked.get(x)), asked' = asked.set(r, true),
      promised' = promised.set(r, if (ok) slots else Set()), uses' = uses.set(r, if (ok) slots else Set()),
      wrongRefusal' = (wrongRefusal or (not(ok) and slots.forall(s => used(s) + 1 <= usable.get(s)))),
      returned' = returned, calledOff' = calledOff, usable' = usable, owed' = owed, broken' = broken,
    }
  }
  // ある夜の、部屋と簡易ベッドの全部をやめる。戻ったぶんは、先に足りない数を埋める。
  def night(r: str, n: int): Set[Slot] = uses.get(r).filter(s => s._2 == n)
  def owedAfter(gone: Set[Slot]): Slot -> int = SLOTS.mapBy(s => if (gone.contains(s) and owed.get(s) > 0) owed.get(s) - 1 else owed.get(s))
  action reduce(r: str, n: int): bool = {
    val gone = night(r, n)
    all {
      gone != Set(), uses' = uses.set(r, uses.get(r).exclude(gone)), returned' = returned.set(r, returned.get(r).union(gone)),
      owed' = owedAfter(gone), asked' = asked, promised' = promised, calledOff' = calledOff, usable' = usable, broken' = broken, wrongRefusal' = wrongRefusal,
    }
  }
  // 足りないものを使う客に知らせ、その夜を取り消す。
  action callOff(r: str, n: int): bool = {
    val gone = night(r, n)
    all {
      gone.exists(s => owed.get(s) >= 1),
      uses' = uses.set(r, uses.get(r).exclude(gone)), calledOff' = calledOff.set(r, calledOff.get(r).union(gone)),
      owed' = owedAfter(gone), asked' = asked, promised' = promised, returned' = returned, usable' = usable, broken' = broken, wrongRefusal' = wrongRefusal,
    }
  }
  // 修繕で止めるのは、残りがあるときだけである。
  action stopForRepair(s: Slot): bool = all {
    left(s) >= 1, usable' = usable.setBy(s, n => n - 1), owed' = owed, broken' = broken, keepBookings,
  }
  // 壊れたことは、残りが無くても受ける。
  action breakDown(s: Slot): bool = all {
    SLOTS.fold(0, (sum, x) => sum + broken.get(x)) < 1, usable.get(s) >= 1,
    usable' = usable.setBy(s, n => n - 1), broken' = broken.setBy(s, n => n + 1),
    owed' = if (left(s) >= 1) owed else owed.setBy(s, n => n + 1), keepBookings,
  }
  action backInUse(s: Slot): bool = all {
    usable.get(s) < capacity(s), usable' = usable.setBy(s, n => n + 1),
    owed' = if (owed.get(s) > 0) owed.setBy(s, n => n - 1) else owed, broken' = broken, keepBookings,
  }
  action stutter = all { usable' = usable, owed' = owed, broken' = broken, keepBookings }

  action callOffAny = {
    nondet r = REQUESTS.oneOf()
    nondet n = NIGHTS.oneOf()
    callOff(r, n)
  }
  action askAny = {
    nondet r = REQUESTS.oneOf()
    nondet want = WANTS.oneOf()
    nondet nights = STAYS.oneOf()
    ask(r, want, nights)
  }
  action reduceAny = {
    nondet r = REQUESTS.oneOf()
    nondet n = NIGHTS.oneOf()
    reduce(r, n)
  }
  action changeSupply = {
    nondet s = SLOTS.oneOf()
    any { stopForRepair(s), breakDown(s), backInUse(s) }
  }
  action step = any { askAny, reduceAny, callOffAny, changeSupply, stutter }

  val overOnlyByBreakdown = SLOTS.forall(s => owed.get(s) <= broken.get(s))
  val refusedOnlyWhenShort = not(wrongRefusal)
  val roomAndBedTogether = REQUESTS.forall(r => NIGHTS.forall(n => night(r, n) == Set() or night(r, n) == promised.get(r).filter(s => s._2 == n)))
  val nothingHidden = SLOTS.forall(s => usable.get(s) + owed.get(s) == used(s) + left(s))
  val everyPromiseCounted = REQUESTS.forall(r =>
    promised.get(r).size() == uses.get(r).size() + returned.get(r).size() + calledOff.get(r).size())

  // 収束。前提は一つである。足りない客に、いつか知らせる。着く日の15時に支配人が引き受けることが支える。
  val settled = SLOTS.forall(s => owed.get(s) == 0)
  temporal shortGuestsAreTold = weakFair(callOffAny, (uses, calledOff, owed))
  temporal settles = shortGuestsAreTold implies eventually(always(settled))
  temporal settlesWithoutNotice = eventually(always(settled))

  // 前件に届く例
  // 部屋は残っているのに、簡易ベッドが足りずに断る。
  run bedRunsOutTest =
    init.then(ask("a", Set("twin", "bed"), Set(1))).then(ask("b", Set("twin", "bed"), Set(1)))
      .expect(uses.get("b") == Set() and left(("twin", 1)) == 1)
  // 簡易ベッドを求めなければ、同じ夜に泊まれる。
  run withoutBedTest =
    init.then(ask("a", Set("twin", "bed"), Set(1))).then(ask("b", Set("twin"), Set(1)))
      .expect(uses.get("b") == Set(("twin", 1)) and left(("twin", 1)) == 0)
  // 一晩でも足りなければ、足りている夜も約束しない。
  run allNightsOrNoneTest =
    init.then(ask("a", Set("twin", "bed"), Set(2))).then(ask("b", Set("twin", "bed"), Set(1, 2)))
      .expect(uses.get("b") == Set() and left(("bed", 1)) == 1 and left(("twin", 1)) == 2)
  // 満室の夜に部屋が壊れ、一人に知らせて片付く。
  run brokenWhenFullTest =
    init.then(ask("a", Set("twin"), Set(1))).then(ask("b", Set("twin"), Set(1))).then(breakDown(("twin", 1)))
      .expect(owed.get(("twin", 1)) == 1).then(callOff("b", 1)).expect(settled and calledOff.get("b") == Set(("twin", 1)))
  // 知らせる前に、ほかの客が戻せば、取り消さずに済む。
  run returnedBeforeNoticeTest =
    init.then(ask("a", Set("twin"), Set(1))).then(ask("b", Set("twin"), Set(1))).then(breakDown(("twin", 1))).then(reduce("a", 1))
      .expect(settled).then(callOff("b", 1)).fail()
  // 満室の夜は、修繕で止められない。
  run repairWhenFullTest =
    init.then(ask("a", Set("twin"), Set(1))).then(ask("b", Set("twin"), Set(1))).then(stopForRepair(("twin", 1))).fail()
}
