// 申込みが同時に届き、部屋の条件が途中で変わるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「同時の申込みと部屋の条件.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module submissions_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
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

  action allOf(commitOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet id = IDS.oneOf()
    nondet i = Set(0, 1).oneOf()
    any { others(p, id, i), commitOf(p) }
  }
  // 件数を、読んだ時のまま使う。
  action stepCountAsRead = allOf(p => commitWith(p, works.get(p).full, price, checking, has(rows, works.get(p).id)))
  // 値段を、読んだ時のまま使う。
  action stepPriceAsRead = allOf(p => commitWith(p, waitingCount(rows) >= LIMIT, works.get(p).confirmed, checking, has(rows, works.get(p).id)))
  // 失われた予約を確かめ始めたかを、確定する時に読み直さない。
  action stepCheckingAsRead = allOf(p => commitWith(p, waitingCount(rows) >= LIMIT, price, works.get(p).checking, has(rows, works.get(p).id)))
  // 同じ申込みがもう残っているかを、確定する時に読み直さない。
  action stepSentAsRead = allOf(p => commitWith(p, waitingCount(rows) >= LIMIT, price, checking, works.get(p).known))
}
