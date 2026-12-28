// 取消しが確定した後に、返済と年の経費のどちらかへ、取り消す前の額が残らないか。
// 一回の応答で見せる差の額と、減った立替が食い違わないか。
//
//   consistent  取り消した後は、返す額も今の経費も0円である
//   sameView    差の額がマイナスなら減った立替を見せ、0円なら見せない
//
// 10,000円の立替が一件だけあり、その年の申告に使って記録してある。
// 振込は取り消す前に済み、記録だけが遅れることもある。
module cancellation {
  type View = { total: int, reduced: bool }
  type State = { cancelled: bool, reflected: bool, recorded: bool, seen: List[View], half: List[int] }
  var state: State
  pure val filed = 10000

  // 取り消した立替を除いた、今の経費
  val current = if (state.reflected) 0 else filed
  val due = if (state.cancelled or state.recorded) 0 else filed
  val recover = if (state.cancelled and state.recorded) filed else 0

  action init = state' = { cancelled: false, reflected: false, recorded: false, seen: [], half: [] }
  // 立替から計算する方式も、同じコミットで年別合計を変える方式も、取消しと額は同時に切り替わる。
  action cancel = all {
    not(state.cancelled),
    state' = state.with("cancelled", true).with("reflected", true),
  }
  action recordEarlierTransfer = all {
    not(state.recorded),
    state' = state.with("recorded", true),
  }
  // 年の経費を開く。合計と、減った立替を、同じスナップショットから読む。
  action look = state' = state.with("seen", [{ total: current, reduced: state.cancelled }])
  action idle = state' = state
  action step = any { cancel, recordEarlierTransfer, look, idle }

  val consistent = not(state.cancelled) or (current == 0 and due == 0)
  val sameView = state.seen.indices().forall(i => { val v = state.seen[i] { (v.total < filed) == v.reduced } })

  run ordinaryTest = init.then(recordEarlierTransfer).then(cancel).then(look)
    .expect(recover == 10000 and current - filed == -10000 and state.seen == [{ total: 0, reduced: true }])
  run overlapTest = init.then(cancel).expect(current == 0 and recover == 0)
    .then(recordEarlierTransfer)
    .expect(recover == 10000 and current - filed == -10000)
  run lookBeforeCancelTest = init.then(look).then(cancel)
    .expect(state.seen == [{ total: 10000, reduced: false }])
}
