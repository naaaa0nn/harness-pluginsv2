// 取消しの反映.qnt の決まりを、一つずつ外す。w が外した決まりの名前で、asAgreed は何も外さない。
// 状態と性質の意味は 取消しの反映.qnt と同じである。結果は検証の記録.md にある。
module cancellation_before {
  type View = { total: int, reduced: bool }
  type State = { cancelled: bool, reflected: bool, recorded: bool, seen: List[View], half: List[int] }
  var state: State
  pure val filed = 10000

  // 取り消した立替を除いた、今の経費
  val current = if (state.reflected) 0 else filed
  val due = if (state.cancelled or state.recorded) 0 else filed
  val recover = if (state.cancelled and state.recorded) filed else 0

  action init = state' = { cancelled: false, reflected: false, recorded: false, seen: [], half: [] }
  action cancel(w: str): bool = all {
    not(state.cancelled),
    state' = state.with("cancelled", true).with("reflected", w != "reflectLate"),
  }
  // 取消しとは別のコミットで、年別合計から引く。
  action catchUp = all {
    state.cancelled and not(state.reflected),
    state' = state.with("reflected", true),
  }
  action recordEarlierTransfer = all {
    not(state.recorded),
    state' = state.with("recorded", true),
  }
  action look(w: str): bool = all {
    w != "splitRead",
    state' = state.with("seen", [{ total: current, reduced: state.cancelled }]),
  }
  // 合計と、減った立替を、別々のスナップショットから読む。
  action readTotal(w: str): bool = all {
    w == "splitRead",
    state' = state.with("half", [current]).with("seen", []),
  }
  action readReduced(w: str): bool = all {
    w == "splitRead" and state.half.length() == 1,
    state' = state.with("seen", [{ total: state.half[0], reduced: state.cancelled }]).with("half", []),
  }
  action idle = state' = state
  action plan(w: str): bool = any { cancel(w), catchUp, recordEarlierTransfer, look(w), readTotal(w), readReduced(w), idle }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")        // 決まりを外さない。どの性質も通る
  action stepReflectLate = plan("reflectLate")  // 取消しと年別合計を、別々に確定する
  action stepSplitRead = plan("splitRead")      // 合計と、減った立替を、別々の時点から読む

  val consistent = not(state.cancelled) or (current == 0 and due == 0)
  val sameView = state.seen.indices().forall(i => { val v = state.seen[i] { (v.total < filed) == v.reduced } })
}
