// 振込の競合.qnt から、記録を残す時に、立替一件に一行だけという制約を外す。
// 状態と性質の意味は 振込の競合.qnt と同じである。結果は検証の記録.md にある。
module transfer {
  type State = { checked: Set[int], rows: Set[int], lost: bool }
  var state: State

  action init = state' = { checked: Set(), rows: Set(), lost: false }
  action inspect(id) = all {
    state.rows == Set(),
    state' = state.with("checked", state.checked.union(Set(id))),
  }
  action save(id) = all {
    id.in(state.checked),
    // もう行があるかを、残す時に確かめない。
    state' = state.with("rows", state.rows.union(Set(id))),
  }
  action loseResponse = all {
    state.rows != Set(),
    state' = state.with("lost", true),
  }
  action replay(id) = all {
    state.lost and id.in(state.rows),
    state' = state,
  }
  action idle = state' = state
  action step = any {
    inspect(0), inspect(1), save(0), save(1),
    loseResponse, replay(0), replay(1), idle,
  }

  val onlyOne = state.rows.size() <= 1
  run ordinaryTest = init.then(inspect(0)).then(save(0))
    .expect(state.rows == Set(0))
  run overlapTest = init.then(inspect(0)).then(inspect(1)).then(save(0))
    .then(loseResponse).then(replay(0))
    .expect(state.checked == Set(0, 1) and state.rows == Set(0))
}
