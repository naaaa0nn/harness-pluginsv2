// 取消しと振込の記録がどの順に確定しても、残った振込は、取消しの日時と同じか、それより前か。
//
//   beforeCancel     取り消した立替に残る振込は、取消しの日時と同じか、それより前である
//   earlierAccepted  取り消す前に行った振込は、断らない
//
// 承認した立替が一件ある。時刻は 1 から 3 で、どの操作の間にも進む。
module cancel_time {
  // asked は、取消しの要求が届いた時刻。cancelledAt は、取消しの日時。transfer は、記録した振込の日時。どれも、無ければ 0。
  type State = { now: int, asked: int, cancelledAt: int, transfer: int }
  var state: State
  var needless: bool          // 検査のためだけに持つ。受けるべき振込を断ったことがある

  action init = all { state' = { now: 1, asked: 0, cancelledAt: 0, transfer: 0 }, needless' = false }
  action tick = all { state.now < 3, state' = { ...state, now: state.now + 1 }, needless' = needless }
  // 取消しの要求が届き、立替の行のロックを待つ。
  action ask = all { state.asked == 0, state' = { ...state, asked: state.now }, needless' = needless }
  // ロックを取り、その後の時刻を、取消しの日時にする。off に渡した名前の決まりだけを、外す。
  action cancel(off: str): bool = all {
    state.asked != 0, state.cancelledAt == 0,
    state' = { ...state, cancelledAt: if (off == "timeBeforeLock") state.asked else state.now }, needless' = needless,
  }
  // ロックを取って読み直し、振り込んだ日時を確かめて残す。
  action record(off: str, at: int): bool = {
    val ok = and {
      at <= state.now or off == "future",
      state.cancelledAt == 0 or at <= state.cancelledAt or off == "anyTransfer",
      state.cancelledAt == 0 or off != "refuseCancelled",
    }
    all {
      state.transfer == 0, state' = if (ok) { ...state, transfer: at } else state,
      needless' = (needless or (not(ok) and at <= state.now and not(state.cancelledAt != 0 and state.cancelledAt < at))),
    }
  }
  action idle = all { state' = state, needless' = needless }
  action plan(off: str): bool = { nondet at = Set(1, 2, 3).oneOf() any { tick, ask, cancel(off), record(off, at), idle } }
  action step = plan("")

  val beforeCancel = (state.transfer != 0 and state.cancelledAt != 0) implies state.transfer <= state.cancelledAt
  val earlierAccepted = not(needless)

  // 振り込み、取り消した後で、振込を記録する。
  run ordinaryTest = init.then(tick).then(ask).then(cancel("")).then(record("", 1)).expect(state.transfer == 1 and state.cancelledAt == 2)
  // 取消しがロックを待つ間に、後から行った振込が先に記録される。取消しの日時は、その振込より前にならない。
  run recordWhileWaitingTest = init.then(ask).then(tick).then(record("", 2)).then(cancel("")).expect(state.transfer == 2 and state.cancelledAt == 2)
  // 取り消した後に行った振込を断る。
  run transferAfterCancelTest = init.then(ask).then(cancel("")).then(tick).then(record("", 2)).expect(state.transfer == 0 and earlierAccepted)
  // まだ来ていない日時の振込を断る。
  run futureTest = init.then(record("", 2)).expect(state.transfer == 0)
}
