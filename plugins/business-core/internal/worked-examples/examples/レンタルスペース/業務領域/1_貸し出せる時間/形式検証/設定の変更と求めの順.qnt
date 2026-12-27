// 貸す人が清掃の時間を変えるのと、求めの受け付けと処理が、どの順で重なっても、受け付けた時刻の設定で判定するか。
// 確かめる決まりと、性質の名前：
//   貸し出せる時間の業務知識「判定時点」、「部屋の設定を変える」、BDD-SPACE-AVAILABILITY-024  settingOfAcceptedTime
//   貸し出せる時間の永続化「受け付けた時刻の設定で判定する」                                  changesInOrder
//
// 「予約の約束」が求めを受け付けてから、届いて処理されるまでは、いくらでも遅れる。処理は、番号の順である。
// 設定の変更は、時刻を読む一歩と確定する一歩に分けた。変えた時刻ちょうどに受け付けた求めには、新しい設定を使う。
// 捨てたもの：空いているか、貸す時間の始まりと終わり。二つの業務の時計は合っているとした。
//
//   quint verify "設定の変更と求めの順.qnt" --backend=tlc --invariants settingOfAcceptedTime changesInOrder
//   quint test "設定の変更と求めの順.qnt"
module room_settings {
  type Setting = { since: int, minutes: int }
  pure val LATEST: int = 5
  var now: int
  var accepted: List[int]       // 番号の順の、受け付けた時刻
  var used: List[int]           // 処理し終えた求めが使った、清掃の時間
  var settings: List[Setting]
  var changing: int             // 変更を求めた時刻。-1 は、求めていない

  action init = all { now' = 1, accepted' = List(), used' = List(), settings' = List({ since: 0, minutes: 30 }), changing' = -1 }
  pure def at(xs: List[Setting], t: int): int = xs.foldl(0, (m, x) => if (x.since <= t) x.minutes else m)
  pure def larger(a: int, b: int): int = if (a > b) a else b
  // 処理し終えた求めの、最後の受け付けた時刻。
  def lastUsed: int = if (used.length() == 0) 0 else accepted[used.length() - 1]
  def lastChange: int = settings[settings.length() - 1].since

  action accept = all { accepted.length() < 3, accepted' = accepted.append(now), now' = now, used' = used, settings' = settings, changing' = changing }
  action processWith(minutes: int): bool = all { used' = used.append(minutes), now' = now, accepted' = accepted, settings' = settings, changing' = changing }
  action process = all { used.length() < accepted.length(), processWith(at(settings, accepted[used.length()])) }
  action ask = all { changing < 0, settings.length() < 4, changing' = now, now' = now, accepted' = accepted, used' = used, settings' = settings }
  action changeAt(t: int): bool = all {
    changing >= 0, changing' = -1, settings' = settings.append({ since: t, minutes: 90 - settings[settings.length() - 1].minutes }), now' = now, accepted' = accepted, used' = used,
  }
  // 変えた時刻は、前の変更と、処理し終えた求めの受け付けた時刻より、後にする。
  action change = changeAt(larger(changing, larger(lastUsed, lastChange) + 1))
  action tick = all { now < LATEST, now' = now + 1, accepted' = accepted, used' = used, settings' = settings, changing' = changing }
  action stutter = all { now' = now, accepted' = accepted, used' = used, settings' = settings, changing' = changing }
  action step = any { accept, process, ask, change, tick, stutter }

  // 処理し終えた求めは、いま残っている設定の記録から見ても、受け付けた時刻の設定を使っている。
  val settingOfAcceptedTime = used.indices().forall(i => used[i] == at(settings, accepted[i]))
  val changesInOrder = settings.indices().forall(i => i > 0 implies settings[i - 1].since < settings[i].since)

  // 前件に届く例
  // 受け付けた後に変わっても、受け付けた時刻の長さを使う（BDD-SPACE-AVAILABILITY-024）。
  run changedAfterAcceptTest = init.then(accept).then(tick).then(ask).then(change).then(process).expect(used[0] == 30)
  // 変更を求めた後、確定する前に、後の求めを処理する。変えた時刻は、その求めより後になる。
  run processedBeforeChangeTest = init.then(ask).then(tick).then(accept).then(process).then(change).expect(used[0] == 30 and settings[1].since == 3)
  // 変えた時刻ちょうどに受け付けた求めには、新しい長さを使う。
  run sameTimeTest = init.then(ask).then(change).then(accept).then(process).expect(used[0] == 60)
}
