// 客への答えと、農園の箱が食い違わないか（直す前）。各業務領域の決まりだけを並べ、業務連携の取り決めがまだ無い。
// 状態と捨てたものは「取りやめと出荷.qnt」と同じである。
//
//   quint run "取りやめと出荷_直す前.qnt" --step=stepCancelAlone --invariant=noContradiction
//     → 違反。注文の側だけで取りやめたと決めると、出ていた箱が、取りやめた客に届く。
//   quint run "取りやめと出荷_直す前.qnt" --step=stepSilentWithdrawal --invariant=everyEndingCounted
//     → 違反。手配の側が辞退を自分の中だけで終えると、客への約束が黙って残る。
//   quint run "取りやめと出荷_直す前.qnt" --step=stepSilentWithdrawal --invariant=noContradiction
//     → 違反なし。答えと箱の食い違いだけを見ていると、黙って残る約束に気づけない。
module seamBefore {
  pure val FINAL: Set[str] = Set("shipped", "undeliverable", "cancelled")

  var order: str
  var sourcing: str
  var toOrder: Set[str]
  var toSourcing: Set[str]

  action init = all { order' = "waiting", sourcing' = "searching", toOrder' = Set(), toSourcing' = Set() }

  // 手配の側：終わるときに知らせるかどうかを、tells で切り替える。
  action farmAccepts = all {
    sourcing == "searching", sourcing' = "ready", toOrder' = toOrder.union(Set("ready")), order' = order, toSourcing' = toSourcing,
  }
  action farmShips = all {
    sourcing == "ready", sourcing' = "shipped", toOrder' = toOrder.union(Set("shipped")), order' = order, toSourcing' = toSourcing,
  }
  action cannotSource(tells: bool): bool = all {
    sourcing == "searching" or sourcing == "ready",
    sourcing' = "none", toOrder' = if (tells) toOrder.union(Set("none")) else toOrder, order' = order, toSourcing' = toSourcing,
  }
  action receiveStop = all {
    toSourcing.contains("stop"), toSourcing' = Set(), toOrder' = toOrder, order' = order,
    sourcing' = if (sourcing == "searching" or sourcing == "ready") "stopped" else sourcing,
  }

  // 注文の側：最後の答えは変えない。
  pure def answerAfter(now: str, notice: str): str =
    if (FINAL.contains(now)) now
    else if (notice == "ready") "promised" else if (notice == "shipped") "shipped" else "undeliverable"
  action receive = all {
    toOrder != Set(),
    nondet n = toOrder.oneOf()
    all { order' = answerAfter(order, n), toOrder' = toOrder.exclude(Set(n)), sourcing' = sourcing, toSourcing' = toSourcing },
  }
  // 客の求めを受けたその場で、取りやめたと決める。
  action cancelAlone = all {
    not(FINAL.contains(order)), order' = "cancelled", toSourcing' = toSourcing.union(Set("stop")),
    toOrder' = toOrder, sourcing' = sourcing,
  }

  action step = stepCancelAlone
  action stepCancelAlone = any { farmAccepts, farmShips, cannotSource(true), receiveStop, receive, cancelAlone }
  action stepSilentWithdrawal = any { farmAccepts, farmShips, cannotSource(false), receive }

  // もう出た箱だけを、食い違いとみる。まだ出ていない箱も止まると決まっていないが、ここでは問わない。
  val noContradiction = and {
    Set("undeliverable", "cancelled").contains(order) implies sourcing != "shipped",
    order == "shipped" implies sourcing == "shipped",
  }
  pure val ENDED: Set[str] = Set("shipped", "none", "stopped")
  // 注文は一件なので、件数の等しさは、左右のどちらかだけが成り立つことが無い、と書ける。
  val everyEndingCounted = ENDED.contains(sourcing) == (FINAL.contains(order) or toOrder.intersect(ENDED) != Set())
}
