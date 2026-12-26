// 領収書と明細がどの順で届いても、同じ支払いを二度数えず、別の支払いを消さないか。
module notice_order {
  // どの決まりを当てるか。すべて真の ALL が、業務知識の決まりである。
  //   asksDate         日付が違えば尋ねる
  //   asksWhoseMoney   払い方が食い違えば尋ねる
  //   asksRepeat       番号で区別できない、同じ日、同じ金額の確定は尋ねる
  //   asksSecondPosted 同じ番号の支払いに、もう確定があれば尋ねる
  //   asksHeld         番号の違う速報が領収書と結び付いていても、候補に残して尋ねる
  //   asksRival        確認待ちのほかの知らせも同じ支払いを候補にしていれば尋ねる
  //   keepsApart       「別の支払い」と答えた組を、候補から除く
  //   postedOnly       速報だけの支払いを、合計に入れない
  //   asksRemains      分けた後に残った知らせの行き先を決め直す
  // 本当に起きたこと。
  //   byCard     一つ目の買い物を、事業のカードで払ったか
  //   claimsOwn  領収書に「自分のお金で払った」とあるか
  //   shift      一つ目の確定に載る利用日が、領収書の日付から何日ずれるか
  //   no3, no5, no6  確定に付いた番号。0 は番号なし
  //   second     二つ目の速報。0 は無い、1 は本当の買い物、2 は確定しないまま消える預り金
  type World = { byCard: bool, claimsOwn: bool, shift: int, no3: int, no6: int, second: int, no5: int }
  // place  知らせの行き先。0 は届いていない、-1 は確認待ち、正の数は支払い
  // gone   一覧から消えた速報
  // apart  槙野が「別の支払いだ」と答えた組
  type Book = { place: int -> int, gone: Set[int], apart: Set[(int, int)] }
  type Rule = { asksDate: bool, asksWhoseMoney: bool, asksRepeat: bool, asksSecondPosted: bool, asksHeld: bool, asksRival: bool, keepsApart: bool, postedOnly: bool, asksRemains: bool }
  pure val ALL: Rule = { asksDate: true, asksWhoseMoney: true, asksRepeat: true, asksSecondPosted: true, asksHeld: true, asksRival: true, keepsApart: true, postedOnly: true, asksRemains: true }

  // 1 領収書、2 一つ目の速報、3 一つ目の確定、4 二つ目の速報、5 二つ目の確定、6 もう一度届いた 3
  pure val NOTICES: Set[int] = 1.to(6)
  pure val ABSENT = 0
  pure val WAITING = -1

  var world: World
  var book: Book

  pure def isReceipt(n: int): bool = n == 1
  pure def isPending(n: int): bool = n == 2 or n == 4
  pure def isPosted(n: int): bool = n == 3 or n == 5 or n == 6
  pure def number(w: World, n: int): int =
    if (n == 2) 1 else if (n == 3) w.no3 else if (n == 6) w.no6 else if (n == 4) 2 else if (n == 5) w.no5 else 0
  pure def day(w: World, n: int): int = if (n == 3 or n == 6) w.shift else 0
  pure def purchase(n: int): int = if (n == 4 or n == 5) 2 else 1
  pure def sent(w: World, n: int): bool =
    if (n == 1) true else if (n == 2 or n == 3) w.byCard
    else if (n == 6) w.byCard and (w.no3 == 0 or w.no6 == 0)
    else if (n == 4) w.second > 0 else w.second == 1

  pure def arrived(b: Book): Set[int] = NOTICES.filter(n => b.place.get(n) != ABSENT)
  pure def waiting(b: Book): Set[int] = NOTICES.filter(n => b.place.get(n) == WAITING)
  pure def inside(b: Book, p: int): Set[int] = NOTICES.filter(n => b.place.get(n) == p)
  pure def payments(b: Book): Set[int] = NOTICES.map(n => b.place.get(n)).filter(p => p > 0)
  pure def paidOn(w: World, b: Book, p: int): int =
    if (inside(b, p).contains(1)) 0 else inside(b, p).fold(99, (d, n) => if (day(w, n) < d) day(w, n) else d)
  pure def sameNo(w: World, m: int, n: int): bool = number(w, m) != 0 and number(w, m) == number(w, n)
  pure def otherNo(w: World, m: int, n: int): bool = number(w, m) != 0 and number(w, n) != 0 and number(w, m) != number(w, n)
  pure def saidApart(b: Book, m: int, n: int): bool = b.apart.contains((m, n)) or b.apart.contains((n, m))

