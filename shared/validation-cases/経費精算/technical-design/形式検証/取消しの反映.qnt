// 取消しが確定した後に開いた画面へ、取り消す前の返す額か年の経費が出ないか。
// 一回の応答で見せる差の額と、減った立替が食い違わないか。
//
//   freshAfterCancel  取消しが確定した後に始まった読み取りは、返す額も今の経費も0円で、減った立替を見せる
//   sameView          差の額がマイナスなら減った立替を見せ、0円なら見せない
//
// 10,000円の立替が一件だけあり、その年の申告に使って記録してある。
// 振込は取り消す前に済み、記録だけが遅れることもある。
module cancellation {
  // afterCancel は、読み取りが、取消しの確定した後に始まったか。検査のためだけに持つ。
  type View = { total: int, reduced: bool, due: int, afterCancel: bool }
  // dueKnows と yearKnows は、返す額と年の経費が、取消しを使っているか。
  // opened は、始まってまだ答えていない読み取り。half は、先に読んだ今の経費。
  type State = { cancelled: bool, dueKnows: bool, yearKnows: bool, recorded: bool, opened: List[bool], half: List[int], seen: List[View] }
  var state: State
  pure val filed = 10000

  // 取り消した立替を除いた、今の経費
  val current = if (state.yearKnows) 0 else filed
  val due = if (state.dueKnows or state.recorded) 0 else filed
  val recover = if (state.cancelled and state.recorded) filed else 0

  action init = state' = { cancelled: false, dueKnows: false, yearKnows: false, recorded: false, opened: [], half: [], seen: [] }
  // 立替から計算する方式も、同じコミットで年別合計を変える方式も、取消しと二つの額は同時に切り替わる。off に渡した名前の決まりだけを、外す。
  action cancel(off: str): bool = all {
    not(state.cancelled),
    state' = { ...state, cancelled: true, dueKnows: off != "dueLate", yearKnows: off != "yearLate" },
  }
  // 遅れていた方が、後から取消しを使い始める。今の決まりでは、何も変わらない。
  action catchUp = all { state.cancelled, state' = { ...state, dueKnows: true, yearKnows: true } }
  action recordEarlierTransfer = all { not(state.recorded), state' = { ...state, recorded: true } }
  // 画面を開く。読み取りが始まってから答えるまでの間に、取消しが確定することもある。
  action open = all { state.opened == [], state' = { ...state, opened: [state.cancelled], half: [], seen: [] } }
  // 今の経費、減った立替、返す額を、同じスナップショットから読んで答える。
  action answer(off: str): bool = all {
    state.opened != [], off != "splitRead",
    state' = { ...state, opened: [], seen: [
      // 取り消す前の行を読む。どの値も古いので、互いには食い違わない。
      if (off == "oldRead") { total: filed, reduced: false, due: if (state.recorded) 0 else filed, afterCancel: state.opened[0] }
      else { total: current, reduced: state.cancelled, due: due, afterCancel: state.opened[0] }
    ] },
  }
  // 今の経費だけを先に読み、残りを後から読む。
  action readTotal(off: str): bool = all { off == "splitRead", state.opened != [], state.half == [], state' = { ...state, half: [current] } }
  action readRest(off: str): bool = all {
    off == "splitRead", state.opened != [], state.half != [],
    state' = { ...state, opened: [], half: [], seen: [{ total: state.half[0], reduced: state.cancelled, due: due, afterCancel: state.opened[0] }] },
  }
  action idle = state' = state
  action plan(off: str): bool = any { cancel(off), catchUp, recordEarlierTransfer, open, answer(off), readTotal(off), readRest(off), idle }
  // 今の決まり：どれも外さない。
  action step = plan("")

  val freshAfterCancel = state.seen.indices().forall(i => { val v = state.seen[i] { v.afterCancel implies (v.total == 0 and v.due == 0 and v.reduced) } })
  val sameView = state.seen.indices().forall(i => { val v = state.seen[i] { (v.total < filed) == v.reduced } })

  run ordinaryTest = init.then(recordEarlierTransfer).then(cancel("")).then(open).then(answer(""))
    .expect(recover == 10000 and current - filed == -10000 and state.seen == [{ total: 0, reduced: true, due: 0, afterCancel: true }])
  run overlapTest = init.then(cancel("")).expect(current == 0 and due == 0 and recover == 0)
    .then(recordEarlierTransfer)
    .expect(recover == 10000 and current - filed == -10000)
  // 読み取りが始まった後、答える前に取り消す。
  run cancelWhileReadingTest = init.then(open).then(cancel("")).then(answer("")).expect(sameView and state.seen[0].total == 0)
  // 答えた後に取り消し、開き直す。
  run openAgainTest = init.then(open).then(answer("")).expect(state.seen[0].total == 10000 and state.seen[0].due == 10000)
    .then(cancel("")).then(open).then(answer("")).expect(state.seen[0].afterCancel and freshAfterCancel)
}
