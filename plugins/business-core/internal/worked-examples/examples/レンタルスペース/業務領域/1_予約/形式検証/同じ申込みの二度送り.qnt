// 借主が同じ申込みを再送しても、予約と利用料の支払いが一件ずつで済み、答えが食い違わないかを調べる。
// 同じ部屋の同じ利用時間を改めて申し込んだときに、再送と取り違えないかも調べる。
// 検証する資料：予約の業務知識、予約の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// どの申込みが先に確定してもよい。間に、別の借主の申込み、取消し、利用開始時刻が入りうる。
module same_application {
  type Send = { state: str, sawNone: bool }   // sawNone は、成立した予約がまだ無いと確かめたか
  type Booking = { made: int, paid: int, cancelled: bool }   // 成立した予約の数（取消済みも数える）、支払いの数、取り消したか
  // 1と2は、申込み1の一度目と二度目。3は、同じ借主が同じ部屋の同じ利用時間を改めて申し込む、申込み2である。
  pure val SENDS = Set(1, 2, 3)
  pure val APPLICATIONS = Set(1, 2)
  pure def applicationOf(id: int): int = if (id == 3) 2 else 1

  var sends: int -> Send
  var bookings: int -> Booking   // 申込みごと
  var otherTook: bool            // 別の借主の予約が、同じ時間に成立したか
  var started: bool              // 利用開始時刻になったか
  var refusedThoughMade: bool    // 検査用。成立した予約があるのに断ったことがあるか
  var refusedThoughFree: bool    // 検査用。条件を満たす申込みを断ったことがあるか

  def bookingOf(id: int): Booking = bookings.get(applicationOf(id))
  // 予約の業務知識「予約の申込み」：申し込む利用時間と清掃時間が、同じ部屋の予約済み時間とも、貸出停止時間とも重ならない
  // 予約の業務知識「予約の終わり方」：その予約の利用時間と清掃時間は空き時間に戻り、別の借主が申し込める。
  def roomFree: bool = not(otherTook) and APPLICATIONS.forall(a => bookings.get(a).made == 0 or bookings.get(a).cancelled)

