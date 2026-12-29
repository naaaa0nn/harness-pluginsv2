// 二つの画面が同じ操作を同時に送っても、応答を失って送り直しても、効くのは一度だけで、本当の結果を答えるか。
// 振込の記録のほかに、同じ手順を通る操作を、種類を替えて調べる。
//
//   onlyOne       一つしか残せない記録は、一つまでである
//   onceEach      一つの要求IDが変更するのは、一度までである
//   sameTold      送った内容がもう成り立っていれば、別の画面にも「もう記録してある」と答える
//   otherRefused  違う内容がもう残っているか、見た後に直されていれば、断る
//   freeAccepted  妨げるものが無ければ、記録する
//   sameReply     同じ要求IDの送り直しには、初めと同じ結果を返す
//
// 立替は一件（申請では領収書が一枚、申告では年が一つ）。画面0と画面1は、要求IDを一つずつ持つ。送る内容は二通りある。
// 内容は、振込なら振り込んだ日時、申請なら払った日・額・使い道、申告なら合計と内訳、取消しなら理由、直すなら直した内容である。
// 答えるでは、1が承認、2が否認である。応答はいつでも失われうるので、送った要求は、何度でも送り直せる。
module transfer {
  // epoch は、記録が一つしか残せない範囲。申請では、前の立替が取り消されると次へ進む。答えるでは、立替が直されると次へ進む（revision）。
  type Row = { by: int, what: int, epoch: int }
  // what は、送った内容。まだ送っていなければ 0。sawNone は、送った時に、記録が無かったか。epoch は、画面が見た時の値。
  type Request = { what: int, epoch: int, sawNone: bool }
  type State = { kind: str, closed: bool, epoch: int, requests: int -> Request, rows: List[Row], results: int -> str }
  var state: State
  // ここから下は、検査のためだけに持つ。
  var told: int -> str        // 画面に初めて返した、断り以外の結果
  var drifted: bool           // 同じ要求IDに、初めと違う結果を返したことがある
  var untold: bool            // 送った内容がもう成り立っているのに、断ったことがある
  var accepted: bool          // 断るべき要求を、断らなかったことがある
  var needless: bool          // 妨げるものが無いのに、記録しなかったことがある
  pure val SCREENS = Set(0, 1)
  pure val KINDS = Set("振込", "申請", "申告", "取消し", "直す", "答える")

