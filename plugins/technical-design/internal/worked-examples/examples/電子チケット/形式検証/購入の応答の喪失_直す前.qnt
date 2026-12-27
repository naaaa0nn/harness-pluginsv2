// 設計の参照先 [購入の判定](../機能/購入.md#どう作るか)。
// 購入の応答の喪失.qnt の手順を、一つずつ変える。w が、変えた手順の名前である。asAgreed は、今の設計と同じに動く。
// 状態と性質の意味は、購入の応答の喪失.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module lost_purchase_answer_before {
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
  // 確定する一歩。
  action commit(w: str, k: int, answered: bool): bool = {
    val b = works.get(k).who
    val before = if (w == "keyAsRead") works.get(k).seen else if (w == "noKey") "" else kept.get(b)
    val room = if (w == "roomAsRead") works.get(k).room else sold < capacity
    val sell = before == "" and room
    val answer = if (before != "") before else if (sell) "sold" else "refused"
    all {
      works.get(k) != IDLE, works' = works.set(k, IDLE), sales' = if (sell) sales.setBy(b, n => n + 1) else sales,
      kept' = if (w == "refusalNotKept" and answer == "refused") kept else kept.set(b, answer),
      told' = if (answered and told.get(b) == "") told.set(b, answer) else told, capacity' = capacity, sent' = sent,
    }
  }
  // 処理が、確定する前に止まる。
  action stop(w: int): bool = all { works.get(w) != IDLE, works' = works.set(w, IDLE), capacity' = capacity, sales' = sales, kept' = kept, sent' = sent, told' = told }
  // 定員を増やす。
  action raise = all { capacity == 1, capacity' = 2, sales' = sales, kept' = kept, sent' = sent, works' = works, told' = told }
  action stutter = all { capacity' = capacity, sales' = sales, kept' = kept, sent' = sent, works' = works, told' = told }
  // 購入と、冪等キーに残す答えを、別々に確定する。間で止まると、購入だけが残る。
  action sellOnly(w: str, k: int): bool = {
    val b = works.get(k).who
    all { w == "keptLater", works.get(k) != IDLE, kept.get(b) == "", sold < capacity, sales' = sales.setBy(b, n => n + 1), works' = works.set(k, IDLE), kept' = kept, told' = told, capacity' = capacity, sent' = sent }
  }
  action plan(w: str): bool = {
    nondet b = BUYERS.oneOf()
    nondet k = WORKERS.oneOf()
    any { send(b), receive(k, b), commit(w, k, true), commit(w, k, false), sellOnly(w, k), stop(k), raise, stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 手順を変えない。どの性質も通る
  action stepRoomAsRead = plan("roomAsRead")          // 残りを、確定する時に読み直さない
  action stepNoKey = plan("noKey")                    // 冪等キーを見ずに、届くたびに新しい購入とする
  action stepKeyAsRead = plan("keyAsRead")            // 冪等キーに残した答えを、確定する時に読み直さない
  action stepKeptLater = plan("keptLater")            // 購入と、冪等キーに残す答えを、別々に確定する
  action stepRefusalNotKept = plan("refusalNotKept")  // 買えないと答えたことは残さず、売れた時の答えだけを残す

  val neverOversold = sold <= capacity
  val oneSalePerRequest = BUYERS.forall(b => sales.get(b) <= 1)
  val answerIsTrue = BUYERS.forall(b => (told.get(b) == "sold" implies sales.get(b) == 1) and (told.get(b) == "refused" implies sales.get(b) == 0))
}
