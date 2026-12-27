// 本部のシステムと通信できない三つの入口が、同じ一つの権利で人を入れ、後で記録を合わせる。
// 決まり：オフライン入場の記録の業務連携の「業務領域間で満たす不変条件」。
//
// 写さないもの：来場者、認証手段、時刻、ほかの権利。
// 入口は互いの変数を読まない。朝に受け取った名簿の残りと、自分が入れた回数だけで決める。
//
//   everyEntryCounted     入れた回数 ＝ 使い終えた ＋ 超えた ＋ まだ届いていない
//   usedWithinIssued      使い終えた回数が、発行した回数を超えない
//   excessHasCause        超えた入場があるのは、二つ以上の入口が入れたか、窓口係が決めて入れた時だけである
//   settles               すべての入場が、いつか届いて数えられ、その日が締まる
module offline_admission {
  type Entry = (str, int)   // 入口の名前と、通し番号
  pure val GATES: Set[str] = Set("down", "up", "third")   // 川下口、川上口と、催しが増やした三つめ
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2, 3))

  var issued: int             // 発行した回数。オフライン入場の権利は一日だけに使えるので、朝の名簿の残りも、これと同じである
  // 入口の側
  var open: bool
  var admitted: str -> int    // 入口ごとに、入れた回数
  var decidedAt: Set[str]     // 先の入場は別の人だったと窓口係が決めて、残りの無い持ち主を入れた入口
  // 届く途中と、集計の側
  var onTheWay: Set[Entry]
  var arrived: List[Entry]    // 届いた記録
  var closed: bool
  var plan: str               // 変えた取り決め。初めに一つ選び、変えない

  def count: int = length(arrived)
  def used: int = if (plan == "countAll") count else if (count < issued) count else issued
  def excess: int = if (plan == "dropExcess") 0 else count - used
  def has(e: Entry): bool = arrived.foldl(false, (b, x) => b or x == e)
  def total: int = GATES.fold(0, (sum, g) => sum + admitted.get(g))

  action init = { nondet n = Set(1, 2).oneOf() nondet p = PLANS.oneOf() initWith(n, p) }
  action initWith(n: int, p: str): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0), decidedAt' = Set(), onTheWay' = Set(), arrived' = List(), closed' = false, plan' = p,
  }
  action keepGates = all { issued' = issued, open' = open, admitted' = admitted, decidedAt' = decidedAt, plan' = plan }
  action same = all { keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。残りが無い持ち主を窓口係が決めて入れるのは、全体で一件までとした。
  action admit(g: str, decided: bool): bool = all {
    open, if (decided) decidedAt == Set() and admitted.get(g) >= issued else admitted.get(g) - (if (decidedAt.contains(g)) 1 else 0) < issued,
    admitted' = admitted.setBy(g, n => n + 1), decidedAt' = if (decided) Set(g) else decidedAt,
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, arrived' = arrived, closed' = closed, plan' = plan,
  }
  action closeGates = all { open, open' = false, issued' = issued, admitted' = admitted, decidedAt' = decidedAt, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, plan' = plan }

  // 集計の側。超えた分も、締めた後に届いた分も受け取る。
  action receive(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed,
    arrived' = if (plan == "dropLate" and closed or plan == "dropBeyond" and count >= issued) arrived else arrived.append(e),
  }
  // 同じ入口の同じ番号が、もう一度届く。何も変えない。
  action receiveAgain(e: Entry): bool = all { has(e), if (plan == "againAsNew" and count < 9) all { keepGates, onTheWay' = onTheWay, closed' = closed, arrived' = arrived.append(e) } else same }
  // 閉場の後に締める。記録がそろわないまま、期限になって締めることもある。
  action settleDay = all { not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay, arrived' = arrived }

  action receiveAny = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(e) }
  action step = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    nondet decided = Set(true, false).oneOf()
    any { admit(g, decided), closeGates, receiveAny, receiveAgain(e), settleDay, same }
  }

  // 安全性。everyEntryCounted の左は入口の側が、右は集計の側と届く途中が持つ。
  val everyEntryCounted = total == used + excess + onTheWay.size()
  val usedWithinIssued = used <= issued
  val excessHasCause = excess > 0 implies GATES.filter(g => admitted.get(g) > 0).size() > 1 or decidedAt != Set()

  // 変えた取り決め。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "countAll", "dropExcess", "dropLate", "dropBeyond", "againAsNew")
  action stepAsAgreed = all { plan == "asAgreed", step }       // 取り決めを変えない。どの性質も通る
  action stepCountAll = all { plan == "countAll", step }       // 届いた入場を、すべて使い終えたとする
  action stepDropExcess = all { plan == "dropExcess", step }   // 超えた件数を答えない
  action stepDropLate = all { plan == "dropLate", step }       // 締めた後に届いた記録を捨てる
  action stepDropBeyond = all { plan == "dropBeyond", step }   // 発行した回数を超える記録を捨てる
  action stepAgainAsNew = all { plan == "againAsNew", step }   // もう一度届いた記録を、別の入場とする
}
