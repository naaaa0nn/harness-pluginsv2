module admission {
  // 同じチケットとエリア。入口ごとの要求1・2と要求1の再送を調べる。
  type State = { accepted: int, results: int -> int }
  var state: State
  action init = state' = { accepted: 0, results: Map(1 -> 0, 2 -> 0) }

  action ask(request: int, unique: bool): bool = {
    val prior = state.results.get(request)
    val allowed = prior == 0 and (not(unique) or state.accepted == 0)
    val outcome = if (prior != 0) prior else if (allowed) 1 else -1
    state' = {
      accepted: state.accepted + (if (allowed) 1 else 0),
      results: state.results.set(request, outcome),
    }
  }
  action step = any { ask(1, true), ask(2, true) }
  action noUniqueStep = any { ask(1, false), ask(2, false) }
  val atMostOnce = state.accepted <= 1

  run replayTest = init.then(ask(1, true)).then(ask(1, true))
    .expect(state.accepted == 1 and state.results.get(1) == 1)
  run secondGateTest = init.then(ask(1, true)).then(ask(2, true))
    .expect(state.accepted == 1 and state.results.get(2) == -1)
}
