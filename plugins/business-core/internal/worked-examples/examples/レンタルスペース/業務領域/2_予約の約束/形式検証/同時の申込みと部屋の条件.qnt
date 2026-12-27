// 同じ人の申込みが同時に届き、部屋の値段や、受け付けてよいかが途中で変わっても、三件までに収まり、確かめた額で受け付けるか。
// 確かめる決まりと、性質の名前：
//   申込みと成立の業務知識 状態不変条件4「一人の借りる人が返事を待つ申込みは、三件までである」、BDD-BOOKING-AGREEMENT-033  atMostThree
//   申込みと成立の業務知識「判定時点」、BDD-BOOKING-AGREEMENT-034                                                      priceConfirmed
//   申込みと成立の業務知識「申し込む」の事後条件                                                                      onceEach
//   申込みと成立の業務知識「予約の記録が失われたら、確かめ終わるまで、その部屋の新しい申込みを受けない」                    notWhileChecking
//   申込みと成立の業務知識「申し込む」の拒否条件                                                                      refusedRightly
//
// 申込みは、読む一歩と確定する一歩に分けた。借りる人は、読んだ時の値段を確かめて申し込む。申込みは二つまで重なり、同じ申込みが何度でも届く。
// はじめに、二件が返事を待っている。途中で終わるのは、この二件だけとした。申込み1と2は承認が要る部屋、申込み3はすぐ成立する部屋への申込みである。
// 捨てたもの：時間が空いているか、カードの枠、代金。部屋は、値段と、確かめている途中かを、一つで表した。
//
//   quint verify "同時の申込みと部屋の条件.qnt" --backend=tlc --invariants atMostThree priceConfirmed onceEach notWhileChecking refusedRightly
//   quint test "同時の申込みと部屋の条件.qnt"
module submissions {
  type Row = { id: int, waiting: bool, agreedPrice: bool, checking: bool }     // agreedPrice は、確かめた額と、受け付けた時の値段が同じ
  type Work = { busy: bool, id: int, confirmed: int, full: bool, checking: bool, known: bool }
  pure val LIMIT: int = 3
  pure val IDS: Set[int] = 1.to(3)
  pure val BOTH: Set[int] = Set(1, 2)
  pure val IDLE: Work = { busy: false, id: 0, confirmed: 0, full: false, checking: false, known: false }
  pure def needsReply(id: int): bool = id != 3

  var rows: List[Row]        // 受け付けた申込み
  var price: int             // いまの部屋の値段
  var checking: bool         // 失われた予約を確かめている途中
  var works: int -> Work
  var wrongRefusal: bool     // 理由が無いのに断った（検査のためだけに持つ）

  pure def waitingCount(rs: List[Row]): int = rs.foldl(0, (n, r) => if (r.waiting and needsReply(r.id)) n + 1 else n)
  pure def has(rs: List[Row], id: int): bool = rs.foldl(false, (b, r) => b or r.id == id)
  pure def first(id: int): Row = { id: id, waiting: true, agreedPrice: true, checking: false }

  action init = all {
    rows' = List(first(8), first(9)), price' = 2, checking' = false, works' = BOTH.mapBy(p => IDLE), wrongRefusal' = false,
  }
  action keepRoom = all { price' = price, checking' = checking }

  action read(p: int, id: int): bool = all {
    not(works.get(p).busy), p == 2 implies works.get(1).busy,      // 二つの処理は同じなので、先に1を使う
    works' = works.set(p, { busy: true, id: id, confirmed: price, full: waitingCount(rows) >= LIMIT, checking: checking, known: has(rows, id) }),
    rows' = rows, keepRoom, wrongRefusal' = wrongRefusal,
  }
  action commitWith(p: int, full: bool, priceNow: int, checkingNow: bool, known: bool): bool = {
    val w = works.get(p)
    val refuse = checkingNow or priceNow != w.confirmed or (needsReply(w.id) and full)
    val reason = checking or price != w.confirmed or (needsReply(w.id) and waitingCount(rows) >= LIMIT)
    all {
      w.busy, works' = works.set(p, IDLE), keepRoom,
      if (known) all { rows' = rows, wrongRefusal' = wrongRefusal }
      else if (refuse) all { rows' = rows, wrongRefusal' = (wrongRefusal or not(reason)) }
      else all {
        rows.length() < 6, wrongRefusal' = wrongRefusal,
        rows' = rows.append({ id: w.id, waiting: true, agreedPrice: w.confirmed == price, checking: checking }),
      },
    }
  }
  // 件数、値段、確かめている途中か、同じ申込みが残っているかを、確定する時に読み直す。
  action commit(p: int): bool = commitWith(p, waitingCount(rows) >= LIMIT, price, checking, has(rows, works.get(p).id))
  // 返事を待つ申込みが、承認、断り、取り下げ、期限切れのどれかで終わる。
  action finish(i: int): bool = all {
    i < rows.length(), rows[i].waiting, rows' = rows.replaceAt(i, { ...rows[i], waiting: false }), works' = works, keepRoom, wrongRefusal' = wrongRefusal,
  }
  action changePrice = all { price' = 5 - price, checking' = checking, rows' = rows, works' = works, wrongRefusal' = wrongRefusal }
  action toggleCheck = all { checking' = not(checking), price' = price, rows' = rows, works' = works, wrongRefusal' = wrongRefusal }
  action others(p: int, id: int, i: int): bool = any { read(p, id), finish(i), changePrice, toggleCheck }
  action step = {
    nondet p = BOTH.oneOf()
    nondet id = IDS.oneOf()
    nondet i = Set(0, 1).oneOf()
    any { others(p, id, i), commit(p) }
  }

  val atMostThree = waitingCount(rows) <= LIMIT
  val priceConfirmed = rows.indices().forall(i => rows[i].agreedPrice)
  val onceEach = rows.indices().forall(i => rows.indices().forall(j => rows[i].id == rows[j].id implies i == j))
  val notWhileChecking = rows.indices().forall(i => not(rows[i].checking))
  val refusedRightly = not(wrongRefusal)

  // 前件に届く例
  // 二件が待つ人の、同時の二件。一件だけを受け付ける（BDD-BOOKING-AGREEMENT-033）。
  run twoAtOnceTest = init.then(read(1, 1)).then(read(2, 2)).then(commit(1)).expect(waitingCount(rows) == 3).then(commit(2)).expect(rows.length() == 3)
  // 読んだ後に値段が上がる（BDD-BOOKING-AGREEMENT-034）。
  run priceRisesTest = init.then(read(1, 1)).then(changePrice).then(commit(1)).expect(rows.length() == 2)
  // 同じ申込みが二度届いて重なる。
  run sentTwiceTest = init.then(read(1, 1)).then(read(2, 1)).then(commit(1)).then(commit(2)).expect(rows.length() == 3)
  // 三件が待っていても、すぐ成立する部屋への申込みは受け付ける。
  run immediateTest = init.then(read(1, 1)).then(commit(1)).then(read(1, 3)).then(commit(1)).expect(rows.length() == 4)
  // 三件と読んだ後に一件が終われば、断らない。
  run freedTest = init.then(read(1, 1)).then(commit(1)).then(read(1, 2)).then(finish(0)).then(commit(1)).expect(rows.length() == 4)
}