  action init = all {
    sends' = SENDS.mapBy(_ => { state: "new", sawNone: false }),
    bookings' = APPLICATIONS.mapBy(_ => { made: 0, paid: 0, cancelled: false }),
    otherTook' = false, started' = false, refusedThoughMade' = false, refusedThoughFree' = false,
  }
  action keepRest = all { otherTook' = otherTook, started' = started }
  action keepFlags = all { refusedThoughMade' = refusedThoughMade, refusedThoughFree' = refusedThoughFree }
  action read(id: int): bool = all {
    sends.get(id).state == "new",
    sends' = sends.set(id, { state: "read", sawNone: bookingOf(id).made == 0 }),
    bookings' = bookings, keepFlags, keepRest,
  }
  // 予約の永続化「保存の保証」：もう成立していれば、新しい予約も支払いも残さず、一度目の申込みで成立したと答える。
  // already は、成立した予約があると判断したか。あれば、成立したと答えるだけで何も増やさない。
  action commit(id: int, already: bool, accept: bool): bool = all {
    sends.get(id).state == "read",
    val refused = not(already) and not(accept)
    all {
      sends' = sends.set(id, { state: if (refused) "refused" else "accepted", sawNone: false }),
      bookings' = if (not(already) and accept)
          bookings.set(applicationOf(id), { made: bookingOf(id).made + 1, paid: bookingOf(id).paid + 1, cancelled: false })
        else bookings,
      refusedThoughMade' = (refusedThoughMade or (refused and bookingOf(id).made > 0)),
      // 判定の式を使わず、部屋をふさぐ予約の件数から別に書く。
      refusedThoughFree' = (refusedThoughFree or (refused and bookingOf(id).made == 0 and not(started) and not(otherTook)
        and APPLICATIONS.filter(a => bookings.get(a).made > 0 and not(bookings.get(a).cancelled)).size() == 0)),
    },
    keepRest,
  }
  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  action cancel(a: int): bool = all {
    bookings.get(a).made > 0, not(bookings.get(a).cancelled), not(started),
    bookings' = bookings.setBy(a, b => b.with("cancelled", true)),
    sends' = sends, keepFlags, keepRest,
  }
  // 予約の業務知識「予約の申込み」：申し込む利用時間と清掃時間が、同じ部屋の予約済み時間とも、貸出停止時間とも重ならない
  // 予約の業務知識「予約の申込み」：プロダクトが申込みを確定する時刻が、利用開始時刻より前である
  action other = all {
    roomFree, not(started), otherTook' = true, started' = started,
    sends' = sends, bookings' = bookings, keepFlags,
  }
  action start = all {
    started' = true, otherTook' = otherTook,
    sends' = sends, bookings' = bookings, keepFlags,
  }
  action others(id: int): bool = any { read(id), cancel(applicationOf(id)), other, start }

  // 予約の永続化「操作の競合」：一度目の申込みで成立した予約を残し、二度目の申込みにも、予約が成立したと答える
  // 予約の永続化「保存の保証」：一度目が断られた申込みの再送。このときは、再送された時の空き時間で改めて決める。
  // 予約の業務知識「予約の申込み」：プロダクトが申込みを確定する時刻が、利用開始時刻より前である
  // 確定する時点で、この申込みから成立した予約があるかを先に確かめる。
  action commitNow(id: int): bool = commit(id, bookingOf(id).made > 0, roomFree and not(started))
  action step = {
    nondet id = SENDS.oneOf()
    any { others(id), commitNow(id) }
  }

  // 予約の業務知識「常に成り立つ条件」：予約が成立した借主は利用料を払っていて、申込みを断られた借主は利用料を払っていない。
  // 予約の永続化「保存の保証」：同じ依頼が再送されても、プロダクトは一度だけ成立させ、再送された依頼に「できなかった」とは答えない。
  // 一つの申込みから成立する予約と利用料の支払いは、一件ずつまでである。
  val onlyOnce = APPLICATIONS.forall(a => bookings.get(a).made <= 1 and bookings.get(a).paid == bookings.get(a).made)
  // 予約の永続化「保存の保証」：同じ依頼が再送されても、プロダクトは一度だけ成立させ、再送された依頼に「できなかった」とは答えない。
  val sameAnswer = not(refusedThoughMade)
  // 予約の永続化「保存の保証」：予約の申込みだけは、どの申込みかを残して見分ける。
  // 成立したと答えた申込みには、その申込みから成立した予約がある。
  val acceptedHasBooking = SENDS.forall(id => sends.get(id).state == "accepted" implies bookingOf(id).made > 0)
  // 予約の永続化「保存の保証」：一度目が断られた申込みの再送。このときは、再送された時の空き時間で改めて決める。同じ借主の、別の申込み。
  // 条件を満たす申込みを断らない。
  val refusedOnlyWhenTaken = not(refusedThoughFree)

  run sendTwiceTest = init.then(read(1)).then(commitNow(1)).then(read(2)).then(commitNow(2))
    .expect(bookingOf(1) == { made: 1, paid: 1, cancelled: false } and sends.get(2).state == "accepted")
  run bothReadFirstTest = init.then(read(1)).then(read(2)).expect(sends.get(1).sawNone and sends.get(2).sawNone)
    .then(commitNow(2)).then(commitNow(1)).expect(bookingOf(1).made == 1 and sends.get(1).state == "accepted")
  // 予約の永続化「保存の保証」：利用開始時刻を過ぎてから再送された申込みにも、同じ答えを返す。
  run resendAfterStartTest = init.then(read(1)).then(commitNow(1)).then(start).then(read(2)).then(commitNow(2))
    .expect(bookingOf(1).made == 1 and sends.get(2).state == "accepted")
  // 予約の永続化「保存の保証」：成立した後に取消済みになった予約も、成立したことに数える。
  // 空いた時間に、別の借主の予約が先に成立していても、同じ答えを返す。
  run resendAfterCancelTest = init.then(read(1)).then(commitNow(1)).then(cancel(1)).then(other).then(read(2)).then(commitNow(2))
    .expect(bookingOf(1).made == 1 and bookingOf(1).paid == 1 and sends.get(2).state == "accepted")
  // 予約の永続化「保存の保証」：借主は、予約を取り消した後に、同じ部屋の同じ利用時間を改めて申し込める。
  run applyAgainTest = init.then(read(1)).then(commitNow(1)).then(cancel(1)).then(read(3)).then(commitNow(3))
    .expect(bookingOf(1).made == 1 and bookingOf(3) == { made: 1, paid: 1, cancelled: false } and sends.get(3).state == "accepted")
  // 一度目を断られた後に時間が空き、再送した申込みが成立する。
  run resendAfterRefusalTest = init.then(read(3)).then(commitNow(3)).then(read(1)).then(commitNow(1))
    .expect(sends.get(1).state == "refused").then(cancel(2)).then(read(2)).then(commitNow(2))
    .expect(bookingOf(2).made == 1 and sends.get(2).state == "accepted")
}
