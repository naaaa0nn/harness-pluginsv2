// 借主が同じ申込みを再送しても、予約と利用料の支払いが一件ずつで済み、答えが食い違わないかを調べる。
// 検証する資料：予約の抽象モデル。注釈の I、A、O は、その資料の記号である。
// 一度目と二度目は、どちらが先に確定してもよい。間に、別の借主の申込み、取消し、利用開始時刻が入りうる。
module same_application {
  type Send = { state: str, sawNone: bool }   // sawNone は、成立した予約がまだ無いと確かめたか
  pure val SENDS = Set(1, 2)                  // 同じ申込みの、一度目と二度目

  var sends: int -> Send
  var made: int            // この申込みから成立した予約の数。取消済みの予約も数える
  var paid: int            // 成立した利用料の支払いの数
  var cancelled: bool      // 成立した予約を、借主が取り消したか
  var otherTook: bool      // 別の借主の予約が、同じ時間に成立したか
  var started: bool        // 利用開始時刻になったか
  var refusedThoughMade: bool   // 検査用。成立した予約があるのに断ったことがあるか

  def roomFree: bool = not(otherTook) and (made == 0 or cancelled)

  action init = all {
    sends' = SENDS.mapBy(_ => { state: "new", sawNone: false }),
    made' = 0, paid' = 0, cancelled' = false, otherTook' = false, started' = false, refusedThoughMade' = false,
  }
  action keepRest = all { otherTook' = otherTook, started' = started }
  action read(id: int): bool = all {
    sends.get(id).state == "new",
    sends' = sends.set(id, { state: "read", sawNone: made == 0 }),
    made' = made, paid' = paid, cancelled' = cancelled, refusedThoughMade' = refusedThoughMade, keepRest,
  }
  // already は、成立した予約があると判断したか。あれば、成立したと答えるだけで何も増やさない。
  action commit(id: int, already: bool, accept: bool): bool = all {
    sends.get(id).state == "read",
    val creates = not(already) and accept
    all {
      sends' = sends.set(id, { state: if (already or accept) "accepted" else "refused", sawNone: false }),
      made' = if (creates) made + 1 else made,
      paid' = if (creates) paid + 1 else paid,
      refusedThoughMade' = (refusedThoughMade or (made > 0 and not(already) and not(accept))),
    },
    cancelled' = cancelled, keepRest,
  }
  action cancel = all {
    made > 0, not(cancelled), not(started), cancelled' = true,
    sends' = sends, made' = made, paid' = paid, refusedThoughMade' = refusedThoughMade, keepRest,
  }
  action other = all {
    roomFree, not(started), otherTook' = true, started' = started,
    sends' = sends, made' = made, paid' = paid, cancelled' = cancelled, refusedThoughMade' = refusedThoughMade,
  }
  action start = all {
    started' = true, otherTook' = otherTook,
    sends' = sends, made' = made, paid' = paid, cancelled' = cancelled, refusedThoughMade' = refusedThoughMade,
  }
  action others(id: int): bool = any { read(id), cancel, other, start }

  // 今の決まり（O1 ⑤）：確定する時点で、この申込みから成立した予約があるかを先に確かめる。
  action commitNow(id: int): bool = commit(id, made > 0, roomFree and not(started))
  action step = {
    nondet id = SENDS.oneOf()
    any { others(id), commitNow(id) }
  }

  // I7、I2 一つの申込みから成立する予約と利用料の支払いは、一件ずつまでである。
  val onlyOnce = made <= 1 and paid == made
  // A3 成立した予約がある申込みを、断ったと答えない。
  val sameAnswer = not(refusedThoughMade)

  run sendTwiceTest = init.then(read(1)).then(commitNow(1)).then(read(2)).then(commitNow(2))
    .expect(made == 1 and paid == 1 and sends.get(2).state == "accepted")
  run bothReadFirstTest = init.then(read(1)).then(read(2)).expect(sends.get(1).sawNone and sends.get(2).sawNone)
    .then(commitNow(2)).then(commitNow(1)).expect(made == 1 and sends.get(1).state == "accepted")
  run resendAfterStartTest = init.then(read(1)).then(commitNow(1)).then(start).then(read(2)).then(commitNow(2))
    .expect(made == 1 and sends.get(2).state == "accepted")
  run resendAfterCancelTest = init.then(read(1)).then(commitNow(1)).then(cancel).then(read(2)).then(commitNow(2))
    .expect(made == 1 and paid == 1)
}
