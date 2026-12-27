// 設定の変更と求めの処理が重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「設定の変更と求めの順.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module room_settings_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = any { accept, process, ask, change, tick, stutter }

  // 処理し終えた求めは、いま残っている設定の記録から見ても、受け付けた時刻の設定を使っている。
  val settingOfAcceptedTime = used.indices().forall(i => used[i] == at(settings, accepted[i]))
  val changesInOrder = settings.indices().forall(i => i > 0 implies settings[i - 1].since < settings[i].since)

  // 受け付けた時刻ではなく、処理する時の設定を使う。
  action stepNewest = any { accept, all { used.length() < accepted.length(), processWith(settings[settings.length() - 1].minutes) }, ask, change, tick, stutter }
  // 変えた時刻を、変更を求めた時刻のまま残す。前の変更よりは後にする。
  action stepChangeAsAsked = any { accept, process, ask, changeAt(larger(changing, lastChange + 1)), tick, stutter }
  // 変えた時刻が、処理し終えた求めの受け付けた時刻と同じでもよいとする。
  action stepChangeSameTime = any { accept, process, ask, changeAt(larger(changing, larger(lastUsed, lastChange + 1))), tick, stutter }
  // 前の変更と同じ時刻に変わったと残してもよいとする。
  action stepChangesTogether = any { accept, process, ask, changeAt(larger(changing, lastUsed + 1)), tick, stutter }
}
