// 二つの画面が、同じ立替の振込を同時に記録しても、記録は一件だけ残るか。
//
//   onlyOne  一件の立替の振込の記録は、一件までである
//
// 取り消していない立替が一件ある。checked は「まだ記録が無い」と読んだ要求、rows は残った記録、lost は応答が失われたことを表す。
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
    // transfer の主キーは立替の番号である。もう行があれば、二行目は残らない。
    state.rows == Set(),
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
