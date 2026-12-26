// 客への答えと、農園の箱が食い違わず、どの注文にもいつか最後の答えが出るか（直した後）。
//
// 確かめる決まり（取りやめと辞退の業務連携「業務領域間で満たす不変条件」）と、性質の名前：
//   許さない状態の組み合わせの一つめと二つめ          noContradiction、noBoxLater
//   許さない状態の組み合わせの三つめと、保存の二つめの式   everyEndingCounted
//   収束                                              settles
// 保存の一つめの式（受けた注文 ＝ 終わった ＋ 続いている）は、手配の状態が一つの値なので、いつも成り立つ。調べない。
//
// 捨てたもの：どの農園か、返事の期限、品と数、日付。
// 辞退は2回までとした。調べる回数の上限であり、業務の上限ではない。
// 箱が出たことと、手配の側がそれを知ることは、別の一歩にした。農園に箱が出たかを確かめることと、止めたか用意できないと
// 決めることは、一歩にまとめた。間に箱が出る場合は、農園の手配の形式検証で調べる。
//
// 注文の側と手配の側は、互いの変数を読まない。知らせ（toOrder、toSourcing）だけでつながる。
// 知らせは集合なので、どの順にも、もう一度でも届く。
//
//   quint verify "取りやめと出荷.qnt" --backend=tlc --invariants noContradiction noBoxLater everyEndingCounted → 違反なし
//   quint verify "取りやめと出荷.qnt" --backend=tlc --temporal settles                   → 違反なし
//   quint verify "取りやめと出荷.qnt" --backend=tlc --temporal settlesWithoutArrival     → 違反。注文の側へ知らせが届かず、客が待ち続ける
//   quint verify "取りやめと出荷.qnt" --backend=tlc --temporal settlesWithoutDeadline    → 違反。手配が終わらず、客が待ち続ける
//   quint test "取りやめと出荷.qnt"                                                     → 前件に届く例
module order_seam {
  pure val FINAL: Set[str] = Set("shipped", "undeliverable", "cancelled")
  pure val ENDED: Set[str] = Set("shipped", "none", "stopped")
  pure val LAST_WITHDRAWAL: int = 2

  // 注文の側
  var order: str              // "waiting"、"promised"、"checking"、または FINAL
  // 手配の側
  var sourcing: str           // "searching"、"ready"、または ENDED
  var withdrawals: int
  // 農園
  var boxOut: bool            // 箱を運送会社に渡した。手配の側は、伝えられるか、確かめるまで知らない
  // 届く途中
  var toOrder: Set[str]       // "ready"、"shipped"、"none"、"stopped"
  var toSourcing: Set[str]    // "stop"