  // 相手の候補になる支払い
  pure def candidates(w: World, b: Book, r: Rule, n: int): Set[int] = payments(b).filter(p => {
    val ns = inside(b, p)
    and {
      not(r.keepsApart) or ns.forall(m => not(saidApart(b, m, n))),
      if (isReceipt(n)) not(ns.exists(isReceipt))
      else ns.forall(m => isPosted(m) implies (not(otherNo(w, m, n)) and (isPosted(n) implies day(w, m) == day(w, n)))),
      ns.exists(m => not(otherNo(w, m, n))),
      r.asksHeld or not(ns.exists(m => otherNo(w, m, n))),
    }
  })
  // 同じカード、同じ日、同じ金額で、番号では別の利用だと言い切れない、二つの確定
  pure def mayRepeat(w: World, b: Book, r: Rule, m: int, n: int): bool =
    isPosted(m) and isPosted(n) and not(otherNo(w, m, n)) and day(w, m) == day(w, n) and (not(r.keepsApart) or not(saidApart(b, m, n)))
  pure def moneyDiffers(w: World, b: Book, n: int, p: int): bool = {
    val ns = inside(b, p).union(Set(n))
    w.claimsOwn and ns.exists(isReceipt) and ns.exists(m => not(isReceipt(m)))
  }
  // 行き先を決める。0 は、槙野に聞く。
  pure def decide(w: World, b: Book, r: Rule, n: int): int = {
    val cs = candidates(w, b, r, n)
    val known = payments(b).filter(p => inside(b, p).exists(m => sameNo(w, m, n)))
    if (r.asksRepeat and payments(b).exists(p => inside(b, p).exists(m => mayRepeat(w, b, r, m, n)))) 0
    else if (known != Set()) {
      val q = known.fold(0, (a, p) => p)
      if (r.asksSecondPosted and isPosted(n) and inside(b, q).exists(isPosted)) 0 else q
    }
    else if (cs == Set()) n
    else if (cs.size() > 1) 0
    else {
      val p = cs.fold(0, (a, x) => x)
      if (day(w, n) != paidOn(w, b, p)) { if (r.asksDate) 0 else n }
      else if (r.asksWhoseMoney and moneyDiffers(w, b, n, p)) 0
      else if (inside(b, p).exists(m => otherNo(w, m, n))) 0
      else if (r.asksRival and waiting(b).exists(m => m != n and not(sameNo(w, m, n)) and candidates(w, b, r, m).contains(p))) 0
      else p
    }
  }
  // 同じ番号の知らせは、一緒に動く。
  pure def move(w: World, b: Book, n: int, p: int): Book =
    { ...b, place: NOTICES.mapBy(m => if (m == n or (b.place.get(m) != ABSENT and sameNo(w, m, n))) p else b.place.get(m)) }
  // 同じ番号の確定も待っていれば、確定のほうで決める。
  pure def leads(w: World, b: Book, n: int): bool = isPosted(n) or not(waiting(b).exists(m => isPosted(m) and sameNo(w, m, n)))
  // 知らせが届くか、槙野が答えるたびに、確認待ちの知らせへ同じ決まりを当て直す。
  pure def settleOnce(w: World, b: Book, r: Rule): Book =
    NOTICES.fold(b, (a, n) => if (a.place.get(n) != WAITING or not(leads(w, a, n))) a else {
      val p = decide(w, a, r, n)
      if (p == 0) a else move(w, a, n, p)
    })
  pure def settle(w: World, b: Book, r: Rule): Book = settleOnce(w, settleOnce(w, settleOnce(w, b, r), r), r)

