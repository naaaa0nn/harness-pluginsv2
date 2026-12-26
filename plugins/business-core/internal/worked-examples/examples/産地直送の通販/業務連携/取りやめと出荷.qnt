// 客への答えと、農園の箱が食い違わないか（直した後）。
// 確かめる決まり：取りやめと辞退の業務連携の「またいで満たす不変条件」。
//
// 捨てたもの：どの農園か、返事の期限、品と数、日付。手配の側は、箱が出るかどうかの状態だけを持つ。
// 辞退は2回までとした。調べる回数の上限であり、業務の上限ではない。
//
// 注文の側と手配の側は、互いの変数を読まない。知らせ（toOrder、toSourcing）だけでつながる。
// 知らせは集合なので、どの順にも、もう一度でも届く。
//
//   安全性 noContradiction 届かないと答えた品が出ない。出たと答えた品が、出ていないままにならない
//   保存   everyEndingCounted 手配が終わった注文 ＝ 最後の答えを伝えた注文 ＋ 知らせが届く途中の注文
//   収束   settles         注文が、いつか最後の答えに着き、そのまま変わらない
//
//   quint verify "取りやめと出荷.qnt" --backend=tlc --invariants noContradiction everyEndingCounted → 違反なし
//   quint verify "取りやめと出荷.qnt" --backend=tlc --temporal settles                          → 違反なし
//   quint verify "取りやめと出荷.qnt" --backend=tlc --temporal settlesWithoutArrival            → 違反。知らせが届かず、客が待ち続ける
//   quint test "取りやめと出荷.qnt"                                                            → 前件に届く例
module order_seam {
  pure val FINAL: Set[str] = Set("shipped", "undeliverable", "cancelled")
  pure val LAST_WITHDRAWAL: int = 2

  // 注文の側
  var order: str              // "waiting"、"promised"、"checking"、または FINAL
  // 手配の側
  var sourcing: str           // "searching"、"ready"、"shipped"、"none"、"stopped"
  var withdrawals: int
  // 届く途中
  var toOrder: Set[str]       // "ready"、"shipped"、"none"、"stopped"
  var toSourcing: Set[str]    // "stop"

  action init = all { order' = "waiting", sourcing' = "searching", withdrawals' = 0, toOrder' = Set(), toSourcing' = Set() }
  action keepOrder = all { order' = order, toSourcing' = toSourcing }
  action keepSourcing = all { sourcing' = sourcing, withdrawals' = withdrawals }

  // 手配の側
  action farmAccepts = all {
    sourcing == "searching", sourcing' = "ready", withdrawals' = withdrawals,
    toOrder' = toOrder.union(Set("ready")), keepOrder,
  }
  // 代わりを探している間は、注文の側に知らせない。
  action farmWithdraws = all {
    sourcing == "ready", withdrawals < LAST_WITHDRAWAL,
    sourcing' = "searching", withdrawals' = withdrawals + 1, toOrder' = toOrder, keepOrder,
  }
  // 頼む農園が尽きるか、前日の正午に箱が出ていない。
  action cannotSource = all {
    sourcing == "searching" or sourcing == "ready",
    sourcing' = "none", withdrawals' = withdrawals, toOrder' = toOrder.union(Set("none")), keepOrder,
  }
  action farmShips = all {
    sourcing == "ready", sourcing' = "shipped", withdrawals' = withdrawals,
    toOrder' = toOrder.union(Set("shipped")), keepOrder,
  }
  // 取りやめの求めを受ける。終わっていれば、決まった結果をもう一度知らせる。
  action receiveStop = all {
    toSourcing.contains("stop"), toSourcing' = Set(), order' = order, withdrawals' = withdrawals,
    sourcing' = if (sourcing == "searching" or sourcing == "ready") "stopped" else sourcing,
    toOrder' = toOrder.union(Set(if (sourcing == "searching" or sourcing == "ready") "stopped" else sourcing)),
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

  action step = any { farmAccepts, farmWithdraws, cannotSource, farmShips, receiveStop, receive, receiveAgain, askCancel, stutter }

  // 安全性
  val noContradiction = and {
    Set("undeliverable", "cancelled").contains(order) implies Set("none", "stopped").contains(sourcing),
    order == "shipped" implies sourcing == "shipped",
  }
  // 保存
  pure val ENDED: Set[str] = Set("shipped", "none", "stopped")
  // 注文は一件なので、件数の等しさは、左右のどちらかだけが成り立つことが無い、と書ける。
  val everyEndingCounted = ENDED.contains(sourcing) == (FINAL.contains(order) or toOrder.intersect(ENDED) != Set())

  // 収束。前提は二つである。
  //   前提1 届く途中の知らせは、いつか届く。前日の17時の確かめが支える。
  //   前提2 手配は、いつか終わる。前日の正午の決まりが支える。
  val answered = FINAL.contains(order)
  temporal noticesArrive = and {
    weakFair(receive, (order, toOrder)),
    weakFair(receiveStop, (sourcing, toOrder, toSourcing)),
  }
  temporal sourcingEnds = weakFair(cannotSource, (sourcing, toOrder))
  temporal settles = (noticesArrive and sourcingEnds) implies eventually(always(answered))
  temporal settlesWithoutArrival = sourcingEnds implies eventually(always(answered))

  // 前件に届く例
  // 箱が出た後に、取りやめの求めが手配に届く。
  run cancelAfterShippedTest =
    init.then(farmAccepts).then(receiveNotice("ready", false)).then(farmShips).then(askCancel).then(receiveStop)
      .then(receiveNotice("shipped", false)).expect(order == "shipped" and sourcing == "shipped")
  // 約束した後に農園が辞退し、代わりが無い。
  run promiseIsBrokenTest =
    init.then(farmAccepts).then(receiveNotice("ready", false)).then(farmWithdraws).then(cannotSource)
      .then(receiveNotice("none", false)).expect(order == "undeliverable")
  // 取りやめの求めが届く前に、用意できないと決まる。
  run cancelMeetsNoneTest =
    init.then(farmAccepts).then(receiveNotice("ready", false)).then(askCancel).then(cannotSource)
      .then(receiveNotice("none", false)).expect(order == "cancelled")
}
