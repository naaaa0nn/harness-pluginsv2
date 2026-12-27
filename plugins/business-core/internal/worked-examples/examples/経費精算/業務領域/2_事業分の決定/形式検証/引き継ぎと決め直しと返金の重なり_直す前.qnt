// 支払いがまとまる知らせ、決め直し、返金が重なっても、分け方を取り違えず、経費を多く数えないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「引き継ぎと決め直しと返金の重なり.qnt」にある。
//
//   quint verify "引き継ぎと決め直しと返金の重なり_直す前.qnt" --backend=tlc --step=stepInheritStale --invariants inheritsLast
//     → 違反。まとまる知らせを受ける間に、取引先の負担に決め直した。前の「事業」を引き継ぎ、決め直しが消えた。
//   quint verify "引き継ぎと決め直しと返金の重なり_直す前.qnt" --backend=tlc --step=stepAnyKind --invariants inheritsLast
//     → 違反。片方が事業、片方が取引先の負担だった二件がまとまり、槙野が決めないまま、片方の分け方になった。
//   quint verify "引き継ぎと決め直しと返金の重なり_直す前.qnt" --backend=tlc --step=stepDecideStale --invariants decidedAsSeen
//     → 違反。もう無くなった支払いの分け方を決めた。
//   quint verify "引き継ぎと決め直しと返金の重なり_直す前.qnt" --backend=tlc --step=stepRefundIgnored --invariants neverTooMuchUncut
//     → 違反。決めている間に返金が届き、当て先を選ばずに決めた。戻ったお金の分まで経費に数えた。
//   quint verify "引き継ぎと決め直しと返金の重なり_直す前.qnt" --backend=tlc --step=stepOldStays --invariants neverTwice
//     → 違反。元の二件と、まとまった一件を、同時に数えた。
module inherit_and_decide_before {
  // どの決まりを当てるか。
  //   inheritFresh  まとまる時、確定する時点の分け方で、引き継ぐかを決める
  //   oneKindOnly   前の分け方が一種類の時だけ引き継ぐ
  //   decideFresh   決める時、支払いがまだあり、分け方が見た時のままであることを確かめる
  //   refundCuts    当て先を選んでいない返金も、事業分から引く
  //   goneTogether  元の支払いが無くなることと、まとまった支払いが生まれることを、一度に確定する
  type Rule = { inheritFresh: bool, oneKindOnly: bool, decideFresh: bool, refundCuts: bool, goneTogether: bool }
  pure val ALL: Rule = { inheritFresh: true, oneKindOnly: true, decideFresh: true, refundCuts: true, goneTogether: true }
  pure val PAYMENTS: Set[str] = Set("A", "B", "C", "D", "E")
  pure val DEVICES: Set[int] = Set(1, 2)
  // split は 無し | 事業 | 取引先。turn は、その支払いを何度決めたか
  type Pay = { here: bool, split: str, turn: int }
  type Seen = { on: bool, pay: str, choice: str, turn: int, split: str }
  pure val IDLE: Seen = { on: false, pay: "", choice: "", turn: 0, split: "" }
  type Merge = { on: bool, olds: Set[str], new: str, seen: Set[str] }
  var pays: str -> Pay
  var devices: int -> Seen
  var merging: Merge            // 読み終えて、まだ確定していないまとまり
  var stage: int                // いくつまとまったか
  var refund: int               // 届いた返金
  var pointed: bool             // 返金の当て先を選んだ
  var blind: bool               // 見ていない分け方を置き換えた（検査のためだけに持つ）
  var badInherit: bool          // 引き継いだ分け方が、前の分け方と合わない（検査のためだけに持つ）

  pure def here(p: str -> Pay): Set[str] = PAYMENTS.filter(x => p.get(x).here)
  pure def kinds(p: str -> Pay, s: Set[str]): Set[str] = s.map(x => p.get(x).split).exclude(Set("無し"))
  pure def olds(n: int): Set[str] = if (n == 0) Set("A", "B") else Set("D", "C")
  pure def newer(n: int): str = if (n == 0) "D" else "E"
  // 決めたことのある支払いは、決めた回数を持つ。引き継いだ分け方は、一度決めたものとして数える。
  pure def pick(s: Set[str]): str = if (s.contains("取引先")) "取引先" else if (s.contains("事業")) "事業" else "無し"