  pure val EMPTY: Book = { place: NOTICES.mapBy(n => ABSENT), gone: Set(), apart: Set() }
  action begin(w: World): bool = all { world' = w, book' = EMPTY }
  action init = {
    nondet byCard = Set(true, false).oneOf()
    nondet claimsOwn = Set(true, false).oneOf()
    nondet shift = Set(0, 2).oneOf()
    nondet no3 = Set(0, 1).oneOf()
    nondet no6 = Set(0, 1).oneOf()
    nondet second = Set(0, 1, 2).oneOf()
    nondet no5 = Set(0, 2).oneOf()
    begin({ byCard: byCard, claimsOwn: claimsOwn or not(byCard), shift: if (byCard) shift else 0, no3: if (byCard) no3 else 0,
      no6: if (byCard) no6 else 0, second: second, no5: if (second == 1) no5 else 0 })
  }
  action arrive(r: Rule, ns: Set[int]): bool = all {
    ns != Set(), ns.forall(n => sent(world, n) and book.place.get(n) == ABSENT),
    ns.contains(6) implies book.place.get(3) != ABSENT,
    book' = settle(world, { ...book, place: NOTICES.mapBy(n => if (ns.contains(n)) WAITING else book.place.get(n)) }, r),
    world' = world,
  }
  action vanish(r: Rule, n: int): bool = all {
    isPending(n), book.place.get(n) != ABSENT, not(book.gone.contains(n)),
    book' = settle(world, { ...book, gone: book.gone.union(Set(n)) }, r),
    world' = world,
  }
  // 槙野に見せる支払い。候補と、同じ番号の支払いと、もう一度届いた明細かもしれない確定のある支払い。
  pure def shown(w: World, b: Book, r: Rule, n: int): Set[int] = candidates(w, b, r, n).union(
    payments(b).filter(p => inside(b, p).exists(m => sameNo(w, m, n) or mayRepeat(w, b, r, m, n))))
  // 槙野は、見せられた知らせの一つずつについて、同じ支払いか、別の支払いかを、本当のとおりに答える。
  action answer(r: Rule, n: int): bool = {
    val others = NOTICES.filter(m => shown(world, book, r, n).contains(book.place.get(m)))
    val group = NOTICES.filter(m => m == n or (book.place.get(m) != ABSENT and sameNo(world, m, n)))
    val same = group.union(others.filter(m => purchase(m) == purchase(n)))
    // 分けた後に確定が残らない支払いは、残った知らせの行き先を決め直す。
    val again = others.exclude(same).filter(m => r.asksRemains and and {
      same.exists(k => book.place.get(k) == book.place.get(m)),
      not(others.exclude(same).exists(k => isPosted(k) and book.place.get(k) == book.place.get(m))),
    })
    all {
      book.place.get(n) == WAITING, leads(world, book, n), world' = world,
      book' = settle(world, { ...book, place: NOTICES.mapBy(m => if (same.contains(m)) 10 + n else if (again.contains(m)) WAITING else book.place.get(m)),
        apart: book.apart.union(tuples(same, others.exclude(same))) }, r),
    }
  }
  action stutter = all { world' = world, book' = book }
  action stepBy(r: Rule): bool = any {
    { nondet n = NOTICES.oneOf() arrive(r, Set(n)) },
    { nondet m = NOTICES.oneOf() nondet n = NOTICES.oneOf() all { m < n, arrive(r, Set(m, n)) } },
    { nondet n = NOTICES.oneOf() vanish(r, n) },
    { nondet n = NOTICES.oneOf() answer(r, n) },
    stutter,
  }
  action step = stepBy(ALL)

  // 合計に入る支払い
  def countedBy(r: Rule): Set[int] = payments(book).filter(p => inside(book, p).exists(n =>
    isReceipt(n) or isPosted(n) or (not(r.postedOnly) and not(book.gone.contains(n)))))
  // 知らせが届いた本当の買い物。消える預り金は、買い物ではない。
  val bought = arrived(book).filter(n => n != 4 or world.second == 1).map(purchase)
  // 領収書か確定が届いた、本当の買い物
  val proved = arrived(book).filter(n => isReceipt(n) or isPosted(n)).map(purchase)
  def neverTwiceBy(r: Rule): bool = countedBy(r).size() <= bought.size()
  val neverTwice = neverTwiceBy(ALL)
  val finished = waiting(book) == Set() and NOTICES.forall(n => (sent(world, n) and n != 6) implies book.place.get(n) != ABSENT)
  // 全部届いて答え終われば、証拠のある買い物は、どれも合計に入っている。
  val neverLost = finished implies countedBy(ALL).size() == proved.size()
  // 全部届いて答え終われば、領収書の買い物に結び付いた明細の有無が、本当の払い方と合う。
  val whoseMoneyRight = finished implies
    ((world.byCard) iff inside(book, book.place.get(1)).exists(n => n != 1))
  val sameNumberTogether = NOTICES.forall(m => NOTICES.forall(n =>
    (book.place.get(m) > 0 and book.place.get(n) > 0 and sameNo(world, m, n)) implies book.place.get(m) == book.place.get(n)))
  val otherNumberApart = NOTICES.forall(m => NOTICES.forall(n =>
    (book.place.get(m) > 0 and otherNo(world, m, n)) implies book.place.get(m) != book.place.get(n)))
  val apartStays = NOTICES.forall(m => NOTICES.forall(n => (saidApart(book, m, n) and book.place.get(m) > 0) implies book.place.get(m) != book.place.get(n)))

  pure val BASE: World = { byCard: true, claimsOwn: false, shift: 0, no3: 1, no6: 1, second: 0, no5: 0 }
  def where(n: int): int = book.place.get(n)
  // 背景紙。確定の利用日が2日ずれ、番号が無い。
  run lateDateTest = begin({ ...BASE, shift: 2, no3: 0 })
    .then(arrive(ALL, Set(1))).then(arrive(ALL, Set(2))).then(vanish(ALL, 2)).then(arrive(ALL, Set(3)))
    .expect(where(3) == WAITING and countedBy(ALL).size() == 1)
    .then(answer(ALL, 3)).expect(where(3) == where(1) and countedBy(ALL).size() == 1)
  // 貸しスタジオ。速報二件が同時に届く。
  run twoAtOnceTest = begin({ ...BASE, second: 1, no5: 2 })
    .then(arrive(ALL, Set(1))).then(arrive(ALL, Set(2, 4)))
    .expect(where(2) == WAITING and where(4) == WAITING and countedBy(ALL).size() == 1)
    .then(answer(ALL, 2)).then(answer(ALL, 4)).then(arrive(ALL, Set(3))).then(arrive(ALL, Set(5)))
    .expect(where(1) == where(3) and where(1) != where(5) and countedBy(ALL).size() == 2)
  // トナー。領収書は「自分のお金」だが、カードで払っていた。
  run sameTest = begin({ ...BASE, claimsOwn: true }).then(arrive(ALL, Set(1))).then(arrive(ALL, Set(3)))
    .expect(where(3) == WAITING).then(answer(ALL, 3)).expect(where(3) == where(1) and countedBy(ALL).size() == 1)
  // 試し刷り。届く知らせの形はトナーと同じで、答えが逆になる。
  run otherTest = begin({ ...BASE, byCard: false, claimsOwn: true, no3: 0, no6: 0, second: 1, no5: 2 }).then(arrive(ALL, Set(1))).then(arrive(ALL, Set(5)))
    .expect(where(5) == WAITING).then(answer(ALL, 5)).expect(where(5) != where(1) and countedBy(ALL).size() == 2)
  // 別の買い物の確定が、先に領収書と結び付いていた。
  run remainsTest = begin({ ...BASE, shift: 2, no3: 0, no6: 0, second: 1 })
    .then(arrive(ALL, Set(1))).then(arrive(ALL, Set(5))).then(arrive(ALL, Set(3, 4)))
    .expect(where(5) == where(1) and where(4) == WAITING)
    .then(answer(ALL, 4)).expect(where(1) == WAITING and countedBy(ALL).size() == 2)
  // 預り金の速報が、確定しないまま消える。
  run vanishTest = begin({ ...BASE, second: 2 }).then(arrive(ALL, Set(4))).expect(countedBy(ALL) == Set())
    .then(vanish(ALL, 4)).expect(countedBy(ALL) == Set())
}
