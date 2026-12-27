// 残り一人ぶんを二人が同時に買い、求めも返事も失われ、遅れ、二度届いても、定員を超えず、一度の求めから一件だけを売り、答えたことと違うことをしないか。
// 確かめる手順：ソフトウェアアーキテクチャの FAIL-7 と FAIL-8、RULE-3、RULE-5、REQ-1。
//
//   neverOversold      定員より多く売らない
//   oneSalePerRequest  一度の求めから成立する購入は、一件だけである
//   answerIsTrue       「売れた」と答えた求めは売れていて、「買えない」と答えた求めは、後からも売れない
//   knowsInTheEnd      いつか届くなら、買う人は、売れたか買えないかを知る
//
// 本部の処理は、冪等キーと残りを読む一歩と、確定する一歩に分けた。間に、別の処理が確定できる。
// 一つの求めが、網の中で何度でも増え、いつ届いてもよい。返事は失われる。画面は、答えが分かるまで、同じ冪等キーで送り直す。
// 残りの定員は、初め1人ぶんで、途中で1人ぶん増えることがある。買う人は二人で、一枚ずつ求める。一人の上限と、売り終える時刻は写さない。どちらも、同じ確定の一歩で確かめる。
//
//   quint verify "購入の応答の喪失.qnt" --backend=tlc --invariants neverOversold oneSalePerRequest answerIsTrue → 違反なし
//   quint verify "購入の応答の喪失.qnt" --backend=tlc --temporal knowsInTheEnd → 違反なし
//   quint test "購入の応答の喪失.qnt"
module lost_purchase_answer {
  pure val BUYERS: Set[str] = Set("甲", "乙")
  pure val WORKERS: Set[int] = Set(1, 2)
  type Work = { who: str, room: bool, seen: str }     // seen は、読んだ時に残っていた答え。無ければ ""
  pure val IDLE: Work = { who: "", room: false, seen: "" }

  var capacity: int              // 定員
  var sales: str -> int          // 求めごとの、成立した購入の件数
  var kept: str -> str           // 求めごとに本部に残した答え。sold、refused、無ければ ""
  var sent: Set[str]             // 一度でも送った求め。網の中に残り、いつでも、何度でも届く
  var works: int -> Work         // 本部の、読み終えて確定していない処理
  var told: str -> str           // 買う人が知った答え。分からない間は ""

  action init = all { capacity' = 1, sales' = BUYERS.mapBy(_ => 0), kept' = BUYERS.mapBy(_ => ""), sent' = Set(), works' = WORKERS.mapBy(_ => IDLE), told' = BUYERS.mapBy(_ => "") }
  val sold = BUYERS.fold(0, (sum, b) => sum + sales.get(b))

  // 買う人が「買う」と答えるか、答えが分からずに送り直す。
  action send(b: str): bool = all { told.get(b) == "", sent' = sent.union(Set(b)), capacity' = capacity, sales' = sales, kept' = kept, works' = works, told' = told }
  // 求めが届き、冪等キーと、いまの残りを読む。
  action receive(w: int, b: str): bool = all { works.get(w) == IDLE, sent.contains(b), works' = works.set(w, { who: b, room: sold < capacity, seen: kept.get(b) }), capacity' = capacity, sales' = sales, kept' = kept, sent' = sent, told' = told }
  // 定員の行をロックして読み直し、冪等キーに残した答えがあれば、それを返す。無ければ、売るか断るかを決め、答えも一緒に残す。
  // answered が偽なら、返事は失われる。
  action commit(w: int, answered: bool): bool = {
    val b = works.get(w).who
    val sell = kept.get(b) == "" and sold < capacity
    val answer = if (kept.get(b) != "") kept.get(b) else if (sell) "sold" else "refused"
    all {
      works.get(w) != IDLE, works' = works.set(w, IDLE), sales' = if (sell) sales.setBy(b, n => n + 1) else sales, kept' = kept.set(b, answer),
      told' = if (answered and told.get(b) == "") told.set(b, answer) else told, capacity' = capacity, sent' = sent,
    }
  }
  // 処理が、確定する前に止まる。
  action stop(w: int): bool = all { works.get(w) != IDLE, works' = works.set(w, IDLE), capacity' = capacity, sales' = sales, kept' = kept, sent' = sent, told' = told }
  // 定員を増やす。
  action raise = all { capacity == 1, capacity' = 2, sales' = sales, kept' = kept, sent' = sent, works' = works, told' = told }
  action stutter = all { capacity' = capacity, sales' = sales, kept' = kept, sent' = sent, works' = works, told' = told }
  action step = {
    nondet b = BUYERS.oneOf()
    nondet w = WORKERS.oneOf()
    any { send(b), receive(w, b), commit(w, true), commit(w, false), stop(w), raise, stutter }
  }

  val neverOversold = sold <= capacity
  val oneSalePerRequest = BUYERS.forall(b => sales.get(b) <= 1)
  val answerIsTrue = BUYERS.forall(b => (told.get(b) == "sold" implies sales.get(b) == 1) and (told.get(b) == "refused" implies sales.get(b) == 0))

  // 甲の求めが送られたら、いつか、その処理が最後まで進み、返事も届くことがあるとする。
  action goes = { nondet w = WORKERS.oneOf() all { works.get(w).who == "甲", commit(w, true) } }
  action starts = { nondet w = WORKERS.oneOf() receive(w, "甲") }
  // 始まった処理は、どれも、いつか確定するか止まる。
  action ends(w: int): bool = any { commit(w, true), commit(w, false), stop(w) }
  temporal knowsInTheEnd = (weakFair(ends(1), works) and weakFair(ends(2), works) and strongFair(starts, works) and strongFair(goes, told)) implies always(sent.contains("甲") implies eventually(told.get("甲") != ""))
  temporal knowsWithoutAnswer = (weakFair(ends(1), works) and weakFair(ends(2), works) and strongFair(starts, works)) implies always(sent.contains("甲") implies eventually(told.get("甲") != ""))

  // 正常に終わった例：甲が買い、返事が届く。
  run boughtTest = init.then(send("甲")).then(receive(1, "甲")).then(commit(1, true)).expect(told.get("甲") == "sold" and sold == 1)
  // 場面に届いた例：残り一人ぶんを、二つの処理がどちらも「ある」と読む。
  run lastOneTest = init.then(send("甲")).then(send("乙")).then(receive(1, "甲")).then(receive(2, "乙")).then(commit(1, true)).then(commit(2, true)).expect(sold == 1 and told.get("乙") == "refused")
  // 場面に届いた例：売れたが、返事が失われた。同じ冪等キーで送り直すと、売れたと分かる。
  run lostAnswerTest = init.then(send("甲")).then(receive(1, "甲")).then(commit(1, false)).then(send("甲")).then(receive(1, "甲")).then(commit(1, true)).expect(told.get("甲") == "sold" and sold == 1)
  // 場面に届いた例：同じ求めが、二つの処理に同時に届く。
  run sameTogetherTest = init.then(raise).then(send("甲")).then(receive(1, "甲")).then(receive(2, "甲")).then(commit(1, true)).then(commit(2, true)).expect(sales.get("甲") == 1)
  // 場面に届いた例：買えないと答えた後に定員が増え、同じ求めが遅れて届く。売らない。
  run lateAfterRefusalTest =
    init.then(send("甲")).then(send("乙")).then(receive(1, "甲")).then(commit(1, true)).then(receive(1, "乙")).then(commit(1, true)).then(raise).then(receive(2, "乙")).then(commit(2, true)).expect(told.get("乙") == "refused" and sold == 1)
}
