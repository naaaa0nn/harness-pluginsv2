module purchase {
  // 販売10枚のうち9枚が売れた後。二人が別々に1枚を申し込む。
  type State = { sold: int, read: int -> int, finished: Set[int] }
  var state: State
  action init = state' = { sold: 9, read: Map(1 -> 0, 2 -> 0), finished: Set() }

  action readStock(request: int): bool = all {
    not(state.finished.contains(request)),
    state' = { ...state, read: state.read.set(request, state.sold) },
  }

  // 0はロック後の再判定、1は条件付き更新、2は古い読取りで確定。
  action decide(request: int, mode: int): bool = {
    val seen = state.read.get(request)
    val canSell = if (mode == 0) state.sold < 10 else
      seen < 10 and (mode == 2 or seen == state.sold)
    all {
      seen != 0 and not(state.finished.contains(request)),
      state' = { ...state,
        sold: state.sold + (if (canSell) 1 else 0),
        finished: state.finished.union(Set(request)),
      },
    }
  }

  action advance(mode: int): bool = any {
    readStock(1), readStock(2), decide(1, mode), decide(2, mode), state' = state,
  }
  action step = advance(0)
  action conditionalStep = advance(1)
  action staleStep = advance(2)
  val withinLimit = state.sold <= 10

  run singlePurchaseTest = init.then(readStock(1)).then(decide(1, 0))
    .expect(state.sold == 10)
  run sameStockTest = init.then(readStock(1)).then(readStock(2))
    .then(decide(1, 0)).then(decide(2, 0))
    .expect(state.sold == 10 and state.finished.size() == 2)
  run conditionalTest = init.then(readStock(1)).then(readStock(2))
    .then(decide(1, 1)).then(decide(2, 1))
    .expect(state.sold == 10 and state.finished.size() == 2)
}