  action init = all {
    order' = "waiting", sourcing' = "searching", withdrawals' = 0, boxOut' = false, toOrder' = Set(), toSourcing' = Set(),
  }
  action keepOrder = all { order' = order, toSourcing' = toSourcing }
  action keepSourcing = all { sourcing' = sourcing, withdrawals' = withdrawals, boxOut' = boxOut }
  val going = sourcing == "searching" or sourcing == "ready"
  // 手配の状態を変え、告げるときは注文の側へ知らせを出す。
  action becomes(value: str, tells: bool): bool = all {
    sourcing' = value, toOrder' = if (tells) toOrder.union(Set(value)) else toOrder, withdrawals' = withdrawals, boxOut' = boxOut,
  }

  // 農園
  action farmShips = all {
    sourcing == "ready", not(boxOut), boxOut' = true, sourcing' = sourcing, withdrawals' = withdrawals, toOrder' = toOrder, keepOrder,
  }
  // 手配の側
  action farmAccepts = all { sourcing == "searching", becomes("ready", true), keepOrder }
  // 農園が辞退できるのは、箱を出す前だけである。代わりを探している間は、注文の側に知らせない。
  action farmWithdraws = all {
    sourcing == "ready", not(boxOut), withdrawals < LAST_WITHDRAWAL,
    sourcing' = "searching", withdrawals' = withdrawals + 1, boxOut' = boxOut, toOrder' = toOrder, keepOrder,
  }
  action farmTellsShipped = all { sourcing == "ready", boxOut, becomes("shipped", true), keepOrder }
  // 頼む農園が尽きるか、前日の正午になる。箱が出ていないと、運送会社の集荷の控えで確かめる。
  action cannotSource = all { going, becomes(if (boxOut) "shipped" else "none", true), keepOrder }
  // 取りやめの求めを受け、箱が出たかを農園に確かめる。終わっていれば、決まった結果をもう一度知らせる。
  action receiveStop(again: bool): bool = all {
    toSourcing.contains("stop"), toSourcing' = if (again) toSourcing else Set(), order' = order,
    becomes(if (not(going)) sourcing else if (boxOut) "shipped" else "stopped", true),
  }

  // 注文の側
  pure def answerAfter(now: str, notice: str): str =
    if (FINAL.contains(now)) now
    else if (notice == "shipped") "shipped"
    else if (notice == "ready") (if (now == "waiting") "promised" else now)
    else if (now == "checking") "cancelled"
    else "undeliverable"
  action receiveNotice(notice: str, again: bool): bool = all {
    toOrder.contains(notice), order' = answerAfter(order, notice), toSourcing' = toSourcing,
    toOrder' = if (again) toOrder else toOrder.exclude(Set(notice)), keepSourcing,
  }
  action receive = all { toOrder != Set(), nondet n = toOrder.oneOf() receiveNotice(n, false) }
  action receiveAgain = all { toOrder != Set(), nondet n = toOrder.oneOf() receiveNotice(n, true) }
  action askCancel = all {
    order == "waiting" or order == "promised",
    order' = "checking", toSourcing' = toSourcing.union(Set("stop")), toOrder' = toOrder, keepSourcing,
  }
  action stutter = all { order' = order, toOrder' = toOrder, toSourcing' = toSourcing, keepSourcing }

  action step = any {
    farmAccepts, farmWithdraws, farmShips, farmTellsShipped, cannotSource, receiveStop(false), receiveStop(true),
    receive, receiveAgain, askCancel, stutter,
  }

  // 安全性。一行目と二行目は、「許さない状態の組み合わせ」の一つめと二つめである。
  val noContradiction = and {
    (order == "undeliverable" or order == "cancelled") implies not(boxOut),
    order == "shipped" implies boxOut,
  }
  // 届かないと答えた注文の手配は、もう箱を出さない状態で終わっている。
  val noBoxLater = (order == "undeliverable" or order == "cancelled") implies (sourcing == "none" or sourcing == "stopped")
  // 保存。注文は一件なので、件数の等しさは、左右のどちらかだけが成り立つことが無い、と書ける。
  val everyEndingCounted = ENDED.contains(sourcing) == (FINAL.contains(order) or toOrder.intersect(ENDED) != Set())

  // 収束。前提は二つである。
  //   前提1 注文の側へ届く途中の知らせは、いつか届く。前日の17時の確かめが支える。
  //   前提2 手配は、いつか終わる。前日の正午の決まりが支える。
  // 取りやめの求めが手配の側へいつか届くことは、前提に要らない。届かなくても、手配は正午までに終わる。
  val answered = FINAL.contains(order)
  temporal noticesArrive = weakFair(receive, (order, toOrder))
  temporal sourcingEnds = weakFair(cannotSource, (sourcing, toOrder))
  temporal settles = (noticesArrive and sourcingEnds) implies eventually(always(answered))
  temporal settlesWithoutArrival = sourcingEnds implies eventually(always(answered))
  temporal settlesWithoutDeadline = noticesArrive implies eventually(always(answered))

  // 前件に届く例
  action promised = farmAccepts.then(receiveNotice("ready", false))
  // 農園が引き受け、箱を出し、客に発送したと答える。
  run shippedTest =
    init.then(promised).then(farmShips).then(farmTellsShipped).then(receiveNotice("shipped", false)).expect(order == "shipped" and boxOut)
  // BDD-ORDER-AND-SOURCING-001：箱が出る前に取りやめる。
  run cancelBeforeShippedTest =
    init.then(promised).then(askCancel).then(receiveStop(false)).then(receiveNotice("stopped", false)).expect(order == "cancelled" and not(boxOut))
  // BDD-ORDER-AND-SOURCING-002：箱が出たが、まだ手配の側に伝わっていない時に、取りやめの求めが届く。
  run cancelAfterShippedTest =
    init.then(promised).then(farmShips).then(askCancel).then(receiveStop(false)).then(receiveNotice("shipped", false))
      .expect(order == "shipped" and sourcing == "shipped")
  // BDD-ORDER-AND-SOURCING-003：約束した後に農園が辞退し、代わりが無い。途中では、手配が終わり、知らせだけが届く途中にある。
  run promiseIsBrokenTest =
    init.then(promised).then(farmWithdraws).then(cannotSource)
      .expect(sourcing == "none" and order == "promised" and toOrder == Set("none"))
      .then(receiveNotice("none", false)).expect(order == "undeliverable")
  // 取りやめの求めが届く前に、用意できないと決まる。
  run cancelMeetsNoneTest =
    init.then(promised).then(askCancel).then(cannotSource).then(receiveNotice("none", false)).expect(order == "cancelled")
}
