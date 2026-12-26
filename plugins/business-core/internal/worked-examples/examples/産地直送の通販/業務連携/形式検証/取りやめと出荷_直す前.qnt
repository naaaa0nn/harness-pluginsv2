// 客への答えと、農園の箱が食い違わないか（直す前）。
// 状態、性質と決まりの対応、捨てたものは「取りやめと出荷.qnt」と同じである。業務連携の取り決めを、一つずつ外す。
//
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepCancelAlone --invariants noContradiction
//     → 違反。注文の側だけで取りやめたと決めると、出ていた箱が、取りやめた客に届く。
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepStopWithoutCall --invariants noContradiction
//     → 違反。箱が出たかを農園に確かめずに止めると、取りやめたと答えた客に箱が届く。
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepSilentWithdrawal --invariants everyEndingCounted
//     → 違反。用意できないと決めたことを手配の側が知らせないと、客への約束が黙って残る。
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepSilentWithdrawal --invariants noContradiction
//     → 違反なし。答えと箱の食い違いだけを見ていると、黙って残る約束に気づけない。
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepSilentStop --invariants everyEndingCounted
//     → 違反。止めたことを手配の側が知らせないと、客は確かめてからの答えを待ち続ける。
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepRefuseAfterPromise --invariants everyEndingCounted
//     → 違反。約束した後の「用意できない」を注文の側が断ると、客への約束が黙って残る。
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepLatestAnswer --invariants everyEndingCounted
//     → 違反。最後の答えの後に届いた「用意できた」で、届きますと答え直す。
//   quint verify "取りやめと出荷_直す前.qnt" --backend=tlc --step=stepNoRepeat --invariants noContradiction noBoxLater everyEndingCounted
//     → 違反なし。終わった手配に求めが届いたとき、結果をもう一度知らせなくても、初めの知らせが届く途中か、届いた後である。
module seamBefore {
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
  // broken は、外した取り決めの名前である。ほかの取り決めは、そのまま置く。
  action cannotSource(broken: str): bool = all {
    going, becomes(if (boxOut) "shipped" else "none", boxOut or broken != "silentWithdrawal"), keepOrder,
  }
  action receiveStop(broken: str): bool = all {
    toSourcing.contains("stop"), toSourcing' = Set(), order' = order,
    if (not(going)) becomes(sourcing, broken != "noRepeat")
    else if (boxOut and broken != "stopWithoutCall") becomes("shipped", true)
    else becomes("stopped", broken != "silentStop"),
  }

  pure def answerAfter(now: str, notice: str, broken: str): str =
    if (FINAL.contains(now) and broken != "latestAnswer") now
    else if (notice == "shipped") "shipped"
    else if (notice == "ready") (if (now != "checking") "promised" else now)
    else if (now == "checking") "cancelled"
    else if (now == "promised" and broken == "refuseAfterPromise") now
    else "undeliverable"
  action receive(broken: str): bool = all {
    toOrder != Set(),
    nondet n = toOrder.oneOf()
    nondet again = Bool.oneOf()
    all {
      order' = answerAfter(order, n, broken), toOrder' = if (again) toOrder else toOrder.exclude(Set(n)),
      toSourcing' = toSourcing, keepSourcing,
    },
  }
  action askCancel(broken: str): bool = all {
    order == "waiting" or order == "promised",
    order' = if (broken == "cancelAlone") "cancelled" else "checking",
    toSourcing' = toSourcing.union(Set("stop")), toOrder' = toOrder, keepSourcing,
  }

  action stepWith(broken: str): bool = any {
    farmAccepts, farmWithdraws, farmShips, farmTellsShipped, cannotSource(broken), receiveStop(broken), receive(broken), askCancel(broken),
  }
  action step = stepCancelAlone
  action stepCancelAlone = stepWith("cancelAlone")
  action stepStopWithoutCall = stepWith("stopWithoutCall")
  action stepSilentWithdrawal = stepWith("silentWithdrawal")
  action stepSilentStop = stepWith("silentStop")
  action stepRefuseAfterPromise = stepWith("refuseAfterPromise")
  action stepLatestAnswer = stepWith("latestAnswer")
  action stepNoRepeat = stepWith("noRepeat")

  // 安全性。一行目と二行目は、「許さない状態の組み合わせ」の一つめと二つめである。
  val noContradiction = and {
    (order == "undeliverable" or order == "cancelled") implies not(boxOut),
    order == "shipped" implies boxOut,
  }
  // 届かないと答えた注文の手配は、もう箱を出さない状態で終わっている。
  val noBoxLater = (order == "undeliverable" or order == "cancelled") implies (sourcing == "none" or sourcing == "stopped")
  // 保存。注文は一件なので、件数の等しさは、左右のどちらかだけが成り立つことが無い、と書ける。
  val everyEndingCounted = ENDED.contains(sourcing) == (FINAL.contains(order) or toOrder.intersect(ENDED) != Set())
}