  action start(kind: str): bool = all {
    state' = { kind: kind, closed: false, epoch: 0, requests: SCREENS.mapBy(_ => { what: 0, epoch: 0, sawNone: false }), rows: [], results: SCREENS.mapBy(_ => "無い") },
    told' = SCREENS.mapBy(_ => "無い"), drifted' = false, untold' = false, accepted' = false, needless' = false,
  }
  action init = { nondet kind = KINDS.oneOf() start(kind) }
  action keepChecks = all { told' = told, drifted' = drifted, untold' = untold, accepted' = accepted, needless' = needless }

  // 最後の記録が、今の範囲のものか。
  val present = state.rows.length() > 0 and state.rows[state.rows.length() - 1].epoch == state.epoch
  def holds(what: int): bool = present and state.rows[state.rows.length() - 1].what == what

  action send(id: int, what: int): bool = all {
    state.requests.get(id).what == 0,
    state' = { ...state, requests: state.requests.set(id, { what: what, epoch: state.epoch, sawNone: not(present) }) }, keepChecks,
  }
  // ほかの操作が、間に入る。
  action between = all {
    if (state.kind == "申請") present                                        // 立替が取り消され、同じ領収書で新しく申請できるようになる
    else if (state.kind == "答える") not(holds(1)) and state.epoch < 2       // 従業員が直し、もう一度答えを待つ。承認された立替は直せない
    else state.kind != "取消し" and not(state.closed),                       // 振込と申告では立替が取り消され、直すでは立替が承認される
    state' = if (state.kind == "申請" or state.kind == "答える") { ...state, epoch: state.epoch + 1 } else { ...state, closed: true },
    keepChecks,
  }

  // 対象の行をロックするか、一意制約で待ってから読み直し、答えを決めて、記録と操作の結果を一つのトランザクションでコミットする。
  // off に渡した名前の決まりだけを、外す。
  action commit(off: str, id: int): bool = {
    val request = state.requests.get(id)
    val before = state.results.get(id)
    val stale = state.kind == "答える" and request.epoch != state.epoch
    val fixed = state.kind == "直す" and state.closed
    val none = if (off == "asRead") request.sawNone else if (off == "countCancelled") state.rows == [] else not(present)
    val same = if (off == "countCancelled") state.rows.length() > 0 and state.rows[state.rows.length() - 1].what == request.what else holds(request.what)
    val reply =
      if (before != "無い" and off != "noResult") before
      else if (stale and off != "ignoreRevision") "断った"
      else if (off == "refuseCancelled" and state.closed) "断った"
      else if (none and not(fixed)) "記録した"
      else if ((same or (off == "anyContent" and present)) and off != "refuseSame") "もう記録してある"
      else if (state.kind == "直す" and not(fixed)) "記録した"
      else "断った"
    val added = reply == "記録した" and (before == "無い" or off == "noResult")
    val first = told.get(id) == "無い"
    val again = holds(request.what) and not(stale)
    val blocked = stale or (fixed and not(again)) or (state.kind != "直す" and present and not(again))
    all {
      request.what != 0,
      state' = { ...state,
        rows: if (added) state.rows.append({ by: id, what: request.what, epoch: state.epoch }) else state.rows,
        // 断ったときは、結果を残さない。送り直しは、その時の事実で確かめ直す。
        results: if (reply == "断った") state.results else state.results.set(id, reply) },
      told' = if (first and reply != "断った") told.set(id, reply) else told,
      drifted' = (drifted or (not(first) and told.get(id) != reply)),
      untold' = (untold or (again and reply == "断った")),
      accepted' = (accepted or (first and blocked and reply != "断った")),
      needless' = (needless or (first and not(blocked) and not(again) and reply != "記録した")),
    }
  }
  action idle = all { state' = state, keepChecks }
  action plan(off: str): bool = {
    nondet id = SCREENS.oneOf()
    nondet what = Set(1, 2).oneOf()
    any { send(id, what), commit(off, id), between, idle }
  }
  // 今の決まり：どれも外さない。
  action step = plan("")

  def pairs(ok: (Row, Row) => bool): bool = state.rows.indices().forall(i => state.rows.indices().forall(j => i == j or ok(state.rows[i], state.rows[j])))
  val onlyOne = state.kind == "直す" or pairs((a, b) => a.epoch != b.epoch)
  val onceEach = pairs((a, b) => a.by != b.by)
  val sameTold = not(untold)
  val otherRefused = not(accepted)
  val freeAccepted = not(needless)
  val sameReply = not(drifted)

  // 一つの画面から振込を記録する。
  run ordinaryTest = start("振込").then(send(0, 1)).then(commit("", 0))
    .expect(state.rows.length() == 1 and told.get(0) == "記録した")
  // 二つの画面が、どちらも記録は無いと読み、同じ日時の振込を送る。二つ目には、もう記録してあると答える。
  run overlapTest = start("振込").then(send(0, 1)).then(send(1, 1)).expect(SCREENS.forall(id => state.requests.get(id).sawNone))
    .then(commit("", 0)).then(commit("", 1))
    .expect(state.rows.length() == 1 and told.get(1) == "もう記録してある")
  // 二つ目が、別の日時の振込を送る。断り、前の記録を残す。
  run otherTimeTest = start("振込").then(send(0, 1)).then(send(1, 2)).then(commit("", 0)).then(commit("", 1))
    .expect(state.rows.length() == 1 and told.get(1) == "無い")
  // 応答を失い、取り消された後で、両方の画面が送り直す。答えは変わらない。
  run againAfterCancelTest = start("振込").then(send(0, 1)).then(send(1, 1)).then(commit("", 0)).then(between).then(commit("", 0)).then(commit("", 1))
    .expect(told == Map(0 -> "記録した", 1 -> "もう記録してある") and onlyOne and sameTold and sameReply)
  // 同じ領収書を、二つの画面から同時に申請する。内容が同じなら、もう申請してあると答え、違えば断る。
  run sameReceiptTest = start("申請").then(send(0, 1)).then(send(1, 1)).then(commit("", 0)).then(commit("", 1))
    .expect(state.rows.length() == 1 and told.get(1) == "もう記録してある")
  run otherClaimTest = start("申請").then(send(0, 1)).then(send(1, 2)).then(commit("", 0)).then(commit("", 1))
    .expect(state.rows.length() == 1 and told.get(1) == "無い")
  // 取り消された後に、応答を失った申請を送り直す。二件目の立替はできない。別の要求なら、新しく申請できる。
  run claimAgainTest = start("申請").then(send(0, 1)).then(commit("", 0)).then(between).then(commit("", 0)).expect(state.rows.length() == 1)
    .then(send(1, 1)).then(commit("", 1)).expect(state.rows.length() == 2 and told.get(1) == "記録した")
  // 同じ年の申告を、二つの画面から同時に記録する。
  run sameFilingTest = start("申告").then(send(0, 1)).then(send(1, 1)).then(commit("", 0)).then(commit("", 1))
    .expect(state.rows.length() == 1 and told.get(1) == "もう記録してある")
  // 同じ理由の取消しが、二つの画面から届く。
  run sameCancelTest = start("取消し").then(send(0, 1)).then(send(1, 1)).then(commit("", 0)).then(commit("", 1))
    .expect(state.rows.length() == 1 and told.get(1) == "もう記録してある")
  // 直した後に、別の画面でもう一度直し、初めの要求を送り直す。内容は、前に戻らない。
  run saveAgainTest = start("直す").then(send(0, 1)).then(commit("", 0)).then(send(1, 2)).then(commit("", 1)).then(commit("", 0))
    .expect(holds(2) and told.get(0) == "記録した")
  // 否認した後に直され、応答を失った否認を送り直す。初めと同じ結果を返し、直された立替は答えを待ったままである。
  run denyAgainTest = start("答える").then(send(0, 2)).then(commit("", 0)).then(between).then(commit("", 0))
    .expect(not(present) and told.get(0) == "記録した" and sameReply)
  // 見た後に直された立替への承認を断る。
  run approveAfterSaveTest = start("答える").then(send(0, 1)).then(between).then(commit("", 0)).expect(state.rows == [])
}
