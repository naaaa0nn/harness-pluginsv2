// 記録が届くことと、その日を締めることが重なっても、届いた記録がどれも一度だけ数えられるか。
// 数は、届いた記録の件数と、発行した回数から求める。どの入場が使い終えた分かは決めない。
// 決まり：入場の集計の業務知識の「入口の記録を受ける」「その日を締める」「使い終えた回数と、超えた件数」「遷移制約」と、永続化の「操作が重なったとき」。
//   usedWithinIssued       使い終えた回数が、発行した回数を超えない
//   oneRowEach             同じ入口の同じ番号の記録は、一件だけである
//   nothingLost            受け取ったと返した記録は、すべて残っている
//   allCounted             使い終えた回数と超えた件数を足すと、残っている記録の件数になる
//   closesCompleteOrLate   締めた時には、記録がそろっていたか、期限を過ぎていた
//   incompleteTold         記録がそろわずに締めた日は、そろわなかった日だと残っている
//   answerNeverShrinks     締めた後に答えた数は、減らない
// どの処理も、判定に使う事実を読む一歩と、確定する一歩に分けた。同じ記録は、何度でも届く。重なる受け取りと締める処理は、二つずつまでである。
module arrival_and_closing {
  type Arrival = { entry: int, stored: bool }
  type Closing = { busy: bool, complete: bool }
  pure val ENTRIES: Set[int] = Set(1, 2, 3)
  pure val PAIR: Set[int] = Set(1, 2)
  pure val NO_ARRIVAL: Arrival = { entry: 0, stored: false }
  pure val NO_CLOSING: Closing = { busy: false, complete: false }

  var issued: int                    // 発行した回数
  var late: bool                     // 期限を過ぎた
  var rows: int -> int               // 記録ごとの、残っている行の数
  var received: Set[int]             // 端末に「受け取った」と返した記録
  var closed: bool                   // その日を締めた
  var complete: bool                 // そろって締めたと残した
  var atClose: { stored: Set[int], late: bool }   // 締めた時の本当の姿（検査のためだけに持つ）
  var answered: int                  // 締めた後に答えた、使い終えた回数と超えた件数の合計の、いちばん大きい値（検査のためだけに持つ）
  var arrivals: int -> Arrival       // 読み終えて、まだ確定していない、記録の受け取り
  var closings: int -> Closing       // 読み終えて、まだ確定していない、締める処理
  var plan: str                      // 変えた決まり。初めに一つ選び、変えない

  def stored: Set[int] = ENTRIES.filter(e => rows.get(e) > 0)
  def count: int = ENTRIES.fold(0, (n, e) => n + rows.get(e))
  // 使い終えた回数と、超えた件数。値としては残さず、記録から求める。
  def used: int = if (plan == "countAll") count else if (count < issued) count else issued
  def excess: int = if (plan == "dropExcess") 0 else count - used

  action init = { nondet n = Set(1, 2).oneOf() nondet p = PLANS.oneOf() initWith(n, p) }
  action initWith(n: int, p: str): bool = all {
    issued' = n, late' = false, rows' = ENTRIES.mapBy(e => 0), received' = Set(), closed' = false, complete' = false, atClose' = { stored: Set(), late: false }, answered' = 0,
    arrivals' = PAIR.mapBy(p_ => NO_ARRIVAL), closings' = PAIR.mapBy(p_ => NO_CLOSING), plan' = p,
  }
  action keepDay = all { issued' = issued, late' = late, closed' = closed, complete' = complete, atClose' = atClose, plan' = plan }

