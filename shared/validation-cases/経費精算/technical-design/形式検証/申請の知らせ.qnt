// 立替が「申請中」になった後、メールを送る前後で処理が止まっても、否認と修正が重なっても、事業主へのメールが抜けないか。
//
//   markedOnlyAfterSent  送ったと書いてある立替は、最後に「申請中」になった後に、メールの受付が済んでいる
//   sentOnlyForClaim     立替が残っていない申請のメールは送らない
//   everyPendingSent     「申請中」になった立替のメールは、いつか受け付けられるか、その前に事業主が答える
//
// 立替は一件で、直すのは二回まで。メールのサービスは、受け付けることも、止まっていることもある。受け付けた後で、応答だけが失われることもある。
module notice {
  // st は "無い"、"申請中"、"否認" のどれか。承認は、否認と同じく「申請中」でなくなるだけなので、分けない。
  // sending は、送り始めた時に読んだ revision。送っていなければ -1。replied は、受け付けたという応答があるか。tried は、一度は送り始めたか。
  type State = { st: str, revision: int, marked: bool, sending: int, replied: bool, tried: bool }
  var state: State
  // sent は、最後に「申請中」になった後に、メールのサービスが受け付けたか。経費アプリには分からないので、操作の条件では読まない。
  var sent: bool

  action init = all { state' = { st: "無い", revision: 0, marked: false, sending: -1, replied: false, tried: false }, sent' = false }
  // 立替の行をコミットする。まだ送っていないことは、同じ行の、送った日時が空であることで分かる。off に渡した名前の決まりだけを、外す。
  action submit(off: str): bool = all {
    state.st == "無い", state' = { ...state, st: "申請中", marked: off == "markFirst" }, sent' = sent,
  }
  action deny = all { state.st == "申請中", state' = { ...state, st: "否認" }, sent' = sent }
  // 否認された立替を直すと、「申請中」に戻り、送った日時を空にする。「申請中」の立替を直しても、送った日時は変えない。
  action save(off: str): bool = all {
    state.st != "無い", state.revision < 2,
    state' = { ...state, st: "申請中", revision: state.revision + 1, marked: if (state.st == "否認" and off != "keepMark") false else state.marked },
    sent' = if (state.st == "否認") false else sent,
  }
  // 定期の処理が、「申請中」で、送っていない立替を見つけて送り始める。
  action pick(off: str): bool = all {
    state.sending == -1, state.st == "申請中" or (off == "sendBeforeCommit" and state.st == "無い"), not(state.marked),
    off != "noRetry" or not(state.tried),
    state' = { ...state, sending: state.revision, replied: false, tried: true }, sent' = sent,
  }
  // メールのサービスが受け付ける。応答が届く前に、処理が止まることもある。
  action accept = all { state.sending != -1, sent' = true, state' = { ...state, replied: true } }
  // 受け付けたという応答を受けて、送った日時を書く。送り始めた後に直されていれば、書かない。
  action mark(off: str): bool = all {
    state.sending != -1, state.replied or off == "markWithoutReply", state.st != "無い",
    state' = { ...state, sending: -1, replied: false, marked: state.marked or state.sending == state.revision or off == "markAnyRevision" }, sent' = sent,
  }
  // 処理が止まるか、受け付けられない。送っている途中だったことは忘れる。
  action stop = all { state.sending != -1, state' = { ...state, sending: -1, replied: false }, sent' = sent }
  action idle = all { state' = state, sent' = sent }
  action plan(off: str): bool = any { submit(off), deny, save(off), pick(off), accept, mark(off), stop, idle }
  action step = plan("")

  val markedOnlyAfterSent = state.marked implies sent
  val sentOnlyForClaim = sent implies state.st != "無い"
  // 定期の処理が動き続け、送ることを繰り返せば、メールのサービスはいつか受け付ける、という仮定の下で調べる。
  temporal sentInTheEnd(off: str): bool = (pick(off).weakFair((state, sent)) and accept.strongFair((state, sent)))
    implies always(state.st == "申請中" implies eventually(sent or state.st != "申請中"))
  temporal everyPendingSent = sentInTheEnd("")

  run ordinaryTest = init.then(submit("")).then(pick("")).then(accept).then(mark("")).expect(state.marked and sent)
  // 受け付けられた後、送った日時を書く前に止まる。次の定期の処理が、同じメールをもう一度送る。
  run stopBeforeMarkTest = init.then(submit("")).then(pick("")).then(accept).then(stop).expect(sent and not(state.marked))
    .then(pick("")).then(accept).then(mark("")).expect(state.marked)
  // 受け付けられないうちに止まる。送っていないことが行に残っているので、次の定期の処理が送る。
  run stopBeforeAcceptTest = init.then(submit("")).then(pick("")).then(stop).expect(not(sent) and not(state.marked))
    .then(pick("")).then(accept).expect(sent)
  // 知らせた後に否認され、直して「申請中」に戻る。もう一度知らせる。
  run deniedThenSavedTest = init.then(submit("")).then(pick("")).then(accept).then(mark("")).then(deny).then(save(""))
    .expect(not(state.marked) and not(sent)).then(pick("")).then(accept).then(mark("")).expect(state.marked and sent)
  // 知らせた後、「申請中」のまま直す。もう一度は知らせない。
  run savedWhilePendingTest = init.then(submit("")).then(pick("")).then(accept).then(mark("")).then(save("")).expect(state.marked)
    .then(pick("")).fail()
  // 一度目のメールが受け付けられた後、送った日時を書く前に、否認され、直される。送った日時は書かず、もう一度送る。
  run savedWhileSendingTest = init.then(submit("")).then(pick("")).then(accept).then(deny).then(save("")).then(mark(""))
    .expect(not(state.marked)).then(pick("")).then(accept).then(mark("")).expect(state.marked and sent)
}
