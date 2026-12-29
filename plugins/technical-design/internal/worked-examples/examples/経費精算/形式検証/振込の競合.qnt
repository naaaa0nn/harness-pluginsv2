// 二つの画面が、同じ立替の振込を同時に記録しても、記録は一件だけ残り、どちらの画面にも本当の結果を答えるか。
//
//   onlyOne          一件の立替の振込の記録は、一件までである
//   sameTransferTold 同じ日時の振込がもう記録されていれば、別の画面にも「もう記録してある」と答える
//   otherRefused     別の日時の振込がもう記録されていれば、断る
//   sameReply        同じ要求IDの送り直しには、初めと同じ結果を返す
//
// 承認した立替が一件ある。画面0と画面1は、要求IDを一つずつ持つ。振込の日時は二通り（1と2）で、どちらも取消しより前である。
// 応答はいつでも失われうるので、送った要求は、何度でも送り直せる。
module transfer {
  type Row = { by: int, at: int }
  // at は、送った振込の日時。まだ送っていなければ 0。sawNone は、送った時に、振込の行が無かったか。
  type Request = { at: int, sawNone: bool }
  type State = { cancelled: bool, requests: int -> Request, rows: List[Row], results: int -> str }
  var state: State
  // ここから下は、検査のためだけに持つ。
  var told: int -> str        // 画面に初めて返した、断り以外の結果
  var drifted: bool           // 同じ要求IDに、初めと違う結果を返したことがある
  var untold: bool            // 同じ日時の振込がもうあるのに、記録したともう記録してあるとも答えなかったことがある
  var accepted: bool          // 別の日時の振込がもうあるのに、断らなかったことがある
  pure val SCREENS = Set(0, 1)

  action init = all {
    state' = { cancelled: false, requests: SCREENS.mapBy(_ => { at: 0, sawNone: false }), rows: [], results: SCREENS.mapBy(_ => "無い") },
    told' = SCREENS.mapBy(_ => "無い"), drifted' = false, untold' = false, accepted' = false,
  }
  action keepChecks = all { told' = told, drifted' = drifted, untold' = untold, accepted' = accepted }
  action send(id: int, at: int): bool = all {
    state.requests.get(id).at == 0,
    state' = { ...state, requests: state.requests.set(id, { at: at, sawNone: state.rows == [] }) }, keepChecks,
  }
  action cancel = all { not(state.cancelled), state' = { ...state, cancelled: true }, keepChecks }

  // 立替の行をロックして読み直し、答えを決めて、振込の行と操作の結果を一つのトランザクションでコミットする。
  // off に渡した名前の決まりだけを、外す。
  action commit(off: str, id: int): bool = {
    val request = state.requests.get(id)
    val before = state.results.get(id)
    val none = if (off == "asRead") request.sawNone else state.rows == []
    val reply =
      if (before != "無い" and off != "noResult") before
      else if (off == "refuseCancelled" and state.cancelled) "断った"
      else if (none) "記録した"
      else if (state.rows.length() > 0 and (state.rows[0].at == request.at or off == "anyTime") and off != "refuseSame") "もう記録してある"
      else "断った"
    val added = reply == "記録した" and (before == "無い" or off == "noResult")
    val same = state.rows.length() > 0 and state.rows[0].at == request.at
    val other = state.rows.length() > 0 and state.rows[0].at != request.at
    all {
      request.at != 0,
      state' = { ...state,
        rows: if (added) state.rows.append({ by: id, at: request.at }) else state.rows,
        // 断ったときは、結果を残さない。送り直しは、その時の事実で確かめ直す。
        results: if (reply == "断った") state.results else state.results.set(id, reply) },
      told' = if (told.get(id) == "無い" and reply != "断った") told.set(id, reply) else told,
      drifted' = (drifted or (told.get(id) != "無い" and told.get(id) != reply)),
      untold' = (untold or (same and reply == "断った")),
      accepted' = (accepted or (other and reply != "断った")),
    }
  }
  action idle = all { state' = state, keepChecks }
  action plan(off: str): bool = {
    nondet id = SCREENS.oneOf()
    nondet at = Set(1, 2).oneOf()
    any { send(id, at), commit(off, id), cancel, idle }
  }
  // 今の決まり：どれも外さない。
  action step = plan("")

  val onlyOne = state.rows.length() <= 1
  val sameTransferTold = not(untold)
  val otherRefused = not(accepted)
  val sameReply = not(drifted)

  // 一つの画面から記録する。
  run ordinaryTest = init.then(send(0, 1)).then(commit("", 0))
    .expect(state.rows == [{ by: 0, at: 1 }] and told.get(0) == "記録した")
  // 二つの画面が、どちらも記録は無いと読み、同じ日時の振込を送る。二つ目には、もう記録してあると答える。
  run overlapTest = init.then(send(0, 1)).then(send(1, 1)).expect(SCREENS.forall(id => state.requests.get(id).sawNone))
    .then(commit("", 0)).then(commit("", 1))
    .expect(state.rows == [{ by: 0, at: 1 }] and told.get(1) == "もう記録してある")
  // 二つ目が、別の日時の振込を送る。断り、前の記録を残す。
  run otherTimeTest = init.then(send(0, 1)).then(send(1, 2)).then(commit("", 0)).then(commit("", 1))
    .expect(state.rows == [{ by: 0, at: 1 }] and told.get(1) == "無い")
  // 応答を失い、取り消された後で、両方の画面が送り直す。答えは変わらない。
  run againAfterCancelTest = init.then(send(0, 1)).then(send(1, 1)).then(commit("", 0)).then(cancel).then(commit("", 0)).then(commit("", 1))
    .expect(told == Map(0 -> "記録した", 1 -> "もう記録してある") and onlyOne and sameTransferTold and sameReply)
}