  // 受け取りの、読む一歩。
  action readArrival(p: int, e: int): bool = all {
    arrivals.get(p) == NO_ARRIVAL, arrivals' = arrivals.set(p, { entry: e, stored: rows.get(e) > 0 }),
    rows' = rows, received' = received, closings' = closings, keepDay, answered' = answered,
  }
  // 受け取りの、確定する一歩。同じ番号の有無を、確定の時点で確かめる。残りが無くても、締めた後でも足す。
  action commitArrival(p: int): bool = {
    val e = arrivals.get(p).entry
    val known = if (plan == "storeAsRead") arrivals.get(p).stored else rows.get(e) > 0
    val refused = (plan == "refuseLate" and closed) or (plan == "refuseBeyond" and count >= issued)
    all {
      arrivals.get(p) != NO_ARRIVAL, arrivals' = arrivals.set(p, NO_ARRIVAL), closings' = closings, keepDay, answered' = answered,
      rows' = if (known or refused) rows else rows.setBy(e, n => n + 1), received' = received.union(Set(e)),
    }
  }
  // 締める処理の、読む一歩と、確定する一歩。期限の前で記録がそろっていなければ、締めない。もう締めていれば、何も変えない。
  action readClosing(p: int): bool = all {
    not(closed), not(closings.get(p).busy), closings' = closings.set(p, { busy: true, complete: stored == ENTRIES }),
    rows' = rows, received' = received, arrivals' = arrivals, keepDay, answered' = answered,
  }
  action commitClosing(p: int): bool = all {
    closings.get(p).busy, closings' = closings.set(p, NO_CLOSING), rows' = rows, received' = received, arrivals' = arrivals, answered' = answered,
    if (closed or (stored != ENTRIES and not(late) and plan != "closeEarly")) keepDay
    else all {
      closed' = true, complete' = (if (plan == "notTold") true else if (plan == "completeAsRead") closings.get(p).complete else stored == ENTRIES),
      atClose' = { stored: stored, late: late }, issued' = issued, late' = late, plan' = plan,
    },
  }
  // 締めた後に、数を尋ねられて答える。
  action answer = all {
    closed, answered < used + excess, answered' = used + excess, rows' = rows, received' = received, arrivals' = arrivals, closings' = closings, keepDay,
  }
  // 締め直す時に、締めた後の記録を捨てる。
  action closeAgain = all {
    plan == "closeAgain", closed, rows' = ENTRIES.mapBy(e => if (atClose.stored.contains(e)) rows.get(e) else 0), received' = received, arrivals' = arrivals, closings' = closings, keepDay, answered' = answered,
  }
  action passDeadline = all {
    not(late), late' = true, issued' = issued, closed' = closed, complete' = complete, atClose' = atClose, plan' = plan,
    rows' = rows, received' = received, arrivals' = arrivals, closings' = closings, answered' = answered,
  }
  action step = {
    nondet p = PAIR.oneOf()
    nondet e = ENTRIES.oneOf()
    any { readArrival(p, e), commitArrival(p), readClosing(p), commitClosing(p), answer, passDeadline, closeAgain }
  }

  val usedWithinIssued = used <= issued
  val oneRowEach = ENTRIES.forall(e => rows.get(e) <= 1)
  val nothingLost = received.subseteq(stored)
  val allCounted = used + excess == count
  val closesCompleteOrLate = closed implies atClose.stored == ENTRIES or atClose.late
  val incompleteTold = closed implies complete == (atClose.stored == ENTRIES)
  val answerNeverShrinks = answered <= used + excess

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "countAll", "dropExcess", "storeAsRead", "refuseLate", "refuseBeyond", "closeEarly", "notTold", "completeAsRead", "closeAgain")
  action stepAsAgreed = all { plan == "asAgreed", step }             // 決まりを変えない。どの性質も通る
  action stepCountAll = all { plan == "countAll", step }             // 届いた入場を、すべて使い終えたとする
  action stepDropExcess = all { plan == "dropExcess", step }         // 超えた件数を答えない
  action stepStoreAsRead = all { plan == "storeAsRead", step }       // 同じ番号が無いことを、読んだ時の答えで決める
  action stepRefuseLate = all { plan == "refuseLate", step }         // 締めた後に見つかった記録を足さない
  action stepRefuseBeyond = all { plan == "refuseBeyond", step }     // 発行した回数を超える記録を足さない
  action stepCloseEarly = all { plan == "closeEarly", step }         // 期限の前に、記録がそろわないまま締める
  action stepNotTold = all { plan == "notTold", step }               // 記録がそろわなかったことを残さない
  action stepCompleteAsRead = all { plan == "completeAsRead", step } // そろったかを、読んだ時の答えで残す
  action stepCloseAgain = all { plan == "closeAgain", step }         // 締め直して、後から届いた記録を外す
}