  action init = all {
    pays' = PAYMENTS.mapBy(x => { here: Set("A", "B", "C").contains(x), split: "無し", turn: 0 }), devices' = DEVICES.mapBy(_ => IDLE),
    merging' = { on: false, olds: Set(), new: "", seen: Set() }, stage' = 0, refund' = 0, pointed' = false, blind' = false, badInherit' = false,
  }
  action keepMerge = all { merging' = merging, stage' = stage, badInherit' = badInherit }
  action look(d: int, x: str, c: str): bool = all {
    not(devices.get(d).on), pays.get(x).here, pays.get(x).turn < 3, pays.get(x).split != c,
    devices' = devices.set(d, { on: true, pay: x, choice: c, turn: pays.get(x).turn, split: pays.get(x).split }),
    pays' = pays, keepMerge, refund' = refund, pointed' = pointed, blind' = blind,
  }
  // 決める。同じ内容にもう決まっていれば、増やさない。返金の当て先は、選ぶことも選ばないこともある。
  action decide(r: Rule, d: int, points: bool): bool = {
    val v = devices.get(d)
    val p = pays.get(v.pay)
    val same = p.here and p.split == v.choice
    val ok = and { not(same), r.decideFresh implies (p.here and p.turn == v.turn) }
    all {
      v.on, devices' = devices.set(d, IDLE), points implies refund > 0,
      // 確かめないなら、もう無い支払いの分け方も書き換わる。
      pays' = if (ok) pays.set(v.pay, { ...p, split: v.choice, turn: p.turn + 1 }) else pays,
      pointed' = if (ok and p.here) points else pointed, blind' = (blind or (ok and (not(p.here) or p.turn != v.turn))), refund' = refund, keepMerge,
    }
  }
  action sendAgain(d: int, e: int): bool = all {
    d != e, devices.get(d).on, not(devices.get(e).on), devices' = devices.set(e, devices.get(d)),
    pays' = pays, keepMerge, refund' = refund, pointed' = pointed, blind' = blind,
  }
  // まとまった知らせを受ける。読んでから確定するまでに、決め直しが入りうる。
  action readMerge = all {
    not(merging.on), stage < 2, merging' = { on: true, olds: olds(stage), new: newer(stage), seen: kinds(pays, olds(stage)) },
    stage' = stage, badInherit' = badInherit, pays' = pays, devices' = devices, refund' = refund, pointed' = pointed, blind' = blind,
  }
  action merge(r: Rule): bool = {
    val ks = if (r.inheritFresh) kinds(pays, merging.olds) else merging.seen
    val split = if (ks.size() == 1 or (not(r.oneKindOnly) and ks.size() > 1)) pick(ks) else "無し"
    val truth = kinds(pays, merging.olds)
    val right = if (truth.size() == 1) pick(truth) else "無し"
    all {
      merging.on, merging' = { on: false, olds: Set(), new: "", seen: Set() }, stage' = stage + 1,
      pays' = PAYMENTS.mapBy(x =>
        if (x == merging.new) { here: true, split: split, turn: if (split == "無し") 0 else 1 }
        else if (merging.olds.contains(x) and r.goneTogether) { ...pays.get(x), here: false } else pays.get(x)),
      badInherit' = (badInherit or split != right), devices' = devices, refund' = refund, pointed' = false, blind' = blind,
    }
  }
  action refunded = all {
    stage == 2, refund == 0, refund' = 2, pointed' = false, pays' = pays, devices' = devices, keepMerge, blind' = blind,
  }
  action stutter = all { pays' = pays, devices' = devices, keepMerge, refund' = refund, pointed' = pointed, blind' = blind }
  action stepBy(r: Rule): bool = {
    nondet d = DEVICES.oneOf()
    any {
      { nondet x = PAYMENTS.oneOf() nondet c = Set("事業", "取引先").oneOf() look(d, x, c) },
      { nondet points = Set(true, false).oneOf() decide(r, d, points) }, { nondet e = DEVICES.oneOf() sendAgain(d, e) },
      readMerge, merge(r), refunded, stutter,
    }
  }
  // 経費に数える額。
  def counted(r: Rule): int = {
    val sum = here(pays).filter(x => pays.get(x).split == "事業").size() * 3
    val cut = if (pays.get("E").split == "事業" and (pointed or r.refundCuts)) refund else 0
    sum - cut
  }

  // 知らせを読んだ時の分け方を引き継ぐ。
  action stepInheritStale = stepBy({ ...ALL, inheritFresh: false })
  // 前の分け方が違っても、どれかを引き継ぐ。
  action stepAnyKind = stepBy({ ...ALL, oneKindOnly: false })
  // 見た後に変わっていても決める。
  action stepDecideStale = stepBy({ ...ALL, decideFresh: false })
  // 当て先を待つ返金を引かない。
  action stepRefundIgnored = stepBy({ ...ALL, refundCuts: false })
  // まとまった支払いだけを先に確定する。
  action stepOldStays = stepBy({ ...ALL, goneTogether: false })
  action step = stepInheritStale
  val inheritsLast = not(badInherit)
  val decidedAsSeen = not(blind)
  // 返金の後は、残った1より多く数えない。当て先を選ばない返金は、選ばれるまでも引いておく。
  val neverTooMuch = refund > 0 implies counted(ALL) <= 1
  val neverTooMuchUncut = refund > 0 implies counted({ ...ALL, refundCuts: false }) <= 1
  // まとまった後は、元の支払いと、まとまった支払いを、一緒には数えない。
  val neverTwice = and { pays.get("D").here implies not(pays.get("A").here or pays.get("B").here), pays.get("E").here implies not(pays.get("D").here or pays.get("C").here) }
}
